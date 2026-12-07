// sconvert - convert a WAV file to an Apple SND file (docs/sound-editor.md): file type
// $D8, aux type $0000, Audio IFF (AIFF), 8 bit signed mono, as the sound editor (and the
// Apple IIgs) reads and writes them.
//
//   sconvert -i input.wav -o output.snd [-r rate] [-n] [-v volume]
//
// Any PCM WAV: 8, 16, 24 or 32 bit integer, or 32 bit float; any number of channels,
// mixed down to mono (the average of the channels). The sound is resampled to the rate
// (default 11025) with a windowed sinc filter, which also takes out what's too high for
// the new rate, then rounded to 8 bits. -n normalizes it (the loudest sample at full
// scale); -v scales it (a percentage, 1-400).
//
// The output is a plain file; put it on a ProDOS volume as a $D8 file with filer:
//   ./filer vol0 -e -s output.snd -d NAME -t D8

#include <errno.h>
#include <getopt.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define TAPS 16			// the filter: 16 input samples each side of each output one

static void usage(FILE *f)
{
	fprintf(f,
		"usage: sconvert -i INPUT.wav -o OUTPUT.snd [options]\n"
		"\n"
		"  -i, --input FILE      a WAV file (PCM 8/16/24/32 bit, or 32 bit float; any channels)\n"
		"  -o, --output FILE     the SND file to write (AIFF: 8 bit signed mono)\n"
		"  -r, --rate HZ         the sample rate, 1000-65535 (default 11025; IML plays up to\n"
		"                        28000)\n"
		"  -n, --normalize       the loudest sample at full scale\n"
		"  -v, --volume PERCENT  scale the sound, 1-400 (default 100)\n"
		"  -q, --quiet           no report\n"
		"  -h, -?, --help        this\n"
		"\n"
		"Then put it on a volume as a $D8 file:  ./filer vol0 -e -s OUTPUT.snd -d NAME -t D8\n");
}

static uint32_t le32(const uint8_t *p) { return p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24); }
static uint16_t le16(const uint8_t *p) { return p[0] | (p[1] << 8); }

static void be32(uint8_t *p, uint32_t v) { p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v; }
static void be16(uint8_t *p, uint16_t v) { p[0] = v >> 8; p[1] = v; }

// the integer A_V (1-65535) as an 80 bit IEEE extended number at A_P
static void ext80(uint8_t *p, uint32_t v)
{
	memset(p, 0, 10);
	if (v == 0)
		return;
	int e = 31;
	while (!(v & (1u << e)))
		--e;
	be16(p, 16383 + e);
	be32(p + 2, v << (31 - e));
}

static void die(const char *a_msg, const char *a_arg)
{
	fprintf(stderr, "sconvert: ");
	fprintf(stderr, a_msg, a_arg);
	fprintf(stderr, "\n");
	exit(1);
}

int main(int argc, char **argv)
{
	const char *l_in = NULL, *l_out = NULL;
	long l_rate = 11025, l_vol = 100;
	int l_norm = 0, l_quiet = 0;
	static struct option l_opts[] = {
		{ "input", required_argument, NULL, 'i' },
		{ "output", required_argument, NULL, 'o' },
		{ "rate", required_argument, NULL, 'r' },
		{ "normalize", no_argument, NULL, 'n' },
		{ "volume", required_argument, NULL, 'v' },
		{ "quiet", no_argument, NULL, 'q' },
		{ "help", no_argument, NULL, 'h' },
		{ NULL, 0, NULL, 0 }
	};
	int c;
	opterr = 0;
	while ((c = getopt_long(argc, argv, "i:o:r:nv:qh?", l_opts, NULL)) != -1) {
		char *l_end;
		switch (c) {
		case 'i': l_in = optarg; break;
		case 'o': l_out = optarg; break;
		case 'r':
			l_rate = strtol(optarg, &l_end, 10);
			if (*l_end || l_rate < 1000 || l_rate > 65535)
				die("the rate must be 1000-65535 (not %s)", optarg);
			break;
		case 'n': l_norm = 1; break;
		case 'v':
			l_vol = strtol(optarg, &l_end, 10);
			if (*l_end || l_vol < 1 || l_vol > 400)
				die("the volume must be 1-400 (not %s)", optarg);
			break;
		case 'q': l_quiet = 1; break;
		case 'h': usage(stdout); return 0;
		case '?':
			if (optopt == '?' || !strcmp(argv[optind - 1], "-?")) {
				usage(stdout);
				return 0;
			}
			if (optopt)
				fprintf(stderr, "sconvert: -%c %s\n\n", optopt,
					strchr("iorv", optopt) ? "needs a value" : "isn't an option");
			else
				fprintf(stderr, "sconvert: %s isn't an option\n\n", argv[optind - 1]);
			usage(stderr);
			return 1;
		}
	}
	if (optind < argc) {
		fprintf(stderr, "sconvert: what is \"%s\"?\n\n", argv[optind]);
		usage(stderr);
		return 1;
	}
	if (!l_in || !l_out) {
		fprintf(stderr, "sconvert: %s\n\n", !l_in ? "no input file (-i)" : "no output file (-o)");
		usage(stderr);
		return 1;
	}

	// ---- the WAV file
	FILE *f = fopen(l_in, "rb");
	if (!f)
		die("can't open %s", l_in);
	fseek(f, 0, SEEK_END);
	long l_size = ftell(f);
	fseek(f, 0, SEEK_SET);
	uint8_t *d = malloc(l_size > 0 ? l_size : 1);
	if (!d || fread(d, 1, l_size, f) != (size_t)l_size)
		die("can't read %s", l_in);
	fclose(f);
	if (l_size < 12 || memcmp(d, "RIFF", 4) || memcmp(d + 8, "WAVE", 4))
		die("%s isn't a WAV file", l_in);
	const uint8_t *l_fmt = NULL, *l_data = NULL;
	uint32_t l_datalen = 0;
	for (long i = 12; i + 8 <= l_size; ) {
		uint32_t n = le32(d + i + 4);
		if (!memcmp(d + i, "fmt ", 4) && n >= 16)
			l_fmt = d + i + 8;
		else if (!memcmp(d + i, "data", 4)) {
			l_data = d + i + 8;
			l_datalen = n;
			if (l_data + l_datalen > d + l_size)	// (a cut short file: what's there)
				l_datalen = d + l_size - l_data;
		}
		i += 8 + n + (n & 1);
	}
	if (!l_fmt || !l_data)
		die("%s has no fmt or data chunk", l_in);
	unsigned l_format = le16(l_fmt), l_chans = le16(l_fmt + 2), l_bits = le16(l_fmt + 14);
	uint32_t l_inrate = le32(l_fmt + 4);
	if (l_format == 0xfffe && le16(l_fmt + 16) >= 22)	// WAVE_FORMAT_EXTENSIBLE: its subformat
		l_format = le16(l_fmt + 24);
	int l_float = (l_format == 3);
	if (!(l_format == 1 || (l_float && l_bits == 32)))
		die("%s isn't PCM (or 32 bit float): it can't be converted", l_in);
	if (l_chans == 0 || l_inrate == 0 || !(l_bits == 8 || l_bits == 16 || l_bits == 24 || l_bits == 32))
		die("%s has a format sconvert doesn't know", l_in);
	unsigned l_bps = l_bits / 8, l_frame = l_bps * l_chans;
	size_t l_frames = l_datalen / l_frame;

	// ---- mono, -1 .. 1
	float *x = malloc((l_frames ? l_frames : 1) * sizeof(float));
	for (size_t i = 0; i < l_frames; ++i) {
		double s = 0;
		for (unsigned ch = 0; ch < l_chans; ++ch) {
			const uint8_t *p = l_data + i * l_frame + ch * l_bps;
			double v;
			if (l_float) {
				float fv;
				memcpy(&fv, p, 4);	// (little endian, as on the hosts this runs on)
				v = fv;
			} else if (l_bits == 8)
				v = (p[0] - 128) / 128.0;
			else if (l_bits == 16)
				v = (int16_t)le16(p) / 32768.0;
			else if (l_bits == 24)
				v = ((int32_t)((p[0] << 8) | (p[1] << 16) | ((uint32_t)p[2] << 24)) >> 8) / 8388608.0;
			else
				v = (int32_t)le32(p) / 2147483648.0;
			s += v;
		}
		x[i] = s / l_chans;
	}

	// ---- the new rate: a windowed sinc, its cutoff at the lower rate's half
	double l_ratio = (double)l_inrate / l_rate;	// input samples an output sample
	size_t l_n = (size_t)floor(l_frames / l_ratio);
	float *y = malloc((l_n ? l_n : 1) * sizeof(float));
	double l_fc = l_ratio > 1 ? 1.0 / l_ratio : 1.0;	// the cutoff (1: the input's half rate)
	int l_half = (int)ceil(TAPS / l_fc);	// taps each side, in input samples
	for (size_t j = 0; j < l_n; ++j) {
		double t = j * l_ratio;
		long k0 = (long)floor(t);
		double s = 0, w = 0;
		for (long k = k0 - l_half + 1; k <= k0 + l_half; ++k) {
			if (k < 0 || (size_t)k >= l_frames)
				continue;
			double u = (t - k) * l_fc;
			double sinc = fabs(u) < 1e-9 ? 1.0 : sin(M_PI * u) / (M_PI * u);
			double win = 0.5 + 0.5 * cos(M_PI * (t - k) / l_half);	// (Hann)
			double h = sinc * win;
			s += x[k] * h;
			w += h;
		}
		y[j] = w != 0 ? s / w : 0;
	}

	// ---- 8 bits
	double l_peak = 0;
	for (size_t j = 0; j < l_n; ++j)
		if (fabs(y[j]) > l_peak)
			l_peak = fabs(y[j]);
	double l_gain = l_vol / 100.0;
	if (l_norm && l_peak > 0)
		l_gain *= 1.0 / l_peak;
	size_t l_clipped = 0;
	uint8_t *out = malloc(54 + l_n + 1);
	for (size_t j = 0; j < l_n; ++j) {
		long v = lround(y[j] * l_gain * 127.0);
		if (v > 127 || v < -128) {
			++l_clipped;
			v = v > 127 ? 127 : -128;
		}
		out[54 + j] = (uint8_t)(int8_t)v;
	}

	// ---- the AIFF file: FORM AIFF, COMM, SSND
	size_t l_pad = l_n & 1;
	memcpy(out, "FORM", 4);
	be32(out + 4, 46 + l_n + l_pad);
	memcpy(out + 8, "AIFF", 4);
	memcpy(out + 12, "COMM", 4);
	be32(out + 16, 18);
	be16(out + 20, 1);			// 1 channel
	be32(out + 22, l_n);			// the frames
	be16(out + 26, 8);			// 8 bits
	ext80(out + 28, l_rate);
	memcpy(out + 38, "SSND", 4);
	be32(out + 42, 8 + l_n);
	be32(out + 46, 0);			// offset, block size
	be32(out + 50, 0);
	if (l_pad)
		out[54 + l_n] = 0;
	f = fopen(l_out, "wb");
	if (!f)
		die("can't write %s", l_out);
	if (fwrite(out, 1, 54 + l_n + l_pad, f) != 54 + l_n + l_pad || fclose(f))
		die("can't write %s", l_out);

	if (!l_quiet) {
		printf("%s: %u Hz, %u bit%s, %u channel%s, %zu samples (%.3f s)\n", l_in, (unsigned)l_inrate,
			l_bits, l_float ? " float" : "", l_chans, l_chans == 1 ? "" : "s", l_frames,
			(double)l_frames / l_inrate);
		printf("%s: %ld Hz, 8 bit, mono, %zu samples (%zu bytes)%s\n", l_out, l_rate, l_n,
			54 + l_n + l_pad, l_chans > 1 ? " (the channels mixed down)" : "");
		if (l_rate > 28000)
			printf("note: IML plays sounds at up to 28000 Hz\n");
		if (l_n > 262144 - 54)
			printf("note: the sound editor takes up to 262144 bytes (this is %zu)\n", 54 + l_n + l_pad);
		if (l_clipped)
			printf("note: %zu samples were too loud and clipped (try -n, or a lower -v)\n", l_clipped);
	}
	return 0;
}
