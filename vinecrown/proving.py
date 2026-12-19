#!/usr/bin/env python3
# proving.py - phase 0 of Vinecrown, the proving ground: a small clearing to try the
# journey's rules (python3 vinegen.py outdir proving.py). Not part of the journey: it is
# reached from the title's phase select (0), and its way out leads to the ziggurat. Seven
# gold coins (five open the gate), a relic behind a vine curtain inside a stone block, a
# totem of undying on the block, herbs, a pool (with a current), two enemies and three
# waystones. East of it, through a gap in the cliff, the hazard gallery: a loop of lanes with
# each hazard in turn (lane A east: loose ceiling stones, spears on a pressure plate, thorn
# bushes, sinking mud, steam vents; lane B north: a swinging log, a swinging blade, a brazier
# and a heap of brush that flares up; lane C west: planks over a bottomless pit, a stake pit
# under leaves; lane D south: a rolling boulder, with an alcove to dodge into), two more
# waystones. North of lane C, the wilds, a creature of each kind: a jaguar (it pounces) and a
# macaque (it steals coins) in a glade, a masked guardian (it throws spears) in a ruined
# court, a bat (it flies) and a cave spider (it drops from the ceiling) in a dark hall; and a
# leech (it clings) in the pool; one more waystone, two more coins. And the harmless
# creatures: a deer grazing in the glade, a parrot on a fallen block there, a shoal of five
# fish in the pool, and fireflies in the hall and the clearing's corner. Run inside vinegen.py: its names (open_box, cells, box, mover, ...) are this
# file's too.

PHASENUM = 0
W, H = 54, 46               # the map, in cells: the clearing is 2-22 both ways, the way out
                            # runs north into the cliff (y 22-24); the gallery is east of it,
                            # the wilds north of the gallery (y 28-44)

PH_NAME = 'THE PROVING GROUND'
PH_DESC = 'A CLEARING AND A GALLERY OF TRAPS, TO TRY THE JOURNEY'
PH_TNAME = 'COINS'
PH_TTEX = ('T_COIN', 0.35, 0.35, 32, 32)
PH_MSTART = 'FIND 5 GOLD COINS. THE GATE IS TO THE NORTH'
PH_MFOUND = 'A GOLD COIN!'
PH_MOPEN = 'THE WAY IS OPEN'
PH_QUOTA = 5
PH_NEXT = 7
PH_TVALUE = 100
PH_RVALUE = 1000
PH_TSOUND = 0

BLK = (14, 20, 12, 18)      # the stone block: x0, x1, y0, y1 (its top at 2)


MUD = dict(f='T_MUD', c=None, w=None, s=3)
PIT = dict(f='T_CLIFF', c=None, w=None, s=0)


def build_level():
    open_box(0, W, 0, H, 6.5, ZTOP, CLIFFTOP)          # the cliffs' tops all round
    for x in range(2, 22):
        for y in range(2, 22):
            cells[x][y] = [(0, ZTOP, OUT)]
    # the gallery: lane A (y 8-11) east from the clearing, its first cells roofed (the loose
    # stones in the ceiling), mud across it at x 39-42
    for x in range(22, 51):
        for y in range(8, 11):
            cells[x][y] = [(0, ZTOP, MUD if 39 <= x < 42 else OUT)]
    for x in range(23, 26):
        for y in range(8, 11):
            cells[x][y] = [(0, 3.0, HALL), (6.5, ZTOP, CLIFFTOP)]
    open_box(47, 51, 11, 25, 0, ZTOP, OUT)              # lane B, north
    for x in range(27, 51):                             # lane C, west
        for y in range(22, 25):
            if 40 <= x < 44:
                cells[x][y] = [(-24, ZTOP, PIT)]        # the bottomless pit
            elif 34 <= x < 36:
                cells[x][y] = [(-1.2, ZTOP, SPIKE)]     # the stake pit
            elif not (47 <= x < 51):
                cells[x][y] = [(0, ZTOP, OUT)]
    open_box(27, 29, 11, 22, 0, ZTOP, OUT)              # lane D, south (the boulder's)
    open_box(29, 31, 19, 21, 0, ZTOP, OUT)              # its alcove
    # the wilds: a passage north from lane C to the glade; the ruined court east of it, with
    # four pillars; the dark hall north of the court, roofed
    open_box(30, 32, 25, 28, 0, ZTOP, OUT)
    open_box(25, 38, 28, 44, 0, ZTOP, OUT)
    open_box(38, 51, 28, 37, 0, ZTOP, TERR)
    for (x, y) in ((41, 30), (41, 34), (47, 30), (47, 34)):
        material[x][y] = TX['T_ZIGWALL']
        cells[x][y] = [(3.0, ZTOP, TERR)]
    material[28][36] = TX['T_ZIGWALL']                  # a fallen block in the glade (the parrot's perch)
    cells[28][36] = [(1.4, ZTOP, TERR)]
    for x in range(38, 51):
        for y in range(37, 44):
            cells[x][y] = [(0, 3.2, HALL), (6.5, ZTOP, CLIFFTOP)]
    # the stone block, and steps up its south face
    for x in range(BLK[0], BLK[1]):
        for y in range(BLK[2], BLK[3]):
            material[x][y] = TX['T_ZIGWALL']
            cells[x][y] = [(2.0, ZTOP, TERR)]
    for i, y in enumerate((9, 10, 11)):
        for x in (16, 17):
            material[x][y] = TX['T_ZIGWALL']
            cells[x][y] = [(0.5 * (i + 1), ZTOP, TERR)]
    # a chamber inside it, its door on the west (a vine curtain across it)
    open_box(15, 19, 13, 17, 0, 1.6, HALL)
    open_box(14, 15, 14, 16, 0, 1.6, HALL)
    # the pool
    open_box(4, 8, 12, 17, -1.5, 0, POOLA)
    # the way out: a passage into the north cliff, its gate (sinking into the floor) and,
    # beyond it, the end where the way out is
    open_box(11, 13, 22, 23, -2.5, 2.5, HALL)
    open_box(11, 13, 23, 24, 0, 2.5, HALL)


WATERZ = -0.3
POOL = (4, 8, 12, 17)
ALTAR = (12.0, 23.5)                        # (not used here: the way out is EXIT)
EXIT = (11.0, 13.0, 23.1, 24.0, -0.5)       # x0, x1, y0, y1, the lowest z
EXITGLOW = (12.0, 23.55, 0.0)


def build_props():
    for y in (14.0, 18.0):                              # the beams the log and the blade hang from
        box(47, 51, y - 0.15, y + 0.15, 3.6, 3.9, 'T_BARK', light=170)
    box(47.4, 48.2, 20.6, 21.4, 0, 0.7, 'T_STONEDARK', faces='+x -x +y -y +z', light=170)   # the brazier
    box(49.4, 50.6, 21.0, 22.0, 0, 0.3, 'T_LEAFY', faces='+x -x +y -y +z', light=170)      # the brush


SUN = np.array((0.45, -0.55, 0.7))
SUN /= np.linalg.norm(SUN)
torches = [(18.85, 15.0, 1.0), (15.15, 13.6, 1.0), (11.15, 23.5, 1.6), (12.85, 23.5, 1.6),
           (23.15, 9.5, 2.2)]
VOIDZ = -4.0
AMB = 0.12


def build_movers():
    # the vine curtain across the chamber's door, and the gate (it sinks once 5 coins are found)
    mover(3, lambda: face(0, 1, 14.5, (14, 16), (0, 1.6), 'T_VINES', kind='vine', lm=False, light=255,
                          uvmode='local'), 14.5, 15, -100, 0, 0)
    mover(0, gate_quads(11, 13, 22, 23, 2.5), 12, 22.5, -2.5, 0, 0, need=PH_QUOTA)
    # lane A: three loose stones in the ceiling, set off as you come in
    for (x, y, d) in ((23.8, 9.5, 25), (24.8, 8.9, 45), (25.5, 10.1, 65)):
        mover(4, block_quads(x - 0.4, x + 0.4, y - 0.4, y + 0.4, 0.8, 'T_STONEBODY'), x, y, 0, 2.2, 2.2,
              trig=(23.4, 9.5, 1.0), size=0.4, dmg=12, delay=d)
    # lane B: a log swinging along the lane, and a blade across it
    def log():
        box(-1.9, 1.9, -0.22, 0.22, -2.92, -2.48, 'T_BARK', kind='mover', lm=False, light=255, uvmode='local')
        for x in (-1.5, 1.5):
            box(x - 0.03, x + 0.03, -0.03, 0.03, -2.5, 0, 'T_PLANK', kind='mover', lm=False, light=255,
                uvmode='local')
    mover(6, log, 49, 14, 0, 0, 3.6, trig=(1.9, 0, 0), size=0.25, length=2.7, spin=55, dirn=1, dmg=15, rate=2.6)

    def blade():
        box(-0.6, 0.6, -0.04, 0.04, -2.85, -2.45, 'T_METAL', kind='mover', lm=False, light=255, uvmode='local')
        box(-0.04, 0.04, -0.04, 0.04, -2.45, 0, 'T_METAL', kind='mover', lm=False, light=255, uvmode='local')
    mover(6, blade, 49, 18, 0, 0, 3.6, trig=(0.1, 0, 0), size=0.6, length=2.65, spin=40, dirn=0, dmg=15, rate=1.8,
          phase=9000)
    # lane C: planks over the pit (they give way half a second after you step on them), the
    # leaves over the stake pit
    for i in range(4):
        mover(7, block_quads(40 + i, 41 + i, 22, 25, 0.2, 'T_PLANK'), 40.5 + i, 23.5, -30, 0, -0.2, size=0.5,
              delay=30)
    mover(8, lambda: face(2, 1, 0.0, (34, 36), (22, 25), 'T_LEAFY', kind='mover', lm=False, light=200,
                          uvmode='local'), 35, 23.5, -1.3, 0, 0, size=1.0, length=1.5, surf=0x83)
    # lane D: the boulder, at its south end; it rolls north when you pass the alcove
    mover(5, lambda: ball(0.85, 'T_STONEBODY', kind='mover', lm=False, light=255, uvmode='local'),
          28, 12.2, 0, 0, 0.85, trig=(28, 18.4, 0.9), size=0.85, length=11.0, speed=4.5, dirn=2, dmg=25, delay=12)


# the hazards that aren't movers: fire, steam vents, the pool's current, thorn bushes
hazards = [
    dict(kind='thorns', x=35.4, y=8.85, z=0, rx=0.6, ry=0.85, h=1.3, dmg=5),
    dict(kind='thorns', x=37.4, y=10.15, z=0, rx=0.6, ry=0.85, h=1.3, dmg=5),
    dict(kind='vent', x=43.5, y=8.7, z=0, r=0.5, ry=2.6, period=150, blast=50, start=10, lift=5.5, dmg=6),
    dict(kind='vent', x=44.7, y=10.3, z=0, r=0.5, ry=2.6, period=150, blast=50, start=60, lift=5.5, dmg=6),
    dict(kind='vent', x=45.9, y=8.7, z=0, r=0.5, ry=2.6, period=150, blast=50, start=110, lift=5.5, dmg=6),
    dict(kind='fire', x=47.8, y=21.0, z=0.7, r=0.4, h=0.9, dmg=8),
    dict(kind='fire', x=50.0, y=21.5, z=0.3, r=0.7, h=1.6, dmg=10, trig=2.2),
    dict(kind='current', x=6.0, y=14.5, z=-0.3, rx=1.6, ry=2.2, dx=0, dy=1.5),
]
# the pressure plate in lane A, and the two spears it sets off from the south wall
plates = [(31.0, 33.0, 8.0, 11.0, 0.0)]


trees = [(4, 4), (20, 4), (3, 20.5), (20.5, 20.5), (26.5, 42.5), (36.5, 29.5)]
palms = [(8.5, 7.5), (21, 10), (26, 30)]

# the enemies: x, y, z (its feet), type (0 viper, 1 creeper, 3 jaguar, 4 bat, 5 cave spider, 6
# macaque, 7 masked guardian, 8 leech; the harmless: 9 deer, 10 parrot, 11 fish, 12 fireflies),
# flags
enemies = [(20, 7, 0, 0, 0), (8, 20, 0, 1, 0),
           (30, 40, 0, 3, 0), (35, 33, 0, 6, 0), (48.5, 32, 0, 7, 0), (45, 41, 1.4, 4, 0), (41.5, 41.5, 2.2, 5, 0),
           (5.5, 13.5, -1.45, 8, 0),
           (33, 38, 0, 9, 0), (28.5, 36.5, 1.4, 10, 0),
           (5.6, 15.6, -1.1, 11, 0), (6.2, 15.1, -1.1, 11, 0), (6.6, 15.9, -1.0, 11, 0), (5.9, 16.3, -1.05, 11, 0),
           (6.4, 14.6, -1.1, 11, 0),
           (44, 38.5, 0.3, 12, 0), (4.5, 19.5, 0.3, 12, 0)]
pickups = [
    (1, 6, 6, 0), (1, 18, 6, 0), (1, 17, 15, 2.0), (1, 6, 14.5, -1.5), (1, 3, 20, 0), (1, 21, 21, 0), (1, 21, 3, 0),
    (1, 27, 41, 0), (1, 49.5, 42.5, 0),
    (2, 17.5, 15, 0),               # the relic, in the chamber
    (3, 15, 13, 2.0),               # a totem, on the block
    (4, 10, 10, 0), (4, 20.6, 13, 0),
    (0, 4, 9, 0), (0, 13, 19, 0),
]
darts = [(31.6, 8.1, 0.75, 6, 1, 1, 1), (32.4, 8.1, 0.75, 18, 1, 1, 1)]
HEAR = []
HEARZ = 2.5
DARTLEN = 2.9


def ferns_list():
    return [(6, 5, 0.0), (10, 20.5, 0.0), (21, 16, 0.0), (3, 12, 0.0), (33, 43, 0.0), (28, 34, 0.0)]


def static_extra():
    return []


START = (12.0, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(12.0, 6.5, 0.0, 16384), (10.5, 16.5, 0.0, 49152), (16.5, 16.5, 2.0, 16384), (49.0, 11.5, 0.0, 16384),
         (46.0, 23.5, 0.0, 32768), (31.0, 29.5, 0.0, 16384)]
