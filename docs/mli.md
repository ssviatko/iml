The IML MLI, the ROM filer and BASIC file I/O
==============================================

(The proposal is docs/filer.md. This is how it is built. For using the MLI from machine
code, see docs/mli-asm.md.)

Block devices
-------------

Soft switches $DFFC90-$DFFC99 (memio_driver.h): 16 devices, 0-F, backed by the files
vol0 ... volf (lower case hex) in the server's directory, 65535 blocks of 512 bytes each
(33,553,920 bytes: the largest ProDOS volume, the standard full-size .po/.hdv image).

    $DFFC90  IO_BLOCK_READ     write any value: read the block into the buffer
    $DFFC91  IO_BLOCK_WRITE    write any value: write the buffer to the block
    $DFFC92  IO_BLOCK_DEVICE   device number, bits 0-3
    $DFFC93  IO_BLOCK_BLOCK    2 bytes, little endian
    $DFFC95  IO_BLOCK_ADDRESS  4 bytes, little endian (24 bits used): a 512 byte buffer
    $DFFC99  IO_BLOCK_ERROR    $00 done, $E9 no volume file, $EA the file couldn't be
                               used, $27 no such block (or the buffer isn't RAM),
                               $2B a write to a file that can't be written (its
                               permissions, or a read-only file system)

The buffer must be RAM: not the soft switches ($DFFC00-$DFFFFF) or the ROM ($F00000 up)
and, for a read, not $00E400-$00FFFF (the 65816's ROM in bank 0; on the Z80 machine it's
the Z80's system RAM, so it's allowed there). The video memory
($E00000-$EFFFFF) is allowed. The MLI turns $E9 into ProDOS error $28 (no device connected) and $EA
into $27 (I/O error); $27 and $2B (write protected: a read-only volume file) stay as
they are.

prodos.c / prodos.h: the reference
----------------------------------

prodos.c is a ProDOS 8 file system in C: the engine of the filer utility, and the
reference for the two assembly MLIs, which are ports of it, routine for routine (like
BASIC: the same routine names, the same logic, the same errors). When the MLI changes,
prodos.c changes first and the ports follow.

filer (the Linux utility): filer VOLFILE [options], see filer.c's header or filer --help.
--check checks a volume the way Mr. Fixit would (the bitmap against what's in use,
directory counts and links, blocks used, a directory's EOF against its blocks); every test of the
MLIs ends with filer --check.

Memory (68000 and 65816; the Z80's is in "The Z80" below)
---------------------------------------------------------

    $001000-$001003  BPTR (BASIC)
    $001010          MLI vector     65816: JML (4 bytes)   68000: JMP abs.l (6 bytes)
    $001018          FILER vector   (the ROM filer's command line)
    $001020          CATALOG vector (print a catalog, as the filer's C command)
    $001028          EDIT vector    (the screen editor, docs/editor.md)
    $001100-$0011FF  MLI direct page (65816) / MLI variables (68000)
    $001200-$0012FF  ROM filer direct page / variables
    $001300-$001BFF  MLI buffers: three work blocks, FCBs, prefix, path
    $001C00-$001FFF  ROM filer buffers
    $DE8000-$DE9FFF  BASIC: the I/O buffers of files #1-#8 (1024 bytes each)
    $DEA000-$DEA3FF  the ROM filer's / CATALOG's I/O buffer
    $DEA400-$DEA7FF  BASIC: the I/O buffer of SAVE, LOAD, SAVETEXT and LOADTEXT; the
                     ROM filer's second I/O buffer (COPY)
    $DEA800-$DEB7FF  the ROM filer's COPY buffer; BASIC LOADTEXT's line (2048 bytes)
    $DED000-$DEFFFF  the serial terminal's (TE, docs/serial.md): its variables, buffers
                     and file transfers' memory; nothing else uses it

(Bank $DE is the system's: these buffers, and the screen editor's at $DEB000-$DECFFF.)

Each monitor fills in the three vectors (and the EDIT vector) at power on and reset, and
again whenever control comes back to it (from BASIC, or a program's return to the monitor). It finds the MLI ROM by
looking for its header ("IMLPRDOS" at +8) on each $100 boundary from BASIC's base up to
the end of the ROM; if it isn't there, the vectors point at a routine that returns error
$01 (and the filer/catalog vectors print "No MLI").

Where the code is
-----------------

68000: mli68.s, assembled to mli68.bin at the next $100 boundary above basic.bin (the
Makefile works it out; m68k.c loads it there). The filer first, then the MLI.

65816: two parts.
  mli816.a   bank $FC at the next $100 boundary above b816data.bin: just the header
             (26 bytes), whose JMLs lead into bank $FD. Bank $FC is nearly full of
             BASIC's help text and manual, so nothing else goes there.
  mli816c.a  bank $FD at the next $100 boundary above b816code.bin: the MLI (its entry
             at +0), then the ROM filer and the CATALOG routine. Assembled first; its
             labels go to mli816c.sym for mli816.a, like BASIC's b816data.sym.
65816.c loads both.

Header (both CPUs, at the start of mli68.bin / mli816.bin):
    +0   68000: bra.w to the MLI entry      65816: JML mli entry
    +4   68000: bra.w to the filer          65816: JML filer
    +8   "IMLPRDOS"
    +16  where it was assembled for (a long: 68000 big endian, 65816 little endian)
    +20  version.w ($0100)
    +22  68000: bra.w to CATALOG (+22)      65816: JML catalog (+22)

The vectors point at +0, +4 and +22.

Calling the MLI
---------------

65816:
        JSL $001010
        !byte call          ; the call number ($C0 ...)
        !24 params          ; a 24 bit pointer to the parameter table
        ; back here: carry clear and A = 0, or carry set and A = the error
Any mode (native or emulation, any widths, decimal flag set or not: the MLI clears it
while it works and gives the caller's back). On return A's low byte is the error (A's high
byte 0 if A is 16 bits), Z is set if it's 0, carry is set if it isn't. X, Y, D, DB, the
stack and the widths/mode are as they were. Uses the caller's stack: at most 40 bytes
(measured by the fuzz tests), so leave 64; in emulation mode S must be at least $0140
(the MLI goes native at once, so a deeper stack would run into page 0, not wrap).

68000:
        move.b #call,d6
        lea params,a6       ; (any 24 bit address)
        jsr $1010
        ; D0.B = the error (0 = none), the rest of D0 cleared; Z set and carry clear if
        ; no error, carry set if there was one. Every other register is kept.

Parameter tables
----------------

The same bytes on the 68000 and the 65816 (the Z80's are ProDOS 8's own, with 2 byte
pointers: see "The Z80" below): the ProDOS 8 tables, little endian, with every pointer
widened to 3 bytes (24 bits). (r) = filled in by the call. Pathnames are counted strings
(a length byte, then up to 64 characters), full (/VOL/DIR/NAME) or partial (added to the
prefix); lower case is taken as upper case. pcount must be as shown, or error $04.

    $C0 CREATE          +0 7, +1 pathname(3), +4 access, +5 file_type, +6 aux_type(2),
                        +8 storage_type ($01 file, $0D directory), +9 create_date(2),
                        +11 create_time(2) (0 = now)
    $C1 DESTROY         +0 1, +1 pathname(3)
    $C2 RENAME          +0 2, +1 pathname(3), +4 new_pathname(3). Renaming the
                        volume the prefix is on changes the prefix to the new
                        name ($40, and nothing renamed, if that would make it
                        over 64 characters)
    $C3 SET_FILE_INFO   +0 7, +1 pathname(3), +4 access, +5 file_type, +6 aux_type(2),
                        +8 null_field(3), +11 mod_date(2), +13 mod_time(2) (0 = now)
    $C4 GET_FILE_INFO   +0 $0A, +1 pathname(3), +4 access(r), +5 file_type(r),
                        +6 aux_type(r,2), +8 storage_type(r), +9 blocks_used(r,2),
                        +11 mod_date(r,2), +13 mod_time(r,2), +15 create_date(r,2),
                        +17 create_time(r,2). For a volume: aux_type = its size in
                        blocks, blocks_used = the blocks in use, storage_type $0F.
    $C5 ON_LINE         +0 2, +1 unit_num, +2 data_buffer(3)
                        unit_num 0: every device (16 bytes each, then an end record:
                        up to 258 bytes); 1-16: device 0-15 (16 bytes). Each record:
                        byte 0 = (device << 4) | name length, then the name; a length
                        of 0 means an error, whose number is byte 1. For unit 0, devices
                        without a volume file are left out, and the list ends with a
                        record whose bytes 0 and 1 are both 0 (a device 0 error record
                        starts with 0 but has its error in byte 1).
    $C6 SET_PREFIX      +0 1, +1 pathname(3) (length 0: no prefix). $40 if the prefix
                        (its full path and the final '/') would be over 64
                        characters
    $C7 GET_PREFIX      +0 1, +1 data_buffer(3) (r: "/VOL/DIR/", counted; 0 if none)
    $C8 OPEN            +0 3, +1 pathname(3), +4 io_buffer(3) (1024 bytes), +7 ref_num(r)
    $C9 NEWLINE         +0 3, +1 ref_num, +2 enable_mask, +3 newline_char
    $CA READ            +0 4, +1 ref_num, +2 data_buffer(3), +5 request_count(2),
                        +7 trans_count(r,2)
    $CB WRITE           +0 4, the same
    $CC CLOSE           +0 1, +1 ref_num (0 = all)
    $CD FLUSH           +0 1, +1 ref_num (0 = all)
    $CE SET_MARK        +0 2, +1 ref_num, +2 position(3)
    $CF GET_MARK        +0 2, +1 ref_num, +2 position(r,3)
    $D0 SET_EOF         +0 2, +1 ref_num, +2 eof(3). Shrinking frees the data blocks
                        past the new end; the storage type stays, and so do
                        index blocks that end up empty (counted in blocks_used,
                        as Mr. Fixit counts them). Growing only sets the EOF (the
                        new part is sparse)
    $D1 GET_EOF         +0 2, +1 ref_num, +2 eof(r,3)
    $D2 SET_BUF         +0 2, +1 ref_num, +2 io_buffer(3)
    $D3 GET_BUF         +0 2, +1 ref_num, +2 io_buffer(r,3)

The prefix starts (at the MLI's first call after power on or a reset: both monitors clear
the MLI's set-up mark then, so nothing is open either) as the volume on the lowest
numbered device that has one, "/NAME/", like ProDOS's boot volume (prodos.c's
pd_boot_prefix); no prefix if there is none.

Any other call number: error $01. Up to 8 files open; ref_num 1-8. A file can be open
only once at a time ($50). Directories (and the volume directory, opened by its name)
can be opened and READ (the raw directory blocks), not written.

How READ and WRITE move the data (all three MLIs): a piece of a block at a time, and never
byte by byte. A whole block (512 bytes from a block's start) that isn't the one in the
file's I/O buffer goes straight between the disk and the caller's buffer: the block device
reads it into, or writes it from, the caller's buffer itself (a sparse block read is
cleared there by the DMA, a new block written is allocated first). The rest (the part
blocks at either end of a request, and NEWLINE reads) goes through the file's I/O buffer,
copied by the DMA (IO_DMA, $DFFC2E; docs/accelerators.md). Clearing a block (a new one, a sparse
one) is a DMA fill too. A copy is done by the CPU only if the DMA refuses it (a buffer in
the ROM or the soft switches). NEWLINE's search for the character is the only per-byte work
left, and only over the piece being read.

Errors (ProDOS 8): $00 none, $01 bad call number, $04 bad parameter count, $27 I/O error,
$28 no device connected, $2B write protected, $40 invalid pathname, $42 too many files
open, $43 invalid reference number, $44 path not found, $45 volume not found, $46 file
not found, $47 duplicate file name, $48 disk full, $49 volume directory full, $4B
unsupported storage type, $4C end of file, $4D position out of range, $4E access error,
$50 file is open, $52 not a ProDOS volume, $5A bit map disk address impossible (a
damaged volume: a block number past the volume's end in an entry or an index block, a
free bit in the bitmap past the end or for a boot, volume directory or bitmap block, a
file whose key block is 0, a file that would free a boot, volume directory or bitmap
block, or a directory whose chain of blocks is broken: a next pointer to a boot
block, a bitmap block or past the end, a block whose previous pointer isn't the block it
was reached from (which is how a chain that loops back shows, at once), or a header
whose parent entry pointer can't be right. The MLI stops there instead of touching the
bitmap or going round a loop; every walk of a directory chain checks this).

Dates and times come from the clock soft switches (IO_CLOCK_*): ProDOS date word
(year % 100) << 9 | month << 5 | day, time word hour << 8 | minute.

The catalog format
------------------

The filer utility, the ROM filer's C command and BASIC's CATALOG all print this (80
columns; in 40 column text mode, the ROM versions print the short form):

    /VOL/DIR                                        (the directory's path)
    (blank line)
     NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE
    (blank line)
    per entry: "%c%-15s %-4s%6u  %-15s  %-15s %8u" then "  R=%5u" for TXT (aux type),
               "  A=$%04X" for BIN, nothing else. %c is '*' if the file isn't
               writable (access bit 1 clear), else ' '.
    (blank line)
    BLOCKS FREE:%5u     BLOCKS USED:%5u     TOTAL BLOCKS:%5u

Short form (40 columns):
    header " NAME            TYPE BLOCKS MODIFIED", entries "%c%-15s %-4s%6u %-9s" (the
    date only), footer "FREE:%5u USED:%5u TOTAL:%5u".

Dates: "DD-MON-YY HH:MM" (JAN ... DEC), or "<NO DATE>      " (padded to 15) when the date
is 0 or its month isn't 1-12; the short form "DD-MON-YY" / "<NO DATE>". Types: $04 TXT,
$06 BIN, $0F DIR, $19 ADB, $1A AWP, $1B ASP, $EF PAS, $F0 CMD, $FA INT, $FB IVR, $FC BAS,
$FD VAR, $FE REL, $FF SYS, anything else "$hh".

CATALOG vector ($001020): print the catalog of a directory.
  68000:  A0 = a counted pathname (or 0: the prefix); jsr $1020; D0.B = error (Z/C as
          the MLI), every other register kept.
  65816:  A (16 bits) = the pathname's low 16 bits, X = its bank (0 and 0: the prefix),
          JSL $001020; returns like the MLI (A = error, C), X/Y/D/DB/widths kept.
          Callable in native mode with 16 bit A/X/Y.
  The listing ends at the directory's end ($4C); any other READ error stops it and is
  returned. A path is made full with SET_PREFIX (so a directory whose full path is over
  63 characters can't be listed by name: $40); the old prefix is copied back directly.

The ROM filer
-------------

Called from the monitor (P on all three) or BASIC (FILER) through the FILER vector (Z80: CALL $0018; 65816: JSL
in native mode; 68000: JSR), it returns when the user quits. A command line like the
monitor's: the prompt is "FILER>", the first letter of the command decides (so whole
words work too; CO... is COPY, C or CA... the catalog), anything after the first space
is the argument. Numbers are hex: 1234, $1234 or 1234h. A file type is hex (00-FF) or
one of the catalog's names, in any case: TXT BIN DIR ADB AWP ASP PAS CMD INT IVR BAS VAR
REL SYS.

    O            the volumes online:  "N  /NAME" per device (N its hex number), or
                 "N  (error $xx)"
    P [path]     set the prefix (P alone shows it)
    C [path]     catalog (the prefix if no path)
    D path       delete a file or an empty directory, after "Delete path (Y/N)?"
    R old new    rename (in the same directory)
    M path       make an empty directory
    CO from to   copy a file (not a directory): the copy gets the source's type, aux
                 type, access and dates; it mustn't exist ($47). If anything goes wrong
                 the copy is deleted again. Uses the I/O buffers $DEA000 and $DEA400 and
                 4096 bytes at $DEA800
    S path addr len [TYPE=xx]
                 save memory as a file: type xx (TYPE=BAS, TYPE=$FC, or just BAS;
                 BIN if not given), aux type the
                 address' low 16 bits. A file of that name and type is replaced; a
                 directory or another type: $4A (file type mismatch). Past $FFFFFF: $56
    L path addr  load a file (all of it) into memory at addr: "Loaded $nnnnnn bytes at
                 $aaaaaa". Not over $1000-$1FFF (the vectors and the MLI's and filer's
                 memory), the filer's I/O buffer or past $FFFFFF: $56 (bad buffer
                 address)
    RU path [addr]
                 (RUN) load a file as L does ("Loaded ..."), at addr or $020000 if none,
                 then call it as the monitor's G does. 68000: JSR in supervisor mode,
                 back with RTS (any registers may change). 65816: JSL with S = $01FF, native mode, 8 bit A,
                 16 bit X/Y, direct page 0 and the data bank the program's bank; back with
                 RTL, in either mode. Afterwards video page 0 is shown and drawn on, the
                 purple mouse cell is off, and the FILER> prompt comes back (RU... is RUN;
                 R on its own is rename). Z80: a 16 bit address, $6000 if none, called
                 with the filer's stack and back with RET (any registers may change;
                 the same page 0 and mouse cell clean-up afterwards)
    T path type  change a file's type (T path BAS, T path $FC, T path TYPE=BAS),
                 keeping its access, aux type and modification date; a directory or a
                 volume: $4B
    TY path      show a file (any file) as text: bit 7 ignored, a return or a line feed
                 (or both) a new line, other control characters as dots (TY... is
                 TYPE; T on its own is the type command above)
    H path       (HEXDUMP) show a file in hex: "oooooo- hh hh ...  - text", 16 bytes
                 a line (8, and no text, in 40 columns)
                 Both stop at a full screen: "-- press space to continue --" (any other
                 key stops), after 16, 33 or 67 lines in text modes 8, 9 and 10. The
                 catalog (C, BASIC's CATALOG, Forth's CAT) pages the same way
    E path [addr len]
                 edit a text file in the screen editor (docs/editor.md): it's loaded
                 (a file that isn't there is a new, empty one), ^O S saves it, and ^O X
                 asks "Save the changes (Y/N, Esc goes on editing)?" if there are any.
                 The editor's buffer is addr, len bytes (hex) if given; else, in BASIC's
                 FILER, BASIC's free memory (BASIC puts it at $1288/$128C, with "EDBF"
                 at $1284, while the filer runs); else $100000-$17AFFF (plain RAM: the
                 same as with the 2MB memory map). The filer calls
                 the editor's second entry (+4 on the 68000, +3 on the 65816) with the
                 table at $1290 (on the 65816 through a JSL it writes at $12A0). Without
                 an editor: "No editor"
    FO [path]    Forth (docs/forth.md): calls $FF4000 (68000: JSR with A0 = the path,
                 counted, or 0; 65816: JSL with A/X = the path's address and bank, or
                 0/0), which INCLUDEs the file first; BYE comes back to the filer.
                 Without Forth: "No Forth". A program Forth saved (SAVE) is a BIN
                 file for $020000, which RU runs; one LINK made runs at its aux
                 type's address (RU name addr)
    Q            back to where it was called from
    ?            these commands

It starts with "IML Filer, ? for help" and errors print "Error $xx" plus the ProDOS
message (the table in prodos.h's names, as filer.c's errname()).

The Z80
-------

zmli.z80 (the MLI, a port of prodos.c like the others) and zfiler.z80 (the ROM filer and
CATALOG, ports of the 65816's) are part of the Z80 ROM: zrom.z80 includes them as ROM
banks $78 ($FF0000, assembled for $2000) and $79 ($FF2000, for $4000), each 8K (the
assembler stops if one outgrows it); the vectors in the fixed ROM ($0000-$1FFF) page them
in for the call and put back the banks there were (docs/z80-rom-enlargement.md).
They work like the 68000's and 65816's (the same calls, errors, messages and catalog), with
these differences.

Vectors (in the ROM, fixed: no header to look for):

    $0010  MLI      RST 10h (or CALL $0010), then DEFB call, DEFW params (read before
                    the MLI's bank is paged in at $2000, so they may be in a ROM bank)
    $0018  FILER    the ROM filer's command line (the monitor's P command)
    $0020  CATALOG  HL = a counted pathname (0: the prefix); A = the error, Z and C as
                    the MLI's
    $0028  EDIT     the screen editor, and $002B the editor on a file (docs/editor.md)

Each vector pages its ROM banks in (the MLI: bank $78 at $2000; the filer and CATALOG:
$78 at $2000 and $79 at $4000), calls it and puts back the banks there were; every
register it doesn't return something in is kept, the flags too.

Calling the MLI:

        rst $10
        defb call           ; the call number ($C0 ...)
        defw params         ; the parameter table
        ; back here: A = the error; Z set and carry clear if it's 0, carry set if it isn't

BC, DE, HL, IX and IY are kept. The MLI uses the caller's stack (under 64 bytes).

Parameter tables: ProDOS 8's own, every pointer 2 bytes (a Z80 address), positions (mark,
EOF) 3 bytes:

    $C0 CREATE          +0 7, +1 pathname(2), +3 access, +4 file_type, +5 aux_type(2),
                        +7 storage_type, +8 create_date(2), +10 create_time(2)
    $C1 DESTROY         +0 1, +1 pathname(2)
    $C2 RENAME          +0 2, +1 pathname(2), +3 new_pathname(2)
    $C3 SET_FILE_INFO   +0 7, +1 pathname(2), +3 access, +4 file_type, +5 aux_type(2),
                        +7 null_field(3), +10 mod_date(2), +12 mod_time(2)
    $C4 GET_FILE_INFO   +0 $0A, +1 pathname(2), +3 access, +4 file_type, +5 aux_type(2),
                        +7 storage_type, +8 blocks_used(2), +10 mod_date(2),
                        +12 mod_time(2), +14 create_date(2), +16 create_time(2)
    $C5 ON_LINE         +0 2, +1 unit_num (0, or 1-16 as above), +2 data_buffer(2)
    $C6 SET_PREFIX      +0 1, +1 pathname(2)
    $C7 GET_PREFIX      +0 1, +1 data_buffer(2)
    $C8 OPEN            +0 3, +1 pathname(2), +3 io_buffer(2), +5 ref_num(r)
    $C9 NEWLINE         +0 3, +1 ref_num, +2 enable_mask, +3 newline_char
    $CA READ            +0 4, +1 ref_num, +2 data_buffer(2), +4 request_count(2),
                        +6 trans_count(r,2)
    $CB WRITE           +0 4, the same
    $CC CLOSE, $CD FLUSH  +0 1, +1 ref_num
    $CE SET_MARK, $CF GET_MARK, $D0 SET_EOF, $D1 GET_EOF
                        +0 2, +1 ref_num, +2 position(3)
    $D2 SET_BUF, $D3 GET_BUF
                        +0 2, +1 ref_num, +2 io_buffer(2)

Buffers are Z80 addresses. One in a memory window ($6000-$DFFF) is used through the
window as it is mapped during the call; the MLI gives the block device the physical
address the window maps it to. A 1024 byte I/O buffer may cross from one window into
another (each 512 byte half is looked at on its own); a half that runs over a window's
end, or one in a window onto the ROM (sections 0-2), is moved through the MLI's own
block (BLK2). Buffers in the ROM ($0000-$5FFF: the fixed ROM and the ROM banks) can't be
written.

Copies (to and from the I/O buffers, the caller's buffers and that block) and clears are
done by the DMA, given the physical addresses as the windows map them: a copy that runs
from one window into the next (or from a window into the system RAM) is split at the
window's end into a DMA piece each. Only a piece the DMA can't reach (the ROM, a window
onto the ROM, the soft switches) is moved by LDIR.

Memory (the Z80's system RAM, the only RAM outside the windows):

    $E400-$E4FF  the monitor's variables (at $E4E0-$E4EB the X command's editor table;
                 at $E4F0-$E4F5 the ROM vectors')
    $E500-$E59F  the MLI's variables
    $E5A0-$E5E7  the ROM filer's and CATALOG's variables (and the trampoline the filer
                 calls the MLI through; at $E5DC-$E5E7 the E command's editor table)
    $E5F0-$E5FF  the MLI's DMA parameter block
    $E600-$E6FF  8 FCBs
    $E700-$E7F2  the prefix, the path being worked on, RENAME's old path, an entry
    $E800-$EDFF  the MLI's three work blocks
    $EE00-$F1FF  the I/O buffer of the filer and CATALOG
    $F200-$F5FF  the filer's second I/O buffer (COPY)
    $F600-$F7FF  COPY's, TYPE's and HEXDUMP's buffer; CATALOG's directory block
    $F800-$F9AB  the filer's command line, arguments and parameter tables
    $FA00-$FEFF  free
    $FF00-$FFFF  the monitor's stack (SP starts at $0000)

(The screen editor uses $EE00-$F6FF, the filer's buffers, while it runs: docs/editor.md.
The serial terminal, TE, uses $EE00-$FE7F while it runs, the filer's buffers and most of
the free part: its I/O buffers, variables and its file transfers' buffers; docs/serial.md.)

The monitor clears the MLI's set-up mark at reset (not when a program returns with RET),
so the first MLI call after a reset closes nothing and sets the boot prefix.

The ROM filer: the same commands, except that addresses and lengths are 16 bits (hex up to
FFFF): S saves any memory (up to $FFFF; past it: $56), L loads only into $6000-$DFFF (the
windows; elsewhere $56), and "Loaded $LLLL bytes at $AAAA". RU (RUN) loads the same way,
at $6000 if no address is given, then calls it. COPY moves 512 bytes at a
time. E path [addr len] edits a text file in the screen editor (zedit.z80, docs/editor.md):
addr and len are 16 bits, and without them the buffer is $6000-$DFFF ($8000 bytes). The
filer calls the editor's file entry ($002B) with the table at $E5DC. FO [path] (the ROM filer
only) starts Forth (docs/forth.md) through its vector ($0030), INCLUDEing the file path first
if there is one; BYE comes back to the filer. A program Forth saved (SAVE) is a BIN file for
$6000, which RU runs; one LINK made runs at the address it was linked for (RU name addr). The help (?) is short enough for 40 columns (M 8; the monitor
starts in mode 9, 80 columns).

BASIC
-----

(Both BASICs, the same.) File numbers 1-8, each with its 1024 byte I/O buffer at
$DE8000 + (n-1)*1024. Text files are TXT ($04), lines end with a return (13); INPUT #
also takes a line feed as a line end (and a return followed by a line feed as one).

    OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
          INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it
          is. APPEND: made if it isn't, written at its end.
    CLOSE [[#]n [, [#]n ...]]      no numbers: all of them
    PRINT #n, items                (and PRINT #n, USING ...) as PRINT, to the file; the
                                   column (for , and TAB) is counted for each file
    WRITE [#n,] items              items separated by commas, strings in quotes
    INPUT #n, var [, var ...]      fields as INPUT reads them (commas, quotes)
    LINE INPUT #n, var$            a whole line
    EOF(n)                         -1 if file n is at its end, else 0
    LOF(n)                         its length in bytes
    KILL path$                     delete a file (or an empty directory)
    NAME old$ AS new$              rename (in the same directory)
    MKDIR path$                    make a directory
    RMDIR path$                    delete an empty directory
    PREFIX [path$]                 set the prefix (alone: print it)
    CATALOG [path$]                as the filer's C command
    FILER                          the ROM filer; Ready when it quits
    SAVETEXT path$                 the program as a TXT file: the listing (as MLIST
                                   makes it), lines ending in returns; saved like SAVE
                                   (through SAVETEMP)
    LOADTEXT path$                 replace the program with a TXT file, taken in a line
                                   at a time as INGEST does (lines up to 2047
                                   characters, ending with CR, LF or both); not TXT:
                                   Bad file mode
    SAVE path$                     the program as a BAS file ($FC): the PACK format.
                                   An old file of that name is replaced safely:
                                   the program goes to SAVETEMP in the same
                                   directory, which is closed, then the old file is
                                   DESTROYed and SAVETEMP RENAMEd to the name; an
                                   error before that DESTROYs SAVETEMP and leaves
                                   the old file. A directory (or volume) of that
                                   name: File already exists
    LOAD path$                     a program SAVE made (as UNPACK); not BAS: Bad
                                   file mode

RUN, NEW, CLEAR, LOMEM and END close every file. BASIC's memory (HIMEM, PACK/MLIST/INGEST
targets) stays below $DE8000, the file buffers. Files #1-#8 can use all 8 of the MLI's
FCBs (ProDOS 8 has 8): with all 8 open, SAVE, LOAD, CATALOG and FILER give Too many files.
Errors (ERR numbers as GW-BASIC):

    ProDOS error                     BASIC error              ERR
    $43 invalid ref / file number    Bad file number           52
    $46                              File not found            53
    (wrong mode for the statement)   Bad file mode             54
    $50, or OPEN of an open number   File already open         55
    $27 $51 $52 $53 $5A and others   Device I/O error          57
    $47                              File already exists       58
    $48                              Disk full                 61
    $4C                              Input past end            62
    $40 $4B                          Bad file name             64
    $42 $49                          Too many files            67
    $28 $45                          Device unavailable        68
    $2B $4E                          Permission denied         70
    $44                              Path not found            76
    $4D                              Illegal function call      5

New tokens: two byte (TK_EXT then TX_n) statements TX_OPEN 22, TX_CLOSE 23, TX_WRITE 24,
TX_KILL 25, TX_NAME 26, TX_PREFIX 27, TX_CATALOG 28, TX_FILER 29, TX_MKDIR 30, TX_RMDIR
31; functions TK_EOF $F7 and TK_LOF $F8 (TK_LASTFN is $F8); statements TK_SAVE $F9 and
TK_LOAD $FA (after the functions: newstmt checks for them). AS, OUTPUT and APPEND aren't
tokens: the statements read them as words.
