#!/usr/bin/env python3
# b816gen.py - makes the parts of the 65816 BASIC that must match the 68000 BASIC exactly,
# from basic.s (so there is only one copy of them):
#   b816equ.a   the equates: hardware, the block layout (D_xxx), tokens, error numbers...
#   b816help.a  the HELP table, the manual (BASIC_README) and the DRAWTEXT font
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


start = find('helptab:')
out = ['; made by b816gen.py from basic.s: do not edit', '']
for l in src[start:]:
    s = l.strip()
    m = re.match(r'^(\w+):\s*$', l)
    if m:
        out.append(m.group(1))
    elif s.startswith('dc.b'):
        out.append('\t!tx ' + ','.join(dcb(s[4:].strip())))
    elif s == 'even':
        out.append('\t!align 1,0,0')
    elif s.startswith('cnop'):
        out.append('\t!align 255,0,0')
    elif s.startswith('incbin'):
        out.append('\t!binary ' + s.split(None, 1)[1])
    elif s == '' or s.startswith(';'):
        out.append(l)
    else:
        sys.exit('b816gen: don\'t know "%s"' % l)
open('b816help.a', 'w').write('\n'.join(out) + '\n')
