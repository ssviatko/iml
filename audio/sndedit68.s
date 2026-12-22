; sndedit68.s - the sound editor (docs/sound-editor.md) for the 68000. sndedit816.a is the
; same for the 65816, routine for routine.
;
; Load it at $20000 and run it in fconsole: ./bload -a 20000h audio/sndedit68.bin, then
; G 20000. It edits up to 4 sounds at once, 8 bit mono, up to 256K samples each, and loads
; and saves them as Apple SND files: file type $D8, aux type $0000, Audio IFF (AIFF).
;
; Video mode 6. From the top: the 4 sounds' tabs; the waveform (drag to select, the right
; button extends the selection); the playing position; an overview of the whole sound
; (click to move the view there); a line about the sound; 24 buttons; the message line.
;
; Memory: the program at $20000; the MLI's I/O buffer and the file header at $30000; the
; 4 sounds at $40000, $80000, $C0000, $100000 (256K each); the clipboard at $140000-$177FFF.

SYSVEC		equ	$1030		; the system ROM (docs/mouse.md)
MOUSE_ON	equ	16
MOUSE_OFF	equ	17
MOUSE_SHOW	equ	18
MOUSE_SHAPE	equ	20
MOUSE_CALLBACK	equ	24
MLI		equ	$1010		; the MLI (docs/mli-asm.md)

IO_KEYQ_SIZE	equ	$dffc00
IO_KEYQ_WAITING	equ	$dffc01
IO_KEYQ_DEQUEUE	equ	$dffc02
IO_KEYQ_CLEAR	equ	$dffc03
IO_CON_CLS	equ	$dffc10
IO_CON_CHAROUT	equ	$dffc12
IO_CON_CURSORH	equ	$dffc14
IO_CON_CURSORV	equ	$dffc15
IO_VIDMODE	equ	$dffc20
IO_RANDBYTE	equ	$dffc21
IO_TICKS	equ	$dffc24
IO_DMA		equ	$dffc2e
IO_GR_BLIT	equ	$dffc70
IO_GR_BLIT_MODE	equ	$dffc71
IO_GR_BLIT_X1	equ	$dffc72
IO_GR_BLIT_Y1	equ	$dffc74
IO_GR_BLIT_X2	equ	$dffc76
IO_GR_BLIT_Y2	equ	$dffc78
IO_GR_BLIT_DX	equ	$dffc7a
IO_GR_BLIT_DY	equ	$dffc7c
IO_GR_SPRITES_ON equ	$dffc7e
IO_GR_LAYER	equ	$dffc84
IO_GR_BLIT_COLOR equ	$dffc8d
IO_GR_CHAR	equ	$dffc8f
IO_GR_CHAR_SCALE equ	$dffc9a
IO_GR_CHAR_BG	equ	$dffc9b
IO_DMA_TABLE	equ	$dffc9d
IO_SND_REG_READ	equ	$dffd00
IO_SND_REG_WRITE equ	$dffd01
IO_SND_REG	equ	$dffd02
IO_SND_REG_SELECT equ	$dffd06
IO_SND_TRIGGER	equ	$dffd07
IO_SND_OFF	equ	$dffd09
IO_SND_ON	equ	$dffd11
IO_SND_MASTER_VOL equ	$dffd13
IO_SND_PLAYING	equ	$dffd15
IO_SND_MIX	equ	$dffd28

; memory
IOBUF		equ	$30000		; the MLI's I/O buffer (1K)
HDR		equ	$30400		; a file's header, as it's written
SLOTMEM		equ	$40000		; the sounds: 4 of SLOTSIZE
SLOTSIZE	equ	$40000
MAXLEN		equ	$40000		; samples in a sound, at most (and bytes in a file)
CLIP		equ	$140000		; the clipboard
CLIPMAX		equ	$38000

; the screen
TABY		equ	0		; the sounds' tabs
VIEWY		equ	16		; the waveform: 128 rows
VIEWH		equ	128
MIDY		equ	VIEWY+64
MARKY		equ	146		; the playing position
OVY		equ	152		; the overview
INFOY		equ	164		; the line about the sound
BTNY		equ	178		; 3 rows of 8 buttons, 21 apart
MSGY		equ	244		; messages and questions
HELPY		equ	260

C_BG		equ	$000
C_TAB		equ	$123
C_TABON		equ	$258
C_VIEW		equ	$012
C_END		equ	$000
C_SEL		equ	$236
C_CENTER	equ	$234
C_WAVE		equ	$4f4
C_CURSOR	equ	$ff4
C_OV		equ	$111
C_OVVIEW	equ	$345
C_OVSEL		equ	$c84
C_BTN		equ	$346
C_BTNON		equ	$2a4
C_TEXT		equ	$fff
C_INFO		equ	$8cf
C_HELP		equ	$999
C_MSG		equ	$fd6
C_LOOP		equ	$f4f

; a sound (slots: 4 of these)
SL_BASE		equ	0		; .l its memory
SL_LEN		equ	4		; .l samples
SL_RATE		equ	8		; .w samples a second
SL_DIRTY	equ	10		; .w changed since loaded or saved
SL_A		equ	12		; .l the selection: from the anchor (where the drag began)
SL_B		equ	16		; .l to the point (positions: 0 .. the length)
SL_VIEW		equ	20		; .l the first sample in view
SL_ZOOM		equ	24		; .w 2^zoom samples a column
SL_NAME		equ	26		; its name: 16 characters, then 0
SL_LS		equ	44		; .l the loop: from this position
SL_LE		equ	48		; .l to this one (0: no loop)
SL_ROOT		equ	52		; .w the root note (MIDI: the note it plays at its rate)
SLSZ		equ	54

NBUTTONS	equ	26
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
	move.l	sp,oldsp
	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	clr.b	IO_GR_SPRITES_ON
	clr.b	IO_GR_LAYER
	clr.b	IO_GR_LAYER+1
	clr.b	IO_GR_LAYER+2
	move.b	d0,IO_KEYQ_CLEAR
	lea	slots,a5		; the 4 sounds: empty
	move.l	#SLOTMEM,d0
	moveq	#3,d1
.sl:
	move.l	d0,SL_BASE(a5)
	clr.l	SL_LEN(a5)
	move.w	#22050,SL_RATE(a5)
	clr.w	SL_DIRTY(a5)
	clr.l	SL_A(a5)
	clr.l	SL_B(a5)
	clr.l	SL_VIEW(a5)
	clr.w	SL_ZOOM(a5)
	clr.b	SL_NAME(a5)
	clr.l	SL_LS(a5)
	clr.l	SL_LE(a5)
	move.w	#60,SL_ROOT(a5)
	add.l	#SLOTSIZE,d0
	lea	SLSZ(a5),a5
	dbra	d1,.sl
	clr.w	cur
	clr.w	wave
	move.w	#440,pitch
	move.w	#80,volume
	clr.l	cliplen
	clr.w	rhead
	clr.w	rtail
	clr.w	dragging
	clr.w	playing
	clr.b	quitreq
	move.w	#1,cachedirty
	move.b	#$80,IO_SND_ON		; the sound: on, one voice at its full level
	clr.b	IO_SND_MIX
	move.b	#$ff,IO_SND_MASTER_VOL
	move.b	#$ff,IO_SND_MASTER_VOL+1
	bsr	drawall
	moveq	#MOUSE_CALLBACK,d0
	lea	callback(pc),a0
	jsr	SYSVEC
	moveq	#MOUSE_ON,d0
	jsr	SYSVEC
	bcs	nomouse
	lea	s_hello(pc),a0
	bsr	message
.loop:
	bsr	getevent
	bcs	.tick
	bsr	mouseevent
	bra	.loop
.tick:
	move.b	IO_TICKS,d0		; 60 times a second: the playing position
	cmp.b	lasttick,d0
	beq	.key
	move.b	d0,lasttick
	bsr	playtick
.key:
	tst.b	quitreq
	bne	.quit
	tst.b	IO_KEYQ_SIZE
	beq	.loop
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	keycmd
	bra	.loop
.quit:
	clr.b	IO_SND_ON
	moveq	#MOUSE_OFF,d0
	jsr	SYSVEC
	moveq	#MOUSE_CALLBACK,d0
	sub.l	a0,a0
	jsr	SYSVEC
	moveq	#MOUSE_SHOW,d0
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
	move.l	oldsp,sp
	movem.l	(sp)+,d0-d7/a0-a6
	rts

nomouse:
	clr.b	IO_SND_ON
	lea	s_nomouse(pc),a0
	bsr	message
.w:
	tst.b	IO_KEYQ_SIZE
	beq	.w
	bra	exit

; ---- the mouse ---------------------------------------------------------------------------

; the callback (interrupt time): D0 = the event, D1 = x, D2 = y, D3 = the button. Into
; the ring: a move behind a move replaces it; a press or release replaces the newest move
; if the ring is full
callback:
	move.w	rhead,d4
	cmp.w	rtail,d4
	beq	.add
	move.w	d4,d5
	subq.w	#1,d5
	and.w	#RINGN-1,d5
	lsl.w	#3,d5
	lea	ring,a0
	cmp.w	#3,(a0,d5.w)
	bne	.add
	cmp.w	#3,d0
	beq	.over
	move.w	d4,d6
	addq.w	#1,d6
	and.w	#RINGN-1,d6
	cmp.w	rtail,d6
	bne	.add
.over:
	adda.w	d5,a0
	bra	.store
.add:
	move.w	d4,d5
	addq.w	#1,d5
	and.w	#RINGN-1,d5
	cmp.w	rtail,d5
	beq	.full
	lea	ring,a0
	lsl.w	#3,d4
	adda.w	d4,a0
	bsr	.store
	move.w	d5,rhead
.full:
	rts
.store:
	move.w	d0,(a0)+
	move.w	d3,(a0)+
	move.w	d1,(a0)+
	move.w	d2,(a0)
	rts

; the next event: D0 = the event, D1 = x, D2 = y, D3 = the button, carry clear; carry
; set if there's none
getevent:
	move.w	rtail,d4
	cmp.w	rhead,d4
	beq	.none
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

flushevents:
	move.w	rhead,rtail
	clr.w	dragging
	rts

; an event: D0 = 1 press, 2 release, 3 move; D1 = x, D2 = y, D3 = the button
mouseevent:
	bsr	slotp
	cmp.w	#2,d0
	bne	.notrel
	clr.w	dragging
	rts
.notrel:
	cmp.w	#3,d0
	bne	.press
	tst.w	dragging		; a move: the drag goes on
	beq	.r
	bsr	xpos
	cmp.l	SL_B(a5),d0
	beq	.r
	move.l	d0,SL_B(a5)
	bra	showsel
.press:
	cmp.w	#VIEWY,d2
	blo	.tabs
	cmp.w	#VIEWY+VIEWH,d2
	bhs	.ov
	bsr	xpos			; the waveform: left selects, right extends
	cmp.w	#1,d3
	bne	.ext
	move.l	d0,SL_A(a5)
	move.w	#1,dragging
.ext:
	move.l	d0,SL_B(a5)
	bra	showsel
.ov:
	cmp.w	#OVY-2,d2
	blo	.r
	cmp.w	#OVY+10,d2
	bhs	.btn
	bra	overclick
.tabs:
	moveq	#0,d0			; a tab: x / 120
	move.w	d1,d0
	divu	#120,d0
	cmp.w	#4,d0
	bhs	.r
	bra	switchslot
.btn:
	sub.w	#BTNY,d2		; a button: the row (21 apart), the column (60 apart)
	bmi	.r
	moveq	#0,d0
	move.w	d2,d0
	divu	#21,d0
	cmp.w	#3,d0
	bhs	.r
	swap	d0
	cmp.w	#18,d0			; (between the rows)
	bhs	.r
	swap	d0
	moveq	#0,d4
	move.w	d1,d4
	divu	#53,d4
	cmp.w	#9,d4
	bhs	.r
	cmp.w	#8,d4			; (the 9th column: LOOP, ROOT)
	beq	.c9
	lsl.w	#3,d0
	add.w	d4,d0
	bra	command
.c9:	cmp.w	#2,d0
	bhs	.r
	add.w	#24,d0
	bra	command
.r:
	rts

; D0 = the position at x = D1 in the view (0 .. the length)
xpos:
	movem.l	d1-d2,-(sp)
	cmp.w	#480,d1
	blo	.x
	move.w	#479,d1
	tst.w	d1
	bpl	.x
	moveq	#0,d1
.x:
	moveq	#0,d0
	move.w	d1,d0
	move.w	SL_ZOOM(a5),d2
	lsl.l	d2,d0
	add.l	SL_VIEW(a5),d0
	cmp.l	SL_LEN(a5),d0
	bls	.r
	move.l	SL_LEN(a5),d0
.r:
	movem.l	(sp)+,d1-d2
	rts

; a click on the overview at x = D1: the view centered there
overclick:
	move.l	SL_LEN(a5),d0
	beq	.r
	bsr	ovscale			; D2: samples a column
	moveq	#0,d0
	move.w	d1,d0
	mulu	d2,d0
	move.l	#240,d1
	move.w	SL_ZOOM(a5),d2
	lsl.l	d2,d1
	sub.l	d1,d0
	bpl	.v
	moveq	#0,d0
.v:
	move.l	d0,SL_VIEW(a5)
	bsr	clampview
	move.w	#1,cachedirty
	bra	showall
.r:
	rts

; ---- commands ----------------------------------------------------------------------------

; a key D0
keycmd:
	bsr	upper
	cmp.b	#'1',d0
	blo	.n
	cmp.b	#'4',d0
	bhi	.n
	sub.b	#'1',d0
	ext.w	d0
	bra	switchslot
.n:
	cmp.b	#8,d0			; the arrows: scroll
	bne	.r1
	moveq	#-1,d0
	bra	scroll
.r1:
	cmp.b	#11,d0
	bne	.r2
	moveq	#1,d0
	bra	scroll
.r2:
	cmp.b	#127,d0			; Delete
	bne	.r3
	moveq	#5,d0
	bra	command
.r3:
	cmp.b	#'=',d0			; (+ without shift)
	bne	.r4
	moveq	#'+',d0
.r4:
	lea	keys(pc),a0		; a button's key
	moveq	#0,d1
.k:
	move.b	(a0,d1.w),d2
	beq	.x
	cmp.b	d2,d0
	beq	.got
	addq.w	#1,d1
	bra	.k
.got:
	move.w	d1,d0
	bra	command
.x:
	rts

; button D0
command:
	cmp.w	#NBUTTONS,d0
	bhs	.x
	bsr	slotp
	lsl.w	#2,d0
	lea	cmdtab(pc),a0
	move.l	(a0,d0.w),a0
	jmp	(a0)
.x:
	rts

cmdtab:
	dc.l	c_play,c_stop,c_cut,c_copy,c_paste,c_delete,c_all,c_fit
	dc.l	c_new,c_load,c_save,c_rate,c_zoomin,c_zoomout,c_silence,c_quit
	dc.l	c_wave,c_wave,c_wave,c_wave,c_wave,c_pitch,c_volume,c_generate
	dc.l	c_loop,c_root

; A5 = the current sound
slotp:
	move.l	d0,-(sp)
	lea	slots,a5
	move.w	cur,d0
	mulu	#SLSZ,d0
	adda.l	d0,a5
	move.l	(sp)+,d0
	rts

; D0 = the selection's start, D1 = its end (D0 = D1: none, a cursor)
selrange:
	move.l	SL_A(a5),d0
	move.l	SL_B(a5),d1
	cmp.l	d1,d0
	bls	.r
	exg	d0,d1
.r:
	rts

switchslot:
	cmp.w	cur,d0
	beq	.r
	bsr	stopplay
	move.w	d0,cur
	bsr	slotp
	move.w	#1,cachedirty
	bsr	drawtabs
	bsr	showall
	bra	clearmsg
.r:
	rts

; scroll D0 (-1, 1) a quarter of the view
scroll:
	move.l	#120,d1
	move.w	SL_ZOOM(a5),d2
	lsl.l	d2,d1
	tst.w	d0
	bpl	.r
	neg.l	d1
.r:
	add.l	d1,SL_VIEW(a5)
	bpl	.c
	clr.l	SL_VIEW(a5)
.c:
	bsr	clampview
	move.w	#1,cachedirty
	bra	showall

; the view within the sound: no further than its last screenful
clampview:
	movem.l	d0-d2,-(sp)
	move.l	#480,d1
	move.w	SL_ZOOM(a5),d2
	lsl.l	d2,d1
	move.l	SL_LEN(a5),d0
	sub.l	d1,d0			; the last view
	bpl	.p
	moveq	#0,d0
.p:
	cmp.l	SL_VIEW(a5),d0
	bhs	.r
	move.l	d0,SL_VIEW(a5)
.r:
	movem.l	(sp)+,d0-d2
	rts

c_play:
	tst.w	playing			; (Space: play, or stop)
	bne	c_stop
	tst.l	SL_LEN(a5)
	beq	nothing
	bsr	selrange		; the selection, or all of it
	cmp.l	d0,d1
	bne	.p
	moveq	#0,d0
	move.l	SL_LEN(a5),d1
.p:
	move.l	SL_BASE(a5),d2		; start, end
	add.l	d2,d0
	add.l	d2,d1
	subq.l	#1,d1
	move.l	d1,d3
	move.l	d0,d2
	moveq	#0,d1
	bsr	setreg
	move.l	d3,d2
	moveq	#1,d1
	bsr	setreg
	moveq	#0,d2			; no loop, the middle, no filter
	moveq	#2,d1
	bsr	setreg
	moveq	#3,d1
	bsr	setreg
	moveq	#6,d1
	bsr	setreg
	moveq	#7,d1
	bsr	setreg
	moveq	#0,d2			; the rate (up to 28000), full volume
	move.w	SL_RATE(a5),d2
	cmp.l	#28000,d2
	bls	.rt
	move.l	#28000,d2
.rt:
	moveq	#4,d1
	bsr	setreg
	move.l	#$ffff,d2
	moveq	#5,d1
	bsr	setreg
	move.b	#0,IO_SND_TRIGGER
	move.w	#1,playing
	rts

c_stop:
	bsr	stopplay
	rts

stopplay:
	move.b	#0,IO_SND_OFF
	clr.w	playing
	bra	clearmark

c_copy:
	bsr	selrange
	sub.l	d0,d1
	beq	nosel
	cmp.l	#CLIPMAX,d1
	bhi	clipfull
	move.l	SL_BASE(a5),a0
	adda.l	d0,a0
	move.l	a0,d0
	move.l	#CLIP,d2
	move.l	d1,cliplen
	move.w	SL_RATE(a5),cliprate
	bsr	dmacopy			; D0 -> D2, D1 bytes
	move.l	cliplen,d0
	lea	s_copied(pc),a0
	bra	msgnum

c_cut:
	bsr	selrange
	sub.l	d0,d1
	beq	nosel
	cmp.l	#CLIPMAX,d1
	bhi	clipfull
	bsr	c_copy
	bsr	cutsel
	bra	edited

c_delete:
	bsr	selrange
	cmp.l	d0,d1
	beq	nosel
	bsr	cutsel
	bra	edited

; take the selection out of the sound
cutsel:
	movem.l	d0-d3,-(sp)
	bsr	selrange
	move.l	d1,d3
	sub.l	d0,d3			; D3: its size
	move.l	d0,SL_A(a5)		; (the cursor where it was)
	move.l	d0,SL_B(a5)
	move.l	SL_BASE(a5),d2
	add.l	d2,d0			; D2: to its start
	exg	d0,d2
	add.l	d1,d0			; D0: from its end
	sub.l	SL_LEN(a5),d1		; D1: the rest, from its end to the sound's
	neg.l	d1
	bsr	dmacopy
	sub.l	d3,SL_LEN(a5)
	move.l	SL_A(a5),d0		; (the loop goes with the samples)
	move.l	d3,d1
	bsr	loopdel
	movem.l	(sp)+,d0-d3
	rts

; the loop when the D1 samples at position D0 go: a position past them moves back, one
; inside them to D0; a loop left empty goes
loopdel:
	movem.l	d2-d3,-(sp)
	tst.l	SL_LE(a5)
	beq	.r
	move.l	d0,d3			; D3: past them
	add.l	d1,d3
	move.l	SL_LS(a5),d2
	bsr	.p
	move.l	d2,SL_LS(a5)
	move.l	SL_LE(a5),d2
	bsr	.p
	move.l	d2,SL_LE(a5)
	cmp.l	SL_LS(a5),d2
	bhi	.r
	clr.l	SL_LS(a5)
	clr.l	SL_LE(a5)
.r:	movem.l	(sp)+,d2-d3
	rts
.p:	cmp.l	d3,d2
	blo	.in
	sub.l	d1,d2
	rts
.in:	cmp.l	d0,d2
	bls	.k
	move.l	d0,d2
.k:	rts

; the loop when D1 samples go in at position D0: a position past D0 moves on
loopins:
	tst.l	SL_LE(a5)
	beq	.r
	cmp.l	SL_LS(a5),d0
	bhs	.e
	add.l	d1,SL_LS(a5)
.e:	cmp.l	SL_LE(a5),d0
	bhs	.r
	add.l	d1,SL_LE(a5)
.r:	rts

c_paste:
	move.l	cliplen,d3
	beq	clipempty
	bsr	selrange		; the new length: no more than the most
	move.l	SL_LEN(a5),d2
	sub.l	d1,d2
	add.l	d0,d2
	add.l	d3,d2
	cmp.l	#MAXLEN,d2
	bhi	toolong
	tst.l	SL_LEN(a5)		; (an empty sound takes the clipboard's rate)
	bne	.c
	move.w	cliprate,SL_RATE(a5)
.c:
	cmp.l	d0,d1
	beq	.ins
	bsr	cutsel			; the selection goes
.ins:
	move.l	SL_A(a5),d4		; the rest up, to make room
	move.l	SL_BASE(a5),a0
	move.l	a0,d0
	add.l	d4,d0
	move.l	d0,d2
	add.l	d3,d2
	move.l	SL_LEN(a5),d1
	sub.l	d4,d1
	bsr	dmacopy
	move.l	#CLIP,d0		; the clipboard in
	move.l	SL_BASE(a5),d2
	add.l	d4,d2
	move.l	d3,d1
	bsr	dmacopy
	add.l	d3,SL_LEN(a5)
	move.l	d4,d0			; (the loop moves with the samples after it)
	move.l	d3,d1
	bsr	loopins
	move.l	d4,SL_A(a5)		; the pasted part selected
	add.l	d3,d4
	move.l	d4,SL_B(a5)
	bra	edited

c_all:
	tst.l	SL_LEN(a5)
	beq	nothing
	clr.l	SL_A(a5)
	move.l	SL_LEN(a5),SL_B(a5)
	bra	showsel

; the zoom that shows all of it
c_fit:
	moveq	#0,d2
	move.l	#480,d1
.z:
	cmp.l	SL_LEN(a5),d1
	bhs	.ok
	addq.w	#1,d2
	add.l	d1,d1
	cmp.w	#12,d2
	blo	.z
.ok:
	move.w	d2,SL_ZOOM(a5)
	clr.l	SL_VIEW(a5)
	move.w	#1,cachedirty
	bra	showall

c_zoomin:
	moveq	#-1,d0
	bra	zoom
c_zoomout:
	moveq	#1,d0
zoom:
	move.w	SL_ZOOM(a5),d2		; (the middle stays where it is)
	add.w	d0,d2
	bmi	.r
	cmp.w	#12,d2
	bhi	.r
	move.l	#240,d1
	move.w	SL_ZOOM(a5),d3
	lsl.l	d3,d1
	add.l	SL_VIEW(a5),d1		; the middle
	move.w	d2,SL_ZOOM(a5)
	move.l	#240,d3
	lsl.l	d2,d3
	sub.l	d3,d1
	bpl	.v
	moveq	#0,d1
.v:
	move.l	d1,SL_VIEW(a5)
	bsr	clampview
	move.w	#1,cachedirty
	bra	showall
.r:
	rts

c_silence:
	bsr	selrange
	sub.l	d0,d1
	beq	nosel
	add.l	SL_BASE(a5),d0
	moveq	#0,d2
	bsr	dmafill			; D0: where, D1 bytes of D2
	bra	edited

c_new:
	bsr	asklose
	bcs	cancelled
	move.l	#1000,d0		; the length, in ms
	lea	s_asklen(pc),a0
	bsr	asknum
	bcs	cancelled
	cmp.l	#65535,d0
	bhi	badnum
	move.w	SL_RATE(a5),d1		; samples: ms / 1000 x rate + (ms mod 1000) x rate / 1000
	divu	#1000,d0
	move.l	d0,d2
	swap	d2			; (the remainder)
	mulu	d1,d0
	mulu	d1,d2
	divu	#1000,d2
	and.l	#$ffff,d2
	add.l	d2,d0
	cmp.l	#MAXLEN,d0
	bls	.l
	move.l	#MAXLEN,d0
.l:
	bsr	stopplay
	move.l	d0,SL_LEN(a5)
	move.l	d0,d1
	move.l	SL_BASE(a5),d0
	moveq	#0,d2
	bsr	dmafill
	clr.l	SL_A(a5)
	clr.l	SL_B(a5)
	clr.w	SL_DIRTY(a5)
	clr.l	SL_LS(a5)		; no loop, the root C-4
	clr.l	SL_LE(a5)
	move.w	#60,SL_ROOT(a5)
	lea	s_untitled(pc),a1
	lea	SL_NAME(a5),a0
	bsr	strcpy
	bsr	c_fit
	bsr	drawtabs
	lea	s_new(pc),a0
	bra	message

c_load:
	bsr	asklose
	bcs	cancelled
	bsr	askname
	bcs	cancelled
	bsr	stopplay
	lea	s_loading(pc),a0
	bsr	message
	bsr	readfile		; D0: its size
	bcs	.mli
	tst.l	d4
	bne	.big
	bsr	parsesnd		; the samples, at the start of the sound's memory
	bcs	.bad
	move.l	d0,SL_LEN(a5)
	clr.l	SL_A(a5)
	clr.l	SL_B(a5)
	clr.w	SL_DIRTY(a5)
	bsr	setname
	bsr	c_fit
	bsr	drawtabs
	move.l	SL_LEN(a5),d0
	lea	s_loaded(pc),a0
	tst.w	rawfile
	beq	msgnum
	lea	s_raw(pc),a0
	bra	msgnum
.mli:
	bsr	.empty
	bra	mlierror
.big:
	bsr	.empty
	bra	bigfile
.bad:
	bsr	.empty
	bra	badfile
; (a failed load: what was there is gone, the sound is empty)
.empty:
	move.l	d0,-(sp)
	clr.l	SL_LEN(a5)
	clr.l	SL_A(a5)
	clr.l	SL_B(a5)
	clr.l	SL_VIEW(a5)
	clr.w	SL_DIRTY(a5)
	clr.b	SL_NAME(a5)
	clr.l	SL_LS(a5)
	clr.l	SL_LE(a5)
	move.w	#60,SL_ROOT(a5)
	move.w	#1,cachedirty
	bsr	drawtabs
	bsr	showall
	move.l	(sp)+,d0
	rts

c_save:
	tst.l	SL_LEN(a5)
	beq	nothing
	bsr	askname
	bcs	cancelled
	bsr	stopplay
	lea	s_saving(pc),a0
	bsr	message
	bsr	writefile
	bcs	mlierror
	clr.w	SL_DIRTY(a5)
	bsr	setname
	bsr	drawtabs
	lea	s_saved(pc),a0
	bra	message

c_rate:
	moveq	#0,d0
	move.w	SL_RATE(a5),d0
	lea	s_askrate(pc),a0
	bsr	asknum
	bcs	cancelled
	cmp.l	#1000,d0
	blo	badnum
	cmp.l	#28000,d0
	bhi	badnum
	move.w	d0,SL_RATE(a5)
	move.w	#1,SL_DIRTY(a5)
	bsr	drawtabs
	bsr	drawinfo
	bra	clearmsg

c_quit:
	lea	s_quit(pc),a0
	lea	slots,a1		; anything not saved?
	moveq	#3,d0
.d:
	tst.w	SL_DIRTY(a1)
	beq	.n
	lea	s_quitlose(pc),a0
.n:
	lea	SLSZ(a1),a1
	dbra	d0,.d
	bsr	askyn
	bcs	cancelled
	st	quitreq
	rts

c_wave:
	move.w	d0,d1			; (the command x 4)
	lsr.w	#2,d1
	sub.w	#16,d1
	move.w	d1,wave
	bra	drawbuttons

c_pitch:
	moveq	#0,d0
	move.w	pitch,d0
	lea	s_askpitch(pc),a0
	bsr	asknum
	bcs	cancelled
	tst.l	d0
	beq	badnum
	cmp.l	#14000,d0
	bhi	badnum
	move.w	d0,pitch
	bsr	drawbuttons
	bra	clearmsg

; LOOP: the selection becomes the sound's loop (with none: no loop), saved in its SND file
c_loop:
	tst.l	SL_LEN(a5)
	beq	nothing
	bsr	selrange
	move.w	#1,SL_DIRTY(a5)
	cmp.l	d0,d1
	beq	.off
	move.l	d0,SL_LS(a5)
	move.l	d1,SL_LE(a5)
	bsr	drawtabs
	bsr	showall
	lea	strbuf,a0		; "LOOP: a-b"
	lea	s_loopis(pc),a1
	bsr	strcpy
	move.l	SL_LS(a5),d1
	bsr	putdec
	move.b	#'-',(a0)+
	move.l	SL_LE(a5),d1
	bsr	putdec
	lea	strbuf,a0
	bra	message
.off:	clr.l	SL_LS(a5)
	clr.l	SL_LE(a5)
	bsr	drawtabs
	bsr	showall
	lea	s_noloop(pc),a0
	bra	message

; ROOT: the sound's root note (MIDI, 60 is C-4), saved in its SND file
c_root:
	tst.l	SL_LEN(a5)
	beq	nothing
	moveq	#0,d0
	move.w	SL_ROOT(a5),d0
	lea	s_askroot(pc),a0
	bsr	asknum
	bcs	cancelled
	cmp.l	#12,d0
	blo	badnum
	cmp.l	#127,d0
	bhi	badnum
	move.w	d0,SL_ROOT(a5)
	move.w	#1,SL_DIRTY(a5)
	bsr	drawtabs
	bsr	drawbuttons
	bra	clearmsg

c_volume:
	moveq	#0,d0
	move.w	volume,d0
	lea	s_askvol(pc),a0
	bsr	asknum
	bcs	cancelled
	cmp.l	#100,d0
	bhi	badnum
	move.w	d0,volume
	bsr	drawbuttons
	bra	clearmsg

; the selection becomes the wave, at the pitch and volume
c_generate:
	bsr	selrange
	sub.l	d0,d1
	beq	nosel
	moveq	#0,d2			; the pitch must be under half the rate
	move.w	pitch,d2
	add.l	d2,d2
	moveq	#0,d3
	move.w	SL_RATE(a5),d3
	cmp.l	d3,d2
	bhs	highpitch
	movem.l	d0-d1,-(sp)
	bsr	voltable		; voltab: each sample value x the volume
	move.l	(sp)+,d0
	move.l	SL_BASE(a5),a0
	adda.l	d0,a0
	moveq	#0,d2			; the step: pitch x 65536 / rate (16 bit phase)
	move.w	pitch,d2
	swap	d2
	divu	d3,d2
	and.l	#$ffff,d2
	move.l	(sp)+,d1		; D1: samples
	moveq	#0,d3			; D3: the phase
	lea	voltab+128,a1
	lea	sine(pc),a2
	move.w	wave,d5
.l:
	move.w	d3,d0			; the wave at this phase: D0 = -128 .. 127
	cmp.w	#0,d5
	bne	.sq
	lsr.w	#8,d0			; sine
	move.b	(a2,d0.w),d0
	bra	.v
.sq:
	cmp.w	#1,d5
	bne	.sw
	moveq	#127,d4			; square
	tst.w	d0
	bpl	.sq1
	moveq	#-127,d4
.sq1:
	move.b	d4,d0
	bra	.v
.sw:
	cmp.w	#2,d5
	bne	.tr
	lsr.w	#8,d0			; saw: rising
	sub.b	#128,d0
	bra	.v
.tr:
	cmp.w	#3,d5
	bne	.no
	lsr.w	#7,d0			; triangle: up, then down
	cmp.w	#256,d0
	blo	.tu
	move.w	#383,d4
	sub.w	d0,d4
	move.b	d4,d0
	bra	.v
.tu:
	sub.w	#128,d0
	bra	.v
.no:
	move.b	d0,IO_RANDBYTE		; noise (writing it makes a new random byte)
	move.b	IO_RANDBYTE,d0
.v:
	ext.w	d0
	move.b	(a1,d0.w),(a0)+		; times the volume
	add.w	d2,d3
	subq.l	#1,d1
	bne	.l
	bra	edited

; voltab: the value for each sample -128 .. 127 (at +0 .. +255), times volume / 100
voltable:
	lea	voltab,a0
	move.w	#-128,d0
.l:
	move.w	d0,d1
	muls	volume,d1
	divs	#100,d1
	move.b	d1,(a0)+
	addq.w	#1,d0
	cmp.w	#128,d0
	blt	.l
	rts

; a change made: the sound is dirty, everything drawn again
edited:
	move.w	#1,SL_DIRTY(a5)
	bsr	clampview
	move.w	#1,cachedirty
	bsr	drawtabs
	bsr	showall
	bra	clearmsg

nothing:
	lea	s_nothing(pc),a0
	bra	message
nosel:
	lea	s_nosel(pc),a0
	bra	message
clipempty:
	lea	s_clipempty(pc),a0
	bra	message
clipfull:
	lea	s_clipfull(pc),a0
	bra	message
toolong:
	lea	s_toolong(pc),a0
	bra	message
badnum:
	lea	s_badnum(pc),a0
	bra	message
highpitch:
	lea	s_high(pc),a0
	bra	message
cancelled:
	bra	clearmsg
bigfile:
	lea	s_big(pc),a0
	bra	message
badfile:
	lea	s_badfile(pc),a0
	bra	message

; the MLI error D0.B: "MLI ERROR $xx"
mlierror:
	lea	strbuf,a0
	lea	s_mlierr(pc),a1
	bsr	strcpy
	moveq	#0,d1
	move.b	d0,d1
	moveq	#2,d2
	bsr	puthex
	lea	strbuf,a0
	bra	message

; ---- files -------------------------------------------------------------------------------

; the sound's name from the file name (what follows the last "/", 16 characters at most)
setname:
	lea	name,a0
	move.l	a0,a1
.l:
	move.b	(a0)+,d0
	beq	.e
	cmp.b	#'/',d0
	bne	.l
	move.l	a0,a1
	bra	.l
.e:
	lea	SL_NAME(a5),a0
	moveq	#15,d0
.c:
	move.b	(a1)+,(a0)+
	dbeq	d0,.c
	clr.b	(a0)
	rts

; read the file named in path into the sound's memory: D0 = its size, carry clear (D4
; nonzero: it didn't all fit); carry set, D0 = the MLI error
readfile:
	movem.l	d1-d3/d5-d6/a0/a6,-(sp)
	lea	path,a0
	move.l	a0,d0
	lea	p_open+1,a0
	bsr	stle24
	MLICALL	$c8,p_open		; OPEN
	bne	.err
	move.b	p_open+7,p_rw+1
	move.b	p_open+7,p_close+1
	moveq	#0,d3			; D3: read so far
	moveq	#0,d4
.r:
	move.l	#MAXLEN,d1		; READ up to 32K at a time, never past the sound's memory
	sub.l	d3,d1
	beq	.full
	cmp.l	#$8000,d1
	bls	.r1
	move.l	#$8000,d1
.r1:
	move.l	SL_BASE(a5),d0
	add.l	d3,d0
	bsr	.read
	beq	.eof
	add.l	d0,d3
	bra	.r
.full:
	move.l	#zero2,d0		; full: is there more? (then it's too big)
	moveq	#1,d1
	bsr	.read
	beq	.eof
	moveq	#1,d4
.eof:
	MLICALL	$cc,p_close		; CLOSE
	move.l	d3,d0
	movem.l	(sp)+,d1-d3/d5-d6/a0/a6
	andi	#$fe,ccr
	rts
.cerr:
	addq.l	#4,sp			; (.read's return)
	move.l	d0,-(sp)
	MLICALL	$cc,p_close
	move.l	(sp)+,d0
.err:
	movem.l	(sp)+,d1-d3/d5-d6/a0/a6
	ori	#1,ccr
	rts
; READ D1 bytes to D0: D0 = how many it read (Z set: none, the end of the file); an
; error goes to .cerr
.read:
	lea	p_rw+2,a0
	bsr	stle24
	move.w	d1,d0
	lea	p_rw+5,a0
	bsr	stle
	MLICALL	$ca,p_rw
	cmp.b	#$4c,d0			; (the end of the file)
	beq	.none
	tst.b	d0
	bne	.cerr
	moveq	#0,d0			; how many it read
	move.b	p_rw+8,d0
	lsl.w	#8,d0
	move.b	p_rw+7,d0
	tst.l	d0
	rts
.none:
	moveq	#0,d0
	rts

; the sound file read (D0 bytes at the sound's start) as 8 bit samples there: D0 = how
; many, carry clear; carry set: not a sound file this can read. An AIFF file (FORM AIFF,
; a COMM and an SSND chunk; 8 or 16 bit, mono or stereo) gives its own rate; anything
; else is taken as raw 8 bit unsigned samples (rawfile set; the rate stays)
parsesnd:
	movem.l	d1-d7/a0-a4,-(sp)
	clr.w	rawfile
	move.l	SL_BASE(a5),a0
	move.l	d0,d7			; D7: the file's size
	cmp.l	#12,d7
	blo	.raw
	cmp.l	#'FORM',(a0)
	bne	.raw
	cmp.l	#'AIFF',8(a0)
	bne	.bad
	lea	12(a0),a1		; the chunks
	lea	(a0,d7.l),a3		; (the end)
	sub.l	a2,a2			; A2: COMM's data
	moveq	#0,d6			; D6: SSND's data
	moveq	#0,d5			; D5: INST's data (markp: MARK's)
	clr.l	markp
.ch:
	lea	8(a1),a4
	cmpa.l	a3,a4
	bhi	.chend
	move.l	4(a1),d0		; the chunk's size
	cmp.l	#'COMM',(a1)
	bne	.c2
	move.l	a4,a2
.c2:
	cmp.l	#'SSND',(a1)
	bne	.c4
	move.l	a4,d6
.c4:	cmp.l	#'INST',(a1)
	bne	.c5
	move.l	a4,d5
.c5:	cmp.l	#'MARK',(a1)
	bne	.c3
	move.l	a4,markp
.c3:
	addq.l	#1,d0			; the next chunk (sizes are padded to even)
	and.l	#-2,d0
	adda.l	d0,a4
	move.l	a4,a1
	bra	.ch
.chend:
	move.l	a2,d0
	beq	.bad
	tst.l	d6
	beq	.bad
	move.w	(a2),d1			; the channels: 1 or 2
	beq	.bad
	cmp.w	#2,d1
	bhi	.bad
	move.l	2(a2),d2		; the frames
	move.w	6(a2),d3		; the bits: up to 16
	beq	.bad
	cmp.w	#16,d3
	bhi	.bad
	moveq	#0,d4			; D4: log2 of a frame's bytes (0-2), D1: its bytes
	cmp.w	#8,d3
	bls	.b8
	addq.w	#1,d4
.b8:
	cmp.w	#2,d1
	bne	.c1
	addq.w	#1,d4
.c1:
	moveq	#1,d1
	lsl.w	d4,d1
	move.l	a2,a1			; the rate
	bsr	getext
	cmp.l	#1000,d0		; (1000 at least)
	bhs	.rt
	move.l	#1000,d0
.rt:
	move.w	d0,SL_RATE(a5)
	move.l	d6,a1			; the samples: + 8 + the offset
	add.l	(a1),d6
	addq.l	#8,d6
	move.l	a3,d0			; the frames there are, at most
	sub.l	d6,d0
	bmi	.bad
	lsr.l	d4,d0
	cmp.l	d0,d2
	bls	.f2
	move.l	d0,d2
.f2:
	move.w	#60,SL_ROOT(a5)		; the root note and the loop: INST's (before the
	clr.l	SL_LS(a5)		; samples go over the chunks)
	clr.l	SL_LE(a5)
	tst.l	d5
	beq	.noinst
	move.l	d5,a1
	moveq	#0,d0
	move.b	(a1),d0
	bmi	.r0
	move.w	d0,SL_ROOT(a5)
.r0:	tst.w	8(a1)			; (the sustain loop's mode: 0 none)
	beq	.noinst
	move.w	10(a1),d0		; its markers
	bsr	findmark
	bcs	.noinst
	move.l	d0,d3
	move.w	12(a1),d0
	bsr	findmark
	bcs	.noinst
	cmp.l	d2,d0			; (inside the sound, and not empty)
	bhi	.noinst
	cmp.l	d0,d3
	bhs	.noinst
	move.l	d3,SL_LS(a5)
	move.l	d0,SL_LE(a5)
.noinst:
	move.l	d6,a1			; each frame's first byte (its first channel's high byte)
	move.l	a0,a2
	move.l	d2,d0
	beq	.done
.cp:
	move.b	(a1),(a2)+
	adda.w	d1,a1
	subq.l	#1,d0
	bne	.cp
.done:
	move.l	d2,d0
	movem.l	(sp)+,d1-d7/a0-a4
	andi	#$fe,ccr
	rts
.raw:
	move.w	#1,rawfile		; raw: unsigned, 128 the middle
	move.l	d7,d0
	beq	.rd
.rl:
	eor.b	#$80,(a0)+
	subq.l	#1,d0
	bne	.rl
.rd:
	move.l	d7,d0
	movem.l	(sp)+,d1-d7/a0-a4
	andi	#$fe,ccr
	rts
.bad:
	movem.l	(sp)+,d1-d7/a0-a4
	ori	#1,ccr
	rts

; D0.L = the position of MARK's marker D0.W: carry set if there's none
findmark:
	movem.l	d1-d2/a0,-(sp)
	move.l	markp,a0
	move.l	a0,d1
	beq	.no
	move.w	(a0)+,d2
	beq	.no
	subq.w	#1,d2
.m:	cmp.w	(a0),d0
	beq	.yes
	moveq	#0,d1			; the next: id, position, then its name (a counted string
	move.b	6(a0),d1		; padded to even)
	addq.w	#2,d1
	and.w	#-2,d1
	lea	6(a0,d1.w),a0
	dbra	d2,.m
.no:	movem.l	(sp)+,d1-d2/a0
	ori	#1,ccr
	rts
.yes:	move.l	2(a0),d0
	movem.l	(sp)+,d1-d2/a0
	andi	#$fe,ccr
	rts

; D0 = the 80 bit IEEE extended number at A1 + 8 (COMM's rate) as an integer (0-65535; out of range: 22050)
getext:
	movem.l	d1-d2,-(sp)
	move.w	8(a1),d1		; (COMM's rate: 8 bytes in)
	and.w	#$7fff,d1
	sub.w	#16383,d1		; the exponent
	bmi	.bad
	cmp.w	#15,d1
	bhi	.bad
	move.l	10(a1),d0		; the mantissa's top 32 bits
	moveq	#31,d2
	sub.w	d1,d2
	lsr.l	d2,d0
	movem.l	(sp)+,d1-d2
	rts
.bad:
	move.l	#22050,d0
	movem.l	(sp)+,d1-d2
	rts

; write the sound to the file named in path, as AIFF (file type $D8, aux type $0000):
; carry set, D0 = the MLI error if it failed
writefile:
	movem.l	d1-d6/a0-a1/a6,-(sp)
	lea	HDR,a0			; the header: FORM AIFF, COMM, then SSND's start
	move.l	SL_LEN(a5),d1
	move.l	#'FORM',(a0)+
	moveq	#82,d0			; hdrlen: the header's size (with MARK and INST)
	tst.l	SL_LE(a5)
	beq	.h
	moveq	#108,d0
.h:	move.l	d0,hdrlen
	move.l	d1,d0			; the header + the samples (padded to even) - 8
	addq.l	#1,d0
	and.l	#-2,d0
	add.l	hdrlen,d0
	subq.l	#8,d0
	move.l	d0,(a0)+
	move.l	#'AIFF',(a0)+
	move.l	#'COMM',(a0)+
	move.l	#18,(a0)+
	move.w	#1,(a0)+		; 1 channel
	move.l	d1,(a0)+		; the frames
	move.w	#8,(a0)+		; 8 bits
	moveq	#0,d0			; the rate, 80 bit extended
	move.w	SL_RATE(a5),d0
	bsr	putext
	tst.l	SL_LE(a5)
	beq	.i
	move.l	#'MARK',(a0)+		; the loop's markers: 1 its start, 2 its end
	move.l	#18,(a0)+
	move.w	#2,(a0)+
	move.w	#1,(a0)+
	move.l	SL_LS(a5),(a0)+
	clr.w	(a0)+			; (no name)
	move.w	#2,(a0)+
	move.l	SL_LE(a5),(a0)+
	clr.w	(a0)+
.i:	move.l	#'INST',(a0)+		; the root note, the loop as the sustain loop
	move.l	#20,(a0)+
	move.b	SL_ROOT+1(a5),(a0)+
	clr.b	(a0)+			; no detune
	clr.b	(a0)+			; notes 0-127, velocities 1-127
	move.b	#127,(a0)+
	move.b	#1,(a0)+
	move.b	#127,(a0)+
	clr.w	(a0)+			; no gain
	moveq	#0,d0			; the sustain loop: forward, markers 1 to 2 (0: none)
	tst.l	SL_LE(a5)
	beq	.sl
	moveq	#1,d0
.sl:	move.w	d0,(a0)+
	move.w	#1,(a0)+
	move.w	#2,(a0)+
	clr.w	(a0)+			; no release loop
	clr.l	(a0)+
	move.l	#'SSND',(a0)+
	move.l	d1,d0
	addq.l	#8,d0
	move.l	d0,(a0)+
	clr.l	(a0)+			; offset, block size
	clr.l	(a0)+
	lea	path,a0
	move.l	a0,d0
	lea	p_destroy+1,a0
	bsr	stle24
	lea	p_create+1,a0
	bsr	stle24
	lea	p_open+1,a0
	bsr	stle24
	MLICALL	$c1,p_destroy		; DESTROY (an error: there was none)
	MLICALL	$c0,p_create		; CREATE: $D8, $0000
	bne	.err
	MLICALL	$c8,p_open		; OPEN
	bne	.err
	move.b	p_open+7,p_rw+1
	move.b	p_open+7,p_close+1
	move.l	#HDR,d0			; the header
	move.l	hdrlen,d1
	bsr	.write
	bne	.cerr
	move.l	SL_BASE(a5),d5		; the samples, 32K at a time
	move.l	SL_LEN(a5),d4
.w:
	move.l	d4,d1
	beq	.pad
	cmp.l	#$8000,d1
	bls	.w1
	move.l	#$8000,d1
.w1:
	move.l	d5,d0
	add.l	d1,d5
	sub.l	d1,d4
	bsr	.write
	bne	.cerr
	bra	.w
.pad:
	btst	#0,SL_LEN+3(a5)		; an odd length: a pad byte
	beq	.cl
	move.l	#zero,d0
	moveq	#1,d1
	bsr	.write
	bne	.cerr
.cl:
	MLICALL	$cc,p_close		; CLOSE
	bne	.err
	movem.l	(sp)+,d1-d6/a0-a1/a6
	andi	#$fe,ccr
	rts
.cerr:
	move.l	d0,-(sp)
	MLICALL	$cc,p_close
	move.l	(sp)+,d0
.err:
	movem.l	(sp)+,d1-d6/a0-a1/a6
	ori	#1,ccr
	rts
; WRITE D1 bytes from D0 (Z clear: an error, in D0)
.write:
	lea	p_rw+2,a0
	bsr	stle24
	move.w	d1,d0
	lea	p_rw+5,a0
	bsr	stle
	MLICALL	$cb,p_rw
	tst.b	d0
	rts

; the integer D0 (1-65535) at A0 as an 80 bit IEEE extended number; A0 moves past it
putext:
	movem.l	d1-d2,-(sp)
	moveq	#15,d1			; the top bit
.b:
	btst	d1,d0
	bne	.f
	subq.w	#1,d1
	bpl	.b
	clr.l	(a0)+			; (0)
	clr.l	(a0)+
	clr.w	(a0)+
	bra	.r
.f:
	move.w	#16383,d2
	add.w	d1,d2
	move.w	d2,(a0)+		; the exponent
	moveq	#31,d2
	sub.w	d1,d2
	lsl.l	d2,d0
	move.l	d0,(a0)+		; the mantissa
	clr.l	(a0)+
.r:
	movem.l	(sp)+,d1-d2
	rts

; ---- prompts -----------------------------------------------------------------------------

; the sound isn't saved: ask first. Carry set: no
asklose:
	tst.w	SL_DIRTY(a5)
	beq	.ok
	lea	s_lose(pc),a0
	bra	askyn
.ok:
	andi	#$fe,ccr
	rts

; question A0, Y or N: carry clear for Y
askyn:
	bsr	message
	bsr	flushevents
.k:
	tst.b	IO_KEYQ_SIZE
	beq	.k
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#'Y',d0
	bne	.no
	bsr	clearmsg
	andi	#$fe,ccr
	rts
.no:
	bsr	clearmsg
	ori	#1,ccr
	rts

; ask for a file name (into name, and path counted), starting as the sound's name.
; Carry set: cancelled, or empty
askname:
	lea	name,a1
	tst.b	SL_NAME(a5)
	beq	.k
	lea	SL_NAME(a5),a0		; (the name it has, unless it's UNTITLED)
	lea	s_untitled(pc),a2
.u:
	move.b	(a0)+,d0
	cmp.b	(a2)+,d0
	bne	.cp
	tst.b	d0
	bne	.u
	bra	.k
.cp:
	lea	SL_NAME(a5),a0
	move.l	a1,-(sp)
	exg	a0,a1
	bsr	strcpy
	move.l	(sp)+,a1
.k:
	lea	s_askname(pc),a0
	moveq	#40,d0
	moveq	#0,d1
	bsr	prompt
	bcs	.r
	lea	name,a0			; counted, in path
	lea	path+1,a1
	moveq	#0,d0
.l:
	move.b	(a0)+,(a1)+
	beq	.e
	addq.w	#1,d0
	bra	.l
.e:
	move.b	d0,path
	tst.w	d0
	bne	.ok
	ori	#1,ccr
.r:
	rts
.ok:
	andi	#$fe,ccr
	rts

; ask A0 for a number, starting as D0: D0 = the answer, carry clear; carry set: cancelled
asknum:
	movem.l	d1-d2/a0-a1,-(sp)
	move.l	a0,-(sp)
	lea	numtxt,a0		; the starting value, as text
	move.l	d0,d1
	bsr	putdec
	move.l	(sp)+,a0
	lea	numtxt,a1
	moveq	#7,d0
	moveq	#1,d1
	bsr	prompt
	bcs	.r
	lea	numtxt,a0
	moveq	#0,d0
	tst.b	(a0)
	beq	.no
.l:
	moveq	#0,d1
	move.b	(a0)+,d1
	beq	.ok
	sub.b	#'0',d1
	move.l	d0,d2			; x 10 + the digit
	lsl.l	#2,d0
	add.l	d2,d0
	add.l	d0,d0
	add.l	d1,d0
	bra	.l
.ok:
	movem.l	(sp)+,d1-d2/a0-a1
	andi	#$fe,ccr
	rts
.no:
	ori	#1,ccr
.r:
	movem.l	(sp)+,d1-d2/a0-a1
	rts

; prompt A0 on the message line; the answer (ending with 0, at most D0 characters, upper
; case; D1 nonzero: digits only) edited in A1, which holds what it starts as. Return:
; carry clear; Escape: carry set
prompt:
	movem.l	d0-d6/a0-a2,-(sp)
	move.l	a0,a2
	move.w	d0,d5
	move.w	d1,d6
	bsr	flushevents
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
	moveq	#0,d0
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
	beq	.lg
	addq.w	#1,d2
	bra	.len
.lg:
	cmp.b	#8,d0
	beq	.del
	cmp.b	#127,d0
	beq	.del
	cmp.w	d5,d2
	bhs	.key
	tst.w	d6
	beq	.any
	cmp.b	#'0',d0
	blo	.key
	cmp.b	#'9',d0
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
	movem.l	(sp)+,d0-d6/a0-a2
	andi	#$fe,ccr
	rts
.cancel:
	bsr	flushevents
	movem.l	(sp)+,d0-d6/a0-a2
	ori	#1,ccr
	rts

; ---- playing -----------------------------------------------------------------------------

; 60 times a second: while it plays, its position on the screen; when it ends, none
playtick:
	tst.w	playing
	beq	.r
	bsr	slotp
	btst	#0,IO_SND_PLAYING
	beq	.end
	move.b	#8,IO_SND_REG_SELECT	; register 8: where voice 0 is
	move.b	#0,IO_SND_REG_READ
	moveq	#0,d0
	move.b	IO_SND_REG+2,d0
	swap	d0
	move.b	IO_SND_REG+1,d0
	lsl.w	#8,d0
	move.b	IO_SND_REG,d0
	sub.l	SL_BASE(a5),d0
	sub.l	SL_VIEW(a5),d0
	bmi	.off
	move.w	SL_ZOOM(a5),d1
	lsr.l	d1,d0
	cmp.l	#480,d0
	bhs	.off
	cmp.w	markx,d0
	beq	.r
	move.w	d0,-(sp)
	bsr	clearmark
	move.w	(sp)+,d0
	move.w	d0,markx
	move.w	#MARKY,d1
	moveq	#2,d2
	moveq	#5,d3
	move.w	#C_CURSOR,d4
	bra	fillrect
.off:
	bra	clearmark
.end:
	clr.w	playing
	bra	clearmark
.r:
	rts

clearmark:
	movem.l	d0-d4,-(sp)
	move.w	#-1,markx
	moveq	#0,d0
	move.w	#MARKY,d1
	move.w	#480,d2
	moveq	#5,d3
	move.w	#C_BG,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

; register D1 of voice 0 = D2
setreg:
	move.l	d2,-(sp)
	move.b	d2,IO_SND_REG
	lsr.l	#8,d2
	move.b	d2,IO_SND_REG+1
	lsr.l	#8,d2
	move.b	d2,IO_SND_REG+2
	clr.b	IO_SND_REG+3
	move.b	d1,IO_SND_REG_SELECT
	move.b	#0,IO_SND_REG_WRITE
	move.l	(sp)+,d2
	rts

; ---- memory (DMA) ------------------------------------------------------------------------

; copy D1 bytes from D0 to D2 (they may overlap)
dmacopy:
	movem.l	d0-d1/a0,-(sp)
	tst.l	d1
	beq	.r
	lea	dmat,a0
	move.b	#1,(a0)
	clr.b	1(a0)
	lea	2(a0),a0
	bsr	stle32
	move.l	d2,d0
	lea	dmat+6,a0
	bsr	stle32
	move.l	d1,d0
	lea	dmat+10,a0
	bsr	stle32
	bsr	dmago
.r:
	movem.l	(sp)+,d0-d1/a0
	rts

; fill D1 bytes at D0 with the byte D2
dmafill:
	movem.l	d0-d1/a0,-(sp)
	tst.l	d1
	beq	.r
	lea	dmat,a0
	move.b	#2,(a0)
	clr.b	1(a0)
	move.b	d2,14(a0)
	lea	6(a0),a0
	bsr	stle32
	move.l	d1,d0
	lea	dmat+10,a0
	bsr	stle32
	bsr	dmago
.r:
	movem.l	(sp)+,d0-d1/a0
	rts

dmago:
	move.l	#dmat,d0
	move.b	d0,IO_DMA_TABLE
	lsr.l	#8,d0
	move.b	d0,IO_DMA_TABLE+1
	lsr.l	#8,d0
	move.b	d0,IO_DMA_TABLE+2
	move.b	#0,IO_DMA
	rts

; ---- drawing -----------------------------------------------------------------------------

drawall:
	moveq	#0,d0
	moveq	#0,d1
	move.w	#480,d2
	move.w	#272,d3
	move.w	#C_BG,d4
	bsr	fillrect
	bsr	drawtabs
	bsr	showall
	bsr	drawbuttons
	lea	s_help(pc),a0
	moveq	#0,d0
	move.w	#HELPY,d1
	move.w	#C_HELP,d2
	moveq	#1,d3
	bra	drawtext

; the waveform (the cache first if it's out of date), the overview, the line about it
showall:
	bsr	slotp
	tst.w	cachedirty
	beq	showsel
	bsr	buildcache
	clr.w	cachedirty
	bsr	drawbuttons		; (a new sound: its ROOT)
showsel:
	bsr	drawview
	bsr	drawover
	bra	drawinfo

; the 4 tabs: "n NAME*" (* not saved), the current one lit
drawtabs:
	movem.l	d0-d6/a0-a1/a5,-(sp)
	lea	slots,a5
	moveq	#0,d6
.t:
	move.w	d6,d0
	mulu	#120,d0
	moveq	#TABY,d1
	move.w	#118,d2
	moveq	#14,d3
	move.w	#C_TAB,d4
	cmp.w	cur,d6
	bne	.c
	move.w	#C_TABON,d4
.c:
	bsr	fillrect
	lea	strbuf,a0
	move.b	d6,(a0)
	add.b	#'1',(a0)+
	move.b	#' ',(a0)+
	lea	SL_NAME(a5),a1
	tst.b	(a1)
	bne	.n
	lea	s_empty(pc),a1
.n:
	bsr	strcpy
	tst.w	SL_DIRTY(a5)
	beq	.d
	move.b	#'*',(a0)+
	clr.b	(a0)
.d:
	lea	strbuf,a0
	addq.w	#4,d0
	moveq	#TABY+3,d1
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	lea	SLSZ(a5),a5
	addq.w	#1,d6
	cmp.w	#4,d6
	blo	.t
	movem.l	(sp)+,d0-d6/a0-a1/a5
	bra	slotp

; each column's lowest and highest sample (colmin, colmax; lowest > highest: no sound
; there). A column with more than 64 samples looks at 64 of them, evenly spread
buildcache:
	movem.l	d0-d7/a0-a2,-(sp)
	move.w	SL_ZOOM(a5),d7
	moveq	#1,d6
	lsl.l	d7,d6			; D6: samples a column
	moveq	#1,d5			; D5: the step between those looked at
	cmp.w	#6,d7
	bls	.s
	move.w	d7,d0
	subq.w	#6,d0
	lsl.l	d0,d5
.s:
	lea	colmin,a1
	lea	colmax,a2
	move.l	SL_VIEW(a5),d4		; D4: the column's first sample
	moveq	#0,d3			; D3: the column
.col:
	move.l	SL_LEN(a5),d2		; the samples in this column: up to D6, up to the end
	sub.l	d4,d2
	bls	.none
	cmp.l	d6,d2
	bls	.n
	move.l	d6,d2
.n:
	move.l	SL_BASE(a5),a0
	adda.l	d4,a0
	moveq	#127,d0			; (the lowest)
	moveq	#-128,d1		; (the highest)
.sm:
	cmp.b	(a0),d0
	ble	.s1
	move.b	(a0),d0
.s1:
	cmp.b	(a0),d1
	bge	.s2
	move.b	(a0),d1
.s2:
	adda.l	d5,a0
	sub.l	d5,d2
	bhi	.sm
	move.b	d0,(a1,d3.w)
	move.b	d1,(a2,d3.w)
	bra	.nx
.none:
	move.b	#1,(a1,d3.w)
	clr.b	(a2,d3.w)
.nx:
	add.l	d6,d4
	addq.w	#1,d3
	cmp.w	#480,d3
	blo	.col
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; the waveform: the background (the selection lit; past the end dark), the middle line,
; each column's line from its lowest sample to its highest
drawview:
	movem.l	d0-d7/a0-a2,-(sp)
	moveq	#0,d0
	moveq	#VIEWY,d1
	move.w	#480,d2
	move.w	#VIEWH,d3
	move.w	#C_VIEW,d4
	bsr	fillrect
	move.w	SL_ZOOM(a5),d7
	move.l	SL_LEN(a5),d0		; past the end: from the column after the last sample
	sub.l	SL_VIEW(a5),d0
	moveq	#1,d1
	lsl.l	d7,d1
	subq.l	#1,d1
	add.l	d1,d0
	lsr.l	d7,d0
	cmp.l	#480,d0
	bhs	.sel
	move.w	#480,d2
	sub.w	d0,d2
	moveq	#VIEWY,d1
	move.w	#VIEWH,d3
	move.w	#C_END,d4
	bsr	fillrect
.sel:
	bsr	selrange		; the selection: its columns
	cmp.l	d0,d1
	beq	.cursor
	move.l	SL_VIEW(a5),d2
	sub.l	d2,d0
	bpl	.s0
	moveq	#0,d0
.s0:
	sub.l	d2,d1
	ble	.mid			; (all before the view)
	subq.l	#1,d1
	lsr.l	d7,d0
	lsr.l	d7,d1
	cmp.l	#480,d0
	bhs	.mid
	cmp.l	#479,d1
	bls	.s1
	move.l	#479,d1
.s1:
	move.l	d1,d2
	sub.l	d0,d2
	addq.l	#1,d2
	moveq	#VIEWY,d1
	move.w	#VIEWH,d3
	move.w	#C_SEL,d4
	bsr	fillrect
	bra	.mid
.cursor:
	sub.l	SL_VIEW(a5),d0		; no selection: a line where the cursor is
	bmi	.mid
	lsr.l	d7,d0
	cmp.l	#480,d0
	bhs	.mid
	moveq	#VIEWY,d1
	moveq	#1,d2
	move.w	#VIEWH,d3
	move.w	#C_CURSOR,d4
	bsr	fillrect
.mid:
	tst.l	SL_LE(a5)		; the loop: a line at each end
	beq	.ml
	move.l	SL_LS(a5),d0
	bsr	.lline
	move.l	SL_LE(a5),d0
	bsr	.lline
.ml:
	moveq	#0,d0			; the middle line
	moveq	#MIDY,d1
	move.w	#480,d2
	moveq	#1,d3
	move.w	#C_CENTER,d4
	bsr	fillrect
	lea	colmin,a1		; the columns
	lea	colmax,a2
	moveq	#0,d6
.c:
	move.b	(a1,d6.w),d5		; lowest
	move.b	(a2,d6.w),d7		; highest
	cmp.b	d7,d5
	bgt	.nc
	ext.w	d5
	ext.w	d7
	asr.w	#1,d7			; y = the middle - sample / 2
	moveq	#MIDY,d1
	sub.w	d7,d1
	asr.w	#1,d5
	moveq	#MIDY,d3
	sub.w	d5,d3
	cmp.w	#VIEWY+VIEWH-1,d3
	bls	.y
	move.w	#VIEWY+VIEWH-1,d3
.y:
	sub.w	d1,d3
	addq.w	#1,d3
	move.w	d6,d0
	moveq	#1,d2
	move.w	#C_WAVE,d4
	bsr	fillrect
.nc:
	addq.w	#1,d6
	cmp.w	#480,d6
	blo	.c
	movem.l	(sp)+,d0-d7/a0-a2
	rts
; a loop line at position D0 (D7: the zoom), if it's in view
.lline:	sub.l	SL_VIEW(a5),d0
	bmi	.lx
	lsr.l	d7,d0
	cmp.l	#480,d0
	bhs	.lx
	moveq	#VIEWY,d1
	moveq	#1,d2
	move.w	#VIEWH,d3
	move.w	#C_LOOP,d4
	bra	fillrect
.lx:	rts

; D2 = the samples an overview column stands for: the length / 480, rounded up (at
; least 1)
ovscale:
	move.l	d0,-(sp)
	move.l	SL_LEN(a5),d2
	add.l	#479,d2
	divu	#480,d2
	and.l	#$ffff,d2
	bne	.r
	moveq	#1,d2
.r:
	move.l	(sp)+,d0
	rts

; the overview: the whole sound, the part in view and the selection
drawover:
	movem.l	d0-d6,-(sp)
	moveq	#0,d0
	move.w	#OVY,d1
	move.w	#480,d2
	moveq	#8,d3
	move.w	#C_OV,d4
	bsr	fillrect
	tst.l	SL_LEN(a5)
	beq	.r
	bsr	ovscale
	move.w	d2,d6			; D6: samples a column
	move.l	SL_VIEW(a5),d0		; the view
	divu	d6,d0
	and.l	#$ffff,d0
	move.l	#480,d1
	move.w	SL_ZOOM(a5),d2
	lsl.l	d2,d1
	add.l	SL_VIEW(a5),d1
	cmp.l	SL_LEN(a5),d1
	bls	.v
	move.l	SL_LEN(a5),d1
.v:
	divu	d6,d1
	and.l	#$ffff,d1
	move.l	d1,d2
	sub.l	d0,d2
	addq.l	#1,d2
	move.w	#OVY,d1
	moveq	#8,d3
	move.w	#C_OVVIEW,d4
	bsr	fillrect
	bsr	selrange		; the selection (or the cursor: 1 column)
	moveq	#1,d2
	cmp.l	d0,d1
	beq	.one
	subq.l	#1,d1
	divu	d6,d1
	and.l	#$ffff,d1
	move.l	d1,d2
.one:
	divu	d6,d0
	and.l	#$ffff,d0
	cmp.l	d0,d1			; (D2: the width)
	bne	.w
	moveq	#1,d2
	bra	.d
.w:
	sub.l	d0,d2
	addq.l	#1,d2
.d:
	move.w	#OVY+2,d1
	moveq	#4,d3
	move.w	#C_OVSEL,d4
	bsr	fillrect
	tst.l	SL_LE(a5)		; the loop's ends
	beq	.r
	move.l	SL_LS(a5),d0
	bsr	.lm
	move.l	SL_LE(a5),d0
	bsr	.lm
.r:
	movem.l	(sp)+,d0-d6
	rts
.lm:	divu	d6,d0
	and.l	#$ffff,d0
	cmp.w	#479,d0
	bls	.lm1
	move.w	#479,d0
.lm1:	move.w	#OVY,d1
	moveq	#1,d2
	moveq	#8,d3
	move.w	#C_LOOP,d4
	bra	fillrect

; the line about the sound: its length, rate and time, the selection, the zoom
drawinfo:
	movem.l	d0-d4/a0-a1,-(sp)
	moveq	#0,d0
	move.w	#INFOY,d1
	move.w	#480,d2
	moveq	#10,d3
	moveq	#C_BG,d4
	bsr	fillrect
	lea	strbuf,a0
	tst.l	SL_LEN(a5)
	bne	.l
	lea	s_noinfo(pc),a1
	bsr	strcpy
	bra	.show
.l:
	lea	s_len(pc),a1
	bsr	strcpy
	move.l	SL_LEN(a5),d1
	bsr	putdec
	lea	s_rate(pc),a1
	bsr	strcpy
	moveq	#0,d1
	move.w	SL_RATE(a5),d1
	bsr	putdec
	lea	s_hz(pc),a1
	bsr	strcpy
	move.l	SL_LEN(a5),d1		; the time: seconds, then ms
	divu	SL_RATE(a5),d1
	move.l	d1,d2
	and.l	#$ffff,d1
	bsr	putdec
	move.b	#'.',(a0)+
	clr.w	d2
	swap	d2
	mulu	#1000,d2
	divu	SL_RATE(a5),d2
	and.l	#$ffff,d2
	move.l	d2,d1
	moveq	#3,d2
	bsr	putnum
	lea	s_sec(pc),a1
	bsr	strcpy
	move.l	d0,-(sp)
	bsr	selrange
	move.l	d0,d3
	move.l	d1,d4
	move.l	(sp)+,d0
	cmp.l	d3,d4
	bne	.sel
	lea	s_at(pc),a1		; a cursor
	bsr	strcpy
	move.l	d3,d1
	bsr	putdec
	bra	.z
.sel:
	lea	s_sel(pc),a1
	bsr	strcpy
	move.l	d3,d1
	bsr	putdec
	move.b	#'-',(a0)+
	move.l	d4,d1
	bsr	putdec
	move.b	#' ',(a0)+
	move.b	#'(',(a0)+
	move.l	d4,d1
	sub.l	d3,d1
	bsr	putdec
	move.b	#')',(a0)+
	clr.b	(a0)
.z:
	lea	s_zoom(pc),a1
	bsr	strcpy
	moveq	#1,d1
	move.w	SL_ZOOM(a5),d2
	lsl.l	d2,d1
	bsr	putdec
.show:
	lea	strbuf,a0
	moveq	#0,d0
	move.w	#INFOY,d1
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; the 26 buttons: 3 rows of 8, 51 x 18, 53 and 21 apart, and LOOP and ROOT in a 9th column. The wave chosen is lit; PITCH
; and VOL show their values
drawbuttons:
	movem.l	d0-d7/a0-a2,-(sp)
	lea	b_pitch,a0		; their labels
	lea	s_hzb(pc),a1
	moveq	#0,d1
	move.w	pitch,d1
	bsr	putdec
	bsr	strcpy
	lea	b_vol,a0
	lea	s_volb(pc),a1
	bsr	strcpy
	moveq	#0,d1
	move.w	volume,d1
	bsr	putdec
	move.b	#'%',(a0)+
	clr.b	(a0)
	lea	b_root,a0		; "ROOT C-4"
	lea	s_rootb(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	SL_ROOT(a5),d0
	divu	#12,d0			; the octave - 1, the note
	move.l	d0,d1
	swap	d1
	add.w	d1,d1
	lea	notenm(pc),a1
	move.b	(a1,d1.w),(a0)+
	move.b	1(a1,d1.w),(a0)+
	subq.w	#1,d0
	add.b	#'0',d0
	move.b	d0,(a0)+
	clr.b	(a0)
	lea	labels(pc),a2
	moveq	#0,d7
.b:
	move.w	d7,d0			; where: 8 a row, then LOOP and ROOT in a 9th column
	and.w	#7,d0
	move.w	d7,d1
	lsr.w	#3,d1
	cmp.w	#24,d7
	blo	.at
	moveq	#8,d0
	move.w	d7,d1
	sub.w	#24,d1
.at:	mulu	#53,d0
	addq.w	#1,d0
	mulu	#21,d1
	add.w	#BTNY,d1
	moveq	#51,d2
	moveq	#18,d3
	move.w	#C_BTN,d4		; the wave chosen is lit
	move.w	wave,d5
	add.w	#16,d5
	cmp.w	d5,d7
	bne	.c
	move.w	#C_BTNON,d4
.c:
	bsr	fillrect
	move.l	(a2)+,a0		; the label, centered
	move.l	a0,a1
	moveq	#0,d5
.len:
	tst.b	(a1)+
	beq	.le
	addq.w	#1,d5
	bra	.len
.le:
	mulu	#6,d5
	moveq	#51,d6
	sub.w	d5,d6
	lsr.w	#1,d6
	add.w	d6,d0
	addq.w	#5,d1
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	addq.w	#1,d7
	cmp.w	#NBUTTONS,d7
	blo	.b
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; A0 on the message line
message:
	movem.l	d0-d4/a0,-(sp)
	moveq	#0,d0
	move.w	#MSGY,d1
	move.w	#480,d2
	moveq	#10,d3
	moveq	#C_BG,d4
	bsr	fillrect
	move.w	#C_MSG,d2
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a0
	rts

clearmsg:
	move.l	a0,-(sp)
	lea	s_empty0(pc),a0
	bsr	message
	move.l	(sp)+,a0
	rts

; message A0 followed by the number D0
msgnum:
	lea	strbuf,a1
	exg	a0,a1
	bsr	strcpy
	move.l	d0,d1
	bsr	putdec
	lea	strbuf,a0
	bra	message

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

; text A0 at D0, D1, color D2, D3 times the font's size (no background)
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
	beq	.done
	move.b	d0,IO_GR_CHAR
	bra	.ch
.done:
	movem.l	(sp)+,d0-d3/a0
	rts

; ---- little helpers ----------------------------------------------------------------------

; copy the string at A1 to A0 (with its 0; A0 is left at the 0)
strcpy:
	move.b	(a1)+,(a0)
	beq	.r
	addq.l	#1,a0
	bra	strcpy
.r:
	rts

; D1.L as decimal at A0, no leading zeros (then a 0; A0 at the 0)
putdec:
	movem.l	d0-d3/a1,-(sp)
	lea	pow10(pc),a1
	moveq	#0,d3			; a digit put yet
.d:
	move.l	(a1)+,d2
	beq	.e
	moveq	#'0',d0
.s:
	cmp.l	d2,d1
	blo	.w
	sub.l	d2,d1
	addq.b	#1,d0
	bra	.s
.w:
	cmp.l	#1,d2			; (the last digit always)
	beq	.p
	tst.w	d3
	bne	.p
	cmp.b	#'0',d0
	beq	.d
.p:
	move.b	d0,(a0)+
	moveq	#1,d3
	bra	.d
.e:
	clr.b	(a0)
	movem.l	(sp)+,d0-d3/a1
	rts

; D1.L as D2 decimal digits at A0, leading zeros (then a 0; A0 at the 0)
putnum:
	movem.l	d0-d3/a1,-(sp)
	lea	pow10end(pc),a1
	move.w	d2,d3
	lsl.w	#2,d3
	suba.w	d3,a1
	subq.w	#1,d2
.d:
	move.l	(a1)+,d3
	moveq	#'0',d0
.s:
	cmp.l	d3,d1
	blo	.w
	sub.l	d3,d1
	addq.b	#1,d0
	bra	.s
.w:
	move.b	d0,(a0)+
	dbra	d2,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d3/a1
	rts

; D1 as D2 hex digits at A0 (then a 0)
puthex:
	movem.l	d0-d2,-(sp)
	subq.w	#1,d2
.d:
	move.w	d2,d0
	lsl.w	#2,d0
	move.l	d1,-(sp)
	lsr.l	d0,d1
	and.w	#15,d1
	move.b	hexdig(pc,d1.w),(a0)+
	move.l	(sp)+,d1
	dbra	d2,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d2
	rts
hexdig:		dc.b	"0123456789ABCDEF"

upper:
	cmp.b	#'a',d0
	blo	.r
	cmp.b	#'z',d0
	bhi	.r
	sub.b	#32,d0
.r:
	rts

; D0 as a little endian 16 bit, 24 bit or 32 bit number at A0
stle:
	move.b	d0,(a0)
	ror.w	#8,d0
	move.b	d0,1(a0)
	ror.w	#8,d0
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
stle32:
	move.l	d0,-(sp)
	bsr	stle24
	rol.l	#8,d0
	move.b	d0,3(a0)
	move.l	(sp)+,d0
	rts

; ---- tables ------------------------------------------------------------------------------

pow10:		dc.l	1000000,100000,10000,1000,100,10,1
pow10end:	dc.l	0

; the buttons: their keys (in order) and labels
keys:		dc.b	" ",".","XCVD","AF"
		dc.b	"NLSR","+-","0","Q"
		dc.b	"56789","HO","G"
		dc.b	"PT",0
	even
labels:		dc.l	b_play,b_stop,b_cut,b_copy,b_paste,b_delete,b_all,b_fit
		dc.l	b_new,b_load,b_save,b_rate,b_zoomin,b_zoomout,b_silence,b_quit
		dc.l	b_sine,b_square,b_saw,b_tri,b_noise,b_pitch,b_vol,b_generate
		dc.l	b_loop,b_root
b_play:		dc.b	"PLAY",0
b_stop:		dc.b	"STOP",0
b_cut:		dc.b	"CUT",0
b_copy:		dc.b	"COPY",0
b_paste:	dc.b	"PASTE",0
b_delete:	dc.b	"DELETE",0
b_all:		dc.b	"ALL",0
b_fit:		dc.b	"FIT",0
b_new:		dc.b	"NEW",0
b_load:		dc.b	"LOAD",0
b_save:		dc.b	"SAVE",0
b_rate:		dc.b	"RATE",0
b_zoomin:	dc.b	"ZOOM +",0
b_zoomout:	dc.b	"ZOOM -",0
b_silence:	dc.b	"SILENCE",0
b_quit:		dc.b	"QUIT",0
b_sine:		dc.b	"SINE",0
b_square:	dc.b	"SQUARE",0
b_saw:		dc.b	"SAW",0
b_tri:		dc.b	"TRIANGLE",0
b_noise:	dc.b	"NOISE",0
b_generate:	dc.b	"GENERATE",0
b_loop:		dc.b	"LOOP",0

s_hello:	dc.b	"IML SOUND EDITOR: NEW OR LOAD A SOUND; DRAG TO SELECT, RIGHT BUTTON EXTENDS",0
s_nomouse:	dc.b	"NO MOUSE SUPPORT IN ROM. ANY KEY TO LEAVE",0
s_help:		dc.b	"1-4 SOUND  SPACE PLAY/STOP  ARROWS SCROLL  +/- ZOOM  DEL DELETE  KEYS: SEE DOCS",0
s_empty:	dc.b	"(EMPTY)",0
s_empty0:	dc.b	0
s_untitled:	dc.b	"UNTITLED",0
s_noinfo:	dc.b	"NO SOUND: NEW MAKES SILENCE TO WORK ON, LOAD READS AN SND FILE",0
s_len:		dc.b	"LENGTH ",0
s_rate:		dc.b	"  RATE ",0
s_hz:		dc.b	" HZ  ",0
s_sec:		dc.b	" S  ",0
s_sel:		dc.b	"SEL ",0
s_at:		dc.b	"AT ",0
s_zoom:		dc.b	"  ZOOM 1:",0
s_hzb:		dc.b	" HZ",0
s_volb:		dc.b	"VOL ",0
s_copied:	dc.b	"COPIED, SAMPLES: ",0
s_loaded:	dc.b	"LOADED, SAMPLES: ",0
s_raw:		dc.b	"NOT AIFF: TAKEN AS RAW 8 BIT (SET ITS RATE), SAMPLES: ",0
s_saved:	dc.b	"SAVED (SND $D8/$0000, AIFF)",0
s_loading:	dc.b	"LOADING...",0
s_saving:	dc.b	"SAVING...",0
s_new:		dc.b	"A NEW SOUND OF SILENCE: SELECT A PART AND GENERATE, OR PASTE",0
s_nothing:	dc.b	"NO SOUND HERE: NEW OR LOAD ONE FIRST",0
s_nosel:	dc.b	"SELECT A PART FIRST (DRAG ACROSS THE WAVEFORM)",0
s_clipempty:	dc.b	"THE CLIPBOARD IS EMPTY",0
s_clipfull:	dc.b	"TOO MUCH FOR THE CLIPBOARD (229376 SAMPLES AT MOST)",0
s_toolong:	dc.b	"THAT WOULD MAKE IT TOO LONG (262144 SAMPLES AT MOST)",0
s_badnum:	dc.b	"OUT OF RANGE",0
s_high:		dc.b	"THE PITCH MUST BE UNDER HALF THE RATE",0
s_big:		dc.b	"THAT FILE IS TOO BIG (256K AT MOST)",0
s_badfile:	dc.b	"NOT AN SND FILE THIS CAN READ (AIFF: 8 OR 16 BIT)",0
s_mlierr:	dc.b	"MLI ERROR $",0
s_lose:		dc.b	"THIS SOUND ISN'T SAVED. LOSE IT? (Y/N)",0
s_quit:		dc.b	"QUIT THE SOUND EDITOR? (Y/N)",0
s_quitlose:	dc.b	"SOME SOUNDS AREN'T SAVED. QUIT ANYWAY? (Y/N)",0
s_loopis:	dc.b	"LOOP: ",0
s_noloop:	dc.b	"NO LOOP (SELECT A PART, THEN LOOP)",0
s_askroot:	dc.b	"ROOT NOTE (MIDI 12-127, 60 IS C-4): ",0
s_rootb:	dc.b	"ROOT ",0
notenm:		dc.b	"C-C#D-D#E-F-F#G-G#A-A#B-"
	even
s_askname:	dc.b	"FILE NAME: ",0
s_asklen:	dc.b	"LENGTH IN MS: ",0
s_askrate:	dc.b	"RATE (1000-28000): ",0
s_askpitch:	dc.b	"PITCH IN HZ: ",0
s_askvol:	dc.b	"VOLUME (0-100%): ",0
zero:		dc.b	0
zero2:		dc.b	0
	even

; one cycle of a sine wave, 256 samples
sine:
	dc.b	0,3,6,9,12,16,19,22,25,28,31,34,37,40,43,46
	dc.b	49,51,54,57,60,63,65,68,71,73,76,78,81,83,85,88
	dc.b	90,92,94,96,98,100,102,104,106,107,109,111,112,113,115,116
	dc.b	117,118,120,121,122,122,123,124,125,125,126,126,126,127,127,127
	dc.b	127,127,127,127,126,126,126,125,125,124,123,122,122,121,120,118
	dc.b	117,116,115,113,112,111,109,107,106,104,102,100,98,96,94,92
	dc.b	90,88,85,83,81,78,76,73,71,68,65,63,60,57,54,51
	dc.b	49,46,43,40,37,34,31,28,25,22,19,16,12,9,6,3
	dc.b	0,-3,-6,-9,-12,-16,-19,-22,-25,-28,-31,-34,-37,-40,-43,-46
	dc.b	-49,-51,-54,-57,-60,-63,-65,-68,-71,-73,-76,-78,-81,-83,-85,-88
	dc.b	-90,-92,-94,-96,-98,-100,-102,-104,-106,-107,-109,-111,-112,-113,-115,-116
	dc.b	-117,-118,-120,-121,-122,-122,-123,-124,-125,-125,-126,-126,-126,-127,-127,-127
	dc.b	-127,-127,-127,-127,-126,-126,-126,-125,-125,-124,-123,-122,-122,-121,-120,-118
	dc.b	-117,-116,-115,-113,-112,-111,-109,-107,-106,-104,-102,-100,-98,-96,-94,-92
	dc.b	-90,-88,-85,-83,-81,-78,-76,-73,-71,-68,-65,-63,-60,-57,-54,-51
	dc.b	-49,-46,-43,-40,-37,-34,-31,-28,-25,-22,-19,-16,-12,-9,-6,-3

; ---- MLI parameter tables
p_open:		dc.b	3,0,0,0
		dc.b	IOBUF&$ff,(IOBUF>>8)&$ff,IOBUF>>16
		dc.b	0
p_rw:		dc.b	4,0,0,0,0,0,0,0,0
p_close:	dc.b	1,0
p_destroy:	dc.b	1,0,0,0
p_create:	dc.b	7,0,0,0,$c3,$d8,0,0,$01,0,0,0,0
	even

; ---- variables
oldsp:		dc.l	0
cliplen:	dc.l	0		; samples on the clipboard
hdrlen:		dc.l	0		; (writefile) the header's size
markp:		dc.l	0		; (parsesnd) MARK's data
cliprate:	dc.w	0		; and their rate
cur:		dc.w	0		; the sound being edited (0-3)
wave:		dc.w	0		; 0 sine, 1 square, 2 saw, 3 triangle, 4 noise
pitch:		dc.w	0		; Hz
volume:		dc.w	0		; %
dragging:	dc.w	0		; nonzero: the left button is down in the waveform
playing:	dc.w	0
markx:		dc.w	0		; the playing position's column (-1: none shown)
cachedirty:	dc.w	0		; nonzero: colmin, colmax are out of date
rawfile:	dc.w	0		; (parsesnd) the file wasn't AIFF
rhead:		dc.w	0		; the event ring
rtail:		dc.w	0
lasttick:	dc.b	0
quitreq:	dc.b	0
oldmode:	dc.b	0
	even
slots:		ds.b	4*SLSZ		; the 4 sounds
dmat:		ds.b	16		; the DMA's parameter block
path:		ds.b	66		; a counted pathname
name:		ds.b	42		; the file name (as typed)
numtxt:		ds.b	10		; a number (as typed)
b_pitch:	ds.b	12		; the PITCH and VOL buttons' labels
b_vol:		ds.b	12
b_root:		ds.b	12		; the ROOT button's label
strbuf:		ds.b	100
colmin:		ds.b	480		; each column's lowest sample
colmax:		ds.b	480		; and highest
voltab:		ds.b	256		; (c_generate) each value times the volume
ring:		ds.b	RINGN*8
