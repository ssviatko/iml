#!/usr/bin/env python3
# Mesh3D's data (docs/mesh3d.md, docs/3d.md stage 3): a room built of textured triangles
# with baked light maps (shadows and all), a lift, a crystal model, the collision mesh and
# the command lists, for both versions of the demo. Writes mesh3dgfx.bin (loaded at DATA,
# $30000: every address in it is absolute) and where things are in it, mesh3dgfx.i (vasm,
# 68000) and mesh3dgfx.a (ACME, 65816). Needs numpy (for baking the light maps).
#
# usage: mesh3dgen.py outdir

import math, random, struct, sys
import numpy as np

DATA = 0x30000
DEPTHBUF = 0x100000         # the depth buffer, one entry per pixel (480 x 240 x 4 bytes)
SEE = 0x8000
TPU = 64                    # texels per world unit
LMD = 4                     # light map texels per world unit
LMW = 256                   # the light map atlas's width


def rgb(r, g, b):
    c = lambda v: max(0, min(15, int(round(v * 15))))
    return (c(r) << 8) | (c(g) << 4) | c(b)


def tex(w, h, fn):
    return (w, h, 0, [fn(x, y) for y in range(h) for x in range(w)])


def noise(seed):
    rnd = random.Random(seed)
    return lambda: rnd.random()


# ---- textures --------------------------------------------------------------------------

def t_wall():
    n = noise(21)
    def f(x, y):
        row = y // 16
        xo = 16 if row & 1 else 0
        if y % 16 == 0 or (x + xo) % 32 == 0:
            return rgb(0.35, 0.33, 0.3)
        k = 0.62 + 0.08 * ((((x + xo) // 32) * 3 + row) % 3) + 0.07 * n()
        return rgb(k * 0.85, k * 0.8, k * 0.72)
    return tex(64, 64, f)


def t_floor():
    n = noise(22)
    def f(x, y):
        if x % 32 == 0 or y % 32 == 0:
            return rgb(0.3, 0.28, 0.26)
        dark = ((x // 32) + (y // 32)) & 1
        k = (0.55 if dark else 0.72) + 0.05 * n()
        return rgb(k * 0.78, k * 0.62, k * 0.48)
    return tex(64, 64, f)


def t_ceiling():
    def f(x, y):
        if x % 32 < 6 or y % 32 < 6:
            return rgb(0.38, 0.25, 0.14)
        return rgb(0.5, 0.47, 0.44)
    return tex(64, 64, f)


def t_marble():
    n = noise(23)
    def f(x, y):
        v = math.sin(x * 0.15 + math.sin(y * 0.11) * 3 + n() * 0.4) * 0.5 + 0.5
        k = 0.65 + 0.3 * v
        return rgb(k * 0.95, k * 0.95, k)
    return tex(64, 64, f)


def t_metal():
    n = noise(24)
    def f(x, y):
        if (x % 16 in (3, 12)) and (y % 16 in (3, 12)):
            return rgb(0.85, 0.85, 0.8)          # rivets
        k = 0.6 + 0.06 * n() + (0.08 if (x // 4 + y // 4) & 1 else 0)
        return rgb(k * 0.8, k * 0.85, k * 0.9)
    return tex(64, 64, f)


def t_tile():
    n = noise(25)
    def f(x, y):
        if x % 16 == 0 or y % 16 == 0:
            return rgb(0.75, 0.78, 0.8)
        k = 0.55 + 0.08 * n()
        return rgb(0.2 * k, 0.55 * k, 0.75 * k)
    return tex(64, 64, f)


def t_water():
    def f(x, y):
        k = 0.6 + 0.25 * math.sin(x * 0.2 + math.sin(y * 0.3) * 2) * math.cos(y * 0.15 + x * 0.05)
        return rgb(0.2 * k, 0.5 * k, 0.95 * k)
    return tex(64, 64, f)


def t_crystal():
    def f(x, y):
        t = y / 64
        e = 0.15 if (x % 21 == 0) else 0
        return rgb(0.35 + 0.5 * t + e, 0.75 - 0.2 * t + e, 0.95 + e)
    return tex(64, 64, f)


def t_lamp():
    def f(x, y):
        d = math.hypot(x + 0.5 - 32, y + 0.5 - 32) / 30
        if d > 1:
            return SEE
        k = 1 - d * d
        return rgb(1.0 * k + 0.2, 0.9 * k + 0.1, 0.55 * k)
    return tex(64, 64, f)


textures = [
    ('T_WALL', t_wall()), ('T_FLOOR', t_floor()), ('T_CEIL', t_ceiling()), ('T_MARBLE', t_marble()),
    ('T_METAL', t_metal()), ('T_TILE', t_tile()), ('T_WATER', t_water()), ('T_CRYSTAL', t_crystal()),
    ('T_LAMP', t_lamp()),
]
TX = {n: i for i, (n, _) in enumerate(textures)}

# ---- the level: quads -------------------------------------------------------------------
# A quad is p0, e1, e2: its corners p0, p0 + e1, p0 + e1 + e2, p0 + e2, its front the way
# e1 x e2 points (counterclockwise seen from the front).

quads = []                  # dict(p0, e1, e2, tex, light (flat, when no light map), lm, kind)


def quad(p0, e1, e2, t, kind='level', lm=True, light=255):
    quads.append({'p0': np.array(p0, float), 'e1': np.array(e1, float), 'e2': np.array(e2, float),
                  'tex': TX[t], 'kind': kind, 'lm': lm, 'light': light})


def face(axis, sign, c, r1, r2, t, **k):
    # the rectangle at coordinate C on AXIS (0 x, 1 y, 2 z), facing SIGN, spanning R1 on
    # the next axis round and R2 on the one after
    a1, a2 = (axis + 1) % 3, (axis + 2) % 3
    p0 = [0, 0, 0]
    p0[axis] = c
    p0[a1] = r1[0]
    p0[a2] = r2[0]
    e1 = [0, 0, 0]
    e2 = [0, 0, 0]
    e1[a1] = r1[1] - r1[0]
    e2[a2] = r2[1] - r2[0]
    if sign < 0:
        e1, e2 = e2, e1
    quad(p0, e1, e2, t, **k)


def box(x0, x1, y0, y1, z0, z1, t, faces='+x -x +y -y +z -z', **k):
    # a solid box, its faces outward (only those listed)
    f = faces.split()
    if '+x' in f: face(0, 1, x1, (y0, y1), (z0, z1), t, **k)
    if '-x' in f: face(0, -1, x0, (y0, y1), (z0, z1), t, **k)
    if '+y' in f: face(1, 1, y1, (z0, z1), (x0, x1), t, **k)
    if '-y' in f: face(1, -1, y0, (z0, z1), (x0, x1), t, **k)
    if '+z' in f: face(2, 1, z1, (x0, x1), (y0, y1), t, **k)
    if '-z' in f: face(2, -1, z0, (x0, x1), (y0, y1), t, **k)


ROOM, HIGH = 16, 5
POOL = (2, 6, 6, 10)        # x0, x1, y0, y1
POOLZ, WATERZ = -1.75, -0.3
# the room, its faces inward
for (x0, x1, y0, y1) in [(0, 16, 0, 6), (0, 10, 10, 16), (0, 2, 6, 10), (6, 16, 6, 10)]:
    face(2, 1, 0, (x0, x1), (y0, y1), 'T_FLOOR')    # the floor round the pool (none under the platform)
face(2, -1, HIGH, (0, ROOM), (0, ROOM), 'T_CEIL')
face(0, 1, 0, (0, ROOM), (0, HIGH), 'T_WALL')
face(0, -1, ROOM, (0, ROOM), (0, HIGH), 'T_WALL')
face(1, 1, 0, (0, HIGH), (0, ROOM), 'T_WALL')
face(1, -1, ROOM, (0, HIGH), (0, ROOM), 'T_WALL')
# the pool: its walls inward, its floor
px0, px1, py0, py1 = POOL
face(0, 1, px0, (py0, py1), (POOLZ, 0), 'T_TILE')
face(0, -1, px1, (py0, py1), (POOLZ, 0), 'T_TILE')
face(1, 1, py0, (POOLZ, 0), (px0, px1), 'T_TILE')
face(1, -1, py1, (POOLZ, 0), (px0, px1), 'T_TILE')
face(2, 1, POOLZ, (px0, px1), (py0, py1), 'T_TILE')
# pillars, the crystal's pedestal
for (cx, cy) in [(4, 4), (4, 12), (11, 3.5)]:
    box(cx - 0.3, cx + 0.3, cy - 0.3, cy + 0.3, 0, HIGH, 'T_MARBLE', '+x -x +y -y')
box(7.5, 8.5, 7.5, 8.5, 0, 0.8, 'T_MARBLE', '+x -x +y -y +z')
# the platform in the north east corner (1.5 up), its ramp from the west, its steps from
# the south
box(10, 16, 10, 16, 0, 1.5, 'T_METAL', '-x -y +z')
quad((6, 12, 0), (4, 0, 1.5), (0, 2, 0), 'T_METAL')                 # the ramp
ramp_sides = [((6, 12, 0), (10, 12, 0), (10, 12, 1.5)), ((6, 14, 0), (10, 14, 1.5), (10, 14, 0))]
prev = 0
for k, (y0, h) in enumerate([(7, 0.375), (8, 0.75), (9, 1.125)]):
    face(2, 1, h, (12, 14), (y0, y0 + 1), 'T_METAL')                  # the tread
    face(1, -1, y0, (prev, h), (12, 14), 'T_METAL')                   # the riser
    face(0, -1, 12, (y0, y0 + 1), (0, h), 'T_METAL')
    face(0, 1, 14, (y0, y0 + 1), (0, h), 'T_METAL')
    prev = h
# the ledge along the east wall, 3 up, which the lift goes to
box(14, 16, 4, 9.5, 2.75, 3, 'T_METAL', '-x +y -y +z -z')
# the water: translucent, both sides, and in the collision mesh as a surface that doesn't
# block (surface byte $81)
face(2, 1, WATERZ, (px0, px1), (py0, py1), 'T_WATER', kind='water', lm=False, light=255)
# the lift: a slab 2 x 2, its top at z 0 in its own coordinates; the program moves it
# between 0 and 3 with its matrix (at x 14, y 2)
LIFT = (14, 2)
nlevel_quads = len(quads)
box(0, 2, 0, 2, -0.25, 0, 'T_METAL', kind='lift', lm=False, light=200)

# the point lights: position, strength, reach
lights = [((8, 8, 4.2), 1.0, 7.0), ((13, 13, 4.3), 0.8, 5.5), ((2.5, 2.5, 3.8), 0.7, 5.0), ((15, 6.7, 4.5), 0.5, 3.5)]
AMBIENT = 0.24

# ---- the light maps --------------------------------------------------------------------

def uv_of(q, p):
    # the texture's u, v (texels) at point P of quad Q: planar along its main axis, so
    # textures line up from face to face
    n = np.cross(q['e1'], q['e2'])
    ax = int(np.argmax(np.abs(n)))
    s = 1 if n[ax] > 0 else -1
    x, y, z = p
    if ax == 2:
        return x * TPU, -y * TPU
    if ax == 0:
        return s * y * TPU, -z * TPU
    return -s * x * TPU, -z * TPU


# lay the light map rectangles out in the atlas, in shelves
lmq = [q for q in quads if q['lm']]
for q in lmq:
    l1, l2 = np.linalg.norm(q['e1']), np.linalg.norm(q['e2'])
    q['lw'] = int(math.ceil(l1 * LMD)) + 2
    q['lh'] = int(math.ceil(l2 * LMD)) + 2
order = sorted(lmq, key=lambda q: -q['lh'])
x = y = shelf = 0
for q in order:
    if q['lw'] > LMW:
        raise SystemExit('light map too wide')
    if x + q['lw'] > LMW:
        x = 0
        y += shelf
        shelf = 0
    q['lx'], q['ly'] = x, y
    x += q['lw']
    shelf = max(shelf, q['lh'])
lmh = 1
while lmh < y + shelf:
    lmh *= 2
atlas = np.zeros((lmh, LMW), np.uint8)

# the occluders: every level triangle (not the water, not the lift)
occ = []
for q in quads[:nlevel_quads]:
    if q['kind'] != 'level':
        continue
    a, b, c, d = q['p0'], q['p0'] + q['e1'], q['p0'] + q['e1'] + q['e2'], q['p0'] + q['e2']
    occ += [(a, b, c), (a, c, d)]
for t in ramp_sides:
    occ.append(tuple(np.array(v, float) for v in t))
occ = np.array(occ)                         # (n, 3, 3)

# every light map texel's point and normal
pts, nrm, where = [], [], []
for q in lmq:
    l1, l2 = np.linalg.norm(q['e1']), np.linalg.norm(q['e2'])
    u1, u2 = q['e1'] / l1, q['e2'] / l2
    n = np.cross(u1, u2)
    for j in range(q['lh']):
        t = min(max((j - 1 + 0.5) / LMD, 0.02), l2 - 0.02)
        for i in range(q['lw']):
            s = min(max((i - 1 + 0.5) / LMD, 0.02), l1 - 0.02)
            pts.append(q['p0'] + u1 * s + u2 * t + n * 0.02)
            nrm.append(n)
            where.append((q['ly'] + j, q['lx'] + i))
pts, nrm = np.array(pts), np.array(nrm)
light = np.full(len(pts), AMBIENT)
for (lp, strength, reach) in lights:
    lp = np.array(lp, float)
    dv = lp - pts
    dist = np.linalg.norm(dv, axis=1)
    dirs = dv / dist[:, None]
    lam = np.maximum(0, np.sum(dirs * nrm, axis=1))
    lit = lam > 0
    # shadows: does the segment to the light cross a triangle? (Moller-Trumbore)
    blocked = np.zeros(len(pts), bool)
    for (a, b, c) in occ:
        e1, e2 = b - a, c - a
        h = np.cross(dv, e2)
        det = h @ e1
        ok = np.abs(det) > 1e-9
        inv = np.where(ok, 1 / np.where(ok, det, 1), 0)
        sv = pts - a
        u = np.sum(sv * h, axis=1) * inv
        qv = np.cross(sv, e1)
        v = np.sum(dv * qv, axis=1) * inv
        tt = (qv @ e2) * inv
        blocked |= ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (tt > 1e-4) & (tt < 1 - 1e-4)
    fall = 1 / (1 + (dist / reach) ** 2)
    light += np.where(lit & ~blocked, strength * lam * fall, 0)
vals = np.clip(light * 255, 0, 255).astype(np.uint8)
for (r, c), v in zip(where, vals):
    atlas[r, c] = v
LMTEX = len(textures)
textures.append(('T_LIGHTMAP', (LMW, lmh, 2, atlas.flatten().tolist())))
TX['T_LIGHTMAP'] = LMTEX

# ---- the vertices and triangles ------------------------------------------------------------

def fx(v):
    return int(round(v * 65536)) & 0xffffffff


verts = []                  # (x, y, z): the level's, then the lift's (in its own coordinates)
lvl_tris, water_tris, lift_tris = [], [], []
coll = []                   # (a, b, c, surface)


def emit(q, out):
    base = len(verts)
    cs = [q['p0'], q['p0'] + q['e1'], q['p0'] + q['e1'] + q['e2'], q['p0'] + q['e2']]
    verts.extend(cs)
    l1, l2 = np.linalg.norm(q['e1']), np.linalg.norm(q['e2'])
    st = [(0, 0), (l1, 0), (l1, l2), (0, l2)]
    for (i, j, k) in [(0, 1, 2), (0, 2, 3)]:
        e = {'v': (base + i, base + j, base + k), 'tex': q['tex'], 'light': q['light'], 'lm': q['lm'],
             'uv': [uv_of(q, cs[m]) for m in (i, j, k)]}
        if q['kind'] == 'lift':
            e['uv'] = [(st[m][0] * TPU, st[m][1] * TPU) for m in (i, j, k)]
        if q['lm']:
            e['lmuv'] = [(q['lx'] + 1 + st[m][0] * LMD, q['ly'] + 1 + st[m][1] * LMD) for m in (i, j, k)]
        out.append(e)


for q in quads[:nlevel_quads]:
    emit(q, water_tris if q['kind'] == 'water' else lvl_tris)
for (a, b, c) in ramp_sides:
    base = len(verts)
    verts.extend([np.array(a, float), np.array(b, float), np.array(c, float)])
    q = {'e1': np.array(b, float) - a, 'e2': np.array(c, float) - a}
    lvl_tris.append({'v': (base, base + 1, base + 2), 'tex': TX['T_METAL'], 'light': 170, 'lm': False,
                     'uv': [uv_of(q, v) for v in (a, b, c)]})
nlevel_verts = len(verts)
for q in quads[nlevel_quads:]:
    emit(q, lift_tris)
nlift_verts = len(verts) - nlevel_verts
for t in lvl_tris:
    coll.append(t['v'] + (0,))
for t in water_tris:
    coll.append(t['v'] + (0x81,))
LIFT_FIRST = len(coll)
for t in lift_tris:
    coll.append(t['v'] + (0,))


def tribytes(t, vbase, flags, dflags):
    b = struct.pack('<HHHH', t['v'][0] - vbase, t['v'][1] - vbase, t['v'][2] - vbase, t['tex'])
    for (u, v) in t['uv']:
        b += struct.pack('<II', fx(u), fx(v))
    f = flags | (4 if t['lm'] else 0)
    b += struct.pack('<BBBB', dflags, f, t['light'], 0)
    if t['lm']:
        b += struct.pack('<HH', LMTEX, 0)
        for (u, v) in t['lmuv']:
            b += struct.pack('<II', fx(u), fx(v))
    return b


# the crystal: a six sided double pyramid, lit per vertex (Gouraud)
cry_v = [(0, 0, 0.55, 255)]
for i in range(6):
    a = i * math.pi / 3
    cry_v.append((0.3 * math.cos(a), 0.3 * math.sin(a), 0, 210 if i & 1 else 150))
cry_v.append((0, 0, -0.55, 90))
cry_t = []
for i in range(6):
    r0, r1 = 1 + i, 1 + (i + 1) % 6
    cry_t.append(((r0, r1, 0), [(0, 63), (63, 63), (32, 0)]))
    cry_t.append(((r1, r0, 7), [(63, 0), (0, 0), (32, 63)]))

# ---- the layout of mesh3dgfx.bin -------------------------------------------------------

VIEW_W, VIEW_H = 480, 240
out = bytearray()
sym = {}


def place(name, data, align=4):
    while len(out) % align:
        out.append(0)
    sym[name] = DATA + len(out)
    out.extend(data)


place('TEXTAB', bytes(12 * len(textures)))
for i, (n, (w, h, fmt, px)) in enumerate(textures):
    while len(out) % 4:
        out.append(0)
    addr = DATA + len(out)
    struct.pack_into('<IBBBBI', out, sym['TEXTAB'] - DATA + i * 12, addr, w.bit_length() - 1,
                     h.bit_length() - 1, fmt, 0 if fmt == 2 else 1, 0)
    if fmt == 2:
        out.extend(bytes(px))
    else:
        out.extend(struct.pack('<%dH' % len(px), *px))
place('VERTS', b''.join(struct.pack('<III', fx(v[0]), fx(v[1]), fx(v[2])) for v in verts))
place('CRYVERTS', b''.join(struct.pack('<IIIBBBB', fx(x), fx(y), fx(z), l, 0, 0, 0) for (x, y, z, l) in cry_v))
place('COLLTRIS', b''.join(struct.pack('<HHH', a, b, c) for (a, b, c, s) in coll))
place('COLLSURF', bytes(s for (a, b, c, s) in coll))
place('TRACERES', bytes(40))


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
    place(name, lst)
    for n in offs:
        sym[n] = sym[name] + offs[n]


def matrix(m):
    return struct.pack('<12I', *[fx(v) for v in m])


IDENT = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]
START = (2.0, 2.0, 0.45 + 1 / 128, 8192)     # the player's box center, and the yaw
HALF = (0.25, 0.25, 0.45)
EYE = 0.32                                    # the eyes above the box's center
CRY = (8, 8, 1.6)

lvl = struct.pack('<H', len(lvl_tris)) + b''.join(tribytes(t, 0, 0, 3) for t in lvl_tris)
water = struct.pack('<H', len(water_tris)) + b''.join(tribytes(t, 0, 1, 1 | 8) for t in water_tris)
lift = struct.pack('<H', len(lift_tris)) + b''.join(tribytes(t, nlevel_verts, 0, 3) for t in lift_tris)
cry = struct.pack('<H', len(cry_t))
for (v, uv) in cry_t:
    cry += struct.pack('<HHHH', v[0], v[1], v[2], TX['T_CRYSTAL'])
    for (u, vv) in uv:
        cry += struct.pack('<II', fx(u), fx(vv))
    cry += struct.pack('<BBBB', 3, 2, 255, 0)
lamps = struct.pack('<H', len(lights))
for (lp, s, r) in lights:
    lamps += struct.pack('<IIIIIHhhhhBB', fx(lp[0]), fx(lp[1]), fx(lp[2] - 0.15), fx(0.3), fx(0.3), TX['T_LAMP'],
                         0, 0, 64, 64, 255, 1 | 4 | 64)
LIFTLOW = 1 / 64                              # the lift's lowest: just over the floor (no fighting)
lift_m = [1, 0, 0, LIFT[0], 0, 1, 0, LIFT[1], 0, 0, 1, LIFTLOW]
# the compass in the status bar (SCREENTRIS): two triangles the program turns each frame,
# north the crystal's color, south the metal's; corners x, y, depth 1, u, v, light
COMPASS = (450, 256)
compass = struct.pack('<H', 2)
for tex in ('T_CRYSTAL', 'T_METAL'):
    for k in range(3):
        compass += struct.pack('<hhIIIB', COMPASS[0], COMPASS[1], fx(1), fx(8), fx(8), 255)
    compass += struct.pack('<HBBB', TX[tex], 64, 0, 0)     # (56 bytes)
make_list('FRAMELIST', [
    ('L_TARGET', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, 0, VIEW_W, VIEW_H))),
    ('L_DEPTH', cmd(2, 0, struct.pack('<IBB', DEPTHBUF, 1, 0))),
    ('L_CAMERA', cmd(3, 1, struct.pack('<IIIhhhIhhI', fx(START[0]), fx(START[1]), fx(START[2] + EYE), START[3], 0, 0,
                                         fx(VIEW_W / 2), VIEW_W // 2, VIEW_H // 2, fx(0.05)))),
    ('L_TEXTURES', cmd(4, 0, struct.pack('<IH', sym['TEXTAB'], len(textures)))),
    ('L_LIGHT', cmd(5, 0, struct.pack('<BBHII', 1, 0, 0x000, fx(6), 0))),
    ('L_CLEAR', cmd(6, 3, struct.pack('<H', 0x000))),
    ('L_MATLEVEL', cmd(40, 0, matrix(IDENT))),
    ('L_VERTLEVEL', cmd(41, 0, struct.pack('<IHH', sym['VERTS'], nlevel_verts, 12))),
    ('L_TRILEVEL', cmd(42, 0, lvl)),
    ('L_MATLIFT', cmd(40, 0, matrix(lift_m))),
    ('L_VERTLIFT', cmd(41, 0, struct.pack('<IHH', sym['VERTS'] + nlevel_verts * 12, nlift_verts, 12))),
    ('L_TRILIFT', cmd(42, 0, lift)),
    ('L_MATCRY', cmd(40, 0, matrix([1, 0, 0, CRY[0], 0, 1, 0, CRY[1], 0, 0, 1, CRY[2]]))),
    ('L_VERTCRY', cmd(41, 1, struct.pack('<IHH', sym['CRYVERTS'], len(cry_v), 16))),
    ('L_TRICRY', cmd(42, 0, cry)),
    ('L_LAMPS', cmd(12, 0x80, lamps)),
    ('L_MATWATER', cmd(40, 0, matrix(IDENT))),
    ('L_VERTWATER', cmd(41, 0, struct.pack('<IHH', sym['VERTS'], nlevel_verts, 12))),
    ('L_TRIWATER', cmd(42, 0, water)),
    ('L_TARGETBAR', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, VIEW_H, VIEW_W, 272))),
    ('L_CLEARBAR', cmd(6, 1, struct.pack('<H', 0x123))),
    ('L_COMPASS', cmd(43, 0, compass)),
    ('L_END', cmd(0, 0, b'')),
])
# run once at the start: the collision mesh (the water's surface doesn't block: flag 1)
make_list('INITLIST', [
    ('I_MESH', cmd(44, 1, struct.pack('<IHHIII', sym['VERTS'], len(verts), 12, sym['COLLTRIS'], len(coll),
                                      sym['COLLSURF']))),
    ('I_END', cmd(0, 0, b'')),
])
# each frame: where the lift is, then the player's move
make_list('MOVELIST', [
    ('M_MOVERS', cmd(46, 0, struct.pack('<HH', 1, 0) + struct.pack('<II', LIFT_FIRST, len(lift_tris)) +
                     matrix(lift_m) + bytes(8))),
    ('M_TRACE', cmd(45, 1, struct.pack('<IIIIIIIIIIII', fx(START[0]), fx(START[1]), fx(START[2]), 0, 0, 0,
                                       fx(HALF[0]), fx(HALF[1]), fx(HALF[2]), fx(0.4), fx(0.7), sym['TRACERES']))),
    ('M_END', cmd(0, 0, b'')),
])

sym['DEPTHBUF'] = DEPTHBUF
sym['START_X'] = fx(START[0])
sym['START_Y'] = fx(START[1])
sym['START_Z'] = fx(START[2])
sym['START_YAW'] = START[3]
sym['EYE'] = fx(EYE)
sym['CRYX'] = fx(CRY[0])
sym['CRYY'] = fx(CRY[1])
sym['CRYZ'] = fx(CRY[2])
sym['LIFTTOP'] = fx(3)
sym['LIFTLOW'] = fx(LIFTLOW)
sym['COMPX'], sym['COMPY'] = COMPASS
sym['WATERZ'] = fx(WATERZ)
sym['POOLX0'], sym['POOLX1'], sym['POOLY0'], sym['POOLY1'] = (fx(v) for v in POOL)
sym['DATAEND'] = DATA + len(out)
for n, i in TX.items():
    sym[n] = i

outdir = sys.argv[1] if len(sys.argv) > 1 else '.'
open(outdir + '/mesh3dgfx.bin', 'wb').write(out)
names = sorted(sym, key=lambda k: (sym[k], k))
with open(outdir + '/mesh3dgfx.i', 'w') as f:
    f.write('; mesh3dgfx.i - made by mesh3dgen.py: where things are in mesh3dgfx.bin (at $%X)\n' % DATA)
    for k in names:
        f.write('%-16s equ\t$%X\n' % (k, sym[k]))
with open(outdir + '/mesh3dgfx.a', 'w') as f:
    f.write('; mesh3dgfx.a - made by mesh3dgen.py: where things are in mesh3dgfx.bin (at $%X)\n' % DATA)
    for k in names:
        f.write('%-16s = $%X\n' % (k, sym[k]))
print('mesh3dgen: %d bytes, $%X-$%X, %d textures, %d vertices, %d + %d + %d + %d triangles, light map %d x %d' %
      (len(out), DATA, DATA + len(out) - 1, len(textures), len(verts), len(lvl_tris), len(water_tris),
       len(lift_tris), len(cry_t), LMW, lmh))
