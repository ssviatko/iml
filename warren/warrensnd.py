#!/usr/bin/env python3
# warrensnd.py - Iron Warren's sound effects and music (docs/game-sound.md), made with
# audio/sndlib.py: warrensnd.bin (the samples, loaded at $34000) and the driver's tables,
# warrensnd.i (68000) and warrensnd.a (65816).
#
# usage: python3 warrensnd.py [outdir]

import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'audio'))
from sndlib import *

R = 22050
b = Bank('warrensnd', 0x34000)

# ---- the effects
b.effect('fire', mix(sweep(R, 0.14, 900, 180, w_square(0.3), decay=5, vol=0.8),
                     noise(R, 0.05, 6000, 8, vol=0.5)))
b.effect('clank', mix(tone(R, 0.18, [(1250, 0.6, 30), (1890, 0.4, 35), (2710, 0.3, 45)], vol=0.7),
                      noise(R, 0.03, 7000, 10, vol=0.5)), vol=0xc000)
b.effect('crack', mix(noise(R, 0.14, 3500, 9, vol=0.9), sweep(R, 0.1, 160, 70, w_sine(), decay=6, vol=0.6)))
b.effect('crash', noise(11025, 0.4, 2600, 4, cut_end=400, vol=1.0), rate=11025)
b.effect('pop', mix(sweep(R, 0.28, 700, 70, w_sine(), curve=0.5, decay=4, vol=0.8),
                    noise(R, 0.2, 3000, 6, vol=0.6)))
b.effect('hivehit', mix(tone(R, 0.3, [(220, 0.6, 9), (331, 0.5, 11), (497, 0.3, 14)], vol=0.8),
                        noise(R, 0.06, 4000, 10, vol=0.5)))
b.effect('bigboom', mix(noise(11025, 1.3, 1600, 3, cut_end=120, vol=1.0),
                        sweep(11025, 1.0, 90, 28, w_sine(), decay=3, vol=0.8)), rate=11025)
b.effect('spawn', sweep(R, 0.3, 180, 900, w_tri(), curve=2, decay=2, vol=0.7), vol=0x9000)
b.effect('die', mix(noise(11025, 1.1, 2000, 2.5, cut_end=150, vol=1.0),
                    sweep(11025, 0.9, 420, 35, w_square(), decay=2, vol=0.6)), rate=11025)
b.effect('extra', concat(*[sweep(R, 0.07, f, f, w_square(0.25), decay=1, vol=0.7) for f in (1047, 1319, 1568, 2093)]))
# the drums
b.effect('kick', sweep(R, 0.22, 160, 40, w_sine(), curve=0.4, decay=4, vol=1.0))
b.effect('snare', mix(noise(R, 0.18, 6500, 7, vol=0.8), sweep(R, 0.1, 190, 160, w_tri(), decay=8, vol=0.5)))
b.effect('hat', noise(R, 0.05, 9000, 12, vol=0.6), vol=0xa000)

# ---- the instruments (the music sits under the effects: half their level)
b.instrument('bass', w_saw(), n=128, attack=1, decay=6, sustain=0.7, loop=2, release=4, vol=0x6800, bright=1)
b.instrument('lead', w_square(0.25), n=32, attack=1, decay=10, sustain=0.6, loop=4, release=10, vol=0x4800)
b.instrument('pad', w_harm(1, 0.5, 0.3, 0.15), n=64, attack=20, decay=0, sustain=1.0, loop=4, release=30, vol=0x3800)
b.instrument('arp', w_square(0.5), n=16, attack=1, decay=8, sustain=0.4, loop=4, release=6, vol=0x3800, bright=1)

# ---- the songs: the title, the maze, a level won, the game over

DR = '[%kick8 %hat8 %snare8 %hat8 %kick8 %kick8 %snare8 %hat8]8'
b.song('title', [
    't112 @lead q7 o4 l8 a4>c4<b8a8e4 | a4b4>c4d4 | e4d8c8<a4f4 | g2d4g4 | '
    'a4>c4<b8a8e4 | a4>c4e4d4 | c4<a8>c8f4e8d8 | e2<g+4b4',
    't112 @bass o1 l8 [aa>a<a]4 [ff>f<f]2 [gg>g<g]2 [aa>a<a]4 [ff>f<f]2 [ee>e<e]2',
    't112 @arp o3 l8 q5 [a>cec<a>cec<]2 fa>c<afa>c<a gb>d<bgb>d<b '
    '[a>cec<a>cec<]2 fa>c<afa>c<a eg+bg+eg+bg+',
    't112 p20 ' + DR,
])
b.song('play', [
    't140 @lead q4 l8 o4 r2 egrb | r1 | o4 r2 egr>c | o4 r2 d4f+4 | '
    'o4 r2 egrb | o4 r2 b>cde | o5 e4d4c4o4b4 | o4 a4f+4d+4o3b4',
    't140 @bass o1 l8 [ee>e<e eede]2 cc>c<c cc<b>c dd>d<d ddcd [ee>e<e eede]2 '
    'cc>c<c cc<b>c <bb>b<b bbab>',
    't140 @pad o4 l1 g g e f+ g g e d+',
    't140 p-20 [%kick8 %hat8 %snare8 %hat8 %kick8 %hat16 %hat16 %snare8 %kick8]8',
])
b.song('done', [
    't150 @lead q8 o4 l16 ceg>ceg r8 c2',
    't150 @bass o1 l8 c4 g4 >c2',
    't150 @arp o4 l16 q6 r8 ceg>c< r8 e2',
    't150 %kick8 %kick8 %snare4 %kick2',
], loop=False)
b.song('over', [
    't84 @lead q7 o4 l4 e d c o3 b2 a1',
    't84 @bass o1 l2 a g f e a1',
    't84 @pad o3 l1 c <b> c',
], loop=False)

b.write(sys.argv[1] if len(sys.argv) > 1 else '.')
