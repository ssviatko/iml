IML Forth (Z80)
==============

The Z80 machine has a Forth in ROM (zforth.z80). It's a native code compiler: a colon
definition becomes Z80 machine code, with no inner interpreter. Programs compiled with
it can be saved as ordinary BIN files, and the filer's RU runs them directly. This
document covers the design, the memory it uses, how it compiles, saving and running
programs, and every word (the language reference is at the end).

It follows Forth 2012. It has the whole Core word set, most of Core Extensions, the
Exception, File Access and String word sets (with a few words left out), parts of
Double-Number, Facility, Programming-Tools and Search-Order (FIND only), and words of its
own for the IML (EDIT, FILER, CAT, MODE, SAVE, TURNKEY ...). Cells are 16 bits.

Contents: Starting Forth / A first session / From source to a program (the workflow) /
Source files and the editor / Saving programs / How it works / Memory / Errors / Differences from Forth 2012 / Language
reference.


Starting Forth
--------------

- In the monitor: FO, or FO path to INCLUDE the file path first. For example
  FO /FORTH/GAME.FS.
- In the ROM filer: FO, or FO path (likewise).
- From a program: CALL $0030, with HL = a counted pathname to INCLUDE first, or HL = 0.
  The vector pages Forth's ROM banks in, runs it, and puts the banks back when BYE
  returns. Every register can change.

Forth prints its banner and the free dictionary space, then waits for a line:

    IML Forth  26496 bytes free

BYE goes back to the monitor or the filer (whichever started it). The dictionary stays in
memory ($6000 up). Start Forth again later and your words are still there, as long as
nothing has overwritten that memory. COLD empties the dictionary.

The input line takes up to 159 characters; Backspace (or Delete) edits it and Return ends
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
file written and read back, and how to TURNKEY it.

Numbers are read in BASE (decimal at the start). A prefix overrides it: $FF (hex),
#255 (decimal), %1010 (binary). 'A' is a character's code (65). A leading - makes a
number negative, and a trailing point makes it a double (two cells): 100000. D.


From source to a program (the workflow)
---------------------------------------

A Forth program exists in two forms, and you keep both:

- The source: a text file (type TXT), for example GAME.FS. You write and change this.
  Forth compiles it each time it INCLUDEs it.
- The compiled program: a BIN file, for example GAME.BIN, that TURNKEY writes. It's Z80
  code: the filer's RU runs it with no source and no compiling. You can't edit it; to
  change the program, change the source and make the BIN again.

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

 5. Make the compiled program. TURNKEY saves everything in the dictionary, so start
    from an empty one to keep the program small, and load only the source:

        cold                        \ empty the dictionary
        include game.fs
        ' main turnkey game.bin     \ GAME.BIN: runs MAIN when it starts

    Forth prints "Saved n bytes". The source GAME.FS is unchanged.

 6. Leave Forth and run the program from the filer:

        bye                         \ back to the monitor
        >P                          \ the filer
        FILER>RU GAME.BIN           \ loads it at $6000 and runs MAIN

    When MAIN ends, you're back at the FILER> prompt. Don't RU a Forth program with
    the FILER word from inside Forth: it would load over Forth's dictionary.

Next time, start at step 3 or 4: FO GAME.FS (or FO, then INCLUDE GAME.FS) loads the
source again. Make the BIN again after every change you want in it (step 5), and after a
new Forth ROM: a BIN only runs with the ROM it was made with (see Saving programs).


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

The editor's buffer is the free memory above the dictionary (HERE + 256 up to $C800). It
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


Saving programs
---------------

There are two ways to save the dictionary as a program:

    ' main TURNKEY name      \ a program that runs MAIN, then returns
    SAVE name                \ a program that starts the Forth interpreter

Both save memory from $6000 to HERE as a BIN file with aux type $6000. An existing BIN
file of that name is replaced; a file of another type isn't (MLI error $4A). Forth
prints the size:

    ' main turnkey MAIN.BIN Saved 1217 bytes

Run the program from the filer with RU (it loads at $6000 by default):

    FILER>RU MAIN.BIN
    Loaded $04C1 bytes at $6000
    Hello from a file

The program needs no Forth source and no compiling: its code is already Z80 code, and it
calls the kernel's words in ROM. When MAIN returns (or the program executes BYE), RU
returns to the filer. An error that nothing CATCHes prints its message and ends the
program. A SAVEd program starts the interpreter with the saved dictionary instead (its
words are all there), and BYE leaves it.

A program from TURNKEY can also be started with the monitor's G 6000 once it's in
memory, or by any program with CALL $6000.

A saved program only works with the kernel it was saved with: its code calls the
kernel's routines at fixed addresses. The program checks this when it starts. If the
Forth ROM has changed since, it prints "This program needs another Forth ROM" and
returns. (Recompile it from its source with the new ROM.)

Don't RU a Forth program from the filer while Forth is running (FILER inside Forth). RU
loads the file at $6000, over the running dictionary. The program then refuses to run
("Forth is running already"), but the dictionary has already been overwritten.


How it works
------------

### Registers

    HL   the top of the data stack (TOS), always in a register
    IX   the data stack pointer: (IX) is the second item; the stack grows down
    SP   the return stack: CALL and RET use it, so it holds return addresses,
         DO loop frames and >R values
    A, BC, DE, IY, the flags and the alternate registers are free in every word

So DUP is "push HL", DROP is "pop into HL", and + adds the second item to HL.

### The dictionary

Each word is a header followed by its code:

    +0       link: the header of the word before (0 ends the list)
    +2       flags and length: $80 immediate, $40 compile only, $20 hidden
             (a definition being compiled); length 1-31
    +3       the name, in upper case
    +3+len   the inline length: the number of code bytes COMPILE, copies (0: it
             compiles a CALL)
    +4+len   the code. The execution token (xt) is this address.

The kernel's 247 words are a list in the ROM (banks $7B and $7C), and the dictionary in RAM
links to its newest word. FIND searches the RAM words first, newest first, then the ROM.

### Compiling

`:` makes a header (hidden until `;`) and starts compiling at HERE. Each word in the
definition compiles one of three ways:

- An inline word (its inline length isn't 0) is copied: + becomes
  CALL popde / ADD HL,DE, and @ becomes four instructions. These are the
  small, common words: + - AND OR XOR INVERT NEGATE 1+ 1- 2* 2/ CELLS CELL+ CHAR+
  @ C@ NIP HERE >BODY, and the return stack words (>R R> R@ 2>R 2R> 2R@ I J UNLOOP),
  which must be inline because a CALL would push its own return address on top of
  the return stack.
- A constant, a variable or anything CREATEd (code CALL DUP / LD HL,n) compiles as a
  literal.
- Anything else compiles CALL xt.

A literal n compiles CALL DUP / LD HL,n (6 bytes). After a literal, the compiler folds
the next word into it where it can (a peephole optimisation):

    n @    ->  CALL DUP / LD HL,(n)        (a variable's value)
    n !    ->  LD (n),HL / CALL DROP
    n +    ->  LD DE,n / ADD HL,DE         (1 + and 2 + become INC HL)
    n -    ->  LD DE,n / OR A / SBC HL,DE  (1 - becomes DEC HL)

so `count @ 1+ count !` is five instructions. The fold is never made across a place
that's jumped to (a THEN or BEGIN between the literal and the word).

Control structures compile to jumps:

    IF          CALL zpop / JP Z,then      (zpop: test TOS, drop it)
    ELSE        JP then
    BEGIN ... UNTIL   CALL zpop / JP Z,begin
    AGAIN, REPEAT     JP begin
    DO          CALL do                    (pushes a loop frame)
    LOOP        CALL loop / JP NZ,body     (+LOOP likewise)
    ?DO         CALL qdo / JP Z,end
    LEAVE       POP DE / POP DE / JP end
    OF          CALL of / JP NZ,next

A DO loop's frame on the return stack is two cells: the index minus the limit plus
$8000 on top, and the limit plus $8000. I adds them. A loop ends when adding the step
to the first cell overflows, which is exactly Forth's rule for crossing the boundary
between limit-1 and limit, in either direction for +LOOP.

`;` compiles a RET. If the definition's last word was compiled as a CALL, that CALL
becomes a JP (a tail call): it saves a return stack slot and the time of a RET. So a
RECURSE at the end of a definition is a loop that doesn't use the return stack. (One
consequence: a word called last in a definition that does R> DROP to "exit its caller"
exits one level further than without the JP. Standard code doesn't do that.)

CREATE compiles CALL DUP / LD HL,body / RET / NOP / NOP, and DOES> overwrites the RET
and the NOPs with JP to the code after DOES>. A word CREATEd and then given DOES> is no
longer inlined.

VALUE compiles CALL DUP / LD HL,(body) / RET followed by the value: TO compiles
LD (body),HL / CALL DROP. DEFER compiles JP action; IS changes the JP.

### Running

Interpreting, the text interpreter calls each word's xt, then checks the stacks: an
empty data stack popped (Stack underflow), more than 250 or so items (Stack overflow), or
the return stack within 16 bytes of the data stack (Return stack overflow). Compiled code
runs with no checks at all (that's where the speed comes from). A runaway recursion that
isn't a tail call overruns the return stack, then Forth's variables, and the machine
crashes; the monitor's reset (Ctrl-Alt-End in the consoles) gets you back.

### The ROM

Forth is ROM banks $7B and $7C ($FF6000 and $FF8000), assembled for $2000-$5FFF as one
16K block (about 10.5K of it used). The vector at $0030 pages both in, like the other
vectors (docs/z80-rom-enlargement.md). While Forth runs, the MLI's vector pages the MLI
in at $2000 for each call, and EDIT, FILER and CAT use their vectors, so Forth's code is
paged out only inside those calls.

The kernel starts with a jump table and its signature:

    $2000  JP cold      (the vector's entry: HL = a counted path or 0)
    $2003  JP image     (a saved program's entry)
    $2006  the kernel's signature: the address of its end, and of its newest
           word's header (a saved program compares these with its own copy)


Memory
------

    $6000-$606F  the image stub: the code at the start of a saved program (it
                 pages the kernel in, checks the signature, calls $2003, pages
                 the banks back)
    $6070-$607F  the image header: the signature the program was saved with
                 ($6070, $6072), HERE ($6074), the newest word ($6076), the word
                 a TURNKEY program runs ($6078; 0 for SAVE)
    $6080-$C7FF  the dictionary (about 26K); EDIT's buffer above HERE
    $C800-$D3FF  three 1K I/O buffers: up to three files open at once
    $D400-$D5DF  three line buffers, one for each INCLUDE level (160 each)
    $D600-$D69F  the keyboard's input line
    $D6A0-$D73F  two pathnames for the MLI
    $D740-$D83F  WORD's buffer
    $D840-$D907  two buffers for S" while interpreting (100 characters each)
    $D908-$D957  the file EDIT edits next
    $D958-$D97F  pictured numbers (<# ... #>), built down from $D980
    $D980-$D9FF  PAD
    $DA00-$DAFF  the kernel's variables
    $DB00-$DCFF  the data stack (256 cells)
    $DD00-$DFFF  the return stack
    $E000-$FFFF  as always: the soft switches, the system RAM (the MLI, the filer
                 and the editor use theirs; Forth uses none)

$6000-$DFFF is the Z80's user RAM, through the four memory windows. Forth expects the
windows mapped onto themselves, as they are at reset. A program may remap the $6000,
$8000 and $A000 windows while it runs (to reach memory above 64K), as long as its own
code and data aren't in them, but not the $C000 window: Forth's stacks and buffers are
there.

The soft switches are memory, so C@ and C! reach them: $E011 C@ is the text color,
$E000 C@ the number of keys waiting, and so on (memio_driver.h, docs/mouse.md,
docs/audio.md: subtract $DFFC00 from a switch's address and add $E000).


Errors
------

Errors are exceptions: THROW with a number, which CATCH can catch. An error nothing
catches prints a message, empties the data stack, takes out a definition that was
being compiled, and goes back to the keyboard. Inside a TURNKEY program, it prints the
message and the program ends.

    -1   ABORT                 (no message)
    -2   ABORT" message        (the message)
    -3   Stack overflow
    -4   Stack underflow
    -5   Return stack overflow
    -8   Dictionary full
    -10  Division by zero
    -13  name ?                (an undefined word)
    -14  name is compile only
    -16  Name expected
    -19  Name too long         (31 characters at most)
    -21  DEFER not set
    -22  Control structures don't match
    -32  Not a VALUE or a DEFER
    -256 INCLUDE nested too deep
    1-255  MLI error $xx (file not found) ...: the ProDOS error from the MLI
           (docs/mli.md); the file words return these as their ior

Any other number prints "Error n".


Differences from Forth 2012
---------------------------

- Cells and addresses are 16 bits. Characters are bytes. There's no alignment: ALIGN,
  ALIGNED and CHARS do nothing.
- /MOD, / and MOD divide symmetrically (SM/REM). FM/MOD is there for floored division.
- File names are ProDOS pathnames (the prefix applies to partial ones). WRITE-LINE ends a
  line with a return; READ-LINE (and INCLUDE) takes a return, a line feed or a return
  and a line feed as the end of a line. A fileid is the MLI's reference number, and an ior
  is 0 or the MLI's error code. The file access method (R/O, W/O, R/W) isn't checked;
  BIN makes CREATE-FILE make a BIN file instead of TXT.
- At most three files are open at once (each INCLUDE level counts as one).
- READ-LINE treats a line longer than the buffer as several lines.
- Words that aren't here: SAVE-INPUT RESTORE-INPUT, FILE-STATUS INCLUDE? REQUIRE REQUIRED, S\" [COMPILE] CONVERT EXPECT SPAN, the
  floating point, locals, memory-allocation and search-order word sets (but FIND),
  SEE, FORGET (use MARKER).
- ENVIRONMENT? answers false to everything.
- A trailing tail call (see How it works) changes what R> DROP does in a word called
  last.
- MS counts the clock's milliseconds ($E0A8): it's accurate to a millisecond.


Language reference
------------------

Stack effects: before -- after, the top on the right. n a signed cell, u unsigned, x
any cell, d (and ud) a double cell (two cells, the high one on top), c a character,
c-addr a character address, flag 0 (false) or -1 (true), xt an execution token. An
inline word (I) is copied into definitions; a compile-only word (C) can only be used in
definitions; an immediate word (Imm) runs while compiling.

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
    AND OR XOR ( x1 x2 -- x3 )                       I
    INVERT   ( x -- ~x )                             I
    LSHIFT RSHIFT ( x u -- x' )                      logical shifts
    M*       ( n1 n2 -- d )
    UM*      ( u1 u2 -- ud )
    UM/MOD   ( ud u -- remainder quotient )          unsigned
    SM/REM   ( d n -- remainder quotient )           symmetric
    FM/MOD   ( d n -- remainder quotient )           floored
    S>D      ( n -- d )
    D>S      ( d -- n )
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
    ,  C,    ( x -- )  ( c -- )                      compile a cell, a byte
    UNUSED   ( -- u )                                free dictionary bytes
    CELL+ CELLS CHAR+ CHARS ALIGN ALIGNED            2 + / 2 * / 1 + / nothing
    PAD      ( -- addr )                             128 bytes at $D980
    BL       ( -- 32 )

### Defining words

    :  name  ( -- )                                  start a definition
    ;        ( -- )                                  Imm C: end it
    :NONAME  ( -- xt )                               a definition without a name
    CREATE name  ( -- )                              name: ( -- addr ) its body
    DOES>    ( -- )                                  Imm C: what CREATEd words do
    >BODY    ( xt -- addr )                          I
    VARIABLE name  2VARIABLE name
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
    TURNKEY name ( xt -- )                           save a program that runs xt
    BYE                                              leave Forth
    COLD                                             an empty dictionary
    MS       ( u -- )                                wait u milliseconds
    TIME&DATE ( -- sec min hour day month year )     month 1-12

### Tools

    .S       ( -- )                                  the stack, the top last
    ?        ( addr -- )                             @ .
    DUMP     ( addr u -- )                           hex and characters
    WORDS    ( -- )                                  every word, the newest first
    ENVIRONMENT? ( c-addr u -- false )
