Foundry Fall: the level guide
=============================

**Spoilers.** This guide covers all 30 levels of Foundry Fall (docs/foundry.md): what's
in each one, what it's teaching, how to win it and what to watch for. Each level has a
**Solution** that has been played through to the end, and its **Rescued** line says how
many it got out: you can match it, and with care you can beat it.

To jump straight to a level, type its number on the title screen (2 then 5 for level
25), or use the left and right arrows.


Contents
--------

* Coordinates and measures
* Levels 1-10: the basics
* Levels 11-20: combinations
* Levels 21-30: the hard shifts
* General techniques


Coordinates and measures
------------------------

Positions in this guide are in pixels from the level's left edge (x) and from the top
of the playfield (y). The playfield is 224 pixels high; most floors are at y = 200.
These are the measures that decide nearly every level:

| What | How much |
|------|----------|
| A step a Clinker walks up | up to 6 pixels |
| A drop it walks down without falling | up to 3 |
| The longest fall it survives | 64 |
| A floater's canopy opens after | 16 pixels of falling |
| A bridge of 12 bricks | 48 across, 24 up |
| A basher's tunnel | 10 high |
| A bomb's hole | a circle 20 across, centered 5 above its feet |
| A bomb's countdown | 5 seconds: about 150 pixels of walking |
| Walking speed | 30 pixels a second (fast forward: 90) |
| The screen | 480 wide; wider levels scroll |

**A bridge must start right at the edge.** It spans 48 pixels from where the builder
stands. Started even a little short of the edge, it ends over the pit.


Levels 1-10: the basics
-----------------------

### 1. First Shift

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 10 | 50% | 50 | 5 min | 2 dig, 2 build, 2 block |

* **Layout:** a flat floor. A low brick step (6 high) sits halfway along; the exit is at
  the right.
* **Solution:** nothing at all. The Clinkers walk right, up the step and into the door.
* **Rescued:** 10 of 10.
* **Tips:** use the spare jobs to try them out: give a digger a go somewhere harmless,
  and see how a blocker turns the crowd.

### 2. Dig Deep

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 10 | 70% | 50 | 5 min | 5 dig |

* **Layout:** a slag shelf at y = 120 with steel posts at both ends of the room below;
  the exit is on the lower floor.
* **Solution:** dig through the shelf in the middle (x 150-300). Everyone who follows
  drops through the hole: a 48 pixel fall, safe.
* **Rescued:** 10 of 10.
* **Tips:** one digger is enough. Dig early, before the crowd spreads out and walks
  back past the hole.

### 3. Lava Run

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 60% | 40 | 5 min | 4 build, 2 block |

* **Layout:** a lava pit 48 wide (x 208-255) between two slag floors.
* **Solution:**
  1. Give the first Clinker a build right at the pit's edge (x 200-206).
  2. Block a Clinker behind it (x 120-170), to hold the rest back while the bridge goes
     up.
  3. When the bridge is done, give the blocker a build too: its short staircase lets
     the crowd walk on.
* **Rescued:** 11 of 12.
* **Tips:** this is the level that teaches freeing a blocker by giving it another job.

### 4. The Wall

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 70% | 50 | 5 min | 3 bash, 3 climb |

* **Layout:** a brick wall 90 high across the floor, capped with steel.
* **Solution:** bash it. Give the first Clinker a bash as it reaches the wall (x
  215-226), and everyone follows through the tunnel.
* **Rescued:** 12 of 12.
* **Tips:** climbers would get to the top and then fall 90 pixels to their deaths.
  The climbs are a trap.

### 5. High Furnace

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 10 | 80% | 50 | 5 min | 10 float |

* **Layout:** a steel ledge high up (y = 80) ending in a short ramp; the floor and the
  exit are 120 below.
* **Solution:** a float for every Clinker, before it reaches the end of the ledge.
* **Rescued:** 10 of 10.
* **Tips:** you have exactly 10 floats for 10 Clinkers, so don't waste one. Give each
  float while the Clinker is walking along the ledge, not as it falls: falling ones are
  hard to click. Pause if they bunch up.

### 6. Steel Floor

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 70% | 50 | 5 min | 5 mine |

* **Layout:** a thick floor (y = 110), steel on the left third, slag on the rest. The
  exit is below, on the far left.
* **Solution:** mine down and right from the slag (x 200-220, walking right). The tunnel
  comes out below; the crowd drops to the lower floor, bounces off the right wall and
  walks back to the exit.
* **Rescued:** 12 of 12.
* **Tips:** a miner has to be facing the way you want the tunnel to go.

### 7. Hold the Line

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 15 | 50% | 30 | 6 min | 2 block, 4 build |

* **Layout:** a slag island with lava on both sides. The exit is on a ledge to the
  right, beyond a 64 pixel pit.
* **Solution:**
  1. Block a Clinker walking left (x 150-170), so nobody falls into the left pit.
  2. Build from the right edge of the island (x 360-366).
  3. When that builder shrugs at the end of its 48 pixels, give it a second build to
     finish the crossing.
* **Rescued:** 11 of 15.
* **Tips:** two bridges back to back make a long one: catch the builder while it
  shrugs.

### 8. Blast Furnace

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 10 | 80% | 50 | 5 min | 2 bomb, 1 block |

* **Layout:** a thin slag wall (8 wide) across the floor, under a wide steel roof that
  makes climbing useless.
* **Solution:** time a bomb. Give it to a Clinker walking right when it's 150 pixels
  short of the wall (x 86-94): it reaches the wall as the countdown ends, and the blast
  opens a hole.
* **Rescued:** 9 of 10.
* **Tips:** bombers keep walking. Count 5 seconds (150 pixels) back from where you
  want the bang. The crater dips into the floor, but it's shallow enough to walk out of.

### 9. Climb the Stacks

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 70% | 50 | 6 min | 12 climb, 12 float |

* **Layout:** a steel stack 160 high in the middle of the floor.
* **Solution:** each Clinker needs both jobs, a climb and a float. It climbs to the
  top, walks across and floats down the far side.
* **Rescued:** 12 of 12.
* **Tips:** give the climb first and the float while it climbs; a Clinker carries both.

### 10. Foundry Floor

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 20 | 60% | 50 | 8 min | 3 build, 2 block, 2 float, 2 dig |

* **Layout:**
  * a ledge at the top where they start;
  * below it, a small platform (x 150-239, y = 150);
  * then a lava pit;
  * then a raised floor with a brick slope leading up to the exit.
* **Solution:** the Clinkers drop from the ledge onto the platform (a 60 pixel fall,
  just safe).
  1. Build from the platform's right end (x 232-238).
  2. Block one on the platform behind the builder.
  3. When the bridge is done, give the blocker a build.

  The bridge ends above the slope, and the short drop onto it is safe.
* **Rescued:** 14 of 20.
* **Tips:** the floats and digs are spares.


Levels 11-20: combinations
--------------------------

### 11. Night Shift

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 640 | 12 | 80% | 50 | 5 min | 4 dig |

* **Layout:** the first wide level. There are two floors to get through: a slag one at
  y = 100 and a brick one at y = 150. The exit is at the bottom far right (pan right to
  see it).
* **Solution:**
  1. Dig through the first floor (x 150-250).
  2. When the crowd lands on the second, dig again further right (x 250-350).

  Each drop is under 40 pixels.
* **Rescued:** 12 of 12.
* **Tips:** pan to the right first to find the exit. The second digger should be one
  of the first Clinkers through, before the rest scatter.

### 12. Bridge Works

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 15 | 60% | 50 | 6 min | 4 build, 1 block |

* **Layout:** a lava pit 96 wide (x 192-287): twice a bridge's length.
* **Solution:**
  1. Build at the edge (x 186-191).
  2. Block behind it (x 110-160).
  3. Give a second build to the builder when it shrugs halfway across.
  4. Build with the blocker once both are done.
* **Rescued:** 14 of 15.
* **Tips:** the two bridges rise 48 in all; walking off the top end onto the far floor
  is a 47 pixel fall, which is safe.

### 13. Three Stacks

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 720 | 12 | 90% | 50 | 6 min | 12 climb |

* **Layout:** three steel stacks, 56 high, along a long floor.
* **Solution:** a climb for everyone; the drops off the stacks are 55 pixels, so they're
  safe.
* **Rescued:** 12 of 12.
* **Tips:** 90% is 11 of 12, so you can only lose one. Give the climbs early, while the
  Clinkers are still spread out, so each click finds the one you meant.

### 14. Deep Mine

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 80% | 50 | 5 min | 3 mine |

* **Layout:** a floor 40 thick, steel under the start, slag beyond. The exit is on the
  floor below, at the right.
* **Solution:** mine down and right from the slag (x 200-230, facing right).
* **Rescued:** 12 of 12.
* **Tips:** the tunnel comes out 40 pixels lower and about 40 further right; the fall
  from there is safe.

### 15. The Gauntlet

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 720 | 12 | 90% | 50 | 6 min | 4 bash |

* **Layout:** three brick walls 100 high, each capped with steel, on a long floor.
* **Solution:** bash each wall as the leading Clinker reaches it (x 168-178, 348-358,
  528-538).
* **Rescued:** 12 of 12.
* **Tips:**
  * Clinkers bunch up at a wall and turn round. Give the bash to one still walking
    towards the wall, not one coming back: a basher bashes the way it faces.
  * Pan ahead as the leaders move.

### 16. Float Down

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 10 | 70% | 50 | 5 min | 10 float, 2 build, 1 block |

* **Layout:** a high steel ledge whose end is right above a lava pit (x 240-287); the
  floor beyond is safe.
* **Solution:**
  1. A float for everyone.
  2. Build from the end of the ledge (x 234-239). The bridge's far end is past the lava,
     so floaters stepping off it drift down onto the floor.
  3. Block behind the builder while it works, then give the blocker the second build.
* **Rescued:** 9 of 10.
* **Tips:** a floater falls straight down: whatever is under the point where it steps
  off is where it lands.

### 17. Bomb Squad

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 10 | 70% | 50 | 6 min | 3 bomb |

* **Layout:** two thin brick walls (at x 240 and 400), with steel caps.
* **Solution:** two timed bombs:
  * for the first wall, a bomb at x 86-94, walking right;
  * once the first wall is open, a bomb at x 246-254 for the second.
* **Rescued:** 8 of 10.
* **Tips:** you lose a Clinker to each bomb, so 8 of 10 is the best; the third bomb is
  a spare for a mistimed one.

### 18. Stairway

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 80% | 50 | 5 min | 3 build |

* **Layout:** a brick platform 48 high on the right, with the exit on top.
* **Solution:**
  1. Build from x 200-206 (96 short of the platform).
  2. When the builder shrugs, build again.

  Two bridges climb 48: exactly the platform's height.
* **Rescued:** 12 of 12.
* **Tips:** followers walk up the unfinished stairs and drop off the end, but the drop
  is under 25 pixels; they just go round again.

### 19. Lava Lake

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 15 | 50% | 40 | 7 min | 5 build, 1 block |

* **Layout:** a lava lake 112 wide; the far shore is a higher floor (y = 140).
* **Solution:**
  1. Build at the edge (x 154-159).
  2. Block behind.
  3. Two more builds as the builder shrugs (three bridges in all).
  4. Free the blocker with the last build.
* **Rescued:** 15 of 15.
* **Tips:** the third bridge rises above the far shore; its end drops 32 onto it,
  which is safe.

### 20. Dig and Bash

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 720 | 12 | 75% | 50 | 6 min | 2 dig, 3 bash |

* **Layout:** a slag shelf the Clinkers start on. Below is a long floor crossed by two
  brick walls (at x 300 and 520); the exit is at the far right.
* **Solution:**
  1. Dig through the shelf (x 100-200). The drop is 60, just safe.
  2. Bash each wall below (x 286-296 and 506-516).
* **Rescued:** 12 of 12.


Levels 21-30: the hard shifts
-----------------------------

### 21. Chimney

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 10 | 80% | 50 | 5 min | 10 climb |

* **Layout:** a steel tower (x 360-479) rising to y = 81, with the exit on its roof.
* **Solution:** a climb for everyone. They go up the tower's face and step onto the
  roof.
* **Rescued:** 10 of 10.
* **Tips:** the level's edge is never climbable, so no one climbs off the world.

### 22. Slag Heap

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 50% | 50 | 5 min | 2 build, 1 block |

* **Layout:** a slag mound (peaking at y = 120) to walk over. On its far side, a lava
  pit (x 336-383) set into the floor.
* **Solution:**
  1. Build right at the pit's edge (x 328-334).
  2. Block a Clinker on the near side of the mound (x 90-130) to hold the rest.
  3. When the bridge is done, give the blocker the second build.
* **Rescued:** 8 of 12.
* **Tips:** start the bridge at the very edge, or its far end lands over the lava.

### 23. Miner's Luck

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 80% | 50 | 5 min | 2 mine |

* **Layout:** a slag floor 48 thick. Below it, lava on the left, solid ground on the
  right where the exit is.
* **Solution:** mine down and right (x 240-260, facing right). The tunnel comes out over
  solid ground.
* **Rescued:** 12 of 12.
* **Tips:** a miner going left would lead everyone into the lava.

### 24. Pressure Valve

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 20 | 90% | 90 | 6 min | 2 bomb, 1 block |

* **Layout:** a crowd of 20 released fast. There's lava at the left edge, and a thin
  brick wall at x 300.
* **Solution:**
  1. Block the first Clinker coming back left (x 60-70), before it reaches the lava.
  2. Bomb one walking right at x 146-154 to blow the wall.
* **Rescued:** 19 of 20.
* **Tips:**
  * 90% is 18 of 20: you can lose two, and the bomber is one of them.
  * Place the blocker early.

### 25. Over the Top

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 12 | 75% | 50 | 5 min | 12 climb, 2 dig |

* **Layout:** a steel wall (x 240) leads up to the roof of a sealed chamber; the exit is
  inside it.
* **Solution:**
  1. Climbs for everyone before the wall.
  2. On the roof, dig through (x 300-380). They drop into the chamber, onto the exit's
     floor.
* **Rescued:** 12 of 12.

### 26. Rivets

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 15 | 85% | 50 | 5 min | 3 bash |

* **Layout:** a low steel corridor (a steel floor and ceiling) blocked by two brick
  walls.
* **Solution:** bash both walls (x 186-197, 316-327).
* **Rescued:** 15 of 15.
* **Tips:** a steel floor means no digging. There's only one way: through.

### 27. Firewalk

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 800 | 12 | 60% | 50 | 7 min | 5 build, 1 block |

* **Layout:** three narrow lava gaps (32 wide each) with slag pillars between, along a
  wide level.
* **Solution:**
  1. Build at each gap's near edge (x 186-191, 282-287, 474-479).
  2. Block behind the first builder.
  3. Free the blocker with the last build.

  Each bridge ends past its gap, and the Clinkers drop onto the next pillar.
* **Rescued:** 11 of 12.
* **Tips:** pan along with the leading builder. One builder can do all three, if you
  catch it at each edge.

### 28. The Drop

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 15 | 70% | 50 | 6 min | 15 float, 1 block |

* **Layout:** a high platform over a wide lava pit, with safe floors to the left and
  right; the exit is on the right.
* **Solution:**
  1. A float for everyone.
  2. Block one on the platform near its left end (x 175-185, walking left), so they all
     leave by the right-hand end and land on the safe floor.
* **Rescued:** 12 of 15.
* **Tips:** anyone who steps off the left end lands on the left floor and walks straight
  into the lava, so block early.

### 29. Smelter

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 480 | 15 | 50% | 40 | 8 min | 15 float, 4 build, 1 block |

* **Layout:** a high ledge. Below it, a floor ending at a lava pit 128 wide. Beyond the
  pit, a raised floor with the exit.
* **Solution:**
  1. A float for everyone while they walk the ledge.
  2. On the floor, build at the pit's edge (x 160-170).
  3. Block one just after it lands (x 152-158).
  4. Two more builds as the builder shrugs.
  5. The last build frees the blocker.
* **Rescued:** 15 of 15.
* **Tips:**
  * Three bridges cross the 128 pixels; the last one's end drops 42 onto the far floor.
  * Pause when the crowd lands, and set things up.

### 30. Final Pour

| Width | Clinkers | Rescue | Rate | Time | Jobs |
|-------|----------|--------|------|------|------|
| 960 | 20 | 70% | 50 | 9 min | 3 bash, 3 build, 2 block, 20 climb |

* **Layout:** the longest level, twice the screen. In order:
  1. a brick wall;
  2. a lava pit (x 288-335);
  3. a steel wall 50 high;
  4. a second brick wall, under a steel cap so it can't be climbed;
  5. the exit at the far end (x 920).
* **Solution:**
  1. Bash the first wall (x 136-146).
  2. Build at the pit's edge (x 282-287), with a blocker behind; free it with a build
     afterwards.
  3. Climbs for everyone who gets past the pit (x 175-390); the steel wall's far side is
     a 49 pixel drop.
  4. Bash the second brick wall (x 686-696).
* **Rescued:** 18 of 20 (17 in another run).
* **Tips:**
  * Don't give the climbs too early: a climber reaching the first brick wall goes over
    it and falls 100 pixels.
  * Climbs only after the first wall is open.


General techniques
------------------

* **Pause, look, plan.** Jobs can be given while paused, and you can pan while paused.
  On a new level, pan to the exit and back before the first Clinker lands.
* **The click picks the nearest.** A click goes to the Clinker nearest the mouse across,
  among those within a few pixels. In a crowd at a wall, wait for the one you want to
  be clear of the others, or the job goes to its neighbour (often one already turning
  back).
* **Aim a little ahead.** A walking Clinker moves a pixel every frame; click where it's
  going to be.
* **The blocker's release.** Any job (build, bash, mine, dig) given to a blocker ends
  the block. A build is usually best: its few bricks make a ramp the crowd can use.
* **Bridges back to back.** A builder shrugs when its 12 bricks are laid. Give it
  another build while it shrugs and the bridge carries straight on.
* **Bombs count down 5 seconds and keep walking.** Count back about 150 pixels from
  where you want the hole.
* **Wide levels.** The arrows at the playfield's edges blink while there's more to see
  that way. Pan with the arrow keys or by pushing the mouse against the edge.
* **The nuke.** If a level is won but a few Clinkers can't finish (a blocker, or
  stragglers on the wrong side of a wall), the nuke (N twice) ends it at once. Your
  rescue count stays.
