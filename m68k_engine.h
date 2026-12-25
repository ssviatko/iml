#ifndef M68K_H
#define M68K_H

#include <stdio.h>
#include <string.h>
#include <stdlib.h>

#include "memio_driver.h"

int engine_m68k_init();
void engine_m68k_reset();
void engine_m68k_step();
int engine_m68k_run(int a_n); // up to a_n instructions, while the CPU isn't halted (or STOPped
                              // with no interrupt to take); returns how many it ran
long engine_m68k_cycle_count();
int engine_m68k_halted(); // stopped (STOP instruction) or halted (double bus fault)
void engine_m68k_irq(int level);
// the machine's IRQ line (memio_driver.h g_mem_irq_line) is interrupt level 1
#define M68K_IRQ_LEVEL 1
 // request an autovectored interrupt at level 1-7 (0 = none)

// the registers, for tests and tools
typedef struct {
	uint32_t d[8], a[8], other_sp, pc, ppc;
	uint16_t sr, ir;
	int stopped, halted, irq_level;
	long cycles;
} engine_m68k_regs;
void engine_m68k_get_regs(engine_m68k_regs *a_r);
void engine_m68k_set_regs(const engine_m68k_regs *a_r);

#endif // M68K_H
