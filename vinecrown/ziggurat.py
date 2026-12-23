#!/usr/bin/env python3
# ziggurat.py - phase 7 of Vinecrown, the ziggurat: what vinegen.py builds into vinephase7.bin
# (python3 vinegen.py outdir ziggurat.py; with --common it also writes the common data). The
# journey's end: the temple of the crown of vines, five tiers and the shrine on top, in its
# courtyard in the jungle. Seven jade idols open the shrine: three on the ground floor inside,
# one in the courtyard behind the temple (go round it), one on each of the floors above. The
# way up: the grand stairs to the first terrace and the door under them; inside, the stair to
# the second floor behind a gate (2 idols), out onto the second terrace, platforms up to the
# third, the fourth floor's stair behind a gate (5 idols) out onto the fourth terrace,
# platforms up to the top, and the shrine's gate (all 7). Natives with spears guard it, the
# deadliest of the journey. Run inside vinegen.py: its names (open_box, cells, box, mover,
# ...) are this file's too.

PHASENUM = 7
DMZ = 14
VW, VH = 72, 88             # the courtyard and the temple (x 14-86, y 14-102)
W, H = VW + 2 * DMZ, VH + 2 * DMZ
X0, Y0, X1, Y1 = DMZ, DMZ, DMZ + VW, DMZ + VH

# the journey (docs/vinecrown-phases-proposal.md): the names and words the program shows,
# the treasure and its quota, the next phase (0: the end of the journey), the score
PH_NAME = 'THE ZIGGURAT'
PH_DESC = 'THE TEMPLE OF THE CROWN OF VINES, DEEP IN THE JUNGLE'
PH_TNAME = 'IDOLS'
PH_TTEX = ('T_IDOL', 0.35, 0.7, 32, 64)        # the treasure's sprite: texture, width, height, texels
PH_MSTART = 'CLIMB TO THE SHRINE. FIND ALL 7 IDOLS'
PH_MFOUND = 'A JADE IDOL!'
PH_MOPEN = 'THE SEVENTH IDOL! TO THE SHRINE'
PH_QUOTA = 7
PH_NEXT = 0
PH_TVALUE = 500             # each treasure beyond the quota
PH_RVALUE = 2500            # the relic
PH_TSOUND = 1               # the treasure's sound: 0 a coin's, 1 an idol's

# the tiers: footprints (x0, x1, y0, y1), each 3 higher than the last (tops 3, 6, 9, 12, 15)
TIERS = [(28, 72, 36, 82), (32, 68, 40, 78), (36, 64, 44, 74), (40, 60, 48, 70), (44, 56, 52, 66)]
SH = (47, 53, 56, 62)       # the shrine (its walls the outer ring, their top at 18)
ZSH = 15.0                  # its floor
CX = 50                     # the temple's middle, x
ZTOP = 24.0                 # (open to the sky up to here: above the shrine's walls)

WATERZ = -0.3
POOL = (30, 36, 40, 54)     # the flooded chamber
VOIDZ = -6.0
ALTAR = (50.0, 59.0)
EXIT = (48.6, 51.4, 57.6, 60.4, ZSH - 1.0)
EXITGLOW = (50.0, 59.0, ZSH + 0.85)
DMZPATHS = [(CX - 3, CX + 3, 2, Y0 + 1)]
REARIDOL = (CX, 95)         # the idol in the courtyard behind the temple

ROAD = dict(f='T_STONEFLOOR', c=None, w=None, s=0)
MUDB = dict(f='T_MUD', c=None, w=None, s=3)
FOREST = dict(f='T_FOREST', c=None, w=None, s=0)
PITF = dict(f='T_CLIFF', c=None, w=None, s=0)
RUINT = dict(f='T_STONEDARK', c=None, w=None, s=0)

KIND = {}


def _top(x, y):
    # the temple's top at a cell (None: outside it)
    t = None
    for k, (a, b, c, d) in enumerate(TIERS):
        if a <= x < b and c <= y < d:
            t = 3.0 * (k + 1)
    if t is not None and SH[0] <= x < SH[1] and SH[2] <= y < SH[3]:
        t = 18.0
    return t


def _room(x0, x1, y0, y1, lo, hi, at=None):
    open_box(x0, x1, y0, y1, lo, hi, at or HALL)
    for x in range(x0, x1):
        for y in range(y0, y1):
            KIND[(x, y)] = 'in%d' % int(lo // 3 + 1)


def _refloor(x, y, lo, newlo, at):
    # the span of cell x, y whose floor is lo: its floor moved to newlo
    c = cells[x][y]
    for i, (a, b, t) in enumerate(c):
        if abs(a - lo) < 1e-6:
            c[i] = (newlo, b, at)
            return
    raise ValueError((x, y, lo, c))


def _stair(x0, x1, ys, f0, step, ceil=2.5):
    # a stair: cells x0-x1 along ys, their floors f0, f0 + step, ...
    for i, y in enumerate(ys):
        f = round(f0 + step * i, 2)
        for x in range(x0, x1):
            cells[x][y].append((f, f + ceil, HALL))
            KIND[(x, y)] = 'stair'


def build_level():
    r = random.Random(7101)
    set_material(0, W, 0, H, 'T_ZIGWALL')
    # the courtyard: grass, the road from the way in to the grand stairs, the temple's tiers
    for x in range(X0, X1):
        for y in range(Y0, Y1):
            t = _top(x, y)
            if t is None:
                cells[x][y] = [(0.0, ZTOP, OUT)]
                KIND[(x, y)] = 'court'
            else:
                cells[x][y] = [(t, ZTOP, SHR if t == 18.0 else TERR)]
                material[x][y] = TX['T_CARVED' if t == 18.0 else 'T_ZIGWALL']
                KIND[(x, y)] = 'tier'
    for x in range(CX - 3, CX + 3):
        for y in range(Y0, TIERS[0][2]):
            cells[x][y] = [(0.0, ZTOP, ROAD)]
            KIND[(x, y)] = 'road'
    # the grand stairs up the south face to the first terrace, at its two corners
    for sx in (TIERS[0][0] + 1, TIERS[0][1] - 3):
        for y in range(30, 36):
            for x in (sx, sx + 1):
                cells[x][y] = [(0.5 * (y - 29), ZTOP, TERR)]
                KIND[(x, y)] = 'stair'
    # the west side: a bog (sinking mud) among the trees; the east side: ruined outbuildings
    for (cx, cy, rad) in ((20, 50, 4.5), (22, 64, 4.0), (19, 76, 3.5)):
        for x in range(int(cx - rad) - 1, int(cx + rad) + 2):
            for y in range(int(cy - rad) - 1, int(cy + rad) + 2):
                if math.hypot(x + 0.5 - cx, y + 0.5 - cy) < rad and KIND.get((x, y)) == 'court':
                    cells[x][y] = [(0.0, ZTOP, MUDB)]
                    KIND[(x, y)] = 'bog'
    for (x0, x1, y0, y1) in ((75, 83, 42, 49), (76, 84, 56, 62), (74, 81, 68, 76)):
        door = r.choice(('n', 's', 'w'))
        for x in range(x0, x1):
            for y in range(y0, y1):
                if x in (x0, x1 - 1) or y in (y0, y1 - 1):
                    gap = (door == 'n' and y == y1 - 1 or door == 's' and y == y0 or door == 'w' and x == x0) and \
                          (x0 + 2 <= x < x0 + 4 or y0 + 2 <= y < y0 + 4)
                    if not gap:
                        h = round(r.choice((1.4, 1.8, 2.2, 2.2, 2.6)), 1)
                        cells[x][y] = [(h, ZTOP, RUINT)]
                        material[x][y] = TX['T_RUIN']
                        KIND[(x, y)] = 'ruinwall'
                        continue
                cells[x][y] = [(0.0, ZTOP, RUINT)]
                KIND[(x, y)] = 'ruin'
    # the courtyard behind the temple: the idol's dais (steps up to it), a ring of thorns
    # round it (hazards), a stake pit under leaves on the way
    rx, ry = REARIDOL
    for x in range(rx - 2, rx + 2):
        for y in range(ry - 2, ry + 2):
            d = max(abs(x + 0.5 - rx), abs(y + 0.5 - ry))
            cells[x][y] = [(0.6 if d < 1 else 0.3, ZTOP, dict(TERR, f='T_CARVED'))]
            material[x][y] = TX['T_CARVED']
            KIND[(x, y)] = 'dais'
    for x in range(rx - 1, rx + 1):
        for y in range(86, 88):
            cells[x][y] = [(-0.8, ZTOP, SPIKE)]
            KIND[(x, y)] = 'pit'
    _build_inside()
    dmz_build(floor=FOREST)
    place_things()


def _build_inside():
    F1, F2, F3, F4, F5 = TIERS
    # ---- the ground floor (z 0-2.5)
    _room(CX - 1, CX + 1, F1[2], 40, 0, 2.5)              # the entrance (vines across it)
    _room(42, 58, 40, 50, 0, 2.5)                         # the great hall
    _room(36, 42, 44, 46, 0, 2.5)                         # the west passage (a stake pit under leaves)
    for x in (37, 38):
        for y in (44, 45):
            _refloor(x, y, 0, -0.8, dict(HALL, f='T_SPIKEFLOOR', s=2))
    _room(30, 36, 40, 54, -2.5, 2.5, POOLA)               # the flooded chamber (an idol on its floor)
    _room(32, 34, 54, 58, 0, 2.5)                         # out of it north
    _room(30, 44, 58, 72, 0, 2.5)                         # the crypt (spiders, loose stones)
    _room(58, 70, 44, 46, 0, 2.5)                         # the dart corridor
    _room(58, 60, 41, 43, 0, 2.5)                         # the pit room's door
    _room(60, 70, 38, 44, 0, 2.5)                         # the pit room (planks across)
    for x in range(61, 68):
        for y in range(38, 44):
            _refloor(x, y, 0, -30.0, dict(HALL, f='T_CLIFF'))
            KIND[(x, y)] = 'pit'
    _room(64, 66, 46, 56, 0, 5.0)                         # the crusher corridor (its ceiling high)
    _room(58, 64, 54, 56, 0, 2.5)                         # west from it
    _room(58, 60, 50, 78, 0, 2.5)                         # the boulder's lane
    _room(56, 58, 50, 52, 0, 5.0)                         # (its south end out to the hall: a crusher)
    _room(60, 62, 62, 64, 0, 2.5)                         # (an alcove to dodge into)
    _room(56, 58, 70, 72, 0, 2.5)                         # (and another)
    _room(54, 64, 77, 81, 0, 2.5)                         # the idol room at its end
    _room(CX - 1, CX + 1, 50, 52, 0, 2.5)                 # north out of the hall
    _room(CX - 1, CX + 1, 52, 60, 0, 2.5)                 # the spear corridor (plates)
    _room(CX - 1, CX + 1, 60, 61, -2.5, 2.5)              # the first gate (2 idols: it sinks)
    _stair(CX - 1, CX + 1, range(61, 66), 0.5, 0.5)       # the stair up to the second floor
    # ---- the second floor (z 3-5.5)
    _room(44, 56, 66, 72, 3, 5.5)                         # the upper hall
    _room(42, 44, 66, 68, 3, 5.5)                         # to the vent shaft
    _room(38, 42, 62, 68, 3, 8.5)                         # the vent shaft (tall)
    _room(38, 42, 58, 62, 6, 8.5)                         # its ledge (an idol)
    _room(52, 56, 58, 66, 3, 5.5)                         # the platform pit (spikes under)
    for x in range(52, 56):
        for y in range(59, 65):
            _refloor(x, y, 3, 2.2, dict(HALL, f='T_SPIKEFLOOR', s=2))
            KIND[(x, y)] = 'pit'
    _room(38, 56, 56, 58, 3, 5.5)                         # the blade corridor
    _room(33, 38, 52, 62, 3, 5.5)                         # the gallery of loose stones
    _stair(33, 35, range(51, 45, -1), 3.5, 0.5)           # the stair up onto the second terrace
    # ---- the third floor (z 6-8.5), in from the second terrace
    _room(CX - 1, CX + 1, F3[2], 46, 6, 8.5)              # the door (from the south)
    _room(46, 54, 46, 50, 6, 8.5)                         # the hall
    _room(44, 46, 47, 49, 6, 8.5)                         # (a door west, vines across it)
    _room(40, 44, 46, 52, 6, 8.5)                         # the hidden room (a totem)
    _room(54, 63, 46, 48, 6, 8.5)                         # the log corridor
    _room(61, 63, 48, 70, 6, 8.5)                         # the gallery of darts and crushers
    _room(52, 63, 68, 73, 6, 8.5)                         # the idol room
    _room(56, 58, 73, 74, 6, 8.5)                         # out north onto the terrace
    # ---- the fourth floor (z 9-11.5), in from the third terrace's north side
    _room(CX - 1, CX + 1, 68, F4[3], 9, 11.5)             # the door
    _room(42, 58, 56, 68, 9, 11.5)                        # the maze (its walls below)
    _room(46, 55, 50, 56, 9, 11.5)                        # the hall south of it (swinging logs)
    _room(42, 46, 50, 56, 9, 11.5)                        # the relic's room (vines across it)
    _room(55, 58, 55, 56, 7.5, 11.5)                      # the second gate (5 idols: it sinks)
    _stair(56, 58, range(54, 48, -1), 9.5, 0.5)           # the stair up onto the fourth terrace
    # the maze: walls of stone up to the ceiling, an idol in its middle
    maze = ['################',
            '#..#......#....#',
            '#..#.####.#.##.#',
            '#....#....#..#.#',
            '####.#.####..#.#',
            '#....#.#..I..#.#',
            '#.####.#.#####.#',
            '#.#....#.......#',
            '#.#.####.#####.#',
            '#...#........#..',
            '#.#.#.######.#.#',
            '#.#...#........#']
    for j, row in enumerate(maze):
        y = 67 - j
        for i, ch in enumerate(row):
            x = 42 + i
            if ch == '#' and not (x in (CX - 1, CX) and y == 67) and not (y == 56 and 46 <= x < 56):
                cells[x][y] = [s_ for s_ in cells[x][y] if abs(s_[0] - 9) > 1e-6]
                KIND[(x, y)] = 'tier'
    # ---- the top: spike pits either side of the shrine's door, the shrine
    for (x0, x1) in ((45, 47), (53, 55)):
        for x in range(x0, x1):
            for y in range(55, 60):
                _refloor(x, y, ZSH, ZSH - 0.8, SPIKE)       # (the top's span only: rooms below)
                KIND[(x, y)] = 'pit'
    _room(48, 52, 57, 61, ZSH, ZSH + 2.5, SHR)
    _room(CX - 1, CX + 1, 56, 57, ZSH - 2.5, ZSH + 2.5, SHR)   # its gate (all 7 idols)


def build_props():
    box(49.4, 50.6, 58.6, 59.4, ZSH, ZSH + 0.85, 'T_CARVED', faces='+x -x +y -y +z')       # the altar
    # braziers in the great hall's corners, the rear dais's two
    for (x, y, z) in ((42.6, 40.6, 0), (57.4, 40.6, 0), (REARIDOL[0] - 2.6, REARIDOL[1], 0),
                      (REARIDOL[0] + 2.6, REARIDOL[1], 0)):
        box(x - 0.35, x + 0.35, y - 0.35, y + 0.35, z, z + 0.7, 'T_STONEDARK', faces='+x -x +y -y +z', light=170)
    # statues along the road
    for y in range(18, 34, 5):
        for x in (CX - 4.3, CX + 3.3):
            box(x, x + 1.0, y, y + 1.0, 0, 0.6, 'T_CARVED', light=190)
            box(x + 0.25, x + 0.75, y + 0.25, y + 0.75, 0.6, 2.2, 'T_STONEBODY', lm=False, light=190)


SUN = np.array((0.45, -0.55, 0.7))
SUN /= np.linalg.norm(SUN)
AMB = 0.12
torches = [(CX - 1.2, 38.5, 1.7), (42.2, 44.0, 1.7), (57.8, 44.0, 1.7), (CX - 3.0, 49.8, 1.7), (CX + 3.0, 40.2, 1.7),
           (36.2, 45.0, 1.7), (31.0, 53.8, 1.8), (32.0, 58.2, 1.7), (43.8, 65.0, 1.7), (30.2, 70.0, 1.7),
           (69.8, 45.0, 1.7), (60.2, 40.0, 1.7), (69.8, 39.0, 1.7), (65.8, 50.0, 2.2), (59.8, 60.0, 1.7),
           (59.8, 74.0, 1.7), (54.2, 79.0, 1.7), (63.8, 79.0, 1.7), (CX + 0.8, 56.0, 1.7),
           (44.2, 69.0, 4.7), (55.8, 69.0, 4.7), (36.2, 64.0, 4.7), (36.2, 60.0, 7.7), (55.8, 61.0, 4.7),
           (40.0, 57.8, 4.7), (33.2, 56.0, 4.7), (46.2, 48.0, 7.7), (53.8, 48.0, 7.7), (62.8, 55.0, 7.7),
           (62.8, 66.0, 7.7), (52.2, 71.0, 7.7), (40.2, 49.0, 7.7), (42.2, 62.0, 10.7), (57.8, 62.0, 10.7),
           (46.2, 53.0, 10.7), (42.2, 53.0, 10.7), (48.2, 59.0, ZSH + 1.6), (51.8, 59.0, ZSH + 1.6)]


def build_movers():
    # vines (cut through them): the entrance, the hidden room on the third floor, the relic's
    mover(3, vine_quads(CX - 1, CX + 1, 37.5, 0, 2.5), CX, 37.5, -100, 0, 0)
    mover(3, lambda: face(0, 1, 44.5, (47, 49), (6, 8.5), 'T_VINES', kind='vine', lm=False, light=255,
                          uvmode='local'), 44.5, 48, -100, 0, 0)
    mover(3, lambda: face(0, 1, 46.0, (50, 56), (9, 11.5), 'T_VINES', kind='vine', lm=False, light=255,
                          uvmode='local'), 46.0, 53, -100, 0, 0)
    # the gates: the stair to the second floor (2 idols), the fourth floor's stair (5), the
    # shrine (7)
    mover(0, gate_quads(CX - 1, CX + 1, 60, 61, 2.5), CX, 60.5, -2.5, 0, 0, need=2)
    mover(0, gate_quads(55, 58, 55, 56, 2.0), 56.5, 55.5, 7.5, 9.5, 9.5, need=5)
    mover(0, gate_quads(CX - 1, CX + 1, 56, 57, 2.5), CX, 56.5, ZSH - 2.5, ZSH, ZSH, need=7)
    # the leaves over the west passage's stake pit, and over the stake pit behind the temple
    mover(8, lambda: face(2, 1, 0.0, (37, 39), (44, 46), 'T_LEAFY', kind='mover', lm=False, light=200,
                          uvmode='local'), 38, 45, -0.8, 0, 0, size=1.0, length=1.0, surf=0x83)
    mover(8, lambda: face(2, 1, 0.0, (REARIDOL[0] - 1, REARIDOL[0] + 1), (86, 88), 'T_LEAFY', kind='mover', lm=False,
                          light=200, uvmode='local'), REARIDOL[0], 87, -0.8, 0, 0, size=1.0, length=1.0, surf=0x83)
    # the pit room's planks (they give way: the way back is through the darts)
    for x in range(61, 68):
        mover(7, block_quads(x, x + 1, 41, 42, 0.2, 'T_PLANK'), x + 0.5, 41.5, -30, 0, -0.2, size=0.5, delay=24)
    # the crushers (ground floor, then the third floor's gallery)
    mover(1, block_quads(64, 66, 48, 50, 2.45), 65, 49, 0.0, 2.55, 2.55, phase=0)
    mover(1, block_quads(64, 66, 52, 54, 2.45), 65, 53, 0.0, 2.55, 2.55, phase=90)
    mover(1, block_quads(56, 58, 50, 52, 2.45), 57, 51, 0.0, 2.55, 2.55, phase=45)     # (the lane's back door)
    mover(1, block_quads(61, 63, 58, 60, 1.2), 62, 59, 6.0, 7.3, 7.3, phase=40)       # (short: the
    mover(1, block_quads(61, 63, 63, 65, 1.2), 62, 64, 6.0, 7.3, 7.3, phase=130)      # terrace above)
    # the boulder: at the lane's north end, it rolls south as you come up it (dodge into the
    # alcove), past the way in from the crushers, into the lane's south end
    mover(5, lambda: ball(0.85, 'T_CLIFF', kind='mover', lm=False, light=255, uvmode='local'),
          59, 76.2, 0, 0, 0.85, trig=(59, 63.2, 0.9), size=0.85, length=25.0, speed=4.2, dirn=3, dmg=25, delay=10)
    # loose stones in the crypt's way in, and in the second floor's gallery
    for (x, y, z, d) in ((33.0, 58.6, 0, 18), (32.6, 60.0, 0, 36), (33.4, 61.4, 0, 54),
                         (35.5, 60.5, 3, 20), (34.5, 58.0, 3, 34), (35.5, 55.5, 3, 48), (34.5, 53.0, 3, 62)):
        mover(4, block_quads(x - 0.4, x + 0.4, y - 0.4, y + 0.4, 0.7, 'T_STONEBODY'), x, y, z, z + 2.0, z + 2.0,
              trig=(x, y + 1.0, 1.0), size=0.4, dmg=12, delay=d)
    # the platform pit's stones: they rise level with the floor and sink into the spikes, in
    # turn
    for i, y in enumerate((63, 61, 59)):
        mover(2, block_quads(52, 56, y, y + 1, 0.3, 'T_CARVED'), 54, y + 0.5, 1.9, 2.7, 2.7, phase=i * 60)
    # the second floor's blades
    def blade():
        box(-0.04, 0.04, -0.6, 0.6, -2.0, -1.6, 'T_METAL', kind='mover', lm=False, light=255, uvmode='local')
        box(-0.04, 0.04, -0.04, 0.04, -1.6, 0, 'T_METAL', kind='mover', lm=False, light=255, uvmode='local')
    for i, x in enumerate((41.5, 45.0, 48.5, 52.0)):
        mover(6, blade, x, 57.0, 0, 0, 5.45, trig=(0.1, 0, 0), size=0.6, length=1.8, spin=42, dirn=1, dmg=15,
              rate=1.6 + 0.15 * i, phase=i * 15000)
    # swinging logs: the third floor's corridor, the fourth floor's hall
    def log():
        box(-0.22, 0.22, -0.9, 0.9, -2.0, -1.56, 'T_BARK', kind='mover', lm=False, light=255, uvmode='local')
        for y_ in (-0.6, 0.6):
            box(-0.03, 0.03, y_ - 0.03, y_ + 0.03, -1.6, 0, 'T_PLANK', kind='mover', lm=False, light=255,
                uvmode='local')
    for i, x in enumerate((56.5, 59.5)):
        mover(6, log, x, 47.0, 0, 0, 8.45, trig=(0.9, 0, 0), size=0.25, length=1.8, spin=50, dirn=0, dmg=15,
              rate=2.2, phase=i * 25000)
    for i, x in enumerate((48.5, 52.5)):
        mover(6, log, x, 53.0, 0, 0, 11.45, trig=(0.9, 0, 0), size=0.25, length=1.8, spin=50, dirn=0, dmg=15,
              rate=2.0, phase=i * 25000)
    # the platforms: the second terrace up to the third (north side), the fourth up to the top
    # (south side)
    mover(2, block_quads(44, 46, 74, 76, 0.3, 'T_CARVED'), 45, 75, 5.72, 8.72, 5.72, phase=0)
    mover(2, block_quads(54, 56, 74, 76, 0.3, 'T_CARVED'), 55, 75, 5.72, 8.72, 8.72, phase=200)
    mover(2, block_quads(46, 48, 50, 52, 0.3, 'T_CARVED'), 47, 51, 11.72, 14.72, 11.72, phase=0)
    mover(2, block_quads(52, 54, 50, 52, 0.3, 'T_CARVED'), 53, 51, 11.72, 14.72, 14.72, phase=200)


def floor_at(x, y):
    c = cells[int(x)][int(y)]
    return c[0][0] if c else None


# the hazards (more in place_things: thorns in the courtyard, fires in the ruins)
hazards = [
    dict(kind='fire', x=42.6, y=40.6, z=0.7, r=0.35, h=0.8, dmg=8, embers=10),
    dict(kind='fire', x=57.4, y=40.6, z=0.7, r=0.35, h=0.8, dmg=8, embers=10),
    dict(kind='fire', x=REARIDOL[0] - 2.6, y=REARIDOL[1], z=0.7, r=0.35, h=0.8, dmg=8, embers=10),
    dict(kind='fire', x=REARIDOL[0] + 2.6, y=REARIDOL[1], z=0.7, r=0.35, h=0.8, dmg=8, embers=10),
    dict(kind='current', x=33.0, y=47.0, z=-0.3, rx=2.6, ry=6.5, dx=0, dy=-1.2),
    # the vent shaft: steam that throws you up to its ledge
    dict(kind='vent', x=39.3, y=62.75, z=3.0, r=0.6, ry=4.0, period=160, blast=50, start=0, lift=10.0, dmg=3),
    dict(kind='vent', x=40.9, y=62.75, z=3.0, r=0.6, ry=4.0, period=160, blast=50, start=80, lift=10.0, dmg=3),
    # flame jets in the spear corridor's floor
    dict(kind='vent', x=CX, y=55.0, z=0.0, r=0.7, ry=2.0, period=140, blast=45, start=0, lift=0.0, dmg=10,
         flame=True),
    dict(kind='vent', x=CX, y=58.5, z=0.0, r=0.7, ry=2.0, period=140, blast=45, start=70, lift=0.0, dmg=10,
         flame=True),
]
# the spear corridor's plates (spears from both walls), and the dart corridor's throwers
plates = [(CX - 1, CX + 1, 53.0, 54.0, 0.0), (CX - 1, CX + 1, 56.5, 57.5, 0.0)]
darts = [(59.5, 45.9, 0.7, 0), (61.5, 45.9, 0.7, 25), (63.5, 45.9, 0.7, 50), (66.5, 45.9, 0.55, 12),
         (68.5, 45.9, 0.7, 37),
         (CX - 0.95, 53.5, 0.75, 6, 2, 1, 1), (CX + 0.95, 53.6, 0.75, 14, 3, 1, 1),
         (CX - 0.95, 57.0, 0.75, 4, 2, 2, 1), (CX + 0.95, 57.1, 0.75, 12, 3, 2, 1),
         (62.95, 61.5, 6.75, 0, 3, 0, 0), (62.95, 66.5, 6.75, 30, 3, 0, 0)]
# where the crushers and timed darts are heard (x0, y0, x1, y1, z0, z1: the whole part of
# the player's height z0 <= z < z1): on the ground floor, the dart corridor with the pit
# room, the crusher corridor and the rooms off it, the boulder's lane and the great hall
# (the lane's back door); on the third floor, the gallery and the rooms either end
HEAR = [(58, 38, 70, 46, -4, 2), (64, 46, 66, 56, -4, 2), (56, 50, 64, 56, -4, 2), (58, 56, 60, 78, -4, 2),
        (42, 40, 58, 50, -4, 2),
        (54, 46, 63, 48, 5, 9), (61, 48, 63, 70, 5, 9), (52, 68, 63, 73, 5, 9)]
HEARZ = 2.5
DARTLEN = 1.85

trees, palms = [], []
TREEFERNS, BANANAS, HELICONIAS, BROMELIADS, LIANAS, FERNSPOTS, ROOTS, TRUNKS = [], [], [], [], [], [], [], []

enemies = []
pickups = [
    (1, 31.0, 52.6, -2.5),          # idol: the flooded chamber's floor (dive)
    (1, 55.2, 80.0, 0.0),           # idol: the boulder's room
    (1, 69.0, 38.8, 0.0),           # idol: across the pit room's planks
    (1, REARIDOL[0], REARIDOL[1], 0.6),     # idol: on the dais behind the temple
    (1, 39.5, 59.5, 6.0),           # idol: on the vent shaft's ledge
    (1, 62.0, 72.0, 6.0),           # idol: the third floor's idol room
    (1, 52.5, 62.5, 9.0),           # idol: in the maze
    (2, 43.0, 51.0, 9.0),           # the relic (the golden mask), behind the fourth floor's vines
    (3, 42.0, 48.0, 6.0),           # a totem, behind the third floor's vines
    (3, 41.0, 70.5, 0.0),           # a totem, in the crypt
    (7, 81.5, 57.5, 0.0),           # a shield (spears hurt 30%), in a ruin east of the temple
]
START = (float(CX), 3.5, 0.45 + 1 / 128, 16384)
SAVES = [(float(CX), 17.5, 0.0, 16384), (CX + 4.0, 42.0, 0.0, 16384), (50.0, 70.0, 3.0, 16384),
         (34.0, 43.0, 6.0, 16384), (CX + 2.5, 47.5, 6.0, 16384), (58.5, 50.0, 12.0, 16384),
         (float(CX), 89.0, 0.0, 49152)]


def place_things():
    global trees, palms, TREEFERNS, BANANAS, HELICONIAS, BROMELIADS, LIANAS, FERNSPOTS, ROOTS, TRUNKS
    fl = floor_at
    avoid = [(p[1], p[2]) for p in pickups] + [(s[0], s[1]) for s in SAVES] + [(START[0], 10.0)]

    def kindof(x, y):
        return KIND.get((int(x), int(y)), 'dmz')

    def level_round(x, y, rad=0.5):
        z = fl(x, y)
        return all(fl(x + dx, y + dy) is not None and abs(fl(x + dx, y + dy) - z) < 0.05 and
                   len(cells[int(x + dx)][int(y + dy)]) == 1 for dx in (-rad, 0, rad) for dy in (-rad, 0, rad))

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
    # the natives (28): two in the courtyard before the temple, one by the bog, two behind the
    # temple guarding the idol, one on the first terrace above the stairs
    put(28, [(CX - 7.0, 24.0), (CX + 8.0, 30.0), (24.0, 70.0), (CX - 5.0, 92.0), (CX + 5.5, 98.0)])
    put(28, [(CX, 37.2)], 3.0)
    # the courtyard's creatures: jaguars at the sides and behind, vipers, creepers in the bog,
    # hornets in the ruins
    put(3, [(18.0, 40.0), (80.0, 52.0), (CX + 12.0, 90.0), (CX - 14.0, 96.0)])
    put(0, spots(6, ('court',), 9.0, 7111))
    put(1, [(17.0, 56.0), (25.0, 78.0)])
    put(19, [(79.0, 45.0), (77.0, 72.0)], 1.2)
    # inside: wardens in the great hall, on the upper floors and by the shrine (those asleep
    # until 3 idols are found), bats and spiders in the dark, leeches in the flooded chamber,
    # creepers in the crypt, masked guardians on the terraces
    put(2, [(46.0, 45.0), (54.0, 47.0)], 0.0)
    put(2, [(50.0, 69.0)], 3.0)
    put(2, [(50.5, 54.5)], 9.0)
    put(2, [(46.0, 63.0), (54.0, 63.0)], ZSH, 2)
    put(4, [(40.0, 64.0), (60.0, 79.0)], 1.6)
    put(5, [(36.0, 66.0), (42.0, 60.0), (31.0, 70.0)], 0.0)
    put(8, [(33.0, 44.0), (34.5, 50.0)], -2.5)
    put(1, [(38.0, 69.0)], 0.0)
    put(7, [(34.0, 40.0)], 6.0)
    put(7, [(CX + 7.0, 46.0)], 9.0)
    put(7, [(CX + 4.0, 68.0)], 12.0)
    # the harmless: parrots on the statues, butterflies and a peacock in the courtyard,
    # fireflies by the bog
    for (x, y) in ((CX - 3.8, 23.5), (CX + 3.8, 28.5)):
        enemies.append((x, y, 2.2, 10, 0))
    put(17, spots(2, ('court',), 12.0, 7112), 0.3)
    put(18, spots(1, ('court',), 10.0, 7113, box=(X0 + 1, X1 - 1, 84, Y1 - 1)))
    enemies.append((21.0, 63.0, 0.4, 12, 0))
    assert len(enemies) <= MAXEN, len(enemies)
    # herbs and fruit (spread out)
    for (x, y) in spots(4, ('court', 'ruin'), 14.0, 7114):
        pickups.append((4, x, y, fl(x, y)))
        avoid.append((x, y))
    for (x, y, z) in ((44.0, 42.0, 0.0), (61.5, 79.5, 0.0), (55.0, 71.0, 3.0), (60.0, 72.0, 6.0), (CX - 4.0, 52.0, 9.0)):
        pickups.append((4 if z in (3.0, 9.0) else 0, x, y, z))
    for (x, y) in spots(5, ('court', 'ruin'), 14.0, 7115):
        pickups.append((0, x, y, fl(x, y)))
        avoid.append((x, y))
    # thorn thickets in the courtyard (more round the rear dais), brush in the ruins that
    # catches fire
    for (x, y) in spots(10, ('court',), 7.0, 7116, rad=1.0):
        hazards.append(dict(kind='thorns', x=x, y=y, z=0, rx=0.7, ry=0.7, h=1.3, dmg=5))
        avoid.append((x, y))
    rx, ry = REARIDOL
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        if abs(math.sin(a) + 1) < 0.3:                   # (a gap on the south side)
            continue
        hazards.append(dict(kind='thorns', x=rx + 4.2 * math.cos(a), y=ry + 4.2 * math.sin(a), z=0, rx=0.7, ry=0.7,
                            h=1.3, dmg=5))
    for (x, y) in ((78.0, 45.0), (79.5, 59.0), (77.0, 73.0)):
        hazards.append(dict(kind='fire', x=x, y=y, z=0.0, r=0.7, h=1.5, dmg=10, trig=2.2, spread=True))
    # the plants
    trees = spots(34, ('court',), 6.0, 7117, rad=0.8)
    avoid += trees
    palms = spots(26, ('court',), 5.0, 7118, rad=0.6)
    avoid += palms
    TREEFERNS = [(x, y, 0.0) for (x, y) in spots(30, ('court', 'ruin'), 4.0, 7119, rad=0.5)]
    avoid += [(x, y) for (x, y, z) in TREEFERNS]
    BANANAS = [(x, y, 0.0) for (x, y) in spots(24, ('court',), 4.0, 7120, rad=0.6)]
    avoid += [(x, y) for (x, y, z) in BANANAS]
    HELICONIAS = [(x, y, 0.0) for (x, y) in spots(30, ('court', 'ruin'), 3.5, 7121, rad=0.5)]
    avoid += [(x, y) for (x, y, z) in HELICONIAS]
    BROMELIADS = [(x, y, 0.0) for (x, y) in spots(24, ('court',), 3.0, 7122, rad=0.4)]
    FERNSPOTS = [(x, y, 0.0) for (x, y) in spots(150, ('court', 'ruin'), 2.0, 7123)]
    # lianas hanging down the tiers' faces
    rr = random.Random(7124)
    LIANAS = []
    for k, (a, b, c, d) in enumerate(TIERS[:4]):
        top = 3.0 * (k + 1)
        for i in range(10 - 2 * k):
            side = rr.randrange(4)
            if side == 0:
                x, y = rr.uniform(a + 1, b - 1), c - 0.08
            elif side == 1:
                x, y = rr.uniform(a + 1, b - 1), d + 0.08
            elif side == 2:
                x, y = a - 0.08, rr.uniform(c + 1, d - 1)
            else:
                x, y = b + 0.08, rr.uniform(c + 1, d - 1)
            if k == 0 and (abs(x - CX) < 3 or (side == 0 and (x < a + 4 or x > b - 4))):
                continue                                # (not over the door or the stairs)
            LIANAS.append((x, y, top - 3.0 + 0.3, top))
    ROOTS = [(50.0, 59.0, 18.0, 3.2)]
    TRUNKS = []


def ferns_list():
    return [(x, y, z, 1.0 if i % 3 else 1.4) for i, (x, y, z) in enumerate(FERNSPOTS)]


def static_extra():
    # the spikes in the pits by the shrine
    static = []
    for x in (45, 46, 53, 54):
        for y in range(55, 60):
            for (ox, oy) in ((0.3, 0.3), (0.7, 0.7)):
                static.append((x + ox, y + oy, ZSH - 0.8, 0.5, 0.5, 'T_SPIKES', 32, 32, light_here(x, y, ZSH), 7))
    return static
