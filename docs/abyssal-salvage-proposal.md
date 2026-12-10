Abyssal Salvage: a proposal
==========================

An original action game for IML, for the 68000 and the 65816. A salvage submarine works
its way down through 30 waves of a sunken wreck and the sea floor around it, gathering
pearls while the creatures of the deep get in the way. It's in the same genre as the
mouse-steered collecting games of the late 1980s, but its creatures, waves, art, sound
and name are its own.

**Status:** built, both versions. This was the plan; docs/abyssal.md describes the game
as it is (and docs/abyssal-waves.md its waves). Where they differ, they're right: the
details (speeds, sizes, the steering, the tiles) changed in play-testing. In particular,
the steering below (by the mouse's movement, or by a ring) is gone: the sub swims to the
reticle, accelerating harder the farther away the reticle is.



The idea
--------

Each wave is one screen of the deep:

* the sea floor and rocks;
* the broken hull of the wreck;
* pearls scattered through it all.

Gather every pearl and the salvage hatch opens: steer into it to rise to the next wave.

The air runs down the whole time. Creatures arrive in growing numbers, each with its own
way of making the job harder.

The game is won by coming out of wave 30, the wreck's sealed strongroom.


Controls
--------

The sub is steered with the mouse, like a joystick. The game's own cursor is a small
reticle, and the X pointer is hidden.

**Two ways to steer.** The game has both, and C on the title screen switches between
them (it shows which is on).

* **By the mouse's movement (the default).** Each frame (1/30 s) the game compares the
  pointer with where it was the frame before. A movement of more than 2 pixels either
  way pushes the sub that way: its speed gets + 16/256 pixels a frame for each pixel the
  pointer moved. A still mouse lets the sub coast and slow down (the drag below). No
  ring or line is shown. The pointer isn't captured, so moving it past the window's
  edge stops pushing until it comes back.
* **By the pointer's place (the first scheme, kept).** As described below: the
  pointer's direction and distance from the ring are the thrust, and a flick adds a
  kick.

Both share the drag (1/32 of the speed a frame) and the top speed (4.5 pixels a frame).
The numbers are MOVEGAIN, MOVEDEAD, THRUST, FLICK, DRAG and TOPSPEED at the top of the
programs.

**The steering circle** (steering by the pointer's place). A small dark ring sits in the middle of the playfield: the
"void", radius 12 pixels.

**The reticle.** The X pointer is hidden over the window while the game runs (as in
every mouse program here), so the game shows its own: a small crosshair, the mouse
API's custom cursor (one sprite). Where it sits relative to the ring is the throttle:
* its direction from the ring is where the sub goes;
* its distance is how hard the sub accelerates.

A faint line from the ring to the reticle, brighter with more thrust, makes the throttle
easy to read. L turns the line off and on.

* Inside the ring, the sub coasts and slows down.
* Outside it, the sub accelerates toward the pointer. The thrust is in the pointer's
  direction from the centre, and grows with its distance from the ring's edge.

**The physics** (per frame, at 30 frames a second; positions and speeds in 1/256
pixels):

| What | Value |
|------|-------|
| d | the pointer's distance from the centre, in pixels |
| thrust | (d − 12) × 11/64 ÷ 256 px/frame², along the pointer's direction (none for d ≤ 12; the most at d = 172: about 0.11 px/frame²) |
| drag | the speed × 31/32 each frame (the sub coasts, slowing over a few seconds) |
| top speed | full thrust holds about 3.4 px/frame (about 100 px/s); 4.5 px/frame at most |
| heading | the sub's picture faces the way it's moving, in 16 directions |

So a small, steady push from the centre gives fine control near pearls, and a push to
the edge of the screen gives a fast dash.

**The flick.** As well as where the pointer is, how fast it moves counts. Each frame the
game compares the pointer with where it was a frame (1/30 s) before:

| What | Value |
|------|-------|
| f | the pointer's movement since the last frame (pixels, a vector) |
| the dead zone | f of 2 pixels or less does nothing (it's the hand's jitter) |
| the kick | otherwise the sub's speed gets + 11/256 × f at once (then the top speed still holds) |

* A quick flick outward gives a burst of speed in that direction, on top of the steady
  thrust.
* Flicking the pointer back to the circle kicks the other way, so a quick return to
  the middle brakes as well as stopping the thrust.
* A slow, steady pointer gives no kick at all.

This works with an ordinary pointer: nothing captures the mouse, and fconsole's window
lives on the desktop like any other. The pointer only ever needs to stay near the
middle of the screen, so it never runs into the window's edge.

**The buttons:**

| Button | Does |
|--------|------|
| left | fires a harpoon dart the way the sub faces (up to 4 at a time; 0.2 s between) |
| right | sets off a sonar charge: every creature on the screen is destroyed (3 a game, +1 every 5 waves) |
| Space | pause |
| T | the sound: all on, effects only, silent |
| L | the throttle line off and on |
| Escape | give up (back to the title) |

**Rocks and the wreck's walls** are solid. The sub bounces off them, losing half its
speed. Only creatures, their weapons and mines destroy it.


The screen
----------

* **Mode 6** (480 × 272, 4096 colours).
* **The status bar** at the top, 16 pixels:

      SCORE 0012500   WAVE 07   SUBS 3   SONAR 2   STINGS **   AIR [=========-----]

  The air gauge turns red under 10 seconds, and an alarm sounds.
* **The playfield** below it: 480 × 256.
    * **The background** is the tile layer (16 × 16 tiles): the water's depth gradient,
      the sea floor, rocks, the wreck's plates and portholes, with light shafts at the
      top in the early waves. Seaweed and bubbles in the background tiles are animated,
      as Foundry Fall's lava is.
    * **Everything that moves is a sprite:** the sub, the darts, creatures, their shots,
      pearls (they shimmer), pickups and explosions. That's up to 60 at once; the
      hardware takes 64, and the mouse reticle is one of them.
    * **The steering ring** is drawn over the tile layer, in the middle.


Pearls, pickups and the hatch
-----------------------------

| Thing | What it is |
|-------|------------|
| Pearl | gather them all to open the hatch. 100 points, + 10 × the wave |
| Black pearl | rare. Drifts slowly away from the sub. 5000 points, losing 100 a second until it's caught or leaves the screen |
| Oxygen canister | + 15 seconds of air |
| Sonar charge | + 1 charge (at most 5) |
| Treasure chest | shut: shoot it open (3 hits). A random bonus: 500-2500 points, or an extra sub (rarely) |
| The salvage hatch | in a wall or the floor, different each wave. It opens (a sound, a light) when the last pearl is taken; steer into it to leave |

**The air** starts each wave at 60 seconds (wave 1), falling to 40 (wave 30). At 0 the
sub's crew must surface: it's lost.

**The wave bonus** is paid when the sub leaves through the hatch:

* the air left, × 50;
* 2000 for a wave with no sub lost.

**Stings:** the third jelly sting in a wave destroys the sub (see the moon jelly).

**Subs:** 3 at the start, and one more every 25,000 points (at most 9). A lost sub comes
back at the wave's start point, safe for 2 seconds (it blinks).


The creatures
-------------

All are new to this game. A dart kills most in one hit; the points are when they're
destroyed.

| Creature | Arrives | Behaviour | Points |
|----------|---------|-----------|--------|
| Moon jelly | wave 1 | Drifts with the current, pulsing (it rises a little with each pulse). A touch **stings: the sub is stunned** for 1.5 s (no thrust, it can't fire) and loses 5 s of air, and the jelly is gone. One sting doesn't kill, but **the third sting in a wave destroys the sub**; the status bar shows the stings taken. The count starts again each wave, and after a sub is lost. | 50 |
| Lanternfish school | wave 3 | 6-8 small fish moving as one: they follow a leader that wanders, and keep their spacing (a simple flocking rule). They scatter for a second when a dart passes near. Each one touched is deadly; each is 25. | 25 each |
| Mantis shrimp | wave 5 | Hovers, turns to face the sub, waits 2 s, then dashes straight at where the sub was (6.3 px/frame), and repeats. It stops at walls. | 150 |
| Moray eel | wave 7 | Lives in a hole in a wall (placed in the wave's layout). When the sub passes within 80 px of the hole's line, it strikes out (a long body of segments) and pulls back after 1 s. Darts only hurt its head. | 200 |
| Octopus | wave 9 | Crawls toward the nearest pearl, grabs it, and carries it to a hole off the edge of the screen: the pearl is gone unless the octopus is shot first (the pearl drops). When hit, it squirts **ink**: a dark cloud over part of the screen (drawn into the overlay) that fades over 4 s. Two hits. | 300 |
| Sea mine | wave 11 | Old mines on chains from the floor, bobbing. Touching one kills. A dart sets it off: the blast (radius 48) destroys any creature, and the sub, near it, and sets off other mines in reach (chain reactions). Placed by the wave's layout. | 100 (+ what the blast takes) |
| Pufferfish | wave 13 | Wanders slowly. The first dart **inflates** it: three times the size, still drifting, a big obstacle for 6 s. A second dart then (or the time running out) makes it **burst** into 8 spines flying outward. | 250 |
| Anglerfish | wave 16 | Waits in a dark corner. Its lure is a light that looks just like a pearl (only a careful look shows the faint stalk). Within 60 px of the lure, it lunges: a short, very fast bite. The waves' pearl counts don't include lures. Three hits. | 500 |
| Hermit crab | wave 19 | Walks along the sea floor, and every 2-3 s throws a shell upward in an arc toward the sub. Shells bounce off rocks once. Its own shell stops darts from above: hit it from the side. | 200 |
| Electric eel | wave 22 | Crosses the screen in a slow wave, its long body (12 segments) crackling with sparks. Any segment is deadly. Darts pass through the body; only the head can be hit (3 hits). | 750 |

**Currents and vents** (from wave 20) aren't creatures:

* **currents** are bands of moving water (shown by streaming specks) that push the sub
  and drifting things;
* **bubble vents** on the floor throw up columns of bubbles that lift whatever crosses
  them.

**Arrivals.** Creatures come in from the edges, and from holes, at a rate each wave
sets. There is a cap on how many are about at once (6 at wave 1, rising to 20 by wave
30).


The 30 waves
------------

Hand-designed in the generator: each is its tile map, its pearls, pickups, holes, mines,
hatch, which creatures come and how often, and its air. They go deeper as they go, with
the colours darkening from blue-green to black-blue. They come in five parts:

| Waves | Where | What's new |
|-------|-------|------------|
| 1-5 | The reef | Learning to steer: open water, few rocks, jellies, then lanternfish (3), mantis shrimp (5). |
| 6-10 | The wreck's hull | Walls with gaps; morays in the walls (7); octopus thieves (9). Wave 10: a long corridor through the hull. |
| 11-16 | The cargo holds | Mines in rows and fields, chain reactions (11); pufferfish (13); anglerfish in the dark corners (16). Darker water. |
| 17-23 | The trench | Narrow passages, hermit crabs on the floor (19), currents and vents (20), electric eels (22). |
| 24-30 | The strongroom | Everything together, with tight air. Wave 30: the strongroom, the most pearls (40), a black pearl worth 10,000, and the way out. |

A guide (docs/abyssal-waves.md, as for Foundry Fall) will describe each wave, with
tips. Like Foundry Fall, the title screen will let you start at any wave you've already
reached. The best wave reached and the high score table are saved to disk (see below).


Sound
-----

It uses the games' sound system (docs/game-sound.md): effects panned to where they
happen, and music. T switches between all on, effects only and silent.

**Effects** (made by the generator, like the other games'):

* the motor's thrum, whose pitch follows the speed (a looped sound whose rate is
  changed as the sub speeds up);
* a dart's whoosh and its hits;
* a pearl's chime (rising with each pearl in a row);
* the hatch opening;
* stings, the crack of the mantis shrimp's dash, the moray's snap;
* the octopus's grab and its ink;
* mine blasts and chain reactions;
* the pufferfish inflating and bursting;
* the electric eel's crackle;
* the sonar ping (and its sweep);
* the low-air alarm;
* losing a sub, and an extra sub.

**Music:**

* a title theme;
* three wave tunes, one for each part of the deep, in turn, slow and atmospheric (low
  pads, a pulse);
* a short tune for leaving a wave;
* the game over tune;
* the ending.


High scores
-----------

* **The table:** the top 10 scores, each with 3 initials and the wave reached, entered
  with the keyboard after a game.
* **The file:** saved to ABYSSAL.HI in the prefix (the first volume) with the MLI, and
  loaded at the start. It's a BIN file of a few dozen bytes. If there's no file, or the
  volume can't be written, the game still plays; it says so.


How it's built
--------------

The same way as Iron Warren and Foundry Fall.

**The files:**

* abyssal/abyssal68.s (the 68000) and abyssal/abyssal816.a (the 65816), routine for
  routine the same;
* abyssal/abyssalgen.py: the art (tiles and sprites), the 30 waves, and the sprite table
  file (abyssal.spr, for the sprite editor);
* abyssal/abyssalsnd.py: the sounds and music (sndlib.py);
* docs/abyssal.md (how to play) and docs/abyssal-waves.md (the guide).

**The memory** (loaded at $20000, like the others):

| Address | What |
|---------|------|
| $020000-$02FFFF | the program and its variables (the 65816: bank 2) |
| $030000- | the graphics and the waves |
| $060000- | the sprite table, the tile map |
| $070000- | the sounds |

**The hardware it uses:**

| Part | Does |
|------|------|
| sprites | everything that moves; pictures by pointer, so animating is one address |
| the tile layer | each wave's scenery |
| the blitter | the status bar, the steering ring, the ink clouds |
| DMA | clearing and copying tables |
| the multiplier and divider | (on the 65816) the steering's arithmetic and flocking |
| IO_TICKS | the timing (30 frames a second) |
| the mouse | interrupt driven, its events in a ring, as the other games do it |
| the sound | the shared driver |
| the MLI | the high score file |

**The steering's arithmetic** needs the pointer's direction and distance from the
centre. A 64 entry angle table and an integer distance estimate (the larger offset +
3/8 of the smaller) keep it cheap on both CPUs.

**Collisions** are box and circle tests between sprites. Walls are tested against the
tile map.

**The order of work:**

1. The generator's art and a few waves.
2. The 68000 version's sub, steering, pearls, hatch and waves.
3. The creatures, one at a time.
4. Sound and music.
5. The high scores.
6. The 65816 version.
7. All 30 waves, and play-testing each one.
8. The documentation.

It's about the size of Foundry Fall.


Decided
-------

* **The name:** Abyssal Salvage.
* **Steering:** the pointer's distance from the ring, plus the flick.
* **The reticle** shows the throttle, with the line (L).
* **The jelly** stuns; the third sting in a wave destroys the sub.
* **The steering numbers** are a starting point, to tune in play.
