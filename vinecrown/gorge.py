#!/usr/bin/env python3
# gorge.py - phase 3 of Vinecrown, the waterfall gorge (python3 vinegen.py outdir gorge.py). A
# deep river gorge running south to north, jungle on its rims (the DMZ). Ledges step down
# both walls in tiers to the river far below; ramps join the tiers, and the tiers break off
# here and there (a drop, or a wall). Bridges cross at the middle tier, their middle planks
# loose. Two ravines cut into the rims, bottomless; a pillar stands in each, reached over
# planks that give way. A great waterfall at the north end: behind it a ledge, and a cleft
# into the dark, the way out, shut by a slab until six sun stones are found. You start on the
# east rim, on the path in from the jungle.
# Build step 1 of the plan (docs/vinecrown-phases-proposal.md): what the programs already
# do. The fog, being swept downstream, swaying bridges, hornets, eagles, egrets, the torch
# and the gorge's own sounds and textures come in the next steps.
# Run inside vinegen.py: its names (open_box, cells, box, mover, ...) are this file's too.

PHASENUM = 3
DMZ = 14
VW, VH = 72, 156            # the gorge itself (x 14-86, y 14-170)
W, H = VW + 2 * DMZ, VH + 2 * DMZ
X0, Y0, X1, Y1 = DMZ, DMZ, DMZ + VW, DMZ + VH

PH_NAME = 'THE WATERFALL GORGE'
PH_DESC = 'LEDGES, ROPE BRIDGES AND A RIVER FAR BELOW'
PH_TNAME = 'SUN STONES'
PH_TTEX = ('T_SUNSTONE', 0.4, 0.4, 32, 32)
PH_RTEX = ('T_SUNDISK', 0.55, 0.55, 32, 32)    # the relic: the golden sun disk
PH_MSTART = 'FIND 6 SUN STONES. THE WAY ON IS BEHIND THE FALLS'
PH_MFOUND = 'A SUN STONE!'
PH_MOPEN = 'THE STONE BEHIND THE FALLS HAS SUNK'
PH_QUOTA = 6
PH_NEXT = 4
PH_TVALUE = 400
PH_RVALUE = 2000
PH_TSOUND = 1

ROCK = dict(f='T_STONEFLOOR', c=None, w='T_STRATA', s=0)
LEDGE = dict(f='T_DIRT', c=None, w='T_STRATA', s=0)
RIM = dict(f='T_FOREST', c=None, w='T_STRATA', s=0)
BED = dict(f='T_MUD', c=None, w='T_WETROCK', s=0)
TUN = dict(f='T_STONEFLOOR', c='T_STONEDARK', w='T_STONEDARK', s=0)
NICHE = dict(f='T_STONEFLOOR', c='T_STRATA', w='T_STRATA', s=0)

# the tiers: (the distance from the river's middle where it starts, its floor)
TIERS = [(0.0, -17.0), (4.0, -13.0), (6.0, -9.0), (9.0, -5.0), (12.0, -1.5), (16.0, 0.0)]
WATERZ = -14.0
VOIDZ = -26.0


def xr(y):
    # the river's middle at y
    return 50.0 + 5.0 * math.sin((y - 14) / 18.0)


def tier_of(x, y):
    d = abs(x + 0.5 - xr(y + 0.5))
    t = 0
    for k, (d0, z) in enumerate(TIERS):
        if d >= d0:
            t = k
    return t


# the ramps between tiers (side: -1 west, 1 east; the lower tier; the row they start at):
# each climbs north over ten rows
RAMPS = [(1, 4, 16), (1, 3, 28), (1, 2, 40), (1, 1, 52), (1, 1, 104), (1, 2, 116), (1, 3, 128), (1, 4, 152),
         (-1, 4, 20), (-1, 3, 58), (-1, 2, 70), (-1, 1, 82), (-1, 1, 136), (-1, 2, 146), (-1, 3, 156)]
BRIDGES = [40.0, 80.0, 118.0, 150.0]        # (rows: across at the middle tier, -9)
RAVW = (X0 + 3, 60, 68)                     # the west ravine: x from X0 + 3 to the rim's edge, rows
RAVE = (X1 - 3, 120, 128)                   # the east ravine
FALLSY = 166                                # the falls' face; the ledge behind it, rows 166-169
TUNY0, TUNY1 = Y1, Y1 + 10                  # the cleft, into the north DMZ
SPIRE = (X0 + 6, 140)                       # the rock spire on the west rim (the relic on top)


NICHEC = (max(x for x in range(X0, 50) if tier_of(x, 100) == 4), 100)    # the niche behind vines (west)


def ramp_at(x, y, side, t):
    # the ramp's floor if (x, y) is in the band of tier t + 1 on this side within its rows, in
    # its two cells nearest the river (the rest of the band stays a walkway at its height:
    # a ramp across the whole band walled the ledge off)
    if tier_of(x - side, y) >= t and tier_of(x - 2 * side, y) >= t:
        return None
    for (s, lo, y0) in RAMPS:
        if s == side and lo + 1 == t and y0 <= y < y0 + 10:
            z0, z1 = TIERS[lo][1], TIERS[lo + 1][1]
            return z0 + (z1 - z0) * (y - y0 + 1) / 10.0
    return None


def broken(side, t, y):
    # a tier's stretch of eight rows: 0 as it is, 1 walled up (the tier above's height), 2 broken
    # off (the tier below's): never near a ramp or a bridge. (Not used now: each cut the ledge
    # in two, and the ledges must all join up, every way, to the rim)
    if True or t in (0, 1, 5):
        return 0
    seg = (y - Y0) // 8
    for (s, lo, y0) in RAMPS:
        if s == side and abs(y - y0 - 5) < 12:
            return 0
    for by in BRIDGES:
        if abs(y - by) < 8:
            return 0
    r_ = random.Random(seg * 31 + t * 7 + (side + 1) * 101).random()
    return 1 if r_ < 0.15 else 2 if r_ < 0.32 else 0


def build_level():
    for x in range(W):
        for y in range(H):
            cells[x][y] = [(0.0, ZTOP, RIM)]
    set_material(0, W, 0, H, 'T_STRATA')
    for x in range(X0, X1):
        for y in range(Y0, Y1):
            t = tier_of(x, y)
            side = -1 if x + 0.5 < xr(y + 0.5) else 1
            z = TIERS[t][1]
            b = broken(side, t, y)
            if b == 1 and t < 5:
                z = TIERS[t + 1][1]
            elif b == 2 and t > 1:
                z = TIERS[t - 1][1]
            rz = ramp_at(x, y, side, t)
            if rz is not None:
                z = rz
            at = BED if t == 0 else RIM if t == 5 else LEDGE
            cells[x][y] = [(round(z, 3), ZTOP, at)]
    # the pillar in the river (a sun stone on it)
    px, py = int(xr(90.5)), 90
    cells[px][py] = [(-12.5, ZTOP, ROCK)]
    for x in range(px + 1, px + 5):         # (stones out to it from the east, just above the water,
        if cells[x][py][0][0] < -13.4:      # rising to it a step at a time)
            cells[x][py] = [(-12.5 - 0.25 * (x - px), ZTOP, ROCK)]
    # the ravines: bottomless, into the mist; a pillar in each
    for (xa, y0, y1), side in ((RAVW, -1), (RAVE, 1)):
        for y in range(y0, y1):
            edge = int(xr(y + 0.5) - 16) if side < 0 else int(xr(y + 0.5) + 16)
            xs = range(xa, edge) if side < 0 else range(edge + 1, xa)
            for x in xs:
                cells[x][y] = [(-40.0, ZTOP, ROCK)]
        pxr = xa + 4 if side < 0 else xa - 5
        cells[pxr][y0 + 4] = [(0.0, ZTOP, ROCK)]
    # the waterfall's pool, and the ledge behind the falls, at -9
    for y in range(FALLSY, Y1):
        for x in range(int(xr(y) - 9), int(xr(y) + 10)):
            cells[x][y] = [(-9.0, ZTOP, LEDGE)]
    # the niche behind vines, in the west wall at -5 (from the tier at -5)
    nx_, ny_ = NICHEC
    for x in range(nx_ - 2, nx_ + 1):
        cells[x][ny_] = [(-5.0, -3.0, NICHE), (TIERS[4][1], ZTOP, LEDGE)]
    # the rock spire on the west rim: broken steps up to its top at 4
    sx, sy = SPIRE
    for k in range(9):
        cells[sx][sy + k] = [(round(0.45 * (k + 1), 2), ZTOP, ROCK)]
    for x in range(sx - 1, sx + 2):
        cells[x][sy + 9] = [(4.0, ZTOP, ROCK)]
        cells[x][sy + 10] = [(4.0, ZTOP, ROCK)]
    # the jungle on the rims, and the path in (east rim)
    dmz_build(floor=RIM)
    # the cleft from behind the falls into the north rock: the way out
    xc = int(xr(168))
    for x in range(xc - 1, xc + 2):
        for y in range(TUNY0, TUNY1):
            cells[x][y] = [(-9.0, -6.4, TUN), cells[x][y][-1]]
            material[x][y] = TX['T_STONEDARK']
    place_things()


DMZPATHS = [(72, 75, 2, Y0 + 1)]
POOL = (39, 61, Y0, FALLSY)
SHALLOWS = []
XC = int(xr(168))
ALTAR = (XC + 0.5, TUNY1 - 2.0)
EXIT = (XC - 1.0, XC + 2.0, TUNY1 - 4.0, TUNY1 - 1.0, -9.5)
EXITGLOW = (XC + 0.5, TUNY1 - 2.5, -9.0)
# the falls: a sheet of water from the rim to the pool (drawn as the water is; you pass
# through it)
FALLS = [(1, -1, FALLSY + 1.0, (-9.0, 0.0), (int(xr(FALLSY)) - 4.0, int(xr(FALLSY)) + 5.0)),
         (1, -1, FALLSY + 0.0, (WATERZ, -9.0), (int(xr(FALLSY)) - 4.0, int(xr(FALLSY)) + 5.0))]

SUN = np.array((0.25, -0.3, 0.92))
SUN /= np.linalg.norm(SUN)
torches = []
AMB = 0.3
FOG = (0x0BCD, 2.6, 3)         # the mist off the river: far things fade to a pale gray-blue


def build_props():
    # the bridges: their decks at -9 either side of the loose middle, rope rails
    # (the decks you stand on: not drawn; their pictures sway: build_movers)
    for by in BRIDGES:
        c = xr(by + 0.8)
        for (a, b) in ((c - 6.6, c - 1.5), (c + 1.5, c + 6.6)):
            box(a, b, by, by + 1.6, -9.2, -9.0, 'T_PLANK', kind='hidden', lm=False, light=200)
    # the posts of the planks over the ravines
    for (xa, y0, y1), side in ((RAVW, -1), (RAVE, 1)):
        pxr = xa + 4 if side < 0 else xa - 5
        for yy in (y0 + 5.0, y1 - 0.05):
            for x in (pxr + 0.1, pxr + 0.85):
                box(x - 0.05, x + 0.05, yy - 0.05, yy + 0.05, -1.0, 0.0, 'T_BARK', lm=False, light=170)


def coconut(r=0.13):
    q0 = len(quads)
    ball(r, 'T_COCONUT', kind='mover', lm=False, light=255, uvmode='local')
    for q in quads[q0:]:
        q['p0'] = q['p0'] + np.array((0, 0, r))


def build_movers():
    # the slab across the cleft: it sinks once six sun stones are found
    mover(0, gate_quads(XC - 1, XC + 2, TUNY0 + 0.1, TUNY0 + 0.4, 2.6), XC + 0.5, TUNY0 + 0.25, -11.6, -9.0, -9.0,
          need=PH_QUOTA)
    # the vines over the niche
    nx_, ny_ = NICHEC
    mover(3, lambda: face(0, 1, nx_ + 0.98, (ny_, ny_ + 1), (-5.0, -3.0), 'T_VINES', kind='vine', lm=False,
                          light=255, uvmode='local'), nx_ + 1.0, ny_ + 0.5, -100, 0, 0)
    # the bridges' ends: they rock about their length (made round the pivot: the deck's
    # middle line), deck, rope rails and posts
    for k, by in enumerate(BRIDGES):
        c = xr(by + 0.8)
        for (a, b) in ((c - 6.6, c - 1.5), (c + 1.5, c + 6.6)):
            mx = (a + b) / 2

            def half(a=a, b=b, mx=mx):
                kw = dict(kind='mover', lm=False, light=255, uvmode='local')
                box(a - mx, b - mx, -0.8, 0.8, -0.1, 0.1, 'T_PLANK', **kw)
                for yy in (-0.78, 0.74):
                    box(a - mx, b - mx, yy, yy + 0.04, 0.9, 0.95, 'T_BARK', **kw)
                    for x in (a - mx, b - mx - 0.05):
                        box(x, x + 0.05, yy, yy + 0.05, 0.1, 0.95, 'T_BARK', **kw)
            mover(9, half, mx, by + 0.8, 0, 0, -9.1, spin=3.0, rate=2.6 + 0.3 * k, dirn=1)
    # the bridges' loose middle planks
    for by in BRIDGES:
        c = xr(by + 0.8)
        for i in range(3):
            a = c - 1.5 + i
            mover(7, block_quads(a, a + 1, by, by + 1.6, 0.2, 'T_PLANK'), a + 0.5, by + 0.8, -39.2, -9.0, -9.2,
                  size=0.5, delay=30)
    # the planks out to the ravines' pillars (from the north side)
    for (xa, y0, y1), side in ((RAVW, -1), (RAVE, 1)):
        pxr = xa + 4 if side < 0 else xa - 5
        for yy in range(y0 + 5, y1):
            mover(7, block_quads(pxr + 0.1, pxr + 0.9, yy, yy + 1, 0.2, 'T_PLANK'), pxr + 0.5, yy + 0.5, -40.2, 0.0,
                  -0.2, size=0.5, delay=25)
    # falling rocks over the ledges, set off as you pass
    for (x, y, z, d) in ROCKS:
        mover(4, block_quads(x - 0.35, x + 0.35, y - 0.35, y + 0.35, 0.6, 'T_STONEBODY'), x, y, z, z + 4.0, z + 4.0,
              trig=(x, y, 1.0), size=0.35, dmg=12, delay=d)
    # rockslides: boulders rolling south along the high ledges
    for (x, y, z) in SLIDES:
        mover(5, lambda: ball(0.6, 'T_CLIFF', kind='mover', lm=False, light=255, uvmode='local'),
              x, y, 0, 0, z + 0.6, trig=(x, y - 6.0, 1.0), size=0.6, length=11.0, speed=4.0, dirn=3, dmg=20,
              delay=10)


# the river: fall in and it sweeps you downstream, hurt, to a landing on the low ledge at the
# south end of each stretch (six stretches, from the falls' pool to the south end); a little
# pull south as well, felt only for the moment before
hazards = []
_yb = [Y0, 40, 66, 92, 118, 144, FALLSY]
for _i in range(6):
    _ya, _yz = _yb[_i], _yb[_i + 1]
    _ly = _ya + 1.5
    _side = 1 if _i % 2 == 0 else -1
    hazards.append(dict(kind='sweep', x=xr((_ya + _yz) / 2), y=(_ya + _yz) / 2, z=TIERS[1][1] + 0.45 + 1 / 128,
                        rx=10.0, ry=(_yz - _ya) / 2, lx=round(xr(_ly) + 5.0 * _side, 2), ly=_ly, dmg=10))
# the sounds from places: the falls' roar (loud near, a far rumble out to 40), the bridges'
# ropes creaking, the river along its length
hazards.append(dict(kind='sound', x=XC + 0.5, y=FALLSY + 1.0, z=-6.0, near='falls', far='fallsfar', range=40.0,
                    nearr=14.0, period=1.5))
for _by in BRIDGES:
    hazards.append(dict(kind='sound', x=xr(_by + 0.8), y=_by + 0.8, z=-9.0, near='creak', range=9.0, period=2.7))
for _y in range(Y0 + 12, FALLSY - 10, 26):
    hazards.append(dict(kind='sound', x=xr(_y), y=float(_y), z=WATERZ, near='river', range=10.0, period=1.15))
plates = []

trees, palms = [], []
TREEFERNS, HELICONIAS, BROMELIADS, LIANAS, FERNSPOTS = [], [], [], [], []
ROCKS, SLIDES = [], []


def floor_at(x, y):
    c = cells[int(x)][int(y)]
    return c[0][0] if c else None


def place_things():
    # once the cells are made: the falling rocks and rockslides on the ledges, the plants
    global trees, palms, TREEFERNS, HELICONIAS, BROMELIADS, LIANAS, FERNSPOTS, ROCKS, SLIDES
    # the heights of the things on the ledges, from the floor where they are (a ledge may be
    # broken off or walled up there)
    # (and moved off a wall: a thing against a higher neighbour is nudged away from it, so no
    # creature starts in the rock)
    def settle(x, y, r=0.45):
        z = floor_at(x, y)
        for _ in range(6):
            mx = my = 0
            for dx in (-r, 0, r):
                for dy in (-r, 0, r):
                    fz = floor_at(x + dx, y + dy)
                    if fz is None or fz > z + 0.3:
                        mx -= dx
                        my -= dy
            if not (mx or my):
                break
            x += 0.25 * (mx > 0) - 0.25 * (mx < 0)
            y += 0.25 * (my > 0) - 0.25 * (my < 0)
            z = floor_at(x, y)
        return x, y, z
    for i, e in enumerate(enemies):
        if e[3] not in (10, 11, 20):
            enemies[i] = settle(e[0], e[1]) + tuple(e[3:])
    for i, p_ in enumerate(pickups):
        pickups[i] = (p_[0],) + settle(p_[1], p_[2], 0.25)
    for i, s_ in enumerate(SAVES):
        SAVES[i] = settle(s_[0], s_[1], 0.35) + (s_[3],)
    avoid = [(p[1], p[2]) for p in pickups] + [(s[0], s[1]) for s in SAVES] + [(START[0], START[1])]

    def spot(n, tiers, sep, seed, wall=False):
        rr = random.Random(seed)
        out, tries = [], 0
        while len(out) < n and tries < 50000:
            tries += 1
            x, y = rr.uniform(X0 + 1, X1 - 1), rr.uniform(Y0 + 2, FALLSY - 2)
            z = floor_at(x, y)
            if z is None or z not in [TIERS[t][1] for t in tiers]:
                continue
            if wall:                    # (by the wall of the tier above)
                if not any((floor_at(x + dx, y) or -99) > z + 2 for dx in (-1, 1)):
                    continue
            if any((x - a) ** 2 + (y - b) ** 2 < sep * sep for (a, b) in out + avoid):
                continue
            out.append((round(x, 2), round(y, 2)))
        return out
    ROCKS = [(x, y, floor_at(x, y), 10 + 4 * (k % 3)) for k, (x, y) in enumerate(spot(10, (2, 3, 4), 9.0, 311, True))]
    avoid += [(a, b) for (a, b, c, d) in ROCKS]
    SLIDES = [(x, y, 0.0) for (x, y) in spot(40, (5,), 14.0, 312)
              if all(floor_at(x + dx, y - k) == 0.0 for k in range(13) for dx in (-0.7, 0, 0.7))][:6]
    avoid += [(a, b) for (a, b, c) in SLIDES]
    # thorn bushes on the rim (the reused hazard)
    for (x, y) in spot(10, (5,), 9.0, 320):
        hazards.append(dict(kind='thorns', x=x, y=y, z=0.0, rx=0.7, ry=0.7, h=1.25, dmg=5))
        avoid.append((x, y))
    trees = spot(22, (5,), 4.0, 313)
    avoid += trees
    palms = spot(10, (5,), 4.0, 314)
    avoid += palms
    TREEFERNS = [(x, y, 0.0) for (x, y) in spot(10, (5,), 3.0, 315)]
    HELICONIAS = [(x, y, floor_at(x, y)) for (x, y) in spot(12, (3, 4, 5), 3.0, 316)]
    BROMELIADS = [(x, y, floor_at(x, y)) for (x, y) in spot(30, (1, 2, 3, 4), 2.0, 317, True)]
    FERNSPOTS = [(x, y, floor_at(x, y)) for (x, y) in spot(60, (1, 2, 3, 4, 5), 1.6, 318, True)]
    LIANAS = [(x, y, floor_at(x, y) + 0.5, 0.0) for (x, y) in spot(30, (1, 2, 3), 3.0, 319, True)]


def ferns_list():
    return [(x, y, z, 1.0 if i % 3 else 1.5) for i, (x, y, z) in enumerate(FERNSPOTS)]


def static_extra():
    return []


# the enemies: x, y, z (its feet), type (0 viper, 1 creeper; the harmless: 10 parrot, 11 fish),
# flags; 19 a hornet swarm, 20 an eagle, 21 an egret
enemies = [(xr(30) + 10.5, 30.0, -5.0, 0, 0), (xr(64) - 10.5, 64.0, -5.0, 0, 0), (xr(96) + 7.5, 96.0, -9.0, 0, 0),
           (xr(126) - 7.5, 126.0, -9.0, 0, 0), (xr(140) + 13.5, 140.0, -1.5, 0, 0), (xr(50) - 13.5, 50.0, -1.5, 0, 0),
           (xr(110) + 10.5, 110.0, -5.0, 0, 0), (xr(158) - 10.5, 158.0, -5.0, 0, 0),
           (xr(70) + 7.5, 70.0, -9.0, 1, 0), (xr(100) - 7.5, 100.0, -9.0, 1, 0), (xr(134) + 7.5, 134.0, -9.0, 1, 0),
           (xr(36) - 13.5, 36.0, -1.5, 1, 0), (xr(162) + 13.5, 162.0, -1.5, 1, 0),
           (xr(44), 44.0, -15.5, 11, 0), (xr(88), 88.0, -15.5, 11, 0), (xr(124), 124.0, -15.5, 11, 0),
           (xr(160), 160.0, -15.5, 11, 0),
           (xr(60) + 5.0, 60.0, -13.0, 10, 0), (xr(114) - 5.0, 114.0, -13.0, 10, 0), (xr(146) + 5.0, 146.0, -13.0, 10, 0)]
# the hornet swarms (19) on the ledges, the eagles (20) wheeling high over the river, the
# egrets (21) on the low ledges by the water
enemies += [(xr(y) + dx, float(y), 0.0, 19, 0) for (y, dx) in ((26, -10.5), (58, 10.5), (86, -7.5), (108, 13.5),
                                                               (138, -10.5), (156, 7.5))]
enemies += [(xr(y), float(y), 2.0, 20, 0) for y in (34, 76, 118, 152)]
enemies += [(xr(y) + dx, float(y), 0.0, 21, 0) for (y, dx) in ((30, 5.0), (52, -5.0), (72, 5.0), (100, -5.0),
                                                               (128, 5.0), (160, -5.0))]
pickups = [
    (1, RAVW[0] + 4.5, RAVW[1] + 4.5, 0.0),             # on the west ravine's pillar
    (1, RAVE[0] - 4.5, RAVE[1] + 4.5, 0.0),             # on the east ravine's pillar
    (1, int(xr(90.5)) + 0.5, 90.5, -12.5),              # on the pillar in the river
    (1, NICHEC[0] - 1.5, NICHEC[1] + 0.5, -5.0),        # in the niche behind vines
    (1, xr(80.8) + 5.0, 80.8, -13.0),                   # under a bridge, on the low ledge
    (1, xr(24) - 13.5, 24.0, -1.5),                     # at the far end of the west high ledge
    (1, xr(160) + 10.5, 160.0, -5.0),                   # the east ledge's far end
    (1, xr(112) - 10.5, 112.0, -5.0),                   # past a broken ledge, west
    (2, SPIRE[0] + 0.5, SPIRE[1] + 10.0, 4.0),          # the relic: on top of the spire
    (3, xr(60) - 7.5, 60.0, -9.0),                      # a totem
    (6, xr(124) - 10.5, 124.0, -5.0),                   # the torch: in a hermit's corner on the west ledge
    (4, xr(46) + 13.5, 46.0, -1.5), (4, xr(130) - 7.5, 130.0, -9.0), (4, xr(100) + 4.8, 100.0, -13.0),
    (0, 70.0, 30.0, 0.0), (0, 30.0, 100.0, 0.0), (0, xr(150) - 10.5, 150.0, -5.0),
]
darts = []
HEAR = []
HEARZ = 2.5
DARTLEN = 2.9

START = (73.5, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(73.5, 18.0, 0.0, 16384), (xr(40) + 7.5, 38.0, -9.0, 16384), (xr(80) - 7.5, 78.0, -9.0, 16384),
         (xr(118) + 7.5, 116.0, -9.0, 16384), (xr(150) - 7.5, 148.0, -9.0, 16384), (XC + 0.5, 167.5, -9.0, 16384)]
