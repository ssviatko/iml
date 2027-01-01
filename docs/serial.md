Serial ports
============

IML has up to 4 serial ports, each a Linux tty: a USB adapter (/dev/ttyUSB0, /dev/ttyACM0),
a real port (/dev/ttyS0) or a pseudo terminal. This is how they work and how to use them.
The design is docs/serial-proposal.md.


Choosing the devices
--------------------

The console says which device goes with which port; the server (m68k, 65816, z80) opens
it. A program in the machine can't choose a device.

* **Every console:** `-S DEVICE` (or `--serial`), up to 4 times. The first is port 0.

      ./fconsole -e ./m68k -S /dev/ttyUSB0 -S /dev/ttyACM0

* **qconsole** also has Edit > Preferences > Serial: a device for each port, saved, and
  taking effect at once. `-S` overrides it for that run.

If TE says "The port isn't open", choose a device in Preferences (qconsole) or start the
console with -S. TE doesn't need restarting: it uses the port as soon as it opens. If the
port still doesn't open, the reason (no such device, no permission) is on the server's
standard error.

-S only opens the device. The speed and format are set by the program (the defaults are
9600, 8N1, no flow control).

**Permissions.** You need read and write access to the device. On Debian that's the
`dialout` group (Arch: `uucp`): `sudo usermod -aG dialout $USER`, then log in again.

**Trying it without hardware.** `socat` makes a pair of pseudo terminals:

    socat -d -d pty,raw,echo=0 pty,raw,echo=0

Give one to -S and open the other with any program (`minicom -D /dev/pts/5`).


The terminal: TE
----------------

A terminal is in ROM on all three machines. In the monitor:

    TE          the first open port
    TE n        port n (0-3)

(`TE` followed by anything else is the T command, move memory, on the 68000 and the Z80.)

Its commands are Ctrl-A, then a letter, as in minicom:

| Key | What |
|-----|------|
| Z | help, and the port's settings; then a command's letter goes on to it (Ctrl-A Z P: the speed) |
| O | port and flow control (RTS/CTS, XON/XOFF) |
| P | speed, parity, data and stop bits |
| T | terminal settings: emulation, what Backspace sends, lines, wrap, echo, CR/LF |
| C | clear the screen |
| E | local echo on/off |
| W | line wrap on/off |
| A | add a line feed to each CR received |
| U | add a carriage return to each LF received |
| F | send a break |
| H | hang up: drop DTR for half a second |
| L | capture what arrives to a file, on/off (default CAPTURE.TXT) |
| S | send files: ZMODEM, YMODEM, XMODEM, Kermit or ASCII (below) |
| R | receive files, the same protocols |
| X | leave, hanging up |
| Q | leave, without hanging up |
| Ctrl-A | send a Ctrl-A |

The help, the menus and the questions are yellow boxes on blue over the terminal's screen,
as minicom's are; the screen comes back as it was when they close. In a menu, a letter
changes its item at once; Enter or Esc leaves.

The port's speed and format stay as set after you leave; the terminal settings start
fresh each time (TTY, 24 lines).

Files are on the IML's volumes (paths as in the filer; the prefix applies).

### File transfers

(The 68000 terminal has these so far; the 65816 and Z80 ones are still to come, and there
Ctrl-A S sends a file as ASCII.)

Ctrl-A S and Ctrl-A R first ask for the protocol, as minicom does:

| Key | Protocol |
|-----|----------|
| Z | ZMODEM: CRC-16, streaming, a batch of files; the other end's `rz` starts by itself |
| Y | YMODEM: 1K blocks, CRC, a batch, the name and size sent in block 0 |
| X | XMODEM: 1K blocks with CRC, or 128 with a checksum if the other end asks for that |
| K | Kermit: 94 byte packets, a checksum, a batch |
| A | ASCII: the bytes as they are (a TXT file's line ends go out as CR) |

**Send** then opens a file window onto the prefix: the directories first, `..` (the parent,
or at a volume's root the list of volumes), then the files with their types. Up and Down
move, PgUp and PgDn go a window at a time, Enter opens a directory or sends the file, P
types a new prefix, and Esc leaves. The transfer shows the file, the bytes so far of its
size, and the result; Esc (or Ctrl-A) cancels it, and the other end is told.

**Receive** first shows where the files go, the prefix: Enter starts, D opens the window to
choose another directory ("(receive here)" at its top picks the one shown), Esc leaves.
ZMODEM, YMODEM and Kermit get each file's name from the sender; XMODEM and ASCII ask for one
(ASCII is the capture: Ctrl-A L ends it). A received name is made a ProDOS one (letters,
digits and periods, a letter first, 15 at most, upper case); a file of that name is
replaced. A name ending in .TXT makes a TXT file, anything else BIN. XMODEM can't say how
long a file is, so what it receives is padded to a whole block (lrzsz pads with Ctrl-Z).

On a Linux host these go with lrzsz's `sz`/`rz`, `sb`/`rb`, `sx`/`rx` and C-Kermit (`kermit
-i -s file` and `kermit -i -r`), as minicom runs them. lrzsz and Kermit make the IML's upper
case names lower case.

Over a pty between two programs a ZMODEM receive measured 23-25 KB/s (the IML's work per
byte, not the line); a real line at 115200 baud carries 11.5 KB/s.

### Emulation

Ctrl-A T, then A, goes from TTY to VT100 to PC ANSI and round again. The screen is 80
columns in all three; Ctrl-A T, C changes between the standard number of lines and all 34.

Text is the system's colour (7, light blue) until the other end picks one; bold text in
that colour is white.

**TTY** (the default, 80 x 24), a plain teletype:

* no escape sequences: ESC and what follows it are shown as they come
* CR, LF, BS and Tab act; the other control codes and DEL do nothing
* the bytes from $80 up are CP437's glyphs
* the wrap happens at once
* Backspace sends DEL, Delete sends DEL (127)

**VT100** (80 x 24):

* cursor movement and reports, erasing, the scroll region (ESC [ t ; b r), origin mode,
  index and reverse index, ESC 7 and ESC 8
* the line drawing character set (ESC ( 0, SO and SI)
* the wrap waits for the next character, as a VT100's does
* application cursor keys (ESC [ ? 1 h)
* also the VT102's insert and delete of lines and characters, and ANSI colours
* Backspace sends DEL, Delete sends ESC [ 3 ~

On a Linux host: `export TERM=vt100` (or `linux` for the colours). With 34 lines, also
`stty rows 34`.

**PC ANSI** (80 x 25), as on a DOS BBS:

* CP437, including the glyphs of the control codes that aren't BEL, BS, TAB, LF, FF, CR
  or ESC
* the wrap happens at once
* FF and ESC [ 2 J clear the screen and home the cursor
* bold is a bright foreground, blink a bright background
* ESC [ s and ESC [ u save and restore the cursor
* Backspace sends BS, Delete sends DEL (127)

Not emulated: VT52 mode, double width and height, 132 columns, tab stops other than every
8, ANSI music, and UTF-8.

### Keys

The console's key codes limit a few things:

* Left and Backspace are the same code: both send what Backspace sends.
* Ctrl-H, Ctrl-I, Ctrl-J and Ctrl-K are Backspace and the other arrows.
* Tab arrives as Ctrl-U, so the terminal sends a Tab for it, and Ctrl-U can't be sent.

The terminal's source is term68.s, term816.a and term.z80, routine for routine. It's at
$FA0000 (68000), $F60000 (65816) and ROM bank $73 (Z80). Its entry is `jsr $fa0000` with
D0.B = the port ($FF: the first open one), `jsl $f60000` with A (8 bits) the same, and on
the Z80 bank $73 at $4000, `call $4000` with A the same.

Its memory on the 68000 and the 65816 is $DED000-$DEFFFF in bank $DE, the system's, which
nothing else uses: the variables, the capture's and the sent file's I/O buffers, and the
transfers' blocks, packets, file list and CRC table. The file transfers gather what they
send and read what arrives in blocks, through the port's commands 5 and 6 (below). The
65816's direct page is the ROM filer's at $001200 (the CPU needs it in bank 0). The Z80's
windows reach only the lowest 2MB, so its terminal keeps its memory in the Z80's own RAM.


BASIC
-----

A port is opened like a file, on the 68000 and the 65816 (BASIC_README, "Serial ports";
HELP SERIAL):

    OPEN "SER0:115200,8N1" AS #1
    PRINT #1, "ATI"
    LINE INPUT #1, A$
    CLOSE #1

PUT #n, address, count and GET #n, address, count [, got] move memory out and in, for
ports and files alike.


Forth
-----

All three Forths (HELP SERIAL). A port is 0-3. A word that waits stops for Esc, and
throws -37 if the port isn't open.

| Word | Stack |
|------|-------|
| SER-OPEN?  | ( port -- flag ) |
| SER-SETUP  | ( baud frame flow port -- )   the soft switches' codes, below |
| SER-EMIT   | ( c port -- ) |
| SER-TYPE   | ( c-addr u port -- ) |
| SER-KEY?   | ( port -- u )   bytes waiting, 255 = that many or more |
| SER-KEY    | ( port -- c ) |
| SER-READ   | ( c-addr u port -- u2 )   what has arrived; doesn't wait |

docs/examples/term.fs is a small terminal written with them.


Machine code
------------

32 soft switches at $DFFD60-$DFFD7F ($E160-$E17F on the Z80). Reading never changes
anything: the received byte sits in a register until a write takes it.

**Data registers**, 4 per port, at $DFFD60 + 4 * port:

| Offset | Name | R/W | Use |
|--------|------|-----|-----|
| +0 | IO_SER_STATUS  | R/W | bits below; write 1s to clear the error bits |
| +1 | IO_SER_RXDATA  | R/W | read: the oldest byte (0 if none); write: drop it |
| +2 | IO_SER_TXDATA  | W   | send this byte (dropped if there is no room) |
| +3 | IO_SER_RXCOUNT | R   | bytes waiting (255 = 255 or more) |

STATUS bits: 0 a byte is in RXDATA, 1 room to send, 2 the port is open, 3 everything
written has left, 4 overrun, 5 framing or parity error, 6 break received (4-6 stay until
cleared), 7 interrupting. A port that isn't open shows no room.

**Setup registers.** BAUD to INT, and TXFREE, are those of the port in SELECT. A handler
that changes SELECT puts it back.

| Address | Name | R/W | Use |
|---------|------|-----|-----|
| $DFFD70 | IO_SER_SELECT  | R/W | 0-3 |
| $DFFD71 | IO_SER_PORTS   | R   | bits 0-3 open, bits 4-7 interrupting |
| $DFFD72 | IO_SER_BAUD    | R/W | a code (below), $0C = 9600 |
| $DFFD73 | IO_SER_FORMAT  | R/W | bits 0-1 data bits - 5, bit 2 two stop bits, bits 3-4 parity (0 none, 1 odd, 2 even); $03 = 8N1 |
| $DFFD74 | IO_SER_FLOW    | R/W | 0 none, 1 RTS/CTS, 2 XON/XOFF |
| $DFFD75 | IO_SER_MODEM   | R/W | bit 0 DTR, 1 RTS (written); 4 CTS, 5 DSR, 6 DCD, 7 RI (read) |
| $DFFD76 | IO_SER_INTEN   | R/W | which events interrupt |
| $DFFD77 | IO_SER_INT     | R/W | which have happened; write 1s to clear |
| $DFFD78 | IO_SER_CMD     | W   | 1 empty RX, 2 empty TX, 3 break, 4 defaults, 5 receive a block, 6 send a block, 7 the device's name |
| $DFFD79 | IO_SER_TXFREE  | R   | room to send (255 = 255 or more) |
| $DFFD7A | IO_SER_LENGTH  | R/W | 2 bytes: wanted; after a command, moved |
| $DFFD7C | IO_SER_ADDRESS | R/W | 4 bytes, little endian (24 bits used) |

Speed codes: $00 50, $01 75, $02 110, $03 134, $04 150, $05 200, $06 300, $07 600,
$08 1200, $09 1800, $0A 2400, $0B 4800, $0C 9600, $0D 19200, $0E 38400, $0F 57600,
$10 115200, $11 230400, $12 460800, $13 921600. A speed that can't be set leaves the old
one: read the register back.

**Block commands** 5 and 6 copy between the port's queues (4096 bytes each way) and
memory: what is there, or what fits, up to LENGTH; LENGTH becomes the count. Command 7
copies the device's path, zero ended, at most LENGTH bytes (32 is enough). The address is
physical, as for DMA. A buffer that isn't RAM or video memory moves nothing.

**Interrupts.** INTEN and INT bits: 0 data received (stays set while bytes wait: take
them all, or turn the enable off), 1 TX idle, 2 a modem input changed, 3 an error or
break, 4 the port was lost or came back. A warm reset turns them off.

The system ROM (68000 and 65816) handles them for you: SYS calls 27 and 28 (docs/mouse.md
has how to call).

* **27 SERIAL_ON.** 68000: D1 = port, D2 = events, A0 = the callback. 65816: X/Y = a
  block: +0 the callback (4 bytes), +4 the port, +5 the events. The callback is called
  (JSR; JSL on the 65816) from the interrupt with the port and the events that happened,
  already cleared (D1.B and D2.B; X and A), and may change any register. Interrupts are
  enabled on return from SERIAL_ON.
* **28 SERIAL_OFF.** D1 / X = the port.

**Unplugging** an adapter clears "open" and sets interrupt bit 4; the server tries the
device again once a second.


Testing
-------

`make serialtest` checks the server's side against pseudo terminals. Nothing here has
been tried with a real adapter yet: speeds, RTS/CTS, the modem lines, break and
unplugging need one.
