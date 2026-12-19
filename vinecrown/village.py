#!/usr/bin/env python3
# village.py - phase 1 of Vinecrown, the abandoned village: the journey's first phase (python3
# vinegen.py outdir village.py). A stilt-house village at the jungle's edge, long left and
# taken back by the green, hedged in by the jungle. You come in from the south. West, the
# rice paddies gone to marsh (knee-deep: they slow you), vipers in them; the square in the
# middle with the dry well (a long drop; at its bottom a drain runs east and comes out under
# the pond); the pond east of it, a plank bridge across it rotten in the middle, carp in it;
# a little shrine north-east of it; seven stilt houses: the headman's north of the square
# (a tile roof; the relic, a gold buddha, in its back room behind a vine curtain), one with a
# rotten porch and its roof fallen in, and a hut on the ground that smoulders and flares up.
# Sixteen gold coins (twelve lift the gate's bar), the lantern hidden in the drain, four
# waystones. Macaques that steal coins; harmless, a water buffalo grazing in a lane (it
# doesn't move aside), chickens, frogs, butterflies. The way out: the gate in the north hedge.
# Run inside vinegen.py: its names (open_box, cells, box, mover, ...) are this file's too.

PHASENUM = 1
W, H = 50, 47               # the map, in cells: the village is 2-47 across, 2-42 up; the hedge
                            # all round, the gate's passage through it north (x 24-26)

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

WELLX, WELLY, WELLZ = 25, 21, -7.0          # the well's cell and its dry bottom
TUNX1 = 34                                  # the drain: x 26-34 along y 21, up 0.5 a cell
PONDB = (35, 45, 12, 22)                    # the pond's basin (cells)
WATERZ = -0.3
POOL = (34, 45, 12, 22)                     # (from the drain's last cell)

# the houses: x0, x1, y0, y1, the floor's height, the porch's side (and the steps' cells along
# it), the roof, what's odd about it
HOUSES = [
    dict(name='headman', x0=21, x1=30, y0=32, y1=38, fz=2.2, side='s', steps=(24, 26), roof='T_ROOFTILE'),
    dict(name='lane', x0=19, x1=24, y0=6, y1=10, fz=1.8, side='e', steps=(7, 9), roof='T_THATCH'),
    dict(name='pondside', x0=30, x1=34, y0=9, y1=14, fz=1.8, side='w', steps=(10, 12), roof='T_THATCH'),
    dict(name='east', x0=36, x1=41, y0=32, y1=37, fz=2.0, side='s', steps=(38, 40), roof='T_THATCH'),
    dict(name='fallen', x0=3, x1=8, y0=33, y1=38, fz=1.8, side='e', steps=(35, 37), roof='T_THATCH',
         rotten=True, roofcut=5.0),
    dict(name='southeast', x0=40, x1=45, y0=3, y1=7, fz=1.6, side='n', steps=(42, 44), roof='T_THATCH'),
    dict(name='north', x0=33, x1=37, y0=38, y1=42, fz=1.8, side='w', steps=(39, 41), roof='T_THATCH'),
]
HUT = (12, 16, 33, 37)                      # the smouldering hut (on the ground)
SHRP = (42, 46, 23, 27)                      # the shrine's platform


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


def build_level():
    open_box(0, W, 0, H, 6.5, ZTOP, CLIFFTOP)          # the hedge's top all round
    set_material(0, W, 0, H, 'T_LEAFY')                 # the hedge: a wall of leaves
    set_material(2, 48, 2, 43, 'T_DIRT')
    for x in range(2, 48):
        for y in range(2, 43):
            cells[x][y] = [(0, ZTOP, DIRT)]
    # the gate's passage through the north hedge, to the jungle path
    for x in range(24, 26 + 1):
        for y in range(43, 46):
            cells[x][y] = [(0, ZTOP, GRASS)]
    # the paddies: twelve, three across, four up, dikes between them (x 2-17, y 5-29)
    for (px0, px1) in ((3, 7), (8, 12), (13, 17)):
        for (py0, py1) in ((6, 11), (12, 17), (18, 23), (24, 29)):
            for x in range(px0, px1):
                for y in range(py0, py1):
                    cells[x][y] = [(-0.35, ZTOP, PADDY)]
    # the pond's basin, deeper at its west end where the drain comes in
    for x in range(PONDB[0], PONDB[1]):
        for y in range(PONDB[2], PONDB[3]):
            cells[x][y] = [(-3.0 if (x < 37 and y >= 19) else -2.0, ZTOP, POND)]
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
    # the smouldering hut, on the ground
    set_material(HUT[0], HUT[1], HUT[2], HUT[3], 'T_BOARDS')
    for x in range(HUT[0], HUT[1]):
        for y in range(HUT[2], HUT[3]):
            cells[x][y] = [(0, 2.0, HUTIN), (2.2, ZTOP, ROOFTOP)]
    # the shrine's platform
    set_material(SHRP[0], SHRP[1], SHRP[2], SHRP[3], 'T_CARVED')
    for x in range(SHRP[0], SHRP[1]):
        for y in range(SHRP[2], SHRP[3]):
            cells[x][y] = [(0.5, ZTOP, SHRINE)]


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


def build_house(h):
    x0, x1, y0, y1, fz, s = h['x0'], h['x1'], h['y0'], h['y1'], h['fz'], h['side']
    a, b = h['steps']
    dm = (a + b) / 2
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
        wall_run(0, 35.9, x0 + 0.1, x1 - 0.1, z0, z1, 'T_BOARDS', [(25, 26, z0, z0 + 1.8)])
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
    # the hut: its walls on the ground, a door south, a thatch roof
    x0, x1, y0, y1 = HUT
    wall_run(0, y0, x0, x1, 0, 2.0, 'T_BOARDS', [(13.5, 14.5, 0, 1.8)])
    wall_run(0, y1 - 0.1, x0, x1, 0, 2.0, 'T_BOARDS', [])
    wall_run(1, x0, y0 + 0.1, y1 - 0.1, 0, 2.0, 'T_BOARDS', [])
    wall_run(1, x1 - 0.1, y0 + 0.1, y1 - 0.1, 0, 2.0, 'T_BOARDS', [(34.5, 35.5, 0.9, 1.6)])
    gable(x0, x1, y0, y1, 2.2, 1.3, 'T_THATCH')
    # the well: a ring of stones round it, a frame and its beam over it
    for (a0, a1, b0, b1) in ((24.75, 26.25, 20.75, 21.0), (24.75, 26.25, 22.0, 22.25), (24.75, 25.0, 21.0, 22.0),
                             (26.0, 26.25, 21.0, 22.0)):
        box(a0, a1, b0, b1, 0, 0.6, 'T_STONEBODY', faces='+x -x +y -y +z', light=200)
    for x in (24.87, 26.13):
        post(x, 21.5, 0.6, 2.0, r=0.07)
    box(24.8, 26.2, 21.45, 21.55, 2.0, 2.1, 'T_BARK', lm=False, light=170)
    # the shrine: a pedestal and a little spirit house on it, a roof of tiles
    box(43.55, 44.45, 25.0, 25.9, 0.5, 1.4, 'T_CARVED', faces='+x -x +y -y +z', light=200)
    box(43.4, 44.6, 24.85, 26.05, 1.4, 2.0, 'T_STONEBODY', faces='+x -x +y -y', light=200)
    for (p0, e1, e2) in (((43.3, 24.75, 2.0), (1.4, 0, 0), (0.7, 0.7, 0.6)),
                         ((44.7, 26.15, 2.0), (-1.4, 0, 0), (-0.7, -0.7, 0.6)),
                         ((44.7, 24.75, 2.0), (0, 1.4, 0), (-0.7, 0.7, 0.6)),
                         ((43.3, 26.15, 2.0), (0, -1.4, 0), (0.7, -0.7, 0.6))):
        quad(p0, e1, e2, 'T_ROOFTILE', tri=True, light=200)
    # the bridge over the pond: its deck on posts (the middle planks are movers: rotten)
    for (d0, d1) in ((11.5, 15.9), (18.1, 22.5)):
        box(39.0, 40.2, d0, d1, 0.1, 0.25, 'T_PLANK', light=200)
        rail(39.0, 39.06, d0, d1, 0.25)
        rail(40.14, 40.2, d0, d1, 0.25)
    for y in (12.0, 14.0, 15.8, 18.2, 20.0, 22.0):
        for x in (39.05, 40.15):
            post(x, y, -2.0, 0.1, r=0.06)
    # the stacked crates by the lane house's south wall: up to its roof
    for k in range(5):                  # (columns 0.7 higher each, west to east)
        cx = 19.4 + 0.8 * k
        for j in range(k + 1):
            box(cx - 0.4, cx + 0.4, 4.8, 5.6, 0.7 * j, 0.7 * j + 0.7, 'T_CRATE', lm=False, light=190,
                uvmode='local')
    # the gate in the north hedge: its posts and the beam over it (the bar is a mover)
    for x in (23.85, 27.15):
        box(x - 0.15, x + 0.15, 42.85, 43.25, 0, 3.0, 'T_BARK', light=200)
    box(23.7, 27.3, 42.9, 43.2, 2.8, 3.05, 'T_BARK', lm=False, light=200)


# the knee-deep water over each paddy (vinegen draws it; their floors' surface 4 slows you)
SHALLOWS = [(px0, px1, py0, py1, -0.08) for (px0, px1) in ((3, 7), (8, 12), (13, 17))
            for (py0, py1) in ((6, 11), (12, 17), (18, 23), (24, 29))]
ALTAR = (25.0, 44.5)                        # (not used here: the way out is EXIT)
EXIT = (24.0, 27.0, 44.2, 46.0, -0.5)       # x0, x1, y0, y1, the lowest z
EXITGLOW = (25.5, 45.0, 0.0)

SUN = np.array((0.45, -0.55, 0.7))
SUN /= np.linalg.norm(SUN)
torches = [(42.4, 23.4, 1.4), (45.6, 23.4, 1.4)]
VOIDZ = -10.0
AMB = 0.22


def coconut(r=0.13):
    # a coconut: a rough ball, its bottom at 0
    q0 = len(quads)
    ball(r, 'T_COCONUT', kind='mover', lm=False, light=255, uvmode='local')
    for q in quads[q0:]:
        q['p0'] = q['p0'] + np.array((0, 0, r))


def build_movers():
    # the vine curtain over the headman's back room's door
    mover(3, vine_quads(25, 26, 35.95, 2.2, 4.0), 25.5, 35.95, -100, 0, 0)
    # the gate's bar: a frame of bamboo poles; it lifts once 12 coins are found
    def bar():
        for i in range(9):
            x = 24.05 + i * 0.36
            box(x, x + 0.12, 43.0, 43.12, 0, 2.2, 'T_BAMBOO', kind='mover', lm=False, light=255, uvmode='local')
        for z in (0.4, 1.6):
            box(23.95, 27.05, 43.0, 43.12, z, z + 0.14, 'T_BARK', kind='mover', lm=False, light=255,
                uvmode='local')
    mover(0, bar, 25.5, 43.06, 0, 2.6, 0, need=PH_QUOTA, dirn=1)
    # roof tiles slipping off the headman's eaves as you come up the steps
    for (x, d) in ((24.6, 15), (25.5, 35), (26.4, 55)):
        mover(4, block_quads(x - 0.22, x + 0.22, 31.55, 31.85, 0.07, 'T_ROOFTILE'), x, 31.7, 2.2, 4.15, 4.15,
              trig=(25.5, 29.0, 1.0), size=0.3, dmg=8, delay=d)
    # coconuts falling as you pass under the palms
    for i, d in ((0, 10), (2, 12), (4, 8), (6, 14)):
        cx, cy, ht = palm_top(i)
        mover(4, coconut, cx, cy, 0, ht - 0.45, ht - 0.45, trig=(cx, cy, 1.1), size=0.25, dmg=6, delay=d)
    # the fallen house's rotten porch planks, and the bridge's: they give way under you
    for h in HOUSES:
        for (x, y) in rotten_cells(h):
            mover(7, block_quads(x, x + 1, y, y + 1, 0.2, 'T_PLANK'), x + 0.5, y + 0.5, 0, 0, h['fz'] - 0.2,
                  size=0.5, delay=30)
    for (y0, y1) in ((15.9, 17.0), (17.0, 18.1)):
        mover(7, block_quads(39.0, 40.2, y0, y1, 0.15, 'T_PLANK'), 39.6, (y0 + y1) / 2, -1.95, 0, 0.1, size=0.6,
              delay=30)


# the hazards that aren't movers: the hut's embers, and the fire that flares up in it
hazards = [
    dict(kind='fire', x=14.6, y=35.8, z=0.0, r=0.2, h=0.35, dmg=3),
    dict(kind='fire', x=14.0, y=35.3, z=0.0, r=0.9, h=1.7, dmg=10, trig=2.0),
]
plates = []

trees = [(3.5, 3.5), (46.5, 3.0), (3, 41.5), (46.5, 41.5), (17.5, 41.5), (30.0, 42.2), (46.5, 13.5)]
palms = [(18.5, 14.0), (32.5, 28.5), (18.5, 26.0), (36.5, 9.5), (46.0, 31.5), (28.5, 15.0), (10.5, 31.0),
         (2.8, 31.5), (42.0, 40.0), (14.5, 40.5)]
BANANAS = [(20.0, 30.5, 0), (18.3, 33.5, 0), (31.5, 33.5, 0), (34.8, 27.0, 0), (46.5, 20.5, 0), (46.3, 25.0, 0),
           (29.0, 4.0, 0), (36.0, 5.0, 0), (38.0, 25.5, 0), (9.5, 40.5, 0), (17.8, 3.2, 0),
           (40.5, 41.5, 0), (34.5, 31.0, 0), (27.0, 40.8, 0), (37.5, 6.5, 0)]
BAMBOO = [(2.8, 12.0, 0), (2.8, 19.5, 0), (47.2, 37.0, 0), (21.0, 41.8, 0), (38.0, 2.8, 0), (8.0, 41.8, 0),
          (47.2, 8.0, 0)]
TAROS = [(4.0, 27.5, -0.35), (6.0, 25.0, -0.35), (14.0, 7.0, -0.35), (9.0, 19.0, -0.35), (15.5, 13.5, -0.35),
         (34.4, 12.5, 0), (46.0, 12.0, 0), (33.5, 22.5, 0), (22.0, 15.5, 0), (31.0, 25.5, 0), (11.0, 31.8, 0)]

# the enemies: x, y, z (its feet), type (0 viper, 6 macaque; the harmless: 13 buffalo, 14
# chicken, 15 frog, 16 carp, 17 butterflies), flags
enemies = [(5.0, 14.5, -0.35, 0, 0), (14.5, 26.0, -0.35, 0, 0), (9.5, 20.5, -0.35, 0, 0),
           (38.5, 40.5, 0, 6, 0), (17.5, 37.5, 0, 6, 0), (46.0, 17.0, 0, 6, 0),
           (19.6, 31.6, 0, 13, 0),
           (22.5, 18.0, 0, 14, 0), (28.0, 24.5, 0, 14, 0), (28.5, 12.6, 0, 14, 0), (38.5, 34.0, 0, 14, 0),
           (23.0, 25.0, 0, 14, 0),
           (7.5, 9.0, 0, 15, 0), (12.5, 20.0, 0, 15, 0), (9.5, 23.5, 0, 15, 0), (17.5, 15.0, 0, 15, 0),
           (42.5, 14.5, -1.3, 16, 0), (43.0, 16.0, -1.2, 16, 0), (36.5, 17.5, -1.3, 16, 0), (37.5, 15.0, -1.2, 16, 0),
           (42.5, 19.5, -1.3, 16, 0),
           (40.0, 28.0, 0.0, 17, 0), (16.0, 31.0, 0.0, 17, 0)]
pickups = [
    (1, 23.0, 33.4, 2.2),               # the headman's front room
    (1, 27.6, 35.2, 0),                 # under the headman's house, between its stilts
    (1, 21.5, 8.0, 5.45),               # on the lane house's roof (the crates)
    (1, 20.0, 8.8, 1.8),                # in the lane house
    (1, 32.0, 11.5, 0),                 # under the pondside house
    (1, 39.6, 35.5, 2.0),               # in the east house
    (1, 42.6, 26.4, 0.5),               # on the shrine
    (1, 46.6, 27.6, 0),                 # behind the shrine
    (1, 25.5, 21.5, WELLZ),             # at the bottom of the well
    (1, 39.6, 16.5, 0.25),              # on the bridge's rotten planks
    (1, 4.5, 26.0, -0.35),              # in a paddy, among the taro
    (1, 10.0, 8.5, -0.35),              # in another
    (1, 13.0, 36.0, 0),                 # in the smouldering hut
    (1, 4.5, 36.5, 1.8),                # in the fallen house (past its rotten porch)
    (1, 42.5, 13.5, -2.0),              # on the pond's bottom
    (1, 45.0, 39.5, 0),                 # by the north-east bananas
    (2, 25.5, 37.0, 2.2),               # the relic: the headman's back room
    (5, 29.5, 21.5, WELLZ + 1.5),       # the lantern, in the drain
    (3, 44.0, 24.4, 0.5),               # a totem, at the spirit house
    (4, 7.5, 15.5, 0), (4, 15.5, 38.0, 0), (4, 41.0, 30.5, 0),
    (0, 20.3, 30.0, 0), (0, 34.3, 26.5, 0), (0, 45.6, 21.2, 0),
]
darts = []
HEAR = []
HEARZ = 2.5
DARTLEN = 2.9


def ferns_list():
    return [(2.8, 7.5, 0.0), (47.2, 15.5, 0.0), (47.2, 28.0, 0.0), (6.0, 42.0, 0.0), (28.0, 42.0, 0.0),
            (18.0, 20.0, 0.0), (32.5, 17.0, 0.0), (35.0, 29.5, 0.0), (11.0, 41.8, 0.0), (47.0, 5.0, 0.0)]


def static_extra():
    return []


START = (25.5, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(25.5, 5.0, 0.0, 16384), (21.5, 24.0, 0.0, 16384), (22.5, 40.0, 0.0, 16384), (46.0, 10.5, 0.0, 32768)]
