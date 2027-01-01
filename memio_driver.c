#include "memio_driver.h"
#include "g3d.h"
#include <sys/random.h>

// the machine's font, for the character plotter (fastconsole.c has its own copy of the
// table, so this one is renamed)
#define g_char_rom g_memio_char_rom
#include "char_rom.h"
#undef g_char_rom

static int g_qid_forward;
static int g_qid_backchannel;

void io_driver_startup()
{
	key_t l_key_forward = ftok("token", 'A');
	if (l_key_forward == -1) {
		fprintf(stderr, "ftok error(A)\n");
		exit(-1);
	}
	key_t l_key_backchannel = ftok("token", 'B');
	if (l_key_backchannel == -1) {
		fprintf(stderr, "ftok error(B)\n");
		exit(-1);
	}
	if ((g_qid_forward = msgget(l_key_forward, IPC_CREAT | MSQ_MODE)) == -1) {
		fprintf(stderr, "msgget error(forward)\n");
		exit(-1);
    }
	if ((g_qid_backchannel = msgget(l_key_backchannel, IPC_CREAT | MSQ_MODE)) == -1) {
		fprintf(stderr, "msgget error(backchannel)\n");
		exit(-1);
    }
}

int io_driver_qid_forward()
{
	return g_qid_forward;
}

int io_driver_qid_backchannel()
{
	return g_qid_backchannel;
}

void io_driver_shutdown()
{
	if (msgctl(g_qid_forward, IPC_RMID, NULL) == -1) {
		fprintf(stderr, "msgctl IPC_RMID(forward)\n");
		exit(-1);
	}
	if (msgctl(g_qid_backchannel, IPC_RMID, NULL) == -1) {
		fprintf(stderr, "msgctl IPC_RMID(backchannel)\n");
		exit(-1);
	}
}

void io_driver_post_forward(uint16_t a_address, uint8_t a_byte)
{
//	printf("posting forward %04X %02X\n", a_address, a_byte);
	io_message_t msg;
	msg.type = 1;
	msg.address = a_address;
	msg.byte = a_byte;
	if (msgsnd(g_qid_forward, &msg, sizeof(io_message_t) - sizeof(long), 0) == -1) {  
		fprintf(stderr, "msgsnd(forward) %s qid=%d addr=%04X byte=%02X\n", strerror(errno), g_qid_forward, msg.address, msg.byte);
		io_driver_shutdown();
		exit(-1);
	}
}

void io_driver_post_backchannel(uint16_t a_address, uint8_t a_byte)
{
	io_message_t msg;
	msg.type = 1;
	msg.address = a_address;
	msg.byte = a_byte;
	if (msgsnd(g_qid_backchannel, &msg, sizeof(io_message_t) - sizeof(long), 0) == -1) {  
		fprintf(stderr, "msgsnd(backchannel) %s qid=%d addr=%04X byte=%02X\n", strerror(errno), g_qid_backchannel, msg.address, msg.byte);
		io_driver_shutdown();
		exit(-1);
	}
}

int io_driver_wait_forward(io_message_t *a_msg)
{
	if (msgrcv(g_qid_forward, a_msg, sizeof(io_message_t), 0, IPC_NOWAIT) == -1) {
		if (errno == ENOMSG)
			return -1;
		fprintf(stderr, "msgrcv(forward) %s qid=%d\n", strerror(errno), g_qid_forward);
		exit(-1);
	}
	return 0;
}

// nonzero when the connected client wants the text console as a character stream (tconsole)
static int g_con_stream = 0;

int io_driver_wait_backchannel(io_message_t *a_msg)
{
	if (msgrcv(g_qid_backchannel, a_msg, sizeof(io_message_t), 0, IPC_NOWAIT) == -1) {
		if (errno == ENOMSG)
			return -1;
		fprintf(stderr, "msgrcv(backchannel) %s qid=%d\n", strerror(errno), g_qid_backchannel);
		exit(-1);
	}
	// every server sees the client connect and disconnect here, so this is where we learn
	// whether to stream console characters to it
	if (a_msg->address == IO_CMD_CLIENTALIVE)
		g_con_stream = (a_msg->byte == IO_CLIENT_TEXTSTREAM);
	else if (a_msg->address == IO_CMD_CLIENTDEAD)
		g_con_stream = 0;
	return 0;
}

// before a console starts a server: take away the shared memory and the two message
// queues a machine left behind (a server that was killed, or crashed), found through
// "token" in the current directory. A_WHO names the console in the messages. Returns how
// many were removed
int ipc_clean_stale(const char *a_who)
{
	int l_n = 0;
	key_t l_ka = ftok("token", 'A'), l_kb = ftok("token", 'B');
	if ((l_ka == -1) || (l_kb == -1))
		return 0;
	int l_id = shmget(l_ka, 0, 0);
	if (l_id >= 0) {
		struct shmid_ds l_ds;
		if ((shmctl(l_id, IPC_STAT, &l_ds) == 0) && l_ds.shm_nattch)
			fprintf(stderr, "%s: the old shared memory still has %lu attached (a server still running?)\n",
				a_who, (unsigned long)l_ds.shm_nattch);
		if (shmctl(l_id, IPC_RMID, NULL) == 0)
			++l_n;
	}
	key_t l_keys[2] = { l_ka, l_kb };
	for (int i = 0; i < 2; ++i) {
		l_id = msgget(l_keys[i], 0);
		if ((l_id >= 0) && (msgctl(l_id, IPC_RMID, NULL) == 0))
			++l_n;
	}
	if (l_n)
		fprintf(stderr, "%s: removed %d shared memory segment/queue(s) left from before\n", a_who, l_n);
	return l_n;
}

int con_serial_check(const char *a_who, const char *a_path)
{
	char *l_real = realpath(a_path, NULL);
	int l_bad = 1;
	if (l_real == NULL)
		fprintf(stderr, "%s: no serial port %s: %s\n", a_who, a_path, strerror(errno));
	else if (strlen(l_real) >= SERIAL_NAME_LEN)
		fprintf(stderr, "%s: the serial port's name %s is too long (%d characters at most)\n",
			a_who, l_real, SERIAL_NAME_LEN - 1);
	else if (access(l_real, R_OK | W_OK))
		fprintf(stderr, "%s: can't use %s: %s (the dialout group, on Arch uucp, gives access)\n",
			a_who, l_real, strerror(errno));
	else
		l_bad = 0;
	free(l_real);
	return l_bad;
}

void con_serial_open(int a_port, const char *a_path)
{
	if ((a_port < 0) || (a_port >= SERIAL_PORTS))
		return;
	char *l_name = (char *)mem_driver_buffer() + SHM_SERIAL_NAMES + a_port * SERIAL_NAME_LEN;
	memset(l_name, 0, SERIAL_NAME_LEN);
	if (a_path && a_path[0]) {
		char *l_real = realpath(a_path, NULL);
		const char *l_use = l_real ? l_real : a_path;	// (gone? the server says so)
		if (strlen(l_use) < SERIAL_NAME_LEN)
			strcpy(l_name, l_use);
		free(l_real);
	}
	io_driver_post_backchannel(IO_CMD_SERIAL_OPEN, a_port);
}

// memory stuff

void (*g_mem_serial_write)(uint32_t a_off, uint8_t a_byte) = NULL;

static int g_shmid;
static char *g_shm_ptr;

static int get_shm(char **a_shm_ptr)
{
	int l_shmid;
	char *l_shm_ptr;
	key_t l_key = ftok("token", 'A');
	if (l_key == -1) {
		fprintf(stderr, "ftok error\n");
		exit(-1);
	}
	if (((l_shmid = shmget(l_key, SHM_TOTAL, SHM_MODE | IPC_CREAT)) < 0) && (errno == EINVAL)) {
		// a segment left over from before the machine had 16MB (2MB): too small. Nothing
		// is attached to it any more, so take it away and make a new one
		struct shmid_ds l_ds;
		int l_old = shmget(l_key, 0, 0);
		if ((l_old >= 0) && (shmctl(l_old, IPC_STAT, &l_ds) == 0) && (l_ds.shm_segsz < SHM_TOTAL)
		    && (l_ds.shm_nattch == 0) && (shmctl(l_old, IPC_RMID, NULL) == 0)) {
			fprintf(stderr, "removed an old %lu byte shared memory segment\n", (unsigned long)l_ds.shm_segsz);
			l_shmid = shmget(l_key, SHM_TOTAL, SHM_MODE | IPC_CREAT);
		}
	}
	if (l_shmid < 0) {
		fprintf(stderr, "shmget error: %s\n", strerror(errno));
		exit(-1);
	}
	if ((l_shm_ptr = shmat(l_shmid, 0, 0)) == (void *)-1) {
		fprintf(stderr, "shmat error\n");
		exit(-1);
	}
	*a_shm_ptr = l_shm_ptr;
	return l_shmid;
}

static void window_defaults(void);
static void snd_reset(void);
static void tempo_reset(void);

void mem_driver_startup()
{
	srand(time(NULL));
	g_shmid = get_shm(&g_shm_ptr);
	window_defaults(); // windows start out unmapped
	// init soft switches
	g_shm_ptr[IOSTART + IO_VIDMODE] = 8; // Lo-res text
	g_shm_ptr[IOSTART + IO_CON_CURSOR] = 0; // cursor off
	g_shm_ptr[IOSTART + IO_CON_CURSORH] = 0;
	g_shm_ptr[IOSTART + IO_CON_CURSORV] = 0; // cursor at top left corner
	g_shm_ptr[IOSTART + IO_VIEWPAGE] = 0; // page 0 shown and drawn on
	g_shm_ptr[IOSTART + IO_DRAWPAGE] = 0;
	clock_update(); // the clock registers hold something sensible from the start
	g_shm_ptr[IOSTART + IO_GR_SPRITES_ON] = 0; // sprites off
	g_shm_ptr[IOSTART + IO_VIDBUSY] = 0; // no console drawing yet
	// the accelerators (docs/accelerators.md): all off, all zero
	memset(g_shm_ptr + IOSTART + IO_VIDCONSOLE, 0, IO_DMA_STATUS - IO_VIDCONSOLE + 1);
	memset(g_shm_ptr + IOSTART + IO_GR_LAYER, 0, IO_GR_CHAR - IO_GR_LAYER + 1);
	memset(g_shm_ptr + IOSTART + IO_GR_CHAR_SCALE, 0, IO_DMA_TABLE + 3 - IO_GR_CHAR_SCALE);
	g_shm_ptr[IOSTART + IO_GR_BLIT_MODE] = 0;
	g_shm_ptr[IOSTART + IO_SPEED] = 0; // full speed
	g_shm_ptr[IOSTART + IO_MOUSEQ_INT] = 0; // no mouse interrupts, an empty mouse queue
	g_shm_ptr[IOSTART + IO_MOUSE_CELL] = 0; // no purple mouse cell
	// the 3D hardware (docs/3d.md), but the console's own (the key map and the motion
	// totals: a console may be connected already)
	memset(g_shm_ptr + IOSTART + IO_G3_FIRST, 0, IO_KEYMAP - IO_G3_FIRST);
	g3d_reset((unsigned char *)g_shm_ptr);
	mouse_clear();
	kbd_clear(); // an empty key queue: the shared memory may still hold the size and the
	             // waiting key of a server that was killed with keys queued
	snd_reset();
	tempo_reset();
}

// IO_SPEED: when it's 1-255, hold the CPU to that many million cycles a second. The
// servers call this after running instructions, with the CPU's cycle count so far. It
// only looks at the clock about once per millisecond of emulated time, and sleeps when
// the CPU is ahead. A new speed (or a reset that restarts the count) starts the timing
// again; so does falling more than 0.1 seconds behind (no rushing to catch up). The
// messages and the speed report are in speedreport.c
// IO_TICKS: 60 a second since the server started (from io_throttle, after each batch of
// instructions; the clock is looked at every 2000 cycles or so, a fraction of a
// millisecond even at 1 MHz)
static void ticks_update(long a_cycles)
{
	static long s_last = 0;
	static struct timespec s_start;
	static int s_started = 0;
	if (s_started && (a_cycles >= s_last) && (a_cycles - s_last < 2000))
		return;
	s_last = a_cycles;
	struct timespec l_now;
	clock_gettime(CLOCK_MONOTONIC, &l_now);
	if (!s_started) {
		s_start = l_now;
		s_started = 1;
	}
	long long l_ms = (long long)(l_now.tv_sec - s_start.tv_sec) * 1000 + (l_now.tv_nsec - s_start.tv_nsec) / 1000000;
	unsigned l_t = (unsigned)(l_ms * 60 / 1000);
	g_shm_ptr[IOSTART + IO_TICKS] = l_t & 0xff;
	g_shm_ptr[IOSTART + IO_TICKS + 1] = (l_t >> 8) & 0xff;
}

void io_throttle(long a_cycles)
{
	static uint8_t s_speed = 0;
	ticks_update(a_cycles);
	static long s_base_cycles, s_check;
	static struct timespec s_base;
	uint8_t l_speed = g_shm_ptr[IOSTART + IO_SPEED];
	struct timespec l_now;

	if ((l_speed != s_speed) || (a_cycles < s_check)) {
		s_speed = l_speed;
		s_base_cycles = s_check = a_cycles;
		clock_gettime(CLOCK_MONOTONIC, &s_base);
	}
	if (l_speed == 0)
		return;
	if (a_cycles - s_check < (long)l_speed * 1000)
		return;
	s_check = a_cycles;
	clock_gettime(CLOCK_MONOTONIC, &l_now);
	long long l_elapsed = (long long)(l_now.tv_sec - s_base.tv_sec) * 1000000000LL + (l_now.tv_nsec - s_base.tv_nsec);
	long long l_target = (long long)(a_cycles - s_base_cycles) * 1000LL / l_speed; // ns
	if (l_target > l_elapsed) {
		long long l_wait = l_target - l_elapsed;
		struct timespec l_ts = { l_wait / 1000000000LL, l_wait % 1000000000LL };
		nanosleep(&l_ts, NULL);
	} else if (l_elapsed - l_target > 100000000LL) {
		s_base = l_now; // too far behind: start again from here
		s_base_cycles = a_cycles;
	}
}

// $00E400-$00FFFF is the 65816's ROM (protected), except on the Z80 machine, where it's the
// Z80's system RAM (z80_driver_startup sets this)
static int g_e400_ram = 0;

// IO_BLOCK_READ/IO_BLOCK_WRITE: move a 512 byte block between a volume file and memory.
// The buffer must be RAM (below the video buffer's end and outside the ROM); a buffer that
// isn't, or a block past the end of the file, is BLOCK_ERR_RANGE; a write to a file that
// can't be opened for writing (permissions, a read-only file system) is BLOCK_ERR_WRPROT
static void block_io(int a_write)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	char l_name[8];
	snprintf(l_name, sizeof(l_name), "vol%x", l_io[IO_BLOCK_DEVICE] & 0x0f);
	uint32_t l_block = l_io[IO_BLOCK_BLOCK] | (l_io[IO_BLOCK_BLOCK + 1] << 8);
	uint32_t l_addr = (l_io[IO_BLOCK_ADDRESS] | (l_io[IO_BLOCK_ADDRESS + 1] << 8) |
		(l_io[IO_BLOCK_ADDRESS + 2] << 16)) & MEMTOP;
	if (((l_addr + 512 > IOSTART) && (l_addr <= IOEND)) || (l_addr + 512 > ROMSTART)
	    || ((l_addr < 0x10000) && (l_addr + 512 > 0xe400) && !a_write && !g_e400_ram)) {
		l_io[IO_BLOCK_ERROR] = BLOCK_ERR_RANGE; // (the 65816 ROM at E400 can't be read into)
		return;
	}
	FILE *l_f = fopen(l_name, a_write ? "r+b" : "rb");
	if (l_f == NULL) {
		if (errno == ENOENT)
			l_io[IO_BLOCK_ERROR] = BLOCK_ERR_NOFILE;
		else if (a_write && ((errno == EACCES) || (errno == EROFS) || (errno == EPERM)))
			l_io[IO_BLOCK_ERROR] = BLOCK_ERR_WRPROT;	// a read-only volume file
		else
			l_io[IO_BLOCK_ERROR] = BLOCK_ERR_ACCESS;
		return;
	}
	uint8_t l_err = 0;
	if ((fseek(l_f, 0, SEEK_END) != 0) || ((long)(l_block + 1) * 512 > ftell(l_f)))
		l_err = BLOCK_ERR_RANGE;
	else if (fseek(l_f, (long)l_block * 512, SEEK_SET) != 0)
		l_err = BLOCK_ERR_ACCESS;
	else if (a_write) {
		if (fwrite(g_shm_ptr + l_addr, 1, 512, l_f) != 512)
			l_err = BLOCK_ERR_ACCESS;
	} else if (fread(g_shm_ptr + l_addr, 1, 512, l_f) != 512)
		l_err = BLOCK_ERR_ACCESS;
	if (fclose(l_f) != 0)
		l_err = BLOCK_ERR_ACCESS;
	l_io[IO_BLOCK_ERROR] = l_err;
}

// read the clock into the IO_CLOCK registers (all little endian)
void clock_update(void)
{
	struct timespec l_ts;
	struct tm l_tm;
	clock_gettime(CLOCK_REALTIME, &l_ts);
	time_t l_secs = l_ts.tv_sec;
	localtime_r(&l_secs, &l_tm);
	uint64_t l_epoch = (uint64_t)(int64_t)l_ts.tv_sec;
	for (int i = 0; i < 8; ++i)
		g_shm_ptr[IOSTART + IO_CLOCK_EPOCH + i] = (l_epoch >> (i * 8)) & 0xff;
	unsigned int l_ms = l_ts.tv_nsec / 1000000;
	g_shm_ptr[IOSTART + IO_CLOCK_MS] = l_ms & 0xff;
	g_shm_ptr[IOSTART + IO_CLOCK_MS + 1] = l_ms >> 8;
	g_shm_ptr[IOSTART + IO_CLOCK_HOUR] = l_tm.tm_hour;
	g_shm_ptr[IOSTART + IO_CLOCK_MINUTE] = l_tm.tm_min;
	g_shm_ptr[IOSTART + IO_CLOCK_SECOND] = l_tm.tm_sec;
	g_shm_ptr[IOSTART + IO_CLOCK_MONTH] = l_tm.tm_mon;
	g_shm_ptr[IOSTART + IO_CLOCK_DOM] = l_tm.tm_mday;
	unsigned int l_year = l_tm.tm_year + 1900;
	g_shm_ptr[IOSTART + IO_CLOCK_YEAR] = l_year & 0xff;
	g_shm_ptr[IOSTART + IO_CLOCK_YEAR + 1] = (l_year >> 8) & 0xff;
	g_shm_ptr[IOSTART + IO_CLOCK_DOW] = l_tm.tm_wday;
}

void mem_driver_shutdown()
{
	shmdt(g_shm_ptr);
}

void mem_driver_dispose_shared()
{
	shmctl(g_shmid, IPC_RMID, NULL);
}

// a console, once a server has said it is there (SERVERALIVE: its byte says which CPU): the
// CPU starts at its default speed, 16 MHz for the 68000 and the 65816, 8 MHz for the Z80.
// Other servers stay at full speed
void mem_driver_default_speed(uint8_t a_server)
{
	if ((a_server == IO_SERVER_M68K) || (a_server == IO_SERVER_65816))
		g_shm_ptr[IOSTART + IO_SPEED] = 16;
	else if (a_server == IO_SERVER_Z80)
		g_shm_ptr[IOSTART + IO_SPEED] = 8;
}

int mem_driver_shmid()
{
	return g_shmid;
}

unsigned char *mem_driver_buffer()
{
	return (unsigned char *)g_shm_ptr;
}

// shadowed memory windows. g_window[0..3] holds the 8K section number mapped at
// 0x6000, 0x8000, 0xa000 and 0xc000. Defaults map each window onto itself (unmapped).
static uint8_t g_window[4];
// IO_Z80_ACROM: windows A and C show video memory, the 8K pages g_vwindow[0] and [1]
static uint8_t g_acrom = 0;
static uint8_t g_vwindow[2];

// the Z80's ROM banks shown at 0x2000 and 0x4000 (IO_Z80_ROM_2/4: banks of 0xf00000-0xffffff)
static uint8_t g_zrom[2];

// the Z80's page map (memio_driver.h), rebuilt by z80_map_update when a window or ROM bank
// changes
int32_t g_z80_roff[64];
int32_t g_z80_woff[64];
static void z80_map_update(void);

static void window_defaults(void)
{
	int i;

	for (i = 0; i < 4; i++) {
		g_window[i] = 3 + i; // section 3 = 0x6000, 4 = 0x8000, 5 = 0xa000, 6 = 0xc000
		g_shm_ptr[IOSTART + IO_Z80_WINDOW_8 + ((i + 3) & 3)] = g_window[i];
	}
	g_acrom = 0; // windows A and C: the usual windowing; video pages 0
	g_vwindow[0] = g_vwindow[1] = 0;
	g_shm_ptr[IOSTART + IO_Z80_ACROM] = 0;
	g_shm_ptr[IOSTART + IO_Z80_WINDOW_A_VIDEO] = 0;
	g_shm_ptr[IOSTART + IO_Z80_WINDOW_C_VIDEO] = 0;
	z80_map_update();
}

// translate a CPU address to a physical address. Only 0x6000-0xe3ff is ever translated:
// the soft switch bank shows through at 0xe000-0xe3ff, and the 8K windows at 0x6000-0xdfff
// are redirected into upper memory according to the window switches.
uint32_t mem_driver_effadr(uint32_t a_address)
{
	if ((a_address < SHADOWSTART) || (a_address > SHADOWEND))
		return a_address;
	if (a_address >= IOSHADOWSTART)
		return IOSTART + (a_address - IOSHADOWSTART);
	if ((g_acrom & 0x80) && (a_address >= 0xa000)) // windows A and C onto video memory
		return VIDSTART + ((uint32_t)g_vwindow[(a_address >> 14) & 1] << 13) + (a_address & 0x1fff);
	return ((uint32_t)g_window[(a_address >> 13) - 3] << 13) | (a_address & 0x1fff);
}

static void mem_write_phys(uint32_t a_address, uint8_t a_byte);
static int g_poweroff = 0;

// the Z80's page map: where each 1K page reads from (as z80_mem_read does), and where it
// writes to when that's a plain store (mem_write_phys: RAM above the fixed ROM and below the
// soft switches, $E400-$FFFF, the video memory), or Z80_WSLOW
static void z80_map_update(void)
{
	for (int k = 0; k < 64; ++k) {
		uint32_t l_a = (uint32_t)k << 10, l_p;
		if ((l_a >= 0x2000) && (l_a < 0x6000)) // the ROM banks
			l_p = Z80_XROM + ((uint32_t)g_zrom[(l_a >> 13) - 1] << 13) + (l_a & 0x1fff);
		else
			l_p = mem_driver_effadr(l_a);
		g_z80_roff[k] = (int32_t)l_p - (int32_t)l_a;
		int l_fast = (l_a >= 0x6000) && (l_a < IOSHADOWSTART || l_a >= 0xe400)
		    && (((l_p > Z80_ROM_END) && (l_p + 0x3ff < IOSTART)) || ((l_p > IOEND) && (l_p < ROMSTART)));
		g_z80_woff[k] = l_fast ? g_z80_roff[k] : Z80_WSLOW;
	}
}

// ---- graphics: the blitter and the sprites (docs/advanced-graphics.md) ----

// the size of graphics mode A_MODE, and 1 for 16 bit pixels (0 for 4 bit ones); 0 if it
// isn't a graphics mode
static int gr_size(int a_mode, int *a_w, int *a_h, int *a_deep)
{
	static const int l_w[4] = { 120, 240, 480, 960 }, l_h[4] = { 68, 136, 272, 544 };
	if ((a_mode < 0) || (a_mode > 6))
		return 0;
	*a_w = l_w[a_mode % 4];
	*a_h = l_h[a_mode % 4];
	*a_deep = (a_mode >= 4);
	return 1;
}

static int16_t le16(const unsigned char *a_p)
{
	return (int16_t)(a_p[0] | (a_p[1] << 8));
}

static uint32_t le24(const unsigned char *a_p)
{
	return a_p[0] | (a_p[1] << 8) | (a_p[2] << 16);
}

// a pixel of the screen (a color number in modes 0-3, the whole 16 bit word in modes 4-6)
static unsigned gr_get(int a_deep, int a_w, int a_x, int a_y)
{
	unsigned char *l_v = (unsigned char *)g_shm_ptr + vid_draw_base((unsigned char *)g_shm_ptr);
	if (a_deep) {
		int l_a = (a_y * a_w + a_x) * 2;
		return l_v[l_a] | (l_v[l_a + 1] << 8);
	}
	uint8_t l_b = l_v[(a_y * a_w + a_x) / 2];
	return (a_x & 1) ? (l_b & 0x0f) : (l_b >> 4);
}

static void gr_put(int a_deep, int a_w, int a_x, int a_y, unsigned a_c)
{
	unsigned char *l_v = (unsigned char *)g_shm_ptr + vid_draw_base((unsigned char *)g_shm_ptr);
	if (a_deep) {
		int l_a = (a_y * a_w + a_x) * 2;
		l_v[l_a] = a_c & 0xff;
		l_v[l_a + 1] = (a_c >> 8) & 0xff;
		return;
	}
	unsigned char *l_b = &l_v[(a_y * a_w + a_x) / 2];
	if (a_x & 1)
		*l_b = (*l_b & 0xf0) | (a_c & 0x0f);
	else
		*l_b = (*l_b & 0x0f) | ((a_c & 0x0f) << 4);
}

// IO_RANDBYTE: the kernel's cryptographically secure generator, fetched a block at a time
// so that most bytes cost no system call. There is no weaker fallback: if the kernel can't
// supply them, the server stops
static uint8_t secure_random_byte(void)
{
	static uint8_t l_pool[256];
	static size_t l_used = sizeof(l_pool);
	if (l_used == sizeof(l_pool)) {
		size_t l_got = 0;
		while (l_got < sizeof(l_pool)) {
			ssize_t l_n = getrandom(l_pool + l_got, sizeof(l_pool) - l_got, 0);
			if (l_n > 0) {
				l_got += l_n;
			} else if (errno != EINTR) {
				perror("getrandom");
				exit(-1);
			}
		}
		l_used = 0;
	}
	uint8_t l_byte = l_pool[l_used];
	l_pool[l_used++] = 0; // a byte handed out isn't kept
	return l_byte;
}

// IO_GR_BLIT: copy (or XOR) the region X1,Y1-X2,Y2 to DX,DY
// IO_GR_NEARCOLOR_LATCH: IO_GR_NEARCOLOR becomes a color near it (the nearcolor test
// program's step): red, green and blue each stay the same half the time, or move 1 up or
// down (a quarter of the time each), kept 0-15. The result is 12 bits, $0RGB, and always
// differs from the starting color's 12 bits: a step that changes nothing is drawn again
static int near_step(int a_v)
{
	a_v += (rand() & 1) * ((rand() & 1) ? -1 : 1);
	return (a_v < 0) ? 0 : ((a_v > 0xf) ? 0xf : a_v);
}

static void gr_nearcolor(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	int l_old = (l_io[IO_GR_NEARCOLOR] | (l_io[IO_GR_NEARCOLOR + 1] << 8)) & 0xfff;
	int l_c;
	do {
		int l_r = near_step((l_old >> 8) & 0xf);
		int l_g = near_step((l_old >> 4) & 0xf);
		int l_b = near_step(l_old & 0xf);
		l_c = (l_r << 8) | (l_g << 4) | l_b;
	} while (l_c == l_old);
	l_io[IO_GR_NEARCOLOR] = l_c & 0xff;
	l_io[IO_GR_NEARCOLOR + 1] = l_c >> 8;
}

static void gr_blit(void)
{
	static uint16_t l_tmp[960 * 544];	// (mode 3 is the biggest)
	unsigned char *l_io = (unsigned char *)g_shm_ptr + IOSTART;
	int l_w, l_h, l_deep;
	int l_op = l_io[IO_GR_BLIT_MODE];
	if ((l_op < 1) || (l_op > 5) || !gr_size(l_io[IO_VIDMODE], &l_w, &l_h, &l_deep))
		return;
	int x1 = le16(l_io + IO_GR_BLIT_X1), y1 = le16(l_io + IO_GR_BLIT_Y1);
	int x2 = le16(l_io + IO_GR_BLIT_X2), y2 = le16(l_io + IO_GR_BLIT_Y2);
	int dx = le16(l_io + IO_GR_BLIT_DX), dy = le16(l_io + IO_GR_BLIT_DY);
	unsigned l_color = (uint16_t)le16(l_io + IO_GR_BLIT_COLOR) & (l_deep ? 0xffff : 0x0f);	// (the whole word, as PLOT stores it)
	if (l_op == 5) {
		// fill the rectangle X1,Y1-X2,Y2 (the part on the screen) with the color
		if (x1 < 0) x1 = 0;
		if (y1 < 0) y1 = 0;
		if (x2 >= l_w) x2 = l_w - 1;
		if (y2 >= l_h) y2 = l_h - 1;
		for (int y = y1; y <= y2; ++y)
			for (int x = x1; x <= x2; ++x)
				gr_put(l_deep, l_w, x, y, l_color);
		return;
	}
	if (l_op >= 3) {
		// from a picture in memory: pixel X,Y of it is at SRC + Y x STRIDE + X x 2 (or
		// its X / 2th byte, high half first, in the 16 color modes). Its region X1,Y1-
		// X2,Y2 goes to DX,DY; mode 4 leaves out the pixels of the color
		uint32_t l_src = le24(l_io + IO_GR_BLIT_SRC);
		int l_stride = (uint16_t)le16(l_io + IO_GR_BLIT_STRIDE);
		for (int y = y1; y <= y2; ++y) {
			int ty = dy + (y - y1);
			if ((ty < 0) || (ty >= l_h))
				continue;
			for (int x = x1; x <= x2; ++x) {
				int tx = dx + (x - x1);
				if ((tx < 0) || (tx >= l_w))
					continue;
				unsigned c;
				if (l_deep) {
					const unsigned char *l_m = (const unsigned char *)g_shm_ptr;
					uint32_t a = (l_src + y * l_stride + x * 2) & MEMTOP;
					c = l_m[a] | (l_m[(a + 1) & MEMTOP] << 8);
				} else {
					uint8_t b = g_shm_ptr[(l_src + y * l_stride + x / 2) & MEMTOP];
					c = (x & 1) ? (b & 0x0f) : (b >> 4);
				}
				if ((l_op == 4) && (c == l_color))
					continue;
				gr_put(l_deep, l_w, tx, ty, c);
			}
		}
		return;
	}
	// the part of the region that is on the screen (the destination moves with it)
	if (x1 < 0) { dx -= x1; x1 = 0; }
	if (y1 < 0) { dy -= y1; y1 = 0; }
	if (x2 >= l_w) x2 = l_w - 1;
	if (y2 >= l_h) y2 = l_h - 1;
	if ((x2 < x1) || (y2 < y1))
		return;
	int l_cw = x2 - x1 + 1, l_ch = y2 - y1 + 1;
	for (int y = 0; y < l_ch; ++y)
		for (int x = 0; x < l_cw; ++x)
			l_tmp[y * l_cw + x] = gr_get(l_deep, l_w, x1 + x, y1 + y);
	for (int y = 0; y < l_ch; ++y) {
		int ty = dy + y;
		if ((ty < 0) || (ty >= l_h))
			continue;
		for (int x = 0; x < l_cw; ++x) {
			int tx = dx + x;
			if ((tx < 0) || (tx >= l_w))
				continue;
			unsigned c = l_tmp[y * l_cw + x];
			if (l_op == 2)
				c ^= gr_get(l_deep, l_w, tx, ty);
			gr_put(l_deep, l_w, tx, ty, c);
		}
	}
}

// IO_GR_CHAR: character A_C of the machine's font at DX,DY in COLOR (background CHAR_BG
// unless its bit 15 is set), CHAR_SCALE times the size; DX moves on past it
static void gr_char(uint8_t a_c)
{
	unsigned char *l_io = (unsigned char *)g_shm_ptr + IOSTART;
	int l_w, l_h, l_deep;
	if (!gr_size(l_io[IO_VIDMODE], &l_w, &l_h, &l_deep))
		return;
	int l_x = le16(l_io + IO_GR_BLIT_DX), l_y = le16(l_io + IO_GR_BLIT_DY);
	int l_s = l_io[IO_GR_CHAR_SCALE];
	if (l_s < 1)
		l_s = 1;
	if (l_s > 8)
		l_s = 8;
	unsigned l_mask = l_deep ? 0x1fff : 0x0f;	// (bit 12: fill mode)
	unsigned l_fg = (uint16_t)le16(l_io + IO_GR_BLIT_COLOR) & l_mask;
	uint16_t l_bgw = (uint16_t)le16(l_io + IO_GR_CHAR_BG);
	int l_bgon = !(l_bgw & 0x8000);
	unsigned l_bg = l_bgw & l_mask;
	for (int r = 0; r < 8; ++r) {
		uint8_t l_bits = g_memio_char_rom[a_c][r];
		for (int c = 0; c < 6; ++c) {
			int l_on = (l_bits << (c + 2)) & 0x80;	// (bit 5 is the leftmost)
			if (!l_on && !l_bgon)
				continue;
			unsigned l_col = l_on ? l_fg : l_bg;
			for (int sy = 0; sy < l_s; ++sy) {
				int y = l_y + r * l_s + sy;
				if ((y < 0) || (y >= l_h))
					continue;
				for (int sx = 0; sx < l_s; ++sx) {
					int x = l_x + c * l_s + sx;
					if ((x >= 0) && (x < l_w))
						gr_put(l_deep, l_w, x, y, l_col);
				}
			}
		}
	}
	l_x += 6 * l_s;
	l_io[IO_GR_BLIT_DX] = l_x & 0xff;
	l_io[IO_GR_BLIT_DX + 1] = (l_x >> 8) & 0xff;
}

// IO_MATH_OP
static void math_op(uint8_t a_op)
{
	unsigned char *l_io = (unsigned char *)g_shm_ptr + IOSTART;
	uint32_t a = l_io[IO_MATH_A] | (l_io[IO_MATH_A + 1] << 8) | (l_io[IO_MATH_A + 2] << 16) | ((uint32_t)l_io[IO_MATH_A + 3] << 24);
	uint16_t b = l_io[IO_MATH_B] | (l_io[IO_MATH_B + 1] << 8);
	uint32_t l_res = a;
	uint16_t l_rem = b;
	l_io[IO_MATH_STATUS] = 0;
	switch (a_op) {
		case 1: l_res = (uint32_t)(a & 0xffff) * b; break;
		case 2: l_res = (uint32_t)((int32_t)(int16_t)(a & 0xffff) * (int16_t)b); break;
		case 3:
			if (b == 0) { l_io[IO_MATH_STATUS] = 0x80; return; }
			l_res = a / b;
			l_rem = a % b;
			break;
		case 4:
			if (b == 0) { l_io[IO_MATH_STATUS] = 0x80; return; }
			if (((int32_t)a == INT32_MIN) && ((int16_t)b == -1)) {
				l_res = a;		// (the one quotient that doesn't fit: left as it is)
				l_rem = 0;
				break;
			}
			l_res = (uint32_t)((int32_t)a / (int16_t)b);
			l_rem = (uint16_t)((int32_t)a % (int16_t)b);
			break;
		default:
			return;
	}
	for (int i = 0; i < 4; ++i)
		l_io[IO_MATH_A + i] = (l_res >> (i * 8)) & 0xff;
	l_io[IO_MATH_B] = l_rem & 0xff;
	l_io[IO_MATH_B + 1] = l_rem >> 8;
}

// can DMA write the bytes A to A + N - 1? Not ROM, not the soft switches
static int dma_writable(uint32_t a_a, uint32_t a_n)
{
	uint32_t l_end = a_a + a_n;		// (just past)
	if (l_end > MEMTOP + 1)
		return 0;
	if ((a_a < 0x10000) && (l_end > 0xe400) && !g_e400_ram)
		return 0;			// the 65816's ROM
	if ((l_end > IOSTART) && (a_a <= IOEND))
		return 0;			// the soft switches
	if (l_end > ROMSTART)
		return 0;			// the ROM
	return 1;
}

int mem_driver_writable(uint32_t a_a, uint32_t a_n)
{
	return dma_writable(a_a, a_n);
}

// IO_DMA: do the parameter block at IO_DMA_TABLE
static void dma(void)
{
	unsigned char *l_io = (unsigned char *)g_shm_ptr + IOSTART;
	unsigned char *m = (unsigned char *)g_shm_ptr;
	uint32_t l_t = le24(l_io + IO_DMA_TABLE);
	l_io[IO_DMA_STATUS] = 0x80;
	if (l_t + 16 > MEMTOP + 1)
		return;
	int l_mode = m[l_t];
	uint32_t l_src = le24(m + l_t + 2), l_dst = le24(m + l_t + 6), l_len = le24(m + l_t + 10);
	uint16_t l_val = m[l_t + 14] | (m[l_t + 15] << 8);
	if (!dma_writable(l_dst, l_len))
		return;
	switch (l_mode) {
		case 1:				// copy (the two may overlap)
			if (l_src + l_len > MEMTOP + 1)
				return;
			memmove(m + l_dst, m + l_src, l_len);
			break;
		case 2:				// fill with a byte
			memset(m + l_dst, l_val & 0xff, l_len);
			break;
		case 3:				// fill with a word, low byte first
			for (uint32_t i = 0; i < l_len; ++i)
				m[l_dst + i] = (i & 1) ? (l_val >> 8) : (l_val & 0xff);
			break;
		default:
			return;
	}
	l_io[IO_DMA_STATUS] = 0;
}

int sprites_apply(const unsigned char *a_mem, uint16_t *a_pix, int a_w, int a_h)
{
	if (a_mem[IOSTART + IO_GR_SPRITES_ON] != 0x80)
		return 0;
	uint32_t l_t = le24(a_mem + IOSTART + IO_GR_SPRITE_TABLE) & MEMTOP;
	if (l_t + 2 > MEMTOP)
		return 1;
	int l_n = a_mem[l_t];
	if (l_n > GR_SPRITES_MAX)
		return 1;		// too many: none are shown
	uint32_t l_s = l_t + 2;
	for (int i = 0; i < l_n; ++i) {
		if (l_s + 14 > MEMTOP + 1)
			break;
		const unsigned char *l_p = a_mem + l_s;
		int l_size = l_p[0];
		int l_cm = l_p[2];
		// +1 bit 7: shown; bit 6: the pixels are at the address in +14 (4 bytes), not
		// right there
		uint32_t l_data = (l_p[1] & 0x40) ? (le24(l_p + 14) & MEMTOP) : l_s + 14;
		if ((l_p[1] & 0x80) && ((l_size == 8) || (l_size == 16) || (l_size == 32)) && ((l_cm == 1) || (l_cm == 2))
		    && (l_data + l_size * l_size * 2 <= MEMTOP + 1)) {
			int l_x = le16(l_p + 4), l_y = le16(l_p + 6);
			unsigned l_key = (l_p[12] | (l_p[13] << 8)) & 0x0fff;
			const unsigned char *l_d = a_mem + l_data;
			for (int r = 0; r < l_size; ++r) {
				int y = l_y + r;
				if ((y < 0) || (y >= a_h)) {
					l_d += l_size * 2;
					continue;
				}
				for (int c = 0; c < l_size; ++c, l_d += 2) {
					int x = l_x + c;
					unsigned l_c = (l_d[0] | (l_d[1] << 8)) & 0x0fff;
					if ((x < 0) || (x >= a_w) || (l_c == l_key))
						continue;
					if (l_cm == 1)
						a_pix[y * a_w + x] = l_c;
					else
						a_pix[y * a_w + x] ^= l_c;
				}
			}
		}
		uint32_t l_next = le24(l_p + 8) & MEMTOP;
		if (l_next == 0)
			break;
		l_s = l_next;
	}
	return 1;
}

// the tile layer under the video memory (docs/accelerators.md): in its window, a video
// memory pixel of the overlay color shows the layer instead
static void layer_apply(const unsigned char *a_mem, uint16_t *a_pix, int a_w, int a_h)
{
	uint32_t l_d = le24(a_mem + IOSTART + IO_GR_LAYER) & MEMTOP;
	if ((l_d == 0) || (l_d + 24 > MEMTOP + 1))
		return;
	const unsigned char *p = a_mem + l_d;
	int l_size = p[1];
	int l_shift = (l_size == 8) ? 3 : (l_size == 16) ? 4 : (l_size == 32) ? 5 : (l_size == 64) ? 6 : 0;
	if (!(p[0] & 0x80) || !l_shift)		// (8, 16, 32 or 64 pixels square)
		return;
	int l_mw = (uint16_t)le16(p + 2), l_mh = (uint16_t)le16(p + 4);
	int l_sx = le16(p + 6), l_sy = le16(p + 8);
	int l_top = le16(p + 10), l_bot = le16(p + 12);
	uint32_t l_map = le24(p + 14) & MEMTOP, l_set = le24(p + 18) & MEMTOP;
	unsigned l_key = (p[22] | (p[23] << 8)) & 0x0fff;
	if (l_top < 0)
		l_top = 0;
	if (l_bot > a_h)
		l_bot = a_h;
	for (int y = l_top; y < l_bot; ++y) {
		int my = l_sy + (y - l_top);		// the row of the map's pixels
		for (int x = 0; x < a_w; ++x) {
			uint16_t *l_px = &a_pix[y * a_w + x];
			if (*l_px != l_key)
				continue;			// the video memory is on top here
			int mx = l_sx + x;
			if ((mx < 0) || (my < 0) || ((mx >> l_shift) >= l_mw) || ((my >> l_shift) >= l_mh)) {
				*l_px = 0;			// (outside the map: black)
				continue;
			}
			uint32_t l_ta = (l_map + (my >> l_shift) * l_mw + (mx >> l_shift)) & MEMTOP;
			uint32_t l_pa = (l_set + (uint32_t)a_mem[l_ta] * l_size * l_size * 2
			    + ((my & (l_size - 1)) * l_size + (mx & (l_size - 1))) * 2) & MEMTOP;
			*l_px = (a_mem[l_pa] | (a_mem[(l_pa + 1) & MEMTOP] << 8)) & 0x0fff;
		}
	}
}

void video_compose(const unsigned char *a_mem, uint16_t *a_pix, int a_w, int a_h)
{
	const unsigned char *l_v = a_mem + vid_view_base(a_mem);
	// fill mode: a pixel with bit 12 set ($1RGB) paints its color over every pixel that
	// is $0000 after it, up to the end of the scan line. Any other nonzero pixel turns
	// fill mode off; another fill pixel starts it again with its own color. Bits 13-15
	// are ignored.
	for (int y = 0; y < a_h; ++y) {
		int l_fill = 0;		// the fill color
		int l_on = 0;		// fill mode on?
		for (int x = 0; x < a_w; ++x) {
			int i = y * a_w + x;
			uint16_t w = l_v[i * 2] | (l_v[i * 2 + 1] << 8);
			if (w & 0x1000) {
				l_fill = w & 0x0fff;
				l_on = 1;
			} else if (w != 0) {
				l_on = 0;
			} else if (l_on) {
				a_pix[i] = l_fill;
				continue;
			}
			a_pix[i] = w & 0x0fff;
		}
	}
	layer_apply(a_mem, a_pix, a_w, a_h);
	sprites_apply(a_mem, a_pix, a_w, a_h);
	// the screen tint (docs/3d.md): every pixel blended toward IO_VID_TINT by
	// IO_VID_TINT_AMT / 255
	unsigned l_amt = a_mem[IOSTART + IO_VID_TINT_AMT];
	if (l_amt) {
		unsigned l_t = (a_mem[IOSTART + IO_VID_TINT] | (a_mem[IOSTART + IO_VID_TINT + 1] << 8)) & 0x0fff;
		unsigned tr = (l_t >> 8) & 15, tg = (l_t >> 4) & 15, tb = l_t & 15, l_keep = 255 - l_amt;
		for (int i = 0; i < a_w * a_h; ++i) {
			unsigned c = a_pix[i];
			unsigned r = (((c >> 8) & 15) * l_keep + tr * l_amt + 127) / 255;
			unsigned g = (((c >> 4) & 15) * l_keep + tg * l_amt + 127) / 255;
			unsigned b = ((c & 15) * l_keep + tb * l_amt + 127) / 255;
			a_pix[i] = (r << 8) | (g << 4) | b;
		}
	}
}	// IO_POWEROFF was written

int mem_driver_poweroff()
{
	return g_poweroff;
}

void mem_driver_request_poweroff()
{
	g_poweroff = 1;
}

static void mouse_irq_update(void);
static void mouse_dequeue(void);
static void snd_write(uint32_t a_off, uint8_t a_byte);
static void tempo_write(uint32_t a_off, uint8_t a_byte);
static void snd_reset(void);

void mem_driver_write(uint32_t a_address, uint8_t a_byte)
{
	if ((a_address - SHADOWSTART) <= (SHADOWEND - SHADOWSTART)) // unsigned compare: 0x6000-0xe3ff
		a_address = mem_driver_effadr(a_address);
	mem_write_phys(a_address, a_byte);
}

static void mem_write_phys(uint32_t a_address, uint8_t a_byte)
{
	// fast path: everything below the I/O area is plain RAM (or ROM that can't be written)
	if (a_address < IOSTART) {
		if ((a_address >= 0xe400) && (a_address <= 0xffff) && !g_e400_ram)
			return; // no write to ROM (the 65816's; the Z80's RAM)
		g_shm_ptr[a_address] = a_byte;
		return;
	}

	// dealbreakers, check these right off the bat
	if (a_address > MEMTOP)
		return; // no memory there
	if (a_address >= ROMSTART)
		return; // no write to ROM (F0-FF)
	if (a_address > IOEND) {
		g_shm_ptr[a_address] = a_byte; // the video memory (E0-EF) is plain RAM
		return;
	}
		
	// the FPU's data registers, $C0-$FF (FPASCII, FPINT, FACC, FARG), are plain memory:
	// store them at once (each real operation writes 20 bytes here)
	if ((a_address >= FPASCII) && (a_address <= FPARGUMENT + 15)) {
		g_shm_ptr[a_address] = a_byte;
		return;
	}

	// the mouse: $07-$0f. The event registers can't be written
	if ((a_address >= IOSTART + IO_MOUSEQ_INT) && (a_address <= IOSTART + IO_MOUSEQ_CLEAR)) {
		if (a_address == IOSTART + IO_MOUSEQ_INT) {
			g_shm_ptr[a_address] = (a_byte & 0x80) ? 0x80 : 0x00;
			mouse_irq_update();
		} else if (a_address == IOSTART + IO_MOUSE_STROBE) {
			mouse_dequeue();
		} else if (a_address == IOSTART + IO_MOUSEQ_CLEAR) {
			mouse_clear();
		}
		return;
	}

	// sound: $100-$128 (docs/audio.md); the play positions ($180-$1DF) are read only
	if ((a_address >= IOSTART + IO_SND_REG_READ) && (a_address <= IOSTART + IO_SND_MIX)) {
		snd_write(a_address - IOSTART, a_byte);
		return;
	}
	if ((a_address >= IOSTART + IO_SND_POSITION) && (a_address < IOSTART + IO_SND_POSITION + 3 * SND_VOICES))
		return;
	// the tempo lock: $140-$14B
	if ((a_address >= IOSTART + IO_TEMPO_ENABLE) && (a_address <= IOSTART + IO_TEMPO_QPM)) {
		tempo_write(a_address - IOSTART, a_byte);
		return;
	}

	// the serial ports: $160-$17F (serial.c)
	if ((a_address >= IOSTART + IO_SER_STATUS) && (a_address < IOSTART + IO_SER_ADDRESS + 4)) {
		if (g_mem_serial_write)
			g_mem_serial_write(a_address - IOSTART, a_byte);
		return;
	}

	// the 3D hardware: $200-$2FF (g3d.c)
	if ((a_address >= IOSTART + IO_G3_FIRST) && (a_address <= IOSTART + IO_G3_LAST)) {
		if (g3d_write(a_address - IOSTART, a_byte))
			g_shm_ptr[a_address] = a_byte;
		return;
	}

	// soft switch functions
	if (a_address == IOSTART + IO_KEYQ_DEQUEUE) {
		kbd_dequeue();
	} else if (a_address == IOSTART + IO_KEYQ_CLEAR) {
		kbd_clear();
	} else if (a_address == IOSTART + IO_KEYQ_FIND) {
		g_shm_ptr[IOSTART + IO_KEYQ_FOUND] = kbd_remove(a_byte);
	} else if (a_address == IOSTART + IO_CON_CLS) {
		con_cls();
	} else if (a_address == IOSTART + IO_CON_REGISTER) {
		con_register();
	} else if (a_address == IOSTART + IO_CON_CR) {
		con_cr();
	} else if (a_address == IOSTART + IO_VIDMODE) {
		// if we're on the text screen, reset the cursor to the top left
		if (a_byte >= 8) {
			g_shm_ptr[IOSTART + IO_CON_CURSORH] = 0;
			g_shm_ptr[IOSTART + IO_CON_CURSORV] = 0;
		}
	} else if ((a_address == IOSTART + IO_VIEWPAGE) || (a_address == IOSTART + IO_DRAWPAGE)) {
		a_byte &= VIDPAGES - 1;	// pages 0-3
	} else if (a_address == IOSTART + IO_Z80_WINDOW_6) {
		g_window[0] = a_byte;
		z80_map_update();
	} else if (a_address == IOSTART + IO_Z80_WINDOW_8) {
		g_window[1] = a_byte;
		z80_map_update();
	} else if (a_address == IOSTART + IO_Z80_WINDOW_A) {
		g_window[2] = a_byte;
		z80_map_update();
	} else if (a_address == IOSTART + IO_Z80_WINDOW_C) {
		g_window[3] = a_byte;
		z80_map_update();
	} else if (a_address == IOSTART + IO_Z80_ACROM) {
		a_byte &= 0x80;
		g_acrom = a_byte;
		z80_map_update();
	} else if ((a_address == IOSTART + IO_Z80_WINDOW_A_VIDEO) || (a_address == IOSTART + IO_Z80_WINDOW_C_VIDEO)) {
		a_byte &= 0x7f;	// 128 pages of 8K: 0xe00000-0xefffff
		g_vwindow[a_address - (IOSTART + IO_Z80_WINDOW_A_VIDEO)] = a_byte;
		z80_map_update();
	} else if ((a_address == IOSTART + IO_Z80_ROM_2) || (a_address == IOSTART + IO_Z80_ROM_4)) {
		a_byte &= 0x7f;	// 128 banks of 8K
		g_zrom[a_address - (IOSTART + IO_Z80_ROM_2)] = a_byte;
		z80_map_update();
	} else if (a_address == IOSTART + IO_BLOCK_READ) {
		block_io(0);
	} else if (a_address == IOSTART + IO_BLOCK_WRITE) {
		block_io(1);
	} else if (a_address == IOSTART + IO_CLOCK_UPDATE) {
		clock_update();
	} else if (a_address == IOSTART + IO_GR_BLIT) {
		gr_blit();
	} else if (a_address == IOSTART + IO_GR_NEARCOLOR_LATCH) {
		gr_nearcolor();
	} else if (a_address == IOSTART + IO_GR_CHAR) {
		gr_char(a_byte);
	} else if (a_address == IOSTART + IO_MATH_OP) {
		math_op(a_byte);
	} else if (a_address == IOSTART + IO_DMA) {
		dma();
	} else if (a_address == IOSTART + IO_POWEROFF) {
		g_poweroff = 1;		// the server sees it after its batch of instructions
	} else if (a_address == IOSTART + IO_RANDBYTE) {
		a_byte = secure_random_byte();
		// and then fall through to where we write it out below
	} else if (a_address == IOSTART + IO_FP_INIT_CONSTANT) {
		fp_init_constant(a_byte);
	} else if (a_address == IOSTART + IO_FP_TO_ASCII) {
		fp_to_ascii(a_byte);
	} else if (a_address == IOSTART + IO_FP_MULTIPLY) {
		fp_multiply(a_byte);
	} else if (a_address == IOSTART + IO_FP_DIVIDE) {
		fp_divide(a_byte);
	} else if (a_address == IOSTART + IO_FP_ADD) {
		fp_add(a_byte);
	} else if (a_address == IOSTART + IO_FP_SUBTRACT) {
		fp_subtract(a_byte);
	} else if (a_address == IOSTART + IO_FP_LN) {
		fp_ln(a_byte);
	} else if (a_address == IOSTART + IO_FP_EXP) {
		fp_exp(a_byte);
	} else if (a_address == IOSTART + IO_FP_ILOAD) {
		fp_iload(a_byte);
	} else if (a_address == IOSTART + IO_FP_ISAVE) {
		fp_isave(a_byte);
	} else if (a_address == IOSTART + IO_FP_SIN) {
		fp_sin(a_byte);
	} else if (a_address == IOSTART + IO_FP_COS) {
		fp_cos(a_byte);
	} else if (a_address == IOSTART + IO_FP_TAN) {
		fp_tan(a_byte);
	} else if (a_address == IOSTART + IO_FP_ATN) {
		fp_atn(a_byte);
	} else if (a_address == IOSTART + IO_FP_POWER) {
		fp_power(a_byte);
	} else if (a_address == IOSTART + IO_FP_COMPARE) {
		fp_compare(a_byte);
	} else if (a_address == IOSTART + IO_FP_FROM_ASCII) {
		fp_from_ascii(a_byte);
	} else if (a_address == IOSTART + IO_FP_TO_ASCII_G) {
		fp_to_ascii_g(a_byte);
	} else if (a_address == IOSTART + IO_FP_FUNC) {
		fp_func(a_byte);
	} else if (a_address == IOSTART + IO_FP_CLASSIFY) {
		fp_classify(a_byte);
	} else if (a_address == IOSTART + IO_FP_ISAVE_CHECKED) {
		fp_isave_checked(a_byte);
	} else if (a_address == IOSTART + IO_FP_TO_ASCII_F) {
		fp_to_ascii_fe(a_byte, 0);
	} else if (a_address == IOSTART + IO_FP_TO_ASCII_E) {
		fp_to_ascii_fe(a_byte, 1);
	}
	
	g_shm_ptr[a_address] = a_byte;
	
	// addresses we need to report to the console
	switch (a_address) {
		case IOSTART + IO_VIDMODE:
			io_driver_post_forward(a_address - IOSTART, a_byte);
			break;
		default:
			break;
	}
}

uint8_t mem_driver_read(uint32_t a_address)
{
	// protect reading out of memory range
	a_address &= MEMTOP;
	if ((a_address - SHADOWSTART) <= (SHADOWEND - SHADOWSTART)) // unsigned compare: 0x6000-0xe3ff
		a_address = mem_driver_effadr(a_address);
	return g_shm_ptr[a_address];
}

// the mouse queue: a ring of MOUSEQ_MAX events; the first one is shown in the soft switches
typedef struct {
	uint8_t kind, button;
	uint16_t x, y;
} mouse_event_t;
static mouse_event_t g_mouse_q[MOUSEQ_MAX];
static int g_mouse_head = 0, g_mouse_n = 0;
static uint16_t g_mouse_x = 0, g_mouse_y = 0;	// from IO_CMD_MOUSE_X/Y, for the next event
volatile int g_mem_irq_line = 0;

static void snd_present(void);

// the interrupt line: the mouse's queue, or a sound interrupt waiting
static void mouse_irq_update(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	g_mem_irq_line = ((g_mouse_n > 0) && (l_io[IO_MOUSEQ_INT] & 0x80))
	    || ((l_io[IO_SND_INT] & 0x80) && (l_io[IO_SND_INT_STROBE] & 0x80))
	    || ((l_io[IO_TEMPO_ENABLE] & 0x80) && (l_io[IO_TEMPO_PULSE_STROBE] & 0x80))
	    || (l_io[IO_SER_PORTS] & 0xf0);
}

void mem_irq_update(void)
{
	mouse_irq_update();
}

// ---- sound (docs/audio.md): the server's side. fconsole plays the voices and holds their
// registers; the server keeps a copy of each value written (so IO_SND_REG_READ answers at
// once), passes every write on (IO_CMD_SND_*), and turns IO_CMD_SND_END into interrupts
static uint32_t g_snd_reg[SND_VOICES][SND_REGS];
static uint32_t g_snd_pending = 0;	// voices that ended, their interrupts not yet shown

static uint32_t le32(const uint8_t *a_p)
{
	return a_p[0] | (a_p[1] << 8) | (a_p[2] << 16) | ((uint32_t)a_p[3] << 24);
}

// the next waiting sound interrupt into IO_SND_INT_STROBE/SOURCE (if none is showing)
static void snd_present(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	if (!(l_io[IO_SND_INT_STROBE] & 0x80) && g_snd_pending) {
		int v = 0;
		while (!(g_snd_pending & (1u << v)))
			++v;
		g_snd_pending &= ~(1u << v);
		l_io[IO_SND_INT_SOURCE] = v;
		l_io[IO_SND_INT_STROBE] = 0x80;
	}
	mouse_irq_update();
}

static void snd_write(uint32_t a_off, uint8_t a_byte)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	int v = a_byte & 0x1f;
	switch (a_off) {
	case IO_SND_REG_READ: {
		int r = l_io[IO_SND_REG_SELECT];
		uint32_t l_val = 0;
		if (r < SND_REGS)
			l_val = g_snd_reg[v][r];
		else if (r == SND_REG_POSITION)	// where it's playing, as the console last wrote it
			l_val = l_io[IO_SND_POSITION + 3 * v] | (l_io[IO_SND_POSITION + 3 * v + 1] << 8)
			    | (l_io[IO_SND_POSITION + 3 * v + 2] << 16);
		for (int i = 0; i < 4; ++i)
			l_io[IO_SND_REG + i] = (l_val >> (8 * i)) & 0xff;
		return;
	}
	case IO_SND_REG_WRITE: {
		int r = l_io[IO_SND_REG_SELECT];
		if (r >= SND_REGS)	// (the position can't be written)
			return;
		uint32_t l_val = le32(l_io + IO_SND_REG) & ((r < 4) ? 0xffffff : 0xffff);
		g_snd_reg[v][r] = l_val;
		for (int i = 0; i < 3; ++i)
			io_driver_post_forward(IO_CMD_SND_VALUE + i, (l_val >> (8 * i)) & 0xff);
		io_driver_post_forward(IO_CMD_SND_SETREG + r, v);
		return;
	}
	case IO_SND_TRIGGER:
		io_driver_post_forward(IO_CMD_SND_TRIGGER, v);
		return;
	case IO_SND_RELEASE:
		io_driver_post_forward(IO_CMD_SND_RELEASE, v);
		return;
	case IO_SND_OFF:
		io_driver_post_forward(IO_CMD_SND_OFF, v);
		return;
	case IO_SND_ON:
		l_io[IO_SND_ON] = (a_byte & 0x80) ? 0x80 : 0x00;
		if (a_byte & 0x80)
			memset(g_snd_reg, 0, sizeof(g_snd_reg));	// on: the voice registers cleared
		io_driver_post_forward(IO_CMD_SND_ON, l_io[IO_SND_ON]);
		return;
	case IO_SND_ALLNOTESOFF:
		io_driver_post_forward(IO_CMD_SND_ALLOFF, 0);
		return;
	case IO_SND_MASTER_VOL:
	case IO_SND_MASTER_VOL + 1:
		l_io[a_off] = a_byte;
		io_driver_post_forward(IO_CMD_SND_VALUE, l_io[IO_SND_MASTER_VOL]);
		io_driver_post_forward(IO_CMD_SND_VALUE + 1, l_io[IO_SND_MASTER_VOL + 1]);
		io_driver_post_forward(IO_CMD_SND_MASTER, 0);
		return;
	case IO_SND_INT:
		l_io[IO_SND_INT] = (a_byte & 0x80) ? 0x80 : 0x00;
		mouse_irq_update();
		return;
	case IO_SND_INT_STROBE:		// the handler takes the interrupt: the next one, if any
		if (!(a_byte & 0x80)) {
			l_io[IO_SND_INT_STROBE] = 0;
			l_io[IO_SND_INT_SOURCE] = 0xff;
			snd_present();
		}
		return;
	}
	if ((a_off >= IO_SND_REG) && (a_off < IO_SND_REG + 4)) {
		l_io[a_off] = a_byte;
	} else if (a_off == IO_SND_REG_SELECT) {
		l_io[a_off] = (a_byte <= SND_REG_POSITION) ? a_byte : SND_REG_POSITION;
	} else if ((a_off >= IO_SND_INT_MASK) && (a_off < IO_SND_INT_MASK + 4)) {
		l_io[a_off] = a_byte;
	} else if ((a_off >= IO_SND_MUTE) && (a_off < IO_SND_MUTE + 4)) {
		l_io[a_off] = a_byte;
		io_driver_post_forward(IO_CMD_SND_MUTE + (a_off - IO_SND_MUTE), a_byte);
	} else if (a_off == IO_SND_MIX) {
		l_io[a_off] = (a_byte <= 5) ? a_byte : 5;
		io_driver_post_forward(IO_CMD_SND_MIX, l_io[a_off]);
	} else if ((a_off >= IO_SND_SOLO) && (a_off < IO_SND_SOLO + 4)) {
		l_io[a_off] = a_byte;
		io_driver_post_forward(IO_CMD_SND_SOLO + (a_off - IO_SND_SOLO), a_byte);
	}
	// (IO_SND_AVAILABLE, IO_SND_PLAYING, IO_SND_INT_SOURCE can't be written: the console
	// and the server set them)
}

int snd_message(uint16_t a_address, uint8_t a_byte)
{
	if (a_address != IO_CMD_SND_END)
		return 0;
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	int v = a_byte & 0x1f;
	if (l_io[IO_SND_INT_MASK + v / 8] & (1 << (v % 8))) {
		g_snd_pending |= 1u << v;
		snd_present();
	}
	return 1;
}

// power on: sound off, everything 0, master volume full, the mix / 4, no interrupt showing
static void snd_reset(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	memset(l_io + IO_SND_REG_READ, 0, IO_SND_MIX + 1 - IO_SND_REG_READ);
	memset(l_io + IO_SND_POSITION, 0, 3 * SND_VOICES);
	l_io[IO_SND_MIX] = 2;		// the sum / 4
	l_io[IO_SND_MASTER_VOL] = 0xff;
	l_io[IO_SND_MASTER_VOL + 1] = 0xff;
	l_io[IO_SND_INT_SOURCE] = 0xff;
	memset(g_snd_reg, 0, sizeof(g_snd_reg));
	g_snd_pending = 0;
}

// ---- the tempo lock (docs/audio.md): a clock of pulses, PPQ to a quarter note, at 32 +
// IO_TEMPO_BPM quarters a minute, swung (the first 16th of each 8th takes IO_TEMPO_SWING %
// of it). It keeps the position (measure, quarter, pulse) and at each pulse sets
// IO_TEMPO_PULSE_STROBE, which interrupts while the clock is enabled. tempo_poll, from the
// server's loop (after each batch of instructions, and while the CPU waits), moves it on.
// The position written (a reset, or the program's own) is shown at the next pulse as it is:
// the pulses after it move on from there
static int g_tempo_run = 0;		// enabled and running
static int g_tempo_fresh = 1;		// the position hasn't been shown yet (the next pulse shows it)
static long long g_tempo_next = 0;	// when the next pulse comes (ns, CLOCK_MONOTONIC)

static long long tempo_now(void)
{
	struct timespec l_t;
	clock_gettime(CLOCK_MONOTONIC, &l_t);
	return (long long)l_t.tv_sec * 1000000000LL + l_t.tv_nsec;
}

// how long the pulse a_pulse lasts (to the next), in ns: 60 / (BPM x PPQ) seconds, swung
static long long tempo_len(int a_pulse)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	int l_ppq = l_io[IO_TEMPO_PPQ];
	long long l_base = 60000000000LL / ((32 + l_io[IO_TEMPO_BPM]) * (long long)l_ppq);
	int l_swing = l_io[IO_TEMPO_SWING];
	int l_16 = l_ppq / 4;			// (pulses in a 16th: 3 or 6)
	if ((a_pulse % (2 * l_16)) < l_16)	// the first 16th of an 8th: its share, the second the rest
		return l_base * l_swing / 50;
	return l_base * (100 - l_swing) / 50;
}

static void tempo_show(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	l_io[IO_TEMPO_PULSE_STROBE] = 0x80;
	mouse_irq_update();
}

// one pulse on: the position moves (unless it was just set), and the strobe is set
static void tempo_step(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	if (g_tempo_fresh) {
		g_tempo_fresh = 0;
	} else if (++l_io[IO_TEMPO_PULSE] >= l_io[IO_TEMPO_PPQ]) {
		l_io[IO_TEMPO_PULSE] = 0;
		if (++l_io[IO_TEMPO_QUARTER] >= l_io[IO_TEMPO_QPM]) {
			l_io[IO_TEMPO_QUARTER] = 0;
			unsigned l_m = (l_io[IO_TEMPO_MEASURE] | (l_io[IO_TEMPO_MEASURE + 1] << 8)) + 1;
			l_io[IO_TEMPO_MEASURE] = l_m & 0xff;
			l_io[IO_TEMPO_MEASURE + 1] = (l_m >> 8) & 0xff;
		}
	}
	tempo_show();
}

// the clock starts (or starts again): the position shown at once, the next pulse a pulse on
static void tempo_go(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	g_tempo_run = (l_io[IO_TEMPO_ENABLE] & 0x80) && (l_io[IO_TEMPO_STARTSTOP] & 0x80);
	if (!g_tempo_run)
		return;
	g_tempo_next = tempo_now();
	if (g_tempo_fresh)		// (a new position: shown at once)
		tempo_step();
	g_tempo_next += tempo_len(l_io[IO_TEMPO_PULSE]);
}

long tempo_poll(void)
{
	if (!g_tempo_run)
		return -1;
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	long long l_now = tempo_now();
	if (l_now < g_tempo_next)
		return (long)(g_tempo_next - l_now);
	if (l_now - g_tempo_next > 100000000LL)	// (far behind, the machine held up: no rushing)
		g_tempo_next = l_now;
	tempo_step();
	g_tempo_next += tempo_len(l_io[IO_TEMPO_PULSE]);
	return (g_tempo_next > l_now) ? (long)(g_tempo_next - l_now) : 0;
}

static void tempo_write(uint32_t a_off, uint8_t a_byte)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	switch (a_off) {
	case IO_TEMPO_ENABLE:		// on: from the start; off: stopped, no interrupt
		l_io[a_off] = (a_byte & 0x80) ? 0x80 : 0x00;
		if (a_byte & 0x80) {
			memset(l_io + IO_TEMPO_MEASURE, 0, 4);
			l_io[IO_TEMPO_STARTSTOP] = 0x80;
			l_io[IO_TEMPO_PULSE_STROBE] = 0;
			g_tempo_fresh = 1;
			tempo_go();
		} else {
			g_tempo_run = 0;
			mouse_irq_update();
		}
		return;
	case IO_TEMPO_RESET:
		memset(l_io + IO_TEMPO_MEASURE, 0, 4);
		g_tempo_fresh = 1;
		tempo_go();
		return;
	case IO_TEMPO_STARTSTOP:
		l_io[a_off] = (a_byte & 0x80) ? 0x80 : 0x00;
		if (!(a_byte & 0x80))
			g_tempo_run = 0;
		else if (!g_tempo_run)
			tempo_go();
		return;
	case IO_TEMPO_PULSE_STROBE:
		if (!(a_byte & 0x80)) {
			l_io[a_off] = 0;
			mouse_irq_update();
		}
		return;
	case IO_TEMPO_MEASURE:
	case IO_TEMPO_MEASURE + 1:
		l_io[a_off] = a_byte;
		g_tempo_fresh = 1;
		return;
	case IO_TEMPO_QUARTER:
		l_io[a_off] = (a_byte < l_io[IO_TEMPO_QPM]) ? a_byte : l_io[IO_TEMPO_QPM] - 1;
		g_tempo_fresh = 1;
		return;
	case IO_TEMPO_PULSE:
		l_io[a_off] = (a_byte < l_io[IO_TEMPO_PPQ]) ? a_byte : l_io[IO_TEMPO_PPQ] - 1;
		g_tempo_fresh = 1;
		return;
	case IO_TEMPO_BPM:
		l_io[a_off] = a_byte;
		return;
	case IO_TEMPO_PPQ:		// 12 or 24 (anything else is left alone)
		if ((a_byte == 12) || (a_byte == 24)) {
			l_io[a_off] = a_byte;
			if (l_io[IO_TEMPO_PULSE] >= a_byte)
				l_io[IO_TEMPO_PULSE] = a_byte - 1;
		}
		return;
	case IO_TEMPO_SWING:
		l_io[a_off] = (a_byte < 50) ? 50 : (a_byte > 75) ? 75 : a_byte;
		return;
	case IO_TEMPO_QPM:
		l_io[a_off] = (a_byte < 1) ? 1 : (a_byte > 32) ? 32 : a_byte;
		if (l_io[IO_TEMPO_QUARTER] >= l_io[a_off])
			l_io[IO_TEMPO_QUARTER] = l_io[a_off] - 1;
		return;
	}
}

// power on: off, at 0:0:0, 120 beats a minute, 24 pulses a quarter, no swing, 4/4
static void tempo_reset(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	memset(l_io + IO_TEMPO_ENABLE, 0, IO_TEMPO_QPM + 1 - IO_TEMPO_ENABLE);
	l_io[IO_TEMPO_BPM] = 120 - 32;
	l_io[IO_TEMPO_PPQ] = 24;
	l_io[IO_TEMPO_SWING] = 50;
	l_io[IO_TEMPO_QPM] = 4;
	g_tempo_run = 0;
	g_tempo_fresh = 1;
}

// put the first event (or nothing) in the soft switches
static void mouse_show(void)
{
	uint8_t *l_io = (uint8_t *)g_shm_ptr + IOSTART;
	mouse_event_t l_e = { 0, 0, 0, 0 };
	if (g_mouse_n > 0)
		l_e = g_mouse_q[g_mouse_head];
	l_io[IO_MOUSE_EVENT_X] = l_e.x & 0xff;
	l_io[IO_MOUSE_EVENT_X + 1] = l_e.x >> 8;
	l_io[IO_MOUSE_EVENT_Y] = l_e.y & 0xff;
	l_io[IO_MOUSE_EVENT_Y + 1] = l_e.y >> 8;
	l_io[IO_MOUSE_BUTTON] = l_e.button;
	l_io[IO_MOUSE_STROBE] = l_e.kind;
	l_io[IO_MOUSEQ_SIZE] = (g_mouse_n > 255) ? 255 : g_mouse_n;
	mouse_irq_update();
}

static void mouse_dequeue(void)
{
	if (g_mouse_n > 0) {
		g_mouse_head = (g_mouse_head + 1) % MOUSEQ_MAX;
		--g_mouse_n;
	}
	mouse_show();
}

void mouse_clear(void)
{
	g_mouse_head = g_mouse_n = 0;
	mouse_show();
}

int mouse_message(uint16_t a_address, uint8_t a_byte)
{
	if ((a_address & 0xfff0) == IO_CMD_MOUSE_X) {
		g_mouse_x = ((a_address & 0x0f) << 8) | a_byte;
	} else if ((a_address & 0xfff0) == IO_CMD_MOUSE_Y) {
		g_mouse_y = ((a_address & 0x0f) << 8) | a_byte;
	} else if ((a_address >= IO_CMD_MOUSE_EVENT + MOUSE_PRESS) && (a_address <= IO_CMD_MOUSE_EVENT + MOUSE_MOVE)) {
		if (g_mouse_n < MOUSEQ_MAX) {	// (full: dropped)
			mouse_event_t *l_e = &g_mouse_q[(g_mouse_head + g_mouse_n) % MOUSEQ_MAX];
			l_e->kind = a_address - IO_CMD_MOUSE_EVENT;
			l_e->button = (l_e->kind == MOUSE_MOVE) ? 0 : a_byte;
			l_e->x = g_mouse_x;
			l_e->y = g_mouse_y;
			++g_mouse_n;
			mouse_show();
		}
	} else {
		return 0;
	}
	return 1;
}

// keyboard queue
static uint8_t kbd_q[256];
static uint8_t kbd_qsize = 0;

void kbd_enqueue(uint8_t a_char)
{
	if (kbd_qsize == 255)
		return; // queue full
	kbd_q[kbd_qsize++] = a_char;
	g_shm_ptr[IOSTART + IO_KEYQ_SIZE] = kbd_qsize;
	g_shm_ptr[IOSTART + IO_KEYQ_WAITING] = kbd_q[0];
}

uint8_t kbd_dequeue()
{
	if (kbd_qsize == 0)
		return 0;
	if (kbd_qsize == 1) {
		kbd_qsize = 0;
		kbd_q[0] = 0;
	} else {
		for (uint8_t i = 1; i < kbd_qsize; ++i)
			kbd_q[i - 1] = kbd_q[i];
		--kbd_qsize;
	}
	g_shm_ptr[IOSTART + IO_KEYQ_SIZE] = kbd_qsize;
	g_shm_ptr[IOSTART + IO_KEYQ_WAITING] = kbd_q[0];

	return kbd_q[0];
}

// remove the first a_char in the queue, wherever it is (other keys stay in order).
// returns 1 if there was one
uint8_t kbd_remove(uint8_t a_char)
{
	for (unsigned int i = 0; i < kbd_qsize; ++i) {
		if (kbd_q[i] == a_char) {
			for (unsigned int j = i + 1; j < kbd_qsize; ++j)
				kbd_q[j - 1] = kbd_q[j];
			--kbd_qsize;
			if (kbd_qsize == 0)
				kbd_q[0] = 0;
			g_shm_ptr[IOSTART + IO_KEYQ_SIZE] = kbd_qsize;
			g_shm_ptr[IOSTART + IO_KEYQ_WAITING] = kbd_q[0];
			return 1;
		}
	}
	return 0;
}

void kbd_clear()
{
	kbd_qsize = 0;
	g_shm_ptr[IOSTART + IO_KEYQ_SIZE] = 0;
	g_shm_ptr[IOSTART + IO_KEYQ_WAITING] = 0;
}

// the text console's registers and screen, unsigned (columns and rows go past 127 in mode 10)
#define G_U ((unsigned char *)g_shm_ptr)

void con_cls()
{
	// clear the text screen (nothing in a graphics mode)
	int l_w, l_h;
	text_size(G_U[IOSTART + IO_VIDMODE], &l_w, &l_h);
	uint32_t l_v = vid_draw_base((unsigned char *)g_shm_ptr);	// (the page drawn on)
	for (int h = 0; h < l_h; ++h) {
		for (int w = 0; w < l_w; ++w) {
			G_U[l_v + (h * l_w * 2) + (w * 2)] = G_U[IOSTART + IO_CON_CHAROUT];
			G_U[l_v + (h * l_w * 2) + (w * 2) + 1] = G_U[IOSTART + IO_CON_COLOR];
		}
	}
}

static void scrollup()
{
	int l_w, l_h;
	text_size(G_U[IOSTART + IO_VIDMODE], &l_w, &l_h);
	if (G_U[IOSTART + IO_CON_CURSORV] >= l_h) {
		G_U[IOSTART + IO_CON_CURSORV] = l_h - 1;
		// scroll the screen (the page drawn on)
		uint32_t l_v = vid_draw_base((unsigned char *)g_shm_ptr);
		for (uint32_t d = l_v; d < l_v + (l_w * 2) * (l_h - 1); ++d) {
			G_U[d] = G_U[d + (l_w * 2)];
		}
		// blank out the last line
		for (uint32_t d = l_v + (l_w * 2) * (l_h - 1); d < l_v + (l_w * 2) * l_h; d += 2) {
			G_U[d] = 0x20;
			G_U[d + 1] = G_U[IOSTART + IO_CON_COLOR];
		}
	}
}

// send a console character to a text stream client (in the text modes only)
static void con_stream(uint8_t a_char)
{
	int l_w, l_h;

	if (g_con_stream && text_size(G_U[IOSTART + IO_VIDMODE], &l_w, &l_h))
		io_driver_post_forward(IO_CMD_CONCHAR, a_char);
}

void con_register()
{
	int l_w, l_h;
	if (!text_size(G_U[IOSTART + IO_VIDMODE], &l_w, &l_h))
		return;	// not a text mode, so print no character
	if (G_U[IOSTART + IO_CON_CHAROUT] != 0x0d)
		con_stream(G_U[IOSTART + IO_CON_CHAROUT]); // (CR is sent by con_cr)
	// check for CR
	if (G_U[IOSTART + IO_CON_CHAROUT] == 0x0d) {
		con_cr();
		return;
	}
	// ctrl-H (0x08)
	if (G_U[IOSTART + IO_CON_CHAROUT] == 0x08) {
		if (G_U[IOSTART + IO_CON_CURSORH] != 0) {
			G_U[IOSTART + IO_CON_CURSORH]--;
		} else {
			if (G_U[IOSTART + IO_CON_CURSORV] != 0) {
				G_U[IOSTART + IO_CON_CURSORV]--;
				G_U[IOSTART + IO_CON_CURSORH] = l_w - 1;
			}
		}
		return;
	}
	// ctrl-I (0x09)
	if (G_U[IOSTART + IO_CON_CHAROUT] == 0x09) {
		if (G_U[IOSTART + IO_CON_CURSORV] != 0) {
			G_U[IOSTART + IO_CON_CURSORV]--;
		}
		return;
	}
	// ctrl-J (0x0a)
	if (G_U[IOSTART + IO_CON_CHAROUT] == 0x0a) {
		G_U[IOSTART + IO_CON_CURSORV] += 1;
		scrollup();
		return;
	}
	// ctrl-k (0x0b)
	if (G_U[IOSTART + IO_CON_CHAROUT] == 0x0b) {
		goto register_advance;
	}
	// place the character at the cursor position
	uint32_t l_base = vid_draw_base((unsigned char *)g_shm_ptr) + (G_U[IOSTART + IO_CON_CURSORH] * 2) + (l_w * G_U[IOSTART + IO_CON_CURSORV] * 2);
    G_U[l_base] = G_U[IOSTART + IO_CON_CHAROUT];
    G_U[l_base + 1] = G_U[IOSTART + IO_CON_COLOR];
	// advance the cursor
register_advance:
	G_U[IOSTART + IO_CON_CURSORH] += 1;
	if (G_U[IOSTART + IO_CON_CURSORH] >= l_w) {
		G_U[IOSTART + IO_CON_CURSORH] = 0;
		G_U[IOSTART + IO_CON_CURSORV] += 1;
		scrollup();
	}
}

void con_cr()
{
	con_stream(0x0d);
	G_U[IOSTART + IO_CON_CURSORH] = 0;
	G_U[IOSTART + IO_CON_CURSORV] += 1;
	scrollup();
}

/* z80 support */

// The Z80 sees the same 64K address space as bank 0 of the 65816, including the shadowed
// windows (0x6000-0xdfff) and soft switch bank (0xe000-0xe3ff) handled by the memory driver.

// ---- the consoles' part of the 3D hardware (docs/3d.md) ----

static void put16(unsigned char *a_p, unsigned a_v)
{
	a_p[0] = a_v & 0xff;
	a_p[1] = (a_v >> 8) & 0xff;
}

void con_frame_begin(unsigned char *a_mem)
{
	uint8_t l_f = a_mem[IOSTART + IO_VID_FLIP];
	if (l_f & 0x80) {
		a_mem[IOSTART + IO_VIEWPAGE] = l_f & (VIDPAGES - 1);
		a_mem[IOSTART + IO_VID_FLIP] = l_f & (VIDPAGES - 1);
	}
}

void con_frame_end(unsigned char *a_mem)
{
	unsigned char *p = a_mem + IOSTART + IO_VID_FRAMES;
	put16(p, (p[0] | (p[1] << 8)) + 1);
}

// Linux key codes (evdev: the X key code - 8) to USB HID keyboard usages; 0: none
static const uint8_t g_hid[128] = {
	0x00, 0x29, 0x1e, 0x1f, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x2d, 0x2e, 0x2a, 0x2b,	// 0 Esc 1-0 - = BS Tab
	0x14, 0x1a, 0x08, 0x15, 0x17, 0x1c, 0x18, 0x0c, 0x12, 0x13, 0x2f, 0x30, 0x28, 0xe0, 0x04, 0x16,	// Q-P [ ] Return LCtrl A S
	0x07, 0x09, 0x0a, 0x0b, 0x0d, 0x0e, 0x0f, 0x33, 0x34, 0x35, 0xe1, 0x31, 0x1d, 0x1b, 0x06, 0x19,	// D-L ; ' ` LShift \ Z X C V
	0x05, 0x11, 0x10, 0x36, 0x37, 0x38, 0xe5, 0x55, 0xe2, 0x2c, 0x39, 0x3a, 0x3b, 0x3c, 0x3d, 0x3e,	// B N M , . / RShift KP* LAlt Space Caps F1-F5
	0x3f, 0x40, 0x41, 0x42, 0x43, 0x53, 0x47, 0x5f, 0x60, 0x61, 0x56, 0x5c, 0x5d, 0x5e, 0x57, 0x59,	// F6-F10 NumLock ScrLock KP7-9 KP- KP4-6 KP+ KP1
	0x5a, 0x5b, 0x62, 0x63, 0x00, 0x00, 0x64, 0x44, 0x45, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,	// KP2 KP3 KP0 KP. - - 102nd F11 F12
	0x58, 0xe4, 0x54, 0x46, 0xe6, 0x00, 0x4a, 0x52, 0x4b, 0x50, 0x4f, 0x4d, 0x51, 0x4e, 0x49, 0x4c,	// KPEnter RCtrl KP/ SysRq RAlt - Home Up PgUp Left Right End Down PgDn Ins Del
	0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x48, 0x00, 0x00, 0x00, 0x00, 0x00, 0xe3, 0xe7, 0x65,	// Pause; LMeta RMeta Menu
};

void con_key_event(unsigned char *a_mem, int a_code, int a_down)
{
	if ((a_code < 0) || (a_code >= 128) || !g_hid[a_code])
		return;
	int n = g_hid[a_code];
	unsigned char *p = a_mem + IOSTART + IO_KEYMAP + (n >> 3);
	if (a_down)
		*p |= 1 << (n & 7);
	else
		*p &= ~(1 << (n & 7));
}

void con_keys_up(unsigned char *a_mem)
{
	memset(a_mem + IOSTART + IO_KEYMAP, 0, 32);
}

static void add32(unsigned char *a_p, int a_d)
{
	uint32_t v = a_p[0] | (a_p[1] << 8) | (a_p[2] << 16) | ((uint32_t)a_p[3] << 24);
	v += (uint32_t)a_d;
	for (int i = 0; i < 4; ++i)
		a_p[i] = (v >> (i * 8)) & 0xff;
}

void con_mouse_motion(unsigned char *a_mem, int a_dx, int a_dy, int a_dw)
{
	add32(a_mem + IOSTART + IO_MOUSE_TOTX, a_dx);
	add32(a_mem + IOSTART + IO_MOUSE_TOTY, a_dy);
	add32(a_mem + IOSTART + IO_MOUSE_TOTW, a_dw);
}

void con_keymap_ok(unsigned char *a_mem, int a_ok)
{
	con_keys_up(a_mem);
	a_mem[IOSTART + IO_KEYMAP_OK] = a_ok ? 0x80 : 0x00;
	if (!a_ok)
		a_mem[IOSTART + IO_MOUSE_REL] = 0;
}

void z80_driver_startup()
{
	g_e400_ram = 1; // $E400-$FFFF: the Z80's system RAM (the MLI's, the filer's, the stack)
	window_defaults(); // memory windows start out unmapped
	g_zrom[0] = 0; // the ROM banks: 0xf00000 at 0x2000, 0xf02000 at 0x4000
	g_zrom[1] = 1;
	g_shm_ptr[IOSTART + IO_Z80_ROM_2] = 0;
	g_shm_ptr[IOSTART + IO_Z80_ROM_4] = 1;
	z80_map_update();
}

uint8_t *z80_mem_base(void)
{
	return (uint8_t *)g_shm_ptr;
}

void z80_driver_shutdown()
{
}

uint8_t z80_mem_read(uint16_t a_address)
{
	if ((uint16_t)(a_address - 0x2000) < 0x4000) // 0x2000-0x5fff: the ROM banks
		return g_shm_ptr[Z80_XROM + ((uint32_t)g_zrom[(a_address >> 13) - 1] << 13) + (a_address & 0x1fff)];
	return mem_driver_read(a_address);
}

void z80_mem_write(uint16_t a_address, uint8_t a_byte)
{
	// the conventional rules about writing to ROM areas also apply (0xf00000-0xffffff;
	// 0x00e400-0x00ffff is RAM on the Z80), and in Z80 mode 0x0000-0x5fff is ROM: the
	// fixed 8K (also through a window) and the two ROM banks.
	if (a_address < 0x6000)
		return;
	uint32_t l_effadr = mem_driver_effadr(a_address);

	if (l_effadr <= Z80_ROM_END)
		return; // ROM area, leave it alone
	mem_write_phys(l_effadr, a_byte);
}

// z80 I/O support:
// a_address maps to IOSTART + a_address (soft switches 0x00-0xff)

uint8_t z80_io_read(uint8_t a_address)
{
	return mem_driver_read(IOSTART + a_address);
}

void z80_io_write(uint8_t a_address, uint8_t a_byte)
{
	mem_driver_write(IOSTART + a_address, a_byte);
}

/* m68k support */

// The 68000 sees the 16MB space flat (no shadow windows), big endian. Everything but the
// soft switches and the ROM is RAM (the 65816 ROM area at 0xe400-0xffff is not protected
// here); the ROM at 0xf00000-0xffffff is. Accesses are broken into bytes so that word and long writes to
// the soft switches trigger them in address order.

void m68k_driver_startup()
{
	window_defaults();
}

uint8_t *m68k_mem_base(void)
{
	return (uint8_t *)g_shm_ptr;
}

uint8_t m68k_mem_read8(uint32_t a_address)
{
	return g_shm_ptr[a_address & MEMTOP];
}

uint16_t m68k_mem_read16(uint32_t a_address)
{
	a_address &= MEMTOP;
	if (a_address < MEMTOP)
		return ((uint16_t)(uint8_t)g_shm_ptr[a_address] << 8) | (uint8_t)g_shm_ptr[a_address + 1];
	return ((uint16_t)(uint8_t)g_shm_ptr[a_address] << 8) | (uint8_t)g_shm_ptr[0];
}

uint32_t m68k_mem_read32(uint32_t a_address)
{
	return ((uint32_t)m68k_mem_read16(a_address) << 16) | m68k_mem_read16(a_address + 2);
}

void m68k_mem_write8(uint32_t a_address, uint8_t a_byte)
{
	a_address &= MEMTOP;
	if (a_address < IOSTART) {
		g_shm_ptr[a_address] = a_byte; // fast path for plain RAM
		return;
	}
	mem_write_phys(a_address, a_byte); // soft switches; the ROM at 0xf00000 is write protected
}

void m68k_mem_write16(uint32_t a_address, uint16_t a_word)
{
	m68k_mem_write8(a_address, a_word >> 8);
	m68k_mem_write8(a_address + 1, a_word & 0xff);
}

void m68k_mem_write32(uint32_t a_address, uint32_t a_long)
{
	m68k_mem_write16(a_address, a_long >> 16);
	m68k_mem_write16(a_address + 2, a_long & 0xffff);
}

// floating point support

unsigned int fp_width;
unsigned int fp_reg;
unsigned int fp_extended;
unsigned int fp_cmd;
uint32_t fp_addr;

void fp_parse_command(uint8_t a_byte)
{
	// split up command byte into its components
	fp_width = (a_byte & 0x80) >> 7;
	fp_reg = (a_byte & 0x40) >> 6;
	fp_extended = (a_byte & 0x20) >> 5;
	fp_cmd = a_byte & 0x1f;
	fp_addr = fp_reg ? FPARGUMENT : FPACCUMULATOR;
}

void fp_writeback(long double a_wb)
{
	// writes back a_wb to FPACCUMULATOR or FPARGUMENT
	// register is dependent on fp_addr
	// size depends on fp_width and/or fp_extended (as set by fp_parse_command)

	int i;
	double fp_const_d = 0.0;
	float fp_const_f = 0.0;
	
	// zero out entire register space
	for (i = 0; i < 16; ++i)
		g_shm_ptr[fp_addr + i] = 0;
	
	// extended?
	if (fp_extended > 0) {
		uint8_t *fp_const_ptr = (uint8_t *)&a_wb;
		for (i = 0; i < 10; ++i) {
			g_shm_ptr[fp_addr + i] = fp_const_ptr[i];
		}
		return;
	}
	
	// little endian copy of IEEE real to our memory space
	if (fp_width > 0) {
		// double
		fp_const_d = a_wb;
		uint8_t *fp_const_d_ptr = (uint8_t *)&fp_const_d;
		for (i = 0; i < 8; ++i) {
			g_shm_ptr[fp_addr + i] = fp_const_d_ptr[i];
		}
	} else {
		// float
		fp_const_f = a_wb;
		uint8_t *fp_const_f_ptr = (uint8_t *)&fp_const_f;
		for (i = 0; i < 4; ++i) {
			g_shm_ptr[fp_addr + i] = fp_const_f_ptr[i];
		}
	}
}

long double fp_read_extended(int a_reg)
{
	union {
		long double ld;
		uint8_t ld_buff[10];
	} ldu;
	int i;
	uint32_t read_addr = a_reg ? FPARGUMENT : FPACCUMULATOR;
	for (i = 0; i < 10; ++i) {
		ldu.ld_buff[i] = g_shm_ptr[read_addr + i];
	}
	return ldu.ld;
}

long double fp_read_double(int a_reg)
{
	union {
		double d;
		uint8_t d_buff[8];
	} du;
	int i;
	long double ret;
	uint32_t read_addr = a_reg ? FPARGUMENT : FPACCUMULATOR;
	for (i = 0; i < 8; ++i) {
		du.d_buff[i] = g_shm_ptr[read_addr + i];
	}
	ret = (long double)du.d;
	return ret;
}

long double fp_read_float(int a_reg)
{
	union {
		float f;
		uint8_t f_buff[4];
	} fu;
	int i;
	long double ret;
	uint32_t read_addr = a_reg ? FPARGUMENT : FPACCUMULATOR;
	for (i = 0; i < 4; ++i) {
		fu.f_buff[i] = g_shm_ptr[read_addr + i];
	}
	ret = (long double)fu.f;
	return ret;
}

long double fp_read_specified(int a_width, int a_extended, int a_reg)
{
	if (a_extended > 0) {
		return fp_read_extended(a_reg);
	} else {
		if (a_width > 0) {
			return fp_read_double(a_reg);
		} else {
			return fp_read_float(a_reg);
		}
	}
}

void fp_init_constant(uint8_t a_byte)
{
	// command format:
	// bit 7: float/double
	// bit 6: acc/arg
	// bit 5: extended
	// bits 0-4: constant to select
	
	long double fp_const = 0.0;
	
	fp_parse_command(a_byte);
	
	switch (fp_cmd) {
		case 0:
			fp_const = 0.0L;
			break;
		case 1:
			fp_const = 1.0L;
			break;
		case 2:
			fp_const = 2.0L;
			break;
		case 3:
			fp_const = 3.0L;
			break;
		case 4:
			fp_const = 4.0L;
			break;
		case 5:
			fp_const = 5.0L;
			break;
		case 6:
			fp_const = 10.0L;
			break;
		case 7:
			fp_const = 100.0L;
			break;
		case 8:
			fp_const = -1.0L;
			break;
		case 9:
			fp_const = -2.0L;
			break;
		case 10:
			fp_const = -3.0L;
			break;
		case 11:
			fp_const = -4.0L;
			break;
		case 12:
			fp_const = -5.0L;
			break;
		case 13:
			fp_const = -10.0L;
			break;
		case 16:
			fp_const = 3.141592653589793238462643383279L;
			break;
		case 17:
			fp_const = 2.7182818284590452353602874L;
			break;
		case 18:
			fp_const = 1.414213562373095048801688724209698078569671875376948073176679L;
			break;
		case 19:
			fp_const = 1.6180339887498948482045868343656381177203091798057628621354486227L;
			break;
		default:
			fp_const = 0.0L;
			break;
	}
	fp_writeback(fp_const);
	g_shm_ptr[FPCOND] = 0;
}

void fp_to_ascii(uint8_t a_byte)
{
	// command format:
	// bit 7: float/double
	// bit 6: acc/arg
	// bit 5: extended
	// bits 0-4: ignored
	
	char buff[24];
	memset(buff, 0, 24);
	long double fp_val = 0.0L;
	int i;
	fp_parse_command(a_byte);
	
	// acquire the value we need
	fp_val = fp_read_specified(fp_width, fp_extended, fp_reg);
	
	// convert it to ascii and write buffer out to FPASCII (dffcc0)
//	printf("fp_val is %20.20Lf\n", fp_val);
	snprintf(buff, 24, "%20.20Lf", fp_val);
	for (i = 0; i < 24; ++i)
		g_shm_ptr[FPASCII + i] = buff[i];
	return;
}

void fp_multiply(uint8_t a_byte)
{
	// preforms FPACCUMULATOR * FPARGUMENT
	//
	// command format:
	// bit 7: float/double
	// bit 6: acc/arg (location to write back to)
	// bit 5: extended
	// bits 0-4: ignored
	long double acc, arg, res;
	fp_parse_command(a_byte);
	acc = fp_read_specified(fp_width, fp_extended, 0);
	arg = fp_read_specified(fp_width, fp_extended, 1);
	res = acc * arg;
	fp_writeback(res);
	g_shm_ptr[FPCOND] = 0;
}

void fp_divide(uint8_t a_byte)
{
	// preforms FPACCUMULATOR / FPARGUMENT
	//
	// command format:
	// bit 7: float/double
	// bit 6: acc/arg (location to write back to)
	// bit 5: extended
	// bits 0-4: ignored
	long double acc, arg, res;
	fp_parse_command(a_byte);
	acc = fp_read_specified(fp_width, fp_extended, 0);
	arg = fp_read_specified(fp_width, fp_extended, 1);
	// test for division by zero
	if (arg == 0.0) {
		g_shm_ptr[FPCOND] = 0x80;
		return;
	}
	res = acc / arg;
	fp_writeback(res);
	g_shm_ptr[FPCOND] = 0;
}

void fp_add(uint8_t a_byte)
{
	// preforms FPACCUMULATOR + FPARGUMENT
	//
	// command format:
	// bit 7: float/double
	// bit 6: acc/arg (location to write back to)
	// bit 5: extended
	// bits 0-4: ignored
	long double acc, arg, res;
	fp_parse_command(a_byte);
	acc = fp_read_specified(fp_width, fp_extended, 0);
	arg = fp_read_specified(fp_width, fp_extended, 1);
	res = acc + arg;
	fp_writeback(res);
	g_shm_ptr[FPCOND] = 0;
}
void fp_subtract(uint8_t a_byte)
{
	// preforms FPACCUMULATOR - FPARGUMENT
	//
	// command format:
	// bit 7: float/double
	// bit 6: acc/arg (location to write back to)
	// bit 5: extended
	// bits 0-4: ignored
	long double acc, arg, res;
	fp_parse_command(a_byte);
	acc = fp_read_specified(fp_width, fp_extended, 0);
	arg = fp_read_specified(fp_width, fp_extended, 1);
	res = acc - arg;
	fp_writeback(res);
	g_shm_ptr[FPCOND] = 0;
}

void fp_ln(uint8_t a_byte)
{
	// preforms ln(FACC/FARG)
	// chooses register based on bit 6 of command
	// writes back to itself
	long double op;
	fp_parse_command(a_byte);
	op = fp_read_specified(fp_width, fp_extended, fp_reg);
	op = logl(op);
	fp_writeback(op);
	g_shm_ptr[FPCOND] = 0;
}

void fp_exp(uint8_t a_byte)
{
	// preforms ln(FACC/FARG)
	// chooses register based on bit 6 of command
	// writes back to itself
	long double op;
	fp_parse_command(a_byte);
	op = fp_read_specified(fp_width, fp_extended, fp_reg);
	op = expl(op);
	fp_writeback(op);
	g_shm_ptr[FPCOND] = 0;
}

void fp_iload(uint8_t a_byte)
{
	union {
		int64_t i64;
		char bytes[8];
	} l_fpint;
	// loads 64 byte integer at FPINT into
	// floating point register.
	fp_parse_command(a_byte);
	for (int i = 0; i < 8; ++i)
		l_fpint.bytes[i] = g_shm_ptr[FPINT + i];
	long double op = (long double)l_fpint.i64;
	fp_writeback(op);
	g_shm_ptr[FPCOND] = 0;
}

void fp_isave(uint8_t a_byte)
{
	union {
		int64_t i64;
		char bytes[8];
	} l_fpint;
	// saves integer portion of register as 64 byte integer at FPINT
	fp_parse_command(a_byte);
	long double op;
	op = fp_read_specified(fp_width, fp_extended, fp_reg);
	l_fpint.i64 = (int64_t)op;
	for (int i = 0; i < 8; ++i)
		g_shm_ptr[FPINT + i] = l_fpint.bytes[i];
	g_shm_ptr[FPCOND] = 0;
}

// unary functions: like fp_ln/fp_exp, they work on FACC or FARG (bit 6 of the command)
// and write the result back to the same register
static void fp_unary(uint8_t a_byte, long double (*a_fn)(long double))
{
	long double op;
	fp_parse_command(a_byte);
	op = fp_read_specified(fp_width, fp_extended, fp_reg);
	op = a_fn(op);
	fp_writeback(op);
	g_shm_ptr[FPCOND] = 0;
}

void fp_sin(uint8_t a_byte)
{
	// sin(FACC/FARG), radians
	fp_unary(a_byte, sinl);
}

void fp_cos(uint8_t a_byte)
{
	// cos(FACC/FARG), radians
	fp_unary(a_byte, cosl);
}

void fp_tan(uint8_t a_byte)
{
	// tan(FACC/FARG), radians
	fp_unary(a_byte, tanl);
}

void fp_atn(uint8_t a_byte)
{
	// atan(FACC/FARG), result in radians
	fp_unary(a_byte, atanl);
}

void fp_power(uint8_t a_byte)
{
	// performs FPACCUMULATOR ^ FPARGUMENT
	// bit 6 selects the register to write back to, like multiply/divide/add/subtract
	long double acc, arg;
	fp_parse_command(a_byte);
	acc = fp_read_specified(fp_width, fp_extended, 0);
	arg = fp_read_specified(fp_width, fp_extended, 1);
	fp_writeback(powl(acc, arg));
	g_shm_ptr[FPCOND] = 0;
}

void fp_compare(uint8_t a_byte)
{
	// compares FPACCUMULATOR with FPARGUMENT. Nothing is written back. FPCOND gets:
	// bit 0 = equal, bit 1 = FACC < FARG, bit 2 = FACC > FARG, bit 3 = unordered (a NaN)
	long double acc, arg;
	uint8_t cond = 0;
	fp_parse_command(a_byte);
	acc = fp_read_specified(fp_width, fp_extended, 0);
	arg = fp_read_specified(fp_width, fp_extended, 1);
	if (isnan(acc) || isnan(arg))
		cond = 0x08;
	else if (acc == arg)
		cond = 0x01;
	else if (acc < arg)
		cond = 0x02;
	else
		cond = 0x04;
	g_shm_ptr[FPCOND] = cond;
}

void fp_from_ascii(uint8_t a_byte)
{
	// converts the zero terminated text in FPASCII to a number in FACC/FARG (bit 6). The
	// text can be up to 31 characters long, running on into FPINT. Leading and trailing
	// spaces are allowed. If the text isn't a number, the register gets 0 and FPCOND bit 6
	// is set; otherwise FPCOND is 0.
	char buff[33];
	char *end;
	long double val;
	int i;
	fp_parse_command(a_byte);
	for (i = 0; i < 32; ++i)
		buff[i] = g_shm_ptr[FPASCII + i];
	buff[32] = 0;
	val = strtold(buff, &end);
	while (*end == ' ')
		++end;
	if ((end == buff) || (*end != 0) || isnan(val)) {
		fp_writeback(0.0L);
		g_shm_ptr[FPCOND] = 0x40;
		return;
	}
	fp_writeback(val);
	g_shm_ptr[FPCOND] = 0;
}

void fp_to_ascii_g(uint8_t a_byte)
{
	// converts FACC/FARG (bit 6) to text in the shortest of fixed or exponent form, with
	// the number of significant digits in bits 0-4 (0 = 18), e.g. "0.5", "-12", "1.5E+20".
	// The zero terminated text is written to FPASCII and can be up to 32 bytes long, so
	// it may run on into FPINT.
	char buff[32];
	long double val;
	int digits, i;
	fp_parse_command(a_byte);
	digits = fp_cmd ? fp_cmd : 18;
	val = fp_read_specified(fp_width, fp_extended, fp_reg);
	memset(buff, 0, sizeof(buff));
	snprintf(buff, sizeof(buff), "%.*Lg", digits, val);
	for (i = 0; i < 32; ++i) {
		char c = buff[i];
		if (c == 'e')
			c = 'E';
		g_shm_ptr[FPASCII + i] = c;
	}
}

static long double fp_negl(long double a) { return -a; }

void fp_func(uint8_t a_byte)
{
	// more unary functions on FACC/FARG (bit 6), written back to the same register.
	// bits 0-4 select the function:
	// 0 = log10, 1 = square root, 2 = absolute value, 3 = negate, 4 = floor, 5 = ceiling,
	// 6 = truncate (toward zero), 7 = round (halves away from zero), 8 = arcsin, 9 = arccos
	static long double (* const fns[])(long double) = {
		log10l, sqrtl, fabsl, fp_negl, floorl, ceill, truncl, roundl, asinl, acosl
	};
	fp_parse_command(a_byte);
	if (fp_cmd >= sizeof(fns) / sizeof(fns[0])) {
		g_shm_ptr[FPCOND] = 0;
		return;
	}
	fp_unary(a_byte, fns[fp_cmd]);
}

void fp_classify(uint8_t a_byte)
{
	// describes FACC/FARG (bit 6) in FPCOND:
	// bit 0 = zero, bit 1 = negative, bit 4 = not a number, bit 5 = infinite
	long double val;
	uint8_t cond = 0;
	fp_parse_command(a_byte);
	val = fp_read_specified(fp_width, fp_extended, fp_reg);
	if (isnan(val))
		cond |= 0x10;
	else if (isinf(val))
		cond |= 0x20;
	else if (val == 0.0L)
		cond |= 0x01;
	if (!isnan(val) && signbit(val) && (val != 0.0L))
		cond |= 0x02;
	g_shm_ptr[FPCOND] = cond;
}

void fp_isave_checked(uint8_t a_byte)
{
	// like fp_isave (the integer part of FACC/FARG to the 64 bit integer at FPINT), but
	// sets FPCOND bit 5 and stores 0 if the value doesn't fit in 64 bits (or isn't a number)
	union {
		int64_t i64;
		char bytes[8];
	} l_fpint;
	long double op;
	fp_parse_command(a_byte);
	op = fp_read_specified(fp_width, fp_extended, fp_reg);
	g_shm_ptr[FPCOND] = 0;
	// -2^63 <= op < 2^63 after truncation
	if (isnan(op) || (op >= 9223372036854775808.0L) || (op <= -9223372036854775809.0L)) {
		l_fpint.i64 = 0;
		g_shm_ptr[FPCOND] = 0x20;
	} else {
		l_fpint.i64 = (int64_t)op;
	}
	for (int i = 0; i < 8; ++i)
		g_shm_ptr[FPINT + i] = l_fpint.bytes[i];
}

void fp_to_ascii_fe(uint8_t a_byte, int a_exp)
{
	// converts FACC/FARG (bit 6) to text with bits 0-4 digits after the point: fixed
	// ("1234.50") or with an exponent ("1.23E+03"). The zero terminated text goes to
	// FPASCII and can be up to 32 bytes long (running on into FPINT); if it would be
	// longer, FPASCII gets "" and FPCOND bit 5 is set
	char buff[64];
	long double val;
	int i, n;
	fp_parse_command(a_byte);
	val = fp_read_specified(fp_width, fp_extended, fp_reg);
	n = snprintf(buff, sizeof(buff), a_exp ? "%.*LE" : "%.*Lf", (int)fp_cmd, val);
	g_shm_ptr[FPCOND] = 0;
	if ((n < 0) || (n > 31)) {
		buff[0] = 0;
		g_shm_ptr[FPCOND] = 0x20;
	}
	for (i = 0; i < 32; ++i)
		g_shm_ptr[FPASCII + i] = (i <= n) ? buff[i] : 0;
}
