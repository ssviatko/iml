#!/usr/bin/env python3
# Sector3D's data (docs/sector3d.md, docs/3d.md stage 2): the textures, the level (built
# into a BSP tree by bspbuild.py) and the command lists, for both versions of the demo.
# Writes sector3dgfx.bin (loaded at DATA, $30000: every address in it is absolute) and
# where things are in it, sector3dgfx.i (vasm, 68000) and sector3dgfx.a (ACME, 65816).
#
# usage: sector3dgen.py outdir

import math, os, random, struct, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import bspbuild

DATA = 0x30000
DEPTHBUF = 0x100000         # the depth buffer, one entry per pixel (480 x 240 x 4 bytes)
SEE = 0x8000                # a see-through texel
NOTEX = 0xffff
SCALE = 64                  # texels per world unit


def rgb(r, g, b):
    c = lambda v: max(0, min(15, int(round(v * 15))))
    return (c(r) << 8) | (c(g) << 4) | c(b)


def tex(w, h, fn):
    return (w, h, [fn(x, y) for y in range(h) for x in range(w)])


def noise(seed):
    rnd = random.Random(seed)
    return lambda: rnd.random()


# ---- textures --------------------------------------------------------------------------

def t_stone():
    n = noise(11)
    def f(x, y):
        row = y // 16
        xo = 12 if row & 1 else 0
        bx = (x + xo) // 24
        if y % 16 in (0,) or (x + xo) % 24 == 0:
            return rgb(0.32, 0.31, 0.28)
        k = 0.55 + 0.08 * ((bx * 5 + row * 3) % 3) + 0.06 * n()
        return rgb(k * 0.92, k * 0.88, k * 0.78)
    return tex(64, 64, f)


def t_brick():
    n = noise(12)
    def f(x, y):
        row = y // 8
        xo = 8 if row & 1 else 0
        if y % 8 == 0 or (x + xo) % 16 == 0:
            return rgb(0.5, 0.48, 0.44)
        k = 0.8 + 0.25 * n()
        return rgb(0.6 * k, 0.28 * k, 0.2 * k)
    return tex(64, 64, f)


def t_wood():
    n = noise(13)
    def f(x, y):
        plank = y // 16
        g = math.sin((x + plank * 17) * 0.3 + math.sin(y * 0.5) * 1.2) * 0.07
        k = 0.5 + g + 0.05 * n()
        if y % 16 == 0:
            k = 0.25
        return rgb(k * 0.95, k * 0.62, k * 0.32)
    return tex(64, 64, f)


def t_door():
    # 64 x 128: two world units tall, the height of the doorway
    def f(x, y):
        if x < 4 or x > 59 or y < 4 or y > 123:
            return rgb(0.3, 0.3, 0.33)
        if (y - 4) % 30 < 3:
            return rgb(0.25, 0.22, 0.2)          # the iron bands
        if 50 <= x <= 56 and 60 <= y <= 70:
            return rgb(0.85, 0.75, 0.25)         # the ring
        k = 0.45 + 0.05 * ((x // 8) & 1)
        return rgb(k * 0.9, k * 0.6, k * 0.3)
    return tex(64, 128, f)


def t_bars():
    def f(x, y):
        if x % 16 in (7, 8) or y % 32 in (15, 16):
            k = 0.5 if x % 16 == 7 or y % 32 == 15 else 0.3
            return rgb(k, k, k * 1.1)
        return SEE
    return tex(64, 64, f)


def t_step():
    # 64 x 16: a riser a quarter of a unit tall
    def f(x, y):
        k = 0.6 if y < 3 else 0.42
        return rgb(k * 0.9, k * 0.85, k * 0.8)
    return tex(64, 16, f)


def t_grass():
    n = noise(14)
    def f(x, y):
        k = 0.4 + 0.25 * n()
        return rgb(0.25 * k, 0.75 * k, 0.2 * k)
    return tex(64, 64, f)


def t_flag():
    n = noise(15)
    def f(x, y):
        if x % 32 == 0 or y % 32 == 0:
            return rgb(0.18, 0.17, 0.16)
        k = 0.42 + 0.06 * (((x // 32) + 2 * (y // 32)) % 3) + 0.04 * n()
        return rgb(k, k * 0.95, k * 0.88)
    return tex(64, 64, f)


def t_water():
    def f(x, y):
        k = 0.5 + 0.18 * math.sin(x * 0.3 + math.sin(y * 0.2) * 2) * math.cos(y * 0.25)
        return rgb(0.15 * k, 0.4 * k, 0.9 * k)
    return tex(64, 64, f)


def t_beams():
    def f(x, y):
        if x % 32 < 8:
            return rgb(0.35, 0.22, 0.12)
        return rgb(0.22, 0.2, 0.2) if y % 16 else rgb(0.16, 0.15, 0.15)
    return tex(64, 64, f)


def t_planks():
    n = noise(16)
    def f(x, y):
        k = 0.48 + 0.05 * n() + 0.05 * ((x // 16) & 1)
        if x % 16 == 0 or (y + (x // 16) * 23) % 64 == 0:
            k = 0.22
        return rgb(k * 0.9, k * 0.62, k * 0.35)
    return tex(64, 64, f)


def t_sky():
    # 256 x 256, the whole dome: row y is (256 - y) / 256 of the way from the horizon (the
    # bottom row) to straight up (the top). Hills low down, clouds, deep blue overhead
    n = noise(17)
    H = 256
    hill = [H - 10 - 7 * math.sin(x * 2 * math.pi / 256 * 2) - 4 * math.sin(x * 2 * math.pi / 256 * 7 + 1)
            for x in range(256)]
    cl = [[0.0] * 256 for _ in range(H)]
    for _ in range(70):
        cy = 90 + n() * 150                     # (between about 10 and 55 degrees up)
        cx, r = n() * 256, n() * 14 + 8
        ry = r * (0.25 + 0.6 * (H - cy) / H)    # (flatter toward the horizon)
        for y in range(max(0, int(cy - ry)), min(H, int(cy + ry) + 1)):
            for dxi in range(-int(r), int(r) + 1):
                v = 1 - (dxi * dxi) / (r * r) - ((y - cy) / ry) ** 2
                if v > 0:
                    x = int(cx + dxi) % 256
                    cl[y][x] = min(1, cl[y][x] + v * 0.7)
    def f(x, y):
        if y > hill[x]:
            k = 0.3 + 0.12 * ((y - hill[x]) / 10)
            return rgb(0.2 * k, 0.45 * k, 0.25 * k)
        t = y / H                               # 0 overhead, 1 at the horizon
        r, g, b = 0.12 + 0.55 * t, 0.25 + 0.55 * t, 0.7 + 0.25 * t
        c = cl[y][x]
        return rgb(r + (1 - r) * c, g + (1 - g) * c, b + (1 - b) * c * 0.5)
    return tex(256, H, f)


def sprite(fn):
    return tex(64, 64, lambda x, y: (lambda c: SEE if c is None else rgb(*c))(fn(x + 0.5, y + 0.5)))


def s_lamp(x, y):
    if abs(x - 32) < 1.2 and y < 20:
        return (0.5, 0.5, 0.5)
    if 20 <= y < 34:
        w = 6 + (y - 20) * 1.1
        if abs(x - 32) < w:
            k = 0.55 + 0.3 * (1 - abs(x - 32) / w)
            return (k, k * 0.9, k * 0.4)
    if 34 <= y < 42 and (x - 32) ** 2 / 100 + (y - 34) ** 2 / 50 < 1:
        return (1.0, 1.0, 0.75)
    return None


def s_barrel(x, y):
    if y < 14 or abs(x - 32) > 18:
        return None
    k = 1 - ((x - 32) / 18) ** 2
    k = 0.35 + 0.5 * math.sqrt(max(0, k))
    if y < 18:
        return (k * 0.5, k * 0.5, k * 0.45)
    if (y - 14) % 16 < 3:
        return (k * 0.55, k * 0.55, k * 0.6)
    return (k * 0.55, k * 0.35, k * 0.2)


def s_tree(x, y):
    if y > 44 and abs(x - 32) < 3 + (y - 44) * 0.1:
        return (0.35, 0.22, 0.1)
    d = ((x - 32) / 26) ** 2 + ((y - 24) / 22) ** 2
    if d < 1:
        k = 0.45 + 0.35 * (1 - d) + 0.12 * math.sin(x * 1.7) * math.cos(y * 1.3)
        return (0.2 * k, 0.6 * k, 0.15 * k)
    return None


textures = [
    ('T_STONE', t_stone()), ('T_BRICK', t_brick()), ('T_WOOD', t_wood()), ('T_DOOR', t_door()),
    ('T_BARS', t_bars()), ('T_STEP', t_step()), ('T_GRASS', t_grass()), ('T_FLAG', t_flag()),
    ('T_WATER', t_water()), ('T_BEAMS', t_beams()), ('T_PLANKS', t_planks()), ('T_SKY', t_sky()),
    ('T_LAMP', sprite(s_lamp)), ('T_BARREL', sprite(s_barrel)), ('T_TREE', sprite(s_tree)),
]
TX = {n: i for i, (n, _) in enumerate(textures)}

# ---- the level ---------------------------------------------------------------------------
# One world unit is 64 texels. The player is 0.875 tall, the eyes at 0.65, and climbs
# steps of up to 0.375.

def sec(floor, ceil, ftex, ctex, light, wall, outer, holes=(), upper=None, lower=None):
    s = {'floor': floor, 'ceil': ceil, 'ftex': TX[ftex], 'ctex': NOTEX if ctex is None else TX[ctex],
         'light': light, 'wall': TX[wall], 'outer': outer, 'holes': list(holes)}
    if upper:
        s['upper'] = TX[upper]
    if lower:
        s['lower'] = TX[lower]
    return s


DOOR_OPEN = 2               # the door's ceiling when it's open (shut: 0)
names = []
sectors = []


def add(name, s):
    names.append(name)
    sectors.append(s)


pool = [(3, 3), (5, 3), (5, 5), (3, 5)]
plinth = [(3.75, 3.75), (4.25, 3.75), (4.25, 4.25), (3.75, 4.25)]
add('S_COURT', sec(0, 4, 'T_GRASS', None, 230, 'T_STONE', [(0, 0), (8, 0), (8, 8), (0, 8)], [pool]))
add('S_POOL', sec(-0.375, 4, 'T_WATER', None, 220, 'T_STONE', pool, [plinth]))
add('S_PLINTH', sec(0.5, 4, 'T_STONE', None, 220, 'T_STONE', plinth))
# the arcade: the hall's south side goes round two pillars (solid walls, seen from the
# court too)
add('S_HALL', sec(0, 2.5, 'T_FLAG', 'T_BEAMS', 180, 'T_STONE',
                  [(0, 8), (2.5, 8), (2.5, 8.5), (3, 8.5), (3, 8), (5, 8), (5, 8.5), (5.5, 8.5), (5.5, 8),
                   (8, 8), (8, 11), (0, 11)]))
# the doorway through the wall between the hall and the stairs: a lintel each side (2
# high), the door between them (its ceiling 0 when shut, DOOR_OPEN when open)
add('S_DOOR', sec(0, 0, 'T_FLAG', 'T_STONE', 180, 'T_STONE', [(8.125, 9.25), (8.375, 9.25), (8.375, 10.25), (8.125, 10.25)]))
add('S_LINTEL1', sec(0, 2, 'T_FLAG', 'T_STONE', 180, 'T_STONE', [(8, 9.25), (8.125, 9.25), (8.125, 10.25), (8, 10.25)]))
add('S_LINTEL2', sec(0, 2, 'T_FLAG', 'T_STONE', 160, 'T_STONE', [(8.375, 9.25), (8.5, 9.25), (8.5, 10.25), (8.375, 10.25)]))
add('S_STAIR0', sec(0, 2.5, 'T_PLANKS', 'T_BEAMS', 160, 'T_BRICK', [(8.5, 8), (9, 8), (9, 12), (8.5, 12)],
                    lower='T_STEP'))
add('S_STAIR1', sec(0.25, 2.75, 'T_PLANKS', 'T_BEAMS', 165, 'T_BRICK', [(9, 8), (9.5, 8), (9.5, 12), (9, 12)],
                    lower='T_STEP'))
add('S_STAIR2', sec(0.5, 3, 'T_PLANKS', 'T_BEAMS', 170, 'T_BRICK', [(9.5, 8), (10, 8), (10, 12), (9.5, 12)],
                    lower='T_STEP'))
add('S_STAIR3', sec(0.75, 3.25, 'T_PLANKS', 'T_BEAMS', 175, 'T_BRICK', [(10, 8), (10.5, 8), (10.5, 12), (10, 12)],
                    lower='T_STEP'))
add('S_LANDING', sec(1, 3.5, 'T_PLANKS', 'T_BEAMS', 190, 'T_BRICK', [(10.5, 8), (12, 8), (12, 12), (10.5, 12)]))
add('S_GALLERY', sec(1, 3.5, 'T_PLANKS', 'T_BEAMS', 200, 'T_WOOD',
                     [(8.25, 4), (12, 4), (12, 8), (10.5, 8), (10.5, 7.75), (8.25, 7.75)]))
add('S_WINDOW', sec(1.5, 2.75, 'T_STONE', 'T_STONE', 210, 'T_STONE', [(8, 5), (8.25, 5), (8.25, 7), (8, 7)]))
SI = {n: i for i, n in enumerate(names)}

sides = [
    # the door, seen from the hall and from the stairs
    [SI['S_LINTEL1'], (8.125, 9.25), (8.125, 10.25), {'upper': TX['T_DOOR']}],
    [SI['S_LINTEL2'], (8.375, 9.25), (8.375, 10.25), {'upper': TX['T_DOOR']}],
    # the barred window between the court and the gallery: bars, impassable
    [SI['S_COURT'], (8, 5), (8, 7), {'mid': TX['T_BARS'], 'flags': 8}],
    [SI['S_WINDOW'], (8, 5), (8, 7), {'mid': TX['T_BARS'], 'flags': 8}],
]
level = {'sectors': sectors, 'sides': sides}
tables, counts = bspbuild.build(level)

START = (1.5, 1.5, 8192)    # x, y, yaw: in the court's corner, looking to the fountain
start_sector = bspbuild.point_sector(level, START[0], START[1])
assert start_sector == SI['S_COURT']

# world sprites: x, y, z (the floor under it), width, height, texture
sprites = [
    (1.5, 9.5, 1.55, 0.5, 0.5, 'T_LAMP'), (6.5, 9.5, 1.55, 0.5, 0.5, 'T_LAMP'),
    (8.8, 11.5, 0, 0.55, 0.55, 'T_BARREL'), (11.5, 11.5, 1, 0.55, 0.55, 'T_BARREL'),
    (11.4, 4.6, 1, 0.55, 0.55, 'T_BARREL'), (11.5, 7.0, 2.3, 0.5, 0.5, 'T_LAMP'),
    (0.8, 0.8, 0, 1.4, 1.6, 'T_TREE'), (7.2, 0.8, 0, 1.4, 1.6, 'T_TREE'), (0.8, 7.0, 0, 1.4, 1.6, 'T_TREE'),
]
NPART = 32                  # the fountain's drops

# ---- the layout of sector3dgfx.bin ----------------------------------------------------

VIEW_W, VIEW_H = 480, 240
out = bytearray()
sym = {}


def place(name, data, align=2):
    while len(out) % align:
        out.append(0)
    sym[name] = DATA + len(out)
    out.extend(data)


def fx(v):
    return int(round(v * 65536)) & 0xffffffff


place('TEXTAB', bytes(12 * len(textures)))
for i, (n, (w, h, px)) in enumerate(textures):
    addr = DATA + len(out)
    struct.pack_into('<IBBBBI', out, sym['TEXTAB'] - DATA + i * 12, addr, w.bit_length() - 1,
                     h.bit_length() - 1, 0, 1, 0)
    out.extend(struct.pack('<%dH' % len(px), *px))
for n in ('SECTORS', 'SEGS', 'NODES', 'SUBSECTORS', 'LINES'):
    place(n, tables[n], 4)
place('MOVERES', bytes(18), 4)


def cmd(code, flags, params):
    body = bytes(params)
    if (len(body) + 4) & 1:
        body += b'\0'
    return struct.pack('<BBH', code, flags, len(body) + 4) + body


def make_list(name, items):
    lst = bytearray()
    offs = {}
    for n, c in items:
        offs[n] = len(lst)
        lst.extend(c)
    place(name, lst, 4)
    for n in offs:
        sym[n] = sym[name] + offs[n]


EYE = 0.65
sectors_cmd = cmd(31, 0, struct.pack('<IHH', sym['SECTORS'], counts['NSECTORS'], SCALE))
# the frame list: the settings and FRAMEBEGIN. Then the program walks the tree, running
# SEGLIST for each subsector, nearest first, until IO_G3_FULL; then POSTLIST
make_list('FRAMELIST', [
    ('L_TARGET', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, 0, VIEW_W, VIEW_H))),
    ('L_DEPTH', cmd(2, 0, struct.pack('<IBB', DEPTHBUF, 1, 0))),
    ('L_CAMERA', cmd(3, 0, struct.pack('<IIIhhhIhhI', fx(START[0]), fx(START[1]), fx(EYE), START[2], 0, 0,
                                         fx(VIEW_W / 2), VIEW_W // 2, VIEW_H // 2, fx(0.05)))),
    ('L_TEXTURES', cmd(4, 0, struct.pack('<IH', sym['TEXTAB'], len(textures)))),
    ('L_LIGHT', cmd(5, 0, struct.pack('<BBHII', 1, 0, 0x000, fx(9), 0))),
    ('L_SECTORS', sectors_cmd),
    ('L_SKY', cmd(33, 0, struct.pack('<HH', TX['T_SKY'], 4))),
    ('L_FRAMEBEGIN', cmd(30, 0, b'')),
    ('L_END', cmd(0, 0, b'')),
])
make_list('SEGLIST', [
    ('L_SEGS', cmd(32, 0, struct.pack('<IHH', sym['SEGS'], 0, 0))),
    ('L_SEGEND', cmd(0, 0, b'')),
])
spr = struct.pack('<H', len(sprites))
for (x, y, z, w, h, t) in sprites:
    spr += struct.pack('<IIIIIHhhhhBB', fx(x), fx(y), fx(z), fx(w), fx(h), TX[t], 0, 0, 64, 64, 255, 5)
# the drops start under the pool's floor, where the depth buffer hides them: the program
# throws them up from the fountain one at a time
parts = b''.join(struct.pack('<IIIHH', fx(4), fx(4), fx(-2), 0x37c, 8) for _ in range(NPART))
make_list('POSTLIST', [
    ('L_SPRITES', cmd(12, 0x80, spr)),
    ('L_PARTICLES', cmd(13, 0x11, struct.pack('<H', NPART) + parts)),
    ('L_TARGETBAR', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, VIEW_H, VIEW_W, 272))),
    ('L_CLEARBAR', cmd(6, 1, struct.pack('<H', 0x123))),
    ('L_POSTEND', cmd(0, 0, b'')),
])
# the move list: SECTORMOVE through every wall (the program fills in where from and how far)
make_list('MOVELIST', [
    ('M_SECTORS', sectors_cmd),
    ('M_MOVE', cmd(34, 0, struct.pack('<IIIIIIIIHHII', 0, 0, 0, 0, 0, fx(0.25), fx(0.875), fx(0.375),
                                      0, counts['NLINES'], sym['LINES'], sym['MOVERES']))),
    ('M_END', cmd(0, 0, b'')),
])

sym['DEPTHBUF'] = DEPTHBUF
sym['PARTS'] = sym['L_PARTICLES'] + 6
sym['NPART'] = NPART
sym['EYE'] = fx(EYE)
sym['DOOR_OPEN'] = fx(DOOR_OPEN)
sym['START_SECTOR'] = start_sector
sym['DATAEND'] = DATA + len(out)
sym.update(counts)
for n, i in SI.items():
    sym[n] = i
for n, i in TX.items():
    sym[n] = i

outdir = sys.argv[1] if len(sys.argv) > 1 else '.'
open(outdir + '/sector3dgfx.bin', 'wb').write(out)
names_sorted = sorted(sym, key=lambda k: (sym[k], k))
with open(outdir + '/sector3dgfx.i', 'w') as f:
    f.write('; sector3dgfx.i - made by sector3dgen.py: where things are in sector3dgfx.bin (at $%X)\n' % DATA)
    for k in names_sorted:
        f.write('%-16s equ\t$%X\n' % (k, sym[k]))
with open(outdir + '/sector3dgfx.a', 'w') as f:
    f.write('; sector3dgfx.a - made by sector3dgen.py: where things are in sector3dgfx.bin (at $%X)\n' % DATA)
    for k in names_sorted:
        f.write('%-16s = $%X\n' % (k, sym[k]))
print('sector3dgen: %d bytes, $%X-$%X, %d textures, %d sectors, %d segs, %d nodes, %d subsectors, %d lines' %
      (len(out), DATA, DATA + len(out) - 1, len(textures), counts['NSECTORS'], counts['NSEGS'],
       counts['NNODES'], counts['NSUBSECTORS'], counts['NLINES']))
