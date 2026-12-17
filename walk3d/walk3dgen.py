#!/usr/bin/env python3
# Walk3D's data (docs/3d.md): the textures, the map, the wall types and the command lists
# for the 3D hardware, built once for both versions of the demo. Writes walk3dgfx.bin (it
# is loaded at DATA, $30000: every address in it is absolute) and where things are in it,
# walk3dgfx.i (vasm, 68000) and walk3dgfx.a (ACME, 65816).
#
# usage: walk3dgen.py outdir

import math, random, struct, sys

DATA = 0x30000
TEX = 64                    # every texture is 64 x 64, 16 bit ($0RGB, bit 15 see-through)
SEE = 0x8000


def rgb(r, g, b):
    c = lambda v: max(0, min(15, int(round(v * 15))))
    return (c(r) << 8) | (c(g) << 4) | c(b)


def darker(px, f=0.62):
    out = []
    for c in px:
        if c & SEE:
            out.append(c)
            continue
        r, g, b = (c >> 8) & 15, (c >> 4) & 15, c & 15
        out.append((int(r * f) << 8) | (int(g * f) << 4) | int(b * f))
    return out


# ---- textures ------------------------------------------------------------------------

def t_brick(seed, base, mortar):
    rnd = random.Random(seed)
    px = []
    tint = {}
    for y in range(TEX):
        row = y // 16
        for x in range(TEX):
            xo = 16 if row & 1 else 0
            bx = (x + xo) // 32
            if y % 16 == 0 or (x + xo) % 32 == 0:
                px.append(rgb(*mortar))
                continue
            k = tint.setdefault((row, bx & 1), 0.8 + 0.3 * rnd.random())
            n = 0.9 + 0.15 * rnd.random()
            px.append(rgb(*(v * k * n for v in base)))
    return px


def t_stone(seed):
    rnd = random.Random(seed)
    px = []
    for y in range(TEX):
        for x in range(TEX):
            bx, by = x // 16, (y + (8 if (x // 16) & 1 else 0)) // 16
            edge = (x % 16 in (0, 15)) or ((y + (8 if (x // 16) & 1 else 0)) % 16 in (0, 15))
            k = 0.45 + 0.1 * ((bx * 7 + by * 3) % 4) + 0.08 * rnd.random()
            if edge:
                k *= 0.6
            px.append(rgb(k * 0.85, k * 0.9, k))
    return px


def t_wood(seed):
    rnd = random.Random(seed)
    px = []
    for y in range(TEX):
        for x in range(TEX):
            plank = x // 16
            g = math.sin((y + plank * 13) * 0.35 + math.sin(x * 0.4) * 1.5) * 0.08
            k = 0.55 + g + 0.05 * rnd.random() + 0.04 * (plank & 1)
            if x % 16 == 0:
                k = 0.3
            px.append(rgb(k * 0.95, k * 0.6, k * 0.3))
    return px


def t_door():
    px = []
    for y in range(TEX):
        for x in range(TEX):
            if x < 3 or x > 60 or y < 3 or y > 60:
                c = (0.35, 0.35, 0.4)
            elif 26 <= x <= 37 and 28 <= y <= 36:
                c = (0.8, 0.7, 0.2)         # the handle plate
            elif (x - 4) % 14 == 0:
                c = (0.25, 0.25, 0.3)
            else:
                k = 0.5 + 0.05 * ((y // 4) & 1)
                c = (k * 0.7, k * 0.75, k * 0.85)
            px.append(rgb(*c))
    return px


def t_frame():
    px = []
    for y in range(TEX):
        for x in range(TEX):
            k = 0.45 if x % 32 < 4 else 0.62
            if y % 16 == 0:
                k *= 0.8
            px.append(rgb(k * 0.8, k * 0.8, k * 0.85))
    return px


def t_floor(seed):
    rnd = random.Random(seed)
    px = []
    for y in range(TEX):
        for x in range(TEX):
            tile = ((x // 32) + (y // 32)) & 1
            k = (0.34 if tile else 0.42) + 0.04 * rnd.random()
            if x % 32 == 0 or y % 32 == 0:
                k = 0.22
            px.append(rgb(k, k * 0.95, k * 0.85))
    return px


def t_ceiling(seed):
    rnd = random.Random(seed)
    px = []
    for y in range(TEX):
        for x in range(TEX):
            k = 0.2 + 0.03 * rnd.random()
            if x % 16 == 0 or y % 16 == 0:
                k = 0.13
            px.append(rgb(k * 0.8, k * 0.85, k))
    return px


def sprite(fn):
    px = []
    for y in range(TEX):
        for x in range(TEX):
            c = fn(x + 0.5, y + 0.5)
            px.append(SEE if c is None else rgb(*c))
    return px


def s_lamp(x, y):
    # a hanging lamp: the chain, the shade, the glow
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
        return (k * 0.5, k * 0.5, k * 0.45)          # the lid
    if (y - 14) % 16 < 3:
        return (k * 0.55, k * 0.55, k * 0.6)        # the hoops
    return (k * 0.25, k * 0.55, k * 0.3)


def s_pillar(x, y):
    if abs(x - 32) > 11 and not (y > 56 and abs(x - 32) < 16) and not (y < 6 and abs(x - 32) < 16):
        return None
    k = 0.4 + 0.45 * math.cos((x - 32) / 16 * 1.4)
    return (k, k * 0.95, k * 0.85)


textures = [
    ('T_BRICK', t_brick(1, (0.62, 0.27, 0.18), (0.55, 0.53, 0.5))),
    ('T_BRICKD', None),
    ('T_STONE', t_stone(2)),
    ('T_STONED', None),
    ('T_WOOD', t_wood(3)),
    ('T_WOODD', None),
    ('T_DOOR', t_door()),
    ('T_FRAME', t_frame()),
    ('T_FLOOR', t_floor(4)),
    ('T_CEIL', t_ceiling(5)),
    ('T_LAMP', sprite(s_lamp)),
    ('T_BARREL', sprite(s_barrel)),
    ('T_PILLAR', sprite(s_pillar)),
]
for i, (n, px) in enumerate(textures):
    if px is None:
        textures[i] = (n, darker(textures[i - 1][1]))

# ---- the map ---------------------------------------------------------------------------
# # brick, S stone, W wood, - door (east to west), | door (north to south), P a push
# wall (stone that moves when pushed), . floor; L lamp, B barrel, C pillar (sprites on
# floor cells); @ where the walk starts. The first line is the north edge (y = 23)

MAP = [
    "########################",
    "#......#.....WWWWWWWWWWW",
    "#..L...#..B..W.........W",
    "#......|.....W..C...C..W",
    "#......#.....W.........W",
    "##-#####..L..W....L....W",
    "#......#.....W.........W",
    "#......#.....W..C...C..W",
    "#..B...#######.........W",
    "#......SSSSSSSWWWW-WWWWW",
    "#..L...S.....S.........S",
    "#......S..L..|....L....S",
    "#......S.....S.........S",
    "##-#####.....SSSSSSPSSSS",
    "#.......B....S....S....S",
    "#.......C....S.L..S....S",
    "#............|....|..B.S",
    "#.......C....S....S....S",
    "#.@..........S.B..S..L.S",
    "#...L........SSSSSS....S",
    "#......................S",
    "#..B.....L.......C.....S",
    "#......................S",
    "SSSSSSSSSSSSSSSSSSSSSSSS",
]
W = H = 24
assert len(MAP) == H and all(len(r) == W for r in MAP)

WALLTYPES = {           # char: (type, ns texture, ew texture, flags, light, frame)
    '#': (1, 'T_BRICK', 'T_BRICKD', 0, 255, 0),
    'S': (2, 'T_STONE', 'T_STONED', 0, 255, 0),
    'W': (3, 'T_WOOD', 'T_WOODD', 0, 255, 0),
    '-': (4, 'T_DOOR', 'T_DOOR', 3, 255, 'T_FRAME'),
    '|': (5, 'T_DOOR', 'T_DOOR', 1, 255, 'T_FRAME'),
}
# push walls: types 6-9 move +x, +y, -x, -y (the program picks the one away from the
# player when it's pushed); type 10 is one waiting to be pushed, the same picture
TX = {n: i for i, (n, _) in enumerate(textures)}
walltab = bytearray(256 * 8)


def wt(t, ns, ew, fl, light, frame):
    struct.pack_into('<HHBBH', walltab, t * 8, TX[ns], TX[ew], fl, light, TX[frame] if frame else 0)


for ch, (t, ns, ew, fl, light, frame) in WALLTYPES.items():
    wt(t, ns, ew, fl, light, frame)
for d in range(4):
    wt(6 + d, 'T_STONE', 'T_STONED', 4 | (d << 3), 255, 0)
wt(10, 'T_STONE', 'T_STONED', 0, 255, 0)
WALLTYPES['P'] = (10,)

grid = bytearray(W * H)
sprites = []
start = None
for row, line in enumerate(MAP):
    y = H - 1 - row
    for x, ch in enumerate(line):
        if ch in WALLTYPES:
            grid[y * W + x] = WALLTYPES[ch][0]
        elif ch == 'L':
            sprites.append((x + 0.5, y + 0.5, 0.52, 0.5, 0.48, 'T_LAMP'))
        elif ch == 'B':
            sprites.append((x + 0.5, y + 0.5, 0.0, 0.55, 0.55, 'T_BARREL'))
        elif ch == 'C':
            sprites.append((x + 0.5, y + 0.5, 0.0, 0.5, 1.0, 'T_PILLAR'))
        elif ch == '@':
            start = (x + 0.5, y + 0.5)

# ---- the layout of walk3dgfx.bin ------------------------------------------------------

VIEW_W, VIEW_H = 480, 240           # mode 6; the status bar below
out = bytearray()
sym = {}


def place(name, data, align=2):
    while len(out) % align:
        out.append(0)
    sym[name] = DATA + len(out)
    out.extend(data)


def fx(v):
    return int(round(v * 65536)) & 0xffffffff


# the texture table and the texels
texdata = bytearray()
textab = bytearray()
for n, px in textures:
    pass
place('TEXTAB', bytes(12 * len(textures)))
texbase = DATA + len(out)
for i, (n, px) in enumerate(textures):
    addr = DATA + len(out)
    struct.pack_into('<IBBBBI', out, sym['TEXTAB'] - DATA + i * 12, addr, 6, 6, 0, 1, 0)
    out.extend(struct.pack('<%dH' % len(px), *px))
place('WALLTAB', walltab)
place('MAP', grid)
place('SLIDE', bytes(W * H))
place('DEPTHBUF', bytes(VIEW_W * 4), 4)
place('HITS', bytes(VIEW_W * 12), 4)
place('MOVERES', bytes(12), 4)


def cmd(code, flags, params):
    body = bytes(params)
    if (len(body) + 4) & 1:
        body += b'\0'
    return struct.pack('<BBH', code, flags, len(body) + 4) + body


# the frame list: everything but the camera and the HUD text stays as built
lst = bytearray()


def add(name, c):
    sym[name] = len(lst)             # (an offset; made an address below)
    lst.extend(c)


add('L_TARGET', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, 0, VIEW_W, VIEW_H)))
add('L_DEPTH', cmd(2, 0, struct.pack('<IBB', sym['DEPTHBUF'], 0, 0)))
add('L_CAMERA', cmd(3, 0, struct.pack('<IIIhhhIhhI', fx(start[0]), fx(start[1]), fx(0.5), 16384, 0, 0,
                                         fx(VIEW_W / 2), VIEW_W // 2, VIEW_H // 2, fx(0.05))))
add('L_TEXTURES', cmd(4, 0, struct.pack('<IH', sym['TEXTAB'], len(textures))))
add('L_LIGHT', cmd(5, 0, struct.pack('<BBHII', 1, 0, 0x000, fx(11), 0)))
add('L_CLEARD', cmd(6, 2, struct.pack('<H', 0)))
add('L_RAYCAST', cmd(20, 0, struct.pack('<IBBHIIBBHHI', sym['MAP'], W, H, 0, sym['WALLTAB'], sym['SLIDE'],
                                          2, 0, TX['T_CEIL'], TX['T_FLOOR'], sym['HITS'])))
spr = struct.pack('<H', len(sprites))
for (x, y, z, w, h, t) in sprites:
    spr += struct.pack('<IIIIIHhhhhBB', fx(x), fx(y), fx(z), fx(w), fx(h), TX[t], 0, 0, TEX, TEX, 255, 5)
add('L_SPRITES', cmd(12, 0x80, spr))
add('L_TARGETBAR', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, VIEW_H, VIEW_W, 272)))
add('L_CLEARBAR', cmd(6, 1, struct.pack('<H', 0x123)))
add('L_END', cmd(0, 0, b''))
listbase = DATA + len(out) + (len(out) & 1)
place('FRAMELIST', lst)
for k in [k for k in sym if k.startswith('L_')]:
    sym[k] += sym['FRAMELIST']

# the move list: GRID, then GRIDMOVE (the program fills in where from and how far)
mv = bytearray()
sym['M_GRID'] = len(mv)
mv += cmd(19, 0, struct.pack('<IBBHII', sym['MAP'], W, H, 0, sym['WALLTAB'], sym['SLIDE']))
sym['M_MOVE'] = len(mv)
mv += cmd(22, 0, struct.pack('<IIIIII', 0, 0, 0, 0, fx(0.25), sym['MOVERES']))
mv += cmd(0, 0, b'')
place('MOVELIST', mv)
sym['M_GRID'] += sym['MOVELIST']
sym['M_MOVE'] += sym['MOVELIST']

sym['MAPW'] = W
sym['MAPH'] = H
sym['DATAEND'] = DATA + len(out)
sym['NSPRITES'] = len(sprites)

outdir = sys.argv[1] if len(sys.argv) > 1 else '.'
open(outdir + '/walk3dgfx.bin', 'wb').write(out)
names = sorted(sym, key=lambda k: sym[k])
with open(outdir + '/walk3dgfx.i', 'w') as f:
    f.write('; walk3dgfx.i - made by walk3dgen.py: where things are in walk3dgfx.bin (at $%X)\n' % DATA)
    for i, (n, _) in enumerate(textures):
        f.write('%-16s equ\t%d\n' % (n, i))
    for k in names:
        f.write('%-16s equ\t$%X\n' % (k, sym[k]))
with open(outdir + '/walk3dgfx.a', 'w') as f:
    f.write('; walk3dgfx.a - made by walk3dgen.py: where things are in walk3dgfx.bin (at $%X)\n' % DATA)
    for i, (n, _) in enumerate(textures):
        f.write('%-16s = %d\n' % (n, i))
    for k in names:
        f.write('%-16s = $%X\n' % (k, sym[k]))
print('walk3dgen: %d bytes, $%X-$%X, %d textures, %d sprites' % (len(out), DATA, DATA + len(out) - 1, len(textures), len(sprites)))
