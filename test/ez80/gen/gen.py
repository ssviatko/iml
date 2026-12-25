#!/usr/bin/env python3
# gen.py OUT PRE POST: writes z80_engine.c: PRE (the header, memory access, flags), run() with
# a handler for every opcode of every group (generated here), then POST (the public interface).
#   python3 test/ez80/gen/gen.py z80_engine.c test/ez80/gen/pre.c test/ez80/gen/post.c
import sys

FC,FN,FP,FX,FH,FY,FZ,FS = 1,2,4,8,0x10,0x20,0x40,0x80

def g8(n, px, plain=False):
    if px and not plain and n in (4, 5):
        return '(uint8_t)(xy>>8)' if n == 4 else '(uint8_t)xy'
    return {0:'(uint8_t)(bc>>8)',1:'(uint8_t)bc',2:'(uint8_t)(de>>8)',3:'(uint8_t)de',
            4:'(uint8_t)(hl>>8)',5:'(uint8_t)hl',7:'a'}[n]

def s8(n, v, px, plain=False):
    if n == 7:
        return 'a=(uint8_t)(%s);' % v
    pr = {0:'bc',1:'bc',2:'de',3:'de',4:'hl',5:'hl'}[n]
    if px and not plain and n in (4, 5):
        pr = 'xy'
    if n % 2 == 0:
        return '%s=(uint16_t)((%s&0x00ff)|((uint8_t)(%s)<<8));' % (pr, pr, v)
    return '%s=(uint16_t)((%s&0xff00)|(uint8_t)(%s));' % (pr, pr, v)

def hlx(px):
    return 'xy' if px else 'hl'

def rp(p, px):
    return ['bc', 'de', hlx(px), 'sp'][p]

def mem_ea(px):
    if px:
        return 'ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); wz=ea; cyc+=8;'
    return 'ea=hl;'

COND = ['!(f&FZ)', '(f&FZ)', '!(f&FC)', '(f&FC)', '!(f&FP)', '(f&FP)', '!(f&FS)', '(f&FS)']

def alu(y, v):
    s = '{uint8_t v=%s; ' % v
    if y == 0: s += 'uint8_t t=fadd8(a,v,0); a=(uint8_t)(a+v); f=t;'
    elif y == 1: s += 'int c=f&FC; uint8_t t=fadd8(a,v,c); a=(uint8_t)(a+v+c); f=t;'
    elif y == 2: s += 'uint8_t t=fsub8(a,v,0); a=(uint8_t)(a-v); f=t;'
    elif y == 3: s += 'int c=f&FC; uint8_t t=fsub8(a,v,c); a=(uint8_t)(a-v-c); f=t;'
    elif y == 4: s += 'a&=v; f=szp_tab[a]|FH;'
    elif y == 5: s += 'a^=v; f=szp_tab[a];'
    elif y == 6: s += 'a|=v; f=szp_tab[a];'
    else: s += 'f=(uint8_t)((fsub8(a,v,0)&~(FX|FY))|(v&(FX|FY)));'
    return s + '}'

def main_op(op, px):
    x, y, z = op >> 6, (op >> 3) & 7, op & 7
    p, q = y >> 1, y & 1
    H = hlx(px)
    if x == 0:
        if z == 0:
            if y == 0: return 'cyc+=4;'
            if y == 1: return '{uint8_t t=a; a=a_; a_=t; t=f; f=f_; f_=t;} cyc+=4;'
            if y == 2: return ('{int8_t d=(int8_t)rd(M,pc++); bc=(uint16_t)(bc-0x100); if (bc>>8) {pc=(uint16_t)(pc+d); wz=pc; cyc+=13;} else cyc+=8;}')
            if y == 3: return '{int8_t d=(int8_t)rd(M,pc++); pc=(uint16_t)(pc+d); wz=pc; cyc+=12;}'
            return '{int8_t d=(int8_t)rd(M,pc++); if (%s) {pc=(uint16_t)(pc+d); wz=pc; cyc+=12;} else cyc+=7;}' % COND[y-4]
        if z == 1:
            if q == 0: return '%s=rd16(M,pc); pc+=2; cyc+=10;' % rp(p, px)
            return '{uint16_t v=%s; f=fadd16(f,%s,v); wz=(uint16_t)(%s+1); %s=(uint16_t)(%s+v);} cyc+=11;' % (rp(p, px), H, H, H, H)
        if z == 2:
            if p < 2:
                r = rp(p, px)
                if q == 0: return 'wr(M,%s,a); wz=(uint16_t)((a<<8)|((%s+1)&0xff)); cyc+=7;' % (r, r)
                return 'a=rd(M,%s); wz=(uint16_t)(%s+1); cyc+=7;' % (r, r)
            if p == 2:
                if q == 0: return '{uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); wr16(M,nn,%s);} cyc+=16;' % H
                return '{uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); %s=rd16(M,nn);} cyc+=16;' % H
            if q == 0: return '{uint16_t nn=rd16(M,pc); pc+=2; wr(M,nn,a); wz=(uint16_t)((a<<8)|((nn+1)&0xff));} cyc+=13;'
            return '{uint16_t nn=rd16(M,pc); pc+=2; a=rd(M,nn); wz=(uint16_t)(nn+1);} cyc+=13;'
        if z == 3:
            r = rp(p, px)
            return '%s=(uint16_t)(%s%s); cyc+=6;' % (r, r, '-1' if q else '+1')
        if z in (4, 5):
            fn = 'finc8' if z == 4 else 'fdec8'
            d = '+1' if z == 4 else '-1'
            if y == 6:
                return ('{uint16_t ea; %s uint8_t v=rd(M,ea); f=%s(f,v); wr(M,ea,(uint8_t)(v%s));} cyc+=11;' % (mem_ea(px), fn, d))
            return '{uint8_t v=%s; f=%s(f,v); %s} cyc+=4;' % (g8(y, px), fn, s8(y, 'v%s' % d, px))
        if z == 6:
            if y == 6:
                return '{uint16_t ea; %s wr(M,ea,rd(M,pc++));} cyc+=%d;' % (mem_ea(px), 7 if px else 10)
            return '%s cyc+=7;' % s8(y, 'rd(M,pc++)', px)
        if z == 7:
            c = ['{uint8_t t=a>>7; a=(uint8_t)((a<<1)|t); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);}',
                 '{uint8_t t=a&1; a=(uint8_t)((a>>1)|(t<<7)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);}',
                 '{uint8_t t=a>>7; a=(uint8_t)((a<<1)|(f&FC)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);}',
                 '{uint8_t t=a&1; a=(uint8_t)((a>>1)|((f&FC)<<7)); f=(uint8_t)((f&(FS|FZ|FP))|(a&(FY|FX))|t);}',
                 '{uint16_t t=daa(a,f); a=t>>8; f=(uint8_t)t;}',
                 'a=(uint8_t)~a; f=(uint8_t)((f&(FS|FZ|FP|FC))|FH|FN|(a&(FY|FX)));',
                 'f=(uint8_t)((f&(FS|FZ|FP))|FC|(a&(FY|FX)));',
                 'f=(uint8_t)((f&(FS|FZ|FP))|((f&FC)?FH:FC)|(a&(FY|FX)));'][y]
            return c + ' cyc+=4;'
    if x == 1:
        if y == 6 and z == 6:
            return None  # HALT
        if z == 6:
            return '{uint16_t ea; %s %s} cyc+=7;' % (mem_ea(px), s8(y, 'rd(M,ea)', px, True))
        if y == 6:
            return '{uint16_t ea; %s wr(M,ea,%s);} cyc+=7;' % (mem_ea(px), g8(z, px, True))
        if y == z and not (px and y in (4, 5)):
            return 'cyc+=4;'
        return '%s cyc+=4;' % s8(y, g8(z, px), px)
    if x == 2:
        if z == 6:
            return '{uint16_t ea; %s %s} cyc+=7;' % (mem_ea(px), alu(y, 'rd(M,ea)'))
        return '%s cyc+=4;' % alu(y, g8(z, px))
    # x == 3
    if z == 0:
        return 'if (%s) {pc=rd16(M,sp); sp+=2; wz=pc; cyc+=11;} else cyc+=5;' % COND[y]
    if z == 1:
        if q == 0:
            if p == 3: return '{uint16_t nn=rd16(M,sp); sp+=2; a=nn>>8; f=(uint8_t)nn;} cyc+=10;'
            return '%s=rd16(M,sp); sp+=2; cyc+=10;' % rp(p, px)
        if p == 0: return 'pc=rd16(M,sp); sp+=2; wz=pc; cyc+=10;'
        if p == 1: return '{uint16_t t; t=bc; bc=bc_; bc_=t; t=de; de=de_; de_=t; t=hl; hl=hl_; hl_=t;} cyc+=4;'
        if p == 2: return 'pc=%s; cyc+=4;' % H
        return 'sp=%s; cyc+=6;' % H
    if z == 2:
        return '{uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (%s) pc=nn;} cyc+=10;' % COND[y]
    if z == 3:
        if y == 0: return 'pc=rd16(M,pc); wz=pc; cyc+=10;'
        if y == 2: return '{uint8_t t=rd(M,pc++); z80_io_write(t,a); wz=(uint16_t)((a<<8)|((t+1)&0xff));} cyc+=11;'
        if y == 3: return '{uint8_t t=rd(M,pc++); wz=(uint16_t)(((a<<8)|t)+1); a=z80_io_read(t);} cyc+=11;'
        if y == 4: return '{uint16_t nn=rd16(M,sp); wr16(M,sp,%s); %s=nn; wz=nn;} cyc+=19;' % (H, H)
        if y == 5: return '{uint16_t t=hl; hl=de; de=t;} cyc+=4;'
        if y == 6: return 'iff1=iff2=0; cyc+=4;'
        if y == 7: return 'iff1=iff2=1; ei=2; cyc+=4;'
    if z == 4:
        return '{uint16_t nn=rd16(M,pc); pc+=2; wz=nn; if (%s) {PUSH16(pc); pc=nn; cyc+=17;} else cyc+=10;}' % COND[y]
    if z == 5:
        if q == 0:
            if p == 3: return 'PUSH16((uint16_t)((a<<8)|f)); cyc+=11;'
            return 'PUSH16(%s); cyc+=11;' % rp(p, px)
        if p == 0: return '{uint16_t nn=rd16(M,pc); pc+=2; wz=nn; PUSH16(pc); pc=nn;} cyc+=17;'
    if z == 6:
        return '%s cyc+=7;' % alu(y, 'rd(M,pc++)')
    if z == 7:
        return 'PUSH16(pc); pc=%d; wz=pc; cyc+=11;' % (y * 8)
    raise Exception('op %02x' % op)

def reg_plain(n):
    return g8(n, False)

def cb_op(op):
    x, y, z = op >> 6, (op >> 3) & 7, op & 7
    s = '{uint8_t v=%s; ' % ('rd(M,hl)' if z == 6 else reg_plain(z))
    if x == 0: s += '{uint16_t t=cbrot(%d,v,f); v=t>>8; f=(uint8_t)t;} ' % y
    elif x == 1: s += 'f=fbit(f,%d,v,%s); ' % (y, '(uint8_t)(wz>>8)' if z == 6 else 'v')
    elif x == 2: s += 'v&=(uint8_t)~(1<<%d); ' % y
    else: s += 'v|=(1<<%d); ' % y
    if x != 1:
        s += ('wr(M,hl,v); ' if z == 6 else s8(z, 'v', False) + ' ')
    s += '} cyc+=%d;' % ((12 if x == 1 else 15) if z == 6 else 8)
    return s

def ddcb_op(op):
    x, y, z = op >> 6, (op >> 3) & 7, op & 7
    s = '{uint8_t v=rd(M,ea); wz=ea; '
    if x == 0: s += '{uint16_t t=cbrot(%d,v,f); v=t>>8; f=(uint8_t)t;} ' % y
    elif x == 1: s += 'f=fbit(f,%d,v,(uint8_t)(ea>>8)); ' % y
    elif x == 2: s += 'v&=(uint8_t)~(1<<%d); ' % y
    else: s += 'v|=(1<<%d); ' % y
    if x != 1:
        s += 'wr(M,ea,v); '
        if z != 6:
            s += s8(z, 'v', False) + ' '
    s += '} cyc+=%d;' % (16 if x == 1 else 19)
    return s

def ed_op(op):
    x, y, z = op >> 6, (op >> 3) & 7, op & 7
    p, q = y >> 1, y & 1
    if x == 1:
        if z == 0:
            s = '{uint8_t v=z80_io_read((uint8_t)bc); wz=(uint16_t)(bc+1); f=(uint8_t)(szp_tab[v]|(f&FC)); '
            if y != 6: s += s8(y, 'v', False)
            return s + '} cyc+=12;'
        if z == 1:
            return 'z80_io_write((uint8_t)bc,%s); wz=(uint16_t)(bc+1); cyc+=12;' % ('0' if y == 6 else reg_plain(y))
        if z == 2:
            fn = 'fsbc16' if q == 0 else 'fadc16'
            sg = '-' if q == 0 else '+'
            return ('{uint16_t v=%s; int c=f&FC; f=%s(f,hl,v); wz=(uint16_t)(hl+1); hl=(uint16_t)(hl%sv%sc);} cyc+=15;'
                    % (rp(p, False), fn, sg, sg))
        if z == 3:
            if q == 0: return '{uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); wr16(M,nn,%s);} cyc+=20;' % rp(p, False)
            return '{uint16_t nn=rd16(M,pc); pc+=2; wz=(uint16_t)(nn+1); %s=rd16(M,nn);} cyc+=20;' % rp(p, False)
        if z == 4:
            return '{uint8_t t=fsub8(0,a,0); a=(uint8_t)(0-a); f=t;} cyc+=8;'
        if z == 5:
            return 'iff1=iff2; pc=rd16(M,sp); sp+=2; wz=pc; cyc+=14;'
        if z == 6:
            return 'im=%d; cyc+=8;' % {0:0, 1:0, 2:1, 3:2}[y & 3]
        if y == 0: return 'ir=a; cyc+=9;'
        if y == 1: return 'r7=a; rr=a; cyc+=9;'
        if y == 2: return 'a=ir; f=(uint8_t)((f&FC)|(szp_tab[a]&~FP)|(iff2?FP:0)); cyc+=9;'
        if y == 3: return 'a=(uint8_t)((r7&0x80)|(rr&0x7f)); f=(uint8_t)((f&FC)|(szp_tab[a]&~FP)|(iff2?FP:0)); cyc+=9;'
        if y == 4: return '{uint8_t v=rd(M,hl); wr(M,hl,(uint8_t)((a<<4)|(v>>4))); a=(uint8_t)((a&0xf0)|(v&0x0f)); f=(uint8_t)(szp_tab[a]|(f&FC)); wz=(uint16_t)(hl+1);} cyc+=18;'
        if y == 5: return '{uint8_t v=rd(M,hl); wr(M,hl,(uint8_t)((v<<4)|(a&0x0f))); a=(uint8_t)((a&0xf0)|(v>>4)); f=(uint8_t)(szp_tab[a]|(f&FC)); wz=(uint16_t)(hl+1);} cyc+=18;'
        return None
    if x == 2 and z <= 3 and y >= 4:
        dec, rep = y & 1, y >= 6
        st = '-1' if dec else '+1'
        if z == 0:
            s = ('{uint8_t v=rd(M,hl); wr(M,de,v); hl=(uint16_t)(hl%s); de=(uint16_t)(de%s); bc=(uint16_t)(bc-1); '
                 'uint8_t n=(uint8_t)(v+a); f=(uint8_t)((f&(FS|FZ|FC))|(n&FX)|((n&0x02)?FY:0)|(bc?FP:0)); cyc+=16;' % (st, st))
            if rep: s += ' if (bc) {pc-=2; wz=(uint16_t)(pc+1); cyc+=5;}'
            return s + '}'
        if z == 1:
            s = ('{uint8_t v=rd(M,hl), res=(uint8_t)(a-v), n; uint8_t hf=((a^v^res)&FH); hl=(uint16_t)(hl%s); bc=(uint16_t)(bc-1); '
                 'n=(uint8_t)(res-(hf?1:0)); f=(uint8_t)((f&FC)|FN|(res&FS)|((res==0)?FZ:0)|hf|(bc?FP:0)|(n&FX)|((n&0x02)?FY:0)); '
                 'wz=(uint16_t)(wz%s); cyc+=16;' % (st, st))
            if rep: s += ' if (bc && (res!=0)) {pc-=2; wz=(uint16_t)(pc+1); cyc+=5;}'
            return s + '}'
        if z == 2:
            s = ('{uint8_t val=z80_io_read((uint8_t)bc); wr(M,hl,val); wz=(uint16_t)(bc%s); bc=(uint16_t)(bc-0x100); hl=(uint16_t)(hl%s); '
                 'f=fblkio((uint8_t)(bc>>8),val,val+((uint8_t)(bc%s)&0xff)); cyc+=16;' % (st, st, st))
            if rep: s += ' if (bc>>8) {pc-=2; cyc+=5;}'
            return s + '}'
        s = ('{uint8_t val=rd(M,hl); bc=(uint16_t)(bc-0x100); z80_io_write((uint8_t)bc,val); wz=(uint16_t)(bc%s); hl=(uint16_t)(hl%s); '
             'f=fblkio((uint8_t)(bc>>8),val,val+(uint8_t)hl); cyc+=16;' % (st, st))
        if rep: s += ' if (bc>>8) {pc-=2; cyc+=5;}'
        return s + '}'
    return None

PRE = open(sys.argv[2]).read()

out = [PRE]
o = out.append
o('static void run(int left)\n{')
def table(name, labs):
    o('\tstatic void *const %s[256] = {' % name)
    for i in range(0, 256, 8):
        o('\t\t' + ', '.join('&&' + labs[j] for j in range(i, i + 8)) + ',')
    o('\t};')

mlab, xlab, clab, elab, ylab = [], [], [], [], []
bodies = []
for op in range(256):
    mlab.append('M_%02X' % op)
    xlab.append('X_%02X' % op)
    clab.append('C_%02X' % op)
    ylab.append('Y_%02X' % op)
    elab.append('E_%02X' % op if ed_op(op) is not None else 'E_nop')
table('tM', mlab); table('tX', xlab); table('tC', clab); table('tE', elab); table('tY', ylab)
o('''	cpu_t s = g;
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
''')
for op in range(256):
    lab = 'M_%02X' % op
    if op == 0xcb: code = 'rr++; op=rd(M,pc++); goto *tC[op];'
    elif op == 0xed: code = 'rr++; op=rd(M,pc++); goto *tE[op];'
    elif op == 0xdd: code = 'cyc+=4; which=0; xy=ix; rr++; op=rd(M,pc++); goto *tX[op];'
    elif op == 0xfd: code = 'cyc+=4; which=1; xy=iy; rr++; op=rd(M,pc++); goto *tX[op];'
    elif op == 0x76: code = 'halted=1; cyc+=4; ei>>=1; left--; goto done;'
    else: code = main_op(op, False) + ' NEXT;'
    o('%s: %s' % (lab, code))
for op in range(256):
    lab = 'X_%02X' % op
    if op == 0xcb: code = 'ea=(uint16_t)(xy+(int8_t)rd(M,pc++)); op=rd(M,pc++); goto *tY[op];'
    elif op == 0xed: code = 'rr++; op=rd(M,pc++); goto *tE[op];'
    elif op == 0xdd: code = 'cyc+=4; which=0; xy=ix; rr++; op=rd(M,pc++); goto *tX[op];'
    elif op == 0xfd: code = 'cyc+=4; which=1; xy=iy; rr++; op=rd(M,pc++); goto *tX[op];'
    elif op == 0x76: code = 'halted=1; cyc+=4; ei>>=1; left--; goto done;'
    else:
        body = main_op(op, True)
        if 'xy' in body:
            code = body + ' XWB; NEXT;'
        else:
            code = body + ' NEXT;'
    o('%s: %s' % (lab, code))
for op in range(256):
    o('C_%02X: %s NEXT;' % (op, cb_op(op)))
for op in range(256):
    o('Y_%02X: %s NEXT;' % (op, ddcb_op(op)))
for op in range(256):
    c = ed_op(op)
    if c is not None:
        o('E_%02X: %s NEXT;' % (op, c))
o('E_nop: cyc+=8; NEXT;')
o('''done:
	s.bc = bc; s.de = de; s.hl = hl; s.ix = ix; s.iy = iy; s.sp = sp; s.pc = pc; s.wz = wz;
	s.bc_ = bc_; s.de_ = de_; s.hl_ = hl_;
	s.a = a; s.f = f; s.a_ = a_; s.f_ = f_; s.ir = ir; s.r7 = r7; s.rr = rr;
	s.iff1 = iff1; s.iff2 = iff2; s.im = im; s.halted = halted; s.ei = ei; s.cyc = cyc;
	g = s;
	(void)which;
}
''')
POST = open(sys.argv[3]).read()
o(POST)
open(sys.argv[1], 'w').write('\n'.join(out))
