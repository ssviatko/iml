#!/usr/bin/env python3
# Vinecrown's data (docs/vinecrown.md): an overgrown jungle ziggurat built of textured
# triangles with baked light maps, its moving stones and vines, its enemies' pictures and
# the tables and command lists the game runs on, for both versions (vinecrown68.s and
# vinecrown816.a). Builds one phase from its own file (ziggurat.py is phase 7, proving.py
# the test phase 0; each describes its cells, light, movers, trees, things and waystones,
# and runs inside this script) into vinephaseN.bin (at $400000, its header first), and the
# common data every phase shares into vinecommon.bin (at $30000): every address in them is
# absolute. vinecommon.i (vasm, 68000) and vinecommon.a (ACME, 65816) name what the
# programs may use; vinephaseN.i lists the phase's own names, only to look at. Needs numpy.
#
# usage: vinegen.py outdir phase.py [--common]
#   --common: write vinecommon.bin/.i/.a too; without it, check that the vinecommon.bin
#   already there is the same as this run's (it is the same for every phase)
#
# The level is a grid of cells, 1 unit square. Each cell's column is solid but for its
# open intervals (floor to ceiling); open_box() adds them. The faces are where an open
# interval meets solid: floors, ceilings, and walls toward the neighbors. Coplanar faces
# are merged into rectangles, so the triangles stay few. Light is baked into light maps
# from the sun (with shadows), the sky and the torches, by marching rays through the cells.

import math, random, struct, sys
import numpy as np

COMMON = 0x30000            # the common data (VINECOMMON), up to the sounds at $2B0000
COMMONEND = 0x2B0000
PHASE = 0x400000            # the phase window: one phase's data (PHASEn), up to 9MB
PHASEEND = 0xD00000          # (free memory ends at $CFFFFF)
PHDRSIZE = 512              # the phase's header, at PHASE
# the most of each thing a phase may have (the programs' tables are this big)
MAXEN, MAXPICK, MAXDART, MAXMOV, MAXHEAR = 48, 64, 16, 64, 16
MAXHAZ, MAXPLATE, MAXPART = 100, 8, 320
DEPTHBUF = 0x380000         # the depth buffer, one entry per pixel (480 x 240 x 4 bytes)
SEE = 0x8000
TPU = 64                    # texels per world unit
LMD = 4                     # light map texels per world unit
LMW = 1024                  # the light map atlas's width
ZTOP = 16.0                 # open to the sky up to here
VIEW_W, VIEW_H = 480, 240
MAXSAVE = 8                 # the most waystones a phase may have
MAXSOCK = 8                 # the most sockets (lit as the treasure is found)
MAXHEALTH = 100

# the phase: its file defines PHASENUM, W and H (the map, in cells: x east, y north), the
# journey's words and numbers (PH_...), and its level, light, movers, trees and things
if len(sys.argv) < 3:
    raise SystemExit('usage: vinegen.py outdir phase.py [--common]')
PHASEFILE = sys.argv[2]
WRITECOMMON = '--common' in sys.argv[3:]
exec(compile(open(PHASEFILE).read(), PHASEFILE, 'exec'), globals())


def rgb(r, g, b):
    c = lambda v: max(0, min(15, int(round(v * 15))))
    return (c(r) << 8) | (c(g) << 4) | c(b)


def fx(v):
    return int(round(v * 65536)) & 0xffffffff


# ---- pictures: a little canvas --------------------------------------------------------------

class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.c = np.zeros((h, w, 3))
        self.a = np.zeros((h, w), bool)
        self.yy, self.xx = np.mgrid[0:h, 0:w] + 0.5

    def put(self, m, col, shade=None):
        col = np.array(col, float)
        if shade is None:
            self.c[m] = col
        else:
            self.c[m] = np.clip(col[None, :] * shade[m][:, None], 0, 1)
        self.a |= m

    def ellipse(self, cx, cy, rx, ry, col, light=True):
        d = ((self.xx - cx) / rx) ** 2 + ((self.yy - cy) / ry) ** 2
        m = d <= 1
        sh = None
        if light:   # lit from the upper left
            sh = 1.05 - 0.45 * np.clip(((self.xx - cx) / rx * 0.5 + (self.yy - cy) / ry * 0.7 + 0.3), 0, 1.4)
        self.put(m, col, sh)

    def poly(self, pts, col, shade=None):
        pts = np.array(pts, float)
        m = np.zeros((self.h, self.w), bool)
        n = len(pts)
        j = n - 1
        for i in range(n):
            xi, yi = pts[i]
            xj, yj = pts[j]
            cond = ((yi > self.yy) != (yj > self.yy)) & \
                   (self.xx < (xj - xi) * (self.yy - yi) / np.where(yj == yi, 1e-9, yj - yi) + xi)
            m ^= cond
            j = i
        self.put(m, col, shade)

    def line(self, x0, y0, x1, y1, wd, col):
        dx, dy = x1 - x0, y1 - y0
        l2 = dx * dx + dy * dy + 1e-9
        t = np.clip(((self.xx - x0) * dx + (self.yy - y0) * dy) / l2, 0, 1)
        d = np.hypot(self.xx - (x0 + t * dx), self.yy - (y0 + t * dy))
        self.put(d <= wd / 2, col)

    def texels(self):
        out = []
        for y in range(self.h):
            for x in range(self.w):
                if not self.a[y, x]:
                    out.append(SEE)
                else:
                    r, g, b = self.c[y, x]
                    out.append(rgb(r, g, b))
        return out


def tex(w, h, fn):
    return (w, h, 0, [fn(x, y) for y in range(h) for x in range(w)])


def canvas_tex(cv):
    return (cv.w, cv.h, 0, cv.texels())


rnd = random.Random(7)


def vnoise(w, h, cell, seed, octaves=3):
    # smooth value noise, tiling, 0-1
    r = np.random.RandomState(seed)
    out = np.zeros((h, w))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        cw, ch = max(1, w // cell), max(1, h // cell)
        g = r.rand(ch, cw)
        ys, xs = np.mgrid[0:h, 0:w]
        fx_ = xs * cw / w
        fy_ = ys * ch / h
        x0, y0 = np.floor(fx_).astype(int), np.floor(fy_).astype(int)
        tx, ty = fx_ - x0, fy_ - y0
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a = g[y0 % ch, x0 % cw]
        b = g[y0 % ch, (x0 + 1) % cw]
        c = g[(y0 + 1) % ch, x0 % cw]
        d = g[(y0 + 1) % ch, (x0 + 1) % cw]
        out += amp * ((a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty)
        tot += amp
        amp *= 0.5
        cell = max(1, cell // 2)
    return out / tot


def from_rgb(arr, w, h):
    return (w, h, 0, [rgb(*arr[y, x]) for y in range(h) for x in range(w)])


# ---- textures --------------------------------------------------------------------------------

def t_blocks(seed, base, moss, bh=16, bw=32):
    # stone blocks in courses, with moss creeping over them
    n = vnoise(64, 64, 16, seed)
    m = vnoise(64, 64, 32, seed + 1)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        row = y // bh
        xo = bw // 2 if row & 1 else 0
        for x in range(64):
            k = 0.82 + 0.25 * n[y, x] + 0.06 * (((x + xo) // bw * 7 + row * 3) % 4) / 3
            c = np.array(base) * k
            if y % bh == 0 or (x + xo) % bw == 0:
                c = c * 0.55
            mv = m[y, x] * moss + 0.25 * (y / 64) * moss
            if mv > 0.45:
                t = min(1, (mv - 0.45) * 4)
                c = c * (1 - t) + np.array((0.25, 0.42 + 0.2 * n[y, x], 0.16)) * t
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_floorstone(seed, base, moss):
    n = vnoise(64, 64, 16, seed)
    m = vnoise(64, 64, 32, seed + 3)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.8 + 0.3 * n[y, x]
            c = np.array(base) * k
            if x % 32 == 0 or y % 32 == 0:
                c = c * 0.6
            if m[y, x] * moss > 0.42:
                t = min(1, (m[y, x] * moss - 0.42) * 5)
                c = c * (1 - t) + np.array((0.22, 0.4 + 0.15 * n[y, x], 0.14)) * t
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_grass():
    n = vnoise(64, 64, 16, 31)
    r = np.random.RandomState(32)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.7 + 0.4 * n[y, x] + 0.15 * r.rand()
            a[y, x] = (0.2 * k, 0.45 * k, 0.12 * k)
    return from_rgb(a, 64, 64)


def t_cliff():
    n = vnoise(64, 64, 16, 41)
    m = vnoise(64, 64, 8, 42)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.65 + 0.45 * n[y, x]
            c = np.array((0.42, 0.38, 0.3)) * k
            if m[y, x] > 0.52:   # leaves over the rock
                t = min(1, (m[y, x] - 0.52) * 6)
                c = c * (1 - t) + np.array((0.16, 0.38 + 0.25 * n[y, x], 0.1)) * t
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_carved():
    # the shrine and the gates: carved stone, a jade inlay
    n = vnoise(64, 64, 16, 51)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.75 + 0.3 * n[y, x]
            c = np.array((0.55, 0.52, 0.42)) * k
            bx, by = abs(x - 31.5), abs(y - 31.5)
            if max(bx, by) > 28:
                c *= 0.7
            elif abs(max(bx, by) - 20) < 2 or (bx + by < 10 and (bx + by) % 4 < 2):
                c = np.array((0.2, 0.55, 0.4)) * k
            a[y, x] = c
    return from_rgb(a, 64, 64)


NWATERF = 8                 # the water's frames: the programs swap them (flowing, rippling)


def t_water(f=0):
    # (frame f: the pattern moved on 8 texels along v, and a second, finer one across it, so
    # the surface flows and shimmers as the frames go round)
    n = np.roll(vnoise(64, 64, 16, 61), 8 * f, axis=0)
    m = np.roll(vnoise(64, 64, 8, 62), 8 * f, axis=1)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.75 * n[y, x] + 0.25 * m[y, x]
            a[y, x] = (0.1 + 0.15 * k, 0.35 + 0.25 * k, 0.32 + 0.25 * k)
            if k > 0.82:
                a[y, x] = (0.55, 0.75, 0.75)    # (glints)
    return from_rgb(a, 64, 64)


def t_spikefloor():
    n = vnoise(64, 64, 16, 71)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.5 + 0.3 * n[y, x]
            c = np.array((0.35, 0.3, 0.26)) * k
            dx, dy = (x % 16) - 7.5, (y % 16) - 7.5
            d = math.hypot(dx, dy)
            if d < 5:
                c = np.array((0.7, 0.68, 0.62)) * (1 - d / 6) + c * (d / 6)
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_sky(dusk=False):
    # 256 x 128: a distant jungle's treeline at the bottom (the horizon), hazy sky above it,
    # clouds thinning out to a clear deep blue at the top (the zenith); it tiles across.
    # dusk: the lost city's, a deep violet overhead to a burning orange at the horizon, the
    # clouds lit pink and gold from below, the treeline black against it
    n = vnoise(256, 128, 64, 81, 4)
    n2 = vnoise(256, 128, 16, 82, 3)
    tn = vnoise(256, 128, 8, 83, 3)
    xs = np.arange(256)
    # its height (rows): rounded crowns side by side, some standing taller (it tiles)
    ground = 3.5 + 1.2 * np.sin(xs * 2 * np.pi / 256 * 3) + 0.8 * np.sin(xs * 2 * np.pi / 256 * 7 + 1)
    tree = ground.copy()
    cr = random.Random(84)
    x = 0.0
    while x < 256:
        rad = cr.uniform(2.5, 5.5) * (1.6 if cr.random() < 0.12 else 1)
        h = ground[int(x) % 256] + cr.uniform(0.5, 3.0) + (3 if rad > 6 else 0)
        for dx in range(-int(rad) - 1, int(rad) + 2):
            if abs(dx) < rad:
                xx = int(x + dx) % 256
                tree[xx] = max(tree[xx], h + 0.75 * math.sqrt(rad * rad - dx * dx) - rad * 0.3)
        x += rad * cr.uniform(0.9, 1.4)
    a = np.zeros((128, 256, 3))
    for y in range(128):
        t = y / 127               # 0 the top, 1 the horizon
        base = np.array((0.16, 0.34, 0.78)) * (1 - t) ** 0.8 + np.array((0.78, 0.86, 0.92)) * (1 - (1 - t) ** 0.8)
        if dusk:
            base = np.array((0.2, 0.12, 0.34)) * (1 - t) ** 1.4 + np.array((1.0, 0.55, 0.22)) * (1 - (1 - t) ** 1.4)
        cover = np.clip((t - 0.12) * 3, 0, 1) * (1 - np.clip((t - 0.85) * 8, 0, 1) * 0.6)
        for x in range(256):
            up = 127 - y          # rows above the bottom
            if up < tree[x]:      # the treeline: dark canopy, hazy at its top
                k = 0.55 + 0.25 * tn[y, x] + 0.2 * (up / max(tree[x], 1))
                c = np.array((0.16, 0.3, 0.17)) * k + np.array((0.55, 0.62, 0.66)) * (0.25 * up / max(tree[x], 1))
                if dusk:
                    c = np.array((0.1, 0.07, 0.1)) * k + np.array((0.7, 0.35, 0.2)) * (0.3 * up / max(tree[x], 1))
            else:
                c = base
                cl = (n[y, x] * 0.75 + n2[y, x] * 0.25 - 0.5) * cover
                if cl > 0:
                    k = min(1, cl * 5)
                    shade = 0.97 - 0.18 * np.clip(n2[y, x] - 0.4, 0, 1)
                    if dusk:
                        lit = np.array((1.0, 0.62, 0.42)) * t + np.array((0.55, 0.32, 0.5)) * (1 - t)
                        c = c * (1 - k) + lit * shade * k
                    else:
                        c = c * (1 - k) + np.array((shade, shade, shade + 0.02)) * k
            a[y, x] = c
    return from_rgb(a, 256, 128)


def t_zigdusk():
    # 32 x 32: the far ziggurat against the dusk: dark violet-grey courses of stone, a warm
    # glow on their edges, a few dark vines
    n = vnoise(32, 32, 8, 611)
    a = np.zeros((32, 32, 3))
    for y in range(32):
        for x in range(32):
            c = np.array((0.24, 0.17, 0.22)) * (0.8 + 0.3 * n[y, x])
            if y % 8 == 0:
                c = np.array((0.5, 0.3, 0.24))
            elif y % 8 == 7 or (x + 4 * (y // 8)) % 16 == 0:
                c = c * 0.6
            if n[y, x] > 0.75:
                c = np.array((0.1, 0.14, 0.08))
            a[y, x] = c
    return from_rgb(np.clip(a, 0, 1), 32, 32)


def t_flat(col):
    return tex(8, 8, lambda x, y: col)


def t_vines():
    # a curtain of hanging vines: see-through between them
    cv = Canvas(64, 64)
    r = random.Random(91)
    for i in range(14):
        x = r.uniform(0, 64)
        wob = r.uniform(1, 3)
        ph = r.uniform(0, 6)
        for y in range(0, 64, 2):
            xx = x + wob * math.sin(y / 9 + ph)
            for dx in (-64, 0, 64):
                cv.line(xx + dx, y, xx + dx + wob * 0.3, y + 2.2, 2.2, (0.18, 0.4 + 0.15 * math.sin(y + i), 0.12))
        for k in range(6):
            y = r.uniform(0, 64)
            xx = x + wob * math.sin(y / 9 + ph)
            for dx in (-64, 0, 64):
                cv.ellipse(xx + dx + r.choice((-3, 3)), y, 3, 1.6, (0.25, 0.55, 0.16))
    return canvas_tex(cv)


# ---- sprites ----------------------------------------------------------------------------------

def t_bark():
    # 64 x 64: a jungle tree's bark, grooves running up it (u around, v up)
    n = vnoise(64, 64, 8, 141, 3)
    g = vnoise(64, 64, 16, 142, 2)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            gr = 0.5 + 0.5 * math.sin((x + 6 * g[y, x]) * 2 * math.pi / 8)
            k = 0.62 + 0.3 * n[y, x] + 0.22 * gr
            c = np.array((0.36, 0.26, 0.16)) * k
            if n[y, x] > 0.72:          # moss on it
                c = c * 0.4 + np.array((0.2, 0.36, 0.12)) * 0.6 * k
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_frond():
    # 64 x 32: a fern's frond, along u (its base at 0, its tip at 63), across v; see-through
    # between the leaflets
    cv = Canvas(64, 32)
    for k in range(15):
        x = 3 + k * 4.1
        ln = 14 * (1 - x / 76)
        g = 0.42 + 0.18 * (k % 3) / 2
        for sgn in (-1, 1):
            cv.line(x, 16, x + 5, 16 + sgn * ln, 2.6, (0.17, g, 0.11))
    cv.line(0, 16, 63, 16, 1.4, (0.24, 0.38, 0.12))
    return canvas_tex(cv)


def t_palmbark():
    # 64 x 64: a coconut palm's trunk, rings round it (u around, v up)
    n = vnoise(64, 64, 8, 144, 3)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        ring = (y % 16) / 16
        for x in range(64):
            k = 0.7 + 0.25 * n[y, x] - (0.32 if ring < 0.14 else 0) + 0.1 * ring
            a[y, x] = np.array((0.46, 0.4, 0.31)) * k
    return from_rgb(a, 64, 64)


def t_palmleaf():
    # 64 x 32: a palm frond, along u (its base at 0), its midrib at v 16, long thin leaflets
    # out to both edges; see-through between them
    cv = Canvas(64, 32)
    r = random.Random(145)
    for k in range(26):
        x = 1 + k * 2.45
        g = r.uniform(0.38, 0.6)
        for sgn in (-1, 1):
            cv.line(x, 16, x + 7, 16 + sgn * 15.5, 1.6, (0.2 + 0.1 * (g - 0.38), g, 0.1))
    cv.line(0, 16, 63, 16, 1.6, (0.42, 0.42, 0.18))
    return canvas_tex(cv)


def t_canopy():
    # 64 x 64: a tree's crown, a mass of leaves lit and shaded
    cv = Canvas(64, 64)
    cv.poly([(0, 0), (64, 0), (64, 64), (0, 64)], (0.07, 0.17, 0.05))
    r = random.Random(143)
    for i in range(120):
        x, y = r.uniform(-4, 68), r.uniform(-4, 68)
        g = r.uniform(0.55, 1.25)
        for dx in (-64, 0, 64):
            for dy in (-64, 0, 64):
                cv.ellipse(x + dx, y + dy, r.uniform(2.5, 5), r.uniform(1.8, 3.2), (0.16 * g, 0.4 * g, 0.1 * g))
    return canvas_tex(cv)


def s_torch():
    cv = Canvas(16, 32)
    cv.line(8, 31, 8, 18, 3, (0.3, 0.2, 0.12))
    cv.ellipse(8, 13, 5, 8, (1.0, 0.55, 0.12), light=False)
    cv.ellipse(8, 14, 3, 5, (1.0, 0.85, 0.3), light=False)
    cv.ellipse(8, 15, 1.5, 2.5, (1.0, 1.0, 0.7), light=False)
    return canvas_tex(cv)


def s_fruit():
    cv = Canvas(32, 32)
    cv.ellipse(16, 19, 11, 10, (0.95, 0.45, 0.12))
    cv.ellipse(13, 15, 4, 3, (1.0, 0.75, 0.3), light=False)
    cv.line(16, 9, 18, 4, 2, (0.35, 0.25, 0.1))
    cv.ellipse(22, 6, 5, 2.5, (0.25, 0.6, 0.15))
    return canvas_tex(cv)


def s_idol():
    cv = Canvas(32, 64)
    jade = (0.2, 0.72, 0.5)
    cv.poly([(8, 62), (24, 62), (22, 40), (10, 40)], (0.15, 0.55, 0.38))
    cv.poly([(6, 44), (26, 44), (23, 26), (9, 26)], jade)
    cv.ellipse(16, 18, 9, 10, jade)
    cv.poly([(5, 14), (27, 14), (22, 4), (10, 4)], (0.18, 0.62, 0.44))
    cv.ellipse(12, 18, 2, 1.5, (1.0, 0.95, 0.4), light=False)
    cv.ellipse(20, 18, 2, 1.5, (1.0, 0.95, 0.4), light=False)
    cv.line(12, 24, 20, 24, 1.5, (0.08, 0.3, 0.2))
    return canvas_tex(cv)


def s_coin():
    cv = Canvas(32, 32)
    cv.ellipse(16, 16, 13, 13, (0.95, 0.75, 0.2))
    cv.ellipse(16, 16, 9.5, 9.5, (0.85, 0.62, 0.12))
    cv.poly([(16, 9), (21, 16), (16, 23), (11, 16)], (1.0, 0.9, 0.45))
    cv.ellipse(11, 10, 3, 2, (1.0, 0.97, 0.75), light=False)
    return canvas_tex(cv)


def s_relic():
    # a golden mask
    cv = Canvas(32, 32)
    gold = (1.0, 0.78, 0.2)
    cv.poly([(4, 6), (28, 6), (27, 18), (21, 29), (11, 29), (5, 18)], gold)
    cv.poly([(2, 4), (30, 4), (28, 8), (4, 8)], (0.95, 0.5, 0.15))
    cv.ellipse(11, 14, 3.5, 2, (0.12, 0.05, 0.02), light=False)
    cv.ellipse(21, 14, 3.5, 2, (0.12, 0.05, 0.02), light=False)
    cv.poly([(16, 15), (18, 21), (14, 21)], (0.85, 0.6, 0.12))
    cv.line(12, 25, 20, 25, 2, (0.55, 0.3, 0.08))
    cv.ellipse(6, 12, 1.5, 1.5, (0.2, 0.85, 0.6), light=False)
    cv.ellipse(26, 12, 1.5, 1.5, (0.2, 0.85, 0.6), light=False)
    return canvas_tex(cv)


def s_totem():
    # a totem of undying: a little carved figure with glowing eyes
    cv = Canvas(32, 32)
    wood = (0.55, 0.35, 0.18)
    cv.poly([(10, 31), (22, 31), (21, 20), (11, 20)], (0.45, 0.28, 0.14))
    cv.ellipse(16, 13, 8, 9, wood)
    cv.poly([(5, 18), (11, 15), (11, 21)], (0.7, 0.2, 0.15))
    cv.poly([(27, 18), (21, 15), (21, 21)], (0.7, 0.2, 0.15))
    cv.poly([(8, 6), (24, 6), (20, 1), (12, 1)], (0.25, 0.65, 0.35))
    cv.ellipse(13, 12, 2, 1.6, (0.4, 1.0, 0.7), light=False)
    cv.ellipse(19, 12, 2, 1.6, (0.4, 1.0, 0.7), light=False)
    cv.line(12, 17, 20, 17, 1.5, (0.2, 0.1, 0.05))
    return canvas_tex(cv)


def s_herb():
    # a healing herb: a bundle of leaves tied with grass
    cv = Canvas(32, 32)
    for (x0, y0, x1, y1, c) in ((16, 30, 7, 6, (0.2, 0.55, 0.15)), (16, 30, 25, 6, (0.25, 0.6, 0.2)),
                                (16, 30, 16, 2, (0.3, 0.7, 0.25)), (16, 30, 4, 14, (0.18, 0.5, 0.14)),
                                (16, 30, 28, 14, (0.22, 0.52, 0.16))):
        mx, my = (x0 + x1) / 2, (y0 + y1) / 2
        dx, dy = (y1 - y0) * 0.18, -(x1 - x0) * 0.18
        cv.poly([(x0, y0), (mx + dx, my + dy), (x1, y1), (mx - dx, my - dy)], c)
    cv.line(13, 24, 19, 24, 2.5, (0.75, 0.65, 0.35))
    cv.ellipse(16, 9, 2, 2, (0.9, 0.3, 0.6), light=False)
    return canvas_tex(cv)


def s_waystone():
    # a waystone (a save point): a carved standing stone with a glyph
    cv = Canvas(32, 64)
    cv.poly([(6, 63), (26, 63), (24, 10), (20, 3), (12, 3), (8, 10)], (0.55, 0.55, 0.5),
            shade=1.1 - 0.5 * np.clip((cv.xx - 6) / 20, 0, 1))
    cv.ellipse(16, 22, 6, 6, (0.35, 0.8, 1.0), light=False)
    cv.ellipse(16, 22, 3.5, 3.5, (0.85, 1.0, 1.0), light=False)
    cv.line(16, 32, 16, 52, 2.5, (0.35, 0.8, 1.0))
    cv.line(10, 40, 22, 40, 2.5, (0.35, 0.8, 1.0))
    cv.poly([(6, 63), (12, 54), (14, 63)], (0.25, 0.5, 0.2))
    return canvas_tex(cv)


def s_slot():
    # an empty place in the pack (the status bar)
    cv = Canvas(32, 32)
    cv.poly([(1, 1), (31, 1), (31, 31), (1, 31)], (0.4, 0.33, 0.25))
    cv.poly([(4, 4), (28, 4), (28, 28), (4, 28)], (0.16, 0.13, 0.1))
    return canvas_tex(cv)


def s_beam():
    # the way out's light: a soft column
    cv = Canvas(16, 64)
    cv.ellipse(8, 40, 7, 30, (0.7, 1.0, 0.75), light=False)
    cv.ellipse(8, 42, 4, 26, (0.9, 1.0, 0.85), light=False)
    cv.ellipse(8, 44, 2, 20, (1.0, 1.0, 1.0), light=False)
    return canvas_tex(cv)


def t_mud():
    n = vnoise(64, 64, 16, 61)
    n2 = vnoise(64, 64, 4, 62, 2)
    arr = np.zeros((64, 64, 3))
    k = 0.55 + 0.35 * n + 0.15 * n2
    arr[..., 0], arr[..., 1], arr[..., 2] = 0.36 * k, 0.26 * k, 0.14 * k
    wet = (n2 > 0.62)                       # (wet shine)
    arr[wet] = np.clip(arr[wet] * 1.5 + 0.06, 0, 1)
    return from_rgb(arr, 64, 64)


def t_thorn():
    # a thorn bush's tangle: dark stems, small leaves, pale thorns
    cv = Canvas(64, 64)
    r = random.Random(63)
    cv.put(np.ones((64, 64), bool), (0.1, 0.18, 0.07), 0.8 + 0.4 * vnoise(64, 64, 8, 64))
    for i in range(26):
        x0, y0 = r.uniform(0, 64), r.uniform(0, 64)
        x1, y1 = x0 + r.uniform(-24, 24), y0 + r.uniform(-24, 24)
        cv.line(x0, y0, x1, y1, 1.6, (0.28, 0.2, 0.12))
        for k in range(3):
            t = r.uniform(0.1, 0.9)
            tx, ty = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            cv.poly([(tx - 1, ty), (tx + 1, ty), (tx + r.uniform(-3, 3), ty - r.uniform(2.5, 4))], (0.85, 0.8, 0.6))
    for i in range(30):
        cv.ellipse(r.uniform(0, 64), r.uniform(0, 64), 2.2, 1.4, (0.2, 0.42, 0.12))
    return canvas_tex(cv)


def s_flame():
    # a tongue of flame: white at its heart, then yellow, orange and red; clear round it
    cv = Canvas(32, 64)
    for (w, col, top) in ((15, (0.75, 0.14, 0.02), 1), (11.5, (1.0, 0.42, 0.05), 12), (7.5, (1.0, 0.75, 0.15), 26),
                          (3.5, (1.0, 0.97, 0.65), 40)):
        side = []
        for u in np.linspace(0, 1, 18):
            half = w * math.sin(math.pi * min(1, u * 1.6 + 0.2)) ** 0.7 * (1 - u) ** 0.6 if u < 1 else 0
            side.append((16 + half, 62 - (62 - top) * u))
        cv.poly(side + [(32 - x, y) for (x, y) in reversed(side)], col)
    return canvas_tex(cv)


def t_plank():
    n = vnoise(64, 64, 8, 66)
    arr = np.zeros((64, 64, 3))
    ys, xs = np.mgrid[0:64, 0:64]
    grain = 0.75 + 0.15 * np.sin(xs * 0.9 + n * 9) + 0.2 * n
    seam = (ys % 16) < 1
    arr[..., 0], arr[..., 1], arr[..., 2] = 0.45 * grain, 0.32 * grain, 0.18 * grain
    arr[seam] *= 0.35
    return from_rgb(np.clip(arr, 0, 1), 64, 64)


def s_spear():
    cv = Canvas(64, 16)
    cv.line(2, 8, 50, 8, 1.8, (0.38, 0.26, 0.13))
    cv.poly([(50, 4), (63, 8), (50, 12)], (0.72, 0.72, 0.68))
    cv.poly([(1, 4), (8, 8), (1, 12)], (0.2, 0.55, 0.2))
    return canvas_tex(cv)


def s_dart():
    cv = Canvas(16, 16)
    cv.line(2, 8, 13, 8, 1.6, (0.3, 0.22, 0.12))
    cv.poly([(13, 6), (16, 8), (13, 10)], (0.7, 0.7, 0.65))
    cv.poly([(1, 5), (5, 8), (1, 11)], (0.8, 0.2, 0.15))
    return canvas_tex(cv)


def s_spikes():
    cv = Canvas(32, 32)
    for (x, h) in ((6, 22), (16, 30), (26, 20), (11, 16), (21, 18)):
        cv.poly([(x - 4, 32), (x + 4, 32), (x, 32 - h)], (0.72, 0.7, 0.66),
                shade=1.1 - 0.5 * np.clip((cv.xx - x + 4) / 8, 0, 1))
    return canvas_tex(cv)


# the enemies' textures (their models: vinemodels.py)
def t_scales():
    # 64 x 64: round the viper (u: its back at 16, its belly at 48), along it (v)
    n = vnoise(64, 64, 16, 131)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            cy, cx = y % 6, (x + (y // 6 % 2) * 4) % 8
            k = 0.8 + 0.3 * (1 - (cx / 8 + cy / 6) / 2) + 0.12 * n[y, x]
            if cx == 0 or cy == 0:
                k *= 0.6
            c = np.array((0.33, 0.43, 0.13)) * k
            du = abs(((x - 16 + 32) % 64) - 32)
            dv = abs(((y + 8) % 16) - 8)
            if du / 9 + dv / 8 < 1:                     # the dark diamonds down its back
                c = np.array((0.1, 0.13, 0.05)) * k
            elif du / 12 + dv / 10 < 1:
                c = np.array((0.55, 0.5, 0.2)) * k
            if 40 <= x < 57:                            # the belly
                c = np.array((0.72, 0.66, 0.42)) * (0.85 + 0.15 * n[y, x]) * (0.75 if y % 5 == 0 else 1)
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_vinebody():
    # 64 x 64: twisted strands of vine, grooved, with bark and leaf buds
    n = vnoise(64, 64, 16, 132)
    m = vnoise(64, 64, 32, 133)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            st = (x + y * 0.5) % 11
            k = 0.7 + 0.35 * math.sin(st / 11 * math.pi) + 0.15 * n[y, x]
            c = np.array((0.3, 0.46, 0.15)) * k
            if m[y, x] > 0.6:
                c = np.array((0.46, 0.34, 0.17)) * k
            if st < 1.2:
                c = c * 0.45
            if n[y, x] > 0.8 and st > 4:
                c = np.array((0.45, 0.7, 0.2))
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_leafy():
    # 64 x 64: a mass of leaves (the creeper's head)
    cv = Canvas(64, 64)
    cv.poly([(0, 0), (64, 0), (64, 64), (0, 64)], (0.08, 0.16, 0.05))
    r = random.Random(134)
    for i in range(70):
        x, y = r.uniform(-4, 68), r.uniform(-4, 68)
        g = r.uniform(0.6, 1.2)
        cv.ellipse(x, y, r.uniform(3, 6), r.uniform(2, 4), (0.18 * g, 0.42 * g, 0.12 * g))
    return canvas_tex(cv)


def t_leaf():
    # 32 x 32: one leaf, its stem at the bottom, the rest see-through
    cv = Canvas(32, 32)
    cv.poly([(16, 31), (6, 20), (5, 10), (16, 1), (27, 10), (26, 20)], (0.22, 0.5, 0.14),
            shade=0.8 + 0.35 * np.clip((cv.xx - 6) / 20, 0, 1))
    cv.line(16, 31, 16, 3, 1, (0.12, 0.3, 0.08))
    for y in (9, 15, 21):
        cv.line(16, y + 4, 9, y, 0.8, (0.14, 0.34, 0.09))
        cv.line(16, y + 4, 23, y, 0.8, (0.14, 0.34, 0.09))
    return canvas_tex(cv)


def s_machete():
    # 32 x 128: the blade up, the grip at the bottom
    cv = Canvas(32, 128)
    cv.poly([(10, 92), (22, 92), (24, 20), (20, 6), (14, 2), (9, 14)], (0.72, 0.74, 0.76),
            shade=0.8 + 0.4 * np.clip((cv.xx - 9) / 15, 0, 1))
    cv.line(22, 90, 23.5, 20, 1.5, (0.95, 0.97, 1.0))
    cv.line(11, 90, 10, 16, 1, (0.45, 0.46, 0.48))
    cv.poly([(6, 96), (26, 96), (26, 90), (6, 90)], (0.3, 0.3, 0.32))
    cv.poly([(11, 127), (21, 127), (21, 96), (11, 96)], (0.35, 0.2, 0.1))
    for y in range(99, 126, 5):
        cv.line(11, y, 21, y + 2, 1.5, (0.2, 0.12, 0.06))
    return canvas_tex(cv)


def s_heart():
    cv = Canvas(16, 16)
    cv.ellipse(5, 6, 4, 4, (0.9, 0.15, 0.15))
    cv.ellipse(11, 6, 4, 4, (0.9, 0.15, 0.15))
    cv.poly([(1.5, 7), (14.5, 7), (8, 15)], (0.9, 0.15, 0.15))
    return canvas_tex(cv)



# the stage 3b creatures' textures
def t_jaguar():
    # 64 x 64: tawny fur with black rosettes, paler underneath (v 40-63)
    n = vnoise(64, 64, 8, 141)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.85 + 0.25 * n[y, x]
            c = np.array((0.78, 0.55, 0.22)) * k
            if y >= 44:
                c = np.array((0.85, 0.78, 0.6)) * k
            a[y, x] = c
    r = random.Random(142)
    for i in range(26):
        cx, cy, rr = r.uniform(0, 64), r.uniform(0, 44), r.uniform(3, 5)
        for y in range(int(cy - rr - 1), int(cy + rr + 2)):
            for x in range(int(cx - rr - 1), int(cx + rr + 2)):
                d = math.hypot(x - cx, y - cy)
                xx, yy = x % 64, y % 64
                if rr - 1.4 < d < rr:
                    a[yy, xx] = (0.08, 0.06, 0.04)
                elif d < rr - 1.4:
                    a[yy, xx] *= 0.82
    return from_rgb(a, 64, 64)


def t_fur(seed, col, dark):
    # 64 x 64: fur, streaked along v
    n = vnoise(64, 64, 4, seed)
    m = vnoise(64, 64, 16, seed + 1)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.7 + 0.35 * n[(y // 3) % 64, x] + 0.15 * m[y, x]
            a[y, x] = np.array(col) * k if n[y, x] > 0.2 else np.array(dark) * k
    return from_rgb(a, 64, 64)


def t_batwing():
    # 32 x 32: a thin, dark membrane with finger bones across it
    cv = Canvas(32, 32)
    cv.poly([(0, 0), (32, 0), (32, 32), (0, 32)], (0.22, 0.15, 0.13),
            shade=0.8 + 0.4 * np.clip(cv.yy / 32, 0, 1))
    for (x0, y0, x1, y1) in ((2, 2, 30, 6), (2, 2, 24, 18), (2, 2, 14, 30)):
        cv.line(x0, y0, x1, y1, 1, (0.1, 0.07, 0.06))
    return canvas_tex(cv)


def t_spider():
    # 64 x 64: dark, hairy, with pale bands
    n = vnoise(64, 64, 4, 151)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.6 + 0.5 * n[y, x]
            c = np.array((0.17, 0.12, 0.08)) * k
            if (y // 6) % 4 == 1:
                c = np.array((0.42, 0.33, 0.2)) * k
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_skin():
    n = vnoise(64, 64, 16, 161)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            a[y, x] = np.array((0.42, 0.27, 0.17)) * (0.85 + 0.25 * n[y, x])
    return from_rgb(a, 64, 64)


def t_nskin():
    # 64 x 64: a native's skin, dark brown, painted in red and white bands
    n = vnoise(64, 64, 16, 165)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            c = np.array((0.3, 0.18, 0.11)) * (0.85 + 0.25 * n[y, x])
            b = (y + int(3 * math.sin(x / 6))) % 16
            if b in (3, 4):
                c = np.array((0.62, 0.12, 0.08)) * (0.85 + 0.2 * n[y, x])
            elif b == 10:
                c = np.array((0.8, 0.78, 0.7)) * (0.85 + 0.2 * n[y, x])
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_cloth():
    # 64 x 64: woven cloth, red with a pattern of dark and pale bands
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            c = np.array((0.62, 0.16, 0.1))
            band = (y // 4) % 6
            if band == 2:
                c = np.array((0.85, 0.7, 0.35)) if (x // 4 + y // 4) % 2 else np.array((0.1, 0.08, 0.06))
            elif band == 4:
                c = np.array((0.1, 0.08, 0.06))
            k = 0.85 + 0.2 * (((x + y) % 2) if True else 0)
            a[y, x] = c * k
    return from_rgb(a, 64, 64)


def t_mask():
    # 32 x 64 painted onto the mask's front (the box's face across y is 0.27 x 0.36): a
    # carved wooden face, white and red paint, staring eyes, a grimace
    cv = Canvas(64, 64)
    cv.poly([(0, 0), (64, 0), (64, 64), (0, 64)], (0.45, 0.28, 0.14))
    cv.ellipse(32, 30, 28, 30, (0.82, 0.78, 0.68))
    for s in (-1, 1):
        cv.ellipse(32 + 13 * s, 24, 9, 6, (0.75, 0.12, 0.1))
        cv.ellipse(32 + 13 * s, 24, 5, 4, (0.05, 0.04, 0.03))
        cv.line(32 + 4 * s, 14, 32 + 22 * s, 10, 2, (0.05, 0.04, 0.03))
    cv.poly([(28, 30), (36, 30), (34, 42), (30, 42)], (0.55, 0.36, 0.2))
    cv.poly([(16, 48), (48, 48), (44, 56), (20, 56)], (0.05, 0.04, 0.03))
    for x in range(19, 46, 5):
        cv.poly([(x, 48), (x + 3, 48), (x + 1.5, 52)], (0.9, 0.88, 0.8))
    cv.line(10, 36, 22, 44, 2, (0.75, 0.12, 0.1))
    cv.line(54, 36, 42, 44, 2, (0.75, 0.12, 0.1))
    return canvas_tex(cv)


def t_feather():
    # 32 x 32: a long feather, red and yellow, its quill at the bottom
    cv = Canvas(32, 32)
    cv.poly([(16, 31), (9, 18), (11, 5), (16, 0), (21, 5), (23, 18)], (0.85, 0.2, 0.1),
            shade=0.8 + 0.4 * np.clip((cv.xx - 9) / 14, 0, 1))
    cv.poly([(16, 9), (12, 4), (16, 0), (20, 4)], (0.95, 0.8, 0.2))
    cv.line(16, 31, 16, 2, 1, (0.95, 0.9, 0.75))
    return canvas_tex(cv)


# ---- the caves' (phase 4) ----------------------------------------------------------------------

def t_caverock():
    # 64 x 64: the caves' walls: grey-brown limestone, streaked down by flowstone, pitted
    n = vnoise(64, 64, 8, 401)
    m = vnoise(64, 64, 4, 402)
    r = np.random.RandomState(403)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            st = 0.5 + 0.5 * math.sin(x * 0.9 + 4 * m[(y // 4) % 64, x])     # (the streaks, down)
            k = 0.62 + 0.3 * n[y, x] + 0.12 * st + 0.06 * r.rand()
            c = np.array((0.46, 0.42, 0.37)) if n[y, x] > 0.35 else np.array((0.38, 0.36, 0.34))
            if st > 0.92 and n[y, x] > 0.5:
                c = np.array((0.62, 0.56, 0.46))    # (flowstone)
            if r.rand() < 0.025:
                k *= 0.55                           # (pits)
            a[y, x] = c * k
    return from_rgb(a, 64, 64)


def t_cavefloor():
    # 64 x 64: the caves' floor: damp packed silt, pebbles, a few pale flecks
    n = vnoise(64, 64, 8, 404)
    r = np.random.RandomState(405)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.65 + 0.35 * n[y, x] + 0.07 * r.rand()
            c = np.array((0.4, 0.36, 0.3))
            if n[y, x] > 0.68:
                c = np.array((0.5, 0.47, 0.42))     # (pebbles)
            if r.rand() < 0.01:
                c, k = np.array((0.75, 0.72, 0.65)), 1.0
            a[y, x] = c * k
    return from_rgb(a, 64, 64)


def t_caveroof():
    # 64 x 64: the caves' roof: dark rough rock, damp
    n = vnoise(64, 64, 8, 406)
    m = vnoise(64, 64, 16, 407)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.5 + 0.35 * n[y, x] + 0.15 * m[y, x]
            a[y, x] = np.array((0.36, 0.34, 0.33)) * k
    return from_rgb(a, 64, 64)


def t_crystal():
    # 32 x 32: a crystal's face: pale blue-violet, bright along its edges (drawn glowing)
    a = np.zeros((32, 32, 3))
    for y in range(32):
        for x in range(32):
            e = min(x, 31 - x) / 16.0
            k = 1.0 - 0.45 * e + 0.15 * math.sin(y * 0.6 + x * 0.2)
            a[y, x] = np.clip(np.array((0.55, 0.75, 1.0)) * k, 0, 1)
    return from_rgb(a, 32, 32)


def t_mushcap():
    # 32 x 32: a glowing mushroom's cap: teal green, paler spots
    n = vnoise(32, 32, 8, 408)
    a = np.zeros((32, 32, 3))
    for y in range(32):
        for x in range(32):
            c = np.array((0.3, 0.95, 0.75)) * (0.75 + 0.3 * n[y, x])
            if n[y, x] > 0.72:
                c = np.array((0.8, 1.0, 0.9))
            a[y, x] = np.clip(c, 0, 1)
    return from_rgb(a, 32, 32)


def t_oil():
    # 64 x 64: a pool of black oil, an oily sheen
    n = vnoise(64, 64, 16, 409)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = n[y, x]
            a[y, x] = (0.08 + 0.1 * k, 0.06 + 0.08 * k, 0.1 + 0.14 * abs(math.sin(k * 9)))
    return from_rgb(a, 64, 64)


def t_cavefish():
    # 64 x 64: a blind cave fish: pale pinkish white, faint scales, no eyes
    n = vnoise(64, 64, 8, 410)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.85 + 0.15 * n[y, x] + (0.06 if (x // 3 + y // 3) % 2 == 0 else 0)
            a[y, x] = np.clip(np.array((0.95, 0.85, 0.85)) * k, 0, 1)
    return from_rgb(a, 64, 64)


def t_moth():
    # 32 x 32: a glowing moth's wing: pale green-white, darker veins, see-through outside
    cv = Canvas(32, 32)
    cv.ellipse(16, 16, 15, 12, (0.8, 1.0, 0.75), light=False)
    for k in range(5):
        a = -0.9 + 0.45 * k
        cv.line(2, 16, 2 + 14 * math.cos(a), 16 + 14 * math.sin(a), 0.8, (0.45, 0.7, 0.4))
    cv.ellipse(20, 14, 3, 3, (1.0, 1.0, 0.85), light=False)
    return canvas_tex(cv)


def t_silt():
    # 64 x 64: the swamp's shallow bottom: pale grey-brown silt, ripples, a few dead leaves
    n = vnoise(64, 64, 16, 501)
    n2 = vnoise(64, 64, 4, 502, 2)
    a = np.zeros((64, 64, 3))
    yy, xx = np.mgrid[0:64, 0:64]
    rip = 0.06 * np.sin((xx + 6 * n) * 0.6)
    k = 0.7 + 0.25 * n + 0.1 * n2 + rip
    a[..., 0], a[..., 1], a[..., 2] = 0.5 * k, 0.46 * k, 0.34 * k
    r = np.random.RandomState(503)
    for i in range(14):
        cx, cy = r.randint(64), r.randint(64)
        a[cy % 64, cx % 64] = a[(cy + 1) % 64, cx % 64] = (0.32, 0.22, 0.1)
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def t_murk():
    # 64 x 64: the deep swamp's bottom: dark green-brown ooze, rotting weed
    n = vnoise(64, 64, 16, 504)
    n2 = vnoise(64, 64, 8, 505, 2)
    a = np.zeros((64, 64, 3))
    k = 0.6 + 0.3 * n + 0.15 * n2
    a[..., 0], a[..., 1], a[..., 2] = 0.16 * k, 0.17 * k, 0.09 * k
    weed = n2 > 0.66
    a[weed] = a[weed] * 0.6 + np.array((0.08, 0.16, 0.05))
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def t_croc():
    # 64 x 64: a crocodile's hide: dark olive, square scutes in rows, ridged
    n = vnoise(64, 64, 8, 506)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            ex, ey = x % 8, y % 6
            edge = ex == 0 or ey == 0
            bump = 1.0 - 0.04 * ((ex - 4) ** 2 + (ey - 3) ** 2) / 4
            k = (0.55 if edge else bump) * (0.8 + 0.3 * n[y, x])
            a[y, x] = np.array((0.27, 0.3, 0.15)) * k
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def t_dfly():
    # 32 x 32: a dragonfly's wing: clear, faintly blue, fine dark veins (see-through round it)
    cv = Canvas(32, 32)
    cv.ellipse(16, 16, 15, 6, (0.75, 0.88, 0.95), light=False)
    for k in range(4):
        cv.line(1, 16, 31, 13 + 2 * k, 0.6, (0.25, 0.3, 0.35))
    for k in range(8):
        cv.line(3 + 4 * k, 11, 3 + 4 * k, 21, 0.5, (0.35, 0.42, 0.48))
    return canvas_tex(cv)


def t_reed():
    # 32 x 64: reeds: green-tan blades, darker at the foot, see-through between them
    cv = Canvas(32, 64)
    r = random.Random(507)
    for k in range(9):
        x0 = 2 + 3.3 * k + r.uniform(-1, 1)
        x1 = x0 + r.uniform(-4, 4)
        top = r.uniform(2, 14)
        col = r.choice(((0.45, 0.55, 0.2), (0.55, 0.58, 0.28), (0.38, 0.48, 0.16), (0.6, 0.55, 0.3)))
        cv.line(x0, 63, x1, top, 1.3, col)
        if r.random() < 0.4:            # (a seed head: a cattail)
            cv.line(x1, top + 1, x1, top + 7, 2.0, (0.35, 0.22, 0.1))
    return canvas_tex(cv)


def t_lily():
    # 32 x 32: a lily pad: round, glossy green, a notch to its middle, veins (see-through round it)
    cv = Canvas(32, 32)
    cv.ellipse(16, 16, 15, 15, (0.22, 0.5, 0.16))
    cv.poly([(16, 16), (31, 12), (31, 20)], (0, 0, 0))
    cv.a &= ~((cv.xx > 16) & (abs(cv.yy - 16) < (cv.xx - 16) * 0.28))
    for k in range(7):
        a_ = math.pi / 4 + k * math.pi * 1.5 / 6
        cv.line(16, 16, 16 + 13 * math.cos(a_), 16 + 13 * math.sin(a_), 0.6, (0.3, 0.6, 0.22))
    cv.ellipse(11, 11, 4, 2.5, (0.4, 0.68, 0.3), light=False)
    return canvas_tex(cv)


def t_lotusf():
    # 32 x 32: a lotus flower's petal: pink, paler at its foot (see-through round it)
    cv = Canvas(32, 32)
    cv.poly([(16, 1), (26, 12), (22, 28), (16, 31), (10, 28), (6, 12)], (0.95, 0.55, 0.7))
    cv.poly([(16, 31), (22, 28), (20, 20), (16, 18), (12, 20), (10, 28)], (1.0, 0.85, 0.88))
    cv.line(16, 4, 16, 28, 0.6, (0.85, 0.4, 0.58))
    return canvas_tex(cv)


def t_deadwood():
    # 64 x 64: a dead tree's wood, the bark gone: grey, split along its grain, lichen
    n = vnoise(64, 64, 8, 508)
    r = np.random.RandomState(509)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            g = 0.5 + 0.5 * math.sin(x * 0.9 + 3 * n[y, x])
            k = 0.62 + 0.2 * g + 0.12 * r.rand()
            a[y, x] = np.array((0.5, 0.47, 0.42)) * k
            if (x * 7 + int(5 * n[y, x])) % 11 == 0:
                a[y, x] *= 0.55
    lic = vnoise(64, 64, 4, 510) > 0.7
    a[lic] = a[lic] * 0.5 + np.array((0.3, 0.35, 0.18))
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def s_seal():
    # the swamp's treasure: a lotus seal, a bronze medallion with a lotus on it, green with age
    cv = Canvas(32, 32)
    cv.ellipse(16, 16, 13, 13, (0.62, 0.45, 0.2))
    cv.ellipse(16, 16, 10.5, 10.5, (0.5, 0.36, 0.15), light=False)
    for k in range(5):                  # (the lotus: five petals)
        a_ = -math.pi / 2 + (k - 2) * 0.5
        cx, cy = 16 + 5 * math.cos(a_), 18 + 5 * math.sin(a_)
        cv.ellipse(cx, cy, 2.2, 3.4, (0.85, 0.66, 0.3), light=False)
    cv.line(9, 21, 23, 21, 1.0, (0.85, 0.66, 0.3))
    for (x, y) in ((8, 10), (23, 24), (25, 12)):      # (verdigris)
        cv.ellipse(x, y, 2, 1.5, (0.3, 0.6, 0.5), light=False)
    cv.ellipse(11, 10, 2.2, 1.6, (1.0, 0.9, 0.6), light=False)
    return canvas_tex(cv)


def s_crown():
    # the swamp's relic: the lotus crown, a gold band with lotus petals standing up, gems
    cv = Canvas(32, 32)
    for k in range(5):
        cx = 5 + 5.5 * k
        h = 9 if k in (0, 4) else 13 if k in (1, 3) else 16
        cv.poly([(cx - 3, 24), (cx, 24 - h), (cx + 3, 24)], (1.0, 0.78, 0.25))
        cv.poly([(cx - 1.4, 23), (cx, 24 - h + 4), (cx + 1.4, 23)], (0.95, 0.55, 0.7))
    cv.poly([(3, 22), (29, 22), (28, 29), (4, 29)], (0.95, 0.72, 0.2))
    for (x, c) in ((9, (0.2, 0.75, 0.4)), (16, (0.85, 0.1, 0.2)), (23, (0.2, 0.75, 0.4))):
        cv.ellipse(x, 25.5, 1.8, 1.8, c, light=False)
    cv.ellipse(8, 12, 1.6, 1.2, (1, 1, 0.8), light=False)
    return canvas_tex(cv)


def t_cobble():
    # 64 x 64: a street's cobbles: rounded grey-brown stones, dark gaps with moss and grass
    r = np.random.RandomState(601)
    n = vnoise(64, 64, 8, 602)
    a = np.zeros((64, 64, 3))
    a[...] = np.array((0.16, 0.2, 0.1))[None, None, :] * (0.8 + 0.4 * n[..., None])
    for row in range(8):
        off = 4 * (row % 2)
        for col in range(8):
            cx, cy = (col * 8 + off + r.uniform(-1, 1)) % 64, row * 8 + 4 + r.uniform(-0.8, 0.8)
            base = np.array((0.5, 0.46, 0.4)) * r.uniform(0.75, 1.1)
            for dy in range(-4, 5):
                for dx in range(-4, 5):
                    d = (dx / 3.6) ** 2 + (dy / 3.4) ** 2
                    if d <= 1:
                        sh = 1.05 - 0.35 * d - 0.04 * (dx + dy)
                        a[int(cy + dy) % 64, int(cx + dx) % 64] = base * sh * (0.9 + 0.2 * n[int(cy + dy) % 64,
                                                                                      int(cx + dx) % 64])
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def t_ruin():
    # 64 x 64: the city's walls: big weathered blocks of warm sandstone, moss in the joints and
    # spreading from the bottom, dark stains
    n = vnoise(64, 64, 8, 603)
    n2 = vnoise(64, 64, 16, 604)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            bx, by = (x + (16 if (y // 16) % 2 else 0)) % 32, y % 16
            joint = bx == 0 or by == 0
            k = 0.7 + 0.25 * n[y, x] + 0.1 * n2[y, x]
            c = np.array((0.62, 0.5, 0.36)) * k
            if joint:
                c = c * 0.45 + np.array((0.06, 0.12, 0.04))
            if n2[y, x] > 0.68:
                c = c * 0.6 + np.array((0.08, 0.16, 0.05))
            a[y, x] = c
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def s_kmask():
    # the lost city's treasure: a king's mask, beaten gold, eyes and mouth cut through, a jade
    # band across the brow
    cv = Canvas(32, 32)
    cv.ellipse(16, 16, 11, 14, (1.0, 0.78, 0.25))
    cv.poly([(5, 9), (27, 9), (27, 12), (5, 12)], (0.2, 0.7, 0.45))
    for x in (11, 21):
        cv.ellipse(x, 16, 3, 1.6, (0, 0, 0))
        cv.a &= ~(((cv.xx - x) / 3) ** 2 + ((cv.yy - 16) / 1.6) ** 2 <= 1)
    cv.poly([(14, 17), (18, 17), (17, 22), (15, 22)], (0.85, 0.62, 0.15))
    cv.line(12, 25, 20, 25, 1.6, (0.45, 0.25, 0.05))
    cv.ellipse(10, 7, 2.2, 1.6, (1, 1, 0.8), light=False)
    return canvas_tex(cv)


def s_necklace():
    # the lost city's relic: the queen's jade necklace, a loop of jade beads, a gold pendant
    cv = Canvas(32, 32)
    for k in range(15):
        a_ = math.pi * (0.05 + 0.9 * k / 14)
        x, y = 16 + 12 * math.cos(a_), 6 + 17 * math.sin(a_)
        cv.ellipse(x, y, 2.2, 2.2, (0.15, 0.72, 0.42) if k % 3 else (1.0, 0.8, 0.3))
    cv.poly([(12, 22), (20, 22), (16, 30)], (1.0, 0.8, 0.3))
    cv.ellipse(16, 25, 2, 2, (0.15, 0.72, 0.42), light=False)
    return canvas_tex(cv)


def s_gems():
    # the caves' treasure: a gemstone in its rough, cut faces glinting: a ruby, a sapphire and
    # an emerald together (each pickup the same picture)
    cv = Canvas(32, 32)
    for (cx, cy, r, col) in ((11, 19, 7, (0.85, 0.1, 0.15)), (21, 20, 7, (0.15, 0.3, 0.95)),
                             (16, 11, 7, (0.1, 0.8, 0.35))):
        pts = [(cx + r * math.cos(k * math.pi / 3), cy + r * math.sin(k * math.pi / 3)) for k in range(6)]
        cv.poly(pts, col)
        cv.poly([(cx, cy), pts[3], pts[4]], tuple(min(1, 1.35 * c + 0.15) for c in col))
        cv.poly([(cx, cy), pts[0], pts[1]], tuple(0.6 * c for c in col))
        cv.ellipse(cx - 2, cy - 3, 1.3, 1.3, (1, 1, 1), light=False)
    return canvas_tex(cv)


def s_skull():
    # the caves' relic: the crystal skull, clear and pale blue
    cv = Canvas(32, 32)
    cv.ellipse(16, 13, 11, 10, (0.75, 0.9, 1.0))
    cv.poly([(9, 17), (23, 17), (21, 28), (11, 28)], (0.7, 0.85, 0.98))
    for x in (12, 20):
        cv.ellipse(x, 15, 3, 3.2, (0.25, 0.4, 0.6), light=False)
    cv.poly([(16, 18), (14.5, 22), (17.5, 22)], (0.3, 0.45, 0.65))
    for k in range(5):
        cv.line(12 + 2 * k, 25, 12 + 2 * k, 28, 0.8, (0.4, 0.55, 0.75))
    cv.ellipse(12, 8, 3, 1.6, (1, 1, 1), light=False)
    return canvas_tex(cv)


def t_fish():
    # 64 x 64: a fish's scales, dark olive along the back (v near 0 and 64: round its top),
    # golden orange on its sides, pale under it
    n = vnoise(64, 64, 8, 181)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.8 + 0.3 * n[y, x] + (0.12 if (x // 3 + y // 3) % 2 == 0 else 0)
            h = abs(((y + 32) % 64) - 32) / 32       # (0 at the top, 1 under it)
            if h < 0.3:
                c = (0.25, 0.3, 0.15)
            elif h < 0.75:
                c = (0.9, 0.55, 0.2)
            else:
                c = (0.85, 0.82, 0.7)
            a[y, x] = np.array(c) * k
    return from_rgb(a, 64, 64)


def t_leech():
    # 64 x 64: slimy olive, a dark stripe down its back and orange spots along it
    n = vnoise(64, 64, 8, 171)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.75 + 0.35 * n[y, x]
            c = np.array((0.2, 0.24, 0.1)) * k
            du = abs(((x - 16 + 32) % 64) - 32)
            if du < 4:
                c = np.array((0.06, 0.07, 0.03))
            elif du < 9 and (y // 5) % 2 == 0:
                c = np.array((0.75, 0.42, 0.1)) * k
            if y % 6 == 0:
                c = c * 0.7
            a[y, x] = c
    return from_rgb(a, 64, 64)

# ---- the village's textures (phase 1) ----------------------------------------------------------

def t_spots(seed, base, spot, w=64, h=64, cell=6, thresh=0.62):
    # a hide with blotches (the carp, the frog)
    n = vnoise(w, h, cell, seed)
    m = vnoise(w, h, 16, seed + 1)
    a = np.zeros((h, w, 3))
    for y in range(h):
        for x in range(w):
            k = 0.8 + 0.25 * m[y, x]
            a[y, x] = (np.array(spot) if n[y, x] > thresh else np.array(base)) * k
    return from_rgb(a, w, h)


def t_thatch():
    # 64 x 64: a roof of dry palm thatch, in rows, straw streaked down it (v down the slope)
    n = vnoise(64, 64, 4, 201)
    m = vnoise(64, 64, 16, 202)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        row = (y % 16) / 16
        for x in range(64):
            k = 0.62 + 0.4 * n[(y // 4) % 64, x] + 0.12 * m[y, x] - 0.3 * (row > 0.85)
            c = np.array((0.58, 0.47, 0.27)) * k
            if m[y, x] > 0.66:          # (moss and rot on the old thatch)
                c = c * 0.5 + np.array((0.22, 0.3, 0.12)) * 0.5 * k
            a[y, x] = c
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def t_rooftile():
    # 64 x 64: curved clay tiles, mossy
    n = vnoise(64, 64, 8, 203)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            u = (x % 16) / 16
            k = 0.65 + 0.35 * math.sin(math.pi * u) + 0.2 * n[y, x] - (0.35 if y % 16 < 2 else 0)
            c = np.array((0.62, 0.32, 0.2)) * k
            if n[y, x] > 0.68:
                c = c * 0.4 + np.array((0.2, 0.32, 0.12)) * 0.6
            a[y, x] = c
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def t_boards():
    # 64 x 64: weathered grey wall boards, upright, a gap between each
    n = vnoise(64, 64, 8, 205)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            grain = 0.75 + 0.15 * math.sin(y * 0.7 + n[y, x] * 9) + 0.2 * n[y, x]
            c = np.array((0.46, 0.42, 0.35)) * grain
            if x % 16 == 0:
                c = c * 0.3
            a[y, x] = c
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def t_dirt():
    # 64 x 64: the village's packed earth, a little grass in it
    n = vnoise(64, 64, 16, 207)
    r = np.random.RandomState(208)
    g = vnoise(64, 64, 8, 209)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.7 + 0.35 * n[y, x] + 0.12 * r.rand()
            c = np.array((0.45, 0.36, 0.24)) * k
            if g[y, x] > 0.6:
                c = np.array((0.24, 0.42, 0.13)) * k
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_crate():
    # 64 x 64: an old crate, planks inside a frame and a cross brace
    n = vnoise(64, 64, 8, 211)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            grain = 0.75 + 0.15 * math.sin(x * 0.8 + n[y, x] * 8) + 0.2 * n[y, x]
            c = np.array((0.5, 0.36, 0.2)) * grain
            if y % 16 == 0:
                c = c * 0.4
            if x < 5 or x > 58 or y < 5 or y > 58 or abs(x - y) < 4:
                c = np.array((0.38, 0.26, 0.14)) * grain
            a[y, x] = c
    return from_rgb(np.clip(a, 0, 1), 64, 64)


def t_banana():
    # 64 x 32: a banana leaf, along u (its base at 0), its midrib at v 16: wide, torn into
    # strips here and there; see-through where it is torn
    cv = Canvas(64, 32)
    r = random.Random(213)
    for x in range(64):
        t = x / 63
        w = 15 * math.sin(math.pi * min(1, 0.08 + t * 0.95)) + 0.5
        tear = r.random() < 0.18
        for sgn in (-1, 1):
            if tear and r.random() < 0.6:
                continue
            g = 0.5 + 0.1 * math.sin(x * 0.9)
            cv.line(x, 16, x + 0.8, 16 + sgn * w, 1.4, (0.25, g, 0.12))
    cv.line(0, 16, 63, 16, 1.6, (0.55, 0.6, 0.25))
    return canvas_tex(cv)


def t_taro():
    # 32 x 32: a taro (elephant ear) leaf: a broad heart, pale veins; its stalk at u 0, v 16
    cv = Canvas(32, 32)
    pts = []
    for k in range(25):
        a = math.pi * (k / 24) * 2
        rr = 15 * (0.6 + 0.4 * math.cos(a / 2) ** 2) if abs(math.sin(a)) > 0.05 or math.cos(a) > 0 else 9
        pts.append((15 + rr * math.cos(a), 16 + rr * math.sin(a) * 0.95))
    cv.poly(pts, (0.16, 0.42, 0.14), shade=0.85 + 0.3 * np.clip(cv.xx / 32, 0, 1))
    for k in range(-3, 4):
        cv.line(2, 16, 30, 16 + k * 4.5, 0.9, (0.4, 0.62, 0.3))
    return canvas_tex(cv)


def t_bamboo():
    # 32 x 64: a bamboo stalk, green, its joints every 32 texels (u around, v up)
    a = np.zeros((64, 32, 3))
    n = vnoise(32, 64, 8, 215)
    for y in range(64):
        for x in range(32):
            k = 0.72 + 0.3 * n[y, x] + 0.12 * math.sin(x * math.pi / 16)
            c = np.array((0.42, 0.55, 0.18)) * k
            if y % 32 < 2:
                c = np.array((0.3, 0.32, 0.12)) * k
            a[y, x] = c
    return from_rgb(a, 32, 64)


def t_bambooleaf():
    # 32 x 16: a spray of narrow bamboo leaves, along u from the stem; see-through between
    cv = Canvas(32, 16)
    r = random.Random(217)
    for k in range(7):
        x = 2 + k * 4
        for sgn in (-1, 1):
            g = r.uniform(0.45, 0.65)
            cv.line(x, 8, x + 8, 8 + sgn * 7, 1.6, (0.3, g, 0.12))
    cv.line(0, 8, 31, 8, 1.0, (0.35, 0.4, 0.15))
    return canvas_tex(cv)


def t_bfly():
    # 32 x 32: a butterfly's wing, blue with a dark edge and pale spots
    cv = Canvas(32, 32)
    cv.poly([(0, 0), (32, 0), (32, 32), (0, 32)], (0.05, 0.05, 0.08))
    cv.ellipse(16, 16, 13, 13, (0.15, 0.45, 1.0), light=False)
    for (x, y) in ((10, 10), (22, 12), (14, 22)):
        cv.ellipse(x, y, 2.5, 2.5, (0.95, 0.95, 0.75), light=False)
    return canvas_tex(cv)


def s_buddha():
    # the village's relic: a little gold figure sitting cross-legged
    cv = Canvas(32, 32)
    gold, dark = (1.0, 0.8, 0.25), (0.75, 0.5, 0.1)
    cv.ellipse(16, 27, 13, 4.5, dark)                       # (the legs, crossed)
    cv.poly([(8, 27), (24, 27), (22, 13), (10, 13)], gold)  # (the body)
    cv.ellipse(16, 21, 4, 2.5, dark)                        # (the hands in the lap)
    cv.ellipse(16, 9, 5, 5.5, gold)                         # (the head)
    cv.ellipse(16, 3.5, 2.5, 2.5, dark)                     # (the topknot)
    cv.line(13, 9, 15, 9, 1, (0.5, 0.3, 0.05))
    cv.line(17, 9, 19, 9, 1, (0.5, 0.3, 0.05))
    cv.ellipse(12, 6, 1.8, 1.5, (1.0, 0.97, 0.75), light=False)
    return canvas_tex(cv)


def s_lantern():
    # a brass lantern with a glass chimney and a wire handle
    cv = Canvas(32, 32)
    brass = (0.75, 0.58, 0.25)
    cv.ellipse(16, 5, 6, 4, (0.3, 0.25, 0.15), light=False)
    cv.ellipse(16, 5, 4.5, 2.6, (0, 0, 0), light=False)     # (the handle's loop)
    cv.a[cv.c.sum(axis=2) == 0] = False
    cv.poly([(10, 9), (22, 9), (20, 12), (12, 12)], brass)
    cv.poly([(11, 12), (21, 12), (22, 23), (10, 23)], (0.85, 0.85, 0.65))
    cv.ellipse(16, 18, 3, 4, (1.0, 0.85, 0.35), light=False)
    cv.poly([(8, 23), (24, 23), (25, 29), (7, 29)], brass)
    return canvas_tex(cv)



def s_shield():
    # a shield: round, of hide stretched on a wooden frame, a painted rim, a boss of bronze
    cv = Canvas(32, 32)
    cv.ellipse(16, 16, 14, 14, (0.42, 0.26, 0.12))                  # (the frame)
    cv.ellipse(16, 16, 12, 12, (0.78, 0.66, 0.46))                  # (the hide)
    for i in range(8):                                              # (the rim's red marks)
        a_ = i * math.pi / 4
        cv.ellipse(16 + 13 * math.cos(a_), 16 + 13 * math.sin(a_), 1.6, 1.6, (0.7, 0.15, 0.1))
    cv.poly([(16, 6), (19, 13), (16, 11), (13, 13)], (0.7, 0.15, 0.1))     # (a painted crest)
    cv.poly([(16, 26), (19, 19), (16, 21), (13, 19)], (0.7, 0.15, 0.1))
    cv.ellipse(16, 16, 4, 4, (0.72, 0.5, 0.2))                      # (the boss)
    cv.ellipse(15, 15, 1.6, 1.6, (0.95, 0.8, 0.45), light=False)
    return canvas_tex(cv)

# ---- phase 2, the deep jungle: its floors, plants, treasure, the peacock -----------------------

def t_forest():
    # 64 x 64: the jungle's floor: dark earth under fallen leaves, brown and olive
    n = vnoise(64, 64, 16, 231)
    r = np.random.RandomState(232)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.65 + 0.35 * n[y, x] + 0.1 * r.rand()
            a[y, x] = np.array((0.3, 0.24, 0.14)) * k
    for i in range(70):                 # (the leaves: little ellipses, brown, ochre, dull green)
        cx, cy = r.rand() * 64, r.rand() * 64
        c = (np.array((0.45, 0.3, 0.12)), np.array((0.55, 0.42, 0.15)), np.array((0.28, 0.36, 0.13)))[r.randint(3)]
        rx, ry, ang = 1.5 + r.rand() * 2, 0.8 + r.rand(), r.rand() * math.pi
        for dy in range(-4, 5):
            for dx in range(-4, 5):
                u = dx * math.cos(ang) + dy * math.sin(ang)
                v = -dx * math.sin(ang) + dy * math.cos(ang)
                if (u / rx) ** 2 + (v / ry) ** 2 <= 1:
                    a[int(cy + dy) % 64, int(cx + dx) % 64] = c * (0.8 + 0.3 * r.rand())
    return from_rgb(a, 64, 64)


def t_drygrass():
    # 64 x 64: dry grass, straw yellow, in tufts
    n = vnoise(64, 64, 8, 233)
    r = np.random.RandomState(234)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.7 + 0.3 * n[y, x] + 0.15 * r.rand()
            s = 0.8 + 0.2 * math.sin(x * 1.7 + n[y, x] * 6)
            a[y, x] = np.array((0.78, 0.66, 0.36)) * k * s
    return from_rgb(a, 64, 64)


def s_jade():
    # the jungle's treasure: a jade talisman, a carved disc with a hole, on a cord
    cv = Canvas(32, 32)
    cv.line(16, 1, 16, 7, 1.2, (0.55, 0.3, 0.15))
    cv.ellipse(16, 17, 12, 12, (0.25, 0.75, 0.45))
    cv.ellipse(16, 17, 8.5, 8.5, (0.18, 0.6, 0.35), light=False)
    for k in range(8):                  # (the carving round it)
        a = k * math.pi / 4
        cv.line(16 + 6 * math.cos(a), 17 + 6 * math.sin(a), 16 + 10 * math.cos(a), 17 + 10 * math.sin(a), 1.0,
                (0.12, 0.45, 0.25))
    cv.ellipse(16, 17, 3.2, 3.2, (0.05, 0.05, 0.05), light=False)
    cv.c[cv.a & (((cv.xx - 16) ** 2 + (cv.yy - 17) ** 2) <= 3.2 ** 2)] = 0
    cv.a &= ~(((cv.xx - 16) ** 2 + (cv.yy - 17) ** 2) <= 3.2 ** 2)
    cv.ellipse(11, 11, 2.5, 1.8, (0.8, 1.0, 0.85), light=False)
    return canvas_tex(cv)


def s_sunstone():
    # the gorge's treasure: a sun stone, a rounded river stone with a sun carved in it, gilded
    cv = Canvas(32, 32)
    cv.ellipse(16, 17, 13, 11, (0.55, 0.5, 0.42))
    cv.ellipse(16, 17, 6, 6, (0.95, 0.72, 0.2), light=False)
    for k in range(12):                 # (its rays)
        a = k * math.pi / 6
        cv.line(16 + 6.5 * math.cos(a), 17 + 6.5 * math.sin(a), 16 + 10 * math.cos(a), 17 + 9 * math.sin(a), 1.1,
                (0.9, 0.65, 0.15))
    cv.ellipse(14, 15, 2.2, 2.2, (1.0, 0.95, 0.6), light=False)
    return canvas_tex(cv)


def s_sundisk():
    # the gorge's relic: the golden sun disk, a face in the middle and a ring of flames
    cv = Canvas(32, 32)
    for k in range(16):
        a = k * math.pi / 8
        cv.line(16 + 9 * math.cos(a), 16 + 9 * math.sin(a), 16 + 15 * math.cos(a), 16 + 15 * math.sin(a), 1.8,
                (1.0, 0.7, 0.1))
    cv.ellipse(16, 16, 10, 10, (1.0, 0.82, 0.25))
    cv.ellipse(16, 16, 7, 7, (0.9, 0.66, 0.14), light=False)
    for x in (13, 19):                  # (the face)
        cv.ellipse(x, 14.5, 1.2, 1.0, (0.45, 0.25, 0.05), light=False)
    cv.line(13, 19, 19, 19, 1.0, (0.45, 0.25, 0.05))
    cv.ellipse(12, 11, 2.5, 1.8, (1.0, 1.0, 0.75), light=False)
    return canvas_tex(cv)


def s_bracelet():
    # the jungle's relic: a jade bracelet, a ring seen a little from above, gold set in it
    cv = Canvas(32, 32)
    cv.ellipse(16, 16, 14, 9, (0.2, 0.7, 0.42))
    m = ((cv.xx - 16) / 9) ** 2 + ((cv.yy - 15) / 5) ** 2 <= 1
    cv.a &= ~m
    for k in range(6):
        a = k * math.pi / 3 + 0.3
        cv.ellipse(16 + 11.5 * math.cos(a), 16 + 7 * math.sin(a), 1.8, 1.5, (1.0, 0.8, 0.25))
    cv.ellipse(9, 11, 2.5, 1.2, (0.85, 1.0, 0.9), light=False)
    return canvas_tex(cv)


def s_socket():
    # a socket's glow in the arch: a round green light
    cv = Canvas(16, 16)
    cv.ellipse(8, 8, 7, 7, (0.25, 0.9, 0.5), light=False)
    cv.ellipse(8, 8, 4, 4, (0.75, 1.0, 0.8), light=False)
    return canvas_tex(cv)


def t_helic():
    # 64 x 32: a heliconia's leaf, long and paddle shaped, along u, its midrib at v 16
    cv = Canvas(64, 32)
    for x in range(64):
        t = x / 63
        w = 13 * math.sin(math.pi * min(1, 0.05 + t * 0.97)) ** 0.7 + 0.5
        g = 0.42 + 0.08 * math.sin(x * 0.5)
        cv.line(x, 16 - w, x, 16 + w, 1.4, (0.16, g, 0.1))
    cv.line(0, 16, 63, 16, 1.3, (0.5, 0.62, 0.25))
    return canvas_tex(cv)


def t_bract():
    # 32 x 32: heliconia flowers: red bracts tipped yellow, zigzag
    cv = Canvas(32, 32)
    for k in range(5):
        y = 3 + k * 6
        sgn = 1 if k % 2 else -1
        cv.poly([(16, y), (16 + 13 * sgn, y + 2), (16, y + 6)], (0.9, 0.12, 0.08))
        cv.ellipse(16 + 12 * sgn, y + 2, 2, 1.5, (1.0, 0.85, 0.15), light=False)
    cv.line(16, 2, 16, 31, 1.5, (0.3, 0.45, 0.12))
    return canvas_tex(cv)


def t_brom():
    # 32 x 16: a bromeliad's strap leaf, green going red at its base, along u
    cv = Canvas(32, 16)
    for x in range(32):
        t = x / 31
        w = 6 * (1 - 0.7 * t) + 0.5
        c = (0.75 * (1 - t) + 0.2 * t, 0.15 * (1 - t) + 0.5 * t, 0.12)
        cv.line(x, 8 - w, x, 8 + w, 1.4, c)
    return canvas_tex(cv)


def t_peablue():
    # 32 x 32: a peacock's neck and body, shining blue
    n = vnoise(32, 32, 8, 235)
    a = np.zeros((32, 32, 3))
    for y in range(32):
        for x in range(32):
            k = 0.75 + 0.35 * n[y, x] + 0.1 * math.sin((x + y) * 0.9)
            a[y, x] = np.array((0.08, 0.3, 0.85)) * k
    return from_rgb(a, 32, 32)


def t_peatrain():
    # 32 x 32: a peacock's train feather, its base at v 31 and tip at v 0: a bronze-green
    # vane, and the eye near its tip
    cv = Canvas(32, 32)
    cv.poly([(15, 31), (17, 31), (29, 12), (25, 2), (16, 0), (7, 2), (3, 12)], (0.3, 0.55, 0.2))
    for k in range(6):
        y = 12 + k * 3.5
        cv.line(16, y, 4 + k, y - 4, 0.8, (0.42, 0.6, 0.2))
        cv.line(16, y, 28 - k, y - 4, 0.8, (0.42, 0.6, 0.2))
    cv.ellipse(16, 8, 9, 7, (0.65, 0.55, 0.15), light=False)
    cv.ellipse(16, 8, 6.5, 5, (0.1, 0.55, 0.4), light=False)
    cv.ellipse(16, 8.5, 4, 3.2, (0.1, 0.25, 0.75), light=False)
    cv.ellipse(16, 9, 2, 1.8, (0.03, 0.05, 0.25), light=False)
    cv.line(16, 15, 16, 31, 1.2, (0.7, 0.65, 0.4))
    return canvas_tex(cv)


def t_strata():
    # 64 x 64: the gorge's walls: layered rock, bands of sandstone and darker shale, cracked,
    # moss in the seams
    n = vnoise(64, 64, 8, 241)
    m = vnoise(64, 64, 16, 242)
    r = np.random.RandomState(243)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            band = math.sin((y + 3 * n[y, x]) * 0.55) + 0.4 * math.sin((y + 5 * n[y, x]) * 1.7)
            if band > 0.6:
                c = np.array((0.62, 0.5, 0.36))
            elif band > -0.3:
                c = np.array((0.5, 0.42, 0.33))
            else:
                c = np.array((0.34, 0.3, 0.27))
            k = 0.78 + 0.25 * n[y, x] + 0.08 * r.rand()
            if abs(band - 0.6) < 0.06 or abs(band + 0.3) < 0.05:
                k *= 0.6                    # (the seams between layers)
                if m[y, x] > 0.55:
                    c = np.array((0.25, 0.4, 0.15))
            a[y, x] = c * k
    return from_rgb(a, 64, 64)


def t_wetrock(f=0):
    # 64 x 64: rock by the water: dark, slick, a few pale glints (the mist's drops: frame f
    # has its own, so they twinkle as the frames go round), green slime low down
    n = vnoise(64, 64, 8, 244)
    r = np.random.RandomState(245 + 17 * f)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.7 + 0.35 * n[y, x]
            c = np.array((0.22, 0.24, 0.25)) * k
            if y > 44 and n[y, x] > 0.45:
                c = np.array((0.16, 0.3, 0.16)) * k
            if r.rand() < 0.02:
                c = np.array((0.7, 0.75, 0.78))
            a[y, x] = c
    return from_rgb(a, 64, 64)


def t_moss():
    # 64 x 64: bark under moss: a fallen trunk's, a shrine's roots
    n = vnoise(64, 64, 8, 236)
    m = vnoise(64, 64, 16, 237)
    r = np.random.RandomState(238)
    a = np.zeros((64, 64, 3))
    for y in range(64):
        for x in range(64):
            k = 0.7 + 0.3 * n[y, x] + 0.1 * r.rand()
            c = np.array((0.36, 0.28, 0.2)) * (0.8 + 0.25 * math.sin(x * 0.6 + n[y, x] * 5))
            if m[y, x] > 0.48:
                c = np.array((0.22, 0.42, 0.12)) * (0.8 + 0.4 * (m[y, x] - 0.48))
            a[y, x] = c * k
    return from_rgb(a, 64, 64)



textures = [
    ('T_ZIGWALL', t_blocks(101, (0.6, 0.56, 0.46), 1.0)),
    ('T_BRICK', t_blocks(102, (0.5, 0.45, 0.38), 0.7, 16, 16)),
    ('T_STONEFLOOR', t_floorstone(103, (0.55, 0.52, 0.44), 1.0)),
    ('T_TILEFLOOR', t_floorstone(104, (0.5, 0.44, 0.36), 0.6)),
    ('T_CEIL', t_blocks(105, (0.38, 0.35, 0.3), 0.4, 32, 32)),
    ('T_GRASS', t_grass()),
    ('T_CLIFF', t_cliff()),
    ('T_CARVED', t_carved()),
    ('T_WATER', t_water()),
] + [('T_WATERF%d' % _f, t_water(_f)) for _f in range(1, NWATERF)] + [
    ('T_SPIKEFLOOR', t_spikefloor()),
    ('T_SKY', t_sky()),
    ('T_SKYTOP', t_flat(rgb(0.25, 0.45, 0.85))),
    ('T_SKYDUSK', t_sky(True)),
    ('T_ZIGDUSK', t_zigdusk()),
    ('T_VINES', t_vines()),
    ('T_BARK', t_bark()),
    ('T_FROND', t_frond()),
    ('T_CANOPY', t_canopy()),
    ('T_PALMBARK', t_palmbark()),
    ('T_PALMLEAF', t_palmleaf()),
    ('T_COCONUT', t_flat(rgb(0.36, 0.42, 0.12))),
    ('T_TORCH', s_torch()),
    ('T_FRUIT', s_fruit()),
    ('T_IDOL', s_idol()),
    ('T_DART', s_dart()),
    ('T_SPIKES', s_spikes()),
    ('T_SCALES', t_scales()),
    ('T_VINEBODY', t_vinebody()),
    ('T_LEAFY', t_leafy()),
    ('T_LEAF', t_leaf()),
    ('T_STONEBODY', t_blocks(121, (0.5, 0.52, 0.48), 0.45, 16, 16)),
    ('T_STONEDARK', t_blocks(122, (0.33, 0.35, 0.33), 0.25, 32, 32)),
    ('T_GLOWY', t_flat(rgb(1.0, 0.85, 0.15))),
    ('T_GLOWG', t_flat(rgb(0.75, 1.0, 0.3))),
    ('T_GLOWC', t_flat(rgb(0.35, 0.95, 1.0))),
    ('T_TONGUE', t_flat(rgb(0.85, 0.12, 0.2))),
    ('T_MACHETE', s_machete()),
    ('T_HEART', s_heart()),
    ('T_BAR', t_flat(rgb(0.85, 0.15, 0.12))),
    ('T_COIN', s_coin()),
    ('T_RELIC', s_relic()),
    ('T_TOTEM', s_totem()),
    ('T_HERB', s_herb()),
    ('T_WAYSTONE', s_waystone()),
    ('T_SLOT', s_slot()),
    ('T_BEAM', s_beam()),
    ('T_MUD', t_mud()),
    ('T_THORN', t_thorn()),
    ('T_FLAME', s_flame()),
    ('T_METAL', t_blocks(131, (0.55, 0.57, 0.6), 0.05, 64, 64)),
    ('T_PLANK', t_plank()),
    ('T_SPEAR', s_spear()),
    ('T_JAGUAR', t_jaguar()),
    ('T_BATFUR', t_fur(143, (0.3, 0.2, 0.14), (0.18, 0.12, 0.08))),
    ('T_BATWING', t_batwing()),
    ('T_SPIDER', t_spider()),
    ('T_MFUR', t_fur(145, (0.5, 0.45, 0.36), (0.36, 0.3, 0.22))),
    ('T_MFACE', t_flat(rgb(0.85, 0.55, 0.5))),
    ('T_SKIN', t_skin()),
    ('T_NSKIN', t_nskin()),
    ('T_CLOTH', t_cloth()),
    ('T_MASK', t_mask()),
    ('T_FEATHER', t_feather()),
    ('T_LEECH', t_leech()),
    ('T_LEECHM', t_flat(rgb(0.55, 0.15, 0.12))),
    ('T_GLOWR', t_flat(rgb(1.0, 0.2, 0.1))),
    ('T_WEB', t_flat(rgb(0.85, 0.85, 0.8))),
    ('T_DEER', t_fur(147, (0.62, 0.42, 0.24), (0.5, 0.33, 0.18))),
    ('T_DEERW', t_flat(rgb(0.9, 0.87, 0.8))),
    ('T_PARROT', t_fur(148, (0.88, 0.14, 0.08), (0.75, 0.1, 0.06))),
    ('T_PARROTW', t_fur(149, (0.15, 0.4, 0.9), (0.95, 0.8, 0.15))),
    ('T_BEAK', t_flat(rgb(0.88, 0.84, 0.72))),
    ('T_FISH', t_fish()),
    ('T_BUFFALO', t_fur(219, (0.3, 0.29, 0.28), (0.22, 0.21, 0.2))),
    ('T_HORN', t_fur(220, (0.62, 0.58, 0.5), (0.45, 0.42, 0.36))),
    ('T_HEN', t_fur(221, (0.62, 0.36, 0.16), (0.45, 0.24, 0.1))),
    ('T_COMB', t_flat(rgb(0.85, 0.1, 0.08))),
    ('T_FROG', t_spots(222, (0.3, 0.55, 0.15), (0.12, 0.25, 0.08))),
    ('T_FROGB', t_flat(rgb(0.85, 0.82, 0.55))),
    ('T_CARP', t_spots(223, (0.95, 0.95, 0.88), (1.0, 0.45, 0.08), cell=8, thresh=0.5)),
    ('T_BFLY', t_bfly()),
    ('T_THATCH', t_thatch()),
    ('T_ROOFTILE', t_rooftile()),
    ('T_BOARDS', t_boards()),
    ('T_DIRT', t_dirt()),
    ('T_CRATE', t_crate()),
    ('T_BANANA', t_banana()),
    ('T_TARO', t_taro()),
    ('T_BAMBOO', t_bamboo()),
    ('T_BAMBOOLEAF', t_bambooleaf()),
    ('T_BSTEM', t_fur(225, (0.36, 0.48, 0.18), (0.42, 0.34, 0.18))),
    ('T_BUDDHA', s_buddha()),
    ('T_LANTERN', s_lantern()),
    ('T_FOREST', t_forest()),
    ('T_DRYGRASS', t_drygrass()),
    ('T_JADE', s_jade()),
    ('T_SUNSTONE', s_sunstone()),
    ('T_SUNDISK', s_sundisk()),
    ('T_BRACELET', s_bracelet()),
    ('T_SOCKET', s_socket()),
    ('T_HELIC', t_helic()),
    ('T_BRACT', t_bract()),
    ('T_BROM', t_brom()),
    ('T_PEABLUE', t_peablue()),
    ('T_PEATRAIN', t_peatrain()),
    ('T_MOSS', t_moss()),
    ('T_STRATA', t_strata()),
    ('T_WETROCK', t_wetrock()),
] + [('T_WETROCKF%d' % _f, t_wetrock(_f)) for _f in range(1, NWATERF)] + [
    ('T_CAVEROCK', t_caverock()),
    ('T_CAVEFLOOR', t_cavefloor()),
    ('T_CAVEROOF', t_caveroof()),
    ('T_CRYSTAL', t_crystal()),
    ('T_MUSHCAP', t_mushcap()),
    ('T_OIL', t_oil()),
    ('T_CAVEFISH', t_cavefish()),
    ('T_MOTH', t_moth()),
    ('T_GEMS', s_gems()),
    ('T_SKULL', s_skull()),
    ('T_SILT', t_silt()),
    ('T_MURK', t_murk()),
    ('T_CROC', t_croc()),
    ('T_CROCB', t_flat(rgb(0.62, 0.6, 0.42))),
    ('T_DFLY', t_dfly()),
    ('T_DFLYB', t_flat(rgb(0.1, 0.55, 0.6))),
    ('T_REED', t_reed()),
    ('T_LILY', t_lily()),
    ('T_LOTUSF', t_lotusf()),
    ('T_DEADWOOD', t_deadwood()),
    ('T_SEAL', s_seal()),
    ('T_CROWN', s_crown()),
    ('T_COBBLE', t_cobble()),
    ('T_RUIN', t_ruin()),
    ('T_KMASK', s_kmask()),
    ('T_NECKLACE', s_necklace()),
    ('T_SHIELD', s_shield()),
]
TX = {n: i for i, (n, _) in enumerate(textures)}

# ---- the level: cells --------------------------------------------------------------------------

# each cell: a list of open intervals (lo, hi, attrs); attrs: floor, ceiling and wall
# textures (the wall's None: the solid side's material), the floor's surface byte
cells = [[[] for _ in range(H)] for _ in range(W)]
material = [[TX['T_CLIFF'] for _ in range(H)] for _ in range(W)]
OUT = dict(f='T_GRASS', c=None, w=None, s=0)
TERR = dict(f='T_STONEFLOOR', c=None, w=None, s=0)
HALL = dict(f='T_TILEFLOOR', c='T_CEIL', w='T_BRICK', s=0)
POOLA = dict(f='T_STONEFLOOR', c='T_CEIL', w='T_ZIGWALL', s=0)
SPIKE = dict(f='T_SPIKEFLOOR', c=None, w=None, s=2)
SHR = dict(f='T_CARVED', c='T_CARVED', w='T_CARVED', s=0)
CLIFFTOP = dict(f='T_GRASS', c=None, w=None, s=0, lm=False)


def open_box(x0, x1, y0, y1, lo, hi, at):
    # cells x0 <= x < x1, y0 <= y < y1 open from LO to HI
    for x in range(x0, x1):
        for y in range(y0, y1):
            cells[x][y].append((lo, hi, at))


def set_material(x0, x1, y0, y1, t):
    for x in range(x0, x1):
        for y in range(y0, y1):
            material[x][y] = TX[t]


# the DMZ: a band of dense jungle round a phase (DMZ cells wide on every side), that you
# can't go into, so the playable ground never ends at a bare wall: banks of undergrowth that
# rise toward the map's edge, trees standing in them (made with the foliage: DMZTREES). Paths
# cut through it (DMZPATHS: x0, x1, y0, y1, each a rectangle of open cells, their floor
# DMZFLOOR): the way in, where the player starts, and the way out. The phase's build_level
# calls dmz_build() after laying out the rest; DMZDIST[x][y] is a cell's distance into the
# band from the nearest open cell (0: not in it)
DTOP = dict(f='T_LEAFY', c=None, w=None, s=0, lm=False)
DMZTREES = []               # (x, y, z (its foot: the undergrowth's top), kind (0 broadleaf, 1 palm))
DMZBUSH = []                # (x, y, z, size): lumps of leaves at the undergrowth's foot
DMZDIST = None


def in_dmz(x, y):
    D = globals().get('DMZ', 0)
    return x < D or x >= W - D or y < D or y >= H - D


def dmz_build(floor=None, seed=4242):
    global DMZDIST
    D = DMZ
    floor = floor or dict(f='T_GRASS', c=None, w=None, s=0)
    paths = globals().get('DMZPATHS', [])
    onpath = set()
    for (x0, x1, y0, y1) in paths:
        for x in range(x0, x1):
            for y in range(y0, y1):
                onpath.add((x, y))
    # each band cell's distance (Chebyshev) from the nearest open cell outside the band or on
    # a path
    INF = 99
    dist = [[0 if not in_dmz(x, y) or (x, y) in onpath else INF for y in range(H)] for x in range(W)]
    fr = [(x, y) for x in range(W) for y in range(H) if dist[x][y] == 0]
    while fr:
        nx_ = []
        for (x, y) in fr:
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    a, b = x + dx, y + dy
                    if 0 <= a < W and 0 <= b < H and dist[a][b] > dist[x][y] + 1:
                        dist[a][b] = dist[x][y] + 1
                        nx_.append((a, b))
        fr = nx_
    DMZDIST = dist
    r = random.Random(seed)
    # the undergrowth's height: low banks by the open ground (in patches), higher behind, a
    # wall of green at the back
    patch = {}
    for x in range(W):
        for y in range(H):
            if (x, y) in onpath:
                cells[x][y] = [(0, ZTOP, floor)]
                continue
            if not in_dmz(x, y):
                continue
            d = dist[x][y]
            key = (x // 3, y // 3, min(d, 6) // 3)
            if key not in patch:
                patch[key] = r.random()
            p = patch[key]
            if d <= 2:
                h = 2.6 + 1.0 * p
            elif d <= 5:
                h = 4.2 + 1.2 * p
            else:
                h = 7.5
            cells[x][y] = [(round(h, 1), ZTOP, DTOP)]
            material[x][y] = TX['T_LEAFY']
    # the trees in it: thick near the open ground, fewer behind (their crowns over the banks),
    # and lumps of leaves along the banks' feet
    for x in range(W):
        for y in range(H):
            if not in_dmz(x, y) or (x, y) in onpath:
                continue
            d = dist[x][y]
            if d > 6:
                continue
            z = cells[x][y][0][0]
            pr = 0.15 if d <= 2 else 0.05
            if r.random() < pr:
                DMZTREES.append((x + r.uniform(0.2, 0.8), y + r.uniform(0.2, 0.8), z, 1 if r.random() < 0.28 else 0))
            if d == 1:
                for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    a, b = x + dx, y + dy
                    if 0 <= a < W and 0 <= b < H and dist[a][b] == 0:
                        c = cells[a][b]
                        fz = min(i[0] for i in c) if c else 0
                        for k_ in range(1 if r.random() < 0.75 else 0):
                            px_ = x + 0.5 + dx * 0.5 + (r.uniform(-0.45, 0.45) if dy else 0)
                            py_ = y + 0.5 + dy * 0.5 + (r.uniform(-0.45, 0.45) if dx else 0)
                            DMZBUSH.append((px_, py_, fz - 0.1, r.uniform(0.55, 1.0)))
                if r.random() < 0.3:        # (and lumps along its top, so its edge isn't straight)
                    DMZBUSH.append((x + r.uniform(0.2, 0.8), y + r.uniform(0.2, 0.8), z - 0.5, r.uniform(0.7, 1.1)))


# boxes the phase's props add that block the light as the solid cells do (a house's thin
# walls: wall() in village.py): x0, x1, y0, y1, z0, z1
OCC = []

# the phase's level (ziggurat.py, ...): its cells, its materials, the pool
build_level()


def merged(x, y):
    # the cell's open intervals, merged, each with the attrs of its floor's and ceiling's
    # source, and the wall's (the lowest source with a wall texture)
    iv = sorted(cells[x][y], key=lambda t: t[0])
    out = []
    for lo, hi, at in iv:
        if out and lo <= out[-1][1] + 1e-9:
            p = out[-1]
            if hi > p[1]:
                out[-1] = (p[0], hi, p[2], at, p[4] or at.get('w'))
        else:
            out.append((lo, hi, at, at, at.get('w')))
    return out                                  # (lo, hi, floor attrs, ceiling attrs, wall tex)


M = [[merged(x, y) for y in range(H)] for x in range(W)]


def openings(x, y):
    # (beyond the map's edge: as the edge, so the cliffs' tops end there under the sky)
    x, y = min(max(x, 0), W - 1), min(max(y, 0), H - 1)
    return [(lo, hi) for (lo, hi, _, _, _) in M[x][y]]


def subtract(a, b, iv):
    # the parts of [a, b] not covered by the intervals IV
    parts = [(a, b)]
    for lo, hi in iv:
        nxt = []
        for p0, p1 in parts:
            if hi <= p0 or lo >= p1:
                nxt.append((p0, p1))
            else:
                if lo > p0:
                    nxt.append((p0, lo))
                if hi < p1:
                    nxt.append((hi, p1))
        parts = nxt
    return [(p0, p1) for (p0, p1) in parts if p1 - p0 > 1e-6]


# ---- the faces -----------------------------------------------------------------------------------

quads = []                  # dict(p0, e1, e2, tex, light, lm, kind, surf)


def quad(p0, e1, e2, t, kind='level', lm=True, light=255, surf=0, uvmode='world', tri=False):
    # (tri: the triangle p0, p0 + e1, p0 + e2 alone)
    quads.append({'p0': np.array(p0, float), 'e1': np.array(e1, float), 'e2': np.array(e2, float),
                  'tex': t if isinstance(t, int) else TX[t], 'kind': kind, 'lm': lm, 'light': light,
                  'surf': surf, 'uvmode': uvmode, 'tri': tri})


def ball(r, t, **k):
    # a rough ball round (0, 0, 0): an icosahedron, each face cut in 4, pushed out to r and a
    # little lumpy
    ph = (1 + 5 ** 0.5) / 2
    v = [np.array(a, float) for a in ((-1, ph, 0), (1, ph, 0), (-1, -ph, 0), (1, -ph, 0), (0, -1, ph), (0, 1, ph),
                                      (0, -1, -ph), (0, 1, -ph), (ph, 0, -1), (ph, 0, 1), (-ph, 0, -1), (-ph, 0, 1))]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
         (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10),
         (8, 6, 7), (9, 8, 1)]
    # (the lumps: one per corner, the same for every triangle that shares it, by its way out;
    # drawn afresh for each triangle they had left cracks you could see through)
    lumps = {}

    def out(p):
        n = p / np.linalg.norm(p)
        key = tuple(np.round(n, 5))
        if key not in lumps:
            lumps[key] = random.Random(hash(key) & 0xffffffff ^ 91).uniform(0.92, 1.05)
        return n * r * lumps[key]
    for (a, b, c) in f:
        A, B, C = v[a], v[b], v[c]
        AB, BC, CA = (A + B) / 2, (B + C) / 2, (C + A) / 2
        for (p, q_, w) in ((A, AB, CA), (AB, B, BC), (CA, BC, C), (AB, BC, CA)):
            p, q_, w = out(p), out(q_), out(w)
            if np.dot(np.cross(q_ - p, w - p), p + q_ + w) < 0:
                q_, w = w, q_
            quad(p, q_ - p, w - p, t, tri=True, **k)


def face(axis, sign, c, r1, r2, t, **k):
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
    f = faces.split()
    if '+x' in f: face(0, 1, x1, (y0, y1), (z0, z1), t, **k)
    if '-x' in f: face(0, -1, x0, (y0, y1), (z0, z1), t, **k)
    if '+y' in f: face(1, 1, y1, (z0, z1), (x0, x1), t, **k)
    if '-y' in f: face(1, -1, y0, (z0, z1), (x0, x1), t, **k)
    if '+z' in f: face(2, 1, z1, (x0, x1), (y0, y1), t, **k)
    if '-z' in f: face(2, -1, z0, (x0, x1), (y0, y1), t, **k)


def greedy(grid):
    # grid: dict (x, y) -> key; rectangles of equal keys: (x0, y0, x1, y1, key)
    left = dict(grid)
    out = []
    for y in range(H):
        for x in range(W):
            k = left.get((x, y))
            if k is None:
                continue
            x1 = x + 1
            while left.get((x1, y)) == k:
                x1 += 1
            y1 = y + 1
            while all(left.get((i, y1)) == k for i in range(x, x1)):
                y1 += 1
            for j in range(y, y1):
                for i in range(x, x1):
                    del left[(i, j)]
            out.append((x, y, x1, y1, k))
    return out


# floors and ceilings, merged by height, texture and surface
floors, ceils = {}, {}
for x in range(W):
    for y in range(H):
        for (lo, hi, fa, ca, _) in M[x][y]:
            floors.setdefault((lo, fa['f'], fa['s'], fa.get('lm', True)), {})[(x, y)] = 1
            if hi < ZTOP - 1e-6 and ca.get('c'):
                ceils.setdefault((hi, ca['c']), {})[(x, y)] = 1
for (z, t, s, lm), g in floors.items():
    for (x0, y0, x1, y1, _) in greedy(g):
        face(2, 1, z, (x0, x1), (y0, y1), t, surf=s, lm=lm, light=200)
for (z, t), g in ceils.items():
    for (x0, y0, x1, y1, _) in greedy(g):
        face(2, -1, z, (x0, x1), (y0, y1), t)

# walls: along each boundary line, runs of cells with the same face
DIRS = [(1, 0), (-1, 0), (0, 1), (0, -1)]
for (dx, dy) in DIRS:
    runs = {}
    for x in range(W):
        for y in range(H):
            nb = openings(x + dx, y + dy)
            for (lo, hi, fa, ca, wt) in M[x][y]:
                for (a, b) in subtract(lo, hi, nb):
                    nx, ny = x + dx, y + dy
                    mat = material[nx][ny] if 0 <= nx < W and 0 <= ny < H else TX['T_CLIFF']
                    t = TX[wt] if wt else mat
                    lm = not (mat == TX['T_CLIFF'] and not wt)
                    line = (x + (dx > 0)) if dx else (y + (dy > 0))
                    along = y if dx else x
                    runs.setdefault((line, a, b, t, lm), []).append(along)
    for (line, a, b, t, lm), al in runs.items():
        al.sort()
        i = 0
        while i < len(al):
            j = i
            while j + 1 < len(al) and al[j + 1] == al[j] + 1:
                j += 1
            s0, s1 = al[i], al[j] + 1
            if dx:
                face(0, -dx, line, (s0, s1), (a, b), t, lm=lm, light=170)
            else:
                face(1, -dy, line, (a, b), (s0, s1), t, lm=lm, light=170)
            i = j + 1

# the phase's own boxes (the altar)
build_props()
# the torches held up: each is moved to just off the nearest wall within a unit (at its
# handle's height) and held there by an iron arm; with no wall that near, it stands on an
# iron pole (TORCHMOUNTS: x, y, z, the wall's way (dx, dy) or None, and the floor; drawn
# with the foliage). (They had floated in the air.)


def _solid_at(x, y, z):
    xi, yi = int(math.floor(x)), int(math.floor(y))
    if not (0 <= xi < W and 0 <= yi < H):
        return True
    return not any(lo <= z < hi for (lo, hi, _a) in cells[xi][yi])


TORCHMOUNTS = []
for _i, (_tx, _ty, _tz) in enumerate(torches):
    _hz = _tz - 0.5
    _best = None
    for (_dx, _dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        for _k in range(1, 21):
            if _solid_at(_tx + _dx * 0.05 * _k, _ty + _dy * 0.05 * _k, _hz):
                if _best is None or 0.05 * _k < _best[0]:
                    _best = (0.05 * _k, _dx, _dy)
                break
    _fl = max([lo for (lo, hi, _a) in cells[int(_tx)][int(_ty)] if lo <= _hz] or [_tz - 1.5])
    if _best is not None:
        _d, _dx, _dy = _best
        if _d > 0.3:            # (to just off the wall)
            _tx, _ty = _tx + _dx * (_d - 0.3), _ty + _dy * (_d - 0.3)
            torches[_i] = (_tx, _ty, _tz)
        TORCHMOUNTS.append((_tx, _ty, _tz, (_dx, _dy), _fl))
    else:
        TORCHMOUNTS.append((_tx, _ty, _tz, None, _fl))
if __import__('os').environ.get('TORCHES'):
    for _m in TORCHMOUNTS:
        print('torch', _m)
# the hazards (the phase's hazards list): fire, steam vents, currents, thorn bushes; and the
# pressure plates (plates: x0, x1, y0, y1, z). A thorn bush is a box of thorns in the level,
# a vent a dark patch on the floor, a plate a slab a little above it
hazards = globals().get('hazards', [])
plates = globals().get('plates', [])
VOIDZ = globals().get('VOIDZ', -10.0)       # below this: fallen out of the world (a pit)
for hz in hazards:
    if hz['kind'] == 'thorns':
        box(hz['x'] - hz['rx'], hz['x'] + hz['rx'], hz['y'] - hz['ry'], hz['y'] + hz['ry'], hz['z'],
            hz['z'] + hz['h'], 'T_THORN', faces='+x -x +y -y +z', light=170)
    elif hz['kind'] == 'vent':
        face(2, 1, hz['z'] + 0.02, (hz['x'] - 0.35, hz['x'] + 0.35), (hz['y'] - 0.35, hz['y'] + 0.35),
             'T_STONEDARK', light=120)
for (x0, x1, y0, y1, z) in plates:
    box(x0, x1, y0, y1, z, z + 0.04, 'T_CARVED', faces='+x -x +y -y +z', light=200)
# fires that burn from the start light the level, as the torches do
firelights = [(hz['x'], hz['y'], hz['z'] + hz.get('h', 1.0) * 0.6) for hz in hazards
              if hz['kind'] == 'fire' and not hz.get('trig') and not hz.get('spread')]
nlevel_quads = len(quads)

# ---- the light -----------------------------------------------------------------------------------

NSPAN = max(4, max(len(M[x][y]) for x in range(W) for y in range(H)))     # (the most open spans in a cell)
lo_a = np.full((NSPAN, W, H), np.inf)
hi_a = np.full((NSPAN, W, H), -np.inf)
for x in range(W):
    for y in range(H):
        for k, (lo, hi, *_r) in enumerate(M[x][y]):
            lo_a[k, x, y], hi_a[k, x, y] = lo, (hi if hi < ZTOP - 1e-6 else 1e9)


# the occluders, in a grid of tenths of a unit (each padded a twentieth all round, so a ray's
# steps can't pass through a thin wall)
OCCR, OCCZ0 = 10, -1.0
occg = None
if OCC:
    OCCNZ = int((max(b[5] for b in OCC) + 0.2 - OCCZ0) * OCCR) + 1
    occg = np.zeros((W * OCCR, H * OCCR, OCCNZ), bool)
    for (x0, x1, y0, y1, z0, z1) in OCC:
        i0, i1 = int(math.floor((x0 - 0.05) * OCCR)), int(math.ceil((x1 + 0.05) * OCCR))
        j0, j1 = int(math.floor((y0 - 0.05) * OCCR)), int(math.ceil((y1 + 0.05) * OCCR))
        k0, k1 = int(math.floor((z0 - OCCZ0) * OCCR)), int(math.ceil((z1 - OCCZ0) * OCCR))
        occg[max(0, i0):i1, max(0, j0):j1, max(0, k0):k1] = True


def solid(p):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    cx, cy = np.floor(x).astype(int), np.floor(y).astype(int)
    inb = (cx >= 0) & (cy >= 0) & (cx < W) & (cy < H)
    cx, cy = np.clip(cx, 0, W - 1), np.clip(cy, 0, H - 1)
    op = np.zeros(len(p), bool)
    for k in range(NSPAN):
        op |= (lo_a[k, cx, cy] <= z) & (z < hi_a[k, cx, cy])
    if occg is not None:
        ox = np.clip((x * OCCR).astype(int), 0, W * OCCR - 1)
        oy = np.clip((y * OCCR).astype(int), 0, H * OCCR - 1)
        oz = ((z - OCCZ0) * OCCR).astype(int)
        inz = (oz >= 0) & (oz < occg.shape[2])
        op &= ~(inz & occg[ox, oy, np.clip(oz, 0, occg.shape[2] - 1)])
    return inb & ~op & (z < ZTOP + 50)


def blocked(pts, dirs, dist, step=0.15):
    b = np.zeros(len(pts), bool)
    t = 0.12
    maxd = dist.max() if len(dist) else 0
    while t < maxd:
        m = (t < dist) & ~b
        if m.any():
            idx = np.nonzero(m)[0]
            b[idx] |= solid(pts[idx] + dirs[idx] * t)
        t += step
    return b


# (the sun, the torches, the ambient light: the phase's SUN, torches, AMB)


def light_at(pts, nrm):
    # the light (0-1+) at points with normals (None: a point lit from all round)
    n = len(pts)
    L = np.full(n, AMB)
    lam_s = np.full(n, 0.75) if nrm is None else np.maximum(0, nrm @ SUN)
    # the sky: open straight up
    up = np.tile(np.array((0, 0, 1.0)), (n, 1))
    sky = ~blocked(pts, up, np.full(n, ZTOP + 1 - pts[:, 2].min()), 0.3)
    skyw = np.full(n, 0.4) if nrm is None else 0.32 + 0.18 * np.maximum(0, nrm[:, 2])
    L += np.where(sky, skyw, 0)
    m = lam_s > 0
    sd = np.tile(SUN, (n, 1))
    sunlit = np.zeros(n, bool)
    if m.any():
        idx = np.nonzero(m)[0]
        sunlit[idx] = ~blocked(pts[idx], sd[idx], np.full(len(idx), 30.0), 0.2)
    L += np.where(sunlit, 0.85 * lam_s, 0)
    for tp in torches + firelights + globals().get('GLOWS', []):     # (GLOWS: lights with no flame)
        tp = np.array(tp)
        dv = tp - pts
        dist = np.maximum(np.linalg.norm(dv, axis=1), 1e-4)
        near = dist < 7
        if not near.any():
            continue
        idx = np.nonzero(near)[0]
        dirs = dv[idx] / dist[idx, None]
        lam = np.full(len(idx), 0.8) if nrm is None else np.maximum(0, np.sum(dirs * nrm[idx], axis=1))
        ok = lam > 0
        bl = np.ones(len(idx), bool)
        if ok.any():
            j = np.nonzero(ok)[0]
            bl[j] = blocked(pts[idx[j]], dirs[j], dist[idx[j]] - 0.15, 0.12)
        fall = 1 / (1 + (dist[idx] / 3.0) ** 2)
        L[idx] += np.where(~bl, 1.3 * lam * fall, 0)
    mk = globals().get('MURK')          # (the swamp: under its water, darker the deeper: MURK is
    if mk:                              # the surface, how fast it darkens, the least it keeps)
        d = np.maximum(0, mk[0] - pts[:, 2])
        L = L * (mk[2] + (1 - mk[2]) * np.exp(-mk[1] * d))
    return L


def uv_of(q, p):
    n = np.cross(q['e1'], q['e2'])
    ax = int(np.argmax(np.abs(n)))
    s = 1 if n[ax] > 0 else -1
    x, y, z = p
    if ax == 2:
        return x * TPU, -y * TPU
    if ax == 0:
        return s * y * TPU, -z * TPU
    return -s * x * TPU, -z * TPU


lmq = [q for q in quads[:nlevel_quads] if q['lm']]
for q in lmq:
    l1, l2 = np.linalg.norm(q['e1']), np.linalg.norm(q['e2'])
    q['lw'] = int(math.ceil(l1 * LMD)) + 2
    q['lh'] = int(math.ceil(l2 * LMD)) + 2
order = sorted(lmq, key=lambda q: -q['lh'])
# packed in shelves, in as many atlases of 1024 x 1024 as it takes (a big phase needs more than
# one: each triangle names its own light map's texture); the last as tall as it needs
LMMAXH = 1024
x = y = shelf = page = 0
for q in order:
    if q['lw'] > LMW or q['lh'] > LMMAXH:
        raise SystemExit('light map: a face too big')
    if x + q['lw'] > LMW:
        x = 0
        y += shelf
        shelf = 0
    if y + q['lh'] > LMMAXH:
        page += 1
        x = y = shelf = 0
    q['lx'], q['ly'], q['lpage'] = x, y, page
    x += q['lw']
    shelf = max(shelf, q['lh'])
NLM = page + 1
lmh = 1
while lmh < y + shelf:
    lmh *= 2
lmhs = [LMMAXH] * (NLM - 1) + [lmh]
atlas = np.zeros((NLM * LMMAXH, LMW), np.uint8)
pts, nrm, where = [], [], []
for q in lmq:
    l1, l2 = np.linalg.norm(q['e1']), np.linalg.norm(q['e2'])
    u1, u2 = q['e1'] / l1, q['e2'] / l2
    n = np.cross(u1, u2)
    for j in range(q['lh']):
        t = min(max((j - 1 + 0.5) / LMD, 0.02), l2 - 0.02)
        for i in range(q['lw']):
            s = min(max((i - 1 + 0.5) / LMD, 0.02), l1 - 0.02)
            pts.append(q['p0'] + u1 * s + u2 * t + n * (0.08 if occg is not None else 0.03))
            nrm.append(n)
            where.append((q['lpage'] * LMMAXH + q['ly'] + j, q['lx'] + i))
pts, nrm = np.array(pts), np.array(nrm)
vals = np.clip(light_at(pts, nrm) * 230, 0, 255).astype(np.uint8)
w_ = np.array(where)
atlas[w_[:, 0], w_[:, 1]] = vals
LMTEX = len(textures)
for k in range(NLM):
    textures.append(('T_LIGHTMAP', (LMW, lmhs[k], 2, atlas[k * LMMAXH:k * LMMAXH + lmhs[k]].flatten().tolist())))
TX['T_LIGHTMAP'] = LMTEX

# the light grid: a byte per cell and per half unit of height (-3 to 16), for the movers
# and the sprites (enemies take the light where they are)
# (the phase's GRIDZ0 moves it down; its LIGHTOFF, LIGHTMIN: the grid's and the foliage's
# light added and least, 20 and 30, a dark cave's 0 and 0, so its rocks don't glow)
GZ0, GZN = globals().get('GRIDZ0', -3.0), 38
LIGHTOFF, LIGHTMIN = globals().get('LIGHTOFF', 20), globals().get('LIGHTMIN', 30)
gp = np.array([(x + 0.5, y + 0.5, GZ0 + (k + 0.5) * 0.5) for k in range(GZN) for y in range(H) for x in range(W)])
gl = light_at(gp, None)
lightgrid = bytes(np.clip(gl * 220 + LIGHTOFF, LIGHTMIN, 255).astype(np.uint8))


def light_here(x, y, z):
    k = int((z - GZ0) / 0.5)
    k = max(0, min(GZN - 1, k))
    x, y = max(0, min(W - 1, int(x))), max(0, min(H - 1, int(y)))
    return lightgrid[(k * H + y) * W + x]


# ---- the movers -------------------------------------------------------------------------------
# kind 0 a gate (sinks when the idols are found), 1 a crusher, 2 a platform, 3 vines (cut),
# 4 a falling thing (a rock, a coconut: set off by the trigger, falls once), 5 a rolling
# boulder (set off, rolls along x or y), 6 a swinging log or blade (about a pivot), 7 a
# collapsing plank or floor (gives way after you step on it), 8 a cover of leaves over a pit
# (you fall through it; it falls in), 9 a rope bridge's half rocking, 10 a dead tree toppling
# (set off, it creaks, falls about its foot, the pivot: dirn 0 about y, a plus spin toward +x;
# 1 about x, a plus spin toward -y; it lands on its length, its size across). Kinds 5, 6, 9
# and 10 are made round (0, 0, 0): their matrix
# puts them in place (x, y, z, the pivot for a swing); the rest are made where they are and
# move up and down. trig: x, y, radius (set off within it); size: half its size across (a
# boulder's radius; a swing: along its swing, and trig's x across it); length: a boulder's
# path, a swing's arm (pivot to the part that hits); speed: a boulder's (a second); spin: a
# swing's amplitude (degrees); dirn: a boulder's way (0 +x, 1 -x, 2 +y, 3 -y), a swing's (0
# across x, 1 across y); delay (ticks) after the trigger; rate: a swing's period (seconds)
movers = []


def mover(kind, quads_fn, x, y, zlo, zhi, closed, need=0, phase=0, slots=None, trig=(0, 0, 0), size=1.0,
          length=0.0, speed=0.0, spin=0.0, dirn=0, dmg=0, delay=0, rate=0.0, surf=0):
    first = len(quads)
    quads_fn()
    local = kind in (5, 6, 9, 10)
    m = [1, 0, 0, x if local else 0, 0, 1, 0, y if local else 0, 0, 0, 1, closed]
    spinv, ratev = 0, 0
    if kind == 5:                       # (a binary angle a unit rolled, signed by the way)
        spinv = int(round(65536 / (2 * math.pi * size))) * (1, -1, -1, 1)[dirn]
        speed = speed / 60
    elif kind in (6, 9):                # (9: a rope bridge rocking, spin its amplitude, rate its period)
        spinv = int(round(spin * 65536 / 360))
        ratev = int(round(65536 / (rate * 60)))
    elif kind == 10:                    # (a dead tree toppling: spin the angle it falls, rate the
        spinv = int(round(spin * 65536 / 360))      # seconds it takes, in ticks)
        ratev = int(round(rate * 60))
        speed = 1.0 / (rate * 60)
    movers.append(dict(kind=kind, q0=first, q1=len(quads), x=x, y=y, zlo=zlo, zhi=zhi, z=closed,
                       need=need, phase=phase, light=light_here(x, y, (zlo if kind == 4 else closed) + 1), mat=m,
                       trig=trig, size=size,
                       length=length, speed=speed, spin=spinv, dirn=dirn, dmg=dmg, delay=delay, rate=ratev,
                       surf=surf))


def gate_quads(x0, x1, y0, y1, h):
    return lambda: box(x0, x1, y0, y1, 0, h, 'T_CARVED', kind='mover', lm=False,
                       light=255, uvmode='local')


def block_quads(x0, x1, y0, y1, h, t='T_ZIGWALL'):
    return lambda: box(x0, x1, y0, y1, 0, h, t, kind='mover', lm=False, light=255, uvmode='local')


def vine_quads(x0, x1, y, z0, z1):
    return lambda: face(1, -1, y, (z0, z1), (x0, x1), 'T_VINES', kind='vine', lm=False, light=255,
                        uvmode='local')


build_movers()
for mv in movers:
    if mv['kind'] == 2:
        mv['light'] = light_here(mv['x'], mv['y'], 7.5)

# ---- the vertices and triangles ---------------------------------------------------------------

verts = []
lvl_tris, water_tris = [], []
mov_tris = []               # per mover
coll = []                   # (a, b, c, surface)


def emit(q, out):
    base = len(verts)
    cs = [q['p0'], q['p0'] + q['e1'], q['p0'] + q['e1'] + q['e2'], q['p0'] + q['e2']]
    verts.extend(cs)
    l1, l2 = np.linalg.norm(q['e1']), np.linalg.norm(q['e2'])
    st = [(0, 0), (l1, 0), (l1, l2), (0, l2)]
    for (i, j, k) in ([(0, 1, 3)] if q.get('tri') else [(0, 1, 2), (0, 2, 3)]):
        e = {'v': (base + i, base + j, base + k), 'tex': q['tex'], 'light': q['light'], 'lm': q['lm'],
             'surf': q['surf'], 'uv': [uv_of(q, cs[m]) for m in (i, j, k)], 'lpage': q.get('lpage', 0)}
        if q['uvmode'] == 'local':
            e['uv'] = [(st[m][0] * TPU, st[m][1] * TPU) for m in (i, j, k)]
        if q['lm']:
            e['lmuv'] = [(q['lx'] + 1 + st[m][0] * LMD, q['ly'] + 1 + st[m][1] * LMD) for m in (i, j, k)]
        out.append(e)


# (the water's light: the phase's WATERLIGHT, a dark cave's lake dim)
WATERLIGHT = globals().get('WATERLIGHT', 200)
hid_tris = []                           # (kind 'hidden': in the collision mesh, not drawn: a
for q in quads[:nlevel_quads]:          # swaying bridge's deck, stood on while its picture rocks)
    emit(q, hid_tris if q['kind'] == 'hidden' else lvl_tris)
# the water: two-sided, translucent; in the collision mesh as a surface that doesn't block
if POOL:                    # (drawn at WATERSHOW if the phase has one: the swamp's water is drawn
    # at its top, but you swim only where it is deeper than your waist, WATERZ)
    face(2, 1, globals().get('WATERSHOW', WATERZ), (POOL[0], POOL[1]), (POOL[2], POOL[3]), 'T_WATER', kind='water',
         lm=False, light=WATERLIGHT)
    emit(quads[-1], water_tris)
else:
    POOL, WATERZ = (0, 0, 0, 0), -1000.0         # (no pool: nowhere is under water)
# the shallows (the phase's SHALLOWS: x0, x1, y0, y1, z): knee-deep water over a wading floor
# (its surface byte 4), drawn as the pool's is; you walk in it, not swim
for (x0, x1, y0, y1, z) in globals().get('SHALLOWS', []):
    face(2, 1, z, (x0, x1), (y0, y1), 'T_WATER', kind='water', lm=False, light=WATERLIGHT - 10)
    emit(quads[-1], water_tris)
# waterfalls (the phase's FALLS: axis, sign, c, r1, r2 as face's): sheets of water drawn as the
# pool is, not in the collision mesh (you pass through them)
falls_tris = []
for (ax_, sg_, c_, r1_, r2_) in globals().get('FALLS', []):
    face(ax_, sg_, c_, r1_, r2_, 'T_WATER', kind='water', lm=False, light=235)
    emit(quads[-1], falls_tris)
    face(ax_, -sg_, c_, r1_, r2_, 'T_WATER', kind='water', lm=False, light=235)
    emit(quads[-1], falls_tris)
nlevel_verts = len(verts)
for mv in movers:
    mv['v0'] = len(verts)
    tl = []
    for q in quads[mv['q0']:mv['q1']]:
        q['light'] = mv['light']
        emit(q, tl)
    mv['nv'] = len(verts) - mv['v0']
    mov_tris.append(tl)
for t in lvl_tris:
    coll.append(t['v'] + (t['surf'],))
for t in water_tris:
    coll.append(t['v'] + (0x81,))
water_tris += falls_tris
for t in hid_tris:
    coll.append(t['v'] + (t['surf'],))
# the trees' and palms' trunks: collision only (the phase's trees, palms)
for (tx, ty) in palms:
    assert cells[int(tx)][int(ty)] and min(c[0] for c in cells[int(tx)][int(ty)]) <= 0, (tx, ty, cells[int(tx)][int(ty)])
for (tx, ty, tz, r) in [(a, b, 0.0, 0.22) for (a, b) in trees + palms] + \
        [(a, b, c, 0.4) for (a, b, c) in globals().get('BAMBOO', [])] + \
        [(a, b, c, 0.12) for (a, b, c) in globals().get('BANANAS', [])] + \
        [(a, b, c, 0.12) for (a, b, c) in globals().get('TREEFERNS', [])] + \
        list(globals().get('TRUNKS', [])):         # (TRUNKS: the phase's own, x, y, z, half width)
    base = len(verts)
    for (dx, dy) in ((-r, -r), (r, -r), (r, r), (-r, r)):
        verts.append(np.array((tx + dx, ty + dy, tz)))
        verts.append(np.array((tx + dx, ty + dy, tz + 4.0)))
    for i in range(4):
        a, b = base + 2 * i, base + 2 * ((i + 1) % 4)
        coll.append((a, b, b + 1, 0))
        coll.append((a, b + 1, a + 1, 0))
for fa in globals().get('FALLEN', []):         # (a fallen trunk: a box along it; slippery: its top surface 5)
    x0, y0, x1, y1, z, rad = fa[:6]
    sf_ = 5 if len(fa) > 6 and fa[6] else 0
    d_ = np.array((x1 - x0, y1 - y0, 0.0))
    d_ /= np.linalg.norm(d_)
    s_ = np.array((-d_[1], d_[0], 0.0)) * rad
    base = len(verts)
    for (p_, q_) in (((x0, y0, z), -1), ((x1, y1, z), -1), ((x1, y1, z), 1), ((x0, y0, z), 1)):
        c_ = np.array(p_) + s_ * q_
        verts.append(c_)
        verts.append(c_ + (0, 0, 2 * rad))
    for i in range(4):
        a, b = base + 2 * i, base + 2 * ((i + 1) % 4)
        coll.append((a, b, b + 1, sf_))      # (the sides too: a box landing on the top meets
        coll.append((a, b + 1, a + 1, sf_))  # their top edges as soon, and either may be reported)
    coll.append((base + 1, base + 3, base + 5, sf_))    # (its top, to stand on)
    coll.append((base + 1, base + 5, base + 7, sf_))
for i, mv in enumerate(movers):
    mv['c0'] = len(coll)
    for t in (mov_tris[i] if mv['kind'] != 6 else []):     # (a swinging log or blade: not solid,
        coll.append(t['v'] + (mv['surf'],))                 # its blow is its own test: else it can
                                                            # scoop you up and carry you)
    mv['cn'] = len(coll) - mv['c0']


def tribytes(t, vbase, flags, dflags):
    b = struct.pack('<HHHH', t['v'][0] - vbase, t['v'][1] - vbase, t['v'][2] - vbase, t['tex'])
    for (u, v) in t['uv']:
        b += struct.pack('<II', fx(u), fx(v))
    f = flags | (4 if t['lm'] else 0)
    b += struct.pack('<BBBB', dflags, f, t['light'], 0)
    if t['lm']:
        b += struct.pack('<HH', LMTEX + t['lpage'], 0)
        for (u, v) in t['lmuv']:
            b += struct.pack('<II', fx(u), fx(v))
    return b


# the sky: a dome round the player (the program moves it with them each frame), not lit,
# behind everything; two-sided, so which way round doesn't matter. Rings of SKYN corners
# from below the horizon up to a point overhead; the texture's rows run from its bottom
# (127, the horizon) up to its top (the zenith, clear blue), and it goes round 4 times
SKYR, SKYZ, SKYN = 60.0, 0.0, 16
SKYE = [-25, 0, 6, 13, 21, 31, 43, 57, 72]          # the rings' heights, degrees
sky_v, sky_t = [], []
SKYTEX = globals().get('SKYTEX', 'T_SKY')          # (the phase's sky: T_SKYDUSK at dusk)
for e in SKYE:
    for k in range(SKYN):
        a_ = 2 * math.pi * k / SKYN
        sky_v.append((SKYR * math.cos(math.radians(e)) * math.cos(a_),
                      SKYR * math.cos(math.radians(e)) * math.sin(a_), SKYZ + SKYR * math.sin(math.radians(e))))
sky_v.append((0.0, 0.0, SKYZ + SKYR))
SKYTOP_V = len(sky_v) - 1


def sky_vt(e):
    return 127.5 if e <= 0 else 0.5 + 127 * (1 - e / 90.0) ** 1.2


for r in range(len(SKYE) - 1):
    for k in range(SKYN):
        k1 = (k + 1) % SKYN
        a0, a1 = r * SKYN + k, r * SKYN + k1
        b0, b1 = (r + 1) * SKYN + k, (r + 1) * SKYN + k1
        u0, u1 = 1024.0 * k / SKYN, 1024.0 * (k + 1) / SKYN
        v0, v1 = sky_vt(SKYE[r]), sky_vt(SKYE[r + 1])
        sky_t.append(((a0, a1, b1), [(u0, v0), (u1, v0), (u1, v1)], TX[SKYTEX]))
        sky_t.append(((a0, b1, b0), [(u0, v0), (u1, v1), (u0, v1)], TX[SKYTEX]))
r = len(SKYE) - 1
for k in range(SKYN):
    k1 = (k + 1) % SKYN
    u0, u1 = 1024.0 * k / SKYN, 1024.0 * (k + 1) / SKYN
    v0 = sky_vt(SKYE[r])
    sky_t.append(((r * SKYN + k, r * SKYN + k1, SKYTOP_V), [(u0, v0), (u1, v0), ((u0 + u1) / 2, 0.5)], TX[SKYTEX]))

# (SKYZIG: a far ziggurat on the horizon, drawn with the sky, after it: its direction (degrees,
# 90 north), its width and height at the sky's radius; tiers of its near face, its stair and
# the shrine on top, back to front: the player is always at the dome's middle, so only the
# faces toward them are seen)
if globals().get('SKYZIG'):
    _za, _zw, _zh = SKYZIG
    _d = np.array((math.cos(math.radians(_za)), math.sin(math.radians(_za)), 0.0))
    _sd = np.array((-_d[1], _d[0], 0.0))
    _R = SKYR * 0.9
    _ztier = 6

    def _skyquad(c, hw, z0, z1, rec):
        # a face across the line of sight, its middle c (along _d), half width hw
        b = len(sky_v)
        for (s_, z_) in ((-hw, z0), (hw, z0), (hw, z1), (-hw, z1)):
            p_ = c + _sd * s_
            sky_v.append((p_[0], p_[1], SKYZ + z_))
        u1, v1 = 2 * hw * 4, (z1 - z0) * 4
        sky_t.append(((b, b + 1, b + 2), [(0, v1), (u1, v1), (u1, 0)], TX['T_ZIGDUSK']))
        sky_t.append(((b, b + 2, b + 3), [(0, v1), (u1, 0), (0, 0)], TX['T_ZIGDUSK']))
    for _k in range(_ztier):
        _hw = _zw / 2 * (1 - 0.13 * _k)
        _skyquad(_d * (_R - _zw * 0.08 * _k), _hw, SKYZ - 2 + _zh * _k / _ztier, SKYZ + _zh * (_k + 1) / _ztier, None)
    _skyquad(_d * (_R - _zw * 0.08 * _ztier + 0.4), _zw * 0.07, -2, _zh, None)          # (the stair)
    _skyquad(_d * (_R - _zw * 0.08 * _ztier - 0.5), _zw * 0.1, _zh, _zh * 1.22, None)    # (the shrine)

# ---- the things: enemies, pickups, darts, the static sprites -----------------------------------
# enemy types: 0 viper, 1 creeper, 2 warden, 3 jaguar, 4 bat, 5 cave spider, 6 macaque, 7 masked
# guardian, 8 leech, 9 deer, 10 parrot, 11 fish, 12 fireflies; each its behaviour (beh: 0 a
# walker, 1 pouncer, 2 flier, 3 lurker, 4 thief, 5 thrower, 6 clinger; the harmless: 7 wanderer,
# 8 percher, 9 shoal, 10 glow). The harmless can't be hurt: no damage, reach or sight

ETYPES = [
    # box half xy, half z, speed (/tick), hp, damage, reach, windup ticks, sight; the model's
    # animation: ticks a walking and an idle frame (as shifts)
    dict(hxy=0.3, hz=0.25, speed=3.2 / 60, hp=2, dmg=6, reach=1.05, windup=18, sight=12.0, wsh=2, ish=3),
    dict(hxy=0.3, hz=0.8, speed=1.5 / 60, hp=3, dmg=10, reach=1.25, windup=28, sight=11.0, wsh=3, ish=4),
    dict(hxy=0.4, hz=1.0, speed=1.25 / 60, hp=6, dmg=20, reach=1.6, windup=36, sight=14.0, wsh=3, ish=4),
    dict(hxy=0.35, hz=0.4, speed=2.6 / 60, hp=4, dmg=12, reach=1.3, windup=20, sight=14.0, wsh=2, ish=3, beh=1),
    dict(hxy=0.22, hz=0.2, speed=3.4 / 60, hp=1, dmg=4, reach=0.8, windup=10, sight=10.0, wsh=1, ish=1, beh=2),
    dict(hxy=0.4, hz=0.28, speed=2.4 / 60, hp=3, dmg=8, reach=1.15, windup=16, sight=10.0, wsh=1, ish=3, beh=3),
    dict(hxy=0.25, hz=0.3, speed=4.0 / 60, hp=2, dmg=3, reach=0.9, windup=12, sight=12.0, wsh=1, ish=3, beh=4),
    dict(hxy=0.3, hz=0.9, speed=1.6 / 60, hp=4, dmg=12, reach=1.3, windup=40, sight=16.0, wsh=3, ish=4, beh=5),
    dict(hxy=0.2, hz=0.1, speed=1.6 / 60, hp=2, dmg=2, reach=0.6, windup=30, sight=6.0, wsh=2, ish=3, beh=6),
    dict(hxy=0.3, hz=0.55, speed=4.5 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=4, beh=7),
    dict(hxy=0.12, hz=0.15, speed=4.0 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=0, ish=4, beh=8),
    dict(hxy=0.1, hz=0.06, speed=2.0 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=2, beh=9),
    dict(hxy=0.3, hz=0.35, speed=0.6 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=3, ish=3, beh=10, fl=1),
    # the village's: a water buffalo (solid, calm), a chicken, a frog, a carp, butterflies
    dict(hxy=0.55, hz=0.75, speed=1.2 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=3, ish=4, beh=7, fl=6),
    dict(hxy=0.12, hz=0.15, speed=3.0 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=3, beh=7),
    dict(hxy=0.08, hz=0.06, speed=2.5 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=3, beh=7),
    dict(hxy=0.14, hz=0.07, speed=1.6 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=2, beh=9),
    dict(hxy=0.3, hz=0.45, speed=0.8 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=2, ish=2, beh=10),
    # the jungle's: a peacock (it displays its train while it grazes)
    dict(hxy=0.25, hz=0.85, speed=2.2 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=2, ish=5, beh=7),
    # the gorge's: a hornet swarm (the bat's flight: it chases and stings; a swing scatters
    # it), an eagle (wheeling high, the butterflies' drifting), an egret (the parrot's perching)
    dict(hxy=0.35, hz=0.4, speed=3.8 / 60, hp=1, dmg=2, reach=0.9, windup=8, sight=11.0, wsh=0, ish=0, beh=2),
    dict(hxy=0.5, hz=0.2, speed=3.0 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=3, ish=3, beh=10),
    dict(hxy=0.2, hz=0.7, speed=3.5 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=3, beh=8),
    # the caves': glowing moths (22: the fireflies' drifting), a blind cave fish (23: a shoal)
    dict(hxy=0.35, hz=0.4, speed=0.7 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=2, ish=2, beh=10, fl=1),
    dict(hxy=0.1, hz=0.06, speed=1.6 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=2, beh=9),
    # the swamp's: a crocodile (24: flag 8, it floats at the phase's FLOATZ in the water, only
    # its eyes out, and goes 3 times as fast there as on land), dragonflies (25: drifting)
    dict(hxy=0.45, hz=0.15, speed=1.1 / 60, hp=5, dmg=10, reach=1.25, windup=24, sight=7.0, wsh=2, ish=4, fl=8),
    dict(hxy=0.35, hz=0.4, speed=1.1 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=1, beh=10),
    # the lost city's: monkeys on the ruins (26: the macaque's model, a wanderer: they don't
    # steal), bats out at dusk (27: the bat's model, drifting high, harmless)
    dict(hxy=0.25, hz=0.3, speed=3.0 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=1, ish=3, beh=7),
    dict(hxy=0.22, hz=0.2, speed=2.2 / 60, hp=1, dmg=0, reach=0, windup=1, sight=0, wsh=0, ish=0, beh=10),
    # 28 the ziggurat's natives: spear throwers like the guardians, about 40% tougher all
    # round (quicker on their feet and to throw, harder to kill, harder spears, further sight)
    dict(hxy=0.3, hz=0.9, speed=2.25 / 60, hp=6, dmg=17, reach=1.4, windup=29, sight=18.0, wsh=2, ish=4, beh=5),
]
NPROJ = 4                   # thrown spears in flight at once (the throwers')
# the phase's enemies, pickups, darts (ziggurat.py, ...)
NEN = len(enemies)
NPICK = len(pickups)
NDART = len(darts)
NHEAR = len(HEAR)
NSAVE = len(SAVES)
# the static sprites: torches, and the phase's own (spikes)
static = []
ferns = ferns_list()
for (tx, ty, tz) in torches:
    static.append((tx, ty, tz - 0.25, 0.22, 0.45, 'T_TORCH', 16, 32, 255, 7 | 64))
static += static_extra()
NSTATIC = len(static)

# ---- the trees and ferns: solid models standing in the level -----------------------------------
# One array of vertices (x, y, z, then the light baked at it, for Gouraud shading) and one list
# of triangles, drawn with the level. Each tree: a leaning trunk flaring at its roots, roots,
# branches, and a crown of leafy lumps with leaves sticking out of it; each fern: arching
# fronds. The light at each vertex comes from light_at (the sun, the sky, the torches, the
# level's shadows) by its normal, the trunks darker under their crowns.
FV, FN, FT, FDARK, FADD, FTB = [], [], [], [], [], []   # positions, normals, triangles, shade under a crown,
# light through the leaves


def f_add(vs, ns, ts, dark=1.0, add=0.0):
    b = len(FV)
    FADD.extend([add] * len(vs))
    FV.extend(np.array(v, float) for v in vs)
    FN.extend(np.array(n, float) / max(1e-9, np.linalg.norm(n)) for n in ns)
    FDARK.extend([dark] * len(vs))
    for (a, b2, c, tex, uv, df, two) in ts:
        FT.append((a + b, b2 + b, c + b, TX[tex], uv, df, two))
        FTB.append(b)               # (the first vertex of what it is part of)


def f_tube(path, radii, sides, tex, r, dark=1.0, rough=0.08, uscale=1.0, add=0.0, caps=None):
    # a tube along the points path, its radius at each; facing out
    path = [np.array(p, float) for p in path]
    vs, ns, ts = [], [], []
    vlen = 0.0
    vrow = []
    for i, (p, rad) in enumerate(zip(path, radii)):
        d = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        d /= np.linalg.norm(d)
        u = np.cross(d, (0.3, 0.2, 1.0) if abs(d[2]) < 0.95 else (1.0, 0, 0))
        u /= np.linalg.norm(u)
        w = np.cross(d, u)
        if i:
            vlen += np.linalg.norm(p - path[i - 1]) * TPU
        vrow.append(vlen)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            nr = math.cos(a) * u + math.sin(a) * w
            vs.append(p + rad * (1 + rough * r.uniform(-1, 1)) * nr)
            ns.append(nr)
    tw = 64 * uscale
    for i in range(len(path) - 1):
        for k in range(sides):
            k1 = (k + 1) % sides
            a, b, c, d = i * sides + k, i * sides + k1, (i + 1) * sides + k1, (i + 1) * sides + k
            u0, u1 = tw * k / sides, tw * (k + 1) / sides
            v0, v1 = -vrow[i], -vrow[i + 1]
            ts.append((a, b, c, tex, [(u0, v0), (u1, v0), (u1, v1)], 3, 0))
            ts.append((a, c, d, tex, [(u0, v0), (u1, v1), (u0, v1)], 3, 0))
    if caps:                            # (its ends closed, in the texture caps: a fallen trunk's
        for end in (0, len(path) - 1):  # cut ends; open, it could be seen through)
            ring = list(range(end * sides, end * sides + sides))
            ctr = sum(vs[k] for k in ring) / sides
            d = path[min(end + 1, len(path) - 1)] - path[max(end - 1, 0)]
            d = d / np.linalg.norm(d) * (-1 if end == 0 else 1)
            ci = len(vs)
            vs.append(ctr)
            ns.append(d)
            for k in range(sides):
                a, b = ring[k], ring[(k + 1) % sides]
                if np.dot(np.cross(vs[a] - ctr, vs[b] - ctr), d) < 0:
                    a, b = b, a
                ts.append((ci, a, b, caps, [(16, 16), (16 + 14 * math.cos(2 * math.pi * k / sides),
                                                       16 + 14 * math.sin(2 * math.pi * k / sides)),
                                            (16 + 14 * math.cos(2 * math.pi * (k + 1) / sides),
                                             16 + 14 * math.sin(2 * math.pi * (k + 1) / sides))], 3, 0))
    f_add(vs, ns, ts, dark, add=add)


def f_blob(c, rad, tex, r, lat=4, lon=8, rough=0.2, add=0.14):
    # a lumpy ellipsoid, facing out
    c, rad = np.array(c, float), np.array(rad, float)
    vs, ns = [c - (0, 0, rad[2])], [(0, 0, -1)]
    for i in range(1, lat):
        th = math.pi * i / lat - math.pi / 2
        for j in range(lon):
            ph = 2 * math.pi * (j + 0.5 * (i & 1)) / lon
            dn = np.array((math.cos(th) * math.cos(ph), math.cos(th) * math.sin(ph), math.sin(th)))
            vs.append(c + rad * dn * (1 + rough * r.uniform(-1, 1)))
            ns.append(dn / rad)
    vs.append(c + (0, 0, rad[2]))
    ns.append((0, 0, 1))
    top = len(vs) - 1
    ts = []
    sz = 2 * math.pi * rad.max() * TPU / 2
    for j in range(lon):
        j1 = (j + 1) % lon
        u0, u1 = sz * j / lon, sz * (j + 1) / lon
        ts.append((0, 1 + j1, 1 + j, tex, [(u0, 0), (u1, 12), (u0, 12)], 3, 0))
        for i in range(lat - 2):
            a, b = 1 + i * lon + j, 1 + i * lon + j1
            a2, b2 = a + lon, b + lon
            v0, v1 = 12 + i * 20, 32 + i * 20
            ts.append((a, b, b2, tex, [(u0, v0), (u1, v0), (u1, v1)], 3, 0))
            ts.append((a, b2, a2, tex, [(u0, v0), (u1, v1), (u0, v1)], 3, 0))
        a, b = 1 + (lat - 2) * lon + j, 1 + (lat - 2) * lon + j1
        ts.append((a, b, top, tex, [(u0, 60), (u1, 60), (u0, 72)], 3, 0))
    f_add(vs, ns, ts, add=add)


def f_card(c, along, side, nrm, tex, tw, th):
    # a two-sided see-through card (a leaf, a frond's piece)
    c, along, side = (np.array(v, float) for v in (c, along, side))
    vs = [c - side / 2, c + side / 2, c + side / 2 + along, c - side / 2 + along]
    s, t = tw - 0.5, th - 0.5
    ts = [(0, 1, 2, tex, [(0.5, t), (s, t), (s, 0.5)], 3 | 4, 1),
          (0, 2, 3, tex, [(0.5, t), (s, 0.5), (0.5, 0.5)], 3 | 4, 1)]
    f_add(vs, [nrm] * 4, ts, add=0.18)


def f_tree(tx, ty, seed):
    r = random.Random(seed)
    lean = np.array((math.cos(r.uniform(0, 6.3)), math.sin(r.uniform(0, 6.3)), 0)) * r.uniform(0.08, 0.2)
    top = r.uniform(3.7, 4.3)
    zs = [0.0, 0.35, 1.2, 2.2, 3.1, top]
    path = [np.array((tx, ty, z)) + lean * (z / top) ** 1.5 for z in zs]
    f_tube(path, [0.36, 0.25, 0.21, 0.19, 0.16, 0.12], 8, 'T_BARK', r, dark=0.8)
    for k in range(4):                  # roots
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / 4
        d = np.array((math.cos(a), math.sin(a), 0))
        b = np.array((tx, ty, 0.3))
        f_tube([b, b + d * 0.3 + (0, 0, -0.18), b + d * 0.6 + (0, 0, -0.34)], [0.1, 0.07, 0.03], 5, 'T_BARK', r)
    crown = path[-1] + (0, 0, 0.9)
    lumps = [(crown, (1.15, 1.15, 0.85))]
    for k in range(3):                  # branches, each ending in a lump of leaves
        a = 2 * math.pi * (k + r.uniform(-0.25, 0.25)) / 3
        d = np.array((math.cos(a), math.sin(a), 0))
        z0 = r.uniform(2.5, 3.3)
        b = np.array((tx, ty, z0)) + lean * (z0 / top) ** 1.5
        e = b + d * r.uniform(0.9, 1.2) + (0, 0, r.uniform(0.8, 1.2))
        f_tube([b, b + (e - b) * 0.5 + (0, 0, 0.12), e], [0.08, 0.06, 0.04], 5, 'T_BARK', r, dark=0.75)
        lumps.append((e + (0, 0, 0.25), (r.uniform(0.7, 0.85),) * 2 + (r.uniform(0.5, 0.6),)))
    for k in range(3):                  # more round the top
        a = 2 * math.pi * (k + 0.5 + r.uniform(-0.2, 0.2)) / 3
        d = np.array((math.cos(a), math.sin(a), 0))
        lumps.append((crown + d * r.uniform(0.75, 0.95) + (0, 0, r.uniform(0.1, 0.45)),
                      (r.uniform(0.6, 0.75),) * 2 + (r.uniform(0.45, 0.55),)))
    for (c, rad) in lumps:
        f_blob(c, rad, 'T_CANOPY', r)
    for i in range(26):                 # leaves sticking out of the crown
        c, rad = lumps[r.randrange(len(lumps))]
        th, ph = r.uniform(-0.5, 1.1), r.uniform(0, 6.3)
        dn = np.array((math.cos(th) * math.cos(ph), math.cos(th) * math.sin(ph), math.sin(th)))
        p = np.array(c) + np.array(rad) * dn * 0.88
        side = np.cross(dn, (0, 0, 1.0))
        if np.linalg.norm(side) < 0.1:
            side = np.array((1.0, 0, 0))
        side = side / np.linalg.norm(side) * 0.32
        f_card(p, dn * 0.36 + (0, 0, -0.06), side, dn, 'T_LEAF', 32, 32)


def f_fern(fx_, fy_, fz_, seed, size=1.0):
    r = random.Random(seed)
    nf = 11 if size < 1.3 else 14
    base = np.array((fx_, fy_, fz_ + 0.02))
    for k in range(nf):
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / nf
        d = np.array((math.cos(a), math.sin(a), 0))
        sd = np.array((-d[1], d[0], 0))
        L = r.uniform(0.75, 1.05) * size
        rise = r.uniform(1.4, 2.3)
        roll = r.uniform(-0.25, 0.25)
        vs, ns, ts = [], [], []
        NS = 5
        for i in range(NS + 1):
            t = i / NS
            p = base + d * (L * 0.85 * t) + (0, 0, L * (rise * t - 0.78 * rise * t * t))
            w = (0.2 * (1 - 0.75 * t) + 0.01) * size ** 0.7
            s2 = sd * math.cos(roll) + np.array((0, 0, math.sin(roll)))
            vs += [p - s2 * w, p + s2 * w]
            tang = d * 0.85 + (0, 0, rise - 1.56 * rise * t)
            nn = np.cross(tang, s2)
            if nn[2] < 0:
                nn = -nn
            ns += [nn, nn]
        for i in range(NS):
            a0, b0, a1, b1 = 2 * i, 2 * i + 1, 2 * i + 2, 2 * i + 3
            u0, u1 = 63.5 * i / NS, 63.5 * (i + 1) / NS
            ts.append((a0, b0, b1, 'T_FROND', [(u0, 31.5), (u0, 0.5), (u1, 0.5)], 3 | 4, 1))
            ts.append((a0, b1, a1, 'T_FROND', [(u0, 31.5), (u1, 0.5), (u1, 31.5)], 3 | 4, 1))
        f_add(vs, ns, ts, add=0.2)


def f_strip(base, d, L, wmax, el, droop, tex, tw, th, r, fold=0.15, NS=6):
    # a long leaf from base along d (across), rising at el and drooping: two strips either
    # side of its midrib, folded a little (the banana's leaves, the bamboo's sprays)
    sd = np.array((-d[1], d[0], 0))
    vs, ns, ts = [], [], []
    for i in range(NS + 1):
        t = i / NS
        p = base + d * (L * 0.92 * t) + (0, 0, L * (math.sin(el) * t - droop * t * t))
        w = wmax * math.sin(math.pi * min(1.0, 0.1 + t * 0.95)) + 0.02
        f = w * fold
        vs += [p + sd * w - (0, 0, f), p, p - sd * w - (0, 0, f)]
        tang = d * 0.92 + (0, 0, math.sin(el) - 2 * droop * t)
        nn = np.cross(tang, sd)
        if nn[2] < 0:
            nn = -nn
        ns += [nn, nn, nn]
    hv = th / 2
    for i in range(NS):
        u0, u1 = (tw - 0.5) * i / NS, (tw - 0.5) * (i + 1) / NS
        l0, c0, r0, l1, c1, r1 = 3 * i, 3 * i + 1, 3 * i + 2, 3 * i + 3, 3 * i + 4, 3 * i + 5
        ts.append((l0, c0, c1, tex, [(u0, 0.5), (u0, hv), (u1, hv)], 3 | 4, 1))
        ts.append((l0, c1, l1, tex, [(u0, 0.5), (u1, hv), (u1, 0.5)], 3 | 4, 1))
        ts.append((c0, r0, r1, tex, [(u0, hv), (u0, th - 0.5), (u1, th - 0.5)], 3 | 4, 1))
        ts.append((c0, r1, c1, tex, [(u0, hv), (u1, th - 0.5), (u1, hv)], 3 | 4, 1))
    f_add(vs, ns, ts, add=0.2)


def f_banana(tx, ty, tz, seed):
    # a banana plant: a green stem, a crown of broad torn leaves, a hanging bunch
    r = random.Random(seed)
    ht = r.uniform(1.9, 2.6)
    a0 = r.uniform(0, 6.3)
    lean = np.array((math.cos(a0), math.sin(a0), 0)) * r.uniform(0.05, 0.2)
    path = [np.array((tx, ty, tz)) + lean * (k / 4) ** 1.5 + (0, 0, ht * k / 4) for k in range(5)]
    f_tube(path, [0.15, 0.13, 0.11, 0.1, 0.09], 6, 'T_BSTEM', r, rough=0.04)
    top = path[-1]
    nl = r.randint(7, 9)
    for k in range(nl):
        b = 2 * math.pi * (k + r.uniform(-0.25, 0.25)) / nl
        d = np.array((math.cos(b), math.sin(b), 0))
        f_strip(top + d * 0.05, d, r.uniform(1.4, 2.0), r.uniform(0.28, 0.36), r.uniform(0.5, 1.2),
                r.uniform(0.55, 0.9), 'T_BANANA', 64, 32, r, fold=0.1)
    if r.random() < 0.6:                # a bunch hanging under the leaves
        b = r.uniform(0, 6.3)
        d = np.array((math.cos(b), math.sin(b), 0))
        s0 = top + d * 0.1 - (0, 0, 0.1)
        s1 = s0 + d * 0.35 - (0, 0, 0.35)
        f_tube([s0, s1], [0.03, 0.025], 4, 'T_BSTEM', r)
        f_blob(s1 - (0, 0, 0.2), (0.14, 0.14, 0.22), 'T_COCONUT', r, lat=3, lon=6, rough=0.15)
        f_blob(s1 - (0, 0, 0.5), (0.06, 0.06, 0.1), 'T_COMB', r, lat=3, lon=5, rough=0.1)


def f_bamboo(tx, ty, tz, seed):
    # a clump of bamboo: tall thin stalks leaning out, sprays of narrow leaves up them
    r = random.Random(seed)
    n = r.randint(8, 12)
    for k in range(n):
        a = r.uniform(0, 6.3)
        rr = r.uniform(0.05, 0.4)
        bx, by = tx + rr * math.cos(a), ty + rr * math.sin(a)
        d = np.array((math.cos(a), math.sin(a), 0))
        ht = r.uniform(4.2, 6.5)
        bend = r.uniform(0.3, 1.2)
        path = [np.array((bx, by, tz - 0.05)) + d * bend * (j / 5) ** 2 + (0, 0, ht * j / 5) for j in range(6)]
        rad = r.uniform(0.045, 0.07)
        f_tube(path, [rad] * 5 + [rad * 0.6], 5, 'T_BAMBOO', r, rough=0.0, uscale=0.5)
        for j in range(r.randint(4, 7)):
            t = r.uniform(0.45, 1.0)
            p = path[0] + (path[-1] - path[0]) * t + d * bend * (t * t - t)
            b = a + r.uniform(-1.4, 1.4)
            dd = np.array((math.cos(b), math.sin(b), 0))
            f_strip(p, dd, r.uniform(0.5, 0.8), 0.12, r.uniform(-0.1, 0.4), 0.3, 'T_BAMBOOLEAF', 32, 16, r,
                    fold=0.0, NS=3)


def f_taro(tx, ty, tz, seed, size=1.0):
    # taro (elephant ears): broad heart-shaped leaves on long stalks (size: bigger, the
    # jungle's alocasia)
    r = random.Random(seed)
    nl = r.randint(4, 7)
    base = np.array((tx, ty, tz))
    for k in range(nl):
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / nl
        d = np.array((math.cos(a), math.sin(a), 0))
        h = r.uniform(0.55, 1.1) * size
        tip = base + d * r.uniform(0.15, 0.4) * size + (0, 0, h)
        f_tube([base + d * 0.03, base + d * 0.08 + (0, 0, h * 0.6), tip], [0.03, 0.022, 0.015], 4, 'T_BSTEM', r,
               rough=0.0)
        sz = r.uniform(0.45, 0.7) * size
        tilt = r.uniform(0.3, 0.8)          # (the leaf hangs out and down from the stalk's top)
        along = (d * math.cos(tilt) - np.array((0, 0, math.sin(tilt)))) * sz
        side = np.array((-d[1], d[0], 0)) * sz * 0.9
        nrm = np.cross(along, side)
        if nrm[2] < 0:
            nrm = -nrm
        f_card(tip, along, side, nrm, 'T_TARO', 32, 32)


def f_dmztree(tx, ty, tz, kind, seed):
    # a cheap tree for the DMZ, standing in the undergrowth (tz: its top, where the trunk shows)
    r = random.Random(seed)
    a = r.uniform(0, 2 * math.pi)
    lean = np.array((math.cos(a), math.sin(a), 0)) * r.uniform(0.1, 0.5)
    if kind == 0:
        top = tz + r.uniform(2.6, 4.8)
        zs = [tz - 0.3, (tz + top) / 2, top]
        path = [np.array((tx, ty, z)) + lean * (z - tz) / (top - tz) for z in zs]
        f_tube(path, [0.3, 0.22, 0.15], 5, 'T_BARK', r, dark=0.8)
        c = path[-1] + (0, 0, 0.8)
        R = r.uniform(1.5, 2.2)
        f_blob(c, (R, R, R * 0.7), 'T_CANOPY', r, lat=3, lon=7, rough=0.25)
        for k in range(1):
            b = r.uniform(0, 2 * math.pi)
            d = np.array((math.cos(b), math.sin(b), 0)) * R * 0.7
            rr = R * r.uniform(0.55, 0.75)
            f_blob(c + d + (0, 0, r.uniform(-0.5, 0.1)), (rr, rr, rr * 0.7), 'T_CANOPY', r, lat=3, lon=6, rough=0.25)
    else:
        ht = r.uniform(4.0, 6.0)
        N = 3
        path = [np.array((tx, ty, tz - 0.3)) + lean * (t / N) ** 1.5 + (0, 0, (ht + 0.3) * t / N) for t in range(N + 1)]
        f_tube(path, [0.22, 0.19, 0.16, 0.13], 5, 'T_PALMBARK', r, rough=0.03)
        top = path[-1]
        for k in range(7):              # the fronds: each two cards, out and drooping
            b = 2 * math.pi * (k + r.uniform(-0.2, 0.2)) / 7
            d = np.array((math.cos(b), math.sin(b), 0))
            sd = np.array((-d[1], d[0], 0)) * 0.7
            L = r.uniform(1.0, 1.3)
            p1 = top + d * L + (0, 0, 0.25)
            p2 = p1 + d * L * 0.9 + (0, 0, -0.75)
            fold = (0, 0, -0.22)
            vs = [top, p1 + sd * 0.5 + fold, p1, p1 - sd * 0.5 + fold, p2]
            nn = np.cross(p1 - top, sd)
            if nn[2] < 0:
                nn = -nn
            ts = [(0, 1, 2, 'T_PALMLEAF', [(0.5, 0.5), (32, 0.5), (32, 16)], 3 | 4, 1),
                  (0, 2, 3, 'T_PALMLEAF', [(0.5, 16), (32, 16), (32, 0.5)], 3 | 4, 1),
                  (1, 4, 2, 'T_PALMLEAF', [(32, 0.5), (63.5, 8), (32, 16)], 3 | 4, 1),
                  (2, 4, 3, 'T_PALMLEAF', [(32, 16), (63.5, 8), (32, 0.5)], 3 | 4, 1)]
            f_add(vs, [nn] * 5, ts, add=0.18)


def f_palm(tx, ty, seed):
    r = random.Random(seed)
    a = r.uniform(0, 2 * math.pi)
    lean = np.array((math.cos(a), math.sin(a), 0))
    ht, bow = r.uniform(5.6, 7.0), r.uniform(0.7, 1.5)
    N = 10
    path = [np.array((tx, ty, 0.0)) + lean * bow * (t / N) ** 1.7 + (0, 0, ht * t / N) for t in range(N + 1)]
    radii = [0.3, 0.22, 0.2] + [0.19 - 0.06 * t / N for t in range(3, N + 1)]
    f_tube(path, radii, 7, 'T_PALMBARK', r, rough=0.03)
    top = path[-1]
    f_blob(top + (0, 0, 0.08), (0.2, 0.2, 0.22), 'T_PALMBARK', r, lat=3, lon=6, rough=0.1)
    for k in range(5):                  # coconuts under the crown
        b = 2 * math.pi * k / 5 + r.uniform(-0.3, 0.3)
        c = top + np.array((math.cos(b), math.sin(b), 0)) * 0.2 + (0, 0, -0.18 + r.uniform(-0.06, 0.06))
        f_blob(c, (0.12, 0.12, 0.13), 'T_COCONUT', r, lat=3, lon=5, rough=0.05)
    nf = 13
    for k in range(nf):                 # the fronds: arching out and drooping, folded in a V
        b = 2 * math.pi * (k + r.uniform(-0.25, 0.25)) / nf
        d = np.array((math.cos(b), math.sin(b), 0))
        sd = np.array((-d[1], d[0], 0))
        L = r.uniform(2.0, 2.7)
        el = r.uniform(0.25, 0.95)      # how steeply it starts up
        vs, ns, ts = [], [], []
        NS = 7
        for i in range(NS + 1):
            t = i / NS
            p = top + d * (L * 0.92 * t) + (0, 0, L * (math.sin(el) * 0.75 * t - 0.62 * t * t))
            w = 0.42 * math.sin(math.pi * min(1.0, 0.12 + t * 0.95)) + 0.03
            fold = w * 0.55             # the leaflets hang down both sides
            vs += [p + sd * w - (0, 0, fold), p, p - sd * w - (0, 0, fold)]
            tang = d * 0.92 + (0, 0, math.sin(el) * 0.75 - 1.24 * t)
            nn = np.cross(tang, sd)
            if nn[2] < 0:
                nn = -nn
            ns += [nn, nn, nn]
        for i in range(NS):
            u0, u1 = 63.5 * i / NS, 63.5 * (i + 1) / NS
            l0, c0, r0, l1, c1, r1 = 3 * i, 3 * i + 1, 3 * i + 2, 3 * i + 3, 3 * i + 4, 3 * i + 5
            ts.append((l0, c0, c1, 'T_PALMLEAF', [(u0, 0.5), (u0, 16), (u1, 16)], 3 | 4, 1))
            ts.append((l0, c1, l1, 'T_PALMLEAF', [(u0, 0.5), (u1, 16), (u1, 0.5)], 3 | 4, 1))
            ts.append((c0, r0, r1, 'T_PALMLEAF', [(u0, 16), (u0, 31.5), (u1, 31.5)], 3 | 4, 1))
            ts.append((c0, r1, c1, 'T_PALMLEAF', [(u0, 16), (u1, 31.5), (u1, 16)], 3 | 4, 1))
        f_add(vs, ns, ts, add=0.2)


def f_treefern(tx, ty, tz, seed):
    # a tree fern: a thin shaggy trunk, a crown of long arching fronds
    r = random.Random(seed)
    ht = r.uniform(1.8, 2.8)
    a0 = r.uniform(0, 6.3)
    lean = np.array((math.cos(a0), math.sin(a0), 0)) * r.uniform(0.05, 0.25)
    path = [np.array((tx, ty, tz)) + lean * (k / 4) ** 1.5 + (0, 0, ht * k / 4) for k in range(5)]
    f_tube(path, [0.14, 0.11, 0.1, 0.1, 0.12], 6, 'T_PALMBARK', r, rough=0.12)
    top = path[-1]
    nf = 10
    for k in range(nf):
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / nf
        d = np.array((math.cos(a), math.sin(a), 0))
        sd = np.array((-d[1], d[0], 0))
        L = r.uniform(1.3, 1.8)
        rise = r.uniform(0.5, 0.9)
        vs, ns, ts = [], [], []
        NS = 6
        for i in range(NS + 1):
            t = i / NS
            p = top + d * (L * 0.9 * t) + (0, 0, L * (rise * t - (rise + 0.45) * t * t))
            w = 0.24 * math.sin(math.pi * min(1, 0.15 + t * 0.9)) + 0.01
            vs += [p - sd * w, p + sd * w]
            tang = d * 0.9 + (0, 0, rise - 2 * (rise + 0.45) * t)
            nn = np.cross(tang, sd)
            if nn[2] < 0:
                nn = -nn
            ns += [nn, nn]
        for i in range(NS):
            a0_, b0, a1, b1 = 2 * i, 2 * i + 1, 2 * i + 2, 2 * i + 3
            u0, u1 = 63.5 * i / NS, 63.5 * (i + 1) / NS
            ts.append((a0_, b0, b1, 'T_FROND', [(u0, 31.5), (u0, 0.5), (u1, 0.5)], 3 | 4, 1))
            ts.append((a0_, b1, a1, 'T_FROND', [(u0, 31.5), (u1, 0.5), (u1, 31.5)], 3 | 4, 1))
        f_add(vs, ns, ts, add=0.2)


def f_heliconia(tx, ty, tz, seed):
    # a clump of heliconia: tall paddle leaves standing up, and hanging zigzag red flowers
    r = random.Random(seed)
    for k in range(r.randint(5, 8)):
        a = r.uniform(0, 6.3)
        d = np.array((math.cos(a), math.sin(a), 0))
        b = np.array((tx, ty, tz)) + d * r.uniform(0.0, 0.3)
        h = r.uniform(0.6, 1.1)
        top = b + d * 0.1 + (0, 0, h)
        f_tube([b, top], [0.025, 0.018], 4, 'T_BSTEM', r, rough=0.0)
        f_strip(top, d, r.uniform(0.9, 1.4), r.uniform(0.16, 0.22), r.uniform(0.9, 1.3), r.uniform(0.5, 0.8),
                'T_HELIC', 64, 32, r, fold=0.05, NS=4)
    for k in range(r.randint(2, 4)):    # (the flowers: on their own stems, hanging)
        a = r.uniform(0, 6.3)
        d = np.array((math.cos(a), math.sin(a), 0))
        b = np.array((tx, ty, tz)) + d * r.uniform(0.05, 0.25)
        top = b + (0, 0, r.uniform(1.1, 1.5))
        f_tube([b, top], [0.02, 0.015], 4, 'T_BSTEM', r, rough=0.0)
        sd = np.array((-d[1], d[0], 0)) * 0.26
        f_card(top, np.array((0, 0, -0.55)) + d * 0.05, sd, d, 'T_BRACT', 32, 32)


def f_bromeliad(tx, ty, tz, seed):
    # a bromeliad: a low rosette of stiff strap leaves, red in the middle
    r = random.Random(seed)
    base = np.array((tx, ty, tz + 0.02))
    n = r.randint(9, 13)
    for k in range(n):
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / n
        d = np.array((math.cos(a), math.sin(a), 0))
        f_strip(base, d, r.uniform(0.35, 0.6), 0.06, r.uniform(0.6, 1.2), r.uniform(0.3, 0.6), 'T_BROM', 32, 16, r,
                fold=0.2, NS=3)


def f_liana(tx, ty, z0, z1, seed):
    # a liana hanging from the canopy (z1) to z0, swaying a little, with a few leaves
    r = random.Random(seed)
    N = 8
    a = r.uniform(0, 6.3)
    d = np.array((math.cos(a), math.sin(a), 0))
    path = [np.array((tx, ty, z1 - (z1 - z0) * k / N)) + d * 0.25 * math.sin(k * 0.9 + r.uniform(0, 1)) for k in
            range(N + 1)]
    f_tube(path, [0.035] * (N + 1), 4, 'T_VINEBODY', r, rough=0.1)
    for k in range(r.randint(3, 6)):
        p = path[r.randint(1, N)]
        b = r.uniform(0, 6.3)
        dn = np.array((math.cos(b), math.sin(b), -0.3))
        side = np.array((-math.sin(b), math.cos(b), 0)) * 0.22
        f_card(p, dn * 0.3, side, dn, 'T_LEAF', 32, 32)
    if r.random() < 0.5:                # (a loop of it lying on the ground)
        f_tube([path[-1], path[-1] + d * 0.5 + (0, 0, -z0 + 0.04), path[-1] + d * 1.1 + (0, 0, -z0 + 0.04)],
               [0.035] * 3, 4, 'T_VINEBODY', r)


def f_roots(cx, cy, ztop, half, seed):
    # a strangler fig's roots over a shrine: from its top down its sides to the ground, and
    # out along it
    r = random.Random(seed)
    for k in range(r.randint(6, 9)):
        a = 2 * math.pi * (k + r.uniform(-0.3, 0.3)) / 8
        d = np.array((math.cos(a), math.sin(a), 0))
        m = max(abs(d[0]), abs(d[1]))
        edge = np.array((cx, cy, ztop)) + d * (half / m)
        p0 = np.array((cx, cy, ztop + 0.6)) + d * r.uniform(0.0, 0.2)
        path = [p0, np.array((cx, cy, ztop + 0.05)) + d * half * 0.55, edge + d * 0.06 + (0, 0, 0.02),
                edge + d * 0.12 + (0, 0, -ztop * 0.5), edge + d * 0.2 + (0, 0, -ztop + 0.05),
                edge + d * r.uniform(0.6, 1.1) + (0, 0, -ztop + 0.03)]
        f_tube(path, [0.09, 0.07, 0.06, 0.06, 0.05, 0.03], 5, 'T_BARK', r, rough=0.15)


def f_fallen(x0, y0, x1, y1, z, rad, seed):
    # a fallen trunk, under moss, lying from (x0, y0) to (x1, y1), its bottom at z
    r = random.Random(seed)
    p0, p1 = np.array((x0, y0, z + rad)), np.array((x1, y1, z + rad))
    path = [p0 + (p1 - p0) * k / 5 + (0, 0, 0.04 * math.sin(k * 1.3)) for k in range(6)]
    # (lit from all round as well: in the shade under the canopy its far side was black, and
    # looked hollow)
    f_tube(path, [rad * 1.1, rad, rad, rad * 0.95, rad * 0.9, rad * 0.8], 7, 'T_MOSS', r, rough=0.06, add=0.3,
           caps='T_PLANK')
    d = (p1 - p0) / np.linalg.norm(p1 - p0)
    sd = np.array((-d[1], d[0], 0))
    for s in (1, -1):                   # (a broken branch stub or two)
        b = p0 + (p1 - p0) * r.uniform(0.3, 0.8)
        f_tube([b, b + sd * s * 0.5 + (0, 0, 0.3)], [rad * 0.35, rad * 0.15], 5, 'T_MOSS', r)


_fstat = []
def _fs(n):
    _fstat.append((n, len(FV), len(FT)))
_fs('start')
for i, (tx, ty) in enumerate(trees):
    f_tree(tx, ty, 500 + i)
_fs('trees')
for i, (tx, ty) in enumerate(palms):
    f_palm(tx, ty, 600 + i)
_fs('palms')
for i, fe in enumerate(ferns):
    f_fern(fe[0], fe[1], fe[2], 700 + i, *fe[3:])
_fs('ferns')
# the phase's other plants (BANANAS, BAMBOO, TAROS: x, y, z each)
for i, (tx, ty, tz) in enumerate(globals().get('BANANAS', [])):
    f_banana(tx, ty, tz, 800 + i)
_fs('bananas')
for i, (tx, ty, tz) in enumerate(globals().get('BAMBOO', [])):
    f_bamboo(tx, ty, tz, 900 + i)
_fs('bamboo')
for i, ta in enumerate(globals().get('TAROS', [])):
    f_taro(ta[0], ta[1], ta[2], 1000 + i, *ta[3:])
_fs('taro')
# (the jungle's: TREEFERNS, HELICONIAS, BROMELIADS: x, y, z; LIANAS: x, y, z0, z1; ROOTS: x, y,
# the shrine's top, its half width; FALLEN: x0, y0, x1, y1, z, radius)
for i, (tx, ty, tz) in enumerate(globals().get('TREEFERNS', [])):
    f_treefern(tx, ty, tz, 1100 + i)
_fs('treefern')
for i, (tx, ty, tz) in enumerate(globals().get('HELICONIAS', [])):
    f_heliconia(tx, ty, tz, 1200 + i)
_fs('helic')
for i, (tx, ty, tz) in enumerate(globals().get('BROMELIADS', [])):
    f_bromeliad(tx, ty, tz, 1300 + i)
_fs('brom')
for i, (tx, ty, z0, z1) in enumerate(globals().get('LIANAS', [])):
    f_liana(tx, ty, z0, z1, 1400 + i)
_fs('liana')
for i, (cx, cy, zt, hw) in enumerate(globals().get('ROOTS', [])):
    f_roots(cx, cy, zt, hw, 1500 + i)
_fs('roots')
for i, fa in enumerate(globals().get('FALLEN', [])):
    f_fallen(*fa[:6], 1600 + i)
_fs('fallen')
# the torches' handles, arms and poles (TORCHMOUNTS)
for _i, (_tx, _ty, _tz, _w, _fl) in enumerate(TORCHMOUNTS):
    _r = random.Random(4900 + _i)
    _c = np.array((_tx, _ty, 0.0))
    f_tube([_c + (0, 0, _tz - 0.74), _c + (0, 0, _tz - 0.3)], [0.03, 0.04], 5, 'T_BARK', _r, rough=0.0)
    if _w is not None:
        _wd = np.array((_w[0], _w[1], 0.0))
        _wall = None
        for _k in range(1, 21):
            if _solid_at(_tx + _w[0] * 0.025 * _k, _ty + _w[1] * 0.025 * _k, _tz - 0.5):
                _wall = 0.025 * _k
                break
        _wall = _wall or 0.3
        _p = _c + _wd * (_wall + 0.02)
        f_tube([_p + (0, 0, _tz - 0.52), _c + (0, 0, _tz - 0.52)], [0.022, 0.02], 4, 'T_METAL', _r, rough=0.0)
        f_tube([_p + (0, 0, _tz - 0.72), _c + _wd * 0.04 + (0, 0, _tz - 0.66)], [0.018, 0.016], 4, 'T_METAL', _r,
               rough=0.0)
        f_tube([_p + (0, 0, _tz - 0.8), _p + (0, 0, _tz - 0.42)], [0.06, 0.06], 4, 'T_METAL', _r, rough=0.0,
               caps='T_METAL')
        f_tube([_c + (0, 0, _tz - 0.55), _c + (0, 0, _tz - 0.49)], [0.055, 0.055], 6, 'T_METAL', _r, rough=0.0)
    else:
        f_tube([_c + (0, 0, _fl - 0.02), _c + (0, 0, _fl + 0.08)], [0.16, 0.12], 6, 'T_METAL', _r, rough=0.0,
               caps='T_METAL')
        f_tube([_c + (0, 0, _fl + 0.05), _c + (0, 0, _tz - 0.7)], [0.035, 0.03], 5, 'T_METAL', _r, rough=0.0)
        f_tube([_c + (0, 0, _tz - 0.76), _c + (0, 0, _tz - 0.66)], [0.05, 0.07], 6, 'T_METAL', _r, rough=0.0)
_fs('torchmounts')
# (the phase's own: its build_foliage, if it has one: the caves' rock, crystals, mushrooms)
if 'build_foliage' in globals():
    build_foliage()
_fs('phase')
# the DMZ's trees (cheap: a trunk and a few lumps of leaves, or a palm's few fronds) and its
# bushes
for i, (tx, ty, tz, kind) in enumerate(DMZTREES):
    f_dmztree(tx, ty, tz, kind, 2000 + i)
_fs('dmztrees')
for i, (bx, by, bz, sz) in enumerate(DMZBUSH):
    _r = random.Random(5000 + i)
    f_blob((bx, by, bz + sz * 0.45), (sz, sz, sz * 0.75), 'T_CANOPY', _r, lat=3, lon=6, rough=0.25)
_fs('bush')
import os as _os
if _os.environ.get('VGSTAT'):
    print([(n, v - _fstat[i - 1][1], t - _fstat[i - 1][2]) for i, (n, v, t) in enumerate(_fstat) if i], len(DMZTREES), len(DMZBUSH))
_fl = light_at(np.array(FV), np.array(FN)) * np.array(FDARK) + np.array(FADD)
FLIGHT = np.clip(_fl * 220 + LIGHTOFF, LIGHTMIN, 255).astype(np.uint8)

# ---- the layout of the two files ----------------------------------------------------------------

out = bytearray()
sym = {}


# Two files: the common data (VINECOMMON, at $30000: what every phase shares: the textures,
# the creatures' models, the lists drawn before and after the world, the player's TRACE
# result) and the phase's (PHASE7 for the ziggurat, at $400000: its header, level, light
# map, foliage, things, tables and lists). place() puts into the bank chosen by bank().
BANKS = {'C': [COMMON, bytearray()], 'P': [PHASE, bytearray()]}
PLACED = {}
CUR = ['C']


def bank(b):
    CUR[0] = b


def place(name, data, align=4):
    base, buf = BANKS[CUR[0]]
    while len(buf) % align:
        buf.append(0)
    sym[name] = base + len(buf)
    PLACED[name] = CUR[0]
    buf.extend(data)


def patch(name, off, data):
    base, buf = BANKS[PLACED[name]]
    a = sym[name] - base + off
    buf[a:a + len(data)] = data


# the phase's header (filled in at the end), its texture table (every texture: the common
# ones, the same in every phase, then its own: the light map), and the common table
# (the common textures alone, for the status bar and the machete)
assert textures[-1][0] == 'T_LIGHTMAP'
NCOMTEX = len(textures) - NLM
bank('P')
place('PHDR', bytes(PHDRSIZE))
place('TEXTAB', bytes(12 * len(textures)))
bank('C')
place('COMMONTEX', bytes(12 * NCOMTEX))
for i, (n, (w, h, fmt, px)) in enumerate(textures):
    bank('P' if i >= NCOMTEX else 'C')
    place('_tx%d' % i, bytes(px) if fmt == 2 else struct.pack('<%dH' % len(px), *px))
    e = struct.pack('<IBBBBI', sym['_tx%d' % i], w.bit_length() - 1, h.bit_length() - 1, fmt,
                    0 if fmt == 2 else 1, 0)
    patch('TEXTAB', i * 12, e)
    if i < NCOMTEX:
        patch('COMMONTEX', i * 12, e)
# the animated textures (the water, the wet rock's glints): for each, its entry in the
# phase's texture table (at the same place in every phase), then its NWATERF frames' texels,
# for the programs to swap into the entry (36 bytes each, NANIM of them)
ANIMTEX = ['T_WATER', 'T_WETROCK']
bank('C')
place('ANIMTAB', b''.join(struct.pack('<I', PHASE + PHDRSIZE + 12 * TX[a_]) +
                          b''.join(struct.pack('<I', sym['_tx%d' % TX[n_]])
                                   for n_ in [a_] + ['%sF%d' % (a_, _f) for _f in range(1, NWATERF)])
                          for a_ in ANIMTEX))
assert sym['TEXTAB'] == PHASE + PHDRSIZE
bank('P')
place('VERTS', b''.join(struct.pack('<III', fx(v[0]), fx(v[1]), fx(v[2])) for v in verts))
place('SKYVERTS', b''.join(struct.pack('<III', fx(v[0]), fx(v[1]), fx(v[2])) for v in sky_v))
# the trees' and ferns' vertices: x, y, z, the light, (0) x 3
place('FOLVERTS', b''.join(struct.pack('<IIIBBBB', fx(v[0]), fx(v[1]), fx(v[2]), int(l), 0, 0, 0)
                           for v, l in zip(FV, FLIGHT)))
# the foliage in groups of vertices (a vertex's number in a TRIANGLES entry is 16 bits): each
# group a VERTICES command over its part of FOLVERTS, then its triangles (the plants are made
# one after another, so a group's triangles use only its own vertices)
folg = []                   # (first vertex, vertex count, [triangles])
for t_, b_ in zip(FT, FTB):
    lo_, hi_ = min(t_[:3]), max(t_[:3])
    if not folg or hi_ - folg[-1][0] > 65534:
        folg.append([b_, 0, []])
    assert lo_ >= folg[-1][0]
    folg[-1][2].append(t_)
for k, g_ in enumerate(folg):
    g_[1] = max(max(t_[:3]) for t_ in g_[2]) - g_[0] + 1
    assert all(max(t_[:3]) - g_[0] < g_[1] for t_ in g_[2])
fol = []                    # (TRIANGLES commands of up to 1800: a command's length is 16 bits)
for g_ in folg:
  fol.append((41, 1, struct.pack('<IHH', sym['FOLVERTS'] + g_[0] * 16, g_[1], 16)))   # (with their light)
  for k in range(0, len(g_[2]), 1800):
    part = g_[2][k:k + 1800]
    b_ = struct.pack('<H', len(part))
    for (a, b, c, t, uv, df, two) in part:
        a, b, c = a - g_[0], b - g_[0], c - g_[0]
        b_ += struct.pack('<HHHH', a, b, c, t)
        for (u, vv) in uv:
            b_ += struct.pack('<II', fx(u), fx(vv))
        b_ += struct.pack('<BBBB', df, 2 | two, 0, 0)  # (Gouraud)
    fol.append((42, 0, b_))

# the enemies' models (vinemodels.py): every pose's vertices (POSEVERTS), the poses'
# addresses (POSEADDR: each type's NPOSES in turn), each type's triangles' own light
# (LBASE0-2), and LMUL: a triangle's light in a place (row: the light grid's level / 16; row
# 16: a flash), by its own (column)
import vinemodels as VM
MODELS = VM.build_all()
pv_b, pose_off, _seen = b'', [], {}
for (poses, tris) in MODELS:
    if id(poses) in _seen:              # (a model used by two types: its poses stored once)
        pose_off += _seen[id(poses)]
        continue
    _seen[id(poses)] = []
    for pv in poses:
        pose_off.append(len(pv_b))
        _seen[id(poses)].append(len(pv_b))
        pv_b += b''.join(struct.pack('<III', fx(v[0]), fx(v[1]), fx(v[2])) for v in pv)
bank('C')
place('POSEVERTS', pv_b)
POSEADDR = [sym['POSEVERTS'] + o for o in pose_off]
place('POSEADDR', b''.join(struct.pack('<I', a) for a in POSEADDR))
for ti, (poses, tris) in enumerate(MODELS):
    place('LBASE%d' % ti, bytes(t[4] for t in tris))


def lmul(level, base):
    return 255 if level >= 16 else min(255, base * (level * 16 + 8) // 255)


place('LMUL', bytes(lmul(l, b) for l in range(17) for b in range(256)))
# a thrown spear: a shaft along x, its point forward (+x), round (0, 0, 0)
_sv1, _st1 = VM.tube((-0.7, 0, 0), (0.55, 0, 0), 0.022, 0.022, 4, 'T_BARK', caps=False)
_sv2, _st2 = VM.tube((0.55, 0, 0), (0.78, 0, 0), 0.04, 0.002, 4, 'T_METAL')
SPEARV = _sv1 + _sv2
_n1 = len(_sv1)
SPEART = [((a, b_, c), t, uv, df, 210) for (a, b_, c, t, uv, df, lt) in _st1] + \
         [((a + _n1, b_ + _n1, c + _n1), t, uv, df, 230) for (a, b_, c, t, uv, df, lt) in _st2]
place('SPEARV', b''.join(struct.pack('<III', fx(v[0]), fx(v[1]), fx(v[2])) for v in SPEARV))


def model_matrix(face, x, y, z):
    c, s_ = math.cos(face * 2 * math.pi / 65536), math.sin(face * 2 * math.pi / 65536)
    return struct.pack('<12I', *[fx(v) for v in (c, -s_, 0, x, s_, c, 0, y, 0, 0, 1, z)])


def model_tri(t, level):
    (v, tex, uv, df, lt) = t
    b = struct.pack('<HHHH', v[0], v[1], v[2], TX[tex])
    for (u, vv) in uv:
        b += struct.pack('<II', fx(u), fx(vv))
    return b + struct.pack('<BBBB', df, 1, lmul(level, lt), 0)


def enemy_face(x, y):
    # at first each faces the way in (the player's start)
    return int(round(math.atan2(START[1] - y, START[0] - x) / (2 * math.pi) * 65536)) & 0xffff
place('TRACERES', bytes(40))
bank('P')
place('COLLTRIS', b''.join(struct.pack('<HHH', a, b, c) for (a, b, c, s) in coll))
place('COLLSURF', bytes(s for (a, b, c, s) in coll))
place('LIGHTGRID', lightgrid)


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
        if not n.startswith('_'):
            sym[n] = sym[name] + offs[n]
            PLACED[n] = PLACED[name]
    return offs


def matrix(tz):
    return struct.pack('<12I', *[fx(v) for v in (1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, tz)])


def matrix12(m):
    return struct.pack('<12I', *[fx(v) for v in m])


HALF = (0.25, 0.25, 0.45)
EYE = 0.32

lvls = []                   # (TRIANGLES commands of up to 1000: a command's length is 16 bits)
for k in range(0, len(lvl_tris), 1000):
    part = lvl_tris[k:k + 1000]
    lvls.append(struct.pack('<H', len(part)) + b''.join(tribytes(t, 0, 0, 3) for t in part))
water = struct.pack('<H', len(water_tris)) + b''.join(tribytes(t, 0, 1, 1 | 8) for t in water_tris)
sky = struct.pack('<H', len(sky_t))
for (v, uv, t) in sky_t:
    sky += struct.pack('<HHHH', v[0], v[1], v[2], t)
    for (u, vv) in uv:
        sky += struct.pack('<II', fx(u), fx(vv))
    sky += struct.pack('<BBBB', 3 | 64, 1, 255, 0)


def sprite_entry(x, y, z, w, h, t, tw, th, light, fl):
    return struct.pack('<IIIIIHhhhhBB', fx(x), fx(y), fx(z), fx(w), fx(h), TX[t], 0, 0, tw, th, light, fl)


sprites = b''.join(sprite_entry(*s) for s in static)
# the dynamic sprites, filled in by the program: enemies, pickups, darts (hidden: far below)
PICKSPR = {0: ('T_FRUIT', 0.4, 0.4, 32, 32, 230, 7), 1: PH_TTEX + (255, 7 | 64),
           2: globals().get('PH_RTEX', ('T_RELIC', 0.45, 0.45, 32, 32)) + (255, 7 | 64),
           3: ('T_TOTEM', 0.4, 0.4, 32, 32, 255, 7 | 64), 4: ('T_HERB', 0.4, 0.4, 32, 32, 230, 7),
           5: ('T_LANTERN', 0.4, 0.4, 32, 32, 230, 7), 6: ('T_TORCH', 0.22, 0.45, 16, 32, 255, 7 | 64),
           7: ('T_SHIELD', 0.5, 0.5, 32, 32, 230, 7 | 64)}
for (ty, x, y, z) in pickups:
    t, w, h, tw, th, li, fl = PICKSPR[ty]
    sprites += sprite_entry(x, y, -200, w, h, t, tw, th, li, fl)
for d in darts:
    if len(d) > 6 and d[6]:
        sprites += sprite_entry(d[0], d[1], -200, 0.9, 0.22, 'T_SPEAR', 64, 16, 200, 7)
    else:
        sprites += sprite_entry(d[0], d[1], -200, 0.4, 0.4, 'T_DART', 16, 16, 200, 7)
# the waystones (dim until reached: the program sets their light) and the way out's light
# (hidden until it opens)
for (x, y, z, yaw) in SAVES:
    sprites += sprite_entry(x, y, z, 0.45, 0.9, 'T_WAYSTONE', 32, 64, 110, 7)
eg = EXITGLOW or (0, 0, -200)            # (the program reads its z, then hides it)
sprites += sprite_entry(eg[0], eg[1], eg[2], 0.6, 2.4, 'T_BEAM', 16, 64, 255, 7 | 64)
# the sockets that light up one by one as the treasure is found (SOCKETS: x, y, z; dim
# until then: the program sets their light)
SOCKETS = globals().get('SOCKETS', [])
for (x, y, z) in SOCKETS:
    sprites += sprite_entry(x, y, z, 0.3, 0.3, 'T_SOCKET', 16, 16, 90, 7)
NSPR = NSTATIC + NPICK + NDART + NSAVE + 1 + len(SOCKETS)

# the machete (SCREENTRIS: two triangles the program turns), the health bar and the idols
def stri(tex, fl, corners):
    b = b''
    for (x, y, u, v) in corners:
        b += struct.pack('<hhIIIB', x, y, fx(1), fx(u), fx(v), 255)
    return b + struct.pack('<HBBB', TX[tex], fl, 0, 0)


mach = struct.pack('<H', 2) + stri('T_MACHETE', 4 | 64, [(0, 0, 0, 0), (0, 0, 32, 0), (0, 0, 32, 128)]) + \
    stri('T_MACHETE', 4 | 64, [(0, 0, 0, 0), (0, 0, 32, 128), (0, 0, 0, 128)])
BARX, BARY, BARW, BARH = 32, 247, 120, 9
hbar = struct.pack('<H', 2) + stri('T_BAR', 64, [(BARX, BARY, 1, 1), (BARX + BARW, BARY, 1, 1),
                                                 (BARX + BARW, BARY + BARH, 1, 1)]) + \
    stri('T_BAR', 64, [(BARX, BARY, 1, 1), (BARX + BARW, BARY + BARH, 1, 1), (BARX, BARY + BARH, 1, 1)])
# the status bar's pictures: the heart, the pack's 8 places (the program sets each one's
# picture: SLOTX + 16 i across, 12 x 12)
SLOTX, SLOTY, NSLOT = 344, 243, 8
hud = struct.pack('<H', 1 + NSLOT)
hud += struct.pack('<hhhhIIIHhhhhBB', 14, 245, 12, 12, fx(1), 0, 0, TX['T_HEART'], 0, 0, 16, 16, 255, 4 | 64)
for i in range(NSLOT):
    hud += struct.pack('<hhhhIIIHhhhhBB', SLOTX + i * 16, SLOTY, 12, 12, fx(1), 0, 0, TX['T_SLOT'], 0, 0, 32, 32,
                       255, 4)
# the light: fade with depth toward the fog color (the phase's FOG: $0RGB, levels lost a unit;
# by default to black, 0.8: the dark under the trees; the gorge: a pale mist)
# (a third value, 3: the hardware's mist, the shade kept apart from the fog)
FOG = globals().get('FOG', (0, 0.8))
light_cmd = struct.pack('<BBHII', FOG[2] if len(FOG) > 2 else 1, 0, FOG[0], fx(FOG[1]), 0)

# A frame runs three lists: PRELIST (common: where it draws, the camera, clear), the
# phase's WORLDLIST, then POSTLIST (common: the machete and the status bar)
bank('C')
make_list('PRELIST', [
    ('L_TARGET', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, 0, VIEW_W, VIEW_H))),
    ('L_DEPTH', cmd(2, 0, struct.pack('<IBB', DEPTHBUF, 1, 0))),
    ('L_CAMERA', cmd(3, 1, struct.pack('<IIIhhhIhhI', 0, 0, 0, 0, 0,     # (the program sets where)
                                         0, fx(VIEW_W / 2), VIEW_W // 2, VIEW_H // 2, fx(0.05)))),
    ('L_NOLIGHT', cmd(5, 0, struct.pack('<BBHII', 0, 0, 0, 0, 0))),
    ('L_CLEAR', cmd(6, 3, struct.pack('<H', 0))),
    ('_pe', cmd(0, 0, b'')),
])
# between phases: the whole screen black (the intermission's words go over it)
make_list('BLANKLIST', [
    ('_bt', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, 0, VIEW_W, 272))),
    ('_bc', cmd(6, 1, struct.pack('<H', 0))),
    ('_be', cmd(0, 0, b'')),
])
make_list('POSTLIST', [
    ('_ptx', cmd(4, 0, struct.pack('<IH', sym['COMMONTEX'], NCOMTEX))),
    ('L_MACHETE', cmd(43, 0, mach)),
    ('L_TARGETBAR', cmd(1, 0, struct.pack('<IhhHhhhh', 0, 0, 0, 0, 0, VIEW_H, VIEW_W, 272))),
    ('L_CLEARBAR', cmd(6, 1, struct.pack('<H', 0x121))),
    ('L_HBAR', cmd(43, 0, hbar)),
    ('L_HUD', cmd(12, 0, hud)),
    ('_po', cmd(0, 0, b'')),
])
bank('P')
items = [
    ('L_TEXTURES', cmd(4, 0, struct.pack('<IH', sym['TEXTAB'], len(textures)))),
    ('L_SKYM', cmd(40, 0, matrix(0))),      # (the program moves it with the player)
    ('_skyv', cmd(41, 0, struct.pack('<IHH', sym['SKYVERTS'], len(sky_v), 12))),
    ('_skyt', cmd(42, 0, sky)),
    ('L_LIGHT', cmd(5, 0, light_cmd)),
    ('_lvlm', cmd(40, 0, matrix(0))),       # (the level: where it is)
    ('_lvlv', cmd(41, 0, struct.pack('<IHH', sym['VERTS'], nlevel_verts, 12))),
] + [('L_TRILEVEL' if k == 0 else '_lvlt%d' % k, cmd(42, 0, b_)) for k, b_ in enumerate(lvls)] + [
] + [('_folt%d' % k, cmd(*f)) for k, f in enumerate(fol)]
for i, mv in enumerate(movers):
    tl = mov_tris[i]
    two = 1 if mv['kind'] == 3 else 0
    df = 3 | 4 if mv['kind'] == 3 else 3
    items.append(('L_MOVM%d' % i, cmd(40, 0, matrix12(mv['mat']))))
    items.append(('_movv%d' % i, cmd(41, 0, struct.pack('<IHH', sym['VERTS'] + mv['v0'] * 12, mv['nv'], 12))))
    items.append(('_movt%d' % i, cmd(42, 0, struct.pack('<H', len(tl)) +
                                      b''.join(tribytes(t, mv['v0'], two, df) for t in tl))))
# the enemies: each its model's MATRIX (the program turns and places it), VERTICES (the
# pose) and its own TRIANGLES (their light set where it is)
import os
DEMO = os.environ.get('POSEDEMO')        # (a test: 'type:pose,pose,...', 7 in a row for a picture)
for i, (x, y, z, ty, fl) in enumerate(enemies):
    face = enemy_face(x, y)
    p0 = VM.SLEEP0 if fl else VM.IDLE0
    if DEMO:
        dt_, dp = DEMO.split(':')
        dp = [int(v) for v in dp.split(',')]
        ty, fl = int(dt_), 0
        if i < len(dp):
            x, y, z, p0, face = 15.95 + 1.35 * i, 7.0, 0.0, dp[i], 49152 + 7000
        else:
            z = -200.0
    poses, tris = MODELS[ty]
    lev = light_here(x, y, max(0, z) + 0.5) >> 4
    items.append(('L_ENM%d' % i, cmd(40, 0, model_matrix(face, x, y, z))))
    items.append(('L_ENV%d' % i, cmd(41, 0, struct.pack('<IHH', POSEADDR[ty * VM.NPOSES + p0], len(poses[0]), 12))))
    items.append(('L_ENT%d' % i, cmd(42, 0, struct.pack('<H', len(tris)) + b''.join(model_tri(t, lev) for t in tris))))
# the thrown spears: each a MATRIX (the program turns it the way it flies and moves it; out of
# sight at first), the spear's VERTICES and its TRIANGLES
for k in range(NPROJ):
    items.append(('L_PRJM%d' % k, cmd(40, 0, model_matrix(0, 0, 0, -200))))
    items.append(('_prjv%d' % k, cmd(41, 0, struct.pack('<IHH', sym['SPEARV'], len(SPEARV), 12))))
    items.append(('_prjt%d' % k, cmd(42, 0, struct.pack('<H', len(SPEART)) + b''.join(model_tri(t, 12) for t in SPEART))))
# the fires: each a flame model (3D tongues of flame, round (0, 0, 0), 1 across and 1 high:
# its MATRIX scales it and puts it in place, flickering, or hides it while it isn't lit)
fires = [i for i, hz in enumerate(hazards) if hz['kind'] == 'fire']
FLV, flt = [], []
for k, (ang, sc) in enumerate([(0, 1.0), (60, 1.0), (120, 1.0), (30, 0.62), (90, 0.62), (150, 0.62)]):
    ca, sa = math.cos(math.radians(ang)) * sc, math.sin(math.radians(ang)) * sc
    b0 = len(FLV)
    FLV += [(-ca, -sa, 0), (ca, sa, 0), (ca, sa, sc), (-ca, -sa, sc)]
    for (i, j, kk, uv) in ((0, 1, 2, ((0, 64), (32, 64), (32, 0))), (0, 2, 3, ((0, 64), (32, 0), (0, 0)))):
        flt.append(struct.pack('<HHHH', b0 + i, b0 + j, b0 + kk, TX['T_FLAME']) +
                   b''.join(struct.pack('<II', fx(u), fx(v)) for (u, v) in uv) +
                   struct.pack('<BBBB', 1 | 4 | 16 | 64, 1, 255, 0))
if fires:
    place('FLAMEV', b''.join(struct.pack('<III', fx(a), fx(b), fx(c)) for (a, b, c) in FLV))
for i in fires:
    hz = hazards[i]
    items.append(('L_FLM%d' % i, cmd(40, 0, matrix12([hz['r'], 0, 0, hz['x'], 0, hz['r'], 0, hz['y'], 0, 0,
                                                      hz['h'], -200]))))
    items.append(('_flv%d' % i, cmd(41, 0, struct.pack('<IHH', sym['FLAMEV'], len(FLV), 12))))
    items.append(('_flt%d' % i, cmd(42, 0, struct.pack('<H', len(flt)) + b''.join(flt))))
# the particles: embers over the fires (added to what is there), steam over the vents (half
# see-through). PTAB says for each where it is in its list, its hazard, how fast it rises
# (a part of its height a tick: 1/65536s), its start in the cycle, (6 bytes 0), its lowest z
# and how far it rises (24 bytes each); the program sets each one's z every frame
prnd = random.Random(71)
embers, steam, ptab_l = [], [], []
for i, hz in enumerate(hazards):
    if hz['kind'] == 'fire':
        for k in range(hz.get('embers', 12)):
            a_, d_ = prnd.uniform(0, 2 * math.pi), prnd.uniform(0, 0.7) * hz['r']
            embers.append((hz['x'] + d_ * math.cos(a_), hz['y'] + d_ * math.sin(a_), prnd.choice((0xf92, 0xfb3, 0xf61)),
                           prnd.uniform(0.03, 0.06), i, int(65536 / prnd.uniform(40, 80)), prnd.randrange(65536),
                           hz['z'] + 0.2 * hz['h'], hz['h'] * prnd.uniform(1.2, 1.8)))
    elif hz['kind'] == 'vent' and hz.get('flame'):     # (a flame jet: its tongues of flame, added)
        for k in range(20):
            a_, d_ = prnd.uniform(0, 2 * math.pi), prnd.uniform(0, 0.5) * hz['r']
            embers.append((hz['x'] + d_ * math.cos(a_), hz['y'] + d_ * math.sin(a_),
                           prnd.choice((0xf92, 0xfb3, 0xf61, 0xfd6, 0xf40)), prnd.uniform(0.05, 0.11), i,
                           int(65536 / prnd.uniform(14, 24)), prnd.randrange(65536), hz['z'] + 0.02,
                           hz['ry'] * prnd.uniform(0.75, 1.0)))
    elif hz['kind'] == 'vent':
        for k in range(16):
            a_, d_ = prnd.uniform(0, 2 * math.pi), prnd.uniform(0, 0.35) * hz['r']
            steam.append((hz['x'] + d_ * math.cos(a_), hz['y'] + d_ * math.sin(a_), prnd.choice((0xccd, 0xdde, 0xbbc)),
                          prnd.uniform(0.15, 0.28), i, int(65536 / prnd.uniform(25, 40)), prnd.randrange(65536),
                          hz['z'] + 0.05, hz['ry'] * prnd.uniform(0.8, 1.0)))
NPART = len(embers) + len(steam)
assert NPART <= MAXPART
for name, plist, dfl in (('L_EMBERS', embers, 1 | 16), ('L_STEAM', steam, 1 | 8)):
    if plist:
        items.append((name, cmd(13, dfl, struct.pack('<H', len(plist)) +
                               b''.join(struct.pack('<IIIHH', fx(p_[0]), fx(p_[1]), fx(-200), p_[2],
                                                    int(p_[3] * 256)) for p_ in plist))))
items += [
    ('_idm', cmd(40, 0, matrix(0))),
    ('L_SPRITES', cmd(12, 0x80, struct.pack('<H', NSPR) + sprites)),
    ('_watv', cmd(41, 0, struct.pack('<IHH', sym['VERTS'], nlevel_verts, 12))),
    ('L_TRIWATER', cmd(42, 0, water)),
    ('L_END', cmd(0, 0, b'')),
]
offs = make_list('WORLDLIST', items)
# each enemy's model in the frame list, 16 bytes: its MATRIX, VERTICES and TRIANGLES
place('ENMODEL', b''.join(struct.pack('<IIII', sym['WORLDLIST'] + offs['L_ENM%d' % i], sym['WORLDLIST'] + offs['L_ENV%d' % i],
                                      sym['WORLDLIST'] + offs['L_ENT%d' % i], 0) for i in range(NEN)))
mover_mat = [sym['WORLDLIST'] + offs['L_MOVM%d' % i] for i in range(len(movers))]
place('PROJTAB', b''.join(struct.pack('<I', sym['WORLDLIST'] + offs['L_PRJM%d' % k]) for k in range(NPROJ)))
for name, plist in (('L_EMBERS', embers), ('L_STEAM', steam)):
    for k, p_ in enumerate(plist):           # (its entry: the list, its 4 byte header, its count)
        ptab_l.append(struct.pack('<IHHH6xII', sym['WORLDLIST'] + offs[name] + 6 + 16 * k, p_[4], p_[5], p_[6],
                                  fx(p_[7]), fx(p_[8])))
assert len(b''.join(ptab_l)) == 24 * NPART

make_list('INITLIST', [
    ('I_MESH', cmd(44, 1, struct.pack('<IHHIII', sym['VERTS'], len(verts), 12, sym['COLLTRIS'], len(coll),
                                      sym['COLLSURF']))),
    ('I_END', cmd(0, 0, b'')),
])
mvent = struct.pack('<HH', len(movers), 0)
for mv in movers:
    mvent += struct.pack('<II', mv['c0'], mv['cn']) + matrix12(mv['mat']) + bytes(8)
make_list('MOVELIST', [
    ('M_MOVERS', cmd(46, 0, mvent)),
    ('M_TRACE', cmd(45, 1, struct.pack('<IIIIIIIIIIII', fx(START[0]), fx(START[1]), fx(START[2]), 0, 0, 0,
                                       fx(HALF[0]), fx(HALF[1]), fx(HALF[2]), fx(0.55), fx(0.7),
                                       sym['TRACERES']))),
    ('M_END', cmd(0, 0, b'')),
])
# the enemies' moves and sight lines: a TRACE each (the program fills them in), their results
place('ERES', bytes(40 * NEN))
place('SRES', bytes(40 * NEN))
eitems, sitems = [], []
for i, (x, y, z, ty, fl) in enumerate(enemies):
    et = ETYPES[ty]
    eitems.append(('_e%d' % i, cmd(45, 1, struct.pack('<IIIIIIIIIIII', 0, 0, 0, 0, 0, 0, fx(et['hxy']),
                                                      fx(et['hxy']), fx(et['hz']), fx(0.55), fx(0.7),
                                                      sym['ERES'] + 40 * i))))
    sitems.append(('_s%d' % i, cmd(45, 0, struct.pack('<IIIIIIIIIIII', 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                                      sym['SRES'] + 40 * i))))
o = make_list('ENEMYLIST', eitems + [('_ee', cmd(0, 0, b''))])
o2 = make_list('SIGHTLIST', sitems + [('_se', cmd(0, 0, b''))])

# the tables the program reads
# enemy types, 64 bytes each
et_b = b''
for ti, et in enumerate(ETYPES):
    poses, tris = MODELS[ti]
    b = struct.pack('<HHHHIIIIIIHHHH', 0, 0, 0, 0, 0, 0,
                    fx(et['hxy']), fx(et['hz']), fx(et['speed']), fx(et['reach']), et['hp'], et['dmg'],
                    et['windup'], 0)
    # +40 sight; +44 the first pose's number, the walking and idle frames' ticks (shifts),
    # the strike's wind up frames a tick (/256); +48 triangles, +50 vertices; +52 LBASE
    b += struct.pack('<IBBBBHHI', fx(et['sight']), (ti * VM.NPOSES) & 0xff, et['wsh'], et['ish'],
                     min(255, int(round(256 * 4 / et['windup']))) if et['dmg'] else 0, len(tris), len(poses[0]), sym['LBASE%d' % ti])
    # +56 its behaviour; +57 its flags (bit 0 it glows: its own light; bit 1 solid: the player
    # can't walk through it; bit 2 calm: it never runs off); +58 its first pose (a word)
    b += struct.pack('<BBH', et.get('beh', 0), et.get('fl', 0), ti * VM.NPOSES)
    et_b += b + bytes(64 - len(b))
bank('C')
place('ETYPES', et_b)
bank('P')
# enemies, 16 bytes: x, y, z of the box's center, type, flags, the way it faces
place('ENEMIES', b''.join(struct.pack('<IIIBBH', fx(x), fx(y), fx(z + ETYPES[ty]['hz'] + 1 / 128), ty, fl,
                                      enemy_face(x, y)) for (x, y, z, ty, fl) in enemies))
# pickups, 16 bytes: x, y, z, type, (0) x 3
place('PICKUPS', b''.join(struct.pack('<IIIBBBB', fx(x), fx(y), fx(z), ty, 0, 0, 0) for (ty, x, y, z) in pickups))
# darts, 16 bytes: x, y, z, the phase (ticks; set off by a plate: the delay), its way (0 -y,
# 1 +y, 2 +x, 3 -x; +$80 a spear), its plate (0: thrown every DARTPERIOD; n: when plate n is
# stepped on)
def dart_b(d):
    x, y, z, ph = d[:4]
    dirn = d[4] if len(d) > 4 else 0
    plate = d[5] if len(d) > 5 else 0
    spear = d[6] if len(d) > 6 else 0
    return struct.pack('<IIIHBB', fx(x), fx(y), fx(z), ph, dirn | (0x80 if spear else 0), plate)


place('DARTS', b''.join(dart_b(d) for d in darts) or bytes(16))
# (4 swept downstream: in the water in its box, you are put at its landing: a, b its x, y
# (8.8), z its z, with damage)
# the hazards, 32 bytes: kind (0 fire, 1 a steam vent, 2 a current, 3 thorns), flags (a
# fire: 1 set alight when you come near), damage, x, y, z (a current: the water's surface; a
# thorn bush: its foot), half sizes x, y (a fire, a vent: its radius and height), then a, b
# (a fire: the trigger's radius (8.8); a vent: its period and blast (ticks); a current: its
# push x, y a tick (1/65536s, signed); thorns: the height (8.8)) and c (a fire: its flame
# model's MATRIX; a vent: its first wait (ticks) and its lift (16.16 a tick, in the high word))
# (5 a sound from a place: every b ticks heard within rx, its near effect a within ry and
# its far one, c less 1, beyond; the sounds' numbers from vinesnd.i) (6 icy water: in the
# water within rx, ry, hurt dmg every b ticks)
SFXNUM = {}
if any(hz['kind'] == 'sound' for hz in hazards):
    for _l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'vinesnd.i')):
        _w = _l.split()
        if len(_w) == 3 and _w[1] == 'equ' and _w[0].startswith('SFX_'):
            SFXNUM[_w[0][4:].lower()] = int(_w[2])
hz_b = b''
for i, hz in enumerate(hazards):
    k = ('fire', 'vent', 'current', 'thorns', 'sweep', 'sound', 'cold').index(hz['kind'])
    if k == 0:
        a_, b_, c_ = int(hz.get('trig', 0) * 256), 0, sym['WORLDLIST'] + offs['L_FLM%d' % i]
        rx, ry = hz['r'], hz['h']
    elif k == 1:
        a_, b_ = hz['period'], hz['blast']
        c_ = hz.get('start', 0) | (int(round(hz['lift'] / 60 * 65536)) << 16)
        rx, ry = hz['r'], hz['ry']
    elif k == 2:
        a_, b_, c_ = int(round(hz['dx'] / 60 * 65536)) & 0xffff, int(round(hz['dy'] / 60 * 65536)) & 0xffff, 0
        rx, ry = hz['rx'], hz['ry']
    elif k == 5:                        # (a sound from a place: its effects by name, from vinesnd.i)
        a_, b_ = SFXNUM[hz['near']], int(hz['period'] * 60)
        c_ = SFXNUM[hz['far']] + 1 if hz.get('far') else 0
        rx, ry = hz['range'], hz.get('nearr', hz['range'])
    elif k == 6:                        # (icy water: in it within rx, ry, hurt every b ticks)
        a_, b_, c_ = 0, int(hz['period'] * 60), 0
        rx, ry = hz['rx'], hz['ry']
    elif k == 4:                        # (swept: z is where you are put, its floor + 0.45)
        a_, b_, c_ = int(round(hz['lx'] * 256)), int(round(hz['ly'] * 256)), 0
        rx, ry = hz['rx'], hz['ry']
    else:
        a_, b_, c_ = int(hz['h'] * 256), 0, 0
        rx, ry = hz['rx'], hz['ry']
    fl_ = 0
    if k == 1:
        fl_ = 1 if hz.get('flame') else 0     # (a flame jet: its blast roars, its particles are flame)
    if k == 0:
        fl_ = (1 if hz.get('trig') else 0) | (2 if hz.get('spread') else 0) | (4 if hz.get('burnout') else 0) | \
              (8 if hz.get('gas') else 0)     # (8: a pocket of swamp gas: flares, burns out, fills again)
    hz_b += struct.pack('<BBHIIIIIHHI', k, fl_, hz.get('dmg', 0), fx(hz['x']),
                        fx(hz['y']), fx(hz['z']), fx(rx), fx(ry), a_, b_, c_)
assert len(hazards) <= MAXHAZ and len(plates) <= MAXPLATE
place('HAZARDS', hz_b or bytes(32))
place('PTAB', b''.join(ptab_l) or bytes(24))
# the pressure plates, 24 bytes: x0, x1, y0, y1, z (its top), (0)
place('PLATES', b''.join(struct.pack('<IIIIII', fx(x0), fx(x1), fx(y0), fx(y1), fx(z + 0.04), 0)
                         for (x0, x1, y0, y1, z) in plates) or bytes(24))
# where the crushers and timed darts are heard, 6 bytes a zone (the phase's HEAR): cells
# x0 <= x < x1, y0 <= y < y1, and the whole part of the player's height z0 <= z < z1
# (signed: a floor each). HEARZ is no longer used
place('HEARCRUSH', b''.join(struct.pack('<BBBBbb', *r) for r in HEAR) or bytes(6))
# the waystones, 16 bytes: x, y, z (the floor), the way you face there, (0)
place('SAVES', b''.join(struct.pack('<IIIHH', fx(x), fx(y), fx(z), yaw, 0) for (x, y, z, yaw) in SAVES) or bytes(16))
# the words the program shows: zero ended, at most 63 characters (the 65816 copies them)
for n in ('NAME', 'DESC', 'TNAME', 'MSTART', 'MFOUND', 'MOPEN'):
    t = globals()['PH_' + n]
    assert len(t) <= 63 and t == t.upper(), (n, t)
    place('S_' + n, t.encode('ascii') + b'\0')
# movers, 64 bytes: kind, need, phase (2), the matrix's address in WORLDLIST (4), the low
# and high z (4, 4), the z it starts at (4), x, y (4, 4); the trigger's x, y, radius (4, 4,
# 4); size, length, speed (4, 4, 4: 16.16; speed a tick); spin (4: a boulder's binary angle
# a unit rolled, a swing's amplitude); its way, damage, delay, rate (2 each: a swing's
# binary angle a tick)
mt = b''
for i, mv in enumerate(movers):
    tg = mv['trig']
    mt += struct.pack('<BBHIIIIIIIIIIIIiHHHH', mv['kind'], mv['need'], mv['phase'], mover_mat[i], fx(mv['zlo']),
                      fx(mv['zhi']), fx(mv['z']), fx(mv['x']), fx(mv['y']), fx(tg[0]), fx(tg[1]), fx(tg[2]),
                      fx(mv['size']), fx(mv['length']), fx(mv['speed']), mv['spin'], mv['dirn'], mv['dmg'],
                      mv['delay'], mv['rate'])
assert len(mt) == 64 * len(movers)
place('MOVERTAB', mt)
# the phase's header: where its lists and tables are, how many of each thing, where you
# start, the pool, the altar, the light grid (little endian; PH_name = a field's offset)
assert NEN <= MAXEN and NPICK <= MAXPICK and NDART <= MAXDART and len(movers) <= MAXMOV and NHEAR <= MAXHEAR
assert len(SOCKETS) <= MAXSOCK and NSAVE <= MAXSAVE and sum(1 for p_ in pickups if p_[0] == 1) >= PH_QUOTA
SPR0 = sym['L_SPRITES'] + 6             # (the sprites: the static ones, the pickups, the darts,
                                        # the waystones, the way out's light)
PH_FIELDS = [
    ('MAGIC', 'I', 0x48504356), ('NUMBER', 'H', PHASENUM), ('VERSION', 'H', 5),
    ('WORLD', 'I', sym['WORLDLIST']), ('INIT', 'I', sym['INITLIST']), ('MOVE', 'I', sym['MOVELIST']),
    ('ENLIST', 'I', sym['ENEMYLIST']), ('SIGHT', 'I', sym['SIGHTLIST']), ('MTRACE', 'I', sym['M_TRACE']),
    ('MMOVERS', 'I', sym['M_MOVERS']), ('SKYM', 'I', sym['L_SKYM']), ('ENMODEL', 'I', sym['ENMODEL']),
    ('ERES', 'I', sym['ERES']), ('SRES', 'I', sym['SRES']), ('ENEMIES', 'I', sym['ENEMIES']),
    ('PICKUPS', 'I', sym['PICKUPS']), ('DARTS', 'I', sym['DARTS']), ('MOVERTAB', 'I', sym['MOVERTAB']),
    ('HEAR', 'I', sym['HEARCRUSH']), ('LGRID', 'I', sym['LIGHTGRID']),
    ('SPRPICK', 'I', SPR0 + 32 * NSTATIC), ('SPRDART', 'I', SPR0 + 32 * (NSTATIC + NPICK)),
    ('NEN', 'H', NEN), ('NPICK', 'H', NPICK), ('NDART', 'H', NDART), ('NMOVERS', 'H', len(movers)),
    ('NHEAR', 'H', NHEAR), ('GRIDW', 'H', W), ('GRIDH', 'H', H), ('YAW', 'H', START[3]),
    ('STARTX', 'I', fx(START[0])), ('STARTY', 'I', fx(START[1])), ('STARTZ', 'I', fx(START[2])),
    ('ALTARX', 'I', fx(ALTAR[0])), ('ALTARY', 'I', fx(ALTAR[1])),
    ('POOLX0', 'I', fx(POOL[0])), ('POOLX1', 'I', fx(POOL[1])), ('POOLY0', 'I', fx(POOL[2])), ('POOLY1', 'I', fx(POOL[3])),
    ('WATERZ', 'I', fx(WATERZ)), ('HEARZ', 'I', fx(HEARZ)), ('GRIDZ0', 'I', fx(GZ0)), ('DARTLEN', 'I', fx(DARTLEN)),
    # (version 2: the journey) the words, the waystones, the way out
    ('SNAME', 'I', sym['S_NAME']), ('SDESC', 'I', sym['S_DESC']), ('STNAME', 'I', sym['S_TNAME']),
    ('SMSTART', 'I', sym['S_MSTART']), ('SMFOUND', 'I', sym['S_MFOUND']), ('SMOPEN', 'I', sym['S_MOPEN']),
    ('SAVES', 'I', sym['SAVES']), ('SPRSAVE', 'I', SPR0 + 32 * (NSTATIC + NPICK + NDART)),
    ('SPREXIT', 'I', SPR0 + 32 * (NSTATIC + NPICK + NDART + NSAVE)),
    ('EXITX0', 'I', fx(EXIT[0])), ('EXITX1', 'I', fx(EXIT[1])), ('EXITY0', 'I', fx(EXIT[2])),
    ('EXITY1', 'I', fx(EXIT[3])), ('EXITZ', 'I', fx(EXIT[4])),
    ('QUOTA', 'H', PH_QUOTA), ('NTREAS', 'H', sum(1 for p_ in pickups if p_[0] == 1)), ('NEXT', 'H', PH_NEXT),
    ('TVALUE', 'H', PH_TVALUE), ('RVALUE', 'H', PH_RVALUE), ('NSAVE', 'H', NSAVE), ('TSOUND', 'H', PH_TSOUND),
    # (version 3: the hazards) their table, the particles' table, the plates, the pits' depth
    ('HAZARDS', 'I', sym['HAZARDS']), ('PTAB', 'I', sym['PTAB']), ('PLATES', 'I', sym['PLATES']),
    ('VOIDZ', 'I', fx(VOIDZ)), ('NHAZ', 'H', len(hazards)), ('NPART', 'H', NPART), ('NPLATE', 'H', len(plates)),
    # (version 4: the creatures) the thrown spears' MATRIX commands
    ('PROJ', 'I', sym['PROJTAB']), ('NPROJ', 'H', NPROJ),
    # (version 5: the jungle) the sockets that light as the treasure is found
    ('SPRSOCK', 'I', SPR0 + 32 * (NSTATIC + NPICK + NDART + NSAVE + 1)), ('NSOCK', 'H', len(SOCKETS)),
    # (the caves) the LIGHT command, for the light the player carries (mode 4: the program sets
    # the lamp's light and reach each frame)
    ('LIGHTC', 'I', sym['WORLDLIST'] + offs['L_LIGHT']),
    # (the caves) the sky drawn only from this y north (0: everywhere; the program moves it out
    # of sight elsewhere, so the cracks between the rock's faces don't show it)
    ('SKYY', 'I', fx(globals().get('SKYY', 0))),
    # (the swamp) where a crocodile (its type's flag bit 3) floats in the water, its middle's
    # height (its eyes just out of the water)
    ('FLOATZ', 'I', fx(globals().get('FLOATZ', -1000.0))),
]
hdr = b''
phoff = {}
for (n, f, v) in PH_FIELDS:
    phoff['PH_' + n] = len(hdr)
    hdr += struct.pack('<' + f, v)
assert len(hdr) <= PHDRSIZE
patch('PHDR', 0, hdr)

# what the programs may use: the common data's names and the constants every phase shares,
# the header's offsets, the texture numbers (vinecommon.i, .a). The phase's own names go to
# vinephase7.i, only to look at.
common = {k: v for k, v in sym.items() if PLACED.get(k) == 'C' and not k.startswith('_')}
common.update(phoff)
common.update({
    'COMMON': COMMON, 'PHASE': PHASE, 'PHDRSIZE': PHDRSIZE, 'PH_MAGICV': 0x48504356, 'DEPTHBUF': DEPTHBUF,
    'MAXEN': MAXEN, 'MAXPICK': MAXPICK, 'MAXDART': MAXDART, 'MAXMOV': MAXMOV, 'MAXHEAR': MAXHEAR,
    'MAXSAVE': MAXSAVE, 'SLOTX': SLOTX, 'NSLOT': NSLOT, 'PH_VERSIONV': 5, 'MAXSOCK': MAXSOCK, 'MAXPROJ': NPROJ, 'ET_BEH': 56, 'ET_FLG': 57, 'ET_POSEW': 58,
    'MAXHAZ': MAXHAZ, 'MAXPLATE': MAXPLATE, 'MAXPART': MAXPART,
    'EYE': fx(EYE), 'HALFZ': fx(HALF[2]), 'NPOSES': VM.NPOSES, 'P_WALK0': VM.WALK0, 'P_STRIKE0': VM.STRIKE0,
    'P_HURT': VM.HURT0, 'P_DEAD0': VM.DEAD0, 'P_SLEEP': VM.SLEEP0, 'BARX': BARX, 'BARW': BARW, 'NCOMTEX': NCOMTEX,
    'NWATERF': NWATERF, 'NANIM': len(ANIMTEX),
})
for n, i in TX.items():
    common[n] = i
phase = {k: v for k, v in sym.items() if PLACED.get(k) == 'P' and not k.startswith('_')}
phase.update({'NEN': NEN, 'NPICK': NPICK, 'NDART': NDART, 'NMOVERS': len(movers), 'NSTATIC': NSTATIC, 'NSPR': NSPR})
cbuf, pbuf = BANKS['C'][1], BANKS['P'][1]
if COMMON + len(cbuf) > COMMONEND:
    raise SystemExit('the common data runs past $%X (to $%X)' % (COMMONEND, COMMON + len(cbuf)))
if PHASE + len(pbuf) > PHASEEND:
    raise SystemExit('the phase runs past $%X' % PHASEEND)

outdir = sys.argv[1]
open(outdir + '/vinephase%d.bin' % PHASENUM, 'wb').write(pbuf)
outs = [('vinephase%d.i' % PHASENUM, phase, 'phase %d (PHASE%d, at $%X): to look at only'
         % (PHASENUM, PHASENUM, PHASE), '%-16s equ\t$%X\n')]
if WRITECOMMON:
    open(outdir + '/vinecommon.bin', 'wb').write(cbuf)
    outs += [('vinecommon.i', common, 'the common data (VINECOMMON, at $%X)' % COMMON, '%-16s equ\t$%X\n'),
             ('vinecommon.a', common, 'the common data (VINECOMMON, at $%X)' % COMMON, '%-16s = $%X\n')]
else:
    try:
        same = open(outdir + '/vinecommon.bin', 'rb').read() == bytes(cbuf)
    except OSError:
        same = False
    if not same:
        raise SystemExit('vinegen: %s/vinecommon.bin is missing or not this run\'s: build it with --common first'
                         % outdir)
for (fn, d, title, fmt) in outs:
    with open(outdir + '/' + fn, 'w') as f:
        f.write('; %s - made by vinegen.py: %s\n' % (fn, title))
        for k in sorted(d, key=lambda k: (d[k], k)):
            f.write(fmt % (k, d[k] & 0xffffffff))
print('vinegen: common $%X-$%X, phase %d $%X-$%X, %d textures, %d vertices, %d level + %d mover triangles, %d collision, '
      'light map %d x %d (%d), %d enemies, %d sprites, %d trees + %d palms + %d ferns (%d vertices, %d triangles)' %
      (COMMON, COMMON + len(cbuf) - 1, PHASENUM, PHASE, PHASE + len(pbuf) - 1, len(textures), len(verts), len(lvl_tris),
       sum(len(t) for t in mov_tris), len(coll), LMW, lmh, NLM, NEN, NSPR, len(trees), len(palms), len(ferns),
       len(FV), len(FT)))
