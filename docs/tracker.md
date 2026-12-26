The tracker
===========

A mouse-driven music editor, in the style of a tracker: a song is 32 tracks of notes,
each track playing one sampled sound. It can:

* keep a palette of 256 sounds, loaded from Apple SND files one at a time or a whole
  directory at once;
* show 8 tracks at a time (32 in all, scrolled), with the notes drawn as bars down the
  roll;
* change the tempo and the swing as the song plays, with events on the global track;
* show the roll at 1, 2, 3, 4, 6, 12 or 24 rows a quarter;
* select, cut, copy, paste and delete notes, within a track and between tracks, with
  undo and redo;
* play, pause, stop, rewind and fast forward, looping or not;
* save a song with its sounds in one file, and load it again;
* import a MOD file.

There are two versions that work the same: audio/tracker68.s for the 68000 and
audio/tracker816.a for the 65816. make (or make audio) builds both. Each version loads
the other's song files.

The tempo lock (docs/audio.md) runs the song. Its interrupt comes 24 times a quarter
(PPQ 24). On each pulse the tracker starts the notes that begin there and lets go of the
ones whose length has run out. Track n plays on voice n.


Contents
--------

* Starting it
* The screen
* Notes
* The global track: tempo and swing
* The roll: the mouse and the keys
* The buttons
* The sounds view
* Playing
* Files: songs
* Importing MOD files
* Memory


Starting it
-----------

It needs fconsole or qconsole, for the mouse and the sound (docs/mouse.md, docs/audio.md).
Load it at $20000 while the server runs, then start it from the monitor:

    ./bload -a 20000h audio/tracker68.bin       then  G 20000     (68000)
    ./bload -a 20000h audio/tracker816.bin      then  G 020000    (65816)

copywarez.sh puts both on vol0 as /SOUND/TRACKER.68 and /SOUND/TRACKER.816, next to the
tempo demo's SND files in /SOUND/TEMPOSND, which make a good first palette, and a MOD file
to import, /SOUND/STJUNG.MOD. From the ROM filer (P in the monitor), `RU
/VOL0/SOUND/TRACKER.68` loads and runs it (docs/mli.md).

It starts with an empty 16 measure song, 4 quarters a measure, at 120 beats a minute, and
an empty palette. Track n plays sound n of the palette. Ctrl-Q (or QUIT) leaves, asking
first if the song isn't saved.


The screen
----------

From the top:

* The title: the song's name, with a star when it has changed since it was saved, and
  whether there is a sound device.
* Three rows of buttons and settings:
  * the files and the editing (NEW, LOAD, SAVE, SOUNDS, UNDO, REDO, CUT, COPY, PASTE,
    DELETE, ALL, QUIT);
  * the transport (REW, PLAY, PAUSE, STOP, FF, LOOP), the position as
    measure.quarter.pulse, the octave the piano keys play and the step the cursor moves
    after a note;
  * the song: the tempo (32-287), the quarters a measure (1-32), the measures, the roll
    (rows a quarter), the swing (50-75) and the mix. The tempo and the swing are the
    song's initial ones; the global track can change them as it plays.
* The tracks' headings: the number and sound name, M (mute) and S (solo), and the
  sound's palette number. < and > scroll the tracks. Left of tracks 1-8 is the global
  track.
* The roll: 16 rows. The row positions are on the left; quarters and measures are
  lighter. Each note is a bar in its track's color, covering the rows from its start
  down to its end, labeled with its note name and volume. A note shorter than a row
  still fills its row (LEN shows its exact length). The play position is marked at the
  left.
* The note's fields: NOTE, VOL, PAN, FILT and LEN, each with - and + buttons, and END.
  With the cursor on the global track: TEMPO and SWING instead.
* The message line and a line of help.

SOUNDS switches the screen to the sounds view (see below); ROLL switches back.


Notes
-----

A note (an event) has:

| Field  | Range                  | Shown as                      |
|--------|------------------------|-------------------------------|
| NOTE   | MIDI 12-127            | C-0 to G-9 (MIDI 60 is C-4)   |
| VOL    | 0-99                   |                               |
| PAN    | -50 to 50              | L50 to R50, C in the middle   |
| FILT   | 0-99                   | 0 is open; the cutoff halves every 10 |
| LEN    | 1 pulse up             | in pulses (24 a quarter)      |
| END    | REL or CUT             |                               |

A note starts at a row and can end at any pulse, so it may last part of a row or many
rows. At its start the track's voice is triggered with the track's sound. Its rate is
the sound's rate times 2^((note - the sound's root note) / 12), at most 28000. At its
end the voice is released (REL: the sound plays on to its end, or leaves its loop) or
stopped at once (CUT).

The fields act on the selected notes, or on the note under the cursor. New notes take
their fields from the ones shown, so set VOL, PAN or LEN first and then type notes. LEN's
<< and >> change the length by a row, < and > by a pulse. In the roll, the bottom edge of
a note's bar can be dragged to change its length.


The global track: tempo and swing
---------------------------------

The global track is a track like the others, left of track 1: < from tracks 1-8 (or the
left arrow from track 1) shows it, with tracks 1-7. Its events change the whole song's
tempo and swing from their pulse on. Without any, the song plays at its TEMPO and SWING
throughout.

An event has a tempo change, a swing change, or both. The roll shows it as T150, S60 or
T150 S60, a row high, in grey.

| Field  | Range   | Off ("--")                   |
|--------|---------|------------------------------|
| TEMPO  | 32-287  | the tempo stays as it was    |
| SWING  | 50-75   | the swing stays as it was    |

With the cursor on the global track, the fields bar shows TEMPO and SWING:

* **- and +** change the field. A field that's off comes on at the song's tempo or swing;
  - below its least turns it off. An event with both fields off is gone.
* They act on the event under the cursor, or on each selected event that has the field
  (a selection's fields stay within their range and don't turn off).
* With no event under the cursor, they set the fields new events are made from.
* **Right click** a row: deletes the event there, or makes one from the fields (a tempo
  change at the song's tempo, if both fields are off). A piano key makes one too, and
  moves the cursor down by the step.

Selecting, cut, copy, paste, delete, undo and redo work on the global track as on the
others, and a selection can take it and sound tracks together. Its events paste only into
the global track: pasting a block that has them with the cursor on a sound track pastes
just the sound tracks' part; pasting at the global track puts the sound tracks' part on
tracks 1 on. ALL selects it too. The sounds view needs a sound track, so SOUNDS moves the
cursor to track 1.

**Playing.** A change takes effect from its pulse: the tracker gives it to the tempo lock
on the pulse before, so the tempo lock times that pulse with it. Starting, moving the
position (REW, FF, a click on a row's position) and looping back to the start set the
tempo and swing to what they are at the new position: the song's, then every change
before it.


The roll: the mouse and the keys
--------------------------------

The mouse:

* **Click** a row to move the cursor there. **Drag** to select a block of rows and
  tracks; the roll scrolls when you drag past its edge.
* **Drag** the bottom edge of a bar to change the note's length.
* **Right click** on a row: deletes the note there, or makes a new one.
* The **wheel** scrolls the roll.
* Click a track's name to choose its sound (the sounds view opens); click M or S to mute
  or solo it.
* Click a row's position on the left to move the play position there.

The keys (Ctrl keys work in upper or lower case):

| Key                       | Does                                              |
|---------------------------|---------------------------------------------------|
| Z S X D C V G B H N J M , L . ; / | the piano, an octave and a bit from C     |
| Q 2 W 3 E R 5 T 6 Y 7 U I 9 O 0 P | the piano, an octave up                   |
| [ and ]                   | the octave down and up                            |
| - and = (or +)            | the step down and up                              |
| arrows                    | move the cursor (Shift: select as it moves)       |
| Page Up, Page Down        | move 16 rows                                      |
| Tab                       | the next track                                    |
| < and >                   | scroll the tracks (left of track 1: the global track) |
| Delete, Backspace         | delete the selected notes, or the cursor's        |
| Return                    | play from the cursor                              |
| space                     | play or pause                                     |
| Escape                    | drop the selection; else stop                     |
| Ctrl-X, Ctrl-C, Ctrl-V    | cut, copy, paste                                  |
| Ctrl-Z, Ctrl-Y            | undo, redo                                        |
| Ctrl-A                    | select everything                                 |
| Ctrl-N, Ctrl-O, Ctrl-S    | new, load, save                                   |
| Ctrl-P                    | the sounds view, and back                         |
| Ctrl-L                    | loop on or off                                    |
| Ctrl-Q                    | quit                                              |

A piano key puts a note at the cursor on the cursor's track, plays it, and moves the
cursor down by the step. (The consoles send Tab as Ctrl-U, which is the next track too.
tconsole has no key map, so there Backspace, Page Up/Down and Insert can't be told from
Ctrl-H, Ctrl-R, Ctrl-C and Ctrl-V; fconsole and qconsole tell them apart.)

Paste puts the clipboard at the cursor, as much of it as fits, and selects it. Every edit
can be undone, as far back as memory allows (see Memory).


The buttons
-----------

| Button   | Does                                                          |
|----------|---------------------------------------------------------------|
| NEW      | an empty song (the palette stays)                             |
| LOAD     | a song file, or a MOD file to import                          |
| SAVE     | the song, with its sounds, as a song file                     |
| SOUNDS   | the sounds view (ROLL: back to the roll)                      |
| UNDO, REDO, CUT, COPY, PASTE, DELETE, ALL | as the keys               |
| QUIT     | leave                                                         |
| REW, FF  | a measure back or on                                          |
| PLAY     | play from the position                                        |
| PAUSE    | stop there (again: go on)                                     |
| STOP     | stop, back to the start                                       |
| LOOP     | at the song's end, go back to the start (lit when on)         |

The - and + buttons repeat when held. Changing the roll keeps the cursor at the same
pulse. Changing the measures or the quarters a measure keeps the notes: a shorter song
hides the notes past its end, and a longer one shows them again (until their memory is
needed).


The sounds view
---------------

SOUNDS (or Ctrl-P) shows the palette, 16 sounds a page: number, name, rate, root note,
length, loop and the tracks that play it. The heading shows the free memory and which
sound the cursor's track plays.

* Click a sound (or use the up and down arrows) to choose it and hear it. The piano keys
  play it at their notes.
* ASSIGN (or Return) makes it the cursor's track's sound.
* LOAD FILE reads an SND file into the chosen place (or the next free one); LOAD DIR
  reads every SND file in a directory, filling the free places from the chosen one on.
* ROOT - and ROOT + change its root note; RATE asks for its rate at the root note
  (1000-28000).
* SAVE FILE writes the chosen sound by itself as an SND file, with its root note and
  loop, so a sound from a MOD file (or one whose root or rate you changed) can be kept
  and loaded on its own. The file name offered is made from the sound's name: its
  letters, digits and dots, starting with a letter, with .SND added.
* CLEAR (or Delete) empties the place; its memory is taken back.
* < and > turn the page. Escape goes back to the roll.

The SND files are Apple's Audio IFF, 8 or 16 bit, mono or stereo (the sound editor writes
them with a root note and a loop, which you set there with ROOT and LOOP; docs/sound-editor.md); the tracker keeps 8 bit mono samples. It also reads their
INST chunk (the root note, and the sustain loop between two of the MARK chunk's markers);
without one the root is C-4 and there is no loop.


Playing
-------

PLAY starts the tempo lock from the position; the roll follows the play position. The
tempo, swing and quarters a measure go to the tempo lock as they change, so they can be
changed while the song plays. The global track's events change the tempo and swing as
the song reaches them (see The global track). M and S mute and solo tracks through IO_SND_MUTE and
IO_SND_SOLO.

The mix is the sound's IO_SND_MIX: how much the 32 voices are scaled down when they're
added together. Lower is louder, and may clip when many notes play at once.


Files: songs
------------

A song file holds everything the song needs, its samples too, as a MOD file does. It is
file type $D5, aux type $0000. LOAD knows it by its first 8 bytes. Its numbers are big
endian, the same from both CPUs:

| Offset | Size | Holds                                                               |
|--------|------|---------------------------------------------------------------------|
| 0      | 8    | "IMLTRAK1"                                                          |
| 8      | 18   | words: tempo, quarters a measure, swing, measures, roll (0-6), loop, step, octave, mix |
| 26     | 6    | 0                                                                   |
| 32     | 32   | each track's sound (a palette number)                               |
| 64     | 8    | longs: the tracks muted, the tracks soloed (bit n: track n)         |
| 72     | 2    | the number of sounds                                                |
| 74     | 6    | 0                                                                   |
| 80     |      | each sound: a 40 byte header, then its samples (8 bit signed), padded to an even length |
|        | 4    | the number of notes                                                 |
|        |      | each note: 10 bytes                                                 |
|        | 4    | the number of global events                                         |
|        |      | each global event: 6 bytes                                          |

A sound's header: its palette number (word), root note (word), rate (word), 0 (word),
length, loop start, loop end (longs; a loop end of 0 is no loop; the loop end is its
last sample), and its name (16 bytes, ending with 0).

A note: its track (byte), note (byte), pulse (word), volume (byte), pan (signed byte),
filter (byte), flags (byte: bit 0 CUT), length (word).

A global event: its pulse (word), flags (byte: bit 0 a tempo change, bit 1 a swing
change), swing (byte), tempo (word). Files from before the global track end after the
notes; they load with no global events.

**Every loaded sound is saved**, not only the ones the tracks play, so the palette comes
back as it was. When 8 or more of the loaded sounds are played by no track, SAVE says how
many there are and how much they add, and asks before saving. Clear the ones you don't
want in the sounds view first if the file should be smaller.


Importing MOD files
-------------------

LOAD also reads MOD files and turns them into songs, to be edited and saved as song
files. It reads 31 sample MODs, by the tag at offset 1080: M.K., M!K!, FLT4, 4CHN, 6CHN,
8CHN, FLT8, OKTA, CD81, nCHN or nnCH (up to 32 channels). It also reads old 15 sample MODs
that have no tag, when their sizes add up.

* **The sounds.** Each sample becomes palette sound 0-30, with its name (or SAMPLE nn),
  its loop and its finetune. Its rate plays it at its Amiga pitch at C-4, its root note.
  A sample whose highest note would play above 28000 Hz is halved (every other sample,
  half the rate).
* **The notes.** The order table is played through, pattern after pattern, following
  breaks (Dxx) and jumps (Bxx); a jump back ends the song. Each row becomes a 16th (6
  pulses), so every measure of the song is written out in the roll, the repeats too.
  Notes on one channel with one sample go to one track. When there are more such pairs
  than the 32 tracks, each sample used gets a track first, then the busiest pairs get
  the rest; the other notes go to their sample's track. A note lasts until the channel's
  next note (or C00, or ECx), and ends there with CUT. Its volume is the sample's, or
  the note's Cxx. Its pan is the Amiga's: channels 1 and 4 left, 2 and 3 right.
* **The tempo.** The import follows the speed (F01-F1F) and the BPM (F20-FFF) through
  the song, starting at speed 6 and 125 BPM, on any row of any pattern:
    * a row's tempo, in quarters a minute, is BPM x 6 / speed, since a quarter is 4
      rows (speed 6 at 125 BPM is 125), kept within 32-287;
    * the first row's tempo is the song's TEMPO;
    * each time a row's tempo differs from the one before, a tempo change goes on the
      global track at that row.

  So a MOD that changes speed, for a slow intro or a shuffle, plays with its changes. Other
  effects are left out.
* **The length.** The song is as many whole 4 quarter measures as the notes need. It is
  cut short if it would be longer than memory allows, or 32760 pulses (1365 quarters).

The message line says how many tracks and notes were made, and whether any were left
out.


Memory
------

The song and the sounds share all the memory from $40000 to $CFFFFF (12.8 MB):

* the global track's cells are at $40000-$7FFFF: 8 bytes a pulse, for the most pulses a
  song can have;
* the roll's cells grow up from $80000: 256 bytes a pulse (8 bytes for each of the 32
  tracks), as many pulses as the song has;
* the sounds' samples grow down from $CFFFFF;
* between them, the undo history grows up from the roll, and the clipboard sits in the
  middle of what is free.

A longer song or more sounds take the free memory. When they need it, the undo history
and then the clipboard are let go, and so are the notes hidden past the end of a song
that was made shorter. The sounds view shows how much is free. A song can have up to
32760 pulses (1365 quarters: 341 measures of 4) when memory allows.

A song or MOD file being loaded is read whole into the top of memory, and its samples are
used where they are, then packed together. A sound being loaded is read just below the
others.

The program itself is at $20000. $30000-$3FFFF holds the MLI's I/O buffer, a file
buffer, the palette (256 entries of 64 bytes, at $32000) and a buffer for reading
directories.

The two versions are kept routine for routine the same, so a change to one goes into the
other.
