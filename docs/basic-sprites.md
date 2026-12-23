Sprites in IML BASIC: how they work
===================================

This is the implementation reference for BASIC's sprite keywords, on the 68000
(basic.s, the "sprites" section at the end of the file) and the 65816 (b816sx.a in
bank $FD, b816spr.a in bank $FE; see docs/basic816.md, "The sprite worker"). How to use
the keywords is in the manual (BASIC_README, "Sprites", which is also HELP). The
design discussion and the reasons behind it are in docs/basic-sprites-proposal.md.

Shapes are pictures, numbered 0-255: 8 × 8, 16 × 16 or 32 × 32 pixels of $0RGB, with one
see-through color (the key). Sprites are the hardware's sprites, numbered 0-62. Each one
shows a shape. The hardware (docs/accelerators.md) reads a table of 18 byte records
from the address in IO_GR_SPRITE_TABLE and draws the ones that are switched on, in
order, over the picture. BASIC keeps that table, the shape directory and the shapes'
pixels in memory outside its own block, so that none of them ever moves.


The sprite area
---------------

The sprite area is D_SPRLEN bytes at D_SPRAREA (internal variables at D+492 and D+496,
so a warm start finds them). By default it is $DD8000-$DDFFFF, 32K at the top of the
asset area ($D00000-$DDFFFF, between BASIC's default block and the system's bank $DE).
SPRITEMEM address, length moves it; ASSETMEM address moves it so that its last byte is
address (the length stays), and the function ASSETMEM gives its last byte ($DDFFFF by
default). Shapes, tiles and sounds without an address are given out from the top of the
area down, and the area can grow down to HIMEM + 1 (SH_FLOOR, below). It must be
4K to 1M long, even, and end at or below $DE8000 (MLI_FBUFS, the file buffers). spaddr checks
D_SPRAREA and D_SPRLEN each time and uses the default if they aren't sensible (for
example in a block saved by an older BASIC).

### Laid out from the top down

The area's fixed parts are at its top, counted back from its end E:

| Address              | Bytes | What |
|----------------------|-------|------|
| E - $0CB4 (SH_SIZE)  | 32    | the header (below) |
| E - $0C94 (+SH_TAB)  | 2     | the hardware's sprite table: the count (63, or 64 while the mouse is on), a pad byte |
| E - $0C92 (+SH_REC)  | 1134  | 63 sprite records of 18 bytes |
| E - $0824 (+SH_DIR)  | 2048  | the shape directory: 256 entries of 8 bytes |
| E - $0024 (+SH_LAY)  | 24    | the tile layer's parameter block ([basic-tiles.md](basic-tiles.md)) |
| E - $000C (+SH_TCNT) | 4     | the tile set's tile count (0: no tile set) |
| E - $0008 (+SH_MSZ)  | 4     | the tile size LOADMAP's file gave (for SAVEMAP), or 0 |
| E - $0004 (+SH_SDIR) | 4     | where the sound directory is, or 0 ([basic-sound.md](basic-sound.md)) |
| below E - $0CB4      | ...   | pixels (and tile sets, maps, the sound directory and sounds), handed out downwards |

The header:

| Offset | What |
|--------|------|
| +0     | "SHPU" (SPMAGIC), so BASIC can tell a set-up area from garbage ("SHPS" before the tiles and "SHPT" before the sound, so an older area is set up again) |
| +4     | SH_START: the area's start (D_SPRAREA when it was set up) |
| +8     | SH_LEN: its length |
| +12    | SH_FLOOR: the lowest address the area may hand out |
| +16    | SH_FREE: the free memory's top end; everything from here up to E is in use |
| +20    | SH_RAISE: the floor as things at an address have raised it (0: not raised) |
| +24    | SH_OFREE: SH_FREE as it was before the last SHAPECLEAR (tinarea) |
| +28    | 4 bytes, zero (spare) |

The header, the directory, SH_TCNT, SH_MSZ and SH_SDIR are BASIC's own, in each CPU's byte order:
big endian on the 68000, little endian on the 65816. The sprite table, its records, the
tile layer's block and the pixels are little endian on both, because the hardware reads
them. So are the sprite editor's
files.

A sprite record (as the hardware reads it):

| Offset | What |
|--------|------|
| +0     | the size: 8, 16 or 32 (0: no shape yet) |
| +1     | $C0 shown (bit 7) with the pixels at a pointer (bit 6), or 0 hidden |
| +2     | 1 copy, 2 XOR |
| +3     | the number of the shape it shows (free for software; BASIC's) |
| +4, +6 | x, y: signed 16 bits |
| +8     | the next record's address (0 in the last) |
| +12    | the see-through color |
| +14    | the pixels' address |

The 63 records are linked in order once, by spinit. A hidden sprite has +1 = 0, so
SPRITEHIDE, SPRITESHOW and the RUN/NEW/CLEAR clean-up only change that byte. The 64th
hardware sprite is left for the mouse cursor: while MOUSE ON is in effect, sprhw puts
the system ROM's cursor sprite (D_MCUR) in the last record's +8 and makes the count 64;
MOUSE OFF puts back 0 and 63.

A directory entry:

| Offset | What |
|--------|------|
| +0     | the size: 8, 16 or 32, or 0 for no shape |
| +1     | 1 if the pixels were handed out to this shape by SHAPE or SHAPEGRAB (it may reuse them); 0 if they are part of a loaded table |
| +2     | the see-through color |
| +4     | the pixels' address |

SPRITE and SPRITESHAPE copy the size, key and pixel address from the directory into
the record, and put the shape's number in +3. Pixels are never copied. When a shape is
replaced, every record whose +3 is that shape is written again (sprefresh), so sprites
showing it show the new picture at once.

### Handing out memory downwards

Pixels are handed out from SH_FREE downwards. shpalloc subtracts the size (128, 512 or
2048 bytes) from SH_FREE. If the result would be below SH_FLOOR, that is an Out of
memory error. A table that LOADSHAPES puts in the area (no address, or 0) is handed
out the same way, as one block the length of the file, and its shapes point into it.
SH_FREE only ever goes down. Memory comes back all at once, when SHAPECLEAR (or
SPRITEMEM address, length) sets SH_FREE back to the header, SH_RAISE to 0 and
recomputes SH_FLOOR.

### The floor and HIMEM

SH_FLOOR is recomputed by spsetfl each time sparea finds the area (so after every
HIMEM): it is the larger of SH_RAISE and the base. The base is HIMEM + 1 rounded up to
even if that is at or below SH_START, else SH_START. So with HIMEM lowered, the area
grows down to just past it, and shapes, tile sets, maps and sounds without an address
can use all of that memory. HIMEM and LOMEM (spblock) refuse a range overlapping
min(SH_START, SH_FREE) to E - 1, so HIMEM can't be raised into memory the area has
handed out; after SHAPECLEAR it can.

FRE(1)-FRE(5) (spfre) report the use: the shapes' pixels (pixbytes of each shape that
owns its memory, or the table's length), the tile set and map (tsrange, tmrange), the
sounds (their lengths, plus the 5,120 byte directory if any), E - base, and SH_FREE -
SH_FLOOR. The 65816 calls it in the worker through +92 sw_fre.

Replacing a shape reuses its memory if the shape owns it (+1 = 1) and the new size is
no bigger. Anything else gets new memory, and the old is lost until SHAPECLEAR. That
keeps the allocator a single pointer, with no free list and no fragmentation to manage.
Programs make their shapes once, at the start.

The point of going downwards is that **the area's bottom is the last part to be used**,
so the memory just below the area and the area's unused bottom form one free run. A
table loaded at an address may run on into the area, as long as it stays below
SH_FREE. When it does, spfloor raises SH_FLOOR to just past the table's end (rounded up
to even), so later shapes can't be handed out on top of it. More generally, any range
put at an address that starts below SH_FREE raises SH_RAISE (and SH_FLOOR) past its
end.

The standard case is the biggest table the editor makes, 64 sprites of 32 × 32 (131,970
bytes), loaded at $DB8000 with HIMEM at $DB7FFF:

    $DB8000            the table                                  (LOADSHAPES at an address)
    $DD8000            the area's start
    $DD8381            the table's last byte
    $DD8382            SH_FLOOR, raised past the table
       ...             free: 28,618 bytes, about 13 shapes of 32 x 32
    SH_FREE            shapes made by SHAPE and SHAPEGRAB, going down
    $DDF34C            the header (E - $0CB4)
    $DDF36C            the sprite table, the records, the directory, the tile layer
    $DDFFFF            E - 1

If shapes had already been handed out below $DD8382, the load would be refused with
"?Protected memory error (the sprite area $lo-$DDFFFF)", and nothing read. SHAPECLEAR
first, then the load works.

The raised floor only goes up. It goes back down only on SHAPECLEAR, SPRITEMEM
address, length, and a cold start, when no shape uses a loaded table any more. SHAPECLEAR
keeps tile sets, maps and sounds at an address, and they raise it again.

### When the header is lost

sparea checks the magic, the start and the length each time a keyword needs the area. If
they don't match D_SPRAREA and D_SPRLEN, for example because a PACK or a POKE wrote over
the header, it sets up an empty area (spinit). Every shape is forgotten and every sprite
hidden. That is the same as SHAPECLEAR, and never a crash.


Protected memory
----------------

Before LOADSHAPES reads a file, it gets the file's length (GET_EOF) and checks the range
address to address + length - 1. SPRITEMEM address checks the whole table after
reading its count and sizes. SPRITEMEM address, length checks the new area. The check
(sprotect) refuses:

| Range | Called in the message |
|-------|-----------------------|
| $000000-$00FFFF | the system's memory |
| BASIC's block, LOMEM (A6) to HIMEM | BASIC's block |
| the sprite area's used part, SH_FREE to E - 1 | the sprite area |
| $DE8000 and up (MLI_FBUFS: the buffers, I/O, video and ROM) | buffers, video and ROM |

For SPRITEMEM address, length the old area is left out of the check, because it is
being given up.

Overwriting shapes from an earlier LOADSHAPES is allowed. spforget forgets every shape
whose pixels are in the range, and hides every sprite showing one, before the file is
read. So no shape is left pointing at pixels that have changed.

HIMEM and LOMEM (spblock, called with the new block before it is made) refuse a block
that takes in the sprite area ("the sprite area") or the pixels of any shape
("shapes in use", naming that shape's pixels). Taking in a loaded table that no shape
uses any more is fine.

The error is ?Protected memory, E_PM (45 inside BASIC, ERR 41). pmerr stores what is in
the way in D_PMWHAT (a pointer to the name), D_PMLO and D_PMHI (D+508, D+500, D+504).
When the error is printed, pmshow adds " (name $lo-$hi)" after the message (and after
" in line", in a program), then clears D_PMWHAT. The ERROR statement clears it too, so
ERROR 41 prints the plain message.


Loading and checking tables
---------------------------

A table, in a file or in memory, is the sprite editor's format (docs/sprite-editor.md):
a count of 1-64, a pad byte, then the sprites, each an 18 byte record (+14 not used)
with its size × size pixels right after its first 14 bytes. spcheck accepts a table if:

* the count is 1-64;
* every size is 8, 16 or 32, and bit 6 of +1 is clear (the pixels are inline);
* every record but the last has a +8 that leads to the next record, either as an offset
  from the table's start (as in a file) or as an address (as the editor's TO MEM
  writes it); the last has 0;
* for a file, the records end where the file does.

spdefine then makes shapes first, first+1, ...: size, key, owner byte 0, and the
pixels' address inside the table. Running past shape 255 is an Illegal function call,
checked before any shape changes.

LOADSHAPES on the 68000: getpath, the arguments, GET_FILE_INFO (it must be BIN, type
$06), OPEN (D_LSREF holds the reference number, so an error closes the file),
GET_EOF, then where the table goes (spfloor or sprotect and spforget, or handed out in
the area), one READ, spcheck and spdefine. If spcheck fails after a load into the area,
SH_FREE is put back. The 65816 does the file calls in bank $FD (sx_load) and calls the
worker three times (SW_LOAD1-3). It reads in 32K pieces.

SAVESHAPES builds the file at D_STRTOP (above the strings, as SAVE does). It writes
offsets in +8, so the file is byte for byte what the editor writes, and then uses SAVE's
safe replace (savecommon, type $06).


When things happen
------------------

| Event | Hook | Effect |
|-------|------|--------|
| cold start | spcold (68000 cold, 65816 sx_cold) | sprites off; the default area, set up empty |
| RUN, NEW, CLEAR | spclear (clear_all) | sprites off, every record's +1 = 0; shapes kept |
| MONITOR, BYE | st_monitor | the mouse off, IO_GR_SPRITES_ON = 0 |
| warm start | nothing | as they were |
| HIMEM, LOMEM | spblock | the check above |

sprhw sets the hardware's switches from D_SPRF (SPRITES 1) and D_MON (MOUSE ON):
with SPRITES 1, IO_GR_SPRITE_TABLE gets the area's table and IO_GR_SPRITES_ON is set;
with SPRITES 0 and the mouse on, the table is D_MTAB (20 bytes in the block: a hidden
record linked to the cursor's), so only the cursor shows; with neither,
IO_GR_SPRITES_ON is cleared. SPRITES, MOUSE ON, MOUSE OFF, spinit and spclear call it (on the 65816
through the worker's +96 entry, sw_sprhw).


Tokens
------

The one byte tokens and TX codes 1-32 were all in use. The sprite keywords take TX
codes 33 and 35-54 (SPRITES 33, SPRITE 35 ... FRAME 49 are statements; SHAPESIZE 50 ...
TICKS 54 are functions). 34 would be a quote, so kwtab2 has a dummy entry there that
can never match. None of these codes is 0, a quote, a colon or $80 and up, so the
scanners that step through a line a byte at a time (next statement, ELSE, ENDIF, DATA,
labels, RENUM) skip them safely. This was tested on both CPUs, with the codes next to
quotes, colons, ELSE, DATA and REM.

PACKVER was 2 for the sprite keywords; the tile keywords (TX 55-69,
[basic-tiles.md](basic-tiles.md)) made it 3, and the sound keywords (TX 70-97,
[basic-sound.md](basic-sound.md)) 4, and the keywords added since (TX 98-114: TYPE,
ASSETMEM, PAGE, VIEWPAGE, DRAWPAGE, MAKEDATA, MOUSE, MOUSESHAPE, MOUSEX ... EVENTB, SCRW,
SCRH) 5. UNPACK takes packs of version 1 to 5, and an older BASIC refuses a newer pack
with "?Packed by another BASIC version".


Both CPUs
---------

The 68000 code is the reference. The 65816 worker is a routine-for-routine
translation, and the two give the same results. The tests ran the same scripts on both
and compared:

* the output;
* the screens, pixel for pixel;
* the files SAVESHAPES writes, byte for byte, and against the editor's files.

They also compared the old and new builds on programs that don't use sprites. Without
b816spr.bin, the 65816 BASIC runs as before. The sprite keywords are then an Illegal
function call. HELP is unaffected: its table and the manual are in b816man.bin
(docs/basic816.md, "HELP's text").
