#!/usr/bin/env python3
# audiogen.py - makes the sounds for the sound test (audiotest68.s, audiotest816.a; the sound
# hardware is docs/audio.md). It writes the samples as audiosnd.bin, which both versions load
# at $30000, and where each sound is for both assemblers: audiosnd.i (vasm) and audiosnd.a
# (acme). Both also get the sliders' tables: the value for each of a slider's 64 places.
#
# The samples are 8 bit signed. A looping sound has three parts: an attack, a loop (whole
# cycles of its wave, so the repeat is seamless) and a release tail that plays after the
# loop when the sound is released.
#
# usage: python3 audiogen.py [outdir]

import math, os, random, sys

RATE = 22050


def clip(x):
    return max(-127, min(127, int(round(x))))


def looped(wave, cycle, attack, loops, release):
    # wave(i): the waveform at sample i (-1..1); cycle: samples in one cycle (whole)
    a = int(attack * RATE)
    a -= a % cycle
    rel = int(release * RATE)
    out = []
    for i in range(a):
        out.append(wave(i) * i / a)
    ls = len(out)
    for i in range(cycle * loops):
        out.append(wave(a + i))
    le = len(out) - 1
    for i in range(rel):
        out.append(wave(a + cycle * loops + i) * (1 - i / rel) ** 2)
    return [clip(100 * x) for x in out], ls, le


def oneshot(fn, length):
    n = int(length * RATE)
    return [clip(110 * fn(i / RATE, i)) for i in range(n)], 0, 0


def sounds():
    rnd = random.Random(5)
    out = []
    # TONE: a sine at 441 Hz (50 samples a cycle)
    out.append(('TONE', *looped(lambda i: math.sin(2 * math.pi * i / 50), 50, 0.03, 20, 0.4)))
    # ORGAN: 220.5 Hz, with its harmonics (100 samples a cycle)
    out.append(('ORGAN', *looped(lambda i: 0.6 * math.sin(2 * math.pi * i / 100)
                                 + 0.3 * math.sin(4 * math.pi * i / 100)
                                 + 0.2 * math.sin(6 * math.pi * i / 100)
                                 + 0.15 * math.sin(8 * math.pi * i / 100), 100, 0.02, 10, 0.15)))
    # BASS: a sawtooth at 110.25 Hz (200 samples a cycle)
    out.append(('BASS', *looped(lambda i: 1 - 2 * ((i % 200) / 200), 200, 0.01, 5, 0.25)))
    # WIND: noise, a second of it looping (try the filter on it)
    noise = [rnd.uniform(-1, 1) for _ in range(RATE * 2)]
    out.append(('WIND', *looped(lambda i: noise[i % len(noise)] * 0.8, RATE, 0.2, 1, 0.5)))
    # BELL: partials that die away
    out.append(('BELL', *oneshot(lambda t, i: sum(a * math.sin(2 * math.pi * f * t) * math.exp(-t * d)
                                               for f, a, d in ((660, 0.5, 2.5), (1320 * 1.01, 0.25, 4),
                                                               (1980 * 1.02, 0.15, 6), (2700, 0.1, 9))), 1.4)))
    # KICK: a sine falling from 150 Hz to 45 Hz
    ph = [0.0]

    def kick(t, i):
        f = 45 + 105 * math.exp(-t * 18)
        ph[0] += 2 * math.pi * f / RATE
        return math.sin(ph[0]) * math.exp(-t * 7)
    out.append(('KICK', *oneshot(kick, 0.45)))
    # SNARE: noise with a 200 Hz body
    out.append(('SNARE', *oneshot(lambda t, i: (rnd.uniform(-1, 1) * 0.7 + 0.4 * math.sin(2 * math.pi * 200 * t))
                                  * math.exp(-t * 16), 0.3)))
    # ZAP: a square wave falling from 2 kHz
    ph2 = [0.0]

    def zap(t, i):
        f = 120 + 1900 * math.exp(-t * 9)
        ph2[0] += f / RATE
        return (0.8 if (ph2[0] % 1) < 0.5 else -0.8) * (1 - t / 0.5)
    out.append(('ZAP', *oneshot(zap, 0.5)))
    return out


def tables():
    # each slider has 64 places, 0-63
    vol = [p * 65535 // 63 for p in range(64)]
    pan = [max(-32768, min(32767, (p - 32) * 1024)) & 0xffff for p in range(64)]
    pan[63] = 0x7fff
    # the rate: 22050 (the sounds' own) at 48, an octave each 16, up to 28000
    rate = [min(28000, int(round(RATE * 2 ** ((p - 48) / 16)))) for p in range(64)]
    # the filter's cutoff: 50 Hz at 0, doubling each 8, and off (0) at 63
    lpf = [int(round(50 * 2 ** (p / 8))) for p in range(63)] + [0]
    return [('voltab', vol), ('pantab', pan), ('ratetab', rate), ('lpftab', lpf)]


def main():
    outdir = sys.argv[1] if len(sys.argv) > 1 else '.'
    blob = []
    recs = []
    for name, data, ls, le in sounds():
        start = len(blob)
        blob += [v & 0xff for v in data]
        end = len(blob) - 1
        recs.append((name, start, end, (start + ls) if le else 0, (start + le) if le else 0))
        while len(blob) % 2:
            blob.append(0)
    with open(os.path.join(outdir, 'audiosnd.bin'), 'wb') as f:
        f.write(bytes(blob))
    head = "; made by audiogen.py: where the sound test's sounds are in audiosnd.bin (loaded at\n" \
           "; $30000). Don't edit (make audio makes it again)\n"
    n = len(recs)
    with open(os.path.join(outdir, 'audiosnd.i'), 'w') as f:
        f.write(head)
        f.write('NSOUNDS\tequ\t%d\nSNDRATE\tequ\t%d\n' % (n, RATE))
        f.write('; each sound: start, end, loop start, loop end (0: none), then its name\n')
        f.write('\teven\nsndtab:\n')
        for name, s, e, ls, le in recs:
            f.write('\tdc.l\t$%06x,$%06x,$%06x,$%06x\n' % (0x30000 + s, 0x30000 + e,
                                                       (0x30000 + ls) if le else 0, (0x30000 + le) if le else 0))
        f.write('sndnames:\n')
        for name, *_ in recs:
            f.write('\tdc.b\t"%-6s",0,0\n' % name)
        f.write('; the sliders: a value for each place, 0-63\n\teven\n')
        for tname, t in tables():
            f.write('%s:\n' % tname)
            for i in range(0, 64, 8):
                f.write('\tdc.w\t' + ','.join('$%04x' % v for v in t[i:i + 8]) + '\n')
    with open(os.path.join(outdir, 'audiosnd.a'), 'w') as f:
        f.write(head)
        f.write('NSOUNDS = %d\nSNDRATE = %d\n' % (n, RATE))
        f.write('; each sound: start, end, loop start, loop end (0: none), then its name\n')
        f.write('sndtab\n')
        for name, s, e, ls, le in recs:
            f.write('\t!32 $%06x,$%06x,$%06x,$%06x\n' % (0x30000 + s, 0x30000 + e,
                                                       (0x30000 + ls) if le else 0, (0x30000 + le) if le else 0))
        f.write('sndnames\n')
        for name, *_ in recs:
            f.write('\t!tx "%-6s",0,0\n' % name)
        f.write('; the sliders: a value for each place, 0-63\n')
        for tname, t in tables():
            f.write('%s\n' % tname)
            for i in range(0, 64, 8):
                f.write('\t!16 ' + ','.join('$%04x' % v for v in t[i:i + 8]) + '\n')


if __name__ == '__main__':
    main()
