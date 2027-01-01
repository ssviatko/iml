The MLI for assembly language programmers
========================================

Both the 68000 and the 65816 have a ProDOS 8 compatible MLI ("Machine Language
Interface") in ROM: the same calls, the same parameter tables (byte for byte) and the
same error numbers on both CPUs, working on ProDOS 8 volumes (the files vol0 ... volf,
devices 0-F). This is how to use it from machine code. docs/mli.md has the design and
the internals; docs/filer.md the original proposal. The Z80 has the same MLI too, with
ProDOS 8's own 2 byte pointers: see "On the Z80" at the end.

The examples here (their sources are in docs/examples) were assembled and run on both
machines: "acme hello816.a" for the 65816, "vasmm68k_mot -Fbin -m68000 -o hello68.bin
hello68.s" for the 68000. Load one with "bload --address 21000h FILE" while the server
runs, then G 021000 (65816) or G 21000 (68000) in the monitor.


Vectors
-------

Three entry points in bank 0, filled in by the monitor at power on and reset:

    $001010   MLI       the file calls
    $001018   FILER     the ROM filer's command line (returns when the user types Q)
    $001020   CATALOG   print a directory listing, as the filer's C command

(and a fourth, $001028 EDIT, the screen editor: docs/editor.md)

If the ROM has no MLI, the MLI vector returns error $01 and the other two print
"No MLI".


Calling the MLI from the 65816
------------------------------

        JSL $001010
        !byte call              ; the call number, $C0-$D3
        !24 table               ; a 24 bit pointer to the parameter table
        ; execution goes on here, past the 4 bytes:
        ;   carry clear, A = 0: it worked
        ;   carry set, A = the ProDOS error

* Any mode: native or emulation, A and X/Y 8 or 16 bits. On return the error is in
  A's low byte (the high byte is 0 if A is 16 bits wide); Z is set if there was no
  error, carry set if there was. X, Y, D, DB, S, the register widths and the
  emulation flag are as they were.
* The call number and table pointer are part of the code, so the table's address is
  fixed when it's assembled (code in ROM must keep its tables at a fixed RAM address;
  code in RAM can also patch the 3 bytes).
* The MLI runs on the caller's stack with its own direct page; it doesn't use the
  caller's direct page. It takes at most 40 bytes of stack (leave 64). In emulation
  mode the stack is in page 1 and the MLI switches to native mode at once, so S must
  be at least $0140 (deeper, and it would write into page 0 instead of wrapping).
  CATALOG and FILER take more: call them with plenty (they need native mode anyway).
* The decimal flag can be set: the MLI clears it while it works, and the caller's P
  (decimal flag included) comes back.
* With 16 bit labels (ACME "* = ORG & $ffff", as in the examples), a label's long
  address is its bank plus the label: BANK+label, where BANK = ORG & $FF0000.

Calling the MLI from the 68000
------------------------------

        move.b #call,d6         ; the call number, $C0-$D3
        lea table,a6            ; the parameter table (any address)
        jsr $1010
        ; D0.B = the ProDOS error, the rest of D0 cleared
        ;   no error: Z set, carry clear (so BEQ/BNE test it)
        ;   an error: Z clear, carry set

Every register other than D0 is kept (D6 and A6 too). The MLI uses the caller's
stack (leave it at least 256 bytes) and runs in whatever mode the caller is in (the
monitor runs code in supervisor mode).

The parameter tables are the same bytes as on the 65816: multi-byte numbers are LITTLE
endian and pointers are 3 bytes (24 bits). Tables can be at odd addresses. With vasm,
macros like these make them easy to write (the example below uses them):

        macro PTR24                 ; a 3 byte little endian pointer
        dc.b (\1)&$ff,((\1)>>8)&$ff,((\1)>>16)&$ff
        endm
        macro LE16                  ; a 2 byte little endian number
        dc.b (\1)&$ff,((\1)>>8)&$ff
        endm

To read a 2 byte result into a register: moveq #0,d1 / move.b field+1,d1 / lsl.w #8,d1 /
move.b field,d1 (a 3 byte one: the same with one more byte).


Memory
------

Leave these alone:

    $001000-$001003  BASIC's LOMEM pointer
    $001010-$001027  the three vectors (and $001028-$00102D, the screen editor's
                     vector: docs/editor.md)
    $001100-$001FFF  the MLI's and the ROM filer's working memory
    $DE8000-$DEB7FF  BASIC's file buffers, the ROM filer's and LOAD/SAVE's I/O buffers
                     (only matters when BASIC or the filer is in use)
    $DEB000-$DECFFF  the screen editor's memory, while it runs (docs/editor.md),
    $DF0000-$DF54FF  and the screen it saves
    $DED000-$DEFFFF  the serial terminal's memory, while it runs (docs/serial.md)

plus, as usual, the monitor's and (if it's running) BASIC's memory: LOMEM-HIMEM,
$10000-$CFFFFF by default. On the 65816 also $000000-$0002FF (the monitor's and
BASIC's direct pages, page 1), $000400-$0007FF (the monitor's input line), $000F00-$000FFF (BASIC's MLI parameter tables) and the
stack; on the 68000 $000000-$0007FF (vectors and
the monitor's variables) and the stack below $10000.

Every buffer the MLI reads disk blocks into must be RAM: not the soft switches
($DFFC00-$DFFFFF), not ROM ($F00000 up) and not $00E400-$00FFFF (the 65816's bank 0 ROM). That means the I/O buffers given to OPEN and
SET_BUF; data buffers for READ, WRITE and the others can be anywhere in memory. READ
and WRITE never move the data a byte at a time: a whole block (512 bytes from a block's
start) goes straight between the disk and the data buffer, by the block device, and the
rest (the part blocks at either end, NEWLINE reads) is copied to or from the file's I/O
buffer by the DMA. Where the block device or the DMA refuses a buffer (ROM, the soft
switches) the CPU copies it instead; writes to ROM are ignored.


Pathnames and the prefix
------------------------

A pathname is a counted string: a length byte (1-64) then the characters.

* Full: "/VOLUME/DIR/FILE". Partial: "DIR/FILE" or "FILE", which the MLI adds to the
  prefix. A partial path with no prefix set is error $40.
* Names are 1-15 characters: a letter, then letters, digits and periods. Lower case is
  taken as upper case. A final "/" is allowed. Anything else: error $40.
* The prefix starts as "/NAME/" of the volume on the lowest numbered device (like
  ProDOS's boot volume); SET_PREFIX changes it, GET_PREFIX reads it.


Parameter tables
----------------

Offsets in bytes. (r) = filled in by the call; ptr = a 3 byte pointer; 2/3 = a 2 or 3
byte little endian number. The first byte is the parameter count, which must be exactly
the value shown (else error $04).

    $C0 CREATE          +0 7, +1 pathname ptr, +4 access, +5 file_type,
                        +6 aux_type (2), +8 storage_type, +9 create_date (2),
                        +11 create_time (2)
        storage_type $01 makes a file (a seedling, one empty block, EOF 0), $0D a
        directory (file type $0F is used whatever +5 says). create_date 0 = now.
    $C1 DESTROY         +0 1, +1 pathname ptr
        A directory must be empty. Not allowed: an open file ($50), a file without the
        destroy access bit ($4E), the volume itself ($4E).
    $C2 RENAME          +0 2, +1 pathname ptr, +4 new pathname ptr
        Within the same directory only ($40 otherwise). Renaming "/VOL" renames the
        volume, and if the prefix is on it, the prefix gets the new name ($40, nothing
        renamed, if the prefix would be over 64 characters). Needs the rename access
        bit; not on an open file ($50).
    $C3 SET_FILE_INFO   +0 7, +1 pathname ptr, +4 access, +5 file_type,
                        +6 aux_type (2), +8 null_field (3, ignored), +11 mod_date (2),
                        +13 mod_time (2)
        mod_date 0 = now. On a volume only the access byte is changed.
    $C4 GET_FILE_INFO   +0 $0A, +1 pathname ptr, +4 access (r), +5 file_type (r),
                        +6 aux_type (r,2), +8 storage_type (r), +9 blocks_used (r,2),
                        +11 mod_date (r,2), +13 mod_time (r,2), +15 create_date (r,2),
                        +17 create_time (r,2)
        For a volume ("/VOL"): storage_type $0F, file_type $0F, aux_type = its size in
        blocks, blocks_used = the blocks in use (so free = aux_type - blocks_used).
    $C5 ON_LINE         +0 2, +1 unit_num, +2 data_buffer ptr
        unit_num 0: every device; 16 byte records, then an end record whose first two
        bytes are 0 (up to 258 bytes in all). unit_num 1-16: device 0-15 alone (16
        bytes; an error for that device is returned as the call's error).
        A record: byte 0 = device << 4 | the name's length, then the name (no "/"). A
        length of 0 means the device has a volume file but no usable volume: byte 1 is
        the error ($52 not ProDOS, $27 I/O error). Devices without a volume file aren't
        listed (unit 0) / give $28.
    $C6 SET_PREFIX      +0 1, +1 pathname ptr (a directory or a volume; length 0 = no
                        prefix). $40 if the prefix, with its final "/", would be over
                        64 characters (a full path of 64 can be used, not made the
                        prefix)
    $C7 GET_PREFIX      +0 1, +1 data_buffer ptr (r: "/VOL/DIR/" counted: up to 66
                        bytes with the length; length 0 if there's none)
    $C8 OPEN            +0 3, +1 pathname ptr, +4 io_buffer ptr (1024 bytes),
                        +7 ref_num (r)
        Up to 8 files open ($42 after that); ref_num is 1-8. A file can only be open
        once ($50). The MLI keeps the file's current data block and index block in the
        io_buffer: don't touch it while the file is open. Directories (and the volume
        directory, by its name) can be opened and READ, not written.
    $C9 NEWLINE         +0 3, +1 ref_num, +2 enable_mask, +3 newline_char
        Mask 0: off. Otherwise a READ stops after a byte whose (byte AND mask) equals
        newline_char (that byte is included).
    $CA READ            +0 4, +1 ref_num, +2 data_buffer ptr, +5 request_count (2),
                        +7 trans_count (r,2)
        Reads from the mark, up to the request or the end of the file (or a newline
        character). trans_count is how many it read. Nothing at all because the mark is
        at the EOF: error $4C. Needs the read access bit ($4E).
    $CB WRITE           +0 4, the same fields
        Writes at the mark, moving the EOF if it passes it; trans_count is how many
        were written (also after an error such as $48, disk full). Needs the write
        access bit.
    $CC CLOSE           +0 1, +1 ref_num (0: every open file)
    $CD FLUSH           +0 1, +1 ref_num (0: every open file). Writes what's buffered
                        and updates the directory entry, keeping the file open.
    $CE SET_MARK        +0 2, +1 ref_num, +2 position (3). Beyond the EOF: $4D.
    $CF GET_MARK        +0 2, +1 ref_num, +2 position (r,3)
    $D0 SET_EOF         +0 2, +1 ref_num, +2 eof (3)
        Shrinking frees the data blocks past the new end (the storage type stays, and
        so do index blocks left empty); growing leaves the new part sparse (it reads
        as zeros and takes no blocks until written, and the storage type doesn't
        change until then). The mark moves back to the EOF if it was past it.
    $D1 GET_EOF         +0 2, +1 ref_num, +2 eof (r,3)
    $D2 SET_BUF         +0 2, +1 ref_num, +2 io_buffer ptr (the old buffer's contents
                        are copied there)
    $D3 GET_BUF         +0 2, +1 ref_num, +2 io_buffer ptr (r)

Field values
------------

Access: $80 destroy, $40 rename, $20 backup needed, $02 write, $01 read; $C3 (all but
backup) is the usual. A file without $02 is "locked" ('*' in a catalog).

Storage types: $1 seedling (up to 512 bytes), $2 sapling (up to 128K), $3 tree (up to
16M), $D directory, $E a directory's header, $F the volume directory's header.

File types: $04 TXT, $06 BIN, $0F DIR, $FC BAS (a BASIC program SAVE made), $FF SYS,
and any other ProDOS type.

Dates and times (the MLI stamps files from the machine's clock):
    date = (year % 100) << 9 | month << 5 | day     (month 1-12, day 1-31)
    time = hour << 8 | minute

Directories, read as files: each 512 byte block is prev block (2), next block (2), then
13 entries of 39 bytes ($27). The first entry of the first block is the directory's
header; an entry whose first byte is 0 is empty. An entry: +$00 storage_type << 4 |
name length, +$01 the name (15), +$10 file_type, +$11 key block (2), +$13 blocks_used
(2), +$15 EOF (3), +$18 creation date/time (4), +$1C version, +$1D min_version, +$1E
access, +$1F aux_type (2), +$21 modification date/time (4), +$25 the directory's key
block (2). (Beneath Apple ProDOS has the rest.)


Errors
------

    $00  no error                    $46  file not found
    $01  bad call number             $47  duplicate file name
    $04  bad parameter count         $48  disk full
    $27  I/O error                   $49  volume directory full (51 entries)
    $28  no device connected         $4B  unsupported storage type
    $2B  write protected             $4C  end of file
    $40  invalid pathname            $4D  position out of range
    $42  too many files open         $4E  access error
    $43  invalid reference number    $50  file is open
    $44  path not found              $52  not a ProDOS volume
    $45  volume not found            $5A  a damaged volume (see below)

$2B comes from a volume file the server can't write (its permissions, or a read-only
file system). $5A ("bit map disk address impossible") is a damaged volume: a block
number past the volume's end (in a directory entry or an index block), a key block of
0, a free bit in the bitmap past the end or for a boot, volume directory or bitmap
block, a file whose blocks include a boot, volume directory or bitmap
block, or a directory whose chain is broken (a next pointer to a boot block, a bitmap
block or past the end; a block whose previous pointer doesn't match, which is how a loop
shows). The MLI stops there rather than touch the bitmap or go round a loop; filer
VOLFILE -k shows what's wrong.


The CATALOG and FILER vectors
-----------------------------

CATALOG prints a directory listing (the format of the filer's C command, the filer
utility's -l and BASIC's CATALOG) and returns like the MLI:

  65816: native mode, A, X and Y 16 bits wide. A = the low 16 bits of a counted
         pathname, X = its bank; A = 0 and X = 0: the prefix. JSL $001020. Carry set
         and A = the error if it failed; X, Y, D, DB and the widths are kept.
  68000: A0 = a counted pathname, or 0 for the prefix. JSR $1020. D0.B = the error (Z
         set, carry clear if none); every other register kept.

The listing ends at the directory's end; any other error reading it stops the listing
and is returned. CATALOG needs a free FCB (with 8 files open: $42).

    ; print the catalog of the prefix through the CATALOG vector, then of /DOCS by name
    	!cpu 65816
    	!to "cat816.bin", plain
    ORG	= $021000
    BANK	= ORG & $ff0000
    CATALOG	= $001020
    	* = ORG & $ffff
    	rep #$30		; CATALOG wants native mode, 16 bit A/X/Y
    	!al
    	!rl
    	lda #0			; A = 0, X = 0: the prefix
    	ldx #0
    	jsl CATALOG
    	bcs +			; carry set: A = the ProDOS error
    	lda #path		; A = the path's low 16 bits,
    	ldx #BANK >> 16		; X = its bank
    	jsl CATALOG
    +	sep #$20		; (back to the monitor's widths)
    	!as
    	rtl
    path:	!byte 5
    	!tx "/DOCS"

    ; print the catalog of the prefix through the CATALOG vector, then of /DOCS by name
    CATALOG	equ	$1020
    	org $21000
    	sub.l a0,a0		; A0 = 0: the prefix
    	jsr CATALOG
    	bne .r			; D0.B = the ProDOS error (Z clear)
    	lea path,a0		; A0 = a counted pathname
    	jsr CATALOG
    .r:
    	rts
    path:	dc.b 5,"/DOCS"

FILER runs the ROM filer's command line until the user types Q: JSL $001018 (65816,
native mode, 16 bit A/X/Y) or JSR $1018 (68000).


Raw blocks
----------

The MLI's disks are block devices any program can use directly, through the soft
switches (both CPUs, the same addresses; multi-byte fields little endian):

    $DFFC92  device (bits 0-3)       $DFFC95  buffer address (4 bytes, 24 bits used)
    $DFFC93  block (2 bytes)         $DFFC90  write any value: read the block
    $DFFC99  error (after a read     $DFFC91  write any value: write the block
             or write): 0 done, $E9 no volume file, $EA can't use the file,
             $27 no such block or the buffer isn't RAM, $2B the volume file
             can't be written (its permissions, a read-only file system)

(The Z80 sees the same switches at $E090-$E099.)

Writing blocks behind the MLI's back while it has files open on that volume will
confuse it (and can damage the volume): close everything first.


Example: write a file and read it back (65816)
-----------------------------------------------

    ; HELLO for the 65816: make a text file, write a line, read it back and print it.
    ; Load at $021000 (bload --address 21000h hello816.bin) and run with G 021000.
    	!cpu 65816
    	!to "hello816.bin", plain

    ORG	= $021000		; where it's loaded
    BANK	= ORG & $ff0000		; its bank: BANK+label is a label's long address
    MLI	= $001010		; the MLI vector: JSL MLI, then the call number and the table
    CHAROUT	= $dffc12		; console: the character,
    CHARREG	= $dffc13		; then a write here prints it
    IOBUF	= $030000		; 1024 bytes for OPEN (any RAM not used by anyone else)

    	* = ORG & $ffff		; (labels are 16 bits)
    	!as			; (the monitor's G: native, 8 bit A, 16 bit X/Y)
    	!rl
    start:
    	phb			; DB = this bank, so lda/sta label reaches the tables
    	phk
    	plb
    	jsl MLI			; CREATE "HELLO" (partial: from the prefix)
    	!byte $c0
    	!24 BANK+create_p
    	bcc +
    	cmp #$47		; it's there already: fine
    	bne error
    +	jsl MLI			; OPEN it
    	!byte $c8
    	!24 BANK+open_p
    	bcs error
    	lda open_ref
    	sta eof_ref
    	sta write_ref
    	jsl MLI			; SET_EOF 0: empty it (it may be there from before)
    	!byte $d0
    	!24 BANK+eof_p
    	bcs error
    	jsl MLI			; WRITE the line
    	!byte $cb
    	!24 BANK+write_p
    	bcs error
    	jsr close
    	bcs error
    	jsl MLI			; OPEN it again
    	!byte $c8
    	!24 BANK+open_p
    	bcs error
    	lda open_ref
    	sta nl_ref
    	sta read_ref
    	jsl MLI			; NEWLINE: a READ stops after a return
    	!byte $c9
    	!24 BANK+newline_p
    	bcs error
    	jsl MLI			; READ (up to 255 bytes: one line)
    	!byte $ca
    	!24 BANK+read_p
    	bcs error
    	ldx #0			; print what came back (read_got bytes)
    -	cpx read_got
    	beq +
    	lda buffer,x
    	jsr putc
    	inx
    	bra -
    +	jsr close
    	bcs error
    	plb
    	rtl
    error:			; A = the ProDOS error: print "ERROR $xx"
    	pha
    	ldx #0
    -	lda errtext,x
    	beq +
    	jsr putc
    	inx
    	bra -
    +	pla
    	jsr puthex
    	lda #13
    	jsr putc
    	jsl MLI			; CLOSE everything that's open
    	!byte $cc
    	!24 BANK+closeall_p
    	plb
    	rtl

    close:			; CLOSE open_ref (carry set and A = the error if it fails)
    	lda open_ref
    	sta close_ref
    	jsl MLI
    	!byte $cc
    	!24 BANK+close_p
    	rts

    putc:			; print A (8 bits)
    	sta CHAROUT
    	sta CHARREG
    	rts
    puthex:			; print A as two hex digits
    	pha
    	lsr
    	lsr
    	lsr
    	lsr
    	jsr +
    	pla
    	and #$0f
    +	cmp #10
    	bcc +
    	adc #6			; (carry set: +7)
    +	adc #'0'
    	jmp putc

    ; the parameter tables (docs/mli-asm.md)
    create_p:	!byte 7			; CREATE
    		!24 BANK+path		;   pathname
    		!byte $c3		;   access: destroy, rename, write, read
    		!byte $04		;   file type: TXT
    		!16 0			;   aux type
    		!byte $01		;   storage type: a file
    		!16 0, 0		;   creation date and time: 0 = now
    open_p:		!byte 3			; OPEN
    		!24 BANK+path		;   pathname
    		!24 IOBUF		;   I/O buffer (1024 bytes)
    open_ref:	!byte 0			;   (back) the reference number
    eof_p:		!byte 2			; SET_EOF
    eof_ref:	!byte 0
    		!24 0			;   new EOF
    write_p:	!byte 4			; WRITE
    write_ref:	!byte 0
    		!24 BANK+line		;   data
    		!16 lineend-line	;   request count
    		!16 0			;   (back) transfer count
    newline_p:	!byte 3			; NEWLINE
    nl_ref:		!byte 0
    		!byte $7f		;   mask (bit 7 ignored)
    		!byte 13		;   newline character
    read_p:		!byte 4			; READ
    read_ref:	!byte 0
    		!24 BANK+buffer		;   data
    		!16 255			;   request count
    read_got:	!16 0			;   (back) transfer count
    close_p:	!byte 1			; CLOSE
    close_ref:	!byte 0
    closeall_p:	!byte 1, 0		; CLOSE 0: every file

    path:		!byte 5
    		!tx "HELLO"
    line:		!tx "Hello from the 65816 MLI!",13
    lineend:
    errtext:	!tx "ERROR $",0
    buffer:		!fill 256, 0


Example: the same on the 68000
------------------------------

    ; HELLO for the 68000: make a text file, write a line, read it back and print it.
    ; Load at $21000 (bload --address 21000h hello68.bin) and run with G 21000.
    ; Parameter tables are the same bytes as on the 65816: little endian, 3 byte pointers.

    MLI	equ	$1010		; the MLI vector: D6.B = the call number, A6 = the table
    CHAROUT	equ	$dffc12		; console: the character,
    CHARREG	equ	$dffc13		; then a write here prints it
    IOBUF	equ	$30000		; 1024 bytes for OPEN (any RAM not used by anyone else)

    ; a 3 byte little endian pointer
    	macro PTR24
    	dc.b (\1)&$ff,((\1)>>8)&$ff,((\1)>>16)&$ff
    	endm
    ; a 2 byte little endian number
    	macro LE16
    	dc.b (\1)&$ff,((\1)>>8)&$ff
    	endm
    ; call the MLI: \1 = the call number, \2 = the parameter table
    	macro MLICALL
    	move.b #\1,d6
    	lea \2,a6
    	jsr MLI
    	endm

    	org $21000
    start:
    	MLICALL $c0,create_p	; CREATE "HELLO" (partial: from the prefix)
    	beq .made
    	cmp.b #$47,d0		; it's there already: fine
    	bne error
    .made:
    	MLICALL $c8,open_p	; OPEN it
    	bne error
    	move.b open_ref,eof_ref
    	move.b open_ref,write_ref
    	MLICALL $d0,eof_p	; SET_EOF 0: empty it (it may be there from before)
    	bne error
    	MLICALL $cb,write_p	; WRITE the line
    	bne error
    	bsr close
    	bne error
    	MLICALL $c8,open_p	; OPEN it again
    	bne error
    	move.b open_ref,nl_ref
    	move.b open_ref,read_ref
    	MLICALL $c9,newline_p	; NEWLINE: a READ stops after a return
    	bne error
    	MLICALL $ca,read_p	; READ (up to 255 bytes: one line)
    	bne error
    	moveq #0,d1		; print what came back (the transfer count, little endian)
    	move.b read_got+1,d1
    	lsl.w #8,d1
    	move.b read_got,d1
    	lea buffer,a0
    	bra.s .pe
    .p:
    	move.b (a0)+,d0
    	bsr putc
    .pe:
    	dbra d1,.p
    	bsr close
    	bne error
    	rts

    error:			; D0.B = the ProDOS error: print "ERROR $xx"
    	move.l d0,d2
    	lea errtext,a0
    .t:
    	move.b (a0)+,d0
    	beq .h
    	bsr putc
    	bra .t
    .h:
    	move.b d2,d0
    	lsr.b #4,d0
    	bsr hexdig
    	move.b d2,d0
    	bsr hexdig
    	moveq #13,d0
    	bsr putc
    	MLICALL $cc,closeall_p	; CLOSE everything that's open
    	rts

    close:			; CLOSE open_ref (Z clear and D0.B = the error if it fails)
    	move.b open_ref,close_ref
    	MLICALL $cc,close_p
    	rts

    putc:			; print D0.B
    	move.b d0,CHAROUT
    	move.b d0,CHARREG
    	rts
    hexdig:			; print the low 4 bits of D0 as a hex digit
    	and.b #$0f,d0
    	add.b #'0',d0
    	cmp.b #'9'+1,d0
    	bcs putc
    	addq.b #7,d0
    	bra putc

    ; the parameter tables (docs/mli-asm.md)
    create_p:	dc.b 7			; CREATE
    		PTR24 path		;   pathname
    		dc.b $c3		;   access: destroy, rename, write, read
    		dc.b $04		;   file type: TXT
    		LE16 0			;   aux type
    		dc.b $01		;   storage type: a file
    		LE16 0			;   creation date: 0 = now
    		LE16 0			;   creation time
    open_p:		dc.b 3			; OPEN
    		PTR24 path		;   pathname
    		PTR24 IOBUF		;   I/O buffer (1024 bytes)
    open_ref:	dc.b 0			;   (back) the reference number
    eof_p:		dc.b 2			; SET_EOF
    eof_ref:	dc.b 0
    		PTR24 0			;   new EOF
    write_p:	dc.b 4			; WRITE
    write_ref:	dc.b 0
    		PTR24 line		;   data
    		LE16 lineend-line	;   request count
    		LE16 0			;   (back) transfer count
    newline_p:	dc.b 3			; NEWLINE
    nl_ref:		dc.b 0
    		dc.b $7f		;   mask (bit 7 ignored)
    		dc.b 13			;   newline character
    read_p:		dc.b 4			; READ
    read_ref:	dc.b 0
    		PTR24 buffer		;   data
    		LE16 255		;   request count
    read_got:	LE16 0			;   (back) transfer count
    close_p:	dc.b 1			; CLOSE
    close_ref:	dc.b 0
    closeall_p:	dc.b 1,0		; CLOSE 0: every file

    path:		dc.b 5,"HELLO"
    line:		dc.b "Hello from the 68000 MLI!",13
    lineend:
    errtext:	dc.b "ERROR $",0
    buffer:		ds.b 256


On the Z80
----------

zmli.z80 is the same MLI for the Z80 (ROM bank $78, paged in at $2000 by the vector for
each call: docs/z80-rom-enlargement.md): the same calls, errors and behaviour, but the
parameter tables are ProDOS 8's own, every pointer 2 bytes (a Z80 address) and positions
(mark, EOF) 3 bytes. docs/mli.md ("The Z80") lists the tables and the memory it uses.

    $0010   MLI       RST 10h (or CALL $0010), then DEFB call, DEFW table
    $0018   FILER     the ROM filer's command line
    $0020   CATALOG   HL = a counted pathname (0: the prefix)
    $0028   EDIT      the screen editor (and $002B, the editor on a file)

        rst $10
        defb $c8                ; the call number (OPEN)
        defw open_p             ; the parameter table
        ; A = the error: Z set and carry clear if it's 0, carry set if it isn't.
        ; BC, DE, HL, IX and IY are kept (the ROM banks at $2000 and $4000 too)

    open_p: defb 3              ; OPEN
            defw path           ;   pathname (counted)
            defw $c000          ;   I/O buffer (1024 bytes)
            defb 0              ;   (back) the reference number

Buffers are Z80 addresses, normally in the memory windows ($6000-$DFFF), used as the
windows are mapped during the call; an I/O buffer can't be in the ROM ($0000-$5FFF).
The MLI runs on the caller's stack (under 64 bytes). bload loads a program at a
physical address; at power on the windows map $6000-$DFFF onto themselves, so
"bload --address 6000h FILE" then G 6000 (or the filer's RU FILE) runs it.
