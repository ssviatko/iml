// The Qt console's link to the IML machine: a small C layer over memio_driver.c, sound.c
// and the character ROM, so the C++ side never includes memio_driver.h (its <tgmath.h> and
// its C declarations don't mix well with C++). Everything here is what fastconsole.c does,
// split into calls.
#ifndef IML_LINK_H
#define IML_LINK_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// the picture the console draws every mode into: 960 x 544 (mode 10's size), 0xAARRGGBB
#define IML_SCREEN_W 960
#define IML_SCREEN_H 544

// mouse events (as in memio_driver.h)
#define IML_MOUSE_PRESS 1
#define IML_MOUSE_RELEASE 2
#define IML_MOUSE_MOVE 3

// what iml_poll() reports
#define IML_EV_NONE 0		// nothing waiting
#define IML_EV_OTHER 1		// a message the link dealt with itself (sound)
#define IML_EV_SERVERALIVE 2
#define IML_EV_SERVERDEAD 3
#define IML_EV_POWEROFF 4

// attach to the shared memory and the message queues (ftok on "token" in the current
// directory: be in the server's directory first). Sets the soft switches the way the
// servers and fconsole do
void iml_startup(void);
// before starting a server: take away the shared memory and the two queues a machine left
// behind (found through "token" in the current directory). Returns how many were removed
int iml_clean_ipc(void);
// the next message from the server, IML_EV_*. Sound messages go to the sound system
int iml_poll(void);
// after SERVERALIVE: tell the server we're here, start the sound (A_DEVICE: an ALSA device,
// NULL for "default", "none" for none) and mark the console as one that draws the screen
void iml_client_alive(const char *a_sound_device);
// the sound on another device while connected (the sound restarts: what's playing stops)
void iml_set_sound(const char *a_sound_device);
// the serial ports (docs/serial.md): A_DEVICE (a tty; "" or NULL: none) on port A_PORT
// (0-3), after iml_client_alive. Returns nonzero if the device can't be used (the reason
// is on stderr). iml_serial_check only looks
#define IML_SERIAL_PORTS 4
int iml_serial_open(int a_port, const char *a_device);
int iml_serial_check(const char *a_device);
// the ALSA output devices: A_FN(name, description, A_CTX) for each (none without ALSA).
// Returns 0 when this console was built without ALSA
int iml_list_sound_devices(void (*a_fn)(const char *, const char *, void *), void *a_ctx);
// leave: A_TELL_SERVER nonzero sends CLIENTDEAD (not when the server has gone already).
// Stops the sound and lets go of the shared memory
void iml_shutdown(int a_tell_server);

// draw the current video mode into A_PIX (IML_SCREEN_W x IML_SCREEN_H). Sets IO_VIDBUSY
// while it reads the video memory; iml_frame_done() clears it once the frame is shown
void iml_render(uint32_t *a_pix);
void iml_frame_done(void);
// $80 in IO_MOUSEQ_INT: the program draws its own mouse pointer, so hide the system's
int iml_mouse_on(void);

// a key (the machine's code: 13 Return, 8 Backspace/Left ...)
void iml_key(uint8_t a_code);
void iml_warm_reset(void);
// IO_SPEED: the CPU held to 1-255 MHz, 0 full speed. The server reads it as it runs (a
// program can change it too)
int iml_get_speed(void);
void iml_set_speed(int a_mhz);
void iml_request_poweroff(void);
// a mouse event at A_X, A_Y in the 960 x 544 picture (clamped to it), converted to the
// current mode's units (pixels; the character cell in the text modes). A move to where the
// last event was isn't sent
void iml_mouse(int a_kind, int a_button, int a_x, int a_y);

// the 3D hardware's input (docs/3d.md): a key going down or up (A_CODE: the X key code,
// QKeyEvent::nativeScanCode()), every key up (the focus lost), relative mouse mode
// (IO_MOUSE_REL: is it on; turn it off) and the motion in it
void iml_key_event(int a_code, int a_down);
void iml_keys_up(void);
int iml_mouse_rel(void);
void iml_mouse_rel_off(void);
void iml_mouse_motion(int a_dx, int a_dy, int a_dw);

#ifdef __cplusplus
}
#endif

#endif // IML_LINK_H
