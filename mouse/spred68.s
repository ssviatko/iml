; spred68.s - the sprite editor (docs/sprite-editor.md) for the 68000. spred816.a is the
; same for the 65816, routine for routine.
;
; Load it at $20000 and run it: ./bload -a 20000h mouse/spred68.bin, then G 20000.
; Video mode 6, driven by the mouse (docs/mouse.md). It edits a table of up to 64 sprites,
; 8 x 8, 16 x 16 or 32 x 32: a zoomed grid to paint in, a palette of all 4096 colors, paint tools,
; and loading and saving sprites and whole sprite tables on a ProDOS volume, from the ROM's
; mouse cursors and from any sprite table in memory.
;
; The mouse: the system ROM's mouse handler calls this program's callback for every event,
; at interrupt time. The callback puts the event in a ring; the main loop takes them out
; in order and acts on them.
;
; Memory:
;   $020000-  the program
;   $030000-  the sprite table the screen shows: the preview, then the mouse cursor
;   $040000-  the sprites being edited: 64 slots of 2052 bytes (SLOTS), to $0600FF
;   $060800-  the undo copy of a slot; $061000- the MLI's I/O buffer; $061400- the fill
;             stack (8K)
;   $064000-  the tile map: a byte a cell, row by row, up to 128 x 128 (MAPBUF, to $067FFF)
;   $070000-  files are read and written here (FBUF), in pieces of 32K, up to $09FFFF
;
; A slot: +0 the size (8, 16 or 32), +1 0, +2 the see-through color (little endian), +4 the
; pixels (size x size words, $0RGB little endian, row by row: a sprite's +14 on)

SYSVEC		equ	$1030		; the system ROM's calls (docs/mouse.md)
MLI		equ	$1010		; the MLI (docs/mli-asm.md)
MOUSE_ON	equ	16
MOUSE_OFF	equ	17
MOUSE_SHOW	equ	18
MOUSE_SHAPE	equ	20
MOUSE_STATE	equ	22
MOUSE_CALLBACK	equ	24
MOUSE_SPRITE	equ	25
MOUSE_CURSORS	equ	26
SHAPE_ARROW	equ	0
SHAPE_CROSS	equ	2

IO_KEYQ_SIZE	equ	$dffc00
IO_KEYQ_WAITING	equ	$dffc01
IO_KEYQ_DEQUEUE	equ	$dffc02
IO_KEYQ_CLEAR	equ	$dffc03
IO_CON_CLS	equ	$dffc10
IO_CON_CHAROUT	equ	$dffc12
IO_CON_CURSORH	equ	$dffc14
IO_CON_CURSORV	equ	$dffc15
IO_VIDMODE	equ	$dffc20
IO_GR_BLIT	equ	$dffc70
IO_GR_BLIT_MODE	equ	$dffc71
IO_GR_BLIT_X1	equ	$dffc72
IO_GR_BLIT_Y1	equ	$dffc74
IO_GR_BLIT_X2	equ	$dffc76
IO_GR_BLIT_Y2	equ	$dffc78
IO_GR_BLIT_DX	equ	$dffc7a
IO_GR_BLIT_DY	equ	$dffc7c
IO_GR_SPRITES_ON equ	$dffc7e
IO_GR_SPRITE_TABLE equ	$dffc80
IO_GR_LAYER	equ	$dffc84
IO_GR_BLIT_SRC	equ	$dffc88
IO_GR_BLIT_STRIDE equ	$dffc8b
IO_GR_BLIT_COLOR equ	$dffc8d
IO_GR_CHAR	equ	$dffc8f
IO_GR_CHAR_SCALE equ	$dffc9a
IO_GR_CHAR_BG	equ	$dffc9b

SPRTAB		equ	$30000		; the screen's sprite table
SLOTS		equ	$40000		; the sprites being edited
SLOTSIZE	equ	4+32*32*2	; (room for the biggest, 32 x 32)
NSLOTS		equ	64
UNDOBUF		equ	$60800
IOBUF		equ	$61000
FILLSTK		equ	$61400		; the flood fill's stack: 2 bytes a cell
FILLMAX		equ	8192
MAPBUF		equ	$64000		; the tile map
MAPMAX		equ	128		; its most cells across and down
FBUF		equ	$70000
FBUFEND		equ	$a0000		; (files are read up to here)
CHUNK		equ	$8000		; (and read and written this much at a time)
EDEND		equ	$9ffff		; the editor's memory: $20000 to here
MAXTAB		equ	2+NSLOTS*(14+32*32*2)	; the biggest table
CURSIZE		equ	4+16*16*2	; a ROM cursor record (MOUSE_CURSORS)
DEFKEY		equ	$0f0f		; a new sprite's see-through color

; the screen
GX		equ	8		; the grid: 240 x 240
GY		equ	8
GW		equ	240
PX		equ	264		; the palette: 64 x 64 squares of 2 x 2
PY		equ	8
SWX		equ	404		; the color and see-through color swatches
PVX		equ	436		; the middle of the preview
PVY		equ	116
BTNX		equ	264		; the buttons: 4 a row, 52 apart
BTNY		equ	140		; rows 15 apart
BTNW		equ	50
BTNH		equ	14
INFOY		equ	247		; the slot line
MAPTY		equ	248		; the map's line, under the grid
MSGY		equ	258		; the message line

C_BG		equ	$123
C_GRID		equ	$000
C_T1		equ	$333		; see-through pixels: a checkerboard
C_T2		equ	$555
C_BTN		equ	$346
C_BTNON		equ	$c83
C_TEXT		equ	$fff
C_DIM		equ	$9ab
C_MSG		equ	$fd6
C_FRAME		equ	$789

; the tools
T_PEN		equ	0
T_LINE		equ	1
T_RECT		equ	2
T_BOX		equ	3
T_FILL		equ	4
T_PICK		equ	5

; the event ring the callback fills: 64 events of 8 bytes (kind, button, x, y words)
RINGN		equ	64

; a word to the soft switches, low byte first
	macro	IOW
	move.b	\1,\2
	ror.w	#8,\1
	move.b	\1,\2+1
	ror.w	#8,\1
	endm

; an MLI call: the call number, the parameter table
	macro	MLICALL
	move.b	#\1,d6
	lea	\2,a6
	jsr	MLI
	endm

	org	$20000

start:
	movem.l	d0-d7/a0-a6,-(sp)
	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	clr.b	IO_GR_LAYER
	clr.b	IO_GR_LAYER+1
	clr.b	IO_GR_LAYER+2
	clr.b	IO_GR_LAYER+3
	move.b	d0,IO_KEYQ_CLEAR
	clr.w	rhead
	clr.w	rtail
	clr.w	cur
	move.w	#1,nslots
	move.w	#$fff,color
	clr.w	tool
	move.w	#-1,undoslot
	clr.w	stroke
	move.w	#-1,shape
	clr.b	quitreq
	clr.w	mapmode
	clr.w	mapw
	moveq	#0,d0
	moveq	#16,d1
	bsr	initslot
	; the sprite table: the preview, then the mouse cursor's sprite (MOUSE_SPRITE). The
	; sprites are on before MOUSE_ON, so it leaves the table to us
	lea	SPRTAB,a0
	move.b	#2,(a0)+
	clr.b	(a0)+
	moveq	#13,d0
.z:
	clr.b	(a0)+
	dbra	d0,.z
	move.b	#1,SPRTAB+2+2		; copy
	move.b	#$c0,SPRTAB+2+1		; shown, the pixels at the pointer
	moveq	#MOUSE_SPRITE,d0
	jsr	SYSVEC
	bcs	nomouse
	move.l	a0,d0
	lea	SPRTAB+2+8,a0
	bsr	stle32
	move.l	#SPRTAB,d0
	lea	IO_GR_SPRITE_TABLE,a0
	bsr	stle32
	move.b	#$80,IO_GR_SPRITES_ON
	bsr	loadslot
	bsr	setpreview
	bsr	drawall
	lea	s_hello(pc),a0
	bsr	message
	moveq	#MOUSE_CALLBACK,d0
	lea	callback(pc),a0
	jsr	SYSVEC
	moveq	#MOUSE_ON,d0
	jsr	SYSVEC
	bcs	nomouse
.loop:
	tst.b	quitreq
	bne.s	.quit
	bsr	getevent
	bcs.s	.key
	bsr	mouseevent
	bra.s	.loop
.key:
	tst.b	IO_KEYQ_SIZE
	beq.s	.loop
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	bsr	keycmd
	bra.s	.loop
.quit:
	moveq	#MOUSE_OFF,d0
	jsr	SYSVEC
	moveq	#MOUSE_CALLBACK,d0
	sub.l	a0,a0
	jsr	SYSVEC
	moveq	#MOUSE_SHAPE,d0
	moveq	#SHAPE_ARROW,d1
	jsr	SYSVEC
exit:
	clr.b	IO_GR_SPRITES_ON
	move.b	oldmode,IO_VIDMODE
	move.b	#' ',IO_CON_CHAROUT
	move.b	d0,IO_CON_CLS
	clr.b	IO_CON_CURSORH
	clr.b	IO_CON_CURSORV
	move.b	d0,IO_KEYQ_CLEAR
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; no system ROM: say so, wait for a key
nomouse:
	bsr	clearscreen
	lea	s_nomouse(pc),a0
	bsr	message
.w:
	tst.b	IO_KEYQ_SIZE
	beq.s	.w
	bra.s	exit

; ---- the mouse --------------------------------------------------------------------------

; the callback (interrupt time): D0 = the event, D1 = x, D2 = y, D3 = the button. Into
; the ring: a move right behind a move replaces it, and a press or release replaces the
; newest move if the ring is full, so a press or a release is never lost
callback:
	move.w	rhead,d4
	cmp.w	rtail,d4
	beq.s	.add			; (empty)
	move.w	d4,d5			; the newest event: D5 = its offset
	subq.w	#1,d5
	and.w	#RINGN-1,d5
	lsl.w	#3,d5
	lea	ring,a0
	cmp.w	#3,(a0,d5.w)
	bne.s	.add			; not a move
	cmp.w	#3,d0			; a move after a move: it takes its place (only the
	beq.s	.over			; latest place matters)
	move.w	d4,d6			; a button after a move: if there's no room, it takes
	addq.w	#1,d6			; the move's place (a press or a release is never lost)
	and.w	#RINGN-1,d6
	cmp.w	rtail,d6
	bne.s	.add
.over:
	adda.w	d5,a0
	bra.s	.store
.add:
	move.w	d4,d5
	addq.w	#1,d5
	and.w	#RINGN-1,d5
	cmp.w	rtail,d5
	beq.s	.full
	lea	ring,a0
	lsl.w	#3,d4
	adda.w	d4,a0
	bsr.s	.store
	move.w	d5,rhead
.full:
	rts
.store:
	move.w	d0,(a0)+
	move.w	d3,(a0)+
	move.w	d1,(a0)+
	move.w	d2,(a0)
	rts

; the next event from the ring: D0 = the event, D1 = x, D2 = y, D3 = the button, carry
; clear; carry set if there's none
getevent:
	move.w	rtail,d4
	cmp.w	rhead,d4
	beq.s	.none
	lea	ring,a0
	move.w	d4,d5
	lsl.w	#3,d5
	adda.w	d5,a0
	move.w	(a0)+,d0
	move.w	(a0)+,d3
	move.w	(a0)+,d1
	move.w	(a0),d2
	addq.w	#1,d4
	and.w	#RINGN-1,d4
	move.w	d4,rtail
	andi	#$fe,ccr
	rts
.none:
	ori	#1,ccr
	rts

; empty the ring (after a prompt: what the mouse did meanwhile is forgotten)
flushevents:
	move.w	rhead,rtail
	clr.w	stroke
	rts

; an event: D0 = the kind (1 press, 2 release, 3 move), D1 = x, D2 = y, D3 = the button
mouseevent:
	move.w	d1,mx
	move.w	d2,my
	move.w	d3,mbtn
	tst.w	mapmode			; the cursor: a cross over the grid (or the map), else
	beq.s	.sg			; an arrow
	bsr	inmap
	bra.s	.cs
.sg:
	bsr	ingrid
.cs:
	scs	d4
	moveq	#SHAPE_ARROW,d1
	tst.b	d4
	bne.s	.a
	moveq	#SHAPE_CROSS,d1
.a:
	cmp.w	shape,d1
	beq.s	.k
	move.w	d1,shape
	move.l	d0,-(sp)
	moveq	#MOUSE_SHAPE,d0
	jsr	SYSVEC
	move.l	(sp)+,d0
.k:
	cmp.w	#1,d0
	beq	press
	cmp.w	#2,d0
	beq	release
	tst.w	mapmode
	bne	mapmove
	; a move: a pen stroke goes on
	tst.w	stroke
	beq.s	.r
	cmp.w	#T_PEN,tool
	bne.s	.r
	moveq	#MOUSE_STATE,d0		; a button still held? (if not, the stroke is over)
	jsr	SYSVEC
	tst.w	d3
	bne.s	.held
	clr.w	stroke
	rts
.held:
	bsr	ingrid
	bcs.s	.r
	move.w	lastc,d0		; from the last cell to this one
	move.w	lastr,d1
	move.w	d4,d2
	move.w	d5,d3
	move.w	d4,lastc
	move.w	d5,lastr
	move.w	strokec,d4
	bsr	cellline
.r:
	rts

; is the mouse (mx, my) over the grid? carry clear: D4 = the column, D5 = the row; carry
; set: no
ingrid:
	move.w	mx,d4
	sub.w	#GX,d4
	bmi.s	.no
	cmp.w	gridw,d4
	bhs.s	.no
	move.w	my,d5
	sub.w	#GY,d5
	bmi.s	.no
	cmp.w	gridw,d5
	bhs.s	.no
	and.l	#$ffff,d4
	divu	zoom,d4
	and.l	#$ffff,d5
	divu	zoom,d5
	andi	#$fe,ccr
	rts
.no:
	ori	#1,ccr
	rts

; a button pressed
press:
	cmp.w	#3,mbtn
	bhi	.r			; (the wheel)
	tst.w	mapmode
	beq.s	.sg
	bsr	inmap
	bcc	mappress
	bra.s	.pal
.sg:
	bsr	ingrid
	bcc	gridpress
.pal:
	; the palette: the left button picks the color
	move.w	mx,d0
	sub.w	#PX,d0
	bmi.s	.btn
	cmp.w	#128,d0
	bhs.s	.btn
	move.w	my,d1
	sub.w	#PY,d1
	bmi.s	.btn
	cmp.w	#128,d1
	bhs.s	.btn
	lsr.w	#1,d0
	lsr.w	#1,d1
	bsr	palcolor
	move.w	d2,color
	bra	drawswatches
.btn:
	; a button
	bsr	btntab
	moveq	#0,d6
.b:
	move.w	(a0),d0
	bmi.s	.r
	move.w	mx,d1
	sub.w	(a0),d1
	bmi.s	.n
	cmp.w	#BTNW,d1
	bhs.s	.n
	move.w	my,d1
	sub.w	2(a0),d1
	bmi.s	.n
	cmp.w	#BTNH,d1
	bhs.s	.n
	move.w	d6,d0
	bra	command
.n:
	addq.l	#8,a0
	addq.w	#1,d6
	bra.s	.b
.r:
	rts

; the palette square D0, D1 (0-63): D2 = its color. The palette is 4 x 4 blocks of 16 x 16:
; the block is red, the row in it green, the column blue
palcolor:
	move.w	d1,d2
	lsr.w	#4,d2			; red: block row x 4 + block column
	lsl.w	#2,d2
	move.w	d0,d3
	lsr.w	#4,d3
	add.w	d3,d2
	lsl.w	#4,d2
	move.w	d1,d3			; green
	and.w	#15,d3
	add.w	d3,d2
	lsl.w	#4,d2
	move.w	d0,d3			; blue
	and.w	#15,d3
	add.w	d3,d2
	rts

; a press on the grid at D4, D5
gridpress:
	move.w	color,d6		; left: the color; right: see-through; middle: pick
	cmp.w	#3,mbtn
	bne.s	.c
	move.w	slotkey,d6
.c:
	move.w	d6,strokec
	cmp.w	#2,mbtn
	beq.s	.pick
	cmp.w	#T_PICK,tool
	beq.s	.pick
	bsr	saveundo
	move.w	d4,lastc
	move.w	d5,lastr
	move.w	d4,anchc
	move.w	d5,anchr
	move.w	#1,stroke
	cmp.w	#T_PEN,tool
	bne.s	.f
	move.w	d4,d0
	move.w	d5,d1
	move.w	d6,d2
	bsr	plot
	bra	drawpreviewx
.f:
	cmp.w	#T_FILL,tool
	bne.s	.r
	clr.w	stroke
	move.w	d4,d0
	move.w	d5,d1
	move.w	d6,d2
	bsr	floodfill
	bra	drawgrid
.pick:
	move.w	d4,d0
	move.w	d5,d1
	bsr	getpix
	move.w	d2,color
	bra	drawswatches
.r:
	rts

; a button released: the end of a stroke; a line or a rectangle is drawn now
release:
	tst.w	stroke
	beq.s	.r
	clr.w	stroke
	tst.w	mapmode
	bne.s	.r			; (the map paints as it goes)
	move.w	tool,d0
	cmp.w	#T_PEN,d0
	beq.s	.r
	bsr	ingrid
	bcc.s	.in
	move.w	lastc,d4		; (released off the grid: where it last was)
	move.w	lastr,d5
.in:
	move.w	anchc,d0
	move.w	anchr,d1
	move.w	d4,d2
	move.w	d5,d3
	move.w	strokec,d4
	cmp.w	#T_LINE,tool
	bne.s	.rect
	bsr	cellline
	bra	drawgrid
.rect:
	bsr	cellrect
	bra	drawgrid
.r:
	rts

; ---- the commands ------------------------------------------------------------------------

; key D0 (upper case): its command
keycmd:
	lea	keys(pc),a0
	tst.w	mapmode
	beq.s	.k
	lea	mkeys(pc),a0
.k:
	moveq	#0,d6
.l:
	move.b	(a0)+,d1
	beq.s	.r
	cmp.b	d1,d0
	beq.s	.go
	addq.w	#1,d6
	bra.s	.l
.go:
	move.w	d6,d0
	bra	command
.r:
	cmp.b	#27,d0			; Escape: quit too
	bne.s	.n
	moveq	#23,d0
	tst.w	mapmode
	beq	command
	moveq	#M_QUIT,d0
	bra	command
.n:
	rts

; command D0 (a button's number)
command:
	tst.w	mapmode
	bne	mapcmd
	cmp.w	#6,d0
	bhs.s	.c
	move.w	d0,tool			; 0-5: a tool
	bra	drawbuttons
.c:
	sub.w	#6,d0
	add.w	d0,d0
	add.w	d0,d0
	lea	cmdtab(pc),a0
	move.l	(a0,d0.w),a0
	jmp	(a0)

cmdtab:
	dc.l	c_setkey,c_clear,c_fliph,c_flipv,c_size,c_undo
	dc.l	c_prev,c_next,c_add,c_del
	dc.l	c_loadtbl,c_savetbl,c_loadspr,c_savespr
	dc.l	c_rom,c_frommem,c_tomem,c_quit
	dc.l	c_map,c_copy

; the current color becomes the see-through color: the see-through pixels change with it
c_setkey:
	bsr	saveundo
	move.w	slotkey,d3
	move.w	color,d4
	bsr	slotaddr
	move.w	d4,d0
	move.b	d0,2(a0)
	lsr.w	#8,d0
	move.b	d0,3(a0)
	move.w	slotsize,d6
	mulu	d6,d6
	subq.w	#1,d6
	addq.l	#4,a0
.l:
	bsr	ldle
	cmp.w	d3,d0
	bne.s	.n
	move.w	d4,d0
	bsr	stle
.n:
	addq.l	#2,a0
	dbra	d6,.l
	bsr	loadslot
	bsr	setpreview
	bsr	drawswatches
	bra	drawgrid

c_clear:
	bsr	saveundo
	bsr	slotaddr
	move.w	slotkey,d0
	bsr	fillslot
	bra	drawgrid

; mirror left to right
c_fliph:
	bsr	saveundo
	bsr	slotaddr
	addq.l	#4,a0
	move.w	slotsize,d5
	move.w	d5,d6
	add.w	d6,d6			; bytes a row
	subq.w	#1,d5			; rows - 1
.row:
	move.l	a0,a1
	lea	-2(a0,d6.w),a2
	move.w	slotsize,d4
	lsr.w	#1,d4
	subq.w	#1,d4
.sw:
	move.w	(a1),d0
	move.w	(a2),(a1)+
	move.w	d0,(a2)
	subq.l	#2,a2
	dbra	d4,.sw
	adda.w	d6,a0
	dbra	d5,.row
	bra	drawgrid

; mirror top to bottom
c_flipv:
	bsr	saveundo
	bsr	slotaddr
	addq.l	#4,a0
	move.w	slotsize,d6
	add.w	d6,d6			; bytes a row
	move.w	slotsize,d0
	subq.w	#1,d0
	mulu	d6,d0
	lea	(a0,d0.l),a1		; the last row
	move.w	slotsize,d5
	lsr.w	#1,d5
	subq.w	#1,d5
.row:
	move.w	slotsize,d4
	subq.w	#1,d4
	move.l	a0,a2
	move.l	a1,a3
.sw:
	move.w	(a2),d0
	move.w	(a3),(a2)+
	move.w	d0,(a3)+
	dbra	d4,.sw
	adda.w	d6,a0
	suba.w	d6,a1
	dbra	d5,.row
	bra	drawgrid

; the next size: 8 to 16 to 32 to 8. Growing puts the sprite in the top left corner,
; see-through round it; shrinking keeps the top left corner (from the undo copy)
c_size:
	bsr	saveundo
	bsr	slotaddr
	move.w	slotsize,d0
	add.w	d0,d0			; the new size: double, or 8 after 32
	cmp.w	#32,d0
	bls.s	.ns
	moveq	#8,d0
.ns:
	move.b	d0,(a0)
	move.w	d0,d1			; D1: the new size
	move.w	slotkey,d0
	bsr	fillslot
	moveq	#0,d2			; D2: the old size
	move.b	UNDOBUF,d2
	move.w	d2,d5			; the part kept: the smaller, D5 x D5
	cmp.w	d1,d5
	bls.s	.k
	move.w	d1,d5
.k:
	lea	UNDOBUF+4,a1
	lea	4(a0),a2
	add.w	d2,d2			; (rows in bytes)
	add.w	d1,d1
	subq.w	#1,d5
	move.w	d5,d6
.row:
	move.w	d6,d4
	move.l	a1,a3
	move.l	a2,a4
.c:
	move.w	(a3)+,(a4)+
	dbra	d4,.c
	adda.w	d2,a1
	adda.w	d1,a2
	dbra	d5,.row
	bsr	loadslot
	bsr	setpreview
	bsr	drawinfo
	bra	drawgrid

; the slot and its undo copy change places
c_undo:
	move.w	undoslot,d0
	cmp.w	cur,d0
	bne	nothing
	bsr	slotaddr
	lea	UNDOBUF,a1
	move.w	#SLOTSIZE/2-1,d0
.l:
	move.w	(a0),d1
	move.w	(a1),(a0)+
	move.w	d1,(a1)+
	dbra	d0,.l
	bsr	loadslot
	bsr	setpreview
	bsr	drawswatches
	bsr	drawinfo
	bra	drawgrid

c_prev:
	move.w	cur,d0
	beq	nothing
	subq.w	#1,d0
	bra.s	goslot
c_next:
	move.w	cur,d0
	addq.w	#1,d0
	cmp.w	nslots,d0
	bhs	nothing
goslot:
	move.w	d0,cur
	bra	newslot

; a new sprite after this one, the same size
c_add:
	cmp.w	#NSLOTS,nslots
	bhs	full
	move.w	nslots,d0		; move the slots after this one up one
	subq.w	#1,d0
.mv:
	cmp.w	cur,d0
	beq.s	.mvd
	bsr	slotaddr0
	lea	SLOTSIZE(a0),a1
	move.w	#SLOTSIZE-1,d1
.cp:
	move.b	(a0)+,(a1)+
	dbra	d1,.cp
	subq.w	#1,d0
	bra.s	.mv
.mvd:
	addq.w	#1,nslots
	move.w	slotsize,d1
	addq.w	#1,cur
	move.w	cur,d0
	bsr	initslot
	bra	newslot

; this sprite goes (unless it's the only one)
c_del:
	cmp.w	#1,nslots
	bls	nothing
	move.w	cur,d0
.mv:
	addq.w	#1,d0
	cmp.w	nslots,d0
	bhs.s	.mvd
	bsr	slotaddr0
	lea	-SLOTSIZE(a0),a1
	move.w	#SLOTSIZE-1,d1
.cp:
	move.b	(a0)+,(a1)+
	dbra	d1,.cp
	bra.s	.mv
.mvd:
	subq.w	#1,nslots
	move.w	cur,d0
	cmp.w	nslots,d0
	blo.s	.ok
	subq.w	#1,cur
.ok:
	bra	newslot

; the whole table from a file
c_loadtbl:
	bsr	askname
	bcs	nothing
	bsr	readfile
	bcs	mlierror
	lea	FBUF,a0
	move.l	#FBUF,d7		; the next fields are offsets from the start
	moveq	#0,d6			; from slot 0
	moveq	#NSLOTS,d5
	moveq	#0,d4			; no pointers to pixels
	bsr	parsetab
	bcs	badtable
	move.w	d0,nslots
	clr.w	cur
	lea	s_loaded(pc),a0
	bsr	message
	bra	newslot

; the whole table to a file
c_savetbl:
	bsr	askname
	bcs	nothing
	lea	FBUF,a0
	moveq	#0,d7			; the next fields: offsets
	moveq	#0,d6
	move.w	nslots,d5
	bsr	buildtab
	bsr	writefile
	bcs	mlierror
	lea	s_saved(pc),a0
	bra	message

; a file's first sprite into this slot
c_loadspr:
	bsr	askname
	bcs	nothing
	bsr	readfile
	bcs	mlierror
	bsr	saveundo
	lea	FBUF,a0
	move.l	#FBUF,d7
	move.w	cur,d6
	moveq	#1,d5
	moveq	#0,d4
	bsr	parsetab
	bcs	badtable
	lea	s_loaded(pc),a0
	bsr	message
	bra	newslot

; this sprite to a file (a table of 1)
c_savespr:
	bsr	askname
	bcs	nothing
	lea	FBUF,a0
	moveq	#0,d7
	move.w	cur,d6
	moveq	#1,d5
	bsr	buildtab
	bsr	writefile
	bcs	mlierror
	lea	s_saved(pc),a0
	bra	message

; the ROM's mouse cursors (MOUSE_CURSORS): a table of cursor records
c_rom:
	moveq	#MOUSE_CURSORS,d0
	jsr	SYSVEC
	bcs	nothing
	moveq	#0,d5
	move.b	(a0),d5			; how many
	cmp.w	#NSLOTS,d5
	bls.s	.n
	moveq	#NSLOTS,d5
.n:
	move.w	d5,nslots
	addq.l	#2,a0
	moveq	#0,d0
.l:
	movem.l	d0/a0,-(sp)
	move.l	a0,a1
	bsr	slotaddr0
	move.b	#16,(a0)
	clr.b	1(a0)
	addq.l	#2,a1
	addq.l	#2,a0
	move.w	#16*16,d1		; the key and the 16 x 16 pixels
.cp:
	move.b	(a1)+,(a0)+
	move.b	(a1)+,(a0)+
	dbra	d1,.cp
	movem.l	(sp)+,d0/a0
	lea	CURSIZE(a0),a0		; the next record
	addq.w	#1,d0
	cmp.w	d5,d0
	blo.s	.l
	clr.w	cur
	lea	s_rom(pc),a0
	bsr	message
	bra	newslot

; a sprite table in memory (as the hardware reads it): its address
c_frommem:
	bsr	askaddr
	bcs	nothing
	cmp.l	#$20000,d0		; not in the editor's own memory ($20000-$9FFFF): the
	blo.s	.ok			; table would be overwritten
	cmp.l	#EDEND,d0
	bls	inuse
.ok:
	move.l	d0,a0
	moveq	#0,d7			; the next fields are addresses
	moveq	#0,d6
	moveq	#NSLOTS,d5
	moveq	#1,d4			; pointers to pixels are allowed
	bsr	parsetab
	bcs	badtable
	move.w	d0,nslots
	clr.w	cur
	lea	s_loaded(pc),a0
	bsr	message
	bra	newslot

; the table into memory, ready for the hardware (IO_GR_SPRITE_TABLE)
c_tomem:
	bsr	askaddr
	bcs	nothing
	move.l	d0,d7		; (the biggest table fits: RAM below the system buffers at
	cmp.l	#$de8000-MAXTAB,d0	; $DE8000, not over the editor at $20000-$9FFFF)
	bhi	inuse
	cmp.l	#EDEND,d0
	bhi.s	.ok
	cmp.l	#$20000-MAXTAB,d0
	bhi	inuse
.ok:
	move.l	d0,a0
	moveq	#0,d6
	move.w	nslots,d5
	bsr	buildtab
	lea	s_put(pc),a0
	bra	message

c_quit:
	lea	s_quit(pc),a0
	bsr	message
.w:
	tst.b	IO_KEYQ_SIZE
	beq.s	.w
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#'Y',d0
	bne.s	.no
	st	quitreq
	rts
.no:
	bsr	flushevents
	lea	s_empty(pc),a0
	bra	message

; this sprite to another (its number asked for, 1 to the number of sprites), or to a new
; one at the end (nothing typed). Copying over a sprite asks first; the copy takes this
; sprite's size, and U brings back the sprite it replaced. Then the copy is the current one
c_copy:
	lea	s_askcopy(pc),a0
	lea	copytxt,a1
	moveq	#2,d0
	moveq	#2,d1
	bsr	prompt
	bcs	nothing
	tst.b	copytxt
	beq	.new
	lea	copytxt,a0
	bsr	getdec
	bcs	.bad
	tst.b	(a0)
	bne	.bad
	tst.w	d0
	beq	.bad
	cmp.w	nslots,d0
	bhi	.bad
	subq.w	#1,d0
	cmp.w	cur,d0
	beq	.self
	move.w	d0,copyto		; where it goes
	lea	strbuf,a0		; "SPRITE n ALREADY EXISTS. REPLACE IT? (Y/N)"
	lea	s_sprite(pc),a1
	bsr	strcpy
	moveq	#1,d0
	add.w	copyto,d0
	bsr	putdec
	lea	s_replace(pc),a1
	bsr	strcpy
	lea	strbuf,a0
	bsr	message
.w:
	tst.b	IO_KEYQ_SIZE
	beq	.w
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	move.b	d0,-(sp)
	bsr	flushevents
	move.b	(sp)+,d0
	cmp.b	#'Y',d0
	bne	.no
	move.w	copyto,d0		; the sprite replaced: the undo copy
	bsr	slotaddr0
	lea	UNDOBUF,a1
	bsr	.cp
	clr.w	copyundo
	bra	.go
.new:
	cmp.w	#NSLOTS,nslots
	bhs	full
	move.w	nslots,copyto
	addq.w	#1,nslots
	move.w	#-1,copyundo		; (nothing replaced: no undo copy)
.go:
	move.w	cur,d0			; this slot to slot copyto
	bsr	slotaddr0
	move.l	a0,-(sp)
	move.w	copyto,d0
	bsr	slotaddr0
	move.l	a0,a1
	move.l	(sp)+,a0
	bsr	.cp
	move.w	copyto,cur
	bsr	newslot			; (it forgets the undo copy:
	tst.w	copyundo		; the replaced sprite's is kept)
	bne	.msg
	move.w	copyto,undoslot
.msg:
	lea	strbuf,a0		; "COPIED TO SPRITE n"
	lea	s_copied(pc),a1
	bsr	strcpy
	moveq	#1,d0
	add.w	copyto,d0
	bsr	putdec
	lea	strbuf,a0
	bra	message
.no:
	lea	s_empty(pc),a0
	bra	message
.bad:
	lea	s_nosuch(pc),a0
	bra	message
.self:
	lea	s_self(pc),a0
	bra	message
; a slot's bytes from A0 to A1
.cp:
	move.w	#SLOTSIZE-1,d0
.c:
	move.b	(a0)+,(a1)+
	dbra	d0,.c
	rts

nothing:
	rts
full:
	lea	s_full(pc),a0
	bra	message
inuse:
	lea	s_inuse(pc),a0
	bra	message
badtable:
	lea	s_bad(pc),a0
	bra	message

; an MLI error D0.B: "MLI ERROR $xx"
mlierror:
	lea	strbuf,a0
	lea	s_mlierr(pc),a1
	bsr	strcpy
	moveq	#2,d1
	bsr	puthex
	lea	strbuf,a0
	bra	message

; ---- the slots -------------------------------------------------------------------------

; slot D0: A0 = its address
slotaddr0:
	move.l	d0,-(sp)
	and.l	#$ffff,d0
	mulu	#SLOTSIZE,d0
	add.l	#SLOTS,d0
	move.l	d0,a0
	move.l	(sp)+,d0
	rts

; this slot: A0
slotaddr:
	move.l	d0,-(sp)
	move.w	cur,d0
	bsr.s	slotaddr0
	move.l	(sp)+,d0
	rts

; slot D0: a new sprite of size D1, all see-through
initslot:
	movem.l	d0/a0,-(sp)
	bsr	slotaddr0
	move.b	d1,(a0)
	clr.b	1(a0)
	move.w	#DEFKEY,d0
	move.b	d0,2(a0)
	lsr.w	#8,d0
	move.b	d0,3(a0)
	move.w	#DEFKEY,d0
	bsr	fillslot
	movem.l	(sp)+,d0/a0
	rts

; the slot at A0: all its pixels D0 (as many as the biggest has)
fillslot:
	movem.l	d1/a0,-(sp)
	addq.l	#4,a0
	move.w	#32*32-1,d1
.l:
	bsr	stle
	addq.l	#2,a0
	dbra	d1,.l
	movem.l	(sp)+,d1/a0
	rts

; this slot's size and see-through color: slotsize, slotkey, zoom (the grid's squares),
; gridw (its width)
loadslot:
	movem.l	d0/a0,-(sp)
	bsr	slotaddr
	moveq	#0,d0
	move.b	(a0),d0
	move.w	d0,slotsize
	addq.l	#2,a0
	bsr	ldle
	move.w	d0,slotkey
	move.w	#GW,d0
	divu	slotsize,d0
	move.w	d0,zoom
	mulu	slotsize,d0		; (the grid's width: 224 for 32 x 32)
	move.w	d0,gridw
	movem.l	(sp)+,d0/a0
	rts

; another slot is the current one: everything that shows it
newslot:
	move.w	#-1,undoslot
	bsr	loadslot
	bsr	setpreview
	bsr	drawswatches
	bsr	drawinfo
	bra	drawgrid

; the undo copy: this slot as it is
saveundo:
	movem.l	d0/a0-a1,-(sp)
	bsr	slotaddr
	lea	UNDOBUF,a1
	move.w	#SLOTSIZE-1,d0
.l:
	move.b	(a0)+,(a1)+
	dbra	d0,.l
	move.w	cur,undoslot
	movem.l	(sp)+,d0/a0-a1
	rts

; the pixel at D0, D1 of this slot: D2. Keeps the rest
getpix:
	movem.l	d0-d1/a0,-(sp)
	bsr	pixaddr
	move.b	1(a0),d2
	lsl.w	#8,d2
	move.b	(a0),d2
	movem.l	(sp)+,d0-d1/a0
	rts

; A0 = the address of pixel D0, D1 of this slot
pixaddr:
	bsr	slotaddr
	mulu	slotsize,d1
	add.w	d0,d1
	add.w	d1,d1
	lea	4(a0,d1.w),a0
	rts

; pixel D0, D1 of this slot = D2, and on the grid
plot:
	movem.l	d0-d1/a0,-(sp)
	bsr	pixaddr
	move.b	d2,(a0)
	ror.w	#8,d2
	move.b	d2,1(a0)
	ror.w	#8,d2
	movem.l	(sp)+,d0-d1/a0
	bra	drawcell

; a line of cells from D0, D1 to D2, D3 in color D4 (Bresenham)
cellline:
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
	movem.w	d2-d3,-(sp)		; err, the end's row
.l:
	movem.l	d2,-(sp)
	move.w	d4,d2
	bsr	plot
	movem.l	(sp)+,d2
	movem.w	(sp),d2-d3
	cmp.w	14(sp),d0		; (the end's column: the saved D2's low word)
	bne.s	.go
	cmp.w	d3,d1
	beq.s	.done
.go:
	move.w	d2,d3
	add.w	d3,d3			; e2 = 2 err
	cmp.w	d7,d3
	ble.s	.ny			; e2 > -dy: a step across
	add.w	d7,d2
	swap	d6
	add.w	d6,d0
	swap	d6
.ny:
	cmp.w	d5,d3
	bge.s	.nx			; e2 < dx: a step down
	add.w	d5,d2
	add.w	d6,d1
.nx:
	move.w	d2,(sp)
	bra.s	.l
.done:
	addq.l	#4,sp
	movem.l	(sp)+,d0-d7
	rts

; a rectangle of cells, corners D0, D1 and D2, D3, color D4: filled (T_BOX) or its
; outline (T_RECT)
cellrect:
	movem.l	d0-d7,-(sp)
	cmp.w	d0,d2			; D0 <= D2, D1 <= D3
	bge.s	.a
	exg	d0,d2
.a:
	cmp.w	d1,d3
	bge.s	.b
	exg	d1,d3
.b:
	move.w	d1,d6			; the row
.r:
	move.w	d0,d5			; the column
.c:
	cmp.w	#T_BOX,tool
	beq.s	.p
	cmp.w	d1,d6			; the outline: the first and last rows and columns
	beq.s	.p
	cmp.w	d3,d6
	beq.s	.p
	cmp.w	d0,d5
	beq.s	.p
	cmp.w	d2,d5
	bne.s	.n
.p:
	movem.l	d0-d2,-(sp)
	move.w	d5,d0
	move.w	d6,d1
	move.w	d4,d2
	bsr	pixaddr
	move.b	d2,(a0)
	lsr.w	#8,d2
	move.b	d2,1(a0)
	movem.l	(sp)+,d0-d2
.n:
	addq.w	#1,d5
	cmp.w	d2,d5
	ble.s	.c
	addq.w	#1,d6
	cmp.w	d3,d6
	ble.s	.r
	movem.l	(sp)+,d0-d7
	rts

; flood fill from D0, D1 with color D2: every cell joined to it (across and down) that
; has its color gets D2. A stack of cells (column + 256 x row) to visit
floodfill:
	movem.l	d0-d7/a0-a1,-(sp)
	move.w	d2,d4			; the new color
	bsr	getpix
	move.w	d2,d3			; the old one
	cmp.w	d3,d4
	beq.s	.done
	lea	FILLSTK,a1
	bsr.s	.push
.next:
	cmpa.l	#FILLSTK,a1
	beq.s	.done
	move.w	-(a1),d0
	moveq	#0,d1
	move.b	d0,d1			; the row
	lsr.w	#8,d0			; the column
	bsr	getpix
	cmp.w	d2,d3
	bne.s	.next
	movem.l	d0-d1/a0,-(sp)
	bsr	pixaddr
	move.b	d4,(a0)
	move.w	d4,d2
	lsr.w	#8,d2
	move.b	d2,1(a0)
	movem.l	(sp)+,d0-d1/a0
	subq.w	#1,d0
	bmi.s	.r
	bsr.s	.push
.r:
	addq.w	#2,d0
	cmp.w	slotsize,d0
	bhs.s	.u
	bsr.s	.push
.u:
	subq.w	#1,d0
	subq.w	#1,d1
	bmi.s	.d
	bsr.s	.push
.d:
	addq.w	#2,d1
	cmp.w	slotsize,d1
	bhs.s	.next
	bsr.s	.push
	bra.s	.next
.done:
	movem.l	(sp)+,d0-d7/a0-a1
	rts
.push:					; D0, D1 onto the stack, if there's room
	cmpa.l	#FILLSTK+FILLMAX,a1
	bhs.s	.pr
	move.w	d0,d2
	lsl.w	#8,d2
	move.b	d1,d2
	move.w	d2,(a1)+
.pr:
	rts

; ---- tables in memory and in files ---------------------------------------------------------

; a sprite table at A0 (a count, a pad, then the sprites) into the slots from D6, at most
; D5 sprites. A sprite's next field is an address (D7 = 0; but one below the table's
; start is an offset from it, as in a table file loaded into memory) or an offset from
; D7. D4 =
; nonzero: a sprite may have its pixels at a pointer (+1 bit 6). D0 = how many were
; taken (slot D6 on), carry clear; carry set: it isn't a table of 8 x 8, 16 x 16 and
; 32 x 32 sprites (nothing changed)
parsetab:
	movem.l	d1-d7/a0-a3,-(sp)
	move.l	a0,tbase
	moveq	#0,d0
	move.b	(a0),d0
	beq	.bad
	cmp.w	#64,d0
	bhi	.bad
	cmp.w	d5,d0
	bls.s	.n
	move.w	d5,d0
.n:
	move.w	d0,d5			; how many to take
	; check them all first
	move.l	a0,a2
	addq.l	#2,a2
	moveq	#0,d3
.chk:
	cmp.b	#8,(a2)
	beq.s	.s
	cmp.b	#16,(a2)
	beq.s	.s
	cmp.b	#32,(a2)
	bne	.bad
.s:
	btst	#6,1(a2)
	beq.s	.inl
	tst.w	d4
	beq	.bad
.inl:
	addq.w	#1,d3
	cmp.w	d5,d3
	bhs.s	.ok
	bsr	.next
	beq	.short			; (fewer sprites than it says)
	bra.s	.chk
.short:
	move.w	d3,d5
.ok:
	; then take them
	move.l	a0,a2
	addq.l	#2,a2
	moveq	#0,d3
.take:
	move.w	d6,d0
	add.w	d3,d0
	bsr	slotaddr0
	move.b	(a2),(a0)		; the size
	clr.b	1(a0)
	move.b	12(a2),2(a0)		; the see-through color
	move.b	13(a2),3(a0)
	lea	14(a2),a3		; the pixels: here, or at the pointer
	btst	#6,1(a2)
	beq.s	.cp
	moveq	#0,d0
	move.b	16(a2),d0
	swap	d0
	move.b	15(a2),d0
	lsl.w	#8,d0
	move.b	14(a2),d0
	move.l	d0,a3
.cp:
	addq.l	#4,a0
	moveq	#0,d1
	move.b	(a2),d1
	mulu	d1,d1
	add.w	d1,d1
	subq.w	#1,d1
.px:
	move.b	(a3)+,(a0)+
	dbra	d1,.px
	addq.w	#1,d3
	cmp.w	d5,d3
	bhs.s	.done
	bsr.s	.next
	bra.s	.take
.done:
	move.w	d5,d0
	movem.l	(sp)+,d1-d7/a0-a3
	andi	#$fe,ccr
	rts
.bad:
	movem.l	(sp)+,d1-d7/a0-a3
	ori	#1,ccr
	rts
.next:					; A2 = the next sprite (Z set: there's none)
	moveq	#0,d0
	move.b	10(a2),d0
	swap	d0
	move.b	9(a2),d0
	lsl.w	#8,d0
	move.b	8(a2),d0
	tst.l	d0
	beq.s	.nr
	add.l	d7,d0
	tst.l	d7			; a table in memory: a next field below the table's start
	bne.s	.ad			; is an offset (a table file loaded into memory), not an
	cmp.l	tbase,d0		; address
	bhs.s	.ad
	add.l	tbase,d0
.ad:
	move.l	d0,a2
	moveq	#1,d0			; (Z clear)
.nr:
	rts

; the slots from D6, D5 of them, as a sprite table at A0 (the pixels in each sprite,
; shown, copied, at 0, 0). Each next field is D7 + the next sprite's offset from the
; start (0 for the last). D0 = the table's length
buildtab:
	movem.l	d1-d7/a0-a3,-(sp)
	move.l	a0,a2			; the start
	move.b	d5,(a0)+
	clr.b	(a0)+
	moveq	#0,d3
.s:
	move.l	a0,a3			; this sprite
	move.w	d6,d0
	add.w	d3,d0
	bsr	slotaddr0
	move.l	a0,a1
	move.l	a3,a0
	move.b	(a1),(a0)+		; +0 the size
	move.b	#$80,(a0)+		; +1 shown
	move.b	#1,(a0)+		; +2 copy
	clr.b	(a0)+
	clr.l	(a0)+			; +4 x, +6 y
	clr.l	(a0)+			; +8 next (below)
	move.b	2(a1),(a0)+		; +12 the see-through color
	move.b	3(a1),(a0)+
	moveq	#0,d1			; +14 the pixels
	move.b	(a1),d1
	mulu	d1,d1
	add.w	d1,d1
	subq.w	#1,d1
	addq.l	#4,a1
.px:
	move.b	(a1)+,(a0)+
	dbra	d1,.px
	addq.w	#1,d3
	cmp.w	d5,d3
	bhs.s	.done
	move.l	a0,d0			; the next one's offset, + D7
	sub.l	a2,d0
	add.l	d7,d0
	movem.l	a0,-(sp)
	lea	8(a3),a0
	bsr	stle32
	movem.l	(sp)+,a0
	bra.s	.s
.done:
	move.l	a0,d0
	sub.l	a2,d0
	movem.l	(sp)+,d1-d7/a0-a3
	rts

; ---- the tile map ------------------------------------------------------------------------

; The map (docs/sprite-editor.md, "Tile maps"): mapw x maph cells at MAPBUF, a byte each,
; row by row: a sprite's number (0 = the first). All its tiles are mapsz square. The view
; (the grid's place) shows mcols x mcols cells from vx, vy, each at its real size

M_QUIT		equ	7		; (mcmdtab: Escape)

; command D0 in the map
mapcmd:
	add.w	d0,d0
	add.w	d0,d0
	lea	mcmdtab(pc),a0
	move.l	(a0,d0.w),a0
	jmp	(a0)

mcmdtab:
	dc.l	c_prev,c_next,m_new,m_fill,m_load,m_save,m_back,c_quit
	dc.l	m_left,m_right,m_up,m_down

; T: to the map (the first time, a new 32 x 32 one of this sprite)
c_map:
	tst.w	mapw
	bne.s	.has
	move.w	#32,mapw
	move.w	#32,maph
	move.w	slotsize,mapsz
	move.w	cur,d0
	bsr	mapfill
	clr.w	vx
	clr.w	vy
.has:
	move.w	#1,mapmode
	clr.w	stroke
	move.w	#-1,undoslot
	bsr	mapclamp
	bra	drawall

; back to the sprites
m_back:
	clr.w	mapmode
	clr.w	stroke
	bra	drawall

; a new map: its size asked for; it's all this sprite, and of its size
m_new:
	lea	s_asksize(pc),a0
	lea	sizetxt,a1
	moveq	#7,d0
	moveq	#2,d1
	bsr	prompt
	bcs	nothing
	lea	sizetxt,a0
	bsr	getdec
	bcs.s	.bad
	move.w	d0,d6
	cmp.b	#',',(a0)+
	bne.s	.bad
	bsr	getdec
	bcs.s	.bad
	tst.b	(a0)
	bne.s	.bad
	move.w	d0,d7
	tst.w	d6
	beq.s	.bad
	cmp.w	#MAPMAX,d6
	bhi.s	.bad
	tst.w	d7
	beq.s	.bad
	cmp.w	#MAPMAX,d7
	bhi.s	.bad
	move.w	d6,mapw
	move.w	d7,maph
	move.w	slotsize,mapsz
	move.w	cur,d0
	bsr	mapfill
	clr.w	vx
	clr.w	vy
	bra	mapredraw
.bad:
	lea	s_mapdims(pc),a0
	bra	message

; every cell this sprite
m_fill:
	bsr	sizeok
	bcs	nothing
	move.w	cur,d0
	bsr	mapfill
	bra	mapredraw

; the map to a file: "TMAP", the tile size, 0, the width, the height (little endian), 0,
; then the cells
m_save:
	bsr	askname
	bcs	nothing
	lea	FBUF,a0
	move.b	#'T',(a0)+
	move.b	#'M',(a0)+
	move.b	#'A',(a0)+
	move.b	#'P',(a0)+
	move.b	mapsz+1,(a0)+
	clr.b	(a0)+
	move.w	mapw,d0
	bsr	stle
	addq.l	#2,a0
	move.w	maph,d0
	bsr	stle
	addq.l	#2,a0
	clr.b	(a0)+
	clr.b	(a0)+
	lea	MAPBUF,a1
	moveq	#0,d1
	move.w	mapw,d1
	mulu	maph,d1
	move.l	d1,d0
	subq.w	#1,d1
.c:
	move.b	(a1)+,(a0)+
	dbra	d1,.c
	add.l	#12,d0
	bsr	writefile
	bcs	mlierror
	lea	s_saved(pc),a0
	bra	message

; a map from a file (checked first: nothing changes if it isn't one)
m_load:
	bsr	askname
	bcs	nothing
	bsr	readfile
	bcs	mlierror
	lea	FBUF,a0
	move.l	rdlen,d2
	cmp.l	#12,d2
	blo	.bad
	cmp.b	#'T',(a0)
	bne	.bad
	cmp.b	#'M',1(a0)
	bne	.bad
	cmp.b	#'A',2(a0)
	bne	.bad
	cmp.b	#'P',3(a0)
	bne	.bad
	moveq	#0,d3
	move.b	4(a0),d3		; the tiles' size
	cmp.w	#8,d3
	beq.s	.s
	cmp.w	#16,d3
	beq.s	.s
	cmp.w	#32,d3
	bne	.bad
.s:
	lea	FBUF+6,a0
	bsr	ldle
	move.w	d0,d6			; the width
	lea	FBUF+8,a0
	bsr	ldle
	move.w	d0,d7			; the height
	tst.w	d6
	beq	.bad
	tst.w	d7
	beq	.bad
	moveq	#0,d0			; the length must be right
	move.w	d6,d0
	mulu	d7,d0
	add.l	#12,d0
	cmp.l	d2,d0
	bne	.bad
	cmp.w	#MAPMAX,d6		; (a good map, but bigger than the editor takes)
	bhi	.big
	cmp.w	#MAPMAX,d7
	bhi	.big
	move.w	d6,mapw
	move.w	d7,maph
	move.w	d3,mapsz
	lea	FBUF+12,a0
	lea	MAPBUF,a1
	moveq	#0,d1
	move.w	d6,d1
	mulu	d7,d1
	subq.w	#1,d1
.c:
	move.b	(a0)+,(a1)+
	dbra	d1,.c
	clr.w	vx
	clr.w	vy
	lea	s_loaded(pc),a0
	bsr	message
	bra	mapredraw
.bad:
	lea	s_badmap(pc),a0
	bra	message
.big:
	lea	s_mapdims(pc),a0
	bra	message

; scrolling: half a view at a time
m_left:
	bsr.s	mapstep
	sub.w	d0,vx
	bpl.s	mapscr
	clr.w	vx
	bra.s	mapscr
m_right:
	bsr.s	mapstep
	add.w	d0,vx
	bra.s	mapscr
m_up:
	bsr.s	mapstep
	sub.w	d0,vy
	bpl.s	mapscr
	clr.w	vy
	bra.s	mapscr
m_down:
	bsr.s	mapstep
	add.w	d0,vy
mapscr:
	bsr	mapclamp
	bra	drawmap
mapstep:
	move.w	mcols,d0
	lsr.w	#1,d0
	bne.s	.r
	moveq	#1,d0
.r:
	rts

; is this sprite the map's tiles' size? Carry set (and a message) if not
sizeok:
	move.w	slotsize,d0
	cmp.w	mapsz,d0
	bne.s	.no
	andi	#$fe,ccr
	rts
.no:
	lea	s_ws8(pc),a0
	cmp.w	#8,mapsz
	beq.s	.m
	lea	s_ws16(pc),a0
	cmp.w	#16,mapsz
	beq.s	.m
	lea	s_ws32(pc),a0
.m:
	bsr	message
	ori	#1,ccr
	rts

; every cell D0.B
mapfill:
	movem.l	d1/a0,-(sp)
	lea	MAPBUF,a0
	move.w	mapw,d1
	mulu	maph,d1
	subq.w	#1,d1
.l:
	move.b	d0,(a0)+
	dbra	d1,.l
	movem.l	(sp)+,d1/a0
	rts

; mcols (the cells the view shows across), and the view kept on the map
mapclamp:
	movem.l	d0-d1,-(sp)
	move.l	#GW,d0
	divu	mapsz,d0
	move.w	d0,mcols
	move.w	mapw,d1			; vx at most the width - mcols (or 0)
	sub.w	d0,d1
	bpl.s	.a
	moveq	#0,d1
.a:
	cmp.w	vx,d1
	bhs.s	.b
	move.w	d1,vx
.b:
	move.w	maph,d1
	sub.w	d0,d1
	bpl.s	.c
	moveq	#0,d1
.c:
	cmp.w	vy,d1
	bhs.s	.d
	move.w	d1,vy
.d:
	movem.l	(sp)+,d0-d1
	rts

; after a new map: everything that shows it
mapredraw:
	bsr	mapclamp
	bsr	drawinfo
	bra	drawmap

; A0 = cell D0, D1 of the map. Keeps the rest
mapaddr:
	move.l	d1,-(sp)
	and.l	#$ffff,d1
	mulu	mapw,d1
	add.w	d0,d1
	lea	MAPBUF,a0
	adda.l	d1,a0
	move.l	(sp)+,d1
	rts

; is the mouse over a cell of the map in the view? Carry clear: D4 = its column, D5 its
; row (in the map); carry set: no
inmap:
	move.w	mx,d4
	sub.w	#GX,d4
	bmi.s	.no
	move.w	my,d5
	sub.w	#GY,d5
	bmi.s	.no
	and.l	#$ffff,d4
	divu	mapsz,d4
	cmp.w	mcols,d4
	bhs.s	.no
	and.l	#$ffff,d5
	divu	mapsz,d5
	cmp.w	mcols,d5
	bhs.s	.no
	add.w	vx,d4
	cmp.w	mapw,d4
	bhs.s	.no
	add.w	vy,d5
	cmp.w	maph,d5
	bhs.s	.no
	andi	#$fe,ccr
	rts
.no:
	ori	#1,ccr
	rts

; a press on cell D4, D5: the left button paints this sprite there (and as it's dragged),
; the others take the cell's sprite as this one
mappress:
	cmp.w	#1,mbtn
	bne.s	.pick
	bsr	sizeok
	bcs.s	.r
	move.w	#1,stroke
	move.w	d4,lastc
	move.w	d5,lastr
	bra	mapput
.pick:
	move.w	d4,d0
	move.w	d5,d1
	bsr	mapaddr
	moveq	#0,d0
	move.b	(a0),d0
	cmp.w	nslots,d0
	bhs.s	.r
	cmp.w	cur,d0
	beq.s	.r
	bra	goslot
.r:
	rts

; a move in the map: a stroke goes on, and the cell under the mouse is marked
mapmove:
	tst.w	stroke
	beq.s	.h
	moveq	#MOUSE_STATE,d0		; a button still held? (if not, the stroke is over)
	jsr	SYSVEC
	tst.w	d3
	bne.s	.held
	clr.w	stroke
	bra.s	.h
.held:
	bsr	inmap
	bcs.s	.h
	move.w	d4,d6			; from the last cell to this one, a cell at a time
	move.w	d5,d7
.l:
	move.w	lastc,d4
	move.w	lastr,d5
	cmp.w	d6,d4
	beq.s	.y
	blo.s	.xi
	subq.w	#1,d4
	bra.s	.y
.xi:
	addq.w	#1,d4
.y:
	cmp.w	d7,d5
	beq.s	.p
	blo.s	.yi
	subq.w	#1,d5
	bra.s	.p
.yi:
	addq.w	#1,d5
.p:
	move.w	d4,lastc
	move.w	d5,lastr
	bsr	mapput
	cmp.w	d6,d4
	bne.s	.l
	cmp.w	d7,d5
	bne.s	.l
.h:
	bra	maphover

; cell D4, D5 (in the view) = this sprite
mapput:
	movem.l	d0-d1/a0,-(sp)
	move.w	d4,d0
	move.w	d5,d1
	bsr	mapaddr
	move.b	cur+1,(a0)
	bsr	drawmcell
	cmp.w	hovc,d0
	bne.s	.r
	cmp.w	hovr,d1
	bne.s	.r
	bsr	markcell
	bsr	maptext			; (its sprite has changed)
.r:
	movem.l	(sp)+,d0-d1/a0
	rts

; the mark on the cell under the mouse, and the map's line
maphover:
	bsr	inmap
	bcc.s	.in
	moveq	#-1,d4
	moveq	#-1,d5
.in:
	cmp.w	hovc,d4
	bne.s	.ch
	cmp.w	hovr,d5
	beq.s	.r
.ch:
	move.w	hovc,d0			; the old one back as it was
	bmi.s	.nm
	move.w	hovr,d1
	bsr	drawmcell
.nm:
	move.w	d4,hovc
	move.w	d5,hovr
	tst.w	d4
	bmi.s	.t
	bsr	markcell
.t:
	bra	maptext
.r:
	rts

; the view: every cell of the map in it
drawmap:
	movem.l	d0-d4,-(sp)
	move.w	#-2,hovc		; (no mark, and the map's line to be redrawn)
	moveq	#GX,d0
	moveq	#GY,d1
	move.w	#GW,d2
	move.w	#GW,d3
	move.w	#C_BG,d4
	bsr	fillrect
	moveq	#0,d3			; the view's row
.r:
	cmp.w	mcols,d3
	bhs.s	.done
	move.w	d3,d1
	add.w	vy,d1
	cmp.w	maph,d1
	bhs.s	.done
	moveq	#0,d2			; the view's column
.c:
	cmp.w	mcols,d2
	bhs.s	.nr
	move.w	d2,d0
	add.w	vx,d0
	cmp.w	mapw,d0
	bhs.s	.nr
	bsr	drawmcell
	addq.w	#1,d2
	bra.s	.c
.nr:
	addq.w	#1,d3
	bra.s	.r
.done:
	movem.l	(sp)+,d0-d4
	bra	maphover

; cell D0, D1 of the map (in the view): its sprite's pixels (the blitter's copy from
; memory), or a checkerboard if there's no such sprite or it's another size
drawmcell:
	movem.l	d0-d5/a0,-(sp)
	move.w	d0,d4			; D4, D5: where it goes on the screen
	sub.w	vx,d4
	mulu	mapsz,d4
	add.w	#GX,d4
	move.w	d1,d5
	sub.w	vy,d5
	mulu	mapsz,d5
	add.w	#GY,d5
	bsr	mapaddr
	moveq	#0,d0
	move.b	(a0),d0
	cmp.w	nslots,d0
	bhs	.bad
	bsr	slotaddr0
	moveq	#0,d1
	move.b	(a0),d1
	cmp.w	mapsz,d1
	bne	.bad
	move.l	a0,d0			; the source: the slot's pixels, a row size x 2 bytes
	addq.l	#4,d0
	move.b	d0,IO_GR_BLIT_SRC
	lsr.l	#8,d0
	move.b	d0,IO_GR_BLIT_SRC+1
	lsr.l	#8,d0
	move.b	d0,IO_GR_BLIT_SRC+2
	move.w	mapsz,d0
	add.w	d0,d0
	IOW	d0,IO_GR_BLIT_STRIDE
	move.b	#3,IO_GR_BLIT_MODE
	moveq	#0,d0
	IOW	d0,IO_GR_BLIT_X1
	IOW	d0,IO_GR_BLIT_Y1
	move.w	mapsz,d0
	subq.w	#1,d0
	IOW	d0,IO_GR_BLIT_X2
	IOW	d0,IO_GR_BLIT_Y2
	IOW	d4,IO_GR_BLIT_DX
	IOW	d5,IO_GR_BLIT_DY
	move.b	#0,IO_GR_BLIT
	bra	.r
.bad:
	move.w	d4,d0
	move.w	d5,d1
	move.w	mapsz,d2
	move.w	d2,d3
	move.w	#C_T1,d4
	bsr	fillrect
	lsr.w	#1,d2
	lsr.w	#1,d3
	move.w	#C_T2,d4
	bsr	fillrect
	add.w	d2,d0
	add.w	d3,d1
	bsr	fillrect
.r:
	movem.l	(sp)+,d0-d5/a0
	rts

; a frame round the cell under the mouse (hovc, hovr)
markcell:
	movem.l	d0-d4,-(sp)
	move.w	hovc,d0
	sub.w	vx,d0
	mulu	mapsz,d0
	add.w	#GX,d0
	move.w	hovr,d1
	sub.w	vy,d1
	mulu	mapsz,d1
	add.w	#GY,d1
	move.w	mapsz,d2
	moveq	#1,d3
	move.w	#C_BTNON,d4
	bsr	fillrect		; the top
	move.w	d1,-(sp)
	add.w	mapsz,d1
	subq.w	#1,d1
	bsr	fillrect		; the bottom
	move.w	(sp)+,d1
	moveq	#1,d2
	move.w	mapsz,d3
	bsr	fillrect		; the left
	add.w	mapsz,d0
	subq.w	#1,d0
	bsr	fillrect		; the right
	movem.l	(sp)+,d0-d4
	rts

; the map's line under the grid: "VIEW x,y   CELL c,r: SPRITE n"
maptext:
	movem.l	d0-d4/a0-a1,-(sp)
	moveq	#0,d0
	move.w	#MAPTY,d1
	move.w	#256,d2
	moveq	#8,d3
	move.w	#C_BG,d4
	bsr	fillrect
	lea	strbuf,a0
	lea	s_view(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	vx,d0
	bsr	putdec
	move.b	#',',(a0)+
	move.w	vy,d0
	bsr	putdec
	move.w	hovc,d0
	bmi.s	.show
	lea	s_cell(pc),a1
	bsr	strcpy
	move.w	hovc,d0
	bsr	putdec
	move.b	#',',(a0)+
	move.w	hovr,d0
	bsr	putdec
	lea	s_cellis(pc),a1
	bsr	strcpy
	move.l	a0,-(sp)
	move.w	hovc,d0
	move.w	hovr,d1
	bsr	mapaddr
	moveq	#0,d3
	move.b	(a0),d3
	move.l	(sp)+,a0
	move.w	d3,d0
	addq.w	#1,d0			; (numbered from 1, as SPRITE nn OF nn)
	bsr	putdec
.show:
	lea	strbuf,a0
	moveq	#GX,d0
	move.w	#MAPTY,d1
	move.w	#C_DIM,d2
	bsr	text
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; a decimal number at A0 -> D0, A0 past it. Carry set: no digit, or over 9999
getdec:
	moveq	#0,d0
	moveq	#0,d1
	move.b	(a0),d1
	sub.b	#'0',d1
	cmp.b	#10,d1
	bhs.s	.no
.l:
	move.b	(a0),d1
	sub.b	#'0',d1
	cmp.b	#10,d1
	bhs.s	.ok
	addq.l	#1,a0
	mulu	#10,d0
	add.w	d1,d0
	cmp.w	#9999,d0
	bhi.s	.no
	bra.s	.l
.ok:
	andi	#$fe,ccr
	rts
.no:
	ori	#1,ccr
	rts

; D0.L (0-999999) in decimal at A0, no leading zeros (then a 0); A0 moves past it
putdec:
	movem.l	d0-d4/a1,-(sp)
	lea	pow10,a1
	moveq	#5,d1
	moveq	#0,d4			; a digit put yet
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
	tst.w	d1			; (the last digit always)
	beq.s	.p
	tst.b	d4
	bne.s	.p
	cmp.b	#'0',d3
	beq.s	.n
.p:
	move.b	d3,(a0)+
	st	d4
.n:
	dbra	d1,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d4/a1
	rts

; ---- files -----------------------------------------------------------------------------

; read the file named in path into FBUF (CHUNK at a time, to FBUFEND at most; rdlen = how
; much): carry set, D0 = the MLI error if it failed
readfile:
	movem.l	d5-d6/a6,-(sp)
	lea	path,a0
	move.l	a0,d0
	lea	p_open+1,a0
	bsr	stle24
	MLICALL	$c8,p_open		; OPEN
	bne	.err
	move.b	p_open+7,p_rw+1
	move.l	#FBUF,d5		; D5: where the next piece goes
.rd:
	move.l	d5,d0
	lea	p_rw+2,a0
	bsr	stle24
	move.w	#CHUNK,d0
	lea	p_rw+5,a0
	bsr	stle
	MLICALL	$ca,p_rw		; READ
	cmp.b	#$4c,d0			; (the end of the file: done)
	beq.s	.end
	tst.b	d0
	bne	.cl
	lea	p_rw+7,a0		; a whole piece: there may be more
	bsr	ldle
	and.l	#$ffff,d0
	add.l	d0,d5
	cmp.w	#CHUNK,d0
	blo.s	.end
	cmp.l	#FBUFEND-CHUNK,d5
	bls.s	.rd
.end:
	move.l	d5,d0			; how much was read
	sub.l	#FBUF,d0
	move.l	d0,rdlen
	moveq	#0,d0
.cl:
	move.l	d0,-(sp)
	move.b	p_rw+1,p_close+1
	MLICALL	$cc,p_close		; CLOSE
	move.l	(sp)+,d0
	tst.b	d0
	bne	.err
	movem.l	(sp)+,d5-d6/a6
	andi	#$fe,ccr
	rts
.err:
	movem.l	(sp)+,d5-d6/a6
	ori	#1,ccr
	rts

; write D0.L bytes from FBUF to the file named in path (a BIN file, made anew; CHUNK at a
; time): carry set, D0 = the MLI error if it failed
writefile:
	movem.l	d4-d6/a6,-(sp)
	move.l	d0,d5			; D5: what's left to write
	lea	path,a0
	move.l	a0,d0
	lea	p_destroy+1,a0
	bsr	stle24
	lea	p_create+1,a0
	bsr	stle24
	lea	p_open+1,a0
	bsr	stle24
	MLICALL	$c1,p_destroy		; DESTROY (an error: there was none)
	MLICALL	$c0,p_create		; CREATE
	bne	.err
	MLICALL	$c8,p_open		; OPEN
	bne	.err
	move.b	p_open+7,p_rw+1
	move.l	#FBUF,d4		; D4: where the next piece is
.wr:
	move.l	d4,d0
	lea	p_rw+2,a0
	bsr	stle24
	move.l	d5,d0			; this piece: CHUNK at most
	cmp.l	#CHUNK,d0
	bls.s	.p
	move.l	#CHUNK,d0
.p:
	add.l	d0,d4
	sub.l	d0,d5
	lea	p_rw+5,a0
	bsr	stle
	MLICALL	$cb,p_rw		; WRITE
	tst.b	d0
	bne	.cl
	tst.l	d5
	bne.s	.wr
.cl:
	move.l	d0,-(sp)
	move.b	p_rw+1,p_close+1
	MLICALL	$cc,p_close		; CLOSE
	move.l	(sp)+,d0
	tst.b	d0
	bne	.err
	movem.l	(sp)+,d4-d6/a6
	andi	#$fe,ccr
	rts
.err:
	movem.l	(sp)+,d4-d6/a6
	ori	#1,ccr
	rts

; ---- prompts ---------------------------------------------------------------------------

; ask for a file name (into path, counted). Carry set: cancelled, or empty
askname:
	lea	s_askname(pc),a0
	lea	name,a1
	moveq	#40,d0
	moveq	#0,d1
	bsr	prompt
	bcs.s	.r
	lea	name,a0			; counted, in path
	lea	path+1,a1
	moveq	#0,d0
.l:
	move.b	(a0)+,(a1)+
	beq.s	.e
	addq.w	#1,d0
	bra.s	.l
.e:
	move.b	d0,path
	tst.w	d0
	bne.s	.ok
	ori	#1,ccr
.r:
	rts
.ok:
	andi	#$fe,ccr
	rts

; ask for an address: D0 = it, carry clear; carry set: cancelled
askaddr:
	lea	s_askaddr(pc),a0
	lea	addrtxt,a1
	moveq	#6,d0
	moveq	#1,d1
	bsr	prompt
	bcs.s	.r
	lea	addrtxt,a0
	moveq	#0,d0
	tst.b	(a0)
	beq.s	.no
.l:
	moveq	#0,d1
	move.b	(a0)+,d1
	beq.s	.ok
	sub.b	#'0',d1
	cmp.b	#10,d1
	blo.s	.d
	subq.b	#7,d1
.d:
	lsl.l	#4,d0
	or.b	d1,d0
	bra.s	.l
.ok:
	andi	#$fe,ccr
.r:
	rts
.no:
	ori	#1,ccr
	rts

; prompt A0 on the message line; the answer (ending with 0, at most D0 characters, upper
; case; D1 1: hex digits only, 2: decimal digits and commas) edited in A1, which holds the last one. Return: carry
; clear; Escape: carry set
prompt:
	movem.l	d0-d6/a0-a2,-(sp)
	move.l	a0,a2
	move.w	d0,d5
	move.w	d1,d6
.draw:
	lea	strbuf,a0
	move.l	a1,-(sp)
	move.l	a2,a1
	bsr	strcpy
	move.l	(sp),a1
	bsr	strcpy
	move.b	#'_',(a0)+
	clr.b	(a0)
	move.l	(sp)+,a1
	lea	strbuf,a0
	bsr	message
.key:
	tst.b	IO_KEYQ_SIZE
	beq	.key
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#13,d0
	beq	.done
	cmp.b	#27,d0
	beq	.cancel
	move.l	a1,a0			; its length
	moveq	#0,d2
.len:
	tst.b	(a0)+
	beq.s	.lg
	addq.w	#1,d2
	bra.s	.len
.lg:
	cmp.b	#8,d0
	beq	.del
	cmp.b	#127,d0
	beq	.del
	cmp.w	d5,d2
	bhs	.key
	tst.w	d6
	beq	.any
	cmp.w	#2,d6
	bne.s	.hex
	cmp.b	#',',d0
	beq	.put
	cmp.b	#'0',d0
	blo	.key
	cmp.b	#'9',d0
	bls	.put
	bra	.key
.hex:
	cmp.b	#'0',d0
	blo	.key
	cmp.b	#'9',d0
	bls	.put
	cmp.b	#'A',d0
	blo	.key
	cmp.b	#'F',d0
	bhi	.key
	bra	.put
.any:
	cmp.b	#32,d0
	blo	.key
	cmp.b	#126,d0
	bhi	.key
.put:
	move.b	d0,(a1,d2.w)
	clr.b	1(a1,d2.w)
	bra	.draw
.del:
	tst.w	d2
	beq	.key
	clr.b	-1(a1,d2.w)
	bra	.draw
.done:
	bsr	flushevents
	lea	s_empty(pc),a0
	bsr	message
	movem.l	(sp)+,d0-d6/a0-a2
	andi	#$fe,ccr
	rts
.cancel:
	bsr	flushevents
	lea	s_empty(pc),a0
	bsr	message
	movem.l	(sp)+,d0-d6/a0-a2
	ori	#1,ccr
	rts

; ---- the screen ------------------------------------------------------------------------

clearscreen:
	movem.l	d0-d4,-(sp)
	moveq	#0,d0
	moveq	#0,d1
	move.w	#480,d2
	move.w	#272,d3
	move.w	#C_BG,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

drawall:
	bsr	clearscreen
	bsr	loadslot
	bsr	drawpalette
	bsr	drawswatches
	bsr	drawbuttons
	bsr	drawinfo
	bra	drawgrid

; the grid: every cell of this slot
drawgrid:
	tst.w	mapmode
	bne	drawmap
	movem.l	d0-d4,-(sp)
	moveq	#GX,d0			; (the margin a 32 x 32 grid leaves)
	moveq	#GY,d1
	move.w	#GW,d2
	move.w	#GW,d3
	move.w	#C_BG,d4
	bsr	fillrect
	move.w	gridw,d2
	move.w	gridw,d3
	move.w	#C_GRID,d4
	bsr	fillrect
	moveq	#0,d1
.r:
	moveq	#0,d0
.c:
	bsr.s	drawcell
	addq.w	#1,d0
	cmp.w	slotsize,d0
	blo.s	.c
	addq.w	#1,d1
	cmp.w	slotsize,d1
	blo.s	.r
	movem.l	(sp)+,d0-d4
	rts

; cell D0, D1 of the grid: its color, or the checkerboard if it's see-through
drawcell:
	movem.l	d0-d4,-(sp)
	bsr	getpix
	move.w	d2,d4
	cmp.w	slotkey,d4
	bne.s	.c
	move.w	#C_T1,d4
	move.w	d0,d2
	add.w	d1,d2
	btst	#0,d2
	beq.s	.c
	move.w	#C_T2,d4
.c:
	mulu	zoom,d0
	add.w	#GX,d0
	mulu	zoom,d1
	add.w	#GY,d1
	move.w	zoom,d2
	subq.w	#1,d2
	move.w	d2,d3
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

; the palette: 64 x 64 squares
drawpalette:
	movem.l	d0-d6,-(sp)
	moveq	#0,d6			; the row
.r:
	moveq	#0,d5			; the column
.c:
	move.w	d5,d0
	move.w	d6,d1
	bsr	palcolor
	move.w	d2,d4
	move.w	d5,d0
	add.w	d0,d0
	add.w	#PX,d0
	move.w	d6,d1
	add.w	d1,d1
	add.w	#PY,d1
	moveq	#2,d2
	moveq	#2,d3
	bsr	fillrect
	addq.w	#1,d5
	cmp.w	#64,d5
	blo.s	.c
	addq.w	#1,d6
	cmp.w	#64,d6
	blo.s	.r
	movem.l	(sp)+,d0-d6
	rts

; the color and the see-through color, with their numbers, and the preview's frame
drawswatches:
	movem.l	d0-d4/a0,-(sp)
	move.w	#SWX-4,d0		; (clear the column)
	moveq	#PY,d1
	moveq	#72,d2
	move.w	#130,d3
	move.w	#C_BG,d4
	bsr	fillrect
	lea	s_color(pc),a0
	move.w	#SWX,d0
	moveq	#PY,d1
	move.w	#C_DIM,d2
	bsr	text
	move.w	#SWX,d0
	moveq	#PY+10,d1
	moveq	#64,d2
	moveq	#22,d3
	move.w	color,d4
	bsr	fillrect
	move.w	color,d0
	move.w	#SWX,d1
	moveq	#PY+35,d2
	bsr	hexcolor
	lea	s_key(pc),a0
	move.w	#SWX,d0
	moveq	#PY+48,d1
	move.w	#C_DIM,d2
	bsr	text
	move.w	#SWX,d0
	moveq	#PY+58,d1
	moveq	#64,d2
	moveq	#14,d3
	move.w	slotkey,d4
	bsr	fillrect
	move.w	slotkey,d0
	move.w	#SWX,d1
	moveq	#PY+75,d2
	bsr	hexcolor
	move.w	#PVX-20,d0		; the preview's frame
	move.w	#PVY-20,d1
	moveq	#40,d2
	moveq	#40,d3
	move.w	#C_FRAME,d4
	bsr	fillrect
	move.w	#PVX-19,d0
	move.w	#PVY-19,d1
	moveq	#38,d2
	moveq	#38,d3
	moveq	#0,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4/a0
	rts

; color D0 as "$0RGB" at D1, D2
hexcolor:
	movem.l	d0-d2/a0,-(sp)
	lea	strbuf,a0
	move.b	#'$',(a0)+
	moveq	#4,d1
	bsr	puthex
	movem.l	(sp)+,d0-d2/a0
	movem.l	d0-d2/a0,-(sp)
	move.w	d1,d0
	move.w	d2,d1
	move.w	#C_TEXT,d2
	lea	strbuf,a0
	bsr	text
	movem.l	(sp)+,d0-d2/a0
	rts

; every button, the current tool lit
drawbuttons:
	movem.l	d0-d7/a0-a1,-(sp)
	bsr	btntab
	move.l	a0,a1
	move.w	tool,d7			; the lit one: the tool (none in the map)
	tst.w	mapmode
	beq.s	.t
	moveq	#-1,d7
.t:
	moveq	#0,d6
.b:
	move.w	(a1),d0
	bmi.s	.done
	move.w	2(a1),d1
	moveq	#BTNW,d2
	moveq	#BTNH,d3
	move.w	#C_BTN,d4
	cmp.w	d7,d6
	bne.s	.f
	move.w	#C_BTNON,d4
.f:
	bsr	fillrect
	move.l	4(a1),a0		; the label in the middle
	moveq	#0,d5
.l:
	tst.b	(a0,d5.w)
	beq.s	.e
	addq.w	#1,d5
	bra.s	.l
.e:
	mulu	#3,d5
	moveq	#BTNW/2,d2
	sub.w	d5,d2
	add.w	d2,d0
	addq.w	#3,d1
	move.w	#C_TEXT,d2
	bsr	text
	addq.l	#8,a1
	addq.w	#1,d6
	bra.s	.b
.done:
	movem.l	(sp)+,d0-d7/a0-a1
	rts

; A0 = the buttons on show (the sprite's or the map's)
btntab:
	lea	buttons(pc),a0
	tst.w	mapmode
	beq.s	.r
	lea	mbuttons(pc),a0
.r:
	rts

; "SPRITE nn OF nn  16 X 16" (in the map: "SPRITE nn OF nn  MAP 32X32 16X16")
drawinfo:
	movem.l	d0-d4/a0-a1,-(sp)
	move.w	#BTNX,d0
	move.w	#INFOY,d1
	move.w	#208,d2
	moveq	#10,d3
	move.w	#C_BG,d4
	bsr	fillrect
	lea	strbuf,a0
	lea	s_sprite(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	cur,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	lea	s_of(pc),a1
	bsr	strcpy
	move.w	nslots,d0
	bsr	putnum
	tst.w	mapmode
	bne.s	.m
	lea	s_8x8(pc),a1
	cmp.w	#8,slotsize
	beq.s	.s
	lea	s_16x16(pc),a1
	cmp.w	#16,slotsize
	beq.s	.s
	lea	s_32x32(pc),a1
.s:
	bsr	strcpy
.show:
	lea	strbuf,a0
	move.w	#BTNX,d0
	move.w	#INFOY,d1
	move.w	#C_DIM,d2
	bsr	text
	movem.l	(sp)+,d0-d4/a0-a1
	rts
.m:
	lea	s_mapinfo(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	mapw,d0
	bsr	putdec
	move.b	#'X',(a0)+
	move.w	maph,d0
	bsr	putdec
	move.b	#' ',(a0)+
	move.w	mapsz,d0
	bsr	putdec
	move.b	#'X',(a0)+
	bsr	putdec
	bra.s	.show

; the message line: text A0
message:
	movem.l	d0-d4,-(sp)
	moveq	#0,d0
	move.w	#MSGY-2,d1
	move.w	#480,d2
	moveq	#12,d3
	move.w	#C_BG,d4
	bsr	fillrect
	moveq	#GX,d0
	move.w	#MSGY,d1
	move.w	#C_MSG,d2
	bsr	text
	movem.l	(sp)+,d0-d4
	rts

; the preview sprite: this slot's pixels, size and see-through color, in the middle of
; its frame
setpreview:
	movem.l	d0-d1/a0,-(sp)
	lea	SPRTAB+2,a0
	move.w	slotsize,d0
	move.b	d0,(a0)
	lsr.w	#1,d0
	move.w	#PVX,d1
	sub.w	d0,d1
	move.b	d1,4(a0)
	lsr.w	#8,d1
	move.b	d1,5(a0)
	move.w	#PVY,d1
	sub.w	d0,d1
	move.b	d1,6(a0)
	lsr.w	#8,d1
	move.b	d1,7(a0)
	move.w	slotkey,d0
	move.b	d0,12(a0)
	lsr.w	#8,d0
	move.b	d0,13(a0)
	bsr	slotaddr
	move.l	a0,d0
	addq.l	#4,d0
	lea	SPRTAB+2+14,a0
	bsr	stle32
	movem.l	(sp)+,d0-d1/a0
	rts

; (the preview shows the slot itself: nothing to do)
drawpreviewx:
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

; text A0 (ending with 0) at D0, D1 in color D2 (the character plotter, no background)
text:
	movem.l	d0-d2/a0,-(sp)
	IOW	d0,IO_GR_BLIT_DX
	IOW	d1,IO_GR_BLIT_DY
	IOW	d2,IO_GR_BLIT_COLOR
	move.b	#1,IO_GR_CHAR_SCALE
	move.w	#$8000,d0
	IOW	d0,IO_GR_CHAR_BG
.ch:
	move.b	(a0)+,d0
	beq.s	.done
	move.b	d0,IO_GR_CHAR
	bra.s	.ch
.done:
	movem.l	(sp)+,d0-d2/a0
	rts

; ---- small things -----------------------------------------------------------------------

; copy the string at A1 to A0 (without its 0, but with a 0 after it); A0 moves past it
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

; D0 as D1 hex digits at A0 (then a 0); A0 moves past the digits
puthex:
	movem.l	d0-d2,-(sp)
	move.w	d1,d2
	subq.w	#1,d2
	lsl.w	#2,d1			; the top digit to the top of the word
	neg.w	d1
	add.w	#16,d1
	lsl.w	d1,d0
.l:
	rol.w	#4,d0
	move.w	d0,d1
	and.w	#15,d1
	move.b	hexdig(pc,d1.w),(a0)+
	dbra	d2,.l
	clr.b	(a0)
	movem.l	(sp)+,d0-d2
	rts
hexdig:	dc.b	"0123456789ABCDEF"

; D0.B in upper case
upper:
	cmp.b	#'a',d0
	blo.s	.r
	cmp.b	#'z',d0
	bhi.s	.r
	sub.b	#32,d0
.r:
	rts

; D0 = the little endian word at A0
ldle:
	move.b	1(a0),d0
	lsl.w	#8,d0
	move.b	(a0),d0
	rts

; the word D0 at A0, little endian
stle:
	move.b	d0,(a0)
	ror.w	#8,d0
	move.b	d0,1(a0)
	ror.w	#8,d0
	rts

; D0.L at A0: little endian, 4 bytes (stle32) or 3 (stle24). Keeps D0
stle32:
	move.l	d0,-(sp)
	move.b	d0,(a0)
	lsr.l	#8,d0
	move.b	d0,1(a0)
	lsr.l	#8,d0
	move.b	d0,2(a0)
	lsr.l	#8,d0
	move.b	d0,3(a0)
	move.l	(sp)+,d0
	rts
stle24:
	move.l	d0,-(sp)
	move.b	d0,(a0)
	lsr.l	#8,d0
	move.b	d0,1(a0)
	lsr.l	#8,d0
	move.b	d0,2(a0)
	move.l	(sp)+,d0
	rts

; ---- tables ----------------------------------------------------------------------------

; the buttons: x, y, then the label. The order is the commands' (command): 0-5 the tools
	macro	BTN
	dc.w	BTNX+(\1)*52,BTNY+(\2)*15
	dc.l	\3
	endm
buttons:
	BTN	0,0,b_pen
	BTN	1,0,b_line
	BTN	2,0,b_rect
	BTN	3,0,b_box
	BTN	0,1,b_fill
	BTN	1,1,b_pick
	BTN	2,1,b_setkey
	BTN	3,1,b_clear
	BTN	0,2,b_fliph
	BTN	1,2,b_flipv
	BTN	2,2,b_size
	BTN	3,2,b_undo
	BTN	0,3,b_prev
	BTN	1,3,b_next
	BTN	2,3,b_add
	BTN	3,3,b_del
	BTN	0,4,b_loadtbl
	BTN	1,4,b_savetbl
	BTN	2,4,b_loadspr
	BTN	3,4,b_savespr
	BTN	0,5,b_rom
	BTN	1,5,b_frommem
	BTN	2,5,b_tomem
	BTN	3,5,b_quit
	BTN	0,6,b_map
	BTN	1,6,b_copy
	dc.w	-1

; the keys, in the same order
keys:	dc.b	"123456KCHVZU<>ADLWISRMPQTO",0
	even

; the map's buttons (mapcmd): the order of mcmdtab
mbuttons:
	BTN	0,0,b_prev
	BTN	1,0,b_next
	BTN	2,0,b_newmap
	BTN	3,0,b_fillmap
	BTN	0,1,b_loadmap
	BTN	1,1,b_savemap
	BTN	2,1,b_sprites
	BTN	3,1,b_quit
	BTN	0,2,b_left
	BTN	1,2,b_right
	BTN	2,2,b_up
	BTN	3,2,b_down
	dc.w	-1

; and their keys (the arrows: left 8, right 11, up 9, down 10)
mkeys:	dc.b	"<>NFLWTQ",8,11,9,10,0
	even

b_pen:		dc.b	"PEN",0
b_line:		dc.b	"LINE",0
b_rect:		dc.b	"RECT",0
b_box:		dc.b	"BOX",0
b_fill:		dc.b	"FILL",0
b_pick:		dc.b	"PICK",0
b_setkey:	dc.b	"SET KEY",0
b_clear:	dc.b	"CLEAR",0
b_fliph:	dc.b	"FLIP H",0
b_flipv:	dc.b	"FLIP V",0
b_size:		dc.b	"SIZE",0
b_undo:		dc.b	"UNDO",0
b_prev:		dc.b	"< PREV",0
b_next:		dc.b	"NEXT >",0
b_add:		dc.b	"ADD",0
b_del:		dc.b	"DELETE",0
b_loadtbl:	dc.b	"LOAD TBL",0
b_savetbl:	dc.b	"SAVE TBL",0
b_loadspr:	dc.b	"LOAD SPR",0
b_savespr:	dc.b	"SAVE SPR",0
b_rom:		dc.b	"ROM CURS",0
b_frommem:	dc.b	"FROM MEM",0
b_tomem:	dc.b	"TO MEM",0
b_quit:		dc.b	"QUIT",0
b_map:		dc.b	"TILE MAP",0
b_copy:		dc.b	"COPY TO",0
b_newmap:	dc.b	"NEW MAP",0
b_fillmap:	dc.b	"FILL MAP",0
b_loadmap:	dc.b	"LOAD MAP",0
b_savemap:	dc.b	"SAVE MAP",0
b_sprites:	dc.b	"SPRITES",0
b_left:		dc.b	"LEFT",0
b_right:	dc.b	"RIGHT",0
b_up:		dc.b	"UP",0
b_down:		dc.b	"DOWN",0

s_hello:	dc.b	"IML SPRITE EDITOR. LEFT PAINTS, RIGHT ERASES, MIDDLE PICKS",0
s_nomouse:	dc.b	"NO MOUSE SUPPORT IN ROM. ANY KEY TO LEAVE",0
s_color:	dc.b	"COLOR",0
s_key:		dc.b	"SEE-THROUGH",0
s_sprite:	dc.b	"SPRITE ",0
s_of:		dc.b	" OF ",0
s_8x8:		dc.b	"   8 X 8",0
s_16x16:	dc.b	"   16 X 16",0
s_32x32:	dc.b	"   32 X 32",0
s_askname:	dc.b	"FILE NAME: ",0
s_askaddr:	dc.b	"ADDRESS (HEX): $",0
s_loaded:	dc.b	"LOADED",0
s_saved:	dc.b	"SAVED",0
s_rom:		dc.b	"THE ROM'S MOUSE CURSORS",0
s_put:		dc.b	"THE TABLE IS IN MEMORY",0
s_quit:		dc.b	"QUIT THE SPRITE EDITOR? (Y/N)",0
s_full:		dc.b	"THE TABLE IS FULL: 64 SPRITES",0
s_askcopy:	dc.b	"COPY TO SPRITE (NOTHING: A NEW ONE AT THE END): ",0
s_replace:	dc.b	" ALREADY EXISTS. REPLACE IT? (Y/N)",0
s_nosuch:	dc.b	"NO SUCH SPRITE. GIVE ITS NUMBER, OR NOTHING FOR A NEW ONE",0
s_self:		dc.b	"THAT'S THIS SPRITE",0
s_copied:	dc.b	"COPIED TO SPRITE ",0
s_inuse:	dc.b	"NOT THERE: THE EDITOR'S MEMORY, OR NOT RAM",0
s_bad:		dc.b	"THAT ISN'T A TABLE OF 8 X 8, 16 X 16 OR 32 X 32 SPRITES",0
s_mlierr:	dc.b	"MLI ERROR $",0
s_mapinfo:	dc.b	"  MAP ",0
s_view:		dc.b	"VIEW ",0
s_cell:		dc.b	"   CELL ",0
s_cellis:	dc.b	": SPRITE ",0
s_asksize:	dc.b	"MAP SIZE (WIDTH,HEIGHT): ",0
s_mapdims:	dc.b	"A MAP IS 1-128 TILES ACROSS AND 1-128 DOWN",0
s_badmap:	dc.b	"THAT ISN'T A TILE MAP OF 8 X 8, 16 X 16 OR 32 X 32 TILES",0
s_ws8:		dc.b	"THE MAP'S TILES ARE 8 X 8",0
s_ws16:		dc.b	"THE MAP'S TILES ARE 16 X 16",0
s_ws32:		dc.b	"THE MAP'S TILES ARE 32 X 32",0
s_empty:	dc.b	0
	even
pow10:		dc.l	100000,10000,1000,100,10,1

; ---- MLI parameter tables
p_open:		dc.b	3,0,0,0
		dc.b	IOBUF&$ff,(IOBUF>>8)&$ff,IOBUF>>16
		dc.b	0
p_rw:		dc.b	4,0,0,0,0,0,0,0,0
p_close:	dc.b	1,0
p_destroy:	dc.b	1,0,0,0
p_create:	dc.b	7,0,0,0,$c3,$06,0,0,$01,0,0,0,0

; ---- variables
	even
rhead:		dc.w	0		; the event ring: where the callback puts the next,
rtail:		dc.w	0		; where the main loop takes the next
ring:		ds.b	RINGN*8
tbase:		dc.l	0		; parsetab: the table's start
cur:		dc.w	0		; the slot being edited
nslots:		dc.w	0		; the sprites in the table
slotsize:	dc.w	0		; this slot's size,
slotkey:	dc.w	0		; its see-through color,
zoom:		dc.w	0		; the grid's squares (pixels apart),
gridw:		dc.w	0		; and its width
color:		dc.w	0		; the color painting with
tool:		dc.w	0		; T_
undoslot:	dc.w	0		; the slot UNDOBUF is a copy of (-1: none)
copyto:		dc.w	0		; COPY TO: the slot copied to,
copyundo:	dc.w	0		; and 0 if UNDOBUF holds the sprite it replaced
stroke:		dc.w	0		; nonzero: a button is down on the grid
strokec:	dc.w	0		; the stroke's color
anchc:		dc.w	0		; where it began
anchr:		dc.w	0
lastc:		dc.w	0		; where it was last
lastr:		dc.w	0
mx:		dc.w	0		; the mouse at the last event
my:		dc.w	0
mbtn:		dc.w	0
shape:		dc.w	0		; the cursor shape set
mapmode:	dc.w	0		; nonzero: the tile map is on the screen
mapw:		dc.w	0		; the map's size in tiles (0: no map yet)
maph:		dc.w	0
mapsz:		dc.w	0		; its tiles' size
vx:		dc.w	0		; the cell at the view's top left
vy:		dc.w	0
mcols:		dc.w	0		; cells the view shows across (and down)
hovc:		dc.w	0		; the cell marked under the mouse (-1: none)
hovr:		dc.w	0
rdlen:		dc.l	0		; readfile: how much it read
quitreq:	dc.b	0
oldmode:	dc.b	0
path:		ds.b	66		; a counted pathname
name:		ds.b	42		; the file name (as typed)
addrtxt:	ds.b	8		; the address (as typed)
sizetxt:	dc.b	"32,32",0,0,0	; the map's size (as typed)
copytxt:	ds.b	4		; COPY TO's sprite number (as typed)
strbuf:		ds.b	96
