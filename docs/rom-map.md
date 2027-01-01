ROM map: $F00000-$FFFFFF
========================

What is in every bank of the top megabyte on each of the three machines (68000, 65816,
Z80). A bank here is 64K for the 68000 and 65816, and 8K for the Z80, which pages the
same megabyte into its 64K address space.

Addresses and sizes are those of the binaries built on 2027-01-01. They move when the
code grows. The rules for where each part goes are in the loaders (m68k.c, 65816.c,
z80.c) and the Makefile.

All of $F00000-$FFFFFF is write protected (memio_driver.h, ROMSTART) on every machine.
Writes are ignored. Each machine loads only its own files, so the same address holds
different things on different machines. Unused space reads as $FF in the Z80's banks.
On the 68000 and 65816 the loaders write nothing there.


At a glance
-----------

    bank    68000                     65816                     Z80 (8K banks)
    $F0-$F5 free                      free                      $00-$37: free
    $F6     free                      serial terminal
    $F7-$F8 free                      free (next for HELP)      $38-$47: free
    $F9     free                      BASIC's HELP, part 2      $48-$4F: free
    $FA     serial terminal           BASIC's HELP, part 1      $50-$57: free
    $FB     Forth's HELP              Forth's HELP              $58-$5F: free
    $FC     monitor, BASIC            monitor, BASIC and MLI    $60-$67: free
                                      headers
    $FD     BASIC (help, manual)      BASIC, MLI, filer         $68-$6E: Forth's HELP
                                                                $71-$72: its transfers
                                                                $73: serial terminal
    $FE     BASIC, MLI, filer,        editor, sprite worker     $74-$76: Forth
            editor
    $FF     system ROM, Forth         system ROM, Forth         $78-$7F: MLI, filer,
                                                                editor, Forth

Z80 bank N is at $F00000 + N * $2000, so eight Z80 banks make one 64K bank.


68000
-----

Files: mrom.bin, basic.bin, mli68.bin, edit68.bin, sys68.bin, term68.bin,
forth68.bin, forthhelp.bin. Only mrom.bin is required. The server runs without any of the others, but
without that feature.

The first four are packed one after another, each at the next $100 boundary, and each
is assembled for the address it gets. The last three are at fixed addresses.

### $F00000-$F9FFFF: free

Ten empty 64K banks.

### $FA0000: the serial terminal

    $FA0000-$FA4063  term68.bin       16,484 bytes: the serial terminal
    $FA4064-$FAFFFF  free             49,052 bytes

term68.bin (term68.s, which includes the file transfers in xfer68.s; docs/serial.md) is
the monitor's TE. "IMLTERM " at +4. Its RAM is $DED000-$DEFFFF.

### $FB0000: Forth's HELP

    $FB0000-$FBD289  forthhelp.bin    53,898 bytes
    $FBD28A-$FBFFFF  free             11,638 bytes

The text for Forth's HELP word, made from forthhelp.txt by forthhelp.py. It starts
"IMLFHELP". Each entry is a length byte, the name, the text (lines end in 13) and a 0. A
length of 0 ends the list. All three machines use the same file.

### $FC0000: monitor and the start of BASIC

    $FC0000-$FC2D4F  mrom.bin         the monitor
    $FC2E00-$FCFFFF  basic.bin        BASIC, first part

mrom.bin (mrom.s):

* $FC0000 is the exception vector table. At power on and warm reset m68k.c copies it to
  address 0.
* $FC0400 is the monitor's entry. $FC0404 is its disassembler, which Forth's TURNKEY
  calls.
* The monitor has the memory commands, the disassembler and mini-assembler, and the
  commands that start everything else (B, BW, P, X, FO).

BASIC in this bank is the interpreter itself: command loop, tokenizer, statements,
expressions, graphics, numbers, strings, files, SAVE/LOAD and the HELP command. The HELP
keyword table (helptab) starts at $FCAEAC and runs into the next bank.

### $FD0000: BASIC's help text

    $FD0000-$FD2BA3  basic.bin        the rest of the HELP keyword table
    $FD2BA4-$FDFFFF  basic.bin        the manual (BASIC_README), first part

### $FE0000: end of BASIC, MLI, filer, editor

    $FE0000-$FE56C9  basic.bin        the rest of the manual
    $FE56CA-$FE85DB  basic.bin        sprites and tiles, then sound
    $FE8600-$FEBD21  mli68.bin        14,114 bytes: the MLI, the ROM filer and CATALOG
    $FEBE00-$FEDBD1  edit68.bin        7,634 bytes: the screen editor
    $FEDBD2-$FEFFFF  free              9,262 bytes

basic.bin is one image of 153,564 bytes, $FC2E00-$FE85DB, with "IMLBASIC" in its header.

mli68.bin (mli68.s, docs/mli.md) is a ProDOS 8 style file system interface, a command
line filer and the CATALOG routine. It starts with "IMLPRDOS". Programs reach it through
RAM vectors at $001010 (MLI), $001018 (filer) and $001020 (CATALOG).

edit68.bin (edit68.s, docs/editor.md) starts with "IMLEDITR" and is reached through
$001028.

**Note:** this packed chain must end below $FF0000. BASIC, the MLI and the editor share
the space. m68k.c limits each one only to the top of memory, and then loads sys68.bin at
$FF0000, over anything that reached it. About 9K is left.

### $FF0000: system ROM and Forth

    $FF0000-$FF25D9  sys68.bin         9,690 bytes: the system ROM
    $FF25DA-$FF3FFF  free              6,694 bytes
    $FF4000-$FFADAB  forth68.bin      28,076 bytes: Forth
    $FFADAC-$FFFFFF  free             21,076 bytes

sys68.bin (sys68.s, docs/mouse.md) has interrupt handling, fatal errors, the mouse, the
ROM cursors (syscur.i), the graphics calls and font (sysgfx68.i) and the serial ports'
interrupt calls (SERIAL_ON and SERIAL_OFF). It starts
"IMLSYSTM" at +8. It is called through the RAM vector at $001030. The loader reads at
most 16K of it.

forth68.bin (forth68.s, docs/forth.md) is the Forth kernel, with "IMLFORTH" at $FF4010.
Entry points: $FF4000 (from FO), $FF4004 (a saved program), $FF4018 (a linked program).


65816
-----

Files: 1c.o, b816data.bin, b816code.bin, mli816.bin, mli816c.bin, edit816.bin,
b816spr.bin, sys816.bin, term816.bin, forth816.bin, forthhelp.bin, b816man.bin. 1c.o is
required. The
server also requires e4.o, which loads at $00E400, outside this area.

### $F60000: the serial terminal

    $F60000-$F63E2B  term816.bin      15,916 bytes: the serial terminal
    $F63E2C-$F6FFFF  free             49,620 bytes

term816.bin (term816.a, which includes the file transfers in xfer816.a; docs/serial.md)
is the monitor's TE. "IMLTERM " at +4. Its RAM is $DED000-$DEFFFF.

### The rest of $F00000-$F8FFFF: free

Eight empty 64K banks. $F8 and then $F7 are reserved for BASIC's HELP text if it outgrows
$F9 (REGIONS in b816gen.py).

### $F90000 and $FA0000: BASIC's HELP text

    $FA0000-$FAFFFD  b816man.bin, segment 1    65,534 bytes
    $F90000-$F9A831  b816man.bin, segment 2    43,058 bytes
    $F9A832-$F9FFFF  free                      22,478 bytes

The HELP keyword table and the manual (BASIC_README), made by b816gen.py. Banks fill
from the top down. The first segment starts "IMLHELPD", then the addresses of the manual
and the table. A segment that continues elsewhere ends with $01 and a 3 byte address.

### $FB0000: Forth's HELP

    $FB0000-$FBD289  forthhelp.bin    53,898 bytes
    $FBD28A-$FBFFFF  free             11,638 bytes

The same file and format as on the 68000.

### $FC0000: monitor and two headers

    $FC0000-$FC1D48  1c.o              7,497 bytes: the monitor
    $FC1E00-$FC1E15  b816data.bin         22 bytes: BASIC's header
    $FC1F00-$FC1F19  mli816.bin           26 bytes: the MLI's header
    $FC1F1A-$FCFFFF  free             57,574 bytes

1c.o (1c.a): $FC0000 is power on, $FC0003 is the way back to the monitor, and $FC0006 to
$FC000B point at the disassembler's tables, which Forth's TURNKEY uses.

b816data.bin (b816data.a) is jumps to BASIC's cold and warm starts in bank $FD,
"IMLBASIC" and the address it was assembled for.

mli816.bin (mli816.a) is "IMLPRDOS" and jumps to the MLI, filer and CATALOG in bank $FD.

Both headers move if 1c.o grows past a $100 boundary, and the build reassembles them.

### $FD0000: BASIC, MLI and filer

    $FD0000-$FDB358  b816code.bin     45,913 bytes: BASIC
    $FDB400-$FDE58B  mli816c.bin      12,684 bytes: the MLI, ROM filer and CATALOG
    $FDE58C-$FDFFFF  free              6,772 bytes

b816code.bin (b816.a and its modules, docs/basic816.md) is the interpreter, with the
mouse keywords and the glue to the sprite worker (b816sx.a). $FD0000 is the cold start
and $FD0004 the warm start.

mli816c.bin (mli816c.a) is the 65816 version of mli68.bin's contents. The RAM vectors are
the same ($001010, $001018, $001020).

### $FE0000: editor and sprite worker

    $FE0000-$FE2807  edit816.bin      10,248 bytes: the screen editor
    $FE2808-$FE3FFF  free              6,136 bytes
    $FE4000-$FE83A7  b816spr.bin      17,320 bytes: BASIC's sprite worker
    $FE83A8-$FEFFFF  free             31,832 bytes

edit816.bin (edit816.a) starts "IMLEDITR".

b816spr.bin (b816spr.a and b816snd.a) is BASIC's sprites, tiles, ASSETMEM and sound,
which did not fit in bank $FD. It has "IMLSPRWK" at +8 and a jump table that BASIC calls
with JSL. The editor has 16K before it reaches the worker.

### $FF0000: system ROM and Forth

    $FF0000-$FF1FFF  sys816.bin        8,192 bytes: the system ROM's calls (padded)
    $FF2000-$FF38BF  sys816.bin        6,336 bytes: the graphics
    $FF38C0-$FF3FFF  free              1,856 bytes
    $FF4000-$FFEBAD  forth816.bin     43,950 bytes: Forth
    $FFEBAE-$FFFFFF  free              5,202 bytes

sys816.bin is sys816.a (interrupts, fatal errors, the mouse, the serial ports'
interrupt calls, the ROM cursors from
syscur.a) with sysgfx816.a (graphics and the DRAWTEXT font) appended at $FF2000. The
build checks both limits.

forth816.bin (forth816.a) has the same entry points and signature as the 68000's: $FF4000
(JSL), $FF4004, $FF4018, "IMLFORTH" at $FF4010.


Z80
---

Files: zrom.bin (8K, the fixed ROM) and zromx.bin (1MB, loaded at $F00000). Both are
required.

The Z80 can't address $F00000 directly. It shows one 8K bank at $2000-$3FFF (switch
$E034) and another at $4000-$5FFF (switch $E035). Writing the bank number to the switch
pages it in. Both are 0 and 1 at power on and reset.

The fixed ROM, $0000-$1FFF, is not part of the megabyte. It holds the monitor and the
vectors that page the banks in, call the code and restore the banks that were there
(about 4.5K used). See docs/z80-rom-enlargement.md.

### The banks

    bank     address          shown at  used   free   contents
    $00-$67  $F00000-$FCFFFF                          free
    $68-$6D  $FD0000-$FDBFFF  (DMA)     8,192      0  Forth's HELP text
    $6E      $FDC000          (DMA)     4,746  3,446  Forth's HELP text, end
    $6F-$70  $FDE000-$FE1FFF                          free
    $71      $FE2000          $4000       512  7,680  the terminal's file transfers: CRC tables
    $72      $FE4000          $2000     8,009    183  the terminal's file transfers
    $73      $FE6000          $4000     6,555  1,637  serial terminal
    $74      $FE8000          $4000     1,246  6,946  Forth: reals
    $75      $FEA000          $4000     4,786  3,406  Forth: graphics
    $76      $FEC000          $4000       771  7,421  Forth: HELP and the rest
    $77      $FEE000                        0  8,192  free (kept for Forth)
    $78      $FF0000          $2000     6,460  1,732  the MLI
    $79      $FF2000          $4000     5,354  2,838  the ROM filer and CATALOG
    $7A      $FF4000          $2000     6,989  1,203  the screen editor
    $7B      $FF6000          $2000     4,719  3,473  Forth: core
    $7C      $FF8000          $4000     4,212  3,980  Forth: headers, FIND, WORDS
    $7D      $FFA000          $4000     5,722  2,470  Forth: interpreter, compiler
    $7E      $FFC000          $4000     5,438  2,754  Forth: numbers, strings, tools
    $7F      $FFE000          $4000     5,066  3,126  Forth: files, saving programs

Banks 0 and 1, the ones shown at power on, are empty. They are kept for the monitor if it
outgrows the fixed ROM.

### What each part is

* **$73, the serial terminal** (term.z80): the monitor's TE pages it in at $4000.
* **$72 and $71, its file transfers** (xfer.z80): Ctrl-A S and Ctrl-A R. Vector $0036
  pages both in, at $2000 and $4000, in place of the terminal's bank. $71 holds the CRC
  tables at its end, $5E00-$5FFF, and room for the code to grow.
* **$68-$6E, Forth's HELP** (forthhelp.bin): the same file as at $FB0000 on the other
  machines. It is never paged in. Forth copies it to RAM by DMA, 256 bytes at a time.
* **$78, the MLI** (zmli.z80): a port of the file system interface. Vector $0010, or
  RST 10h. See docs/mli.md.
* **$79, filer** (zfiler.z80): the command line filer and CATALOG. Vectors $0018 and
  $0020. The MLI's bank is paged in with it.
* **$7A, editor** (zedit.z80): vectors $0028 and $002B. The bank at $4000 is left as the
  caller had it.
* **$7B, Forth core** (zforth.z80): always at $2000 while Forth runs. Vector $0030 pages
  in $7B and $7C. The core pages the other Forth banks in at $4000 as words are called.
* **$7C-$7F and $74-$76, Forth's other banks:** zfh.z80, zfa.z80, zfn.z80, zff.z80
  ($7C-$7F), then zfr.z80, zfg.z80, zfx.z80 ($74-$76).

Each of these banks is limited to 8K. The assembler stops if one outgrows it.

The Z80 has no BASIC and no system ROM.
