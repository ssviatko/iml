#include <stdint.h>
#include "common.h"
#define mem_driver_read old_mrd
#define mem_driver_write old_mwr
#define engine_65816_init old_init
#define engine_65816_reset old_reset
#define engine_65816_step old_step
#define engine_65816_cycle_count old_cycle_count
#define engine_65816_halted old_halted
#include "legacy/65816_engine.c"
void old_get(xregs *r) { r->a=a.x; r->x=x.x; r->y=y.x; r->s=s.x; r->d=d.x; r->pc=pc.x; r->p=p; r->b=b; r->k=k; r->e=e;
  r->halted=engine_65816_halt; r->waiting=engine_65816_waiting; r->cycles=engine_65816_cycles; }
void old_set(const xregs *r) { a.x=r->a; x.x=r->x; y.x=r->y; s.x=r->s; d.x=r->d; pc.x=r->pc; p=r->p; b=r->b; k=r->k; e=r->e;
  engine_65816_halt=r->halted; engine_65816_waiting=r->waiting; engine_65816_cycles=r->cycles; }
