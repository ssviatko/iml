Status: built. docs/serial.md says how it works and how to use it; not yet tried with a
real adapter.

Serial port support
===================

IML gets up to 4 serial ports. Each is a Linux tty (/dev/ttyUSB0, /dev/ttyACM0,
/dev/ttyS0, or a pseudo terminal). The user picks them with a console switch or in
qconsole's Preferences; a program talks to them through the 32 soft switches at
$DFFD60-$DFFD7F. The Z80 sees the same bytes at $E160-$E17F. ($DFFC57 and on is left
for the floating point expansion.)


1. Who opens the tty
--------------------

**The server does** (m68k, 65816, z80), in one new file, serial.c, linked into all
three. The console only says which device goes with which port.

* It works the same with every console, including tconsole.
* A byte doesn't cross a message queue, so high baud rates don't flood the queues
  that carry keys, mouse events and sound.
* serial.c is written once. If the consoles owned the ports, each of the four would
  need the code.

This differs from sound, where the console owns the host device. Sound has to be
mixed where it is played; a tty has no such tie.


2. Choosing the ports
---------------------

**Command line**, the same for fconsole, nconsole, tconsole and qconsole:

    ./fconsole -e ./m68k -S /dev/ttyUSB0 -S /dev/ttyUSB1

-S (--serial) may be given up to 4 times. The first is port 0, the second port 1,
and so on. The settings (baud, format) are the program's business, not the switch's.

**qconsole**: a "Serial" page in Preferences, one combo box per port: "none", or a
device found in /dev/serial/by-id, /dev/ttyUSB*, /dev/ttyACM* and /dev/ttyS*, or a
typed path. "Look again" rescans, as on the Sound page. The choice is saved and takes
effect at once. -S overrides it for that run.

**Console to server.** A queue message holds only an address and a byte, so the
console writes the path into the port's name field in shared memory and then posts

    IO_CMD_SERIAL_OPEN  0xFC00   byte = the port; an empty name closes it

after IO_CMD_CLIENTALIVE. The name fields (4 of 32 bytes) are in the shared segment
but **outside the machine's 16MB**, so they use no address space. The console resolves
symlinks first (realpath), so a long by-id name becomes /dev/ttyUSB0 and fits.
qconsole also sends this when it attaches to a server that is already running.

**Only the user chooses the device.** The CPU can't reach the name fields, so a
program in the machine can't make the server open some other file. The server also
refuses anything that isn't a tty (isatty).


3. The registers
----------------

32 bytes in two halves. The first 16 are **the data registers**: 4 for each port, all
there at once, so sending and receiving never needs a port to be selected, and an
interrupt handler that only moves bytes has nothing to save and put back. The other
16 set a port up: IO_SER_SELECT says which port they show.

**Reading a soft switch can't have an effect**, as a read is just a read of memory. So
the received byte sits in a register, and a write takes it, like IO_MOUSE_STROBE.

**Data registers.** Port n's are at $DFFD60 + 4n: port 0 at $DFFD60, 1 at $DFFD64,
2 at $DFFD68, 3 at $DFFD6C.

| Offset | Name           | R/W | Use                                                |
|--------|----------------|-----|----------------------------------------------------|
| +0     | IO_SER_STATUS  | R/W | bits below; write 1s to clear the error bits       |
| +1     | IO_SER_RXDATA  | R/W | read: oldest byte (0 if none); write: drop it      |
| +2     | IO_SER_TXDATA  | W   | send this byte (dropped if there is no room)       |
| +3     | IO_SER_RXCOUNT | R   | bytes waiting (255 = 255 or more)                  |

STATUS and RXDATA are side by side, so one 16 bit read gets both.

**Setup registers**

| Address         | Name           | R/W | Use                                             |
|-----------------|----------------|-----|-------------------------------------------------|
| $DFFD70         | IO_SER_SELECT  | R/W | the port the registers below show, 0-3          |
| $DFFD71         | IO_SER_PORTS   | R   | bits 0-3: port n open; bits 4-7: interrupting   |
| $DFFD72         | IO_SER_BAUD    | R/W | the speed, a code (table below); default $0C    |
| $DFFD73         | IO_SER_FORMAT  | R/W | the frame (below); default $03 = 8N1            |
| $DFFD74         | IO_SER_FLOW    | R/W | 0 none (default), 1 RTS/CTS, 2 XON/XOFF         |
| $DFFD75         | IO_SER_MODEM   | R/W | the modem lines (below)                         |
| $DFFD76         | IO_SER_INTEN   | R/W | which events interrupt (below); default 0       |
| $DFFD77         | IO_SER_INT     | R/W | which have happened; write 1s to clear          |
| $DFFD78         | IO_SER_CMD     | W   | a command (below)                               |
| $DFFD79         | IO_SER_TXFREE  | R   | room to send (255 = 255 or more)                |
| $DFFD7A-$DFFD7B | IO_SER_LENGTH  | R/W | bytes wanted; after a command, bytes moved      |
| $DFFD7C-$DFFD7F | IO_SER_ADDRESS | R/W | a buffer (4 bytes, little endian, 24 bits used) |

BAUD to INT, and TXFREE, are the selected port's own. PORTS covers all four. LENGTH
and ADDRESS are shared. A handler that changes SELECT reads it first and puts it back.

**IO_SER_CMD**: 1 empty RX, 2 empty TX, 3 send a break, 4 restore the defaults,
5 receive a block, 6 send a block, 7 get the device's name (section 4).

**IO_SER_STATUS**

| bit | meaning                                                  |
|-----|----------------------------------------------------------|
| 0   | a received byte is in RXDATA                             |
| 1   | there is room to send                                    |
| 2   | the port is open                                         |
| 3   | everything written has left the machine (TX idle)        |
| 4   | overrun: received bytes were lost (stays until cleared)  |
| 5   | framing or parity error (stays until cleared)            |
| 6   | a break was received (stays until cleared)               |
| 7   | interrupting: (IO_SER_INT and IO_SER_INTEN) isn't 0      |

**IO_SER_BAUD**

    $00    50     $04   150     $08  1200     $0C    9600     $10   115200
    $01    75     $05   200     $09  1800     $0D   19200     $11   230400
    $02   110     $06   300     $0A  2400     $0E   38400     $12   460800
    $03   134     $07   600     $0B  4800     $0F   57600     $13   921600

A code past the table, or a speed the adapter won't take, leaves the old speed;
reading the register gives the speed in use.

**IO_SER_FORMAT**: bits 0-1 data bits (0 = 5 ... 3 = 8), bit 2 stop bits (0 = 1,
1 = 2), bits 3-4 parity (0 none, 1 odd, 2 even).

**IO_SER_MODEM**: bit 0 DTR, bit 1 RTS (written by the program, both on when the port
opens). Bit 4 CTS, bit 5 DSR, bit 6 DCD, bit 7 RI (read only). With FLOW = 1 the
kernel drives RTS and writes to bit 1 are ignored.

**IO_SER_INTEN and IO_SER_INT**: bit 0 data received (RX not empty), bit 1 TX idle,
bit 2 a modem input changed, bit 3 an error or break, bit 4 the port was lost or came
back. Bit 0 is a level: it stays set while bytes are waiting, so the handler empties
the queue (or turns the enable off). The others are latched until cleared.


4. Block transfers and names
----------------------------

One byte at a time costs several instructions a byte, which is a lot for a Z80 held
to 8 MHz at 115200 baud (11,520 bytes a second). Commands 5 and 6 copy between the
selected port's queues and memory at IO_SER_ADDRESS in one write. Neither waits: they
move what is there, or what fits, up to LENGTH bytes, and leave the count in LENGTH.

Command 7 copies the port's device path to ADDRESS as a zero ended string, at most
LENGTH bytes counting the zero (32 is always enough), so a program can show the user
what each port is. An empty string means no device was chosen. The name takes space
only in a program that asks for it.

A buffer that isn't RAM or video memory (mem_driver_writable) is refused: nothing is
copied and LENGTH becomes 0. The address is physical, as for DMA, not seen through the
Z80's or 65816's windows.


5. Inside the server
--------------------

* **Opening**: O_RDWR | O_NOCTTY | O_NONBLOCK, raw mode (cfmakeraw), CLOCAL, and
  TIOCEXCL so nothing else opens it too. The old termios settings are put back at
  close. A port that can't be opened leaves "open" clear, and the server prints why.
* **Queues**: 4096 bytes each way per port. When RX is full the server stops reading
  the tty, so with flow control on the other end is held off; without it the kernel's
  buffer fills and the overrun bit is set.
* **Polling**: serial_poll() runs in the CPU loop beside tempo_poll(), but touches
  the ttys at most once a millisecond. While the CPU is halted or waiting, the loop
  sleeps in poll() on the ports instead of nanosleep(), so a byte wakes it at once.
  No thread, so no locking.
* **Never blocking**: a slow or stuck line never stops the CPU. TXFREE goes to 0.
* **Unplugging** a USB adapter clears "open", raises interrupt bit 4 and tries the
  path again once a second.
* **Interrupts** use the machine's one IRQ line: add serial to the test in
  mouse_irq_update(). A handler reads bits 4-7 of
  IO_SER_PORTS to see which ports want it.
* **Reset**: a warm reset sets IO_SER_INTEN to 0 on every port and empties the
  queues. An unclaimed interrupt is fatal, so interrupts must not survive the program
  that handled them. The ports stay open.


6. Using it
-----------

Send a byte (65816, port 0, 8 bit accumulator):

    wait    lda $e160       ; port 0 IO_SER_STATUS
            and #$02        ; room?
            beq wait
            lda #'A'
            sta $e162       ; IO_SER_TXDATA

Receive one:

    wait    lda $e160
            and #$01
            beq wait
            lda $e161       ; IO_SER_RXDATA
            sta $e161       ; any value: drop it, show the next

Set port 1 to 115200 baud:

            lda #1
            sta $e170       ; IO_SER_SELECT
            lda #$10
            sta $e172       ; IO_SER_BAUD

On the 68000 the same registers are at $DFFD60-$DFFD7F. The multi-byte fields are
little endian, as everywhere in the soft switches. LENGTH is at a word address and
ADDRESS at a long one, so each moves in one instruction after its bytes are swapped.


7. Order of work
----------------

1. serial.c, the registers, polled operation, and -S in the four consoles. A Linux
   test program opens a pseudo terminal and checks both directions, so this needs no
   hardware.
2. Interrupts and the block transfers, with ROM handlers on the 65816 and 68000.
3. qconsole's Serial page.
4. A terminal program as the demo, then keywords in both BASICs and words in the
   three Forths.
editor's note: Write a terminal program, keys are compatible with minicom on Linux.
keywords in BASIC are an extension of file architecture: user opens a serial port and then interacts
with it using PRINT #n, INPUT #n, style keywords already used for files. This interface will be extended
to allow writing binary data in/out of memory.
Forth will have facility added to use serial ports.

5. docs/serial.md for programmers, and a test with a real adapter.


8. Permissions, and open questions
----------------------------------

The user needs read and write access to the device; on Debian and Arch that means
membership of the dialout group (Arch: uucp). The server's "can't open" message
should say so.

Questions to settle before building:

* Are 4 ports enough? The 32 bytes are full: 8 ports would need the data registers
  of ports 4-7 somewhere else, and a second PORTS register.
editor's note: 4 ports are enough
* Should -S also take a fixed speed and format (-S /dev/ttyUSB0,115200,8N1) for
  devices a program shouldn't have to configure? The proposal says no for now.
editor's note: No, -S only opens the serial port, configuration is the responsibility of the user
* Is a console on a serial line wanted (keys in, text out through a port)? It would
  be a separate feature on top of this one.
editor's note: No, not needed at this point.

Possible Future directions:

1) Console creates a virtual serial port that external programs can connect to for whatever reason

2) Virtual serial port is presented to the IML system that can connect via telnet or ssh to a remote host


