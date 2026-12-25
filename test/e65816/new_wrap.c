#include <stdint.h>
#include "common.h"
#define mem_driver_read new_mrd
#define mem_driver_write new_mwr
#define engine_65816_init new_init
#define engine_65816_reset new_reset
#define engine_65816_step new_step
#define engine_65816_run new_run
#define engine_65816_cycle_count new_cycle_count
#define engine_65816_halted new_halted
#define engine_65816_get_regs new_get_regs
#define engine_65816_set_regs new_set_regs
#include "65816_engine.c"
void new_get(xregs *r) { engine_65816_regs q; new_get_regs(&q); r->a=q.a; r->x=q.x; r->y=q.y; r->s=q.s; r->d=q.d; r->pc=q.pc;
  r->p=q.p; r->b=q.b; r->k=q.k; r->e=q.e; r->halted=q.halted; r->waiting=q.waiting; r->cycles=q.cycles; }
void new_set(const xregs *r) { engine_65816_regs q; q.a=r->a; q.x=r->x; q.y=r->y; q.s=r->s; q.d=r->d; q.pc=r->pc;
  q.p=r->p; q.b=r->b; q.k=r->k; q.e=r->e; q.halted=r->halted; q.waiting=r->waiting; q.cycles=r->cycles; new_set_regs(&q); }
