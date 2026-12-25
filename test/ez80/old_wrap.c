#include <stdint.h>
#include "common.h"
#define z80_mem_read old_mrd
#define z80_mem_write old_mwr
#define z80_io_read old_ird
#define z80_io_write old_iwr
#define z80_driver_startup old_startup
#define engine_z80_init old_init
#define engine_z80_reset old_reset
#define engine_z80_step old_step
#define engine_z80_cycle_count old_cycle_count
#define engine_z80_halted old_halted
#define engine_z80_irq old_irq
#define engine_z80_nmi old_nmi
#include "legacy/z80_engine.c"
void old_get(xregs *q) { memset(q, 0, sizeof *q); q->af = (r[rA] << 8) | r[rF]; q->bc = (r[rB] << 8) | r[rC]; q->de = (r[rD] << 8) | r[rE]; q->hl = (r[rH] << 8) | r[rL];
  q->af_ = (rs[rA] << 8) | rs[rF]; q->bc_ = (rs[rB] << 8) | rs[rC]; q->de_ = (rs[rD] << 8) | rs[rE]; q->hl_ = (rs[rH] << 8) | rs[rL];
  q->ix = ix; q->iy = iy; q->sp = sp; q->pc = pc; q->wz = wz; q->i = reg_i; q->r = reg_r; q->iff1 = iff1; q->iff2 = iff2;
  q->im = im; q->halted = halted; q->ei = ei_delay; q->cycles = cycles; }
void old_set(const xregs *q) { r[rA] = q->af >> 8; r[rF] = q->af; r[rB] = q->bc >> 8; r[rC] = q->bc; r[rD] = q->de >> 8; r[rE] = q->de;
  r[rH] = q->hl >> 8; r[rL] = q->hl; rs[rA] = q->af_ >> 8; rs[rF] = q->af_; rs[rB] = q->bc_ >> 8; rs[rC] = q->bc_;
  rs[rD] = q->de_ >> 8; rs[rE] = q->de_; rs[rH] = q->hl_ >> 8; rs[rL] = q->hl_;
  ix = q->ix; iy = q->iy; sp = q->sp; pc = q->pc; wz = q->wz; reg_i = q->i; reg_r = q->r; iff1 = q->iff1; iff2 = q->iff2;
  im = q->im; halted = q->halted; ei_delay = q->ei; cycles = q->cycles; }
