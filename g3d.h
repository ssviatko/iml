// The 3D hardware (docs/3d.md): the command processor and the fixed point unit, at the
// soft switches $DFFE00-$DFFEFF. Called from memio_driver.c
#ifndef G3D_H
#define G3D_H

#include <stdint.h>

// the server starting: everything off, nothing set (A_MEM: the shared memory)
void g3d_reset(unsigned char *a_mem);
// a CPU write of A_BYTE to soft switch A_OFF ($200-$2FF from the start of the soft
// switches). Returns 1 if the byte is to be stored there, 0 if not (a read only one, or
// one this has already written)
int g3d_write(uint32_t a_off, uint8_t a_byte);

#endif
