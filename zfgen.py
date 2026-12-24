#!/usr/bin/env python3
# zfgen.py - the generated parts of the Z80 Forth (zforth.z80 and its banks), and checks
#
# The Z80 Forth is one core bank, always at $2000, and banks paged in at $4000 (see
# zforth.z80). A word is marked in the source by a directive line before its label:
#
#   ;@ NAME [$flags]       a word; its label is the next one: fzx_x in the core, fzb_x in a
#                          bank. A core word's label follows its inline length byte
#                          (defb fze_x-fzx_x, or defb 0)
#   ;@stub                 an internal routine fzb_x in a bank that other banks call: its
#                          stub is fzf_x
#
# Made here:
#   zfstub.i   (included at the end of the core) the bank numbers, and for each word in a
#              bank its xt in the core: defb 0 (no inline code), then
#              fzx_x: call fz_far / defb bank / defw fzb_x; and the fzf_ stubs the same way
#   zfhead.i   (included in the header bank) every word's header, linked in the order of
#              forth816.a's words (so WORDS lists them as the 65816's does), then
#              fz_lastrom
#
# Checks: every word of forth816.a is here (and no other); no code in one bank refers to
# a label in another bank (only to the core's, and to stubs); the core refers to no bank's
# labels.

import re
import sys

CORE = 'zforth.z80'
BANKS = [			# (file, bank, its equate)
	('zfh.z80', 0x7c, 'FZB_H'),	# the headers, FIND, WORDS
	('zfa.z80', 0x7d, 'FZB_A'),	# the interpreter and the compiler
	('zfn.z80', 0x7e, 'FZB_N'),	# numbers, arithmetic, doubles, strings, tools
	('zff.z80', 0x7f, 'FZB_F'),	# files, the IML
	('zfr.z80', 0x74, 'FZB_R'),	# reals
	('zfg.z80', 0x75, 'FZB_G'),	# graphics
	('zfx.z80', 0x76, 'FZB_X'),	# HELP and the rest
]
GENERATED = ('zfstub.i', 'zfhead.i')

def die(msg):
	print('zfgen.py: ' + msg, file=sys.stderr)
	sys.exit(1)

def acme_words(path):
	"""forth816.a's word names, in order"""
	names = []
	pat = re.compile(r'^\s*\+(HEADI?\s+[^,]+,|CONST|FUN|FCMP|GFOUR|FOP2)\s*"((?:[^"\\]|\\.)*)"')
	for line in open(path):
		m = pat.match(line)
		if m:
			names.append(re.sub(r'\\(.)', r'\1', m.group(2)))
	return names

def strip(line):
	"""a line without its comment and strings"""
	line = re.sub(r'"[^"]*"', '""', line)
	line = re.sub(r"'.'", "0", line)
	i = line.find(';')
	return line if i < 0 else line[:i]

def scan(path):
	"""(the words, the stubs, the labels defined, the references) of one source file"""
	lines = open(path).read().split('\n')
	words, stubs, labels, refs = [], [], {}, []
	pending = None
	for n, line in enumerate(lines, 1):
		s = line.strip()
		if s.startswith(';@stub'):
			pending = ('stub', None, 0, n, False)
			continue
		if s.startswith(';@ '):
			parts = s[3:].split()
			if not parts:
				die('%s:%d: a directive without a name' % (path, n))
			flags = 0
			if len(parts) > 1:
				flags = int(parts[1].lstrip('$'), 16)
			pending = ('word', parts[0], flags, n, False)
			continue
		code = strip(line)
		m = re.match(r'^([A-Za-z_][A-Za-z0-9_]*):(.*)$', code)
		if m:
			name, rest = m.group(1), m.group(2)
			if re.match(r'\s*equ\b', rest, re.I):
				continue
			labels[name] = n
			if pending:
				kind, wname, flags, dn, sawdefb = pending
				if kind == 'stub':
					if not name.startswith('fzb_'):
						die('%s:%d: ;@stub needs an fzb_ label (%s)' % (path, n, name))
					stubs.append(name)
				else:
					words.append((wname, flags, name, sawdefb, n))
				pending = None
			code = rest
		elif pending and re.match(r'^\s*defb\b', code, re.I):
			pending = pending[:4] + (True,)
		for t in re.findall(r'\b([A-Za-z_][A-Za-z0-9_]*)\b', code):
			refs.append((t, n))
	return words, stubs, labels, refs

def main():
	acme = acme_words('forth816.a')
	files = [(CORE, None, None)] + BANKS
	info = {}
	for f, bank, eq in files:
		info[f] = scan(f)

	words = {}			# name -> (file, bank, label, flags)
	stubs = []
	for f, bank, eq in files:
		ws, ss, labels, refs = info[f]
		for wname, flags, label, sawdefb, n in ws:
			if wname in words:
				die('%s:%d: %s is defined twice' % (f, n, wname))
			if bank is None:
				if not label.startswith('fzx_'):
					die('%s:%d: a core word needs an fzx_ label (%s)' % (f, n, label))
				if not sawdefb:
					die('%s:%d: %s: no inline length (defb) before its label' % (f, n, wname))
			else:
				if not label.startswith('fzb_'):
					die('%s:%d: a banked word needs an fzb_ label (%s)' % (f, n, label))
			words[wname] = (f, bank, label, flags)
		for s in ss:
			stubs.append((f, bank, s))

	missing = [w for w in acme if w not in words]
	extra = [w for w in words if w not in acme]
	if missing:
		print('zfgen.py: not in the Z80 Forth yet (%d): %s' % (len(missing), ' '.join(missing)), file=sys.stderr)
	if extra:
		die('words the 65816 Forth hasn\'t: ' + ' '.join(extra))

	# where every label is
	home = {}
	for f, bank, eq in files:
		for lab in info[f][2]:
			if lab in home:
				die('%s: label %s is defined in %s too' % (f, lab, home[lab]))
			home[lab] = f
	stubnames = set()
	for wname, (f, bank, label, flags) in words.items():
		if bank is not None:
			x = 'fzx_' + label[4:]
			if x in home:
				die('%s: %s is a stub\'s name (the word %s): rename it' % (home[x], x, wname))
			stubnames.add(x)
	for f, bank, s in stubs:
		x = 'fzf_' + s[4:]
		if x in home:
			die('%s: %s is a stub\'s name: rename it' % (home[x], x))
		stubnames.add(x)

	bad = 0
	for f, bank, eq in files:
		for t, n in info[f][3]:
			h = home.get(t)
			if h is None or h == f or h == CORE:
				continue
			print('%s:%d: %s is in %s (another bank)' % (f, n, t, h), file=sys.stderr)
			bad += 1
	if bad:
		die('%d references across banks' % bad)

	# zfstub.i
	out = ['; zfstub.i - made by zfgen.py from the Z80 Forth\'s sources: don\'t edit', '']
	for f, bank, eq in BANKS:
		out.append('%s:\tequ $%02x\t\t; %s' % (eq, bank, f))
	out.append('')
	for name in acme + sorted(w for w in words if w not in acme):
		if name not in words:
			continue
		f, bank, label, flags = words[name]
		if bank is None:
			continue
		out.append('\tdefb 0\t\t\t; ' + name)
		out.append('fzx_%s:\tcall fz_far' % label[4:])
		out.append('\tdefb $%02x' % bank)
		out.append('\tdefw ' + label)
	for f, bank, s in stubs:
		out.append('fzf_%s:\tcall fz_far' % s[4:])
		out.append('\tdefb $%02x' % bank)
		out.append('\tdefw ' + s)
	open('zfstub.i', 'w').write('\n'.join(out) + '\n')

	# zfhead.i
	out = ['; zfhead.i - made by zfgen.py from the Z80 Forth\'s sources: don\'t edit', '']
	prev = '0'
	n = 0
	for name in acme:
		if name not in words:
			continue
		f, bank, label, flags = words[name]
		xt = label if bank is None else 'fzx_' + label[4:]
		n += 1
		h = 'fzh_%d' % n
		chars = ','.join(str(ord(c)) for c in name.upper())
		out.append('%s:\tdefw %s' % (h, prev))
		out.append('\tdefb $%02x\t\t\t; %s' % (flags + len(name), name))
		out.append('\tdefb ' + chars)
		out.append('\tdefw ' + xt)
		prev = h
	out.append('fz_lastrom:\tequ ' + prev)
	open('zfhead.i', 'w').write('\n'.join(out) + '\n')
	print('zfgen.py: %d words (%d in the core), %d stubs' % (len(words),
		sum(1 for w in words.values() if w[1] is None), len(stubs)))

main()
