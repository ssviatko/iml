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
- Port of editor to Z80
- possible FORTH interpreter in ROM on the Z80

