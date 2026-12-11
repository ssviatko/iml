Sprites in BASIC: a proposal
============================

New keywords for IML BASIC to define sprite pictures, put them on the screen, move and
animate them, test them for collisions and draw them into the picture. They are for
the 4096 color modes 4, 5 and 6, where the hardware sprites work
(docs/advanced-graphics.md, docs/accelerators.md). They go into both BASICs, the
68000's (basic.s) and the 65816's (b816*.a), with the same syntax, behaviour and
errors, and are tested on both.

**Status:** built, in both BASICs (December 2026). The manual (BASIC_README, "Sprites")
is the user's reference and docs/basic-sprites.md the implementation's. This document
is kept as the design record. Where the build differs from it:

* The area's header is 32 bytes at E - $0C90, not 16 at E - $0C80. The table, the
  records and the directory are where the table below says.
* The header doesn't keep a list of loaded tables. "Shapes in use" in a HIMEM/LOMEM
  error names the pixels of the shape that is in the way.
* LOADSHAPES with address 0 loads into the sprite area, so that `first` can be given
  without an address.
* The message is "?Protected memory error (what $lo-$hi)", or "... error in N (what
  $lo-$hi)" in a program. ERROR 41 prints just the message.
* SPRITEHIT compares the two sprites' pixels wherever they overlap, on the screen or off
  it.
* The TX codes are 33 and 35-54. 34 is a dummy kwtab2 entry that never matches. PACKVER
  is 2, and UNPACK takes versions 1 and 2.
* On the 65816 the worker is at $1E4000 (b816spr.a, b816spr.bin). The glue in bank $1D
  is b816sx.a. The worker calls back into BASIC through stubs (fx_) instead of never
  calling bank $1D. Bank $1C had no room for the manual's new text, so the HELP table
  moved into the worker (b816htab.a, made by b816gen.py). Without the worker, HELP
  keyword finds nothing (HELP alone still shows the manual).


The idea
--------

The keywords use two kinds of thing:

* **Shapes** are pictures: 8 × 8, 16 × 16 or 32 × 32 pixels of $RGB, with a see-through
  color. There are up to 256 of them, numbered 0-255. A program draws them with BASIC's
  own graphics and grabs them off the screen, builds them a pixel or a row at a time, or
  loads a table that the sprite editor (docs/sprite-editor.md) saved.
* **Sprites** are the hardware sprites: 63 of them, numbered 0-62. Each one shows a shape
  at a place on the screen. Many sprites can show the same shape. Changing a sprite's
  shape animates it, and only one pointer changes.

The hardware draws the sprites over the picture every frame. Moving one never touches
the picture, so nothing has to be saved and redrawn. A program can also **stamp** a
shape into the picture itself, with the blitter.

A short example, a ball bouncing round a gradient:

    10 GR(6)
    20 FILLCIRCLE(0, 0, 15, 15, &HFF0): SHAPEGRAB 0, 0, 0, 16, 0
    30 GRADRECTANGLE(0, 0, 479, 271, &H006, &H000, 0)
    40 X = 10: Y = 100: DX = 3: DY = 2
    50 SPRITES 1: SPRITE 0, 0, X, Y
    60 FRAME
    70 X = X + DX: IF X < 0 OR X > 464 THEN DX = -DX
    80 Y = Y + DY: IF Y < 0 OR Y > 256 THEN DY = -DY
    90 SPRITEMOVE 0, X, Y
    100 IF INKEY$ = "" THEN 60
    110 SPRITES 0: TEXT(9)

Line 20 draws a yellow ball in the corner and makes it shape 0: 16 × 16 from 0,0, with
black see-through. Line 30 paints over it. Line 50 turns the sprites on and shows sprite
0 as shape 0. FRAME waits for the screen to be drawn, so the ball moves once a frame and
doesn't tear.


The keywords
------------

As with the other graphics keywords, the brackets round the arguments can be left out
(SPRITE 0, 1, X, Y). Every number is checked. One out of range is an Illegal function
call, as elsewhere in BASIC.

### Turning sprites on and off

**SPRITES 1 / SPRITES 0**
:   Turn the hardware sprites on or off (IO_GR_SPRITES_ON). While they're off, no sprite
    shows, but each keeps its shape and place. As DITHER does, it takes 0 or 1, and
    SPRITES(1) works too.

### Shapes

**SHAPE n, size [, key]**
:   Make shape n (0-255) an empty picture of size × size (8, 16 or 32). Every pixel is
    the see-through color key ($000-$FFF; $F0F if it isn't given). If shape n already
    exists, it is replaced. Sprites that show it go on showing the new picture.

**SHAPEPLOT n, x, y, c**
:   Set pixel x, y of shape n (0 to size-1) to color c. A pixel set to the shape's key is
    see-through.

**SHAPEROW n, row, pixels$**
:   Set a whole row of shape n from a string: three hex digits for each pixel, or "..."
    for a see-through one. The string must be exactly size × 3 characters. With DATA, a
    shape can be typed into the program:

        100 SHAPE 1, 8, &H000
        110 FOR R = 0 TO 7: READ P$: SHAPEROW 1, R, P$: NEXT
        120 DATA "......FFFFFFFFFFFF......", ...

**SHAPEGRAB n, x, y [, size [, key]]**
:   Make shape n from the screen: the size × size square whose top left corner is x, y.
    size is 16 if it isn't given. key is the see-through color. If it isn't given, the
    shape keeps its old key, or gets $F0F if it is new. Pixels off the screen come in as
    key. This works only in modes 4-6. In modes 0-2 it is an Illegal function call.

**LOADSHAPES path$ [, address [, first]]**
:   Load a sprite table file from the sprite editor (a BIN file, docs/sprite-editor.md)
    into memory at address, and make its sprites shapes first, first+1, ... (first is 0
    if it isn't given). Each sprite in the file becomes a shape with its own size and
    key. The game tables load this way: for example abyssal.spr, with 64 sprites,
    becomes shapes 0-63.

    The table stays where it was loaded, and the shapes use its pixels there: nothing is
    copied. So a table can be as big as the free memory, up to the largest the editor
    makes (64 sprites of 32 × 32, 131,970 bytes). A program makes room for one by
    lowering HIMEM:

        10 HIMEM &H14FFFF
        20 LOADSHAPES "/VOL0/GAME.SPR", &H150000

    The address must be even. Without an address, the table goes into the sprite area's
    free memory (see "Where things live"), which suits small tables.

    **Protected memory.** Before reading anything, LOADSHAPES works out where the file
    would end (from its length) and checks that range. If the range would overwrite
    protected memory, it stops with a "?Protected memory" error (ERR 41, a new error),
    and nothing is read. Protected memory is:

    | Range | What |
    |-------|------|
    | $000000-$00FFFF | the system's RAM: vectors, stacks, direct pages, the MLI's and the system ROM's memory |
    | LOMEM-HIMEM | the current BASIC block: the program and its variables |
    | the sprite area's used part | its tables, and the pixels of shapes made with SHAPE and SHAPEGRAB |
    | $178000-$17FFFF | the file buffers, the filer's and the editor's buffers |
    | $180000 up | video memory, the soft switches and the ROMs |

    The direct-mode message names the range that is in the way. For example, `?Protected
    memory error: BASIC's block ($010000-$15FFFF)` comes up when HIMEM wasn't lowered
    first. In a program, ON ERROR GOTO can catch ERR 41 as usual.

    Loading over memory that an earlier LOADSHAPES used is allowed. Any shape whose
    pixels were in the range being overwritten is forgotten first, and any sprite showing
    one of those shapes is hidden. That way no shape is ever left pointing at the wrong
    pixels.

    * A file that isn't BIN is a Bad file mode error.
    * A file that isn't a sprite table of 8 × 8, 16 × 16 or 32 × 32 sprites is an
      Illegal function call.
    * Running past shape 255 is an Illegal function call.

    These three are checked after the file is read: the memory at address has changed,
    but no shape has.

**SAVESHAPES path$ [, first [, count]]**
:   Save shapes first ... first+count-1 as a sprite table file the editor can open. The
    defaults are 0 and every shape from first up to the last one that exists. A missing
    shape in the range is an Illegal function call. The file is replaced safely, as SAVE
    does.

**SHAPECLEAR**
:   Forget every shape and hide every sprite. This is the only way to get back the
    sprite area's memory of shapes that were replaced by bigger ones (see Memory). Tables
    that LOADSHAPES put elsewhere stay in memory, but no shape uses them any more.

**SHAPESIZE(n)**
:   A function: shape n's size (8, 16 or 32), or 0 if it doesn't exist.

### Sprites

**SPRITE n, shape, x, y [, mode]**
:   Show sprite n (0-62) as the shape, with its top left corner at x, y. The mode is 1
    (copy, the default) or 2 (XOR with what's under it). x and y are in the current
    mode's pixels, from -32768 to 32767. A sprite partly or wholly off the screen is
    fine. Using a shape that doesn't exist is an Illegal function call.

**SPRITEMOVE n, x, y**
:   Move sprite n. Nothing else changes, and it doesn't have to be shown.

**SPRITESHAPE n, shape**
:   Give sprite n another shape, which can be another size. This is how a sprite is
    animated: give it frames 10, 11, 12, 11 in turn.

**SPRITEHIDE [n]**
:   Hide sprite n, or every sprite if n isn't given. It keeps its shape and place.

**SPRITESHOW n**
:   Show sprite n again.

**SPRITEX(n), SPRITEY(n)**
:   Functions: where sprite n is.

**SPRITEHIT(a, b)**
:   -1 if sprites a and b touch, otherwise 0. "Touch" means that at least one pixel of
    the screen has a pixel of both that isn't see-through. It is exact, not just the two
    squares overlapping, so a round ball misses the corner of another. A hidden sprite
    touches nothing.

**SPRITEHIT(a)**
:   The lowest numbered sprite that touches sprite a, or -1 for none. Bullets go in the
    lowest numbers, so they are found first.

        200 H = SPRITEHIT(0): IF H >= 0 THEN SPRITEHIDE H: SCORE = SCORE + 10

### Drawing a shape into the picture

**STAMP shape, x, y [, opaque]**
:   Draw the shape into the picture at x, y with the blitter (IO_GR_BLIT_MODE 4, a
    transparent copy from memory). The see-through pixels are left out. With opaque = 1
    they are drawn too (mode 3). What lands off the screen is left out. A stamp stays
    put: it is part of the picture, as PLOT is. It works only in modes 4-6. In modes 0-2
    it does nothing, as GRADRECTANGLE does. Tiles and backgrounds are drawn this way, and
    so are the marks a sprite leaves behind.

### Timing

**FRAME**
:   Wait until the console has finished drawing the next frame. Changes made right
    after FRAME are all on screen together in the frame after, so moving many sprites
    doesn't tear. With fconsole or nconsole it waits for IO_VIDBUSY to go from $80 to
    $00. With no console that draws the screen (IO_VIDCONSOLE $00), it waits for the
    next tick of IO_TICKS (1/60 s). Ctrl-Z stops it.

**TICKS**
:   A function: the IO_TICKS counter, which goes up 60 times a second and wraps at
    65536. Use it to time a game whatever the CPU speed:
    `T = TICKS: ... : IF (TICKS - T) AND 65535 >= 6 THEN ...`.

### Memory

**SPRITEMEM address**
:   Use a sprite table that is already in memory at address: its sprites become shapes
    0, 1, ... with their own sizes and keys, in place, exactly as if LOADSHAPES had just
    loaded it there. The user can load the table themselves, by any of these:
    * the bload utility: `bload -a 150000h abyssal/abyssal.spr`;
    * the ROM filer's L command (FILER);
    * the sprite editor's TO MEM;
    * POKEs, or a machine language routine.

        10 HIMEM &H14FFFF
        20 FILER                     (L: load GAME.SPR at $150000, then Q)
        30 SPRITEMEM &H150000

    The table must be in the editor's format (docs/sprite-editor.md): a count of 1-64,
    then the sprites one after the other, each 8 × 8, 16 × 16 or 32 × 32 with its pixels
    inline. A file's +8 "next" fields are offsets from the table's start, and the
    editor's TO MEM writes real addresses. Each sprite must follow the one before, so
    SPRITEMEM can tell which kind each field is, and it takes either. It doesn't
    change the table.

    The range from address to the table's end is checked like a LOADSHAPES range, but
    for the whole table, after reading its count and sizes:
    * a table in protected memory is a ?Protected memory error, naming the range;
    * a count, size or next field that's wrong is an Illegal function call.

    In either case no shape changes. Shapes from 64 up stay as they were, and so does the
    sprite area. A sprite showing one of the replaced shapes shows the new picture.

**SPRITEMEM address, length**
:   Move the sprite area (see below) to address, with that many bytes. The length must
    be 4K-1M. This does a SHAPECLEAR. The area is checked against the same protected
    memory as LOADSHAPES (except the old area itself), and an overlap is a ?Protected
    memory error.

HIMEM and LOMEM also check that the new block doesn't take in a table that shapes are
using, or the sprite area. If it does, they give a ?Protected memory error. So the
`HIMEM &H14FFFF` above can't be undone by mistake while the table at $150000 is in use.


Where things live
-----------------

### The sprite area

The shapes and the hardware's sprite table live in **the sprite area**. By default it is
$170000-$177FFF (32K): free memory between BASIC's default block and the file buffers.
HELP already describes $170000 as free, so the manual and HELP must now say that sprites
use it. The manual's MLIST, PACK and INGEST examples use $170000 too. They still work when
no shapes are in use, but the examples should move to an address that doesn't clash.

The area is outside BASIC's block on purpose:

* The hardware and the sprite records point at the shapes' pixels, so the pixels must
  never move. BASIC's strings and arrays do move.
* A program can't run out of string space because of sprites, or the other way round.

The area's layout puts the fixed parts at the **top** and allocates downwards from
them, so the bottom of the area is the last part to be used:

| From the area's end | Size  | What |
|---------------------|-------|------|
| -$0C90              | 32    | header: "SHPS", the start, the length, the floor, where the free memory ends |
| -$0C70              | 2     | the hardware's sprite table: the count (63), a pad byte |
| -$0C6E              | 1134  | 63 sprite records of 18 bytes, linked in order by their +8 |
| -$0800              | 2048  | the shape directory: 256 entries of 8 bytes (size, pad, key, address) |
| below -$0C90        | ...   | the pixels of SHAPE, SHAPEGRAB and of tables loaded without an address, allocated downwards |

The **floor** is the lowest address the area may use, normally its start. A table that
LOADSHAPES puts at an address may run into the area's unused bottom part. That is
allowed, and the floor rises to just past the table's end.

This is what lets the biggest table load at $150000. 131,970 bytes from $150000 end at
$170381, 898 bytes into the default area ($170000). The floor moves to $170382, and the
area still has about 28K for SHAPE and SHAPEGRAB. A load is refused only when it would
reach memory below the area's free end that is already in use.

SHAPECLEAR and SPRITEMEM address, length set the floor back to the start, unless a
loaded table that shapes still use is in the way. (After SHAPECLEAR no shape uses one,
so the floor does go back to the start.)

The sprite records use the hardware's "pixels at a pointer" form (+1 bit 6, the
pixels' address at +14; docs/accelerators.md). So SPRITE and SPRITESHAPE just copy the
shape's size, key and address into the record. No pixels move.

The table always holds all 63 records, linked in order, and a hidden sprite has +1 = 0.
The hardware draws them in number order, so a higher number is on top. The table never
has to be rebuilt.

In a 32K area, about 29K is left for pixels after the table and directory. That holds
57 shapes of 16 × 16, 14 of 32 × 32 or 230 of 8 × 8, or a mix. Out of room is an
Out of memory error. Big sets don't need a bigger area: they're loaded at an address
(LOADSHAPES path$, address), so the area holds only what the program makes itself.

Replacing a shape with one of the same size or smaller reuses its memory. A bigger one
gets new memory, and the old memory is only freed by SHAPECLEAR. This keeps the
allocator a pointer that only goes down.

Where the area is (its address and length) is kept in BASIC's internal variables, so a
warm start finds it. The area and loaded tables are not part of the block, so
bsave'ing the block doesn't save the shapes. A program loads its shapes when it starts.

The directory records each shape's pixel address, so the protected memory check knows
exactly which loaded tables are still in use. A table counts as in use from its first
used shape's pixels to its last's. LOADSHAPES also keeps the start and length of each
loaded table (up to 16) in the area's header, so the check can name the table that is in
the way.

### The 68000 and byte order

The sprite records, the directory and the shapes' pixels are all little endian. The
hardware wants that on both CPUs, and the sprite editor's files are that way too. The
68000 BASIC swaps bytes (ror.w #8) when it writes x, y, keys, addresses and pixels, and
when it reads them back (SPRITEX, SHAPEGRAB, SPRITEHIT). The 65816 stores them as they
are. A sprite table file is the same on both machines.


When things happen
------------------

| Event | Sprites | Shapes |
|-------|---------|--------|
| cold start (B / Z) | all hidden, SPRITES 0, the area back to its default | all gone (loaded tables are forgotten, not erased) |
| RUN, NEW, CLEAR | all hidden, SPRITES 0 | kept |
| warm start (W / ZW) | as they were | kept |
| an error or Ctrl-Z (BASIC goes to text mode 9) | as they were (no sprite shows in text) | kept |
| MONITOR / BYE | SPRITES 0 | kept |
| GR(mode) | as they were | kept |

Keeping the shapes over RUN means a program under development doesn't reload them on
every run. A program that wants a clean start does SHAPECLEAR.

GR doesn't move the sprites. Coordinates are in the mode's own pixels, so a program that
changes mode places them again.


The mouse cursor
----------------

The ROM's mouse cursor is a sprite (docs/mouse.md). It is linked after the last sprite
of a program's own table. BASIC has no mouse keywords yet, but this design leaves room
for them:

* BASIC uses 63 sprites, not 64, so the cursor can be the 64th.
* BASIC's table goes to the hardware before any MOUSE_ON, so the ROM leaves it alone.
* A later MOUSE ON would put MOUSE_SPRITE's address in record 62's +8 and count 64, so
  the cursor draws over everything.

Mouse keywords (MOUSE ON/OFF, MOUSEX, MOUSEY, MOUSEB, MOUSESHAPE) would be a proposal of
their own. With them, the sprite editor's cursors could be loaded as shapes too.


Fitting it into BASIC
---------------------

### Keyword tokens are full

Both token spaces are used up:

* The one byte tokens $80-$FE hold 127 keywords.
* The two byte tokens ($FF then TX_...) hold 32, TX_TIMEGET (1) to TX_SLEEP (32).
  basic.s limits them to 1-32 so the second byte "never looks like another token, a
  quote, a colon or an end of line".

The tokenizer, LIST, the statement dispatch and the expression code already read the
byte after $FF as a TX code. The danger is the scanners that step through a line a byte
at a time: the ones that look for the next statement, ELSE, ENDIF, WEND, DATA and labels.
A second byte of 34 (") or 58 (:) would fool them, and so would one of $80 or more.

The proposal: **let TX codes run on to 33 and 35-57.** None of those is 0, a quote, a
colon or $80+, and they stop before `;`, `?` and the letters. That gives 24 more codes,
enough for the 21 keywords here, with three to spare. The range does include `'`, `*`
and the digits, so every byte-at-a-time scanner must be checked on both CPUs for those
too: one that takes `'` for REM, `*` for a label, or digits after THEN for a line number
would go wrong. Then the comment and the
ranges in st_ dispatch change to match (TX_SLEEP is the last statement now, so the "bhi"
checks need care).

New keywords go at the end of kwtab2, so the existing ones keep their numbers:

* A program PACKed or SAVEd by today's BASIC still loads.
* A program that uses sprites gives "Packed by another BASIC version" on an older BASIC.
  This is the intended guard: the pack records which keyword set made it.

If 24 codes are ever not enough, the next step is a third prefix, $FF $3B (59, `;`) then
a byte. That isn't needed here.

The 21 keywords:

* statements: SPRITES, SPRITE, SPRITEMOVE, SPRITESHAPE, SPRITEHIDE, SPRITESHOW, SHAPE,
  SHAPEPLOT, SHAPEROW, SHAPEGRAB, LOADSHAPES, SAVESHAPES, SHAPECLEAR, STAMP, SPRITEMEM,
  FRAME
* functions: SHAPESIZE, SPRITEX, SPRITEY, SPRITEHIT, TICKS

### The 68000

A new section in basic.s, "sprites", after the graphics and gradients:

* the statements and functions;
* a shape lookup (number to directory entry, with the size check);
* the record writer;
* the collision test;
* the .spr reader and writer.

LOADSHAPES and SAVESHAPES use the file module's MLI calls, the LOAD/SAVE buffer at
$17A400, and SAVE's safe replace (SAVETEMP, then rename).

Guess: 3-4K of code. The 68000 BASIC has no size squeeze.

### The 65816

This is where space matters. Bank $1D holds BASIC's code (42,745 bytes now) and then
the MLI's core (11,491). That leaves **11,293 bytes**, and the MLI's start moves up as
BASIC grows. The 65816 code runs about 2.4 times the 68000's, so 3-4K of 68000 code is
7-10K: all but the last of what's free.

The proposal splits the work in two:

* **Parsing, in bank $1D** (b816spr.a, prefix sp_): each keyword reads its arguments with
  the usual evaluators into d0-d7, checks them and calls the worker. About 2K.
* **The work, in bank $1E** (b816spw.a, prefix sw_), above the editor (which ends at
  about $1E1C42; there's about 57K free up to the system ROM):
  * the collision test;
  * SHAPEGRAB and SHAPEROW;
  * table and directory upkeep;
  * the .spr checks and copies;
  * STAMP's blitter set-up.

  It's entered with JSL through a small jump table at a fixed address (say $1E2000), and
  returns with RTL and the carry for an error, with the error number in A. It reads
  arguments only from the pseudo registers and touches memory only through long
  pointers, so it never calls back into bank $1D. The direct page is BASIC's (BDP), and
  DB doesn't matter.

* File I/O stays in bank $1D, because the MLI trampoline and parameter tables
  (b816file.a, $000F00/$000FF0) are there. LOADSHAPES opens the file and gets its length
  (GET_EOF), then calls the worker to check the range against protected memory. It reads
  the file to its address with READ in 32K pieces (as the sprite editor does, crossing
  banks), and the worker then checks the table and makes the shapes. The 68000 does the
  same in one READ.

* make and 65816.c: assemble b816spw.a to its own .bin, load it at its address (as
  edit816.bin is loaded), and check a signature ("IMLSPRWK" at +8), as the editor and MLI
  do. A missing worker makes the sprite keywords an Illegal function call, not a crash.

The usual 65816 rules apply (docs/basic816.md):

* soft switches are written 8 bits at a time;
* `[dp],y` to cross banks;
* `lda+2 0,x` where absolute is meant;
* flags saved round POP32.

### HELP and the manual

* BASIC_README gets a "Sprites" section after Graphics: these keywords, the sprite area,
  the table of when things happen, and the example.
* HELP has a line or two for each keyword, and the memory notes in HELP and the manual
  ("$170000 is free") change.
* b816gen.py builds the 65816's HELP and manual from basic.s, so the two can't drift
  apart.


Testing, on both CPUs
---------------------

Every test runs on the 68000 and the 65816 with the same program, in the scratch volume.
Both machines must give the same results, the same screenshots and the same files.

1. **Tokens.** Each new keyword types, LISTs, EDITs, RENUMs, PACKs and UNPACKs back
   unchanged.
   * A program with the TX codes next to quotes, colons, ELSE, DATA and labels runs and
     LISTs correctly. This is the check on the scanners.
   * Old packs still load.
   * A pack made by the new BASIC is rejected by the old one.
2. **Shapes.**
   * SHAPE, SHAPEPLOT and SHAPEROW (with "...") at all three sizes, checked by PEEKing
     the directory and the pixels.
   * SHAPEGRAB at the screen's edges in modes 4, 5 and 6, with off-screen pixels coming
     in as key.
   * SHAPESIZE.
3. **Files.**
   * LOADSHAPES of abyssal.spr, foundry.spr, warren.spr and an editor file of all-32 ×
     32 sprites, both into the area and at an address. The all-32 × 32 file (131,970
     bytes) loads at $150000 after HIMEM &H14FFFF and runs into the default area: the
     floor moves, and SHAPE still works after it.
   * Protected memory: loading at $150000 without lowering HIMEM; at $00F000; ending
     at or past $178000; over the area's tables; over SHAPE pixels; at an odd address.
     Each gives ?Protected memory (ERR 41, with the right range in direct mode), and a
     PEEK check shows that nothing was written.
   * SPRITEMEM address on a table put there by bload, by FILER's L and by the
     sprite editor's TO MEM (real addresses in +8), and at $150000 after HIMEM
     &H14FFFF: the shapes are the same as LOADSHAPES gives. A bad count, size or +8 is an
     Illegal function call. A table inside BASIC's block, below $10000 or over $178000
     is ?Protected memory. In each case no shape has changed.
   * Loading a second table over the first: the first's shapes are forgotten and its
     sprites hidden. HIMEM back up over a table in use: ?Protected memory.
   * SAVESHAPES then LOADSHAPES at another first is byte for byte the same, and the
     sprite editor loads SAVESHAPES's file (all 64 slots equal).
   * A file saved on one CPU loads on the other.
   * The errors: not BIN, a bad table, past 255, Out of memory. After each, no shape has
     changed.
4. **Sprites.**
   * SPRITE / SPRITEMOVE / SPRITESHAPE / SPRITEHIDE / SPRITESHOW in each mode, checked by
     screenshots (shot.py): partly off screen, XOR, overlaps in number order.
   * SPRITEX / SPRITEY.
   * 63 sprites shown at once.
5. **Collisions.**
   * Two round shapes whose squares overlap but whose pixels don't: 0.
   * One pixel of overlap: -1.
   * Hidden sprites, SPRITEHIT(a) giving the lowest number, all sizes mixed.
6. **STAMP**, see-through and opaque, at the edges. It does nothing in modes 0-2.
7. **FRAME and TICKS.**
   * A loop of 120 FRAMEs takes about the console's frame time × 120 with fconsole.
   * With tconsole it takes about 2 s (by TICKS).
   * Ctrl-Z stops FRAME.
8. **Memory.**
   * SPRITEMEM's overlap checks: the block, $178000, video memory, a loaded table in
     use.
   * The area survives a warm start, and a cold start resets it.
9. **The table above.** RUN, NEW, CLEAR, errors, MONITOR and the warm start each leave
   the sprites and shapes as the table says.
10. **Speed.** A test program moves and collision-tests 32 sprites every frame at
    IO_SPEED 8 on both CPUs. This makes sure the keywords are quick enough for a BASIC
    game.

And a demonstration program, docs/examples/sprites.bas: shapes loaded from a file, a
player steered with the arrow keys, things to catch, and STAMP for the background. It is
given in the manual and run on both machines.


Questions to settle
-------------------

1. **63 sprites, keeping the 64th for a mouse cursor.** Recommended: yes, so mouse
   keywords can come later without changing programs.
2. **The default area at $170000, 32K.** Recommended: yes. Big tables go wherever the
   program makes room (LOADSHAPES at an address), so the default block can stay as it
   is.
6. **?Protected memory as an error, not a warning that carries on.** Overwriting BASIC's
   block or the file buffers would crash BASIC or damage a file, so LOADSHAPES refuses
   and says which range is in the way. ON ERROR can catch it. A program that really
   means it can lower HIMEM first. Recommended: an error.
3. **Shapes surviving RUN.** Recommended: yes (see "When things happen").
4. **The 65816 split into bank $1D parsing and a bank $1E worker.** Recommended: yes.
   Doing it all in bank $1D would fit today, but it would leave about 2K for anything
   that comes after.
5. **Names.** Most of the keywords start with SPRITE or SHAPE (SPRITEMOVE, not
   MOVESPRITE), so they sort together in HELP KEYWORDS. LOADSHAPES and SAVESHAPES follow
   LOAD, SAVE and LOADTEXT instead. STAMP and FRAME are short on
   purpose. Names are easy to change before anything is built.
