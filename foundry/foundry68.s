; foundry68.s - Foundry Fall (docs/foundry.md) for the 68000. foundry816.a is the same
; game for the 65816, routine for routine.
;
; Load it at $20000 and run it: ./bload -a 20000h foundry/foundry68.bin, then G 20000.
; It needs fconsole (the mouse) and the system ROM (docs/mouse.md).
;
; The Clinkers drop out of a chute into the foundry and walk; the player gives them jobs
; (climb, float, bomb, block, build, bash, mine, dig) to get enough of them to the exit.
;
; The machine's hardware does the drawing:
;   the tile layer   the plant behind the terrain, and the lava (its tiles animate)
;   the video memory the terrain, over the layer: air is the layer's overlay color
;   the blitter      the terrain's textures (from memory), digging (a fill), the doors,
;                    the panel's icons; the character plotter the text
;   sprites          the Clinkers, the countdowns, the torches, the mouse cursor (linked
;                    in last: MOUSE_SPRITE)
;   DMA              the terrain mask: cleared and filled a row at a time
;   multiply/divide  the mask's row table, percentages, the clock
;   the mouse        interrupt driven: the callback puts each event in a ring
; The terrain mask is a byte a pixel: what is where (air, slag, steel, brick, lava).
;
; Memory:
;   $020000-  the program and its variables
;   $030000-  the graphics and the levels (foundrygen.py: foundrygfx.i)
;   $04C000-  the sprite table
;   $04D000-  the tile layer's map
;   $050000-  the terrain mask, the level's width x 224
;
; A level is up to 960 pixels wide: the screen is a window on it, at camx. Panning slides
; the screen (a blitter copy) and draws the strip that comes into view from the mask; the
; tile layer scrolls with it

SYSVEC		equ	$1030		; the system ROM's calls (docs/mouse.md)
MOUSE_ON	equ	16
MOUSE_OFF	equ	17
MOUSE_SHAPE	equ	20
MOUSE_CUSTOM	equ	21
MOUSE_CALLBACK	equ	24
MOUSE_SPRITE	equ	25
SHAPE_ARROW	equ	0
SHAPE_CROSS	equ	2

IO_KEYQ_SIZE	equ	$1bfc00
IO_KEYQ_WAITING	equ	$1bfc01
IO_KEYQ_DEQUEUE	equ	$1bfc02
IO_KEYQ_CLEAR	equ	$1bfc03
IO_CON_CLS	equ	$1bfc10
IO_CON_CHAROUT	equ	$1bfc12
IO_CON_CURSORH	equ	$1bfc14
IO_CON_CURSORV	equ	$1bfc15
IO_VIDMODE	equ	$1bfc20
IO_VIDBUSY	equ	$1bfc22
IO_VIDCONSOLE	equ	$1bfc23
IO_TICKS	equ	$1bfc24
IO_MATH_A	equ	$1bfc26
IO_MATH_B	equ	$1bfc2a
IO_MATH_OP	equ	$1bfc2c
IO_DMA		equ	$1bfc2e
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
IO_DMA_TABLE	equ	$1bfc9d

SPRTAB		equ	$4c000
MAPBUF		equ	$4d000		; the layer's map: 30 x 14 tiles
MASK		equ	$50000		; the terrain: a byte a pixel
PW		equ	480		; the playfield
PH		equ	224
PANELY		equ	236		; the panel's buttons
STATY		equ	226		; the status line
KEY		equ	$0f0f		; see-through (sprites), and air over the layer
SPRSIZE		equ	18

; the terrain mask's bytes
M_AIR		equ	0
M_ROCK		equ	1
M_STEEL		equ	2
M_BRICK		equ	4
M_LAVA		equ	8		; (solid: M_ROCK, M_STEEL, M_BRICK: the mask AND 7)

; the sprite slots
SL_TORCH	equ	0		; 0-1
SL_CLINK	equ	2		; 2-41: a Clinker each
SL_DIGIT	equ	42		; 42-59: countdowns
SL_ARROW	equ	60		; 60-61: the "more this way" arrows
NSLOTS		equ	62
NCLINK		equ	40		; the most Clinkers in a level
NDIGITS		equ	18

; a Clinker: 32 bytes
C_ST		equ	0		; the state (ST_), 0 = none
C_X		equ	2		; where its feet are
C_Y		equ	4
C_DIR		equ	6		; 1 right, -1 left
C_ANIM		equ	8		; ticks in this state (for the pictures)
C_T		equ	10		; a timer for the state's work
C_FALL		equ	12		; how far it has fallen
C_FL		equ	14		; abilities: FL_CLIMB, FL_FLOAT
C_BOMB		equ	16		; ticks to the bang (0: none)
C_N		equ	18		; bricks left to lay
CSIZE		equ	32
FL_CLIMB	equ	1
FL_FLOAT	equ	2

ST_NONE		equ	0
ST_WALK		equ	1
ST_FALL		equ	2
ST_CLIMB	equ	3
ST_FLOAT	equ	4
ST_BLOCK	equ	5
ST_BUILD	equ	6
ST_SHRUG	equ	7
ST_BASH		equ	8
ST_MINE		equ	9
ST_DIG		equ	10
ST_SPLAT	equ	11
ST_BURN		equ	12
ST_EXIT		equ	13
ST_BOOM		equ	14

SK_CLIMB	equ	0		; the skills, as the panel has them
SK_FLOAT	equ	1
SK_BOMB		equ	2
SK_BLOCK	equ	3
SK_BUILD	equ	4
SK_BASH		equ	5
SK_MINE		equ	6
SK_DIG		equ	7

; a level (foundrygen.py): little endian words
LV_NAME		equ	0
LV_TOTAL	equ	24
LV_NEED		equ	26
LV_RATE		equ	28
LV_MIN		equ	30
LV_HX		equ	32
LV_HY		equ	34
LV_EX		equ	36
LV_EY		equ	38
LV_SKILLS	equ	40
LV_WIDTH	equ	48		; 480-960: wider than the screen, it scrolls
LV_PIECESAT	equ	50		; where the pieces are (from the level's start)
LV_MAP		equ	52		; the layer's map: width / 16 x 14

FALLDEATH	equ	64		; a fall further than this is fatal
BOMBTIME	equ	150		; 5 seconds
RINGN		equ	64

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
	move.l	sp,oldsp
	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	move.b	d0,IO_KEYQ_CLEAR
	bsr	snd_init
	clr.w	rhead
	clr.w	rtail
	move.w	#PW,lvw
	bsr	setwidth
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
	move.w	#-1,cursorshape
	bsr	ticks
	move.w	d0,lastticks
	clr.w	level
.title:
	bsr	title
	tst.w	d0
	bne	.quit
.play:
	bsr	playlevel		; D0: 0 failed, 1 done, 2 given up
	cmp.w	#2,d0
	beq	.title
	tst.w	d0
	beq	.play
	addq.w	#1,level
	cmp.w	#NLEVELS,level
	blo	.play
	bsr	victory
	clr.w	level
	bra	.title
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
	beq.s	.w
	bra	exit

; ---- timing ---------------------------------------------------------------------------

; D0.W = IO_TICKS
ticks:
	move.l	d1,-(sp)
.r:
	moveq	#0,d1
	move.b	IO_TICKS+1,d1
	moveq	#0,d0
	move.b	IO_TICKS,d0
	cmp.b	IO_TICKS+1,d1
	bne.s	.r
	lsl.w	#8,d1
	or.w	d1,d0
	move.l	(sp)+,d1
	rts

; the next frame: 2 ticks after the last (30 a second); then wait for the console to
; finish showing one (IO_VIDBUSY), so what's changed lands between two of its frames
waitframe:
	movem.l	d0-d2,-(sp)
.w:
	bsr	ticks
	move.w	d0,d1
	sub.w	lastticks,d1
	cmp.w	#2,d1
	blo.s	.w
	cmp.w	#6,d1
	bhi.s	.late
	addq.w	#2,lastticks
	bra.s	.v
.late:
	move.w	d0,lastticks
.v:
	tst.b	IO_VIDCONSOLE		; (no console that draws: no waiting)
	bpl.s	.x
	bsr	ticks
	move.w	d0,d2
.p1:
	tst.b	IO_VIDBUSY
	bmi.s	.p2
	bsr	ticks
	sub.w	d2,d0
	cmp.w	#2,d0
	blo.s	.p1
	bra.s	.x
.p2:
	tst.b	IO_VIDBUSY
	bpl.s	.x
	bsr	ticks
	sub.w	d2,d0
	cmp.w	#2,d0
	blo.s	.p2
.x:
	bsr	mus_tick		; (the music goes on in every loop that waits)
	movem.l	(sp)+,d0-d2
	rts

; ---- the accelerators -------------------------------------------------------------------

; D0.L = D0.W x D1.W, unsigned (the multiplier)
mul:
	move.l	d1,-(sp)
	and.l	#$ffff,d0
	IOW	d0,IO_MATH_A
	clr.b	IO_MATH_A+2
	clr.b	IO_MATH_A+3
	IOW	d1,IO_MATH_B
	move.b	#1,IO_MATH_OP
	moveq	#0,d0
	move.b	IO_MATH_A+3,d0
	lsl.l	#8,d0
	move.b	IO_MATH_A+2,d0
	lsl.l	#8,d0
	move.b	IO_MATH_A+1,d0
	lsl.l	#8,d0
	move.b	IO_MATH_A,d0
	move.l	(sp)+,d1
	rts

; D0.W = D0.W / D1.W, D1.W = the remainder, unsigned (the divider)
div:
	and.l	#$ffff,d0
	IOW	d0,IO_MATH_A
	clr.b	IO_MATH_A+2
	clr.b	IO_MATH_A+3
	IOW	d1,IO_MATH_B
	move.b	#3,IO_MATH_OP
	moveq	#0,d0
	move.b	IO_MATH_A+1,d0
	lsl.w	#8,d0
	move.b	IO_MATH_A,d0
	moveq	#0,d1
	move.b	IO_MATH_B+1,d1
	lsl.w	#8,d1
	move.b	IO_MATH_B,d1
	rts

; fill D0.L bytes at A0 with the byte D1 (DMA)
dmafill:
	movem.l	d0/d2/a1,-(sp)
	lea	dmat,a1
	move.b	#2,(a1)
	move.l	a0,d2
	movem.l	d0/a0,-(sp)
	move.l	d2,d0
	lea	6(a1),a0
	bsr	stle32
	movem.l	(sp)+,d0/a0
	movem.l	a0,-(sp)
	lea	10(a1),a0
	bsr	stle32
	movem.l	(sp)+,a0
	move.b	d1,14(a1)
	move.l	a1,d2
	move.b	d2,IO_DMA_TABLE
	lsr.l	#8,d2
	move.b	d2,IO_DMA_TABLE+1
	lsr.l	#8,d2
	move.b	d2,IO_DMA_TABLE+2
	move.b	#0,IO_DMA
	movem.l	(sp)+,d0/d2/a1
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

; copy a picture from memory: A0 = it, D2 = its width (pixels), D3 = its height, to D0,
; D1 on the screen; D4 = 0: all of it, 1: not the see-through pixels (the blitter)
blitpic:
	movem.l	d0-d5,-(sp)
	moveq	#3,d5
	add.w	d4,d5
	move.b	d5,IO_GR_BLIT_MODE
	move.w	#KEY,d5
	IOW	d5,IO_GR_BLIT_COLOR
	move.l	a0,d5
	move.b	d5,IO_GR_BLIT_SRC
	lsr.l	#8,d5
	move.b	d5,IO_GR_BLIT_SRC+1
	lsr.l	#8,d5
	move.b	d5,IO_GR_BLIT_SRC+2
	move.w	d2,d5
	add.w	d5,d5
	IOW	d5,IO_GR_BLIT_STRIDE
	moveq	#0,d5
	IOW	d5,IO_GR_BLIT_X1
	IOW	d5,IO_GR_BLIT_Y1
	subq.w	#1,d2
	IOW	d2,IO_GR_BLIT_X2
	subq.w	#1,d3
	IOW	d3,IO_GR_BLIT_Y2
	IOW	d0,IO_GR_BLIT_DX
	IOW	d1,IO_GR_BLIT_DY
	move.b	#0,IO_GR_BLIT
	movem.l	(sp)+,d0-d5
	rts

; text A0 (ending with 0) at D0, D1, color D2, D3 times the font's size (the character
; plotter, no background)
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
	move.w	d4,d0			; half its width: length x 3 x size
	add.w	d4,d4
	add.w	d0,d4
	mulu	d3,d4
	move.w	#240,d0
	sub.w	d4,d0
	bsr	drawtext
	movem.l	(sp)+,d0/d4/a1
	rts

; ---- the layer ------------------------------------------------------------------------

; the tile layer: MAPBUF, 30 x 14 tiles of 16, over rows 0-223, on
layeron:
	movem.l	d0/a0,-(sp)
	lea	layerd,a0
	move.b	#$80,(a0)
	move.b	#16,1(a0)
	move.w	lvw,d0			; the map: the level's width / 16 x 14
	lsr.w	#4,d0
	lea	2(a0),a0
	bsr	stle16
	move.w	#14,d0
	lea	2(a0),a0
	bsr	stle16
	move.w	camx,d0			; scrolled to camx, 0
	lea	2(a0),a0
	bsr	stle16
	moveq	#0,d0
	lea	2(a0),a0
	bsr	stle16
	lea	2(a0),a0		; rows 0 to PH - 1
	bsr	stle16
	move.w	#PH,d0
	lea	2(a0),a0
	bsr	stle16
	move.l	#MAPBUF,d0
	lea	2(a0),a0
	bsr	stle32
	move.l	#gfx_tiles,d0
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

; the layer scrolled to camx
layerscroll:
	movem.l	d0/a0,-(sp)
	move.w	camx,d0
	lea	layerd+6,a0
	bsr	stle16
	movem.l	(sp)+,d0/a0
	rts

layeroff:
	clr.b	IO_GR_LAYER
	clr.b	IO_GR_LAYER+1
	clr.b	IO_GR_LAYER+2
	clr.b	IO_GR_LAYER+3
	rts

; the lava's tiles move on a frame (every 8 frames)
lavaanim:
	movem.l	d0-d2/a0,-(sp)
	lea	MAPBUF,a0
	move.w	mapn,d2
	subq.w	#1,d2
.l:
	move.b	(a0),d0
	cmp.b	#T_LAVATOP,d0
	blo.s	.n
	move.b	d0,d1
	and.b	#3,d1
	addq.b	#1,d1
	and.b	#3,d1
	and.b	#$fc,d0
	or.b	d1,d0
	move.b	d0,(a0)
.n:
	addq.l	#1,a0
	dbra	d2,.l
	movem.l	(sp)+,d0-d2/a0
	rts

; ---- the sprites ----------------------------------------------------------------------

; NSLOTS hidden sprites in a row, each pointing at its picture; the mouse cursor's sprite
; is linked after the last (lastslot: its +8)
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
	blo.s	.s
	move.l	#SPRTAB,d0
	lea	IO_GR_SPRITE_TABLE,a0
	bsr	stle32
	move.b	#$80,IO_GR_SPRITES_ON
	movem.l	(sp)+,d0-d2/a0-a1
	rts

; sprite slot D0: picture A0 (16 x 16; D3 = 8: 8 x 8) at D1, D2 (shown); A0 = 0 hides it
setspr:
	movem.l	d0-d3/a0-a1,-(sp)
	mulu	#SPRSIZE,d0
	lea	SPRTAB+2,a1
	adda.l	d0,a1
	cmp.w	#0,a0
	beq.s	.hide
	move.b	d3,(a1)
	move.b	#$c0,1(a1)
	ror.w	#8,d1
	move.w	d1,4(a1)
	ror.w	#8,d2
	move.w	d2,6(a1)
	move.l	a0,d0
	lea	14(a1),a0
	bsr	stle32
	bra.s	.x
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

; the torches each side of the exit (D0 = 0: hidden)
torches:
	movem.l	d0-d3/a0,-(sp)
	tst.w	d0
	beq.s	.off
	move.w	frame,d0
	lsr.w	#2,d0
	and.w	#3,d0
	lsl.w	#8,d0
	add.w	d0,d0
	lea	gfx_torch,a0
	adda.w	d0,a0
	moveq	#16,d3
	move.w	exitx,d1
	sub.w	camx,d1
	sub.w	torchgap,d1
	sub.w	#16,d1
	move.w	exity,d2
	sub.w	#30,d2
	moveq	#SL_TORCH,d0
	bsr	setspr
	add.w	torchgap,d1
	add.w	torchgap,d1
	add.w	#16,d1
	lea	512(a0),a0		; (the other one a frame on)
	cmpa.l	#gfx_torch+4*512,a0
	blo.s	.t
	lea	gfx_torch,a0
.t:
	moveq	#SL_TORCH+1,d0
	bsr	setspr
	movem.l	(sp)+,d0-d3/a0
	rts
.off:
	sub.l	a0,a0
	moveq	#SL_TORCH,d0
	bsr	setspr
	moveq	#SL_TORCH+1,d0
	bsr	setspr
	movem.l	(sp)+,d0-d3/a0
	rts

; ---- the mouse ------------------------------------------------------------------------

; the callback (interrupt time): D0 = the event, D1 = x, D2 = y, D3 = the button: into the
; ring. A move right behind a move replaces it, and a press or release replaces the
; newest move if the ring is full (none is lost)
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

; the next event: D0 = the kind (1 press, 2 release, 3 move), D1 = x, D2 = y, D3 = the
; button; carry set: none. mx, my follow the mouse
getevent:
	movem.l	d4-d5/a0,-(sp)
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
	move.w	d1,mx
	move.w	d2,my
	movem.l	(sp)+,d4-d5/a0		; (MOVEM keeps the flags)
	andi	#$fe,ccr
	rts
.none:
	movem.l	(sp)+,d4-d5/a0
	ori	#1,ccr
	rts

flushevents:
	move.w	rhead,rtail
	rts

; wait for a click or a key: D0 = the key (0: a click)
waitclick:
	bsr	flushevents
	move.b	d0,IO_KEYQ_CLEAR
.w:
	bsr	waitframe
	addq.w	#1,frame
	moveq	#1,d0
	bsr	torches
	move.w	frame,d0
	and.w	#7,d0
	bne.s	.e
	bsr	lavaanim
	tst.w	indoors			; (the doors only in a level)
	beq.s	.e
	bsr	drawdoors
.e:
	bsr	getevent
	bcs.s	.k
	cmp.w	#1,d0
	bne.s	.e
	moveq	#0,d0
	rts
.k:
	tst.b	IO_KEYQ_SIZE
	beq.s	.w
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	tst.b	d0
	bne.s	.r
	moveq	#' ',d0
.r:
	rts

; the cursor: D0 = 0 the arrow, 1 the cross, 2 the selection box (only when it changes)
setcursor:
	cmp.w	cursorshape,d0
	beq.s	.r
	movem.l	d0-d1/a0,-(sp)
	move.w	d0,cursorshape
	cmp.w	#2,d0
	beq.s	.box
	moveq	#SHAPE_ARROW,d1
	tst.w	d0
	beq.s	.s
	moveq	#SHAPE_CROSS,d1
.s:
	moveq	#MOUSE_SHAPE,d0
	jsr	SYSVEC
	bra.s	.x
.box:
	moveq	#MOUSE_CUSTOM,d0
	lea	cur_select,a0
	jsr	SYSVEC
.x:
	movem.l	(sp)+,d0-d1/a0
.r:
	rts

; ---- the terrain ------------------------------------------------------------------------

; rowtab: the mask's address of each row (MASK + y x the level's width: the multiplier)
rowtabinit:
	movem.l	d0-d2/a0,-(sp)
	lea	rowtab,a0
	moveq	#0,d2
.l:
	move.w	d2,d0
	move.w	lvw,d1
	bsr	mul
	add.l	#MASK,d0
	move.l	d0,(a0)+
	addq.w	#1,d2
	cmp.w	#PH,d2
	blo.s	.l
	movem.l	(sp)+,d0-d2/a0
	rts

; D0 = the mask at D1, D2 (off the sides: steel; above or below: air). Keeps the rest
pix:
	cmp.w	lvw,d1
	bhs.s	.side
	cmp.w	#PH,d2
	bhs.s	.air
	move.l	a0,-(sp)
	move.w	d2,d0
	lsl.w	#2,d0
	lea	rowtab,a0
	move.l	(a0,d0.w),a0
	moveq	#0,d0
	move.b	(a0,d1.w),d0
	move.l	(sp)+,a0
	rts
.side:
	moveq	#M_STEEL,d0
	rts
.air:
	moveq	#M_AIR,d0
	rts

; Z clear if D1, D2 is solid (slag, steel, brick)
solid:
	move.l	d0,-(sp)
	bsr	pix
	and.b	#7,d0
	movem.l	(sp)+,d0		; (MOVEM keeps the flags)
	rts

; Z clear if D1, D2 is lava
islava:
	move.l	d0,-(sp)
	bsr	pix
	and.b	#M_LAVA,d0
	movem.l	(sp)+,d0
	rts

; mask row D1 from x D0, D2 bytes = D3 (DMA)
maskrow:
	movem.l	d0-d4/a0,-(sp)
	tst.w	d2
	ble.s	.r
	move.w	d1,d4
	lsl.w	#2,d4
	lea	rowtab,a0
	move.l	(a0,d4.w),a0
	adda.w	d0,a0
	moveq	#0,d0
	move.w	d2,d0
	move.w	d3,d1
	bsr	dmafill
.r:
	movem.l	(sp)+,d0-d4/a0
	rts

; the level's pieces into the mask (A0 = the first piece)
pieces:
	movem.l	d0-d7/a0,-(sp)
.p:
	moveq	#0,d7
	move.b	(a0),d7			; the kind
	beq	.done
	moveq	#0,d3
	move.b	1(a0),d3		; the material
	addq.l	#2,a0
	bsr	ldle
	move.w	d0,d4			; x
	bsr	ldle
	move.w	d0,d5			; y
	bsr	ldle
	move.w	d0,d6			; w
	bsr	ldle			; h
	move.w	d0,-(sp)
	moveq	#0,d1			; the row in it
.row:
	cmp.w	(sp),d1
	bhs.s	.next
	move.w	d4,d0
	move.w	d6,d2
	cmp.w	#1,d7
	beq.s	.go
	; a ramp: this row's width = w x (row + 1) / h
	movem.l	d0-d1,-(sp)
	move.w	d1,d0
	addq.w	#1,d0
	move.w	d6,d1
	bsr	mul
	move.w	8(sp),d1		; (h)
	bsr	div
	move.w	d0,d2
	movem.l	(sp)+,d0-d1
	cmp.w	#2,d7
	bne.s	.go			; 3: rises to the left, from x
	add.w	d6,d0			; 2: rises to the right, to x + w
	sub.w	d2,d0
.go:
	movem.l	d1,-(sp)
	add.w	d5,d1
	cmp.w	#PH,d1
	bhs.s	.skip
	bsr	maskrow
.skip:
	movem.l	(sp)+,d1
	addq.w	#1,d1
	bra.s	.row
.next:
	addq.l	#2,sp
	bra	.p
.done:
	movem.l	(sp)+,d0-d7/a0
	rts

; draw rows D0 to D1 - 1 of the playfield from the mask, screen columns rendx0 to
; rendx1 - 1 (the level from camx): runs of each material, its texture copied from memory
; (the blitter); air and lava are the overlay color
render:
	movem.l	d0-d7/a0-a2,-(sp)
	move.w	d0,d7			; the row
	move.w	d1,d6			; the end
.row:
	cmp.w	d6,d7
	bhs	.done
	move.w	d7,d0
	lsl.w	#2,d0
	lea	rowtab,a0
	move.l	(a0,d0.w),a0
	move.w	camx,d5			; x: the window's left (in the level)
	add.w	rendx0,d5
	move.w	camx,d2			; its right
	add.w	rendx1,d2
.run:
	cmp.w	d2,d5
	bhs.s	.nrow
	move.b	(a0,d5.w),d4		; this run's material
	move.w	d5,d3
.len:
	addq.w	#1,d3
	cmp.w	d2,d3
	bhs.s	.got
	cmp.b	(a0,d3.w),d4
	beq.s	.len
.got:
	bsr	drawrun			; D5 to D3 - 1 of row D7, material D4
	move.w	d3,d5
	bra.s	.run
.nrow:
	addq.w	#1,d7
	bra	.row
.done:
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; a run of row D7 from D5 to D3 - 1 (in the level), material D4.B
drawrun:
	movem.l	d0-d6/a0,-(sp)
	move.b	d4,d0
	and.b	#7,d0
	bne.s	.tex
	move.w	d5,d0			; air or lava: the overlay color
	sub.w	camx,d0
	move.w	d7,d1
	move.w	d3,d2
	sub.w	d5,d2
	moveq	#1,d3
	move.w	#KEY,d4
	bsr	fillrect
	bra	.x
.tex:
	ext.w	d0			; the texture: slag 0, steel 1, brick 2
	lea	textab,a0
	move.b	(a0,d0.w),d0
	mulu	#64*64*2,d0
	add.l	#gfx_tex,d0
	move.w	d7,d1			; its row: y mod 64
	and.w	#63,d1
	mulu	#128,d1
	add.l	d1,d0
	move.b	#3,IO_GR_BLIT_MODE
	move.b	d0,IO_GR_BLIT_SRC
	lsr.l	#8,d0
	move.b	d0,IO_GR_BLIT_SRC+1
	lsr.l	#8,d0
	move.b	d0,IO_GR_BLIT_SRC+2
	move.w	#128,d0
	IOW	d0,IO_GR_BLIT_STRIDE
	moveq	#0,d0
	IOW	d0,IO_GR_BLIT_Y1
	IOW	d0,IO_GR_BLIT_Y2
	IOW	d7,IO_GR_BLIT_DY
.seg:					; pieces up to the texture's next 64 pixel edge
	cmp.w	d3,d5
	bhs.s	.x
	move.w	d5,d0
	and.w	#63,d0			; X1
	move.w	d5,d1
	or.w	#63,d1
	addq.w	#1,d1			; the edge
	cmp.w	d3,d1
	bls.s	.e
	move.w	d3,d1
.e:
	move.w	d1,d2
	sub.w	d5,d2			; the length
	IOW	d0,IO_GR_BLIT_X1
	add.w	d2,d0
	subq.w	#1,d0
	IOW	d0,IO_GR_BLIT_X2
	move.w	d5,d0			; (on the screen: less camx)
	sub.w	camx,d0
	IOW	d0,IO_GR_BLIT_DX
	move.b	#0,IO_GR_BLIT
	move.w	d1,d5
	bra.s	.seg
.x:
	movem.l	(sp)+,d0-d6/a0
	rts

; dig out the rectangle D0, D1 to D2, D3 (corners included, clipped to the playfield):
; slag and brick become air, on the screen too (the overlay color). Steel in it: carry
; set, nothing dug. Else carry clear, D4 = how many pixels went
dig:
	movem.l	d0-d3/d5-d7/a0,-(sp)
	move.w	frame,d5
	sub.w	digsnd,d5
	cmp.w	#6,d5
	blo.s	.q
	move.w	frame,digsnd
	move.w	d0,d2
	moveq	#SFX_DIG,d0
	bsr	sfxat
	move.l	(sp),d0			; (D0 and D2 again, as they were saved)
	move.l	8(sp),d2
.q:
	tst.w	d0
	bpl.s	.c1
	moveq	#0,d0
.c1:
	tst.w	d1
	bpl.s	.c2
	moveq	#0,d1
.c2:
	move.w	lvw,d4
	subq.w	#1,d4
	cmp.w	d4,d2
	ble.s	.c3
	move.w	d4,d2
.c3:
	cmp.w	#PH-1,d3
	ble.s	.c4
	move.w	#PH-1,d3
.c4:
	moveq	#0,d4
	cmp.w	d0,d2
	blt	.ok
	cmp.w	d1,d3
	blt	.ok
	; steel?
	move.w	d1,d6
.s1:
	move.w	d6,d7
	lsl.w	#2,d7
	lea	rowtab,a0
	move.l	(a0,d7.w),a0
	move.w	d0,d5
.s2:
	cmp.b	#M_STEEL,(a0,d5.w)
	beq	.steel
	addq.w	#1,d5
	cmp.w	d2,d5
	ble.s	.s2
	addq.w	#1,d6
	cmp.w	d3,d6
	ble.s	.s1
	; dig
	move.w	d1,d6
.d1:
	move.w	d6,d7
	lsl.w	#2,d7
	lea	rowtab,a0
	move.l	(a0,d7.w),a0
	move.w	d0,d5
.d2:
	move.b	(a0,d5.w),d7
	and.b	#7,d7
	beq.s	.d3
	clr.b	(a0,d5.w)
	addq.w	#1,d4
.d3:
	addq.w	#1,d5
	cmp.w	d2,d5
	ble.s	.d2
	addq.w	#1,d6
	cmp.w	d3,d6
	ble.s	.d1
	tst.w	d4
	beq.s	.ok
	movem.l	d0-d4,-(sp)		; the screen: the overlay color
	sub.w	d0,d2
	addq.w	#1,d2
	sub.w	camx,d0
	sub.w	d1,d3
	addq.w	#1,d3
	move.w	#KEY,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
.ok:
	movem.l	(sp)+,d0-d3/d5-d7/a0
	andi	#$fe,ccr
	rts
.steel:
	moveq	#0,d4
	movem.l	(sp)+,d0-d3/d5-d7/a0
	ori	#1,ccr
	rts

; a bomb at D0, D1: a circle of radius 10 blown away (not steel, not lava)
blast:
	movem.l	d0-d7/a0-a1,-(sp)
	move.w	d0,d6			; the middle
	move.w	d1,d7
	lea	circle(pc),a1
	moveq	#-10,d5			; the row, from the middle
.row:
	move.w	d7,d1
	add.w	d5,d1
	bmi.s	.nrow
	cmp.w	#PH,d1
	bhs.s	.nrow
	move.w	d5,d0
	add.w	#10,d0
	moveq	#0,d2
	move.b	(a1,d0.w),d2		; the half width
	move.w	d1,d0
	lsl.w	#2,d0
	lea	rowtab,a0
	move.l	(a0,d0.w),a0
	move.w	d6,d3
	sub.w	d2,d3			; from
	add.w	d6,d2			; to
	moveq	#-1,d4			; the run being cleared starts (-1: none)
.px:
	cmp.w	d2,d3
	bgt.s	.end
	tst.w	d3
	bmi.s	.skip
	cmp.w	lvw,d3
	bhs.s	.end
	move.b	(a0,d3.w),d0
	cmp.b	#M_ROCK,d0
	beq.s	.clr
	cmp.b	#M_BRICK,d0
	beq.s	.clr
	bsr.s	.flush			; (steel, lava, air: the run so far)
	bra.s	.skip
.clr:
	clr.b	(a0,d3.w)
	tst.w	d4
	bpl.s	.skip
	move.w	d3,d4
.skip:
	addq.w	#1,d3
	bra.s	.px
.end:
	bsr.s	.flush
.nrow:
	addq.w	#1,d5
	cmp.w	#10,d5
	ble.s	.row
	movem.l	(sp)+,d0-d7/a0-a1
	rts
.flush:					; the run D4 to D3 - 1 of row D1: the overlay color
	tst.w	d4
	bmi.s	.fr
	movem.l	d0-d4,-(sp)
	move.w	d3,d2
	sub.w	d4,d2
	move.w	d4,d0
	sub.w	camx,d0
	moveq	#1,d3
	move.w	#KEY,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	moveq	#-1,d4
.fr:
	rts

; a brick: 8 x 2 at D0 (its left), D1 (its top), where it's air
brick:
	movem.l	d0-d5/a0,-(sp)
	moveq	#1,d5			; 2 rows
.r:
	cmp.w	#PH,d1
	bhs.s	.n
	move.w	d1,d2
	lsl.w	#2,d2
	lea	rowtab,a0
	move.l	(a0,d2.w),a0
	moveq	#7,d3
	move.w	d0,d2
.c:
	cmp.w	lvw,d2
	bhs.s	.cn
	tst.b	(a0,d2.w)
	bne.s	.cn
	move.b	#M_BRICK,(a0,d2.w)
	movem.l	d0-d4,-(sp)
	move.w	d2,d0
	sub.w	camx,d0
	moveq	#1,d2
	moveq	#1,d3
	move.w	#BRICK1,d4
	tst.w	d5
	bne.s	.top
	move.w	#BRICK2,d4
.top:
	bsr	fillrect
	movem.l	(sp)+,d0-d4
.cn:
	addq.w	#1,d2
	dbra	d3,.c
.n:
	addq.w	#1,d1
	dbra	d5,.r
	movem.l	(sp)+,d0-d5/a0
	rts
BRICK1		equ	$fb7
BRICK2		equ	$c74

; ---- a level ----------------------------------------------------------------------------

; D0: 0 failed, 1 done, 2 given up (Escape)
playlevel:
	bsr	loadlevel
	bsr	intro
	cmp.b	#27,d0
	beq	.giveup
	moveq	#0,d0			; the levels' three songs in turn
	move.w	level,d0
	divu	#3,d0
	swap	d0
	add.w	#MUS_LVLA,d0
	bsr	mus_start
.frame:
	bsr	waitframe
	addq.w	#1,frame
	bsr	input
	bsr	edgepan
	tst.w	giveup
	bne	.giveup
	tst.w	paused
	bne.s	.nt
	bsr	tick
	tst.w	fast
	beq.s	.nt
	bsr	tick
	bsr	tick
.nt:
	bsr	show
	tst.w	ended
	beq.s	.frame
	moveq	#2,d0			; a pause before the result, the sprites still going
.pause:
	move.w	d0,-(sp)
	moveq	#29,d1
.w:
	bsr	waitframe
	addq.w	#1,frame
	bsr	show
	dbra	d1,.w
	move.w	(sp)+,d0
	bsr	result			; D0 = 0 failed, 1 done
	rts
.giveup:
	bsr	hideall
	moveq	#2,d0
	rts

; set up level `level`: the terrain, the screen, the Clinkers, the panel
loadlevel:
	movem.l	d0-d7/a0-a2,-(sp)
	bsr	hideall
	moveq	#0,d0
	bsr	setcursor
	move.w	level,d0
	lsl.w	#2,d0
	lea	levels,a0
	move.l	(a0,d0.w),a2
	move.l	a2,lvptr
	move.w	#16,torchgap
	move.w	#1,indoors
	lea	LV_TOTAL(a2),a0
	bsr	ldle
	move.w	d0,total
	bsr	ldle
	move.w	d0,need
	bsr	ldle
	move.w	d0,rate
	move.w	d0,minrate
	bsr	ldle
	move.w	#60*30,d1		; minutes x 1800 frames
	bsr	mul
	move.w	d0,timeleft
	bsr	ldle
	move.w	d0,hatchx
	bsr	ldle
	move.w	d0,hatchy
	bsr	ldle
	move.w	d0,exitx
	bsr	ldle
	move.w	d0,exity
	lea	skills,a1		; the skills
	moveq	#7,d1
.sk:
	moveq	#0,d0
	move.b	(a0)+,d0
	move.w	d0,(a1)+
	dbra	d1,.sk
	bsr	ldle			; the width: the mask's rows, the camera
	move.w	d0,lvw
	bsr	setwidth
	move.w	hatchx,d0		; the camera: the chute in the middle (if it can be)
	sub.w	#PW/2,d0
	bsr	clampcam
	move.w	d0,camx
	clr.w	released
	clr.w	out
	clr.w	saved
	clr.w	paused
	clr.w	fast
	clr.w	nuke
	clr.w	nukeclick
	clr.w	ended
	clr.w	giveup
	clr.w	selskill
	clr.w	holdbtn
	move.w	#20,relwait
	lea	clinks,a0		; no Clinkers
	move.w	#NCLINK*CSIZE/4-1,d0
.cl:
	clr.l	(a0)+
	dbra	d0,.cl
	; the mask: all air (DMA), then the pieces
	lea	MASK,a0
	move.w	lvw,d0
	move.w	#PH,d1
	bsr	mul
	moveq	#M_AIR,d1
	bsr	dmafill
	lea	LV_PIECESAT(a2),a0
	bsr	ldle
	lea	(a2,d0.w),a0
	bsr	pieces
	; the layer's map
	lea	LV_MAP(a2),a0
	lea	MAPBUF,a1
	move.w	mapn,d0
	subq.w	#1,d0
.mp:
	move.b	(a0)+,(a1)+
	dbra	d0,.mp
	bsr	layeron
	; the screen: the playfield from the mask, the chute, the door, the panel
	moveq	#0,d0
	move.w	#PH,d1
	bsr	render
	bsr	drawdoors
	bsr	drawpanel
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; the chute and the exit, over the terrain (transparent copies)
drawdoors:
	movem.l	d0-d4/a0,-(sp)
	move.w	frame,d0		; the chute's lamps blink, the door's glow flickers
	and.w	#16,d0
	mulu	#32*24*2/16,d0
	lea	gfx_chute,a0
	adda.w	d0,a0
	move.w	hatchx,d0
	sub.w	#16,d0
	sub.w	camx,d0
	move.w	hatchy,d1
	moveq	#32,d2
	moveq	#24,d3
	moveq	#1,d4
	bsr	blitpic
	move.w	frame,d0
	lsr.w	#3,d0
	and.w	#3,d0
	mulu	#32*32*2,d0
	lea	gfx_door,a0
	adda.l	d0,a0
	move.w	exitx,d0
	sub.w	#16,d0
	sub.w	camx,d0
	move.w	exity,d1
	sub.w	#31,d1
	moveq	#32,d2
	moveq	#32,d3
	bsr	blitpic
	movem.l	(sp)+,d0-d4/a0
	rts

; the level's name and numbers in a box, until a click or a key: D0 = the key (0: a click)
intro:
	movem.l	d1-d4/a0-a1,-(sp)
	bsr	box
	move.l	lvptr,a1
	lea	strbuf,a0
	lea	s_level(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	level,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	lea	strbuf,a0
	moveq	#64,d1
	move.w	#$fc6,d2
	moveq	#1,d3
	bsr	ctext
	move.l	lvptr,a0		; the name
	moveq	#78,d1
	move.w	#$fff,d2
	moveq	#2,d3
	bsr	ctext
	lea	strbuf,a0
	lea	s_clinkers(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	total,d0
	moveq	#2,d1
	bsr	putnum
	lea	s_rescue(pc),a1
	bsr	strcpy
	move.w	need,d0
	moveq	#3,d1
	bsr	putnum
	move.b	#'%',(a0)+
	clr.b	(a0)
	lea	strbuf,a0
	moveq	#104,d1
	move.w	#$cde,d2
	moveq	#1,d3
	bsr	ctext
	lea	strbuf,a0
	lea	s_rate(pc),a1
	bsr	strcpy
	move.w	rate,d0
	moveq	#2,d1
	bsr	putnum
	lea	s_time(pc),a1
	bsr	strcpy
	move.l	lvptr,a1
	moveq	#0,d0
	move.b	LV_MIN(a1),d0
	moveq	#1,d1
	bsr	putnum
	lea	s_min(pc),a1
	bsr	strcpy
	lea	strbuf,a0
	moveq	#116,d1
	bsr	ctext
	lea	s_click(pc),a0
	move.w	#136,d1
	move.w	#$9ab,d2
	bsr	ctext
	bsr	waitclick
	move.w	d0,-(sp)
	moveq	#50,d0			; the box goes: the playfield again
	move.w	#150,d1
	bsr	render
	bsr	drawdoors
	move.w	(sp)+,d0
	movem.l	(sp)+,d1-d4/a0-a1
	rts

; a dark box in the middle of the playfield (rows 50-149)
box:
	movem.l	d0-d4,-(sp)
	moveq	#60,d0
	moveq	#50,d1
	move.w	#360,d2
	moveq	#100,d3
	move.w	#$a84,d4
	bsr	fillrect
	moveq	#62,d0
	moveq	#52,d1
	move.w	#356,d2
	moveq	#96,d3
	move.w	#$112,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

; the level is over: how it went, until a click. D0 = 1: enough were rescued
result:
	movem.l	d1-d4/a0-a1,-(sp)
	bsr	box
	bsr	percent			; D0 = the percentage saved
	move.w	d0,d4
	clr.w	rgood			; enough? (kept in memory: waiting for the click
	cmp.w	need,d4			; changes registers)
	blo.s	.no
	move.w	#1,rgood
.no:
	moveq	#MUS_FAIL,d0
	tst.w	rgood
	beq.s	.m
	moveq	#MUS_WIN,d0
.m:
	bsr	mus_start
	lea	s_done(pc),a0
	tst.w	rgood
	bne.s	.t
	lea	s_short(pc),a0
.t:
	moveq	#66,d1
	move.w	#$fc6,d2
	moveq	#2,d3
	bsr	ctext
	lea	strbuf,a0
	lea	s_rescued(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	d4,d0
	moveq	#3,d1
	bsr	putnum
	lea	s_needed(pc),a1
	bsr	strcpy
	move.w	need,d0
	bsr	putnum
	move.b	#'%',(a0)+
	clr.b	(a0)
	lea	strbuf,a0
	moveq	#96,d1
	move.w	#$fff,d2
	moveq	#1,d3
	bsr	ctext
	lea	s_next(pc),a0
	tst.w	rgood
	bne.s	.c
	lea	s_again(pc),a0
.c:
	move.w	#130,d1
	move.w	#$9ab,d2
	bsr	ctext
	bsr	hideall
	bsr	waitclick
	moveq	#2,d1
	cmp.b	#27,d0			; Escape: back to the title
	beq.s	.r
	move.w	rgood,d1
.r:
	move.w	d1,d0
	movem.l	(sp)+,d1-d4/a0-a1
	rts

; D0 = saved x 100 / total (the multiplier and the divider)
percent:
	move.l	d1,-(sp)
	move.w	saved,d0
	moveq	#100,d1
	bsr	mul
	move.w	total,d1
	bsr	div
	move.l	(sp)+,d1
	rts

; ---- the title and the end ---------------------------------------------------------------

; D0 = 0: play (from level `level`), 1: quit
title:
	movem.l	d1-d4/a0-a1,-(sp)
	moveq	#MUS_TITLE,d0
	bsr	mus_start
	bsr	hideall
	clr.w	indoors
	moveq	#0,d0
	bsr	setcursor
	move.w	#PW,lvw		; one screen wide, the camera at 0
	bsr	setwidth
	clr.w	camx
	lea	level0+LV_MAP,a0	; the plant behind: the first level's
	lea	MAPBUF,a1
	move.w	#30*14-1,d0
.mp:
	move.b	(a0)+,(a1)+
	dbra	d0,.mp
	bsr	layeron
	moveq	#0,d0
	moveq	#0,d1
	move.w	#PW,d2
	move.w	#PH,d3
	move.w	#KEY,d4
	bsr	fillrect
	move.w	#PH,d1
	moveq	#48,d3
	move.w	#$112,d4
	bsr	fillrect
	move.w	#240,exitx		; (the torches each side of the title)
	move.w	#78,exity
	move.w	#200,torchgap
	moveq	#60,d0
	move.w	#$201,d4
	moveq	#40,d1
	move.w	#360,d2
	moveq	#56,d3
	bsr	fillrect
	lea	s_title(pc),a0
	moveq	#44,d1
	move.w	#$fa3,d2
	moveq	#4,d3
	bsr	ctext
	lea	s_sub(pc),a0
	moveq	#84,d1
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
	lea	s_start(pc),a0
	move.w	#240,d1
	move.w	#$fff,d2
	bsr	ctext
	lea	s_keys(pc),a0
	move.w	#254,d1
	move.w	#$9ab,d2
	bsr	ctext
.again:
	bsr	showlevelpick
	bsr	waitclick
	tst.b	d0
	beq	.play
	cmp.b	#' ',d0
	beq	.play
	cmp.b	#13,d0
	beq	.play
	cmp.b	#'Q',d0
	beq	.quit
	cmp.b	#27,d0
	beq	.quit
	cmp.b	#'T',d0			; T: the sound (all, effects only, none)
	bne	.nt
	bsr	snd_cycle
	bra	.again
.nt:
	cmp.b	#8,d0			; left arrow: the level before
	beq	.down
	cmp.b	#'-',d0
	beq	.down
	cmp.b	#11,d0			; right arrow
	beq	.up
	cmp.b	#'+',d0
	beq	.up
	cmp.b	#'=',d0
	beq	.up
	; a digit: the level's number (two digits within 2 seconds make one number)
	cmp.b	#'0',d0
	blo	.again
	cmp.b	#'9',d0
	bhi	.again
	sub.b	#'0',d0
	and.w	#$ff,d0
	move.w	frame,d1
	sub.w	digtime,d1
	move.w	frame,digtime
	cmp.w	#60,d1
	bhs	.new
	move.w	typed,d1		; the second digit
	mulu	#10,d1
	add.w	d0,d1
	cmp.w	#NLEVELS,d1
	bhi	.new
	move.w	d1,d0
.new:
	move.w	d0,typed
	beq	.again
	cmp.w	#NLEVELS,d0
	bhi	.again
	subq.w	#1,d0
	move.w	d0,level
	bra	.again
.down:
	tst.w	level
	beq	.again
	subq.w	#1,level
	bra	.again
.up:
	cmp.w	#NLEVELS-1,level
	bhs	.again
	addq.w	#1,level
	bra	.again
.play:
	moveq	#0,d0
	bra	.x
.quit:
	moveq	#1,d0
.x:
	movem.l	(sp)+,d1-d4/a0-a1
	rts

; "LEVEL nn: NAME" on the title screen
showlevelpick:
	movem.l	d0-d4/a0-a1,-(sp)
	moveq	#0,d0
	move.w	#200,d1
	move.w	#PW,d2
	moveq	#20,d3
	move.w	#$201,d4
	bsr	fillrect
	lea	strbuf,a0
	lea	s_startat(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	level,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	move.b	#':',(a0)+
	move.b	#' ',(a0)+
	move.w	level,d0
	lsl.w	#2,d0
	lea	levels,a1
	move.l	(a1,d0.w),a1
	bsr	strcpy
	lea	strbuf,a0
	move.w	#204,d1
	move.w	#$fc6,d2
	moveq	#1,d3
	bsr	ctext
	lea	s_arrows(pc),a0
	move.w	#214,d1
	move.w	#$9ab,d2
	bsr	ctext
	movem.l	(sp)+,d0-d4/a0-a1
	rts

victory:
	movem.l	d0-d4/a0,-(sp)
	moveq	#MUS_VICTORY,d0
	bsr	mus_start
	bsr	box
	lea	s_win1(pc),a0
	moveq	#70,d1
	move.w	#$fc6,d2
	moveq	#2,d3
	bsr	ctext
	lea	s_win2(pc),a0
	moveq	#100,d1
	move.w	#$fff,d2
	moveq	#1,d3
	bsr	ctext
	lea	s_click(pc),a0
	move.w	#130,d1
	move.w	#$9ab,d2
	bsr	ctext
	bsr	waitclick
	movem.l	(sp)+,d0-d4/a0
	rts

; ---- the panel ---------------------------------------------------------------------------

; the buttons along the bottom: - + the 8 skills, pause, nuke; and the status line
drawpanel:
	movem.l	d0-d4,-(sp)
	moveq	#0,d0
	move.w	#PH,d1
	move.w	#PW,d2
	moveq	#272-PH,d3
	move.w	#$112,d4
	bsr	fillrect
	moveq	#0,d0
.b:
	bsr	drawbutton
	addq.w	#1,d0
	cmp.w	#12,d0
	blo.s	.b
	move.w	#-1,shownout		; (the status line: drawn next frame)
	movem.l	(sp)+,d0-d4
	rts

; button D0 (0-11): its frame (lit: the skill chosen), its icon, its number
drawbutton:
	movem.l	d0-d5/a0,-(sp)
	move.w	d0,d5
	mulu	#40,d0
	move.w	#PANELY,d1
	moveq	#40,d2
	moveq	#36,d3
	move.w	#$223,d4
	move.w	d5,-(sp)
	subq.w	#2,d5
	cmp.w	selskill,d5
	bne.s	.f
	move.w	#$ec3,d4
.f:
	move.w	(sp)+,d5
	cmp.w	#10,d5			; pause: lit while paused
	bne.s	.f2
	tst.w	paused
	beq.s	.f2
	move.w	#$ec3,d4
.f2:
	bsr	fillrect
	addq.w	#2,d0
	addq.w	#2,d1
	moveq	#36,d2
	moveq	#32,d3
	move.w	#$334,d4
	bsr	fillrect
	add.w	#10,d0			; the icon
	addq.w	#1,d1
	moveq	#16,d2
	moveq	#16,d3
	moveq	#1,d4
	move.w	d5,d6
	lsl.w	#8,d6
	add.w	d6,d6
	lea	gfx_icons,a0
	adda.w	d6,a0
	bsr	blitpic
	; the number: the rates on - and +, the skills' counts
	cmp.w	#10,d5
	bhs.s	.x
	moveq	#0,d0
	move.w	minrate,d0
	tst.w	d5
	beq.s	.n
	move.w	rate,d0
	cmp.w	#1,d5
	beq.s	.n
	lea	skills,a0
	move.w	d5,d6
	subq.w	#2,d6
	add.w	d6,d6
	move.w	(a0,d6.w),d0
.n:
	lea	strbuf,a0
	moveq	#2,d1
	bsr	putnum
	lea	strbuf,a0
	move.w	d5,d0
	mulu	#40,d0
	add.w	#14,d0
	move.w	#PANELY+22,d1
	move.w	#$fff,d2
	moveq	#1,d3
	bsr	drawtext
.x:
	movem.l	(sp)+,d0-d5/a0
	rts

; the status line: OUT, IN %, TIME, and the job of the Clinker under the mouse
status:
	movem.l	d0-d4/a0-a1,-(sp)
	move.w	out,d0			; (only when something changed)
	cmp.w	shownout,d0
	bne.s	.go
	bsr	percent
	cmp.w	shownpct,d0
	bne.s	.go
	move.w	timeleft,d0
	moveq	#30,d1
	bsr	div
	cmp.w	showntime,d0
	bne.s	.go
	move.w	hoverst,d0
	cmp.w	shownhover,d0
	beq	.x
.go:
	move.w	out,shownout
	bsr	percent
	move.w	d0,shownpct
	move.w	timeleft,d0
	moveq	#30,d1
	bsr	div
	move.w	d0,showntime
	move.w	hoverst,shownhover
	moveq	#0,d0
	move.w	#PH,d1
	move.w	#PW,d2
	moveq	#12,d3
	move.w	#$112,d4
	bsr	fillrect
	lea	strbuf,a0
	lea	s_out(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	out,d0
	moveq	#2,d1
	bsr	putnum
	lea	s_in(pc),a1
	bsr	strcpy
	move.w	shownpct,d0
	moveq	#3,d1
	bsr	putnum
	move.b	#'%',(a0)+
	clr.b	(a0)
	lea	s_tleft(pc),a1
	bsr	strcpy
	move.w	showntime,d0		; seconds: minutes and seconds
	moveq	#60,d1
	bsr	div
	move.w	d1,-(sp)
	moveq	#1,d1
	bsr	putnum
	move.b	#':',(a0)+
	moveq	#0,d0
	move.w	(sp)+,d0
	moveq	#2,d1
	bsr	putnum
	lea	strbuf,a0
	moveq	#6,d0
	move.w	#STATY,d1
	move.w	#$9cf,d2
	moveq	#1,d3
	bsr	drawtext
	move.w	hoverst,d0		; the one under the mouse: what it's doing
	bmi.s	.x
	lsl.w	#2,d0
	lea	stnames(pc),a0
	move.l	(a0,d0.w),a0
	move.w	#330,d0
	move.w	#$fc6,d2
	bsr	drawtext
.x:
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; ---- input ------------------------------------------------------------------------------

; the keys, then the mouse's events (a job key pressed just before a click counts for it)
input:
	movem.l	d0-d7/a0-a6,-(sp)
	bra	.keys
.ev:
	bsr	getevent
	bcs	.hold
	cmp.w	#1,d0
	beq.s	.press
	cmp.w	#2,d0
	bne.s	.ev
	clr.w	holdbtn			; a release: - and + stop
	bra.s	.ev
.press:
	cmp.w	#1,d3			; (the left button only)
	bne.s	.ev
	cmp.w	#PH,d2
	bhs.s	.panel
	bsr	assign
	bra.s	.ev
.panel:
	cmp.w	#PANELY,d2
	blo.s	.ev
	moveq	#0,d0
	move.w	d1,d0
	moveq	#40,d1
	bsr	div
	cmp.w	#12,d0
	bhs.s	.ev
	bsr	button
	bra.s	.ev
.keys:
	tst.b	IO_KEYQ_SIZE
	beq	.ev
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#'1',d0
	blo.s	.k2
	cmp.b	#'8',d0
	bhi.s	.k2
	sub.b	#'1'-2,d0		; buttons 2-9
	bsr	button
	bra.s	.keys
.k2:
	lea	keytab(pc),a0
	moveq	#0,d1
.kl:
	move.b	(a0,d1.w),d2
	beq.s	.keys
	cmp.b	d2,d0
	beq.s	.kf
	addq.w	#1,d1
	bra.s	.kl
.kf:
	lsl.w	#2,d1
	lea	keyacts(pc),a0
	move.l	(a0,d1.w),a0
	jsr	(a0)
	bra.s	.keys
.hold:
	move.w	holdbtn,d0		; - or + held: again every 3 frames
	beq.s	.x
	subq.w	#1,holdwait
	bne.s	.x
	move.w	#3,holdwait
	subq.w	#1,d0
	bsr	ratestep
.x:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

k_minus:
	moveq	#0,d0
	bra	ratestep
k_plus:
	moveq	#1,d0
	bra	ratestep
k_pause:
	moveq	#10,d0
	bra	button
k_nuke:
	moveq	#11,d0
	bra	button
k_fast:
	eor.w	#1,fast
	rts
k_esc:
	move.w	#1,giveup
	rts
k_left:
	move.w	#-16,d0
	bra	pan
k_right:
	moveq	#16,d0
	bra	pan

; ---- scrolling ----------------------------------------------------------------------------

; the level's width is lvw: the mask's rows, the layer's map size
setwidth:
	move.l	d0,-(sp)
	bsr	rowtabinit
	move.w	lvw,d0
	lsr.w	#4,d0
	mulu	#14,d0
	move.w	d0,mapn
	clr.w	rendx0
	move.w	#PW,rendx1
	move.l	(sp)+,d0
	rts

; D0 = D0 within 0 .. lvw - 480 (where the camera can be)
clampcam:
	move.l	d1,-(sp)
	tst.w	d0
	bpl.s	.a
	moveq	#0,d0
.a:
	move.w	lvw,d1
	sub.w	#PW,d1
	cmp.w	d1,d0
	ble.s	.b
	move.w	d1,d0
.b:
	move.l	(sp)+,d1
	rts

; pan by D0 pixels (negative: left). The screen slides (a blitter copy), the strip that
; comes into view is drawn from the mask, the layer scrolls, the doors are drawn again
pan:
	movem.l	d0-d4,-(sp)
	add.w	camx,d0
	bsr	clampcam
	move.w	d0,d4
	sub.w	camx,d4			; how far it really goes
	beq	.x
	move.w	d0,camx
	bsr	layerscroll
	move.b	#1,IO_GR_BLIT_MODE	; the part still on the screen, along
	moveq	#0,d0
	IOW	d0,IO_GR_BLIT_Y1
	IOW	d0,IO_GR_BLIT_DY
	move.w	#PH-1,d0
	IOW	d0,IO_GR_BLIT_Y2
	tst.w	d4
	bmi.s	.left
	move.w	d4,d0			; right: D4 .. 479 to 0
	IOW	d0,IO_GR_BLIT_X1
	move.w	#PW-1,d0
	IOW	d0,IO_GR_BLIT_X2
	moveq	#0,d0
	IOW	d0,IO_GR_BLIT_DX
	move.b	#0,IO_GR_BLIT
	move.w	#PW,d0			; the new strip: 480 - D4 .. 479
	sub.w	d4,d0
	move.w	d0,rendx0
	move.w	#PW,rendx1
	bra.s	.draw
.left:
	neg.w	d4			; left: 0 .. 479 - D4 to D4
	moveq	#0,d0
	IOW	d0,IO_GR_BLIT_X1
	move.w	#PW-1,d0
	sub.w	d4,d0
	IOW	d0,IO_GR_BLIT_X2
	IOW	d4,IO_GR_BLIT_DX
	move.b	#0,IO_GR_BLIT
	clr.w	rendx0			; the new strip: 0 .. D4 - 1
	move.w	d4,rendx1
.draw:
	moveq	#0,d0
	move.w	#PH,d1
	bsr	render
	clr.w	rendx0
	move.w	#PW,rendx1
	bsr	drawdoors
.x:
	movem.l	(sp)+,d0-d4
	rts

; the mouse at the playfield's left or right edge pans (4 pixels a frame)
edgepan:
	move.l	d0,-(sp)
	cmp.w	#PH,my
	bhs.s	.x
	moveq	#-4,d0
	cmp.w	#4,mx
	blo.s	.p
	moveq	#4,d0
	cmp.w	#PW-5,mx
	bls.s	.x
.p:
	bsr	pan
.x:
	move.l	(sp)+,d0
	rts

; a panel button D0 (0-11) pressed
button:
	movem.l	d0-d1,-(sp)
	move.w	d0,d1
	moveq	#SFX_CLICK,d0
	bsr	sfxmid
	move.w	d1,d0
	cmp.w	#2,d0
	bhs.s	.sk
	move.w	d0,d1			; - or +: a step now, and again while it's held
	addq.w	#1,d1
	move.w	d1,holdbtn
	move.w	#10,holdwait
	bsr	ratestep
	bra.s	.x
.sk:
	cmp.w	#10,d0
	bhs.s	.pn
	move.w	selskill,d1		; a skill
	subq.w	#2,d0
	move.w	d0,selskill
	move.w	d1,d0
	addq.w	#2,d0
	bsr	drawbutton
	move.w	selskill,d0
	addq.w	#2,d0
	bsr	drawbutton
	bra.s	.x
.pn:
	bne.s	.nk
	eor.w	#1,paused		; pause
	beq.s	.pp
	bsr	mus_hush
.pp:
	bsr	drawbutton
	bra.s	.x
.nk:
	move.w	frame,d1		; nuke: two presses within a second
	sub.w	nukeclick,d1
	cmp.w	#30,d1
	bhs.s	.first
	tst.w	nuke
	bne.s	.x
	move.w	#1,nuke
	moveq	#SFX_NUKE,d0
	bsr	sfxmid
	bra.s	.x
.first:
	move.w	frame,nukeclick
.x:
	movem.l	(sp)+,d0-d1
	rts

; the release rate: D0 = 0 slower, 1 faster (not below the level's own rate)
ratestep:
	movem.l	d0,-(sp)
	tst.w	d0
	bne.s	.up
	move.w	rate,d0
	cmp.w	minrate,d0
	bls.s	.x
	subq.w	#1,rate
	bra.s	.d
.up:
	cmp.w	#99,rate
	bhs.s	.x
	addq.w	#1,rate
.d:
	moveq	#1,d0
	bsr	drawbutton
.x:
	movem.l	(sp)+,d0
	rts

; ---- the Clinkers -----------------------------------------------------------------------

; A5 = the Clinker under the mouse (mx, my), the nearest one across; carry set: none
hover:
	movem.l	d0-d4/a0,-(sp)
	lea	clinks,a0
	sub.l	a5,a5
	move.w	#99,d4			; the best distance so far
	moveq	#NCLINK-1,d3
.l:
	move.w	C_ST(a0),d0
	beq.s	.n
	cmp.w	#ST_SPLAT,d0
	bhs.s	.n
	move.w	mx,d0
	add.w	camx,d0
	sub.w	C_X(a0),d0
	bpl.s	.p
	neg.w	d0
.p:
	cmp.w	#6,d0
	bhi.s	.n
	move.w	my,d1
	sub.w	C_Y(a0),d1
	cmp.w	#-14,d1
	blt.s	.n
	cmp.w	#2,d1
	bgt.s	.n
	cmp.w	d4,d0
	bhs.s	.n
	move.w	d0,d4
	move.l	a0,a5
.n:
	lea	CSIZE(a0),a0
	dbra	d3,.l
	movem.l	(sp)+,d0-d4/a0
	cmp.w	#0,a5
	beq.s	.none
	andi	#$fe,ccr
	rts
.none:
	ori	#1,ccr
	rts

; a click on the playfield: the skill chosen to the Clinker under the mouse
assign:
	bsr	hover
	bcs	.r
	move.w	selskill,d1
	add.w	d1,d1
	lea	skills,a0
	tst.w	(a0,d1.w)
	beq	.r			; none left
	move.w	C_ST(a5),d0
	move.w	selskill,d2
	cmp.w	#SK_CLIMB,d2
	bne.s	.fl
	btst	#0,C_FL+1(a5)
	bne	.r
	bset	#0,C_FL+1(a5)
	bra	.used
.fl:
	cmp.w	#SK_FLOAT,d2
	bne.s	.bo
	btst	#1,C_FL+1(a5)
	bne	.r
	bset	#1,C_FL+1(a5)
	bra	.used
.bo:
	cmp.w	#SK_BOMB,d2
	bne.s	.work
	tst.w	C_BOMB(a5)
	bne	.r
	move.w	#BOMBTIME,C_BOMB(a5)
	bra	.used
.work:
	; the jobs: only on the ground (walking, blocking, or at another job: a blocker given
	; a job stops blocking)
	cmp.w	#ST_WALK,d0
	beq.s	.ok
	cmp.w	#ST_BLOCK,d0
	blo	.r
	cmp.w	#ST_DIG,d0
	bhi	.r
.ok:
	lea	skillstate(pc),a0
	move.b	(a0,d2.w),d1
	ext.w	d1
	cmp.w	d1,d0
	beq	.r			; (already at it)
	move.w	d1,C_ST(a5)
	clr.w	C_ANIM(a5)
	clr.w	C_T(a5)
	move.w	#12,C_N(a5)
.used:
	moveq	#SFX_JOB,d0
	move.w	C_X(a5),d2
	bsr	sfxat
	lea	skills,a0
	move.w	selskill,d1
	add.w	d1,d1
	subq.w	#1,(a0,d1.w)
	move.w	selskill,d0
	addq.w	#2,d0
	bsr	drawbutton
.r:
	rts

; one tick of the game: the clock, the chute, every Clinker
tick:
	movem.l	d0-d7/a0-a6,-(sp)
	tst.w	timeleft
	beq.s	.over
	subq.w	#1,timeleft
	bne.s	.rel
.over:
	move.w	#1,ended		; time's up
	bra	.x
.rel:
	tst.w	nuke
	bne.s	.nk
	move.w	released,d0
	cmp.w	total,d0
	bhs.s	.upd
	subq.w	#1,relwait
	bne.s	.upd
	bsr	spawn
	moveq	#100,d0			; the next one: (100 - rate) / 2 + 6 ticks
	sub.w	rate,d0
	lsr.w	#1,d0
	addq.w	#6,d0
	move.w	d0,relwait
	bra.s	.upd
.nk:
	bsr	nuketick
.upd:
	lea	clinks,a5
	moveq	#NCLINK-1,d7
.l:
	tst.w	C_ST(a5)
	beq.s	.n
	addq.w	#1,C_ANIM(a5)
	bsr	bombtick
	tst.w	C_ST(a5)
	beq.s	.n
	move.w	C_ST(a5),d0
	add.w	d0,d0
	add.w	d0,d0
	lea	sttab(pc),a0
	move.l	(a0,d0.w),a0
	jsr	(a0)
.n:
	lea	CSIZE(a5),a5
	dbra	d7,.l
	; over when they're all out and gone
	tst.w	out
	bne.s	.x
	tst.w	nuke
	bne.s	.end
	move.w	released,d0
	cmp.w	total,d0
	blo.s	.x
.end:
	move.w	#1,ended
.x:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; the nuke: a bomb to one more Clinker each tick; nobody else comes out
nuketick:
	lea	clinks,a0
	moveq	#NCLINK-1,d0
.l:
	move.w	C_ST(a0),d1
	beq.s	.n
	cmp.w	#ST_SPLAT,d1
	bhs.s	.n
	tst.w	C_BOMB(a0)
	bne.s	.n
	move.w	#BOMBTIME,C_BOMB(a0)
	rts
.n:
	lea	CSIZE(a0),a0
	dbra	d0,.l
	rts

; a new Clinker out of the chute, falling
spawn:
	lea	clinks,a0
	moveq	#NCLINK-1,d0
.l:
	tst.w	C_ST(a0)
	beq.s	.got
	lea	CSIZE(a0),a0
	dbra	d0,.l
	rts
.got:
	move.w	#ST_FALL,C_ST(a0)
	move.w	hatchx,C_X(a0)
	move.w	hatchy,d0
	add.w	#24,d0
	move.w	d0,C_Y(a0)
	move.w	#1,C_DIR(a0)
	clr.w	C_ANIM(a0)
	clr.w	C_T(a0)
	clr.w	C_FALL(a0)
	clr.w	C_FL(a0)
	clr.w	C_BOMB(a0)
	addq.w	#1,released
	addq.w	#1,out
	moveq	#SFX_DROP,d0
	move.w	hatchx,d2
	bra	sfxat

; a bomb ticking: at 0 the Clinker goes off
bombtick:
	tst.w	C_BOMB(a5)
	beq.s	.r
	subq.w	#1,C_BOMB(a5)
	bne.s	.r
	move.w	C_ST(a5),d0
	cmp.w	#ST_SPLAT,d0		; (dying anyway: no bang)
	bhs.s	.r
	move.w	#ST_BOOM,C_ST(a5)
	clr.w	C_ANIM(a5)
	moveq	#SFX_BOOM,d0
	move.w	C_X(a5),d2
	bsr	sfxat
	move.w	C_X(a5),d0
	move.w	C_Y(a5),d1
	subq.w	#5,d1
	bsr	blast
.r:
	rts

; a Clinker is gone: D0 = 1 saved, 0 lost
gone:
	clr.w	C_ST(a5)
	clr.w	C_BOMB(a5)
	subq.w	#1,out
	tst.w	d0
	beq.s	.r
	addq.w	#1,saved
.r:
	rts

; dying: D0 = the state (ST_SPLAT, ST_BURN)
die:
	move.w	d0,C_ST(a5)
	clr.w	C_ANIM(a5)
	clr.w	C_BOMB(a5)
	cmp.w	#ST_BURN,d0
	seq	d0
	and.w	#SFX_SIZZLE-SFX_SPLAT,d0
	add.w	#SFX_SPLAT,d0		; (a splat, or lava)
	move.w	C_X(a5),d2
	bra	sfxat

; is anyone blocking at D1, D2 (A5 doesn't count)? Z clear: yes
blocked:
	movem.l	d0/d3/a0,-(sp)
	lea	clinks,a0
	moveq	#NCLINK-1,d3
.l:
	cmp.w	#ST_BLOCK,C_ST(a0)
	bne.s	.n
	cmpa.l	a5,a0
	beq.s	.n
	move.w	C_X(a0),d0
	sub.w	d1,d0
	bpl.s	.p
	neg.w	d0
.p:
	cmp.w	#4,d0
	bhi.s	.n
	move.w	C_Y(a0),d0
	sub.w	d2,d0
	bpl.s	.q
	neg.w	d0
.q:
	cmp.w	#10,d0
	bhi.s	.n
	movem.l	(sp)+,d0/d3/a0		; (MOVEM keeps the flags)
	andi	#$fb,ccr		; Z clear: someone's there
	rts
.n:
	lea	CSIZE(a0),a0
	dbra	d3,.l
	movem.l	(sp)+,d0/d3/a0
	ori	#4,ccr			; Z set: nobody
	rts

; the doorstep and the lava, after a move: carry set if the Clinker's state changed
hazards:
	move.w	C_X(a5),d1
	move.w	C_Y(a5),d2
	sub.w	exitx,d1		; the exit: within 3 across, 0-4 down from the doorstep
	bpl.s	.a
	neg.w	d1
.a:
	cmp.w	#3,d1
	bhi.s	.lava
	move.w	C_Y(a5),d1
	sub.w	exity,d1
	bmi.s	.lava
	cmp.w	#4,d1
	bhi.s	.lava
	move.w	#ST_EXIT,C_ST(a5)
	clr.w	C_ANIM(a5)
	clr.w	C_BOMB(a5)
	moveq	#SFX_SAVED,d0
	move.w	C_X(a5),d2
	bsr	sfxat
	ori	#1,ccr
	rts
.lava:
	move.w	C_X(a5),d1
	move.w	C_Y(a5),d2
	bsr	islava
	bne.s	.burn
	addq.w	#1,d2
	bsr	islava
	bne.s	.burn
	andi	#$fe,ccr
	rts
.burn:
	moveq	#ST_BURN,d0
	bsr	die
	ori	#1,ccr
	rts

; ---- what each state does, each tick (A5 = the Clinker) -----------------------------------

sttab:
	dc.l	nothing,s_walk,s_fall,s_climb,s_float,s_block,s_build,s_shrug
	dc.l	s_bash,s_mine,s_dig,s_splat,s_burn,s_exit,s_boom

nothing:
	rts

; walking: a pixel a tick; up steps of up to 6, down steps of up to 3; a higher wall
; turns it round (or it climbs); no ground: it falls
s_walk:
	move.w	C_X(a5),d1
	add.w	C_DIR(a5),d1		; the next pixel across
	move.w	C_Y(a5),d2
	bsr	blocked
	bne.s	.turn
	bsr	solid
	beq.s	.flat
	moveq	#1,d3			; up a step?
.up:
	subq.w	#1,d2
	bsr	solid
	beq.s	.step
	addq.w	#1,d3
	cmp.w	#6,d3
	bls.s	.up
	cmp.w	lvw,d1			; (the level's edges can't be climbed)
	bhs.s	.turn
	btst	#0,C_FL+1(a5)		; a wall
	beq.s	.turn
	move.w	#ST_CLIMB,C_ST(a5)
	clr.w	C_T(a5)
	rts
.turn:
	neg.w	C_DIR(a5)
	rts
.step:
	move.w	d1,C_X(a5)
	move.w	d2,C_Y(a5)
	bra	hazards
.flat:
	move.w	d1,C_X(a5)
	addq.w	#1,d2			; the ground under it?
	bsr	solid
	bne.s	.ok
	moveq	#2,d3			; down a step (up to 3)?
.dn:
	addq.w	#1,d2
	bsr	solid
	bne.s	.down
	dbra	d3,.dn
	move.w	#ST_FALL,C_ST(a5)	; no: it falls
	clr.w	C_FALL(a5)
	bra	hazards
.down:
	subq.w	#1,d2
	move.w	d2,C_Y(a5)
.ok:
	bra	hazards

; falling: 3 pixels a tick; a floater opens its canopy; landing after too far a fall
; is fatal; out of the bottom, gone
s_fall:
	moveq	#2,d3
.l:
	move.w	C_X(a5),d1
	move.w	C_Y(a5),d2
	addq.w	#1,d2
	bsr	solid
	bne.s	.land
	move.w	d2,C_Y(a5)
	addq.w	#1,C_FALL(a5)
	cmp.w	#PH-1,d2
	bhs.s	.out
	bsr	hazards
	bcs.s	.r
	dbra	d3,.l
	btst	#1,C_FL+1(a5)
	beq.s	.r
	cmp.w	#16,C_FALL(a5)
	blo.s	.r
	move.w	#ST_FLOAT,C_ST(a5)
.r:
	rts
.land:
	cmp.w	#FALLDEATH,C_FALL(a5)
	bhi.s	.splat
	move.w	#ST_WALK,C_ST(a5)
	rts
.splat:
	moveq	#ST_SPLAT,d0
	bra	die
.out:
	moveq	#0,d0
	bra	gone

; floating down a pixel a tick
s_float:
	move.w	C_X(a5),d1
	move.w	C_Y(a5),d2
	addq.w	#1,d2
	bsr	solid
	bne.s	.land
	move.w	d2,C_Y(a5)
	cmp.w	#PH-1,d2
	bhs.s	.out
	bra	hazards
.land:
	move.w	#ST_WALK,C_ST(a5)
	rts
.out:
	moveq	#0,d0
	bra	gone

; climbing the wall ahead: a pixel every other tick; at the top it steps over; a ceiling
; drops it off, facing the other way
s_climb:
	move.w	C_ANIM(a5),d0
	btst	#0,d0
	bne.s	.r
	move.w	C_X(a5),d1
	move.w	C_Y(a5),d2
	sub.w	#12,d2			; a ceiling over its head?
	bsr	solid
	bne.s	.off
	move.w	C_Y(a5),d2
	subq.w	#1,d2
	move.w	d2,C_Y(a5)
	add.w	C_DIR(a5),d1		; still a wall at its feet?
	bsr	solid
	bne.s	.r
	move.w	d1,C_X(a5)		; the top: over it
	move.w	#ST_WALK,C_ST(a5)
.r:
	rts
.off:
	neg.w	C_DIR(a5)
	move.w	#ST_FALL,C_ST(a5)
	clr.w	C_FALL(a5)
	rts

; blocking: nothing to do unless the ground goes
s_block:
	move.w	C_X(a5),d1
	move.w	C_Y(a5),d2
	addq.w	#1,d2
	bsr	solid
	bne.s	.r
	move.w	#ST_FALL,C_ST(a5)
	clr.w	C_FALL(a5)
.r:
	rts

; building: a brick every 16 ticks, then up and along; 12 bricks, then a shrug
s_build:
	addq.w	#1,C_T(a5)
	cmp.w	#16,C_T(a5)
	blo	.r
	clr.w	C_T(a5)
	move.w	C_X(a5),d1		; something in the way at head height?
	move.w	C_DIR(a5),d0
	lsl.w	#2,d0
	add.w	d0,d1
	move.w	C_Y(a5),d2
	sub.w	#6,d2
	bsr	solid
	bne.s	.stop
	move.w	C_X(a5),d0		; the brick: 8 wide at its feet, ahead
	move.w	C_DIR(a5),d1
	bmi.s	.l
	addq.w	#1,d0
	bra.s	.b
.l:
	subq.w	#8,d0
.b:
	move.w	C_Y(a5),d1
	subq.w	#1,d1
	bsr	brick
	moveq	#SFX_BRICK,d0
	move.w	C_X(a5),d2
	bsr	sfxat
	move.w	C_DIR(a5),d0		; up onto it
	lsl.w	#2,d0
	add.w	d0,C_X(a5)
	subq.w	#2,C_Y(a5)
	subq.w	#1,C_N(a5)
	bne.s	.r
	move.w	#ST_SHRUG,C_ST(a5)
	clr.w	C_T(a5)
	moveq	#SFX_SHRUG,d0
	move.w	C_X(a5),d2
	bra	sfxat
.stop:
	neg.w	C_DIR(a5)
	move.w	#ST_WALK,C_ST(a5)
.r:
	rts

s_shrug:
	addq.w	#1,C_T(a5)
	cmp.w	#16,C_T(a5)
	blo.s	.r
	move.w	#ST_WALK,C_ST(a5)
.r:
	rts

; bashing: a slice 6 wide and 10 high ahead every 4 ticks, then 2 along; it stops when
; there's nothing more to bash (or steel)
s_bash:
	bsr	ground
	bne	.r
	addq.w	#1,C_T(a5)
	cmp.w	#4,C_T(a5)
	blo	.r
	clr.w	C_T(a5)
	move.w	C_X(a5),d0		; the slice: x + dir .. x + 6 dir
	move.w	d0,d2
	move.w	C_DIR(a5),d3
	add.w	d3,d0
	muls	#6,d3
	add.w	d3,d2
	cmp.w	d0,d2
	bge.s	.o
	exg	d0,d2
.o:
	move.w	C_Y(a5),d1
	move.w	d1,d3
	sub.w	#9,d1
	bsr	dig
	bcs.s	.stop
	move.w	C_DIR(a5),d0
	add.w	d0,d0
	add.w	d0,C_X(a5)
	; more ahead? (x + dir .. x + 14 dir)
	moveq	#1,d3
.m:
	move.w	C_DIR(a5),d0
	muls	d3,d0
	move.w	C_X(a5),d1
	add.w	d0,d1
	move.w	C_Y(a5),d2
	subq.w	#4,d2
	bsr	solid
	bne.s	.r
	addq.w	#1,d3
	cmp.w	#14,d3
	bls.s	.m
.stop:
	move.w	#ST_WALK,C_ST(a5)
.r:
	rts

; Z clear if there's ground under the Clinker; if not, it falls (Z set)
ground:
	move.w	C_X(a5),d1
	move.w	C_Y(a5),d2
	addq.w	#1,d2
	bsr	solid
	beq.s	.fall
	moveq	#0,d0			; Z set... the callers want "Z clear = no ground"
	ori	#4,ccr
	rts
.fall:
	move.w	#ST_FALL,C_ST(a5)
	clr.w	C_FALL(a5)
	andi	#$fb,ccr		; Z clear: it fell
	rts

; mining: down and along at a slant, a cut every 8 ticks
s_mine:
	bsr	ground
	bne	.r
	addq.w	#1,C_T(a5)
	cmp.w	#8,C_T(a5)
	blo.s	.r
	clr.w	C_T(a5)
	move.w	C_X(a5),d0		; x - dir .. x + 6 dir, rows y - 9 .. y + 2
	move.w	d0,d2
	sub.w	C_DIR(a5),d0
	move.w	C_DIR(a5),d3
	muls	#6,d3
	add.w	d3,d2
	cmp.w	d0,d2
	bge.s	.o
	exg	d0,d2
.o:
	move.w	C_Y(a5),d1
	move.w	d1,d3
	sub.w	#9,d1
	addq.w	#2,d3
	bsr	dig
	bcs.s	.stop
	move.w	C_DIR(a5),d0
	add.w	d0,d0
	add.w	d0,C_X(a5)
	addq.w	#2,C_Y(a5)
	move.w	C_Y(a5),d0
	cmp.w	#PH-1,d0
	bhs.s	.out
	rts
.stop:
	neg.w	C_DIR(a5)
	move.w	#ST_WALK,C_ST(a5)
.r:
	rts
.out:
	moveq	#0,d0
	bra	gone

; digging: 2 rows 9 wide under it every 6 ticks; nothing to dig: it falls
s_dig:
	addq.w	#1,C_T(a5)
	cmp.w	#6,C_T(a5)
	blo.s	.r
	clr.w	C_T(a5)
	move.w	C_X(a5),d0
	move.w	d0,d2
	subq.w	#4,d0
	addq.w	#4,d2
	move.w	C_Y(a5),d1
	addq.w	#1,d1
	move.w	d1,d3
	addq.w	#1,d3
	bsr	dig
	bcs.s	.stop
	tst.w	d4
	beq.s	.fall
	addq.w	#2,C_Y(a5)
	cmp.w	#PH-1,C_Y(a5)
	bhs.s	.out
	bra	hazards
.stop:
	move.w	#ST_WALK,C_ST(a5)
.r:
	rts
.fall:
	move.w	#ST_FALL,C_ST(a5)
	clr.w	C_FALL(a5)
	rts
.out:
	moveq	#0,d0
	bra	gone

; dying and leaving: a few frames, then gone
s_splat:
s_burn:
s_boom:
	cmp.w	#16,C_ANIM(a5)
	blo.s	.r
	moveq	#0,d0
	bra	gone
.r:
	rts
s_exit:
	cmp.w	#16,C_ANIM(a5)
	blo.s	.r
	moveq	#1,d0
	bra	gone
.r:
	rts

; ---- sound -------------------------------------------------------------------------------

; effect D0 from x = D2 in the level: panned to where it is on the screen (keeps D0-D7)
sfxat:
	movem.l	d1-d2,-(sp)
	sub.w	camx,d2
	sub.w	#PW/2,d2		; -240 (the left edge) .. 240 (the right)
	cmp.w	#-255,d2
	bge.s	.l
	move.w	#-255,d2
.l:
	cmp.w	#255,d2
	ble.s	.r
	move.w	#255,d2
.r:
	asl.w	#7,d2
	move.w	d2,d1
	bsr	sfx_play
	movem.l	(sp)+,d1-d2
	rts

; effect D0 in the middle (keeps D0-D7)
sfxmid:
	move.l	d1,-(sp)
	moveq	#0,d1
	bsr	sfx_play
	move.l	(sp)+,d1
	rts

	include	"../audio/snddrv68.i"

; ---- showing it --------------------------------------------------------------------------

; the frame: every Clinker's sprite and countdown, the torches, the lava, the cursor and
; the status line
show:
	movem.l	d0-d7/a0-a6,-(sp)
	moveq	#1,d0
	bsr	torches
	move.w	frame,d0
	and.w	#7,d0
	bne.s	.c
	bsr	lavaanim
	bsr	drawdoors
.c:
	lea	clinks,a5
	moveq	#SL_CLINK,d6
	moveq	#SL_DIGIT,d7		; the next countdown slot
.l:
	move.w	d6,d0
	sub.l	a0,a0
	move.w	C_ST(a5),d1
	beq.s	.set
	bsr	picture			; A0 = its picture
	move.w	C_X(a5),d1
	subq.w	#8,d1
	sub.w	camx,d1
	move.w	C_Y(a5),d2
	sub.w	#15,d2
	moveq	#16,d3
.set:
	bsr	setspr
	tst.w	C_BOMB(a5)		; a countdown over its head
	beq.s	.n
	cmp.w	#SL_DIGIT+NDIGITS,d7
	bhs.s	.n
	move.w	C_BOMB(a5),d0
	moveq	#30,d1
	bsr	div
	cmp.w	#4,d0
	bls.s	.dg
	moveq	#4,d0
.dg:
	lsl.w	#7,d0
	lea	gfx_digits,a0
	adda.w	d0,a0
	move.w	d7,d0
	move.w	C_X(a5),d1
	subq.w	#4,d1
	sub.w	camx,d1
	move.w	C_Y(a5),d2
	sub.w	#22,d2
	moveq	#8,d3
	bsr	setspr
	addq.w	#1,d7
.n:
	lea	CSIZE(a5),a5
	addq.w	#1,d6
	cmp.w	#SL_CLINK+NCLINK,d6
	blo.s	.l
.hd:
	cmp.w	#SL_DIGIT+NDIGITS,d7	; the countdown slots not used: hidden
	bhs.s	.cur
	move.w	d7,d0
	sub.l	a0,a0
	bsr	setspr
	addq.w	#1,d7
	bra.s	.hd
	; the arrows: more of the level to the left, to the right (blinking)
	move.w	frame,d4
	and.w	#8,d4
	lsl.w	#7,d4			; (bright or dim: 1024 bytes on)
	sub.l	a0,a0
	tst.w	camx
	beq.s	.al
	lea	gfx_arrows,a0
	adda.w	d4,a0
.al:
	moveq	#SL_ARROW,d0
	moveq	#2,d1
	move.w	#PH/2-8,d2
	moveq	#16,d3
	bsr	setspr
	sub.l	a0,a0
	move.w	lvw,d0
	sub.w	#PW,d0
	cmp.w	camx,d0
	beq.s	.ar
	lea	gfx_arrows+512,a0
	adda.w	d4,a0
.ar:
	moveq	#SL_ARROW+1,d0
	move.w	#PW-18,d1
	bsr	setspr
.cur:
	; the cursor: the box over a Clinker, the cross over the playfield, else the arrow
	move.w	#-1,hoverst
	moveq	#0,d0
	cmp.w	#PH,my
	bhs.s	.cs
	moveq	#1,d0
	bsr	hover
	bcs.s	.cs
	move.w	C_ST(a5),hoverst
	moveq	#2,d0
.cs:
	bsr	setcursor
	bsr	status
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; A0 = the picture of the Clinker at A5: its state's pictures, one every 4 ticks
picture:
	movem.l	d0-d2,-(sp)
	move.w	C_ST(a5),d0
	lsl.w	#2,d0
	lea	pictab(pc),a0
	move.w	(a0,d0.w),d1		; the first picture
	move.w	2(a0,d0.w),d2		; how many (bit 15: the same both ways)
	bmi.s	.nd
	tst.w	C_DIR(a5)
	bpl.s	.f
	add.w	#NDIRFRAMES,d1
	bra.s	.f
.nd:
	and.w	#$7fff,d2
.f:
	move.w	C_ANIM(a5),d0
	lsr.w	#2,d0
	cmp.w	#ST_SPLAT,C_ST(a5)	; (the dying ones stop on their last picture)
	blo.s	.loop
	cmp.w	d2,d0
	blo.s	.ok
	move.w	d2,d0
	subq.w	#1,d0
	bra.s	.ok
.loop:
	subq.w	#1,d2
	and.w	d2,d0
.ok:
	add.w	d0,d1
	lsl.w	#8,d1
	moveq	#0,d0
	move.w	d1,d0
	add.l	d0,d0
	lea	gfx_spr,a0
	adda.l	d0,a0
	movem.l	(sp)+,d0-d2
	rts

; each state's pictures: the first, how many (+$8000: the same either way)
pictab:
	dc.w	0,1
	dc.w	F_WALK,4
	dc.w	F_FALL,2
	dc.w	F_CLIMB,4
	dc.w	F_FLOAT,2
	dc.w	F_BLOCK,2+$8000
	dc.w	F_BUILD,4
	dc.w	F_SHRUG,2
	dc.w	F_BASH,4
	dc.w	F_MINE,4
	dc.w	F_DIG,2+$8000
	dc.w	F_SPLAT,4+$8000
	dc.w	F_BURN,4+$8000
	dc.w	F_EXIT,4+$8000
	dc.w	F_BOOM,4+$8000

; ---- small things --------------------------------------------------------------------------

; copy the string at A1 to A0 (with a 0 after it); A0 moves past it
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

; D0 = the little endian word at A0; A0 moves past it
ldle:
	move.b	1(a0),d0
	lsl.w	#8,d0
	move.b	(a0),d0
	addq.l	#2,a0
	rts

; D0.W at A0, little endian
stle16:
	move.b	d0,(a0)
	ror.w	#8,d0
	move.b	d0,1(a0)
	ror.w	#8,d0
	rts

; D0.L at A0, little endian (4 bytes). Keeps D0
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

; ---- tables -----------------------------------------------------------------------------

pow10:		dc.l	100000,10000,1000,100,10,1
; the half widths of a circle of radius 10, row -10 to 10
circle:		dc.b	0,4,6,7,8,8,9,9,10,10,10,10,10,9,9,8,8,7,6,4,0
; the texture of each solid material (the mask AND 7): slag, steel, brick
textab:		dc.b	0,0,1,0,2,0,0,0
; the state each job puts a Clinker in
skillstate:	dc.b	0,0,0,ST_BLOCK,ST_BUILD,ST_BASH,ST_MINE,ST_DIG
; the keys: - + P N F Escape
keytab:		dc.b	"-+=PNF",27,8,11,"T",0
	even
keyacts:	dc.l	k_minus,k_plus,k_plus,k_pause,k_nuke,k_fast,k_esc,k_left,k_right,snd_cycle
stnames:	dc.l	s_none,s_walker,s_faller,s_climber,s_floater,s_blocker,s_builder
		dc.l	s_builder,s_basher,s_miner,s_digger,s_none,s_none,s_none,s_bomber

s_none:		dc.b	0
s_walker:	dc.b	"WALKER",0
s_faller:	dc.b	"FALLER",0
s_climber:	dc.b	"CLIMBER",0
s_floater:	dc.b	"FLOATER",0
s_blocker:	dc.b	"BLOCKER",0
s_builder:	dc.b	"BUILDER",0
s_basher:	dc.b	"BASHER",0
s_miner:	dc.b	"MINER",0
s_digger:	dc.b	"DIGGER",0
s_bomber:	dc.b	"BOMBER",0
s_nomouse:	dc.b	"NO MOUSE SUPPORT IN ROM",0
s_title:	dc.b	"FOUNDRY FALL",0
s_sub:		dc.b	"GET THE CLINKERS OUT OF THE FOUNDRY",0
s_help1:	dc.b	"CHOOSE A JOB ON THE PANEL, THEN CLICK A CLINKER",0
s_help2:	dc.b	"KEYS: 1-8 JOBS  - + RELEASE RATE  P PAUSE",0
s_help3:	dc.b	"F FAST  N N NUKE  ARROWS PAN  T SOUND  ESC GIVE UP",0
s_start:	dc.b	"CLICK OR PRESS SPACE TO START",0
s_keys:		dc.b	"Q TO QUIT",0
s_startat:	dc.b	"LEVEL ",0
s_arrows:	dc.b	"TYPE ITS NUMBER, OR LEFT AND RIGHT ARROWS",0
s_level:	dc.b	"LEVEL ",0
s_clinkers:	dc.b	"CLINKERS ",0
s_rescue:	dc.b	"   RESCUE ",0
s_rate:		dc.b	"RELEASE RATE ",0
s_time:		dc.b	"   TIME ",0
s_min:		dc.b	" MINUTES",0
s_click:	dc.b	"CLICK TO GO ON",0
s_done:		dc.b	"WELL DONE!",0
s_short:	dc.b	"NOT ENOUGH...",0
s_rescued:	dc.b	"RESCUED ",0
s_needed:	dc.b	"%   NEEDED ",0
s_next:		dc.b	"CLICK FOR THE NEXT LEVEL",0
s_again:	dc.b	"CLICK TO TRY AGAIN",0
s_win1:		dc.b	"THE FOUNDRY IS SAFE!",0
s_win2:		dc.b	"EVERY LEVEL DONE. WHAT A CREW.",0
s_out:		dc.b	"OUT ",0
s_in:		dc.b	"   IN ",0
s_tleft:	dc.b	"   TIME ",0
	even

; ---- variables
oldsp:		dc.l	0
lvptr:		dc.l	0		; this level's data
lastslot:	dc.l	0		; our last sprite (its +8: the cursor's)
rowtab:		ds.l	PH		; the mask's rows
clinks:		ds.b	NCLINK*CSIZE
ring:		ds.b	RINGN*8
dmat:		ds.b	16		; the DMA parameter block
layerd:		ds.b	24		; the tile layer's parameter block
skills:		ds.w	8		; the jobs left
rhead:		dc.w	0
rtail:		dc.w	0
mx:		dc.w	0
my:		dc.w	0
lastticks:	dc.w	0
frame:		dc.w	0
level:		dc.w	0
total:		dc.w	0
need:		dc.w	0		; the percentage to rescue
rate:		dc.w	0		; the release rate, 1-99
minrate:	dc.w	0
timeleft:	dc.w	0		; ticks
hatchx:		dc.w	0
hatchy:		dc.w	0
exitx:		dc.w	0
exity:		dc.w	0
released:	dc.w	0
out:		dc.w	0
saved:		dc.w	0
relwait:	dc.w	0		; ticks to the next one out
paused:		dc.w	0
fast:		dc.w	0
nuke:		dc.w	0
nukeclick:	dc.w	0
ended:		dc.w	0
giveup:		dc.w	0
selskill:	dc.w	0
holdbtn:	dc.w	0		; 1: - held, 2: + held
holdwait:	dc.w	0
cursorshape:	dc.w	0
lvw:		dc.w	0		; the level's width
camx:		dc.w	0		; the screen's left edge, in the level
mapn:		dc.w	0		; the layer's map: its size (tiles)
rendx0:		dc.w	0		; render: the screen columns it draws
rendx1:		dc.w	0
rgood:		dc.w	0		; result: nonzero if enough were rescued
torchgap:	dc.w	0
typed:		dc.w	0		; the title: the level number being typed,
digtime:	dc.w	0		; and when its last digit was
indoors:	dc.w	0		; nonzero: in a level (the doors are drawn)		; the torches: this far each side of exitx
hoverst:	dc.w	0		; the state of the Clinker under the mouse (-1: none)
shownout:	dc.w	0		; what the status line shows
shownpct:	dc.w	0
showntime:	dc.w	0
shownhover:	dc.w	0
oldmode:	dc.b	0
	even
strbuf:		ds.b	80

; ---- the graphics and the levels: foundrygfx.bin, at $30000 ----------------------------------
	include	"foundrygfx.i"		; (where things are in it)
	include	"foundrysnd.i"
	even
digsnd:		dc.w	0		; the frame of the last digging sound
	org	$30000
	incbin	"foundrygfx.bin"

	org	$88000			; the sounds (foundrysnd.py)
	incbin	"foundrysnd.bin"
