; abyssal68.s - Abyssal Salvage (docs/abyssal.md) for the 68000. abyssal816.a is the same
; game for the 65816, routine for routine.
;
; Load it at $20000 and run it: ./bload -a 20000h abyssal/abyssal68.bin, then G 20000. It
; needs fconsole (the mouse) and the system ROM (docs/mouse.md).
;
; A salvage sub gathers the pearls of each wave, then leaves through the hatch. It's
; steered with the mouse: the sub swims to wherever the reticle is, accelerating harder
; the farther away it is.
;
; The hardware does the drawing:
; * the tile layer: the wave's scenery (abyssalgen.py's tiles, a set for each part of the
;   deep);
; * the video memory over the layer (see-through where it's KEY): the status bar, the
;   pearls and pickups (copied in with the blitter's transparent copy);
; * sprites: everything that moves, and the mouse's reticle.
;
; Memory: the program at $20000; the graphics and waves at $30000 (abyssalgen.py); the
; sounds at $130000 (abyssalsnd.py); the sprite table at $160000; the layer's map at
; $161000; the MLI's I/O buffer (the high scores, ABYSSAL.HI) at $162000.

SYSVEC		equ	$1030		; the system ROM's calls (docs/mouse.md)
MOUSE_ON	equ	16
MOUSE_OFF	equ	17
MOUSE_SHOW	equ	18
MOUSE_SHAPE	equ	20
MOUSE_CUSTOM	equ	21
MOUSE_STATE	equ	22
MOUSE_CALLBACK	equ	24
MOUSE_SPRITE	equ	25

IO_KEYQ_SIZE	equ	$1bfc00
IO_KEYQ_WAITING	equ	$1bfc01
IO_KEYQ_DEQUEUE	equ	$1bfc02
IO_KEYQ_CLEAR	equ	$1bfc03
IO_CON_CLS	equ	$1bfc10
IO_CON_CHAROUT	equ	$1bfc12
IO_CON_CURSORH	equ	$1bfc14
IO_CON_CURSORV	equ	$1bfc15
IO_VIDMODE	equ	$1bfc20
IO_RANDBYTE	equ	$1bfc21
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
IO_GR_SPRITE_TABLE equ	$1bfc80
IO_GR_LAYER	equ	$1bfc84
IO_GR_BLIT_SRC	equ	$1bfc88
IO_GR_BLIT_STRIDE equ	$1bfc8b
IO_GR_BLIT_COLOR equ	$1bfc8d
IO_GR_CHAR	equ	$1bfc8f
IO_GR_CHAR_SCALE equ	$1bfc9a
IO_GR_CHAR_BG	equ	$1bfc9b

SPRTAB		equ	$160000		; the sprite table
MAPBUF		equ	$161000		; the layer's map: 15 x 8 tiles of 32 x 32
IOBUF		equ	$162000		; the MLI's I/O buffer (1K)
MLI		equ	$1010		; the MLI (docs/mli-asm.md)
HISIZE		equ	84		; ABYSSAL.HI: "AS", the best wave reached, 0, then 10 of:
HIENT		equ	8		; the score (32 bits, little endian), 3 initials, the wave
KEY		equ	$0f0f		; see-through: sprites, and the video memory over the layer
SPRSIZE		equ	18		; a sprite in the table: 14 bytes, then its picture's address
PLAYY		equ	16		; the playfield's top on the screen (the status bar above)
PW		equ	480
PH		equ	256
SELY		equ	184		; the title's wave selector: its row, its arrows' places
SELLX		equ	162
SELRX		equ	306

; the sprite slots (63, and the mouse's reticle: the hardware's 64)
SL_SUB		equ	0
SL_DART		equ	1		; 1-4
SL_FX		equ	5		; 5-12: explosions
SL_CRE		equ	13		; 13-36: creatures
SL_SHOT		equ	37		; 37-42: creatures' shots (spines, shells)
SL_POOL		equ	43		; 43-52: long bodies' segments and lures, given out each frame
SL_INK		equ	53		; 53-56: ink (over the creatures and the sub: it hides them)
NSLOTS		equ	57
NCRE		equ	24
NSHOT		equ	6
NPOOL		equ	10
NINK		equ	4
EELHIST		equ	64		; the electric eel's path: its head's last 64 places
NDARTS		equ	4
NFX		equ	8
NTHINGS		equ	48

; the steering (per frame, in 1/256 pixels): the sub swims to the reticle, accelerating
; toward it by the distance (up to FOLLOWMAX pixels) x FOLLOWGAIN / 64 a frame: the
; farther, the harder. The drag (5/64 a frame, at least 1) slows it as it gets there;
; within FOLLOWDEAD pixels it's there (no push)
FOLLOWGAIN	equ	46
FOLLOWMAX	equ	160
FOLLOWDEAD	equ	2
TOPSPEED	equ	1382		; 5.4 pixels a frame at most
DARTSPEED	equ	8*256

; the creatures
SHRIMPDASH	equ	1613		; a mantis shrimp's dash: 6.3 pixels a frame
SHRIMPWAIT	equ	60		; and the 2 seconds it waits between
OCTOSPEED	equ	230		; an octopus crawls 0.9 pixels a frame
MORAYREACH	equ	72		; a moray strikes this far out of its cave,
MORAYSENSE	equ	100		; at a sub this near it,
MORAYREST	equ	60		; and rests this long after
MINEBLAST	equ	48		; a mine's blast reaches this far
PUFFSPEED	equ	150		; a pufferfish swims 0.6 pixels a frame,
PUFFTIME	equ	180		; and stays blown up for 6 seconds
SPINESPEED	equ	768		; its spines fly 3 pixels a frame
ANGLERSENSE	equ	56		; an anglerfish lunges at a sub this near its lure,
ANGLERLUNGE	equ	1280		; 5 pixels a frame
CRABSPEED	equ	128		; a hermit crab walks half a pixel a frame,
CRABTHROW	equ	75		; and throws a shell every 2.5 seconds
EELSPEED	equ	384		; an electric eel swims 1.5 pixels a frame
INKTIME		equ	120		; ink lasts 4 seconds
CURRENT		equ	20		; a current's push (1/256 pixels a frame, each frame)
VENTLIFT	equ	28		; a vent's

; a wave (abyssalgen.py): little endian words
WV_NAME		equ	0
WV_AIR		equ	24
WV_PART		equ	26
WV_SX		equ	28
WV_SY		equ	30
WV_PEARLS	equ	32
WV_THINGS	equ	34
WV_HX		equ	36		; the hatch's tile: column, row
WV_HY		equ	38
WV_HT		equ	40		; its tile number shut, and open
WV_HTO		equ	42
WV_MAP		equ	44		; 15 x 8 tile numbers
WV_CAP		equ	164		; the most creatures at once
WV_SPAWN	equ	166		; NSPAWN of: kind, first (frames), between, the most
WV_LIST		equ	214

; a thing (a pearl, a pickup): 8 bytes
TH_KIND		equ	0		; O_ (0: gone)
TH_X		equ	2		; its middle, in the playfield
TH_Y		equ	4
TH_N		equ	6		; a chest's hits; then the frames its open lid shows
THSIZE		equ	8

; a dart, an explosion: 12 bytes
DA_ACT		equ	0		; frames it has left (0: none)
DA_X		equ	2		; .l (1/256 pixels)
DA_Y		equ	6
DA_VX		equ	10		; .w (a dart) / the frame (an explosion: DA_X, DA_Y in pixels)
DA_VY		equ	12
DASIZE		equ	14

; a creature: 32 bytes
CR_T		equ	0		; C_ (0: none)
CR_X		equ	2		; .l its middle (1/256 pixels, in the playfield)
CR_Y		equ	6		; .l
CR_VX		equ	10		; its speed (1/256 pixels a frame)
CR_VY		equ	12
CR_ST		equ	14		; its state (each kind its own)
CR_TM		equ	16		; a timer
CR_HP		equ	18		; hits it can still take
CR_A		equ	20		; frames since it came (for its pictures)
CR_H		equ	22		; its heading, 0-7 (its picture)
CR_L		equ	24		; (a fish) its leader's number; its own: it leads
CR_OX		equ	26		; (a fish) its place in the school, from the leader
CR_OY		equ	28
CRSIZE		equ	32
; (a moray: CR_OX, CR_OY its cave; CR_L how far out its head is; CR_VX, CR_VY the way it
; strikes, x 256. An anglerfish: CR_OX, CR_OY where it waits; CR_H 0 facing right, 1
; left. A mine: CR_OY where it bobs. An eel: CR_OY the middle of its wave; CR_L its phase.
; An octopus: CR_ST 1 while it carries a pearl)

; a shot: 16 bytes
SH_ACT		equ	0		; frames it has left (0: none)
SH_X		equ	2		; .l (1/256 pixels)
SH_Y		equ	6
SH_VX		equ	10
SH_VY		equ	12
SH_K		equ	14		; 0 a spine, 1 a shell (+ 256: it has bounced)
SHSIZE		equ	16

; an ink cloud: 6 bytes: frames left (0: none), its middle
INKSIZE		equ	6

; the sub's states
ST_PLAY		equ	0
ST_DEAD		equ	1		; blowing up
ST_OUT		equ	2		; through the hatch
ST_OVER		equ	3		; no subs left

RINGN		equ	64

; a word D to the soft switches, low byte first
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

; a 3 byte little endian pointer
	macro	PTR24
	dc.b	(\1)&$ff,((\1)>>8)&$ff,((\1)>>16)&$ff
	endm

	org	$20000

start:
	movem.l	d0-d7/a0-a6,-(sp)
	move.l	sp,oldsp
	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	move.b	d0,IO_KEYQ_CLEAR
	clr.w	rhead
	clr.w	rtail
	bsr	snd_init
	bsr	sprinit
	moveq	#MOUSE_SPRITE,d0	; the cursor's sprite after ours
	jsr	SYSVEC
	bcs	nomouse
	move.l	a0,d0
	move.l	lastslot,a0
	lea	8(a0),a0
	bsr	stle32
	moveq	#MOUSE_CALLBACK,d0
	lea	callback(pc),a0
	jsr	SYSVEC
	moveq	#MOUSE_ON,d0
	jsr	SYSVEC
	bcs	nomouse
	moveq	#MOUSE_CUSTOM,d0	; the reticle
	lea	cur_reticle,a0
	jsr	SYSVEC
	bsr	ticks
	move.w	d0,lastticks
	bsr	loadhi
.title:
	bsr	title
	tst.w	d0
	bne	.quit
	bsr	newgame
.wave:
	bsr	playwave		; D0: 0 the wave done, 1 the game over, 2 given up
	tst.w	d0
	bne	.title
	addq.w	#1,wave
	cmp.w	#NWAVES,wave
	bhs	.end
	moveq	#0,d0			; a sonar charge more every 5 waves (5 at most)
	move.w	wave,d0
	divu	#5,d0
	swap	d0
	tst.w	d0
	bne	.wave
	cmp.w	#5,sonar
	bhs	.wave
	addq.w	#1,sonar
	bra	.wave
.end:
	bsr	theend
	bra	.title
.quit:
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
	bsr	snd_quit
	clr.b	IO_GR_SPRITES_ON
	bsr	layeroff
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
	lea	s_nomouse(pc),a0
	moveq	#100,d1
	move.w	#$f44,d2
	moveq	#2,d3
	bsr	ctext
.w:
	tst.b	IO_KEYQ_SIZE
	beq	.w
	bra	exit

; ---- timing ------------------------------------------------------------------------------

; D0.W = IO_TICKS (60 a second)
ticks:
	moveq	#0,d0
	move.b	IO_TICKS+1,d0
	lsl.w	#8,d0
	move.b	IO_TICKS,d0
	rts

; wait for the next frame: 30 a second (2 ticks); a late frame doesn't make the next one
; early
waitframe:
	movem.l	d0-d1,-(sp)
.w:
	bsr	ticks
	move.w	d0,d1
	sub.w	lastticks,d1
	cmp.w	#2,d1
	blo	.w
	cmp.w	#6,d1
	bhi	.late
	addq.w	#2,lastticks
	bra	.x
.late:
	move.w	d0,lastticks
.x:
	addq.w	#1,frame
	bsr	mus_tick		; (the music goes on in every loop that waits)
	movem.l	(sp)+,d0-d1
	rts

; D0 = a random number 0 .. D1 - 1 (D1 up to 255)
random:
	move.b	d0,IO_RANDBYTE		; (writing it makes a new random byte)
	moveq	#0,d0
	move.b	IO_RANDBYTE,d0
	mulu	d1,d0
	lsr.l	#8,d0
	rts

; ---- the mouse ---------------------------------------------------------------------------

; the callback (interrupt time): D0 = the event, D1 = x, D2 = y, D3 = the button. Into the
; ring: a move behind a move replaces it; a press or release replaces the newest move if
; the ring is full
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

; the next event: D0 = the event, D1 = x, D2 = y, D3 = the button, carry clear; carry set
; if there's none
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
	rts

; wait for a click or a key: D0 = the key (upper case), or 0 for a click
waitclick:
	bsr	flushevents
	move.b	d0,IO_KEYQ_CLEAR
; (the same, keeping what's already typed)
waitmore:
.w:
	bsr	waitframe
	bsr	getevent
	bcs	.k
	cmp.w	#1,d0
	bne	.w
	moveq	#0,d0
	rts
.k:
	tst.b	IO_KEYQ_SIZE
	beq	.w
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bra	upper

; ---- the title ---------------------------------------------------------------------------

; the title's input: D0 = a key (upper case; the arrow keys 8, 11, 9, 10), or for the mouse:
; 0 a click (dive), 8 or 11 a click on the wave selector's left or right arrow, 9 or 10
; the wheel up or down
titlein:
	movem.l	d1-d3,-(sp)
.w:
	bsr	waitframe
	bsr	getevent
	bcs	.k
	cmp.w	#1,d0			; (presses only)
	bne	.w
	moveq	#9,d0			; the wheel
	cmp.w	#4,d3
	beq	.x
	moveq	#10,d0
	cmp.w	#5,d3
	beq	.x
	moveq	#0,d0			; a click: on an arrow?
	cmp.w	#SELY-6,d2
	blo	.x
	cmp.w	#SELY+18,d2
	bhi	.x
	cmp.w	#SELLX-24,d1
	blo	.x
	cmp.w	#SELRX+36,d1
	bhi	.x
	moveq	#8,d0
	cmp.w	#SELLX+36,d1
	bls	.x
	moveq	#11,d0
	cmp.w	#SELRX-24,d1
	bhs	.x
	moveq	#0,d0
	bra	.x
.k:
	tst.b	IO_KEYQ_SIZE
	beq	.w
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
.x:
	movem.l	(sp)+,d1-d3
	rts

; D0 = 0 to play, 1 to quit
title:
	movem.l	d1-d4/a0,-(sp)
	moveq	#MUS_TITLE,d0
	bsr	mus_start
.top:
	bsr	hideall
	moveq	#0,d0			; the first wave's scenery behind
	bsr	loadmap
	bsr	layeron
	bsr	clearplay
	moveq	#0,d0
	moveq	#0,d1
	move.w	#PW,d2
	moveq	#PLAYY,d3
	moveq	#0,d4
	bsr	fillrect
	lea	s_title(pc),a0
	moveq	#56,d1
	move.w	#$8ef,d2
	moveq	#4,d3
	bsr	ctext
	lea	s_sub(pc),a0
	moveq	#96,d1
	move.w	#$fd8,d2
	moveq	#1,d3
	bsr	ctext
	lea	s_help1(pc),a0
	move.w	#150,d1
	move.w	#$cde,d2
	bsr	ctext
	lea	s_help2(pc),a0
	move.w	#162,d1
	bsr	ctext
	lea	s_help3(pc),a0
	move.w	#174,d1
	bsr	ctext
	lea	s_quitkey(pc),a0
	move.w	#220,d1
	move.w	#$9ab,d2
	bsr	ctext
	tst.w	hierr
	beq	.he
	lea	s_hierr(pc),a0		; (the file was there, but couldn't be read)
	move.w	#236,d1
	move.w	#$f86,d2
	moveq	#1,d3
	bsr	ctext
.he:
	tst.l	hiscore
	beq	.k0
	lea	strbuf,a0		; the high score
	lea	s_hi(pc),a1
	bsr	strcpy
	move.l	hiscore,d0
	moveq	#7,d1
	bsr	putnum
	lea	strbuf,a0
	moveq	#2,d1
	move.w	#$ff8,d2
	moveq	#1,d3
	bsr	ctext
.k0:
	bsr	flushevents		; (once: typed digits shouldn't be lost)
	move.b	d0,IO_KEYQ_CLEAR
.k:
	bsr	showstart
	bsr	titlein
	tst.b	d0
	beq	.play
	cmp.b	#8,d0			; left (the arrow key, or the left arrow clicked), down,
	beq	.dn			; or -: a wave back
	cmp.b	#10,d0
	beq	.dn
	cmp.b	#'-',d0
	beq	.dn
	cmp.b	#11,d0			; right, up, + (or =): a wave on
	beq	.up
	cmp.b	#9,d0
	beq	.up
	cmp.b	#'+',d0
	beq	.up
	cmp.b	#'=',d0
	bne	.nd
.up:
	move.w	startwave,d0		; (up to the last wave)
	addq.w	#1,d0
	cmp.w	#NWAVES,d0
	bhs	.k
	move.w	d0,startwave
	bra	.k
.dn:
	tst.w	startwave
	beq	.k
	subq.w	#1,startwave
	bra	.k
.nd:
	cmp.b	#' ',d0
	beq	.play
	cmp.b	#13,d0
	beq	.play
	cmp.b	#'T',d0			; T: the sound (all, effects only, none)
	bne	.nt
	bsr	snd_cycle
	bra	.k
.nt:
	cmp.b	#'H',d0			; H: the high scores
	bne	.nh
	moveq	#-1,d2
	moveq	#0,d3
	bsr	hitable
	bsr	waitclick
	bra	.top
.nh:
	cmp.b	#'Q',d0
	beq	.quit
	cmp.b	#27,d0
	bne	.k
.quit:
	moveq	#1,d0
	bra	.x
.play:
	moveq	#0,d0
.x:
	movem.l	(sp)+,d1-d4/a0
	rts

newgame:
	clr.l	score
	move.l	#25000,nextsub
	move.w	#3,subs
	move.w	#3,sonar
	move.w	startwave,wave
	rts

; the title's wave selector: "< WAVE nn >" (an arrow dim where it can't go), and under it
; how to use it
showstart:
	movem.l	d0-d4/a0-a1,-(sp)
	moveq	#0,d0
	move.w	#SELY,d1
	move.w	#PW,d2
	moveq	#16,d3
	move.w	#KEY,d4
	bsr	fillrect
	move.w	#SELY+22,d1
	moveq	#8,d3
	bsr	fillrect
	move.w	#NWAVES,d4		; D4: the last wave
	lea	strbuf,a0		; WAVE nn
	lea	s_wave(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	startwave,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	lea	strbuf,a0
	move.w	#SELY,d1
	move.w	#$fd8,d2
	moveq	#2,d3
	bsr	ctext
	lea	s_left(pc),a0		; the arrows
	move.w	#SELLX,d0
	move.w	#$8ef,d2
	tst.w	startwave
	bne	.l
	move.w	#$345,d2
.l:
	bsr	drawtext
	lea	s_right(pc),a0
	move.w	#SELRX,d0
	move.w	#$8ef,d2
	move.w	startwave,d1
	addq.w	#1,d1
	cmp.w	d4,d1
	blo	.r
	move.w	#$345,d2
.r:
	move.w	#SELY,d1
	bsr	drawtext
	lea	s_start(pc),a0		; the line under it
	move.w	#SELY+22,d1
	move.w	#$fff,d2
	moveq	#1,d3
	bsr	ctext
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; the end: every wave done
theend:
	moveq	#MUS_ENDING,d0
	bsr	mus_start
	bsr	hideall
	bsr	clearplay
	lea	s_end1(pc),a0
	moveq	#100,d1
	move.w	#$8ef,d2
	moveq	#2,d3
	bsr	ctext
	lea	s_end2(pc),a0
	move.w	#130,d1
	move.w	#$fff,d2
	moveq	#1,d3
	bsr	ctext
	bsr	waitclick
	bra	keephi

; the game is over: a score good enough goes in the table (the player types initials);
; the table (and the best wave reached) saved if they changed
keephi:
	movem.l	d0-d4/a0-a2,-(sp)
	move.l	score,d0
	beq	.save
	lea	hidata+4,a1		; its place: before the first lower score
	moveq	#0,d2
.f:
	bsr	ldle32
	cmp.l	d1,d0
	bhi	.ins
	lea	HIENT(a1),a1
	addq.w	#1,d2
	cmp.w	#10,d2
	blo	.f
	bra	.save
.ins:
	lea	hidata+HISIZE,a0	; the ones below move down (the last is dropped)
	lea	-HIENT(a0),a2
.sh:
	cmp.l	a1,a2
	beq	.put
	move.b	-(a2),-(a0)
	bra	.sh
.put:
	move.l	a1,a0
	bsr	stle32
	move.b	#' ',4(a1)
	move.b	#' ',5(a1)
	move.b	#' ',6(a1)
	move.w	wave,d0
	addq.w	#1,d0
	cmp.w	#NWAVES,d0
	bls	.w
	move.w	#NWAVES,d0
.w:
	move.b	d0,7(a1)
	move.w	#1,hichanged
	bsr	initials
.save:
	lea	hidata+4,a1		; (the best, for the title)
	bsr	ldle32
	move.l	d1,hiscore
	tst.w	hichanged
	beq	.x
	clr.w	hichanged
	bsr	savehi
	bcc	.x
	moveq	#-1,d2			; it couldn't be saved: say so
	moveq	#2,d3
	bsr	hitable
	bsr	waitclick
.x:
	movem.l	(sp)+,d0-d4/a0-a2
	rts

; the player types initials into entry D2 (A1): letters, digits, a space; backspace;
; return (or a click) when done
initials:
	movem.l	d0-d7,-(sp)
	moveq	#0,d7			; D7: how many typed (getevent uses D4)
	bsr	flushevents
	move.b	d0,IO_KEYQ_CLEAR
	bra	.d
.k:
	bsr	waitmore
	tst.b	d0
	beq	.x
	cmp.b	#13,d0
	beq	.x
	cmp.b	#8,d0
	beq	.bs
	cmp.b	#127,d0
	beq	.bs
	cmp.w	#3,d7
	bhs	.k
	cmp.b	#' ',d0
	beq	.ok
	cmp.b	#'0',d0
	blo	.k
	cmp.b	#'9',d0
	bls	.ok
	cmp.b	#'A',d0
	blo	.k
	cmp.b	#'Z',d0
	bhi	.k
.ok:
	move.b	d0,4(a1,d7.w)
	addq.w	#1,d7
	bra	.d
.bs:
	tst.w	d7
	beq	.k
	subq.w	#1,d7
	move.b	#' ',4(a1,d7.w)
.d:
	moveq	#1,d3
	bsr	hitable
	bra	.k
.x:
	movem.l	(sp)+,d0-d7
	rts

; the high score table on the playfield: D2 = the entry to light up (-1: none); D3 = 0
; "click to go on", 1 "type your initials", 2 "couldn't be saved"
hitable:
	movem.l	d0-d5/a0-a2,-(sp)
	move.w	d2,d5			; D5: the one lit up
	bsr	hideall
	bsr	clearplay
	lea	s_hitable(pc),a0
	moveq	#PLAYY+20,d1
	move.w	#$8ef,d2
	move.w	d3,-(sp)
	moveq	#2,d3
	bsr	ctext
	move.w	(sp)+,d3
	lea	hidata+4,a2
	moveq	#0,d4			; D4: the entry
.e:
	lea	strbuf,a0
	moveq	#0,d0
	move.w	d4,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	move.b	#' ',(a0)+
	move.b	#' ',(a0)+
	move.l	a1,-(sp)
	move.l	a2,a1
	bsr	ldle32
	move.l	(sp)+,a1
	tst.l	d1			; (none yet: dashes)
	bne	.n
	lea	s_hinone(pc),a1
	bsr	strcpy
	bra	.row
.n:
	move.b	4(a2),(a0)+
	move.b	5(a2),(a0)+
	move.b	6(a2),(a0)+
	move.b	#' ',(a0)+
	move.b	#' ',(a0)+
	move.l	a1,-(sp)
	move.l	a2,a1
	bsr	ldle32
	move.l	(sp)+,a1
	move.l	d1,d0
	moveq	#7,d1
	bsr	putnum
	lea	s_hiwave(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.b	7(a2),d0
	moveq	#2,d1
	bsr	putnum
.row:
	lea	strbuf,a0
	move.w	d4,d1			; its row
	mulu	#16,d1
	add.w	#PLAYY+60,d1
	move.w	#$cde,d2
	cmp.w	d5,d4
	bne	.c
	move.w	#$ff8,d2
.c:
	move.w	d3,-(sp)
	moveq	#1,d3
	bsr	ctext
	move.w	(sp)+,d3
	lea	HIENT(a2),a2
	addq.w	#1,d4
	cmp.w	#10,d4
	blo	.e
	lea	s_higo(pc),a0		; the line at the bottom
	move.w	#$9ab,d2
	tst.w	d3
	beq	.b
	lea	s_hitype(pc),a0
	move.w	#$fff,d2
	cmp.w	#1,d3
	beq	.b
	lea	s_hisave(pc),a0
	move.w	#$f86,d2
.b:
	move.w	#PLAYY+232,d1
	moveq	#1,d3
	bsr	ctext
	movem.l	(sp)+,d0-d5/a0-a2
	rts

; read ABYSSAL.HI (in the prefix) into hidata; none (or not one of ours): an empty table.
; hierr: nonzero if it was there but couldn't be read
loadhi:
	movem.l	d0-d2/d6/a0-a1/a6,-(sp)
	clr.w	hierr
	clr.w	hichanged
	MLICALL	$c8,p_open		; OPEN
	beq	.o
	cmp.b	#$46,d0			; (not there: fine, a new table)
	beq	.new
	cmp.b	#$45,d0
	beq	.new
	bra	.bad
.o:
	move.b	p_open+7,p_rw+1
	move.b	p_open+7,p_close+1
	MLICALL	$ca,p_rw		; READ
	move.w	d0,d2
	MLICALL	$cc,p_close		; CLOSE
	tst.b	d2
	bne	.bad
	cmp.b	#HISIZE,p_rw+7		; (all of it, and ours?)
	bne	.bad
	cmp.b	#'A',hidata
	bne	.bad
	cmp.b	#'S',hidata+1
	bne	.bad
	bra	.x
.bad:
	move.w	#1,hierr
.new:
	lea	hidata,a0
	moveq	#HISIZE-1,d1
.c:
	clr.b	(a0)+
	dbra	d1,.c
	move.b	#'A',hidata
	move.b	#'S',hidata+1
	move.b	#1,hidata+2
.x:
	lea	hidata+4,a1
	bsr	ldle32
	move.l	d1,hiscore
	movem.l	(sp)+,d0-d2/d6/a0-a1/a6
	rts

; write hidata to ABYSSAL.HI (a BIN file): carry set if it couldn't be
savehi:
	movem.l	d0-d2/d6/a6,-(sp)
	MLICALL	$c1,p_destroy		; DESTROY (an error: there was none)
	MLICALL	$c0,p_create		; CREATE
	bne	.err
	MLICALL	$c8,p_open		; OPEN
	bne	.err
	move.b	p_open+7,p_rw+1
	move.b	p_open+7,p_close+1
	MLICALL	$cb,p_rw		; WRITE
	move.w	d0,d2
	MLICALL	$cc,p_close		; CLOSE
	tst.b	d2
	bne	.err
	tst.b	d0
	bne	.err
	movem.l	(sp)+,d0-d2/d6/a6
	andi	#$fe,ccr
	rts
.err:
	movem.l	(sp)+,d0-d2/d6/a6
	ori	#1,ccr
	rts

; ---- a wave ------------------------------------------------------------------------------

; play wave `wave`: D0 = 0 done, 1 the game is over, 2 given up
playwave:
	movem.l	d1-d7/a0-a6,-(sp)
	move.w	wave,d0
	bsr	loadwave
	moveq	#0,d1			; the best wave reached (kept with the high scores)
	move.b	hidata+2,d1
	addq.w	#1,d0
	cmp.w	d1,d0
	bls	.nb
	move.b	d0,hidata+2
	move.w	#1,hichanged
.nb:
	bsr	layeron
	bsr	drawwave
	move.l	wvptr,a1		; the music: the reef's (parts 0-1), the deep's below
	lea	WV_PART(a1),a1
	bsr	ldle16
	cmp.w	#2,d0
	slo	d0
	and.w	#1,d0
	eor.w	#1,d0
	add.w	#MUS_REEF,d0
	bsr	mus_start
	move.w	#60,banner		; "WAVE n: NAME" for 2 seconds
	bsr	drawbanner
	clr.w	lost			; (a sub lost this wave)
.frame:
	bsr	waitframe
	bsr	input
	tst.w	giveup
	bne	.giveup
	tst.w	paused
	bne	.frame
	bsr	movesub
	bsr	movedarts
	bsr	spawner
	bsr	creatures
	bsr	moveshots
	bsr	flows
	bsr	things
	bsr	bpearls
	bsr	effects
	bsr	airtick
	bsr	show
	tst.w	banner
	beq	.st
	subq.w	#1,banner
	bne	.st
	bsr	unbanner
.st:
	move.w	state,d0
	cmp.w	#ST_DEAD,d0
	bne	.ns
	subq.w	#1,stimer
	bne	.frame
	subq.w	#1,subs			; the next sub, or the end
	beq	.over
	bsr	respawn
	bra	.frame
.ns:
	cmp.w	#ST_OUT,d0
	bne	.frame
	subq.w	#1,stimer
	bne	.frame
	bsr	wavebonus		; out through the hatch
	moveq	#0,d0
	bra	.x
.over:
	move.w	#ST_OVER,state
	moveq	#MUS_OVER,d0
	bsr	mus_start
	bsr	hideall
	lea	s_over(pc),a0
	moveq	#110,d1
	move.w	#$f66,d2
	moveq	#3,d3
	bsr	ctext
	bsr	keephi
	moveq	#90,d1
.ow:
	bsr	waitframe
	dbra	d1,.ow
	bsr	waitclick
	moveq	#1,d0
	bra	.x
.giveup:
	bsr	keephi
	moveq	#2,d0
.x:
	movem.l	(sp)+,d1-d7/a0-a6
	rts

; set up wave D0: its map, its things, the sub at the start, full air
loadwave:
	movem.l	d0-d2/a0-a2,-(sp)
	bsr	loadmap
	lea	wavetab,a0
	lsl.w	#2,d0
	move.l	(a0,d0.w),a0
	move.l	a0,wvptr
	lea	WV_AIR(a0),a1		; the air: seconds x 30 frames
	bsr	ldle16
	mulu	#30,d0
	move.w	d0,air
	move.w	d0,airmax
	lea	WV_PEARLS(a0),a1
	bsr	ldle16
	move.w	d0,pearls
	lea	cre,a2			; no creatures, shots or ink (before the things: some
	move.w	#(NCRE*CRSIZE+NSHOT*SHSIZE+NINK*INKSIZE)/2-1,d2	; of them are creatures)
.cz:
	clr.w	(a2)+
	dbra	d2,.cz
	lea	things_,a2		; the things
	lea	WV_LIST(a0),a1
	moveq	#NTHINGS-1,d2
.t:
	bsr	ldle16
	move.w	d0,TH_KIND(a2)
	beq	.te
	addq.l	#2,a1
	bsr	ldle16
	move.w	d0,TH_X(a2)
	addq.l	#2,a1
	bsr	ldle16
	move.w	d0,TH_Y(a2)
	addq.l	#2,a1
	clr.w	TH_N(a2)
	cmp.w	#O_BPEARL,TH_KIND(a2)	; a black pearl: its worth (hundreds), 10000 in the last wave
	bne	.tb
	move.w	#50,TH_N(a2)
	cmp.w	#NWAVES-1,wave
	bne	.tb
	move.w	#100,TH_N(a2)
.tb:
	cmp.w	#O_MINE,TH_KIND(a2)	; a creature that stays put: placed, not a thing
	blo	.tn
	bsr	place
	bra	.t
.tn:
	lea	THSIZE(a2),a2
	dbra	d2,.t
	bra	.td
.te:
	lea	THSIZE(a2),a2		; (the rest: none)
	subq.w	#1,d2
	bmi	.td
.tz:
	clr.w	TH_KIND(a2)
	lea	THSIZE(a2),a2
	dbra	d2,.tz
.td:
	lea	darts,a2		; no darts or explosions
	moveq	#NDARTS+NFX-1,d2
.dz:
	clr.w	DA_ACT(a2)
	lea	DASIZE(a2),a2
	dbra	d2,.dz
	lea	WV_CAP(a0),a1
	bsr	ldle16
	move.w	d0,crecap
	lea	WV_SPAWN+2(a0),a1	; each kind's first comes after its first time
	lea	spawnt,a2
	moveq	#NSPAWN-1,d2
.sp:
	bsr	ldle16
	move.w	d0,(a2)+
	addq.l	#8,a1
	dbra	d2,.sp
	clr.w	stings
	clr.w	giveup
	clr.w	paused
	clr.w	streak
	bsr	respawn
	movem.l	(sp)+,d0-d2/a0-a2
	rts

; thing A2 is a creature that stays put (a mine, an anglerfish, a moray): it's placed
; among the creatures, and the thing is none (A2 stays, for the next)
place:
	movem.l	d0-d2/a0/a2,-(sp)
	move.w	TH_KIND(a2),d1
	move.w	TH_X(a2),d0
	swap	d0
	move.w	TH_Y(a2),d0
	clr.w	TH_KIND(a2)
	move.l	d0,-(sp)
	bsr	crefree
	move.l	(sp)+,d0
	bcs	.x
	moveq	#C_MINE,d2
	cmp.w	#O_MINE,d1
	beq	.k
	moveq	#C_ANGLER,d2
	cmp.w	#O_ANGLER,d1
	beq	.k
	moveq	#C_MORAY,d2
.k:
	bsr	crenew			; kind D2 at D0's halves (x, y)
.x:
	movem.l	(sp)+,d0-d2/a0/a2
	rts

; creature A2 made kind D2, at x = D0's high word, y = its low word (pixels): its
; starting numbers
crenew:
	movem.l	d0-d2,-(sp)
	move.w	d2,CR_T(a2)
	move.w	d0,CR_OY(a2)		; (where it lives)
	move.w	d0,d1
	ext.l	d1
	asl.l	#8,d1
	move.l	d1,CR_Y(a2)
	swap	d0
	move.w	d0,CR_OX(a2)
	ext.l	d0
	asl.l	#8,d0
	move.l	d0,CR_X(a2)
	clr.w	CR_VX(a2)
	clr.w	CR_VY(a2)
	clr.w	CR_ST(a2)
	clr.w	CR_A(a2)
	clr.w	CR_H(a2)
	clr.w	CR_L(a2)
	move.w	#SHRIMPWAIT,CR_TM(a2)
	add.w	d2,d2
	lea	crehp(pc),a0
	move.w	(a0,d2.w),CR_HP(a2)
	cmp.w	#C_ANGLER*2,d2		; an anglerfish faces the middle of the screen
	bne	.x
	cmp.w	#PW/2,CR_OX(a2)
	blo	.x
	move.w	#1,CR_H(a2)
.x:
	movem.l	(sp)+,d0-d2
	rts

; the sub back at the wave's start: still, safe for 2 seconds, full air, no stings
respawn:
	movem.l	d0/a0-a1,-(sp)
	move.l	wvptr,a0
	lea	WV_SX(a0),a1
	bsr	ldle16
	ext.l	d0
	asl.l	#8,d0
	move.l	d0,subx
	lea	WV_SY(a0),a1
	bsr	ldle16
	ext.l	d0
	asl.l	#8,d0
	move.l	d0,suby
	clr.w	subvx
	clr.w	subvy
	clr.w	heading
	clr.w	stun
	move.w	#60,invuln
	move.w	airmax,air
	clr.w	stings
	move.w	#ST_PLAY,state
	move.w	#1,statusdirty
	movem.l	(sp)+,d0/a0-a1
	rts

; the map of wave D0 into MAPBUF, and its part's tiles (for the layer) and which of them
; are solid
loadmap:
	movem.l	d0-d1/a0-a1,-(sp)
	lea	wavetab,a0
	lsl.w	#2,d0
	move.l	(a0,d0.w),a0
	lea	WV_PART(a0),a1
	bsr	ldle16
	lsl.w	#4,d0
	lea	parttab,a1
	move.l	(a1,d0.w),tileset
	move.l	4(a1,d0.w),solidset
	move.l	8(a1,d0.w),flowset
	move.l	12(a1,d0.w),animset
	lea	WV_MAP(a0),a0
	lea	MAPBUF,a1
	moveq	#MW*MH-1,d0
.m:
	move.b	(a0)+,(a1)+
	dbra	d0,.m
	movem.l	(sp)+,d0-d1/a0-a1
	rts

; the screen for a wave: the playfield's overlay clear (see-through), its things, the
; status bar
drawwave:
	bsr	hideall
	bsr	clearplay
	bsr	drawthings
	move.w	#1,statusdirty
	move.l	#-1,shownscore
	bra	status

; the video memory over the playfield: all see-through
clearplay:
	movem.l	d0-d4,-(sp)
	moveq	#0,d0
	moveq	#PLAYY,d1
	move.w	#PW,d2
	move.w	#PH,d3
	move.w	#KEY,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

; the banner: "WAVE n: NAME", in the middle of the playfield
drawbanner:
	movem.l	d0-d3/a0-a1,-(sp)
	lea	strbuf,a0
	lea	s_wave(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	wave,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	move.b	#':',(a0)+
	move.b	#' ',(a0)+
	move.l	wvptr,a1
	bsr	strcpy
	lea	strbuf,a0
	moveq	#PLAYY+40,d1
	move.w	#$fff,d2
	moveq	#2,d3
	bsr	ctext
	movem.l	(sp)+,d0-d3/a0-a1
	rts

; the banner gone: its rows see-through again, and the things in them drawn again
unbanner:
	movem.l	d0-d4,-(sp)
	moveq	#0,d0
	moveq	#PLAYY+40,d1
	move.w	#PW,d2
	moveq	#16,d3
	move.w	#KEY,d4
	bsr	fillrect
	bsr	drawthings
	movem.l	(sp)+,d0-d4
	rts

; every thing still there, drawn into the overlay
drawthings:
	movem.l	d0/a2,-(sp)
	lea	things_,a2
	moveq	#NTHINGS-1,d0
.t:
	tst.w	TH_KIND(a2)
	beq	.n
	bsr	drawthing
.n:
	lea	THSIZE(a2),a2
	dbra	d0,.t
	movem.l	(sp)+,d0/a2
	rts

; thing A2 drawn (the blitter's transparent copy of its picture)
drawthing:
	movem.l	d0-d3/a0,-(sp)
	move.w	TH_KIND(a2),d0
	cmp.w	#O_PEARL,d0
	bne	.b
	move.w	frame,d1		; (a pearl's sparkle goes round)
	lsr.w	#3,d1
	add.w	TH_X(a2),d1
	and.w	#3,d1
	lsl.w	#7,d1
	move.l	#spr_pearl0,a0
	adda.w	d1,a0
	moveq	#8,d3
	bra	.d
.b:
	cmp.w	#O_BPEARL,d0
	bne	.o
	move.w	frame,d1
	lsr.w	#3,d1
	and.w	#3,d1
	lsl.w	#7,d1
	move.l	#spr_bpearl0,a0
	adda.w	d1,a0
	moveq	#8,d3
	bra	.d
.o:
	moveq	#16,d3
	move.l	#spr_oxygen,a0
	cmp.w	#O_OXYGEN,d0
	beq	.d
	move.l	#spr_sonar,a0
	cmp.w	#O_SONAR,d0
	beq	.d
	move.l	#spr_chest,a0
	tst.w	TH_N(a2)
	bpl	.d
	move.l	#spr_chestopen,a0
.d:
	move.w	TH_X(a2),d0
	move.w	TH_Y(a2),d1
	add.w	#PLAYY,d1
	bsr	blitpic
	movem.l	(sp)+,d0-d3/a0
	rts

; thing A2 gone from the overlay
erasething:
	movem.l	d0-d4,-(sp)
	moveq	#16,d2
	moveq	#8,d0
	cmp.w	#O_PEARL,TH_KIND(a2)
	beq	.p
	cmp.w	#O_BPEARL,TH_KIND(a2)
	bne	.e
.p:
	moveq	#8,d2
	moveq	#4,d0
.e:
	move.w	d2,d3
	move.w	TH_X(a2),d1
	sub.w	d0,d1
	move.w	TH_Y(a2),d4
	sub.w	d0,d4
	add.w	#PLAYY,d4
	move.w	d1,d0
	move.w	d4,d1
	move.w	#KEY,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

; picture A0 (D3 x D3: 8 or 16) with its middle at D0, D1 on the screen: the blitter's
; transparent copy (KEY not drawn)
blitpic:
	movem.l	d0-d4,-(sp)
	move.b	#4,IO_GR_BLIT_MODE
	move.l	a0,d4
	move.b	d4,IO_GR_BLIT_SRC
	lsr.l	#8,d4
	move.b	d4,IO_GR_BLIT_SRC+1
	lsr.l	#8,d4
	move.b	d4,IO_GR_BLIT_SRC+2
	move.w	d3,d4			; the stride: 2 x the size
	add.w	d4,d4
	IOW	d4,IO_GR_BLIT_STRIDE
	move.w	#KEY,d4
	IOW	d4,IO_GR_BLIT_COLOR
	moveq	#0,d4
	IOW	d4,IO_GR_BLIT_X1
	IOW	d4,IO_GR_BLIT_Y1
	move.w	d3,d4
	subq.w	#1,d4
	IOW	d4,IO_GR_BLIT_X2
	IOW	d4,IO_GR_BLIT_Y2
	lsr.w	#1,d3
	sub.w	d3,d0
	sub.w	d3,d1
	IOW	d0,IO_GR_BLIT_DX
	IOW	d1,IO_GR_BLIT_DY
	move.b	#0,IO_GR_BLIT
	movem.l	(sp)+,d0-d4
	rts

; ---- the frame's work --------------------------------------------------------------------

; the keys and the mouse's buttons
input:
	movem.l	d0-d6/a0,-(sp)
.ev:
	bsr	getevent		; a right button press: sonar; the middle one: pause
	bcs	.keys
	cmp.w	#1,d0
	bne	.ev
	cmp.w	#2,d3
	bne	.e3
	bsr	pause
	bra	.ev
.e3:
	cmp.w	#3,d3
	bne	.ev
	tst.w	paused
	bne	.ev
	bsr	usesonar
	bra	.ev
.keys:
	tst.b	IO_KEYQ_SIZE
	beq	.x
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#27,d0
	bne	.k1
	move.w	#1,giveup
	bra	.keys
.k1:
	cmp.b	#' ',d0			; Space or P: pause
	beq	.p
	cmp.b	#'P',d0
	bne	.k2
.p:
	bsr	pause
	bra	.keys
.k2:
	cmp.b	#'T',d0
	bne	.keys
	bsr	snd_cycle
	bra	.keys
.x:
	movem.l	(sp)+,d0-d6/a0
	rts

; Space: paused (the sprites stay) until another Space; anything else keeps it paused
pause:
	eor.w	#1,paused
	movem.l	d0-d3/a0,-(sp)
	tst.w	paused
	beq	.off
	bsr	mus_hush
	lea	s_paused(pc),a0
	move.w	#PLAYY+100,d1
	move.w	#$ff8,d2
	moveq	#3,d3
	bsr	ctext
	bra	.x
.off:
	moveq	#0,d0			; (the words gone, the things there drawn again)
	move.w	#PLAYY+100,d1
	move.w	#PW,d2
	moveq	#24,d3
	move.w	#KEY,d4
	bsr	fillrect
	bsr	drawthings
	bsr	ticks			; (no jump in the frames)
	move.w	d0,lastticks
.x:
	movem.l	(sp)+,d0-d3/a0
	rts

; the drag on the speed at A0: 5/64 of it a frame (1/16 + 1/64), at least 1 (toward 0)
fdrag:
	movem.l	d0-d1,-(sp)
	move.w	(a0),d0
	beq	.x
	move.w	d0,d1
	asr.w	#6,d1
	asr.w	#4,d0
	add.w	d1,d0
	bne	.s
	moveq	#1,d0			; (only a small positive one: asr leaves -1 below 0)
.s:
	sub.w	d0,(a0)
.x:
	movem.l	(sp)+,d0-d1
	rts

; the sub: the steering (it swims to the reticle), the drag, the top speed, the walls;
; its darts (the left button held)
movesub:
	movem.l	d0-d7/a0,-(sp)
	moveq	#MOUSE_STATE,d0		; the pointer: D1, D2; the buttons: D3
	jsr	SYSVEC
	move.w	d3,buttons
	cmp.w	#ST_PLAY,state
	bne	.x
	tst.w	stun			; (stunned: no push, it coasts to a stop)
	beq	.go
	subq.w	#1,stun
	bra	.fd
.go:
	move.w	d1,d4			; the reticle from the sub (pixels)
	move.l	subx,d0
	asr.l	#8,d0
	sub.w	d0,d4
	move.w	d2,d5
	sub.w	#PLAYY,d5
	move.l	suby,d0
	asr.l	#8,d0
	sub.w	d0,d5
	bsr	dist			; D0: the distance
	cmp.w	#FOLLOWDEAD,d0		; (there: no push)
	bls	.fd
	move.w	d0,d6			; the push: the distance (FOLLOWMAX at most)
	cmp.w	#FOLLOWMAX,d6		; x FOLLOWGAIN / 64, toward the reticle
	bls	.f1
	move.w	#FOLLOWMAX,d6
.f1:
	mulu	#FOLLOWGAIN,d6
	lsr.w	#6,d6
	muls	d6,d4
	divs	d0,d4
	add.w	d4,subvx
	muls	d6,d5
	divs	d0,d5
	add.w	d5,subvy
.fd:
	lea	subvx,a0		; its drag: 5/64 a frame (at least 1, to a stop)
	bsr	fdrag
	lea	subvy,a0
	bsr	fdrag
.top:
	move.w	subvx,d4		; the top speed
	move.w	subvy,d5
	bsr	dist
	cmp.w	#TOPSPEED,d0
	bls	.move
	move.w	subvx,d1
	muls	#TOPSPEED,d1
	divs	d0,d1
	move.w	d1,subvx
	move.w	subvy,d1
	muls	#TOPSPEED,d1
	divs	d0,d1
	move.w	d1,subvy
.move:
	move.w	subvx,d0		; across: if it hits a wall, it bounces back at half speed
	ext.l	d0
	add.l	subx,d0
	move.l	suby,d1
	bsr	subhits
	bcs	.bx
	move.l	d0,subx
	bra	.my
.bx:
	move.w	subvx,d0
	asr.w	#1,d0
	neg.w	d0
	move.w	d0,subvx
.my:
	move.w	subvy,d1		; and up and down
	ext.l	d1
	add.l	suby,d1
	move.l	subx,d0
	bsr	subhits
	bcs	.by
	move.l	d1,suby
	bra	.head
.by:
	move.w	subvy,d1
	asr.w	#1,d1
	neg.w	d1
	move.w	d1,subvy
.head:
	move.w	subvx,d4		; the heading: the way it moves (when it moves)
	move.w	subvy,d5
	bsr	dist
	cmp.w	#40,d0
	blo	.fire
	bsr	angle32
	move.w	d0,heading
.fire:
	tst.w	cooldown
	beq	.f
	subq.w	#1,cooldown
	bra	.x
.f:
	btst	#0,buttons+1		; the left button held: a dart
	beq	.x
	tst.w	stun
	bne	.x
	bsr	firedart
.x:
	movem.l	(sp)+,d0-d7/a0
	rts

; D0 = about the length of D4, D5: the larger + 3/8 of the smaller
dist:
	movem.l	d4-d5,-(sp)
	tst.w	d4
	bpl	.a
	neg.w	d4
.a:
	tst.w	d5
	bpl	.b
	neg.w	d5
.b:
	cmp.w	d5,d4
	bhs	.c
	exg	d4,d5
.c:
	move.w	d5,d0			; 3/8 of the smaller
	add.w	d0,d0
	add.w	d5,d0
	lsr.w	#3,d0
	add.w	d4,d0
	movem.l	(sp)+,d4-d5
	rts

; D0 = the heading (0-31: 0 right, then clockwise, as the sub's pictures) of D4, D5
angle32:
	movem.l	d1-d5/a0,-(sp)
	moveq	#0,d3			; the signs: 1 x negative, 2 y negative
	tst.w	d4
	bpl	.a
	neg.w	d4
	moveq	#1,d3
.a:
	tst.w	d5
	bpl	.b
	neg.w	d5
	addq.w	#2,d3
.b:
	moveq	#0,d0			; the sector within the quarter (0-8): |y| x 256 against
	lea	slopes(pc),a0		; |x| x the tangents of the sectors' edges (x 256)
	moveq	#0,d1
	move.w	d5,d1
	lsl.l	#8,d1
	moveq	#7,d2
.s:
	move.w	(a0)+,d5
	mulu	d4,d5
	cmp.l	d5,d1
	blo	.q
	addq.w	#1,d0
	dbra	d2,.s
.q:
	cmp.w	#1,d3			; the quarter
	bne	.q2
	neg.w	d0			; x < 0, y >= 0: 16 - it
	add.w	#16,d0
	bra	.x
.q2:
	cmp.w	#3,d3
	bne	.q3
	add.w	#16,d0			; both < 0: 16 + it
	bra	.x
.q3:
	cmp.w	#2,d3
	bne	.x
	neg.w	d0			; y < 0: 32 - it
	add.w	#32,d0
.x:
	and.w	#31,d0
	movem.l	(sp)+,d1-d5/a0
	rts

; is the sub, with its middle at D0, D1 (1/256 pixels), in a wall? Carry set: yes. Its
; body is SUBW x SUBH pixels (abyssalgen.py checks every wave with it). Keeps every
; register
subhits:
	movem.l	d0-d3,-(sp)
	asr.l	#8,d0
	asr.l	#8,d1
	move.w	d0,d2
	move.w	d1,d3
	sub.w	#SUBW/2,d0
	sub.w	#SUBH/2,d1
	bsr	solidat
	bcs	.y
	move.w	d2,d0
	add.w	#SUBW/2-1,d0
	bsr	solidat
	bcs	.y
	move.w	d3,d1
	add.w	#SUBH/2-1,d1
	bsr	solidat
	bcs	.y
	move.w	d2,d0
	sub.w	#SUBW/2,d0
	bsr	solidat
.y:
	movem.l	(sp)+,d0-d3
	rts

; is playfield pixel D0, D1 solid (a solid tile, or off the playfield)? Carry set: yes.
; Keeps every register
solidat:
	movem.l	d0-d1/a0,-(sp)
	cmp.w	#PW,d0
	bhs	.y			; (negative too: unsigned)
	cmp.w	#PH,d1
	bhs	.y
	lsr.w	#5,d0
	lsr.w	#5,d1
	mulu	#MW,d1
	add.w	d0,d1
	lea	MAPBUF,a0
	moveq	#0,d0
	move.b	(a0,d1.w),d0
	move.l	solidset,a0
	tst.b	(a0,d0.w)
	bne	.y
	movem.l	(sp)+,d0-d1/a0
	andi	#$fe,ccr
	rts
.y:
	movem.l	(sp)+,d0-d1/a0
	ori	#1,ccr
	rts

; a dart from the sub's nose, the way it faces (as fast as DARTSPEED, plus the sub's own
; speed)
firedart:
	movem.l	d0-d2/a0-a1,-(sp)
	lea	darts,a0
	moveq	#NDARTS-1,d0
.f:
	tst.w	DA_ACT(a0)
	beq	.got
	lea	DASIZE(a0),a0
	dbra	d0,.f
	bra	.x
.got:
	move.w	#30,DA_ACT(a0)		; 1 second at most
	move.w	heading,d0
	add.w	d0,d0
	lea	hdx(pc),a1		; the heading's direction (x 256)
	move.w	(a1,d0.w),d1
	lea	hdy(pc),a1
	move.w	(a1,d0.w),d2
	move.w	d1,d0			; from 9 pixels out (the nose)
	muls	#9,d0
	ext.l	d0
	add.l	subx,d0
	move.l	d0,DA_X(a0)
	move.w	d2,d0
	muls	#9,d0
	ext.l	d0
	add.l	suby,d0
	move.l	d0,DA_Y(a0)
	muls	#DARTSPEED/256,d1
	add.w	subvx,d1
	move.w	d1,DA_VX(a0)
	muls	#DARTSPEED/256,d2
	add.w	subvy,d2
	move.w	d2,DA_VY(a0)
	move.w	#6,cooldown		; 0.2 seconds to the next
	moveq	#SFX_DART,d0
	bsr	sfxsub
.x:
	movem.l	(sp)+,d0-d2/a0-a1
	rts

; the darts: along; a wall stops one; one that meets a chest hits it
movedarts:
	movem.l	d0-d3/a0/a2,-(sp)
	lea	darts,a0
	moveq	#NDARTS-1,d3
.d:
	tst.w	DA_ACT(a0)
	beq	.n
	subq.w	#1,DA_ACT(a0)
	beq	.n
	move.w	DA_VX(a0),d0
	ext.l	d0
	add.l	d0,DA_X(a0)
	move.w	DA_VY(a0),d0
	ext.l	d0
	add.l	d0,DA_Y(a0)
	move.l	DA_X(a0),d0
	asr.l	#8,d0
	move.l	DA_Y(a0),d1
	asr.l	#8,d1
	bsr	solidat
	bcs	.stop
	lea	things_,a2		; a chest?
	moveq	#NTHINGS-1,d2
.c:
	cmp.w	#O_CHEST,TH_KIND(a2)
	bne	.cn
	tst.w	TH_N(a2)
	bmi	.cn
	move.w	TH_X(a2),d1
	sub.w	d0,d1
	bpl	.c1
	neg.w	d1
.c1:
	cmp.w	#10,d1
	bhs	.cn
	move.l	DA_Y(a0),d1
	asr.l	#8,d1
	sub.w	TH_Y(a2),d1
	bpl	.c2
	neg.w	d1
.c2:
	cmp.w	#10,d1
	bhs	.cn
	bsr	hitchest
	bra	.stop
.cn:
	lea	THSIZE(a2),a2
	dbra	d2,.c
	bra	.n
.stop:
	clr.w	DA_ACT(a0)
.n:
	lea	DASIZE(a0),a0
	dbra	d3,.d
	movem.l	(sp)+,d0-d3/a0/a2
	rts

; a dart hit chest A2: the third hit opens it, for a bonus: 500-2500 points, or (1 in 16)
; a sub. The open chest shows for 1.5 seconds
hitchest:
	movem.l	d0-d1,-(sp)
	addq.w	#1,TH_N(a2)
	cmp.w	#3,TH_N(a2)
	blo	.x
	move.w	#-45,TH_N(a2)		; open: its lid shows for 45 frames
	bsr	drawthing
	moveq	#SFX_CHEST,d0
	move.w	TH_X(a2),d1
	bsr	sfxat
	moveq	#16,d1
	bsr	random
	tst.w	d0
	bne	.pts
	cmp.w	#9,subs
	bhs	.pts
	addq.w	#1,subs
	move.w	#1,statusdirty
	moveq	#SFX_EXTRA,d0
	bsr	sfxmid
	bra	.x
.pts:
	moveq	#5,d1			; 500, 1000 ... 2500
	bsr	random
	addq.w	#1,d0
	mulu	#500,d0
	bsr	addscore
.x:
	movem.l	(sp)+,d0-d1
	rts

; the things: the sub takes what it touches; pearls sparkle; open chests go
things:
	movem.l	d0-d3/a2,-(sp)
	move.w	frame,d0		; (every 8 frames the pictures again: the sparkle)
	and.w	#7,d0
	bne	.t0
	bsr	drawthings
.t0:
	move.l	subx,d2
	asr.l	#8,d2
	move.l	suby,d3
	asr.l	#8,d3
	lea	things_,a2
	moveq	#NTHINGS-1,d1
.t:
	move.w	TH_KIND(a2),d0
	beq	.n
	cmp.w	#O_CHEST,d0
	bne	.take
	tst.w	TH_N(a2)		; an open chest: its time
	bpl	.n
	addq.w	#1,TH_N(a2)
	bne	.n
	bsr	erasething
	clr.w	TH_KIND(a2)
	bra	.n
.take:
	cmp.w	#ST_PLAY,state
	bne	.n
	movem.l	d4-d5,-(sp)		; within PICKUP pixels of the sub's middle?
	move.w	TH_X(a2),d4
	sub.w	d2,d4
	move.w	TH_Y(a2),d5
	sub.w	d3,d5
	bsr	dist
	movem.l	(sp)+,d4-d5
	cmp.w	#PICKUP,d0
	bhi	.n
	bsr	take
.n:
	lea	THSIZE(a2),a2
	dbra	d1,.t
	tst.w	pearls			; the hatch, when it's open: in it, the wave is done
	bne	.x
	cmp.w	#ST_PLAY,state
	bne	.x
	lsr.w	#5,d2			; the sub's tile
	lsr.w	#5,d3
	move.l	a1,-(sp)
	move.l	wvptr,a1
	lea	WV_HX(a1),a1
	bsr	ldle16
	cmp.w	d0,d2
	bne	.nh
	move.l	wvptr,a1
	lea	WV_HY(a1),a1
	bsr	ldle16
	cmp.w	d0,d3
	bne	.nh
	move.w	#ST_OUT,state		; out
	move.w	#45,stimer
.nh:
	move.l	(sp)+,a1
.x:
	movem.l	(sp)+,d0-d3/a2
	rts

; the sub takes thing A2
take:
	movem.l	d0-d1/a0-a1,-(sp)
	move.w	TH_KIND(a2),d1
	bsr	erasething
	clr.w	TH_KIND(a2)
	cmp.w	#O_PEARL,d1
	bne	.b
	move.w	frame,d0		; the chime: higher in a quick run of pearls
	sub.w	pearltime,d0
	move.w	frame,pearltime
	cmp.w	#45,d0
	blo	.run
	move.w	#-1,streak
.run:
	cmp.w	#4,streak
	bge	.ch
	addq.w	#1,streak
.ch:
	moveq	#SFX_PEARL0,d0
	add.w	streak,d0
	bsr	sfxsub
	moveq	#0,d0			; 100 + 10 x the wave
	move.w	wave,d0
	addq.w	#1,d0
	mulu	#10,d0
	add.w	#100,d0
	bsr	addscore
	subq.w	#1,pearls
	bne	.x
	bsr	openhatch		; the last: the hatch opens
	bra	.x
.b:
	moveq	#SFX_PICKUP,d0		; (the other things)
	bsr	sfxsub
	cmp.w	#O_BPEARL,d1
	bne	.o
	moveq	#0,d0			; (what it's still worth)
	move.w	TH_N(a2),d0
	mulu	#100,d0
	bsr	addscore
	bra	.x
.o:
	cmp.w	#O_OXYGEN,d1
	bne	.s
	add.w	#15*30,air		; 15 seconds more (99 at most)
	cmp.w	#99*30,air
	bls	.o1
	move.w	#99*30,air
.o1:
	move.w	#1,statusdirty
	bra	.x
.s:
	cmp.w	#5,sonar		; a sonar charge (5 at most)
	bhs	.x
	addq.w	#1,sonar
	move.w	#1,statusdirty
.x:
	movem.l	(sp)+,d0-d1/a0-a1
	rts

; the black pearls: each drifts away from the sub when it comes near, and loses 100 of
; its worth a second; worth nothing, it's gone
bpearls:
	movem.l	d0-d5/a2,-(sp)
	lea	things_,a2
	moveq	#NTHINGS-1,d3
.t:
	cmp.w	#O_BPEARL,TH_KIND(a2)
	bne	.n
	moveq	#0,d0			; a second gone: 100 less
	move.w	frame,d0
	divu	#30,d0
	swap	d0
	tst.w	d0
	bne	.mv
	subq.w	#1,TH_N(a2)
	bgt	.mv
	bsr	erasething
	clr.w	TH_KIND(a2)
	bra	.n
.mv:
	btst	#0,frame+1		; (half a pixel a frame)
	bne	.n
	cmp.w	#ST_PLAY,state
	bne	.n
	move.l	subx,d0			; from the sub
	asr.l	#8,d0
	move.w	TH_X(a2),d4
	sub.w	d0,d4
	move.l	suby,d0
	asr.l	#8,d0
	move.w	TH_Y(a2),d5
	sub.w	d0,d5
	bsr	dist
	cmp.w	#100,d0
	bhs	.n
	bsr	erasething
	moveq	#0,d2			; across, away (unless there's a wall)
	tst.w	d4
	beq	.y
	moveq	#1,d2
	tst.w	d4
	bpl	.x1
	moveq	#-1,d2
.x1:
	move.w	d2,d0
	asl.w	#2,d0
	add.w	TH_X(a2),d0
	add.w	d2,d0
	move.w	TH_Y(a2),d1
	bsr	solidat
	bcs	.y
	add.w	d2,TH_X(a2)
.y:
	moveq	#0,d2			; down or up, away
	tst.w	d5
	beq	.d
	moveq	#1,d2
	tst.w	d5
	bpl	.y1
	moveq	#-1,d2
.y1:
	move.w	d2,d1
	asl.w	#2,d1
	add.w	TH_Y(a2),d1
	add.w	d2,d1
	move.w	TH_X(a2),d0
	bsr	solidat
	bcs	.d
	add.w	d2,TH_Y(a2)
.d:
	bsr	drawthing
.n:
	lea	THSIZE(a2),a2
	dbra	d3,.t
	movem.l	(sp)+,d0-d5/a2
	rts

; the hatch opens: its open tile in the map
openhatch:
	movem.l	d0-d1/a0-a1,-(sp)
	move.l	wvptr,a0
	lea	WV_HY(a0),a1
	bsr	ldle16
	mulu	#MW,d0
	move.w	d0,d1
	lea	WV_HX(a0),a1
	bsr	ldle16
	add.w	d0,d1
	lea	WV_HTO(a0),a1
	bsr	ldle16
	lea	MAPBUF,a0
	move.b	d0,(a0,d1.w)
	moveq	#SFX_HATCH,d0
	bsr	sfxmid
	movem.l	(sp)+,d0-d1/a0-a1
	rts

; D0.L more points; a sub more every 25000 (9 at most)
addscore:
	add.l	d0,score
	move.l	score,d0
	cmp.l	nextsub,d0
	blo	.x
	add.l	#25000,nextsub
	cmp.w	#9,subs
	bhs	.x
	addq.w	#1,subs
	move.w	#1,statusdirty
	moveq	#SFX_EXTRA,d0
	bsr	sfxmid
.x:
	rts

; an explosion at playfield pixel D0, D1 (its middle)
boom:
	movem.l	d2/a0,-(sp)
	lea	fx,a0
	moveq	#NFX-1,d2
.f:
	tst.w	DA_ACT(a0)
	beq	.g
	lea	DASIZE(a0),a0
	dbra	d2,.f
	bra	.x
.g:
	move.w	#24,DA_ACT(a0)		; 6 pictures, 4 frames each
	move.w	d0,DA_X(a0)
	move.w	d1,DA_Y(a0)
.x:
	movem.l	(sp)+,d2/a0
	rts

effects:
	movem.l	d0/a0,-(sp)
	lea	fx,a0
	moveq	#NFX-1,d0
.f:
	tst.w	DA_ACT(a0)
	beq	.n
	subq.w	#1,DA_ACT(a0)
.n:
	lea	DASIZE(a0),a0
	dbra	d0,.f
	tst.w	invuln
	beq	.x
	subq.w	#1,invuln
.x:
	movem.l	(sp)+,d0/a0
	rts

; the right button: a sonar charge: every creature on the screen destroyed
usesonar:
	movem.l	d0-d1,-(sp)
	cmp.w	#ST_PLAY,state
	bne	.x
	tst.w	sonar
	beq	.x
	subq.w	#1,sonar
	move.w	#1,statusdirty
	moveq	#SFX_SONAR,d0
	bsr	sfxsub
	move.l	subx,d0
	asr.l	#8,d0
	move.l	suby,d1
	asr.l	#8,d1
	bsr	boom
	movem.l	d2/a2,-(sp)		; every creature destroyed (and scored)
	lea	cre,a2
	moveq	#NCRE-1,d2
.c:
	tst.w	CR_T(a2)
	beq	.cn
	cmp.w	#C_OCTO,CR_T(a2)	; (an octopus drops what it carries)
	bne	.ck
	bsr	octodrop
.ck:
	bsr	crekill
.cn:
	lea	CRSIZE(a2),a2
	dbra	d2,.c
	movem.l	(sp)+,d2/a2
.x:
	movem.l	(sp)+,d0-d1
	rts

; the air: a frame less; at none, the sub is lost
airtick:
	cmp.w	#ST_PLAY,state
	bne	.x
	move.w	air,d0
	beq	.x
	subq.w	#1,air
	beq	killsub
	ext.l	d0			; a second gone: the gauge again
	divu	#30,d0
	swap	d0
	tst.w	d0
	bne	.x
	move.w	#1,airdirty
	cmp.w	#10*30,air		; under 10 seconds: the alarm each second
	bhs	.x
	moveq	#SFX_ALARM,d0
	bsr	sfxmid
.x:
	rts

; the sub is lost: it blows up; the next comes in 2 seconds
killsub:
	movem.l	d0-d1,-(sp)
	moveq	#SFX_BOOM,d0
	bsr	sfxsub
	move.w	#ST_DEAD,state
	move.w	#60,stimer
	move.w	#1,lost
	move.l	subx,d0
	asr.l	#8,d0
	move.l	suby,d1
	asr.l	#8,d1
	bsr	boom
	movem.l	(sp)+,d0-d1
	rts

; out through the hatch: the bonus for the air left and for no sub lost
wavebonus:
	movem.l	d0-d3/a0-a1,-(sp)
	moveq	#MUS_CLEAR,d0
	bsr	mus_start
	bsr	hideall
	moveq	#0,d0
	move.w	air,d0
	divu	#30,d0
	and.l	#$ffff,d0
	mulu	#50,d0
	tst.w	lost
	bne	.b
	add.l	#2000,d0
.b:
	move.l	d0,-(sp)
	bsr	addscore
	lea	strbuf,a0
	lea	s_cleared(pc),a1
	bsr	strcpy
	move.l	(sp)+,d0
	moveq	#5,d1
	bsr	putnum
	lea	strbuf,a0
	move.w	#PLAYY+110,d1
	move.w	#$8f8,d2
	moveq	#2,d3
	bsr	ctext
	move.w	#1,statusdirty
	bsr	status
	moveq	#59,d1
.w:
	bsr	waitframe
	dbra	d1,.w
	movem.l	(sp)+,d0-d3/a0-a1
	rts

; ---- sound ------------------------------------------------------------------------------

; effect D0 from x = D1 in the playfield: panned to where it is (keeps every register)
sfxat:
	movem.l	d1,-(sp)
	sub.w	#PW/2,d1		; -240 (the left edge) .. 240 (the right)
	asl.w	#7,d1
	bsr	sfx_play
	movem.l	(sp)+,d1
	rts

; effect D0 from where the sub is
sfxsub:
	movem.l	d1,-(sp)
	move.l	subx,d1
	asr.l	#8,d1
	bsr	sfxat
	movem.l	(sp)+,d1
	rts

; effect D0 in the middle
sfxmid:
	movem.l	d1,-(sp)
	moveq	#0,d1
	bsr	sfx_play
	movem.l	(sp)+,d1
	rts

	include	"../audio/snddrv68.i"

; ---- creatures --------------------------------------------------------------------------

; their arrivals: each kind of the wave's has a timer; when it runs out one comes (a fish:
; a school), if there's room for it, and the timer starts again
spawner:
	movem.l	d0-d4/a0-a2,-(sp)
	cmp.w	#ST_PLAY,state
	bne	.x
	move.l	wvptr,a0
	lea	WV_SPAWN(a0),a1
	lea	spawnt,a2
	moveq	#NSPAWN-1,d4
.k:
	bsr	ldle16			; the kind
	tst.w	d0
	beq	.n
	subq.w	#1,(a2)
	bgt	.n
	move.w	d0,d3			; D3: the kind
	move.l	a1,-(sp)
	addq.l	#4,a1			; the time between: the timer again
	bsr	ldle16
	move.w	d0,(a2)
	addq.l	#2,a1			; the most of this kind: how many more may come
	bsr	ldle16
	move.w	d0,d1
	move.w	d3,d0
	bsr	crecount		; D2: of this kind now; D0: all of them
	sub.w	d2,d1
	ble	.no
	move.w	crecap,d2
	sub.w	d0,d2
	ble	.no
	cmp.w	d2,d1			; D1: how many may come now
	bls	.c
	move.w	d2,d1
.c:
	cmp.w	#C_FISH,d3
	beq	.school
	moveq	#1,d1
.school:
	move.w	d3,d0
	bsr	arrive
.no:
	move.l	(sp)+,a1
.n:
	addq.l	#8,a1
	addq.l	#2,a2
	dbra	d4,.k
.x:
	movem.l	(sp)+,d0-d4/a0-a2
	rts

; D2 = how many creatures of kind D0 there are, D0 = how many of every kind
crecount:
	movem.l	d1/d3/a0,-(sp)
	moveq	#0,d2
	moveq	#0,d1
	lea	cre,a0
	moveq	#NCRE-1,d3
.c:
	tst.w	CR_T(a0)
	beq	.n
	addq.w	#1,d1
	cmp.w	CR_T(a0),d0
	bne	.n
	addq.w	#1,d2
.n:
	lea	CRSIZE(a0),a0
	dbra	d3,.c
	move.w	d1,d0
	movem.l	(sp)+,d1/d3/a0
	rts

; D1 creatures of kind D0 come in, at a place in open water at an edge of the playfield,
; at least 120 pixels from the sub (a school together, in a ring round its leader; an
; electric eel at the left or right edge; a hermit crab on the sea floor)
arrive:
	movem.l	d0-d7/a0-a2,-(sp)
	move.w	d0,d6			; D6: the kind, D7: how many
	move.w	d1,d7
	moveq	#15,d5			; (tries for a place)
.try:
	subq.w	#1,d5
	bmi	.x
	cmp.w	#C_CRAB,d6
	bne	.edge
	move.w	#PW-32,d1		; a crab: a column, then its floor from the bottom up
	bsr	random
	add.w	#16,d0
	move.w	d0,d2
	move.w	#PH-12,d3
.fl:
	move.w	d2,d0
	move.w	d3,d1
	bsr	solidat
	bcs	.fu
	add.w	#9,d1
	bsr	solidat
	bcs	.p			; open, with the floor under it
.fu:
	subq.w	#4,d3
	cmp.w	#16,d3
	bhs	.fl
	bra	.try
.edge:
	moveq	#4,d1			; an edge, and where along it
	cmp.w	#C_EEL,d6
	bne	.e4
	moveq	#2,d1			; (an eel: left or right)
.e4:
	bsr	random
	move.w	d0,d4
	cmp.w	#2,d4
	bhs	.ud
	move.w	#PH-48,d1		; left or right: 24 pixels in
	cmp.w	#C_EEL,d6
	bne	.lr
	move.w	#PH-128,d1		; (an eel: its wave kept within the water)
.lr:
	bsr	random
	add.w	#24,d0
	cmp.w	#C_EEL,d6
	bne	.lr2
	add.w	#32,d0
.lr2:
	move.w	d0,d3
	moveq	#24,d2
	tst.w	d4
	beq	.p
	move.w	#PW-24,d2
	bra	.p
.ud:
	move.w	#PW-48,d1		; top or bottom
	bsr	random
	add.w	#24,d0
	move.w	d0,d2
	moveq	#24,d3
	cmp.w	#2,d4
	beq	.p
	move.w	#PH-24,d3
.p:
	cmp.w	#C_EEL,d6		; (an eel swims over everything)
	beq	.far
	move.w	d2,d0			; open water, and the sub far enough away?
	move.w	d3,d1
	bsr	solidat
	bcs	.try
.far:
	movem.l	d4-d5,-(sp)		; (D5 counts the tries: kept)
	move.l	subx,d0
	asr.l	#8,d0
	sub.w	d2,d0
	move.w	d0,d4
	move.l	suby,d0
	asr.l	#8,d0
	sub.w	d3,d0
	move.w	d0,d5
	bsr	dist
	movem.l	(sp)+,d4-d5
	cmp.w	#120,d0
	blo	.try			; (too near the sub: another place)
	moveq	#-1,d4			; D4: the leader's number (a school)
	moveq	#0,d5			; D5: which one this is
.one:
	bsr	crefree			; A2: a free creature (none: no more)
	bcs	.x
	move.w	d2,d0
	swap	d0
	move.w	d3,d0
	movem.l	d2,-(sp)
	move.w	d6,d2
	bsr	crenew
	movem.l	(sp)+,d2
	cmp.w	#C_JELLY,d6
	bne	.nj
	move.w	#160,d1			; a jelly drifts a little across
	bsr	random
	sub.w	#80,d0
	move.w	d0,CR_VX(a2)
	moveq	#60,d1
	bsr	random
	move.w	d0,CR_TM(a2)		; (its first pulse)
	bra	.nx
.nj:
	cmp.w	#C_EEL,d6
	bne	.ne
	move.w	#EELSPEED,CR_VX(a2)	; an eel: across, from its side
	cmp.w	#PW/2,d2
	blo	.e1
	neg.w	CR_VX(a2)
	sub.l	#40*256,CR_X(a2)	; (from just off the screen)
	add.l	#64*256,CR_X(a2)
	bra	.e2
.e1:
	sub.l	#40*256,CR_X(a2)
.e2:
	clr.w	eelpos			; its path: all where it starts
	lea	eelhist,a0
	moveq	#EELHIST-1,d0
.eh:
	move.l	CR_X(a2),d1
	asr.l	#8,d1
	move.w	d1,(a0)+
	move.w	d3,(a0)+
	dbra	d0,.eh
	bra	.nx
.ne:
	cmp.w	#C_CRAB,d6
	bne	.nc
	move.w	#CRABSPEED,CR_VX(a2)	; a crab walks off one way or the other
	move.w	d2,d0
	and.w	#1,d0
	beq	.c1
	neg.w	CR_VX(a2)
.c1:
	move.w	#CRABTHROW,CR_TM(a2)
	bra	.nx
.nc:
	cmp.w	#C_PUFFER,d6
	bne	.nf
	move.w	#PUFFSPEED,CR_VX(a2)	; a pufferfish swims in from its side
	cmp.w	#PW/2,d2
	blo	.nx
	neg.w	CR_VX(a2)
	bra	.nx
.nf:
	cmp.w	#C_FISH,d6
	bne	.nx
	move.l	a2,d0			; a fish: the first leads; the rest in a ring round it
	sub.l	#cre,d0
	lsr.w	#5,d0
	tst.w	d4
	bpl	.fol
	move.w	d0,d4
.fol:
	move.w	d4,CR_L(a2)
	move.w	#30,CR_TM(a2)
	move.w	d5,d0
	and.w	#7,d0
	add.w	d0,d0
	lea	ringx(pc),a0
	move.w	(a0,d0.w),CR_OX(a2)
	lea	ringy(pc),a0
	move.w	(a0,d0.w),CR_OY(a2)
	move.w	CR_OX(a2),d0		; (it starts there)
	ext.l	d0
	asl.l	#8,d0
	add.l	d0,CR_X(a2)
	move.w	CR_OY(a2),d0
	ext.l	d0
	asl.l	#8,d0
	add.l	d0,CR_Y(a2)
.nx:
	addq.w	#1,d5
	cmp.w	d7,d5
	blo	.one
.x:
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; A2 = a free creature, carry clear; carry set: none
crefree:
	move.l	d0,-(sp)
	lea	cre,a2
	moveq	#NCRE-1,d0
.f:
	tst.w	CR_T(a2)
	beq	.g
	lea	CRSIZE(a2),a2
	dbra	d0,.f
	move.l	(sp)+,d0
	ori	#1,ccr
	rts
.g:
	move.l	(sp)+,d0
	andi	#$fe,ccr
	rts

; every creature: its own way of moving; then the sub and the darts
creatures:
	movem.l	d0-d7/a0-a2,-(sp)
	lea	cre,a2
	moveq	#NCRE-1,d7
.c:
	move.w	CR_T(a2),d0
	beq	.n
	addq.w	#1,CR_A(a2)
	cmp.w	#C_JELLY,d0
	bne	.c2
	bsr	jellymove
	bra	.hit
.c2:
	cmp.w	#C_FISH,d0
	bne	.c3
	bsr	fishmove
	bra	.hit
.c3:
	add.w	d0,d0			; the others: from the table
	lea	movetab(pc),a0
	move.w	(a0,d0.w),d0
	jsr	(a0,d0.w)
.hit:
	bsr	crehits
.n:
	lea	CRSIZE(a2),a2
	dbra	d7,.c
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; move creature A2 by its speed; a wall (or the playfield's edge) in the way bounces it
; back that way (the speed reversed). Carry set: it hit one
cremove:
	movem.l	d0-d3,-(sp)
	moveq	#0,d3			; (hit)
	move.w	CR_VX(a2),d0
	ext.l	d0
	add.l	CR_X(a2),d0
	move.l	d0,d2
	asr.l	#8,d0
	move.l	CR_Y(a2),d1
	asr.l	#8,d1
	bsr	solidat
	bcs	.bx
	move.l	d2,CR_X(a2)
	bra	.y
.bx:
	neg.w	CR_VX(a2)
	moveq	#1,d3
.y:
	move.w	CR_VY(a2),d1
	ext.l	d1
	add.l	CR_Y(a2),d1
	move.l	d1,d2
	asr.l	#8,d1
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	bsr	solidat
	bcs	.by
	move.l	d2,CR_Y(a2)
	bra	.r
.by:
	neg.w	CR_VY(a2)
	moveq	#1,d3
.r:
	tst.w	d3
	movem.l	(sp)+,d0-d3
	beq	.no
	ori	#1,ccr
	rts
.no:
	andi	#$fe,ccr
	rts

; a moon jelly: pulses up now and then, sinking slowly between; drifts a little across
jellymove:
	subq.w	#1,CR_TM(a2)
	bgt	.s
	move.w	#-300,CR_VY(a2)		; a pulse
	move.w	#60,CR_TM(a2)
	clr.w	CR_ST(a2)		; (CR_ST: frames since: the squeezed picture for 8)
.s:
	addq.w	#1,CR_ST(a2)
	cmp.w	#90,CR_VY(a2)		; sinking: up to 90
	bge	.m
	addq.w	#6,CR_VY(a2)
.m:
	movem.l	d0-d2,-(sp)		; a current carries it along
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	move.l	CR_Y(a2),d1
	asr.l	#8,d1
	bsr	flowat
	cmp.w	#1,d2
	bne	.j2
	add.w	#4,CR_VX(a2)
.j2:
	cmp.w	#2,d2
	bne	.j3
	sub.w	#4,CR_VX(a2)
.j3:
	movem.l	(sp)+,d0-d2
	bra	cremove

; a lanternfish: the leader wanders, turning now and then; the rest keep to their places
; round it. A dart near any of them scatters it for a moment
fishmove:
	movem.l	d0-d4/a0-a1,-(sp)
	tst.w	CR_ST(a2)		; scattering?
	beq	.f
	subq.w	#1,CR_ST(a2)
	bra	.go
.f:
	bsr	dartnear		; a dart within 32 pixels: flee it
	bcc	.nd
	move.w	#20,CR_ST(a2)
	move.w	d4,d0			; (D4, D5: from the dart)
	muls	#3,d0
	move.w	d0,CR_VX(a2)
	move.w	d5,d0
	muls	#3,d0
	move.w	d0,CR_VY(a2)
	bra	.go
.nd:
	move.w	CR_L(a2),d0		; the leader
	move.l	a2,d1
	sub.l	#cre,d1
	lsr.w	#5,d1
	cmp.w	d0,d1
	beq	.lead
	lea	cre,a0
	lsl.w	#5,d0
	adda.w	d0,a0
	cmp.w	#C_FISH,CR_T(a0)	; gone: this one leads now (and those that followed it
	beq	.fol			; find it the same way)
	move.w	d1,d0
	lea	cre,a0
	moveq	#NCRE-1,d2
.re:
	cmp.w	#C_FISH,CR_T(a0)
	bne	.re2
	move.w	CR_L(a0),d3
	cmp.w	CR_L(a2),d3
	bne	.re2
	move.w	d1,CR_L(a0)
.re2:
	lea	CRSIZE(a0),a0
	dbra	d2,.re
	move.w	d1,CR_L(a2)
	bra	.lead
.fol:
	move.w	CR_OX(a2),d0		; toward its place: (the place - where it is) / 16
	ext.l	d0
	asl.l	#8,d0
	add.l	CR_X(a0),d0
	sub.l	CR_X(a2),d0
	asr.l	#4,d0
	move.w	CR_VX(a2),d1		; the speed: 7/8 of it + that
	move.w	d1,d2
	asr.w	#3,d2
	sub.w	d2,d1
	add.w	d0,d1
	bsr	.clamp
	move.w	d1,CR_VX(a2)
	move.w	CR_OY(a2),d0
	ext.l	d0
	asl.l	#8,d0
	add.l	CR_Y(a0),d0
	sub.l	CR_Y(a2),d0
	asr.l	#4,d0
	move.w	CR_VY(a2),d1
	move.w	d1,d2
	asr.w	#3,d2
	sub.w	d2,d1
	add.w	d0,d1
	bsr	.clamp
	move.w	d1,CR_VY(a2)
	bra	.go
.lead:
	subq.w	#1,CR_TM(a2)		; the leader: now and then a turn
	bgt	.go
	move.w	#25,CR_TM(a2)
	moveq	#8,d1
	bsr	random
	add.w	d0,d0
	lea	dir8x(pc),a0
	move.w	(a0,d0.w),CR_VX(a2)
	lea	dir8y(pc),a0
	move.w	(a0,d0.w),CR_VY(a2)
.go:
	bsr	cremove
	movem.l	(sp)+,d0-d4/a0-a1
	rts
.clamp:					; (D1 within +- 600)
	cmp.w	#600,d1
	ble	.c1
	move.w	#600,d1
.c1:
	cmp.w	#-600,d1
	bge	.c2
	move.w	#-600,d1
.c2:
	rts

; is a dart within 32 pixels of creature A2? Carry set: yes, and D4, D5 = from the dart
; to the creature (pixels)
dartnear:
	movem.l	d0-d3/a0,-(sp)
	lea	darts,a0
	moveq	#NDARTS-1,d3
.d:
	tst.w	DA_ACT(a0)
	beq	.n
	move.l	CR_X(a2),d4
	sub.l	DA_X(a0),d4
	asr.l	#8,d4
	move.l	CR_Y(a2),d5
	sub.l	DA_Y(a0),d5
	asr.l	#8,d5
	bsr	dist
	cmp.w	#32,d0
	blo	.y
.n:
	lea	DASIZE(a0),a0
	dbra	d3,.d
	movem.l	(sp)+,d0-d3/a0
	andi	#$fe,ccr
	rts
.y:
	movem.l	(sp)+,d0-d3/a0
	ori	#1,ccr
	rts

; a mantis shrimp: hovers facing the sub for 2 seconds (SHRIMPWAIT), then dashes straight
; at where the sub was (SHRIMPDASH: 6.3 pixels a frame), until a wall stops it or the dash
; is spent; then again
shrimpmove:
	movem.l	d0-d5,-(sp)
	tst.w	CR_ST(a2)
	bne	.dash
	clr.w	CR_VX(a2)		; hovering: facing the sub
	clr.w	CR_VY(a2)
	bsr	tosub			; D4, D5: to the sub
	bsr	angle32
	addq.w	#2,d0
	lsr.w	#2,d0
	and.w	#7,d0
	move.w	d0,CR_H(a2)
	subq.w	#1,CR_TM(a2)
	bgt	.x
	bsr	dist			; dash: SHRIMPDASH toward it
	tst.w	d0
	beq	.x
	muls	#SHRIMPDASH,d4
	divs	d0,d4
	move.w	d4,CR_VX(a2)
	muls	#SHRIMPDASH,d5
	divs	d0,d5
	move.w	d5,CR_VY(a2)
	move.w	#1,CR_ST(a2)
	move.w	#25,CR_TM(a2)
	moveq	#SFX_DASH,d0
	move.l	CR_X(a2),d1
	asr.l	#8,d1
	bsr	sfxat
	bra	.x
.dash:
	bsr	cremove
	bcs	.stop
	subq.w	#1,CR_TM(a2)
	bgt	.x
.stop:
	clr.w	CR_ST(a2)
	move.w	#SHRIMPWAIT,CR_TM(a2)
.x:
	movem.l	(sp)+,d0-d5
	rts

; an octopus: crawls to the nearest pearl and takes it; then carries it to the nearer
; side of the screen, where it's gone (and so is the pearl)
octomove:
	movem.l	d0-d5/a0-a1,-(sp)
	tst.w	CR_ST(a2)
	bne	.carry
	bsr	nearpearl		; A1: the nearest pearl (0: none), D4, D5: to it
	cmp.w	#0,a1
	beq	.sub
	bsr	dist
	cmp.w	#10,d0
	bhs	.go
	move.l	a2,-(sp)		; got it
	move.l	a1,a2
	bsr	erasething
	clr.w	TH_KIND(a2)
	move.l	(sp)+,a2
	move.w	#1,CR_ST(a2)
	bra	.x
.sub:
	bsr	tosub			; (no pearls: toward the sub)
	bsr	dist
.go:
	tst.w	d0
	beq	.x
	muls	#OCTOSPEED,d4
	divs	d0,d4
	move.w	d4,CR_VX(a2)
	muls	#OCTOSPEED,d5
	divs	d0,d5
	move.w	d5,CR_VY(a2)
	bsr	cremove
	bra	.x
.carry:
	move.w	#OCTOSPEED/2,CR_VX(a2)	; to the nearer side (slowly: laden)
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	cmp.w	#PW/2,d0
	bhs	.r
	neg.w	CR_VX(a2)
.r:
	bsr	cremove
	bcc	.edge
	move.w	#OCTOSPEED/2,CR_VY(a2)	; (a wall: along it, up or down)
	btst	#5,CR_A+1(a2)
	beq	.edge
	neg.w	CR_VY(a2)
.edge:
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	cmp.w	#10,d0
	blt	.gone
	cmp.w	#PW-10,d0
	ble	.x
.gone:
	clr.w	CR_T(a2)		; off the screen with the pearl: it's lost
	bsr	pearlgone
.x:
	movem.l	(sp)+,d0-d5/a0-a1
	rts

; an octopus (A2) hit or destroyed while it carries a pearl: it drops it there
octodrop:
	movem.l	d0-d2/a1-a2,-(sp)
	tst.w	CR_ST(a2)
	beq	.x
	clr.w	CR_ST(a2)
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	move.l	CR_Y(a2),d1
	asr.l	#8,d1
	lea	things_,a1		; a free thing: the pearl there
	moveq	#NTHINGS-1,d2
.f:
	tst.w	TH_KIND(a1)
	beq	.g
	lea	THSIZE(a1),a1
	dbra	d2,.f
	bra	.x
.g:
	move.w	#O_PEARL,TH_KIND(a1)
	move.w	d0,TH_X(a1)
	move.w	d1,TH_Y(a1)
	clr.w	TH_N(a1)
	move.l	a1,a2
	bsr	drawthing
.x:
	movem.l	(sp)+,d0-d2/a1-a2
	rts

; A1 = the pearl nearest creature A2 (0: none), D4, D5 = from the creature to it
nearpearl:
	movem.l	d0-d3/a0,-(sp)
	sub.l	a1,a1
	move.w	#$7fff,d3		; (the nearest so far)
	lea	things_,a0
	moveq	#NTHINGS-1,d2
.t:
	cmp.w	#O_PEARL,TH_KIND(a0)
	bne	.n
	move.w	TH_X(a0),d4
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	sub.w	d0,d4
	move.w	TH_Y(a0),d5
	move.l	CR_Y(a2),d0
	asr.l	#8,d0
	sub.w	d0,d5
	bsr	dist
	cmp.w	d3,d0
	bhs	.n
	move.w	d0,d3
	move.l	a0,a1
.n:
	lea	THSIZE(a0),a0
	dbra	d2,.t
	cmp.w	#0,a1			; (to it)
	beq	.x
	move.w	TH_X(a1),d4
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	sub.w	d0,d4
	move.w	TH_Y(a1),d5
	move.l	CR_Y(a2),d0
	asr.l	#8,d0
	sub.w	d0,d5
.x:
	movem.l	(sp)+,d0-d3/a0
	rts

; a pearl is lost (carried off): one fewer to find; if it was the last, the hatch opens
pearlgone:
	subq.w	#1,pearls
	bne	.x
	bsr	openhatch
.x:
	rts

; an ink cloud where creature A2 is
inkcloud:
	movem.l	d0-d1/a0,-(sp)
	lea	inks,a0
	moveq	#NINK-1,d1
.f:
	tst.w	(a0)
	beq	.g
	addq.l	#INKSIZE,a0
	dbra	d1,.f
	bra	.x
.g:
	move.w	#INKTIME,(a0)
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	move.w	d0,2(a0)
	move.l	CR_Y(a2),d0
	asr.l	#8,d0
	move.w	d0,4(a0)
.x:
	movem.l	(sp)+,d0-d1/a0
	rts

; a moray: hidden in its cave; when the sub comes near, it strikes out at it, holds, and
; goes back; then rests
moraymove:
	movem.l	d0-d5,-(sp)
	move.w	CR_ST(a2),d0
	bne	.out
	tst.w	CR_TM(a2)		; resting?
	beq	.sense
	subq.w	#1,CR_TM(a2)
	bra	.place
.sense:
	cmp.w	#ST_PLAY,state		; the sub near: strike at it
	bne	.place
	move.l	subx,d4
	asr.l	#8,d4
	sub.w	CR_OX(a2),d4
	move.l	suby,d5
	asr.l	#8,d5
	sub.w	CR_OY(a2),d5
	bsr	dist
	cmp.w	#MORAYSENSE,d0
	bhs	.place
	tst.w	d0
	beq	.place
	asl.w	#8,d4			; the way: x 256 / the distance
	ext.l	d4
	divs	d0,d4
	move.w	d4,CR_VX(a2)
	asl.w	#8,d5
	ext.l	d5
	divs	d0,d5
	move.w	d5,CR_VY(a2)
	bsr	angle32
	addq.w	#2,d0
	lsr.w	#2,d0
	and.w	#7,d0
	move.w	d0,CR_H(a2)
	move.w	#1,CR_ST(a2)
	bra	.place
.out:
	cmp.w	#1,d0
	bne	.hold
	addq.w	#6,CR_L(a2)		; striking out
	cmp.w	#MORAYREACH,CR_L(a2)
	blo	.place
	move.w	#2,CR_ST(a2)
	move.w	#15,CR_TM(a2)
	bra	.place
.hold:
	cmp.w	#2,d0
	bne	.back
	subq.w	#1,CR_TM(a2)
	bgt	.place
	move.w	#3,CR_ST(a2)
	bra	.place
.back:
	subq.w	#6,CR_L(a2)		; going back
	bgt	.place
	clr.w	CR_L(a2)
	clr.w	CR_ST(a2)
	move.w	#MORAYREST,CR_TM(a2)
.place:
	move.w	CR_L(a2),d0		; its head: the cave + the way x how far out
	move.w	d0,d4
	muls	CR_VX(a2),d4
	move.w	CR_OX(a2),d1
	ext.l	d1
	asl.l	#8,d1
	add.l	d1,d4
	move.l	d4,CR_X(a2)
	move.w	d0,d5
	muls	CR_VY(a2),d5
	move.w	CR_OY(a2),d1
	ext.l	d1
	asl.l	#8,d1
	add.l	d1,d5
	move.l	d5,CR_Y(a2)
	movem.l	(sp)+,d0-d5
	rts

; a mine: bobs on its chain; one whose fuse is lit (a blast near it) goes off when it
; runs out
minemove:
	movem.l	d0-d1/a0,-(sp)
	move.w	CR_A(a2),d0
	lsr.w	#3,d0
	and.w	#7,d0
	add.w	d0,d0
	lea	bob(pc),a0
	move.w	(a0,d0.w),d0
	add.w	CR_OY(a2),d0
	ext.l	d0
	asl.l	#8,d0
	move.l	d0,CR_Y(a2)
	cmp.w	#2,CR_ST(a2)
	bne	.x
	subq.w	#1,CR_TM(a2)
	bgt	.x
	bsr	mineblast
.x:
	movem.l	(sp)+,d0-d1/a0
	rts

; mine A2 goes off: an explosion; within MINEBLAST, the sub is lost, other mines' fuses
; are lit, and every other creature is destroyed
mineblast:
	movem.l	d0-d5/a0/a2,-(sp)
	move.l	CR_X(a2),d2		; (its middle)
	move.l	CR_Y(a2),d3
	moveq	#SFX_BOOM,d0
	move.l	d2,d1
	asr.l	#8,d1
	bsr	sfxat
	bsr	crepop
	move.l	d2,d0			; a bigger explosion: three
	asr.l	#8,d0
	move.l	d3,d1
	asr.l	#8,d1
	subq.w	#8,d0
	bsr	boom
	add.w	#16,d0
	bsr	boom
	subq.w	#8,d0
	subq.w	#8,d1
	bsr	boom
	cmp.w	#ST_PLAY,state		; the sub
	bne	.c
	tst.w	invuln
	bne	.c
	move.l	subx,d4
	sub.l	d2,d4
	asr.l	#8,d4
	move.l	suby,d5
	sub.l	d3,d5
	asr.l	#8,d5
	bsr	dist
	cmp.w	#MINEBLAST,d0
	bhs	.c
	bsr	killsub
.c:
	lea	cre,a2			; the creatures
	moveq	#NCRE-1,d1
.k:
	tst.w	CR_T(a2)
	beq	.n
	move.l	CR_X(a2),d4
	sub.l	d2,d4
	asr.l	#8,d4
	move.l	CR_Y(a2),d5
	sub.l	d3,d5
	asr.l	#8,d5
	bsr	dist
	cmp.w	#MINEBLAST,d0
	bhs	.n
	cmp.w	#C_MINE,CR_T(a2)
	bne	.kill
	cmp.w	#2,CR_ST(a2)		; a mine: its fuse lit (a chain)
	beq	.n
	move.w	#2,CR_ST(a2)
	move.w	#6,CR_TM(a2)
	bra	.n
.kill:
	cmp.w	#C_OCTO,CR_T(a2)
	bne	.kk
	bsr	octodrop
.kk:
	bsr	crekill
.n:
	lea	CRSIZE(a2),a2
	dbra	d1,.k
	movem.l	(sp)+,d0-d5/a0/a2
	rts

; a pufferfish: swims slowly, turning now and then; blown up, it drifts until its time
; is up, then bursts
puffmove:
	movem.l	d0-d1/a0,-(sp)
	tst.w	CR_ST(a2)
	bne	.big
	subq.w	#1,CR_TM(a2)		; now and then a new way
	bgt	.m
	move.w	#60,CR_TM(a2)
	moveq	#8,d1
	bsr	random
	add.w	d0,d0
	lea	dir8x(pc),a0
	move.w	(a0,d0.w),d1
	asr.w	#1,d1
	move.w	d1,CR_VX(a2)
	lea	dir8y(pc),a0
	move.w	(a0,d0.w),d1
	asr.w	#1,d1
	move.w	d1,CR_VY(a2)
.m:
	bsr	cremove
	bra	.x
.big:
	move.w	CR_VX(a2),d0		; drifting to a stop
	asr.w	#4,d0
	sub.w	d0,CR_VX(a2)
	move.w	CR_VY(a2),d0
	asr.w	#4,d0
	sub.w	d0,CR_VY(a2)
	bsr	cremove
	subq.w	#1,CR_TM(a2)
	bgt	.x
	bsr	spines			; time's up: it bursts (no points)
	bsr	crepop
.x:
	movem.l	(sp)+,d0-d1/a0
	rts

; eight spines fly out from creature A2
spines:
	movem.l	d0-d2/a0-a1,-(sp)
	moveq	#0,d2
.s:
	bsr	shotfree		; A1: a free shot
	bcs	.x
	move.w	#40,SH_ACT(a1)
	move.l	CR_X(a2),SH_X(a1)
	move.l	CR_Y(a2),SH_Y(a1)
	move.w	d2,d0
	add.w	d0,d0
	lea	dir8x(pc),a0		; (1.3 pixels a frame: x 2.3 = 3)
	move.w	(a0,d0.w),d1
	muls	#SPINESPEED,d1
	divs	#330,d1
	move.w	d1,SH_VX(a1)
	lea	dir8y(pc),a0
	move.w	(a0,d0.w),d1
	muls	#SPINESPEED,d1
	divs	#330,d1
	move.w	d1,SH_VY(a1)
	clr.w	SH_K(a1)
	addq.w	#1,d2
	cmp.w	#8,d2
	blo	.s
.x:
	movem.l	(sp)+,d0-d2/a0-a1
	rts

; A1 = a free shot, carry clear; carry set: none
shotfree:
	move.l	d0,-(sp)
	lea	shots,a1
	moveq	#NSHOT-1,d0
.f:
	tst.w	SH_ACT(a1)
	beq	.g
	lea	SHSIZE(a1),a1
	dbra	d0,.f
	move.l	(sp)+,d0
	ori	#1,ccr
	rts
.g:
	move.l	(sp)+,d0
	andi	#$fe,ccr
	rts

; an anglerfish: waits with its lure out; a sub near the lure makes it lunge, then it
; goes back to its place and waits again
anglermove:
	movem.l	d0-d5,-(sp)
	move.w	CR_ST(a2),d0
	bne	.lunge
	tst.w	CR_TM(a2)
	beq	.sense
	subq.w	#1,CR_TM(a2)
	bra	.x
.sense:
	cmp.w	#ST_PLAY,state
	bne	.x
	bsr	lurepos			; D4, D5: the lure (pixels)
	move.l	subx,d0
	asr.l	#8,d0
	sub.w	d0,d4
	move.l	suby,d0
	asr.l	#8,d0
	sub.w	d0,d5
	bsr	dist
	cmp.w	#ANGLERSENSE,d0
	bhs	.x
	bsr	tosub			; lunge at the sub
	bsr	dist
	tst.w	d0
	beq	.x
	muls	#ANGLERLUNGE,d4
	divs	d0,d4
	move.w	d4,CR_VX(a2)
	muls	#ANGLERLUNGE,d5
	divs	d0,d5
	move.w	d5,CR_VY(a2)
	move.w	#1,CR_ST(a2)
	move.w	#12,CR_TM(a2)
	moveq	#SFX_DASH,d0
	move.l	CR_X(a2),d1
	asr.l	#8,d1
	bsr	sfxat
	bra	.x
.lunge:
	cmp.w	#1,d0
	bne	.back
	bsr	cremove
	subq.w	#1,CR_TM(a2)
	bgt	.x
	move.w	#2,CR_ST(a2)
	bra	.x
.back:
	move.w	CR_OX(a2),d4		; back to its place, 2 pixels a frame
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	sub.w	d0,d4
	move.w	CR_OY(a2),d5
	move.l	CR_Y(a2),d0
	asr.l	#8,d0
	sub.w	d0,d5
	bsr	dist
	cmp.w	#3,d0
	bhs	.b
	move.w	CR_OX(a2),d0		; there
	ext.l	d0
	asl.l	#8,d0
	move.l	d0,CR_X(a2)
	move.w	CR_OY(a2),d0
	ext.l	d0
	asl.l	#8,d0
	move.l	d0,CR_Y(a2)
	clr.w	CR_ST(a2)
	move.w	#60,CR_TM(a2)
	bra	.x
.b:
	asl.w	#8,d4
	ext.l	d4
	divs	d0,d4
	add.w	d4,d4
	move.w	d4,CR_VX(a2)
	asl.w	#8,d5
	ext.l	d5
	divs	d0,d5
	add.w	d5,d5
	move.w	d5,CR_VY(a2)
	bsr	cremove
.x:
	movem.l	(sp)+,d0-d5
	rts

; D4, D5 = where anglerfish A2's lure is (pixels): up and forward of it
lurepos:
	move.l	CR_X(a2),d4
	asr.l	#8,d4
	add.w	#14,d4
	tst.w	CR_H(a2)
	beq	.y
	sub.w	#28,d4
.y:
	move.l	CR_Y(a2),d5
	asr.l	#8,d5
	sub.w	#14,d5
	rts

; a hermit crab: walks along the floor, turning at a wall or an edge; now and then it
; throws a shell at the sub
crabmove:
	movem.l	d0-d3/a1,-(sp)
	move.l	CR_X(a2),d0		; (no floor under it: it falls)
	asr.l	#8,d0
	move.l	CR_Y(a2),d1
	asr.l	#8,d1
	add.w	#9,d1
	bsr	solidat
	bcs	.walk
	add.l	#2*256,CR_Y(a2)
	bra	.throw
.walk:
	move.l	CR_X(a2),d0		; ahead: a wall, or no floor?
	asr.l	#8,d0
	moveq	#8,d2
	tst.w	CR_VX(a2)
	bpl	.a
	moveq	#-8,d2
.a:
	add.w	d2,d0
	move.l	CR_Y(a2),d1
	asr.l	#8,d1
	bsr	solidat
	bcs	.turn
	add.w	#10,d1
	bsr	solidat
	bcs	.step
.turn:
	neg.w	CR_VX(a2)
	bra	.throw
.step:
	move.w	CR_VX(a2),d0
	ext.l	d0
	add.l	d0,CR_X(a2)
.throw:
	subq.w	#1,CR_TM(a2)
	bgt	.x
	move.w	#CRABTHROW,CR_TM(a2)
	cmp.w	#ST_PLAY,state
	bne	.x
	bsr	shotfree
	bcs	.x
	move.w	#90,SH_ACT(a1)		; a shell, lobbed toward the sub
	move.l	CR_X(a2),SH_X(a1)
	move.l	CR_Y(a2),d0
	sub.l	#6*256,d0
	move.l	d0,SH_Y(a1)
	bsr	tosub
	muls	#256,d4
	divs	#40,d4
	cmp.w	#768,d4
	ble	.c1
	move.w	#768,d4
.c1:
	cmp.w	#-768,d4
	bge	.c2
	move.w	#-768,d4
.c2:
	move.w	d4,SH_VX(a1)
	move.w	#-900,SH_VY(a1)
	move.w	#1,SH_K(a1)
.x:
	movem.l	(sp)+,d0-d3/a1
	rts

; an electric eel: across the screen in a slow wave, its path kept for its body; gone
; once it's well past the far side
eelmove:
	movem.l	d0-d1/a0,-(sp)
	move.w	CR_VX(a2),d0
	ext.l	d0
	add.l	d0,CR_X(a2)
	addq.w	#3,CR_L(a2)		; the wave: its phase, 0-255
	move.w	CR_L(a2),d0
	lsr.w	#3,d0
	and.w	#31,d0
	add.w	d0,d0
	lea	wave32(pc),a0
	move.w	(a0,d0.w),d0
	add.w	CR_OY(a2),d0
	ext.l	d0
	asl.l	#8,d0
	move.l	d0,CR_Y(a2)
	move.w	eelpos,d0		; its path
	addq.w	#1,d0
	and.w	#EELHIST-1,d0
	move.w	d0,eelpos
	lsl.w	#2,d0
	lea	eelhist,a0
	move.l	CR_X(a2),d1
	asr.l	#8,d1
	move.w	d1,(a0,d0.w)
	move.l	CR_Y(a2),d1
	asr.l	#8,d1
	move.w	d1,2(a0,d0.w)
	move.l	CR_X(a2),d0		; well past the far side: gone
	asr.l	#8,d0
	cmp.w	#-60,d0
	blt	.gone
	cmp.w	#PW+60,d0
	ble	.x
.gone:
	clr.w	CR_T(a2)
.x:
	movem.l	(sp)+,d0-d1/a0
	rts

; the shots (spines, shells): along; a spine stops at a wall, a shell bounces once; one
; that meets the sub destroys it
moveshots:
	movem.l	d0-d5/a1,-(sp)
	lea	shots,a1
	moveq	#NSHOT-1,d3
.s:
	tst.w	SH_ACT(a1)
	beq	.n
	subq.w	#1,SH_ACT(a1)
	beq	.n
	btst	#0,SH_K+1(a1)		; a shell falls
	beq	.mv
	add.w	#31,SH_VY(a1)
.mv:
	move.w	SH_VX(a1),d0
	ext.l	d0
	add.l	SH_X(a1),d0
	move.w	SH_VY(a1),d1
	ext.l	d1
	add.l	SH_Y(a1),d1
	movem.l	d0-d1,-(sp)
	asr.l	#8,d0
	asr.l	#8,d1
	bsr	solidat
	movem.l	(sp)+,d0-d1
	bcc	.ok
	btst	#0,SH_K+1(a1)		; a wall: a spine stops; a shell bounces, once
	beq	.off
	btst	#0,SH_K(a1)
	bne	.off
	bset	#0,SH_K(a1)
	move.w	SH_VY(a1),d0
	asr.w	#1,d0
	neg.w	d0
	move.w	d0,SH_VY(a1)
	bra	.n
.ok:
	move.l	d0,SH_X(a1)
	move.l	d1,SH_Y(a1)
	cmp.w	#ST_PLAY,state		; the sub?
	bne	.n
	tst.w	invuln
	bne	.n
	move.l	SH_X(a1),d4
	sub.l	subx,d4
	asr.l	#8,d4
	move.l	SH_Y(a1),d5
	sub.l	suby,d5
	asr.l	#8,d5
	bsr	dist
	cmp.w	#8,d0
	bhs	.n
	bsr	killsub
.off:
	clr.w	SH_ACT(a1)
.n:
	lea	SHSIZE(a1),a1
	dbra	d3,.s
	lea	inks,a1			; and the ink fades
	moveq	#NINK-1,d3
.i:
	tst.w	(a1)
	beq	.in
	subq.w	#1,(a1)
.in:
	addq.l	#INKSIZE,a1
	dbra	d3,.i
	movem.l	(sp)+,d0-d5/a1
	rts

; the currents and vents: the tile under the sub pushes it; and their pictures move on
; (every 6 frames)
flows:
	movem.l	d0-d2/a0-a1,-(sp)
	cmp.w	#ST_PLAY,state
	bne	.anim
	move.l	subx,d0
	asr.l	#8,d0
	move.l	suby,d1
	asr.l	#8,d1
	bsr	flowat			; D2: the push there
	cmp.w	#1,d2
	bne	.f2
	add.w	#CURRENT,subvx
	bra	.anim
.f2:
	cmp.w	#2,d2
	bne	.f3
	sub.w	#CURRENT,subvx
	bra	.anim
.f3:
	cmp.w	#3,d2
	bne	.anim
	sub.w	#VENTLIFT,subvy
.anim:
	moveq	#0,d0
	move.w	frame,d0
	divu	#6,d0
	swap	d0
	tst.w	d0
	bne	.x
	lea	MAPBUF,a0
	move.l	animset,a1
	moveq	#MW*MH-1,d1
.a:
	moveq	#0,d0
	move.b	(a0),d0
	move.b	(a1,d0.w),(a0)+
	dbra	d1,.a
.x:
	movem.l	(sp)+,d0-d2/a0-a1
	rts

; D2 = the push (1 right, 2 left, 3 up, 0 none) at playfield pixel D0, D1
flowat:
	movem.l	d0-d1/a0,-(sp)
	moveq	#0,d2
	cmp.w	#PW,d0
	bhs	.x
	cmp.w	#PH,d1
	bhs	.x
	lsr.w	#5,d0
	lsr.w	#5,d1
	mulu	#MW,d1
	add.w	d0,d1
	lea	MAPBUF,a0
	moveq	#0,d0
	move.b	(a0,d1.w),d0
	move.l	flowset,a0
	move.b	(a0,d0.w),d2
.x:
	movem.l	(sp)+,d0-d1/a0
	rts

; D4, D5 = from creature A2 to the sub (pixels)
tosub:
	move.l	subx,d4
	sub.l	CR_X(a2),d4
	asr.l	#8,d4
	move.l	suby,d5
	sub.l	CR_Y(a2),d5
	asr.l	#8,d5
	rts

; creature A2 against the sub (it stings or kills it) and the darts (they hurt it)
crehits:
	movem.l	d0-d5/a0,-(sp)
	tst.w	CR_T(a2)
	beq	.x
	bsr	creradius		; D3: its radius for hits (0: it can't be hit now)
	tst.w	d3
	beq	.body
	cmp.w	#ST_PLAY,state		; the sub
	bne	.darts
	tst.w	invuln
	bne	.darts
	bsr	tosub
	bsr	dist
	move.w	d3,d1
	addq.w	#6,d1
	cmp.w	d1,d0
	bhs	.body
.touch:
	cmp.w	#C_JELLY,CR_T(a2)
	bne	.mi
	bsr	sting			; a jelly stings, and is gone
	bsr	crepop
	bra	.x
.mi:
	cmp.w	#C_MINE,CR_T(a2)	; a mine goes off
	bne	.kill
	bsr	mineblast
	bra	.x
.kill:
	bsr	killsub
	bra	.x
.body:
	bsr	bodytouch		; a long body's segments (a moray's, an eel's)
	bcs	.kill
	tst.w	d3
	beq	.x
.darts:
	lea	darts,a0
	moveq	#NDARTS-1,d2
.d:
	tst.w	DA_ACT(a0)
	beq	.dn
	move.l	CR_X(a2),d4
	sub.l	DA_X(a0),d4
	asr.l	#8,d4
	move.l	CR_Y(a2),d5
	sub.l	DA_Y(a0),d5
	asr.l	#8,d5
	bsr	dist
	move.w	d3,d1
	addq.w	#2,d1
	cmp.w	d1,d0
	bhs	.dn
	clr.w	DA_ACT(a0)		; hit
	bsr	crehit
	tst.w	CR_T(a2)
	beq	.x
.dn:
	lea	DASIZE(a0),a0
	dbra	d2,.d
.x:
	movem.l	(sp)+,d0-d5/a0
	rts

; D3 = creature A2's radius for hits (0: it can't be hit, or touched, just now)
creradius:
	move.l	a0,-(sp)
	move.w	CR_T(a2),d3
	add.w	d3,d3
	lea	radii(pc),a0
	move.w	(a0,d3.w),d3
	cmp.w	#C_MORAY,CR_T(a2)	; a moray: only its head, when it's out
	bne	.p
	cmp.w	#8,CR_L(a2)
	bhs	.x
	moveq	#0,d3
	bra	.x
.p:
	cmp.w	#C_PUFFER,CR_T(a2)	; a pufferfish blown up is big
	bne	.x
	tst.w	CR_ST(a2)
	beq	.x
	moveq	#14,d3
.x:
	move.l	(sp)+,a0
	rts

; dart A0 hit creature A2 (D5: the dart's from above it, when positive): what that does
crehit:
	movem.l	d0-d1,-(sp)
	move.w	CR_T(a2),d0
	cmp.w	#C_CRAB,d0		; a crab: its shell turns a dart from above
	bne	.mi
	cmp.w	#128,DA_VY(a0)
	bgt	.x
	bra	.hp
.mi:
	cmp.w	#C_MINE,d0		; a mine goes off
	bne	.pu
	moveq	#100,d0			; (its points: the dart set it off)
	bsr	addscore
	bsr	mineblast
	bra	.x
.pu:
	cmp.w	#C_PUFFER,d0		; a pufferfish: the first blows it up, the next bursts it
	bne	.oc
	tst.w	CR_ST(a2)
	bne	.burst
	move.w	#1,CR_ST(a2)
	move.w	#PUFFTIME,CR_TM(a2)
	bra	.x
.burst:
	bsr	spines
	bsr	crekill
	bra	.x
.oc:
	cmp.w	#C_OCTO,d0		; an octopus: ink, and it drops what it carries
	bne	.hp
	bsr	inkcloud
	bsr	octodrop
.hp:
	subq.w	#1,CR_HP(a2)
	bgt	.x
	cmp.w	#C_OCTO,CR_T(a2)
	bne	.k
	bsr	octodrop
.k:
	bsr	crekill
.x:
	movem.l	(sp)+,d0-d1
	rts

; is the sub touching creature A2's long body (a moray's, an eel's segments)? Carry set:
; yes (and it's playing, not safe)
bodytouch:
	movem.l	d0-d5,-(sp)
	cmp.w	#ST_PLAY,state
	bne	.no
	tst.w	invuln
	bne	.no
	bsr	nsegs			; D1: the segments
	tst.w	d1
	beq	.no
.s:
	bsr	segpos			; segment D1: at D4, D5
	sub.l	subx,d4
	sub.l	suby,d5
	asr.l	#8,d4
	asr.l	#8,d5
	bsr	dist
	cmp.w	#9,d0
	blo	.yes
	subq.w	#1,d1
	bne	.s
.no:
	movem.l	(sp)+,d0-d5
	andi	#$fe,ccr
	rts
.yes:
	movem.l	(sp)+,d0-d5
	ori	#1,ccr
	rts

; D1 = how many segments creature A2's body has just now (0: none)
nsegs:
	moveq	#0,d1
	cmp.w	#C_EEL,CR_T(a2)
	bne	.m
	moveq	#8,d1
	rts
.m:
	cmp.w	#C_MORAY,CR_T(a2)
	bne	.r
	cmp.w	#8,CR_L(a2)
	blo	.r
	moveq	#4,d1
.r:
	rts

; D4, D5 = where segment D1 (1 - nsegs) of creature A2 is (1/256 pixels)
segpos:
	movem.l	d0-d1/a0,-(sp)
	cmp.w	#C_EEL,CR_T(a2)
	bne	.m
	move.w	d1,d0			; an eel: its head's place 5 x D1 frames ago
	mulu	#5,d0
	neg.w	d0
	add.w	eelpos,d0
	and.w	#EELHIST-1,d0
	lsl.w	#2,d0
	lea	eelhist,a0
	move.w	(a0,d0.w),d4
	ext.l	d4
	asl.l	#8,d4
	move.w	2(a0,d0.w),d5
	ext.l	d5
	asl.l	#8,d5
	bra	.x
.m:
	move.w	CR_L(a2),d0		; a moray: on the line from its cave to its head, at
	mulu	d1,d0			; D1 / 5 of the way
	divu	#5,d0
	move.w	d0,d4
	muls	CR_VX(a2),d4
	move.w	CR_OX(a2),d1
	ext.l	d1
	asl.l	#8,d1
	add.l	d1,d4
	move.w	d0,d5
	muls	CR_VY(a2),d5
	move.w	CR_OY(a2),d1
	ext.l	d1
	asl.l	#8,d1
	add.l	d1,d5
.x:
	movem.l	(sp)+,d0-d1/a0
	rts

; creature A2 destroyed: its points, an explosion
crekill:
	movem.l	d0-d1/a0,-(sp)
	move.w	CR_T(a2),d0
	add.w	d0,d0
	lea	crepoints(pc),a0
	moveq	#0,d1
	move.w	(a0,d0.w),d1
	move.l	d1,d0
	bsr	addscore
	moveq	#SFX_POP,d0
	move.l	CR_X(a2),d1
	asr.l	#8,d1
	bsr	sfxat
	movem.l	(sp)+,d0-d1/a0
; creature A2 gone, in a small burst
crepop:
	movem.l	d0-d1,-(sp)
	move.l	CR_X(a2),d0
	asr.l	#8,d0
	move.l	CR_Y(a2),d1
	asr.l	#8,d1
	bsr	boom
	clr.w	CR_T(a2)
	movem.l	(sp)+,d0-d1
	rts

; a jelly's sting: the sub stunned for 1.5 seconds and 5 seconds of air lost; the third
; in a wave destroys it
sting:
	move.l	d0,-(sp)
	moveq	#SFX_STING,d0
	bsr	sfxsub
	move.l	(sp)+,d0
	move.w	#45,stun
	sub.w	#5*30,air
	bgt	.a
	move.w	#1,air
.a:
	move.w	#1,airdirty
	move.w	#1,statusdirty
	addq.w	#1,stings
	cmp.w	#3,stings
	blo	.x
	bsr	killsub
.x:
	rts

; the creatures' sprites; long bodies' segments and lures from the pool; the shots; ink
showcre:
	movem.l	d0-d5/a0-a2,-(sp)
	clr.w	poolidx
	lea	cre,a2
	moveq	#0,d4
.c:
	sub.l	a0,a0
	moveq	#16,d3
	move.w	CR_T(a2),d0
	beq	.s
	add.w	d0,d0			; its picture: from its kind's routine (A0, D3)
	lea	pictab(pc),a1
	move.w	(a1,d0.w),d0
	jsr	(a1,d0.w)
	cmp.w	#0,a0
	beq	.s
	move.l	CR_X(a2),d1
	asr.l	#8,d1
	move.l	CR_Y(a2),d2
	asr.l	#8,d2
	add.w	#PLAYY,d2
	move.w	d3,d0
	lsr.w	#1,d0
	sub.w	d0,d1
	sub.w	d0,d2
.s:
	moveq	#SL_CRE,d0
	add.w	d4,d0
	bsr	setspr
	bsr	segsprites		; its segments, its lure
	lea	CRSIZE(a2),a2
	addq.w	#1,d4
	cmp.w	#NCRE,d4
	blo	.c
.ph:
	move.w	poolidx,d0		; the pool's slots not used: hidden
	cmp.w	#NPOOL,d0
	bhs	.sh
	add.w	#SL_POOL,d0
	sub.l	a0,a0
	bsr	setspr
	addq.w	#1,poolidx
	bra	.ph
.sh:
	lea	shots,a1		; the shots
	moveq	#0,d4
.t:
	sub.l	a0,a0
	tst.w	SH_ACT(a1)
	beq	.ts
	move.l	#spr_shot0,a0
	btst	#0,SH_K+1(a1)
	beq	.t1
	move.l	#spr_shot1,a0
.t1:
	move.l	SH_X(a1),d1
	asr.l	#8,d1
	subq.w	#4,d1
	move.l	SH_Y(a1),d2
	asr.l	#8,d2
	add.w	#PLAYY-4,d2
.ts:
	moveq	#SL_SHOT,d0
	add.w	d4,d0
	moveq	#8,d3
	bsr	setspr
	lea	SHSIZE(a1),a1
	addq.w	#1,d4
	cmp.w	#NSHOT,d4
	blo	.t
	lea	inks,a1			; the ink: thinning for its last 40 frames
	moveq	#0,d4
.i:
	sub.l	a0,a0
	tst.w	(a1)
	beq	.is
	move.l	#spr_ink0,a0
	cmp.w	#40,(a1)
	bhs	.i1
	move.l	#spr_ink1,a0
.i1:
	move.w	2(a1),d1
	sub.w	#16,d1
	move.w	4(a1),d2
	add.w	#PLAYY-16,d2
.is:
	moveq	#SL_INK,d0
	add.w	d4,d0
	moveq	#32,d3
	bsr	setspr
	addq.l	#INKSIZE,a1
	addq.w	#1,d4
	cmp.w	#NINK,d4
	blo	.i
	movem.l	(sp)+,d0-d5/a0-a2
	rts

; creature A2's segments (a moray's, an eel's) and lure (an anglerfish's), from the pool
segsprites:
	movem.l	d0-d5/a0,-(sp)
	cmp.w	#C_ANGLER,CR_T(a2)
	bne	.seg
	bsr	lurepos
	move.w	d4,d1
	subq.w	#4,d1
	move.w	d5,d2
	add.w	#PLAYY-4,d2
	move.l	#spr_lure,a0
	bsr	poolspr
	bra	.x
.seg:
	bsr	nsegs
	tst.w	d1
	beq	.x
	move.l	#spr_seg0,a0
	cmp.w	#C_EEL,CR_T(a2)
	bne	.s
	move.l	#spr_seg1,a0
.s:
	bsr	segpos			; segment D1: at D4, D5
	asr.l	#8,d4
	asr.l	#8,d5
	movem.l	d1-d2,-(sp)
	move.w	d4,d1
	subq.w	#4,d1
	move.w	d5,d2
	add.w	#PLAYY-4,d2
	bsr	poolspr
	movem.l	(sp)+,d1-d2
	subq.w	#1,d1
	bne	.s
.x:
	movem.l	(sp)+,d0-d5/a0
	rts

; the pool's next sprite: picture A0 (8 x 8) at D1, D2 (none left: not shown)
poolspr:
	movem.l	d0/d3,-(sp)
	move.w	poolidx,d0
	cmp.w	#NPOOL,d0
	bhs	.x
	addq.w	#1,poolidx
	add.w	#SL_POOL,d0
	moveq	#8,d3
	bsr	setspr
.x:
	movem.l	(sp)+,d0/d3
	rts

; each kind's picture for creature A2: A0 (0: none), D3 its size
picjelly:
	move.l	#spr_jelly0,a0		; (squeezed for 8 frames after a pulse)
	cmp.w	#8,CR_ST(a2)
	bhs	.x
	move.l	#spr_jelly1,a0
.x:
	rts
picfish:
	movem.l	d0/d4-d5,-(sp)		; a fish faces the way it swims
	move.w	CR_VX(a2),d4
	move.w	CR_VY(a2),d5
	bsr	angle32
	addq.w	#2,d0
	lsr.w	#2,d0
	and.w	#7,d0
	lsl.w	#7,d0
	move.l	#spr_fish0,a0
	adda.w	d0,a0
	moveq	#8,d3
	movem.l	(sp)+,d0/d4-d5
	rts
picshrimp:
	move.l	d0,-(sp)		; a mantis shrimp: its claws out while it dashes
	move.w	CR_H(a2),d0
	lsl.w	#8,d0
	add.w	d0,d0
	move.l	#spr_shrimp0_0,a0
	tst.w	CR_ST(a2)
	beq	.a
	move.l	#spr_shrimp1_0,a0
.a:
	adda.w	d0,a0
	move.l	(sp)+,d0
	rts
picocto:
	move.l	#spr_octo0,a0		; (its arms move)
	btst	#4,CR_A+1(a2)
	beq	.a
	move.l	#spr_octo1,a0
.a:
	moveq	#32,d3
	rts
picmoray:
	sub.l	a0,a0			; (in its cave: not shown)
	cmp.w	#8,CR_L(a2)
	blo	.x
	move.l	d0,-(sp)
	move.w	CR_H(a2),d0
	lsl.w	#8,d0
	add.w	d0,d0
	move.l	#spr_head0_0,a0
	adda.w	d0,a0
	move.l	(sp)+,d0
.x:
	rts
picmine:
	move.l	#spr_mine0,a0		; (its light blinks)
	btst	#4,CR_A+1(a2)
	beq	.x
	move.l	#spr_mine1,a0
.x:
	rts
picpuffer:
	move.l	#spr_puffer,a0
	tst.w	CR_ST(a2)
	beq	.x
	move.l	#spr_pufferbig,a0
	moveq	#32,d3
.x:
	rts
picangler:
	move.l	#spr_angler0,a0		; (its jaws open as it lunges; facing left: mirrored)
	tst.w	CR_H(a2)
	beq	.a
	move.l	#spr_anglerl0,a0
.a:
	cmp.w	#1,CR_ST(a2)
	bne	.b
	adda.w	#2048,a0
.b:
	moveq	#32,d3
	rts
piccrab:
	move.l	#spr_crab0,a0
	btst	#3,CR_A+1(a2)
	beq	.x
	move.l	#spr_crab1,a0
.x:
	rts
piceel:
	move.l	#spr_head1_0,a0		; an eel's head, facing the way it swims
	tst.w	CR_VX(a2)
	bpl	.x
	adda.w	#4*512,a0
.x:
	rts

; ---- showing it --------------------------------------------------------------------------

; the frame: the sprites (the sub, darts, explosions, the creatures) and the status bar
show:
	movem.l	d0-d7/a0,-(sp)
	sub.l	a0,a0			; the sub: hidden unless it's playing (and blinking while
	cmp.w	#ST_PLAY,state		; it's safe)
	bne	.sub
	move.w	invuln,d0
	and.w	#4,d0
	bne	.sub
	move.l	#spr_sub0,a0		; (16 x 16: 512 bytes each)
	move.w	heading,d0
	lsl.w	#8,d0
	add.w	d0,d0
	adda.w	d0,a0
.sub:
	moveq	#SL_SUB,d0
	move.l	subx,d1
	asr.l	#8,d1
	subq.w	#8,d1
	move.l	suby,d2
	asr.l	#8,d2
	add.w	#PLAYY-8,d2
	moveq	#16,d3
	bsr	setspr
	lea	darts,a1		; the darts
	moveq	#0,d7
.d:
	moveq	#SL_DART,d0
	add.w	d7,d0
	sub.l	a0,a0
	tst.w	DA_ACT(a1)
	beq	.ds
	move.l	#spr_dart,a0
	move.l	DA_X(a1),d1
	asr.l	#8,d1
	subq.w	#4,d1
	move.l	DA_Y(a1),d2
	asr.l	#8,d2
	add.w	#PLAYY-4,d2
.ds:
	moveq	#8,d3
	bsr	setspr
	lea	DASIZE(a1),a1
	addq.w	#1,d7
	cmp.w	#NDARTS,d7
	blo	.d
	lea	fx,a1			; the explosions
	moveq	#0,d7
.f:
	moveq	#SL_FX,d0
	add.w	d7,d0
	sub.l	a0,a0
	move.w	DA_ACT(a1),d1
	beq	.fs
	moveq	#24,d2			; the picture: (24 - frames left) / 4
	sub.w	d1,d2
	lsr.w	#2,d2
	lsl.w	#8,d2
	add.w	d2,d2
	move.l	#spr_boom0,a0
	adda.w	d2,a0
	move.w	DA_X(a1),d1
	subq.w	#8,d1
	move.w	DA_Y(a1),d2
	add.w	#PLAYY-8,d2
.fs:
	moveq	#16,d3
	bsr	setspr
	lea	DASIZE(a1),a1
	addq.w	#1,d7
	cmp.w	#NFX,d7
	blo	.f
	bsr	showcre
	bsr	status
	movem.l	(sp)+,d0-d7/a0
	rts

; the status bar: the score, the wave, the subs, the sonar charges, the stings and the air
status:
	movem.l	d0-d4/a0-a1,-(sp)
	move.l	score,d0
	cmp.l	shownscore,d0
	bne	.all
	tst.w	statusdirty
	bne	.all
	tst.w	airdirty
	beq	.x
	bra	.air
.all:
	clr.w	statusdirty
	move.l	score,shownscore
	moveq	#0,d0
	moveq	#0,d1
	move.w	#380,d2
	moveq	#PLAYY,d3
	move.w	#$001,d4
	bsr	fillrect
	lea	strbuf,a0
	lea	s_score(pc),a1
	bsr	strcpy
	move.l	score,d0
	moveq	#7,d1
	bsr	putnum
	lea	s_wavet(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	wave,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	lea	s_subs(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	subs,d0
	moveq	#1,d1
	bsr	putnum
	lea	s_sonar(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	sonar,d0
	moveq	#1,d1
	bsr	putnum
	lea	s_stings(pc),a1
	bsr	strcpy
	move.w	stings,d0		; a * for each sting, - for each left (3)
	moveq	#2,d1
.st:
	move.b	#'-',(a0)
	tst.w	d0
	beq	.st1
	move.b	#'*',(a0)
	subq.w	#1,d0
.st1:
	addq.l	#1,a0
	dbra	d1,.st
	move.b	#' ',(a0)+
	move.b	#'A',(a0)+
	move.b	#'I',(a0)+
	move.b	#'R',(a0)+
	clr.b	(a0)
	lea	strbuf,a0
	moveq	#4,d0
	moveq	#4,d1
	move.w	#$cef,d2
	moveq	#1,d3
	bsr	drawtext
.air:
	clr.w	airdirty		; the air gauge: 96 pixels at 380, red under 10 seconds
	move.w	#380,d0
	moveq	#4,d1
	moveq	#96,d2
	moveq	#8,d3
	move.w	#$123,d4
	bsr	fillrect
	moveq	#0,d2
	move.w	air,d2
	mulu	#96,d2
	divu	airmax,d2
	cmp.w	#96,d2
	bls	.g
	moveq	#96,d2
.g:
	tst.w	d2
	beq	.x
	move.w	#$4cf,d4
	cmp.w	#10*30,air
	bhs	.g2
	move.w	#$f43,d4
.g2:
	bsr	fillrect
.x:
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; ---- the hardware ------------------------------------------------------------------------

; the sprite table: NSLOTS slots (hidden), then the mouse's cursor (its sprite linked after
; the last); sprites on
sprinit:
	movem.l	d0-d2/a0-a1,-(sp)
	lea	SPRTAB,a0
	move.b	#NSLOTS+1,(a0)		; (+ the cursor)
	clr.b	1(a0)
	lea	2(a0),a1
	moveq	#0,d2
.s:
	move.b	#16,(a1)
	clr.b	1(a1)
	move.b	#1,2(a1)
	clr.b	3(a1)
	clr.l	4(a1)
	move.l	a1,d0
	add.l	#SPRSIZE,d0
	lea	8(a1),a0
	bsr	stle32
	move.w	#KEY,d0
	lea	12(a1),a0
	bsr	stle16
	clr.l	14(a1)
	move.l	a1,lastslot
	adda.w	#SPRSIZE,a1
	addq.w	#1,d2
	cmp.w	#NSLOTS,d2
	blo	.s
	move.l	#SPRTAB,d0
	lea	IO_GR_SPRITE_TABLE,a0
	bsr	stle32
	move.b	#$80,IO_GR_SPRITES_ON
	movem.l	(sp)+,d0-d2/a0-a1
	rts

; sprite slot D0: picture A0 (D3 x D3: 32, 16 or 8) with its top left at D1, D2 on the screen
; (shown); A0 = 0 hides it
setspr:
	movem.l	d0-d3/a0-a1,-(sp)
	mulu	#SPRSIZE,d0
	lea	SPRTAB+2,a1
	adda.l	d0,a1
	cmp.w	#0,a0
	beq	.hide
	move.b	d3,(a1)
	move.b	#$c0,1(a1)		; shown; its picture at the pointer
	ror.w	#8,d1
	move.w	d1,4(a1)
	ror.w	#8,d2
	move.w	d2,6(a1)
	move.l	a0,d0
	lea	14(a1),a0
	bsr	stle32
	bra	.x
.hide:
	clr.b	1(a1)
.x:
	movem.l	(sp)+,d0-d3/a0-a1
	rts

hideall:
	movem.l	d0/a0,-(sp)
	sub.l	a0,a0
	moveq	#NSLOTS-1,d0
.h:
	bsr	setspr
	dbra	d0,.h
	movem.l	(sp)+,d0/a0
	rts

; the tile layer on: 32 x 32 tiles, the 15 x 8 map, under the playfield's rows
layeron:
	movem.l	d0/a0,-(sp)
	lea	layerd,a0
	move.b	#$80,(a0)
	move.b	#TS,1(a0)
	move.w	#MW,d0
	lea	2(a0),a0
	bsr	stle16
	move.w	#MH,d0
	lea	2(a0),a0
	bsr	stle16
	moveq	#0,d0			; not scrolled
	lea	2(a0),a0
	bsr	stle16
	lea	2(a0),a0
	bsr	stle16
	move.w	#PLAYY,d0		; the window: the playfield's rows
	lea	2(a0),a0
	bsr	stle16
	move.w	#PLAYY+PH,d0
	lea	2(a0),a0
	bsr	stle16
	move.l	#MAPBUF,d0
	lea	2(a0),a0
	bsr	stle32
	move.l	tileset,d0
	lea	4(a0),a0
	bsr	stle32
	move.w	#KEY,d0
	lea	4(a0),a0
	bsr	stle16
	move.l	#layerd,d0
	lea	IO_GR_LAYER,a0
	bsr	stle32
	movem.l	(sp)+,d0/a0
	rts

layeroff:
	clr.b	IO_GR_LAYER
	clr.b	IO_GR_LAYER+1
	clr.b	IO_GR_LAYER+2
	clr.b	IO_GR_LAYER+3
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

; text A0 centered across the screen at row D1, color D2, size D3
ctext:
	movem.l	d0/d4/a1,-(sp)
	move.l	a0,a1
	moveq	#0,d4
.l:
	tst.b	(a1)+
	beq	.e
	addq.w	#1,d4
	bra	.l
.e:
	mulu	#3,d4			; half its width: the length x 6 x the size / 2
	mulu	d3,d4
	move.w	#240,d0
	sub.w	d4,d0
	bsr	drawtext
	movem.l	(sp)+,d0/d4/a1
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

; D0.L as D1 decimal digits at A0, leading zeros (then a 0; A0 at the 0)
putnum:
	movem.l	d0-d3/a1,-(sp)
	lea	pow10end(pc),a1
	move.w	d1,d3
	lsl.w	#2,d3
	suba.w	d3,a1
	subq.w	#1,d1
.d:
	move.l	(a1)+,d3
	moveq	#'0',d2
.s:
	cmp.l	d3,d0
	blo	.w
	sub.l	d3,d0
	addq.b	#1,d2
	bra	.s
.w:
	move.b	d2,(a0)+
	dbra	d1,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d3/a1
	rts

upper:
	cmp.b	#'a',d0
	blo	.r
	cmp.b	#'z',d0
	bhi	.r
	sub.b	#32,d0
.r:
	rts

; D0 = the little endian word at A1
ldle16:
	moveq	#0,d0
	move.b	1(a1),d0
	lsl.w	#8,d0
	move.b	(a1),d0
	rts

; D1 = the little endian long at A1
ldle32:
	moveq	#0,d1
	move.b	3(a1),d1
	lsl.l	#8,d1
	move.b	2(a1),d1
	lsl.l	#8,d1
	move.b	1(a1),d1
	lsl.l	#8,d1
	move.b	(a1),d1
	rts

; D0 as a little endian 16 or 32 bit number at A0
stle16:
	move.b	d0,(a0)
	ror.w	#8,d0
	move.b	d0,1(a0)
	ror.w	#8,d0
	rts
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

; ---- tables ------------------------------------------------------------------------------

pow10:		dc.l	1000000,100000,10000,1000,100,10,1
pow10end:
; the tangents of the sectors' edges, 5.625 + 11.25 x k degrees, x 256 (angle32)
slopes:		dc.w	25,78,137,210,312,479,844,2599
; each heading's direction, x 256 (0 right, then clockwise)
hdx:		dc.w	256,251,237,213,181,142,98,50,0,-50,-98,-142,-181,-213,-237,-251
		dc.w	-256,-251,-237,-213,-181,-142,-98,-50,0,50,98,142,181,213,237,251
hdy:		dc.w	0,50,98,142,181,213,237,251,256,251,237,213,181,142,98,50
		dc.w	0,-50,-98,-142,-181,-213,-237,-251,-256,-251,-237,-213,-181,-142,-98,-50
; the 8 ways a lanternfish leader swims (1.3 pixels a frame), and a school's places round
; its leader (pixels)
dir8x:		dc.w	330,233,0,-233,-330,-233,0,233
dir8y:		dc.w	0,233,330,233,0,-233,-330,-233
ringx:		dc.w	0,5,-5,-11,-11,-5,5,11
ringy:		dc.w	0,9,9,4,-4,-9,-9,-4
; each kind of creature (C_): its radius (for hits), its points, the hits it takes
radii:		dc.w	0,6,3,6,13,6,7,6,12,6,7
crepoints:	dc.w	0,50,25,150,300,200,100,250,500,200,750
crehp:		dc.w	0,1,1,1,2,2,1,1,3,1,3
; each kind's routines: how it moves, its picture (from the table)
movetab:	dc.w	0,jellymove-movetab,fishmove-movetab,shrimpmove-movetab
		dc.w	octomove-movetab,moraymove-movetab,minemove-movetab,puffmove-movetab
		dc.w	anglermove-movetab,crabmove-movetab,eelmove-movetab
pictab:		dc.w	0,picjelly-pictab,picfish-pictab,picshrimp-pictab
		dc.w	picocto-pictab,picmoray-pictab,picmine-pictab,picpuffer-pictab
		dc.w	picangler-pictab,piccrab-pictab,piceel-pictab
; an electric eel's wave (pixels), a mine's bobbing
wave32:		dc.w	0,8,15,22,28,33,37,39,40,39,37,33,28,22,15,8,0,-8,-15,-22,-28,-33,-37,-39,-40,-39,-37,-33,-28,-22,-15,-8
bob:		dc.w	0,1,2,1,0,-1,-2,-1

s_nomouse:	dc.b	"NO MOUSE SUPPORT IN ROM",0
s_title:	dc.b	"ABYSSAL SALVAGE",0
s_sub:		dc.b	"GATHER THE PEARLS OF THE DEEP",0
s_help1:	dc.b	"THE SUB SWIMS TO THE RETICLE: THE FARTHER, THE FASTER",0
s_help2:	dc.b	"LEFT BUTTON FIRES, RIGHT SETS OFF SONAR, MIDDLE OR P PAUSES,",0
s_help3:	dc.b	"T THE SOUND, ESC GIVES UP",0
s_start:	dc.b	"CLICK TO DIVE. THE ARROWS OR THE WHEEL PICK THE WAVE",0
s_wave:		dc.b	"WAVE ",0
s_left:		dc.b	"<",0
s_right:	dc.b	">",0
s_quitkey:	dc.b	"H THE HIGH SCORES, Q TO QUIT",0
s_hierr:	dc.b	"(THE HIGH SCORE FILE COULDN'T BE READ)",0
s_hisave:	dc.b	"(THE HIGH SCORES COULDN'T BE SAVED)",0
s_hitable:	dc.b	"THE DEEPEST DIVERS",0
s_hitype:	dc.b	"A NEW HIGH SCORE! TYPE YOUR INITIALS, THEN RETURN",0
s_higo:		dc.b	"CLICK TO GO ON",0
s_hiwave:	dc.b	"   WAVE ",0
s_hinone:	dc.b	"---  -------   WAVE --",0
s_hifile:	dc.b	10,"ABYSSAL.HI"
	even
s_hi:		dc.b	"HIGH SCORE ",0
s_paused:	dc.b	"PAUSED (P GOES ON)",0
s_over:		dc.b	"GAME OVER",0
s_cleared:	dc.b	"WAVE CLEARED! BONUS ",0
s_end1:		dc.b	"THE STRONGROOM IS EMPTY",0
s_end2:		dc.b	"EVERY PEARL SALVAGED. CLICK TO SURFACE",0
s_score:	dc.b	"SCORE ",0
s_wavet:	dc.b	"  WAVE ",0
s_subs:		dc.b	"  SUBS ",0
s_sonar:	dc.b	"  SONAR ",0
s_stings:	dc.b	"  STINGS ",0
	even

	include	"abyssalgfx.i"
	include	"abyssalsnd.i"

; ---- variables ---------------------------------------------------------------------------

oldsp:		dc.l	0
lastslot:	dc.l	0		; our last sprite (its +8: the cursor's)
wvptr:		dc.l	0		; this wave's data
tileset:	dc.l	0		; this part's tiles
solidset:	dc.l	0		; and which are solid
flowset:	dc.l	0		; their pushes (currents, vents)
animset:	dc.l	0		; the tile each moves on to
score:		dc.l	0
shownscore:	dc.l	0
hiscore:	dc.l	0
hierr:		dc.w	0		; ABYSSAL.HI was there but couldn't be read
hichanged:	dc.w	0		; the table (or the best wave) changed: save it
nextsub:	dc.l	0		; the score that gives a sub more
subx:		dc.l	0		; the sub's middle (1/256 pixels, in the playfield)
suby:		dc.l	0
subvx:		dc.w	0		; its speed (1/256 pixels a frame)
subvy:		dc.w	0
heading:	dc.w	0		; 0-31
state:		dc.w	0		; ST_
stimer:		dc.w	0		; frames left in ST_DEAD, ST_OUT
stun:		dc.w	0		; frames it's stunned for
invuln:		dc.w	0		; frames it's safe for
cooldown:	dc.w	0		; frames until it can fire
buttons:	dc.w	0		; the mouse's buttons held
wave:		dc.w	0		; 0-29
subs:		dc.w	0
sonar:		dc.w	0
stings:		dc.w	0
air:		dc.w	0		; frames of air left
airmax:		dc.w	0		; and at the wave's start
pearls:		dc.w	0		; pearls left
lost:		dc.w	0		; a sub lost this wave
startwave:	dc.w	0		; the wave a game starts at
crecap:		dc.w	0		; the most creatures at once (the wave's)
eelpos:		dc.w	0		; the newest place in eelhist
poolidx:	dc.w	0		; (showcre) the pool's next sprite
streak:		dc.w	0		; pearls taken in a quick run (the chime's pitch)
pearltime:	dc.w	0		; the frame of the last pearl
banner:		dc.w	0		; frames the wave's banner shows for
statusdirty:	dc.w	0
airdirty:	dc.w	0
giveup:		dc.w	0
paused:		dc.w	0
frame:		dc.w	0
lastticks:	dc.w	0
rhead:		dc.w	0		; the event ring
rtail:		dc.w	0
oldmode:	dc.b	0
	even
; the MLI's parameter tables (ABYSSAL.HI)
p_open:		dc.b	3
		PTR24	s_hifile
		PTR24	IOBUF
		dc.b	0
p_rw:		dc.b	4,0
		PTR24	hidata
		dc.b	HISIZE,0,0,0
p_close:	dc.b	1,0
p_destroy:	dc.b	1
		PTR24	s_hifile
p_create:	dc.b	7
		PTR24	s_hifile
		dc.b	$c3,$06,0,0,$01,0,0,0,0
	even
hidata:		ds.b	HISIZE		; ABYSSAL.HI
layerd:		ds.b	24		; the tile layer's parameter block
things_:	ds.b	NTHINGS*THSIZE
darts:		ds.b	NDARTS*DASIZE
fx:		ds.b	NFX*DASIZE
cre:		ds.b	NCRE*CRSIZE	; the creatures
shots:		ds.b	NSHOT*SHSIZE	; their shots (cleared with them)
inks:		ds.b	NINK*INKSIZE	; ink clouds (cleared with them)
spawnt:		ds.w	NSPAWN		; each kind's time to its next
eelhist:	ds.l	EELHIST		; the electric eel's head's last places (x, y)
strbuf:		ds.b	100
ring:		ds.b	RINGN*8

	org	$30000
	incbin	"abyssalgfx.bin"

	org	$130000			; the sounds (abyssalsnd.py)
	incbin	"abyssalsnd.bin"
