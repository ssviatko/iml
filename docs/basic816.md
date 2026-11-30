IML BASIC for the 65816
=======================

The 65816 BASIC is the 68000 BASIC (basic.s) ported routine for routine: the same
keywords, syntax, error messages, program format, block layout (D_xxx offsets) and
behaviour. Whenever BASIC gets a new feature, both versions get it, and both are tested
with the same programs.

Files
-----

    b816gen.py   makes b816equ.a (equates) and b816help.a (HELP table, manual, font)
                 from basic.s, so they can't drift apart. The Makefile runs it.
    b816data.a   part 1, bank $1C at BASE (the next $100 boundary above the monitor):
                 entry points (BASE+0 cold, BASE+4 warm), "IMLBASIC", the origin, the
                 version, then b816help.a. Built first; its labels go to b816data.sym as
                 long addresses (helptab, manual, font, fontend).
    b816.a       part 2, the code: all of bank $1D (origin 0, so labels are 16 bits).
                 $1D0000 jmp cold, $1D0004 jmp warm, then the modules below.
    b816mac.a    the direct page map and the macros (read it: it's short)
    b816rt.a     multiply and divide (the 68000's MULU/MULS/DIVU/DIVS, 32 bit versions)
    65816.c      loads 1c.o, then b816data.bin at BASE and b816code.bin at $1D0000.

The monitor's Z command cold starts BASIC, ZW warm starts it; MONITOR (or BYE) goes back
to the monitor with JML $1C0003.

Modules: each is a section of basic.s (line numbers as of this writing; the section
headers are the "; ------" lines). Prefix: for NEW labels only (helpers that don't exist
in basic.s). Every routine that exists in basic.s keeps its name.

    file          prefix  basic.s sections
    b816core.a    cr_     entry, command loop, program lines, console, text scanning
    b816tok.a     tk_     tokenizer (kwtab, kwtab2), LIST/DELETE, running (stmttab),
                          errors and break (errmsgs)
    b816flow.a    fl_     simple statements, RUN/GOTO/GOSUB/ON, IF/ELSE/ENDIF,
                          WHILE/REPEAT, SWITCH, FOR/NEXT
    b816io.a      io_     LET/PRINT, INPUT/LINE INPUT, READ/DATA/RESTORE, DIM, LOMEM/HIMEM
    b816expr.a    xp_     variables, expressions, operators
    b816gfx.a     gf_     graphics, gradients
    b816fn.a      df_     DEF FN/DEF PROC, SWAP/MID$ =, ON ERROR/RESUME/ERROR
    b816using.a   us_     PRINT USING, RENUM
    b816pack.a    pk_     MLIST/INGEST, PACK/UNPACK
    b816num.a     nm_     numbers, strings, evaluation helpers
    b816func.a    fu_     numeric functions, time, CALL, string functions
    b816file.a    fi_     files (OPEN ... RMDIR, EOF, LOF: the MLI calls)
    b816hlp.a     hp_     HELP (the code; the table, the manual and the font are in bank $1C)

Machine state
-------------

* Native mode. A, X and Y are 16 bits at every JSR and RTS (and at every label a branch
  can reach from 16 bit code). Go to 8 bits only for short straight stretches: +A8 ...
  +A16. ACME tracks the width only from the !as/!al directives the macros emit, in the
  order they appear in the file, so a label inside an 8 bit stretch must only be reached
  from 8 bit code.
* PBR = DB = $1D: tables in the code bank are read with absolute addressing
  (lda kwtab,x). Everything else is reached with long addresses.
* D = BDP ($0200). S is the real stack, in bank 0 (STACKTOP $DFFF, shared with the
  monitor). STKLIMIT is $2000.
* BPTR ($001000) holds LOMEM as a long, as on the 68000.

Registers
---------

The 68000 registers are direct page "pseudo registers" with the same names: d0-d7, a0-a6,
4 bytes each, little endian (b816mac.a). Address registers hold 24 bit addresses (high
byte 0) and are used with long indirect addressing: lda [a0] / lda [a0],y. Never use
(a0),y: that reads from bank DB.

* A5 is the text pointer, A6 is LOMEM. D_xxx(a6) is ldy #D_xxx : lda [a6],y (macros LDD,
  STD, LDD32, STD32, LDDB, STDB, CLRD32, TSTD32, LEAD).
* The 68000 rules carry over unchanged: a routine can change D0-D7/A0-A4 unless its
  comment says it keeps them, and a routine that says it keeps a register must keep the
  pseudo register.
* The real A, X and Y are scratch: no call keeps them. Pass values between routines in
  the pseudo registers, as the 68000 code does; inside one routine, use A/X/Y freely.
* t0-t7 ($40-$5f): scratch that any JSR can change. $60-$7f: b816rt.a only. $80-$ff:
  module scratch, good only until the module calls a routine in another module (the
  owner of a routine decides how it uses $80-$ff; don't assume a value there survives
  a call to another module).
* Stack: movem.l d2/a0,-(sp) becomes +PUSH32 d2 : +PUSH32 a0, and the pops are in the
  reverse order (+POP32 a0 : +POP32 d2). POP32 changes N/Z: if the routine returns a
  flag, save it around the pops (php ... plp) or set it after them.
* The 65816 S points at the next free byte: the item on top is at S+1, not at S.
  Stack frames (FN parameters, CALL) are addressed as bank 0 memory: tsc, then use a
  pseudo register holding $00xxxx.

Flags
-----

Routines return flags the way the 68000 version's callers expect them, with these
meanings: "carry set"/"carry clear" mean the same thing on both (a semantic flag, not
the borrow of a compare); "Z set" means the same. Where the 68000 code relies on the Z
or N flag left by a move/tst of the value it returns (peek, peeka0, getkey,
inputline...), the 65816 routine leaves Z set exactly when the returned value is 0. N
is never meaningful for a byte: the 68000 code that does tst.b d0 / bmi (a token,
>= $80) becomes cmp #$80 / bcs. Routines that return "N set (D0 = -1)" set d0 to
$ffffffff and return with N set (lda #$ffff just before rts).

Remember the 6502 compare is the other way round: after cmp, carry set means
greater-or-equal (no borrow). 68000 bcs after cmp (lower) is bcc on the 65816.

Data layout
-----------

The block (LOMEM..HIMEM) has exactly the 68000 layout: the same D_xxx offsets, the same
program line format (length.w, number.l, crunched text, a zero), variable table entries,
string heap blocks, control stack frames, label cache, FN frames, and the same sizes,
padding and alignment (keep "padded to even" where the 68000 does it). Only the byte
order of words and longs differs: little endian. MAGIC is "IML6" (MAGIC_LO/MAGIC_HI),
because the layout isn't byte compatible with the 68000's.

Values (16 bytes): type.w at +0, data at +4.
* int64: two little endian longs, the HIGH long at +4 and the LOW long at +8 (the
  68000's order of the two halves, so movem.l D_VA+4(a6),d0-d1 is still d0 = high,
  d1 = low). K_LONG variables (8 bytes) are stored the same way.
* float: Intel 80 bit, 10 bytes at +4, exactly as the FP unit wants it.
* string: pointer.l at +4, length.l at +8.

Where endianness matters, look for:
* 68000 code that byte-swaps to talk to the FP unit or the clock (FPACC, FPARG, FPINT,
  IO_CLOCK_*): those registers are little endian, so the 65816 copies straight.
* FPINT is a little endian int64; our int64 is high-long-first, so moving between them
  swaps the two longs (not the bytes).
* code that reads part of a multi-byte field: move.b 3(a0) (the low byte of a long) is
  offset 0 on the 65816; move.w 2(a0) (the low word) is offset 0.
* code that reads 2 or 4 bytes of text or tokens as one number (a magic, TK_EXT and its
  second byte read as a word).
* PACK/UNPACK: a packed program must be byte for byte what the 68000 PACK makes, so a
  pack moves between the two. Its header fields and each line's length.w and number.l are
  big endian in the pack: convert them when packing and unpacking (and compute the
  checksum over the pack's bytes, as the 68000 does).

Translation notes
-----------------

* Locals: .x becomes @x (ACME cheap locals: scoped between global labels, like vasm's).
* moveq/move.l #n,d0 -> +LDI32 n,d0 (or lda #n : sta d0 : stz d0+2 when n < $8000).
  Use +CLR32, +MOV32, +ADD32, +SUB32, +ADDI32, +SUBI32, +INC32, +DEC32, +NEG32, +NOT32,
  +TST32, +CMP32 (unsigned: carry set if r >= s), +CMPI32, +LSL32, +LSR32, +ASR32.
* .w and .b operations on a pseudo register only touch its low word/byte (d0 = low).
  Byte operations: +A8 ... +A16, or work in 16 bits and and #$00ff.
* Signed compares: the 68000's bgt/blt/bge/ble need the N^V logic (use sbc and check
  V, or flip the sign bits: eor #$8000 on the high words before an unsigned compare).
* (a0)+ -> lda [a0] then +INC32 a0, or better: keep the pointer and index with Y.
  [dp],y adds Y to the full 24 bit address (crossing banks is fine).
* lea label(pc),a0 -> +LEAC label,a0 (a code bank label). Bank $1C data
  (helptab, manual, font, fontend) are long addresses already: +LDI32 helptab,a0.
* Jump tables: dc.l st_end,... -> !word st_end,...; call with jsr (stmttab,x) (X =
  index * 2). Tables live in the code bank and are read with absolute ,x.
* mulu/muls/divu/divs -> b816rt.a (rt_mulu16, rt_muls16, rt_divu16, rt_divs16; and
  rt_mulu32, rt_divu32). Check the 68000 code's assumptions about which half is what.
* lea STACKTOP,sp -> ldx #STACKTOP : txs. cmpa.l #STKLIMIT,sp -> tsc : cmp #STKLIMIT.
* ERROR n -> +ERROR n (error takes the number in A). Code with the number in d0:
  lda d0 : jmp error.
* PRINTS <"text",13> -> jsr pstr : !tx "text",13,0. ACME strings can't contain " or \:
  write 34 or 92 as numbers.
* EXPECT, PUSHVA, POPVB are macros (+EXPECT ',', +PUSHVA, +POPVB). BLKSIZE and POSITIVE
  belong to their modules (num and func): define them there as macros or routines.
* Soft switches: always 8 bit writes (a 16 bit store writes two switches). Reads: 8 bit,
  or and #$00ff. They are long addresses (lda IO_CON_CURSORH assembles as absolute long).
* Branch range is -128..127: use brl, or bxx over a jmp, when ACME says it's too far.
* Keep it compact: bank $1D holds all the code (64K), about 2.4 times the 68000 code.
  Make repeated sequences subroutines, prefer loops, index with Y.

The 65816 specifics (the only behaviour that differs from the 68000 version)
---------------------------------------------------------------------------

* The banner says "IML BASIC 65816 1.0".
* MONITOR and BYE: back to the monitor with JML $1C0003 (it resets the stack, D and DB).
* CALL addr [, a [, x [, y]]] and CALL(addr [, a ...]): JSL to the 24 bit address in
  native mode with A, X and Y 16 bits wide and loaded with the values (0 if not given;
  more than three values is Illegal function call), D = $0000, DB = the routine's bank.
  The routine returns with RTL (in native mode). CALL() gives X:A as a signed 32 bit
  integer (X the high word). BASIC puts back its own D, DB and widths afterwards.
* Files: the MLI takes its parameter table's address inline after the JSL, and the code
  is in ROM, so b816file.a builds every table at $000F00 (FT) and calls the MLI through a
  9 byte trampoline it writes at $000FF0 (JSL $001010, the call number, FT, RTL); putc's
  byte and EOF's look-ahead byte are at $000FE0. Paths are on the stack as on the 68000.
  Same behaviour and file format as the 68000 version.

Checking a module
-----------------

    python3 b816gen.py        (once, makes b816equ.a and b816help.a)
    make 65816                (the whole thing)
    acme --maxerrors 9999 -r b816.r b816.a 2>&1 | grep b816xxx.a

While other modules aren't written yet, "Symbol not defined" errors for their routines
are expected; anything else in your file is yours to fix.
