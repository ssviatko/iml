; xfer68.s - the terminal's file transfers (included by term68.s): Ctrl-A S and Ctrl-A R,
; by ZMODEM, YMODEM, XMODEM, Kermit or ASCII, and the file browser. The same as xfer816.a
; and xfer.z80, routine for routine (docs/serial.md).
;
; Registers as in term68.s: A4 the variables, A3 the soft switches, A2 the port's data
; registers. A routine here can change D0-D7, A0, A1 and A6 unless it says otherwise.
; Results: 0 done, R_CANCEL, R_FAIL or R_FILE, in D0 with the flags set from it.

DATABUF		equ	$ded000		; 1024: a block of the file, a ZMODEM subpacket, a directory block
PKTBUF		equ	$ded400		; 128: a Kermit packet's data as it came
KSBUF		equ	$ded480		; 128: a Kermit packet's data as it goes
DIRBUF		equ	$ded500		; the browser's entries on show: LISTROWS of DIRENT bytes
DIRENT		equ	20		; the kind, the name's length, the name (15), the type
LISTROWS	equ	11		; the entries the browser shows at once
SELCOL		equ	$d2		; the browser's choice: dark blue on yellow

K_FILE		equ	0		; the kinds of entry
K_DIR		equ	1
K_VOL		equ	2
K_UP		equ	3		; ".."
K_HERE		equ	4		; "(receive here)"

R_CANCEL	equ	1
R_FAIL		equ	2
R_FILE		equ	3

SOH		equ	$01
STX		equ	$02
EOT		equ	$04
ACK		equ	$06
NAK		equ	$15
CAN		equ	$18

ZPAD		equ	'*'
ZDLE		equ	$18
ZBIN		equ	'A'
ZHEX		equ	'B'
ZRQINIT		equ	0
ZRINIT		equ	1
ZSINIT		equ	2
ZACK		equ	3
ZFILE		equ	4
ZSKIP		equ	5
ZNAK		equ	6
ZABORT		equ	7
ZFIN		equ	8
ZRPOS		equ	9
ZDATA		equ	10
ZEOF		equ	11
ZFERR		equ	12
ZCHALLENGE	equ	14
ZCAN		equ	16
ZCRCE		equ	'h'		; a data subpacket's ends
ZCRCG		equ	'i'
ZCRCQ		equ	'j'
ZCRCW		equ	'k'

; ---------------------------------------------------------------- Ctrl-A S and Ctrl-A R

sendfile:			; Ctrl-A S: the protocol, then the file
		lea	s_sendp(pc),a0
		bsr	pickproto
		beq	back
		move.b	d0,xproto(a4)
		clr.b	dmode(a4)
		bsr	browse
		beq	back
		move.l	#IOSEND,d1
		bsr	openfile
		beq	.open
		lea	s_noopen(pc),a0
		bra	say
.open:		move.b	d0,xref(a4)
		bsr	pathname
		bsr	geteof
		cmp.b	#'A',xproto(a4)
		beq	asend
		lea	s_sending(pc),a0
		bsr	xui
		move.b	xproto(a4),d0
		cmp.b	#'Z',d0
		bne	.nz
		bsr	zsend
		bra	.end
.nz:		cmp.b	#'Y',d0
		bne	.ny
		bsr	ysend
		bra	.end
.ny:		cmp.b	#'X',d0
		bne	.nx
		bsr	xsend
		bra	.end
.nx:		bsr	ksend
.end:		move.b	d0,xresult(a4)
		move.b	xref(a4),d0
		bsr	closeref
		bra	xdone

recvfile:			; Ctrl-A R: the protocol, where to, then receive
		lea	s_recvp(pc),a0
		bsr	pickproto
		beq	back
		move.b	d0,xproto(a4)
.where:		bsr	menu
		moveq	#2,d0
		bsr	at
		lea	s_recvinto(pc),a0
		bsr	puts
		moveq	#3,d0
		bsr	at
		bsr	getprefix
		lea	pfx(a4),a0
		bsr	putcount
		lea	t_recv(pc),a0
		bsr	lines
.k:		bsr	upkey
		cmp.b	#27,d0
		beq	back
		cmp.b	#13,d0
		beq	.go
		cmp.b	#'D',d0
		bne	.k
		st	dmode(a4)
		bsr	browse
		bra	.where
.go:		clr.b	xref(a4)
		move.b	xproto(a4),d0
		cmp.b	#'X',d0
		beq	.name
		cmp.b	#'A',d0
		bne	.start
.name:		lea	s_saveas(pc),a0		; XMODEM and ASCII: the name
		bsr	askname
		beq	back
		cmp.b	#'A',xproto(a4)
		beq	capopen
		bsr	newfile
		beq	.made
		lea	s_nomake(pc),a0
		bra	say
.made:		bsr	pathname
.start:		lea	s_receiving(pc),a0
		bsr	xui
		move.b	xproto(a4),d0
		cmp.b	#'Z',d0
		bne	.nz
		bsr	zrecv
		bra	.end
.nz:		cmp.b	#'Y',d0
		bne	.ny
		bsr	yrecv
		bra	.end
.ny:		cmp.b	#'X',d0
		bne	.nx
		bsr	xrecv
		bra	.end
.nx:		bsr	krecv
.end:		move.b	d0,xresult(a4)
		bsr	xclose
		bra	xdone

xclose:				; close the file being received, if one is open
		move.b	xref(a4),d0
		beq	.r
		clr.b	xref(a4)
		bra	closeref
.r:		rts

xdone:				; say how it went (xresult), then back to the terminal
		bsr	txflush
		moveq	#0,d0
		move.b	xresult(a4),d0
		add.w	d0,d0
		lea	t_results(pc),a0
		add.w	(a0,d0.w),a0
		bra	say

pathname:			; xname = path (a name in the prefix), for the box
		lea	path(a4),a0
		lea	xname(a4),a1
		moveq	#15,d1
.c:		move.b	(a0)+,(a1)+
		dbra	d1,.c
		cmp.b	#15,xname(a4)
		bls	.r
		move.b	#15,xname(a4)
.r:		rts

asend:				; ASCII: the file as it is, what comes back shown meanwhile
		move.b	xref(a4),sref(a4)
		bsr	back
.l:		btst	#0,(a2)
		beq	.nr
		bsr	receive
.nr:		move.b	sref(a4),d0
		move.w	#128,d1
		lea	filebuf(a4),a1
		move.b	#$ca,d6
		bsr	rw
		bne	.end
		bsr	transcount
		tst.w	d5
		beq	.end
		lea	filebuf(a4),a6
.s:		move.b	(a6)+,d0
		bsr	send
		subq.w	#1,d5
		bne	.s
		tst.b	KEYSIZE(a3)		; Esc or Ctrl-A stops
		beq	.l
		bsr	getkey
		cmp.b	#1,d0
		beq	.end
		cmp.b	#27,d0
		bne	.l
.end:		move.b	sref(a4),d0
		bra	closeref

; ---------------------------------------------------------------- the boxes

pickproto:			; the protocol for A0's question: D0 = Z, Y, X, K or A; Z set if Esc
		move.l	a0,-(sp)
		bsr	menu
		moveq	#2,d0
		bsr	at
		move.l	(sp)+,a0
		bsr	puts
		lea	t_proto(pc),a0
		bsr	lines
.k:		bsr	upkey
		cmp.b	#27,d0
		beq	.no
		lea	s_protos(pc),a0
.f:		tst.b	(a0)
		beq	.k
		cmp.b	(a0)+,d0
		bne	.f
		tst.b	d0
		rts
.no:		moveq	#0,d0
		rts

protoname:			; A0 = the name of protocol xproto
		lea	s_pnames(pc),a0
		move.b	xproto(a4),d0
.f:		cmp.b	(a0)+,d0
		beq	.r
.s:		tst.b	(a0)+
		bne	.s
		bra	.f
.r:		rts

xui:				; the transfer's box ("ZMODEM: " and the string at A0), and its start
		move.l	a0,-(sp)
		bsr	menu
		moveq	#2,d0
		bsr	at
		bsr	protoname
		bsr	puts
		lea	s_colon(pc),a0
		bsr	puts
		move.l	(sp)+,a0
		bsr	puts
		moveq	#8,d0
		bsr	at
		lea	s_esccan(pc),a0
		bsr	puts
		move.w	#RXOFF,rxpos(a4)
		move.w	#RXOFF,rxlen(a4)
		move.w	#TXOFF,txpos(a4)
		move.w	#TXOFF,txlen(a4)
		bsr	tick
		clr.l	msnow(a4)
		clr.b	xcancel(a4)
		bsr	xstart
		clr.w	xfiles(a4)
		clr.l	zpos(a4)
xprog:				; the file's name and the bytes so far. Keeps all
		movem.l	d0-d2/a0-a1,-(sp)
		moveq	#4,d0
		bsr	at
		lea	s_file(pc),a0
		bsr	puts
		lea	xname(a4),a0
		bsr	putcount
		moveq	#15,d2
		sub.b	xname(a4),d2
		bra	.pe
.p:		moveq	#' ',d0
		bsr	emit
.pe:		dbra	d2,.p
		moveq	#5,d0
		bsr	at
		lea	s_bytes(pc),a0
		bsr	puts
		move.l	xbytes(a4),d0
		bsr	prdec
		tst.l	xsize(a4)
		beq	.ns
		lea	s_of(pc),a0
		bsr	puts
		move.l	xsize(a4),d0
		bsr	prdec
.ns:		lea	s_pad(pc),a0
		bsr	puts
		moveq	#6,d0
		bsr	at
		bsr	xrate
		movem.l	(sp)+,d0-d2/a0-a1
		rts

xstart:				; a file starts: no bytes yet, and the clock for CPS and ETA.
		movem.l	d0-d1,-(sp)	; Keeps all
		clr.l	xbytes(a4)
		bsr	xclock
		move.l	d0,xfsec(a4)
		move.w	d1,xfms(a4)
		not.b	d0
		move.b	d0,xflast(a4)	; (a new second: the rate's line at once)
		movem.l	(sp)+,d0-d1
		rts

xclock:				; D0.L = the epoch's seconds (their low 32 bits), D1.L = the
		move.b	d0,CLOCKUPD(a3)	; milliseconds
		move.b	CLOCKEP+3(a3),d0
		lsl.l	#8,d0
		move.b	CLOCKEP+2(a3),d0
		lsl.l	#8,d0
		move.b	CLOCKEP+1(a3),d0
		lsl.l	#8,d0
		move.b	CLOCKEP(a3),d0
		moveq	#0,d1
		move.b	CLOCKMS+1(a3),d1
		lsl.w	#8,d1
		move.b	CLOCKMS(a3),d1
		rts

xrate:				; "CPS: n   ETA: m:ss" for the file, once a second has gone by
		move.b	d0,CLOCKUPD(a3)	; (else blank); worked out once a second. Changes D0-D2, A0
		move.b	CLOCKEP(a3),d0
		cmp.b	xflast(a4),d0
		bne	.new
		rts
.new:		move.b	d0,xflast(a4)
		bsr	xclock
		sub.l	xfsec(a4),d0
		cmp.l	#65536,d0
		bcc	.pad
		mulu	#1000,d0
		add.l	d1,d0
		moveq	#0,d1
		move.w	xfms(a4),d1
		sub.l	d1,d0		; D0 = the milliseconds since it started
		cmp.l	#1000,d0
		bcs	.pad
		moveq	#10,d1
		bsr	div32
		move.l	d0,d1		; hundredths of a second
		move.l	xbytes(a4),d0
		move.l	d0,d2
		lsl.l	#2,d2		; * 4
		lsl.l	#5,d0		; * 32
		add.l	d0,d2
		add.l	d0,d0		; * 64
		add.l	d2,d0		; * 100
		bsr	div32		; D0 = the bytes a second
		move.l	d0,-(sp)
		lea	s_cps(pc),a0
		bsr	puts
		move.l	(sp),d0
		bsr	prdec
		move.l	(sp)+,d1
		beq	.pad
		move.l	xsize(a4),d0
		beq	.pad
		sub.l	xbytes(a4),d0
		bcs	.pad
		bsr	div32		; D0 = the seconds to go
		moveq	#60,d1
		bsr	div32
		movem.l	d0-d1,-(sp)
		lea	s_eta(pc),a0
		bsr	puts
		move.l	(sp)+,d0
		bsr	prdec		; minutes,
		moveq	#':',d0
		bsr	emit
		move.l	(sp)+,d0	; seconds
		divu	#10,d0
		add.b	#'0',d0
		bsr	emit
		swap	d0
		add.b	#'0',d0
		bsr	emit
.pad:		lea	s_pad(pc),a0
		bra	puts

div32:				; D0.L / D1.L: D0.L the quotient, D1.L the remainder. Keeps the
		movem.l	d2-d3,-(sp)	; rest
		moveq	#0,d2
		moveq	#31,d3
.l:		add.l	d0,d0
		addx.l	d2,d2
		cmp.l	d1,d2
		bcs	.n
		sub.l	d1,d2
		addq.l	#1,d0
.n:		dbra	d3,.l
		move.l	d2,d1
		movem.l	(sp)+,d2-d3
		rts

putcount:			; the counted string at A0
		moveq	#0,d1
		move.b	(a0)+,d1
		bra	.e
.l:		move.b	(a0)+,d0
		bsr	emit
.e:		dbra	d1,.l
		rts

; ---------------------------------------------------------------- the browser

browse:				; choose a file (dmode 0: path = its name, in the prefix) or a
		clr.b	dvols(a4)	; directory (dmode 1: the prefix is set to it). Z set if Esc
.list:		clr.w	dsel(a4)
		clr.w	dtop(a4)
		bsr	listdir
.draw:		bsr	menu
		moveq	#2,d0
		bsr	at
		lea	s_bfile(pc),a0
		tst.b	dmode(a4)
		beq	.t
		lea	s_bdir(pc),a0
.t:		bsr	puts
		moveq	#3,d0
		bsr	at
		lea	s_volumes(pc),a0
		tst.b	dvols(a4)
		bne	.v
		lea	s_prefix(pc),a0
		bsr	puts
		lea	pfx(a4),a0
		bsr	putcount
		bra	.k0
.v:		bsr	puts
.k0:		moveq	#17,d0
		bsr	at
		lea	s_bkeys(pc),a0
		bsr	puts
.show:		bsr	drawlist
.key:		bsr	upkey
		cmp.b	#27,d0
		beq	.esc
		cmp.b	#13,d0
		beq	.enter
		move.w	dsel(a4),d1
		cmp.b	#9,d0			; up
		bne	.nu
		subq.w	#1,d1
		bra	.move
.nu:		cmp.b	#10,d0			; down
		bne	.nd
		addq.w	#1,d1
		bra	.move
.nd:		cmp.b	#$12,d0			; page up
		bne	.npu
		sub.w	#LISTROWS,d1
		bra	.move
.npu:		cmp.b	#3,d0			; page down
		bne	.npd
		add.w	#LISTROWS,d1
		bra	.move
.npd:		cmp.b	#'P',d0
		beq	.prefix
		bra	.key
.move:		tst.w	d1
		bpl	.m1
		moveq	#0,d1
.m1:		cmp.w	dcount(a4),d1
		bcs	.m2
		move.w	dcount(a4),d1
		subq.w	#1,d1
		bmi	.key
.m2:		move.w	d1,dsel(a4)
		bra	.show
.esc:		moveq	#0,d0
		rts
.enter:		move.w	dsel(a4),d0
		cmp.w	dcount(a4),d0
		bcc	.key
		sub.w	dtop(a4),d0		; (it's on show)
		mulu	#DIRENT,d0
		lea	DIRBUF,a6
		add.l	d0,a6
		move.b	(a6),d0
		cmp.b	#K_HERE,d0
		beq	.chosen
		cmp.b	#K_UP,d0
		beq	.up
		lea	path(a4),a0		; path = the name
		move.b	1(a6),(a0)+
		cmp.b	#K_VOL,d0
		bne	.nv
		addq.b	#1,path(a4)		; ("/NAME" for a volume)
		move.b	#'/',(a0)+
.nv:		moveq	#0,d1
		move.b	1(a6),d1
		subq.w	#1,d1
		lea	2(a6),a1
.c:		move.b	(a1)+,(a0)+
		dbra	d1,.c
		cmp.b	#K_FILE,d0
		beq	.chosen
		clr.b	dvols(a4)		; a directory or a volume: go in
		lea	path(a4),a1
		bsr	setprefix
		bra	.list
.chosen:	moveq	#1,d0
		rts
.up:		lea	pfx(a4),a0		; the prefix's parent, or the volumes
		moveq	#0,d0
		move.b	(a0),d0
		moveq	#0,d2			; its slashes
		moveq	#0,d1			; where the last but one is
		moveq	#0,d3			; where the last is
		moveq	#1,d4
.s:		cmp.w	d0,d4
		bhi	.se
		cmp.b	#'/',(a0,d4.w)
		bne	.sn
		addq.w	#1,d2
		move.w	d3,d1
		move.w	d4,d3
.sn:		addq.w	#1,d4
		bra	.s
.se:		cmp.w	#2,d2
		bls	.vols
		move.b	d1,(a0)			; "/VOL/DIR/" -> "/VOL/"
		move.l	a0,a1
		bsr	setprefix
		bra	.list
.vols:		st	dvols(a4)
		bra	.list
.prefix:	moveq	#17,d0			; P: type a prefix
		bsr	at
		lea	s_blank(pc),a0
		bsr	puts
		moveq	#17,d0
		bsr	at
		lea	s_prefix(pc),a0
		bsr	puts
		bsr	getline
		beq	.draw
		lea	path(a4),a1
		bsr	setprefix
		beq	.pset
		moveq	#17,d0
		bsr	at
		lea	s_blank(pc),a0
		bsr	puts
		moveq	#17,d0
		bsr	at
		lea	s_badpfx(pc),a0
		bsr	puts
		bsr	getkey
		bra	.draw
.pset:		clr.b	dvols(a4)
		bra	.list

drawlist:			; the part of the list on show, the choice highlighted
		move.w	dtop(a4),d1
		move.w	dsel(a4),d0		; (the choice kept in view)
		cmp.w	dtop(a4),d0
		bcc	.a
		move.w	d0,dtop(a4)
.a:		sub.w	#LISTROWS-1,d0
		cmp.w	dtop(a4),d0
		ble	.a2
		move.w	d0,dtop(a4)
.a2:		cmp.w	dtop(a4),d1		; moved: those entries, read again
		beq	.b
		bsr	listdir
.b:		moveq	#0,d4			; the row
.r:		move.w	dtop(a4),d5
		add.w	d4,d5			; its entry
		moveq	#5,d0
		add.w	d4,d0
		bsr	at
		move.b	#HELPCOL,COLOR(a3)
		cmp.w	dsel(a4),d5
		bne	.c
		cmp.w	dcount(a4),d5
		bcc	.c
		move.b	#SELCOL,COLOR(a3)
.c:		bsr	entline
		bsr	puts
		addq.w	#1,d4
		cmp.w	#LISTROWS,d4
		bcs	.r
		move.b	#HELPCOL,COLOR(a3)
		rts

entline:			; entry D5's line (44 characters, zero ended) in filebuf: A0
		lea	filebuf(a4),a0
		moveq	#43,d0
.sp:		move.b	#' ',(a0)+
		dbra	d0,.sp
		clr.b	(a0)
		lea	filebuf(a4),a0
		cmp.w	dcount(a4),d5
		bcc	.r
		move.w	d5,d0
		sub.w	dtop(a4),d0
		mulu	#DIRENT,d0
		lea	DIRBUF,a6
		add.l	d0,a6
		move.b	(a6),d2			; the kind
		cmp.b	#K_UP,d2
		bne	.nu
		move.b	#'.',(a0)+
		move.b	#'.',(a0)
		bra	.r0
.nu:		cmp.b	#K_HERE,d2
		bne	.nh
		lea	s_here(pc),a1
.h:		move.b	(a1)+,(a0)+
		tst.b	(a1)
		bne	.h
		bra	.r0
.nh:		cmp.b	#K_VOL,d2
		bne	.nv
		move.b	#'/',(a0)+
.nv:		moveq	#0,d1
		move.b	1(a6),d1
		subq.w	#1,d1
		lea	2(a6),a1
.n:		move.b	(a1)+,(a0)+
		dbra	d1,.n
		cmp.b	#K_FILE,d2
		beq	.ty
		move.b	#'/',(a0)
		bra	.r0
.ty:		lea	filebuf+18(a4),a0	; a file's type, as the catalog shows it
		move.b	17(a6),d0
		bsr	typename
.r0:		lea	filebuf(a4),a0
.r:		rts

typename:			; the file type D0 as 3 characters at (A0)+
		lea	t_types(pc),a1
		moveq	#5,d1
.f:		cmp.b	(a1),d0
		beq	.got
		addq.l	#4,a1
		dbra	d1,.f
		move.b	#'$',(a0)+
		bra	hex2
.got:		addq.l	#1,a1
		move.b	(a1)+,(a0)+
		move.b	(a1)+,(a0)+
		move.b	(a1)+,(a0)+
		rts

hex2:				; D0.B as two hex digits at (A0)+
		move.b	d0,d1
		lsr.b	#4,d0
		bsr	.d
		move.b	d1,d0
.d:		and.b	#$0f,d0
		add.b	#'0',d0
		cmp.b	#'9'+1,d0
		bcs	.s
		addq.b	#7,d0
.s:		move.b	d0,(a0)+
		rts

listdir:			; the entries dtop on (LISTROWS of them) in DIRBUF, from the prefix's
				; directory or the volumes; dcount = how many there are in all
		clr.w	dcount(a4)
		tst.b	dvols(a4)
		bne	.vols
		bsr	getprefix
		beq	.govols
		tst.b	dmode(a4)
		beq	.nh
		moveq	#K_HERE,d0
		moveq	#0,d1
		bsr	addent
.nh:		moveq	#K_UP,d0
		moveq	#0,d1
		bsr	addent
		lea	pfx(a4),a1
		move.l	#IOSEND,d1
		bsr	openpath
		bne	.govols
		move.b	d0,xref(a4)
		moveq	#0,d4			; the entry (0: the directory's header)
.blk:		move.b	xref(a4),d0
		move.w	#512,d1
		lea	DATABUF,a1
		move.b	#$ca,d6
		bsr	rw
		bne	.done
		moveq	#0,d5			; the entry in this block
.ent:		lea	DATABUF+4,a0
		move.w	d5,d0
		mulu	#39,d0
		add.l	d0,a0
		tst.w	d4
		beq	.next
		move.b	(a0),d0
		moveq	#0,d1
		move.b	d0,d1
		and.b	#$0f,d1			; the name's length
		beq	.next			; (an empty entry)
		lsr.b	#4,d0
		move.b	$10(a0),d2		; the file type
		cmp.b	#$d,d0
		beq	.dir
		tst.b	dmode(a4)		; (choosing a directory: no files)
		bne	.next
		moveq	#K_FILE,d0
		bra	.add
.dir:		moveq	#K_DIR,d0
.add:		addq.l	#1,a0
		bsr	addent
.next:		addq.w	#1,d4
		addq.w	#1,d5
		cmp.w	#13,d5
		bcs	.ent
		bra	.blk
.done:		move.b	xref(a4),d0
		bra	closeref
.govols:	st	dvols(a4)
.vols:		lea	parms(a4),a0		; ON_LINE, every device
		move.b	#2,(a0)+
		clr.b	(a0)+
		move.l	#DATABUF,d0
		bsr	putptr
		move.b	#$c5,d6
		bsr	mli
		bne	.r
		moveq	#0,d5
.v:		lea	DATABUF,a0
		add.w	d5,a0
		moveq	#0,d1
		move.b	(a0),d1
		bne	.v1
		tst.b	1(a0)
		beq	.r			; (the end)
		bra	.vn
.v1:		and.b	#$0f,d1
		beq	.vn			; (a volume file it can't use)
		addq.l	#1,a0
		moveq	#K_VOL,d0
		moveq	#0,d2
		bsr	addent
.vn:		add.w	#16,d5
		cmp.w	#256,d5
		bcs	.v
.r:		rts

addent:				; the next entry: kind D0, name A0 (D1 characters), file type D2. Kept
		move.w	dcount(a4),d3	; in DIRBUF if it's one of those on show
		addq.w	#1,dcount(a4)
		sub.w	dtop(a4),d3
		bcs	.r
		cmp.w	#LISTROWS,d3
		bcc	.r
		mulu	#DIRENT,d3
		lea	DIRBUF,a1
		add.l	d3,a1
		move.b	d0,(a1)+
		move.b	d1,(a1)+
		move.b	d2,17-2(a1)
		subq.w	#1,d1
		bmi	.e
.c:		move.b	(a0)+,(a1)+
		dbra	d1,.c
.e:
.r:		rts

; ---------------------------------------------------------------- files

getprefix:			; pfx = the prefix, counted; Z if there's none
		lea	parms(a4),a0
		move.b	#1,(a0)+
		lea	pfx(a4),a1
		move.l	a1,d0
		bsr	putptr
		move.b	#$c7,d6
		bsr	mli
		bne	.none
		tst.b	pfx(a4)
		rts
.none:		clr.b	pfx(a4)
		rts

setprefix:			; SET_PREFIX to the counted path at A1: Z if done
		lea	parms(a4),a0
		move.b	#1,(a0)+
		move.l	a1,d0
		bsr	putptr
		move.b	#$c6,d6
		bra	mli

geteof:				; GET_EOF xref: xsize
		lea	parms(a4),a0
		move.b	#2,(a0)+
		move.b	xref(a4),(a0)+
		move.b	#$d1,d6
		bsr	mli
		moveq	#0,d0
		move.b	parms+4(a4),d0
		lsl.l	#8,d0
		move.b	parms+3(a4),d0
		lsl.l	#8,d0
		move.b	parms+2(a4),d0
		move.l	d0,xsize(a4)
		rts

seek:				; SET_MARK xref to zpos: Z if done
		lea	parms(a4),a0
		move.b	#2,(a0)+
		move.b	xref(a4),(a0)+
		move.l	zpos(a4),d0
		bsr	putptr
		move.b	#$ce,d6
		bra	mli

transcount:			; a READ's or WRITE's count: D5.L. Keeps the rest
		moveq	#0,d5
		move.b	parms+8(a4),d5
		lsl.w	#8,d5
		move.b	parms+7(a4),d5
		rts

fwrite:				; WRITE D1.W bytes at A1 to xref: Z if done. Keeps D1-D5, A1
		movem.l	d1/a1,-(sp)
		move.b	xref(a4),d0
		move.b	#$cb,d6
		bsr	rw
		movem.l	(sp)+,d1/a1
		rts

makefile:			; DESTROY path (if it's there), CREATE it with file type D2: Z if done
		lea	parms(a4),a0
		move.b	#1,(a0)+
		lea	path(a4),a1
		move.l	a1,d0
		bsr	putptr
		move.b	#$c1,d6
		bsr	mli
		lea	parms(a4),a0
		move.b	#7,(a0)+
		lea	path(a4),a1
		move.l	a1,d0
		bsr	putptr
		move.b	#$c3,(a0)+		; access
		move.b	d2,(a0)+		; file type
		clr.b	(a0)+			; aux type
		clr.b	(a0)+
		move.b	#1,(a0)+		; a file
		clr.b	(a0)+			; now
		clr.b	(a0)+
		clr.b	(a0)+
		clr.b	(a0)
		move.b	#$c0,d6
		bra	mli

newfile:			; make the file path (TXT if it ends .TXT, else BIN) and open it
		bsr	xstart			; for writing: xref. Z if done
		moveq	#6,d2
		moveq	#0,d0
		move.b	path(a4),d0
		cmp.b	#4,d0
		bcs	.t
		lea	path-3(a4),a0
		add.w	d0,a0
		cmp.b	#'.',(a0)+
		bne	.t
		cmp.b	#'T',(a0)+
		bne	.t
		cmp.b	#'X',(a0)+
		bne	.t
		cmp.b	#'T',(a0)
		bne	.t
		moveq	#4,d2
.t:		bsr	makefile
		bne	.r
		move.l	#IOSEND,d1
		bsr	openfile
		bne	.r
		move.b	d0,xref(a4)
		moveq	#0,d0
.r:		rts

cleanname:			; path = a ProDOS name from the zero ended name at A0: its
		move.l	a0,a1		; directories dropped, upper case, a letter first, the
.f:		move.b	(a0)+,d0	; other characters periods, 15 at most
		beq	.e
		cmp.b	#'/',d0
		beq	.sl
		cmp.b	#$5c,d0
		bne	.f
.sl:		move.l	a0,a1
		bra	.f
.e:		lea	path+1(a4),a0
		moveq	#0,d1			; the length
.c:		move.b	(a1)+,d0
		beq	.done
		cmp.w	#15,d1
		bcc	.done
		bsr	upcase
		cmp.b	#'A',d0
		bcs	.na
		cmp.b	#'Z'+1,d0
		bcs	.ok
.na:		tst.w	d1
		bne	.mid
		move.b	#'F',(a0)+		; (the first must be a letter)
		addq.w	#1,d1
.mid:		cmp.b	#'0',d0
		bcs	.dot
		cmp.b	#'9'+1,d0
		bcs	.ok
.dot:		moveq	#'.',d0
.ok:		move.b	d0,(a0)+
		addq.w	#1,d1
		bra	.c
.done:		tst.w	d1
		bne	.r
		lea	s_recdef(pc),a1		; no name: RECEIVED
.d:		move.b	(a1)+,(a0)+
		addq.w	#1,d1
		tst.b	(a1)
		bne	.d
.r:		move.b	d1,path(a4)
		rts

; ---------------------------------------------------------------- time, bytes, numbers

tick:				; msnow += the milliseconds since the last tick. Keeps all
		movem.l	d0-d1,-(sp)
		move.b	d0,CLOCKUPD(a3)
		move.b	CLOCKMS+1(a3),d0
		lsl.w	#8,d0
		move.b	CLOCKMS(a3),d0
		move.w	mslast(a4),d1
		move.w	d0,mslast(a4)
		sub.w	d1,d0
		bcc	.p
		add.w	#1000,d0
.p:		and.l	#$ffff,d0
		add.l	d0,msnow(a4)
		movem.l	(sp)+,d0-d1
		rts

getc:				; a byte within D0.L ms: D0.L = 0-255; -1 the time ran out, -2
		move.l	d0,-(sp)	; cancelled. The flags are set from D0.L
		move.w	rxpos(a4),d0
		cmp.w	rxlen(a4),d0
		bcs	.got		; (one waiting: no need for the clock)
		bsr	txflush		; (what's gathered goes before any wait)
		btst	#0,(a2)
		bne	.fill
		bsr	tick
		move.l	(sp),d0
		add.l	msnow(a4),d0
		move.l	d0,deadline(a4)
.w:		btst	#0,(a2)
		bne	.fill
		bsr	keycancel
		bne	.can
		bsr	tick
		move.l	msnow(a4),d0
		cmp.l	deadline(a4),d0
		bcs	.w
		addq.l	#4,sp
		moveq	#-1,d0
		rts
.can:		addq.l	#4,sp
		moveq	#-2,d0
		rts
.fill:		bsr	rxfill
		move.w	rxpos(a4),d0
.got:		addq.l	#4,sp
		addq.w	#1,rxpos(a4)
		move.b	0(a4,d0.w),d0
		and.l	#$ff,d0
		rts

rxfill:				; RXBUF from the port's queue: what has come, RXSIZE at most.
		move.l	d0,-(sp)	; Keeps all
		bsr	select
		move.l	a4,d0
		add.l	#RXOFF,d0
		bsr	seraddr
		move.b	#RXSIZE&$ff,SERLEN(a3)
		move.b	#RXSIZE>>8,SERLEN+1(a3)
		move.b	#5,SERCMD(a3)
		move.b	SERLEN+1(a3),d0
		lsl.w	#8,d0
		move.b	SERLEN(a3),d0
		add.w	#RXOFF,d0
		move.w	d0,rxlen(a4)
		move.w	#RXOFF,rxpos(a4)
		move.l	(sp)+,d0
		rts

seraddr:			; IO_SER_ADDRESS = D0. Keeps all
		move.l	d0,-(sp)
		move.b	d0,SERADDR(a3)
		lsr.l	#8,d0
		move.b	d0,SERADDR+1(a3)
		lsr.l	#8,d0
		move.b	d0,SERADDR+2(a3)
		clr.b	SERADDR+3(a3)
		move.l	(sp)+,d0
		rts

rxany:				; a byte has come (in RXBUF or the port): Z clear. Keeps all
		move.l	d0,-(sp)
		move.w	rxpos(a4),d0
		cmp.w	rxlen(a4),d0
		scs	d0
		bne	.r
		btst	#0,(a2)
		sne	d0
.r:		tst.b	d0
		movem.l	(sp)+,d0	; (movem: the flags stay)
		rts

tx:				; D0.B to go: gathered in TXBUF, sent when it's full or a reply is
		move.l	d1,-(sp)	; awaited (getc). Keeps all
		move.w	txlen(a4),d1
		move.b	d0,0(a4,d1.w)
		addq.w	#1,d1
		move.w	d1,txlen(a4)
		cmp.w	#TXOFF+TXSIZE,d1
		bcs	.r
		bsr	txflush
.r:		move.l	(sp)+,d1
		rts

txflush:			; send what TXBUF holds, waiting for room as need be. Keeps all
		movem.l	d0-d1,-(sp)
.l:		move.w	txlen(a4),d1
		sub.w	txpos(a4),d1
		beq	.done
		btst	#2,(a2)			; (the port has closed: it goes nowhere)
		beq	.done
		bsr	select
		moveq	#0,d0
		move.w	txpos(a4),d0
		add.l	a4,d0
		bsr	seraddr
		move.b	d1,SERLEN(a3)
		lsr.w	#8,d1
		move.b	d1,SERLEN+1(a3)
		move.b	#6,SERCMD(a3)
		move.b	SERLEN+1(a3),d0
		lsl.w	#8,d0
		move.b	SERLEN(a3),d0
		add.w	d0,txpos(a4)
		tst.w	d0
		bne	.l
		bsr	keycancel		; no room yet (flow control): Esc gives up
		beq	.l
.done:		move.w	#TXOFF,txpos(a4)
		move.w	#TXOFF,txlen(a4)
		movem.l	(sp)+,d0-d1
		rts

keycancel:			; Esc or Ctrl-A typed (now or before): Z clear. Keeps all
		tst.b	xcancel(a4)
		bne	.r
		tst.b	KEYSIZE(a3)
		beq	.r
		move.l	d0,-(sp)
		move.b	KEYWAIT(a3),d0
		move.b	d0,KEYDEQ(a3)
		cmp.b	#27,d0
		beq	.c
		cmp.b	#1,d0
		bne	.n
.c:		st	xcancel(a4)
.n:		move.l	(sp)+,d0
		tst.b	xcancel(a4)
.r:		rts

purge:				; take what arrives until nothing has for D0.L ms
		move.l	d0,d2
.l:		move.l	d2,d0
		bsr	getc
		bpl	.l
		rts

drain:				; drop what has arrived already. Keeps all
		move.w	rxlen(a4),rxpos(a4)
.l:		btst	#0,(a2)
		beq	.r
		move.b	d0,1(a2)
		bra	.l
.r:		rts

can2:				; after a CAN: another within a second? Z if so
		move.l	#1000,d0
		bsr	getc
		cmp.l	#CAN,d0
		rts

sendcan:			; 8 CANs and 8 backspaces: the other end stops
		moveq	#7,d1
.c:		moveq	#CAN,d0
		bsr	tx
		dbra	d1,.c
		moveq	#7,d1
.b:		moveq	#8,d0
		bsr	tx
		dbra	d1,.b
		rts

crc16:				; the byte D0.B into the CRC D7.W (XMODEM's, $1021). Keeps the rest
		move.l	d1,-(sp)
		move.w	d7,d1
		lsr.w	#8,d1
		eor.b	d0,d1
		and.w	#$ff,d1
		add.w	d1,d1
		lsl.w	#8,d7
		move.l	a0,-(sp)
		lea	crctab(pc),a0
		move.w	(a0,d1.w),d1
		eor.w	d1,d7
		move.l	(sp)+,a0
		move.l	(sp)+,d1
		rts

div10:				; D0.L / 10: D0.L the quotient, D1.L the remainder. Changes D2
		move.l	d0,d1
		clr.w	d1
		swap	d1
		divu	#10,d1
		move.w	d1,d2
		move.w	d0,d1
		divu	#10,d1
		swap	d2
		move.w	d1,d2
		clr.w	d1
		swap	d1
		move.l	d2,d0
		rts

decstr:				; D0.L in decimal, zero ended, in decbuf: A0. Changes D0-D2
		lea	decbuf+11(a4),a0
		clr.b	(a0)
.l:		bsr	div10
		add.b	#'0',d1
		move.b	d1,-(a0)
		tst.l	d0
		bne	.l
		rts

prdec:				; D0.L in decimal to the console. Changes D0-D2, A0
		bsr	decstr
		bra	puts

parsedec:			; the number at A0 (after spaces): D0.L. Changes D1, A0
		moveq	#0,d0
.sp:		cmp.b	#' ',(a0)
		bne	.l
		addq.l	#1,a0
		bra	.sp
.l:		moveq	#0,d1
		move.b	(a0),d1
		sub.b	#'0',d1
		cmp.b	#10,d1
		bcc	.r
		addq.l	#1,a0
		add.l	d0,d0
		move.l	d0,-(sp)
		lsl.l	#2,d0
		add.l	(sp)+,d0
		add.l	d1,d0
		bra	.l
.r:		rts

; ---------------------------------------------------------------- XMODEM and YMODEM

xsend:				; XMODEM: the file xref
		bsr	drain			; (Cs from before are stale)
		bsr	xwaitc
		bne	.r
		move.b	#1,blk(a4)
		bra	xdata
.r:		rts

ysend:				; YMODEM: block 0 (the name and size), the file, then an empty block 0
		bsr	drain
		bsr	xwaitc
		bne	.r
		bsr	clr128
		lea	xname(a4),a0
		moveq	#0,d1
		move.b	(a0)+,d1
		subq.w	#1,d1
.n:		move.b	(a0)+,(a1)+
		dbra	d1,.n
		addq.l	#1,a1			; (the name's zero)
		move.l	a1,-(sp)
		move.l	xsize(a4),d0
		bsr	decstr
		move.l	(sp)+,a1
.s:		move.b	(a0)+,(a1)+
		bne	.s
		clr.b	blk(a4)
		move.w	#128,d5
		bsr	xputblk
		bne	.r
		bsr	xwaitc
		bne	.r
		move.b	#1,blk(a4)
		bsr	xdata
		bne	.r
		bsr	xwaitc			; the end of the batch: an empty block 0, sent
		bne	.r			; once (lrzsz's rb doesn't acknowledge it)
		bsr	clr128
		clr.b	blk(a4)
		move.w	#128,d5
		bsr	xsendblk
		move.l	#2000,d0
		bsr	getc
		moveq	#0,d0
.r:		rts

clr128:				; DATABUF's first 128 bytes zeroed: A1 = DATABUF
		lea	DATABUF,a1
		moveq	#31,d0
.z:		clr.l	(a1)+
		dbra	d0,.z
		lea	DATABUF,a1
		rts

xwaitc:				; the receiver's C (CRC) or NAK (checksum), within a minute: D0 = 0
		moveq	#59,d4		; or R_...
.w:		move.l	#1000,d0
		bsr	getc
		bmi	.t
		cmp.b	#'C',d0
		beq	.crc
		cmp.b	#NAK,d0
		beq	.sum
		cmp.b	#CAN,d0
		bne	.w
		bsr	can2
		bne	.w
		moveq	#R_CANCEL,d0
		rts
.t:		cmp.l	#-2,d0
		beq	.can
		dbra	d4,.w
		moveq	#R_FAIL,d0
		rts
.can:		bsr	sendcan
		moveq	#R_CANCEL,d0
		rts
.crc:		st	crcmode(a4)
		bra	.ok
.sum:		clr.b	crcmode(a4)
.ok:		bsr	drain
		moveq	#0,d0
		rts

xdata:				; the file from its mark, block blk on (1K with the CRC, else 128),
.next:		move.w	#1024,d5	; then EOT: D0 = 0 or R_...
		tst.b	crcmode(a4)
		bne	.rd
		move.w	#128,d5
.rd:		move.b	xref(a4),d0
		move.w	d5,d1
		lea	DATABUF,a1
		move.b	#$ca,d6
		bsr	rw
		beq	.got
		cmp.b	#$4c,d0			; the end of the file
		beq	.eot
.ferr:		bsr	sendcan
		moveq	#R_FILE,d0
		rts
.got:		move.w	d5,d3
		bsr	transcount
		exg	d3,d5			; D3 = what was read, D5 = the block's size
		tst.w	d3
		beq	.eot
		cmp.w	#128,d3
		bhi	.pad
		move.w	#128,d5
.pad:		lea	DATABUF,a0
		move.w	d3,d0
.p:		cmp.w	d5,d0
		bcc	.send
		move.b	#$1a,(a0,d0.w)
		addq.w	#1,d0
		bra	.p
.send:		move.w	d3,-(sp)
		bsr	xputblk
		move.w	(sp)+,d3
		tst.l	d0
		bne	.r
		and.l	#$ffff,d3
		add.l	d3,xbytes(a4)
		addq.b	#1,blk(a4)
		bsr	xprog
		bra	.next
.eot:		moveq	#9,d4
.e:		moveq	#EOT,d0
		bsr	tx
		move.l	#5000,d0
		bsr	getc
		cmp.l	#ACK,d0
		beq	.done
		cmp.l	#-2,d0
		beq	.can
		dbra	d4,.e
		moveq	#R_FAIL,d0
		rts
.can:		bsr	sendcan
		moveq	#R_CANCEL,d0
		rts
.done:		moveq	#0,d0
.r:		rts

xputblk:			; send the block (blk, D5 bytes of DATABUF) until the receiver takes
		moveq	#9,d4		; it: D0 = 0 or R_...
.try:		bsr	keycancel
		bne	.can
		bsr	xsendblk
.wait:		move.l	#10000,d0
		bsr	getc
		bmi	.to
		cmp.b	#ACK,d0
		beq	.ok
		cmp.b	#NAK,d0
		beq	.again
		cmp.b	#CAN,d0
		bne	.wait
		bsr	can2
		bne	.wait
		moveq	#R_CANCEL,d0
		rts
.to:		cmp.l	#-2,d0
		beq	.can
.again:		dbra	d4,.try
		bsr	sendcan
		moveq	#R_FAIL,d0
		rts
.ok:		moveq	#0,d0
		rts
.can:		bsr	sendcan
		moveq	#R_CANCEL,d0
		rts

xsendblk:			; block blk: SOH or STX, the number, its complement, D5 bytes of
		moveq	#SOH,d0		; DATABUF, the CRC or checksum
		cmp.w	#128,d5
		beq	.h
		moveq	#STX,d0
.h:		bsr	tx
		move.b	blk(a4),d0
		bsr	tx
		not.b	d0
		bsr	tx
		lea	DATABUF,a0
		moveq	#0,d7
		moveq	#0,d6
		move.w	d5,d3
		subq.w	#1,d3
.b:		move.b	(a0)+,d0
		bsr	tx
		add.b	d0,d6
		bsr	crc16
		dbra	d3,.b
		tst.b	crcmode(a4)
		beq	.sum
		move.w	d7,d0
		lsr.w	#8,d0
		bsr	tx
		move.b	d7,d0
		bra	tx
.sum:		move.b	d6,d0
		bra	tx

xrecv:				; XMODEM into the file xref
		clr.l	xsize(a4)
		move.b	#1,blk(a4)
		st	crcmode(a4)
		moveq	#0,d4
.start:		moveq	#'C',d0
		tst.b	crcmode(a4)
		bne	.s
		moveq	#NAK,d0
.s:		bsr	tx
		move.l	#3000,d0
		bsr	getc
		bmi	.t
		cmp.b	#SOH,d0
		beq	xblocks
		cmp.b	#STX,d0
		beq	xblocks
		cmp.b	#CAN,d0
		bne	.start
		bsr	can2
		bne	.start
		moveq	#R_CANCEL,d0
		rts
.t:		cmp.l	#-2,d0
		beq	.can
		addq.w	#1,d4
		cmp.w	#3,d4			; (three Cs unanswered: a checksum instead)
		bne	.n3
		clr.b	crcmode(a4)
.n3:		cmp.w	#20,d4
		bcs	.start
		moveq	#R_FAIL,d0
		rts
.can:		bsr	sendcan
		moveq	#R_CANCEL,d0
		rts

yrecv:				; YMODEM: files until an empty block 0
.file:		st	crcmode(a4)
		moveq	#0,d4
.c:		moveq	#'C',d0
		bsr	tx
		move.l	#3000,d0
		bsr	getc
		bmi	.ct
		cmp.b	#SOH,d0
		beq	.b0
		cmp.b	#STX,d0
		beq	.b0
		cmp.b	#CAN,d0
		bne	.c
		bsr	can2
		bne	.c
		moveq	#R_CANCEL,d0
		rts
.ct:		cmp.l	#-2,d0
		beq	.can
		addq.w	#1,d4
		cmp.w	#20,d4
		bcs	.c
		moveq	#R_FAIL,d0
		rts
.can:		bsr	sendcan
		moveq	#R_CANCEL,d0
		rts
.b0:		bsr	rblock
		bmi	.bad
		tst.b	rbnum(a4)
		bne	.bad
		lea	DATABUF,a0
		tst.b	(a0)
		beq	.end			; no name: the batch is over
		clr.b	127(a0)
		bsr	cleanname
		lea	DATABUF,a0
.z:		tst.b	(a0)+
		bne	.z
		bsr	parsedec
		move.l	d0,xsize(a4)
		bsr	newfile
		beq	.open
		bsr	sendcan
		moveq	#R_FILE,d0
		rts
.open:		bsr	pathname
		clr.l	zpos(a4)
		bsr	xprog
		moveq	#ACK,d0
		bsr	tx
		move.b	#1,blk(a4)
		moveq	#'C',d0
		bsr	tx
		moveq	#-1,d0
		bsr	xblocks
		move.l	d0,-(sp)
		bsr	xclose
		move.l	(sp)+,d0
		bne	.r
		addq.w	#1,xfiles(a4)
		bra	.file
.end:		moveq	#ACK,d0
		bsr	tx
		moveq	#0,d0
.r:		rts
.bad:		tst.b	xcancel(a4)
		bne	.can
		move.l	#500,d0
		bsr	purge
		bra	.c

xblocks:			; blocks from blk on, until EOT, into xref (at most xsize bytes if
		moveq	#0,d4		; it isn't 0). D0 = the first block's header, or -1. D0 = 0
		tst.l	d0		; or R_...
		bpl	.blk
.next:		bsr	keycancel
		bne	.can
		move.l	#10000,d0
		bsr	getc
		bmi	.to
		cmp.b	#SOH,d0
		beq	.blk
		cmp.b	#STX,d0
		beq	.blk
		cmp.b	#EOT,d0
		beq	.eot
		cmp.b	#CAN,d0
		bne	.next
		bsr	can2
		bne	.next
		moveq	#R_CANCEL,d0
		rts
.blk:		bsr	rblock
		bmi	.bad
		move.b	rbnum(a4),d0
		cmp.b	blk(a4),d0
		beq	.new
		addq.b	#1,d0
		cmp.b	blk(a4),d0
		beq	.ack			; (the last one again)
		bsr	sendcan
		moveq	#R_FAIL,d0
		rts
.new:		moveq	#0,d1
		move.w	d5,d1
		tst.l	xsize(a4)
		beq	.w
		move.l	xsize(a4),d0		; no further than the size
		sub.l	zpos(a4),d0
		bpl	.l
		moveq	#0,d0
.l:		cmp.l	d1,d0
		bcc	.w
		move.l	d0,d1
.w:		tst.l	d1
		beq	.cnt
		lea	DATABUF,a1
		bsr	fwrite
		beq	.cnt
		bsr	sendcan
		moveq	#R_FILE,d0
		rts
.cnt:		add.l	d1,zpos(a4)
		add.l	d1,xbytes(a4)
		addq.b	#1,blk(a4)
		bsr	xprog
.ack:		moveq	#ACK,d0
		bsr	tx
		moveq	#0,d4
		bra	.next
.eot:		moveq	#ACK,d0
		bsr	tx
		moveq	#0,d0
		rts
.to:		cmp.l	#-2,d0
		beq	.can
.bad:		tst.b	xcancel(a4)
		bne	.can
		move.l	#500,d0
		bsr	purge
		addq.w	#1,d4
		cmp.w	#10,d4
		bcc	.fail
		moveq	#NAK,d0
		cmp.b	#1,blk(a4)		; (nothing yet: ask again for a CRC)
		bne	.nak
		tst.b	crcmode(a4)
		beq	.nak
		moveq	#'C',d0
.nak:		bsr	tx
		bra	.next
.can:		bsr	sendcan
		moveq	#R_CANCEL,d0
		rts
.fail:		bsr	sendcan
		moveq	#R_FAIL,d0
		rts

rblock:				; the rest of a block after its header D0 (SOH or STX): its number
		move.w	#128,d5		; in rbnum, the data in DATABUF, D5 its size. D0 = 0 if
		cmp.b	#SOH,d0		; it's good, else -1 (the flags set)
		beq	.n
		move.w	#1024,d5
.n:		move.l	#1000,d0
		bsr	getc
		bmi	.bad
		move.b	d0,rbnum(a4)
		move.l	#1000,d0
		bsr	getc
		bmi	.bad
		not.b	d0
		cmp.b	rbnum(a4),d0
		sne	d6
		lea	DATABUF,a0
		moveq	#0,d7
		moveq	#0,d2
		move.w	d5,d3
		subq.w	#1,d3
.b:		move.l	#1000,d0
		bsr	getc
		bmi	.bad
		move.b	d0,(a0)+
		add.b	d0,d2
		bsr	crc16
		dbra	d3,.b
		move.l	#1000,d0
		bsr	getc
		bmi	.bad
		tst.b	crcmode(a4)
		beq	.sum
		bsr	crc16
		move.l	#1000,d0
		bsr	getc
		bmi	.bad
		bsr	crc16
		tst.w	d7
		bne	.bad
		bra	.chk
.sum:		cmp.b	d2,d0
		bne	.bad
.chk:		tst.b	d6
		bne	.bad
		moveq	#0,d0
		rts
.bad:		moveq	#-1,d0
		rts

; ---------------------------------------------------------------- ZMODEM

zsend:				; ZMODEM: the file xref
		lea	s_rz(pc),a0
		bsr	sends
		move.b	#10,xtries(a4)
.rq:		moveq	#0,d0
		bsr	zsetpos
		moveq	#ZRQINIT,d0
		bsr	zsendhex
.w:		move.l	#5000,d0
		bsr	zgethdr
		bmi	.werr
		cmp.b	#ZRINIT,d0
		beq	.init
		cmp.b	#ZCHALLENGE,d0		; (answered with its number)
		bne	.w
		moveq	#ZACK,d0
		bsr	zsendhex
		bra	.w
.werr:		cmp.l	#-2,d0
		beq	.can
		subq.b	#1,xtries(a4)
		bne	.rq
		bra	.fail
.init:		move.b	zhdr+4(a4),zflags(a4)
		move.b	zhdr+2(a4),d0		; the receiver's buffer (0: it streams)
		lsl.w	#8,d0
		move.b	zhdr+1(a4),d0
		move.w	d0,zbuflen(a4)
		move.b	#10,xtries(a4)
.file:		moveq	#0,d0			; ZFILE, binary, then "name", 0, the size, 0
		bsr	zsetpos
		move.b	#1,zhdr+4(a4)		; (ZCBIN)
		moveq	#ZFILE,d0
		bsr	zsendbin
		lea	PKTBUF,a1
		lea	xname(a4),a0
		moveq	#0,d1
		move.b	(a0)+,d1
		subq.w	#1,d1
.n:		move.b	(a0)+,(a1)+
		dbra	d1,.n
		clr.b	(a1)+
		move.l	a1,-(sp)
		move.l	xsize(a4),d0
		bsr	decstr
		move.l	(sp)+,a1
.s:		move.b	(a0)+,(a1)+
		bne	.s
		move.l	a1,d5
		sub.l	#PKTBUF,d5
		lea	PKTBUF,a0
		moveq	#ZCRCW,d4
		bsr	zsenddata
.fw:		move.l	#10000,d0
		bsr	zgethdr
		bmi	.ferr
		cmp.b	#ZRPOS,d0
		beq	.rpos
		cmp.b	#ZSKIP,d0
		beq	.fin
		cmp.b	#ZRINIT,d0		; (it didn't get the ZFILE)
		bne	.fw
.ferr:		cmp.l	#-2,d0
		beq	.can
		subq.b	#1,xtries(a4)
		bne	.file
		bra	.fail
.rpos:		bsr	zgetpos			; start (again) from where it says
		move.l	d0,zpos(a4)
		move.l	d0,xbytes(a4)
		bsr	seek
		bne	.ffail
		subq.b	#1,xtries(a4)
		beq	.fail
.data:		move.l	zpos(a4),d0
		bsr	zsetpos
		moveq	#ZDATA,d0
		bsr	zsendbin
.dl:		bsr	keycancel
		bne	.can
		bsr	rxany			; something from the receiver: ZRPOS?
		beq	.rd
		move.l	#200,d0
		bsr	zgethdr
		cmp.l	#-2,d0
		beq	.can
		cmp.l	#ZRPOS,d0
		beq	.rpos
.rd:		move.b	xref(a4),d0
		move.w	#1024,d1
		lea	DATABUF,a1
		move.b	#$ca,d6
		bsr	rw
		beq	.got
		cmp.b	#$4c,d0
		bne	.ffail
		moveq	#0,d5
		bra	.last
.got:		bsr	transcount
		move.l	zpos(a4),d0
		add.l	d5,d0
		cmp.l	xsize(a4),d0
		bcc	.last
		moveq	#ZCRCG,d4		; (streaming, or an ACK each time)
		tst.w	zbuflen(a4)
		beq	.sd
		moveq	#ZCRCW,d4
.sd:		lea	DATABUF,a0
		bsr	zsenddata
		add.l	d5,zpos(a4)
		add.l	d5,xbytes(a4)
		bsr	xprog
		cmp.b	#ZCRCW,d4
		bne	.dl
.aw:		move.l	#10000,d0
		bsr	zgethdr
		bmi	.aerr
		cmp.b	#ZACK,d0
		beq	.dl
		cmp.b	#ZRPOS,d0
		beq	.rpos
		bra	.aw
.aerr:		cmp.l	#-2,d0
		beq	.can
		bra	.fail
.last:		moveq	#ZCRCE,d4
		lea	DATABUF,a0
		bsr	zsenddata
		add.l	d5,zpos(a4)
		add.l	d5,xbytes(a4)
		bsr	xprog
		move.b	#10,xtries(a4)
.eof:		move.l	zpos(a4),d0
		bsr	zsetpos
		moveq	#ZEOF,d0
		bsr	zsendbin
.ew:		move.l	#10000,d0
		bsr	zgethdr
		bmi	.eerr
		cmp.b	#ZRINIT,d0
		beq	.fin
		cmp.b	#ZRPOS,d0
		beq	.rpos
		bra	.ew
.eerr:		cmp.l	#-2,d0
		beq	.can
		subq.b	#1,xtries(a4)
		bne	.eof
		bra	.fail
.fin:		move.b	#4,xtries(a4)
.fl:		moveq	#0,d0
		bsr	zsetpos
		moveq	#ZFIN,d0
		bsr	zsendhex
		move.l	#5000,d0
		bsr	zgethdr
		cmp.l	#ZFIN,d0
		beq	.oo
		cmp.l	#-2,d0
		beq	.can
		subq.b	#1,xtries(a4)
		bne	.fl
.oo:		moveq	#'O',d0
		bsr	tx
		bsr	tx
		moveq	#0,d0
		rts
.can:		bsr	sendcan
		moveq	#R_CANCEL,d0
		rts
.fail:		bsr	sendcan
		moveq	#R_FAIL,d0
		rts
.ffail:		bsr	sendcan
		moveq	#R_FILE,d0
		rts

zrecv:				; ZMODEM: files until ZFIN
		clr.b	xref(a4)
		move.b	#10,xtries(a4)
.init:		moveq	#0,d0
		bsr	zsetpos
		move.b	#3,zhdr+4(a4)		; ZF0: CANFDX | CANOVIO (no CRC-32)
		moveq	#ZRINIT,d0
		bsr	zsendhex
.hdr:		move.l	#10000,d0
		bsr	zgethdr
		bmi	.err
		cmp.b	#ZRQINIT,d0
		beq	.init
		cmp.b	#ZSINIT,d0
		beq	.sinit
		cmp.b	#ZFILE,d0
		beq	.file
		cmp.b	#ZDATA,d0
		beq	.data
		cmp.b	#ZEOF,d0
		beq	.eof
		cmp.b	#ZFIN,d0
		beq	.fin
		cmp.b	#ZCAN,d0
		beq	.rcan
		cmp.b	#ZABORT,d0
		beq	.rcan
		bra	.hdr
.err:		cmp.l	#-2,d0
		beq	.can
		subq.b	#1,xtries(a4)
		beq	.fail
		tst.b	xref(a4)		; in a file: ask for the data again
		beq	.init
		bra	.rpos
.sinit:		bsr	zrecvdata		; (its attention string isn't used)
		moveq	#1,d0
		bsr	zsetpos
		moveq	#ZACK,d0
		bsr	zsendhex
		bra	.hdr
.file:		bsr	zrecvdata
		bmi	.err
		bsr	xclose
		lea	DATABUF,a0
		clr.b	(a0,d5.w)
		bsr	cleanname
		lea	DATABUF,a0
.z:		tst.b	(a0)+
		bne	.z
		bsr	parsedec
		move.l	d0,xsize(a4)
		bsr	newfile
		bne	.nofile
		bsr	pathname
		clr.l	zpos(a4)
		bsr	xprog
		move.b	#10,xtries(a4)
.rpos:		move.l	zpos(a4),d0
		bsr	zsetpos
		moveq	#ZRPOS,d0
		bsr	zsendhex
		bra	.hdr
.data:		tst.b	xref(a4)
		beq	.hdr
		bsr	zgetpos
		cmp.l	zpos(a4),d0
		bne	.rpos
.sub:		bsr	keycancel
		bne	.can
		bsr	zrecvdata
		bmi	.suberr
		move.l	d0,-(sp)
		move.w	d5,d1
		beq	.nw
		lea	DATABUF,a1
		bsr	fwrite
		bne	.ferr
		and.l	#$ffff,d1
		add.l	d1,zpos(a4)
		add.l	d1,xbytes(a4)
		bsr	xprog
.nw:		move.l	(sp)+,d0
		move.b	#10,xtries(a4)
		cmp.b	#ZCRCG,d0
		beq	.sub
		cmp.b	#ZCRCE,d0
		beq	.hdr
		move.l	d0,-(sp)		; ZCRCQ and ZCRCW want a ZACK
		move.l	zpos(a4),d0
		bsr	zsetpos
		moveq	#ZACK,d0
		bsr	zsendhex
		move.l	(sp)+,d0
		cmp.b	#ZCRCQ,d0
		beq	.sub
		bra	.hdr
.ferr:		addq.l	#4,sp
		bsr	sendcan
		moveq	#R_FILE,d0
		rts
.suberr:	cmp.l	#-2,d0
		beq	.can
		subq.b	#1,xtries(a4)
		beq	.fail
		move.l	#200,d0
		bsr	purge
		bra	.rpos
.eof:		tst.b	xref(a4)
		beq	.init
		bsr	zgetpos
		cmp.l	zpos(a4),d0
		bne	.hdr
		bsr	xclose
		addq.w	#1,xfiles(a4)
		move.b	#10,xtries(a4)
		bra	.init
.fin:		moveq	#0,d0
		bsr	zsetpos
		moveq	#ZFIN,d0
		bsr	zsendhex
		move.l	#500,d0			; ("OO")
		bsr	purge
		moveq	#0,d0
		rts
.nofile:	bsr	sendcan
		moveq	#R_FILE,d0
		rts
.can:		bsr	sendcan
.rcan:		moveq	#R_CANCEL,d0
		rts
.fail:		bsr	sendcan
		moveq	#R_FAIL,d0
		rts

zsetpos:			; zhdr+1..4 = D0.L, low byte first
		move.b	d0,zhdr+1(a4)
		lsr.l	#8,d0
		move.b	d0,zhdr+2(a4)
		lsr.l	#8,d0
		move.b	d0,zhdr+3(a4)
		lsr.l	#8,d0
		move.b	d0,zhdr+4(a4)
		rts

zgetpos:			; D0.L = zhdr+1..4
		moveq	#0,d0
		move.b	zhdr+4(a4),d0
		lsl.l	#8,d0
		move.b	zhdr+3(a4),d0
		lsl.l	#8,d0
		move.b	zhdr+2(a4),d0
		lsl.l	#8,d0
		move.b	zhdr+1(a4),d0
		rts

zsendhex:			; a hex header: type D0, zhdr+1..4
		move.b	d0,zhdr(a4)
		moveq	#ZPAD,d0
		bsr	tx
		bsr	tx
		moveq	#ZDLE,d0
		bsr	tx
		moveq	#ZHEX,d0
		bsr	tx
		moveq	#0,d7
		lea	zhdr(a4),a0
		moveq	#4,d3
.b:		move.b	(a0)+,d0
		bsr	crc16
		bsr	sendhex
		dbra	d3,.b
		move.w	d7,d0
		lsr.w	#8,d0
		bsr	sendhex
		move.b	d7,d0
		bsr	sendhex
		moveq	#13,d0
		bsr	tx
		move.b	#$8a,d0
		bsr	tx
		cmp.b	#ZFIN,zhdr(a4)
		beq	.r
		cmp.b	#ZACK,zhdr(a4)
		beq	.r
		moveq	#$11,d0			; XON
		bsr	tx
.r:		rts

sendhex:			; D0.B as two lower case hex digits. Keeps all
		movem.l	d0-d1,-(sp)
		move.b	d0,d1
		lsr.b	#4,d0
		bsr	.d
		move.b	d1,d0
		bsr	.d
		movem.l	(sp)+,d0-d1
		rts
.d:		and.b	#$0f,d0
		add.b	#'0',d0
		cmp.b	#'9'+1,d0
		bcs	.s
		add.b	#'a'-'9'-1,d0
.s:		bra	tx

zsendbin:			; a binary header, CRC-16: type D0, zhdr+1..4
		move.b	d0,zhdr(a4)
		moveq	#ZPAD,d0
		bsr	tx
		moveq	#ZDLE,d0
		bsr	tx
		moveq	#ZBIN,d0
		bsr	tx
		moveq	#0,d7
		lea	zhdr(a4),a0
		moveq	#4,d3
.b:		move.b	(a0)+,d0
		bsr	crc16
		bsr	zsendesc
		dbra	d3,.b
		move.w	d7,d0
		lsr.w	#8,d0
		bsr	zsendesc
		move.b	d7,d0
		bra	zsendesc

zsendesc:			; D0.B, after a ZDLE if it needs one. Keeps all
		movem.l	d0-d1,-(sp)
		move.b	d0,d1
		and.b	#$7f,d1
		cmp.b	#$10,d1
		beq	.e
		cmp.b	#$11,d1
		beq	.e
		cmp.b	#$13,d1
		beq	.e
		cmp.b	#$0d,d1
		beq	.e
		cmp.b	#ZDLE,d1
		bne	.p
.e:		move.b	d0,d1
		moveq	#ZDLE,d0
		bsr	tx
		move.b	d1,d0
		eor.b	#$40,d0
.p:		bsr	tx
		movem.l	(sp)+,d0-d1
		rts

zsenddata:			; a data subpacket: D5.W bytes at A0, the end D4 (ZCRCE ...), CRC-16
		moveq	#0,d7
		move.w	d5,d3
		bra	.e
.b:		move.b	(a0)+,d0
		bsr	crc16
		bsr	zsendesc
.e:		dbra	d3,.b
		moveq	#ZDLE,d0
		bsr	tx
		move.b	d4,d0
		bsr	tx
		bsr	crc16
		move.w	d7,d0
		lsr.w	#8,d0
		bsr	zsendesc
		move.b	d7,d0
		bsr	zsendesc
		cmp.b	#ZCRCW,d4
		bne	.r
		moveq	#$11,d0
		bsr	tx
.r:		rts

zraw:				; a byte within D0.L ms, XON and XOFF dropped (as getc)
		move.l	d0,-(sp)
.g:		move.l	(sp),d0
		bsr	getc
		bmi	.r
		cmp.b	#$11,d0
		beq	.g
		cmp.b	#$13,d0
		beq	.g
		cmp.b	#$91,d0
		beq	.g
		cmp.b	#$93,d0
		beq	.g
.r:		addq.l	#4,sp
		tst.l	d0
		rts

zgetc:				; a data byte, ZDLE undone, within 2 s: D0.L = 0-255, $100 + the
		move.l	#2000,d0	; subpacket's end (ZCRCE ...), -1 the time ran out, -2
		bsr	zraw		; cancelled, -3 nonsense
		bmi	.r
		cmp.b	#ZDLE,d0
		beq	.z
		tst.l	d0
		rts
.z:		move.l	#2000,d0
		bsr	zraw
		bmi	.r
		cmp.b	#ZDLE,d0		; CAN CAN ...: five of them cancel
		bne	.nc
		moveq	#2,d1
.cc:		move.l	#2000,d0
		bsr	zraw
		bmi	.r
		cmp.b	#ZDLE,d0
		bne	.bad
		dbra	d1,.cc
		moveq	#-2,d0
		rts
.nc:		cmp.b	#ZCRCE,d0
		bcs	.x
		cmp.b	#ZCRCW+1,d0
		bcc	.x
		or.w	#$100,d0
		rts
.x:		cmp.b	#'l',d0
		bne	.nl
		move.l	#$7f,d0
		rts
.nl:		cmp.b	#'m',d0
		bne	.nm
		move.l	#$ff,d0
		rts
.nm:		btst	#6,d0
		beq	.bad
		btst	#5,d0
		bne	.bad
		eor.b	#$40,d0
		and.l	#$ff,d0
		rts
.bad:		moveq	#-3,d0
.r:		rts

zhexbyte:			; two hex digits: D0.L the byte (negative for trouble, as zgetc)
		bsr	.dig
		bmi	.r
		move.b	d0,d2
		lsl.b	#4,d2
		bsr	.dig
		bmi	.r
		or.b	d2,d0
		and.l	#$ff,d0
		rts
.dig:		move.l	#2000,d0
		bsr	zraw
		bmi	.r
		sub.b	#'0',d0
		cmp.b	#10,d0
		bcs	.ok
		sub.b	#'a'-'0',d0
		cmp.b	#6,d0
		bcc	.bad
		add.b	#10,d0
.ok:		and.l	#$ff,d0
		rts
.bad:		moveq	#-3,d0
.r:		rts

zgethdr:			; a header, each byte within D0.L ms: D0.L its type (zhdr), -1
		move.l	d0,d6		; nothing, -2 cancelled, -3 a bad one. The flags are set
		move.w	#1400,d5	; (the rubbish it will pass over)
		moveq	#0,d4		; (CANs in a row)
.s:		move.l	d6,d0
		bsr	zraw
		bmi	.r
.s1:		cmp.b	#ZPAD,d0
		beq	.pad
		cmp.b	#CAN,d0
		bne	.nc
		addq.w	#1,d4
		cmp.w	#5,d4
		bcs	.cnt
		moveq	#-2,d0
		rts
.nc:		moveq	#0,d4
.cnt:		subq.w	#1,d5
		bne	.s
		moveq	#-1,d0
		rts
.pad:		move.l	d6,d0
		bsr	zraw
		bmi	.r
		cmp.b	#ZPAD,d0
		beq	.pad
		cmp.b	#ZDLE,d0
		bne	.s1
		move.l	d6,d0
		bsr	zraw
		bmi	.r
		cmp.b	#ZBIN,d0
		beq	.bin
		cmp.b	#ZHEX,d0
		bne	.s1
		lea	zhdr(a4),a0		; hex: 5 bytes and the CRC, as 14 digits
		moveq	#0,d7
		moveq	#6,d3
.hb:		bsr	zhexbyte
		bmi	.r
		bsr	crc16
		move.b	d0,(a0)+
		dbra	d3,.hb
		tst.w	d7
		bne	.bad
		moveq	#100,d0			; then CR LF, if they've come
		bsr	zpeek
		bmi	.got
		and.b	#$7f,d0
		cmp.b	#13,d0
		bne	.got
		addq.w	#1,rxpos(a4)		; (taken)
		moveq	#100,d0
		bsr	zpeek
		bmi	.got
		and.b	#$7f,d0
		cmp.b	#10,d0
		bne	.got
		addq.w	#1,rxpos(a4)
		bra	.got
.bin:		lea	zhdr(a4),a0		; binary: 5 bytes and the CRC
		moveq	#0,d7
		moveq	#6,d3
.bb:		bsr	zgetc
		bmi	.r
		cmp.w	#$100,d0
		bcc	.bad
		bsr	crc16
		move.b	d0,(a0)+
		dbra	d3,.bb
		tst.w	d7
		bne	.bad
.got:		moveq	#0,d0
		move.b	zhdr(a4),d0
		rts
.bad:		moveq	#-3,d0
.r:		rts

zpeek:				; the next byte within D0.L ms, left where it is: D0.L, or -1
		bsr	getc
		bmi	.r
		subq.w	#1,rxpos(a4)		; (it stays)
		tst.l	d0
.r:		rts

zrecvdata:			; a data subpacket into DATABUF: D5.W its length, D0.L its end (ZCRCE
		lea	DATABUF,a0	; ...), or -1 the time ran out, -2 cancelled, -3 bad
		moveq	#0,d5
		moveq	#0,d7
.b:		bsr	zgetc
		bmi	.r
		cmp.w	#$100,d0
		bcc	.end
		cmp.w	#1024,d5
		bcc	.bad
		move.b	d0,(a0)+
		addq.w	#1,d5
		bsr	crc16
		bra	.b
.end:		move.w	d0,d4
		bsr	crc16
		bsr	zgetc
		bmi	.r
		cmp.w	#$100,d0
		bcc	.bad
		bsr	crc16
		bsr	zgetc
		bmi	.r
		cmp.w	#$100,d0
		bcc	.bad
		bsr	crc16
		tst.w	d7
		bne	.bad
		moveq	#0,d0
		move.b	d4,d0
		rts
.bad:		moveq	#-3,d0
.r:		rts

; ---------------------------------------------------------------- Kermit

ksend:				; Kermit: S, F, the file in D packets, Z, B
		bsr	kdefaults
		bsr	kparams
		moveq	#'S',d0
		bsr	kwaitack
		bne	.r
		bsr	ktheirs
		bsr	knext
		lea	xname(a4),a0		; F: the name
		lea	KSBUF,a1
		moveq	#0,d5
		move.b	(a0)+,d5
		move.w	d5,d1
		subq.w	#1,d1
.n:		move.b	(a0)+,(a1)+
		dbra	d1,.n
		moveq	#'F',d0
		bsr	kwaitack
		bne	.r
		bsr	knext
		clr.w	dbpos(a4)
		clr.w	dblen(a4)
		clr.b	xeof(a4)
.d:		bsr	kfill
		bne	.r
		tst.w	d5
		beq	.z
		moveq	#'D',d0
		bsr	kwaitack
		bne	.r
		moveq	#0,d0
		move.w	kraw(a4),d0
		add.l	d0,xbytes(a4)
		bsr	xprog
		bsr	knext
		bra	.d
.z:		moveq	#0,d5
		moveq	#'Z',d0
		bsr	kwaitack
		bne	.r
		bsr	knext
		moveq	#0,d5
		moveq	#'B',d0
		bra	kwaitack
.r:		rts

krecv:				; Kermit: files until B
		bsr	kdefaults
		move.b	#20,xtries(a4)
.s:		move.l	#5000,d0		; the S packet
		bsr	krpack
		bmi	.serr
		cmp.b	#'S',d0
		bne	.s
		bsr	ktheirs
		move.b	krseq(a4),kseq(a4)
		bsr	kparams
		moveq	#'Y',d0
		bsr	kspack
		bsr	knext
		move.b	#10,xtries(a4)
.p:		bsr	keycancel
		bne	.can
		move.l	#5000,d0
		bsr	krpack
		bmi	.perr
		move.b	krseq(a4),d1
		cmp.b	kseq(a4),d1
		beq	.cur
		addq.b	#1,d1			; the last one again: acknowledge it again
		and.b	#63,d1
		cmp.b	kseq(a4),d1
		bne	.p
		move.b	kseq(a4),-(sp)
		move.b	krseq(a4),kseq(a4)
		moveq	#0,d5
		cmp.b	#'S',d0
		bne	.ra
		bsr	kparams
.ra:		moveq	#'Y',d0
		bsr	kspack
		move.b	(sp)+,kseq(a4)
		bra	.p
.cur:		move.b	#10,xtries(a4)
		cmp.b	#'F',d0
		beq	.f
		cmp.b	#'D',d0
		beq	.d
		cmp.b	#'Z',d0
		beq	.z
		cmp.b	#'B',d0
		beq	.b
		cmp.b	#'E',d0
		beq	.rfail
		bra	.ack
.f:		bsr	kdecode
		lea	DATABUF,a0
		clr.b	(a0,d3.w)
		bsr	xclose
		bsr	cleanname
		bsr	newfile
		bne	.nofile
		bsr	pathname
		clr.l	xsize(a4)
		bsr	xprog
		bra	.ack
.d:		tst.b	xref(a4)
		beq	.ack
		bsr	kdecode
		move.w	d3,d1
		beq	.ack
		lea	DATABUF,a1
		bsr	fwrite
		bne	.ferr
		and.l	#$ffff,d1
		add.l	d1,xbytes(a4)
		bsr	xprog
		bra	.ack
.z:		tst.b	xref(a4)
		beq	.ack
		bsr	xclose
		addq.w	#1,xfiles(a4)
.ack:		moveq	#0,d5
		moveq	#'Y',d0
		bsr	kspack
		bsr	knext
		bra	.p
.b:		moveq	#0,d5
		moveq	#'Y',d0
		bsr	kspack
		moveq	#0,d0
		rts
.perr:		cmp.l	#-2,d0
		beq	.can
		subq.b	#1,xtries(a4)
		beq	.fail
		moveq	#0,d5
		moveq	#'N',d0
		bsr	kspack
		bra	.p
.serr:		cmp.l	#-2,d0
		beq	.can
		subq.b	#1,xtries(a4)
		beq	.fail
		bra	.s
.nofile:	bsr	kerror
		moveq	#R_FILE,d0
		rts
.ferr:		bsr	kerror
		moveq	#R_FILE,d0
		rts
.can:		bsr	kerror
		moveq	#R_CANCEL,d0
		rts
.fail:		moveq	#R_FAIL,d0
		rts
.rfail:		moveq	#R_FAIL,d0
		rts

kdefaults:			; before the other end's parameters are known
		clr.b	kseq(a4)
		move.b	#80,kmaxl(a4)
		move.b	#13,keol(a4)
		move.b	#'#',kqctl(a4)
		rts

knext:				; the next sequence number
		move.b	kseq(a4),d0
		addq.b	#1,d0
		and.b	#63,d0
		move.b	d0,kseq(a4)
		rts

kparams:			; ours in KSBUF: D5. MAXL 94, TIME 10, no padding, EOL CR, QCTL #,
		lea	KSBUF,a1	; no 8th bit quoting, the 1 character check, no repeats
		lea	s_kparams(pc),a0
		moveq	#0,d5
.c:		move.b	(a0)+,(a1)+
		addq.w	#1,d5
		tst.b	(a0)
		bne	.c
		rts

ktheirs:			; the other end's, from the S packet or its ACK (PKTBUF, D5 bytes)
		lea	PKTBUF,a0
		tst.w	d5
		beq	.r
		move.b	(a0),d0			; MAXL
		sub.b	#32,d0
		cmp.b	#10,d0
		bcs	.m
		cmp.b	#95,d0
		bcc	.m
		move.b	d0,kmaxl(a4)
.m:		cmp.w	#5,d5
		bcs	.r
		move.b	4(a0),d0		; EOL
		sub.b	#32,d0
		beq	.e
		move.b	d0,keol(a4)
.e:		cmp.w	#6,d5
		bcs	.r
		move.b	5(a0),d0		; QCTL
		cmp.b	#' ',d0
		beq	.r
		move.b	d0,kqctl(a4)
.r:		rts

kspack:				; send a packet: type D0, sequence kseq, D5 bytes of data at KSBUF
		move.b	d0,ktype(a4)
		moveq	#SOH,d0
		bsr	tx
		moveq	#0,d6			; the checksum
		move.b	d5,d0
		add.b	#3+32,d0
		add.b	d0,d6
		bsr	tx
		move.b	kseq(a4),d0
		add.b	#32,d0
		add.b	d0,d6
		bsr	tx
		move.b	ktype(a4),d0
		add.b	d0,d6
		bsr	tx
		lea	KSBUF,a0
		move.w	d5,d3
		bra	.e
.b:		move.b	(a0)+,d0
		add.b	d0,d6
		bsr	tx
.e:		dbra	d3,.b
		move.b	d6,d0
		and.b	#$c0,d0
		lsr.b	#6,d0
		add.b	d6,d0
		and.b	#$3f,d0
		add.b	#32,d0
		bsr	tx
		move.b	keol(a4),d0
		bra	tx

krpack:				; a packet within D0.L ms: D0.L its type, krseq, D5 data bytes at
		move.l	d0,d4		; PKTBUF; -1 the time ran out, -2 cancelled, -3 bad
.soh:		move.l	d4,d0
		bsr	getc
		bmi	.r
		cmp.b	#SOH,d0
		bne	.soh
.len:		move.l	#2000,d0
		bsr	getc
		bmi	.r
		cmp.b	#SOH,d0
		beq	.len
		moveq	#0,d6
		add.b	d0,d6
		sub.b	#32,d0
		cmp.b	#3,d0
		bcs	.bad
		cmp.b	#95,d0
		bcc	.bad
		moveq	#0,d5
		move.b	d0,d5
		subq.w	#3,d5
		move.l	#2000,d0
		bsr	getc
		bmi	.r
		cmp.b	#SOH,d0
		beq	.len
		add.b	d0,d6
		sub.b	#32,d0
		move.b	d0,krseq(a4)
		move.l	#2000,d0
		bsr	getc
		bmi	.r
		cmp.b	#SOH,d0
		beq	.len
		add.b	d0,d6
		move.b	d0,ktype(a4)
		lea	PKTBUF,a0
		move.w	d5,d3
		bra	.de
.d:		move.l	#2000,d0
		bsr	getc
		bmi	.r
		cmp.b	#SOH,d0
		beq	.len
		add.b	d0,d6
		move.b	d0,(a0)+
.de:		dbra	d3,.d
		move.l	#2000,d0
		bsr	getc
		bmi	.r
		move.b	d6,d1
		and.b	#$c0,d1
		lsr.b	#6,d1
		add.b	d6,d1
		and.b	#$3f,d1
		add.b	#32,d1
		cmp.b	d1,d0
		bne	.bad
		moveq	#0,d0
		move.b	ktype(a4),d0
		rts
.bad:		moveq	#-3,d0
.r:		rts

kwaitack:			; send the packet (type D0, D5 bytes of KSBUF) until it's acknowledged:
		move.b	d0,ksave(a4)	; D0 = 0 (the ACK's data in PKTBUF, D5) or R_...
		move.w	d5,kslen(a4)
		move.b	#10,xtries(a4)
.s:		move.b	ksave(a4),d0
		move.w	kslen(a4),d5
		bsr	kspack
.w:		move.l	#5000,d0
		bsr	krpack
		bmi	.err
		cmp.b	#'Y',d0
		bne	.nn
		move.b	krseq(a4),d0
		cmp.b	kseq(a4),d0
		bne	.w
.ok:		moveq	#0,d0
		rts
.nn:		cmp.b	#'N',d0
		bne	.ne
		move.b	kseq(a4),d0		; a NAK for the next one: this one arrived
		addq.b	#1,d0
		and.b	#63,d0
		cmp.b	krseq(a4),d0
		beq	.ok
		bra	.again
.ne:		cmp.b	#'E',d0
		bne	.w
		moveq	#R_FAIL,d0
		rts
.err:		cmp.l	#-2,d0
		beq	.can
.again:		subq.b	#1,xtries(a4)
		bne	.s
		moveq	#R_FAIL,d0
		rts
.can:		bsr	kerror
		moveq	#R_CANCEL,d0
		rts

kerror:				; an E packet: the other end stops
		lea	s_kcan(pc),a0
		lea	KSBUF,a1
		moveq	#0,d5
.c:		move.b	(a0)+,(a1)+
		addq.w	#1,d5
		tst.b	(a0)
		bne	.c
		moveq	#'E',d0
		bra	kspack

kfill:				; KSBUF from the file, quoted: D5 its length (0 at the end), kraw the
		lea	KSBUF,a1	; bytes it holds. D0 = 0 or R_FILE
		moveq	#0,d5
		clr.w	kraw(a4)
		moveq	#0,d3
		move.b	kmaxl(a4),d3
		subq.w	#5,d3			; (room for one more, quoted)
.l:		cmp.w	d3,d5
		bhi	.r
		bsr	kbyte
		bmi	.end
		addq.w	#1,kraw(a4)
		move.b	d0,d1
		and.b	#$7f,d1
		cmp.b	#32,d1
		bcs	.ctl
		cmp.b	#127,d1
		beq	.ctl
		cmp.b	#'#',d1
		bne	.p
		move.b	#'#',(a1)+
		addq.w	#1,d5
		bra	.p
.ctl:		move.b	#'#',(a1)+
		addq.w	#1,d5
		eor.b	#$40,d0
.p:		move.b	d0,(a1)+
		addq.w	#1,d5
		bra	.l
.end:		cmp.l	#-1,d0
		bne	.ferr
.r:		moveq	#0,d0
		rts
.ferr:		moveq	#R_FILE,d0
		rts

kbyte:				; the file's next byte: D0.L, -1 at its end, -3 if it can't be read.
		move.w	dbpos(a4),d0	; Keeps D3, D5, A1
		cmp.w	dblen(a4),d0
		bcs	.have
		tst.b	xeof(a4)
		bne	.end
		movem.l	d3/d5/a1,-(sp)
		move.b	xref(a4),d0
		move.w	#1024,d1
		lea	DATABUF,a1
		move.b	#$ca,d6
		bsr	rw
		sne	d1
		bsr	transcount
		move.w	d5,dblen(a4)
		movem.l	(sp)+,d3/d5/a1
		clr.w	dbpos(a4)
		tst.b	d1
		beq	.have0
		st	xeof(a4)
		cmp.b	#$4c,d0
		beq	.end
		moveq	#-3,d0
		rts
.have0:		tst.w	dblen(a4)
		bne	.have
		st	xeof(a4)
.end:		moveq	#-1,d0
		rts
.have:		lea	DATABUF,a0
		move.w	dbpos(a4),d0
		move.b	(a0,d0.w),d0
		and.l	#$ff,d0
		addq.w	#1,dbpos(a4)
		rts

kdecode:			; PKTBUF's D5 bytes, unquoted, into DATABUF: D3 of them
		lea	PKTBUF,a0
		lea	DATABUF,a1
		moveq	#0,d3
		move.w	d5,d2
.l:		subq.w	#1,d2
		bmi	.r
		move.b	(a0)+,d0
		cmp.b	kqctl(a4),d0
		bne	.s
		subq.w	#1,d2
		bmi	.r
		move.b	(a0)+,d0
		move.b	d0,d1
		and.b	#$7f,d1
		cmp.b	#$3f,d1
		bcs	.s
		cmp.b	#$60,d1
		bcc	.s
		eor.b	#$40,d0
.s:		move.b	d0,(a1)+
		addq.w	#1,d3
		bra	.l
.r:		rts

; ---------------------------------------------------------------- the words

s_sendp:	dc.b	"Send a file: which protocol?",0
s_recvp:	dc.b	"Receive files: which protocol?",0
s_protos:	dc.b	"ZYXKA",0
s_pnames:	dc.b	"ZZMODEM",0,"YYMODEM",0,"XXMODEM",0,"KKermit",0,"AASCII",0
t_proto:	dc.b	4,"Z  ZMODEM",0
		dc.b	5,"Y  YMODEM",0
		dc.b	6,"X  XMODEM",0
		dc.b	7,"K  Kermit",0
		dc.b	8,"A  ASCII",0
		dc.b	10,"Esc to leave.",0
		dc.b	$ff
s_bfile:	dc.b	"Send which file?",0
s_bdir:		dc.b	"Receive into which directory?",0
s_prefix:	dc.b	"Prefix: ",0
s_volumes:	dc.b	"The volumes",0
s_bkeys:	dc.b	"Enter: open or choose   P: set the prefix   Esc: leave",0
s_blank:	dc.b	"                                                          ",0
s_badpfx:	dc.b	"That prefix can't be set. Press a key.",0
s_here:		dc.b	"(receive here)",0
s_recvinto:	dc.b	"Receive into",0
t_recv:		dc.b	5,"Enter  start",0
		dc.b	6,"D      choose another directory",0
		dc.b	7,"Esc    leave",0
		dc.b	$ff
s_saveas:	dc.b	"Save as which file? ",0
s_sending:	dc.b	"sending",0
s_receiving:	dc.b	"receiving",0
s_colon:	dc.b	": ",0
s_file:		dc.b	"File:  ",0
s_bytes:	dc.b	"Bytes: ",0
s_of:		dc.b	" of ",0
s_pad:		dc.b	"          ",0
s_cps:		dc.b	"CPS: ",0
s_eta:		dc.b	"     ETA: ",0
s_esccan:	dc.b	"Esc cancels.",0
s_rz:		dc.b	"rz",13,0
s_recdef:	dc.b	"RECEIVED",0
s_kparams:	dc.b	"~* @-#N1 ",0
s_kcan:		dc.b	"Cancelled",0
		even
crctab:				; each byte's CRC-16 ($1021), for crc16
		dc.w	$0000,$1021,$2042,$3063,$4084,$50a5,$60c6,$70e7
		dc.w	$8108,$9129,$a14a,$b16b,$c18c,$d1ad,$e1ce,$f1ef
		dc.w	$1231,$0210,$3273,$2252,$52b5,$4294,$72f7,$62d6
		dc.w	$9339,$8318,$b37b,$a35a,$d3bd,$c39c,$f3ff,$e3de
		dc.w	$2462,$3443,$0420,$1401,$64e6,$74c7,$44a4,$5485
		dc.w	$a56a,$b54b,$8528,$9509,$e5ee,$f5cf,$c5ac,$d58d
		dc.w	$3653,$2672,$1611,$0630,$76d7,$66f6,$5695,$46b4
		dc.w	$b75b,$a77a,$9719,$8738,$f7df,$e7fe,$d79d,$c7bc
		dc.w	$48c4,$58e5,$6886,$78a7,$0840,$1861,$2802,$3823
		dc.w	$c9cc,$d9ed,$e98e,$f9af,$8948,$9969,$a90a,$b92b
		dc.w	$5af5,$4ad4,$7ab7,$6a96,$1a71,$0a50,$3a33,$2a12
		dc.w	$dbfd,$cbdc,$fbbf,$eb9e,$9b79,$8b58,$bb3b,$ab1a
		dc.w	$6ca6,$7c87,$4ce4,$5cc5,$2c22,$3c03,$0c60,$1c41
		dc.w	$edae,$fd8f,$cdec,$ddcd,$ad2a,$bd0b,$8d68,$9d49
		dc.w	$7e97,$6eb6,$5ed5,$4ef4,$3e13,$2e32,$1e51,$0e70
		dc.w	$ff9f,$efbe,$dfdd,$cffc,$bf1b,$af3a,$9f59,$8f78
		dc.w	$9188,$81a9,$b1ca,$a1eb,$d10c,$c12d,$f14e,$e16f
		dc.w	$1080,$00a1,$30c2,$20e3,$5004,$4025,$7046,$6067
		dc.w	$83b9,$9398,$a3fb,$b3da,$c33d,$d31c,$e37f,$f35e
		dc.w	$02b1,$1290,$22f3,$32d2,$4235,$5214,$6277,$7256
		dc.w	$b5ea,$a5cb,$95a8,$8589,$f56e,$e54f,$d52c,$c50d
		dc.w	$34e2,$24c3,$14a0,$0481,$7466,$6447,$5424,$4405
		dc.w	$a7db,$b7fa,$8799,$97b8,$e75f,$f77e,$c71d,$d73c
		dc.w	$26d3,$36f2,$0691,$16b0,$6657,$7676,$4615,$5634
		dc.w	$d94c,$c96d,$f90e,$e92f,$99c8,$89e9,$b98a,$a9ab
		dc.w	$5844,$4865,$7806,$6827,$18c0,$08e1,$3882,$28a3
		dc.w	$cb7d,$db5c,$eb3f,$fb1e,$8bf9,$9bd8,$abbb,$bb9a
		dc.w	$4a75,$5a54,$6a37,$7a16,$0af1,$1ad0,$2ab3,$3a92
		dc.w	$fd2e,$ed0f,$dd6c,$cd4d,$bdaa,$ad8b,$9de8,$8dc9
		dc.w	$7c26,$6c07,$5c64,$4c45,$3ca2,$2c83,$1ce0,$0cc1
		dc.w	$ef1f,$ff3e,$cf5d,$df7c,$af9b,$bfba,$8fd9,$9ff8
		dc.w	$6e17,$7e36,$4e55,$5e74,$2e93,$3eb2,$0ed1,$1ef0
t_types:	dc.b	$04,"TXT",$06,"BIN",$0f,"DIR",$fc,"BAS",$ff,"SYS",$fa,"INT"
t_results:	dc.w	s_r0-t_results,s_r1-t_results,s_r2-t_results,s_r3-t_results
s_r0:		dc.b	"Transfer complete.",0
s_r1:		dc.b	"Transfer cancelled.",0
s_r2:		dc.b	"Transfer failed: no answer, or too many errors.",0
s_r3:		dc.b	"Transfer stopped: a file couldn't be read or written.",0
		even
