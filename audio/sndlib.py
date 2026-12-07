# sndlib.py - sound effects and music for the games (docs/audio.md, docs/game-sound.md).
# A game's script (warren/warrensnd.py, foundry/foundrysnd.py) makes a Bank, adds its
# effects, instruments and songs, and writes:
#
#   NAME.bin   the samples (8 bit signed), loaded at the game's sound address
#   NAME.i     the tables for the 68000 driver (audio/snddrv68.i), vasm syntax
#   NAME.a     the same for the 65816 driver (audio/snddrv816.a), acme syntax
#
# Effects are one-shot samples at their own rate. Instruments are a single cycle of a wave
# (N samples) shaped into an attack, a decay, a loop (the sustain, whole cycles so it
# repeats seamlessly) and a release tail; a note plays the instrument at its frequency x N
# samples a second (up to 28000). Songs are written in an MML-like notation, one string a
# channel, up to 4 channels:
#
#   t120        tempo, quarter notes a minute
#   o4 < >      octave (4: middle C up to B), down one, up one
#   l8          the length of notes without one (1 whole, 2 half, 4 quarter, 8, 16, 32;
#               a dot adds half: l4.)
#   c d+ e- f#  notes (+ or # sharp, - flat), with a length: c4 e8. g2
#   ^8          tie: lengthens the note or rest before it (c4^16)
#   r           a rest (the note before is released)
#   q6          how much of each note sounds, in eighths (8: legato, the default)
#   @name       the instrument
#   %name       a drum: the effect called name, on this channel's voice (%kick8)
#   p-64        pan, -128 (left) to 127 (right)
#   [ ... ]3    repeat 3 times
#   |           nothing (bar lines)
#
# A song loops (back to each channel's start) unless it's made with loop=False.

import math, os, random

NOTE0 = {'c': 0, 'd': 2, 'e': 4, 'f': 5, 'g': 7, 'a': 9, 'b': 11}
TICKS = 60                 # the driver's ticks a second (IO_TICKS)
MAXRATE = 28000

# the driver's song events
EV_REST, EV_INST, EV_DRUM, EV_PAN, EV_WAIT, EV_END, EV_LOOP = 0x80, 0x81, 0x83, 0x84, 0x85, 0xfe, 0xff


def s8(x):
    v = int(round(x * 127))
    return max(-127, min(127, v)) & 0xff


# ---------------------------------------------------------------- waves and helpers

def w_square(duty=0.5):
    return lambda ph: 1.0 if (ph % 1.0) < duty else -1.0


def w_saw():
    return lambda ph: 1.0 - 2.0 * (ph % 1.0)


def w_tri():
    return lambda ph: 4.0 * abs((ph % 1.0) - 0.5) - 1.0


def w_sine():
    return lambda ph: math.sin(2 * math.pi * ph)


def w_harm(*amps):
    tot = sum(abs(a) for a in amps)
    return lambda ph: sum(a * math.sin(2 * math.pi * ph * (k + 1)) for k, a in enumerate(amps)) / tot


def lowpass(xs, cutoff, rate):
    a = 1 - math.exp(-2 * math.pi * cutoff / rate)
    y, out = 0.0, []
    for x in xs:
        y += a * (x - y)
        out.append(y)
    return out


def normalize(xs, peak=1.0):
    m = max(1e-9, max(abs(x) for x in xs))
    return [x * peak / m for x in xs]


# ---------------------------------------------------------------- the bank

class Bank:
    def __init__(self, name, base):
        self.name = name
        self.base = base            # where NAME.bin is loaded
        self.blob = bytearray()
        self.fx = []                # (name, start, end, rate, vol)
        self.inst = []              # (name, start, end, ls, le, N, vol)
        self.songs = []             # (name, [stream bytes] x 4)
        self.rnd = random.Random(1)

    def _put(self, samples):
        start = self.base + len(self.blob)
        self.blob += bytes(s8(x) for x in samples)
        end = self.base + len(self.blob) - 1
        if len(self.blob) % 2:
            self.blob.append(0)
        return start, end

    # an effect: SAMPLES (floats, -1 to 1) at RATE a second
    def effect(self, name, samples, rate=22050, vol=0xffff):
        start, end = self._put(samples)
        self.fx.append((name, start, end, rate, vol))

    def fxnum(self, name):
        for i, f in enumerate(self.fx):
            if f[0] == name:
                return i
        raise SystemExit('sndlib: no effect "%s"' % name)

    # an instrument: WAVE(phase 0-1) as N samples a cycle; ATTACK cycles rising, DECAY
    # cycles falling to SUSTAIN, LOOP cycles of the sustain (looped), RELEASE cycles
    # falling to nothing
    def instrument(self, name, wave, n=32, attack=1, decay=0, sustain=1.0, loop=2, release=8,
                   vol=0xffff, bright=None):
        cyc = [wave(i / n) for i in range(n)]
        if bright:                  # a gentler wave: low pass the cycle (round and round)
            for _ in range(bright):
                cyc = [(cyc[i - 1] + 2 * cyc[i] + cyc[(i + 1) % n]) / 4 for i in range(n)]
            cyc = normalize(cyc)
        out = []
        for c in range(attack):
            for i in range(n):
                out.append(cyc[i] * (c * n + i + 1) / (attack * n))
        for c in range(decay):
            for i in range(n):
                t = (c * n + i) / (decay * n)
                out.append(cyc[i] * (1 + (sustain - 1) * t))
        ls = len(out)
        for c in range(loop):
            out += [x * sustain for x in cyc]
        le = len(out) - 1
        for c in range(release):
            for i in range(n):
                t = (c * n + i) / (release * n)
                out.append(cyc[i] * sustain * (1 - t) ** 2)
        start, end = self._put(out)
        self.inst.append((name, start, end, start + ls, start + le, n, vol))

    def instnum(self, name):
        for i, f in enumerate(self.inst):
            if f[0] == name:
                return i
        raise SystemExit('sndlib: no instrument "%s"' % name)

    # ---------------------------------------------------------------- songs

    def song(self, name, channels, loop=True):
        streams = [self._compile(name, c, loop) for c in channels]
        lens = set()
        for s, total in streams:
            lens.add(total)
        if loop and len(lens) > 1:
            print('sndlib: warning: song %s: channels of different lengths %s' % (name, sorted(lens)))
        self.songs.append((name, [s for s, _ in streams]))

    def _compile(self, sname, text, loop):
        toks = text.replace('|', ' ')
        # [ ... ]n repeats
        while '[' in toks:
            j = toks.index(']')
            i = toks.rindex('[', 0, j)
            k = j + 1
            while k < len(toks) and toks[k].isdigit():
                k += 1
            n = int(toks[j + 1:k] or 2)
            toks = toks[:i] + ' ' + (toks[i + 1:j] + ' ') * n + toks[k:]
        out = []
        tempo, octave, deflen, q = 120.0, 4, 0.25, 8
        pos = 0.0               # whole notes so far
        tick = 0                # ticks emitted so far
        evs = []                # (kind, value, whole-note length)
        i = 0
        L = len(toks)

        def number(i):
            j = i
            if j < L and toks[j] == '-':
                j += 1
            while j < L and toks[j].isdigit():
                j += 1
            return (int(toks[i:j]) if j > i and toks[i:j] != '-' else None), j

        def length(i):
            n, i = number(i)
            ln = deflen if n is None else 1.0 / n
            base = ln
            while i < L and toks[i] == '.':
                base /= 2
                ln += base
                i += 1
            while i < L and toks[i] == '^':
                n2, i = number(i + 1)
                ln += deflen if n2 is None else 1.0 / n2
                while i < L and toks[i] == '.':
                    ln += 0.5 / (n2 or 4)
                    i += 1
            return ln, i

        while i < L:
            ch = toks[i].lower() if toks[i] not in '@%' else toks[i]
            if ch.isspace():
                i += 1
            elif ch == 't':
                n, i = number(i + 1)
                tempo = float(n)
            elif ch == 'o':
                n, i = number(i + 1)
                octave = n
            elif ch == '<':
                octave -= 1
                i += 1
            elif ch == '>':
                octave += 1
                i += 1
            elif ch == 'l':
                deflen, i = length(i + 1)
            elif ch == 'q':
                n, i = number(i + 1)
                q = n
            elif ch == 'p':
                n, i = number(i + 1)
                evs.append(('pan', n, 0, tempo))
            elif ch in '@%':
                j = i + 1
                while j < L and (toks[j].isalpha() or toks[j] == '_'):
                    j += 1
                nm = toks[i + 1:j]
                if ch == '@':
                    evs.append(('inst', self.instnum(nm), 0, tempo))
                    i = j
                else:
                    ln, i = length(j)
                    evs.append(('drum', self.fxnum(nm), ln, tempo))
            elif ch in NOTE0:
                n = NOTE0[ch] + 12 * (octave + 1)
                i += 1
                if i < L and toks[i] in '+#':
                    n += 1
                    i += 1
                elif i < L and toks[i] == '-':
                    n -= 1
                    i += 1
                ln, i = length(i)
                evs.append(('note', n, ln, tempo, q))
            elif ch == 'r':
                ln, i = length(i + 1)
                evs.append(('rest', 0, ln, tempo))
            else:
                raise SystemExit('sndlib: song %s: what is "%s" (at %d)?' % (sname, toks[i], i))

        # to ticks: each event starts at the tick nearest its time
        def emit_wait(kind, val, d):
            first = True
            while d > 0:
                step = min(d, 255)
                if first:
                    if kind == 'note':
                        out.extend([val, step])
                    elif kind == 'rest':
                        out.extend([EV_REST, step])
                    elif kind == 'drum':
                        out.extend([EV_DRUM, val, step])
                    first = False
                else:
                    out.extend([EV_WAIT, step])
                d -= step

        sec = 0.0
        for e in evs:
            kind = e[0]
            if kind == 'inst':
                out.extend([EV_INST, e[1]])
                continue
            if kind == 'pan':
                out.extend([EV_PAN, e[1] & 0xff])
                continue
            ln, tp = e[2], e[3]
            t0 = round(sec * TICKS)
            sec += ln * 4 * 60.0 / tp
            t1 = round(sec * TICKS)
            d = t1 - t0
            if d <= 0:
                continue
            if kind == 'note':
                n, qq = e[1], e[4]
                if not 0 <= n < 128:
                    raise SystemExit('sndlib: song %s: note %d out of range' % (sname, n))
                on = max(1, round(d * qq / 8)) if qq < 8 else d
                emit_wait('note', n, on)
                if d - on > 0:
                    emit_wait('rest', 0, d - on)
            else:
                emit_wait(kind, e[1], d)
        total = round(sec * TICKS)
        out.append(EV_LOOP if loop else EV_END)
        if loop and total == 0:
            raise SystemExit('sndlib: song %s: a looping channel with no length' % sname)
        return out, total

    # ---------------------------------------------------------------- writing

    def rates(self, n):
        # the rate for each note 0-127 on an instrument of N samples a cycle
        r = []
        for k in range(128):
            f = 440.0 * 2 ** ((k - 69) / 12.0)
            r.append(min(MAXRATE, int(round(f * n))))
        return r

    def write(self, outdir):
        nm = self.name
        with open(os.path.join(outdir, nm + '.bin'), 'wb') as f:
            f.write(bytes(self.blob))
        # check the notes the songs use are within each instrument's range
        for sname, streams in self.songs:
            for s in streams:
                inst = 0
                i = 0
                while i < len(s):
                    b = s[i]
                    if b < 0x80:
                        r = self.rates(self.inst[inst][5])[b]
                        if r >= MAXRATE:
                            print('sndlib: warning: song %s: note %d too high for %s' %
                                  (sname, b, self.inst[inst][0]))
                        i += 2
                    elif b == EV_INST:
                        inst = s[i + 1]
                        i += 2
                    elif b in (EV_REST, EV_PAN, EV_WAIT):
                        i += 2
                    elif b == EV_DRUM:
                        i += 3
                    else:
                        i += 1
        head = '%s; made by %s.py (sndlib.py): the sound tables for %s.bin at $%06x. Don\'t edit\n'
        self._write68(os.path.join(outdir, nm + '.i'), head % ('', nm, nm, self.base))
        self._write816(os.path.join(outdir, nm + '.a'), head % ('', nm, nm, self.base))
        print('%s: %d bytes of samples at $%06x-$%06x, %d effects, %d instruments, %d songs' %
              (nm, len(self.blob), self.base, self.base + len(self.blob) - 1,
               len(self.fx), len(self.inst), len(self.songs)))

    def _consts(self, f, eq):
        for i, fx in enumerate(self.fx):
            f.write(eq % ('SFX_' + fx[0].upper(), i))
        for i, s in enumerate(self.songs):
            f.write(eq % ('MUS_' + s[0].upper(), i))

    def _write68(self, path, head):
        with open(path, 'w') as f:
            f.write(head)
            self._consts(f, '%s\tequ\t%d\n')
            f.write('\teven\n; the effects: start, end, rate, volume\nsnd_fxtab:\n')
            for n, s, e, r, v in self.fx:
                f.write('\tdc.l\t$%06x,$%06x\n\tdc.w\t%d,$%04x\t; %s\n' % (s, e, r, v, n))
            f.write('; the instruments: start, end, loop start, loop end, rate table, volume, 0\nsnd_intab:\n')
            for n, s, e, ls, le, N, v in self.inst:
                f.write('\tdc.l\t$%06x,$%06x,$%06x,$%06x,snd_r_%s\n\tdc.w\t$%04x,0\n' % (s, e, ls, le, n, v))
            for n, s, e, ls, le, N, v in self.inst:
                f.write('snd_r_%s:\t; the rate of each note\n' % n)
                r = self.rates(N)
                for k in range(0, 128, 16):
                    f.write('\tdc.w\t' + ','.join(str(x) for x in r[k:k + 16]) + '\n')
            f.write('; the songs: a stream for each of the 4 channels (0: none)\nsnd_songs:\n')
            for sn, st in self.songs:
                labs = ['snd_s_%s_%d' % (sn, c) for c in range(len(st))] + ['0'] * (4 - len(st))
                f.write('\tdc.l\t' + ','.join(labs) + '\n')
            for sn, st in self.songs:
                for c, s in enumerate(st):
                    f.write('snd_s_%s_%d:\n' % (sn, c))
                    for k in range(0, len(s), 24):
                        f.write('\tdc.b\t' + ','.join(str(x) for x in s[k:k + 24]) + '\n')
            f.write('\teven\n')

    def _write816(self, path, head):
        with open(path, 'w') as f:
            f.write(head)
            self._consts(f, '%s = %d\n')
            f.write('; the effects: start, end, rate, volume\nsnd_fxtab\n')
            for n, s, e, r, v in self.fx:
                f.write('\t!32 $%06x,$%06x\n\t!16 %d,$%04x\t; %s\n' % (s, e, r, v, n))
            f.write('; the instruments: start, end, loop start, loop end, rate table, volume, 0\nsnd_intab\n')
            for n, s, e, ls, le, N, v in self.inst:
                f.write('\t!32 $%06x,$%06x,$%06x,$%06x\n\t!16 snd_r_%s,0,$%04x,0\n' % (s, e, ls, le, n, v))
            for n, s, e, ls, le, N, v in self.inst:
                f.write('snd_r_%s\t; the rate of each note\n' % n)
                r = self.rates(N)
                for k in range(0, 128, 16):
                    f.write('\t!16 ' + ','.join(str(x) for x in r[k:k + 16]) + '\n')
            f.write('; the songs: a stream for each of the 4 channels (0: none)\nsnd_songs\n')
            for sn, st in self.songs:
                labs = ['snd_s_%s_%d' % (sn, c) for c in range(len(st))] + ['0'] * (4 - len(st))
                f.write('\t!16 ' + ','.join(labs) + '\n')
            for sn, st in self.songs:
                for c, s in enumerate(st):
                    f.write('snd_s_%s_%d\n' % (sn, c))
                    for k in range(0, len(s), 24):
                        f.write('\t!8 ' + ','.join(str(x) for x in s[k:k + 24]) + '\n')


# ---------------------------------------------------------------- effect makers
# each returns samples (floats) at RATE

def env_exp(n, k):
    return [math.exp(-k * i / n) for i in range(n)]


def sweep(rate, dur, f0, f1, wave=None, curve=1.0, decay=3.0, vol=1.0):
    wave = wave or w_square()
    n = int(dur * rate)
    ph, out = 0.0, []
    for i in range(n):
        t = i / n
        f = f0 + (f1 - f0) * (t ** curve)
        ph += f / rate
        out.append(wave(ph) * math.exp(-decay * t) * vol)
    return out


def noise(rate, dur, cutoff=4000, decay=4.0, rnd=None, attack=0.0, vol=1.0, cut_end=None):
    rnd = rnd or random.Random(7)
    n = int(dur * rate)
    y, out = 0.0, []
    for i in range(n):
        t = i / n
        c = cutoff if cut_end is None else cutoff + (cut_end - cutoff) * t
        a = 1 - math.exp(-2 * math.pi * c / rate)
        y += a * (rnd.uniform(-1, 1) - y)
        env = math.exp(-decay * t)
        if attack and t < attack:
            env *= t / attack
        out.append(y * env)
    return normalize(out, vol)


def tone(rate, dur, freqs, decay=3.0, wave=None, vol=1.0):
    # FREQS: (frequency, amplitude, decay rate) partials
    n = int(dur * rate)
    out = []
    for i in range(n):
        t = i / rate
        out.append(sum(a * math.sin(2 * math.pi * f * t) * math.exp(-d * t) for f, a, d in freqs))
    return normalize(out, vol)


def mix(*parts):
    n = max(len(p) for p in parts)
    return [sum(p[i] for p in parts if i < len(p)) for i in range(n)]


def concat(*parts):
    out = []
    for p in parts:
        out += p
    return out


def silence(rate, dur):
    return [0.0] * int(rate * dur)
