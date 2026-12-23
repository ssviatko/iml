Vinecrown: the journey (a proposal)
==================================

This proposal grows Vinecrown from one level into a journey of seven phases. Each phase
is a place on the way to the ziggurat, more dangerous than the one before: more and
fiercer creatures, and more traps and natural dangers (pits, punji sticks, booby traps, falling rocks, fire). In
each you gather a quota of treasure (gold coins, talismans, gems and so on) to open the
way to the next. The ziggurat, as it is now, becomes the last phase: the final test. It will be
made harder later, with a guardian of its own at the shrine.

**Status:** phases 1-7 built (and phase 0, the proving ground); the ziggurat's guardian
at the shrine is not. docs/vinecrown.md describes the game as it is. Kept as written.


The journey
-----------

| # | Phase | Danger | Gather | To open | Leads to |
|---|-------|--------|--------|---------|----------|
| 1 | The Abandoned Village | low | gold coins: 12 of 16 | the village gate | the jungle path |
| 2 | The Deep Jungle | moderate | jade talismans: 5 of 7 | the stone arch | the gorge's rim |
| 3 | The Waterfall Gorge (new) | moderate to high | sun stones: 6 of 8 | the way behind the falls | the caves |
| 4 | The Caves | high | gemstones: 8 of 12 | the shaft to daylight | the swamp |
| 5 | The Swamp | high | lotus seals: 6 of 8 | the old causeway | the lost city |
| 6 | The Lost City (new) | very high | kings' masks: 7 of 9 | the great gate | the ziggurat |
| 7 | The Ziggurat | very high (harder later) | jade idols: 7 (built: rewritten, 4x the courtyard, 5 tiers) | the shrine | the crown of vines |

Phases 3 and 6 are this proposal's own choices. The gorge adds height (ledges, rope
bridges, a river below), and its waterfall hides the caves' mouth, so phases 3 and 4
join up. The lost city is the ruined outskirts of the ziggurat's old kingdom, so the
journey arrives at the temple through what is left of its world.

- Editors note: The additional phases should have a diversity of foliage, not just trees, coconut trees, and ferns.
We need to have those plus at least 15-20 different other plants/types of foliage throughout the phases.


Rules every phase shares
------------------------

* **The quota.** Each phase hides more treasure than it asks for, for example 12 coins
  needed of 16 hidden. Some are in plain sight, some take a climb or a swim, and one or
  two are well hidden (behind a vine curtain, under water, on a roof). The status bar
  shows the count against the quota: "COINS 7/12".
* **The way out.** Each phase ends at a marked exit (a gate, an arch, a passage). It stays
  shut until the quota is met. Then a sound plays, the message "THE WAY IS OPEN" shows,
  and the exit lights up. Walk into it to finish the phase.
* **Extra treasure.** Anything gathered beyond the quota adds to a treasure score. Each
  phase also has one **relic**, a special hidden piece worth a lot. The score and relics
  show at the end of each phase and on the final screen.
* **Between phases.** An intermission screen shows the next phase's name and a line about
  it, and the phase you finished: treasure found, relic or not, time taken. The next
  phase loads behind it.
* **Health.** Your health carries from phase to phase, with 25 restored at the start of
  each (up to the most). Fruit grows in every phase, but it gets scarcer as you go.
* **Dying.** You restart the phase you are in, with its treasure and enemies reset and
  your health full. The title screen offers "continue" from the furthest phase reached
  this session, so a long journey isn't lost to one bad jump.
* **The machete** is the only weapon, as now.
  - editors note: Add antique pistols, they hold 6 shots and do the damage of 2 machete hits. they can be found in TBD
  places around the scenarios.
  - Add a crossbow (found along the way) which does 2 machete hits worth of damage
  - Arrows for crossbow (rare find, placed along the way)
  - Flaming arrows, must light them with a torch (both items found along the way), does 3 machete hits damage
  - Open to suggestions for other jungle-themed weapon types
  - Inventory capable of holding these items, ability to switch weapon in dominant hand, light sources in offhand
  - "Use" items in inventory (arrows, medicines, etc)

Nothing in this proposal changes the ziggurat's own play. It becomes phase 7, still
needing its three idols, and is reached only by the journey (or straight from a debug
phase select while the phases are being built).


The creatures
-------------

Every phase has its own creatures. Some hunt you, some get in the way, and some are only
there to make the place feel alive. All of them are posed 3D models like the vipers,
creepers and wardens: stored poses, picked each frame. They differ in how they behave:

| Behaviour | What it does | Creatures |
|-----------|--------------|-----------|
| walker | waits, sees you, hunts, strikes (as now) | viper, creeper, warden, jaguar, spider, guardian |
| pouncer | stalks closer, then leaps a long way at you | jaguar |
| flier | flies about, swoops at you, ignores the floor | bat, hornet swarm |
| lurker | hides until you are near: under water, on a ceiling | crocodile, cave spider |
| thief | runs in, steals a treasure, runs off; strike it to get it back | macaque |
| thrower | keeps its distance and throws spears | masked guardian |
| clinger | latches on in deep water and drains health until struck | leech |
| wanderer (harmless) | ambles about, flees when you come near | water buffalo, deer, peacock, frogs |
| percher (harmless) | sits, flies off when you come near, lands again further on | birds, egrets, butterflies |
| shoal (harmless) | swims in a loose group | fish |
| glow (harmless) | drifts in small clouds of light | fireflies, glowing moths |

Harmless creatures can't be hurt: the machete passes through them and they run or fly
off. Some of them are also **clues**:

* egrets wade only where the water is shallow;
* fireflies gather along the caves' right way;
* birds burst out of the trees when a jaguar is near.

The creatures, phase by phase:

| Phase | Hostile | Harmless |
|-------|---------|----------|
| 1 Village | macaques (thieves), vipers in the paddies | water buffalo, chickens, butterflies, frogs, carp in the pond |
| 2 Jungle | vipers, creepers, a jaguar | parrots, a deer, butterflies, a peacock |
| 3 Gorge | hornet swarms, vipers on the ledges, creepers | eagles circling, fish in the pools, egrets |
| 4 Caves | bats, cave spiders, creepers | glowing moths, blind white fish in the lake, fireflies |
| 5 Swamp | crocodiles, leeches, vipers, creepers | egrets, frogs, dragonflies, fireflies |
| 6 Lost City | masked guardians, wardens, vipers, a jaguar | monkeys on the ruins, bats at dusk, butterflies |
| 7 Ziggurat | vipers, creepers, wardens (as now) | (none yet) |


The hazards
-----------

Creatures aren't the only danger. Every phase also has things that hurt you on their own,
and there are more of them, and worse, as the journey goes on:

| Hazard | What it does | How it would work |
|--------|--------------|-------------------|
| bottomless pit | a fall into darkness: you lose a chunk of health and come back at the last safe place (a checkpoint the game keeps as you go) | the player's height falls below the phase's floor of the world |
| long fall | hurts by its height, as landing too hard does now | as now |
| falling objects | coconuts, rocks, stalactites, logs, roof beams, rubble; a shadow or a creak, then the drop | movers set off by where you are, like the crushers but falling once |
| rockslide | a run of rocks down a slope or a ledge, to dodge or outrun | a few falling movers in a row, with sound |
| rolling boulder | rolls down a passage at you; get out of its way | a mover that travels along a path, and hurts and pushes on touch |
| swinging log or blade | swings across a path on a rope or a chain; time your crossing | a mover that turns about a pivot (its MATRIX rotated each frame) |
| collapsing floor or plank | gives way a moment after you step on it | as the crushers' movers, dropping away |
| fire | burning huts, torches knocked into straw, braziers, burning oil, flame jets in walls, swamp gas igniting | a flickering flame (sprites or particles) that lights its surroundings; standing in it hurts each tick |
| hot vents and geysers | blasts of steam that hurt and throw you up | timed, like the darts; a push upward |
| spikes and stake pits | as the shrine's spikes, but hidden under leaves or in pits | as now, sometimes hidden |
| darts and spears from walls | traps on pressure plates | as the darts now, set off by plates |
| quicksand and sinking mud | slowly pulls you down; get out before it covers you | a floor that lowers the player while they stand on it |
| current | a river or underground stream that sweeps you along | a push in the water each tick |
| thorns | hurt on touch | a hurting surface byte in the collision mesh |

Fire is new to the hardware's use here. A flame is an animated sprite (or a few
particles) with draw flag 64, so it is fully bright, plus a damage zone. Fires near the
level can also be baked into its light maps like the torches. Everything else is built
from the movers, the TRACE results and the surface bytes the game already has.

| Phase | Its hazards (besides water and creatures) |
|-------|-------------------------------------------|
| 1 Village | rotten planks, falling roof tiles and coconuts, a smouldering hut that flares up, a dry well to fall into |
| 2 Jungle | thorns, falling branches and coconuts, a swinging log trap left by hunters, hidden stake pits, a fire spreading through dry grass in one clearing |
| 3 Gorge | bottomless drops off the ledges, swaying bridges with falling planks, rockslides, falling rocks, the river's current |
| 4 Caves | bottomless pits, falling stalactites, a rolling boulder, collapsing floors, steam vents, a pool of burning oil |
| 5 Swamp | sinking mud, swamp gas that bursts into flame, falling dead trees, collapsing boardwalks |
| 6 Lost City | dart and spear walls, flame jets, spike pits, swinging blades, collapsing ruins, falling masonry, a bottomless chasm across a broken street |
| 7 Ziggurat | as now: darts, crushers, spikes, the platforms' drops (more later) |

- editors note: The title screen will give the player the option to select which phase to start at. This may or may
not be removed at my discretion when the game is finished but it is necessary now for debug purposes.

Phase 1: The Abandoned Village
------------------------------

**Danger: low.** It teaches the controls: wading, climbing, jumping, the machete.

A stilt-house village at the jungle's edge, left long ago and taken back by the green.
Houses on stilts with ladders and ramps up to their porches, roofs fallen in, rice
paddies gone to marsh, a pond, a well, a little shrine, palms and banana plants
everywhere. There are no people; the jungle has moved in.

* **Gather:** 12 of 16 gold coins. They are in the houses, under them between the
  stilts, on a roof reached by stacked crates, around the shrine, and at the bottom of
  the dry well. The relic is a gold buddha-shaped figure in the headman's house, behind a
  vine curtain.
* **Hazards:** shallow paddies (knee-deep: they slow you), rotten porch planks that drop
  away, a broken bridge over the pond, roof tiles and coconuts that fall as you pass
  under, a smouldering hut that bursts into flame when you go near, and the well, a long
  drop.
* **Hostile:** macaques. They run in and grab a coin from your count, then run for the
  trees; strike one to make it drop the coin. Two or three vipers lie in the paddies.
* **Harmless:** a water buffalo grazing (it blocks a lane until you go round), chickens,
  frogs that hop off as you pass, carp in the pond, butterflies.
* **Way out:** the village gate at the jungle path; its bar lifts when the quota is met.

- editor's note: Player should be able to find a hidden lantern here somewhere that can
be used in dark areas of the game to avoid pits and hazards.

Phase 2: The Deep Jungle
------------------------

**Danger: moderate.** The first real fight, and the first time it is easy to get lost.

Dense jungle: the 3D trees and palms close together, giant ferns, hanging lianas, fallen
trunks to climb over, a winding stream, old stone shrines half swallowed by roots. Thick
undergrowth (impassable, a wall of leaves) makes a maze of paths and clearings. Light
falls in patches through the canopy.

* **Gather:** 5 of 7 jade talismans, each on a little stone shrine. One is in a hollow
  tree, one on the far side of the stream. The relic is a jade bracelet on a fallen
  idol's wrist, deep in a thicket cut open with the machete.
* **Hazards:**
  * thorn thickets that hurt on touch;
  * the stream's deep pools (swimming) and slippery logs;
  * falling branches and coconuts;
  * an old hunters' trap: a log that swings down across a path;
  * stake pits hidden under leaves;
  * a clearing of dry grass where a fire spreads toward you.
* **Hostile:** vipers, creepers, and one jaguar: it stalks you unseen, then leaps from
  several units away. Birds bursting from the canopy and its growl give it away.
* **Harmless:** parrots, a deer that bounds off, a peacock, butterflies.
* **Way out:** a carved stone arch; its five sockets glow as talismans are found.


Phase 3: The Waterfall Gorge
----------------------------

**Danger: moderate to high.** A test of footing more than fighting.

A deep river gorge. Narrow ledges along its walls, rope bridges across, a fast river far
below, mist rising (fog, white), and a great waterfall at the gorge's end.

* **Gather:** 6 of 8 sun stones, carved stone disks on the ledges. Some take a jump
  across a gap, one is on a pillar in the river, one behind a curtain of vines. The
  relic is a golden sun disk on the highest ledge.
* **Hazards:**
  * bottomless drops off the high ledges, into the mist;
  * rope bridges that sway, with planks that fall away once stepped on;
  * rockslides down the gorge's walls, and falling rocks set off as you pass;
  * the river: fall in and the current sweeps you downstream to the last landing, hurt
    but alive.
* **Hostile:** hornet swarms (a cloud of tiny fliers, small stings, best outrun),
  vipers on the ledges, creepers.
* **Harmless:** eagles circling overhead, fish in the pools, egrets on the rocks.
* **Way out:** a ledge path behind the waterfall, into the dark.

- Editors note: Phase 3 should offer the player the ability to find a portable light source like a torch to
be used in phase 4

### The gorge: build plan

Written before building, so it can be built in steps across sessions. gorge.py, phase 3,
in the shape every phase now has ("Every phase's shape").

**The map.** A gorge running south to north, 72 cells across by 156 long inside its DMZ
(about the jungle's area, 100 x 184 in all). The DMZ here is the gorge's own rock: the
walls rise to the rim (z 0), with jungle on the rim beyond (dmz_build's banks and cheap
trees on top). The river runs down the middle at z -14 (water surface; its bed -17), the
ledges lie between -12 and -1 on both walls, and the waterfall drops from the rim at the
north end into a pool. Side ravines off the gorge have no river: their floor is below
VOIDZ (-30), the bottomless drops into the mist.
* **Way in:** a path along the rim from the jungle (the DMZ path, at z 0), then switchback
  ledges down the east wall. You start on the rim path.
* **Way out:** a ledge behind the waterfall into a dark cleft. The cleft is the exit
  path through the DMZ (a tunnel: cells with a ceiling), and the phase ends at its end.
  The gate: a slab across the cleft that sinks when 6 sun stones are found (mover kind
  0, as the jungle's arch).
* **Sightlines:** most of the gorge can be seen from the rim and the high ledges, so the
  foliage budget matters more here: about 100k foliage triangles, mostly on the rim and
  in pockets on the ledges.

**Rewards** (the same counts the proposal gives, spread along the whole gorge): 8 sun
stones (quota 6): one across a jump between ledges, one on a pillar in the river, one
behind a curtain of vines, one in each side ravine's far end (two), one under a bridge
(reached from a lower ledge), two on the switchbacks' far ends. The relic, the golden sun
disk, on the highest ledge (a climb up broken steps from a bridge's west end). A totem,
herbs and fruit as usual; 6 waystones (one on the rim, one on each major landing).
**The torch** (editor's note): pickup kind 6, kept in the pack like the lantern, found
in a hermit's niche on a ledge. Its light comes with the caves (phase 4), where it and
the lantern are the light you carry (the torch brighter, the lantern lasting).

**What it reuses** (no program changes):
* falling rocks: mover kind 4 (falling stones), set off as you pass;
* rockslides: kind 5 (boulders) rolling down chutes in the walls, several in a row;
* bridge planks that fall away: kind 7 (collapsing planks);
* the river's pull: hazard kind 2 (currents) along its length;
* the drops: VOIDZ (the scream and the return to the last safe place);
* vine curtains (kind 3), thorns on the rim, waystones, the arch-style gate;
* the mist: LIGHT mode 1 with a white fog colour (the hardware has it; vinegen's light
  command takes a fog colour from the phase, FOG = (mode, start, colour), a few lines);
* vipers, creepers, fish (shoal), the percher (egrets), the flier (bats' code for hornets
  as a start).

**What is new** (both programs, each tested on both):
1. **Swept downstream** (hazard kind 4, a sweep box): falling into the river anywhere
   inside one carries you to its landing (x, y, z in the hazard's numbers) with a splash,
   10 damage and a message ("THE RIVER SWEEPS YOU DOWNSTREAM"). Five or six boxes along
   the river, each with the landing just below it. Small: a test of the box and a jump.
2. **Swaying bridges** (mover kind 9, sway): a mover that rocks about its long axis (its
   MATRIX turned by a sine, as a swing's but a few degrees), carrying the player standing
   on it as platforms do. The deck's planks that fall are kind 7 movers placed in the
   bridge's line, not on the swaying part, so the two kinds don't have to be combined:
   the bridge sways at its ends, and its middle stretch has the loose planks.
3. **Hornet swarm** (enemy type 19, behaviour 11): a cloud of 8-12 tiny fliers drawn as
   one model with several bodies (vinemodels: a rig of small parts orbiting the
   middle), chasing at a flier's speed, stinging for 2 every half second while you are
   in it, giving up past a distance (best outrun). Hit points 1: a swing scatters it.
4. **Eagles** (type 20, behaviour 12, circler, calm): a big bird circling high over the
   gorge on a path round a point (no collision, harmless).
5. **Egrets** (type 21): the percher's behaviour with a new model (white, long legs).
6. **Torch** pickup kind 6 (kept, no effect until the caves).
7. **Sounds:** the waterfall's roar (heard in a sphere round the falls, louder near),
   the river, rope creak, a rockslide's rumble, hornets' buzz, an eagle's cry, an egret's
   croak (about 7 effects).
8. **Textures:** layered cliff rock, wet rock, rope, the sun stone, the sun disk, the
   torch, hornet, eagle and egret skins, falling water (an animated or scrolling texture
   for the falls: two textures swapped by the program each few frames, or the falls as
   a mover moved down and back, the cheaper way), spray (about 12).

**Build steps** (each ends with both programs building and a test run on both):
1. gorge.py's layout with what it reuses: the walls, ledges, river, ravines, the rim and
   DMZ, the paths, bridges as plain decks, the falling rocks, rockslides and planks,
   currents, the rewards, the waystones, the gate. Test: walk in, the gate, the exit
   (phase 3 then loads phase 7 until the caves exist), a drop, a current.
   *Done 2026-12-19:* gorge.py (100 x 184 with its DMZ; six tiers from the river bed at
   -17 to the rim at 0, ramps between them, stretches broken off or walled up; four
   bridges at -9 with three loose planks each; two ravines with a pillar out over loose
   planks; a pillar in the river reached by stones; the niche behind vines; the spire with
   the relic; the falls as a sheet you pass through (vinegen's new FALLS: drawn as the
   water is, not in the collision mesh); the cleft behind them, its slab needing 6).
   Tested on both: the gate blocks at 0 and opens at 6, the exit ends the phase (phase 7
   loads), a loose plank drops you in the river and the current carries you south, a
   ravine costs 25 and puts you back. The rockslides roll along the rim for now.
2. Fog: FOG in the phase file, the light command. Test the look at the rim and the river.
   *Done 2026-12-19:* FOG = (color, falloff, mode) in a phase file (vinegen's light
   command). Mode 1 can't make a pale mist: it fades by one level, the light map's and the
   depth's together, so pale fog washes out every shadow. The 3D hardware got LIGHT mode 3
   (g3d.c, docs/3d.md): the shade toward black by the level, then toward the fog by the
   depth alone. The gorge: FOG = ($0BCD, 2.6, 3). Seen on both.
3. Swept downstream (kind 4). Test a fall into each stretch.
   *Done 2026-12-19:* hazard kind 4 ('sweep': box x, y, rx, ry; landing lx, ly as 8.8 at
   +24/+26, z its height) in both programs: in the water in its box, you are put at the
   landing (the safe place too) with a splash, 10 damage and "THE RIVER SWEEPS YOU
   DOWNSTREAM". Six stretches; each lands on the low ledge at its south end, east and west
   by turns (the currents are gone). Tested: through a bridge's planks (both CPUs) and the
   falls' stretch.
4. Swaying bridges (kind 9). Test standing on one, and the loose planks.
   *Done 2026-12-19:* mover kind 9 rocks its picture about the deck's length (the swing's
   matrix, no blow); the deck you stand on is a still copy not drawn (quad kind 'hidden',
   in the collision mesh only). Seen rocking and stood on, both CPUs.
5. The creatures: hornets, eagles, egrets (models, types, behaviours), placed. Test each.
   *Done 2026-12-19,* with behaviours the programs had: hornets (19) the bat's flight,
   eagles (20) the fireflies' drifting at their height, egrets (21) the parrot's perching.
   Their models made the common data run past $200000: the sounds moved to $240000.
6. Sounds and textures, the torch.
   *Done 2026-12-19:* the torch (pickup kind 6, both CPUs), the sun stone and sun disk
   sprites, the buzz, the eagle's cry, the egret's croak; then the sounds from places
   (hazard kind 5: the falls' roar near and far, the ropes' creak, the river), layered and
   wet rock, thorns on the rim. Found on the way: a creature below z -10 counted as fallen
   out of the world (now the phase's VOIDZ), so the gorge's egrets, fish and low parrots
   had vanished; and a thorn bush in the jungle thicket's doorway kept everyone from the
   relic (the way in is kept clear now). Tested on both: the relic reached, a swarm cut
   down, the egrets and fish there, the slippery log.
   Then, from play: the ledges didn't join (random broken-off and walled-up stretches cut
   them, and ramps as wide as their ledge walled it off); now no breaks, ramps two cells
   wide on the inner edge, and a search over the cells shows every ledge reaches the rim
   and the start, both sides. The river pillar's stones rise to it; things placed against
   a wall are nudged off it (a creeper had started in the rock); the boulders' lumps are
   shared at each corner (they had cracks) and plain rock.
7. Balance, the docs (docs/vinecrown.md: "The waterfall gorge"), the proposal's notes.
   *Done 2026-12-19* (the docs); balance: by playing.

**Budgets:** creatures about 40 (6 hornet swarms, 10 vipers, 6 creepers, 4 eagles, 8
fish, 6 egrets); movers under 64 (gate, ~10 falling rocks, ~12 boulders in 4 chutes,
~12 planks, ~6 bridges, vines); hazards under 100 (currents, sweeps, thorns). The phase
should stay under the 9MB window unpacked (expect 6-8MB).

Phase 4: The Caves
------------------

**Danger: high.** Fear of the dark.

Behind the falls, a cave system: twisting passages, a great cavern with an underground
lake, crystal grottoes, pits. It is dark, so you see only what is near (fog, black, with
a steep falloff), plus whatever gives light: torches left by someone long ago, glowing
crystals and mushrooms.

* **Gather:** 8 of 12 gemstones (rubies, sapphires, emeralds). They are hidden in side
  passages and alcoves, under the lake's shallows, on a crystal ledge, and one through a
  secret passage. The relic is a crystal skull in the deepest grotto.
* **Hazards:**
  * bottomless pits in the dark;
  * falling stalactites, set off as you pass;
  * a boulder that rolls down a sloping passage at you;
  * collapsing floors;
  * steam vents;
  * a pool of burning oil that lights a grotto and blocks a way;
  * the cold lake.
* **Hostile:** bats (erratic fliers in flocks, hard to hit), cave spiders that drop from
  the ceiling, creepers in the dark.
* **Harmless:** glowing moths, blind white fish in the lake, fireflies gathered along the
  right way out.
* **Way out:** a long climb up a shaft to daylight, coming out in the swamp.

- Editor's note: Phase 4 should be playable but extremely difficult without a light source. A light source should
make navigating bottomless pits and other hazards easier but still difficult.

*Built 2026-12-21* (caves.py, phase 4; docs/vinecrown.md, "The caves"). The dark is LIGHT
mode 4, new in the hardware: a lamp at the eye, its light and reach set by the program
each frame, so the lantern (7 units, lasting) and the torch (11, flickering by the
hardware's random byte, 4 minutes) light what is near; press the item's number to light
or put out. All the gather places, the hazards and the creatures above are in, with
existing behaviours: the bat's flight, the lurker for the spiders, fireflies' glow for
the new glowing moths (22), the shoal for the new blind fish (23); falling stalactites
are kind 4 movers, the boulder kind 5, the slabs kind 7, the burning oil a fire that
never goes out, the cold lake hazard kind 6 (3 health a second in it). Its own sounds:
drips, a draught down the shaft, the lake lapping. A journey begun at the caves from the
title starts with the lantern and a fresh torch. Reachability checked
from the start and back from the deepest grotto, the lake and the slabs' alcove (raised,
so its fallen slabs never strand you). Its way out now leads to the swamp. Memory: the sounds moved to $260000 and the depth buffer to $330000, and the
phase header grew to 512 bytes.

Phase 5: The Swamp
------------------

**Danger: high.** The water is the enemy.

A mangrove swamp under a grey-green mist: arching roots, dead trees, reed beds, sunken
boardwalks, and water of every depth. Murkier water is deeper:

| Water | Effect |
|-------|--------|
| a hummock, a root, a boardwalk | dry |
| ankle-deep | none |
| knee-deep | 25% slower |
| waist-deep | half speed, no jumping |
| deep | swimming: slow, the machete only at the surface, leeches |

Finding a way through means reading the water (and the egrets), the boardwalks and the
roots.

* **Gather:** 6 of 8 lotus seals, bronze medallions on islands, on sunken boardwalks and
  on the swamp floor. The relic is a lotus crown in a drowned shrine.
* **Hazards:**
  * the depths themselves;
  * sinking mud that pulls you down slowly;
  * pockets of swamp gas that burst into flame;
  * dead trees that topple across the water;
  * boardwalk planks that give way.
* **Hostile:**
  * crocodiles: only eyes and a ripple until they lunge, fast in the water, slow on land;
  * leeches in deep water: they cling and drain until struck off;
  * vipers on the roots, creepers in the reeds.
* **Harmless:** egrets (only in shallow water), frogs, dragonflies, fireflies at dusk.
* **Way out:** the old causeway, a raised stone road out of the swamp toward the city.

*Built 2026-12-21* (swamp.py, phase 5; docs/vinecrown.md, "The swamp"). The water is
drawn at z 0 over floors at each depth; you swim only below the waist (WATERZ -0.22),
knee-deep is the shallows' surface 4, waist-deep a new surface 6 (half speed, no jump),
and MURK darkens the baked light under the water by depth. New in the programs: the
crocodile (type 24, flag 8: floats at the header's FLOATZ, eyes out, 3x as fast in the
water), dragonflies (type 25), the swamp gas (fire flag 8: flares, burns out, fills
again), and the toppling dead tree (mover kind 10: falls across a channel, hurts whoever
it lands on, then lies there as a log bridge). Reachability checked: every seal, the
relic, the waystones and the way out from the start. Its way out leads to the lost city.
Memory: the common data may run to $2A0000, the sounds moved
to $2A0000 and the depth buffer to $370000.

- Note: Fire is a 3D object, using 3D flames and/or particle effects

Phase 6: The Lost City
----------------------

**Danger: very high.** The kingdom's last defenders.

The ruined outskirts of the ziggurat's kingdom at dusk (fog, orange; the ziggurat on the
horizon). Broken streets, toppled statues, roofless houses, an aqueduct, a market
plaza, a moat, a palace front. All of it is choked with trees and vines.

* **Gather:** 7 of 9 kings' masks. They are in the palace, on the aqueduct (a high walk),
  at the bottom of the moat, in a statue's hands and in the market's rubble. The relic is
  the queen's jade necklace in a sealed tomb.
* **Hazards:**
  * dart and spear walls along the streets, on pressure plates;
  * flame jets in the palace's halls;
  * spike pits and swinging blades;
  * collapsing ruins and falling masonry;
  * a bottomless chasm where a street has fallen away;
  * the moat.
* **Hostile:** masked guardians (spear throwers: they keep their distance, so close in or
  take cover), wardens awake and patrolling, vipers, and a jaguar on the rooftops.
* **Harmless:** monkeys on the ruins, bats coming out at dusk, butterflies.
* **Way out:** the great gate. The masks go on its pillars, and it opens on the
  ziggurat's courtyard.

*Built 2026-12-21* (city.py, phase 6; docs/vinecrown.md, "The lost city"). The masks are
on the throne's dais, at the aqueduct's end, on the moat's floor, in the standing statue's
hands, on the market's rubble heap, on the tower's top, on the altar beyond the chasm, at
the dart alley's end and at the flame hall's far end; the necklace is in the tomb beyond
the chasm, behind roots. New in the programs: flame jets (vent flag 1: the blast roars,
SFX_IGNITE, its particles flame), monkeys (type 26) and dusk bats (type 27) on the
macaque's and bat's models (stored once), a phase's own sky texture (SKYTEX: the dusk sky)
and a far ziggurat drawn with the sky (SKYZIG). Swinging movers are no longer solid (a
blade could scoop you up into the ceiling). Reachability checked: every mask (the moat's
by diving), the relic, the waystones and the way out from the start, on the planks and
back over the fallen wall.


Phase 7: The Ziggurat
---------------------

**Danger: very high.** The ziggurat as it is now: the vine curtain, the hall, the
flooded chamber, the darts, the crushers, the platforms, the spikes, the wardens, and
three idols to open the shrine. Claiming the crown at the altar ends the journey: a final
screen with the time, the treasure score and the relics found.

**Later:** this phase will be made harder, with more and tougher defenders, new traps,
and a final guardian at the shrine (a giant of vines, perhaps, that the crown wakes).
That is left out of this proposal on purpose.

*Rebuilt 2026-12-21* (ziggurat.py; docs/vinecrown.md, "The temple"). The courtyard is 4
times the size (72 x 88 in the 14-cell DMZ), the temple has two more tiers at its base
(five, the shrine at 15), and there are about four times the puzzles: vents, a boulder,
collapsing planks over a pit, a platform pit over spikes, blades, swinging logs, a maze,
spear plates and flame jets, besides the darts, crushers and platforms. Seven idols, one
behind the temple on a dais in thorns; gates at 2 and 5 idols, the shrine at 7. Natives
(type 28: about 1.4 times the masked guardian) walk the courtyard and the terraces; more
jaguars, vipers, wardens, hornets, spiders and leeches, more foliage. A shield (pickup
kind 7, also in the lost city) cuts a spear's harm to 30%. Reachability checked: every
idol (the flooded one by diving) and the altar from the start, with each gate shut in
turn holding back what lies beyond it.


How danger rises
----------------

| Phase | Enemies | Their health and damage | Hazards | Fruit |
|-------|---------|-------------------------|---------|-------|
| 1 | 6, weak, no ganging up | low | a few, slow and well signalled (falling tiles, one fire) | plenty |
| 2 | 10 | as now | thorns, pits, a swinging log, a grass fire | plenty |
| 3 | 10, plus swarms | as now | bottomless drops, rockslides, falling planks | some |
| 4 | 14, some unseen | higher | pits in the dark, a boulder, stalactites, burning oil | some |
| 5 | 14, plus clingers | higher | the water, sinking mud, gas flames | few |
| 6 | 18, some ranged | high | traps everywhere: darts, spears, flames, blades, a chasm | few |
| 7 | 43, natives with spears | highest | everything: vents, boulder, blades, logs, flame jets, a maze | few |

The numbers are a starting point, to be tuned in play.


How it would be built
---------------------

### One program, many phases

The 68000 and 65816 programs stay one program each. What is now fixed at assembly time
(the frame list's address, the tables, the start, the counts, all from vinegfx.i)
becomes a **phase header**: a table at the start of each phase's data, with pointers to
the phase's lists and tables, the counts, the start, the quota, the exit, the fog and the
music/ambience. The program reads everything about a phase through its header. This is
the main change to the programs, and it comes first.

### Memory

| Where | What |
|-------|------|
| $020000 | the program (64K) |
| $030000-$1FFFFF | common data, loaded once: shared textures, every creature's model and poses, the machete, the status bar, the font |
| $240000-$2FFFFF | the sounds (more effects for the new creatures and places) |
| $300000-$37FFFF | the depth buffer (as now) |
| $400000-$CFFFFF | the phase window: one phase's data at a time (level, light maps, foliage, placements, lists): the rest of the free memory |

Today's ziggurat is about 1.5MB with its foliage; the village (twice as wide and deep as
first built, with the jungle round it) is 6.8MB and the jungle 8.8MB. A phase may use the
whole window (9MB). On the volume each file is packed (to about a third) and unpacked as
it loads, so the whole game must fit the volume's 32MB packed, not each phase a budget.

### Loading

Each phase is a file, loaded into the phase window with the MLI (OPEN, READ, CLOSE) while
the intermission screen shows. The common data and sounds load the same way when the game
starts. Every phase file is built for the same address ($400000), so no relocation is
needed.

The files live on the **VC volume**, vc.vol, in its root; it is mounted
as device 1 through the link vol1 -> vc.vol. `make` already builds it, afresh on every
build: the host filer makes and formats a new vc.vol over the old one and
puts the files in (`filer vc.vol --emplace`). Today these are the two programs
(VINECROWN68, VINECROWN816) and their data (VINEGFX, VINESND). With phases they become
the two programs, the common data, the sounds and one file a phase (PHASE1 ... PHASE7),
and the programs shrink to their code, with the game fetching its data itself. ProDOS
names are at most 15 letters and digits, and files can be up to 16MB. The data files are
packed (vinecrown/vcpack.c, an LZ4-style format the programs unpack in place as they load:
docs/vinecrown.md, "The data and loading").

### Every phase's shape

Each phase from the village on is laid out the same way, and the ziggurat's rewrite and
the phases to come will be too:

* **Big:** the playable ground twice as wide and twice as deep as the first village and
  jungle were built (the village 92 x 82 cells, the jungle 104 x 112), its rewards spread
  far apart so they take finding, and four times the structures, plants and hazards.
* **A DMZ round it:** a band of dense jungle 14 cells deep on every side (about 30% of the
  playable size) that you can't go into: banks of undergrowth rising toward the map's
  edge, trees in it. You are never up against a bare wall at the edge of the playable
  ground.
* **Paths:** you start in the DMZ, on a path that leads in; the way out is another path
  through the DMZ at the back, past the phase's gate, and the phase ends at its end.

(The alternative is to bload everything into RAM at once, about 12-14MB. It keeps the
present workflow but is slow to load, very tight, and leaves no room to grow, so it isn't
recommended.)

### The generator

vinegen.py splits into:

* vinelib.py: the canvas and textures, light baking, the foliage builders, the creature
  models, the packing and the command lists;
* vinecommon.py: the common data file;
* one script per phase (village.py, jungle.py, gorge.py, caves.py, swamp.py, city.py,
  ziggurat.py, the last being today's level), each describing its map cells, materials,
  sky or ceiling, fog, foliage, creatures, treasure, hazards and exit.

vinemodels.py grows the new creatures. Each is built from the same parts (tubes, boxes,
lumps, leaves) with the same 30-pose scheme; fliers use the walk poses for their wing
beats.

### What the programs gain

* the phase header, the loader, the intermission screen, the quota counter, the exit,
  the treasure score, "continue";
* water depth bands (slowing, no jumping, swimming) and the river's current;
* creature behaviours: pouncer, flier, lurker, thief, thrower, clinger, and the harmless
  ones (wander, flee, perch, shoal, glow);
* the hazards: falling objects and collapsing floors (movers set off by the player, as
  the crushers are now), rolling boulders and swinging logs and blades (movers on a path
  or a pivot), fire (animated flames and damage zones), steam vents, sinking mud,
  bottomless pits with checkpoints, pressure plates;
* spears (like the darts, but thrown at you);
* per-phase fog and light: black for the caves, grey-green for the swamp, orange for
  the city. The LIGHT command's fog color and falloff already do this.

Every feature goes into both programs and is tested on both, as now.


Building it in stages
---------------------

1. **The engine:** the phase header, the common/phase split and the loader. Today's
   ziggurat runs as phase 7, unchanged, loaded from /VC (the volume build is
   already in the Makefile). *Done:* the programs are code alone (about 14K and 17K) and
   load VINECOMMON ($30000), VINESND ($240000) and PHASE7 ($400000) when they start; they
   read the phase through its header (docs/vinecrown.md, "The data and loading").
2. **The journey's rules:** the quota, the exit, the intermission, health carrying over,
   restarting a phase, "continue", the treasure score, and a debug phase select. *Done:*
   3 lives (one more a phase), totems of undying and herbs in an 8-place pack, waystones
   that save the journey to /VC/SAVE68 or SAVE816, the header's version 2 (the
   phase's words, quota, way out, next phase, values, waystones), the intermission and
   the final screen, C to continue and 0-7 to pick a phase on the title, and phase 0,
   the proving ground, to test them in (docs/vinecrown.md, "The journey").
2. **The creature and hazard systems:** the new behaviours, with one test creature
   each, and the harmless ones; the new hazards (falling, rolling, swinging, fire, vents,
   mud, pits with checkpoints), each tried in a test room. Built in three parts: 3a the
   hazards, 3b the hostile behaviours, 3c the harmless creatures and the stand-down.
   *3a done:* falling stones, a rolling boulder, a swinging log and blade, collapsing
   planks, a leaf-covered stake pit, pits that return you to the last safe place, a
   pressure plate with spears, fires (lit, or catching as you come near) with flames and
   embers, steam vents, thorns, sinking mud and a current, in the proving ground's
   gallery; the header's version 3 and 12 new sounds (docs/vinecrown.md, "Hazards").
   *3b done:* the six hostile behaviours, one creature each, in the proving ground's
   wilds and pool: a jaguar (pouncer), a bat (flier), a cave spider (lurker), a macaque
   (thief), a masked guardian (thrower, with spears) and a leech (clinger); the header's
   version 4 (the spears), 15 new sounds and 14 textures (docs/vinecrown.md, "The
   enemies"). The crocodile's water lurk waits for the swamp; the spider tries out the
   lurker.
   *3c done:* the four harmless behaviours, one creature each in the proving ground: a
   deer (wanderer), a parrot (percher), a shoal of fish and a cloud of fireflies (glow);
   they can't be hurt, and swinging at one stands the machete down with an animation
   ("IT MEANS YOU NO HARM"); 5 new sounds and 6 textures. The clues (birds bursting from
   the trees near a jaguar, egrets in the shallows, fireflies along the caves' way) come
   with their phases.
3. **The phases, in order:** village, jungle, gorge, caves, swamp, lost city. Each is a
   stage of its own to play-test before the next. Each adds its creatures, sounds and
   textures.
   *Village done:* phase 1 (village.py), where the journey now starts: the paddies (wading,
   surface 4), the square and its dry well with the drain under the pond, the pond and its
   rotten bridge, the shrine, seven stilt houses and the hut; 16 coins (12 lift the gate's
   bar: a gate's way 1 lifts), the Buddha relic, the lantern (kept in the pack; its light
   comes with the caves); vipers and macaques; a water buffalo (solid, calm), chickens,
   frogs, carp and butterflies (the type's flags byte, ET_FLG); bananas, bamboo and taro;
   3 new sounds and 20 textures (docs/vinecrown.md, "The abandoned village"). Phases not
   built yet are passed over, so its way out leads to the ziggurat for now.
   *Village enlarged:* twice as wide and deep (92 x 82 cells) inside a DMZ, the way in and
   out by paths through it; twenty-three stilt houses and four huts, twenty-four paddies,
   the same 16 coins spread far apart, more creatures and plants.
   *Jungle done:* phase 2 (jungle.py), built to the same shape (104 x 112 cells in a DMZ):
   the maze of undergrowth, the stream with its pools, slippery logs (surface 5) and
   stepping stones, the ruins west and east with a jaguar each (the parrots burst up when
   one hunts), the dry grass that catches fire and spreads (the fire flags: catches,
   burns out), the thicket behind vines with the fallen idol and the bracelet, the arch
   whose five sockets glow (header version 5), seven talismans; thorns, swinging logs,
   falling branches, coconuts and stake pits; vipers, creepers, parrots, deer, peacocks
   (new) and butterflies; tree ferns, heliconias, bromeliads, lianas, roots and fallen
   trunks; 1 new sound and 11 textures.
4. **Balance and polish:** tuning the danger curve, the final screen, the docs.
5. **Later:** the harder ziggurat and its guardian.


Questions to settle
-------------------

1. **Dying:** restart the phase with full health (as proposed), or a number of lives?
- Editors note: Limit of 3 lives, gain a life at the end of every phase
- "Totem of undying" can be found and place in player inventory, which will last the duration of the phase.
- When the player dies, the toten is used up and the player continues from the same point as if he
- defeated the enemy or whatever caused the death.
2. **The quota:** a quota from a larger hoard (as proposed), or every item in the phase?
 - Player has an inventory of 8 items
3. **Harmless creatures:** untouchable (as proposed), or can they be hurt, with some
   cost for doing it?
   - can't be hurt, player stands down currently held weapon if use is attempted (animation for this)
4. **Saving:** is "continue" within a session enough, or should the furthest phase be
   saved to the volume so the journey survives quitting?
   - Save points, when the player reaches them the game is saved. Game loads from last save point.
   - There should be at least 3 save points on each phase.
5. **The order:** village, jungle, gorge, caves, swamp, lost city, ziggurat. Is that
   right, or should the swamp come before the caves?
   - Order is fine
   
