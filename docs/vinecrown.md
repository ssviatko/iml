Vinecrown
=========

A first person climb of an overgrown jungle ziggurat, on the 3D hardware's third stage
(docs/3d.md): textured triangles with baked light maps, sprites, and collision against
triangle meshes. You have a machete. Somewhere in the temple are three jade idols; with
all three, climb to the shrine at the top and stand at its altar to claim the crown of
vines.

The game is in the vinecrown directory, in two versions that play exactly the same:
vinecrown68.s for the 68000 and vinecrown816.a for the 65816.


Starting it
-----------

`make` builds both (`make vinecrown` builds just these; the generator needs Python's
numpy). Start a server and fconsole or qconsole, then load the game at $20000 and run it
from the monitor:

    68000:   ./bload -a 20000h vinecrown/vinecrown68.bin     then   G 20000
    65816:   ./bload -a 20000h vinecrown/vinecrown816.bin    then   G 020000

It runs in video mode 6. The status bar shows your health, the idols found, messages
and a help line. Q goes back to the monitor.


The keys
--------

| Key                    | Does |
|------------------------|------|
| W, Up                  | walk forward |
| S, Down                | walk back |
| A, D                   | step left, right |
| Left, Right            | turn |
| Shift                  | run |
| Space                  | jump; in water, swim up (near the surface, jump out); after the end, play again |
| F, Ctrl, left button   | swing the machete |
| M                      | mouse look on or off: across turns, up and down looks |
| T                      | the sound on or off |
| Q                      | quit |

The keys are read from the key map, so several can be held at once. With tconsole or
nconsole there is no key map: each key press is then a short step, the turn keys (Left
and Right, or , and .) turn a fixed amount, and Space gives one jump.


The temple
----------

You start in the courtyard, north of the ziggurat, among trees and ferns. The way in is
through a curtain of vines across the entrance: cut them with the machete. Inside:

* **the hall**, lit by torches, with the stairwell's gate at its south end. The gate is
  sealed until you have two idols;
* **the flooded chamber**, west, behind more vines. Its floor is deep under the water
  (the screen turns blue with your eyes under). An idol lies on the bottom; swim down,
  then hold Space to come back up and out;
* **the dart corridor**, east. Darts fly across it from the north wall, one after
  another: time your run;
* **the crusher corridor**, south from there, with two stone blocks that slam down and
  slowly rise. Past them and one more vine curtain is **the idol room**;
* **the stairwell**, behind the gate, climbing to the second terrace. Two stone
  wardens wake when you take the second idol;
* **the platforms**, on the second terrace's south side, rising and falling to the
  third terrace. Wait on one and step off at the top. An idol is up there;
* **the shrine**, on top, its door sealed until you have all three idols. Spike pits
  guard both ways round it; stand in one and it hurts, so jump out. Its warden wakes
  with the third idol.

Fruit restores 30 health (it is only eaten when you are hurt). Falling a long way hurts.


Sound
-----

Vinecrown has sound effects (no music: the temple is quiet but for what moves in it). They
play in fconsole, through the games' sound driver (docs/game-sound.md). Each is panned by
where it happens from the way you face; the crushers, gates and enemies are heard up to
12 units away, the darts up to 5.

| Sound | When |
|-------|------|
| a whoosh | the machete swings |
| a thwack, a clang | it hits a viper or creeper, a warden |
| a rustle and snap | it cuts a vine curtain |
| a hiss, a rustle, a groan | a viper, creeper or warden sees you |
| a lash, a slam | a viper or creeper strikes, a warden strikes |
| a death hiss, a crunch, falling rubble | a viper, creeper or warden dies |
| a grunt, a long fall | you are hurt, you fall |
| a hop, a thud, a splash | you jump, land, go into the water |
| a bloop, a chime | fruit, an idol |
| stone grinding, a dull thunk | a gate sinks, a sealed gate turns you away |
| a boom, a dart's hiss | a crusher slams down, a dart flies |
| a deep rumble | the wardens wake |
| a fanfare | the crown is yours |


The enemies
-----------

| Enemy    | Health | Damage | |
|----------|--------|--------|-|
| viper    | 2      | 6      | a snake, low and fast |
| creeper  | 3      | 10     | a walking tangle of vines |
| warden   | 6      | 20     | a stone guardian, slow and hard hitting, asleep until enough idols are taken |

Each one waits until it sees you (a sight line through the level, from its eyes to
yours), then hunts you, walking straight at you and sliding round what is in the way. In
reach, it winds up and strikes; the blow lands only if you are still in reach when it
comes down, so step back. After a strike it pauses before the next. A machete hit
knocks it back and makes it reel; when its health is gone it falls and stays dead.
Enemies that lose sight of you keep hunting for three seconds.

The machete reaches 1.7 units past an enemy's edge, and hits every enemy in that reach
and within 60 degrees either side of straight ahead. The swing also cuts vines in reach.


How it works
------------

vinesnd.py builds vinesnd.bin, the 25 sound effects, loaded at $118000, with sndlib.py
(docs/game-sound.md). vinegen.py builds vinegfx.bin, loaded at $30000. It holds:

* 27 textures (16 bit): stone, brick, floor and carved tiles, grass, cliff, water, the
  sky, vines, the sprites (trees, ferns, torches, fruit, the idols, a dart, spikes), the
  enemies' frame strips (64 texels wide a frame: walking, striking, reeling, dead,
  asleep; each frame drawn alone and fitted into its 64, so none spills into the next), the machete, the status bar's heart and bar, and a light map 1024 x 256;
* the level: a map 40 x 48 cells, each with open intervals of height. The generator
  turns them into merged floors, ceilings and walls: 518 triangles, light mapped (4
  texels a unit). The light is baked by ray marches through the cells: the sun, the
  sky's light, and 15 torches;
* the movers: three vine curtains, two gates, two crushers and two platforms, 78
  triangles each with its own MATRIX, named to MOVERS so that they collide where they are
  drawn;
* a light grid (half a unit apart) to light the sprites and the movers where they are;
* tables: the enemy types, the enemies, the pickups, the dart throwers, the movers;
* the command lists: the init list (COLLIDEMESH), the frame list (the sky box, the
  level, the movers, the sprites, the water, the machete as two SCREENTRIS triangles,
  the status bar), the move list (MOVERS and the player's TRACE in move mode), and the
  enemy and sight lists (a TRACE an enemy each).

Each frame the program:

1. reads the time since the last frame from IO_TICKS, the keys from IO_KEYMAP and the
   mouse button from the mouse queue;
2. with mouse look on, turns and looks by the mouse's motion;
3. moves the gates (sinking once enough idols are found), the crushers and the
   platforms; a crusher or platform coming down on you goes back up (a crusher hurts
   first);
4. moves you, as in Mesh3D: gravity, jumping, swimming, riding a platform, a TRACE that
   slides along walls and climbs steps; landing too fast hurts;
5. hurts you on spikes; checks for the win at the altar;
6. swings the machete: at the swing's middle it tests each enemy (distance and angle)
   and each vine curtain;
7. runs the enemies: wakes the sleeping ones when enough idols are taken, runs the sight
   list (a ray from each enemy to you), decides what each does, runs the enemy list (a
   TRACE in move mode each, so they slide round walls and climb steps), then sets each
   one's sprite: the frame, its mirror flag (facing left or right of you) and its light;
8. picks up fruit and idols in reach, and moves the darts;
   (the sounds are started where they happen, by sfx_play)
9. puts the camera, the machete's corners and the health bar into the frame list, runs
   it, draws the messages, and flips the page.

The hardware draws everything and does all the collision, so the program's own work in a
frame is small, whatever is on the screen.
