#include <stdint.h>
#include "common.h"
#define m68k_mem_read8 old_rd8
#define m68k_mem_read16 old_rd16
#define m68k_mem_read32 old_rd32
#define m68k_mem_write8 old_wr8
#define m68k_mem_write16 old_wr16
#define m68k_mem_write32 old_wr32
#define m68k_driver_startup old_startup
#define engine_m68k_init old_init
#define engine_m68k_reset old_reset
#define engine_m68k_step old_step
#define engine_m68k_cycle_count old_cycle_count
#define engine_m68k_halted old_halted
#define engine_m68k_irq old_irq
#include "legacy/m68k_engine.c"
void old_get(xregs *q) { memset(q, 0, sizeof *q); memcpy(q->d, D, sizeof D); memcpy(q->a, A, sizeof A); q->other_sp = other_sp; q->pc = pc;
  q->ppc = ppc; q->sr = sr; q->ir = ir; q->stopped = stopped; q->halted = halted; q->irq_level = irq_level; q->cycles = cycles; }
void old_set(const xregs *q) { memcpy(D, q->d, sizeof D); memcpy(A, q->a, sizeof A); other_sp = q->other_sp; pc = q->pc;
  ppc = q->ppc; sr = q->sr; ir = q->ir; stopped = q->stopped; halted = q->halted; irq_level = q->irq_level; cycles = q->cycles; }
// the old engine's handler for each opcode, and its handlers by name (for the decoder check)
void *old_handler(uint16_t op) { return (void *)optab[op]; }
static const struct { const char *n; void *f; } old_fns[] = {
  { "logi_sr", (void *)op_logi_sr },
  { "movep", (void *)op_movep },
  { "bit_dyn", (void *)op_bit_dyn },
  { "bit_st", (void *)op_bit_st },
  { "imm", (void *)op_imm },
  { "move", (void *)op_move },
  { "movea", (void *)op_movea },
  { "reset", (void *)op_reset },
  { "nop", (void *)op_nop },
  { "stop", (void *)op_stop },
  { "rte", (void *)op_rte },
  { "rts", (void *)op_rts },
  { "trapv", (void *)op_trapv },
  { "rtr", (void *)op_rtr },
  { "trap", (void *)op_trap },
  { "link", (void *)op_link },
  { "unlk", (void *)op_unlk },
  { "move_usp", (void *)op_move_usp },
  { "jsr", (void *)op_jsr },
  { "jmp", (void *)op_jmp },
  { "chk", (void *)op_chk },
  { "lea", (void *)op_lea },
  { "move_from_sr", (void *)op_move_from_sr },
  { "move_to_ccr", (void *)op_move_to_ccr },
  { "move_to_sr", (void *)op_move_to_sr },
  { "unary", (void *)op_unary },
  { "nbcd", (void *)op_nbcd },
  { "swap", (void *)op_swap },
  { "pea", (void *)op_pea },
  { "ext", (void *)op_ext },
  { "movem", (void *)op_movem },
  { "tst", (void *)op_tst },
  { "tas", (void *)op_tas },
  { "dbcc", (void *)op_dbcc },
  { "scc", (void *)op_scc },
  { "addq", (void *)op_addq },
  { "bcc", (void *)op_bcc },
  { "moveq", (void *)op_moveq },
  { "div", (void *)op_div },
  { "mul", (void *)op_mul },
  { "xop", (void *)op_xop },
  { "exg", (void *)op_exg },
  { "alu", (void *)op_alu },
  { "alua", (void *)op_alua },
  { "cmpm", (void *)op_cmpm },
  { "shift_reg", (void *)op_shift_reg },
  { "shift_mem", (void *)op_shift_mem },
  { "illegal", (void *)op_illegal },
};
void *old_fn(const char *n) { for (unsigned i = 0; i < sizeof old_fns / sizeof old_fns[0]; i++) if (!strcmp(old_fns[i].n, n)) return old_fns[i].f; return 0; }
