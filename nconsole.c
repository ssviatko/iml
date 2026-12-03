// nconsole - IML console for a terminal, with the screen, its colors and the cursor
// (docs/nconsole-proposal.md).
//
// Where tconsole prints the characters the server writes to the console as a stream,
// nconsole shows the text screen itself: 60 times a second it looks at the video memory
// (and the video mode and the cursor) and redraws whatever changed, in an 80 x 34 area of
// the terminal (centered in it). So everything shows, however it got there: CLS, the
// cursor position, colors, and programs that write to the video memory directly, such as
// the screen editor. Mode 8 (40 x 17) uses the top left of the area; the graphics modes
// aren't shown.
//
// ncurses sets the terminal up (and reads the keys); the screen is drawn with ANSI 24 bit
// color, in the 16 colors fconsole uses. A terminal without 24 bit color (COLORTERM=
// truecolor or 24bit, or the terminfo RGB/Tc flag) gets the nearest colors of the 256
// color palette instead (its fixed part, 16-255: the 6x6x6 cube and the grays), if it has
// 256 colors (terminfo colors >= 256). A terminal smaller than 80 x 34, or one with
// neither, is an error: use tconsole there.
//
// Keys go to the server as fconsole sends them: Enter = 13, Backspace = 8, the arrows =
// 8/9/10/11 (left/up/down/right), Delete = 127. Ctrl-C and Ctrl-Z are keys too (the screen
// editor and BASIC use them). Ctrl-Alt-End sends a warm reset; F10 quits. When the machine
// powers itself off (IO_POWEROFF), nconsole says so and quits.
//
// usage: nconsole [-e server]

#define _XOPEN_SOURCE_EXTENDED 1
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <stdint.h>
#include <time.h>
#include <signal.h>
#include <fcntl.h>
#include <unistd.h>
#include <getopt.h>
#include <locale.h>
#include <langinfo.h>
#include <ncursesw/curses.h>
#include <ncursesw/term.h>

#include "memio_driver.h"

#define NC_COLS 80
#define NC_ROWS 34
#define FRAME_NS 16666667L		// 60 frames a second
#define KEY_NC_RESET (KEY_MAX + 1)	// our code for Ctrl-Alt-End

struct option g_options[] = {
	{ "exec", required_argument, NULL, 'e' },
	{ NULL, 0, NULL, 0 }
};

// the 16 colors (fastconsole.c)
static const uint32_t g_colors[16] = {
	0x000000, // Black
	0xdd0033, // Deep Red
	0x000099, // Dark Blue
	0xdd22dd, // Purple
	0x007722, // Dark Green
	0x555555, // Dark Gray
	0x2222ff, // Medium Blue
	0x66aaff, // Light Blue
	0x885500, // Brown
	0xff6600, // Orange
	0xaaaaaa, // Light Gray
	0xff9988, // Pink
	0x11dd00, // Light Green
	0xffff00, // Yellow
	0x44ff99, // Aquamarine
	0xffffff  // White
};

static volatile sig_atomic_t g_run = 1;
static int g_curses = 0;		// ncurses is set up (endwin to undo it)
static int g_utf8 = 0;			// the terminal takes UTF-8
static int g_x0, g_y0;			// where the 80 x 34 area starts on the terminal

// what's on the terminal now: a character and its color byte for each cell, and the
// colors last set (-1: unknown)
static uint8_t g_shown_ch[NC_ROWS][NC_COLS];
static uint8_t g_shown_at[NC_ROWS][NC_COLS];
static int g_shown_valid = 0;		// 0: draw everything next time
static int g_shown_mode = -1;
static int g_last_fg = -1, g_last_bg = -1;
static int g_too_small = 0;		// the terminal was made smaller than 80 x 34
static int g_truecolor = 1;		// 24 bit color, else the 256 color palette
static int g_pal[16];			// (256 colors) the palette entry for each color

// the output, built up and written in one go
static char g_out[1 << 18];
static size_t g_outlen = 0;

static void out_flush(void)
{
	size_t l_done = 0;
	while (l_done < g_outlen) {
		ssize_t n = write(STDOUT_FILENO, g_out + l_done, g_outlen - l_done);
		if (n <= 0)
			break;
		l_done += n;
	}
	g_outlen = 0;
}

static void out_str(const char *a_s)
{
	size_t l = strlen(a_s);
	if (g_outlen + l >= sizeof(g_out))
		out_flush();
	memcpy(g_out + g_outlen, a_s, l);
	g_outlen += l;
}

static void quit_handler(int a_sig)
{
	(void)a_sig;
	g_run = 0;
}

// start the server in its own process group (so a signal to us doesn't reach it) with its
// status messages thrown away (they'd land on the screen)
static void load_server(char *path)
{
	int pid = fork();
	if (pid == 0) {
		setpgid(0, 0);
		int fd = open("/dev/null", O_RDWR);
		if (fd >= 0) {
			dup2(fd, 0);
			dup2(fd, 1);
			dup2(fd, 2);
		}
		char *execargs[2] = { path, NULL };
		execvp(path, execargs);
		_exit(-1);
	}
	if (pid < 0) {
		fprintf(stderr, "nconsole: fork of server failed. errno=%d (%s)\n", errno, strerror(errno));
		exit(-1);
	}
}

// the terminal back as it was
static void end_curses(void)
{
	if (g_curses) {
		out_str("\033[0m\033[?25h");
		out_flush();
		endwin();
		g_curses = 0;
	}
}

// give up before the server has started: the terminal back, the shared memory and the
// message queues removed, an error
static void fail(const char *a_msg)
{
	end_curses();
	fprintf(stderr, "nconsole: %s\n", a_msg);
	mem_driver_shutdown();
	mem_driver_dispose_shared();
	io_driver_shutdown();
	exit(-1);
}

// does the terminal do 24 bit color?
static int truecolor(void)
{
	const char *l_ct = getenv("COLORTERM");
	if (l_ct && (!strcmp(l_ct, "truecolor") || !strcmp(l_ct, "24bit")))
		return 1;
	if (tigetflag("RGB") > 0 || tigetflag("Tc") > 0)
		return 1;
	return 0;
}

// does the terminal have the 256 color palette?
static int colors256(void)
{
	return tigetnum("colors") >= 256;
}

// the 256 color palette entries 16-255 (the 6x6x6 cube, then 24 grays) nearest to the 16
// colors
static void palette_setup(void)
{
	static const int l_level[6] = { 0, 95, 135, 175, 215, 255 };
	for (int c = 0; c < 16; ++c) {
		int r = (g_colors[c] >> 16) & 0xff, g = (g_colors[c] >> 8) & 0xff, b = g_colors[c] & 0xff;
		long l_best = -1;
		for (int i = 16; i < 256; ++i) {
			int pr, pg, pb;
			if (i < 232) {
				pr = l_level[(i - 16) / 36];
				pg = l_level[((i - 16) / 6) % 6];
				pb = l_level[(i - 16) % 6];
			} else {
				pr = pg = pb = 8 + 10 * (i - 232);
			}
			long d = (long)(r - pr) * (r - pr) + (long)(g - pg) * (g - pg) + (long)(b - pb) * (b - pb);
			if ((l_best < 0) || (d < l_best)) {
				l_best = d;
				g_pal[c] = i;
			}
		}
	}
}

// a character of the IML character set (char_rom.h) as text for the terminal
static const char *glyph(uint8_t a_c, char *a_buf)
{
	if ((a_c >= 0x20) && (a_c < 0x7f)) {
		a_buf[0] = a_c;
		a_buf[1] = 0;
		return a_buf;
	}
	if (g_utf8) {
		switch (a_c) {
			case 0x08: return "←";	// arrows: left
			case 0x09: return "↑";	// up
			case 0x0a: return "↓";	// down
			case 0x0b: return "→";	// right
			case 0x0d: return "↵";	// the bent arrow (a return)
			case 0x10: return "║";	// double lines: vertical
			case 0x11: return "═";	// horizontal
			case 0x12: return "╔";	// corners: top left
			case 0x13: return "╗";	// top right
			case 0x14: return "╝";	// bottom right
			case 0x15: return "╚";	// bottom left
			default:   return "▒";	// the checkerboard of every other one
		}
	}
	switch (a_c) {				// (not UTF-8: something close)
		case 0x08: return "<";
		case 0x09: return "^";
		case 0x0a: return "v";
		case 0x0b: return ">";
		case 0x0d: return "~";
		case 0x10: return "|";
		case 0x11: return "=";
		case 0x12: case 0x13: case 0x14: case 0x15: return "+";
		default:   return "#";
	}
}

// the colors fg, bg (0-15), unless they're set already
static void set_colors(int a_fg, int a_bg)
{
	if ((a_fg == g_last_fg) && (a_bg == g_last_bg))
		return;
	char l_s[64];
	if (g_truecolor)
		snprintf(l_s, sizeof(l_s), "\033[38;2;%d;%d;%d;48;2;%d;%d;%dm",
			(g_colors[a_fg] >> 16) & 0xff, (g_colors[a_fg] >> 8) & 0xff, g_colors[a_fg] & 0xff,
			(g_colors[a_bg] >> 16) & 0xff, (g_colors[a_bg] >> 8) & 0xff, g_colors[a_bg] & 0xff);
	else
		snprintf(l_s, sizeof(l_s), "\033[38;5;%d;48;5;%dm", g_pal[a_fg], g_pal[a_bg]);
	out_str(l_s);
	g_last_fg = a_fg;
	g_last_bg = a_bg;
}

// the terminal cursor to a cell of the area
static void move_to(int a_row, int a_col)
{
	char l_s[32];
	snprintf(l_s, sizeof(l_s), "\033[%d;%dH", g_y0 + a_row + 1, g_x0 + a_col + 1);
	out_str(l_s);
}

// the whole area blank (the terminal's own colors)
static void clear_area(void)
{
	out_str("\033[0m");
	g_last_fg = g_last_bg = -1;
	char l_blank[NC_COLS + 1];
	memset(l_blank, ' ', NC_COLS);
	l_blank[NC_COLS] = 0;
	for (int r = 0; r < NC_ROWS; ++r) {
		move_to(r, 0);
		out_str(l_blank);
	}
}

// where the area goes: centered on the terminal. Clears the terminal
static void place_area(void)
{
	int l_rows, l_cols;
	getmaxyx(stdscr, l_rows, l_cols);
	out_str("\033[0m\033[2J");
	g_last_fg = g_last_bg = -1;
	g_shown_valid = 0;
	g_shown_mode = -1;
	if ((l_cols < NC_COLS) || (l_rows < NC_ROWS)) {
		g_too_small = 1;
		out_str("\033[1;1HThe terminal is smaller than 80 x 34: make it bigger (F10 quits)");
		out_flush();
		return;
	}
	g_too_small = 0;
	g_x0 = (l_cols - NC_COLS) / 2;
	g_y0 = (l_rows - NC_ROWS) / 2;
}

// draw what changed since the last frame
static void draw_frame(void)
{
	if (g_too_small)
		return;
	unsigned char *mem = mem_driver_buffer();
	int l_mode = mem[IOSTART + IO_VIDMODE];
	int l_w, l_h;
	if (l_mode == 9) {
		l_w = 80;
		l_h = 34;
	} else if (l_mode == 8) {
		l_w = 40;
		l_h = 17;
	} else {
		l_w = l_h = 0;			// a graphics mode: nothing to show
	}
	if (l_mode != g_shown_mode) {
		clear_area();			// a new mode: the area starts blank
		g_shown_valid = 0;
		if (l_w == 0) {
			char l_s[64];
			snprintf(l_s, sizeof(l_s), "[video mode %d: graphics, not shown]", l_mode);
			move_to(NC_ROWS / 2, (NC_COLS - (int)strlen(l_s)) / 2);
			out_str(l_s);
		}
		g_shown_mode = l_mode;
	}
	int l_cursor = (mem[IOSTART + IO_CON_CURSOR] & 0x80) != 0;
	int l_ch = mem[IOSTART + IO_CON_CURSORH];
	int l_cv = mem[IOSTART + IO_CON_CURSORV];
	int l_atrow = -1, l_atcol = -1;		// where the terminal cursor is after the last cell
	char l_buf[4];
	for (int r = 0; r < l_h; ++r) {
		for (int c = 0; c < l_w; ++c) {
			uint32_t l_a = VIDSTART + (r * l_w + c) * 2;
			uint8_t l_char = mem[l_a];
			uint8_t l_attr = mem[l_a + 1];
			int l_fg = l_attr & 0x0f, l_bg = l_attr >> 4;
			if (l_cursor && (c == l_ch) && (r == l_cv)) {
				int t = l_fg;		// the cursor: the cell inverted (as fconsole shows it)
				l_fg = l_bg;
				l_bg = t;
			}
			uint8_t l_shownattr = (l_bg << 4) | l_fg;
			if (g_shown_valid && (g_shown_ch[r][c] == l_char) && (g_shown_at[r][c] == l_shownattr))
				continue;
			if ((r != l_atrow) || (c != l_atcol))
				move_to(r, c);
			set_colors(l_fg, l_bg);
			out_str(glyph(l_char, l_buf));
			g_shown_ch[r][c] = l_char;
			g_shown_at[r][c] = l_shownattr;
			l_atrow = r;
			l_atcol = c + 1;
		}
	}
	g_shown_valid = (l_w != 0);
	out_flush();
}

// a key from ncurses to the server
static void send_key(int a_key)
{
	int k = -1;
	switch (a_key) {
		case KEY_UP:        k = 0x09; break;
		case KEY_DOWN:      k = 0x0a; break;
		case KEY_LEFT:      k = 0x08; break;
		case KEY_RIGHT:     k = 0x0b; break;
		case KEY_DC:        k = 0x7f; break;	// Delete
		case KEY_BACKSPACE: k = 0x08; break;
		case 0x7f:          k = 0x08; break;	// Backspace, as most terminals send it
		case KEY_ENTER:     k = 0x0d; break;
		case '\n':          k = 0x0d; break;
		case KEY_NC_RESET:
			io_driver_post_backchannel(IO_CMD_WARMRESET, 0);
			return;
		case KEY_F(10):
			g_run = 0;
			return;
		case KEY_RESIZE:
			place_area();
			return;
		default:
			if ((a_key >= 0) && (a_key < 0x100))
				k = a_key;		// anything else that's a byte goes as it is
			break;
	}
	if (k >= 0)
		io_driver_post_backchannel(IO_CMD_KEYPRESS, k);
}

int main(int argc, char **argv)
{
	int opt;
	char *server = NULL;

	while ((opt = getopt_long(argc, argv, "e:", g_options, NULL)) != -1) {
		switch (opt) {
			case 'e':
				server = optarg;
				break;
			default:
				fprintf(stderr, "usage: nconsole [-e server]\n");
				exit(-1);
		}
	}
	if (!isatty(STDIN_FILENO) || !isatty(STDOUT_FILENO)) {
		fprintf(stderr, "nconsole: needs a terminal (tconsole takes keys from a pipe)\n");
		exit(-1);
	}

	setlocale(LC_ALL, "");
	g_utf8 = !strcmp(nl_langinfo(CODESET), "UTF-8");
	mem_driver_startup();
	io_driver_startup();

	// the terminal: big enough, and with 24 bit color
	set_escdelay(25);			// Escape on its own comes through quickly
	if (initscr() == NULL)
		fail("can't set up the terminal");
	g_curses = 1;
	int l_rows, l_cols;
	getmaxyx(stdscr, l_rows, l_cols);
	if ((l_cols < NC_COLS) || (l_rows < NC_ROWS)) {
		char l_s[128];
		snprintf(l_s, sizeof(l_s), "the terminal is %d x %d: it has to be at least 80 x 34", l_cols, l_rows);
		fail(l_s);
	}
	if (!truecolor()) {			// 24 bit color, or else the 256 color palette
		if (!colors256())
			fail("the terminal does neither 24 bit color (COLORTERM=truecolor) nor 256 colors: use tconsole");
		g_truecolor = 0;
		palette_setup();
	}
	raw();					// Ctrl-C, Ctrl-Z, Ctrl-S, Ctrl-Q are keys
	noecho();
	nonl();
	keypad(stdscr, TRUE);
	nodelay(stdscr, TRUE);
	curs_set(0);
	define_key("\033[1;7F", KEY_NC_RESET);	// Ctrl-Alt-End, as terminals send it
	define_key("\033[4;7~", KEY_NC_RESET);
	define_key("\033[8;7~", KEY_NC_RESET);
	define_key("\033[A", KEY_UP);		// the arrows in both forms (terminals send
	define_key("\033[B", KEY_DOWN);		// these unless they're in application mode)
	define_key("\033[C", KEY_RIGHT);
	define_key("\033[D", KEY_LEFT);
	define_key("\033OA", KEY_UP);
	define_key("\033OB", KEY_DOWN);
	define_key("\033OC", KEY_RIGHT);
	define_key("\033OD", KEY_LEFT);
	define_key("\033[3~", KEY_DC);
	refresh();				// (ncurses' own first screen; we draw from here on)

	if (server)
		load_server(server);

	struct sigaction sa;
	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = quit_handler;
	sigemptyset(&sa.sa_mask);
	sigaction(SIGINT, &sa, NULL);
	sigaction(SIGTERM, &sa, NULL);
	sigaction(SIGHUP, &sa, NULL);		// terminal closed

	struct timespec ts;
	io_message_t msg;
	// wait for SERVERALIVE
	place_area();
	out_str("\033[1;1H\033[0mnconsole: waiting for server to appear... (F10 quits)");
	out_flush();
	int l_alive = 0;
	while (g_run && !l_alive) {
		if (io_driver_wait_forward(&msg) == 0) {
			if (msg.address == IO_CMD_SERVERALIVE)
				l_alive = 1;
			continue;
		}
		int k = getch();
		if (k == KEY_F(10))
			g_run = 0;
		ts.tv_sec = 0;
		ts.tv_nsec = 20000000; // 20ms
		nanosleep(&ts, NULL);
	}
	if (!l_alive) {
		end_curses();
		mem_driver_shutdown();
		return 0;
	}
	// connect: the screen comes from the video memory, so no character stream
	io_driver_post_backchannel(IO_CMD_CLIENTALIVE, 0);
	place_area();

	int server_died = 0;
	struct timespec l_next;
	clock_gettime(CLOCK_MONOTONIC, &l_next);
	while (g_run) {
		while (io_driver_wait_forward(&msg) == 0) {
			if (msg.address == IO_CMD_SERVERDEAD) {
				server_died = 1;
				g_run = 0;
				break;
			}
			if (msg.address == IO_CMD_POWEROFF) {
				server_died = 2;
				g_run = 0;
				break;
			}
			// anything else (VIDEODIRTY...): the next frame shows it
		}
		int k;
		while (g_run && ((k = getch()) != ERR))
			send_key(k);
		struct timespec l_now;
		clock_gettime(CLOCK_MONOTONIC, &l_now);
		if ((l_now.tv_sec > l_next.tv_sec) || ((l_now.tv_sec == l_next.tv_sec) && (l_now.tv_nsec >= l_next.tv_nsec))) {
			draw_frame();
			l_next.tv_nsec += FRAME_NS;
			if (l_next.tv_nsec >= 1000000000L) {
				l_next.tv_nsec -= 1000000000L;
				l_next.tv_sec += 1;
			}
			if ((l_now.tv_sec > l_next.tv_sec) || ((l_now.tv_sec == l_next.tv_sec) && (l_now.tv_nsec >= l_next.tv_nsec)))
				l_next = l_now;		// (fell behind: no catching up)
		}
		ts.tv_sec = 0;
		ts.tv_nsec = 2000000; // 2ms between looks at the keys and the queue
		nanosleep(&ts, NULL);
	}

	end_curses();
	if (server_died == 2) {
		fprintf(stderr, "nconsole: the machine was powered off.\n");
	} else if (server_died) {
		fprintf(stderr, "nconsole: server died.\n");
	} else {
		io_driver_post_backchannel(IO_CMD_CLIENTDEAD, 0);
		ts.tv_sec = 0;
		ts.tv_nsec = 500000000; // 500ms
		nanosleep(&ts, NULL); // wait for the server to receive CLIENTDEAD
	}
	mem_driver_shutdown();
	fprintf(stderr, "nconsole: exiting...\n");
	return 0;
}
