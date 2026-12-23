#!/usr/bin/env python3
# city.py - phase 6 of Vinecrown, the lost city (python3 vinegen.py outdir city.py). Out of
# the swamp's causeway, a fallen city of kings at dusk, under an orange haze, the ziggurat on
# the horizon to the north: roofless houses in blocks along broken streets, a market plaza
# (its stalls, a dry fountain, a colonnade whose ceiling is falling, a heap of rubble), the
# processional way lined with statues (most toppled), an aqueduct along the east side on its
# arches, a tower beside it, a dart alley, the palace on its island in a moat (a corridor of
# swinging blades, the flame hall, the throne room), a chasm cutting off the north-west
# corner (a sealed tomb there, the queen's jade necklace inside, roots across its door), and
# the forecourt with the great gate north, opened by seven of the nine kings' masks. All
# choked with trees and vines. You start at the city's south breach.
# Run inside vinegen.py: its names (cells, mover, f_tube, ...) are this file's too.

PHASENUM = 6
DMZ = 14
VW, VH = 100, 100           # the city itself (x 14-114, y 14-114)
W, H = VW + 2 * DMZ, VH + 2 * DMZ
X0, Y0, X1, Y1 = DMZ, DMZ, DMZ + VW, DMZ + VH

PH_NAME = 'THE LOST CITY'
PH_DESC = 'A FALLEN CITY OF KINGS, LOST TO THE JUNGLE'
PH_TNAME = 'KINGS MASKS'
PH_TTEX = ('T_KMASK', 0.4, 0.4, 32, 32)
PH_RTEX = ('T_NECKLACE', 0.5, 0.5, 32, 32)      # the relic: the queen's jade necklace
PH_MSTART = 'FIND 7 KINGS MASKS. THE GREAT GATE IS TO THE NORTH'
PH_MFOUND = 'A KINGS MASK!'
PH_MOPEN = 'THE GREAT GATE HAS OPENED'
PH_QUOTA = 7
PH_NEXT = 7
PH_TVALUE = 700
PH_RVALUE = 3500
PH_TSOUND = 1

WATERZ = -0.4               # the moat's water
ZMOAT = -2.0                # its floor
VOIDZ = -6.0                # (the chasm: fall below this and you are lost)
ZCHASM = -30.0
ZPAL = 0.5                  # the palace's floors
ZWALL = 3.6                 # the city wall's top
SKYTEX = 'T_SKYDUSK'
SKYZIG = (90.0, 15.0, 5.0)  # the ziggurat on the horizon, north

COBBLE = dict(f='T_COBBLE', c=None, w=None, s=0)
GRASSF = dict(f='T_GRASS', c=None, w=None, s=0)
TILE = dict(f='T_TILEFLOOR', c=None, w=None, s=0)
ROOM = dict(f='T_TILEFLOOR', c='T_CEIL', w=None, s=0)
ROOFT = dict(f='T_STONEFLOOR', c=None, w=None, s=0)
WTOP = dict(f='T_RUIN', c=None, w=None, s=0)
PAVE = dict(f='T_STONEFLOOR', c=None, w=None, s=0)
PALF = dict(f='T_STONEFLOOR', c=None, w=None, s=0)
PALIN = dict(f='T_STONEFLOOR', c='T_CEIL', w=None, s=0)
SPIKE = dict(f='T_SPIKEFLOOR', c=None, w=None, s=2)
CHASM = dict(f='T_CLIFF', c=None, w=None, s=0)
MOATF = dict(f='T_STONEDARK', c=None, w=None, s=0)
ARCH = dict(f='T_COBBLE', c='T_RUIN', w=None, s=0)
CARV = dict(f='T_CARVED', c=None, w=None, s=0)
DMZF = dict(f='T_FOREST', c=None, w=None, s=0)

# the places
STX0, STX1 = 58, 66         # the processional way, x (south breach to the forecourt)
FORE = (42, 66, 85, 112)    # the forecourt
GATEX0, GATEX1 = 52, 56     # the great gate, in the north wall (y 112-113)
GATEY = 112
POOL = (66, 100, 86, 112)   # the moat (round the palace)
PAL = (70, 96, 90, 110)     # the palace's island
AQX0, AQX1 = 104, 106       # the aqueduct's walk, x; y 22-81, its top at AQZ
AQY0, AQY1, AQZ = 22, 82, 3.2
AQGAP = 60                  # (its broken span)
TOWER = (97, 103, 50, 56)   # the tower beside it, its top at 3.0
TOWZ = 3.0
ALLEY = (76, 78, 30, 48)    # the dart alley
MARKET = (16, 57, 56, 80)
HEAP = (36, 66)             # the rubble heap in the market (its top: a mask)
FOUNT = (26, 70)
TOMB = (20, 29, 100, 109)   # the sealed tomb (beyond the chasm)
STATUEM = (64, 58)          # the statue holding a mask: its plinth's corner (2 x 2)
EXIT = (GATEX0, GATEX1, Y1 + 7.0, Y1 + 10.0, -0.5)
EXITGLOW = ((GATEX0 + GATEX1) / 2, Y1 + 8.5, 0.0)
ALTAR = EXITGLOW[:2]
DMZPATHS = [(STX0, STX1, 2, Y0 + 1), (GATEX0, GATEX1, Y1 - 1, H - 2)]
SOCKETS = [(GATEX0 + 0.3 + 0.567 * i, GATEY - 0.06, 3.3) for i in range(7)]
SHALLOWS = []
FALLS = []

KIND = {}                   # (x, y): street, room, roof, wall, pave, grass, moat, chasm, palace, ...
ROOFED = []                 # the houses with their roofs on (x0, x1, y0, y1)
HOUSES = []
WALLCELLS = []              # (x, y, top)


def _ground(x, y, z=0.0, at=COBBLE, k='street'):
    cells[x][y] = [(z, ZTOP, at)]
    KIND[(x, y)] = k


def _wall(x, y, h, t='T_RUIN', k='wall'):
    cells[x][y] = [(h, ZTOP, WTOP)]
    material[x][y] = TX[t]
    KIND[(x, y)] = k
    WALLCELLS.append((x, y, h))


def _overlap(a, b, m=0):
    return a[0] - m < b[1] and b[0] - m < a[1] and a[2] - m < b[3] and b[2] - m < a[3]


def _house(x0, x1, y0, y1, r, roofed):
    hmax = 2.6 if roofed else r.uniform(1.8, 2.9)
    side = r.choice('nsew')
    if side in 'ns':
        dm = r.randint(x0 + 2, x1 - 3)
        door = [(dm, y0 if side == 's' else y1 - 1), (dm + 1, y0 if side == 's' else y1 - 1)]
    else:
        dm = r.randint(y0 + 2, y1 - 3)
        door = [(x0 if side == 'w' else x1 - 1, dm), (x0 if side == 'w' else x1 - 1, dm + 1)]
    for x in range(x0, x1):
        for y in range(y0, y1):
            per = x in (x0, x1 - 1) or y in (y0, y1 - 1)
            corner = x in (x0, x1 - 1) and y in (y0, y1 - 1)
            if per and (x, y) in door:
                _ground(x, y, 0.0, TILE, 'room')
            elif per:
                if roofed:
                    h = 2.6
                else:
                    h = round(hmax - r.choice((0, 0, 0, 0, 0.3, 0.6, 1.0)), 2)
                    if not corner and r.random() < 0.06:
                        h = 0.35                    # (a breach: the wall down to rubble)
                _wall(x, y, h)
            elif roofed:
                cells[x][y] = [(0.0, 2.4, ROOM), (2.6, ZTOP, ROOFT)]
                KIND[(x, y)] = 'room'
            else:
                _ground(x, y, 0.0, TILE, 'room')
    HOUSES.append((x0, x1, y0, y1))
    if roofed:
        ROOFED.append((x0, x1, y0, y1))


def _lots(bx0, bx1, by0, by1, r, avoid):
    y = by0
    while y < by1:
        h = r.randint(5, 8)
        if y + h > by1:
            h = by1 - y
        if h < 5:
            break
        x = bx0
        while x < bx1:
            w = r.randint(5, 8)
            if x + w > bx1:
                w = bx1 - x
            if w >= 5 and not any(_overlap((x, x + w, y, y + h), a, 1) for a in avoid):
                if r.random() < 0.88:
                    _house(x, x + w, y, y + h, r, r.random() < 0.16)
            x += w + 2
        y += h + 2


def build_level():
    r = random.Random(6101)
    set_material(0, W, 0, H, 'T_RUIN')
    # everything open first: the streets (cobbles), the approach outside the south wall (grass)
    for x in range(X0, X1):
        for y in range(Y0, Y1):
            if y < 20:
                _ground(x, y, 0.0, GRASSF, 'grass')
            else:
                _ground(x, y, 0.0, COBBLE, 'street')
    # the city wall: south (a breach where the processional way comes in), north (the great
    # gate in it)
    for x in range(X0, X1):
        for y in (20, 21):
            if not STX0 <= x < STX1:
                _wall(x, y, ZWALL if r.random() < 0.85 else ZWALL - 0.8, 'T_STONEDARK', 'citywall')
        for y in (112, 113):
            if GATEX0 <= x < GATEX1:
                cells[x][y] = [(0.0, 3.0, dict(PAVE, c='T_STONEDARK'))]
                material[x][y] = TX['T_STONEDARK']
                KIND[(x, y)] = 'gate'
            else:
                _wall(x, y, ZWALL + 0.6, 'T_STONEDARK', 'citywall')
    # the blocks of houses: west of the way (y 31-50), the east quarter (y 31-81)
    avoid = [(ALLEY[0] - 2, ALLEY[1] + 2, ALLEY[2] - 1, ALLEY[3] + 1), (TOWER[0] - 1, TOWER[1], TOWER[2] - 1, TOWER[3] + 1)]
    _lots(16, 56, 31, 50, r, avoid)
    _lots(68, 102, 31, 82, r, avoid)
    # the dart alley: two cells wide between high walls, closed at its north end
    for y in range(ALLEY[2], ALLEY[3] + 1):
        for x in (ALLEY[0] - 1, ALLEY[1]):
            _wall(x, y, 2.8)
        for x in range(ALLEY[0], ALLEY[1]):
            if y == ALLEY[3]:
                _wall(x, y, 2.8)
            else:
                _ground(x, y, 0.0, PAVE, 'alley')
    # the tower: solid, its top at 3.0 (reached from the aqueduct, across a gap)
    for x in range(TOWER[0], TOWER[1]):
        for y in range(TOWER[2], TOWER[3]):
            cells[x][y] = [(TOWZ, ZTOP, ROOFT)]
            material[x][y] = TX['T_RUIN']
            KIND[(x, y)] = 'tower'
    # the aqueduct: its walk on arches (a pier every 6 cells), a span fallen; the stair up to it
    # on its east side
    for y in range(AQY0, AQY1):
        for x in range(AQX0, AQX1):
            if y == AQGAP:
                _ground(x, y, 0.0, COBBLE, 'street')
            elif y % 6 == 0:
                cells[x][y] = [(AQZ, ZTOP, ROOFT)]
                KIND[(x, y)] = 'aqueduct'
            else:
                cells[x][y] = [(0.0, 2.4, ARCH), (AQZ, ZTOP, ROOFT)]
                KIND[(x, y)] = 'aqueduct'
    for k in range(8):
        for x in (AQX1, AQX1 + 1):
            y = 30 + k
            cells[x][y] = [(round(0.4 * (k + 1), 2), ZTOP, PAVE)]
            material[x][y] = TX['T_STONEDARK']
            KIND[(x, y)] = 'stair'
    # the market: paved, its stalls (props), the fountain, the rubble heap, the colonnade along
    # its north side (roofed: its ceiling is falling)
    for x in range(MARKET[0], MARKET[1]):
        for y in range(MARKET[2], MARKET[3]):
            _ground(x, y, 0.0, PAVE, 'market')
    hx, hy = HEAP
    for x in range(hx - 2, hx + 3):
        for y in range(hy - 2, hy + 3):
            d = max(abs(x - hx), abs(y - hy))
            cells[x][y] = [((1.2, 0.8, 0.4)[d], ZTOP, WTOP)]
            KIND[(x, y)] = 'heap'
    fx_, fy_ = FOUNT
    for x in range(fx_ - 2, fx_ + 3):
        for y in range(fy_ - 2, fy_ + 3):
            d = max(abs(x - fx_), abs(y - fy_))
            if d == 2:
                _wall(x, y, 0.45, 'T_CARVED', 'fountain')
            elif d == 1:
                _ground(x, y, -0.15, PAVE, 'fountain')
            else:
                _wall(x, y, 1.4, 'T_CARVED', 'fountain')
    for x in range(MARKET[0], MARKET[1]):
        for y in (MARKET[3] - 2, MARKET[3] - 1):
            if y == MARKET[3] - 2 and x % 3 == 0:
                cells[x][y] = [(3.2, ZTOP, ROOFT)]               # (a column)
                material[x][y] = TX['T_CARVED']
                KIND[(x, y)] = 'column'
            else:
                cells[x][y] = [(0.0, 2.8, dict(PAVE, c='T_CEIL')), (3.2, ZTOP, ROOFT)]
                KIND[(x, y)] = 'colonnade'
    # the hidden pit in the market: spikes under a mat of rotten leaves
    for x in range(44, 46):
        for y in range(60, 63):
            _ground(x, y, -0.8, SPIKE, 'pit')
    # spike pits, open, in the streets
    for (px_, py_) in ((82, 24), (30, 82), (60, 72)):
        for x in range(px_, px_ + 2):
            for y in range(py_, py_ + 2):
                _ground(x, y, -0.8, SPIKE, 'pit')
    # the processional way: paved, statues on plinths along both sides (most toppled: their
    # stumps); the one still holding a mask
    for x in range(STX0, STX1):
        for y in range(20, FORE[2]):
            if KIND.get((x, y)) == 'street':
                _ground(x, y, 0.0, PAVE, 'way')
    for y in range(32, 82, 8):
        for x in (STX0, STX1 - 1):
            if (x, y) in ((STATUEM[0] + 1, STATUEM[1]),) or KIND.get((x, y)) == 'pit':
                continue
            _wall(x, y, 0.8, 'T_CARVED', 'plinth')
    sx, sy = STATUEM
    for x in (sx, sx + 1):
        for y in (sy, sy + 1):
            _wall(x, y, 0.8, 'T_CARVED', 'plinth')
    for y in (sy, sy + 1):
        _wall(sx - 1, y, 0.4, 'T_CARVED', 'plinth')
    # the chasm: west to east south of the north-west corner, then north along its east side
    for x in range(X0, 40):
        for y in range(87, 90):
            _ground(x, y, ZCHASM, CHASM, 'chasm')
            material[x][y] = TX['T_CLIFF']
    for x in range(37, 40):
        for y in range(87, 112):
            if y == 104:
                _ground(x, y, 0.0, dict(PAVE, f='T_STONEDARK'), 'beam')  # (a fallen wall across it)
                material[x][y] = TX['T_STONEDARK']
            else:
                _ground(x, y, ZCHASM, CHASM, 'chasm')
                material[x][y] = TX['T_CLIFF']
    for y in range(85, 112):                            # (the forecourt's west wall, a gap at the beam)
        for x in (40, 41):
            if not 103 <= y <= 105:
                _wall(x, y, 2.6, 'T_RUIN', 'wall')
    # the north-west corner: grass, the tomb (its door south, roots across it)
    for x in range(X0, 37):
        for y in range(90, 112):
            _ground(x, y, 0.0, GRASSF, 'grass')
    tx0, tx1, ty0, ty1 = TOMB
    for x in range(tx0, tx1):
        for y in range(ty0, ty1):
            per = x in (tx0, tx1 - 1) or y in (ty0, ty1 - 1)
            if per and y == ty0 and 23 <= x < 26:
                cells[x][y] = [(0.0, 2.0, dict(PAVE, c='T_STONEDARK')), (3.0, ZTOP, ROOFT)]
                KIND[(x, y)] = 'tomb'
            elif per:
                _wall(x, y, 3.0, 'T_CARVED', 'tombwall')
            else:
                cells[x][y] = [(0.0, 2.4, dict(PAVE, c='T_STONEDARK')), (3.0, ZTOP, ROOFT)]
                material[x][y] = TX['T_STONEDARK']
                KIND[(x, y)] = 'tomb'
    for x in (23, 24):
        for y in (104, 105):
            cells[x][y] = [(0.6, 2.4, dict(PAVE, f='T_CARVED', c='T_STONEDARK')), (3.0, ZTOP, ROOFT)]
            KIND[(x, y)] = 'sarcophagus'
    _wall(28, 95, 0.4, 'T_CARVED', 'altar')
    # the forecourt: paved; the palace's island in the moat
    for x in range(FORE[0], FORE[1]):
        for y in range(FORE[2], FORE[3]):
            if KIND.get((x, y)) in ('street', 'grass'):
                _ground(x, y, 0.0, PAVE, 'fore')
    for x in range(POOL[0], POOL[1]):
        for y in range(POOL[2], POOL[3]):
            _ground(x, y, ZMOAT, MOATF, 'moat')
            material[x][y] = TX['T_STONEDARK']
    # the moat's steps: out of it to the forecourt, to the street south of it, up to the palace
    for y in (92, 93, 94):
        _ground(66, y, -0.3, MOATF, 'moatstep')
        _ground(67, y, -0.7, MOATF, 'moatstep')
    for x in (84, 85, 86):
        _ground(x, 86, -0.3, MOATF, 'moatstep')
        _ground(x, 87, -0.7, MOATF, 'moatstep')
    for y in (98, 99, 100):
        _ground(67, y, -0.7, MOATF, 'moatstep')
        _ground(68, y, -0.3, MOATF, 'moatstep')
        _ground(69, y, 0.1, PALF, 'moatstep')
    _build_palace()
    # the jungle round it (the DMZ), the paths in and out
    dmz_build(floor=DMZF)
    place_things()


def _build_palace():
    px0, px1, py0, py1 = PAL
    for x in range(px0, px1):
        for y in range(py0, py1):
            _wall(x, y, 4.2, 'T_ZIGWALL', 'palwall')
    for x in (70, 71):                                  # the terrace along its west face
        for y in range(py0 + 1, py1 - 1):
            _ground(x, y, ZPAL, PALF, 'terrace')
    def room(x0, x1, y0, y1, ceil, k):
        for x in range(x0, x1):
            for y in range(y0, y1):
                if ceil:
                    cells[x][y] = [(ZPAL, ceil, PALIN), (4.2, ZTOP, WTOP)]
                    KIND[(x, y)] = k
                else:
                    _ground(x, y, ZPAL, PALF, k)
    room(72, 81, 98, 101, 3.0, 'corridor')              # (the blades swing across it)
    room(73, 79, 92, 97, 3.0, 'guard')
    room(73, 75, 97, 98, 3.0, 'guard')                  # (its door)
    room(81, 94, 93, 101, None, 'flamehall')            # (open to the sky)
    room(73, 94, 103, 109, 3.6, 'throne')
    room(78, 80, 101, 103, 3.0, 'throne')               # (its door)
    for x in (91, 92):                                  # the throne's dais
        for y in range(104, 108):
            cells[x][y] = [(0.9, 3.6, PALIN), (4.2, ZTOP, WTOP)]
            KIND[(x, y)] = 'dais'


def build_props():
    # the great gate's posts, the gate's lintel stone, braziers either side of it
    for x0 in (GATEX0 - 0.7, GATEX1 - 0.1):
        box(x0, x0 + 0.8, GATEY - 0.5, GATEY, 0, 4.8, 'T_CARVED', lm=False, light=190)
    box(GATEX0 - 0.7, GATEX1 + 0.7, GATEY - 0.5, GATEY, 4.2, 4.8, 'T_CARVED', lm=False, light=190)
    for bx in (GATEX0 - 2.0, GATEX1 + 1.2):
        box(bx, bx + 0.8, GATEY - 2.4, GATEY - 1.6, 0, 0.7, 'T_STONEDARK', faces='+x -x +y -y +z', light=170)
    # the south breach's broken gate posts
    for x0 in (STX0 - 0.9, STX1 + 0.1):
        box(x0, x0 + 0.8, 20.0, 22.0, 0, 4.6, 'T_STONEDARK', lm=False, light=170)
    # the market's stalls: posts and a slab across them
    rs = random.Random(6150)
    for (x, y) in ((20, 59), (24, 59), (30, 61), (44, 70), (48, 66), (50, 59), (20, 74), (42, 75), (32, 74),
                   (52, 72)):
        if KIND.get((x, y)) != 'market' or KIND.get((x + 1, y + 1)) != 'market':
            continue
        for (dx, dy) in ((0.1, 0.1), (1.8, 0.1), (0.1, 1.3), (1.8, 1.3)):
            box(x + dx, x + dx + 0.1, y + dy, y + dy + 0.1, 0, 1.75, 'T_PLANK', light=180)
        box(x - 0.1, x + 2.1, y - 0.1, y + 1.6, 1.75, 1.85, 'T_CLOTH' if rs.random() < 0.6 else 'T_PLANK', light=200)
        box(x + 0.2, x + 1.8, y + 0.2, y + 1.2, 0.7, 0.8, 'T_PLANK', light=180)
    # the fountain's figure, on its middle
    box(FOUNT[0] + 0.3, FOUNT[0] + 0.7, FOUNT[1] + 0.3, FOUNT[1] + 0.7, 1.4, 2.6, 'T_STONEBODY', lm=False, light=180)
    # the statue holding a mask: seated on its plinth facing west, its hands out over the
    # plinth's front
    sx, sy = STATUEM[0] + 1, STATUEM[1]
    box(sx + 0.3, sx + 0.95, sy + 0.55, sy + 1.45, 0.8, 1.35, 'T_STONEBODY', light=200)     # (its lap)
    box(sx + 0.55, sx + 0.95, sy + 0.6, sy + 1.4, 1.35, 2.4, 'T_STONEBODY', light=200)      # (its body)
    box(sx + 0.55, sx + 0.95, sy + 0.75, sy + 1.25, 2.4, 2.9, 'T_STONEBODY', light=210)     # (its head)
    box(sx + 0.5, sx + 1.0, sy + 0.7, sy + 1.3, 2.9, 3.05, 'T_CARVED', light=210)          # (its crown)
    for dy in (0.55, 1.3):
        box(sx - 0.35, sx + 0.55, sy + dy, sy + dy + 0.15, 1.25, 1.4, 'T_STONEBODY', light=200)   # (its arms)
    box(sx - 0.45, sx - 0.25, sy + 0.55, sy + 1.45, 0.8, 1.3, 'T_STONEBODY', light=200)     # (its hands)
    # the tomb's sarcophagus lid, the altar in the corner's courtyard
    box(23.05, 24.95, 104.05, 105.95, 0.6, 0.75, 'T_CARVED', faces='+x -x +y -y +z', light=200)
    # the palace front: columns along its terrace
    for y in range(PAL[2] + 2, PAL[3] - 1, 3):
        box(70.15, 70.55, y + 0.3, y + 0.7, ZPAL, 4.2, 'T_CARVED', lm=False, light=190)
    # the throne
    box(92.2, 92.9, 105.0, 106.0, 0.9, 2.3, 'T_CARVED', lm=False, light=220)
    box(91.6, 92.2, 105.0, 105.1, 0.9, 1.5, 'T_CARVED', lm=False, light=220)
    box(91.6, 92.2, 105.9, 106.0, 0.9, 1.5, 'T_CARVED', lm=False, light=220)


def build_movers():
    # the great gate: it sinks once seven masks are found
    mover(0, gate_quads(GATEX0, GATEX1, GATEY + 0.1, GATEY + 0.4, 3.0), (GATEX0 + GATEX1) / 2, GATEY + 0.25, -3.0, 0.0,
          0.0, need=PH_QUOTA)
    # the roots across the tomb's door (cut through them)
    mover(3, vine_quads(23, 26, TOMB[2] + 0.5, 0.0, 2.0), 24.5, TOMB[2] + 0.5, -100, 0, 0)
    # the planks across the chasm (they give way under you)
    for y in (87, 88, 89):
        mover(7, block_quads(25, 26, y, y + 1, 0.2, 'T_PLANK'), 25.5, y + 0.5, -30, 0, -0.2, size=0.5, delay=26)
    # the leaves over the market's hidden pit
    mover(8, lambda: face(2, 1, 0.0, (44, 46), (60, 63), 'T_LEAFY', kind='mover', lm=False, light=200,
                          uvmode='local'), 45, 61.5, -0.8, 0, 0, size=1.0, length=1.5, surf=0x83)
    # the colonnade's ceiling: loose stones, set off as you pass under
    for (x, y, d) in ((31.5, 79.5, 20), (33.0, 79.5, 34), (34.5, 79.5, 48), (46.5, 79.5, 22), (48.0, 79.5, 40)):
        mover(4, block_quads(x - 0.4, x + 0.4, y - 0.4, y + 0.4, 0.6, 'T_STONEBODY'), x, y, 0, 2.2, 2.2,
              trig=(x - 1.0, y, 1.1), size=0.4, dmg=12, delay=d)
    # the palace corridor's blades, swinging across it
    def blade():
        # (it cuts at the body's height: 0.45 above the palace floor at its lowest, too high to
        # step onto and ride)
        box(-0.04, 0.04, -0.62, 0.62, -2.0, -1.6, 'T_METAL', kind='mover', lm=False, light=255, uvmode='local')
        box(-0.04, 0.04, -0.04, 0.04, -1.6, 0, 'T_METAL', kind='mover', lm=False, light=255, uvmode='local')
    for i, x in enumerate((74.5, 76.8)):
        mover(6, blade, x, 99.5, 0, 0, 2.95, trig=(0.1, 0, 0), size=0.62, length=1.8, spin=42, dirn=1, dmg=15,
              rate=1.7, phase=i * 20000)


def floor_at(x, y):
    c = cells[int(x)][int(y)]
    return c[0][0] if c else None


SUN = np.array((-0.62, 0.22, 0.36))         # (dusk: the sun low in the west)
SUN /= np.linalg.norm(SUN)
AMB = 0.3
FOG = (0xD86, 4.5, 3)                       # the orange haze of dusk
torches = [(GATEX0 - 0.35, GATEY - 0.9, 1.6), (GATEX1 + 0.35, GATEY - 0.9, 1.6),
           (73.4, 99.0, 1.9), (79.6, 99.0, 1.9), (74.0, 92.4, 1.9), (78.6, 95.5, 1.9),
           (74.0, 103.4, 2.1), (82.0, 108.6, 2.1), (88.0, 103.4, 2.1), (93.6, 106.5, 2.1),
           (21.4, 102.0, 1.6), (27.6, 106.0, 1.6)]
plates = [(ALLEY[0], ALLEY[1], 33.0, 35.0, 0.0), (ALLEY[0], ALLEY[1], 39.0, 41.0, 0.0),
          (ALLEY[0], ALLEY[1], 44.0, 46.0, 0.0)]
# darts: x, y, z, the phase (from a plate: its delay), the way (2 +x, 3 -x), the plate, a spear
darts = [(ALLEY[0] + 0.05, 34.0, 0.75, 6, 2, 1, 1), (ALLEY[1] - 0.05, 35.0, 0.75, 16, 3, 1, 1),
         (ALLEY[0] + 0.05, 40.5, 0.75, 4, 2, 2, 1), (ALLEY[1] - 0.05, 39.5, 0.75, 12, 3, 2, 1),
         (ALLEY[0] + 0.05, 45.5, 0.75, 8, 2, 3, 1), (ALLEY[1] - 0.05, 44.5, 0.75, 4, 3, 3, 1),
         (ALLEY[0] + 0.05, 37.5, 1.1, 0, 2, 0, 0)]
HEAR = [(ALLEY[0], ALLEY[2], ALLEY[1], ALLEY[3], -4, 3)]   # (the alley's timed dart heard in it)
HEARZ = 2.5
DARTLEN = 2.0
trees, palms = [], []
TREEFERNS, BANANAS, LIANAS, FERNSPOTS, ROOTS, HELICONIAS = [], [], [], [], [], []

hazards = []
enemies = []
pickups = [
    (1, 92.0, 105.5, 0.9),                      # on the throne's dais
    (1, 105.0, 80.5, AQZ),                      # at the aqueduct's north end
    (1, 90.5, 88.0, ZMOAT),                     # on the moat's floor
    (1, STATUEM[0] + 0.55, STATUEM[1] + 1.0, 0.8),   # in the statue's hands
    (1, HEAP[0] + 0.5, HEAP[1] + 0.5, 1.2),     # on the market's rubble heap
    (1, 99.5, 52.5, TOWZ),                      # on the tower's top
    (1, 28.5, 95.5, 0.4),                       # on the altar beyond the chasm
    (1, 77.0, 47.0, 0.0),                       # at the dart alley's end
    (1, 92.5, 97.0, ZPAL),                      # at the flame hall's far end
    (2, 24.0, 105.0, 0.75),                     # the relic: on the sarcophagus in the tomb
    (3, 75.5, 93.5, ZPAL),                      # a totem, in the palace's guard room
    (7, 18.5, 58.5, 0.0),                       # a shield (spears hurt 30%), in the market's corner
]
START = ((STX0 + STX1) / 2, 3.5, 0.45 + 1 / 128, 16384)
SAVES = [((STX0 + STX1) / 2, 17.5, 0.0, 16384), (36.5, 53.5, 0.0, 16384), (88.5, 26.5, 0.0, 16384),
         (54.0, 88.5, 0.0, 16384), (70.5, 101.5, ZPAL, 0), (30.5, 98.0, 0.0, 16384)]


def place_things():
    global trees, palms, BANANAS, LIANAS, FERNSPOTS, ROOTS, HELICONIAS
    r = random.Random(6110)
    fl = floor_at
    avoid = [(p[1], p[2]) for p in pickups] + [(s[0], s[1]) for s in SAVES] + [(START[0], 8.0)]
    for (x0, x1, y0, y1, z) in plates:
        avoid += [(x0 + 0.5, y0 + 0.5), (x1 - 0.5, y1 - 0.5)]

    def kindof(x, y):
        return KIND.get((int(x), int(y)), 'dmz')

    def level_round(x, y, rad=0.5):
        z = fl(x, y)
        return all(fl(x + dx, y + dy) is not None and abs(fl(x + dx, y + dy) - z) < 0.05 and
                   len(cells[int(x + dx)][int(y + dy)]) == len(cells[int(x)][int(y)])
                   for dx in (-rad, 0, rad) for dy in (-rad, 0, rad))

    def spots(n, kinds, sep, seed, box=(X0 + 1, X1 - 1, Y0 + 1, Y1 - 1), keep=None, rad=0.5):
        rr = random.Random(seed)
        out, tries = [], 0
        keep = avoid if keep is None else keep
        while len(out) < n and tries < 80000:
            tries += 1
            x, y = rr.uniform(box[0], box[1]), rr.uniform(box[2], box[3])
            if kindof(x, y) not in kinds or not level_round(x, y, rad):
                continue
            if any((x - a) ** 2 + (y - b) ** 2 < sep * sep for (a, b) in out + keep):
                continue
            out.append((round(x, 2), round(y, 2)))
        return out

    def put(ty, pts, z=None, fl_=0):
        for (x, y) in pts:
            enemies.append((x, y, fl(x, y) if z is None else z, ty, fl_))
            avoid.append((x, y))
    # the hostile: vipers in the houses and alleys, jaguars on the roofs and the tower, the
    # masked guardians (they throw spears) and wardens at the palace, creepers in the
    # north-west corner and the garden, cave spiders in the tomb
    put(0, spots(8, ('room', 'street'), 9.0, 6111))
    roofs = [((a + b) / 2, (c + d) / 2) for (a, b, c, d) in ROOFED[:3]]
    put(3, roofs, 2.6)
    put(3, [(99.0, 54.0)], TOWZ)
    put(7, [(50.0, 100.0), (60.0, 106.0), (70.6, 94.0), (70.6, 106.0)])
    put(2, [(46.0, 93.0), (61.0, 96.0), (76.0, 94.5), (85.0, 106.0)])
    put(1, spots(2, ('grass',), 6.0, 6112, box=(X0 + 1, 36, 91, 111)) + spots(1, ('street',), 6.0, 6113,
                                                                                    box=(101, 113, 86, 111)))
    put(5, [(21.8, 102.0), (27.0, 107.5)], 0.0)
    # the harmless: monkeys about the streets, bats out at dusk over the palace and the
    # houses, butterflies in the market and the garden, parrots on the walls, fireflies in
    # the corner
    put(26, spots(8, ('street', 'market', 'way', 'fore'), 8.0, 6114))
    for (x, y) in ((80.0, 96.0), (88.0, 106.0), (60.0, 60.0), (30.0, 40.0), (90.0, 60.0), (46.0, 100.0)):
        enemies.append((x, y, 3.4, 27, 0))
    put(17, spots(4, ('market', 'street'), 8.0, 6115, box=(MARKET[0], 113, 56, 111)), 0.3)
    walls = [(x + 0.5, y + 0.5, h) for (x, y, h) in WALLCELLS if 1.8 <= h <= 2.9 and KIND.get((x, y)) == 'wall']
    rr = random.Random(6116)
    for (x, y, h) in rr.sample(walls, 2):
        enemies.append((x, y, h, 10, 0))
    put(12, [(26.0, 96.0), (32.0, 106.0)], 0.4)
    assert len(enemies) <= MAXEN, len(enemies)
    # healing herbs and fruit, about the streets and in the houses
    for (x, y) in spots(5, ('room', 'grass', 'market'), 9.0, 6122):
        pickups.append((4, x, y, fl(x, y)))
        avoid.append((x, y))
    for (x, y) in spots(5, ('room', 'street', 'fore'), 9.0, 6123):
        pickups.append((0, x, y, fl(x, y)))
        avoid.append((x, y))
    # the palace's flame hall: three rows of jets across it, each row in turn
    for i, x in enumerate((84.0, 87.0, 90.0)):
        for y in (94.0, 96.0, 98.0, 100.0):
            hazards.append(dict(kind='vent', x=x, y=y, z=ZPAL, r=0.72, ry=2.2, period=150, blast=50, start=i * 50,
                                lift=0.0, dmg=10, flame=True))
    # the braziers by the gate
    for bx in (GATEX0 - 1.6, GATEX1 + 1.6):
        hazards.append(dict(kind='fire', x=bx, y=GATEY - 2.0, z=0.7, r=0.3, h=0.8, dmg=8, embers=12))
    # the water lapping in the moat
    for (x, y) in ((67.0, 96.0), (84.0, 88.0), (98.0, 100.0)):
        hazards.append(dict(kind='sound', x=x, y=y, z=WATERZ, near='lap', range=7.0, period=2.1))
    # the plants: great trees in the courtyards, the streets and the garden, palms along the
    # forecourt, bananas and ferns, lianas hanging from the walls, roots over the tomb
    trees = spots(26, ('room', 'street', 'grass', 'market'), 6.5, 6117, rad=0.8)
    avoid += trees
    trees = [t for t in trees if not any(_overlap((t[0] - 1, t[0] + 1, t[1] - 1, t[1] + 1), r_) for r_ in ROOFED)]
    palms = [(x + 0.5, y + 0.5) for x in (43, 63) for y in range(88, 111, 4)]
    palms = [p for p in palms if kindof(*p) == 'fore' and level_round(*p, rad=0.6)]
    avoid += palms
    BANANAS = [(x, y, 0.0) for (x, y) in spots(30, ('room', 'grass', 'street'), 4.0, 6118, rad=0.6)]
    avoid += [(x, y) for (x, y, z) in BANANAS]
    HELICONIAS = [(x, y, 0.0) for (x, y) in spots(30, ('room', 'grass', 'street', 'fore'), 4.0, 6119, rad=0.5)]
    avoid += [(x, y) for (x, y, z) in HELICONIAS]
    FERNSPOTS = [(x, y, fl(x, y)) for (x, y) in spots(150, ('room', 'grass', 'street', 'market', 'fore', 'way'),
                                                      2.2, 6120)]
    lw = [(x, y, h) for (x, y, h) in WALLCELLS if h >= 2.0]
    rr = random.Random(6121)
    LIANAS = []
    for (x, y, h) in rr.sample(lw, min(70, len(lw))):
        for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if KIND.get((x + dx, y + dy)) in ('street', 'room', 'way', 'market', 'fore'):
                LIANAS.append((x + 0.5 + 0.56 * dx, y + 0.5 + 0.56 * dy, 0.0, h))
                break
    ROOTS = [((TOMB[0] + TOMB[1]) / 2, (TOMB[2] + TOMB[3]) / 2, 3.0, 4.0)]


TRUNKS = []


def ferns_list():
    return [(x, y, z, 1.0 if i % 3 else 1.4) for i, (x, y, z) in enumerate(FERNSPOTS)]


def static_extra():
    return []


def build_foliage():
    r = random.Random(6130)
    # rubble: fallen stones round the heap, along the way (the toppled statues' pieces), in the
    # forecourt
    for k in range(40):
        if k < 14:
            a, d = r.uniform(0, 2 * math.pi), r.uniform(2.8, 4.5)
            x, y = HEAP[0] + 0.5 + d * math.cos(a), HEAP[1] + 0.5 + d * math.sin(a)
        elif k < 28:
            x, y = r.uniform(STX0 + 1.2, STX1 - 1.2), r.uniform(26, 82)
        else:
            x, y = r.uniform(FORE[0] + 1.5, FORE[1] - 1.5), r.uniform(FORE[2] + 1.5, FORE[3] - 3)
        if KIND.get((int(x), int(y))) not in ('market', 'way', 'fore'):
            continue
        s = r.uniform(0.18, 0.4)
        f_blob((x, y, 0.08), (s * 1.3, s, s * 0.7), 'T_STONEDARK', r, lat=3, lon=5, rough=0.15, add=0.0)
    _fs('rubble')
    # the toppled statues: bodies and heads lying by their stumps
    for y in range(32, 82, 8):
        for x in (STX0, STX1 - 1):
            if KIND.get((x, y)) != 'plinth' or (x, y) == (STATUEM[0], STATUEM[1]) or r.random() < 0.3:
                continue
            dx = 1 if x == STX0 else -1
            b = np.array((x + 0.5 + dx * 1.4, y + 0.5 + r.uniform(-0.6, 0.6), 0.25))
            f_tube([b - (0, 0.9, 0), b + (0, 0.9, 0)], [0.28, 0.24], 6, 'T_STONEBODY', r, rough=0.05,
                   caps='T_STONEBODY')
            f_blob(b + (dx * 0.5, 1.3, 0.0), (0.26, 0.24, 0.24), 'T_STONEBODY', r, lat=4, lon=6, rough=0.08, add=0.0)
    _fs('statues')
