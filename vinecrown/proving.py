#!/usr/bin/env python3
# proving.py - phase 0 of Vinecrown, the proving ground: a small clearing to try the
# journey's rules (python3 vinegen.py outdir proving.py). Not part of the journey: it is
# reached from the title's phase select (0), and its way out leads to the ziggurat. Seven
# gold coins (five open the gate), a relic behind a vine curtain inside a stone block, a
# totem of undying on the block, herbs, a pool, two enemies and three waystones. Run
# inside vinegen.py: its names (open_box, cells, box, mover, ...) are this file's too.

PHASENUM = 0
W, H = 24, 26               # the map, in cells: the clearing is 2-22 both ways, the way out
                            # runs north into the cliff (y 22-24)

PH_NAME = 'THE PROVING GROUND'
PH_DESC = 'A QUIET CLEARING TO TRY THE RULES OF THE JOURNEY'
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


def build_level():
    open_box(0, W, 0, H, 6.5, ZTOP, CLIFFTOP)          # the cliffs' tops all round
    for x in range(2, W - 2):
        for y in range(2, 22):
            cells[x][y] = [(0, ZTOP, OUT)]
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
    pass


SUN = np.array((0.45, -0.55, 0.7))
SUN /= np.linalg.norm(SUN)
torches = [(18.85, 15.0, 1.0), (15.15, 13.6, 1.0), (11.15, 23.5, 1.6), (12.85, 23.5, 1.6)]
AMB = 0.12


def build_movers():
    # the vine curtain across the chamber's door, and the gate (it sinks once 5 coins are found)
    mover(3, lambda: face(0, 1, 14.5, (14, 16), (0, 1.6), 'T_VINES', kind='vine', lm=False, light=255,
                          uvmode='local'), 14.5, 15, -100, 0, 0)
    mover(0, gate_quads(11, 13, 22, 23, 2.5), 12, 22.5, -2.5, 0, 0, need=PH_QUOTA)


trees = [(4, 4), (20, 4), (3, 20.5), (20.5, 20.5)]
palms = [(8.5, 7.5), (21, 10)]

enemies = [(20, 7, 0, 0, 0), (8, 20, 0, 1, 0)]
pickups = [
    (1, 6, 6, 0), (1, 18, 6, 0), (1, 17, 15, 2.0), (1, 6, 14.5, -1.5), (1, 3, 20, 0), (1, 21, 21, 0), (1, 21, 3, 0),
    (2, 17.5, 15, 0),               # the relic, in the chamber
    (3, 15, 13, 2.0),               # a totem, on the block
    (4, 10, 10, 0), (4, 20.6, 13, 0),
    (0, 4, 9, 0), (0, 13, 19, 0),
]
darts = []
HEAR = []
HEARZ = 2.5
DARTLEN = 1.85


def ferns_list():
    return [(6, 5, 0.0), (10, 20.5, 0.0), (21, 16, 0.0), (3, 12, 0.0)]


def static_extra():
    return []


START = (12.0, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(12.0, 6.5, 0.0, 16384), (10.5, 16.5, 0.0, 49152), (16.5, 16.5, 2.0, 16384)]
