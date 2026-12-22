# vinemodels.py - Vinecrown's creatures as triangle models (vinegen.py uses it): a viper, a
# creeper, a warden, a jaguar, a bat, a cave spider, a macaque, a masked guardian, a leech, a deer, a parrot, a fish and a cloud of fireflies, each a mesh whose triangles stay the same and whose vertices are
# baked for every pose (keyframes): idle, walking, the strike (wind up, the blow, the
# recovery), reeling, dying and asleep. The program picks the pose each frame by pointing
# the enemy's VERTICES at it, and turns and places the model with its MATRIX.
#
# Model space: x forward, y left, z up, the feet at z 0. Units are the level's.

import math
import numpy as np

TPU = 64                    # texels a unit
NIDLE, NWALK, NSTRIKE, NDEAD = 8, 8, 6, 6
POSES = ['idle'] * NIDLE + ['walk'] * NWALK + ['strike'] * NSTRIKE + ['hurt'] + ['dead'] * NDEAD + ['sleep']
# the poses' order: idle 0-7, walk 8-15, strike 16-21 (0-3 the wind up, 4 the blow, 5 the
# recovery), hurt 22, dead 23-28, sleep 29
IDLE0, WALK0, STRIKE0, HURT0, DEAD0, SLEEP0 = 0, 8, 16, 22, 23, 29
NPOSES = 30


def rot(yaw=0.0, pitch=0.0, roll=0.0):
    # degrees: about z, then y, then x (R = Rz Ry Rx)
    a, b, c = (math.radians(v) for v in (yaw, pitch, roll))
    rz = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1]])
    ry = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
    rx = np.array([[1, 0, 0], [0, math.cos(c), -math.sin(c)], [0, math.sin(c), math.cos(c)]])
    return rz @ ry @ rx


class Model:
    # parts on the joints of a skeleton; a pose is each joint's angles (and moves)
    def __init__(self):
        self.joints = {}        # name: (parent, offset)
        self.order = []
        self.parts = []         # (joint, verts (n, 3), tris [(a, b, c, tex, uv, dflags, base)], tag)
        self.custom = None      # a function of the pose giving extra parts' vertices (the viper)

    def joint(self, name, parent, offset):
        self.joints[name] = (parent, np.array(offset, float))
        self.order.append(name)

    def part(self, joint, verts, tris, tag=None):
        self.parts.append((joint, np.array(verts, float), tris, tag))

    def world(self, pose):
        # each joint's 4 x 4 transform for the pose
        W = {}
        ang, mv = pose.get('a', {}), pose.get('m', {})
        root = np.eye(4)
        root[:3, :3] = rot(*pose.get('root_r', (0, 0, 0)))
        root[:3, 3] = pose.get('root_t', (0, 0, 0))
        for j in self.order:
            parent, off = self.joints[j]
            T = np.eye(4)
            T[:3, :3] = rot(*ang.get(j, (0, 0, 0)))
            T[:3, 3] = off + np.array(mv.get(j, (0, 0, 0)))
            W[j] = (W[parent] if parent else root) @ T
        return W

    def verts(self, pose):
        W = self.world(pose)
        out = []
        for (j, v, _, tag) in self.parts:
            v2 = v.copy()
            if tag == 'eye' and pose.get('eyes_off'):
                v2 = v2 + np.array((-0.06, 0, 0))          # (back inside the head: dark)
            if tag == 'tongue' and not pose.get('tongue'):
                v2 = v2 * np.array((0.05, 1, 1))           # (in the mouth)
            if tag and tag in pose.get('hide', ()):
                v2 = v2 * 0.05                             # (a firefly dark: shrunk to a point)
            if tag == 'thread' and not pose.get('thread'):
                v2 = v2 * np.array((1, 1, 0)) + np.array((0, 0, 0.12))   # (drawn in)
            M = W[j]
            p = v2 @ M[:3, :3].T + M[:3, 3]
            cr = pose.get('crumble', 0)
            if cr and tag != 'nocrumble':
                p = crumble(p, cr, len(out))
            out.append(p)
        return np.concatenate(out) if out else np.zeros((0, 3))

    def tris(self):
        # all the triangles, their corners numbered through all the parts
        out, base = [], 0
        for (j, v, ts, tag) in self.parts:
            for (a, b, c, tex, uv, df, lt) in ts:
                out.append(((a + base, b + base, c + base), tex, uv, df, lt))
            base += len(v)
        return out


def crumble(p, q, seed):
    # a part of a warden falling apart: down to the ground, tumbling, scattered
    r = np.random.RandomState(1000 + seed)
    c = p.mean(axis=0)
    ang = r.uniform(-1, 1, 3) * np.array((180, 90, 120)) * q
    R = rot(*ang)
    p2 = (p - c) @ R.T
    drop = (c[2] - 0.12 - r.uniform(0, 0.1)) * min(1, q * 1.3)
    sc = np.array((r.uniform(-0.6, 0.7), r.uniform(-0.7, 0.7), 0)) * q
    p2 = p2 + c - np.array((0, 0, drop)) + sc
    low = p2[:, 2].min()
    if low < 0:
        p2[:, 2] -= low
    return p2


# ---- the primitives (each a part's vertices and triangles, in its joint's frame) ----------------

def tube(p0, p1, r0, r1, sides, tex, caps=True, df=3, twist=0.0, rough=0.0, seed=0, tw=64):
    p0, p1 = np.array(p0, float), np.array(p1, float)
    d = p1 - p0
    ln = np.linalg.norm(d)
    d = d / ln
    u = np.cross(d, (0, 0, 1)) if abs(d[2]) < 0.9 else np.cross(d, (1, 0, 0))
    u = u / np.linalg.norm(u)
    w = np.cross(d, u)
    r = np.random.RandomState(seed)
    vs, ts = [], []
    for k, (p, rad) in enumerate(((p0, r0), (p1, r1))):
        for i in range(sides):
            a = 2 * math.pi * i / sides + twist * k
            rr = rad * (1 + rough * r.uniform(-1, 1))
            vs.append(p + rr * (math.cos(a) * u + math.sin(a) * w))
    vl = ln * TPU
    for i in range(sides):
        i1 = (i + 1) % sides
        u0, u1 = tw * i / sides, tw * (i + 1) / sides
        ts.append((i, i1, sides + i1, tex, [(u0, 0), (u1, 0), (u1, vl)], df, None))
        ts.append((i, sides + i1, sides + i, tex, [(u0, 0), (u1, vl), (u0, vl)], df, None))
    if caps:
        for k, p in ((0, p0), (1, p1)):
            c = len(vs)
            vs.append(p)
            for i in range(sides):
                i1 = (i + 1) % sides
                a, b = k * sides + i, k * sides + i1
                ts.append((a, b, c, tex, [(0, 0), (6, 0), (3, 6)], df, None))
    return vs, ts


def box(c, s, tex, df=3, tw=None):
    c, s = np.array(c, float), np.array(s, float) / 2
    vs = [c + s * np.array((x, y, z)) for z in (-1, 1) for y in (-1, 1) for x in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    ts = []
    for f in faces:
        a, b, cc, d = f
        e1 = np.linalg.norm(vs[b] - vs[a]) * TPU
        e2 = np.linalg.norm(vs[d] - vs[a]) * TPU
        uv = {a: (0, 0), b: (e1, 0), cc: (e1, e2), d: (0, e2)}
        ts.append((a, b, cc, tex, [uv[a], uv[b], uv[cc]], df, None))
        ts.append((a, cc, d, tex, [uv[a], uv[cc], uv[d]], df, None))
    return vs, ts


def blob(c, rad, tex, lat=4, lon=7, df=3, rough=0.0, seed=0):
    c, rad = np.array(c, float), np.array(rad, float)
    r = np.random.RandomState(seed)
    vs = [c + rad * (0, 0, -1)]
    for i in range(1, lat):
        th = math.pi * i / lat - math.pi / 2
        for j in range(lon):
            ph = 2 * math.pi * j / lon
            k = 1 + rough * r.uniform(-1, 1)
            vs.append(c + rad * k * np.array((math.cos(th) * math.cos(ph), math.cos(th) * math.sin(ph), math.sin(th))))
    vs.append(c + rad * (0, 0, 1))
    top = len(vs) - 1
    ts = []
    sz = 2 * math.pi * rad.max() * TPU
    for j in range(lon):
        j1 = (j + 1) % lon
        u0, u1 = sz * j / lon, sz * (j + 1) / lon
        ts.append((0, 1 + j1, 1 + j, tex, [(u0, 0), (u1, 8), (u0, 8)], df, None))
        for i in range(lat - 2):
            a, b = 1 + i * lon + j, 1 + i * lon + j1
            a2, b2 = a + lon, b + lon
            v0, v1 = 8 + i * 10, 18 + i * 10
            ts.append((a, b, b2, tex, [(u0, v0), (u1, v0), (u1, v1)], df, None))
            ts.append((a, b2, a2, tex, [(u0, v0), (u1, v1), (u0, v1)], df, None))
        a, b = 1 + (lat - 2) * lon + j, 1 + (lat - 2) * lon + j1
        ts.append((a, b, top, tex, [(u0, 40), (u1, 40), (u0, 48)], df, None))
    return vs, ts


def leaf(c, along, side, tex, size=32):
    # a two-sided see-through quad: a leaf
    c, along, side = (np.array(v, float) for v in (c, along, side))
    vs = [c - side / 2, c + side / 2, c + side / 2 + along, c - side / 2 + along]
    s = size - 0.5
    ts = [(0, 1, 2, tex, [(0.5, s), (s, s), (s, 0.5)], 3 | 4, 255),
          (0, 2, 3, tex, [(0.5, s), (s, 0.5), (0.5, 0.5)], 3 | 4, 255)]
    return vs, ts


# ---- the viper: a tube along a curve that slithers ------------------------------------------------

VNR, VSIDES, VLEN = 12, 6, 1.15


def viper_curve(pose):
    ph, amp = pose.get('ph', 0.0), pose.get('amp', 0.08)
    rear, lunge, back = pose.get('rear', 0.15), pose.get('lunge', 0.0), pose.get('back', 0.0)
    pts, rads = [], []
    for i in range(VNR):
        s = i / (VNR - 1)
        r = 0.09 * (1 - 0.85 * s ** 1.6) + 0.025 * math.sin(math.pi * min(1, s * 1.4))
        x = 0.42 - VLEN * s + lunge * (1 - s) ** 2 - back * math.exp(-s * 6)
        y = amp * math.sin(ph - 2 * math.pi * 1.25 * s) * min(1.0, 0.25 + s * 2.5)
        z = r + rear * max(0, (0.38 - s) / 0.38) ** 1.7
        pts.append((x, y, z))
        rads.append(r)
    return np.array(pts), rads


def viper_frames(pts):
    out = []
    for i in range(len(pts)):
        a, b = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
        t = a - b                               # (toward the head)
        t = t / np.linalg.norm(t)
        side = np.cross((0, 0, 1), t)
        if np.linalg.norm(side) < 1e-6:
            side = np.array((0, 1, 0))
        side = side / np.linalg.norm(side)
        up = np.cross(t, side)
        out.append((t, side, up))
    return out


def viper_parts(pose):
    # the body's rings, then the head (a tapered wedge), the eyes and the tongue
    pts, rads = viper_curve(pose)
    fr = viper_frames(pts)
    vs = []
    for i in range(VNR):
        t, side, up = fr[i]
        for k in range(VSIDES):
            a = 2 * math.pi * k / VSIDES
            vs.append(pts[i] + rads[i] * (math.cos(a) * side + math.sin(a) * up * 0.85))
    vs.append(pts[-1] - fr[-1][0] * 0.04)       # the tail's tip
    t, side, up = fr[0]
    nod = pose.get('nod', 0.0)                  # the head tips down (toward the ground)
    fwd = t * math.cos(nod) - up * math.sin(nod)
    up2 = up * math.cos(nod) + t * math.sin(nod)
    h0 = pts[0]
    head = []
    for (f, w, hgt) in ((-0.02, 0.085, 0.065), (0.09, 0.105, 0.072), (0.21, 0.05, 0.036)):
        for (sy, sz) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            head.append(h0 + fwd * f + side * w * sy + up2 * (hgt * sz + 0.01))
    vs += head
    eyes = []
    for sy in (-1, 1):
        c = h0 + fwd * 0.08 + side * 0.088 * sy + up2 * 0.07
        for (dx, dy, dz) in ((-0.025, 0, 0), (0.025, 0, 0), (0, 0.014 * sy, 0.02)):
            eyes.append(c + fwd * dx + side * dy + up2 * dz)
    vs += eyes
    tl = 0.13 if pose.get('tongue') else 0.0
    tip = h0 + fwd * (0.21 + tl) + up2 * 0.0
    vs += [h0 + fwd * 0.19 - side * 0.01, h0 + fwd * 0.19 + side * 0.01, tip - side * 0.025, tip + side * 0.025]
    return np.array(vs)


def viper_tris():
    ts = []
    for i in range(VNR - 1):
        vl0, vl1 = i * 0.1 * TPU, (i + 1) * 0.1 * TPU
        for k in range(VSIDES):
            k1 = (k + 1) % VSIDES
            a, b = i * VSIDES + k, i * VSIDES + k1
            a2, b2 = a + VSIDES, b + VSIDES
            u0, u1 = 64 * k / VSIDES, 64 * (k + 1) / VSIDES
            ts.append((a, b, b2, 'T_SCALES', [(u0, vl0), (u1, vl0), (u1, vl1)], 3, None))
            ts.append((a, b2, a2, 'T_SCALES', [(u0, vl0), (u1, vl1), (u0, vl1)], 3, None))
    tip = VNR * VSIDES
    last = (VNR - 1) * VSIDES
    for k in range(VSIDES):
        ts.append((last + k, last + (k + 1) % VSIDES, tip, 'T_SCALES', [(0, 0), (8, 0), (4, 8)], 3, None))
    h = tip + 1
    rings = [h, h + 4, h + 8]
    for r in range(2):
        for k in range(4):
            a, b = rings[r] + k, rings[r] + (k + 1) % 4
            a2, b2 = rings[r + 1] + k, rings[r + 1] + (k + 1) % 4
            ts.append((a, b, b2, 'T_SCALES', [(0, 0), (12, 0), (12, 10)], 3, None))
            ts.append((a, b2, a2, 'T_SCALES', [(0, 0), (12, 10), (0, 10)], 3, None))
    for (r, d) in ((rings[0], 1), (rings[2], 0)):
        ts.append((r, r + 1, r + 2, 'T_SCALES', [(0, 0), (8, 0), (8, 8)], 3, None))
        ts.append((r, r + 2, r + 3, 'T_SCALES', [(0, 0), (8, 8), (0, 8)], 3, None))
    e = h + 12
    for k in range(2):
        ts.append((e + 3 * k, e + 3 * k + 1, e + 3 * k + 2, 'T_GLOWY', [(1, 1), (6, 1), (3, 6)], 3 | 64, 255))
    tg = e + 6
    ts.append((tg, tg + 1, tg + 3, 'T_TONGUE', [(1, 1), (6, 1), (6, 6)], 3 | 64, 255))
    ts.append((tg, tg + 3, tg + 2, 'T_TONGUE', [(1, 1), (6, 6), (1, 6)], 3 | 64, 255))
    return ts


def viper_pose(kind, i):
    if kind == 'idle':
        ph = 2 * math.pi * i / NIDLE
        return dict(ph=ph * 0.5, amp=0.07 + 0.01 * math.sin(ph), rear=0.26 + 0.03 * math.sin(ph),
                    nod=0.1, tongue=i in (2, 3, 6))
    if kind == 'walk':
        return dict(ph=2 * math.pi * i / NWALK, amp=0.16, rear=0.13, nod=0.15)
    if kind == 'strike':
        if i < 4:
            q = (i + 1) / 4
            return dict(ph=0.3, amp=0.1 + 0.05 * q, rear=0.26 + 0.22 * q, back=0.16 * q, nod=-0.2 * q,
                        tongue=i == 3)
        if i == 4:
            return dict(ph=0.3, amp=0.05, rear=0.08, lunge=0.42, nod=0.35, tongue=True)
        return dict(ph=0.3, amp=0.08, rear=0.2, lunge=0.15, nod=0.1)
    if kind == 'hurt':
        return dict(ph=1.2, amp=0.22, rear=0.05, back=0.12, nod=-0.4)
    if kind == 'dead':
        q = (i + 1) / NDEAD
        return dict(ph=1.2 + 2 * q, amp=0.22 - 0.08 * q, rear=0.05 * (1 - q), nod=0.5 * q, tongue=q > 0.5)
    return dict(ph=0.0, amp=0.12, rear=0.0, nod=0.4)        # asleep: flat


def build_viper():
    tris = [((a, b, c), t, uv, df, lt) for (a, b, c, t, uv, df, lt) in viper_tris()]
    poses = [viper_parts(viper_pose(k, i)) for (k, i) in pose_list()]
    return poses, tris


# ---- the creeper: a shambling man of vines -----------------------------------------------------

def build_creeper_rig():
    m = Model()
    m.joint('pelvis', None, (0, 0, 0.84))
    m.joint('spine', 'pelvis', (0, 0, 0.04))
    m.joint('neck', 'spine', (0.03, 0, 0.47))
    m.joint('head', 'neck', (0, 0, 0.05))
    for s, n in ((1, 'L'), (-1, 'R')):
        m.joint('sh' + n, 'spine', (0, 0.2 * s, 0.42))
        m.joint('el' + n, 'sh' + n, (0, 0, -0.32))
        m.joint('hip' + n, 'pelvis', (0, 0.1 * s, 0))
        m.joint('kn' + n, 'hip' + n, (0, 0, -0.41))
    V, B, L = 'T_VINEBODY', 'T_LEAFY', 'T_LEAF'
    m.part('pelvis', *tube((0, 0, -0.08), (0, 0, 0.08), 0.14, 0.15, 6, V, seed=1, rough=0.1))
    m.part('spine', *tube((0, 0, 0), (0.02, 0, 0.47), 0.15, 0.21, 7, V, twist=0.6, seed=2, rough=0.12))
    m.part('spine', *blob((-0.04, 0, 0.36), (0.13, 0.2, 0.12), B, lat=3, lon=6, rough=0.2, seed=6))   # (a hump of leaves)
    m.part('spine', *tube((0.06, 0.05, 0.05), (0.1, -0.08, 0.42), 0.035, 0.03, 3, V, seed=3))   # (vines round it)
    m.part('spine', *tube((-0.05, -0.1, 0.0), (-0.09, 0.09, 0.4), 0.03, 0.025, 3, V, seed=4))
    m.part('head', *blob((0.02, 0, 0.11), (0.14, 0.13, 0.15), B, lat=4, lon=7, rough=0.15, seed=5))
    m.part('head', *box((0.14, 0, 0.05), (0.03, 0.09, 0.025), 'T_STONEDARK'))      # (its mouth)
    for s in (1, -1):
        ev, et = box((0.125, 0.045 * s, 0.13), (0.03, 0.035, 0.025), 'T_GLOWG', df=3 | 64)
        m.part('head', ev, [(a, b, c, t, uv, df, 255) for (a, b, c, t, uv, df, _) in et], 'eye')
    for k, (ly, lz) in enumerate(((0.14, 0.14), (-0.15, 0.1), (0.03, 0.2), (-0.05, 0.17))):
        m.part('head', *leaf((-0.02, 0.02 * k - 0.03, 0.22), (-0.06, ly, lz), (0.15, 0, 0), L))
    for s, n in ((1, 'L'), (-1, 'R')):
        m.part('sh' + n, *tube((0, 0, 0.03), (0, 0, -0.32), 0.075, 0.06, 5, V, seed=10 + s, rough=0.12))
        m.part('sh' + n, *leaf((0, 0.04 * s, 0.04), (-0.02, 0.17 * s, 0.12), (0.16, 0, 0), L))
        m.part('sh' + n, *leaf((0.02, 0.06 * s, -0.15), (0.03, 0.15 * s, -0.05), (0.12, 0, 0.05), L))
        m.part('el' + n, *tube((0, 0, 0), (0, 0, -0.31), 0.06, 0.04, 5, V, seed=12 + s))
        for k in (-1, 0, 1):        # the claws: thin tendrils
            m.part('el' + n, *tube((0, 0, -0.29), (0.07, 0.04 * k, -0.45), 0.02, 0.005, 3, V, caps=False))
        m.part('hip' + n, *tube((0, 0, 0.02), (0, 0, -0.41), 0.085, 0.065, 5, V, seed=14 + s, rough=0.12))
        m.part('kn' + n, *tube((0, 0, 0), (0, 0, -0.41), 0.065, 0.045, 5, V, seed=16 + s))
        m.part('kn' + n, *tube((-0.03, 0, -0.41), (0.13, 0.02 * s, -0.42), 0.035, 0.012, 4, V, caps=False))
    return m


def creeper_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    if kind == 'idle':
        ph = 2 * math.pi * i / NIDLE
        a['spine'] = (0, 10 + 3 * math.sin(ph), 2 * math.sin(ph))
        a['head'] = (25 * math.sin(ph * 0.5), -5 + 4 * math.sin(ph), 8 * math.sin(ph))
        for s, n in ((1, 'L'), (-1, 'R')):
            a['sh' + n] = (0, -15 + 5 * math.sin(ph + s), 8 * s)
            a['el' + n] = (0, -15, 0)
            a['hip' + n] = (0, -3, 2 * s)
            a['kn' + n] = (0, 6, 0)
        p['m']['pelvis'] = (0, 0, -0.02 + 0.01 * math.sin(ph))
    elif kind == 'walk':
        ph = 2 * math.pi * i / NWALK
        sw = math.sin(ph)
        a['spine'] = (8 * sw, 14, 6 * sw)
        a['head'] = (-6 * sw, -14, -8 * sw)
        a['hipL'] = (0, -28 * sw, 0)
        a['hipR'] = (0, 28 * sw, 0)
        a['knL'] = (0, 10 + 30 * max(0, math.cos(ph)), 0)
        a['knR'] = (0, 10 + 30 * max(0, -math.cos(ph)), 0)
        a['shL'] = (-10, -75 + 10 * sw, 10)
        a['shR'] = (10, -75 - 10 * sw, -10)
        a['elL'] = (0, -20 - 8 * sw, 0)
        a['elR'] = (0, -20 + 8 * sw, 0)
        p['m']['pelvis'] = (0, 0.02 * sw, -0.03 + 0.025 * abs(math.cos(ph)))
    elif kind == 'strike':
        if i < 4:
            q = (i + 1) / 4
            a['spine'] = (0, 10 - 22 * q, 0)
            a['head'] = (0, -10 - 10 * q, 0)
            for s, n in ((1, 'L'), (-1, 'R')):
                a['sh' + n] = (0, -60 - 100 * q, 20 * s * q)
                a['el' + n] = (0, -30 * q, 0)
                a['hip' + n] = (0, 10 * q * s, 0)
                a['kn' + n] = (0, 10 * q, 0)
        elif i == 4:
            a['spine'] = (0, 38, 0)
            a['head'] = (0, -25, 0)
            for s, n in ((1, 'L'), (-1, 'R')):
                a['sh' + n] = (0, -55, -10 * s)
                a['el' + n] = (0, -10, 0)
                a['hip' + n] = (0, -25 if s > 0 else 10, 0)
                a['kn' + n] = (0, 25, 0)
            p['m']['pelvis'] = (0.08, 0, -0.06)
        else:
            a['spine'] = (0, 22, 0)
            for s, n in ((1, 'L'), (-1, 'R')):
                a['sh' + n] = (0, -40, 0)
                a['el' + n] = (0, -20, 0)
                a['kn' + n] = (0, 12, 0)
    elif kind == 'hurt':
        a['spine'] = (12, -24, 8)
        a['head'] = (15, -30, 15)
        for s, n in ((1, 'L'), (-1, 'R')):
            a['sh' + n] = (0, -35, 45 * s)
            a['el' + n] = (0, -35, 0)
            a['kn' + n] = (0, 18, 0)
    elif kind == 'dead':
        q = (i + 1) / NDEAD
        a['spine'] = (0, 25 * q, 10 * q)
        a['head'] = (20 * q, 30 * q, 20 * q)
        for s, n in ((1, 'L'), (-1, 'R')):
            a['sh' + n] = (0, -20 - 60 * q, 25 * s * q)
            a['el' + n] = (0, -20 * q, 0)
            a['hip' + n] = (0, -40 * q, 5 * s * q)
            a['kn' + n] = (0, 90 * q, 0)
        p['m']['pelvis'] = (0, 0, -0.35 * q)
        p['root_r'] = (0, 82 * q ** 1.4, 0)
        p['root_t'] = (-0.1 * q, 0, 0.05 * q)
    else:   # asleep: slumped, the head down
        a['spine'] = (0, 30, 0)
        a['head'] = (0, 35, 0)
        for s, n in ((1, 'L'), (-1, 'R')):
            a['sh' + n] = (0, -5, 5 * s)
            a['kn' + n] = (0, 25, 0)
            a['hip' + n] = (0, -15, 0)
        p['m']['pelvis'] = (0, 0, -0.06)
        p['eyes_off'] = True
    return p


# ---- the warden: a guardian of carved stone ----------------------------------------------------

def build_warden_rig():
    m = Model()
    m.joint('pelvis', None, (0, 0, 1.0))
    m.joint('spine', 'pelvis', (0, 0, 0.1))
    m.joint('head', 'spine', (0, 0, 0.74))
    for s, n in ((1, 'L'), (-1, 'R')):
        m.joint('sh' + n, 'spine', (0, 0.43 * s, 0.6))
        m.joint('el' + n, 'sh' + n, (0, 0, -0.45))
        m.joint('hip' + n, 'pelvis', (0, 0.17 * s, -0.02))
        m.joint('kn' + n, 'hip' + n, (0, 0, -0.49))
    S, D = 'T_STONEBODY', 'T_STONEDARK'
    m.part('pelvis', *box((0, 0, -0.02), (0.36, 0.5, 0.2), D))
    m.part('spine', *box((0, 0, 0.18), (0.36, 0.52, 0.32), S))
    m.part('spine', *box((0.01, 0, 0.5), (0.46, 0.74, 0.36), S))
    m.part('spine', *box((0.21, 0, 0.42), (0.06, 0.3, 0.2), D))            # (a carved plate)
    m.part('head', *box((0.03, 0, 0.15), (0.32, 0.3, 0.28), S))
    m.part('head', *box((0.04, 0, 0.32), (0.22, 0.2, 0.06), D))
    for s in (1, -1):
        ev, et = box((0.19, 0.07 * s, 0.17), (0.02, 0.09, 0.045), 'T_GLOWC', df=3 | 64)
        m.part('head', ev, [(a, b, c, t, uv, df, 255) for (a, b, c, t, uv, df, _) in et], 'eye')
    for s, n in ((1, 'L'), (-1, 'R')):
        m.part('sh' + n, *box((0, 0.02 * s, 0.06), (0.32, 0.3, 0.2), D))
        m.part('sh' + n, *box((0, 0, -0.22), (0.2, 0.2, 0.42), S))
        m.part('el' + n, *box((0, 0, -0.2), (0.18, 0.18, 0.38), S))
        m.part('el' + n, *box((0.02, 0, -0.47), (0.27, 0.27, 0.24), D))
        m.part('hip' + n, *box((0, 0, -0.24), (0.24, 0.24, 0.48), S))
        m.part('kn' + n, *box((0, 0, -0.22), (0.22, 0.22, 0.42), S))
        m.part('kn' + n, *box((0.06, 0, -0.46), (0.36, 0.27, 0.1), D))
    return m


def warden_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    if kind == 'idle':
        ph = 2 * math.pi * i / NIDLE
        a['spine'] = (3 * math.sin(ph * 0.5), 3, 1.5 * math.sin(ph))
        a['head'] = (22 * math.sin(ph * 0.5), 4 * math.sin(ph), 0)
        for s, n in ((1, 'L'), (-1, 'R')):
            a['sh' + n] = (0, -6 + 3 * math.sin(ph), 6 * s)
            a['el' + n] = (0, -12, 0)
        p['m']['pelvis'] = (0, 0, 0.01 * math.sin(ph))
    elif kind == 'walk':
        ph = 2 * math.pi * i / NWALK
        sw = math.sin(ph)
        a['spine'] = (6 * sw, 6, 4 * sw)
        a['head'] = (-5 * sw, 0, -3 * sw)
        a['hipL'] = (0, -20 * sw, 0)
        a['hipR'] = (0, 20 * sw, 0)
        a['knL'] = (0, 6 + 25 * max(0, math.cos(ph)), 0)
        a['knR'] = (0, 6 + 25 * max(0, -math.cos(ph)), 0)
        a['shL'] = (0, 18 * sw, 8)
        a['shR'] = (0, -18 * sw, -8)
        a['elL'] = (0, -15 + 8 * sw, 0)
        a['elR'] = (0, -15 - 8 * sw, 0)
        p['m']['pelvis'] = (0, 0, -0.03 + 0.04 * abs(math.cos(ph)))
    elif kind == 'strike':
        if i < 4:
            q = (i + 1) / 4
            a['spine'] = (0, -12 * q, 0)
            a['head'] = (0, -10 * q, 0)
            for s, n in ((1, 'L'), (-1, 'R')):
                a['sh' + n] = (0, -40 - 125 * q, -8 * s * q)
                a['el' + n] = (0, -25 * q, 0)
                a['kn' + n] = (0, 8 * q, 0)
        elif i == 4:
            a['spine'] = (0, 32, 0)
            a['head'] = (0, -15, 0)
            for s, n in ((1, 'L'), (-1, 'R')):
                a['sh' + n] = (0, -75, -6 * s)
                a['el' + n] = (0, -5, 0)
                a['hip' + n] = (0, -20, 0)
                a['kn' + n] = (0, 35, 0)
            p['m']['pelvis'] = (0.06, 0, -0.14)
        else:
            a['spine'] = (0, 16, 0)
            for s, n in ((1, 'L'), (-1, 'R')):
                a['sh' + n] = (0, -40, 0)
                a['el' + n] = (0, -15, 0)
                a['hip' + n] = (0, -10, 0)
                a['kn' + n] = (0, 15, 0)
            p['m']['pelvis'] = (0, 0, -0.06)
    elif kind == 'hurt':
        a['spine'] = (10, -16, 6)
        a['head'] = (12, -22, 8)
        for s, n in ((1, 'L'), (-1, 'R')):
            a['sh' + n] = (0, -20, 25 * s)
            a['kn' + n] = (0, 10, 0)
    elif kind == 'dead':
        q = (i + 1) / NDEAD
        a['spine'] = (0, -16, 6)
        a['head'] = (12, -22, 8)
        for s, n in ((1, 'L'), (-1, 'R')):
            a['sh' + n] = (0, -20, 25 * s)
        p['crumble'] = q
        p['eyes_off'] = True
    else:   # asleep: still, the head bowed, the eyes dark
        a['spine'] = (0, 8, 0)
        a['head'] = (0, 28, 0)
        for s, n in ((1, 'L'), (-1, 'R')):
            a['sh' + n] = (0, 0, 3 * s)
            a['el' + n] = (0, -5, 0)
            a['kn' + n] = (0, 8, 0)
            a['hip' + n] = (0, -4, 0)
        p['m']['pelvis'] = (0, 0, -0.02)
        p['eyes_off'] = True
    return p



# ---- stage 3b: the jaguar (a pouncer), a bat (a flier), a cave spider (a lurker), a macaque
# (a thief), a masked guardian (a thrower) and a leech (a clinger) -------------------------------

SIDES = ((1, 'L'), (-1, 'R'))


def glowbox(c, s, tex):
    # a glowing part (eyes): its own full light
    ev, et = box(c, s, tex, df=3 | 64)
    return ev, [(a, b, cc, t, uv, df, 255) for (a, b, cc, t, uv, df, _) in et]


def build_jaguar_rig():
    m = Model()
    m.joint('body', None, (0, 0, 0.52))
    m.joint('chest', 'body', (0.3, 0, 0.02))
    m.joint('neck', 'chest', (0.12, 0, 0.08))
    m.joint('head', 'neck', (0.13, 0, 0.06))
    m.joint('tail1', 'body', (-0.42, 0, 0.02))
    m.joint('tail2', 'tail1', (-0.3, 0, -0.04))
    for s, n in SIDES:
        m.joint('sh' + n, 'chest', (0.03, 0.1 * s, -0.05))
        m.joint('el' + n, 'sh' + n, (0, 0, -0.24))
        m.joint('hip' + n, 'body', (-0.34, 0.1 * s, -0.02))
        m.joint('kn' + n, 'hip' + n, (0.03, 0, -0.24))
    J, D = 'T_JAGUAR', 'T_STONEDARK'
    m.part('body', *tube((-0.44, 0, 0), (0.32, 0, 0.03), 0.15, 0.165, 8, J, seed=31))
    m.part('body', *blob((-0.05, 0, -0.04), (0.3, 0.13, 0.12), J, lat=4, lon=8, seed=32))
    m.part('chest', *blob((0.03, 0, 0.0), (0.17, 0.15, 0.18), J, lat=4, lon=8, seed=33))
    m.part('neck', *tube((-0.02, 0, 0), (0.13, 0, 0.06), 0.11, 0.09, 6, J, seed=34))
    m.part('head', *blob((0.03, 0, 0.01), (0.13, 0.115, 0.1), J, lat=4, lon=8, seed=35))
    m.part('head', *box((0.15, 0, -0.03), (0.1, 0.1, 0.08), J))                   # (the muzzle)
    m.part('head', *box((0.205, 0, -0.005), (0.02, 0.05, 0.03), D))               # (the nose)
    for s in (1, -1):
        m.part('head', *tube((-0.01, 0.06 * s, 0.07), (-0.02, 0.085 * s, 0.13), 0.035, 0.006, 4, J, caps=False))
        m.part('head', *glowbox((0.115, 0.05 * s, 0.04), (0.02, 0.035, 0.022), 'T_GLOWY'), 'eye')
    m.part('tail1', *tube((0, 0, 0), (-0.3, 0, -0.04), 0.05, 0.04, 5, J, seed=36))
    m.part('tail2', *tube((0, 0, 0), (-0.3, 0, -0.06), 0.04, 0.025, 5, J, seed=37))
    for s, n in SIDES:
        m.part('sh' + n, *tube((0, 0, 0.04), (0, 0, -0.24), 0.07, 0.05, 6, J, seed=38))
        m.part('el' + n, *tube((0, 0, 0), (0, 0, -0.23), 0.048, 0.042, 5, J, seed=39))
        m.part('el' + n, *blob((0.03, 0, -0.245), (0.065, 0.048, 0.03), J, lat=3, lon=6))
        m.part('hip' + n, *tube((0, 0, 0.03), (0.03, 0, -0.24), 0.09, 0.06, 6, J, seed=40))
        m.part('kn' + n, *tube((0, 0, 0), (-0.05, 0, -0.22), 0.05, 0.04, 5, J, seed=41))
        m.part('kn' + n, *blob((-0.02, 0, -0.245), (0.065, 0.048, 0.03), J, lat=3, lon=6))
    return m


def jaguar_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    a['tail1'] = (0, -25, 0)
    a['tail2'] = (0, 30, 0)
    if kind == 'idle':
        ph = 2 * math.pi * i / NIDLE
        a['chest'] = (0, 2 * math.sin(ph), 0)
        a['head'] = (20 * math.sin(ph * 0.5), 4 * math.sin(ph), 0)
        a['tail1'] = (25 * math.sin(ph), -20, 0)
        a['tail2'] = (25 * math.sin(ph - 1), 35, 0)
        p['m']['body'] = (0, 0, 0.008 * math.sin(ph))
    elif kind == 'walk':
        ph = 2 * math.pi * i / NWALK
        sw, cw = math.sin(ph), math.cos(ph)
        for n, k in (('L', 1), ('R', -1)):
            a['sh' + n] = (0, -26 * sw * k, 0)
            a['el' + n] = (0, 35 * max(0, cw * k), 0)
            a['hip' + n] = (0, 26 * sw * k, 0)
            a['kn' + n] = (0, -10 + 30 * max(0, -cw * k), 0)
        a['chest'] = (4 * sw, 0, 0)
        a['head'] = (-4 * sw, 3 * cw, 0)
        a['tail1'] = (20 * sw, -20, 0)
        a['tail2'] = (20 * math.sin(ph - 1), 30, 0)
        p['m']['body'] = (0, 0, 0.015 * abs(cw))
    elif kind == 'strike':
        if i < 4:       # crouching, gathering to leap
            q = (i + 1) / 4
            p['m']['body'] = (-0.04 * q, 0, -0.13 * q)
            a['chest'] = (0, 6 * q, 0)
            a['neck'] = (0, 14 * q, 0)
            a['head'] = (0, -18 * q, 0)
            for s, n in SIDES:
                a['sh' + n] = (0, -22 * q, 0)
                a['el' + n] = (0, 45 * q, 0)
                a['hip' + n] = (0, -30 * q, 0)
                a['kn' + n] = (0, 40 * q, 0)
            a['tail1'] = (10 * math.sin(i * 2.1), -10 + 15 * q, 0)
        elif i == 4:    # the leap: stretched out
            p['root_r'] = (0, -12, 0)
            p['m']['body'] = (0, 0, 0.04)
            for s, n in SIDES:
                a['sh' + n] = (0, -75, 0)
                a['el' + n] = (0, -15, 0)
                a['hip' + n] = (0, 65, 0)
                a['kn' + n] = (0, 10, 0)
            a['neck'] = (0, -10, 0)
            a['head'] = (0, 10, 0)
            a['tail1'] = (0, -5, 0)
            a['tail2'] = (0, 5, 0)
        else:           # landing
            p['m']['body'] = (0, 0, -0.07)
            for s, n in SIDES:
                a['sh' + n] = (0, -30, 0)
                a['el' + n] = (0, 30, 0)
                a['hip' + n] = (0, -15, 0)
                a['kn' + n] = (0, 30, 0)
    elif kind == 'hurt':
        a['chest'] = (12, 0, 10)
        a['head'] = (25, -15, 15)
        p['m']['body'] = (-0.04, 0, -0.04)
        for s, n in SIDES:
            a['el' + n] = (0, 20, 0)
            a['kn' + n] = (0, 20, 0)
    elif kind == 'dead':
        q = (i + 1) / NDEAD
        p['root_r'] = (0, 0, 88 * q ** 1.3)
        p['root_t'] = (0, 0.3 * q, 0.16 * q)
        for s, n in SIDES:
            a['sh' + n] = (0, -20 * q, 0)
            a['el' + n] = (0, 30 * q, 0)
            a['hip' + n] = (0, 15 * q, 0)
            a['kn' + n] = (0, 20 * q, 0)
        a['head'] = (0, 20 * q, 25 * q)
        a['tail1'] = (0, 0, 0)
        p['eyes_off'] = q > 0.8
    else:   # asleep: lying down, the head on its paws
        p['m']['body'] = (0, 0, -0.32)
        for s, n in SIDES:
            a['sh' + n] = (0, -80, 0)
            a['el' + n] = (0, 0, 0)
            a['hip' + n] = (0, -70, 0)
            a['kn' + n] = (0, 125, 0)
        a['neck'] = (0, 25, 0)
        a['head'] = (0, -10, 0)
        a['tail1'] = (60, -5, 0)
        a['tail2'] = (60, 0, 0)
        p['eyes_off'] = True
    return p


def build_bat_rig():
    m = Model()
    m.joint('body', None, (0, 0, 0.2))
    m.joint('head', 'body', (0.08, 0, 0.02))
    for s, n in SIDES:
        m.joint('w' + n, 'body', (0.0, 0.055 * s, 0.025))
        m.joint('t' + n, 'w' + n, (0.0, 0.2 * s, 0.0))
    F, W = 'T_BATFUR', 'T_BATWING'
    m.part('body', *blob((0, 0, 0), (0.095, 0.065, 0.07), F, lat=4, lon=7, rough=0.1, seed=50))
    m.part('body', *tube((-0.08, 0.02, -0.04), (-0.12, 0.03, -0.09), 0.012, 0.006, 3, F, caps=False))
    m.part('body', *tube((-0.08, -0.02, -0.04), (-0.12, -0.03, -0.09), 0.012, 0.006, 3, F, caps=False))
    m.part('head', *blob((0.03, 0, 0.0), (0.05, 0.045, 0.045), F, lat=4, lon=6, seed=51))
    m.part('head', *box((0.08, 0, -0.012), (0.03, 0.03, 0.025), 'T_STONEDARK'))
    for s in (1, -1):
        m.part('head', *tube((0.01, 0.025 * s, 0.03), (-0.005, 0.045 * s, 0.1), 0.018, 0.003, 3, F, caps=False))
        m.part('head', *glowbox((0.07, 0.02 * s, 0.012), (0.012, 0.015, 0.012), 'T_GLOWR'), 'eye')

    def membrane(pts, s):
        # a flat wing piece: a fan of see-through triangles from its first corner
        vs = [np.array((x, y * s, z)) for (x, y, z) in pts]
        ts = [(0, k, k + 1, W, [(2, 2), (30, 4), (16, 30)], 3 | 4, None) for k in range(1, len(vs) - 1)]
        return vs, ts
    for s, n in SIDES:
        m.part('w' + n, *membrane([(0.03, 0, 0), (0.04, 0.2, 0), (-0.06, 0.2, -0.01), (-0.11, 0.08, -0.01),
                                   (-0.07, 0, 0)], s))
        m.part('w' + n, *tube((0.03, 0, 0), (0.04, 0.2 * s, 0), 0.01, 0.008, 3, F, caps=False))
        m.part('t' + n, *membrane([(0.04, 0, 0), (0.0, 0.22, 0.01), (-0.07, 0.15, 0), (-0.06, 0, -0.01)], s))
        m.part('t' + n, *tube((0.04, 0, 0), (0.0, 0.22 * s, 0.01), 0.008, 0.004, 3, F, caps=False))
    return m


def bat_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}

    def flap(ph, amp=55, lift=10):
        c = amp * math.sin(ph) + lift
        a['wL'] = (0, 0, c)
        a['wR'] = (0, 0, -c)
        a['tL'] = (0, 0, 0.5 * amp * math.sin(ph - 0.7))
        a['tR'] = (0, 0, -0.5 * amp * math.sin(ph - 0.7))
        p['m']['body'] = (0, 0, -0.025 * math.sin(ph))
    if kind in ('idle', 'walk'):
        n = NIDLE if kind == 'idle' else NWALK
        flap(2 * math.pi * i / n, 50 if kind == 'idle' else 62)
        a['head'] = (8 * math.sin(2 * math.pi * i / n), 0, 0)
    elif kind == 'strike':
        if i < 4:
            q = (i + 1) / 4
            a['wL'] = (-25 * q, 0, 70 * q)
            a['wR'] = (25 * q, 0, -70 * q)
            a['tL'] = (0, 0, 30 * q)
            a['tR'] = (0, 0, -30 * q)
            a['head'] = (0, -25 * q, 0)
            p['m']['body'] = (-0.04 * q, 0, 0.03 * q)
        elif i == 4:
            a['wL'] = (20, 0, -45)
            a['wR'] = (-20, 0, 45)
            a['head'] = (0, 15, 0)
            p['m']['body'] = (0.12, 0, -0.03)
        else:
            flap(1.0)
    elif kind == 'hurt':
        flap(-1.2, 30)
        p['root_r'] = (20, 0, 35)
    elif kind == 'dead':
        q = (i + 1) / NDEAD
        a['wL'] = (70 * q, 0, -20 * q)
        a['wR'] = (-70 * q, 0, 20 * q)
        a['tL'] = (0, 0, -60 * q)
        a['tR'] = (0, 0, 60 * q)
        p['root_r'] = (0, 0, 160 * q)
        p['root_t'] = (0, 0, 0.3 * q)
        p['eyes_off'] = q > 0.5
    else:   # roosting: hanging head down, the wings wrapped round it
        a['wL'] = (75, 0, -30)
        a['wR'] = (-75, 0, 30)
        a['tL'] = (0, 0, -70)
        a['tR'] = (0, 0, 70)
        p['root_r'] = (0, 0, 180)
        p['root_t'] = (0, 0, 0.4)
        p['eyes_off'] = True
    return p


SPLEGX = (0.13, 0.06, -0.01, -0.08)
SPLEGYAW = (-50, -18, 15, 45)


def build_spider_rig():
    m = Model()
    m.joint('body', None, (0, 0, 0.26))
    m.joint('abd', 'body', (-0.06, 0, 0.02))
    for k in range(4):
        for s, n in SIDES:
            m.joint('l%d%s' % (k, n), 'body', (SPLEGX[k], 0.075 * s, 0))
            m.joint('k%d%s' % (k, n), 'l%d%s' % (k, n), (0, 0.27 * s, 0.17))
    S = 'T_SPIDER'
    m.part('body', *blob((0.07, 0, 0), (0.13, 0.105, 0.075), S, lat=4, lon=8, rough=0.08, seed=60))
    m.part('abd', *blob((-0.2, 0, 0.04), (0.21, 0.165, 0.15), S, lat=5, lon=9, rough=0.06, seed=61))
    for s in (1, -1):
        m.part('body', *tube((0.18, 0.03 * s, -0.01), (0.22, 0.02 * s, -0.09), 0.022, 0.005, 3, 'T_STONEDARK'))
        for (ex, ey, ez) in ((0.19, 0.025, 0.035), (0.175, 0.055, 0.05)):
            m.part('body', *glowbox((ex, ey * s, ez), (0.015, 0.02, 0.018), 'T_GLOWR'), 'eye')
    for k in range(4):
        for s, n in SIDES:
            m.part('l%d%s' % (k, n), *tube((0, 0, 0), (0, 0.27 * s, 0.17), 0.028, 0.022, 4, S, seed=62 + k))
            m.part('k%d%s' % (k, n), *tube((0, 0, 0), (0, 0.2 * s, -0.43), 0.022, 0.008, 4, S, seed=66 + k))
    # its thread, shown only while it hangs (the sleep pose)
    tv, tt = tube((-0.12, 0, 0.12), (-0.12, 0, 4.0), 0.008, 0.008, 3, 'T_WEB', caps=False)
    m.part('body', tv, [(a, b, c, t, uv, df, 230) for (a, b, c, t, uv, df, _) in tt], 'thread')
    return m


def spider_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    for k in range(4):
        a['l%dL' % k] = (SPLEGYAW[k], 0, 0)
        a['l%dR' % k] = (-SPLEGYAW[k], 0, 0)
    if kind in ('idle', 'walk'):
        n = NIDLE if kind == 'idle' else NWALK
        ph = 2 * math.pi * i / n
        amp = 4 if kind == 'idle' else 18
        for k in range(4):
            for s, nm in SIDES:
                g = (k + (0 if s > 0 else 1)) % 2                 # (two groups of four, in turn)
                phk = ph + math.pi * g
                a['l%d%s' % (k, nm)] = (s * (SPLEGYAW[k] + amp * math.sin(phk)), 0,
                                        s * (amp * 0.9 * max(0, math.cos(phk))))
        a['abd'] = (0, 4 * math.sin(ph), 3 * math.sin(ph))
        p['m']['body'] = (0, 0, 0.01 * math.sin(2 * ph))
    elif kind == 'strike':
        if i < 4:
            q = (i + 1) / 4
            a['body'] = (0, -22 * q, 0)
            for k in (0, 1):
                a['l%dL' % k] = (SPLEGYAW[k] - 10 * q, 0, 55 * q)
                a['l%dR' % k] = (-SPLEGYAW[k] + 10 * q, 0, -55 * q)
            p['m']['body'] = (-0.04 * q, 0, 0.04 * q)
        elif i == 4:
            a['body'] = (0, 15, 0)
            p['m']['body'] = (0.13, 0, -0.04)
            for k in (0, 1):
                a['l%dL' % k] = (SPLEGYAW[k] - 15, 0, -10)
                a['l%dR' % k] = (-SPLEGYAW[k] + 15, 0, 10)
        else:
            a['body'] = (0, 5, 0)
    elif kind == 'hurt':
        a['body'] = (15, -10, 12)
        for k in range(4):
            a['k%dL' % k] = (0, 0, -25)
            a['k%dR' % k] = (0, 0, 25)
    elif kind == 'dead':
        q = (i + 1) / NDEAD
        p['m']['body'] = (0, 0, -0.17 * q)
        for k in range(4):
            a['l%dL' % k] = (SPLEGYAW[k], 0, 35 * q)
            a['l%dR' % k] = (-SPLEGYAW[k], 0, -35 * q)
            a['k%dL' % k] = (0, 0, -100 * q)
            a['k%dR' % k] = (0, 0, 100 * q)
        p['eyes_off'] = q > 0.6
    else:   # hanging on its thread, the legs drawn in
        for k in range(4):
            a['l%dL' % k] = (SPLEGYAW[k] * 0.6, 0, -15)
            a['l%dR' % k] = (-SPLEGYAW[k] * 0.6, 0, 15)
            a['k%dL' % k] = (0, 0, -55)
            a['k%dR' % k] = (0, 0, 55)
        p['thread'] = True
    return p


def build_macaque_rig():
    m = Model()
    m.joint('body', None, (0, 0, 0.42))
    m.joint('head', 'body', (0.24, 0, 0.12))
    m.joint('tail', 'body', (-0.22, 0, 0.03))
    m.joint('tail2', 'tail', (-0.14, 0, 0.1))
    for s, n in SIDES:
        m.joint('sh' + n, 'body', (0.16, 0.085 * s, 0.03))
        m.joint('el' + n, 'sh' + n, (0, 0, -0.22))
        m.joint('hip' + n, 'body', (-0.19, 0.075 * s, -0.02))
        m.joint('kn' + n, 'hip' + n, (0.05, 0, -0.2))
    F, K = 'T_MFUR', 'T_MFACE'
    m.part('body', *tube((-0.23, 0, 0), (0.2, 0, 0.07), 0.115, 0.125, 7, F, rough=0.06, seed=70))
    m.part('head', *blob((0.02, 0, 0.02), (0.1, 0.09, 0.095), F, lat=4, lon=7, rough=0.06, seed=71))
    m.part('head', *blob((0.085, 0, -0.005), (0.04, 0.062, 0.062), K, lat=3, lon=6, seed=72))
    m.part('head', *box((0.125, 0, -0.035), (0.03, 0.04, 0.03), K))
    for s in (1, -1):
        m.part('head', *blob((0.0, 0.088 * s, 0.035), (0.02, 0.025, 0.028), K, lat=3, lon=5))
        ev, et = box((0.118, 0.026 * s, 0.015), (0.012, 0.018, 0.016), 'T_STONEDARK')
        m.part('head', ev, [(a, b, c, t, uv, df, 50) for (a, b, c, t, uv, df, _) in et], 'eye')
    m.part('tail', *tube((0, 0, 0), (-0.14, 0, 0.1), 0.03, 0.025, 4, F))
    m.part('tail2', *tube((0, 0, 0), (-0.06, 0, 0.12), 0.025, 0.012, 4, F))
    for s, n in SIDES:
        m.part('sh' + n, *tube((0, 0, 0.03), (0, 0, -0.22), 0.045, 0.036, 5, F, seed=73))
        m.part('el' + n, *tube((0, 0, 0), (0, 0, -0.2), 0.036, 0.03, 5, F, seed=74))
        m.part('el' + n, *blob((0.02, 0, -0.205), (0.035, 0.03, 0.02), K, lat=3, lon=5))
        m.part('hip' + n, *tube((0, 0, 0.02), (0.05, 0, -0.2), 0.06, 0.045, 5, F, seed=75))
        m.part('kn' + n, *tube((0, 0, 0), (-0.05, 0, -0.19), 0.04, 0.032, 5, F, seed=76))
        m.part('kn' + n, *blob((-0.01, 0, -0.2), (0.05, 0.03, 0.02), K, lat=3, lon=5))
    return m


def macaque_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    a['tail'] = (0, 0, 0)
    if kind == 'idle':      # sitting up, looking about
        ph = 2 * math.pi * i / NIDLE
        p['root_r'] = (0, -38, 0)
        p['root_t'] = (0.12, 0, -0.1)
        a['head'] = (35 * math.sin(ph * 0.5), 30 + 5 * math.sin(ph), 0)
        for s, n in SIDES:
            a['sh' + n] = (0, 45, 0)
            a['el' + n] = (0, -30, 0)
            a['hip' + n] = (0, -40, 0)
            a['kn' + n] = (0, 70, 0)
        a['shL'] = (0, 20 + 25 * max(0, math.sin(ph)), 0)        # (scratching)
        a['tail'] = (0, 50, 0)
    elif kind == 'walk':    # bounding on all fours
        ph = 2 * math.pi * i / NWALK
        sw, cw = math.sin(ph), math.cos(ph)
        for s, n in SIDES:
            a['sh' + n] = (0, -35 * sw, 0)
            a['el' + n] = (0, 25 * max(0, cw), 0)
            a['hip' + n] = (0, 35 * sw, 0)
            a['kn' + n] = (0, 25 * max(0, -cw), 0)
        p['root_r'] = (0, 8 * cw, 0)
        p['m']['body'] = (0, 0, 0.03 * abs(sw))
        a['head'] = (0, -8 * cw, 0)
        a['tail'] = (0, -15 * cw, 0)
    elif kind == 'strike':  # reaching up and snatching
        if i < 4:
            q = (i + 1) / 4
            p['root_r'] = (0, -40 * q, 0)
            p['root_t'] = (0.1 * q, 0, -0.06 * q)
            for s, n in SIDES:
                a['sh' + n] = (0, -100 * q, -10 * s * q)
                a['el' + n] = (0, -20 * q, 0)
                a['hip' + n] = (0, -35 * q, 0)
                a['kn' + n] = (0, 50 * q, 0)
            a['head'] = (0, 25 * q, 0)
        elif i == 4:
            p['root_r'] = (0, -10, 0)
            p['m']['body'] = (0.1, 0, 0)
            for s, n in SIDES:
                a['sh' + n] = (0, -60, 15 * s)
                a['el' + n] = (0, -5, 0)
        else:
            for s, n in SIDES:
                a['sh' + n] = (0, -20, 0)
                a['el' + n] = (0, 20, 0)
    elif kind == 'hurt':
        p['root_r'] = (15, -20, 15)
        a['head'] = (20, 10, 20)
        for s, n in SIDES:
            a['sh' + n] = (0, -40, 40 * s)
    elif kind == 'dead':
        q = (i + 1) / NDEAD
        p['root_r'] = (0, 0, 85 * q ** 1.3)
        p['root_t'] = (0, 0.25 * q, 0.12 * q)
        for s, n in SIDES:
            a['sh' + n] = (0, -30 * q, 0)
            a['hip' + n] = (0, 20 * q, 0)
        a['head'] = (0, 25 * q, 0)
    else:   # curled up
        p['m']['body'] = (0, 0, -0.25)
        for s, n in SIDES:
            a['sh' + n] = (0, -70, 0)
            a['el' + n] = (0, 90, 0)
            a['hip' + n] = (0, -80, 0)
            a['kn' + n] = (0, 140, 0)
        a['head'] = (0, 35, 0)
    return p


def build_guardian_rig():
    m = Model()
    m.joint('pelvis', None, (0, 0, 0.9))
    m.joint('spine', 'pelvis', (0, 0, 0.05))
    m.joint('head', 'spine', (0.02, 0, 0.52))
    for s, n in SIDES:
        m.joint('sh' + n, 'spine', (0, 0.2 * s, 0.44))
        m.joint('el' + n, 'sh' + n, (0, 0, -0.3))
        m.joint('hip' + n, 'pelvis', (0, 0.1 * s, -0.02))
        m.joint('kn' + n, 'hip' + n, (0, 0, -0.44))
    K, C, M = 'T_SKIN', 'T_CLOTH', 'T_MASK'
    m.part('pelvis', *box((0, 0, -0.06), (0.26, 0.34, 0.2), C))
    m.part('pelvis', *box((0.13, 0, -0.26), (0.02, 0.2, 0.36), C))                # (the apron)
    m.part('spine', *tube((0, 0, 0), (0.02, 0, 0.46), 0.14, 0.18, 7, K, seed=80))
    m.part('spine', *box((0.0, 0, 0.3), (0.3, 0.38, 0.06), C))                    # (a band of cloth)
    m.part('head', *blob((0.0, 0, 0.1), (0.11, 0.1, 0.13), K, lat=4, lon=7, seed=81))
    m.part('head', *box((0.115, 0, 0.11), (0.04, 0.27, 0.36), 'T_BARK'))          # (the mask: wood,
    m.part('head', [(0.136, -0.135, 0.29), (0.136, 0.135, 0.29), (0.136, 0.135, -0.07), (0.136, -0.135, -0.07)],
           [(0, 1, 2, M, [(0.5, 0.5), (63.5, 0.5), (63.5, 63.5)], 3, None),          # its painted face)
            (0, 2, 3, M, [(0.5, 0.5), (63.5, 63.5), (0.5, 63.5)], 3, None)])
    for (ly, lz) in ((0.0, 0.34), (0.14, 0.3), (-0.14, 0.3), (0.24, 0.2), (-0.24, 0.2)):
        m.part('head', *leaf((0.02, 0.4 * ly, 0.24), (-0.05, ly, lz), (0.11, 0, 0), 'T_FEATHER'))
    for s, n in SIDES:
        m.part('sh' + n, *tube((0, 0, 0.03), (0, 0, -0.3), 0.065, 0.055, 6, K, seed=82))
        m.part('el' + n, *tube((0, 0, 0), (0, 0, -0.28), 0.055, 0.04, 6, K, seed=83))
        m.part('el' + n, *blob((0.01, 0, -0.31), (0.045, 0.035, 0.05), K, lat=3, lon=5))
        m.part('hip' + n, *tube((0, 0, 0.02), (0, 0, -0.44), 0.085, 0.065, 6, K, seed=84))
        m.part('kn' + n, *tube((0, 0, 0), (0, 0, -0.42), 0.065, 0.045, 6, K, seed=85))
        m.part('kn' + n, *box((0.05, 0, -0.44), (0.2, 0.09, 0.05), K))
    # its spear, in the right hand
    m.part('elR', *tube((-0.75, 0, -0.31), (0.6, 0, -0.31), 0.018, 0.018, 4, 'T_BARK', caps=False))
    m.part('elR', *tube((0.6, 0, -0.31), (0.82, 0, -0.31), 0.035, 0.002, 4, 'T_METAL'))
    return m


def build_native_rig():
    # the ziggurat's natives: the guardian's frame, bare and painted (red and white bands on
    # dark skin), a loincloth, a bone necklace, a band round the head with tall feathers
    # fanned up, a long spear in the right hand
    m = Model()
    m.joint('pelvis', None, (0, 0, 0.9))
    m.joint('spine', 'pelvis', (0, 0, 0.05))
    m.joint('head', 'spine', (0.02, 0, 0.52))
    for s, n in SIDES:
        m.joint('sh' + n, 'spine', (0, 0.2 * s, 0.44))
        m.joint('el' + n, 'sh' + n, (0, 0, -0.3))
        m.joint('hip' + n, 'pelvis', (0, 0.1 * s, -0.02))
        m.joint('kn' + n, 'hip' + n, (0, 0, -0.44))
    K, C = 'T_NSKIN', 'T_CLOTH'
    m.part('pelvis', *box((0, 0, -0.04), (0.24, 0.32, 0.14), C))
    m.part('pelvis', *box((0.12, 0, -0.22), (0.02, 0.16, 0.3), C))                # (the loincloth's flap)
    m.part('spine', *tube((0, 0, 0), (0.02, 0, 0.46), 0.14, 0.19, 7, K, seed=86))
    for k in range(7):                                                            # (the bone necklace)
        a = math.pi * (k / 6 - 0.5) * 0.9
        m.part('spine', *box((0.15 * math.cos(a) + 0.02, 0.15 * math.sin(a), 0.38), (0.03, 0.03, 0.07), 'T_HORN'))
    m.part('head', *blob((0.0, 0, 0.1), (0.11, 0.1, 0.13), K, lat=4, lon=7, seed=87))
    m.part('head', *blob((0.09, 0, 0.12), (0.035, 0.06, 0.03), 'T_HORN', lat=3, lon=5, seed=88))  # (white paint)
    m.part('head', *box((0.0, 0, 0.17), (0.24, 0.23, 0.04), C))                   # (the head band)
    for k in range(7):                                                            # (the feathers)
        ly = (k - 3) / 3
        m.part('head', *leaf((-0.03, 0.08 * ly, 0.19), (-0.08, 0.2 * ly, 0.42 - 0.08 * abs(ly)), (0.09, 0, 0),
                             'T_FEATHER'))
    for s, n in SIDES:
        m.part('sh' + n, *tube((0, 0, 0.03), (0, 0, -0.3), 0.07, 0.058, 6, K, seed=89))
        m.part('el' + n, *tube((0, 0, 0), (0, 0, -0.28), 0.058, 0.042, 6, K, seed=90))
        m.part('el' + n, *blob((0.01, 0, -0.31), (0.045, 0.035, 0.05), K, lat=3, lon=5))
        m.part('hip' + n, *tube((0, 0, 0.02), (0, 0, -0.44), 0.09, 0.068, 6, K, seed=91))
        m.part('kn' + n, *tube((0, 0, 0), (0, 0, -0.42), 0.068, 0.046, 6, K, seed=92))
        m.part('kn' + n, *box((0.05, 0, -0.44), (0.2, 0.09, 0.05), K))
    m.part('elR', *tube((-0.95, 0, -0.31), (0.7, 0, -0.31), 0.02, 0.02, 4, 'T_BARK', caps=False))
    m.part('elR', *tube((0.7, 0, -0.31), (0.98, 0, -0.31), 0.04, 0.002, 4, 'T_STONEDARK'))   # (a stone head)
    return m


def guardian_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    a['shR'] = (0, -10, 0)
    a['elR'] = (0, -75, 0)                  # (the spear held level, ready)
    if kind == 'idle':
        ph = 2 * math.pi * i / NIDLE
        a['spine'] = (3 * math.sin(ph * 0.5), 2, 0)
        a['head'] = (25 * math.sin(ph * 0.5), 3 * math.sin(ph), 0)
        a['shL'] = (0, 5 + 3 * math.sin(ph), 8)
        a['elL'] = (0, -15, 0)
        p['m']['pelvis'] = (0, 0, 0.008 * math.sin(ph))
    elif kind == 'walk':
        ph = 2 * math.pi * i / NWALK
        sw = math.sin(ph)
        a['spine'] = (5 * sw, 6, 0)
        a['hipL'] = (0, -25 * sw, 0)
        a['hipR'] = (0, 25 * sw, 0)
        a['knL'] = (0, 8 + 30 * max(0, math.cos(ph)), 0)
        a['knR'] = (0, 8 + 30 * max(0, -math.cos(ph)), 0)
        a['shL'] = (0, 20 * sw, 8)
        a['elL'] = (0, -20, 0)
        p['m']['pelvis'] = (0, 0, -0.02 + 0.025 * abs(math.cos(ph)))
    elif kind == 'strike':  # the throw: the spear drawn back over the shoulder, then hurled
        if i < 4:
            q = (i + 1) / 4
            a['spine'] = (-20 * q, -8 * q, 0)
            a['shR'] = (0, -10 + 160 * q, -40 * q)
            a['elR'] = (0, -75 - 50 * q, 0)
            a['shL'] = (0, -60 * q, 15 * q)
            a['hipL'] = (0, -20 * q, 0)
            a['hipR'] = (0, 15 * q, 0)
            a['knR'] = (0, 15 * q, 0)
        elif i == 4:
            a['spine'] = (20, 18, 0)
            a['shR'] = (0, -70, -15)
            a['elR'] = (0, -10, 0)
            a['shL'] = (0, 20, 15)
            a['hipL'] = (0, -30, 0)
            a['knL'] = (0, 25, 0)
            a['hipR'] = (0, 20, 0)
            p['m']['pelvis'] = (0.06, 0, -0.04)
        else:
            a['spine'] = (8, 8, 0)
            a['shR'] = (0, -30, 0)
            a['elR'] = (0, -50, 0)
    elif kind == 'hurt':
        a['spine'] = (12, -20, 8)
        a['head'] = (15, -25, 12)
        a['shL'] = (0, -30, 40)
        a['knL'] = (0, 15, 0)
    elif kind == 'dead':
        q = (i + 1) / NDEAD
        a['spine'] = (0, -15 * q, 0)
        a['head'] = (20 * q, -20 * q, 0)
        a['shL'] = (0, -40 * q, 40 * q)
        a['shR'] = (0, -40 * q, -40 * q)
        a['elR'] = (0, -40 * q, 0)
        for s, n in SIDES:
            a['hip' + n] = (0, -20 * q, 5 * s * q)
            a['kn' + n] = (0, 30 * q, 0)
        p['root_r'] = (0, -85 * q ** 1.4, 0)
        p['root_t'] = (0.15 * q, 0, 0.06 * q)
    else:   # kneeling, the head bowed
        a['spine'] = (0, 15, 0)
        a['head'] = (0, 25, 0)
        a['hipL'] = (0, -90, 0)
        a['knL'] = (0, 90, 0)
        a['knR'] = (0, 90, 0)
        p['m']['pelvis'] = (0, 0, -0.42)
    return p


NLSEG = 6


def build_leech_rig():
    m = Model()
    m.joint('s0', None, (0.24, 0, 0.09))
    for k in range(1, NLSEG):
        m.joint('s%d' % k, 's%d' % (k - 1), (-0.09, 0, 0))
    rads = (0.035, 0.05, 0.06, 0.062, 0.055, 0.042, 0.03)
    for k in range(NLSEG):
        m.part('s%d' % k, *tube((0.005, 0, 0), (-0.095, 0, 0), rads[k], rads[k + 1], 6, 'T_LEECH',
                                caps=(k in (0, NLSEG - 1)), seed=90 + k))
    m.part('s0', *blob((0.02, 0, 0), (0.03, 0.04, 0.04), 'T_LEECHM', lat=3, lon=6))
    return m


def leech_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    if kind in ('idle', 'walk'):
        n = NIDLE if kind == 'idle' else NWALK
        amp = 8 if kind == 'idle' else 22
        ph = 2 * math.pi * i / n
        for k in range(NLSEG):
            a['s%d' % k] = (0, amp * math.sin(ph + k * 1.0) * (0.5 if k == 0 else 1), 0)
    elif kind == 'strike':
        q = (i + 1) / 4 if i < 4 else 1.0
        a['s0'] = (0, -40 * q if i < 4 else 15, 0)
        a['s1'] = (0, 20 * q, 0)
        p['m']['s0'] = (0.08 if i >= 4 else 0, 0, 0)
    elif kind == 'hurt':
        for k in range(NLSEG):
            a['s%d' % k] = (18, 15, 0)
    elif kind == 'dead':
        q = (i + 1) / NDEAD
        for k in range(NLSEG):
            a['s%d' % k] = (30 * q, 0, 0)
        p['root_r'] = (0, 0, 70 * q)
    return p



# ---- the harmless creatures (stage 3c): a deer (a wanderer), a parrot (a percher), a fish (a
# shoal's) and a cloud of fireflies (a glow) -------------------------------------------------------

def build_deer_rig():
    m = Model()
    m.joint('body', None, (0, 0, 0.75))
    m.joint('neck', 'body', (0.28, 0, 0.06))
    m.joint('head', 'neck', (0.1, 0, 0.3))
    m.joint('tail', 'body', (-0.33, 0, 0.07))
    for s, n in SIDES:
        m.joint('sh' + n, 'body', (0.22, 0.085 * s, -0.05))
        m.joint('el' + n, 'sh' + n, (0, 0, -0.3))
        m.joint('hip' + n, 'body', (-0.25, 0.085 * s, -0.03))
        m.joint('kn' + n, 'hip' + n, (0.02, 0, -0.32))
    D, W, K = 'T_DEER', 'T_DEERW', 'T_STONEDARK'
    m.part('body', *tube((-0.35, 0, 0), (0.3, 0, 0.03), 0.13, 0.14, 8, D, seed=101))
    m.part('body', *blob((-0.02, 0, -0.06), (0.27, 0.1, 0.07), W, lat=3, lon=8, seed=102))
    m.part('neck', *tube((-0.02, 0, -0.02), (0.1, 0, 0.31), 0.075, 0.055, 6, D, seed=103))
    m.part('head', *blob((0.03, 0, 0.02), (0.095, 0.06, 0.065), D, lat=4, lon=7, seed=104))
    m.part('head', *box((0.13, 0, -0.015), (0.1, 0.055, 0.055), D))                 # (the muzzle)
    m.part('head', *box((0.18, 0, -0.01), (0.015, 0.04, 0.03), K))                  # (the nose)
    for s in (1, -1):
        m.part('head', *box((0.07, 0.05 * s, 0.035), (0.025, 0.012, 0.02), K))      # (the eyes)
        m.part('head', *tube((-0.01, 0.04 * s, 0.06), (-0.05, 0.13 * s, 0.11), 0.03, 0.006, 4, D, caps=False))
        m.part('head', *tube((0.0, 0.025 * s, 0.07), (-0.03, 0.07 * s, 0.24), 0.012, 0.006, 3, 'T_BARK', caps=False))
        m.part('head', *tube((-0.015, 0.05 * s, 0.16), (0.04, 0.08 * s, 0.22), 0.008, 0.004, 3, 'T_BARK', caps=False))
    m.part('tail', *tube((0, 0, 0), (-0.07, 0, -0.07), 0.035, 0.02, 4, W, seed=105))
    for s, n in SIDES:
        m.part('sh' + n, *tube((0, 0, 0.05), (0, 0, -0.3), 0.055, 0.032, 5, D, seed=106))
        m.part('el' + n, *tube((0, 0, 0), (0, 0, -0.36), 0.03, 0.02, 4, D, seed=107))
        m.part('el' + n, *box((0.01, 0, -0.36), (0.04, 0.035, 0.03), K))
        m.part('hip' + n, *tube((0, 0, 0.05), (0.02, 0, -0.32), 0.08, 0.04, 5, D, seed=108))
        m.part('kn' + n, *tube((0, 0, 0), (-0.03, 0, -0.36), 0.03, 0.02, 4, D, seed=109))
        m.part('kn' + n, *box((-0.02, 0, -0.36), (0.04, 0.035, 0.03), K))
    return m


def deer_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    a['tail'] = (0, -20, 0)
    if kind == 'walk':          # (walking or bounding off: the program plays it faster)
        ph = 2 * math.pi * i / NWALK
        sw, cw = math.sin(ph), math.cos(ph)
        for n, k in (('L', 1), ('R', -1)):
            a['sh' + n] = (0, -28 * sw * k, 0)
            a['el' + n] = (0, -40 * max(0, cw * k), 0)
            a['hip' + n] = (0, 28 * sw * k, 0)
            a['kn' + n] = (0, 35 * max(0, -cw * k), 0)
        a['neck'] = (0, -5 + 4 * cw, 0)
        a['head'] = (0, 8, 0)
        a['tail'] = (0, -50, 0)
        p['m']['body'] = (0, 0, 0.02 * abs(cw))
    elif kind == 'idle':        # grazing: the head goes down, nibbles, comes up and looks round
        ph = i / NIDLE
        down = (0, 0.6, 1, 1, 1, 0.7, 0.2, 0)[i]
        a['neck'] = (0, 105 * down, 0)
        a['head'] = (10 * math.sin(2 * math.pi * ph) * (1 - down), 25 * down + 6 * math.sin(4 * math.pi * ph) * down, 0)
        a['tail'] = (15 * math.sin(2 * math.pi * ph * 3), -15, 0)
        for n in ('L', 'R'):
            a['sh' + n] = (0, -6 * down, 0)
    elif kind == 'dead' or kind == 'sleep':     # (never used: a harmless creature lies down)
        p['m']['body'] = (0, 0, -0.55)
        for s, n in SIDES:
            a['sh' + n] = (0, -80, 0)
            a['el' + n] = (0, 150, 0)
            a['hip' + n] = (0, -70, 0)
            a['kn' + n] = (0, 140, 0)
    else:                       # (alert: the head up high, the ears up)
        a['neck'] = (0, -15, 0)
        a['head'] = (0, 10, 0)
    return p


def build_parrot_rig():
    # upright, sitting on its perch; flying, the body leans forward and the wings spread
    m = Model()
    m.joint('body', None, (0, 0, 0.06))
    m.joint('head', 'body', (0.03, 0, 0.17))
    m.joint('tail', 'body', (-0.03, 0, 0.01))
    for s, n in SIDES:
        m.joint('w' + n, 'body', (0.0, 0.045 * s, 0.13))
    R, B, Y = 'T_PARROT', 'T_PARROTW', 'T_BEAK'
    m.part('body', *blob((0, 0, 0.08), (0.06, 0.05, 0.095), R, lat=4, lon=7, seed=111))
    m.part('head', *blob((0.015, 0, 0.02), (0.05, 0.042, 0.048), R, lat=4, lon=7, seed=112))
    m.part('head', *box((0.06, 0, 0.0), (0.04, 0.022, 0.04), Y))                    # (the beak)
    m.part('head', *box((0.075, 0, -0.025), (0.02, 0.014, 0.03), 'T_STONEDARK'))
    for s in (1, -1):
        m.part('head', *box((0.035, 0.036 * s, 0.03), (0.022, 0.012, 0.022), 'T_DEERW'))  # (white round the eye)
        m.part('head', *box((0.04, 0.042 * s, 0.03), (0.01, 0.006, 0.01), 'T_STONEDARK'))
    m.part('tail', *tube((0, 0, 0), (-0.07, 0, -0.24), 0.028, 0.008, 4, B, seed=113))
    for s in (1, -1):                       # the feet, gripping
        m.part('body', *tube((0.0, 0.022 * s, 0.0), (0.02, 0.022 * s, -0.06), 0.008, 0.006, 3, Y, caps=False))

    def wing(s):
        pts = [(0.03, 0, 0), (0.0, 0.22, 0.0), (-0.09, 0.2, -0.005), (-0.1, 0.05, -0.01), (-0.06, 0, 0)]
        vs = [np.array((x, y * s, z)) for (x, y, z) in pts]
        ts = [(0, k, k + 1, B, [(2, 2), (30, 4), (16, 30)], 3 | 4, None) for k in range(1, len(vs) - 1)]
        return vs, ts
    for s, n in SIDES:
        m.part('w' + n, *wing(s))
    return m


def parrot_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    if kind == 'walk':          # flying: leaning forward, the wings beating
        ph = 2 * math.pi * i / NWALK
        c = 50 * math.sin(ph) + 5
        a['body'] = (0, 70, 0)
        a['head'] = (0, -60, 0)
        a['tail'] = (0, -10, 0)
        a['wL'] = (0, -70, c)
        a['wR'] = (0, -70, -c)
        p['m']['body'] = (0, 0, 0.08 - 0.02 * math.sin(ph))
    else:                       # sitting: the wings folded down its sides, the head looking round
        ph = 2 * math.pi * i / NIDLE
        a['wL'] = (0, 35, -84)
        a['wR'] = (0, 35, 84)
        a['head'] = (35 * math.sin(ph) if i % 4 < 2 else -25, 10 * math.sin(2 * ph), 0)
        a['tail'] = (0, 0, 0)
    return p


def build_fish_rig():
    m = Model()
    m.joint('body', None, (0, 0, 0.05))
    m.joint('tail', 'body', (-0.08, 0, 0))
    F = 'T_FISH'
    m.part('body', *blob((0, 0, 0), (0.1, 0.025, 0.045), F, lat=4, lon=6, seed=121))
    m.part('body', *box((0.06, 0.022, 0.008), (0.012, 0.006, 0.012), 'T_STONEDARK'))
    m.part('body', *box((0.06, -0.022, 0.008), (0.012, 0.006, 0.012), 'T_STONEDARK'))
    fin = [((0.04, 0, 0.04), (-0.04, 0, 0.04), (-0.03, 0, 0.075))]                      # (the back fin)
    tl = [((0.0, 0, 0.0), (-0.09, 0, 0.05), (-0.07, 0, 0.0)), ((0.0, 0, 0.0), (-0.07, 0, 0.0), (-0.09, 0, -0.05))]

    def flat(tris):
        vs, ts = [], []
        for t in tris:
            k = len(vs)
            vs += [np.array(v) for v in t]
            ts.append((k, k + 1, k + 2, F, [(2, 2), (30, 4), (16, 30)], 3 | 4, None))
        return vs, ts
    m.part('body', *flat(fin))
    m.part('tail', *tube((0.02, 0, 0), (-0.03, 0, 0), 0.022, 0.012, 5, F, caps=False))
    m.part('tail', *flat(tl))
    return m


def fish_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    n = NWALK if kind == 'walk' else NIDLE
    amp = 35 if kind == 'walk' else 18
    ph = 2 * math.pi * i / n
    a['body'] = (-0.25 * amp * math.sin(ph), 0, 0)
    a['tail'] = (amp * math.sin(ph - 1.2), 0, 0)
    return p


NFLY = 12
FLYPOS = [(0.32 * math.cos(k * 2.4), 0.32 * math.sin(k * 2.4), 0.3 + 0.18 * math.sin(k * 1.7)) for k in range(NFLY)]


def build_firefly_rig():
    # a dozen glowing specks round a middle half a unit up, each on its own joint
    m = Model()
    for k in range(NFLY):
        m.joint('f%d' % k, None, FLYPOS[k])
        m.part('f%d' % k, *glowbox((0, 0, 0), (0.03, 0.03, 0.03), 'T_GLOWG'), 'f%d' % k)
    return m


def firefly_pose(kind, i):
    # each speck wanders round its place, and some blink off
    p = {'a': {}, 'm': {}}
    n = NWALK if kind == 'walk' else NIDLE
    ph = 2 * math.pi * i / n
    hide = []
    for k in range(NFLY):
        q = ph + k * 1.3
        p['m']['f%d' % k] = (0.1 * math.sin(q), 0.1 * math.cos(q * 1.0 + k), 0.06 * math.sin(2 * q))
        if (i + k * 3) % 8 in (0, 1):
            hide.append('f%d' % k)
    p['hide'] = hide
    return p


# ---- the village's harmless creatures (phase 1) ------------------------------------------------

def build_buffalo_rig():
    # a water buffalo: a heavy barrel of a body, short thick legs, the head low with great
    # horns swept back
    m = Model()
    m.joint('body', None, (0, 0, 0.95))
    m.joint('neck', 'body', (0.55, 0, 0.05))
    m.joint('head', 'neck', (0.22, 0, -0.05))
    m.joint('tail', 'body', (-0.6, 0, 0.12))
    for s, n in SIDES:
        m.joint('sh' + n, 'body', (0.38, 0.2 * s, -0.12))
        m.joint('el' + n, 'sh' + n, (0, 0, -0.32))
        m.joint('hip' + n, 'body', (-0.42, 0.2 * s, -0.1))
        m.joint('kn' + n, 'hip' + n, (0.02, 0, -0.34))
    B, H, K = 'T_BUFFALO', 'T_HORN', 'T_STONEDARK'
    m.part('body', *tube((-0.62, 0, 0.02), (0.5, 0, 0.06), 0.3, 0.33, 9, B, seed=131))
    m.part('body', *blob((0.38, 0, 0.12), (0.26, 0.3, 0.25), B, lat=4, lon=8, seed=132))      # (the hump)
    m.part('body', *blob((-0.5, 0, 0.0), (0.2, 0.29, 0.28), B, lat=4, lon=8, seed=133))
    m.part('neck', *tube((-0.05, 0, 0.0), (0.24, 0, -0.06), 0.2, 0.15, 7, B, seed=134))
    m.part('head', *blob((0.08, 0, -0.04), (0.18, 0.13, 0.13), B, lat=4, lon=7, seed=135))
    m.part('head', *box((0.27, 0, -0.1), (0.14, 0.15, 0.12), B))                         # (the muzzle)
    m.part('head', *box((0.34, 0, -0.1), (0.02, 0.13, 0.09), K))                         # (the nose)
    for s in (1, -1):
        m.part('head', *box((0.13, 0.12 * s, 0.0), (0.03, 0.02, 0.03), K))               # (the eyes)
        m.part('head', *tube((0.02, 0.1 * s, -0.01), (-0.02, 0.22 * s, -0.04), 0.05, 0.015, 4, B, caps=False))
        # (the horns: out, back and up, in three bends)
        pts = [(0.03, 0.06 * s, 0.08), (0.0, 0.25 * s, 0.13), (-0.14, 0.42 * s, 0.14), (-0.3, 0.42 * s, 0.24)]
        rads = [0.055, 0.045, 0.03, 0.01]
        for k in range(3):
            m.part('head', *tube(pts[k], pts[k + 1], rads[k], rads[k + 1], 5, H, caps=False))
    m.part('tail', *tube((0, 0, 0), (-0.06, 0, -0.5), 0.035, 0.02, 4, B, seed=136))
    m.part('tail', *blob((-0.06, 0, -0.52), (0.04, 0.04, 0.07), K, lat=3, lon=5))
    for s, n in SIDES:
        m.part('sh' + n, *tube((0, 0, 0.1), (0, 0, -0.32), 0.12, 0.08, 6, B, seed=137))
        m.part('el' + n, *tube((0, 0, 0), (0, 0, -0.4), 0.075, 0.06, 5, B, seed=138))
        m.part('el' + n, *box((0.02, 0, -0.43), (0.12, 0.1, 0.06), K))
        m.part('hip' + n, *tube((0, 0, 0.12), (0.02, 0, -0.34), 0.15, 0.08, 6, B, seed=139))
        m.part('kn' + n, *tube((0, 0, 0), (-0.03, 0, -0.38), 0.075, 0.06, 5, B, seed=140))
        m.part('kn' + n, *box((-0.01, 0, -0.41), (0.12, 0.1, 0.06), K))
    return m


def buffalo_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    a['tail'] = (0, -8, 0)
    if kind == 'walk':          # a slow plod
        ph = 2 * math.pi * i / NWALK
        sw, cw = math.sin(ph), math.cos(ph)
        for n, k in (('L', 1), ('R', -1)):
            a['sh' + n] = (0, -18 * sw * k, 0)
            a['el' + n] = (0, -25 * max(0, cw * k), 0)
            a['hip' + n] = (0, 18 * sw * k, 0)
            a['kn' + n] = (0, 22 * max(0, -cw * k), 0)
        a['neck'] = (4 * sw, 10 + 3 * cw, 0)
        a['tail'] = (10 * sw, -5, 0)
        p['m']['body'] = (0, 0, 0.015 * abs(cw))
    elif kind == 'idle':        # grazing: the head down in the grass, chewing, now and then up
        ph = i / NIDLE
        down = (0.7, 1, 1, 1, 1, 1, 0.6, 0.2)[i]
        a['neck'] = (0, 55 * down, 0)
        a['head'] = (8 * math.sin(2 * math.pi * ph) * (1 - down), 10 * down + 5 * math.sin(6 * math.pi * ph) * down, 0)
        a['tail'] = (30 * math.sin(2 * math.pi * ph * 2), -10, 0)
    elif kind == 'dead' or kind == 'sleep':     # (lying down)
        p['m']['body'] = (0, 0, -0.5)
        for s, n in SIDES:
            a['sh' + n] = (0, -80, 0)
            a['el' + n] = (0, 150, 0)
            a['hip' + n] = (0, -70, 0)
            a['kn' + n] = (0, 140, 0)
    else:
        a['neck'] = (0, -5, 0)
    return p


def build_chicken_rig():
    m = Model()
    m.joint('body', None, (0, 0, 0.13))
    m.joint('head', 'body', (0.07, 0, 0.1))
    m.joint('tail', 'body', (-0.08, 0, 0.04))
    for s, n in SIDES:
        m.joint('leg' + n, 'body', (0.0, 0.035 * s, -0.03))
        m.joint('w' + n, 'body', (0.0, 0.06 * s, 0.03))
    C, Y, R, K = 'T_HEN', 'T_BEAK', 'T_COMB', 'T_STONEDARK'
    m.part('body', *blob((0, 0, 0.0), (0.1, 0.065, 0.075), C, lat=4, lon=7, seed=141))
    m.part('body', *tube((0.04, 0, 0.02), (0.07, 0, 0.1), 0.04, 0.03, 5, C, caps=False))
    m.part('head', *blob((0.01, 0, 0.02), (0.035, 0.03, 0.035), C, lat=3, lon=6, seed=142))
    m.part('head', *box((0.045, 0, 0.01), (0.03, 0.012, 0.012), Y))                 # (the beak)
    m.part('head', *box((0.0, 0, 0.06), (0.05, 0.008, 0.025), R))                   # (the comb)
    m.part('head', *box((0.03, 0, -0.015), (0.015, 0.008, 0.025), R))               # (the wattle)
    for s in (1, -1):
        m.part('head', *box((0.025, 0.027 * s, 0.025), (0.008, 0.005, 0.008), K))
    m.part('tail', *tube((0, 0, 0), (-0.05, 0, 0.1), 0.035, 0.01, 4, C))
    m.part('tail', *tube((0, 0, 0), (-0.08, 0, 0.06), 0.03, 0.008, 4, K))
    for s, n in SIDES:
        m.part('leg' + n, *tube((0, 0, 0), (0, 0, -0.1), 0.008, 0.006, 3, Y, caps=False))
        m.part('leg' + n, *box((0.02, 0, -0.1), (0.05, 0.03, 0.006), Y))
        m.part('w' + n, *blob((-0.01, 0, 0), (0.07, 0.012, 0.045), C, lat=3, lon=5, seed=143))
    return m


def chicken_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    if kind == 'walk':          # (a quick strut, the head bobbing)
        ph = 2 * math.pi * i / NWALK
        a['legL'] = (0, -35 * math.sin(ph), 0)
        a['legR'] = (0, 35 * math.sin(ph), 0)
        p['m']['head'] = (0.02 * math.cos(2 * ph), 0, 0)
        a['body'] = (0, 8, 0)
        a['wL'] = (0, 0, -15 * abs(math.sin(ph)))
        a['wR'] = (0, 0, 15 * abs(math.sin(ph)))
    else:                       # pecking at the ground and looking about
        peck = (0, 0, 1, 0, 0.6, 1, 0, 0)[i % 8]
        a['body'] = (0, 45 * peck, 0)
        a['head'] = (25 * math.sin(i * 1.7) * (1 - peck), 40 * peck, 0)
        for s, n in SIDES:
            a['leg' + n] = (0, -45 * peck, 0)
    return p


def build_frog_rig():
    m = Model()
    m.joint('body', None, (0, 0, 0.05))
    m.joint('throat', 'body', (0.04, 0, -0.02))
    for s, n in SIDES:
        m.joint('th' + n, 'body', (-0.04, 0.035 * s, -0.01))
        m.joint('sh' + n, 'th' + n, (0.05, 0.02 * s, 0))
        m.joint('arm' + n, 'body', (0.04, 0.03 * s, -0.01))
    F, P, K = 'T_FROG', 'T_FROGB', 'T_STONEDARK'
    m.part('body', *blob((0, 0, 0), (0.07, 0.05, 0.035), F, lat=4, lon=7, seed=151))
    m.part('body', *blob((0.05, 0, 0.005), (0.035, 0.045, 0.025), F, lat=3, lon=6, seed=152))
    m.part('throat', *blob((0, 0, 0), (0.025, 0.03, 0.015), P, lat=3, lon=5, seed=153))
    for s in (1, -1):
        m.part('body', *blob((0.05, 0.03 * s, 0.03), (0.014, 0.014, 0.014), 'T_GLOWY', lat=3, lon=5))
        m.part('body', *box((0.062, 0.032 * s, 0.032), (0.006, 0.008, 0.008), K))
    for s, n in SIDES:
        m.part('th' + n, *tube((0, 0, 0), (0.05, 0.02 * s, 0), 0.02, 0.012, 4, F))
        m.part('sh' + n, *tube((0, 0, 0), (-0.06, 0.005 * s, -0.025), 0.012, 0.008, 4, F))
        m.part('sh' + n, *box((-0.04, 0.01 * s, -0.03), (0.06, 0.03, 0.004), P))
        m.part('arm' + n, *tube((0, 0, 0), (0.025, 0.01 * s, -0.04), 0.008, 0.006, 3, F, caps=False))
    return m


def frog_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    if kind == 'walk':          # a hop: the hind legs straighten, up and down again
        t = i / NWALK
        up = math.sin(math.pi * t)
        ext = math.sin(math.pi * min(1, t * 2))
        p['root_t'] = (0, 0, 0.12 * up)
        a['body'] = (0, -25 * ext + 10 * (1 - up), 0)
        for s, n in SIDES:
            a['th' + n] = (0, 30 * ext, 0)
            a['sh' + n] = (0, -60 * ext, 0)
            a['arm' + n] = (0, -30 * ext, 0)
    else:                       # sitting, the throat puffing
        a['body'] = (0, -12, 0)
        p['m']['throat'] = (0, 0, -0.008 * (1 + math.sin(2 * math.pi * i / NIDLE * 2)))
    return p


def build_carp_rig():
    # a pond carp: the fish, larger, orange and white
    m = Model()
    m.joint('body', None, (0, 0, 0.07))
    m.joint('tail', 'body', (-0.13, 0, 0))
    F = 'T_CARP'
    m.part('body', *blob((0, 0, 0), (0.16, 0.04, 0.06), F, lat=4, lon=6, seed=161))
    for s in (1, -1):
        m.part('body', *box((0.1, 0.035 * s, 0.012), (0.016, 0.008, 0.016), 'T_STONEDARK'))
        m.part('body', *tube((0.14, 0.02 * s, -0.02), (0.18, 0.04 * s, -0.05), 0.004, 0.002, 3, F, caps=False))
    fin = [((0.06, 0, 0.055), (-0.07, 0, 0.05), (-0.04, 0, 0.1))]
    tl = [((0.0, 0, 0.0), (-0.13, 0, 0.07), (-0.1, 0, 0.0)), ((0.0, 0, 0.0), (-0.1, 0, 0.0), (-0.13, 0, -0.07))]

    def flat(tris):
        vs, ts = [], []
        for t in tris:
            k = len(vs)
            vs += [np.array(v) for v in t]
            ts.append((k, k + 1, k + 2, F, [(2, 2), (30, 4), (16, 30)], 3 | 4, None))
        return vs, ts
    m.part('body', *flat(fin))
    m.part('tail', *tube((0.03, 0, 0), (-0.04, 0, 0), 0.03, 0.016, 5, F, caps=False))
    m.part('tail', *flat(tl))
    return m


NBFLY = 5
BFLYPOS = [(0.45 * math.cos(k * 2.5), 0.45 * math.sin(k * 2.5), 0.45 + 0.25 * math.sin(k * 1.9)) for k in range(NBFLY)]


def build_butterfly_rig():
    # a few butterflies round a middle, each with its two wings on their own joints
    m = Model()
    for k in range(NBFLY):
        m.joint('b%d' % k, None, BFLYPOS[k])
        m.part('b%d' % k, *box((0, 0, 0), (0.05, 0.008, 0.008), 'T_STONEDARK'))
        for s, n in SIDES:
            m.joint('w%s%d' % (n, k), 'b%d' % k, (0, 0.004 * s, 0))
            pts = [(0.03, 0, 0), (0.035, 0.07 * s, 0), (-0.005, 0.075 * s, 0), (-0.03, 0.05 * s, 0), (-0.03, 0, 0)]
            vs = [np.array(v) for v in pts]
            ts = [(0, j, j + 1, 'T_BFLY', [(2, 2), (30, 4), (16, 30)], 3 | 4, 230) for j in range(1, 4)]
            m.part('w%s%d' % (n, k), vs, ts)
    return m


def butterfly_pose(kind, i):
    p = {'a': {}, 'm': {}}
    n = NWALK if kind == 'walk' else NIDLE
    ph = 2 * math.pi * i / n
    for k in range(NBFLY):
        q = ph + k * 1.1
        p['m']['b%d' % k] = (0.12 * math.sin(q), 0.12 * math.cos(q + k), 0.08 * math.sin(2 * q))
        p['a']['b%d' % k] = (math.degrees(q) % 360, 0, 0)
        f = 70 * abs(math.sin(2 * ph + k * 0.9))
        p['a']['wL%d' % k] = (0, 0, f)
        p['a']['wR%d' % k] = (0, 0, -f)
    return p


NHORN = 6                   # the hornets in a swarm
HORNPOS = [(0.32 * math.cos(k * 2.4), 0.32 * math.sin(k * 2.4), 0.55 + 0.2 * math.sin(k * 1.7)) for k in range(NHORN)]


def build_hornet_rig():
    # phase 3's hornet swarm: a cloud of small fliers round a middle, each a striped body and
    # two buzzing wings on its own joints
    m = Model()
    for k in range(NHORN):
        m.joint('h%d' % k, None, HORNPOS[k])
        m.part('h%d' % k, *box((0.0, 0, 0), (0.03, 0.014, 0.014), 'T_BEAK'))
        for s, n in SIDES:
            m.joint('w%s%d' % (n, k), 'h%d' % k, (0.005, 0.01 * s, 0.012))
            pts = [(0.01, 0, 0), (-0.01, 0.045 * s, 0.01), (-0.03, 0, 0)]
            vs = [np.array(v) for v in pts]
            ts = [(0, 1, 2, 'T_DEERW', [(2, 2), (30, 4), (16, 30)], 3, 210)]
            m.part('w%s%d' % (n, k), vs, ts)
    return m


def hornet_pose(kind, i):
    p = {'a': {}, 'm': {}}
    n = NWALK if kind == 'walk' else NIDLE
    ph = 2 * math.pi * i / n
    for k in range(NHORN):
        q = ph + k * 0.7
        p['m']['h%d' % k] = (0.1 * math.sin(q * 2), 0.1 * math.cos(q * 2 + k), 0.06 * math.sin(3 * q))
        p['a']['h%d' % k] = ((math.degrees(q) * 2 + 40 * k) % 360, 0, 0)
        f = 60 if (i + k) % 2 else -20
        p['a']['wL%d' % k] = (0, 0, f)
        p['a']['wR%d' % k] = (0, 0, -f)
    return p


def build_eagle_rig():
    # phase 3's eagle: a big brown bird, white head, yellow beak, wings wide; it circles high
    m = Model()
    m.joint('body', None, (0, 0, 0.1))
    m.joint('head', 'body', (0.22, 0, 0.03))
    m.joint('tail', 'body', (-0.2, 0, 0))
    for s, n in SIDES:
        m.joint('w' + n, 'body', (0.02, 0.08 * s, 0.03))
    m.part('body', *blob((0, 0, 0), (0.24, 0.1, 0.09), 'T_DEER', lat=4, lon=7, seed=191))
    m.part('head', *blob((0.04, 0, 0.0), (0.08, 0.06, 0.065), 'T_DEERW', lat=4, lon=6, seed=192))
    m.part('head', *box((0.13, 0, -0.01), (0.05, 0.022, 0.03), 'T_BEAK'))
    for s in (1, -1):
        m.part('head', *box((0.07, 0.05 * s, 0.02), (0.012, 0.008, 0.012), 'T_STONEDARK'))
    tail = [(0, 0, 0), (-0.22, 0.09, 0), (-0.25, 0, 0), (-0.22, -0.09, 0)]
    m.part('tail', [np.array(v) for v in tail], [(0, 1, 2, 'T_DEER', [(2, 2), (30, 4), (16, 30)], 3, None),
                                                 (0, 2, 3, 'T_DEER', [(2, 2), (30, 4), (16, 30)], 3, None)])

    def wing(s):
        pts = [(0.1, 0, 0), (0.06, 0.4, 0.0), (-0.02, 0.75, 0.0), (-0.14, 0.7, 0.0), (-0.12, 0.35, 0.0), (-0.12, 0, 0)]
        vs = [np.array((x, y * s, z)) for (x, y, z) in pts]
        ts = [(0, k, k + 1, 'T_DEER', [(2, 2), (30, 4), (16, 30)], 3, None) for k in range(1, len(vs) - 1)]
        return vs, ts
    for s, n in SIDES:
        m.part('w' + n, *wing(s))
    return m


def eagle_pose(kind, i):
    # gliding, its wings rising and falling slowly, now and then a beat
    p = {'a': {}, 'm': {}}
    n = NWALK if kind == 'walk' else NIDLE
    ph = 2 * math.pi * i / n
    c = 8 + 12 * math.sin(ph)
    p['a']['wL'] = (0, 0, c)
    p['a']['wR'] = (0, 0, -c)
    p['a']['head'] = (10 * math.sin(ph), 0, 0)
    p['a']['body'] = (0, 0, 12)          # (banked: it turns round its circle)
    return p


def build_egret_rig():
    # phase 3's egret: white, long legs and neck, a yellow bill; it stands in the shallows and
    # flies off as you come
    m = Model()
    m.joint('body', None, (0, 0, 0.42))
    m.joint('neck', 'body', (0.08, 0, 0.04))
    m.joint('head', 'neck', (0.04, 0, 0.2))
    for s, n in SIDES:
        m.joint('w' + n, 'body', (0.02, 0.05 * s, 0.03))
        m.joint('l' + n, 'body', (0.0, 0.03 * s, -0.02))
    W = 'T_DEERW'
    m.part('body', *blob((0, 0, 0), (0.12, 0.06, 0.065), W, lat=4, lon=6, seed=201))
    m.part('neck', *tube((0, 0, 0), (0.04, 0, 0.2), 0.022, 0.016, 4, W, seed=202))
    m.part('head', *blob((0.01, 0, 0.0), (0.035, 0.025, 0.028), W, lat=3, lon=5, seed=203))
    m.part('head', *box((0.08, 0, -0.005), (0.06, 0.008, 0.008), 'T_BEAK'))
    for s, n in SIDES:
        m.part('l' + n, *tube((0, 0, 0), (0.0, 0, -0.4), 0.008, 0.006, 3, 'T_STONEDARK', caps=False))

    def wing(s):
        pts = [(0.06, 0, 0), (0.02, 0.3, 0.0), (-0.1, 0.28, 0.0), (-0.1, 0, 0)]
        vs = [np.array((x, y * s, z)) for (x, y, z) in pts]
        ts = [(0, k, k + 1, W, [(2, 2), (30, 4), (16, 30)], 3, None) for k in range(1, len(vs) - 1)]
        return vs, ts
    for s, n in SIDES:
        m.part('w' + n, *wing(s))
    return m


def egret_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    if kind == 'walk':          # flying: neck drawn in, legs trailing, wings beating
        ph = 2 * math.pi * i / NWALK
        c = 45 * math.sin(ph)
        a['wL'] = (0, 0, c)
        a['wR'] = (0, 0, -c)
        a['neck'] = (0, 50, 0)
        a['lL'] = (0, -80, 0)
        a['lR'] = (0, -80, 0)
    else:                       # standing: wings folded, the head turning and dipping
        ph = 2 * math.pi * i / NIDLE
        a['wL'] = (0, 20, -80)
        a['wR'] = (0, 20, 80)
        a['neck'] = (0, -10 + 15 * math.sin(ph), 0)
        a['head'] = (30 * math.sin(ph) if i % 4 < 2 else -20, 0, 0)
    return p


NPEA = 7                    # the peacock's train: its feathers


def build_peacock_rig():
    # a peacock: a blue body and neck, a crest, brown wings, and a long train of eyed feathers
    # (each a see-through card standing up from the train's root: the poses lay them down
    # behind it, or fan them up)
    m = Model()
    m.joint('body', None, (0, 0, 0.42))
    m.joint('neck', 'body', (0.12, 0, 0.06))
    m.joint('head', 'neck', (0.03, 0, 0.24))
    m.joint('train', 'body', (-0.15, 0, 0.03))
    for k in range(NPEA):
        m.joint('f%d' % k, 'train', (0, 0, 0))
    for s, n in SIDES:
        m.joint('leg' + n, 'body', (0.0, 0.05 * s, -0.08))
        m.joint('w' + n, 'body', (-0.01, 0.09 * s, 0.03))
    B, Y, K, W = 'T_PEABLUE', 'T_BEAK', 'T_STONEDARK', 'T_HEN'
    m.part('body', *blob((0, 0, 0), (0.19, 0.11, 0.12), B, lat=4, lon=8, seed=161))
    m.part('neck', *tube((0, 0, 0), (0.03, 0, 0.24), 0.05, 0.032, 6, B, caps=False))
    m.part('head', *blob((0.01, 0, 0.0), (0.045, 0.035, 0.04), B, lat=3, lon=6, seed=162))
    m.part('head', *box((0.055, 0, -0.005), (0.035, 0.012, 0.012), Y))                # (the beak)
    for s in (1, -1):
        m.part('head', *box((0.03, 0.033 * s, 0.01), (0.012, 0.004, 0.01), 'T_DEERW'))  # (the white face)
        m.part('head', *box((0.033, 0.035 * s, 0.012), (0.006, 0.004, 0.006), K))      # (an eye)
    for j in range(3):                                                                # (the crest)
        y = (j - 1) * 0.012
        m.part('head', *tube((0.0, y, 0.03), (-0.01, y * 2, 0.1), 0.004, 0.003, 3, K, caps=False))
        m.part('head', *blob((-0.01, y * 2, 0.105), (0.012, 0.008, 0.012), B, lat=3, lon=4))
    for s, n in SIDES:
        m.part('leg' + n, *tube((0, 0, 0), (0.01, 0, -0.34), 0.016, 0.01, 4, K, caps=False))
        m.part('leg' + n, *box((0.04, 0, -0.34), (0.08, 0.04, 0.008), K))
        m.part('w' + n, *blob((-0.03, 0, 0), (0.14, 0.02, 0.07), W, lat=3, lon=5, seed=163))
    for k in range(NPEA):       # (each feather up +z from the root, its face across x)
        m.part('f%d' % k, *leaf((0, 0, 0.02), (0, 0, 0.95), (0, 0.24, 0), 'T_PEATRAIN', size=32))
    return m


def peacock_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    fan = kind == 'idle' and i % NIDLE >= NIDLE // 2       # (half the idle: displaying)
    for k in range(NPEA):
        t = k / (NPEA - 1) - 0.5
        if fan:                 # up in a fan behind it, quivering
            q = 2 * math.sin(i * 2.1 + k)
            a['f%d' % k] = (0, -12, 150 * t + q)
        else:                   # laid down behind it, a little spread, the tips near the ground
            a['f%d' % k] = (10 * t, -112, 0)
    if fan:
        a['train'] = (0, 0, 0)
        a['body'] = (0, 8, 0)
        a['neck'] = (0, -12, 0)
    if kind == 'walk':          # stepping, the head bobbing
        ph = 2 * math.pi * i / NWALK
        a['legL'] = (0, -28 * math.sin(ph), 0)
        a['legR'] = (0, 28 * math.sin(ph), 0)
        p['m']['neck'] = (0.02 * math.cos(2 * ph), 0, 0)
    elif not fan:               # pecking, looking about
        peck = (0, 1, 0, 0.5)[i % 4]
        a['neck'] = (20 * math.sin(i * 1.3), 70 * peck, 0)
    return p


def pose_list():
    out = []
    for kind, n in (('idle', NIDLE), ('walk', NWALK), ('strike', NSTRIKE), ('hurt', 1), ('dead', NDEAD),
                    ('sleep', 1)):
        out += [(kind, i) for i in range(n)]
    return out


# ---- the caves' harmless creatures (phase 4) ---------------------------------------------------

NMOTH = 4
MOTHPOS = [(0.4 * math.cos(k * 2.2), 0.4 * math.sin(k * 2.2), 0.5 + 0.25 * math.sin(k * 1.6)) for k in range(NMOTH)]


def build_moth_rig():
    # glowing moths: a few round a middle, as the butterflies, their wings giving their own
    # pale light (draw flag 64: seen in the dark)
    m = Model()
    for k in range(NMOTH):
        m.joint('b%d' % k, None, MOTHPOS[k])
        m.part('b%d' % k, *glowbox((0, 0, 0), (0.05, 0.012, 0.012), 'T_MOTH'))
        for s, n in SIDES:
            m.joint('w%s%d' % (n, k), 'b%d' % k, (0, 0.006 * s, 0))
            pts = [(0.04, 0, 0), (0.05, 0.1 * s, 0), (-0.01, 0.11 * s, 0), (-0.045, 0.07 * s, 0), (-0.04, 0, 0)]
            vs = [np.array(v) for v in pts]
            ts = [(0, j, j + 1, 'T_MOTH', [(2, 16), (30, 4), (30, 28)], 3 | 4 | 64, 255) for j in range(1, 4)]
            m.part('w%s%d' % (n, k), vs, ts)
    return m


def moth_pose(kind, i):
    # (slower than the butterflies: wide loops, a lazy beat)
    p = {'a': {}, 'm': {}}
    n = NWALK if kind == 'walk' else NIDLE
    ph = 2 * math.pi * i / n
    for k in range(NMOTH):
        q = ph + k * 1.4
        p['m']['b%d' % k] = (0.18 * math.sin(q), 0.18 * math.cos(q + k), 0.1 * math.sin(2 * q))
        p['a']['b%d' % k] = (math.degrees(q) % 360, 0, 0)
        f = 55 * abs(math.sin(ph + k * 0.9))
        p['a']['wL%d' % k] = (0, 0, f)
        p['a']['wR%d' % k] = (0, 0, -f)
    return p


def build_cavefish_rig():
    # a blind cave fish: the fish's shape, pale, no eyes
    m = Model()
    m.joint('body', None, (0, 0, 0.05))
    m.joint('tail', 'body', (-0.08, 0, 0))
    F = 'T_CAVEFISH'
    m.part('body', *blob((0, 0, 0), (0.1, 0.025, 0.045), F, lat=4, lon=6, seed=131))
    fin = [((0.04, 0, 0.04), (-0.04, 0, 0.04), (-0.03, 0, 0.075))]
    tl = [((0.0, 0, 0.0), (-0.09, 0, 0.05), (-0.07, 0, 0.0)), ((0.0, 0, 0.0), (-0.07, 0, 0.0), (-0.09, 0, -0.05))]

    def flat(tris):
        vs, ts = [], []
        for t in tris:
            k = len(vs)
            vs += [np.array(v) for v in t]
            ts.append((k, k + 1, k + 2, F, [(2, 2), (30, 4), (16, 30)], 3 | 4, None))
        return vs, ts
    m.part('body', *flat(fin))
    m.part('tail', *tube((0.02, 0, 0), (-0.03, 0, 0), 0.022, 0.012, 5, F, caps=False))
    m.part('tail', *flat(tl))
    return m


# ---- the swamp's creatures (phase 5) -------------------------------------------------------------

NCROCT = 4                  # the tail's segments


def build_croc_rig():
    # a crocodile: long and low, its back's scutes in two ridges, a flat head with a long
    # snout, the upper jaw on its own joint (it opens), short splayed legs, a tail in four
    # segments; its yellow eyes on top of its head, standing up from it (all that shows of
    # it as it floats, the rest under the water)
    m = Model()
    m.joint('body', None, (0, 0, 0.13))
    m.joint('head', 'body', (0.36, 0, 0.06))
    m.joint('jaw', 'head', (0.06, 0, 0.0))
    m.joint('t0', 'body', (-0.32, 0, 0))
    for k in range(1, NCROCT):
        m.joint('t%d' % k, 't%d' % (k - 1), (-0.2, 0, 0))
    for s_, n in SIDES:
        m.joint('fl' + n, 'body', (0.22, 0.1 * s_, -0.03))
        m.joint('hl' + n, 'body', (-0.22, 0.11 * s_, -0.03))
    C, B = 'T_CROC', 'T_CROCB'
    m.part('body', *blob((0, 0, 0), (0.38, 0.15, 0.09), C, lat=4, lon=8, seed=151))
    m.part('body', *blob((0.0, 0, -0.05), (0.33, 0.12, 0.05), B, lat=3, lon=7, seed=152))
    for s_ in (1, -1):                  # (the scutes' ridges along the back)
        m.part('body', *box((0.0, 0.05 * s_, 0.082), (0.56, 0.014, 0.02), C))
    m.part('head', *blob((0.04, 0, 0.0), (0.1, 0.1, 0.06), C, lat=4, lon=7, seed=153))
    m.part('head', *tube((0.08, 0, -0.02), (0.36, 0, -0.03), 0.06, 0.035, 6, B, seed=154))     # (the lower jaw)
    m.part('jaw', *tube((0.0, 0, 0.015), (0.32, 0, 0.0), 0.065, 0.038, 6, C, seed=155))      # (the snout)
    m.part('jaw', *box((0.17, 0, -0.035), (0.26, 0.07, 0.012), 'T_BEAK'))      # (its teeth, a pale row)
    for s_ in (1, -1):                  # (the eyes: up out of the head)
        m.part('head', *blob((0.02, 0.045 * s_, 0.07), (0.03, 0.025, 0.035), C, lat=3, lon=5))
        m.part('head', *glowbox((0.035, 0.045 * s_, 0.1), (0.016, 0.014, 0.012), 'T_GLOWY'), 'eye')
    rads = (0.1, 0.075, 0.055, 0.035, 0.012)
    for k in range(NCROCT):
        m.part('t%d' % k, *tube((0.02, 0, 0), (-0.21, 0, 0), rads[k], rads[k + 1], 6, C,
                                caps=(k == NCROCT - 1), seed=156 + k))
        m.part('t%d' % k, *box((-0.09, 0, rads[k] * 0.85), (0.05, 0.012, 0.02), C))
    for s_, n in SIDES:
        for j in ('fl', 'hl'):
            m.part(j + n, *tube((0, 0, 0), (0.02, 0.1 * s_, -0.07), 0.035, 0.025, 5, C, seed=160))
            m.part(j + n, *blob((0.04, 0.12 * s_, -0.085), (0.045, 0.03, 0.012), C, lat=3, lon=5))
    return m


def croc_pose(kind, i):
    a = {}
    p = {'a': a, 'm': {}}
    if kind in ('idle', 'sleep'):
        ph = 2 * math.pi * i / NIDLE if kind == 'idle' else 0
        for k in range(NCROCT):
            a['t%d' % k] = (8 * math.sin(ph + k * 0.8), 0, 0)
        for s_, n in SIDES:
            a['fl' + n] = (30 * s_, 0, 0)
            a['hl' + n] = (-20 * s_, 0, 0)
    elif kind == 'walk':                # (the tail sweeps, the body sways, the legs paddle)
        ph = 2 * math.pi * i / NWALK
        a['body'] = (6 * math.sin(ph), 0, 0)
        a['head'] = (-8 * math.sin(ph), 0, 0)
        for k in range(NCROCT):
            a['t%d' % k] = (22 * math.sin(ph - 0.9 * (k + 1)), 0, 0)
        for s_, n in SIDES:
            a['fl' + n] = (35 * math.sin(ph) * s_, 0, 0)
            a['hl' + n] = (-35 * math.sin(ph) * s_, 0, 0)
    elif kind == 'strike':              # (the jaws open wide, the head lifts; then it lunges and snaps)
        if i < 4:
            q = (i + 1) / 4
            a['head'] = (0, -12 * q, 0)
            a['jaw'] = (0, -42 * q, 0)
            p['m']['body'] = (-0.05 * q, 0, 0.03 * q)
        elif i == 4:
            p['m']['body'] = (0.25, 0, 0.05)
            a['head'] = (0, -6, 0)
            a['jaw'] = (0, -2, 0)
        else:
            p['m']['body'] = (0.1, 0, 0.02)
            a['jaw'] = (0, -10, 0)
        for k in range(NCROCT):
            a['t%d' % k] = (12 * math.sin(i * 1.7 + k), 0, 0)
    elif kind == 'hurt':
        a['body'] = (15, 0, 10)
        a['jaw'] = (0, -25, 0)
        for k in range(NCROCT):
            a['t%d' % k] = (25, 0, 0)
    elif kind == 'dead':                # (it rolls over, its pale belly up)
        q = (i + 1) / NDEAD
        p['root_r'] = (0, 0, 170 * q)
        p['root_t'] = (0, 0, 0.2 * q)
        a['jaw'] = (0, -20 * q, 0)
        p['eyes_off'] = q > 0.6
    return p


NDFLY = 3
DFLYPOS = [(0.4 * math.cos(k * 2.1), 0.4 * math.sin(k * 2.1), 0.5 + 0.2 * math.sin(k * 1.3)) for k in range(NDFLY)]


def build_dfly_rig():
    # dragonflies: a few round a middle, a long thin blue-green body, two pairs of clear wings
    m = Model()
    for k in range(NDFLY):
        m.joint('b%d' % k, None, DFLYPOS[k])
        m.part('b%d' % k, *box((-0.03, 0, 0), (0.06, 0.006, 0.006), 'T_DFLYB'))
        m.part('b%d' % k, *box((0.04, 0, 0), (0.012, 0.012, 0.01), 'T_DFLYB'))
        for s_, n in SIDES:
            for (w, x0) in (('f', 0.02), ('h', -0.005)):
                m.joint('w%s%s%d' % (w, n, k), 'b%d' % k, (x0, 0.005 * s_, 0.004))
                pts = [(0.008, 0, 0), (0.01, 0.075 * s_, 0), (-0.008, 0.08 * s_, 0), (-0.01, 0, 0)]
                vs = [np.array(v) for v in pts]
                ts = [(0, 1, 2, 'T_DFLY', [(1, 12), (31, 13), (31, 20)], 3 | 4, 220),
                      (0, 2, 3, 'T_DFLY', [(1, 12), (31, 20), (1, 20)], 3 | 4, 220)]
                m.part('w%s%s%d' % (w, n, k), vs, ts)
    return m


def dfly_pose(kind, i):
    # (darting: quick zigzags, then a hover; the wings a blur of small beats)
    p = {'a': {}, 'm': {}}
    n = NWALK if kind == 'walk' else NIDLE
    ph = 2 * math.pi * i / n
    for k in range(NDFLY):
        q = ph + k * 2.0
        p['m']['b%d' % k] = (0.2 * math.sin(q) * abs(math.sin(2 * q)), 0.2 * math.cos(q + k), 0.05 * math.sin(3 * q))
        p['a']['b%d' % k] = ((math.degrees(q) + 90 * (i % 2)) % 360, 0, 0)
        f = 25 * math.sin(4 * ph + k)
        for n_, sg in (('L', 1), ('R', -1)):
            p['a']['wf%s%d' % (n_, k)] = (0, 0, f * sg)
            p['a']['wh%s%d' % (n_, k)] = (0, 0, -f * sg)
    return p


def build_rigged(m, posefn):
    tris = m.tris()
    poses = [m.verts(posefn(k, i)) for (k, i) in pose_list()]
    return poses, [(v, t, uv, df, lt) for (v, t, uv, df, lt) in tris]


def light_tris(poses, tris, part_centroid=None):
    # each triangle's own light (0-255), from the rest pose (the first idle): lit from
    # above, a little from the front; corners of the glowing parts keep theirs
    p = poses[0]
    c = p.mean(axis=0)
    out = []
    for (v, tex, uv, df, lt) in tris:
        if lt is not None:
            out.append((v, tex, uv, df, lt))
            continue
        a, b, cc = p[v[0]], p[v[1]], p[v[2]]
        n = np.cross(b - a, cc - a)
        ln = np.linalg.norm(n)
        if ln < 1e-12:
            out.append((v, tex, uv, df, 180))
            continue
        n = n / ln
        m = (a + b + cc) / 3
        k = m - np.array((c[0], c[1], m[2]))            # (outward: from the model's middle)
        if np.dot(n, k) < 0 and abs(n[2]) < 0.6:
            n = -n
        elif abs(n[2]) >= 0.6 and n[2] < 0 and m[2] > c[2]:
            n = -n
        l = 0.55 + 0.38 * max(0.0, n[2]) + 0.12 * max(0.0, n[0]) - 0.1 * max(0.0, -n[2])
        out.append((v, tex, uv, df, int(max(60, min(255, l * 255)))))
    return out


def build_all():
    # [viper, creeper, warden, jaguar, bat, spider, macaque, guardian, leech, deer, parrot, fish, fireflies,
    # buffalo, chicken, frog, carp, butterflies, peacock, hornets, eagle, egret, moths, cave fish]: (poses: a vertex array each, triangles: (corners, texture,
    # uv, draw flags, light))
    out = []
    pv, tv = build_viper()
    out.append((pv, light_tris(pv, tv)))
    pc, tc = build_rigged(build_creeper_rig(), creeper_pose)
    out.append((pc, light_tris(pc, tc)))
    pw, tw = build_rigged(build_warden_rig(), warden_pose)
    out.append((pw, light_tris(pw, tw)))
    for rig, posefn in ((build_jaguar_rig, jaguar_pose), (build_bat_rig, bat_pose), (build_spider_rig, spider_pose),
                        (build_macaque_rig, macaque_pose), (build_guardian_rig, guardian_pose),
                        (build_leech_rig, leech_pose), (build_deer_rig, deer_pose),
                        (build_parrot_rig, parrot_pose), (build_fish_rig, fish_pose),
                        (build_firefly_rig, firefly_pose), (build_buffalo_rig, buffalo_pose),
                        (build_chicken_rig, chicken_pose), (build_frog_rig, frog_pose),
                        (build_carp_rig, fish_pose), (build_butterfly_rig, butterfly_pose),
                        (build_peacock_rig, peacock_pose), (build_hornet_rig, hornet_pose),
                        (build_eagle_rig, eagle_pose), (build_egret_rig, egret_pose),
                        (build_moth_rig, moth_pose), (build_cavefish_rig, fish_pose),
                        (build_croc_rig, croc_pose), (build_dfly_rig, dfly_pose)):
        pp, tt = build_rigged(rig(), posefn)
        out.append((pp, light_tris(pp, tt)))
    # the lost city's monkeys and dusk bats: the macaque's and the bat's own (the same objects:
    # their poses are stored once)
    out.append(out[6])
    out.append(out[4])
    pp, tt = build_rigged(build_native_rig(), guardian_pose)     # (28: the ziggurat's natives)
    out.append((pp, light_tris(pp, tt)))
    return out
