The IML screen editor
=====================

The 68000, the 65816 and the Z80 have the same full screen text editor in ROM
(edit68.s, edit816.a, zedit.z80): the same keys, the same screen, the same results. It
edits text in memory, lines ending with a return ($0D), and it can read and write text
files on the ProDOS volumes. You can start it these ways:

* in BASIC, EDIT puts the program in the editor (see below)
* in any of the monitors, X addr size edits the text at addr
* in the ROM filer, E path edits a text file (docs/mli.md)
* from machine language, call it through the EDIT vector at $001028 (on the Z80, $0028)
  (see below)

The Z80's editor works on 16 bit addresses in its 64K; see "On the Z80" below.

docs/editing.md is the original proposal.


The screen
----------

The editor draws straight into the video memory, so it needs a console that shows the
screen: fconsole (X11) or nconsole (a terminal with 24 bit color). tconsole only prints
what's written through the console soft switches, so the editor doesn't show there.

The editor works in 80 column text (mode 9), or in 160 column text (mode 10) if that's
the mode it was started in: from mode 8 or a graphics mode it switches to mode 9, and when
it quits the mode it found comes back. In mode 9 rows 0-32 show the text and row 33 is the
status bar; in mode 10 rows 0-66 show it and row 67 is the status bar. The status bar is
in inverted colors:

    Line 12  Col 5  Len 1234  Free 64301  Ins  CR                    ^O ^Q menus

Line and Col give the cursor's position in the text, counting from 1. Col is the column
on the screen, so a tab before the cursor counts all the columns it covers. Len is the length
of the text in bytes, and Free is the room left in the buffer. Ins or Ovr shows
insert or overwrite mode, and CR appears while returns are being shown.

A return shows as a small bent arrow (character $0D) at the end of its line. A tab
($09) reaches to the next tab stop (see Tabs below): its first column shows the tab
symbol (character $09, an up arrow) and the rest are blank. ^O D turns both symbols on
and off; they start on. A marked block is shown inverted. Lines longer than 80 columns
don't wrap: the whole screen scrolls sideways to follow the cursor.

When the editor ends, the screen comes back exactly as it was: the video mode, its
contents, the colors and the cursor.

After each key the editor draws only what the key changed. A cursor move that doesn't
scroll redraws just the status bar and the cursor; typing or deleting inside a line
redraws that one row; a key that adds or removes a return (Return, ^N, Delete at the
start of a line, ^Y, reading a file) redraws the rows from the change down. The whole
screen is drawn only when it scrolls (up, down or sideways), when the block is marked,
hidden, copied, moved or deleted, when ^O D shows or hides the returns and tabs, and
when a tab stop is set or cleared. While keys
are waiting (typing ahead, or a held key repeating) nothing is drawn until they've
all been done.

The mouse
---------

With fconsole, the editor follows the mouse (docs/mouse.md). It reads the mouse's events
from the queue itself, without interrupts: while it runs, interrupts are masked (on the
68000 if it was called in supervisor mode, as it always is from BASIC and the monitors)
and IO_MOUSEQ_INT is $80, so fconsole hides X's pointer over the window. Both come back
as they were when the editor ends, and the queue is emptied.

* The mouse cursor is the cell under the mouse, its background purple (color 3; text
  that's purple already turns white on it). It appears with the first event.
* A left click puts the cursor where it is (on a tab, if the click is in the columns
  the tab covers): on the end of the line if the line is shorter, on the last line if it's below the text. A click anywhere, on the status bar
  too, drops the block (as ^O H hides it).
* Dragging with the left button held marks the block from where the drag started to
  where the mouse is, and the cursor follows the mouse.
* The wheel (buttons 4 and 5) is the up and down arrows.

While the status bar asks something, the mouse cursor still moves but clicks are
ignored.

Keys
----

The editor uses the WordStar keys. "^X" means hold Ctrl and press X. The arrow keys work
too. They're the same codes the monitor uses ($08 left, $09 up, $0A down, $0B right), so
^H, ^I, ^J and ^K are the arrows as well. Because ^K is the right arrow, the block and
file commands that WordStar puts on ^K are on ^O here. Since $09 is the up arrow, the
consoles send the Tab key as ^U ($15), and the editor types a tab for it.

### Moving the cursor

| Keys                 | Moves                                                       |
|----------------------|-------------------------------------------------------------|
| ^E or Up arrow       | up a line (it keeps the column you were in, when it can)    |
| ^X or Down arrow     | down a line                                                 |
| ^S or Left arrow     | left a character (back to the end of the line above, at the start of a line) |
| ^D or Right arrow    | right a character                                           |
| ^A                   | left a word (to the start of this word or the one before)   |
| ^F                   | right a word (to the start of the next word)                |
| ^R                   | up a screen (32 lines; 66 in mode 10) - Also can use PgUp   |
| ^C                   | down a screen - Also can use PgDn                           |
| ^W                   | scroll: the text moves down a line, the cursor stays put    |
| ^Z                   | scroll: the text moves up a line                            |
| ^Q S                 | the start of the line                                       |
| ^Q D                 | the end of the line                                         |
| ^Q R                 | the start of the text                                       |
| ^Q C                 | the end of the text                                         |

Words end at spaces and returns.

### Typing and deleting

| Keys                 | Does                                                        |
|----------------------|-------------------------------------------------------------|
| any printable key    | types it at the cursor (insert mode pushes the rest along; overwrite mode replaces the character under the cursor, but never a return) |
| Return               | starts a new line at the cursor                              |
| ^N                   | splits the line at the cursor; the cursor stays where it is  |
| Delete               | deletes the character before the cursor (at the start of a line it joins the line to the one above) |
| ^G                   | deletes the character under the cursor (at the end of a line it joins the next line on) |
| ^T                   | deletes the word at the cursor and the spaces after it (at the end of a line: the return) |
| ^Y                   | deletes the whole line, with its return                      |
| ^Q Y                 | deletes from the cursor to the end of the line               |
| ^V                   | switches between insert and overwrite - Also can use Ins key |
| Tab or ^U            | types a tab ($09), as a printable key is typed               |

The Delete key sends $7F, in both fconsole and tconsole. Backspace sends $08, which is
the left arrow, so in the editor Backspace moves left without deleting (as ^H does in
WordStar). Use Delete to rub out. When a key won't fit, the status bar says "Buffer full"
and nothing changes.

### Finding

| Keys                 | Does                                                        |
|----------------------|-------------------------------------------------------------|
| ^Q F                 | asks "Find:" and looks for that text from the cursor on, ignoring case. The cursor goes to the start of what it finds, or the status bar says "Not found" |
| ^L                   | finds the same text again, from just after the cursor        |

### Blocks

A block is a stretch of text that you mark, and it is shown inverted. It stays marked
while you edit around it.

| Keys                 | Does                                                        |
|----------------------|-------------------------------------------------------------|
| ^O B                 | the block begins at the cursor                              |
| ^O K                 | the block ends at the cursor (just before the character under it) |
| ^O H                 | hides the block, or shows it again (hidden, the block commands don't work) |
| ^O C                 | copies the block to the cursor; the copy becomes the block  |
| ^O V                 | moves the block to the cursor                               |
| ^O Y                 | deletes the block                                           |
| ^O W                 | writes the block to a file (asks for the name)              |

Without a marked block, or with its end before its start, these say "No block". Copying or
moving the block into itself says "The cursor is in the block".

### Files

| Keys                 | Does                                                        |
|----------------------|-------------------------------------------------------------|
| ^O S                 | saves the whole text to a file. It asks "Save as:" and offers the last name used, which you can edit or replace |
| ^O R                 | reads a file in at the cursor, asking "Read file:". To load a file, start with an empty buffer and read it in. The first name read becomes the one ^O S offers |
| ^O W                 | writes the marked block to a file                           |
| ^O L                 | loads a file in place of the text, asking "Load file:". It becomes the name ^O S offers. A file that isn't there is an error ("Error $46: File not found"), and the text stays as it was. If the text has changes that haven't been saved, it asks first |

Names are ProDOS paths: /VOL/DIR/NAME, or a partial path from the prefix, which is
the same prefix the filer and BASIC use. A new file is a text file (TXT). Saving over a
file that exists replaces its contents. A file being read may hold zero bytes; they
become spaces. If the file doesn't fit, the status bar says "Buffer full". An error
changes nothing: the text, its name and whether it has unsaved changes stay as they were,
and a read that fails partway takes out what it had read. (^O L reads the new file in
beside the old text and drops the old text only when the read has worked; if the buffer
can't hold both, the old text goes first, so only then could a failed read leave an
empty text.) Starting on a file with the filer's E, a file that isn't there is a new,
empty text, "New file". Errors show
in the status bar, for example "Error $46: File not found".

### Tabs

A tab is the character $09 in the text, as other programs write it (Forth's .S files
have them): the editor never turns tabs into spaces or spaces into tabs. On the screen a
tab reaches from its column to the next tab stop. The stops start every 8 columns, at
1, 9, 17, 25 and so on, each time the editor starts.

| Keys                 | Does                                                        |
|----------------------|-------------------------------------------------------------|
| ^O I                 | asks "Tab at column? (Esc: the cursor's)" and sets a tab stop at that column. Escape sets it at the cursor's column |
| ^O N                 | asks "Clear tab at column? (Esc: the cursor's, A: all)" and clears the stop at that column; Escape clears the one at the cursor's column, and A clears them all |

Columns count from 1. Stops can be set in columns 1-256; a column outside that, or an
answer that isn't a number, gives "No such column". A tab with no stop after it (past
column 256, or after the last stop) takes one column. The cursor moves over a tab in one
step, and up and down keep the column on the screen: on a line with a tab across that
column, the cursor goes onto the tab.

### Answering a question

When the status bar asks a question ("Find:", "Save as:", ...), type the answer and
press Return. Delete or the left arrow rubs out a character, and Escape cancels the
question. An empty answer does nothing.

### The menus and leaving

| Keys                 | Does                                                        |
|----------------------|-------------------------------------------------------------|
| ^Q                   | shows the ^Q menu in the status bar and waits for the letter |
| ^O                   | shows the ^O menu and waits for the letter                  |
| ^O D                 | shows or hides the return and tab symbols                   |
| ^O I                 | sets a tab stop (see Tabs)                                  |
| ^O N                 | clears a tab stop, or all of them (see Tabs)                |
| ^O X                 | leaves the editor. Editing a file (the filer's E), if there are changes that haven't been saved, it asks "Save the changes (Y/N, Esc goes on editing)?" |

The letter after ^Q or ^O can be typed in either case, or with Ctrl held down (^O ^X is
the same as ^O X). A letter that isn't in the menu does nothing.

### Quick reference

    Cursor:  ^E ^X ^S ^D (or the arrows)   ^A ^F word   ^R ^C screen   ^W ^Z scroll
             ^Q S/D line start/end   ^Q R/C text start/end
    Delete:  Delete (left)  ^G (here)  ^T word  ^Y line  ^Q Y to end of line
    Other:   Return  ^N split  ^V insert/overwrite  Tab (^U) tab  ^Q F find  ^L again
    ^O:      B/K block begin/end  H hide  C copy  V move  Y delete  W write block
             S save  L load  R read  D show returns and tabs  I/N set/clear a tab
             stop  X exit
    Mouse:   click: the cursor there   drag: a block   wheel: up/down


EDIT in BASIC
-------------

EDIT lists the program into free memory, exactly as LIST shows it, and opens the editor
on it. The editor can use all the free memory. When you leave with ^O X, the program and
variables are cleared, and the text goes back in one line at a time, as INGEST takes it:

* a numbered line goes into the program;
* a line that is only a number deletes that line;
* blank lines are skipped.

A line that can't go in doesn't stop the rest. Its error is printed with its line
number in the text, and the next line goes on:

    Line 5 of the text has no line number: PRINT X
    ?Syntax error in line 5 of the text

Then BASIC says Ready. As with LOADTEXT, open files are closed and a running program
stops. You can also save the text with ^O S before leaving, or read a TXT file in with
^O R, for example one SAVETEXT made.

The monitors' X command
-----------------------

    X addr size

Edits the text at addr, in a buffer of size bytes; size counts the zero that ends the
text. Both numbers are hex. On the 65816, addr is a full 24 bit address; on the Z80 both
are 16 bits (X 6000 8000: all of user RAM). Afterwards the
monitor prints the length of the text, for example "Length $0004D2". The text in the
buffer must end with a zero byte. If there's no zero within size bytes, the text is cut
off at size-1. For example, X 100000 10000 edits the text at $100000 with room for 65535
characters.


Calling it from machine language
--------------------------------

The monitors set the EDIT vector at reset, just as they set the MLI's vectors. Without an
editor in the ROM, the vector prints "No editor" and returns a length of 0 (on the 68000).

    $001028   EDIT      the screen editor

The parameter table is the same on both CPUs. Numbers are little endian and three bytes
long:

    +0  the buffer's address
    +3  the buffer's size: the most it can hold, the final zero included
    +6  (returned) the length of the text, without the zero

The buffer holds the text, lines separated by $0D, ending with a zero byte. A buffer
whose first byte is zero is an empty text. The editor returns when the user types ^O X,
leaving the edited text at the start of the buffer, ending with a zero. A size of 0
returns at once, with a length of 0.

The editor's second entry edits a file: JSR to the editor's +4 on the 68000, JSL to
its +3 on the 65816 (the address is in the EDIT vector; check "IMLEDITR" at +8). The
table then has one more field:

    +9  a pointer to the file's name (counted: a length byte, then the name)

The text in the buffer is replaced by the file (an empty text if it isn't there), the
name is the one ^O S offers, and ^O X asks before changes that haven't been saved are
lost. The ROM filer's E command uses it.

While it runs, the editor uses the whole buffer, all size bytes, not just the text. It
is a gap buffer: the text before the gap stays at the start, the text after the gap
moves to the end of the buffer (up to byte size-2), and the free room lies between them.
An insert or delete first moves the gap to where it happens. That copies only the text
between the gap's old place and its new one, so typing in one spot copies almost
nothing, however long the text is. Moving the cursor alone copies nothing. Reading,
drawing and searching step over the gap. When the editor ends, the gap moves to the end
of the text, which joins the two halves, and a zero byte goes after it. Saving a file
and moving a block (^O S, ^O W, ^O V) also close the gap first, because they need the
text in one piece.

So the whole buffer must be RAM that the editor may overwrite. It must not overlap the
editor's own memory (below), video memory or the soft switches. For example, a buffer
at $100000 may be up to $CEB000 bytes long, ending below $DEB000 (but not over BASIC's
memory or anything else that's in use there).

From the 68000:

        lea table,a6            ; the parameter table
        jsr $1028
        ; every register is kept

From the 65816:

        JSL $001028
        !24 table               ; a 24 bit pointer to the table: execution goes on
                                ; past these 3 bytes
        ; A, X, Y, P (the widths too), D, DB and the emulation flag are as they were

The 65816 can call it in native or emulation mode, with any register widths. In
emulation mode the stack is in page 1 and the editor runs on it, so S must be at least
$0180.

Memory the editor uses
----------------------

    $001028-$00102D  the EDIT vector
    $DEB000-$DECFFF  the I/O buffer of the file being read or written, the file
                     name, the find text, the status bar, the MLI table, and the
                     68000 editor's variables ($DECC00)
    $DF0000-$DF54FF  the screen as it was (the first 21,760 bytes of video page 0:
                     enough for mode 10's 160 x 68)
    $000E00-$000EFF  (65816) the editor's direct page
    $DEB400-$DEB41F  the tab stops (a bit for each of columns 1-256)
    $DECBD0          1 while it edits a file (the second entry)
    $DECBE0-$DECBE8  (65816) the parameter table of the monitor's X command (the
                     68000 monitor keeps its table in its own variables)

It also saves IO_VIEWPAGE and IO_DRAWPAGE, works on video page 0 and puts them back when
it quits (docs/advanced-graphics.md).

While it reads or writes a file it calls the MLI, which uses its own memory as usual
(docs/mli-asm.md).

Where it is
-----------

On the 68000, edit68.bin sits at the next $100 boundary above the MLI (mli68.bin). The
Makefile works out the address, and m68k loads the file there. The 65816 editor,
edit816.bin, fills the start of bank $FE: bank $FD is nearly full with BASIC's code and
the MLI. Each file has "IMLEDITR" at +8 and the address it was assembled for at +16, and
the monitors look for that signature when they set the vector. The two are kept
routine for routine the same: a change to one goes into the other (and into
zedit.z80).

On the Z80
----------

zedit.z80 is the same editor, routine for routine, for the Z80: the same keys, screen,
messages and files. It is ROM bank $7A ($FF4000), paged in at $2000-$3FFF while it runs.
Everything it works on is in the Z80's own 64K: positions and sizes are 16 bits, and the
buffer is Z80 memory, normally in the windows at $6000-$DFFF (map other memory into them
first if you want it there). Only the screen is reached by DMA: each row is built in RAM
and copied to video page 0, and the screen is saved at $DF0000 and put back in the same
way.

    $0028   EDIT      the screen editor (HL = the parameter table)
    $002B   EDIT      the screen editor on a file (the table's +9: its name)

(Forth's EDIT name, docs/forth.md, calls $002B with the free memory above its dictionary
as the buffer.)

The table has the same layout as on the other CPUs, but only the low two bytes of each
field are used (put 0 in the third): +0 the buffer's address, +3 its size (up to
$FFFF), +6 the length returned, and for $002B, +9 a pointer to the counted file name.
CALL $0028 keeps every register (AF, BC, DE, HL, IX, IY) and the ROM banks at $2000 and
$4000. Interrupts are masked while it runs and come back as they were.

The monitor's X addr size and the filer's E path [addr len] (16 bit hex; without addr
len, $6000 with $8000 bytes) call it. Its memory, besides the buffer:

    $EE00-$F6FF  the I/O buffer, a screen row and the status bar being built, the file
                 name, the find text, the prompt's input, the MLI table, the DMA block,
                 E_ROWS, the variables and the tab stops ($F660-$F67F) (the filer's
                 buffers: it isn't running then)
    $E4E0-$E4EB  the parameter table of the monitor's X command
    $E5DC-$E5E7  the parameter table of the filer's E command
    $DF0000-$DF54FF  the screen as it was (by DMA)

