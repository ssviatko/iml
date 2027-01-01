; term68.s - the serial terminal in ROM: TE [port] in the monitor (docs/serial.md)
;
; Assemble with vasm: vasmm68k_mot -Fbin -m68000 -o term68.bin term68.s
; Loaded at $fa0000 by m68k.c. minicom's keys (Ctrl-A, then a letter) and enough VT100 to
; use a Linux login or a BBS: plain TTY (the default), VT100 or PC ANSI. The same as
; term816.a and term.z80.
;
; Entry: jsr $fa0000 with D0.B = the port, or $ff: the first open one. A4 = the variables
; and A3 = the soft switches throughout; A2 = the port's data registers.

		org	$fa0000

IO		equ	$dffc00
; offsets from IO
KEYSIZE		equ	$00
KEYWAIT		equ	$01
KEYDEQ		equ	$02
MCELL		equ	$06
CLS		equ	$10
COLOR		equ	$11
CHAROUT		equ	$12
CHARREG		equ	$13
CURSH		equ	$14
CURSV		equ	$15
CURSOR		equ	$16
VIEWPAGE	equ	$18
DRAWPAGE	equ	$19
VIDMODE		equ	$20
CLOCKEP		equ	$a0		; the epoch's seconds (little-endian)
CLOCKMS		equ	$a8
CLOCKUPD	equ	$b2
DMAGO		equ	$2e
DMATAB		equ	$9d
SERDATA		equ	$160		; 4 per port: status, rx, tx, waiting
SERSEL		equ	$170
SERBAUD		equ	$172
SERFMT		equ	$173
SERFLOW		equ	$174
SERMODEM	equ	$175
SERCMD		equ	$178
SERLEN		equ	$17a
SERADDR		equ	$17c

MLIVEC		equ	$1010

; the screen: 80 x 34 in mode 9, 160 x 68 in mode 10 (cols and srows); the terminal uses
; rows(a4) of its lines
VIDEO		equ	$e00000		; page 0, the terminal's
VT100		equ	0
PCANSI		equ	1
TTY		equ	2		; plain: no escape sequences

; ---- the variables: TE has $DED000-$DEFFFF to itself (bank $DE, the system's)
VARS		equ	$def800
IOCAP		equ	$def000		; the I/O buffers (1024 each) of the capture
IOSEND		equ	$def400		; and the file being sent
port		equ	0
baud		equ	1		; the codes of IO_SER_BAUD,
databits	equ	2
parity		equ	3		; 0 none, 1 odd, 2 even
stops		equ	4
flow		equ	5		; 0 none, 1 RTS/CTS, 2 XON/XOFF
echo		equ	6
addlf		equ	7
addcr		equ	8
wrap		equ	9
bsdel		equ	10		; Backspace sends DEL (else Ctrl-H)
done		equ	11
capturing	equ	12
capref		equ	13
sref		equ	14
wrapped		equ	15		; (VT100) the next character goes on the next line
emul		equ	16		; VT100, PCANSI or TTY
; (17 is free)
rows		equ	18
top		equ	19		; the scroll region, rows from 0
bot		equ	20
appcur		equ	21		; the arrows send ESC O x
curvis		equ	22		; $80: the cursor shows
state		equ	23		; 0 text, 1 after ESC, 2 CSI, 3 (, 4 ), 5 #, 6 OSC
nargs		equ	24
private		equ	25		; a CSI's ? > = or intermediate byte
oldmode		equ	26
oldcolor	equ	27
cx		equ	28
cy		equ	29
; the attributes: what ESC 7 saves (ATTRS bytes)
attrs		equ	30
fgi		equ	30		; ANSI colour 0-7, 8 the default (the system's, 7)
bgi		equ	31
bold		equ	32
blink		equ	33
inverse		equ	34
fghi		equ	35		; 90-97
bghi		equ	36		; 100-107
gset0		equ	37		; nonzero: G0 is the line drawing set
gset1		equ	38
shift		equ	39		; G1 is in use (SO)
origin		equ	40		; rows count from the region's top
ATTRS		equ	11
saved		equ	42		; 11, then cx, cy
args		equ	56		; 16 bytes
devname		equ	72		; 32
path		equ	104		; 68: counted
parms		equ	172		; 12: the MLI's
numbuf		equ	184		; 8
dmab		equ	192		; 16: the DMA's
filebuf		equ	208		; 128
inbuf		equ	336		; 64
; the file transfers' (xfer68.s)
msnow		equ	400		; 4: milliseconds, counted by tick
deadline	equ	404		; 4
xbytes		equ	408		; 4: bytes moved
xsize		equ	412		; 4: the file's size (0: not known)
zpos		equ	416		; 4: where in the file
mslast		equ	420		; 2
dcount		equ	422		; 2: the browser's entries,
dsel		equ	424		; 2: the one chosen,
dtop		equ	426		; 2: the first on show
zbuflen		equ	428		; 2: the ZMODEM receiver's buffer (0: streaming)
xfiles		equ	430		; 2: files received
dbpos		equ	432		; 2: (Kermit) DATABUF's next byte,
dblen		equ	434		; 2: how many it holds
kslen		equ	436		; 2
kraw		equ	438		; 2
zhdr		equ	440		; 8: a ZMODEM header: the type, P0-P3 (and its CRC)
xref		equ	448		; the file's ref_num (0: none open)
xproto		equ	449		; Z, Y, X, K or A
xcancel		equ	450		; Esc or Ctrl-A typed
crcmode		equ	451		; (XMODEM) a CRC, not a checksum
blk		equ	452		; the block expected or sent
rbnum		equ	453		; the block that came
xtries		equ	454
dmode		equ	455		; the browser: 0 files, else directories
dvols		equ	456		; it shows the volumes
zflags		equ	457
xresult		equ	458
xeof		equ	459
kseq		equ	460
krseq		equ	461
ktype		equ	462
ksave		equ	463
kmaxl		equ	464		; the other end's MAXL, EOL and QCTL
keol		equ	465
kqctl		equ	466
decbuf		equ	468		; 12
pfx		equ	480		; 68: the prefix, counted
xname		equ	548		; 16: the file's name, counted
rxpos		equ	564		; 2: RXBUF's next byte, from A4 (RXOFF on)
rxlen		equ	566		; 2: its end
txpos		equ	568		; 2: TXBUF's first byte not yet sent, from A4
txlen		equ	570		; 2: its end
cols		equ	572		; 2: the screen's columns (80, or 160 in mode 10)
srows		equ	574		; 2: and its lines (34, or 68)
xfsec		equ	576		; 4: (xfer68.s) when the file started: the epoch's seconds
xfms		equ	580		; 2: and milliseconds
xflast		equ	582		; the second the rate was last worked out in (its low byte)
VARSIZE		equ	584
TXOFF		equ	$280		; (from A4) 256: what the transfers send, gathered
TXSIZE		equ	256
RXOFF		equ	$600		; (from A4) 512: what they receive
RXSIZE		equ	512

; ---------------------------------------------------------------- the entry

base:
		bra.w	start
		dc.b	"IMLTERM "

start:
		movem.l	d0-d7/a0-a4/a6,-(sp)
		lea	VARS,a4
		lea	IO,a3
		move.l	a4,a0
		move.w	#VARSIZE/4-1,d1
.clr:		clr.l	(a0)+
		dbra	d1,.clr
		and.w	#$ff,d0
		cmp.b	#4,d0
		bcs.s	.given
		moveq	#0,d0			; the first open port, else 0
		moveq	#3,d1
		lea	SERDATA(a3),a2
.find:		move.w	d1,d2
		lsl.w	#2,d2
		btst	#2,(a2,d2.w)
		beq.s	.nf
		move.w	d1,d0
.nf:		dbra	d1,.find
.given:		move.b	d0,port(a4)
		bsr	setport
		move.b	#TTY,emul(a4)
		st	bsdel(a4)
		move.b	VIDMODE(a3),d0		; mode 10 stays (160 x 68), anything else
		move.b	d0,oldmode(a4)		; becomes mode 9 (80 x 34)
		move.w	#80,cols(a4)
		move.w	#34,srows(a4)
		moveq	#9,d1
		cmp.b	#10,d0
		bne.s	.m9
		move.w	#160,cols(a4)
		move.w	#68,srows(a4)
		moveq	#10,d1
.m9:		move.b	COLOR(a3),oldcolor(a4)
		clr.b	VIEWPAGE(a3)
		clr.b	DRAWPAGE(a3)
		clr.b	MCELL(a3)
		move.b	d1,VIDMODE(a3)
		bsr	setrows
		bsr	reset
		bsr	clear
		bsr	getsetup
		lea	s_hello(pc),a0
		bsr	puts
		bsr	showport
		lea	s_2sp(pc),a0
		bsr	puts
		bsr	showbaud
		lea	s_2sp(pc),a0
		bsr	puts
		bsr	showfmt
		bsr	crlf
		moveq	#2,d1
		btst	#2,(a2)
		bne.s	.open
		lea	s_closed(pc),a0
		bsr	puts
		moveq	#3,d1
.open:		moveq	#0,d0
		bsr	goto
		move.b	curvis(a4),CURSOR(a3)

mainloop:
		btst	#0,(a2)
		beq.s	.nr
		bsr	receive
.nr:		tst.b	KEYSIZE(a3)
		beq.s	.nk
		bsr	getkey
		bsr	typed
.nk:		tst.b	done(a4)
		beq.s	mainloop

		bsr	capclose
		clr.b	CURSOR(a3)
		move.b	oldmode(a4),VIDMODE(a3)
		move.b	oldcolor(a4),COLOR(a3)
		bsr	clear
		move.b	#$80,CURSOR(a3)
		movem.l	(sp)+,d0-d7/a0-a4/a6
		rts

s_hello:	dc.b	"IML terminal.  Ctrl-A Z for help.",13,0
s_closed:	dc.b	"The port isn't open. qconsole: Preferences, Serial. Other consoles: -S device.",13,0
s_2sp:		dc.b	"  ",0
		even

; ---------------------------------------------------------------- the port

setport:			; A2 = the data registers of port(a4)
		moveq	#0,d0
		move.b	port(a4),d0
		lsl.w	#2,d0
		lea	SERDATA(a3),a2
		adda.w	d0,a2
		rts

select:				; IO_SER_SELECT = our port
		move.b	port(a4),SERSEL(a3)
		rts

getsetup:			; what the port is set to now
		bsr	select
		move.b	SERBAUD(a3),baud(a4)
		move.b	SERFLOW(a3),flow(a4)
		move.b	SERFMT(a3),d0
		move.b	d0,d1
		and.b	#3,d1
		addq.b	#5,d1
		move.b	d1,databits(a4)
		moveq	#1,d1
		btst	#2,d0
		beq.s	.s1
		moveq	#2,d1
.s1:		move.b	d1,stops(a4)
		lsr.b	#3,d0
		and.b	#3,d0
		move.b	d0,parity(a4)
		rts

setup:				; set the port up from baud, databits ..., then read it back
		bsr	select
		move.b	databits(a4),d0
		subq.b	#5,d0
		cmp.b	#2,stops(a4)
		bne.s	.s1
		or.b	#4,d0
.s1:		move.b	parity(a4),d1
		lsl.b	#3,d1
		or.b	d1,d0
		move.b	baud(a4),SERBAUD(a3)
		move.b	d0,SERFMT(a3)
		move.b	flow(a4),SERFLOW(a3)
		bra.s	getsetup

send:				; send D0.B; waits for room (Ctrl-A gives up). Keeps all
.w:		btst	#2,(a2)
		beq.s	.r
		btst	#1,(a2)
		bne.s	.s
		tst.b	KEYSIZE(a3)
		beq.s	.w
		cmp.b	#1,KEYWAIT(a3)
		bne.s	.w
.r:		rts
.s:		move.b	d0,2(a2)
		rts

sends:				; send the zero terminated string at A0
.l:		move.b	(a0)+,d0
		beq.s	.r
		bsr	send
		bra.s	.l
.r:		rts

csi:				; send ESC [
		moveq	#27,d0
		bsr	send
		moveq	#'[',d0
		bra	send

sendnum:			; send D0.W in decimal
		lea	numbuf+7(a4),a0
		clr.b	(a0)
		and.l	#$ffff,d0
.l:		divu	#10,d0
		swap	d0
		add.b	#'0',d0
		move.b	d0,-(a0)
		clr.w	d0
		swap	d0
		bne.s	.l
		bra	sends

; ---------------------------------------------------------------- the console

getkey:				; wait for a key: D0.B
.w:		tst.b	KEYSIZE(a3)
		beq.s	.w
		move.b	KEYWAIT(a3),d0
		move.b	d0,KEYDEQ(a3)
		rts

upkey:				; a key, as a capital
		bsr	getkey
upcase:		cmp.b	#'a',d0
		bcs.s	.r
		cmp.b	#'z',d0
		bhi.s	.r
		sub.b	#32,d0
.r:		rts

emit:				; D0.B to the console (13: a new line). Keeps all
		move.b	d0,CHAROUT(a3)
		move.b	d0,CHARREG(a3)
		rts

puts:				; the zero terminated string at A0
.l:		move.b	(a0)+,d0
		beq.s	.r
		bsr	emit
		bra.s	.l
.r:		rts

crlf:		moveq	#13,d0
		bra	emit

clear:				; clear the page being drawn on, cursor home
		clr.b	CURSH(a3)
		clr.b	CURSV(a3)
		move.b	#' ',CHAROUT(a3)
		move.b	d0,CLS(a3)
		rts

; ---------------------------------------------------------------- the terminal's screen
; Page 0, cols(a4) columns, rows(a4) lines. Our own cursor (cx, cy). Scrolling, erasing and
; inserting are DMA copies and fills of video memory; a cell is its row * cols + column

dmago:				; the block dmab: type D0.B, source D1, destination D2, length
		lea	dmab(a4),a0	; D3 (bytes), fill D4.W (character in the low byte)
		move.b	d0,(a0)+
		clr.b	(a0)+
		move.l	d1,d0
		bsr.s	.long
		move.l	d2,d0
		bsr.s	.long
		move.l	d3,d0
		bsr.s	.long
		move.b	d4,(a0)+
		move.w	d4,d0
		lsr.w	#8,d0
		move.b	d0,(a0)
		lea	dmab(a4),a0
		move.l	a0,d0
		move.b	d0,DMATAB(a3)
		lsr.l	#8,d0
		move.b	d0,DMATAB+1(a3)
		lsr.l	#8,d0
		move.b	d0,DMATAB+2(a3)
		move.b	d0,DMAGO(a3)
		rts
.long:		moveq	#3,d5		; D0, low byte first
.b:		move.b	d0,(a0)+
		lsr.l	#8,d0
		dbra	d5,.b
		rts

celladdr:			; D0.W = a cell -> D0 = its address
		and.l	#$ffff,d0
		add.l	d0,d0
		add.l	#VIDEO,d0
		rts

rowcell:			; D0.W = a row -> D0.W = its first cell
		mulu	cols(a4),d0
		rts

curcell:			; D0.W = the cursor's cell
		moveq	#0,d0
		move.b	cy(a4),d0
		mulu	cols(a4),d0
		moveq	#0,d1
		move.b	cx(a4),d1
		add.w	d1,d0
		rts

fillch:				; D2.W cells from cell D0.W get the character D1.B. Keeps d6/d7
		tst.w	d2
		ble.s	.r
		move.w	d2,d3
		and.l	#$ffff,d3
		add.l	d3,d3
		move.b	COLOR(a3),d4
		lsl.w	#8,d4
		move.b	d1,d4
		bsr.s	celladdr
		move.l	d0,d2
		moveq	#3,d0
		moveq	#0,d1
		bra	dmago
.r:		rts

blank:				; D2.W cells from cell D0.W are blanked
		moveq	#' ',d1
		bra.s	fillch

copy:				; D2.W cells from cell D1.W to cell D0.W. Keeps d6/d7
		tst.w	d2
		ble.s	.r
		move.w	d2,d3
		and.l	#$ffff,d3
		add.l	d3,d3
		bsr	celladdr
		move.l	d0,d2
		move.w	d1,d0
		bsr	celladdr
		move.l	d0,d1
		moveq	#1,d0
		bra	dmago
.r:		rts

; scroll rows D6 (first) to D7 (last) by D5 lines
scrollup:
		bsr.s	scrclip
		move.w	d6,d0		; copy from row first + n to row first
		bsr	rowcell
		move.w	d0,-(sp)
		move.w	d6,d0
		add.w	d5,d0
		bsr	rowcell
		move.w	d0,d1
		move.w	(sp)+,d0
		move.w	d7,d2
		sub.w	d6,d2
		addq.w	#1,d2
		sub.w	d5,d2
		mulu	cols(a4),d2
		move.w	d5,-(sp)
		bsr.s	copy
		move.w	(sp)+,d5
		move.w	d7,d0		; blank the last n
		addq.w	#1,d0
		sub.w	d5,d0
		bsr	rowcell
		move.w	d5,d2
		mulu	cols(a4),d2
		bra.s	blank

scrclip:			; D5 = at most the rows there are
		move.w	d7,d0
		sub.w	d6,d0
		addq.w	#1,d0
		cmp.w	d0,d5
		ble.s	.r
		move.w	d0,d5
.r:		rts

scrolldown:
		bsr.s	scrclip
		move.w	d6,d0
		add.w	d5,d0
		bsr	rowcell
		move.w	d0,-(sp)
		move.w	d6,d0
		bsr	rowcell
		move.w	d0,d1
		move.w	(sp)+,d0
		move.w	d7,d2
		sub.w	d6,d2
		addq.w	#1,d2
		sub.w	d5,d2
		mulu	cols(a4),d2
		move.w	d5,-(sp)
		bsr	copy
		move.w	(sp)+,d5
		move.w	d6,d0
		bsr	rowcell
		move.w	d5,d2
		mulu	cols(a4),d2
		bra	blank

region:				; D6, D7 = the scroll region
		moveq	#0,d6
		move.b	top(a4),d6
		moveq	#0,d7
		move.b	bot(a4),d7
		rts

home:				; the console's cursor to cx, cy. Keeps all
		move.b	cx(a4),CURSH(a3)
		move.b	cy(a4),CURSV(a3)
		rts

stream:				; D0.B = 13 or 10 for a console that shows the characters as
		clr.b	CURSV(a3)	; text (tconsole): from row 0 it scrolls nothing
		bsr	emit
		bra	home

goto:				; D0.W = column, D1.W = row, clipped to the terminal
		tst.w	d0
		bge.s	.x0
		moveq	#0,d0
.x0:		move.w	cols(a4),d2
		subq.w	#1,d2
		cmp.w	d2,d0
		ble.s	.x1
		move.w	d2,d0
.x1:		tst.w	d1
		bge.s	.y0
		moveq	#0,d1
.y0:		moveq	#0,d2
		move.b	rows(a4),d2
		cmp.w	d2,d1
		blt.s	.y1
		move.w	d2,d1
		subq.w	#1,d1
.y1:		move.b	d0,cx(a4)
		move.b	d1,cy(a4)
		clr.b	wrapped(a4)
		bra	home

gohome:				; to the top left (of the region, in origin mode)
		moveq	#0,d0
		moveq	#0,d1
		tst.b	origin(a4)
		beq	goto
		move.b	top(a4),d1
		bra	goto

creturn:
		clr.b	cx(a4)
		clr.b	wrapped(a4)
		bra	home

index:				; down a line, scrolling the region at its bottom
		clr.b	wrapped(a4)
		move.b	cy(a4),d0
		cmp.b	bot(a4),d0
		bne.s	.n
		bsr	region
		moveq	#1,d5
		bsr	scrollup
		bra	home
.n:		addq.b	#1,d0
		cmp.b	rows(a4),d0
		bcc	home
		move.b	d0,cy(a4)
		bra	home

rindex:				; up a line, scrolling the region down at its top
		clr.b	wrapped(a4)
		move.b	cy(a4),d0
		cmp.b	top(a4),d0
		bne.s	.n
		bsr	region
		moveq	#1,d5
		bsr	scrolldown
		bra	home
.n:		tst.b	d0
		beq	home
		subq.b	#1,cy(a4)
		bra	home

put:				; show the glyph D0.B
		move.b	d0,-(sp)
		tst.b	wrapped(a4)
		beq.s	.nw
		bsr	creturn
		bsr	index
		moveq	#13,d0
		bsr	stream
.nw:		bsr	home
		move.b	(sp),d0
		cmp.b	#32,d0
		bcs.s	.direct
		moveq	#0,d1		; the screen's corner: writing there would scroll it all
		move.b	cy(a4),d1
		addq.w	#1,d1
		cmp.w	srows(a4),d1
		bne.s	.emit
		moveq	#0,d1
		move.b	cx(a4),d1
		addq.w	#1,d1
		cmp.w	cols(a4),d1
		bne.s	.emit
.direct:	bsr	curcell			; (control codes' glyphs too)
		moveq	#1,d2
		move.b	(sp),d1
		bsr	fillch
		bra.s	.adv
.emit:		bsr	emit
.adv:		addq.l	#2,sp
		moveq	#0,d1
		move.b	cx(a4),d1
		addq.w	#1,d1
		cmp.w	cols(a4),d1
		bcc.s	.edge
		addq.b	#1,cx(a4)
		bra	home
.edge:		tst.b	wrap(a4)
		beq	home
		tst.b	emul(a4)		; PC ANSI wraps at once, a VT100 when the
		beq.s	.later			; next one comes
		bsr	creturn
		bsr	index
		moveq	#13,d0
		bra	stream
.later:		st	wrapped(a4)
		bra	home

; ---------------------------------------------------------------- the terminal's state

setrows:			; rows(a4): all the screen's, whatever the emulation
		move.w	srows(a4),d0
		move.b	d0,rows(a4)
		rts

reset:				; the modes and attributes as at the start (not the screen)
		lea	attrs(a4),a0
		moveq	#ATTRS-1,d0
.a:		clr.b	(a0)+
		dbra	d0,.a
		move.b	#8,fgi(a4)
		clr.b	top(a4)
		move.b	rows(a4),d0
		subq.b	#1,d0
		move.b	d0,bot(a4)
		clr.b	appcur(a4)
		clr.b	wrapped(a4)
		clr.b	state(a4)
		st	wrap(a4)
		move.b	#$80,curvis(a4)
		bsr	savecur
		bra	ink

clearterm:			; blank the terminal's lines, cursor to the top left
		moveq	#0,d2
		move.b	rows(a4),d2
		mulu	cols(a4),d2
		moveq	#0,d0
		bsr	blank
		moveq	#0,d0
		moveq	#0,d1
		bra	goto

retype:				; the emulation or the lines have changed
		bsr	setrows
		bsr	reset
		moveq	#0,d0			; blank what's under the terminal's lines
		move.b	rows(a4),d0
		move.w	srows(a4),d2
		sub.w	d0,d2
		mulu	cols(a4),d2
		bsr	rowcell
		bsr	blank
		moveq	#0,d0
		move.b	cx(a4),d0
		moveq	#0,d1
		move.b	cy(a4),d1
		bra	goto

ink:				; IO_CON_COLOR from the attributes (background * 16 + foreground)
		movem.l	d0-d3/a0-a1,-(sp)
		lea	ansi(pc),a0
		lea	light(pc),a1
		moveq	#0,d0
		move.b	fgi(a4),d0
		move.b	(a0,d0.w),d1
		move.b	bold(a4),d2
		or.b	fghi(a4),d2
		beq.s	.f
		move.b	(a1,d0.w),d1
.f:		move.b	bgi(a4),d0
		move.b	(a0,d0.w),d3
		move.b	blink(a4),d2		; (PC ANSI: blink is a bright background)
		and.b	emul(a4),d2
		or.b	bghi(a4),d2
		beq.s	.b
		move.b	(a1,d0.w),d3
.b:		tst.b	inverse(a4)
		beq.s	.n
		exg	d1,d3
.n:		lsl.b	#4,d3
		or.b	d3,d1
		move.b	d1,COLOR(a3)
		movem.l	(sp)+,d0-d3/a0-a1
		rts

ansi:		dc.b	0,1,12,13,6,3,14,10,7	; ANSI's 8 colours in the console's (the
light:		dc.b	5,11,12,13,7,3,14,15,15	; default foreground: 7), and bright
		even

savecur:			; ESC 7: the attributes and the cursor
		lea	attrs(a4),a0
		lea	saved(a4),a1
		moveq	#ATTRS-1,d0
.l:		move.b	(a0)+,(a1)+
		dbra	d0,.l
		move.b	cx(a4),(a1)+
		move.b	cy(a4),(a1)
		rts

restcur:			; ESC 8
		lea	saved(a4),a0
		lea	attrs(a4),a1
		moveq	#ATTRS-1,d0
.l:		move.b	(a0)+,(a1)+
		dbra	d0,.l
		bsr	ink
		moveq	#0,d0
		move.b	(a0)+,d0
		moveq	#0,d1
		move.b	(a0),d1
		bra	goto

; ---------------------------------------------------------------- VT100 and PC ANSI

receive:			; take what has arrived (up to 64), capture it, show it
		lea	inbuf(a4),a0
		moveq	#0,d3
.l:		btst	#0,(a2)
		beq.s	.got
		move.b	1(a2),(a0)+
		move.b	d0,1(a2)
		addq.w	#1,d3
		cmp.w	#64,d3
		bcs.s	.l
.got:		tst.w	d3
		beq.s	.r
		move.w	d3,-(sp)
		bsr	capwrite
		move.w	(sp)+,d3
		clr.b	CURSOR(a3)
		lea	inbuf(a4),a6
		subq.w	#1,d3
.s:		move.b	(a6)+,d0
		move.w	d3,-(sp)
		bsr	show
		move.w	(sp)+,d3
		dbra	d3,.s
		bsr	home
		move.b	curvis(a4),CURSOR(a3)
.r:		rts

show:				; one received byte D0.B. Changes d0-d7/a0-a1
		cmp.b	#TTY,emul(a4)
		beq	textbyte		; (TTY: no sequences)
		move.b	state(a4),d1
		beq	textbyte
		cmp.b	#6,d1
		beq.s	.osc
		cmp.b	#27,d0
		bne.s	.ne
		move.b	#1,state(a4)
		rts
.ne:		cmp.b	#24,d0			; CAN and SUB give a sequence up
		beq.s	.off
		cmp.b	#26,d0
		beq.s	.off
		cmp.b	#32,d0			; other controls act in the middle of one
		bcs	textbyte
		cmp.b	#1,d1
		beq	escbyte
		cmp.b	#2,d1
		beq	csibyte
		cmp.b	#5,d1
		beq.s	.off			; ESC # x
		lea	gset0(a4),a0		; ESC ( x, ESC ) x
		cmp.b	#3,d1
		beq.s	.set
		addq.l	#1,a0
.set:		cmp.b	#'0',d0
		seq	(a0)
.off:		clr.b	state(a4)
		rts
.osc:		cmp.b	#7,d0			; to BEL, or ESC and one more
		beq.s	.off
		cmp.b	#27,d0
		bne.s	.r
		move.b	#5,state(a4)
.r:		rts

textbyte:
		cmp.b	#32,d0
		bcc	.print
		cmp.b	#13,d0
		bne.s	.n13
		bsr	creturn
		moveq	#13,d0
		bsr	stream
		tst.b	addlf(a4)
		bne	index
		rts
.n13:		cmp.b	#10,d0
		bne.s	.n10
.lf:		tst.b	addcr(a4)
		beq.s	.nocr
		bsr	creturn
.nocr:		bsr	index
		moveq	#10,d0
		bra	stream
.n10:		cmp.b	#8,d0
		bne.s	.n8
		tst.b	cx(a4)
		beq	.r
		subq.b	#1,cx(a4)
		clr.b	wrapped(a4)
		bra	home
.n8:		cmp.b	#9,d0
		bne.s	.n9
		moveq	#0,d0
		move.b	cx(a4),d0
		and.w	#$fff8,d0
		addq.w	#8,d0
		moveq	#0,d1
		move.b	cy(a4),d1
		bra	goto
.n9:		cmp.b	#TTY,emul(a4)		; TTY: the other controls do nothing
		beq	.r
		cmp.b	#27,d0
		bne.s	.n27
		move.b	#1,state(a4)
		rts
.n27:		tst.b	emul(a4)
		bne.s	.pc
		cmp.b	#11,d0			; VT100: VT and FF are line feeds, SO and SI
		beq.s	.lf			; pick G1 or G0, the rest do nothing
		cmp.b	#12,d0
		beq.s	.lf
		cmp.b	#14,d0
		bne.s	.n14
		st	shift(a4)
		rts
.n14:		cmp.b	#15,d0
		bne.s	.r
		clr.b	shift(a4)
		rts
.pc:		tst.b	d0			; PC ANSI: FF clears, NUL and BEL do nothing,
		beq.s	.r			; the rest are CP437's glyphs
		cmp.b	#7,d0
		beq.s	.r
		cmp.b	#12,d0
		beq	clearterm
		bra	put
.print:		move.b	emul(a4),d1
		beq.s	.vt
		cmp.b	#TTY,d1			; TTY: DEL does nothing
		bne	put
		cmp.b	#127,d0
		bne	put
		rts
.vt:		cmp.b	#127,d0
		beq.s	.r
		cmp.b	#$5f,d0			; the VT100's line drawing set
		bcs	put
		cmp.b	#$7f,d0
		bcc	put
		lea	gset0(a4),a0
		tst.b	shift(a4)
		beq.s	.g
		addq.l	#1,a0
.g:		tst.b	(a0)
		beq	put
		and.w	#$ff,d0
		lea	decgfx(pc),a0
		move.b	-$5f(a0,d0.w),d0
		bra	put
.r:		rts

decgfx:		dc.b	$20,$04,$b1,$20,$20,$20,$20,$f8,$f1,$20,$20,$d9,$bf,$da,$c0,$c5	; _ to n
		dc.b	$c4,$c4,$c4,$c4,$5f,$c3,$b4,$c1,$c2,$b3,$f3,$f2,$e3,$f7,$9c,$fa	; o to ~
		even

escbyte:
		clr.b	state(a4)
		cmp.b	#'[',d0
		bne.s	.n1
		lea	args(a4),a0
		moveq	#15,d1
.z:		clr.b	(a0)+
		dbra	d1,.z
		clr.b	nargs(a4)
		clr.b	private(a4)
		move.b	#2,state(a4)
		rts
.n1:		moveq	#6,d1
		cmp.b	#']',d0
		beq.s	.to
		moveq	#3,d1
		cmp.b	#'(',d0
		beq.s	.to
		moveq	#4,d1
		cmp.b	#')',d0
		beq.s	.to
		moveq	#5,d1
		cmp.b	#'#',d0
		beq.s	.to
		cmp.b	#'7',d0
		beq	savecur
		cmp.b	#'8',d0
		beq	restcur
		cmp.b	#'D',d0
		beq	index
		cmp.b	#'M',d0
		beq	rindex
		cmp.b	#'E',d0
		bne.s	.n3
		bsr	creturn
		bra	index
.n3:		cmp.b	#'c',d0
		bne.s	.r
		bsr	reset
		bra	clearterm
.to:		move.b	d1,state(a4)
.r:		rts

csibyte:
		cmp.b	#'0',d0
		bcs.s	.nd
		cmp.b	#'9',d0
		bhi.s	.nd
		moveq	#0,d1
		move.b	nargs(a4),d1
		lea	args(a4,d1.w),a0
		moveq	#0,d2
		move.b	(a0),d2
		mulu	#10,d2
		sub.b	#'0',d0
		and.w	#$ff,d0
		add.w	d0,d2
		cmp.w	#255,d2
		bls.s	.st
		move.w	#255,d2
.st:		move.b	d2,(a0)
		rts
.nd:		cmp.b	#';',d0
		bne.s	.ns
		cmp.b	#15,nargs(a4)
		bcc.s	.r
		addq.b	#1,nargs(a4)
.r:		rts
.ns:		cmp.b	#64,d0
		bcc.s	.final
		move.b	d0,private(a4)		; ? > = or an intermediate
		rts
.final:		cmp.b	#127,d0
		bcc.s	.r
		clr.b	state(a4)
		cmp.b	#'h',d0
		beq	c_set
		cmp.b	#'l',d0
		beq	c_reset
		tst.b	private(a4)
		bne.s	.r
		lea	csitab(pc),a0
.f:		tst.w	(a0)
		beq.s	.r
		cmp.b	1(a0),d0
		beq.s	.run
		addq.l	#4,a0
		bra.s	.f
.run:		move.w	2(a0),d1
		lea	base(pc),a0
		jmp	(a0,d1.w)

csitab:		dc.w	'A',c_up-base,'B',c_down-base,'C',c_right-base,'D',c_left-base
		dc.w	'E',c_next-base,'F',c_prev-base,'G',c_col-base,'d',c_row-base
		dc.w	'H',c_pos-base,'f',c_pos-base,'J',c_ed-base,'K',c_el-base
		dc.w	'@',c_ich-base,'P',c_dch-base,'X',c_ech-base,'L',c_il-base
		dc.w	'M',c_dl-base,'S',c_su-base,'T',c_sd-base,'m',c_sgr-base
		dc.w	'n',c_dsr-base,'c',c_da-base,'r',c_region-base,'s',savecur-base
		dc.w	'u',restcur-base
		dc.w	0

arg1:				; D2.W = the first argument, at least 1
		moveq	#0,d2
		move.b	args(a4),d2
		bne.s	.r
		moveq	#1,d2
.r:		rts
curxy:				; D0.W = cx, D1.W = cy
		moveq	#0,d0
		move.b	cx(a4),d0
		moveq	#0,d1
		move.b	cy(a4),d1
		rts

c_up:		bsr.s	arg1
		bsr.s	curxy
		moveq	#0,d3			; stops at the region's top, from inside it
		cmp.b	top(a4),d1
		bcs.s	.f
		move.b	top(a4),d3
.f:		sub.w	d2,d1
		cmp.w	d3,d1
		bge	goto
		move.w	d3,d1
		bra	goto
c_down:		bsr.s	arg1
		bsr.s	curxy
		moveq	#0,d3
		move.b	rows(a4),d3
		subq.w	#1,d3
		cmp.b	bot(a4),d1
		bhi.s	.f
		move.b	bot(a4),d3
.f:		add.w	d2,d1
		cmp.w	d3,d1
		ble	goto
		move.w	d3,d1
		bra	goto
c_right:	bsr	arg1
		bsr	curxy
		add.w	d2,d0
		bra	goto
c_left:		bsr	arg1
		bsr	curxy
		sub.w	d2,d0
		bra	goto
c_next:		bsr.s	c_down
		bra	creturn
c_prev:		bsr.s	c_up
		bra	creturn
c_col:		bsr	arg1
		bsr	curxy
		move.w	d2,d0
		subq.w	#1,d0
		bra	goto
c_row:		bsr	arg1
		bsr	curxy
		bra.s	torow
c_pos:		bsr	arg1
		moveq	#0,d0
		move.b	args+1(a4),d0
		beq.s	torow
		subq.w	#1,d0
torow:				; column D0, row D2 (from 1), counted from the region in
		move.w	d2,d1		; origin mode and kept inside it
		subq.w	#1,d1
		tst.b	origin(a4)
		beq	goto
		moveq	#0,d2
		move.b	top(a4),d2
		add.w	d2,d1
		moveq	#0,d2
		move.b	bot(a4),d2
		cmp.w	d2,d1
		ble	goto
		move.w	d2,d1
		bra	goto

c_ed:		cmp.b	#2,args(a4)
		bne.s	.n2
		moveq	#0,d2
		move.b	rows(a4),d2
		mulu	cols(a4),d2
		moveq	#0,d0
		bsr	blank
		tst.b	emul(a4)		; PC ANSI homes the cursor too
		bne	gohome
		rts
.n2:		cmp.b	#3,args(a4)
		bhi.s	.r
		bsr	curcell
		cmp.b	#1,args(a4)
		bne.s	.n1
		move.w	d0,d2			; to the cursor
		addq.w	#1,d2
		moveq	#0,d0
		bra	blank
.n1:		tst.b	args(a4)
		bne.s	.r
		moveq	#0,d2			; from the cursor
		move.b	rows(a4),d2
		mulu	cols(a4),d2
		sub.w	d0,d2
		bra	blank
.r:		rts

c_el:		moveq	#0,d0
		move.b	cy(a4),d0
		bsr	rowcell
		move.w	cols(a4),d2
		cmp.b	#2,args(a4)
		beq	blank
		moveq	#0,d1
		move.b	cx(a4),d1
		cmp.b	#1,args(a4)
		bne.s	.n1
		move.w	d1,d2
		addq.w	#1,d2
		bra	blank
.n1:		tst.b	args(a4)
		bne.s	.r
		add.w	d1,d0
		sub.w	d1,d2
		bra	blank
.r:		rts

rest:				; D2 = the argument, at most what's left of the line; D6 = that
		bsr	arg1		; rest; D0 = the cursor's cell
		bsr	curcell
		move.w	cols(a4),d6
		moveq	#0,d1
		move.b	cx(a4),d1
		sub.w	d1,d6
		cmp.w	d6,d2
		ble.s	.r
		move.w	d6,d2
.r:		clr.b	wrapped(a4)
		rts

c_ech:		bsr.s	rest
		bra	blank
c_ich:		bsr.s	rest
		move.w	d0,d7
		move.w	d2,-(sp)
		move.w	d0,d1
		add.w	d2,d0
		sub.w	d2,d6
		move.w	d6,d2
		bsr	copy
		move.w	(sp)+,d2
		move.w	d7,d0
		bra	blank
c_dch:		bsr.s	rest
		move.w	d0,d1
		add.w	d2,d1
		sub.w	d2,d6
		move.w	d2,-(sp)
		move.w	d0,d7
		add.w	d6,d7			; where the blanks start
		move.w	d6,d2
		bsr	copy
		move.w	(sp)+,d2
		move.w	d7,d0
		bra	blank

inregion:			; D5 = the argument, D6 = the cursor's row, D7 = the region's
		bsr	arg1		; bottom; carry if the cursor is outside the region
		move.w	d2,d5
		bsr	region
		move.b	cy(a4),d0
		cmp.b	d6,d0
		bcs.s	.r
		cmp.b	d0,d7
		bcs.s	.r
		moveq	#0,d6
		move.b	d0,d6
		and.b	#$fe,ccr
.r:		rts
c_il:		bsr.s	inregion
		bcs.s	.r
		bsr	scrolldown
		bra	creturn
.r:		rts
c_dl:		bsr.s	inregion
		bcs.s	.r
		bsr	scrollup
		bra	creturn
.r:		rts
c_su:		bsr	arg1
		move.w	d2,d5
		bsr	region
		bra	scrollup
c_sd:		bsr	arg1
		move.w	d2,d5
		bsr	region
		bra	scrolldown

c_region:	bsr	arg1			; ESC [ top ; bottom r
		moveq	#0,d3
		move.b	args+1(a4),d3
		bne.s	.b
		move.b	rows(a4),d3
.b:		cmp.b	rows(a4),d3
		bhi.s	.r
		cmp.w	d3,d2
		bcc.s	.r
		subq.b	#1,d2
		move.b	d2,top(a4)
		subq.b	#1,d3
		move.b	d3,bot(a4)
		bra	gohome
.r:		rts

c_set:		moveq	#-1,d7
		bra.s	modes
c_reset:	moveq	#0,d7
modes:		cmp.b	#'?',private(a4)
		beq.s	.go
		cmp.b	#'=',private(a4)
		bne.s	.r
.go:		moveq	#0,d6
		move.b	nargs(a4),d6
		lea	args(a4),a0
.l:		move.b	(a0)+,d0
		cmp.b	#1,d0
		bne.s	.n1
		move.b	d7,appcur(a4)
.n1:		cmp.b	#7,d0
		bne.s	.n7
		move.b	d7,wrap(a4)
		clr.b	wrapped(a4)
.n7:		cmp.b	#25,d0
		bne.s	.n25
		move.b	d7,d1
		and.b	#$80,d1
		move.b	d1,curvis(a4)
.n25:		cmp.b	#6,d0
		bne.s	.n6
		move.b	d7,origin(a4)
		move.l	a0,-(sp)
		bsr	gohome
		move.l	(sp)+,a0
.n6:		dbra	d6,.l
.r:		rts

c_sgr:		moveq	#0,d4
		move.b	nargs(a4),d4
		lea	args(a4),a0
.l:		moveq	#0,d0
		move.b	(a0)+,d0
		cmp.b	#38,d0			; the 256 colour forms aren't known: stop there
		beq	ink
		cmp.b	#48,d0
		beq	ink
		bsr	sgr1
		dbra	d4,.l
		bra	ink

sgr1:				; one SGR parameter D0.W. Keeps d4/a0
		tst.w	d0
		bne.s	.n0
		lea	fgi(a4),a1
		moveq	#bghi-fgi,d1
.z:		clr.b	(a1)+
		dbra	d1,.z
		move.b	#8,fgi(a4)
		rts
.n0:		lea	sgrtab(pc),a1
.f:		tst.b	(a1)
		beq.s	.col
		cmp.b	(a1),d0
		beq.s	.got
		addq.l	#3,a1
		bra.s	.f
.got:		moveq	#0,d1
		move.b	1(a1),d1
		move.b	2(a1),(a4,d1.w)
		cmp.b	#39,d0
		bne.s	.r
		clr.b	fghi(a4)
.r:		cmp.b	#49,d0
		bne.s	.r2
		clr.b	bghi(a4)
.r2:		rts
.col:		move.w	d0,d1
		sub.w	#30,d1
		cmp.w	#8,d1
		bcc.s	.nfg
		move.b	d1,fgi(a4)
		clr.b	fghi(a4)
		rts
.nfg:		sub.w	#10,d1
		cmp.w	#8,d1
		bcc.s	.nbg
		move.b	d1,bgi(a4)
		clr.b	bghi(a4)
		rts
.nbg:		sub.w	#50,d1			; 90-97
		cmp.w	#8,d1
		bcc.s	.nlf
		move.b	d1,fgi(a4)
		st	fghi(a4)
		rts
.nlf:		sub.w	#10,d1			; 100-107
		cmp.w	#8,d1
		bcc.s	.no
		move.b	d1,bgi(a4)
		st	bghi(a4)
.no:		rts

; parameter, variable, its value
sgrtab:		dc.b	1,bold,1, 2,bold,0, 22,bold,0, 5,blink,1, 6,blink,1, 25,blink,0
		dc.b	7,inverse,1, 27,inverse,0, 39,fgi,8, 49,bgi,0
		dc.b	0
		even

c_dsr:		cmp.b	#5,args(a4)
		bne.s	.n5
		bsr	csi
		moveq	#'0',d0
		bsr	send
		moveq	#'n',d0
		bra	send
.n5:		cmp.b	#6,args(a4)		; report the cursor: ESC [ row ; column R
		bne.s	.r
		bsr	csi
		moveq	#0,d0
		move.b	cy(a4),d0
		addq.w	#1,d0
		tst.b	origin(a4)
		beq.s	.no
		moveq	#0,d1
		move.b	top(a4),d1
		sub.w	d1,d0
.no:		bsr	sendnum
		moveq	#';',d0
		bsr	send
		moveq	#0,d0
		move.b	cx(a4),d0
		addq.w	#1,d0
		bsr	sendnum
		moveq	#'R',d0
		bra	send
.r:		rts
c_da:		tst.b	emul(a4)		; a VT100 says what it is
		bne.s	.r
		bsr	csi
		lea	s_da(pc),a0
		bra	sends
.r:		rts
s_da:		dc.b	"?1;2c",0
		even

; ---------------------------------------------------------------- the keyboard

typed:				; the key D0.B
		cmp.b	#1,d0
		beq	command
		cmp.b	#8,d0			; Backspace (and Left: one code)
		bne.s	.n8
		moveq	#127,d0
		tst.b	bsdel(a4)
		bne	send
		moveq	#8,d0
		bra	send
.n8:		moveq	#'A',d1			; up
		cmp.b	#9,d0
		beq.s	.arrow
		moveq	#'B',d1			; down
		cmp.b	#10,d0
		beq.s	.arrow
		moveq	#'C',d1			; right
		cmp.b	#11,d0
		beq.s	.arrow
		cmp.b	#21,d0			; the Tab key comes as Ctrl-U
		bne.s	.ntab
		moveq	#9,d0
		bra	send
.ntab:		cmp.b	#127,d0			; Delete
		bne.s	.ch
		tst.b	emul(a4)
		bne	send
		bsr	csi
		moveq	#'3',d0
		bsr	send
		moveq	#'~',d0
		bra	send
.arrow:		moveq	#27,d0
		bsr	send
		moveq	#'[',d0
		tst.b	appcur(a4)
		beq.s	.br
		moveq	#'O',d0
.br:		bsr	send
		move.b	d1,d0
		bra	send
.ch:		bsr	send
		tst.b	echo(a4)
		beq.s	.r
		bsr	show
		bsr	home
.r:		rts

command:			; the key after Ctrl-A
		bsr	upkey
cmd:		cmp.b	#1,d0		; (the key D0, as a capital)
		beq	send
		cmp.b	#'Z',d0
		beq	help
		cmp.b	#'O',d0
		beq	configure
		cmp.b	#'P',d0
		beq	params
		cmp.b	#'T',d0
		beq	termset
		cmp.b	#'C',d0
		beq	clearterm
		lea	echo(a4),a0
		cmp.b	#'E',d0
		beq	.tog
		lea	wrap(a4),a0
		cmp.b	#'W',d0
		beq	.tog
		lea	addlf(a4),a0
		cmp.b	#'A',d0
		beq	.tog
		lea	addcr(a4),a0
		cmp.b	#'U',d0
		beq	.tog
		cmp.b	#'F',d0
		bne.s	.nf
		bsr	select
		move.b	#3,SERCMD(a3)		; send a break
		rts
.nf:		cmp.b	#'H',d0
		beq	hangup
		cmp.b	#'L',d0
		beq	capture
		cmp.b	#'S',d0
		beq	sendfile
		cmp.b	#'R',d0
		beq	recvfile
		cmp.b	#'X',d0
		bne.s	.nx
		lea	s_exit(pc),a0
		bsr	sure
		bne.s	.r
		bsr	hangup
		st	done(a4)
		rts
.nx:		cmp.b	#'Q',d0
		bne.s	.r
		lea	s_quit(pc),a0
		bsr	sure
		bne.s	.r
		st	done(a4)
.r:		rts
.tog:		not.b	(a0)
		rts

s_exit:		dc.b	"Leave and hang up?",0
s_quit:		dc.b	"Quit without hanging up?",0
		even

hangup:				; drop DTR for half a second
		bsr	select
		move.b	#2,SERMODEM(a3)
		moveq	#0,d2			; milliseconds gone
		move.b	d0,CLOCKUPD(a3)
		move.b	CLOCKMS(a3),d1
.w:		move.b	d0,CLOCKUPD(a3)
		move.b	CLOCKMS(a3),d0
		cmp.b	d1,d0
		beq.s	.w
		move.b	d0,d3
		sub.b	d1,d0
		and.w	#$ff,d0
		add.w	d0,d2
		move.b	d3,d1
		cmp.w	#500,d2
		bcs.s	.w
		bsr	select
		move.b	#3,SERMODEM(a3)
		rts

; ---------------------------------------------------------------- the menus: boxes on page 1,
; over a copy of the terminal's page, which stays as it is

menu:				; the box, empty, over the terminal's screen
		bsr	overlay
		movem.l	d4-d7,-(sp)
		moveq	#5,d4
		moveq	#68,d5
		moveq	#BOXTOP,d6
		moveq	#20,d7
		bsr	box
		movem.l	(sp)+,d4-d7
		rts

back:				; to the terminal's page
		clr.b	DRAWPAGE(a3)
		clr.b	VIEWPAGE(a3)
		bsr	ink
		bsr	home
		move.b	curvis(a4),CURSOR(a3)
		rts

BOXTOP		equ	3		; the boxes' top row

at:				; column 10, row D0 of a menu (from the box's top - 1)
		addq.b	#BOXTOP-1,d0
		moveq	#10,d1
atx:		move.b	d1,CURSH(a3)	; column D1, row D0 of the screen
		move.b	d0,CURSV(a3)
		rts

lines:				; (row.b, string, 0) ... $ff from A0, each at column 10 (as at)
.l:		move.b	(a0)+,d0
		cmp.b	#$ff,d0
		beq.s	.r
		bsr.s	at
		bsr	puts
		bra.s	.l
.r:		rts

linesx:				; the same at column D1, rows of the screen
.l:		move.b	(a0)+,d0
		cmp.b	#$ff,d0
		beq.s	.r
		bsr.s	atx
		bsr	puts
		bra.s	.l
.r:		rts

HELPCOL		equ	$2d		; the help box: yellow on dark blue

overlay:			; page 1: a copy of the terminal's, shown
		clr.b	CURSOR(a3)
		moveq	#1,d0
		move.l	#VIDEO,d1
		move.l	#VIDEO+$40000,d2
		move.w	cols(a4),d3
		mulu	srows(a4),d3
		add.l	d3,d3
		bsr	dmago
		move.b	#1,DRAWPAGE(a3)
		move.b	#1,VIEWPAGE(a3)
		move.b	#HELPCOL,COLOR(a3)
		rts

box:				; a double line box, blank inside: column D4, D5 wide inside,
		movem.l	d0-d3/d6,-(sp)	; rows D6 (top) to D7 (bottom)
		move.w	#$c9cd,d2	; (the left corner or side, and the fill)
		move.b	#$bb,d3		; (the right)
		bsr.s	.row
.mid:		addq.b	#1,d6
		cmp.b	d7,d6
		bcc.s	.bot
		move.w	#$ba20,d2
		move.b	#$ba,d3
		bsr.s	.row
		bra.s	.mid
.bot:		move.w	#$c8cd,d2
		move.b	#$bc,d3
		bsr.s	.row
		movem.l	(sp)+,d0-d3/d6
		rts
.row:		move.b	d4,CURSH(a3)
		move.b	d6,CURSV(a3)
		move.w	d2,d0
		lsr.w	#8,d0
		bsr	emit
		move.w	d5,d1
		subq.w	#1,d1
.f:		move.b	d2,d0
		bsr	emit
		dbra	d1,.f
		move.b	d3,d0
		bra	emit

sure:				; ask the question at A0; Z if the answer is Y
		move.l	a0,-(sp)
		bsr	menu
		moveq	#2,d0
		bsr	at
		move.l	(sp)+,a0
		bsr	puts
		lea	s_yn(pc),a0
		bsr	puts
		bsr	upkey
		move.b	d0,d7
		bsr	back
		cmp.b	#'Y',d7
		rts
s_yn:		dc.b	"  (y/n)",0
		even

say:				; show the string at A0 and wait for a key
		move.l	a0,-(sp)
		bsr	menu
		moveq	#2,d0
		bsr	at
		move.l	(sp)+,a0
		bsr	puts
		moveq	#4,d0
		bsr	at
		lea	s_any(pc),a0
		bsr	puts
		bsr	getkey
		bra	back
s_any:		dc.b	"Press a key.",0
		even

help:				; in a box over the terminal's screen. As minicom's, a command's
		bsr	menu		; letter goes on to it
		lea	t_help(pc),a0
		moveq	#8,d1
		bsr	linesx
		moveq	#16,d0
		moveq	#8,d1
		bsr	atx
		bsr	showport
		lea	s_2sp(pc),a0
		bsr	puts
		bsr	showbaud
		lea	s_2sp(pc),a0
		bsr	puts
		bsr	showfmt
		moveq	#17,d0
		moveq	#8,d1
		bsr	atx
		bsr	showemul
		lea	s_cap(pc),a0
		bsr	puts
		move.b	capturing(a4),d0
		bsr	onoff
		moveq	#19,d0
		moveq	#8,d1
		bsr	atx
		lea	s_hkey(pc),a0
		bsr	puts
		bsr	upkey
		move.b	d0,-(sp)
		bsr	back
		move.b	(sp)+,d0
		cmp.b	#'A',d0
		bcs.s	.r
		cmp.b	#'Z'+1,d0
		bcs	cmd
.r:		rts

showemul:			; "VT100", "PC ANSI" or "TTY"
		lea	s_vt(pc),a0
		move.b	emul(a4),d0
		beq	puts
		lea	s_pc(pc),a0
		subq.b	#1,d0
		beq	puts
		lea	s_tty(pc),a0
		bra	puts

onoff:		lea	s_on(pc),a0
		tst.b	d0
		bne	puts
		lea	s_off(pc),a0
		bra	puts
s_on:		dc.b	"on",0
s_off:		dc.b	"off",0
s_vt:		dc.b	"VT100",0
s_pc:		dc.b	"PC ANSI",0
s_tty:		dc.b	"TTY",0
s_cap:		dc.b	"    capture ",0
s_hkey:		dc.b	"A command's letter, or any other key to leave.",0

t_help:		dc.b	4,"IML terminal - commands follow Ctrl-A (as minicom's)",0
		dc.b	6,"Z  this help                     O  port and flow control",0
		dc.b	7,"P  speed and parity              T  terminal settings",0
		dc.b	8,"C  clear the screen              E  local echo on/off",0
		dc.b	9,"W  line wrap on/off              F  send a break",0
		dc.b	10,"A  add a line feed on/off        U  add a carriage return on/off",0
		dc.b	11,"S  send files                    R  receive files",0
		dc.b	12,"H  hang up (drop DTR)            X  exit (hangs up)",0
		dc.b	13,"Q  quit (line left as it is)     L  capture to a file on/off",0
		dc.b	14,"Ctrl-A Ctrl-A sends a Ctrl-A",0
		dc.b	$ff
		even

; Ctrl-A T: the terminal's settings
termset:
.again:		bsr	menu
		lea	t_term(pc),a0
		bsr	lines
		moveq	#4,d0
		bsr	at
		lea	s_ta(pc),a0
		bsr	puts
		bsr	showemul
		moveq	#5,d0
		bsr	at
		lea	s_tb(pc),a0
		bsr	puts
		lea	s_del(pc),a0
		tst.b	bsdel(a4)
		bne.s	.d
		lea	s_bs(pc),a0
.d:		bsr	puts
		moveq	#6,d0
		bsr	at
		lea	s_tc(pc),a0
		bsr	puts
		moveq	#0,d0
		move.b	rows(a4),d0
		bsr	prnum
		moveq	#7,d0
		bsr	at
		lea	s_td(pc),a0
		bsr	puts
		move.b	wrap(a4),d0
		bsr	onoff
		moveq	#8,d0
		bsr	at
		lea	s_te(pc),a0
		bsr	puts
		move.b	echo(a4),d0
		bsr	onoff
		moveq	#9,d0
		bsr	at
		lea	s_tf(pc),a0
		bsr	puts
		move.b	addlf(a4),d0
		bsr	onoff
		moveq	#10,d0
		bsr	at
		lea	s_tg(pc),a0
		bsr	puts
		move.b	addcr(a4),d0
		bsr	onoff
		bsr	upkey
		cmp.b	#13,d0
		beq	back
		cmp.b	#27,d0
		beq	back
		cmp.b	#'A',d0
		bne.s	.na
		addq.b	#1,emul(a4)		; VT100, PC ANSI, TTY in turn
		cmp.b	#TTY+1,emul(a4)
		bcs.s	.e
		clr.b	emul(a4)
.e:		cmp.b	#PCANSI,emul(a4)	; Backspace as the other end expects it
		sne	bsdel(a4)
		bra.s	.screen
.na:		bra.s	.nc
.screen:	clr.b	DRAWPAGE(a3)		; the terminal's page, changed to suit
		bsr	retype
		move.b	#1,DRAWPAGE(a3)
		move.b	#15,COLOR(a3)
		bra	.again
.nc:		lea	bsdel(a4),a0
		cmp.b	#'B',d0
		beq.s	.tog
		lea	wrap(a4),a0
		cmp.b	#'D',d0
		beq.s	.tog
		lea	echo(a4),a0
		cmp.b	#'E',d0
		beq.s	.tog
		lea	addlf(a4),a0
		cmp.b	#'F',d0
		beq.s	.tog
		lea	addcr(a4),a0
		cmp.b	#'G',d0
		bne	.again
.tog:		not.b	(a0)
		bra	.again

prnum:				; D0.W (0-99) to the console
		and.l	#$ffff,d0
		divu	#10,d0
		add.b	#'0',d0
		bsr	emit
		swap	d0
		add.b	#'0',d0
		bra	emit

t_term:		dc.b	2,"Terminal settings",0
		dc.b	12,"Enter to leave.",0
		dc.b	$ff
s_ta:		dc.b	"A  Emulation                  ",0
s_tb:		dc.b	"B  Backspace sends            ",0
s_tc:		dc.b	"   Lines                      ",0
s_td:		dc.b	"D  Line wrap                  ",0
s_te:		dc.b	"E  Local echo                 ",0
s_tf:		dc.b	"F  Add a line feed            ",0
s_tg:		dc.b	"G  Add a carriage return      ",0
s_del:		dc.b	"DEL",0
s_bs:		dc.b	"BS",0
		even

showport:			; "Port n " and its device
		lea	s_port(pc),a0
		bsr	puts
		moveq	#'0',d0
		add.b	port(a4),d0
		bsr	emit
		moveq	#' ',d0
		bsr	emit
		bsr	select
		clr.b	devname(a4)
		move.b	#32,SERLEN(a3)
		clr.b	SERLEN+1(a3)
		lea	devname(a4),a0
		move.l	a0,d0
		move.b	d0,SERADDR(a3)
		lsr.l	#8,d0
		move.b	d0,SERADDR+1(a3)
		lsr.l	#8,d0
		move.b	d0,SERADDR+2(a3)
		clr.b	SERADDR+3(a3)
		move.b	#7,SERCMD(a3)		; the device's name
		lea	devname(a4),a0
		tst.b	(a0)
		bne	puts
		lea	s_nodev(pc),a0
		bra	puts
s_port:		dc.b	"Port ",0
s_nodev:	dc.b	"(no device)",0
		even

showbaud:
		moveq	#0,d1
		move.b	baud(a4),d1
		cmp.w	#19,d1
		bhi.s	.r
		lsl.w	#2,d1
		move.l	rates(pc,d1.w),d0
		lea	numbuf+7(a4),a0
		clr.b	(a0)
.l:		move.l	d0,d2			; D0 / 10: quotient in D0, digit in D1
		moveq	#0,d1
		moveq	#31,d3
.b:		add.l	d2,d2
		roxl.w	#1,d1
		add.l	d0,d0
		cmp.w	#10,d1
		bcs.s	.s
		sub.w	#10,d1
		addq.l	#1,d0
.s:		dbra	d3,.b
		add.b	#'0',d1
		move.b	d1,-(a0)
		tst.l	d0
		bne.s	.l
		bra	puts
.r:		rts
rates:		dc.l	50,75,110,134,150,200,300,600,1200,1800,2400,4800,9600,19200
		dc.l	38400,57600,115200,230400,460800,921600

showfmt:
		moveq	#'0',d0
		add.b	databits(a4),d0
		bsr	emit
		moveq	#0,d1
		move.b	parity(a4),d1
		move.b	s_par(pc,d1.w),d0
		bsr	emit
		moveq	#'0',d0
		add.b	stops(a4),d0
		bra	emit
s_par:		dc.b	"NOEE"

params:
.again:		bsr	menu
		lea	t_params(pc),a0
		bsr	lines
		moveq	#2,d0
		bsr	at
		lea	s_cur(pc),a0
		bsr	puts
		bsr	showbaud
		lea	s_2sp(pc),a0
		bsr	puts
		bsr	showfmt
		bsr	upkey
		cmp.b	#13,d0
		beq	back
		cmp.b	#27,d0
		beq	back
		move.b	baud(a4),d1
		cmp.b	#'A',d0
		bne.s	.na
		cmp.b	#19,d1
		bcc.s	.set
		addq.b	#1,baud(a4)
		bra.s	.set
.na:		cmp.b	#'B',d0
		bne.s	.nb
		tst.b	d1
		beq.s	.set
		subq.b	#1,baud(a4)
		bra.s	.set
.nb:		lea	ptab(pc),a0
.f:		move.b	(a0),d1
		beq.s	.set
		cmp.b	d0,d1
		beq.s	.got
		addq.l	#4,a0
		bra.s	.f
.got:		move.b	1(a0),d1		; the variable, its value
		and.w	#$ff,d1
		move.b	2(a0),(a4,d1.w)
		cmp.b	#'Q',d0
		beq.s	.n81
		cmp.b	#'R',d0
		bne.s	.set
		move.b	#2,parity(a4)
		move.b	#1,stops(a4)
		bra.s	.set
.n81:		clr.b	parity(a4)
		move.b	#1,stops(a4)
.set:		bsr	setup
		bra	.again

ptab:		dc.b	'C',baud,12,0, 'D',baud,14,0, 'E',baud,16,0
		dc.b	'L',parity,0,0, 'M',parity,2,0, 'N',parity,1,0
		dc.b	'S',databits,5,0, 'T',databits,6,0, 'U',databits,7,0, 'V',databits,8,0
		dc.b	'W',stops,1,0, 'X',stops,2,0
		dc.b	'Q',databits,8,0, 'R',databits,7,0
		dc.b	0
s_cur:		dc.b	"Comm parameters - Current: ",0
t_params:	dc.b	4,"Speed:    A next        B previous    C 9600",0
		dc.b	5,"          D 38400       E 115200",0
		dc.b	7,"Parity:   L None        M Even        N Odd",0
		dc.b	8,"Data:     S 5    T 6    U 7    V 8",0
		dc.b	9,"Stopbits: W 1    X 2",0
		dc.b	10,"Q 8-N-1   R 7-E-1",0
		dc.b	12,"Enter to leave.",0
		dc.b	$ff
		even

configure:
.again:		bsr	menu
		lea	t_conf(pc),a0
		bsr	lines
		moveq	#4,d0
		bsr	at
		lea	s_a(pc),a0
		bsr	puts
		bsr	showport
		moveq	#5,d0
		bsr	at
		lea	s_f(pc),a0
		bsr	puts
		moveq	#1,d1
		bsr	.yesno
		moveq	#6,d0
		bsr	at
		lea	s_g(pc),a0
		bsr	puts
		moveq	#2,d1
		bsr	.yesno
		bsr	upkey
		cmp.b	#13,d0
		beq	back
		cmp.b	#27,d0
		beq	back
		cmp.b	#'A',d0
		bne.s	.na
		addq.b	#1,port(a4)
		and.b	#3,port(a4)
		bsr	setport
		bsr	getsetup
		bra	.again
.na:		moveq	#1,d1
		cmp.b	#'F',d0
		beq.s	.flow
		moveq	#2,d1
		cmp.b	#'G',d0
		bne	.again
.flow:		cmp.b	flow(a4),d1
		bne.s	.on
		moveq	#0,d1
.on:		move.b	d1,flow(a4)
		bsr	setup
		bra	.again
.yesno:		lea	s_yes(pc),a0
		cmp.b	flow(a4),d1
		beq	puts
		lea	s_no(pc),a0
		bra	puts

t_conf:		dc.b	2,"Serial port setup",0
		dc.b	9,"Enter to leave.",0
		dc.b	$ff
s_a:		dc.b	"A  ",0
s_f:		dc.b	"F  Hardware flow control (RTS/CTS)   ",0
s_g:		dc.b	"G  Software flow control (XON/XOFF)  ",0
s_yes:		dc.b	"Yes",0
s_no:		dc.b	"No",0
		even

; ---------------------------------------------------------------- files (the MLI)

mli:				; call D6, parms. Z if no error
		lea	parms(a4),a6
		jsr	MLIVEC
		tst.b	d0
		rts

putptr:				; the 24 bit address D0 to (A0)+, low byte first
		move.b	d0,(a0)+
		lsr.l	#8,d0
		move.b	d0,(a0)+
		lsr.l	#8,d0
		move.b	d0,(a0)+
		rts

openfile:			; OPEN path with the I/O buffer D1; D0.B = ref_num, Z if done
		lea	path(a4),a1
openpath:			; (the counted path at A1)
		lea	parms(a4),a0
		move.b	#3,(a0)+
		move.l	a1,d0
		bsr.s	putptr
		move.l	d1,d0
		bsr.s	putptr
		clr.b	(a0)
		move.b	#$c8,d6
		bsr.s	mli
		bne.s	.r
		move.b	parms+7(a4),d0
		moveq	#0,d1
.r:		rts

closeref:			; CLOSE D0.B
		move.b	#1,parms(a4)
		move.b	d0,parms+1(a4)
		move.b	#$cc,d6
		bra.s	mli

rw:				; READ ($ca) or WRITE ($cb) D6: ref D0, count D1, buffer A1
		lea	parms(a4),a0
		move.b	#4,(a0)+
		move.b	d0,(a0)+
		move.l	a1,d0
		bsr.s	putptr
		move.b	d1,(a0)+
		lsr.w	#8,d1
		move.b	d1,(a0)+
		clr.b	(a0)+
		clr.b	(a0)
		bra.s	mli

askname:			; ask (A0) for a file name: path, counted. Z if none
		move.l	a0,-(sp)
		bsr	menu
		moveq	#2,d0
		bsr	at
		move.l	(sp)+,a0
		bsr	puts
		moveq	#4,d0		; (the name on the line below)
		bsr	at
getline:			; a line typed at the cursor into path (counted, 64 at most): Z if
		move.b	#$80,CURSOR(a3)	; it's empty
		lea	path+1(a4),a0
		moveq	#0,d3
.l:		bsr	getkey
		cmp.b	#13,d0
		beq.s	.done
		cmp.b	#27,d0
		bne.s	.ne
		moveq	#0,d3
		bra.s	.done
.ne:		cmp.b	#8,d0
		beq.s	.bs
		cmp.b	#127,d0
		beq.s	.bs
		cmp.b	#32,d0
		bls.s	.l
		cmp.w	#64,d3
		bcc.s	.l
		move.b	d0,(a0,d3.w)
		addq.w	#1,d3
		bsr	emit
		bra.s	.l
.bs:		tst.w	d3
		beq.s	.l
		subq.w	#1,d3
		subq.b	#1,CURSH(a3)
		moveq	#' ',d0
		bsr	emit
		subq.b	#1,CURSH(a3)
		bra.s	.l
.done:		clr.b	CURSOR(a3)
		move.b	d3,path(a4)
		rts

capclose:
		tst.b	capturing(a4)
		beq.s	.r
		clr.b	capturing(a4)
		move.b	capref(a4),d0
		bsr	closeref
.r:		rts

capture:			; Ctrl-A L: start or stop
		tst.b	capturing(a4)
		beq.s	.start
		bsr.s	capclose
		lea	s_closedc(pc),a0
		bra	say
.start:		lea	s_capq(pc),a0
		bsr	askname
		bne.s	capopen
		lea	s_capdef(pc),a0		; Enter: CAPTURE.TXT
		lea	path(a4),a1
.c:		move.b	(a0)+,(a1)+
		bne.s	.c
capopen:			; capture to path (a TXT file, made afresh)
		moveq	#4,d2
		bsr	makefile
		bne.s	.no
		move.l	#IOCAP,d1
		bsr	openfile
		bne.s	.no
		move.b	d0,capref(a4)
		st	capturing(a4)
		bra	back
.no:		lea	s_nomake(pc),a0
		bra	say

capwrite:			; D3.W bytes of inbuf to the capture file
		tst.b	capturing(a4)
		beq.s	.r
		move.b	capref(a4),d0
		move.w	d3,d1
		lea	inbuf(a4),a1
		move.b	#$cb,d6
		bsr	rw
		beq.s	.r
		bsr	capclose		; (the disk is full, say)
.r:		rts

s_closedc:	dc.b	"Capture closed.",0
s_capq:		dc.b	"Capture to which file? (Enter: CAPTURE.TXT) ",0
s_capdef:	dc.b	11,"CAPTURE.TXT",0
s_nomake:	dc.b	"That file can't be made.",0
s_noopen:	dc.b	"That file can't be opened.",0
		even

		include	"xfer68.s"
