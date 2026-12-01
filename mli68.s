; IML MLI for the 68000 (see docs/mli.md): a ProDOS 8 MLI, a port of prodos.c (routine for
; routine: the same names, the same logic, the same errors), with the ROM filer and CATALOG.
; Assembled at MLIBASE (the next $100 boundary above BASIC; the Makefile works it out).
;
; Calling the MLI:  move.b #call,d6 / lea params,a6 / jsr $1010
;   D0.B = the error (the rest of D0 clear), Z set and C clear if none, C set if there was
;   one. Every other register is kept. The parameter tables are the ProDOS 8 ones, little
;   endian, with 3 byte pointers (docs/mli.md).
;
; Errors: the C version returns them up the call chain; here a routine that hits one
; "throws" it (bra throw): the stack goes back to the last "try" (the MLI entry, or a
; CLOSE that has to keep going), which returns it. The same results, less code.
;
; RAM (docs/mli.md):
;   $001100-$0011ff  MLI variables (the lookup result, the error catcher, ...)
;   $001200-$0012ff  ROM filer / CATALOG variables
;   $001300-$0018ff  three work blocks: blk (directories, index blocks), blk2 (the bitmap,
;                    the master index), vblk (the volume directory key block)
;   $001900-$001a3f  8 FCBs of 40 bytes
;   $001a40-$001b5f  the prefix, the path being worked on, RENAME's old path, names
;   $001c00-$001fff  ROM filer buffers (a directory block, the command line, paths)
;   $17a000-$17a3ff  the ROM filer's / CATALOG's I/O buffer

	ifnd MLIBASE
MLIBASE	equ	$1d4d00
	endif

; ---------------------------------------------------------------- equates

IO		equ	$1bfc00
IO_KEYQ_SIZE	equ	IO+$00
IO_KEYQ_WAITING	equ	IO+$01
IO_KEYQ_DEQUEUE	equ	IO+$02
IO_CON_CHAROUT	equ	IO+$12
IO_CON_REGISTER	equ	IO+$13
IO_VIDMODE	equ	IO+$20
IO_BLK		equ	IO+$90		; +0 read, +1 write, +2 device, +3 block (2), +5 address
					; (4), +9 error: all little endian
CLK_HOUR	equ	$aa		; the clock, from IO
CLK_MINUTE	equ	$ab
CLK_MONTH	equ	$ad		; 0-11
CLK_DOM		equ	$ae
CLK_YEAR	equ	$af		; 2 bytes, little endian
CLK_UPDATE	equ	$b2

ENTLEN		equ	$27		; directory entry length
ENTPB		equ	13		; entries per block

E_BADCALL	equ	$01
E_BADCOUNT	equ	$04
E_IO		equ	$27
E_NODEV		equ	$28
E_BADPATH	equ	$40
E_FCBFULL	equ	$42
E_BADREF	equ	$43
E_PATHNF	equ	$44
E_VOLNF		equ	$45
E_FILENF	equ	$46
E_DUPNAME	equ	$47
E_DISKFULL	equ	$48
E_VOLFULL	equ	$49
E_BADSTYPE	equ	$4b
E_EOF		equ	$4c
E_RANGE		equ	$4d
E_ACCESS	equ	$4e
E_OPEN		equ	$50
E_NOTPRODOS	equ	$52
E_BADBLK	equ	$5a		; bit map disk address impossible (a damaged volume)

ST_SEED		equ	$1
ST_SAPLING	equ	$2
ST_TREE		equ	$3
ST_DIR		equ	$d
ST_SUBHDR	equ	$e
ST_VOLHDR	equ	$f

; MLI variables
lk		equ	$1100		; the result of lookup (look_t):
lk_dev		equ	lk+$00		;   the device
lk_isvol	equ	lk+$01		;   the path names the volume itself
lk_dirkey	equ	lk+$02		;   (w) the key block of the directory holding the entry
lk_block	equ	lk+$04		;   (w) the block holding the entry (or a free slot)
lk_entno	equ	lk+$06		;   its number in that block
lk_name		equ	lk+$08		;   the last name in the path (counted, 16)
lk_ent		equ	lk+$18		;   a copy of the entry (39)
LKSIZE		equ	$40
m_sp		equ	$1140		; (l) the stack at the innermost try
m_pos		equ	$1144		; (w) nextname's position in path
v_bm		equ	$1146		; (w) volinfo: the bitmap's first block
v_total		equ	$1148		; (w) volinfo: the volume's size
m_trans		equ	$114a		; (w) READ/WRITE: bytes moved so far
m_istrans	equ	$114c		; nonzero: put m_trans into the parameter table
m_init		equ	$11fc		; (l) INITSIG once the MLI's RAM is set up
INITSIG		equ	$4d36384d	; "M68M"

; MLI buffers
blk		equ	$1300		; directory and general work block
blk2		equ	$1500		; second work block (bitmap, master index)
vblk		equ	$1700		; the volume directory key block (volinfo)
fcbs		equ	$1900		; the FCBs
prefix		equ	$1a40		; counted: "/VOL/DIR/" or empty (66)
path		equ	$1a90		; the full path being worked on (counted, 66)
oldp		equ	$1ae0		; RENAME: the old path (66)
m_name		equ	$1b30		; a name (counted, 16)
m_newname	equ	$1b40		; RENAME: the new name (counted, 16)
when		equ	$1b50		; CREATE: the creation date and time (4)

; an FCB (fcb_t)
F_USED		equ	0		; 1 if open
F_DEV		equ	1
F_STOR		equ	2		; storage type (may grow while open)
F_ACC		equ	3		; access
F_NLM		equ	4		; NEWLINE mask (0 = off)
F_NLC		equ	5		; NEWLINE character
F_DIRTY		equ	6		; bit 0 the data buffer, bit 1 the index buffer, bit 2 the entry
F_ENTNO		equ	7		; the entry's number in its directory block (1-13)
F_KEY		equ	8		; (w) key block
F_BUSED		equ	10		; (w) blocks used
F_DIRBLK	equ	12		; (w) the directory block holding the entry
F_DATABLK	equ	14		; (w) the disk block in the data buffer (0 = sparse)
F_IDXBLK	equ	16		; (w) the index block in the index buffer (0 = none)
F_EOF		equ	20		; (l)
F_MARK		equ	24		; (l)
F_DATAFB	equ	28		; (l) the file block in the data buffer (-1 = none)
F_IOBUF		equ	32		; (l) 1024 bytes: +0 the data block, +512 the index block
FCBSZ		equ	40
MAXFILES	equ	8

; ROM filer / CATALOG variables
f_parm		equ	$1200		; a parameter table (32)
f_ref		equ	$1220		; CATALOG: the directory's ref_num
f_first		equ	$1221		; CATALOG: the first block (skip the header)
f_short		equ	$1222		; CATALOG: the 40 column form
f_num		equ	$1230		; a number's digits (16)
f_date		equ	$1240		; a date as text (16)
f_blk		equ	$1c00		; a directory block (512)
f_line		equ	$1e00		; the command line (80)
f_arg		equ	$1e60		; its argument, counted (80)
f_save		equ	$1eb0		; CATALOG: the prefix it found (68)
f_cpath		equ	$1f00		; CATALOG: the directory's full path (68)
f_vpath		equ	$1f50		; CATALOG: the volume's path (20)
f_online	equ	$1f70		; ON_LINE's record (16)
f_iobuf		equ	$17a000		; the I/O buffer (1024)

; ---------------------------------------------------------------- macros

; RD16 off,An,Dn: Dn.l = the little endian word at off(An)
	macro RD16
	moveq #0,\3
	move.b \1+1(\2),\3
	lsl.w #8,\3
	move.b \1(\2),\3
	endm

; WR16 off,An,Dn: the word in Dn to off(An), little endian (Dn kept)
	macro WR16
	move.b \3,\1(\2)
	ror.w #8,\3
	move.b \3,\1+1(\2)
	ror.w #8,\3
	endm

; RD24 off,An,Dn: Dn.l = the little endian 3 byte number at off(An)
	macro RD24
	moveq #0,\3
	move.b \1+2(\2),\3
	swap \3
	move.b \1+1(\2),\3
	lsl.w #8,\3
	move.b \1(\2),\3
	endm

; WR24 off,An,Dn: the low 3 bytes of Dn to off(An), little endian (Dn kept)
	macro WR24
	move.b \3,\1(\2)
	ror.l #8,\3
	move.b \3,\1+1(\2)
	ror.l #8,\3
	move.b \3,\1+2(\2)
	swap \3
	endm

; print the zero terminated string \1, keeps all registers
	macro PUTS
	bsr pstr
	dc.b \1,0
	even
	endm

; ---------------------------------------------------------------- the header

	org MLIBASE

	bra.w mli			; +0 the MLI
	bra.w filer			; +4 the ROM filer
	dc.b "IMLPRDOS"			; +8
	dc.l MLIBASE			; +16 where this was assembled for
	dc.w $0100			; +20 version
	bra.w catalog			; +22 CATALOG

; ================================================================ the ROM filer

; the FILER vector: a command line, back to the caller on Q
filer:
	movem.l d0-d7/a0-a6,-(sp)
	PUTS <"IML Filer, ? for help",13>
.loop:
	PUTS "FILER>"
	bsr getline
	bsr skipsp
	move.b (a0),d0
	beq .loop
	bsr upcase
	move.b d0,d5
	; the argument: whatever follows the first space
.fs:
	move.b (a0),d0
	beq .ea
	cmp.b #' ',d0
	beq .sp
	addq.l #1,a0
	bra .fs
.sp:
	bsr skipsp
.ea:
	lea f_arg+1,a1
	moveq #0,d1
.ca:
	move.b (a0)+,d0
	beq .tr
	move.b d0,(a1)+
	addq.w #1,d1
	bra .ca
.tr:
	lea f_arg,a1
.t2:
	tst.w d1			; trailing spaces off
	beq .te
	cmp.b #' ',(a1,d1.w)
	bne .te
	subq.w #1,d1
	bra .t2
.te:
	move.b d1,f_arg
	cmp.b #'O',d5
	beq .o
	cmp.b #'P',d5
	beq .p
	cmp.b #'C',d5
	beq .c
	cmp.b #'Q',d5
	beq .q
	cmp.b #'?',d5
	beq .h
	PUTS <"?",13>
	bra .loop

	; O: the volumes online, one ON_LINE call per device
.o:
	moveq #1,d4
.ol:
	lea f_parm,a6
	move.b #2,(a6)
	move.b d4,1(a6)
	move.l #f_online,d0
	bsr putptr2
	move.b #$c5,d6
	bsr mli
	beq .ook
	cmp.b #E_NODEV,d0
	beq .on			; no volume file: nothing to say
	move.b d0,d2
	move.b d4,d0
	subq.b #1,d0
	bsr pnib
	PUTS "  (error $"
	move.b d2,d0
	bsr phex8
	PUTS <")",13>
	bra .on
.ook:
	move.b d4,d0
	subq.b #1,d0
	bsr pnib
	PUTS "  /"
	lea f_online,a0
	moveq #0,d1
	move.b (a0)+,d1
	and.b #$0f,d1
	bsr pchars
	bsr crlf
.on:
	addq.b #1,d4
	cmp.b #16,d4
	bls .ol
	bra .loop

	; P [path]: set the prefix, or show it
.p:
	lea f_parm,a6
	move.b #1,(a6)
	tst.b f_arg
	beq .ps
	move.l #f_arg,d0
	bsr putptr1
	move.b #$c6,d6
	bsr mli
	beq .loop
	bsr perr
	bra .loop
.ps:
	move.l #f_arg,d0
	bsr putptr1
	move.b #$c7,d6
	bsr mli
	lea f_arg,a0
	moveq #0,d1
	move.b (a0)+,d1
	bne .pp
	PUTS <"No prefix",13>
	bra .loop
.pp:
	bsr pchars
	bsr crlf
	bra .loop

	; C [path]: catalog
.c:
	lea f_arg,a0
	bsr catalog
	beq .loop
	bsr perr
	bra .loop

.h:
	PUTS <"O          volumes online",13>
	PUTS <"P [path]   set the prefix (P alone shows it)",13>
	PUTS <"C [path]   catalog (the prefix if no path)",13>
	PUTS <"Q          quit",13>
	PUTS <"?          help",13>
	bra .loop

.q:
	movem.l (sp)+,d0-d7/a0-a6
	rts

; print "Error $xx: message" for the error in D0.B
perr:
	movem.l d0-d1/a0,-(sp)
	move.b d0,d1
	PUTS "Error $"
	bsr phex8
	PUTS ": "
	lea errtab(pc),a0
.l:
	move.b (a0)+,d0
	beq .p			; (the end: "error")
	cmp.b d0,d1
	beq .p
.s:
	tst.b (a0)+
	bne .s
	bra .l
.p:
	bsr puts
	bsr crlf
	movem.l (sp)+,d0-d1/a0
	rts

; the messages (filer.c's errname())
errtab:
	dc.b E_IO,"I/O error",0
	dc.b E_NODEV,"no device",0
	dc.b $2b,"write protected",0
	dc.b E_BADPATH,"invalid pathname",0
	dc.b E_FCBFULL,"too many files open",0
	dc.b E_BADREF,"invalid reference number",0
	dc.b E_PATHNF,"path not found",0
	dc.b E_VOLNF,"volume not found",0
	dc.b E_FILENF,"file not found",0
	dc.b E_DUPNAME,"duplicate file name",0
	dc.b E_DISKFULL,"disk full",0
	dc.b E_VOLFULL,"volume directory full",0
	dc.b E_BADSTYPE,"unsupported storage type",0
	dc.b E_EOF,"end of file",0
	dc.b E_RANGE,"position out of range",0
	dc.b E_ACCESS,"access error",0
	dc.b E_OPEN,"file is open",0
	dc.b E_NOTPRODOS,"not a ProDOS volume",0
	dc.b E_BADBLK,"damaged volume",0
	dc.b 0,"error",0
	even

; the 3 byte pointer D0 into f_parm+1 (putptr1) or f_parm+2 (putptr2), little endian
putptr1:
	move.l a0,-(sp)
	lea f_parm+1,a0
	bra putptr
putptr2:
	move.l a0,-(sp)
	lea f_parm+2,a0
putptr:
	WR24 0,a0,d0
	move.l (sp)+,a0
	rts

; ---------------------------------------------------------------- CATALOG

; the CATALOG vector: print the catalog of the directory A0 (a counted path, or 0: the
; prefix). D0.B = the error, Z and C as the MLI, every other register kept
catalog:
	movem.l d1-d7/a0-a6,-(sp)
	lea f_parm,a6
	move.l a0,d7
	; the prefix as it is
	move.b #1,(a6)
	move.l #f_save,d0
	bsr putptr1
	move.b #$c7,d6
	bsr mli
	; SET_PREFIX checks the path (a directory) and makes it a full one; GET_PREFIX gets it
	tst.l d7
	beq .np
	move.l d7,a0
	tst.b (a0)
	beq .np
	move.l d7,d0
	bsr putptr1
	move.b #$c6,d6
	bsr mli
	bne .x
.np:
	move.l #f_cpath,d0
	bsr putptr1
	move.b #$c7,d6
	bsr mli
	lea f_save,a0			; the prefix back as it was
	lea prefix,a1
	moveq #67,d0
.rp:
	move.b (a0)+,(a1)+
	dbra d0,.rp
	moveq #E_BADPATH,d0
	tst.b f_cpath
	beq .x				; no path and no prefix
	cmp.b #8,IO_VIDMODE
	seq f_short
	; the directory's path
	lea f_cpath,a0
	moveq #0,d1
	move.b (a0)+,d1
	cmp.w #1,d1
	bls .p1
	subq.w #1,d1
.p1:
	bsr pchars
	bsr crlf
	bsr crlf
	lea hdr80(pc),a0
	tst.b f_short
	beq .h
	lea hdr40(pc),a0
.h:
	bsr puts
	bsr crlf
	bsr crlf
	; the entries
	move.b #3,(a6)
	move.l #f_cpath,d0
	bsr putptr1
	move.l #f_iobuf,d0
	WR24 4,a6,d0
	move.b #$c8,d6
	bsr mli
	bne .x
	move.b 7(a6),f_ref
	st f_first
.rd:
	lea f_parm,a6
	move.b #4,(a6)
	move.b f_ref,1(a6)
	move.l #f_blk,d0
	bsr putptr2
	move.w #512,d0
	WR16 5,a6,d0
	move.b #$ca,d6
	bsr mli
	beq .rk
	cmp.b #E_EOF,d0			; the end; any other error is returned
	beq .dn
	move.l d0,d7
	bsr .close
	move.l d7,d0
	bra .x
.rk:
	RD16 7,a6,d0
	cmp.w #512,d0
	bne .dn
	moveq #1,d5
	tst.b f_first
	beq .e
	moveq #2,d5
.e:
	move.w d5,d0
	lea f_blk,a0
	bsr entry
	move.b (a0),d0
	lsr.b #4,d0
	beq .ne
	move.l a0,a2
	bsr pentry
.ne:
	addq.w #1,d5
	cmp.w #ENTPB,d5
	bls .e
	sf f_first
	bra .rd
.dn:
	bsr .close
	; the volume: /VOL from the path
	lea f_cpath+1,a0
	lea f_vpath+1,a1
	moveq #0,d1
.v:
	move.b (a0)+,d0
	cmp.b #'/',d0
	bne .v1
	tst.w d1
	bne .v2
.v1:
	move.b d0,(a1)+
	addq.w #1,d1
	cmp.b f_cpath,d1
	bcs .v
.v2:
	move.b d1,f_vpath
	move.b #$0a,(a6)
	move.l #f_vpath,d0
	bsr putptr1
	move.b #$c4,d6
	bsr mli
	bne .x
	bsr crlf
	RD16 6,a6,d3			; the total
	RD16 9,a6,d4			; used
	tst.b f_short
	bne .fs
	PUTS "BLOCKS FREE:"
	bsr .free
	PUTS "     BLOCKS USED:"
	bsr .used
	PUTS "     TOTAL BLOCKS:"
	bra .tot
.fs:
	PUTS "FREE:"
	bsr .free
	PUTS " USED:"
	bsr .used
	PUTS " TOTAL:"
.tot:
	move.l d3,d0
	bsr .n5
	bsr crlf
	moveq #0,d0
.x:
	movem.l (sp)+,d1-d7/a0-a6
	and.l #$ff,d0
	beq .r
	ori.b #1,ccr
.r:
	rts
.free:
	move.l d3,d0
	sub.l d4,d0
	bra .n5
.used:
	move.l d4,d0
.n5:
	moveq #5,d1
	bra pdec
.close:
	lea f_parm,a6
	move.b #1,(a6)
	move.b f_ref,1(a6)
	move.b #$cc,d6
	bra mli

hdr80:
	dc.b " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE",0
hdr40:
	dc.b " NAME            TYPE BLOCKS MODIFIED",0
	even

; print the catalog line of the entry at A2
pentry:
	movem.l d0-d3/a0-a2,-(sp)
	moveq #' ',d0
	btst #1,$1e(a2)
	bne .w
	moveq #'*',d0
.w:
	bsr putc
	moveq #0,d1
	move.b (a2),d1
	and.b #$0f,d1
	lea 1(a2),a0
	moveq #15,d2
	bsr ppad
	bsr space
	move.b $10(a2),d0
	bsr ptype
	bsr space
	RD16 $13,a2,d0
	moveq #6,d1
	bsr pdec
	RD16 $21,a2,d0			; modified
	RD16 $23,a2,d1
	bsr datetext
	tst.b f_short
	beq .l
	bsr space
	lea f_date,a0
	moveq #9,d1
	bsr pchars
	bra .e
.l:
	bsr space
	bsr space
	lea f_date,a0
	moveq #15,d1
	bsr pchars
	bsr space
	bsr space
	RD16 $18,a2,d0			; created
	RD16 $1a,a2,d1
	bsr datetext
	lea f_date,a0
	moveq #15,d1
	bsr pchars
	bsr space
	RD24 $15,a2,d0
	moveq #8,d1
	bsr pdec
	RD16 $1f,a2,d3			; the aux type
	cmp.b #$04,$10(a2)
	bne .b
	PUTS "  R="
	move.l d3,d0
	moveq #5,d1
	bsr pdec
	bra .e
.b:
	cmp.b #$06,$10(a2)
	bne .e
	PUTS "  A=$"
	move.w d3,d0
	bsr phex16
.e:
	bsr crlf
	movem.l (sp)+,d0-d3/a0-a2
	rts

; print the file type D0.B: TXT, BIN, ... or $hh (3 characters)
ptype:
	movem.l d0/a0,-(sp)
	lea types(pc),a0
.l:
	tst.b (a0)
	beq .h
	cmp.b (a0),d0
	beq .f
	addq.l #4,a0
	bra .l
.f:
	addq.l #1,a0
	moveq #3,d1
	bsr pchars
	bra .x
.h:
	move.l d0,-(sp)
	moveq #'$',d0
	bsr putc
	move.l (sp)+,d0
	bsr phex8
.x:
	movem.l (sp)+,d0/a0
	rts

types:
	dc.b $04,"TXT",$06,"BIN",$0f,"DIR",$19,"ADB",$1a,"AWP",$1b,"ASP",$ef,"PAS"
	dc.b $f0,"CMD",$fa,"INT",$fb,"IVR",$fc,"BAS",$fd,"VAR",$fe,"REL",$ff,"SYS",0
	even

; date D0.W and time D1.W -> f_date: "DD-MON-YY HH:MM" or "<NO DATE>      " (15)
datetext:
	movem.l d0-d3/a0-a1,-(sp)
	lea f_date,a0
	move.w d0,d2
	lsr.w #5,d2
	and.w #$0f,d2			; the month
	tst.w d0
	beq .nd
	tst.w d2
	beq .nd
	cmp.w #12,d2
	bhi .nd
	move.w d0,d3
	and.w #$1f,d3
	bsr .p2
	move.b #'-',(a0)+
	lea months-3(pc),a1
	add.w d2,a1
	add.w d2,a1
	add.w d2,a1
	move.b (a1)+,(a0)+
	move.b (a1)+,(a0)+
	move.b (a1)+,(a0)+
	move.b #'-',(a0)+
	move.w d0,d3
	lsr.w #8,d3
	lsr.w #1,d3
	moveq #100,d2
	bsr .mod
	move.b #' ',(a0)+
	move.w d1,d3
	lsr.w #8,d3
	moveq #24,d2
	bsr .mod
	move.b #':',(a0)+
	move.w d1,d3
	and.w #$ff,d3
	moveq #60,d2
	bsr .mod
	bra .x
.nd:
	lea nodate(pc),a1
	moveq #14,d2
.c:
	move.b (a1)+,(a0)+
	dbra d2,.c
.x:
	movem.l (sp)+,d0-d3/a0-a1
	rts
.mod:					; D3.W modulo D2.W, as 2 digits
	and.l #$ffff,d3
	divu d2,d3
	clr.w d3
	swap d3
.p2:					; D3.W (0-99) as 2 digits at (A0)+
	and.l #$ffff,d3
	divu #10,d3
	add.b #'0',d3
	move.b d3,(a0)+
	swap d3
	add.b #'0',d3
	move.b d3,(a0)+
	rts

months:
	dc.b "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
nodate:
	dc.b "<NO DATE>      "
	even

; print D0.L in decimal, right aligned in D1.W columns
pdec:
	movem.l d0-d4/a0,-(sp)
	lea f_num+12,a0
	moveq #0,d4
.l:
	bsr div10
	add.b #'0',d2
	move.b d2,-(a0)
	addq.w #1,d4
	tst.l d0
	bne .l
	move.w d1,d3
	sub.w d4,d3
	ble .p
	subq.w #1,d3
.s:
	bsr space
	dbra d3,.s
.p:
	move.w d4,d1
	bsr pchars
	movem.l (sp)+,d0-d4/a0
	rts

; D0.L / 10 -> D0.L, the remainder in D2.L
div10:
	movem.l d1/d3,-(sp)
	move.l d0,d1
	clr.w d1
	swap d1
	divu #10,d1			; the high word: remainder:quotient
	move.w d1,d3
	swap d3
	move.w d0,d1
	divu #10,d1			; the remainder and the low word
	move.w d1,d3
	swap d1
	moveq #0,d2
	move.w d1,d2
	move.l d3,d0
	movem.l (sp)+,d1/d3
	rts

; ---------------------------------------------------------------- console i/o
; (as the monitor's: mrom.s is assembled separately)

putc:
	move.b d0,IO_CON_CHAROUT
	move.b d0,IO_CON_REGISTER
	rts

crlf:
	move.l d0,-(sp)
	moveq #13,d0
	bsr putc
	move.l (sp)+,d0
	rts

space:
	move.l d0,-(sp)
	moveq #' ',d0
	bsr putc
	move.l (sp)+,d0
	rts

; print the zero terminated string that follows the call. keeps all registers
pstr:
	move.l a0,-(sp)
	move.l d0,-(sp)
	move.l 8(sp),a0
.l:
	move.b (a0)+,d0
	beq .e
	bsr putc
	bra .l
.e:
	move.l a0,d0
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,8(sp)
	move.l (sp)+,d0
	move.l (sp)+,a0
	rts

; print the zero terminated string at A0. keeps all registers
puts:
	movem.l d0/a0,-(sp)
.l:
	move.b (a0)+,d0
	beq .e
	bsr putc
	bra .l
.e:
	movem.l (sp)+,d0/a0
	rts

; print D1.W characters from A0. keeps all registers
pchars:
	movem.l d0-d1/a0,-(sp)
	bra .n
.l:
	move.b (a0)+,d0
	bsr putc
.n:
	dbra d1,.l
	movem.l (sp)+,d0-d1/a0
	rts

; print D1.W characters from A0, then spaces up to D2.W columns. keeps all registers
ppad:
	movem.l d1-d2,-(sp)
	bsr pchars
	sub.w d1,d2
	ble .x
	subq.w #1,d2
.s:
	bsr space
	dbra d2,.s
.x:
	movem.l (sp)+,d1-d2
	rts

; print D0 in hex: word, byte, nibble. keep all registers
phex16:
	ror.w #8,d0
	bsr phex8
	rol.w #8,d0
phex8:
	move.l d0,-(sp)
	lsr.b #4,d0
	bsr pnib
	move.l (sp),d0
	bsr pnib
	move.l (sp)+,d0
	rts
pnib:
	move.l d0,-(sp)
	and.b #$0f,d0
	cmp.b #10,d0
	bcs .d
	addq.b #7,d0
.d:
	add.b #'0',d0
	bsr putc
	move.l (sp)+,d0
	rts

; wait for a key, return it in D0
getc:
	tst.b IO_KEYQ_SIZE
	beq getc
	moveq #0,d0
	move.b IO_KEYQ_WAITING,d0
	move.b d0,IO_KEYQ_DEQUEUE
	rts

; read a line into f_line (backspace edits). returns A0 = f_line
getline:
	movem.l d0-d1,-(sp)
	lea f_line,a0
	moveq #0,d1
.l:
	bsr getc
	cmp.b #13,d0
	beq .cr
	cmp.b #8,d0
	beq .bs
	cmp.b #$20,d0
	bcs .l
	cmp.w #76,d1
	bcc .l
	move.b d0,(a0)+
	addq.w #1,d1
	bsr putc
	bra .l
.bs:
	tst.w d1
	beq .l
	subq.w #1,d1
	subq.l #1,a0
	PUTS <8,' ',8>
	bra .l
.cr:
	clr.b (a0)
	bsr crlf
	movem.l (sp)+,d0-d1
	lea f_line,a0
	rts

skipsp:
	cmp.b #' ',(a0)
	bne .e
	addq.l #1,a0
	bra skipsp
.e:
	rts

upcase:
	cmp.b #'a',d0
	bcs .e
	cmp.b #'z'+1,d0
	bcc .e
	sub.b #$20,d0
.e:
	rts

; ================================================================ the MLI

; the MLI vector: D6.B = the call, A6 = its parameter table
mli:
	movem.l d1-d7/a0-a6,-(sp)
	bsr mlinit
	clr.b m_istrans
	lea calltab(pc),a0
.f:
	move.b (a0),d1
	beq .bad
	cmp.b d1,d6
	beq .got
	addq.l #4,a0
	bra .f
.bad:
	moveq #E_BADCALL,d0
	bra .x
.got:
	moveq #E_BADCOUNT,d0
	move.b 1(a0),d1
	cmp.b (a6),d1
	bne .x
	lea calltab(pc),a1
	add.w 2(a0),a1
	bsr try
.x:
	tst.b m_istrans
	beq .r
	move.w m_trans,d1		; READ/WRITE: trans_count, even after an error
	WR16 7,a6,d1
.r:
	movem.l (sp)+,d1-d7/a0-a6
	and.l #$ff,d0
	beq .ok
	ori.b #1,ccr
.ok:
	rts

; call number, pcount, the routine
calltab:
	dc.b $c0,7
	dc.w pd_create-calltab
	dc.b $c1,1
	dc.w pd_destroy-calltab
	dc.b $c2,2
	dc.w pd_rename-calltab
	dc.b $c3,7
	dc.w pd_set_file_info-calltab
	dc.b $c4,$0a
	dc.w pd_get_file_info-calltab
	dc.b $c5,2
	dc.w pd_on_line-calltab
	dc.b $c6,1
	dc.w pd_set_prefix-calltab
	dc.b $c7,1
	dc.w pd_get_prefix-calltab
	dc.b $c8,3
	dc.w pd_open-calltab
	dc.b $c9,3
	dc.w pd_newline-calltab
	dc.b $ca,4
	dc.w pd_read-calltab
	dc.b $cb,4
	dc.w pd_write-calltab
	dc.b $cc,1
	dc.w pd_close-calltab
	dc.b $cd,1
	dc.w pd_flush-calltab
	dc.b $ce,2
	dc.w pd_set_mark-calltab
	dc.b $cf,2
	dc.w pd_get_mark-calltab
	dc.b $d0,2
	dc.w pd_set_eof-calltab
	dc.b $d1,2
	dc.w pd_get_eof-calltab
	dc.b $d2,2
	dc.w pd_set_buf-calltab
	dc.b $d3,2
	dc.w pd_get_buf-calltab
	dc.b 0
	even

; the first call after power on (the MLI's RAM doesn't have the signature): pd_init
mlinit:
	cmp.l #INITSIG,m_init
	beq .r
	movem.l d0/a0,-(sp)
	lea fcbs,a0
	move.w #FCBSZ*MAXFILES-1,d0
.c:
	clr.b (a0)+
	dbra d0,.c
	bsr bootprefix
	move.l #INITSIG,m_init
	movem.l (sp)+,d0/a0
.r:
	rts

; pd_boot_prefix: the prefix = "/NAME/" of the lowest numbered device with a ProDOS volume
; (none if there's none)
bootprefix:
	movem.l d0-d2/a0-a1,-(sp)
	clr.b prefix
	moveq #0,d2
.l:
	move.b d2,d0
	moveq #2,d1
	lea blk,a0
	bsr rdnt
	bne .n
	bsr isvolhdr
	beq .n
	lea blk+4,a0
	moveq #0,d0
	move.b (a0)+,d0
	and.b #$0f,d0
	lea prefix+2,a1
	bsr copy
	move.b #'/',prefix+1
	move.b #'/',(a1,d0.w)
	addq.b #2,d0
	move.b d0,prefix
	bra .x
.n:
	addq.b #1,d2
	cmp.b #16,d2
	bcs .l
.x:
	movem.l (sp)+,d0-d2/a0-a1
	rts

; call A1 with the error catcher: a throw in it comes back here. D0.B = the error (the
; routine's D0 if it returns normally), flags set from it. Keeps D1-D7/A0-A5 (A6 is never
; changed by the MLI)
try:
	movem.l d1-d7/a0-a5,-(sp)
	move.l m_sp,-(sp)
	move.l sp,m_sp
	jsr (a1)
tryend:
	move.l (sp)+,m_sp
	movem.l (sp)+,d1-d7/a0-a5
	tst.b d0
	rts

; the error D0 back to the last try
throw:
	move.l m_sp,sp
	bra tryend

; ---------------------------------------------------------------- little helpers

; A1 = the 3 byte pointer at D0.W(A6)
pptr:
	movem.l d0-d1,-(sp)
	moveq #0,d1
	move.b 2(a6,d0.w),d1
	swap d1
	move.b 1(a6,d0.w),d1
	lsl.w #8,d1
	move.b (a6,d0.w),d1
	move.l d1,a1
	movem.l (sp)+,d0-d1
	rts

; read (rdnt) or write (wrnt) block D1.W of device D0.B with the buffer at A0. D0.L = the
; error (flags set): $E9 -> $28, $2B stays, others -> $27. keeps the other registers
rdnt:
	movem.l d1/a1,-(sp)
	lea IO_BLK,a1
	bsr blkset
	move.b d0,(a1)
	bra blkend
wrnt:
	movem.l d1/a1,-(sp)
	lea IO_BLK,a1
	bsr blkset
	move.b d0,1(a1)
blkend:
	moveq #0,d0
	move.b 9(a1),d0
	beq .x
	cmp.b #$e9,d0
	bne .wp
	moveq #E_NODEV,d0
	bra .x
.wp:
	cmp.b #$2b,d0			; write protected: as it is
	beq .x
.io:
	moveq #E_IO,d0
.x:
	movem.l (sp)+,d1/a1
	tst.b d0
	rts
blkset:
	move.b d0,2(a1)
	move.b d1,3(a1)
	lsr.w #8,d1
	move.b d1,4(a1)
	move.l a0,d1
	move.b d1,5(a1)
	lsr.l #8,d1
	move.b d1,6(a1)
	lsr.l #8,d1
	move.b d1,7(a1)
	move.b #0,8(a1)
	rts

; the same, throwing the error (and keeping D0)
rdblk:
	move.l d0,-(sp)
	bsr rdnt
	bne throw
	move.l (sp)+,d0
	rts
wrblk:
	move.l d0,-(sp)
	bsr wrnt
	bne throw
	move.l (sp)+,d0
	rts

; A0 = entry D0 (1-13) in the directory block at A0. keeps D0
entry:
	move.l d0,-(sp)
	and.w #$ff,d0
	subq.w #1,d0
	mulu #ENTLEN,d0
	lea 4(a0,d0.w),a0
	move.l (sp)+,d0
	rts

; clear the 512 bytes at A0. keeps all registers
clr512:
	movem.l d0/a0,-(sp)
	move.w #511,d0
.l:
	clr.b (a0)+
	dbra d0,.l
	movem.l (sp)+,d0/a0
	rts

; copy D0.W bytes from A0 to A1. keeps all registers
copy:
	movem.l d0/a0-a1,-(sp)
	bra .n
.l:
	move.b (a0)+,(a1)+
.n:
	dbra d0,.l
	movem.l (sp)+,d0/a0-a1
	rts

; is the counted name at A1 the entry's (A0: the storage/length byte, then the name)? Z
; set if so. keeps all registers
samename:
	movem.l d0/a0-a1,-(sp)
	move.b (a0)+,d0
	and.b #$0f,d0
	cmp.b (a1)+,d0
	bne .x
	and.w #$0f,d0
	bra .n
.l:
	cmpm.b (a0)+,(a1)+
	bne .x
.n:
	dbra d0,.l
.x:
	movem.l (sp)+,d0/a0-a1
	rts

; the time stamp for "now" into the 4 bytes at A0 (date, time). keeps all registers
stamp:
	movem.l d0-d1/a1,-(sp)
	lea IO,a1
	move.b d0,CLK_UPDATE(a1)
	moveq #0,d0
	move.b CLK_YEAR+1(a1),d0
	lsl.w #8,d0
	move.b CLK_YEAR(a1),d0
	divu #100,d0
	clr.w d0
	swap d0
	lsl.w #8,d0
	add.w d0,d0			; (year % 100) << 9
	moveq #0,d1
	move.b CLK_MONTH(a1),d1
	addq.w #1,d1
	lsl.w #5,d1
	or.w d1,d0
	moveq #0,d1
	move.b CLK_DOM(a1),d1
	or.w d1,d0
	WR16 0,a0,d0
	move.b CLK_MINUTE(a1),2(a0)
	move.b CLK_HOUR(a1),3(a0)
	movem.l (sp)+,d0-d1/a1
	rts

; ---------------------------------------------------------------- paths

; make path the full path for the counted path at A1: the prefix in front of a partial
; path, upper case. Checks every name. Throws E_BADPATH if it's no good
fullpath:
	movem.l d0-d4/a0-a2,-(sp)
	moveq #0,d1
	move.b (a1)+,d1			; n
	beq .bad
	lea path+1,a0
	moveq #0,d2			; len
	cmp.b #'/',(a1)
	beq .abs
	move.b prefix,d2
	beq .bad
	lea prefix+1,a2
	move.w d2,d0
	subq.w #1,d0
.cp:
	move.b (a2)+,(a0)+
	dbra d0,.cp
.abs:
	move.w d2,d3
	add.w d1,d3			; len + n
	cmp.w #64,d3
	bhi .bad
	subq.w #1,d1
.cc:
	move.b (a1)+,d0
	and.b #$7f,d0
	cmp.b #'a',d0
	bcs .u
	cmp.b #'z',d0
	bhi .u
	sub.b #$20,d0
.u:
	move.b d0,(a0)+
	dbra d1,.cc
	lea path,a0
	cmp.w #1,d3			; a final / is allowed
	bls .nt
	cmp.b #'/',(a0,d3.w)
	bne .nt
	subq.w #1,d3
.nt:
	move.b d3,(a0)
	; check the names: /NAME/NAME...
	moveq #1,d1			; i
.n:
	cmp.w d3,d1
	bhi .ok
	cmp.b #'/',(a0,d1.w)
	bne .bad
	addq.w #1,d1
	moveq #0,d2			; k
.c:
	cmp.w d3,d1
	bhi .e
	move.b (a0,d1.w),d0
	cmp.b #'/',d0
	beq .e
	cmp.w #15,d2
	beq .bad
	addq.w #1,d2
	cmp.b #'A',d0			; a letter, then letters, digits and dots
	bcs .nl
	cmp.b #'Z',d0
	bls .g
.nl:
	cmp.w #1,d2
	beq .bad
	cmp.b #'.',d0
	beq .g
	cmp.b #'0',d0
	bcs .bad
	cmp.b #'9',d0
	bhi .bad
.g:
	addq.w #1,d1
	bra .c
.e:
	tst.w d2
	beq .bad
	bra .n
.ok:
	movem.l (sp)+,d0-d4/a0-a2
	rts
.bad:
	moveq #E_BADPATH,d0
	bra throw

; take the next name of path from position m_pos (at a '/') into the counted name at A0.
; D0 = 0 (Z set) at the end, else 1. keeps the other registers
nextname:
	movem.l d1-d3/a1,-(sp)
	move.w m_pos,d1
	moveq #0,d3
	move.b path,d3
	cmp.w d3,d1
	bls .go
	moveq #0,d0
	bra .x
.go:
	addq.w #1,d1			; the '/'
	lea path,a1
	moveq #0,d2
.l:
	cmp.w d3,d1
	bhi .e
	cmp.b #'/',(a1,d1.w)
	beq .e
	addq.w #1,d2
	move.b (a1,d1.w),(a0,d2.w)
	addq.w #1,d1
	bra .l
.e:
	move.b d2,(a0)
	move.w d1,m_pos
	moveq #1,d0
.x:
	movem.l (sp)+,d1-d3/a1
	rts

; is the volume directory key block at A0 a ProDOS one? D0 = 1 (Z clear) if so
isvolhdr:
	tst.b (a0)
	bne .no
	tst.b 1(a0)
	bne .no
	move.b 4(a0),d0
	lsr.b #4,d0
	cmp.b #ST_VOLHDR,d0
	bne .no
	move.b 4(a0),d0
	and.b #$0f,d0
	beq .no
	cmp.b #ENTLEN,4+$1f(a0)
	bne .no
	cmp.b #ENTPB,4+$20(a0)
	bne .no
	moveq #1,d0
	rts
.no:
	moveq #0,d0
	rts

; the device with the volume named A1 (counted): D0.L, -1 = none. Reads block 2 into blk
findvol:
	movem.l d1-d2/a0,-(sp)
	moveq #0,d2
.l:
	move.b d2,d0
	moveq #2,d1
	lea blk,a0
	bsr rdnt
	bne .n
	bsr isvolhdr
	beq .n
	lea blk+4,a0
	bsr samename
	beq .f
.n:
	addq.b #1,d2
	cmp.b #16,d2
	bcs .l
	moveq #-1,d0
	bra .x
.f:
	moveq #0,d0
	move.b d2,d0
.x:
	movem.l (sp)+,d1-d2/a0
	rts

; look path up. D0 = E_NONE: the entry was found (or the path is the volume: lk_isvol).
; E_FILENF: the last name isn't there, but its directory is: lk_dirkey, lk_name, and
; lk_block/lk_entno is the first free slot (lk_block 0 if the directory has none).
; E_PATHNF, E_VOLNF. Flags set from D0. Keeps the other registers
; throws E_BADBLK unless block D1.W can be in a directory's chain: not a boot block, not
; past the end, not the bitmap (v_bm, v_total: volinfo). keeps all registers
dirok:
	cmp.w #2,d1
	bcs .bad
	cmp.w v_total,d1
	bcc .bad
	movem.l d0-d1,-(sp)
	moveq #0,d0
	move.w v_total,d0
	add.l #4095,d0
	lsr.l #8,d0
	lsr.l #4,d0			; the bitmap's blocks
	sub.w v_bm,d1
	cmp.w d0,d1
	movem.l (sp)+,d0-d1		; (the flags stay)
	bcs .bad
	rts
.bad:
	moveq #E_BADBLK,d0
	bra throw

; read block D1.W of a directory's chain on device D0.B, which comes after block D2.W (0:
; the key block), into blk (A0 = blk). Throws E_BADBLK for a damaged chain: a block that
; can't be a directory's, or one whose previous pointer isn't D2 (so a loop is caught at
; once). keeps the other registers
dirread:
	bsr dirok
	lea blk,a0
	bsr rdblk
	move.l d0,-(sp)
	RD16 0,a0,d0
	cmp.w d2,d0
	movem.l (sp)+,d0		; (the flags stay)
	bne .bad
	rts
.bad:
	moveq #E_BADBLK,d0
	bra throw

lookup:
	movem.l d1-d7/a0-a2,-(sp)
	lea lk,a0
	moveq #LKSIZE-1,d0
.cl:
	clr.b (a0)+
	dbra d0,.cl
	move.w #1,m_pos
	lea m_name,a0
	bsr nextname
	lea m_name,a1
	bsr findvol
	tst.l d0
	bmi .volnf
	move.b d0,lk_dev
	move.b d0,d7
	bsr volinfo			; (v_bm, v_total: for the directory chains)
	move.w #2,lk_dirkey
	bsr .cpname
	lea m_name,a0
	bsr nextname
	bne .walk
	move.b #1,lk_isvol
	lea blk,a0
	moveq #1,d0
	bsr entry
	lea lk_ent,a1
	moveq #ENTLEN,d0
	bsr copy
	moveq #0,d0
	bra .x
.walk:
	bsr .cpname
	; search the directory lk_dirkey for the name
	move.w lk_dirkey,d4		; b
	moveq #0,d2			; the previous block
	moveq #2,d5			; e
	moveq #0,d6			; found
	clr.w lk_block
.b:
	tst.w d4
	beq .d
	move.b d7,d0
	move.w d4,d1
	bsr dirread
.e:
	cmp.w #ENTPB,d5
	bhi .nb
	lea blk,a0
	move.w d5,d0
	bsr entry
	move.b (a0),d0
	lsr.b #4,d0
	bne .used
	tst.w lk_block			; a free slot
	bne .nx
	move.w d4,lk_block
	move.b d5,lk_entno
	bra .nx
.used:
	lea m_name,a1
	bsr samename
	bne .nx
	move.w d4,lk_block
	move.b d5,lk_entno
	lea lk_ent,a1
	moveq #ENTLEN,d0
	bsr copy
	moveq #1,d6
	bra .d
.nx:
	addq.w #1,d5
	bra .e
.nb:
	lea blk,a0
	move.w d4,d2
	RD16 2,a0,d4
	moveq #1,d5
	bra .b
.d:
	lea m_name,a0
	bsr nextname
	move.b d0,d3			; more
	tst.b d6
	bne .fd
	moveq #E_FILENF,d0
	tst.b d3
	beq .x
	moveq #E_PATHNF,d0
	bra .x
.fd:
	tst.b d3
	bne .more
	moveq #0,d0
	bra .x
.more:
	move.b lk_ent,d0
	lsr.b #4,d0
	cmp.b #ST_DIR,d0
	beq .dir
	moveq #E_PATHNF,d0		; a file in the middle of the path
	bra .x
.dir:
	lea lk_ent,a0
	RD16 $11,a0,d0
	move.w d0,lk_dirkey
	bra .walk
.volnf:
	moveq #E_VOLNF,d0
.x:
	movem.l (sp)+,d1-d7/a0-a2
	tst.b d0
	rts
.cpname:
	lea m_name,a0
	lea lk_name,a1
	moveq #16,d0
	bra copy

; is the entry at device D0.B, block D1.W, number D2.B open? Throws E_OPEN if so
isopen:
	movem.l d3/a0,-(sp)
	lea fcbs,a0
	moveq #MAXFILES-1,d3
.l:
	tst.b F_USED(a0)
	beq .n
	cmp.b F_DEV(a0),d0
	bne .n
	cmp.w F_DIRBLK(a0),d1
	bne .n
	cmp.b F_ENTNO(a0),d2
	bne .n
	moveq #E_OPEN,d0
	bra throw
.n:
	lea FCBSZ(a0),a0
	dbra d3,.l
	movem.l (sp)+,d3/a0
	rts

; ---------------------------------------------------------------- the bitmap

; the volume's bitmap block and size (device D0.B) -> v_bm, v_total. Reads block 2 into
; vblk (its own buffer: the bitmap is worked on while blk holds a directory or an index
; block). Throws E_NOTPRODOS. keeps all registers
volinfo:
	movem.l d0-d1/a0,-(sp)
	moveq #2,d1
	lea vblk,a0
	bsr rdblk
	bsr isvolhdr
	beq .np
	lea vblk+4,a0
	RD16 $23,a0,d0
	move.w d0,v_bm
	RD16 $25,a0,d0
	move.w d0,v_total
	movem.l (sp)+,d0-d1/a0
	rts
.np:
	moveq #E_NOTPRODOS,d0
	bra throw

; allocate a block (zeroed on the disk) on device D0.B -> D0.L. Throws E_DISKFULL if
; there's none. keeps the other registers
alloc:
	movem.l d1-d7/a0,-(sp)
	move.b d0,d7
	bsr volinfo
	moveq #0,d6			; base
.bl:
	moveq #0,d0
	move.w v_total,d0
	cmp.l d0,d6
	bcc .full
	move.l d6,d5
	moveq #12,d0
	lsr.l d0,d5
	add.w v_bm,d5			; the bitmap block
	move.b d7,d0
	move.w d5,d1
	lea blk2,a0
	bsr rdblk
	moveq #0,d4			; i
.by:
	move.b (a0,d4.w),d3
	bne .found
	addq.w #1,d4
	cmp.w #512,d4
	bcs .by
	add.l #4096,d6
	bra .bl
.found:
	moveq #7,d2
.bt:
	btst d2,d3
	bne .gb
	subq.w #1,d2
	bra .bt
.gb:
	move.l d4,d1
	lsl.l #3,d1
	add.l d6,d1
	moveq #7,d0
	sub.w d2,d0
	add.l d0,d1			; b = base + i * 8 + bit
	moveq #0,d0
	move.w v_total,d0
	cmp.l d0,d1
	bcc .bad			; a free bit past the end: a damaged bitmap
	cmp.l #6,d1			; (or for a boot, volume directory or bitmap block)
	bcs .bad
	add.l #4095,d0
	lsr.l #8,d0
	lsr.l #4,d0			; the bitmap's blocks
	move.w d1,d3
	sub.w v_bm,d3
	cmp.w d0,d3
	bcs .bad
	bclr d2,(a0,d4.w)
	move.l d1,d3
	move.b d7,d0
	move.w d5,d1
	bsr wrblk
	bsr clr512
	move.b d7,d0
	move.w d3,d1
	bsr wrblk
	move.l d3,d0
	movem.l (sp)+,d1-d7/a0
	rts
.full:
	moveq #E_DISKFULL,d0
	bra throw
.bad:
	moveq #E_BADBLK,d0
	bra throw

; free block D1.W of device D0.B (0 is ignored: a sparse pointer). Throws E_BADBLK (a
; damaged volume) for a block past the end, a boot or volume directory block (0-5) or a
; bitmap block. keeps all registers
release:
	tst.w d1
	beq .r
	movem.l d0-d3/a0,-(sp)
	move.b d0,d2
	move.w d1,d3
	bsr volinfo
	cmp.w v_total,d3
	bcc .bad
	cmp.w #6,d3
	bcs .bad
	moveq #0,d0
	move.w v_total,d0
	add.l #4095,d0
	lsr.l #8,d0
	lsr.l #4,d0			; the bitmap's blocks
	move.w d3,d1
	sub.w v_bm,d1
	cmp.w d0,d1
	bcs .bad
	move.b d2,d0			; (the device again)
	moveq #0,d1
	move.w d3,d1
	lsr.w #8,d1
	lsr.w #4,d1
	add.w v_bm,d1
	lea blk2,a0
	bsr rdblk
	move.w d3,d0
	and.w #$0fff,d0
	lsr.w #3,d0
	not.b d3			; bit 7 - (b % 8): bset uses the low 3 bits
	bset d3,(a0,d0.w)
	move.b d2,d0
	bsr wrblk
	movem.l (sp)+,d0-d3/a0
.r:
	rts
.bad:
	moveq #E_BADBLK,d0
	bra throw

; the number of free blocks of device D0.B -> D0.L
freecount:
	movem.l d1-d7/a0,-(sp)
	move.b d0,d7
	bsr volinfo
	moveq #0,d5			; n
	moveq #0,d6			; base
	moveq #0,d4
	move.w v_total,d4
.bl:
	cmp.l d4,d6
	bcc .x
	move.l d6,d1
	moveq #12,d0
	lsr.l d0,d1
	add.w v_bm,d1
	move.b d7,d0
	lea blk2,a0
	bsr rdblk
	moveq #0,d3			; i
.l:
	cmp.w #4096,d3
	bcc .nb
	move.l d6,d0
	add.l d3,d0
	cmp.l d4,d0
	bcc .nb
	move.w d3,d0
	lsr.w #3,d0
	move.b (a0,d0.w),d1
	move.w d3,d0
	and.w #7,d0
	eor.b #7,d0
	btst d0,d1
	beq .z
	addq.l #1,d5
.z:
	addq.w #1,d3
	bra .l
.nb:
	add.l #4096,d6
	bra .bl
.x:
	move.l d5,d0
	movem.l (sp)+,d1-d7/a0
	rts

; ---------------------------------------------------------------- directories

; the directory header's file count (+D2.W), device D0.B, key block D1.W. Reads the key
; block into blk. keeps all registers
dircount:
	movem.l d0-d3/a0,-(sp)
	move.b d0,d3
	lea blk,a0
	bsr rdblk
	lea blk+4,a0
	RD16 $21,a0,d0
	add.w d2,d0
	WR16 $21,a0,d0
	move.b d3,d0
	lea blk,a0
	bsr wrblk
	movem.l (sp)+,d0-d3/a0
	rts

; a free entry slot in directory lk_dirkey, adding a block to it if it's full (not the
; volume directory) -> lk_block/lk_entno. keeps all registers
freeslot:
	tst.w lk_block
	bne .r
	movem.l d0-d5/a0,-(sp)
	cmp.w #2,lk_dirkey
	bne .g
	moveq #E_VOLFULL,d0
	bra throw
.g:
	move.b lk_dev,d3
	move.w lk_dirkey,d4		; the last block of the directory
	move.b d3,d0
	bsr volinfo
	moveq #0,d2			; (the previous one)
.l:
	move.b d3,d0
	move.w d4,d1
	bsr dirread
	RD16 2,a0,d0
	tst.w d0
	beq .lst
	move.w d4,d2
	move.w d0,d4
	bra .l
.lst:
	move.b d3,d0
	bsr alloc
	move.w d0,d5			; nb
	move.b d3,d0
	move.w d4,d1
	bsr rdblk
	WR16 2,a0,d5
	bsr wrblk
	bsr clr512
	WR16 0,a0,d4
	move.w d5,d1
	bsr wrblk
	; the directory grew: its entry in its parent (the header says where)
	move.w lk_dirkey,d1
	bsr rdblk
	lea blk+4,a0
	RD16 $23,a0,d1			; pblock
	moveq #0,d2
	move.b $25(a0),d2		; pent
	bsr dirok			; (where the header says its entry is: damaged if that
	tst.b d2			; can't be)
	beq .bad
	cmp.b #ENTPB,d2
	bhi .bad
	lea blk,a0
	bsr rdblk
	move.w d2,d0
	bsr entry
	RD16 $13,a0,d0
	addq.w #1,d0
	WR16 $13,a0,d0
	RD24 $15,a0,d0
	add.l #512,d0
	WR24 $15,a0,d0
	move.b d3,d0
	lea blk,a0
	bsr wrblk
	move.w d5,lk_block
	move.b #1,lk_entno
	movem.l (sp)+,d0-d5/a0
.r:
	rts
.bad:
	moveq #E_BADBLK,d0
	bra throw

; ---------------------------------------------------------------- CREATE, DESTROY, RENAME

; copy the counted name at A1 (its characters) to A0. keeps all registers
cpname:
	movem.l d0/a0-a1,-(sp)
	moveq #0,d0
	move.b (a1)+,d0
	exg a0,a1
	bsr copy
	movem.l (sp)+,d0/a0-a1
	rts

; clear D0.W+1 bytes at A0
clrn:
	movem.l d0/a0,-(sp)
.l:
	clr.b (a0)+
	dbra d0,.l
	movem.l (sp)+,d0/a0
	rts

; $C0 CREATE: +1 pathname, +4 access, +5 file_type, +6 aux_type, +8 storage_type,
; +9 create_date, +11 create_time
pd_create:
	moveq #1,d0
	bsr pptr
	bsr fullpath
	bsr lookup
	bne .nf
	moveq #E_DUPNAME,d0		; (the volume itself too)
	bra throw
.nf:
	cmp.b #E_FILENF,d0
	bne throw
	move.b 8(a6),d4			; the storage type
	cmp.b #ST_SEED,d4
	beq .ok
	cmp.b #ST_DIR,d4
	beq .ok
	moveq #E_BADSTYPE,d0
	bra throw
.ok:
	bsr freeslot
	move.b lk_dev,d3
	move.b d3,d0
	bsr alloc
	move.w d0,d5			; key
	lea when,a0
	tst.b 9(a6)
	bne .gd
	tst.b 10(a6)
	bne .gd
	bsr stamp
	bra .w
.gd:
	move.b 9(a6),(a0)
	move.b 10(a6),1(a0)
	move.b 11(a6),2(a0)
	move.b 12(a6),3(a0)
.w:
	cmp.b #ST_DIR,d4
	bne .ent
	; the new directory's key block: its header
	lea blk,a0
	bsr clr512
	lea blk+4,a2
	move.b lk_name,d0
	or.b #ST_SUBHDR<<4,d0
	move.b d0,(a2)
	lea 1(a2),a0
	lea lk_name,a1
	bsr cpname
	move.b #$75,$10(a2)
	lea when,a0
	lea $18(a2),a1
	moveq #4,d0
	bsr copy
	move.b #$c3,$1e(a2)
	move.b #ENTLEN,$1f(a2)
	move.b #ENTPB,$20(a2)
	move.w lk_block,d0
	WR16 $23,a2,d0
	move.b lk_entno,$25(a2)
	move.b #ENTLEN,$26(a2)
	move.b d3,d0
	move.w d5,d1
	lea blk,a0
	bsr wrblk
.ent:
	; the entry
	move.b d3,d0
	move.w lk_block,d1
	lea blk,a0
	bsr rdblk
	moveq #0,d0
	move.b lk_entno,d0
	bsr entry
	move.l a0,a2
	moveq #ENTLEN-1,d0
	bsr clrn
	move.b d4,d0
	lsl.b #4,d0
	or.b lk_name,d0
	move.b d0,(a2)
	lea 1(a2),a0
	lea lk_name,a1
	bsr cpname
	move.b 5(a6),d0
	cmp.b #ST_DIR,d4
	bne .t
	moveq #$0f,d0
.t:
	move.b d0,$10(a2)
	WR16 $11,a2,d5
	moveq #1,d0
	WR16 $13,a2,d0
	moveq #0,d0
	cmp.b #ST_DIR,d4
	bne .e
	move.l #512,d0
.e:
	WR24 $15,a2,d0
	lea when,a0
	lea $18(a2),a1
	moveq #4,d0
	bsr copy
	move.b 4(a6),$1e(a2)
	move.b 6(a6),$1f(a2)
	move.b 7(a6),$20(a2)
	lea $21(a2),a1
	bsr copy
	move.w lk_dirkey,d0
	WR16 $25,a2,d0
	move.b d3,d0
	move.w lk_block,d1
	lea blk,a0
	bsr wrblk
	move.w lk_dirkey,d1
	moveq #1,d2
	bsr dircount
	moveq #0,d0
	rts

; free every block of a file (or directory) whose entry is at A2, device D3.B
freefile:
	movem.l d0-d7/a0-a2,-(sp)
	move.b (a2),d4
	lsr.b #4,d4			; st
	RD16 $11,a2,d5			; key
	move.b d3,d0
	bsr volinfo			; (v_total)
	cmp.b #ST_DIR,d4
	bne .nd
	moveq #0,d7			; (the previous block)
.dl:
	tst.w d5
	beq .x
	move.b d3,d0
	move.w d5,d1
	move.w d7,d2
	bsr dirread
	RD16 2,a0,d6			; next
	bsr release
	move.w d5,d7
	move.w d6,d5
	bra .dl
.nd:
	cmp.b #ST_SEED,d4
	bne .ns
	move.b d3,d0
	move.w d5,d1
	bsr release
	bra .x
.ns:
	; sapling or tree: the index blocks (just the one for a sapling)
	cmp.w v_total,d5
	bcc .bad
	moveq #0,d6			; i
	moveq #1,d7			; nidx
	cmp.b #ST_TREE,d4
	bne .il
	move.w #128,d7
.il:
	cmp.w d7,d6
	bcc .dn
	move.w d5,d2			; ib
	cmp.b #ST_TREE,d4
	bne .gi
	; (the master index is read again each time: blk2 and vblk are release's)
	move.b d3,d0
	move.w d5,d1
	lea blk,a0
	bsr rdblk
	lea blk+256,a1
	moveq #0,d2
	move.b (a1,d6.w),d2
	lsl.w #8,d2
	move.b (a0,d6.w),d2
.gi:
	tst.w d2
	beq .nx
	cmp.w v_total,d2
	bcc .bad
	move.b d3,d0
	move.w d2,d1
	lea blk,a0
	bsr rdblk
	lea blk+256,a1
	moveq #0,d4			; j (in order, as prodos.c: a damaged volume stops
.j:					; at the same block)
	moveq #0,d1
	move.b (a1,d4.w),d1
	lsl.w #8,d1
	move.b (a0,d4.w),d1
	bsr release
	addq.w #1,d4
	cmp.w #256,d4
	bcs .j
	move.w d2,d1
	bsr release
	move.b (a2),d4			; (st again)
	lsr.b #4,d4
.nx:
	addq.w #1,d6
	bra .il
.dn:
	cmp.b #ST_TREE,d4
	bne .x
	move.b d3,d0
	move.w d5,d1
	bsr release
.x:
	movem.l (sp)+,d0-d7/a0-a2
	rts
.bad:
	moveq #E_BADBLK,d0
	bra throw

; $C1 DESTROY: +1 pathname
pd_destroy:
	moveq #1,d0
	bsr pptr
	bsr fullpath
	bsr lookup
	bne throw
	tst.b lk_isvol
	bne .acc
	btst #7,lk_ent+$1e
	beq .acc
	move.b lk_dev,d3
	move.b d3,d0
	move.w lk_block,d1
	move.b lk_entno,d2
	bsr isopen
	move.b lk_ent,d4
	lsr.b #4,d4
	cmp.b #ST_DIR,d4
	bne .nd
	lea lk_ent,a0
	RD16 $11,a0,d1
	move.b d3,d0
	lea blk,a0
	bsr rdblk
	lea blk+4,a0
	RD16 $21,a0,d0
	tst.w d0
	bne .acc			; not empty
	bra .ff
.nd:
	cmp.b #ST_SEED,d4
	bcs .bst
	cmp.b #ST_TREE,d4
	bhi .bst
.ff:
	lea lk_ent,a2
	bsr freefile
	move.b d3,d0
	move.w lk_block,d1
	lea blk,a0
	bsr rdblk
	moveq #0,d0
	move.b lk_entno,d0
	bsr entry
	clr.b (a0)
	move.b d3,d0
	lea blk,a0
	bsr wrblk
	move.w lk_dirkey,d1
	moveq #-1,d2
	bsr dircount
	moveq #0,d0
	rts
.acc:
	moveq #E_ACCESS,d0
	bra throw
.bst:
	moveq #E_BADSTYPE,d0
	bra throw

; the new name (m_newname) into the entry at A0 (clearing the old one), storage type
; D0.B (in the high nibble) or $FF: keep the entry's
newname:
	movem.l d0/a0-a1,-(sp)
	cmp.b #$ff,d0
	bne .s
	move.b (a0),d0
.s:
	and.b #$f0,d0
	or.b m_newname,d0
	move.b d0,(a0)+
	moveq #14,d0
	bsr clrn
	lea m_newname,a1
	bsr cpname
	movem.l (sp)+,d0/a0-a1
	rts

; $C2 RENAME: +1 pathname, +4 new_pathname
pd_rename:
	moveq #1,d0
	bsr pptr
	bsr fullpath
	lea path,a0
	lea oldp,a1
	moveq #66,d0
	bsr copy
	moveq #4,d0
	bsr pptr
	bsr fullpath
	; the same directory: everything up to the last '/' must match
	lea oldp,a0
	moveq #0,d1
	move.b (a0),d1			; lo
.lo:
	cmp.b #'/',(a0,d1.w)
	beq .lo2
	subq.w #1,d1
	bra .lo
.lo2:
	lea path,a1
	moveq #0,d2
	move.b (a1),d2			; ln
.ln:
	cmp.b #'/',(a1,d2.w)
	beq .ln2
	subq.w #1,d2
	bra .ln
.ln2:
	cmp.w d1,d2
	bne .bad
	addq.l #1,a0
	addq.l #1,a1
	move.w d1,d0
	subq.w #1,d0
.cm:
	cmpm.b (a0)+,(a1)+
	bne .bad
	dbra d0,.cm
	bsr lookup
	bne .nf
	moveq #E_DUPNAME,d0
	bra throw
.bad:
	moveq #E_BADPATH,d0
	bra throw
.nf:
	cmp.b #E_FILENF,d0
	beq .ok
	cmp.w #1,d1
	bne throw
	cmp.b #E_VOLNF,d0
	bne throw
.ok:
	lea m_newname,a1
	moveq #0,d0
	move.b path,d0
	sub.w d2,d0
	move.b d0,(a1)+
	lea path+1,a0
	add.w d2,a0
	bsr copy
	lea oldp,a0
	lea path,a1
	moveq #66,d0
	bsr copy
	bsr lookup
	bne throw
	move.b lk_dev,d4
	tst.b lk_isvol
	beq .nv
	; the volume's name. If the prefix is on this volume, it gets the new name
	; (E_BADPATH if that would make it too long): D5 = its new length (0: not on it)
	moveq #0,d5
	moveq #0,d1
	move.b oldp,d1
	subq.w #1,d1			; on: the old name's length
	moveq #0,d2
	move.b prefix,d2
	move.w d1,d0
	addq.w #2,d0
	cmp.w d0,d2
	bcs .np
	lea prefix+1,a0
	lea oldp+1,a1
	move.w d1,d0			; "/NAME": on + 1 bytes
.pc:
	cmpm.b (a0)+,(a1)+
	bne .np
	dbra d0,.pc
	cmp.b #'/',(a0)
	bne .np
	move.w d2,d5
	sub.w d1,d5
	moveq #0,d0
	move.b m_newname,d0
	add.w d0,d5
	cmp.w #64,d5
	bls .np
	moveq #E_BADPATH,d0
	bra throw
.np:
	move.b d4,d0
	move.l d1,d3			; (on)
	moveq #2,d1
	lea blk,a0
	bsr rdblk
	lea blk+4,a0
	move.b #ST_VOLHDR<<4,d0
	bsr newname
	move.b d4,d0
	lea blk,a0
	bsr wrblk
	tst.w d5
	beq .vx
	; the prefix: "/" new name, then what followed the old name (by way of blk)
	lea prefix+2,a0
	add.w d3,a0
	lea blk,a1
	moveq #0,d0
	move.b prefix,d0
	sub.w d3,d0
	subq.w #1,d0			; prefix[0] - on - 1
	move.w d0,d2
	bsr copy
	lea m_newname,a0
	lea prefix+1,a1
	moveq #0,d0
	move.b (a0),d0
	addq.w #1,d0			; (over the count, which becomes '/')
	bsr copy
	move.b #'/',prefix+1
	lea blk,a0
	lea prefix+2,a1
	moveq #0,d0
	move.b m_newname,d0
	add.w d0,a1
	move.w d2,d0
	bsr copy
	move.b d5,prefix
.vx:
	moveq #0,d0
	rts
.nv:
	btst #6,lk_ent+$1e
	bne .r
	moveq #E_ACCESS,d0
	bra throw
.r:
	move.b d4,d0
	move.w lk_block,d1
	move.b lk_entno,d2
	bsr isopen
	lea blk,a0
	bsr rdblk
	moveq #0,d0
	move.b lk_entno,d0
	bsr entry
	moveq #-1,d0
	bsr newname
	move.b d4,d0
	lea blk,a0
	bsr wrblk
	move.b lk_ent,d0
	lsr.b #4,d0
	cmp.b #ST_DIR,d0
	bne .x
	; a directory's header carries its name too
	lea lk_ent,a0
	RD16 $11,a0,d1
	move.b d4,d0
	lea blk,a0
	bsr rdblk
	lea blk+4,a0
	move.b #ST_SUBHDR<<4,d0
	bsr newname
	move.b d4,d0
	lea blk,a0
	bsr wrblk
.x:
	moveq #0,d0
	rts

; ---------------------------------------------------------------- file info

; $C4 GET_FILE_INFO: +1 pathname, +4 access, +5 file_type, +6 aux_type, +8 storage_type,
; +9 blocks_used, +11 mod_date, +13 mod_time, +15 create_date, +17 create_time
pd_get_file_info:
	moveq #1,d0
	bsr pptr
	bsr fullpath
	bsr lookup
	bne throw
	lea lk_ent,a2
	move.b $1e(a2),4(a6)
	move.b (a2),d0
	lsr.b #4,d0
	move.b d0,8(a6)
	move.b $18(a2),15(a6)
	move.b $19(a2),16(a6)
	move.b $1a(a2),17(a6)
	move.b $1b(a2),18(a6)
	tst.b lk_isvol
	beq .f
	; the volume: aux = its size, blocks used = what's in use
	RD16 $25,a2,d4
	move.b lk_dev,d0
	bsr freecount
	move.b #$0f,5(a6)
	WR16 6,a6,d4
	sub.w d0,d4
	WR16 9,a6,d4
	clr.b 11(a6)
	clr.b 12(a6)
	clr.b 13(a6)
	clr.b 14(a6)
	moveq #0,d0
	rts
.f:
	move.b $10(a2),5(a6)
	move.b $1f(a2),6(a6)
	move.b $20(a2),7(a6)
	move.b $13(a2),9(a6)
	move.b $14(a2),10(a6)
	move.b $21(a2),11(a6)
	move.b $22(a2),12(a6)
	move.b $23(a2),13(a6)
	move.b $24(a2),14(a6)
	moveq #0,d0
	rts

; $C3 SET_FILE_INFO: +1 pathname, +4 access, +5 file_type, +6 aux_type, +8 null_field,
; +11 mod_date, +13 mod_time
pd_set_file_info:
	moveq #1,d0
	bsr pptr
	bsr fullpath
	bsr lookup
	bne throw
	move.b lk_dev,d3
	tst.b lk_isvol
	beq .f
	move.b d3,d0
	moveq #2,d1
	lea blk,a0
	bsr rdblk
	move.b 4(a6),4+$1e(a0)
	bsr wrblk
	moveq #0,d0
	rts
.f:
	move.b d3,d0
	move.w lk_block,d1
	lea blk,a0
	bsr rdblk
	moveq #0,d0
	move.b lk_entno,d0
	bsr entry
	move.b 4(a6),$1e(a0)
	move.b 5(a6),$10(a0)
	move.b 6(a6),$1f(a0)
	move.b 7(a6),$20(a0)
	tst.b 11(a6)
	bne .d
	tst.b 12(a6)
	bne .d
	pea (a0)
	lea $21(a0),a0
	bsr stamp
	move.l (sp)+,a0
	bra .w
.d:
	move.b 11(a6),$21(a0)
	move.b 12(a6),$22(a0)
	move.b 13(a6),$23(a0)
	move.b 14(a6),$24(a0)
.w:
	move.b d3,d0
	lea blk,a0
	bsr wrblk
	moveq #0,d0
	rts

; ---------------------------------------------------------------- ON_LINE, prefix

; $C5 ON_LINE: +1 unit_num, +2 data_buffer
pd_on_line:
	moveq #0,d4
	move.b 1(a6),d4			; unit
	cmp.b #16,d4
	bls .u
	moveq #E_NODEV,d0
	bra throw
.u:
	moveq #2,d0
	bsr pptr
	move.l a1,a3			; o
	moveq #0,d5			; first
	moveq #15,d6			; last
	tst.b d4
	beq .l
	move.b d4,d5
	subq.b #1,d5
	move.b d5,d6
.l:
	cmp.b d6,d5
	bhi .end
	move.b d5,d0
	moveq #2,d1
	lea blk,a0
	bsr rdnt
	move.b d0,d3			; err
	move.l a3,a0
	moveq #15,d0
	bsr clrn
	move.b d5,d0
	lsl.b #4,d0
	move.b d0,(a3)
	tst.b d3
	bne .e
	lea blk,a0
	bsr isvolhdr
	bne .ok
	moveq #E_NOTPRODOS,d3
.e:
	tst.b d4
	beq .e0
	move.b d3,d0
	bra throw
.e0:
	cmp.b #E_NODEV,d3
	beq .n				; no volume file: nothing to say
	move.b d3,1(a3)
	bra .adv
.ok:
	lea blk+4,a0
	moveq #0,d0
	move.b (a0)+,d0
	and.b #$0f,d0
	or.b d0,(a3)
	lea 1(a3),a1
	bsr copy
.adv:
	lea 16(a3),a3
.n:
	addq.b #1,d5
	bra .l
.end:
	tst.b d4
	bne .x
	clr.b (a3)			; the end: a record with bytes 0 and 1 both 0 (a device 0
	clr.b 1(a3)			; error record has its error in byte 1)
.x:
	moveq #0,d0
	rts

; $C6 SET_PREFIX: +1 pathname (length 0: no prefix)
pd_set_prefix:
	moveq #1,d0
	bsr pptr
	tst.b (a1)
	bne .p
	clr.b prefix
	moveq #0,d0
	rts
.p:
	bsr fullpath
	cmp.b #64,path			; with its final '/', at most 64
	bcs .ln
	moveq #E_BADPATH,d0
	bra throw
.ln:
	bsr lookup
	bne throw
	tst.b lk_isvol
	bne .ok
	move.b lk_ent,d0
	lsr.b #4,d0
	cmp.b #ST_DIR,d0
	beq .ok
	moveq #E_BADSTYPE,d0
	bra throw
.ok:
	lea path,a0
	lea prefix,a1
	moveq #0,d0
	move.b (a0),d0
	addq.w #1,d0
	bsr copy
	addq.b #1,(a1)
	move.b (a1),d0
	move.b #'/',(a1,d0.w)
	moveq #0,d0
	rts

; $C7 GET_PREFIX: +1 data_buffer
pd_get_prefix:
	moveq #1,d0
	bsr pptr
	lea prefix,a0
	moveq #0,d0
	move.b (a0),d0
	addq.w #1,d0
	bsr copy
	moveq #0,d0
	rts

; ---------------------------------------------------------------- open files

; A5 = the FCB of ref_num D0.B. Throws E_BADREF
getfcb:
	and.w #$ff,d0
	beq .bad
	cmp.w #MAXFILES,d0
	bhi .bad
	subq.w #1,d0
	mulu #FCBSZ,d0
	lea fcbs,a5
	add.w d0,a5
	tst.b F_USED(a5)
	beq .bad
	rts
.bad:
	moveq #E_BADREF,d0
	bra throw

; $C8 OPEN: +1 pathname, +4 io_buffer, +7 ref_num (r)
pd_open:
	moveq #1,d0
	bsr pptr
	bsr fullpath
	bsr lookup
	bne throw
	move.b lk_ent,d4
	lsr.b #4,d4			; st
	tst.b lk_isvol
	beq .nv
	moveq #ST_DIR,d4		; the volume directory: read like a directory
	clr.w lk_block
	clr.b lk_entno
	bra .c
.nv:
	cmp.b #ST_DIR,d4
	beq .c
	cmp.b #ST_SEED,d4
	bcs .bst
	cmp.b #ST_TREE,d4
	bls .c
.bst:
	moveq #E_BADSTYPE,d0
	bra throw
.c:
	move.b lk_dev,d0
	move.w lk_block,d1
	move.b lk_entno,d2
	bsr isopen
	lea fcbs,a5
	moveq #0,d5
.f:
	tst.b F_USED(a5)
	beq .got
	lea FCBSZ(a5),a5
	addq.w #1,d5
	cmp.w #MAXFILES,d5
	bcs .f
	moveq #E_FCBFULL,d0
	bra throw
.got:
	move.l a5,a0
	moveq #FCBSZ-1,d0
	bsr clrn
	move.b #1,F_USED(a5)
	move.b lk_dev,F_DEV(a5)
	move.b d4,F_STOR(a5)
	move.b lk_ent+$1e,F_ACC(a5)
	move.w lk_block,F_DIRBLK(a5)
	move.b lk_entno,F_ENTNO(a5)
	tst.b lk_isvol
	beq .f2
	move.w #2,F_KEY(a5)
	move.l #4*512,F_EOF(a5)
	move.b #1,F_ACC(a5)
	bra .b
.f2:
	lea lk_ent,a0
	RD16 $11,a0,d0
	move.w d0,F_KEY(a5)
	RD16 $13,a0,d0
	move.w d0,F_BUSED(a5)
	RD24 $15,a0,d0
	move.l d0,F_EOF(a5)
	cmp.b #ST_DIR,d4
	bne .b
	bclr #1,F_ACC(a5)		; directories are read only
.b:
	moveq #4,d0
	bsr pptr
	move.l a1,F_IOBUF(a5)
	move.l #-1,F_DATAFB(a5)
	addq.b #1,d5
	move.b d5,7(a6)
	moveq #0,d0
	rts

; $C9 NEWLINE: +1 ref_num, +2 enable_mask, +3 newline_char
pd_newline:
	move.b 1(a6),d0
	bsr getfcb
	move.b 2(a6),F_NLM(a5)
	move.b 3(a6),F_NLC(a5)
	moveq #0,d0
	rts

; write the FCB's (A5) buffers and its directory entry back if they've changed. D0 = 0
flushfcb:
	movem.l d1-d2/a0,-(sp)
	btst #0,F_DIRTY(a5)
	beq .a
	move.w F_DATABLK(a5),d1
	beq .a
	move.b F_DEV(a5),d0
	move.l F_IOBUF(a5),a0
	bsr wrblk
.a:
	bclr #0,F_DIRTY(a5)
	btst #1,F_DIRTY(a5)
	beq .b
	move.w F_IDXBLK(a5),d1
	beq .b
	move.b F_DEV(a5),d0
	move.l F_IOBUF(a5),a0
	lea 512(a0),a0
	bsr wrblk
.b:
	bclr #1,F_DIRTY(a5)
	btst #2,F_DIRTY(a5)
	beq .c
	move.b F_DEV(a5),d0
	move.w F_DIRBLK(a5),d1
	lea blk,a0
	bsr rdblk
	moveq #0,d0
	move.b F_ENTNO(a5),d0
	bsr entry
	move.b (a0),d0
	and.b #$0f,d0
	move.b F_STOR(a5),d2
	lsl.b #4,d2
	or.b d2,d0
	move.b d0,(a0)
	move.w F_KEY(a5),d0
	WR16 $11,a0,d0
	move.w F_BUSED(a5),d0
	WR16 $13,a0,d0
	move.l F_EOF(a5),d0
	WR24 $15,a0,d0
	lea $21(a0),a0
	bsr stamp
	move.b F_DEV(a5),d0
	lea blk,a0
	bsr wrblk
.c:
	bclr #2,F_DIRTY(a5)
	movem.l (sp)+,d1-d2/a0
	moveq #0,d0
	rts

; load index block D0.W into the FCB's (A5) index buffer (writing the old one back first)
loadidx:
	cmp.w F_IDXBLK(a5),d0
	beq .r
	movem.l d0-d2/a0,-(sp)
	move.w d0,d2
	move.l F_IOBUF(a5),a0
	lea 512(a0),a0
	btst #1,F_DIRTY(a5)
	beq .n
	move.w F_IDXBLK(a5),d1
	beq .n
	move.b F_DEV(a5),d0
	bsr wrblk
.n:
	bclr #1,F_DIRTY(a5)
	move.b F_DEV(a5),d0
	move.w d2,d1
	bsr rdblk
	move.w d2,F_IDXBLK(a5)
	movem.l (sp)+,d0-d2/a0
.r:
	rts

; a new zeroed block for the file (A5) -> D0.L (counted in its blocks used)
fileblock:
	move.b F_DEV(a5),d0
	bsr alloc
	addq.w #1,F_BUSED(a5)
	bset #2,F_DIRTY(a5)
	rts

; the disk block of file block D0.L of the file (A5) -> D0.L (0 = sparse). D1.B nonzero:
; allocate it (and any index blocks, growing the file's storage type) if it isn't there
mapblock:
	movem.l d1-d7/a0-a1,-(sp)
	move.l d0,d4			; fb
	move.b d1,d5			; alloc
	move.b F_DEV(a5),d7
	move.b d7,d0
	bsr volinfo			; (v_total: block numbers past it are a damaged volume)
	move.w F_KEY(a5),d0
	beq .bad
	cmp.w v_total,d0
	bcc .bad
	cmp.b #ST_DIR,F_STOR(a5)
	bne .file
	; a directory: follow the chain
	moveq #0,d6
	move.w F_KEY(a5),d6
	move.w d6,d1
	bsr dirok
	moveq #0,d2			; (the previous block)
.dl:
	tst.l d4
	beq .dd
	subq.l #1,d4
	tst.w d6
	beq .dd
	move.b d7,d0
	move.w d6,d1
	bsr dirread
	move.w d6,d2
	RD16 2,a0,d6
	tst.w d6
	beq .dl
	move.w d6,d1
	bsr dirok
	bra .dl
.dd:
	move.l d6,d0
	bra .x
.file:
	cmp.l #128*256,d4
	bcs .rg
	moveq #E_RANGE,d0
	bra throw
.rg:
	cmp.b #ST_SEED,F_STOR(a5)
	bne .ns
	tst.l d4
	bne .s1
	moveq #0,d0
	move.w F_KEY(a5),d0
	bra .x
.s1:
	tst.b d5
	beq .zero
	; becomes a sapling: an index block with the old block first
	bsr fileblock
	move.w d0,d6			; nb
	bsr loadidx
	move.l F_IOBUF(a5),a0
	lea 512(a0),a0
	move.w F_KEY(a5),d0
	move.b d0,(a0)
	lsr.w #8,d0
	move.b d0,256(a0)
	bset #1,F_DIRTY(a5)
	move.w d6,F_KEY(a5)
	move.b #ST_SAPLING,F_STOR(a5)
.ns:
	move.w F_KEY(a5),d3		; ib
	cmp.b #ST_SAPLING,F_STOR(a5)
	bne .nsap
	cmp.l #256,d4
	bcs .nsap
	tst.b d5
	beq .zero
	; becomes a tree: a master index with the old index block first
	bsr fileblock
	move.w d0,d6			; nb
	move.b d7,d0
	move.w d6,d1
	lea blk2,a0
	bsr rdblk
	move.w F_KEY(a5),d0
	move.b d0,(a0)
	lsr.w #8,d0
	move.b d0,256(a0)
	move.b d7,d0
	bsr wrblk
	move.w d6,F_KEY(a5)
	move.b #ST_TREE,F_STOR(a5)
.nsap:
	cmp.b #ST_TREE,F_STOR(a5)
	bne .nt
	move.l d4,d2
	lsr.l #8,d2			; mi
	move.b d7,d0
	move.w F_KEY(a5),d1
	lea blk2,a0
	bsr rdblk
	lea blk2+256,a1
	moveq #0,d3
	move.b (a1,d2.w),d3
	lsl.w #8,d3
	move.b (a0,d2.w),d3
	cmp.w v_total,d3
	bcc .bad
	tst.w d3
	bne .nt
	tst.b d5
	beq .zero
	bsr fileblock
	move.w d0,d3
	move.b d7,d0
	move.w F_KEY(a5),d1
	bsr rdblk
	move.b d3,(a0,d2.w)
	move.w d3,d0
	lsr.w #8,d0
	move.b d0,(a1,d2.w)
	move.b d7,d0
	bsr wrblk
.nt:
	move.w d3,d0
	bsr loadidx
	move.l F_IOBUF(a5),a0
	lea 512(a0),a0
	lea 256(a0),a1
	move.l d4,d2
	and.w #$ff,d2			; j
	moveq #0,d0
	move.b (a1,d2.w),d0
	lsl.w #8,d0
	move.b (a0,d2.w),d0
	cmp.w v_total,d0
	bcc .bad
	tst.w d0
	bne .x
	tst.b d5
	beq .x
	bsr fileblock
	move.b d0,(a0,d2.w)
	ror.w #8,d0
	move.b d0,(a1,d2.w)
	ror.w #8,d0
	bset #1,F_DIRTY(a5)
	bra .x
.zero:
	moveq #0,d0
.x:
	movem.l (sp)+,d1-d7/a0-a1
	rts
.bad:
	moveq #E_BADBLK,d0
	bra throw

; get file block D0.L into the data buffer of the file (A5) (D1.B nonzero: allocated, for
; writing)
loaddata:
	movem.l d0-d5/a0,-(sp)
	move.l d0,d4			; fb
	move.b d1,d5			; alloc
	cmp.l F_DATAFB(a5),d4
	bne .diff
	tst.w F_DATABLK(a5)
	bne .x
	tst.b d5
	beq .x
	bra .map
.diff:
	btst #0,F_DIRTY(a5)
	beq .c
	move.w F_DATABLK(a5),d1
	beq .c
	move.b F_DEV(a5),d0
	move.l F_IOBUF(a5),a0
	bsr wrblk
.c:
	bclr #0,F_DIRTY(a5)
.map:
	move.l d4,d0
	move.b d5,d1
	bsr mapblock
	move.w d0,d3			; b
	cmp.l F_DATAFB(a5),d4
	beq .s
	move.l F_IOBUF(a5),a0
	tst.w d3
	beq .z
	move.b F_DEV(a5),d0
	move.w d3,d1
	bsr rdblk
	bra .s
.z:
	bsr clr512
.s:
	move.l d4,F_DATAFB(a5)
	move.w d3,F_DATABLK(a5)
.x:
	movem.l (sp)+,d0-d5/a0
	rts

; $CA READ: +1 ref_num, +2 data_buffer, +5 request_count, +7 trans_count (r)
pd_read:
	clr.w m_trans
	st m_istrans
	move.b 1(a6),d0
	bsr getfcb
	btst #0,F_ACC(a5)
	beq .acc
	moveq #2,d0
	bsr pptr
	move.l a1,a3
	RD16 5,a6,d5			; count
	move.l F_MARK(a5),d0
	cmp.l F_EOF(a5),d0
	bcs .l
	tst.w d5
	beq .ok
	moveq #E_EOF,d0
	bra throw
.l:
	cmp.w m_trans,d5
	bls .ok
	move.l F_MARK(a5),d0
	cmp.l F_EOF(a5),d0
	bcc .ok
	lsr.l #8,d0
	lsr.l #1,d0
	moveq #0,d1
	bsr loaddata
	move.l F_MARK(a5),d0
	and.w #$1ff,d0
	move.l F_IOBUF(a5),a0
	move.b (a0,d0.w),d2
	move.b d2,(a3)+
	addq.w #1,m_trans
	addq.l #1,F_MARK(a5)
	move.b F_NLM(a5),d0
	beq .l
	and.b d2,d0
	cmp.b F_NLC(a5),d0
	bne .l
.ok:
	moveq #0,d0
	rts
.acc:
	moveq #E_ACCESS,d0
	bra throw

; $CB WRITE: +1 ref_num, +2 data_buffer, +5 request_count, +7 trans_count (r)
pd_write:
	clr.w m_trans
	st m_istrans
	move.b 1(a6),d0
	bsr getfcb
	btst #1,F_ACC(a5)
	beq .acc
	moveq #2,d0
	bsr pptr
	move.l a1,a3
	RD16 5,a6,d5
.l:
	cmp.w m_trans,d5
	bls .e
	move.l F_MARK(a5),d0
	cmp.l #$ffffff,d0
	bcc .rg
	lsr.l #8,d0
	lsr.l #1,d0
	moveq #1,d1
	bsr loaddata
	move.l F_MARK(a5),d0
	and.w #$1ff,d0
	move.l F_IOBUF(a5),a0
	move.b (a3)+,(a0,d0.w)
	addq.w #1,m_trans
	bset #0,F_DIRTY(a5)
	addq.l #1,F_MARK(a5)
	move.l F_MARK(a5),d0
	cmp.l F_EOF(a5),d0
	bls .l
	move.l d0,F_EOF(a5)
	bset #2,F_DIRTY(a5)
	bra .l
.e:
	tst.w d5
	beq .x
	bset #2,F_DIRTY(a5)		; (the modification date)
.x:
	moveq #0,d0
	rts
.rg:
	moveq #E_RANGE,d0
	bra throw
.acc:
	moveq #E_ACCESS,d0
	bra throw

; $CD FLUSH: +1 ref_num (0 = all)
pd_flush:
	move.b 1(a6),d0
	bne .one
	lea fcbs,a5
	moveq #MAXFILES-1,d5
.l:
	tst.b F_USED(a5)
	beq .n
	bsr flushfcb
.n:
	lea FCBSZ(a5),a5
	dbra d5,.l
	moveq #0,d0
	rts
.one:
	bsr getfcb
	bra flushfcb

; $CC CLOSE: +1 ref_num (0 = all). The FCB is freed even if writing it back fails
pd_close:
	move.b 1(a6),d0
	bne .one
	moveq #0,d4			; the first error
	lea fcbs,a5
	moveq #MAXFILES-1,d5
.l:
	tst.b F_USED(a5)
	beq .n
	lea flushfcb(pc),a1
	bsr try
	beq .f
	tst.b d4
	bne .f
	move.b d0,d4
.f:
	clr.b F_USED(a5)
.n:
	lea FCBSZ(a5),a5
	dbra d5,.l
	moveq #0,d0
	move.b d4,d0
	rts
.one:
	bsr getfcb
	lea flushfcb(pc),a1
	bsr try
	clr.b F_USED(a5)
	rts

; $CE SET_MARK: +1 ref_num, +2 position
pd_set_mark:
	move.b 1(a6),d0
	bsr getfcb
	RD24 2,a6,d0
	cmp.l F_EOF(a5),d0
	bls .ok
	moveq #E_RANGE,d0
	bra throw
.ok:
	move.l d0,F_MARK(a5)
	moveq #0,d0
	rts

; $CF GET_MARK: +1 ref_num, +2 position (r)
pd_get_mark:
	move.b 1(a6),d0
	bsr getfcb
	move.l F_MARK(a5),d0
	WR24 2,a6,d0
	moveq #0,d0
	rts

; $D0 SET_EOF: +1 ref_num, +2 eof
pd_set_eof:
	move.b 1(a6),d0
	bsr getfcb
	btst #1,F_ACC(a5)
	bne .w
	moveq #E_ACCESS,d0
	bra throw
.w:
	RD24 2,a6,d4			; (3 bytes: never past $FFFFFF)
	cmp.l F_EOF(a5),d4
	bcc .set
	; free the data blocks wholly past the new end (block 0 always stays)
	bsr flushfcb
	move.l d4,d5
	add.l #511,d5
	lsr.l #8,d5
	lsr.l #1,d5			; keep
	bne .k
	moveq #1,d5
.k:
	move.l F_EOF(a5),d6
	add.l #511,d6
	lsr.l #8,d6
	lsr.l #1,d6			; have
.l:
	cmp.l d6,d5
	bcc .done
	move.l d5,d0
	moveq #0,d1
	bsr mapblock
	tst.w d0
	beq .n
	move.w d0,d1
	move.b F_DEV(a5),d0
	bsr release
	move.l F_IOBUF(a5),a0
	lea 512(a0),a0
	lea 256(a0),a1
	move.w d5,d2
	and.w #$ff,d2
	clr.b (a0,d2.w)
	clr.b (a1,d2.w)
	bset #1,F_DIRTY(a5)
	subq.w #1,F_BUSED(a5)
.n:
	addq.l #1,d5
	bra .l
.done:
	bsr flushfcb
	move.l #-1,F_DATAFB(a5)		; (the data buffer may hold a freed block)
	clr.w F_DATABLK(a5)
.set:
	move.l d4,F_EOF(a5)
	cmp.l F_MARK(a5),d4
	bcc .m
	move.l d4,F_MARK(a5)
.m:
	bset #2,F_DIRTY(a5)
	moveq #0,d0
	rts

; $D1 GET_EOF: +1 ref_num, +2 eof (r)
pd_get_eof:
	move.b 1(a6),d0
	bsr getfcb
	move.l F_EOF(a5),d0
	WR24 2,a6,d0
	moveq #0,d0
	rts

; $D2 SET_BUF: +1 ref_num, +2 io_buffer (the buffers move there)
pd_set_buf:
	move.b 1(a6),d0
	bsr getfcb
	moveq #2,d0
	bsr pptr
	move.l F_IOBUF(a5),a0
	move.w #1024,d0
	bsr copy
	move.l a1,F_IOBUF(a5)
	moveq #0,d0
	rts

; $D3 GET_BUF: +1 ref_num, +2 io_buffer (r)
pd_get_buf:
	move.b 1(a6),d0
	bsr getfcb
	move.l F_IOBUF(a5),d0
	WR24 2,a6,d0
	moveq #0,d0
	rts

mliend:
