#!/usr/bin/env python3
# foundrygen.py - draws Foundry Fall's graphics and lays out its levels (docs/foundry.md).
# It writes them as foundrygfx.bin, which both versions load at $30000 (so both get exactly
# the same bytes), and where each thing is in it for both assemblers: foundrygfx.i (vasm,
# foundry68.s) and foundrygfx.a (acme, foundry816.a).
#
# Pictures are $0RGB words, little endian, row by row. So are the levels' numbers.
#
# usage: python3 foundrygen.py [outdir]

import sys, os, random

KEY = 0x0F0F                    # see-through, and the video memory over the tile layer

# ---- a little drawing kit -----------------------------------------------------------------

class Pic:
    def __init__(s, w, h, fill=KEY):
        s.w, s.h = w, h
        s.p = [[fill] * w for _ in range(h)]
    def set(s, x, y, c):
        if 0 <= x < s.w and 0 <= y < s.h and c is not None:
            s.p[y][x] = c
    def get(s, x, y):
        return s.p[y][x]
    def rect(s, x, y, w, h, c):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                s.set(xx, yy, c)
    def hline(s, x0, x1, y, c):
        for x in range(min(x0, x1), max(x0, x1) + 1):
            s.set(x, y, c)
    def vline(s, x, y0, y1, c):
        for y in range(min(y0, y1), max(y0, y1) + 1):
            s.set(x, y, c)
    def line(s, x0, y0, x1, y1, c):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        e = dx + dy
        while True:
            s.set(x0, y0, c)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * e
            if e2 >= dy:
                e += dy; x0 += sx
            if e2 <= dx:
                e += dx; y0 += sy
    def mirror(s):
        m = Pic(s.w, s.h)
        for y in range(s.h):
            m.p[y] = list(reversed(s.p[y]))
        return m
    def words(s):
        out = []
        for row in s.p:
            for c in row:
                out += [c & 0xff, (c >> 8) & 0xff]
        return out
    def blit(s, o, x, y):
        for yy in range(o.h):
            for xx in range(o.w):
                if o.p[yy][xx] != KEY:
                    s.set(x + xx, y + yy, o.p[yy][xx])

def shade(c, d):
    r, g, b = (c >> 8) & 15, (c >> 4) & 15, c & 15
    r, g, b = [max(0, min(15, v + d)) for v in (r, g, b)]
    return (r << 8) | (g << 4) | b

# ---- the Clinkers: foundry workers in yellow hard hats ---------------------------------------
# Facing right; the feet are on row 15 around column 8 (the game puts a sprite's top left at
# x - 8, y - 15)

HELM, HELMD, LAMP = 0xFC2, 0xB80, 0xFFE
SKIN, EYE = 0xFB8, 0x000
SUIT, SUITD = 0x37D, 0x24A
BOOT = 0x432
GLOVE = 0xEEE
METAL, HANDLE = 0x99A, 0xA62
BRICK, BRICKD = 0xE95, 0xB63
CANOPY, CANOPYD = 0xE43, 0xA21

def head(p, dx=0, dy=0, look=1):
    # helmet rows 4-5, face 6-8
    p.hline(6 + dx, 9 + dx, 4 + dy, HELM)
    p.hline(5 + dx, 10 + dx, 5 + dy, HELM)
    p.set(5 + dx, 5 + dy, HELMD)
    p.set(10 + dx, 4 + dy, LAMP)
    p.rect(6 + dx, 6 + dy, 4, 3, SKIN)
    if look:
        p.set(9 + dx, 7 + dy, EYE)

def body(p, dx=0, dy=0):
    p.rect(6 + dx, 9 + dy, 4, 4, SUIT)
    p.vline(6 + dx, 9 + dy, 12 + dy, SUITD)

def legs(p, kind, dy=0):
    # kind: 0 spread, 1 mid, 2 together, 3 mid (the other way)
    if kind == 0:
        p.set(6, 13 + dy, SUITD); p.set(9, 13 + dy, SUITD)
        p.set(5, 14 + dy, SUITD); p.set(10, 14 + dy, SUITD)
        p.hline(4, 5, 15, BOOT); p.hline(10, 11, 15, BOOT)
    elif kind in (1, 3):
        p.set(7, 13 + dy, SUITD); p.set(9, 13 + dy, SUITD)
        p.set(6 if kind == 1 else 7, 14 + dy, SUITD); p.set(9, 14 + dy, SUITD)
        p.hline(5 if kind == 1 else 6, 6 if kind == 1 else 7, 15, BOOT); p.hline(9, 10, 15, BOOT)
    else:
        p.vline(7, 13 + dy, 14, SUITD); p.vline(8, 13 + dy, 14, SUITD)
        p.hline(7, 9, 15, BOOT)

def clinker(pose, f):
    p = Pic(16, 16)
    if pose == 'walk':
        bob = 1 if f in (1, 3) else 0
        head(p, 0, bob - 1 + 1 - 1 + bob * 0)
        body(p)
        legs(p, f)
        if f == 0:
            p.set(10, 10, GLOVE); p.set(5, 11, GLOVE)
        elif f == 2:
            p.set(5, 10, GLOVE); p.set(10, 11, GLOVE)
        else:
            p.set(8, 11, GLOVE)
    elif pose == 'fall':
        head(p, 0, 0)
        body(p)
        legs(p, 2)
        a = f & 1
        p.set(5, 7 + a, GLOVE); p.set(4, 6 + a, GLOVE)
        p.set(10, 7 + a, GLOVE); p.set(11, 6 + a, GLOVE)
    elif pose == 'climb':
        # facing the wall on the right, hands up on it
        up = f & 1
        head(p, 1, 0)
        body(p, 1)
        p.set(11, 4 + up * 2, GLOVE); p.set(11, 8 - up * 2, GLOVE)
        p.vline(8, 13, 14 - up, SUITD); p.vline(9, 13, 14 - (1 - up), SUITD)
        p.set(10, 15 - up, BOOT); p.set(10, 14 + up, BOOT)
    elif pose == 'float':
        head(p, 0, 2)
        body(p, 0, 2)
        p.rect(7, 15, 3, 1, BOOT)
        # a canopy on a stick
        sway = 1 if f else 0
        p.hline(3 + sway, 12 + sway, 1, CANOPY)
        p.hline(2 + sway, 13 + sway, 2, CANOPY)
        for x in range(2 + sway, 14 + sway, 3):
            p.set(x, 2, CANOPYD)
        p.vline(8, 3, 5, HANDLE)
        p.set(9, 11, GLOVE)
    elif pose == 'block':
        head(p)
        body(p)
        legs(p, 0)
        p.hline(2, 5, 9 + f, GLOVE); p.hline(10, 13, 9 + f, GLOVE)
        p.hline(3, 5, 10, SUIT); p.hline(10, 12, 10, SUIT)
    elif pose == 'build':
        head(p, 0, f & 1)
        body(p, 0, f & 1)
        legs(p, 2)
        if f < 2:
            p.rect(10, 9 + f, 3, 2, BRICK); p.set(10, 10 + f, GLOVE)
        else:
            p.rect(11, 13, 3, 2, BRICK); p.set(10, 12, GLOVE)
    elif pose == 'shrug':
        head(p)
        body(p)
        legs(p, 2)
        p.set(5, 8 - f, GLOVE); p.set(10, 8 - f, GLOVE)
        p.set(5, 9, SUIT); p.set(10, 9, SUIT)
    elif pose == 'bash':
        head(p)
        body(p)
        legs(p, 0 if f & 1 else 2)
        if f in (0, 2):
            p.hline(10, 13, 10, GLOVE)
            p.rect(13, 9, 2, 3, METAL)
        else:
            p.hline(10, 11, 10, GLOVE)
            p.rect(11, 9, 2, 3, METAL)
    elif pose == 'mine':
        head(p)
        body(p)
        legs(p, 0)
        # a pickaxe swung over and down
        if f < 2:
            p.line(9, 9, 12, 5, HANDLE); p.hline(11, 14, 4, METAL)
            p.set(9, 9, GLOVE)
        else:
            p.line(9, 10, 13, 13, HANDLE); p.vline(14, 11, 15, METAL)
            p.set(9, 10, GLOVE)
    elif pose == 'dig':
        head(p, 0, f)
        body(p, 0, f)
        legs(p, 0)
        p.vline(8, 10 + f, 15, HANDLE); p.hline(6, 10, 15, METAL)
        p.set(7, 10 + f, GLOVE); p.set(9, 10 + f, GLOVE)
    elif pose == 'splat':
        w = [2, 4, 6, 7][f]
        p.hline(8 - w, 8 + w, 15, SUIT)
        p.hline(8 - w + 1, 8 + w - 1, 14, HELM if f < 2 else SUITD)
        if f < 2:
            p.hline(7, 9, 13, HELM)
        for i in range(f):
            p.set(8 - w - 1 + i, 13 - i, SUITD)
    elif pose == 'burn':
        flame = [0xFF2, 0xF80, 0xE30]
        h = 6 + f * 2
        head(p, 0, f)
        body(p, 0, f)
        for x in range(4, 12):
            top = 15 - (h - abs(x - 8) * 2 - ((x + f) % 2) * 2)
            for y in range(max(0, top), 16):
                c = flame[(y + x + f) % 3]
                if (x + y + f) % 4:
                    p.set(x, y, c)
    elif pose == 'exit':
        # waving, then going in (smaller and smaller)
        if f < 2:
            head(p); body(p); legs(p, 2)
            p.set(10, 5 + f, GLOVE); p.set(10, 7, GLOVE); p.set(5, 11, GLOVE)
        else:
            s = 1 if f == 2 else 2
            p.rect(7, 9 + s * 2, 3, 2, HELM)
            p.rect(7, 11 + s * 2, 3, 5 - s * 2, SUIT)
    elif pose == 'boom':
        cols = [0xFFF, 0xFF4, 0xF82, 0xA30]
        r = [3, 6, 8, 7][f]
        cx, cy = 8, 10
        rnd = random.Random(f * 7 + 3)
        for y in range(16):
            for x in range(16):
                d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
                if d <= r and rnd.random() < (0.95 if f < 3 else 0.5):
                    p.set(x, y, cols[min(3, int(d / max(1, r) * 3) + (1 if f == 3 else 0))])
    return p

DIRPOSES = [('walk', 4), ('fall', 2), ('climb', 4), ('float', 2), ('build', 4),
            ('shrug', 2), ('bash', 4), ('mine', 4)]
NONDIR = [('block', 2), ('dig', 2), ('splat', 4), ('burn', 4), ('exit', 4), ('boom', 4)]

def sprites():
    right, names, n = [], {}, 0
    for pose, cnt in DIRPOSES:
        names[pose] = n
        for f in range(cnt):
            right.append(clinker(pose, f))
        n += cnt
    ndir = n
    left = [p.mirror() for p in right]
    allp = right + left
    for pose, cnt in NONDIR:
        names[pose] = len(allp)
        for f in range(cnt):
            allp.append(clinker(pose, f))
    return allp, names, ndir

def digits():
    # 8 x 8 countdown digits 1-5, white with a dark outline
    font = {
        1: ["010", "110", "010", "010", "111"],
        2: ["111", "001", "111", "100", "111"],
        3: ["111", "001", "011", "001", "111"],
        4: ["101", "101", "111", "001", "001"],
        5: ["111", "100", "111", "001", "111"],
    }
    out = []
    for d in range(1, 6):
        p = Pic(8, 8)
        g = font[d]
        for y in range(5):
            for x in range(3):
                if g[y][x] == '1':
                    for oy in (-1, 0, 1):
                        for ox in (-1, 0, 1):
                            if p.get(min(7, max(0, 2 + x + ox)), min(7, max(0, 1 + y + oy))) == KEY:
                                p.set(2 + x + ox, 1 + y + oy, 0x200)
        for y in range(5):
            for x in range(3):
                if g[y][x] == '1':
                    p.set(2 + x, 1 + y, 0xFF8)
        out.append(p)
    return out

def torches():
    # a wall torch: an iron bracket and a flame, 4 frames
    out = []
    for f in range(4):
        p = Pic(16, 16)
        p.rect(6, 10, 4, 2, 0x555); p.rect(7, 12, 2, 4, 0x444); p.hline(5, 10, 9, 0x666)
        rnd = random.Random(100 + f)
        for y in range(1, 9):
            w = [1, 1, 2, 2, 3, 3, 3, 2][y - 1]
            sway = (rnd.randint(-1, 1) if y < 5 else 0)
            for x in range(8 - w + sway, 8 + w + sway):
                c = 0xFF6 if abs(x - 8) < w - 1 and y > 3 else (0xFC2 if y > 2 else 0xF71)
                if y == 8:
                    c = 0xFA2
                p.set(x, y, c)
        out.append(p)
    return out

def chute(f=0):
    # the hopper the Clinkers drop out of: 32 x 24; frame 1 has its warning lamp lit
    p = Pic(32, 24)
    for y in range(24):
        inset = 0 if y < 6 else min(8, (y - 6) // 2)
        p.hline(inset, 31 - inset, y, 0x667 if y % 4 else 0x778)
        p.set(inset, y, 0x334); p.set(31 - inset, y, 0x334)
    p.rect(0, 0, 32, 3, 0x889)
    for x in range(2, 31, 6):
        p.set(x, 1, 0x445)
    p.rect(12, 18, 8, 6, 0x111)            # the mouth
    p.hline(10, 21, 4, 0xA82); p.hline(10, 21, 5, 0x861)   # a warning stripe
    for x in range(10, 22, 3):
        p.set(x, 4, 0x222); p.set(x + 1, 5, 0x222)
    lamp = 0xF31 if f else 0x611
    p.rect(3, 6, 3, 3, lamp); p.rect(26, 6, 3, 3, 0x611 if f else 0xF31)
    return p

def door(f=0):
    # the way out: an arched steel doorway glowing inside, 32 x 32 (the bottom row is the
    # floor's level). 4 frames: the glow flickers
    p = Pic(32, 32)
    flick = [0, 1, 0, -1][f]
    for y in range(32):
        for x in range(32):
            dx = x - 15.5
            inside_arch = (y >= 10 and 4 <= x <= 27) or (y < 10 and dx * dx + (y - 10) ** 2 <= 12 * 12 and y >= 0)
            if inside_arch:
                p.set(x, y, 0x556)
    for y in range(32):
        for x in range(32):
            dx = x - 15.5
            if (y >= 12 and 8 <= x <= 23) or (y < 12 and dx * dx + (y - 12) ** 2 <= 8 * 8):
                glow = max(0, min(15, 15 - (31 - y) // 3 + flick + ((x + y + f) % 5 == 0)))
                p.set(x, y, (glow << 8) | (max(0, glow - 5) << 4) | 0x1)
    for y in range(12, 32, 5):
        p.hline(4, 7, y, 0x778); p.hline(24, 27, y, 0x778)
    p.hline(2, 29, 31, 0x445)
    return p

def texture(kind):
    rnd = random.Random({'rock': 11, 'steel': 22, 'brick': 33}[kind])
    p = Pic(64, 64, 0)
    for y in range(64):
        for x in range(64):
            if kind == 'rock':
                # rusted slag: warm browns with darker pits and bright flecks
                c = 0x743
                n = rnd.randint(-2, 2)
                if (x * 7 + y * 13) % 29 == 0 or rnd.random() < 0.04:
                    n -= 3
                if rnd.random() < 0.02:
                    c = 0xC73; n = 0
                p.set(x, y, shade(c, n))
            elif kind == 'steel':
                # riveted plates, 16 x 16
                px, py = x % 16, y % 16
                c = 0x889 + (0x111 if (x // 16 + y // 16) % 2 else 0)
                if px == 0 or py == 0:
                    c = 0xBBC
                elif px == 15 or py == 15:
                    c = 0x556
                elif (px, py) in ((3, 3), (12, 3), (3, 12), (12, 12)):
                    c = 0xDDE
                elif (px, py) in ((4, 4), (13, 4), (4, 13), (13, 13)):
                    c = 0x445
                p.set(x, y, c)
            else:
                # bricks 16 x 8, mortar between
                row = y // 8
                off = 8 if row % 2 else 0
                bx, by = (x + off) % 16, y % 8
                if by == 7 or bx == 15:
                    c = 0x654
                else:
                    c = shade(0xA53 + (0x100 if (x + off) // 16 % 3 == 0 else 0), rnd.randint(-1, 1))
                    if by == 0:
                        c = shade(c, 2)
                p.set(x, y, c)
    return p

# the tile layer's tiles: the plant behind the terrain, then the lava
T_WALL, T_PANEL, T_GIRDER, T_BRACE, T_PIPEH, T_PIPEV, T_JOINT, T_VENT = range(8)
T_LAVATOP, T_LAVA, T_FAN = 8, 12, 16   # 4 frames each (the game turns them over)

def tiles():
    out = []
    rnd = random.Random(44)
    base = 0x112
    def wall():
        p = Pic(16, 16, base)
        for y in range(16):
            for x in range(16):
                if x % 8 == 0:
                    p.set(x, y, 0x101)
                elif rnd.random() < 0.08:
                    p.set(x, y, 0x213)
        return p
    p = wall(); out.append(p)                                   # T_WALL
    p = wall(); p.rect(1, 1, 14, 14, 0x223); p.hline(1, 14, 1, 0x334)
    for (x, y) in ((2, 2), (13, 2), (2, 13), (13, 13)):
        p.set(x, y, 0x556)
    out.append(p)                                               # T_PANEL
    p = wall(); p.rect(0, 5, 16, 6, 0x422); p.hline(0, 15, 5, 0x633); p.hline(0, 15, 10, 0x311)
    for x in range(2, 16, 5):
        p.set(x, 7, 0x744)
    out.append(p)                                               # T_GIRDER
    p = wall(); p.line(0, 0, 15, 15, 0x422); p.line(1, 0, 15, 14, 0x422)
    p.line(15, 0, 0, 15, 0x422); p.line(14, 0, 0, 14, 0x422)
    p.rect(0, 0, 16, 2, 0x533); p.rect(0, 14, 16, 2, 0x311)
    out.append(p)                                               # T_BRACE
    p = wall(); p.rect(0, 5, 16, 6, 0x244); p.hline(0, 15, 6, 0x377); p.hline(0, 15, 10, 0x133)
    out.append(p)                                               # T_PIPEH
    p = wall(); p.rect(5, 0, 6, 16, 0x244); p.vline(6, 0, 15, 0x377); p.vline(10, 0, 15, 0x133)
    out.append(p)                                               # T_PIPEV
    p = wall(); p.rect(5, 0, 6, 16, 0x244); p.rect(0, 5, 16, 6, 0x244)
    p.rect(3, 3, 10, 10, 0x355); p.rect(4, 4, 8, 8, 0x266)
    out.append(p)                                               # T_JOINT
    p = Pic(16, 16, 0x223)
    for y in range(2, 14, 3):
        p.hline(2, 13, y, 0x001); p.hline(2, 13, y + 1, 0x334)
    out.append(p)                                               # T_VENT
    for top in (1, 0):
        for f in range(4):
            r2 = random.Random(70 + f + top * 10)
            p = Pic(16, 16)
            for y in range(16):
                for x in range(16):
                    v = (x * 3 + y * 5 + f * 4) % 16
                    c = 0xD20 if v < 8 else 0xF50
                    if r2.random() < 0.15:
                        c = 0xF92
                    if top and y < 3:
                        wave = int(1.5 + 1.5 * ((x + f * 4) % 8 < 4))
                        if y < wave:
                            c = KEY       # (the see-through color: the wall tile is
                        elif y == wave:   #  drawn under the lava's surface by the game)
                            c = 0xFD4
                    p.set(x, y, c)
            # the surface tile's sky: the plain wall
            if top:
                w = out[T_WALL]
                for y in range(16):
                    for x in range(16):
                        if p.get(x, y) == KEY:
                            p.set(x, y, w.get(x, y))
            out.append(p)
    for f in range(4):
        # an extractor fan, turning
        p = Pic(16, 16, 0x223)
        p.rect(1, 1, 14, 14, 0x112)
        import math
        for b in range(3):
            a = (b * 120 + f * 30) * math.pi / 180
            for r in range(1, 7):
                for w in (-0.25, 0, 0.25):
                    x = int(round(7.5 + r * math.cos(a + w)))
                    y = int(round(7.5 + r * math.sin(a + w)))
                    p.set(x, y, 0x778 if r > 2 else 0x99A)
        p.rect(7, 7, 2, 2, 0xBBC)
        out.append(p)
    return out

# ---- the panel's icons: 16 x 16 ---------------------------------------------------------------

def icons(sprs, names):
    out = []
    p = Pic(16, 16); p.rect(3, 7, 10, 3, 0xFFF); out.append(p)                    # -
    p = Pic(16, 16); p.rect(3, 7, 10, 3, 0xFFF); p.rect(7, 3, 3, 10, 0xFFF); out.append(p)  # +
    out.append(sprs[names['climb']])
    out.append(sprs[names['float']])
    p = Pic(16, 16)                                                              # bomb
    for y in range(16):
        for x in range(16):
            if (x - 7) ** 2 + (y - 9) ** 2 <= 20:
                p.set(x, y, 0x333 if (x - 6) ** 2 + (y - 8) ** 2 > 3 else 0x888)
    p.line(9, 5, 12, 2, 0xA62); p.set(13, 1, 0xFF4); p.set(12, 1, 0xF82); p.set(13, 2, 0xF82)
    out.append(p)
    out.append(sprs[names['block']])
    out.append(sprs[names['build']])
    out.append(sprs[names['bash']])
    out.append(sprs[names['mine'] + 2])
    out.append(sprs[names['dig']])
    p = Pic(16, 16); p.rect(4, 3, 3, 10, 0xFFF); p.rect(9, 3, 3, 10, 0xFFF); out.append(p)  # pause
    p = Pic(16, 16)                                                              # nuke: a burst
    for y in range(16):
        for x in range(16):
            d = (x - 8) ** 2 + (y - 8) ** 2
            if d <= 49 and (x + y) % 2 == 0 or d <= 16:
                p.set(x, y, 0xFF4 if d <= 9 else (0xF82 if d <= 25 else 0xC30))
    out.append(p)
    return out

def arrows():
    # the "more this way" arrows at the playfield's edges: left, right; bright and dim
    out = []
    for bright in (1, 0):
        p = Pic(16, 16)
        fill, edge = (0xFD4, 0x420) if bright else (0xA82, 0x210)
        for y in range(16):
            for x in range(16):
                dx, dy = x - 3, abs(y - 7.5)
                if dx >= 0 and dy <= 7 - dx * 0.9 and x < 12:
                    p.set(x, y, fill)
        for y in range(16):
            for x in range(16):
                if p.get(x, y) == KEY:
                    for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        xx, yy = x + ox, y + oy
                        if 0 <= xx < 16 and 0 <= yy < 16 and p.get(xx, yy) == fill:
                            p.set(x, y, edge)
                            break
        out.append(p.mirror())              # pointing left
        out.append(p)                       # pointing right
    return out

def selcursor():
    # a selection box with a dot in the middle: a cursor record (hot spot 7, 8)
    p = Pic(16, 16)
    W, B = 0xFFF, 0x000
    for (x0, y0, dx, dy) in ((1, 1, 1, 1), (14, 1, -1, 1), (1, 15, 1, -1), (14, 15, -1, -1)):
        for i in range(4):
            p.set(x0 + dx * i, y0, W); p.set(x0, y0 + dy * i, W)
    for y in range(16):
        for x in range(16):
            if p.get(x, y) == KEY:
                for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    xx, yy = x + ox, y + oy
                    if 0 <= xx < 16 and 0 <= yy < 16 and p.get(xx, yy) == W:
                        p.set(x, y, B)
                        break
    p.set(7, 8, W)
    return [7, 8, KEY & 0xff, KEY >> 8] + p.words()

# ---- the levels ------------------------------------------------------------------------------
# The playfield is 480 x 224. Terrain is drawn from these pieces, in order, into the mask:
#   RECT x, y, w, h, material     a rectangle
#   RAMP x, y, w, h, material, d  a right triangle: d 0 rises to the right, 1 to the left
# Materials: 1 rusted slag (diggable), 4 brick (diggable), 2 steel (not), 8 lava (deadly;
# 16 pixel aligned: the tile layer shows it). The hatch's drop point and the exit's
# doorstep are where a Clinker's feet are.

ROCK, STEEL, LAVA, BRICKM = 1, 2, 8, 4
SKILLS = ['climb', 'float', 'bomb', 'block', 'build', 'bash', 'mine', 'dig']

def L(name, total, need, rate, minutes, hatch, exit_, skills, pieces, style=0, width=480):
    # width: 480 (one screen) up to 960, a multiple of 16; wider levels scroll
    assert width % 16 == 0 and 480 <= width <= 960
    return dict(name=name, total=total, need=need, rate=rate, minutes=minutes, hatch=hatch,
                exit=exit_, skills=skills, pieces=pieces, style=style, width=width)

def R(x, y, w, h, m):
    return ('R', x, y, w, h, m)

def RAMP(x, y, w, h, m, d):
    return ('T', x, y, w, h, m, d)

def sk(**k):
    return [k.get(s, 0) for s in SKILLS]

LEVELS = [
    L("FIRST SHIFT", 10, 50, 50, 5, (60, 130), (420, 199), sk(dig=2, build=2, block=2),
      [R(0, 200, 480, 24, ROCK), R(300, 194, 40, 6, BRICKM)]),
    L("DIG DEEP", 10, 70, 50, 5, (70, 70), (400, 183), sk(dig=5),
      [R(0, 120, 480, 16, ROCK), R(0, 184, 480, 40, ROCK), R(0, 136, 16, 48, STEEL),
       R(464, 136, 16, 48, STEEL)], 1),
    L("LAVA RUN", 12, 60, 40, 5, (40, 110), (430, 179), sk(build=4, block=2),
      [R(0, 180, 208, 44, ROCK), R(256, 180, 224, 44, ROCK), R(208, 192, 48, 32, LAVA)]),
    L("THE WALL", 12, 70, 50, 5, (60, 130), (420, 199), sk(bash=3, climb=3),
      [R(0, 200, 480, 24, ROCK), R(228, 110, 24, 90, BRICKM), R(228, 100, 24, 10, STEEL)], 2),
    L("HIGH FURNACE", 10, 80, 50, 5, (60, 20), (400, 199), sk(float=10),
      [R(0, 80, 180, 16, STEEL), R(0, 200, 480, 24, ROCK), RAMP(150, 64, 30, 16, STEEL, 0)], 1),
    L("STEEL FLOOR", 12, 70, 50, 5, (60, 60), (60, 183), sk(mine=5),
      [R(0, 110, 160, 30, STEEL), R(160, 110, 320, 30, ROCK), R(0, 184, 480, 40, ROCK)]),
    L("HOLD THE LINE", 15, 50, 30, 6, (240, 90), (456, 159), sk(block=2, build=4),
      [R(112, 160, 256, 64, ROCK), R(0, 192, 112, 32, LAVA), R(368, 192, 64, 32, LAVA),
       R(432, 160, 48, 64, ROCK)], 2),
    L("BLAST FURNACE", 10, 80, 50, 5, (60, 130), (420, 199), sk(bomb=2, block=1),
      [R(0, 200, 480, 24, ROCK), R(240, 120, 8, 80, ROCK), R(200, 112, 88, 8, STEEL)]),
    L("CLIMB THE STACKS", 12, 70, 50, 6, (60, 130), (420, 199), sk(climb=12, float=12),
      [R(0, 200, 480, 24, ROCK), R(240, 40, 32, 160, STEEL)], 1),
    L("FOUNDRY FLOOR", 20, 60, 50, 8, (50, 40), (440, 169), sk(build=3, block=2, float=2, dig=2),
      [R(0, 90, 200, 20, ROCK), R(150, 150, 90, 10, ROCK), R(0, 200, 192, 24, STEEL),
       R(192, 208, 96, 16, LAVA), R(288, 170, 192, 54, ROCK), RAMP(278, 150, 50, 20, BRICKM, 1)], 2),
    # ---- 11-30
    L("NIGHT SHIFT", 12, 80, 50, 5, (60, 40), (600, 199), sk(dig=4),
      [R(0, 100, 640, 12, ROCK), R(0, 150, 640, 12, BRICKM), R(0, 200, 640, 24, ROCK)], 1, 640),
    L("BRIDGE WORKS", 15, 60, 50, 6, (40, 110), (440, 179), sk(build=4, block=1),
      [R(0, 180, 192, 44, ROCK), R(192, 192, 96, 32, LAVA), R(288, 180, 192, 44, ROCK)], 2),
    L("THREE STACKS", 12, 90, 50, 6, (60, 130), (680, 199), sk(climb=12),
      [R(0, 200, 720, 24, ROCK), R(160, 144, 24, 56, STEEL), R(330, 144, 24, 56, STEEL),
       R(500, 144, 24, 56, STEEL)], 0, 720),
    L("DEEP MINE", 12, 80, 50, 5, (60, 50), (420, 183), sk(mine=3),
      [R(0, 100, 480, 40, ROCK), R(0, 100, 160, 40, STEEL), R(0, 184, 480, 40, ROCK)], 1),
    L("THE GAUNTLET", 12, 90, 50, 6, (60, 130), (680, 199), sk(bash=4),
      [R(0, 200, 720, 24, ROCK), R(180, 100, 24, 100, BRICKM), R(360, 100, 24, 100, BRICKM),
       R(540, 100, 24, 100, BRICKM), R(180, 92, 24, 8, STEEL), R(360, 92, 24, 8, STEEL),
       R(540, 92, 24, 8, STEEL)], 2, 720),
    L("FLOAT DOWN", 10, 70, 50, 5, (40, 10), (430, 199), sk(float=10, build=2, block=1),
      [R(0, 60, 240, 12, STEEL), R(0, 200, 240, 24, ROCK), R(240, 208, 48, 16, LAVA),
       R(288, 200, 192, 24, ROCK)]),
    L("BOMB SQUAD", 10, 70, 50, 6, (60, 130), (450, 199), sk(bomb=3),
      [R(0, 200, 480, 24, ROCK), R(240, 120, 8, 80, BRICKM), R(400, 120, 8, 80, BRICKM),
       R(232, 112, 24, 8, STEEL), R(392, 112, 24, 8, STEEL)], 1),
    L("STAIRWAY", 12, 80, 50, 5, (60, 130), (440, 151), sk(build=3),
      [R(0, 200, 480, 24, ROCK), R(300, 152, 180, 48, BRICKM)], 2),
    L("LAVA LAKE", 15, 50, 40, 7, (40, 110), (440, 139), sk(build=5, block=1),
      [R(0, 180, 160, 44, ROCK), R(160, 192, 112, 32, LAVA), R(272, 140, 208, 84, ROCK)]),
    L("DIG AND BASH", 12, 75, 50, 6, (60, 60), (680, 169), sk(dig=2, bash=3),
      [R(0, 110, 720, 16, ROCK), R(0, 170, 720, 54, ROCK), R(300, 126, 20, 44, BRICKM),
       R(520, 126, 20, 44, BRICKM)], 1, 720),
    L("CHIMNEY", 10, 80, 50, 5, (60, 130), (420, 80), sk(climb=10),
      [R(0, 200, 480, 24, ROCK), R(360, 89, 120, 111, STEEL), R(360, 81, 120, 8, BRICKM)], 2),
    L("SLAG HEAP", 12, 50, 50, 5, (60, 130), (440, 199), sk(build=2, block=1),
      [R(0, 200, 336, 24, ROCK), RAMP(140, 120, 80, 80, ROCK, 0), RAMP(220, 120, 80, 80, ROCK, 1),
       R(336, 208, 48, 16, LAVA), R(384, 200, 96, 24, ROCK)]),
    L("MINER'S LUCK", 12, 80, 50, 5, (60, 50), (440, 191), sk(mine=2),
      [R(0, 100, 480, 48, ROCK), R(0, 192, 192, 32, LAVA), R(192, 192, 288, 32, ROCK)], 1),
    L("PRESSURE VALVE", 20, 90, 90, 6, (100, 130), (440, 199), sk(bomb=2, block=1),
      [R(48, 200, 432, 24, ROCK), R(0, 208, 48, 16, LAVA), R(300, 120, 10, 80, BRICKM),
       R(292, 112, 26, 8, STEEL)], 2),
    L("OVER THE TOP", 12, 75, 50, 5, (60, 130), (400, 199), sk(climb=12, dig=2),
      [R(0, 200, 480, 24, ROCK), R(240, 90, 16, 110, STEEL), R(256, 140, 224, 16, ROCK),
       R(464, 156, 16, 44, STEEL)]),
    L("RIVETS", 15, 85, 50, 5, (60, 140), (440, 199), sk(bash=3),
      [R(0, 200, 480, 24, STEEL), R(0, 130, 480, 10, STEEL), R(200, 140, 16, 60, BRICKM),
       R(330, 140, 16, 60, BRICKM)], 1),
    L("FIREWALK", 12, 60, 50, 7, (40, 110), (760, 179), sk(build=5, block=1),
      [R(0, 180, 192, 44, ROCK), R(192, 192, 32, 32, LAVA), R(224, 180, 64, 44, ROCK),
       R(288, 192, 32, 32, LAVA), R(320, 180, 160, 44, ROCK), R(480, 192, 32, 32, LAVA),
       R(512, 180, 288, 44, ROCK)], 2, 800),
    L("THE DROP", 15, 70, 50, 6, (240, 10), (440, 199), sk(float=15, block=1),
      [R(160, 40, 160, 12, ROCK), R(0, 200, 160, 24, ROCK), R(160, 208, 160, 16, LAVA),
       R(320, 200, 160, 24, ROCK)]),
    L("SMELTER", 15, 50, 40, 8, (60, 30), (440, 169), sk(float=15, build=4, block=1),
      [R(0, 90, 150, 14, ROCK), R(0, 200, 176, 24, ROCK), R(176, 208, 128, 16, LAVA),
       R(304, 170, 176, 54, ROCK)], 1),
    L("FINAL POUR", 20, 70, 50, 9, (60, 130), (920, 199), sk(bash=3, build=3, block=2, climb=20),
      [R(0, 200, 960, 24, ROCK), R(150, 100, 20, 100, BRICKM), R(288, 208, 48, 16, LAVA),
       R(400, 150, 16, 50, STEEL), R(700, 110, 20, 90, BRICKM), R(696, 102, 28, 8, STEEL)], 2, 960),
]

def layermap(lv, idx):
    # the plant behind: a pattern of panels, girders and pipes, and the lava where it is
    W, H = lv['width'] // 16, 14
    rnd = random.Random(500 + idx)
    m = [[T_WALL] * W for _ in range(H)]
    girders = [3, 9] if lv['style'] == 0 else ([2, 7, 11] if lv['style'] == 1 else [5])
    pipes = sorted(rnd.sample(range(1, W - 1), 3))
    for r in range(H):
        for c in range(W):
            t = T_WALL
            if (c + r * 2) % 7 == 0 and rnd.random() < 0.6:
                t = T_PANEL
            if rnd.random() < 0.05:
                t = T_VENT
            elif rnd.random() < 0.03:
                t = T_FAN + rnd.randint(0, 3)
            if r in girders:
                t = T_BRACE if c % 6 == 0 else T_GIRDER
            if c in pipes:
                t = T_JOINT if r in girders else T_PIPEV
            m[r][c] = t
    for pc in lv['pieces']:
        if pc[0] == 'R' and pc[5] == LAVA:
            _, x, y, w, h, _m = pc
            assert x % 16 == 0 and y % 16 == 0 and w % 16 == 0 and h % 16 == 0, lv['name']
            for r in range(y // 16, (y + h) // 16):
                for c in range(x // 16, (x + w) // 16):
                    if r < H:
                        m[r][c] = T_LAVATOP if r == y // 16 else T_LAVA
    return [t for row in m for t in row]

def leveldata():
    out = []
    for i, lv in enumerate(LEVELS):
        b = []
        name = lv['name'].encode()
        assert len(name) <= 23
        b += list(name) + [0] * (24 - len(name))                 # +0 the name
        hx, hy = lv['hatch']; ex, ey = lv['exit']
        def w(v): return [v & 0xff, (v >> 8) & 0xff]
        b += w(lv['total']) + w(lv['need']) + w(lv['rate']) + w(lv['minutes'])   # +24
        b += w(hx) + w(hy) + w(ex) + w(ey)                       # +32
        b += [s for s in lv['skills']]                           # +40: 8 skill counts
        m = layermap(lv, i)
        b += w(lv['width']) + w(52 + len(m))                     # +48 width, +50 pieces at
        b += m                                                   # +52: the layer's map
        for pc in lv['pieces']:                                  # the pieces
            if pc[0] == 'R':
                _, x, y, ww, h, m = pc
                b += [1, m] + w(x) + w(y) + w(ww) + w(h)
            else:
                _, x, y, ww, h, m, d = pc
                b += [2 + d, m] + w(x) + w(y) + w(ww) + w(h)
        b += [0, 0]
        while len(b) % 2:
            b.append(0)
        out.append(b)
    return out

# ---- writing it out -----------------------------------------------------------------------

def sprtable(pics, key):
    # a sprite table file for the sprite editor's LOAD TBL (docs/sprite-editor.md): a count,
    # a pad byte, then each sprite (size, shown, copy, 0, x, y, the next one's offset from
    # the start (0 for the last), the see-through color, the pixels), little endian.
    # pics: (size, pixel bytes) pairs, at most 64
    assert len(pics) <= 64
    out = [len(pics), 0]
    for i, (size, data) in enumerate(pics):
        assert len(data) == size * size * 2
        start = len(out)
        nxt = 0 if i == len(pics) - 1 else start + 14 + len(data)
        out += [size, 0x80, 1, 0, 0, 0, 0, 0]
        out += [nxt & 0xff, (nxt >> 8) & 0xff, (nxt >> 16) & 0xff, 0]
        out += [key & 0xff, key >> 8] + list(data)
    return bytes(out)


def main():
    outdir = sys.argv[1] if len(sys.argv) > 1 else '.'
    sprs, names, ndir = sprites()
    blocks = []         # (label, bytes)
    blocks.append(('gfx_spr', sum((p.words() for p in sprs), [])))
    blocks.append(('gfx_digits', sum((p.words() for p in digits()), [])))
    blocks.append(('gfx_torch', sum((p.words() for p in torches()), [])))
    blocks.append(('gfx_icons', sum((p.words() for p in icons(sprs, names)), [])))
    blocks.append(('gfx_chute', chute(0).words() + chute(1).words()))
    blocks.append(('gfx_door', sum((door(f).words() for f in range(4)), [])))
    blocks.append(('gfx_tex', texture('rock').words() + texture('steel').words() + texture('brick').words()))
    blocks.append(('gfx_tiles', sum((p.words() for p in tiles()), [])))
    blocks.append(('cur_select', selcursor()))
    blocks.append(('gfx_arrows', sum((p.words() for p in arrows()), [])))
    # the sprites as a sprite table file, to look at in the sprite editor (LOAD TBL). The
    # editor takes 64, so the left-facing frames (mirror images) are left out: the right-facing
    # ones, the ones that face neither way, the countdown digits, the torches and the arrows
    pics = [(16, p.words()) for p in sprs[:ndir]] + [(16, p.words()) for p in sprs[2 * ndir:]]
    pics += [(8, p.words()) for p in digits()] + [(16, p.words()) for p in torches()]
    pics += [(16, p.words()) for p in arrows()]
    with open(os.path.join(outdir, 'foundry.spr'), 'wb') as f:
        f.write(sprtable(pics, KEY))
    lvls = leveldata()
    for i, b in enumerate(lvls):
        blocks.append(('level%d' % i, b))
    equ = [('NLEVELS', len(LEVELS)), ('NDIRFRAMES', ndir)]
    for k, v in names.items():
        equ.append(('F_' + k.upper(), v))
    equ += [('T_LAVATOP', T_LAVATOP), ('T_LAVA', T_LAVA), ('T_FAN', T_FAN)]
    # the binary: every block, each at an even offset; it's loaded at $30000
    blob, offs = [], {}
    for lab, b in blocks:
        offs[lab] = len(blob)
        blob += b
        if len(blob) % 2:
            blob.append(0)
    with open(os.path.join(outdir, 'foundrygfx.bin'), 'wb') as f:
        f.write(bytes(blob))
    head = '; generated by foundrygen.py: where Foundry Fall\'s graphics and levels are in\n' \
           '; foundrygfx.bin (loaded at $30000). Don\'t edit.\n'
    with open(os.path.join(outdir, 'foundrygfx.i'), 'w') as f:
        f.write(head)
        for k, v in equ:
            f.write('%s\tequ\t%d\n' % (k, v))
        for lab, _ in blocks:
            f.write('%s\tequ\t$%06x\n' % (lab, 0x30000 + offs[lab]))
        f.write('levels:\n')
        for i in range(len(lvls)):
            f.write('\tdc.l\tlevel%d\n' % i)
    with open(os.path.join(outdir, 'foundrygfx.a'), 'w') as f:
        f.write(head + '; (labels are offsets from $20000, as the program\'s are)\n')
        for k, v in equ:
            f.write('%s = %d\n' % (k, v))
        for lab, _ in blocks:
            f.write('%s = $%05x\n' % (lab, 0x10000 + offs[lab]))
        f.write('levels\n')
        for i in range(len(lvls)):
            f.write('\t!32 FBASE + level%d\n' % i)

if __name__ == '__main__':
    main()
