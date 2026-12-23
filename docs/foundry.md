Foundry Fall
============

Little foundry workers in yellow hard hats, the Clinkers, drop out of a chute into a
rusting industrial plant. They walk, and they keep walking: over the edge of a lava pit,
off a girder too high to survive, back and forth between two walls. Give them jobs so
that enough of them reach the exit door, the one with a torch burning on each side.

There are two versions that play exactly the same: foundry/foundry68.s for the 68000 and
foundry/foundry816.a for the 65816. There are 30 levels, some of them wider than the
screen. It's played with the mouse.


Contents
--------

* Starting it
* The screen
* The Clinkers
* The jobs
* The panel and the keys
* The levels
* Tips
* How it works


Starting it
-----------

`make` builds both versions (`make foundry` builds just these two). The game needs
fconsole or qconsole, which have the mouse, and the system ROM (docs/mouse.md). Start a
server with one of them, then load the game at $20000 and run it from the monitor:

    68000:   ./bload -a 20000h foundry/foundry68.bin      then   G 20000
    65816:   ./bload -a 20000h foundry/foundry816.bin     then   G 020000

copywarez.sh also puts both programs and the sprite table on vol0, in /FOUNDRY
(FOUNDRY.68, FOUNDRY.816, FOUNDRY.SPR).

**The title screen:**

* Type a level's number to go straight to it (2 then 5 for level 25; two digits within
  2 seconds make one number), or step through them with the left and right arrows (or -
  and +).
* A click, Space or Return starts it.
* Q (or Escape) goes back to the monitor.

**Each level** opens with its name, how many Clinkers there are, the share you must
rescue, the release rate and the time allowed. Click to begin.


The screen
----------

The playfield is the top 224 rows: the plant, its terrain, the chute and the exit.

**Wider levels.** Some levels are up to twice the screen's width; the view starts with the
chute in it. To see the rest:

* the left and right arrow keys pan 16 pixels a press (hold them down to keep going);
* the mouse at the playfield's left or right edge pans while it stays there.

A blinking arrow at the playfield's left or right edge means there's more of the level
that way.

| What you see | What it is |
|--------------|------------|
| Rusty brown slag and red brick | Terrain the Clinkers can dig, bash and mine through |
| Riveted steel plates | Terrain nothing gets through |
| Lava | Glowing orange and moving. Death to anything that touches it. |
| The chute | The hopper at the top that the Clinkers come out of. Its warning lamps blink. |
| The exit | A glowing arched doorway, a torch burning on each side. A Clinker that walks into it is rescued. |

The plant behind the terrain (girders, pipes, panels, turning fans) is scenery.

Below the playfield is the status line:

    OUT 07   IN 040%   TIME 3:12          BUILDER

* **OUT:** Clinkers in the plant now.
* **IN:** the share of this level's Clinkers rescued so far.
* **TIME:** what's left; when it runs out, the level ends.
* **On the right:** what the Clinker under the mouse is doing.

At the bottom are the panel's buttons.

**The cursor:**

* a cross over the playfield;
* a selection box when it's over a Clinker (click then to give it the job chosen);
* an arrow over the panel.


The Clinkers
------------

**Walking**

* A Clinker walks until something stops it.
* It steps up ledges of up to 6 pixels and down drops of up to 3.
* A higher wall turns it round, unless it's a climber.
* At the edge of the plant it turns round.

**Falling**

* It survives a fall of up to 64 pixels.
* Any further is fatal, unless it's a floater.
* Falling out of the bottom of the plant is fatal too.

**Hazards**

* Lava burns it up.
* A blocker turns it round.

The chute lets them out one at a time, at the release rate.


The jobs
--------

Choose a job on the panel (or press 1-8), then click a Clinker. Each level gives you a
number of each job; the number is on its button.

| Key | Job | What it does |
|-----|-----|--------------|
| 1 | CLIMB | For good: it climbs walls instead of turning back. At the top it steps over. A ceiling knocks it off, facing the other way. |
| 2 | FLOAT | For good: when it falls more than 16 pixels it opens a canopy and drifts down safely, from any height. |
| 3 | BOMB | A 5 second countdown, shown over its head, then it explodes, blowing a round hole in slag and brick (not steel). |
| 4 | BLOCK | It stands with its arms out, and everyone else turns round at it. |
| 5 | BUILD | It lays 12 bricks, a staircase rising 2 pixels every 4 across, then shrugs and walks on. |
| 6 | BASH | It punches a tunnel straight ahead. |
| 7 | MINE | It swings a pick, cutting a tunnel down and ahead at a slant. |
| 8 | DIG | It digs straight down. |

**Climb and float** can both be given to the same Clinker. Neither stops it walking.

**Bomb:** the bomber is lost. Use it to blast through a thin wall, or to free a blocker.

**Block:** a blocker stays a blocker until it's given another job (build, bash, mine or
dig). That job ends the block and the others can pass. It also falls if the ground
under it goes.

**Build:** if something solid is in the way at head height, the builder stops and turns
round. Bricks are slag-like terrain: they can be dug again.

**Bash:** it stops when there's nothing more ahead to bash, or when it hits steel.

**Mine:** at steel it turns round and walks.

**Dig:** with nothing left under it, it falls; at steel it stops and walks on.

A job is only given if it makes sense:

* Building, bashing, mining, digging and blocking need a Clinker on the ground, walking
  or at another job.
* A Clinker doesn't get a job it already has.
* None of a job is used up when it isn't given.


The panel and the keys
----------------------

The buttons, left to right:

| Button | Key | Does |
|--------|-----|------|
| − (its number: the level's release rate) | - | slower release (not below the level's) |
| + (its number: the release rate now) | + or = | faster release, up to 99 |
| the 8 jobs (lit: the one chosen) | 1-8 | choose the job |
| pause (lit while paused) | P | pause; you can still choose jobs and give them |
| nuke | N N | press twice within a second: every Clinker gets a bomb, and no more come out |
| | F | fast forward (3 times as fast); again for normal speed |
| | T | the sound: all on, effects only, silent (also on the title screen) |
| | ← → | pan a wider level (the mouse at the playfield's edge pans too) |
| | Escape | give up this level (back to the title screen) |

Holding − or + down keeps changing the rate.

**The level ends** when every Clinker is out and none are left in the plant, or when
the time runs out. If you rescued enough, the next level comes; if not, you try again.
Escape on the result goes back to the title. After the thirtieth level you've saved
the foundry.


The levels
----------

docs/foundry-levels.md is a guide to every level: its layout, a solution that has been
played through, and tips. It has spoilers.

| No. | Name | Width | Clinkers | Rescue | Jobs |
|-----|------|-------|----------|--------|------|
| 1  | FIRST SHIFT      | 480 | 10 | 50% | 2 dig, 2 build, 2 block |
| 2  | DIG DEEP         | 480 | 10 | 70% | 5 dig |
| 3  | LAVA RUN         | 480 | 12 | 60% | 4 build, 2 block |
| 4  | THE WALL         | 480 | 12 | 70% | 3 bash, 3 climb |
| 5  | HIGH FURNACE     | 480 | 10 | 80% | 10 float |
| 6  | STEEL FLOOR      | 480 | 12 | 70% | 5 mine |
| 7  | HOLD THE LINE    | 480 | 15 | 50% | 2 block, 4 build |
| 8  | BLAST FURNACE    | 480 | 10 | 80% | 2 bomb, 1 block |
| 9  | CLIMB THE STACKS | 480 | 12 | 70% | 12 climb, 12 float |
| 10 | FOUNDRY FLOOR    | 480 | 20 | 60% | 3 build, 2 block, 2 float, 2 dig |
| 11 | NIGHT SHIFT      | 640 | 12 | 80% | 4 dig |
| 12 | BRIDGE WORKS     | 480 | 15 | 60% | 4 build, 1 block |
| 13 | THREE STACKS     | 720 | 12 | 90% | 12 climb |
| 14 | DEEP MINE        | 480 | 12 | 80% | 3 mine |
| 15 | THE GAUNTLET     | 720 | 12 | 90% | 4 bash |
| 16 | FLOAT DOWN       | 480 | 10 | 70% | 10 float, 2 build, 1 block |
| 17 | BOMB SQUAD       | 480 | 10 | 70% | 3 bomb |
| 18 | STAIRWAY         | 480 | 12 | 80% | 3 build |
| 19 | LAVA LAKE        | 480 | 15 | 50% | 5 build, 1 block |
| 20 | DIG AND BASH     | 720 | 12 | 75% | 2 dig, 3 bash |
| 21 | CHIMNEY          | 480 | 10 | 80% | 10 climb |
| 22 | SLAG HEAP        | 480 | 12 | 50% | 2 build, 1 block |
| 23 | MINER'S LUCK     | 480 | 12 | 80% | 2 mine |
| 24 | PRESSURE VALVE   | 480 | 20 | 90% | 2 bomb, 1 block |
| 25 | OVER THE TOP     | 480 | 12 | 75% | 12 climb, 2 dig |
| 26 | RIVETS           | 480 | 15 | 85% | 3 bash |
| 27 | FIREWALK         | 800 | 12 | 60% | 5 build, 1 block |
| 28 | THE DROP         | 480 | 15 | 70% | 15 float, 1 block |
| 29 | SMELTER          | 480 | 15 | 50% | 15 float, 4 build, 1 block |
| 30 | FINAL POUR       | 960 | 20 | 70% | 3 bash, 3 build, 2 block, 20 climb |


Tips
----

* **Pause and think.** Jobs can be given while paused, so pause (P), set things up, and
  go on.
* **Hold the line.** A blocker keeps the rest safe while one Clinker does the work. When
  the way is ready, give the blocker a job, and the crowd follows.
* **Bridges.** A bridge of 12 bricks spans 48 pixels and climbs 24. Start it right at
  the edge. For a wider gap, give a second build to the builder when it shrugs at the
  end of the first.
* **Watch the drop.** A Clinker that walks off the end of a bridge or a ledge still has
  to survive the fall to the ground: 64 pixels at most.
* **Bombs make holes, not friends.** The hole is round, 20 pixels across, centered a
  little above the bomber's feet. Stand it right against a thin wall.
* **The nuke** ends a level that can't be won any more without waiting out the clock.
* **Look before you leap.** On a wide level, pan along it first (pause if you like) to
  see what's between the chute and the exit.
* **Faster release** gets a crowd moving at once. Slower gives each worker time to finish
  before the next one arrives.


How it works
------------

The game uses the machine's hardware for nearly everything it draws:

* **The tile layer** (docs/accelerators.md) is the plant behind the terrain, 30 × 14
  tiles of 16 × 16. Its lava and fan tiles animate: every 8 frames each is changed to
  the next of its 4 frames, one byte in the map each.
* **The video memory** holds the terrain, over the layer. Air is the layer's overlay
  color, so the plant shows through it, and a hole dug is just a blitter fill with that
  color.
* **Scrolling.** The screen is a 480 pixel window on a level up to 960 wide. Panning is
  one blitter copy that slides the screen along, then the strip that comes into view is
  drawn from the terrain mask; the tile layer scrolls by changing its scroll x.
* **The terrain mask**, a byte a pixel at $050000, is what the Clinkers walk on: air,
  slag, steel, brick or lava.
  * A level is a list of rectangles and ramps. DMA fills the mask with them a row at a
    time.
  * The screen is then drawn from the mask: each run of a material is a blitter copy of
    its texture, a 64 × 64 picture in memory.
* **The blitter** also draws the chute and the exit (transparent copies, redrawn every 8
  frames so the lamps blink and the glow flickers) and the panel's icons. The character
  plotter draws the text.
* **Sprites:**
  * the Clinkers, 16 × 16, up to 40;
  * their countdowns, 8 × 8;
  * the two torches;
  * the "more this way" arrows at the playfield's edges;
  * the mouse cursor, which is linked in after them (MOUSE_SPRITE).

  A sprite's picture is a pointer into the graphics, so animating it changes one
  address.
* **Multiply and divide** work out the mask's row addresses, the percentages and the
  clock. On the 65816, MVN copies each level's map.
* **The mouse:** the system ROM's handler calls the game's callback for each event, at
  interrupt time. The callback puts it in a ring that the main loop reads.
  * The cursor changes with what's under it: a ROM cursor (MOUSE_SHAPE), or the game's
    own selection box (MOUSE_CUSTOM).
* **Timing:** 30 frames a second (IO_TICKS), each drawn between two of the console's
  frames (IO_VIDBUSY).

foundrygen.py draws all the graphics and lays out the levels. It writes them as one
binary, foundrygfx.bin, which both versions carry at $30000, so they have exactly the
same pixels and levels. It also writes where each thing is in it, for each assembler
(foundrygfx.i, foundrygfx.a). ACME can only make 64K, so make pads the 65816's code
to 64K and adds foundrygfx.bin after it.

foundrygen.py also writes the sprites as a sprite table file, foundry/foundry.spr, to
look at in the sprite editor (docs/sprite-editor.md): copy it onto a volume (`./filer
vol0 -e -s foundry/foundry.spr -d FOUNDRY.SPR`) and LOAD TBL it. The editor takes 64
sprites, so it has the right-facing Clinker frames (the left-facing ones are their
mirror images), the frames that face neither way, the countdown digits (8 × 8), the
torches and the arrows: 59 in all.

Memory:

| Address | What |
|---------|------|
| $020000-$02FFFF | the program and its variables (on the 65816: bank 2, with the direct page at $00D000 and a stack below $00E000) |
| $030000-$04BFFF | the graphics and the levels |
| $04C000- | the sprite table |
| $04D000- | the tile layer's map |
| $050000-$0847FF | the terrain mask: the level's width × 224 |
| $088000-$0A032D | the sounds (foundrysnd.py) |

The two versions are kept routine for routine the same, so a change to one goes into
the other.


Sound
-----

With fconsole or qconsole the game has music and sound effects: a title theme, three tunes the
levels take in turn, a jingle for the result and a fanfare for the end, and an effect
for each Clinker out of the chute, each job, rescue, splat, burn, bomb, brick and dig,
the buttons and the nuke, panned to where it happens. T switches between all on,
effects only and silent. docs/game-sound.md has how it's made.
