// 65816_engine.c - the 65816 CPU.
//
// It does exactly what the old engine (legacy/65816_engine.c) did: the same instructions,
// the same cycle counts, the same reads and the same writes in the same order, the same
// quirks (BRK stops the CPU as STP does, COP is a one byte NOP, WDM a two byte one, MVN and
// MVP move a byte each time they run). The one difference: a reset starts a stopped CPU
// again. It's built for speed:
//   - threaded dispatch: each instruction is a label in run(), with its addressing mode
//     and operation folded in at compile time (op_read, op_write, op_rmw and ea are
//     inlined with constant arguments), and each ends with its own copy of the dispatch
//     (DISPATCH), which the host's branch predictor handles far better than one switch
//   - run() works on a local copy of the state, so the compiler can keep registers in
//     host registers; engine_65816_run(n) runs a batch of steps in one call
//   - N and Z are kept lazily (zf, nf): an instruction stores its result, and the flags
//     are worked out only when something reads them (a branch, PHP, an interrupt, REP/SEP)
//   - memory that's plain RAM is read and written directly; only the memory windows and
//     the soft switch shadow ($6000-$E3FF), the ROM ($E400-$FFFF) and the I/O page and
//     above go through the memory driver, as they must
// Build with -DE65816_HOOKED to send every access through mem_driver_read/mem_driver_write
// (the lockstep tests do, to compare it with the old engine access by access).
// test/e65816 (make e65816test) runs it against the old engine on random code.

#include <stdint.h>
#include "65816_engine.h"

#define AI static inline __attribute__((always_inline))

// registers
// the CPU's state. engine_65816_run works on a local copy of it (c), so the compiler can keep
// the registers in host registers for the whole batch; g holds it between calls
typedef struct {
	uint16_t A, X, Y, S, D, PC;	// C (B:A), X, Y, S, D, PC
	uint8_t P, B, K, E;		// P, the data bank, the program bank, the emulation bit
	uint16_t zf;			// Z and N, kept lazily: Z is zf == 0, N is bit 7 of nf (P's N
	uint8_t nf;			// and Z bits are stale; getp and setp make the whole P)
	uint8_t opc;			// the opcode running
	long cyc;			// cycles
	int halt;			// STP or BRK has stopped the CPU
	int waiting;			// WAI: waiting for the IRQ line
} cpu_t;
static cpu_t g;

static uint8_t *mem = 0;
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
AI uint8_t fetch8(cpu_t *c)
{
	uint8_t v = rd(((uint32_t)c->K << 16) | c->PC);
	c->PC++;
	return v;
}

AI uint16_t fetch16(cpu_t *c)
{
	uint16_t lo = fetch8(c);
	return lo | (fetch8(c) << 8);
}

// the stack (in emulation mode it stays in page 1)
AI void push(cpu_t *c, uint8_t v)
{
	wr(c->S, v);
	c->S--;
	if (c->E && (c->S == 0x00ff))
		c->S = 0x01ff;
}

AI void push16(cpu_t *c, uint16_t v)
{
	push(c, v >> 8);
	push(c, v & 0xff);
}

AI uint8_t pop(cpu_t *c)
{
	c->S++;
	if (c->E && (c->S == 0x0200))
		c->S = 0x0100;
	return rd(c->S);
}

AI uint16_t pop16(cpu_t *c)
{
	uint16_t lo = pop(c);
	return lo | (pop(c) << 8);
}

// ---- flags and widths

AI int m8(cpu_t *c) { return c->E || (c->P & FLAG_M); }	// emulation mode is always 8 bit
AI int x8(cpu_t *c) { return c->E || (c->P & FLAG_X); }

AI void setf(cpu_t *c, const uint8_t mask, int cond)
{
	if (mask == FLAG_Z)
		c->zf = !cond;
	else if (mask == FLAG_N)
		c->nf = cond ? 0x80 : 0;
	else if (cond)
		c->P |= mask;
	else
		c->P &= (uint8_t)~mask;
}

// the whole of P, and setting it
AI uint8_t getp(const cpu_t *c)
{
	return (c->P & (uint8_t)~(FLAG_N | FLAG_Z)) | (c->nf & 0x80) | (c->zf ? 0 : FLAG_Z);
}

AI void setp(cpu_t *c, uint8_t v)
{
	c->P = v;
	c->nf = v;
	c->zf = !(v & FLAG_Z);
}

AI void nz8(cpu_t *c, uint8_t v)
{
	c->nf = v;
	c->zf = v;
}

AI void nz16(cpu_t *c, uint16_t v)
{
	c->nf = v >> 8;
	c->zf = v;
}

AI void nz(cpu_t *c, uint16_t v, int is8)
{
	if (is8)
		nz8(c, (uint8_t)v);
	else
		nz16(c, v);
}

// e=1 and DL=0: direct page addressing wraps within the page
AI int dpwrap(cpu_t *c) { return c->E && !(c->D & 0xff); }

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
AI uint16_t dpnext(cpu_t *c, uint16_t t)
{
	if (dpwrap(c))
		return (t & 0xff00) | ((t + 1) & 0xff);
	return t + 1;
}

// base + the index register (only its low byte when the index registers are 8 bit), within
// 24 bits; *bc: the page (or bank) changed
AI uint32_t indexed(cpu_t *c, uint32_t base, uint16_t idx, int *bc)
{
	uint32_t ea;
	if (x8(c))
		idx &= 0xff;
	ea = (base + idx) & 0xffffff;
	*bc = (base & 0xffff00) != (ea & 0xffff00);
	return ea;
}

// the effective address of the operand (its operand bytes follow PC)
AI uint32_t ea(cpu_t *c, const int mode, int *bc)
{
	uint16_t w, t;
	uint8_t o, lo, hi;
	uint32_t base;

	switch (mode) {
	case M_ABS:
		w = fetch16(c);
		return ((uint32_t)c->B << 16) | w;
	case M_ABSL:
		w = fetch16(c);
		return ((uint32_t)fetch8(c) << 16) | w;
	case M_ABSX:
		w = fetch16(c);
		return indexed(c, ((uint32_t)c->B << 16) | w, c->X, bc);
	case M_ABSY:
		w = fetch16(c);
		return indexed(c, ((uint32_t)c->B << 16) | w, c->Y, bc);
	case M_ABSLX:
		w = fetch16(c);
		base = ((uint32_t)fetch8(c) << 16) | w;
		return indexed(c, base, c->X, bc);
	case M_DP:
		o = fetch8(c);
		return (uint16_t)(o + c->D);
	case M_DPX:
	case M_DPY: {
		uint16_t i = (mode == M_DPX) ? c->X : c->Y;
		o = fetch8(c);
		t = o + c->D;
		if (dpwrap(c))
			t = (t & 0xff00) | ((t + i) & 0xff);	// an 8 bit offset wraps within the page
		else if (c->E || (c->P & FLAG_X))
			t += i & 0xff;			// an 8 bit index spans pages
		else
			t += i;				// a 16 bit index wraps within bank 0
		return t;
	}
	case M_DPXI:
		o = fetch8(c);
		t = o + c->D;
		if (dpwrap(c))
			t = (t & 0xff00) | ((t + c->X) & 0xff);
		else if (c->E)
			t += c->X & 0xff;
		else
			t += c->X;
		lo = rd(t);
		t = dpnext(c, t);
		hi = rd(t);
		return ((uint32_t)c->B << 16) | ((uint16_t)hi << 8) | lo;
	case M_DPI:
	case M_DPIL:
	case M_DPIY:
	case M_DPILY:
		o = fetch8(c);
		t = o + c->D;
		lo = rd(t);
		t = dpnext(c, t);
		hi = rd(t);
		if ((mode == M_DPI) || (mode == M_DPIY))
			base = (uint32_t)c->B << 16;
		else {
			t = dpnext(c, t);
			base = (uint32_t)rd(t) << 16;
		}
		base |= ((uint16_t)hi << 8) | lo;
		if ((mode == M_DPIY) || (mode == M_DPILY))
			return indexed(c, base, c->Y, bc);
		return base;
	case M_SR:
		o = fetch8(c);
		return (uint16_t)(o + c->S);
	case M_SRIY:
		o = fetch8(c);
		t = o + c->S;
		lo = rd(t);
		hi = rd((uint16_t)(t + 1));
		return indexed(c, ((uint32_t)c->B << 16) | ((uint16_t)hi << 8) | lo, c->Y, bc);
	}
	return 0;
}

// the cycles of a read or a write
AI int cycles_rw(cpu_t *c, const int mode, const int write, int is8, int bc)
{
	int n = 0;
	switch (mode) {
	case M_IMM: n = 2; break;
	case M_ABS: n = 4; break;
	case M_ABSL: n = 5; break;
	case M_DP: n = 3; break;
	case M_DPX: case M_DPY: n = 4; break;
	case M_ABSX: case M_ABSY: n = write ? 5 : 4 + bc; break;
	case M_ABSLX: n = 5; break;
	case M_DPI: n = 5; break;
	case M_DPIL: n = 6; break;
	case M_DPXI: n = 6; break;
	case M_DPIY: n = write ? 6 : 5 + bc; break;
	case M_DPILY: n = 6; break;
	case M_SR: n = 4; break;
	case M_SRIY: n = 7; break;
	}
	if (!is8)
		n++;				// 16 bit data takes a cycle more
	if (dpmode(mode) && (c->D & 0xff))
		n++;
	return n;
}

// the cycles of a read-modify-write
AI int cycles_rmw(cpu_t *c, const int mode, int is8)
{
	int n = 0;
	switch (mode) {
	case M_ACC: n = 2; break;
	case M_ABS: n = 6; break;
	case M_DP: n = 5; break;
	case M_DPX: n = 6; break;
	case M_ABSX: n = 7; break;
	}
	if ((mode != M_ACC) && !is8)
		n += 2;				// 16 bits: a read and a write more
	if (dpmode(mode) && (c->D & 0xff))
		n++;
	return n;
}

// ---- ADC, SBC and the compares

enum { ALU_ADC, ALU_SBC, ALU_CMP };

// BCD ADC and SBC (decimal mode): the result, with the new P in bits 16-23
static unsigned alu_bcd(int op, unsigned acc, unsigned m, int is8, uint8_t p)
{
	unsigned sign = is8 ? 0x80 : 0x8000;
	unsigned carry = (p & FLAG_C) ? 1 : 0;
	int nibbles = is8 ? 2 : 4, i;
	unsigned res = 0;
	unsigned mask = is8 ? 0xff : 0xffff;
	unsigned opnd = (op == ALU_ADC) ? m : (~m & mask);
	unsigned bin = (acc + opnd + carry) & mask;

	// V first from the binary result (SBC keeps it)
	if (((acc ^ bin) & ~(acc ^ opnd) & sign) != 0)
		p |= FLAG_V;
	else
		p &= ~FLAG_V;
	if (op == ALU_ADC) {
		// BCD add, digit by digit
		unsigned n, part;
		for (i = 0; i < nibbles; i++) {
			n = ((acc >> (4 * i)) & 0x0f) + ((m >> (4 * i)) & 0x0f) + carry;
			if (i == nibbles - 1) {
				// V comes from the result before the top digit's decimal adjust
				part = res | ((n & 0x0f) << (4 * i));
				if (((acc ^ part) & ~(acc ^ m) & sign) != 0)
					p |= FLAG_V;
				else
					p &= ~FLAG_V;
			}
			if (n > 9)
				n += 6;
			carry = (n > 0x0f);
			res |= (n & 0x0f) << (4 * i);
		}
		if (carry)
			p |= FLAG_C;
		else
			p &= ~FLAG_C;
	} else {
		// BCD subtract, digit by digit (V keeps its binary value)
		int borrow = !carry;
		for (i = 0; i < nibbles; i++) {
			int dn = (int)((acc >> (4 * i)) & 0x0f) - (int)((m >> (4 * i)) & 0x0f) - borrow;
			borrow = (dn < 0);
			if (borrow)
				dn -= 6;
			res |= ((unsigned)dn & 0x0f) << (4 * i);
		}
		if (!borrow)
			p |= FLAG_C;
		else
			p &= ~FLAG_C;
	}
	return res | ((unsigned)p << 16);
}

AI unsigned alu(cpu_t *c, int op, unsigned acc, unsigned m, int is8)
{
	unsigned mask = is8 ? 0xff : 0xffff;
	unsigned sign = is8 ? 0x80 : 0x8000;
	unsigned carry = (c->P & FLAG_C) ? 1 : 0;
	unsigned opnd, sum, res;

	if ((op != ALU_CMP) && (c->P & FLAG_D)) {
		unsigned r = alu_bcd(op, acc, m, is8, c->P);
		c->P = r >> 16;		// (N and Z: nz below)
		res = r & 0xffff;
		nz(c, res, is8);
		return res;
	}
	// subtraction adds the inverted operand; a compare subtracts with the carry set
	opnd = (op == ALU_ADC) ? m : (~m & mask);
	if (op == ALU_CMP)
		carry = 1;
	sum = acc + opnd + carry;
	res = sum & mask;
	if (op != ALU_CMP)			// the compares leave V alone
		setf(c, FLAG_V, ((acc ^ res) & ~(acc ^ opnd) & sign) != 0);
	setf(c, FLAG_C, sum > mask);
	nz(c, res, is8);
	return res;
}

// ---- the instruction groups

enum { O_ORA, O_AND, O_EOR, O_LDA, O_LDX, O_LDY, O_ADC, O_SBC, O_CMP, O_CPX, O_CPY, O_BIT };

// set the low byte (8 bit) or all of a register
AI void setreg(cpu_t *c, uint16_t *r, uint16_t v, int is8)
{
	if (is8) {
		*r = (*r & 0xff00) | (v & 0xff);
		nz8(c, v);
	} else {
		*r = v;
		nz16(c, v);
	}
}

// the instructions that read an operand
AI void op_read(cpu_t *c, const int mode, const int op)
{
	const int isx = (op == O_LDX) || (op == O_LDY) || (op == O_CPX) || (op == O_CPY);
	int is8 = isx ? x8(c) : m8(c);
	int bc = 0;
	uint16_t m, v;

	c->PC++;
	if (mode == M_IMM) {
		m = fetch8(c);
		if (!is8)
			m |= fetch8(c) << 8;
	} else {
		uint32_t a = ea(c, mode, &bc);
		if (is8)
			m = rd(a);
		else
			m = wrapw(mode) ? rd16W(a) : rd16L(a);
	}
	v = is8 ? (c->A & 0xff) : c->A;
	switch (op) {
	case O_LDA: setreg(c, &c->A, m, is8); break;
	case O_LDX: setreg(c, &c->X, m, is8); break;
	case O_LDY: setreg(c, &c->Y, m, is8); break;
	case O_ORA: setreg(c, &c->A, v | m, is8); break;
	case O_AND: setreg(c, &c->A, v & m, is8); break;
	case O_EOR: setreg(c, &c->A, v ^ m, is8); break;
	case O_ADC:
	case O_SBC: {
		uint16_t res = alu(c, (op == O_ADC) ? ALU_ADC : ALU_SBC, v, m, is8);
		if (is8)
			c->A = (c->A & 0xff00) | (res & 0xff);
		else
			c->A = res;
		break;
	}
	case O_CMP: alu(c, ALU_CMP, v, m, is8); break;
	case O_CPX: alu(c, ALU_CMP, is8 ? (c->X & 0xff) : c->X, m, is8); break;
	case O_CPY: alu(c, ALU_CMP, is8 ? (c->Y & 0xff) : c->Y, m, is8); break;
	case O_BIT:
		if (mode != M_IMM) {		// BIT #imm only sets Z
			setf(c, FLAG_V, (m & (is8 ? 0x40 : 0x4000)) != 0);
			setf(c, FLAG_N, (m & (is8 ? 0x80 : 0x8000)) != 0);
		}
		setf(c, FLAG_Z, (m & v) == 0);
		break;
	}
	c->cyc += cycles_rw(c, mode, 0, is8, bc);
}

enum { W_STA, W_STZ, W_STX, W_STY };

// the stores (they don't read the target)
AI void op_write(cpu_t *c, const int mode, const int w)
{
	int is8 = ((w == W_STX) || (w == W_STY)) ? x8(c) : m8(c);
	int bc = 0;
	uint32_t a;
	uint16_t v;

	c->PC++;
	a = ea(c, mode, &bc);
	v = (w == W_STA) ? c->A : (w == W_STX) ? c->X : (w == W_STY) ? c->Y : 0;
	if (is8)
		wr(a, v & 0xff);
	else if (wrapw(mode))
		wr16W(a, v);
	else
		wr16L(a, v);
	c->cyc += cycles_rw(c, mode, 1, is8, bc);
}

enum { R_ASL, R_ROL, R_LSR, R_ROR, R_INC, R_DEC, R_TSB, R_TRB };

// read-modify-write: the accumulator or memory
AI void op_rmw(cpu_t *c, const int mode, const int op)
{
	int is8 = m8(c);
	unsigned msb = is8 ? 0x80 : 0x8000;
	unsigned mask = is8 ? 0xff : 0xffff;
	unsigned cin = (c->P & FLAG_C) ? 1 : 0;
	unsigned v, r = 0;
	uint32_t a = 0;

	c->PC++;
	if (mode == M_ACC)
		v = is8 ? (c->A & 0xff) : c->A;
	else {
		int bc;
		a = ea(c, mode, &bc);
		if (is8)
			v = rd(a);
		else
			v = wrapw(mode) ? rd16W(a) : rd16L(a);
	}
	switch (op) {
	case R_ASL: setf(c, FLAG_C, (v & msb) != 0); r = (v << 1) & mask; nz(c, r, is8); break;
	case R_ROL: setf(c, FLAG_C, (v & msb) != 0); r = ((v << 1) | cin) & mask; nz(c, r, is8); break;
	case R_LSR: setf(c, FLAG_C, (v & 1) != 0); r = v >> 1; nz(c, r, is8); break;
	case R_ROR: setf(c, FLAG_C, (v & 1) != 0); r = (v >> 1) | (cin ? msb : 0); nz(c, r, is8); break;
	case R_INC: r = (v + 1) & mask; nz(c, r, is8); break;
	case R_DEC: r = (v - 1) & mask; nz(c, r, is8); break;
	case R_TSB:
	case R_TRB: {
		unsigned acc = is8 ? (c->A & 0xff) : c->A;
		setf(c, FLAG_Z, (v & acc) == 0);
		r = (op == R_TSB) ? (v | acc) : (v & ~acc & mask);
		break;
	}
	}
	if (mode == M_ACC) {
		if (is8)
			c->A = (c->A & 0xff00) | (r & 0xff);
		else
			c->A = r;
	} else if (is8)
		wr(a, r & 0xff);
	else if (wrapw(mode))
		wr16W(a, r);
	else
		wr16L(a, r);
	c->cyc += cycles_rmw(c, mode, is8);
}

// the conditional branches and BRA
AI void op_branch(cpu_t *c, int taken)
{
	int8_t off;
	c->PC++;
	off = (int8_t)fetch8(c);
	c->cyc += 2;
	if (taken) {
		uint16_t old = c->PC;
		c->PC += off;
		c->cyc++;
		if (c->E && ((old ^ c->PC) & 0xff00))
			c->cyc++;			// a page crossing costs a cycle in emulation mode
	}
}

// pushes and pulls of the registers
AI void push_r(cpu_t *c, uint16_t v, int is8)
{
	if (is8) {
		push(c, v & 0xff);
		c->cyc += 3;
	} else {
		push16(c, v);
		c->cyc += 4;
	}
}

AI void pull_r(cpu_t *c, uint16_t *r, int is8)
{
	if (is8) {
		uint8_t v = pop(c);
		*r = (*r & 0xff00) | v;
		nz8(c, v);
		c->cyc += 4;
	} else {
		*r = pop16(c);
		nz16(c, *r);
		c->cyc += 5;
	}
}

// P changed: the 8 bit index registers lose their high bytes (emulation mode keeps M and X)
AI void p_changed(cpu_t *c)
{
	if (c->E)
		c->P |= 0x30;
	else if (c->P & FLAG_X) {
		c->X &= 0xff;
		c->Y &= 0xff;
	}
}

// ---- reset, interrupts, tracing

static void cpu_reset(cpu_t *c)
{
	c->S = 0x01ff;
	c->A = c->X = c->Y = 0;	// cleared for determinism (the index high bytes must be 0 in emulation mode)
	c->D = 0;
	setp(c, 0x34);		// I, and the unused and break bits
	c->E = 1;
	c->PC = mem[0xfffc] | (mem[0xfffd] << 8);
	c->B = 0;
	c->K = 0;
}

// the IRQ line is up and I is clear: push the return address and P, and go to the IRQ
// vector ($FFEE native, $FFFE emulation)
AI void cpu_irq(cpu_t *c)
{
	if (!c->E) {
		push(c, c->K);
		push16(c, c->PC);
		push(c, getp(c));
		c->PC = mem[0xffee] | (mem[0xffef] << 8);
		c->cyc += 8;
	} else {
		push16(c, c->PC);
		push(c, getp(c) & ~0x10);	// the B flag clear: an IRQ, not a BRK
		c->PC = mem[0xfffe] | (mem[0xffff] << 8);
		c->cyc += 7;
	}
	c->P |= FLAG_I;
	c->P &= ~FLAG_D;
	c->K = 0;
}

// side effect free reads for the trace
static uint8_t peek(uint8_t bank, uint16_t address)
{
	return mem[(((uint32_t)bank << 16) | address) & MEMTOP];
}

static void show_trace(void)
{
	cpu_t *c = &g;
	printf("A=%04X X=%04X Y=%04X S=%04X D=%04X P=%02X B=%02X e=%d cyc=%ld\n", c->A, c->X, c->Y, c->S, c->D, getp(c), c->B, c->E, c->cyc);
}

static void disass(void)
{
	cpu_t *c = &g;
	printf("%02X/%04X: %02X %02X%02X%02X ", c->K, c->PC, peek(c->K, c->PC), peek(c->K, c->PC + 1), peek(c->K, c->PC + 2), peek(c->K, c->PC + 3));
}

// ---- the core

// Each instruction is a label, and each ends with its own copy of the dispatch (DISPATCH:
// count the step, make the checks a step starts with, fetch the next opcode and jump to it).
// The host predicts those many jumps far better than one switch's. The state is a local copy
// of g, so the compiler can keep the registers in host registers.
#define CHECK_AND_GO do { \
		if (__builtin_expect(c->halt | c->waiting | g_mem_irq_line | traceflag, 0)) \
			goto slow; \
		c->opc = rd(((uint32_t)c->K << 16) | c->PC); \
		goto *tbl[c->opc]; \
	} while (0)
#define DISPATCH do { if (__builtin_expect(--left == 0, 0)) goto done; CHECK_AND_GO; } while (0)

static void run(int left)
{
	static void *const tbl[256] = {
		&&L_00, &&L_01, &&L_02, &&L_03, &&L_04, &&L_05, &&L_06, &&L_07,
		&&L_08, &&L_09, &&L_0a, &&L_0b, &&L_0c, &&L_0d, &&L_0e, &&L_0f,
		&&L_10, &&L_11, &&L_12, &&L_13, &&L_14, &&L_15, &&L_16, &&L_17,
		&&L_18, &&L_19, &&L_1a, &&L_1b, &&L_1c, &&L_1d, &&L_1e, &&L_1f,
		&&L_20, &&L_21, &&L_22, &&L_23, &&L_24, &&L_25, &&L_26, &&L_27,
		&&L_28, &&L_29, &&L_2a, &&L_2b, &&L_2c, &&L_2d, &&L_2e, &&L_2f,
		&&L_30, &&L_31, &&L_32, &&L_33, &&L_34, &&L_35, &&L_36, &&L_37,
		&&L_38, &&L_39, &&L_3a, &&L_3b, &&L_3c, &&L_3d, &&L_3e, &&L_3f,
		&&L_40, &&L_41, &&L_42, &&L_43, &&L_44, &&L_45, &&L_46, &&L_47,
		&&L_48, &&L_49, &&L_4a, &&L_4b, &&L_4c, &&L_4d, &&L_4e, &&L_4f,
		&&L_50, &&L_51, &&L_52, &&L_53, &&L_54, &&L_55, &&L_56, &&L_57,
		&&L_58, &&L_59, &&L_5a, &&L_5b, &&L_5c, &&L_5d, &&L_5e, &&L_5f,
		&&L_60, &&L_61, &&L_62, &&L_63, &&L_64, &&L_65, &&L_66, &&L_67,
		&&L_68, &&L_69, &&L_6a, &&L_6b, &&L_6c, &&L_6d, &&L_6e, &&L_6f,
		&&L_70, &&L_71, &&L_72, &&L_73, &&L_74, &&L_75, &&L_76, &&L_77,
		&&L_78, &&L_79, &&L_7a, &&L_7b, &&L_7c, &&L_7d, &&L_7e, &&L_7f,
		&&L_80, &&L_81, &&L_82, &&L_83, &&L_84, &&L_85, &&L_86, &&L_87,
		&&L_88, &&L_89, &&L_8a, &&L_8b, &&L_8c, &&L_8d, &&L_8e, &&L_8f,
		&&L_90, &&L_91, &&L_92, &&L_93, &&L_94, &&L_95, &&L_96, &&L_97,
		&&L_98, &&L_99, &&L_9a, &&L_9b, &&L_9c, &&L_9d, &&L_9e, &&L_9f,
		&&L_a0, &&L_a1, &&L_a2, &&L_a3, &&L_a4, &&L_a5, &&L_a6, &&L_a7,
		&&L_a8, &&L_a9, &&L_aa, &&L_ab, &&L_ac, &&L_ad, &&L_ae, &&L_af,
		&&L_b0, &&L_b1, &&L_b2, &&L_b3, &&L_b4, &&L_b5, &&L_b6, &&L_b7,
		&&L_b8, &&L_b9, &&L_ba, &&L_bb, &&L_bc, &&L_bd, &&L_be, &&L_bf,
		&&L_c0, &&L_c1, &&L_c2, &&L_c3, &&L_c4, &&L_c5, &&L_c6, &&L_c7,
		&&L_c8, &&L_c9, &&L_ca, &&L_cb, &&L_cc, &&L_cd, &&L_ce, &&L_cf,
		&&L_d0, &&L_d1, &&L_d2, &&L_d3, &&L_d4, &&L_d5, &&L_d6, &&L_d7,
		&&L_d8, &&L_d9, &&L_da, &&L_db, &&L_dc, &&L_dd, &&L_de, &&L_df,
		&&L_e0, &&L_e1, &&L_e2, &&L_e3, &&L_e4, &&L_e5, &&L_e6, &&L_e7,
		&&L_e8, &&L_e9, &&L_ea, &&L_eb, &&L_ec, &&L_ed, &&L_ee, &&L_ef,
		&&L_f0, &&L_f1, &&L_f2, &&L_f3, &&L_f4, &&L_f5, &&L_f6, &&L_f7,
		&&L_f8, &&L_f9, &&L_fa, &&L_fb, &&L_fc, &&L_fd, &&L_fe, &&L_ff
	};
	cpu_t l = g;
	cpu_t *c = &l;
	int traced = 0;		// the trace has shown an instruction whose registers it hasn't

	if (left <= 0)
		return;
	CHECK_AND_GO;

slow:	// the start of a step, the slow way
	if (traced) {
		g = l;
		show_trace();
		traced = 0;
	}
	if (c->halt)
		goto done;		// STP/BRK stopped the processor: the other steps do nothing
	if (c->waiting) {
		if (!g_mem_irq_line) {
			c->cyc += 3;	// WAI: still waiting
			DISPATCH;
		}
		c->waiting = 0;		// (with interrupts disabled it just goes on)
	}
	if (g_mem_irq_line && !(c->P & FLAG_I)) {
		cpu_irq(c);
		DISPATCH;
	}
	if (traceflag) {
		g = l;
		disass();
		traced = 1;
	}
	c->opc = rd(((uint32_t)c->K << 16) | c->PC);
	goto *tbl[c->opc];

	L_01: op_read(c, M_DPXI, O_ORA); DISPATCH;
	L_03: op_read(c, M_SR, O_ORA); DISPATCH;
	L_04: op_rmw(c, M_DP, R_TSB); DISPATCH;
	L_05: op_read(c, M_DP, O_ORA); DISPATCH;
	L_06: op_rmw(c, M_DP, R_ASL); DISPATCH;
	L_07: op_read(c, M_DPIL, O_ORA); DISPATCH;
	L_09: op_read(c, M_IMM, O_ORA); DISPATCH;
	L_0a: op_rmw(c, M_ACC, R_ASL); DISPATCH;
	L_0c: op_rmw(c, M_ABS, R_TSB); DISPATCH;
	L_0d: op_read(c, M_ABS, O_ORA); DISPATCH;
	L_0e: op_rmw(c, M_ABS, R_ASL); DISPATCH;
	L_0f: op_read(c, M_ABSL, O_ORA); DISPATCH;
	L_11: op_read(c, M_DPIY, O_ORA); DISPATCH;
	L_12: op_read(c, M_DPI, O_ORA); DISPATCH;
	L_13: op_read(c, M_SRIY, O_ORA); DISPATCH;
	L_14: op_rmw(c, M_DP, R_TRB); DISPATCH;
	L_15: op_read(c, M_DPX, O_ORA); DISPATCH;
	L_16: op_rmw(c, M_DPX, R_ASL); DISPATCH;
	L_17: op_read(c, M_DPILY, O_ORA); DISPATCH;
	L_19: op_read(c, M_ABSY, O_ORA); DISPATCH;
	L_1a: op_rmw(c, M_ACC, R_INC); DISPATCH;
	L_1c: op_rmw(c, M_ABS, R_TRB); DISPATCH;
	L_1d: op_read(c, M_ABSX, O_ORA); DISPATCH;
	L_1e: op_rmw(c, M_ABSX, R_ASL); DISPATCH;
	L_1f: op_read(c, M_ABSLX, O_ORA); DISPATCH;
	L_21: op_read(c, M_DPXI, O_AND); DISPATCH;
	L_23: op_read(c, M_SR, O_AND); DISPATCH;
	L_24: op_read(c, M_DP, O_BIT); DISPATCH;
	L_25: op_read(c, M_DP, O_AND); DISPATCH;
	L_26: op_rmw(c, M_DP, R_ROL); DISPATCH;
	L_27: op_read(c, M_DPIL, O_AND); DISPATCH;
	L_29: op_read(c, M_IMM, O_AND); DISPATCH;
	L_2a: op_rmw(c, M_ACC, R_ROL); DISPATCH;
	L_2c: op_read(c, M_ABS, O_BIT); DISPATCH;
	L_2d: op_read(c, M_ABS, O_AND); DISPATCH;
	L_2e: op_rmw(c, M_ABS, R_ROL); DISPATCH;
	L_2f: op_read(c, M_ABSL, O_AND); DISPATCH;
	L_31: op_read(c, M_DPIY, O_AND); DISPATCH;
	L_32: op_read(c, M_DPI, O_AND); DISPATCH;
	L_33: op_read(c, M_SRIY, O_AND); DISPATCH;
	L_34: op_read(c, M_DPX, O_BIT); DISPATCH;
	L_35: op_read(c, M_DPX, O_AND); DISPATCH;
	L_36: op_rmw(c, M_DPX, R_ROL); DISPATCH;
	L_37: op_read(c, M_DPILY, O_AND); DISPATCH;
	L_39: op_read(c, M_ABSY, O_AND); DISPATCH;
	L_3a: op_rmw(c, M_ACC, R_DEC); DISPATCH;
	L_3c: op_read(c, M_ABSX, O_BIT); DISPATCH;
	L_3d: op_read(c, M_ABSX, O_AND); DISPATCH;
	L_3e: op_rmw(c, M_ABSX, R_ROL); DISPATCH;
	L_3f: op_read(c, M_ABSLX, O_AND); DISPATCH;
	L_41: op_read(c, M_DPXI, O_EOR); DISPATCH;
	L_43: op_read(c, M_SR, O_EOR); DISPATCH;
	L_45: op_read(c, M_DP, O_EOR); DISPATCH;
	L_46: op_rmw(c, M_DP, R_LSR); DISPATCH;
	L_47: op_read(c, M_DPIL, O_EOR); DISPATCH;
	L_49: op_read(c, M_IMM, O_EOR); DISPATCH;
	L_4a: op_rmw(c, M_ACC, R_LSR); DISPATCH;
	L_4d: op_read(c, M_ABS, O_EOR); DISPATCH;
	L_4e: op_rmw(c, M_ABS, R_LSR); DISPATCH;
	L_4f: op_read(c, M_ABSL, O_EOR); DISPATCH;
	L_51: op_read(c, M_DPIY, O_EOR); DISPATCH;
	L_52: op_read(c, M_DPI, O_EOR); DISPATCH;
	L_53: op_read(c, M_SRIY, O_EOR); DISPATCH;
	L_55: op_read(c, M_DPX, O_EOR); DISPATCH;
	L_56: op_rmw(c, M_DPX, R_LSR); DISPATCH;
	L_57: op_read(c, M_DPILY, O_EOR); DISPATCH;
	L_59: op_read(c, M_ABSY, O_EOR); DISPATCH;
	L_5d: op_read(c, M_ABSX, O_EOR); DISPATCH;
	L_5e: op_rmw(c, M_ABSX, R_LSR); DISPATCH;
	L_5f: op_read(c, M_ABSLX, O_EOR); DISPATCH;
	L_61: op_read(c, M_DPXI, O_ADC); DISPATCH;
	L_63: op_read(c, M_SR, O_ADC); DISPATCH;
	L_64: op_write(c, M_DP, W_STZ); DISPATCH;
	L_65: op_read(c, M_DP, O_ADC); DISPATCH;
	L_66: op_rmw(c, M_DP, R_ROR); DISPATCH;
	L_67: op_read(c, M_DPIL, O_ADC); DISPATCH;
	L_69: op_read(c, M_IMM, O_ADC); DISPATCH;
	L_6a: op_rmw(c, M_ACC, R_ROR); DISPATCH;
	L_6d: op_read(c, M_ABS, O_ADC); DISPATCH;
	L_6e: op_rmw(c, M_ABS, R_ROR); DISPATCH;
	L_6f: op_read(c, M_ABSL, O_ADC); DISPATCH;
	L_71: op_read(c, M_DPIY, O_ADC); DISPATCH;
	L_72: op_read(c, M_DPI, O_ADC); DISPATCH;
	L_73: op_read(c, M_SRIY, O_ADC); DISPATCH;
	L_74: op_write(c, M_DPX, W_STZ); DISPATCH;
	L_75: op_read(c, M_DPX, O_ADC); DISPATCH;
	L_76: op_rmw(c, M_DPX, R_ROR); DISPATCH;
	L_77: op_read(c, M_DPILY, O_ADC); DISPATCH;
	L_79: op_read(c, M_ABSY, O_ADC); DISPATCH;
	L_7d: op_read(c, M_ABSX, O_ADC); DISPATCH;
	L_7e: op_rmw(c, M_ABSX, R_ROR); DISPATCH;
	L_7f: op_read(c, M_ABSLX, O_ADC); DISPATCH;
	L_81: op_write(c, M_DPXI, W_STA); DISPATCH;
	L_83: op_write(c, M_SR, W_STA); DISPATCH;
	L_84: op_write(c, M_DP, W_STY); DISPATCH;
	L_85: op_write(c, M_DP, W_STA); DISPATCH;
	L_86: op_write(c, M_DP, W_STX); DISPATCH;
	L_87: op_write(c, M_DPIL, W_STA); DISPATCH;
	L_89: op_read(c, M_IMM, O_BIT); DISPATCH;
	L_8c: op_write(c, M_ABS, W_STY); DISPATCH;
	L_8d: op_write(c, M_ABS, W_STA); DISPATCH;
	L_8e: op_write(c, M_ABS, W_STX); DISPATCH;
	L_8f: op_write(c, M_ABSL, W_STA); DISPATCH;
	L_91: op_write(c, M_DPIY, W_STA); DISPATCH;
	L_92: op_write(c, M_DPI, W_STA); DISPATCH;
	L_93: op_write(c, M_SRIY, W_STA); DISPATCH;
	L_94: op_write(c, M_DPX, W_STY); DISPATCH;
	L_95: op_write(c, M_DPX, W_STA); DISPATCH;
	L_96: op_write(c, M_DPY, W_STX); DISPATCH;
	L_97: op_write(c, M_DPILY, W_STA); DISPATCH;
	L_99: op_write(c, M_ABSY, W_STA); DISPATCH;
	L_9c: op_write(c, M_ABS, W_STZ); DISPATCH;
	L_9d: op_write(c, M_ABSX, W_STA); DISPATCH;
	L_9e: op_write(c, M_ABSX, W_STZ); DISPATCH;
	L_9f: op_write(c, M_ABSLX, W_STA); DISPATCH;
	L_a0: op_read(c, M_IMM, O_LDY); DISPATCH;
	L_a1: op_read(c, M_DPXI, O_LDA); DISPATCH;
	L_a2: op_read(c, M_IMM, O_LDX); DISPATCH;
	L_a3: op_read(c, M_SR, O_LDA); DISPATCH;
	L_a4: op_read(c, M_DP, O_LDY); DISPATCH;
	L_a5: op_read(c, M_DP, O_LDA); DISPATCH;
	L_a6: op_read(c, M_DP, O_LDX); DISPATCH;
	L_a7: op_read(c, M_DPIL, O_LDA); DISPATCH;
	L_a9: op_read(c, M_IMM, O_LDA); DISPATCH;
	L_ac: op_read(c, M_ABS, O_LDY); DISPATCH;
	L_ad: op_read(c, M_ABS, O_LDA); DISPATCH;
	L_ae: op_read(c, M_ABS, O_LDX); DISPATCH;
	L_af: op_read(c, M_ABSL, O_LDA); DISPATCH;
	L_b1: op_read(c, M_DPIY, O_LDA); DISPATCH;
	L_b2: op_read(c, M_DPI, O_LDA); DISPATCH;
	L_b3: op_read(c, M_SRIY, O_LDA); DISPATCH;
	L_b4: op_read(c, M_DPX, O_LDY); DISPATCH;
	L_b5: op_read(c, M_DPX, O_LDA); DISPATCH;
	L_b6: op_read(c, M_DPY, O_LDX); DISPATCH;
	L_b7: op_read(c, M_DPILY, O_LDA); DISPATCH;
	L_b9: op_read(c, M_ABSY, O_LDA); DISPATCH;
	L_bc: op_read(c, M_ABSX, O_LDY); DISPATCH;
	L_bd: op_read(c, M_ABSX, O_LDA); DISPATCH;
	L_be: op_read(c, M_ABSY, O_LDX); DISPATCH;
	L_bf: op_read(c, M_ABSLX, O_LDA); DISPATCH;
	L_c0: op_read(c, M_IMM, O_CPY); DISPATCH;
	L_c1: op_read(c, M_DPXI, O_CMP); DISPATCH;
	L_c3: op_read(c, M_SR, O_CMP); DISPATCH;
	L_c4: op_read(c, M_DP, O_CPY); DISPATCH;
	L_c5: op_read(c, M_DP, O_CMP); DISPATCH;
	L_c6: op_rmw(c, M_DP, R_DEC); DISPATCH;
	L_c7: op_read(c, M_DPIL, O_CMP); DISPATCH;
	L_c9: op_read(c, M_IMM, O_CMP); DISPATCH;
	L_cc: op_read(c, M_ABS, O_CPY); DISPATCH;
	L_cd: op_read(c, M_ABS, O_CMP); DISPATCH;
	L_ce: op_rmw(c, M_ABS, R_DEC); DISPATCH;
	L_cf: op_read(c, M_ABSL, O_CMP); DISPATCH;
	L_d1: op_read(c, M_DPIY, O_CMP); DISPATCH;
	L_d2: op_read(c, M_DPI, O_CMP); DISPATCH;
	L_d3: op_read(c, M_SRIY, O_CMP); DISPATCH;
	L_d5: op_read(c, M_DPX, O_CMP); DISPATCH;
	L_d6: op_rmw(c, M_DPX, R_DEC); DISPATCH;
	L_d7: op_read(c, M_DPILY, O_CMP); DISPATCH;
	L_d9: op_read(c, M_ABSY, O_CMP); DISPATCH;
	L_dd: op_read(c, M_ABSX, O_CMP); DISPATCH;
	L_de: op_rmw(c, M_ABSX, R_DEC); DISPATCH;
	L_df: op_read(c, M_ABSLX, O_CMP); DISPATCH;
	L_e0: op_read(c, M_IMM, O_CPX); DISPATCH;
	L_e1: op_read(c, M_DPXI, O_SBC); DISPATCH;
	L_e3: op_read(c, M_SR, O_SBC); DISPATCH;
	L_e4: op_read(c, M_DP, O_CPX); DISPATCH;
	L_e5: op_read(c, M_DP, O_SBC); DISPATCH;
	L_e6: op_rmw(c, M_DP, R_INC); DISPATCH;
	L_e7: op_read(c, M_DPIL, O_SBC); DISPATCH;
	L_e9: op_read(c, M_IMM, O_SBC); DISPATCH;
	L_ec: op_read(c, M_ABS, O_CPX); DISPATCH;
	L_ed: op_read(c, M_ABS, O_SBC); DISPATCH;
	L_ee: op_rmw(c, M_ABS, R_INC); DISPATCH;
	L_ef: op_read(c, M_ABSL, O_SBC); DISPATCH;
	L_f1: op_read(c, M_DPIY, O_SBC); DISPATCH;
	L_f2: op_read(c, M_DPI, O_SBC); DISPATCH;
	L_f3: op_read(c, M_SRIY, O_SBC); DISPATCH;
	L_f5: op_read(c, M_DPX, O_SBC); DISPATCH;
	L_f6: op_rmw(c, M_DPX, R_INC); DISPATCH;
	L_f7: op_read(c, M_DPILY, O_SBC); DISPATCH;
	L_f9: op_read(c, M_ABSY, O_SBC); DISPATCH;
	L_fd: op_read(c, M_ABSX, O_SBC); DISPATCH;
	L_fe: op_rmw(c, M_ABSX, R_INC); DISPATCH;
	L_ff: op_read(c, M_ABSLX, O_SBC); DISPATCH;

	// BRK and STP stop the CPU
	L_00:
	L_db:
		c->halt = 1;
		c->PC++;
		c->cyc += 3;
		DISPATCH;

	// COP isn't implemented: a one byte NOP
	L_02:
		c->PC++;
		c->cyc += 2;
		DISPATCH;

	// WDM: a two byte NOP
	L_42:
		c->PC += 2;
		c->cyc += 2;
		DISPATCH;

	L_ea:	// NOP
		c->PC++;
		c->cyc += 2;
		DISPATCH;

	// the flags
	L_18: c->P &= ~FLAG_C; c->PC++; c->cyc += 2; DISPATCH;	// CLC
	L_38: c->P |= FLAG_C; c->PC++; c->cyc += 2; DISPATCH;	// SEC
	L_58: c->P &= ~FLAG_I; c->PC++; c->cyc += 2; DISPATCH;	// CLI
	L_78: c->P |= FLAG_I; c->PC++; c->cyc += 2; DISPATCH;	// SEI
	L_b8: c->P &= ~FLAG_V; c->PC++; c->cyc += 2; DISPATCH;	// CLV
	L_d8: c->P &= ~FLAG_D; c->PC++; c->cyc += 2; DISPATCH;	// CLD
	L_f8: c->P |= FLAG_D; c->PC++; c->cyc += 2; DISPATCH;	// SED

	L_c2:	// REP #imm
		c->PC++;
		setp(c, getp(c) & ~fetch8(c));
		if (c->E)
			c->P |= 0x30;	// M and X can't be cleared in emulation mode
		c->cyc += 3;
		DISPATCH;
	L_e2:	// SEP #imm
		c->PC++;
		setp(c, getp(c) | fetch8(c));
		if (!c->E && (c->P & FLAG_X)) {
			c->X &= 0xff;
			c->Y &= 0xff;
		}
		c->cyc += 3;
		DISPATCH;
	L_fb: {	// XCE
		uint8_t carry = c->P & FLAG_C;
		if (c->E)
			c->P |= FLAG_C;
		else
			c->P &= ~FLAG_C;
		c->E = carry;
		if (c->E) {
			c->P |= 0x30;
			c->S = (c->S & 0xff) | 0x0100;
			c->X &= 0xff;
			c->Y &= 0xff;
		}
		c->PC++;
		c->cyc += 2;
		DISPATCH;
	}

	// the pushes
	L_48: c->PC++; push_r(c, c->A, m8(c)); DISPATCH;	// PHA
	L_da: c->PC++; push_r(c, c->X, x8(c)); DISPATCH;	// PHX
	L_5a: c->PC++; push_r(c, c->Y, x8(c)); DISPATCH;	// PHY
	L_08: c->PC++; push_r(c, getp(c), 1); DISPATCH;		// PHP
	L_8b: c->PC++; push_r(c, c->B, 1); DISPATCH;		// PHB
	L_4b: c->PC++; push_r(c, c->K, 1); DISPATCH;		// PHK
	L_0b: c->PC++; push_r(c, c->D, 0); DISPATCH;		// PHD

	// the pulls
	L_68: c->PC++; pull_r(c, &c->A, m8(c)); DISPATCH;	// PLA
	L_fa: c->PC++; pull_r(c, &c->X, x8(c)); DISPATCH;	// PLX
	L_7a: c->PC++; pull_r(c, &c->Y, x8(c)); DISPATCH;	// PLY
	L_2b: c->PC++; pull_r(c, &c->D, 0); DISPATCH;	// PLD
	L_ab: {	// PLB
		uint16_t t = 0;
		c->PC++;
		pull_r(c, &t, 1);
		c->B = t & 0xff;
		DISPATCH;
	}
	L_28:	// PLP
		c->PC++;
		setp(c, pop(c));
		p_changed(c);
		c->cyc += 4;
		DISPATCH;

	// the transfers
	L_aa: c->PC++; setreg(c, &c->X, c->A, x8(c)); c->cyc += 2; DISPATCH;	// TAX
	L_a8: c->PC++; setreg(c, &c->Y, c->A, x8(c)); c->cyc += 2; DISPATCH;	// TAY
	L_ba: c->PC++; setreg(c, &c->X, c->S, x8(c)); c->cyc += 2; DISPATCH;	// TSX
	L_9b: c->PC++; setreg(c, &c->Y, c->X, x8(c)); c->cyc += 2; DISPATCH;	// TXY
	L_bb: c->PC++; setreg(c, &c->X, c->Y, x8(c)); c->cyc += 2; DISPATCH;	// TYX
	L_8a: c->PC++; setreg(c, &c->A, c->X, m8(c)); c->cyc += 2; DISPATCH;	// TXA
	L_98: c->PC++; setreg(c, &c->A, c->Y, m8(c)); c->cyc += 2; DISPATCH;	// TYA
	L_9a:	// TXS (no flags; in emulation mode S stays in page 1)
		c->PC++;
		c->S = c->E ? ((c->S & 0xff00) | (c->X & 0xff)) : c->X;
		c->cyc += 2;
		DISPATCH;
	L_1b:	// TCS
		c->PC++;
		c->S = c->E ? ((c->S & 0xff00) | (c->A & 0xff)) : c->A;
		c->cyc += 2;
		DISPATCH;
	L_5b: c->PC++; c->D = c->A; nz16(c, c->D); c->cyc += 2; DISPATCH;	// TCD
	L_7b: c->PC++; c->A = c->D; nz16(c, c->A); c->cyc += 2; DISPATCH;	// TDC
	L_3b: c->PC++; c->A = c->S; nz16(c, c->A); c->cyc += 2; DISPATCH;	// TSC
	L_eb:	// XBA
		c->PC++;
		c->A = (c->A << 8) | (c->A >> 8);
		nz8(c, c->A & 0xff);
		c->cyc += 3;
		DISPATCH;

	// INX INY DEX DEY
	L_e8: c->PC++; setreg(c, &c->X, c->X + 1, x8(c)); c->cyc += 2; DISPATCH;
	L_c8: c->PC++; setreg(c, &c->Y, c->Y + 1, x8(c)); c->cyc += 2; DISPATCH;
	L_ca: c->PC++; setreg(c, &c->X, c->X - 1, x8(c)); c->cyc += 2; DISPATCH;
	L_88: c->PC++; setreg(c, &c->Y, c->Y - 1, x8(c)); c->cyc += 2; DISPATCH;

	// the branches
	L_80: op_branch(c, 1); DISPATCH;				// BRA
	L_90: op_branch(c, !(c->P & FLAG_C)); DISPATCH;		// BCC
	L_b0: op_branch(c, c->P & FLAG_C); DISPATCH;		// BCS
	L_d0: op_branch(c, c->zf != 0); DISPATCH;		// BNE
	L_f0: op_branch(c, c->zf == 0); DISPATCH;		// BEQ
	L_50: op_branch(c, !(c->P & FLAG_V)); DISPATCH;		// BVC
	L_70: op_branch(c, c->P & FLAG_V); DISPATCH;		// BVS
	L_10: op_branch(c, !(c->nf & 0x80)); DISPATCH;		// BPL
	L_30: op_branch(c, c->nf & 0x80); DISPATCH;		// BMI
	L_82: {	// BRL
		uint16_t off;
		c->PC++;
		off = fetch16(c);
		c->PC += off;
		c->cyc += 4;
		DISPATCH;
	}
	L_62: {	// PER
		uint16_t off;
		c->PC++;
		off = fetch16(c);
		push16(c, c->PC + off);
		c->cyc += 6;
		DISPATCH;
	}

	// the jumps and calls
	L_4c:	// JMP $abs
		c->PC++;
		c->PC = fetch16(c);
		c->cyc += 3;
		DISPATCH;
	L_5c: {	// JML $abslong
		uint16_t w;
		c->PC++;
		w = fetch16(c);
		c->K = fetch8(c);
		c->PC = w;
		c->cyc += 4;
		DISPATCH;
	}
	L_20: {	// JSR $abs
		uint16_t w;
		c->PC++;
		w = fetch16(c);
		push16(c, c->PC - 1);
		c->PC = w;
		c->cyc += 6;
		DISPATCH;
	}
	L_22: {	// JSL $abslong
		uint16_t w;
		uint8_t bk;
		c->PC++;
		w = fetch16(c);
		bk = fetch8(c);
		push(c, c->K);
		push16(c, c->PC - 1);
		c->K = bk;
		c->PC = w;
		c->cyc += 8;
		DISPATCH;
	}
	L_6c: {	// JMP ($abs): the pointer is in bank 0
		uint16_t p, lo;
		c->PC++;
		p = fetch16(c);
		lo = rd(p);
		c->PC = lo | (rd((uint16_t)(p + 1)) << 8);
		c->cyc += 5;
		DISPATCH;
	}
	L_7c:	// JMP ($abs,X): the pointer is in the program bank
	L_fc: {	// JSR ($abs,X)
		uint16_t p, lo, w;
		c->PC++;
		p = fetch16(c) + c->X;
		lo = rd(((uint32_t)c->K << 16) | p);
		w = lo | (rd(((uint32_t)c->K << 16) | (uint16_t)(p + 1)) << 8);
		if (c->opc == 0xfc) {
			push16(c, c->PC - 1);
			c->cyc += 8;
		} else
			c->cyc += 6;
		c->PC = w;
		DISPATCH;
	}
	L_dc: {	// JML [$abs]: the pointer is in bank 0
		uint16_t p, lo, hi;
		c->PC++;
		p = fetch16(c);
		lo = rd(p);
		hi = rd((uint16_t)(p + 1));
		c->K = rd((uint16_t)(p + 2));
		c->PC = lo | (hi << 8);
		c->cyc += 6;
		DISPATCH;
	}
	L_60:	// RTS
		c->PC = pop16(c) + 1;
		c->cyc += 6;
		DISPATCH;
	L_6b:	// RTL
		c->PC = pop16(c) + 1;
		c->K = pop(c);
		c->cyc += 6;
		DISPATCH;
	L_40:	// RTI
		setp(c, pop(c));
		p_changed(c);
		c->PC = pop16(c);
		c->cyc += 6;
		if (!c->E) {
			c->K = pop(c);
			c->cyc += 1;
		}
		DISPATCH;

	L_f4:	// PEA $abs
		c->PC++;
		push16(c, fetch16(c));
		c->cyc += 5;
		DISPATCH;
	L_d4: {	// PEI (dp): pushes the 16 bits at the direct page address
		uint8_t o;
		uint16_t t;
		c->PC++;
		o = fetch8(c);
		t = o + c->D;
		push16(c, rd16W(t));
		c->cyc += 6;
		if (c->D & 0xff)
			c->cyc++;
		DISPATCH;
	}

	L_cb:	// WAI: stop until the IRQ line is up (then take it, or with I set, go on)
		c->PC++;
		c->cyc += 3;
		if (!g_mem_irq_line)
			c->waiting = 1;
		DISPATCH;

	// MVN ($54) and MVP ($44): the opcode, the destination bank, the source bank. Each time
	// it runs it moves one byte, from the source bank at X to the destination bank at Y, and
	// counts C (all 16 bits) down; MVN then steps X and Y up, MVP down. PC stays on the
	// instruction until C has gone past 0. The data bank is left as the destination bank.
	L_44:
	L_54: {
		uint8_t dstbk = rd(((uint32_t)c->K << 16) | (uint16_t)(c->PC + 1));
		uint8_t srcbk = rd(((uint32_t)c->K << 16) | (uint16_t)(c->PC + 2));
		int delta = (c->opc == 0x54) ? 1 : -1;
		wr(((uint32_t)dstbk << 16) | c->Y, rd(((uint32_t)srcbk << 16) | c->X));
		c->B = dstbk;
		if (x8(c)) {
			c->X = (c->X & 0xff00) | ((c->X + delta) & 0xff);
			c->Y = (c->Y & 0xff00) | ((c->Y + delta) & 0xff);
		} else {
			c->X += delta;
			c->Y += delta;
		}
		c->A--;
		if (c->A == 0xffff)
			c->PC += 3;
		c->cyc += 7;
		DISPATCH;
	}
done:
	if (traced) {
		g = l;
		show_trace();
	}
	g = l;
}
#undef DISPATCH
#undef CHECK_AND_GO

// ---- the interface

// a batch of a_steps steps. A step is an instruction, the interrupt, or a cycle of waiting
// (WAI); a stopped CPU's steps do nothing.
int engine_65816_run(int a_steps)
{
	run(a_steps);
	return a_steps;
}

void engine_65816_step()
{
	run(1);
}

void engine_65816_reset()
{
	cpu_t *c = &g;
	cpu_reset(c);
	c->waiting = 0;
	c->halt = 0;		// a reset starts a stopped CPU again
}

int engine_65816_init(unsigned char *a_memory, int a_traceflag)
{
	cpu_t *c = &g;
	c->cyc = 0;
	c->halt = 0;
	traceflag = a_traceflag;
	mem = a_memory;
	engine_65816_reset();
	return 0;
}

long engine_65816_cycle_count()
{
	cpu_t *c = &g;
	return c->cyc;
}

int engine_65816_halted()
{
	cpu_t *c = &g;
	if (c->waiting && !g_mem_irq_line)
		return 1;		// WAI: nothing to do until an interrupt
	return c->halt;
}

void engine_65816_get_regs(engine_65816_regs *a_r)
{
	cpu_t *c = &g;
	a_r->a = c->A; a_r->x = c->X; a_r->y = c->Y; a_r->s = c->S; a_r->d = c->D; a_r->pc = c->PC;
	a_r->p = getp(c); a_r->b = c->B; a_r->k = c->K; a_r->e = c->E;
	a_r->halted = c->halt; a_r->waiting = c->waiting;
	a_r->cycles = c->cyc;
}

void engine_65816_set_regs(const engine_65816_regs *a_r)
{
	cpu_t *c = &g;
	c->A = a_r->a; c->X = a_r->x; c->Y = a_r->y; c->S = a_r->s; c->D = a_r->d; c->PC = a_r->pc;
	setp(c, a_r->p); c->B = a_r->b; c->K = a_r->k; c->E = a_r->e ? 1 : 0;
	c->halt = a_r->halted; c->waiting = a_r->waiting;
	c->cyc = a_r->cycles;
}
