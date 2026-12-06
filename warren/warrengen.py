#!/usr/bin/env python3
# Iron Warren graphics: draws the tiles, the sprites and the font once, and writes them
# out for both versions of the game, warrengfx.i (vasm, 68000) and warrengfx.a (ACME,
# 65816), so the two show exactly the same pictures.
#
# The pictures are in the mode 6 format: a 16 bit word a pixel, $0RGB, stored low byte
# first (the way the video memory and the sprites hold it), rows top to bottom. Tiles and
# sprites are 16 x 16, except the shell, an 8 x 8 sprite. The sprites' see-through pixels
# are CLEAR ($0F0F, the transparency color the game gives the sprite hardware; a real pixel
# of that color is changed to $0F0E). The font is the machine's own character ROM
# (char_rom.h), characters 32-127: 8 rows a character, 6 pixels a row, bit 5 the leftmost.
#
# usage: warrengen.py char_rom.h outdir

import math, random, re, sys

CLEAR = 0x0f0f


def rgb(r, g, b):
    """a color from 0-1 floats to $0RGB"""
    c = lambda v: max(0, min(15, int(round(v * 15))))
    return (c(r) << 8) | (c(g) << 4) | c(b)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def shade(c, f):
    return tuple(max(0.0, min(1.0, v * f)) for v in c)


# ---- tiles -------------------------------------------------------------------------

def tile_floor(seed, specks):
    rnd = random.Random(seed)
    base = (0.16, 0.18, 0.20)
    px = []
    for y in range(16):
        for x in range(16):
            n = rnd.uniform(-0.025, 0.025)
            c = tuple(v + n for v in base)
            if x == 0 or y == 0:
                c = shade(c, 1.25)		# faint seams between the floor plates
            if x == 15 or y == 15:
                c = shade(c, 0.75)
            px.append(rgb(*c))
    for _ in range(specks):
        x, y = rnd.randrange(2, 14), rnd.randrange(2, 14)
        px[y * 16 + x] = rgb(0.10, 0.11, 0.12)
        px[y * 16 + x + 1] = rgb(0.24, 0.26, 0.28)
    return px


def tile_wall():
    base = (0.33, 0.39, 0.50)
    px = []
    for y in range(16):
        for x in range(16):
            c = mix(base, (0.45, 0.50, 0.60), (15 - y) / 30)
            if x < 2 or y < 2:
                c = (0.62, 0.68, 0.78)		# lit top and left bevel
            if x > 13 or y > 13:
                c = (0.16, 0.19, 0.27)		# shadowed bottom and right bevel
            if (x < 2 and y > 13) or (y < 2 and x > 13):
                c = (0.33, 0.37, 0.47)
            for rx, ry in ((4, 4), (11, 4), (4, 11), (11, 11)):	# rivets
                if (x, y) == (rx, ry):
                    c = (0.75, 0.80, 0.88)
                elif (x, y) == (rx + 1, ry + 1):
                    c = (0.15, 0.17, 0.22)
            px.append(rgb(*c))
    return px


def tile_crate(damaged):
    rnd = random.Random(7 if damaged else 3)
    wood = (0.62, 0.38, 0.14)
    px = []
    for y in range(16):
        for x in range(16):
            c = shade(wood, 0.9 + 0.2 * ((y // 4) % 2))	# planks
            c = shade(c, 1.0 + rnd.uniform(-0.06, 0.06))
            if y % 4 == 3:
                c = shade(wood, 0.55)
            if abs(x - y) <= 1 or abs(x - (15 - y)) <= 1:	# the cross brace
                c = (0.78, 0.52, 0.22)
            if x in (0, 15) or y in (0, 15):
                c = (0.30, 0.17, 0.06)
            if x == 1 or y == 1:
                c = shade(c, 1.15)
            px.append(rgb(*c))
    if damaged:
        for _ in range(4):			# cracks and scorch
            x, y = rnd.randrange(2, 14), rnd.randrange(2, 14)
            for _ in range(7):
                if 0 < x < 15 and 0 < y < 15:
                    px[y * 16 + x] = rgb(0.12, 0.07, 0.03)
                x += rnd.choice((-1, 0, 1))
                y += rnd.choice((0, 1))
    return px


def tile_rubble():
    px = tile_floor(11, 0)
    rnd = random.Random(12)
    for y in range(16):
        for x in range(16):
            d = math.hypot(x - 7.5, y - 7.5)
            if d < 7.5:
                t = d / 7.5
                px[y * 16 + x] = rgb(*mix((0.05, 0.05, 0.05), (0.14, 0.15, 0.16), t * t))
    for _ in range(12):
        x, y = rnd.randrange(1, 15), rnd.randrange(1, 15)
        px[y * 16 + x] = rgb(*rnd.choice(((0.45, 0.30, 0.15), (0.40, 0.44, 0.50), (0.55, 0.25, 0.10))))
    return px


def hive(frame):
    """the 32 x 32 hive, as its four 16 x 16 quarters (top left, top right, bottom left,
    bottom right)"""
    big = []
    for y in range(32):
        for x in range(32):
            dx, dy = x - 15.5, y - 15.5
            d = math.hypot(dx, dy)
            oct_ = max(abs(dx), abs(dy), (abs(dx) + abs(dy)) / 1.35)
            if oct_ > 15.0:
                c = (0.16, 0.18, 0.20)			# the floor around it
            elif oct_ > 13.5:
                c = (0.55, 0.20, 0.16) if dx + dy < 0 else (0.22, 0.06, 0.06)
            elif d > 10.5:
                ang = math.atan2(dy, dx)
                rib = (math.cos(ang * 8) > 0.6)
                c = (0.42, 0.10, 0.10) if rib else (0.30, 0.07, 0.08)
                c = shade(c, 1.2 - (dx + dy) / 60)
            elif d > 9.0:
                c = (0.70, 0.30, 0.10) if frame == 0 else (0.50, 0.15, 0.08)
            else:
                t = d / 9.0
                if frame == 0:
                    c = mix((1.0, 1.0, 0.75), (1.0, 0.45, 0.05), t)
                else:
                    c = mix((1.0, 0.70, 0.25), (0.75, 0.18, 0.04), t)
                if math.hypot(dx + 3, dy + 3) < 1.6:
                    c = (1.0, 1.0, 1.0)			# a glint
            big.append(rgb(*c))
    quads = []
    for qy in (0, 16):
        for qx in (0, 16):
            quads.append([big[(qy + y) * 32 + qx + x] for y in range(16) for x in range(16)])
    return quads


# ---- sprites (supersampled: 4 x 4 samples a pixel, a pixel shows when half are covered) --

def render(fn, size=16):
    px = []
    for y in range(size):
        for x in range(size):
            cols = []
            for sy in range(4):
                for sx in range(4):
                    c = fn(x + (sx + 0.5) / 4 - size / 2, y + (sy + 0.5) / 4 - size / 2)
                    if c is not None:
                        cols.append(c)
            if len(cols) >= 8:
                c = rgb(*(sum(c[i] for c in cols) / len(cols) for i in range(3)))
                px.append(0x0f0e if c == CLEAR else c)
            else:
                px.append(CLEAR)
    return px


def tank(direction, body, dark, light):
    th = direction * math.pi / 4		# 0 = up, then clockwise
    fx, fy = math.sin(th), -math.cos(th)	# forward
    rx, ry = math.cos(th), math.sin(th)		# right

    def f(x, y):
        u = x * rx + y * ry			# right of the middle line
        v = x * fx + y * fy			# ahead of the middle
        lit = 1.15 - (x + y) / 40		# light from the top left of the screen
        if abs(u) < 1.0 and 0 <= v < 7.6:
            return shade((0.72, 0.74, 0.70), lit)	# the gun
        if math.hypot(u, v + 0.5) < 3.2:
            if math.hypot(u, v + 0.5) > 2.4:
                return shade(dark, lit)
            return shade(light, lit)		# the turret
        if 3.9 <= abs(u) < 6.6 and abs(v) < 6.6:
            stripe = int((v + 8) * 1.4) % 2	# the treads
            return shade((0.20, 0.21, 0.20) if stripe else (0.36, 0.37, 0.34), lit)
        if abs(u) < 3.9 and abs(v) < 5.6:
            edge = abs(u) > 3.1 or abs(v) > 4.8
            return shade(dark if edge else body, lit)	# the hull
        return None
    return render(f)


def drone(frame):
    a0 = frame * math.pi / 8

    def f(x, y):
        d = math.hypot(x, y)
        if d < 2.6:
            return mix((1.0, 0.85, 1.0), (0.95, 0.30, 0.90), d / 2.6)	# the glowing eye
        if d < 3.6:
            return (0.30, 0.05, 0.35)
        ang = math.atan2(y, x) - a0
        arm = abs(math.sin(ang * 2))		# four arms
        if d < 7.4 and arm < 0.33 + 0.9 / (d + 0.5):
            return mix((0.80, 0.25, 0.95), (0.35, 0.08, 0.50), (d - 3.6) / 3.8)
        if 5.2 < d < 6.6 and arm > 0.85:
            return (0.55, 0.15, 0.65)		# the ring between the arms
        return None
    return render(f)


def explosion(frame):
    rnd = random.Random(100 + frame)
    holes = [(rnd.uniform(-7, 7), rnd.uniform(-7, 7), rnd.uniform(1.0, 2.6)) for _ in range(6 * frame)]
    radius = [3.0, 5.0, 6.6, 7.6, 7.9, 7.9][frame]

    def f(x, y):
        d = math.hypot(x, y)
        wob = 0.8 * math.sin(math.atan2(y, x) * 5 + frame)
        if d > radius + wob:
            return None
        for hx, hy, hr in holes:
            if math.hypot(x - hx, y - hy) < hr:
                return None
        t = d / (radius + 1)
        if frame < 2:
            return mix((1.0, 1.0, 0.85), (1.0, 0.75, 0.15), t)
        if frame < 4:
            return mix((1.0, 0.85, 0.30), (0.85, 0.20, 0.05), t)
        g = 0.42 - 0.08 * (frame - 4) - 0.15 * t
        return (g, g * 0.95, g * 0.9)		# smoke
    return render(f)


def shell():
    def f(x, y):
        d = math.hypot(x, y)
        if d < 1.2:
            return (1.0, 1.0, 1.0)
        if d < 2.4:
            return (1.0, 0.90, 0.30)
        return None
    return render(f, 8)


# ---- output --------------------------------------------------------------------------

def words(px):
    out = []
    for c in px:
        out += [c & 0xff, c >> 8]		# low byte first, as the video memory holds it
    return out


def font(path):
    rows = re.findall(r'\{\s*((?:0x[0-9a-fA-F]+\s*,\s*){7}0x[0-9a-fA-F]+)\s*\}', open(path).read())
    glyphs = [[int(v, 16) for v in r.split(',')] for r in rows]
    out = []
    for ch in range(32, 128):
        out += glyphs[ch]
    return out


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
    rom, outdir = sys.argv[1], sys.argv[2]
    tiles = [tile_floor(1, 0), tile_floor(2, 3), tile_wall(), tile_crate(False),
             tile_crate(True), tile_rubble()] + hive(0) + hive(1)
    sprites = [tank(d, (0.30, 0.55, 0.22), (0.14, 0.30, 0.10), (0.45, 0.75, 0.32)) for d in range(8)]
    sprites += [drone(f) for f in range(4)]
    sprites += [explosion(f) for f in range(6)]
    blocks = [("gfx_tiles", sum((words(t) for t in tiles), []), "the tiles (see the T_ numbers), 512 bytes each"),
              ("gfx_sprites", sum((words(s) for s in sprites), []), "the 16 x 16 sprites (see the S_ numbers), 512 bytes each"),
              ("gfx_shell", words(shell()), "the shell, an 8 x 8 sprite (128 bytes)"),
              ("gfx_font", font(rom), "characters 32-127, 8 rows each, bit 5 leftmost")]
    # the sprites as a sprite table file, to look at in the sprite editor (LOAD TBL):
    # the tank (8 ways), the drone (4 frames), the explosion (6), then the shell (8 x 8)
    with open(outdir + "/warren.spr", "wb") as f:
        f.write(sprtable([(16, words(s)) for s in sprites] + [(8, words(shell()))], 0x0F0F))
    head = "; made by warrengen.py: don't edit (make warren builds it again)\n"
    with open(outdir + "/warrengfx.i", "w") as f68, open(outdir + "/warrengfx.a", "w") as f816:
        f68.write(head)
        f816.write(head)
        for name, data, what in blocks:
            f68.write("\n; %s\n%s:\n" % (what, name))
            f816.write("\n; %s\n%s:\n" % (what, name))
            for i in range(0, len(data), 16):
                row = ",".join("$%02x" % b for b in data[i:i + 16])
                f68.write("\tdc.b %s\n" % row)
                f816.write("\t!byte %s\n" % row)


if __name__ == "__main__":
    main()
