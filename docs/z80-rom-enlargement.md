The Z80 will now be able to address an entire 1MB of ROM, in addition to the 8K of ROM from 0000h to 1fffh.

There will be two new softswitches:

$34 - IO_Z80_ROM_2
$35 - IO_Z80_ROM_4

Write to the low 7 bits of these registers to change the ROM bank. When written to, an 8K ROM bank located between F00000-FFFFFF will be shadowed to either 2000-3FFF or 4000-5FFF.

The ROM should be updated to use the 0000-1FFF section to load in correct ROM banks and vector program flow into the 2000-5FFF area.

Currenty the only expansion features (other than the monitor) in Z80 ROM are the filer and the MLI. These will be loaded into Z80 ROM at FF0000-FF3FFF and paged in using the appropriate soft switch setting. The remainder of bank FF will be reserved for future Z80 ROM features, and the entirety of banks F1-FE are reserved as well.

By default, F00000-F01FFF and F02000-F03FFF should be paged in on startup via the two softswitches. This memory space can be used for overflow for the monitor ROM itself if needed. Otherwise, the rest of bank F0 is reserved for future expansion.

Todo:

- Refactor the current monitor, filer, and MLI code to fit in the above described memory spaces and page them in as necessary.

- Change the Z80 loader program to load its ROM at F00000-FFFFFF, in addition to the base system monitor/BIOS ROM at 0000-1FFF.

Future directions:

- Fully compatible BASIC interpreter w/out HELP screens, and without sound, gradients, and other heavyweight features
- Port of editor to Z80 (done: zedit.z80, bank $7A, docs/editor.md)
- possible FORTH interpreter in ROM on the Z80


Implementation
--------------

- The soft switches are IO_Z80_ROM_2 ($DFFC34, at $E034 to the Z80) and IO_Z80_ROM_4
  ($DFFC35, $E035): a write keeps the low 7 bits and shows the 8K bank at $F00000 +
  bank*$2000 at $2000-$3FFF or $4000-$5FFF; a read gives the bank. They're 0 and 1 at power
  on, and the monitor sets them to 0 and 1 again at reset. Only the Z80 sees the banks (the
  other CPUs can write the switches, to no effect). $0000-$5FFF is ROM: writes are ignored.
  The monitor's W shows them as 2= and 4=, and W 2 bank / W 4 bank sets them.
- The build assembles zrom.z80 once into a 32K image (zrom24.bin): the fixed ROM, then the
  MLI assembled for $2000, then the filer and CATALOG assembled for $4000, then the screen
  editor assembled for $2000; each part is
  padded to 8K, and the assembler stops ("ds should have its first argument >=0") if one
  outgrows it. The Makefile splits it into zrom.bin (8K, loaded at $0000) and zromx.bin (1MB,
  loaded at $F00000): the MLI at $FF0000 (bank $78), the filer at $FF2000 (bank $79) and
  the editor at $FF4000 (bank $7A), everything else $FF. The z80 server needs both files.
- The fixed ROM now holds the monitor (about 4K of the 8K) and the vectors:
    $0010 MLI: reads the inline call number and parameter-table pointer (before the
          caller's bank is paged out), pages bank $78 in at $2000, calls the MLI and
          puts back the bank there was.
    $0028 EDIT, $002B EDIT on a file: page bank $7A in at $2000 (the bank at $4000
          stays), call the editor and put back both banks.
    $0018 filer, $0020 CATALOG: page bank $78 in at $2000 (the filer calls the MLI's
          zeron directly) and bank $79 at $4000, call it and put back both banks.
  Every register they don't return something in is kept, the flags too. They use
  $E4F0-$E4F5 in the monitor's RAM for a moment.
- Banks 0 and 1 ($F00000-$F03FFF), shown by default, are empty ($FF): the monitor
  doesn't need the overflow yet.
