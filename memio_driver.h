#ifndef IO_DRIVER_H
#define IO_DRIVER_H

#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
#include <stdint.h>
#include <sys/msg.h>
#include <sys/shm.h>
#include <sys/ipc.h> // for ftok
#include <errno.h>
#include <time.h>
#include <tgmath.h>

#define SHM_SIZE 16777216
#define SHM_MODE 0600
#define MSQ_MODE 0600
#define MEMTOP 0xffffff
// after the machine's 16MB, and no part of its address space: the serial ports' device names
// (docs/serial.md), written by the console and read by the server
#define SERIAL_PORTS 4
#define SERIAL_NAME_LEN 32
#define SHM_SERIAL_NAMES SHM_SIZE
#define SHM_TOTAL (SHM_SIZE + SERIAL_PORTS * SERIAL_NAME_LEN)

typedef struct __attribute__((packed)) {
	long type;
	uint16_t address;
	uint8_t byte;
} io_message_t;

// the 16MB memory map (docs/enlarge-proposal.md):
//   000000-CFFFFF  RAM (BASIC's default block ends at CFFFFF)
//   D00000-DFEFFF  RAM for the system: assets, buffers (DE0000-DEFFFF: the old bank 17's)
//   DFF000-DFFBFF  reserved for more I/O
//   DFFC00-DFFFFF  the soft switches
//   E00000-EFFFFF  the video memory: 4 pages of 256K (E00000, E40000, E80000, EC0000)
//   F00000-FBFFFF  reserved for ROM; FC0000-FFFFFF the ROM (write protected, all of F0-FF)
const static uint32_t VIDSTART = 0xe00000;
const static uint32_t VIDEND = 0xefffff;	// (the end of page 3)
#define VIDPAGES 4
const static uint32_t VIDPAGESIZE = 0x40000;	// every mode fits in a page
// Modes 4-6 (4096 colors): a pixel is a 16 bit word, low byte first, $0RGB. Fill mode: a
// pixel with bit 12 set ($1RGB) is shown as $RGB and so is every $0000 pixel after it on
// its scan line, until a pixel that isn't $0000 (a $0RGB one ends the fill, a $1RGB one
// starts a new fill in its color). Bits 13-15 are ignored. See video_compose
const static uint32_t IOSTART = 0xdffc00;
const static uint32_t IOEND = 0xdfffff;
const static uint32_t ROMSTART = 0xf00000;	// write protected from here to the top

// reserved memory spaces
const static uint32_t ZEROPAGESTART = 0x000000;
const static uint32_t ZEROPAGEEND = 0x0000ff;
const static uint32_t E400ROMSTART = 0x00e400;
const static uint32_t E400ROMEND = 0x00ffff;
const static uint32_t X1CROMSTART = 0xfc0000;
const static uint32_t X1CROMEND = 0xffffff;
const static uint32_t E4SHADOWSTART = 0xffe400;
const static uint32_t E4SHADOWEND = 0xffffff;

// floating point registers
const static uint32_t FPCOND = 0xdffcbf; // condition/error byte
// FPCOND bits:
// 7 = division by zero error (set)
// 6 = FP_FROM_ASCII: the text wasn't a number
// 5 = FP_CLASSIFY: infinite. FP_ISAVE_CHECKED: out of the 64 bit range
// 4 = FP_CLASSIFY: not a number
// 3 = FP_COMPARE: unordered (a NaN)
// 2 = FP_COMPARE: FACC > FARG
// 1 = FP_COMPARE: FACC < FARG. FP_CLASSIFY: negative
// 0 = equality (when set). FP_CLASSIFY: zero

const static uint32_t FPASCII = 0xdffcc0; // 24 byte ASCII buffer
const static uint32_t FPINT = 0xdffcd8; // 64 bit integer buffer
const static uint32_t FPACCUMULATOR = 0xdffce0;
const static uint32_t FPARGUMENT = 0xdffcf0;

// IO address space is from 0000-03ff. 0400-F7FF is reserved.
// Commands/conditions begin at F800.

// Keyboard
const static uint32_t IO_KEYQ_SIZE = 0x00;
const static uint32_t IO_KEYQ_WAITING = 0x01;
const static uint32_t IO_KEYQ_DEQUEUE = 0x02;
const static uint32_t IO_KEYQ_CLEAR = 0x03;
const static uint32_t IO_KEYQ_FIND = 0x04;  // (write a key) remove it from anywhere in the queue,
const static uint32_t IO_KEYQ_FOUND = 0x05; // (read) and this is 1 if it was there

// Mouse (docs/mouse.md). The console (fconsole) reports the mouse: button presses and
// releases and moves, in the current video mode's coordinates (pixels; in the text modes
// the column and row of the character cell). The server keeps them in a queue of up to
// MOUSEQ_MAX events (when it's full, new ones are dropped until it's read or cleared);
// the first event in the queue is in IO_MOUSE_EVENT_X ... IO_MOUSE_STROBE.
const static uint32_t IO_MOUSE_CELL = 0x06;	// $80: in the text modes the consoles show the cell
						// under the mouse in purple (BASIC's MOUSE ON sets it)
const static uint32_t IO_MOUSEQ_INT = 0x07;	// $80: an IRQ while the queue isn't empty,
						// $00: none (the default). Write $80 or $00
const static uint32_t IO_MOUSE_EVENT_X = 0x08;	// 2 bytes: where the event happened
const static uint32_t IO_MOUSE_EVENT_Y = 0x0a;	// 2 bytes
const static uint32_t IO_MOUSE_BUTTON = 0x0c;	// the X Window button number (1 left, 2
						// middle, 3 right, 4/5 the wheel), 0 for a move
const static uint32_t IO_MOUSE_STROBE = 0x0d;	// (read) the event: 0 none, 1 a button
						// pressed, 2 released, 3 the mouse moved.
						// (write any value) next event
const static uint32_t IO_MOUSEQ_SIZE = 0x0e;	// (read) events in the queue (255 = 255 or more)
const static uint32_t IO_MOUSEQ_CLEAR = 0x0f;	// (write any value) empty the queue
#define MOUSEQ_MAX 1024

// Sound (docs/audio.md): 32 voices after the Ensoniq DOC 5503. fconsole plays them (sound.c);
// it holds the voice registers. The server keeps a copy of every value written so the CPU
// can read registers back at once, passes the writes on to the console (IO_CMD_SND_*), and
// raises the sound interrupt when the console says a voice ended
const static uint32_t IO_SND_REG_READ = 0x100;	// (write a voice 0-1F) its register IO_SND_REG_SELECT
						// into IO_SND_REG
const static uint32_t IO_SND_REG_WRITE = 0x101;	// (write a voice) IO_SND_REG into its register
const static uint32_t IO_SND_REG = 0x102;	// 4 bytes: the register's value
const static uint32_t IO_SND_REG_SELECT = 0x106;	// the register, 0-8 (8: the play position, read only)
const static uint32_t IO_SND_TRIGGER = 0x107;	// (write a voice) start it
const static uint32_t IO_SND_RELEASE = 0x108;	// (write a voice) let it play past its loop to the end
const static uint32_t IO_SND_OFF = 0x109;	// (write a voice) stop it at once
const static uint32_t IO_SND_AVAILABLE = 0x110;	// (read) $80: a sound device is playing (fconsole)
const static uint32_t IO_SND_ON = 0x111;	// $80: sound on (the voice registers cleared); $00 off
const static uint32_t IO_SND_ALLNOTESOFF = 0x112; // (write any value) stop every voice
const static uint32_t IO_SND_MASTER_VOL = 0x113;	// 2 bytes: 0-FFFF
const static uint32_t IO_SND_PLAYING = 0x115;	// 4 bytes (read): bit n, voice n is playing
const static uint32_t IO_SND_INT = 0x119;	// $80: sound interrupts on
const static uint32_t IO_SND_INT_STROBE = 0x11a;	// $80: a sound interrupt; write $00 to take it
const static uint32_t IO_SND_INT_SOURCE = 0x11b;	// the voice that ended ($FF: none)
const static uint32_t IO_SND_INT_MASK = 0x11c;	// 4 bytes: bit n, voice n interrupts when it ends
const static uint32_t IO_SND_MUTE = 0x120;	// 4 bytes: bit n, voice n muted
const static uint32_t IO_SND_SOLO = 0x124;	// 4 bytes: bit n, voice n soloed (any bit: solo on)
const static uint32_t IO_SND_MIX = 0x128;	// the mix: the voices' sum / 2^n, n = 0-5 (default 2: / 4)
const static uint32_t IO_SND_POSITION = 0x180;	// 96 bytes (read): voice n's play position, 3 bytes
						// at +3n (the console writes them; register 8)

// the tempo lock (docs/audio-extras-proposal.md, docs/audio.md): a clock of pulses at a
// tempo, interrupting at each (the sound's interrupt line). Kept by the server
const static uint32_t IO_TEMPO_ENABLE = 0x140;	// $80: the clock on and interrupting (from 0:0:0); $00 off
const static uint32_t IO_TEMPO_RESET = 0x141;	// (write any value) back to 0:0:0, from the start
const static uint32_t IO_TEMPO_STARTSTOP = 0x142;	// $80: run, $00: stop (the position kept)
const static uint32_t IO_TEMPO_PULSE_STROBE = 0x143;	// $80: a pulse came (an interrupt); write $00 to take it
const static uint32_t IO_TEMPO_MEASURE = 0x144;	// 2 bytes: the measure, 0-65535 (write: go there)
const static uint32_t IO_TEMPO_QUARTER = 0x146;	// the beat in the measure (write: go there)
const static uint32_t IO_TEMPO_PULSE = 0x147;	// the pulse in the beat, 0 to PPQ-1 (write: go there)
const static uint32_t IO_TEMPO_BPM = 0x148;	// the tempo: 32 + this beats a minute (32-287)
const static uint32_t IO_TEMPO_PPQ = 0x149;	// pulses a quarter: 12 ($0C) or 24 ($18)
const static uint32_t IO_TEMPO_SWING = 0x14a;	// 50-75: the first 16th's share of each 8th (%)
const static uint32_t IO_TEMPO_QPM = 0x14b;	// quarters a measure, 1-32

// Serial ports (docs/serial.md; serial.c, in the servers). $160-$16F: the data registers, 4
// for each port n at IO_SER_STATUS + 4n
const static uint32_t IO_SER_STATUS = 0x160;	// SER_ST_*; write 1s to clear the error bits
const static uint32_t IO_SER_RXDATA = 0x161;	// (read) the oldest byte; (write) drop it
const static uint32_t IO_SER_TXDATA = 0x162;	// (write) send
const static uint32_t IO_SER_RXCOUNT = 0x163;	// (read) bytes waiting (255 = 255 or more)
// $170-$17F: the setup registers, of the port IO_SER_SELECT says
const static uint32_t IO_SER_SELECT = 0x170;	// 0-3
const static uint32_t IO_SER_PORTS = 0x171;	// (read) bits 0-3 open, 4-7 interrupting
const static uint32_t IO_SER_BAUD = 0x172;	// a code, $0C = 9600
const static uint32_t IO_SER_FORMAT = 0x173;	// $03 = 8N1
const static uint32_t IO_SER_FLOW = 0x174;	// 0 none, 1 RTS/CTS, 2 XON/XOFF
const static uint32_t IO_SER_MODEM = 0x175;	// SER_MODEM_*
const static uint32_t IO_SER_INTEN = 0x176;	// SER_INT_*: which events interrupt
const static uint32_t IO_SER_INT = 0x177;	// SER_INT_*: which happened; write 1s to clear
const static uint32_t IO_SER_CMD = 0x178;	// (write) SER_CMD_*
const static uint32_t IO_SER_TXFREE = 0x179;	// (read) room to send (255 = 255 or more)
const static uint32_t IO_SER_LENGTH = 0x17a;	// 2 bytes
const static uint32_t IO_SER_ADDRESS = 0x17c;	// 4 bytes (24 bits used)
#define SER_ST_RXREADY 0x01
#define SER_ST_TXROOM 0x02
#define SER_ST_OPEN 0x04
#define SER_ST_IDLE 0x08
#define SER_ST_OVERRUN 0x10
#define SER_ST_FRAME 0x20
#define SER_ST_BREAK 0x40
#define SER_ST_IRQ 0x80
#define SER_MODEM_DTR 0x01
#define SER_MODEM_RTS 0x02
#define SER_INT_RX 0x01
#define SER_INT_IDLE 0x02
#define SER_INT_MODEM 0x04
#define SER_INT_ERROR 0x08
#define SER_INT_PORT 0x10
#define SER_CMD_CLEAR_RX 1
#define SER_CMD_CLEAR_TX 2
#define SER_CMD_BREAK 3
#define SER_CMD_DEFAULTS 4
#define SER_CMD_RECEIVE 5
#define SER_CMD_SEND 6
#define SER_CMD_NAME 7

#define SND_VOICES 32
#define SND_REGS 8		// the registers that can be written (0-7)
#define SND_REG_POSITION 8	// the read only register: where the voice is playing
#define MOUSE_PRESS 1
#define MOUSE_RELEASE 2
#define MOUSE_MOVE 3

// Console
const static uint32_t IO_CON_CLS = 0x10;
const static uint32_t IO_CON_COLOR = 0x11;
const static uint32_t IO_CON_CHAROUT = 0x12;
const static uint32_t IO_CON_REGISTER = 0x13;
const static uint32_t IO_CON_CURSORH = 0x14;
const static uint32_t IO_CON_CURSORV = 0x15;
const static uint32_t IO_CON_CURSOR = 0x16;
const static uint32_t IO_CON_CR = 0x17;
// Video pages (docs/enlarge-proposal.md, task 2): every video mode has 4 pages, page n at
// VIDSTART + n * VIDPAGESIZE. The consoles show IO_VIEWPAGE; the server's drawing (the text
// console, the blitter, the character plotter) goes to IO_DRAWPAGE. The sprites and the
// tile layer are laid over the page that is shown. Both 0-3 (written values are masked)
const static uint32_t IO_VIEWPAGE = 0x18;	// the page the consoles show
const static uint32_t IO_DRAWPAGE = 0x19;	// the page drawing goes to

// Misc environment
const static uint32_t IO_VIDMODE = 0x20;
// write any value, then read: a byte from the host's cryptographically secure generator
const static uint32_t IO_RANDBYTE = 0x21;
// (read) $80 while the console is drawing a frame (from when it starts reading the video
// memory until the frame is on the screen), $00 the rest of the time. The consoles that
// show the screen (fconsole, nconsole) set it; with tconsole it stays $00. A program that
// changes the screen in several steps can wait for it to go from $80 to $00 and then make
// its changes, so they're all done before the console reads the screen again
const static uint32_t IO_VIDBUSY = 0x22;
// (read) $80 while a console that draws the screen (fconsole, nconsole) is connected, so
// IO_VIDBUSY means something; $00 with tconsole or none
const static uint32_t IO_VIDCONSOLE = 0x23;
// (read) 2 bytes: a counter the server adds 1 to 60 times a second (it wraps at 65536)
const static uint32_t IO_TICKS = 0x24;
// Multiply and divide (docs/accelerators.md): put the operands in IO_MATH_A and IO_MATH_B,
// write the operation to IO_MATH_OP, read the results back at once
const static uint32_t IO_MATH_A = 0x26;		// 4 bytes: an operand; then the result
const static uint32_t IO_MATH_B = 0x2a;		// 2 bytes: an operand; then the remainder
const static uint32_t IO_MATH_OP = 0x2c;	// (write) 1 A(16) x B unsigned, 2 the same signed:
						// A = the 32 bit product; 3 A(32) / B unsigned, 4 the
						// same signed: A = the quotient, B = the remainder
const static uint32_t IO_MATH_STATUS = 0x2d;	// $80: the last division was by zero
// DMA: memory copies and fills (docs/accelerators.md). IO_DMA_TABLE points at a parameter
// block; writing IO_DMA does it
const static uint32_t IO_DMA = 0x2e;		// (write any value) do it
const static uint32_t IO_DMA_STATUS = 0x2f;	// 0 done, $80 refused (see the docs)
const static uint32_t IO_SPEED = 0xbe;	// 0 = as fast as possible, 1-255 = that many MHz
const static uint32_t IO_POWEROFF = 0xbd;	// (write any value) power the machine off: the server
						// stops, tells the console (IO_CMD_POWEROFF), and
						// removes the shared memory and the message queues

// The color stepper (docs/advanced-graphics.md): write a 12 bit $RGB color to
// IO_GR_NEARCOLOR (2 bytes, little endian), then write any value to IO_GR_NEARCOLOR_LATCH:
// IO_GR_NEARCOLOR becomes a color near it (each of red, green and blue stays the same half
// the time, or moves 1 up or down, kept 0-15), and never the same color: a step that
// changes nothing is drawn again. Each latch steps again from the result
const static uint32_t IO_GR_NEARCOLOR = 0x6d;	// 2 bytes: the color
const static uint32_t IO_GR_NEARCOLOR_LATCH = 0x6f; // (write any value) the next nearest color
// Graphics: the blitter and the sprites (docs/advanced-graphics.md). Every number is little
// endian, also on the 68000.
// The blitter: set the mode and the corners (inclusive, pixels of the current video mode),
// then write any value to IO_GR_BLIT. The region is copied off screen first, so the source
// and the destination may overlap. Whatever falls outside the screen is left out. Works in
// modes 0, 1, 2 and 4, 5, 6.
const static uint32_t IO_GR_BLIT = 0x70;	// (write any value) do it
const static uint32_t IO_GR_BLIT_MODE = 0x71;	// 0 nothing, 1 copy, 2 XOR onto the destination
const static uint32_t IO_GR_BLIT_X1 = 0x72;	// 2 bytes: the region's top left corner
const static uint32_t IO_GR_BLIT_Y1 = 0x74;
const static uint32_t IO_GR_BLIT_X2 = 0x76;	// 2 bytes: its bottom right corner
const static uint32_t IO_GR_BLIT_Y2 = 0x78;
const static uint32_t IO_GR_BLIT_DX = 0x7a;	// 2 bytes: where its top left corner goes
const static uint32_t IO_GR_BLIT_DY = 0x7c;
// Sprites (modes 4, 5, 6): the consoles draw them over the screen as they show it; the
// video memory isn't changed. IO_GR_SPRITE_TABLE points at: a byte with the number of
// sprites (1-64; more and none are shown), a pad byte, then the first sprite. A sprite:
// +0 size (8 or 16), +1 $80 shown / $00 not, +2 1 copy / 2 XOR, +3 pad, +4 x, +6 y (16 bit
// signed: it may be partly off the screen), +8 the address of the next sprite (24 bits in
// 4 bytes, 0 = the last), +12 the color that is see-through (12 bits), +14 the pixels
// (size x size words, $0RGB, row by row).
const static uint32_t IO_GR_SPRITES_ON = 0x7e;	// $80 = sprites on, $00 = off (the default)
const static uint32_t IO_GR_SPRITE_TABLE = 0x80; // 4 bytes: the sprite table's address
#define GR_SPRITES_MAX 64
// The tile layer (docs/accelerators.md): the address of its parameter block, 0 = none
const static uint32_t IO_GR_LAYER = 0x84;	// 4 bytes (24 bits used)
// More for the blitter (IO_GR_BLIT_MODE 3, 4: copy from memory; 5: fill)
const static uint32_t IO_GR_BLIT_SRC = 0x88;	// 3 bytes: the source picture's address
const static uint32_t IO_GR_BLIT_STRIDE = 0x8b;	// 2 bytes: bytes from one of its rows to the next
const static uint32_t IO_GR_BLIT_COLOR = 0x8d;	// 2 bytes: mode 4's see-through color, mode 5's
						// fill color (modes 4-6: all 16 bits, bit 12 the
						// fill bit), IO_GR_CHAR's color (13 bits)
// The character plotter: writing a character code to IO_GR_CHAR draws it (the machine's
// font) at IO_GR_BLIT_DX, DY in IO_GR_BLIT_COLOR, IO_GR_CHAR_SCALE times the size, and
// moves IO_GR_BLIT_DX on to where the next character goes
const static uint32_t IO_GR_CHAR = 0x8f;
const static uint32_t IO_GR_CHAR_SCALE = 0x9a;	// 1-8 (0 counts as 1)
const static uint32_t IO_GR_CHAR_BG = 0x9b;	// 2 bytes: the background color; bit 15 set:
						// none (the screen shows through)
const static uint32_t IO_DMA_TABLE = 0x9d;	// 3 bytes: the DMA parameter block's address

// The 3D hardware (docs/3d.md): $200-$2FF. g3d.c does the command lists and the fixed
// point unit; the consoles keep the key map, the mouse's motion and the frame counter
const static uint32_t IO_G3_LIST = 0x200;	// 3 bytes: the command list's address
const static uint32_t IO_G3_GO = 0x203;		// (write any value) run it
const static uint32_t IO_G3_STATUS = 0x204;	// (read) 0 done, $80 refused, $40 stopped
const static uint32_t IO_G3_FULL = 0x205;	// (read) the sector renderer's (stage 2)
const static uint32_t IO_G3_WHERE = 0x206;	// (read) 2 bytes: the offset of the command that stopped it
const static uint32_t IO_G3_PIXELS = 0x208;	// (read) 4 bytes: pixels drawn by the last run
const static uint32_t IO_FX_OP = 0x210;		// (write) a fixed point operation
const static uint32_t IO_FX_STATUS = 0x211;	// (read) $80 division by zero or overflow
const static uint32_t IO_FX_A = 0x214;		// 4 bytes each: the operands
const static uint32_t IO_FX_B = 0x218;
const static uint32_t IO_FX_C = 0x21c;
const static uint32_t IO_FX_R = 0x220;		// (read) 8 bytes: the result
const static uint32_t IO_MOUSE_REL = 0x230;	// $80: relative mouse (the console grabs the pointer)
const static uint32_t IO_MOUSE_DX = 0x231;	// (read) 2 bytes: motion up to the last IO_MOUSE_TAKE
const static uint32_t IO_MOUSE_DY = 0x233;	// (read) 2 bytes
const static uint32_t IO_MOUSE_DW = 0x235;	// (read) wheel notches
const static uint32_t IO_MOUSE_TAKE = 0x236;	// (write any value) latch the motion since the last one
const static uint32_t IO_VID_FRAMES = 0x238;	// (read) 2 bytes: frames the console has shown
const static uint32_t IO_VID_FLIP = 0x23a;	// (write 0-3) show that page from the next frame; (read) bit 7 while waiting
const static uint32_t IO_VID_TINT_AMT = 0x23b;	// the screen tint (stage 2)
const static uint32_t IO_VID_TINT = 0x23c;	// 2 bytes
const static uint32_t IO_KEYMAP = 0x240;	// (read) 32 bytes: the keys held, by USB HID code
const static uint32_t IO_KEYMAP_OK = 0x260;	// (read) $80 while a console that keeps the key map is connected
// written by the consoles only (the CPU can't): the mouse's motion in relative mode, added
// up since the console connected (4 bytes each, wrapping); IO_MOUSE_TAKE takes the change
const static uint32_t IO_MOUSE_TOTX = 0x270;
const static uint32_t IO_MOUSE_TOTY = 0x274;
const static uint32_t IO_MOUSE_TOTW = 0x278;
#define IO_G3_FIRST 0x200
#define IO_G3_LAST 0x2ff

// Block devices (see docs/filer.md): 16 devices, 0-F, each backed by a file volN (N a lower
// case hex digit) in the server's directory, of 512 byte blocks. Set the device, the block
// and the address of a 512 byte buffer, then write any value to IO_BLOCK_READ or
// IO_BLOCK_WRITE; IO_BLOCK_ERROR then says how it went.
const static uint32_t IO_BLOCK_READ = 0x90;	// (write any value) read the block into the buffer
const static uint32_t IO_BLOCK_WRITE = 0x91;	// (write any value) write the buffer to the block
const static uint32_t IO_BLOCK_DEVICE = 0x92;	// the device number in bits 0-3
const static uint32_t IO_BLOCK_BLOCK = 0x93;	// 2 bytes, little endian: the block number
const static uint32_t IO_BLOCK_ADDRESS = 0x95;	// 4 bytes, little endian: the buffer (24 bits used)
const static uint32_t IO_BLOCK_ERROR = 0x99;	// 0 = done, $E9 = no volume file, $EA = the file
						// couldn't be used, $27 = no such block, $2B =
						// a write to a file that can't be written (its
						// permissions, or a read-only file system)
const static uint8_t BLOCK_ERR_NOFILE = 0xe9;
const static uint8_t BLOCK_ERR_WRPROT = 0x2b;
const static uint8_t BLOCK_ERR_ACCESS = 0xea;
const static uint8_t BLOCK_ERR_RANGE = 0x27;

// Clock (all little endian). Write any value to IO_CLOCK_UPDATE, then read the rest: they
// all describe the same moment. Local time; months 0-11, days of the week 0-6 (Sunday = 0)
const static uint32_t IO_CLOCK_EPOCH = 0xa0;	// 8 bytes: seconds since 1970-01-01 00:00 UTC
const static uint32_t IO_CLOCK_MS = 0xa8;	// 2 bytes: milliseconds within the second
const static uint32_t IO_CLOCK_HOUR = 0xaa;	// 0-23
const static uint32_t IO_CLOCK_MINUTE = 0xab;	// 0-59
const static uint32_t IO_CLOCK_SECOND = 0xac;	// 0-59 (60 for a leap second)
const static uint32_t IO_CLOCK_MONTH = 0xad;	// 0-11
const static uint32_t IO_CLOCK_DOM = 0xae;	// 1-31
const static uint32_t IO_CLOCK_YEAR = 0xaf;	// 2 bytes: 0-65535
const static uint32_t IO_CLOCK_DOW = 0xb1;	// 0-6, Sunday = 0
const static uint32_t IO_CLOCK_UPDATE = 0xb2;	// (write any value) read the clock into the above

// Memory window shadowing (applies to every CPU). Writing a byte N to one of these soft switches
// shadows the 8192 byte section N of the lower 2MB of the address space (physical N*0x2000) into the
// corresponding window in low memory: reads and writes of the window go to the upper memory.
//   IO_Z80_WINDOW_6 -> 0x6000-0x7fff   (power-on value 0x03)
//   IO_Z80_WINDOW_8 -> 0x8000-0x9fff   (power-on value 0x04)
//   IO_Z80_WINDOW_A -> 0xa000-0xbfff   (power-on value 0x05)
//   IO_Z80_WINDOW_C -> 0xc000-0xdfff   (power-on value 0x06)
// The power-on values map each window onto itself, i.e. the windows start out unmapped.
const static uint32_t IO_Z80_WINDOW_8 = 0x30;
const static uint32_t IO_Z80_WINDOW_A = 0x31;
const static uint32_t IO_Z80_WINDOW_C = 0x32;
const static uint32_t IO_Z80_WINDOW_6 = 0x33;

// The Z80's ROM banks (the Z80 machine only; docs/z80-rom-enlargement.md). The Z80 sees 8K of
// fixed ROM at 0x0000-0x1fff; 0x2000-0x3fff and 0x4000-0x5fff show 8K banks of the 1MB ROM at
// 0xf00000-0xffffff: writing N (its low 7 bits) to one of these switches shows the bank at
// 0xf00000 + N*0x2000. Both are ROM (writes are ignored). Reading a switch gives its bank.
//   IO_Z80_ROM_2 -> 0x2000-0x3fff   (power-on value 0x00: 0xf00000-0xf01fff)
//   IO_Z80_ROM_4 -> 0x4000-0x5fff   (power-on value 0x01: 0xf02000-0xf03fff)
// The MLI is bank 0x78 (0xff0000) and the ROM filer bank 0x79 (0xff2000): the vectors at
// 0x0010, 0x0018 and 0x0020 page them in for the call and put back the banks there were.
const static uint32_t IO_Z80_ROM_2 = 0x34;
const static uint32_t IO_Z80_ROM_4 = 0x35;

// Video windows (every CPU, like the windows above; made for the Z80's graphics). With
// IO_Z80_ACROM $80, windows A (0xa000-0xbfff) and C (0xc000-0xdfff) show video memory
// instead of their IO_Z80_WINDOW_A/C sections: the 8K page IO_Z80_WINDOW_A_VIDEO (0-0x7f,
// 0xe00000 + N*0x2000) and the page IO_Z80_WINDOW_C_VIDEO, so all 1MB of video memory
// (0xe00000-0xefffff, the four video pages) can be reached. IO_Z80_ACROM 0 is the usual
// windowing. All three are 0 at power on; reading them gives their values.
const static uint32_t IO_Z80_ACROM = 0x36;		// $80 video in windows A and C, 0 not
const static uint32_t IO_Z80_WINDOW_A_VIDEO = 0x37;	// the video page in window A (0-0x7f)
const static uint32_t IO_Z80_WINDOW_C_VIDEO = 0x38;	// in window C

// command format for floating point operations:
// bit 7: 0=float 1=double
// bit 6: 0=accumulator, 1=argument
// bit 5: 0=float/double 1=intel 80 bit
// bits 0-4: 5 bit of command data

const static uint16_t IO_FP_INIT_CONSTANT = 0x40;
const static uint16_t IO_FP_TO_ASCII = 0x41;
const static uint16_t IO_FP_MULTIPLY = 0x42;
const static uint16_t IO_FP_DIVIDE = 0x43;
const static uint16_t IO_FP_ADD = 0x44;
const static uint16_t IO_FP_SUBTRACT = 0x45;
const static uint16_t IO_FP_LN = 0x46;
const static uint16_t IO_FP_ILOAD = 0x47;
const static uint16_t IO_FP_ISAVE = 0x48;
const static uint16_t IO_FP_EXP = 0x49;
const static uint16_t IO_FP_SIN = 0x4A;
const static uint16_t IO_FP_COS = 0x4B;
const static uint16_t IO_FP_TAN = 0x4C;
const static uint16_t IO_FP_ATN = 0x4D;
const static uint16_t IO_FP_POWER = 0x4E;        // FACC ^ FARG
const static uint16_t IO_FP_COMPARE = 0x4F;      // FACC vs FARG -> FPCOND
const static uint16_t IO_FP_FROM_ASCII = 0x50;   // FPASCII text (up to 31 chars) -> register
const static uint16_t IO_FP_TO_ASCII_G = 0x51;   // register -> FPASCII (up to 32 bytes), %g style, digits in bits 0-4
const static uint16_t IO_FP_FUNC = 0x52;         // more unary functions, selected by bits 0-4
const static uint16_t IO_FP_CLASSIFY = 0x53;     // zero/negative/NaN/infinite -> FPCOND
const static uint16_t IO_FP_ISAVE_CHECKED = 0x54; // ISAVE with an out of range check
const static uint16_t IO_FP_TO_ASCII_F = 0x55;   // register -> FPASCII, fixed point, bits 0-4 = decimals
const static uint16_t IO_FP_TO_ASCII_E = 0x56;   // register -> FPASCII, exponent form, bits 0-4 = decimals

const static uint16_t IO_CMD_SERVERALIVE = 0xF800;	// byte: the server's CPU (IO_SERVER_*)
const static uint16_t IO_CMD_SERVERDEAD = 0xF801;
const static uint16_t IO_CMD_CLIENTALIVE = 0xF802;
const static uint16_t IO_CMD_CLIENTDEAD = 0xF803;
// what a server says it is in SERVERALIVE's byte: the consoles start the CPU at its default
// speed by it (mem_driver_default_speed)
const static uint8_t IO_SERVER_OTHER = 0;	// (no CPU: randvideo, kbdecho ...: left at full speed)
const static uint8_t IO_SERVER_M68K = 1;	// 16 MHz
const static uint8_t IO_SERVER_65816 = 2;	// 16 MHz
const static uint8_t IO_SERVER_Z80 = 3;		// 8 MHz

const static uint16_t IO_CMD_VIDEODIRTY = 0xF900;
const static uint16_t IO_CMD_KEYPRESS = 0xF901;
const static uint16_t IO_CMD_WARMRESET = 0xF902;
// server -> client: a character written to the text console (IO_CON_REGISTER or IO_CON_CR).
// Only sent to a client that connected with IO_CMD_CLIENTALIVE byte = IO_CLIENT_TEXTSTREAM,
// and only in the text modes (8, 9, 10).
const static uint16_t IO_CMD_CONCHAR = 0xF903;
const static uint8_t IO_CLIENT_TEXTSTREAM = 1;
// server -> client: the machine was powered off (IO_POWEROFF). The client says so and
// quits, without IO_CMD_CLIENTDEAD: the server removes the message queues and the shared
// memory (half a second after this), so all the client has to do is let go of them.
// client -> server (on the backchannel): power the machine off, as if IO_POWEROFF had been
// written (the consoles send it for Ctrl-Alt-Q). The server answers with IO_CMD_POWEROFF.
const static uint16_t IO_CMD_POWEROFF = 0xF904;
// client -> server: a mouse event, in three messages, in this order:
//   IO_CMD_MOUSE_X + bits 8-11 of x, byte = bits 0-7 of x
//   IO_CMD_MOUSE_Y + bits 8-11 of y, byte = bits 0-7 of y
//   IO_CMD_MOUSE_EVENT + the kind (MOUSE_PRESS, MOUSE_RELEASE, MOUSE_MOVE), byte = the button
// The server queues the event when the third arrives (mouse_message())
const static uint16_t IO_CMD_MOUSE_X = 0xFA00;		// FA00-FA0F
const static uint16_t IO_CMD_MOUSE_Y = 0xFA10;		// FA10-FA1F
const static uint16_t IO_CMD_MOUSE_EVENT = 0xFA20;	// FA21-FA23
// server -> console: sound (docs/audio.md). A register write is IO_CMD_SND_VALUE + 0, 1, 2
// (the value's bytes, low first), then IO_CMD_SND_SETREG + the register (byte = the voice)
const static uint16_t IO_CMD_SND_VALUE = 0xFB00;	// FB00-FB02
const static uint16_t IO_CMD_SND_SETREG = 0xFB10;	// FB10-FB17, byte = the voice
const static uint16_t IO_CMD_SND_TRIGGER = 0xFB20;	// byte = the voice
const static uint16_t IO_CMD_SND_RELEASE = 0xFB21;
const static uint16_t IO_CMD_SND_OFF = 0xFB22;
const static uint16_t IO_CMD_SND_ALLOFF = 0xFB23;
const static uint16_t IO_CMD_SND_ON = 0xFB24;		// byte = $80 on, $00 off
const static uint16_t IO_CMD_SND_MASTER = 0xFB25;	// after IO_CMD_SND_VALUE + 0, 1
const static uint16_t IO_CMD_SND_MIX = 0xFB26;		// byte: IO_SND_MIX (0-5)
const static uint16_t IO_CMD_SND_MUTE = 0xFB28;		// FB28-FB2B: byte n of IO_SND_MUTE
const static uint16_t IO_CMD_SND_SOLO = 0xFB2C;		// FB2C-FB2F: byte n of IO_SND_SOLO
// console -> server: voice (byte) ended by itself
const static uint16_t IO_CMD_SND_END = 0xFB40;

// console -> server: open the serial port (byte) on the device whose name is in the shared
// memory at SHM_SERIAL_NAMES (an empty one closes it)
const static uint16_t IO_CMD_SERIAL_OPEN = 0xFC00;

// Z80 constants
const static uint16_t Z80_ROM_END = 0x1fff;	// the Z80's fixed ROM: the monitor (8K)
const static uint32_t Z80_XROM = 0xf00000;	// the Z80's banked ROM (1MB): the MLI, the filer
const static uint32_t Z80_XROM_SIZE = 0x100000;

// Low memory that is subject to shadowing: 0x6000-0xdfff are the four 8K windows above, and
// 0xe000-0xe3ff always shadows the soft switch bank at 0xdffc00-0xdfffff.
const static uint32_t SHADOWSTART = 0x006000;
const static uint32_t SHADOWEND = 0x00e3ff;
const static uint32_t IOSHADOWSTART = 0x00e000;

// the start of the page shown and of the page drawn on (A_MEM: the shared memory)
static inline uint32_t vid_view_base(const unsigned char *a_mem)
{
	return VIDSTART + (a_mem[IOSTART + IO_VIEWPAGE] & (VIDPAGES - 1)) * VIDPAGESIZE;
}
static inline uint32_t vid_draw_base(const unsigned char *a_mem)
{
	return VIDSTART + (a_mem[IOSTART + IO_DRAWPAGE] & (VIDPAGES - 1)) * VIDPAGESIZE;
}

// the colors of the text cell under the mouse while IO_MOUSE_CELL is $80: a purple
// background, and white letters where they were purple (as the screen editor shows it)
static inline void mouse_cell_colors(uint8_t *a_fg, uint8_t *a_bg)
{
	if (*a_fg == 3)
		*a_fg = 15;
	*a_bg = 3;
}

// the size of text mode A_MODE in characters (8: 40 x 17, 9: 80 x 34, 10: 160 x 68); 0 if
// it isn't a text mode. A character is 2 bytes (the code, then the colors: foreground in
// the low nibble, background in the high one), row by row from the page's start
static inline int text_size(int a_mode, int *a_w, int *a_h)
{
	switch (a_mode) {
	case 8: *a_w = 40; *a_h = 17; return 1;
	case 9: *a_w = 80; *a_h = 34; return 1;
	case 10: *a_w = 160; *a_h = 68; return 1;
	default: *a_w = 0; *a_h = 0; return 0;
	}
}

// before a console starts a server: remove the shared memory and the queues a machine
// left behind (A_WHO: the console's name, for its messages). Returns how many
int ipc_clean_stale(const char *a_who);

// memory driver
void mem_driver_startup();
void mem_driver_shutdown();
void mem_driver_dispose_shared();
void mem_driver_default_speed(uint8_t a_server); // IO_SPEED = the CPU's default (SERVERALIVE's byte)
int mem_driver_poweroff();	// 1 once IO_POWEROFF has been written: the server should stop
void mem_driver_request_poweroff(); // as if IO_POWEROFF had been written (IO_CMD_POWEROFF)
int mem_driver_shmid();
unsigned char *mem_driver_buffer();
uint8_t mem_driver_read(uint32_t a_address);
// the consoles: lay the sprites over A_PIX, the A_W x A_H screen of a 4096 color mode as
// 12 bit colors. Returns 0 (and does nothing) when the sprites are off
int sprites_apply(const unsigned char *a_mem, uint16_t *a_pix, int a_w, int a_h);
// the consoles: A_PIX = the 12 bit colors of the A_W x A_H screen of a 4096 color mode,
// with fill mode (bit 12 of a pixel) applied, then the tile layer and the sprites over it
void video_compose(const unsigned char *a_mem, uint16_t *a_pix, int a_w, int a_h);
void mem_driver_write(uint32_t a_address, uint8_t a_byte);
// can the hardware write the bytes A to A + N - 1? (RAM and video memory: not the ROM, not
// the soft switches)
int mem_driver_writable(uint32_t a_a, uint32_t a_n);
// the consoles that show the screen (docs/3d.md): at the start and the end of every frame
// (a page flip asked for by IO_VID_FLIP; the frame counter), a key going down or up (A_CODE:
// the Linux key code, the X key code - 8), every key up (the focus lost), motion in
// relative mouse mode, and a console that keeps the key map connecting or leaving
void con_frame_begin(unsigned char *a_mem);
void con_frame_end(unsigned char *a_mem);
void con_key_event(unsigned char *a_mem, int a_code, int a_down);
void con_keys_up(unsigned char *a_mem);
void con_mouse_motion(unsigned char *a_mem, int a_dx, int a_dy, int a_dw);
void con_keymap_ok(unsigned char *a_mem, int a_ok);
uint32_t mem_driver_effadr(uint32_t a_address); // translate an address through the shadow windows

// io driver
void io_driver_startup();
int io_driver_qid_forward();
int io_driver_qid_backchannel();
void io_driver_shutdown();
void io_driver_post_forward(uint16_t a_address, uint8_t a_byte);
void io_driver_post_backchannel(uint16_t a_address, uint8_t a_byte);
int io_driver_wait_forward(io_message_t *a_msg);
int io_driver_wait_backchannel(io_message_t *a_msg);

// keyboard queue and console support, used by the server
void kbd_enqueue(uint8_t a_char);
uint8_t kbd_dequeue();
uint8_t kbd_remove(uint8_t a_char);
void kbd_clear();
// the mouse queue, used by the server: a client message that's part of a mouse event
// (IO_CMD_MOUSE_*) goes here; it returns 0 for any other message
int mouse_message(uint16_t a_address, uint8_t a_byte);
// the same for sound: IO_CMD_SND_END (a voice ended, for the sound interrupt)
int snd_message(uint16_t a_address, uint8_t a_byte);
void mouse_clear();
// the interrupt line, for the CPU cores: nonzero while a device asks for an IRQ (now: mouse
// interrupts are on and there's an event in the queue). It stays up until the program
// deals with the cause (the CPU sees a level, not an edge)
extern volatile int g_mem_irq_line;
void mem_irq_update(void);	// after a change to what asks for an interrupt
// serial.c's soft switches ($160-$17F): set by serial_startup, in the servers
extern void (*g_mem_serial_write)(uint32_t a_off, uint8_t a_byte);
// the consoles: put port A_PORT on the device A_PATH (NULL or "": none) and tell the server
void con_serial_open(int a_port, const char *a_path);
// the consoles' -S: nonzero if A_PATH can't be used (and says why on stderr)
int con_serial_check(const char *a_who, const char *a_path);
void con_cls();
void con_register();
void con_cr();

// z80/8080/8085 support (16 bit address w/ 256 byte special I/O)
void z80_driver_startup();
void z80_driver_shutdown();
uint8_t z80_mem_read(uint16_t a_address);
void z80_mem_write(uint16_t a_address, uint8_t a_byte);
uint8_t z80_io_read(uint8_t a_address);
void z80_io_write(uint8_t a_address, uint8_t a_byte);
// the Z80's page map, for its engine: for each 1K page of the Z80's 64K, the offset that
// turns a Z80 address into a g_shm_ptr index. Reads: g_shm_ptr[a + g_z80_roff[a >> 10]] is
// what z80_mem_read(a) returns. Writes: g_z80_woff the same, or Z80_WSLOW where a write
// must go through z80_mem_write (the ROM, the soft switches, a window onto them).
// Kept up to date as the windows and the ROM banks change
#define Z80_WSLOW INT32_MIN
extern int32_t g_z80_roff[64];
extern int32_t g_z80_woff[64];
uint8_t *z80_mem_base(void); // g_shm_ptr, the memory the map indexes

// m68k support (flat 24 bit big endian address space, 16MB).
uint8_t *m68k_mem_base(void); // g_shm_ptr, for the engine's direct RAM paths
// The ROM image is loaded at 0xfc0000 (the write protected ROM area) and begins with its
// exception vector table. The 68000 fetches its reset vectors from address 0, so the first
// M68K_VECTORS_SIZE bytes of the ROM are copied to 0x000000 at power on and warm reset.
// Everything below the video buffer is RAM, including the vector table.
const static uint32_t M68K_ROM_BASE = 0xfc0000;
const static uint32_t M68K_ROM_SIZE = 0x40000;
const static uint32_t M68K_VECTORS_SIZE = 0x400;

void m68k_driver_startup();
uint8_t m68k_mem_read8(uint32_t a_address);
uint16_t m68k_mem_read16(uint32_t a_address);
uint32_t m68k_mem_read32(uint32_t a_address);
void m68k_mem_write8(uint32_t a_address, uint8_t a_byte);
void m68k_mem_write16(uint32_t a_address, uint16_t a_word);
void m68k_mem_write32(uint32_t a_address, uint32_t a_long);

// floating point support
void clock_update(void);
void io_throttle(long a_cycles);
long tempo_poll(void);		// the tempo lock's clock: ns until its next pulse (-1: not running)
void fp_init_constant(uint8_t a_byte);
void fp_to_ascii(uint8_t a_byte);
void fp_multiply(uint8_t a_byte);
void fp_divide(uint8_t a_byte);
void fp_add(uint8_t a_byte);
void fp_subtract(uint8_t a_byte);
void fp_ln(uint8_t a_byte);
void fp_exp(uint8_t a_byte);
void fp_iload(uint8_t a_byte);
void fp_isave(uint8_t a_byte);
void fp_sin(uint8_t a_byte);
void fp_cos(uint8_t a_byte);
void fp_tan(uint8_t a_byte);
void fp_atn(uint8_t a_byte);
void fp_power(uint8_t a_byte);
void fp_compare(uint8_t a_byte);
void fp_from_ascii(uint8_t a_byte);
void fp_to_ascii_g(uint8_t a_byte);
void fp_func(uint8_t a_byte);
void fp_classify(uint8_t a_byte);
void fp_isave_checked(uint8_t a_byte);
void fp_to_ascii_fe(uint8_t a_byte, int a_exp);

#endif // IO_DRIVER_H
