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
b = Bank('vinesnd', 0x2A0000)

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
# (paddling: two soft strokes, each a swell of muffled water and a few small bubbles, no
# sharp start: it was a burst, and sounded like a blow)


def stroke(seed):
    rr = random.Random(seed)
    return mix(noise(R, 0.24, 1400, 5, attack=0.45, rnd=rr, cut_end=500, vol=0.55),
               noise(R, 0.24, 3200, 7, attack=0.3, rnd=random.Random(seed + 1), vol=0.18),
               concat(silence(R, 0.05), sweep(R, 0.05, 380, 720, w_sine(), decay=6, vol=0.22),
                      sweep(R, 0.04, 520, 900, w_sine(), decay=7, vol=0.16),
                      sweep(R, 0.06, 300, 610, w_sine(), decay=6, vol=0.14)))


b.effect('splash', concat(stroke(9), silence(R, 0.07), stroke(31)), vol=0xc000)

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
b.effect('creak', concat(*[sweep(Q, 0.18, f, f * 0.8, w_saw(), curve=1, decay=1.5, vol=0.45)
                           for f in (210, 180, 240)]), rate=Q)
b.effect('rumble', mix(noise(Q, 0.5, 180, 0.8, attack=0.2, vol=0.9),
                       noise(Q, 0.5, 600, 1.5, attack=0.1, rnd=random.Random(31), vol=0.4),
                       sweep(Q, 0.5, 38, 34, w_saw(), decay=0.5, vol=0.35)), rate=Q)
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
b.effect('growl', mix(sweep(Q, 0.8, 95, 70, w_saw(), curve=1, decay=1.5, vol=0.55),
                      noise(Q, 0.8, 400, 2, attack=0.15, rnd=random.Random(51), vol=0.5)), rate=Q)
b.effect('roar', mix(sweep(Q, 0.6, 180, 90, w_saw(), curve=0.8, decay=2, vol=0.6),
                     noise(Q, 0.6, 900, 3, attack=0.05, rnd=random.Random(52), vol=0.6)), rate=Q)
b.effect('yowl', sweep(R, 0.7, 520, 160, w_saw(), curve=0.6, decay=2.5, vol=0.45), vol=0xa000)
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
b.effect('blub', concat(sweep(R, 0.06, 500, 1200, w_sine(), decay=6, vol=0.6),
                        sweep(R, 0.06, 700, 1500, w_sine(), decay=6, vol=0.5)), vol=0x9000)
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
b.effect('river', mix(noise(R, 1.2, 900, 0.5, rnd=random.Random(68), vol=0.35),
                      *[concat(silence(R, 0.13 * k + 0.05), sweep(R, 0.05, 300 + 90 * k, 600 + 70 * k, w_sine(), decay=6,
                                                                 vol=0.15)) for k in range(7)]), vol=0x8000)
b.effect('egretcroak', mix(sweep(R, 0.22, 330, 220, w_saw(), decay=3, vol=0.5),
                           noise(R, 0.22, 900, 4, rnd=random.Random(62), vol=0.35)))

# ---- phase 4: the caves' water dripping (a plink and its echo), the draught down the shaft
# (a low moan), the lake lapping at its shore
b.effect('drip', mix(sweep(R, 0.12, 1700, 2600, w_sine(), curve=1.5, decay=14, vol=0.6),
                     concat(silence(R, 0.16), sweep(R, 0.1, 1700, 2600, w_sine(), curve=1.5, decay=16, vol=0.22)),
                     concat(silence(R, 0.31), sweep(R, 0.08, 1700, 2600, w_sine(), curve=1.5, decay=18, vol=0.08))),
         vol=0x9000)
b.effect('cavewind', mix(noise(Q, 1.8, 260, 0.6, attack=0.4, rnd=random.Random(401), vol=0.7),
                         sweep(Q, 1.8, 92, 78, w_sine(), curve=1, decay=0.8, vol=0.25)), rate=Q, vol=0x8000)
b.effect('lap', concat(noise(R, 0.18, 700, 5, attack=0.3, rnd=random.Random(402), vol=0.5), silence(R, 0.12),
                       noise(R, 0.22, 550, 4, attack=0.35, rnd=random.Random(403), vol=0.4)), vol=0x8000)

# ---- phase 5: the swamp's gas bubbling up (a few low gulps, rising), a crocodile's jaws
# snapping shut (a hard clack and a thump)
b.effect('bubble', concat(*[sweep(Q, 0.07 + 0.02 * (k % 2), 140 + 40 * k, 320 + 60 * k, w_sine(), curve=1.4,
                                  decay=5, vol=0.55) + [0] * (300 + 200 * (k % 3)) for k in range(4)]),
         rate=Q, vol=0x9000)
b.effect('snap', mix(noise(R, 0.05, 3000, 30, rnd=random.Random(501), vol=1.0),
                     sweep(R, 0.14, 160, 60, w_sine(), decay=9, vol=0.9)), vol=0xb000)

# ---- phase 2: the jungle's peacock (its loud two-part cry, "may-AWW")
b.effect('peacock', concat(sweep(R, 0.16, 900, 1300, w_saw(), decay=2, vol=0.4),
                           sweep(R, 0.42, 1500, 1050, w_saw(), curve=0.7, decay=2.5, vol=0.45)), vol=0xa000)

b.write(sys.argv[1] if len(sys.argv) > 1 else '.')
