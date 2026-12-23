Abyssal Salvage
===============

A small salvage sub works its way down through a sunken wreck and the sea floor around
it. Each wave is one screen of the deep, scattered with pearls: gather every one and the
salvage hatch opens; steer into it to go down to the next wave. Run out of air and the
crew has to surface, and that sub is lost. The deeper it goes, the more there is that
wants it gone: stinging jellies, darting shrimp, morays in the walls, octopuses that
steal pearls, old mines, pufferfish, anglerfish with lures that look just like pearls,
hermit crabs, currents and electric eels.

There are two versions that play exactly the same: abyssal/abyssal68.s for the 68000 and
abyssal/abyssal816.a for the 65816. There are 30 waves. It's played with the mouse.


Contents
--------

* Starting it
* Steering
* The screen
* Pearls and pickups
* The creatures
* Currents and vents
* Air, subs and scoring
* The high scores
* Tips
* How it works


Starting it
-----------

`make` builds both versions (`make abyssal` builds just these two). The game needs
fconsole or qconsole, which have the mouse, and the system ROM (docs/mouse.md). Start a
server with one of them, then load the game at $20000 and run it from the monitor:

    68000:   ./bload -a 20000h abyssal/abyssal68.bin      then   G 20000
    65816:   ./bload -a 20000h abyssal/abyssal816.bin     then   G 020000

copywarez.sh also puts both programs and the sprite table on vol0, in /ABYSSAL
(ABYSSAL.68, ABYSSAL.816, ABYSSAL.SPR).

**The title screen:**

* A click, Space or Return dives (starts the game).
* The wave selector, "< WAVE nn >", picks the wave to start at: click its arrows, roll
  the mouse wheel, or press the arrow keys (or - and +). Any of the 30 waves can be
  chosen; an arrow is dimmed at wave 1 or 30.
* T changes the sound: all of it, the effects only, none.
* H shows the high score table.
* Q (or Escape) goes back to the monitor.

**Each wave** opens with its number and name across the middle for two seconds. The sub
starts where the wave puts it, and the creatures start arriving.


Steering
--------

The pointer is a small reticle, and the sub swims to wherever it is. How hard the sub
accelerates depends on how far away the reticle is: the farther, the harder (at full
strength from 160 pixels out). As it closes in, the push fades and the water slows it,
so it eases in and stops on the reticle (within 2 pixels it's there). Move the reticle
and the sub chases it; put it down where you want the sub to wait. A stunned sub gets no
push and coasts to a stop.

The sub turns to face the way it's moving (32 headings), its top speed is 5.4 pixels a
frame, and it stops against rock and walls without harm.

**The buttons and keys while playing:**

| Button or key | Does |
|---------------|------|
| left button (held) | fires darts the way the sub is facing (4 at a time at most) |
| right button | sets off a sonar charge: every creature on the screen is destroyed |
| middle button, P or Space | pauses (the same again goes on) |
| T | the sound: all, effects only, none |
| Escape | gives up the game |


The screen
----------

The status bar across the top shows the score, the wave, the subs left, the sonar
charges, the stings taken this wave (see the moon jelly) and the air, as a gauge
that turns red under 10 seconds. Below it, the playfield: 480 x 256 pixels of
water, rock, sand and hull plating, in 15 x 8 tiles of 32 pixels. The water darkens
from blue-green on the reef to black-blue in the strongroom.


Pearls and pickups
------------------

The sub takes anything whose middle is within 20 pixels of its own: it doesn't have to
swim right over it.

| Thing | What it does |
|-------|--------------|
| Pearl | gather them all to open the hatch. 100 points + 10 x the wave. Pearls taken in a quick run chime higher and higher |
| Black pearl | rare. It drifts away from the sub when the sub comes within 100 pixels (half a pixel a frame; walls stop it). It's worth 5000 (10,000 in wave 30), losing 100 every second from the wave's start; at 0 it's gone. It isn't needed to open the hatch |
| Oxygen canister | 15 seconds more air (99 at most) |
| Sonar charge | one more charge (5 at most) |
| Treasure chest | shut: shoot it open (3 darts). Inside, 500 to 2500 points, or (1 time in 16) an extra sub |
| The salvage hatch | in the floor or a wall, a different place each wave. It opens (a sound, and its lid changes) when the last pearl is gone; steer into it to leave |

A pearl carried off the screen by an octopus is lost, but it counts as gone: the hatch
still opens when the rest are taken.


The creatures
-------------

They come in from the edges of the screen at a rate each wave sets, never closer than
120 pixels to the sub, up to a limit on how many are about at once (6 in the first
waves, 20 in the last). A few kinds are part of a wave's layout instead (mines,
anglerfish, and morays in their caves). Touching a creature destroys the sub, except
the moon jelly, which stings. A sonar charge destroys every creature on the screen,
mines, morays and anglerfish included (and scores them). Darts destroy them, some with
more than one hit:

| Creature | From wave | What it does | Hits | Points |
|----------|-----------|--------------|------|--------|
| Moon jelly | 1 | drifts across, pulsing upward now and then, carried by currents. A touch **stings**: the sub is stunned for 1.5 seconds (no thrust, no darts), loses 5 seconds of air, and the jelly is gone. **The third sting in a wave destroys the sub** (the count starts again after a sub is lost) | 1 | 50 |
| Lanternfish school | 3 | 6-8 small fish moving as one behind a wandering leader, keeping their places; a dart passing near scatters them for a moment. Each is deadly | 1 each | 25 each |
| Mantis shrimp | 5 | hovers, turns to face the sub, waits 2 seconds, then dashes at where the sub was (6.3 pixels a frame) and stops at a wall | 1 | 150 |
| Moray eel | 7 | lives in a cave in the rock or the hull. When the sub comes within 100 pixels it strikes out (up to 72 pixels) toward it, holds, pulls back and rests 2 seconds. Only its head can be hit, while it's out | 2 | 200 |
| Octopus | 9 | crawls to the nearest pearl, takes it, and carries it (slowly) to the nearer side of the screen: off the edge, the pearl is lost. Hit it and it squirts ink (a dark cloud that hides what's behind it for 4 seconds) and drops the pearl where it is | 2 | 300 |
| Sea mine | 11 | bobs on its chain. Touching it is deadly. A dart sets it off: the blast (48 pixels) destroys the sub and every creature within it, and sets off the mines it reaches (chains) | 1 | 100 + whatever the blast takes |
| Pufferfish | 13 | wanders slowly. The first dart blows it up: big, drifting to a stop, for 6 seconds. A second dart, or the time running out, bursts it: spines fly out in 8 directions (deadly) | 2 | 250 |
| Anglerfish | 16 | waits in a dark corner with its lure out: a light that looks like a pearl. When the sub comes within 56 pixels of the lure, it lunges (5 pixels a frame), then goes back | 3 | 500 |
| Hermit crab | 19 | walks along the floor and every 2.5 seconds throws a shell up at the sub; shells fall and bounce off rock once. Its shell turns darts from above: hit it from the side | 1 | 200 |
| Electric eel | 22 | crosses the screen in a slow wave, a long body of segments behind its head. Any part of it is deadly; only the head can be hit | 3 | 750 |


Currents and vents
------------------

From wave 20 some waves have **currents**, bands of streaming water (the tiles show the
flow) that push the sub and drifting jellies along, and **vents** on the floor that throw
up columns of bubbles, lifting whatever crosses them. Neither is harmful: they're
something to steer through (or use).


Air, subs and scoring
---------------------

**Air:** each wave starts with its own supply, from 60 seconds on the reef to 40 in the
strongroom (the bigger, mazier waves get a little more, and oxygen canisters add 15
seconds). Under 10 seconds an alarm sounds. At 0 the sub must surface: it's lost.

**Subs:** 3 at the start, one more every 25,000 points (9 at most), and (rarely) one
from a treasure chest. A lost sub comes back at the wave's starting place, safe for 2
seconds (it blinks); what it gathered stays gathered. The game is over when the last
sub is lost.

**Sonar:** 3 charges at the start, one more every 5 waves (5 at most), and from sonar
pickups.

**Points:** pearls, creatures (the table above), chests and black pearls; and, leaving
through the hatch, **the wave bonus**: 50 for every second of air left, and 2000 more
if no sub was lost in the wave.

**The end:** leaving wave 30, the strongroom, wins the game.


The high scores
---------------

The ten best scores are kept, each with three initials and the wave it reached. After a
game, a score good enough for the table asks for initials: type up to three letters or
digits (Backspace takes one back) and press Return (or click). H on the title screen
shows the table.

The table, and the best wave you've reached (recorded, no longer a limit on the start wave),
are saved in a file, ABYSSAL.HI, in the prefix (normally the first volume), whenever
they change, and read back when the game starts. If there's no file yet, the game
starts with an empty table. If the volume can't be written, the game still plays and
says the scores couldn't be saved; if the file can't be read, the title says so. (It's
an 84 byte BIN file: "AS", the best wave, a 0, then 10 entries of the score, 4 bytes
low byte first, the 3 initials and the wave.)


Tips
----

* Don't chase pearls at full speed: a sub coasting slowly through a cluster takes them
  all with its 20 pixel reach, and it can stop.
* Plan a route before the creatures build up; the waves are designed so that a tidy
  route leaves you around half the air to spare in the later waves.
* Keep a sonar charge for the moment it saves a sub, not for clearing jellies.
* Shoot mines from a distance: the blast reaches 48 pixels. A chain of them is a good
  way to clear a crowd.
* Puffers: either leave them alone or shoot them twice, quickly, from well away.
* An octopus heading for a pearl near the edge is a pearl lost unless you shoot it.
* A light near an anglerfish's mouth isn't a pearl: real pearls sparkle, and the
  wave's pearl count doesn't include lures.
* Morays only strike at what comes near their caves: pass the cave quickly, or wait for
  the strike to finish and slip by while it rests.
* docs/abyssal-waves.md is a guide to all 30 waves.


How it works
------------

* **The tile layer** shows the wave's scenery: 15 x 8 tiles of 32 x 32 pixels, a set for
  each part of the deep (the reef, the hull, the holds, the trench, the strongroom),
  drawn by abyssalgen.py. Currents and vents are animated by changing their tiles in the
  map every few frames.
* **The video memory over the layer** (see-through where it's the key color) holds the
  status bar, the pearls and pickups (copied in with the blitter's transparent copy),
  and the text.
* **Sprites** are everything that moves: the sub (32 headings), the darts, the
  creatures (8, 16 and 32 pixel sprites), their shots, the long bodies' segments,
  explosions, ink, and the mouse's reticle.
* **The mouse** is interrupt driven (docs/mouse.md): a callback puts its events in a
  ring that the game reads each frame, and the buttons are read as they're held.
* **Positions** are kept in 1/256 pixels, so speeds and pushes can be fractions of a
  pixel a frame. The game runs at 30 frames a second, by the clock.
* **Sound** is the games' sound driver (docs/game-sound.md): the effects are panned to
  where they happen; the music is a tune for the title, one for the upper waves, one
  for the deep, and short ones for leaving a wave, the game over and the end
  (abyssalsnd.py).
* **The waves** are laid out in abyssalgen.py, which checks each one as it builds it:
  that every pearl and pickup can be reached by the sub and the open hatch entered, that
  nothing deadly is too near the start, that no pearl sits on a mine, and that the
  shortest route through all the pearls fits in the wave's air (with a share of the air
  that grows from 42% in wave 1 to 65% in wave 30). `ABYSSAL_REPORT=1 python3
  abyssalgen.py` prints a table of the waves' numbers; `ABYSSAL_TEST=1` builds the
  graphics with a test wave holding every creature as wave 1 (for testing: the programs
  must be assembled against that build's abyssalgfx.i / abyssalgfx.a).
* **The sprites in the sprite editor.** abyssalgen.py also writes them as a sprite table
  file, abyssal/abyssal.spr (8 x 8, 16 x 16 and 32 x 32). The editor takes 64, so the
  turned ones are thinned: every 4th of the sub's 32 headings and the shrimp's 8, every
  2nd of the fish's and the eel's heads, and all the rest: 64 in all. Copy it onto a volume
  (`./filer vol0 -e -s abyssal/abyssal.spr -d ABYSSAL.SPR`) and LOAD TBL it
  (docs/sprite-editor.md).
* **The 65816 version** is the same program routine for routine: the 68000's registers
  live in its direct page, and the multiplier and divider do the 68000's MULS and DIVS.
