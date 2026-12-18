# vinemodels.py - Vinecrown's enemies as triangle models (vinegen.py uses it): a viper, a
# creeper and a warden, each a mesh whose triangles stay the same and whose vertices are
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


def pose_list():
    out = []
    for kind, n in (('idle', NIDLE), ('walk', NWALK), ('strike', NSTRIKE), ('hurt', 1), ('dead', NDEAD),
                    ('sleep', 1)):
        out += [(kind, i) for i in range(n)]
    return out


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
    # [viper, creeper, warden]: (poses: a vertex array each, triangles: (corners, texture,
    # uv, draw flags, light))
    out = []
    pv, tv = build_viper()
    out.append((pv, light_tris(pv, tv)))
    pc, tc = build_rigged(build_creeper_rig(), creeper_pose)
    out.append((pc, light_tris(pc, tc)))
    pw, tw = build_rigged(build_warden_rig(), warden_pose)
    out.append((pw, light_tris(pw, tw)))
    return out
