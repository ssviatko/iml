#!/usr/bin/env python3
# vinesnd.py - Vinecrown's sound effects (docs/game-sound.md, docs/vinecrown.md), made with
# audio/sndlib.py: vinesnd.bin (the samples, loaded at $240000, after the common data) and
# the driver's tables, vinesnd.i (68000) and vinesnd.a (65816). No music: the jungle's
# own sounds are the effects.
#
# usage: python3 vinesnd.py [outdir]

import os, sys, random
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'audio'))
from sndlib import *

R = 22050
Q = 11025                   # (the long, low ones)
b = Bank('vinesnd', 0x2B0000)

# ---- the machete
b.effect('swing', noise(R, 0.16, 1500, 2.5, attack=0.35, cut_end=6000, vol=0.7), vol=0x9000)
b.effect('hit', mix(noise(R, 0.12, 2500, 14, vol=0.9),
                    sweep(R, 0.12, 180, 70, w_sine(), decay=10, vol=0.9)))
b.effect('clang', tone(R, 0.3, [(1350, 0.7, 18), (2900, 0.4, 26), (4100, 0.2, 30)], vol=0.6), vol=0xa000)
b.effect('cut', concat(noise(R, 0.05, 7000, 10, vol=0.8),
                       noise(R, 0.3, 3500, 5, rnd=random.Random(3), cut_end=1200, vol=0.6)))

# ---- the enemies: noticing you, striking, dying
b.effect('hiss', noise(R, 0.45, 7500, 3, attack=0.15, cut_end=5000, vol=0.6), vol=0xa000)
b.effect('rustle', mix(noise(R, 0.4, 2200, 4, attack=0.1, rnd=random.Random(11), vol=0.7),
                       noise(R, 0.4, 600, 4, attack=0.2, rnd=random.Random(12), vol=0.4)))
b.effect('groan', mix(sweep(Q, 0.7, 70, 52, w_saw(), curve=1, decay=2, vol=0.6),
                      noise(Q, 0.7, 300, 2, attack=0.2, vol=0.4)), rate=Q)
b.effect('lash', concat(noise(R, 0.12, 1200, 1, attack=0.8, cut_end=6000, vol=0.6),
                        noise(R, 0.06, 5000, 12, vol=0.9)))
b.effect('slam', mix(noise(Q, 0.5, 900, 6, vol=1.0), sweep(Q, 0.45, 90, 35, w_sine(), decay=5, vol=1.0)),
         rate=Q)
b.effect('viperdie', sweep(R, 0.4, 900, 200, w_saw(), curve=0.7, decay=4, vol=0.4), vol=0xa000)
b.effect('creepdie', concat(noise(R, 0.08, 3000, 6, vol=0.9),
                            noise(R, 0.5, 1200, 4, rnd=random.Random(5), cut_end=300, vol=0.7)))
b.effect('crumble', mix(*[noise(Q, 1.1, 1200 - 250 * i, 3 + i, rnd=random.Random(20 + i), vol=0.6)
                          for i in range(3)],
                        sweep(Q, 0.6, 70, 30, w_sine(), decay=4, vol=0.7)), rate=Q)

# ---- you
b.effect('hurt', mix(sweep(R, 0.22, 210, 120, w_tri(), curve=0.8, decay=5, vol=0.8),
                     noise(R, 0.1, 1800, 12, vol=0.5)))
b.effect('dead', concat(sweep(R, 0.3, 300, 160, w_tri(), decay=2, vol=0.8),
                        sweep(R, 0.9, 160, 55, w_tri(), curve=0.6, decay=3, vol=0.8)))
b.effect('jump', sweep(R, 0.08, 160, 260, w_tri(), decay=4, vol=0.4), vol=0x8000)
b.effect('land', mix(noise(R, 0.1, 700, 12, vol=0.8), sweep(R, 0.1, 110, 60, w_sine(), decay=10, vol=0.7)),
         vol=0xb000)
# ---- water, from its physics: a bubble in water rings as a damped sine whose pitch rises as
# it shrinks and rises (Minnaert: the smaller, the higher); a splash or a stroke is a cloud
# of them (thick at first, thinning) over a band of churned noise; lapping is a soft slosh
# with a few low plops; a river, bubbles all the time over a low roar


import math as _m


def bubble(rate, f0, life, rise=0.6, vol=1.0):
    # one bubble: f0 rising by RISE over its life, dying away in it
    n = int(life * rate)
    ph, out = 0.0, []
    for i in range(n):
        t = i / n
        ph += f0 * (1 + rise * t) / rate
        att = min(1.0, i / (0.0015 * rate))
        out.append(_m.sin(2 * _m.pi * ph) * _m.exp(-5.0 * t) * att * vol)
    return out


def bubbles(rate, dur, count, fmin, fmax, seed, early=2.0, vol=1.0, life=(0.015, 0.05)):
    # a cloud of COUNT bubbles over DUR (EARLY: how much they crowd its start), their sizes
    # spread evenly on a log scale between FMIN and FMAX (the small ones die faster)
    rr = random.Random(seed)
    out = [0.0] * int(dur * rate)
    for k in range(count):
        t0 = dur * rr.random() ** early
        f = fmin * (fmax / fmin) ** rr.random()
        lf = life[1] - (life[1] - life[0]) * _m.log(f / fmin) / _m.log(fmax / fmin + 1e-9)
        a = rr.uniform(0.35, 1.0) * (fmin / f) ** 0.3
        b_ = bubble(rate, f, lf * rr.uniform(0.7, 1.3), rr.uniform(0.3, 1.0), a)
        i0 = int(t0 * rate)
        for i, v in enumerate(b_):
            if i0 + i < len(out):
                out[i0 + i] += v
    return normalize(out, vol)


def band(rate, dur, lo, hi, seed, env, vol=1.0):
    # noise between LO and HI (the difference of two low passes), shaped by ENV(t 0-1)
    rr = random.Random(seed)
    n = int(dur * rate)
    a1 = 1 - _m.exp(-2 * _m.pi * hi / rate)
    a2 = 1 - _m.exp(-2 * _m.pi * lo / rate)
    y1 = y2 = 0.0
    out = []
    for i in range(n):
        x = rr.uniform(-1, 1)
        y1 += a1 * (x - y1)
        y2 += a2 * (y1 - y2)
        out.append((y1 - y2) * env(i / n))
    return normalize(out, vol)


def swell(att, dec):
    # an envelope: rising over ATT of the time, then falling away
    return lambda t: (t / att) if t < att else _m.exp(-dec * (t - att))


def stroke(seed, dur=0.32):
    # a swimming stroke, or a step into water: the hand going in (a churn of water, a soft
    # rise), and the bubbles it drags down
    return mix(band(R, dur, 180, 1300, seed, swell(0.18, 6.0), vol=0.5),
               band(R, dur, 1500, 5000, seed + 1, swell(0.08, 12.0), vol=0.12),
               concat(silence(R, 0.03), bubbles(R, dur - 0.03, 26, 350, 2600, seed + 2, early=2.2, vol=0.5)))


b.effect('splash', concat(stroke(9), silence(R, 0.05), stroke(31, 0.28)), vol=0xc000)

# ---- the temple
b.effect('fruit', concat(sweep(R, 0.06, 500, 900, w_sine(), decay=1, vol=0.7),
                         sweep(R, 0.12, 900, 1300, w_sine(), decay=4, vol=0.7)))
b.effect('idol', concat(*[tone(R, d, [(f, 1, 5), (2 * f, 0.3, 9), (3 * f, 0.15, 12)], vol=0.7)
                          for (f, d) in ((784, 0.1), (988, 0.1), (1175, 0.1), (1568, 0.6))]))
b.effect('grind', mix(noise(Q, 2.4, 260, 0.6, attack=0.08, vol=0.8),
                      noise(Q, 2.4, 1100, 1.2, attack=0.05, rnd=random.Random(4), vol=0.35),
                      sweep(Q, 2.4, 48, 40, w_saw(), decay=1, vol=0.3)), rate=Q)
b.effect('thunk', mix(sweep(R, 0.18, 140, 90, w_sine(), decay=8, vol=0.8), noise(R, 0.06, 900, 10, vol=0.5)),
         vol=0xb000)
b.effect('crush', mix(noise(Q, 0.7, 1400, 5, cut_end=200, vol=1.0),
                      sweep(Q, 0.5, 100, 30, w_sine(), decay=4, vol=1.0)), rate=Q)
b.effect('dart', mix(noise(R, 0.1, 6000, 6, cut_end=3000, vol=0.6),
                     sweep(R, 0.04, 400, 200, w_square(), decay=8, vol=0.2)), vol=0x9000)
b.effect('stir', mix(noise(Q, 1.6, 150, 1.5, attack=0.3, vol=0.9),
                     sweep(Q, 1.6, 40, 32, w_saw(), decay=1.5, vol=0.4)), rate=Q)
b.effect('win', concat(*[tone(R, d, [(f, 1, 3), (1.5 * f, 0.4, 5), (2 * f, 0.3, 6)], vol=0.7)
                         for (f, d) in ((523, 0.14), (659, 0.14), (784, 0.14), (1047, 0.3),
                                        (784, 0.12), (1047, 0.9))]))

# ---- the journey
b.effect('coin', concat(tone(R, 0.06, [(1976, 1, 14), (3951, 0.4, 20)], vol=0.6),
                        tone(R, 0.35, [(2637, 1, 7), (5274, 0.35, 11)], vol=0.6)), vol=0xa000)
b.effect('relic', concat(*[tone(R, d, [(f, 1, 3), (2 * f, 0.4, 5), (3 * f, 0.2, 7)], vol=0.6)
                           for (f, d) in ((659, 0.12), (831, 0.12), (988, 0.12), (1319, 0.12), (1661, 0.7))]))
b.effect('save', mix(tone(R, 1.2, [(523, 1, 2), (784, 0.6, 2.5), (1047, 0.4, 3)], vol=0.5),
                     sweep(R, 1.2, 1500, 3000, w_sine(), decay=3, vol=0.15)))
b.effect('open', concat(sweep(Q, 0.5, 60, 90, w_saw(), decay=1, vol=0.5),
                        tone(Q, 1.0, [(392, 1, 2), (587, 0.7, 2), (784, 0.5, 2.5)], vol=0.6)), rate=Q)
b.effect('totem', concat(noise(R, 0.4, 3000, 2, attack=0.5, vol=0.6),
                         sweep(R, 0.9, 200, 900, w_tri(), curve=0.6, decay=2, vol=0.7)))
b.effect('herb', concat(noise(R, 0.12, 4000, 8, vol=0.5),
                        sweep(R, 0.3, 400, 700, w_sine(), decay=3, vol=0.6)))

# ---- the hazards
# (wood creaking, from its physics: two surfaces stick and slip, a rapid train of tiny
# slips whose rate glides up and down as the strain changes (the creak's pitch), each slip
# ringing the timber's resonances, a little grit in it)


def _ring(x, modes, rate):
    st = [[0.0, 0.0] for _ in modes]
    co = []
    for (F, bw, g) in modes:
        rad = _m.exp(-_m.pi * bw / rate)
        co.append((2 * rad * _m.cos(2 * _m.pi * F / rate), -rad * rad, g * (1 - rad)))
    out = []
    for v in x:
        y_ = 0.0
        for k, (a1, a2, g0) in enumerate(co):
            y = g0 * v + a1 * st[k][0] + a2 * st[k][1]
            st[k][1], st[k][0] = st[k][0], y
            y_ += y
        out.append(y_)
    return out


def creakw(dur, path, seed, modes):
    # path: (part of dur, slips a second) points, the rate between them glides
    rr = random.Random(seed)
    n = int(dur * Q)
    x, nextp = [], 0.0
    for i in range(n):
        t = i / n
        for j in range(len(path) - 1):
            if path[j][0] <= t <= path[j + 1][0]:
                u = (t - path[j][0]) / (path[j + 1][0] - path[j][0])
                rate_ = path[j][1] + (path[j + 1][1] - path[j][1]) * (0.5 - 0.5 * _m.cos(_m.pi * u))
                break
        env = min(1.0, t / 0.08) * min(1.0, (1 - t) / 0.12)
        v = 0.04 * rr.uniform(-1, 1) * env
        if i >= nextp:
            v += rr.uniform(0.6, 1.0) * env
            nextp = i + Q / rate_ * rr.uniform(0.88, 1.12)
        x.append(v)
    return _ring(x, modes, Q)


_WOOD = ((330, 45, 1.0), (610, 55, 0.8), (980, 70, 0.6), (1480, 90, 0.45), (2250, 130, 0.3))
b.effect('creak', normalize(concat(creakw(0.5, ((0, 40), (0.35, 160), (0.7, 210), (1, 120)), 301, _WOOD),
                                   silence(Q, 0.07),
                                   creakw(0.36, ((0, 70), (0.5, 140), (1, 60)), 302, _WOOD))), rate=Q)

# (a boulder rolling, made to be played over and over while it rolls: a deep rumble of the
# ground under it, a heavy thump as a lumpy face comes round, gravel and grit crunching
# under it; steady, with short fades, so the repeats run on into each other)


def rumblew(dur, seed):
    rr = random.Random(seed)
    n = int(dur * Q)
    low, lo2 = 0.0, 0.0
    grit = []
    for i in range(n):
        low += (rr.uniform(-1, 1) - low) * 0.025       # (the ground: noise under 50 Hz or so)
        lo2 += (low - lo2) * 0.05
        g = 0.0
        if rr.random() < 90 / Q:                         # (a stone crunched)
            g = rr.uniform(0.3, 1.0) * (1 if rr.random() < 0.5 else -1)
        grit.append(g)
    grit = _ring(grit, ((420, 160, 1.0), (900, 260, 0.7), (1700, 400, 0.4)), Q)
    out = []
    thump = int(0.12 * n)
    for i in range(n):
        t = i / n
        v = 9.0 * lo2 * (1 + 0.25 * _m.sin(2 * _m.pi * 7 * t)) + 1.6 * grit[i]
        if i >= thump:                                   # (the lumpy face coming down)
            k = (i - thump) / Q
            v += 0.9 * _m.exp(-k / 0.05) * _m.sin(2 * _m.pi * (55 - 120 * k) * k)
        env = min(1.0, t / 0.04) * min(1.0, (1 - t) / 0.14)
        out.append(v * env)
    return normalize(lowpass(out, 2500, Q), 0.9)


b.effect('rumble', rumblew(0.5, 311), rate=Q)
b.effect('swish', noise(R, 0.35, 900, 3, attack=0.45, cut_end=3000, vol=0.7), vol=0xa000)
b.effect('crack', concat(noise(R, 0.04, 6000, 20, vol=1.0),
                         mix(noise(R, 0.35, 1500, 6, rnd=random.Random(33), vol=0.6),
                             sweep(R, 0.3, 160, 70, w_saw(), decay=6, vol=0.4))))
b.effect('ignite', mix(noise(Q, 0.9, 700, 2.5, attack=0.15, vol=1.0),
                       sweep(Q, 0.9, 60, 140, w_saw(), curve=0.7, decay=2, vol=0.4)), rate=Q)
b.effect('crackle', concat(*[mix(noise(R, 0.025, 5000, 30, rnd=random.Random(40 + i), vol=0.6 + 0.08 * (i % 3)),
                                 silence(R, 0.025)) for i in range(14)]), vol=0x9000)
b.effect('steam', noise(R, 1.1, 6000, 2, attack=0.08, cut_end=2500, vol=0.8))
b.effect('click', mix(noise(R, 0.03, 4000, 30, vol=0.9), sweep(R, 0.05, 900, 600, w_square(), decay=20, vol=0.3)))
b.effect('squelch', concat(noise(R, 0.08, 500, 6, vol=0.8),
                           sweep(R, 0.15, 220, 120, w_sine(), curve=0.8, decay=5, vol=0.7)))
b.effect('scream', concat(sweep(R, 0.5, 700, 450, w_tri(), curve=0.8, decay=0.5, vol=0.6),
                          sweep(R, 0.8, 450, 150, w_tri(), curve=0.7, decay=2.5, vol=0.6)))
b.effect('thud', mix(noise(Q, 0.4, 600, 8, vol=1.0), sweep(Q, 0.35, 80, 35, w_sine(), decay=6, vol=1.0)),
         rate=Q)
b.effect('leaves', mix(noise(R, 0.5, 3000, 3, attack=0.05, rnd=random.Random(45), vol=0.7),
                       noise(R, 0.5, 900, 4, rnd=random.Random(46), vol=0.5)))

# ---- stage 3b: the new creatures (noticing you, striking, dying) and the thief
# (a jaguar's growl, from how a big cat makes it: its huge vocal folds flap slowly and
# chaotically, 35-70 times a second, each flap a burst of turbulent air more than a click
# (strength and spacing jittering, flaps falling into uneven pairs: the rattle), a weak
# tone at the flapping rate under it (the chest), the bursts ringing the throat's
# resonances, which move as the jaw opens: a closed-mouth rumble, "rrrr", swelling into an
# open snarl, "RAAWR", that falls away; breath through it all)


def growl(dur, seed, split=0.5, pitch=1.0, fall=0.0):
    rr = random.Random(seed)
    n = int(dur * Q)
    out, nextp, odd, burst, ph = [], 0.0, False, 0.0, 0.0
    st = [[0.0, 0.0] for _ in range(4)]
    bdec = _m.exp(-1 / (0.006 * Q))         # (a burst dies in about 6 ms)
    for i in range(n):
        t = i / n
        if t < split:                       # (the rumble: low, mouth shut)
            u = t / split
            env = 0.25 + 0.55 * min(1.0, u / 0.3)
            open_ = 0.0
            f0 = 38 + 10 * u
        else:                               # (the snarl: the jaw drops, louder, higher, then falls)
            u = (t - split) / (1 - split)
            env = 2.0 * min(1.0, 0.8 + u / 0.15 * 0.2) * (1.0 if u < 0.45 else max(0.0, (1 - u) / 0.55) ** 1.5)
            open_ = min(1.0, u / 0.2) * (1.0 if u < 0.6 else max(0.25, (1 - u) / 0.4))
            f0 = 62 + 14 * min(1.0, u / 0.25) - 22 * max(0.0, u - 0.5)
        f0 *= pitch * (1 - fall * t) * (1 + 0.06 * _m.sin(2 * _m.pi * 4.3 * t))
        if i >= nextp:                      # (a flap)
            burst = (0.6 if odd else 1.0) * rr.uniform(0.55, 1.0)
            odd = not odd
            nextp = i + Q / f0 * rr.uniform(0.8, 1.2) * (1.12 if odd else 0.9)
        burst *= bdec
        ph += f0 / Q
        x = burst * (rr.uniform(-1, 1) * 0.9 + 0.5) + 0.07 * rr.uniform(-1, 1)
        chest = 0.22 * burst * _m.sin(2 * _m.pi * ph)
        # the throat's resonances: F1 280 shut to 680 open, F2 750 to 1250, F3, F4
        form = ((280 + 400 * open_, 110 + 90 * open_, 1.0), (750 + 500 * open_, 170, 0.6 + 0.2 * open_),
                (1700 + 500 * open_, 260, 0.25 + 0.2 * open_), (2600, 380, 0.1 * open_))
        v = 0.0
        for k, (F, bw, g) in enumerate(form):
            rad = _m.exp(-_m.pi * bw / Q)
            y = g * (1 - rad) * x + 2 * rad * _m.cos(2 * _m.pi * F / Q) * st[k][0] - rad * rad * st[k][1]
            st[k][1], st[k][0] = st[k][0], y
            v += y
        out.append((v * 4.0 + chest) * env)
    return normalize(lowpass(out, 3200, Q))


b.effect('growl', growl(1.4, 517), rate=Q)
# (its pounce: the snarl alone, short, higher; its death: a low growl sinking away)
b.effect('roar', growl(0.75, 523, split=0.06, pitch=1.25), rate=Q)
b.effect('yowl', growl(1.2, 529, split=0.2, pitch=0.9, fall=0.45), rate=Q, vol=0xd000)
b.effect('squeak', concat(sweep(R, 0.05, 3800, 4600, w_tri(), decay=6, vol=0.5),
                          sweep(R, 0.06, 4200, 3600, w_tri(), decay=8, vol=0.5)), vol=0x9000)
b.effect('bite', mix(noise(R, 0.07, 3500, 18, vol=0.9), sweep(R, 0.06, 400, 200, w_square(), decay=14, vol=0.3)))
b.effect('batdie', sweep(R, 0.35, 4200, 1500, w_tri(), curve=0.7, decay=4, vol=0.45), vol=0x9000)
b.effect('skitter', concat(*[noise(R, 0.025, 5000, 30, rnd=random.Random(60 + i), vol=0.7) +
                             [0] * 300 for i in range(7)]), vol=0x9000)
b.effect('chitter', concat(*[sweep(R, 0.04, 1800 + 200 * i, 1200, w_square(), decay=10, vol=0.3)
                             for i in range(5)]), vol=0x9000)
b.effect('chatter', concat(*[sweep(R, 0.07, 900 + 150 * (i % 3), 1500, w_tri(), decay=6, vol=0.5)
                             for i in range(6)]))
b.effect('shriek', sweep(R, 0.5, 1400, 2200, w_tri(), curve=1.3, decay=3, vol=0.5), vol=0xa000)
b.effect('warcry', concat(sweep(Q, 0.25, 160, 240, w_saw(), decay=0.5, vol=0.5),
                          sweep(Q, 0.5, 240, 200, w_saw(), decay=2.5, vol=0.5)), rate=Q)
b.effect('throw', noise(R, 0.3, 2000, 3, attack=0.5, cut_end=4000, rnd=random.Random(70), vol=0.7))
b.effect('guarddie', concat(sweep(Q, 0.2, 220, 180, w_saw(), decay=1, vol=0.5),
                            sweep(Q, 0.7, 180, 70, w_saw(), curve=0.7, decay=3, vol=0.5)), rate=Q)
b.effect('slurp', concat(sweep(R, 0.12, 300, 700, w_sine(), decay=3, vol=0.6),
                         noise(R, 0.1, 900, 8, rnd=random.Random(71), vol=0.5)))
b.effect('steal', concat(sweep(R, 0.06, 1200, 1800, w_tri(), decay=6, vol=0.5),
                         sweep(R, 0.06, 1500, 2300, w_tri(), decay=6, vol=0.5),
                         tone(R, 0.15, [(1976, 1, 14), (3951, 0.4, 20)], vol=0.5)))

# ---- stage 3c: the harmless creatures startled, and the machete stood down
b.effect('snort', concat(noise(R, 0.12, 700, 5, attack=0.1, rnd=random.Random(80), vol=0.8),
                         noise(R, 0.18, 500, 4, rnd=random.Random(81), vol=0.6)))
b.effect('squawk', concat(sweep(R, 0.12, 1300, 1900, w_saw(), decay=2, vol=0.45),
                          sweep(R, 0.18, 1900, 1100, w_saw(), curve=0.8, decay=3, vol=0.45)), vol=0x9000)
b.effect('flutter', concat(*[noise(R, 0.04, 1800, 12, rnd=random.Random(82 + i), vol=0.7) + [0] * 500
                             for i in range(8)]), vol=0x9000)
b.effect('blub', concat(bubble(R, 520, 0.05, 0.7, 0.8), silence(R, 0.03), bubble(R, 760, 0.04, 0.7, 0.6),
                        bubble(R, 640, 0.045, 0.6, 0.5)), vol=0x9000)
b.effect('sheathe', mix(noise(R, 0.35, 5000, 3, attack=0.3, cut_end=3000, rnd=random.Random(86), vol=0.4),
                        tone(R, 0.35, [(1320, 0.4, 6), (2640, 0.2, 9)], vol=0.25)))

# ---- phase 1: the village's creatures (a buffalo's low, a hen's cluck, a frog's croak)
b.effect('moo', mix(sweep(Q, 1.0, 110, 85, w_saw(), curve=1, decay=1.2, vol=0.55),
                    sweep(Q, 1.0, 220, 170, w_tri(), curve=1, decay=1.4, vol=0.25)), rate=Q)
b.effect('cluck', concat(*[sweep(R, 0.05, 700 + 120 * (i % 2), 450, w_square(), decay=12, vol=0.4) + [0] * 900
                           for i in range(4)]), vol=0x9000)
b.effect('croak', concat(*[mix(sweep(R, 0.09, 260, 200, w_saw(), decay=3, vol=0.5),
                               noise(R, 0.09, 700, 6, rnd=random.Random(90 + i), vol=0.3)) + [0] * 600
                           for i in range(3)]))

# ---- phase 3: the gorge's hornets (a buzz), eagle (a high falling cry), egret (a harsh croak)
b.effect('buzz', mix(*[sweep(R, 0.5, f, f * 1.04, w_saw(), decay=1.2, vol=0.18) for f in (190, 203, 247, 262)],
                     noise(R, 0.5, 2500, 1.5, attack=0.2, rnd=random.Random(61), vol=0.15)), vol=0xa000)
b.effect('eaglecry', concat(sweep(R, 0.12, 1900, 2500, w_tri(), decay=1, vol=0.5),
                            sweep(R, 0.55, 2500, 1500, w_tri(), curve=0.7, decay=3, vol=0.5)))
b.effect('falls', mix(noise(Q, 1.6, 500, 0.3, rnd=random.Random(63), vol=0.8),
                    noise(Q, 1.6, 1500, 0.3, rnd=random.Random(64), vol=0.45),
                    noise(Q, 1.6, 180, 0.3, rnd=random.Random(65), vol=0.6)), rate=Q)
b.effect('fallsfar', mix(noise(Q, 1.6, 350, 0.3, rnd=random.Random(66), vol=0.5),
                        noise(Q, 1.6, 150, 0.3, rnd=random.Random(67), vol=0.4)), rate=Q, vol=0x5000)
b.effect('river', mix(band(R, 1.2, 120, 900, 68, lambda t: 0.8 + 0.2 * _m.sin(t * 9.0), vol=0.4),
                      band(R, 1.2, 1200, 4000, 69, lambda t: 1.0, vol=0.1),
                      bubbles(R, 1.2, 70, 280, 1900, 70, early=1.0, vol=0.45, life=(0.02, 0.07))), vol=0x8000)
# (an egret's call: a heron's hoarse croak, "kraak", twice: a low buzzy voice, its pitch
# wavering and falling, rattled by the syrinx (fast pulses), its harmonics shaped round two
# formants as a harsh "aa", a breath of noise through it)


def croak(dur, f0, f1, seed):
    rr = random.Random(seed)
    n = int(dur * R)
    ph, out = 0.0, []
    form = ((950, 260, 1.0), (1700, 380, 0.6), (2800, 500, 0.25))
    for i in range(n):
        t = i / n
        f = (f0 + (f1 - f0) * t) * (1 + 0.04 * _m.sin(2 * _m.pi * 7 * t) + 0.02 * rr.uniform(-1, 1))
        ph += f / R
        v = 0.0
        for k in range(1, int(3600 / f) + 1):
            fk = k * f
            w = sum(a * _m.exp(-((fk - F) / bw) ** 2) for (F, bw, a) in form) + 0.05
            v += w * _m.sin(2 * _m.pi * ph * k) / k ** 0.3
        rasp = 0.35 + 0.65 * max(0.0, _m.sin(2 * _m.pi * 62 * i / R)) ** 0.5
        env = min(1.0, t / 0.06) * (1 if t < 0.7 else (1 - t) / 0.3)
        out.append((v * rasp + 0.6 * rr.uniform(-1, 1) * rasp) * env)
    return normalize(lowpass(out, 4200, R))


b.effect('egretcroak', concat(croak(0.24, 300, 235, 621), silence(R, 0.08), croak(0.2, 285, 225, 622)), vol=0xb000)

# ---- phase 4: the caves' water dripping (a plink and its echo), the draught down the shaft
# (a low moan), the lake lapping at its shore
b.effect('drip', mix(sweep(R, 0.12, 1700, 2600, w_sine(), curve=1.5, decay=14, vol=0.6),
                     concat(silence(R, 0.16), sweep(R, 0.1, 1700, 2600, w_sine(), curve=1.5, decay=16, vol=0.22)),
                     concat(silence(R, 0.31), sweep(R, 0.08, 1700, 2600, w_sine(), curve=1.5, decay=18, vol=0.08))),
         vol=0x9000)
b.effect('cavewind', mix(noise(Q, 1.8, 260, 0.6, attack=0.4, rnd=random.Random(401), vol=0.7),
                         sweep(Q, 1.8, 92, 78, w_sine(), curve=1, decay=0.8, vol=0.25)), rate=Q, vol=0x8000)
b.effect('lap', concat(mix(band(R, 0.3, 120, 800, 402, swell(0.45, 7.0), vol=0.5),
                           concat(silence(R, 0.12), bubbles(R, 0.18, 6, 220, 700, 404, early=1.0, vol=0.35))),
                       mix(band(R, 0.34, 100, 650, 403, swell(0.5, 6.0), vol=0.4),
                           concat(silence(R, 0.15), bubbles(R, 0.19, 5, 200, 600, 405, early=1.0, vol=0.3)))),
         vol=0x8000)

# ---- phase 5: the swamp's gas bubbling up (a few low gulps, rising), a crocodile's jaws
# snapping shut (a hard clack and a thump)
b.effect('bubble', concat(*[bubble(Q, 95 + 30 * k, 0.12 + 0.03 * (k % 2), rise=0.8, vol=0.8) + [0] * (250 + 260 * (k % 3))
                           for k in (0, 2, 1, 3)]), rate=Q, vol=0x9000)
b.effect('snap', mix(noise(R, 0.05, 3000, 30, rnd=random.Random(501), vol=1.0),
                     sweep(R, 0.14, 160, 60, w_sine(), decay=9, vol=0.9)), vol=0xb000)

# ---- phase 2: the jungle's peacock (its loud two-part cry, "may-AWW")
b.effect('peacock', concat(sweep(R, 0.16, 900, 1300, w_saw(), decay=2, vol=0.4),
                           sweep(R, 0.42, 1500, 1050, w_saw(), curve=0.7, decay=2.5, vol=0.45)), vol=0xa000)

# ---- phase 6: the lost city's flame jets: the hiss and the fire's roar, at 80% (the same
# samples, played quieter)


def alias(new, old, vol):
    f_ = b.fx[b.fxnum(old)]
    b.fx.append((new, f_[1], f_[2], f_[3], vol))


alias('jethiss', 'hiss', 0x8000)
alias('jetroar', 'ignite', 0xcccc)

b.write(sys.argv[1] if len(sys.argv) > 1 else '.')
