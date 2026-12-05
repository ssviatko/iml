; mousedemo68.s - the mouse demonstration (docs/mouse.md) for the 68000. mousedemo816.a is
; the same for the 65816, routine for routine.
;
; Load it at $20000 and run it: ./bload -a 20000h mouse/mousedemo68.bin, then G 20000.
; Video mode 6. The mouse cursor follows the mouse; the top of the screen shows where the
; mouse is, the buttons held, the number of mouse events and the last button press.
; Dragging with a button held draws (left yellow, middle magenta, right cyan). 1-6 pick
; the ROM cursors, H hides and shows the cursor, C clears the drawing, Q quits.
;
; The mouse is tracked with interrupts: the system ROM's mouse handler takes each event
; and calls this program's callback, which only counts it and sets a flag. The main loop
; redraws the numbers (and draws) when the flag is set.

SYSVEC		equ	$1030		; the system ROM's calls (docs/mouse.md)
MOUSE_ON	equ	16
MOUSE_OFF	equ	17
MOUSE_SHOW	equ	18
MOUSE_HIDE	equ	19
MOUSE_SHAPE	equ	20
MOUSE_STATE	equ	22
MOUSE_LASTPRESS	equ	23
MOUSE_CALLBACK	equ	24

IO_KEYQ_SIZE	equ	$1bfc00
IO_KEYQ_WAITING	equ	$1bfc01
IO_KEYQ_DEQUEUE	equ	$1bfc02
IO_KEYQ_CLEAR	equ	$1bfc03
IO_CON_CLS	equ	$1bfc10
IO_CON_CHAROUT	equ	$1bfc12
IO_CON_CURSORH	equ	$1bfc14
IO_CON_CURSORV	equ	$1bfc15
IO_VIDMODE	equ	$1bfc20
IO_GR_BLIT	equ	$1bfc70
IO_GR_BLIT_MODE	equ	$1bfc71
IO_GR_BLIT_X1	equ	$1bfc72
IO_GR_BLIT_Y1	equ	$1bfc74
IO_GR_BLIT_X2	equ	$1bfc76
IO_GR_BLIT_Y2	equ	$1bfc78
IO_GR_BLIT_DX	equ	$1bfc7a
IO_GR_BLIT_DY	equ	$1bfc7c
IO_GR_SPRITES_ON equ	$1bfc7e
IO_GR_LAYER	equ	$1bfc84
IO_GR_BLIT_COLOR equ	$1bfc8d
IO_GR_CHAR	equ	$1bfc8f
IO_GR_CHAR_SCALE equ	$1bfc9a
IO_GR_CHAR_BG	equ	$1bfc9b

TOPH		equ	62		; the information at the top; the drawing below
C_TOP		equ	$124		; colors
C_LINE		equ	$48c
C_PAPER		equ	$001
C_TITLE		equ	$fd0
C_TEXT		equ	$fff
C_INFO		equ	$8cf
C_HELP		equ	$999
C_ON		equ	$4f4
C_OFF		equ	$444

; a word to the soft switches, low byte first
	macro	IOW
	move.b	\1,\2
	ror.w	#8,\1
	move.b	\1,\2+1
	ror.w	#8,\1
	endm

	org	$20000

start:
	movem.l	d0-d7/a0-a6,-(sp)
	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	clr.b	IO_GR_SPRITES_ON	; (MOUSE_ON gives the cursor a sprite table)
	clr.b	IO_GR_LAYER
	clr.b	IO_GR_LAYER+1
	clr.b	IO_GR_LAYER+2
	clr.b	IO_GR_LAYER+3
	move.b	d0,IO_KEYQ_CLEAR
	clr.l	events
	clr.w	drawing
	bsr	drawscreen
	moveq	#MOUSE_CALLBACK,d0
	lea	callback(pc),a0
	jsr	SYSVEC
	moveq	#MOUSE_ON,d0
	jsr	SYSVEC
	bcs	nomouse
	st	dirty
.loop:
	tst.b	dirty
	beq.s	.key
	clr.b	dirty
	bsr	update
.key:
	tst.b	IO_KEYQ_SIZE
	beq.s	.loop
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#'Q',d0
	beq.s	.quit
	cmp.b	#27,d0
	beq.s	.quit
	cmp.b	#'C',d0
	bne.s	.h
	bsr	clearpaper
	bra.s	.loop
.h:
	cmp.b	#'H',d0
	bne.s	.n
	not.b	hidden
	moveq	#MOUSE_SHOW,d0
	tst.b	hidden
	beq.s	.sh
	moveq	#MOUSE_HIDE,d0
.sh:
	jsr	SYSVEC
	bra.s	.loop
.n:
	sub.b	#'1',d0
	cmp.b	#6,d0
	bhs.s	.loop
	ext.w	d0
	move.w	d0,d1
	moveq	#MOUSE_SHAPE,d0
	jsr	SYSVEC
	bra.s	.loop
.quit:
	moveq	#MOUSE_OFF,d0
	jsr	SYSVEC
	moveq	#MOUSE_CALLBACK,d0
	sub.l	a0,a0
	jsr	SYSVEC
	moveq	#MOUSE_SHOW,d0		; (the next program finds the cursor shown, an arrow)
	jsr	SYSVEC
	moveq	#MOUSE_SHAPE,d0
	moveq	#0,d1
	jsr	SYSVEC
exit:
	move.b	oldmode,IO_VIDMODE
	move.b	#' ',IO_CON_CHAROUT
	move.b	d0,IO_CON_CLS
	clr.b	IO_CON_CURSORH
	clr.b	IO_CON_CURSORV
	move.b	d0,IO_KEYQ_CLEAR
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; no system ROM, or no room for the mouse's handler: say so, wait for a key
nomouse:
	lea	s_nomouse(pc),a0
	move.w	#100,d1
	move.w	#$f44,d2
	moveq	#2,d3
	bsr	ctext
.w:
	tst.b	IO_KEYQ_SIZE
	beq.s	.w
	bra.s	exit

; the mouse callback, called by the system ROM's mouse handler at interrupt time for
; each event: D0 = the event, D1 = x, D2 = y, D3 = the button. Count it, tell the main
; loop
callback:
	addq.l	#1,events
	st	dirty
	rts

; the screen: the title and help at the top, the paper below
drawscreen:
	moveq	#0,d0
	moveq	#0,d1
	move.w	#480,d2
	moveq	#TOPH-2,d3
	move.w	#C_TOP,d4
	bsr	fillrect
	moveq	#TOPH-2,d1
	moveq	#2,d3
	move.w	#C_LINE,d4
	bsr	fillrect
	lea	s_title(pc),a0
	moveq	#3,d1
	move.w	#C_TITLE,d2
	moveq	#2,d3
	bsr	ctext
	lea	s_help(pc),a0
	moveq	#48,d1
	move.w	#C_HELP,d2
	moveq	#1,d3
	bsr	ctext
	bra	clearpaper

clearpaper:
	movem.l	d0-d4,-(sp)
	moveq	#0,d0
	moveq	#TOPH,d1
	move.w	#480,d2
	move.w	#272-TOPH,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

; the mouse moved or a button changed: draw (a button held, on the paper), then the
; numbers again
update:
	moveq	#MOUSE_STATE,d0
	jsr	SYSVEC
	move.w	d1,curx
	move.w	d2,cury
	move.w	d3,buttons
	; drawing: from where the last event was to here, while a button is held
	moveq	#0,d4
	btst	#0,d3
	beq.s	.b2
	move.w	#$fe2,d4		; left: yellow
.b2:
	btst	#1,d3
	beq.s	.b3
	move.w	#$f4e,d4		; middle: magenta
.b3:
	btst	#2,d3
	beq.s	.b4
	move.w	#$2ef,d4		; right: cyan
.b4:
	tst.w	d4
	beq.s	.nodraw
	tst.w	drawing
	beq.s	.first
	move.w	lastx,d0
	move.w	lasty,d1
	move.w	curx,d2
	move.w	cury,d3
	bsr	line
	bra.s	.drew
.first:
	move.w	curx,d0
	move.w	cury,d1
	bsr	dot
.drew:
	move.w	#1,drawing
	bra.s	.info
.nodraw:
	clr.w	drawing
.info:
	move.w	curx,lastx
	move.w	cury,lasty
	; the numbers
	moveq	#0,d0
	moveq	#20,d1
	move.w	#480,d2
	moveq	#24,d3
	move.w	#C_TOP,d4
	bsr	fillrect
	lea	strbuf,a0
	lea	s_x(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	curx,d0
	moveq	#3,d1
	bsr	putnum
	lea	s_y(pc),a1
	bsr	strcpy
	move.w	cury,d0
	moveq	#3,d1
	bsr	putnum
	lea	s_events(pc),a1
	bsr	strcpy
	move.l	events,d0
	moveq	#6,d1
	bsr	putnum
	lea	s_buttons(pc),a1
	bsr	strcpy
	lea	strbuf,a0
	moveq	#24,d0
	moveq	#22,d1
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	; the buttons, lit when held: L M R after the text
	move.w	#24+6*37,d0
	lea	s_lmr(pc),a0
	moveq	#0,d5
.lmr:
	move.w	#C_OFF,d2
	btst	d5,buttons+1
	beq.s	.off
	move.w	#C_ON,d2
.off:
	move.b	(a0)+,ch
	move.l	a0,-(sp)
	lea	ch,a0
	bsr	drawtext
	move.l	(sp)+,a0
	add.w	#12,d0
	addq.w	#1,d5
	cmp.w	#3,d5
	blo.s	.lmr
	; the last press
	moveq	#MOUSE_LASTPRESS,d0
	jsr	SYSVEC
	lea	strbuf,a0
	tst.w	d3
	bne.s	.got
	lea	s_nopress(pc),a1
	bsr	strcpy
	bra.s	.show
.got:
	movem.w	d1-d2,-(sp)
	lea	s_last(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	d3,d0
	moveq	#1,d1
	bsr	putnum
	lea	s_at(pc),a1
	bsr	strcpy
	movem.w	(sp)+,d1-d2
	move.w	d1,d0
	moveq	#3,d1
	bsr	putnum
	move.b	#',',(a0)+
	move.w	d2,d0
	bsr	putnum
.show:
	lea	strbuf,a0
	moveq	#24,d0
	moveq	#34,d1
	move.w	#C_INFO,d2
	moveq	#1,d3
	bra	drawtext

; a line from D0, D1 to D2, D3 in color D4 (Bresenham), with 3 x 3 dots
line:
	movem.l	d0-d7,-(sp)
	move.w	d2,d5
	sub.w	d0,d5			; dx
	moveq	#1,d6			; sx
	tst.w	d5
	bpl.s	.x
	neg.w	d5
	moveq	#-1,d6
.x:
	move.w	d3,d7
	sub.w	d1,d7			; dy
	swap	d6
	move.w	#1,d6			; sy (in the low word, sx in the high)
	tst.w	d7
	bpl.s	.y
	neg.w	d7
	move.w	#-1,d6
.y:
	neg.w	d7			; -dy
	move.w	d5,d2			; err = dx - dy
	add.w	d7,d2
	movem.w	d2-d3,-(sp)		; (the end: D3; D2 is err)
.l:
	bsr	dot
	movem.w	(sp),d2-d3		; err, end y
	cmp.w	14(sp),d0		; (the end x: the saved D2 low word)
	bne.s	.go
	cmp.w	d3,d1
	beq.s	.done
.go:
	move.w	d2,d3
	add.w	d3,d3			; e2 = 2 err
	cmp.w	d7,d3
	ble.s	.ny			; e2 > -dy: step x
	add.w	d7,d2
	swap	d6
	add.w	d6,d0
	swap	d6
.ny:
	cmp.w	d5,d3
	bge.s	.nx			; e2 < dx: step y
	add.w	d5,d2
	add.w	d6,d1
.nx:
	move.w	d2,(sp)
	bra.s	.l
.done:
	addq.l	#4,sp
	movem.l	(sp)+,d0-d7
	rts

; a 3 x 3 dot at D0, D1 in color D4, on the paper only
dot:
	movem.l	d0-d4,-(sp)
	cmp.w	#TOPH+1,d1
	blt.s	.r
	subq.w	#1,d0
	subq.w	#1,d1
	moveq	#3,d2
	moveq	#3,d3
	bsr	fillrect
.r:
	movem.l	(sp)+,d0-d4
	rts

; fill D2 x D3 pixels at D0, D1 with color D4 (the blitter)
fillrect:
	movem.l	d0-d4,-(sp)
	move.b	#5,IO_GR_BLIT_MODE
	IOW	d4,IO_GR_BLIT_COLOR
	IOW	d0,IO_GR_BLIT_X1
	IOW	d1,IO_GR_BLIT_Y1
	add.w	d2,d0
	subq.w	#1,d0
	IOW	d0,IO_GR_BLIT_X2
	add.w	d3,d1
	subq.w	#1,d1
	IOW	d1,IO_GR_BLIT_Y2
	move.b	#0,IO_GR_BLIT
	movem.l	(sp)+,d0-d4
	rts

; text A0 (ending with 0) at D0, D1, color D2, D3 times the size of the font (the
; character plotter, no background)
drawtext:
	movem.l	d0-d3/a0,-(sp)
	IOW	d0,IO_GR_BLIT_DX
	IOW	d1,IO_GR_BLIT_DY
	IOW	d2,IO_GR_BLIT_COLOR
	move.b	d3,IO_GR_CHAR_SCALE
	move.w	#$8000,d0
	IOW	d0,IO_GR_CHAR_BG
.ch:
	move.b	(a0)+,d0
	beq.s	.done
	move.b	d0,IO_GR_CHAR
	bra.s	.ch
.done:
	movem.l	(sp)+,d0-d3/a0
	rts

; text A0 centered across the screen at row D1, color D2, size D3
ctext:
	movem.l	d0/d4/a1,-(sp)
	move.l	a0,a1
	moveq	#0,d4
.l:
	tst.b	(a1)+
	beq.s	.e
	addq.w	#1,d4
	bra.s	.l
.e:
	mulu	#3,d4			; half its width: length x 6 x size / 2
	mulu	d3,d4
	move.w	#240,d0
	sub.w	d4,d0
	bsr	drawtext
	movem.l	(sp)+,d0/d4/a1
	rts

; copy the string at A1 to A0 (without its 0); A0 moves past it
strcpy:
	move.b	(a1)+,(a0)
	beq.s	.r
	addq.l	#1,a0
	bra.s	strcpy
.r:
	rts

; D0.L as D1 decimal digits at A0 (then a 0); A0 moves past the digits
putnum:
	movem.l	d0-d3/a1,-(sp)
	lea	pow10,a1
	moveq	#6,d2
	sub.w	d1,d2
	lsl.w	#2,d2
	adda.w	d2,a1
	subq.w	#1,d1
.d:
	move.l	(a1)+,d2
	moveq	#'0',d3
.s:
	cmp.l	d2,d0
	blo.s	.w
	sub.l	d2,d0
	addq.b	#1,d3
	bra.s	.s
.w:
	move.b	d3,(a0)+
	dbra	d1,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d3/a1
	rts

; D0.B in upper case
upper:
	cmp.b	#'a',d0
	blo.s	.r
	cmp.b	#'z',d0
	bhi.s	.r
	sub.b	#32,d0
.r:
	rts

pow10:		dc.l	100000,10000,1000,100,10,1
s_title:	dc.b	"IML MOUSE DEMO",0
s_help:		dc.b	"DRAG TO DRAW  1-6 CURSOR  H HIDE  C CLEAR  Q QUIT",0
s_nomouse:	dc.b	"NO MOUSE SUPPORT IN ROM",0
s_x:		dc.b	"X ",0
s_y:		dc.b	"  Y ",0
s_events:	dc.b	"  EVENTS ",0
s_buttons:	dc.b	"  BUTTONS",0
s_lmr:		dc.b	"LMR"
s_nopress:	dc.b	"NO BUTTON PRESSED YET",0
s_last:		dc.b	"LAST PRESS: BUTTON ",0
s_at:		dc.b	" AT ",0
	even

; ---- variables
events:		dc.l	0		; mouse events so far (the callback counts them)
dirty:		dc.b	0		; nonzero: an event since the numbers were drawn
hidden:		dc.b	0		; nonzero: H hid the cursor
oldmode:	dc.b	0
	even
curx:		dc.w	0		; where the mouse is
cury:		dc.w	0
buttons:	dc.w	0		; the buttons held
lastx:		dc.w	0		; where it was at the last update
lasty:		dc.w	0
drawing:	dc.w	0		; nonzero: a button was held at the last update
ch:		dc.b	0,0		; one character to draw
strbuf:		ds.b	64
