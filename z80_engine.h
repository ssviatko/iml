#ifndef Z80_H
#define Z80_H

#include <stdio.h>
#include <string.h>
#include <stdlib.h>

#include "memio_driver.h"

int engine_z80_init();
void engine_z80_reset();
void engine_z80_step();
int engine_z80_run(int a_n); // up to a_n instructions (stops at HALT)
long engine_z80_cycle_count();
int engine_z80_halted();
int engine_z80_irq(uint8_t data); // maskable interrupt; returns 1 if accepted
void engine_z80_nmi(); // non-maskable interrupt

// the registers, for tests and tools
typedef struct {
	uint16_t af, bc, de, hl, af_, bc_, de_, hl_, ix, iy, sp, pc, wz;
	uint8_t i, r, iff1, iff2, im, halted, ei_delay;
	long cycles;
} engine_z80_regs;
void engine_z80_get_regs(engine_z80_regs *a_r);
void engine_z80_set_regs(const engine_z80_regs *a_r);

#endif // Z80_H
