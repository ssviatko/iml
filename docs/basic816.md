IML BASIC for the 65816
=======================

The 65816 BASIC is the 68000 BASIC (basic.s) ported routine for routine: the same
keywords, syntax, error messages, program format, block layout (D_xxx offsets) and
behaviour. Whenever BASIC gets a new feature, both versions get it, and both are tested
with the same programs.

Files
-----

    b816gen.py   makes b816equ.a (equates, the sprites and sound sections' too),
                 b816help.a (the font) and b816man.bin (HELP's table and the manual, in
                 segments: see "HELP's text" below) from basic.s and BASIC_README, so
                 they can't drift apart. The Makefile runs it.
    b816data.a   part 1, bank $FC at BASE (the next $100 boundary above the monitor):
                 entry points (BASE+0 cold, BASE+4 warm), "IMLBASIC", the origin, the
                 version, then b816help.a. Built first; its labels go to b816data.sym as
                 long addresses (font, fontend).
    b816.a       part 2, the code: all of bank $FD (origin 0, so labels are 16 bits).
                 $FD0000 jmp cold, $FD0004 jmp warm, then the modules below.
    b816mac.a    the direct page map and the macros (read it: it's short)
    b816rt.a     multiply and divide (the 68000's MULU/MULS/DIVU/DIVS, 32 bit versions)
    b816sx.a     in bank $FD: the glue to the sprite worker (sx_), the fx_ stubs
                 the worker calls BASIC through, the sound's hooks, and the mouse
                 (MOUSE ... EVENTB, ON MOUSE GOSUB) and SCRW/SCRH. The Makefile
                 writes the fx_ labels' long addresses to b816sx.sym for the worker.
    b816spr.a    part 3, the sprite worker: bank $FE at $FE4000 (see "The sprite
                 worker" below), b816spr.bin. It includes b816snd.a, the sound.
    65816.c      loads 1c.o, then b816data.bin at BASE, b816code.bin at $FD0000,
                 b816spr.bin at $FE4000 (checking "IMLSPRWK" and the origin) and
                 b816man.bin's segments (checking each).
    b816htab.a   an old copy of HELP's table, from before the table moved to
                 b816man.bin: nothing uses it, and b816gen.py no longer makes it.

The monitor's B command cold starts BASIC, BW warm starts it (as on the 68000); MONITOR (or BYE) goes back
to the monitor with JML $FC0003.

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
    b816using.a   us_     PRINT USING, RENUM, MAKEDATA
    b816pack.a    pk_     MLIST/INGEST, PACK/UNPACK
    b816num.a     nm_     numbers, strings, evaluation helpers
    b816func.a    fu_     numeric functions, time, CALL, string functions, BEEP,
                          SLEEP
    b816file.a    fi_     files (OPEN ... RMDIR, EOF, LOF: the MLI calls), CATALOG,
                          FILER, TYPE, SAVE/LOAD, SAVETEXT/LOADTEXT, EDIT
    b816hlp.a     hp_     HELP (the code; the font is in bank $FC, the table and the
                          manual in b816man.bin's segments)
    b816sx.a      sx_     the mouse (the "mouse" part of the sprites section) and
                          the hooks of the sprites and the sound that must work
                          without the worker
    b816spr.a     (none)  sprites, tiles, ASSETMEM (the whole section, in bank $FE:
                          see below)
    b816snd.a     (none)  sound (the whole section, in the sprite worker: see below)

Machine state
-------------

* Native mode. A, X and Y are 16 bits at every JSR and RTS (and at every label a branch
  can reach from 16 bit code). Go to 8 bits only for short straight stretches: +A8 ...
  +A16. ACME tracks the width only from the !as/!al directives the macros emit, in the
  order they appear in the file, so a label inside an 8 bit stretch must only be reached
  from 8 bit code.
* PBR = DB = $FD: tables in the code bank are read with absolute addressing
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
* lea label(pc),a0 -> +LEAC label,a0 (a code bank label). Bank $FC data
  (font, fontend) are long addresses already: +LDI32 font,a0. HELP's table and manual
  are in b816man.bin: jsr sx_htab gives the table's address in A2, jsr sx_hman the
  manual's (Z set if b816man.bin isn't loaded).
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
* Keep it compact: bank $FD holds all the code (64K), about 2.4 times the 68000 code,
  and the MLI's core (mli816c.a) goes right after it in the same bank.
  Make repeated sequences subroutines, prefer loops, index with Y.

The 65816 specifics (the only behaviour that differs from the 68000 version)
---------------------------------------------------------------------------

* The banner says "IML BASIC 65816 1.0".
* MONITOR and BYE: back to the monitor with JML $FC0003 (it resets the stack, D and DB).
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

The sprite worker
-----------------

Bank $FD (the code) and bank $FC (the data) had no room for the sprites section of
basic.s (docs/basic-sprites-proposal.md, BASIC_README's Sprites), so it is translated in
b816spr.a, assembled for $FE4000 (after the screen editor at $FE0000) and loaded there by
65816.c as b816spr.bin. Its header:

    +8   "IMLSPRWK"          b816sx.a's sx_there and 65816.c look for it
    +16  $00FE4000           where it was assembled for
    +20  jmp sw_stmt : nop   a statement (A = its TX number, TX_SPRITES..TX_SNDLAST,
                             and TX_ASSETMEM)
    +24  jmp sw_fn           a function (TX_SHAPESIZE..TX_TICKS, TX_TILE, TX_TILEAT,
                             SOUNDRATE, VOICEREG, TX_PLAYING..TX_SNDLAST, TX_ASSETMEM)
    +28  jmp sw_clear        RUN, NEW, CLEAR: every sprite hidden, sprites and the
                             tile layer off
    +32  jmp sw_cold         a cold start: the default sprite area, empty
    +36  jmp sw_block        HIMEM, LOMEM: may the block be D0..D1? (else E_PM)
    +40  jmp sw_pmshow       after ?Protected memory: " (what $lo-$hi)"
    +44  jmp sw_load1        LOADSHAPES: the arguments after the path
    +48  jmp sw_load2        the file's length D4 -> where it goes (checked)
    +52  jmp sw_load3        the table has been read: check it, make the shapes
    +56  jmp sw_save         SAVESHAPES: build the file at D_STRTOP, D4 long
    +60  0 (it was the HELP table's address: the table is in b816man.bin now)
    +64  jmp sw_tl1          LOADTILES / LOADMAP (A = the TX number): the arguments
                             after the path
    +68  jmp sw_tl2          the file has been read to D_STRTOP (A2), D4 long: make
                             the tiles / the map from it
    +72  jmp sw_tsave        SAVEMAP: build the map file at D_STRTOP, D4 long
    +76  jmp sw_sl1          LOADSOUND: the arguments after the path
    +80  jmp sw_sl2          the file's length D4 -> A2 = where it is read to (at the
                             address, checked; or the free memory)
    +84  jmp sw_sl3          the file has been read: the sound from it (b816snd.a's
                             sndconv), copied into the area if it has no address
    +88  jmp sw_ssave        SAVESOUND: build the AIFF file at D_STRTOP, D4 long
    +92  jmp sw_fre          FRE(1)-FRE(5): D1 the argument -> D0:D1 the value (spfre)
    +96  jmp sw_sprhw        the hardware's sprite switch and table as BASIC has them
                             (SPRITES, and the mouse cursor linked after sprite 62)

Each entry is called with JSL from b816sx.a (A, X, Y 16 bits) and returns with RTL. DB
stays $FD, so the worker reads its own tables with long addressing (or jmp (abs,x),
which uses the program bank) and calls BASIC's routines through the fx_ stubs in
b816sx.a (each a JSR and an RTL): fx_error, fx_evalint, fx_evaladdr, fx_peek and so on.
An error in the worker is lda #e : jml fx_error, which unwinds as any BASIC error does.

The file parts of LOADSHAPES and SAVESHAPES (and of LOADTILES, LOADMAP and SAVEMAP:
sx_tload, sx_tsave; LOADSOUND and SAVESOUND: sx_sload, sx_ssave) stay in bank $FD
(sx_load, sx_save), next to
the MLI helpers they use (getpath, lsopen, lsxfer, savecommon and the FT table at
$000F00); they call the worker for the rest. The worker's scratch is direct page
$80-$A4 (SL0-SLI) and $C0-$FF (SPRITEHIT).

The tile keywords (docs/basic-tiles.md) are in the worker too. The sprite area's header,
directory, tile count and map tile size are little endian here and big endian on the
68000 (each CPU's own); the hardware's records, the pixels and the files are little
endian on both. Without b816spr.bin, BASIC runs as before, except that the sprite,
tile and sound keywords and ASSETMEM are an Illegal function call, and FRE(1)-FRE(5)
give 0. The mouse keywords are in bank $FD and work without it.

The sound keywords (docs/basic-sound.md) are in the worker as well, in b816snd.a. What
must work without it is in b816sx.a, in bank $FD: the voices stopping (sx_sndoff,
sx_halt: END, the program's end, an error that isn't trapped, Ctrl-Z, MONITOR), RUN /
NEW / CLEAR (sx_sndclear), the cold start turning the sound off (sx_cold), and ON SOUND
GOSUB (sx_onsound; newstmt calls sx_poll when D_SNDF is set). The sound directory is
little endian here, big endian on the 68000; the samples and the files are the same.

The mouse keywords (BASIC_README's "The mouse") are in b816sx.a, in bank $FD, so they
don't need the worker. MOUSE ON gives the system ROM (sys816.bin) a callback,
sx_mcallback, which runs at interrupt time (JSL, native, 16 bit, with D and DB as the
interrupted code had them), so it uses only long addresses and keeps its scratch in the
queue's own MR_T0 words at $DFEE10. It puts each event into the queue at $DFEE00-$DFEF1F
(the same layout as the 68000's), and MOUSEEVENT, MOUSEB and ON MOUSE GOSUB (sx_mpoll,
from newstmt) take them from there. The cursor's sprite is linked after BASIC's 63 by
sprhw (the worker's +96 entry); without the worker, sx_sprhw shows just the cursor
(the table at D_MTAB).

HELP's text
-----------

HELP's table and the manual (BASIC_README) are more than a bank and will grow, so
b816gen.py writes them to b816man.bin in segments, each placed in a free part of memory
(REGIONS in b816gen.py: $FF4000-$FFFFFF, then $FC4000-$FCFFFF, after BASIC's data, then
$FEC000-$FEFFFF, after the sprite worker; the Makefile checks that bank $FC's data, with
the MLI's part after it, ends below $FC4000 and that the sprite worker ends below
$FEC000). The first segment starts with
a header: "IMLHELPD", the manual's address and the table's address (longs, little
endian). A segment ends with $01 and a 3 byte address: the text goes on there. Cuts are
only made between table entries and between manual lines, where b816hlp.a's hp_seg
looks for them. b816man.bin is the segments one after another, each as its address and
length (longs) then its bytes; 65816.c checks and loads each. The system ROM (sys816.bin)
is limited to $FF0000-$FF3FFF. Without b816man.bin, HELP says the manual isn't loaded
and HELP keyword finds nothing.

Checking a module
-----------------

    python3 b816gen.py        (once, makes b816equ.a, b816help.a and b816man.bin)
    make 65816                (the whole thing)
    acme --maxerrors 9999 -r b816.r b816.a 2>&1 | grep b816xxx.a

While other modules aren't written yet, "Symbol not defined" errors for their routines
are expected; anything else in your file is yours to fix.
