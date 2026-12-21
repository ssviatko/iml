#!/usr/bin/env python3
# caves.py - phase 4 of Vinecrown, the caves (python3 vinegen.py outdir caves.py). Behind the
# gorge's falls, a cave system in the dark: you see only what is near, unless a light is
# carried (the lantern, the torch: LIGHT mode 4, the program's lamp) or something glows (old
# torches, crystals, mushrooms, moths, fireflies). Twisting passages join seven places:
#   A the antechamber, where the way in from the falls (the south) arrives;
#   B the great cavern, a dome over a buried lake (an island in it, blind fish);
#   C the crystal grottoes, east, two of them; a ledge up the second, a passage behind roots;
#   D the chasm hall, west, its floor broken by bottomless pits, slabs that give way;
#   E the long passage north of it, up a slope, where a boulder rolls down at you;
#   F the vents' corridor, north of the crystals, steam blasting from its floor;
#   G the oil grotto, north of the cavern, lit by a pool of burning oil that bars the short
#     way on to the deepest grotto;
#   H the deepest grotto, reached the long way round, past E: the crystal skull;
#   and the shaft, north of F: a slab sunk by eight gemstones, then a long climb to daylight.
# The fireflies gather along the right way out (A, B, C, F). Run inside vinegen.py: its names
# (cells, mover, f_tube, ...) are this file's too.

PHASENUM = 4
DMZ = 14
VW, VH = 100, 100           # the caves themselves (x 14-114, y 14-114); the DMZ is solid rock,
W, H = VW + 2 * DMZ, VH + 2 * DMZ   # the way in and the shaft out cut through it
X0, Y0, X1, Y1 = DMZ, DMZ, DMZ + VW, DMZ + VH

PH_NAME = 'THE CAVES'
PH_DESC = 'DARK PASSAGES, A BURIED LAKE, CRYSTAL GROTTOES'
PH_TNAME = 'GEMSTONES'
PH_TTEX = ('T_GEMS', 0.4, 0.4, 32, 32)
PH_RTEX = ('T_SKULL', 0.5, 0.5, 32, 32)       # the relic: the crystal skull
PH_MSTART = 'FIND 8 GEMSTONES. TO LIGHT A LAMP, PRESS ITS NUMBER'
PH_MFOUND = 'A GEMSTONE!'
PH_MOPEN = 'THE SLAB AT THE FOOT OF THE SHAFT HAS SUNK'
PH_QUOTA = 8
PH_NEXT = 5
PH_TVALUE = 500
PH_RVALUE = 2500
PH_TSOUND = 1

CAVE = dict(f='T_CAVEFLOOR', c='T_CAVEROOF', w='T_CAVEROCK', s=0)
OILF = dict(f='T_OIL', c='T_CAVEROOF', w='T_CAVEROCK', s=0)
SHAFT = dict(f='T_CAVEFLOOR', c=None, w='T_CAVEROCK', s=0)

WATERZ = -0.5
VOIDZ = -20.0
PITZ = -40.0
GRIDZ0 = -7.5               # (the light grid: from the deepest grotto up)
LIGHTOFF, LIGHTMIN = 0, 0   # (no light added to the rocks and creatures: the dark is dark)
WATERLIGHT = 50

# (the layout needs vinegen's names (vnoise, ZTOP, ...): build_level runs it first, and what it
# makes (SPACE, POOL, the things, the hazards, the light) is read after)
_LAYOUT = r'''
_N1 = vnoise(W, H, 8, 4401)     # (the walls' wander)
_N2 = vnoise(W, H, 4, 4402)     # (the floors' roughness)
_N3 = vnoise(W, H, 8, 4403)     # (the roofs')
SPACE = {}                      # (x, y): [floor, roof, kind] (roof None: open to the sky)


def chamber(cx, cy, rx, ry, z, hmin, hmax, rough=0.12, at=CAVE):
    # an open place: an ellipse, its edge wandering, a domed roof (its cells returned)
    out = []
    for x in range(int(cx - rx - 3), int(cx + rx + 4)):
        for y in range(int(cy - ry - 3), int(cy + ry + 4)):
            if (x, y) in SPACE or not (0 <= x < W and 0 <= y < H):
                continue
            d = math.hypot((x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry) * (0.86 + 0.28 * _N1[y, x])
            if d >= 1:
                continue
            f = round(z + rough * 2 * (_N2[y, x] - 0.5), 2)
            c = round(f + hmin + (hmax - hmin) * (1 - d * d) + 0.6 * (_N3[y, x] - 0.5), 2)
            SPACE[(x, y)] = [f, c, at]
            out.append((x, y))
    return out


def passage(pts, w, h=2.3, rough=0.06):
    # a passage along the points (x, y, floor z), w wide, its floor sloping between them (each
    # cell takes the height on the nearest stretch, so the joints don't step)
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    for x in range(int(min(xs) - w - 2), int(max(xs) + w + 3)):
        for y in range(int(min(ys) - w - 2), int(max(ys) + w + 3)):
            if (x, y) in SPACE or not (0 <= x < W and 0 <= y < H):
                continue
            best = None
            for (ax, ay, az), (bx, by, bz) in zip(pts, pts[1:]):
                dx, dy = bx - ax, by - ay
                px, py = x + 0.5 - ax, y + 0.5 - ay
                t = max(0.0, min(1.0, (px * dx + py * dy) / (dx * dx + dy * dy)))
                d = math.hypot(px - t * dx, py - t * dy)
                if best is None or d < best[0]:
                    best = (d, az + (bz - az) * t, az == bz)
            d, f, flat = best
            if d >= w / 2 * (0.85 + 0.3 * _N1[y, x]):
                continue
            if flat:
                f += rough * 2 * (_N2[y, x] - 0.5)
            f = round(f, 2)
            SPACE[(x, y)] = [f, round(f + h + 0.5 * (_N3[y, x] - 0.5), 2), CAVE]


# ---- the layout --------------------------------------------------------------------------------
A = (64, 22)                    # the antechamber
B = (60, 58)                    # the great cavern (its lake: LAKE)
C1, C2 = (92, 42), (98, 65)     # the crystal grottoes
D = (26, 44)                    # the chasm hall
G = (62, 93)                    # the oil grotto
HG = (46, 102)                  # the deepest grotto
HZ = -6.0
LAKE = (60.0, 60.0, 13.0, 8.0)  # (x, y, half widths)
ISLE = (64, 61)
EZ = 2.0                        # the boulder's passage, flat at 2 (E)
SHX = 98                        # the shaft's middle column; its room, the slab, the climb
SHGATE = 95
SHY0 = 101                      # (the climb: a half unit a row from here, open to the sky past
SHSKY = 111                     # SHSKY, to the way out at the top)
SHTOP = 124
SKYY = SHGATE + 3               # (the sky: only seen from the shaft)

# the chambers first (their floors stand), then the passages between them
chamber(A[0], A[1], 6, 5, 0.0, 2.6, 4.2)
chamber(B[0], B[1], 20, 14, 0.0, 4.0, 10.0)
chamber(C1[0], C1[1], 7, 6, 0.0, 3.0, 6.0)
chamber(C2[0], C2[1], 6, 7, 0.0, 3.5, 6.5)
DCELLS = set(chamber(D[0], D[1], 11, 12, 0.0, 3.5, 7.0))
chamber(G[0], G[1], 5, 4, 0.0, 3.0, 4.5)
chamber(HG[0], HG[1], 5, 4, HZ, 3.0, 5.0)
chamber(SHX, 98, 3.2, 3, 0.0, 2.8, 3.6, rough=0.0)
# the way in: from behind the falls (the south DMZ), north to the antechamber
passage([(64, 3.5, 0.0), (64, 18, 0.0)], 3.2, h=2.4, rough=0.0)     # (from row 2: not open to the map's edge)
passage([(64, 26, 0.0), (62, 36, 0.0), (60, 46, 0.0)], 3.0)                 # A to B
passage([(59, 22, 0.0), (48, 26, 0.0), (38, 36, 0.0), (33, 40, 0.0)], 2.8)  # A to D
passage([(48, 27, 0.0), (49, 33, 0.0)], 2.0, h=2.0)                         # (a side passage off it)
chamber(49.5, 34.5, 1.8, 1.6, 0.0, 1.8, 2.4)
passage([(42, 58, 0.0), (35, 50, 0.0)], 3.0)                                # B to D
passage([(78, 56, 0.0), (86, 48, 0.0), (90, 44, 0.0)], 3.0)                 # B to C1
passage([(94, 47, 0.0), (97, 58, 0.0)], 3.0)                                # C1 to C2
passage([(90, 37, 0.0), (90, 31, 0.0)], 2.2, h=2.0, rough=0.0)              # (behind the roots)
chamber(90.5, 30.5, 1.8, 1.5, 0.0, 1.8, 2.4)
passage([(SHX, 71, 0.0), (SHX, 94, 0.0)], 3.2, h=2.6, rough=0.0)            # C2 to the shaft: the vents
chamber(101.5, 82.5, 1.6, 1.6, 0.0, 1.8, 2.2, rough=0.0)                    # (an alcove off it)
passage([(60, 71, 0.0), (61, 89, 0.0)], 3.0)                                # B to G
# D to E: up to the boulder's passage, then flat north to its top
passage([(26.5, 55, 0.0), (26.5, 58, 0.0), (26.5, 64, EZ), (26.5, 87, EZ)], 3.4, h=2.6, rough=0.0)
for (nx_, ny_) in ((24, 66), (24, 67), (28, 74), (28, 75), (24, 80), (24, 81)):    # (its niches)
    SPACE[(nx_, ny_)] = [EZ, EZ + 2.2, CAVE]
chamber(26.5, 89.0, 2.5, 2.2, EZ, 2.2, 3.0, rough=0.0)
# E's top down the long way to the deepest grotto
passage([(26, 90, EZ), (26, 92, EZ), (27, 97, 0.0), (33, 100, -2.6), (38, 101, -4.6), (41.5, 101.5, HZ)], 2.6)
# the oil grotto's short way to the deepest grotto (the burning oil bars it)
passage([(G[0] - 4, 95, 0.0), (56, 96, 0.0), (51, 101, HZ + 0.2), (HG[0] + 2, HG[1], HZ)], 2.6)
for x in range(55, 60):         # (the oil: the passage's mouth, flat)
    for y in range(94, 99):
        if (x, y) in SPACE:
            SPACE[(x, y)][0] = 0.0
            SPACE[(x, y)][2] = OILF
# the shaft: its room, the slab across its foot (SHGATE), and the climb to the sky
for y in range(SHY0, SHTOP + 2):
    for x in range(SHX - 1, SHX + 2):
        f = round(0.5 * (y - SHY0 + 1), 2) if y < SHTOP else round(0.5 * (SHTOP - SHY0), 2)
        SPACE[(x, y)] = [f, None if y >= SHSKY else round(f + 2.4, 2), SHAFT if y >= SHSKY else CAVE]
# the lake: down into a bowl under the cavern, an island in it
for (x, y), v in SPACE.items():
    d = math.hypot((x + 0.5 - LAKE[0]) / LAKE[2], (y + 0.5 - LAKE[1]) / LAKE[3])
    if d < 1:
        v[0] = round(-0.4 - 2.6 * (1 - d * d), 2)
    if math.hypot(x + 0.5 - ISLE[0] - 0.5, y + 0.5 - ISLE[1] - 0.5) < 2.2:
        v[0] = 0.0
POOL = (int(LAKE[0] - LAKE[2]) - 1, int(LAKE[0] + LAKE[2]) + 2, int(LAKE[1] - LAKE[3]) - 1,
        int(LAKE[1] + LAKE[3]) + 2)
for x in range(POOL[0], POOL[1]):           # (nowhere else in the pool's box is under it)
    for y in range(POOL[2], POOL[3]):
        if (x, y) in SPACE:
            assert SPACE[(x, y)][0] > WATERZ or math.hypot((x + 0.5 - LAKE[0]) / LAKE[2],
                                                           (y + 0.5 - LAKE[1]) / LAKE[3]) < 1, (x, y)
SHALLOWS = []
# a climb of rocks up the cavern's north-west side to a ledge at 3
for k, (x, y) in enumerate([(44, 64), (44, 65), (44, 66), (45, 66), (45, 67), (46, 67), (46, 68), (47, 68), (48, 68),
                            (49, 68), (48, 69), (49, 69)]):
    if (x, y) not in SPACE:
        SPACE[(x, y)] = [0.0, 6.0, CAVE]
    SPACE[(x, y)][0] = min(3.0, 0.5 * (k + 1))
    SPACE[(x, y)][1] = max(SPACE[(x, y)][1], SPACE[(x, y)][0] + 2.4)
# the crystal ledge up the east side of the second grotto, at 2.5, by steps
for k, (x, y) in enumerate([(100, 60), (101, 60), (102, 60), (103, 60), (103, 61), (103, 62), (103, 63), (103, 64),
                            (102, 64), (103, 65), (102, 65), (103, 66)]):
    SPACE.setdefault((x, y), [0.0, 5.0, CAVE])
    SPACE[(x, y)][0] = min(2.5, 0.5 * (k + 1))
    SPACE[(x, y)][1] = max(SPACE[(x, y)][1], SPACE[(x, y)][0] + 2.3)
# a ledge by the burning oil, in the oil grotto
for (x, y, z) in ((65, 95, 0.5), (66, 95, 1.0), (66, 96, 1.0)):
    SPACE.setdefault((x, y), [0.0, 4.0, CAVE])
    SPACE[(x, y)][0] = z
    SPACE[(x, y)][1] = max(SPACE[(x, y)][1], z + 2.3)

# the chasm hall's pits: bottomless, the floor between them a winding way; and a row of
# slabs across one to an alcove (they give way)
DPATHS = [[(34, 41), (30, 44), (27, 47), (23, 43), (20, 47), (22, 52), (26.5, 55)], [(35.5, 50.5), (30, 44)],
          [(30, 44), (30.5, 49.5)], [(23, 43), (22, 37), (21.5, 35.5)]]
DDOORS = [(33.5, 40.5), (35.5, 50.5), (26.5, 55.5)]
SLABS = [(x, 35) for x in range(18, 21)]


def _near_dpath(x, y, w):
    for (ax, ay), (bx, by) in [st for pl in DPATHS for st in zip(pl, pl[1:])]:
        dx, dy = bx - ax, by - ay
        L2 = dx * dx + dy * dy
        t = max(0.0, min(1.0, ((x + 0.5 - ax) * dx + (y + 0.5 - ay) * dy) / L2))
        if math.hypot(x + 0.5 - ax - t * dx, y + 0.5 - ay - t * dy) < w:
            return True
    return False


PITS = set()
for (x, y) in DCELLS:
    if _N2[y, x] > 0.56 and not _near_dpath(x, y, 1.9) and all(math.hypot(x + 0.5 - a, y + 0.5 - b) > 3
                                                                   for (a, b) in DDOORS):
        PITS.add((x, y))
# (the alcove past the slabs stands ALCZ up, reached by steps and the slabs alone, the pits
# round it but on its north side, where you drop back to the hall's floor: too high to
# jump up to, and never a trap once the slabs have fallen)
chamber(16.5, 35.5, 1.8, 1.6, 0.0, 2.0, 2.6)
for (x, y) in SLABS + [(21, 35), (22, 35), (22, 36), (22, 37), (15, 37), (16, 37), (17, 37)]:
    SPACE.setdefault((x, y), [0.0, 3.0, CAVE])
for (x, y) in SLABS:
    PITS.add((x, y))
for x in range(13, 22):
    for y in range(32, 37):
        if (x, y) in SPACE and (x, y) not in PITS and math.hypot(x - 16.0, y - 35.0) > 1.6 \
                and (x, y) not in ((21, 35),):
            PITS.add((x, y))
for x in range(15, 18):
    for y in range(37, 39):
        if (x, y) in SPACE:
            PITS.discard((x, y))
            SPACE[(x, y)][0] = 0.0
ALCZ = 1.2
for (x, y), v in SPACE.items():
    if math.hypot(x - 16.0, y - 35.0) <= 1.6 and y <= 36:
        v[0] = ALCZ
for (x, y, z) in ((22, 37, 0.4), (22, 36, 0.8), (22, 35, ALCZ), (21, 35, ALCZ)):
    PITS.discard((x, y))
    SPACE[(x, y)][0] = z
for (x, y), v in SPACE.items():
    if 13 <= x <= 23 and 32 <= y <= 38:
        v[1] = max(v[1], v[0] + 2.3)
# a pit in the passage from the antechamber to the hall, a ledge round its north side
chamber(44.0, 33.5, 2.4, 1.8, 0.0, 2.0, 2.6)
for (x, y) in ((43, 34), (44, 34), (45, 34), (44, 35)):
    if (x, y) in SPACE:
        PITS.add((x, y))
# pits beside the way from the cavern to the crystals
for (x, y) in ((83, 49), (84, 49), (82, 50), (88, 46), (87, 45)):
    if (x, y) in SPACE:
        PITS.add((x, y))
for (x, y) in PITS:
    SPACE[(x, y)][0] = PITZ


def floor_at(x, y):
    v = SPACE.get((int(x), int(y)))
    return None if v is None else v[0]


def roof_at(x, y):
    v = SPACE.get((int(x), int(y)))
    return None if v is None else (ZTOP if v[1] is None else v[1])


# ---- the things -------------------------------------------------------------------------------


def fz(x, y, up=0.0):
    if floor_at(x, y) is None:
        print('not open', x, y)
        return 0.0
    return floor_at(x, y) + up


# the gemstones (12; 8 sink the slab), the crystal skull, a totem, herbs, mushrooms to eat
pickups = [
    (1, ISLE[0] + 0.5, ISLE[1] + 0.5, 0.0),                 # on the island in the lake
    (1, 54.5, 62.5, fz(54.5, 62.5)),                        # under the lake, near its west shore
    (1, 102.5, 65.5, 2.5),                                  # on the crystal ledge
    (1, 90.5, 30.5, fz(90.5, 30.5)),                        # behind the roots
    (1, 16.5, 35.5, ALCZ),                                  # past the slabs that give way
    (1, 20.5, 52.5, fz(20.5, 52.5)),                        # the chasm hall's far corner
    (1, 28.5, 74.5, EZ),                                    # in a niche of the boulder's passage
    (1, 101.5, 82.5, fz(101.5, 82.5)),                      # the vents' alcove
    (1, 66.5, 95.5, 1.0),                                   # on the ledge by the burning oil
    (1, 43.5, 104.0, fz(43.5, 104.0)),                      # in the deepest grotto
    (1, 49.5, 34.5, fz(49.5, 34.5)),                        # the side passage's end
    (1, 48.5, 68.5, 3.0),                                   # the cavern's high ledge
    (2, 48.0, 102.5, fz(48.0, 102.5)),                      # the relic: the crystal skull
    (3, 30.5, 49.5, fz(30.5, 49.5)),                        # a totem (the chasm hall)
    (4, 66.5, 50.5, fz(66.5, 50.5)), (4, 96.5, 68.5, fz(96.5, 68.5)), (4, 27.5, 84.5, EZ),
    (0, 62.5, 24.5, fz(62.5, 24.5)), (0, 92.5, 46.5, fz(92.5, 46.5)), (0, 62.5, 92.5, fz(62.5, 92.5)),
]

# the enemies: x, y, z (its feet), type, flags. 4 bats, 5 cave spiders (hanging from the roof
# till you pass under), 1 creepers; the harmless: 22 glowing moths, 23 blind fish in the
# lake, 12 fireflies along the right way out
enemies = []
for (x, y) in ((52, 52), (66, 54), (57, 66), (70, 62), (92, 41), (98, 66), (98, 86), (24, 48), (46, 101),
               (26, 78)):
    enemies.append((x + 0.5, y + 0.5, min(fz(x, y, 2.0), roof_at(x, y) - 0.6), 4, 0))
for (x, y) in ((63, 34), (41, 33), (85, 50), (60, 80), (26, 66), (89, 44), (98, 78), (36, 100)):
    enemies.append((x + 0.5, y + 0.5, roof_at(x, y) - 0.7, 5, 0))
for (x, y) in ((43, 55), (76, 57), (28, 50), (96, 62), (60, 93), (26, 85), (52, 25)):
    enemies.append((x + 0.5, y + 0.5, fz(x, y), 1, 0))
for (x, y, up) in ((60, 60, 1.6), (67, 64, 1.6), (94, 40, 0.6), (45, 101, 0.6), (22, 43, 0.6)):
    enemies.append((x + 0.5, y + 0.5, max(fz(x, y), WATERZ) + up, 22, 0))
for (x, y) in ((55, 59), (60, 57), (66, 59), (58, 63), (62, 63), (53, 60)):
    enemies.append((x + 0.5, y + 0.5, max(fz(x, y) + 0.3, -1.4), 23, 0))
for (x, y) in ((63, 30), (61, 41), (70, 53), (80, 54), (88, 46), (95, 52), (97, 60), (SHX, 72), (SHX, 90)):
    enemies.append((x + 0.5, y + 0.5, fz(x, y, 0.3), 12, 0))

START = (64.5, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(64.5, 14.5, 0.0, 16384), (64.5, 22.5, 0.0, 16384), (59.5, 46.5, fz(59.5, 46.5), 16384),
         (92.5, 43.5, fz(92.5, 43.5), 16384), (33.5, 41.5, fz(33.5, 41.5), 32768), (26.5, 88.5, EZ, 49152),
         (SHX + 0.5, 97.5, 0.0, 16384)]
ALTAR = (SHX + 0.5, SHTOP - 1.5)
EXIT = (SHX - 1.0, SHX + 2.0, SHTOP - 3.0, SHTOP + 0.0, 0.5 * (SHTOP - 3 - SHY0) - 0.5)
EXITGLOW = (SHX + 0.5, SHTOP - 1.5, 0.5 * (SHTOP - SHY0))

# stalagmites: cells raised (a low block you can't climb), a rock cone drawn over each
STAGS = []
_rs = random.Random(4410)
for (x, y), v in sorted(SPACE.items()):
    if v[0] < -1 or (x, y) in PITS or v[1] is None or v[1] - v[0] < 3.4 or v[2] is not CAVE:
        continue
    if _rs.random() < 0.05 and all((x + dx, y + dy) in SPACE and SPACE[(x + dx, y + dy)][0] > -1
                                   and (x + dx, y + dy) not in PITS for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
        STAGS.append((x, y))
# (kept off the ways: the route, the lake's shore, the climbs)
_keep = [A, B, C1, C2, D, G, HG, ISLE, (SHX, 98), (64, 10), (62, 36), (48, 26), (38, 36), (86, 48), (95, 52),
         (60, 80), (26, 70), (34, 97), (56, 96), (16, 35), (49, 34), (90, 31), (101, 82), (46, 67), (102, 62),
         (66, 95), (40, 56), (36, 51)]
_keep += [(p_[1], p_[2]) for p_ in pickups] + [(s_[0], s_[1]) for s_ in SAVES] + \
         [(e[0], e[1]) for e in enemies if e[3] not in (4, 5, 22)]
STAGS = [(x, y) for (x, y) in STAGS if all(math.hypot(x + 0.5 - a, y + 0.5 - b) > 2.0 for (a, b) in _keep)
         and not _near_dpath(x, y, 2.2)]

darts = []
HEAR = []
HEARZ = 2.5
DARTLEN = 2.9

# the light: no sun but down the shaft, a little light everywhere (the dark), old torches
# left on the walls, and what glows: the crystals, the mushrooms (GLOWS: baked as the torches
# are, with no flame)
SUN = np.array((0.15, -0.25, 0.96))
SUN /= np.linalg.norm(SUN)
AMB = 0.07
FOG = (0x000, 6.0, 4)           # (black, far: the dark is the light's lack, not the fog)
torches = [(59.4, 22.5, 1.2), (35.2, 43.5, 1.2), (24.6, 89.0, EZ + 1.2), (SHX - 1.4, 97.0, 1.2),
           (64.0 - 1.2, 12.5, 1.2)]
CRYSTALS = [(C1[0] + 3, C1[1] + 2), (C1[0] - 4, C1[1] - 1), (C1[0] + 1, C1[1] - 4), (C2[0] + 2, C2[1] - 3),
            (C2[0] - 3, C2[1] + 3), (103, 66), (HG[0] - 2, HG[1] + 2), (HG[0] + 3, HG[1] - 1), (91, 31),
            (C2[0] + 1, C2[1] + 5)]
MUSHROOMS = [(47, 54), (72, 66), (55, 70), (66, 49), (20, 40), (31, 52), (SHX + 1, 80), (SHX - 1, 87), (25, 64),
             (27, 76), (36, 100), (59, 85), (68, 23)]
GLOWS = [(x + 0.5, y + 0.5, fz(x, y, 0.5)) for (x, y) in CRYSTALS] + \
        [(x + 0.5, y + 0.5, fz(x, y, 0.3)) for (x, y) in MUSHROOMS]
FALLS = []

# hazards: the burning oil (it never goes out), the vents, sounds
hazards = [dict(kind='fire', x=57.5, y=96.5, z=0.0, r=2.1, h=1.6, dmg=25, embers=20)]
for k, y in enumerate((76, 80, 84, 88)):
    for x in ((SHX - 0.5, SHX + 1.5) if k % 2 else (SHX + 0.5,)):
        hazards.append(dict(kind='vent', x=x, y=y + 0.5, z=0.0, r=0.5, ry=2.4, period=150, blast=50,
                            start=(k * 37) % 150, lift=5.5, dmg=8))
hazards.append(dict(kind='vent', x=C2[0] - 2.5, y=C2[1] + 0.5, z=0.0, r=0.5, ry=3.0, period=200, blast=60,
                    start=30, lift=6.0, dmg=8))
# the lake is icy: in it, hurt every second
hazards.append(dict(kind='cold', x=LAKE[0], y=LAKE[1], z=WATERZ, rx=LAKE[2] + 1, ry=LAKE[3] + 1, period=1.0, dmg=3))
# the sounds: water dripping here and there, the draught down the shaft, the lake lapping
for k, (x, y) in enumerate(((64, 20), (61, 36), (52, 52), (70, 66), (91, 44), (98, 67), (26, 46), (26, 72),
                            (46, 102), (62, 93), (SHX, 82), (44, 28))):
    hazards.append(dict(kind='sound', x=x + 0.5, y=y + 0.5, z=fz(x, y, 1.5), near='drip', range=9.0,
                        period=2.1 + 0.37 * (k % 5)))
hazards.append(dict(kind='sound', x=SHX + 0.5, y=SHSKY - 2.0, z=5.0, near='cavewind', range=16.0, period=2.2))
for k, (x, y) in enumerate(((47, 60), (73, 60), (60, 51), (60, 69))):
    hazards.append(dict(kind='sound', x=x + 0.5, y=y + 0.5, z=0.0, near='lap', range=9.0, period=1.5 + 0.3 * k))
plates = []

trees, palms = [], []


def ferns_list():
    return []


def static_extra():
    return []


# falling stalactites (set off as you pass), over the passages
DROPS = [(60.5, 78.5, 10), (60.5, 84.5, 14), (61.5, 38.5, 10), (55.5, 50.5, 12), (66.5, 70.5, 12), (95.5, 44.5, 10),
         (SHX + 0.5, 74.5, 14), (30.5, 46.5, 12), (26.5, 72.5, 10), (36.5, 100.5, 12)]
'''


def stalactite_quads(r, h, tex='T_CAVEROCK', n=6):
    # a stalactite: a rock cone, its tip at (0, 0, 0), its base h up
    def f():
        ring = [np.array((r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n), h)) for k in range(n)]
        tip = np.zeros(3)
        top = np.array((0, 0, h))
        kw = dict(kind='mover', lm=False, light=255, uvmode='local', tri=True)
        for k in range(n):
            a, b = ring[k], ring[(k + 1) % n]
            quad(tip, b - tip, a - tip, tex, **kw)
            quad(top, a - top, b - top, tex, **kw)
    return f


def build_level():
    exec(_LAYOUT, globals())
    for x in range(W):
        for y in range(H):
            cells[x][y] = []
    set_material(0, W, 0, H, 'T_CAVEROCK')
    for (x, y), (f, c, at) in SPACE.items():
        if (x, y) in STAGS:
            f = round(f + 1.2, 2)
        cells[x][y] = [(f, ZTOP if c is None else c, at)]


def build_props():
    pass


def build_movers():
    # the slab across the shaft's foot: it sinks once eight gemstones are found
    mover(0, gate_quads(SHX - 1, SHX + 2, SHGATE + 0.1, SHGATE + 0.4, 2.6), SHX + 0.5, SHGATE + 0.25, -2.6, 0.0,
          0.0, need=PH_QUOTA)
    # the roots over the passage to the hidden alcove (cut them)
    mover(3, vine_quads(89, 92, 37.0, 0.0, 2.0), 90.5, 37.0, -100, 0, 0)
    # the slabs over the pit: they give way a moment after you step on them
    for (x, y) in SLABS:
        mover(7, block_quads(x, x + 1, y, y + 1, 0.25, 'T_CAVEFLOOR'), x + 0.5, y + 0.5, PITZ - 0.25, ALCZ,
              ALCZ - 0.25, size=0.5, delay=22)
    # falling stalactites
    for (x, y, d) in DROPS:
        z0, z1 = floor_at(x, y), roof_at(x, y)
        mover(4, stalactite_quads(0.28, 0.9), x, y, z0, z1 - 0.9, z1 - 0.9, trig=(x, y, 1.1), size=0.3, dmg=14,
              delay=d)
    # the boulder: rolls south down the long passage when you are well into it
    mover(5, lambda: ball(0.75, 'T_CAVEROCK', kind='mover', lm=False, light=255, uvmode='local'),
          26.5, 86.0, 0, 0, EZ + 0.75, trig=(26.5, 74.0, 1.6), size=0.75, length=23.0, speed=4.5, dirn=3, dmg=25,
          delay=20)


# ---- the rock, the crystals, the mushrooms: drawn with the foliage --------------------------------


def build_foliage():
    r = random.Random(4420)
    # the stalagmites, over their blocks
    for (x, y) in STAGS:
        z = SPACE[(x, y)][0]
        top = z + 1.2 + r.uniform(0.8, 2.0)
        cx, cy = x + 0.5 + r.uniform(-0.05, 0.05), y + 0.5 + r.uniform(-0.05, 0.05)
        f_tube([np.array((cx, cy, z - 0.05)), np.array((cx, cy, z + 1.25)), np.array((cx, cy, (z + 1.25 + top) / 2)),
                np.array((cx + r.uniform(-0.1, 0.1), cy + r.uniform(-0.1, 0.1), top))],
               [0.78, 0.73, 0.4, 0.03], 7, 'T_CAVEROCK', r, rough=0.1)
    # stalactites from the high roofs (out of reach)
    for (x, y), v in sorted(SPACE.items()):
        if v[1] is None or v[1] - max(v[0], 0) < 3.4 or (x, y) in STAGS or r.random() > 0.12:
            continue
        cx, cy, zt = x + r.uniform(0.2, 0.8), y + r.uniform(0.2, 0.8), v[1] + 0.05
        ln = r.uniform(0.6, min(1.8, v[1] - max(v[0], 0) - 2.2))
        f_tube([np.array((cx, cy, zt)), np.array((cx, cy, zt - ln * 0.5)), np.array((cx, cy, zt - ln))],
               [0.3, 0.16, 0.02], 6, 'T_CAVEROCK', r, rough=0.1)
    # lumps of rock along the walls (softening the cells' edges), half sunk in them
    for (x, y), v in sorted(SPACE.items()):
        if v[0] < -1 or r.random() > 0.3:
            continue
        for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (x + dx, y + dy) in SPACE:
                continue
            s = r.uniform(0.45, 0.85)
            cx = x + 0.5 + dx * (0.55 + 0.25 * s) + (r.uniform(-0.4, 0.4) if dx == 0 else 0)
            cy = y + 0.5 + dy * (0.55 + 0.25 * s) + (r.uniform(-0.4, 0.4) if dy == 0 else 0)
            f_blob((cx, cy, v[0] + 0.2 * s), (s, s, s * 0.8), 'T_CAVEROCK', r, lat=3, lon=6, rough=0.18, add=0.0)
            break
    # lumps of rock hanging from the roofs: where a roof meets a wall, and at the steps between
    # roofs (the cells' edges overhead)
    def _roof(x, y):
        v = SPACE.get((x, y))
        return None if v is None or v[1] is None else v[1]
    for (x, y), v in sorted(SPACE.items()):
        c = _roof(x, y)
        if c is None:
            continue
        for (dx, dy) in ((1, 0), (0, 1), (-1, 0), (0, -1)):
            n = (x + dx, y + dy)
            cn = _roof(*n) if n in SPACE else None
            if n not in SPACE:
                if r.random() > 0.12:
                    continue
                s = r.uniform(0.4, 0.75)
                off = 0.5 + 0.2 * s
                zc = c - 0.1 * s
            elif cn is not None and cn - c > 0.3 and r.random() < 0.3:
                s = min(0.7, 0.3 + 0.6 * (cn - c))
                off = 0.5
                zc = c
            else:
                continue
            cx = x + 0.5 + dx * off + (r.uniform(-0.35, 0.35) if dx == 0 else 0)
            cy = y + 0.5 + dy * off + (r.uniform(-0.35, 0.35) if dy == 0 else 0)
            f_blob((cx, cy, zc), (s, s, s * 0.7), 'T_CAVEROOF', r, lat=3, lon=5, rough=0.2, add=0.0)
    # the crystals: clusters of glowing prisms
    for (x, y) in CRYSTALS:
        z = SPACE[(x, y)][0]
        for k in range(r.randint(4, 7)):
            b = np.array((x + 0.5 + r.uniform(-0.35, 0.35), y + 0.5 + r.uniform(-0.35, 0.35), z - 0.05))
            d = np.array((r.uniform(-0.45, 0.45), r.uniform(-0.45, 0.45), 1.0))
            d /= np.linalg.norm(d)
            ln, rad = r.uniform(0.4, 1.1), r.uniform(0.06, 0.13)
            f_tube([b, b + d * ln * 0.8, b + d * ln], [rad, rad, 0.01], 6, 'T_CRYSTAL', r, rough=0.0, add=1.6)
    # the glowing mushrooms: a few in each patch
    for (x, y) in MUSHROOMS:
        z = SPACE[(x, y)][0]
        for k in range(r.randint(3, 6)):
            p = np.array((x + 0.5 + r.uniform(-0.4, 0.4), y + 0.5 + r.uniform(-0.4, 0.4), z))
            hh, cr = r.uniform(0.1, 0.25), r.uniform(0.07, 0.15)
            f_tube([p, p + (0, 0, hh)], [0.025, 0.02], 5, 'T_MUSHCAP', r, rough=0.0, add=0.5)
            f_tube([p + (0, 0, hh - 0.03), p + (0, 0, hh + 0.03), p + (0, 0, hh + 0.08)], [cr, cr * 0.85, 0.01], 7,
                   'T_MUSHCAP', r, rough=0.05, add=1.3, caps='T_MUSHCAP')
