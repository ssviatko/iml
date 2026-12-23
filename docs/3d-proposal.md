Status: implemented, stages 1-3 (see docs/3d.md, which is right where the two differ); kept as written.

First person 3D games: hardware proposal
========================================

What IML would need for first person games in the style of Wolfenstein 3D (a grid
ray caster), Doom or Build (sectors and walls of any shape and height) and Quake
(true 3D polygons). They should run well on all three CPUs, even with IO_SPEED holding
them to a few MHz. This is the proposal. Stages 1 (the Wolfenstein style), 2 (the Doom
style) and 3 (the Quake style) are built, and docs/3d.md describes them exactly; where
the two differ, docs/3d.md is right. (Stage 2 differs here in a few places: SEGS takes a
seg table, a first seg and a count rather than the entries themselves; SECTORS has texels
per world unit; segs have a front only flag. Stage 3 too: the pitch and the roll turn
the view only with CAMERA's flag bit 0 (full 3D), else the view is sheared as before;
TRACE's move, standing on the ground, gives the ground's triangle, mover and surface, so
a lift can carry what stands on it.)


Contents
--------

1. What the games need
2. Principles
3. What is already there
4. The additions at a glance
5. Soft switches
6. Input: the key map and relative mouse
7. The fixed point unit
8. The 3D command processor
9. Common commands: target, depth, camera, textures, light
10. Drawing primitives: columns, spans, sprites, particles
11. The grid ray caster (Wolfenstein style)
12. The sector renderer (Doom and Build style)
13. The triangle renderer (Quake style)
14. Collision
15. Display extras: flip on frame, frame counter, screen tint
16. Budgets
17. Implementation plan
18. Open questions


1. What the games need
----------------------

| Work, every frame                     | Wolfenstein style | Doom/Build style | Quake style |
|---------------------------------------|-------------------|------------------|-------------|
| Find what each screen column sees     | grid ray casting  | BSP or portals, wall projection | polygon transform and clipping |
| Draw walls                            | scaled texture columns | the same, with upper and lower pieces | textured triangles |
| Draw floors and ceilings              | flat colors       | perspective textured | textured triangles |
| Hide things behind walls              | depth per column  | depth per pixel  | depth per pixel |
| Draw enemies and objects              | scaled sprites    | scaled sprites   | polygon models, sprites |
| Lighting                              | none, or by distance | per sector, by distance | light maps or per vertex |
| Read the controls                     | held keys         | held keys, mouse turning | held keys, mouse look |

The drawing is what a slow CPU can't do. In mode 5 (240 x 136) the walls alone are
about 16,000 pixel writes a frame, half a million a second at 30 frames a second. That
is several frames a second at best on a few MHz 65816 or Z80. In mode 6 (480 x 272)
with textured floors it is about 130,000 a frame. The rest (the game logic, the map,
the enemies) is well within reach of all three CPUs if multiplies, divides and
trigonometry are cheap.

So the proposal gives the drawing to the hardware, at three levels that build on each
other, and gives the CPU fast fixed point arithmetic and proper controls.


2. Principles
-------------

The same rules as the accelerators already in docs/accelerators.md:

* **Done at once.** Everything is done the moment the soft switch is written; the next
  instruction sees the result in memory.
* **Free.** Like every IML accelerator, all of this costs the CPU no cycles, however
  much it draws or tests, whatever IO_SPEED is set to.
* **Done in the server.** The work is plain C in the server (memio_driver.c, or a new
  g3d.c beside it), writing to the shared video memory. It does not depend on the
  console: it works the same with fconsole, nconsole, qtconsole, tconsole or no
  console at all, and gives the same pixels every time. (A GPU would not help here: the
  server has no window or GPU context, and waiting for a GPU and reading its pixels back
  would be slower than C. The host does this work easily; see section 16.)
* **Parameter blocks in memory, little endian,** with their addresses in soft
  switches, like the tile layer and DMA. Most of the work goes through one command list
  (section 8), so a frame is a few soft switch writes, not thousands.
* **Physical addresses** (24 bits), as with DMA. A Z80 program works out where its
  windows map its buffers.
* **Safe.** Nothing is ever written to ROM ($00E400-$00FFFF on the 65816 and 68000,
  $F00000 up) or the soft switches. Everything drawn is clipped to its target. A bad
  command stops the list and says where (IO_G3_WHERE) instead of drawing garbage.
* **Modes 4, 5 and 6.** The 3D hardware works in the 4096 color modes 4, 5 and 6 (16
  bit pixels, $0RGB, bit 12 kept as the fill bit), and into any memory buffer of 16 bit
  pixels. No new video mode is needed. In any other mode the drawing commands stop the
  list (IO_G3_STATUS $40) unless TARGET names a buffer of its own; the collision
  commands (section 14) work in any mode.
* **Fixed point.** World coordinates are 16.16 fixed point (4 bytes, signed). Angles are
  16 bit binary angles: 65536 is a whole turn. Screen coordinates are signed 16 bit
  numbers. Depth is 16.16 distance along the view direction, 4 bytes.
* **Axes:** x east, y north, z up. Yaw 0 looks along +x, and yaw grows
  counterclockwise (toward +y).


3. What is already there
------------------------

| Already there                      | What it does in a 3D game |
|------------------------------------|---------------------------|
| Video pages 0-3                    | Draw on one page while the other is shown |
| Blitter: rectangle fill            | Flat floor and ceiling (two fills a frame) |
| Blitter: copy, transparent copy    | The status bar, faces, the weapon overlay |
| Character plotter                  | Score, ammo, messages |
| DMA copy and fill                  | Clearing the depth buffer, moving data |
| Multiply and divide (16 x 16, 32 / 16) | Some of the arithmetic (the fixed point unit, 7, does more) |
| The floating point unit            | Precomputing tables (too slow to use per pixel) |
| IO_TICKS, IO_CLOCK_MS              | Frame timing independent of CPU speed |
| Sound: 32 voices with volume and pan | Effects and music; positional sound with the pan |
| Mouse events                       | Buttons, wheel (turning needs relative motion, 6) |
| The MLI                            | Loading levels, textures, saved games |

What is missing is drawing anything scaled or in perspective, depth testing, held
keys, and relative mouse motion.


4. The additions at a glance
----------------------------

N = needed, U = useful, - = not used.

| Addition                                   | Section | Wolfenstein | Doom/Build | Quake |
|--------------------------------------------|---------|-------------|------------|-------|
| Key map (held keys)                        | 6       | N | N | N |
| Relative mouse                             | 6       | U | N | N |
| Fixed point unit                           | 7       | N | N | N |
| Command processor, target, depth, camera, textures, light | 8, 9 | N | N | N |
| COLUMNS: scaled texture columns            | 10      | N | N | U |
| SPANS: textured horizontal spans           | 10      | U | N | U |
| SPRITE: scaled sprites, depth tested       | 10      | N | N | N |
| PARTICLES                                  | 10      | - | U | U |
| RAYCAST, RAYQUERY: the grid ray caster     | 11      | N (U: the CPU could cast) | - | - |
| SECTORS, SEGS: the sector renderer         | 12      | - | N | - |
| MATRIX, VERTICES, TRIANGLES                | 13      | - | - | N |
| BLITSCALE: scaled copy                     | 10      | U | U | U |
| OVERLAP: objects touching, hit scan        | 14      | N | N | N |
| GRID, GRIDMOVE: moving through the grid    | 14      | N | - | - |
| SECTORMOVE: moving through sectors         | 14      | - | N | - |
| COLLIDEMESH, MOVERS, TRACE: sweeping boxes through 3D geometry | 14 | - | - | N |
| Flip on frame, frame counter               | 15      | U | U | U |
| Screen tint                                | 15      | U | U | U |

Without the ray caster, a Wolfenstein style game could still be written with only
COLUMNS and SPRITE, casting the rays on the CPU with the fixed point unit. The ray
caster makes it easy on a slow Z80.


5. Soft switches
----------------

All in the free space at $DFFE00-$DFFEFF (offsets $200-$2FF; nothing uses them yet).
Multi byte values are little endian.

| Address           | Name              | Use |
|-------------------|-------------------|-----|
| $DFFE00-$DFFE02   | IO_G3_LIST        | the command list's address (24 bits) |
| $DFFE03           | IO_G3_GO          | (write any value) run the command list |
| $DFFE04           | IO_G3_STATUS      | (read) 0 done, $80 refused, $40 stopped at a bad command |
| $DFFE05           | IO_G3_FULL        | (read) $80: every column of the view is filled (section 12) |
| $DFFE06-$DFFE07   | IO_G3_WHERE       | (read) the offset in the list of the command that stopped it |
| $DFFE08-$DFFE0B   | IO_G3_PIXELS      | (read) the pixels drawn by the last run (for tuning) |
| $DFFE10           | IO_FX_OP          | (write) a fixed point operation (section 7) |
| $DFFE11           | IO_FX_STATUS      | (read) $80 division by zero or overflow |
| $DFFE14-$DFFE17   | IO_FX_A           | operand |
| $DFFE18-$DFFE1B   | IO_FX_B           | operand |
| $DFFE1C-$DFFE1F   | IO_FX_C           | operand |
| $DFFE20-$DFFE27   | IO_FX_R           | result (8 bytes) |
| $DFFE30           | IO_MOUSE_REL      | $80: relative mouse mode (section 6) |
| $DFFE31-$DFFE32   | IO_MOUSE_DX       | (read) motion since the last IO_MOUSE_TAKE, signed |
| $DFFE33-$DFFE34   | IO_MOUSE_DY       | (read) the same |
| $DFFE35           | IO_MOUSE_DW       | (read) wheel notches, signed |
| $DFFE36           | IO_MOUSE_TAKE     | (write any value) latch the motion into DX, DY, DW and start counting again |
| $DFFE38-$DFFE39   | IO_VID_FRAMES     | (read) frames the console has shown (section 15) |
| $DFFE3A           | IO_VID_FLIP       | (write 0-3) show that page from the next frame; (read) $80 while waiting |
| $DFFE3B           | IO_VID_TINT_AMT   | 0-255: how much tint (section 15) |
| $DFFE3C-$DFFE3D   | IO_VID_TINT       | the tint color, $0RGB |
| $DFFE40-$DFFE5F   | IO_KEYMAP         | (read) 256 bits: the keys held down (section 6) |
| $DFFE60           | IO_KEYMAP_OK      | (read) $80 while a console that keeps the key map is connected |

All are 0 when the server starts.


6. Input: the key map and relative mouse
----------------------------------------

**The key map.** A first person game has to know that W and Right are both held, and
when each is let go. The character queue (IO_KEYQ_*) can't say that. IO_KEYMAP is 256
bits, one per key, numbered with the USB HID keyboard usage codes (a published
standard, so no new table): bit n is bit (n AND 7) of byte n / 8, and it is 1 while the
key is down.

| Key        | Code | Key        | Code | Key          | Code |
|------------|------|------------|------|--------------|------|
| A-Z        | $04-$1D | Return  | $28  | Right arrow  | $4F |
| 1-9, 0     | $1E-$27 | Esc     | $29  | Left arrow   | $50 |
| F1-F12     | $3A-$45 | Backspace | $2A | Down arrow  | $51 |
| Space      | $2C  | Tab        | $2B  | Up arrow     | $52 |
| Left Ctrl  | $E0  | Left Shift | $E1  | Left Alt     | $E2 |
| Right Ctrl | $E4  | Right Shift | $E5 | Right Alt    | $E6 |

* Keys still go into the character queue as before, so text entry keeps working.
* IO_KEYMAP_OK reads $80 while a console that keeps the key map is connected: fconsole
  (X11 KeyPress/KeyRelease) and qtconsole (keyPressEvent/keyReleaseEvent). tconsole
  and nconsole read a terminal, which reports no releases, so it stays $00 and a game
  falls back to the queue.
* Autorepeat is filtered out: a held key is one press.
* When the console loses the keyboard focus, every key counts as released.
* The console writes the key map straight into the shared memory, as it does
  IO_VIDBUSY, so there is no delay through the message queue.

**Relative mouse.** Turning with the mouse needs motion, not positions that stop at the
window's edge. With IO_MOUSE_REL $80, the console hides the pointer, keeps it in the
window (XGrabPointer and warping in fconsole; QWidget::grabMouse and QCursor in
qtconsole) and adds up the motion. Writing IO_MOUSE_TAKE copies the totals into
IO_MOUSE_DX, IO_MOUSE_DY and IO_MOUSE_DW (wheel notches) in one step and starts again
from zero, so a game reads them once a frame without a race. Buttons still come as
mouse events. Esc or losing the focus leaves relative mode in the console (the console
writes $00 back), so the user is never trapped.


7. The fixed point unit
-----------------------

16.16 fixed point is the arithmetic of all these games. The existing multiply (16 x 16)
and divide (32 / 16) are too narrow for it, and the floating point unit is too slow to
use per pixel. Put the operands in IO_FX_A, IO_FX_B and IO_FX_C (signed 32 bit numbers,
16.16 unless it says otherwise), write the operation to IO_FX_OP, and read IO_FX_R:

| IO_FX_OP | Does |
|----------|------|
| 1  | R (64 bits) = A x B, integers |
| 2  | R = A x B >> 16 (16.16 multiply) |
| 3  | R = (A << 16) / B (16.16 divide) |
| 4  | R = $100000000 / A (reciprocal) |
| 5  | R = A x B / C, with a 64 bit product (scaling without overflow) |
| 6  | R = sin(A), R+4 = cos(A): A is a binary angle (its low 16 bits) |
| 7  | R = the binary angle of the vector (A, B) (atan2) |
| 8  | R = sqrt(A) |
| 9  | R = sqrt(A x A + B x B) (a distance) |
| 10 | R = A cos C - B sin C, R+4 = A sin C + B cos C (rotate (A, B) by the angle C) |
| 11 | R = (A x cos C + B x sin C) >> 16 for a direction C: the distance along it (depth) |
| 12 | positional sound: A, B = the source relative to the listener, C = the listener's yaw: R = the pan (-32768 to 32767, as a voice's pan), R+4 = the volume (0-65535) for a distance of A, B (falling off with 1/distance past 1.0) |

* Results that don't fit set IO_FX_STATUS to $80 and are clamped to the largest value
  of their sign. A division by 0 sets $80 and leaves R as it was. Otherwise it is 0.
* On the 68000 the operands are little endian too, like every soft switch (swap with
  `ror.w #8` and `swap`).


8. The 3D command processor
---------------------------

One mechanism carries all the drawing: a command list in memory. IO_G3_LIST holds its
address; writing IO_G3_GO runs it from the start to its END command. Settings made by
one command (the target, the camera, the texture table ...) last for the rest of the
list and for the next runs, until they're changed. They are all cleared when the
server starts.

Each command:

| Offset | Size | What |
|--------|------|------|
| +0     | 1    | the command (below) |
| +1     | 1    | flags (each command's own; 0 if it has none) |
| +2     | 2    | the command's length in bytes, this header included (even, at least 4) |
| +4     | ...  | its parameters |

| Code | Command    | Section | | Code | Command     | Section |
|------|------------|---------|-|------|-------------|---------|
| 0    | END        | 8       | | 21   | RAYQUERY    | 11      |
| 1    | TARGET     | 9       | | 22   | GRIDMOVE    | 14      |
| 2    | DEPTH      | 9       | | 30   | FRAMEBEGIN  | 12      |
| 3    | CAMERA     | 9       | | 31   | SECTORS     | 12      |
| 4    | TEXTURES   | 9       | | 32   | SEGS        | 12      |
| 5    | LIGHT      | 9       | | 33   | SKY         | 12      |
| 6    | CLEAR      | 9       | | 34   | SECTORMOVE  | 14      |
| 10   | COLUMNS    | 10      | | 40   | MATRIX      | 13      |
| 11   | SPANS      | 10      | | 41   | VERTICES    | 13      |
| 12   | SPRITE     | 10      | | 42   | TRIANGLES   | 13      |
| 13   | PARTICLES  | 10      | | 43   | SCREENTRIS  | 13      |
| 14   | BLITSCALE  | 10      | | 44   | COLLIDEMESH | 14      |
| 15   | OVERLAP    | 14      | | 45   | TRACE       | 14      |
| 19   | GRID       | 11      | | 46   | MOVERS      | 14      |
| 20   | RAYCAST    | 11      | |      |             |         |

* An unknown command, a length that doesn't fit, or a parameter out of range stops the
  list: IO_G3_STATUS $40, IO_G3_WHERE the command's offset.
* A list whose address runs past the end of memory is refused ($80) before anything is
  done.
* A program builds the list once and changes only what moves (the camera, the sprites'
  positions), then writes IO_G3_GO once a frame.
* A program can keep several lists and point IO_G3_LIST at the one it wants: a drawing
  list run once a frame, and a short collision list (section 14) run whenever the game logic
  asks a question.

Many commands draw a list of things. Their flags then apply to every entry, and the
entries are counted by a 2 byte number at +4, followed by the entries.

The **draw flags**, shared by the drawing commands (per entry where an entry has a flags
byte, else in the command's flags):

| Bit | Meaning |
|-----|---------|
| 0   | depth test: draw a pixel only if it is nearer than the depth buffer |
| 1   | depth write: store its depth |
| 2   | transparent: texels with bit 15 set (indexed textures: index 0) aren't drawn |
| 3   | translucent: blend 50% with what's there |
| 4   | additive: add to what's there (explosions, glows), each of R, G, B clamped at 15 |
| 5   | mirror: flip the texture left to right (sprites) |
| 6   | no light: ignore the light settings |


9. Common commands: target, depth, camera, textures, light
----------------------------------------------------------

**TARGET (1)**: where the drawing goes.

| Offset | Size | What |
|--------|------|------|
| +4     | 4    | the buffer's address; 0: the page IO_DRAWPAGE selects, in the current mode |
| +8     | 2, 2 | its width and height in pixels (ignored for 0) |
| +12    | 2    | bytes from one row to the next (ignored for 0) |
| +14    | 2, 2, 2, 2 | the view: left, top, right, bottom (exclusive) in pixels |

Drawing is clipped to the view, so the status bar below it is never touched. A buffer
of its own lets a program draw a small view (say 240 x 136) and BLITSCALE it up, or
draw a mirror or a camera monitor into a texture.

**DEPTH (2)**: the depth buffer.

| Offset | Size | What |
|--------|------|------|
| +4     | 4    | its address; 0: none (depth tests pass and nothing is stored) |
| +8     | 1    | 0: one entry per column of the view; 1: one per pixel of the view |

Entries are 4 bytes, 16.16 depth. One per column is enough for a grid ray caster
(walls are whole columns). The sector and triangle renderers need one per pixel.
CLEAR or DMA fill it with $7FFFFFFF (farthest) before a frame.

**CAMERA (3)**: the eye.

| Offset | Size | What |
|--------|------|------|
| +4     | 4, 4, 4 | x, y, z (16.16) |
| +16    | 2    | yaw (binary angle) |
| +18    | 2    | pitch (signed binary angle; the column and sector renderers shear the view up and down instead of tilting it) |
| +20    | 2    | roll (the triangle renderer only) |
| +22    | 4    | the focal length: pixels per unit at depth 1.0 (16.16). The field of view follows from it and the view's width. |
| +26    | 2, 2 | the screen point the eye looks at (usually the view's center) |
| +30    | 4    | the near plane (16.16; nothing nearer is drawn) |

**TEXTURES (4)**: the texture table.

| Offset | Size | What |
|--------|------|------|
| +4     | 4    | the table's address |
| +8     | 2    | the number of textures in it |

Drawing commands refer to textures by their number in the table. Each entry is 12 bytes:

| Offset | Size | What |
|--------|------|------|
| +0     | 4    | the pixels' address |
| +4     | 1, 1 | log2 of the width and the height (1-10: 2 to 1024 texels) |
| +6     | 1    | format: 0 16 bit $0RGB, 1 8 bit indexed, 2 8 bit intensity (light maps, section 13) |
| +7     | 1    | flags: bit 0 repeats, else clamped at the edges |
| +8     | 4    | the palette's address for format 1 (256 entries of $0RGB) |

Texels are stored a row at a time. Sizes are powers of two so that repeating is a mask.
Indexed textures halve the memory a texture takes and let one picture appear in several
colors (another palette).

**LIGHT (5)**: shading.

| Offset | Size | What |
|--------|------|------|
| +4     | 1    | 0 no shading; 1 scale; 2 table |
| +5     | 1    | (0) |
| +6     | 2    | the fog color, $0RGB (black: darkness) |
| +8     | 4    | the falloff: light lost per unit of depth (16.16 levels; 0: none) |
| +12    | 4    | mode 2: the light table's address |

Every drawn thing has a light level, 0 (dark) to 255 (full). Its depth takes off the
falloff, so distant things fade into the fog color. Mode 1 blends each texel toward the
fog color in proportion. Mode 2 looks the result up in a table of 32 levels by 4096
colors (256K, $0RGB entries), so a program can tint the light (colored rooms, an
underwater blue, a green night sight).

**CLEAR (6)**: fill the view with a color (+4, 2 bytes) if flag bit 0 is set, and the
depth buffer with $7FFFFFFF if flag bit 1 is set.


10. Drawing primitives: columns, spans, sprites, particles
----------------------------------------------------------

These draw what the CPU (or the renderers in 11-13) has already worked out. They are
also all a program needs for a Wolfenstein style game whose rays are cast on the CPU.

**COLUMNS (10)**: vertical texture columns, the walls of a ray caster. Entries of 24
bytes:

| Offset | Size | What |
|--------|------|------|
| +0     | 2    | screen x |
| +2     | 2, 2 | the top and bottom (exclusive) screen rows of the whole column, before clipping (may be far off screen when a wall is close) |
| +6     | 2    | texture |
| +8     | 2    | the texel column (u), wrapped or clamped |
| +10    | 4    | the texel row at the top row (v, 16.16) |
| +14    | 4    | v's step per screen row (16.16) |
| +18    | 1    | light |
| +19    | 1    | draw flags |
| +20    | 4    | depth (16.16) |

The usual case, a wall of height h texels drawn over rows y0 to y1, is v = 0 and step
h / (y1 - y0). Rows outside the view are skipped by advancing v, not drawn and thrown
away, so a wall filling the screen costs only its visible rows.

**SPANS (11)**: horizontal texture spans, the floors and ceilings. Entries of 32 bytes:

| Offset | Size | What |
|--------|------|------|
| +0     | 2    | screen y |
| +2     | 2, 2 | from x, to x (exclusive) |
| +6     | 2    | texture |
| +8     | 4, 4 | u and v at the first pixel (16.16) |
| +16    | 4, 4 | their steps per pixel |
| +24    | 1    | light |
| +25    | 1    | draw flags |
| +26    | 2    | (0) |
| +28    | 4    | depth |

A floor or ceiling at a constant height is at a constant depth along each screen row,
so the steps are constant along a span: a span is exact, not an approximation.

**SPRITE (12)**: scaled pictures. Flag bit 7 of the command picks screen sprites (0) or
world sprites (1). Entries of 32 bytes. A screen sprite:

| Offset | Size | What |
|--------|------|------|
| +0     | 2, 2 | the top left corner on the screen |
| +4     | 2, 2 | the width and height it is drawn at |
| +8     | 4    | its depth (16.16) |
| +12    | 8    | (0) |
| +20    | 2    | texture |
| +22    | 2, 2, 2, 2 | the part of the texture shown: left, top, right, bottom (exclusive), so frames can share one texture |
| +30    | 1    | light |
| +31    | 1    | draw flags |

A world sprite:

| Offset | Size | What |
|--------|------|------|
| +0     | 4, 4, 4 | x, y, z of the sprite's bottom center (16.16) |
| +12    | 4, 4 | its width and height in world units (16.16) |
| +20    | 2    | texture |
| +22    | 2, 2, 2, 2 | the part of the texture shown, as above |
| +30    | 1    | light |
| +31    | 1    | draw flags |

A world sprite faces the camera and is placed, scaled and depth tested by the
hardware: enemies, barrels, lamps, items. With a depth buffer per column, each of its
columns is checked against the wall drawn there. With one per pixel, each pixel is.
Transparent (bit 2) is the usual setting.

**PARTICLES (13)**: points in the world (sparks, blood, smoke, rain). Entries of
16 bytes: x, y, z (16.16), color ($0RGB, 2 bytes), size in world units (8.8, 2 bytes;
at least one pixel on screen). Drawn as depth tested squares, with the command's draw
flags.

**BLITSCALE (14)**: a scaled copy from one buffer to another. Source address, width,
height, stride (4, 2, 2, 2), destination rectangle on the target (2 x 4), draw flags.
Nearest pixel scaling, any size. It puts a small view on a big screen, and draws a
scaled HUD picture.


11. The grid ray caster (Wolfenstein style)
-------------------------------------------

**RAYCAST (20)** draws the view of a grid of square cells (1.0 world unit each). Walls
are 1.0 high, from z 0 to 1; the camera's z is the eye height (0.5 for the middle).

| Offset | Size | What |
|--------|------|------|
| +4     | 4    | the map: a byte per cell, rows of cells from y 0 up. 0 empty, 1-255 a wall type |
| +8     | 1, 1 | the map's width and height (1-256 each; 0 counts as 256) |
| +10    | 2    | (0) |
| +12    | 4    | the wall type table: 256 entries of 8 bytes (below) |
| +16    | 4    | the slide map: a byte per cell (0: none) giving how far a door has opened or a push wall moved, in 256ths of a cell |
| +20    | 1    | floor and ceiling: 0 leave them, 1 the colors below, 2 the textures below |
| +21    | 1    | (0) |
| +22    | 2, 2 | the ceiling and floor colors, or textures |
| +26    | 4    | the hit list's address (0: none), for the game: per column, 12 bytes |

A wall type's entry:

| Offset | Size | What |
|--------|------|------|
| +0     | 2    | the texture on its north and south faces |
| +2     | 2    | the texture on its east and west faces (Wolfenstein style shading: the same picture, darker) |
| +4     | 1    | flags: bit 0 a door, a thin wall across the middle of its cell, sliding sideways by its slide; bit 1 the door runs east to west (else north to south); bit 2 a push wall, moved back by its slide in the direction bits 3-4 give (0 +x, 1 +y, 2 -x, 3 -y) |
| +5     | 1    | light |
| +6     | 2    | the texture on a door's side walls (the door frame) |

What it does, for each column of the view:
* casts a ray through the grid (the usual DDA, exact, no fisheye: depth is measured
  along the view direction);
* draws the wall's column, light scaled by distance as LIGHT says;
* draws the floor and ceiling (colors: two fills; textures: per pixel, from where the
  row's line of sight meets the plane);
* writes the column's depth;
* stores the hit for the game: the depth (4), the cell's x and y, the face (0 north,
  1 east, 2 south, 3 west), the wall type, the texel column (2) and 2 zero bytes.

After it, SPRITE (world sprites) draws the enemies and objects against those depths.
The center column's hit tells the game what the player faces (a door to open, a wall to
push).

**RAYQUERY (21)** asks the same map a question without drawing anything. Flag bit 0: 0
a ray, 1 a line of sight between two points. Parameters: x, y (16.16), then for a ray
its angle (2) and the farthest distance (4), or for a line the end point's x and y (4
each); the result's address (4). The result: 0 or 1 (hit or blocked, 1 byte), the
wall type, the face, a zero byte, the distance (4), the cell's x and y (1 each). For hit
scan weapons, enemies seeing the player, and keeping the player out of walls.

**GRID (19)** sets the grid without drawing: its parameters are RAYCAST's first 16 bytes
(the map, its width and height, the wall type table, the slide map). RAYCAST sets the
grid too. RAYQUERY and GRIDMOVE (section 14) use the grid set last, so a door that is open is
open to them too, and a collision list needs no drawing.


12. The sector renderer (Doom and Build style)
----------------------------------------------

Here the world is sectors (areas with a floor height, a ceiling height, textures and a
light level) bounded by walls of any length and angle. The CPU decides the order: it
walks its BSP tree (Doom) or portals (Build) and sends the walls nearest first, in
batches. The hardware projects and draws them and keeps track of what each column still
shows, the way Doom's clipping arrays do. This splits the work at its natural joint:
the tree walk is little work and is the game's own data structure; the projection and
drawing are most of the work.

**FRAMEBEGIN (30)** starts a frame: every column of the view is open from its top to
its bottom, and IO_G3_FULL is $00. It needs a depth buffer per pixel (DEPTH mode 1).

**SECTORS (31)**: the sector table's address (4) and count (2). An entry, 16 bytes:

| Offset | Size | What |
|--------|------|------|
| +0     | 4, 4 | the floor and ceiling heights (z, 16.16) |
| +8     | 2, 2 | the floor and ceiling textures; $FFFF: sky |
| +12    | 1    | light |
| +13    | 1    | flags (0) |
| +14    | 2    | (0) |

Changing a height (a lift, a door, a crusher) is one store in the table.

**SKY (33)**: the sky's texture (2), and how many turns it repeats in a full circle (2).
The sky is drawn by the view's angle, so it stays far away.

**SEGS (32)**: walls, nearest first. Entries of 40 bytes:

| Offset | Size | What |
|--------|------|------|
| +0     | 4, 4 | the first end's x, y (16.16) |
| +8     | 4, 4 | the second end's x, y |
| +16    | 2    | the sector in front |
| +18    | 2    | the sector behind; $FFFF: a solid wall |
| +20    | 2, 2, 2 | the upper, middle and lower textures |
| +26    | 2    | (0) |
| +28    | 4    | the texture's u at the first end (16.16): where a wall split by the tree starts in its texture |
| +32    | 4    | v offset (16.16) |
| +36    | 1    | flags: bit 0 lower part pegged to the floor (else to the opening), bit 1 upper part pegged to the ceiling, bit 2 middle texture masked (a fence or bars: transparent, and the opening stays open), bit 3 impassable (blocks SECTORMOVE, section 14, though it may be open to see through) |
| +37    | 1    | light change for this wall (signed; Doom style contrast on walls facing east or west) |
| +38    | 2    | (0) |

For each wall it:
* turns it into view space, drops it if it faces away (only one sided walls are
  culled), clips it at the near plane and projects its ends to screen columns;
* for each column it covers that is still open: works out the depth and the
  perspective correct u; draws the ceiling slice above the wall and the floor slice
  below it (per pixel, from the plane's height, as SPANS would, or the sky), and the
  wall: the middle texture for a solid wall, or the upper and lower pieces where the
  sector behind is higher or lower;
* narrows each column's open part. A solid wall, or a closed opening, closes the column
  completely;
* writes depth for every pixel it draws;
* sets IO_G3_FULL to $80 once every column is closed. The CPU reads it after each batch
  and stops walking the tree: what is left is hidden.

Then world sprites (SPRITE) and particles are drawn against the per pixel depth, and
masked middle textures, translucent and additive things last.

This gives Doom's world (any wall shapes, heights, lifts, doors, sky, per sector
light, looking up and down by shearing) and Build's if the CPU walks portals. It
doesn't give slopes or rooms over rooms; for those, see section 13.


13. The triangle renderer (Quake style)
---------------------------------------

True 3D: any shape, slopes, rooms over rooms, polygon models. The hardware transforms,
clips and draws textured triangles into the per pixel depth buffer.

**MATRIX (40)**: the transform for the triangles that follow: a 3 x 4 matrix of 16.16
numbers (48 bytes), rows first: rotation and scale in the first three columns,
position in the fourth, from the model's coordinates to the world's. The camera
(CAMERA, with pitch and roll used fully) then takes the world to the screen. The
identity is the matrix for level geometry. A model that turns or moves gets a new
matrix; its vertices don't change.

**VERTICES (41)**: the vertex array: its address (4), count (2), and the bytes from one
vertex to the next (2, at least 12). A vertex starts with x, y, z (16.16); with flag bit
0 its light (1 byte) follows at +12.

**TRIANGLES (42)**: triangles over the vertex array. Entries of 36 bytes:

| Offset | Size | What |
|--------|------|------|
| +0     | 2, 2, 2 | its three corners: vertex numbers, counterclockwise when seen from the front |
| +6     | 2    | texture |
| +8     | 4, 4 | the first corner's u, v (16.16, in texels) |
| +16    | 4, 4 | the second corner's |
| +24    | 4, 4 | the third corner's (the last 4 bytes: v) |
| +32    | 1    | draw flags |
| +33    | 1    | flags: bit 0 two sided (not culled when it faces away), bit 1 Gouraud: light from the vertices (else +34), bit 2 a light map follows |
| +34    | 1    | light (flat) |
| +35    | 1    | (0) |

With the light map bit the entry is 64 bytes: then +36 the light map's texture (2,
format 2: a byte of light per texel), +38 (0), and +40 its u, v at the three corners
(24 bytes). Each texel is then lit by the light map, filtered between its texels, the
way Quake lights its levels without a light per vertex.

What it does, per triangle:
* transforms the corners (MATRIX, then CAMERA);
* culls it if it faces away and isn't two sided;
* clips it against the near plane and the view's edges;
* draws it with perspective correct texturing (exact every 16 pixels along a row and
  straight between, invisible at these resolutions), depth test and write, light and
  fog as LIGHT says, the draw flags (transparent for leaves and grates, translucent for
  water and glass, additive for flames).

A level is a few VERTICES and TRIANGLES commands (the CPU passes only what its
visibility data says can be seen, or simply everything for small levels). A model is a
MATRIX and its triangles, its animation frames being other vertex arrays.

**SCREENTRIS (43)**: triangles already on the screen: per corner x, y (2 each), depth
(4), u, v (4 each), light (1), so 17 bytes per corner plus texture (2) and draw flags
(1): 54 bytes, padded to 56. For the CPU's own effects and for a HUD drawn in 3D.


14. Collision
-------------

Keeping the player and the monsters out of walls, letting them climb steps, finding what
a shot hits and what touches what: in the hardware too, so that a game's physics is as
cheap as its drawing. The collision commands go in a command list like the drawing
commands, draw nothing, and write their answers to memory at an address each gives.
They work in any video mode. All take world coordinates (16.16) and give back 16.16
numbers.

**OVERLAP (15)**: which objects touch, and what a shot hits. Parameters:

| Offset | Size | What |
|--------|------|------|
| +4     | 2    | the number of shapes |
| +6     | 2    | the most pairs the result may hold |
| +8     | 4    | the result's address |
| +12    | 4, 4, 4 | flag bit 0 (a ray): its start x, y, z |
| +24    | 4, 4, 4 | and its end |
| +36    | 1    | flag bit 0: the groups the ray can hit (a bit each) |
| +37    | 3    | (0) |
| +40    | ...  | the shapes, 32 bytes each |

A shape:

| Offset | Size | What |
|--------|------|------|
| +0     | 4, 4, 4 | its center x, y, z |
| +12    | 4, 4, 4 | a box's half sizes along x, y, z; a sphere's radius in the first; a cylinder's radius and half height in the first and third |
| +24    | 1    | 0 box (its sides along the axes), 1 sphere, 2 cylinder (upright) |
| +25    | 1    | its group: one bit set (the player, monsters, the player's shots ...) |
| +26    | 1    | the groups it reacts to |
| +27    | 1    | 0: ignored this time (dead, not spawned yet) |
| +28    | 4    | (the program's own: a number, a pointer) |

* Without flag bit 0, the result is every pair of shapes that overlap where at least one
  reacts to the other's group: the count (2), then the pairs, two shape numbers of 2
  bytes each, at most +6 of them (the count says how many there were, even if more than
  fit).
* With flag bit 0, it is the shapes the ray passes through, in the groups it can hit,
  nearest first: the count (2), then per shape its number (2), (0) (2), and how far
  along the ray it enters (4, a fraction from 0 to 1.0).
* The hardware sorts the shapes along an axis first, so a few hundred shapes cost
  little more than a few.

A shot against the walls is RAYQUERY (section 11) on the grid or a TRACE with no size; the
nearer of that and OVERLAP's first answer is what the shot hit.

**GRIDMOVE (22)**: move a square body (as Wolfenstein's player is) through the grid (GRID or RAYCAST, section 11), sliding along
walls the way Wolfenstein's player does. Parameters: x, y (4 each), the motion dx, dy
(4 each), its half size (4), the result's address (4). A door blocks until its slide is at
least 224 (seven eighths open); a push wall blocks where it has moved to. The result:
the new x, y (4 each), what stopped the motion (1: bit 0 along x, bit 1 along y), the
wall type it touched (1), and that cell's x and y (1 each).

**SECTORMOVE (34)**: move an upright cylinder through the sector world (section 12), Doom
style. Parameters:

| Offset | Size | What |
|--------|------|------|
| +4     | 4, 4, 4 | x, y, z (its feet) |
| +16    | 4, 4 | the motion dx, dy |
| +24    | 4, 4 | its radius and height |
| +32    | 4    | the highest step it climbs |
| +36    | 2    | the sector it starts in |
| +38    | 2    | the number of segs to test |
| +40    | 4    | their address: the same entries as SEGS (the CPU passes those near the mover, from its block map, or all of them) |
| +44    | 4    | the result's address |

A wall stops the cylinder if it is solid or impassable, or if the sector behind it has a
floor more than a step above the cylinder's feet, or leaves too little room (its ceiling
minus the higher of that floor and the feet is less than the height). A stopped
cylinder slides along the wall, up to three times. The result: the new x, y (4 each);
the floor height of the sector it ends in (4: the program sets z to it, or lets the
player fall to it); that sector (2), worked out from the walls it crossed; the wall it
hit last (2, $FFFF none); 1 if it was stopped (1); (0) (1).

**COLLIDEMESH (44)**: the solid geometry of a 3D level, for TRACE.

| Offset | Size | What |
|--------|------|------|
| +4     | 4    | the vertex array (x, y, z, 16.16) |
| +8     | 2    | the number of vertices |
| +10    | 2    | the bytes from one vertex to the next (at least 12) |
| +12    | 4    | the triangles: three vertex numbers each (2 bytes each) |
| +16    | 4    | the number of triangles |
| +20    | 4    | a surface byte per triangle (0: none; all count as 0): the program's own numbers, given back by TRACE (water, lava, a ladder, a trigger). With flag bit 0, triangles whose surface byte has bit 7 set don't block: TRACE reports them and goes on through |

It can be the drawing triangles' own vertices, or simpler geometry made for collision.
When the command runs, the hardware builds its own index of the triangles (a grid of
cells over the level), so each TRACE looks only at the triangles near it. The geometry
must not change without running COLLIDEMESH again; things that move are MOVERS.

**MOVERS (46)**: up to 64 moving solids (doors, lifts, platforms, trains): their count
(2), (0) (2), then 64 bytes each: the first of its triangles in COLLIDEMESH's list (4),
how many (4), its matrix (48 bytes, as MATRIX in section 13: where it is now), (0) (8). Its
triangles are tested where the matrix puts them. A program changes a mover's matrix as
it moves.

**TRACE (45)**: sweep a box (its sides along the axes) from one point to another
through the mesh and the movers.

| Offset | Size | What |
|--------|------|------|
| +4     | 4, 4, 4 | the start: the box's center |
| +16    | 4, 4, 4 | the end |
| +28    | 4, 4, 4 | the box's half sizes (all 0: a ray, for shots and lines of sight) |
| +40    | 4    | flag bit 0 (move): the highest step it climbs |
| +44    | 4    | flag bit 0: the steepest floor it can stand on (the up part of the floor's normal; 0.7 is about 45 degrees) |
| +48    | 4    | the result's address |

Without flag bit 0 it stops at the first solid surface. With flag bit 0 it moves the way
a Quake style player moves: on hitting a surface it keeps the part of the motion along
it (up to four times, so it slides into corners properly), climbs steps up to the given
height, and checks the ground under the box. The result, 40 bytes:

| Offset | Size | What |
|--------|------|------|
| +0     | 4    | how far it went (a fraction from 0 to 1.0) |
| +4     | 4, 4, 4 | where the box's center ended up |
| +16    | 4, 4, 4 | the normal of the surface it hit last (length 1.0) |
| +28    | 4    | that triangle's number ($FFFFFFFF: none) |
| +32    | 1    | the mover it belongs to ($FF: the level) |
| +33    | 1    | its surface byte |
| +34    | 1    | bit 0 it hit something, bit 1 it started inside a solid (stuck), bit 2 it stands on the ground (flag bit 0), bit 3 it passed through a surface that doesn't block |
| +35    | 1    | the surface byte of the last surface it passed through |
| +36    | 4    | flag bit 0: the up part of the ground's normal |

A grenade bounces by reflecting its velocity off the normal; a monster checks that it
can see the player with a ray TRACE between their eyes; the player's movement each frame
is one TRACE with flag bit 0.


15. Display extras: flip on frame, frame counter, screen tint
-------------------------------------------------------------

These are done by the console as it shows the screen, like fill mode and the tile
layer. A console that doesn't draw the screen (tconsole) ignores them.

* **IO_VID_FLIP**: writing a page (0-3) makes the console show it from the start of its
  next frame, so a page flip never tears. It reads $80 until the console has done it.
  Then the old page is free to draw on. With no console that draws the screen
  (IO_VIDCONSOLE $00) it is done at once.
* **IO_VID_FRAMES**: counts the frames the console has shown, so a game can run at the
  display's rate, or measure its own.
* **IO_VID_TINT, IO_VID_TINT_AMT**: the console blends the whole screen toward a
  color, 0 (off) to 255. A red flash when the player is hurt, gold for a pick up, green
  for a radiation suit, without the game touching a pixel. It applies after fill mode,
  the tile layer and the sprites.


16. Budgets
-----------

**The host's work** (C in the server; the CPU emulator itself costs far more):

| Case | Pixels drawn per frame | Per second at 60 frames |
|------|------------------------|-------------------------|
| Grid ray caster, mode 5, flat floor | ~16,000 walls + 2 fills | ~1 million |
| Grid ray caster, mode 6, textured floor | ~130,000 | ~8 million |
| Sector renderer, mode 6, about 2x overdraw with sprites | ~260,000 | ~16 million |
| Triangle renderer, mode 6, about 3x overdraw | ~400,000 | ~24 million |

All of these are comfortably within one modern core in plain C. Collision adds little:
a TRACE through an indexed level of tens of thousands of triangles, or an OVERLAP of a
few hundred shapes, is a few microseconds, and a game asks dozens a frame.

**The CPU's work per frame**:
* Grid ray caster: the game logic, one RAYCAST, a SPRITE list.
* Rays cast on the CPU: about 240 ray casts with the fixed point unit, plus the lists.
* Sector renderer: the tree walk (a few hundred nodes) and filling in segs.
* Triangle renderer: visibility, matrices, building lists.
* Collision, in every style: filling in a few commands and reading their results.

All of these are possible at a few MHz, the first two easily.

**Memory** (16 MB; user RAM is about 13 MB, assets D0-DD are 896K):

| Item | Size |
|------|------|
| A 64 x 64 texture, 16 bit / 8 bit indexed | 8K / 4K |
| 100 such textures, 16 bit | 800K |
| A Doom size texture set, indexed | 1-3 MB |
| A 64 x 64 grid map and its slide map | 8K |
| Depth per column, mode 6 | 2K |
| Depth per pixel, mode 5 / mode 6 | 128K / 512K |
| A light table (LIGHT mode 2) | 256K |


17. Implementation plan
-----------------------

In three stages, each a complete set for one style of game, each with a demo:

1. **Wolfenstein style.**
   * The key map and relative mouse (fconsole and qtconsole).
   * The fixed point unit.
   * The command processor with TARGET, DEPTH, CAMERA, TEXTURES, LIGHT, CLEAR, COLUMNS,
     SPRITE, BLITSCALE, GRID, RAYCAST and RAYQUERY.
   * Collision: OVERLAP and GRIDMOVE.
   * IO_VID_FLIP and IO_VID_FRAMES.
   * A demo maze game (in the style of Iron Warren: an original game, in 68000 and
     65816 versions).
2. **Doom style.**
   * SPANS, PARTICLES, FRAMEBEGIN, SECTORS, SEGS and SKY.
   * Collision: SECTORMOVE.
   * Translucent and additive drawing, and the screen tint.
   * A demo with a small BSP level (a host tool to build the tree, like gconvert for
     pictures).
3. **Quake style.**
   * MATRIX, VERTICES, TRIANGLES with light maps, and SCREENTRIS.
   * Collision: COLLIDEMESH, MOVERS and TRACE.
   * A demo room with a model.

Code: a new g3d.c (and g3d.h) in the server, called from memio_driver.c's soft switch
writes like the blitter, with a fixed point core shared by the renderers and the
collision code. The console changes are only input (section 6) and the display extras (section 15). Docs: this file becomes
docs/3d.md as each stage is done. BASIC support (commands for the lists, KEYDOWN(n),
MOUSEDX ...) would come afterwards, in both BASICs together.


18. Open questions
------------------

* **Per column depth only for stage 1?** It is simpler and enough for grid games. The
  per pixel buffer could arrive with stage 2, where it is needed.
* **Crushers and pushers.** TRACE reports a box stuck inside a mover (bit 1), and the
  game decides what that means (damage, pushing the player along). Should MOVERS move
  the boxes standing on them themselves (a lift carrying the player), or is that the
  game's? This proposal leaves it to the game.
* **Z80 programs** have to give physical addresses. A helper (a ROM routine turning a
  Z80 address into its physical one through the windows, as the Z80 MLI does inside)
  would make the lists easier to build.
