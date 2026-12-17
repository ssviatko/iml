#!/usr/bin/env python3
# bspbuild.py - builds a sector level for the 3D hardware's sector renderer (docs/3d.md,
# stage 2): the sector table (SECTORS), the segs in BSP order (SEGS), a BSP tree for the
# program to walk, nearest first, and the walls for SECTORMOVE.
#
# A level is sectors, each a polygon (its corners counterclockwise: x east, y north) with
# holes in it (also counterclockwise), a floor and a ceiling height, their textures and a
# light level. Two sectors that share an edge are joined there; any other edge is a solid
# wall. Corners that touch another polygon's edge split it (a T junction is fine).
#
# Used two ways:
#   * as a module: build(level) gives the tables (bytes) and their counts, as the demos'
#     generators do (sector3d/sector3dgen.py);
#   * from the command line: bspbuild.py level.json out writes out.bin (the tables, one
#     after another) and out.i (vasm) and out.a (ACME): their offsets in out.bin and their
#     counts.
#
# The level (a dict, or the JSON file):
#   sectors: a list of
#     { "floor": z, "ceil": z, "ftex": n, "ctex": n (65535: the sky), "light": 0-255,
#       "wall": n (the texture of its solid walls and, unless "upper" and "lower" say
#       otherwise, of the steps up and down to its neighbors), "upper": n, "lower": n,
#       "outer": [[x, y], ...], "holes": [[[x, y], ...], ...] }
#   sides (optional): a list of [sector, [x1, y1], [x2, y2], { ... }]: the sector's edges
#     lying on that line get these instead: "upper", "mid", "lower" (textures; mid on a
#     joined edge is a masked middle: bars, a fence), "flags" (the seg flags), "u", "v"
#     (the texture offsets), "light" (the light change)
#   contrast (optional): the light change of walls running north and south (default 12);
#     walls running east and west get minus that, others between
#
# The tables:
#   SECTORS    16 bytes each (docs/3d.md)
#   SEGS       40 bytes each, every subsector's together. Each side of a joined edge is a
#              seg of its own, flag bit 4 (front only) set
#   NODES      20 bytes each: the partition line's point x, y and direction dx, dy (16.16),
#              then the child on its right (the front: (x - px) dy - (y - py) dx > 0) and
#              the child on its left (2 each). A child with bit 15 set is a subsector
#   SUBSECTORS 8 bytes each: the first seg, how many, the sector, (0)
#   LINES      40 bytes each, seg entries: each edge once, as SECTORMOVE wants them
#   ROOT       the tree's top: a node, or (bit 15) a subsector when there is only one

import json, math, struct, sys

NOTEX = 0xffff
EPS = 1e-7


def _key(p):
    return (round(p[0] * 65536), round(p[1] * 65536))


def _fx(v):
    return int(round(v * 65536)) & 0xffffffff


class Seg:
    __slots__ = ('a', 'b', 'front', 'back', 'up', 'mid', 'low', 'u', 'v', 'flags', 'light', 'line')

    def __init__(self, **k):
        for n in self.__slots__:
            setattr(self, n, k.get(n))

    def copy(self, **k):
        s = Seg(**{n: getattr(self, n) for n in self.__slots__})
        for n, v in k.items():
            setattr(s, n, v)
        return s


def _on_segment(p, a, b):
    # P strictly inside the segment A - B?
    dx, dy = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dy * dy
    if l2 == 0:
        return False
    cr = (p[0] - a[0]) * dy - (p[1] - a[1]) * dx
    if abs(cr) > EPS * math.sqrt(l2):
        return False
    t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2
    return EPS < t < 1 - EPS


def _side(p, a, b):
    return (p[0] - a[0]) * (b[1] - a[1]) - (p[1] - a[1]) * (b[0] - a[0])


def build(level):
    secs = level['sectors']
    contrast = level.get('contrast', 12)
    # every edge of every polygon, counterclockwise round its sector (inside on the left)
    edges = []                  # (sector, a, b, the polygon edge's start)
    for si, s in enumerate(secs):
        polys = [s['outer']] + [list(reversed(h)) for h in s.get('holes', [])]
        for poly in polys:
            for i in range(len(poly)):
                a, b = tuple(poly[i]), tuple(poly[(i + 1) % len(poly)])
                edges.append((si, a, b))
    verts = {}
    for _, a, b in edges:
        verts[_key(a)] = a
        verts[_key(b)] = b
    # split each edge at the corners lying on it
    pieces = []                 # (sector, a, b, start of the whole edge in seg direction)
    for si, a, b in edges:
        inner = [v for v in verts.values() if _on_segment(v, a, b)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        inner.sort(key=lambda v: (v[0] - a[0]) * dx + (v[1] - a[1]) * dy)
        pts = [a] + inner + [b]
        for i in range(len(pts) - 1):
            pieces.append((si, pts[i], pts[i + 1], b))
    owner = {}
    for si, a, b, _ in pieces:
        k = (_key(a), _key(b))
        if k in owner:
            raise ValueError('edge %s-%s is in two sectors the same way round' % (a, b))
        owner[k] = si
    sides = level.get('sides', [])

    def side_props(si, a, b):
        p = {}
        for sec, l1, l2, props in sides:
            if sec != si:
                continue
            l1, l2 = tuple(l1), tuple(l2)
            ok = all((_key(q) in (_key(l1), _key(l2))) or _on_segment(q, l1, l2) for q in (a, b))
            if ok:
                p.update(props)
        return p

    segs = []
    for si, a, b, estart in pieces:
        # inside is left of A -> B, so the seg runs B -> A: its front on its right
        back = owner.get((_key(b), _key(a)))
        s = secs[si]
        p = side_props(si, a, b)
        dx, dy = a[0] - b[0], a[1] - b[1]
        ln = math.hypot(dx, dy)
        lc = int(round(contrast * (abs(dy) - abs(dx)) / ln)) if ln else 0
        wall = s['wall']
        if back is None:
            up, mid, low = NOTEX, p.get('mid', wall), NOTEX
        else:
            up = p.get('upper', s.get('upper', wall))
            low = p.get('lower', s.get('lower', wall))
            mid = p.get('mid', NOTEX)
        fl = p.get('flags', 0) | 16
        if back is not None and mid != NOTEX:
            fl |= 4
        u = p.get('u', 0) + math.hypot(b[0] - estart[0], b[1] - estart[1])
        segs.append(Seg(a=b, b=a, front=si, back=NOTEX if back is None else back, up=up, mid=mid,
                        low=low, u=u, v=p.get('v', 0), flags=fl, light=p.get('light', lc), line=None))
    # the walls for collision: each edge once
    lines = []
    seen = set()
    for s in segs:
        k = frozenset((_key(s.a), _key(s.b)))
        if k in seen:
            continue
        seen.add(k)
        fl = s.flags
        if s.back != NOTEX:
            for o in segs:
                if (_key(o.a), _key(o.b)) == (_key(s.b), _key(s.a)):
                    fl |= o.flags & 8
        lines.append(s.copy(flags=fl))

    nodes = []
    subs = []
    order = []

    def convex(ss):
        for s in ss:
            for o in ss:
                if o is s:
                    continue
                if _side(o.a, s.a, s.b) < -EPS or _side(o.b, s.a, s.b) < -EPS:
                    return False
        return True

    def split(ss, p):
        a, b = p.a, p.b
        dx, dy = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dy)
        fr, bk, nsplit = [], [], 0
        for s in ss:
            c1, c2 = _side(s.a, a, b) / ln, _side(s.b, a, b) / ln
            if abs(c1) < EPS and abs(c2) < EPS:
                same = (s.b[0] - s.a[0]) * dx + (s.b[1] - s.a[1]) * dy > 0
                (fr if same else bk).append(s)
            elif c1 > -EPS and c2 > -EPS:
                fr.append(s)
            elif c1 < EPS and c2 < EPS:
                bk.append(s)
            else:
                t = c1 / (c1 - c2)
                m = (s.a[0] + (s.b[0] - s.a[0]) * t, s.a[1] + (s.b[1] - s.a[1]) * t)
                s1 = s.copy(b=m)
                s2 = s.copy(a=m, u=s.u + math.hypot(m[0] - s.a[0], m[1] - s.a[1]))
                if c1 > 0:
                    fr.append(s1)
                    bk.append(s2)
                else:
                    bk.append(s1)
                    fr.append(s2)
                nsplit += 1
        return fr, bk, nsplit

    def rec(ss):
        if convex(ss) and len({s.front for s in ss}) == 1:
            subs.append((len(order), len(ss), ss[0].front))
            order.extend(ss)
            return 0x8000 | (len(subs) - 1)
        best = None
        for p in ss:
            fr, bk, n = split(ss, p)
            if not fr or not bk:
                continue
            score = n * 8 + abs(len(fr) - len(bk))
            if best is None or score < best[0]:
                best = (score, p, fr, bk)
        if best is None:
            raise ValueError('no partition: a subsector with segs of two sectors?')
        _, p, fr, bk = best
        ni = len(nodes)
        nodes.append(None)
        r = rec(fr)
        l = rec(bk)
        nodes[ni] = (p.a, (p.b[0] - p.a[0], p.b[1] - p.a[1]), r, l)
        return ni

    root = rec(segs)

    def segbytes(s):
        return struct.pack('<IIIIHHHHHHIIBbH', _fx(s.a[0]), _fx(s.a[1]), _fx(s.b[0]), _fx(s.b[1]),
                           s.front, s.back, s.up, s.mid, s.low, 0, _fx(s.u), _fx(s.v), s.flags,
                           max(-128, min(127, s.light)), 0)

    t = {}
    t['SECTORS'] = b''.join(struct.pack('<IIHHBBH', _fx(s['floor']), _fx(s['ceil']), s['ftex'], s['ctex'],
                                        s['light'], 0, 0) for s in secs)
    t['SEGS'] = b''.join(segbytes(s) for s in order)
    t['NODES'] = b''.join(struct.pack('<IIIIHH', _fx(p[0]), _fx(p[1]), _fx(d[0]), _fx(d[1]), r, l)
                          for p, d, r, l in nodes)
    t['SUBSECTORS'] = b''.join(struct.pack('<HHHH', f, n, s, 0) for f, n, s in subs)
    t['LINES'] = b''.join(segbytes(s) for s in lines)
    counts = {'NSECTORS': len(secs), 'NSEGS': len(order), 'NNODES': len(nodes), 'NSUBSECTORS': len(subs),
              'NLINES': len(lines), 'ROOT': root}
    return t, counts


def point_sector(level, x, y):
    # the sector whose polygon (less its holes) holds the point X, Y
    def inside(poly):
        c = False
        for i in range(len(poly)):
            (x1, y1), (x2, y2) = poly[i], poly[(i + 1) % len(poly)]
            if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
                c = not c
        return c
    for i, s in enumerate(level['sectors']):
        if inside(s['outer']) and not any(inside(h) for h in s.get('holes', [])):
            return i
    return None


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit('usage: bspbuild.py level.json out')
    level = json.load(open(sys.argv[1]))
    t, counts = build(level)
    out = bytearray()
    sym = {}
    for n in ('SECTORS', 'SEGS', 'NODES', 'SUBSECTORS', 'LINES'):
        sym[n] = len(out)
        out += t[n]
    open(sys.argv[2] + '.bin', 'wb').write(out)
    sym.update(counts)
    with open(sys.argv[2] + '.i', 'w') as f:
        for k, v in sym.items():
            f.write('%-12s equ\t$%X\n' % (k, v))
    with open(sys.argv[2] + '.a', 'w') as f:
        for k, v in sym.items():
            f.write('%-12s = $%X\n' % (k, v))
    print('bspbuild: %d sectors, %d segs, %d nodes, %d subsectors, %d lines' %
          (counts['NSECTORS'], counts['NSEGS'], counts['NNODES'], counts['NSUBSECTORS'], counts['NLINES']))
