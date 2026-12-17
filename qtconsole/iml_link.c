// The Qt console's link to the IML machine (see iml_link.h). The drawing is fastconsole.c's,
// at scale 1: every mode fills the same 960 x 544 picture, which the window then scales.
#include "iml_link.h"
#include "memio_driver.h"
#include "char_rom.h"
#include "sound.h"
#ifdef HAVE_ALSA
#include <alsa/asoundlib.h>
#endif

static const uint32_t g_colors[16] = {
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

static int g_started = 0;
static int g_sound = 0;
static int g_last_x = -1, g_last_y = -1;
static int g_mouse_px = -1, g_mouse_py = -1;    // where the mouse was last, in picture pixels (-1: not yet)

void iml_startup(void)
{
    mem_driver_startup();
    io_driver_startup();
    g_started = 1;
    g_last_x = g_last_y = -1;
}

int iml_clean_ipc(void)
{
    int l_n = 0;
    key_t l_ka = ftok("token", 'A'), l_kb = ftok("token", 'B');
    if (l_ka == -1 || l_kb == -1)
        return 0;
    int l_id = shmget(l_ka, 0, 0);
    if (l_id >= 0) {
        struct shmid_ds l_ds;
        if (shmctl(l_id, IPC_STAT, &l_ds) == 0 && l_ds.shm_nattch)
            fprintf(stderr, "qconsole: the old shared memory still has %lu attached (a server still running?)\n",
                (unsigned long)l_ds.shm_nattch);
        if (shmctl(l_id, IPC_RMID, NULL) == 0)
            ++l_n;
    }
    key_t l_keys[2] = { l_ka, l_kb };
    for (int i = 0; i < 2; ++i) {
        l_id = msgget(l_keys[i], 0);
        if (l_id >= 0 && msgctl(l_id, IPC_RMID, NULL) == 0)
            ++l_n;
    }
    if (l_n)
        fprintf(stderr, "qconsole: removed %d shared memory segment/queue(s) left from before\n", l_n);
    return l_n;
}

int iml_poll(void)
{
    io_message_t l_msg;
    if (!g_started || io_driver_wait_forward(&l_msg) != 0)
        return IML_EV_NONE;
    if (l_msg.address == IO_CMD_SERVERALIVE)
        return IML_EV_SERVERALIVE;
    if (l_msg.address == IO_CMD_SERVERDEAD)
        return IML_EV_SERVERDEAD;
    if (l_msg.address == IO_CMD_POWEROFF)
        return IML_EV_POWEROFF;
    if (g_sound)
        sound_message(l_msg.address, l_msg.byte);  // (the sound's: IO_CMD_SND_*)
    return IML_EV_OTHER;
}

void iml_client_alive(const char *a_sound_device)
{
    io_driver_post_backchannel(IO_CMD_CLIENTALIVE, 0);
    sound_start(mem_driver_buffer(), a_sound_device, NULL);
    g_sound = 1;
    mem_driver_buffer()[IOSTART + IO_VIDCONSOLE] = 0x80;  // (this console sets IO_VIDBUSY)
    con_keymap_ok(mem_driver_buffer(), 1);  // (and keeps the key map)
}

void iml_set_sound(const char *a_sound_device)
{
    if (!g_sound)
        return;
    sound_stop();
    sound_start(mem_driver_buffer(), a_sound_device, NULL);
}

int iml_list_sound_devices(void (*a_fn)(const char *, const char *, void *), void *a_ctx)
{
#ifdef HAVE_ALSA
    void **l_hints;
    if (snd_device_name_hint(-1, "pcm", &l_hints) < 0)
        return 1;
    for (void **p = l_hints; *p; ++p) {
        char *l_name = snd_device_name_get_hint(*p, "NAME");
        char *l_desc = snd_device_name_get_hint(*p, "DESC");
        char *l_io = snd_device_name_get_hint(*p, "IOID");   // NULL: input and output
        if (l_name && (!l_io || !strcmp(l_io, "Output")))
            a_fn(l_name, l_desc ? l_desc : "", a_ctx);
        free(l_name);
        free(l_desc);
        free(l_io);
    }
    snd_device_name_free_hint(l_hints);
    return 1;
#else
    (void)a_fn;
    (void)a_ctx;
    return 0;
#endif
}

void iml_shutdown(int a_tell_server)
{
    if (!g_started)
        return;
    if (g_sound) {
        sound_stop();
        g_sound = 0;
    }
    if (a_tell_server)
        io_driver_post_backchannel(IO_CMD_CLIENTDEAD, 0);
    mem_driver_buffer()[IOSTART + IO_VIDBUSY] = 0x00;  // (no console drawing now)
    mem_driver_buffer()[IOSTART + IO_VIDCONSOLE] = 0x00;
    con_keymap_ok(mem_driver_buffer(), 0);
    mem_driver_shutdown();
    g_started = 0;
}

// the text modes: A_COLS x A_ROWS cells of 6 x 8 pixels, each pixel A_SCALE x A_SCALE
static void draw_text(uint32_t *a_pix, unsigned a_cols, unsigned a_rows, unsigned a_scale)
{
    const unsigned char *mem = mem_driver_buffer();
    uint32_t l_addr = vid_view_base(mem);  // (the page shown)
    int l_cursor = mem[IOSTART + IO_CON_CURSOR] >= 0x80;
    int l_mcol = -1, l_mrow = -1;   // the purple cell under the mouse (IO_MOUSE_CELL)
    if ((mem[IOSTART + IO_MOUSE_CELL] & 0x80) && (g_mouse_px >= 0)) {
        l_mcol = g_mouse_px / (int)(a_scale * 6);
        l_mrow = g_mouse_py / (int)(a_scale * 8);
    }
    for (unsigned row = 0; row < a_rows; ++row) {
        for (unsigned col = 0; col < a_cols; ++col) {
            uint8_t l_char = mem[l_addr];
            uint8_t l_fg = mem[l_addr + 1] & 0x0f;
            uint8_t l_bg = (mem[l_addr + 1] >> 4) & 0x0f;
            l_addr += 2;
            if (l_cursor && mem[IOSTART + IO_CON_CURSORH] == col && mem[IOSTART + IO_CON_CURSORV] == row) {
                uint8_t l_t = l_fg;   // the cursor: this cell inverted
                l_fg = l_bg;
                l_bg = l_t;
            }
            if ((int)col == l_mcol && (int)row == l_mrow)
                mouse_cell_colors(&l_fg, &l_bg);
            for (unsigned iy = 0; iy < 8; ++iy) {
                for (unsigned ix = 0; ix < 6; ++ix) {
                    uint32_t l_c = (((g_char_rom[l_char][iy] << (ix + 2)) & 0x80) ? g_colors[l_fg] : g_colors[l_bg]);
                    uint32_t *l_p = a_pix + (row * 8 + iy) * a_scale * IML_SCREEN_W + (col * 6 + ix) * a_scale;
                    for (unsigned sy = 0; sy < a_scale; ++sy)
                        for (unsigned sx = 0; sx < a_scale; ++sx)
                            l_p[sy * IML_SCREEN_W + sx] = l_c;
                }
            }
        }
    }
}

// the graphics modes: A_COLS x A_ROWS pixels, each A_SCALE x A_SCALE; A_4096: 12 bit color
// with the sprites and the tile layer, otherwise 16 colors, 2 pixels a byte
static void draw_gr(uint32_t *a_pix, unsigned a_cols, unsigned a_rows, unsigned a_scale, int a_4096)
{
    static uint16_t l_compose[IML_SCREEN_W * IML_SCREEN_H];
    const unsigned char *mem = mem_driver_buffer();
    if (a_4096)
        video_compose(mem, l_compose, a_cols, a_rows);
    for (unsigned row = 0; row < a_rows; ++row) {
        for (unsigned col = 0; col < a_cols; ++col) {
            uint32_t l_c;
            if (a_4096) {
                uint16_t l_v = l_compose[row * a_cols + col];
                uint32_t r = (l_v >> 8) & 0x0f, g = (l_v >> 4) & 0x0f, b = l_v & 0x0f;
                l_c = 0xff000000 | (r * 0x11) << 16 | (g * 0x11) << 8 | (b * 0x11);
            } else {
                uint8_t l_b = mem[vid_view_base(mem) + (col >> 1) + row * (a_cols >> 1)];
                l_c = g_colors[(col & 1) ? (l_b & 0x0f) : (l_b >> 4)];
            }
            uint32_t *l_p = a_pix + row * a_scale * IML_SCREEN_W + col * a_scale;
            for (unsigned sy = 0; sy < a_scale; ++sy)
                for (unsigned sx = 0; sx < a_scale; ++sx)
                    l_p[sy * IML_SCREEN_W + sx] = l_c;
        }
    }
}

void iml_render(uint32_t *a_pix)
{
    unsigned char *mem = mem_driver_buffer();
    con_frame_begin(mem);              // (a page flip asked for by IO_VID_FLIP)
    mem[IOSTART + IO_VIDBUSY] = 0x80;  // (IO_VIDBUSY: drawing a frame)
    switch (mem[IOSTART + IO_VIDMODE]) {
        case 0: draw_gr(a_pix, 120, 68, 8, 0); break;
        case 1: draw_gr(a_pix, 240, 136, 4, 0); break;
        case 2: draw_gr(a_pix, 480, 272, 2, 0); break;
        case 3: draw_gr(a_pix, 960, 544, 1, 0); break;
        case 4: draw_gr(a_pix, 120, 68, 8, 1); break;
        case 5: draw_gr(a_pix, 240, 136, 4, 1); break;
        case 6: draw_gr(a_pix, 480, 272, 2, 1); break;
        case 8: draw_text(a_pix, 40, 17, 4); break;
        case 9: draw_text(a_pix, 80, 34, 2); break;
        case 10: draw_text(a_pix, 160, 68, 1); break;
        default: break;   // (an unknown mode: the last picture stays)
    }
}

void iml_frame_done(void)
{
    if (g_started) {
        mem_driver_buffer()[IOSTART + IO_VIDBUSY] = 0x00;  // (it's on the screen)
        con_frame_end(mem_driver_buffer());                // (IO_VID_FRAMES)
    }
}

int iml_mouse_on(void)
{
    return g_started && (mem_driver_buffer()[IOSTART + IO_MOUSEQ_INT] & 0x80) != 0;
}

void iml_key(uint8_t a_code)
{
    io_driver_post_backchannel(IO_CMD_KEYPRESS, a_code);
}

void iml_warm_reset(void)
{
    io_driver_post_backchannel(IO_CMD_WARMRESET, 0);
}

int iml_get_speed(void)
{
    return g_started ? mem_driver_buffer()[IOSTART + IO_SPEED] : 0;
}

void iml_set_speed(int a_mhz)
{
    if (g_started && a_mhz >= 0 && a_mhz <= 255)
        mem_driver_buffer()[IOSTART + IO_SPEED] = (uint8_t)a_mhz;
}

void iml_request_poweroff(void)
{
    io_driver_post_backchannel(IO_CMD_POWEROFF, 0);
}

void iml_mouse(int a_kind, int a_button, int a_x, int a_y)
{
    int l_w, l_h;   // the mode's size in its own units
    switch (mem_driver_buffer()[IOSTART + IO_VIDMODE]) {
        case 0: case 4: l_w = 120; l_h = 68; break;
        case 1: case 5: l_w = 240; l_h = 136; break;
        case 8: l_w = 40; l_h = 17; break;
        case 9: l_w = 80; l_h = 34; break;
        case 10: l_w = 160; l_h = 68; break;
        case 3: l_w = 960; l_h = 544; break;
        default: l_w = 480; l_h = 272; break;
    }
    if (a_x < 0) a_x = 0;
    if (a_y < 0) a_y = 0;
    if (a_x >= IML_SCREEN_W) a_x = IML_SCREEN_W - 1;
    if (a_y >= IML_SCREEN_H) a_y = IML_SCREEN_H - 1;
    g_mouse_px = a_x;
    g_mouse_py = a_y;
    int x = a_x * l_w / IML_SCREEN_W, y = a_y * l_h / IML_SCREEN_H;
    if (a_kind == IML_MOUSE_MOVE && x == g_last_x && y == g_last_y)
        return;
    g_last_x = x;
    g_last_y = y;
    io_driver_post_backchannel(IO_CMD_MOUSE_X | ((x >> 8) & 0x0f), x & 0xff);
    io_driver_post_backchannel(IO_CMD_MOUSE_Y | ((y >> 8) & 0x0f), y & 0xff);
    io_driver_post_backchannel(IO_CMD_MOUSE_EVENT + a_kind, (a_kind == IML_MOUSE_MOVE) ? 0 : a_button);
}

void iml_key_event(int a_code, int a_down)
{
    if (g_started)
        con_key_event(mem_driver_buffer(), a_code - 8, a_down);
}

void iml_keys_up(void)
{
    if (g_started)
        con_keys_up(mem_driver_buffer());
}

int iml_mouse_rel(void)
{
    return g_started && (mem_driver_buffer()[IOSTART + IO_MOUSE_REL] & 0x80) != 0;
}

void iml_mouse_rel_off(void)
{
    if (g_started)
        mem_driver_buffer()[IOSTART + IO_MOUSE_REL] = 0;
}

void iml_mouse_motion(int a_dx, int a_dy, int a_dw)
{
    if (g_started)
        con_mouse_motion(mem_driver_buffer(), a_dx, a_dy, a_dw);
}
