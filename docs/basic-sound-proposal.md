Sound in BASIC: a proposal
==========================

New keywords for IML BASIC to load sampled sounds (Apple SND files, the sound editor's
format) into memory, play them on the sound hardware's 32 voices, trigger and release
them, and set everything the voice registers hold: the rate, volume, pan, filter and
loop. They go into both BASICs, the 68000's (basic.s) and the 65816's (b816*.a), with
the same syntax, behaviour and errors, and are tested on both.

Sounds are handled the way sprite tables and tile sets are. A sound loaded without an
address goes into the sprite area and BASIC keeps track of its memory. One loaded at an
address stays there and is protected until it's forgotten. So a program with a few
short effects just loads them, and one with a lot of sound lowers HIMEM and loads the
sounds above it.

**Status:** built, in both BASICs (December 2026). What was built differs from this
proposal in a few places, as decided when it was reviewed: 256 sounds, not 64 (the
directory is made in the sprite area the first time a sound is made); TRIGGER, PLAY,
RELEASE, VOICE and the VOICExxx settings are an Illegal function call while the sound is
off; END (and the program's end, an error that isn't trapped, Ctrl-Z, MONITOR) stops
every voice; ON SOUND GOSUB is in. BASIC_README's Sound section is the reference and
docs/basic-sound.md the implementation; this file is kept as the design's history.


The idea
--------

The keywords use two kinds of thing:

* **Sounds** are samples in memory, numbered 0-63. Each has an address, a length, a
  rate (samples a second) and an optional loop. A program loads them from SND files,
  makes them with POKE, or sets aside memory for them.
* **Voices** are the hardware's 32 voices, numbered 0-31 (docs/audio.md). A voice plays
  a sound at a rate, volume, pan and filter of its own. Many voices can play the same
  sound at once, at different pitches.

The hardware plays the voices by itself. TRIGGER starts a voice, and a looped sound
then repeats its loop until RELEASE lets it play out to its end. Between the two, the
program is free to do anything else. Nothing has to be fed to the hardware while it
plays.

A short example: an engine that hums while a key is held, and two effects panned left
and right.

    10 LOADSOUND "/VOL0/ENGINE.SND", 0: SOUNDLOOP 0, 2000, 6000
    20 LOADSOUND "/VOL0/ZAP.SND", 1: LOADSOUND "/VOL0/BANG.SND", 2
    30 SOUNDS 1
    40 VOICE 0, 0: VOICEVOL 0, &H8000: TRIGGER 0
    50 K$ = INKEY$
    60 IF K$ = "Z" THEN PLAY 1, 1, SOUNDRATE(1), &HFFFF, -20000
    70 IF K$ = "B" THEN PLAY 2, 2, SOUNDRATE(2), &HFFFF, 20000
    80 IF K$ = "+" THEN R = R + 500: VOICERATE 0, SOUNDRATE(0) + R
    90 IF K$ <> "Q" THEN 50
    100 RELEASE 0
    110 IF PLAYING(0) THEN 110
    120 SOUNDS 0

Line 10 loads the engine and loops samples 2000-5999 of it. Line 40 sets voice 0 up
with it and starts it: it plays its start, then goes round its loop. Lines 60-70 play
the effects on voices 1 and 2 at their own rates, one hard left and one right. "+"
raises the engine's pitch. Line 100 releases the engine, which plays on past its loop to
the end, and line 110 waits for that.


The keywords
------------

Numbers are checked as the graphics and sprite keywords check them: a value out of
range is an Illegal function call. Volumes, pans and filters use the hardware's units,
as BEEP does (docs/audio.md), so one table of numbers serves BEEP, the hardware and these
keywords.

| Value | Range | Means |
|-------|-------|-------|
| sound | 0-63 | a loaded or made sound |
| voice | 0-31 | a hardware voice (BEEP uses 31) |
| rate | 1-28000 | samples a second; over 28000 is an Illegal function call (the hardware would play it at 28000) |
| volume | 0-65535 | linear; 65535 is full |
| pan | -32768 to 32767 | -32768 left alone, 0 both sides at full, 32767 right alone |
| filter | 0-65535 | the low pass filter's cutoff in Hz; 0 is no filter |

### Sounds

**LOADSOUND path$, n [, address]**
Load an SND file as sound n. The file is ProDOS type $D8 (SND), as the sound editor and
sconvert save them, or BIN. Another type is a Bad file mode error. It reads what the
sound editor reads (docs/sound-editor.md, "Files: Apple SND"):

* an AIFF file (FORM AIFF, with COMM and SSND chunks), 8 or 16 bit, mono or stereo. A
  stereo file gives its left channel, and 16 bit samples give their high byte. The
  sound's rate is the file's (raised to 1000 if lower, lowered to 28000 if higher).
* If the AIFF file has a sustain loop (an INST chunk and its MARK chunk), the sound
  gets that loop. The sound editor doesn't write one yet, but other programs do.
* A file that doesn't start with FORM is taken as raw 8 bit unsigned samples, with 128
  as the middle, as the editor takes it. It gets the rate 11025, which SOUNDRATE can
  change.

With no address (or 0), the sound goes into the sprite area. The file is read into the
free memory above the strings first and turned into 8 bit signed mono samples there,
and then only the samples are copied into the area. So a 16 bit stereo file takes a
quarter of its size in the area.

With an address (even), the file is read there and turned into samples in place,
starting at the address. The whole file's range is checked against protected memory
before anything is read, as LOADSHAPES checks it, and the protected range is then just
the samples. This is how big sounds go outside BASIC's block:

    10 HIMEM &H13FFFF
    20 LOADSOUND "/VOL0/MUSIC.SND", 0, &H140000

If sound n already exists, it is replaced. A voice playing the old sound is stopped
first. As with shapes, the old memory in the area is reused if the new sound fits in
it; otherwise it is only given back by SHAPECLEAR.

**SAVESOUND path$, n**
Save sound n as an SND file (type $D8, aux $0000, AIFF: COMM and SSND, 8 bit mono at its
rate), the file the sound editor writes. If the sound has a loop, an INST and MARK chunk
record it, so LOADSOUND gets it back. The editor ignores the loop.

**MAKESOUND n, length [, rate [, address]]**
Make sound n: length (1-16,777,215) samples of silence at the rate (11025 if not given),
in the sprite area or at the address. The program fills it with POKE from SOUNDADDR(n):

    10 MAKESOUND 5, 64, 64 * 440
    20 FOR I = 0 TO 63: POKE SOUNDADDR(5) + I, (127 * SIN(I * 3.14159 / 32)) AND 255: NEXT
    30 SOUNDLOOP 5, 0, 64

(One cycle of a sine wave, looped. 64 samples × 440 Hz plays it at 440 Hz.)

**SOUNDLOOP n, start, end**
Sound n loops from sample start to sample end - 1 (0 <= start < end <= its length).
SOUNDLOOP n, 0, 0 takes the loop away. A voice that plays the sound plays from the
start of the sound to the loop's end. It then goes round the loop until it's released,
and then plays on to the sound's end. This is how the hardware loops (docs/audio.md,
"Loops").

**SOUNDRATE n, rate**
Set the rate sound n is played at when a voice isn't given one. It changes the sound's
own rate, not the samples (as the editor's RATE does). Voices already playing it don't
change.

**SOUNDCLEAR**
Forget every sound and stop every voice. Sounds at addresses are forgotten, not erased.
Sounds in the area are forgotten too, but their memory only comes back with SHAPECLEAR,
which empties the whole area (see "Questions to settle").

**SOUNDLEN(n)**, **SOUNDADDR(n)**, **SOUNDRATE(n)**
Sound n's length in samples, the address of its first sample, and its rate. Each is 0
if there is no sound n. A program uses them to POKE samples, play part of a sound, or
work out pitches.

### Voices

**VOICE v, n [, rate [, volume [, pan [, filter]]]]**
Set voice v up to play sound n, without starting it. It writes every register of the
voice:

* the start, the end and the loop come from the sound;
* the rate is the sound's own rate if not given;
* the volume is 65535 (full) if not given;
* the pan is 0 (the middle) if not given;
* the filter is 0 (none) if not given.

**TRIGGER v**
Start voice v (IO_SND_TRIGGER): from the sound's start, through its loop until it's
released. A voice that is already playing starts again.

**RELEASE v**
Release voice v (IO_SND_RELEASE). A looping sound plays on past its loop to its end. A
sound without a loop doesn't change.

**PLAY v, n [, rate [, volume [, pan [, filter]]]]**
VOICE and TRIGGER in one statement: the usual way to fire an effect.

**VOICEOFF [v]**
Stop voice v at once (IO_SND_OFF), or every voice if no voice is given
(IO_SND_ALLNOTESOFF).

**VOICERATE v, rate**, **VOICEVOL v, volume**, **VOICEPAN v, pan**,
**VOICEFILTER v, filter**
Change one setting of voice v, playing or not. It takes effect at once, so a program can
slide the pitch, fade the volume or sweep the filter while a sound plays:

    200 FOR V = 65535 TO 0 STEP -1024: VOICEVOL 3, V: FRAME: NEXT: VOICEOFF 3

**VOICEREG v, r, value** and **VOICEREG(v, r)**
Write or read register r (0-8) of voice v directly, for anything the keywords above
don't cover (docs/audio.md, "Registers"). Registers 0-3 are addresses, 4 is the rate,
5 the volume, 6 the pan (as an unsigned 16 bit value: $8000-$FFFF is left), 7 the
filter, and 8 where the voice is playing. Register 8 can only be read. Reading gives
the last value written, as the hardware does. Writing doesn't check that the value
makes sense, beyond the register's width.

**VOICEMUTE v, 1 / 0** and **VOICESOLO v, 1 / 0**
Mute or unmute voice v, or solo or unsolo it (IO_SND_MUTE, IO_SND_SOLO). While any
voice is soloed, only the soloed voices are heard.

**PLAYING(v)**
-1 if voice v is playing (IO_SND_PLAYING), otherwise 0. **PLAYING(-1)** is -1 if any
voice is playing.

**VOICEPOS(v)**
Where voice v is in its sound: the sample number, counting from the sound's start
(register 8 minus register 0). After a sound ends by itself, it's the sound's last
sample. A game can time things to the music with it.

### The whole sound system

**SOUNDS 1 / SOUNDS 0**
Turn the sound on (IO_SND_ON = $80) or off (every voice stops). Turning it on clears
every voice's registers, as the hardware does. The playing keywords need it on:
TRIGGER and PLAY with the sound off are an Illegal function call, not a silent nothing,
so a program that forgot SOUNDS 1 finds out. BEEP turns it on by itself, as it does
today.

**SOUNDVOL volume**
The master volume (IO_SND_MASTER_VOL), 0-65535. It's 65535 at power on.

**SOUNDMIX n**
The mix: the voices' sum is divided by 2^n, n = 0-5 (IO_SND_MIX; /4 at power on). Use 0
or 1 for one or two voices at full level, 2 for a few, 4 or 5 for many (docs/audio.md,
"Mixing").

**SOUNDAVAIL**
-1 if the console can make sound (IO_SND_AVAILABLE), otherwise 0. With tconsole and
nconsole it's 0, and the keywords still work, in silence, so a program doesn't have to
care.


Where things live
-----------------

### Sounds in the sprite area

The sprite area (docs/basic-sprites.md) already hands out memory for shapes, tile sets
and maps, downwards from its free end, with a floor, protection and the HIMEM/LOMEM
checks. Sounds use the same allocator, for three reasons:

* It already exists and is tested on both CPUs, along with its error messages
  ("?Protected memory error (the sprite area $lo-$hi)").
* The sound hardware, like the sprite hardware, needs samples that never move. BASIC's
  strings and arrays move.
* A sound at an address works exactly like a table at an address. The rule is already
  known: lower HIMEM, load above it.

The area's fixed part grows by a sound directory: 64 entries of 20 bytes, 1,280 bytes,
at the top with the rest. That leaves 28,240 bytes of the default 32K for shapes, tiles
and sounds. That's 2.5 seconds at 11025 samples a second. Short effects fit; music and
long effects go at an address, or in a bigger area (SPRITEMEM address, length).

A directory entry (BASIC's own byte order, as the shape directory is):

| Offset | Bytes | What |
|--------|-------|------|
| +0     | 4     | the first sample's address (0: no sound) |
| +4     | 4     | the length in samples |
| +8     | 4     | the loop's start, a sample number |
| +12    | 4     | the loop's end, a sample number (0: no loop) |
| +16    | 2     | the rate |
| +18    | 1     | 1 if its memory was handed out in the area (it can be reused), 0 if at an address |
| +19    | 1     | 0 (spare) |

The area's magic changes again ("SHPT" to "SHPU"), so an area set up by an older BASIC
is set up again, as it was for the tiles.

### Protection

Sounds are protected as tile sets and shapes in use are:

* LOADSHAPES, TILESET, TILEMAP, LOADMAP, SPRITEMEM, LOADSOUND and MAKESOUND at an
  address are refused if they'd write over a sound. The message names it:
  "?Protected memory error (sound 3 $140000-$15A2FF)".
* HIMEM and LOMEM refuse to take in a sound.
* Loading over a sound with LOADSOUND n (the same n) is allowed. Its voices stop first.

A voice playing memory that's about to change is stopped first: by LOADSOUND or
MAKESOUND over a sound, SOUNDCLEAR, SHAPECLEAR (if it forgets the sound) and SPRITEMEM.
BASIC finds such voices by their start register (register 0 read back). So the hardware
never plays memory BASIC has handed to something else.

### The 68000 and byte order

The samples are bytes, so nothing is swapped. The registers are written through
IO_SND_REG (4 bytes, little endian), as BEEP does, so the 68000 writes their bytes one
at a time. The directory is big endian on the 68000 and little endian on the 65816, as
the shape directory is. An SND file is the same on both.


When things happen
------------------

| Event | Voices | Sounds |
|-------|--------|--------|
| cold start (B / Z) | all off, SOUNDS 0 | all forgotten |
| RUN, NEW, CLEAR | all off (the sound stays on, with its mix and master volume) | kept |
| END, the program's end | left playing (a release tail or a last effect finishes) | kept |
| an error, Ctrl-Z | all off | kept |
| warm start (W / ZW) | as they were | kept |
| MONITOR / BYE | all off | kept |

Keeping the sounds over RUN means a program under development doesn't load them on
every run, as with shapes. Stopping the voices on an error or Ctrl-Z means a looping
sound doesn't drone on after the program has stopped.


Fitting it into BASIC
---------------------

### Tokens

The two byte tokens ($FF then a TX code) run to TILEAT, 69. The tiles showed that a TX
code may be anything but 0, 34 (a quote), 58 (a colon) and $80 up, because the byte
scanners only stop on those. So the sound keywords can take **70-95**, 26 codes:

* 21 statements: SOUNDS, LOADSOUND, SAVESOUND, MAKESOUND, SOUNDLOOP, SOUNDRATE,
  SOUNDCLEAR, VOICE, TRIGGER, RELEASE, PLAY, VOICEOFF, VOICERATE, VOICEVOL, VOICEPAN,
  VOICEFILTER, VOICEREG, VOICEMUTE, VOICESOLO, SOUNDVOL, SOUNDMIX
* 5 functions: PLAYING, VOICEPOS, SOUNDLEN, SOUNDADDR, SOUNDAVAIL. SOUNDRATE and
  VOICEREG are also functions, through the function table at their statement codes, as
  TILE is.

70-95 run through `F`-`Z` and `[ \ ] ^ _`. The scanners need checking against them on
both CPUs, as they were checked for 59-69: next statement, ELSE, ENDIF, WEND, DATA,
labels, RENUM. PACKVER becomes 4, and UNPACK takes versions 1-4.

The keywords match whole words only, so a program with a variable named exactly like
one of them would stop working. That's why the names are long and prefixed (VOICEVOL,
not VOL; VOICEPAN, not PAN). PLAY, TRIGGER and RELEASE are the only plain words among
them.

### The 68000

A "sound" section in basic.s after the tiles: the statements, the directory and voice
helpers, the AIFF reader (FORM/COMM/SSND/INST/MARK, the 80 bit rate, 16 bit and stereo
folded to 8 bit mono) and writer. The file parts reuse the tiles' path: read into free
memory at D_STRTOP (or the address), check, convert, place. SAVESOUND builds the file at
D_STRTOP and saves it through savecommon, with type $D8. About 3K of code.

### The 65816

* **The work** goes into the sprite worker (b816spr.a, bank $1E). That's where the
  area's allocator, sprotect, spblock and pmshow are, and sounds need all of them. The
  worker ends at $1EC27E, which leaves about 15.7K up to the system ROM at $1F0000. A
  65816 translation of 3K of 68000 code is about 7K. That fits, but with only about 8K
  left after it.

  If that's too tight, the HELP table (b816htab.a, now in the worker) can move to bank
  $1F, after the system ROM (sys816.bin is about 4K at $1F0000). That frees its space in
  the worker for code.
* **The file parts** stay in bank $1D (b816sx.a), next to the MLI helpers, as sx_load and
  sx_tload do: sx_sload and sx_ssave, calling new worker entries at +76 onwards (the
  arguments, then "the file has been read", then "build the file to save").
* **The manual doesn't fit.** BASIC_README is assembled into bank $1C (b816help.a), and
  bank $1C has about 1.2K left. A Sound section is about 5K. Before this can be built,
  the manual has to move:
    * to bank $1F, with the HELP table. This is the simplest option: b816gen.py writes it
      there, and b816hlp.a reads it with long addressing, as it reads the HELP table
      now.
    * or be compressed (a byte-pair or common-word scheme). That's more work, and needs
      a decoder in both BASICs.

  This is the one real obstacle, and it's worth fixing anyway: the next feature would hit
  it too.

### HELP and the manual

* BASIC_README gets a "Sound" section after Tiles, with the keywords, the units table,
  the memory notes, the table of when things happen and the examples.
* HELP gets entries grouped as the manual's: SOUNDS, LOADSOUND/SAVESOUND/SOUNDCLEAR,
  MAKESOUND/SOUNDLOOP/SOUNDRATE, VOICE/PLAY/TRIGGER/RELEASE/VOICEOFF, the VOICE settings,
  and the master settings.
* The BEEP entry notes that BEEP uses voice 31, so a program using the sound itself
  leaves it free (as docs/audio.md already says).
* docs/basic-sound.md becomes the implementation's reference, as docs/basic-sprites.md
  and docs/basic-tiles.md are for theirs.


Testing, on both CPUs
---------------------

Every test runs the same script on the 68000 and the 65816 in the scratch volume, and
the outputs, saved files and sound must match.

* **Loading:** an 8 bit mono AIFF, a 16 bit stereo AIFF, a raw file and a file with a
  sustain loop. Each loaded sound's length, rate, loop and first samples are checked by
  PEEK and against values worked out on the host.
* **Errors:** a TXT file (Bad file mode); a FORM file that isn't AIFF, an AIFF-C file and
  one with no SSND (Illegal function call); a sound too big for the area (Out of
  memory); an odd address (Illegal function call); and the ?Protected memory cases, with
  the message naming what's in the way.
* **Memory:** a sound reused in place; one replaced by a bigger one; SHAPECLEAR forgetting
  area sounds and keeping address sounds; HIMEM over a sound refused; SPRITEMEM
  forgetting them.
* **SAVESOUND:** the round trip, byte for byte. The sound editor opens the file.
* **Voices:** every register VOICE and PLAY write, read back with VOICEREG; PLAYING and
  VOICEPOS while a sound plays and after it ends; RELEASE of a looped sound ending it;
  VOICEOFF; mute and solo bits; master volume and mix.
* **What's heard:** fconsole's --sound-dump. A test plays known sounds (a sine made with
  MAKESOUND, at a rate, volume and pan) and checks the dumped stream on the host: the
  pitch, the level on each side, the loop's repeats, the release. The two CPUs' dumps
  should be the same, apart from when each sound started.
* **The voices stopped:** RUN, NEW, CLEAR, an error and Ctrl-Z stop them; END doesn't.
* **Tokens:** LIST, RENUM, PACK/UNPACK, DATA, ELSE and REM with every new keyword.
* **No regressions:** the sprite and tile tests still pass, with the area's header lower
  by the directory's 1,280 bytes. BEEP still works, alongside sounds on other voices.


Questions to settle
-------------------

1. **A separate sound area?** Sharing the sprite area keeps one allocator, one set of
   checks and one "lower HIMEM, load above it" rule. Its drawbacks:
   * 32K is small for sound;
   * SHAPECLEAR empties sounds out of it too, since it empties the whole area.

   The alternative is a SOUNDMEM address, length of its own, with its own header and
   allocator, so SOUNDCLEAR could really give memory back. That's more code (about 1K
   more on the 68000) and a second set of protection rules, for something a program can
   already get by loading at an address. The proposal is to share.
2. **64 sounds?** Enough for a game's effects and instruments. 256 (like shapes) would
   cost 5K of the area for the directory.
3. **TRIGGER with the sound off:** an error (proposed), or turn the sound on, as BEEP
   does? BEEP turns it on because it's a one-line convenience; a program with sounds
   sets its mix and volume and should say SOUNDS 1.
4. **Errors stop the voices; END doesn't.** Is that the right split? A program that ends
   with a looping sound still going leaves it playing until NEW or RUN.
5. **ON SOUND GOSUB.** The hardware can interrupt when a voice ends. BASIC could turn
   that into an event that checks between statements, as Ctrl-Z is checked: ON SOUND
   GOSUB line, with the voice in a function. It isn't in this proposal. PLAYING and
   VOICEPOS do the same job by polling, and events would be BASIC's first.
6. **Music.** These keywords play samples. Playing tunes from them (a note's rate is the
   sound's rate × 2^(semitones / 12)) is left to the program. A later proposal could add
   a music player on top: MML strings like the games' sndlib.py, played from the
   frame tick.
