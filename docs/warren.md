Iron Warren
===========

You drive a tank through a large, randomly built maze of steel walls. Somewhere in it
are hives, and every few seconds each hive sends out a drone that hunts you down.
Destroy every hive to clear the level. The next level has a new maze, more hives, and
faster drones that come out more often.

The game is in the warren directory, in two versions that play exactly the same:
warren68.s for the 68000 and warren816.a for the 65816.


Starting it
-----------

`make` builds both versions (`make warren` builds just these two). Start a server and a
console that shows graphics: fconsole or qconsole, or nconsole in a terminal of at least 480 x 136
characters. tconsole only shows text, so the game won't appear there. Then load the
game at $20000 and run it from the monitor:

    68000:   ./bload -a 20000h warren/warren68.bin     then   G 20000
    65816:   ./bload -a 20000h warren/warren816.bin    then   G 020000

copywarez.sh also puts both programs and the sprite table on vol0, in /WARREN
(WARREN.68, WARREN.816, WARREN.SPR).

The title screen comes up. Press Space to play, or Q (or Escape) to go back to the
monitor. The screen is restored to text when you leave.

The game runs at its full speed even with the CPU held to 4 MHz by IO_SPEED, because the
machine's graphics hardware does nearly all its drawing (see How it works). Below about
2 MHz it starts to slow down.


The screen
----------

The view follows your tank and scrolls smoothly as you drive. The status bar along
the bottom shows:

    SCORE 001250 TANKS 3 LEVEL 02 HIVES 04

TANKS is how many tanks you have left, counting the one you're driving. HIVES is how
many hives remain on this level.

What you'll see in the maze:

* **Your tank**: green, with its gun showing the way it faces. It blinks while it's
  safe (see below).
* **Walls**: blue-gray steel blocks. Nothing gets through them.
* **Crates**: wooden boxes that block some passages. Two shots break one: the first
  cracks it, the second destroys it.
* **Hives**: big glowing red and orange reactors, 2 x 2 tiles, that pulse on and off.
* **Drones**: spinning purple machines with a glowing eye.
* **Rubble**: dark scorch marks where a crate or a hive used to be. You can drive over
  them.


Keys
----

| Key                     | Does                                                    |
|-------------------------|---------------------------------------------------------|
| Left arrow or A         | turns the tank left, an eighth of a turn                |
| Right arrow or D        | turns the tank right, an eighth of a turn               |
| Up arrow or W           | one speed faster (up to 3)                              |
| Down arrow or S         | one speed slower: 2, 1, stop, then reverse              |
| X                       | stop at once                                            |
| Space                   | fire                                                    |
| M                       | the map of the whole maze (any key goes back)           |
| P                       | pause (any key goes on)                                 |
| T                       | the sound: all on, effects only, silent (also on the title) |
| Q or Escape             | give up this game and go back to the title screen       |

The tank faces one of 8 directions: up, down, left, right, and the four diagonals. **Its
speed is a setting, not a key you hold down.** Press Up once and the tank rolls along
at speed 1 until you change it. Speeds 1, 2 and 3 cover about 2, 4 and 6 tiles a
second. Speed -1, one press of Down below a stop, drives slowly backwards.

The game reads key presses, not keys held down (it doesn't use the key map that
fconsole and qconsole keep, so it plays the same in every console), which is why the
controls work this way. Holding an arrow key still works: the keyboard repeats it, so
holding Left keeps turning.


Rules
-----

* **Drones**
  * A drone that touches your tank destroys it, and itself.
  * Each hive lets out a drone every few seconds, into the cell in front of it.
  * There is a limit on how many drones can be about at once. When it's reached, the
    hives wait until you shoot some down.
* **Hives**
  * A hive takes 6 hits.
  * Destroying the last hive ends the level. Every drone left explodes, and you get a
    bonus.
* **Your shells**
  * At most 4 can be in the air at a time, with a fifth of a second between shots.
  * A shell flies about 240 pixels (15 tiles) before it burns out.
  * Shells stop at walls, crates and hives, and destroy the first drone they meet.
* **Losing a tank**
  * When your tank blows up, every drone vanishes, the hives start their countdowns
    again, and your next tank appears where you started the level.
  * Each new tank, and the first tank of each level, is safe for 3 seconds. It blinks
    while it's safe, and drones pass through it.
* **The end**: when the last tank is gone, the game is over. Press Space (after a
  second), or wait, to go back to the title.

### Scoring

| For                          | Points          |
|------------------------------|-----------------|
| a drone                      | 50              |
| a crate (when it breaks)     | 10              |
| a hive                       | 500             |
| clearing a level             | 1000 x the level |

You get another tank every 10,000 points, up to 9. The high score is kept until the
game is loaded again.

### How the levels get harder

| Level | Hives | A hive's drone every | Drones at once | Drone speed |
|-------|-------|----------------------|----------------|-------------|
| 1     | 3     | 4.7 s                | 5              | 1.6         |
| 2     | 4     | 4.3 s                | 6              | 1.8         |
| 3     | 5     | 4.0 s                | 7              | 2.0         |
| 4     | 6     | 3.7 s                | 8              | 2.2         |
| 5     | 7     | 3.3 s                | 9              | 2.4         |
| 8     | 10    | 2.3 s                | 12             | 2.4         |
| 11 on | 10    | 1.5 s                | 15, then 16    | 2.4         |

Drone speed is on the same scale as your tank's speeds 1 to 3. Drones never quite match
your top speed: even from level 5 on they go 2.4 against your 3, so at full speed you
can stay ahead of them. You can't stay ahead of the ones coming the other way, though.


Tips and techniques
-------------------

**Driving**

* **Set a speed and steer.** You don't hold the throttle, so think of Up and Down as
  a gear lever. Speed 3 is for crossing open stretches of the maze. Speed 1 is for
  lining up a shot or easing round a corner. X stops at once, which beats pressing
  Down three times when a drone appears.
* **Let the tank find the corner.** If you drive straight into a wall within 10 pixels
  of an opening, the tank slips sideways into it on its own. So you don't need to line
  up exactly before a side passage. Turn early, keep moving, and it slides in.
* **Diagonals slide along walls.** Driving diagonally into a wall doesn't stop you: the
  tank keeps sliding along the wall in whichever direction is still open. That's a
  quick way to follow a corridor that bends.
* **Back out of dead ends.** Speed -1 drives backwards with the gun still pointing
  ahead. Use it to retreat from a dead end while still covering the way in.

**Fighting drones**

* **Drones are predictable.** Every drone takes the shortest route through the maze to
  the cell you're in. It goes from cell to cell along the middle of the corridors, and
  only heads straight for you once it's in your own cell. So you always know where
  they'll come from: the passages between them and you.
* **Hold a corridor.** Park facing down a long straight corridor that leads toward
  the hives. Drones coming up it are in a line, and every shot finds one. Fire in
  short bursts: four shells at a time, with a short pause between shots.
* **Don't let them reach your cell.** Once a drone is in your cell it comes straight
  at you, and there's little room to shoot it. Hit drones in the corridor before they
  arrive.
* **Use crates as shields.** Drones won't go through crates, and shells don't either.
  A crate between you and the hives forces drones the long way round. Don't shoot
  every crate you see.
* **Use crates as shortcuts too.** Two shots open a crate, and that can cut a long walk
  to a hive. Remember that it then opens a shortcut for the drones as well.

**Taking out hives**

* **Every hive sits in a dead end**, with only one way in. That way in is also where
  its drones come out: into the cell right in front of it.
* **Don't park in front of a hive.** A new drone appears in that front cell, so if you
  sit there it can appear right on top of you. Shoot from one cell further back,
  straight down the passage. A hive is a big target, 2 x 2 tiles, and a shell can't
  miss it from in line.
* **Six hits, then move on.** Count your shots: 4 shells, a short pause, then 2 more
  finish it.
* **A hive sealed by a crate can't let anything out**, but you can't reach it either.
  Break the crate when you're ready to deal with that hive, not before.
* **Use the map.** Press M at any time: the game pauses and shows the whole maze.
  Hives blink red and yellow, drones are purple dots, and your tank blinks yellow.
  Plan a route to the nearest hive. When several are close together, take the ones
  whose drones would come up behind you first.

**Staying alive**

* **A lost tank buys a breather.** Every drone vanishes and the hives start counting
  again, and the new tank is safe for 3 seconds. Use those seconds to drive, not to
  fight.
* **The level counts drones at once, not drones in total.** Shooting drones near the
  hive you're attacking keeps the count down. But a hive keeps producing until it's
  destroyed, so the hives are the real targets.
* **Bank tanks early.** A tank more comes every 10,000 points. The level bonus grows
  with the level (5,000 for clearing level 5), so clearing levels quickly is the
  surest way to earn tanks.


How it works
------------

The game runs in video mode 6: 480 x 272 pixels, 4096 colors. The top 256 rows are the
view of the maze; the bottom 16 are the status bar. It uses the machine's graphics
hardware for nearly all its drawing: the sprites of docs/advanced-graphics.md and the
accelerators of docs/accelerators.md. So it runs at its full 30 frames a second even
with the CPU held to 4 MHz (IO_SPEED).

* **The maze** is 64 x 64 tiles of 16 x 16 pixels, 21 x 21 cells.
  * A depth-first walk builds a maze with exactly one route between any two cells.
  * Then about 35 more walls are opened, half of them filled with crates, so the maze
    has loops.
  * Hives are placed only in dead ends, at least 6 cells from your start and 3 from each
    other, so they never cut the maze in two.
* **The maze on the screen is the tile layer.** The game's map of tiles is the layer's
  map, so the view scrolls by changing two numbers. A crate breaking is one byte
  written to the map, and the hives glow by changing theirs every 8 frames. The
  playfield's video memory is the layer's overlay color ($0F0F). Messages, the pause
  screen and the map are drawn there, over the maze, and a blitter fill takes them away.
* **Sprites.** Everything that moves is a hardware sprite: the tank, 4 shells, 16 drones
  and 16 explosions, 37 sprites in one table. The shell is an 8 x 8 sprite; the rest are
  16 x 16. Each sprite points at its picture in the game's graphics, so turning the tank
  or animating a drone is one address; nothing is copied.
* **Text and rectangles.** The character plotter draws the text, in the machine's own
  font. The blitter fills rectangles (the status bar, the map's squares, the title's
  background) and copies the title screen's tiles from memory.
* **Drones find you** through a breadth-first search of how many cells each cell is from
  yours. Each drone steps to a neighbouring cell closer to you.
  * The search runs only when you move to another cell, or a crate or a hive goes.
  * It reads a table of which walls of each cell can be passed. That table is worked out
    as the level starts, and again for just the cells around a crate or a hive when it
    goes.
* **Timing.** The game runs at 30 frames a second, a frame every 2 ticks of IO_TICKS.
* **No flicker.** Before it changes the screen each frame, the game waits for the
  console to finish drawing one (IO_VIDBUSY goes from $80 to $00). Its changes then
  land between two of the console's frames.
  * When IO_VIDCONSOLE says no console draws the screen (tconsole), it doesn't wait.
  * It waits at most 2 ticks, so a console slower than the game doesn't slow it down.
* **The rest.**
  * The 65816 uses the hardware multiply for the level's numbers and for centering text,
    and MVN to clear and fill its tables.
  * The 68000 uses DMA for clearing and filling.
* **Graphics.** warrengen.py draws all the pictures, the tiles, the sprites and the font,
  and writes them for both assemblers (warrengfx.i, warrengfx.a). Both versions show
  exactly the same pixels. The sprites' transparency color is $0F0F.
* **The sprites in the sprite editor.** warrengen.py also writes them as a sprite table
  file, warren/warren.spr: the tank's 8 directions, the drone's 4 frames, the
  explosion's 6, then the 8 × 8 shell. Copy it onto a volume (`./filer vol0 -e -s
  warren/warren.spr -d WARREN.SPR`) and load it with the sprite editor's LOAD TBL
  (docs/sprite-editor.md).

Memory it uses:

| CPU   | Program and variables | Sprite table    | Other                                    |
|-------|-----------------------|-----------------|------------------------------------------|
| 68000 | $020000-$029BFF       | $030000-$03029B | the sounds $034000-$048335; the monitor's stack |
| 65816 | $020000-$02A2FF (bank 2) | $030000-$03029B (bank 3) | the sounds $034000-$048335; direct page $00D000, stack $00DFFF |

The two versions are kept routine for routine the same, so a change to one goes into
the other.


Sound
-----

With fconsole or qconsole the game has music and sound effects: a title theme, the maze's music,
a fanfare when the hives are gone and a tune for the game over, and an effect for
firing, each hit, each explosion, drones coming out and extra tanks, panned to where it
happens. T switches between all on, effects only and silent. docs/game-sound.md has
how it's made.
