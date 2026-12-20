#!/usr/bin/env python3
# village.py - phase 1 of Vinecrown, the abandoned village: the journey's first phase (python3
# vinegen.py outdir village.py). A big stilt-house village at the jungle's edge, long left and
# taken back by the green, with the jungle all round it (the DMZ: dense undergrowth and trees
# you can't go into). You come in from the south, along a path through the jungle. West, the
# rice paddies gone to marsh (knee-deep: they slow you), vipers in them; the square in the
# middle with the dry well (a long drop; at its bottom a drain runs east and comes out under
# the pond); the pond east of it, a plank bridge across it rotten in the middle, carp in it;
# the little shrine east of the pond; stilt houses all over: the headman's north of the square
# (a tile roof; the relic, a gold buddha, in its back room behind a vine curtain), one with a
# rotten porch and its roof fallen in, huts on the ground, one that smoulders and flares up.
# Sixteen gold coins, far apart (twelve lift the gate's bar), the lantern hidden in the drain, waystones.
# Macaques that steal coins; harmless, water buffalo in the lanes (they don't move aside),
# chickens, frogs, carp, butterflies. The way out: the gate at the north edge, and the path on
# through the jungle behind it.
# Run inside vinegen.py: its names (open_box, cells, box, mover, ...) are this file's too.

PHASENUM = 1
DMZ = 14                    # the jungle round it, cells deep on every side
VW, VH = 92, 82             # the village itself (x 14-106, y 14-96)
W, H = VW + 2 * DMZ, VH + 2 * DMZ
X0, Y0, X1, Y1 = DMZ, DMZ, DMZ + VW, DMZ + VH

PH_NAME = 'THE ABANDONED VILLAGE'
PH_DESC = 'STILT HOUSES AND RICE PADDIES, LONG LEFT TO THE JUNGLE'
PH_TNAME = 'COINS'
PH_TTEX = ('T_COIN', 0.35, 0.35, 32, 32)
PH_RTEX = ('T_BUDDHA', 0.45, 0.45, 32, 32)      # the relic: a gold buddha
PH_MSTART = 'FIND 12 GOLD COINS. THE GATE IS TO THE NORTH'
PH_MFOUND = 'A GOLD COIN!'
PH_MOPEN = 'THE GATE BAR HAS LIFTED'
PH_QUOTA = 12
PH_NEXT = 2
PH_TVALUE = 100
PH_RVALUE = 1000
PH_TSOUND = 0

DIRT = dict(f='T_DIRT', c=None, w=None, s=0)
GRASS = dict(f='T_GRASS', c=None, w=None, s=0)
PADDY = dict(f='T_MUD', c=None, w=None, s=4)                 # knee-deep: surface 4, wading
POND = dict(f='T_MUD', c=None, w=None, s=0)
UNDER = dict(f='T_DIRT', c='T_PLANK', w=None, s=0)           # under a house, between its stilts
ROOM = dict(f='T_PLANK', c='T_BOARDS', w=None, s=0)          # inside a house
PORCH = dict(f='T_PLANK', c=None, w=None, s=0)
ROOFTOP = dict(f='T_THATCH', c=None, w=None, s=0, lm=False)  # (inside the roof's gable: hidden)
OPENROOM = dict(f='T_PLANK', c=None, w=None, s=0)            # (a house's room, its roof fallen in)
HUTIN = dict(f='T_DIRT', c='T_BOARDS', w=None, s=0)
TUN = dict(f='T_STONEFLOOR', c='T_STONEDARK', w='T_STONEDARK', s=0)
WELL = dict(f='T_STONEFLOOR', c=None, w='T_STONEDARK', s=0)
SHRINE = dict(f='T_CARVED', c=None, w=None, s=0)

# the ways in and out, through the jungle: the path from the south (you start at its far
# end) and the one north from the gate (the way out at its end)
GATEX = 58                                  # the gate's passage: x 58-61, at the north edge
DMZPATHS = [(52, 55, 2, 8), (52, 61, 5, 8), (58, 61, 5, Y0),
            (58, 61, Y1, 101), (58, 67, 98, 101), (64, 67, 98, 108)]

WELLX, WELLY, WELLZ = 60, 50, -7.0          # the well's cell and its dry bottom
TUNX1 = 69                                  # the drain: x 61-69 along y 50, up 0.5 a cell
PONDB = (70, 84, 42, 56)                    # the pond's basin (cells)
WATERZ = -0.3
POOL = (69, 84, 42, 56)                     # (from the drain's last cell)
SQUARE = (54, 67, 43, 55)
BRX = 77.0                                  # the bridge over the pond (north-south), its west side

# the paddies: four across, six up, dikes between them
PADX = [(18 + 7 * i, 24 + 7 * i) for i in range(4)]
PADY = [(22 + 8 * j, 29 + 8 * j) for j in range(6)]
PADDIES = [(a, b, c, d) for (a, b) in PADX for (c, d) in PADY]

# the houses: x0, x1, y0, y1, the floor's height, the porch's side (and the steps' cells along
# it), the roof, what's odd about it
HOUSES = [
    dict(name='headman', x0=55, x1=64, y0=62, y1=68, fz=2.2, side='s', steps=(59, 61), roof='T_ROOFTILE'),
    dict(name='lane', x0=48, x1=53, y0=22, y1=26, fz=1.8, side='e', steps=(23, 25), roof='T_THATCH'),
    dict(name='pondside', x0=70, x1=74, y0=33, y1=38, fz=1.8, side='w', steps=(34, 36), roof='T_THATCH'),
    dict(name='east', x0=90, x1=95, y0=62, y1=67, fz=2.0, side='s', steps=(92, 94), roof='T_THATCH'),
    dict(name='fallen', x0=22, x1=27, y0=80, y1=85, fz=1.8, side='e', steps=(82, 84), roof='T_THATCH',
         rotten=True, roofcut=24.0),
    dict(name='southeast', x0=88, x1=93, y0=18, y1=22, fz=1.6, side='n', steps=(90, 92), roof='T_THATCH'),
    dict(name='north', x0=72, x1=76, y0=80, y1=84, fz=1.8, side='w', steps=(81, 83), roof='T_THATCH'),
    dict(name='h7', x0=66, x1=71, y0=18, y1=22, fz=1.8, side='n', steps=(68, 70), roof='T_THATCH'),
    dict(name='h8', x0=78, x1=83, y0=17, y1=21, fz=1.6, side='n', steps=(80, 82), roof='T_THATCH'),
    dict(name='h9', x0=96, x1=101, y0=26, y1=31, fz=1.8, side='w', steps=(28, 30), roof='T_THATCH'),
    dict(name='h10', x0=80, x1=85, y0=28, y1=32, fz=1.8, side='e', steps=(29, 31), roof='T_THATCH'),
    dict(name='h11', x0=67, x1=72, y0=62, y1=66, fz=1.8, side='s', steps=(69, 71), roof='T_THATCH'),
    dict(name='h12', x0=78, x1=83, y0=62, y1=67, fz=1.8, side='s', steps=(80, 82), roof='T_ROOFTILE'),
    dict(name='h13', x0=84, x1=89, y0=74, y1=78, fz=1.8, side='w', steps=(75, 77), roof='T_THATCH'),
    dict(name='h14', x0=92, x1=97, y0=76, y1=81, fz=1.8, side='s', steps=(94, 96), roof='T_THATCH'),
    dict(name='h15', x0=80, x1=85, y0=86, y1=91, fz=1.8, side='s', steps=(82, 84), roof='T_THATCH'),
    dict(name='h16', x0=44, x1=49, y0=84, y1=89, fz=1.8, side='s', steps=(46, 48), roof='T_THATCH'),
    dict(name='h17', x0=48, x1=53, y0=74, y1=78, fz=1.8, side='e', steps=(75, 77), roof='T_THATCH'),
    dict(name='h18', x0=67, x1=71, y0=86, y1=91, fz=1.8, side='w', steps=(88, 90), roof='T_THATCH'),
    dict(name='h19', x0=98, x1=103, y0=86, y1=91, fz=1.8, side='w', steps=(88, 90), roof='T_THATCH'),
    dict(name='h20', x0=96, x1=101, y0=42, y1=46, fz=1.8, side='w', steps=(43, 45), roof='T_THATCH'),
    dict(name='h21', x0=29, x1=34, y0=89, y1=93, fz=1.8, side='s', steps=(30, 32), roof='T_THATCH'),
    dict(name='h22', x0=24, x1=29, y0=16, y1=20, fz=1.8, side='e', steps=(17, 19), roof='T_THATCH'),
    dict(name='h23', x0=36, x1=41, y0=16, y1=20, fz=1.8, side='e', steps=(17, 19), roof='T_ROOFTILE'),
]
HUT = (34, 38, 80, 84)                      # the smouldering hut (on the ground)
GHUTS = [(40, 44, 74, 78), (99, 103, 60, 64), (86, 90, 36, 40)]     # other huts on the ground
SHRP = (88, 92, 47, 51)                     # the shrine's platform
HM = HOUSES[0]
LANE = HOUSES[1]


def nsteps(fz):
    return int(math.ceil(fz / 0.48)) - 1


def porch_cells(h):
    x0, x1, y0, y1, s = h['x0'], h['x1'], h['y0'], h['y1'], h['side']
    if s == 's':
        return [(x, y0 - 1) for x in range(x0, x1)]
    if s == 'n':
        return [(x, y1) for x in range(x0, x1)]
    if s == 'e':
        return [(x1, y) for y in range(y0, y1)]
    return [(x0 - 1, y) for y in range(y0, y1)]


def step_cells(h):
    # (x, y, floor) for each step, from the porch out
    x0, x1, y0, y1, s, fz = h['x0'], h['x1'], h['y0'], h['y1'], h['side'], h['fz']
    n = nsteps(fz)
    a, b = h['steps']
    out = []
    for i in range(n):
        z = fz * (n - i) / (n + 1)
        for t in range(a, b):
            if s == 's':
                out.append((t, y0 - 2 - i, z))
            elif s == 'n':
                out.append((t, y1 + 1 + i, z))
            elif s == 'e':
                out.append((x1 + 1 + i, t, z))
            else:
                out.append((x0 - 2 - i, t, z))
    return out


def rotten_cells(h):
    # the porch's middle, over the steps: rotten planks (movers) instead of its floor
    if not h.get('rotten'):
        return []
    a, b = h['steps']
    return [c for c in porch_cells(h) if a <= (c[0] if h['side'] in 'sn' else c[1]) < b]


def house_cells(h):
    s = {(x, y) for x in range(h['x0'], h['x1']) for y in range(h['y0'], h['y1'])}
    s |= set(porch_cells(h))
    s |= {(x, y) for (x, y, z) in step_cells(h)}
    return s


def rect_cells(r):
    return {(x, y) for x in range(r[0], r[1]) for y in range(r[2], r[3])}


def grow(s, m=1):
    return {(x + dx, y + dy) for (x, y) in s for dx in range(-m, m + 1) for dy in range(-m, m + 1)}


# what's built on: the houses (and a cell round each), the huts, the shrine, the pond, the
# paddies, the square; nothing may overlap, and the plants keep off all of it
def layout_check():
    taken = {}
    def claim(name, s):
        for c in s:
            assert c not in taken, (name, c, taken.get(c))
            assert X0 + 1 <= c[0] < X1 - 1 and Y0 + 1 <= c[1] < Y1 - 1, (name, c)
            taken[c] = name
    for h in HOUSES:
        claim(h['name'], grow(house_cells(h)) - set(taken))
    for i, r in enumerate([HUT] + GHUTS):
        claim('hut%d' % i, rect_cells(r))
    claim('shrine', rect_cells(SHRP))
    claim('pond', rect_cells(PONDB))
    claim('square', rect_cells(SQUARE))
    for p in PADDIES:
        claim('paddy', rect_cells(p))
    return taken


BUSY = set()


def build_level():
    global BUSY
    for h in HOUSES:               # (no two houses closer than a cell)
        for g in HOUSES:
            if g is not h:
                assert not (house_cells(h) & grow(house_cells(g))), (h['name'], g['name'])
    taken = layout_check()
    BUSY = set(taken) | rect_cells((X0, X1, Y0, Y0 + 1))
    open_box(0, W, 0, H, 6.5, ZTOP, CLIFFTOP)          # (the DMZ makes the edges)
    set_material(0, W, 0, H, 'T_LEAFY')
    set_material(X0, X1, Y0, Y1, 'T_DIRT')
    for x in range(X0, X1):
        for y in range(Y0, Y1):
            cells[x][y] = [(0, ZTOP, GRASS)]
    # the lanes: the avenue south to north, the streets across, the square, round the houses
    def dirt(x0, x1, y0, y1):
        for x in range(x0, x1):
            for y in range(y0, y1):
                cells[x][y] = [(0, ZTOP, DIRT)]
                BUSY.add((x, y))
    dirt(57, 62, Y0, Y1)
    dirt(X0 + 4, X1 - 2, 70, 73)
    dirt(46, X1 - 2, 24, 27)
    dirt(SQUARE[0], SQUARE[1], SQUARE[2], SQUARE[3])
    dirt(62, 70, 47, 49)
    for h in HOUSES:
        for (x, y) in grow(house_cells(h)):
            cells[x][y] = [(0, ZTOP, DIRT)]
    # the paddies
    for (px0, px1, py0, py1) in PADDIES:
        for x in range(px0, px1):
            for y in range(py0, py1):
                cells[x][y] = [(-0.35, ZTOP, PADDY)]
    # the pond's basin, deeper at its west end where the drain comes in
    for x in range(PONDB[0], PONDB[1]):
        for y in range(PONDB[2], PONDB[3]):
            cells[x][y] = [(-3.0 if (x < 72 and 47 <= y < 53) else -2.0, ZTOP, POND)]
    # the well, and the drain from its bottom east to the pond, rising a step a cell
    set_material(WELLX - 1, TUNX1 + 2, WELLY - 1, WELLY + 2, 'T_STONEDARK')
    cells[WELLX][WELLY] = [(WELLZ, ZTOP, WELL)]
    for x in range(WELLX + 1, TUNX1 + 1):
        fl = WELLZ + 0.5 * (x - WELLX - 1)
        cells[x][WELLY] = [(fl, fl + 1.7, TUN), (0, ZTOP, DIRT)]
    # the houses: under it, its floor, its room, its roof's slab; its porch; its steps
    for h in HOUSES:
        fz = h['fz']
        set_material(h['x0'], h['x1'], h['y0'], h['y1'], 'T_PLANK')
        for x in range(h['x0'], h['x1']):
            for y in range(h['y0'], h['y1']):
                if h.get('roofcut') and x + 0.5 > h['roofcut']:
                    cells[x][y] = [(0, fz - 0.2, UNDER), (fz, ZTOP, OPENROOM)]
                else:
                    cells[x][y] = [(0, fz - 0.2, UNDER), (fz, fz + 2.0, ROOM), (fz + 2.2, ZTOP, ROOFTOP)]
        rot = rotten_cells(h)
        for (x, y) in porch_cells(h):
            material[x][y] = TX['T_PLANK']
            cells[x][y] = [(0, ZTOP, UNDER)] if (x, y) in rot else [(0, fz - 0.2, UNDER), (fz, ZTOP, PORCH)]
        for (x, y, z) in step_cells(h):
            material[x][y] = TX['T_PLANK']
            cells[x][y] = [(z, ZTOP, PORCH)]
    # the huts on the ground
    for r in [HUT] + GHUTS:
        set_material(r[0], r[1], r[2], r[3], 'T_BOARDS')
        for x in range(r[0], r[1]):
            for y in range(r[2], r[3]):
                cells[x][y] = [(0, 2.0, HUTIN), (2.2, ZTOP, ROOFTOP)]
    # the shrine's platform
    set_material(SHRP[0], SHRP[1], SHRP[2], SHRP[3], 'T_CARVED')
    for x in range(SHRP[0], SHRP[1]):
        for y in range(SHRP[2], SHRP[3]):
            cells[x][y] = [(0.5, ZTOP, SHRINE)]
    # the jungle all round, and the paths through it
    dmz_build(floor=GRASS)
    place_plants()


def wall(x0, x1, y0, y1, z0, z1, t='T_BOARDS', **k):
    # a thin wall: a box in the level that blocks the light too
    box(x0, x1, y0, y1, z0, z1, t, **k)
    OCC.append((x0, x1, y0, y1, z0, z1))


def wall_run(axis, c, a0, a1, z0, z1, t, gaps, th=0.1):
    # a wall along x (axis 0: y from c to c + th) or y (axis 1: x from c to c + th) from a0 to
    # a1, with openings: (a, b, zlo, zhi) (a door: zlo z0; a window: up off the floor)
    cuts = sorted(gaps)
    pos = a0
    pieces = []
    for (a, b, zl, zh) in cuts:
        if a > pos:
            pieces.append((pos, a, z0, z1))
        if zl > z0:
            pieces.append((a, b, z0, zl))
        if zh < z1:
            pieces.append((a, b, zh, z1))
        pos = b
    if pos < a1:
        pieces.append((pos, a1, z0, z1))
    for (a, b, zl, zh) in pieces:
        if axis == 0:
            wall(a, b, c, c + th, zl, zh, t)
        else:
            wall(c, c + th, a, b, zl, zh, t)


def gable(x0, x1, y0, y1, ze, rise, t, oh=0.45, cut=None):
    # a pitched roof on a footprint: its ridge along the longer side, eaves at ze over the
    # walls, overhanging by oh; both sides drawn (seen from under the eaves); the gable ends'
    # triangles. cut: (a fallen roof) only the part of it west of this x
    if cut is not None:
        x1 = cut
    alongx = (x1 - x0) >= (y1 - y0) or cut is not None
    if alongx:
        ym, hw = (y0 + y1) / 2, (y1 - y0) / 2
        drop = oh * rise / hw
        X = x1 - x0 + 2 * oh if cut is None else x1 - x0 + oh
        xs = x0 - oh
        for (p0, e1, e2) in (((xs, y0 - oh, ze - drop), (X, 0, 0), (0, hw + oh, rise + drop)),
                             ((xs + X, y1 + oh, ze - drop), (-X, 0, 0), (0, -(hw + oh), rise + drop))):
            quad(p0, e1, e2, t, light=200)
            quad(np.array(p0) + e1, -np.array(e1, float), e2, t, lm=False, light=80)
        quad((x0, y0, ze), (0, hw, rise), (0, y1 - y0, 0), 'T_BOARDS', tri=True)
        if cut is None:
            quad((x1, y0, ze), (0, y1 - y0, 0), (0, hw, rise), 'T_BOARDS', tri=True)
    else:
        xm, hw = (x0 + x1) / 2, (x1 - x0) / 2
        drop = oh * rise / hw
        Y = y1 - y0 + 2 * oh
        for (p0, e1, e2) in (((x1 + oh, y0 - oh, ze - drop), (0, Y, 0), (-(hw + oh), 0, rise + drop)),
                             ((x0 - oh, y1 + oh, ze - drop), (0, -Y, 0), (hw + oh, 0, rise + drop))):
            quad(p0, e1, e2, t, light=200)
            quad(np.array(p0) + e1, -np.array(e1, float), e2, t, lm=False, light=80)
        quad((x0, y0, ze), (x1 - x0, 0, 0), (hw, 0, rise), 'T_BOARDS', tri=True)
        quad((x1, y1, ze), (-(x1 - x0), 0, 0), (-hw, 0, rise), 'T_BOARDS', tri=True)


def post(x, y, z0, z1, r=0.08, t='T_BARK'):
    box(x - r, x + r, y - r, y + r, z0, z1, t, faces='+x -x +y -y', light=170)


def rail(x0, x1, y0, y1, z, t='T_PLANK'):
    # a porch's railing: a top bar and its uprights
    box(x0, x1, y0, y1, z + 0.75, z + 0.85, t, lm=False, light=170)
    L = max(x1 - x0, y1 - y0)
    n = max(1, int(L / 0.9))
    for i in range(n + 1):
        f = i / n
        cx, cy = x0 + (x1 - x0) * f, y0 + (y1 - y0) * f
        cx, cy = min(max(cx, x0 + 0.03), x1 - 0.03), min(max(cy, y0 + 0.03), y1 - 0.03)
        box(cx - 0.03, cx + 0.03, cy - 0.03, cy + 0.03, z, z + 0.75, t, faces='+x -x +y -y', lm=False, light=170)


def door_mid(h):
    a, b = h['steps']
    return (a + b) / 2


def build_house(h):
    x0, x1, y0, y1, fz, s = h['x0'], h['x1'], h['y0'], h['y1'], h['fz'], h['side']
    a, b = h['steps']
    dm = door_mid(h)
    z0, z1 = fz, fz + 2.0
    door = (dm - 0.5, dm + 0.5, z0, z0 + 1.8)
    # the walls (a door on the porch's side, a window on each of the others)
    def win(lo, hi):
        m = (lo + hi) / 2
        return (m - 0.5, m + 0.5, z0 + 0.9, z0 + 1.6)
    wall_run(0, y0, x0, x1, z0, z1, 'T_BOARDS', [door] if s == 's' else [win(x0, x1)])
    wall_run(0, y1 - 0.1, x0, x1, z0, z1, 'T_BOARDS', [door] if s == 'n' else [win(x0, x1)])
    wall_run(1, x0, y0 + 0.1, y1 - 0.1, z0, z1, 'T_BOARDS', [door] if s == 'w' else [win(y0, y1)])
    wall_run(1, x1 - 0.1, y0 + 0.1, y1 - 0.1, z0, z1, 'T_BOARDS', [door] if s == 'e' else [win(y0, y1)])
    if h['name'] == 'headman':          # its back room, behind a vine curtain
        wall_run(0, y1 - 2.1, x0 + 0.1, x1 - 0.1, z0, z1, 'T_BOARDS', [(dm - 0.5, dm + 0.5, z0, z0 + 1.8)])
    # the stilts: at the corners and every two units round, and the porch's outer corners
    for x in range(x0, x1 + 1, 2):
        for y in (y0, y1):
            post(min(max(x, x0 + 0.1), x1 - 0.1), min(max(y, y0 + 0.1), y1 - 0.1), 0, fz - 0.2)
    for y in range(y0 + 2, y1, 2):
        for x in (x0, x1):
            post(min(max(x, x0 + 0.1), x1 - 0.1), y, 0, fz - 0.2)
    pc = porch_cells(h)
    px0, px1 = min(c[0] for c in pc), max(c[0] for c in pc) + 1
    py0, py1 = min(c[1] for c in pc), max(c[1] for c in pc) + 1
    # the porch's railing: round its outside, open over the steps
    if s in 'sn':
        yo = py0 if s == 's' else py1 - 0.06
        for (r0, r1) in ((px0, a), (b, px1)):
            if r1 > r0:
                rail(r0, r1, yo, yo + 0.06, fz)
        rail(px0, px0 + 0.06, py0, py1, fz)
        rail(px1 - 0.06, px1, py0, py1, fz)
        for x in (px0 + 0.1, px1 - 0.1):
            post(x, yo + 0.03, 0, fz - 0.2)
    else:
        xo = px1 - 0.06 if s == 'e' else px0
        for (r0, r1) in ((py0, a), (b, py1)):
            if r1 > r0:
                rail(xo, xo + 0.06, r0, r1, fz)
        rail(px0, px1, py0, py0 + 0.06, fz)
        rail(px0, px1, py1 - 0.06, py1, fz)
        for y in (py0 + 0.1, py1 - 0.1):
            post(xo + 0.03, y, 0, fz - 0.2)
    # the roof
    gable(x0, x1, y0, y1, fz + 2.2, 1.3 if h['roof'] == 'T_ROOFTILE' else 1.5, h['roof'], cut=h.get('roofcut'))
    if h.get('roofcut'):                # the fallen part: a slab of thatch leaning in the room
        c = h['roofcut']
        quad((c + 0.2, y0 + 0.3, fz + 0.05), (0, y1 - y0 - 0.6, 0), (1.6, 0, 1.4), 'T_THATCH', lm=False, light=150)
        quad((c + 0.2, y1 - 0.3, fz + 0.05), (0, -(y1 - y0 - 0.6), 0), (1.6, 0, 1.4), 'T_THATCH', lm=False,
             light=90)


def build_hut(r, fire=False):
    # a hut on the ground: its walls, a door south, a window east, a thatch roof
    x0, x1, y0, y1 = r
    m = (x0 + x1) / 2
    wall_run(0, y0, x0, x1, 0, 2.0, 'T_BOARDS', [(m - 0.5, m + 0.5, 0, 1.8)])
    wall_run(0, y1 - 0.1, x0, x1, 0, 2.0, 'T_BOARDS', [])
    wall_run(1, x0, y0 + 0.1, y1 - 0.1, 0, 2.0, 'T_BOARDS', [])
    my = (y0 + y1) / 2
    wall_run(1, x1 - 0.1, y0 + 0.1, y1 - 0.1, 0, 2.0, 'T_BOARDS', [(my - 0.5, my + 0.5, 0.9, 1.6)])
    gable(x0, x1, y0, y1, 2.2, 1.3, 'T_THATCH')


# a palm's crown, as vinegen's f_palm puts it (the same random numbers): x, y, its height
def palm_top(i):
    tx, ty = palms[i]
    r = random.Random(600 + i)
    a = r.uniform(0, 2 * math.pi)
    ht, bow = r.uniform(5.6, 7.0), r.uniform(0.7, 1.5)
    return tx + math.cos(a) * bow, ty + math.sin(a) * bow, ht


def build_props():
    for h in HOUSES:
        build_house(h)
    for r in [HUT] + GHUTS:
        build_hut(r)
    # the well: a ring of stones round it, a frame and its beam over it
    wx, wy = WELLX, WELLY
    for (a0, a1, b0, b1) in ((wx - 0.25, wx + 1.25, wy - 0.25, wy), (wx - 0.25, wx + 1.25, wy + 1.0, wy + 1.25),
                             (wx - 0.25, wx, wy, wy + 1.0), (wx + 1.0, wx + 1.25, wy, wy + 1.0)):
        box(a0, a1, b0, b1, 0, 0.6, 'T_STONEBODY', faces='+x -x +y -y +z', light=200)
    for x in (wx - 0.13, wx + 1.13):
        post(x, wy + 0.5, 0.6, 2.0, r=0.07)
    box(wx - 0.2, wx + 1.2, wy + 0.45, wy + 0.55, 2.0, 2.1, 'T_BARK', lm=False, light=170)
    # the shrine: a pedestal and a little spirit house on it, a roof of tiles
    sx, sy = SHRP[0], SHRP[2]
    box(sx + 1.55, sx + 2.45, sy + 2.0, sy + 2.9, 0.5, 1.4, 'T_CARVED', faces='+x -x +y -y +z', light=200)
    box(sx + 1.4, sx + 2.6, sy + 1.85, sy + 3.05, 1.4, 2.0, 'T_STONEBODY', faces='+x -x +y -y', light=200)
    for (p0, e1, e2) in (((sx + 1.3, sy + 1.75, 2.0), (1.4, 0, 0), (0.7, 0.7, 0.6)),
                         ((sx + 2.7, sy + 3.15, 2.0), (-1.4, 0, 0), (-0.7, -0.7, 0.6)),
                         ((sx + 2.7, sy + 1.75, 2.0), (0, 1.4, 0), (-0.7, 0.7, 0.6)),
                         ((sx + 1.3, sy + 3.15, 2.0), (0, -1.4, 0), (0.7, -0.7, 0.6))):
        quad(p0, e1, e2, 'T_ROOFTILE', tri=True, light=200)
    # the bridge over the pond: its deck on posts (the middle planks are movers: rotten)
    for (d0, d1) in ((PONDB[2] - 0.5, 48.0), (50.2, PONDB[3] + 0.5)):
        box(BRX, BRX + 1.2, d0, d1, 0.1, 0.25, 'T_PLANK', light=200)
        rail(BRX, BRX + 0.06, d0, d1, 0.25)
        rail(BRX + 1.14, BRX + 1.2, d0, d1, 0.25)
    for y in (42.0, 44.0, 46.0, 47.9, 50.3, 52.0, 54.0, 56.0):
        for x in (BRX + 0.05, BRX + 1.15):
            post(x, y, -2.0, 0.1, r=0.06)
    # the stacked crates by the lane house's south wall: up to its roof
    for k in range(5):                  # (columns 0.7 higher each, west to east)
        cx = LANE['x0'] + 0.4 + 0.8 * k
        for j in range(k + 1):
            box(cx - 0.4, cx + 0.4, LANE['y0'] - 1.2, LANE['y0'] - 0.4, 0.7 * j, 0.7 * j + 0.7, 'T_CRATE', lm=False,
                light=190, uvmode='local')
    # more crates and a cart's worth of junk by some of the houses (cover, and the look of it)
    for (cx, cy, n) in ((66.5, 23.5, 2), (87.0, 28.5, 3), (45.0, 82.5, 2), (95.0, 70.0, 1), (33.0, 21.0, 2)):
        for j in range(n):
            box(cx - 0.4 + 0.1 * j, cx + 0.4 + 0.1 * j, cy - 0.4, cy + 0.4, 0.7 * j, 0.7 * j + 0.7, 'T_CRATE',
                lm=False, light=190, uvmode='local')
    # fences of bamboo poles along the paddies' east edge
    for y in range(PADY[0][0], PADY[-1][1], 2):
        post(PADX[-1][1] + 0.6, y + 0.5, 0, 1.0, r=0.05, t='T_BAMBOO')
    box(PADX[-1][1] + 0.57, PADX[-1][1] + 0.63, PADY[0][0] + 0.5, PADY[-1][1] - 1.5, 0.8, 0.88, 'T_BAMBOO', lm=False,
        light=170)
    # the gate at the north edge: its posts and the beam over it (the bar is a mover)
    for x in (GATEX - 0.15, GATEX + 3.15):
        box(x - 0.15, x + 0.15, Y1 - 0.15, Y1 + 0.25, 0, 3.0, 'T_BARK', light=200)
    box(GATEX - 0.3, GATEX + 3.3, Y1 - 0.1, Y1 + 0.2, 2.8, 3.05, 'T_BARK', lm=False, light=200)


# the knee-deep water over each paddy (vinegen draws it; their floors' surface 4 slows you)
SHALLOWS = [(px0, px1, py0, py1, -0.08) for (px0, px1, py0, py1) in PADDIES]
ALTAR = (65.5, 106.0)                       # (not used here: the way out is EXIT)
EXIT = (64.0, 67.0, 104.5, 107.5, -0.5)     # x0, x1, y0, y1, the lowest z
EXITGLOW = (65.5, 106.0, 0.0)

SUN = np.array((0.45, -0.55, 0.7))
SUN /= np.linalg.norm(SUN)
torches = [(SHRP[0] + 0.4, SHRP[2] + 0.4, 1.4), (SHRP[0] + 3.6, SHRP[2] + 0.4, 1.4)]
VOIDZ = -10.0
AMB = 0.22


def coconut(r=0.13):
    # a coconut: a rough ball, its bottom at 0
    q0 = len(quads)
    ball(r, 'T_COCONUT', kind='mover', lm=False, light=255, uvmode='local')
    for q in quads[q0:]:
        q['p0'] = q['p0'] + np.array((0, 0, r))


def open_cell(x, y):
    c = cells[int(x)][int(y)]
    return c and min(i[0] for i in c) <= 0 and c[0][2] in (GRASS, DIRT)


def build_movers():
    dm = door_mid(HM)
    # the vine curtain over the headman's back room's door
    mover(3, vine_quads(dm - 0.5, dm + 0.5, HM['y1'] - 2.05, 2.2, 4.0), dm, HM['y1'] - 2.05, -100, 0, 0)
    # the gate's bar: a frame of bamboo poles; it lifts once 12 coins are found
    def bar():
        for i in range(9):
            x = GATEX + 0.05 + i * 0.36
            box(x, x + 0.12, Y1, Y1 + 0.12, 0, 2.2, 'T_BAMBOO', kind='mover', lm=False, light=255, uvmode='local')
        for z in (0.4, 1.6):
            box(GATEX - 0.05, GATEX + 3.05, Y1, Y1 + 0.12, z, z + 0.14, 'T_BARK', kind='mover', lm=False, light=255,
                uvmode='local')
    mover(0, bar, GATEX + 1.5, Y1 + 0.06, 0, 2.6, 0, need=PH_QUOTA, dirn=1)
    # roof tiles slipping off the headman's eaves as you come up the steps
    ty = HM['y0'] - 0.3
    for (x, d) in ((dm - 0.9, 15), (dm, 35), (dm + 0.9, 55)):
        mover(4, block_quads(x - 0.22, x + 0.22, ty - 0.15, ty + 0.15, 0.07, 'T_ROOFTILE'), x, ty, 2.2, 4.15, 4.15,
              trig=(dm, HM['y0'] - 3.0, 1.0), size=0.3, dmg=8, delay=d)
    # coconuts falling as you pass under the palms (the first six whose crowns are over open
    # ground)
    n = 0
    for i in range(len(palms)):
        cx, cy, ht = palm_top(i)
        if n < 6 and open_cell(cx, cy):
            mover(4, coconut, cx, cy, 0, ht - 0.45, ht - 0.45, trig=(cx, cy, 1.1), size=0.25, dmg=6, delay=8 + 2 * n)
            n += 1
    # the fallen house's rotten porch planks, and the bridge's: they give way under you
    for h in HOUSES:
        for (x, y) in rotten_cells(h):
            mover(7, block_quads(x, x + 1, y, y + 1, 0.2, 'T_PLANK'), x + 0.5, y + 0.5, 0, 0, h['fz'] - 0.2,
                  size=0.5, delay=30)
    for (y0, y1) in ((48.0, 49.1), (49.1, 50.2)):
        mover(7, block_quads(BRX, BRX + 1.2, y0, y1, 0.15, 'T_PLANK'), BRX + 0.6, (y0 + y1) / 2, -1.95, 0, 0.1,
              size=0.6, delay=30)


# the hazards that aren't movers: the hut's embers, and the fire that flares up in it
hazards = [
    dict(kind='fire', x=HUT[0] + 2.6, y=HUT[2] + 2.8, z=0.0, r=0.2, h=0.35, dmg=3),
    dict(kind='fire', x=HUT[0] + 2.0, y=HUT[2] + 2.3, z=0.0, r=0.9, h=1.7, dmg=10, trig=2.0),
]
plates = []

# the plants: placed once the cells are made (place_plants, from build_level), on open grass
# away from the houses, the lanes and each other; bamboo and bananas by the jungle's edge too
trees, palms = [], []
BANANAS, BAMBOO, TAROS, HELICONIAS = [], [], [], []
FERNSPOTS = []


def _spots(n, seed, avoid, sep=1.6, edge=False, keep=1):
    r = random.Random(seed)
    out = []
    tries = 0
    while len(out) < n and tries < 40000:
        tries += 1
        x, y = r.uniform(X0 + 1, X1 - 1), r.uniform(Y0 + 1, Y1 - 1)
        ix, iy = int(x), int(y)
        if any((ix + dx, iy + dy) in BUSY for dx in range(-keep, keep + 1) for dy in range(-keep, keep + 1)):
            continue
        c = cells[ix][iy]
        if not c or c[0][0] != 0 or c[0][2] is not GRASS:
            continue
        if edge and not any(in_dmz(ix + dx, iy + dy) for dx in (-2, 0, 2) for dy in (-2, 0, 2)):
            continue
        if any((x - a) ** 2 + (y - b) ** 2 < sep ** 2 for (a, b) in out + avoid):
            continue
        out.append((round(x, 2), round(y, 2)))
    assert len(out) == n, (seed, len(out), n)
    return out


def place_plants():
    global trees, palms, BANANAS, BAMBOO, TAROS, HELICONIAS, FERNSPOTS
    avoid = [(p[1], p[2]) for p in pickups] + [(e[0], e[1]) for e in enemies] + [(s[0], s[1]) for s in SAVES]
    trees = _spots(16, 31, avoid, sep=4.0, keep=2)
    avoid += trees
    palms = _spots(18, 32, avoid, sep=3.0, keep=1)
    avoid += palms
    BAMBOO = [(x, y, 0) for (x, y) in _spots(8, 33, avoid, sep=3.0, edge=True, keep=0)]
    avoid += [(b[0], b[1]) for b in BAMBOO]
    BANANAS = [(x, y, 0) for (x, y) in _spots(34, 34, avoid, sep=1.8, keep=0)]
    avoid += [(b[0], b[1]) for b in BANANAS]
    HELICONIAS = [(x, y, 0) for (x, y) in _spots(12, 35, avoid, sep=1.5, keep=0)]
    avoid += [(b[0], b[1]) for b in HELICONIAS]
    ground_taro = [(x, y, 0) for (x, y) in _spots(10, 36, avoid, sep=1.5, keep=0)]
    avoid += [(b[0], b[1]) for b in ground_taro]
    FERNSPOTS = _spots(30, 37, avoid, sep=1.4, keep=0)
    r = random.Random(38)
    paddy_taro = []
    for (px0, px1, py0, py1) in PADDIES:
        if r.random() < 0.55:
            paddy_taro.append((r.uniform(px0 + 0.6, px1 - 0.6), r.uniform(py0 + 0.6, py1 - 0.6), -0.35))
    TAROS = paddy_taro + ground_taro


# the enemies: x, y, z (its feet), type (0 viper, 6 macaque; the harmless: 13 buffalo, 14
# chicken, 15 frog, 16 carp, 17 butterflies), flags
enemies = [(21.0, 25.5, -0.35, 0, 0), (35.0, 41.0, -0.35, 0, 0), (28.0, 57.0, -0.35, 0, 0), (42.0, 65.0, -0.35, 0, 0),
           (21.0, 49.0, -0.35, 0, 0),
           (75.0, 77.5, 0, 6, 0), (39.0, 86.0, 0, 6, 0), (97.0, 35.0, 0, 6, 0), (65.0, 70.5, 0, 6, 0),
           (88.5, 71.5, 0, 13, 0), (50.5, 30.5, 0, 13, 0),
           (57.5, 46.0, 0, 14, 0), (64.0, 54.5, 0, 14, 0), (66.0, 27.0, 0, 14, 0), (79.0, 72.0, 0, 14, 0),
           (52.0, 31.5, 0, 14, 0), (94.5, 50.0, 0, 14, 0),
           (24.5, 26.0, 0, 15, 0), (31.5, 42.0, 0, 15, 0), (38.5, 58.0, 0, 15, 0), (28.0, 37.5, 0, 15, 0),
           (35.0, 61.5, 0, 15, 0),
           (80.0, 44.5, -1.3, 16, 0), (82.0, 47.0, -1.2, 16, 0), (74.0, 53.0, -1.3, 16, 0), (80.0, 53.5, -1.2, 16, 0),
           (73.5, 44.0, -1.3, 16, 0),
           (85.5, 58.0, 0.0, 17, 0), (47.0, 69.0, 0.0, 17, 0), (70.0, 30.0, 0.0, 17, 0)]
pickups = [
    (1, 57.5, 63.4, 2.2),               # the headman's front room
    (1, LANE['x0'] + 2.5, 24.0, 5.45),  # on the lane house's roof (the crates)
    (1, 72.0, 35.5, 0),                 # under the pondside house
    (1, 93.6, 65.5, 2.0),               # in the east house
    (1, SHRP[0] + 0.6, SHRP[2] + 3.4, 0.5),     # on the shrine
    (1, WELLX + 0.5, WELLY + 0.5, WELLZ),       # at the bottom of the well
    (1, BRX + 0.6, 49.1, 0.25),         # on the bridge's rotten planks
    (1, 19.5, 67.5, -0.35),             # in the far paddy
    (1, HUT[0] + 1.0, HUT[2] + 3.0, 0),         # in the smouldering hut
    (1, 23.5, 83.5, 1.8),               # in the fallen house (past its rotten porch)
    (1, 81.0, 45.0, -2.0),              # on the pond's bottom
    (1, 102.5, 94.0, 0),                # in the north-east corner
    (1, 81.0, 90.0, 1.8),               # in a house at the north edge
    (1, 38.5, 17.5, 0),                 # under a house in the south-west
    (1, GHUTS[2][0] + 2.0, GHUTS[2][2] + 2.5, 0),   # in a hut east
    (1, 104.5, 15.5, 0),                # in the south-east corner
    (2, door_mid(HM), HM['y1'] - 1.0, 2.2),         # the relic: the headman's back room
    (5, WELLX + 4.5, WELLY + 0.5, WELLZ + 1.5),     # the lantern, in the drain
    (3, SHRP[0] + 2.0, SHRP[2] + 1.4, 0.5),         # a totem, at the spirit house
    (4, 46.5, 60.5, 0), (4, 45.5, 72.5, 0), (4, 98.5, 52.5, 0), (4, 66.5, 29.0, 0), (4, 30.5, 76.5, 0),
    (0, 52.0, 58.5, 0), (0, 86.0, 60.0, 0), (0, 68.0, 76.0, 0), (0, 24.0, 74.0, 0), (0, 92.0, 33.0, 0),
]
darts = []
HEAR = []
HEARZ = 2.5
DARTLEN = 2.9


def ferns_list():
    return [(x, y, 0.0, 1.0 if i % 3 else 1.4) for i, (x, y) in enumerate(FERNSPOTS)]


def static_extra():
    return []


START = (53.5, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(59.5, 12.0, 0.0, 16384), (55.5, 46.5, 0.0, 16384), (75.5, 70.5, 0.0, 16384), (30.0, 72.0, 0.0, 16384),
         (95.5, 38.5, 0.0, 32768), (63.5, 92.5, 0.0, 16384)]
