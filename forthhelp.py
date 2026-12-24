#!/usr/bin/env python3
# forthhelp.py - forthhelp.txt -> forthhelp.bin, the 16 bit Forths' HELP (loaded at $FB0000)
#
#   python3 forthhelp.py forthhelp.txt forthhelp.bin [forth68.s forth816.a zforth.z80 ...]
#
# The image: "IMLFHELP", then entries: a length byte (0 ends them), the name (upper case),
# the text (lines ending in 13), a 0. Comment lines (#) only come before the first topic. HELP alone shows the entry TOPICS. Given Forth
# sources, it checks that every word they define has an entry.
import re, sys

src, out = sys.argv[1], sys.argv[2]
topics = []          # [name, title, intro lines, [words]]
words = {}           # name -> (stack, lines, topic)
order = []
cur = None
last = None
for n, l in enumerate(open(src).read().split('\n'), 1):
    l = l.rstrip()
    if not l or (cur is None and l.startswith('#')):
        continue                # (comments only before the first topic)
    if len(l) > 78:
        sys.exit('%s:%d: longer than 78 columns' % (src, n))
    if l.startswith('== '):
        name, title = l[3:].split(' ', 1)
        cur = [name, title, [], []]
        topics.append(cur)
        last = None
    elif l[0] != ' ':
        name, _, stack = l.partition(' ')
        if name == '.' + cur[0]:
            last = cur[2]
            continue
        if name in words:
            sys.exit('%s:%d: %s twice' % (src, n, name))
        last = []
        words[name] = (stack, last, cur[0])
        cur[3].append(name)
        order.append(name)
    else:
        last.append(l)

def columns(names, width=78, col=16):
    lines, line = [], ''
    for w in names:
        cell = w.ljust(col if len(w) < col else ((len(w) // col) + 1) * col)
        if len(line) + len(w) > width:
            lines.append(line.rstrip())
            line = ''
        line += cell
    if line.strip():
        lines.append(line.rstrip())
    return lines

entries = []
t = ['Topics (HELP topic lists its words, HELP word explains one):', '']
t += ['  %-12s %s' % (tp[0], tp[1]) for tp in topics]
entries.append(('TOPICS', t))
for tp in topics:
    t = [tp[1], ''] + tp[2] + ([''] if tp[2] else []) + columns(tp[3]) + ['', 'HELP word explains one.']
    entries.append((tp[0], t))
for w in order:
    stack, lines, tp = words[w]
    entries.append((w, [(w + ' ' + stack).rstrip()] + lines + ['(HELP %s)' % tp]))

b = bytearray(b'IMLFHELP')
for name, lines in entries:
    nm = name.upper().encode()
    assert 0 < len(nm) < 32, name
    b.append(len(nm))
    b += nm
    b += ('\r'.join(lines) + '\r').encode('ascii')
    b.append(0)
b.append(0)
open(out, 'wb').write(b)

missing = []
for f in sys.argv[3:]:
    s = open(f).read()
    names = re.findall(r'^\s*(?:HEAD|HEADI)\s+\w+,[^,]+,(?:"([^"]*)"|\'([^\']*)\'|(\d+))', s, re.M)
    names += [(m, '', '') for m in re.findall(r'^\s*(?:CONST|FUN|FCMP|GFOUR)\s+\w+,"([^"]*)"', s, re.M)]
    # (acme: +HEAD flags, "NAME" / +HEADI flags, "NAME", length / +CONST "NAME", value ...)
    unesc = lambda m: re.sub(r'\\(.)', r'\1', m)
    names += [(unesc(m), '', '') for m in re.findall(r'^\s*\+(?:HEAD|HEADI)\s+[^,"]+,\s*"((?:[^"\\]|\\.)*)"', s, re.M)]
    names += [(unesc(m), '', '') for m in re.findall(r'^\s*\+(?:CONST|FUN|FCMP|GFOUR|FOP2)\s+"((?:[^"\\]|\\.)*)"', s, re.M)]
    names += [(m, '', '') for m in re.findall(r'^;@ (\S+)', s, re.M)]   # the Z80's (zfgen.py)
    for a, b2, c in names:
        nm = a or b2 or (chr(int(c)) if c else '')
        if nm and nm.upper() not in words and nm not in ('name',):
            missing.append(nm)
if missing:
    sys.exit('forthhelp.txt has no entry for: ' + ' '.join(sorted(set(missing))))
if len(b) > 0x10000:
    sys.exit('forthhelp.bin is over 64K: bank $FB holds it')
print('forthhelp.bin: %d bytes, %d topics, %d words' % (len(b), len(topics), len(words)))
