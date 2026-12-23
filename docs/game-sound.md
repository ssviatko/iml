Sound in the games
==================

Iron Warren, Foundry Fall and Abyssal Salvage have sound effects and music, and
Vinecrown has sound effects. They share one sound system on top of the sound hardware
(docs/audio.md):

* **audio/sndlib.py** makes the sounds. Each game has a script that uses it:
  warren/warrensnd.py, foundry/foundrysnd.py, abyssal/abyssalsnd.py and
  vinecrown/vinesnd.py.
* **audio/snddrv68.i** and **audio/snddrv816.a** are the driver. There is one for each
  CPU, and they are the same routine for routine. Each game includes the one for its
  CPU.

The sound plays in fconsole and qconsole. In nconsole and tconsole the games play as
before, in silence.


In the games
------------

**T** switches the sound between three modes, in turn:

1. everything on (the default);
2. effects only (the music stops, and picks up where it was when it comes back);
3. silent.

This is so in Iron Warren, Foundry Fall and Abyssal Salvage; Vinecrown's T is below
(Memory). T works on the title screens and while playing. Pause (P) and Iron Warren's
map (M) silence the music until the game goes on.

| Iron Warren | Sound |
|-------------|-------|
| the title | the title theme |
| a level | the maze's music, from the start |
| every hive destroyed | a short fanfare |
| no tanks left | the game over tune |
| firing, a shot hitting a wall, a crate cracking or breaking, a drone destroyed or coming out, a hive hit or destroyed, the tank destroyed, an extra tank | an effect each |

| Foundry Fall | Sound |
|--------------|-------|
| the title | the title theme |
| a level | one of three tunes, in turn (level 1 the first, 2 the second, 3 the third, 4 the first ...) |
| the result | a jingle: "well done" or "not enough" |
| the foundry saved | the victory fanfare |
| a Clinker out of the chute, a job given, a panel button, a rescue, a splat, lava, a bomb, a brick laid, digging, a builder out of bricks, the nuke | an effect each |

| Abyssal Salvage | Sound |
|-----------------|-------|
| the title | the title theme |
| a wave | the reef's tune in the upper waves, the deep's below |
| leaving a wave (into the hatch) | a short jingle |
| no subs left | the game over tune |
| every wave done | the ending tune |
| a dart, a pearl (higher in a quick run), a pickup, a sonar charge, a creature destroyed, an explosion (a mine, the sub lost), a jelly's sting, the hatch opening, a chest, the air alarm, an extra sub, a shrimp's dash | an effect each |

Effects are panned to where they happen on the screen. Digging is limited to one sound
every 6 frames, however many Clinkers dig.


The driver
----------

**Levels.** The games mix at /2: a game has only a few voices sounding at once. The
music's instruments are at about half the effects' volume, so the effects stand out.
Peaks reach 60-85% of full scale. The soft clipper (docs/audio.md) rounds off the
rare moments louder than that, such as bombs in Foundry Fall.

The music plays on voices 0-3, one channel each. Effects take voices 4-11 in turn, so
up to 8 overlap; a ninth cuts off the oldest. Voices 12-31 are free. BEEP in BASIC uses
voice 31.

**The 68000 (snddrv68.i).** Each routine keeps every register.

| Routine | Does |
|---------|------|
| snd_init | the sound on, the master volume full, the mix /2 (IO_SND_MIX), no mute or solo; no music |
| snd_quit | every voice off, the sound off |
| sfx_play | effect D0 (an SFX_ number), pan D1.W (-32768 left .. 32767 right) |
| mus_start | song D0 (an MUS_ number), from its start |
| mus_stop | no music |
| mus_hush | the music's notes off; the song waits where it is |
| mus_tick | the music: call it every frame |
| snd_cycle | the next sound mode (all, effects only, silent) |

**The 65816 (snddrv816.a)** has the same routines.

* Call them in native mode, with A, X and Y 16 bits wide and DB set to the game's bank,
  where the driver keeps its variables.
* Arguments go in A (the effect or song) and X (the pan).
* Each routine keeps A, X, Y and the register widths, and uses no direct page.

**Timing.** mus_tick reads IO_TICKS (60 a second) and moves the song on one tick for
each tick since the last call, up to 8 at once. So the music keeps time whatever the
game's frame rate. A game calls it from its frame wait: Foundry Fall from waitframe,
Iron Warren from its main loop and title loop. If the game stops calling it (a pause),
the song waits.


Making sounds: sndlib.py
------------------------

A game's script makes a Bank at the address where the samples load, and adds to it:

```python
b = Bank('warrensnd', 0x34000)
b.effect('fire', samples, rate=22050, vol=0xffff)
b.instrument('lead', w_square(0.25), n=32, attack=1, decay=10, sustain=0.6, loop=4, release=10, vol=0x9000)
b.song('title', ['t112 @lead o4 l8 a4>c4<b8a8e4 ...', '@bass ...', ...])
b.write('.')
```

The script writes three files:

* NAME.bin: the 8 bit signed samples;
* NAME.i: the tables for vasm (68000);
* NAME.a: the tables for acme (65816).

The tables are snd_fxtab, snd_intab and snd_songs, plus an SFX_ and MUS_ constant for
each effect and song.

### Effects

An effect is a one-shot sample at its own rate. sndlib.py has helpers to build them:

| Helper | Makes |
|--------|-------|
| sweep | a tone gliding from one frequency to another, fading |
| noise | filtered noise, the filter sliding, fading |
| tone | partials that ring and die away (bells, metal) |
| mix | parts played together |
| concat | parts one after another |

The drums are effects too.

### Instruments

An instrument is one cycle of a wave, N samples long. It's laid out as an attack, a
decay, a loop (the sustain) and a release.

* **A note** plays the instrument at its frequency × N samples a second, so the highest
  note an instrument can play is 28000 / N Hz. The tables hold each instrument's rate
  for every note. The script warns about notes above an instrument's top.
* **Choosing N.** Bass uses N = 128 (up to about A3). A lead uses 32 (up to about A5).
  Bells use 16.
* **The shape scales with the pitch.** The attack, decay and release are counted in
  cycles, so they are quicker on high notes.

### Songs

A song is up to 4 channels, written in an MML-like notation:

| Write | Means |
|-------|-------|
| t120 | the tempo: quarter notes a minute |
| o4 < > | the octave (o4: middle C to B), one down, one up |
| l8 | the length of notes written without one (1, 2, 4, 8, 16, 32); a dot adds half |
| c d+ e- f# | notes, sharp (+ or #) or flat (-), with a length: c4 e8. g2 |
| ^8 | a tie: lengthens the note before it |
| r | a rest; the note before is released |
| q6 | how much of each note sounds, in eighths (q8: legato) |
| @name | the instrument |
| %name | a drum (an effect) on this channel |
| p-64 | the pan, -128 to 127 |
| [ ... ]3 | a repeat (3 times; no number: twice) |
| \| | a bar line: nothing |

* **Looping.** A song loops unless it's made with loop=False.
* **Channel lengths.** The channels of a looping song should be the same length, or
  they drift apart. The script warns when they differ.

**How the songs are stored.** Each channel is a stream of bytes, timed in ticks:

| Bytes | Event |
|-------|-------|
| n, t | note n (0-127) for t ticks |
| $80 t | a rest |
| $81 i | the instrument |
| $83 e t | a drum |
| $84 p | the pan |
| $85 t | wait on (a long note or rest) |
| $FE | the end |
| $FF | loop |


Memory
------

* **Iron Warren:** the sounds are at $34000-$48335, after the sprite table. The 65816
  file is its program padded to $14000, then warrensnd.bin.
* **Foundry Fall:** the sounds are at $88000-$A032D, after the terrain mask. The 65816
  file is its program, the graphics at $10000, then padding to $68000 and
  foundrysnd.bin.
* **Abyssal Salvage:** the sounds are at $130000-$157FC7, after the graphics. The 65816
  file is its program padded to $10000, abyssalgfx.bin (at $30000), then padding to
  $110000 and abyssalsnd.bin.
* **Vinecrown:** the sounds are at $2B0000-$37DBCD, after the common 3D data. They are
  their own file, VINESND on the VC volume, which the game loads when it starts. In
  Vinecrown T turns the sound on and off (the driver's modes all and silent; there is no
  music), and effects are panned by their direction from where the player faces. Each
  sound from a place is heard only within its own range (docs/vinecrown.md).

The 68000 files have the sounds at the same addresses, through org (Vinecrown loads them
from the VC volume instead).
