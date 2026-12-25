#include <stdint.h>
#include "common.h"
#define z80_mem_read new_mrd
#define z80_mem_write new_mwr
#define z80_io_read new_ird
#define z80_io_write new_iwr
#define z80_mem_base new_base
#define z80_driver_startup new_startup
#define engine_z80_init new_init
#define engine_z80_reset new_reset
#define engine_z80_step new_step
#define engine_z80_run new_run
#define engine_z80_cycle_count new_cycle_count
#define engine_z80_halted new_halted
#define engine_z80_irq new_irq
#define engine_z80_nmi new_nmi
#define engine_z80_get_regs new_get_regs
#define engine_z80_set_regs new_set_regs
#include "z80_engine.c"
void new_get(xregs *q) { engine_z80_regs t; memset(q, 0, sizeof *q); new_get_regs(&t); q->af = t.af; q->bc = t.bc; q->de = t.de; q->hl = t.hl;
  q->af_ = t.af_; q->bc_ = t.bc_; q->de_ = t.de_; q->hl_ = t.hl_; q->ix = t.ix; q->iy = t.iy; q->sp = t.sp; q->pc = t.pc;
  q->wz = t.wz; q->i = t.i; q->r = t.r; q->iff1 = t.iff1; q->iff2 = t.iff2; q->im = t.im; q->halted = t.halted;
  q->ei = t.ei_delay; q->cycles = t.cycles; }
void new_set(const xregs *q) { engine_z80_regs t; t.af = q->af; t.bc = q->bc; t.de = q->de; t.hl = q->hl;
  t.af_ = q->af_; t.bc_ = q->bc_; t.de_ = q->de_; t.hl_ = q->hl_; t.ix = q->ix; t.iy = q->iy; t.sp = q->sp; t.pc = q->pc;
  t.wz = q->wz; t.i = q->i; t.r = q->r; t.iff1 = q->iff1; t.iff2 = q->iff2; t.im = q->im; t.halted = q->halted;
  t.ei_delay = q->ei; t.cycles = q->cycles; new_set_regs(&t); }
