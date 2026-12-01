; HELLO for the 68000: make a text file, write a line, read it back and print it.
; Load at $21000 (bload --address 21000h hello68.bin) and run with G 21000.
; Parameter tables are the same bytes as on the 65816: little endian, 3 byte pointers.

MLI	equ	$1010		; the MLI vector: D6.B = the call number, A6 = the table
CHAROUT	equ	$1bfc12		; console: the character,
CHARREG	equ	$1bfc13		; then a write here prints it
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
