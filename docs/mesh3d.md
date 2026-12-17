Mesh3D
======

A walk round a room built of triangles, Quake style: the demonstration of the 3D
hardware's third stage, the triangle renderer and collision against triangle meshes
(docs/3d.md). The room is a hall 16 x 16 units and 5 high, lit by four lamps whose light
and shadows are baked into light maps. It has a sunken pool to swim in, three marble
pillars, steps and a ramp up to a raised platform, a lift that carries you up to a ledge
along the east wall, and a crystal turning over a pedestal in the middle. The view is
full 3D: you can look straight up and down, and it leans as you step sideways. There is
nothing to fight; it is there to show the hardware working, and as an example to copy.

The demo is in the mesh3d directory, in two versions that work exactly the same:
mesh3d68.s for the 68000 and mesh3d816.a for the 65816.


Starting it
-----------

`make` builds both (`make mesh3d` builds just these; the generator needs Python's
numpy). Start a server and fconsole or qconsole, then load the demo at $20000 and run it
from the monitor:

    68000:   ./bload -a 20000h mesh3d/mesh3d68.bin     then   G 20000
    65816:   ./bload -a 20000h mesh3d/mesh3d816.bin    then   G 020000

It runs in video mode 6, with a help line and a compass in the status bar. Q goes back
to the monitor.


The keys
--------

| Key                 | Does |
|---------------------|------|
| W, Up               | walk forward |
| S, Down             | walk back |
| A, D                | step left, right |
| Left, Right         | turn |
| Shift               | run |
| Space               | jump; in the pool, swim up (held near the surface, jump out) |
| M                   | mouse look on or off: across turns, up and down looks (Esc also turns it off) |
| Q                   | quit |

The keys are read from the key map, so several can be held at once, and the movement is
timed by IO_TICKS. With tconsole or nconsole there is no key map: each key press is then
a short step, each turn key turns exactly 1/32 of a circle (Left/Right or , and .), and
Space gives one push up.

Things to try: climb the steps or the ramp to the platform; wait on the lift (the metal
slab in the south east corner) and step off at the top onto the ledge; jump into the
pool (the screen turns blue when your eyes are under water) and hold Space to get out;
stand under the raised lift and it won't come down on you. The compass's purple end
points north.


How it works
------------

mesh3dgen.py builds mesh3dgfx.bin, loaded at $30000. It holds 10 textures (16 bit, 64 x
64: brick, floor tiles, ceiling, marble, metal, pool tiles, water, crystal, a
lamp) and a light map, a gray texture 256 x 128. The room is built of quads (two
triangles each): 106 triangles for the room, 2 for the water, 12 for the lift and 12 for
the crystal. The light maps are 4 texels a unit; the generator packs every quad's part
into the one texture and bakes it from the four lamps, with a ray to each lamp for the
shadows. The data also holds three command lists:

* the **init list**: COLLIDEMESH, the room, the lift and the water (its surface byte has
  bit 7 set, and the command's flag bit 0, so it doesn't block), run once;
* the **frame list**: TARGET (the view, 480 x 240), DEPTH (a buffer per pixel, at
  $100000), CAMERA in full 3D, TEXTURES, LIGHT (fading to black with distance), CLEAR
  (color and depth), then the room (MATRIX the identity, VERTICES, TRIANGLES with light
  maps), the lift (its MATRIX, VERTICES, TRIANGLES), the crystal (its MATRIX, VERTICES
  with a light per vertex, Gouraud TRIANGLES), the lamps (world SPRITE), the water
  (two-sided translucent TRIANGLES, drawn last), then TARGET and CLEAR for the status
  bar, the compass (SCREENTRIS) and END;
* the **move list**: MOVERS (the lift: its triangles and matrix) and TRACE in move mode
  (a box 0.5 x 0.5 x 0.9, steps up to 0.4, floors up to 45 degrees).

Each frame the program:

1. reads the time since the last frame from IO_TICKS, and the keys from IO_KEYMAP;
2. with mouse look on, writes IO_MOUSE_TAKE, turns by IO_MOUSE_DX and looks up or down
   by IO_MOUSE_DY (at most 77 degrees);
3. moves the lift: it waits 2.5 seconds at each end and moves 1 unit a second, its height
   written in its matrix in both the frame list and the move list. Coming down on the
   player, it goes back up;
4. turns the crystal (sin and cos from the fixed point unit, into its matrix) and bobs it
   up and down;
5. moves the player. The step comes from the keys and the yaw; gravity (14 units a second
   a second; a quarter of it in the water, sinking at most 1 a second) changes the speed
   up; Space sets it (a jump, 5 a second, from the ground; swimming up in the water, and a
   jump out near the surface). Standing on the ground, the move reaches 0.4 down instead,
   to stay on the ramp and the steps going down. Standing on the lift, the player is
   first carried by however far it moved. The program puts the start and the end in the
   TRACE command and runs the move list; TRACE slides the box along the walls, climbs the
   steps, and says where it ended, whether it is on the ground and what it stands on (the
   mover number: the lift). A ceiling ends a jump;
6. leans the view (the camera's roll) toward the side it steps to;
7. sets the screen tint: blue while the eyes are under the water's surface over the pool,
   else off;
8. puts the camera and the compass's corners in the frame list, sets IO_DRAWPAGE, runs
   the frame list and draws the help line;
9. writes the page to IO_VID_FLIP and waits until the console has shown it.

The hardware does all the drawing and the collision, so a frame is a few hundred
instructions for the CPU, whatever is on the screen.


Making a level
--------------

mesh3dgen.py is the example: a level is a list of quads (a corner and two edges, the
front the side they turn counterclockwise from), each with a texture (64 texels a unit)
and whether it gets a light map. face() and box() make the quads of a wall, a floor or a
block. The generator then:

* turns them into vertices and triangles (TRIANGLES entries, with the texture's u and v
  at each corner);
* gives each light mapped quad a part of the light map (a texel a quarter unit, plus a
  border), bakes it (each texel's light from each lamp: falloff, the angle, and a shadow
  ray tested against every triangle; plus an ambient level), and puts the light map's u
  and v in its entries;
* puts the same triangles in the collision mesh, with a surface byte each.

Moving parts (the lift) are given in their own coordinates, drawn with their own MATRIX
and named to MOVERS by their first triangle and count, so changing one matrix moves both
the picture and the collision.
