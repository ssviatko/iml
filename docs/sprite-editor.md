The sprite editor
=================

A mouse-driven editor for the hardware sprites (docs/advanced-graphics.md). It works on
a table of up to 64 sprites, each 8 × 8, 16 × 16 or 32 × 32 pixels. It can load and save
single sprites and whole tables on a ProDOS volume, take the ROM's mouse cursors, and
take or put a sprite table anywhere in memory. It also makes tile maps: grids of the
table's sprites, saved and loaded as MAP files.

There are two versions that work the same: mouse/spred68.s for the 68000 and
mouse/spred816.a for the 65816. make (or make mouse) builds both.


Contents
--------

* Starting it
* The screen
* Painting
* The buttons and keys
* Files
* Tile maps
* Memory
* Tips


Starting it
-----------

It needs fconsole or qconsole (the mouse, docs/mouse.md) and the system ROM. Load it at
$20000 and run it:

    68000:   ./bload -a 20000h mouse/spred68.bin     then  G 20000
    65816:   ./bload -a 20000h mouse/spred816.bin    then  G 020000

copywarez.sh puts both on vol0 as /VOL0/MOUSE/SPRED.68 and SPRED.816; from the ROM filer
(P in the monitor), `RU /VOL0/MOUSE/SPRED.68` loads and runs it (docs/mli.md).

It starts with one empty 16 × 16 sprite. Q (or Escape, or the QUIT button) asks before
it leaves; Y leaves, any other key stays.


The screen
----------

The screen is video mode 6.

**Left: the grid.** The sprite, zoomed: 30 pixels a square for 8 × 8, 15 for 16 × 16 and 7
for 32 × 32 (that grid is 224 pixels wide, so it leaves a margin on the right and bottom).
See-through pixels show as a gray checkerboard. Over the grid the cursor is a cross;
elsewhere it's an arrow.

**Top right: the palette.** All 4096 colors, as 4 × 4 blocks of 16 × 16 squares:

* the block gives the red: 0-3 along the top row of blocks, 12-15 along the bottom;
* the row within a block gives the green;
* the column within a block gives the blue.

Click a square to paint with that color.

**Right of the palette:**

* **COLOR:** the color you paint with, and its number, $0RGB.
* **SEE-THROUGH:** the sprite's see-through color (the hardware's +12), and its number.
* **The preview:** the sprite at its real size, as the hardware draws it.

**Under the palette:**

* the buttons;
* a line with the sprite's number, how many there are and its size;
* at the bottom, a line for messages and questions.


Painting
--------

**Mouse buttons on the grid:**

| Button | Does |
|--------|------|
| left   | paints with the color |
| right  | paints with the see-through color (an eraser) |
| middle | picks the color under it, with any tool |

**The tools:**

| Tool | Key | Does |
|------|-----|------|
| PEN  | 1 | paints each square the mouse crosses while a button is held |
| LINE | 2 | a straight line from where you press to where you let go |
| RECT | 3 | a rectangle's outline, corner to corner |
| BOX  | 4 | a filled rectangle, corner to corner |
| FILL | 5 | fills the area of the color you click, joined across and down (not diagonally) |
| PICK | 6 | the color you click becomes the color |

The lit button is the tool in use.


The buttons and keys
--------------------

Each button has a key; the keys work in upper or lower case.

**Changing the sprite:**

| Button   | Key | Does |
|----------|-----|------|
| SET KEY  | K | makes the color the see-through color. The pixels that were see-through stay see-through. |
| CLEAR    | C | makes every pixel see-through |
| FLIP H   | H | mirrors the sprite left to right |
| FLIP V   | V | mirrors it top to bottom |
| SIZE     | Z | the next size: 8 × 8 to 16 × 16 to 32 × 32, then back to 8 × 8. Growing puts the sprite in the top left corner, with see-through round it; shrinking keeps the top left corner |
| UNDO     | U | undoes the last change to this sprite. Press it again to redo. |

**Moving through the table:**

| Button   | Key | Does |
|----------|-----|------|
| < PREV   | < | the sprite before |
| NEXT >   | > | the sprite after |
| ADD      | A | a new empty sprite after this one, the same size |
| DELETE   | D | deletes this sprite (not the last one left) |
| COPY TO  | O | copies this sprite to another one (see below) |

**COPY TO** asks "COPY TO SPRITE": the number of a sprite in the table, or nothing for a
new one at the end.

* **A new one:** the copy goes after the last sprite. With 64 sprites already, it says
  "THE TABLE IS FULL: 64 SPRITES" and copies nothing. Every slot has room for a 32 × 32
  sprite, so the table can only run out of room by having 64 sprites.
* **One that's there:** it asks "SPRITE n ALREADY EXISTS. REPLACE IT? (Y/N)". Y copies
  over it, and the copy takes this sprite's size and see-through color, whatever size
  the old one was. U then brings the old one back.
* A number that isn't in the table is "NO SUCH SPRITE", and this sprite's own number is
  "THAT'S THIS SPRITE".

Afterwards the copy is the sprite you're on ("COPIED TO SPRITE n"), ready to change.
Other sprites keep their numbers, so a tile map's cells don't change.

**Files and memory:**

| Button   | Key | Does |
|----------|-----|------|
| LOAD TBL | L | loads a table from a file (replaces them all) |
| SAVE TBL | W | saves the whole table to a file |
| LOAD SPR | I | loads a file's first sprite into this sprite |
| SAVE SPR | S | saves this sprite to a file |
| ROM CURS | R | the ROM's six mouse cursors (replaces them all) |
| FROM MEM | M | loads a sprite table from memory (replaces them all) |
| TO MEM   | P | puts the table into memory |
| QUIT     | Q | leaves (it asks first) |
| TILE MAP | T | the tile map (see Tile maps) |

**Undo** keeps one step, for the sprite you're on. Moving to another sprite forgets it.

**Questions on the message line** (a file name, an address, a map's size):

* The answer starts as your last one.
* Backspace deletes, Return accepts and Escape cancels.
* What the mouse does meanwhile is ignored.


Files
-----

Files are on the ProDOS volumes (vol0 ... volf; docs/mli.md):

* A name without a "/" is in the prefix, which starts as the first volume.
* A full path is "/VOLUME/DIR/NAME".
* Errors show as "MLI ERROR $xx" (docs/mli-asm.md lists them). For example, $46 means
  the file isn't there.
* Saving replaces a file of the same name.

A sprite file is a sprite table, laid out as the hardware reads it, and its file type is
BIN. A single sprite is a table of one.

| Offset | Size | What |
|--------|------|------|
| +0     | 1    | the number of sprites, 1-64 |
| +1     | 1    | 0 |
| +2     |      | the sprites, one after the other |

A sprite in the file:

| Offset | Size | What |
|--------|------|------|
| +0     | 1    | the size, 8, 16 or 32 |
| +1     | 1    | $80 (shown) |
| +2     | 1    | 1 (copy) |
| +3     | 1    | 0 |
| +4     | 4    | x, y: 0 |
| +8     | 4    | where the next sprite starts, as an offset from the file's start; 0 for the last |
| +12    | 2    | the see-through color |
| +14    |      | the pixels: size × size words, $0RGB |

Every number is little endian, on both CPUs.

To use a file in a program, load it anywhere and add the load address to each nonzero
+8 field. Then point IO_GR_SPRITE_TABLE at it.

Files are read and written 32K at a time, so a table can be bigger than 64K: 64
sprites of 32 × 32 make a file of 131,970 bytes.

The editor only reads tables like this. A file with sprites of other sizes, or whose
pixels are at pointers, is "THAT ISN'T A TABLE OF 8 X 8, 16 X 16 OR 32 X 32 SPRITES".


Tile maps
---------

A tile map is a grid of the table's sprites, all the same size: a level, a room, a
screen. Each cell holds a sprite's number. T (or TILE MAP) shows the map where the grid
was; T again (or SPRITES) goes back to the sprites. The first time, the map is 32 × 32
cells of the sprite you're on, with tiles of its size.

**The view** shows the map at its real size, from the cell at its top left: 30 × 30
cells of 8 × 8, 15 × 15 of 16 × 16 or 7 × 7 of 32 × 32. A cell whose sprite isn't in
the table, or is another size, shows as a gray checkerboard. Over the view the cursor is
a cross, and the cell under it has a frame.

**Mouse buttons on the view:**

| Button | Does |
|--------|------|
| left   | paints the cell with the sprite you're on (the brush), and every cell the mouse crosses while it's held |
| right or middle | the cell's sprite becomes the brush |

The brush must be the map's tile size: a sprite of another size is refused with "THE
MAP'S TILES ARE 16 X 16" (or 8 X 8, or 32 X 32).

**The lines:**

* Under the view: "VIEW x,y" (the cell at the view's top left), then the cell under the
  mouse and its sprite: "CELL 12,3: SPRITE 5".
* The slot line: the brush, then the map's size and its tiles' size: "SPRITE 5 OF 59
  MAP 30X14 16X16".

Sprite numbers on the screen count from 1, like the slot line. In the map and its file
they count from 0, as programs use them: SPRITE 5 is a 4 in the file.

**The buttons and keys in the map:**

| Button   | Key | Does |
|----------|-----|------|
| < PREV   | < | the sprite before (the brush) |
| NEXT >   | > | the sprite after |
| NEW MAP  | N | a new map. It asks "MAP SIZE (WIDTH,HEIGHT)": 1-128 cells each way. Every cell is the brush, and the tiles are its size. |
| FILL MAP | F | makes every cell the brush |
| LOAD MAP | L | loads a map from a file (replaces it) |
| SAVE MAP | W | saves the map to a file |
| SPRITES  | T | back to the sprites |
| QUIT     | Q | leaves (it asks first); Escape too |
| LEFT, RIGHT, UP, DOWN | the arrow keys | scroll the view half its width |

The map stays while you edit the sprites, so you can go back and forth. The map keeps its
numbers when sprites are added or deleted (ADD, DELETE, LOAD TBL), so cells can end up
showing other sprites, or the checkerboard.

**A map file** is BIN, and every number is little endian:

| Offset | Size | What |
|--------|------|------|
| +0     | 4    | "TMAP" |
| +4     | 1    | the tile size: 8, 16 or 32 |
| +5     | 1    | 0 |
| +6     | 2    | the width in cells |
| +8     | 2    | the height in cells |
| +10    | 2    | 0 |
| +12    |      | width × height bytes: the cells' sprite numbers (from 0), row by row |

A file that doesn't start "TMAP", has another tile size, or isn't exactly 12 + width ×
height bytes long is "THAT ISN'T A TILE MAP OF 8 X 8, 16 X 16 OR 32 X 32 TILES". A map
wider or higher than 128 is "A MAP IS 1-128 TILES ACROSS AND 1-128 DOWN". Either way the
map in the editor doesn't change.

To draw a map in a program, load the table and the map. For each cell, draw sprite n of
the table at (column × size, row × size), or copy its pixels with the blitter (mode 3).


Memory
------

**TO MEM** asks for an address in hex and puts the whole table there, ready for the
hardware:

* The +8 fields are real addresses.
* Point IO_GR_SPRITE_TABLE at it and turn the sprites on (IO_GR_SPRITES_ON = $80).
* The sprites are at 0, 0; a program sets their places (+4, +6).
* The address must leave room for the biggest table (64 × 32 × 32, 131,970 bytes) below
  the system buffers at $DE8000, and not overlap the editor at $20000-$9FFFF.

**FROM MEM** asks for an address and loads the sprite table there:

* It follows the +8 fields as addresses. A +8 field below the table's own address is
  taken as an offset from its start instead, so a table file loaded into memory works
  too: `./bload -a 100000h warren/warren.spr`, then FROM MEM, address 100000.
* The table can't be in the editor's own memory, $20000-$9FFFF: the editor overwrites
  it ("NOT THERE: THE EDITOR'S MEMORY, OR NOT RAM"). $A0000-$DFFBFF is free for it.
* It takes up to 64 sprites, 8 × 8, 16 × 16 or 32 × 32.
* Sprites whose pixels are at a pointer (+1 bit 6) are fine. For example, address 1090
  is the mouse cursor's own sprite (docs/mouse.md).

**The editor's memory:**

| Address    | What |
|------------|------|
| $020000-   | the program |
| $030000-   | the sprite table on the screen: the preview, then the mouse cursor |
| $040000-$0600FF | the sprites: 64 slots of 2052 bytes (room for 32 × 32) |
| $060800-   | the undo copy |
| $061000-   | the MLI's I/O buffer |
| $061400-   | the fill's stack (8K) |
| $064000-$067FFF | the tile map (up to 128 × 128 cells, a byte each) |
| $070000-$09FFFF | where files are read and written |

On the 65816, it also uses the direct page at $00D000 and a stack below $00E000.


Tips
----

* **Pick the see-through color first.** Use one the sprite doesn't need. The ROM's
  cursors and Iron Warren use $0F0F, a magenta nobody paints with. Every pixel of that
  color is see-through.
* **Erasing.** The right button erases with any tool, so RECT with the right button
  clears a frame and FILL with the right button clears a region.
* **A mouse cursor of your own:** load the ROM's cursors (R), change one, and SAVE SPR
  it. A program loads it and uses the pixels (+14 on) with MOUSE_CUSTOM: build a cursor
  record with the hot spot, the see-through color and the pixels (docs/mouse.md).
* **Undo while you work.** It covers one step, so a slip with FILL is one U away.
* **8 × 8 sprites** are good for shots and small effects. The 30 pixel squares make
  them easy to paint.
* **32 × 32 sprites** are for big things: bosses, large creatures, title pieces. To
  start one from a 16 × 16 drawing, press Z once to grow it (the drawing lands in the top
  left corner), then move or redraw it with the tools.
* **The games' sprites.** make writes each game's sprites as a table file:
  `warren/warren.spr` (Iron Warren's 19), `foundry/foundry.spr` (59 of Foundry Fall's)
  and `abyssal/abyssal.spr` (64 of Abyssal Salvage's 112: every creature and object,
  the 32 × 32 ones too, with fewer of the turned copies of the sub, fish, shrimp and
  eel). Copy one onto a volume and LOAD TBL it:

      ./filer vol0 -e -s warren/warren.spr -d WARREN.SPR

  Edits there don't go back into the games by themselves: the games' pictures are
  drawn by warrengen.py, foundrygen.py and abyssalgen.py.
