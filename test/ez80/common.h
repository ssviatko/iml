#include <stdint.h>
typedef struct { uint16_t af, bc, de, hl, af_, bc_, de_, hl_, ix, iy, sp, pc, wz;
  uint8_t i, r, iff1, iff2, im, halted, ei; long cycles; } xregs;
