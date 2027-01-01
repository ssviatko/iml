IML Forth
=========

Each of the IML's three machines has a Forth in ROM:

- **Z80:** zforth.z80 and its banks (zfh.z80 ... zfx.z80).
- **68000:** forth68.s, at $FF4000.
- **65816:** forth816.a, at $FF4000.

All three are the same language, word for word, with the same stack effects: 32 bit
cells, 64 bit doubles, 80 bit reals, BASIC's graphics and a HELP system. The same source
runs on all three. All three are native code compilers: a colon definition becomes the
CPU's own machine code, with no inner interpreter. Programs compiled with them can be saved
as ordinary BIN files, and the filer's RU runs them directly.

What differs is the machine underneath. The Z80 has 64K of memory, so an address on it is
a cell like anywhere else but must be $0000-$FFFF (a bigger one is error -9), and its
dictionary is about 24K. The 68000 and 65816 have a flat 16MB.

This document describes the Z80 Forth first: starting it, the workflow, saving and running
programs, how it compiles, and the memory it uses. Almost all of it holds for the 68000
and 65816 too. "Numbers, reals, graphics and HELP" covers what all three have beyond the
basics, and "The 68000 and 65816" what's different on them. "Working with files" and
"Working with strings" apply to all three. The language reference is at the end.

It follows Forth 2012. It has the whole Core word set, most of Core Extensions, the
Exception, File Access and String word sets (with a few words left out), Double-Number,
Floating-Point (most of it), parts of Facility, Programming-Tools and Search-Order (FIND
only), and words of its own for the IML (EDIT, FILER, CAT, MODE, SAVE, TURNKEY, the
graphics, HELP ...).

Contents: Starting Forth / A first session / From source to a program (the workflow) /
Source files and the editor / Compiling programs / Working with files / Working with
strings / How it works / Memory / Errors / Differences from Forth 2012 / Numbers, reals,
graphics and HELP / The 68000 and 65816 / Language reference.


Starting Forth
--------------

- In the monitor: FO, or FO path to INCLUDE the file path first. For example
  FO /FORTH/GAME.FS.
- In the ROM filer: FO, or FO path (likewise).
- From a program: CALL $0030, with HL = a counted pathname to INCLUDE first, or HL = 0.
  The vector pages Forth's ROM banks in, runs it, and puts the banks back when BYE
  returns. Every register can change.
- On the 68000 and the 65816, FO works the same way in the monitor and in the filer.
  From a program:
  - 68000: `jsr $ff4000`, with A0 = a counted pathname or 0.
  - 65816: `jsl $ff4000` in any mode, with A = the pathname's address bits 0-15 and
    X = its bank (A = X = 0: no file).

  BYE returns to the caller. On the 65816, P (the modes), the emulation flag, D and DB
  come back as they were; A, X and Y can change.

Forth prints its banner and the free dictionary space, then waits for a line:

    IML Forth  24704 bytes free

BYE goes back to the monitor or the filer (whichever started it). The dictionary stays in
memory ($6000 up). Start Forth again later and your words are still there, as long as
nothing has overwritten that memory. COLD empties the dictionary.

The input line takes up to 255 characters; Backspace (or Delete) edits it and Return ends
it. After each line Forth prints " ok", or " compiled" when a colon definition is still
open. Names are matched without regard to case: dup, DUP and Dup are the same word.
Words are stored and listed in upper case.


A first session
---------------

    2 3 + .                       \ 5
    : square ( n -- n*n ) dup * ;
    7 square .                    \ 49
    : stars ( n -- ) 0 ?do [char] * emit loop ;
    10 stars                      \ **********
    hex ff . decimal              \ FF
    variable score  5 score !  score ?
    words                         \ the dictionary, newest first

docs/examples/hello.fs is a small program to start from: definitions, a loop, CASE, a
file written and read back, and how to compile it (TURNKEY and LINK).

Numbers are read in BASE (decimal at the start). A prefix overrides it: $FF (hex),
#255 (decimal), %1010 (binary). 'A' is a character's code (65). A leading - makes a
number negative, and a trailing point makes it a double (two cells): 100000. D.


From source to a program (the workflow)
---------------------------------------

A Forth program exists in two forms, and you keep both:

- The source: a text file (type TXT), for example GAME.FS. You write and change this.
  Forth compiles it each time it INCLUDEs it.
- The compiled program: a BIN file, for example GAME, that TURNKEY and LINK make from
  the source. It's machine code: the filer's RU runs it with no source and no compiling.
  You can't edit it; to change the program, change the source and make it again.

The whole cycle, with the file names as examples (the comments say what each step does):

 1. Start Forth and choose the directory to work in.

        >FO                         \ in the monitor (or FO in the filer)
        filer                       \ the filer, inside Forth
        FILER>P /FORTH              \ the prefix: names without a / are found here
        FILER>Q                     \ back to Forth

 2. Write the source. EDIT with a new name starts an empty file:

        edit game.fs

    Type the program in the screen editor. ^O S saves it to GAME.FS (as a TXT file); ^O X
    leaves the editor and comes back to Forth. A good first line makes the file safe to
    load again and again (each INCLUDE first forgets the copy from the time before):

        [defined] --game [if] --game [then] marker --game
        : main ( -- )  ." Hello from GAME" cr ;

 3. Load the source (this compiles it) and try it:

        include game.fs             \ compiles every definition in the file
        main                        \ runs it

    If INCLUDE stops with an error, it shows the word, the line number and the line.

 4. Change it and load it again, as often as needed:

        edit                        \ the file used last (GAME.FS): fix, ^O S, ^O X
        include game.fs             \ compile the new version
        main

 5. Compile the program, then link it. TURNKEY compiles the file on its own (none of
    the words you've defined are seen) into an object file, GAME.O, and on the 68000 and
    65816 an assembler listing of it, GAME.S. The program runs the file's last word, so
    end the file with MAIN's definition, and don't put a line that runs MAIN at its end
    (see Compiling programs). Two lines at the top of the file say where the program
    goes in memory, its ORG and HEAPTOP (without them: $010000 to $CFFFFF):

        ORG $10000                  \ GAME runs in $010000-$011FFF
        HEAPTOP $11FFF

    LINK makes the object into the program, for that place:

        turnkey game.fs             \ GAME.O (and GAME.S): "Compiled code n ..."
        link game                   \ GAME, a BIN file to run at $010000

    (On the Z80 the window must be inside $6000-$C0FF, say `ORG $8000` and
    `HEAPTOP $9FFF`: see "On the Z80" in Compiling programs.)

    The source GAME.FS is unchanged.

 6. Leave Forth and run the program from the filer, at the address it was linked for:

        bye                         \ back to the monitor
        >P                          \ the filer
        FILER>RU GAME 10000         \ loads it at $010000 and runs MAIN

    When MAIN ends, you're back at the FILER> prompt. Don't RU a Forth program with
    the FILER word from inside Forth: it could load over Forth's dictionary.

Next time, start at step 3 or 4: FO GAME.FS (or FO, then INCLUDE GAME.FS) loads the
source again. Make the program again after every change you want in it (step 5), and
after a new Forth ROM: a program only runs with the ROM it was compiled with, and an
object file only links with it (see Compiling programs).


Source files and the editor
---------------------------

Forth source is plain text. Its lines can end with a return ($0D, as the screen editor
writes them), a line feed ($0A, Unix) or both (DOS). Load a file with

    INCLUDE name            \ or  S" name" INCLUDED

Its lines are interpreted one by one, as if typed. A file can INCLUDE others, up to 3
deep. If something goes wrong, the error names the word, the line number and the line,
and the file is closed:

    include /forth/t2.fs frobnicate ?
    Line 3:
    : broken frobnicate ;

EDIT name runs the screen editor (docs/editor.md) on a file. EDIT with no name edits the
file INCLUDE or EDIT used last, so the usual cycle is:

    include game.fs           \ an error
    edit                      \ fix it, ^O S to save, ^O X to leave
    include game.fs           \ again

The editor's buffer is the free memory above the dictionary (HERE + 256 up to $C100). It
needs at least 1K free there. The editor's keys are the same as everywhere else on the IML:
WordStar keys, ^O S saves, ^O X leaves (docs/editor.md). After EDIT, Forth's screen is
back as it was.

Files from Linux can go on a volume as they are (filer VOLFILE -e -s prog.fs -d PROG.FS
-t TXT). INCLUDE and READ-LINE take their line feeds as line ends. The host filer's --text
option turns them into returns, which the screen editor needs: it breaks lines only at
returns, so put a file you'll EDIT on the volume with --text.

\ makes the rest of a line a comment, ( ... ) a comment up to the bracket.
[IF] [ELSE] [THEN] and [DEFINED] [UNDEFINED] compile parts of a file conditionally, and
they work across lines.


Compiling programs
------------------

A finished program is made in two steps, both inside Forth:

    TURNKEY name.FS          \ compile the file: name.O, the object (and name.S)
    LINK name                \ make name.O into name, a program (a BIN file)

and run with RU in the filer, at the address it was linked for:

    FILER>RU name addr

(All three Forths work as this section describes. The examples are the 68000's and
65816's, with their 16MB; "On the 65816" and "On the Z80" below have what's different
on those two.)

### A program's memory

A compiled program is self-contained: everything it uses is in one block of memory of
its own, from its ORG to its HEAPTOP, and nothing outside it. Forth's own variables and
buffers are in bank $DE, which a program never needs to think about. From the bottom
up:

    ORG       the start: a short piece (148 bytes; 210 on the 65816) that checks
              the ROM
              the code: every word the file defines, with its header
              the data: VARIABLE, 2VARIABLE, FVARIABLE, SVARIABLE, VALUE, and what
                CREATE , C, W, F, and ALLOT put in the data space
              the BSS: every BUFFER:. It isn't in the file: it's set to 0 (by DMA)
                when the program starts, so a huge buffer costs nothing on disk
    HERE      free memory (ALLOT at run time takes it from here)
              ...
              the heap: ALLOCATE takes blocks from here down
              the data stack (DSTACK bytes)
    HEAPTOP   the return stack (RSTACK bytes), ending at HEAPTOP

The file says where all this goes with directives. Each takes a number after it, as
`ORG $14000` does. They're for TURNKEY: when you INCLUDE the file to try it they set
values nothing uses, so they do no harm there.

| Directive      | What                                         | Default             |
|----------------|----------------------------------------------|---------------------|
| ORG addr       | where the program starts                     | $010000 (Z80 $6000) |
| HEAPTOP addr   | its last byte                                | $CFFFFF (Z80 $C0FF) |
| DATAORG addr   | where the data goes                          | just after the code |
| BSSORG addr    | where the BSS goes                           | just after the data |
| DSTACK u       | the data stack's size in bytes (256 at least) | 1024                |
| RSTACK u       | the return stack's size in bytes (256 at least) | 1024              |

Usually ORG and HEAPTOP are all a file needs: the code, data and BSS then follow each
other, and everything between HERE and the stacks is the heap. DATAORG and BSSORG put
the data or the BSS somewhere else in the window. The data is stored in the file just
after the code either way, and the program moves it to DATAORG (by DMA) the first time
it starts. LINK checks that everything fits: ORG at $010000 or above, HEAPTOP below
$D00000, the code, data and BSS inside the window and not over each other, and at
least 256 bytes free between HERE and the heap's top.

### Example: a small program in a small window

HELLO10.FS prints "Hello world #1" to "Hello world #10" and lives in the 8K from
$010000 to $011FFF:

    \ HELLO10.FS: Hello world #1 to #10, in 8K at $10000-$11FFF
    ORG $10000
    HEAPTOP $11FFF
    : main ( -- )
      11 1 do ." Hello world #" i . cr loop ;

Compile it, link it, run it:

    turnkey hello10.fs  Compiled code 86 data 0 BSS 0 bytes, 0 addresses to relocate
    link hello10        Linked 236 bytes at $010000, memory to $011FFF
    bye
    >P
    FILER>RU HELLO10 10000
    Hello world #1
    ...
    Hello world #10

The program is 236 bytes (the 148 byte start and 86 bytes of code). The rest of the 8K
holds its two 1K stacks at the top and nearly 6K of heap below them.

It can be much smaller. The smallest window is the program, 256 free bytes and the two
stacks at their least (256 bytes each). For HELLO10 that's 236 + 256 + 512 = 1004
bytes, so 1K does it:

    ORG $10000
    HEAPTOP $103FF          \ 1K: $010000-$0103FF
    DSTACK 256
    RSTACK 256

    link hellot         Linked 236 bytes at $010000, memory to $0103FF

On the 65816 the code is 146 bytes and the start 210, so the program is 358 bytes
("Linked 358 bytes at $010000"). Its return stack isn't in the window (see "On the
65816"), so 1K still leaves it room: 358 + 256 + 256 = 870 bytes.

### Example: a 10MB array

BIGARR.FS makes an array of 10MB (2,621,440 cells), stores each cell's index in it,
then reads them all back to check:

    \ BIGARR.FS: a 10MB array, every cell set to its index
    ORG $18000
    HEAPTOP $BFFFFF
    10 1024 * 1024 * constant size     \ 10MB
    size 4 / constant cells#           \ 2621440 cells
    size buffer: arr                   \ in the BSS: no room in the file
    : fill ( -- )  cells# 0 do i arr i cells + ! loop ;
    : check ( -- flag )
      true cells# 0 do arr i cells + @ i <> if drop false leave then loop ;
    : main ( -- )
      ." Filling " cells# . ." cells at $" arr hex u. decimal cr
      fill
      ." Last cell: " arr cells# 1- cells + @ . cr
      check if ." All " cells# . ." cells check" else ." Mismatch" then cr ;

    turnkey bigarr.fs   Compiled code 484 data 0 BSS 10485760 bytes, 10 addresses to relocate
    link bigarr         Linked 632 bytes at $018000, memory to $BFFFFF

The array is a BUFFER:, so it's in the BSS: the BIN file is 632 bytes (the start and
the code; the constants are code too, so there's no data), and the 10MB are set to 0 by
DMA when the program starts. The window is $018000-$BFFFFF, about 11.9MB:
the code at $018000, the 10MB array just after it, then the heap and the stacks at the
top, under $C00000.

    FILER>RU BIGARR 18000
    Filling 2621440 cells at $18278
    Last cell: 2621439
    All 2621440 cells check

(Those are the 68000's numbers. On the 65816: "Compiled code 817 data 0 BSS 10485760
bytes, 19 addresses to relocate", "Linked 1030 bytes at $018000", and the array at
$18408.)

The array could come from the heap instead: `size allocate throw arr-ptr !` in MAIN,
with `variable arr-ptr`. With HEAPTOP $BFFFFF the heap is everything in the window above
the code, so a 10MB ALLOCATE fits there too. A BUFFER: is simpler when the size is fixed.

### Two programs in memory at once

HELLO10's window ($010000-$011FFF) and BIGARR's ($018000-$BFFFFF) don't overlap, so
both can be loaded and stay loaded. Load them with the filer's L, which only loads,
and run either one, as often as you like, with the monitor's G (its address is the
program's ORG, where its start is):

    >P
    FILER>L /FORTH/HELLO10 10000
    FILER>L /FORTH/BIGARR 18000
    FILER>Q
    >G 10000                \ Hello world #1 ... #10, then back to the monitor
    >G 18000                \ the array, then back to the monitor
    >G 10000                \ HELLO10 again

HELLO10 prints its ten lines each time, and BIGARR fills and checks its 10MB each time
("All 2621440 cells check"); each returns to the monitor's prompt.

Each run starts the program afresh: new stacks, an empty heap and the BSS set to 0. Its
data is left as the last run left it (a VARIABLE keeps its value, a VALUE what TO last
stored), because the data is loaded only once. Load the file again (L or RU) to have it
as it was compiled. A program's window must not overlap Forth's own memory (bank $DE)
or the other program's: give each its own ORG and HEAPTOP, and LINK keeps the rest in
place.

### On the 65816

A linked program works the same way on the 65816, with three differences that come
from the processor:

- The return stack stays in bank 0, where the 65816's stack pointer (16 bits) must have
  it: it begins below the caller's stack, as Forth's own does (see "The 68000 and
  65816"). RSTACK is kept in the object but takes no room in the window, so the top of
  the window holds only the data stack.
- The data stack must be inside one 64K bank: HEAPTOP + 1 - DSTACK and HEAPTOP in the
  same bank. LINK says "the data stack must be in one bank (HEAPTOP, DSTACK)" when they
  aren't (a HEAPTOP ending in $FFFF and a DSTACK under 64K always are).
- TURNKEY compiles the code at the start of a bank (after the start piece). Linked at a
  bank's start (ORG $xx0000) the code can be any size and may run over bank ends, as it
  did when it compiled. Linked anywhere else, the code must end before its bank's end,
  or LINK says "the program would run over a bank's end: link it at a bank's start".
  ORG $10000, the default, is a bank's start.

### On the Z80

The Z80 has 64K, so a program's window is inside the RAM the dictionary uses,
$6000-$C0FF; Forth's own buffers, variables and interactive stacks are at $C100-$DFFF,
which plays the part banks $D0-$DE play on the bigger machines. Everything else is as
above, in 16 bits:

- The window's defaults are ORG $6000 and HEAPTOP $C0FF, all of it. LINK wants ORG at
  $6000 or above and HEAPTOP below $C100. Under TURNKEY a directive's number must fit
  in 16 bits (else -24), so a file written for the 68000's addresses needs its own ORG
  and HEAPTOP to be compiled here; loaded with FO or INCLUDE, it ignores bigger ones.
- The start piece is 132 bytes. Both stacks are in the window, as on the 68000.
- While TURNKEY compiles, a BUFFER: has addresses but no memory (the compiles share the
  dictionary's free space, which a big BSS wouldn't fit in): don't store into one while
  the file compiles. The BSS still needs no room in the file or in TURNKEY's memory, so
  a 16000 byte BUFFER: compiles in an empty dictionary.
- TURNKEY doesn't write name.S on the Z80 yet.

The examples in Z80 sizes: HELLO10 with `ORG $7000` and `HEAPTOP $7FFF` compiles to 64
bytes of code ("Linked 196 bytes at $7000, memory to $7FFF"), and also runs in 1K
(`HEAPTOP $73FF`, `DSTACK 256`, `RSTACK 256`). The array, as 16000 bytes (4000 cells)
with `ORG $6000` and `HEAPTOP $C0FF`, is a 536 byte BIN ("Filling 4000 cells at $6218 /
Last cell: 3999 / All 4000 cells check"). Loaded at $9000 and $7000 with L, two
programs run in turn with G from the monitor, as above.

### TURNKEY

TURNKEY name.FS compiles the file into native code, as INCLUDE does, but on its own:
only the ROM's words are seen, not the ones in the dictionary, and the dictionary is
left as it was (HERE too). It writes

- name.O, the object file: the compiled code and data, with a list of the places in them
  that hold an address of the program itself (for LINK to change), and the directives.
  Any extension the source file had is replaced: GAME.FS gives GAME.O.
- name.S, the same code and data as assembler source, on the 68000 (for vasm) and the
  65816 (for acme). See "The listing" below. The Z80's TURNKEY doesn't write it yet.

and prints the sizes:

    turnkey game.fs Compiled code 142 data 20 BSS 0 bytes, 10 addresses to relocate

While TURNKEY compiles, the data space is separate from the code: HERE, `,`, C, W, F,
ALLOT and ALIGN work on the data segment, CREATE's body is there, and BUFFER: takes
its memory from the BSS. A BUFFER: has memory while the file compiles, but what's
stored in it then isn't kept (it's 0 when the program starts); store into VARIABLEs and
CREATEd data instead.

The program runs the file's last definition: make that the main word. Small words are
compiled into the code that uses them, as always; everything else in the ROM (the
console, files, reals, graphics, HELP) is called where it is, so a program needs the
Forth ROM it was compiled with, and it checks that when it starts.

A file for TURNKEY must follow three rules:

- It must not run its program at its end (a last line like `main`, as a file you load
  with FO often has). TURNKEY compiles the file three times (once to measure it, then
  twice with the code, data and BSS at different addresses, to find the addresses in it
  by comparing the two), and that line would run the program while it compiles. Run it
  by hand after INCLUDE instead.
- It must define everything it uses, or INCLUDE what defines it: words already in the
  dictionary aren't seen.
- It must compile the same way each time, apart from where it is. A file that stores
  part of an address (`HERE 8 RSHIFT C,`) or anything that changes between runs (the
  time, RANDOM) into the dictionary while it compiles is refused ("compiles differently
  each time"). Doing those things when the program runs is fine.

An error in the file is shown as INCLUDE shows it (the word, the line number and the
line), and nothing is written.

### LINK

LINK name reads name.O and writes name, a BIN file (aux type ORG / 256) that loads and
runs at the file's ORG: the start (the ROM check and the program's parameters), then
the code, then the data, with all their addresses made right for where they'll be.
`addr LINKAT name` links it for addr instead of the ORG (the window then starts at addr
and still ends at HEAPTOP). Link it again for another place; the object doesn't change.

    link game Linked 312 bytes at $030000, memory to $CFFFFF

### Running it

RU name addr (or L, then G) loads the program and runs it. The start checks the Forth
ROM (another ROM: "This program needs another Forth ROM", and it returns), then sets
Forth up inside the program's window: the return stack at the top, the data stack under
it, the heap under that, the data moved to DATAORG if it has one, the BSS set to 0, and
HERE just past the BSS (so ALLOT and CREATE work). Then it runs the main word. When that
returns, or executes BYE, the program ends and goes back to whatever called it (the
filer, or the monitor's G). An error nothing CATCHes prints its message and ends it.

The dictionary you had (it stays in memory between runs of Forth, at $020000; $6000 on
the Z80) is kept if
the program's window is wholly above or below it. If the window covers it (the default
window, $010000-$CFFFFF, always does), the next FO starts with an empty dictionary.

### The listing (name.S)

name.S is the compiled program as assembler source, so you can read the code Forth made
(and change it, if you like). The equates at the top are the ROM routines it calls
(f_dot is `.`, f_cr CR, fz_dotq the routine behind ."), each with its word's name;
labels w_name are your words, Lnnnn the places code jumps to or points at. It's laid
out as if the three segments were together at the code's compile address: the code,
then the data (DC lines), then the BSS's labels as equates past the end (`L1234 equ
*+$000010`). It assembles back to exactly the bytes of the object's code and data:

    vasmm68k_mot -Fbin -m68000 -no-opt -o game.bin game.s      (68000)
    acme -f plain -o game.bin game.s                           (65816)

On the 65816 the BSS's labels come at the end as plain equates (`L1234 = $041A30`), and
TB is the bank the code was compiled in (acme's program counter is 16 bits). acme makes
64K at most, so a listing of a bigger program doesn't assemble whole.

### The object file

For other tools, name.O is (big endian on the 68000, little endian on the 65816):

| Offset | What |
|--------|------|
| +0     | "IMLO" |
| +4     | the CPU (1 68000, 2 65816, 3 Z80), the format (2), two zero bytes |
| +8     | the ROM's signature (two longs) |
| +16    | where the code was compiled, +20 its length |
| +24    | the main word's offset, +28 the newest header's offset (in the code) |
| +32    | the number of relocations |
| +36    | where the data was compiled, +40 its length |
| +44    | where the BSS was, +48 its length |
| +52    | ORG (0: none), +56 HEAPTOP, +60 DATAORG (0: none), +64 BSSORG (0: none) |
| +68    | DSTACK, +72 RSTACK |
| +76    | the code (padded to 4), the data (padded to 4), then the relocations |

A relocation is a long: bits 0-29 the offset (in the code and data as stored) of a
cell that holds one of the program's addresses, bits 30-31 what it points at: 0 the
code, 1 the data, 2 the BSS. LINK adds each segment's distance from where it was
compiled to where it runs.

On the Z80 every address is 2 bytes, so a relocation is just its offset (bits 0-15) and
its segment (bits 30-31). On the 65816 bits 0-23 are the offset and bits 24-29 say what's there: 0 a 3-byte
address, n an address the code loads in two halves (LDA #low ... LDA #high), the low
16 bits at the offset and the high 16 bits n bytes on. Bits 30-31 are as above.

### What TURNKEY needs

TURNKEY uses the free memory above the dictionary while it works, from the first 64K
boundary past HERE (two banks past it on the 65816) up to the heap: room for the code and data twice, the BSS once (the
two compiles share it), the object, and name.S. Each segment is rounded up to 64K, and
about 200K more is needed; "TURNKEY: not enough memory to compile it" says when it
doesn't fit. A 10MB BSS compiles from an empty dictionary on the 68000 and the 65816.

### SAVE

SAVE name saves the whole dictionary as a program that starts the Forth interpreter,
with every word in it there:

    SAVE name

It writes memory from $6000 (the Z80) or $020000 (the 68000 and 65816) to HERE as a BIN
file with that aux type; RU name runs it (that's RU's default address), and BYE leaves
it. An existing BIN file of the name is replaced; a file of another type isn't (MLI error
$4A). Like a linked program, it only runs with the ROM it was saved with. Don't RU it
from the filer while Forth is running (FILER inside Forth): it loads over the running
dictionary.


Working with files
------------------

Forth's file words (Forth 2012's File Access set: the list is in the Language reference)
work through the MLI, the IML's ProDOS-style file system (docs/mli.md). They're the same
on all three machines, and so are the examples below. Here's how they map onto the MLI:

- **Names** are ProDOS pathnames. A name without a leading / is looked up in the prefix,
  which you set in the filer (P /FORTH) or by giving full names. Case doesn't matter.
  Files are typed: CREATE-FILE makes a TXT file, or a BIN file if the access method has
  BIN in it (`w/o bin create-file`). It replaces a file of the same name and type. A file
  of another type isn't touched (MLI error $4A).
- **A fileid** is the MLI's reference number for the open file. Up to three files can be
  open at once in Forth, and each INCLUDE level holds one of them.
- **An ior** is 0, or the MLI's error number (docs/mli.md lists them). The usual ones:

  | Error | Meaning |
  |-------|---------|
  | $40 | bad pathname |
  | $42 | too many files open |
  | $44 | path not found |
  | $45 | volume not found |
  | $46 | file not found |
  | $47 | duplicate name |
  | $48 | disk full |
  | $4A | a file of another type is in the way |
  | $4C | end of file |

  An ior passed to THROW prints as a message, for example
  `MLI error $46 (file not found)`, and CATCH can catch it like any other error.
- **Access methods** (R/O, W/O, R/W) are accepted but not checked: every open file can be
  read and written.
- **Lines.** WRITE-LINE ends a line with a return ($0D), as the screen editor does.
  READ-LINE takes a return, a line feed, or both as a line's end, so Unix and DOS files
  read correctly. A line longer than the buffer comes back in pieces.
- **Positions and sizes** are unsigned doubles (ud): two cells. FILE-SIZE and FILE-POSITION return one, REPOSITION-FILE and RESIZE-FILE take one.
  Files can be up to 16MB.

**The usual pattern** is open, work, close. THROW turns every nonzero ior into an error,
so a word doesn't need to check each result:

    : wf  s" OUT.TXT" w/o create-file throw >r     \ the fileid on the return stack
          s" first line" r@ write-line throw
          s" second line" r@ write-line throw
          r> close-file throw ;

If an error happens between the open and the close, the file stays open (and holds one
of the three slots) until it's closed. Where that matters, CATCH the work and close the
file either way:

    : with-file ( xt fileid -- )      \ run xt ( fileid -- ), then close the file
          >r r@ swap catch  r> close-file drop  throw ;

**Reading lines.** READ-LINE returns the line's length, a flag that's false at the end
of the file, and an ior:

    create lbuf 256 allot
    : show ( c-addr u -- )            \ type a text file
          r/o open-file throw >r
          begin lbuf 256 r@ read-line throw while  lbuf swap type cr  repeat drop
          r> close-file throw ;
    : lines ( c-addr u -- n )         \ count its lines
          r/o open-file throw >r 0
          begin lbuf 256 r@ read-line throw nip while 1+ repeat
          r> close-file throw ;
    s" OUT.TXT" show  s" OUT.TXT" lines .

**Appending.** Open the file (or make it if it isn't there), move to its end, write:

    : open-log ( -- fileid )
          s" LOG.TXT" r/w open-file
          if drop s" LOG.TXT" w/o create-file throw then ;
    : log ( c-addr u -- )             \ add a line to LOG.TXT
          open-log >r
          r@ file-size throw r@ reposition-file throw
          r@ write-line throw  r> close-file throw ;
    s" started" log

**Blocks of bytes.** READ-FILE returns how many bytes it read: fewer than asked at the
end of the file, and 0 after it. This copies a file 1K at a time (the copy is a BIN file):

    create cbuf 1024 allot
    : copy-file ( c-addr1 u1 c-addr2 u2 -- )     \ from the first name to the second
          w/o bin create-file throw >r
          r/o open-file throw
          begin dup cbuf 1024 rot read-file throw ?dup while
                cbuf swap r@ write-file throw
          repeat
          close-file throw  r> close-file throw ;
    s" LOG.TXT" s" LOG.BAK" copy-file

**A whole file in memory.** FILE-SIZE says how much to ALLOT:

    : slurp ( c-addr u -- addr n )   \ the file's bytes, at HERE (kept: they're ALLOTted)
          r/o open-file throw >r
          r@ file-size throw drop    \ (the size's low cell)
          here swap 2dup r@ read-file throw nip  dup allot
          r> close-file throw ;
    s" LOG.TXT" slurp type

On the Z80 that's limited by the dictionary's free space (UNUSED); on the 68000 and
65816, by the megabytes above HERE.

**The heap.** ALLOCATE takes memory while a program runs, without making it part of the
dictionary: `u ALLOCATE` leaves the address of u bytes and an ior of 0, or 0 and -59 if
there's no room. FREE gives a block back, and RESIZE makes one bigger (moving it and its
data if it has to; it keeps its place if it already fits):

    : slurp2 ( c-addr u -- addr n )  \ the file's bytes, in a block FREE gives back
          r/o open-file throw >r
          r@ file-size throw drop  dup allocate throw  swap
          2dup r@ read-file throw nip
          r> close-file throw ;
    s" LOG.TXT" slurp2  over swap type  free throw

The heap is the free memory above HERE: blocks are taken from its top down, so the
dictionary and the heap grow toward each other, and UNUSED is the space between them.
Each block has 8 bytes of header in front of it (its size, rounded up to 8, and a mark).
A freed block joins any free block next to it, and the lowest one goes back to the free
memory, so a heap that's all freed is empty again. FREE of anything that isn't a block in
use (freed already, or never allocated) is ior -60, and RESIZE of one is -61; neither
changes anything. ALLOCATE leaves 256 bytes between HERE and the heap (512 on the Z80,
whose dictionary checks are a page at a time). FO, COLD and a program's start empty the
heap.

**Records.** Fixed-size records go anywhere in a file with REPOSITION-FILE. UM*
gives the position as the double it takes:

    16 constant /rec   create rec /rec allot
    : rec-pos ( n -- ud )         /rec um* ;
    : put-rec ( n fileid -- )     >r rec-pos r@ reposition-file throw
                                  rec /rec r> write-file throw ;
    : get-rec ( n fileid -- )     >r rec-pos r@ reposition-file throw
                                  rec /rec r> read-file throw drop ;
    s" DATA.BIN" r/w bin create-file throw value data
    rec /rec blank  s" first" rec swap move   0 data put-rec
    rec /rec blank  s" second" rec swap move  1 data put-rec
    0 data get-rec  rec /rec -trailing type           \ first
    data close-file throw

**Handling errors yourself.** Look at the ior instead of throwing it:

    : try-open ( c-addr u -- )
          r/o open-file ?dup if ." can't open it: MLI error $" hex . decimal drop exit then
          ." opened " close-file throw ;
    s" NOFILE" try-open               \ can't open it: MLI error $46

DELETE-FILE and RENAME-FILE take names. RENAME-FILE renames within a directory, as the
MLI does. Anything else, such as directories, catalogs or file types, is the filer's job:
use FILER (Q comes back to Forth) or CAT.


Working with strings
--------------------

Forth has no string type. A string is a block of characters (bytes) somewhere in memory,
and words work on it through two numbers on the stack: its address and its length
(`c-addr u`). Nothing marks where it ends, and nothing stops a word from writing past its
end, so keep track of how big each buffer is.

**Representations:**

- **c-addr u**, the address and the length on the stack. Almost every word uses this
  form: TYPE, COMPARE, SEARCH, the file words, and the words below.
- **A counted string:** a length byte, then up to 255 characters. C" text" compiles one,
  WORD returns one, and COUNT ( c-addr -- c-addr+1 u ) turns one into c-addr u. It's the
  usual way to keep a string in a variable-like buffer, because the length goes with it.
- **A C string:** the characters, then a zero byte. Forth itself and the MLI don't use
  them, but three words handle them for programs that do: ZCOUNT ( z -- c-addr u ) turns
  one into c-addr u (the bytes before the 0), ZTYPE ( z -- ) prints one, and ZACCEPT
  ( c-addr n -- u ) reads a line from the keyboard as ACCEPT does and puts a 0 after it.
  ZACCEPT's n is the buffer's size with the 0 included, as with C's fgets: it reads at
  most n-1 characters, so the 0 always fits (an n under 1 reads and stores nothing, and
  gives 0). To make one yourself, write the characters, then a 0.

        create name 40 allot
        name 40 zaccept drop      \ type a line: it goes in name, with a 0 after it
        name ztype                \ print it back
        name zcount nip .         \ its length

**Where strings live:**

- `S" text"` in a definition compiles the text into the definition. It's there for good,
  and each run of the word gives the same address. Don't change it.
- `S" text"` typed at the keyboard (interpreting) goes into one of two buffers, used in
  turn. It survives the next S" but not the one after, so copy what you want to keep.
  The buffers hold 256 characters each.
- WORD's buffer, the pictured number buffer (<# ... #>) and PAD are reused by the words
  that use them. Copy results out of them.
- Your own buffers: `create name 256 allot` (or `256 buffer: name`) reserves space in the
  dictionary for as long as the word exists.

**The C library (string.h), word by word:**

| C | Forth |
|---|-------|
| `strlen(s)` | the u of c-addr u (COUNT gives it for a counted string, ZCOUNT for a C string) |
| `puts`, `fputs(s, stdout)` | TYPE ( c-addr u ), or ZTYPE ( z ) for a C string |
| `fgets(s, n, stdin)` | ZACCEPT ( c-addr n -- u ): a line, with a 0 after it (ACCEPT for c-addr u, without the 0) |
| `strcpy`, `memcpy`, `memmove` | MOVE ( from to u ), safe when the two overlap. CMOVE and CMOVE> copy upward and downward |
| `strcmp`, `memcmp` | COMPARE ( c-addr1 u1 c-addr2 u2 -- -1/0/1 ) |
| `strstr` | SEARCH ( c-addr1 u1 c-addr2 u2 -- c-addr3 u3 flag ): flag true and the rest of the string from the match, or false and the whole string |
| `strchr` | SCAN (below) |
| `strncpy`, a substring | /STRING ( c-addr u n -- c-addr+n u-n ) drops n from the front; `u min` (or `n min`) cuts the length |
| trimming | -TRAILING drops spaces at the end; SKIP (below) drops them at the front |
| `memset` | FILL ( c-addr u char ), ERASE (zeros), BLANK (spaces) |
| `strcat` | $+! (below) |
| `atoi`, `strtol` | >NUMBER, or STR>N (below) |
| `itoa`, `sprintf("%d")` | <# #S #> (N>STR below), or . to print directly |
| `toupper` on a string | UPCASE (below) |

**A small string library.** These definitions work on all three Forths. $! and $+! keep
counted strings in 256-byte buffers:

    : $! ( c-addr u $ -- )       \ strcpy: set the counted string $ (up to 255)
          >r 255 min dup r@ c! r> char+ swap move ;
    : $+! ( c-addr u $ -- )      \ strcat: add to its end (it stops at 255)
          >r r@ c@ 255 swap - min  r@ count + swap dup >r move
          r> r@ c@ + r> c! ;
    : scan ( c-addr u c -- c-addr' u' )    \ strchr: from the first c (u' = 0: none)
          >r begin dup while over c@ r@ <> while 1 /string repeat then r> drop ;
    : skip ( c-addr u c -- c-addr' u' )    \ past the leading c's
          >r begin dup while over c@ r@ = while 1 /string repeat then r> drop ;
    : upcase ( c-addr u -- )               \ in place
          over + swap ?do
            i c@ [char] a [char] z 1+ within if i c@ 32 - i c! then
          loop ;
    : str>n ( c-addr u -- n )    \ the digits at the front, in BASE (no sign)
          0. 2swap >number 2drop d>g ;
    : n>str ( n -- c-addr u )    \ in the pictured number buffer: copy it to keep it
          dup abs g>d <# #s rot sign #> ;

Using them:

    create name 256 allot   create greeting 256 allot
    s" Ada" name $!
    s" Hello, " greeting $!  name count greeting $+!  s" !" greeting $+!
    greeting count type                       \ Hello, Ada!
    s" key=value" char = scan 1 /string type  \ value
    s"    padded   " bl skip -trailing type   \ padded
    s" 1234" str>n 1+ .                       \ 1235
    -567 n>str greeting $!  greeting count type

**Splitting a string** (as strtok does), with SCAN:

    : fields ( c-addr u -- )     \ print each comma separated field on its own line
          begin dup while
            2dup [char] , scan  2swap drop  2 pick over - type cr
            dup if 1 /string then
          repeat 2drop ;
    s" red,green,blue" fields

**Building text** for a file or the screen: make it in a buffer with $! and $+!, then
use `count`. For example, to write a numbered line to a file:

    : numbered ( n fileid -- )
          >r n>str greeting $!  s" : " greeting $+!  name count greeting $+!
          greeting count r> write-line throw ;

Two cautions:

- MOVE, FILL and the words above trust the lengths you give them. Writing past a
  buffer's end overwrites whatever comes next in memory. $! and $+! stop at 255
  characters, but they assume a 256-byte buffer.
- Words that read strings never change them, except UPCASE and anything else that
  stores into the string. Don't use those on an `S" text"` inside a definition, because
  that would change the definition.


How it works
------------

This is the Z80's Forth; the 68000's and 65816's work the same way with their own
instructions.

### Registers

    DE:HL  the top of the data stack (TOS), always in registers: HL the low 16 bits,
           DE the high 16
    IX     the data stack pointer: (IX) is the second item, 4 bytes, its low byte
           first; the stack grows down
    SP     the return stack: CALL and RET use it, so it holds return addresses,
           DO loop frames and >R values (a cell is 4 bytes there too)
    A, BC, IY, the flags and the alternate registers are free in every word

So DUP stores DE:HL at IX-4, DROP loads DE:HL from (IX), and + adds the second item to
DE:HL. Every cell is 32 bits, an address too: one above $FFFF is error -9 wherever an
address is used (@, !, MOVE, TYPE, a file buffer ...). S@ and S! read and write 16 bits.

### The dictionary

Each word is a header followed by its code:

    +0       link: the header of the word before (0 ends the list)
    +2       flags and length: $80 immediate, $40 compile only, $20 hidden
             (a definition being compiled); length 1-31
    +3       the name, in upper case
    +3+len   the inline length: the number of code bytes COMPILE, copies (0: it
             compiles a CALL)
    +4+len   the code. The execution token (xt) is this address.

The kernel's 347 words are a list in the ROM (bank $7C), and the dictionary in RAM links
to its newest word. FIND searches the RAM words first, newest first, then the ROM. A
kernel word's xt is always in the core bank at $2000-$3FFF: a word whose code is in
another bank has a 6 byte stub there (CALL far / the bank / its address), so an xt works
from anywhere.

### Compiling

`:` makes a header (hidden until `;`) and starts compiling at HERE. Each word in the
definition compiles one of three ways:

- An inline word (its inline length isn't 0) is copied: DUP, 1+, INVERT, @ and the like
  become a few instructions. These are the small, common words, and the return stack
  words (>R R> R@ 2>R 2R> I J UNLOOP), which must be inline because a CALL would push its
  own return address on top of the return stack.
- A constant, a variable or anything CREATEd (code CALL DUP / LD HL,lo / LD DE,hi)
  compiles as a literal.
- Anything else compiles CALL xt.

A literal n compiles CALL DUP / LD HL,low / LD DE,high (9 bytes). After a literal whose
high 16 bits are 0 (an address, a small number), the compiler folds the next word into it
where it can (a peephole optimisation):

    n @    ->  CALL DUP / LD HL,(n) / LD DE,(n+2)        (a variable's value)
    n !    ->  LD (n),HL / LD (n+2),DE / CALL DROP
    n +    ->  LD BC,n / ADD HL,BC / JR NC,$+3 / INC DE
    n -    ->  LD BC,n / OR A / SBC HL,BC / JR NC,$+3 / DEC DE
    n F@   ->  CALL DUP / LD HL,n+4 / LD BC,-8 / ADD IX,BC / PUSH IX / POP DE /
               LD BC,8 / LDIR / LD HL,(n) / LD DE,(n+2)
    n F!   ->  LD (n),HL / LD (n+2),DE / PUSH IX / POP HL / LD DE,n+4 / LD BC,8 /
               LDIR / PUSH HL / POP IX / CALL DROP

    n S+   ->  LD BC,n / ADD HL,BC / LD DE,0           (any n: its low 16 bits)
    n S-   ->  LD BC,n / OR A / SBC HL,BC / LD DE,0

so `count @ 1+ count !` is eight instructions, and `x F@` and `x F!` (an FVARIABLE) skip
the call into the reals bank. The fold is never made across a place that's jumped to (a
THEN or BEGIN between the literal and the word).

**Constant folding.** The compiler remembers the last three literals it compiled, if they
follow one another. When one of these words comes after literals, it isn't compiled: it
runs, there and then, on the literals' values, and the literals are taken back out and
its answer compiled as one literal instead:

    after two literals:  + - * AND OR XOR LSHIFT RSHIFT = <> < > U< U> MIN MAX S+ S- S*
    after one literal:   NEGATE INVERT 1+ 1- 2* 2/ CELLS CELL+ ABS 0= 0<> 0< 0>
                         SNEGATE S1+ S1-

So `25 35 +` compiles exactly as `60` does, `3 CELLS 1+ NEGATE` as `-13`, and
`table 3 CELLS +` as the one address table+12. That address then folds with what
follows, so `table 3 CELLS + @` is a single fetch from table+12. The answer is the CPU's
own (the word itself runs), so a folded word gives the same answer it would at run time.
/ and MOD aren't folded (dividing by 0 would be an error while compiling).

Two literals followed by ! store the one in the other directly: `5 count !` compiles as
LD HL,5 / LD (count),HL / LD HL,0 / LD (count+2),HL (the second LD HL is left out when
the two halves are the same). On the 68000 it's one MOVE.L #5,count; on the 65816 LDA #5
/ STA count / LDA #0 / STA count+2. A run of literals folds as far as it can:
`5 count 4 + 4 - !` is the same code as `5 count !`.

The 68000 and 65816 compilers make the same folds. On the 68000 `n F@` is four MOVE.Ls
with absolute addresses (and `n F!` the same, the other way); on the 65816 each is six
LDA/STA pairs with long addresses, and the data stack pointer moved once. `n S+` is
ADDI.W #n,D7 / ANDI.L #$FFFF,D7 on the 68000, and CLC / LDA 0,X / ADC #n / STA 0,X /
STZ 2,X on the 65816 (S- the same with SUBI.W, or SEC and SBC). The 65816's stack
accesses are absolute indexed (3 bytes each), never direct page: X is the stack's
address in the data bank, so the stack can be in any bank.

Control structures compile to jumps:

    IF          CALL zpop / JP Z,then      (zpop: test TOS, drop it)
    ELSE        JP then
    BEGIN ... UNTIL   CALL zpop / JP Z,begin
    AGAIN, REPEAT     JP begin
    DO          CALL do                    (pushes a loop frame)
    LOOP        CALL loop / JP NZ,body     (+LOOP likewise)
    ?DO         CALL qdo / JP Z,end
    LEAVE       POP BC (4 times) / JP end
    OF          CALL of / JP NZ,next

IF, UNTIL and WHILE right after a comparison (= <> < > U< U> 0= 0<> 0<) don't make a flag
and then test it: the comparison is compiled as a test straight into the jump. On the
Z80 `a b < IF` is CALL fz_tlt / JP NC,then (fz_tlt compares, drops both and leaves the
answer in carry). On the 68000 it's CMP.L (A5)+,D7 / MOVEM.L (A5)+,D7 / BGE.W then
(MOVEM drops the second item without touching the flags), and after a literal `x 10 <
IF` is MOVEQ #10,D0 / CMP.L D0,D7 / MOVEM.L (A5)+,D7 / BGE.W. On the 65816 the test leaves
the answer in carry, INX drops the items (it doesn't change carry), and BCS or BCC jumps
over the JML; after a literal the comparison uses it as immediates (`c 13 = IF` is LDA
0,X / EOR #13 / BNE / LDA 2,X / EOR #0 / CMP #1 / INX x4 / BCC *+6 / JML then). As with
the other folds, it isn't made across a place that's jumped to.

A DO loop's frame on the return stack is two cells: the index minus the limit plus
$80000000 on top, and the limit plus $80000000. I adds them. A loop ends when adding the
step to the first cell overflows, which is exactly Forth's rule for crossing the boundary
between limit-1 and limit, in either direction for +LOOP.

`;` compiles a RET. If the definition's last word was compiled as a CALL, that CALL
becomes a JP (a tail call): it saves a return stack slot and the time of a RET. So a
RECURSE at the end of a definition is a loop that doesn't use the return stack. (One
consequence: a word called last in a definition that does R> DROP to "exit its caller"
exits one level further than without the JP. Standard code doesn't do that.)

CREATE compiles CALL DUP / LD HL,body / LD DE,0 / RET / NOP / NOP (12 bytes), and DOES>
turns the RET and the NOPs into JP to the code after DOES>. A word CREATEd and then given
DOES> is no longer inlined.

VALUE compiles CALL DUP / LD HL,(body) / LD DE,(body+2) / RET followed by the value: TO
compiles stores into the body. DEFER compiles JP action; IS changes the JP.

### Running

Interpreting, the text interpreter calls each word's xt, then checks the stacks: an
empty data stack popped (Stack underflow), more than 190 or so items (Stack overflow), or
the return stack within 32 bytes of its end (Return stack overflow). Compiled code runs
with no checks at all (that's where the speed comes from). A runaway recursion that isn't
a tail call overruns the return stack, then Forth's variables, and the machine crashes;
the monitor's reset (Ctrl-Alt-End in the consoles) gets you back.

### The ROM

The kernel is too big for the Z80's two 8K ROM windows, so it's in banks, made by
zfgen.py from the sources (zfgen.py also checks that every word the 65816 Forth has is
here, and that no bank refers to another's labels):

    $7B  zforth.z80  the core, at $2000-$3FFF all the time Forth runs: the entries,
                     the small words compiled code calls or inlines, the run time
                     pieces, CATCH and THROW, and a stub for every banked word
    $7C  zfh.z80     the word list (headers), FIND, WORDS
    $7D  zfa.z80     the interpreter and the compiler
    $7E  zfn.z80     numbers, arithmetic, doubles, the console, strings, tools
    $7F  zff.z80     files, INCLUDE, SAVE, TURNKEY and LINK, the IML words
    $74  zfr.z80     reals
    $75  zfg.z80     graphics
    $76  zfx.z80     HELP

The banks other than the core are paged in at $4000-$5FFF, one at a time, by the stubs:
a call into a bank pages it in, calls the code there and puts the bank that was there
back, keeping every register and the flags. CATCH saves the $4000 bank and THROW puts it
back. The vector at $0030 pages in banks $7B and $7C, like the other vectors
(docs/z80-rom-enlargement.md). While Forth runs, the MLI's vector pages the MLI in at
$2000 for each call, and EDIT, FILER and CAT use their vectors, so the core is paged out
only inside those calls. HELP's text is in the Z80's ROM at $FD0000, outside the banks;
HELP reads it by DMA.

The core starts with a jump table and its signature:

    $2000  JP cold      (the vector's entry: HL = a counted path or 0)
    $2003  JP image     (a saved program's entry)
    $2006  the kernel's signature: the address of its end, and of its newest
           word's header (a saved program compares these with its own copy)
    $200A  "IMLFORTH"
    $2012  JP prog      (a linked program's start: HL its parameters, BC where it
                        starts)


Memory
------

    $6000-$606F  the image stub: the code at the start of a saved program (it
                 pages the kernel in, checks the signature, calls $2003, pages
                 the banks back)
    $6070-$607F  the image header: the signature the program was saved with
                 ($6070, $6072), HERE ($6074), the newest word ($6076), the word
                 a saved program runs ($6078; 0)
    $6080-$C0FF  the dictionary (about 24K); EDIT's buffer, and a gradient's
                 colour table (771 bytes), above HERE
    $C100-$C3FF  three line buffers, one for each INCLUDE level (256 each)
    $C400-$CFFF  three 1K I/O buffers: up to three files open at once
    $D000-$D0FF  the keyboard's input line
    $D100-$D2FF  two buffers for S" while interpreting (256 characters each)
    $D300-$D39F  two pathnames for the MLI
    $D3A0-$D49F  WORD's buffer
    $D4A0-$D4EF  the file EDIT edits next
    $D540-$D57F  reals: text in and out
    $D580-$D67F  HELP: a piece of the help text
    $D680-$D77F  pictured numbers (<# ... #>), built down from $D780
    $D780-$D7FF  PAD
    $D800-$D9FF  the kernel's variables (graphics and HELP have theirs here too)
    $DA00-$DA3F  more of them: HERE and the newest word (a linked program never
                 touches the image header), where the stacks are, TURNKEY's
    $DA40-$DCFF  the data stack (176 cells)
    $DD00-$DFFF  the return stack
    $E000-$FFFF  as always: the soft switches, the system RAM (the MLI, the filer
                 and the editor use theirs; Forth uses none, but HELP borrows the
                 MLI's DMA block)

$6000-$DFFF is the Z80's user RAM, through the four memory windows. Forth expects the
windows mapped onto themselves, as they are at reset. A program may remap the $6000,
$8000 and $A000 windows while it runs (to reach memory above 64K), as long as its own
code and data aren't in them, but not the $C000 window: Forth's stacks and buffers are
there. (The video windows, IO_Z80_ACROM, swap the $C000 window too, so Forth can't use
them; the graphics words draw with the blitter instead.)

The soft switches are memory, so C@ and C! reach them: $E011 C@ is the text color,
$E000 C@ the number of keys waiting, and so on (memio_driver.h, docs/mouse.md,
docs/audio.md: subtract $DFFC00 from a switch's address and add $E000).


Errors
------

Errors are exceptions: THROW with a number, which CATCH can catch. An error nothing
catches prints a message, empties the data stack, takes out a definition that was
being compiled, and goes back to the keyboard. Inside a linked program, it prints the
message and the program ends.

    -1   ABORT                 (no message)
    -2   ABORT" message        (the message)
    -3   Stack overflow
    -4   Stack underflow
    -5   Return stack overflow
    -8   Dictionary full
    -9   Invalid memory address  (on the Z80: an address above $FFFF)
    -10  Division by zero
    -11  Result out of range
    -13  name ?                (an undefined word)
    -14  name is compile only
    -16  Name expected
    -19  Name too long         (31 characters at most)
    -21  DEFER not set
    -22  Control structures don't match
    -23  Address alignment     (68000 only)
    -24  Invalid number        (out of range for its type; a coordinate out of range)
    -28  User interrupt        (Esc during SPACES, or the padding of .R U.R D.R UD.R)
    -32  Not a VALUE or a DEFER
    -42  Real division by zero
    -43  Real result out of range   (F>D, F>G)
    -46  Invalid real
    -256 INCLUDE nested too deep
    -258 Definition too long
    -260 Not in a graphics mode
    1-255  MLI error $xx (file not found) ...: the ProDOS error from the MLI
           (docs/mli.md); the file words return these as their ior

Any other number prints "Error n".


Differences from Forth 2012
---------------------------

- Cells and addresses are 32 bits (on the Z80 an address must be below $10000).
  Characters are bytes. CHARS does nothing; ALIGN and ALIGNED round up to an even
  address on the 68000 and do nothing on the Z80 and the 65816.
- /MOD, / and MOD divide symmetrically (SM/REM). FM/MOD is there for floored division.
- File names are ProDOS pathnames (the prefix applies to partial ones). WRITE-LINE ends a
  line with a return; READ-LINE (and INCLUDE) takes a return, a line feed or a return
  and a line feed as the end of a line. A fileid is the MLI's reference number, and an ior
  is 0 or the MLI's error code. The file access method (R/O, W/O, R/W) isn't checked;
  BIN makes CREATE-FILE make a BIN file instead of TXT.
- At most three files are open at once (each INCLUDE level counts as one).
- READ-LINE treats a line longer than the buffer as several lines.
- Words that aren't here: SAVE-INPUT RESTORE-INPUT, FILE-STATUS INCLUDE? REQUIRE REQUIRED, S\" [COMPILE] CONVERT EXPECT SPAN, the
  floating point stack (reals share the data stack), locals (HELP LOCALS says what to use
  instead), memory-allocation and
  search-order word sets (but FIND), SEE, FORGET (use MARKER).
- ENVIRONMENT? answers false to everything.
- A trailing tail call (see How it works) changes what R> DROP does in a word called
  last.
- MS counts the clock's milliseconds ($E0A8): it's accurate to a millisecond.


Numbers, reals, graphics and HELP
---------------------------------

All three Forths have these.

**Cells and numbers.** A cell is 32 bits; a double is 64 bits (two cells, the high cell on
top); a real is an 80 bit floating point number (three cells). A suffix on a number says
its type, in any base:

    123        a cell (32 bits, signed)
    123U       unsigned 32 bit (0..4294967295)
    123S       a short: 16 bits (-32768..65535), the high 16 bits 0 (-2S is
               65534); S alone
    123L       a signed 64 bit double
    123UL      an unsigned 64 bit double (LU too)
    1.5E3 2R   an 80 bit real: an E exponent or an R suffix
    100000.    a double, the standard way (a point at the end)
    $FFFFFFFFUL  a suffix works in hex too (U and L are never digits; nor is S)

A number out of range for its type is error -24. Reals are read only in decimal.

**Shorts** are 16 bit values: on the stack a cell whose high 16 bits are always 0, in
memory 2 bytes. S@ ( addr -- s ) reads 16 bits (the high 16 bits 0), S>G turns a short
into a signed single ($FFFE S>G is -2), S! ( n addr -- ) writes the low 16 bits, and
SVARIABLE name makes a 2 byte variable for them. The S suffix (`-2S` is 65534) and C>S
make shorts too. W@ and W! are the same as S@ and S!. S+ S- S* S/ SMOD SNEGATE S1+ S1-
do 16 bit arithmetic on shorts:
they use only the low 16 bits of what they're given, and their answer is 16 bits with
the high 16 bits of the cell 0 (`$FFFF 2 S+` is 1). S/ and SMOD treat their two shorts
as signed 16 bit numbers and divide like / and MOD. S+ and S- compile as 16 bit code
(on the 65816 one CLC / LDA / ADC / STA, and STZ for the high half).

**Doubles** have the full set of words: D+ D- D* D/ DMOD D/MOD UD/MOD DNEGATE DABS
DMAX DMIN D2* D2/ M+ D0= D0< D= D<> D< D> DU<, and D. D.R UD. UD.R to print them.
In memory a double takes 8 bytes: 2VARIABLE name makes a variable for one, 2! stores
it, 2@ fetches it, 2CONSTANT names one and 2LITERAL compiles one:

    2variable big  $c0edbabedeadbeefUL big 2!  big 2@ hex ud. decimal

**Locals.** There's no locals word set. Keep a word's values on the stack, on the return
stack for a moment (>R R@ R>), or in a VARIABLE or VALUE defined just before the word
(HELP LOCALS has examples of each).

**Reals.** A real takes three cells on the data stack (12 bytes in memory: the FPU's 10
byte form, then 2 zero bytes). It shares the stack with cells and doubles. The ordinary
stack words don't know a real is three cells, so use FDUP FDROP FSWAP FOVER FROT FNIP.
The FPU (README "Floating point") does the arithmetic:

    2e0 fsqrt f.                       \ 1.414213562373095
    : hyp ( r1 r2 -- r3 )  fdup f* fswap fdup f* f+ fsqrt ;
    3e0 4e0 hyp f.                     \ 5
    fvariable total  0e0 total f!
    1.5e0 total f@ f+ total f!  total f@ f.
    pi 4e0 f/ fsin f.                  \ 0.70710678118654752
    7 g>f 2e0 f/ f.  10 g>f 3e0 f/ f>g .
    8 set-precision  pi f.             \ 3.1415927

The words are F+ F- F* F/ F** FNEGATE FABS FSQRT FLOOR FCEIL FTRUNC FROUND FSIN FCOS
FTAN FASIN FACOS FATAN FLN FEXP FLOG PI, the comparisons F= F< F> F0= F0< FMAX FMIN,
F@ F! F, FVARIABLE FCONSTANT FLITERAL FLOAT+ FLOATS FALIGN FALIGNED, the conversions G>F
D>F F>G F>D >FLOAT, and the output words F. FS. FE. F.R PRECISION SET-PRECISION. F.
prints PRECISION (at first 17) significant digits in the shortest form. FS. always uses an
exponent. F.R ( r n -- ) prints n digits after the point.

**Graphics.** The graphics words draw as BASIC's graphics statements do. On the 68000 and
65816 both use the system ROM's graphics (docs/mouse.md, "Graphics"); the Z80 Forth has
its own copy of the same routines (bank $75), which draw with the blitter, and makes the
same pictures pixel for pixel. GR ( mode -- ) picks a graphics mode and clears it. Modes 0-3 have colours 0-15; modes 4-6 have 4096 colours ($RGB).
TEXT ( mode -- ) goes back to a text mode (8, 9 or 10). Coordinates are cells, and
anything off the screen is left out; on the Z80 they must be -8192 to 8191 (error -24).
An error while a graphics mode is showing switches back to text so the message can be
read. On the Z80 a gradient needs 771 bytes free above HERE for a colour table, and it
takes its time: about 2 seconds for the whole of a mode 4 screen.

    4 gr                                   \ 120 x 68, 4096 colours
    $f00 grcolor  0 0 119 67 line          \ a red diagonal
    $0f0 grcolor  10 10 50 40 fillrectangle
    0 0 119 67 $00f $ff0 270 gradrectangle \ blue at the left to yellow
    $fff grcolor  5 30 s" Hello" drawtext
    key drop 9 text

The words are GR TEXT GRCLS SCRW SCRH GRCOLOR GRCOLOR@ PLOT LINE RECTANGLE
FILLRECTANGLE CIRCLE FILLCIRCLE GRADRECTANGLE GRADCIRCLE DITHER DRAWTEXT TEXTWIDTH, and
the page words VIEWPAGE DRAWPAGE GRPAGE VIEWPAGE@ DRAWPAGE@. Draw on one page while
showing another, then switch, for animation without flicker.

**The mouse, the frame counter and random numbers** (HELP GAMES). These words reach
the I/O page on every CPU (at $DFFC00 on the 68000 and the 65816, at $E000 on the
Z80), so a game needs no addresses:

    MOUSE-REL ( flag -- )     relative mouse mode on or off (docs/3d.md): the console
                              hides the pointer and counts its motion. Esc, or the
                              window losing the focus, turns it off.
    MOUSE-DXY ( -- dx dy )    the motion since the last MOUSE-DXY, in screen pixels
    MOUSE-BUTTON ( -- n )     the last button pressed (1 left, 2 middle, 3 right, 4 and
                              5 the wheel; 0 none); it empties the event queue
    FRAMES ( -- u )           frames the console has shown, 0-65535 (0 and unchanging
                              with a console that doesn't count them, such as tconsole)
    RANDOM ( u -- n )         0 to u-1
    RANDOMIZE ( u -- )        the same seed, the same numbers; 0 (as Forth starts)
                              takes a seed from IO_RANDBYTE

docs/examples/ricochet.fs is a whole game: a paddle and 48 bricks in mode 4, the mouse
moving the paddle, faster waves. Its ball and paddle are drawn where they move, not
the whole screen each frame, and it times itself by the clock (it counts the frames a
second first), so it plays at the same speed on every CPU and console. make copies it
to /FORTH/RICOCHET.FS on vol0: FO /FORTH/RICOCHET.FS, then MAIN, plays it.

**HELP.** Forth has its own help, as BASIC does:

    HELP              the topics (STACK, ARITHMETIC, FILES, REALS, GRAPHICS ...)
    HELP topic        a topic: an introduction and its words
    HELP word         one word: its stack effect, what it does, an example

A long entry stops at each screenful with "-- more --": any key goes on, and Esc stops.
The text is forthhelp.txt, which make turns into forthhelp.bin. The 68000 and 65816
servers load it into ROM bank $FB; on the Z80 it's in zromx.bin at $FD0000. HELP lists
every word in the kernel: make checks that each one has an entry.


**The serial ports** (HELP SERIAL, docs/serial.md). A port is 0-3: the Linux tty the
console was given for it. SER-OPEN? ( port -- flag ), SER-SETUP ( baud frame flow port -- ),
SER-EMIT ( c port -- ), SER-TYPE ( c-addr u port -- ), SER-KEY? ( port -- u ),
SER-KEY ( port -- c ) and SER-READ ( c-addr u port -- u2 ). A word that waits stops for
Esc, and throws -37 if the port isn't open. docs/examples/term.fs is a small terminal
written with them.


The 68000 and 65816
-------------------

The 68000's Forth (forth68.s) and the 65816's (forth816.a) are the Z80's Forth on a bigger
machine. A program written for one runs on the others unchanged, unless it depends on
addresses above $FFFF (not on the Z80), byte order or alignment (below). Everything
earlier in this document holds for them, except for what this section says.

**Starting and leaving.** Use FO in the monitor or the filer, as on the Z80; the program
entries are in "Starting Forth". The banner gives the free dictionary space,
`IML Forth  13467392 bytes free` (68000). BYE returns, and COLD empties the dictionary.

**Memory** is flat: addresses are 24 bits, and code, data, strings and buffers can be
anywhere and any size (the 65816 Forth crosses its 64K banks freely).

Forth keeps nothing of its own in banks $01-$CE. Its variables and buffers are in bank
$DE, the system's bank (Forth and BASIC never run together, so leaving Forth means a cold
start of BASIC). Its stacks are at the top of its window, just below $D00000. Bank $01
($010000-$01FFFF) is free RAM.

| 68000 | 65816 | What |
|-------|-------|------|
| $DE6000-$DE61FF | $DE6000-$DE61FF | the kernel's variables |
| | $DE6200-$DE623F | the MLI call, the system ROM's parameter block, EDIT's call |
| $DE6400-$DE7DFF | $DE6400-$DE7DFF | the input line, pathnames, WORD's and S"'s buffers, PAD, line buffers, 3 I/O buffers |
| $CF8000-$CFBFFF | $CFC000-$CFFFEF | the data stack |
| $CFC000-$CFFFFF | $008040-$00DFFF | the return stack |
| | $000900-$0009FF | the direct page (its work registers) |
| $020000-$0200FF | $020000-$0200FF | the image header: the stub a saved program starts with, HERE and the newest word as saved |
| $020100-$CF7FFF | $020100-$CFBFFF | the dictionary, about 13MB; EDIT's buffer above HERE |
| $FF4000-$FFFFFF | $FF4000-$FFFFFF | the kernel (ROM) |
| $FB0000-$FBFFFF | $FB0000-$FBFFFF | HELP's text (ROM) |

The 65816 needs its return stack in bank 0 (the hardware's S), so only that stays
low. Its data stack can be in any bank: X is the stack's address in the data bank
register's bank, which is the data stack's bank while Forth runs.

The 65816's return stack begins just below the caller's stack when that is in
$9000-$DFFF. That covers the monitor and BASIC, whose stacks are at $DFFF, so their frames
are kept. Called from anywhere else (a program RU runs, with its stack in page 1), the
return stack begins at $BFFF, which leaves $C000-$DFFF to the filer and monitor
underneath.

**Saving and compiling programs.** SAVE works as on the Z80, but saves memory from
$020000 to HERE; RU loads such a file at $020000 (the 68000 and 65816 filers' default)
and runs it. TURNKEY and LINK are described in Compiling programs: here they also write
name.S. On the 68000 a linked program's memory is its own window (ORG to HEAPTOP, from
$010000); while Forth runs, HERE and the newest word are kept with its variables in bank
$DE, and copied to the image header after each line and by BYE and SAVE. A saved or linked program is 68000 or
65816 code, so it runs only on the CPU, and the kernel, it was made with. Elsewhere it
prints "This program needs another Forth ROM". On the 65816 a saved program's first
code (the stub at $020000), like a linked program's start, assumes nothing about how
it's called: it saves
the caller's P and mode, switches to native mode with 16 bit registers and binary
arithmetic, checks the ROM using long addresses only, then sets up D, DB and its own
stacks. It can be called with JSL from native or emulation mode, in any register width,
even with decimal mode on, and it returns (RTL) with the caller's mode put back. Don't RU one with
FILER from inside Forth: RU would load it over the dictionary. FO in the filer that FILER
started is refused ("Forth is running already").

**EDIT** gives the editor all the memory from HERE + 256 up to $CFFFFF (it needs at least
1K).

**Byte order and alignment.** The 68000 is big endian; the 65816 and the Z80 are little
endian. `@` and `!` on a cell agree on all three, but taking a cell apart with C@
doesn't. Files of
cells (WRITE-FILE from a cell array) written on one CPU read back byte-swapped on the
other. The 68000 also needs cells and W@ W! S@ S! values on even addresses: `3 @` is
error -23, "Address alignment". ALIGN and ALIGNED round up to an even address there and
do nothing on the others. A program that runs on all three keeps cells aligned and
doesn't depend on byte order.


Data sizes and conversions
--------------------------

Four integer sizes, each with a letter: C a character (8 bits), S a short (16), G a single
cell (32), D a double (64); F is a real. G is used only where a size has to be named (a
cell is what every word uses otherwise), so S always means a short: S@ S! SVARIABLE, the
S suffix, SLSHIFT, SAND. That makes three words differ from standard Forth, which uses S
for a single cell: here G>D and D>G are the standard S>D and D>S, and G>F and F>G are
the standard S>F and F>S. S>D, D>S, S>F and F>S mean the short versions here (S>F and F>S
don't exist: convert through G).

The conversions, A>B for every pair of C S G D:

    widening, sign extended:   C>S C>G C>D S>G S>D G>D
    widening, zero extended:   UC>S UC>G UC>D US>G US>D UG>D
    narrowing (low bits):      S>C G>C D>C G>S D>S D>G
    reals:                     G>F F>G D>F F>D

Each reads only its source's bits (C>G looks at the low 8 bits of the cell), and a
narrowed result has the rest of the cell 0. A short always has its high 16 bits 0, so
C>S sign extends only to 16 bits ($FF C>S is $FFFF) and S@ doesn't sign extend; S>G
makes a short a signed single: $FF C>G is -1, $FF UC>G is 255, -2 G>S is
65534. For the low 8 or 16 bits there are also CLSHIFT CRSHIFT SLSHIFT SRSHIFT, CAND COR
CXOR CINVERT and SAND SOR SXOR SINVERT, which change only those bits and leave the rest of
the cell as it is; 2LSHIFT 2RSHIFT 2AND 2OR 2XOR 2INVERT work on doubles.

Language reference
------------------

Stack effects: before -- after, the top on the right. n a signed cell, u unsigned, x
any cell, d (and ud) a double cell (two cells, the high one on top), c a character,
c-addr a character address, flag 0 (false) or -1 (true), xt an execution token. An
inline word (I) is copied into definitions; a compile-only word (C) can only be used in
definitions; an immediate word (Imm) runs while compiling.

Doubles, reals and the graphics words are described in "Numbers, reals, graphics and
HELP"; HELP gives every word's stack effect.

### Stack

    DUP      ( x -- x x )
    DROP     ( x -- )
    SWAP     ( x1 x2 -- x2 x1 )
    OVER     ( x1 x2 -- x1 x2 x1 )
    NIP      ( x1 x2 -- x2 )                         I
    TUCK     ( x1 x2 -- x2 x1 x2 )
    ROT      ( x1 x2 x3 -- x2 x3 x1 )
    -ROT     ( x1 x2 x3 -- x3 x1 x2 )
    ?DUP     ( x -- 0 | x x )
    2DUP     ( x1 x2 -- x1 x2 x1 x2 )
    2DROP    ( x1 x2 -- )
    2SWAP    ( x1 x2 x3 x4 -- x3 x4 x1 x2 )
    2OVER    ( x1 x2 x3 x4 -- x1 x2 x3 x4 x1 x2 )
    PICK     ( xu ... x0 u -- xu ... x0 xu )          0 PICK is DUP
    ROLL     ( xu xu-1 ... x0 u -- xu-1 ... x0 xu )
    DEPTH    ( -- n )                                the items before it
    >R       ( x -- ) ( R: -- x )                    I C
    R>       ( -- x ) ( R: x -- )                    I C
    R@       ( -- x ) ( R: x -- x )                  I C
    2>R      ( x1 x2 -- ) ( R: -- x1 x2 )            I C
    2R>      ( -- x1 x2 ) ( R: x1 x2 -- )            I C
    2R@      ( -- x1 x2 ) ( R: x1 x2 -- x1 x2 )      I C

### Arithmetic

    +        ( n1 n2 -- n3 )                         I
    -        ( n1 n2 -- n1-n2 )                      I
    *        ( n1 n2 -- n3 )
    /        ( n1 n2 -- quotient )                   symmetric
    MOD      ( n1 n2 -- remainder )                  the sign of n1
    /MOD     ( n1 n2 -- remainder quotient )
    */       ( n1 n2 n3 -- n1*n2/n3 )                32-bit product
    */MOD    ( n1 n2 n3 -- remainder quotient )
    1+ 1-    ( n -- n+1 )  ( n -- n-1 )              I
    2* 2/    ( x -- x*2 )  ( x -- x/2 )              I (2/ keeps the sign)
    NEGATE   ( n -- -n )                             I
    ABS      ( n -- u )
    MIN MAX  ( n1 n2 -- n3 )                         signed
    S+ S- S* ( s1 s2 -- s3 )                         shorts: 16 bits, high 16 bits 0
    S/ SMOD  ( s1 s2 -- s3 )                         signed 16 bit, like / and MOD
    SNEGATE S1+ S1- ( s -- s' )                      16 bits, high 16 bits 0
    AND OR XOR ( x1 x2 -- x3 )                       I
    INVERT   ( x -- ~x )                             I
    LSHIFT RSHIFT ( x u -- x' )                      logical shifts
    CLSHIFT CRSHIFT SLSHIFT SRSHIFT ( x u -- x' )    the low 8 / 16 bits only
    2LSHIFT 2RSHIFT ( d u -- d' )                    64 bit logical shifts
    CAND COR CXOR SAND SOR SXOR ( x1 x2 -- x3 )      the low 8 / 16 bits only
    CINVERT SINVERT ( x -- x' )                      the low 8 / 16 bits only
    2AND 2OR 2XOR ( d1 d2 -- d3 )  2INVERT ( d -- d' )
    M*       ( n1 n2 -- d )
    UM*      ( u1 u2 -- ud )
    UM/MOD   ( ud u -- remainder quotient )          unsigned
    SM/REM   ( d n -- remainder quotient )           symmetric
    FM/MOD   ( d n -- remainder quotient )           floored
    G>D      ( n -- d )                              standard S>D (see below)
    D>G      ( d -- n )                              standard D>S
    D+ D-    ( d1 d2 -- d3 )
    DNEGATE  ( d -- -d )
    DABS     ( d -- ud )
    M+       ( d n -- d+n )
    WITHIN   ( n lo hi -- flag )                     lo <= n < hi (wrapping round if hi < lo)

### Comparison (flags: true is -1)

    =  <>  <  >          ( n1 n2 -- flag )           signed
    U<  U>               ( u1 u2 -- flag )
    0=  0<>  0<  0>      ( n -- flag )
    D0=                  ( d -- flag )
    D=  D<               ( d1 d2 -- flag )
    TRUE FALSE           ( -- -1 )  ( -- 0 )

### Memory

    @  !     ( addr -- x )  ( x addr -- )            @ is I
    C@ C!    ( addr -- c )  ( c addr -- )            C@ is I
    W@ W!    ( addr -- u )  ( x addr -- )            16 bits, unsigned
    S@ S!    ( addr -- s )  ( n addr -- )            16 bits (a short: high 16 bits 0)
    +!       ( n addr -- )
    2@ 2!    ( addr -- x1 x2 )  ( x1 x2 addr -- )    x2 at addr, x1 after it
    FILL     ( addr u c -- )
    ERASE    ( addr u -- )                           zeros
    BLANK    ( addr u -- )                           spaces
    MOVE     ( from to u -- )                        overlapping is fine
    CMOVE    ( from to u -- )                        byte by byte, upwards
    CMOVE>   ( from to u -- )                        byte by byte, downwards
    COUNT    ( c-addr -- c-addr+1 u )
    HERE     ( -- addr )                             the next free byte
    ALLOT    ( n -- )
    ,  C,  W,  ( x -- )                              compile a cell, a byte, 16 bits
    UNUSED   ( -- u )                                free dictionary bytes (up to the heap)
    ALLOCATE ( u -- addr ior )                       u bytes from the heap (ior -59: no room)
    FREE     ( addr -- ior )                         give a block back (-60: not one)
    RESIZE   ( addr u -- addr' ior )                 grow or keep a block (-61: kept as it was)
    CELL+ CELLS CHAR+ CHARS                          4 + / 4 * / 1 + / nothing
    ALIGN ALIGNED                                    even (68000), else nothing
    PAD      ( -- addr )                             128 bytes ($D780 on the Z80)
    BL       ( -- 32 )

### Defining words

    :  name  ( -- )                                  start a definition
    ;        ( -- )                                  Imm C: end it
    :NONAME  ( -- xt )                               a definition without a name
    CREATE name  ( -- )                              name: ( -- addr ) its body
    DOES>    ( -- )                                  Imm C: what CREATEd words do
    >BODY    ( xt -- addr )                          I
    VARIABLE name  2VARIABLE name  SVARIABLE name     SVARIABLE: 2 bytes (S@ S!)
    CONSTANT name ( x -- )  2CONSTANT name ( x1 x2 -- )
    VALUE name ( x -- )      TO name ( x -- )        TO: Imm
    DEFER name               IS name ( xt -- )       IS: Imm
    DEFER@   ( xt1 -- xt2 )  DEFER! ( xt2 xt1 -- )   ACTION-OF name ( -- xt ) Imm
    BUFFER: name ( u -- )                            name: ( -- addr ) of u bytes
    MARKER name                                      name: forget it and everything after
    IMMEDIATE                                        the newest word
    RECURSE                                          Imm C: call the word being defined
    [  ]                                             stop / start compiling ([ is Imm)
    LITERAL  ( x -- )  2LITERAL ( x1 x2 -- )         Imm C
    '  name  ( -- xt )   ['] name                    ['] Imm C
    POSTPONE name                                    Imm C
    COMPILE, ( xt -- )                               compile it (inline or CALL)
    EXECUTE  ( i*x xt -- j*x )
    CHAR name ( -- c )  [CHAR] name                  [CHAR]: Imm C
    FIND     ( c-addr -- c-addr 0 | xt 1 | xt -1 )   1: immediate
    STATE    ( -- addr )                             0 interpreting, -1 compiling

### Control structures (all Imm C)

    IF ... [ELSE ...] THEN               ( flag -- )
    BEGIN ... UNTIL                      ( flag -- ) at UNTIL
    BEGIN ... AGAIN
    BEGIN ... WHILE ... REPEAT           ( flag -- ) at WHILE
    DO ... LOOP                          ( limit index -- )
    ?DO ... LOOP                         likewise; no pass if limit = index
    DO ... n +LOOP
    I  J                                 ( -- n ) the loop indexes (I and C, inline)
    LEAVE                                leave the loop now
    UNLOOP                               drop the loop frame (before EXIT in a loop)
    EXIT                                 return now
    CASE  x OF ... ENDOF ...  ENDCASE    ( sel -- )

### Exceptions

    CATCH    ( i*x xt -- j*x 0 | i*x n )
    THROW    ( k*x n -- k*x | i*x n )                0 THROW does nothing
    ABORT    ( -- )                                  -1 THROW
    ABORT" text"  ( flag -- )                        Imm C: nonzero: -2 THROW
    QUIT     ( -- )                                  empty the return stack, back
                                                     to the keyboard

### Numbers out

    .        ( n -- )            U.  ( u -- )        D.  ( d -- )  UD. ( ud -- )
    .R       ( n width -- )      U.R ( u width -- )  D.R ( d width -- )
    <#       ( -- )                                  start a pictured number
    #        ( ud -- ud' )                           the next digit
    #S       ( ud -- 0 0 )                           all the rest
    HOLD     ( c -- )    HOLDS ( c-addr u -- )
    SIGN     ( n -- )                                a - if n is negative
    #>       ( ud -- c-addr u )
    BASE     ( -- addr )   DECIMAL   HEX
    >NUMBER  ( ud1 c-addr1 u1 -- ud2 c-addr2 u2 )

### Input and output

    EMIT     ( c -- )    CR    SPACE    SPACES ( n -- )
    TYPE     ( c-addr u -- )
    KEY      ( -- c )                                wait for a key
    KEY?     ( -- flag )                             a key waiting?
    ACCEPT   ( c-addr n1 -- n2 )                     a line, at most n1 characters
    ." text"                                         type it (when interpreting too)
    .( text)                                         Imm: type it now
    S" text" ( -- c-addr u )                         Imm (interpreting: two buffers
                                                     that take turns, 100 characters)
    C" text" ( -- c-addr )                           Imm C: a counted string
    PAGE                                             clear the screen
    AT-XY    ( column row -- )                       move the cursor
    COLOR    ( c -- )                                the text color ($E011)
    MODE     ( n -- )                                the video mode (clears the screen;
                                                     9: 80 columns, 10: 160)

### The input

    ( text)   \ text                                 Imm: comments
    SOURCE    ( -- c-addr u )     >IN ( -- addr )     SOURCE-ID ( -- 0 | -1 | fileid )
    PARSE     ( c "text<c>" -- c-addr u )
    PARSE-NAME ( "name" -- c-addr u )
    WORD      ( c "<c>text<c>" -- c-addr )           counted, in WORD's buffer
    REFILL    ( -- flag )                            the next line (keyboard or file)
    EVALUATE  ( i*x c-addr u -- j*x )                interpret a string
    [IF] [ELSE] [THEN]                               Imm: ( flag -- ) at [IF]
    [DEFINED] name  [UNDEFINED] name                 Imm ( -- flag )

### Strings

    COMPARE  ( c-addr1 u1 c-addr2 u2 -- n )          -1, 0 or 1 (byte order)
    SEARCH   ( c-addr1 u1 c-addr2 u2 -- c-addr3 u3 flag )
    /STRING  ( c-addr u n -- c-addr+n u-n )
    -TRAILING ( c-addr u -- c-addr u2 )              without trailing spaces

### Files (ior: 0, or the MLI's error)

    R/O R/W W/O  ( -- fam )   BIN ( fam -- fam' )
    OPEN-FILE    ( c-addr u fam -- fileid ior )
    CREATE-FILE  ( c-addr u fam -- fileid ior )      a new empty TXT (BIN: BIN) file,
                                                     replacing one of that type
    CLOSE-FILE   ( fileid -- ior )
    READ-FILE    ( c-addr u1 fileid -- u2 ior )      u2 = 0 at the end
    WRITE-FILE   ( c-addr u fileid -- ior )
    READ-LINE    ( c-addr u1 fileid -- u2 flag ior ) flag false at the end
    WRITE-LINE   ( c-addr u fileid -- ior )          and a return
    FILE-SIZE    ( fileid -- ud ior )
    FILE-POSITION ( fileid -- ud ior )
    REPOSITION-FILE ( ud fileid -- ior )
    RESIZE-FILE  ( ud fileid -- ior )
    FLUSH-FILE   ( fileid -- ior )
    DELETE-FILE  ( c-addr u -- ior )
    RENAME-FILE  ( c-addr1 u1 c-addr2 u2 -- ior )
    INCLUDE name   INCLUDED ( c-addr u -- )   INCLUDE-FILE ( fileid -- )

For example, writing and reading a file:

    : wf  s" OUT.TXT" w/o create-file throw >r
          s" first line" r@ write-line throw
          r> close-file throw ;
    create buf 80 allot
    : rf  s" OUT.TXT" r/o open-file throw >r
          begin buf 80 r@ read-line throw while buf swap type cr repeat drop
          r> close-file throw ;

### The IML

    EDIT [name]                                      the screen editor on a file
    FILER                                            the ROM filer (Q comes back)
    CAT [path]                                       a catalog
    SAVE name                                        save a program that starts Forth
    TURNKEY name                                     compile a file: name.O (name.S)
    LINK name                                        name.O as a program, at its ORG
    LINKAT name ( addr -- )                          the same, at addr
    ORG addr  HEAPTOP addr                           (TURNKEY) the program's memory
    DATAORG addr  BSSORG addr                        (TURNKEY) its data, its BSS
    DSTACK u  RSTACK u                               (TURNKEY) its stacks' sizes
    BYE                                              leave Forth
    COLD                                             an empty dictionary
    MS       ( u -- )                                wait u milliseconds
    TIME&DATE ( -- sec min hour day month year )     month 1-12

### Games

    MOUSE-REL ( flag -- )                            relative mouse mode on or off
    MOUSE-DXY ( -- dx dy )                           the mouse's motion since the last
    MOUSE-BUTTON ( -- n )                            the last button pressed, 0 none
    FRAMES   ( -- u )                                the console's frame counter
    RANDOM   ( u -- n )                              0 to u-1
    RANDOMIZE ( u -- )                               seed RANDOM (0: from the hardware)

### Tools

    .S       ( -- )                                  the stack, the top last
    ?        ( addr -- )                             @ .
    DUMP     ( addr u -- )                           hex and characters
    WORDS    ( -- )                                  every word, the newest first
    ENVIRONMENT? ( c-addr u -- false )
