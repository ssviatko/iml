Abyssal Salvage: the wave guide
===============================

**Spoilers.** This guide covers all 30 waves of Abyssal Salvage (docs/abyssal.md): what's
in each one, what it brings that's new, and how to get through it. To start at a wave
you've reached before, type its number on the title screen (2 then 5 for wave 25).


Contents
--------

* Measures
* How the waves were checked
* Waves 1-5: the reef
* Waves 6-10: the wreck's hull
* Waves 11-16: the cargo holds
* Waves 17-23: the trench
* Waves 24-30: the strongroom


Measures
--------

The playfield is 480 x 256 pixels, 15 x 8 tiles of 32. Places in this guide are by the
tiles ("the left wall", "row 2").

| What | How much |
|------|----------|
| The sub's top speed | 5.4 pixels a frame (162 a second) |
| Its reach for pearls and pickups | 20 pixels from its middle |
| A dart | 8 pixels a frame, for 1 second; 4 at a time |
| A mine's blast | 48 pixels |
| A moray's strike | up to 72 pixels out, at a sub within 100 |
| An anglerfish's lunge | at a sub within 56 pixels of its lure |
| A mantis shrimp's dash | 6.3 pixels a frame, after 2 seconds' wait |
| Creatures arrive | at least 120 pixels from the sub |


How the waves were checked
--------------------------

abyssalgen.py checks every wave as it builds it, and won't build one that fails:

* every pearl and pickup can be reached by the sub (a 14 x 10 body moving through the
  open tiles) and the open hatch can be entered;
* no mine is within 80 pixels of the start, and no anglerfish or moray within 110;
* no pearl sits on a mine;
* the shortest route from the start through every pearl and canister to the hatch,
  swum at a steady 75 pixels a second with a moment for each pickup, fits in the wave's
  air (with its canisters) with room to spare: it may take 42% of the air in wave 1,
  rising steadily to 65% in wave 30. The tables below give that route's time.

Every wave has also been played through in the game itself by a scripted pilot (kept
safe from the creatures), from wave 1 to the end: every pearl counted, every hatch
opened, every wave led to the next. `ABYSSAL_REPORT=1 python3 abyssalgen.py` prints the
numbers.

The waves get harder in four ways at once: more pearls (13 to 40), less air for the
route (from about a quarter of it to more than half), more creatures arriving and more
at once (6 to 20), and more hazards in place (mines, morays, anglerfish, currents).


Waves 1-5: the reef
-------------------

Learning to steer: open water, a few rocks, the light from above. Jellies, then
lanternfish (3), then the mantis shrimp (5).

### Wave 1: The Shallow Reef

| | |
|---|---|
| Pearls | 13 |
| Air | 60 seconds (+15 from canisters) |
| The shortest route | about 18 s (24% of the air) |
| Pickups | 1 oxygen canister |
| In place | nothing |
| Arriving | moon jellies (the first at 3 s, then every 6 s, 3 at most); 6 creatures at most at once |
| The hatch | in the floor, the middle |

Open water and a few rocks: a place to learn the steering. Sweep along the rows of pearls; the canister low in the middle is there if you need it.

### Wave 2: Coral Garden

| | |
|---|---|
| Pearls | 18 |
| Air | 60 seconds |
| The shortest route | about 21 s (34% of the air) |
| Pickups | 1 sonar charge |
| In place | nothing |
| Arriving | moon jellies (the first at 2 s, then every 5 s, 4 at most); 6 creatures at most at once |
| The hatch | in the floor, the left |

More pearls, more jellies. The hatch is in the floor at the left: finish on that side.

### Wave 3: The Drop-Off

| | |
|---|---|
| Pearls | 16 |
| Air | 58 seconds (+15 from canisters) |
| The shortest route | about 19 s (26% of the air) |
| Pickups | 1 oxygen canister, 1 treasure chest |
| In place | nothing |
| Arriving | moon jellies (the first at 3 s, then every 7 s, 3 at most), lanternfish schools (the first at 8 s, then every 20 s, 8 at most); 12 creatures at most at once |
| The hatch | in the floor, the middle |

Rock walls close in from the corners and the first lanternfish schools arrive. Shoot the chest when it's safe; a school passing over it isn't.

### Wave 4: Sunlit Wreckage

| | |
|---|---|
| Pearls | 20 |
| Air | 56 seconds |
| The shortest route | about 22 s (40% of the air) |
| Pickups | 1 sonar charge |
| In place | nothing |
| Arriving | moon jellies (the first at 2 s, then every 6 s, 3 at most), lanternfish schools (the first at 6 s, then every 18 s, 8 at most); 12 creatures at most at once |
| The hatch | in the right wall |

Wreckage with portholes. Pairs of pearls sit close together: coast through and the 20 pixel reach takes both. The hatch is in the right wall.

### Wave 5: The Long Reef

| | |
|---|---|
| Pearls | 20 |
| Air | 55 seconds (+15 from canisters) |
| The shortest route | about 22 s (32% of the air) |
| Pickups | 1 oxygen canister, 1 treasure chest, 1 black pearl |
| In place | nothing |
| Arriving | moon jellies (the first at 2 s, then every 6 s, 3 at most), lanternfish schools (the first at 10 s, then every 22 s, 8 at most), mantis shrimp (the first at 5 s, then every 10 s, 2 at most); 14 creatures at most at once |
| The hatch | in the floor, the right |

The first mantis shrimp: when one turns to face you, move off the line it's looking along. The black pearl low on the right drifts away from you: come at it from the right so it drifts into the wall.


Waves 6-10: the wreck's hull
----------------------------

Walls of plating with gaps; morays in the walls (7); octopus thieves (9). Wave 10 is one long corridor.

### Wave 6: The Hull Breach

| | |
|---|---|
| Pearls | 20 |
| Air | 55 seconds (+15 from canisters) |
| The shortest route | about 25 s (36% of the air) |
| Pickups | 1 oxygen canister, 1 treasure chest |
| In place | nothing |
| Arriving | moon jellies (the first at 3 s, then every 6 s, 3 at most), lanternfish schools (the first at 8 s, then every 18 s, 8 at most), mantis shrimp (the first at 10 s, then every 14 s, 1 at most); 12 creatures at most at once |
| The hatch | in the floor, the middle |

Into the hull through the gaps in its top. The pockets at the bottom hold a pearl each; the middle one is right over the hatch, so take it last.

### Wave 7: Porthole Row

| | |
|---|---|
| Pearls | 21 |
| Air | 54 seconds (+15 from canisters) |
| The shortest route | about 24 s (34% of the air) |
| Pickups | 1 oxygen canister |
| In place | 2 morays |
| Arriving | moon jellies (the first at 3 s, then every 7 s, 3 at most), lanternfish schools (the first at 8 s, then every 18 s, 8 at most), mantis shrimp (the first at 6 s, then every 12 s, 1 at most); 12 creatures at most at once |
| The hatch | in the floor, the middle |

The first morays: one in the plating in the upper wall's middle, one low on the left. The pearl just above the upper cave is in its reach: take it at speed, or after a strike while the moray rests.

### Wave 8: The Bilge

| | |
|---|---|
| Pearls | 22 |
| Air | 54 seconds (+15 from canisters) |
| The shortest route | about 26 s (38% of the air) |
| Pickups | 1 oxygen canister |
| In place | 2 morays |
| Arriving | moon jellies (the first at 4 s, then every 8 s, 2 at most), lanternfish schools (the first at 10 s, then every 20 s, 6 at most), mantis shrimp (the first at 6 s, then every 10 s, 2 at most); 14 creatures at most at once |
| The hatch | in the floor, the left |

A cramped bilge of one-tile corridors with two morays in the walls. Clear the top corridor first, then work down the left column toward the hatch at the bottom left.

### Wave 9: The Captain's Cabin

| | |
|---|---|
| Pearls | 22 |
| Air | 53 seconds |
| The shortest route | about 22 s (41% of the air) |
| Pickups | 1 sonar charge, 1 treasure chest |
| In place | 1 moray |
| Arriving | moon jellies (the first at 3 s, then every 7 s, 2 at most), lanternfish schools (the first at 8 s, then every 20 s, 6 at most), octopuses (the first at 10 s, then every 20 s, 1 at most), mantis shrimp (the first at 12 s, then every 14 s, 1 at most); 14 creatures at most at once |
| The hatch | in the floor, the middle |

The first octopus. It goes for the nearest pearl: watch the edges and shoot it as it heads off (it drops the pearl, and its ink hides the water for a few seconds). The moray in the middle cabin wall guards a gap.

### Wave 10: The Long Corridor

| | |
|---|---|
| Pearls | 24 |
| Air | 52 seconds (+30 from canisters) |
| The shortest route | about 27 s (33% of the air) |
| Pickups | 2 oxygen canisters |
| In place | 3 morays |
| Arriving | moon jellies (the first at 4 s, then every 8 s, 2 at most), mantis shrimp (the first at 5 s, then every 10 s, 2 at most), octopuses (the first at 12 s, then every 24 s, 1 at most); 12 creatures at most at once |
| The hatch | in the floor, the left |

One long corridor snaking down through the hull, with a moray in each of three walls, two of them guarding shortcuts. Two canisters along the way. The hatch is at the very end, bottom left.


Waves 11-16: the cargo holds
----------------------------

Darker water. Mines in rows and chains (11), pufferfish (13), anglerfish in the dark corners (16).

### Wave 11: The Minefield

| | |
|---|---|
| Pearls | 24 |
| Air | 52 seconds (+15 from canisters) |
| The shortest route | about 25 s (37% of the air) |
| Pickups | 1 oxygen canister |
| In place | 13 mines |
| Arriving | moon jellies (the first at 3 s, then every 7 s, 3 at most), lanternfish schools (the first at 10 s, then every 20 s, 6 at most), octopuses (the first at 12 s, then every 22 s, 1 at most); 14 creatures at most at once |
| The hatch | in the floor, the middle |

The first mines, in two rows across the hold. Don't touch them; a dart sets one off, and the blast reaches 48 pixels, so shoot from well away. The rows are spaced so a blast doesn't chain along them.

### Wave 12: Cargo Stacks

| | |
|---|---|
| Pearls | 25 |
| Air | 51 seconds |
| The shortest route | about 24 s (48% of the air) |
| In place | 5 mines |
| Arriving | moon jellies (the first at 3 s, then every 7 s, 2 at most), lanternfish schools (the first at 8 s, then every 18 s, 6 at most), mantis shrimp (the first at 6 s, then every 12 s, 2 at most), octopuses (the first at 14 s, then every 22 s, 1 at most); 15 creatures at most at once |
| The hatch | in the floor, the left |

Stacks of cargo with mines between them. The mine at the far right edge guards two pearls; fire across the open hold to clear it.

### Wave 13: The Puffer Hold

| | |
|---|---|
| Pearls | 26 |
| Air | 50 seconds (+15 from canisters) |
| The shortest route | about 27 s (42% of the air) |
| Pickups | 1 oxygen canister |
| In place | 3 mines |
| Arriving | moon jellies (the first at 3 s, then every 7 s, 2 at most), lanternfish schools (the first at 9 s, then every 20 s, 6 at most), pufferfish (the first at 5 s, then every 12 s, 2 at most), mantis shrimp (the first at 10 s, then every 14 s, 1 at most); 15 creatures at most at once |
| The hatch | in the floor, the right |

The first pufferfish. Leave them alone or burst them from a distance with two quick darts; a blown-up puffer that's left alone bursts by itself after 6 seconds.

### Wave 14: The Chain Locker

| | |
|---|---|
| Pearls | 26 |
| Air | 50 seconds |
| The shortest route | about 25 s (49% of the air) |
| In place | 10 mines |
| Arriving | pufferfish (the first at 6 s, then every 12 s, 2 at most), mantis shrimp (the first at 5 s, then every 10 s, 2 at most), octopuses (the first at 10 s, then every 20 s, 1 at most), moon jellies (the first at 4 s, then every 8 s, 2 at most); 16 creatures at most at once |
| The hatch | in the floor, the left |

Two diagonal chains of mines: set off the end of a chain and the whole line goes, taking any creatures near it. Do that early, from a distance, and the hold is open.

### Wave 15: The Flooded Hold

| | |
|---|---|
| Pearls | 27 |
| Air | 49 seconds (+15 from canisters) |
| The shortest route | about 27 s (43% of the air) |
| Pickups | 1 oxygen canister |
| In place | 4 morays |
| Arriving | pufferfish (the first at 5 s, then every 12 s, 2 at most), lanternfish schools (the first at 8 s, then every 18 s, 6 at most), mantis shrimp (the first at 6 s, then every 10 s, 2 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most); 16 creatures at most at once |
| The hatch | in the floor, the middle |

Four morays, two in the upper wall and one in each side wall. Start in the middle; the canister near the start helps with a long route.

### Wave 16: The Dark Corners

| | |
|---|---|
| Pearls | 28 |
| Air | 48 seconds |
| The shortest route | about 26 s (53% of the air) |
| In place | 2 mines, 2 anglerfish |
| Arriving | pufferfish (the first at 6 s, then every 12 s, 2 at most), octopuses (the first at 10 s, then every 20 s, 1 at most), lanternfish schools (the first at 8 s, then every 18 s, 6 at most), moon jellies (the first at 3 s, then every 8 s, 2 at most); 16 creatures at most at once |
| The hatch | in the floor, the middle |

The first anglerfish, low on the left and high on the right. Their lures look like pearls, but don't sparkle. Two mines as well.


Waves 17-23: the trench
-----------------------

Rock and narrow ways. Hermit crabs on the floor (19), currents and vents (20), electric eels (22).

### Wave 17: The Trench Mouth

| | |
|---|---|
| Pearls | 28 |
| Air | 48 seconds |
| The shortest route | about 24 s (50% of the air) |
| In place | 2 anglerfish |
| Arriving | mantis shrimp (the first at 5 s, then every 10 s, 2 at most), lanternfish schools (the first at 8 s, then every 18 s, 6 at most), moon jellies (the first at 3 s, then every 7 s, 3 at most), pufferfish (the first at 10 s, then every 16 s, 1 at most); 16 creatures at most at once |
| The hatch | in the floor, the middle |

Into the trench: rock all round and narrow ways. An anglerfish waits low on each side; come at their pearls from above.

### Wave 18: The Narrows

| | |
|---|---|
| Pearls | 28 |
| Air | 50 seconds (+15 from canisters) |
| The shortest route | about 36 s (55% of the air) |
| Pickups | 1 oxygen canister |
| In place | 3 morays |
| Arriving | pufferfish (the first at 5 s, then every 12 s, 2 at most), octopuses (the first at 8 s, then every 18 s, 1 at most), mantis shrimp (the first at 6 s, then every 10 s, 2 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most); 16 creatures at most at once |
| The hatch | in the floor, the right |

Four bands of water joined by narrow gaps (and three moray caves): plan the order so you cross each band once. The longest swim in the game, with a canister in the second band.

### Wave 19: The Crab Flats

| | |
|---|---|
| Pearls | 30 |
| Air | 48 seconds |
| The shortest route | about 27 s (56% of the air) |
| In place | 3 mines |
| Arriving | hermit crabs (the first at 3 s, then every 9 s, 2 at most), mantis shrimp (the first at 6 s, then every 12 s, 1 at most), lanternfish schools (the first at 8 s, then every 18 s, 6 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most), pufferfish (the first at 10 s, then every 18 s, 1 at most); 17 creatures at most at once |
| The hatch | in the floor, the middle |

The first hermit crabs on the floor: their shells arc up at you. Keep above them, or shoot them from the side (darts from above bounce off). Three mines.

### Wave 20: The Current

| | |
|---|---|
| Pearls | 30 |
| Air | 46 seconds |
| The shortest route | about 26 s (56% of the air) |
| In place | currents, vents |
| Arriving | moon jellies (the first at 2 s, then every 6 s, 4 at most), hermit crabs (the first at 5 s, then every 10 s, 2 at most), lanternfish schools (the first at 8 s, then every 18 s, 6 at most), mantis shrimp (the first at 8 s, then every 12 s, 1 at most); 17 creatures at most at once |
| The hatch | in the floor, the middle |

The first currents: the upper band pushes right, the lower left, and two vents lift from the floor. Ride a current along its row of pearls instead of fighting it.

### Wave 21: The Vent Field

| | |
|---|---|
| Pearls | 31 |
| Air | 45 seconds (+15 from canisters) |
| The shortest route | about 27 s (45% of the air) |
| Pickups | 1 oxygen canister |
| In place | 3 mines, vents |
| Arriving | pufferfish (the first at 5 s, then every 12 s, 2 at most), hermit crabs (the first at 4 s, then every 10 s, 2 at most), octopuses (the first at 10 s, then every 20 s, 1 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most), mantis shrimp (the first at 8 s, then every 12 s, 1 at most); 17 creatures at most at once |
| The hatch | in the floor, the left |

A field of vents along the floor and three mines. The vents push you up: come down onto the floor's pearls between them. A canister in the middle.

### Wave 22: The Eel Run

| | |
|---|---|
| Pearls | 32 |
| Air | 44 seconds (+15 from canisters) |
| The shortest route | about 28 s (47% of the air) |
| Pickups | 1 oxygen canister |
| In place | currents |
| Arriving | electric eels (the first at 6 s, then every 16 s, 1 at most), mantis shrimp (the first at 5 s, then every 10 s, 2 at most), moon jellies (the first at 3 s, then every 7 s, 3 at most), lanternfish schools (the first at 8 s, then every 18 s, 6 at most); 18 creatures at most at once |
| The hatch | in the floor, the right |

The first electric eel crosses the screen in a slow wave: any part of it is deadly, only its head can be shot. Two long currents in opposite directions; the hatch is in the bottom right corner.

### Wave 23: The Trench Floor

| | |
|---|---|
| Pearls | 32 |
| Air | 44 seconds |
| The shortest route | about 26 s (59% of the air) |
| In place | 3 morays, 2 anglerfish, currents, vents |
| Arriving | hermit crabs (the first at 3 s, then every 9 s, 2 at most), electric eels (the first at 8 s, then every 18 s, 1 at most), octopuses (the first at 10 s, then every 20 s, 1 at most), mantis shrimp (the first at 6 s, then every 10 s, 2 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most); 18 creatures at most at once |
| The hatch | in the floor, the middle |

The trench floor: a moray in the upper rock and one in each side wall, two anglerfish, crabs, a current and vents. The start is high on the left; clear the top first.


Waves 24-30: the strongroom
---------------------------

Everything together, with the least air for the most pearls. Wave 30 is the strongroom itself: 40 pearls and the black pearl worth 10,000.

### Wave 24: The Vault Door

| | |
|---|---|
| Pearls | 33 |
| Air | 43 seconds (+15 from canisters) |
| The shortest route | about 30 s (52% of the air) |
| Pickups | 1 oxygen canister |
| In place | 2 mines, 1 moray, 1 anglerfish |
| Arriving | mantis shrimp (the first at 5 s, then every 10 s, 2 at most), pufferfish (the first at 6 s, then every 12 s, 2 at most), octopuses (the first at 10 s, then every 18 s, 1 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most), lanternfish schools (the first at 8 s, then every 18 s, 6 at most); 18 creatures at most at once |
| The hatch | in the floor, the middle |

The strongroom's door: a maze of plating with a moray, two mines and an anglerfish in the lower left. A canister at the left of the middle.

### Wave 25: The Strongboxes

| | |
|---|---|
| Pearls | 34 |
| Air | 43 seconds (+15 from canisters) |
| The shortest route | about 35 s (60% of the air) |
| Pickups | 1 oxygen canister, 4 treasure chestes |
| In place | 3 mines |
| Arriving | pufferfish (the first at 6 s, then every 12 s, 2 at most), hermit crabs (the first at 5 s, then every 10 s, 2 at most), mantis shrimp (the first at 6 s, then every 10 s, 2 at most), electric eels (the first at 10 s, then every 20 s, 1 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most); 18 creatures at most at once |
| The hatch | in the floor, the middle |

Strongboxes: four compartments, each with a treasure chest, and mines at the doors and above the hatch. The mazes make it a long route: the canister in the middle helps.

### Wave 26: The Guard Room

| | |
|---|---|
| Pearls | 35 |
| Air | 42 seconds (+15 from canisters) |
| The shortest route | about 28 s (50% of the air) |
| Pickups | 1 oxygen canister |
| In place | 6 morays, 1 anglerfish |
| Arriving | lanternfish schools (the first at 6 s, then every 16 s, 6 at most), mantis shrimp (the first at 5 s, then every 10 s, 2 at most), octopuses (the first at 10 s, then every 20 s, 1 at most), pufferfish (the first at 8 s, then every 14 s, 1 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most); 18 creatures at most at once |
| The hatch | in the floor, the left |

The guard room: six morays, two in the ceiling and four in the side walls, and an anglerfish low in the middle. The middle of the room is out of their reach; dart out for the pearls by the walls.

### Wave 27: The Counting House

| | |
|---|---|
| Pearls | 36 |
| Air | 42 seconds (+15 from canisters) |
| The shortest route | about 30 s (53% of the air) |
| Pickups | 1 oxygen canister |
| In place | currents, vents |
| Arriving | electric eels (the first at 6 s, then every 15 s, 1 at most), octopuses (the first at 8 s, then every 16 s, 2 at most), moon jellies (the first at 2 s, then every 6 s, 4 at most), mantis shrimp (the first at 6 s, then every 10 s, 2 at most), hermit crabs (the first at 6 s, then every 12 s, 1 at most); 19 creatures at most at once |
| The hatch | in the floor, the middle |

Two currents again, now with octopuses (two at a time), an eel and crabs. Watch the edges for thieves.

### Wave 28: The Bullion Racks

| | |
|---|---|
| Pearls | 37 |
| Air | 41 seconds (+15 from canisters) |
| The shortest route | about 30 s (54% of the air) |
| Pickups | 1 oxygen canister |
| In place | 10 mines |
| Arriving | pufferfish (the first at 5 s, then every 10 s, 2 at most), hermit crabs (the first at 4 s, then every 9 s, 2 at most), mantis shrimp (the first at 5 s, then every 9 s, 2 at most), octopuses (the first at 10 s, then every 18 s, 1 at most), electric eels (the first at 12 s, then every 22 s, 1 at most), moon jellies (the first at 3 s, then every 7 s, 2 at most); 19 creatures at most at once |
| The hatch | in the floor, the middle |

Bullion racks: two lines of four mines across the middle, and two more low down. One dart on each line clears it, along with whatever's near.

### Wave 29: The Last Lock

| | |
|---|---|
| Pearls | 38 |
| Air | 41 seconds (+15 from canisters) |
| The shortest route | about 31 s (56% of the air) |
| Pickups | 1 oxygen canister |
| In place | 2 mines, 3 morays, 2 anglerfish, currents, vents |
| Arriving | electric eels (the first at 8 s, then every 20 s, 1 at most), octopuses (the first at 8 s, then every 16 s, 2 at most), pufferfish (the first at 5 s, then every 10 s, 2 at most), hermit crabs (the first at 4 s, then every 9 s, 2 at most), mantis shrimp (the first at 5 s, then every 9 s, 2 at most), moon jellies (the first at 3 s, then every 6 s, 3 at most); 20 creatures at most at once |
| The hatch | in the floor, the middle |

The last lock: three morays, two anglerfish in the bottom corners, two mines, a current through the middle and everything arriving at once. The start is just above the hatch.

### Wave 30: The Strongroom

| | |
|---|---|
| Pearls | 40 |
| Air | 40 seconds (+15 from canisters) |
| The shortest route | about 32 s (58% of the air) |
| Pickups | 1 oxygen canister, 1 black pearl |
| In place | 1 mine, 2 morays, 1 anglerfish, vents |
| Arriving | octopuses (the first at 6 s, then every 14 s, 2 at most), electric eels (the first at 8 s, then every 18 s, 1 at most), pufferfish (the first at 5 s, then every 10 s, 2 at most), hermit crabs (the first at 4 s, then every 9 s, 2 at most), mantis shrimp (the first at 5 s, then every 9 s, 2 at most), lanternfish schools (the first at 10 s, then every 20 s, 6 at most); 20 creatures at most at once |
| The hatch | in the floor, the middle |

The strongroom: 40 pearls, a moray in each side wall, an anglerfish in the top right, a mine in the middle, and the black pearl worth 10,000 (at the left, by a moray). Sonar and patience are the tools: there's air for a careful route.
