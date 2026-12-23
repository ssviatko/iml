Tiles in IML BASIC: how they work
=================================

This is the implementation reference for BASIC's tile keywords, on the 68000 (basic.s,
the end of the "sprites" section) and the 65816 (b816spr.a, the sprite worker in bank
$FE, with the file parts in b816sx.a; see docs/basic816.md, "The sprite worker"). How to
use the keywords is in the manual (BASIC_README, "Tiles", which is also HELP). The
hardware is described in docs/accelerators.md, "The tile layer". The sprite editor's
TILE MAP mode, which makes map files, is in docs/sprite-editor.md.

The hardware draws one tile layer in modes 4-6: IO_GR_LAYER ($DFFC84) holds the address
of a 24 byte parameter block, which points at a map (a byte per cell) and a tile set
(tile n at the set's address + n × size × size × 2). Where the video memory has the
overlay color, the layer shows through. BASIC keeps the parameter block in the sprite
area, and puts the tile set and the map either there too or at an address the program
gives, so that none of them moves while the hardware reads them.


Where things are
----------------

The sprite area's fixed part (docs/basic-sprites.md, "Laid out from the top down") ends
with the tile layer's fields:

| Offset in the header | Bytes | What |
|----------------------|-------|------|
| SH_LAY (3216)        | 24    | the hardware's parameter block (little endian on both CPUs) |
| SH_TCNT (3240)       | 4     | how many tiles the tile set has (0: no tile set) |
| SH_MSZ (3244)        | 4     | the tile size LOADMAP's file gave (for SAVEMAP), or 0 |

SH_SIZE was 3248, with the header at E - $0CB0 and the block at E - $0020; the sound
added SH_SDIR (3248) after them, so SH_SIZE is now 3252, the header is at E - $0CB4 and
the block at E - $0024 ([basic-sound.md](basic-sound.md)). SH_TCNT and SH_MSZ are BASIC's
own, in each CPU's byte order (big endian on the 68000). Adding the tile fields changed
the magic from "SHPS" to "SHPT" (and the sound from "SHPT" to "SHPU"), so an area set up
by an older BASIC is set up again rather than misread.

The parameter block, as BASIC uses it:

| Offset | What | BASIC |
|--------|------|-------|
| +0     | $80 on, 0 off | TILES 1 / TILES 0; RUN, NEW, CLEAR clear it |
| +1     | the tile size (8, 16, 32, 64) | TILESET (0: no tile set) |
| +2, +4 | the map's width, height | TILEMAP, LOADMAP |
| +6, +8 | scroll x, y (signed) | SCROLL |
| +10    | the window's top row | TILEWINDOW (0 to start with) |
| +12    | the row below the window | TILEWINDOW ($7FFF to start with: the hardware clips it to the screen) |
| +14    | the map's address (0: no map) | TILEMAP, LOADMAP |
| +18    | the tile set's address (0: no tile set) | TILESET |
| +22    | the overlay color | TILEKEY (0 to start with) |

spinit (a new area) clears all of it and sets +12 to $7FFF. TILES 1 writes the block's
address to IO_GR_LAYER; TILES 0, layoff and everything that turns the layer off write 0
there. The hardware reads the block every frame, so SCROLL, TILEWINDOW, TILEKEY, TILE
and the rest take effect at the next frame without telling the hardware anything.


Memory
------

TILESET and TILEMAP (and LOADMAP) take their memory with tplace:

* **No address (or 0):** in the sprite area, handed out downwards from SH_FREE like a
  shape's pixels (rounded up to even), and refused with Out of memory below SH_FLOOR.
* **An address (even, else Illegal function call):** checked by sprotect like a
  LOADSHAPES address: not the system's memory ($0-$FFFF), not BASIC's block, not the
  area's used part, not $DE8000 up (MLI_FBUFS), and not the other tile thing. If it runs
  into the area, spfloor raises the floor past its end.

A new tile set replaces the old one; the old one's memory isn't reused (in the area it
is only given back by SHAPECLEAR). The same goes for the map. sprotect's D2 says what to
leave out of the check: bit 0 the area, bit 1 the tile set, bit 2 the map, so TILESET
may land on the tile set it replaces.

The tile set and the map are protected like shapes in use: sprotect (LOADSHAPES, the
other tile keywords, SPRITEMEM address) and spblock (HIMEM, LOMEM) refuse to take them
in, naming them: "?Protected memory error (the tile map $150000-$15031F)".

SHAPECLEAR calls tclear: a tile set or map inside the area is forgotten (its fields
cleared, the layer turned off), since the area is emptied; one at an address is kept,
and spfloor keeps the floor above it if it runs into the area. SPRITEMEM address, length
sets up a new area, which forgets both (the move uses D2 = 7, so the old ones don't block
it).


The statements and functions
----------------------------

| Keyword | TX | Routine | Notes |
|---------|----|---------|-------|
| TILES   | 55 | st_tiles | 1 needs a map and a tile set (else Illegal function call). `X = TILES` is a Syntax error: TILES is only a statement |
| TILESET | 56 | st_tileset | size 8/16/32/64, count 1-256; the tiles are cleared to 0 |
| LOADTILES | 57 | tload → tfromspr | below |
| (none)  | 58 | | a dummy kwtab2 entry: 58 is a colon |
| TILEGRAB | 59 | st_tilegrab | reads the video memory directly (VIDSTART + y × 2W + 2x), off-screen pixels 0 |
| TILEROW | 60 | st_tilerow | as SHAPEROW, without "..." |
| TILEMAP | 61 | st_tilemap | w, h 1-65535, w × h ≤ 1,048,576; cells cleared to 0; SH_MSZ = 0 |
| LOADMAP | 62 | tload → tfrommap | below |
| SAVEMAP | 63 | st_savemap | below |
| TILE    | 64 | st_tile, fn_tile | statement and function: tcell finds the cell (Illegal function call outside the map) |
| MAPROW  | 65 | st_maprow | an even number of hex digits, at most 2 × the width |
| SCROLL  | 66 | st_scroll | each -32768 to 32767 (spcoord) |
| TILEWINDOW | 67 | st_tilewindow | 0 ≤ top < bottom ≤ 32767 |
| TILEKEY | 68 | st_tilekey | a color, $000-$FFF |
| TILEAT  | 69 | fn_tileat | below |

**TILEAT(x, y)** works out what the hardware draws at that screen pixel: -1 if there's
no map or tile set, or y is outside the window; otherwise the map pixel is (x + scroll x,
y - top + scroll y), -1 if that's negative or past the map, else the map byte of cell
(px / size, py / size). It doesn't look at the video memory, so it gives the layer's
tile even where something is drawn over it.

**LOADTILES path$ [, first]** and **LOADMAP path$ [, address]** share tload. The rest of
the arguments are read first (first 0-255; address even, 0 meaning the area), and for
LOADTILES there must be a tile set. The file must be BIN (else Bad file mode). It is
read whole into the free memory above D_STRTOP (lsroom: Out of memory if it doesn't
fit), the way SAVE builds files there, and then:

* tfromspr checks it is a sprite table (spcheck, as LOADSHAPES), that first + its sprite
  count ≤ the tile count, and copies each sprite whose size is the tile size into tile
  first + n. A sprite of another size is skipped and its tile left alone, so tile numbers
  stay sprite numbers, which is what the editor's map files count in. If no sprite is
  the right size, it's an Illegal function call.
* tfrommap checks the map file (below): the magic, a tile size of 8/16/32/64 that
  matches the tile set's if there is one, a width and height that aren't 0, a length of
  exactly 12 + w × h, and at most 1M cells. Only then does it take memory (tplace) and
  copy the cells, so a bad file leaves the old map as it was. SH_MSZ gets the file's
  tile size.

**SAVEMAP path$** builds the file at D_STRTOP and saves it through savecommon (type BIN,
aux 0), as SAVESHAPES does. The tile size it writes is the tile set's, or SH_MSZ if there
is no tile set, or 16 if neither says.


The map file
------------

The sprite editor's TILE MAP mode saves and opens the same format (docs/sprite-editor.md,
"Tile maps"). It is a BIN file:

| Offset | Bytes | What |
|--------|-------|------|
| +0     | 4     | "TMAP" |
| +4     | 1     | the tile size: 8, 16 or 32 (BASIC also takes 64) |
| +5     | 1     | 0 |
| +6     | 2     | the width in cells, little endian |
| +8     | 2     | the height, little endian |
| +10    | 2     | 0 |
| +12    | w × h | the cells, a byte each (a tile number), row by row from the top |

The editor's maps are at most 128 × 128 cells, and it refuses a bigger file with its own
message; BASIC's can be up to 65535 cells either way (1M cells in all). In both, cell n
is the sprite table's sprite n, counting from 0 (the editor's screen counts from 1).


RUN, NEW, CLEAR, MONITOR and a cold start
-----------------------------------------

spclear (RUN, NEW, CLEAR) turns the layer off: IO_GR_LAYER = 0 and the block's +0 = 0.
The tile set and the map stay, as shapes do, so a program being written doesn't have to
make them again on every RUN. MONITOR clears IO_GR_LAYER (the monitor's screen has no
use for it). A cold start sets up an empty area. On the 65816 without the worker
(b816spr.bin), sx_clear still clears IO_GR_LAYER.


Tokens
------

The tile keywords take TX codes 55-57 and 59-69 (TILES 55 ... TILEKEY 68 are statements,
TILEAT 69 is a function; TILE is both, as a statement at 64 and as a function through
sprftab at 64). 58 is a colon, so kwtab2 has a dummy entry there (as at 34). The byte
scanners only stop on 0, a quote, a colon and $80 up, so they skip all of these. The
statement bound (the 65816's `cmp #TX_TILEKEY+1` in b816tok.a) and the function bound
(`TX_TILEAT+1` in b816expr.a) moved up to include them.

The tiles made PACKVER 3, so an older BASIC refuses a pack that may hold them with
"?Packed by another BASIC version". The sound keywords made it 4 and the keywords after
them 5 (docs/basic-sprites.md, "Tokens"); UNPACK takes packs of version 1 to 5.


Both CPUs
---------

The 65816 worker is a routine-for-routine translation of the 68000 code. The same test
scripts ran on both and gave the same output, screenshots and saved files:

* every keyword's values and its Illegal function call cases (out of range, a bad size,
  count 0, a TILEROW of the wrong length, TILE outside the map, `X = TILES`)
* TILES writing IO_GR_LAYER; SCROLL and TILEWINDOW as TILEAT sees them; NEW turning the
  layer off and keeping the map
* TILEMAP 1000, 1001 (Out of memory), at an odd address (Illegal function call), at
  &H8000 (?Protected memory, the system's memory)
* LOADTILES without a tile set, past its end, with no sprite of the right size, and with
  a mixed table (foundry.spr's 8 × 8 sprites skipped)
* LOADMAP of a bad magic, a short file and a TXT file; a good file's cells; SAVEMAP's
  file byte for byte the same as the file loaded
* a map at &H150000: HIMEM &H15FFFF, TILESET and LOADSHAPES over it refused, naming it
* a map painted and saved by the sprite editor, loaded with its table, every checked
  cell matching, and SAVEMAP giving the editor's file back exactly
* the tokens through LIST, RENUM, PACK/UNPACK, DATA, ELSE and REM
* the manual's example (a scrolling walled field) and a layer with a window, a scroll, a
  status bar drawn over it and a circle over the tiles
* the sprite tests from before the tiles, unchanged except that the area's header is
  32 bytes lower
