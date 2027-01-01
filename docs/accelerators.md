The IML accelerators
====================

The machine has some hardware that does in one step what would take a CPU thousands of
instructions. It is there so programs run well even when IO_SPEED holds the CPU to a
few MHz:

* the tile layer, a scrolling background made of tiles;
* the blitter's copy from memory, transparent copy and rectangle fill;
* the character plotter;
* sprites whose pictures are elsewhere in memory;
* the tick counter, and IO_VIDCONSOLE next to IO_VIDBUSY;
* multiply and divide;
* DMA: memory copies and fills.

They add to the blitter and the sprites of docs/advanced-graphics.md. The 3D hardware
(command lists, the fixed point unit, the key map, relative mouse) has its own document,
docs/3d.md, sound in docs/audio.md, and the serial ports (with their block transfers) in
docs/serial.md. The soft switches are all at $DFFC00-$DFFFFF (the 65816 and the Z80 also
see them at $E000-$E3FF of bank 0; the 68000 only at $DFFC00).
The numbers in them, and in the parameter blocks in memory, are **little endian**, the
low byte first, on the 68000 too. A 68000 program swaps a word's bytes before storing it
(`ror.w #8,d0`). It also has to write a word at an odd address, such as
IO_GR_BLIT_STRIDE at $DFFC8B, a byte at a time: a word access at an odd address is an
address error on the 68000. Iron Warren (warren/) uses all of them, on both the 68000
and the 65816.

Every operation is done the moment the soft switch is written: the next instruction
sees the result. None of them costs the CPU any cycles, however much it does.

| Address           | Name                | Use                                        |
|-------------------|---------------------|--------------------------------------------|
| $DFFC23           | IO_VIDCONSOLE       | (read) $80: a console that draws the screen |
| $DFFC24-$DFFC25   | IO_TICKS            | (read) 60 a second                         |
| $DFFC26-$DFFC29   | IO_MATH_A           | operand, then the result                   |
| $DFFC2A-$DFFC2B   | IO_MATH_B           | operand, then the remainder                |
| $DFFC2C           | IO_MATH_OP          | (write) the operation                      |
| $DFFC2D           | IO_MATH_STATUS      | (read) $80: division by zero               |
| $DFFC2E           | IO_DMA              | (write any value) do the DMA               |
| $DFFC2F           | IO_DMA_STATUS       | (read) 0 done, $80 refused                 |
| $DFFC84-$DFFC87   | IO_GR_LAYER         | the tile layer's parameter block (0: none) |
| $DFFC88-$DFFC8A   | IO_GR_BLIT_SRC      | the blitter's source picture in memory     |
| $DFFC8B-$DFFC8C   | IO_GR_BLIT_STRIDE   | bytes from one of its rows to the next     |
| $DFFC8D-$DFFC8E   | IO_GR_BLIT_COLOR    | key color, fill color, character color     |
| $DFFC8F           | IO_GR_CHAR          | (write a character code) draw it           |
| $DFFC9A           | IO_GR_CHAR_SCALE    | 1-8                                        |
| $DFFC9B-$DFFC9C   | IO_GR_CHAR_BG       | the character's background                 |
| $DFFC9D-$DFFC9F   | IO_DMA_TABLE        | the DMA parameter block                    |

All of these are 0 when the server starts.


The tile layer
--------------

A background made of tiles, which the console draws as it shows the screen, in the
4096 color modes (4, 5, 6). A program sets out a map of tile numbers and a set of
tile pictures in memory and points the layer at them. After that, scrolling is two
numbers to change, and changing a tile is one byte to write; nothing has to be drawn.

IO_GR_LAYER holds the address (24 bits) of the layer's parameter block, 0 for no layer.
The block is 24 bytes:

| Offset | Size | What                                                              |
|--------|------|-------------------------------------------------------------------|
| +0     | 1    | $80: the layer is on ($00: off, as if there were none)            |
| +1     | 1    | the tile size: 8, 16, 32 or 64 pixels square                      |
| +2     | 2    | the map's width, in tiles                                         |
| +4     | 2    | the map's height, in tiles                                        |
| +6     | 2    | scroll x: the map pixel shown at the left edge of the screen (signed) |
| +8     | 2    | scroll y: the map pixel shown in the window's top row (signed)    |
| +10    | 2    | the window's top row on the screen                                |
| +12    | 2    | the window's bottom: the first row below it                       |
| +14    | 4    | the map's address (24 bits used): a byte a tile, row by row       |
| +18    | 4    | the tile set's address: tile n is at + n x size x size x 2        |
| +22    | 2    | the overlay color (12 bits)                                       |

* **Tile pictures** are size x size words, $0RGB, row by row, in the same format as the
  video memory: 128 bytes a tile at 8 x 8, 512 at 16 x 16, 2048 at 32 x 32, 8192 at
  64 x 64. A map byte picks one of up to 256 tiles. Another tile size turns the layer off.
* **Bigger tiles** make a smaller map for the same screen (a 480 x 256 window is 15 x 8
  tiles of 32, or 8 x 4 of 64) and leave room for much more detail in each picture.
* **The window** is rows top to bottom - 1 of the screen, across its whole width.
* **The layer is under the video memory.** In the window, a video memory pixel of the
  overlay color lets the layer show through, and any other color is drawn over the
  layer. So a program fills the window's video memory with the overlay color to see the
  whole layer, then draws text, a map or a message there to show it over the tiles. It
  takes that away by filling with the overlay color again.
* **Outside the map** (scrolled past its edges), the layer is black.
* **The order:** the console shows the video memory (with fill mode applied, see
  docs/advanced-graphics.md), the layer under it, then the sprites over both. The overlay
  color is compared with the pixel after fill mode, so a filled run of the overlay color
  shows the layer too.
* **The page:** the layer and the sprites are shown over IO_VIEWPAGE, the video page the
  console shows (docs/advanced-graphics.md).
* **Other modes:** the layer is ignored in modes 0-3 and the text modes.

Example: a 64 x 64 map of 16 x 16 tiles across rows 0-255, with the status bar in rows
256-271 of plain video memory, is
`$80, 16, 64, 64, sx, sy, 0, 256, map, tiles, $0F0F`. Changing sx and sy each frame
scrolls it.


The blitter: copy from memory, transparent copy, fill
-----------------------------------------------------

Modes 3, 4 and 5 add to IO_GR_BLIT_MODE's 0 (nothing), 1 (copy on the screen) and 2
(XOR on the screen). As before, set the mode and the coordinates (IO_GR_BLIT_X1 ... DY,
docs/advanced-graphics.md), then write any value to IO_GR_BLIT.

* **Mode 3: copy from memory.** The source is a picture in memory at IO_GR_BLIT_SRC
  (24 bits), IO_GR_BLIT_STRIDE bytes from one row to the next. Its region X1,Y1-X2,Y2
  (corners included) goes to DX,DY on the screen. Pixel x, y of the picture is at
  SRC + y x STRIDE + x x 2 in the 4096 color modes (a word, $0RGB, or $1RGB for a fill
  mode pixel: the whole word is copied). In modes 0-3 it is
  byte SRC + y x STRIDE + x / 2, the left pixel in the high 4 bits, as in the video
  memory.
* **Mode 4: transparent copy.** The same, but source pixels of IO_GR_BLIT_COLOR aren't
  drawn (the whole 16 bit word in modes 4-6; 4 bits in modes 0-3).
* **Mode 5: fill.** The rectangle X1,Y1-X2,Y2 of the screen (corners included) is
  filled with IO_GR_BLIT_COLOR (all 16 bits in modes 4-6, as PLOT stores them; bit 12
  is the fill bit). BASIC's FILLRECTANGLE and FILLCIRCLE draw with it. DX, DY
  and the source aren't used.

What lands outside the screen is left out, in every mode. They work in modes 0, 1, 2, 3
(960 x 544, 16 colors), 4, 5 and 6, on the page IO_DRAWPAGE selects
(docs/advanced-graphics.md). In the text modes (8, 9, 10) they do nothing.


The character plotter
---------------------

It draws a character of the machine's own font (the one the text modes use, 6 x 8
pixels: ASCII, the arrows and box pieces below $20, and the IBM PC's code page 437
characters at $80-$FF) on a graphics screen. Writing a character code (0-255) to IO_GR_CHAR draws it:

* **Where:** its top left corner is at IO_GR_BLIT_DX, IO_GR_BLIT_DY, on the page
  IO_DRAWPAGE selects.
* **Color:** IO_GR_BLIT_COLOR (13 bits in modes 4-6, bit 12 the fill bit; the same for
  the background).
* **Size:** IO_GR_CHAR_SCALE times the font's size, 1 to 8 (0 counts as 1).
* **Background:** IO_GR_CHAR_BG, the color of the character's other pixels. With bit 15
  set there is no background, and the screen shows through.
* **Edges:** whatever falls off the screen is left out.

Afterwards IO_GR_BLIT_DX has moved on 6 x scale pixels, to where the next character
goes. So a line of text is the position, color and scale set once, then each
character's code written to IO_GR_CHAR in turn. It works in modes 0, 1, 2, 3 (colors 0-15)
and 4, 5, 6; in the text modes it does nothing.


Sprites that point at their pictures
------------------------------------

A sprite (docs/advanced-graphics.md) normally has its pixels right after its 14 bytes.
If bit 6 of its +1 byte is set as well as bit 7 ($C0: shown, pixels elsewhere), +14 is
instead the address of its pixels: 24 bits, in 4 bytes. That sprite takes 18 bytes. To
animate it, change the address. Many sprites can share one picture, and nothing is
copied. Sprites with their pixels inline ($80) work as before, and the two kinds can be
mixed in one table.


IO_VIDCONSOLE and IO_TICKS
--------------------------

**IO_VIDCONSOLE** ($DFFC23) is $80 while a console that draws the screen is connected:
fconsole, qconsole (the Qt console) or nconsole. Those are the consoles that set
IO_VIDBUSY ($DFFC22, $80 while a frame is being drawn). With tconsole, or with no console, it's $00. A program waiting
for IO_VIDBUSY to avoid flicker should look at IO_VIDCONSOLE first: if it's $00,
IO_VIDBUSY will never change, so there's nothing to wait for.

**IO_TICKS** ($DFFC24, 2 bytes) counts 60 a second from when the server started, and
wraps from 65535 to 0.
* **Timing.** A program takes its timing from it, for example a frame every 2 ticks for
  30 frames a second. Subtract the last value from the new one, in 16 bits, so the wrap
  doesn't matter.
* **Reading it.** The two bytes can change between a program's reads. Read the high
  byte, the low byte, then the high byte again, and start over if the high byte has
  changed.
* **When it moves.** The server moves it on as the CPU runs (every 2000 CPU cycles or so
  it looks at the clock). A CPU stopped with STOP or STP doesn't see it change, but none
  is waiting then anyway.


Multiply and divide
-------------------

For CPUs without these instructions (the 65816, the Z80), or with slow ones. Put the
operands in IO_MATH_A (4 bytes) and IO_MATH_B (2 bytes). Then write the operation to
IO_MATH_OP, and read the results back:

| IO_MATH_OP | Does                                                                   |
|------------|------------------------------------------------------------------------|
| 1          | A = A's low 16 bits x B, unsigned: the 32 bit product                   |
| 2          | A = A's low 16 bits x B, signed (16 bit two's complement)               |
| 3          | A = A / B, unsigned, 32 bits by 16; B = the remainder                   |
| 4          | the same, signed: the quotient rounds toward 0; the remainder has the sign of A |

IO_MATH_STATUS is $80 after a division by 0, which leaves A and B as they were, and 0
otherwise. Signed $80000000 / -1, whose quotient doesn't fit, leaves A as it is with a
remainder of 0. Another value in IO_MATH_OP does nothing.


DMA: memory copies and fills
----------------------------

Copies and fills any amount of memory in one step: the job of the 65816's MVN, for any
CPU. IO_DMA_TABLE holds the address (24 bits) of a 16 byte parameter block:

| Offset | Size | What                                                     |
|--------|------|----------------------------------------------------------|
| +0     | 1    | 1 copy, 2 fill with a byte, 3 fill with a word           |
| +1     | 1    | (0)                                                      |
| +2     | 4    | the source address (24 bits used; copy only)             |
| +6     | 4    | the destination address                                  |
| +10    | 4    | the length, in bytes (24 bits used)                      |
| +14    | 2    | the fill value (a byte: its low byte; a word: low byte first) |

Writing any value to IO_DMA does it, and IO_DMA_STATUS says how it went: 0 done, $80
refused.
* **Copies** may overlap; it copies as if through a separate buffer.
* **Word fills** with an odd length end with the word's low byte.
* **Addresses** are the physical ones of the 16 MB address space, not the Z80's windows.
* **Refused, and nothing changes:** a mode other than 1-3; a range that runs past the end
  of memory ($FFFFFF); or a destination that touches ROM ($00E400-$00FFFF, $F00000-$FFFFFF)
  or the soft switches ($DFFC00-$DFFFFF). On the Z80 machine $00E400-$00FFFF is the
  Z80's system RAM, so it can be written there. The video memory ($E00000-$EFFFFF, all
  four pages) and the system RAM at $D00000-$DFEFFF can be written.


How Iron Warren uses them
-------------------------

* **The tile layer:** the maze is the layer's map, 64 x 64 tiles of 16 x 16. The view
  follows the tank by changing the scroll numbers, the hives glow by changing their map
  bytes, and a crate breaking is one map byte. Messages, the pause screen and the map
  are drawn in the video memory over the layer, and taken away with a fill.
* **The blitter's fill:** filled rectangles: the status bar, the map's squares, the title's
  background.
* **The blitter's copy from memory:** the title screen's tiles.
* **The character plotter:** all the text.
* **Sprites by pointer:** the sprites point at their pictures, so animating a drone is one
  address.
* **IO_TICKS:** the frame timing.
* **IO_VIDCONSOLE:** tells the game whether to wait for IO_VIDBUSY.
* **Multiply** (on the 65816): the level's numbers and the text's centering. The 68000
  uses its own MULU.
* **DMA** (on the 68000): clearing and filling its tables. The 65816 uses MVN.

At 8 MHz (IO_SPEED 8), driving around, the game went from 15 frames a second on the
68000 and 20 on the 65816 to its full 30 on both, and redrawing the whole view each
frame went from 4 and 2 frames a second to 30. Both still run at 30 at 4 MHz, and at
26-28 at 2 MHz. (Part of that is the game's own work, too: it now finds the way to the
tank only when the tank moves to another cell.)
