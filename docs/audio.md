Audio hardware for IML

The following is the specification of the audio interface for IML, inspired by the Ensoniq
DOC 5503. It was written as a proposal and is kept as written; it has been built, and "How
it was built" below says how each open point was settled. fconsole and qconsole play the
sound.

Samples are 8-bit signed, maximum of 28khz. Samples are sent to ALSA with no interpolation and no filtering.

Soft Switches

32 total voices, they are selected by the number 0-1F written to the read/write registers.

$100 - IO_SND_REG_READ - Write a value of 0-1F here to select voice and to read contents of register noted by IO_SND_REG_SELECT into IO_SND_REG
$101 - IO_SND_REG_WRITE - Write a value of 0-1F here to select voice and write contents of IO_SND_REG to IO_SND_REG_SELECT
$102 - IO_SND_REG - 4 bytes, little endian, which contain the register's data read or to be written. Read/write softswitches.
$106 - IO_SND_REG_SELECT - Register number to select
$107 - IO_SND_TRIGGER - Write a value of 0-1F here to trigger a sound and start it playing (like starting attack phase on synth keyboard)
$108 - IO_SND_RELEASE - Write a value of 0-1F here to release and allow final phase of sound to play (like releasing a key on a synth keyboard)
    Note that between writes to TRIGGER and RELEASE, sound is in the "sustain" phase where it plays and loops if applicable.
$109 - IO_SND_OFF - Write a value of 0-1F here to immediately turn a sound off

Registers: (all unusued bits in a register should be set to zero)

$00 - 24 bit address of start of sound
$01 - 24 bit address of end of sound
$02 - 24 bit address of loop point start (zero if no loop point)
$03 - 24 bit address of loop point end (zero if no loop point)
$04 - 16 bit frequency to play back at (maximum 28000)
$05 - 16 bit volume (0-FFFF) of sample
$06 - 16 bit panorama ($8000-$7FFF), negative values left, positive values right
$07 - 16 bit low pass filter frequency (0-FFFF), frequency to engage 24db/octave low pass filter
$08 - 24 bit address of where the sound is playing in memory (read only: select it and write the voice to IO_SND_REG_READ)

Master control:

$110 - IO_SND_AVAILABLE - System sets it to $80 if sound is available, $00 if not. Read-only.
$111 - IO_SND_ON - Write $80 here to turn sound feature on, $00 to turn it off. Turning it on clears all registers, Turning it off calls ALLNOTESOFF.
$112 - IO_SND_ALLNOTESOFF - Write any value here to immediately cancel all sounds.
$113 - IO_SND_MASTER_VOL - Two byte softswitch with the master volume of the entire system (0-FFFF)
$115 - IO_SND_PLAYING - 4 byte softswitch, little endian, bit positions correlate to voices, bits are 1 if sound is playing and 0 if off
$119 - IO_SND_INT - Sound interrupt enable, write $80 here to enable interrupts and $00 to disable them
$11A - IO_SND_INT_STROBE - Set to $80 if a sound interrupt happened, interrupt handler writes a $00 to clear it before re-enabling interrupts with RTI
$11B - IO_SND_INT_SOURCE - Set to $00-$1F to indicate which voice generated the interrupt; $FF if none. Reset to $FF by IO_SND_INT_STROBE.
$11C - IO_SND_INT_MASK - 4 byte softswitch, little endian, bit positions correlate to voices, bits are 1 if interrupts for a specified voice are enabled
$120 - IO_SND_MUTE - 4 bytes, bits are 1 to indicate voice is mutes
$124 - IO_SND_SOLO - 4 bytes, bits are 1 to indicate voice is soloed (like the "solo" button on a mixing console). Any 1 bits here enable solo.
$128 - IO_SND_MIX - The mix: the voices are summed and divided by 2^n, n = 0-5 (/1, /2, /4, /8, /16, /32). $02 (/4) at power on.

Implementation details (as proposed; qconsole, which came later, plays the sound too, with the
same sound.c):

Only the fast console will support audio. Audio will be an ALSA connection opened at 48khz/16 bits that streams continuously regardless of whether
sounds are playing or not. When a sound is played, it is superimposed on this stream at the correct volume/panorama position. Sound support will
run in its own thread, will be contained in it's own C/header file pair forming and API, and will be entirely the job of the console to render and produce, similar
to how video is done currently. The memio driver will send messages to the console to indicate that soft switches have been changed. All of the control
registers for the sound interface will be held by the fast console, literally by the sound support system API mentioned above.


How it was built
================

This section describes the implementation: what the spec above leaves open, and the
choices made for it.

Where things are
----------------

* **memio_driver.c** (every server). This file handles the soft switches. It keeps a
  copy of each register value written, so IO_SND_REG_READ answers at once. It passes
  each write on to the console as IO_CMD_SND_* messages, and makes the interrupts.
* **sound.c / sound.h** (fconsole and qconsole). These play the voices. They hold the
  voices' registers and run the 48 kHz stream in a thread of their own.
* **fastconsole.c**. It starts the sound and hands the messages to sound.c.
* **qtconsole/iml_link.c** does the same for qconsole.

The messages are in memio_driver.h:

| Message | Meaning |
|---------|---------|
| $FB00-$FB02 | a value's bytes |
| $FB10+r | set register r of the voice in the byte |
| $FB20 | trigger |
| $FB21 | release |
| $FB22 | off |
| $FB23 | all notes off |
| $FB24 | IO_SND_ON |
| $FB25 | the master volume |
| $FB26 | IO_SND_MIX |
| $FB28-$FB2B | IO_SND_MUTE |
| $FB2C-$FB2F | IO_SND_SOLO |
| $FB40 | back to the server: a voice ended by itself |

The console writes IO_SND_AVAILABLE, IO_SND_PLAYING and the play positions straight
into memory.

How the open points were settled
---------------------------------

* **Reading a register.** IO_SND_REG_READ gives back the last value written to the
  register, at once, so a program can read it on the next instruction. Unused bits
  are 0. Register 8 is the exception: it's read from the console, as below.
* **The play position (register 8).** The console writes each voice's position into
  IO_SND_POSITION ($180-$1DF: 3 bytes a voice, voice n at +3n). It does this after
  every period of 256 frames, about 190 times a second. IO_SND_REG_READ with register
  8 selected copies it into IO_SND_REG. The table can also be read directly, and
  writes to it are ignored.
    * While a voice plays, the position is the sample it's on.
    * When a voice ends by itself, the position stays at its end address.
    * When a voice is stopped, the position stays where it stopped.
    * A trigger sets it to the start. IO_SND_ON sets it to 0.
* **IO_SND_REG_SELECT** takes 0-8. A larger value is taken as 8. Writing register 8
  does nothing.
* **End addresses** are included: a sound plays from its start to its end, both
  samples heard.
* **Loops.** A loop end of 0 means no loop, as the spec says. A voice with a loop
  plays from its start to the loop end, then repeats from the loop start until it's
  released. After that it plays on through the loop end to its end. Release does
  nothing to a sound without a loop.
* **The rate.** The frequency is samples a second. Values over 28000 play at 28000.
  Each 48 kHz output frame takes the nearest sample, held; there is no
  interpolation.
* **Volume and pan** are linear. The pan is a balance: in the middle (0) the voice is
  at its full level on both sides. Towards the left, the right side fades out, until
  $8000 is the left side alone; $7FFF is the right side alone.
* **The filter.** 0 means no filter. Any other value is a cutoff in Hz: four one-pole
  stages, 24 dB/octave. A trigger empties the filter.
* **Mixing** adds up the voices that can be heard, then divides by 2^n
  (IO_SND_MIX).
    * Muted voices are left out. With any solo bit set, the voices that aren't
      soloed are left out too.
    * The divisor is fixed, so a voice is just as loud alone as with others playing.
      Voices starting and stopping don't "pump" the rest up and down, as they did
      when the mix was an average.
    * At full volume, a full scale sample alone in the middle comes out at full
      scale / 2^n on each side. At the default /4, four such voices together reach
      full scale.
    * Choose the divisor for the number of voices sounding at once:
        * /1 or /2 for one or two voices, at full level;
        * /4 (the default) for a few;
        * /16 or /32 for many.
    * The sum, times the master volume, goes through a **soft clipper**. Up to 70% of
      full scale it is untouched. Above that it bends smoothly (a tanh curve) towards
      full scale, so a rare pile-up of loud voices is rounded off instead of
      wrapping or clicking.
    * The 5503 also summed its voices; the average was this machine's first rule.
* **Interrupts** happen only when a voice reaches its end by itself, and only if its
  IO_SND_INT_MASK bit is set. OFF, ALLNOTESOFF and IO_SND_ON never interrupt.
    * If several voices end together, their interrupts wait in turn.
    * Writing $00 to IO_SND_INT_STROBE takes the shown interrupt. The next waiting
      one, if any, is shown at once and interrupts again.
    * The interrupt line is the same one the mouse and the serial ports use (68000
      level 1; the 65816's IRQ). A handler goes in the system ROM's IRQ chain with IRQ_ADD (docs/mouse.md).
      It checks IO_SND_INT_STROBE bit 7, takes the interrupt and returns carry
      clear.
* **IO_SND_ON.** $80 stops every voice and clears the voice registers (0-7), but not
  the master volume, mute, solo or the interrupt settings. A trigger while the sound
  is off does nothing. At power on the sound is off, the master volume is $FFFF and
  IO_SND_INT_SOURCE is $FF.
* **No sound device.** If fconsole or qconsole can't open ALSA, or is run with
  --no-sound (qconsole: or the device "none" in Preferences), the voices still play on
  time, in silence. IO_SND_PLAYING, the positions and the interrupts behave the same,
  but IO_SND_AVAILABLE is $00. tconsole and nconsole have no sound: IO_SND_AVAILABLE
  stays $00, and voices never play or end.

fconsole's options
------------------

| Option | Does |
|--------|------|
| -d, --sound-device NAME | the ALSA device (default: "default") |
| -L, --list-sound-devices | list the ALSA output devices (the names --sound-device takes), then quit |
| -n, --no-sound | no device: the silent clock above |
| -w, --sound-dump FILE | also write the output to FILE: raw 48 kHz, 16 bit little endian stereo, left first. For example: `aplay -f S16_LE -r 48000 -c 2 FILE` |

**qconsole** chooses the device in Preferences (the Sound tab, which lists the ALSA
devices and "none"), and keeps it. -d (--sound-device) NAME uses another for one run, and
-n (--no-sound) none. A change in Preferences takes effect at once.

**Choosing the speakers.** On a desktop with PipeWire or PulseAudio, `--sound-device
pipewire` (or `pulse`) plays through the desktop's sound server, to whatever output it
uses by default. That includes Bluetooth speakers. To pick one output without changing
the desktop's default:

    PULSE_SINK=<sink name> ./fconsole --sound-device pulse

The sink names come from `pactl list short sinks`. A Bluetooth speaker's name starts
with `bluez_output.` (`bluez_sink.` on older systems). The `hw:` and `plughw:` devices
go straight to a sound card, past the sound server; Bluetooth isn't one of them.

The stream is written a period at a time (256 frames, 5.3 ms) into a buffer of four
periods, so sounds start about 10-20 ms after the trigger. fconsole is built with ALSA
when libasound2-dev is installed. Without it, it builds with the silent clock only.

The sound test
--------------

audio/audiotest68.s and audio/audiotest816.a are the same mouse-driven test program
for each CPU. make builds them (make audio). audiogen.py makes their eight sounds:

* four loops: a tone, an organ, a bass and noise;
* four one-shots: a bell, a kick, a snare and a zap.

    68000:   ./bload -a 20000h audio/audiotest68.bin     then  G 20000
    65816:   ./bload -a 20000h audio/audiotest816.bin    then  G 020000

copywarez.sh also puts them on vol0 as /VOL0/SOUND/TEST.68 and TEST.816; from the ROM
filer (P in the monitor), `RU /VOL0/SOUND/TEST.68` loads and runs one (docs/mli.md). The
other audio programs below are in /VOL0/SOUND too.

Each sound has a row and plays on its own voice:

* a light while it plays (IO_SND_PLAYING);
* PLAY, REL and STOP;
* M (mute) and S (solo);
* sliders for its volume, pan, rate and filter;
* where it's playing (register 8).

Drag a slider with the left button; the right button puts it back where it started.

The top row has:

* the master volume;
* ALL OFF;
* SOUND ON/OFF;
* MIX, which goes through /1, /2 ... /32 (IO_SND_MIX) with each click; the program
  starts at /4;
* the end of sound interrupts: how many, and the last voice that ended. The program
  takes them with a handler in the IRQ chain.

Keys: 1-8 play the sounds, space stops them all and Q quits.

The sound editor
----------------

audio/sndedit68.s and audio/sndedit816.a edit sampled sounds and load and save Apple
SND files (file type $D8, AIFF). sconvert turns WAV files into SND files.
docs/sound-editor.md describes both.

The tracker
-----------

audio/tracker68.s and audio/tracker816.a are a mouse-driven music editor: 32 tracks, each
playing a sound from a palette of 256 on its own voice, run by the tempo lock below. It
saves a song and its sounds in one file and imports MOD files. docs/tracker.md describes
it. (MIDI, which docs/audio-extras-proposal.md also proposed, was left out.)

Tempo lock
----------

A clock for music: it counts pulses, quarters and measures at a set tempo and can make
an interrupt at each pulse, so a program can play a song in time without counting cycles.
It was proposed in docs/audio-extras-proposal.md. The registers are soft switches at
$140-$14B ($DFFD40-$DFFD4B), in memio_driver.c, and work under every console (the clock
doesn't need the sound):

    $140  IO_TEMPO_ENABLE       $80: interrupts on, the position zeroed, the clock running
                                (STARTSTOP is set to $80); $00: off, no interrupts
    $141  IO_TEMPO_RESET        any value: the position goes back to 0:0:0
    $142  IO_TEMPO_STARTSTOP    $80 runs, $00 stops; the position stays where it is
    $143  IO_TEMPO_PULSE_STROBE $80 when a pulse came; write $00 to clear it (and the interrupt)
    $144  IO_TEMPO_MEASURE      2 bytes, little endian, 0-65535 (wraps)
    $146  IO_TEMPO_QUARTER      0 to QPM-1
    $147  IO_TEMPO_PULSE        0 to PPQ-1
    $148  IO_TEMPO_BPM          $00-$FF for 32-287 beats a minute (the value + 32)
    $149  IO_TEMPO_PPQ          12 or 24 pulses a quarter ($0C, $18); other values ignored
    $14A  IO_TEMPO_SWING        50-75 (clamped): the 16th-note swing, 50 = straight
    $14B  IO_TEMPO_QPM          1-32 quarters a measure (clamped)

At power on: 120 BPM ($58), 24 PPQ, swing 50, 4 quarters a measure, not enabled.

* **The interrupt.** While ENABLE is $80, each pulse advances the position and sets the
  strobe; the strobe holds the interrupt line until the program writes $00 to it. It
  shares the line with the mouse, the sound and the serial ports (a level 1 interrupt on the 68000, IRQ on
  the 65816), so a program adds its handler with IRQ_ADD (docs/mouse.md): the handler
  checks the strobe, returns carry set if it's clear, and otherwise clears it and returns
  carry clear. The strobe can also be polled with interrupts masked.
* **A new position is heard first.** After ENABLE, RESET or a write to MEASURE, QUARTER
  or PULSE, the next pulse shows that position as it is (it doesn't advance first), so
  RESET, or a jump to 5:2:0, plays 0:0:0, or 5:2:0, before moving on. A write is clamped
  to the measure (QUARTER below QPM, PULSE below PPQ). Stopping and starting again
  waits a full pulse before the next one.
* **Timing.** A pulse lasts 60 / (BPM × PPQ) seconds. Swing stretches the first 16th of
  each 8th and shortens the second: its pulses last swing/50 and (100 − swing)/50 of
  that, so a quarter keeps its length (at 75 the 16ths are 3:1, triplet feel at 67).
  The clock is the host's monotonic clock, checked on the CPU's own thread after each
  batch of instructions (every 256 on the Z80). A CPU halted on STOP/WAI sleeps only
  until the next pulse, so an interrupt-driven program is on time while it waits. If
  the CPU falls more than 100 ms behind (a paused or swamped host), the clock restarts
  from now instead of catching up in a burst.
* **Tested.** With the strobe polled: 120 BPM at 24 PPQ gives 48.00 pulses a second and
  288 pulses end at 3:0:0; swing 75 makes the 16ths 3:1 and swing 60 makes them 3:2,
  at the same rate; 287 BPM at 12 PPQ gives 57.3 a second (57.4 expected).

The tempo demo
--------------

audio/tempodemo68.s and audio/tempodemo816.a, the same program for the 68000 and the
65816, loaded at $20000 (`make audio`), play an 8-measure loop in C minor (i-VI-VII-V)
from the tempo interrupt: kick, snare, hi hat and toms on voices 0-3, a lead on 4 and a
bass on 5. audio/tempogen.py makes the sounds and the song (temposnd.bin, at $30000, with
temposnd.i and temposnd.a for the two assemblers). Each step of the song (a 16th) is a
rate, a volume and a gate for each track; the handler plays a step at every 16th's
pulse and releases a voice when its gate (in pulses) runs out, so the looped lead and
bass hold their notes the right length at any tempo.

The screen (mode 6, mouse) has PLAY, STOP and RESET; the tempo (-10, -1, +1, +10); the
swing (-, +); PPQ (12/24); GO TO a measure and quarter; the position; and a grid of the
song, with the step being played marked. Clicking a track's name mutes it. Keys: space
plays or stops, R resets, - and = (or +) change the tempo, [ and ] the swing, P the PPQ,
G goes to the measure and quarter set, 1-6 mute the tracks, Q or Esc quits. STOP holds
the position; PLAY goes on from it.

To hear it: `./fconsole -e ./m68k`, then `./bload -a 20000h audio/tempodemo68.bin` and
`G 20000` (on the 65816, `./fconsole -e ./65816`, `audio/tempodemo816.bin`, `G 020000`).
On vol0 it is /VOL0/SOUND/TEMPO.68 and TEMPO.816.

The demo's sounds are also in audio/temposnd/ as SND files (KICK, SNARE, HIHAT, TOM,
LEAD, BASS), and on vol0 in /VOL0/SOUND/TEMPOSND, a first palette for the tracker
(below). Besides COMM and SSND they have an INST chunk (the
note the sound plays at its own rate, numbered as in MIDI with 60 for middle C, and the
sustain loop) and, for the looped lead and bass, a MARK chunk with the loop's two
markers; the sound editor skips chunks it doesn't know. To put one on a volume: `./filer
VOL -e -s audio/temposnd/KICK.SND -d KICK -t D8`.

BEEP
----

Both BASICs have BEEP frequency, ms [, volume [, pan]]: 1-7000 Hz for 0-30000 ms, at a
volume of 0-65535 ($B000 if it isn't given) and a pan of -32768 to 32767 (0, the
middle, if it isn't given). A value out of range is an Illegal function call. It plays
a sine on voice 31, so a program using the sound itself should leave voice 31 free. It
turns the sound on if it's off, plays one cycle from a table in the BASIC ROM over and
over, and waits; Ctrl-Z stops it. Each table holds one cycle, at 64, 32, 16, 8 or 4
samples. BEEP uses the longest one whose rate (frequency × samples) is at most 28000,
so sounds over 875 Hz are rougher.

BASIC's other sound keywords (sounds in memory and files, VOICE, PLAY and the rest) are in
BASIC_README ("Sound"); docs/basic-sound.md describes how they work.

When BEEP is what turns the sound on, it also sets the mix to /1, so a beep alone is
at its full level. Its default volume, $B000, is just under the soft clipper, so the
sine stays clean; louder ones are rounded off a little at their peaks. When the sound
is already on, BEEP leaves the mix alone: the program set it.

Suggestions
-----------

These were left as they are, but may be worth deciding:

* **An interrupt for a loop's turn.** This would let a program change samples in
  time, as the 5503's swap mode does.
* **The trigger.** It restarts a voice that's already playing. A "start only if
  idle" isn't there.
* **The filter.** It has no resonance setting.
