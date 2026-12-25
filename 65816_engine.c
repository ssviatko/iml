// 65816_engine.c - the 65816 CPU.
//
// It does exactly what the old engine (legacy/65816_engine.c) did: the same instructions,
// the same cycle counts, the same reads and the same writes in the same order, the same
// quirks (BRK stops the CPU as STP does, COP is a one byte NOP, WDM a two byte one, MVN and
// MVP move a byte each time they run). It's built for speed:
//   - one switch on the opcode, no handler table: each case is its instruction, with its
//     addressing mode and operation folded in at compile time (op_read, op_write, op_rmw
//     and ea are inlined with constant arguments)
//   - memory that's plain RAM is read and written directly; only the memory windows and
//     the soft switch shadow ($6000-$E3FF), the ROM ($E400-$FFFF) and the I/O page and
//     above go through the memory driver, as they must
//   - engine_65816_run(n) runs a batch of steps in one call
// Build with -DE65816_HOOKED to send every access through mem_driver_read/mem_driver_write
// (the lockstep tests do, to compare it with the old engine access by access).

#include <stdint.h>
#include "65816_engine.h"

#define AI static inline __attribute__((always_inline))

// registers
static uint16_t rA, rX, rY, rS, rD, rPC;	// C (B:A), X, Y, S, D, PC
static uint8_t rP, rB, rK, rE;			// P, the data bank, the program bank, the emulation bit
static uint8_t opc;				// the opcode running

static uint8_t *mem = 0;
static long cyc;				// cycles
static int halt;				// STP or BRK has stopped the CPU
static int waiting;				// WAI: waiting for the IRQ line
static int traceflag;

// P
#define FLAG_C 0x01
#define FLAG_Z 0x02
#define FLAG_I 0x04
#define FLAG_D 0x08
#define FLAG_X 0x10	// index registers 8 bit (native mode)
#define FLAG_M 0x20	// accumulator and memory 8 bit (native mode)
#define FLAG_V 0x40
#define FLAG_N 0x80

// ---- memory

// a read: plain memory, except the windows and the soft switch shadow ($6000-$E3FF), which the
// memory driver translates (reads have no side effects, so nothing else needs it)
AI uint8_t rd(uint32_t a)
{
#ifdef E65816_HOOKED
	return mem_driver_read(a);
#else
	if ((a - 0x6000u) <= (0xe3ffu - 0x6000u))
		return mem_driver_read(a);
	return mem[a];
#endif
}

// a write: plain RAM below $6000 and from $010000 up to the I/O page; the rest (the windows,
// the shadow, the ROM at $E400-$FFFF, the I/O page, the video memory and the ROM banks) goes
// to the memory driver
AI void wr(uint32_t a, uint8_t v)
{
#ifdef E65816_HOOKED
	mem_driver_write(a, v);
#else
	if ((a < 0x6000u) || ((a >= 0x10000u) && (a < 0xdffc00u)))
		mem[a] = v;
	else
		mem_driver_write(a, v);
#endif
}

// 16 bits: the high byte at the next address, carrying into the bank (L) or wrapping
// within bank 0 (W: direct page, direct page indexed and stack relative)
AI uint16_t rd16L(uint32_t a)
{
	uint16_t lo = rd(a);
	return lo | (rd((a + 1) & 0xffffff) << 8);
}

AI uint16_t rd16W(uint32_t a)
{
	uint16_t lo = rd(a);
	return lo | (rd((a + 1) & 0xffff) << 8);
}

AI void wr16L(uint32_t a, uint16_t v)
{
	wr(a, v & 0xff);
	wr((a + 1) & 0xffffff, v >> 8);
}

AI void wr16W(uint32_t a, uint16_t v)
{
	wr(a, v & 0xff);
	wr((a + 1) & 0xffff, v >> 8);
}

// the instruction stream
AI uint8_t fetch8(void)
{
	uint8_t v = rd(((uint32_t)rK << 16) | rPC);
	rPC++;
	return v;
}

AI uint16_t fetch16(void)
{
	uint16_t lo = fetch8();
	return lo | (fetch8() << 8);
}

// the stack (in emulation mode it stays in page 1)
AI void push(uint8_t v)
{
	wr(rS, v);
	rS--;
	if (rE && (rS == 0x00ff))
		rS = 0x01ff;
}

AI void push16(uint16_t v)
{
	push(v >> 8);
	push(v & 0xff);
}

AI uint8_t pop(void)
{
	rS++;
	if (rE && (rS == 0x0200))
		rS = 0x0100;
	return rd(rS);
}

AI uint16_t pop16(void)
{
	uint16_t lo = pop();
	return lo | (pop() << 8);
}

// ---- flags and widths

AI int m8(void) { return rE || (rP & FLAG_M); }	// emulation mode is always 8 bit
AI int x8(void) { return rE || (rP & FLAG_X); }

AI void setf(uint8_t mask, int cond)
{
	if (cond)
		rP |= mask;
	else
		rP &= (uint8_t)~mask;
}

AI void nz8(uint8_t v)
{
	rP = (rP & (uint8_t)~(FLAG_N | FLAG_Z)) | (v & 0x80) | (v ? 0 : FLAG_Z);
}

AI void nz16(uint16_t v)
{
	rP = (rP & (uint8_t)~(FLAG_N | FLAG_Z)) | ((v >> 8) & 0x80) | (v ? 0 : FLAG_Z);
}

AI void nz(uint16_t v, int is8)
{
	if (is8)
		nz8((uint8_t)v);
	else
		nz16(v);
}

// e=1 and DL=0: direct page addressing wraps within the page
AI int dpwrap(void) { return rE && !(rD & 0xff); }

// ---- addressing modes

enum { M_IMM, M_ABS, M_ABSL, M_DP, M_DPX, M_DPY, M_ABSX, M_ABSY, M_ABSLX, M_DPI, M_DPIL, M_DPXI,
	M_DPIY, M_DPILY, M_SR, M_SRIY, M_ACC };

// does 16 bit data wrap within bank 0 (W) rather than carry into the next bank (L)?
AI int wrapw(const int mode)
{
	return (mode == M_DP) || (mode == M_DPX) || (mode == M_DPY) || (mode == M_SR);
}

// does the mode take a cycle more when DL isn't 0?
AI int dpmode(const int mode)
{
	return (mode == M_DP) || (mode == M_DPX) || (mode == M_DPY) || (mode == M_DPI) ||
	    (mode == M_DPIL) || (mode == M_DPXI) || (mode == M_DPIY) || (mode == M_DPILY);
}

// the next address on the direct page, as the pointer modes step through it
AI uint16_t dpnext(uint16_t t)
{
	if (dpwrap())
		return (t & 0xff00) | ((t + 1) & 0xff);
	return t + 1;
}

// base + the index register (only its low byte when the index registers are 8 bit), within
// 24 bits; *bc: the page (or bank) changed
AI uint32_t indexed(uint32_t base, uint16_t idx, int *bc)
{
	uint32_t ea;
	if (x8())
		idx &= 0xff;
	ea = (base + idx) & 0xffffff;
	*bc = (base & 0xffff00) != (ea & 0xffff00);
	return ea;
}

// the effective address of the operand (its operand bytes follow PC)
AI uint32_t ea(const int mode, int *bc)
{
	uint16_t w, t;
	uint8_t o, lo, hi;
	uint32_t base;

	switch (mode) {
	case M_ABS:
		w = fetch16();
		return ((uint32_t)rB << 16) | w;
	case M_ABSL:
		w = fetch16();
		return ((uint32_t)fetch8() << 16) | w;
	case M_ABSX:
		w = fetch16();
		return indexed(((uint32_t)rB << 16) | w, rX, bc);
	case M_ABSY:
		w = fetch16();
		return indexed(((uint32_t)rB << 16) | w, rY, bc);
	case M_ABSLX:
		w = fetch16();
		base = ((uint32_t)fetch8() << 16) | w;
		return indexed(base, rX, bc);
	case M_DP:
		o = fetch8();
		return (uint16_t)(o + rD);
	case M_DPX:
	case M_DPY: {
		uint16_t i = (mode == M_DPX) ? rX : rY;
		o = fetch8();
		t = o + rD;
		if (dpwrap())
			t = (t & 0xff00) | ((t + i) & 0xff);	// an 8 bit offset wraps within the page
		else if (rE || (rP & FLAG_X))
			t += i & 0xff;			// an 8 bit index spans pages
		else
			t += i;				// a 16 bit index wraps within bank 0
		return t;
	}
	case M_DPXI:
		o = fetch8();
		t = o + rD;
		if (dpwrap())
			t = (t & 0xff00) | ((t + rX) & 0xff);
		else if (rE)
			t += rX & 0xff;
		else
			t += rX;
		lo = rd(t);
		t = dpnext(t);
		hi = rd(t);
		return ((uint32_t)rB << 16) | ((uint16_t)hi << 8) | lo;
	case M_DPI:
	case M_DPIL:
	case M_DPIY:
	case M_DPILY:
		o = fetch8();
		t = o + rD;
		lo = rd(t);
		t = dpnext(t);
		hi = rd(t);
		if ((mode == M_DPI) || (mode == M_DPIY))
			base = (uint32_t)rB << 16;
		else {
			t = dpnext(t);
			base = (uint32_t)rd(t) << 16;
		}
		base |= ((uint16_t)hi << 8) | lo;
		if ((mode == M_DPIY) || (mode == M_DPILY))
			return indexed(base, rY, bc);
		return base;
	case M_SR:
		o = fetch8();
		return (uint16_t)(o + rS);
	case M_SRIY:
		o = fetch8();
		t = o + rS;
		lo = rd(t);
		hi = rd((uint16_t)(t + 1));
		return indexed(((uint32_t)rB << 16) | ((uint16_t)hi << 8) | lo, rY, bc);
	}
	return 0;
}

// the cycles of a read or a write
AI int cycles_rw(const int mode, const int write, int is8, int bc)
{
	int c = 0;
	switch (mode) {
	case M_IMM: c = 2; break;
	case M_ABS: c = 4; break;
	case M_ABSL: c = 5; break;
	case M_DP: c = 3; break;
	case M_DPX: case M_DPY: c = 4; break;
	case M_ABSX: case M_ABSY: c = write ? 5 : 4 + bc; break;
	case M_ABSLX: c = 5; break;
	case M_DPI: c = 5; break;
	case M_DPIL: c = 6; break;
	case M_DPXI: c = 6; break;
	case M_DPIY: c = write ? 6 : 5 + bc; break;
	case M_DPILY: c = 6; break;
	case M_SR: c = 4; break;
	case M_SRIY: c = 7; break;
	}
	if (!is8)
		c++;				// 16 bit data takes a cycle more
	if (dpmode(mode) && (rD & 0xff))
		c++;
	return c;
}

// the cycles of a read-modify-write
AI int cycles_rmw(const int mode, int is8)
{
	int c = 0;
	switch (mode) {
	case M_ACC: c = 2; break;
	case M_ABS: c = 6; break;
	case M_DP: c = 5; break;
	case M_DPX: c = 6; break;
	case M_ABSX: c = 7; break;
	}
	if ((mode != M_ACC) && !is8)
		c += 2;				// 16 bits: a read and a write more
	if (dpmode(mode) && (rD & 0xff))
		c++;
	return c;
}

// ---- ADC, SBC and the compares

enum { ALU_ADC, ALU_SBC, ALU_CMP };

static unsigned alu(int op, unsigned acc, unsigned m, int is8)
{
	unsigned mask = is8 ? 0xff : 0xffff;
	unsigned sign = is8 ? 0x80 : 0x8000;
	unsigned carry = (rP & FLAG_C) ? 1 : 0;
	unsigned opnd, sum, res;

	// subtraction adds the inverted operand; a compare subtracts with the carry set
	opnd = (op == ALU_ADC) ? m : (~m & mask);
	if (op == ALU_CMP)
		carry = 1;
	sum = acc + opnd + carry;
	res = sum & mask;
	if (op != ALU_CMP)			// the compares leave V alone
		setf(FLAG_V, ((acc ^ res) & ~(acc ^ opnd) & sign) != 0);

	if ((op == ALU_CMP) || !(rP & FLAG_D))
		setf(FLAG_C, sum > mask);
	else if (op == ALU_ADC) {
		// BCD add, digit by digit
		int nibbles = is8 ? 2 : 4, i;
		unsigned n, part;
		res = 0;
		for (i = 0; i < nibbles; i++) {
			n = ((acc >> (4 * i)) & 0x0f) + ((m >> (4 * i)) & 0x0f) + carry;
			if (i == nibbles - 1) {
				// V comes from the result before the top digit's decimal adjust
				part = res | ((n & 0x0f) << (4 * i));
				setf(FLAG_V, ((acc ^ part) & ~(acc ^ m) & sign) != 0);
			}
			if (n > 9)
				n += 6;
			carry = (n > 0x0f);
			res |= (n & 0x0f) << (4 * i);
		}
		setf(FLAG_C, carry);
	} else {
		// BCD subtract, digit by digit (V keeps its binary value)
		int nibbles = is8 ? 2 : 4, i, borrow = !carry;
		res = 0;
		for (i = 0; i < nibbles; i++) {
			int dn = (int)((acc >> (4 * i)) & 0x0f) - (int)((m >> (4 * i)) & 0x0f) - borrow;
			borrow = (dn < 0);
			if (borrow)
				dn -= 6;
			res |= ((unsigned)dn & 0x0f) << (4 * i);
		}
		setf(FLAG_C, !borrow);
	}
	nz(res, is8);
	return res;
}

// ---- the instruction groups

enum { O_ORA, O_AND, O_EOR, O_LDA, O_LDX, O_LDY, O_ADC, O_SBC, O_CMP, O_CPX, O_CPY, O_BIT };

// set the low byte (8 bit) or all of a register
AI void setreg(uint16_t *r, uint16_t v, int is8)
{
	if (is8) {
		*r = (*r & 0xff00) | (v & 0xff);
		nz8(v);
	} else {
		*r = v;
		nz16(v);
	}
}

// the instructions that read an operand
AI void op_read(const int mode, const int op)
{
	const int isx = (op == O_LDX) || (op == O_LDY) || (op == O_CPX) || (op == O_CPY);
	int is8 = isx ? x8() : m8();
	int bc = 0;
	uint16_t m, v;

	rPC++;
	if (mode == M_IMM) {
		m = fetch8();
		if (!is8)
			m |= fetch8() << 8;
	} else {
		uint32_t a = ea(mode, &bc);
		if (is8)
			m = rd(a);
		else
			m = wrapw(mode) ? rd16W(a) : rd16L(a);
	}
	v = is8 ? (rA & 0xff) : rA;
	switch (op) {
	case O_LDA: setreg(&rA, m, is8); break;
	case O_LDX: setreg(&rX, m, is8); break;
	case O_LDY: setreg(&rY, m, is8); break;
	case O_ORA: setreg(&rA, v | m, is8); break;
	case O_AND: setreg(&rA, v & m, is8); break;
	case O_EOR: setreg(&rA, v ^ m, is8); break;
	case O_ADC:
	case O_SBC: {
		uint16_t res = alu((op == O_ADC) ? ALU_ADC : ALU_SBC, v, m, is8);
		if (is8)
			rA = (rA & 0xff00) | (res & 0xff);
		else
			rA = res;
		break;
	}
	case O_CMP: alu(ALU_CMP, v, m, is8); break;
	case O_CPX: alu(ALU_CMP, is8 ? (rX & 0xff) : rX, m, is8); break;
	case O_CPY: alu(ALU_CMP, is8 ? (rY & 0xff) : rY, m, is8); break;
	case O_BIT:
		if (mode != M_IMM) {		// BIT #imm only sets Z
			setf(FLAG_V, (m & (is8 ? 0x40 : 0x4000)) != 0);
			setf(FLAG_N, (m & (is8 ? 0x80 : 0x8000)) != 0);
		}
		setf(FLAG_Z, (m & v) == 0);
		break;
	}
	cyc += cycles_rw(mode, 0, is8, bc);
}

enum { W_STA, W_STZ, W_STX, W_STY };

// the stores (they don't read the target)
AI void op_write(const int mode, const int w)
{
	int is8 = ((w == W_STX) || (w == W_STY)) ? x8() : m8();
	int bc = 0;
	uint32_t a;
	uint16_t v;

	rPC++;
	a = ea(mode, &bc);
	v = (w == W_STA) ? rA : (w == W_STX) ? rX : (w == W_STY) ? rY : 0;
	if (is8)
		wr(a, v & 0xff);
	else if (wrapw(mode))
		wr16W(a, v);
	else
		wr16L(a, v);
	cyc += cycles_rw(mode, 1, is8, bc);
}

enum { R_ASL, R_ROL, R_LSR, R_ROR, R_INC, R_DEC, R_TSB, R_TRB };

// read-modify-write: the accumulator or memory
AI void op_rmw(const int mode, const int op)
{
	int is8 = m8();
	unsigned msb = is8 ? 0x80 : 0x8000;
	unsigned mask = is8 ? 0xff : 0xffff;
	unsigned cin = (rP & FLAG_C) ? 1 : 0;
	unsigned v, r = 0;
	uint32_t a = 0;

	rPC++;
	if (mode == M_ACC)
		v = is8 ? (rA & 0xff) : rA;
	else {
		int bc;
		a = ea(mode, &bc);
		if (is8)
			v = rd(a);
		else
			v = wrapw(mode) ? rd16W(a) : rd16L(a);
	}
	switch (op) {
	case R_ASL: setf(FLAG_C, (v & msb) != 0); r = (v << 1) & mask; nz(r, is8); break;
	case R_ROL: setf(FLAG_C, (v & msb) != 0); r = ((v << 1) | cin) & mask; nz(r, is8); break;
	case R_LSR: setf(FLAG_C, (v & 1) != 0); r = v >> 1; nz(r, is8); break;
	case R_ROR: setf(FLAG_C, (v & 1) != 0); r = (v >> 1) | (cin ? msb : 0); nz(r, is8); break;
	case R_INC: r = (v + 1) & mask; nz(r, is8); break;
	case R_DEC: r = (v - 1) & mask; nz(r, is8); break;
	case R_TSB:
	case R_TRB: {
		unsigned acc = is8 ? (rA & 0xff) : rA;
		setf(FLAG_Z, (v & acc) == 0);
		r = (op == R_TSB) ? (v | acc) : (v & ~acc & mask);
		break;
	}
	}
	if (mode == M_ACC) {
		if (is8)
			rA = (rA & 0xff00) | (r & 0xff);
		else
			rA = r;
	} else if (is8)
		wr(a, r & 0xff);
	else if (wrapw(mode))
		wr16W(a, r);
	else
		wr16L(a, r);
	cyc += cycles_rmw(mode, is8);
}

// the conditional branches and BRA
AI void op_branch(int taken)
{
	int8_t off;
	rPC++;
	off = (int8_t)fetch8();
	cyc += 2;
	if (taken) {
		uint16_t old = rPC;
		rPC += off;
		cyc++;
		if (rE && ((old ^ rPC) & 0xff00))
			cyc++;			// a page crossing costs a cycle in emulation mode
	}
}

// pushes and pulls of the registers
AI void push_r(uint16_t v, int is8)
{
	if (is8) {
		push(v & 0xff);
		cyc += 3;
	} else {
		push16(v);
		cyc += 4;
	}
}

AI void pull_r(uint16_t *r, int is8)
{
	if (is8) {
		uint8_t v = pop();
		*r = (*r & 0xff00) | v;
		nz8(v);
		cyc += 4;
	} else {
		*r = pop16();
		nz16(*r);
		cyc += 5;
	}
}

// P changed: the 8 bit index registers lose their high bytes (emulation mode keeps M and X)
AI void p_changed(void)
{
	if (rE)
		rP |= 0x30;
	else if (rP & FLAG_X) {
		rX &= 0xff;
		rY &= 0xff;
	}
}

// ---- reset, interrupts, tracing

static void cpu_reset(void)
{
	rS = 0x01ff;
	rA = rX = rY = 0;	// cleared for determinism (the index high bytes must be 0 in emulation mode)
	rD = 0;
	rP = 0x34;		// I, and the unused and break bits
	rE = 1;
	rPC = mem[0xfffc] | (mem[0xfffd] << 8);
	rB = 0;
	rK = 0;
}

// the IRQ line is up and I is clear: push the return address and P, and go to the IRQ
// vector ($FFEE native, $FFFE emulation)
static void cpu_irq(void)
{
	if (!rE) {
		push(rK);
		push16(rPC);
		push(rP);
		rPC = mem[0xffee] | (mem[0xffef] << 8);
		cyc += 8;
	} else {
		push16(rPC);
		push(rP & ~0x10);	// the B flag clear: an IRQ, not a BRK
		rPC = mem[0xfffe] | (mem[0xffff] << 8);
		cyc += 7;
	}
	rP |= FLAG_I;
	rP &= ~FLAG_D;
	rK = 0;
}

// side effect free reads for the trace
static uint8_t peek(uint8_t bank, uint16_t address)
{
	return mem[(((uint32_t)bank << 16) | address) & MEMTOP];
}

static void show_trace(void)
{
	printf("A=%04X X=%04X Y=%04X S=%04X D=%04X P=%02X B=%02X e=%d cyc=%ld\n", rA, rX, rY, rS, rD, rP, rB, rE, cyc);
}

static void disass(void)
{
	printf("%02X/%04X: %02X %02X%02X%02X ", rK, rPC, peek(rK, rPC), peek(rK, rPC + 1), peek(rK, rPC + 2), peek(rK, rPC + 3));
}

// ---- one instruction

AI void execute(void)
{
	opc = rd(((uint32_t)rK << 16) | rPC);
	switch (opc) {
	case 0x01: op_read(M_DPXI, O_ORA); break;
	case 0x03: op_read(M_SR, O_ORA); break;
	case 0x04: op_rmw(M_DP, R_TSB); break;
	case 0x05: op_read(M_DP, O_ORA); break;
	case 0x06: op_rmw(M_DP, R_ASL); break;
	case 0x07: op_read(M_DPIL, O_ORA); break;
	case 0x09: op_read(M_IMM, O_ORA); break;
	case 0x0a: op_rmw(M_ACC, R_ASL); break;
	case 0x0c: op_rmw(M_ABS, R_TSB); break;
	case 0x0d: op_read(M_ABS, O_ORA); break;
	case 0x0e: op_rmw(M_ABS, R_ASL); break;
	case 0x0f: op_read(M_ABSL, O_ORA); break;
	case 0x11: op_read(M_DPIY, O_ORA); break;
	case 0x12: op_read(M_DPI, O_ORA); break;
	case 0x13: op_read(M_SRIY, O_ORA); break;
	case 0x14: op_rmw(M_DP, R_TRB); break;
	case 0x15: op_read(M_DPX, O_ORA); break;
	case 0x16: op_rmw(M_DPX, R_ASL); break;
	case 0x17: op_read(M_DPILY, O_ORA); break;
	case 0x19: op_read(M_ABSY, O_ORA); break;
	case 0x1a: op_rmw(M_ACC, R_INC); break;
	case 0x1c: op_rmw(M_ABS, R_TRB); break;
	case 0x1d: op_read(M_ABSX, O_ORA); break;
	case 0x1e: op_rmw(M_ABSX, R_ASL); break;
	case 0x1f: op_read(M_ABSLX, O_ORA); break;
	case 0x21: op_read(M_DPXI, O_AND); break;
	case 0x23: op_read(M_SR, O_AND); break;
	case 0x24: op_read(M_DP, O_BIT); break;
	case 0x25: op_read(M_DP, O_AND); break;
	case 0x26: op_rmw(M_DP, R_ROL); break;
	case 0x27: op_read(M_DPIL, O_AND); break;
	case 0x29: op_read(M_IMM, O_AND); break;
	case 0x2a: op_rmw(M_ACC, R_ROL); break;
	case 0x2c: op_read(M_ABS, O_BIT); break;
	case 0x2d: op_read(M_ABS, O_AND); break;
	case 0x2e: op_rmw(M_ABS, R_ROL); break;
	case 0x2f: op_read(M_ABSL, O_AND); break;
	case 0x31: op_read(M_DPIY, O_AND); break;
	case 0x32: op_read(M_DPI, O_AND); break;
	case 0x33: op_read(M_SRIY, O_AND); break;
	case 0x34: op_read(M_DPX, O_BIT); break;
	case 0x35: op_read(M_DPX, O_AND); break;
	case 0x36: op_rmw(M_DPX, R_ROL); break;
	case 0x37: op_read(M_DPILY, O_AND); break;
	case 0x39: op_read(M_ABSY, O_AND); break;
	case 0x3a: op_rmw(M_ACC, R_DEC); break;
	case 0x3c: op_read(M_ABSX, O_BIT); break;
	case 0x3d: op_read(M_ABSX, O_AND); break;
	case 0x3e: op_rmw(M_ABSX, R_ROL); break;
	case 0x3f: op_read(M_ABSLX, O_AND); break;
	case 0x41: op_read(M_DPXI, O_EOR); break;
	case 0x43: op_read(M_SR, O_EOR); break;
	case 0x45: op_read(M_DP, O_EOR); break;
	case 0x46: op_rmw(M_DP, R_LSR); break;
	case 0x47: op_read(M_DPIL, O_EOR); break;
	case 0x49: op_read(M_IMM, O_EOR); break;
	case 0x4a: op_rmw(M_ACC, R_LSR); break;
	case 0x4d: op_read(M_ABS, O_EOR); break;
	case 0x4e: op_rmw(M_ABS, R_LSR); break;
	case 0x4f: op_read(M_ABSL, O_EOR); break;
	case 0x51: op_read(M_DPIY, O_EOR); break;
	case 0x52: op_read(M_DPI, O_EOR); break;
	case 0x53: op_read(M_SRIY, O_EOR); break;
	case 0x55: op_read(M_DPX, O_EOR); break;
	case 0x56: op_rmw(M_DPX, R_LSR); break;
	case 0x57: op_read(M_DPILY, O_EOR); break;
	case 0x59: op_read(M_ABSY, O_EOR); break;
	case 0x5d: op_read(M_ABSX, O_EOR); break;
	case 0x5e: op_rmw(M_ABSX, R_LSR); break;
	case 0x5f: op_read(M_ABSLX, O_EOR); break;
	case 0x61: op_read(M_DPXI, O_ADC); break;
	case 0x63: op_read(M_SR, O_ADC); break;
	case 0x64: op_write(M_DP, W_STZ); break;
	case 0x65: op_read(M_DP, O_ADC); break;
	case 0x66: op_rmw(M_DP, R_ROR); break;
	case 0x67: op_read(M_DPIL, O_ADC); break;
	case 0x69: op_read(M_IMM, O_ADC); break;
	case 0x6a: op_rmw(M_ACC, R_ROR); break;
	case 0x6d: op_read(M_ABS, O_ADC); break;
	case 0x6e: op_rmw(M_ABS, R_ROR); break;
	case 0x6f: op_read(M_ABSL, O_ADC); break;
	case 0x71: op_read(M_DPIY, O_ADC); break;
	case 0x72: op_read(M_DPI, O_ADC); break;
	case 0x73: op_read(M_SRIY, O_ADC); break;
	case 0x74: op_write(M_DPX, W_STZ); break;
	case 0x75: op_read(M_DPX, O_ADC); break;
	case 0x76: op_rmw(M_DPX, R_ROR); break;
	case 0x77: op_read(M_DPILY, O_ADC); break;
	case 0x79: op_read(M_ABSY, O_ADC); break;
	case 0x7d: op_read(M_ABSX, O_ADC); break;
	case 0x7e: op_rmw(M_ABSX, R_ROR); break;
	case 0x7f: op_read(M_ABSLX, O_ADC); break;
	case 0x81: op_write(M_DPXI, W_STA); break;
	case 0x83: op_write(M_SR, W_STA); break;
	case 0x84: op_write(M_DP, W_STY); break;
	case 0x85: op_write(M_DP, W_STA); break;
	case 0x86: op_write(M_DP, W_STX); break;
	case 0x87: op_write(M_DPIL, W_STA); break;
	case 0x89: op_read(M_IMM, O_BIT); break;
	case 0x8c: op_write(M_ABS, W_STY); break;
	case 0x8d: op_write(M_ABS, W_STA); break;
	case 0x8e: op_write(M_ABS, W_STX); break;
	case 0x8f: op_write(M_ABSL, W_STA); break;
	case 0x91: op_write(M_DPIY, W_STA); break;
	case 0x92: op_write(M_DPI, W_STA); break;
	case 0x93: op_write(M_SRIY, W_STA); break;
	case 0x94: op_write(M_DPX, W_STY); break;
	case 0x95: op_write(M_DPX, W_STA); break;
	case 0x96: op_write(M_DPY, W_STX); break;
	case 0x97: op_write(M_DPILY, W_STA); break;
	case 0x99: op_write(M_ABSY, W_STA); break;
	case 0x9c: op_write(M_ABS, W_STZ); break;
	case 0x9d: op_write(M_ABSX, W_STA); break;
	case 0x9e: op_write(M_ABSX, W_STZ); break;
	case 0x9f: op_write(M_ABSLX, W_STA); break;
	case 0xa0: op_read(M_IMM, O_LDY); break;
	case 0xa1: op_read(M_DPXI, O_LDA); break;
	case 0xa2: op_read(M_IMM, O_LDX); break;
	case 0xa3: op_read(M_SR, O_LDA); break;
	case 0xa4: op_read(M_DP, O_LDY); break;
	case 0xa5: op_read(M_DP, O_LDA); break;
	case 0xa6: op_read(M_DP, O_LDX); break;
	case 0xa7: op_read(M_DPIL, O_LDA); break;
	case 0xa9: op_read(M_IMM, O_LDA); break;
	case 0xac: op_read(M_ABS, O_LDY); break;
	case 0xad: op_read(M_ABS, O_LDA); break;
	case 0xae: op_read(M_ABS, O_LDX); break;
	case 0xaf: op_read(M_ABSL, O_LDA); break;
	case 0xb1: op_read(M_DPIY, O_LDA); break;
	case 0xb2: op_read(M_DPI, O_LDA); break;
	case 0xb3: op_read(M_SRIY, O_LDA); break;
	case 0xb4: op_read(M_DPX, O_LDY); break;
	case 0xb5: op_read(M_DPX, O_LDA); break;
	case 0xb6: op_read(M_DPY, O_LDX); break;
	case 0xb7: op_read(M_DPILY, O_LDA); break;
	case 0xb9: op_read(M_ABSY, O_LDA); break;
	case 0xbc: op_read(M_ABSX, O_LDY); break;
	case 0xbd: op_read(M_ABSX, O_LDA); break;
	case 0xbe: op_read(M_ABSY, O_LDX); break;
	case 0xbf: op_read(M_ABSLX, O_LDA); break;
	case 0xc0: op_read(M_IMM, O_CPY); break;
	case 0xc1: op_read(M_DPXI, O_CMP); break;
	case 0xc3: op_read(M_SR, O_CMP); break;
	case 0xc4: op_read(M_DP, O_CPY); break;
	case 0xc5: op_read(M_DP, O_CMP); break;
	case 0xc6: op_rmw(M_DP, R_DEC); break;
	case 0xc7: op_read(M_DPIL, O_CMP); break;
	case 0xc9: op_read(M_IMM, O_CMP); break;
	case 0xcc: op_read(M_ABS, O_CPY); break;
	case 0xcd: op_read(M_ABS, O_CMP); break;
	case 0xce: op_rmw(M_ABS, R_DEC); break;
	case 0xcf: op_read(M_ABSL, O_CMP); break;
	case 0xd1: op_read(M_DPIY, O_CMP); break;
	case 0xd2: op_read(M_DPI, O_CMP); break;
	case 0xd3: op_read(M_SRIY, O_CMP); break;
	case 0xd5: op_read(M_DPX, O_CMP); break;
	case 0xd6: op_rmw(M_DPX, R_DEC); break;
	case 0xd7: op_read(M_DPILY, O_CMP); break;
	case 0xd9: op_read(M_ABSY, O_CMP); break;
	case 0xdd: op_read(M_ABSX, O_CMP); break;
	case 0xde: op_rmw(M_ABSX, R_DEC); break;
	case 0xdf: op_read(M_ABSLX, O_CMP); break;
	case 0xe0: op_read(M_IMM, O_CPX); break;
	case 0xe1: op_read(M_DPXI, O_SBC); break;
	case 0xe3: op_read(M_SR, O_SBC); break;
	case 0xe4: op_read(M_DP, O_CPX); break;
	case 0xe5: op_read(M_DP, O_SBC); break;
	case 0xe6: op_rmw(M_DP, R_INC); break;
	case 0xe7: op_read(M_DPIL, O_SBC); break;
	case 0xe9: op_read(M_IMM, O_SBC); break;
	case 0xec: op_read(M_ABS, O_CPX); break;
	case 0xed: op_read(M_ABS, O_SBC); break;
	case 0xee: op_rmw(M_ABS, R_INC); break;
	case 0xef: op_read(M_ABSL, O_SBC); break;
	case 0xf1: op_read(M_DPIY, O_SBC); break;
	case 0xf2: op_read(M_DPI, O_SBC); break;
	case 0xf3: op_read(M_SRIY, O_SBC); break;
	case 0xf5: op_read(M_DPX, O_SBC); break;
	case 0xf6: op_rmw(M_DPX, R_INC); break;
	case 0xf7: op_read(M_DPILY, O_SBC); break;
	case 0xf9: op_read(M_ABSY, O_SBC); break;
	case 0xfd: op_read(M_ABSX, O_SBC); break;
	case 0xfe: op_rmw(M_ABSX, R_INC); break;
	case 0xff: op_read(M_ABSLX, O_SBC); break;

	// BRK and STP stop the CPU
	case 0x00:
	case 0xdb:
		halt = 1;
		rPC++;
		cyc += 3;
		break;

	// COP isn't implemented: a one byte NOP
	case 0x02:
		rPC++;
		cyc += 2;
		break;

	// WDM: a two byte NOP
	case 0x42:
		rPC += 2;
		cyc += 2;
		break;

	case 0xea:	// NOP
		rPC++;
		cyc += 2;
		break;

	// the flags
	case 0x18: rP &= ~FLAG_C; rPC++; cyc += 2; break;	// CLC
	case 0x38: rP |= FLAG_C; rPC++; cyc += 2; break;	// SEC
	case 0x58: rP &= ~FLAG_I; rPC++; cyc += 2; break;	// CLI
	case 0x78: rP |= FLAG_I; rPC++; cyc += 2; break;	// SEI
	case 0xb8: rP &= ~FLAG_V; rPC++; cyc += 2; break;	// CLV
	case 0xd8: rP &= ~FLAG_D; rPC++; cyc += 2; break;	// CLD
	case 0xf8: rP |= FLAG_D; rPC++; cyc += 2; break;	// SED

	case 0xc2:	// REP #imm
		rPC++;
		rP &= ~fetch8();
		if (rE)
			rP |= 0x30;	// M and X can't be cleared in emulation mode
		cyc += 3;
		break;
	case 0xe2:	// SEP #imm
		rPC++;
		rP |= fetch8();
		if (!rE && (rP & FLAG_X)) {
			rX &= 0xff;
			rY &= 0xff;
		}
		cyc += 3;
		break;
	case 0xfb: {	// XCE
		uint8_t c = rP & FLAG_C;
		if (rE)
			rP |= FLAG_C;
		else
			rP &= ~FLAG_C;
		rE = c;
		if (rE) {
			rP |= 0x30;
			rS = (rS & 0xff) | 0x0100;
			rX &= 0xff;
			rY &= 0xff;
		}
		rPC++;
		cyc += 2;
		break;
	}

	// the pushes
	case 0x48: rPC++; push_r(rA, m8()); break;	// PHA
	case 0xda: rPC++; push_r(rX, x8()); break;	// PHX
	case 0x5a: rPC++; push_r(rY, x8()); break;	// PHY
	case 0x08: rPC++; push_r(rP, 1); break;		// PHP
	case 0x8b: rPC++; push_r(rB, 1); break;		// PHB
	case 0x4b: rPC++; push_r(rK, 1); break;		// PHK
	case 0x0b: rPC++; push_r(rD, 0); break;		// PHD

	// the pulls
	case 0x68: rPC++; pull_r(&rA, m8()); break;	// PLA
	case 0xfa: rPC++; pull_r(&rX, x8()); break;	// PLX
	case 0x7a: rPC++; pull_r(&rY, x8()); break;	// PLY
	case 0x2b: rPC++; pull_r(&rD, 0); break;	// PLD
	case 0xab: {	// PLB
		uint16_t t = 0;
		rPC++;
		pull_r(&t, 1);
		rB = t & 0xff;
		break;
	}
	case 0x28:	// PLP
		rPC++;
		rP = pop();
		p_changed();
		cyc += 4;
		break;

	// the transfers
	case 0xaa: rPC++; setreg(&rX, rA, x8()); cyc += 2; break;	// TAX
	case 0xa8: rPC++; setreg(&rY, rA, x8()); cyc += 2; break;	// TAY
	case 0xba: rPC++; setreg(&rX, rS, x8()); cyc += 2; break;	// TSX
	case 0x9b: rPC++; setreg(&rY, rX, x8()); cyc += 2; break;	// TXY
	case 0xbb: rPC++; setreg(&rX, rY, x8()); cyc += 2; break;	// TYX
	case 0x8a: rPC++; setreg(&rA, rX, m8()); cyc += 2; break;	// TXA
	case 0x98: rPC++; setreg(&rA, rY, m8()); cyc += 2; break;	// TYA
	case 0x9a:	// TXS (no flags; in emulation mode S stays in page 1)
		rPC++;
		rS = rE ? ((rS & 0xff00) | (rX & 0xff)) : rX;
		cyc += 2;
		break;
	case 0x1b:	// TCS
		rPC++;
		rS = rE ? ((rS & 0xff00) | (rA & 0xff)) : rA;
		cyc += 2;
		break;
	case 0x5b: rPC++; rD = rA; nz16(rD); cyc += 2; break;	// TCD
	case 0x7b: rPC++; rA = rD; nz16(rA); cyc += 2; break;	// TDC
	case 0x3b: rPC++; rA = rS; nz16(rA); cyc += 2; break;	// TSC
	case 0xeb:	// XBA
		rPC++;
		rA = (rA << 8) | (rA >> 8);
		nz8(rA & 0xff);
		cyc += 3;
		break;

	// INX INY DEX DEY
	case 0xe8: rPC++; setreg(&rX, rX + 1, x8()); cyc += 2; break;
	case 0xc8: rPC++; setreg(&rY, rY + 1, x8()); cyc += 2; break;
	case 0xca: rPC++; setreg(&rX, rX - 1, x8()); cyc += 2; break;
	case 0x88: rPC++; setreg(&rY, rY - 1, x8()); cyc += 2; break;

	// the branches
	case 0x80: op_branch(1); break;				// BRA
	case 0x90: op_branch(!(rP & FLAG_C)); break;		// BCC
	case 0xb0: op_branch(rP & FLAG_C); break;		// BCS
	case 0xd0: op_branch(!(rP & FLAG_Z)); break;		// BNE
	case 0xf0: op_branch(rP & FLAG_Z); break;		// BEQ
	case 0x50: op_branch(!(rP & FLAG_V)); break;		// BVC
	case 0x70: op_branch(rP & FLAG_V); break;		// BVS
	case 0x10: op_branch(!(rP & FLAG_N)); break;		// BPL
	case 0x30: op_branch(rP & FLAG_N); break;		// BMI
	case 0x82: {	// BRL
		uint16_t off;
		rPC++;
		off = fetch16();
		rPC += off;
		cyc += 4;
		break;
	}
	case 0x62: {	// PER
		uint16_t off;
		rPC++;
		off = fetch16();
		push16(rPC + off);
		cyc += 6;
		break;
	}

	// the jumps and calls
	case 0x4c:	// JMP $abs
		rPC++;
		rPC = fetch16();
		cyc += 3;
		break;
	case 0x5c: {	// JML $abslong
		uint16_t w;
		rPC++;
		w = fetch16();
		rK = fetch8();
		rPC = w;
		cyc += 4;
		break;
	}
	case 0x20: {	// JSR $abs
		uint16_t w;
		rPC++;
		w = fetch16();
		push16(rPC - 1);
		rPC = w;
		cyc += 6;
		break;
	}
	case 0x22: {	// JSL $abslong
		uint16_t w;
		uint8_t bk;
		rPC++;
		w = fetch16();
		bk = fetch8();
		push(rK);
		push16(rPC - 1);
		rK = bk;
		rPC = w;
		cyc += 8;
		break;
	}
	case 0x6c: {	// JMP ($abs): the pointer is in bank 0
		uint16_t p, lo;
		rPC++;
		p = fetch16();
		lo = rd(p);
		rPC = lo | (rd((uint16_t)(p + 1)) << 8);
		cyc += 5;
		break;
	}
	case 0x7c:	// JMP ($abs,X): the pointer is in the program bank
	case 0xfc: {	// JSR ($abs,X)
		uint16_t p, lo, w;
		rPC++;
		p = fetch16() + rX;
		lo = rd(((uint32_t)rK << 16) | p);
		w = lo | (rd(((uint32_t)rK << 16) | (uint16_t)(p + 1)) << 8);
		if (opc == 0xfc) {
			push16(rPC - 1);
			cyc += 8;
		} else
			cyc += 6;
		rPC = w;
		break;
	}
	case 0xdc: {	// JML [$abs]: the pointer is in bank 0
		uint16_t p, lo, hi;
		rPC++;
		p = fetch16();
		lo = rd(p);
		hi = rd((uint16_t)(p + 1));
		rK = rd((uint16_t)(p + 2));
		rPC = lo | (hi << 8);
		cyc += 6;
		break;
	}
	case 0x60:	// RTS
		rPC = pop16() + 1;
		cyc += 6;
		break;
	case 0x6b:	// RTL
		rPC = pop16() + 1;
		rK = pop();
		cyc += 6;
		break;
	case 0x40:	// RTI
		rP = pop();
		p_changed();
		rPC = pop16();
		cyc += 6;
		if (!rE) {
			rK = pop();
			cyc += 1;
		}
		break;

	case 0xf4:	// PEA $abs
		rPC++;
		push16(fetch16());
		cyc += 5;
		break;
	case 0xd4: {	// PEI (dp): pushes the 16 bits at the direct page address
		uint8_t o;
		uint16_t t;
		rPC++;
		o = fetch8();
		t = o + rD;
		push16(rd16W(t));
		cyc += 6;
		if (rD & 0xff)
			cyc++;
		break;
	}

	case 0xcb:	// WAI: stop until the IRQ line is up (then take it, or with I set, go on)
		rPC++;
		cyc += 3;
		if (!g_mem_irq_line)
			waiting = 1;
		break;

	// MVN ($54) and MVP ($44): the opcode, the destination bank, the source bank. Each time
	// it runs it moves one byte, from the source bank at X to the destination bank at Y, and
	// counts C (all 16 bits) down; MVN then steps X and Y up, MVP down. PC stays on the
	// instruction until C has gone past 0. The data bank is left as the destination bank.
	case 0x44:
	case 0x54: {
		uint8_t dstbk = rd(((uint32_t)rK << 16) | (uint16_t)(rPC + 1));
		uint8_t srcbk = rd(((uint32_t)rK << 16) | (uint16_t)(rPC + 2));
		int delta = (opc == 0x54) ? 1 : -1;
		wr(((uint32_t)dstbk << 16) | rY, rd(((uint32_t)srcbk << 16) | rX));
		rB = dstbk;
		if (x8()) {
			rX = (rX & 0xff00) | ((rX + delta) & 0xff);
			rY = (rY & 0xff00) | ((rY + delta) & 0xff);
		} else {
			rX += delta;
			rY += delta;
		}
		rA--;
		if (rA == 0xffff)
			rPC += 3;
		cyc += 7;
		break;
	}
	}
}

// ---- the interface

// one step: an instruction, the interrupt, or a cycle of waiting (WAI)
AI void one_step(void)
{
	if (halt)
		return;			// STP/BRK stopped the processor
	if (waiting) {
		if (!g_mem_irq_line) {
			cyc += 3;
			return;		// WAI: still waiting
		}
		waiting = 0;		// (with interrupts disabled it just goes on)
	}
	if (g_mem_irq_line && !(rP & FLAG_I)) {
		cpu_irq();
		return;
	}
	if (traceflag) {
		disass();
		execute();
		show_trace();
	} else
		execute();
}

int engine_65816_run(int a_steps)
{
	int i;
	for (i = 0; i < a_steps; ++i)
		one_step();
	return a_steps;
}

void engine_65816_step()
{
	one_step();
}

void engine_65816_reset()
{
	cpu_reset();
	waiting = 0;
	halt = 0;		// a reset starts a stopped CPU again
}

int engine_65816_init(unsigned char *a_memory, int a_traceflag)
{
	cyc = 0;
	halt = 0;
	traceflag = a_traceflag;
	mem = a_memory;
	engine_65816_reset();
	return 0;
}

long engine_65816_cycle_count()
{
	return cyc;
}

int engine_65816_halted()
{
	if (waiting && !g_mem_irq_line)
		return 1;		// WAI: nothing to do until an interrupt
	return halt;
}

void engine_65816_get_regs(engine_65816_regs *a_r)
{
	a_r->a = rA; a_r->x = rX; a_r->y = rY; a_r->s = rS; a_r->d = rD; a_r->pc = rPC;
	a_r->p = rP; a_r->b = rB; a_r->k = rK; a_r->e = rE;
	a_r->halted = halt; a_r->waiting = waiting;
	a_r->cycles = cyc;
}

void engine_65816_set_regs(const engine_65816_regs *a_r)
{
	rA = a_r->a; rX = a_r->x; rY = a_r->y; rS = a_r->s; rD = a_r->d; rPC = a_r->pc;
	rP = a_r->p; rB = a_r->b; rK = a_r->k; rE = a_r->e ? 1 : 0;
	halt = a_r->halted; waiting = a_r->waiting;
	cyc = a_r->cycles;
}
