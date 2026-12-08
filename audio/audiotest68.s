; audiotest68.s - the sound test (docs/audio.md) for the 68000. audiotest816.a is the same
; for the 65816, routine for routine.
;
; Load it at $20000 and run it in fconsole: ./bload -a 20000h audio/audiotest68.bin, then
; G 20000. Its sounds (audiogen.py's audiosnd.bin) are part of the file, at $30000.
;
; Video mode 6. Each of the eight sounds has a row, and plays on its own voice (sound n,
; voice n):
;
;   the light   lit while the voice plays (IO_SND_PLAYING)
;   PLAY        starts the sound from its start (IO_SND_TRIGGER)
;   REL         lets a looping sound go on past its loop to its end (IO_SND_RELEASE)
;   STOP        stops it at once (IO_SND_OFF)
;   M, S        mute it, solo it (IO_SND_MUTE, IO_SND_SOLO)
;   VOL, PAN    its volume and pan (registers 5, 6)
;   RATE        its rate, in samples a second (register 4): 22050, its own, at the mark
;   FILTER      the low pass filter's cutoff (register 7); all the way right is off
;   POS         where it's playing (register 8, read back with IO_SND_REG_READ)
;
; Drag a slider with the left button; the right button puts it back where it started. At
; the top: the master volume, ALL OFF (IO_SND_ALLNOTESOFF), SOUND ON/OFF (IO_SND_ON), the
; end of sound interrupts (how many, and the last voice) and MIX (IO_SND_MIX: the voices'
; sum / 1, 2, 4 ... 32, in turn). The keys 1-8 play the sounds,
; space stops them all, and Q quits.
;
; The mouse is tracked with interrupts; the system ROM's handler calls this program's
; callback for each event, which puts it in a ring for the main loop. The sound's end of
; sound interrupts have a handler of their own in the system ROM's IRQ chain.

SYSVEC		equ	$1030		; the system ROM's calls (docs/mouse.md)
IRQ_ADD		equ	1
IRQ_REMOVE	equ	2
MOUSE_ON	equ	16
MOUSE_OFF	equ	17
MOUSE_SHOW	equ	18
MOUSE_SHAPE	equ	20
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
IO_TICKS	equ	$1bfc24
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

IO_SND_REG_READ	equ	$1bfd00		; the sound (docs/audio.md)
IO_SND_REG_WRITE equ	$1bfd01
IO_SND_REG	equ	$1bfd02
IO_SND_REG_SELECT equ	$1bfd06
IO_SND_TRIGGER	equ	$1bfd07
IO_SND_RELEASE	equ	$1bfd08
IO_SND_OFF	equ	$1bfd09
IO_SND_AVAILABLE equ	$1bfd10
IO_SND_ON	equ	$1bfd11
IO_SND_ALLNOTESOFF equ	$1bfd12
IO_SND_MASTER_VOL equ	$1bfd13
IO_SND_PLAYING	equ	$1bfd15
IO_SND_INT	equ	$1bfd19
IO_SND_INT_STROBE equ	$1bfd1a
IO_SND_INT_SOURCE equ	$1bfd1b
IO_SND_INT_MASK	equ	$1bfd1c
IO_SND_MUTE	equ	$1bfd20
IO_SND_SOLO	equ	$1bfd24
IO_SND_MIX	equ	$1bfd28

RINGN		equ	64		; the event ring: 64 events of 8 bytes

; the screen
TOPH		equ	60		; the top part
MASTY		equ	36		; the master volume's row
HEADY		equ	66		; the column headings
ROWY		equ	78		; the first sound's row
ROWH		equ	22
X_LIGHT		equ	4		; the columns
X_NAME		equ	14
X_POS		equ	444
X_MASTER	equ	60		; the top row's controls
X_ALLOFF	equ	140
X_SNDON		equ	196
X_ENDS		equ	270
X_MIX		equ	400

; the controls (their numbers, in the control tables)
W_PLAY		equ	0
W_REL		equ	1
W_STOP		equ	2
W_MUTE		equ	3
W_SOLO		equ	4
W_VOL		equ	5		; the sliders: 5-8, in the order of their places in sl
W_PAN		equ	6
W_RATE		equ	7
W_LPF		equ	8
W_MASTER	equ	9
W_ALLOFF	equ	10
W_SNDON		equ	11
W_MIX		equ	12

C_TOP		equ	$124		; colors
C_LINE		equ	$48c
C_PAPER		equ	$001
C_ROWA		equ	$012
C_ROWB		equ	$123
C_TITLE		equ	$fd0
C_TEXT		equ	$fff
C_INFO		equ	$8cf
C_HELP		equ	$999
C_BTN		equ	$346
C_MUTE		equ	$c50
C_SOLO		equ	$2a4
C_LIGHT		equ	$4f4
C_DARK		equ	$030
C_TRACK		equ	$000
C_KNOB		equ	$fff
C_TICK		equ	$666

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
	clr.w	rhead
	clr.w	rtail
	move.w	#-1,drag
	clr.l	ends
	clr.b	lastend
	; every sound's sliders where they start
	lea	sl,a0
	moveq	#NSOUNDS-1,d0
.sl:
	move.l	#$3f20303f,(a0)+	; volume full, pan middle, rate 22050, no filter
	dbra	d0,.sl
	move.b	#63,master
	move.b	#2,mixsel		; the mix: / 4 (as at power on)
	move.b	#2,IO_SND_MIX
	clr.b	mute
	clr.b	solo
	; the sound: on, every voice set up, interrupts when sounds 0-7 end
	bsr	soundon
	moveq	#63,d1
	bsr	setmaster
	clr.b	IO_SND_MUTE
	clr.b	IO_SND_SOLO
	move.b	#$ff,IO_SND_INT_MASK
	clr.b	IO_SND_INT_MASK+1
	clr.b	IO_SND_INT_MASK+2
	clr.b	IO_SND_INT_MASK+3
	bsr	drawscreen
	moveq	#MOUSE_CALLBACK,d0
	lea	callback(pc),a0
	jsr	SYSVEC
	moveq	#IRQ_ADD,d0
	lea	sndirq(pc),a0
	jsr	SYSVEC
	moveq	#MOUSE_ON,d0
	jsr	SYSVEC
	bcs	nomouse
	move.b	#$80,IO_SND_INT
.loop:
	bsr	getevent
	bcs.s	.tick
	bsr	event
	bra.s	.loop
.tick:
	move.b	IO_TICKS,d0		; 60 times a second: the lights, the places, the count
	cmp.b	lasttick,d0
	beq.s	.key
	move.b	d0,lasttick
	bsr	refresh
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
	cmp.b	#' ',d0
	bne.s	.n
	move.b	d0,IO_SND_ALLNOTESOFF
	bra.s	.loop
.n:
	sub.b	#'1',d0
	cmp.b	#NSOUNDS,d0
	bhs.s	.loop
	move.b	d0,IO_SND_TRIGGER
	bra.s	.loop
.quit:
	clr.b	IO_SND_INT
	moveq	#IRQ_REMOVE,d0
	lea	sndirq(pc),a0
	jsr	SYSVEC
	clr.b	IO_SND_ON		; (every voice stops)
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

; no system ROM: say so, wait for a key
nomouse:
	clr.b	IO_SND_ON
	moveq	#IRQ_REMOVE,d0
	lea	sndirq(pc),a0
	jsr	SYSVEC
	lea	s_nomouse(pc),a0
	move.w	#150,d1
	move.w	#$f44,d2
	moveq	#2,d3
	bsr	ctext
.w:
	tst.b	IO_KEYQ_SIZE
	beq.s	.w
	bra	exit

; ---- interrupt time ---------------------------------------------------------------------

; the mouse callback: D0 = the event, D1 = x, D2 = y, D3 = the button. Into the ring: a
; move right behind a move replaces it, and a press or release replaces the newest move
; if the ring is full, so a press or a release is never lost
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
	cmp.w	#3,d0			; a move after a move: it takes its place
	beq.s	.over
	move.w	d4,d6			; a button after a move: if there's no room, it takes
	addq.w	#1,d6			; the move's place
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

; the end of sound interrupt's handler, in the system ROM's IRQ chain. Its interrupt: a
; sound interrupt showing (IO_SND_INT_STROBE). Count it, keep the voice, take it (the
; next one waiting, if any, shows at once and interrupts again). Carry clear: it was
; ours; carry set: it wasn't
sndirq:
	tst.b	IO_SND_INT_STROBE
	bpl.s	.no
	move.b	IO_SND_INT_SOURCE,lastend
	addq.l	#1,ends
	clr.b	IO_SND_INT_STROBE
	andi	#$fe,ccr
	rts
.no:
	ori	#1,ccr
	rts

; ---- the main loop's side ---------------------------------------------------------------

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

; an event: D0 = 1 press, 2 release, 3 move; D1 = x, D2 = y, D3 = the button
event:
	cmp.w	#2,d0
	bne.s	.notrel
	move.w	#-1,drag		; a release: the end of a drag
	rts
.notrel:
	cmp.w	#3,d0
	bne.s	.press
	move.w	drag,d0			; a move: the slider being dragged follows it
	bmi.s	.r
	move.w	dragsnd,d4
	bra	setslider
.press:
	move.w	d3,d6			; (the button)
	bsr	hittest
	tst.w	d0
	bmi.s	.r
	cmp.w	#W_VOL,d0
	blo.s	.click
	cmp.w	#W_MASTER,d0
	bhi.s	.click
	cmp.w	#3,d6			; a slider: the right button puts it back
	bne.s	.drag
	bra	resetslider
.drag:
	cmp.w	#1,d6
	bne.s	.r
	move.w	d0,drag			; the left button drags it
	move.w	d4,dragsnd
	bra	setslider
.click:
	cmp.w	#1,d6
	bne.s	.r
	bra	click
.r:
	rts

; which control is at D1, D2: D0 = the control (-1: none), D4 = the sound (its row).
; Keeps D1
hittest:
	lea	topctl(pc),a0		; the top row
	moveq	#-1,d4
	move.w	#MASTY,d5
	cmp.w	d5,d2
	blt.s	.none
	add.w	#ROWH,d5
	cmp.w	d5,d2
	blt.s	.found
	move.w	#ROWY,d5		; a sound's row
	moveq	#0,d4
.row:
	cmp.w	#NSOUNDS,d4
	bhs.s	.none
	cmp.w	d5,d2
	blt.s	.none
	add.w	#ROWH,d5
	cmp.w	d5,d2
	blt.s	.inrow
	addq.w	#1,d4
	bra.s	.row
.inrow:
	lea	rowctl(pc),a0
.found:					; the control across: A0 = the row's controls
	move.w	(a0)+,d0
	bmi.s	.none
	move.w	(a0)+,d5
	cmp.w	d0,d1
	blt.s	.next
	add.w	d0,d5
	cmp.w	d5,d1
	bge.s	.next
	move.w	(a0),d0
	rts
.next:
	addq.l	#2,a0
	bra.s	.found
.none:
	moveq	#-1,d0
	rts

; a click on control D0 of sound D4
click:
	cmp.w	#W_PLAY,d0
	bne.s	.rel
	move.b	d4,IO_SND_TRIGGER
	rts
.rel:
	cmp.w	#W_REL,d0
	bne.s	.stop
	move.b	d4,IO_SND_RELEASE
	rts
.stop:
	cmp.w	#W_STOP,d0
	bne.s	.mute
	move.b	d4,IO_SND_OFF
	rts
.mute:
	cmp.w	#W_MUTE,d0
	bne.s	.solo
	bchg	d4,mute
	move.b	mute,IO_SND_MUTE
	bra	drawrow
.solo:
	cmp.w	#W_SOLO,d0
	bne.s	.alloff
	bchg	d4,solo
	move.b	solo,IO_SND_SOLO
	bra	drawrow
.alloff:
	cmp.w	#W_ALLOFF,d0
	bne.s	.mix
	move.b	d0,IO_SND_ALLNOTESOFF
	rts
.mix:
	cmp.w	#W_MIX,d0		; MIX: / 1, 2, 4 ... 32, in turn
	bne.s	.sndon
	addq.b	#1,mixsel
	cmp.b	#6,mixsel
	blo.s	.m
	clr.b	mixsel
.m:
	move.b	mixsel,IO_SND_MIX
	bra	drawtop
.sndon:
	tst.b	IO_SND_ON		; SOUND ON/OFF
	bpl.s	.on
	clr.b	IO_SND_ON		; off: every voice stops
	bra	drawtop
.on:
	bsr	soundon			; on: the voice registers are cleared; set them again
	bra	drawtop

; slider D0 (W_VOL-W_MASTER) of sound D4 to x = D1 (and the sound with it)
setslider:
	lea	slx(pc),a0
	move.w	d0,d5
	sub.w	#W_VOL,d5
	add.w	d5,d5
	sub.w	(a0,d5.w),d1		; the place: 0-63
	bpl.s	.lo
	moveq	#0,d1
.lo:
	cmp.w	#63,d1
	bls.s	.put
	moveq	#63,d1
.put:
	cmp.w	#W_MASTER,d0
	bne.s	.snd
	cmp.b	master,d1
	beq.s	.r
	move.b	d1,master
	bsr	setmaster
	move.w	#C_TOP,bg		; (only the slider again)
	move.w	#MASTY,d2
	bra	drawslider
.snd:
	lea	sl,a0			; sl: 4 places a sound
	move.w	d4,d5
	lsl.w	#2,d5
	sub.w	#W_VOL,d0
	add.w	d0,d5
	cmp.b	(a0,d5.w),d1
	beq.s	.r
	move.b	d1,(a0,d5.w)
	movem.w	d0-d1,-(sp)
	move.w	d0,d1
	move.w	d4,d0
	bsr	apply
	bsr	rowbg			; (only the slider again)
	bsr	rowy
	move.w	d1,d2
	movem.w	(sp)+,d0-d1
	add.w	#W_VOL,d0
	bra	drawslider
.r:
	rts

; slider D0 of sound D4 back where it started
resetslider:
	lea	slx(pc),a0
	move.w	d0,d5
	sub.w	#W_VOL,d5
	add.w	d5,d5
	move.w	(a0,d5.w),d1
	lea	sldef(pc),a0		; + its starting place (all 16 bits: the pan's x
	lsr.w	#1,d5			; + 32 is past 255)
	moveq	#0,d2
	move.b	(a0,d5.w),d2
	add.w	d2,d1
	bra	setslider

; slider D1 (0 volume, 1 pan, 2 rate, 3 filter) of sound D0 to its register
apply:
	movem.l	d0-d3/a0,-(sp)
	lea	sl,a0
	move.w	d0,d2
	lsl.w	#2,d2
	add.w	d1,d2
	moveq	#0,d3
	move.b	(a0,d2.w),d3		; its place
	add.w	d3,d3
	lea	tabs(pc),a0		; its table
	move.w	d1,d2
	lsl.w	#2,d2
	move.l	(a0,d2.w),a0
	moveq	#0,d2
	move.w	(a0,d3.w),d2		; the value
	lea	regs(pc),a0
	move.b	(a0,d1.w),d1		; the register
	bsr	setreg
	movem.l	(sp)+,d0-d3/a0
	rts

; the master volume from place D1
setmaster:
	movem.l	d1/a0,-(sp)
	lea	voltab,a0
	and.w	#63,d1
	add.w	d1,d1
	move.w	(a0,d1.w),d1
	IOW	d1,IO_SND_MASTER_VOL
	movem.l	(sp)+,d1/a0
	rts

; sound on (the voice registers cleared), then every voice set up for its sound: where
; it is, its loop, and its sliders
soundon:
	movem.l	d0-d2/a0,-(sp)
	move.b	#$80,IO_SND_ON
	moveq	#0,d0
.v:
	lea	sndtab,a0
	move.w	d0,d1
	lsl.w	#4,d1
	adda.w	d1,a0
	moveq	#0,d1			; registers 0-3: start, end, loop start, loop end
.r:
	move.l	(a0)+,d2
	bsr	setreg
	addq.w	#1,d1
	cmp.w	#4,d1
	blo.s	.r
	moveq	#0,d1			; then the sliders
.s:
	bsr	apply
	addq.w	#1,d1
	cmp.w	#4,d1
	blo.s	.s
	addq.w	#1,d0
	cmp.w	#NSOUNDS,d0
	blo.s	.v
	movem.l	(sp)+,d0-d2/a0
	rts

; register D1 of voice D0 to D2
setreg:
	move.l	d2,-(sp)
	move.b	d2,IO_SND_REG
	lsr.l	#8,d2
	move.b	d2,IO_SND_REG+1
	lsr.l	#8,d2
	move.b	d2,IO_SND_REG+2
	clr.b	IO_SND_REG+3
	move.b	d1,IO_SND_REG_SELECT
	move.b	d0,IO_SND_REG_WRITE
	move.l	(sp)+,d2
	rts

; register D1 of voice D0 into D2 (it's there at once)
getreg:
	move.b	d1,IO_SND_REG_SELECT
	move.b	d0,IO_SND_REG_READ
	moveq	#0,d2
	move.b	IO_SND_REG+3,d2
	lsl.l	#8,d2
	move.b	IO_SND_REG+2,d2
	lsl.l	#8,d2
	move.b	IO_SND_REG+1,d2
	lsl.l	#8,d2
	move.b	IO_SND_REG,d2
	rts

; ---- drawing ----------------------------------------------------------------------------

drawscreen:
	moveq	#0,d0			; the paper
	moveq	#0,d1
	move.w	#480,d2
	move.w	#272,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	move.w	#TOPH,d1		; the line under the top
	moveq	#2,d3
	move.w	#C_LINE,d4
	bsr	fillrect
	bsr	drawtop
	lea	headings(pc),a1		; the column headings
.h:
	move.w	(a1)+,d0
	bmi.s	.hd
	move.l	a1,a0
	move.w	#HEADY,d1
	move.w	#C_HELP,d2
	moveq	#1,d3
	bsr	drawtext
.hs:
	tst.b	(a1)+
	bne.s	.hs
	move.l	a1,d0			; (the next heading's word: even)
	addq.l	#1,d0
	and.b	#$fe,d0
	move.l	d0,a1
	bra.s	.h
.hd:
	moveq	#0,d4			; the rows
.row:
	bsr	drawrow
	addq.w	#1,d4
	cmp.w	#NSOUNDS,d4
	blo.s	.row
	lea	s_help(pc),a0
	move.w	#260,d1
	move.w	#C_HELP,d2
	moveq	#1,d3
	bra	ctext

; the top: the title, the sound device, the master volume, ALL OFF, SOUND ON/OFF, the
; interrupts
drawtop:
	movem.l	d0-d5/a0,-(sp)
	moveq	#0,d0
	moveq	#0,d1
	move.w	#480,d2
	moveq	#TOPH,d3
	move.w	#C_TOP,d4
	bsr	fillrect
	move.w	d4,bg
	lea	s_title(pc),a0
	moveq	#3,d1
	move.w	#C_TITLE,d2
	moveq	#2,d3
	bsr	ctext
	lea	s_device(pc),a0		; the device
	tst.b	IO_SND_AVAILABLE
	bmi.s	.dev
	lea	s_nodevice(pc),a0
.dev:
	moveq	#22,d1
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	ctext
	lea	s_master(pc),a0		; the master volume
	moveq	#X_NAME,d0
	move.w	#MASTY+7,d1
	move.w	#C_TEXT,d2
	bsr	drawtext
	move.w	#W_MASTER,d0
	moveq	#0,d1
	move.b	master,d1
	move.w	#MASTY,d2
	bsr	drawslider
	move.w	#X_ALLOFF,d0		; ALL OFF
	moveq	#48,d2
	move.w	#C_BTN,d4
	lea	s_alloff(pc),a0
	bsr	button
	move.w	#X_SNDON,d0		; SOUND ON/OFF
	moveq	#54,d2
	move.w	#C_SOLO,d4
	lea	s_sndon(pc),a0
	tst.b	IO_SND_ON
	bmi.s	.on
	move.w	#C_MUTE,d4
	lea	s_sndoff(pc),a0
.on:
	bsr	button
	move.w	#X_MIX,d0		; MIX
	moveq	#76,d2
	move.w	#C_BTN,d4
	lea	mixnames(pc),a0
	moveq	#0,d1
	move.b	mixsel,d1
	lsl.w	#3,d1
	adda.w	d1,a0
	bsr	button
	move.l	#-1,shownends		; (the count again)
	movem.l	(sp)+,d0-d5/a0
	rts

; a button at D0, MASTY (the top row), D2 wide, color D4, text A0
button:
	movem.l	d0-d4/a0,-(sp)
	move.w	#MASTY+2,d1
	moveq	#18,d3
	bsr	fillrect
	bsr	strlen			; the text centered: x + (width - 6 length) / 2
	mulu	#6,d1
	sub.w	d1,d2
	lsr.w	#1,d2
	add.w	d2,d0
	move.w	#MASTY+7,d1
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a0
	rts

; the row of sound D4
drawrow:
	movem.l	d0-d6/a0-a1,-(sp)
	bsr	rowy
	move.w	d1,d5			; D5: its y
	bsr	rowbg
	move.w	bg,d6
	movem.l	d4,-(sp)
	moveq	#0,d0
	move.w	#X_POS,d2
	moveq	#ROWH,d3
	move.w	d6,d4
	bsr	fillrect
	movem.l	(sp)+,d4
	lea	sndnames,a0		; its name
	move.w	d4,d0
	lsl.w	#3,d0
	adda.w	d0,a0
	moveq	#X_NAME,d0
	move.w	d5,d1
	addq.w	#7,d1
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	lea	rowctl(pc),a1		; the buttons
.b:
	move.w	(a1)+,d0		; x
	bmi.s	.sl
	move.w	(a1)+,d2		; width
	move.w	(a1)+,d3		; the control
	cmp.w	#W_VOL,d3
	bhs.s	.b			; (a slider)
	move.w	#C_BTN,d6		; its color: M and S lit when on
	cmp.w	#W_MUTE,d3
	bne.s	.ns
	btst	d4,mute
	beq.s	.ns
	move.w	#C_MUTE,d6
.ns:
	cmp.w	#W_SOLO,d3
	bne.s	.bd
	btst	d4,solo
	beq.s	.bd
	move.w	#C_SOLO,d6
.bd:
	movem.l	d0-d5,-(sp)
	move.w	d5,d1
	addq.w	#2,d1
	moveq	#18,d3
	move.w	d6,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d5
	movem.l	d0-d5,-(sp)		; its text, centered
	lea	btnnames(pc),a0
	mulu	#6,d3
	adda.w	d3,a0
	bsr	strlen
	mulu	#6,d1
	sub.w	d1,d2
	lsr.w	#1,d2
	add.w	d2,d0
	move.w	d5,d1
	addq.w	#7,d1
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d5
	bra.s	.b
.sl:
	moveq	#0,d6			; the sliders
.s:
	lea	sl,a0
	move.w	d4,d1
	lsl.w	#2,d1
	add.w	d6,d1
	moveq	#0,d3
	move.b	(a0,d1.w),d3
	move.w	d6,d0
	add.w	#W_VOL,d0
	move.w	d3,d1
	move.w	d5,d2
	bsr	drawslider
	addq.w	#1,d6
	cmp.w	#4,d6
	blo.s	.s
	bset	d4,lightdirty		; (the light and the place again)
	lea	shownpos,a0
	move.w	d4,d0
	lsl.w	#2,d0
	move.l	#-1,(a0,d0.w)
	movem.l	(sp)+,d0-d6/a0-a1
	rts

; slider D0 (W_VOL-W_MASTER) at place D1, in the row at y = D2, on the background bg
drawslider:
	movem.l	d0-d6/a0,-(sp)
	lea	slx(pc),a0
	move.w	d0,d6
	sub.w	#W_VOL,d6
	add.w	d6,d6
	move.w	(a0,d6.w),d5		; D5: its x
	lea	slcolor(pc),a0
	move.w	(a0,d6.w),d6		; D6: its color
	movem.w	d0-d2,-(sp)
	move.w	d5,d0			; the background (the knob reaches out one pixel)
	subq.w	#1,d0
	move.w	d2,d1
	addq.w	#2,d1
	moveq	#66,d2
	moveq	#18,d3
	move.w	bg,d4
	bsr	fillrect
	move.w	d5,d0			; the track
	addq.w	#4,d1
	moveq	#64,d2
	moveq	#8,d3
	move.w	#C_TRACK,d4
	bsr	fillrect
	movem.w	(sp)+,d0-d2
	move.w	d1,d3			; D3: the place
	move.w	d2,d1
	addq.w	#6,d1
	cmp.w	#W_PAN,d0
	bne.s	.fill
	move.w	d5,d0			; the pan: a mark in the middle
	add.w	#32,d0
	moveq	#1,d2
	movem.w	d1/d3,-(sp)
	subq.w	#2,d1
	moveq	#12,d3
	move.w	#C_TICK,d4
	bsr	fillrect
	movem.w	(sp)+,d1/d3
	bra.s	.knob
.fill:
	move.w	d5,d0			; the others: filled up to the place
	move.w	d3,d2
	addq.w	#1,d2
	movem.w	d1/d3,-(sp)
	moveq	#8,d3
	move.w	d6,d4
	bsr	fillrect
	movem.w	(sp)+,d1/d3
.knob:
	move.w	d5,d0			; the knob
	add.w	d3,d0
	subq.w	#1,d0
	subq.w	#3,d1
	moveq	#3,d2
	moveq	#14,d3
	move.w	#C_KNOB,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d6/a0
	rts

; bg = the background of sound D4's row (odd rows are the other color)
rowbg:
	move.w	#C_ROWA,bg
	btst	#0,d4
	beq.s	.r
	move.w	#C_ROWB,bg
.r:
	rts

; D1 = the y of sound D4's row
rowy:
	move.w	d4,d1
	mulu	#ROWH,d1
	add.w	#ROWY,d1
	rts

; 60 times a second: each sound's light (IO_SND_PLAYING) and place (register 8), and the
; interrupt count, each drawn again when it has changed
refresh:
	movem.l	d0-d6/a0,-(sp)
	move.b	IO_SND_PLAYING,d6
	moveq	#0,d4
.v:
	bsr	rowy
	move.w	d1,d5
	move.b	d6,d0			; the light: drawn when it changes, or its row was
	move.b	showplay,d1		; drawn again
	eor.b	d0,d1
	or.b	lightdirty,d1
	btst	d4,d1
	beq.s	.pos
	bclr	d4,lightdirty
	bclr	d4,showplay
	move.w	#C_DARK,d0
	btst	d4,d6
	beq.s	.l
	bset	d4,showplay
	move.w	#C_LIGHT,d0
.l:
	movem.l	d4,-(sp)
	move.w	d0,d4
	moveq	#X_LIGHT,d0
	move.w	d5,d1
	addq.w	#7,d1
	moveq	#6,d2
	moveq	#8,d3
	bsr	fillrect
	movem.l	(sp)+,d4
.pos:
	move.w	d4,d0			; the place
	moveq	#8,d1
	bsr	getreg
	lea	shownpos,a0
	move.w	d4,d0
	lsl.w	#2,d0
	cmp.l	(a0,d0.w),d2
	beq.s	.nv
	move.l	d2,(a0,d0.w)
	movem.l	d2/d4,-(sp)
	move.w	#X_POS,d0
	move.w	d5,d1
	move.w	#480-X_POS,d2
	moveq	#ROWH,d3
	bsr	rowbg
	move.w	bg,d4
	bsr	fillrect
	movem.l	(sp)+,d2/d4
	lea	strbuf,a0
	move.l	d2,d0
	moveq	#6,d1
	bsr	puthex
	lea	strbuf,a0
	move.w	#X_POS,d0
	move.w	d5,d1
	addq.w	#7,d1
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	drawtext
.nv:
	addq.w	#1,d4
	cmp.w	#NSOUNDS,d4
	blo	.v
	move.l	ends,d0			; the interrupts
	cmp.l	shownends,d0
	beq.s	.r
	move.l	d0,shownends
	move.w	#X_ENDS,d0
	move.w	#MASTY+2,d1
	move.w	#X_MIX-X_ENDS-4,d2
	moveq	#18,d3
	move.w	#C_TOP,d4
	bsr	fillrect
	lea	strbuf,a0
	lea	s_ends(pc),a1
	bsr	strcpy
	move.l	shownends,d0
	moveq	#5,d1
	bsr	putnum
	lea	s_last(pc),a1
	bsr	strcpy
	tst.l	shownends
	bne.s	.n
	move.b	#'-',(a0)+
	clr.b	(a0)
	bra.s	.t
.n:
	moveq	#0,d0
	move.b	lastend,d0
	addq.w	#1,d0			; (sounds are 1-8 on the screen, like the keys)
	moveq	#1,d1
	bsr	putnum
.t:
	lea	strbuf,a0
	move.w	#X_ENDS,d0
	move.w	#MASTY+7,d1
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	drawtext
.r:
	movem.l	(sp)+,d0-d6/a0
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
	movem.l	d0-d1/d4,-(sp)
	move.w	d1,d4
	bsr	strlen
	mulu	#3,d1			; half its width: length x 6 x size / 2
	mulu	d3,d1
	move.w	#240,d0
	sub.w	d1,d0
	move.w	d4,d1
	bsr	drawtext
	movem.l	(sp)+,d0-d1/d4
	rts

; D1 = the length of the string at A0
strlen:
	move.l	a0,-(sp)
	moveq	#0,d1
.l:
	tst.b	(a0)+
	beq.s	.e
	addq.w	#1,d1
	bra.s	.l
.e:
	move.l	(sp)+,a0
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

; D0.L as D1 hex digits at A0 (then a 0); A0 moves past the digits
puthex:
	movem.l	d0-d2,-(sp)
	move.w	d1,d2
	lsl.w	#2,d2			; (the top digit to the top of D0)
	neg.w	d2
	add.w	#32,d2
	lsl.l	d2,d0
	subq.w	#1,d1
.d:
	rol.l	#4,d0
	move.b	d0,d2
	and.b	#15,d2
	add.b	#'0',d2
	cmp.b	#'9',d2
	bls.s	.p
	addq.b	#7,d2
.p:
	move.b	d2,(a0)+
	dbra	d1,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d2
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

; ---- tables -----------------------------------------------------------------------------

; the controls across a sound's row: x, width, the control (-1 ends it)
rowctl:		dc.w	54,28,W_PLAY, 85,22,W_REL, 110,28,W_STOP
		dc.w	141,12,W_MUTE, 156,12,W_SOLO
		dc.w	172,64,W_VOL, 240,64,W_PAN, 308,64,W_RATE, 376,64,W_LPF, -1
; across the top row
topctl:		dc.w	X_MASTER,64,W_MASTER, X_ALLOFF,48,W_ALLOFF, X_SNDON,54,W_SNDON, X_MIX,76,W_MIX, -1
; the sliders (volume, pan, rate, filter, master): their x, color and starting place
slx:		dc.w	172,240,308,376,X_MASTER
slcolor:	dc.w	$48f,$fff,$f84,$c6f,$ff4
sldef:		dc.b	63,32,48,63,63
	even
; the sliders' tables, and the register each sets
tabs:		dc.l	voltab,pantab,ratetab,lpftab
regs:		dc.b	5,6,4,7
	even
; the buttons' names: 6 bytes each, by control
btnnames:	dc.b	"PLAY",0,0, "REL",0,0,0, "STOP",0,0, "M",0,0,0,0,0, "S",0,0,0,0,0
	even
; the column headings: x, then the text
headings:	dc.w	X_NAME
		dc.b	"SOUND",0
	even
		dc.w	172
		dc.b	"VOL",0
	even
		dc.w	240
		dc.b	"PAN",0
	even
		dc.w	308
		dc.b	"RATE",0
	even
		dc.w	376
		dc.b	"FILTER",0
	even
		dc.w	X_POS
		dc.b	"POS",0
	even
		dc.w	-1
pow10:		dc.l	100000,10000,1000,100,10,1
s_title:	dc.b	"IML SOUND TEST",0
s_device:	dc.b	"SOUND DEVICE: PLAYING",0
s_nodevice:	dc.b	"NO SOUND DEVICE: THE SOUNDS PLAY IN SILENCE",0
s_master:	dc.b	"MASTER",0
s_alloff:	dc.b	"ALL OFF",0
s_sndon:	dc.b	"SOUND ON",0
s_sndoff:	dc.b	"SOUND OFF",0
mixnames:	dc.b	"MIX /1",0,0,"MIX /2",0,0,"MIX /4",0,0,"MIX /8",0,0	; (8 bytes each)
		dc.b	"MIX /16",0,"MIX /32",0
s_ends:		dc.b	"ENDS ",0
s_last:		dc.b	"  LAST ",0
s_help:		dc.b	"1-8 PLAY  SPACE ALL OFF  RIGHT BUTTON: A SLIDER BACK  Q QUIT",0
s_nomouse:	dc.b	"NO MOUSE SUPPORT IN ROM",0
	even

; ---- variables
rhead:		dc.w	0		; the event ring: where the callback puts the next
rtail:		dc.w	0		; where the main loop takes the next
drag:		dc.w	0		; the slider being dragged (-1: none)
dragsnd:	dc.w	0		; and its sound
bg:		dc.w	0		; the background the sliders are drawn on
ends:		dc.l	0		; end of sound interrupts so far (sndirq counts them)
shownends:	dc.l	0		; the count on the screen
lastend:	dc.b	0		; the voice of the last one
master:		dc.b	0		; the master volume's place
mixsel:		dc.b	0		; IO_SND_MIX
mute:		dc.b	0		; the sounds muted (bit n: sound n)
solo:		dc.b	0		; and soloed
showplay:	dc.b	0		; the lights on the screen (bit n: sound n)
lightdirty:	dc.b	0		; the lights to draw again
lasttick:	dc.b	0
oldmode:	dc.b	0
	even
sl:		ds.b	4*8		; each sound's slider places: volume, pan, rate, filter
shownpos:	ds.l	8		; each sound's place on the screen
strbuf:		ds.b	64
ring:		ds.b	RINGN*8

	include	"audiosnd.i"
	org	$30000
	incbin	"audiosnd.bin"
