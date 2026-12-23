The sound editor
================

A mouse-driven editor for sampled sounds. It can:

* open up to four sounds at once;
* cut, copy, paste and delete;
* make sine, square, saw, triangle or noise waves at a pitch and volume;
* set a sound's loop and its root note;
* load and save Apple SND files, with the loop and the root note.

There are two versions that work the same: audio/sndedit68.s for the 68000 and
audio/sndedit816.a for the 65816. make (or make audio) builds both.

sconvert, at the end of this page, turns WAV files into SND files the editor can load.


Contents
--------

* Starting it
* The screen
* Selecting
* The buttons and keys
* Making waves
* The loop and the root note
* Files: Apple SND
* sconvert: WAV to SND
* Memory


Starting it
-----------

It needs fconsole or qconsole, for the mouse and the sound (docs/mouse.md,
docs/audio.md). Load it at $20000 and run it:

    68000:   ./bload -a 20000h audio/sndedit68.bin     then  G 20000
    65816:   ./bload -a 20000h audio/sndedit816.bin    then  G 020000

copywarez.sh puts both on vol0 as /VOL0/SOUND/SNDEDIT.68 and SNDEDIT.816; from the ROM
filer (P in the monitor), `RU /VOL0/SOUND/SNDEDIT.68` loads and runs it (docs/mli.md).

All four sounds start empty. NEW makes one, LOAD reads one from a file. Q (or the QUIT
button) leaves; it asks first, and warns if a sound hasn't been saved.


The screen
----------

From the top:

* **The tabs.** One for each of the four sounds: its number and name. A `*` means it
  has changed since it was loaded or saved. Click a tab, or press 1-4, to edit that
  sound.
* **The waveform.** The sound, 480 columns wide. Each column shows its lowest and
  highest sample, so a loud sound looks like a solid band when zoomed out. The
  selection is lit. With nothing selected, a yellow line marks the cursor. Past the
  end of the sound it's black.
* **The playing position.** While it plays, a yellow mark under the waveform shows
  where the sound is.
* **The overview.** All of the sound as one bar:
    * the part in view is lighter;
    * the selection is orange;
    * clicking it moves the view there.
* **The line about the sound:** its length in samples, its rate, how long it plays,
  the selection (start-end and its size) or the cursor, and the zoom (1:n means n
  samples a column).
* **The buttons:** three rows of eight, and LOOP and ROOT in a ninth column at the
  right.
* **The loop**, if the sound has one: a magenta line at its start and at its end, in
  the waveform and in the overview.
* **The message line.** Messages, and the questions the editor asks: file names,
  numbers, Y/N. A question starts with the last answer. Return accepts it, Escape
  cancels it and Backspace deletes.


Selecting
---------

**The left button.** Press it on the waveform and drag: the samples between where you
pressed and where you let go are selected. A click without dragging puts the cursor
there, with nothing selected.

**The right button** moves the end of the selection to where you click. Its start
stays where it was.

**ALL** (A) selects the whole sound.

| What | Uses |
|------|------|
| PLAY | the selection, or the whole sound if nothing is selected |
| CUT, COPY, DELETE, SILENCE, GENERATE | the selection |
| PASTE | puts the clipboard in place of the selection, or at the cursor |


The buttons and keys
--------------------

The keys work in upper or lower case.

| Button | Key | Does |
|--------|-----|------|
| PLAY | Space | plays the selection (or all of it); Space again stops |
| STOP | . | stops playing |
| CUT | X | copies the selection to the clipboard, then deletes it |
| COPY | C | copies the selection to the clipboard |
| PASTE | V | the clipboard in place of the selection (or at the cursor); what's pasted is selected |
| DELETE | D, Delete | deletes the selection |
| ALL | A | selects all of it |
| FIT | F | zooms out to show all of it |
| NEW | N | a new sound of silence: asks how long (ms), at the sound's rate |
| LOAD | L | loads an SND file (asks for its name) |
| SAVE | S | saves it as an SND file (asks for the name, starting with its own) |
| RATE | R | sets the sound's rate, 1000-28000 samples a second. The samples aren't changed: it plays faster or slower |
| ZOOM + | + (or =) | zooms in (half as many samples a column, down to 1) |
| ZOOM - | - | zooms out (twice as many, up to 4096) |
| SILENCE | 0 | the selection becomes silence |
| QUIT | Q | leaves (it asks first) |
| SINE ... NOISE | 5 6 7 8 9 | the wave GENERATE makes (the lit one) |
| the pitch | H | sets the pitch, in Hz (1-14000) |
| VOL | O | sets the volume, 0-100% |
| GENERATE | G | fills the selection with the wave |
| LOOP | P | the selection becomes the loop; with nothing selected, the loop goes |
| ROOT | T | sets the root note (MIDI 12-127). The button shows it, for example ROOT C-4 |

Also: 1-4 choose the sound, and the left and right arrows scroll a quarter of the view.

**The clipboard** is shared by all four sounds, so you can copy from one and paste into
another.
* It holds up to 229,376 samples.
* It remembers the rate of the sound it was copied from. Pasting into an empty sound
  gives that sound the same rate.

**Limits.** A sound holds up to 262,144 samples. That's about 12 seconds at 22050, or
24 at 11025. A paste that would make it longer is refused.


Making waves
------------

1. Select the part to fill. For a new sound, NEW then ALL.
2. Choose the wave (5-9, or its button).
3. Set the pitch (H) and the volume (O).
4. Press GENERATE (G).

The selection is replaced with the wave, starting at the start of a cycle.

| Wave | Is |
|------|----|
| SINE | a pure tone |
| SQUARE | half the cycle high, half low: hollow and buzzy |
| SAW | rising, then falling at once: bright, brassy |
| TRIANGLE | up, then down: soft, between a sine and a square |
| NOISE | random samples (the pitch doesn't matter) |

**The pitch must be under half the rate.** A higher pitch can't be represented at that
rate, and the editor refuses it. At 22050 the highest pitch is 11024 Hz.

**The volume** is a percentage of full scale: at 100%, the wave peaks at ±127.

To build a sound from parts, make silence with NEW, then generate different waves into
different parts of it. Or generate into one sound and paste the pieces into another.


The loop and the root note
--------------------------

The sound editor doesn't play these. A program that plays the sound uses them, for
example the tracker (docs/tracker.md).

**The loop** is the part a player repeats while a note is held.
* Select the part, then press LOOP (P). The message shows its start and end.
* LOOP with nothing selected removes the loop.
* Editing keeps the loop on the same samples:
    * deleting before it moves it back;
    * pasting before it moves it on;
    * deleting part of it shortens it;
    * deleting all of it removes it.

**The root note** is the note the sound plays at its own rate, as a MIDI number: 60 is
C-4, 48 is C-3, 72 is C-5. A player uses it to work out the rate for other notes.
* ROOT (T) asks for it, from 12 to 127.
* A new sound, or a file without one, gets 60 (C-4).

Both are saved in the SND file (below). Each of the four sounds has its own.


Files: Apple SND
----------------

**The format.** The editor saves and loads Apple's sampled sound files: ProDOS file type
$D8, aux type $0000, Audio IFF (AIFF). This is the format Apple's file type note gives
for $D8/$0000. The editor writes:

* a FORM AIFF file with a COMM chunk (1 channel, the frames, 8 bits, the rate as an
  80 bit IEEE number);
* a MARK chunk, only if the sound has a loop: marker 1 at the loop's start and marker 2
  at its end (the position after its last sample);
* an INST chunk: the root note, notes 0-127, velocities 1-127, and the loop as the
  sustain loop (forward, from marker 1 to marker 2; mode 0 if there's no loop);
* an SSND chunk with the 8 bit signed samples, padded to an even length.

These are the same chunks the tracker writes when it saves a sound with SAVE FILE.

**Loading.** It reads any AIFF file with 8 or 16 bit samples, mono or stereo:

* a stereo file is read as its left channel;
* 16 bit samples keep their high byte;
* the file's rate is used, raised to 1000 if it's lower;
* the root note comes from INST, and the loop from INST's sustain loop and its two MARK
  markers. A loop that doesn't fit in the sound, or is empty, is ignored.

A file that doesn't start with FORM is taken as **raw** 8 bit unsigned samples, with
128 as the middle. HyperStudio's $D8 sounds are like this, and so are other headerless
sound files. The message says so. Such a file has no rate, so the sound keeps the one
it had. Set it with RATE.

**File names.** Files are on the ProDOS volumes (vol0 ... volf; docs/mli.md). A name
without a "/" is in the prefix, which starts as the first volume; a full path is
/VOLUME/DIR/NAME. A file of up to 256K can be loaded. Saving replaces a file of the
same name. An MLI error shows as "MLI ERROR $xx": $46 means the file isn't there, and
docs/mli-asm.md lists the rest.

**Moving files to and from the host,** with filer:

    ./filer vol0 -x -s MYSOUND -d mysound.aiff          (any AIFF program can open it)
    ./filer vol0 -e -s other.aiff -d OTHER -t D8         (an AIFF file from elsewhere)


sconvert: WAV to SND
--------------------

sconvert is a command-line program on the host. make builds it. It turns a WAV file
into an SND file for the editor, or for any program that plays $D8 sounds.

    ./sconvert -i input.wav -o output.snd [-r rate] [-n] [-v volume]
    ./filer vol0 -e -s output.snd -d NAME -t D8

**What it takes:** any uncompressed WAV:

* 8, 16, 24 or 32 bit integer samples, or 32 bit float;
* any number of channels;
* any rate;
* the "extensible" WAV header too.

**What it does:**

* **Mono.** Two or more channels are mixed down to one, as their average.
* **The rate.** It resamples to -r (default 11025; 1000-65535, but IML plays at most
  28000) with a windowed sinc filter. Going down, the filter also removes what's above
  half the new rate, so high sounds don't fold back as noise.
* **8 bits.** Each sample is rounded to 8 bits signed. -n normalizes, so the loudest
  sample is at full scale. -v scales by a percentage (1-400).
* **Clipping.** Samples that end up too loud are clipped. sconvert says how many, if
  any.

It reports what it read and wrote, and warns if the result is too long for the editor
(over 256K).

| Option | Does |
|--------|------|
| -i, --input FILE | the WAV file |
| -o, --output FILE | the SND file to write |
| -r, --rate HZ | the rate, 1000-65535 (default 11025) |
| -n, --normalize | the loudest sample at full scale |
| -v, --volume PERCENT | scale it, 1-400 (default 100) |
| -q, --quiet | no report |
| -h, -?, --help | the usage |


Memory
------

| Address | What |
|---------|------|
| $020000- | the program and its variables (on the 65816: bank 2, the direct page at $00D000, a stack below $00E000) |
| $030000- | the MLI's I/O buffer (1K), then a file's header as it's written |
| $040000-$07FFFF | sound 1 |
| $080000-$0BFFFF | sound 2 |
| $0C0000-$0FFFFF | sound 3 |
| $100000-$13FFFF | sound 4 |
| $140000-$177FFF | the clipboard |

The sounds are played straight from where they are, on voice 0, with the mix at /1
(docs/audio.md).

**How it works.**

* **DMA.** Cutting, pasting and deleting move the rest of the sound with one DMA copy
  (docs/accelerators.md). It handles overlapping memory, so the editor never moves
  samples itself.
* **The multiplier and divider.** The 65816 version uses them for its arithmetic.
* **The waveform's columns** are worked out once, when the view, the zoom or the sound
  changes. Moving the selection only redraws them. A column of more than 64 samples
  looks at 64 of them, evenly spread.

The two versions are kept routine for routine the same, so a change to one goes into
the other.
