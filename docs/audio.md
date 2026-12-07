Audio hardware for IML

The following is a proposal for an audio interface for IML, inspired by the Ensonic DOC 5503.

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

Implementation details:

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
* **sound.c / sound.h** (fconsole). These play the voices. They hold the voices'
  registers and run the 48 kHz stream in a thread of their own.
* **fastconsole.c**. It starts the sound and hands the messages to sound.c.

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
    * The interrupt line is the same one the mouse uses (68000 level 1; the 65816's
      IRQ). A handler goes in the system ROM's IRQ chain with IRQ_ADD (docs/mouse.md).
      It checks IO_SND_INT_STROBE bit 7, takes the interrupt and returns carry
      clear.
* **IO_SND_ON.** $80 stops every voice and clears the voice registers (0-7), but not
  the master volume, mute, solo or the interrupt settings. A trigger while the sound
  is off does nothing. At power on the sound is off, the master volume is $FFFF and
  IO_SND_INT_SOURCE is $FF.
* **No sound device.** If fconsole can't open ALSA, or is run with --no-sound, the
  voices still play on time, in silence. IO_SND_PLAYING, the positions and the
  interrupts behave the same, but IO_SND_AVAILABLE is $00. tconsole and nconsole have
  no sound: IO_SND_AVAILABLE stays $00, and voices never play or end.

fconsole's options
------------------

| Option | Does |
|--------|------|
| --sound-device NAME | the ALSA device (default: "default") |
| --list-sound-devices | list the ALSA output devices (the names --sound-device takes), then quit |
| --no-sound | no device: the silent clock above |
| --sound-dump FILE | also write the output to FILE: raw 48 kHz, 16 bit little endian stereo, left first. For example: `aplay -f S16_LE -r 48000 -c 2 FILE` |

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
