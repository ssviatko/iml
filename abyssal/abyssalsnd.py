#!/usr/bin/env python3
# abyssalsnd.py - Abyssal Salvage's sound effects and music (docs/game-sound.md), made with
# audio/sndlib.py: abyssalsnd.bin (the samples, loaded at $130000) and the driver's tables,
# abyssalsnd.i (68000) and abyssalsnd.a (65816).
#
# usage: python3 abyssalsnd.py [outdir]

import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'audio'))
from sndlib import *

R = 22050
b = Bank('abyssalsnd', 0x130000)

# ---- the effects
b.effect('dart', mix(sweep(R, 0.12, 1400, 500, w_sine(), curve=0.7, decay=5, vol=0.7),
                     noise(R, 0.08, 5000, 9, vol=0.4)), vol=0xc000)
for k, f in enumerate((1568, 1760, 1976, 2093, 2349)):	# a pearl: higher in a quick run
    b.effect('pearl%d' % k, tone(R, 0.35, [(f, 1, 7), (f * 2, 0.35, 11), (f * 3.01, 0.12, 16)], vol=0.7))
b.effect('pickup', concat(*[sweep(R, 0.05, f, f * 1.15, w_tri(), decay=1, vol=0.6) for f in (660, 880, 1100)]))
b.effect('sonar', mix(tone(R, 1.2, [(1450, 1, 4), (2900, 0.2, 7)], vol=0.8),
                      concat(silence(R, 0.35), tone(R, 0.8, [(1450, 0.5, 5)], vol=0.4))))
b.effect('pop', mix(sweep(R, 0.18, 500, 120, w_sine(), curve=0.5, decay=5, vol=0.8),
                    noise(R, 0.15, 2500, 7, vol=0.6)), vol=0xd000)
b.effect('boom', mix(noise(11025, 1.2, 1500, 2.8, cut_end=120, vol=1.0),
                     sweep(11025, 0.9, 90, 26, w_sine(), decay=3, vol=0.8)), rate=11025)
b.effect('sting', mix(sweep(R, 0.3, 2200, 700, w_square(0.3), decay=4, vol=0.6),
                      noise(R, 0.25, 7000, 5, vol=0.4)))
b.effect('hatch', concat(*[tone(R, 0.12, [(f, 1, 6)], vol=0.7) for f in (523, 659, 784)],
                         tone(R, 0.5, [(1047, 1, 4), (1568, 0.3, 6)], vol=0.7)))
b.effect('chest', concat(*[tone(R, 0.08, [(f, 1, 8), (f * 2, 0.3, 12)], vol=0.7) for f in (1319, 1568, 1976, 2637)]))
b.effect('alarm', concat(sweep(R, 0.12, 880, 880, w_square(0.5), decay=1, vol=0.5),
                         silence(R, 0.05), sweep(R, 0.12, 660, 660, w_square(0.5), decay=1, vol=0.5)), vol=0xa000)
b.effect('extra', concat(*[sweep(R, 0.07, f, f, w_square(0.25), decay=1, vol=0.6) for f in (784, 988, 1175, 1568)]))
b.effect('dash', noise(R, 0.25, 1500, 6, cut_end=4500, attack=0.3, vol=0.6), vol=0xb000)
b.effect('scatter', noise(R, 0.2, 3000, 8, vol=0.5), vol=0x9000)
# the drums: soft and watery
b.effect('kick', sweep(R, 0.25, 110, 38, w_sine(), curve=0.4, decay=4, vol=1.0))
b.effect('shaker', noise(R, 0.07, 6000, 10, vol=0.5), vol=0x7000)
b.effect('drip', tone(R, 0.2, [(1800, 0.8, 18), (2600, 0.3, 25)], vol=0.6), vol=0x8000)

# ---- the instruments: soft, round, a little rough
b.instrument('pad', w_harm(1, 0.4, 0.2, 0.1), n=64, attack=24, decay=0, sustain=1.0, loop=4, release=40, vol=0x4000)
b.instrument('bass', w_tri(), n=128, attack=1, decay=6, sustain=0.8, loop=2, release=6, vol=0x6000)
b.instrument('bell', w_harm(1, 0, 0.5, 0, 0.25), n=32, attack=1, decay=40, sustain=0.1, loop=8, release=24, vol=0x4800)
b.instrument('flute', w_harm(1, 0.15, 0.05), n=16, attack=6, decay=4, sustain=0.8, loop=4, release=10, vol=0x4000)

# ---- the songs: the title, the reef, the deep, out through the hatch, the game over, the
# end
b.song('title', [
    't76 @pad o3 l1 a f c e | a f d e',
    't76 @bass o2 l2 a e f c c g e <b> a e f c d a e <b>',
    't76 @bell o5 l4 q4 r2 e c <a2 r2 >e2 d c <b2 r2 | r2 a >c e2 r2 d c <b a g+2 r2>',
    't76 [%kick2 %drip4 %shaker4]8',
])
b.song('reef', [
    't96 @flute o4 l8 q6 [e4 a b >c4 <b a e2 r2 | d4 g a b4 a g e2 r2 | c4 e a g4 e d c2 <b2>| e4 a b >c4 e d c2 r2<]2',
    't96 @bass o2 l4 [a e a e | g d g d | f c f c | e <b> e g+]4',
    't96 @pad o3 l1 [a g f e]4',
    't96 [%kick4 %shaker8 %shaker8 %drip4 %shaker4]16',
])
b.song('deep', [
    't80 @bell o4 l4 q4 [r1 | e r d r | r1 | c r <b> r]2 [r1 | a r g r | r1 | f r e r]2',
    't80 @bass o1 l2 [e e d d c c <b b>]4',
    't80 @pad o3 l1 [e d c <b>]4',
    't80 [%kick2 %drip4 %drip4]16',
])
b.song('clear', [
    't140 @bell o4 l8 q6 c e g >c4.<',
    't140 @flute o4 l8 e g a g4.',
    't140 @bass o2 l4 c g >c4.',
], loop=False)
b.song('over', [
    't70 @flute o4 l4 q8 e d c <b2. a1',
    't70 @bass o2 l2 a g f e a1',
    't70 @pad o3 l1 c <b> c',
], loop=False)
b.song('ending', [
    't100 @flute o4 l8 q7 [o4 a4 >c e a4 g e | o4 f4 a >c< b4 a g | o4 e4 g b >d4 c <b | o4 a2 r2]2',
    't100 @bass o2 l4 [a e a e | f c f c | e <b> e g+ | a e a r]2',
    't100 @pad o3 l1 [a f e a]2',
    't100 [%kick4 %shaker4 %drip4 %shaker4]8',
])

b.write(sys.argv[1] if len(sys.argv) > 1 else '.')
