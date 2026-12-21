#!/usr/bin/env python3
# swamp.py - phase 5 of Vinecrown, the swamp (python3 vinegen.py outdir swamp.py). Out of the
# caves' shaft, a mangrove swamp under a grey-green mist at dusk: water of every depth over
# mud, hummocks and islands, reed beds, sinking mud flats, an old boardwalk on stilts (planks
# that give way), dead trees that topple across the channels, pockets of swamp gas that burst
# into flame, a drowned shrine in a deep pool (the lotus crown on its altar), and the old
# causeway out to the north, its gate opened by six of the eight lotus seals. You start on
# the landing at the south end.
#
# The water: drawn at its top, z 0 (WATERSHOW), over a floor at every depth. Murkier is
# deeper (MURK darkens what is under it):
#   a hummock, a root, the boardwalk: dry (0.05 to 0.45 up)
#   ankle-deep (-0.08): nothing
#   knee-deep (-0.25, surface 4): 3/4 as fast
#   waist-deep (-0.45, surface 6): half as fast, no jumping
#   deep (-1.4): swimming (WATERZ, the height you swim at, is -0.22: your middle under it).
# Deep water is always ringed by waist-deep, so you can climb out anywhere.
# Run inside vinegen.py: its names (cells, mover, f_tube, ...) are this file's too.

PHASENUM = 5
DMZ = 14
VW, VH = 100, 100           # the swamp itself (x 14-114, y 14-114)
W, H = VW + 2 * DMZ, VH + 2 * DMZ
X0, Y0, X1, Y1 = DMZ, DMZ, DMZ + VW, DMZ + VH

PH_NAME = 'THE SWAMP'
PH_DESC = 'MANGROVES, MIST AND WATER OF EVERY DEPTH'
PH_TNAME = 'LOTUS SEALS'
PH_TTEX = ('T_SEAL', 0.4, 0.4, 32, 32)
PH_RTEX = ('T_CROWN', 0.55, 0.55, 32, 32)      # the relic: the lotus crown
PH_MSTART = 'FIND 6 LOTUS SEALS. THE OLD CAUSEWAY LEADS OUT NORTH'
PH_MFOUND = 'A LOTUS SEAL!'
PH_MOPEN = 'THE GATE ON THE CAUSEWAY HAS OPENED'
PH_QUOTA = 6
PH_NEXT = 6
PH_TVALUE = 600
PH_RVALUE = 3000
PH_TSOUND = 1

ZDEEP, ZWAIST, ZKNEE, ZANKLE = -1.4, -0.45, -0.25, -0.08
WATERSHOW = 0.0             # (the water drawn here)
WATERZ = -0.22              # (you swim with your middle below this)
FLOATZ = -0.11              # (a crocodile floats with its middle here: its eyes just out)
MURK = (0.0, 0.9, 0.3)      # (under the water, darker the deeper)
VOIDZ = -10.0
ZCAUSE = 0.55               # the causeway's top

LAND = dict(f='T_FOREST', c=None, w=None, s=0)
HUMMOCK = dict(f='T_MOSS', c=None, w=None, s=0)
ANKLE = dict(f='T_SILT', c=None, w=None, s=0)
KNEE = dict(f='T_MUD', c=None, w=None, s=4)
WAIST = dict(f='T_MURK', c=None, w=None, s=6)
DEEP = dict(f='T_MURK', c=None, w=None, s=0)
MUDF = dict(f='T_MUD', c=None, w=None, s=3)
UNDER = dict(f='T_MURK', c='T_PLANK', w=None, s=0)      # (under the boardwalk: its underside)
DECK = dict(f='T_PLANK', c=None, w=None, s=0)
SUNKDECK = dict(f='T_PLANK', c=None, w=None, s=4)
CAUSE = dict(f='T_STONEFLOOR', c=None, w=None, s=0)
SHRW = dict(f='T_STONEDARK', c=None, w=None, s=0)
DMZF = dict(f='T_MUD', c=None, w=None, s=0)
DECKLO, DECKHI = 0.15, 0.25  # the boardwalk's planks, under and top


def yc1(x):
    # the deep channel across the middle, west to east: its middle's y at x
    return 52.0 + 6.0 * math.sin(x / 9.0)


def xc2(y):
    # the deep channel down the east side, from the north-east into the first: its x at y
    return 98.0 + 4.0 * math.sin(y / 8.0)


DSH = (88, 84)              # the drowned shrine's middle (its pool round it)
MUDS = [(34, 34, 6.5), (80, 40, 4.5)]                   # the sinking mud flats: x, y, radius
REEDS = [(40, 82, 6.0), (88, 26, 5.0), (24, 62, 4.5), (74, 104, 4.0), (106, 70, 3.5)]
ISLES = [(23, 23, 3.0), (106, 40, 2.6), (52, 68, 2.6), (106, 98, 3.0), (20, 102, 3.0), (46, 102, 2.5)]
# the boardwalk: its runs (x0, y0, x1, y1: a line of cells, one wide), on stilts; SUNK the run
# that has sunk under the water, knee-deep
BOARD = [(64, 22, 64, 74), (36, 74, 64, 74), (64, 74, 84, 74), (36, 74, 36, 92), (64, 30, 86, 30)]
SUNK = (40, 40, 56, 40)
# the planks that give way (cells of the boardwalk: the mover is their deck)
LOOSE = [(64, 56), (64, 57), (76, 74), (77, 74), (80, 30), (36, 84)]
CX0, CX1 = 62, 66           # the causeway's cells, x
CY0 = 98                    # it starts here (its foot's steps south of it)
GATEY = Y1 + 3              # the gate across it, in the north DMZ
EXIT = (CX0, CX1, Y1 + 7.0, Y1 + 10.0, ZCAUSE - 0.5)
EXITGLOW = ((CX0 + CX1) / 2, Y1 + 8.5, ZCAUSE)
ALTAR = ((CX0 + CX1) / 2, Y1 + 8.5)
DMZPATHS = [(62, 67, 2, Y0 + 1), (CX0, CX1, Y1 - 1, H - 2)]
POOL = (X0, X1, Y0, Y1)
SHALLOWS = []
FALLS = []


def _dist(x, y, c):
    return math.hypot(x + 0.5 - c[0], y + 0.5 - c[1])


def _seg_cells(x0, y0, x1, y1):
    out = []
    if x0 == x1:
        for y in range(min(y0, y1), max(y0, y1) + 1):
            out.append((x0, y))
    else:
        for x in range(min(x0, x1), max(x0, x1) + 1):
            out.append((x, y0))
    return out


BOARDCELLS = sorted(set(c for b in BOARD for c in _seg_cells(*b)))
SUNKCELLS = _seg_cells(*SUNK)

# the dead trees that topple: their foot (x, y), the way they fall (dirn 0 about y, toward +x;
# 1 about x, a minus spin toward +y), length, the trigger (where you would be under it)
TOPPLE = []
for _x in (30, 47, 81):
    _y = int(yc1(_x + 0.5) - 4.0)
    TOPPLE.append(dict(x=_x + 0.5, y=_y + 0.5, dirn=1, spin=-90.0, length=7.0, trig=(_x + 0.5, yc1(_x + 0.5) - 1.6)))
for _y in (24, 66):
    _x = int(xc2(_y + 0.5) - 4.0)
    TOPPLE.append(dict(x=_x + 0.5, y=_y + 0.5, dirn=0, spin=90.0, length=7.0, trig=(xc2(_y + 0.5) - 1.6, _y + 0.5)))


def build_level():
    n1 = vnoise(W, H, 12, 5101)
    n2 = vnoise(W, H, 5, 5102)
    n3 = vnoise(W, H, 3, 5103)
    depth = {}                  # (x, y): its floor's height (the swamp's cells)
    kind = {}                   # (x, y): what it is
    for x in range(X0, X1):
        for y in range(Y0, Y1):
            v = 0.7 * n1[y, x] + 0.3 * n2[y, x]
            if v < 0.3:
                k = 'deep'
            elif v < 0.42:
                k = 'waist'
            elif v < 0.54:
                k = 'knee'
            elif v < 0.64:
                k = 'ankle'
            else:
                k = 'dry'
            kind[(x, y)] = k
    # the channels, deep
    for x in range(X0, X1):
        c = yc1(x + 0.5)
        for y in range(int(c - 2), int(c + 3)):
            if abs(y + 0.5 - c) < 1.8:
                kind[(x, y)] = 'deep'
            elif abs(y + 0.5 - c) < 3.2 and kind[(x, y)] in ('dry', 'ankle'):
                kind[(x, y)] = 'knee'
    for y in range(Y0, 92):
        c = xc2(y + 0.5)
        for x in range(int(c - 3), int(c + 4)):
            if X0 <= x < X1:
                if abs(x + 0.5 - c) < 1.4:
                    kind[(x, y)] = 'deep'
    # the shrine's pool
    for x in range(DSH[0] - 9, DSH[0] + 10):
        for y in range(DSH[1] - 9, DSH[1] + 10):
            d = _dist(x, y, (DSH[0] + 0.5, DSH[1] + 0.5))
            if d < 7.2:
                kind[(x, y)] = 'deep'
            elif d < 8.5 and kind[(x, y)] == 'dry':
                kind[(x, y)] = 'ankle'
    # the mud flats, the reed beds, the islands
    for (cx, cy, r) in MUDS:
        for x in range(int(cx - r - 1), int(cx + r + 2)):
            for y in range(int(cy - r - 1), int(cy + r + 2)):
                d = _dist(x, y, (cx + 0.5, cy + 0.5))
                if d < r:
                    kind[(x, y)] = 'mud'
                elif d < r + 1.2 and kind[(x, y)] in ('deep', 'waist'):
                    kind[(x, y)] = 'knee'
    for (cx, cy, r) in REEDS:
        for x in range(int(cx - r - 1), int(cx + r + 2)):
            for y in range(int(cy - r - 1), int(cy + r + 2)):
                if _dist(x, y, (cx + 0.5, cy + 0.5)) < r + 1.0 * n3[y, x] - 0.3:
                    kind[(x, y)] = 'reed'
    for (cx, cy, r) in ISLES:
        for x in range(int(cx - r - 2), int(cx + r + 3)):
            for y in range(int(cy - r - 2), int(cy + r + 3)):
                d = _dist(x, y, (cx + 0.5, cy + 0.5))
                if d < r:
                    kind[(x, y)] = 'isle'
                elif d < r + 1.5 and kind[(x, y)] in ('deep', 'waist'):
                    kind[(x, y)] = 'knee'
    # the toppling trees' feet and where they land: hummocks
    for t in TOPPLE:
        fx_, fy_ = t['x'], t['y']
        ex = fx_ + (t['length'] - 0.8 if t['dirn'] == 0 else 0)
        ey = fy_ + (t['length'] - 0.8 if t['dirn'] == 1 else 0)
        for (cx, cy) in ((fx_, fy_), (ex, ey)):
            for x in range(int(cx) - 1, int(cx) + 2):
                for y in range(int(cy) - 1, int(cy) + 2):
                    kind[(x, y)] = 'isle'
    # the landing at the south, the causeway's foot at the north
    for x in range(58, 71):
        for y in range(Y0, 22):
            kind[(x, y)] = 'land'
    for x in range(57, 72):
        for y in range(91, CY0):
            if kind[(x, y)] != 'land':
                kind[(x, y)] = 'land' if abs(x - 63.5) < 5 or y > 93 else 'isle'
    # deep water is ringed by waist-deep (you can always climb out)
    for (x, y), k in list(kind.items()):
        if k != 'deep':
            continue
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                n = (x + dx, y + dy)
                if n in kind and kind[n] not in ('deep', 'waist'):
                    kind[n] = 'waist'
    # each cell's floor
    for (x, y), k in kind.items():
        v = 0.7 * n1[y, x] + 0.3 * n2[y, x]
        if k == 'deep':
            z, at = ZDEEP - 0.25 * (0.3 - min(v, 0.3)) / 0.3, DEEP
        elif k == 'waist':
            z, at = ZWAIST, WAIST
        elif k == 'knee':
            z, at = ZKNEE, KNEE
        elif k == 'reed':
            z, at = ZKNEE, KNEE
        elif k == 'ankle':
            z, at = ZANKLE, ANKLE
        elif k == 'mud':
            z, at = 0.03, MUDF
        elif k == 'isle':
            z, at = 0.2, HUMMOCK
        elif k == 'land':
            z, at = 0.15, LAND
        else:                               # (dry: a hummock rising to its middle, in steps)
            z, at = round(0.08 + 0.05 * int(7 * min(1.0, (v - 0.64) / 0.3)), 2), HUMMOCK
        depth[(x, y)] = round(z, 2)
        kind[(x, y)] = k
        cells[x][y] = [(round(z, 2), ZTOP, at)]
    # (a dry cell next to ankle-deep or lower: at most 0.25 up from it, so it can be climbed)
    for _ in range(4):
        for (x, y), z in list(depth.items()):
            if z <= 0.05:
                continue
            lo = min(depth.get((x + dx, y + dy), z) for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if z - lo > 0.4:
                z = round(lo + 0.4, 2)
                depth[(x, y)] = z
                cells[x][y] = [(z, ZTOP, cells[x][y][0][2])]
    set_material(0, W, 0, H, 'T_MUD')
    # the boardwalk: planks on stilts over the water (you can stand under it only where it is
    # high enough: it isn't, anywhere), a sunken run under the water
    for (x, y) in BOARDCELLS:
        z = depth[(x, y)]
        if (x, y) in LOOSE:
            continue
        if z < DECKLO - 0.05:
            cells[x][y] = [(z, DECKLO, UNDER), (DECKHI, ZTOP, DECK)]
        else:
            cells[x][y] = [(DECKHI, ZTOP, DECK)]
        material[x][y] = TX['T_PLANK']
    for (x, y) in SUNKCELLS:
        cells[x][y] = [(-0.3, ZTOP, SUNKDECK)]
        depth[(x, y)] = -0.3
        material[x][y] = TX['T_PLANK']
    # the drowned shrine: its walls out of the pool, a doorway on the west, its altar
    sx, sy = DSH
    for x in range(sx - 3, sx + 4):
        for y in range(sy - 3, sy + 4):
            ring = max(abs(x - sx), abs(y - sy)) == 3
            if ring and not (x == sx - 3 and abs(y - sy) <= 0):
                cells[x][y] = [(0.9 if (x + y) % 3 else 0.6, ZTOP, SHRW)]
                material[x][y] = TX['T_STONEDARK']
            elif not ring:
                cells[x][y] = [(-1.6, ZTOP, dict(SHRW, f='T_STONEFLOOR'))]
    cells[sx][sy] = [(-1.1, ZTOP, dict(SHRW, f='T_CARVED'))]
    material[sx][sy] = TX['T_CARVED']
    for (x, y) in ((sx - 2, sy - 2), (sx + 2, sy - 2), (sx + 2, sy + 2), (sx - 2, sy + 2)):
        cells[x][y] = [(1.6, ZTOP, SHRW)]
        material[x][y] = TX['T_STONEDARK']
    # the jungle round it (the DMZ), the paths in and out
    dmz_build(floor=DMZF)
    # the causeway: stone, out of the water, broken in one place (tilted slabs), steps up to it
    for x in range(CX0, CX1):
        for y in range(CY0 - 2, H - 2):
            z = ZCAUSE
            if y == CY0 - 2:
                z = 0.25
            elif y == CY0 - 1:
                z = 0.4
            elif y in (104, 106):
                z = 0.25
            elif y == 105:
                z = -0.1
            cells[x][y] = [(z, ZTOP, CAUSE)]
            material[x][y] = TX['T_STONEDARK']
    place_things()


def build_props():
    # the gate's stone posts on the causeway
    for x0 in (CX0 - 0.6, CX1 - 0.1):
        box(x0, x0 + 0.7, GATEY - 0.3, GATEY + 0.8, ZCAUSE, ZCAUSE + 3.2, 'T_STONEDARK', lm=False, light=190)


def tree_quads(r, h, n=7):
    # a dead tree: a bare trunk, round (0, 0, 0), from a little below its foot up h, two
    # broken branches
    def f():
        kw = dict(kind='mover', lm=False, light=255, uvmode='local')
        z0 = -0.25
        ring = [(r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n)) for k in range(n)]
        for k in range(n):
            a, b = ring[k], ring[(k + 1) % n]
            rt = 0.6                        # (narrower to the top)
            p0 = np.array((a[0], a[1], z0))
            quad(p0, np.array((b[0] - a[0], b[1] - a[1], 0)), np.array((a[0] * (rt - 1), a[1] * (rt - 1), h - z0)),
                 'T_DEADWOOD', tri=False, **kw)
        top = np.array((0, 0, h))
        for k in range(n):
            a, b = ring[k], ring[(k + 1) % n]
            pa, pb = np.array((a[0] * 0.6, a[1] * 0.6, h)), np.array((b[0] * 0.6, b[1] * 0.6, h))
            quad(top, pa - top, pb - top, 'T_DEADWOOD', tri=True, **kw)
        bot = np.array((0, 0, z0))              # (its foot closed: the broken stump's end, seen
        for k in range(n):                      # once it lies across the channel)
            a, b = ring[k], ring[(k + 1) % n]
            pa, pb = np.array((a[0], a[1], z0)), np.array((b[0], b[1], z0))
            quad(bot, pb - bot, pa - bot, 'T_DEADWOOD', tri=True, **kw)
        box(-0.07, 0.07, -0.07, 0.07 + 0.9, h * 0.62, h * 0.62 + 0.14, 'T_DEADWOOD', **kw)
        box(-0.06 - 0.7, 0.06, -0.06, 0.06, h * 0.8, h * 0.8 + 0.12, 'T_DEADWOOD', **kw)
    return f


def build_movers():
    # the gate across the causeway: it sinks once six lotus seals are found
    mover(0, gate_quads(CX0, CX1, GATEY + 0.1, GATEY + 0.4, 2.6), (CX0 + CX1) / 2, GATEY + 0.25, ZCAUSE - 2.6, ZCAUSE,
          ZCAUSE, need=PH_QUOTA)
    # the boardwalk's loose planks: they give way a moment after you step on them
    for (x, y) in LOOSE:
        mover(7, block_quads(x, x + 1, y, y + 1, DECKHI - DECKLO, 'T_PLANK'), x + 0.5, y + 0.5, -3.0, DECKHI, DECKLO,
              size=0.5, delay=22)
    # the dead trees that topple when you come near
    for t in TOPPLE:
        z = floor_at(t['x'], t['y']) + 0.2
        mover(10, tree_quads(0.2, t['length']), t['x'], t['y'], 0, 0, z, trig=t['trig'] + (1.7,), size=0.4,
              length=t['length'], spin=t['spin'], dirn=t['dirn'], dmg=18, delay=28, rate=1.1)


def floor_at(x, y):
    c = cells[int(x)][int(y)]
    return c[-1][0] if c else None


SUN = np.array((-0.55, 0.35, 0.42))         # (dusk: the sun low in the west)
SUN /= np.linalg.norm(SUN)
AMB = 0.3
FOG = (0x8A8, 4.0, 3)                       # the grey-green mist: far things fade into it
torches = [(CX0 + 0.35, GATEY - 0.9, ZCAUSE + 1.4), (CX1 - 0.35, GATEY - 0.9, ZCAUSE + 1.4)]
plates = []
darts = []
HEAR = []
HEARZ = 2.5
DARTLEN = 2.9
trees, palms = [], []
TREEFERNS, HELICONIAS, BROMELIADS, LIANAS, FERNSPOTS = [], [], [], [], []
MANGROVES, DEADTREES, REEDSPOTS, LILIES, LOTUSES, TRUNKS = [], [], [], [], [], []
FALLEN = []

# the hazards (filled in place_things: the gas, the sounds)
hazards = []

# the enemies: x, y, z (its feet), type, flags (the ones placed by hand; the rest in
# place_things). 24 a crocodile (afloat), 8 a leech (deep water), 0 a viper, 1 a creeper
enemies = []
pickups = [
    (1, 23.5, 23.5, 0.2),                       # on the south-west island
    (1, 48.5, 40.5, -0.3),                      # on the sunken boardwalk
    (1, 40.5, yc1(40.5), ZDEEP),                # on the channel's floor, deep
    (1, 106.5, 40.5, 0.2),                      # on the island past the east channel
    (1, 88.5, 26.5, ZKNEE),                     # in the reeds, north-east... (the south-east reeds)
    (1, 52.5, 68.5, 0.2),                       # on the island north of the channel
    (1, 20.5, 102.5, 0.2),                      # on the north-west island
    (1, 34.5, 34.5, 0.03),                      # in the middle of the mud flat
    (2, DSH[0] + 0.5, DSH[1] + 0.5, -1.1),      # the relic: on the drowned shrine's altar
    (3, 106.5, 98.5, 0.2),                      # a totem, on the north-east island
    (4, 64.5, 46.5, DECKHI), (4, 36.5, 90.5, DECKHI), (4, 46.5, 102.5, 0.2), (4, 82.5, 30.5, DECKHI),
    (0, 66.5, 18.5, 0.15), (0, 30.5, 74.5, 0.2), (0, 100.5, 60.5, 0.2), (0, 60.5, 94.5, 0.15),
]
START = (64.5, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(64.5, 18.5, 0.15, 16384), (64.5, 73.5, DECKHI, 16384), (36.5, 88.5, DECKHI, 16384),
         (84.5, 74.5, DECKHI, 0), (106.5, 39.0, 0.2, 16384), (64.5, 95.5, 0.15, 16384)]


def place_things():
    # once the cells are made: the creatures, the gas, the plants, kept off one another
    global MANGROVES, DEADTREES, REEDSPOTS, LILIES, LOTUSES, TRUNKS, FERNSPOTS, FALLEN
    r = random.Random(5110)

    def fl(x, y):
        return floor_at(x, y)

    def kindof(x, y):
        z = fl(x, y)
        c = cells[int(x)][int(y)]
        if len(c) > 1 or c[-1][2] in (DECK, SUNKDECK, CAUSE, SHRW) or c[-1][2].get('f') in ('T_STONEFLOOR',
                                                                                          'T_CARVED'):
            return 'built'
        if not (X0 <= x < X1 and Y0 <= y < Y1):
            return 'dmz'
        if c[-1][2] is MUDF:
            return 'mud'
        if z <= ZDEEP + 0.3:
            return 'deep'
        if z <= ZWAIST + 0.01:
            return 'waist'
        if z <= ZKNEE + 0.01:
            return 'knee'
        if z <= 0.0:
            return 'ankle'
        return 'dry'
    # (the things' heights from the floors where they are)
    for i, p_ in enumerate(pickups):
        pickups[i] = (p_[0], p_[1], p_[2], fl(p_[1], p_[2]))
    for i, s_ in enumerate(SAVES):
        SAVES[i] = (s_[0], s_[1], fl(s_[0], s_[1]), s_[3])
    avoid = [(p[1], p[2]) for p in pickups] + [(s[0], s[1]) for s in SAVES] + [(64.5, 18.0)]
    avoid += [(x + 0.5, y + 0.5) for (x, y) in BOARDCELLS]

    def spots(n, kinds, sep, seed, extra=None, box=(X0 + 1, X1 - 1, Y0 + 2, Y1 - 2), keep=None):
        rr = random.Random(seed)
        out, tries = [], 0
        keep = avoid if keep is None else keep
        while len(out) < n and tries < 60000:
            tries += 1
            x, y = rr.uniform(box[0], box[1]), rr.uniform(box[2], box[3])
            if kindof(x, y) not in kinds:
                continue
            if extra and not extra(x, y):
                continue
            if any((x - a) ** 2 + (y - b) ** 2 < sep * sep for (a, b) in out + keep):
                continue
            out.append((round(x, 2), round(y, 2)))
        return out

    def level_round(x, y, rad=0.5):
        # the floor the same all round (nothing in a wall)
        z = fl(x, y)
        return all(abs(fl(x + dx, y + dy) - z) < 0.3 for dx in (-rad, 0, rad) for dy in (-rad, 0, rad))
    # the toppling trees' feet and falls: nothing else there
    for t in TOPPLE:
        for k in range(int(t['length']) + 1):
            avoid.append((t['x'] + (k if t['dirn'] == 0 else 0), t['y'] + (k if t['dirn'] == 1 else 0)))
    # the crocodiles: afloat in the channels and the shrine's pool
    crocs = [(28.5, yc1(28.5)), (58.5, yc1(58.5)), (76.5, yc1(76.5)), (xc2(36.5), 36.5), (xc2(76.5), 76.5),
             (DSH[0] - 5.5, DSH[1] + 2.5)]
    for (x, y) in crocs:
        enemies.append((x, y, FLOATZ - 0.15, 24, 0))
    # the leeches: on the deep floor
    for (x, y) in [(36.5, yc1(36.5)), (62.0, yc1(62.0)), (90.5, yc1(90.5)), (xc2(48.5), 48.5), (xc2(84.5), 84.5),
                   (DSH[0] - 1.5, DSH[1] + 1.5), (DSH[0] + 1.5, DSH[1] - 1.5)]:
        enemies.append((x, y, fl(x, y), 8, 0))
    avoid += crocs
    # vipers on the hummocks and islands, creepers in the reeds
    for (x, y) in spots(6, ('dry',), 9.0, 5111, extra=level_round):
        enemies.append((x, y, fl(x, y), 0, 0))
        avoid.append((x, y))
    for (cx, cy, rad) in REEDS:
        x, y = cx + 0.5 + r.uniform(-1, 1), cy + 0.5 + r.uniform(-1, 1)
        if kindof(x, y) in ('knee', 'ankle') and all((x - a) ** 2 + (y - b) ** 2 > 4 for (a, b) in avoid):
            enemies.append((x, y, fl(x, y), 1, 0))
            avoid.append((x, y))
    # the harmless: egrets in the shallows, frogs on the banks, dragonflies over the water,
    # fireflies along the way (the boardwalk, the causeway's foot)
    for (x, y) in spots(5, ('knee', 'ankle'), 10.0, 5112, extra=level_round):
        enemies.append((x, y, fl(x, y), 21, 0))
    for (x, y) in spots(7, ('dry',), 8.0, 5113, extra=level_round):
        enemies.append((x, y, fl(x, y), 15, 0))
    for (x, y) in spots(6, ('waist', 'knee', 'deep'), 12.0, 5114):
        enemies.append((x, y, 0.15, 25, 0))
    for (x, y) in ((64.5, 36.0), (50.0, 74.5), (64.5, 66.0), (36.5, 80.0), (60.0, 92.0), (68.0, 92.0)):
        enemies.append((x, y, 0.4, 12, 0))
    assert len(enemies) <= MAXEN, len(enemies)
    # the swamp gas: pockets in the mud flats and in the still pools by the shrine (each a fire
    # that flares as you come near, burns out, and fills again), their bubbling heard
    gas = [(32.0, 31.5), (37.5, 36.5), (29.5, 37.0), (81.5, 41.5), (79.0, 38.5), (DSH[0] - 6.0, DSH[1] - 6.5),
           (DSH[0] + 5.5, DSH[1] - 8.0), (24.0, 46.0)]
    for (x, y) in gas:
        hazards.append(dict(kind='fire', x=x, y=y, z=fl(x, y), r=0.9, h=1.8, dmg=12, embers=6, trig=2.2,
                            burnout=True, gas=True))
        hazards.append(dict(kind='sound', x=x, y=y, z=fl(x, y), near='bubble', range=7.0, period=2.3))
        avoid.append((x, y))
    # the frogs' chorus from the reeds, the water lapping at the causeway
    for k, (cx, cy, rad) in enumerate(REEDS):
        hazards.append(dict(kind='sound', x=cx + 0.5, y=cy + 0.5, z=0.0, near='croak', range=11.0,
                            period=2.9 + 0.4 * k))
    for (x, y) in ((61.0, 101.0), (67.0, 108.0), (61.0, 111.0)):
        hazards.append(dict(kind='sound', x=x, y=y, z=0.0, near='lap', range=8.0, period=1.7))
    # the plants: mangroves (in the shallows and on the banks), dead trees standing, the reeds,
    # lily pads and lotuses on the water, ferns on the hummocks
    MANGROVES = spots(70, ('knee', 'ankle', 'dry', 'waist'), 3.6, 5115, extra=lambda x, y: level_round(x, y, 0.8))
    avoid += MANGROVES
    TRUNKS = [(x, y, 0.85, 0.3) for (x, y) in MANGROVES]
    DEADTREES = spots(14, ('dry', 'ankle', 'knee'), 7.0, 5116, extra=lambda x, y: level_round(x, y, 0.6))
    avoid += DEADTREES
    TRUNKS += [(x, y, fl(x, y), 0.22) for (x, y) in DEADTREES]
    for (cx, cy, rad) in REEDS:
        REEDSPOTS += spots(int(rad * rad * 2.2), ('knee', 'ankle'), 0.55, 5117 + int(cx),
                           box=(cx - rad, cx + rad + 1, cy - rad, cy + rad + 1), keep=[])
    REEDSPOTS += spots(160, ('knee', 'ankle'), 1.2, 5118, keep=[(a, b) for (a, b) in avoid])
    LILIES = spots(380, ('knee', 'waist', 'deep'), 0.9, 5119, keep=[(x + 0.5, y + 0.5) for (x, y) in BOARDCELLS])
    LOTUSES = LILIES[::12]
    FERNSPOTS = [(x, y, fl(x, y)) for (x, y) in spots(90, ('dry',), 1.6, 5120, extra=level_round)]
    # fallen logs, mossy, lying in the shallows (to stand on: slippery)
    for (x, y) in spots(10, ('knee', 'ankle'), 8.0, 5121, extra=lambda x, y: level_round(x, y, 1.0)):
        a = r.uniform(0, math.pi)
        dx, dy = 1.4 * math.cos(a), 1.4 * math.sin(a)
        FALLEN.append((x - dx, y - dy, x + dx, y + dy, fl(x, y), 0.2, True))
        avoid.append((x, y))


def ferns_list():
    return [(x, y, z, 1.0 if i % 3 else 1.4) for i, (x, y, z) in enumerate(FERNSPOTS)]


def static_extra():
    return []


# ---- the plants: drawn with the foliage --------------------------------------------------------

def _mangrove(x, y, seed):
    # a mangrove: its trunk held up out of the water on arching stilt roots, a dark crown
    r = random.Random(seed)
    z0 = floor_at(x, y)
    base = np.array((x, y, 0.85 + r.uniform(-0.1, 0.15)))
    top = base + np.array((r.uniform(-0.25, 0.25), r.uniform(-0.25, 0.25), r.uniform(2.2, 3.0)))
    f_tube([base - (0, 0, 0.1), base + (top - base) * 0.5, top], [0.2, 0.15, 0.1], 7, 'T_BARK', r, dark=0.8)
    nroot = r.randint(6, 9)
    for k in range(nroot):              # (the stilt roots: out and down in an arch, into the mud)
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / nroot
        d = np.array((math.cos(a), math.sin(a), 0))
        out = r.uniform(0.9, 1.4)
        p0 = base + (0, 0, r.uniform(0.0, 0.5))
        p1 = base + d * out * 0.45 + (0, 0, r.uniform(0.2, 0.35))
        p2 = np.array((x, y, 0)) + d * out * 0.85 + (0, 0, 0.25)
        p3 = np.array((x, y, z0 - 0.1)) + d * out
        f_tube([p0, p1, p2, p3], [0.07, 0.06, 0.05, 0.045], 5, 'T_BARK', r, rough=0.1)
    crown = top + (0, 0, 0.5)
    lumps = [(crown, (1.2, 1.2, 0.7))]
    for k in range(4):
        a = 2 * math.pi * (k + r.uniform(-0.2, 0.2)) / 4
        d = np.array((math.cos(a), math.sin(a), 0))
        e = top + d * r.uniform(0.8, 1.1) + (0, 0, r.uniform(0.0, 0.4))
        f_tube([top - (0, 0, 0.4), e], [0.07, 0.04], 5, 'T_BARK', r, dark=0.75)
        lumps.append((e + (0, 0, 0.2), (r.uniform(0.75, 0.9),) * 2 + (0.5,)))
    for (c, rad) in lumps:
        f_blob(c, rad, 'T_CANOPY', r)
    for i in range(14):
        c, rad = lumps[r.randrange(len(lumps))]
        th, ph = r.uniform(-0.6, 0.9), r.uniform(0, 6.3)
        dn = np.array((math.cos(th) * math.cos(ph), math.cos(th) * math.sin(ph), math.sin(th)))
        p = np.array(c) + np.array(rad) * dn * 0.88
        side = np.cross(dn, (0, 0, 1.0))
        if np.linalg.norm(side) < 0.1:
            side = np.array((1.0, 0, 0))
        side = side / np.linalg.norm(side) * 0.3
        f_card(p, dn * 0.34 + (0, 0, -0.06), side, dn, 'T_LEAF', 32, 32)


def _deadtree(x, y, seed):
    # a dead tree standing: grey, bare, its branches broken off
    r = random.Random(seed)
    z0 = floor_at(x, y)
    h = r.uniform(3.5, 5.5)
    lean = np.array((r.uniform(-0.3, 0.3), r.uniform(-0.3, 0.3), 0))
    pts = [np.array((x, y, z0 - 0.1)) + lean * (k / 4) ** 1.5 + (0, 0, h * k / 4) for k in range(5)]
    f_tube(pts, [0.24, 0.19, 0.16, 0.12, 0.05], 7, 'T_DEADWOOD', r, rough=0.06)
    for k in range(r.randint(3, 5)):
        b = pts[1] + (pts[4] - pts[1]) * r.uniform(0.2, 0.8)
        a = r.uniform(0, 2 * math.pi)
        d = np.array((math.cos(a), math.sin(a), r.uniform(0.2, 0.9)))
        ln = r.uniform(0.5, 1.6)
        f_tube([b, b + d * ln * 0.6, b + d * ln + (0, 0, -0.1)], [0.06, 0.04, 0.015], 4, 'T_DEADWOOD', r)
    for k in range(4):                  # (its roots, splayed)
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / 4
        d = np.array((math.cos(a), math.sin(a), 0))
        b = np.array((x, y, z0 + 0.25))
        f_tube([b, b + d * 0.35 + (0, 0, -0.2), b + d * 0.7 + (0, 0, -0.33)], [0.1, 0.07, 0.03], 5, 'T_DEADWOOD', r)


def build_foliage():
    r = random.Random(5130)
    for i, (x, y) in enumerate(MANGROVES):
        _mangrove(x, y, 5200 + i)
    _fs('mangroves')
    for i, (x, y) in enumerate(DEADTREES):
        _deadtree(x, y, 5300 + i)
    _fs('deadtrees')
    # the reeds: clumps of crossed cards (reed blades and cattails), standing in the water
    for (x, y) in REEDSPOTS:
        z = floor_at(x, y)
        h = r.uniform(0.9, 1.4)
        for k in range(2):
            a = r.uniform(0, math.pi) + k * math.pi / 2
            side = np.array((math.cos(a), math.sin(a), 0)) * r.uniform(0.45, 0.7)
            nrm = np.array((-math.sin(a), math.cos(a), 0.0))
            f_card((x, y, z - 0.05), (0, 0, h), side, nrm, 'T_REED', 32, 64)
    _fs('reeds')
    # lily pads on the water, a lotus flower among them here and there
    for (x, y) in LILIES:
        s = r.uniform(0.25, 0.42)
        a = r.uniform(0, 2 * math.pi)
        al = np.array((math.cos(a), math.sin(a), 0)) * s
        sd = np.array((-math.sin(a), math.cos(a), 0)) * s
        f_card(np.array((x, y, WATERSHOW + 0.012)) - al / 2, al, sd, (0, 0, 1.0), 'T_LILY', 32, 32)
    for (x, y) in LOTUSES:
        c = np.array((x + 0.08, y + 0.05, WATERSHOW + 0.02))
        for k in range(6):
            a = 2 * math.pi * k / 6
            d = np.array((math.cos(a), math.sin(a), 0))
            sd = np.array((-math.sin(a), math.cos(a), 0)) * 0.09
            f_card(c, d * 0.08 + (0, 0, 0.13), sd, d * 0.5 + (0, 0, 0.5), 'T_LOTUSF', 32, 32)
    _fs('lilies')
    # the boardwalk's stilts: a post at each cell's corner, down into the water
    posts = set()
    for (x, y) in BOARDCELLS:
        if (x, y) in LOOSE:
            continue
        for (px_, py_) in ((x, y), (x + 1, y), (x, y + 1), (x + 1, y + 1)):
            posts.add((px_, py_))
    for (px_, py_) in sorted(posts):
        zs = [floor_at(min(W - 1, max(0, px_ - a)), min(H - 1, max(0, py_ - b))) for a in (0, 1) for b in (0, 1)]
        zf = min(z for z in zs if z is not None)
        if zf > DECKLO - 0.1:
            continue
        f_tube([np.array((px_ + 0.02, py_ + 0.02, zf - 0.05)), np.array((px_ + 0.02, py_ + 0.02, DECKHI + 0.12))],
               [0.06, 0.055], 5, 'T_BARK', r, rough=0.04)
    _fs('stilts')
    # rubble round the drowned shrine
    sx, sy = DSH
    for k in range(12):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(3.8, 5.5)
        x, y = sx + 0.5 + d * math.cos(a), sy + 0.5 + d * math.sin(a)
        s = r.uniform(0.25, 0.5)
        f_blob((x, y, floor_at(x, y) + 0.1), (s * 1.3, s, s * 0.7), 'T_STONEDARK', r, lat=3, lon=5, rough=0.15,
               add=0.0)
    _fs('rubble')
