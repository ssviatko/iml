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
