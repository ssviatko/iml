#ifndef SOUND_H
#define SOUND_H

// The console's sound system (docs/audio.md): 32 voices after the Ensoniq DOC 5503, played
// out of the machine's memory into a continuous 48 kHz, 16 bit stereo ALSA stream. The
// voices' registers live here; the server passes every write on as IO_CMD_SND_* messages,
// which the console hands to sound_message().

#include <stdint.h>

// open the sound device (A_DEVICE: an ALSA device name, NULL for "default", "none" for no
// device; NULL A_MEM: no sound at all) and start the sound thread. Without a device (no ALSA, none to open) the
// voices still play, in silence, on time. A_DUMP, if not NULL, is a file every frame of
// the output is also written to (raw: 48 kHz, 16 bit little endian, left then right)
void sound_start(unsigned char *a_mem, const char *a_device, const char *a_dump);
// print the ALSA output devices (names for --sound-device, with their descriptions)
void sound_list_devices(void);
// stop the thread and close the device
void sound_stop(void);
// an IO_CMD_SND_* message from the server (anything else is ignored)
void sound_message(uint16_t a_address, uint8_t a_byte);

#endif // SOUND_H
