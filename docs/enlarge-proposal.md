Status: implemented (see the README's memory map, docs/advanced-graphics.md and docs/accelerators.md); kept as written. Where it differs: the page switches are IO_VIEWPAGE and IO_DRAWPAGE at $DFFC18/$DFFC19, each page is 256K so the four fill $E00000-$EFFFFF, and BASIC has VIEWPAGE, DRAWPAGE and PAGE.

The purpose of this document is to provide a guide for enlarging the memory footprint of IML from 2MB to 16MB.

Enlargement task 1: Memory size

- The shared memory segment will be enlargened from 2MB to 16MB.
- All ROM in the current space of banks 1C-1F will be relocated to FC-FF.
- Banks F0-FB will be reserved for future ROM expansion.
- All video at 18-1B will be relocated to E0-E3.
- Banks E4-EF will be reserved for future video needs (initially paging, eventually future modes)
- Soft switches at 1BFC00-1BFFFF will be relocated to DFFC00-DFFFFF.
- Memory between DFF000-DFFBFF will be reserved for future I/O expansion.
- The entire remaining D0-DF bank (minus the I/O) will be used for system usage.
- BASIC's new default HIMEM will be CFFFFF.
- A new keyword will be added to BASIC, ASSETMEM, which will point to the top of memory where sound/graphics assets start and work down.
- HIMEM will point to the top of the BASIC program area, and the gap between HIMEM and ASSETMEM will determine how much memory is free for assets.
- A good starting point for ASSETMEM is DDFFFF, which will leave the DE and most of the DF bank for system buffers and data structures (twice as much as bank 17 today).
- As system needs grow, ASSETMEM can be pushed down.
- After enlargement, banks 18-1F will resume being normal RAM with no limitations.

Existing software:

- All ROM software, programs and games will be changed to use the new I/O and ROM areas.

Z80:

- Soft switches relocated to DFFC00-DFFFFF will be shadowed to E000-E3FF.
- Additional I/O area will not be shadowed, but it's use will be TBA.
- Windows 6,8,A,C will continue to shadow the lower 2MB. Blitter/DMA calls can be used to move upper 14MB into the lower 2MB if needed.

6502 (65816 bank 0)

- ROM at E400-FFFF will remain, except vectors will now point to the FO-FF ROM space.

Enlargement task 2: Video Paging

- All existing video modes will now have 4 pages, that begin at E00000, E40000, E80000, and EC0000.
- A video page softswitch will be established in the DFFC20-DFFC2F range to change the video page.
- The video display routines in the consoles will be updated to respect the page setting, 0-3.
- A PAGE keyword will be added to BASIC to switch pages (default 0) and will select GR and TEXT pages.
- All support graphics routines, routines in memio_driver, and all sprite/graphics hardware will be modified to respect the page setting.

Enlargement task 3: Fill Mode

- Modes 4, 5, and 6 will be modified so that if bit 12 of a pixel is set, "fill mode" is activated, e.g. 1FFF instead of FFF for white.
- When the video hardware encounters a pixel with the fill mode bit set, it continues to draw that color over every pixel set to 0000 until the end of the scan line.
- When it encounters a nonzero pixel before the end of the scan line, it turns fill mode off and continues rendering normal pixels.
- When it encounter another pixel with fill mode set, fill mode is again reactivated until the end of the scan line with that new color.
- All BASIC graphics routines that accept a color will be modified to accept a 16 bit color instead of a 12 bit color to accomodate this feature.
- Future uses for fill mode: Wire frame 3D routines, or even 3D hardware that accepts vertices and constructs shapes that can be zoomed and rotated.

Enlargement task 4: Documentation

- All documentation, READMES, memory maps, guides to memory, etc. will be updated to reflect the new locations of items in memory.

Enlargement Misc

- The 65816 Monitor's input buffer is currently at 170400-1707FF. Please relocate this to an unused space in bank 0.
- A keyword, MAKEDATA, will be added to BASIC. It's syntax will be MAKEDATA linenum, addr, len. It will make DATA statements starting at linenum for data at addr, len bytes.
- DATA statements will increment in line numbers at the same rate that RENUM uses, and will encapsulate 16 bytes per line from the (addr, len) buffer.
- MAKEDATA will work in direct mode only. Use in a program will throw an error.
- Generated DATA will use hexadecimal (&Hxx, &Hxx, etc) and not decimal.
- ASCII codes 80-FF will be changed from checkerboard character to meaningful characters. Standard IBM PC ANSI characters 80-FF will be drawn in the character ROM.

