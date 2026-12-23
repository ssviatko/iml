The mouse, interrupts and the system ROM
=========================================

The machine has a mouse. fconsole and qconsole (the Qt console) report what the mouse
does in their window, the server
keeps the events in a queue, and a program reads them from soft switches. It can poll
them, or have an interrupt for each one.

The 68000 and the 65816 can be interrupted, and both have a system ROM at $FF0000
(sys68.s, sys816.a). The Z80 has neither: it isn't connected to the interrupt line, and
a Z80 program polls the queue. The system ROM provides:

* a chain of IRQ handlers that any program can add to;
* a fatal error screen;
* the mouse API: mouse tracking driven by interrupts, a cursor drawn with a hardware
  sprite, six ROM cursor shapes, custom cursors and a callback for every event.

Programs that use it, each in a 68000 and a 65816 version, include the mouse
demonstration, the sprite editor (docs/sprite-editor.md), the sound editor and the
tracker (audio/), and the games Foundry Fall and Abyssal Salvage. Both
BASICs use it too: MOUSE ON, ON MOUSE GOSUB, MOUSEX and the rest (BASIC_README, "The
mouse"). The screen editors (docs/editor.md; the 68000's, the 65816's and the Z80's) poll the queue
themselves instead, in text mode 9 or 10, with the cursor a purple cell. The 3D
hardware's relative mouse mode, for mouse look, is in docs/3d.md. docs/mouse-proposal.md
is the original proposal.


Contents
--------

* The mouse soft switches
* Interrupts
* The system ROM
* Calling it
* IRQ handlers
* Fatal errors
* The mouse API
* Cursors
* Using your own sprite table
* Examples
* Memory
* The mouse demonstration


The mouse soft switches
-----------------------

The soft switches are at $DFFC07-$DFFC0F on both CPUs. On the 65816 (and the Z80) they
also appear at $E007-$E00F. Two-byte values are little endian on both CPUs, as all the
soft switches are.

| Address  | Name             | Use |
|----------|------------------|-----|
| $DFFC06  | IO_MOUSE_CELL    | $80: in the text modes (8, 9, 10) the consoles show the cell under the mouse in purple, as the screen editor does. $00: not (the default). BASIC's MOUSE ON sets it. The video memory isn't changed. |
| $DFFC07  | IO_MOUSEQ_INT    | $80: an IRQ while the queue isn't empty. $00: none (the default). Write $80 or $00; read it back. |
| $DFFC08  | IO_MOUSE_EVENT_X | 2 bytes (read): where the event happened, across |
| $DFFC0A  | IO_MOUSE_EVENT_Y | 2 bytes (read): where it happened, down |
| $DFFC0C  | IO_MOUSE_BUTTON  | (read) the X Window button number: 1 left, 2 middle, 3 right, 4 and 5 the wheel. 0 for a move. |
| $DFFC0D  | IO_MOUSE_STROBE  | (read) the event: 0 none, 1 a button was pressed, 2 released, 3 the mouse moved. Write any value to take this event off the queue and show the next one. |
| $DFFC0E  | IO_MOUSEQ_SIZE   | (read) events in the queue, this one included (255 means 255 or more) |
| $DFFC0F  | IO_MOUSEQ_CLEAR  | (write any value) empty the queue |

How the queue works:

* **The current event.** IO_MOUSE_EVENT_X ... IO_MOUSE_STROBE always hold the first
  event in the queue. When the queue is empty they're all 0.
* **Size.** The queue holds up to 1024 events. When it's full, new events are dropped
  until the program takes some or clears it.
* **Writes.** The event registers can't be written: writes to them are ignored.

**Coordinates are in the current video mode's units**, worked out by the console when
the event happens:

| Modes | Units        | Range               |
|-------|--------------|---------------------|
| 0, 4  | pixels       | 0-119 across, 0-67 down |
| 1, 5  | pixels       | 0-239, 0-135        |
| 2, 6  | pixels       | 0-479, 0-271        |
| 3     | pixels       | 0-959, 0-543        |
| 8     | text cells   | column 0-39, row 0-16 |
| 9     | text cells   | column 0-79, row 0-33 |
| 10    | text cells   | column 0-159, row 0-67 |

**What fconsole and qconsole report:**

* Every button press and release.
* A move whenever the mouse enters a new pixel (or text cell).
* While a button is held, moves outside the window too, clamped to the screen's edge.
* A burst of moves comes as the last one only.
* While IO_MOUSEQ_INT is $80 (MOUSE_ON sets it), X's own pointer is hidden over the
  window, so only the program's cursor shows. It comes back when IO_MOUSEQ_INT goes
  back to $00.
* While the 3D hardware's relative mode is on (IO_MOUSE_REL, docs/3d.md), the pointer is
  grabbed and the moves go to the motion counters instead of the queue; button presses
  and releases (and the wheel) are still queued. Esc leaves relative mode.
* qconsole scales the picture to its window; a point on the bars beside it counts as the
  picture's nearest edge.

**Other consoles.** fconsole and qconsole have a mouse. With nconsole and tconsole the
queue stays empty.

**The purple cell.** While IO_MOUSE_CELL is $80, fconsole and qconsole draw the text
cell under the mouse with a purple background (and white letters where they were
purple) as they show the screen. It's drawn over whatever is in the video memory, so it
survives printing and scrolling, and the program has nothing to put back. It shows only
in the text modes, at the last place the mouse was in the window.

The console sends each event to the server as three messages on the back channel, in
this order:

1. IO_CMD_MOUSE_X ($FA00 + bits 8-11 of x; the byte is bits 0-7)
2. IO_CMD_MOUSE_Y ($FA10 + bits 8-11 of y)
3. IO_CMD_MOUSE_EVENT ($FA20 + the kind; the byte is the button)

The server puts the event in the queue when the third message arrives (mouse_message()
in memio_driver.c). It reads every waiting message from the console between batches of
instructions.

### Polling

A program that doesn't want interrupts can poll:

    68000:
    loop:   move.b  $dffc0d,d0          ; an event?
            beq.s   loop
            ...                         ; IO_MOUSE_EVENT_X/Y, IO_MOUSE_BUTTON
            move.b  d0,$dffc0d          ; next
            bra.s   loop

The 65816 is the same with `lda $dffc0d` / `sta $dffc0d`. Polling works on the Z80 too,
through $E00D.


Interrupts
----------

The machine has one interrupt line. It's up while IO_MOUSEQ_INT is $80 and the mouse
queue isn't empty, and also while a sound or tempo interrupt is waiting (docs/audio.md):
the handlers in the IRQ chain sort out which. It's a level, not an edge:

* It stays up until the program empties the queue (or turns IO_MOUSEQ_INT off).
* If the handler returns with events still in the queue, the CPU is interrupted again
  as soon as interrupts are allowed.

**68000.** The line is interrupt level 1, autovectored: vector 25, at $000064. The ROM's
vector table points the autovectors for levels 1-6 at the IRQ vector in RAM, $001038.

* The CPU takes the interrupt when the interrupt mask in SR is 0.
* At reset the mask is 7, so interrupts are off.
* MOUSE_ON sets the mask to 0, which needs supervisor mode. Programs started with G
  run in supervisor mode.
* STOP waits for the interrupt: the CPU sleeps until the line is up and the mask lets
  it in.

**65816.** In native mode the CPU takes the interrupt through the vector at $00FFEE; in
emulation mode, through $00FFFE.

* The E4 ROM points these at the IRQ vectors in RAM: $001038 (native) and $001040
  (emulation).
* The I flag in P must be clear. CLI clears it; MOUSE_ON clears it for you.
* In native mode the CPU pushes K, PC and P, then sets I, clears D and sets K to 0.
  In emulation mode it pushes PC and P, with the B flag clear.
* RTI returns from the interrupt.
* WAI stops the CPU until the line is up. With I set, it then goes on to the next
  instruction instead of taking the interrupt.

(The 65816 emulator now has RTI and the IRQ. BRK still halts it, and COP still does
nothing.)


The system ROM
--------------

sys68.bin and sys816.bin are built from sys68.s and sys816.a. The servers load them at
$FF0000; make builds them, along with the ROM cursors that cursorgen.py draws
(syscur.i, syscur.a).

The header, on both CPUs:

| Offset | What |
|--------|------|
| +0     | the calls (a jump) |
| +8     | "IMLSYSTM" |
| +16    | $FF0000, the address it was assembled for (big endian on the 68000, little on the 65816) |
| +20    | the IRQ handler |
| +28    | reset |
| +36    | (65816) the emulation mode IRQ handler |

At power on and reset (Ctrl-Alt-End), the monitor checks for the signature, then:

1. Points three vectors in RAM at the system ROM:

   | Vector | Address | Points at |
   |--------|---------|-----------|
   | SYS | $001030 | +0 |
   | IRQ | $001038 | +20 |
   | IRQ, emulation mode (65816 only) | $001040 | +36 |

   On the 68000 the vectors are JMP abs.l instructions; on the 65816, JML.
2. Calls the reset entry. Reset turns mouse interrupts off, empties the queue, removes
   every IRQ handler and makes the cursor an arrow.

Without a system ROM, the SYS vector returns error 1 for every call. The IRQ vector
turns mouse interrupts off and returns.


Calling it
----------

**68000:**

    moveq   #function,d0        ; D0.B = the function
    ...                         ; D1.W, D2.W = numbers; A0 = a pointer
    jsr     $1030
    ; D0.L = 0, Z set and carry clear when it worked
    ; D0.L = the error number and carry set when it didn't
    ; results in D1-D3 or A0; every other register is kept

**65816** (native mode, A, X and Y 16 bits wide):

    lda     #function           ; A = the function
    ldx     #...                ; X, Y = numbers; a pointer is X = bits 0-15, Y = the bank
    jsl     $001030
    ; carry clear and A = 0 when it worked
    ; carry set and A = the error number when it didn't
    ; results in X, Y and A

On the 65816:

* MOUSE_STATE and MOUSE_LASTPRESS return the buttons in A.
* X and Y are kept when they aren't results, and so are D and DB.
* P comes back as it was, except for the carry, and the I flag after MOUSE_ON.
* Interrupts are disabled while a call runs.

| No. | Function        | Takes | Returns |
|-----|-----------------|-------|---------|
| 0   | SYS_VERSION     | | the version, $0100: D1 / X |
| 1   | IRQ_ADD         | a handler: A0 / X,Y | |
| 2   | IRQ_REMOVE      | the handler: A0 / X,Y | |
| 3   | FATAL           | a message: A0 / X,Y | (doesn't return) |
| 16  | MOUSE_ON        | | |
| 17  | MOUSE_OFF       | | |
| 18  | MOUSE_SHOW      | | |
| 19  | MOUSE_HIDE      | | |
| 20  | MOUSE_SHAPE     | a ROM cursor 0-5: D1 / X | |
| 21  | MOUSE_CUSTOM    | a cursor record: A0 / X,Y | |
| 22  | MOUSE_STATE     | | x: D1 / X; y: D2 / Y; buttons held: D3 / A |
| 23  | MOUSE_LASTPRESS | | x: D1 / X; y: D2 / Y; the button: D3 / A |
| 24  | MOUSE_CALLBACK  | the callback, or 0 for none: A0 / X,Y | |
| 25  | MOUSE_SPRITE    | | the cursor's sprite: A0 / X,Y |
| 26  | MOUSE_CURSORS   | | the ROM cursor table: A0 / X,Y |

Errors:

| No. | Meaning |
|-----|---------|
| 1   | no such function, or no system ROM |
| 2   | a bad number or pointer |
| 3   | no free slot in the IRQ chain (there are 8) |
| 4   | IRQ_REMOVE: no such handler |


IRQ handlers
------------

IRQ_ADD puts a handler in the chain, which has up to 8 slots. Adding one that's already
there changes nothing. IRQ_REMOVE takes it out.

On an interrupt, the system ROM saves every register, then calls each handler in turn
until one says the interrupt was its device:

* **68000.** The handler is called with JSR, in supervisor mode, at the interrupt's
  level. It may change any register. It returns with RTS: carry clear if it dealt with
  the interrupt, carry set if it didn't.
* **65816.** The handler is called with JSL, in native mode, with A, X and Y 16 bits
  wide, and D and DB as the interrupted program had them. It may change any register.
  It returns with RTL and the carry, as on the 68000.

A handler must deal with what caused the interrupt (take the events off the mouse
queue), or the interrupt comes straight back.

**If no handler claims the interrupt, it's a fatal error:** "UNCLAIMED INTERRUPT". For
example, this happens if a program turns IO_MOUSEQ_INT on without a handler for it.

The mouse API's own handler (MOUSE_ON adds it) claims an interrupt when there's an
event in the queue.


Fatal errors
------------

FATAL (function 3) stops the machine with a message. A program can use it for its own
fatal errors; the system ROM uses it for an unclaimed interrupt. It:

1. Disables interrupts.
2. Turns off mouse interrupts, the sprites, the tile layer and the purple mouse cell,
   and sets IO_VIEWPAGE and IO_DRAWPAGE to page 0.
3. Switches to the 80 column text screen (mode 9).
4. Shows, in red and centered:

       *** FATAL ERROR ***
       the message (the first 40 characters shown)
       PRESS CTRL-ALT-END TO RESET

5. Loops forever. Ctrl-Alt-End in the console resets the machine.

The message ends with a 0 byte.


The mouse API
-------------

**MOUSE_ON** starts tracking the mouse:

* It empties the queue, adds the API's IRQ handler and shows the cursor.
* It turns mouse interrupts on and enables them in the CPU: the 68000's interrupt mask
  goes to 0, and the 65816's I flag is cleared when the call returns.
* **The cursor's sprite.** If the sprites are off, the API gives the cursor a sprite
  table of its own and turns the sprites on. If they're already on, it leaves the table
  alone; see "Using your own sprite table".

**MOUSE_OFF** stops tracking:

* It turns mouse interrupts off, empties the queue, removes the handler and hides the
  cursor.
* If the sprite table was the API's own, it turns the sprites off.
* A program should call MOUSE_OFF before it returns to the monitor.

**From then on, each event updates the API's state:**

* **Where the mouse is** (MOUSE_STATE).
* **The buttons held** (MOUSE_STATE): a bit for each, bit n-1 for button n, buttons 1-8.
* **The last press** (MOUSE_LASTPRESS): its button and where it was. The button is 0
  until the first press.
* **The cursor's sprite** moves to where the mouse is, less the cursor's hot spot.

**The callback (MOUSE_CALLBACK)** is called after each event is taken, at interrupt
time:

* **68000:** called with JSR, with D0.W = the event (1 press, 2 release, 3 move),
  D1.W = x, D2.W = y and D3.W = the button. It may change any register, and returns
  with RTS.
* **65816:** called with JSL, in native mode, 16 bit registers, with A = the event +
  256 × the button, X = x and Y = y. D and DB are the interrupted program's. It may
  change any register, and returns with RTL.

Keep the callback short. It runs with interrupts masked, while the main program is
stopped somewhere it doesn't know. Setting a flag, or putting the event in a ring for
the main loop, is the usual thing. Changing soft switches the main program is using
halfway through, such as the blitter's, isn't safe.

The coordinates are those of the video mode the event happened in. The cursor is a
sprite, so it shows only in modes 4, 5 and 6 (not in modes 0-3, mode 3's 960 x 544
included, nor in the text modes, where a program can use the purple cell instead).

**MOUSE_SHOW and MOUSE_HIDE** show and hide the cursor. The cursor is shown only while
the mouse is on.


Cursors
-------

**MOUSE_SHAPE** takes one of the ROM's cursors:

| No. | Cursor | Hot spot |
|-----|--------|----------|
| 0   | arrow  | its tip |
| 1   | I-beam | the middle |
| 2   | cross  | the middle |
| 3   | watch (an hourglass) | the middle |
| 4   | hand   | the finger's tip |
| 5   | move (four arrows) | the middle |

**MOUSE_CUSTOM** takes a cursor record of your own. The cursor sprite points at the
record's pixels, so changes to them show at once, and the record must stay where it is
while it's the cursor. A cursor record is 516 bytes:

| Offset | Size | What |
|--------|------|------|
| +0     | 1    | the hot spot's x: the pixel that is "where the mouse is" |
| +1     | 1    | the hot spot's y |
| +2     | 2    | the see-through color, $0RGB, little endian |
| +4     | 512  | 16 × 16 pixels, $0RGB, little endian, row by row |

**MOUSE_CURSORS** returns the ROM's cursor table: a count byte (6), a pad byte, then the
six cursor records. The sprite editor can load them ("ROM CURS"). The ROM cursors are
white with a black outline (the watch has yellow sand), and their see-through color is
$0F0F.


Using your own sprite table
---------------------------

The hardware shows one sprite table (docs/advanced-graphics.md). A program with sprites
of its own links the cursor's sprite into its table:

1. Set up the table and turn the sprites on **before** MOUSE_ON, so MOUSE_ON leaves the
   table alone.
2. MOUSE_SPRITE returns the address of the cursor's sprite: an 18 byte sprite in the
   system's RAM whose pixels are at a pointer (+1 bit 6).
3. Put that address in the +8 "next" field of your last sprite, and count it in the
   table's first byte. The sprites are drawn in order, so the cursor, last, is on top.

The sprite editor does this:

    ; the table: 2 sprites, the preview, then the cursor
    SPRTAB:  count 2, pad, preview sprite (its +8 = the cursor's sprite)

    68000:   moveq #25,d0 / jsr $1030          ; MOUSE_SPRITE: A0 = the cursor's sprite
             ... A0 into the preview's +8, little endian
    65816:   lda #25 / jsl $001030             ; X = its address, Y = its bank

The API changes only the cursor sprite's +1 (shown), +4/+6 (where) and +12/+14 (the
see-through color, the pixels). Don't change its +8: it's 0, the end of the list.


Examples
--------

A whole program: the mouse on, the cursor following the mouse, the last press printed
on exit. It's a cut-down mousedemo68.s. Load it at $20000 and run it with G 20000; any
key ends it.

    68000:
            org     $20000
            move.b  #6,$dffc20          ; mode 6
            moveq   #24,d0              ; MOUSE_CALLBACK
            lea     cb(pc),a0
            jsr     $1030
            moveq   #16,d0              ; MOUSE_ON
            jsr     $1030
    wait:   tst.b   $dffc00             ; a key ends it
            beq.s   wait
            move.b  d0,$dffc02
            moveq   #17,d0              ; MOUSE_OFF
            jsr     $1030
            moveq   #24,d0              ; no callback
            sub.l   a0,a0
            jsr     $1030
            move.b  #9,$dffc20
            rts
    cb:     addq.l  #1,count            ; every event: D0 event, D1 x, D2 y, D3 button
            rts
    count:  dc.l    0

    65816 (native, 16 bit A/X/Y; DB = the program's bank, as G sets it):
            lda #24                     ; MOUSE_CALLBACK: X = the address, Y = the bank
            ldx #cb
            ldy #$02
            jsl $001030
            lda #16                     ; MOUSE_ON
            jsl $001030
            ...
    cb:     inc count                   ; A = event + 256 x button, X = x, Y = y
            rtl                         ; (DB and D are the program's)

mouse/mousedemo68.s and mouse/mousedemo816.a are the full versions: the same program on
the two CPUs, line for line in what they do.


Memory
------

**Bank 0, on both CPUs:**

| Address         | What |
|-----------------|------|
| $001030-$001035 | the SYS vector |
| $001038-$00103D | the IRQ vector |
| $001040-$001045 | the 65816's emulation mode IRQ vector |
| $001048-$0010FF | the system ROM's RAM: the IRQ chain, the mouse's state, and its sprite table and sprite at $001090-$0010A3 |

Leave this area alone.

**$DFEE00-$DFEF1F:** BASIC's mouse queue, while BASIC has the mouse on: its callback puts
each event there at interrupt time (it's at a fixed place so the callback needs no
registers to find it), and MOUSEEVENT or ON MOUSE GOSUB (one event each GOSUB) takes them
out. A header (where the next event goes, where the next is taken, the wheel notches for
MOUSEB, and the 65816 callback's scratch), then 32 events of 8 bytes (a move after a move
still waiting updates that one).

**$DFF000-$DFFBFF** is reserved for more I/O: never put data there.

**$FF0000-$FF3FFF:** the system ROM (about 4.5K now; 65816.c loads at most 16K). On the 65816,
$FF4000 up holds HELP's text (b816man.bin, docs/basic816.md).

**The 65816 while a call or the mouse handler runs:**

* Its direct page is $001000.
* It runs on the caller's stack, which it uses up to about 40 bytes deep.
* A callback runs below that.

**The 68000:** the same, on the supervisor stack.


The mouse demonstration
-----------------------

The demonstration is in mouse/mousedemo68.s and mouse/mousedemo816.a; make (or
make mouse) builds both.

    68000:   ./bload -a 20000h mouse/mousedemo68.bin     then  G 20000
    65816:   ./bload -a 20000h mouse/mousedemo816.bin    then  G 020000

It needs fconsole or qconsole. (vol0 has it too: demo.68 and demo.816 in its mouse
directory.) In mode 6, the top of the screen shows:

* where the mouse is;
* the buttons held, lit L M R;
* how many events there have been;
* the last button press and where it was.

Drag with a button held to draw: the left button draws yellow, the middle magenta and
the right cyan.

| Key   | Does |
|-------|------|
| 1-6   | choose a ROM cursor |
| H     | hide or show the cursor |
| C     | clear the drawing |
| Q     | quit |

The mouse is driven by interrupts: the callback counts the event and sets a flag, and
the main loop redraws when the flag is set.
