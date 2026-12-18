#!/usr/bin/env python3
# ziggurat.py - phase 7 of Vinecrown, the ziggurat: what vinegen.py builds into vinephase7.bin
# (python3 vinegen.py outdir ziggurat.py). The temple as it was before the journey: the
# vine curtain, the hall, the flooded chamber, the darts, the crushers, the platforms, the
# spikes, the wardens, and three jade idols to open the shrine. Run inside vinegen.py: its
# names (open_box, cells, box, mover, ...) are this file's too.

PHASENUM = 7
W, H = 40, 48               # the map, in cells (x east, y north)

# the journey (docs/vinecrown-phases-proposal.md): the names and words the program shows,
# the treasure and its quota, the next phase (0: the end of the journey), the score
PH_NAME = 'THE ZIGGURAT'
PH_DESC = 'THE TEMPLE OF THE CROWN OF VINES, DEEP IN THE JUNGLE'
PH_TNAME = 'IDOLS'
PH_TTEX = ('T_IDOL', 0.35, 0.7, 32, 64)        # the treasure's sprite: texture, width, height, texels
PH_MSTART = 'CLIMB TO THE SHRINE. FIND 3 IDOLS'
PH_MFOUND = 'A JADE IDOL!'
PH_MOPEN = 'THE THIRD IDOL! TO THE SHRINE'
PH_QUOTA = 3
PH_NEXT = 0
PH_TVALUE = 500             # each treasure beyond the quota
PH_RVALUE = 2500            # the relic
PH_TSOUND = 1               # the treasure's sound: 0 a coin's, 1 an idol's


# the ziggurat's footprint, its terraces and the shrine (its walls the outer ring)
ZX0, ZX1, ZY0, ZY1 = 6, 34, 14, 44              # the ziggurat's footprint
T2 = (10, 30, 18, 40)
T3 = (14, 26, 22, 36)
SH = (17, 23, 26, 32)                           # the shrine (its walls the outer ring)


def build_level():
    # the ground round the ziggurat, the cliffs' tops
    open_box(0, W, 0, H, 6.5, ZTOP, CLIFFTOP)
    for x in range(W):
        for y in range(H):
            if 2 <= x < W - 2 and 2 <= y < H - 2:
                cells[x][y] = []
    for x in range(2, W - 2):
        for y in range(2, H - 2):
            if ZX0 <= x < ZX1 and ZY0 <= y < ZY1:
                material[x][y] = TX['T_ZIGWALL']
                if T3[0] <= x < T3[1] and T3[2] <= y < T3[3]:
                    if SH[0] <= x < SH[1] and SH[2] <= y < SH[3]:
                        material[x][y] = TX['T_CARVED']
                        cells[x][y].append((12, ZTOP, TERR))
                    else:
                        cells[x][y].append((9, ZTOP, TERR))
                elif T2[0] <= x < T2[1] and T2[2] <= y < T2[3]:
                    cells[x][y].append((6, ZTOP, TERR))
                else:
                    cells[x][y].append((3, ZTOP, TERR))
            else:
                cells[x][y].append((0, ZTOP, OUT))
    # the grand stairs up the south face to the first terrace
    for sx in (7, 31):
        for y in range(8, 14):
            h = 0.5 * (y - 7)
            for x in (sx, sx + 1):
                cells[x][y] = [(h, ZTOP, TERR)]
                material[x][y] = TX['T_ZIGWALL']
    # inside: the entrance, the hall, the flooded chamber, the darts, the crushers, the idol
    # room, the stairwell up to the second terrace
    open_box(19, 21, 14, 18, 0, 2.5, HALL)          # the entrance (a vine curtain across it)
    open_box(15, 25, 18, 24, 0, 2.5, HALL)          # the hall
    open_box(11, 15, 20, 22, 0, 2.5, HALL)          # the west passage
    open_box(7, 11, 17, 25, -2.5, 2.5, POOLA)       # the flooded chamber
    open_box(25, 29, 20, 22, 0, 2.5, HALL)          # the dart corridor
    open_box(27, 29, 22, 30, 0, 5.0, HALL)          # the crusher corridor
    open_box(24, 30, 30, 35, 0, 2.5, HALL)          # the idol room
    open_box(19, 21, 24, 25, -2.5, 2.5, HALL)       # the first gate (it sinks into the floor)
    for y in range(25, 37):                         # the stairwell
        f = 0.5 * (y - 24)
        open_box(19, 21, y, y + 1, f, f + 2.5, HALL)
    # the third terrace: spike pits across both paths round the shrine
    for (x0, x1) in ((14, 17), (23, 26)):
        for x in range(x0, x1):
            for y in (28, 29):
                cells[x][y] = [(8.25, ZTOP, SPIKE)]
    # the shrine: its room, its door (the last gate, sinking into the floor), the roof over all
    open_box(18, 22, 27, 31, 9, 11.5, SHR)
    open_box(19, 21, 26, 27, 6.5, 11.5, SHR)


WATERZ = -0.3
POOL = (7, 11, 17, 25)

# the altar in the shrine: the way out, once the three idols are found
ALTAR = (20.0, 29.0)
EXIT = (18.6, 21.4, 27.6, 30.4, 8.0)       # x0, x1, y0, y1, the lowest z
EXITGLOW = (20.0, 29.0, 9.85)               # (the light over it, once it is open)


def build_props():
    box(19.4, 20.6, 28.6, 29.4, 9, 9.85, 'T_CARVED', faces='+x -x +y -y +z')


# the light: the sun (with shadows), the ambient light, the torches
SUN = np.array((0.45, -0.55, 0.7))
SUN /= np.linalg.norm(SUN)
torches = [(15.15, 18.8, 1.7), (24.85, 18.8, 1.7), (17.0, 23.85, 1.7), (13.0, 21.85, 1.7), (8.5, 24.85, 1.8),
           (27.0, 21.85, 1.7), (28.85, 23.0, 2.2), (28.85, 28.5, 2.2), (24.15, 34.0, 1.7), (29.85, 31.0, 1.7),
           (19.15, 28.0, 3.6), (20.85, 33.0, 5.6), (18.15, 30.0, 10.6), (21.85, 30.0, 10.6), (19.15, 16.8, 1.7)]
AMB = 0.1


def build_movers():
    # vines: closed at z offset 0, cut: far below
    mover(3, vine_quads(19, 21, 15.5, 0, 2.5), 20, 15.5, -100, 0, 0)
    mover(3, lambda: face(0, 1, 13.0, (20, 22), (0, 2.5), 'T_VINES', kind='vine', lm=False, light=255,
                          uvmode='local'), 13.0, 21, -100, 0, 0)
    mover(3, lambda: face(1, -1, 30.0, (0, 2.5), (27, 29), 'T_VINES', kind='vine', lm=False, light=255,
                          uvmode='local'), 28, 30.0, -100, 0, 0)
    # the gates: the stairwell's (2 idols), the shrine's (3)
    mover(0, gate_quads(19, 21, 24, 25, 2.5), 20, 24.5, -2.5, 0, 0, need=2)
    mover(0, gate_quads(19, 21, 26, 27, 2.5), 20, 26.5, 6.5, 9, 9, need=3)
    # the crushers
    mover(1, block_quads(27, 29, 23, 25, 2.45), 28, 24, 0.0, 2.55, 2.55, phase=0)
    mover(1, block_quads(27, 29, 26, 28, 2.45), 28, 27, 0.0, 2.55, 2.55, phase=90)
    # the platforms up to the third terrace
    mover(2, block_quads(23, 25, 36, 38, 0.3, 'T_CARVED'), 24, 37, 5.72, 8.72, 5.72, phase=0)
    mover(2, block_quads(15, 17, 36, 38, 0.3, 'T_CARVED'), 16, 37, 5.72, 8.72, 8.72, phase=200)


# jungle trees round the courtyard
trees = [(4, 4), (9, 3), (14, 5), (26, 4), (33, 3), (36, 7), (3, 11), (36, 12), (4, 21), (36, 25), (3, 34),
         (36, 40), (10, 45), (30, 45), (21, 45), (16, 12), (25, 11)]
# coconut palms, as they grow in Viet Nam: tall, slender, leaning
palms = [(11.5, 7.5), (28.5, 7.5), (6.5, 10.5), (33.5, 10.5), (2.5, 17), (37.2, 21), (2.6, 29), (37.2, 33),
         (4.5, 38), (34, 42.5), (16, 44.8), (25.5, 44.8)]


# enemies (x, y, z of the feet, type (vinegen.py's ETYPES: 0 viper, 1 creeper, 2 warden),
# flags: bit 0 asleep until 2 treasures are found, bit 1 until 3)
enemies = [
    (30, 11, 0, 0, 0), (35, 30, 0, 0, 0), (17, 12.5, 0, 1, 0),
    (8, 31, 3, 0, 0), (31, 20, 3, 0, 0),
    (17, 21, 0, 1, 0), (22.5, 19.5, 0, 1, 0), (26, 32.5, 0, 1, 0), (28.5, 31, 0, 0, 0),
    (13, 38, 6, 2, 1), (26.5, 38.5, 6, 2, 1),
    (15, 33, 9, 1, 0), (24.5, 24, 9, 1, 0), (20, 23.5, 9, 2, 2),
]
# pickups (type, x, y, z of the bottom): 0 fruit, 1 the treasure (the idols), 2 the relic, 3 a
# totem of undying, 4 a healing herb
pickups = [
    (0, 5, 12, 0), (0, 34, 12.5, 0), (0, 31, 41, 3), (0, 24, 23.3, 0), (0, 29.4, 34.4, 0), (0, 11, 36.5, 6),
    (0, 24.6, 34.6, 9), (0, 3, 44, 0),
    (1, 7.6, 24.4, -2.5), (1, 26.5, 33.3, 0), (1, 14.5, 22.5, 9),
    (2, 29.4, 39.4, 6),             # the relic: a golden mask, in the second terrace's far corner
    (3, 24.6, 30.5, 0),             # a totem in the idol room
    (4, 15.6, 23.4, 0), (4, 10.6, 37.4, 6),
]
# dart throwers: in the dart corridor's north wall, firing south across it
darts = [(25.5, 21.9, 0.7, 0), (26.5, 21.9, 0.7, 25), (27.5, 21.9, 0.7, 50), (28.5, 21.9, 0.55, 12)]
HEAR = [(19, 14, 22, 18), (15, 18, 25, 24), (25, 20, 29, 22), (27, 22, 29, 30), (24, 30, 30, 35)]
HEARZ = 2.5
DARTLEN = 1.85              # how far they fly before the far wall


def ferns_list():
    ferns = []
    for (tx, ty) in ((2.5, 3), (37, 3), (37.2, 8), (2.8, 26), (2.8, 41), (6, 45), (34, 45), (11, 2.6), (29, 2.6),
                     (4, 14.5), (35.5, 18), (8, 15), (32, 16), (11.5, 40.5), (29, 42), (34.5, 35),
                     (10.6, 36.2), (29.4, 19), (14.4, 35.4), (25.5, 22.5), (12, 19)):
        z = 0.0
        if ZX0 <= tx < ZX1 and ZY0 <= ty < ZY1:
            z = max(lo for (lo, hi, *_r) in M[int(tx)][int(ty)])
        ferns.append((tx, ty, z))
    return ferns


def static_extra():
    # the spikes in the pits round the shrine
    static = []
    for x in list(range(14, 17)) + list(range(23, 26)):
        for y in (28, 29):
            for (ox, oy) in ((0.3, 0.3), (0.7, 0.7)):
                static.append((x + ox, y + oy, 8.25, 0.5, 0.5, 'T_SPIKES', 32, 32, light_here(x, y, 8.6), 7))
    return static


# where you start (x, y, z, the way you face), and the waystones (save points: x, y, z, the
# way you face when you come back to one)
START = (20.0, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(16.0, 23.0, 0.0, 16384), (20.0, 38.6, 6.0, 16384), (20.0, 34.5, 9.0, 16384)]
