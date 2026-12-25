// e65816 differential test: the new 65816 engine against the old one (legacy/), instruction
// by instruction, on random code and random states. make e65816test builds and runs it.
// Usage: e65816test STEPS HOOKED [SEED [BATCH]]
//   HOOKED 1: compare every write, in order; 0: the new engine with its direct RAM paths,
//   memory compared. BATCH > 1: the new engine runs 1-BATCH steps in one engine_65816_run
//   (the threaded core) while the old one single steps; compared after each batch.
// See test/e65816/README.
// random differential test: old engine vs new engine
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "common.h"
volatile int g_mem_irq_line = 0;
static uint8_t *memO, *memN;
typedef struct { uint32_t a; uint8_t v; } wlog;
#define LOGN 65536
static wlog logO[LOGN], logN[LOGN]; static int nO, nN;
static void fake_w(uint8_t *m, uint32_t a, uint8_t v) {
  a &= 0xffffff;
  if (a >= 0xe400 && a <= 0xffff) return;
  if (a >= 0xf00000) return;
  m[a] = v;
}
uint8_t old_mrd(uint32_t a) { return memO[a & 0xffffff]; }
void old_mwr(uint32_t a, uint8_t v) { if (nO < LOGN) { logO[nO].a = a; logO[nO].v = v; } nO++; fake_w(memO, a, v); }
uint8_t new_mrd(uint32_t a) { return memN[a & 0xffffff]; }
void new_mwr(uint32_t a, uint8_t v) { if (nN < LOGN) { logN[nN].a = a; logN[nN].v = v; } nN++; fake_w(memN, a, v); }
int old_init(unsigned char *, int); void old_step(void); int old_halted(void); void old_get(xregs*); void old_set(const xregs*);
int new_init(unsigned char *, int); void new_step(void); int new_run(int); int new_halted(void); void new_get(xregs*); void new_set(const xregs*);
static uint64_t rs = 88172645463325252ull;
static uint32_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return (uint32_t)rs; }
static void randregs(xregs *r) {
  r->a = rnd(); r->x = rnd(); r->y = rnd(); r->s = rnd(); r->pc = rnd(); r->p = rnd(); r->b = rnd(); r->k = rnd();
  r->d = (rnd() % 3) ? (rnd() & 0xff00) : rnd();           // often page aligned
  if (rnd() % 4 == 0) r->d = 0;
  r->e = (rnd() % 4 == 0);
  if (r->e) { r->p |= 0x30; r->s = 0x100 | (r->s & 0xff); r->x &= 0xff; r->y &= 0xff; }
  else if (r->p & 0x10) { r->x &= 0xff; r->y &= 0xff; }
  r->halted = 0; r->waiting = 0;
  if (rnd() % 8 == 0) r->k = 0;
  if (rnd() % 8 == 0) r->b = 0;
}
static void pr(const char *n, xregs *r) { printf("%s A=%04X X=%04X Y=%04X S=%04X D=%04X PC=%02X/%04X P=%02X B=%02X e=%d h=%d w=%d cyc=%ld\n",
  n, r->a, r->x, r->y, r->s, r->d, r->k, r->pc, r->p, r->b, r->e, r->halted, r->waiting, r->cycles); }
int main(int argc, char **argv) {
  long n = atol(argv[1]); int hooked = atoi(argv[2]); rs ^= argc > 3 ? atol(argv[3]) * 2654435761ull : 0;
  int batch = argc > 4 ? atoi(argv[4]) : 1;   // steps per new_run (the old engine single steps)
  memO = malloc(1 << 24); memN = malloc(1 << 24);
  for (long i = 0; i < (1 << 24); i += 4) { uint32_t v = rnd(); memcpy(memO + i, &v, 4); }
  memcpy(memN, memO, 1 << 24);
  old_init(memO, 0); new_init(memN, 0);
  xregs r, ro, rn; randregs(&r); r.cycles = 0; old_set(&r); new_set(&r);
  long cnt[256] = {0}; long fails = 0;
  for (long i = 0; i < n; i++) {
    old_get(&ro);
    static uint32_t lastpc; static int same;
    uint32_t pcl = ((uint32_t)ro.k << 16) | ro.pc; same = (pcl == lastpc) ? same + 1 : 0; lastpc = pcl;
    if (ro.halted || same > 20 || (rnd() % 3000 == 0)) { randregs(&r); r.cycles = ro.cycles; old_set(&r); new_set(&r); old_get(&ro); }
    g_mem_irq_line = (rnd() % 64) == 0;
    uint8_t op = memO[((uint32_t)ro.k << 16) | ro.pc]; cnt[op]++;
    xregs before = ro;
    nO = nN = 0;
    if (batch == 1) { old_step(); new_step(); } else { int bs = 1 + rnd() % batch; for (int q = 0; q < bs; q++) old_step(); new_run(bs); i += bs - 1; }
    old_get(&ro); new_get(&rn);
    int bad = memcmp(&ro, &rn, sizeof ro) != 0 || old_halted() != new_halted();
    if (hooked) { if (nO != nN) bad = 1; else for (int j = 0; j < nO && j < LOGN; j++) if (logO[j].a != logN[j].a || logO[j].v != logN[j].v) bad = 1; }
    else for (int j = 0; j < nO && j < LOGN; j++) { uint32_t a = logO[j].a & 0xffffff; if (memO[a] != memN[a]) bad = 1; }
    if (!hooked && (i % 2000000 == 0) && memcmp(memO, memN, 1 << 24)) { printf("memory differs at step %ld\n", i); bad = 1; }
    if (bad) {
      printf("MISMATCH step %ld opcode %02X irq %d\n", i, op, g_mem_irq_line); pr("before", &before); pr("old   ", &ro); pr("new   ", &rn);
      for (int j = 0; j < nO && j < 8; j++) printf(" oldw %06X=%02X", logO[j].a, logO[j].v); printf("\n");
      for (int j = 0; j < nN && j < 8; j++) printf(" neww %06X=%02X", logN[j].a, logN[j].v); printf("\n");
      if (++fails > 5) return 1;
      memcpy(memN, memO, 1 << 24); new_set(&ro);
    }
  }
  if (memcmp(memO, memN, 1 << 24)) { printf("memory differs at the end\n"); fails++; }
  int missing = 0; for (int i = 0; i < 256; i++) if (cnt[i] < 1000) missing++;
  printf("%ld steps, %d opcodes run fewer than 1000 times, %ld mismatches\n", n, missing, fails);
  return fails != 0;
}
