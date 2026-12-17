Walk3D
======

A walk through a small 3D maze: the demonstration of the 3D hardware's first stage
(docs/3d.md). Brick, stone and wood rooms joined by sliding doors, with lamps, barrels
and pillars, and a loose stone to push out of a wall. There is nothing to fight; it is
there to show the hardware working, and as an example to copy.

The demo is in the walk3d directory, in two versions that work exactly the same:
walk3d68.s for the 68000 and walk3d816.a for the 65816.


Starting it
-----------

`make` builds both (`make walk3d` builds just these). Start a server and fconsole or
qconsole, then load the demo at $20000 and run it from the monitor:

    68000:   ./bload -a 20000h walk3d/walk3d68.bin     then   G 20000
    65816:   ./bload -a 20000h walk3d/walk3d816.bin    then   G 020000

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
| Space               | open or close the door in front of you; push a loose stone |
| M                   | mouse look on or off (Esc also turns it off) |
| Q                   | quit |

The keys are read from the key map, so several can be held at once. The movement is
timed by IO_TICKS, so it is the same speed whatever the frame rate.

With tconsole or nconsole there is no key map (a terminal reports no key releases): each
key press is then a short step, and each turn key turns exactly 1/32 of a circle
(Left/Right or , and .). The picture only shows in nconsole.

One stone in the wall between the two stone rooms on the right is loose. Push it and it
slides two cells away from you, opening a passage.


How it works
------------

walk3dgen.py builds walk3dgfx.bin, loaded at $30000: 13 textures (64 x 64, 16 bit),
the 24 x 24 map, the wall types, the slide map, and two command lists:

* the **frame list**: TARGET (the view, 480 x 240), DEPTH (a buffer per column),
  CAMERA, TEXTURES, LIGHT (fading to black with distance), CLEAR (the depth buffer),
  RAYCAST (the walls, the textured floor and ceiling, and the hit list), SPRITE (23
  world sprites), then TARGET and CLEAR for the status bar, and END;
* the **move list**: GRID and GRIDMOVE.

Each frame the program:

1. reads the time since the last frame from IO_TICKS, and the keys from IO_KEYMAP;
2. with mouse look on, writes IO_MOUSE_TAKE and turns by IO_MOUSE_DX;
3. works out the step with the fixed point unit (the sine and cosine of the yaw, two
   16.16 multiplies), puts it in the move list and runs it: GRIDMOVE slides the player
   along the walls and stops them at closed doors;
4. on Space, looks at the middle column's entry in RAYCAST's hit list: a door or a
   loose stone less than 1.75 away is set moving;
5. moves the doors (their bytes in the slide map) and the push wall (its slide, then
   its cell in the map, as it goes from one cell to the next);
6. puts the camera in the frame list, sets IO_DRAWPAGE to the page not shown and runs
   the list, then draws the help line with the character plotter;
7. writes the page to IO_VID_FLIP and waits until the console has shown it.

The CPU does very little of the work: a frame is a few hundred instructions, whatever
is on the screen, so the demo stays smooth with IO_SPEED holding the CPU to a few MHz.
