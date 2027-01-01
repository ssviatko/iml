// nconsole - IML console for a terminal, with the screen, its colors and the cursor
// (docs/nconsole-proposal.md).
//
// Where tconsole prints the characters the server writes to the console as a stream,
// nconsole shows the text screen itself: 60 times a second it looks at the video memory
// (and the video mode and the cursor) and redraws whatever changed, in an area centered on
// the terminal. So everything shows, however it got there: CLS, the cursor position,
// colors, and programs that write to the video memory directly, such as the screen editor.
// Modes 8 and 9 use an 80 x 34 area (mode 8, 40 x 17, its top left), mode 10 160 x 68
// (a terminal that big, or a small font). The graphics modes
// are drawn pixel for pixel with the upper half block character: its foreground color is
// the upper pixel, its background the lower one, so a character cell is two pixels and
// modes 0/4 (120 x 68) take 120 x 34 cells, 1/5 (240 x 136) 240 x 68, 2/6 (480 x 272)
// 480 x 136 (a small font), and 3 (960 x 544) 960 x 272 (a very small font). When the terminal is too small for the mode it says so, and
// shows the screen once the window is made big enough (SIGWINCH).
//
// ncurses sets the terminal up (and reads the keys); the screen is drawn with ANSI 24 bit
// color, in the 16 colors fconsole uses (and the 4096 of modes 4-6). A terminal without
// 24 bit color (COLORTERM=
// truecolor or 24bit, or the terminfo RGB/Tc flag) gets the nearest colors of the 256
// color palette instead (its fixed part, 16-255: the 6x6x6 cube and the grays), if it has
// 256 colors (terminfo colors >= 256), the 4096 color modes too. A terminal smaller than 80 x 34, or one with
// neither, is an error: use tconsole there.
//
// Keys go to the server as fconsole sends them: Enter = 13, Backspace = 8, the arrows =
// 8/9/10/11 (left/up/down/right), Delete = 127. Ctrl-C and Ctrl-Z are keys too (the screen
// editor and BASIC use them). Ctrl-Alt-End sends a warm reset. Ctrl-Alt-Q powers the
// machine off: the server stops and removes the shared memory and the message queues, and
// nconsole quits (with no server yet, nconsole removes them itself), just as the monitors'
// PO command does. F10 quits nconsole (the server stops too, when it hears the console is
// gone). When the machine powers itself off (IO_POWEROFF), nconsole says so and quits.
//
// usage: nconsole [-e server] [-8] [-S device]...
//   -8 (--256): use the 256 color palette even if the terminal has 24 bit color (to test
//   how a 256 color terminal shows things)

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
#include <sys/wait.h>
#include <locale.h>
#include <langinfo.h>
// Arch Linux and its derivatives (Manjaro, EndeavourOS, ...) put the wide character
// ncurses headers straight in /usr/include, with no ncursesw directory. The Makefile
// defines ARCH_LINUX when /etc/os-release says this is one of them.
#ifdef ARCH_LINUX
#include <curses.h>
#include <term.h>
#else
#include <ncursesw/curses.h>
#include <ncursesw/term.h>
#endif

#include "memio_driver.h"
#include "cp437.h"

#define NC_COLS 80
#define NC_ROWS 34
#define TX_COLS 160			// the biggest text mode (10)
#define TX_ROWS 68
#define FRAME_NS 16666667L		// 60 frames a second
#define KEY_NC_RESET (KEY_MAX + 1)	// our code for Ctrl-Alt-End
#define KEY_NC_POWEROFF (KEY_MAX + 2)	// our code for Ctrl-Alt-Q

struct option g_options[] = {
	{ "exec", required_argument, NULL, 'e' },
	{ "serial", required_argument, NULL, 'S' },	// a serial port, up to 4 times
	{ "256", no_argument, NULL, '8' },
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
static int g_x0, g_y0;			// where the area starts on the terminal
static int g_layout_mode = -1;		// the mode the area is laid out for (-1: text, waiting)

// what's on the terminal now: a character and its color byte for each cell, and the
// colors last set (-1: unknown)
static uint8_t g_shown_ch[TX_ROWS][TX_COLS];
static uint8_t g_shown_at[TX_ROWS][TX_COLS];
static int g_shown_valid = 0;		// 0: draw everything next time
static int g_shown_mode = -1;
static int g_last_fg = -1, g_last_bg = -1;	// the colors set last (color keys, -1: unknown)
static int g_too_small = 0;		// the terminal is too small for the mode
static int g_truecolor = 1;		// 24 bit color, else the 256 color palette
static int g_pal[16];			// (256 colors) the palette entry for each color
static uint8_t g_lut[4096];		// (256 colors) the palette entry for each 12 bit color

// graphics: the upper and lower pixel's color key shown in each cell
#define GFX_COLS 960
#define GFX_ROWS 272
static int32_t g_gtop[GFX_ROWS][GFX_COLS];
static int32_t g_gbot[GFX_ROWS][GFX_COLS];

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
static int g_server_pid = 0;		// the server -e started (0: none)
static time_t g_poweroff_asked = 0;	// when Ctrl-Alt-Q asked the server to power off (0: not)

static void load_server(char *path)
{
	int pid = fork();
	if (pid > 0)
		g_server_pid = pid;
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

// the 256 color palette entry (16-255: the 6x6x6 cube, then 24 grays) nearest to r, g, b
static int nearest(int r, int g, int b)
{
	static const int l_level[6] = { 0, 95, 135, 175, 215, 255 };
	long l_best = -1;
	int l_i = 16;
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
			l_i = i;
		}
	}
	return l_i;
}

// the palette entries for the 16 colors and for the 4096 of modes 4-6 (each 4 bit part
// stands for 0, 17, 34 ... 255)
static void palette_setup(void)
{
	for (int c = 0; c < 16; ++c)
		g_pal[c] = nearest((g_colors[c] >> 16) & 0xff, (g_colors[c] >> 8) & 0xff, g_colors[c] & 0xff);
	for (int c = 0; c < 4096; ++c)
		g_lut[c] = nearest(((c >> 8) & 15) * 17, ((c >> 4) & 15) * 17, (c & 15) * 17);
}

// color keys: what goes in the escape sequence. 24 bit: the RGB value; 256 colors: the
// palette entry
static int key16(int a_c)			// one of the 16 colors
{
	return g_truecolor ? (int)g_colors[a_c] : g_pal[a_c];
}
static int key4096(int a_c)			// a 12 bit color (modes 4-6)
{
	if (!g_truecolor)
		return g_lut[a_c];
	return (((a_c >> 8) & 15) * 17 << 16) | (((a_c >> 4) & 15) * 17 << 8) | ((a_c & 15) * 17);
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
		if (a_c >= 0x80)
			return g_cp437_utf8[a_c - 0x80];	// the IBM PC characters (cp437.h)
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
			default:   return "▒";	// the checkerboard of the other control codes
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

// the foreground and background colors (color keys; -1 = leave it), unless they're set
// already
static void set_keys(int a_fg, int a_bg)
{
	char l_s[64];
	int l_n = 0;
	if ((a_fg >= 0) && (a_fg != g_last_fg)) {
		if (g_truecolor)
			l_n += snprintf(l_s + l_n, sizeof(l_s) - l_n, "\033[38;2;%d;%d;%dm",
				(a_fg >> 16) & 0xff, (a_fg >> 8) & 0xff, a_fg & 0xff);
		else
			l_n += snprintf(l_s + l_n, sizeof(l_s) - l_n, "\033[38;5;%dm", a_fg);
		g_last_fg = a_fg;
	}
	if ((a_bg >= 0) && (a_bg != g_last_bg)) {
		if (g_truecolor)
			l_n += snprintf(l_s + l_n, sizeof(l_s) - l_n, "\033[48;2;%d;%d;%dm",
				(a_bg >> 16) & 0xff, (a_bg >> 8) & 0xff, a_bg & 0xff);
		else
			l_n += snprintf(l_s + l_n, sizeof(l_s) - l_n, "\033[48;5;%dm", a_bg);
		g_last_bg = a_bg;
	}
	if (l_n)
		out_str(l_s);
}

// the colors fg, bg (0-15), unless they're set already
static void set_colors(int a_fg, int a_bg)
{
	set_keys(key16(a_fg), key16(a_bg));
}

// the terminal cursor to a cell of the area
static void move_to(int a_row, int a_col)
{
	char l_s[32];
	snprintf(l_s, sizeof(l_s), "\033[%d;%dH", g_y0 + a_row + 1, g_x0 + a_col + 1);
	out_str(l_s);
}

// is the mode a graphics mode? Its size in pixels -> a_w, a_h
static int gfx_mode(int a_mode, int *a_w, int *a_h)
{
	if ((a_mode < 0) || (a_mode > 6))
		return 0;
	*a_w = 120 << (a_mode & 3);
	*a_h = 68 << (a_mode & 3);
	return 1;
}

// the area the mode needs, in character cells
static void area_size(int a_mode, int *a_w, int *a_h)
{
	int w, h;
	if (gfx_mode(a_mode, &w, &h)) {
		*a_w = w;
		*a_h = h / 2;
	} else if (a_mode == 10) {
		*a_w = TX_COLS;
		*a_h = TX_ROWS;
	} else {
		*a_w = NC_COLS;
		*a_h = NC_ROWS;
	}
}

// the area for g_layout_mode, centered on the terminal (which is cleared). If the terminal
// is too small for it: a message asking for a bigger one, and g_too_small
static void place_area(void)
{
	int l_rows, l_cols, l_w, l_h;
	getmaxyx(stdscr, l_rows, l_cols);
	area_size(g_layout_mode, &l_w, &l_h);
	out_str("\033[?2026h\033[0m\033[2J");
	g_last_fg = g_last_bg = -1;
	g_shown_valid = 0;
	if ((l_cols < l_w) || (l_rows < l_h)) {
		char l_s[256];
		g_too_small = 1;
		if (g_layout_mode >= 0 && l_w != NC_COLS)
			snprintf(l_s, sizeof(l_s), "\033[1;1HVideo mode %d needs a terminal of %d x %d characters;\r\n"
				"this one is %d x %d. Please make the window bigger (or the\r\n"
				"font smaller). F10 quits.", g_layout_mode, l_w, l_h, l_cols, l_rows);
		else
			snprintf(l_s, sizeof(l_s), "\033[1;1HThe text screen needs a terminal of %d x %d characters;\r\n"
				"this one is %d x %d. Please make the window bigger. F10 quits.", l_w, l_h, l_cols, l_rows);
		out_str(l_s);
		out_str("\033[?2026l");
		out_flush();
		return;
	}
	g_too_small = 0;
	g_x0 = (l_cols - l_w) / 2;
	g_y0 = (l_rows - l_h) / 2;
	out_str("\033[?2026l");
}

// draw the text screen's changes (mode 8, 9 or 10)
static void draw_text(int a_mode)
{
	unsigned char *mem = mem_driver_buffer();
	int l_w, l_h;
	text_size(a_mode, &l_w, &l_h);
	int l_cursor = (mem[IOSTART + IO_CON_CURSOR] & 0x80) != 0;
	int l_ch = mem[IOSTART + IO_CON_CURSORH];
	int l_cv = mem[IOSTART + IO_CON_CURSORV];
	int l_atrow = -1, l_atcol = -1;		// where the terminal cursor is after the last cell
	char l_buf[4];
	for (int r = 0; r < l_h; ++r) {
		for (int c = 0; c < l_w; ++c) {
			uint32_t l_a = vid_view_base(mem) + (r * l_w + c) * 2;	// (the page shown)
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
	g_shown_valid = 1;
}

// the color key of pixel x, y of a graphics mode, w pixels wide (16 colors: two pixels a
// byte, the left one in the high nibble; 4096 colors: a little endian word each, $0RGB)
static uint16_t g_compose[480 * 272];	// (modes 4-6) the screen with the sprites over it

static inline int pixel(const unsigned char *a_mem, int a_deep, int a_w, int a_x, int a_y)
{
	if (a_deep)
		return key4096(g_compose[a_y * a_w + a_x]);
	uint8_t l_b = a_mem[vid_view_base(a_mem) + (a_y * a_w + a_x) / 2];
	return key16((a_x & 1) ? (l_b & 0x0f) : (l_b >> 4));
}

// draw a graphics screen's changes: each cell the upper half block, its foreground the
// upper pixel and its background the lower one (a space in the background color when the
// two are the same; without UTF-8 always a space, in the upper pixel's color)
static void draw_gfx(int a_mode)
{
	unsigned char *mem = mem_driver_buffer();
	int l_w, l_h;
	gfx_mode(a_mode, &l_w, &l_h);
	int l_deep = (a_mode >= 4);
	int l_atrow = -1, l_atcol = -1;
	if (l_deep)
		video_compose(mem, g_compose, l_w, l_h);	// the sprites (docs/advanced-graphics.md)
	for (int r = 0; r < l_h / 2; ++r) {
		for (int c = 0; c < l_w; ++c) {
			int l_top = pixel(mem, l_deep, l_w, c, r * 2);
			int l_bot = pixel(mem, l_deep, l_w, c, r * 2 + 1);
			if (g_shown_valid && (g_gtop[r][c] == l_top) && (g_gbot[r][c] == l_bot))
				continue;
			if ((r != l_atrow) || (c != l_atcol))
				move_to(r, c);
			if (!g_utf8) {
				set_keys(-1, l_top);
				out_str(" ");
			} else if (l_top == l_bot) {
				set_keys(-1, l_bot);
				out_str(" ");
			} else {
				set_keys(l_top, l_bot);
				out_str("\u2580");
			}
			g_gtop[r][c] = l_top;
			g_gbot[r][c] = l_bot;
			l_atrow = r;
			l_atcol = c + 1;
		}
	}
	g_shown_valid = 1;
}

// draw what changed since the last frame. A new mode: the area laid out again first
static void draw_frame(void)
{
	unsigned char *mem = mem_driver_buffer();
	int l_mode = mem[IOSTART + IO_VIDMODE];
	int l_w, l_h;
	if (l_mode != g_shown_mode) {
		g_layout_mode = l_mode;
		g_shown_mode = l_mode;
		place_area();
		if (!g_too_small && !text_size(l_mode, &l_w, &l_h) && !gfx_mode(l_mode, &l_w, &l_h)) {
			char l_s[64];
			snprintf(l_s, sizeof(l_s), "[video mode %d: not a mode the console shows]", l_mode);
			move_to(NC_ROWS / 2, (NC_COLS - (int)strlen(l_s)) / 2);
			out_str(l_s);
		}
	}
	con_frame_begin(mem);		// (a page flip asked for by IO_VID_FLIP: even when nothing's shown)
	if (g_too_small) {
		out_flush();
		con_frame_end(mem);
		return;
	}
	mem[IOSTART + IO_VIDBUSY] = 0x80;	// (IO_VIDBUSY: drawing a frame)
	out_str("\033[?2026h");		// (terminals that know it show the frame all at once)
	if (text_size(l_mode, &l_w, &l_h))
		draw_text(l_mode);
	else if (gfx_mode(l_mode, &l_w, &l_h))
		draw_gfx(l_mode);
	out_str("\033[?2026l");
	out_flush();
	mem[IOSTART + IO_VIDBUSY] = 0x00;	// (it's on the screen)
	con_frame_end(mem);		// (IO_VID_FRAMES)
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
		case '\t':          k = 0x15; break;	// the Tab key is ctrl-U (0x09 is the up arrow)
		case KEY_BTAB:      k = 0x15; break;
		case KEY_NC_RESET:
			io_driver_post_backchannel(IO_CMD_WARMRESET, 0);
			return;
		case KEY_NC_POWEROFF:
			// the server powers off and answers with IO_CMD_POWEROFF, which ends the loop
			if (!g_poweroff_asked) {
				io_driver_post_backchannel(IO_CMD_POWEROFF, 0);
				g_poweroff_asked = time(NULL);
			}
			return;
		case KEY_F(10):
			g_run = 0;
			return;
		case KEY_RESIZE:		// (SIGWINCH) the area laid out again, if it fits now
			g_shown_mode = -1;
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
	int l_force256 = 0;

	const char *l_serial[SERIAL_PORTS] = { NULL };
	int l_serials = 0;

	while ((opt = getopt_long(argc, argv, "e:8S:", g_options, NULL)) != -1) {
		switch (opt) {
			case 'e':
				server = optarg;
				break;
			case 'S':
				if ((l_serials >= SERIAL_PORTS) || con_serial_check("nconsole", optarg)) {
					if (l_serials >= SERIAL_PORTS)
						fprintf(stderr, "nconsole: %d serial ports at most\n", SERIAL_PORTS);
					exit(-1);
				}
				l_serial[l_serials++] = optarg;
				break;
			case '8':
				l_force256 = 1;
				break;
			default:
				fprintf(stderr, "usage: nconsole [-e server] [-8] [-S device]...\n");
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
	if (l_force256 || !truecolor()) {	// 24 bit color, or else the 256 color palette
		if (l_force256 && !colors256())
			fail("-8: the terminal doesn't have 256 colors either: use tconsole");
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
	define_key("\033\021", KEY_NC_POWEROFF);	// Ctrl-Alt-Q: Escape, ^Q (25 ms apart at most)
	define_key("\302\221", KEY_NC_POWEROFF);	// the same, from a terminal that sends Alt as
						// the 8th bit (UTF-8 U+0091)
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
		if ((k == KEY_F(10)) || (k == KEY_NC_POWEROFF))
			g_run = 0;		// (no machine to power off yet: just clean up)
		ts.tv_sec = 0;
		ts.tv_nsec = 20000000; // 20ms
		nanosleep(&ts, NULL);
	}
	if (!l_alive) {
		// quit before any server came: the server -e started (if it hasn't got going) stops,
		// and the shared memory and the message queues go, as nothing else will remove them
		end_curses();
		if (g_server_pid > 0) {
			kill(g_server_pid, SIGKILL);
			waitpid(g_server_pid, NULL, 0);
		}
		mem_driver_shutdown();
		mem_driver_dispose_shared();
		io_driver_shutdown();
		return 0;
	}
	// the CPU at its default speed; connect: the screen comes from the video memory, so no
	// character stream
	mem_driver_default_speed(msg.byte);
	io_driver_post_backchannel(IO_CMD_CLIENTALIVE, 0);
	for (int p = 0; p < l_serials; ++p)
		con_serial_open(p, l_serial[p]);
	mem_driver_buffer()[IOSTART + IO_VIDCONSOLE] = 0x80;	// (this console sets IO_VIDBUSY)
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
		if (g_poweroff_asked && (time(NULL) - g_poweroff_asked >= 3)) {
			// no answer to Ctrl-Alt-Q (a server from before it existed?): just quit
			g_run = 0;
		}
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
	mem_driver_buffer()[IOSTART + IO_VIDBUSY] = 0x00;	// (no console drawing now)
	mem_driver_buffer()[IOSTART + IO_VIDCONSOLE] = 0x00;
	mem_driver_shutdown();
	fprintf(stderr, "nconsole: exiting...\n");
	return 0;
}
