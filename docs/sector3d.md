Sector3D
========

A walk through a small Doom style level: the demonstration of the 3D hardware's second
stage, the sector renderer (docs/3d.md). A cloister under an open sky, with grass, a
fountain in a sunken pool, and a covered walk behind an arcade of pillars. From the
walk, a heavy door rises to a brick stair room. The stairs climb to a landing and a
wooden gallery, whose barred window looks back down into the court. Rooms have floors
and ceilings at different heights, stairs to climb, a door that opens, a masked window,
sprites, particles and a screen tint. There is nothing to fight; it is there to show the
hardware working, and as an example to copy.

The demo is in the sector3d directory, in two versions that work exactly the same:
sector3d68.s for the 68000 and sector3d816.a for the 65816.


Starting it
-----------

`make` builds both (`make sector3d` builds just these). Start a server and fconsole or
qconsole, then load the demo at $20000 and run it from the monitor:

    68000:   ./bload -a 20000h sector3d/sector3d68.bin     then   G 20000
    65816:   ./bload -a 20000h sector3d/sector3d816.bin    then   G 020000

It runs in video mode 6, with a help line in the status bar. Q goes back to the monitor.


The keys
--------

| Key                 | Does |
|---------------------|------|
| W, Up               | walk forward |
| S, Down             | walk back |
| A, D                | step left, right |
| Left, Right         | turn |
| Shift               | run |
| Space               | open or close the door, when you are near it |
| M                   | mouse look on or off: across turns, up and down looks (Esc also turns it off) |
| Q                   | quit |

The keys are read from the key map, so several can be held at once, and the movement is
timed by IO_TICKS. With tconsole or nconsole there is no key map: each key press is then
a short step, and each turn key turns exactly 1/32 of a circle (Left/Right or , and .).

Walk into the pool and the screen turns blue: the screen tint.


How it works
------------

sector3dgen.py builds sector3dgfx.bin, loaded at $30000. It holds 15 textures (16 bit:
walls 64 x 64, the door 64 x 128 so it is two units tall, the stair risers 64 x 16, the
sky 256 x 256, the whole dome) and the level. The level is 14 sectors drawn as polygons, which
**bspbuild.py** turns into the sector table, 99 segs in 26 subsectors, a BSP tree of 25
nodes, and the 64 walls for collision. The data also holds four command lists:

* the **frame list**: TARGET (the view, 480 x 240), DEPTH (a buffer per pixel, at
  $100000), CAMERA, TEXTURES, LIGHT (fading to black with distance), SECTORS, SKY (the
  sky repeating 4 times round), FRAMEBEGIN, END;
* the **seg list**: SEGS and END. The program fills in a subsector's first seg and how
  many;
* the **post list**: SPRITE (lamps, barrels and trees, depth tested and transparent),
  PARTICLES (the fountain's 32 drops, depth tested and additive), then TARGET and CLEAR
  for the status bar, and END;
* the **move list**: SECTORS and SECTORMOVE (radius 0.25, height 0.875, steps up to
  0.375), testing every wall.

The level, in world units (64 texels each): the court is 8 x 8 with a sky over walls 4
high. The covered walk's ceiling is 2.5 and its pillars are solid walls. The stairs rise
a quarter unit a step, their ceilings rising too, to a landing 1 up. The gallery's
window is a short sector of its own, its sill 1.5 up, its court side a masked wall of
bars marked impassable. The doorway is three thin sectors: a lintel 2 high each side,
and between them the door, whose ceiling is 0 when it is shut and 2 when it is open.

Each frame the program:

1. reads the time since the last frame from IO_TICKS, and the keys from IO_KEYMAP;
2. with mouse look on, writes IO_MOUSE_TAKE, turns by IO_MOUSE_DX and looks up or
   down by IO_MOUSE_DY (the camera's pitch, at most 70 degrees);
3. works out the step with the fixed point unit, puts it, the feet's height and the
   sector in the move list and runs it. SECTORMOVE slides the player along walls,
   climbs the stairs, stops them at the shut door and the window sill, and says where
   they ended: the floor's height there and the sector;
4. moves the eyes toward the floor's height plus 0.65, an eighth of the way a tick, so
   steps up and down are smooth;
5. on Space near the doorway, sets the door moving; then moves it, writing its sector's
   ceiling height in the sector table (it won't shut on the player);
6. moves the drops: each falls with gravity, and one that reaches the water is thrown up
   again from the spout, one a tick, so they spread out;
7. sets the screen tint: blue while the player is in the pool's sector, else off;
8. puts the camera in the frame list, sets IO_DRAWPAGE and runs the frame list; then
   walks the BSP tree, nearest side first, with a stack. At a node, two fixed point
   multiplies tell which side of the partition the player is on. At a subsector it
   puts the subsector's segs in the seg list and runs it, until IO_G3_FULL says every
   column is closed. Then it runs the post list and draws the help line;
9. writes the page to IO_VID_FLIP and waits until the console has shown it.

The walk visits each subsector at most once and does a handful of soft switch writes for
each, so a frame is a few thousand instructions for the CPU, whatever is on the screen.


Making a level
--------------

A level for bspbuild.py is a list of sectors. Each is a polygon with its corners
counterclockwise, maybe with holes, plus heights, textures and light. Edges two sectors
share become two-sided walls, and every other edge a solid wall. A corner of one polygon
lying on another's edge splits that edge. Textures and flags for particular edges (a
door, bars) go in a list of sides. sector3dgen.py shows it in use as a module;
`bspbuild.py level.json out` does the same from a JSON file, writing the tables to
out.bin with their offsets and counts in out.i and out.a. The comments at the top of
bspbuild.py describe it all.
