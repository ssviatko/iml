INCL = -I.
CFLAGS = -Wall -O3 -flto=auto $(INCL)
UNAME = $(shell uname)
CC = gcc
LD = gcc
LDFLAGS = -flto=auto -lm
CONS_LDFLAGS = -flto=auto -lX11 -lm -lpthread
# sound (docs/audio.md): fconsole plays through ALSA when its headers are there (libasound2-dev
# on Debian and Ubuntu, alsa-lib on Arch); without them it builds anyway, and plays silently
ifneq ($(wildcard /usr/include/alsa/asoundlib.h),)
SOUND_CFLAGS = -DHAVE_ALSA
SOUND_LDFLAGS = -lasound
endif
# Arch Linux and distros based on it (ID or ID_LIKE "arch" in /etc/os-release) keep the
# ncursesw headers in /usr/include, not /usr/include/ncursesw: tell nconsole.c
ifneq ($(shell test -e /etc/arch-release && echo y || grep -qsE '^(ID|ID_LIKE)="?([^"]* )?arch( |"|$$)' /etc/os-release && echo y),)
CFLAGS += -DARCH_LINUX
endif

# the memory and I/O driver, and the 3D hardware it calls (g3d.c)
MEMIO_OBJS = memio_driver.o g3d.o
65816_OBJS = 65816.o 65816_engine.o $(MEMIO_OBJS) serial.o speedreport.o
65816_TARGET = 65816
Z80_OBJS = z80.o z80_engine.o $(MEMIO_OBJS) serial.o speedreport.o
Z80_TARGET = z80
M68K_OBJS = m68k.o m68k_engine.o $(MEMIO_OBJS) serial.o speedreport.o
M68K_TARGET = m68k
# vasm (Motorola syntax, 68000 backend): vasmm68k_mot when built from source, vasm.vasmm68k-mot
# from the snap package. /snap/bin is only on PATH after logging in again, so fall back to it.
VASM ?= $(firstword $(shell which vasmm68k_mot vasm.vasmm68k-mot 2>/dev/null) /snap/bin/vasm.vasmm68k-mot)
RV_OBJS = randvideo.o $(MEMIO_OBJS)
RV_TARGET = randvideo
NC_OBJS = nearcolor.o $(MEMIO_OBJS)
NC_TARGET = nearcolor
KE_OBJS = kbdecho.o $(MEMIO_OBJS)
KE_TARGET = kbdecho
#CONS_OBJS = console.o memio_driver.o
#CONS_TARGET = console
FASTCONS_OBJS = fastconsole.o $(MEMIO_OBJS) sound.o
FASTCONS_TARGET = fconsole
TCONS_OBJS = tconsole.o $(MEMIO_OBJS)
TCONS_TARGET = tconsole
NCONS_OBJS = nconsole.o $(MEMIO_OBJS)
NCONS_TARGET = nconsole
BSAVE_OBJS = bsave.o
BSAVE_TARGET = bsave
BLOAD_OBJS = bload.o
BLOAD_TARGET = bload
FILER_OBJS = filer.o prodos.o
FILER_TARGET = filer
GCONV_OBJS = gconvert.o
GCONV_TARGET = gconvert
SCONV_OBJS = sconvert.o
SCONV_TARGET = sconvert
MMGC_OBJS = mmgc.o mmgc_test.o
MMGC_TARGET = mmgc_test

all: $(65816_TARGET) $(Z80_TARGET) $(M68K_TARGET) $(RV_TARGET) $(NC_TARGET) $(KE_TARGET) $(MMGC_TARGET) $(FASTCONS_TARGET) $(TCONS_TARGET) $(NCONS_TARGET) $(BSAVE_TARGET) $(BLOAD_TARGET) $(GCONV_TARGET) $(SCONV_TARGET) $(FILER_TARGET) warren mouse foundry abyssal audio walk3d sector3d mesh3d vinecrown qtconsole vc.vol
	./copywarez.sh

# qtconsole (qtconsole/README.md): rebuilt from scratch on every make, so it never runs
# with a stale build of memio_driver.c or the headers (CMake doesn't track them all)
.PHONY: qtconsole
qtconsole:
	rm -rf qtconsole/build
	cmake -S qtconsole -B qtconsole/build
	cmake --build qtconsole/build -j

# Iron Warren (docs/warren.md): the same game for the 68000 and the 65816, loaded at $20000.
# warrengen.py draws the graphics for both, warrensnd.py makes the sounds (at $34000; the
# 65816's program, warren816c.bin, is padded to $14000 and warrensnd.bin added after it)
warren: warren/warren68.bin warren/warren816.bin warren/warren.spr

warren/warrengfx.i warren/warrengfx.a warren/warren.spr &: warren/warrengen.py char_rom.h
	cd warren && python3 warrengen.py ../char_rom.h .

warren/warrensnd.bin warren/warrensnd.i warren/warrensnd.a &: warren/warrensnd.py audio/sndlib.py
	cd warren && python3 warrensnd.py .

warren/warren68.bin: warren/warren68.s warren/warrengfx.i warren/warrensnd.bin warren/warrensnd.i audio/snddrv68.i
	cd warren && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L warren68.lst -o warren68.bin warren68.s

warren/warren816.bin: warren/warren816.a warren/warrengfx.a warren/warrensnd.bin warren/warrensnd.a audio/snddrv816.a
	cd warren && acme -l warren816.lbl warren816.a
	cd warren && cp warren816c.bin warren816.bin && truncate -s 81920 warren816.bin && cat warrensnd.bin >> warren816.bin

# Walk3D (docs/walk3d.md): the 3D hardware's demonstration, for the 68000 and the 65816,
# loaded at $20000. walk3dgen.py makes the textures, the map and the command lists
# (walk3dgfx.bin, at $30000); the 68000's program takes it in itself (incbin), the
# 65816's code (walk3d816c.bin) is padded to 64K and walk3dgfx.bin added after it
walk3d: walk3d/walk3d68.bin walk3d/walk3d816.bin

walk3d/walk3dgfx.bin walk3d/walk3dgfx.i walk3d/walk3dgfx.a &: walk3d/walk3dgen.py
	cd walk3d && python3 walk3dgen.py .

walk3d/walk3d68.bin: walk3d/walk3d68.s walk3d/walk3dgfx.bin walk3d/walk3dgfx.i
	cd walk3d && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L walk3d68.lst -o walk3d68.bin walk3d68.s

walk3d/walk3d816.bin: walk3d/walk3d816.a walk3d/walk3dgfx.bin walk3d/walk3dgfx.a
	cd walk3d && acme -l walk3d816.lbl walk3d816.a
	cd walk3d && cp walk3d816c.bin walk3d816.bin && truncate -s 65536 walk3d816.bin && cat walk3dgfx.bin >> walk3d816.bin

# Sector3D (docs/sector3d.md): the 3D hardware's stage 2 demonstration (the sector
# renderer), for the 68000 and the 65816, loaded at $20000. sector3dgen.py makes the
# textures, the level (its BSP tree by bspbuild.py) and the command lists
# (sector3dgfx.bin, at $30000), put together as for Walk3D
sector3d: sector3d/sector3d68.bin sector3d/sector3d816.bin

sector3d/sector3dgfx.bin sector3d/sector3dgfx.i sector3d/sector3dgfx.a &: sector3d/sector3dgen.py bspbuild.py
	cd sector3d && python3 sector3dgen.py .

sector3d/sector3d68.bin: sector3d/sector3d68.s sector3d/sector3dgfx.bin sector3d/sector3dgfx.i
	cd sector3d && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L sector3d68.lst -o sector3d68.bin sector3d68.s

sector3d/sector3d816.bin: sector3d/sector3d816.a sector3d/sector3dgfx.bin sector3d/sector3dgfx.a
	cd sector3d && acme -l sector3d816.lbl sector3d816.a
	cd sector3d && cp sector3d816c.bin sector3d816.bin && truncate -s 65536 sector3d816.bin && cat sector3dgfx.bin >> sector3d816.bin

# Mesh3D (docs/mesh3d.md): the 3D hardware's stage 3 demonstration (triangles, light maps
# and collision), for the 68000 and the 65816, loaded at $20000. mesh3dgen.py (it needs
# numpy) makes the textures, the room, its light maps and the command lists (mesh3dgfx.bin,
# at $30000), put together as for Walk3D
mesh3d: mesh3d/mesh3d68.bin mesh3d/mesh3d816.bin

mesh3d/mesh3dgfx.bin mesh3d/mesh3dgfx.i mesh3d/mesh3dgfx.a &: mesh3d/mesh3dgen.py
	cd mesh3d && python3 mesh3dgen.py .

mesh3d/mesh3d68.bin: mesh3d/mesh3d68.s mesh3d/mesh3dgfx.bin mesh3d/mesh3dgfx.i
	cd mesh3d && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L mesh3d68.lst -o mesh3d68.bin mesh3d68.s

mesh3d/mesh3d816.bin: mesh3d/mesh3d816.a mesh3d/mesh3dgfx.bin mesh3d/mesh3dgfx.a
	cd mesh3d && acme -l mesh3d816.lbl mesh3d816.a
	cd mesh3d && cp mesh3d816c.bin mesh3d816.bin && truncate -s 65536 mesh3d816.bin && cat mesh3dgfx.bin >> mesh3d816.bin

# Vinecrown (docs/vinecrown.md): a game on the 3D hardware's stage 3, an overgrown
# ziggurat with enemies and a machete, for the 68000 and the 65816, loaded at $20000.
# vinegen.py (it needs numpy) makes the data: the common part (vinecommon.bin, at $30000:
# the textures, the creatures' models, the lists drawn before and after the world) and one
# file a phase (vinephaseN.bin, at $400000: its level, light maps, things and lists, with
# a header the programs read), each from its own file: phase 7, the ziggurat (ziggurat.py,
# which also writes the common part), phase 1, the abandoned village (village.py, the
# journey's first), phase 2, the deep jungle (jungle.py), phase 3, the waterfall gorge (gorge.py), phase 4, the caves (caves.py), phase 5, the swamp (swamp.py), phase 6, the lost city (city.py) and phase 0, the proving ground (proving.py, a test phase). vinesnd.py makes the sound effects (at $2B0000). The programs are code alone:
# they load the rest from the VC volume's root (vc.vol).
vinecrown: vinecrown/vinecrown68.bin vinecrown/vinecrown816.bin vinecrown/vinephase0.bin vinecrown/vinephase1.bin \
	vinecrown/vinephase2.bin vinecrown/vinephase3.bin vinecrown/vinephase4.bin vinecrown/vinephase5.bin \
	vinecrown/vinephase6.bin

vinecrown/vinecommon.bin vinecrown/vinecommon.i vinecrown/vinecommon.a vinecrown/vinephase7.bin &: vinecrown/vinegen.py vinecrown/vinemodels.py vinecrown/ziggurat.py
	cd vinecrown && python3 vinegen.py . ziggurat.py --common

vinecrown/vinephase0.bin: vinecrown/vinegen.py vinecrown/vinemodels.py vinecrown/proving.py vinecrown/vinecommon.bin
	cd vinecrown && python3 vinegen.py . proving.py

vinecrown/vinephase1.bin: vinecrown/vinegen.py vinecrown/vinemodels.py vinecrown/village.py vinecrown/vinecommon.bin
	cd vinecrown && python3 vinegen.py . village.py

vinecrown/vinephase2.bin: vinecrown/vinegen.py vinecrown/vinemodels.py vinecrown/jungle.py vinecrown/vinecommon.bin
	cd vinecrown && python3 vinegen.py . jungle.py

vinecrown/vinephase3.bin: vinecrown/vinegen.py vinecrown/vinemodels.py vinecrown/gorge.py vinecrown/vinecommon.bin \
	vinecrown/vinesnd.i
	cd vinecrown && python3 vinegen.py . gorge.py

vinecrown/vinephase4.bin: vinecrown/vinegen.py vinecrown/vinemodels.py vinecrown/caves.py vinecrown/vinecommon.bin \
	vinecrown/vinesnd.i
	cd vinecrown && python3 vinegen.py . caves.py

vinecrown/vinephase5.bin: vinecrown/vinegen.py vinecrown/vinemodels.py vinecrown/swamp.py vinecrown/vinecommon.bin \
	vinecrown/vinesnd.i
	cd vinecrown && python3 vinegen.py . swamp.py

vinecrown/vinephase6.bin: vinecrown/vinegen.py vinecrown/vinemodels.py vinecrown/city.py vinecrown/vinecommon.bin \
	vinecrown/vinesnd.i
	cd vinecrown && python3 vinegen.py . city.py

vinecrown/vinesnd.bin vinecrown/vinesnd.i vinecrown/vinesnd.a &: vinecrown/vinesnd.py audio/sndlib.py
	cd vinecrown && python3 vinesnd.py .

vinecrown/vinecrown68.bin: vinecrown/vinecrown68.s vinecrown/vinecommon.i vinecrown/vinesnd.i audio/snddrv68.i
	cd vinecrown && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L vinecrown68.lst -o vinecrown68.bin vinecrown68.s

vinecrown/vinecrown816.bin: vinecrown/vinecrown816.a vinecrown/vinecommon.a vinecrown/vinesnd.a audio/snddrv816.a
	cd vinecrown && acme -l vinecrown816.lbl vinecrown816.a
	cd vinecrown && cp vinecrown816c.bin vinecrown816.bin

# vc.vol: the VC volume, mounted as device 1 through the link vol1 -> vc.vol (the
# server opens vol0-volf by name; the link is made, or moved to vc.vol, unless vol1 is a real file). It is
# built afresh on every make: --create starts a new, empty file over the old one, so the
# whole volume is replaced. Its root holds Vinecrown: the two programs and their data
# files, as NAME=file (NAME is the ProDOS name on the volume, /VC/NAME). The data files are
# packed (NAME=file=base=limit: vinecrown/vcpack.c, into vinecrown/NAME.vcz; the game unpacks
# each as it loads it at base, and nothing of it may reach limit)
VC_FILES = VINECROWN68=vinecrown/vinecrown68.bin VINECROWN816=vinecrown/vinecrown816.bin \
	VINECOMMON=vinecrown/vinecommon.bin=30000=2B0000 VINESND=vinecrown/vinesnd.bin=2B0000=380000 \
	PHASE7=vinecrown/vinephase7.bin=400000=D00000 PHASE0=vinecrown/vinephase0.bin=400000=D00000 \
	PHASE1=vinecrown/vinephase1.bin=400000=D00000 PHASE2=vinecrown/vinephase2.bin=400000=D00000 \
	PHASE3=vinecrown/vinephase3.bin=400000=D00000 PHASE4=vinecrown/vinephase4.bin=400000=D00000 \
	PHASE5=vinecrown/vinephase5.bin=400000=D00000 PHASE6=vinecrown/vinephase6.bin=400000=D00000
vinecrown/vcpack: vinecrown/vcpack.c
	$(CC) -O2 -Wall -o $@ $<
.PHONY: vc.vol
vc.vol: $(foreach f,$(VC_FILES),$(word 2,$(subst =, ,$(f)))) $(FILER_TARGET) vinecrown/vcpack
	./filer vc.vol --create --format --name VC
	@for f in $(VC_FILES); do \
	  set -- $$(echo $$f | tr = ' '); name=$$1; src=$$2; \
	  if [ -n "$$3" ]; then \
	    vinecrown/vcpack $$src vinecrown/$$name.vcz $$3 $$4 || exit 1; src=vinecrown/$$name.vcz; \
	  fi; \
	  ./filer vc.vol --emplace --source $$src --dest $$name --type BIN || exit 1; \
	  echo "vc.vol: /VC/$$name from $$src"; \
	done
	@if [ ! -e vol1 ] || [ -L vol1 ]; then ln -sfn vc.vol vol1; fi
	@[ "$$(readlink vol1)" = vc.vol ] || echo "vc.vol: vol1 is not a link to vc.vol, so VC isn't mounted as device 1"

# Foundry Fall (docs/foundry.md): the same game for the 68000 and the 65816, loaded at
# $20000. foundrygen.py draws the graphics and lays out the levels for both: foundrygfx.bin
# (at $30000) and where things are in it. ACME makes at most 64K, so the 65816's code
# (foundry816c.bin) is padded to 64K and foundrygfx.bin added after it; foundrysnd.py makes
# the sounds, at $88000 (the file padded to $68000, then foundrysnd.bin)
foundry: foundry/foundry68.bin foundry/foundry816.bin foundry/foundry.spr

foundry/foundrygfx.bin foundry/foundrygfx.i foundry/foundrygfx.a foundry/foundry.spr &: foundry/foundrygen.py
	cd foundry && python3 foundrygen.py .

foundry/foundrysnd.bin foundry/foundrysnd.i foundry/foundrysnd.a &: foundry/foundrysnd.py audio/sndlib.py
	cd foundry && python3 foundrysnd.py .

foundry/foundry68.bin: foundry/foundry68.s foundry/foundrygfx.bin foundry/foundrygfx.i foundry/foundrysnd.bin foundry/foundrysnd.i audio/snddrv68.i
	cd foundry && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L foundry68.lst -o foundry68.bin foundry68.s

foundry/foundry816.bin: foundry/foundry816.a foundry/foundrygfx.bin foundry/foundrygfx.a foundry/foundrysnd.bin foundry/foundrysnd.a audio/snddrv816.a
	cd foundry && acme -l foundry816.lbl foundry816.a
	cd foundry && cp foundry816c.bin foundry816.bin && truncate -s 65536 foundry816.bin && cat foundrygfx.bin >> foundry816.bin
	cd foundry && truncate -s 425984 foundry816.bin && cat foundrysnd.bin >> foundry816.bin

# Abyssal Salvage (docs/abyssal.md): the same game for the 68000 and the 65816, loaded at
# $20000. abyssalgen.py draws the graphics and lays out the 30 waves for both:
# abyssalgfx.bin (at $30000) and where things are in it; abyssalsnd.py makes the sounds,
# at $130000. The 68000's program takes both in itself (incbin); the 65816's code
# (abyssal816c.bin) is padded to 64K, abyssalgfx.bin added, the file padded to $110000,
# then abyssalsnd.bin
abyssal: abyssal/abyssal68.bin abyssal/abyssal816.bin abyssal/abyssal.spr

abyssal/abyssalgfx.bin abyssal/abyssalgfx.i abyssal/abyssalgfx.a abyssal/abyssal.spr &: abyssal/abyssalgen.py
	cd abyssal && python3 abyssalgen.py .

abyssal/abyssalsnd.bin abyssal/abyssalsnd.i abyssal/abyssalsnd.a &: abyssal/abyssalsnd.py audio/sndlib.py
	cd abyssal && python3 abyssalsnd.py .

abyssal/abyssal68.bin: abyssal/abyssal68.s abyssal/abyssalgfx.bin abyssal/abyssalgfx.i abyssal/abyssalsnd.bin abyssal/abyssalsnd.i audio/snddrv68.i
	cd abyssal && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L abyssal68.lst -o abyssal68.bin abyssal68.s

abyssal/abyssal816.bin: abyssal/abyssal816.a abyssal/abyssalgfx.bin abyssal/abyssalgfx.a abyssal/abyssalsnd.bin abyssal/abyssalsnd.a audio/snddrv816.a
	cd abyssal && acme -l abyssal816.lbl abyssal816.a
	cd abyssal && cp abyssal816c.bin abyssal816.bin && truncate -s 65536 abyssal816.bin && cat abyssalgfx.bin >> abyssal816.bin
	cd abyssal && truncate -s 1114112 abyssal816.bin && cat abyssalsnd.bin >> abyssal816.bin

# the sound test (docs/audio.md) and the sound editor (docs/sound-editor.md), each the
# same program for the 68000 and the 65816, loaded at $20000. The sound test has
# audiogen.py's sounds at $30000: the 65816's program (audiotest816c.bin) is padded to 64K
# and audiosnd.bin added after it. The tempo lock demo (docs/audio.md) is built the same
# way, with tempogen.py's sounds and song (and its SND files, in audio/temposnd/). The
# tracker (docs/tracker.md) is one program for each CPU, loaded at $20000
audio: audio/audiotest68.bin audio/audiotest816.bin audio/sndedit68.bin audio/sndedit816.bin \
	audio/tempodemo68.bin audio/tempodemo816.bin audio/tracker68.bin audio/tracker816.bin

audio/tracker68.bin: audio/tracker68.s
	cd audio && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L tracker68.lst -o tracker68.bin tracker68.s

audio/tracker816.bin: audio/tracker816.a
	cd audio && acme -l tracker816.lbl tracker816.a

# the sound editor (docs/sound-editor.md), loaded at $20000
audio/sndedit68.bin: audio/sndedit68.s
	cd audio && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L sndedit68.lst -o sndedit68.bin sndedit68.s

audio/sndedit816.bin: audio/sndedit816.a
	cd audio && acme -l sndedit816.lbl sndedit816.a

audio/audiosnd.bin audio/audiosnd.i audio/audiosnd.a &: audio/audiogen.py
	cd audio && python3 audiogen.py .

audio/audiotest68.bin: audio/audiotest68.s audio/audiosnd.bin audio/audiosnd.i
	cd audio && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L audiotest68.lst -o audiotest68.bin audiotest68.s

audio/audiotest816.bin: audio/audiotest816.a audio/audiosnd.bin audio/audiosnd.a
	cd audio && acme -l audiotest816.lbl audiotest816.a
	cd audio && cp audiotest816c.bin audiotest816.bin && truncate -s 65536 audiotest816.bin && cat audiosnd.bin >> audiotest816.bin

audio/temposnd.bin audio/temposnd.i audio/temposnd.a &: audio/tempogen.py
	cd audio && python3 tempogen.py .

audio/tempodemo68.bin: audio/tempodemo68.s audio/temposnd.bin audio/temposnd.i
	cd audio && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L tempodemo68.lst -o tempodemo68.bin tempodemo68.s

audio/tempodemo816.bin: audio/tempodemo816.a audio/temposnd.bin audio/temposnd.a
	cd audio && acme -l tempodemo816.lbl tempodemo816.a
	cd audio && cp tempodemo816c.bin tempodemo816.bin && truncate -s 65536 tempodemo816.bin && cat temposnd.bin >> tempodemo816.bin

# the mouse demonstration and the sprite editor (docs/mouse.md, docs/sprite-editor.md),
# for the 68000 and the 65816, loaded at $20000
mouse: mouse/mousedemo68.bin mouse/mousedemo816.bin mouse/spred68.bin mouse/spred816.bin

mouse/mousedemo68.bin: mouse/mousedemo68.s
	cd mouse && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L mousedemo68.lst -o mousedemo68.bin mousedemo68.s

mouse/mousedemo816.bin: mouse/mousedemo816.a
	cd mouse && acme -l mousedemo816.lbl mousedemo816.a

mouse/spred68.bin: mouse/spred68.s
	cd mouse && $(VASM) -quiet -Fbin -m68000 -opt-brajmp -L spred68.lst -o spred68.bin spred68.s

mouse/spred816.bin: mouse/spred816.a
	cd mouse && acme -l spred816.lbl spred816.a

$(GCONV_TARGET): $(GCONV_OBJS)

	$(LD) $(GCONV_OBJS) -o $(GCONV_TARGET) $(LDFLAGS) -lz

# sconvert (docs/sound-editor.md): WAV files to Apple SND (AIFF) files
$(SCONV_TARGET): $(SCONV_OBJS)
	$(LD) $(SCONV_OBJS) -o $(SCONV_TARGET) $(LDFLAGS)

$(BSAVE_TARGET): $(BSAVE_OBJS)

	$(LD) $(BSAVE_OBJS) -o $(BSAVE_TARGET) $(LDFLAGS)

$(FILER_TARGET): $(FILER_OBJS)

	$(LD) $(FILER_OBJS) -o $(FILER_TARGET) $(LDFLAGS)

$(BLOAD_TARGET): $(BLOAD_OBJS)

	$(LD) $(BLOAD_OBJS) -o $(BLOAD_TARGET) $(LDFLAGS)

$(TCONS_TARGET): $(TCONS_OBJS)

	$(LD) $(TCONS_OBJS) -o $(TCONS_TARGET) $(LDFLAGS)

$(NCONS_TARGET): $(NCONS_OBJS)

	$(LD) $(NCONS_OBJS) -o $(NCONS_TARGET) $(LDFLAGS) -lncursesw

$(FASTCONS_TARGET): $(FASTCONS_OBJS)

	$(LD) $(FASTCONS_OBJS) -o $(FASTCONS_TARGET) $(CONS_LDFLAGS) $(SOUND_LDFLAGS)

sound.o: sound.c sound.h memio_driver.h
	$(CC) $(CFLAGS) $(SOUND_CFLAGS) -c sound.c

# the system ROMs (docs/mouse.md): interrupts, fatal errors and the mouse, at $FF0000.
# cursorgen.py draws the ROM mouse cursors for both
syscur.i syscur.a &: cursorgen.py
	python3 cursorgen.py .

# the 65816 system ROM: sys816.a padded to 8K, then the graphics (sysgfx816.a, at $FF2000)
sys816.bin: sys816.a syscur.a sysgfx816.a b816mac.a b816rt.a b816help.a
	acme sys816.a
	@test $$(stat -c %s sys816.bin) -le 8192 || (echo "sys816.a runs into the graphics at FF2000"; false)
	acme -r sysgfx816.r sysgfx816.a
	truncate -s 8192 sys816.bin && cat sysgfx816.bin >> sys816.bin
	@test $$(stat -c %s sys816.bin) -le 16384 || (echo "sys816.bin runs into Forth at FF4000"; false)

sys68.bin: sys68.s syscur.i sysgfx68.i
	$(VASM) -quiet -Fbin -m68000 -opt-brajmp -L sys68.lst -o sys68.bin sys68.s

# the 16 bit Forths' HELP text (loaded at $FB0000); checks every word has an entry
ZFSRC = zforth.z80 zfh.z80 zfa.z80 zfn.z80 zff.z80 zfr.z80 zfg.z80 zfx.z80
forthhelp.bin: forthhelp.txt forthhelp.py forth68.s forth816.a $(ZFSRC)
	python3 forthhelp.py forthhelp.txt forthhelp.bin forth68.s forth816.a $(ZFSRC)

# the 65816 Forth (docs/forth.md) at $FF4000, after the system ROM
forth816.bin: forth816.a b816mac.a
	acme -l forth816.lbl forth816.a
	@test $$(stat -c %s forth816.bin) -le 49152 || (echo "forth816.bin is bigger than FF4000-FFFFFF"; false)

$(65816_TARGET): $(65816_OBJS) e4.a 1c.a basic.s BASIC_README b816gen.py b816*.a mli816.a mli816c.a edit816.a term816.a xfer816.a sys816.bin sysgfx68.i forth816.bin forthhelp.bin

	acme -r e4.r e4.a
	acme -r edit816.r edit816.a
	acme -r 1c.r 1c.a
	acme term816.a
	python3 b816gen.py
	acme -DBASE=$$(( 0xfc0000 + (($$(stat -c %s 1c.o) + 0xff) & ~0xff) )) -l b816data.lbl b816data.a
	sed -n 's/^[[:space:]]*\([A-Za-z_][A-Za-z_0-9]*\)[[:space:]]*= \$$\([0-9a-f]*\).*/\1 = $$fc0000 + $$\2/p' b816data.lbl | grep -v '^BASE ' > b816data.sym
	acme -r b816.r -l b816.lbl b816.a
	sed -n 's/^[[:space:]]*\(fx_[A-Za-z_0-9]*\)[[:space:]]*= \$$\([0-9a-f]*\).*/\1 = $$fd0000 + $$\2/p' b816.lbl > b816sx.sym
	acme -r b816spr.r b816spr.a
	@test $$(( 0xfe4000 + $$(stat -c %s b816spr.bin) )) -le $$(( 0xff0000 )) || (echo "bank FE: the sprite worker runs past the bank"; false)
	acme -DCORE=$$(( 0xfd0000 + (($$(stat -c %s b816code.bin) + 0xff) & ~0xff) )) -l mli816c.lbl -r mli816c.r mli816c.a
	sed -n -e 's/^[[:space:]]*\([A-Za-z_][A-Za-z_0-9]*\)[[:space:]]*= \$$\([0-9a-f]\{1,4\}\)\([^0-9a-f].*\)\{0,1\}$$/\1 = $$fd0000 + $$\2/p' -e 't' -e 's/^[[:space:]]*\([A-Za-z_][A-Za-z_0-9]*\)[[:space:]]*= \$$\([0-9a-f]\{5,\}\).*/\1 = $$\2/p' mli816c.lbl | grep -v '^CORE ' > mli816c.sym
	acme -DMLIBASE=$$(( 0xfc0000 + (($$(stat -c %s 1c.o) + 0xff) & ~0xff) + (($$(stat -c %s b816data.bin) + 0xff) & ~0xff) )) -r mli816.r mli816.a
	@test $$(( 0xfc0000 + (($$(stat -c %s 1c.o) + 0xff) & ~0xff) + (($$(stat -c %s b816data.bin) + 0xff) & ~0xff) + $$(stat -c %s mli816.bin) )) -le $$(( 0xfd0000 )) || (echo "bank FC: BASIC's data and the MLI run past the bank"; false)
	$(LD) $(65816_OBJS) -o $(65816_TARGET) $(LDFLAGS)

$(Z80_TARGET): $(Z80_OBJS) zrom.z80 zmli.z80 zfiler.z80 zedit.z80 term.z80 xfer.z80 $(ZFSRC) zfgen.py forth816.a forthhelp.bin

	python3 zfgen.py
	z80asm zrom.z80 -o zrom24.bin -l 2> zrom.lst
	@test $$(stat -c %s zrom24.bin) -eq 131072 || (echo "zrom24.bin isn't 128K (the fixed ROM, banks \$$78-\$$7F, \$$74-\$$77, \$$73, \$$72 and \$$71)"; false)
	@test $$(stat -c %s forthhelp.bin) -le 98304 || (echo "forthhelp.bin is bigger than FD0000-FE7FFF"; false)
	python3 -c "import sys; d = open('zrom24.bin', 'rb').read(); h = open('forthhelp.bin', 'rb').read(); x = bytearray(b'\xff' * 0x100000); x[0xf0000:0x100000] = d[0x2000:0x12000]; x[0xe8000:0xf0000] = d[0x12000:0x1a000]; x[0xe6000:0xe8000] = d[0x1a000:0x1c000]; x[0xe4000:0xe6000] = d[0x1c000:0x1e000]; x[0xe2000:0xe4000] = d[0x1e000:0x20000]; x[0xd0000:0xd0000 + len(h)] = h; open('zrom.bin', 'wb').write(d[:0x2000]); open('zromx.bin', 'wb').write(x)"
	$(LD) $(Z80_OBJS) -o $(Z80_TARGET) $(LDFLAGS)
	
$(M68K_TARGET): $(M68K_OBJS) mrom.s basic.s BASIC_README mli68.s edit68.s sys68.bin forth68.s term68.s xfer68.s forthhelp.bin

	$(VASM) -quiet -Fbin -m68000 -L mrom.lst -o mrom.bin mrom.s
	$(VASM) -quiet -Fbin -m68000 -opt-brajmp -DBASE=$$(( 0xfc0000 + (($$(stat -c %s mrom.bin) + 0xff) & ~0xff) )) -L basic.lst -o basic.bin basic.s
	$(VASM) -quiet -Fbin -m68000 -opt-brajmp -DMLIBASE=$$(( 0xfc0000 + (($$(stat -c %s mrom.bin) + 0xff) & ~0xff) + (($$(stat -c %s basic.bin) + 0xff) & ~0xff) )) -L mli68.lst -o mli68.bin mli68.s
	$(VASM) -quiet -Fbin -m68000 -opt-brajmp -DEDBASE=$$(( 0xfc0000 + (($$(stat -c %s mrom.bin) + 0xff) & ~0xff) + (($$(stat -c %s basic.bin) + 0xff) & ~0xff) + (($$(stat -c %s mli68.bin) + 0xff) & ~0xff) )) -L edit68.lst -o edit68.bin edit68.s
	@test $$(stat -c %s sys68.bin) -le 16384 || (echo "sys68.bin runs into Forth at FF4000"; false)
	$(VASM) -quiet -Fbin -m68000 -opt-brajmp -L term68.lst -o term68.bin term68.s
	$(VASM) -quiet -Fbin -m68000 -opt-brajmp -L forth68.lst -o forth68.bin forth68.s
	@test $$(stat -c %s forth68.bin) -le 49152 || (echo "forth68.bin is bigger than FF4000-FFFFFF"; false)
	$(LD) $(M68K_OBJS) -o $(M68K_TARGET) $(LDFLAGS)

$(RV_TARGET): $(RV_OBJS)

	$(LD) $(RV_OBJS) -o $(RV_TARGET) $(LDFLAGS)

$(NC_TARGET): $(NC_OBJS)

	$(LD) $(NC_OBJS) -o $(NC_TARGET) $(LDFLAGS)

$(KE_TARGET): $(KE_OBJS)

	$(LD) $(KE_OBJS) -o $(KE_TARGET) $(LDFLAGS)

#$(CONS_TARGET): $(CONS_OBJS)
#
#	$(LD) $(CONS_OBJS) -o $(CONS_TARGET) $(CONS_LDFLAGS)
#
$(MMGC_TARGET): $(MMGC_OBJS)

	$(LD) $(MMGC_OBJS) -o $(MMGC_TARGET) $(CONS_LDFLAGS)
	
bsave.o bload.o: binio.h

# everything that includes memio_driver.h (the memory map, the soft switches) is built again
# when it changes
65816.o 65816_engine.o z80.o z80_engine.o m68k.o m68k_engine.o memio_driver.o g3d.o speedreport.o serial.o: memio_driver.h
65816.o z80.o m68k.o serial.o: serial.h
memio_driver.o g3d.o: g3d.h
randvideo.o nearcolor.o kbdecho.o fastconsole.o tconsole.o nconsole.o: memio_driver.h
# the font (and the code page 437 table for the text consoles)
fastconsole.o memio_driver.o: char_rom.h
tconsole.o nconsole.o: cp437.h
65816.o 65816_engine.o: 65816_engine.h
m68k.o m68k_engine.o: m68k_engine.h
# the 68000 engine's specialized handlers: m68k_engine.c built as their generator
m68k_engine.o: m68k_inst.i
m68k_inst.i: m68k_engine.c m68k_engine.h memio_driver.h
	$(CC) -O1 -w -DM68K_GEN $(INCL) m68k_engine.c -o m68kgen
	./m68kgen > m68k_inst.i
z80.o z80_engine.o: z80_engine.h

%.o: %.c
	$(CC) $(CFLAGS) -c $<

clean:
	rm -f *.o
	rm -f m68kgen m68k_inst.i
	rm -f *~
	rm -f $(RV_TARGET)
	rm -f $(NC_TARGET)
	rm -f $(KE_TARGET)
	rm -f $(Z80_TARGET)
	rm -f $(M68K_TARGET)
#	rm -f $(CONS_TARGET)
	rm -f $(65816_TARGET)
	rm -f $(MMGC_TARGET)
	rm -f $(FASTCONS_TARGET)
	rm -f $(TCONS_TARGET)
	rm -f $(NCONS_TARGET)
	rm -f $(BSAVE_TARGET)
	rm -f $(BLOAD_TARGET)
	rm -f $(FILER_TARGET)
	rm -f $(GCONV_TARGET)
	rm -f $(SCONV_TARGET)
	rm -f test/serial/sertest
	rm -f sys68.bin sys68.lst forthhelp.bin zfstub.i zfhead.i sys816.bin syscur.i syscur.a sysgfx816.bin sysgfx816.r forth68.bin forth68.lst term68.bin term68.lst forth816.bin forth816.lbl term816.bin
	rm -rf qtconsole/build
	rm -f mouse/*.bin mouse/*.lst mouse/*.lbl
	rm -f audio/*.bin audio/*.lst audio/*.lbl audio/audiosnd.i audio/audiosnd.a
	rm -f foundry/*.bin foundry/*.lst foundry/*.lbl foundry/foundrygfx.i foundry/foundrygfx.a foundry/foundry.spr foundry/foundrysnd.bin foundry/foundrysnd.i foundry/foundrysnd.a
	rm -f abyssal/*.bin abyssal/*.lst abyssal/*.lbl abyssal/abyssalgfx.i abyssal/abyssalgfx.a abyssal/abyssal.spr abyssal/abyssalsnd.i abyssal/abyssalsnd.a
	rm -rf abyssal/__pycache__
	rm -f walk3d/*.bin walk3d/*.lst walk3d/*.lbl walk3d/walk3dgfx.i walk3d/walk3dgfx.a
	rm -f sector3d/*.bin sector3d/*.lst sector3d/*.lbl sector3d/sector3dgfx.i sector3d/sector3dgfx.a
	rm -f mesh3d/*.bin mesh3d/*.lst mesh3d/*.lbl mesh3d/mesh3dgfx.i mesh3d/mesh3dgfx.a
	rm -f vinecrown/*.bin vinecrown/*.lst vinecrown/*.lbl vinecrown/vinecommon.i vinecrown/vinecommon.a vinecrown/vinephase*.i vinecrown/vinesnd.i vinecrown/vinesnd.a
	rm -rf vinecrown/__pycache__
	rm -f warren/warren68.bin warren/warren68.lst warren/warren816.bin warren/warren816c.bin warren/warren816.lbl warren/warrengfx.i warren/warrengfx.a warren/warren.spr warren/warrensnd.bin warren/warrensnd.i warren/warrensnd.a


# the serial ports (docs/serial.md) against pseudo terminals
serialtest: test/serial/sertest.c serial.o $(MEMIO_OBJS)
	$(CC) $(CFLAGS) test/serial/sertest.c serial.o $(MEMIO_OBJS) -o test/serial/sertest $(LDFLAGS)
	test/serial/sertest

# the 65816 engine against the old one (test/e65816/README)
E65816T = test/e65816
e65816test: 65816_engine.c legacy/65816_engine.c $(E65816T)/rtest.c $(E65816T)/old_wrap.c $(E65816T)/new_wrap.c $(E65816T)/common.h
	$(CC) -O2 -w -I. -I$(E65816T) $(E65816T)/rtest.c $(E65816T)/old_wrap.c $(E65816T)/new_wrap.c -DE65816_HOOKED -o $(E65816T)/e65816test_h
	$(CC) -O2 -w -I. -I$(E65816T) $(E65816T)/rtest.c $(E65816T)/old_wrap.c $(E65816T)/new_wrap.c -o $(E65816T)/e65816test_f
	$(E65816T)/e65816test_h 20000000 1
	$(E65816T)/e65816test_f 20000000 0
	$(E65816T)/e65816test_h 20000000 1 1 64
	$(E65816T)/e65816test_f 20000000 0 1 200

# the Z80 engine against the old one (legacy/z80_engine.c): random differential test
EZ80T = test/ez80
ez80test: z80_engine.c legacy/z80_engine.c $(EZ80T)/rtest.c $(EZ80T)/old_wrap.c $(EZ80T)/new_wrap.c $(EZ80T)/common.h
	$(CC) -O2 -w -I. -I$(EZ80T) $(EZ80T)/rtest.c $(EZ80T)/old_wrap.c $(EZ80T)/new_wrap.c -DZ80_HOOKED -o $(EZ80T)/ez80test_h
	$(CC) -O2 -w -I. -I$(EZ80T) $(EZ80T)/rtest.c $(EZ80T)/old_wrap.c $(EZ80T)/new_wrap.c -o $(EZ80T)/ez80test_f
	$(EZ80T)/ez80test_h 20000000 1
	$(EZ80T)/ez80test_f 20000000 0
	$(EZ80T)/ez80test_h 20000000 1 1 64
	$(EZ80T)/ez80test_f 20000000 0 1 200

# the 68000 engine against the old one (legacy/m68k_engine.c): random differential test
EM68KT = test/em68k
em68ktest: m68k_engine.c m68k_inst.i legacy/m68k_engine.c $(EM68KT)/rtest.c $(EM68KT)/old_wrap.c $(EM68KT)/new_wrap.c $(EM68KT)/common.h
	$(CC) -O2 -w -I. -I$(EM68KT) $(EM68KT)/rtest.c $(EM68KT)/old_wrap.c $(EM68KT)/new_wrap.c -DM68K_HOOKED -o $(EM68KT)/em68ktest_h
	$(CC) -O2 -w -I. -I$(EM68KT) $(EM68KT)/rtest.c $(EM68KT)/old_wrap.c $(EM68KT)/new_wrap.c -o $(EM68KT)/em68ktest_f
	$(EM68KT)/em68ktest_h 20000000 1
	$(EM68KT)/em68ktest_f 20000000 0
	$(EM68KT)/em68ktest_h 20000000 1 1 64
	$(EM68KT)/em68ktest_f 20000000 0 1 200
