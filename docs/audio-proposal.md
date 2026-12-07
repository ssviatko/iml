(Superseded: the sound was built to docs/audio.md, which also describes the implementation.)

Audio proposal
==============

This proposes a sound system for the IML machine, after the Ensoniq DOC 5503 in the Apple
IIgs: raw 8 bit samples played as they are, with the DOC's rough, gritty sound, and the
DOC's way of being programmed. A few ports reach a set of registers kept inside the
sound subsystem.

* 8 bit signed samples, played in stereo;
* up to 16 sounds (oscillators) playing at once, each with its own volume and pan;
* sample rates up to 28,000 samples a second per oscillator;
* **5 soft switches**, not 768: everything else is internal registers.

The console (fconsole, tconsole or nconsole) does the playing. It opens an ALSA device
and keeps a continuous 48 kHz, 16 bit stereo stream going. It mixes the machine's sounds
into that stream straight out of the machine's memory.


Contents
--------

* How the DOC 5503 does it
* Goals
* How it fits together
* The soft switches
* The sound registers
* Programming it
* Starting, stopping and swapping
* The mixer
* The ALSA side
* Interrupts
* The system ROM
* Building it
* What it costs
* Decisions
* Phases


How the DOC 5503 does it
------------------------

The IIgs's sound chip, the Ensoniq 5503 Digital Oscillator Chip, has 32 oscillators and
64K of its own sound RAM. The CPU never sees the DOC's registers directly. It talks to
the Sound GLU, which has four ports in the I/O space:

| IIgs address | GLU port | Use |
|--------------|----------|-----|
| $C03C | control | busy; RAM or registers; auto-increment; volume |
| $C03D | data | reads or writes the register (or RAM byte) at the address |
| $C03E | address low | which register (or RAM byte) |
| $C03F | address high | (for sound RAM) |

Behind them the DOC keeps its registers in banks, one register per oscillator in each:

| DOC registers | Each oscillator's |
|---------------|-------------------|
| $00-$1F | frequency, low byte |
| $20-$3F | frequency, high byte |
| $40-$5F | volume |
| $60-$7F | the last sample read (read only) |
| $80-$9F | wavetable pointer (where in sound RAM) |
| $A0-$BF | control: halt, mode (free run, one shot, sync, swap), interrupt enable, output channel |
| $C0-$DF | wavetable size and resolution |
| $E0 | interrupt status: which oscillator interrupted |
| $E1 | how many oscillators are enabled |

To play a sound you point an oscillator at it, set its frequency and volume, and clear
its halt bit. Ending a sound can raise an interrupt. In **swap mode**, oscillators work
in pairs: when one ends it halts and starts its partner, which is how the IIgs streams
long sounds without gaps.

This proposal takes that design and adapts it to IML:

* **Kept:** the four-port window onto internal registers, with auto-increment; the
  banks of per-oscillator registers; starting by clearing halt; free run, one shot and
  swap modes; the interrupt status register.
* **Changed:** there's no separate sound RAM. Oscillators play straight out of the
  machine's memory, from 24 bit addresses. Rates are given in samples a second rather
  than as accumulator increments. Samples are signed, so 0 is silence, not the DOC's
  "stop" byte.
* **Fewer oscillators:** there are 16 rather than 32, each with a pan rather than a
  channel select.


Goals
-----

* **Few soft switches.** Five, in a gap that's free now.
* **Simple for programs.** A sound is a block of 8 bit samples somewhere in memory. Set
  an oscillator's registers and clear its halt bit.
* **The same on every CPU.** The 68000, the 65816 and the Z80 use the same ports and
  the same registers.
* **Continuous.** The ALSA stream never stops while the console runs. Silence is
  zeros, so there are no clicks and no gaps.
* **Cheap for the CPU.** Playing costs the emulated CPU nothing. All the work is in the
  console's audio thread.


How it fits together
--------------------

    the program ──> 5 soft switches ($1BFC18-$1BFC1C)
                        │ (the server's memory driver)
                        ▼
                  the sound registers: 256 bytes inside the sound subsystem
                        │                         ▲
                        │ shared memory           │ positions, status
                        ▼                         │
    console:  audio thread ── reads the registers and the samples ── mixes 16 oscillators
                        │
                        ▼
                48 kHz, 16 bit stereo frames ──> ALSA (snd_pcm_writei)

**Where the registers live.** The 256 byte register file is in the shared memory
segment, just past the machine's 2MB (the segment grows from 2MB to 2MB + 4K). Both the
server and the console map it. The CPU can't reach it, because every CPU address is
taken modulo 2MB, so for the CPU it really is inside the sound subsystem. The CPU gets
at it only through the ports, as the IIgs gets at the DOC.

**The server's memory driver** turns port accesses into register reads and writes. It
does the few things that must happen at once when a register is written, such as
starting or stopping an oscillator. It also passes the console's "an oscillator ended"
messages on to the interrupt line.

**The console's audio thread** reads the registers and the samples each period (256
frames, 5.3 ms), mixes, and writes back each oscillator's position and status.


The soft switches
-----------------

Five bytes, in the free gap after the console's soft switches. On the 65816 and the Z80
they also appear at $E018-$E01C.

| Address | Name | Use |
|---------|------|-----|
| $1BFC18 | IO_SND_CTRL | bit 5: auto-increment (IO_SND_ADDR goes up by 1 after each access to IO_SND_DATA). Bit 7 (read): busy, always 0 here (kept for the DOC's shape). Other bits 0. |
| $1BFC19 | IO_SND_DATA | reads or writes the sound register at IO_SND_ADDR |
| $1BFC1A | IO_SND_ADDR | the sound register, $00-$FF |
| $1BFC1B | IO_SND_STATUS | (read) bit 7: a sound device is open (the sound is heard). Bit 6: an oscillator's interrupt is waiting (see Interrupts). |
| $1BFC1C | IO_SND_INT | $80: sound interrupts on (each oscillator also has its own enable bit); $00: off |

The other 763 bytes of the soft switch bank stay free.

**Auto-increment** lets a program set a run of registers with one address write and
then a byte per register. Because the registers are laid out in banks, a run is one
field for oscillators n, n+1, n+2 and so on (as on the DOC). It works well for setting
the same field on several oscillators, or for clearing everything at start-up.


The sound registers
-------------------

256 registers of 8 bits, reached through IO_SND_ADDR and IO_SND_DATA. One register per
oscillator in each bank; oscillator n's register in a bank is the bank's base + n.

| Registers | Bank | Each oscillator's |
|-----------|------|-------------------|
| $00-$0F | RATE_LO | rate in samples a second, low byte |
| $10-$1F | RATE_HI | rate, high byte (1-28000; more counts as 28000) |
| $20-$2F | VOLUME | 0-255 (255 = the samples as they are) |
| $30-$3F | PAN | 0 = all left, 128 = the middle, 255 = all right |
| $40-$4F | START_LO | the first sample's address, bits 0-7 |
| $50-$5F | START_MID | bits 8-15 |
| $60-$6F | START_HI | bits 16-23 |
| $70-$7F | LEN_LO | the number of samples (frames for stereo pairs), bits 0-7 |
| $80-$8F | LEN_MID | bits 8-15 |
| $90-$9F | LEN_HI | bits 16-23 |
| $A0-$AF | CONTROL | see below |
| $B0-$BF | LOOP_LO | free run mode: where the repeat starts, in samples from the start, bits 0-7 |
| $C0-$CF | LOOP_MID | bits 8-15 |
| $D0-$DF | LOOP_HI | bits 16-23 |
| $E0-$EF | | the global registers, below |
| $F0-$FF | | reserved |

**CONTROL** ($A0 + n):

| Bit | Name | Use |
|-----|------|-----|
| 0 | HALT | 1: stopped. Write 0 to start the oscillator; it reads 0 while it plays and goes back to 1 when it stops (as on the DOC). |
| 1-2 | MODE | 0 free run (loops), 1 one shot (plays once and halts), 2 swap (plays once, then halts and starts its partner: see below), 3 reserved |
| 3 | IE | 1: an interrupt when this oscillator stops by itself |
| 4 | STEREO | 1: the samples are stereo pairs (left, right); PAN is ignored |
| 5-7 | | reserved (0) |

**The global registers:**

| Register | Name | Use |
|----------|------|-----|
| $E0 | IRQ | (read) bit 7: 0 while an interrupt is waiting (as on the DOC), 1 when none is. Bits 0-3: the oscillator that caused it. Reading it takes that interrupt; the next waiting one (if any) shows on the next read. |
| $E1 | MASTER | master volume, 0-255 (power-on 192) |
| $E2 | PLAYING_LO | (read) bit n: oscillator n is playing (n = 0-7) |
| $E3 | PLAYING_HI | (read) the same, oscillators 8-15 |
| $E4 | STOPALL | (write any value) halt every oscillator |
| $E5 | POSSEL | which oscillator's position $E6-$E8 show |
| $E6 | POS_LO | (read) that oscillator's position, in samples from its start, bits 0-7 |
| $E7 | POS_MID | bits 8-15 |
| $E8 | POS_HI | bits 16-23 |
| $E9 | LAST | (read) the sample the POSSEL oscillator last played (like the DOC's data registers) |
| $EA-$EF | | reserved |

**When the registers take effect.**

* RATE, VOLUME and PAN can change while an oscillator plays; the next period (at most
  5.3 ms later) uses the new values. That's how a program fades a sound, pans it or
  bends its pitch.
* START, LEN, LOOP and the MODE and STEREO bits are taken when the oscillator starts.

**The samples** are 8 bit signed (two's complement): 0 is silence, −128 to 127 the
range. Unlike the DOC, a 0 sample doesn't stop the oscillator; LEN says where the sound
ends. A WAV's unsigned 8 bit samples are converted (XOR $80) when they're turned into a
sound.


Programming it
--------------

Setting registers takes two writes: the register number to IO_SND_ADDR, then the value
to IO_SND_DATA. To play a sound on oscillator 3 from the 68000:

    IO_SND_CTRL  equ $1bfc18
    IO_SND_DATA  equ $1bfc19
    IO_SND_ADDR  equ $1bfc1a

    ; snd: write D1.B to sound register D0.B
    snd:    move.b  d0,IO_SND_ADDR
            move.b  d1,IO_SND_DATA
            rts

            ; the sound: 11025 samples a second, at SND, LEN samples long
            moveq   #$00+3,d0          ; RATE_LO
            move.b  #11025&$ff,d1
            bsr     snd
            moveq   #$10+3,d0          ; RATE_HI
            move.b  #11025>>8,d1
            bsr     snd
            ...                        ; START_LO/MID/HI ($43, $53, $63), LEN ($73, $83, $93)
            move.b  #$23,d0            ; VOLUME
            move.b  #200,d1
            bsr     snd
            move.b  #$33,d0            ; PAN: left of the middle
            moveq   #64,d1
            bsr     snd
            move.b  #$a3,d0            ; CONTROL: one shot (MODE 1), HALT 0: go
            moveq   #%00000010,d1
            bsr     snd

With auto-increment, setting the same field on oscillators 0-3 is one address write
and four data writes. For example, to give oscillators 0-3 a volume of 255:

            move.b  #$20,IO_SND_CTRL   ; auto-increment on
            move.b  #$20,IO_SND_ADDR   ; VOLUME, oscillator 0
            moveq   #3,d0
    .v:     move.b  #255,IO_SND_DATA   ; oscillators 0, 1, 2, 3
            dbra    d0,.v

The system ROM's audio API (below) hides all this behind single calls.


Starting, stopping and swapping
-------------------------------

**Starting.** Writing an oscillator's CONTROL with HALT = 0 starts it. The server's memory
driver:

1. sets its position to 0;
2. adds 1 to its start count, an internal byte that the console watches (not one of
   the 256);
3. sets its PLAYING bit.

The console's audio thread notices the new count at the start of its next period. It
takes START, LEN, LOOP, MODE and STEREO, and starts mixing from sample 0. Starting an
oscillator that's already playing restarts it.

**Stopping.** Writing CONTROL with HALT = 1, or anything to STOPALL, stops it from the
next period on. A stop the program asks for raises no interrupt.

**The end of a sound,** by mode:

* **Free run (0):** at LEN, the position goes back by LEN − LOOP samples and it plays
  on. It never stops by itself.
* **One shot (1):** at LEN, it stops: HALT goes to 1, its PLAYING bit clears, and if
  IE is set, there's an interrupt.
* **Swap (2):** at LEN, it stops as a one shot does, and its partner starts at once,
  in the same output frame, so there's no gap. The partner is oscillator n XOR 1 (0
  and 1, 2 and 3, and so on).

**Streaming with swap.** This is how to play something longer than memory allows, or
generated as it goes, such as music:

1. Fill two buffers. Point oscillator 0 at one and oscillator 1 at the other, both in
   swap mode with IE set.
2. Start oscillator 0.
3. When it ends, oscillator 1 starts by itself and the interrupt says "0 ended". Refill
   buffer 0 and set oscillator 0 up again (without starting it), while 1 plays.
4. When 1 ends, 0 starts, and so on.

The swap happens inside the mixer, so it's gap-free however late the program is in
answering the interrupt, as long as it refills in time.

**Who writes what.** The registers are written by two processes, so there's a rule:

* The program (through the server) writes everything except PLAYING, POS and LAST, and
  the HALT bit only to start or stop.
* The console writes POS, LAST, PLAYING, and HALT when a sound ends (or swaps).
* A start and an end racing for the same oscillator are told apart by the start count:
  the console only ends the run it started.


The mixer
---------

For each output frame (48,000 a second) and each playing oscillator:

* **Stepping.** Each oscillator has a position in 16.16 fixed point, its whole part an
  offset from START. Each output frame adds `step = RATE × 65536 / 48000` (at most
  38,229 for 28 kHz, just over half a sample).
* **The sample: the nearest one, no interpolation.** It's the byte (or the pair) at
  START + the position's whole part, signed. Between samples the value holds, so a
  low-rate sound keeps its steps and the aliasing that comes with them. That rough,
  gritty sound is the point: it's how the DOC 5503 sounds.
* **Volume and pan.** A mono sample s gives a left value `s × VOLUME × panL[PAN]` and a
  right value `s × VOLUME × panR[PAN]`, from a straight crossfade: panL = 255 − PAN,
  panR = PAN. A stereo pair gives its left sample to the left and its right to the
  right, both times VOLUME.
* **Mixing: the average.** Two sounds mix as (sound1 + sound2) / 2. In general, each
  side's output is the sum of the playing oscillators' values divided by how many are
  playing.
  * One sound alone plays at full level; two at half each; and so on.
  * The output can never clip.
  * The level of a sound changes when another starts or stops beside it. A program
    that wants a steady level keeps the same number of oscillators going: a playing
    oscillator counts towards the average even while its samples are 0.
* **The output.** The averaged value, times MASTER, scaled to 16 bits (−32768..32767)
  for ALSA. With nothing playing, the output is 0.

**Reading memory under the CPU.** Samples are read from the shared memory while the CPU
may be changing them. A program that rewrites a sound while it plays hears what it
wrote, give or take a period, just as the video works. Nothing locks.

**Addresses** are 24 bit and wrap at 2MB, as the blitter's do, so samples can be
anywhere in RAM, or in ROM (built-in sounds: see The system ROM).


The ALSA side
-------------

Each console gets a small audio module, audio_alsa.c, shared by all three:

* `audio_start(unsigned char *mem)` opens the device and starts the thread.
* `audio_stop()` stops them.

**Opening:**

* the device "default" (override with `--audio-device NAME`, or none with
  `--no-audio`);
* SND_PCM_FORMAT_S16_LE, 2 channels, 48,000 Hz;
* a period of 256 frames and a buffer of 4 periods (21 ms).

**The thread** loops:

1. mix a period;
2. `snd_pcm_writei()`, which blocks until ALSA has room;
3. on an underrun (-EPIPE), `snd_pcm_prepare()` and carry on.

With nothing playing it still writes periods of zeros, so the stream is continuous.

**Without a device** (no sound card, a remote session, `--no-audio`), the console says
so once, leaves IO_SND_STATUS bit 7 at 0, and runs the same thread with a null sink. The
null sink sleeps a period's time instead of writing to ALSA. Oscillators then start,
advance, swap and stop at the right moments, with the same interrupts, so programs
behave the same with sound or without.

**The consoles.** fconsole, tconsole and nconsole all start audio after connecting to
the server and stop it at exit. Only one console is connected at a time, so there's only
ever one player.


Interrupts
----------

The machine has one interrupt line (docs/mouse.md). This adds a second source:

    line = (IO_MOUSEQ_INT = $80 and the mouse queue isn't empty)
        or (IO_SND_INT = $80 and an oscillator's interrupt is waiting)

How it works:

1. When an oscillator with IE set stops by itself (a one shot, or a swap), the console
   sends IO_CMD_SND_IRQ ($FA30 + the oscillator) on the back channel.
2. The server queues the oscillator's number, sets IO_SND_STATUS bit 6, and works out
   the line again.
3. A handler reads register $E0, as the IIgs reads the DOC's. Bit 7 is 0 and bits 0-3
   are the oscillator; the read takes it off the queue.
4. When the queue is empty, $E0 reads with bit 7 set, IO_SND_STATUS bit 6 clears, and
   the line drops.

The system ROM's IRQ chain takes the audio handler beside the mouse's. Each claims the
interrupt only if its own source is waiting.


The system ROM
--------------

The ports and registers are enough on their own, but the system ROM (docs/mouse.md) can
add an audio API in the same style as the mouse's, on both CPUs, from function 32:

| No. | Function | Takes | Does |
|-----|----------|-------|------|
| 32 | AUDIO_PLAY | a sound record, an oscillator (−1: the first free one), volume, pan | sets its registers and starts it; returns the oscillator |
| 33 | AUDIO_STOP | an oscillator (−1: all) | halts it |
| 34 | AUDIO_SET | an oscillator, volume, pan, rate | changes it while it plays |
| 35 | AUDIO_STREAM | a pair (0, 2, … 14), two buffers, a rate, a refill callback | streaming with swap mode |
| 36 | AUDIO_CALLBACK | a callback | called at interrupt time with the oscillator when one ends |
| 37 | AUDIO_SOUNDS | | the ROM's sound table |

A **sound record** keeps a sound and how to play it together, as a cursor record does:

| Offset | Size | What |
|--------|------|------|
| +0 | 3 | address |
| +3 | 3 | length |
| +6 | 2 | rate |
| +8 | 1 | CONTROL bits: MODE and STEREO |
| +9 | 3 | loop start |

Built-in sounds in the ROM would let BASIC and small programs make noises with no data
of their own: a click, a beep, a chime, a thud, an explosion, a fanfare. A Python script
would make them, as cursorgen.py makes the cursors.

**BASIC** (both versions, together) could get `SOUND osc, address, length, rate[,
volume[, pan]]`, `SOUND OFF` and PLAY for the ROM's sounds, once the hardware is in.


Building it
-----------

* The consoles link with `-lasound` (libasound2-dev on Debian and Ubuntu, alsa-lib on
  Arch). The Makefile checks for alsa/asoundlib.h; without it, audio_alsa.c builds only
  its null sink, and the consoles run silently.
* The shared memory segment grows by 4K for the sound registers (SHM_SIZE in
  memio_driver.h). Every program attaching to it (the servers, the consoles, bload,
  bsave) is rebuilt with the new size.
* The servers don't link ALSA; their memory driver gets the 5 soft switches.


What it costs
-------------

* **Soft switches:** 5 of the 1024.
* **Shared memory:** 4K more, for the registers and the start counts.
* **Mixing:** under 800,000 oscillator-samples a second at 16 oscillators: a table
  lookup, a multiply and an add each. That's a few percent of one host core, in the
  console's own thread.
* **The CPU:** two writes per register set. A sound with every register set is about
  14 registers, so 28 writes: a few hundred cycles, once per sound.
* **Latency:** at most a period (5.3 ms) for the thread to notice, plus ALSA's buffer
  (up to 21 ms). Under 27 ms in all.


Decisions
---------

1. **No interpolation.** The nearest sample, for the DOC 5503's rough sound.
2. **Mixing is the average** of the oscillators playing: (sound1 + sound2) / 2 for two.
3. **A soft switch says whether a sound device is open:** IO_SND_STATUS bit 7. Without
   one, sounds still run and end on time.
4. **8 bit only.** No 16 bit samples.
5. **Signed samples only.** 0 is silence.
6. **The DOC's programming model.** Five soft switches reach 256 internal registers
   through an address and a data port. There are banks of per-oscillator registers;
   starting means clearing HALT; free run, one shot and swap modes; and the interrupt
   status register at $E0.


Phases
------

1. **The ports, the registers and the mixer:**
   * the 5 soft switches in the memory driver;
   * the register file in the shared memory;
   * audio_alsa.c with the mixer and the null sink;
   * fconsole first, then tconsole and nconsole.

   Test with a little program on each CPU playing a few sounds at different rates, pans
   and volumes, in free run and one shot.
2. **Swap mode and interrupts:** IO_CMD_SND_IRQ, register $E0, IO_SND_INT and the
   second interrupt source. Test streaming with a pair of oscillators.
3. **The system ROM's audio API and built-in sounds** (both CPUs).
4. **Using it:**
   * sound in Foundry Fall and Iron Warren;
   * BASIC's SOUND and PLAY;
   * a converter that turns a WAV into raw 8 bit signed samples at a chosen rate.
