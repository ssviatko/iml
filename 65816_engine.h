#ifndef E65816_H
#define E65816_H

// The 65816 CPU (the old engine is in legacy/65816_engine.c). It runs the same instructions
// in the same cycle counts as that one, with the same memory accesses (the writes in the
// same order); it only runs faster.

#include <stdio.h>
#include <string.h>
#include <stdlib.h>

#include "memio_driver.h"

// the registers, for engine_65816_get_regs and engine_65816_set_regs
typedef struct {
	unsigned short a, x, y, s, d, pc;
	unsigned char p, b, k, e;	// P, the data bank, the program bank, the emulation bit
	int halted, waiting;		// STP/BRK has stopped it; WAI is waiting for an interrupt
	long cycles;
} engine_65816_regs;

int engine_65816_init(unsigned char *a_memory, int a_traceflag);
void engine_65816_reset();
void engine_65816_step();			// one instruction (or an interrupt, or a WAI cycle)
int engine_65816_run(int a_steps);		// a_steps engine_65816_step()s, faster; returns a_steps
long engine_65816_cycle_count();
int engine_65816_halted();
void engine_65816_get_regs(engine_65816_regs *a_r);
void engine_65816_set_regs(const engine_65816_regs *a_r);

#endif // E65816_H
