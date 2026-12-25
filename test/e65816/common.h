#include <stdint.h>
typedef struct { uint16_t a,x,y,s,d,pc; uint8_t p,b,k,e; int halted,waiting; long cycles; } xregs;
