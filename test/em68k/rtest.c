// em68k differential test: the new 68000 engine against the old one (legacy/), instruction
// by instruction, on random code and random states. make em68ktest builds and runs it.
// Usage: em68ktest STEPS HOOKED [SEED [BATCH]]
//   HOOKED 1: compare every write, in order; 0: the new engine with its direct RAM paths,
//   memory compared. BATCH > 1: the new engine runs 1-BATCH steps in one engine_m68k_run
//   while the old one single steps. First, every opcode's decoding is compared.
// See test/em68k/README.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "common.h"
#define MEMSZ (1 << 24)
volatile int g_mem_irq_line = 0;
static uint8_t *memO, *memN;
typedef struct { uint32_t a; uint8_t v; } wlog;
#define LOGN 65536
static wlog logO[LOGN], logN[LOGN]; static int nO, nN;
// the fake driver: the 24 bit space, big endian; a write is logged, and kept below the ROM
static uint8_t frd8(uint8_t *m, uint32_t a) { return m[a & 0xffffff]; }
static uint16_t frd16(uint8_t *m, uint32_t a) { a &= 0xffffff; return (m[a] << 8) | m[(a + 1) & 0xffffff]; }
static void fwr8(uint8_t *m, wlog *l, int *n, uint32_t a, uint8_t v) { a &= 0xffffff; if (*n < LOGN) { l[*n].a = a; l[*n].v = v; } (*n)++; if (a < 0xf00000) m[a] = v; }
uint8_t old_rd8(uint32_t a) { return frd8(memO, a); }
uint16_t old_rd16(uint32_t a) { return frd16(memO, a); }
uint32_t old_rd32(uint32_t a) { return ((uint32_t)frd16(memO, a) << 16) | frd16(memO, a + 2); }
void old_wr8(uint32_t a, uint8_t v) { fwr8(memO, logO, &nO, a, v); }
void old_wr16(uint32_t a, uint16_t v) { old_wr8(a, v >> 8); old_wr8(a + 1, v); }
void old_wr32(uint32_t a, uint32_t v) { old_wr16(a, v >> 16); old_wr16(a + 2, v); }
void old_startup(void) {}
uint8_t new_rd8(uint32_t a) { return frd8(memN, a); }
uint16_t new_rd16(uint32_t a) { return frd16(memN, a); }
uint32_t new_rd32(uint32_t a) { return ((uint32_t)frd16(memN, a) << 16) | frd16(memN, a + 2); }
void new_wr8(uint32_t a, uint8_t v) { fwr8(memN, logN, &nN, a, v); }
void new_wr16(uint32_t a, uint16_t v) { new_wr8(a, v >> 8); new_wr8(a + 1, v); }
void new_wr32(uint32_t a, uint32_t v) { new_wr16(a, v >> 16); new_wr16(a + 2, v); }
void new_startup(void) {}
uint8_t *new_base(void) { return memN; }
int old_init(void); void old_step(void); int old_halted(void); void old_get(xregs*); void old_set(const xregs*);
void *old_handler(uint16_t); void *old_fn(const char *);
int new_init(void); void new_step(void); int new_run(int); int new_halted(void); void new_get(xregs*); void new_set(const xregs*);
const char *new_kind(uint16_t);
static uint64_t rs = 88172645463325252ull;
static uint32_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return (uint32_t)rs; }
static uint32_t raddr(void) {   // an address: anywhere, often in RAM, usually even
  uint32_t a = rnd() & 0xffffff;
  if (rnd() % 4) a &= 0x0fffff;
  if (rnd() % 16) a &= ~1u;
  return a;
}
static void randregs(xregs *r) {
  for (int i = 0; i < 8; i++) { r->d[i] = rnd(); r->a[i] = raddr(); if (rnd() % 8 == 0) r->d[i] &= 0xff; }
  r->other_sp = raddr(); r->pc = raddr(); r->ppc = r->pc; r->sr = rnd() & 0xa71f; r->ir = rnd();
  if (rnd() % 4) r->sr &= ~0x8000;   // trace off, mostly
  r->stopped = 0; r->halted = 0; r->irq_level = (rnd() % 16 == 0) ? rnd() % 8 : 0;
}
static void pr(const char *n, xregs *r) {
  printf("%s PC=%06X SR=%04X D=", n, r->pc, r->sr); for (int i = 0; i < 8; i++) printf("%08X ", r->d[i]);
  printf("A="); for (int i = 0; i < 8; i++) printf("%08X ", r->a[i]);
  printf("osp=%08X ppc=%06X ir=%04X st=%d h=%d irq=%d cyc=%ld\n", r->other_sp, r->ppc, r->ir, r->stopped, r->halted, r->irq_level, r->cycles); }
int main(int argc, char **argv) {
  long n = atol(argv[1]); int hooked = atoi(argv[2]); rs ^= argc > 3 ? atol(argv[3]) * 2654435761ull : 0;
  int batch = argc > 4 ? atoi(argv[4]) : 1;
  memO = malloc(MEMSZ); memN = malloc(MEMSZ);
  for (long i = 0; i < MEMSZ; i += 4) { uint32_t v = rnd(); memcpy(memO + i, &v, 4); }
  memcpy(memN, memO, MEMSZ);
  old_init(); new_init();
  long fails = 0;
  // every opcode decodes to the same instruction
  for (int op = 0; op < 65536; op++)
    if (old_handler(op) != old_fn(new_kind(op))) { if (fails++ < 10) printf("DECODE MISMATCH opcode %04X: new says %s\n", op, new_kind(op)); }
  if (fails) { printf("%ld opcodes decoded differently\n", fails); return 1; }
  xregs r, ro, rn; randregs(&r); r.cycles = 0; old_set(&r); new_set(&r);
  static long cnt[65536]; long excs = 0;
  for (long i = 0; i < n; i++) {
    old_get(&ro);
    static uint32_t lastpc; static int same;
    same = (ro.pc == lastpc) ? same + 1 : 0; lastpc = ro.pc;
    if (ro.halted || ro.stopped || same > 50 || (rnd() % 16 == 0)) { randregs(&r); r.cycles = ro.cycles; old_set(&r); new_set(&r); old_get(&ro); }
    g_mem_irq_line = (rnd() % 64) == 0;
    uint16_t op = old_rd16(ro.pc & ~1u); cnt[op]++;
    xregs before = ro;
    nO = nN = 0;
    if (batch == 1) { old_step(); new_step(); }
    else { int bs = 1 + rnd() % batch, q; for (q = 0; q < bs && !old_halted(); q++) old_step(); new_run(bs); i += bs - 1; }
    old_get(&ro); new_get(&rn);
    if (ro.sr & 0x2000 && !(before.sr & 0x2000)) excs++;
    int bad = memcmp(&ro, &rn, sizeof ro) != 0 || old_halted() != new_halted();
    if (hooked) { if (nO != nN) bad = 1; else for (int j = 0; j < nO && j < LOGN; j++) if (logO[j].a != logN[j].a || logO[j].v != logN[j].v) bad = 1; }
    for (int j = 0; j < nO && j < LOGN; j++) { uint32_t a = logO[j].a; if (memO[a] != memN[a]) bad = 1; }
    if ((i % 2000000 == 0) && memcmp(memO, memN, MEMSZ)) { printf("memory differs at step %ld\n", i); bad = 1; }
    if (bad) {
      printf("MISMATCH step %ld opcode %04X (%s)\n", i, op, new_kind(op)); pr("before", &before); pr("old   ", &ro); pr("new   ", &rn);
      for (int j = 0; j < nO && j < 8; j++) printf(" oldw %06X=%02X", logO[j].a, logO[j].v); printf("\n");
      for (int j = 0; j < nN && j < 8; j++) printf(" neww %06X=%02X", logN[j].a, logN[j].v); printf("\n");
      if (++fails > 5) return 1;
      memcpy(memN, memO, MEMSZ); new_set(&ro);
    }
  }
  if (memcmp(memO, memN, MEMSZ)) { printf("memory differs at the end\n"); fails++; }
  int missing = 0; for (int i = 0; i < 65536; i++) if (cnt[i] == 0 && old_handler(i) != old_fn("illegal")) missing++;
  printf("%ld steps, %d legal opcodes never run, %ld went into supervisor mode, %ld mismatches\n", n, missing, excs, fails);
  return fails != 0;
}
