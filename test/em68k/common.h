#include <stdint.h>
typedef struct { uint32_t d[8], a[8], other_sp, pc, ppc; uint16_t sr, ir; int stopped, halted, irq_level; long cycles; } xregs;
