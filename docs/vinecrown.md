Vinecrown
=========

A first person climb of an overgrown jungle ziggurat, on the 3D hardware's third stage
(docs/3d.md): textured triangles with baked light maps, sprites, and collision against
triangle meshes. You have a machete. Somewhere in the temple are three jade idols; with
all three, climb to the shrine at the top and stand at its altar to claim the crown of
vines.

The ziggurat is the last phase of a journey through the jungle
(docs/vinecrown-phases-proposal.md). Each phase is a file on the VC volume; today the
volume holds phase 1, the abandoned village, phase 2, the deep jungle, phase 3, the
waterfall gorge, phase 4, the caves, phase 5, the swamp, phase 6, the lost city, phase 7,
the ziggurat, and phase 0, the proving ground, a clearing for testing that leads on to the
ziggurat.

The game is in the vinecrown directory, in two versions that play exactly the same:
vinecrown68.s for the 68000 and vinecrown816.a for the 65816.


Starting it
-----------

`make` builds both (`make vinecrown` builds just these; the generator needs Python's
numpy) and the VC volume, vc.vol, which holds the game's data. The servers mount it
as device 1 through the link vol1 -> vc.vol, which make also makes. Start a server and
fconsole or qconsole, then load the game at $20000 and run it from the monitor:

    68000:   ./bload -a 20000h vinecrown/vinecrown68.bin     then   G 20000
    65816:   ./bload -a 20000h vinecrown/vinecrown816.bin    then   G 020000

The programs are code alone (copies of both are also kept on the volume, as
/VC/VINECROWN68 and /VC/VINECROWN816). When it starts, the game loads its data from /VC (see
"The data and loading" below). If it can't, it prints, for example, "VINECROWN: CAN'T
LOAD /VC/PHASE7 (ERROR $46)" and goes back to the monitor ($46 is the MLI's "file
not found": check that vol1 points at vc.vol).

It runs in video mode 6, and opens on a title screen: the view turns slowly round the
courtyard, the world waits, and M and T set mouse look and the sound before the first
enemy can reach you. Under the name and its tagline the title carries the notice
"VINECROWN IS A REGISTERED TRADEMARK OF GOOD NEIGHBORS LLC" and "COPYRIGHT (C) 2026 GOOD
NEIGHBORS LLC. ALL RIGHTS RESERVED". Space, F or Ctrl starts a new journey at the first phase on the
volume; a mouse click starts it too. Mouse look is on from the start: M turns it off and
lets the mouse go, for the rest of the desktop, and on again. C continues from the last save (the
title shows its phase), and 1-7 start at that phase (the title lists them all: 1 the
village, 2 the jungle, 3 the gorge, 4 the caves, 5 the swamp, 6 the lost city, 7 the
ziggurat; 0 the proving ground). Mouse look is turned on again whenever a journey starts
or continues. Q in the game asks "BACK
TO THE TITLE?" and everything stands still: Y goes to the title (the journey can be
continued from its last waystone, C), any other key goes on. Q on the title asks "QUIT
VINECROWN?": Y goes back to the monitor. In the game the status bar shows your health, the pack, the treasure found
against the quota ("IDOLS 1/3", green once met), your lives, "RELIC" once the phase's
relic is found, and a line for messages or help.


The keys
--------

| Key                    | Does |
|------------------------|------|
| W, Up                  | walk forward |
| S, Down                | walk back |
| A, D                   | step left, right |
| Left, Right            | turn |
| Shift                  | run |
| Space                  | jump; in water, swim up (near the surface, jump out); fallen, rise again at the last waystone; between phases, go on |
| F, Ctrl, left button   | swing the machete |
| 1-8                    | use what is in that place in the pack (a herb heals 40) |
| C                      | on the title: continue from the last save |
| 0-7                    | on the title: start at that phase |
| M                      | mouse look off (the mouse let go) or on (on at the start): across turns, up and down looks |
| T                      | the sound on or off |
| Q                      | in the game: back to the title; on the title: quit (each asks first: Y, any other key goes on) |

The keys are read from the key map, so several can be held at once. With tconsole or
nconsole there is no key map: each key press is then a short step, the turn keys (Left
and Right, or , and .) turn a fixed amount, and Space gives one jump.


The journey
-----------

* **Lives:** a journey starts with 3. Falling costs one; Space then puts you back at the
  last waystone you reached (or the phase's start) with full health, the phase as it was
  then. With none left, the jungle claims you and Space goes back to the title. Each phase
  finished gives one more (up to 9).
* **The quota:** each phase has treasure (idols, coins ...) and needs some of it, its
  quota. The status bar counts it. Once the quota is found, the way out opens (a gate
  sinks or its bar lifts, and a glow shows where it is); walk into it to finish the phase.
* **The score:** each treasure found beyond the quota scores its value (500 an idol, 100
  a coin), and each phase hides a relic, worth more (1000 in the proving ground, 2500 in
  the ziggurat).
* **The pack** holds 8 things, shown as the status bar's slots. A **totem of undying**
  saves you once: when your health runs out it crumbles instead, you get full health, and
  every enemy within 3 units falls dead. Totems last only the phase they are found in. A
  **healing herb** is kept until you press its number (1-8) and heals 40. The **lantern**
  (found in the village) and the **torch** (found in the gorge) are the light you carry:
  press its number to light it, again to put it out. In the caves you see only what is
  near without one. The lantern lights 7 units round you and never runs out; the torch is
  brighter, lights 11 units and flickers, but burns 4 minutes in all and is gone. A
  journey begun part way along (a phase picked on the title) starts with what the phases
  before would have given: the lantern past the village, the torch (fresh) past the gorge.
  A **shield** (pickup kind 7: one in the lost city's market, one in a ruin east of the
  ziggurat) works by itself while it is in the pack: every spear, thrown or from a wall,
  hurts 30% of what it would (at least 1). It is kept from phase to phase, and a second is
  left where it lies. With the pack full, things are left where they lie.
* **Waystones:** each phase has at least three, carved stones that light up when you
  reach them. Reaching one saves the journey, as does starting a phase. Reaching it again
  does nothing until you have reached another.
* **Between phases** a screen shows the phase done: the treasure found and needed, the
  relic, the phase's time, the score and your lives. It loads the next phase, names it,
  and Space begins it, with 25 more health (up to 100). The journey begins at the
  village (phase 1) and goes village, jungle, gorge, caves, swamp, lost city, ziggurat; a
  phase not on the volume is passed over (today all seven are there). At the journey's end the last
  screen shows the treasure score, the relics and the time in all.
* **Saves** are kept on the VC volume, in /VC/SAVE68 or SAVE816 (each program has
  its own, as the two keep their state differently). The game reads it when it starts, so
  "continue" survives quitting. Building with make makes vc.vol anew, which wipes
  them.

### The proving ground (phase 0)

A clearing walled by cliffs, for trying out the journey's rules: seven gold coins (five
open the gate in the north passage, the way out), a relic in a stone chamber behind a vine
curtain, a totem on a block, two herbs, fruit, a pool with a current in it, a viper and a
creeper, and five waystones. Its way out leads to the ziggurat.

East of the clearing, **the gallery** tries out every hazard in turn, along four lanes:

* **lane A** (east): a roofed stretch whose three loose ceiling stones fall one after
  another once you walk in; a pressure plate that sets off two spears from the south
  wall; two thorn bushes; a strip of sinking mud; three steam vents blowing in turn;
* **lane B** (north): a log and a blade swinging across it on ropes, a burning brazier,
  and dry brush that catches fire as you come near;
* **lane C** (west): a pit crossed on four planks that give way, and a stake pit hidden
  under a cover of leaves;
* **lane D** (south from lane C): a boulder at its far end rolls down it at you once you
  pass the alcove near its start. Step back into the alcove.

North of the gallery, through a passage north from lane C by the sixth waystone, **the wilds** try out the
creatures (stage 3b of the proposal), one of each kind:

* **the glade**, open to the sky, with a jaguar in its north end and a macaque by its
  east side; a coin lies under its trees;
* **the court**, east of the glade, paved and walled, with four pillars: a masked
  guardian keeps its distance and throws spears across it;
* **the hall**, north of the court, roofed: a bat circles in it, and a cave spider hangs
  from its ceiling in the northwest corner. Another coin is at its far end;
* the clearing's **pool** has a leech in it.

The harmless creatures (stage 3c) live there too: a deer grazing in the glade, a parrot
on a fallen block by the glade's west side, a shoal of five fish in the pool, and two
clouds of fireflies, one in the hall and one in the clearing's northwest corner.

### The jungle round each phase (the DMZ)

From the village on, every phase has a band of jungle round it that you can't go into,
14 cells deep on each side (DMZ in the phase file): banks of undergrowth, low and in
patches by the open ground and higher behind, a wall of green at the map's edge, trees
standing in it and lumps of leaves along the banks' feet and tops. So the playable ground
never ends at a bare wall. You start at the far end of a path through it and walk in; the
way out is another path through it at the back, past the phase's gate or arch, and the
phase ends at that path's end. vinegen.py builds it (dmz_build, called from the phase's
build_level; the paths are DMZPATHS). Every phase from the village to the ziggurat is laid
out this way; in the caves the band is solid rock.

### The abandoned village (phase 1)

The journey's first phase (stage 4 of the proposal), a big stilt-house village at the
jungle's edge, long left to the green: 92 x 82 cells of village inside its jungle (120 x
110 in all). Sixteen gold coins are spread far apart round it; twelve lift the bar of
the gate at its north edge, and the path beyond leads on through the jungle to the way
out. You start on the path in from the south.

* **The paddies**, west: twenty-four, gone to marsh, with dikes between them and a bamboo
  fence along their east side. Their water is knee-deep: wading slows you to 3/4 (a
  splash as you step in). Vipers lie in them, frogs sit on the dikes, and taro grows in
  the water.
* **The square**, in the middle, on the avenue from the south, with the dry well: a long
  drop (it hurts). At its bottom a drain runs east, rising a step at a time, and comes out
  under the pond; the lantern lies in it.
* **The pond**, east of the square, with carp in it and a plank bridge across it: the
  bridge's middle planks are rotten and give way. Beyond it **the shrine**, a spirit house
  between two torches on a carved platform, with a totem.
* **Twenty-three stilt houses** along the lanes: the headman's north of the square (tiled,
  with steps up to it, and a back room behind a vine curtain where the relic, a Buddha
  statue, is kept; roof tiles fall as you climb the steps), the lane house (crates by its
  south wall climb to its roof, where a coin lies), the fallen house (its porch planks
  rotten, its roof fallen in), and the rest, thatched or tiled. Coins lie in some, under
  some between the stilts, and on a roof.
* **Huts on the ground**: four. The one in the north-west smoulders, and flares up when
  you come in.
* Crates by some of the houses; coconuts drop from six of the palms as you pass under
  them. Trees, palms, bananas, bamboo, heliconias, taro and ferns grow in the open ground.

Five vipers; four macaques steal coins; two water buffalo stand in the lanes (they are
solid: you can't walk through them); chickens, frogs, carp and butterflies. There are
five herbs, five fruit and six waystones.

### The deep jungle (phase 2)

Stage 4's second phase: a maze of paths and clearings between walls of undergrowth, under
a canopy that lets the light through in patches, 104 x 112 cells inside its own jungle
(132 x 140 in all). Seven jade talismans lie on stone shrines (one in a hollow tree, one
across the stream, one on a block of the ruins); five open the stone arch at the north
edge, and the path through the jungle behind it is the way out. Its five sockets glow one
by one as the talismans are found. You come in along a path from the south.

* **The stream** winds across the middle from west to east: knee-deep at its edges, deep
  in the middle (swimming) and deeper in three pools. Two mossy logs cross it, and they are
  slippery: on one, your speed changes slowly, so you slide on when you let go and can't
  stop at once. Stepping stones cross it in two places.
* **The ruins**, north-west and north-east: old stone blocks, toppled statues and a jaguar
  in each. When one hunts, the parrots near it burst up off the blocks: listen and look.
* **The dry grass**, a big clearing north of the stream: as you come in, its far corner
  flares up, and the fire catches from patch to patch toward you, then burns out.
* **The thicket**, east of the middle clearing, behind a curtain of vines you cut with
  the machete: the fallen idol lies in it, and the relic, a jade bracelet, is on its
  wrist.
* Thorn thickets (twenty-four), four hunters' logs swinging across the paths, twelve dead
  branches that fall as you pass under them, coconuts from the palms, and eight stake pits
  under leaves across the paths.
* Two hollow trees (a talisman in one, a herb in the other), broken shrines, fallen
  trunks, islands of undergrowth in the big clearings; tree ferns, heliconias,
  bromeliads, alocasias, bananas, ferns and lianas by the walls; trees over it all.

Ten vipers, eight creepers and two jaguars; harmless, parrots, deer, peacocks (they fan
their trains) and butterflies. There are herbs, fruit and six waystones.

### The waterfall gorge (phase 3)

gorge.py. A river gorge running south to north, 72 x 156 inside its DMZ (100 x 184 in
all), under a pale mist (FOG, the 3D hardware's LIGHT mode 3: far things fade, near
shadows stay dark). Find 6 of the 8 sun stones; the way on is behind the falls.

* Six tiers step down both walls from the rim (0) to the riverbed (-17; the water at
  -14), joined by ramps that climb north along each ledge's inner edge (a walkway beside
  them), so every ledge joins every other and the rim, both sides (checked by a search
  over the cells: steps of 0.55 up, any drop). You start on the east rim, on the path in
  from the jungle.
* Four rope bridges cross at -9. Their ends sway (mover kind 9: the picture rocks a few
  degrees about the deck's length; you stand on a still copy that isn't drawn, quad kind
  'hidden'); their three middle planks give way (kind 7).
* Fall in the river and it sweeps you downstream (hazard kind 4) to the low ledge at the
  end of that stretch, hurt (10). Six stretches.
* Two bottomless ravines cut the rims, each with a pillar out over planks that give way
  (a sun stone on each); a pillar in the river reached over stepping stones; a niche
  behind vines; a rock spire on the west rim, climbed by broken steps, with the relic
  (the golden sun disk) on top.
* The falls (vinegen's FALLS: a sheet of water drawn as the pool is, not in the
  collision mesh) pour from the rim into the pool; behind them a ledge and the cleft,
  shut by a slab until six stones are found; the phase ends at the cleft's end.
* All water, in every phase, flows, and the wet rock's pale glints (the mist's drops)
  twinkle: vinegen makes NWATERF (8) frames of T_WATER (its pattern moved on, glinting) and
  of T_WETROCK (its glints elsewhere in each), and lists them at ANIMTAB (common: for each
  of the NANIM textures its entry in the phase's texture table, then its frames' texels, 36
  bytes). Every frame the programs copy frame (IO_TICKS / 8) mod 8 of each into its entry,
  7.5 changes a second, whether or not the view moves.
* Fallen logs (f_fallen) are closed at their ends with cut wood (f_tube's caps).
* Falling rocks by the walls, boulders rolling along the rim, thorn bushes on the rim.
* Sounds from places (hazard kind 5: every so often, heard within a range, a near effect
  close by and a far one beyond): the falls' roar (a rumble out to 40), the bridges' ropes
  creaking, the river along its length. The walls are layered rock, wet rock by the water.
* The torch (pickup kind 6), kept in the pack: for the caves ahead.

Eight vipers, five creepers and six hornet swarms (type 19: the bat's flight, a sting of 2;
one swing scatters it); harmless, four eagles wheeling high (20), six egrets on the low
ledges (21), parrots and fish. There are herbs, fruit, a totem and six waystones.

### The caves (phase 4)

caves.py. Behind the gorge's falls, a cave system 100 by 100 cells in solid rock (its DMZ
is rock, cut by the way in from the south and the shaft out at the north). It is dark:
LIGHT mode 4 (docs/3d.md) with black fog and very little light (AMB 0.07, and the phase's
LIGHTOFF and LIGHTMIN 0, so the rock and the creatures aren't lifted). Without a light you
see the glows and little else; the lantern or the torch (the program's lamp: it writes
the lamp's light and reach into the phase's LIGHT command, found by the header's LIGHTC,
each frame) lights what is near.

* **The layout** (built in the file's _LAYOUT, which build_level runs first: chambers and
  passages carved into SPACE, then copied to the cells): A, the antechamber at the way
  in; B, the great cavern, a dome up to 10 high over a lake with an island and blind fish;
  C, two crystal grottoes east, a ledge up the second (steps to 2.5), a passage behind
  roots (cut them) off the first; D, the chasm hall west, its floor broken by bottomless
  pits round a winding way, and a ledge at 1.2 reached over three slabs that give way
  (an alcove: you drop back to the floor from its north side, so it is never a trap); E,
  the boulder's passage north of D, flat at 2 with niches to dodge into; F, the vents'
  corridor north of C; G, the oil grotto north of B, lit by a pool of burning oil (a fire
  that never goes out) that bars the short way on; H, the deepest grotto at -6, reached
  the long way round from E's top: the crystal skull. North of F, a slab sunk by 8
  gemstones, then the shaft: a stair a half unit a row up to 11.5, open to the sky past
  row 111, the way out at the top.
* **Gemstones** (12, 8 needed): on the island, under the lake, on the crystal ledge,
  behind the roots, past the slabs, in the chasm hall's far corner, in a boulder niche,
  in the vents' alcove, on a ledge by the burning oil, in the deepest grotto, at the end of
  a side passage, on the cavern's high ledge (a climb of rocks). 7 waystones.
* **Hazards:** the pits (VOIDZ -20), 10 falling stalactites (mover kind 4 with a cone),
  the boulder (kind 5), the slabs (kind 7), 9 steam vents, the burning oil, and the icy
  lake (hazard kind 6, 'cold': in the water within its box you lose 3 health a second,
  "THE WATER IS ICY COLD. GET OUT!").
* **Sounds** (hazard kind 5, from places): water dripping at 12 places, a draught moaning
  down the shaft, the lake lapping at its shore (the new drip, cavewind and lap).
* **Creatures:** 10 bats, 8 cave spiders hanging from the roof (lurkers), 7 creepers; 5
  clouds of glowing moths (type 22: drifting, their wings drawn with draw flag 64), 6
  blind white fish in the lake (type 23: a shoal), 9 clouds of fireflies along the right
  way out (A, B, C, F).
* **What glows:** five old torches; crystal clusters (prisms of T_CRYSTAL, their light
  added in full) and glowing mushrooms, drawn with the foliage by the file's
  build_foliage (vinegen's hook for a phase's own models), their light baked into the
  light maps as GLOWS (lights with no flame); the water dim (WATERLIGHT 50).
* **The rock:** stalagmites (a block you can't climb, a cone drawn over it; kept clear of
  the things and the ways), stalactites from the high roofs, lumps of rock half sunk in the
  walls along the floor, and lumps hanging where a roof meets a wall and at the steps
  between roofs, so the cells' edges don't show so plainly.
* **The sky** is drawn only from SKYY (row 98) north, where the shaft opens: elsewhere
  the program moves the dome far down out of sight (the header's SKYY), as the hairline
  cracks between the rock's faces showed it as bright streaks in the dark.

### The swamp (phase 5)

swamp.py. Out of the caves' shaft, a mangrove swamp 100 by 100 cells inside its jungle,
under a grey-green mist at dusk (FOG $8A8, falloff 4, mode 3; the sun low in the west).
**The water is the enemy.** It is drawn at its top, z 0 (the phase's WATERSHOW), over a
floor at every depth, and the deeper it is the murkier (MURK: under the water the baked
light falls off with depth, to 30%):

| Water | Its floor | Effect |
|-------|-----------|--------|
| a hummock, an island, the boardwalk, the causeway | 0.05 to 0.55 | dry |
| ankle-deep | -0.08 (silt) | none |
| knee-deep | -0.25 (mud, surface 4) | 3/4 as fast |
| waist-deep | -0.45 (murk, surface 6) | half as fast, no jumping |
| deep | -1.4 to -1.65 | swimming (WATERZ -0.22: you swim once your middle is below it) |

Deep water is always ringed by waist-deep, so you can climb out anywhere; a dry cell is
at most 0.4 above the water next to it.

* **The layout:** a landing at the south (the way in); two deep channels, one winding
  across the middle west to east, one down the east side into it; the old boardwalk on
  stilts north from the landing over the first channel (you can't swim under it), with
  branches west, east to the shrine and north-west, and a run east to the reeds; a
  stretch of it sunk under knee-deep water; two sinking mud flats; five reed beds; six
  islands; the drowned shrine in a deep pool in the east (ruined walls out of the water, a
  doorway on the west, the altar at -1.1 inside); the old causeway north, stone at 0.55,
  broken in one place (tilted slabs), out through the north jungle to a gate opened by 6
  lotus seals and the way out.
* **Lotus seals** (8, 6 needed): on the south-west island, on the sunken boardwalk, on
  the first channel's floor (dive), on the island past the east channel, in the south-east
  reeds, on the island north of the channel, on the north-west island, in the middle of
  the big mud flat. **The relic**, the lotus crown, is on the shrine's altar, under the
  water. A totem, herbs, fruit and 6 waystones.
* **Hazards:** the depths; the mud flats (surface 3); 8 pockets of **swamp gas** (fires
  with the gas flag, 8: they burst into flame when you come within 2.2, burn 2.5 seconds,
  then fill again and can flare 7 seconds later; you hear them bubble); 5 **dead trees
  that topple** (mover kind 10: come near the channel's edge under one and it creaks,
  falls across the channel in a second and lands with a thud, 18 damage if you are under
  it; then it lies there, a log to walk over the water); 6 **loose planks** in the
  boardwalk (kind 7: never over anything you can't climb out of).
* **Creatures:** 6 **crocodiles** (type 24: afloat in the channels and the shrine's pool
  with only their yellow eyes out of the water, the rest dim under it; they hunt you
  three times as fast in the water as on land; 5 health, a bite of 10), 7 leeches on the
  deep floor, vipers on the hummocks, creepers in the reeds; harmless, egrets in the
  shallows, frogs on the banks, clouds of **dragonflies** (type 25) over the water,
  fireflies along the boardwalk and at the causeway's foot.
* **Plants** (the file's build_foliage): 70 mangroves held up on arching stilt roots (their
  trunks collide from 0.85 up: the phase's TRUNKS; you wade under the roots), 14 dead
  trees standing, reed beds of crossed cards (reeds and cattails), 380 lily pads and lotus
  flowers on the water, the boardwalk's stilts, rubble round the shrine, mossy fallen logs
  in the shallows (FALLEN, slippery), ferns on the hummocks.
* **Sounds:** the gas bubbling, the frogs' chorus from the reeds, the water lapping at
  the causeway.

### The lost city (phase 6)

city.py. Out of the swamp's causeway, a fallen city of kings 100 by 100 cells inside its
jungle, at dusk: an orange haze (FOG $D86, falloff 4.5, mode 3), the sun low in the west,
the dusk sky (SKYTEX T_SKYDUSK: violet overhead to a burning orange at the horizon) and the
ziggurat on the horizon to the north (SKYZIG: drawn with the sky). Choked with great trees,
bananas, heliconias, ferns and lianas hanging from the walls.

* **The layout:** the city wall along the south, a breach where the processional way comes
  in (paved, lined with statues on plinths, most toppled, their bodies and heads lying in
  the road); a cobbled street inside the wall, east to west; blocks of roofless houses west
  of the way and in the east quarter (walls 1.8 to 2.9 high, broken in places to rubble you
  can step over, a doorway each; a few still roofed, a jaguar on each roof); the market
  plaza (stalls, a dry fountain, a heap of rubble, a roofed colonnade along its north
  side); the dart alley in the east quarter; the aqueduct along the east side on its arches
  (a pier every 6 cells, its walk at 3.2, a stair up its east side, one span fallen: jump
  it); the tower beside it (its top at 3.0, a gap across from the aqueduct); the palace on
  its island in the moat (water at -0.4, the floor at -2.0; steps out to the forecourt, the
  street to the south and the palace terrace); a chasm cutting off the north-west corner
  (three planks across its south side that give way, a fallen wall across its east side to
  come back by); the forecourt; the great gate in the north wall, opened by 7 masks, its
  seven sockets lit one by one, and the way out north through the jungle.
* **The palace:** a terrace along its west face (columns), a corridor of two swinging
  blades, the guard room off it, the throne room (torches, the throne on a dais) and the
  flame hall, open to the sky: three rows of four **flame jets** across it, each row in
  turn, so that you cross between them.
* **Kings' masks** (9, 7 needed): on the throne's dais, at the aqueduct's north end, on
  the moat's floor (dive), in the hands of the statue still standing on the way, on the
  market's rubble heap, on the tower's top, on the altar beyond the chasm, at the dart
  alley's end, at the flame hall's far end. **The relic**, the queen's jade necklace, is
  on the sarcophagus in the sealed tomb beyond the chasm: cut through the roots across its
  door. A totem in the guard room, a shield in the market's south-west corner (spears hurt
  30% while you carry it), herbs, fruit and 6 waystones.
* **Hazards:** the flame jets; the blades; spears from both walls of the dart alley, set
  off by its three plates (and one thrower on a timer); the colonnade's falling ceiling
  stones; spike pits in the streets and one hidden under leaves in the market (all 0.8
  deep: you can jump out); the planks; the chasm (VOIDZ -6); the moat.
* **Creatures:** vipers in the houses, jaguars on the roofs and the tower, masked
  guardians (they throw spears) and wardens at the palace and in the forecourt, creepers
  beyond the chasm and in the garden, cave spiders in the tomb; harmless, **monkeys** (type
  26: the macaque's model, wandering, they don't steal), **dusk bats** (type 27: the bat's
  model, drifting high), butterflies, parrots on the walls, fireflies beyond the chasm.
* **Sounds:** the jets' hiss and roar, the braziers at the gate, the moat lapping.

### Hazards

What hurts you besides the enemies (stage 3 of the proposal):

* **Falling stones** creak, wait a moment and drop when you walk under them, and break on
  you if you are still there. They stay where they land.
* **Swinging logs and blades** hurt and knock you back the way they swing; listen for the
  whoosh at the bottom of each swing. They aren't solid (their blow is its own test), so
  they can't carry you off.
* **A boulder**, set off by walking past its trigger, rolls its way and stops at the end.
  It pushes you ahead of it and hurts once while it touches you.
* **Planks** creak when you step on them and give way soon after; **a leaf cover** falls
  into the pit under it.
* **Pits:** falling below a phase's VOIDZ is a scream, 25 damage and a return to the last
  safe place (where you last stood still on plain ground, not on a mover or in the water).
* **Pressure plates** click and set off their darts or spears (a spear hurts 18).
* **Fire** hurts while you are in it; some burn from the start, others catch when you
  come near. **Steam vents** hiss, then blow: in the blast you are scalded and thrown up.
  **Flame jets** (vents with flag 1 and no lift: the lost city's) lick, then roar up in a
  column of flame that burns you. They are quieter than a vent and heard less far: the hiss
  within 5, the roar within 8.
  Fire, steam and thorns hurt at most every half second.
* **Thorns** hurt and push you out of them.
* **Sinking mud** slows you to 3/8, pulls you down (the view sinks), stops you jumping
  when deep and hurts when deeper. You come back up out of it.
* **Currents** in the water carry you along.
* **A river that sweeps you downstream** (the gorge): fall in, and it puts you on the ledge
  at the stretch's end, hurt (10), with a splash.
* **Icy water** (the caves' lake, hazard kind 6): in the water within its box, you lose its
  damage every period (3 a second there) until you climb out.
* **Shallows** (the village's paddies, the floor's surface byte 4) slow you to 3/4 while
  you wade, with a splash as you step in. They don't hurt. **Waist-deep water** (the
  swamp's, surface byte 6) slows you to half and you can't jump in it.
* **Swamp gas** (a fire with flags 1, 4 and 8): flares as you come near, burns GAST (150)
  ticks, and fills again REARMT (420) ticks after that.
* **A dead tree that topples** (mover kind 10): set off, it creaks for its delay, falls
  about its foot (its angle growing as the time squared, to its spin in its rate), and
  hurts and pushes aside the player it lands on. It stays down: you can walk along it.
* **Slippery** ground (surface byte 5: the jungle's mossy logs): your speed follows the
  keys only 1/16 of the way each frame, so you slide.
* **Spreading fire**: a fire can catch from another that has burned a second within 3
  cells, and burn out after about 12 seconds (the hazard's flags: 1 lit when you come
  near, 2 catches, 4 burns out).


The temple
----------

The ziggurat (phase 7, ziggurat.py) stands in a courtyard 72 by 88 cells, in the jungle's
14-cell DMZ: five tiers, each 3 higher than the last (tops 3, 6, 9, 12 and 15), the shrine
on top with its walls to 18. Seven idols open the shrine; the quota is 7. You come in from
the north along a road. Round the temple: grass and trees, bogs of sinking mud on the west,
ruined outbuildings on the east (brush in them that catches fire as you come near, a
shield in the middle one), thorn thickets, and grand stairs up the first tier at its two
south corners. Natives with spears walk the courtyard and the terraces: the most
dangerous thing in the game. Behind the temple (go round it) an idol stands on a dais in
a ring of thorns, with a stake pit under leaves on the way to it.

* **The ground floor** (z 0), in through vines from the north: the great hall (wardens,
  braziers); west, a passage with a stake pit under leaves and the flooded chamber (an
  idol on its floor: dive); the crypt (spiders, a totem, loose stones that fall as you
  pass); east, the dart corridor, the pit room (planks that give way over a deep pit, an
  idol on the far ledge), the crusher corridor and the boulder's lane: walk up it and the
  boulder rolls down at you (dodge into an alcove); an idol in the room at its end. If it
  pushes you into the lane's far end, a door with a crusher leads back to the hall. North
  of the hall the spear corridor (two plates, spears from both walls, two flame jets) ends
  at the first gate (2 idols) and the stair up.
* **The second floor** (z 3): the upper hall; the vent shaft, whose steam throws you up
  to a ledge with an idol (step in as it blows, and walk on); the platform pit (stones
  that rise and sink into spikes in turn); the blade corridor (four blades); the gallery
  of loose stones; a stair up and out onto the second terrace.
* **The third floor** (z 6), in from the second terrace's south side: a hall, a hidden
  room behind vines (a totem), the log corridor (two swinging logs), a gallery of darts
  and low crushers, and an idol room. Out north onto the terrace, where two platforms
  rise to the third.
* **The fourth floor** (z 9), in from the third terrace's north side: a maze, its idol in
  the middle; south of it a hall with swinging logs, the relic behind vines (a golden
  mask), and the second gate (5 idols) with a stair up onto the fourth terrace. Two more
  platforms rise to the top.
* **The top** (z 15): spike pits either side of the shrine's gate (7 idols); its wardens
  wake once you have three idols. Inside, the altar: stand at it and the crown of vines is
  yours, the journey's end.

Fruit restores 30 health (it is only eaten when you are hurt). Falling a long way hurts.
Herbs and fruit lie about the courtyard and the terraces; the waystones are on the road,
in the great hall, the upper hall, the second terrace, the third floor, the fourth
terrace and behind the temple. ZTOP (open to the sky) is 24 here, above the shrine.

Sound
-----

Vinecrown has sound effects (no music: the temple is quiet but for what moves in it). They
play in fconsole and qconsole, through the games' sound driver (docs/game-sound.md). Each
is panned by where it happens from the way you face; the gates and enemies are heard up to
12 units away, the darts up to 5. A crusher's slam and a timed dart (one thrown every
DARTPERIOD ticks, not set off by a plate) are heard only in the rooms the phase's
HEARCRUSH table lists (HEAR in its file: zones of cells, each with the floor it's on, the
whole part of your height z0 <= z < z1), so they aren't heard through walls or floors.
The ziggurat lists its ground floor's dart corridor, pit room, crusher corridor, the
boulder's lane and the great hall, and its third floor's gallery and the rooms either end;
the lost city lists its dart alley. Darts and spears set off by plates, and falling
stones, are heard anywhere in range.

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
| a ringing ting | a coin |
| a rising arpeggio | the relic |
| a soft bell chord | a waystone keeps your journey |
| a low rumble, then a chord | the way out opens |
| a rushing whoosh rising | a totem saves you |
| a rustle and a rising tone | a herb heals you |
| stone grinding, a dull thunk | a gate sinks, a sealed gate turns you away |
| a boom, a dart's hiss | a crusher slams down, a dart flies |
| a deep rumble | the wardens wake |
| a fanfare | the crown is yours |
| a creak, a crack | a stone or plank is about to go, a plank breaks |
| a thud | a stone lands, a boulder stops |
| a low rumble | a boulder rolls |
| a swish | a log or blade swings past its middle |
| a whoomp, a crackle | a fire catches, burns |
| a hiss, a roar of steam | a vent warns, blows |
| a click | a pressure plate |
| a squelch | mud |
| a scream | you fall into a pit |
| a rustle of leaves | a cover falls in |

| a growl, a roar, a yowl | a jaguar sees you, leaps, dies |
| a squeak, a bite | a bat sees you, bites; it dies with a thin shriek |
| a skitter, a chitter | a cave spider drops, dies |
| chattering, a shriek | a macaque sees you or snatches, dies |
| a war cry, a throw | a masked guardian sees you, throws; it dies with a groan |
| a slurp, a squelch | a leech latches on, dies |
| a snatch | a thief takes your treasure |
| a snort, a squawk, a flutter | a deer bolts, a parrot takes off, lands |
| a bloop | a fish darts off |
| a soft slide | the machete is stood down |
| a moo, a cluck, a croak | a water buffalo, a chicken, a frog |
| a peacock's cry | a peacock |
| a buzz | a hornet swarm |
| an eagle's cry, an egret's croak | an eagle, an egret |
| a flutter | butterflies, moths, dragonflies |
| a hiss, a snap, a groan | a crocodile sees you, bites, dies |
| a chatter, a squeak | the lost city's monkeys, its dusk bats |
| a war cry, a throw, a groan | a native, as the masked guardian |
| the falls near and far, the river | the gorge |
| a drip, a draught, lapping water | the caves (the lapping also at the swamp's causeway and the city's moat) |
| bubbling | swamp gas |
| a hiss, then a roar of fire | a flame jet warns, blows (the lost city) |

The hazards' sounds are heard within a range each, up or down as well as across (a fire's
crackle 6 units, a steam blast 10).


The enemies
-----------

| Enemy    | Health | Damage | |
|----------|--------|--------|-|
| viper    | 2      | 6      | a snake, low and fast |
| creeper  | 3      | 10     | a walking tangle of vines |
| warden   | 6      | 20     | a stone guardian, slow and hard hitting, asleep until enough idols are taken |
| jaguar   | 4      | 12     | a pouncer: it stalks, crouches and leaps at you from 2.5 to 6.5 units away |
| bat      | 1      | 4      | a flier: it circles where it roosts, swoops to bite, then flies up and off |
| cave spider | 3   | 8      | a lurker: it hangs still from the ceiling until you come under it, then drops |
| macaque  | 2      | 3      | a thief: it snatches a treasure and runs; strike it to get the treasure back |
| masked guardian | 4 | 12   | a thrower: it keeps 3.5 to 9 units away and throws spears |
| native   | 6      | 17     | a thrower, the ziggurat's: painted, feathered, with a long spear; about 1.4 times the guardian (faster, quicker to throw, sees 18 units) |
| leech    | 2      | 2      | a clinger: in the water it swims at you, clings on and drains you until struck |
| hornet swarm | 1  | 2      | a flier, the gorge's: it chases and stings as the bat does; one swing scatters it |
| crocodile | 5     | 10     | the swamp's: it floats with only its eyes out of the water, sees 7 units, and hunts three times as fast in the water as on land |

They are solid 3D models, posed: each has 30 poses (eight standing, eight walking, six
striking, reeling, six falling dead, asleep), and the program picks one a frame. A viper
(162 triangles) slithers in waves, rears up like a cobra to strike and flicks its tongue;
a creeper (362) shambles with its arms out, raises both to slash, and crumples face down;
a warden (264) stomps, lifts its fists and brings them down, and falls apart into a heap
of stone blocks. The creatures of stage 3b: a jaguar (576 triangles, spotted, with a long
tail) crouches before it leaps; a bat (172) beats its wings; a cave spider (454) hangs on
a thread, curled, until it drops; a macaque (442) scampers; a masked guardian (408) wears
a carved mask and feathers; a leech (120) ripples. The harmless: a deer (426) with small
antlers lowers its head to graze; a red parrot (190) folds its blue wings and spreads them
to fly; a fish (73) swishes its tail; a cloud of fireflies (144, a dozen glowing specks)
drifts and blinks. The later phases add their own: the village's buffalo, chicken, frog,
carp and butterflies; the jungle's peacock; the gorge's hornet swarm, eagle and egret; the
caves' moths and blind fish; the swamp's crocodile and dragonflies; and the ziggurat's
native, the guardian's build painted and feathered, with a long spear (the lost city's
monkeys and dusk bats wear the macaque's and the bat's models). They turn smoothly to face you while they hunt, glow white when hit, and
are lit by where they stand.

Each one waits until it sees you (a sight line through the level, from its eyes to
yours), then hunts you, walking straight at you and sliding round what is in the way. In
reach, it winds up and strikes; the blow lands only if you are still in reach when it
comes down, so step back. After a strike it pauses before the next. A machete hit
knocks it back and makes it reel; when its health is gone it falls and stays dead.
Enemies that lose sight of you keep hunting for three seconds.

The creatures of stage 3b each behave their own way (the type's behaviour byte, ET_BEH):

* **pouncer** (the jaguar): it walks at you, but between 2.5 and 6.5 units away, on the
  ground and seeing you, it crouches for half a second and leaps, 9 units a second. The
  leap hurts once if it meets you and knocks you along; it then waits two seconds before
  it can leap again. Step aside while it crouches.
* **flier** (the bat): it flies, weaving, at your middle and bites in reach, then flies up
  and away for a while and comes again. Before it sees you it circles where it started.
* **lurker** (the cave spider): it hangs still, curled on its thread, until you come
  within 2.25 units across and below it; then it drops and hunts you as a walker does.
* **thief** (the macaque): it runs in and snatches one treasure (the quota counts one
  less: "A THIEF! IT RUNS OFF WITH YOUR TREASURE"), then runs off a quarter faster than
  it came for five seconds, and rests with its loot, running again if you come within 4
  units. Strike it and it drops the treasure (it comes back to you). With nothing to take
  it bites and runs. A gate that has begun to sink goes on sinking even if a treasure is
  stolen.
* **thrower** (the masked guardian): nearer than 3.5 units it backs off (or strikes, in
  reach); further than 9 it comes closer; between, seeing you, it winds up and throws a
  spear at your middle every 100 ticks or so. A spear flies straight at 10 units a second
  and hurts 12 if it meets you (a native's 17); dodge it, or carry a shield (30%). Up to
  MAXPROJ (4) spears fly at once.
* **clinger** (the leech): it lives in the water. While you are in the water too it swims
  at you; in reach it clings on, in front of you and low ("A LEECH! STRIKE IT TO GET IT
  OFF"), and drains 2 health every 3/4 second until struck. Out of the water it lies
  stranded.

A machete hit makes a thief drop its loot and run, a clinger let go, a lurker drop and a
pouncer's leap end.

The **harmless creatures** (stage 3c) can't be hurt, and they never hurt you:

| Creature | Behaviour | |
|----------|-----------|-|
| deer | wanderer | grazes, ambles to another spot near where it started, and bounds away (snorting) when you come within 4 units |
| parrot | percher | sits still; within 3.5 units it squawks, flies up and away, then glides down ahead and lands somewhere further on |
| fish | shoal | swim round together in the water, and dart off when you swim close |
| fireflies | glow | a cloud of glowing specks, blinking, drifting round where it started; it drifts off when you come close. Lit by its own light |
| water buffalo | wanderer, calm | grazes where it stands, never startled; solid, so you go round it |
| chicken | wanderer | pecks about, and runs off clucking when you come near |
| frog | wanderer | sits on the dikes, and hops away (croaking) when you come near |
| carp | shoal | as the fish, in the village's pond |
| butterflies | glow | a cloud of five, their wings flapping, drifting round where it started (lit as the rest are, not by their own light) |
| peacock | wanderer | the jungle's: fans its train while it grazes |
| eagle | glow | the gorge's: wheels high over it (lit as the rest are) |
| egret | percher | on the gorge's low ledges and in the swamp's shallows |
| glowing moths | glow | the caves': a drifting cloud, lit by its own light |
| cave fish | shoal | blind and white, in the caves' lake |
| dragonflies | glow | over the swamp's water |
| monkey | wanderer | the lost city's: the macaque's model, but it doesn't steal |
| dusk bat | glow | the lost city's: the bat's model, drifting high, harmless |

The type's flags (ET_FLG, the byte at +57): bit 0 glows (lit by its own light), bit 1
solid (you can't walk into it: the program puts you back out by the nearer side), bit 2
calm (a wanderer that never flees).

Swing at one with nothing hostile in reach and you **stand the machete down** instead: the
blade lowers and tips over for a moment, with a soft slide, and "IT MEANS YOU NO HARM".
The machete passes through them, and a totem's blast spares them.

The machete reaches 1.7 units past an enemy's edge, and hits every enemy in that reach
and within 60 degrees either side of straight ahead. The swing also cuts vines in reach.


How it works
------------

### The data and loading

The game is built to have many phases (docs/vinecrown-phases-proposal.md). Today's
ziggurat is phase 7 and the proving ground phase 0. The data is in files in the root
of the VC volume (/VC), and the program loads each with the MLI (OPEN, a READ of its
first 16 bytes, then READs of 32K until the end of the file, then CLOSE). When it starts it loads the common data, the sounds and
the journey's first phase (the first of PHASE1 ... PHASE7 on the volume, today PHASE1);
then each phase as the journey reaches it (one not on the volume is passed over, the next
after it loaded). A load that takes longer than 3 seconds says so: "VINECROWN:
LOADING, PLEASE WAIT" and a dot each 128K on the text screen while the game starts, or
"LOADING" with growing dots on the status bar's message line in the game (at 16 MHz the
start takes about 5 seconds on the 65816, 4 on the 68000: the MLI reads whole blocks
straight into the program's buffer, docs/mli.md).

The data files are **packed** on the volume (make runs vinecrown/vcpack.c on each, into
vinecrown/NAME.vcz; the programs stay as they are). A packed file starts with a 16 byte
header: "VCZ1", the unpacked size, the packed size and GAP (little endian). The program
reads the packed bytes GAP bytes past where the file goes and unpacks them down to there,
in place: GAP is chosen so the bytes written never overtake those not yet read, and the
packer refuses a file whose unpacking would reach past its window. The packed bytes are
sequences as LZ4's blocks are: a token (its high nibble the literals' count, its low the
match's length less 4; 15 in either: more bytes follow, added on, each 255 meaning
another follows), the literals, then a match's offset back (2 bytes) and the bytes copied
from there. Long copies go by the DMA (IO_DMA); a match nearer than its length repeats
itself, so it is copied byte by byte, or by the DMA in pieces no longer than the distance
back. The data packs to about a third (a 6.8MB village to 2.2MB), and unpacking adds
little to a load. A file without the header is loaded as it is.

| File | Loaded at | What |
|------|-----------|------|
| VINECOMMON | $030000 | what every phase shares: the textures but the light map, the enemies' models and poses, their types, the lists drawn before the world (PRELIST: where to draw, the camera, clear) and after it (POSTLIST: the machete, the status bar) |
| VINESND | $2B0000 | the sound effects |
| PHASEn | $400000 | the phase (up to $CFFFFF): its header, the level, its light map, the sky, the foliage, the movers, the enemies, the pickups, the waystones, the tables and the lists |
| SAVE68, SAVE816 | the program | the save (written with CREATE, OPEN, WRITE, CLOSE): the magic "VCSV", its size, then the journey's state as the program keeps it |

The memory from $380000 holds the depth buffer, and the phase window runs from $400000
to $CFFFFF (the rest of the free memory: up to 9MB a phase; the village is 6.8MB and the
jungle 8.8MB unpacked). The program itself, at $20000, must stay below $30000.

The **phase header** is the phase's first 512 bytes, little endian: the magic "VCPH"
(PH_MAGICV), the phase's number and version, then the addresses of its lists (the world,
init, move, enemy and sight lists), the places in them the program writes to (the
player's TRACE, MOVERS, the sky's MATRIX, the enemies' models), its tables and sprites,
then the counts (enemies, pickups, dart throwers, movers, hearing zones, the light grid's
size), the start, the altar, the pool, the water's surface and the other numbers that
differ from phase to phase. Version 2 adds the phase's words (its name, a line about it,
the treasure's name, the messages at the start, on finding one, at the quota), the
waystones' table and sprites, the way out's glow and box, the quota, the treasure there
is, the next phase (0: the journey ends), the treasure's and relic's values, the number
of waystones and the treasure's sound. Version 3 adds the hazards' table, the
particles' table, the plates' table, VOIDZ (the height below which you have fallen into a
pit) and their counts. Version 4 adds PROJTAB, the thrown spears' MATRIX commands (4
longs), and their count. Version 5 (today's) adds the arch's sockets' sprites and their
count (MAXSOCK 8), then (the caves, read straight from the header each frame, not copied)
LIGHTC, the address of the phase's LIGHT command (the lamp goes in it in mode 4), SKYY
(the row from which the sky is drawn; 0 everywhere) and (the swamp) FLOATZ, the height a
crocodile's middle floats at in the water. The texture table follows the
header, at $400200. vinegen.py writes the field offsets (PH_...) into
vinecommon.i and .a. After loading, the program checks the magic and the version, copies
the header into its own variables (ph_world ... ph_nproj; the 68000 turns each number
round to big endian, and the 65816 copies the words into its own bank), and refuses a
phase with more of anything than its tables hold (MAXEN 48 enemies, MAXPICK 64 pickups,
MAXDART 16 dart throwers, MAXMOV 64 movers (the 3D hardware's most), MAXSAVE 8 waystones,
MAXHAZ 100 hazards, MAXPART 320 particles, MAXPLATE 8 plates, MAXPROJ 4 spears).

The **tables** for stage 3:

* **MOVERTAB**, 64 bytes a mover: its kind (0 gate, 1 crusher, 2 platform, 3 vines, 4 a
  falling stone, 5 a boulder, 6 a swing, 7 a collapsing plank, 8 a leaf cover, 9 a rope
  bridge's half rocking, 10 a dead tree toppling: its speed is 1 / its rate), the idols
  it needs, its first wait, its MATRIX command's address, its low, high and starting z,
  where it is, its trigger (x, y, radius), its half size, its path or arm, its speed, its
  spin or amplitude, its way (the byte at +56; a gate's: 0 it sinks to its low, 1 it lifts
  to its high, as the village gate's bar), its damage, its delay and its rate. Boulders and swings are
  built round (0, 0, 0), and the program writes their whole MATRIX each frame.
* **HAZARDS**, 32 bytes each: the kind (0 fire, 1 vent, 2 current, 3 thorns, 4 swept: its landing x, y as 8.8 in a, b, z
  its height; 5 a sound from a place: a its near effect, b its period (ticks), c its far
  effect plus 1, rx its range, ry the near effect's), flags
  (fire: 1 lit when you come near, 2 catches, 4 burns out, 8 swamp gas; vent: 1 a flame
  jet, its particles flame and its blast SFX_IGNITE), damage, where it is, its size (radius and height, or
  half widths) and three numbers that depend on the kind (a fire's trigger and its flame's
  MATRIX; a vent's period, blast and start; a current's drift a tick; the thorns' height).
* **PTAB**, 24 bytes a particle: its sprite, its hazard, its rate and offset through the
  cycle, its lowest z and how far it rises. Embers rise from fires while they burn, steam
  from vents (low while one hisses, high in the blast).
* **PLATES**, 24 bytes each: x0, x1, y0, y1 and the plate's top. A dart's byte 14 is its
  way (0 -y, 1 +y, 2 +x, 3 -x; +$80 a spear) and byte 15 its plate (0: thrown every
  DARTPERIOD ticks).

Each phase is a Python file that vinegen.py reads (village.py, jungle.py, gorge.py,
caves.py, swamp.py, city.py, ziggurat.py and proving.py):
its words, quota and values, its level, movers, enemies, pickups (kind 0 fruit, 1
treasure, 2 the relic, 3 a totem, 4 a herb, 5 the lantern, 6 the torch, 7 a shield), waystones, the way
out and its foliage. A phase can also give: WATERSHOW (where its water is drawn, if not at
WATERZ), MURK (darker under the water), FLOATZ (crocodiles), TRUNKS (its own trees'
collision: x, y, z, half width), build_foliage (its own models), PH_RTEX (its relic's sprite), SHALLOWS (boxes of shallow
water drawn over wading floors), BANANAS, BAMBOO and TAROS (more plants; the jungle's
TREEFERNS, HELICONIAS, BROMELIADS, LIANAS, ROOTS and FALLEN trunks, slippery or not), DMZ
and DMZPATHS (the jungle round it), SOCKETS (the arch's), SKYTEX (its sky's texture),
SKYZIG (a far ziggurat on the horizon: its direction, width and height), and OCC
(occluder boxes: the walls and roofs that shade the light map but aren't level cells). `vinegen.py . file
--common` also writes vinecommon (the textures, models and lists every phase shares);
without --common it checks that vinecommon.bin is the same as it would make. A frame runs
three lists in a row: PRELIST, the phase's world list and POSTLIST. Hardware state (the
target, the camera, the light) carries from one list to the next.

### What is in the data

vinesnd.py builds vinesnd.bin, the 80 sound effects (at $2B0000; the lost city's: the flame jets' hiss and roar, the steam's hiss and the fire's ignition played at 80% (an effect can share another's samples); a jaguar's growl is built as a big cat's: slow, uneven slaps of the vocal folds ringing low formants, in two surges; the swamp's: gas
bubbling, a crocodile's snap; the caves': a drip, a
draught, the lake lapping; the gorge's: a buzz, an
eagle's cry, an egret's croak, the falls near and far, the river; the splash is two paddle strokes), with sndlib.py
(docs/game-sound.md). The vcsounds directory holds the effects as WAV files, named by number
and use, to listen to; the build doesn't use them. vinegen.py builds vinecommon.bin, vinephase7.bin, vinephase0.bin,
vinephase1.bin, vinephase2.bin, vinephase3.bin, vinephase4.bin, vinephase5.bin and
vinephase6.bin. The common data may now run to $2B0000.
Between them they hold:

* 150 textures (16 bit; a native's painted skin and the shield; the lost city's add cobbles, its sandstone walls, the king's mask,
  the jade necklace, the dusk sky and the far ziggurat's stone; the swamp's add silt, murk, a crocodile's hide and belly, a
  dragonfly's wing and body, reeds, a lily pad, a lotus petal, dead wood, the lotus seal
  and the lotus crown; the caves' add cave rock, floor and roof, a crystal, a glowing
  mushroom's cap, oil, a cave fish, a moth's wing, the gemstones and the crystal skull;
  the water and the wet rock have 8 frames each, swapped by the programs; the gorge's add the sun stone, the sun disk, layered rock and wet rock; the jungle's add forest floor, dry grass, jade, the bracelet,
  the sockets, heliconia, bracts, bromeliads, a peacock's blue and train, and moss): mud, thorns, a flame, metal, planks, a spear, stone, brick, floor and carved tiles, grass, cliff, water, the
  sky (clouds over a treeline of rounded crowns), vines, bark, a palm's trunk, leaves, a
  fern's and a palm's fronds, a tree's crown, the sprites (torches, fruit, the
  idols, coins, the relic, a totem, a herb, a waystone, the way out's glow, a dart,
  spikes), the enemies' skins (scales, vine bark, leaves, carved stone, glowing eyes, a
  tongue; a jaguar's spotted fur, a bat's fur and wings, a spider's, a macaque's fur and
  face, a guardian's skin, cloth, mask and feathers, a leech's back and mouth, red eyes, a
  web thread; a deer's fur and white, a parrot's red and blue feathers and beak, a fish's
  scales; the village's: a buffalo's hide and horn, a hen's feathers and comb, a frog's
  back and belly, a carp's scales, a butterfly's wings), the village's thatch, roof tiles,
  boards, dirt, crates, banana leaves, taro, bamboo and its leaves, a banana stem, the
  Buddha and the lantern, the machete, the status bar's heart, bar and pack slot, and a
  phase's light map, 1024 wide and as tall as it needs (more than one 1024 x 1024 atlas
  if it needs more: each triangle names its own);
* the sky: a dome 120 units across, 16 sides and 9 rings from below the horizon to the
  top, moved with you each frame so that it is always round you (a phase can give it its
  own texture, SKYTEX, and a far ziggurat, SKYZIG; the caves draw it only from SKYY);
* the trees, palms and ferns: solid models standing in the level. A jungle tree has a leaning trunk flaring at its roots, roots,
  three branches and a crown of leafy lumps with leaves sticking out of it; a coconut
  palm a tall, ringed trunk bowing as it leans, a crown of long fronds folded in a V with
  their leaflets hanging down, and coconuts; a fern arching fronds. Each is made from its
  own seed, so no two are the same. They are lit by Gouraud shading, the light baked at
  each vertex as the level's is (the sun, the sky, the torches, the level's shadows),
  the trunks darker under their crowns. The trunks collide. A phase's foliage is drawn in
  groups of up to 65535 vertices (a TRIANGLES entry's vertex numbers are 16 bits), each
  group's VERTICES command over its part of FOLVERTS; the DMZ's trees are cheap ones (a
  trunk and two lumps of leaves, or a palm's few fronds);
* the torches' mounts: the generator moves each torch to 0.3 off the nearest wall within
  a unit (measured at its handle's height) and draws it a wooden handle held by an iron
  arm, a brace and a wall plate; a torch with no wall that near stands on an iron pole
  with a foot. The torch's light is baked where it ends up. (`TORCHES=1 vinegen.py ...`
  prints where each went.)
* the enemies' models, made by vinemodels.py: jointed parts (tubes, boxes, lumps,
  leaves) posed by angles at their joints. Every pose's vertices are stored (POSEVERTS,
  POSEADDR), so a frame only points an enemy's VERTICES at the pose wanted. Each
  triangle has its own light from its normal (LBASE0-2); LMUL scales it by the light
  grid's level, or makes it a white flash;
* the level: a map of cells (100 x 116 for the ziggurat with its DMZ, up to 132 x 140
  for the jungle), each with open intervals of height. The generator turns them into
  merged floors, ceilings and walls, light mapped (4 texels a unit). The light is baked
  by ray marches through the cells: the sun, the sky's light, and the torches. A level's triangles are split into TRIANGLES commands of
  up to 1000 (a command's length is 16 bits): the village's level is several;
* the movers (up to 64 a phase: gates, vine curtains, crushers, platforms, stones,
  planks, boulders, swings, bridges, trees), each with its own MATRIX, named to MOVERS so that they collide where they are
  drawn;
* a light grid (half a unit apart) to light the sprites, the movers and the enemies where they are;
* the thrown spear: one model in the common data (SPEARV, SPEART), drawn up to four times
  in a phase's world list, each with its own MATRIX (PROJTAB);
* tables: the enemy types (64 bytes each: the behaviour at +56, the flags at +57, the first pose's number
  in POSEADDR as a word at +58, since 29 types of 30 poses overflow +44's byte), the
  enemies, the pickups, the dart throwers, the movers;
* the command lists: the init list (COLLIDEMESH), the world list (the sky dome, the
  level, the movers, the trees, palms and ferns, each enemy's MATRIX, VERTICES and
  TRIANGLES, the sprites, the water), PRELIST and POSTLIST (the machete as two
  SCREENTRIS triangles, the status bar), the move list (MOVERS and the player's TRACE in move mode), and the
  enemy and sight lists (a TRACE an enemy each).

Each frame the program:

1. reads the time since the last frame from IO_TICKS, the keys from IO_KEYMAP and the
   mouse button from the mouse queue;
2. with mouse look on, turns and looks by the mouse's motion;
3. moves the gates (sinking, or lifting, once enough idols are found), the crushers and the
   platforms; a crusher or platform coming down on you goes back up (a crusher hurts
   first); drops the stones and planks, rolls the boulders and swings the logs; then runs
   the hazards: the fires (their flames flicker, their MATRIX scaled each frame), the
   vents, the currents, the thorns, the particles, the plates, the mud and the safe
   place;
4. moves you, as in Mesh3D: gravity, jumping, swimming, wading, riding a platform, a
   TRACE that slides along walls and climbs steps; landing too fast hurts; then puts you
   back out of a solid creature;
5. hurts you on spikes; lights the waystones and saves at a new one; uses what is in the
   pack; checks for the way out (with the quota found);
6. swings the machete: at the swing's middle it tests each enemy (distance and angle)
   and each vine curtain;
7. runs the enemies: wakes the sleeping ones when enough idols are taken, runs the sight
   list (a ray from each enemy to you), decides what each does, runs the enemy list (a
   TRACE in move mode each, so they slide round walls and climb steps), then sets each
   one's model (ENMODEL gives its commands): the MATRIX from where its feet are and the
   way it faces, the VERTICES from its pose, and, when the light where it stands
   changes, its triangles' light; then moves the thrown spears, hurts you with one that
   meets you, and points each spear's MATRIX the way it flies (or hides it);
8. picks up fruit, treasure, the relic, totems and herbs in reach, and moves the darts;
   (the sounds are started where they happen, by sfx_play)
9. puts the camera, the machete's corners and the health bar into the lists, runs
   PRELIST, the world list and POSTLIST, draws the messages, and flips the page.

The hardware draws everything and does all the collision, so the program's own work in a
frame is small, whatever is on the screen.
