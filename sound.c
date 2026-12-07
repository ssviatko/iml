// sound.c - the console's sound system (docs/audio.md): 32 voices after the Ensoniq DOC
// 5503, mixed out of the machine's memory into a continuous 48 kHz, 16 bit stereo stream.
//
// A voice plays 8 bit signed samples from its start address to its end address (both
// included), at its frequency (samples a second, up to 28000), with no interpolation: the
// nearest sample, held. With a loop (a loop end that isn't 0) it repeats from the loop
// start to the loop end until it's released, then plays on to the end. Each voice has a
// volume, a pan and a 24 dB/octave low pass filter (0: off).
//
// The voices that can be heard are added up and divided by a fixed 2^n (IO_SND_MIX: 0-5,
// / 1 to / 32, / 4 at power on), so a voice is as loud alone as with others playing: no
// pumping. Muted voices, and with any voice soloed the ones that aren't, are silent. The
// sum, times the master volume, goes through a soft clipper (straight up to 70% of full
// scale, then bending smoothly towards it) and to ALSA a period of 256 frames at a time;
// with nothing playing it's silence, but the stream never stops.
//
// The pan is a balance: in the middle a voice is at its full level on both sides; towards
// one side the other side fades out.

#include "sound.h"
#include "memio_driver.h"

#include <pthread.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifdef HAVE_ALSA
#include <alsa/asoundlib.h>
#endif

#define RATE 48000
#define PERIOD 256		// frames a period: 5.3 ms

typedef struct {
	uint32_t reg[SND_REGS];	// 0 start, 1 end, 2 loop start, 3 loop end (24 bits), 4 frequency,
				// 5 volume, 6 pan (signed), 7 low pass filter (16 bits)
	int playing;
	int released;
	uint32_t addr;		// the sample playing (an address)
	uint32_t frac;		// and how far past it, 1/65536ths of a sample
	float lp[4];		// the filter's four stages
	float lpa;		// its coefficient (0: no filter)
} voice_t;

static voice_t g_voice[SND_VOICES];
static int g_on = 0;			// IO_SND_ON
static uint32_t g_master = 0xffff;	// IO_SND_MASTER_VOL
static uint32_t g_mute = 0, g_solo = 0;	// IO_SND_MUTE, IO_SND_SOLO
static int g_mixshift = 2;		// IO_SND_MIX: the sum / 2^this
static uint32_t g_value = 0;		// IO_CMD_SND_VALUE: the value being sent
static unsigned char *g_mem = NULL;
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_t g_thread;
static volatile int g_running = 0;
static FILE *g_dump = NULL;
#ifdef HAVE_ALSA
static snd_pcm_t *g_pcm = NULL;
#endif

// the low pass filter's coefficient for a cutoff of A_HZ (0: none)
static float lp_coeff(uint32_t a_hz)
{
	if (a_hz == 0)
		return 0.0f;
	if (a_hz > RATE / 2 - 1000)
		a_hz = RATE / 2 - 1000;
	return 1.0f - expf(-2.0f * (float)M_PI * (float)a_hz / (float)RATE);
}

static void voice_off(int v)
{
	g_voice[v].playing = 0;
}

static void all_off(void)
{
	for (int v = 0; v < SND_VOICES; ++v)
		voice_off(v);
}

void sound_message(uint16_t a_address, uint8_t a_byte)
{
	if ((a_address & 0xff00) != (IO_CMD_SND_VALUE & 0xff00))
		return;
	int v = a_byte & 0x1f;
	pthread_mutex_lock(&g_lock);
	if ((a_address >= IO_CMD_SND_VALUE) && (a_address <= IO_CMD_SND_VALUE + 2)) {
		int k = a_address - IO_CMD_SND_VALUE;
		g_value = (g_value & ~(0xffu << (8 * k))) | ((uint32_t)a_byte << (8 * k));
	} else if ((a_address >= IO_CMD_SND_SETREG) && (a_address < IO_CMD_SND_SETREG + SND_REGS)) {
		int r = a_address - IO_CMD_SND_SETREG;
		g_voice[v].reg[r] = g_value & ((r < 4) ? 0xffffff : 0xffff);
		if (r == 7)
			g_voice[v].lpa = lp_coeff(g_voice[v].reg[7]);
	} else if (a_address == IO_CMD_SND_TRIGGER) {
		voice_t *p = &g_voice[v];
		p->addr = p->reg[0];		// (the position: the start, even if it can't play)
		if (g_on && (p->reg[0] <= p->reg[1])) {
			p->frac = 0;
			p->released = 0;
			memset(p->lp, 0, sizeof(p->lp));
			p->playing = 1;
		}
	} else if (a_address == IO_CMD_SND_RELEASE) {
		g_voice[v].released = 1;
	} else if (a_address == IO_CMD_SND_OFF) {
		voice_off(v);
	} else if (a_address == IO_CMD_SND_ALLOFF) {
		all_off();
	} else if (a_address == IO_CMD_SND_ON) {
		all_off();
		g_on = (a_byte & 0x80) != 0;
		if (g_on)		// on: the voice registers cleared
			for (int i = 0; i < SND_VOICES; ++i) {
				memset(g_voice[i].reg, 0, sizeof(g_voice[i].reg));
				g_voice[i].lpa = 0.0f;
				g_voice[i].addr = 0;
			}
	} else if (a_address == IO_CMD_SND_MASTER) {
		g_master = g_value & 0xffff;
	} else if (a_address == IO_CMD_SND_MIX) {
		g_mixshift = (a_byte <= 5) ? a_byte : 5;
	} else if ((a_address >= IO_CMD_SND_MUTE) && (a_address < IO_CMD_SND_MUTE + 4)) {
		int k = a_address - IO_CMD_SND_MUTE;
		g_mute = (g_mute & ~(0xffu << (8 * k))) | ((uint32_t)a_byte << (8 * k));
	} else if ((a_address >= IO_CMD_SND_SOLO) && (a_address < IO_CMD_SND_SOLO + 4)) {
		int k = a_address - IO_CMD_SND_SOLO;
		g_solo = (g_solo & ~(0xffu << (8 * k))) | ((uint32_t)a_byte << (8 * k));
	}
	pthread_mutex_unlock(&g_lock);
}

// the soft clipper: straight up to 70% of full scale, then bending smoothly (tanh) so the
// loudest sum never goes past full scale
#define CLIP_KNEE (0.7f * 32767.0f)
static int16_t softclip(float a_x)
{
	float l_a = fabsf(a_x);
	if (l_a > CLIP_KNEE) {
		float l_room = 32767.0f - CLIP_KNEE;
		l_a = CLIP_KNEE + l_room * tanhf((l_a - CLIP_KNEE) / l_room);
		a_x = (a_x < 0.0f) ? -l_a : l_a;
	}
	return (int16_t)lrintf(a_x);
}

// mix a period into A_OUT (left, right, PERIOD times)
static void mix(int16_t *a_out)
{
	uint32_t l_ended = 0;
	pthread_mutex_lock(&g_lock);
	for (int f = 0; f < PERIOD; ++f) {
		float l_left = 0.0f, l_right = 0.0f;
		for (int v = 0; v < SND_VOICES; ++v) {
			voice_t *p = &g_voice[v];
			if (!p->playing)
				continue;
			// the sample: the nearest one, held (no interpolation)
			float x = (float)(int8_t)g_mem[p->addr & MEMTOP];
			if (p->lpa > 0.0f) {	// 4 one pole stages: 24 dB/octave
				for (int k = 0; k < 4; ++k) {
					p->lp[k] += p->lpa * (x - p->lp[k]);
					x = p->lp[k];
				}
			}
			int l_heard = !((g_mute >> v) & 1) && (!g_solo || ((g_solo >> v) & 1));
			if (l_heard) {
				float l_vol = (float)p->reg[5] / 65535.0f;
				float l_pan = (float)(int16_t)p->reg[6];	// -32768 left .. 32767 right
				float l_gl = (l_pan > 0.0f) ? 1.0f - l_pan / 32767.0f : 1.0f;	// (a balance)
				float l_gr = (l_pan < 0.0f) ? 1.0f + l_pan / 32768.0f : 1.0f;
				l_left += x * l_vol * l_gl;
				l_right += x * l_vol * l_gr;
			}
			// on: frequency / 48000 samples a frame
			uint32_t l_freq = p->reg[4] > 28000 ? 28000 : p->reg[4];
			p->frac += (l_freq << 16) / RATE;
			p->addr += p->frac >> 16;
			p->frac &= 0xffff;
			uint32_t l_ls = p->reg[2], l_le = p->reg[3];
			if (l_le && !p->released && (l_ls <= l_le) && (p->addr > l_le))
				p->addr = l_ls + (p->addr - l_le - 1);	// the loop, until released
			if (p->addr > p->reg[1]) {			// the end
				p->playing = 0;
				p->addr = p->reg[1];	// (the position stays at the last sample)
				l_ended |= 1u << v;
			}
		}
		// the sum of the voices heard / 2^n, times the master volume, to 16 bits (a
		// sample of 127 at full volume is full scale), softly clipped
		float l_m = (float)g_master / 65535.0f * 258.0f / (float)(1 << g_mixshift);
		a_out[2 * f] = softclip(l_left * l_m);
		a_out[2 * f + 1] = softclip(l_right * l_m);
	}
	uint32_t l_playing = 0;
	uint32_t l_pos[SND_VOICES];
	for (int v = 0; v < SND_VOICES; ++v) {
		if (g_voice[v].playing)
			l_playing |= 1u << v;
		l_pos[v] = g_voice[v].addr & 0xffffff;
	}
	pthread_mutex_unlock(&g_lock);
	// the play positions (register 8): where each voice is, or where it stopped
	for (int v = 0; v < SND_VOICES; ++v)
		for (int i = 0; i < 3; ++i)
			g_mem[IOSTART + IO_SND_POSITION + 3 * v + i] = (l_pos[v] >> (8 * i)) & 0xff;
	// IO_SND_PLAYING, and the voices that ended by themselves (the server makes interrupts)
	for (int i = 0; i < 4; ++i)
		g_mem[IOSTART + IO_SND_PLAYING + i] = (l_playing >> (8 * i)) & 0xff;
	for (int v = 0; v < SND_VOICES; ++v)
		if (l_ended & (1u << v))
			io_driver_post_backchannel(IO_CMD_SND_END, v);
}

static void *sound_thread(void *a_arg)
{
	static int16_t l_buf[PERIOD * 2];
	struct timespec l_next;
	clock_gettime(CLOCK_MONOTONIC, &l_next);
	while (g_running) {
		mix(l_buf);
		if (g_dump)
			fwrite(l_buf, sizeof(int16_t), PERIOD * 2, g_dump);
#ifdef HAVE_ALSA
		if (g_pcm) {
			snd_pcm_sframes_t l_n = snd_pcm_writei(g_pcm, l_buf, PERIOD);
			if (l_n < 0)
				snd_pcm_recover(g_pcm, (int)l_n, 1);	// (an underrun: on again)
			continue;
		}
#endif
		// no device: the same pace, in silence
		l_next.tv_nsec += (long)PERIOD * 1000000000L / RATE;
		while (l_next.tv_nsec >= 1000000000L) {
			l_next.tv_nsec -= 1000000000L;
			++l_next.tv_sec;
		}
		clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &l_next, NULL);
	}
	return NULL;
}

void sound_start(unsigned char *a_mem, const char *a_device, const char *a_dump)
{
	if (a_mem == NULL)
		return;
	g_mem = a_mem;
	g_mem[IOSTART + IO_SND_AVAILABLE] = 0x00;
#ifdef HAVE_ALSA
	int l_err = -ENODEV;
	if (!a_device || strcmp(a_device, "none"))
		l_err = snd_pcm_open(&g_pcm, a_device ? a_device : "default", SND_PCM_STREAM_PLAYBACK, 0);
	if (l_err >= 0)
		l_err = snd_pcm_set_params(g_pcm, SND_PCM_FORMAT_S16_LE, SND_PCM_ACCESS_RW_INTERLEAVED,
		    2, RATE, 1, 4 * PERIOD * 1000000 / RATE);	// (a buffer of 4 periods: 21 ms)
	if (l_err < 0) {
		fprintf(stderr, "sound: no sound device (%s): sounds play in silence\n", snd_strerror(l_err));
		if (g_pcm)
			snd_pcm_close(g_pcm);
		g_pcm = NULL;
	} else {
		g_mem[IOSTART + IO_SND_AVAILABLE] = 0x80;
		printf("sound: playing on %s, 48 kHz 16 bit stereo\n", a_device ? a_device : "default");
	}
#else
	fprintf(stderr, "sound: built without ALSA: sounds play in silence\n");
#endif
	if (a_dump && !(g_dump = fopen(a_dump, "wb")))
		fprintf(stderr, "sound: can't write %s\n", a_dump);
	g_running = 1;
	if (pthread_create(&g_thread, NULL, sound_thread, NULL) != 0) {
		g_running = 0;
		fprintf(stderr, "sound: no thread\n");
	}
}

void sound_list_devices(void)
{
#ifdef HAVE_ALSA
	void **l_hints;
	if (snd_device_name_hint(-1, "pcm", &l_hints) < 0) {
		fprintf(stderr, "sound: can't list the devices\n");
		return;
	}
	printf("ALSA output devices (use the name with --sound-device):\n");
	for (void **p = l_hints; *p; ++p) {
		char *l_name = snd_device_name_get_hint(*p, "NAME");
		char *l_desc = snd_device_name_get_hint(*p, "DESC");
		char *l_io = snd_device_name_get_hint(*p, "IOID");	// NULL: input and output
		if (l_name && (!l_io || !strcmp(l_io, "Output"))) {
			printf("\n  %s\n", l_name);
			if (l_desc) {				// (indented, a line at a time)
				printf("      ");
				for (char *c = l_desc; *c; ++c)
					fputs(*c == '\n' ? "\n      " : (char[]){*c, 0}, stdout);
				printf("\n");
			}
		}
		free(l_name);
		free(l_desc);
		free(l_io);
	}
	snd_device_name_free_hint(l_hints);
#else
	printf("fconsole was built without ALSA (install libasound2-dev and make again)\n");
#endif
}

void sound_stop(void)
{
	if (!g_running)
		return;
	g_running = 0;
	pthread_join(g_thread, NULL);
#ifdef HAVE_ALSA
	if (g_pcm) {
		snd_pcm_drop(g_pcm);
		snd_pcm_close(g_pcm);
		g_pcm = NULL;
	}
#endif
	if (g_dump) {
		fclose(g_dump);
		g_dump = NULL;
	}
	g_mem[IOSTART + IO_SND_AVAILABLE] = 0x00;
	for (int i = 0; i < 4; ++i)
		g_mem[IOSTART + IO_SND_PLAYING + i] = 0;
	memset(g_mem + IOSTART + IO_SND_POSITION, 0, 3 * SND_VOICES);
}
