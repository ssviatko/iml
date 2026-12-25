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

static void run(int left)
{
	static void *const tM[256] = {
		&&M_00, &&M_01, &&M_02, &&M_03, &&M_04, &&M_05, &&M_06, &&M_07,
		&&M_08, &&M_09, &&M_0A, &&M_0B, &&M_0C, &&M_0D, &&M_0E, &&M_0F,
		&&M_10, &&M_11, &&M_12, &&M_13, &&M_14, &&M_15, &&M_16, &&M_17,
		&&M_18, &&M_19, &&M_1A, &&M_1B, &&M_1C, &&M_1D, &&M_1E, &&M_1F,
		&&M_20, &&M_21, &&M_22, &&M_23, &&M_24, &&M_25, &&M_26, &&M_27,
		&&M_28, &&M_29, &&M_2A, &&M_2B, &&M_2C, &&M_2D, &&M_2E, &&M_2F,
		&&M_30, &&M_31, &&M_32, &&M_33, &&M_34, &&M_35, &&M_36, &&M_37,
		&&M_38, &&M_39, &&M_3A, &&M_3B, &&M_3C, &&M_3D, &&M_3E, &&M_3F,
		&&M_40, &&M_41, &&M_42, &&M_43, &&M_44, &&M_45, &&M_46, &&M_47,
		&&M_48, &&M_49, &&M_4A, &&M_4B, &&M_4C, &&M_4D, &&M_4E, &&M_4F,
		&&M_50, &&M_51, &&M_52, &&M_53, &&M_54, &&M_55, &&M_56, &&M_57,
		&&M_58, &&M_59, &&M_5A, &&M_5B, &&M_5C, &&M_5D, &&M_5E, &&M_5F,
		&&M_60, &&M_61, &&M_62, &&M_63, &&M_64, &&M_65, &&M_66, &&M_67,
		&&M_68, &&M_69, &&M_6A, &&M_6B, &&M_6C, &&M_6D, &&M_6E, &&M_6F,
		&&M_70, &&M_71, &&M_72, &&M_73, &&M_74, &&M_75, &&M_76, &&M_77,
		&&M_78, &&M_79, &&M_7A, &&M_7B, &&M_7C, &&M_7D, &&M_7E, &&M_7F,
		&&M_80, &&M_81, &&M_82, &&M_83, &&M_84, &&M_85, &&M_86, &&M_87,
		&&M_88, &&M_89, &&M_8A, &&M_8B, &&M_8C, &&M_8D, &&M_8E, &&M_8F,
		&&M_90, &&M_91, &&M_92, &&M_93, &&M_94, &&M_95, &&M_96, &&M_97,
		&&M_98, &&M_99, &&M_9A, &&M_9B, &&M_9C, &&M_9D, &&M_9E, &&M_9F,
		&&M_A0, &&M_A1, &&M_A2, &&M_A3, &&M_A4, &&M_A5, &&M_A6, &&M_A7,
		&&M_A8, &&M_A9, &&M_AA, &&M_AB, &&M_AC, &&M_AD, &&M_AE, &&M_AF,
		&&M_B0, &&M_B1, &&M_B2, &&M_B3, &&M_B4, &&M_B5, &&M_B6, &&M_B7,
		&&M_B8, &&M_B9, &&M_BA, &&M_BB, &&M_BC, &&M_BD, &&M_BE, &&M_BF,
		&&M_C0, &&M_C1, &&M_C2, &&M_C3, &&M_C4, &&M_C5, &&M_C6, &&M_C7,
		&&M_C8, &&M_C9, &&M_CA, &&M_CB, &&M_CC, &&M_CD, &&M_CE, &&M_CF,
		&&M_D0, &&M_D1, &&M_D2, &&M_D3, &&M_D4, &&M_D5, &&M_D6, &&M_D7,
		&&M_D8, &&M_D9, &&M_DA, &&M_DB, &&M_DC, &&M_DD, &&M_DE, &&M_DF,
		&&M_E0, &&M_E1, &&M_E2, &&M_E3, &&M_E4, &&M_E5, &&M_E6, &&M_E7,
		&&M_E8, &&M_E9, &&M_EA, &&M_EB, &&M_EC, &&M_ED, &&M_EE, &&M_EF,
		&&M_F0, &&M_F1, &&M_F2, &&M_F3, &&M_F4, &&M_F5, &&M_F6, &&M_F7,
		&&M_F8, &&M_F9, &&M_FA, &&M_FB, &&M_FC, &&M_FD, &&M_FE, &&M_FF,
	};
	static void *const tX[256] = {
		&&X_00, &&X_01, &&X_02, &&X_03, &&X_04, &&X_05, &&X_06, &&X_07,
		&&X_08, &&X_09, &&X_0A, &&X_0B, &&X_0C, &&X_0D, &&X_0E, &&X_0F,
		&&X_10, &&X_11, &&X_12, &&X_13, &&X_14, &&X_15, &&X_16, &&X_17,
		&&X_18, &&X_19, &&X_1A, &&X_1B, &&X_1C, &&X_1D, &&X_1E, &&X_1F,
		&&X_20, &&X_21, &&X_22, &&X_23, &&X_24, &&X_25, &&X_26, &&X_27,
		&&X_28, &&X_29, &&X_2A, &&X_2B, &&X_2C, &&X_2D, &&X_2E, &&X_2F,
		&&X_30, &&X_31, &&X_32, &&X_33, &&X_34, &&X_35, &&X_36, &&X_37,
		&&X_38, &&X_39, &&X_3A, &&X_3B, &&X_3C, &&X_3D, &&X_3E, &&X_3F,
		&&X_40, &&X_41, &&X_42, &&X_43, &&X_44, &&X_45, &&X_46, &&X_47,
		&&X_48, &&X_49, &&X_4A, &&X_4B, &&X_4C, &&X_4D, &&X_4E, &&X_4F,
		&&X_50, &&X_51, &&X_52, &&X_53, &&X_54, &&X_55, &&X_56, &&X_57,
		&&X_58, &&X_59, &&X_5A, &&X_5B, &&X_5C, &&X_5D, &&X_5E, &&X_5F,
		&&X_60, &&X_61, &&X_62, &&X_63, &&X_64, &&X_65, &&X_66, &&X_67,
		&&X_68, &&X_69, &&X_6A, &&X_6B, &&X_6C, &&X_6D, &&X_6E, &&X_6F,
		&&X_70, &&X_71, &&X_72, &&X_73, &&X_74, &&X_75, &&X_76, &&X_77,
		&&X_78, &&X_79, &&X_7A, &&X_7B, &&X_7C, &&X_7D, &&X_7E, &&X_7F,
		&&X_80, &&X_81, &&X_82, &&X_83, &&X_84, &&X_85, &&X_86, &&X_87,
		&&X_88, &&X_89, &&X_8A, &&X_8B, &&X_8C, &&X_8D, &&X_8E, &&X_8F,
		&&X_90, &&X_91, &&X_92, &&X_93, &&X_94, &&X_95, &&X_96, &&X_97,
		&&X_98, &&X_99, &&X_9A, &&X_9B, &&X_9C, &&X_9D, &&X_9E, &&X_9F,
		&&X_A0, &&X_A1, &&X_A2, &&X_A3, &&X_A4, &&X_A5, &&X_A6, &&X_A7,
		&&X_A8, &&X_A9, &&X_AA, &&X_AB, &&X_AC, &&X_AD, &&X_AE, &&X_AF,
		&&X_B0, &&X_B1, &&X_B2, &&X_B3, &&X_B4, &&X_B5, &&X_B6, &&X_B7,
		&&X_B8, &&X_B9, &&X_BA, &&X_BB, &&X_BC, &&X_BD, &&X_BE, &&X_BF,
		&&X_C0, &&X_C1, &&X_C2, &&X_C3, &&X_C4, &&X_C5, &&X_C6, &&X_C7,
		&&X_C8, &&X_C9, &&X_CA, &&X_CB, &&X_CC, &&X_CD, &&X_CE, &&X_CF,
		&&X_D0, &&X_D1, &&X_D2, &&X_D3, &&X_D4, &&X_D5, &&X_D6, &&X_D7,
		&&X_D8, &&X_D9, &&X_DA, &&X_DB, &&X_DC, &&X_DD, &&X_DE, &&X_DF,
		&&X_E0, &&X_E1, &&X_E2, &&X_E3, &&X_E4, &&X_E5, &&X_E6, &&X_E7,
		&&X_E8, &&X_E9, &&X_EA, &&X_EB, &&X_EC, &&X_ED, &&X_EE, &&X_EF,
		&&X_F0, &&X_F1, &&X_F2, &&X_F3, &&X_F4, &&X_F5, &&X_F6, &&X_F7,
		&&X_F8, &&X_F9, &&X_FA, &&X_FB, &&X_FC, &&X_FD, &&X_FE, &&X_FF,
	};
	static void *const tC[256] = {
		&&C_00, &&C_01, &&C_02, &&C_03, &&C_04, &&C_05, &&C_06, &&C_07,
		&&C_08, &&C_09, &&C_0A, &&C_0B, &&C_0C, &&C_0D, &&C_0E, &&C_0F,
		&&C_10, &&C_11, &&C_12, &&C_13, &&C_14, &&C_15, &&C_16, &&C_17,
		&&C_18, &&C_19, &&C_1A, &&C_1B, &&C_1C, &&C_1D, &&C_1E, &&C_1F,
		&&C_20, &&C_21, &&C_22, &&C_23, &&C_24, &&C_25, &&C_26, &&C_27,
		&&C_28, &&C_29, &&C_2A, &&C_2B, &&C_2C, &&C_2D, &&C_2E, &&C_2F,
		&&C_30, &&C_31, &&C_32, &&C_33, &&C_34, &&C_35, &&C_36, &&C_37,
		&&C_38, &&C_39, &&C_3A, &&C_3B, &&C_3C, &&C_3D, &&C_3E, &&C_3F,
		&&C_40, &&C_41, &&C_42, &&C_43, &&C_44, &&C_45, &&C_46, &&C_47,
		&&C_48, &&C_49, &&C_4A, &&C_4B, &&C_4C, &&C_4D, &&C_4E, &&C_4F,
		&&C_50, &&C_51, &&C_52, &&C_53, &&C_54, &&C_55, &&C_56, &&C_57,
		&&C_58, &&C_59, &&C_5A, &&C_5B, &&C_5C, &&C_5D, &&C_5E, &&C_5F,
		&&C_60, &&C_61, &&C_62, &&C_63, &&C_64, &&C_65, &&C_66, &&C_67,
		&&C_68, &&C_69, &&C_6A, &&C_6B, &&C_6C, &&C_6D, &&C_6E, &&C_6F,
		&&C_70, &&C_71, &&C_72, &&C_73, &&C_74, &&C_75, &&C_76, &&C_77,
		&&C_78, &&C_79, &&C_7A, &&C_7B, &&C_7C, &&C_7D, &&C_7E, &&C_7F,
		&&C_80, &&C_81, &&C_82, &&C_83, &&C_84, &&C_85, &&C_86, &&C_87,
		&&C_88, &&C_89, &&C_8A, &&C_8B, &&C_8C, &&C_8D, &&C_8E, &&C_8F,
		&&C_90, &&C_91, &&C_92, &&C_93, &&C_94, &&C_95, &&C_96, &&C_97,
		&&C_98, &&C_99, &&C_9A, &&C_9B, &&C_9C, &&C_9D, &&C_9E, &&C_9F,
		&&C_A0, &&C_A1, &&C_A2, &&C_A3, &&C_A4, &&C_A5, &&C_A6, &&C_A7,
		&&C_A8, &&C_A9, &&C_AA, &&C_AB, &&C_AC, &&C_AD, &&C_AE, &&C_AF,
		&&C_B0, &&C_B1, &&C_B2, &&C_B3, &&C_B4, &&C_B5, &&C_B6, &&C_B7,
		&&C_B8, &&C_B9, &&C_BA, &&C_BB, &&C_BC, &&C_BD, &&C_BE, &&C_BF,
		&&C_C0, &&C_C1, &&C_C2, &&C_C3, &&C_C4, &&C_C5, &&C_C6, &&C_C7,
		&&C_C8, &&C_C9, &&C_CA, &&C_CB, &&C_CC, &&C_CD, &&C_CE, &&C_CF,
		&&C_D0, &&C_D1, &&C_D2, &&C_D3, &&C_D4, &&C_D5, &&C_D6, &&C_D7,
		&&C_D8, &&C_D9, &&C_DA, &&C_DB, &&C_DC, &&C_DD, &&C_DE, &&C_DF,
		&&C_E0, &&C_E1, &&C_E2, &&C_E3, &&C_E4, &&C_E5, &&C_E6, &&C_E7,
		&&C_E8, &&C_E9, &&C_EA, &&C_EB, &&C_EC, &&C_ED, &&C_EE, &&C_EF,
		&&C_F0, &&C_F1, &&C_F2, &&C_F3, &&C_F4, &&C_F5, &&C_F6, &&C_F7,
		&&C_F8, &&C_F9, &&C_FA, &&C_FB, &&C_FC, &&C_FD, &&C_FE, &&C_FF,
	};
	static void *const tE[256] = {
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_40, &&E_41, &&E_42, &&E_43, &&E_44, &&E_45, &&E_46, &&E_47,
		&&E_48, &&E_49, &&E_4A, &&E_4B, &&E_4C, &&E_4D, &&E_4E, &&E_4F,
		&&E_50, &&E_51, &&E_52, &&E_53, &&E_54, &&E_55, &&E_56, &&E_57,
		&&E_58, &&E_59, &&E_5A, &&E_5B, &&E_5C, &&E_5D, &&E_5E, &&E_5F,
		&&E_60, &&E_61, &&E_62, &&E_63, &&E_64, &&E_65, &&E_66, &&E_67,
		&&E_68, &&E_69, &&E_6A, &&E_6B, &&E_6C, &&E_6D, &&E_6E, &&E_6F,
		&&E_70, &&E_71, &&E_72, &&E_73, &&E_74, &&E_75, &&E_76, &&E_nop,
		&&E_78, &&E_79, &&E_7A, &&E_7B, &&E_7C, &&E_7D, &&E_7E, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_A0, &&E_A1, &&E_A2, &&E_A3, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_A8, &&E_A9, &&E_AA, &&E_AB, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_B0, &&E_B1, &&E_B2, &&E_B3, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_B8, &&E_B9, &&E_BA, &&E_BB, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
		&&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop, &&E_nop,
	};
	static void *const tY[256] = {
		&&Y_00, &&Y_01, &&Y_02, &&Y_03, &&Y_04, &&Y_05, &&Y_06, &&Y_07,
		&&Y_08, &&Y_09, &&Y_0A, &&Y_0B, &&Y_0C, &&Y_0D, &&Y_0E, &&Y_0F,
		&&Y_10, &&Y_11, &&Y_12, &&Y_13, &&Y_14, &&Y_15, &&Y_16, &&Y_17,
		&&Y_18, &&Y_19, &&Y_1A, &&Y_1B, &&Y_1C, &&Y_1D, &&Y_1E, &&Y_1F,
		&&Y_20, &&Y_21, &&Y_22, &&Y_23, &&Y_24, &&Y_25, &&Y_26, &&Y_27,
		&&Y_28, &&Y_29, &&Y_2A, &&Y_2B, &&Y_2C, &&Y_2D, &&Y_2E, &&Y_2F,
		&&Y_30, &&Y_31, &&Y_32, &&Y_33, &&Y_34, &&Y_35, &&Y_36, &&Y_37,
		&&Y_38, &&Y_39, &&Y_3A, &&Y_3B, &&Y_3C, &&Y_3D, &&Y_3E, &&Y_3F,
		&&Y_40, &&Y_41, &&Y_42, &&Y_43, &&Y_44, &&Y_45, &&Y_46, &&Y_47,
		&&Y_48, &&Y_49, &&Y_4A, &&Y_4B, &&Y_4C, &&Y_4D, &&Y_4E, &&Y_4F,
		&&Y_50, &&Y_51, &&Y_52, &&Y_53, &&Y_54, &&Y_55, &&Y_56, &&Y_57,
		&&Y_58, &&Y_59, &&Y_5A, &&Y_5B, &&Y_5C, &&Y_5D, &&Y_5E, &&Y_5F,
		&&Y_60, &&Y_61, &&Y_62, &&Y_63, &&Y_64, &&Y_65, &&Y_66, &&Y_67,
		&&Y_68, &&Y_69, &&Y_6A, &&Y_6B, &&Y_6C, &&Y_6D, &&Y_6E, &&Y_6F,
		&&Y_70, &&Y_71, &&Y_72, &&Y_73, &&Y_74, &&Y_75, &&Y_76, &&Y_77,
		&&Y_78, &&Y_79, &&Y_7A, &&Y_7B, &&Y_7C, &&Y_7D, &&Y_7E, &&Y_7F,
		&&Y_80, &&Y_81, &&Y_82, &&Y_83, &&Y_84, &&Y_85, &&Y_86, &&Y_87,
		&&Y_88, &&Y_89, &&Y_8A, &&Y_8B, &&Y_8C, &&Y_8D, &&Y_8E, &&Y_8F,
		&&Y_90, &&Y_91, &&Y_92, &&Y_93, &&Y_94, &&Y_95, &&Y_96, &&Y_97,
		&&Y_98, &&Y_99, &&Y_9A, &&Y_9B, &&Y_9C, &&Y_9D, &&Y_9E, &&Y_9F,
		&&Y_A0, &&Y_A1, &&Y_A2, &&Y_A3, &&Y_A4, &&Y_A5, &&Y_A6, &&Y_A7,
		&&Y_A8, &&Y_A9, &&Y_AA, &&Y_AB, &&Y_AC, &&Y_AD, &&Y_AE, &&Y_AF,
		&&Y_B0, &&Y_B1, &&Y_B2, &&Y_B3, &&Y_B4, &&Y_B5, &&Y_B6, &&Y_B7,
		&&Y_B8, &&Y_B9, &&Y_BA, &&Y_BB, &&Y_BC, &&Y_BD, &&Y_BE, &&Y_BF,
		&&Y_C0, &&Y_C1, &&Y_C2, &&Y_C3, &&Y_C4, &&Y_C5, &&Y_C6, &&Y_C7,
		&&Y_C8, &&Y_C9, &&Y_CA, &&Y_CB, &&Y_CC, &&Y_CD, &&Y_CE, &&Y_CF,
		&&Y_D0, &&Y_D1, &&Y_D2, &&Y_D3, &&Y_D4, &&Y_D5, &&Y_D6, &&Y_D7,
		&&Y_D8, &&Y_D9, &&Y_DA, &&Y_DB, &&Y_DC, &&Y_DD, &&Y_DE, &&Y_DF,
		&&Y_E0, &&Y_E1, &&Y_E2, &&Y_E3, &&Y_E4, &&Y_E5, &&Y_E6, &&Y_E7,
		&&Y_E8, &&Y_E9, &&Y_EA, &&Y_EB, &&Y_EC, &&Y_ED, &&Y_EE, &&Y_EF,
		&&Y_F0, &&Y_F1, &&Y_F2, &&Y_F3, &&Y_F4, &&Y_F5, &&Y_F6, &&Y_F7,
		&&Y_F8, &&Y_F9, &&Y_FA, &&Y_FB, &&Y_FC, &&Y_FD, &&Y_FE, &&Y_FF,
	};
	cpu_t s = g;
	uint16_t bc = s.bc, de = s.de, hl = s.hl, ix = s.ix, iy = s.iy, sp = s.sp, pc = s.pc, wz = s.wz, xy = 0;
	uint16_t bc_ = s.bc_, de_ = s.de_, hl_ = s.hl_;
	uint8_t a = s.a, f = s.f, a_ = s.a_, f_ = s.f_, ir = s.ir, r7 = s.r7, rr = s.rr;
	uint8_t iff1 = s.iff1, iff2 = s.iff2, im = s.im, halted = s.halted, ei = s.ei;
	long cyc = s.cyc;
	int which = 0;
	uint16_t ea = 0;
	uint8_t op;
	uint8_t *const M = mem;
	(void)M;
	if (halted || (left <= 0))
		goto done;
	rr++;
	op = rd(M, pc++);
	goto *tM[op];

M_00: cyc+=4; NEXT;
M_01: bc=rd16(M,pc); pc+=2; cyc+=10; NEXT;
M_02: wr(M,bc,a); wz=(uint16_t)((a<<8)|((bc+1)&0xff)); cyc+=7; NEXT;
M_03: bc=(uint16_t)(bc+1); cyc+=6; NEXT;
M_04: {uint8_t v=(uint8_t)(bc>>8); f=finc8(f,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v+1)<<8));} cyc+=4; NEXT;
M_05: {uint8_t v=(uint8_t)(bc>>8); f=fdec8(f,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v-1)<<8));} cyc+=4; NEXT;
M_06: bc=(uint16_t)((bc&0x00ff)|((uint8_t)(rd(M,pc++))<<8)); cyc+=7; NEXT;
M_07: {uint8_t t=a>>7; a=(uint8_t)((a<<1)|t); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);} cyc+=4; NEXT;
M_08: {uint8_t t=a; a=a_; a_=t; t=f; f=f_; f_=t;} cyc+=4; NEXT;
M_09: {uint16_t v=bc; f=fadd16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl+v);} cyc+=11; NEXT;
M_0A: a=rd(M,bc); wz=(uint16_t)(bc+1); cyc+=7; NEXT;
M_0B: bc=(uint16_t)(bc-1); cyc+=6; NEXT;
M_0C: {uint8_t v=(uint8_t)bc; f=finc8(f,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v+1));} cyc+=4; NEXT;
M_0D: {uint8_t v=(uint8_t)bc; f=fdec8(f,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v-1));} cyc+=4; NEXT;
M_0E: bc=(uint16_t)((bc&0xff00)|(uint8_t)(rd(M,pc++))); cyc+=7; NEXT;
M_0F: {uint8_t t=a&1; a=(uint8_t)((a>>1)|(t<<7)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);} cyc+=4; NEXT;
M_10: {int8_t d=(int8_t)rd(M,pc++); bc=(uint16_t)(bc-0x100); if (bc>>8) {pc=(uint16_t)(pc+d); wz=pc; cyc+=13;} else cyc+=8;} NEXT;
M_11: de=rd16(M,pc); pc+=2; cyc+=10; NEXT;
M_12: wr(M,de,a); wz=(uint16_t)((a<<8)|((de+1)&0xff)); cyc+=7; NEXT;
M_13: de=(uint16_t)(de+1); cyc+=6; NEXT;
M_14: {uint8_t v=(uint8_t)(de>>8); f=finc8(f,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v+1)<<8));} cyc+=4; NEXT;
M_15: {uint8_t v=(uint8_t)(de>>8); f=fdec8(f,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v-1)<<8));} cyc+=4; NEXT;
M_16: de=(uint16_t)((de&0x00ff)|((uint8_t)(rd(M,pc++))<<8)); cyc+=7; NEXT;
M_17: {uint8_t t=a>>7; a=(uint8_t)((a<<1)|(f&FC)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);} cyc+=4; NEXT;
M_18: {int8_t d=(int8_t)rd(M,pc++); pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} NEXT;
M_19: {uint16_t v=de; f=fadd16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl+v);} cyc+=11; NEXT;
M_1A: a=rd(M,de); wz=(uint16_t)(de+1); cyc+=7; NEXT;
M_1B: de=(uint16_t)(de-1); cyc+=6; NEXT;
M_1C: {uint8_t v=(uint8_t)de; f=finc8(f,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v+1));} cyc+=4; NEXT;
M_1D: {uint8_t v=(uint8_t)de; f=fdec8(f,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v-1));} cyc+=4; NEXT;
M_1E: de=(uint16_t)((de&0xff00)|(uint8_t)(rd(M,pc++))); cyc+=7; NEXT;
M_1F: {uint8_t t=a&1; a=(uint8_t)((a>>1)|((f&FC)<<7)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);} cyc+=4; NEXT;
M_20: {int8_t d=(int8_t)rd(M,pc++); if (!(f&FZ)) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;} NEXT;
M_21: hl=rd16(M,pc); pc+=2; cyc+=10; NEXT;
M_22: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); wr16(M,nn,hl);} cyc+=16; NEXT;
M_23: hl=(uint16_t)(hl+1); cyc+=6; NEXT;
M_24: {uint8_t v=(uint8_t)(hl>>8); f=finc8(f,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v+1)<<8));} cyc+=4; NEXT;
M_25: {uint8_t v=(uint8_t)(hl>>8); f=fdec8(f,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v-1)<<8));} cyc+=4; NEXT;
M_26: hl=(uint16_t)((hl&0x00ff)|((uint8_t)(rd(M,pc++))<<8)); cyc+=7; NEXT;
M_27: {uint16_t t=daa(a,f); a=t>>8; f=(uint8_t)t;} cyc+=4; NEXT;
M_28: {int8_t d=(int8_t)rd(M,pc++); if ((f&FZ)) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;} NEXT;
M_29: {uint16_t v=hl; f=fadd16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl+v);} cyc+=11; NEXT;
M_2A: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); hl=rd16(M,nn);} cyc+=16; NEXT;
M_2B: hl=(uint16_t)(hl-1); cyc+=6; NEXT;
M_2C: {uint8_t v=(uint8_t)hl; f=finc8(f,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v+1));} cyc+=4; NEXT;
M_2D: {uint8_t v=(uint8_t)hl; f=fdec8(f,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v-1));} cyc+=4; NEXT;
M_2E: hl=(uint16_t)((hl&0xff00)|(uint8_t)(rd(M,pc++))); cyc+=7; NEXT;
M_2F: a=(uint8_t)~a; f=(uint8_t)((f&(FS|FZ|FP|FC))|FH|FN|(a&(FY|FX))); cyc+=4; NEXT;
M_30: {int8_t d=(int8_t)rd(M,pc++); if (!(f&FC)) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;} NEXT;
M_31: sp=rd16(M,pc); pc+=2; cyc+=10; NEXT;
M_32: {uint16_t nn=rd16(M,pc); pc+=2; wr(M,nn,a); wz=(uint16_t)((a<<8)|((nn+1)&0xff));} cyc+=13; NEXT;
M_33: sp=(uint16_t)(sp+1); cyc+=6; NEXT;
M_34: {uint16_t ea; ea=hl; uint8_t v=rd(M,ea); f=finc8(f,v); wr(M,ea,(uint8_t)(v+1));} cyc+=11; NEXT;
M_35: {uint16_t ea; ea=hl; uint8_t v=rd(M,ea); f=fdec8(f,v); wr(M,ea,(uint8_t)(v-1));} cyc+=11; NEXT;
M_36: {uint16_t ea; ea=hl; wr(M,ea,rd(M,pc++));} cyc+=10; NEXT;
M_37: f=(uint8_t)((f&(FS|FZ|FP))|FC|(a&(FY|FX))); cyc+=4; NEXT;
M_38: {int8_t d=(int8_t)rd(M,pc++); if ((f&FC)) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;} NEXT;
M_39: {uint16_t v=sp; f=fadd16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl+v);} cyc+=11; NEXT;
M_3A: {uint16_t nn=rd16(M,pc); pc+=2; a=rd(M,nn); wz=(uint16_t)(nn+1);} cyc+=13; NEXT;
M_3B: sp=(uint16_t)(sp-1); cyc+=6; NEXT;
M_3C: {uint8_t v=a; f=finc8(f,v); a=(uint8_t)(v+1);} cyc+=4; NEXT;
M_3D: {uint8_t v=a; f=fdec8(f,v); a=(uint8_t)(v-1);} cyc+=4; NEXT;
M_3E: a=(uint8_t)(rd(M,pc++)); cyc+=7; NEXT;
M_3F: f=(uint8_t)((f&(FS|FZ|FP))|((f&FC)?FH:FC)|(a&(FY|FX))); cyc+=4; NEXT;
M_40: cyc+=4; NEXT;
M_41: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)bc)<<8)); cyc+=4; NEXT;
M_42: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)(de>>8))<<8)); cyc+=4; NEXT;
M_43: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)de)<<8)); cyc+=4; NEXT;
M_44: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)(hl>>8))<<8)); cyc+=4; NEXT;
M_45: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)hl)<<8)); cyc+=4; NEXT;
M_46: {uint16_t ea; ea=hl; bc=(uint16_t)((bc&0x00ff)|((uint8_t)(rd(M,ea))<<8));} cyc+=7; NEXT;
M_47: bc=(uint16_t)((bc&0x00ff)|((uint8_t)(a)<<8)); cyc+=4; NEXT;
M_48: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)(bc>>8))); cyc+=4; NEXT;
M_49: cyc+=4; NEXT;
M_4A: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)(de>>8))); cyc+=4; NEXT;
M_4B: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)de)); cyc+=4; NEXT;
M_4C: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)(hl>>8))); cyc+=4; NEXT;
M_4D: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)hl)); cyc+=4; NEXT;
M_4E: {uint16_t ea; ea=hl; bc=(uint16_t)((bc&0xff00)|(uint8_t)(rd(M,ea)));} cyc+=7; NEXT;
M_4F: bc=(uint16_t)((bc&0xff00)|(uint8_t)(a)); cyc+=4; NEXT;
M_50: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)(bc>>8))<<8)); cyc+=4; NEXT;
M_51: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)bc)<<8)); cyc+=4; NEXT;
M_52: cyc+=4; NEXT;
M_53: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)de)<<8)); cyc+=4; NEXT;
M_54: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)(hl>>8))<<8)); cyc+=4; NEXT;
M_55: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)hl)<<8)); cyc+=4; NEXT;
M_56: {uint16_t ea; ea=hl; de=(uint16_t)((de&0x00ff)|((uint8_t)(rd(M,ea))<<8));} cyc+=7; NEXT;
M_57: de=(uint16_t)((de&0x00ff)|((uint8_t)(a)<<8)); cyc+=4; NEXT;
M_58: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)(bc>>8))); cyc+=4; NEXT;
M_59: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)bc)); cyc+=4; NEXT;
M_5A: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)(de>>8))); cyc+=4; NEXT;
M_5B: cyc+=4; NEXT;
M_5C: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)(hl>>8))); cyc+=4; NEXT;
M_5D: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)hl)); cyc+=4; NEXT;
M_5E: {uint16_t ea; ea=hl; de=(uint16_t)((de&0xff00)|(uint8_t)(rd(M,ea)));} cyc+=7; NEXT;
M_5F: de=(uint16_t)((de&0xff00)|(uint8_t)(a)); cyc+=4; NEXT;
M_60: hl=(uint16_t)((hl&0x00ff)|((uint8_t)((uint8_t)(bc>>8))<<8)); cyc+=4; NEXT;
M_61: hl=(uint16_t)((hl&0x00ff)|((uint8_t)((uint8_t)bc)<<8)); cyc+=4; NEXT;
M_62: hl=(uint16_t)((hl&0x00ff)|((uint8_t)((uint8_t)(de>>8))<<8)); cyc+=4; NEXT;
M_63: hl=(uint16_t)((hl&0x00ff)|((uint8_t)((uint8_t)de)<<8)); cyc+=4; NEXT;
M_64: cyc+=4; NEXT;
M_65: hl=(uint16_t)((hl&0x00ff)|((uint8_t)((uint8_t)hl)<<8)); cyc+=4; NEXT;
M_66: {uint16_t ea; ea=hl; hl=(uint16_t)((hl&0x00ff)|((uint8_t)(rd(M,ea))<<8));} cyc+=7; NEXT;
M_67: hl=(uint16_t)((hl&0x00ff)|((uint8_t)(a)<<8)); cyc+=4; NEXT;
M_68: hl=(uint16_t)((hl&0xff00)|(uint8_t)((uint8_t)(bc>>8))); cyc+=4; NEXT;
M_69: hl=(uint16_t)((hl&0xff00)|(uint8_t)((uint8_t)bc)); cyc+=4; NEXT;
M_6A: hl=(uint16_t)((hl&0xff00)|(uint8_t)((uint8_t)(de>>8))); cyc+=4; NEXT;
M_6B: hl=(uint16_t)((hl&0xff00)|(uint8_t)((uint8_t)de)); cyc+=4; NEXT;
M_6C: hl=(uint16_t)((hl&0xff00)|(uint8_t)((uint8_t)(hl>>8))); cyc+=4; NEXT;
M_6D: cyc+=4; NEXT;
M_6E: {uint16_t ea; ea=hl; hl=(uint16_t)((hl&0xff00)|(uint8_t)(rd(M,ea)));} cyc+=7; NEXT;
M_6F: hl=(uint16_t)((hl&0xff00)|(uint8_t)(a)); cyc+=4; NEXT;
M_70: {uint16_t ea; ea=hl; wr(M,ea,(uint8_t)(bc>>8));} cyc+=7; NEXT;
M_71: {uint16_t ea; ea=hl; wr(M,ea,(uint8_t)bc);} cyc+=7; NEXT;
M_72: {uint16_t ea; ea=hl; wr(M,ea,(uint8_t)(de>>8));} cyc+=7; NEXT;
M_73: {uint16_t ea; ea=hl; wr(M,ea,(uint8_t)de);} cyc+=7; NEXT;
M_74: {uint16_t ea; ea=hl; wr(M,ea,(uint8_t)(hl>>8));} cyc+=7; NEXT;
M_75: {uint16_t ea; ea=hl; wr(M,ea,(uint8_t)hl);} cyc+=7; NEXT;
M_76: halted=1; cyc+=4; ei>>=1; left--; goto done;
M_77: {uint16_t ea; ea=hl; wr(M,ea,a);} cyc+=7; NEXT;
M_78: a=(uint8_t)((uint8_t)(bc>>8)); cyc+=4; NEXT;
M_79: a=(uint8_t)((uint8_t)bc); cyc+=4; NEXT;
M_7A: a=(uint8_t)((uint8_t)(de>>8)); cyc+=4; NEXT;
M_7B: a=(uint8_t)((uint8_t)de); cyc+=4; NEXT;
M_7C: a=(uint8_t)((uint8_t)(hl>>8)); cyc+=4; NEXT;
M_7D: a=(uint8_t)((uint8_t)hl); cyc+=4; NEXT;
M_7E: {uint16_t ea; ea=hl; a=(uint8_t)(rd(M,ea));} cyc+=7; NEXT;
M_7F: cyc+=4; NEXT;
M_80: {uint8_t v=(uint8_t)(bc>>8); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
M_81: {uint8_t v=(uint8_t)bc; uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
M_82: {uint8_t v=(uint8_t)(de>>8); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
M_83: {uint8_t v=(uint8_t)de; uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
M_84: {uint8_t v=(uint8_t)(hl>>8); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
M_85: {uint8_t v=(uint8_t)hl; uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
M_86: {uint16_t ea; ea=hl; {uint8_t v=rd(M,ea); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;}} cyc+=7; NEXT;
M_87: {uint8_t v=a; uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
M_88: {uint8_t v=(uint8_t)(bc>>8); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
M_89: {uint8_t v=(uint8_t)bc; int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
M_8A: {uint8_t v=(uint8_t)(de>>8); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
M_8B: {uint8_t v=(uint8_t)de; int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
M_8C: {uint8_t v=(uint8_t)(hl>>8); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
M_8D: {uint8_t v=(uint8_t)hl; int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
M_8E: {uint16_t ea; ea=hl; {uint8_t v=rd(M,ea); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;}} cyc+=7; NEXT;
M_8F: {uint8_t v=a; int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
M_90: {uint8_t v=(uint8_t)(bc>>8); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
M_91: {uint8_t v=(uint8_t)bc; uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
M_92: {uint8_t v=(uint8_t)(de>>8); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
M_93: {uint8_t v=(uint8_t)de; uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
M_94: {uint8_t v=(uint8_t)(hl>>8); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
M_95: {uint8_t v=(uint8_t)hl; uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
M_96: {uint16_t ea; ea=hl; {uint8_t v=rd(M,ea); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;}} cyc+=7; NEXT;
M_97: {uint8_t v=a; uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
M_98: {uint8_t v=(uint8_t)(bc>>8); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
M_99: {uint8_t v=(uint8_t)bc; int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
M_9A: {uint8_t v=(uint8_t)(de>>8); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
M_9B: {uint8_t v=(uint8_t)de; int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
M_9C: {uint8_t v=(uint8_t)(hl>>8); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
M_9D: {uint8_t v=(uint8_t)hl; int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
M_9E: {uint16_t ea; ea=hl; {uint8_t v=rd(M,ea); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;}} cyc+=7; NEXT;
M_9F: {uint8_t v=a; int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
M_A0: {uint8_t v=(uint8_t)(bc>>8); a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
M_A1: {uint8_t v=(uint8_t)bc; a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
M_A2: {uint8_t v=(uint8_t)(de>>8); a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
M_A3: {uint8_t v=(uint8_t)de; a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
M_A4: {uint8_t v=(uint8_t)(hl>>8); a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
M_A5: {uint8_t v=(uint8_t)hl; a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
M_A6: {uint16_t ea; ea=hl; {uint8_t v=rd(M,ea); a&=v; f=szp_tab[a]|FH;}} cyc+=7; NEXT;
M_A7: {uint8_t v=a; a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
M_A8: {uint8_t v=(uint8_t)(bc>>8); a^=v; f=szp_tab[a];} cyc+=4; NEXT;
M_A9: {uint8_t v=(uint8_t)bc; a^=v; f=szp_tab[a];} cyc+=4; NEXT;
M_AA: {uint8_t v=(uint8_t)(de>>8); a^=v; f=szp_tab[a];} cyc+=4; NEXT;
M_AB: {uint8_t v=(uint8_t)de; a^=v; f=szp_tab[a];} cyc+=4; NEXT;
M_AC: {uint8_t v=(uint8_t)(hl>>8); a^=v; f=szp_tab[a];} cyc+=4; NEXT;
M_AD: {uint8_t v=(uint8_t)hl; a^=v; f=szp_tab[a];} cyc+=4; NEXT;
M_AE: {uint16_t ea; ea=hl; {uint8_t v=rd(M,ea); a^=v; f=szp_tab[a];}} cyc+=7; NEXT;
M_AF: {uint8_t v=a; a^=v; f=szp_tab[a];} cyc+=4; NEXT;
M_B0: {uint8_t v=(uint8_t)(bc>>8); a|=v; f=szp_tab[a];} cyc+=4; NEXT;
M_B1: {uint8_t v=(uint8_t)bc; a|=v; f=szp_tab[a];} cyc+=4; NEXT;
M_B2: {uint8_t v=(uint8_t)(de>>8); a|=v; f=szp_tab[a];} cyc+=4; NEXT;
M_B3: {uint8_t v=(uint8_t)de; a|=v; f=szp_tab[a];} cyc+=4; NEXT;
M_B4: {uint8_t v=(uint8_t)(hl>>8); a|=v; f=szp_tab[a];} cyc+=4; NEXT;
M_B5: {uint8_t v=(uint8_t)hl; a|=v; f=szp_tab[a];} cyc+=4; NEXT;
M_B6: {uint16_t ea; ea=hl; {uint8_t v=rd(M,ea); a|=v; f=szp_tab[a];}} cyc+=7; NEXT;
M_B7: {uint8_t v=a; a|=v; f=szp_tab[a];} cyc+=4; NEXT;
M_B8: {uint8_t v=(uint8_t)(bc>>8); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
M_B9: {uint8_t v=(uint8_t)bc; f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
M_BA: {uint8_t v=(uint8_t)(de>>8); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
M_BB: {uint8_t v=(uint8_t)de; f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
M_BC: {uint8_t v=(uint8_t)(hl>>8); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
M_BD: {uint8_t v=(uint8_t)hl; f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
M_BE: {uint16_t ea; ea=hl; {uint8_t v=rd(M,ea); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));}} cyc+=7; NEXT;
M_BF: {uint8_t v=a; f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
M_C0: if (!(f&FZ)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
M_C1: bc=rd16(M,sp); sp+=2; cyc+=10; NEXT;
M_C2: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FZ)) pc=nn;} cyc+=10; NEXT;
M_C3: pc=rd16(M,pc); wz=pc; cyc+=10; NEXT;
M_C4: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FZ)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
M_C5: PUSH16(bc); cyc+=11; NEXT;
M_C6: {uint8_t v=rd(M,pc++); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=7; NEXT;
M_C7: PUSH16(pc); pc=0; wz=pc; cyc+=11; NEXT;
M_C8: if ((f&FZ)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
M_C9: pc=rd16(M,sp); sp+=2; wz=pc; cyc+=10; NEXT;
M_CA: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FZ)) pc=nn;} cyc+=10; NEXT;
M_CB: rr++; op=rd(M,pc++); goto *tC[op];
M_CC: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FZ)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
M_CD: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; PUSH16(pc); pc=nn;} cyc+=17; NEXT;
M_CE: {uint8_t v=rd(M,pc++); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=7; NEXT;
M_CF: PUSH16(pc); pc=8; wz=pc; cyc+=11; NEXT;
M_D0: if (!(f&FC)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
M_D1: de=rd16(M,sp); sp+=2; cyc+=10; NEXT;
M_D2: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FC)) pc=nn;} cyc+=10; NEXT;
M_D3: {uint8_t t=rd(M,pc++); z80_io_write(t,a); wz=(uint16_t)((a<<8)|((t+1)&0xff));} cyc+=11; NEXT;
M_D4: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FC)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
M_D5: PUSH16(de); cyc+=11; NEXT;
M_D6: {uint8_t v=rd(M,pc++); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=7; NEXT;
M_D7: PUSH16(pc); pc=16; wz=pc; cyc+=11; NEXT;
M_D8: if ((f&FC)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
M_D9: {uint16_t t; t=bc; bc=bc_; bc_=t; t=de; de=de_; de_=t; t=hl; hl=hl_; hl_=t;} cyc+=4; NEXT;
M_DA: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FC)) pc=nn;} cyc+=10; NEXT;
M_DB: {uint8_t t=rd(M,pc++); wz=(uint16_t)(((a<<8)|t)+1); a=z80_io_read(t);} cyc+=11; NEXT;
M_DC: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FC)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
M_DD: cyc+=4; which=0; xy=ix; rr++; op=rd(M,pc++); goto *tX[op];
M_DE: {uint8_t v=rd(M,pc++); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=7; NEXT;
M_DF: PUSH16(pc); pc=24; wz=pc; cyc+=11; NEXT;
M_E0: if (!(f&FP)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
M_E1: hl=rd16(M,sp); sp+=2; cyc+=10; NEXT;
M_E2: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FP)) pc=nn;} cyc+=10; NEXT;
M_E3: {uint16_t nn=rd16(M,sp); wr16(M,sp,hl); hl=nn; wz=nn;} cyc+=19; NEXT;
M_E4: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FP)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
M_E5: PUSH16(hl); cyc+=11; NEXT;
M_E6: {uint8_t v=rd(M,pc++); a&=v; f=szp_tab[a]|FH;} cyc+=7; NEXT;
M_E7: PUSH16(pc); pc=32; wz=pc; cyc+=11; NEXT;
M_E8: if ((f&FP)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
M_E9: pc=hl; cyc+=4; NEXT;
M_EA: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FP)) pc=nn;} cyc+=10; NEXT;
M_EB: {uint16_t t=hl; hl=de; de=t;} cyc+=4; NEXT;
M_EC: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FP)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
M_ED: rr++; op=rd(M,pc++); goto *tE[op];
M_EE: {uint8_t v=rd(M,pc++); a^=v; f=szp_tab[a];} cyc+=7; NEXT;
M_EF: PUSH16(pc); pc=40; wz=pc; cyc+=11; NEXT;
M_F0: if (!(f&FS)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
M_F1: {uint16_t nn=rd16(M,sp); sp+=2; a=nn>>8; f=(uint8_t)nn;} cyc+=10; NEXT;
M_F2: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FS)) pc=nn;} cyc+=10; NEXT;
M_F3: iff1=iff2=0; cyc+=4; NEXT;
M_F4: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FS)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
M_F5: PUSH16((uint16_t)((a<<8)|f)); cyc+=11; NEXT;
M_F6: {uint8_t v=rd(M,pc++); a|=v; f=szp_tab[a];} cyc+=7; NEXT;
M_F7: PUSH16(pc); pc=48; wz=pc; cyc+=11; NEXT;
M_F8: if ((f&FS)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
M_F9: sp=hl; cyc+=6; NEXT;
M_FA: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FS)) pc=nn;} cyc+=10; NEXT;
M_FB: iff1=iff2=1; ei=2; cyc+=4; NEXT;
M_FC: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FS)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
M_FD: cyc+=4; which=1; xy=iy; rr++; op=rd(M,pc++); goto *tX[op];
M_FE: {uint8_t v=rd(M,pc++); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=7; NEXT;
M_FF: PUSH16(pc); pc=56; wz=pc; cyc+=11; NEXT;
X_00: cyc+=4; NEXT;
X_01: bc=rd16(M,pc); pc+=2; cyc+=10; NEXT;
X_02: wr(M,bc,a); wz=(uint16_t)((a<<8)|((bc+1)&0xff)); cyc+=7; NEXT;
X_03: bc=(uint16_t)(bc+1); cyc+=6; NEXT;
X_04: {uint8_t v=(uint8_t)(bc>>8); f=finc8(f,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v+1)<<8));} cyc+=4; NEXT;
X_05: {uint8_t v=(uint8_t)(bc>>8); f=fdec8(f,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v-1)<<8));} cyc+=4; NEXT;
X_06: bc=(uint16_t)((bc&0x00ff)|((uint8_t)(rd(M,pc++))<<8)); cyc+=7; NEXT;
X_07: {uint8_t t=a>>7; a=(uint8_t)((a<<1)|t); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);} cyc+=4; NEXT;
X_08: {uint8_t t=a; a=a_; a_=t; t=f; f=f_; f_=t;} cyc+=4; NEXT;
X_09: {uint16_t v=bc; f=fadd16(f,xy,v); wz=(uint16_t)(xy+1); xy=(uint16_t)(xy+v);} cyc+=11; XWB; NEXT;
X_0A: a=rd(M,bc); wz=(uint16_t)(bc+1); cyc+=7; NEXT;
X_0B: bc=(uint16_t)(bc-1); cyc+=6; NEXT;
X_0C: {uint8_t v=(uint8_t)bc; f=finc8(f,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v+1));} cyc+=4; NEXT;
X_0D: {uint8_t v=(uint8_t)bc; f=fdec8(f,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v-1));} cyc+=4; NEXT;
X_0E: bc=(uint16_t)((bc&0xff00)|(uint8_t)(rd(M,pc++))); cyc+=7; NEXT;
X_0F: {uint8_t t=a&1; a=(uint8_t)((a>>1)|(t<<7)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);} cyc+=4; NEXT;
X_10: {int8_t d=(int8_t)rd(M,pc++); bc=(uint16_t)(bc-0x100); if (bc>>8) {pc=(uint16_t)(pc+d); wz=pc; cyc+=13;} else cyc+=8;} NEXT;
X_11: de=rd16(M,pc); pc+=2; cyc+=10; NEXT;
X_12: wr(M,de,a); wz=(uint16_t)((a<<8)|((de+1)&0xff)); cyc+=7; NEXT;
X_13: de=(uint16_t)(de+1); cyc+=6; NEXT;
X_14: {uint8_t v=(uint8_t)(de>>8); f=finc8(f,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v+1)<<8));} cyc+=4; NEXT;
X_15: {uint8_t v=(uint8_t)(de>>8); f=fdec8(f,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v-1)<<8));} cyc+=4; NEXT;
X_16: de=(uint16_t)((de&0x00ff)|((uint8_t)(rd(M,pc++))<<8)); cyc+=7; NEXT;
X_17: {uint8_t t=a>>7; a=(uint8_t)((a<<1)|(f&FC)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);} cyc+=4; NEXT;
X_18: {int8_t d=(int8_t)rd(M,pc++); pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} NEXT;
X_19: {uint16_t v=de; f=fadd16(f,xy,v); wz=(uint16_t)(xy+1); xy=(uint16_t)(xy+v);} cyc+=11; XWB; NEXT;
X_1A: a=rd(M,de); wz=(uint16_t)(de+1); cyc+=7; NEXT;
X_1B: de=(uint16_t)(de-1); cyc+=6; NEXT;
X_1C: {uint8_t v=(uint8_t)de; f=finc8(f,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v+1));} cyc+=4; NEXT;
X_1D: {uint8_t v=(uint8_t)de; f=fdec8(f,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v-1));} cyc+=4; NEXT;
X_1E: de=(uint16_t)((de&0xff00)|(uint8_t)(rd(M,pc++))); cyc+=7; NEXT;
X_1F: {uint8_t t=a&1; a=(uint8_t)((a>>1)|((f&FC)<<7)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);} cyc+=4; NEXT;
X_20: {int8_t d=(int8_t)rd(M,pc++); if (!(f&FZ)) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;} NEXT;
X_21: xy=rd16(M,pc); pc+=2; cyc+=10; XWB; NEXT;
X_22: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); wr16(M,nn,xy);} cyc+=16; XWB; NEXT;
X_23: xy=(uint16_t)(xy+1); cyc+=6; XWB; NEXT;
X_24: {uint8_t v=(uint8_t)(xy>>8); f=finc8(f,v); xy=(uint16_t)((xy&0x00ff)|((uint8_t)(v+1)<<8));} cyc+=4; XWB; NEXT;
X_25: {uint8_t v=(uint8_t)(xy>>8); f=fdec8(f,v); xy=(uint16_t)((xy&0x00ff)|((uint8_t)(v-1)<<8));} cyc+=4; XWB; NEXT;
X_26: xy=(uint16_t)((xy&0x00ff)|((uint8_t)(rd(M,pc++))<<8)); cyc+=7; XWB; NEXT;
X_27: {uint16_t t=daa(a,f); a=t>>8; f=(uint8_t)t;} cyc+=4; NEXT;
X_28: {int8_t d=(int8_t)rd(M,pc++); if ((f&FZ)) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;} NEXT;
X_29: {uint16_t v=xy; f=fadd16(f,xy,v); wz=(uint16_t)(xy+1); xy=(uint16_t)(xy+v);} cyc+=11; XWB; NEXT;
X_2A: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); xy=rd16(M,nn);} cyc+=16; XWB; NEXT;
X_2B: xy=(uint16_t)(xy-1); cyc+=6; XWB; NEXT;
X_2C: {uint8_t v=(uint8_t)xy; f=finc8(f,v); xy=(uint16_t)((xy&0xff00)|(uint8_t)(v+1));} cyc+=4; XWB; NEXT;
X_2D: {uint8_t v=(uint8_t)xy; f=fdec8(f,v); xy=(uint16_t)((xy&0xff00)|(uint8_t)(v-1));} cyc+=4; XWB; NEXT;
X_2E: xy=(uint16_t)((xy&0xff00)|(uint8_t)(rd(M,pc++))); cyc+=7; XWB; NEXT;
X_2F: a=(uint8_t)~a; f=(uint8_t)((f&(FS|FZ|FP|FC))|FH|FN|(a&(FY|FX))); cyc+=4; NEXT;
X_30: {int8_t d=(int8_t)rd(M,pc++); if (!(f&FC)) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;} NEXT;
X_31: sp=rd16(M,pc); pc+=2; cyc+=10; NEXT;
X_32: {uint16_t nn=rd16(M,pc); pc+=2; wr(M,nn,a); wz=(uint16_t)((a<<8)|((nn+1)&0xff));} cyc+=13; NEXT;
X_33: sp=(uint16_t)(sp+1); cyc+=6; NEXT;
X_34: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; uint8_t v=rd(M,ea); f=finc8(f,v); wr(M,ea,(uint8_t)(v+1));} cyc+=11; XWB; NEXT;
X_35: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; uint8_t v=rd(M,ea); f=fdec8(f,v); wr(M,ea,(uint8_t)(v-1));} cyc+=11; XWB; NEXT;
X_36: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; wr(M,ea,rd(M,pc++));} cyc+=7; XWB; NEXT;
X_37: f=(uint8_t)((f&(FS|FZ|FP))|FC|(a&(FY|FX))); cyc+=4; NEXT;
X_38: {int8_t d=(int8_t)rd(M,pc++); if ((f&FC)) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;} NEXT;
X_39: {uint16_t v=sp; f=fadd16(f,xy,v); wz=(uint16_t)(xy+1); xy=(uint16_t)(xy+v);} cyc+=11; XWB; NEXT;
X_3A: {uint16_t nn=rd16(M,pc); pc+=2; a=rd(M,nn); wz=(uint16_t)(nn+1);} cyc+=13; NEXT;
X_3B: sp=(uint16_t)(sp-1); cyc+=6; NEXT;
X_3C: {uint8_t v=a; f=finc8(f,v); a=(uint8_t)(v+1);} cyc+=4; NEXT;
X_3D: {uint8_t v=a; f=fdec8(f,v); a=(uint8_t)(v-1);} cyc+=4; NEXT;
X_3E: a=(uint8_t)(rd(M,pc++)); cyc+=7; NEXT;
X_3F: f=(uint8_t)((f&(FS|FZ|FP))|((f&FC)?FH:FC)|(a&(FY|FX))); cyc+=4; NEXT;
X_40: cyc+=4; NEXT;
X_41: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)bc)<<8)); cyc+=4; NEXT;
X_42: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)(de>>8))<<8)); cyc+=4; NEXT;
X_43: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)de)<<8)); cyc+=4; NEXT;
X_44: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)(xy>>8))<<8)); cyc+=4; XWB; NEXT;
X_45: bc=(uint16_t)((bc&0x00ff)|((uint8_t)((uint8_t)xy)<<8)); cyc+=4; XWB; NEXT;
X_46: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; bc=(uint16_t)((bc&0x00ff)|((uint8_t)(rd(M,ea))<<8));} cyc+=7; XWB; NEXT;
X_47: bc=(uint16_t)((bc&0x00ff)|((uint8_t)(a)<<8)); cyc+=4; NEXT;
X_48: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)(bc>>8))); cyc+=4; NEXT;
X_49: cyc+=4; NEXT;
X_4A: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)(de>>8))); cyc+=4; NEXT;
X_4B: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)de)); cyc+=4; NEXT;
X_4C: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)(xy>>8))); cyc+=4; XWB; NEXT;
X_4D: bc=(uint16_t)((bc&0xff00)|(uint8_t)((uint8_t)xy)); cyc+=4; XWB; NEXT;
X_4E: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; bc=(uint16_t)((bc&0xff00)|(uint8_t)(rd(M,ea)));} cyc+=7; XWB; NEXT;
X_4F: bc=(uint16_t)((bc&0xff00)|(uint8_t)(a)); cyc+=4; NEXT;
X_50: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)(bc>>8))<<8)); cyc+=4; NEXT;
X_51: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)bc)<<8)); cyc+=4; NEXT;
X_52: cyc+=4; NEXT;
X_53: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)de)<<8)); cyc+=4; NEXT;
X_54: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)(xy>>8))<<8)); cyc+=4; XWB; NEXT;
X_55: de=(uint16_t)((de&0x00ff)|((uint8_t)((uint8_t)xy)<<8)); cyc+=4; XWB; NEXT;
X_56: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; de=(uint16_t)((de&0x00ff)|((uint8_t)(rd(M,ea))<<8));} cyc+=7; XWB; NEXT;
X_57: de=(uint16_t)((de&0x00ff)|((uint8_t)(a)<<8)); cyc+=4; NEXT;
X_58: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)(bc>>8))); cyc+=4; NEXT;
X_59: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)bc)); cyc+=4; NEXT;
X_5A: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)(de>>8))); cyc+=4; NEXT;
X_5B: cyc+=4; NEXT;
X_5C: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)(xy>>8))); cyc+=4; XWB; NEXT;
X_5D: de=(uint16_t)((de&0xff00)|(uint8_t)((uint8_t)xy)); cyc+=4; XWB; NEXT;
X_5E: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; de=(uint16_t)((de&0xff00)|(uint8_t)(rd(M,ea)));} cyc+=7; XWB; NEXT;
X_5F: de=(uint16_t)((de&0xff00)|(uint8_t)(a)); cyc+=4; NEXT;
X_60: xy=(uint16_t)((xy&0x00ff)|((uint8_t)((uint8_t)(bc>>8))<<8)); cyc+=4; XWB; NEXT;
X_61: xy=(uint16_t)((xy&0x00ff)|((uint8_t)((uint8_t)bc)<<8)); cyc+=4; XWB; NEXT;
X_62: xy=(uint16_t)((xy&0x00ff)|((uint8_t)((uint8_t)(de>>8))<<8)); cyc+=4; XWB; NEXT;
X_63: xy=(uint16_t)((xy&0x00ff)|((uint8_t)((uint8_t)de)<<8)); cyc+=4; XWB; NEXT;
X_64: xy=(uint16_t)((xy&0x00ff)|((uint8_t)((uint8_t)(xy>>8))<<8)); cyc+=4; XWB; NEXT;
X_65: xy=(uint16_t)((xy&0x00ff)|((uint8_t)((uint8_t)xy)<<8)); cyc+=4; XWB; NEXT;
X_66: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; hl=(uint16_t)((hl&0x00ff)|((uint8_t)(rd(M,ea))<<8));} cyc+=7; XWB; NEXT;
X_67: xy=(uint16_t)((xy&0x00ff)|((uint8_t)(a)<<8)); cyc+=4; XWB; NEXT;
X_68: xy=(uint16_t)((xy&0xff00)|(uint8_t)((uint8_t)(bc>>8))); cyc+=4; XWB; NEXT;
X_69: xy=(uint16_t)((xy&0xff00)|(uint8_t)((uint8_t)bc)); cyc+=4; XWB; NEXT;
X_6A: xy=(uint16_t)((xy&0xff00)|(uint8_t)((uint8_t)(de>>8))); cyc+=4; XWB; NEXT;
X_6B: xy=(uint16_t)((xy&0xff00)|(uint8_t)((uint8_t)de)); cyc+=4; XWB; NEXT;
X_6C: xy=(uint16_t)((xy&0xff00)|(uint8_t)((uint8_t)(xy>>8))); cyc+=4; XWB; NEXT;
X_6D: xy=(uint16_t)((xy&0xff00)|(uint8_t)((uint8_t)xy)); cyc+=4; XWB; NEXT;
X_6E: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; hl=(uint16_t)((hl&0xff00)|(uint8_t)(rd(M,ea)));} cyc+=7; XWB; NEXT;
X_6F: xy=(uint16_t)((xy&0xff00)|(uint8_t)(a)); cyc+=4; XWB; NEXT;
X_70: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; wr(M,ea,(uint8_t)(bc>>8));} cyc+=7; XWB; NEXT;
X_71: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; wr(M,ea,(uint8_t)bc);} cyc+=7; XWB; NEXT;
X_72: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; wr(M,ea,(uint8_t)(de>>8));} cyc+=7; XWB; NEXT;
X_73: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; wr(M,ea,(uint8_t)de);} cyc+=7; XWB; NEXT;
X_74: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; wr(M,ea,(uint8_t)(hl>>8));} cyc+=7; XWB; NEXT;
X_75: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; wr(M,ea,(uint8_t)hl);} cyc+=7; XWB; NEXT;
X_76: halted=1; cyc+=4; ei>>=1; left--; goto done;
X_77: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; wr(M,ea,a);} cyc+=7; XWB; NEXT;
X_78: a=(uint8_t)((uint8_t)(bc>>8)); cyc+=4; NEXT;
X_79: a=(uint8_t)((uint8_t)bc); cyc+=4; NEXT;
X_7A: a=(uint8_t)((uint8_t)(de>>8)); cyc+=4; NEXT;
X_7B: a=(uint8_t)((uint8_t)de); cyc+=4; NEXT;
X_7C: a=(uint8_t)((uint8_t)(xy>>8)); cyc+=4; XWB; NEXT;
X_7D: a=(uint8_t)((uint8_t)xy); cyc+=4; XWB; NEXT;
X_7E: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; a=(uint8_t)(rd(M,ea));} cyc+=7; XWB; NEXT;
X_7F: cyc+=4; NEXT;
X_80: {uint8_t v=(uint8_t)(bc>>8); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
X_81: {uint8_t v=(uint8_t)bc; uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
X_82: {uint8_t v=(uint8_t)(de>>8); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
X_83: {uint8_t v=(uint8_t)de; uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
X_84: {uint8_t v=(uint8_t)(xy>>8); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; XWB; NEXT;
X_85: {uint8_t v=(uint8_t)xy; uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; XWB; NEXT;
X_86: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; {uint8_t v=rd(M,ea); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;}} cyc+=7; XWB; NEXT;
X_87: {uint8_t v=a; uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=4; NEXT;
X_88: {uint8_t v=(uint8_t)(bc>>8); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
X_89: {uint8_t v=(uint8_t)bc; int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
X_8A: {uint8_t v=(uint8_t)(de>>8); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
X_8B: {uint8_t v=(uint8_t)de; int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
X_8C: {uint8_t v=(uint8_t)(xy>>8); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; XWB; NEXT;
X_8D: {uint8_t v=(uint8_t)xy; int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; XWB; NEXT;
X_8E: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; {uint8_t v=rd(M,ea); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;}} cyc+=7; XWB; NEXT;
X_8F: {uint8_t v=a; int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=4; NEXT;
X_90: {uint8_t v=(uint8_t)(bc>>8); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
X_91: {uint8_t v=(uint8_t)bc; uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
X_92: {uint8_t v=(uint8_t)(de>>8); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
X_93: {uint8_t v=(uint8_t)de; uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
X_94: {uint8_t v=(uint8_t)(xy>>8); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; XWB; NEXT;
X_95: {uint8_t v=(uint8_t)xy; uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; XWB; NEXT;
X_96: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; {uint8_t v=rd(M,ea); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;}} cyc+=7; XWB; NEXT;
X_97: {uint8_t v=a; uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=4; NEXT;
X_98: {uint8_t v=(uint8_t)(bc>>8); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
X_99: {uint8_t v=(uint8_t)bc; int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
X_9A: {uint8_t v=(uint8_t)(de>>8); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
X_9B: {uint8_t v=(uint8_t)de; int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
X_9C: {uint8_t v=(uint8_t)(xy>>8); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; XWB; NEXT;
X_9D: {uint8_t v=(uint8_t)xy; int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; XWB; NEXT;
X_9E: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; {uint8_t v=rd(M,ea); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;}} cyc+=7; XWB; NEXT;
X_9F: {uint8_t v=a; int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=4; NEXT;
X_A0: {uint8_t v=(uint8_t)(bc>>8); a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
X_A1: {uint8_t v=(uint8_t)bc; a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
X_A2: {uint8_t v=(uint8_t)(de>>8); a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
X_A3: {uint8_t v=(uint8_t)de; a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
X_A4: {uint8_t v=(uint8_t)(xy>>8); a&=v; f=szp_tab[a]|FH;} cyc+=4; XWB; NEXT;
X_A5: {uint8_t v=(uint8_t)xy; a&=v; f=szp_tab[a]|FH;} cyc+=4; XWB; NEXT;
X_A6: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; {uint8_t v=rd(M,ea); a&=v; f=szp_tab[a]|FH;}} cyc+=7; XWB; NEXT;
X_A7: {uint8_t v=a; a&=v; f=szp_tab[a]|FH;} cyc+=4; NEXT;
X_A8: {uint8_t v=(uint8_t)(bc>>8); a^=v; f=szp_tab[a];} cyc+=4; NEXT;
X_A9: {uint8_t v=(uint8_t)bc; a^=v; f=szp_tab[a];} cyc+=4; NEXT;
X_AA: {uint8_t v=(uint8_t)(de>>8); a^=v; f=szp_tab[a];} cyc+=4; NEXT;
X_AB: {uint8_t v=(uint8_t)de; a^=v; f=szp_tab[a];} cyc+=4; NEXT;
X_AC: {uint8_t v=(uint8_t)(xy>>8); a^=v; f=szp_tab[a];} cyc+=4; XWB; NEXT;
X_AD: {uint8_t v=(uint8_t)xy; a^=v; f=szp_tab[a];} cyc+=4; XWB; NEXT;
X_AE: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; {uint8_t v=rd(M,ea); a^=v; f=szp_tab[a];}} cyc+=7; XWB; NEXT;
X_AF: {uint8_t v=a; a^=v; f=szp_tab[a];} cyc+=4; NEXT;
X_B0: {uint8_t v=(uint8_t)(bc>>8); a|=v; f=szp_tab[a];} cyc+=4; NEXT;
X_B1: {uint8_t v=(uint8_t)bc; a|=v; f=szp_tab[a];} cyc+=4; NEXT;
X_B2: {uint8_t v=(uint8_t)(de>>8); a|=v; f=szp_tab[a];} cyc+=4; NEXT;
X_B3: {uint8_t v=(uint8_t)de; a|=v; f=szp_tab[a];} cyc+=4; NEXT;
X_B4: {uint8_t v=(uint8_t)(xy>>8); a|=v; f=szp_tab[a];} cyc+=4; XWB; NEXT;
X_B5: {uint8_t v=(uint8_t)xy; a|=v; f=szp_tab[a];} cyc+=4; XWB; NEXT;
X_B6: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; {uint8_t v=rd(M,ea); a|=v; f=szp_tab[a];}} cyc+=7; XWB; NEXT;
X_B7: {uint8_t v=a; a|=v; f=szp_tab[a];} cyc+=4; NEXT;
X_B8: {uint8_t v=(uint8_t)(bc>>8); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
X_B9: {uint8_t v=(uint8_t)bc; f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
X_BA: {uint8_t v=(uint8_t)(de>>8); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
X_BB: {uint8_t v=(uint8_t)de; f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
X_BC: {uint8_t v=(uint8_t)(xy>>8); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; XWB; NEXT;
X_BD: {uint8_t v=(uint8_t)xy; f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; XWB; NEXT;
X_BE: {uint16_t ea; ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8; {uint8_t v=rd(M,ea); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));}} cyc+=7; XWB; NEXT;
X_BF: {uint8_t v=a; f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=4; NEXT;
X_C0: if (!(f&FZ)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
X_C1: bc=rd16(M,sp); sp+=2; cyc+=10; NEXT;
X_C2: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FZ)) pc=nn;} cyc+=10; NEXT;
X_C3: pc=rd16(M,pc); wz=pc; cyc+=10; NEXT;
X_C4: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FZ)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
X_C5: PUSH16(bc); cyc+=11; NEXT;
X_C6: {uint8_t v=rd(M,pc++); uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;} cyc+=7; NEXT;
X_C7: PUSH16(pc); pc=0; wz=pc; cyc+=11; NEXT;
X_C8: if ((f&FZ)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
X_C9: pc=rd16(M,sp); sp+=2; wz=pc; cyc+=10; NEXT;
X_CA: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FZ)) pc=nn;} cyc+=10; NEXT;
X_CB: ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); op=rd(M,pc++); goto *tY[op];
X_CC: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FZ)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
X_CD: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; PUSH16(pc); pc=nn;} cyc+=17; NEXT;
X_CE: {uint8_t v=rd(M,pc++); int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;} cyc+=7; NEXT;
X_CF: PUSH16(pc); pc=8; wz=pc; cyc+=11; NEXT;
X_D0: if (!(f&FC)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
X_D1: de=rd16(M,sp); sp+=2; cyc+=10; NEXT;
X_D2: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FC)) pc=nn;} cyc+=10; NEXT;
X_D3: {uint8_t t=rd(M,pc++); z80_io_write(t,a); wz=(uint16_t)((a<<8)|((t+1)&0xff));} cyc+=11; NEXT;
X_D4: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FC)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
X_D5: PUSH16(de); cyc+=11; NEXT;
X_D6: {uint8_t v=rd(M,pc++); uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;} cyc+=7; NEXT;
X_D7: PUSH16(pc); pc=16; wz=pc; cyc+=11; NEXT;
X_D8: if ((f&FC)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
X_D9: {uint16_t t; t=bc; bc=bc_; bc_=t; t=de; de=de_; de_=t; t=hl; hl=hl_; hl_=t;} cyc+=4; NEXT;
X_DA: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FC)) pc=nn;} cyc+=10; NEXT;
X_DB: {uint8_t t=rd(M,pc++); wz=(uint16_t)(((a<<8)|t)+1); a=z80_io_read(t);} cyc+=11; NEXT;
X_DC: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FC)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
X_DD: cyc+=4; which=0; xy=ix; rr++; op=rd(M,pc++); goto *tX[op];
X_DE: {uint8_t v=rd(M,pc++); int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;} cyc+=7; NEXT;
X_DF: PUSH16(pc); pc=24; wz=pc; cyc+=11; NEXT;
X_E0: if (!(f&FP)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
X_E1: xy=rd16(M,sp); sp+=2; cyc+=10; XWB; NEXT;
X_E2: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FP)) pc=nn;} cyc+=10; NEXT;
X_E3: {uint16_t nn=rd16(M,sp); wr16(M,sp,xy); xy=nn; wz=nn;} cyc+=19; XWB; NEXT;
X_E4: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FP)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
X_E5: PUSH16(xy); cyc+=11; XWB; NEXT;
X_E6: {uint8_t v=rd(M,pc++); a&=v; f=szp_tab[a]|FH;} cyc+=7; NEXT;
X_E7: PUSH16(pc); pc=32; wz=pc; cyc+=11; NEXT;
X_E8: if ((f&FP)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
X_E9: pc=xy; cyc+=4; XWB; NEXT;
X_EA: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FP)) pc=nn;} cyc+=10; NEXT;
X_EB: {uint16_t t=hl; hl=de; de=t;} cyc+=4; NEXT;
X_EC: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FP)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
X_ED: rr++; op=rd(M,pc++); goto *tE[op];
X_EE: {uint8_t v=rd(M,pc++); a^=v; f=szp_tab[a];} cyc+=7; NEXT;
X_EF: PUSH16(pc); pc=40; wz=pc; cyc+=11; NEXT;
X_F0: if (!(f&FS)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
X_F1: {uint16_t nn=rd16(M,sp); sp+=2; a=nn>>8; f=(uint8_t)nn;} cyc+=10; NEXT;
X_F2: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FS)) pc=nn;} cyc+=10; NEXT;
X_F3: iff1=iff2=0; cyc+=4; NEXT;
X_F4: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (!(f&FS)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
X_F5: PUSH16((uint16_t)((a<<8)|f)); cyc+=11; NEXT;
X_F6: {uint8_t v=rd(M,pc++); a|=v; f=szp_tab[a];} cyc+=7; NEXT;
X_F7: PUSH16(pc); pc=48; wz=pc; cyc+=11; NEXT;
X_F8: if ((f&FS)) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5; NEXT;
X_F9: sp=xy; cyc+=6; XWB; NEXT;
X_FA: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FS)) pc=nn;} cyc+=10; NEXT;
X_FB: iff1=iff2=1; ei=2; cyc+=4; NEXT;
X_FC: {uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if ((f&FS)) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;} NEXT;
X_FD: cyc+=4; which=1; xy=iy; rr++; op=rd(M,pc++); goto *tX[op];
X_FE: {uint8_t v=rd(M,pc++); f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));} cyc+=7; NEXT;
X_FF: PUSH16(pc); pc=56; wz=pc; cyc+=11; NEXT;
C_00: {uint8_t v=(uint8_t)(bc>>8); {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_01: {uint8_t v=(uint8_t)bc; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_02: {uint8_t v=(uint8_t)(de>>8); {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_03: {uint8_t v=(uint8_t)de; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_04: {uint8_t v=(uint8_t)(hl>>8); {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_05: {uint8_t v=(uint8_t)hl; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_06: {uint8_t v=rd(M,hl); {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,hl,v); } cyc+=15; NEXT;
C_07: {uint8_t v=a; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} a=(uint8_t)(v); } cyc+=8; NEXT;
C_08: {uint8_t v=(uint8_t)(bc>>8); {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_09: {uint8_t v=(uint8_t)bc; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_0A: {uint8_t v=(uint8_t)(de>>8); {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_0B: {uint8_t v=(uint8_t)de; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_0C: {uint8_t v=(uint8_t)(hl>>8); {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_0D: {uint8_t v=(uint8_t)hl; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_0E: {uint8_t v=rd(M,hl); {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,hl,v); } cyc+=15; NEXT;
C_0F: {uint8_t v=a; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} a=(uint8_t)(v); } cyc+=8; NEXT;
C_10: {uint8_t v=(uint8_t)(bc>>8); {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_11: {uint8_t v=(uint8_t)bc; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_12: {uint8_t v=(uint8_t)(de>>8); {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_13: {uint8_t v=(uint8_t)de; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_14: {uint8_t v=(uint8_t)(hl>>8); {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_15: {uint8_t v=(uint8_t)hl; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_16: {uint8_t v=rd(M,hl); {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,hl,v); } cyc+=15; NEXT;
C_17: {uint8_t v=a; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} a=(uint8_t)(v); } cyc+=8; NEXT;
C_18: {uint8_t v=(uint8_t)(bc>>8); {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_19: {uint8_t v=(uint8_t)bc; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_1A: {uint8_t v=(uint8_t)(de>>8); {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_1B: {uint8_t v=(uint8_t)de; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_1C: {uint8_t v=(uint8_t)(hl>>8); {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_1D: {uint8_t v=(uint8_t)hl; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_1E: {uint8_t v=rd(M,hl); {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,hl,v); } cyc+=15; NEXT;
C_1F: {uint8_t v=a; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} a=(uint8_t)(v); } cyc+=8; NEXT;
C_20: {uint8_t v=(uint8_t)(bc>>8); {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_21: {uint8_t v=(uint8_t)bc; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_22: {uint8_t v=(uint8_t)(de>>8); {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_23: {uint8_t v=(uint8_t)de; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_24: {uint8_t v=(uint8_t)(hl>>8); {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_25: {uint8_t v=(uint8_t)hl; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_26: {uint8_t v=rd(M,hl); {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,hl,v); } cyc+=15; NEXT;
C_27: {uint8_t v=a; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} a=(uint8_t)(v); } cyc+=8; NEXT;
C_28: {uint8_t v=(uint8_t)(bc>>8); {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_29: {uint8_t v=(uint8_t)bc; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_2A: {uint8_t v=(uint8_t)(de>>8); {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_2B: {uint8_t v=(uint8_t)de; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_2C: {uint8_t v=(uint8_t)(hl>>8); {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_2D: {uint8_t v=(uint8_t)hl; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_2E: {uint8_t v=rd(M,hl); {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,hl,v); } cyc+=15; NEXT;
C_2F: {uint8_t v=a; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} a=(uint8_t)(v); } cyc+=8; NEXT;
C_30: {uint8_t v=(uint8_t)(bc>>8); {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_31: {uint8_t v=(uint8_t)bc; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_32: {uint8_t v=(uint8_t)(de>>8); {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_33: {uint8_t v=(uint8_t)de; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_34: {uint8_t v=(uint8_t)(hl>>8); {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_35: {uint8_t v=(uint8_t)hl; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_36: {uint8_t v=rd(M,hl); {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,hl,v); } cyc+=15; NEXT;
C_37: {uint8_t v=a; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} a=(uint8_t)(v); } cyc+=8; NEXT;
C_38: {uint8_t v=(uint8_t)(bc>>8); {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_39: {uint8_t v=(uint8_t)bc; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_3A: {uint8_t v=(uint8_t)(de>>8); {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_3B: {uint8_t v=(uint8_t)de; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_3C: {uint8_t v=(uint8_t)(hl>>8); {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_3D: {uint8_t v=(uint8_t)hl; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_3E: {uint8_t v=rd(M,hl); {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,hl,v); } cyc+=15; NEXT;
C_3F: {uint8_t v=a; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} a=(uint8_t)(v); } cyc+=8; NEXT;
C_40: {uint8_t v=(uint8_t)(bc>>8); f=fbit(f,0,v,v); } cyc+=8; NEXT;
C_41: {uint8_t v=(uint8_t)bc; f=fbit(f,0,v,v); } cyc+=8; NEXT;
C_42: {uint8_t v=(uint8_t)(de>>8); f=fbit(f,0,v,v); } cyc+=8; NEXT;
C_43: {uint8_t v=(uint8_t)de; f=fbit(f,0,v,v); } cyc+=8; NEXT;
C_44: {uint8_t v=(uint8_t)(hl>>8); f=fbit(f,0,v,v); } cyc+=8; NEXT;
C_45: {uint8_t v=(uint8_t)hl; f=fbit(f,0,v,v); } cyc+=8; NEXT;
C_46: {uint8_t v=rd(M,hl); f=fbit(f,0,v,(uint8_t)(wz>>8)); } cyc+=12; NEXT;
C_47: {uint8_t v=a; f=fbit(f,0,v,v); } cyc+=8; NEXT;
C_48: {uint8_t v=(uint8_t)(bc>>8); f=fbit(f,1,v,v); } cyc+=8; NEXT;
C_49: {uint8_t v=(uint8_t)bc; f=fbit(f,1,v,v); } cyc+=8; NEXT;
C_4A: {uint8_t v=(uint8_t)(de>>8); f=fbit(f,1,v,v); } cyc+=8; NEXT;
C_4B: {uint8_t v=(uint8_t)de; f=fbit(f,1,v,v); } cyc+=8; NEXT;
C_4C: {uint8_t v=(uint8_t)(hl>>8); f=fbit(f,1,v,v); } cyc+=8; NEXT;
C_4D: {uint8_t v=(uint8_t)hl; f=fbit(f,1,v,v); } cyc+=8; NEXT;
C_4E: {uint8_t v=rd(M,hl); f=fbit(f,1,v,(uint8_t)(wz>>8)); } cyc+=12; NEXT;
C_4F: {uint8_t v=a; f=fbit(f,1,v,v); } cyc+=8; NEXT;
C_50: {uint8_t v=(uint8_t)(bc>>8); f=fbit(f,2,v,v); } cyc+=8; NEXT;
C_51: {uint8_t v=(uint8_t)bc; f=fbit(f,2,v,v); } cyc+=8; NEXT;
C_52: {uint8_t v=(uint8_t)(de>>8); f=fbit(f,2,v,v); } cyc+=8; NEXT;
C_53: {uint8_t v=(uint8_t)de; f=fbit(f,2,v,v); } cyc+=8; NEXT;
C_54: {uint8_t v=(uint8_t)(hl>>8); f=fbit(f,2,v,v); } cyc+=8; NEXT;
C_55: {uint8_t v=(uint8_t)hl; f=fbit(f,2,v,v); } cyc+=8; NEXT;
C_56: {uint8_t v=rd(M,hl); f=fbit(f,2,v,(uint8_t)(wz>>8)); } cyc+=12; NEXT;
C_57: {uint8_t v=a; f=fbit(f,2,v,v); } cyc+=8; NEXT;
C_58: {uint8_t v=(uint8_t)(bc>>8); f=fbit(f,3,v,v); } cyc+=8; NEXT;
C_59: {uint8_t v=(uint8_t)bc; f=fbit(f,3,v,v); } cyc+=8; NEXT;
C_5A: {uint8_t v=(uint8_t)(de>>8); f=fbit(f,3,v,v); } cyc+=8; NEXT;
C_5B: {uint8_t v=(uint8_t)de; f=fbit(f,3,v,v); } cyc+=8; NEXT;
C_5C: {uint8_t v=(uint8_t)(hl>>8); f=fbit(f,3,v,v); } cyc+=8; NEXT;
C_5D: {uint8_t v=(uint8_t)hl; f=fbit(f,3,v,v); } cyc+=8; NEXT;
C_5E: {uint8_t v=rd(M,hl); f=fbit(f,3,v,(uint8_t)(wz>>8)); } cyc+=12; NEXT;
C_5F: {uint8_t v=a; f=fbit(f,3,v,v); } cyc+=8; NEXT;
C_60: {uint8_t v=(uint8_t)(bc>>8); f=fbit(f,4,v,v); } cyc+=8; NEXT;
C_61: {uint8_t v=(uint8_t)bc; f=fbit(f,4,v,v); } cyc+=8; NEXT;
C_62: {uint8_t v=(uint8_t)(de>>8); f=fbit(f,4,v,v); } cyc+=8; NEXT;
C_63: {uint8_t v=(uint8_t)de; f=fbit(f,4,v,v); } cyc+=8; NEXT;
C_64: {uint8_t v=(uint8_t)(hl>>8); f=fbit(f,4,v,v); } cyc+=8; NEXT;
C_65: {uint8_t v=(uint8_t)hl; f=fbit(f,4,v,v); } cyc+=8; NEXT;
C_66: {uint8_t v=rd(M,hl); f=fbit(f,4,v,(uint8_t)(wz>>8)); } cyc+=12; NEXT;
C_67: {uint8_t v=a; f=fbit(f,4,v,v); } cyc+=8; NEXT;
C_68: {uint8_t v=(uint8_t)(bc>>8); f=fbit(f,5,v,v); } cyc+=8; NEXT;
C_69: {uint8_t v=(uint8_t)bc; f=fbit(f,5,v,v); } cyc+=8; NEXT;
C_6A: {uint8_t v=(uint8_t)(de>>8); f=fbit(f,5,v,v); } cyc+=8; NEXT;
C_6B: {uint8_t v=(uint8_t)de; f=fbit(f,5,v,v); } cyc+=8; NEXT;
C_6C: {uint8_t v=(uint8_t)(hl>>8); f=fbit(f,5,v,v); } cyc+=8; NEXT;
C_6D: {uint8_t v=(uint8_t)hl; f=fbit(f,5,v,v); } cyc+=8; NEXT;
C_6E: {uint8_t v=rd(M,hl); f=fbit(f,5,v,(uint8_t)(wz>>8)); } cyc+=12; NEXT;
C_6F: {uint8_t v=a; f=fbit(f,5,v,v); } cyc+=8; NEXT;
C_70: {uint8_t v=(uint8_t)(bc>>8); f=fbit(f,6,v,v); } cyc+=8; NEXT;
C_71: {uint8_t v=(uint8_t)bc; f=fbit(f,6,v,v); } cyc+=8; NEXT;
C_72: {uint8_t v=(uint8_t)(de>>8); f=fbit(f,6,v,v); } cyc+=8; NEXT;
C_73: {uint8_t v=(uint8_t)de; f=fbit(f,6,v,v); } cyc+=8; NEXT;
C_74: {uint8_t v=(uint8_t)(hl>>8); f=fbit(f,6,v,v); } cyc+=8; NEXT;
C_75: {uint8_t v=(uint8_t)hl; f=fbit(f,6,v,v); } cyc+=8; NEXT;
C_76: {uint8_t v=rd(M,hl); f=fbit(f,6,v,(uint8_t)(wz>>8)); } cyc+=12; NEXT;
C_77: {uint8_t v=a; f=fbit(f,6,v,v); } cyc+=8; NEXT;
C_78: {uint8_t v=(uint8_t)(bc>>8); f=fbit(f,7,v,v); } cyc+=8; NEXT;
C_79: {uint8_t v=(uint8_t)bc; f=fbit(f,7,v,v); } cyc+=8; NEXT;
C_7A: {uint8_t v=(uint8_t)(de>>8); f=fbit(f,7,v,v); } cyc+=8; NEXT;
C_7B: {uint8_t v=(uint8_t)de; f=fbit(f,7,v,v); } cyc+=8; NEXT;
C_7C: {uint8_t v=(uint8_t)(hl>>8); f=fbit(f,7,v,v); } cyc+=8; NEXT;
C_7D: {uint8_t v=(uint8_t)hl; f=fbit(f,7,v,v); } cyc+=8; NEXT;
C_7E: {uint8_t v=rd(M,hl); f=fbit(f,7,v,(uint8_t)(wz>>8)); } cyc+=12; NEXT;
C_7F: {uint8_t v=a; f=fbit(f,7,v,v); } cyc+=8; NEXT;
C_80: {uint8_t v=(uint8_t)(bc>>8); v&=(uint8_t)~(1<<0); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_81: {uint8_t v=(uint8_t)bc; v&=(uint8_t)~(1<<0); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_82: {uint8_t v=(uint8_t)(de>>8); v&=(uint8_t)~(1<<0); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_83: {uint8_t v=(uint8_t)de; v&=(uint8_t)~(1<<0); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_84: {uint8_t v=(uint8_t)(hl>>8); v&=(uint8_t)~(1<<0); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_85: {uint8_t v=(uint8_t)hl; v&=(uint8_t)~(1<<0); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_86: {uint8_t v=rd(M,hl); v&=(uint8_t)~(1<<0); wr(M,hl,v); } cyc+=15; NEXT;
C_87: {uint8_t v=a; v&=(uint8_t)~(1<<0); a=(uint8_t)(v); } cyc+=8; NEXT;
C_88: {uint8_t v=(uint8_t)(bc>>8); v&=(uint8_t)~(1<<1); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_89: {uint8_t v=(uint8_t)bc; v&=(uint8_t)~(1<<1); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_8A: {uint8_t v=(uint8_t)(de>>8); v&=(uint8_t)~(1<<1); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_8B: {uint8_t v=(uint8_t)de; v&=(uint8_t)~(1<<1); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_8C: {uint8_t v=(uint8_t)(hl>>8); v&=(uint8_t)~(1<<1); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_8D: {uint8_t v=(uint8_t)hl; v&=(uint8_t)~(1<<1); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_8E: {uint8_t v=rd(M,hl); v&=(uint8_t)~(1<<1); wr(M,hl,v); } cyc+=15; NEXT;
C_8F: {uint8_t v=a; v&=(uint8_t)~(1<<1); a=(uint8_t)(v); } cyc+=8; NEXT;
C_90: {uint8_t v=(uint8_t)(bc>>8); v&=(uint8_t)~(1<<2); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_91: {uint8_t v=(uint8_t)bc; v&=(uint8_t)~(1<<2); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_92: {uint8_t v=(uint8_t)(de>>8); v&=(uint8_t)~(1<<2); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_93: {uint8_t v=(uint8_t)de; v&=(uint8_t)~(1<<2); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_94: {uint8_t v=(uint8_t)(hl>>8); v&=(uint8_t)~(1<<2); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_95: {uint8_t v=(uint8_t)hl; v&=(uint8_t)~(1<<2); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_96: {uint8_t v=rd(M,hl); v&=(uint8_t)~(1<<2); wr(M,hl,v); } cyc+=15; NEXT;
C_97: {uint8_t v=a; v&=(uint8_t)~(1<<2); a=(uint8_t)(v); } cyc+=8; NEXT;
C_98: {uint8_t v=(uint8_t)(bc>>8); v&=(uint8_t)~(1<<3); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_99: {uint8_t v=(uint8_t)bc; v&=(uint8_t)~(1<<3); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_9A: {uint8_t v=(uint8_t)(de>>8); v&=(uint8_t)~(1<<3); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_9B: {uint8_t v=(uint8_t)de; v&=(uint8_t)~(1<<3); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_9C: {uint8_t v=(uint8_t)(hl>>8); v&=(uint8_t)~(1<<3); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_9D: {uint8_t v=(uint8_t)hl; v&=(uint8_t)~(1<<3); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_9E: {uint8_t v=rd(M,hl); v&=(uint8_t)~(1<<3); wr(M,hl,v); } cyc+=15; NEXT;
C_9F: {uint8_t v=a; v&=(uint8_t)~(1<<3); a=(uint8_t)(v); } cyc+=8; NEXT;
C_A0: {uint8_t v=(uint8_t)(bc>>8); v&=(uint8_t)~(1<<4); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_A1: {uint8_t v=(uint8_t)bc; v&=(uint8_t)~(1<<4); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_A2: {uint8_t v=(uint8_t)(de>>8); v&=(uint8_t)~(1<<4); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_A3: {uint8_t v=(uint8_t)de; v&=(uint8_t)~(1<<4); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_A4: {uint8_t v=(uint8_t)(hl>>8); v&=(uint8_t)~(1<<4); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_A5: {uint8_t v=(uint8_t)hl; v&=(uint8_t)~(1<<4); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_A6: {uint8_t v=rd(M,hl); v&=(uint8_t)~(1<<4); wr(M,hl,v); } cyc+=15; NEXT;
C_A7: {uint8_t v=a; v&=(uint8_t)~(1<<4); a=(uint8_t)(v); } cyc+=8; NEXT;
C_A8: {uint8_t v=(uint8_t)(bc>>8); v&=(uint8_t)~(1<<5); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_A9: {uint8_t v=(uint8_t)bc; v&=(uint8_t)~(1<<5); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_AA: {uint8_t v=(uint8_t)(de>>8); v&=(uint8_t)~(1<<5); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_AB: {uint8_t v=(uint8_t)de; v&=(uint8_t)~(1<<5); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_AC: {uint8_t v=(uint8_t)(hl>>8); v&=(uint8_t)~(1<<5); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_AD: {uint8_t v=(uint8_t)hl; v&=(uint8_t)~(1<<5); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_AE: {uint8_t v=rd(M,hl); v&=(uint8_t)~(1<<5); wr(M,hl,v); } cyc+=15; NEXT;
C_AF: {uint8_t v=a; v&=(uint8_t)~(1<<5); a=(uint8_t)(v); } cyc+=8; NEXT;
C_B0: {uint8_t v=(uint8_t)(bc>>8); v&=(uint8_t)~(1<<6); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_B1: {uint8_t v=(uint8_t)bc; v&=(uint8_t)~(1<<6); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_B2: {uint8_t v=(uint8_t)(de>>8); v&=(uint8_t)~(1<<6); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_B3: {uint8_t v=(uint8_t)de; v&=(uint8_t)~(1<<6); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_B4: {uint8_t v=(uint8_t)(hl>>8); v&=(uint8_t)~(1<<6); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_B5: {uint8_t v=(uint8_t)hl; v&=(uint8_t)~(1<<6); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_B6: {uint8_t v=rd(M,hl); v&=(uint8_t)~(1<<6); wr(M,hl,v); } cyc+=15; NEXT;
C_B7: {uint8_t v=a; v&=(uint8_t)~(1<<6); a=(uint8_t)(v); } cyc+=8; NEXT;
C_B8: {uint8_t v=(uint8_t)(bc>>8); v&=(uint8_t)~(1<<7); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_B9: {uint8_t v=(uint8_t)bc; v&=(uint8_t)~(1<<7); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_BA: {uint8_t v=(uint8_t)(de>>8); v&=(uint8_t)~(1<<7); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_BB: {uint8_t v=(uint8_t)de; v&=(uint8_t)~(1<<7); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_BC: {uint8_t v=(uint8_t)(hl>>8); v&=(uint8_t)~(1<<7); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_BD: {uint8_t v=(uint8_t)hl; v&=(uint8_t)~(1<<7); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_BE: {uint8_t v=rd(M,hl); v&=(uint8_t)~(1<<7); wr(M,hl,v); } cyc+=15; NEXT;
C_BF: {uint8_t v=a; v&=(uint8_t)~(1<<7); a=(uint8_t)(v); } cyc+=8; NEXT;
C_C0: {uint8_t v=(uint8_t)(bc>>8); v|=(1<<0); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_C1: {uint8_t v=(uint8_t)bc; v|=(1<<0); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_C2: {uint8_t v=(uint8_t)(de>>8); v|=(1<<0); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_C3: {uint8_t v=(uint8_t)de; v|=(1<<0); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_C4: {uint8_t v=(uint8_t)(hl>>8); v|=(1<<0); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_C5: {uint8_t v=(uint8_t)hl; v|=(1<<0); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_C6: {uint8_t v=rd(M,hl); v|=(1<<0); wr(M,hl,v); } cyc+=15; NEXT;
C_C7: {uint8_t v=a; v|=(1<<0); a=(uint8_t)(v); } cyc+=8; NEXT;
C_C8: {uint8_t v=(uint8_t)(bc>>8); v|=(1<<1); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_C9: {uint8_t v=(uint8_t)bc; v|=(1<<1); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_CA: {uint8_t v=(uint8_t)(de>>8); v|=(1<<1); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_CB: {uint8_t v=(uint8_t)de; v|=(1<<1); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_CC: {uint8_t v=(uint8_t)(hl>>8); v|=(1<<1); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_CD: {uint8_t v=(uint8_t)hl; v|=(1<<1); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_CE: {uint8_t v=rd(M,hl); v|=(1<<1); wr(M,hl,v); } cyc+=15; NEXT;
C_CF: {uint8_t v=a; v|=(1<<1); a=(uint8_t)(v); } cyc+=8; NEXT;
C_D0: {uint8_t v=(uint8_t)(bc>>8); v|=(1<<2); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_D1: {uint8_t v=(uint8_t)bc; v|=(1<<2); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_D2: {uint8_t v=(uint8_t)(de>>8); v|=(1<<2); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_D3: {uint8_t v=(uint8_t)de; v|=(1<<2); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_D4: {uint8_t v=(uint8_t)(hl>>8); v|=(1<<2); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_D5: {uint8_t v=(uint8_t)hl; v|=(1<<2); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_D6: {uint8_t v=rd(M,hl); v|=(1<<2); wr(M,hl,v); } cyc+=15; NEXT;
C_D7: {uint8_t v=a; v|=(1<<2); a=(uint8_t)(v); } cyc+=8; NEXT;
C_D8: {uint8_t v=(uint8_t)(bc>>8); v|=(1<<3); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_D9: {uint8_t v=(uint8_t)bc; v|=(1<<3); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_DA: {uint8_t v=(uint8_t)(de>>8); v|=(1<<3); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_DB: {uint8_t v=(uint8_t)de; v|=(1<<3); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_DC: {uint8_t v=(uint8_t)(hl>>8); v|=(1<<3); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_DD: {uint8_t v=(uint8_t)hl; v|=(1<<3); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_DE: {uint8_t v=rd(M,hl); v|=(1<<3); wr(M,hl,v); } cyc+=15; NEXT;
C_DF: {uint8_t v=a; v|=(1<<3); a=(uint8_t)(v); } cyc+=8; NEXT;
C_E0: {uint8_t v=(uint8_t)(bc>>8); v|=(1<<4); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_E1: {uint8_t v=(uint8_t)bc; v|=(1<<4); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_E2: {uint8_t v=(uint8_t)(de>>8); v|=(1<<4); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_E3: {uint8_t v=(uint8_t)de; v|=(1<<4); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_E4: {uint8_t v=(uint8_t)(hl>>8); v|=(1<<4); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_E5: {uint8_t v=(uint8_t)hl; v|=(1<<4); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_E6: {uint8_t v=rd(M,hl); v|=(1<<4); wr(M,hl,v); } cyc+=15; NEXT;
C_E7: {uint8_t v=a; v|=(1<<4); a=(uint8_t)(v); } cyc+=8; NEXT;
C_E8: {uint8_t v=(uint8_t)(bc>>8); v|=(1<<5); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_E9: {uint8_t v=(uint8_t)bc; v|=(1<<5); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_EA: {uint8_t v=(uint8_t)(de>>8); v|=(1<<5); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_EB: {uint8_t v=(uint8_t)de; v|=(1<<5); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_EC: {uint8_t v=(uint8_t)(hl>>8); v|=(1<<5); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_ED: {uint8_t v=(uint8_t)hl; v|=(1<<5); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_EE: {uint8_t v=rd(M,hl); v|=(1<<5); wr(M,hl,v); } cyc+=15; NEXT;
C_EF: {uint8_t v=a; v|=(1<<5); a=(uint8_t)(v); } cyc+=8; NEXT;
C_F0: {uint8_t v=(uint8_t)(bc>>8); v|=(1<<6); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_F1: {uint8_t v=(uint8_t)bc; v|=(1<<6); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_F2: {uint8_t v=(uint8_t)(de>>8); v|=(1<<6); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_F3: {uint8_t v=(uint8_t)de; v|=(1<<6); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_F4: {uint8_t v=(uint8_t)(hl>>8); v|=(1<<6); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_F5: {uint8_t v=(uint8_t)hl; v|=(1<<6); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_F6: {uint8_t v=rd(M,hl); v|=(1<<6); wr(M,hl,v); } cyc+=15; NEXT;
C_F7: {uint8_t v=a; v|=(1<<6); a=(uint8_t)(v); } cyc+=8; NEXT;
C_F8: {uint8_t v=(uint8_t)(bc>>8); v|=(1<<7); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_F9: {uint8_t v=(uint8_t)bc; v|=(1<<7); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_FA: {uint8_t v=(uint8_t)(de>>8); v|=(1<<7); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_FB: {uint8_t v=(uint8_t)de; v|=(1<<7); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_FC: {uint8_t v=(uint8_t)(hl>>8); v|=(1<<7); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=8; NEXT;
C_FD: {uint8_t v=(uint8_t)hl; v|=(1<<7); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=8; NEXT;
C_FE: {uint8_t v=rd(M,hl); v|=(1<<7); wr(M,hl,v); } cyc+=15; NEXT;
C_FF: {uint8_t v=a; v|=(1<<7); a=(uint8_t)(v); } cyc+=8; NEXT;
Y_00: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_01: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_02: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_03: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_04: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_05: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_06: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); } cyc+=19; NEXT;
Y_07: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(0,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_08: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_09: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_0A: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_0B: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_0C: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_0D: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_0E: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); } cyc+=19; NEXT;
Y_0F: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(1,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_10: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_11: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_12: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_13: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_14: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_15: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_16: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); } cyc+=19; NEXT;
Y_17: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(2,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_18: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_19: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_1A: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_1B: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_1C: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_1D: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_1E: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); } cyc+=19; NEXT;
Y_1F: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(3,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_20: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_21: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_22: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_23: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_24: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_25: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_26: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); } cyc+=19; NEXT;
Y_27: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(4,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_28: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_29: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_2A: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_2B: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_2C: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_2D: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_2E: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); } cyc+=19; NEXT;
Y_2F: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(5,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_30: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_31: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_32: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_33: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_34: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_35: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_36: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); } cyc+=19; NEXT;
Y_37: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(6,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_38: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_39: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_3A: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_3B: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_3C: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_3D: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_3E: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); } cyc+=19; NEXT;
Y_3F: {uint8_t v=rd(M,ea); wz=ea; {uint16_t t=cbrot(7,v,f); v=t>>8; f=(uint8_t)t;} wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_40: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,0,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_41: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,0,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_42: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,0,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_43: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,0,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_44: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,0,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_45: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,0,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_46: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,0,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_47: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,0,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_48: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,1,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_49: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,1,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_4A: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,1,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_4B: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,1,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_4C: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,1,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_4D: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,1,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_4E: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,1,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_4F: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,1,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_50: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,2,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_51: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,2,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_52: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,2,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_53: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,2,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_54: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,2,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_55: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,2,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_56: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,2,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_57: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,2,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_58: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,3,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_59: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,3,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_5A: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,3,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_5B: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,3,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_5C: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,3,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_5D: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,3,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_5E: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,3,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_5F: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,3,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_60: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,4,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_61: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,4,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_62: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,4,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_63: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,4,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_64: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,4,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_65: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,4,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_66: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,4,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_67: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,4,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_68: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,5,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_69: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,5,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_6A: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,5,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_6B: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,5,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_6C: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,5,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_6D: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,5,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_6E: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,5,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_6F: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,5,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_70: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,6,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_71: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,6,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_72: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,6,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_73: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,6,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_74: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,6,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_75: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,6,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_76: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,6,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_77: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,6,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_78: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,7,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_79: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,7,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_7A: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,7,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_7B: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,7,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_7C: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,7,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_7D: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,7,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_7E: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,7,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_7F: {uint8_t v=rd(M,ea); wz=ea; f=fbit(f,7,v,(uint8_t)(ea>>8)); } cyc+=16; NEXT;
Y_80: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<0); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_81: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<0); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_82: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<0); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_83: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<0); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_84: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<0); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_85: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<0); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_86: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<0); wr(M,ea,v); } cyc+=19; NEXT;
Y_87: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<0); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_88: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<1); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_89: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<1); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_8A: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<1); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_8B: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<1); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_8C: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<1); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_8D: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<1); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_8E: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<1); wr(M,ea,v); } cyc+=19; NEXT;
Y_8F: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<1); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_90: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<2); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_91: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<2); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_92: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<2); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_93: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<2); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_94: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<2); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_95: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<2); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_96: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<2); wr(M,ea,v); } cyc+=19; NEXT;
Y_97: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<2); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_98: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<3); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_99: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<3); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_9A: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<3); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_9B: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<3); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_9C: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<3); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_9D: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<3); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_9E: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<3); wr(M,ea,v); } cyc+=19; NEXT;
Y_9F: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<3); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_A0: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<4); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_A1: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<4); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_A2: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<4); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_A3: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<4); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_A4: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<4); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_A5: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<4); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_A6: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<4); wr(M,ea,v); } cyc+=19; NEXT;
Y_A7: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<4); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_A8: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<5); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_A9: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<5); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_AA: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<5); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_AB: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<5); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_AC: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<5); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_AD: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<5); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_AE: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<5); wr(M,ea,v); } cyc+=19; NEXT;
Y_AF: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<5); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_B0: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<6); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_B1: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<6); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_B2: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<6); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_B3: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<6); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_B4: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<6); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_B5: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<6); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_B6: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<6); wr(M,ea,v); } cyc+=19; NEXT;
Y_B7: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<6); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_B8: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<7); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_B9: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<7); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_BA: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<7); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_BB: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<7); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_BC: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<7); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_BD: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<7); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_BE: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<7); wr(M,ea,v); } cyc+=19; NEXT;
Y_BF: {uint8_t v=rd(M,ea); wz=ea; v&=(uint8_t)~(1<<7); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_C0: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<0); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_C1: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<0); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_C2: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<0); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_C3: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<0); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_C4: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<0); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_C5: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<0); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_C6: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<0); wr(M,ea,v); } cyc+=19; NEXT;
Y_C7: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<0); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_C8: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<1); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_C9: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<1); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_CA: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<1); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_CB: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<1); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_CC: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<1); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_CD: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<1); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_CE: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<1); wr(M,ea,v); } cyc+=19; NEXT;
Y_CF: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<1); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_D0: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<2); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_D1: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<2); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_D2: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<2); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_D3: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<2); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_D4: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<2); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_D5: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<2); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_D6: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<2); wr(M,ea,v); } cyc+=19; NEXT;
Y_D7: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<2); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_D8: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<3); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_D9: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<3); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_DA: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<3); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_DB: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<3); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_DC: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<3); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_DD: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<3); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_DE: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<3); wr(M,ea,v); } cyc+=19; NEXT;
Y_DF: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<3); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_E0: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<4); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_E1: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<4); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_E2: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<4); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_E3: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<4); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_E4: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<4); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_E5: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<4); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_E6: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<4); wr(M,ea,v); } cyc+=19; NEXT;
Y_E7: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<4); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_E8: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<5); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_E9: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<5); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_EA: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<5); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_EB: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<5); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_EC: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<5); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_ED: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<5); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_EE: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<5); wr(M,ea,v); } cyc+=19; NEXT;
Y_EF: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<5); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_F0: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<6); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_F1: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<6); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_F2: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<6); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_F3: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<6); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_F4: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<6); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_F5: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<6); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_F6: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<6); wr(M,ea,v); } cyc+=19; NEXT;
Y_F7: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<6); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
Y_F8: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<7); wr(M,ea,v); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_F9: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<7); wr(M,ea,v); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_FA: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<7); wr(M,ea,v); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_FB: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<7); wr(M,ea,v); de=(uint16_t)((de&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_FC: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<7); wr(M,ea,v); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8)); } cyc+=19; NEXT;
Y_FD: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<7); wr(M,ea,v); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v)); } cyc+=19; NEXT;
Y_FE: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<7); wr(M,ea,v); } cyc+=19; NEXT;
Y_FF: {uint8_t v=rd(M,ea); wz=ea; v|=(1<<7); wr(M,ea,v); a=(uint8_t)(v); } cyc+=19; NEXT;
E_40: {uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); bc=(uint16_t)((bc&0x00ff)|((uint8_t)(v)<<8));} cyc+=12; NEXT;
E_41: z80_io_write((uint8_t)bc,(uint8_t)(bc>>8)); wz=(uint16_t)(bc+1); cyc+=12; NEXT;
E_42: {uint16_t v=bc; int c=f&FC; f=fsbc16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl-v-c);} cyc+=15; NEXT;
E_43: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); wr16(M,nn,bc);} cyc+=20; NEXT;
E_44: {uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8; NEXT;
E_45: iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14; NEXT;
E_46: im=0; cyc+=8; NEXT;
E_47: ir=a; cyc+=9; NEXT;
E_48: {uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); bc=(uint16_t)((bc&0xff00)|(uint8_t)(v));} cyc+=12; NEXT;
E_49: z80_io_write((uint8_t)bc,(uint8_t)bc); wz=(uint16_t)(bc+1); cyc+=12; NEXT;
E_4A: {uint16_t v=bc; int c=f&FC; f=fadc16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl+v+c);} cyc+=15; NEXT;
E_4B: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); bc=rd16(M,nn);} cyc+=20; NEXT;
E_4C: {uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8; NEXT;
E_4D: iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14; NEXT;
E_4E: im=0; cyc+=8; NEXT;
E_4F: r7=a; rr=a; cyc+=9; NEXT;
E_50: {uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); de=(uint16_t)((de&0x00ff)|((uint8_t)(v)<<8));} cyc+=12; NEXT;
E_51: z80_io_write((uint8_t)bc,(uint8_t)(de>>8)); wz=(uint16_t)(bc+1); cyc+=12; NEXT;
E_52: {uint16_t v=de; int c=f&FC; f=fsbc16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl-v-c);} cyc+=15; NEXT;
E_53: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); wr16(M,nn,de);} cyc+=20; NEXT;
E_54: {uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8; NEXT;
E_55: iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14; NEXT;
E_56: im=1; cyc+=8; NEXT;
E_57: a=ir; f=(uint8_t)((f&FC)|(szp_tab[a]&~FP)|(iff2?FP:0)); cyc+=9; NEXT;
E_58: {uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); de=(uint16_t)((de&0xff00)|(uint8_t)(v));} cyc+=12; NEXT;
E_59: z80_io_write((uint8_t)bc,(uint8_t)de); wz=(uint16_t)(bc+1); cyc+=12; NEXT;
E_5A: {uint16_t v=de; int c=f&FC; f=fadc16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl+v+c);} cyc+=15; NEXT;
E_5B: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); de=rd16(M,nn);} cyc+=20; NEXT;
E_5C: {uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8; NEXT;
E_5D: iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14; NEXT;
E_5E: im=2; cyc+=8; NEXT;
E_5F: a=(uint8_t)((r7&0x80)|(rr&0x7f)); f=(uint8_t)((f&FC)|(szp_tab[a]&~FP)|(iff2?FP:0)); cyc+=9; NEXT;
E_60: {uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); hl=(uint16_t)((hl&0x00ff)|((uint8_t)(v)<<8));} cyc+=12; NEXT;
E_61: z80_io_write((uint8_t)bc,(uint8_t)(hl>>8)); wz=(uint16_t)(bc+1); cyc+=12; NEXT;
E_62: {uint16_t v=hl; int c=f&FC; f=fsbc16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl-v-c);} cyc+=15; NEXT;
E_63: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); wr16(M,nn,hl);} cyc+=20; NEXT;
E_64: {uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8; NEXT;
E_65: iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14; NEXT;
E_66: im=0; cyc+=8; NEXT;
E_67: {uint8_t v=rd(M,hl); wr(M,hl,(uint8_t)((a<<4)|(v>>4))); a=(uint8_t)((a&0xf0)|(v&0x0f)); f=(uint8_t)(szp_tab[a]|(f&FC)); wz=(uint16_t)(hl+1);} cyc+=18; NEXT;
E_68: {uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); hl=(uint16_t)((hl&0xff00)|(uint8_t)(v));} cyc+=12; NEXT;
E_69: z80_io_write((uint8_t)bc,(uint8_t)hl); wz=(uint16_t)(bc+1); cyc+=12; NEXT;
E_6A: {uint16_t v=hl; int c=f&FC; f=fadc16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl+v+c);} cyc+=15; NEXT;
E_6B: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); hl=rd16(M,nn);} cyc+=20; NEXT;
E_6C: {uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8; NEXT;
E_6D: iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14; NEXT;
E_6E: im=0; cyc+=8; NEXT;
E_6F: {uint8_t v=rd(M,hl); wr(M,hl,(uint8_t)((v<<4)|(a&0x0f))); a=(uint8_t)((a&0xf0)|(v>>4)); f=(uint8_t)(szp_tab[a]|(f&FC)); wz=(uint16_t)(hl+1);} cyc+=18; NEXT;
E_70: {uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); } cyc+=12; NEXT;
E_71: z80_io_write((uint8_t)bc,0); wz=(uint16_t)(bc+1); cyc+=12; NEXT;
E_72: {uint16_t v=sp; int c=f&FC; f=fsbc16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl-v-c);} cyc+=15; NEXT;
E_73: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); wr16(M,nn,sp);} cyc+=20; NEXT;
E_74: {uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8; NEXT;
E_75: iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14; NEXT;
E_76: im=1; cyc+=8; NEXT;
E_78: {uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); a=(uint8_t)(v);} cyc+=12; NEXT;
E_79: z80_io_write((uint8_t)bc,a); wz=(uint16_t)(bc+1); cyc+=12; NEXT;
E_7A: {uint16_t v=sp; int c=f&FC; f=fadc16(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl+v+c);} cyc+=15; NEXT;
E_7B: {uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); sp=rd16(M,nn);} cyc+=20; NEXT;
E_7C: {uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8; NEXT;
E_7D: iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14; NEXT;
E_7E: im=2; cyc+=8; NEXT;
E_A0: {uint8_t v=rd(M,hl); wr(M,de,v); hl=(uint16_t)(hl+1); de=(uint16_t)(de+1); bc=(uint16_t)(bc-1); uint8_t n=(uint8_t)(v+a); f=(uint8_t)((f&(FS|FZ|FC))|(n&FX)|((n&0x02)?FY:0)|(bc?FP:0)); cyc+=16;} NEXT;
E_A1: {uint8_t v=rd(M,hl), res=(uint8_t)(a-v), n; uint8_t hf=((a^v^res)&FH); hl=(uint16_t)(hl+1); bc=(uint16_t)(bc-1); n=(uint8_t)(res-(hf?1:0)); f=(uint8_t)((f&FC)|FN|(res&FS)|((res==0)?FZ:0)|hf|(bc?FP:0)|(n&FX)|((n&0x02)?FY:0)); wz=(uint16_t)(wz+1); cyc+=16;} NEXT;
E_A2: {uint8_t val=z80_io_read((uint8_t)bc); wr(M,hl,val); wz=(uint16_t)(bc+1); bc=(uint16_t)(bc-0x100); hl=(uint16_t)(hl+1); f=fblkio((uint8_t)(bc>>8),val,val+((uint8_t)(bc+1)&0xff)); cyc+=16;} NEXT;
E_A3: {uint8_t val=rd(M,hl); bc=(uint16_t)(bc-0x100); z80_io_write((uint8_t)bc,val); wz=(uint16_t)(bc+1); hl=(uint16_t)(hl+1); f=fblkio((uint8_t)(bc>>8),val,val+(uint8_t)hl); cyc+=16;} NEXT;
E_A8: {uint8_t v=rd(M,hl); wr(M,de,v); hl=(uint16_t)(hl-1); de=(uint16_t)(de-1); bc=(uint16_t)(bc-1); uint8_t n=(uint8_t)(v+a); f=(uint8_t)((f&(FS|FZ|FC))|(n&FX)|((n&0x02)?FY:0)|(bc?FP:0)); cyc+=16;} NEXT;
E_A9: {uint8_t v=rd(M,hl), res=(uint8_t)(a-v), n; uint8_t hf=((a^v^res)&FH); hl=(uint16_t)(hl-1); bc=(uint16_t)(bc-1); n=(uint8_t)(res-(hf?1:0)); f=(uint8_t)((f&FC)|FN|(res&FS)|((res==0)?FZ:0)|hf|(bc?FP:0)|(n&FX)|((n&0x02)?FY:0)); wz=(uint16_t)(wz-1); cyc+=16;} NEXT;
E_AA: {uint8_t val=z80_io_read((uint8_t)bc); wr(M,hl,val); wz=(uint16_t)(bc-1); bc=(uint16_t)(bc-0x100); hl=(uint16_t)(hl-1); f=fblkio((uint8_t)(bc>>8),val,val+((uint8_t)(bc-1)&0xff)); cyc+=16;} NEXT;
E_AB: {uint8_t val=rd(M,hl); bc=(uint16_t)(bc-0x100); z80_io_write((uint8_t)bc,val); wz=(uint16_t)(bc-1); hl=(uint16_t)(hl-1); f=fblkio((uint8_t)(bc>>8),val,val+(uint8_t)hl); cyc+=16;} NEXT;
E_B0: {uint8_t v=rd(M,hl); wr(M,de,v); hl=(uint16_t)(hl+1); de=(uint16_t)(de+1); bc=(uint16_t)(bc-1); uint8_t n=(uint8_t)(v+a); f=(uint8_t)((f&(FS|FZ|FC))|(n&FX)|((n&0x02)?FY:0)|(bc?FP:0)); cyc+=16; if (bc) {pc-=2; wz=(uint16_t)(pc+1); cyc+=5;}} NEXT;
E_B1: {uint8_t v=rd(M,hl), res=(uint8_t)(a-v), n; uint8_t hf=((a^v^res)&FH); hl=(uint16_t)(hl+1); bc=(uint16_t)(bc-1); n=(uint8_t)(res-(hf?1:0)); f=(uint8_t)((f&FC)|FN|(res&FS)|((res==0)?FZ:0)|hf|(bc?FP:0)|(n&FX)|((n&0x02)?FY:0)); wz=(uint16_t)(wz+1); cyc+=16; if (bc && (res!=0)) {pc-=2; wz=(uint16_t)(pc+1); cyc+=5;}} NEXT;
E_B2: {uint8_t val=z80_io_read((uint8_t)bc); wr(M,hl,val); wz=(uint16_t)(bc+1); bc=(uint16_t)(bc-0x100); hl=(uint16_t)(hl+1); f=fblkio((uint8_t)(bc>>8),val,val+((uint8_t)(bc+1)&0xff)); cyc+=16; if (bc>>8) {pc-=2; cyc+=5;}} NEXT;
E_B3: {uint8_t val=rd(M,hl); bc=(uint16_t)(bc-0x100); z80_io_write((uint8_t)bc,val); wz=(uint16_t)(bc+1); hl=(uint16_t)(hl+1); f=fblkio((uint8_t)(bc>>8),val,val+(uint8_t)hl); cyc+=16; if (bc>>8) {pc-=2; cyc+=5;}} NEXT;
E_B8: {uint8_t v=rd(M,hl); wr(M,de,v); hl=(uint16_t)(hl-1); de=(uint16_t)(de-1); bc=(uint16_t)(bc-1); uint8_t n=(uint8_t)(v+a); f=(uint8_t)((f&(FS|FZ|FC))|(n&FX)|((n&0x02)?FY:0)|(bc?FP:0)); cyc+=16; if (bc) {pc-=2; wz=(uint16_t)(pc+1); cyc+=5;}} NEXT;
E_B9: {uint8_t v=rd(M,hl), res=(uint8_t)(a-v), n; uint8_t hf=((a^v^res)&FH); hl=(uint16_t)(hl-1); bc=(uint16_t)(bc-1); n=(uint8_t)(res-(hf?1:0)); f=(uint8_t)((f&FC)|FN|(res&FS)|((res==0)?FZ:0)|hf|(bc?FP:0)|(n&FX)|((n&0x02)?FY:0)); wz=(uint16_t)(wz-1); cyc+=16; if (bc && (res!=0)) {pc-=2; wz=(uint16_t)(pc+1); cyc+=5;}} NEXT;
E_BA: {uint8_t val=z80_io_read((uint8_t)bc); wr(M,hl,val); wz=(uint16_t)(bc-1); bc=(uint16_t)(bc-0x100); hl=(uint16_t)(hl-1); f=fblkio((uint8_t)(bc>>8),val,val+((uint8_t)(bc-1)&0xff)); cyc+=16; if (bc>>8) {pc-=2; cyc+=5;}} NEXT;
E_BB: {uint8_t val=rd(M,hl); bc=(uint16_t)(bc-0x100); z80_io_write((uint8_t)bc,val); wz=(uint16_t)(bc-1); hl=(uint16_t)(hl-1); f=fblkio((uint8_t)(bc>>8),val,val+(uint8_t)hl); cyc+=16; if (bc>>8) {pc-=2; cyc+=5;}} NEXT;
E_nop: cyc+=8; NEXT;
done:
	s.bc = bc; s.de = de; s.hl = hl; s.ix = ix; s.iy = iy; s.sp = sp; s.pc = pc; s.wz = wz;
	s.bc_ = bc_; s.de_ = de_; s.hl_ = hl_;
	s.a = a; s.f = f; s.a_ = a_; s.f_ = f_; s.ir = ir; s.r7 = r7; s.rr = rr;
	s.iff1 = iff1; s.iff2 = iff2; s.im = im; s.halted = halted; s.ei = ei; s.cyc = cyc;
	g = s;
	(void)which;
}

// ---------------------------------------------------------------- public interface

void engine_z80_reset()
{
	long l_cyc = g.cyc;

	memset(&g, 0, sizeof g);
	g.cyc = l_cyc;
	g.a = 0xff;
	g.f = 0xff;
	g.ix = g.iy = 0xffff;
	g.sp = 0xffff;
}

int engine_z80_init()
{
	z80_driver_startup();
	mem = z80_mem_base();
	init_tables();
	g.cyc = 0;
	engine_z80_reset();
	return 0;
}

void engine_z80_step()
{
	if (g.halted)
	{
		// a halted CPU keeps executing NOPs until an interrupt arrives
		g.rr++;
		g.cyc += 4;
		return;
	}
	run(1);
}

int engine_z80_run(int a_n)
{
	run(a_n);
	return a_n;
}

static void push_g(uint16_t v)
{
	g.sp--;
	wr(mem, g.sp, v >> 8);
	g.sp--;
	wr(mem, g.sp, v & 0xff);
}

// maskable interrupt request; 'data' is the byte the device places on the bus.
// returns 1 if the interrupt was accepted.
int engine_z80_irq(uint8_t data)
{
	if (!g.iff1 || g.ei)
		return 0;
	g.halted = 0;
	g.iff1 = g.iff2 = 0;
	g.rr++;
	switch (g.im)
	{
		case 0: // execute the instruction on the bus; only RST is supported
			push_g(g.pc);
			g.pc = data & 0x38;
			g.cyc += 13;
			break;
		case 1:
			push_g(g.pc);
			g.pc = 0x38;
			g.cyc += 13;
			break;
		default:
			push_g(g.pc);
			g.pc = rd16(mem, (g.ir << 8) | (data & 0xfe));
			g.cyc += 19;
			break;
	}
	g.wz = g.pc;
	return 1;
}

// non-maskable interrupt
void engine_z80_nmi()
{
	g.halted = 0;
	g.iff2 = g.iff1;
	g.iff1 = 0;
	g.rr++;
	push_g(g.pc);
	g.pc = 0x66;
	g.wz = g.pc;
	g.cyc += 11;
}

long engine_z80_cycle_count()
{
	return g.cyc;
}

int engine_z80_halted()
{
	return g.halted;
}

void engine_z80_get_regs(engine_z80_regs *a_r)
{
	a_r->af = (g.a << 8) | g.f;
	a_r->bc = g.bc;
	a_r->de = g.de;
	a_r->hl = g.hl;
	a_r->af_ = (g.a_ << 8) | g.f_;
	a_r->bc_ = g.bc_;
	a_r->de_ = g.de_;
	a_r->hl_ = g.hl_;
	a_r->ix = g.ix;
	a_r->iy = g.iy;
	a_r->sp = g.sp;
	a_r->pc = g.pc;
	a_r->wz = g.wz;
	a_r->i = g.ir;
	a_r->r = (g.r7 & 0x80) | (g.rr & 0x7f);
	a_r->iff1 = g.iff1;
	a_r->iff2 = g.iff2;
	a_r->im = g.im;
	a_r->halted = g.halted;
	a_r->ei_delay = g.ei;
	a_r->cycles = g.cyc;
}

void engine_z80_set_regs(const engine_z80_regs *a_r)
{
	g.a = a_r->af >> 8;
	g.f = a_r->af & 0xff;
	g.bc = a_r->bc;
	g.de = a_r->de;
	g.hl = a_r->hl;
	g.a_ = a_r->af_ >> 8;
	g.f_ = a_r->af_ & 0xff;
	g.bc_ = a_r->bc_;
	g.de_ = a_r->de_;
	g.hl_ = a_r->hl_;
	g.ix = a_r->ix;
	g.iy = a_r->iy;
	g.sp = a_r->sp;
	g.pc = a_r->pc;
	g.wz = a_r->wz;
	g.ir = a_r->i;
	g.r7 = g.rr = a_r->r;
	g.iff1 = a_r->iff1;
	g.iff2 = a_r->iff2;
	g.im = a_r->im;
	g.halted = a_r->halted;
	g.ei = a_r->ei_delay;
	g.cyc = a_r->cycles;
}
