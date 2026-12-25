#include "z80_engine.h"

/*
Zilog Z80 CPU core.

Implements the full documented instruction set plus the commonly known undocumented
behavior: the X/Y (bit 3/5) flags, IXH/IXL/IYH/IYL, SLL, IN F,(C), the DDCB/FDCB
register-copy forms, the extra ED NOPs, and MEMPTR (WZ) for BIT n,(HL) flags. Timing is
in T-states.

This is the second engine; the first is in legacy/z80_engine.c, and this one does exactly
what it did (registers, flags, cycles, R, MEMPTR, the order of the writes), faster:

- Threaded dispatch: every opcode of every group (none, DD/FD, CB, DDCB/FDCB, ED) has its
  own label in run(), and each ends by fetching the next opcode and jumping straight to it
  through its group's table (GCC's computed goto). The DD/FD group is one table run with
  xy holding IX or IY (written back after the instruction). The handlers are written out
  by a generator (test/ez80/gen/gen.py: edit it, pre.c or post.c there, not this file),
  each with its operands, cycles and flags made constant.
- Local state: run() works on local copies of the registers (BC, DE, HL as 16 bit pairs,
  A and F apart), so the compiler keeps them in host registers, and stores them back when
  it stops. R is kept as a counter (rr, the M1 cycles) and its bit 7 (r7).
- Direct RAM: reads go through the page map (g_z80_roff, kept by memio_driver.c as the
  windows and ROM banks change) straight to memory; writes too where the map says a page
  is plain RAM (g_z80_woff), the rest through z80_mem_write. With -DZ80_HOOKED every
  access goes through the driver (the differential test, test/ez80, uses it).

engine_z80_run(n) runs up to n instructions (it stops at HALT); engine_z80_step runs one.
make ez80test checks the engine against the old one.
*/

#if __BYTE_ORDER__ != __ORDER_LITTLE_ENDIAN__
#error "z80_engine.c assumes a little endian host"
#endif

// flag bits
#define FC 0x01 // carry
#define FN 0x02 // subtract
#define FP 0x04 // parity/overflow
#define FX 0x08 // undocumented, copy of bit 3
#define FH 0x10 // half carry
#define FY 0x20 // undocumented, copy of bit 5
#define FZ 0x40 // zero
#define FS 0x80 // sign

typedef struct {
	uint16_t bc, de, hl, bc_, de_, hl_, ix, iy, sp, pc, wz;
	uint8_t a, f, a_, f_, ir, r7, rr, iff1, iff2, im, halted, ei;
	long cyc;
} cpu_t;
static cpu_t g;
static uint8_t *mem; // the memory the page map indexes (z80_mem_base)

static uint8_t szp_tab[256]; // S,Z,Y,X and parity flags for a value

static void init_tables(void)
{
	int i, j, bits;

	for (i = 0; i < 256; i++)
	{
		bits = 0;
		for (j = 0; j < 8; j++)
			bits += (i >> j) & 1;
		szp_tab[i] = (i & (FS | FY | FX)) | ((i == 0) ? FZ : 0) | (((bits & 1) == 0) ? FP : 0);
	}
}

// ---------------------------------------------------------------- memory access

static inline __attribute__((always_inline)) uint8_t rd(uint8_t *M, uint16_t a)
{
#ifdef Z80_HOOKED
	(void)M;
	return z80_mem_read(a);
#else
	return M[(uint32_t)((int32_t)a + g_z80_roff[a >> 10])];
#endif
}

static inline __attribute__((always_inline)) void wr(uint8_t *M, uint16_t a, uint8_t v)
{
#ifdef Z80_HOOKED
	(void)M;
	z80_mem_write(a, v);
#else
	int32_t o = g_z80_woff[a >> 10];
	if (o != Z80_WSLOW)
		M[(uint32_t)((int32_t)a + o)] = v;
	else
		z80_mem_write(a, v);
#endif
}

static inline __attribute__((always_inline)) uint16_t rd16(uint8_t *M, uint16_t a)
{
	return rd(M, a) | (rd(M, (uint16_t)(a + 1)) << 8);
}

static inline __attribute__((always_inline)) void wr16(uint8_t *M, uint16_t a, uint16_t v)
{
	wr(M, a, v & 0xff);
	wr(M, (uint16_t)(a + 1), v >> 8);
}

#define PUSH16(v) do { uint16_t pv_ = (v); sp--; wr(M, sp, pv_ >> 8); sp--; wr(M, sp, (uint8_t)pv_); } while (0)

// the end of every instruction: EI's delay, the count, then the next opcode (an M1 cycle)
#define NEXT do { ei >>= 1; if (--left <= 0) goto done; rr++; op = rd(M, pc++); goto *tM[op]; } while (0)
// the end of a DD/FD instruction that used xy: back into IX or IY
#define XWB do { if (which) iy = xy; else ix = xy; } while (0)

// ---------------------------------------------------------------- flags

static inline uint8_t fadd8(uint8_t a, uint8_t v, int c)
{
	unsigned res = a + v + c;

	return (res & (FS | FY | FX)) | (((res & 0xff) == 0) ? FZ : 0) |
	    ((a ^ v ^ res) & FH) | ((~(a ^ v) & (a ^ res) & 0x80) ? FP : 0) |
	    ((res > 0xff) ? FC : 0);
}

static inline uint8_t fsub8(uint8_t a, uint8_t v, int c)
{
	unsigned res = a - v - c;

	return (res & (FS | FY | FX)) | (((res & 0xff) == 0) ? FZ : 0) |
	    ((a ^ v ^ res) & FH) | (((a ^ v) & (a ^ res) & 0x80) ? FP : 0) |
	    FN | ((res & 0x100) ? FC : 0);
}

static inline uint8_t finc8(uint8_t f, uint8_t v)
{
	uint8_t res = v + 1;

	return (f & FC) | (res & (FS | FY | FX)) | ((res == 0) ? FZ : 0) |
	    (((v & 0x0f) == 0x0f) ? FH : 0) | ((v == 0x7f) ? FP : 0);
}

static inline uint8_t fdec8(uint8_t f, uint8_t v)
{
	uint8_t res = v - 1;

	return (f & FC) | (res & (FS | FY | FX)) | ((res == 0) ? FZ : 0) |
	    (((v & 0x0f) == 0x00) ? FH : 0) | ((v == 0x80) ? FP : 0) | FN;
}

static inline uint8_t fadd16(uint8_t f, uint16_t a, uint16_t v)
{
	unsigned res = a + v;

	return (f & (FS | FZ | FP)) | ((res >> 8) & (FY | FX)) |
	    (((a ^ v ^ res) & 0x1000) ? FH : 0) | ((res > 0xffff) ? FC : 0);
}

static inline uint8_t fadc16(uint8_t f, uint16_t a, uint16_t v)
{
	unsigned c = f & FC;
	unsigned res = a + v + c;

	return ((res >> 8) & (FS | FY | FX)) | (((res & 0xffff) == 0) ? FZ : 0) |
	    (((a ^ v ^ res) & 0x1000) ? FH : 0) | ((~(a ^ v) & (a ^ res) & 0x8000) ? FP : 0) |
	    ((res > 0xffff) ? FC : 0);
}

static inline uint8_t fsbc16(uint8_t f, uint16_t a, uint16_t v)
{
	unsigned c = f & FC;
	unsigned res = a - v - c;

	return ((res >> 8) & (FS | FY | FX)) | (((res & 0xffff) == 0) ? FZ : 0) |
	    (((a ^ v ^ res) & 0x1000) ? FH : 0) | (((a ^ v) & (a ^ res) & 0x8000) ? FP : 0) |
	    FN | ((res & 0x10000) ? FC : 0);
}

// DAA: A and F after it, as (A << 8) | F
static uint16_t daa(uint8_t a, uint8_t f)
{
	uint8_t corr = 0, r;
	int c = f & FC;
	int h;

	if ((f & FH) || ((a & 0x0f) > 9))
		corr |= 0x06;
	if (c || (a > 0x99))
	{
		corr |= 0x60;
		c = 1;
	}
	if (f & FN)
		h = ((f & FH) && ((a & 0x0f) < 6));
	else
		h = ((a & 0x0f) > 9);
	if (f & FN)
		r = a - corr;
	else
		r = a + corr;
	return (r << 8) | (szp_tab[r] | (f & FN) | (h ? FH : 0) | (c ? FC : 0));
}

// CB-prefix rotates and shifts: RLC RRC RL RR SLA SRA SLL SRL. The value and F after it,
// as (v << 8) | F
static inline uint16_t cbrot(int y, uint8_t v, uint8_t f)
{
	uint8_t c;

	switch (y)
	{
		case 0: c = v >> 7; v = (v << 1) | c; break;
		case 1: c = v & 1; v = (v >> 1) | (c << 7); break;
		case 2: c = v >> 7; v = (v << 1) | (f & FC); break;
		case 3: c = v & 1; v = (v >> 1) | ((f & FC) << 7); break;
		case 4: c = v >> 7; v <<= 1; break;
		case 5: c = v & 1; v = (v >> 1) | (v & 0x80); break;
		case 6: c = v >> 7; v = (v << 1) | 1; break; // SLL (undocumented)
		default: c = v & 1; v >>= 1; break;
	}
	return (v << 8) | (szp_tab[v] | c);
}

// BIT n,v. 'xy' supplies the undocumented X/Y flag source
static inline uint8_t fbit(uint8_t f, int n, uint8_t v, uint8_t xy)
{
	uint8_t t = v & (1 << n);

	return (f & FC) | FH | (xy & (FX | FY)) | (t ? 0 : (FZ | FP)) | ((n == 7 && t) ? FS : 0);
}

// flags shared by the block I/O instructions (b: B after the instruction)
static inline uint8_t fblkio(uint8_t b, uint8_t val, unsigned k)
{
	return (b & (FS | FY | FX)) | ((b == 0) ? FZ : 0) | ((val & 0x80) ? FN : 0) |
	    ((k > 0xff) ? (FH | FC) : 0) | ((szp_tab[(k & 7) ^ b] & FP));
}

// ---------------------------------------------------------------- the core
