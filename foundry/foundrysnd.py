#!/usr/bin/env python3
# foundrysnd.py - Foundry Fall's sound effects and music (docs/game-sound.md), made with
# audio/sndlib.py: foundrysnd.bin (the samples, loaded at $88000) and the driver's tables,
# foundrysnd.i (68000) and foundrysnd.a (65816).
#
# usage: python3 foundrysnd.py [outdir]

import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'audio'))
from sndlib import *

R = 22050
b = Bank('foundrysnd', 0x88000)

# ---- the effects
b.effect('drop', sweep(R, 0.16, 300, 900, w_sine(), curve=0.6, decay=3, vol=0.8), vol=0xb000)
b.effect('job', concat(sweep(R, 0.05, 880, 880, w_square(0.25), decay=1, vol=0.6),
                       sweep(R, 0.08, 1320, 1320, w_square(0.25), decay=3, vol=0.6)))
b.effect('click', mix(noise(R, 0.02, 8000, 12, vol=0.6),
                      sweep(R, 0.03, 2000, 1500, w_square(), decay=8, vol=0.4)), vol=0xa000)
b.effect('saved', concat(tone(R, 0.09, [(1047, 1, 4), (2094, 0.3, 8)], vol=0.7),
                         tone(R, 0.35, [(1568, 1, 6), (3136, 0.3, 10)], vol=0.7)))
b.effect('splat', mix(noise(R, 0.25, 900, 9, vol=1.0), sweep(R, 0.2, 120, 50, w_sine(), decay=7, vol=0.8)))
b.effect('sizzle', noise(R, 0.7, 7000, 3, attack=0.05, cut_end=2500, vol=0.8), vol=0xc000)
b.effect('boom', mix(noise(11025, 0.9, 1800, 3.5, cut_end=150, vol=1.0),
                     sweep(11025, 0.6, 110, 30, w_sine(), decay=4, vol=0.8)), rate=11025)
b.effect('brick', tone(R, 0.07, [(620, 1, 40), (1430, 0.5, 60)], vol=0.7), vol=0x9000)
b.effect('dig', noise(R, 0.09, 2500, 9, vol=0.7), vol=0x8000)
b.effect('shrug', concat(sweep(R, 0.12, 520, 500, w_tri(), decay=1, vol=0.7),
                         sweep(R, 0.2, 390, 340, w_tri(), decay=3, vol=0.7)))
b.effect('nuke', concat(*[sweep(R, 0.25, 500, 1100, w_square(0.5), curve=1, decay=0.3, vol=0.6),
                          sweep(R, 0.25, 1100, 500, w_square(0.5), curve=1, decay=0.3, vol=0.6)] * 2))
# the drums
b.effect('kick', sweep(R, 0.2, 150, 42, w_sine(), curve=0.4, decay=4, vol=1.0))
b.effect('snare', mix(noise(R, 0.16, 6000, 7, vol=0.8), sweep(R, 0.08, 200, 170, w_tri(), decay=8, vol=0.5)))
b.effect('hat', noise(R, 0.04, 9000, 12, vol=0.6), vol=0x9000)
b.effect('clank', tone(R, 0.25, [(1180, 0.6, 14), (1730, 0.5, 18), (2390, 0.3, 24)], vol=0.6), vol=0xa000)

# ---- the instruments (the music sits under the effects: half their level)
b.instrument('bass', w_tri(), n=128, attack=1, decay=4, sustain=0.8, loop=2, release=4, vol=0x7000)
b.instrument('lead', w_square(0.5), n=32, attack=1, decay=8, sustain=0.6, loop=4, release=8, vol=0x4800, bright=1)
b.instrument('bell', w_harm(1, 0, 0.4, 0, 0.2), n=16, attack=1, decay=30, sustain=0.15, loop=8, release=20, vol=0x4800)
b.instrument('organ', w_harm(1, 0.6, 0.4, 0.3), n=32, attack=4, decay=0, sustain=1.0, loop=4, release=16, vol=0x3000)
b.instrument('pluck', w_saw(), n=32, attack=1, decay=12, sustain=0.2, loop=4, release=6, vol=0x4000, bright=2)

# ---- the songs: the title, three for the levels (in turn), well done, not enough, the
# foundry saved

b.song('title', [
    't126 @lead q7 o4 l8 eg>c4<gec4 | a>ce4dc<a4 | fa>c4<af a4 | gb>d4c<b g4 | '
    'eg>c4edc4< | a>ce4gec4< | dfa>d<gb>d4< | >c2.<r4',
    't126 @bass o2 c4g4c4g4 <a4>e4<a4>e4 <f4>c4<f4>c4 <g4>d4<g4>d4 '
    'c4g4c4g4 <a4>e4<a4>e4 <d4a4g4>d4 c4g4c2',
    't126 @organ o4 l8 q5 rgrergre | rarerare | rarfrarf | rbrgrbrg | '
    'rgrergre | rarerare | rarfrbrg | rgrec2',
    't126 [%kick8 %hat8 %snare8 %hat8 %kick8 %hat8 %snare8 %clank8]8',
])
b.song('lvla', [
    't132 @pluck q6 o4 [r4a8>d8<a4f4 | e8f8g8e8d2 | r4f8b-8>d4c4< | c+4e4a4g4]2',
    't132 @bass o2 [d8d8r8d8f8d8c8<a8> d8d8r8d8f8d8c8<a8> <b-8b-8r8b-8>d8<b-8a8f8> <a8a8r8a8>c+8<a8g8e8>]2',
    't132 @bell o5 l8 q3 [ra r4 rf r4 | ra r4 rf r4 | rf r4 rd r4 | re r4 rc+ r4]2',
    't132 [%kick8 %hat8 %snare8 %kick8 %kick8 %hat8 %snare8 %hat8]8',
])
b.song('lvlb', [
    't116 @lead q6 o4 [a4>c4<a4f4 | d4f4b-2 | g4e4g4>c4< | a2f2]2',
    't116 @bass o2 [f4c4f4c4 <b-4>f4<b-4>f4 c4<g4>c4<g4> f4c4f4<f4>]2',
    't116 @organ o4 l1 q7 [a b- g a]2',
    't116 [%kick4 %snare8 %snare8 %kick4 %snare4]8',
])
b.song('lvlc', [
    't144 @lead q5 o4 r2d8g8a8b8 | >c4<b8a8g4f4 | r2d8g8a8b8 | >d4c8<b8a2 | '
    'g4g8a8b4a4 | f2r2 | g4b4>d4c4< | b2a2',
    't144 @bass o2 [g8g8>g8<g8g8g8>g8<g8 f8f8>f8<f8f8f8>f8<f8]4',
    't144 @pluck o4 l16 q5 [[gb>d<b]4 [fa>c<a]4]4',
    't144 [%kick8 %hat16 %hat16 %snare8 %hat16 %clank16 %kick8 %kick8 %snare8 %hat8]8',
])
b.song('win', [
    't150 @lead q7 o4 l16 ceg>ceg r8 c4',
    't150 @bass o2 l8 c g >c4 <c2',
    't150 @bell o5 l16 q4 r4 c e g4',
    't150 %kick8 %snare8 %kick8 %clank4',
], loop=False)
b.song('fail', [
    't70 @lead q8 o4 l4 g f+ f e2',
    't70 @bass o2 l4 c <b b- a2',
    't70 @organ o3 l4 q8 e d+ d c+2',
], loop=False)
b.song('victory', [
    't120 @lead q7 o4 l8 ccc g4re4 | g2e4c4 | aaa>c4<ra4 | >c2<a4f4 | g>ce g4ec4< | ded c4.r4 | e4g4>c4e4< | >c2.<r4',
    't120 @bass o2 [c4g4c4g4]2 [<f4>c4<f4>c4]2 c4g4c4g4 <g4>d4<g4>d4 c4e4g4c4 c2.r4',
    't120 @organ o4 l1 e e f f e d e e',
    't120 [%kick4 %snare4 %kick4 %snare4]7 %kick8 %kick8 %snare4 %clank2',
])

b.write(sys.argv[1] if len(sys.argv) > 1 else '.')
