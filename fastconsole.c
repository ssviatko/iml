#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <stdint.h>
#include <time.h>
#include <sys/time.h>
#include <stdint.h>
#include <getopt.h>

#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/XKBlib.h>

#include "memio_driver.h"
#include "char_rom.h"
#include "sound.h"

#define DEFAULTX 960   // the picture every mode is drawn into (mode 10's size)
#define DEFAULTY 544

struct option g_options[] = {
    { "scale", required_argument, NULL, 's' },
    { "exec", required_argument, NULL, 'e' },
    { "sound-device", required_argument, NULL, 'd' },	// an ALSA device (default: "default")
    { "no-sound", no_argument, NULL, 'n' },		// no sound device: sounds play in silence
    { "sound-dump", required_argument, NULL, 'w' },	// also write the sound to a raw file
    { "list-sound-devices", no_argument, NULL, 'L' },	// list the ALSA devices, then quit
    { "serial", required_argument, NULL, 'S' },		// a serial port, up to 4 times (docs/serial.md)
    { "help", no_argument, NULL, 'h' },			// the usage (also -?)
    { NULL, 0, NULL, 0 }
};

static void usage(FILE *a_f)
{
    fprintf(a_f,
        "usage: fconsole -e SERVER [options]\n"
        "\n"
        "  -e, --exec SERVER          the server to start and show (./m68k, ./65816, ./z80 ...)\n"
        "  -s, --scale N              the window's size: N times 960 x 544, N = 1-4 (default 1)\n"
        "  -d, --sound-device NAME    the ALSA device for the sound (default \"default\";\n"
        "                             pipewire or pulse for the desktop's output, Bluetooth too)\n"
        "  -n, --no-sound             no sound device: the sounds play in silence\n"
        "  -w, --sound-dump FILE      also write the sound to FILE (raw: 48 kHz, 16 bit, stereo)\n"
        "  -L, --list-sound-devices   list the ALSA output devices, then quit\n"
        "  -S, --serial DEVICE        a serial port for the machine, up to 4 times: ports 0-3\n"
        "  -?, --help                 this\n");
}

// is A_PATH a program execvp can run? (a name without a '/' is looked for on the PATH)
static int runnable(const char *a_path)
{
    if (strchr(a_path, '/'))
        return access(a_path, X_OK) == 0;
    const char *l_path = getenv("PATH");
    if (!l_path)
        return 0;
    char l_buf[4096];
    while (*l_path) {
        const char *l_end = strchr(l_path, ':');
        size_t l_n = l_end ? (size_t)(l_end - l_path) : strlen(l_path);
        snprintf(l_buf, sizeof(l_buf), "%.*s/%s", (int)l_n, l_n ? l_path : ".", a_path);
        if (access(l_buf, X_OK) == 0)
            return 1;
        l_path += l_n + (l_end ? 1 : 0);
    }
    return 0;
}

unsigned int g_width = DEFAULTX;
unsigned int g_height = DEFAULTY;
unsigned int g_scale = 1;
int *framebuf;
uint64_t g_frames = 0;

const uint32_t g_standard_colors[16] = {
    0xff000000, // Black
    0xffdd0033, // Deep Red
    0xff000099, // Dark Blue
    0xffdd22dd, // Purple
    0xff007722, // Dark Green
    0xff555555, // Dark Gray
    0xff2222ff, // Medium Blue
    0xff66aaff, // Light Blue
    0xff885500, // Brown
    0xffff6600, // Orange
    0xffaaaaaa, // Light Gray
    0xffff9988, // Pink
    0xff11dd00, // Light Green
    0xffffff00, // Yellow
    0xff44ff99, // Aquamarine
    0xffffffff  // White
};

void load_server(char *path)
{
    int pid = fork();
    if (pid == 0) {
        char *execargs[1] = { NULL };
        int success = execvp(path, execargs);
        if (success < 0) {
            fprintf(stderr, "fconsole: exec of server binary failed. errno=%d (%s)\n", errno, strerror(errno));
            exit(-1);
        }
        // don't clutter the screen
        close(0);
        close(1);
        close(2);
    }
}

static int g_mouse_wx = -1, g_mouse_wy = -1;  // where the mouse was last in the window (-1: not yet)

void draw_text(unsigned int a_cols, unsigned int a_rows, unsigned int a_scale)
{
    unsigned char *mem = mem_driver_buffer();
    uint32_t l_baseaddr = vid_view_base(mem);  // (the page shown)
    int l_mcol = -1, l_mrow = -1;   // the purple cell under the mouse (IO_MOUSE_CELL)
    if ((mem[IOSTART + IO_MOUSE_CELL] & 0x80) && (g_mouse_wx >= 0)) {
        l_mcol = g_mouse_wx / (int)(a_scale * 6);
        l_mrow = g_mouse_wy / (int)(a_scale * 8);
    }
    for (unsigned int cur_row = 0; cur_row < a_rows; ++cur_row) {
        for (unsigned int cur_col = 0; cur_col < a_cols; ++cur_col) {
            uint32_t l_framebase = (cur_col * a_scale * 6) + (cur_row * a_scale * 8 * g_width);
            uint8_t l_char = mem[l_baseaddr];
            uint8_t l_color = mem[l_baseaddr + 1] & 0x0f;
            uint8_t l_backcolor = (mem[l_baseaddr + 1] >> 4) & 0x0f;
            l_baseaddr += 2;
            if ((mem[IOSTART + IO_CON_CURSOR] >= 0x80) && ((mem[IOSTART + IO_CON_CURSORH] == cur_col) && (mem[IOSTART + IO_CON_CURSORV] == cur_row))) {
                // invert this block if it's the cursor'
                uint8_t l_temp = l_color;
                l_color = l_backcolor;
                l_backcolor = l_temp;
            }
            if (((int)cur_col == l_mcol) && ((int)cur_row == l_mrow))
                mouse_cell_colors(&l_color, &l_backcolor);
//            printf("cur_row=%d cur_col=%d a_scale=%d l_framebase %d l_char=%02X\n", cur_row, cur_col, a_scale, l_framebase, l_char);
            for (unsigned int iy = 0; iy <= 7; ++iy) {
                for (unsigned int ix = 0; ix <= 5; ++ix) {
                    if (((g_char_rom[l_char][iy] << (ix + 2)) & 0x80) == 0x80) {
                        // color in character body
                        for (unsigned int scalecounth = 0; scalecounth < a_scale; ++scalecounth) {
                            for (unsigned int scalecountv = 0; scalecountv < a_scale; ++scalecountv) {
                                framebuf[(l_framebase + (ix * a_scale) + (iy * a_scale * g_width)) + (scalecountv * g_width) + scalecounth] = g_standard_colors[l_color];
                            }
                        }
                    } else {
                        // color in background color
                        for (unsigned int scalecounth = 0; scalecounth < a_scale; ++scalecounth) {
                            for (unsigned int scalecountv = 0; scalecountv < a_scale; ++scalecountv) {
                                framebuf[(l_framebase + (ix * a_scale) + (iy * a_scale * g_width)) + (scalecountv * g_width) + scalecounth] = g_standard_colors[l_backcolor];
                            }
                        }
                    }
                }
            }
        }
    }
}

void draw_gr(unsigned int a_cols, unsigned int a_rows, unsigned int a_scale, int a_4096)
{
    static uint16_t l_compose[480 * 272];  // (4096 colors) the screen with the sprites over it
    unsigned char *mem = mem_driver_buffer();
    uint32_t l_framebase;
    uint32_t l_color;
    uint8_t l_pixel_l, l_pixel_h;
    if (a_4096)
        video_compose(mem, l_compose, a_cols, a_rows);  // the sprites (docs/advanced-graphics.md)
    for (unsigned int cur_row = 0; cur_row < a_rows; ++cur_row) {
        for (unsigned int cur_col = 0; cur_col < a_cols; ++cur_col) {
            if (a_4096) {
                l_pixel_l = l_compose[cur_row * a_cols + cur_col] & 0xff;
                l_pixel_h = l_compose[cur_row * a_cols + cur_col] >> 8;
                l_color = 0xff000000 | ((l_pixel_h & 0b00001111) << 20) | ((l_pixel_h & 0b00001111) << 16);
                l_color |= ((l_pixel_l & 0b11110000) << 8) | ((l_pixel_l & 0b11110000) << 4);
                l_color |= ((l_pixel_l & 0b00001111) << 4) | (l_pixel_l & 0b00001111);
            } else {
                l_pixel_l = mem[vid_view_base(mem) + (cur_col >> 1) + (cur_row * (a_cols >> 1))];
                (cur_col % 2) ? (l_pixel_l &= 0x0f) : (l_pixel_l >>= 4);
                l_color = g_standard_colors[l_pixel_l];
            }
            l_framebase = (cur_col * a_scale) + (cur_row * a_scale * g_width);
            for (unsigned int scalecounth = 0; scalecounth < a_scale; ++scalecounth) {
                for (unsigned int scalecountv = 0; scalecountv < a_scale; ++scalecountv) {
                    framebuf[l_framebase + (scalecountv * g_width) + scalecounth] = l_color;
                }
            }
        }
    }
}

// a mouse event at window pixel A_WX, A_WY: in the current video mode's coordinates (its
// pixels; the character cell in the text modes), as 3 messages to the server
// (IO_CMD_MOUSE_X, _Y, _EVENT). A move to where the last event was isn't sent
void mouse_post(int a_kind, int a_button, int a_wx, int a_wy)
{
    static int s_lx = -1, s_ly = -1;
    unsigned char *mem = mem_driver_buffer();
    int l_w, l_h, l_cw, l_ch;   // the mode's size, and the window pixels per unit
    switch (mem[IOSTART + IO_VIDMODE]) {
        case 0: case 4: l_w = 120; l_h = 68; break;
        case 1: case 5: l_w = 240; l_h = 136; break;
        case 8: l_w = 40; l_h = 17; break;
        case 9: l_w = 80; l_h = 34; break;
        case 10: l_w = 160; l_h = 68; break;
        case 3: l_w = 960; l_h = 544; break;
        default: l_w = 480; l_h = 272; break;
    }
    g_mouse_wx = (a_wx < 0) ? 0 : (a_wx >= g_width) ? g_width - 1 : a_wx;
    g_mouse_wy = (a_wy < 0) ? 0 : (a_wy >= g_height) ? g_height - 1 : a_wy;
    l_cw = g_width / l_w;
    l_ch = g_height / l_h;
    int x = a_wx / l_cw, y = a_wy / l_ch;
    if (a_wx < 0) x = 0;
    if (a_wy < 0) y = 0;
    if (x >= l_w) x = l_w - 1;
    if (y >= l_h) y = l_h - 1;
    if ((a_kind == MOUSE_MOVE) && (x == s_lx) && (y == s_ly))
        return;
    s_lx = x;
    s_ly = y;
    io_driver_post_backchannel(IO_CMD_MOUSE_X | ((x >> 8) & 0x0f), x & 0xff);
    io_driver_post_backchannel(IO_CMD_MOUSE_Y | ((y >> 8) & 0x0f), y & 0xff);
    io_driver_post_backchannel(IO_CMD_MOUSE_EVENT + a_kind, (a_kind == MOUSE_MOVE) ? 0 : a_button);
}

void draw()
{
    unsigned char *mem = mem_driver_buffer();
    int l_video_mode = mem[IOSTART + IO_VIDMODE];
    switch(l_video_mode) {
        case 0:
            draw_gr(120, 68, g_scale * 8, 0);
            break;
        case 1:
            draw_gr(240, 136, g_scale * 4, 0);
            break;
        case 2:
            draw_gr(480, 272, g_scale * 2, 0);
            break;
        case 3:
            draw_gr(960, 544, g_scale, 0);
            break;
        case 4:
            draw_gr(120, 68, g_scale * 8, 1);
            break;
        case 5:
            draw_gr(240, 136, g_scale * 4, 1);
            break;
        case 6:
            draw_gr(480, 272, g_scale * 2, 1);
            break;
        case 8:
            draw_text(40, 17, g_scale * 4);
            break;
        case 9:
            draw_text(80, 34, g_scale * 2);
            break;
        case 10:
            draw_text(160, 68, g_scale);
            break;
        default:
            break;
    }
}

// relative mouse mode: the pointer is kept in the window and put back in its middle when
// it strays; the motion is measured from move to move. After a warp to the middle, moves
// from before the warp can still arrive (XWayland sends them late, and may put the warp's
// own a pixel off the middle, or not send it), so each move is measured from the nearer
// of where the pointer was before the warp and the middle. One still near the old place
// 100 ms on means the warp was lost: warp again
static struct {
    int x, y;           // the pointer, as last seen
    int warping;        // a warp sent, no move from after it seen yet
    int px, py;         // while warping: the last move from before it
    Time since;         // when it was sent
} g_rel;

static void rel_warp(Display *a_dpy, Window a_win, Time a_time)
{
    XWarpPointer(a_dpy, None, a_win, 0, 0, 0, 0, (int)g_width / 2, (int)g_height / 2);
    if (!g_rel.warping) {
        g_rel.px = g_rel.x;
        g_rel.py = g_rel.y;
    }
    g_rel.warping = 1;
    g_rel.since = a_time;
}

// relative mode starts: the pointer in the middle, and nothing queued from before
static void rel_start(Display *a_dpy, Window a_win)
{
    XEvent l_ev;
    g_rel.x = (int)g_width / 2;
    g_rel.y = (int)g_height / 2;
    g_rel.warping = 0;
    XWarpPointer(a_dpy, None, a_win, 0, 0, 0, 0, g_rel.x, g_rel.y);
    XSync(a_dpy, False);
    while (XCheckTypedWindowEvent(a_dpy, a_win, MotionNotify, &l_ev))
        ;
}

static void rel_motion(Display *a_dpy, Window a_win, int a_x, int a_y, Time a_time)
{
    int cx = (int)g_width / 2, cy = (int)g_height / 2, dx, dy;
    if (g_rel.warping) {
        long l_dp = (long)(a_x - g_rel.px) * (a_x - g_rel.px) + (long)(a_y - g_rel.py) * (a_y - g_rel.py);
        long l_dc = (long)(a_x - cx) * (a_x - cx) + (long)(a_y - cy) * (a_y - cy);
        if (l_dp < l_dc) {      // (from before the warp)
            dx = a_x - g_rel.px;
            dy = a_y - g_rel.py;
            g_rel.px = a_x;
            g_rel.py = a_y;
            if (dx || dy)
                con_mouse_motion(mem_driver_buffer(), dx, dy, 0);
            if (a_time - g_rel.since > 100)
                rel_warp(a_dpy, a_win, a_time);     // (lost: again)
            return;
        }
        dx = a_x - cx;          // (the first from after it)
        dy = a_y - cy;
        g_rel.warping = 0;
    } else {
        dx = a_x - g_rel.x;
        dy = a_y - g_rel.y;
    }
    g_rel.x = a_x;
    g_rel.y = a_y;
    if (dx || dy)
        con_mouse_motion(mem_driver_buffer(), dx, dy, 0);
    if ((abs(a_x - cx) > (int)g_width / 4) || (abs(a_y - cy) > (int)g_height / 4))
        rel_warp(a_dpy, a_win, a_time);
}

int main(int argc, char **argv)
{
    int i;
    srand(time(NULL));
    int opt;
    const char *l_snd_device = NULL, *l_snd_dump = NULL;
    int l_snd_none = 0;
    const char *l_server = NULL;
    const char *l_serial[SERIAL_PORTS] = { NULL };
    int l_serials = 0;
    opterr = 0;				// (the errors are ours, below)
    while ((opt = getopt_long(argc, argv, "s:e:d:nw:S:Lh?", g_options, NULL)) != -1) {
        switch (opt) {
            case 'h':
                usage(stdout);
                exit(0);
            case '?':
                if (optopt == '?' || !strcmp(argv[optind - 1], "-?")) {	// -?
                    usage(stdout);
                    exit(0);
                }
                if (optopt)
                    fprintf(stderr, "fconsole: -%c %s\n\n", optopt,
                        strchr("sedwS", optopt) ? "needs a value" : "isn't an option");
                else
                    fprintf(stderr, "fconsole: %s isn't an option, or needs a value\n\n", argv[optind - 1]);
                usage(stderr);
                exit(1);
            case 'd':
                l_snd_device = optarg;
                break;
            case 'n':
                l_snd_none = 1;
                break;
            case 'w':
                l_snd_dump = optarg;
                break;
            case 'L':
                sound_list_devices();
                exit(0);
            case 's':
                g_scale = atoi(optarg);
                break;
            case 'e':
                l_server = optarg;
                break;
            case 'S':
                if (l_serials >= SERIAL_PORTS) {
                    fprintf(stderr, "fconsole: %d serial ports at most\n", SERIAL_PORTS);
                    exit(1);
                }
                if (con_serial_check("fconsole", optarg))
                    exit(1);
                l_serial[l_serials++] = optarg;
                break;
        }
    }
    if (optind < argc) {
        fprintf(stderr, "fconsole: what is \"%s\"?\n\n", argv[optind]);
        usage(stderr);
        exit(1);
    }

    // the server: it must be given, and be there
    if (l_server == NULL) {
        fprintf(stderr, "fconsole: no server: start one with -e (for example: ./fconsole -e ./m68k)\n\n");
        usage(stderr);
        exit(1);
    }
    if (!runnable(l_server)) {
        if (strchr(l_server, '/') && access(l_server, F_OK) == 0)
            fprintf(stderr, "fconsole: the server %s isn't a program that can be run\n", l_server);
        else
            fprintf(stderr, "fconsole: there's no server %s%s\n", l_server,
                strchr(l_server, '/') ? "" : " (a server in this directory needs ./ before it)");
        exit(1);
    }

    // sanity check the scale
    if ((g_scale < 1) || (g_scale > 4)) {
        fprintf(stderr, "fconsole: the scale must be 1-4\n");
        exit(1);
    }
    {			// the display first: without one, no server is left behind waiting
        Display *l_probe = XOpenDisplay(NULL);
        if (l_probe == NULL) {
            fprintf(stderr, "fconsole: can't open the X display (is DISPLAY set?)\n");
            exit(1);
        }
        XCloseDisplay(l_probe);
    }
    ipc_clean_stale("fconsole");    // (what a killed or crashed machine left behind)
    load_server((char *)l_server);

    // set height/g_width
    g_width = DEFAULTX * g_scale;
    g_height = DEFAULTY * g_scale;
    printf("fconsole: selecting %dx%d window (scale %d)\n", g_width, g_height, g_scale);

    printf("fconsole: starting up memory and io driver..\n");
    mem_driver_startup();
    io_driver_startup();
    printf("fconsole: started up memory driver, shmid = %d buffer = %016llX\n", mem_driver_shmid(), (long long)mem_driver_buffer());

    Display *dpy;
    XSetWindowAttributes attrs;
    Window parent;
    Window win;

    dpy = XOpenDisplay(NULL);
    if (dpy == NULL) {
        fprintf(stderr, "fconsole: can't open the X display (is DISPLAY set?)\n");
        exit(-1);
    }

    XVisualInfo vinfo;
    if (!XMatchVisualInfo(dpy, XDefaultScreen(dpy), 24, TrueColor, &vinfo))
    {
        fprintf(stderr, "fconsole: no such visual\n");
        return 1;
    }

    parent = XDefaultRootWindow(dpy);

    XSync(dpy, True);

    printf("fconsole: creating frame buffer...\n");

    Visual *visual;
    visual = vinfo.visual;

    int depth;
    depth = vinfo.depth;

    attrs.colormap = XCreateColormap(dpy, XDefaultRootWindow(dpy), visual, AllocNone);
    attrs.background_pixel = 0;
    attrs.border_pixel = 0;

    framebuf = (int *) malloc((g_width * g_height) * 4);

    // clear frame buffer to black
    for (i = 0; i < (g_width * g_height); i++)
    {
        framebuf[i] = 0xff000000;
    }

    win = XCreateWindow(dpy, parent, 100, 100, g_width, g_height, 0, depth, InputOutput,
                        visual, CWBackPixel | CWColormap | CWBorderPixel, &attrs);

    // constrict window to set size
    XSizeHints sizehints;
    sizehints.flags = PSize | PMinSize | PMaxSize;
    sizehints.min_width = g_width;
    sizehints.max_width = g_width;
    sizehints.min_height = g_height;
    sizehints.max_height = g_height;
    XSetWMNormalHints(dpy, win, &sizehints);

    XImage *ximage = XCreateImage(dpy, vinfo.visual, depth, ZPixmap, 0, (char *)framebuf, g_width, g_height, 8, g_width * 4);

    if (ximage == 0)
    {
        printf("ximage is null!\n");
    }

    XSync(dpy, True);

    // we want to get MapNotify events
    XSelectInput(dpy, win, StructureNotifyMask | ExposureMask | ButtonPressMask | PointerMotionMask | KeyPressMask | KeyReleaseMask | ButtonReleaseMask | FocusChangeMask);
    // a key held down sends no releases while it repeats, so the key map (docs/3d.md)
    // sees one press
    XkbSetDetectableAutoRepeat(dpy, True, NULL);

    Atom wm_delete = XInternAtom(dpy, "WM_DELETE_WINDOW", 1);
    XSetWMProtocols(dpy, win, &wm_delete, 1);

    // set the window's title
    XStoreName(dpy, win, "IML Fast Console");

    struct timespec ts;
    io_message_t msg;
    // wait indefinitely for SERVERALIVE. Nothing to do if the server isn't there
    printf("fconsole: waiting for server to appear...\n");
    while (io_driver_wait_forward(&msg) == -1) {
        ts.tv_sec = 0;
        ts.tv_nsec = 20000000; // 20ms
        nanosleep(&ts, NULL);
    }
    if (msg.address != IO_CMD_SERVERALIVE) {
        fprintf(stderr, "fconsole: expected IO_CMD_SERVERALIVE from server!\n");
        exit(-1);
    }
    // the CPU at its default speed, then CLIENTALIVE
    mem_driver_default_speed(msg.byte);
    io_driver_post_backchannel(IO_CMD_CLIENTALIVE, 0);
    for (int p = 0; p < l_serials; ++p)
        con_serial_open(p, l_serial[p]);
    // sound (docs/audio.md): the device (or none: --no-sound) and the sound thread
    sound_start(mem_driver_buffer(), l_snd_none ? "none" : l_snd_device, l_snd_dump);
    mem_driver_buffer()[IOSTART + IO_VIDCONSOLE] = 0x80;  // (this console sets IO_VIDBUSY)
    con_keymap_ok(mem_driver_buffer(), 1);  // (and keeps the key map)

    XGCValues gcv;
    unsigned long gcm;
    GC NormalGC;

    gcm = GCGraphicsExposures;
    gcv.graphics_exposures = 0;
    NormalGC = XCreateGC(dpy, parent, gcm, &gcv);

    XMapWindow(dpy, win);

    // an invisible cursor: while the machine's mouse is on (IO_MOUSEQ_INT = $80, as the
    // system ROM's MOUSE_ON sets it) the program draws its own, so X's is hidden over the
    // window
    char l_blank_bits[1] = { 0 };
    Pixmap l_blank = XCreateBitmapFromData(dpy, win, l_blank_bits, 1, 1);
    XColor l_black = { 0 };
    Cursor l_nocursor = XCreatePixmapCursor(dpy, l_blank, l_blank, &l_black, &l_black, 0, 0);
    XFreePixmap(dpy, l_blank);
    int l_cursor_hidden = 0;
    // relative mouse mode (IO_MOUSE_REL, docs/3d.md): the pointer grabbed and hidden, put
    // back in the middle of the window after every move; the motion goes to the totals
    // (after a warp, the moves already queued still count from where the pointer was,
    // until the warp's own move, to the middle, arrives)
    int l_rel = 0;

    // keep track of our FPS in case we're on a slow machine
    struct timeval start_time;
    struct timeval end_time;
    gettimeofday(&start_time, NULL);

    XEvent event;
    int ShiftState = 0, ControlState = 0, AltState = 0;
    int runFlag = 1;
    int server_gone = 0;	// 1: the server died, 2: the machine was powered off
    time_t poweroff_asked = 0;	// when Ctrl-Alt-Q asked the server to power off (0: not)
    while (runFlag == 1) {

        struct timespec l_frame_ts;
        // cap at 120 frames per second to prevent 100% cpu usage
        l_frame_ts.tv_nsec = 8000000;
        l_frame_ts.tv_sec = 0;
        nanosleep(&l_frame_ts, NULL);

        con_frame_begin(mem_driver_buffer());  // (a page flip asked for by IO_VID_FLIP)
        mem_driver_buffer()[IOSTART + IO_VIDBUSY] = 0x80;  // (IO_VIDBUSY: drawing a frame)
        draw();
        XPutImage(dpy, win, NormalGC, ximage, 0, 0, 0, 0, g_width, g_height);
        XFlush(dpy);
        mem_driver_buffer()[IOSTART + IO_VIDBUSY] = 0x00;  // (it's on the screen)
        con_frame_end(mem_driver_buffer());    // (IO_VID_FRAMES)
        g_frames++;

        // relative mouse mode on or off
        int l_want_rel = (mem_driver_buffer()[IOSTART + IO_MOUSE_REL] & 0x80) != 0;
        if (l_want_rel != l_rel) {
            if (l_want_rel) {
                if (XGrabPointer(dpy, win, True, PointerMotionMask | ButtonPressMask | ButtonReleaseMask,
                                 GrabModeAsync, GrabModeAsync, win, l_nocursor, CurrentTime) == GrabSuccess) {
                    rel_start(dpy, win);
                    l_rel = 1;
                } else {
                    mem_driver_buffer()[IOSTART + IO_MOUSE_REL] = 0;  // (no grab: refused)
                }
            } else {
                XUngrabPointer(dpy, CurrentTime);
                l_rel = 0;
            }
        }

        // X's cursor: hidden over the window while the machine's mouse is on
        int l_mouse_on = (mem_driver_buffer()[IOSTART + IO_MOUSEQ_INT] & 0x80) != 0;
        if (l_mouse_on != l_cursor_hidden) {
            if (l_mouse_on)
                XDefineCursor(dpy, win, l_nocursor);
            else
                XUndefineCursor(dpy, win);
            l_cursor_hidden = l_mouse_on;
        }

        // the server: gone, or the machine powered off (IO_POWEROFF)?
        while (io_driver_wait_forward(&msg) == 0) {
            if (msg.address == IO_CMD_SERVERDEAD) {
                server_gone = 1;
                runFlag = 0;
            } else if (msg.address == IO_CMD_POWEROFF) {
                server_gone = 2;
                runFlag = 0;
            } else {
                sound_message(msg.address, msg.byte);  // (the sound's: IO_CMD_SND_*)
            }
        }
        if (poweroff_asked && (time(NULL) - poweroff_asked >= 3)) {
            // no answer to Ctrl-Alt-Q (a server from before it existed?): just quit
            runFlag = 0;
        }

        while (XPending(dpy)) {
            XNextEvent(dpy, &event);
            KeySym key_symbol;
            char xlat[10];
            if ((event.type == KeyPress) || (event.type == KeyRelease))
                XLookupString(&event.xkey, xlat, 10, &key_symbol, NULL);

            if (event.type == KeyPress) {
                con_key_event(mem_driver_buffer(), (int)event.xkey.keycode - 8, 1);
                if (l_rel && (key_symbol == XK_Escape))
                    mem_driver_buffer()[IOSTART + IO_MOUSE_REL] = 0;  // (Esc leaves relative mode)
            } else if (event.type == KeyRelease) {
                con_key_event(mem_driver_buffer(), (int)event.xkey.keycode - 8, 0);
            }

            switch(event.type) {
            case FocusOut:
                // every key counts as let go, and relative mode ends. Not for a grab: the
                // desktop or an input method (IBus takes Shift) grabs the keyboard for a
                // moment when a modifier goes down, which X reports as the focus going
                // (mode NotifyGrab) and coming back (NotifyUngrab), though it never left
                if ((event.xfocus.mode == NotifyGrab) || (event.xfocus.mode == NotifyUngrab) ||
                    (event.xfocus.detail == NotifyInferior))
                    break;
                con_keys_up(mem_driver_buffer());
                mem_driver_buffer()[IOSTART + IO_MOUSE_REL] = 0;
                break;
            case Expose:
//                printf("I have been exposed!\n");
                XPutImage(dpy, win, NormalGC, ximage, 0, 0, 0, 0, g_width, g_height);
                g_frames++;
                break;
            case KeyPress:
                switch(key_symbol) {
                    case XK_Shift_L:
                    case XK_Shift_R:
                        ShiftState = 1;
                        break;
                    case XK_Control_L:
                    case XK_Control_R:
                        ControlState = 1;
                        break;
                    case XK_Alt_L:
                    case XK_Alt_R:
                        AltState = 1;
                        break;
                    default:
                        //							printf("Key: %04X ShiftState: %d ControlState: %d AltState: %d XLookupString '%s' (0x%02X)\n", (unsigned int)key_symbol, ShiftState, ControlState, AltState, xlat, xlat[0]);
                        if ((ShiftState == 0) && (ControlState == 1) && (AltState == 1) && (key_symbol == 0xff57)) {
                            // control-alt-end to reset
                            io_driver_post_backchannel(IO_CMD_WARMRESET, 0);
                            break;
                        }
                        if ((event.xkey.state & ControlMask) && (event.xkey.state & Mod1Mask) &&
                            ((key_symbol == XK_q) || (key_symbol == XK_Q))) {
                            // control-alt-Q to power off: the server stops, removes the
                            // shared memory and the queues, and answers IO_CMD_POWEROFF
                            if (!poweroff_asked) {
                                io_driver_post_backchannel(IO_CMD_POWEROFF, 0);
                                poweroff_asked = time(NULL);
                            }
                            break;
                        }
                        if (key_symbol == 0xff51)
                            xlat[0] = 0x8;
                        if (key_symbol == 0xff52)
                            xlat[0] = 0x9;
                        if (key_symbol == 0xff53)
                            xlat[0] = 0xb;
                        if (key_symbol == 0xff54)
                            xlat[0] = 0xa;
                        if (key_symbol == 0xff55)
                            xlat[0] = 0x12;
                        if (key_symbol == 0xff56)
                            xlat[0] = 0x3;
                        if (key_symbol == 0xff63)
                            xlat[0] = 0x16;
                        if ((key_symbol == XK_Tab) || (key_symbol == XK_ISO_Left_Tab))
                            xlat[0] = 0x15;     // the Tab key is ctrl-U (0x09 is the up arrow)
                        io_driver_post_backchannel(IO_CMD_KEYPRESS, xlat[0]);
                        break;
                }
                break;
            case KeyRelease:
                switch(key_symbol) {
                    case XK_Shift_L:
                    case XK_Shift_R:
                        ShiftState = 0;
                        break;
                    case XK_Control_L:
                    case XK_Control_R:
                        ControlState = 0;
                        break;
                    case XK_Alt_L:
                    case XK_Alt_R:
                        AltState = 0;
                        break;
                }
                break;
            case ButtonPress:
                if (l_rel && ((event.xbutton.button == 4) || (event.xbutton.button == 5)))
                    con_mouse_motion(mem_driver_buffer(), 0, 0, (event.xbutton.button == 4) ? 1 : -1);
                mouse_post(MOUSE_PRESS, event.xbutton.button, event.xbutton.x, event.xbutton.y);
                break;
            case ButtonRelease:
                mouse_post(MOUSE_RELEASE, event.xbutton.button, event.xbutton.x, event.xbutton.y);
                break;
            case MotionNotify:
                if (l_rel) {
                    rel_motion(dpy, win, event.xmotion.x, event.xmotion.y, event.xmotion.time);
                    break;
                }
                // (only the last of a run of moves: the ones right behind this one)
                while (XPending(dpy)) {
                    XEvent l_next;
                    XPeekEvent(dpy, &l_next);
                    if (l_next.type != MotionNotify)
                        break;
                    XNextEvent(dpy, &event);
                }
                mouse_post(MOUSE_MOVE, 0, event.xmotion.x, event.xmotion.y);
                break;
            case ClientMessage:
                char *str = XGetAtomName(dpy, event.xclient.message_type);
//                printf("ClientMessage: %s\n",str);
                if (!strcmp(str,"WM_PROTOCOLS")) {
                    runFlag = 0;
                    XFree(str);
                }
                break;
            }
        }
    }

    sound_stop();
    printf("fconsole: Shutting down X Windows...\n");
    XFreeCursor(dpy, l_nocursor);
    XFreeGC(dpy, NormalGC);
    XCloseDisplay(dpy);
    if (server_gone == 2)
        printf("fconsole: the machine was powered off.\n");
    else if (server_gone)
        printf("fconsole: server died.\n");
    else
        io_driver_post_backchannel(IO_CMD_CLIENTDEAD, 0);
    printf("fconsole: shutting down memory driver...\n");
    mem_driver_buffer()[IOSTART + IO_VIDBUSY] = 0x00;  // (no console drawing now)
    mem_driver_buffer()[IOSTART + IO_VIDCONSOLE] = 0x00;
    con_keymap_ok(mem_driver_buffer(), 0);
    mem_driver_shutdown();
    if (!server_gone) {
        ts.tv_sec = 0;
        ts.tv_nsec = 500000000; // 500ms
        nanosleep(&ts, NULL); // wait for server to receive CLIENTDEAD
    }

    gettimeofday(&end_time, NULL);
    long elapsed_secs = end_time.tv_sec - start_time.tv_sec - ((end_time.tv_usec - start_time.tv_usec < 0) ? 1 : 0); // subtract 1 if there was a usec rollover
    long elapsed_usecs = end_time.tv_usec - start_time.tv_usec + ((end_time.tv_usec - start_time.tv_usec < 0) ? 1000000 : 0); // bump usecs by 1 million usec for rollover
    printf("fconsole: %ld frames displayed in %ld seconds %ld usecs.\n", g_frames, elapsed_secs, elapsed_usecs);
    printf("fconsole: estimated console FPS: %f\n", (double)g_frames / ((double)elapsed_secs + (double)(elapsed_usecs / 1000000.0)));

    printf("fconsole: exiting...\n");

    return 0;
}

