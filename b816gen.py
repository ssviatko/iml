#!/usr/bin/env python3
# b816gen.py - makes the parts of the 65816 BASIC that must match the 68000 BASIC exactly,
# from basic.s (so there is only one copy of them):
#   b816equ.a   the equates: hardware, the block layout (D_xxx), tokens, error numbers...
#   b816help.a  the DRAWTEXT font (bank $FC)
#   b816man.bin HELP's table and the manual (BASIC_README), in segments (65816.c loads it)
# The Makefile runs it whenever basic.s changes.

import re
import sys

src = open('basic.s').read().split('\n')


def find(prefix):
    for i, l in enumerate(src):
        if l.startswith(prefix):
            return i
    sys.exit('b816gen: no "%s" in basic.s' % prefix)


# ---------------------------------------------------------------- equates
# these differ on the 65816 (see b816mac.a and docs/basic816.md)
own = {'BASE', 'BPTR', 'STACKTOP', 'STKLIMIT', 'MAGIC'}
start = find('; ---------------------------------------------------------------- hardware')
end = find('; ---------------------------------------------------------------- macros')
out = ['; made by b816gen.py from basic.s: do not edit',
       '',
       'BPTR = $001000\t\t; LOMEM of the BASIC in memory (for the warm start), a long',
       'STACKTOP = $dfff\t\t; the 65816 stack (shared with the monitor)',
       'STKLIMIT = $2000\t\t; expressions nested deeper than this: FORMULA TOO COMPLEX',
       'MAGIC_LO = $4d49\t\t; "IML6": the block\'s magic (the layout differs from the 68000\'s)',
       'MAGIC_HI = $364c',
       '']
for l in src[start:end]:
    s = l.strip()
    if s.startswith('ifnd') or s.startswith('endif'):
        continue
    m = re.match(r'^(\w+)\s+equ\s+([^;]*?)\s*(;.*)?$', l)
    if m:
        name, val, com = m.group(1), m.group(2), m.group(3) or ''
        if name in own:
            continue
        out.append('%s = %s%s' % (name, val, ('\t' + com) if com else ''))
    else:
        out.append(l)
# and the sprites' equates (the 65816 sprite worker, b816spr.a, uses them too)
sprites = find('; ---------------------------------------------------------------- sprites')
out.append('; the sprites (from the sprites section)')
for l in src[sprites:]:
    m = re.match(r'^(\w+)\s+equ\s+([^;]*?)\s*(;.*)?$', l)
    if m:
        name, val, com = m.group(1), m.group(2), m.group(3) or ''
        out.append('%s = %s%s' % (name, val, ('\t' + com) if com else ''))
open('b816equ.a', 'w').write('\n'.join(out) + '\n')

# ---------------------------------------------------------------- help, manual, font


def acme_string(s):
    # a vasm string body -> ACME !tx items (ACME 0.97 strings can't hold " or \)
    items, cur = [], ''
    for ch in s:
        if ch in '"\\':
            if cur:
                items.append('"%s"' % cur)
                cur = ''
            items.append(str(ord(ch)))
        else:
            cur += ch
    if cur:
        items.append('"%s"' % cur)
    return items


def dcb(args):
    # split a dc.b operand list, keeping strings whole
    items, i = [], 0
    while i < len(args):
        c = args[i]
        if c == '"':
            j = args.index('"', i + 1)
            items += acme_string(args[i + 1:j])
            i = j + 1
        elif c in ', \t':
            i += 1
        else:
            j = i
            while j < len(args) and args[j] not in ',':
                j += 1
            items.append(args[i:j].strip())
            i = j
    return items


# HELP's text: the table (helptab, keyword names and their text) and the manual
# (BASIC_README) go to b816man.bin, which 65816.c loads. They're too big for one bank (and
# will grow), so they're cut into segments, each in a free part of memory (REGIONS). A
# segment ends with $01 and a 3 byte address (little endian): the text goes on there. A
# cut is only made between two of the table's entries or two of the manual's lines, where
# b816hlp.a looks for it (hp_seg). The first segment starts with a header: "IMLHELPD",
# the manual's address, the table's address (longs, little endian).
# b816man.bin is the segments one after another, each as its address and its length (longs,
# little endian) then its bytes. The DRAWTEXT font goes to b816help.a (for the system ROM,
# sysgfx816.a).
REGIONS = [(0xfa0000, 0xfb0000), (0xf90000, 0xfa0000), (0xf80000, 0xf90000), (0xf70000, 0xf80000)]	# ROM banks from the top down ($FB is the Forths' HELP, forthhelp.bin)
start = find('helptab:')
tabend = find('; HELPTAB end')


def dcb_bytes(args):
    # a dc.b operand list -> bytes
    b, i = bytearray(), 0
    while i < len(args):
        c = args[i]
        if c == '"':
            j = args.index('"', i + 1)
            b += args[i + 1:j].encode('latin-1')
            i = j + 1
        elif c in ', \t':
            i += 1
        else:
            j = i
            while j < len(args) and args[j] != ',':
                j += 1
            v = args[i:j].strip()
            b.append(int(v[1:], 16) if v.startswith('$') else int(v))
            i = j
    return b


tab = bytearray()
for l in src[start + 1:tabend]:
    s = l.strip()
    if s.startswith('dc.b'):
        tab += dcb_bytes(s[4:].split(';')[0].strip() if '"' not in s else s[4:].strip())
    elif s == '' or s.startswith(';') or s == 'even':
        pass
    else:
        sys.exit('b816gen: don\'t know "%s" in helptab' % l)
# the table's entries: names (each ending with 0), an empty name, the text (ending with 0);
# an empty first name ends the table
pieces, i = [], 0
while tab[i] != 0:
    j = i
    while tab[j] != 0:
        j = tab.index(0, j) + 1
    j = tab.index(0, j + 1) + 1
    pieces.append(('t', bytes(tab[i:j])))
    i = j
pieces.append(('t', b'\0'))
man = open('BASIC_README', 'rb').read()
lines = man.split(b'\n')
for k, l in enumerate(lines):
    if k < len(lines) - 1:
        l += b'\n'
    if l:
        pieces.append(('m', l))
pieces.append(('m', b'\0'))
for kind, p in pieces:
    if 1 in p:
        sys.exit('b816gen: a $01 byte in the help text')

segs = []
ri = 0
cur = bytearray(16)
base = REGIONS[0][0]
first_t = first_m = None
for kind, p in pieces:
    while len(cur) + len(p) + 4 > REGIONS[ri][1] - REGIONS[ri][0]:
        ri += 1
        if ri >= len(REGIONS):
            sys.exit('b816gen: the help text doesn\'t fit in REGIONS')
        nb = REGIONS[ri][0]
        cur += bytes([1, nb & 0xff, (nb >> 8) & 0xff, (nb >> 16) & 0xff])
        segs.append((base, cur))
        base, cur = nb, bytearray()
    if kind == 't' and first_t is None:
        first_t = base + len(cur)
    if kind == 'm' and first_m is None:
        first_m = base + len(cur)
    cur += p
segs.append((base, cur))
h = segs[0][1]
h[0:16] = b'IMLHELPD' + first_m.to_bytes(4, 'little') + first_t.to_bytes(4, 'little')
with open('b816man.bin', 'wb') as f:
    for a, d in segs:
        f.write(a.to_bytes(4, 'little') + len(d).to_bytes(4, 'little') + bytes(d))
print('b816gen: help text %d bytes in %d segments (%s)' % (sum(len(d) for a, d in segs), len(segs),
      ', '.join('$%06X+%d' % (a, len(d)) for a, d in segs)))

# the font
# (the system ROM's font: sysgfx68.i, its labels g_font and g_fontend)
out = ['; made by b816gen.py from sysgfx68.i: do not edit', '']
gsrc = open('sysgfx68.i').read().split('\n')
fstart = [i for i, l in enumerate(gsrc) if l.startswith('; the font (made by a script)')][0]
fend = [i for i, l in enumerate(gsrc) if l.startswith('g_fontend:')][0] + 1
for l in gsrc[fstart:fend]:
    s = l.strip()
    m = re.match(r'^g_(\w+):\s*$', l)
    if m:
        out.append(m.group(1))
    elif s.startswith('dc.b'):
        out.append('\t!tx ' + ','.join(dcb(s[4:].strip())))
    elif s == 'even':
        out.append('\t!align 1,0,0')
    elif s.startswith('cnop'):
        out.append('\t!align 255,0,0')
    elif s == '' or s.startswith(';'):
        out.append(l)
    else:
        sys.exit('b816gen: don\'t know "%s"' % l)
open('b816help.a', 'w').write('\n'.join(out) + '\n')
