#!/usr/bin/env python3
# abyssalgen.py - Abyssal Salvage's graphics and waves (docs/abyssal.md): one file,
# abyssalgfx.bin, loaded at $30000, and where everything is in it for both versions of
# the game: abyssalgfx.i (vasm) and abyssalgfx.a (acme). Also abyssal.spr: the sprites as
# a table file for the sprite editor.
#
# Everything is drawn here, by program: the sub (32 headings, by geometry), the pearls,
# darts, pickups, the explosion, the reticle (a mouse cursor record), and the 32 x 32
# tiles, a set for each of the five parts of the deep (the water darker as it goes
# down), each solid tile shaped by the sides it shows to the water.
#
# usage: python3 abyssalgen.py [outdir]

import math, os, random, re, struct, sys

BASE = 0x30000
KEY = 0x0f0f			# the see-through color (sprites, and the video memory over the layer)
rnd = random.Random(11)


def rgb(r, g, b):
    # 0-15 each -> $0RGB
    c = lambda v: max(0, min(15, int(round(v))))
    return (c(r) << 8) | (c(g) << 4) | c(b)


def split(c):
    return (c >> 8) & 15, (c >> 4) & 15, c & 15


def mixc(a, b, t):
    ar, ag, ab = split(a)
    br, bg, bb = split(b)
    return rgb(ar + (br - ar) * t, ag + (bg - ag) * t, ab + (bb - ab) * t)


def shade(c, f):
    r, g, b = split(c)
    return rgb(r * f, g * f, b * f)


def words(pix):
    return b''.join(struct.pack('<H', p) for p in pix)


# ---------------------------------------------------------------- sprites

def sub(angle):
    # the salvage sub, 16 x 16, facing ANGLE (radians, 0 = right, y down), filling its
    # frame: a yellow hull, a conning tower, a porthole, a propeller behind. Each pixel is
    # the majority of 4 samples, so the edges stay clean at every angle
    n = 16
    pix = [KEY] * (n * n)
    ca, sa = math.cos(angle), math.sin(angle)

    flip = -1 if ca < -1e-6 else 1	# (facing left: mirrored, so the tower stays on top)

    def at(px, py):
        u = px * ca + py * sa		# along the hull
        v = (-px * sa + py * ca) * flip	# across it
        c = None
        e = (u / 6.4) ** 2 + (v / 3.7) ** 2
        if e <= 1.0:
            c = 0xfc2 if e < 0.62 else 0xa71	# the hull, its edge darker
            if v < -1.3 and e < 0.55:
                c = 0xfe6			# the light on top
            if (u - 2.4) ** 2 + (v + 0.1) ** 2 < 1.5:
                c = 0x49f			# the porthole
        if -2.0 < u < 1.2 and -5.6 < v < -2.9:
            c = 0xdb2 if v > -4.8 else 0x861	# the tower
        if -7.9 < u < -6.0 and abs(v) < 2.8 and c is None:
            c = 0x999 if abs(v) > 1.2 else 0xccc	# the propeller
        return c

    for y in range(n):
        for x in range(n):
            votes = {}
            for oy in (-0.25, 0.25):
                for ox in (-0.25, 0.25):
                    c = at(x - 7.5 + ox, y - 7.5 + oy)
                    votes[c] = votes.get(c, 0) + 1
            c = max(votes, key=lambda k: (votes[k], k is not None))
            if votes.get(None, 0) <= 2 and c is None:
                c = max((k for k in votes if k is not None), key=lambda k: votes[k])
            if c is not None:
                pix[y * n + x] = c
    return pix


def ball(n, r, core, edge, hi):
    pix = [KEY] * (n * n)
    c = (n - 1) / 2.0
    for y in range(n):
        for x in range(n):
            d = math.hypot(x - c, y - c)
            if d <= r:
                t = d / r
                col = mixc(core, edge, t * t)
                if math.hypot(x - c + r * 0.35, y - c + r * 0.35) < r * 0.35:
                    col = hi
                pix[y * n + x] = col
    return pix


def pearl(f):
    # a pearl, 8 x 8, its sparkle going round (4 frames)
    pix = ball(8, 3.4, 0xfef, 0xb9c, 0xfff)
    sx, sy = [(2, 2), (5, 2), (5, 5), (2, 5)][f]
    pix[sy * 8 + sx] = 0xfff
    return pix


def blackpearl(f):
    pix = ball(8, 3.4, 0x535, 0x212, 0xa8c)
    sx, sy = [(2, 2), (5, 2), (5, 5), (2, 5)][f]
    pix[sy * 8 + sx] = 0xdcf
    return pix


def dart():
    return ball(8, 2.2, 0xfff, 0x4ef, 0xfff)


def canister():
    # oxygen: a green-white cylinder with an O
    pix = [KEY] * 256
    for y in range(2, 14):
        for x in range(4, 12):
            pix[y * 16 + x] = 0x4c6 if x in (4, 11) or y in (2, 13) else 0x9f9
    for y in range(5, 11):
        for x in range(6, 10):
            if (x in (6, 9) or y in (5, 10)) and not (x in (6, 9) and y in (5, 10)):
                pix[y * 16 + x] = 0x262
    for x in range(6, 10):
        pix[1 * 16 + x] = 0xccc
    return pix


def sonar():
    # a sonar charge: an orange disk with rings
    pix = [KEY] * 256
    for y in range(16):
        for x in range(16):
            d = math.hypot(x - 7.5, y - 7.5)
            if d < 7:
                pix[y * 16 + x] = 0xf82 if int(d) % 3 else 0xfd8
    return pix


def chest(open_):
    pix = [KEY] * 256
    for y in range(4, 15):
        for x in range(1, 15):
            c = 0x842
            if y in (4, 14) or x in (1, 14):
                c = 0x521
            if y == 8:
                c = 0xdb3
            if 7 <= x <= 8 and 7 <= y <= 10:
                c = 0xfe6
            pix[y * 16 + x] = c
    if open_:
        for y in range(4, 8):
            for x in range(2, 14):
                pix[y * 16 + x] = 0x110 if y > 4 else 0xfe6
        for y in range(1, 4):
            for x in range(1, 15):
                pix[y * 16 + x] = 0x632
    return pix


def boom(f):
    # an explosion of bubbles and light: 6 frames
    pix = [KEY] * 256
    r = 2 + f * 1.3
    rr = random.Random(f * 7 + 3)
    for y in range(16):
        for x in range(16):
            d = math.hypot(x - 7.5, y - 7.5)
            if d < r:
                t = d / r
                if f < 3:
                    pix[y * 16 + x] = mixc(0xfff, 0xf82, t)
                elif rr.random() < 0.55 - f * 0.07:
                    pix[y * 16 + x] = mixc(0xadf, 0x47a, t)
    return pix


def jelly(f):
    # a moon jelly, 16 x 16: a pale bell with four rings and trailing tentacles; frame 1:
    # the bell squeezed (its pulse)
    pix = [KEY] * 256
    w = 6.8 if f == 0 else 5.6
    h = 5.0 if f == 0 else 6.0
    for y in range(16):
        for x in range(16):
            dx, dy = x - 7.5, y - 6.0
            if dy <= 0.5 and (dx / w) ** 2 + (dy / h) ** 2 <= 1.0:
                e = (dx / w) ** 2 + (dy / h) ** 2
                c = mixc(0xdcf, 0x97c, e)
                for gx in (-2.2, 2.2):
                    for gy in (-2.0,):
                        if (dx - gx) ** 2 + (dy - gy) ** 2 < 1.6:
                            c = 0xf9c	# the rings
                pix[y * 16 + x] = c
            elif dy > 0.5 and y < 16:
                for k, tx in enumerate((-4.5, -1.5, 1.5, 4.5)):
                    sway = math.sin(y * 0.9 + k + f * 1.5) * 0.9
                    if abs(dx - tx - sway) < 0.5 and y < 13 + (k % 2) * 2:
                        pix[y * 16 + x] = 0xb9d
    return pix


def fish(angle):
    # a lanternfish, 8 x 8, facing ANGLE: a dark body, a glowing spot
    pix = [KEY] * 64
    ca, sa = math.cos(angle), math.sin(angle)
    flip = -1 if ca < -1e-6 else 1
    for y in range(8):
        for x in range(8):
            px, py = x - 3.5, y - 3.5
            u = px * ca + py * sa
            v = (-px * sa + py * ca) * flip
            c = None
            if (u / 3.2) ** 2 + (v / 1.7) ** 2 <= 1.0:
                c = 0x456 if v < 0 else 0x678
                if (u - 1.3) ** 2 + (v - 0.4) ** 2 < 0.5:
                    c = 0x9ff		# its light
            elif -4.2 < u < -2.4 and abs(v) < (-u - 2.0) * 0.9:
                c = 0x345			# its tail
            if c is not None:
                pix[y * 8 + x] = c
    return pix


def shrimp(angle, f):
    # a mantis shrimp, 16 x 16, facing ANGLE: a banded green-orange body, eyes on
    # stalks, its striking claws folded (frame 1: out)
    pix = [KEY] * 256
    ca, sa = math.cos(angle), math.sin(angle)
    flip = -1 if ca < -1e-6 else 1
    for y in range(16):
        for x in range(16):
            px, py = x - 7.5, y - 7.5
            u = px * ca + py * sa
            v = (-px * sa + py * ca) * flip
            c = None
            if (u / 6.6) ** 2 + (v / 2.6) ** 2 <= 1.0:
                c = 0x2a6 if int(u + 8) % 3 else 0xf72		# bands
                if v < -1.2:
                    c = shade(c, 1.25)
            if 4.5 < u < 7.5 and -3.6 < v < -2.2:
                c = 0xf2a if u > 6.6 else 0x2a6			# an eye on its stalk
            claw = 8.2 if f else 6.0
            if 3.0 < u < claw and 1.5 < v < 3.2:
                c = 0xfd4
            if -7.6 < u < -5.4 and abs(v) < 3.0 and c is None:
                c = 0x1a5 if abs(v) > 1.0 else 0xf72		# the tail fan
            if c is not None:
                pix[y * 16 + x] = c
    return pix


def blob(n, f):
    # a sampler: a picture of N x N from F(x, y) (-1..1 across it, y down) -> a color or
    # None; 4 samples a pixel, the majority wins
    pix = [KEY] * (n * n)
    for y in range(n):
        for x in range(n):
            votes = {}
            for oy in (-0.25, 0.25):
                for ox in (-0.25, 0.25):
                    c = f((x + 0.5 + ox) / n * 2 - 1, (y + 0.5 + oy) / n * 2 - 1)
                    votes[c] = votes.get(c, 0) + 1
            best = max(votes, key=lambda k: (votes[k], k is not None))
            if best is not None:
                pix[y * n + x] = best
    return pix


def octopus(f):
    # an octopus, 32 x 32: a red-brown mantle with eyes, eight arms curling below
    def at(x, y):
        if (x / 0.55) ** 2 + ((y + 0.35) / 0.48) ** 2 <= 1:
            c = 0xb43 if y < -0.3 else 0x932
            if (x * 7.0 + y * 3.0) % 1.0 < 0.12:
                c = 0xd65		# speckles
            for ex in (-0.22, 0.22):
                if (x - ex) ** 2 + (y + 0.05) ** 2 < 0.012:
                    return 0x000
                if (x - ex) ** 2 + (y + 0.05) ** 2 < 0.03:
                    return 0xfe8
            return c
        if y > -0.05:
            for k in range(8):
                base = -0.5 + k / 7.0
                curl = math.sin(y * 5 + k * 0.9 + f * 1.4) * 0.12 * (y + 0.1)
                if abs(x - base * (1 + y * 0.5) - curl) < 0.075 * (1 - y * 0.6) and y < 0.95:
                    return 0xa43 if k % 2 else 0x932
        return None
    return blob(32, at)


def mine(f):
    # an old sea mine, 16 x 16: a dark iron ball with horns, a light that blinks
    def at(x, y):
        d = math.hypot(x, y + 0.05)
        if d < 0.62:
            c = mixc(0x666, 0x222, d / 0.62)
            if f and abs(x) < 0.12 and abs(y + 0.05) < 0.12:
                c = 0xf33
            return c
        for a in range(6):
            ang = a * math.pi / 3
            hx, hy = math.cos(ang) * 0.8, math.sin(ang) * 0.8 - 0.05
            if (x - hx) ** 2 + (y - hy) ** 2 < 0.02:
                return 0x999
        return None
    return blob(16, at)


def puffer(big):
    # a pufferfish: 16 x 16 swimming, 32 x 32 blown up with its spines out
    n = 32 if big else 16
    r = 0.82 if big else 0.6

    def at(x, y):
        d = math.hypot(x, y)
        if d < r:
            c = 0xec6 if y > -0.1 else 0xb94
            if big and ((x * 9) % 1.0 < 0.15 and (y * 9) % 1.0 < 0.15):
                c = 0x652
            if (x - r * 0.45) ** 2 + (y + r * 0.25) ** 2 < 0.012:
                return 0x000
            return c
        if big and d < 0.98:
            a = math.atan2(y, x)
            if abs((a * 16 / (2 * math.pi)) % 1.0 - 0.5) < 0.1:
                return 0xdc9		# spines
        if not big and -1.0 < x < -0.55 and abs(y) < (-x - 0.45) * 0.8:
            return 0xb94		# its tail
        return None
    return blob(n, at)


def angler(f):
    # an anglerfish, 32 x 32, facing right: a dark, toothy shape (hard to see down there),
    # its lure's stalk; frame 1: its jaws open
    def at(x, y):
        if (x / 0.75) ** 2 + ((y - 0.15) / 0.55) ** 2 <= 1:
            c = 0x223 if y < 0.2 else 0x112
            if (x - 0.35) ** 2 + (y + 0.1) ** 2 < 0.01:
                return 0xcfc		# an eye
            jaw = 0.25 if f else 0.08
            if x > 0.35 and abs(y - 0.3) < jaw:
                if int((x * 20)) % 2 == 0 and abs(abs(y - 0.3) - jaw) < 0.05:
                    return 0xeee	# teeth
                return 0x000
            return c
        if -1.0 < x < -0.7 and abs(y - 0.15) < (-x - 0.6) * 0.9:
            return 0x223		# its tail
        t = (x - 0.2) / 0.7		# the stalk: up and forward to the lure
        if 0 <= t <= 1 and abs(y - (-0.35 - 0.5 * math.sin(t * math.pi * 0.8))) < 0.035:
            return 0x334
        return None
    return blob(32, at)


def ink(f):
    # an ink cloud, 32 x 32: dark and ragged (frame 1: thinning, every other pixel)
    def at(x, y):
        a = math.atan2(y, x)
        r = 0.78 + 0.18 * math.sin(a * 5 + 1.3) * math.cos(a * 3)
        d = math.hypot(x, y)
        if d < r:
            return 0x101 if d < r * 0.7 else 0x212
        return None
    pix = blob(32, at)
    if f:
        pix = [p if (i // 32 + i % 32) % 2 else KEY for i, p in enumerate(pix)]
    return pix


def lure():
    # the anglerfish's lure: like a pearl, but faintly green (a careful look tells)
    return ball(8, 3.4, 0xefe, 0xaca, 0xfff)


def headpic(angle, kind):
    # a moray's head (kind 0: mottled green, gaping) or an electric eel's (kind 1: dark
    # blue, a crackle), 16 x 16, facing ANGLE
    ca, sa = math.cos(angle), math.sin(angle)
    flip = -1 if ca < -1e-6 else 1

    def at(x, y):
        u = x * ca + y * sa
        v = (-x * sa + y * ca) * flip
        if -1.0 < u < 0.85 and abs(v) < 0.42 * (1 - max(0, u - 0.3) * 0.6):
            if kind == 0:
                c = 0x5a3 if (int((u + 1) * 6) + int((v + 1) * 6)) % 3 else 0x372
                if u > 0.45 and abs(v) < 0.08:
                    return 0x400		# its mouth
            else:
                c = 0x237 if v < 0 else 0x126
                if abs(v) < 0.06:
                    return 0x8ef		# the crackle along it
            if (u - 0.45) ** 2 + (v + 0.2) ** 2 < 0.01:
                return 0xff8
            return c
        return None
    return blob(16, at)


def segpic(kind):
    # a body segment, 8 x 8: a moray's (green) or an eel's (blue, a spark)
    def at(x, y):
        d = math.hypot(x, y)
        if d < 0.85:
            if kind == 0:
                return 0x4a3 if (x + y) % 0.6 < 0.3 else 0x372
            return 0x8ef if d < 0.25 else (0x237 if y < 0 else 0x126)
        return None
    return blob(8, at)


def crab(f):
    # a hermit crab in its shell, 16 x 16: a spiral shell, legs (two frames)
    def at(x, y):
        d = math.hypot(x + 0.1, y + 0.15)
        if d < 0.65 and y < 0.4:
            a = math.atan2(y + 0.15, x + 0.1)
            return 0xdb8 if int((d * 6 + a / math.pi) * 2) % 2 else 0x965
        for k in range(3):
            lx = -0.5 + k * 0.45 + (0.08 if (k + f) % 2 else -0.08)
            if abs(x - lx) < 0.08 and 0.35 < y < 0.9:
                return 0xd43
        if 0.4 < x < 0.85 and 0.05 < y < 0.4:
            return 0xe54		# a claw
        if (x - 0.6) ** 2 + (y + 0.15) ** 2 < 0.015:
            return 0x000
        return None
    return blob(16, at)


def shot(kind):
    # 8 x 8: a spine (0) or a thrown shell (1)
    def at(x, y):
        if kind == 0:
            return 0xfe9 if abs(x - y) < 0.3 and abs(x) < 0.85 else None
        d = math.hypot(x, y)
        return (0xdb8 if int(d * 4) % 2 else 0x965) if d < 0.8 else None
    return blob(8, at)


def reticle():
    # the mouse cursor: a crosshair with a gap; hot spot 7, 7
    pix = [KEY] * 256
    for i in range(16):
        for d in (0, 1, 2, 3, 11, 12, 13, 14):
            if i == 7:
                pix[7 * 16 + d] = 0x8ff
                pix[d * 16 + 7] = 0x8ff
    for (x, y) in ((6, 7), (8, 7), (7, 6), (7, 8)):
        pass
    pix[7 * 16 + 7] = 0xfff
    for t in range(16):
        a = t * math.pi / 8
        x, y = int(round(7 + 5 * math.cos(a))), int(round(7 + 5 * math.sin(a)))
        pix[y * 16 + x] = 0x4cc
    return pix


def sprites():
    # every sprite picture, in order: name -> (size, pixels)
    s = []
    for i in range(NHEAD):
        s.append(('sub%d' % i, 16, sub(i * 2 * math.pi / NHEAD)))
    for f in range(4):
        s.append(('pearl%d' % f, 8, pearl(f)))
    for f in range(4):
        s.append(('bpearl%d' % f, 8, blackpearl(f)))
    s.append(('dart', 8, dart()))
    s.append(('oxygen', 16, canister()))
    s.append(('sonar', 16, sonar()))
    s.append(('chest', 16, chest(False)))
    s.append(('chestopen', 16, chest(True)))
    for f in range(6):
        s.append(('boom%d' % f, 16, boom(f)))
    for f in range(2):
        s.append(('jelly%d' % f, 16, jelly(f)))
    for i in range(8):
        s.append(('fish%d' % i, 8, fish(i * math.pi / 4)))
    for f in range(2):
        for i in range(8):
            s.append(('shrimp%d_%d' % (f, i), 16, shrimp(i * math.pi / 4, f)))
    for f in range(2):
        s.append(('octo%d' % f, 32, octopus(f)))
    for f in range(2):
        s.append(('mine%d' % f, 16, mine(f)))
    s.append(('puffer', 16, puffer(False)))
    s.append(('pufferbig', 32, puffer(True)))
    for f in range(2):
        s.append(('angler%d' % f, 32, angler(f)))
    for f in range(2):				# (facing left: mirrored)
        p = angler(f)
        s.append(('anglerl%d' % f, 32, [p[(i // 32) * 32 + 31 - i % 32] for i in range(1024)]))
    for f in range(2):
        s.append(('ink%d' % f, 32, ink(f)))
    s.append(('lure', 8, lure()))
    for k in range(2):
        for i in range(8):
            s.append(('head%d_%d' % (k, i), 16, headpic(i * math.pi / 4, k)))
    for k in range(2):
        s.append(('seg%d' % k, 8, segpic(k)))
    for f in range(2):
        s.append(('crab%d' % f, 16, crab(f)))
    for k in range(2):
        s.append(('shot%d' % k, 8, shot(k)))
    return s


# ---------------------------------------------------------------- tiles

# Tiles are 32 x 32. The tiles of a part are made for what its waves use: each solid
# tile is drawn for the sides it shows (open water to the north, east, south, west), and
# everything is drawn for its row, so the water's gradient runs smoothly down the screen.

TS = 32				# the tile size
SUBW, SUBH = 14, 10		# the sub's body, for the walls (the game: subhits)
NHEAD = 32			# the sub's headings (pictures)
PICKUP = 20			# how near the sub's middle takes a thing (the game: things)
MW, MH = 15, 8			# the map: 15 x 8 tiles (480 x 256)

# the five parts of the deep: the water at the top and the bottom of the screen; the
# rock, the sand, the wreck's plating, the weed
PARTS = [
    dict(water=(0x07a, 0x036), rock=0x876, sand=0xdb8, plate=0x965, weed=0x3b5, light=True),	# the reef
    dict(water=(0x047, 0x024), rock=0x665, sand=0xa97, plate=0x854, weed=0x2a4, light=True),	# the hull
    dict(water=(0x035, 0x013), rock=0x554, sand=0x876, plate=0x743, weed=0x283, light=False),	# the holds
    dict(water=(0x024, 0x012), rock=0x444, sand=0x654, plate=0x633, weed=0x262, light=False),	# the trench
    dict(water=(0x013, 0x001), rock=0x433, sand=0x543, plate=0x522, weed=0x252, light=False),	# the strongroom
]

TKIND = {'.': 'water', '#': 'rock', '_': 'sand', '=': 'plate', 'O': 'porthole', 'w': 'weed',
         '~': 'light', 'H': 'hatch', '(': 'hole', '>': 'curr0', '<': 'curl0', '^': 'vent0'}
FLOWS = {'curr': 1, 'curl': 2, 'vent': 3}	# the push of a current or vent (the game's)
SOLIDKINDS = {'rock', 'sand', 'plate', 'porthole', 'hatch'}


def noise2(x, y, seed, px=0, py=0):
    # a smooth-ish value noise, 0..1; repeating every PX lattice cells across and PY down
    # (0: not repeating)
    def h(i, j):
        if px:
            i %= px
        if py:
            j %= py
        n = (i * 374761393 + j * 668265263 + seed * 982451653) & 0xffffffff
        n = (n ^ (n >> 13)) * 1274126177 & 0xffffffff
        return ((n ^ (n >> 16)) & 0xffff) / 65535.0
    xi, yi = int(math.floor(x)), int(math.floor(y))
    fx, fy = x - xi, y - yi
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b, c, d = h(xi, yi), h(xi + 1, yi), h(xi, yi + 1), h(xi + 1, yi + 1)
    return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy


BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


def waterc(p, sy, sx=0, seed=1):
    # the water at screen row SY (0-255): the gradient (dithered, so its 16 levels a
    # channel don't show as bands), a little ripple, marine snow
    t = sy / 255.0
    n = noise2((sx % 32) / 8.0, (sy % 32) / 8.0, seed, 4, 4)
    f = 0.93 + 0.12 * n
    d = (BAYER[(sy % 4) * 4 + (sx % 4)] + 0.5) / 16.0 - 0.5
    a, b = split(p['water'][0]), split(p['water'][1])
    ch = [max(0, min(15, int(math.floor((a[k] + (b[k] - a[k]) * t) * f + d + 0.5)))) for k in range(3)]
    c = (ch[0] << 8) | (ch[1] << 4) | ch[2]
    h = (((sx % 32) * 7919 + (sy % 32) * 104729 + seed) % 997)
    if h < 3:
        c = mixc(c, 0xcef, 0.55)		# a speck of marine snow
    return c


def tilepix(kind, part, row, col, mask, seed):
    # a tile of KIND for PART at map row ROW, column COL; MASK: the sides open to water
    # (1 north, 2 east, 4 south, 8 west)
    p = PARTS[part]
    pix = []
    for y in range(TS):
        for x in range(TS):
            sx, sy = col * TS + x, row * TS + y
            w = waterc(p, sy, sx, seed)
            c = w
            if kind[:4] in FLOWS:
                f = int(kind[4])		# streaks moving (a current) or bubbles rising (a vent)
                if kind[:4] == 'vent':
                    for k in range(5):
                        bx = 6 + k * 5 + math.sin(k * 2.1) * 2
                        by = (k * 13 - f * 8) % 32
                        if (x - bx) ** 2 + (y - by) ** 2 < 2.2 + (k % 2):
                            c = mixc(w, 0xdff, 0.6)
                else:
                    sgn = 1 if kind[:4] == 'curr' else -1
                    for k in range(4):
                        sy0 = 4 + k * 8
                        sx0 = (k * 11 + sgn * f * 8) % 32
                        if y == sy0 and 0 <= (x - sx0) % 32 < 6:
                            c = mixc(w, 0xbef, 0.35)
            elif kind in ('water', 'light', 'weed', 'hole'):
                if kind == 'light' and p['light']:
                    band = ((x - y * 0.5) % 32)
                    if band < 10:
                        c = mixc(w, 0xbef, 0.22 * (1 - abs(band - 5) / 5.0) * (1 - y / 40.0))
                if kind == 'weed':
                    for k, cx in enumerate((7, 18, 26)):
                        sway = math.sin(y / 7.0 + k * 1.9) * 2.6 * (1 - y / 32.0)
                        if abs(x - (cx + sway)) < 1.4 - y / 60.0 and y > 4 + k * 3:
                            c = shade(p['weed'], 0.7 + 0.5 * (y / 32.0))
                            if abs(x - (cx + sway)) < 0.5:
                                c = shade(p['weed'], 1.2)
                if kind == 'hole':
                    d = math.hypot(x - 15.5, y - 18)
                    r = 11 + 2 * noise2(x / 3.0, y / 3.0, seed + 5)
                    if d > r:
                        c = rockc(p, sx, sy, seed)
                    elif d > r - 2:
                        c = shade(p['rock'], 0.45)
                    else:
                        c = 0x000
            elif kind == 'rock':
                c = rockc(p, sx, sy, seed)
                c = edges(c, w, x, y, mask, 14 if mask == 15 else 7, 1.35, 0.6)	# (alone: a boulder)
            elif kind == 'sand':
                n = noise2((sx % 32) / 4.0, (sy % 32) / 4.0, seed + 2, 8, 8)
                c = shade(p['sand'], 0.82 + 0.3 * n)
                if (math.sin(x * math.pi / 4.0) > 0.85) and y % 6 < 2:
                    c = shade(p['sand'], 1.15)	# ripples
                if ((x * 31 + y * 17) % 211) == 0:
                    c = shade(p['rock'], 0.8)	# a pebble
                c = edges(c, w, x, y, mask, 4, 1.25, 0.8)
            elif kind in ('plate', 'porthole'):
                c = shade(p['plate'], 0.9 + 0.15 * noise2(x / 8.0, y / 8.0, seed + 3, 4, 4))
                if noise2(x / 4.0, y / 4.0, seed + 9, 8, 8) > 0.82:
                    c = mixc(c, 0xa52, 0.4)	# rust
                if x % 16 in (0,) or y % 16 in (0,):
                    c = shade(p['plate'], 0.62)	# the seams
                if (x % 16, y % 16) in ((3, 3), (12, 3), (3, 12), (12, 12)):
                    c = shade(p['plate'], 1.45)	# rivets
                if kind == 'porthole':
                    d = math.hypot(x - 15.5, y - 15.5)
                    if d < 10:
                        c = 0xbca if d > 8 else (mixc(0x123, 0x68a, max(0, (6 - math.hypot(x - 12, y - 12)) / 6)))
                c = edges(c, w, x, y, mask, 2, 1.3, 0.55)
            elif kind in ('hatch', 'hatchopen'):
                frame = x < 3 or x > 28 or y < 3 or y > 28
                if frame:
                    c = 0x844 if kind == 'hatch' else 0x4a6
                    if x in (1, 30) or y in (1, 30):
                        c = 0xb66 if kind == 'hatch' else 0x8f9
                elif kind == 'hatch':
                    c = 0x555 if (x // 4 + y // 4) % 2 else 0x333	# a grate
                else:
                    d = math.hypot(x - 15.5, y - 15.5)
                    c = mixc(0x9fb, 0x021, min(1.0, d / 14.0))	# light from below
            pix.append(c)
    return pix


def rockc(p, sx, sy, seed):
    x, y = sx % 32, sy % 32
    n = noise2(x / 8.0, y / 8.0, seed + 1, 4, 4) * 0.6 + noise2(x / 4.0, y / 4.0, seed + 4, 8, 8) * 0.4
    c = shade(p['rock'], 0.68 + 0.5 * n)
    if abs(noise2(x / 16.0, y / 16.0, seed + 7, 2, 2) - 0.5) < 0.03:
        c = shade(p['rock'], 0.45)	# a crack
    return c


def edges(c, water, x, y, mask, r, lit, dark):
    # the tile's sides that face water: rounded corners (radius R) show the water, the
    # top edge is lit, the bottom one dark
    n, e, s, w = mask & 1, mask & 2, mask & 4, mask & 8
    cx = None
    if n and w and x < r and y < r:
        cx, cy = r, r
    elif n and e and x > 31 - r and y < r:
        cx, cy = 31 - r, r
    elif s and w and x < r and y > 31 - r:
        cx, cy = r, 31 - r
    elif s and e and x > 31 - r and y > 31 - r:
        cx, cy = 31 - r, 31 - r
    if cx is not None and math.hypot(x - cx, y - cy) > r:
        return water
    if n and y < 3:
        return shade(c, lit)
    if s and y > 29:
        return shade(c, dark)
    if (w and x < 2) or (e and x > 29):
        return shade(c, 0.8)
    return c


# ---------------------------------------------------------------- waves

# A wave is its tiles, 15 x 8 (one character a 32 x 32 tile):
#   .  water   ~  water with light shafts   w  weed   (  a cave (a creature's hole)
#   #  rock    _  sand   =  wreck plating   O  a porthole   H  the hatch
# and its things, 30 x 16 (one character a 16 x 16 square; anything else is nothing):
#   S  the start (the middle of its tile)   p  a pearl   K  the black pearl   A  oxygen   N  sonar   C  a chest
#   M  a sea mine   Q  an anglerfish (the creatures that stay put)
# A moray lives in each cave tile, (.
WAVES = [
    dict(name="THE SHALLOW REEF", air=60, part=0, cap=6, spawn=[('jelly', 3, 6, 3)],
         tiles=[
        "~...~....~...~.",
        "...............",
        "....#......#...",
        "...............",
        "..#.........#..",
        "...............",
        "w.....w....w..w",
        "_______H_______",
    ], things=[
        "..............................",
        "...p......p.........p......p..",
        "..............................",
        "..............................",
        "...p..............p......p....",
        "..............................",
        "..............S...............",
        "..............................",
        ".......p..............p.......",
        "..............................",
        "..p.........p....p.........p..",
        "...............A..............",
        "..............................",
        "..............................",
        "..............................",
        "..............................",
    ]),
    dict(name="CORAL GARDEN", air=60, part=0, cap=6, spawn=[('jelly', 2, 5, 4)],
         tiles=[
        "~....~....~....",
        "...............",
        "...##.....##...",
        "...............",
        "..#....#....#..",
        "...............",
        ".w..w.....w..w.",
        "___H___________",
    ], things=[
        "..............................",
        ".p..........p.........p.....p.",
        "..............................",
        "........p..........p..........",
        "..p...............N.......p...",
        "..............................",
        "............p..p..............",
        "..............S.......p.......",
        "..............................",
        "..p.......................p...",
        "..............................",
        "...p..........p...........p...",
        ".........p..........p.........",
        "..............................",
        "..............................",
        "..............................",
    ]),
    dict(name="THE DROP-OFF", air=58, part=0, cap=12, spawn=[('jelly', 3, 7, 3), ('fish', 8, 20, 8)],
         tiles=[
        "###.....~....##",
        "##...........##",
        "#......##......",
        "#......##.....#",
        "........##.....",
        "#.............#",
        "##...w.....w._#",
        "####____H______",
    ], things=[
        "..............................",
        "......p.........p.......p.....",
        "........p.....................",
        "....p.....p..........p...p....",
        "..............................",
        "..............................",
        "..p.........p..........p......",
        "..................C...........",
        "..S......................p....",
        "...........................p..",
        "......p.......................",
        "................A.............",
        "........p.........p...........",
        "..............................",
        "..............................",
        "..............................",
    ]),
    dict(name="SUNLIT WRECKAGE", air=56, part=0, cap=12, spawn=[('jelly', 2, 6, 3), ('fish', 6, 18, 8)],
         tiles=[
        "~....~....~....",
        ".....===.......",
        ".....=.=.......",
        "...............",
        "=O=.........=O=",
        "=......=......H",
        "===...===...===",
        "_____w____w____",
    ], things=[
        "..............................",
        "....p......................p..",
        "................p.............",
        ".....................p........",
        "...p........pS.........p......",
        "..............................",
        "......p.........N.......p.....",
        "..............................",
        "..............................",
        "........p....p.....p..........",
        "..pp............p.........pp..",
        "............p.................",
        "..............................",
        "......p...............p.......",
        "..............................",
        "..............................",
    ]),
    dict(name="THE LONG REEF", air=55, part=0, cap=14, spawn=[('jelly', 2, 6, 3), ('fish', 10, 22, 8), ('shrimp', 5, 10, 2)],
         tiles=[
        "~...~...~...~..",
        ".#...#...#...#.",
        "...............",
        "...............",
        "##.###.###.###.",
        "...............",
        ".#..w#...#w..#.",
        "___________H___",
    ], things=[
        "..............................",
        "p.......p.......p.......p.....",
        "......p.......p.......p.......",
        "..............................",
        "..............................",
        "S..p......p.......p......p....",
        "..............................",
        "..............................",
        "..............................",
        "..............................",
        "..p.....p.....p.....p.....p...",
        "..p...A..p......C........Kp...",
        "....................p.........",
        "..............................",
        "..............................",
        "..............................",
    ]),
]


def W(name, air, part, cap, spawn, tiles, S, p, **more):
    # a wave from lists of places (things squares: 30 x 16) rather than a drawn grid
    g = [['.'] * 30 for _ in range(16)]
    def put(ch, c, r):
        assert g[r][c] == '.', '%s: two things at %d, %d' % (name, c, r)
        g[r][c] = ch
    put('S', *S)
    for c, r in p:
        put('p', c, r)
    for ch, lst in more.items():
        for c, r in lst:
            put(ch, c, r)
    for r in tiles:
        assert len(r) == 15, '%s: "%s"' % (name, r)
    return dict(name=name, air=air, part=part, cap=cap, spawn=spawn, tiles=tiles,
                things=[''.join(r) for r in g])


WAVES += [
    # ---- the wreck's hull (6-10): walls with gaps, morays (7), octopus thieves (9)
    W("THE HULL BREACH", 55, 1, 12, [('jelly', 3, 6, 3), ('fish', 8, 18, 8), ('shrimp', 10, 14, 1)], [
        "~.....~.....~..",
        "...............",
        "=====..=====..=",
        "=.............=",
        "=..O.......O..=",
        "=.............=",
        "=..====.====..=",
        "=======H=======",
    ], (14, 1), [(2, 1), (6, 2), (10, 1), (20, 1), (24, 2), (28, 1), (11, 4), (25, 5),
                 (4, 7), (9, 8), (14, 7), (19, 8), (26, 7), (4, 11), (14, 10), (24, 11), (18, 6),
                 (3, 13), (15, 13), (26, 13)], A=[(2, 9)], C=[(20, 11)]),
    W("PORTHOLE ROW", 54, 1, 12, [('jelly', 3, 7, 3), ('fish', 8, 18, 8), ('shrimp', 6, 12, 1)], [
        "~.....~......~.",
        "...............",
        "...=O===(==O=..",
        "...............",
        "...............",
        "==(=....====..=",
        "...............",
        "======H========",
    ], (26, 7), [(2, 1), (8, 1), (14, 1), (20, 1), (26, 1), (4, 3), (17, 2), (28, 3),
                 (2, 7), (8, 8), (14, 6), (20, 8), (22, 6), (10, 9), (9, 10), (13, 11), (25, 10),
                 (2, 13), (11, 12), (20, 13), (27, 12)], A=[(24, 13)]),
    W("THE BILGE", 54, 1, 14, [('jelly', 4, 8, 2), ('fish', 10, 20, 6), ('shrimp', 6, 10, 2)], [
        "==O====O====O==",
        "..............=",
        "=.====(====.=.=",
        "=.=.......=...=",
        "=...=.==..=.=.=",
        "=.=.=..(..=.=.=",
        "=...=.......=..",
        "==H============",
    ], (24, 2), [(2, 2), (6, 3), (10, 2), (16, 3), (20, 2), (26, 3), (2, 5), (3, 7),
                 (7, 6), (12, 7), (17, 6), (19, 7), (3, 9), (11, 8), (17, 9), (22, 5), (27, 6),
                 (23, 10), (27, 11), (12, 12), (19, 13), (28, 13)], A=[(6, 12)]),
    W("THE CAPTAIN'S CABIN", 53, 1, 14, [('jelly', 3, 7, 2), ('fish', 8, 20, 6), ('octo', 10, 20, 1),
                                          ('shrimp', 12, 14, 1)], [
        "~.....~.....~..",
        "...............",
        "..==.......==..",
        "...............",
        "....=O=(=O=....",
        "...............",
        ".w...........w.",
        "======H========",
    ], (4, 2), [(8, 1), (14, 2), (20, 1), (26, 2), (10, 3), (2, 4), (10, 5), (16, 4), (20, 5),
                (28, 4), (4, 6), (12, 7), (18, 6), (24, 7), (2, 8), (6, 9), (24, 9), (28, 8),
                (6, 11), (14, 10), (20, 12), (26, 11)], N=[(16, 12)], C=[(2, 12)]),
    W("THE LONG CORRIDOR", 52, 1, 12, [('jelly', 4, 8, 2), ('shrimp', 5, 10, 2), ('octo', 12, 24, 1)], [
        "..............=",
        "=========(===.=",
        "=.............=",
        "=.=====(=======",
        "=.............=",
        "====(========.=",
        "=.............=",
        "=H=============",
    ], (2, 1), [(6, 1), (10, 0), (14, 1), (22, 1), (26, 0), (4, 4), (8, 5), (12, 4), (16, 5),
                (20, 4), (24, 5), (4, 9), (8, 8), (14, 9), (18, 8), (22, 9), (26, 8),
                (4, 13), (8, 12), (12, 13), (16, 12), (20, 13), (24, 12), (27, 13)],
      A=[(27, 3), (2, 7)]),
    # ---- the cargo holds (11-16): mines (11), pufferfish (13), anglerfish (16)
    W("THE MINEFIELD", 52, 2, 14, [('jelly', 3, 7, 3), ('fish', 10, 20, 6), ('octo', 12, 22, 1)], [
        "=.............=",
        "...............",
        "...............",
        "...............",
        "...............",
        "...............",
        "...............",
        "======H========",
    ], (2, 0), [(4, 2), (9, 3), (14, 2), (19, 3), (24, 2), (28, 3), (2, 5), (8, 4), (12, 4),
                (16, 4), (20, 5), (26, 4), (2, 8), (8, 9), (12, 9), (16, 9), (20, 8), (24, 9),
                (2, 13), (6, 13), (10, 13), (18, 13), (22, 13), (26, 13)],
      M=[(6, 6), (10, 6), (14, 6), (18, 6), (22, 6), (26, 6), (4, 11), (8, 11), (12, 11),
         (16, 11), (20, 11), (24, 11), (28, 11)], A=[(15, 9)]),
    W("CARGO STACKS", 51, 2, 15, [('jelly', 3, 7, 2), ('fish', 8, 18, 6), ('shrimp', 6, 12, 2),
                                  ('octo', 14, 22, 1)], [
        "...............",
        "...............",
        ".==...==...==..",
        ".==...==...==..",
        "...............",
        "....==...==....",
        "....==...==....",
        "==H============",
    ], (14, 0), [(2, 1), (6, 0), (10, 1), (18, 1), (22, 0), (26, 1), (12, 2), (1, 5), (7, 4),
                 (9, 6), (17, 5), (20, 4), (27, 6), (2, 8), (12, 9), (20, 9), (26, 9), (28, 9),
                 (2, 11), (6, 12), (14, 10), (16, 13), (24, 11), (28, 13), (2, 13)],
      M=[(8, 8), (16, 8), (24, 8), (14, 12), (28, 4)]),
    W("THE PUFFER HOLD", 50, 2, 15, [('jelly', 3, 7, 2), ('fish', 9, 20, 6), ('puffer', 5, 12, 2),
                                     ('shrimp', 10, 14, 1)], [
        "...............",
        "...=.......=...",
        "...=.......=...",
        "...............",
        ".......=.......",
        ".......=.......",
        "...............",
        "==========H====",
    ], (2, 6), [(2, 1), (8, 2), (12, 0), (20, 2), (26, 1), (28, 4), (1, 4), (10, 4), (18, 5),
                (25, 4), (4, 7), (10, 7), (19, 7), (24, 6), (28, 7), (2, 9), (10, 9), (12, 10),
                (18, 9), (20, 10), (26, 9), (4, 12), (12, 13), (16, 13), (26, 12), (28, 13)],
      M=[(8, 12), (22, 12), (16, 2)], A=[(14, 3)]),
    W("THE CHAIN LOCKER", 50, 2, 16, [('puffer', 6, 12, 2), ('shrimp', 5, 10, 2), ('octo', 10, 20, 1),
                                      ('jelly', 4, 8, 2)], [
        "...............",
        "...............",
        "...............",
        "...............",
        "...............",
        "...............",
        "...............",
        "===H===========",
    ], (14, 0), [(2, 2), (4, 5), (2, 8), (6, 10), (3, 12), (8, 13), (10, 10), (6, 1), (12, 2),
                 (14, 5), (17, 7), (18, 10), (20, 13), (12, 12), (16, 2), (25, 1), (28, 3),
                 (20, 7), (27, 5), (22, 10), (25, 12), (28, 13), (17, 13), (1, 13), (4, 1), (10, 4)],
      M=[(8, 4), (10, 6), (12, 8), (14, 10), (16, 12), (20, 2), (22, 4), (24, 6), (26, 8), (28, 10)]),
    W("THE FLOODED HOLD", 49, 2, 16, [('puffer', 5, 12, 2), ('fish', 8, 18, 6), ('shrimp', 6, 10, 2),
                                      ('jelly', 3, 7, 2)], [
        "...............",
        "..===(==..==(=.",
        "...............",
        "...............",
        "(=.....=.....=(",
        "...............",
        "...==.....==...",
        "=======H=======",
    ], (14, 10), [(2, 0), (8, 1), (14, 0), (18, 1), (24, 0), (28, 1), (1, 3), (17, 2), (28, 3),
                  (4, 4), (14, 6), (20, 4), (24, 6), (27, 5), (2, 7), (17, 7), (5, 8), (10, 9),
                  (17, 8), (22, 9), (2, 10), (8, 11), (20, 11), (27, 10), (2, 13), (12, 12), (26, 12)],
      A=[(12, 8)]),
    W("THE DARK CORNERS", 48, 2, 16, [('puffer', 6, 12, 2), ('octo', 10, 20, 1), ('fish', 8, 18, 6),
                                      ('jelly', 3, 8, 2)], [
        "==..........===",
        "=............==",
        "...............",
        "....==...==....",
        "...............",
        "...............",
        "=.............=",
        "=========H=====",
    ], (14, 4), [(4, 1), (8, 0), (12, 1), (16, 0), (20, 1), (4, 4), (10, 5), (14, 3), (18, 5),
                 (25, 4), (28, 5), (2, 6), (7, 7), (14, 6), (16, 7), (24, 7), (28, 6), (4, 9),
                 (10, 8), (18, 9), (22, 11), (26, 9), (6, 11), (12, 11), (4, 13), (10, 13),
                 (16, 12), (22, 13)],
      Q=[(2, 12), (24, 2)], M=[(14, 10), (20, 3)]),
    # ---- the trench (17-23): narrow ways, hermit crabs (19), currents and vents (20), eels (22)
    W("THE TRENCH MOUTH", 48, 3, 16, [('shrimp', 5, 10, 2), ('fish', 8, 18, 6), ('jelly', 3, 7, 3),
                                      ('puffer', 10, 16, 1)], [
        "#####.....#####",
        "###.........###",
        "##....###.....#",
        "#...#######...#",
        "#.....###.....#",
        "##...........##",
        "###...#.#...###",
        "_______H_______",
    ], (14, 2), [(11, 0), (15, 1), (19, 0), (7, 2), (9, 3), (21, 3), (23, 2), (5, 4), (9, 5),
                 (19, 4), (23, 5), (26, 4), (3, 6), (6, 7), (23, 6), (26, 7), (3, 8), (8, 9),
                 (19, 9), (22, 8), (26, 9), (11, 8), (6, 11), (14, 10), (16, 11), (20, 11),
                 (7, 13), (19, 13)],
      Q=[(4, 10), (25, 10)]),
    W("THE NARROWS", 50, 3, 16, [('puffer', 5, 12, 2), ('octo', 8, 18, 1), ('shrimp', 6, 10, 2),
                                 ('jelly', 3, 7, 2)], [
        "...............",
        "#.###.#####(###",
        "...............",
        "###(#####.#####",
        "...............",
        "#####.####(###.",
        "...............",
        "____________H__",
    ], (2, 0), [(6, 1), (10, 0), (14, 1), (18, 0), (22, 1), (26, 0), (2, 4), (6, 5),
                (10, 4), (14, 5), (18, 4), (22, 5), (26, 4), (2, 9), (6, 8), (10, 9), (14, 8),
                (18, 9), (22, 8), (26, 9), (28, 8), (2, 13), (6, 12), (10, 13), (14, 12),
                (18, 13), (22, 12), (28, 13)], A=[(16, 4)]),
    W("THE CRAB FLATS", 48, 3, 17, [('crab', 3, 9, 2), ('shrimp', 6, 12, 1), ('fish', 8, 18, 6),
                                    ('jelly', 3, 7, 2), ('puffer', 10, 18, 1)], [
        "...............",
        "...............",
        "...##......##..",
        "...............",
        "...............",
        "......###......",
        "...............",
        "_____H_________",
    ], (14, 0), [(2, 1), (6, 2), (10, 1), (18, 1), (22, 2), (26, 1), (28, 3), (2, 4), (12, 5),
                 (16, 4), (20, 5), (28, 5), (4, 7), (9, 6), (19, 7), (24, 6), (2, 9), (10, 9),
                 (16, 9), (20, 8), (27, 8), (4, 11), (10, 10), (19, 11), (26, 11), (2, 13),
                 (8, 12), (14, 13), (20, 13), (26, 13)],
      M=[(6, 10), (24, 10), (14, 6)]),
    W("THE CURRENT", 46, 3, 17, [('jelly', 2, 6, 4), ('crab', 5, 10, 2), ('fish', 8, 18, 6),
                                 ('shrimp', 8, 12, 1)], [
        "...............",
        "..>>>>>>>>>>...",
        "...............",
        "...#.......#...",
        "...............",
        "...<<<<<<<<<...",
        ".^...........^.",
        "_______H_______",
    ], (14, 6), [(2, 1), (6, 2), (10, 3), (14, 2), (18, 3), (22, 2), (26, 1), (2, 5), (8, 4),
                 (12, 5), (18, 5), (24, 4), (28, 5), (4, 7), (10, 7), (16, 6), (20, 7), (26, 7),
                 (2, 9), (8, 8), (14, 9), (20, 8), (6, 10), (12, 11), (18, 10), (24, 11),
                 (2, 12), (8, 13), (20, 13), (27, 12)]),
    W("THE VENT FIELD", 45, 3, 17, [('puffer', 5, 12, 2), ('crab', 4, 10, 2), ('octo', 10, 20, 1),
                                    ('jelly', 3, 7, 2), ('shrimp', 8, 12, 1)], [
        "...............",
        "...............",
        "...#...#...#...",
        "...............",
        "...............",
        "...............",
        "^..^..^.^..^..^",
        "____H__________",
    ], (14, 2), [(2, 0), (6, 1), (10, 0), (14, 0), (18, 1), (22, 0), (26, 1), (2, 3), (8, 2),
                 (12, 3), (17, 2), (20, 3), (2, 4), (10, 5), (18, 4), (26, 5), (4, 7), (9, 6),
                 (20, 6), (25, 7), (2, 9), (6, 8), (14, 8), (24, 9), (28, 8), (4, 11), (12, 10),
                 (17, 11), (22, 10), (10, 13), (24, 13)],
      M=[(10, 8), (20, 8), (14, 12)], A=[(16, 8)]),
    W("THE EEL RUN", 44, 3, 18, [('eel', 6, 16, 1), ('shrimp', 5, 10, 2), ('jelly', 3, 7, 3),
                                 ('fish', 8, 18, 6)], [
        "...............",
        ".>>>>>>>>>>>>>.",
        "...............",
        "....#.....#....",
        "...............",
        ".<<<<<<<<<<<<<.",
        "...............",
        "______________H",
    ], (2, 6), [(2, 0), (6, 1), (10, 0), (14, 1), (18, 0), (22, 1), (26, 0), (4, 3), (8, 2),
                (12, 3), (16, 2), (20, 3), (24, 2), (28, 3), (6, 5), (12, 4), (16, 6), (24, 5),
                (14, 7), (2, 9), (8, 8), (12, 9), (20, 8), (26, 9), (4, 10), (10, 11), (18, 10),
                (24, 11), (2, 12), (8, 13), (18, 13), (24, 12)], A=[(16, 8)]),
    W("THE TRENCH FLOOR", 44, 3, 18, [('crab', 3, 9, 2), ('eel', 8, 18, 1), ('octo', 10, 20, 1),
                                      ('shrimp', 6, 10, 2), ('jelly', 3, 7, 2)], [
        "##...........##",
        "#.............#",
        "#...#####(#...#",
        "#.............#",
        "#...<<<<<<<...#",
        "(.............(",
        "#.^.........^.#",
        "______H________",
    ], (10, 2), [(6, 0), (10, 0), (14, 0), (18, 1), (22, 0), (24, 1), (3, 3), (8, 2), (14, 3),
                 (20, 2), (24, 3), (3, 4), (5, 5), (23, 4), (26, 5), (4, 6), (14, 6), (19, 7),
                 (24, 6), (27, 7), (3, 9), (10, 8), (24, 9), (27, 8), (4, 11), (9, 10), (14, 11),
                 (20, 10), (25, 11), (8, 13), (18, 12), (22, 13)],
      Q=[(2, 10), (26, 2)]),
    # ---- the strongroom (24-30): everything together, with tight air
    W("THE VAULT DOOR", 43, 4, 18, [('shrimp', 5, 10, 2), ('puffer', 6, 12, 2), ('octo', 10, 18, 1),
                                    ('jelly', 3, 7, 2), ('fish', 8, 18, 6)], [
        "=.............=",
        "=.====...====.=",
        "=.=...........=",
        "=.=.==(==.==..=",
        "=...=.....=...=",
        "=.=.=.===.=.=.=",
        "=...........=.=",
        "========H======",
    ], (20, 0), [(2, 1), (6, 0), (10, 1), (14, 0), (24, 1), (26, 0), (2, 3), (13, 2), (16, 3),
                 (2, 5), (7, 4), (10, 5), (14, 4), (20, 5), (24, 4), (27, 5), (2, 7), (25, 7),
                 (3, 9), (6, 8), (11, 9), (14, 8), (18, 8), (23, 9), (2, 11), (7, 10), (19, 11),
                 (23, 10), (27, 11), (6, 12), (12, 13), (18, 12), (27, 13)],
      M=[(16, 9), (22, 12)], Q=[(2, 12)], A=[(10, 8)]),
    W("THE STRONGBOXES", 43, 4, 18, [('puffer', 6, 12, 2), ('crab', 5, 10, 2), ('shrimp', 6, 10, 2),
                                     ('eel', 10, 20, 1), ('jelly', 3, 7, 2)], [
        "...............",
        ".==.==...==.==.",
        ".=...=...=...=.",
        ".==.==...==.==.",
        "...............",
        ".==.==...==.==.",
        ".=...=...=...=.",
        "=======H=======",
    ], (14, 4), [(2, 0), (6, 1), (10, 0), (14, 1), (18, 0), (22, 1), (26, 0), (28, 1), (1, 3),
                 (1, 6), (4, 4), (8, 5), (20, 4), (24, 5), (13, 3), (16, 5), (13, 7), (17, 6),
                 (28, 3), (28, 6), (2, 9), (10, 9), (18, 9), (26, 9), (4, 12), (8, 13), (20, 12),
                 (24, 13), (13, 11), (16, 13), (28, 11), (1, 12), (6, 10), (22, 10)],
      C=[(6, 5), (22, 5), (6, 13), (22, 13)], M=[(6, 8), (22, 8), (14, 12)], A=[(14, 9)]),
    W("THE GUARD ROOM", 42, 4, 18, [('fish', 6, 16, 6), ('shrimp', 5, 10, 2), ('octo', 10, 20, 1),
                                    ('puffer', 8, 14, 1), ('jelly', 3, 7, 2)], [
        "=(===.....===(=",
        "...............",
        "(.............(",
        "..===.....===..",
        "...............",
        "(.............(",
        "...............",
        "===H===========",
    ], (14, 4), [(11, 0), (14, 1), (18, 0), (2, 2), (6, 3), (10, 2), (19, 3), (22, 2), (27, 3),
                 (3, 4), (8, 5), (12, 4), (18, 4), (22, 5), (26, 4), (1, 7), (15, 7), (18, 6),
                 (28, 7), (2, 9), (6, 8), (10, 9), (16, 8), (20, 9), (24, 8), (28, 9), (3, 11),
                 (8, 10), (12, 11), (20, 11), (26, 10), (2, 13), (10, 13), (20, 13), (27, 12)],
      Q=[(14, 12)], A=[(14, 9)]),
    W("THE COUNTING HOUSE", 42, 4, 19, [('eel', 6, 15, 1), ('octo', 8, 16, 2), ('jelly', 2, 6, 4),
                                        ('shrimp', 6, 10, 2), ('crab', 6, 12, 1)], [
        "...............",
        ".>>>>>>>>>>>>>.",
        "...=.......=...",
        "...=.......=...",
        "...............",
        ".<<<<<<<<<<<<<.",
        ".^.......^...^.",
        "=====H=========",
    ], (14, 6), [(2, 1), (6, 0), (10, 1), (14, 0), (18, 1), (22, 0), (26, 1), (4, 2), (10, 3),
                 (16, 2), (22, 3), (28, 2), (2, 5), (9, 4), (14, 5), (19, 6), (26, 4), (28, 7),
                 (4, 7), (10, 7), (2, 9), (8, 8), (14, 9), (20, 8), (26, 9), (28, 8), (4, 10),
                 (10, 11), (16, 10), (22, 11), (28, 10), (6, 13), (12, 12), (16, 13), (22, 12),
                 (28, 13)], A=[(12, 9)]),
    W("THE BULLION RACKS", 41, 4, 19, [('puffer', 5, 10, 2), ('crab', 4, 9, 2), ('shrimp', 5, 9, 2),
                                       ('octo', 10, 18, 1), ('eel', 12, 22, 1), ('jelly', 3, 7, 2)], [
        "...............",
        "..===.....===..",
        "...............",
        "......===......",
        "...............",
        "..===.....===..",
        "...............",
        "=======H=======",
    ], (14, 0), [(2, 0), (6, 1), (10, 0), (18, 0), (22, 1), (26, 0), (1, 2), (10, 3), (14, 2),
                 (18, 3), (28, 3), (2, 5), (6, 4), (10, 5), (14, 4), (18, 5), (22, 4), (26, 5),
                 (2, 7), (6, 6), (10, 7), (18, 6), (22, 7), (1, 9), (13, 8), (16, 9), (28, 9),
                 (2, 11), (12, 10), (16, 11), (18, 10), (28, 11), (2, 13), (6, 12), (12, 13),
                 (18, 13), (24, 12)],
      M=[(4, 8), (6, 8), (8, 8), (10, 8), (18, 8), (20, 8), (22, 8), (24, 8), (8, 12), (20, 12)],
      A=[(14, 13)]),
    W("THE LAST LOCK", 41, 4, 20, [('eel', 8, 20, 1), ('octo', 8, 16, 2), ('puffer', 5, 10, 2),
                                   ('crab', 4, 9, 2), ('shrimp', 5, 9, 2), ('jelly', 3, 6, 3)], [
        "=.............=",
        "=..====(====..=",
        "=.............=",
        "(..>>>>>>>>>..(",
        "=.............=",
        "=..===...===..=",
        "=.^.........^.=",
        "=======H=======",
    ], (14, 12), [(2, 0), (6, 1), (10, 0), (18, 0), (22, 1), (26, 0), (2, 3), (4, 2), (25, 2),
                  (27, 3), (2, 5), (6, 4), (10, 5), (14, 4), (18, 5), (22, 4), (26, 5), (3, 7),
                  (8, 6), (13, 7), (18, 6), (22, 7), (26, 6), (2, 9), (6, 8), (14, 8), (22, 8),
                  (26, 9), (2, 11), (5, 10), (13, 11), (16, 10), (25, 11), (27, 10), (6, 12),
                  (10, 13), (20, 13), (23, 12)],
      Q=[(2, 12), (27, 12)], M=[(10, 9), (19, 9)], A=[(17, 13)]),
    W("THE STRONGROOM", 40, 4, 20, [('octo', 6, 14, 2), ('eel', 8, 18, 1), ('puffer', 5, 10, 2),
                                    ('crab', 4, 9, 2), ('shrimp', 5, 9, 2), ('fish', 10, 20, 6)], [
        "=====.....=====",
        "=.............=",
        "=.==.=====.==.=",
        "=.............=",
        "(.===.===.===.(",
        "=.............=",
        "=.^.........^.=",
        "=======H=======",
    ], (14, 0), [(11, 1), (18, 0), (2, 2), (6, 3), (10, 2), (14, 3), (18, 2), (22, 3), (27, 3),
                 (2, 5), (8, 4), (21, 5), (27, 4), (2, 6), (6, 7), (10, 6), (18, 7), (22, 6),
                 (26, 7), (3, 9), (11, 8), (19, 9), (27, 8), (2, 11), (6, 10), (10, 11), (14, 10),
                 (18, 11), (22, 10), (26, 11), (2, 13), (6, 12), (10, 13), (14, 12), (18, 13),
                 (22, 12), (27, 13), (20, 4), (9, 5), (13, 13)],
      K=[(2, 8)], A=[(12, 7)], M=[(14, 6)], Q=[(26, 2)]),
]

if os.environ.get('ABYSSAL_TEST'):	# (a wave with everything, for testing only: wave 1)
    WAVES.insert(0, dict(name="TEST: EVERY CREATURE", air=99, part=1, cap=16,
         spawn=[('octo', 2, 8, 2), ('puffer', 3, 9, 2), ('crab', 1, 10, 2), ('eel', 6, 16, 1),
                ('jelly', 4, 9, 2), ('shrimp', 5, 12, 1)],
         tiles=[
        "~......~....###",
        "..>>>>>......(#",
        "...............",
        "...............",
        "...............",
        "..^......<<<<..",
        "..^............",
        "_______H_______",
    ], things=[
        "..............................",
        "....p.............p...........",
        "..............................",
        "..........M...........M.......",
        "..............................",
        "........p.........p.......p...",
        "..............................",
        "..............S...............",
        "......M.......................",
        "..............................",
        "...p..............p.......p...",
        "..............................",
        "..Q...........................",
        "..............................",
        "..............................",
        "..............................",
    ]))

OCHAR = {'p': 1, 'K': 2, 'A': 3, 'N': 4, 'C': 5, 'M': 6, 'Q': 7}	# the things (O_ in the programs)


class TileSet:
    # a part's tiles: made as the waves need them
    def __init__(self, part):
        self.part = part
        self.keys = {}
        self.pix = []
        self.solid = []
        self.flow = []			# a current's or vent's push (FLOWS), 0 for none
        self.anim = []			# the tile that follows it (itself: not animated)

    def get(self, kind, row, col, mask):
        # (the water's pattern depends on where it is, so open tiles are kept per row and
        # column parity; solid ones per their mask and row)
        corner = any((mask & a) and (mask & b) for a, b in ((1, 8), (1, 2), (4, 8), (4, 2)))
        if kind.endswith('!'):				# (a current's or vent's frame)
            kind = kind[:-1]
            key = (kind + '!', row)
        elif kind[:4] in FLOWS:
            for f in range(4):				# (all 4 frames, one after another)
                self.get(kind[:4] + str(f) + '!', row, col, mask)
            return self.keys[(kind[:4] + '0!', row)]
        elif kind in SOLIDKINDS - {'hatch'}:
            key = (kind, mask, row if corner else 0)	# (only a rounded corner shows water)
        elif kind == 'hatch':
            key = (kind,)
        else:
            key = (kind, row)
        if key not in self.keys:
            if len(self.pix) >= 256:
                raise SystemExit('part %d: more than 256 tiles' % self.part)
            self.keys[key] = len(self.pix)
            self.pix.append(tilepix(kind, self.part, row, 0, mask, 1 + self.part))
            self.solid.append(1 if kind in SOLIDKINDS else 0)
            self.flow.append(FLOWS.get(kind[:4], 0))
            self.anim.append(len(self.pix) - 1)
            if kind[:4] in FLOWS:			# frame 3 goes back to frame 0
                f = int(kind[4])
                if f == 3:
                    self.anim[-1] = len(self.pix) - 4
                    for k in range(3):
                        self.anim[-4 + k] = len(self.pix) - 3 + k
        return self.keys[key]


CREATURES = {'jelly': 1, 'fish': 2, 'shrimp': 3, 'octo': 4, 'moray': 5, 'mine': 6, 'puffer': 7,
             'angler': 8, 'crab': 9, 'eel': 10}	# (C_ in the programs)
NSPAWN = 6


def wavedata(w, idx, sets):
    # a wave, little endian words: +0 name (24), +24 air (s), +26 part, +28 start x, +30
    # start y (pixels, the sub's middle), +32 pearls, +34 things, +36 the hatch's column,
    # +38 its row (tiles), +40 the hatch's tile, +42 the open hatch's tile, +44 the map
    # (15 x 8 tile numbers in the part's set), +164 the most creatures at once, +166 the
    # creatures that come: 6 of (kind (0: none), the first one's time, the time between,
    # the most of them at once; times in frames), +214 things: kind, x, y (the thing's
    # middle), 0 ends them
    t, th = w['tiles'], w['things']
    assert len(t) == MH and all(len(r) == MW for r in t), 'wave %d: the tiles must be 15 x 8' % (idx + 1)
    assert len(th) == 16 and all(len(r) == 30 for r in th), 'wave %d: the things must be 30 x 16' % (idx + 1)
    ts = sets[w['part']]
    kinds = [[TKIND[ch] if ch in TKIND else None for ch in r] for r in t]
    for r in range(MH):
        for c in range(MW):
            if kinds[r][c] is None:
                raise SystemExit('wave %d: what tile is "%s"?' % (idx + 1, t[r][c]))

    def open_(r, c):
        if r < 0 or r >= MH or c < 0 or c >= MW:
            return False
        return kinds[r][c] not in SOLIDKINDS

    tiles = []
    hatch = None
    for r in range(MH):
        for c in range(MW):
            k = kinds[r][c]
            mask = (1 if open_(r - 1, c) else 0) | (2 if open_(r, c + 1) else 0) | \
                   (4 if open_(r + 1, c) else 0) | (8 if open_(r, c - 1) else 0)
            tiles.append(ts.get(k, r, c, mask))
            if k == 'hatch':
                hatch = (c, r)
    assert hatch, 'wave %d needs a hatch (H)' % (idx + 1)
    morays = [(8, c * TS + TS // 2, r * TS + TS // 2) for r in range(MH) for c in range(MW) if kinds[r][c] == 'hole']
    ht = ts.get('hatch', hatch[1], hatch[0], 0)
    hto = ts.get('hatchopen', hatch[1], hatch[0], 0)
    start = None
    things = []
    for r in range(16):
        for c in range(30):
            ch = th[r][c]
            if ch == 'S':
                start = ((c // 2) * TS + TS // 2, (r // 2) * TS + TS // 2)	# (its tile's middle)
            elif ch in OCHAR:
                things.append((OCHAR[ch], c * 16 + 8, r * 16 + 8))
            else:
                continue
            if kinds[r // 2][c // 2] in SOLIDKINDS:
                raise SystemExit('wave %d: "%s" at %d, %d is inside a solid tile' % (idx + 1, ch, c, r))
    assert start, 'wave %d needs a start (S)' % (idx + 1)
    things += morays			# (a moray in each cave)
    assert len(things) <= 48, 'wave %d: too many things (%d; the game takes 48)' % (idx + 1, len(things))
    # can the sub reach everything? Its middle can be anywhere its body (SUBW x SUBH)
    # clears the solid tiles; a thing is taken from within PICKUP pixels
    def solid(px, py):
        if px < 0 or py < 0 or px >= MW * TS or py >= MH * TS:
            return True
        return kinds[py // TS][px // TS] in SOLIDKINDS
    def fits(cx, cy):
        return not any(solid(cx + dx, cy + dy) for dx in (-SUBW // 2, SUBW // 2 - 1)
                       for dy in (-SUBH // 2, SUBH // 2 - 1))
    seen = set()
    todo = [start]
    while todo:
        cx, cy = todo.pop()
        if (cx, cy) in seen or not fits(cx, cy):
            continue
        seen.add((cx, cy))
        for dx, dy in ((4, 0), (-4, 0), (0, 4), (0, -4)):
            todo.append((cx + dx, cy + dy))
    for k, x, y in things:
        if k >= 6:
            continue			# (creatures: nothing to reach)
        if not any((px - x) ** 2 + (py - y) ** 2 <= PICKUP ** 2 for px, py in seen):
            raise SystemExit('wave %d: the sub can\'t reach the %s at %d, %d' %
                             (idx + 1, ['', 'pearl', 'black pearl', 'oxygen', 'sonar', 'chest', 'mine', 'angler'][k], x, y))
    # the open hatch: can the sub's middle get into its tile?
    hc, hr = hatch
    def fits_open(cx, cy):
        for dx in (-SUBW // 2, SUBW // 2 - 1):
            for dy in (-SUBH // 2, SUBH // 2 - 1):
                px, py = cx + dx, cy + dy
                if px // TS == hc and py // TS == hr:
                    continue
                if solid(px, py):
                    return False
        return True
    door = None
    seen2 = set()
    todo = [start]
    while todo and not door:
        cx, cy = todo.pop()
        if (cx, cy) in seen2 or not fits_open(cx, cy):
            continue
        seen2.add((cx, cy))
        if cx // TS == hc and cy // TS == hr:
            door = (cx, cy)
        for dx, dy in ((4, 0), (-4, 0), (0, 4), (0, -4)):
            todo.append((cx + dx, cy + dy))
    if door:			# (its way in: the last place outside)
        while door not in seen:
            door = min(seen, key=lambda q: (q[0] - door[0]) ** 2 + (q[1] - door[1]) ** 2)
    if not door:
        raise SystemExit('wave %d: the sub can\'t get into the hatch' % (idx + 1))
    hazards(w, idx, kinds, start, things, seen, door)
    pearls = sum(1 for k in things if k[0] == 1)
    name = w['name'].encode()[:23].ljust(24, b'\0')
    out = name + struct.pack('<HHHHHHHHHH', w['air'], w['part'], start[0], start[1], pearls,
                             len(things), hatch[0], hatch[1], ht, hto)
    out += bytes(tiles)
    out += struct.pack('<H', w.get('cap', 0))
    sp = w.get('spawn', [])
    assert len(sp) <= NSPAWN, 'wave %d: too many kinds of creature' % (idx + 1)
    for name, first, period, most in sp + [(None, 0, 0, 0)] * (NSPAWN - len(sp)):
        out += struct.pack('<HHHH', CREATURES[name] if name else 0, int(first * 30), int(period * 30), most)
    for k, x, y in things:
        out += struct.pack('<HHH', k, x, y)
    out += struct.pack('<H', 0)
    return out


# ---------------------------------------------------------------- checking the waves

REPORT = []
TIGHT = []
CRUISE = 75			# (px a second: a steady pace, with the turns)
DANGER = {'jelly': 1, 'fish': 2, 'shrimp': 3, 'octo': 2, 'moray': 0, 'mine': 0, 'puffer': 2,
          'angler': 0, 'crab': 2, 'eel': 4}


def route(seen, start, goals, door):
    # the shortest swim (pixels) from START past every goal (within PICKUP), then into
    # the hatch (DOOR): distances over the open water, 8 px a step; the order by nearest
    # first, then bettered by 2-opt
    import heapq
    ox, oy = start[0] % 8, start[1] % 8
    nodes = {(x, y) for x, y in seen if x % 8 == ox and y % 8 == oy}
    def near(x, y):
        return min(nodes, key=lambda n: (n[0] - x) ** 2 + (n[1] - y) ** 2)
    pts = [near(*start)] + [near(x, y) for x, y in goals] + [near(*door)]
    steps = [(dx, dy, math.hypot(dx, dy)) for dx in (-8, 0, 8) for dy in (-8, 0, 8) if dx or dy]
    dist = []
    for a in pts:
        d = {a: 0.0}
        q = [(0.0, a)]
        while q:
            c, n = heapq.heappop(q)
            if c > d[n]:
                continue
            for dx, dy, l in steps:
                m = (n[0] + dx, n[1] + dy)
                if m in nodes and c + l < d.get(m, 1e9):
                    d[m] = c + l
                    heapq.heappush(q, (c + l, m))
        dist.append([max(0.0, d.get(b, 1e9) - (PICKUP - 4 if 0 < j < len(pts) - 1 else 0))
                     for j, b in enumerate(pts)])
    n = len(pts)
    order = [0]
    left = set(range(1, n - 1))
    while left:
        j = min(left, key=lambda k: dist[order[-1]][k])
        order.append(j)
        left.remove(j)
    order.append(n - 1)
    def length(o):
        return sum(dist[o[i]][o[i + 1]] for i in range(len(o) - 1))
    better = True
    while better:
        better = False
        for i in range(1, n - 2):
            for k in range(i + 1, n - 1):
                o = order[:i] + order[i:k + 1][::-1] + order[k + 1:]
                if length(o) < length(order) - 0.5:
                    order, better = o, True
    return length(order)


def hazards(w, idx, kinds, start, things, seen, door):
    # what could make a wave unfair: something deadly at the start; then its numbers
    def d(a, b):
        return math.hypot(a[0] - b[0], a[1] - b[1])
    for k, x, y in things:
        if k == 6 and d((x, y), start) < 80:
            raise SystemExit('wave %d: a mine at %d, %d is too near the start' % (idx + 1, x, y))
        if k == 7 and d((x, y), start) < 110:
            raise SystemExit('wave %d: an anglerfish at %d, %d is too near the start' % (idx + 1, x, y))
        if k == 8 and d((x, y), start) < 110:
            raise SystemExit('wave %d: a moray at %d, %d is too near the start' % (idx + 1, x, y))
    mines = [(x, y) for k, x, y in things if k == 6]
    for k, x, y in things:
        if k == 1:
            for mx, my in mines:
                if d((x, y), (mx, my)) < 14:
                    raise SystemExit('wave %d: the pearl at %d, %d sits on a mine' % (idx + 1, x, y))
    goals = [(x, y) for k, x, y in things if k in (1, 3)]
    swim = route(seen, start, goals, door)
    secs = swim / CRUISE + 0.3 * len(goals)
    air = w['air'] + 15 * sum(1 for k, x, y in things if k == 3)
    threat = 0.0
    for name, first, period, most in w.get('spawn', []):
        threat += DANGER[name] * min(most, 8) * 30.0 / max(period, 1)
    flows = sum(1 for r in w['tiles'] for ch in r if ch in '<>^')
    fixed = sum(1 for k, x, y in things if k in (6, 7, 8))
    REPORT.append(dict(n=idx + 1, name=w['name'], part=w['part'],
                       pearls=sum(1 for k, x, y in things if k == 1), swim=swim, secs=secs,
                       air=w['air'], plus=air - w['air'], use=secs / air, cap=w.get('cap', 0),
                       threat=threat, fixed=fixed, flows=flows))
    if secs > air * limit(idx + 1) + 0.5:
        TIGHT.append('wave %d: %d s of swimming for %d s of air: too tight' % (idx + 1, secs, air))


def limit(n):
    # how much of a wave's air (with its canisters) the swim may take: more as they go
    return 0.42 + 0.008 * (n - 1)


def report():
    print('wave  part pearls  swim  est.s  air(+)  use%  max%  cap  arrivals  fixed  flows  name')
    for r in REPORT:
        print('%4d  %4d  %5d  %5d  %5.1f  %3d+%-2d  %4.0f  %4.0f  %3d  %8.1f  %5d  %5d  %s' %
              (r['n'], r['part'], r['pearls'], r['swim'], r['secs'], r['air'], r['plus'],
               100 * r['use'], 100 * limit(r['n']), r['cap'], r['threat'], r['fixed'], r['flows'], r['name']))


# ---------------------------------------------------------------- the file

def main():
    outdir = sys.argv[1] if len(sys.argv) > 1 else '.'
    blob = bytearray()
    labels = []

    def put(label, data, align=2):
        while len(blob) % align:
            blob.append(0)
        labels.append((label, len(blob)))
        blob.extend(data)

    sprs = sprites()
    for name, size, pix in sprs:
        put('spr_' + name, words(pix))
    r = reticle()
    put('cur_reticle', bytes([7, 7]) + struct.pack('<H', KEY) + words(r))
    sets = [TileSet(p) for p in range(len(PARTS))]
    waves = [wavedata(w, i, sets) for i, w in enumerate(WAVES)]
    if TIGHT:
        if os.environ.get('ABYSSAL_REPORT'):
            report()
        raise SystemExit('\n'.join(TIGHT))
    for i, wd in enumerate(waves):
        put('wave%d' % i, wd)
    for p, ts in enumerate(sets):
        put('solid%d' % p, bytes(ts.solid) + bytes(256 - len(ts.solid)))
        put('flow%d' % p, bytes(ts.flow) + bytes(256 - len(ts.flow)))
        put('anim%d' % p, bytes(ts.anim) + bytes(range(len(ts.anim), 256)))
    for p, ts in enumerate(sets):
        data = b''.join(words(px) for px in ts.pix)
        put('tiles%d' % p, data if data else bytes(2))
    ntiles = [len(ts.pix) for ts in sets]
    assert BASE + len(blob) <= 0x130000, 'abyssalgfx.bin is too big (the sounds are at $130000)'
    with open(os.path.join(outdir, 'abyssalgfx.bin'), 'wb') as f:
        f.write(blob)
    consts = [('NWAVES', len(waves)), ('TS', TS), ('TILEBYTES', TS * TS * 2), ('MW', MW), ('MH', MH),
              ('SUBW', SUBW), ('SUBH', SUBH), ('PICKUP', PICKUP), ('NHEAD', NHEAD)]
    consts += [('O_PEARL', 1), ('O_BPEARL', 2), ('O_OXYGEN', 3), ('O_SONAR', 4), ('O_CHEST', 5),
               ('O_MINE', 6), ('O_ANGLER', 7), ('O_MORAY', 8)]
    consts += [('C_' + n.upper(), v) for n, v in CREATURES.items()] + [('NSPAWN', NSPAWN)]
    head = '; made by abyssalgen.py: where Abyssal Salvage\'s graphics and waves are in\n' \
           '; abyssalgfx.bin (loaded at $30000). Don\'t edit\n'
    with open(os.path.join(outdir, 'abyssalgfx.i'), 'w') as f:
        f.write(head)
        for n, v in consts:
            f.write('%s\tequ\t%d\n' % (n, v))
        for lab, off in labels:
            f.write('%s\tequ\t$%06x\n' % (lab, BASE + off))
        f.write('; each part: its tiles, which are solid, their flows, the tile after each\nparttab:\n')
        for p in range(len(PARTS)):
            f.write('\tdc.l\ttiles%d,solid%d,flow%d,anim%d\n' % (p, p, p, p))
        f.write('; the waves\nwavetab:\n')
        for i in range(len(waves)):
            f.write('\tdc.l\twave%d\n' % i)
    with open(os.path.join(outdir, 'abyssalgfx.a'), 'w') as f:
        f.write(head)
        for n, v in consts:
            f.write('%s = %d\n' % (n, v))
        for lab, off in labels:
            f.write('%s = $%06x\n' % (lab, BASE + off))
        f.write('; each part: its tiles, which are solid, their flows, the tile after each\nparttab\n')
        for p in range(len(PARTS)):
            f.write('\t!32 tiles%d,solid%d,flow%d,anim%d\n' % (p, p, p, p))
        f.write('; the waves\nwavetab\n')
        for i in range(len(waves)):
            f.write('\t!32 wave%d\n' % i)
    # the sprites as a table file (docs/sprite-editor.md): 8 x 8, 16 x 16 and 32 x 32. The
    # editor takes 64, so the turned ones are thinned: every 4th of the sub's 32 headings
    # and the shrimp's 8, every 2nd of the fish's and the eel's heads; all the rest
    def keep(name):
        m = re.match(r'(sub|fish)(\d+)$', name)
        if m:
            return int(m.group(2)) % (4 if m.group(1) == 'sub' else 2) == 0
        m = re.match(r'(shrimp|head)\d_(\d)$', name)
        if m:
            return int(m.group(2)) % (4 if m.group(1) == 'shrimp' else 2) == 0
        return True
    tsprs = [t for t in sprs if keep(t[0])]
    assert len(tsprs) <= 64, len(tsprs)
    tab = bytearray([len(tsprs), 0])
    offs = []
    for name, size, pix in tsprs:
        offs.append(len(tab))
        tab += bytes([size, 0x80, 1, 0]) + bytes(4) + bytes(4) + struct.pack('<H', KEY) + words(pix)
    for i, o in enumerate(offs):
        nxt = offs[i + 1] if i + 1 < len(offs) else 0
        tab[o + 8:o + 12] = struct.pack('<I', nxt)
    with open(os.path.join(outdir, 'abyssal.spr'), 'wb') as f:
        f.write(tab)
    print('abyssalgfx.bin: %d bytes at $%06x-$%06x, %d sprites, %d waves, tiles a part: %s' %
          (len(blob), BASE, BASE + len(blob) - 1, len(sprs), len(waves), ntiles))
    print('abyssal.spr: %d sprites (%d bytes)' % (len(tsprs), len(tab)))
    if os.environ.get('ABYSSAL_REPORT'):
        report()


if __name__ == '__main__':
    main()
