#!/usr/bin/env python3
# tempogen.py - makes the sounds and the song for the tempo lock demo (tempodemo68.s,
# tempodemo816.a; the tempo lock is in docs/audio.md). It writes:
#
#   temposnd.bin   the samples (8 bit signed), which both versions load at $30000
#   temposnd.i     where each sound is, its pan and filter, and the song, for vasm
#   temposnd.a     the same for acme
#   temposnd/      each sound as an Apple SND file (AIFF, ProDOS type $D8), for the sound
#                  editor and the tracker to come: KICK.SND ... BASS.SND. Each carries its
#                  root note (an INST chunk: the note it plays at its own rate) and, if it
#                  loops, its loop (the INST chunk's sustain loop, between two markers)
#
# The sounds: 0 kick, 1 snare, 2 hi hat, 3 tom (the beat), 4 lead (the melody), 5 bass. The
# lead and the bass loop (an attack, whole cycles of their wave, a release tail), so a note
# holds until it is released; the drums are one-shots.
#
# The song is 8 measures of 4/4 in sixteenths: a step every 16th. Each step has an entry
# for each track: the rate to play at (0: nothing), the volume (0-255) and the gate, how
# many pulses (at 24 a quarter) until the note is released (0: never: a one-shot).
#
# usage: python3 tempogen.py [outdir]

import math, os, random, struct, sys

BASE = 0x30000
NMEAS = 8
STEPS = 16                  # a measure's steps (16ths)
MAXRATE = 28000

NAMES = ['KICK', 'SNARE', 'HIHAT', 'TOM', 'LEAD', 'BASS']
PAN = [0, -0x1400, 0x3000, -0x2800, 0x1c00, 0]
LPF = [0, 0, 0, 0, 5200, 1400]          # (the filter's cutoff; 0: none)


def clip(x):
    return max(-127, min(127, int(round(x))))


def looped(wave, cycle, attack_cycles, loop_cycles, release_cycles, vol=100):
    # wave(i): the wave at sample i (-1..1); cycle: samples a cycle. The attack rises over
    # whole cycles, the loop is whole cycles, the release dies away
    a = attack_cycles * cycle
    out = [wave(i) * (i / a) ** 0.7 for i in range(a)]
    ls = len(out)
    out += [wave(a + i) for i in range(loop_cycles * cycle)]
    le = len(out) - 1
    r = release_cycles * cycle
    out += [wave(a + loop_cycles * cycle + i) * (1 - i / r) ** 2 for i in range(r)]
    return [clip(vol * x) for x in out], ls, le


def oneshot(rate, dur, fn, vol=118):
    n = int(rate * dur)
    xs = [fn(i / rate) for i in range(n)]
    peak = max(abs(x) for x in xs) or 1
    return [clip(vol * x / peak) for x in xs], 0, 0


def sounds():
    rnd = random.Random(1907)
    out = []
    # KICK: a sine falling from 160 Hz to 48, with a click, at 16000
    ph = [0.0]

    def kick(t):
        f = 48 + 112 * math.exp(-t * 22)
        ph[0] += 2 * math.pi * f / 16000
        return math.sin(ph[0]) * math.exp(-t * 6.5) + (0.5 * rnd.uniform(-1, 1) if t < 0.004 else 0)
    out.append((16000, 60) + oneshot(16000, 0.42, kick))
    # SNARE: a 185 Hz body and bright noise, at 16000
    y = [0.0]

    def snare(t):
        n = rnd.uniform(-1, 1)
        y[0] += 0.55 * (n - y[0])
        return 0.55 * math.sin(2 * math.pi * 185 * t) * math.exp(-t * 28) + (n - 0.6 * y[0]) * math.exp(-t * 17)
    out.append((16000, 60) + oneshot(16000, 0.26, snare))
    # HIHAT: high passed noise, short, at 22050
    lp = [0.0]

    def hat(t):
        n = rnd.uniform(-1, 1)
        lp[0] += 0.35 * (n - lp[0])
        return (n - lp[0]) * math.exp(-t * 55)
    out.append((22050, 60) + oneshot(22050, 0.09, hat, vol=110))
    # TOM: a sine falling from 190 Hz to 140 (its root D3), a little noise, at 16000
    ph2 = [0.0]

    def tom(t):
        f = 140 + 50 * math.exp(-t * 14)
        ph2[0] += 2 * math.pi * f / 16000
        return (math.sin(ph2[0]) + 0.12 * rnd.uniform(-1, 1) * math.exp(-t * 40)) * math.exp(-t * 7)
    out.append((16000, 50) + oneshot(16000, 0.5, tom))
    # LEAD: 26 samples a cycle, so its root C4 (261.63 Hz) plays at 6802 and C6 at 27209: a
    # pulse wave whose width sweeps over the loop's 12 cycles (richer than one cycle), with
    # a sine under it
    cyc = 26

    def lead(i):
        c = i // cyc
        w = 0.5 + 0.3 * math.sin(2 * math.pi * (c % 12) / 12)
        p = (i % cyc) / cyc
        return 0.55 * (1 if p < w else -1) + 0.45 * math.sin(2 * math.pi * p)
    out.append((round(261.6256 * cyc), 60) + looped(lead, cyc, 3, 12, 30, vol=95))
    # BASS: a sawtooth, 64 samples a cycle, its root C2 (65.41 Hz) at 4186 (the filter
    # rounds it)
    bc = 64

    def bass(i):
        p = (i % bc) / bc
        return 0.8 * (1 - 2 * p) + 0.3 * math.sin(2 * math.pi * p)
    out.append((round(65.4064 * bc), 36) + looped(bass, bc, 1, 4, 10, vol=105))
    return out


# ---- the song: C minor, i - VI - VII - V, twice; the second time the melody climbs
NOTE = {'c': 0, 'd': 2, 'e': 4, 'f': 5, 'g': 7, 'a': 9, 'b': 11}


def midi(name):
    # c4 = 60; sharps #, flats b after the letter: eb5, f#3
    n = NOTE[name[0]]
    k = 1
    while name[k] in '#b':
        n += 1 if name[k] == '#' else -1
        k += 1
    return 12 * (int(name[k:]) + 1) + n


def notes(measures):
    # 'g4:2 c5:2 r:2 ...': (step, note, steps long) for each note; r is a rest
    ev, step = [], 0
    for m in measures:
        start = step
        for tok in m.split():
            name, ln = tok.split(':')
            if name != 'r':
                ev.append((step, midi(name), int(ln)))
            step += int(ln)
        assert step - start == STEPS, (m, step - start)
    return ev


LEAD = notes([
    'g4:2 c5:2 d5:2 eb5:4 d5:2 c5:2 r:2',
    'c5:3 eb5:3 ab5:4 g5:2 f5:2 eb5:2',
    'd5:2 f5:2 bb5:4 ab5:2 g5:2 f5:2 d5:2',
    'g5:4 f5:2 eb5:2 d5:4 b4:4',
    'c6:4 bb5:2 g5:2 eb5:4 g5:2 c5:2',
    'ab5:3 g5:3 eb5:2 c5:4 eb5:2 f5:2',
    'f5:2 g5:2 ab5:2 bb5:4 ab5:2 g5:2 f5:2',
    'd5:4 b4:4 g4:4 r:4'])
_B = ['c2:3 c2:3 g2:2 c3:2 bb2:2 g2:2 eb2:2',
      'ab1:3 ab1:3 eb2:2 ab2:2 g2:2 eb2:2 c2:2',
      'bb1:3 bb1:3 f2:2 bb2:2 ab2:2 f2:2 d2:2',
      'g1:3 g1:3 d2:2 g2:2 f2:2 d2:2 b1:2']
BASS = notes(_B + _B)
# the beat: x a hit, X an accent, . nothing (a measure a string)
KICK = ['x.....x...x.....', 'x.....x...x.....', 'x.....x...x.....', 'x.....x...x.x...',
        'x.....x...x.....', 'x.....x...x.....', 'x.....x...x...x.', 'x.....x.x.......']
SNARE = ['....X.......X...', '....X.......X..x', '....X.......X...', '....X.......X...',
         '....X.......X...', '....X.......X..x', '....X.......X...', '....X...........']
HAT = ['X.x.X.x.X.x.X.x.', 'X.x.X.x.X.x.X.x.', 'X.x.X.x.X.x.X.x.', 'X.x.X.x.X.x.....',
       'XxxxXxxxXxxxXxxx', 'XxxxXxxxXxxxXxxx', 'XxxxXxxxXxxxXxxx', 'XxxxXxxxXxxx....']
# the toms: fills at the end of measures 4 and 8 ('a3:1 ...' as the notes, at those steps)
TOMS = [(3 * STEPS + 12, 'a3'), (3 * STEPS + 14, 'f3'),
        (7 * STEPS + 12, 'a3'), (7 * STEPS + 13, 'f3'), (7 * STEPS + 14, 'd3'), (7 * STEPS + 15, 'a2')]
VOL = [250, 225, 120, 220, 190, 235]


def song(snds):
    # NMEAS x STEPS steps, each with a (rate, volume, gate) for each track
    n = NMEAS * STEPS
    tab = [[(0, 0, 0)] * 6 for _ in range(n)]
    names = [['    '] * 2 for _ in range(n)]          # the lead's and the bass's notes, shown

    def rate(t, note):
        r, root = snds[t][0], snds[t][1]
        v = int(round(r * 2 ** ((note - root) / 12)))
        assert v <= MAXRATE, (t, note, v)
        return v
    for t, pat in ((0, KICK), (1, SNARE), (2, HAT)):
        for m in range(NMEAS):
            for s, ch in enumerate(pat[m]):
                if ch in 'xX':
                    v = VOL[t] if ch == 'X' or t != 2 else VOL[t] * 2 // 3
                    if t == 1 and ch == 'x':
                        v = VOL[t] // 2                  # (a ghost note)
                    tab[m * STEPS + s][t] = (snds[t][0], v, 0)
    for s, nm in TOMS:
        tab[s][3] = (rate(3, midi(nm)), VOL[3], 0)
    for t, ev, col in ((4, LEAD, 0), (5, BASS, 1)):
        for (s, note, ln) in ev:
            # held for most of its length: released a fifth of a step before the next note
            # (a gate in pulses at 24 a quarter: 6 a step)
            gate = ln * 6 - (1 if t == 4 else 2)
            tab[s][t] = (rate(t, note), VOL[t], gate)
            nm = 'C DbD EbE F GbG AbA BbB '[2 * (note % 12):2 * (note % 12) + 2].strip()     # (flats: C minor)
            names[s][col] = ('%s%d' % (nm, note // 12 - 1)).ljust(4)
    return tab, names


# ---- Apple SND files (AIFF)
def ieee80(x):
    # an 80 bit IEEE extended number (AIFF's rate)
    e = int(math.floor(math.log2(x)))
    m = int(round(x / 2 ** e * (1 << 63)))
    return struct.pack('>HQ', 16383 + e, m)


def chunk(cid, data):
    return cid + struct.pack('>I', len(data)) + data + (b'\0' if len(data) % 2 else b'')


def aiff(data, rate, root, ls, le):
    body = chunk(b'COMM', struct.pack('>hIh', 1, len(data), 8) + ieee80(rate))
    if le:          # the markers at the loop's start and just past its end
        body += chunk(b'MARK', struct.pack('>H', 2) + struct.pack('>HI', 1, ls) + b'\x05START'
                      + struct.pack('>HI', 2, le + 1) + b'\x03END')
    # INST: its root note, any note, any velocity, no gain; the sustain loop (1 forward, if
    # it loops) between markers 1 and 2; no release loop
    body += chunk(b'INST', struct.pack('>bbbbbbh', root, 0, 0, 127, 1, 127, 0)
                  + struct.pack('>hhh', 1 if le else 0, 1 if le else 0, 2 if le else 0)
                  + struct.pack('>hhh', 0, 0, 0))
    body += chunk(b'SSND', struct.pack('>II', 0, 0) + bytes(v & 0xff for v in data))
    return b'FORM' + struct.pack('>I', 4 + len(body)) + b'AIFF' + body


def main():
    outdir = sys.argv[1] if len(sys.argv) > 1 else '.'
    snds = sounds()
    blob, recs = [], []
    os.makedirs(os.path.join(outdir, 'temposnd'), exist_ok=True)
    for t, (rate, root, data, ls, le) in enumerate(snds):
        start = len(blob)
        blob += [v & 0xff for v in data]
        recs.append((BASE + start, BASE + len(blob) - 1, (BASE + start + ls) if le else 0,
                     (BASE + start + le) if le else 0))
        while len(blob) % 2:
            blob.append(0)
        with open(os.path.join(outdir, 'temposnd', NAMES[t] + '.SND'), 'wb') as f:
            f.write(aiff(data, rate, root, ls, le))
    open(os.path.join(outdir, 'temposnd.bin'), 'wb').write(bytes(blob))
    tab, names = song(snds)
    head = ("; made by tempogen.py: the tempo lock demo's sounds (in temposnd.bin, loaded at $30000)\n"
            "; and its song. Don't edit (make audio makes it again)\n")
    n = NMEAS * STEPS
    for fname, asm in (('temposnd.i', 'vasm'), ('temposnd.a', 'acme')):
        with open(os.path.join(outdir, fname), 'w') as f:
            f.write(head)
            eq = (lambda k, v: '%s\tequ\t%d\n' % (k, v)) if asm == 'vasm' else (lambda k, v: '%s = %d\n' % (k, v))
            L = (lambda k: '%s:\n' % k) if asm == 'vasm' else (lambda k: '%s\n' % k)
            D32, D16, D8, TX = (('\tdc.l\t', '\tdc.w\t', '\tdc.b\t', '\tdc.b\t') if asm == 'vasm'
                                else ('\t!32 ', '\t!16 ', '\t!8 ', '\t!tx '))
            f.write(eq('NTRACKS', 6) + eq('NMEAS', NMEAS) + eq('NSTEPS', n))
            if asm == 'vasm':
                f.write('\teven\n')
            f.write('; each track\'s sound: start, end, loop start, loop end (0: none); then its pan,\n'
                    '; its filter, its volume (0-255) and 0 (24 bytes)\n')
            f.write(L('trktab'))
            for t, r in enumerate(recs):
                f.write(D32 + ','.join('$%06x' % v for v in r) + '\n')
                f.write(D16 + '$%04x,%d,%d,0\n' % (PAN[t] & 0xffff, LPF[t], VOL[t]))
            f.write('; their names (8 bytes each)\n' + L('trknames'))
            for nm in NAMES:
                f.write(TX + '"%-7s",0\n' % nm)
            f.write('; the song: a step each 16th, NSTEPS steps; each has, for each track, the\n'
                    '; rate (0: nothing), the volume (0-255) and the gate (pulses at 24 a quarter\n'
                    '; until the release; 0: none) (4 bytes; 24 a step)\n')
            if asm == 'vasm':
                f.write('\teven\n')
            f.write(L('song'))
            for s in range(n):
                parts = []
                for (r, v, g) in tab[s]:
                    parts.append((r, v, g))
                if asm == 'vasm':
                    f.write('\tdc.w\t' + ','.join('%d,$%02x%02x' % (r, v, g) for r, v, g in parts) + '\n')
                else:
                    f.write('\t!16 ' + ','.join('%d' % r for r, v, g in parts) + '\n')
            if asm == 'acme':           # (acme: the volume and gate bytes after each rate)
                pass
            f.write('; the lead\'s and the bass\'s notes, as shown (4 characters each, a step)\n' + L('songnames'))
            for s in range(n):
                f.write(TX + '"%s%s"\n' % (names[s][0], names[s][1]))
    # acme's song: the same 4 byte entries, little endian rates
    with open(os.path.join(outdir, 'temposnd.a'), 'r') as f:
        txt = f.read()
    lines = []
    for s in range(n):
        lines.append('\t!8 ' + ','.join('%d,%d,%d,%d' % (r & 0xff, r >> 8, v, g) for r, v, g in tab[s]))
    i = txt.index('song\n') + len('song\n')
    j = txt.index('; the lead')
    txt = txt[:i] + '\n'.join(lines) + '\n' + txt[j:]
    open(os.path.join(outdir, 'temposnd.a'), 'w').write(txt)


if __name__ == '__main__':
    main()
