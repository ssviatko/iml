#include <stdint.h>
#include "common.h"
#define m68k_mem_read8 new_rd8
#define m68k_mem_read16 new_rd16
#define m68k_mem_read32 new_rd32
#define m68k_mem_write8 new_wr8
#define m68k_mem_write16 new_wr16
#define m68k_mem_write32 new_wr32
#define m68k_mem_base new_base
#define m68k_driver_startup new_startup
#define engine_m68k_init new_init
#define engine_m68k_reset new_reset
#define engine_m68k_step new_step
#define engine_m68k_run new_run
#define engine_m68k_cycle_count new_cycle_count
#define engine_m68k_halted new_halted
#define engine_m68k_irq new_irq
#define engine_m68k_get_regs new_get_regs
#define engine_m68k_set_regs new_set_regs
#include "m68k_engine.c"
void new_get(xregs *q) { engine_m68k_regs t; memset(q, 0, sizeof *q); new_get_regs(&t); memcpy(q->d, t.d, sizeof t.d); memcpy(q->a, t.a, sizeof t.a);
  q->other_sp = t.other_sp; q->pc = t.pc; q->ppc = t.ppc; q->sr = t.sr; q->ir = t.ir; q->stopped = t.stopped; q->halted = t.halted;
  q->irq_level = t.irq_level; q->cycles = t.cycles; }
void new_set(const xregs *q) { engine_m68k_regs t; memcpy(t.d, q->d, sizeof t.d); memcpy(t.a, q->a, sizeof t.a); t.other_sp = q->other_sp;
  t.pc = q->pc; t.ppc = q->ppc; t.sr = q->sr; t.ir = q->ir; t.stopped = q->stopped; t.halted = q->halted; t.irq_level = q->irq_level;
  t.cycles = q->cycles; new_set_regs(&t); }
// the new engine's decoder: each opcode's kind, by name
const char *new_kind(uint16_t op) { static const char *names[K_count] = {
#define X(k, m, e) #k,
  KINDS(X)
#undef X
  }; return names[kind_of(op)]; }
