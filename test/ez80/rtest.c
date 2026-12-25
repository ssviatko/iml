// ez80 differential test: the new Z80 engine against the old one (legacy/), instruction by
// instruction, on random code, random states and a random page map. make ez80test builds
// and runs it.
// Usage: ez80test STEPS HOOKED [SEED [BATCH]]
//   HOOKED 1: compare every write (memory and I/O), in order; 0: the new engine with its
//   direct RAM paths, memory compared. BATCH > 1: the new engine runs 1-BATCH steps in one
//   engine_z80_run (the threaded core) while the old one single steps.
// See test/ez80/README.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "common.h"
#define MEMSZ (1 << 24)
#define Z80_WSLOW INT32_MIN
int32_t g_z80_roff[64], g_z80_woff[64];
static uint8_t *memO, *memN;
typedef struct { uint32_t a; uint8_t v; } wlog;
#define LOGN 65536
static wlog logO[LOGN], logN[LOGN]; static int nO, nN;
static uint32_t phys(uint16_t a) { return (uint32_t)((int32_t)a + g_z80_roff[a >> 10]); }
static void lg(wlog *l, int *n, uint32_t a, uint8_t v) { if (*n < LOGN) { l[*n].a = a; l[*n].v = v; } (*n)++; }
// the fake driver: a slow page's writes are logged and kept; the hooked engine sends every
// write here, so every write is logged
uint8_t old_mrd(uint16_t a) { return memO[phys(a)]; }
void old_mwr(uint16_t a, uint8_t v) { lg(logO, &nO, a, v); memO[phys(a)] = v; }
uint8_t old_ird(uint8_t a) { return (uint8_t)(a * 37 + 11); }
void old_iwr(uint8_t a, uint8_t v) { lg(logO, &nO, 0x1000000 | a, v); }
void old_startup(void) {}
uint8_t new_mrd(uint16_t a) { return memN[phys(a)]; }
void new_mwr(uint16_t a, uint8_t v) { lg(logN, &nN, a, v); memN[phys(a)] = v; }
uint8_t new_ird(uint8_t a) { return (uint8_t)(a * 37 + 11); }
void new_iwr(uint8_t a, uint8_t v) { lg(logN, &nN, 0x1000000 | a, v); }
void new_startup(void) {}
uint8_t *new_base(void) { return memN; }
int old_init(void); void old_step(void); int old_halted(void); void old_get(xregs*); void old_set(const xregs*);
int new_init(void); void new_step(void); int new_run(int); int new_halted(void); void new_get(xregs*); void new_set(const xregs*);
static uint64_t rs = 88172645463325252ull;
static uint32_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return (uint32_t)rs; }
static void randmap(void) {
  for (int k = 0; k < 64; k++) {
    uint32_t p = (rnd() % (MEMSZ >> 10)) << 10;
    if (rnd() % 4 == 0) p = (uint32_t)k << 10;            // often onto itself
    g_z80_roff[k] = (int32_t)p - (int32_t)(k << 10);
    g_z80_woff[k] = (rnd() % 4 == 0) ? Z80_WSLOW : g_z80_roff[k];
  }
}
static void randregs(xregs *r) {
  r->af = rnd(); r->bc = rnd(); r->de = rnd(); r->hl = rnd(); r->af_ = rnd(); r->bc_ = rnd(); r->de_ = rnd(); r->hl_ = rnd();
  r->ix = rnd(); r->iy = rnd(); r->sp = rnd(); r->pc = rnd(); r->wz = rnd(); r->i = rnd(); r->r = rnd();
  r->iff1 = rnd() & 1; r->iff2 = rnd() & 1; r->im = rnd() % 3; r->halted = 0; r->ei = rnd() & 1;
  if (rnd() % 8 == 0) r->bc &= 0x00ff;   // short block moves and loops
}
static void pr(const char *n, xregs *r) { printf("%s AF=%04X BC=%04X DE=%04X HL=%04X AF'=%04X BC'=%04X DE'=%04X HL'=%04X IX=%04X IY=%04X SP=%04X PC=%04X WZ=%04X I=%02X R=%02X iff=%d%d im=%d h=%d ei=%d cyc=%ld\n",
  n, r->af, r->bc, r->de, r->hl, r->af_, r->bc_, r->de_, r->hl_, r->ix, r->iy, r->sp, r->pc, r->wz, r->i, r->r, r->iff1, r->iff2, r->im, r->halted, r->ei, r->cycles); }
int main(int argc, char **argv) {
  long n = atol(argv[1]); int hooked = atoi(argv[2]); rs ^= argc > 3 ? atol(argv[3]) * 2654435761ull : 0;
  int batch = argc > 4 ? atoi(argv[4]) : 1;
  memO = malloc(MEMSZ); memN = malloc(MEMSZ);
  for (long i = 0; i < MEMSZ; i += 4) { uint32_t v = rnd(); memcpy(memO + i, &v, 4); }
  memcpy(memN, memO, MEMSZ);
  randmap();
  old_init(); new_init();
  xregs r, ro, rn; randregs(&r); r.cycles = 0; old_set(&r); new_set(&r);
  long cnt[6][256] = {{0}}; long fails = 0;
  for (long i = 0; i < n; i++) {
    old_get(&ro);
    static uint16_t lastpc; static int same;
    same = (ro.pc == lastpc) ? same + 1 : 0; lastpc = ro.pc;
    if (ro.halted || same > 300 || (rnd() % 24 == 0)) {
      randregs(&r); r.cycles = ro.cycles; old_set(&r); new_set(&r); old_get(&ro);
      // plant an instruction of a random group at PC (both memories)
      static const uint8_t pre[7][2] = { {0,0}, {0xcb,0}, {0xed,0}, {0xdd,0}, {0xfd,0}, {0xdd,0xcb}, {0xfd,0xcb} };
      int k = rnd() % 7; uint8_t b[4] = { pre[k][0], pre[k][1], rnd(), rnd() };
      if (k == 0) b[0] = rnd(); else if (k < 5) b[1] = rnd();
      for (int j = 0; j < 4; j++) memO[phys(ro.pc + j)] = memN[phys(ro.pc + j)] = b[j];
    }
    if (rnd() % 20000 == 0) randmap();
    uint8_t op = old_mrd(ro.pc), op2 = old_mrd(ro.pc + 1), op4 = old_mrd(ro.pc + 3);
    int grp = 0;
    if (op == 0xcb) grp = 1, op = op2; else if (op == 0xed) grp = 2, op = op2;
    else if (op == 0xdd || op == 0xfd) { grp = 3; op = op2; if (op == 0xcb) grp = 4, op = op4; }
    cnt[grp][op]++;
    xregs before = ro;
    nO = nN = 0;
    if (batch == 1) { old_step(); new_step(); }
    else { int bs = 1 + rnd() % batch, q; for (q = 0; q < bs && !old_halted(); q++) old_step(); new_run(bs); i += bs - 1; }
    old_get(&ro); new_get(&rn);
    int bad = memcmp(&ro, &rn, sizeof ro) != 0 || old_halted() != new_halted();
    if (hooked) { if (nO != nN) bad = 1; else for (int j = 0; j < nO && j < LOGN; j++) if (logO[j].a != logN[j].a || logO[j].v != logN[j].v) bad = 1; }
    for (int j = 0; j < nO && j < LOGN; j++) if (logO[j].a < 0x10000) { uint32_t a = phys(logO[j].a); if (memO[a] != memN[a]) bad = 1; }
    if ((i % 2000000 == 0) && memcmp(memO, memN, MEMSZ)) { printf("memory differs at step %ld\n", i); bad = 1; }
    if (bad) {
      printf("MISMATCH step %ld group %d opcode %02X\n", i, grp, op); pr("before", &before); pr("old   ", &ro); pr("new   ", &rn);
      for (int j = 0; j < nO && j < 8; j++) printf(" oldw %06X=%02X", logO[j].a, logO[j].v); printf("\n");
      for (int j = 0; j < nN && j < 8; j++) printf(" neww %06X=%02X", logN[j].a, logN[j].v); printf("\n");
      if (++fails > 5) return 1;
      memcpy(memN, memO, MEMSZ); new_set(&ro);
    }
  }
  if (memcmp(memO, memN, MEMSZ)) { printf("memory differs at the end\n"); fails++; }
  int missing = 0; for (int g = 0; g < 5; g++) for (int i = 0; i < 256; i++) if (cnt[g][i] < 50) missing++;
  for (int g = 0; g < 5; g++) { long mn = 1L << 60, sm = 0; for (int i = 0; i < 256; i++) { sm += cnt[g][i]; if (cnt[g][i] < mn) mn = cnt[g][i]; } printf("group %d: %ld runs, fewest %ld\n", g, sm, mn); }
  printf("%ld steps, %d opcodes (of 5 x 256) run fewer than 50 times, %ld mismatches\n", n, missing, fails);
  return fails != 0;
}
