#!/usr/bin/env python3
# jungle.py - phase 2 of Vinecrown, the deep jungle (python3 vinegen.py outdir jungle.py). Dense
# jungle past the village: walls of undergrowth make a maze of paths and clearings, under a
# canopy that lets the light through in patches, with the jungle you can't go into all round
# (the DMZ). You come in along a path from the south. A stream winds across the middle, east
# to west, with deep pools; mossy logs (slippery) and stepping stones cross it. Seven jade
# talismans, each on a little stone shrine (one in a hollow tree, one across the stream, one
# on the ruins); five light the sockets of the stone arch in the north and open it, and the
# path goes on through the jungle behind it. The relic, a jade bracelet, is on a fallen
# idol's wrist in a thicket cut open with the machete. Hazards: thorn thickets, hunters' logs
# swinging across the paths, falling branches and coconuts, stake pits under leaves, and a
# clearing of dry grass that catches fire and burns toward you. Vipers, creepers and two
# jaguars (in the ruins, west and east: the birds there burst up when one hunts); harmless,
# parrots, deer, peacocks and butterflies.
# The layout is the first jungle's (old: 56 x 60 cells) twice as wide and deep: T() takes an
# old coordinate to the map's; things keep their sizes. What was added is in the map's.
# Run inside vinegen.py: its names (open_box, cells, box, mover, ...) are this file's too.

PHASENUM = 2
DMZ = 14
VW, VH = 104, 112           # the jungle itself (x 14-118, y 14-126)
W, H = VW + 2 * DMZ, VH + 2 * DMZ
X0, Y0, X1, Y1 = DMZ, DMZ, DMZ + VW, DMZ + VH


def T(v):
    # an old coordinate (2-54 across, 2-58 up) to the map's
    return 10 + 2 * v


def TP(x, y):
    return (T(x), T(y))


def TR(r):
    # an old rectangle of cells, twice the size
    return (T(r[0]), T(r[1]), T(r[2]), T(r[3]))


def TA(x, y, ox, oy):
    # an old point on something anchored at old (ox, oy): moved with it, not stretched
    return (T(ox) + (x - ox), T(oy) + (y - oy))


PH_NAME = 'THE DEEP JUNGLE'
PH_DESC = 'A MAZE OF GREEN, A STREAM, AND SOMETHING THAT STALKS YOU'
PH_TNAME = 'TALISMANS'
PH_TTEX = ('T_JADE', 0.35, 0.35, 32, 32)
PH_RTEX = ('T_BRACELET', 0.4, 0.4, 32, 32)      # the relic: a jade bracelet
PH_MSTART = 'FIND 5 JADE TALISMANS. THE STONE ARCH IS TO THE NORTH'
PH_MFOUND = 'A JADE TALISMAN!'
PH_MOPEN = 'THE STONE ARCH HAS OPENED'
PH_QUOTA = 5
PH_NEXT = 3
PH_TVALUE = 300
PH_RVALUE = 1500
PH_TSOUND = 1

FOREST = dict(f='T_FOREST', c=None, w=None, s=0)
DRY = dict(f='T_DRYGRASS', c=None, w=None, s=0)
BED = dict(f='T_MUD', c=None, w=None, s=0)
EDGE = dict(f='T_MUD', c=None, w=None, s=4)                 # the stream's edges: wading
UTOP = dict(f='T_LEAFY', c=None, w=None, s=0, lm=False)      # the undergrowth's top
HOLLOW = dict(f='T_FOREST', c='T_BARK', w='T_BARK', s=0)
BARKTOP = dict(f='T_MOSS', c=None, w=None, s=0, lm=False)
RUIN = dict(f='T_STONEFLOOR', c=None, w=None, s=0)

# the clearings and the paths between them (old cells), twice the size
OLDCLEAR = [
    (23, 33, 2, 9),         # the start
    (13, 23, 5, 7),         # west: stake pits in it
    (4, 13, 3, 12),         # the south-west clearing (a shrine)
    (33, 44, 4, 6),         # east: thorns
    (44, 53, 3, 11),        # the south-east clearing (a shrine)
    (27, 29, 9, 16),        # north: a hunters' log
    (20, 36, 16, 23),       # the middle clearing (a shrine)
    (7, 9, 12, 21),         # north from the south-west: falling branches
    (3, 14, 21, 26),        # the west clearing: the hollow tree
    (48, 50, 11, 19),       # north from the south-east: coconuts, a log
    (44, 53, 19, 25),       # the east clearing
    (38, 43, 19, 23),       # the thicket: the fallen idol
    (43, 44, 20, 22),       # (its way in, behind vines)
    (8, 11, 26, 31),        # down to the stream
    (26, 29, 23, 31),
    (47, 50, 25, 31),
    (9, 12, 28, 37),        # up from the stream
    (26, 29, 28, 39),
    (45, 48, 28, 38),
    (34, 39, 33, 36),       # a bay on the stream's north bank (a shrine)
    (3, 17, 36, 47),        # the ruins (north-west): a jaguar
    (19, 35, 38, 48),       # the dry grass
    (39, 53, 37, 48),       # the north-east clearing (a shrine, more ruins, a jaguar)
    (26, 29, 48, 52),       # up to the arch
    (12, 15, 47, 53), (15, 21, 51, 54),     # the ruins to the arch
    (40, 43, 48, 53), (35, 40, 51, 54),     # the north-east to the arch
]
CLEAR = [TR(r) for r in OLDCLEAR] + [
    (52, 80, 112, Y1),      # the arch's clearing
    (74, 78, 28, 42),       # another way north from the start (a log)
    (82, 98, 28, 34),       # east of the middle
    (18, 24, 106, 118), (20, 34, 116, 120),    # round the ruins' north
    (100, 106, 106, 118), (96, 104, 116, 120),
]
DRYC = TR((19, 35, 38, 48))
THICKET = TR((38, 43, 19, 23))
DMZPATHS = [(59, 62, 2, 8), (59, 67, 5, 8), (64, 67, 5, Y0),
            (64, 68, Y1, 131), (64, 73, 128, 131), (69, 73, 128, 138)]
# stake pits under leaves (map cells)
PITS = [(44, 46, 20, 24), (38, 40, 20, 24), (24, 28, 40, 42), (106, 110, 38, 40), (100, 106, 80, 82),
        (62, 68, 84, 86), (34, 40, 112, 114), (90, 96, 110, 112)]
TREE = (18, 21, 54, 57)     # the hollow tree's trunk (its hollow the middle cell, its door east)
TREE2 = (108, 111, 50, 53)  # another, in the east clearing
OLDRUINS = [(5, 7, 40, 42, 1.6), (7, 8, 40, 41, 0.8), (12, 14, 38, 40, 1.2), (4, 5, 44, 46, 1.0),
            (14, 16, 43, 44, 0.7)]
RUINS = [(T(a), T(a) + (b - a), T(c), T(c) + (d - c), z) for (a, b, c, d, z) in OLDRUINS] + [
    (26, 28, 84, 86, 1.4), (30, 31, 94, 95, 0.8), (40, 42, 90, 91, 1.0), (22, 23, 96, 97, 0.6),
    (34, 35, 100, 102, 1.2), (19, 21, 86, 87, 0.7), (28, 29, 99, 100, 1.5), (42, 43, 84, 86, 0.9),
    (96, 98, 88, 90, 1.4), (100, 101, 90, 91, 0.8), (110, 112, 96, 98, 1.2), (92, 93, 98, 100, 1.0),
    (112, 114, 88, 89, 0.7), (104, 105, 86, 88, 1.1), (94, 96, 102, 103, 0.8)]
RB0 = RUINS[0]              # (the talisman's block)
# (its step: against it, as it first was; the scaling had left a gap of two cells that no jump
# crosses, and the block is too high to jump onto from the ground)
RUINS[1] = (RB0[1], RB0[1] + 1, RB0[2], RB0[2] + 1, 0.9)


def yc(x):
    # the stream's middle at x (the old one's, twice the size)
    return 69 + 3.2 * math.sin((x - 10) / 9.0)


def stream_kind(x, y):
    # 2 the middle (deep in the pools), 1 its edge (knee-deep), 0 its bank, None not the stream
    d = abs(y + 0.5 - yc(x + 0.5))
    if d <= 1.6:
        return 2
    if d <= 3.4:
        return 1
    if d <= 5.6:
        return 0
    return None


def deep(x):
    return 40 <= x < 48 or 76 <= x < 86 or 108 <= x < 114


def wall_h(x, y):
    # the undergrowth: 2.8 or 3.4 in patches
    return 3.4 if (((x // 6) * 7 + (y // 5) * 13) % 5) < 2 else 2.8


def in_rects(x, y, rs):
    return any(a <= x < b and c <= y < d for (a, b, c, d) in rs)


def build_level():
    for x in range(W):
        for y in range(H):
            cells[x][y] = [(wall_h(x, y), ZTOP, UTOP)]
    set_material(0, W, 0, H, 'T_LEAFY')
    for (x0, x1, y0, y1) in CLEAR:
        for x in range(x0, x1):
            for y in range(y0, y1):
                cells[x][y] = [(0, ZTOP, DRY if (DRYC[0] <= x < DRYC[1] and DRYC[2] <= y < DRYC[3]) else FOREST)]
    # islands of undergrowth in the big clearings, so they are still a maze
    for (x0, x1, y0, y1) in ISLANDS:
        for x in range(x0, x1):
            for y in range(y0, y1):
                cells[x][y] = [(wall_h(x, y), ZTOP, UTOP)]
    # the stream, across the whole jungle (the edges: knee-deep; the middle: swimming, deep in
    # its pools)
    for x in range(X0, X1):
        for y in range(56, 84):
            k = stream_kind(x, y)
            if k is None:
                continue
            if k == 0:
                cells[x][y] = [(0, ZTOP, FOREST)]
            elif k == 1:
                cells[x][y] = [(-0.45, ZTOP, EDGE)]
            else:
                cells[x][y] = [(-3.0 if deep(x) else -1.1, ZTOP, BED)]
    # the stake pits
    for (x0, x1, y0, y1) in PITS:
        for x in range(x0, x1):
            for y in range(y0, y1):
                cells[x][y] = [(-1.2, ZTOP, SPIKE)]
    # the hollow trees: a trunk three cells across, hollow inside, its door east
    for (x0, x1, y0, y1) in (TREE, TREE2):
        set_material(x0, x1, y0, y1, 'T_BARK')
        for x in range(x0, x1):
            for y in range(y0, y1):
                cells[x][y] = [(7.0, ZTOP, BARKTOP)]
        cells[x0 + 1][y0 + 1] = [(0, 2.4, HOLLOW), (7.0, ZTOP, BARKTOP)]
        cells[x0 + 2][y0 + 1] = [(0, 2.0, HOLLOW), (7.0, ZTOP, BARKTOP)]
    # the ruins: old stone blocks in the north-west and north-east clearings
    for (rx0, rx1, ry0, ry1, z) in RUINS:
        set_material(rx0, rx1, ry0, ry1, 'T_ZIGWALL')
        for x in range(rx0, rx1):
            for y in range(ry0, ry1):
                cells[x][y] = [(z, ZTOP, RUIN)]
    # the jungle all round, and the paths through it
    dmz_build(floor=FOREST)
    # the canopy: boxes high up that shade the light map, with gaps between them (the light
    # falls through in patches)
    cr = random.Random(2024)
    for x in range(0, W, 2):
        for y in range(0, H, 2):
            if cr.random() < 0.55:
                OCC.append((x - 0.3, x + 2.3, y - 0.3, y + 2.3, 8.0, 8.4))
    place_things()


# the islands (map cells): in the start, the middle, the west, the ruins, the north-east and the
# arch's clearings
ISLANDS = [(60, 64, 18, 22), (70, 73, 22, 25), (56, 60, 46, 50), (64, 68, 44, 48), (76, 79, 50, 53),
           (24, 27, 20, 24), (30, 33, 26, 29), (102, 105, 16, 20), (26, 30, 56, 59), (32, 35, 52, 55),
           (101, 104, 55, 58), (24, 26, 92, 94), (36, 38, 94, 97), (108, 111, 100, 103),
           (90, 93, 92, 95), (58, 61, 116, 119), (72, 75, 114, 117), (20, 22, 110, 113)]

WATERZ = -0.3
POOL = (X0, X1, 56, 84)
SHALLOWS = []
ARCHX = T(28)                               # the arch's middle, at the jungle's north edge
ALTAR = (71.0, 135.0)                       # (not used here: the way out is EXIT)
EXIT = (69.0, 73.0, 133.5, 136.5, -0.5)     # x0, x1, y0, y1, the lowest z
EXITGLOW = (71.0, 135.0, 0.0)
# the arch's five sockets, on its lintel's south face (lit one by one as talismans are found)
SOCKETS = [(ARCHX - 1.6 + 0.8 * i, Y1 - 1.55, 3.95) for i in range(5)]

SUN = np.array((0.3, -0.4, 0.86))
SUN /= np.linalg.norm(SUN)
torches = []
VOIDZ = -10.0
AMB = 0.24


def shrine(cx, cy):
    # a little stone shrine, its top at 0.75 (a talisman on it)
    box(cx - 0.42, cx + 0.42, cy - 0.42, cy + 0.42, 0, 0.6, 'T_STONEBODY', faces='+x -x +y -y', light=200)
    box(cx - 0.55, cx + 0.55, cy - 0.55, cy + 0.55, 0.6, 0.75, 'T_CARVED', light=210)


def broken_shrine(cx, cy, k):
    # one long fallen over: its base, its top lying beside it
    box(cx - 0.42, cx + 0.42, cy - 0.42, cy + 0.42, 0, 0.3 + 0.1 * (k % 3), 'T_STONEBODY', faces='+x -x +y -y +z',
        light=190)
    dx, dy = ((0.9, 0.2), (-0.3, 0.9), (-0.9, -0.3), (0.2, -0.9))[k % 4]
    box(cx + dx - 0.55, cx + dx + 0.55, cy + dy - 0.55, cy + dy + 0.55, 0, 0.15, 'T_CARVED', light=190)


SHRINES = [TP(8.0, 8.5), TP(49.5, 8.5), TP(31.0, 19.5), (83.0, 79.6), TP(47.5, 44.5)]
BROKEN = [(68.0, 25.0), (30.0, 30.0), (100.0, 24.0), (60.0, 52.0), (28.0, 60.0), (104.0, 58.0), (32.0, 90.0),
          (98.0, 96.0), (64.0, 118.0), (22.0, 114.0), (103.0, 114.0)]
IDOL = (T(38) - 38, T(19) - 19)             # (the fallen idol: moved with the thicket)


def build_props():
    for (cx, cy) in SHRINES:
        shrine(cx, cy)
    for k, (cx, cy) in enumerate(BROKEN):
        broken_shrine(cx, cy, k)
    # the stone arch: two pillars, the lintel (the sockets in its face)
    a0, yy = ARCHX - 2.8, Y1 - 1.4
    for x in (a0, a0 + 4.8):
        box(x, x + 0.8, yy, yy + 0.8, 0, 3.6, 'T_CARVED', light=200)
    box(a0, a0 + 5.6, yy, yy + 0.8, 3.6, 4.4, 'T_CARVED', light=200)
    box(a0 - 0.2, a0 + 5.8, yy - 0.1, yy + 0.9, 4.4, 4.6, 'T_STONEBODY', light=190)
    # the hunters' beams over the paths (their logs swing from them)
    for (lx, ly, hw) in LOGS:
        box(lx - hw - 0.1, lx + hw + 0.1, ly - 0.15, ly + 0.15, 3.6, 3.9, 'T_BARK', light=170)
    # the fallen idol in the thicket: lying on its back, its arm out (the bracelet on its wrist)
    ix, iy = IDOL
    box(39.0 + ix, 41.6 + ix, 20.3 + iy, 21.3 + iy, 0, 0.55, 'T_STONEBODY', light=190)
    box(41.6 + ix, 42.5 + ix, 20.4 + iy, 21.2 + iy, 0, 0.8, 'T_CARVED', light=200)
    box(39.8 + ix, 40.2 + ix, 21.3 + iy, 22.4 + iy, 0, 0.3, 'T_STONEBODY', light=190)
    box(39.3 + ix, 39.9 + ix, 19.9 + iy, 20.3 + iy, 0, 0.3, 'T_STONEBODY', light=190)
    # toppled statues in the ruins (no bracelets on these)
    for (sx, sy, sw) in ((30.0, 88.0, 1), (102.0, 92.0, 0), (38.0, 100.0, 1)):
        if sw:
            box(sx, sx + 2.6, sy, sy + 1.0, 0, 0.55, 'T_STONEBODY', light=185)
            box(sx + 2.6, sx + 3.5, sy + 0.1, sy + 0.9, 0, 0.8, 'T_CARVED', light=195)
        else:
            box(sx, sx + 1.0, sy, sy + 2.6, 0, 0.55, 'T_STONEBODY', light=185)
            box(sx + 0.1, sx + 0.9, sy + 2.6, sy + 3.5, 0, 0.8, 'T_CARVED', light=195)
    # stepping stones across the stream (two crossings)
    for sx in (91.0, 28.0):
        y0 = yc(sx) - 4.0
        for k in range(12):
            y = y0 + 0.35 + 0.7 * k
            if stream_kind(int(sx), int(y)) in (1, 2):
                box(sx - 0.35, sx + 0.35, y - 0.3, y + 0.3, -3.0, 0.02, 'T_STONEBODY', faces='+x -x +y -y +z', light=190)


def palm_top(i):
    tx, ty = palms[i]
    r = random.Random(600 + i)
    a = r.uniform(0, 2 * math.pi)
    ht, bow = r.uniform(5.6, 7.0), r.uniform(0.7, 1.5)
    return tx + math.cos(a) * bow, ty + math.sin(a) * bow, ht


def coconut(r=0.13):
    q0 = len(quads)
    ball(r, 'T_COCONUT', kind='mover', lm=False, light=255, uvmode='local')
    for q in quads[q0:]:
        q['p0'] = q['p0'] + np.array((0, 0, r))


def branch():
    # a dead branch falling: a crooked length of bark
    box(-0.9, 0.9, -0.07, 0.07, 0, 0.14, 'T_BARK', kind='mover', lm=False, light=255, uvmode='local')
    box(0.2, 0.6, -0.05, 0.35, 0, 0.1, 'T_BARK', kind='mover', lm=False, light=255, uvmode='local')


def open_cell(x, y):
    c = cells[int(x)][int(y)]
    return c and min(i[0] for i in c) <= 0 and c[0][2] in (FOREST, DRY)


# the hunters' logs: x, y (over a path running north-south), half its length
LOGS = [(66.0, 35.0, 1.9), (76.0, 36.0, 1.9), (108.0, 44.0, 1.9), (65.0, 110.0, 2.9)]


def build_movers():
    # the arch's slab: it sinks once five talismans are found
    mover(0, gate_quads(ARCHX - 2, ARCHX + 2, Y1 - 1.0, Y1 - 0.7, 3.6), ARCHX, Y1 - 0.85, -3.6, 0, 0, need=PH_QUOTA)
    # the thicket's vines, over the way in to the fallen idol
    vx = T(43.5)
    mover(3, lambda: face(0, 1, vx, (THICKET[2] + 2, THICKET[2] + 6), (0, 2.6), 'T_VINES', kind='vine', lm=False,
                          light=255, uvmode='local'), vx, THICKET[2] + 4, -100, 0, 0)
    # the hunters' logs: they swing along the paths
    for (lx, ly, hw) in LOGS:
        def log(hw=hw):
            box(-hw, hw, -0.22, 0.22, -2.92, -2.48, 'T_BARK', kind='mover', lm=False, light=255, uvmode='local')
            for x in (-hw + 0.4, hw - 0.4):
                box(x - 0.03, x + 0.03, -0.03, 0.03, -2.5, 0, 'T_PLANK', kind='mover', lm=False, light=255,
                    uvmode='local')
        mover(6, log, lx, ly, 0, 0, 3.6, trig=(hw, 0, 0), size=0.25, length=2.7, spin=55, dirn=1, dmg=15, rate=2.6)
    # dead branches falling on the paths
    for (bx, by, d) in BRANCHES:
        mover(4, branch, bx, by, 0, 4.8, 4.8, trig=(bx, by, 1.0), size=0.5, dmg=9, delay=d)
    # coconuts falling as you pass under the palms (those whose crowns are over open ground)
    n = 0
    for i in range(len(palms)):
        cx, cy, ht = palm_top(i)
        if n < 12 and open_cell(cx, cy):
            mover(4, coconut, cx, cy, 0, ht - 0.45, ht - 0.45, trig=(cx, cy, 1.1), size=0.25, dmg=6, delay=10)
            n += 1
    # the leaves over the stake pits
    for (x0, x1, y0, y1) in PITS:
        mover(8, lambda x0=x0, x1=x1, y0=y0, y1=y1: face(2, 1, 0.0, (x0, x1), (y0, y1), 'T_LEAFY', kind='mover',
                                                         lm=False, light=200, uvmode='local'),
              (x0 + x1) / 2, (y0 + y1) / 2, -1.3, 0, 0, size=1.0, length=1.5, surf=0x83)


# the hazards that aren't movers: thorn thickets (placed with the plants), and the dry grass
# that catches fire (one at its far corner flares up as you come in, and the rest catch from
# it, toward you, then burn out)
hazards = []
plates = []

# the jungle's trees (many stand in the undergrowth: their crowns over it), palms by the
# clearings
OLDTREES = [(2.0, 2.0), (12.0, 2.5), (20.0, 3.0), (36.0, 2.5), (54.0, 2.0), (2.5, 14.0), (14.5, 10.0), (18.0, 13.0),
            (24.0, 12.0), (32.0, 12.0), (38.0, 9.5), (42.0, 14.0), (54.0, 14.0), (17.0, 19.5), (38.0, 17.0),
            (2.0, 23.0), (15.5, 23.5), (18.5, 25.0), (36.5, 25.5), (42.5, 26.0), (54.0, 24.0), (1.5, 37.0),
            (18.0, 37.0), (22.0, 35.5), (31.5, 36.5), (42.0, 35.5), (54.0, 36.0), (2.0, 49.0), (9.0, 50.0),
            (18.0, 49.5), (37.0, 49.5), (46.0, 50.0), (54.0, 49.0), (20.0, 58.0), (36.0, 58.0), (54.0, 58.0),
            (2.0, 58.0), (11.0, 56.0), (45.0, 56.0), (33.0, 28.0), (21.0, 27.5)]
trees, palms = [], []
FALLEN = [(52.4, yc(53.4) - 5.0, 54.4, yc(53.4) + 5.0, -0.2, 0.28, True),       # across the stream: slippery
          (95.5, yc(96.0) - 5.0, 96.5, yc(96.0) + 5.0, -0.2, 0.28, True),
          (51.0, 44.0, 51.0, 48.5, 0, 0.42), (37.0, 100.0, 40.0, 96.0, 0, 0.4), (110.0, 87.0, 112.5, 95.0, 0, 0.38),
          (18.0, 18.0, 18.0, 22.0, 0, 0.35), (77.5, 117.5, 77.5, 120.0, 0, 0.4), (84.0, 30.0, 88.0, 31.0, 0, 0.36),
          (22.0, 60.0, 24.5, 57.5, 0, 0.4), (60.0, 24.0, 63.0, 25.5, 0, 0.33), (102.0, 112.0, 102.0, 116.0, 0, 0.4),
          (44.0, 116.5, 48.0, 117.5, 0, 0.35), (70.0, 98.0, 73.0, 101.0, 0, 0.32)]
ROOTS = [(cx, cy, 0.75, 0.55) for (cx, cy) in SHRINES] + [
    (TREE[0] + 1.5, TREE[2] + 1.5, 1.2, 1.5), (TREE2[0] + 1.5, TREE2[2] + 1.5, 1.2, 1.5),
    (RB0[0] + 1.0, RB0[2] + 1.0, 1.6, 1.0), (98.0, 89.0, 1.4, 1.0), (111.0, 97.0, 1.2, 1.0),
    (27.0, 85.0, 1.4, 1.0), (35.0, 101.0, 1.2, 0.6)]

BRANCHES, HELICONIAS, BROMELIADS, TREEFERNS, TAROS, BANANAS, LIANAS, FERNSPOTS = [], [], [], [], [], [], [], []


def _avoid():
    a = SHRINES + BROKEN + [(s[0], s[1]) for s in SAVES] + [(p[1], p[2]) for p in pickups] + \
        [(e[0], e[1]) for e in enemies] + [(TREE[0] + 1.5, TREE[2] + 1.5), (TREE2[0] + 1.5, TREE2[2] + 1.5)] + \
        [(START[0], START[1])]
    for (x0, x1, y0, y1) in PITS:
        a += [(x0 + 0.5 + i, y0 + 0.5 + j) for i in range(x1 - x0) for j in range(y1 - y0)]
    for (lx, ly, hw) in LOGS:
        a += [(lx, ly + k) for k in (-2, -1, 0, 1, 2)]
    # (the way in through the thicket's vines to the fallen idol: kept clear, nothing put in
    # it; a thorn bush had been, and no one could get past)
    vx = T(43.5)
    a += [(x + 0.5, y + 0.5) for x in range(int(40 + IDOL[0]) - 1, int(vx) + 4) for y in range(THICKET[2] + 1,
                                                                                         THICKET[2] + 7)]
    return a


def _spots(n, seed, avoid, near_wall=True, sep=1.4, kinds=(None,), region=None):
    # n places on open forest floor (by a wall of undergrowth if near_wall), apart, out of the
    # way of what's listed
    r = random.Random(seed)
    out = []
    tries = 0
    while len(out) < n and tries < 60000:
        tries += 1
        if region:
            x, y = r.uniform(region[0], region[1]), r.uniform(region[2], region[3])
        else:
            x, y = r.uniform(X0 + 1, X1 - 1), r.uniform(Y0 + 1, Y1 - 1)
        c = cells[int(x)][int(y)]
        if not c or c[0][0] != 0 or c[0][2] is not FOREST:
            continue
        if near_wall:
            nb = [cells[int(x) + dx][int(y) + dy] for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            if not any(q[0][0] > 1 for q in nb):
                continue
            fx_, fy_ = x - int(x), y - int(y)        # (close to that wall)
            if min(fx_, 1 - fx_, fy_, 1 - fy_) > 0.3:
                continue
        if any((x - a) ** 2 + (y - b) ** 2 < sep ** 2 for (a, b) in out + avoid):
            continue
        out.append((round(x, 2), round(y, 2)))
    assert len(out) == n, (seed, len(out), n)
    return out


def place_things():
    # once the cells are made: the trees, the palms, the thorns, the fires, the branches, the
    # plants by the walls of the clearings and paths, the creatures and things added
    global trees, palms, BRANCHES, HELICONIAS, BROMELIADS, TREEFERNS, TAROS, BANANAS, LIANAS, FERNSPOTS
    avoid = _avoid()
    # the fires: a field of dry grass, six by four
    for j in range(4):
        for i in range(6):
            fx_, fy_ = DRYC[1] - 2.5 - 3.4 * i, DRYC[3] - 3.0 - 3.4 * j
            first = (i == 0 and j == 0)
            hazards.append(dict(kind='fire', x=fx_, y=fy_, z=0.0, r=1.2, h=1.6, dmg=10, embers=4,
                                trig=7.0 if first else 0, spread=not first, burnout=True))
    # the thorns: the first jungle's six (in the east path and the north-east), and more
    for (tx, ty, rx, ry) in ((82.0, 21.1, 0.7, 0.9), (88.0, 18.9, 0.7, 0.9), (94.0, 21.1, 0.7, 0.9),
                             (92.0, 90.0, 0.8, 0.6), (113.0, 93.0, 0.6, 0.9), (99.0, 102.8, 0.9, 0.5)):
        hazards.append(dict(kind='thorns', x=tx, y=ty, z=0, rx=rx, ry=ry, h=1.3, dmg=5))
    for (tx, ty) in _spots(18, 81, avoid, sep=6.0):
        hazards.append(dict(kind='thorns', x=tx, y=ty, z=0, rx=0.7, ry=0.7, h=1.25, dmg=5))
    avoid += [(h['x'], h['y']) for h in hazards]
    # the branches over the paths
    BRANCHES = [(x, y, 8 + 3 * (k % 3)) for k, (x, y) in enumerate(_spots(12, 82, avoid, near_wall=False, sep=7.0))]
    avoid += [(b[0], b[1]) for b in BRANCHES]
    # the trees: the first jungle's (most in the undergrowth), and more by the clearings; in the
    # undergrowth further in, cheap ones (only their crowns show)
    trees = [TP(x, y) for (x, y) in OLDTREES if not in_dmz(int(T(x)), int(T(y)))] + _spots(12, 83, avoid, sep=3.0)
    avoid += trees
    palms = _spots(16, 84, avoid, sep=3.0)
    avoid += palms
    r = random.Random(85)
    for x in range(X0, X1):
        for y in range(Y0, Y1):
            c = cells[x][y]
            if c and c[0][2] is UTOP and r.random() < 0.025:
                DMZTREES.append((x + r.uniform(0.2, 0.8), y + r.uniform(0.2, 0.8), c[0][0], 1 if r.random() < 0.2 else 0))
    # the plants by the walls
    p = _spots(300, 77, avoid)
    TREEFERNS = [(x, y, 0.0) for (x, y) in p[0:44]]
    HELICONIAS = [(x, y, 0.0) for (x, y) in p[44:72]]
    BROMELIADS = [(x, y, 0.0) for (x, y) in p[72:132]]
    TAROS = [(x, y, 0.0, 1.6) for (x, y) in p[132:172]]
    BANANAS = [(x, y, 0.0) for (x, y) in p[172:196]]
    FERNSPOTS = p[196:300]
    LIANAS = [(x, y, r_, 7.5) for (x, y), r_ in zip(_spots(70, 78, avoid + p, near_wall=False, sep=1.4),
                                                     [1.2, 0.6, 2.0, 1.5, 0.8] * 14)]
    # more creatures, in the open, and the herbs and fruit added
    sp = _spots(26, 86, avoid, near_wall=False, sep=5.0)
    kinds = [0] * 6 + [1] * 5 + [10] * 3 + [9] * 2 + [18] * 3 + [17] * 3 + [10] * 3 + [3]
    for k, ((x, y), ty) in enumerate(zip(sp, kinds)):
        if ty == 3:                     # (the second jaguar: in the north-east ruins, its birds by it)
            x, y = 104.0, 95.0
        enemies.append((x, y, 0, ty, 0))
    for (bx, by, z) in ((100.5, 91.0, 0.8), (110.6, 97.0, 1.2), (96.5, 89.0, 1.4)):
        enemies.append((bx, by, z, 10, 0))
    ex = _spots(5, 87, avoid + sp, near_wall=False, sep=6.0)
    for k, (x, y) in enumerate(ex):
        pickups.append((4 if k < 2 else 0, x, y, 0))


def ferns_list():
    return [(x, y, 0.0, 1.0 if i % 3 else 1.7) for i, (x, y) in enumerate(FERNSPOTS)]


def static_extra():
    return []


# the enemies: x, y, z (its feet), type (0 viper, 1 creeper, 3 jaguar; the harmless: 9 deer,
# 10 parrot, 17 butterflies, 18 peacock), flags; the first jungle's, and more (place_things)
enemies = [TP(7.0, 5.5) + (0, 0, 0), TP(11.0, 24.5) + (0, 0, 0), TP(50.5, 23.5) + (0, 0, 0), TP(22.5, 44.5) + (0, 0, 0),
           TP(48.0, 6.5) + (0, 1, 0), TP(23.5, 19.5) + (0, 1, 0), TP(44.5, 42.0) + (0, 1, 0),
           TP(10.0, 43.5) + (0, 3, 0),
           TA(6.0, 41.4, 5, 40) + (1.6, 10, 0), TA(12.6, 39.0, 12, 38) + (1.2, 10, 0), TA(4.5, 45.0, 4, 44) + (1.0, 10, 0),
           TP(50.0, 46.5) + (0, 10, 0),
           TP(47.0, 40.5) + (0, 9, 0),
           TP(31.5, 21.5) + (0, 18, 0), TP(41.5, 44.5) + (0, 18, 0),
           TP(51.0, 7.0) + (0.0, 17, 0), TP(47.5, 21.0) + (0.0, 17, 0), TP(24.0, 53.5) + (0.0, 17, 0)]
pickups = [
    (1,) + SHRINES[0] + (0.75,),        # the south-west shrine
    (1,) + SHRINES[1] + (0.75,),        # the south-east shrine
    (1,) + SHRINES[2] + (0.75,),        # the middle clearing's
    (1, TREE[0] + 1.5, TREE[2] + 1.5, 0.0),     # in the hollow tree
    (1,) + SHRINES[3] + (0.75,),        # across the stream, in the bay
    (1, RB0[0] + 1.0, RB0[2] + 1.0, RB0[4]),    # on the ruins' block
    (1,) + SHRINES[4] + (0.75,),        # the north-east shrine
    (2, 40.0 + IDOL[0], 22.15 + IDOL[1], 0.3),  # the relic: the fallen idol's wrist
    (3, DRYC[0] + 1.6, DRYC[3] - 1.4, 0),       # a totem, in the dry grass's corner
    (4,) + TP(12.0, 4.0) + (0,), (4,) + TP(52.3, 24.2) + (0,), (4,) + TP(4.2, 46.3) + (0,),
    (0,) + TP(24.0, 8.2) + (0,), (0,) + TP(35.3, 17.0) + (0,), (0,) + TP(50.5, 39.0) + (0,), (0,) + TP(16.0, 46.2) + (0,),
    (4, TREE2[0] + 1.5, TREE2[2] + 1.5, 0.0),   # (in the other hollow tree: a herb)
]
darts = []
HEAR = []
HEARZ = 2.5
DARTLEN = 2.9

START = (60.5, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(65.5, 20.0, 0.0, 16384), (62.8, 54.0, 0.0, 16384), (65.0, 79.0, 0.0, 16384), (56.0, 114.0, 0.0, 16384),
         (26.0, 30.0, 0.0, 16384), (108.0, 30.0, 0.0, 16384)]
