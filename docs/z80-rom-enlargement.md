The Z80 will now be able to address an entire 1MB of ROM, in addition to the 8K of ROM from 0000h to 1fffh.

There will be two new softswitches:

$34 - IO_Z80_ROM_2
$35 - IO_Z80_ROM_4

Write to the low 7 bits of these registers to change the ROM bank. When written to, an 8K ROM bank located between F00000-FFFFFF will be shadowed to either 2000-3FFF or 4000-5FFF.

The ROM should be updated to use the 0000-1FFF section to load in correct ROM banks and vector program flow into the 2000-5FFF area.

Currenty the only expansion features (other than the monitor) in Z80 ROM are the filer and the MLI. These will be loaded into Z80 ROM at FF0000-FF3FFF and paged in using the appropriate soft switch setting. The remainder of bank FF will be reserved for future Z80 ROM features, and the entirety of banks F1-FE are reserved as well.

By default, F00000-F01FFF and F02000-F03FFF should be paged in on startup via the two softswitches. This memory space can be used for overflow for the monitor ROM itself if needed. Otherwise, the rest of bank F0 is reserved for future expansion.

Status: implemented (see Implementation below). The ROM banks as built: the MLI is bank
$78 ($FF0000), the filer and CATALOG bank $79 ($FF2000), and the screen editor (zedit.z80)
bank $7A ($FF4000), and Forth (zforth.z80 and its banks, docs/forth.md) banks $7B-$7F
($FF6000-$FFFFFF: the core at $2000, the rest at $4000) and $74-$76 ($FE8000-$FEDFFF),
with Forth's HELP text at $FD0000, and the serial terminal (docs/serial.md) bank $73
($FE6000) and its file transfers banks $72 and $71 ($FE2000-$FE5FFF); the rest of banks
F1-FE and banks 2 and up of F0 are still reserved (empty, $FF).

Todo (both done):

- Refactor the current monitor, filer, and MLI code to fit in the above described memory spaces and page them in as necessary.
  Done: the monitor and the vectors are the fixed ROM ($0000-$1FFF); the MLI, the filer and the editor are ROM banks that the vectors page in for each call.

- Change the Z80 loader program to load its ROM at F00000-FFFFFF, in addition to the base system monitor/BIOS ROM at 0000-1FFF.
  Done: z80 loads zrom.bin (8K) at $0000 and zromx.bin (1MB) at $F00000; it needs both.

Future directions:

- Fully compatible BASIC interpreter w/out HELP screens, and without sound, gradients, and other heavyweight features
- Port of editor to Z80 (done: zedit.z80, bank $7A, docs/editor.md)
- possible FORTH interpreter in ROM on the Z80 (done: a native code compiler, zforth.z80,
  banks $7B-$7F and $74-$76, docs/forth.md)


Implementation
--------------

- The soft switches are IO_Z80_ROM_2 ($DFFC34, at $E034 to the Z80) and IO_Z80_ROM_4
  ($DFFC35, $E035): a write keeps the low 7 bits and shows the 8K bank at $F00000 +
  bank*$2000 at $2000-$3FFF or $4000-$5FFF; a read gives the bank. They're 0 and 1 at power
  on, and the monitor sets them to 0 and 1 again at reset. Only the Z80 sees the banks (the
  other CPUs can write the switches, to no effect). $0000-$5FFF is ROM: writes are ignored.
  The monitor's W shows them as 2= and 4=, and W 2 bank / W 4 bank sets them.
- The build assembles zrom.z80 once into a 128K image (zrom24.bin): the fixed ROM, then the
  MLI assembled for $2000, then the filer and CATALOG assembled for $4000, then the screen
  editor assembled for $2000, then Forth's core for $2000 and its banks $7C-$7F for $4000,
  then Forth's banks $74-$76 (and an empty $77) for $4000, then the serial terminal ($73)
  for $4000, then its file transfers ($72 and $71, 16K) for $2000; each part is padded, and
  the assembler stops ("ds should have its first argument >=0") if one outgrows it
  (zfgen.py makes the stubs and the word list first). The Makefile splits it into zrom.bin
  (8K, loaded at $0000) and zromx.bin (1MB, loaded at $F00000): the MLI at $FF0000 (bank
  $78), the filer at $FF2000 (bank $79), the editor at $FF4000 (bank $7A), Forth at
  $FF6000-$FFFFFF (banks $7B-$7F) and $FE8000-$FEFFFF (banks $74-$77), the terminal at
  $FE6000 (bank $73), its file transfers at $FE2000-$FE5FFF (banks $71 and $72), and Forth's HELP
  text (forthhelp.bin) at $FD0000, everything else $FF. The z80 server needs both files.
- The fixed ROM now holds the monitor (about 4.5K of the 8K) and the vectors (the same
  offsets as $1010/$1018/$1020/$1028 on the 68000 and 65816):
    $0010 MLI: reads the inline call number and parameter-table pointer (before the
          caller's bank is paged out), pages bank $78 in at $2000, calls the MLI and
          puts back the bank there was.
    $0028 EDIT, $002B EDIT on a file: page bank $7A in at $2000 (the bank at $4000
          stays), call the editor and put back both banks.
    $0018 filer, $0020 CATALOG: page bank $78 in at $2000 (the filer calls the MLI's
          zeron directly) and bank $79 at $4000, call it and put back both banks.
    $0030 Forth (HL = a counted pathname to INCLUDE first, or 0): page banks $7B and
          $7C in at $2000 and $4000, call the kernel's cold start ($2000) and put back
          both banks when BYE returns. A program Forth saved has its own stub at $6000
          that pages the two banks in and calls the kernel's second entry ($2003). The
          core pages its other banks in at $4000 itself, as it needs them.
          Forth's registers come back changed (only SP is kept).
    $0036 the serial terminal's file transfers (A = 'S' send or 'R' receive; xfer.z80):
          page banks $72 and $71 in at $2000 and $4000 (the terminal's own bank, $73 at
          $4000, is paged out meanwhile), call them and put back both banks. A comes
          back 0, 1 (an ASCII send for the terminal to do) or 2 (an ASCII capture).
  Every register the others don't return something in is kept, the flags too. They use
  $E4F0-$E4F5 in the monitor's RAM for a moment.
- Banks 0 and 1 ($F00000-$F03FFF), shown by default, are empty ($FF): the monitor
  doesn't need the overflow yet. (About 6.3K of the MLI's bank, 5.1K of the filer's,
  6.3K of the editor's are used; Forth's core is 4K of its 8K and its banks 0.5K to
  4.3K each.)
- The monitor starts in mode 9 (80 column text; M 8 for 40 columns, M A for 160), and
  its X addr size runs the editor through $0028 (16 bit hex; its table at $E4E0). The
  filer's RU path [addr] loads and calls a program (at $6000 if no addr) and its E path
  [addr len] runs the editor through $002B (its table at $E5DC; without addr len the
  buffer is $6000-$DFFF). docs/mli.md and docs/editor.md have the details.
