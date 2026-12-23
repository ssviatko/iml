Sound in IML BASIC: how it works
================================

This is the implementation reference for BASIC's sound keywords, on the 68000 (basic.s,
the "sound" section at the end, with its hooks in the interpreter) and the 65816
(b816snd.a in the sprite worker in bank $FE, with the file parts and the hooks in
b816sx.a in bank $FD; see docs/basic816.md, "The sprite worker"). How to use the
keywords is in the manual (BASIC_README, "Sound", which is also HELP). The hardware is
described in docs/audio.md. docs/basic-sound-proposal.md is the design as it was
proposed.

A sound is a run of 8 bit signed samples in memory, as the hardware plays them. BASIC
keeps a directory of 256 sounds; a voice is one of the hardware's 32, and VOICE writes
its registers from a sound's entry. BASIC never moves a sound while a voice may be
playing it: sounds live in the sprite area or at an address the program gave, as tile
sets and maps do (docs/basic-tiles.md, "Memory").


Where things are
----------------

The sprite area's fixed part (docs/basic-sprites.md, "Laid out from the top down") ends
with one long for the sound:

| Offset in the header | Bytes | What |
|----------------------|-------|------|
| SH_SDIR (3248)       | 4     | the sound directory's address, or 0 if no sound has been made |

SH_SIZE is 3252. Adding SH_SDIR changed the magic from "SHPT" to "SHPU", so an area set
up by an older BASIC is set up again rather than misread.

The directory is NSND (256) entries of SD_SIZE (20) bytes, 5,120 bytes, handed out in
the area (below SH_FREE, like a shape's pixels) the first time a sound is made: snddir.
Until then a program that uses no sound loses nothing. An entry, in each CPU's byte order
(big endian on the 68000, little endian on the 65816):

| Offset       | Size | What |
|--------------|------|------|
| SD_ADDR (0)  | .l   | the first sample; 0: there is no such sound |
| SD_LEN (4)   | .l   | how many samples (1-16,777,215) |
| SD_LS (8)    | .l   | the loop's first sample (from the sound's start) |
| SD_LE (12)   | .l   | the sample after the loop; 0: no loop |
| SD_RATE (16) | .w   | the rate VOICE uses when it isn't given one (1-28000) |
| SD_AREA (18) | .b   | 1: the samples are in the area (memory BASIC may reuse); 0: at an address |
| (19)         | .b   | 0 |

The loop is kept as BASIC numbers it (start inclusive, end exclusive, from the sound's
start); VOICE turns it into the hardware's registers (absolute addresses, end
inclusive).


Memory
------

**In the area.** LOADSOUND (without an address) reads the file into the free string
memory (lsroom, D_STRTOP), converts it there, then copies the samples into the area;
MAKESOUND allocates directly. sndarea gives the sound the memory its old self had if it
was in the area and is at least as long (its voices are stopped first), otherwise new
memory below SH_FREE (tplace, as a tile set without an address). Memory in the area is
only given back by SHAPECLEAR. With HIMEM below the area the floor is just past HIMEM,
and the default HIMEM ($CFFFFF) is below the default area ($DD8000-$DDFFFF), so the
area can grow down to $D00000: a long sound (SKID, 30,910 bytes, doesn't fit a 32K
area with the directory) loads without any change to HIMEM. FRE(3) is the sounds' memory, FRE(5) what's still free.

**At an address.** LOADSOUND and MAKESOUND with an address forget the old sound n first
(sndforget: its voices stop), then check the range: sprotect (as LOADSHAPES at an
address) and sndshp (not over the pixels of a sprite table loaded at an address). The
file is read straight there and converted in place, so the converted samples start at
the address. If the range runs into the bottom of the area, spfloor raises the floor
past it.

**Protected memory.** sprotect has a fourth flag bit (8) for the sounds; sndovl, called
from sprotect (unless the bit is set) and from spblock (HIMEM, LOMEM), refuses a range
that overlaps a sound at an address, recording its number in D_PMSND, so pmshow prints
"?Protected memory error (sound 3 $150000-$1503E8)". Sounds in the area are covered by
the area's own check.

**SHAPECLEAR** (spshclr, then sndshclr): sounds in the area are forgotten (their voices
stopped); sounds at an address are kept, and raise the emptied area's floor past
themselves. If any are kept, the directory moves to the top of the empty area (copied
from its end down, as the new place is at or above the old one); if none, SH_SDIR is
cleared. **SPRITEMEM address, length** forgets every sound (its sprotect check passes
15: the area, the tile set, the map and the sounds don't count). **SOUNDCLEAR** clears
every entry and stops every voice, but gives no memory back.


The statements and functions
----------------------------

The tokens are two byte ($FF, then TX_xxx): statements 70-91, functions 92-97, after
the tiles' (they made PACKVER 4; it is 5 now). SOUNDRATE (75) and VOICEREG (86) are both: the statement
table (sprstab) and the function table (sprftab) each have an entry at every code from
TX_SPRITE to TX_SNDLAST, spsn where it isn't theirs. SOUND (91) only follows ON.

| Keyword | Routine | Notes |
|---------|---------|-------|
| SOUNDS 1/0 | st_sounds | IO_SND_ON = $80 or 0 (on clears every voice's registers) |
| LOADSOUND | st_loadsound (68000); sx_sload + sl1/sl2/sl3 (65816) | file type SND ($D8) or BIN, else Bad file mode |
| SAVESOUND | st_savesound; sx_ssave + ssave | type SND, via savecommon |
| MAKESOUND | st_makesound | silence (zeros) |
| SOUNDLOOP, SOUNDRATE | st_soundloop, st_soundrate | 0 <= start < end <= length, or 0, 0 |
| SOUNDCLEAR | st_soundclear | |
| VOICE, PLAY | st_voice, st_play, sndvoice | PLAY = VOICE, then TRIGGER |
| TRIGGER, RELEASE | st_trigger, st_release | |
| VOICEOFF [v] | st_voiceoff | no argument: IO_SND_ALLNOTESOFF |
| VOICERATE/VOL/PAN/FILTER | sndset | one register, checked |
| VOICEREG v, r, value | st_voicereg | 0-3: 24 bits; 4-7: -32768 to 65535, kept as 16 bits |
| VOICEMUTE, VOICESOLO | sndbit | read, change one bit, write back |
| SOUNDVOL, SOUNDMIX | st_soundvol, st_soundmix | |
| ON SOUND GOSUB | st_onsound (68000), sx_onsound (65816) | see below |
| PLAYING(v) | fn_playing | v = -1: any voice |
| VOICEPOS(v) | fn_voicepos | register 8 (the position) minus register 0 |
| VOICEREG(v, r) | fn_voicereg | r = 0-8 |
| SOUNDLEN/SOUNDADDR/SOUNDRATE(n) | sndfn | 0 if there is no sound n |
| SOUNDAVAIL, VOICEEND | fn_soundavail, fn_voiceend | () allowed |

Setting up a voice (VOICE, PLAY, TRIGGER, RELEASE, VOICERATE..VOICEFILTER, VOICEREG) is
an Illegal function call while the sound is off (sndon); VOICEOFF, VOICEMUTE,
VOICESOLO, SOUNDVOL and SOUNDMIX work either way. sndvoice writes all eight registers: 0
the first sample, 1 the last, 2-3 the loop (both 0 without one), 4 the rate, 5 the
volume, 6 the pan, 7 the filter. Registers are written through IO_SND_REG,
IO_SND_REG_SELECT and IO_SND_REG_WRITE (sndreg) and read back through IO_SND_REG_READ
(sndrd). The 68000 reads and writes the multi-byte switches a byte at a time:
IO_SND_MASTER_VOL and IO_SND_PLAYING are at odd addresses, which it can't reach as words.


AIFF files
----------

sndconv turns the file in memory (A2, D4 bytes) into samples from A2 on. A file that
doesn't start with "FORM" is raw 8 bit unsigned samples (each XORed with $80) at 11025 a
second; one that starts with "FORM" must be "AIFF" with a COMM and an SSND chunk, or it
is an Illegal function call. Every field is read a byte at a time (rbe16, rbe32), since
chunks may start at odd addresses.

* COMM: 1-16 channels, 1 to 16,777,215 frames, 1-32 bit samples. The rate is the 80
  bit float's exponent and the top 32 bits of its mantissa, clamped to 1000-28000.
* SSND: its offset field is skipped over; every frame must be in the file.
* INST and MARK: if INST's sustain loop has a play mode other than 0, its start and end
  markers are looked up in MARK (each marker: an id, a position, a count byte and the
  name, padded so the count and name are even). The loop is kept only if start < end <=
  the frames.

The samples are packed forward from A2: the first byte of each frame, which is the high
byte of the first channel's sample (AIFF is big endian and interleaved). Packing never
overtakes the reading, so it works in place.

SAVESOUND writes FORM, AIFF, COMM (18 bytes: 1 channel, the frames, 8 bits, the rate as
an 80 bit float), then, with a loop, INST (20 bytes: middle C, notes 0-127, velocities
1-127, a forward sustain loop from marker 1 to marker 2, no release loop) and MARK (18
bytes: markers 1 and 2 at the loop's start and end, without names), then SSND (offset
and block size 0, the samples, a pad byte if their count is odd). The file is
12 + 26 + 16 + length (+1) bytes, and 54 more with a loop. Both CPUs write the same
bytes.


ON SOUND GOSUB
--------------

The hardware sets IO_SND_INT_STROBE (with the voice in IO_SND_INT_SOURCE) when a voice
whose IO_SND_INT_MASK bit is set gets to its sound's end by itself; a CPU interrupt
only follows if IO_SND_INT is set, and BASIC leaves it clear. It polls instead:

* ON SOUND GOSUB line sets D_SNDLINE and D_SNDF, and every mask bit (sndmask1); ON
  SOUND GOSUB 0 clears D_SNDF and the mask bits, and takes any waiting events (sndmask0
  writes 0 to the strobe until it stays clear).
* newstmt, after the Ctrl-Z check, calls sndpoll when D_SNDF is set. In a program line
  (not a direct command), with no handler running (D_SNDIN clear), a set strobe is
  taken (0 written to it, so the next waiting end shows), the voice goes to D_SNDV
  (VOICEEND), D_SNDIN is set, and a GOSUB frame is pushed returning to the statement
  about to run (A5), with FR_KIND = 1. Then goline.
* gosubframe clears FR_KIND for ordinary GOSUBs. RETURN from a frame with FR_KIND = 1
  clears D_SNDIN and goes to newstmt (the statement it came before), not after_stmt.

So the handler runs between two statements, events that come while it runs wait in the
hardware's queue, and a voice stopped by VOICEOFF or ALLNOTESOFF raises no event.

D_ variables: D_SNDLINE (1900, .l), D_SNDV (1904, .w), D_SNDF (1906, .b), D_SNDIN (1907,
.b), D_PMSND (2046, .w).


RUN, END, errors and the rest
-----------------------------

| When | What | Where |
|------|------|-------|
| cold start (B) | IO_SND_ON = 0; the area is set up again, so every sound is forgotten | spcold, spinit (68000); sx_cold, spinit (65816) |
| spinit (a new area) | every voice stops | spinit |
| RUN, NEW, CLEAR | every voice stops, ON SOUND off, D_SNDV = -1 | clear_all: sndclear / sx_sndclear |
| END, the program's end | every voice stops, D_SNDIN cleared | st_end, nextline: sndhalt / sx_halt |
| an error that isn't trapped, in a program line | the same | error's .show (D_ERRLINE not 0) |
| Ctrl-Z, STOP | every voice stops | do_break: sndalloff / sx_sndoff |
| MONITOR, BYE | every voice stops | st_monitor |

An error that ON ERROR GOTO traps doesn't stop anything.

PLAYING reads IO_SND_PLAYING, which the console (the sound thread of fconsole or qconsole) rewrites every
period, about 5 ms; right after PLAY it may still be 0, and right after VOICEOFF still
-1. A console without sound (tconsole, nconsole) never sets it, and no voice ever ends there.
