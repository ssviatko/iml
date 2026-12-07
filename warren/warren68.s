; IRON WARREN for the 68000 (docs/warren.md). warren816.a is the same game for the 65816,
; routine for routine: a change to one goes into the other.
;
; Load at $20000 and run with G 20000:
;     ./bload -a 20000h warren/warren68.bin
;
; The screen is video mode 6 (480 x 272, a 16 bit word a pixel, $0RGB, low byte first),
; and the game uses the blitter and the sprites (docs/advanced-graphics.md). The maze is
; drawn in the video memory once; as the view follows the tank, the blitter moves what's
; on the screen and only the strip of maze that comes into view is drawn. Everything that
; moves (the tank, shells, drones, explosions) is a hardware sprite, so nothing has to be
; erased. The game runs at 30 frames a second, timed by the clock.
;
; The sprite hardware and the blitter take their numbers low byte first, so the 68000
; swaps the bytes of every word it gives them (ror.w #8).

VID		equ	$180000		; the video memory
ROW		equ	960		; bytes a row (480 pixels)
VIEWH		equ	256		; the playfield's height; the status bar is below it
SPRTAB		equ	$30000		; the sprite table: a count, a pad byte, the sprites
SPRSIZE		equ	18		; a sprite: 14 bytes, then where its picture is
KEYCOLOR	equ	$0f0f		; the see-through color in the sprite pictures, and
					; the video memory over the tile layer

; the sprite slots
SL_TANK		equ	0
SL_SHELL	equ	1		; 1-4
SL_DRONE	equ	5		; 5-20
SL_EFFECT	equ	21		; 21-36
NSLOTS		equ	37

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
IO_VIDBUSY	equ	$1bfc22		; $80 while the console draws a frame
IO_VIDCONSOLE	equ	$1bfc23		; $80: the console draws the screen (sets IO_VIDBUSY)
IO_TICKS	equ	$1bfc24		; 2 bytes: 60 a second
IO_DMA		equ	$1bfc2e
IO_GR_LAYER	equ	$1bfc84		; 4 bytes: the tile layer's parameter block
IO_GR_BLIT_SRC	equ	$1bfc88		; 3 bytes
IO_GR_BLIT_STRIDE equ	$1bfc8b		; 2 bytes
IO_GR_BLIT_COLOR equ	$1bfc8d		; 2 bytes
IO_GR_CHAR	equ	$1bfc8f
IO_GR_CHAR_SCALE equ	$1bfc9a
IO_GR_CHAR_BG	equ	$1bfc9b		; 2 bytes
IO_DMA_TABLE	equ	$1bfc9d		; 3 bytes
IO_GR_BLIT	equ	$1bfc70
IO_GR_BLIT_MODE	equ	$1bfc71
IO_GR_BLIT_X1	equ	$1bfc72		; then Y1, X2, Y2, DX, DY: words, low byte first
IO_GR_BLIT_Y1	equ	$1bfc74
IO_GR_BLIT_X2	equ	$1bfc76
IO_GR_BLIT_Y2	equ	$1bfc78
IO_GR_BLIT_DX	equ	$1bfc7a
IO_GR_BLIT_DY	equ	$1bfc7c
IO_GR_SPRITES_ON equ	$1bfc7e
IO_GR_SPRITE_TABLE equ	$1bfc80

; the tiles (warrengen.py draws them in this order)
T_FLOOR		equ	0
T_FLOOR2	equ	1
T_WALL		equ	2
T_CRATE		equ	3
T_CRATE2	equ	4		; a crate that has been hit once
T_RUBBLE	equ	5		; floor: a crate or a hive was here
T_HIVE		equ	6		; 6-9: the hive's four quarters, 10-13 the same lit up

; the sprites
S_TANK		equ	0		; 0-7: the tank facing up, then clockwise
S_DRONE		equ	8		; 8-11: a drone, turning
S_EXPL		equ	12		; 12-17: an explosion
S_SHELL		equ	18		; (an 8 x 8 picture of its own: gfx_shell)

; the states of play
ST_PLAY		equ	0
ST_DYING	equ	1		; the tank has blown up
ST_DONE		equ	2		; every hive is gone
ST_OVER		equ	3		; no tanks left

; every table entry (shells, drones, hives, effects) is 16 bytes; +0 is 0 when it's free
R_ACT		equ	0
R_X		equ	2		; (a hive: its cell's column)
R_Y		equ	4		; (a hive: its cell's row)
SH_DX		equ	6		; a shell: its step each frame
SH_DY		equ	8
SH_LIFE		equ	10		; frames left
DR_TX		equ	6		; a drone: where it is heading
DR_TY		equ	8
DR_ACC		equ	10		; twentieths of a pixel it has saved up
HV_HP		equ	6		; a hive: the hits it can still take
HV_TIMER	equ	8		; frames until it lets the next drone out
EF_T		equ	6		; an effect: its age in frames (it shows from 0)
EF_F0		equ	8		; its first sprite
EF_N		equ	10		; its number of pictures (3 frames each)

NSHELLS		equ	4
NDRONES		equ	16
NHIVES		equ	10
NEFFECTS	equ	16
CELLS		equ	21		; the maze is 21 x 21 cells: 64 x 64 tiles
HIVEHP		equ	6

; a word D (a data register) to a soft switch, low byte first, a byte at a time (some
; of them are at odd addresses)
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
	move.b	#0,IO_KEYQ_CLEAR
	bsr	sprinit
	bsr	layerinit
	bsr	snd_init
	bsr	ticks
	move.w	d0,lastticks
.title:
	bsr	title
	tst.w	d0
	bne	.quit
	bsr	newgame
.level:
	bsr	newlevel
.frame:
	bsr	waitframe
	bsr	mus_tick
	bsr	keys
	tst.w	quitreq
	bne	.title
	bsr	update
	bsr	render
	tst.w	gonext
	bne	.next
	tst.w	goover
	beq	.frame
	bra	.title
.next:
	addq.w	#1,level
	bra	.level
.quit:
	bsr	snd_quit
	move.b	#0,IO_GR_SPRITES_ON
	clr.b	IO_GR_LAYER		; (no tile layer)
	clr.b	IO_GR_LAYER+1
	clr.b	IO_GR_LAYER+2
	move.b	oldmode,IO_VIDMODE
	move.b	#' ',IO_CON_CHAROUT
	move.b	#0,IO_CON_CLS
	clr.b	IO_CON_CURSORH
	clr.b	IO_CON_CURSORV
	move.b	#0,IO_KEYQ_CLEAR
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; ---- timing and random numbers -----------------------------------------------------

; D0.W = IO_TICKS (read high, low, high: if the high byte changed meanwhile, again)
ticks:
	move.l	d1,-(sp)
.r:
	moveq	#0,d1
	move.b	IO_TICKS+1,d1
	moveq	#0,d0
	move.b	IO_TICKS,d0
	cmp.b	IO_TICKS+1,d1
	bne	.r
	lsl.w	#8,d1
	or.w	d1,d0
	move.l	(sp)+,d1
	rts

; wait for the next frame: 2 ticks (IO_TICKS, 60 a second) after the last one: 30 frames a
; second. More than 6 ticks late, and the game doesn't try to catch up
waitframe:
	movem.l	d0-d1,-(sp)
.w:
	bsr	ticks
	move.w	d0,d1
	sub.w	lastticks,d1		; (the counter wraps: so does this)
	cmp.w	#2,d1
	blo	.w
	cmp.w	#6,d1
	bhi	.late
	addq.w	#2,lastticks
	bra	.ok
.late:
	move.w	d0,lastticks
.ok:
	movem.l	(sp)+,d0-d1
	rts

; wait for the console to finish drawing a frame (IO_VIDBUSY $80, then $00), so the
; screen can be changed before it looks again: no half done changes show. With no console
; that draws the screen (IO_VIDCONSOLE $00: tconsole) it doesn't wait at all. It waits at
; most 2 ticks in all, so a console that's slower than the game (nconsole sending a lot to
; a slow terminal) doesn't slow it down
vsync:
	movem.l	d0-d2,-(sp)
	tst.b	IO_VIDCONSOLE
	bpl	.x
	bsr	ticks
	move.w	d0,d2			; D2 = when it started
.p1:
	tst.b	IO_VIDBUSY
	bmi	.p2
	bsr	ticks
	sub.w	d2,d0
	cmp.w	#2,d0
	blo	.p1
	bra	.x
.p2:
	tst.b	IO_VIDBUSY
	bpl	.x
	bsr	ticks
	sub.w	d2,d0
	cmp.w	#2,d0
	blo	.p2
.x:
	movem.l	(sp)+,d0-d2
	rts

; fill D0.L bytes at A0 with the byte D1 (DMA)
dmafill:
	movem.l	d2/a1,-(sp)
	lea	dmat,a1
	move.b	#2,(a1)			; (fill with a byte)
	move.l	a0,d2
	bsr	.le
	move.l	d2,6(a1)
	move.l	d0,d2
	bsr	.le
	move.l	d2,10(a1)
	move.b	d1,14(a1)
	move.l	a1,d2			; IO_DMA_TABLE = the block
	move.b	d2,IO_DMA_TABLE
	lsr.l	#8,d2
	move.b	d2,IO_DMA_TABLE+1
	lsr.l	#8,d2
	move.b	d2,IO_DMA_TABLE+2
	move.b	#0,IO_DMA
	movem.l	(sp)+,d2/a1
	rts
.le:					; D2.L with its bytes the other way round
	ror.w	#8,d2
	swap	d2
	ror.w	#8,d2
	rts

; D0.W = a random byte
randb:
	move.b	d0,IO_RANDBYTE
	moveq	#0,d0
	move.b	IO_RANDBYTE,d0
	rts

; D0.W = a random number from 0 to D1.W-1 (D1 = 1-256)
randn:
	movem.l	d1-d2,-(sp)
	move.w	d1,d2
	subq.w	#1,d2
	move.w	d2,d0			; the mask: n-1 with every bit below its top bit set
	lsr.w	#1,d0
	or.w	d0,d2
	move.w	d2,d0
	lsr.w	#2,d0
	or.w	d0,d2
	move.w	d2,d0
	lsr.w	#4,d0
	or.w	d0,d2
.r:
	bsr	randb
	and.w	d2,d0
	cmp.w	d1,d0
	bhs	.r
	movem.l	(sp)+,d1-d2
	rts

; ---- the title screen ---------------------------------------------------------------

; D0.W = 0 to play, 1 to quit
title:
	movem.l	d1-d7/a0-a6,-(sp)
	move.l	score,d0
	cmp.l	hiscore,d0
	bls	.nohi
	move.l	d0,hiscore
.nohi:
	move.b	#0,IO_KEYQ_CLEAR
	clr.w	tblink
	clr.b	layerd			; (no tile layer on the title screen)
	bsr	vsync
	bsr	hideall
	bsr	drawtitle
	moveq	#MUS_TITLE,d0
	bsr	mus_start
.loop:
	bsr	titleanim
	bsr	waitframe
	bsr	mus_tick
	addq.w	#1,tblink
	tst.b	IO_KEYQ_SIZE
	beq	.loop
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	#0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#' ',d0
	beq	.play
	cmp.b	#'T',d0
	bne	.nt
	bsr	snd_cycle		; T: the sound (all, effects only, none)
	bra	.loop
.nt:
	cmp.b	#'Q',d0
	beq	.quit
	cmp.b	#$1b,d0
	bne	.loop
.quit:
	moveq	#1,d0
	bra	.out
.play:
	moveq	#0,d0
.out:
	bsr	hideall
	movem.l	(sp)+,d1-d7/a0-a6
	rts

drawtitle:
	movem.l	d0-d7/a0-a6,-(sp)
	moveq	#0,d6			; the background: 16 bands, dark blue to dark red
	lea	bands,a2
.band:
	moveq	#0,d0
	move.w	d6,d1
	mulu	#17,d1
	move.w	#480,d2
	moveq	#17,d3
	move.w	(a2)+,d4
	bsr	fillrect
	addq.w	#1,d6
	cmp.w	#16,d6
	blo	.band
	moveq	#0,d6			; a row of wall at the top and at the bottom
.wall:
	moveq	#T_WALL,d0
	move.w	d6,d1
	lsl.w	#4,d1
	moveq	#0,d2
	bsr	blittile
	moveq	#T_WALL,d0
	move.w	#256,d2
	bsr	blittile
	addq.w	#1,d6
	cmp.w	#30,d6
	blo	.wall
	lea	s_title,a0		; IRON WARREN, with a shadow
	move.w	#40,d1
	moveq	#0,d2
	moveq	#5,d3
	moveq	#4,d0
	bsr	ctextat
	moveq	#36,d1
	move.w	#$fb3,d2
	moveq	#0,d0
	bsr	ctextat
	moveq	#2,d3			; the instructions
	move.w	#$cde,d2
	lea	s_help1,a0
	move.w	#140,d1
	bsr	ctext
	lea	s_help2,a0
	move.w	#160,d1
	bsr	ctext
	lea	s_help3,a0
	move.w	#180,d1
	bsr	ctext
	lea	numbuf,a0		; HIGH SCORE nnnnnn
	move.l	hiscore,d0
	moveq	#6,d1
	bsr	putnum
	lea	s_high,a0
	move.w	#204,d1
	move.w	#$fe6,d2
	bsr	ctext
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; the title's moving parts: a tank firing at two drones from a hive (sprites; the hive
; is tiles, glowing on and off), and PRESS SPACE TO START blinking
titleanim:
	movem.l	d0-d7/a0-a6,-(sp)
	bsr	vsync
	moveq	#SL_TANK,d0
	moveq	#S_TANK+2,d1
	move.w	#144,d2
	moveq	#100,d3
	bsr	setspr
	moveq	#SL_SHELL,d0
	moveq	#S_SHELL,d1
	move.w	#180,d2
	moveq	#104,d3
	bsr	setspr
	move.w	tblink,d1
	lsr.w	#2,d1
	and.w	#3,d1
	addq.w	#S_DRONE,d1
	moveq	#SL_DRONE,d0
	move.w	#224,d2
	moveq	#100,d3
	bsr	setspr
	moveq	#SL_DRONE+1,d0
	move.w	#256,d2
	bsr	setspr
	move.w	tblink,d0
	and.w	#7,d0
	bne	.nh
	moveq	#T_HIVE,d0
	btst	#3,tblink+1
	beq	.h
	addq.w	#4,d0
.h:
	move.w	#304,d1
	moveq	#92,d2
	bsr	blittile
	addq.w	#1,d0
	move.w	#320,d1
	bsr	blittile
	addq.w	#1,d0
	move.w	#304,d1
	moveq	#108,d2
	bsr	blittile
	addq.w	#1,d0
	move.w	#320,d1
	bsr	blittile
.nh:
	move.w	tblink,d0
	and.w	#15,d0
	bne	.x
	moveq	#0,d0			; PRESS SPACE TO START: on for 16 frames, off for 16
	move.w	#221,d1			; (the background bands behind it first)
	move.w	#480,d2
	moveq	#17,d3
	move.w	bands+13*2,d4
	bsr	fillrect
	move.w	#238,d1
	move.w	bands+14*2,d4
	bsr	fillrect
	btst	#4,tblink+1
	bne	.x
	lea	s_press,a0
	move.w	#228,d1
	move.w	#$fff,d2
	moveq	#2,d3
	bsr	ctext
.x:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; ---- a new game, a new level ----------------------------------------------------------

newgame:
	clr.l	score
	move.l	#10000,nextlife
	move.w	#3,lives
	move.w	#1,level
	rts

newlevel:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	tables,a0		; no shells, drones, hives or effects
	move.l	#tablesend-tables,d0
	moveq	#0,d1
	bsr	dmafill
	bsr	genmaze
	move.w	level,d0		; hives: the level + 2, at most 10
	addq.w	#2,d0
	cmp.w	#NHIVES,d0
	bls	.h
	moveq	#NHIVES,d0
.h:
	move.w	d0,nhives
	move.w	level,d0		; a drone every 150 - 10 x level frames, at least 45
	mulu	#10,d0
	move.w	#150,d1
	sub.w	d0,d1
	cmp.w	#45,d1
	bge	.s
	moveq	#45,d1
.s:
	move.w	d1,spawnper
	move.w	level,d0		; at most level + 4 drones about, up to 16
	addq.w	#4,d0
	cmp.w	#NDRONES,d0
	bls	.m
	moveq	#NDRONES,d0
.m:
	move.w	d0,maxdrones
	move.w	level,d0		; drones go (level + 7) x 4 twentieths of a pixel a
	addq.w	#7,d0			; frame, up to 48 (2.4 pixels)
	cmp.w	#12,d0
	bls	.v
	moveq	#12,d0
.v:
	lsl.w	#2,d0
	move.w	d0,dspeed
	moveq	#CELLS,d1		; the tank starts in a random cell
	bsr	randn
	move.w	d0,startcx
	bsr	randn
	move.w	d0,startcy
	bsr	placehives
	bsr	cellsall
	bsr	respawn
	move.b	#$80,layerd		; the tile layer on: it shows the maze
	move.w	#60,lvlbanner
	move.w	#1,redraw
	move.w	#-1,lastbanner
	move.w	#1,statusdirty
	clr.w	gonext
	clr.w	goover
	clr.w	quitreq
	clr.w	frame
	bsr	bfs
	moveq	#MUS_PLAY,d0
	bsr	mus_start
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; the tank at its starting place, facing up, standing still, safe for 3 seconds; no
; drones or shells
respawn:
	movem.l	d0-d1/a0,-(sp)
	move.w	startcx,d0
	bsr	cellhome
	move.w	d0,px
	move.w	startcy,d0
	bsr	cellhome
	move.w	d0,py
	clr.w	pdir
	clr.w	pspeed
	clr.w	cooldown
	move.w	#90,invuln
	move.w	#ST_PLAY,state
	move.w	#1,bfsdirty
	lea	shells,a0
	move.l	#(NSHELLS+NDRONES)*16,d0	; (the drones follow the shells)
	moveq	#0,d1
	bsr	dmafill
	movem.l	(sp)+,d0-d1/a0
	rts

; D0.W = the pixel where a sprite sits in the middle of cell D0 (a column or a row):
; (3 x cell + 1) x 16 + 8
cellhome:
	move.l	a0,-(sp)
	add.w	d0,d0
	lea	mul3,a0
	move.w	(a0,d0.w),d0
	addq.w	#1,d0
	lsl.w	#4,d0
	addq.w	#8,d0
	move.l	(sp)+,a0
	rts

; ---- the maze ------------------------------------------------------------------------

; a random maze: every cell is 2 x 2 floor tiles with walls between them; a depth first
; walk opens the walls of a maze with one way between any two cells, then more walls
; are opened, half of them filled with crates, so there are loops
genmaze:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	map,a0			; all wall
	move.l	#64*64,d0
	moveq	#T_WALL,d1
	bsr	dmafill
	moveq	#0,d5			; the cells' floors: a few of the second kind
.fy:
	moveq	#0,d4
.fx:
	moveq	#0,d6
.ft:
	bsr	randb
	and.w	#3,d0
	beq	.f2
	moveq	#T_FLOOR,d2
	bra	.f1
.f2:
	moveq	#T_FLOOR2,d2
.f1:
	move.w	d4,d0			; tile (3cx + 1 + d6&1, 3cy + 1 + d6>>1)
	add.w	d0,d0
	lea	mul3,a1
	move.w	(a1,d0.w),d0
	addq.w	#1,d0
	move.w	d6,d1
	and.w	#1,d1
	add.w	d1,d0
	move.w	d5,d1
	add.w	d1,d1
	move.w	(a1,d1.w),d1
	addq.w	#1,d1
	move.w	d6,d3
	lsr.w	#1,d3
	add.w	d3,d1
	bsr	setmap
	addq.w	#1,d6
	cmp.w	#4,d6
	blo	.ft
	addq.w	#1,d4
	cmp.w	#CELLS,d4
	blo	.fx
	addq.w	#1,d5
	cmp.w	#CELLS,d5
	blo	.fy
	lea	visited,a0		; the walk
	move.l	#1024,d0
	moveq	#0,d1
	bsr	dmafill
	moveq	#CELLS,d1
	bsr	randn
	move.w	d0,d4			; D4, D5 = the cell
	bsr	randn
	move.w	d0,d5
	bsr	visit
	clr.w	stackp
	bsr	push
.walk:
	move.w	stackp,d0
	beq	.extra
	subq.w	#1,d0
	lea	stackx,a0
	move.b	(a0,d0.w),d4
	ext.w	d4
	lea	stacky,a0
	move.b	(a0,d0.w),d5
	ext.w	d5
	moveq	#0,d6			; D6 = how many neighbours haven't been visited
	moveq	#0,d7			; D7 = the direction
.nb:
	bsr	neighbour
	bmi	.nn
	bsr	visitedp
	bne	.nn
	lea	nbdirs,a0
	move.b	d7,(a0,d6.w)
	addq.w	#1,d6
.nn:
	addq.w	#1,d7
	cmp.w	#4,d7
	blo	.nb
	tst.w	d6
	bne	.go
	subq.w	#1,stackp		; a dead end: back up
	bra	.walk
.go:
	move.w	d6,d1
	bsr	randn
	lea	nbdirs,a0
	move.b	(a0,d0.w),d7
	ext.w	d7
	moveq	#T_FLOOR,d3
	bsr	carve
	bsr	neighbour
	move.w	d0,d4
	move.w	d1,d5
	bsr	visit
	bsr	push
	bra	.walk
.extra:
	moveq	#69,d6			; 70 tries at opening another wall
.x:
	moveq	#CELLS,d1
	bsr	randn
	move.w	d0,d4
	bsr	randn
	move.w	d0,d5
	moveq	#4,d1
	bsr	randn
	move.w	d0,d7
	bsr	neighbour
	bmi	.xn
	bsr	passtile		; still a wall?
	cmp.b	#T_WALL,d2
	bne	.xn
	moveq	#T_FLOOR,d3
	bsr	randb
	btst	#0,d0
	beq	.xc
	moveq	#T_CRATE,d3
.xc:
	bsr	carve
.xn:
	dbra	d6,.x
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; mark cell D4, D5 visited
visit:
	movem.l	d0/a0,-(sp)
	move.w	d5,d0
	lsl.w	#5,d0
	add.w	d4,d0
	lea	visited,a0
	move.b	#1,(a0,d0.w)
	movem.l	(sp)+,d0/a0
	rts

; Z clear if cell D0, D1 has been visited
visitedp:
	movem.l	d0/a0,-(sp)
	lsl.w	#5,d1
	add.w	d1,d0
	lsr.w	#5,d1
	lea	visited,a0
	tst.b	(a0,d0.w)
	movem.l	(sp)+,d0/a0
	rts

; push cell D4, D5 on the walk's stack
push:
	movem.l	d0/a0,-(sp)
	move.w	stackp,d0
	lea	stackx,a0
	move.b	d4,(a0,d0.w)
	lea	stacky,a0
	move.b	d5,(a0,d0.w)
	addq.w	#1,stackp
	movem.l	(sp)+,d0/a0
	rts

; D0, D1 = the cell next to cell D4, D5 in direction D7 (0 up, 1 right, 2 down, 3 left);
; N set (and D0 negative) if that's outside the maze
neighbour:
	move.l	a0,-(sp)
	move.w	d7,d1
	add.w	d1,d1
	lea	cdx,a0
	move.w	(a0,d1.w),d0
	add.w	d4,d0
	lea	cdy,a0
	move.w	(a0,d1.w),d1
	add.w	d5,d1
	cmp.w	#CELLS,d0
	bhs	.out
	cmp.w	#CELLS,d1
	bhs	.out
	move.l	(sp)+,a0
	tst.w	d0			; (N clear)
	rts
.out:
	moveq	#-1,d0
	move.l	(sp)+,a0
	rts

; set the two tiles of the wall between cell D4, D5 and its neighbour in direction D7
; to tile D3
carve:
	movem.l	d0-d2/a0,-(sp)
	moveq	#0,d2
	bsr	passxy
	move.w	d3,d2
	bsr	setmap
	moveq	#1,d2
	bsr	passxy
	move.w	d3,d2
	bsr	setmap
	movem.l	(sp)+,d0-d2/a0
	rts

; D2.W = the first tile of the wall between cell D4, D5 and its neighbour in direction D7
passtile:
	movem.l	d0-d1,-(sp)
	moveq	#0,d2
	bsr	passxy
	bsr	getmap
	movem.l	(sp)+,d0-d1
	rts

; D0, D1 = the tile column and row of tile D2 (0 or 1) of the wall between cell D4, D5
; and its neighbour in direction D7
passxy:
	movem.l	d2/a0-a1,-(sp)
	move.w	d7,d0
	lsl.w	#2,d0
	add.w	d2,d2
	add.w	d2,d0
	lea	passtab,a0
	adda.w	d0,a0
	lea	mul3,a1
	move.w	d4,d0
	add.w	d0,d0
	move.w	(a1,d0.w),d0
	moveq	#0,d2
	move.b	(a0)+,d2
	add.w	d2,d0
	move.w	d5,d1
	add.w	d1,d1
	move.w	(a1,d1.w),d1
	move.b	(a0),d2
	add.w	d2,d1
	movem.l	(sp)+,d2/a0-a1
	rts

; the map: tile D2 at column D0, row D1
setmap:
	movem.l	d1/a0,-(sp)
	lsl.w	#6,d1
	add.w	d0,d1
	lea	map,a0
	move.b	d2,(a0,d1.w)
	movem.l	(sp)+,d1/a0
	rts

; D2.W = the tile at column D0, row D1
getmap:
	movem.l	d1/a0,-(sp)
	lsl.w	#6,d1
	add.w	d0,d1
	lea	map,a0
	moveq	#0,d2
	move.b	(a0,d1.w),d2
	movem.l	(sp)+,d1/a0
	rts

; Z set if tile D2 can be driven over (floor or rubble)
opentile:
	cmp.b	#T_FLOOR2,d2
	bls	.yes
	cmp.b	#T_RUBBLE,d2
	rts
.yes:
	cmp.b	d2,d2
	rts

; the hives: in random cells, at least 6 cells (across plus down) from where the tank
; starts and 3 from each other
placehives:
	movem.l	d0-d7/a0-a6,-(sp)
	moveq	#0,d6			; D6 = how many there are
	move.w	#400,d7			; D7 = tries left
.try:
	subq.w	#1,d7
	beq	.end
	moveq	#CELLS,d1
	bsr	randn
	move.w	d0,d4
	bsr	randn
	move.w	d0,d5
	move.w	d4,d0
	move.w	d5,d1
	move.w	startcx,d2
	move.w	startcy,d3
	bsr	cdist
	cmp.w	#6,d0
	blo	.try
	bsr	exits			; only in a dead end, so a hive never cuts the
	cmp.w	#1,d0			; maze in two
	bne	.try
	lea	hives,a2
	move.w	d6,d3
	bra	.ce
.cl:
	move.w	d4,d0
	move.w	d5,d1
	move.w	R_X(a2),d2
	move.w	R_Y(a2),d3
	bsr	cdist
	cmp.w	#3,d0
	blo	.try
	lea	16(a2),a2
.ce:
	move.w	d6,d0
	lsl.w	#4,d0
	lea	hives,a1
	adda.w	d0,a1
	cmpa.l	a1,a2
	blo	.cl
	move.w	#1,R_ACT(a2)		; A2 = the next free entry
	move.w	d4,R_X(a2)
	move.w	d5,R_Y(a2)
	move.w	#HIVEHP,HV_HP(a2)
	move.w	d6,d0			; the first drones come out at different times
	mulu	#25,d0
	add.w	#40,d0
	move.w	d0,HV_TIMER(a2)
	lea	mul3,a1			; its tiles
	move.w	d4,d0
	add.w	d0,d0
	move.w	(a1,d0.w),d0
	addq.w	#1,d0
	move.w	d5,d1
	add.w	d1,d1
	move.w	(a1,d1.w),d1
	addq.w	#1,d1
	moveq	#T_HIVE,d2
	bsr	setmap
	addq.w	#1,d0
	addq.w	#1,d2
	bsr	setmap
	subq.w	#1,d0
	addq.w	#1,d1
	addq.w	#1,d2
	bsr	setmap
	addq.w	#1,d0
	addq.w	#1,d2
	bsr	setmap
	addq.w	#1,d6
	cmp.w	nhives,d6
	blo	.try
.end:
	move.w	d6,nhives
	move.w	d6,hivesleft
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; D0.W = how many of cell D4, D5's walls are open (a crate counts as open)
exits:
	movem.l	d1-d2/d6-d7,-(sp)
	moveq	#0,d6
	moveq	#0,d7
.d:
	bsr	neighbour
	bmi	.n
	bsr	passtile
	cmp.b	#T_WALL,d2
	beq	.n
	addq.w	#1,d6
.n:
	addq.w	#1,d7
	cmp.w	#4,d7
	blo	.d
	move.w	d6,d0
	movem.l	(sp)+,d1-d2/d6-d7
	rts

; D0.W = |D0 - D2| + |D1 - D3|
cdist:
	sub.w	d2,d0
	bpl	.a
	neg.w	d0
.a:
	sub.w	d3,d1
	bpl	.b
	neg.w	d1
.b:
	add.w	d1,d0
	rts

; Z clear if the tank (or a drone) can go from cell D4, D5 to its neighbour in direction
; D7: it's in the maze, the wall between is open, and it isn't a hive. D0, D1 = the
; neighbour
passable:
	movem.l	d2-d3/a0,-(sp)
	bsr	neighbour
	bmi	.no
	move.w	d0,d3			; (keep the neighbour)
	swap	d3
	move.w	d1,d3
	moveq	#0,d2
	bsr	passxy
	bsr	getmap
	bsr	opentile
	bne	.no2
	moveq	#1,d2
	bsr	passxy
	bsr	getmap
	bsr	opentile
	bne	.no2
	move.w	d3,d1			; is the neighbour a hive?
	swap	d3
	move.w	d3,d0
	movem.l	d0-d1,-(sp)
	add.w	d0,d0
	lea	mul3,a0
	move.w	(a0,d0.w),d0
	addq.w	#1,d0
	add.w	d1,d1
	move.w	(a0,d1.w),d1
	addq.w	#1,d1
	bsr	getmap
	movem.l	(sp)+,d0-d1
	cmp.b	#T_HIVE,d2
	bhs	.no
	moveq	#1,d2			; (Z clear: MOVEM leaves the flags alone)
	movem.l	(sp)+,d2-d3/a0
	rts
.no2:
	move.w	d3,d1
	swap	d3
	move.w	d3,d0
.no:
	movem.l	(sp)+,d2-d3/a0
	cmp.b	d2,d2			; (Z set)
	rts

; cellopen: for each cell, the walls the tank (or a drone) can go through (bit 0 up, 1
; right, 2 down, 3 left): passable, worked out for every cell as a level starts, and for
; the cells around a crate or a hive when it goes. bfs and the drones read it
cellsall:
	movem.l	d4-d5,-(sp)
	moveq	#0,d5
.y:
	moveq	#0,d4
.x:
	bsr	cellcalc
	addq.w	#1,d4
	cmp.w	#CELLS,d4
	blo	.x
	addq.w	#1,d5
	cmp.w	#CELLS,d5
	blo	.y
	movem.l	(sp)+,d4-d5
	rts

; cellopen for cell D4, D5
cellcalc:
	movem.l	d0-d1/d6-d7/a0,-(sp)
	moveq	#0,d6
	moveq	#0,d7
.d:
	bsr	passable
	beq	.n
	bset	d7,d6
.n:
	addq.w	#1,d7
	cmp.w	#4,d7
	blo	.d
	move.w	d5,d0
	lsl.w	#5,d0
	add.w	d4,d0
	lea	cellopen,a0
	move.b	d6,(a0,d0.w)
	movem.l	(sp)+,d0-d1/d6-d7/a0
	rts

; the tile at column D0, row D1 has changed: cellopen for the cells around it again, and
; the distances
cellsaround:
	movem.l	d2-d5/a0,-(sp)
	lea	div3,a0
	move.b	(a0,d0.w),d2		; D2, D3 = its cell
	ext.w	d2
	move.b	(a0,d1.w),d3
	ext.w	d3
	move.w	d3,d5
	subq.w	#1,d5
.y:
	cmp.w	#CELLS,d5		; (unsigned: -1 is out too)
	bhs	.ny
	move.w	d2,d4
	subq.w	#1,d4
.x:
	cmp.w	#CELLS,d4
	bhs	.nx
	bsr	cellcalc
.nx:
	addq.w	#1,d4
	move.w	d2,-(sp)
	addq.w	#1,(sp)
	cmp.w	(sp)+,d4
	ble	.x
.ny:
	addq.w	#1,d5
	move.w	d3,-(sp)
	addq.w	#1,(sp)
	cmp.w	(sp)+,d5
	ble	.y
	move.w	#1,bfsdirty
	movem.l	(sp)+,d2-d5/a0
	rts

; Z clear if the tank (or a drone) can go from cell D4, D5 to its neighbour in direction
; D7 (cellopen), D0, D1 = the neighbour
canpass:
	move.l	a0,-(sp)
	move.w	d5,d0
	lsl.w	#5,d0
	add.w	d4,d0
	lea	cellopen,a0
	move.b	(a0,d0.w),d0
	btst	d7,d0
	beq	.no
	bsr	neighbour
	move.l	(sp)+,a0
	andi.b	#$fb,ccr		; (Z clear)
	rts
.no:
	move.l	(sp)+,a0
	ori.b	#$04,ccr		; (Z set)
	rts

; ---- finding the way to the tank -------------------------------------------------------

; D0, D1 = the cell the tank is in (pcx, pcy too)
playercell:
	move.l	a0,-(sp)
	lea	div3,a0
	move.w	px,d0
	addq.w	#8,d0
	lsr.w	#4,d0
	move.b	(a0,d0.w),d0
	ext.w	d0
	move.w	py,d1
	addq.w	#8,d1
	lsr.w	#4,d1
	move.b	(a0,d1.w),d1
	ext.w	d1
	move.w	d0,pcx
	move.w	d1,pcy
	move.l	(sp)+,a0
	rts

; dist = how many cells each cell is from the tank's cell (255: no way there), a breadth
; first search out from the tank. It's done again only when the tank goes into another
; cell, or a crate or a hive goes (bfsdirty)
bfs:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	dist,a0
	move.l	#1024,d0
	move.l	#$ff,d1
	bsr	dmafill
	bsr	playercell
	lea	queuex,a2
	lea	queuey,a3
	lea	dist,a4
	move.b	d0,(a2)
	move.b	d1,(a3)
	lsl.w	#5,d1
	add.w	d0,d1
	clr.b	(a4,d1.w)
	moveq	#0,d6			; D6 = the head of the queue
	moveq	#1,d3			; D3 = its tail
.loop:
	cmp.w	d3,d6
	beq	.done
	move.b	(a2,d6.w),d4
	ext.w	d4
	move.b	(a3,d6.w),d5
	ext.w	d5
	addq.w	#1,d6
	move.w	d5,d0
	lsl.w	#5,d0
	add.w	d4,d0
	move.b	(a4,d0.w),d2		; D2 = its distance + 1
	addq.b	#1,d2
	moveq	#0,d7
.dir:
	bsr	canpass			; D0, D1 = the neighbour
	beq	.nd
					; its index in dist: row x 32 + column
	lsl.w	#5,d1
	add.w	d0,d1
	cmp.b	#$ff,(a4,d1.w)
	bne	.nd			; (it has a distance already)
	move.b	d2,(a4,d1.w)
	move.b	d0,(a2,d3.w)		; on the queue
	lsr.w	#5,d1
	move.b	d1,(a3,d3.w)
	addq.w	#1,d3
.nd:
	addq.w	#1,d7
	cmp.w	#4,d7
	blo	.dir
	bra	.loop
.done:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; ---- the frame's work --------------------------------------------------------------------

update:
	movem.l	d0-d7/a0-a6,-(sp)
	addq.w	#1,frame
	bsr	upd_effects
	tst.w	lvlbanner
	beq	.nb
	subq.w	#1,lvlbanner
.nb:
	move.w	state,d0
	cmp.w	#ST_PLAY,d0
	bne	.notplay
	bsr	upd_player
	bsr	upd_shells
	bsr	playercell		; the tank in another cell (or the way changed):
	cmp.w	lastpcx,d0		; the distances again
	bne	.bfs
	cmp.w	lastpcy,d1
	bne	.bfs
	tst.w	bfsdirty
	beq	.nobfs
.bfs:
	move.w	d0,lastpcx
	move.w	d1,lastpcy
	clr.w	bfsdirty
	bsr	bfs
.nobfs:
	bsr	upd_drones
	bsr	upd_hives
	bra	.out
.notplay:
	cmp.w	#ST_DYING,d0
	bne	.notdying
	bsr	upd_drones
	subq.w	#1,timer
	bne	.out
	subq.w	#1,lives
	bne	.again
	move.w	#ST_OVER,state
	move.w	#150,timer
	moveq	#MUS_OVER,d0
	bsr	mus_start
	bra	.out
.again:
	bsr	respawn
	lea	hives,a0		; the hives start their count again
	moveq	#NHIVES-1,d0
.ht:
	move.w	spawnper,HV_TIMER(a0)
	lea	16(a0),a0
	dbra	d0,.ht
	bsr	bfs
	bra	.out
.notdying:
	cmp.w	#ST_DONE,d0
	bne	.over
	subq.w	#1,timer
	bne	.out
	move.w	#1,gonext
	bra	.out
.over:
	subq.w	#1,timer
	bne	.out
	move.w	#1,goover
.out:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; ---- the keys ----------------------------------------------------------------------------

keys:
	movem.l	d0-d7/a0-a6,-(sp)
.loop:
	tst.b	IO_KEYQ_SIZE
	beq	.done
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	#0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#'Q',d0
	beq	.quit
	cmp.b	#$1b,d0
	beq	.quit
	cmp.w	#ST_OVER,state
	bne	.n1
	cmp.b	#' ',d0			; game over: Space goes on after a second
	bne	.loop
	cmp.w	#120,timer
	bhi	.loop
	move.w	#1,goover
	bra	.loop
.n1:
	cmp.b	#'P',d0
	bne	.n2
	bsr	pause
	bra	.loop
.n2:
	cmp.b	#'M',d0
	bne	.n2t
	bsr	mapview
	bra	.loop
.n2t:
	cmp.b	#'T',d0
	bne	.n3
	bsr	snd_cycle		; T: the sound (all, effects only, none)
	bra	.loop
.n3:
	cmp.w	#ST_PLAY,state
	bne	.loop
	cmp.b	#$08,d0
	beq	.left
	cmp.b	#'A',d0
	beq	.left
	cmp.b	#$0b,d0
	beq	.right
	cmp.b	#'D',d0
	beq	.right
	cmp.b	#$09,d0
	beq	.faster
	cmp.b	#'W',d0
	beq	.faster
	cmp.b	#$0a,d0
	beq	.slower
	cmp.b	#'S',d0
	beq	.slower
	cmp.b	#'X',d0
	beq	.stop
	cmp.b	#' ',d0
	beq	.fire
	bra	.loop
.left:
	subq.w	#1,pdir
	and.w	#7,pdir
	bra	.loop
.right:
	addq.w	#1,pdir
	and.w	#7,pdir
	bra	.loop
.faster:
	cmp.w	#3,pspeed
	bge	.loop
	addq.w	#1,pspeed
	bra	.loop
.slower:
	cmp.w	#-1,pspeed
	ble	.loop
	subq.w	#1,pspeed
	bra	.loop
.stop:
	clr.w	pspeed
	bra	.loop
.fire:
	bsr	fire
	bra	.loop
.quit:
	move.w	#1,quitreq
.done:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; D0.B in upper case
upper:
	cmp.b	#'a',d0
	blo	.x
	cmp.b	#'z',d0
	bhi	.x
	sub.b	#32,d0
.x:
	rts

; P: the game stops until a key is pressed
pause:
	movem.l	d0-d7/a0-a6,-(sp)
	bsr	mus_hush
	bsr	vsync
	bsr	clearplay		; the maze without any other message
	lea	s_paused,a0
	move.w	#112,d1
	move.w	#$ff4,d2
	moveq	#3,d3
	bsr	banner
.l:
	bsr	waitframe
	tst.b	IO_KEYQ_SIZE
	beq	.l
	move.b	#0,IO_KEYQ_DEQUEUE
	move.w	#1,redraw		; (the maze again, without PAUSED)
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; M: the whole maze, until a key is pressed
mapview:
	movem.l	d0-d7/a0-a6,-(sp)
	bsr	mus_hush
	move.b	#0,IO_GR_SPRITES_ON	; (no sprites over the map)
	clr.w	mapblink
	bsr	vsync
	bsr	drawmap			; (once: then only what blinks is drawn again)
.l:
	bsr	waitframe
	addq.w	#1,mapblink
	bsr	mapblinks
	tst.b	IO_KEYQ_SIZE
	beq	.l
	move.b	#0,IO_KEYQ_DEQUEUE
	move.b	#$80,IO_GR_SPRITES_ON
	move.w	#1,redraw
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; ---- the tank ------------------------------------------------------------------------------

; Space: a shell from the end of the gun, if one of the four is free and the gun has
; cooled down
fire:
	movem.l	d0-d3/a0-a1,-(sp)
	tst.w	cooldown
	bne	.out
	lea	shells,a0
	moveq	#NSHELLS-1,d1
.f:
	tst.w	(a0)
	beq	.got
	lea	16(a0),a0
	dbra	d1,.f
	bra	.out
.got:
	move.w	#1,R_ACT(a0)
	move.w	pdir,d1
	add.w	d1,d1
	lea	dirx,a1
	move.w	(a1,d1.w),d2
	lea	diry,a1
	move.w	(a1,d1.w),d3
	move.w	d2,d0			; 8 pixels out from the middle of the tank
	lsl.w	#3,d0
	add.w	px,d0
	addq.w	#8,d0
	move.w	d0,R_X(a0)
	move.w	d3,d0
	lsl.w	#3,d0
	add.w	py,d0
	addq.w	#8,d0
	move.w	d0,R_Y(a0)
	muls	#6,d2			; 6 pixels a frame
	move.w	d2,SH_DX(a0)
	muls	#6,d3
	move.w	d3,SH_DY(a0)
	move.w	#40,SH_LIFE(a0)
	move.w	#6,cooldown
	move.w	R_X(a0),d2
	moveq	#SFX_FIRE,d0
	bsr	sfxat
.out:
	movem.l	(sp)+,d0-d3/a0-a1
	rts

; the tank goes |speed| pixels along its direction (backwards for speed -1), sideways
; and up and down separately, so it slides along a wall it meets at an angle
upd_player:
	movem.l	d0-d7/a0-a6,-(sp)
	tst.w	cooldown
	beq	.c
	subq.w	#1,cooldown
.c:
	tst.w	invuln
	beq	.i
	subq.w	#1,invuln
.i:
	move.w	pspeed,d6
	beq	.out
	move.w	pdir,d0
	add.w	d0,d0
	lea	dirx,a0
	move.w	(a0,d0.w),d4
	lea	diry,a0
	move.w	(a0,d0.w),d5
	tst.w	d6
	bpl	.fw
	neg.w	d4
	neg.w	d5
	neg.w	d6
.fw:
	subq.w	#1,d6
.step:
	tst.w	d4
	beq	.y
	move.w	px,d0
	add.w	d4,d0
	move.w	py,d1
	bsr	blocked
	bne	.xb
	move.w	d0,px
	bra	.y
.xb:
	tst.w	d5
	bne	.y
	bsr	assistx
.y:
	tst.w	d5
	beq	.n
	move.w	px,d0
	move.w	py,d1
	add.w	d5,d1
	bsr	blocked
	bne	.yb
	move.w	d1,py
	bra	.n
.yb:
	tst.w	d4
	bne	.n
	bsr	assisty
.n:
	dbra	d6,.step
.out:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; going sideways (D4 = -1 or 1) into a wall: if there's an opening within 10 pixels up
; or down, slip a pixel towards it, so the tank turns into side passages easily
assistx:
	movem.l	d0-d3,-(sp)
	moveq	#1,d2			; D2 = how far to look
.k:
	move.w	px,d0
	add.w	d4,d0
	move.w	py,d1
	sub.w	d2,d1
	bsr	blocked
	bne	.k2
	moveq	#-1,d3
	bra	.go
.k2:
	move.w	py,d1
	add.w	d2,d1
	bsr	blocked
	bne	.k3
	moveq	#1,d3
	bra	.go
.k3:
	addq.w	#1,d2
	cmp.w	#10,d2
	bls	.k
	bra	.x
.go:
	move.w	px,d0
	move.w	py,d1
	add.w	d3,d1
	bsr	blocked
	bne	.x
	move.w	d1,py
.x:
	movem.l	(sp)+,d0-d3
	rts

; going up or down (D5 = -1 or 1) into a wall: the same, left or right
assisty:
	movem.l	d0-d3,-(sp)
	moveq	#1,d2
.k:
	move.w	py,d1
	add.w	d5,d1
	move.w	px,d0
	sub.w	d2,d0
	bsr	blocked
	bne	.k2
	moveq	#-1,d3
	bra	.go
.k2:
	move.w	px,d0
	add.w	d2,d0
	bsr	blocked
	bne	.k3
	moveq	#1,d3
	bra	.go
.k3:
	addq.w	#1,d2
	cmp.w	#10,d2
	bls	.k
	bra	.x
.go:
	move.w	px,d0
	add.w	d3,d0
	move.w	py,d1
	bsr	blocked
	bne	.x
	move.w	d0,px
.x:
	movem.l	(sp)+,d0-d3
	rts

; Z clear if a tank at D0, D1 (its top left corner) would be on a wall, a crate or a
; hive: the tank is the 12 x 12 pixels in the middle of its 16 x 16 picture
blocked:
	movem.l	d0-d1,-(sp)
	addq.w	#2,d0
	addq.w	#2,d1
	bsr	solidat
	bne	.x
	add.w	#11,d0
	bsr	solidat
	bne	.x
	add.w	#11,d1
	bsr	solidat
	bne	.x
	sub.w	#11,d0
	bsr	solidat
.x:
	movem.l	(sp)+,d0-d1
	rts

; Z clear if pixel D0, D1 of the maze is on a tile that can't be driven over
solidat:
	movem.l	d0-d2,-(sp)
	lsr.w	#4,d0
	lsr.w	#4,d1
	bsr	getmap
	bsr	opentile
	movem.l	(sp)+,d0-d2
	rts

; the tank is hit: it blows up, and a new one comes in 2 seconds (if there is one)
playerdie:
	movem.l	d0-d4,-(sp)
	move.w	#ST_DYING,state
	move.w	#60,timer
	clr.w	pspeed
	move.w	px,d2
	addq.w	#8,d2
	moveq	#SFX_DIE,d0
	bsr	sfxat
	move.w	px,d0
	move.w	py,d1
	moveq	#0,d4
	bsr	boom
	subq.w	#6,d0
	addq.w	#5,d1
	moveq	#5,d4
	bsr	boom
	add.w	#12,d0
	sub.w	#10,d1
	moveq	#10,d4
	bsr	boom
	movem.l	(sp)+,d0-d4
	rts

; ---- shells ----------------------------------------------------------------------------

upd_shells:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	shells,a2
	moveq	#NSHELLS-1,d7
.s:
	tst.w	(a2)
	beq	.n
	move.w	SH_DX(a2),d0
	add.w	d0,R_X(a2)
	move.w	SH_DY(a2),d0
	add.w	d0,R_Y(a2)
	subq.w	#1,SH_LIFE(a2)
	beq	.off
	move.w	R_X(a2),d0
	lsr.w	#4,d0
	move.w	R_Y(a2),d1
	lsr.w	#4,d1
	bsr	getmap
	bsr	opentile
	bne	.hit
	lea	drones,a3		; a drone?
	moveq	#NDRONES-1,d6
.d:
	tst.w	(a3)
	beq	.dn
	move.w	R_X(a3),d0
	addq.w	#8,d0
	sub.w	R_X(a2),d0
	bpl	.d1
	neg.w	d0
.d1:
	cmp.w	#9,d0
	bhs	.dn
	move.w	R_Y(a3),d0
	addq.w	#8,d0
	sub.w	R_Y(a2),d0
	bpl	.d2
	neg.w	d0
.d2:
	cmp.w	#9,d0
	bhs	.dn
	clr.w	(a3)			; got it
	move.w	R_X(a3),d2
	moveq	#SFX_POP,d0
	bsr	sfxat
	move.w	R_X(a3),d0
	move.w	R_Y(a3),d1
	moveq	#0,d4
	bsr	boom
	moveq	#50,d0
	bsr	addscore
	bra	.off
.dn:
	lea	16(a3),a3
	dbra	d6,.d
	bra	.n
.hit:
	cmp.b	#T_CRATE,d2
	bne	.h2
	moveq	#T_CRATE2,d2		; a crate cracks,
	bsr	settile
	movem.l	d0/d2,-(sp)
	move.w	R_X(a2),d2
	moveq	#SFX_CRACK,d0
	bsr	sfxat
	movem.l	(sp)+,d0/d2
	bra	.spark
.h2:
	cmp.b	#T_CRATE2,d2
	bne	.h3
	moveq	#T_RUBBLE,d2		; then goes
	bsr	settile
	lsl.w	#4,d0
	lsl.w	#4,d1
	movem.l	d0/d2,-(sp)
	move.w	d0,d2
	addq.w	#8,d2
	moveq	#SFX_CRASH,d0
	bsr	sfxat
	movem.l	(sp)+,d0/d2
	moveq	#0,d4
	bsr	boom
	moveq	#10,d0
	bsr	addscore
	bra	.off
.h3:
	cmp.b	#T_HIVE,d2
	bhs	.hv
	move.w	R_X(a2),d2		; a wall
	moveq	#SFX_CLANK,d0
	bsr	sfxat
	bra	.spark
.hv:
	bsr	hithive
.spark:
	move.w	R_X(a2),d0
	subq.w	#8,d0
	move.w	R_Y(a2),d1
	subq.w	#8,d1
	bsr	spark
.off:
	clr.w	(a2)
.n:
	lea	16(a2),a2
	dbra	d7,.s
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; a shell hit the hive with a tile at column D0, row D1
hithive:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	div3,a0
	move.b	(a0,d0.w),d4
	ext.w	d4
	move.b	(a0,d1.w),d5
	ext.w	d5
	lea	hives,a2
	moveq	#NHIVES-1,d7
.h:
	tst.w	(a2)
	beq	.n
	cmp.w	R_X(a2),d4
	bne	.n
	cmp.w	R_Y(a2),d5
	bne	.n
	move.w	d4,d2			; (its middle: 3 tiles of 16 a cell, + 24)
	mulu	#48,d2
	add.w	#24,d2
	moveq	#SFX_HIVEHIT,d0
	cmp.w	#1,HV_HP(a2)
	bne	.snd
	moveq	#SFX_BIGBOOM,d0
.snd:
	bsr	sfxat
	subq.w	#1,HV_HP(a2)
	bne	.x
	clr.w	(a2)			; destroyed
	lea	mul3,a0
	move.w	d4,d0
	add.w	d0,d0
	move.w	(a0,d0.w),d0
	addq.w	#1,d0
	move.w	d5,d1
	add.w	d1,d1
	move.w	(a0,d1.w),d1
	addq.w	#1,d1
	moveq	#T_RUBBLE,d2
	bsr	settile
	addq.w	#1,d0
	bsr	settile
	addq.w	#1,d1
	bsr	settile
	subq.w	#1,d0
	bsr	settile
	subq.w	#1,d1
	lsl.w	#4,d0			; explosions all over it
	lsl.w	#4,d1
	addq.w	#8,d0
	addq.w	#8,d1
	moveq	#0,d4
	bsr	boom
	subq.w	#8,d0
	subq.w	#8,d1
	moveq	#4,d4
	bsr	boom
	add.w	#16,d0
	moveq	#8,d4
	bsr	boom
	add.w	#16,d1
	moveq	#12,d4
	bsr	boom
	sub.w	#16,d0
	moveq	#16,d4
	bsr	boom
	move.l	#500,d0
	bsr	addscore
	subq.w	#1,hivesleft
	bne	.x
	bsr	leveldone
	bra	.x
.n:
	lea	16(a2),a2
	dbra	d7,.h
.x:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; the last hive is gone: every drone blows up, and a bonus of 1000 x the level
leveldone:
	movem.l	d0-d7/a0-a6,-(sp)
	move.w	#ST_DONE,state
	move.w	#90,timer
	moveq	#MUS_DONE,d0
	bsr	mus_start
	lea	drones,a2
	moveq	#NDRONES-1,d7
	moveq	#0,d4
.d:
	tst.w	(a2)
	beq	.n
	clr.w	(a2)
	move.w	R_X(a2),d0
	move.w	R_Y(a2),d1
	bsr	boom
	addq.w	#3,d4
.n:
	lea	16(a2),a2
	dbra	d7,.d
	moveq	#0,d0
	move.w	level,d0
	mulu	#1000,d0
	bsr	addscore
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; add D0.L to the score (up to 999999); a tank more every 10000 (up to 9)
addscore:
	move.l	d0,-(sp)
	add.l	d0,score
	cmp.l	#999999,score
	bls	.c
	move.l	#999999,score
.c:
	move.l	score,d0
	cmp.l	nextlife,d0
	blo	.x
	add.l	#10000,nextlife
	cmp.w	#9,lives
	bhs	.x
	addq.w	#1,lives
	movem.l	d1,-(sp)
	moveq	#SFX_EXTRA,d0
	moveq	#0,d1
	bsr	sfx_play
	movem.l	(sp)+,d1
.x:
	move.l	(sp)+,d0
	rts

; ---- drones and hives ------------------------------------------------------------------

; D4, D5 = the cell drone A2 is in
dronecell:
	movem.l	d0/a0,-(sp)
	lea	div3,a0
	move.w	R_X(a2),d0
	addq.w	#8,d0
	lsr.w	#4,d0
	move.b	(a0,d0.w),d4
	ext.w	d4
	move.w	R_Y(a2),d0
	addq.w	#8,d0
	lsr.w	#4,d0
	move.b	(a0,d0.w),d5
	ext.w	d5
	movem.l	(sp)+,d0/a0
	rts

; drones go from cell to cell, always to one closer to the tank (dist); in the tank's
; own cell they go straight for it. They go dspeed twentieths of a pixel a frame
upd_drones:
	movem.l	d0-d7/a0-a6,-(sp)
	clr.w	ndrones
	lea	drones,a2
	moveq	#NDRONES-1,d7
.d:
	tst.w	(a2)
	beq	.n
	addq.w	#1,ndrones
	bsr	dronecell
	cmp.w	#ST_PLAY,state
	bne	.mv
	cmp.w	pcx,d4
	bne	.mv
	cmp.w	pcy,d5
	bne	.mv
	move.w	d4,d0			; the tank's cell: straight for it (but staying
	bsr	cellhome		; in the cell)
	move.w	px,d1
	bsr	clamp8
	move.w	d1,DR_TX(a2)
	move.w	d5,d0
	bsr	cellhome
	move.w	py,d1
	bsr	clamp8
	move.w	d1,DR_TY(a2)
.mv:
	move.w	DR_ACC(a2),d0		; D6 = whole pixels to go this frame (20ths saved up
	add.w	dspeed,d0		; / 20); the rest is kept
	moveq	#0,d6
.dv:
	cmp.w	#20,d0
	blo	.dd
	sub.w	#20,d0
	addq.w	#1,d6
	bra	.dv
.dd:
	move.w	d0,DR_ACC(a2)
	tst.w	d6
	beq	.col
	subq.w	#1,d6
.st:
	move.w	R_X(a2),d0
	cmp.w	DR_TX(a2),d0
	beq	.sy
	blt	.xp
	subq.w	#1,R_X(a2)
	bra	.sy
.xp:
	addq.w	#1,R_X(a2)
.sy:
	move.w	R_Y(a2),d0
	cmp.w	DR_TY(a2),d0
	beq	.at
	blt	.yp
	subq.w	#1,R_Y(a2)
	bra	.at
.yp:
	addq.w	#1,R_Y(a2)
.at:
	move.w	R_X(a2),d0
	cmp.w	DR_TX(a2),d0
	bne	.ns
	move.w	R_Y(a2),d0
	cmp.w	DR_TY(a2),d0
	bne	.ns
	bsr	choose
.ns:
	dbra	d6,.st
.col:
	cmp.w	#ST_PLAY,state		; did it reach the tank?
	bne	.n
	tst.w	invuln
	bne	.n
	move.w	R_X(a2),d0
	sub.w	px,d0
	bpl	.c1
	neg.w	d0
.c1:
	cmp.w	#12,d0
	bhs	.n
	move.w	R_Y(a2),d0
	sub.w	py,d0
	bpl	.c2
	neg.w	d0
.c2:
	cmp.w	#12,d0
	bhs	.n
	clr.w	(a2)
	move.w	R_X(a2),d0
	move.w	R_Y(a2),d1
	moveq	#0,d4
	bsr	boom
	bsr	playerdie
.n:
	lea	16(a2),a2
	dbra	d7,.d
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; D1 kept between D0 - 8 and D0 + 8
clamp8:
	move.l	d0,-(sp)
	subq.w	#8,d0
	cmp.w	d0,d1
	bge	.a
	move.w	d0,d1
.a:
	add.w	#16,d0
	cmp.w	d0,d1
	ble	.b
	move.w	d0,d1
.b:
	move.l	(sp)+,d0
	rts

; drone A2 has got where it was going: where next? To the middle of its cell, then on
; to a neighbouring cell closer to the tank (or any way out, if there's none)
choose:
	movem.l	d0-d7/a0-a6,-(sp)
	bsr	dronecell
	cmp.w	#ST_PLAY,state
	bne	.nc
	cmp.w	pcx,d4
	bne	.nc
	cmp.w	pcy,d5
	beq	.x			; (in the tank's cell: upd_drones steers it)
.nc:
	move.w	d4,d0
	bsr	cellhome
	move.w	d0,d2
	move.w	d5,d0
	bsr	cellhome
	move.w	d0,d3
	cmp.w	R_X(a2),d2
	bne	.home
	cmp.w	R_Y(a2),d3
	beq	.pick
.home:
	move.w	d2,DR_TX(a2)
	move.w	d3,DR_TY(a2)
	bra	.x
.pick:
	lea	dist,a3
	move.w	d5,d0
	lsl.w	#5,d0
	add.w	d4,d0
	move.b	(a3,d0.w),d6		; D6 = how far this cell is
	bsr	randb
	and.w	#3,d0
	move.w	d0,cstart		; (start at a random direction)
	moveq	#0,d2
.p1:
	move.w	cstart,d7
	add.w	d2,d7
	and.w	#3,d7
	bsr	canpass
	beq	.p1n
	move.w	d1,d3
	lsl.w	#5,d3
	add.w	d0,d3
	move.b	(a3,d3.w),d3
	cmp.b	d6,d3
	blo	.go
.p1n:
	addq.w	#1,d2
	cmp.w	#4,d2
	blo	.p1
	moveq	#0,d2
.p2:
	move.w	cstart,d7
	add.w	d2,d7
	and.w	#3,d7
	bsr	canpass
	bne	.go
	addq.w	#1,d2
	cmp.w	#4,d2
	blo	.p2
	bra	.x
.go:
	bsr	cellhome
	move.w	d0,DR_TX(a2)
	move.w	d1,d0
	bsr	cellhome
	move.w	d0,DR_TY(a2)
.x:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; every spawnper frames a hive lets a drone out (while there are fewer than maxdrones)
upd_hives:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	hives,a2
	moveq	#NHIVES-1,d7
.h:
	tst.w	(a2)
	beq	.n
	subq.w	#1,HV_TIMER(a2)
	bne	.n
	move.w	spawnper,HV_TIMER(a2)
	move.w	ndrones,d0
	cmp.w	maxdrones,d0
	bhs	.n
	bsr	spawn
.n:
	lea	16(a2),a2
	dbra	d7,.h
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; a drone comes out of hive A2 into a neighbouring cell it can get to
spawn:
	movem.l	d0-d7/a0-a6,-(sp)
	move.w	R_X(a2),d4
	move.w	R_Y(a2),d5
	bsr	randb
	and.w	#3,d0
	move.w	d0,d6
	moveq	#0,d2
.k:
	move.w	d6,d7
	add.w	d2,d7
	and.w	#3,d7
	bsr	canpass
	bne	.ok
	addq.w	#1,d2
	cmp.w	#4,d2
	blo	.k
	bra	.x
.ok:
	lea	drones,a3
	moveq	#NDRONES-1,d7
.f:
	tst.w	(a3)
	beq	.got
	lea	16(a3),a3
	dbra	d7,.f
	bra	.x
.got:
	move.w	#1,R_ACT(a3)
	bsr	cellhome
	move.w	d0,R_X(a3)
	move.w	d0,DR_TX(a3)
	move.w	d0,d2
	move.w	d1,d0
	bsr	cellhome
	move.w	d0,R_Y(a3)
	move.w	d0,DR_TY(a3)
	clr.w	DR_ACC(a3)
	addq.w	#1,ndrones
	move.w	d0,d1
	move.w	d2,d0
	bsr	spark
	movem.l	d0/d2,-(sp)
	move.w	d0,d2
	addq.w	#8,d2
	moveq	#SFX_SPAWN,d0
	bsr	sfxat
	movem.l	(sp)+,d0/d2
.x:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; ---- effects ---------------------------------------------------------------------------------

; a small flash at D0, D1 (the top left of its picture)
spark:
	movem.l	d2-d4,-(sp)
	moveq	#S_EXPL,d2
	moveq	#2,d3
	moveq	#0,d4
	bsr	addeffect
	movem.l	(sp)+,d2-d4
	rts

; an explosion at D0, D1, starting in D4 frames
boom:
	movem.l	d2-d3,-(sp)
	moveq	#S_EXPL,d2
	moveq	#6,d3
	bsr	addeffect
	movem.l	(sp)+,d2-d3
	rts

; an effect at D0, D1: pictures D2 to D2 + D3 - 1, 3 frames each, after D4 frames
addeffect:
	movem.l	d4-d5/a0,-(sp)
	lea	effects,a0
	moveq	#NEFFECTS-1,d5
.f:
	tst.w	(a0)
	beq	.g
	lea	16(a0),a0
	dbra	d5,.f
	bra	.x
.g:
	move.w	#1,R_ACT(a0)
	move.w	d0,R_X(a0)
	move.w	d1,R_Y(a0)
	neg.w	d4
	move.w	d4,EF_T(a0)
	move.w	d2,EF_F0(a0)
	move.w	d3,EF_N(a0)
.x:
	movem.l	(sp)+,d4-d5/a0
	rts

upd_effects:
	movem.l	d0-d1/a0,-(sp)
	lea	effects,a0
	moveq	#NEFFECTS-1,d0
.e:
	tst.w	(a0)
	beq	.n
	addq.w	#1,EF_T(a0)
	move.w	EF_N(a0),d1
	mulu	#3,d1
	cmp.w	EF_T(a0),d1
	bgt	.n
	clr.w	(a0)
.n:
	lea	16(a0),a0
	dbra	d0,.e
	movem.l	(sp)+,d0-d1/a0
	rts


; ---- sound -----------------------------------------------------------------------------------

; effect D0 from x = D2 in the maze: panned to where it is on the screen (keeps D0-D7)
sfxat:
	movem.l	d1-d2,-(sp)
	sub.w	camx,d2
	sub.w	#240,d2			; -240 (the left edge) .. 240 (the right)
	cmp.w	#-255,d2
	bge	.l
	move.w	#-255,d2
.l:
	cmp.w	#255,d2
	ble	.r
	move.w	#255,d2
.r:
	asl.w	#7,d2
	move.w	d2,d1
	bsr	sfx_play
	movem.l	(sp)+,d1-d2
	rts

	include	"../audio/snddrv68.i"

; ---- drawing the frame ---------------------------------------------------------------------

; the frame: the tile layer shows the maze where the view is (the hardware scrolls it, so
; nothing is drawn for that), the hives glow, the sprites move, the messages and the
; status bar
render:
	movem.l	d0-d7/a0-a6,-(sp)
	bsr	vsync			; (the changes go in between two of the console's frames)
	bsr	camera
	move.w	d0,camx
	move.w	d1,camy
	lea	layerd+6,a0		; the layer's scroll position
	bsr	stle16
	move.w	d1,d0
	lea	layerd+8,a0
	bsr	stle16
	bsr	bannerid
	move.w	d0,d7			; D7 = the message that should show
	cmp.w	lastbanner,d7
	beq	.sb
	move.w	#1,redraw		; it changed: the old one goes
.sb:
	tst.w	redraw
	beq	.nr
	bsr	clearplay		; nothing over the maze
	clr.w	redraw
	move.w	d7,d0
	bsr	drawbanner		; (then the message, if there is one)
	move.w	d7,lastbanner
.nr:
	move.w	frame,d0		; the hives glow on and off
	and.w	#7,d0
	bne	.spr
	bsr	hiveglow
.spr:
	bsr	sprites
	bsr	drawstatus
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; D0, D1 = where the view should be: the tank in the middle, but not past the maze's edges
camera:
	move.w	px,d0
	sub.w	#240-8,d0
	bpl	.a
	moveq	#0,d0
.a:
	cmp.w	#1024-480,d0
	ble	.b
	move.w	#1024-480,d0
.b:
	move.w	py,d1
	sub.w	#128-8,d1
	bpl	.c
	moveq	#0,d1
.c:
	cmp.w	#1024-VIEWH,d1
	ble	.d
	move.w	#1024-VIEWH,d1
.d:
	rts

; the playfield's video memory all the see-through color: the tile layer shows
clearplay:
	movem.l	d0-d4,-(sp)
	moveq	#0,d0
	moveq	#0,d1
	move.w	#480,d2
	move.w	#VIEWH,d3
	move.w	#KEYCOLOR,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

; tile D2 at column D0, row D1 of the maze (the layer shows it at once); the cells
; around it can be got to differently now
settile:
	bsr	setmap
	bra	cellsaround

; the hives glow: every 8 frames their tiles change between the two pictures
hiveglow:
	movem.l	d0-d3/d7/a0/a2,-(sp)
	moveq	#T_HIVE,d3
	btst	#3,frame+1
	beq	.b
	addq.w	#4,d3
.b:
	lea	hives,a2
	moveq	#NHIVES-1,d7
	lea	mul3,a0
.h:
	tst.w	(a2)
	beq	.n
	move.w	R_X(a2),d0
	add.w	d0,d0
	move.w	(a0,d0.w),d0
	addq.w	#1,d0
	move.w	R_Y(a2),d1
	add.w	d1,d1
	move.w	(a0,d1.w),d1
	addq.w	#1,d1
	move.w	d3,d2
	bsr	setmap
	addq.w	#1,d0
	addq.w	#1,d2
	bsr	setmap
	subq.w	#1,d0
	addq.w	#1,d1
	addq.w	#1,d2
	bsr	setmap
	addq.w	#1,d0
	addq.w	#1,d2
	bsr	setmap
.n:
	lea	16(a2),a2
	dbra	d7,.h
	movem.l	(sp)+,d0-d3/d7/a0/a2
	rts

; the word D0 at A0, low byte first
stle16:
	move.w	d0,-(sp)
	move.b	d0,(a0)
	lsr.w	#8,d0
	move.b	d0,1(a0)
	move.w	(sp)+,d0
	rts

; the address D0.L at A0, low byte first, in 4 bytes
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

; the tile layer's parameter block (off for now; newlevel turns it on): the maze (map, 64 x
; 64 tiles of gfx_tiles, 16 x 16), across the playfield (rows 0 to VIEWH - 1), under the
; video memory, which is KEYCOLOR where nothing is drawn over the maze
layerinit:
	movem.l	d0/a0,-(sp)
	lea	layerd,a0
	clr.b	(a0)			; off
	move.b	#16,1(a0)		; 16 x 16 tiles
	move.w	#64,d0			; a map of 64 x 64
	lea	2(a0),a0
	bsr	stle16
	lea	2(a0),a0
	bsr	stle16
	moveq	#0,d0			; scrolled to 0, 0
	lea	2(a0),a0
	bsr	stle16
	lea	2(a0),a0
	bsr	stle16
	lea	2(a0),a0		; rows 0 to VIEWH - 1
	bsr	stle16
	move.w	#VIEWH,d0
	lea	2(a0),a0
	bsr	stle16
	move.l	#map,d0
	lea	2(a0),a0
	bsr	stle32
	move.l	#gfx_tiles,d0
	lea	4(a0),a0
	bsr	stle32
	move.w	#KEYCOLOR,d0
	lea	4(a0),a0
	bsr	stle16
	move.l	#layerd,d0		; IO_GR_LAYER = it
	lea	IO_GR_LAYER,a0
	move.b	d0,(a0)
	lsr.l	#8,d0
	move.b	d0,1(a0)
	lsr.l	#8,d0
	move.b	d0,2(a0)
	clr.b	3(a0)
	movem.l	(sp)+,d0/a0
	rts

; ---- the sprites ---------------------------------------------------------------------------

; the sprite table: NSLOTS sprites one after another, all hidden; each points at its
; picture (+1 bit 6) rather than holding it; then the sprites on
sprinit:
	movem.l	d0-d2/a0-a3,-(sp)
	lea	SPRTAB,a0
	move.b	#NSLOTS,(a0)
	clr.b	1(a0)
	lea	2(a0),a1
	lea	slotptr,a2
	lea	slotimg,a3
	moveq	#0,d0
.s:
	move.l	a1,(a2)+
	move.w	#-1,(a3)+		; (no picture yet)
	move.b	#16,(a1)		; size
	clr.b	1(a1)			; hidden
	move.b	#1,2(a1)		; copied, not XORed
	clr.b	3(a1)
	clr.l	4(a1)			; x, y
	move.l	a1,d1			; the next one (0 after the last)
	add.l	#SPRSIZE,d1
	cmp.w	#NSLOTS-1,d0
	bne	.n
	moveq	#0,d1
.n:
	ror.w	#8,d1			; (low byte first)
	swap	d1
	ror.w	#8,d1
	move.l	d1,8(a1)
	move.w	#(KEYCOLOR>>8)|((KEYCOLOR&$ff)<<8),12(a1)
	clr.l	14(a1)			; (where the picture is)
	adda.w	#SPRSIZE,a1
	addq.w	#1,d0
	cmp.w	#NSLOTS,d0
	blo	.s
	move.l	#SPRTAB,d0		; where the table is (low byte first)
	move.b	d0,IO_GR_SPRITE_TABLE
	lsr.l	#8,d0
	move.b	d0,IO_GR_SPRITE_TABLE+1
	lsr.l	#8,d0
	move.b	d0,IO_GR_SPRITE_TABLE+2
	move.b	#0,IO_GR_SPRITE_TABLE+3
	move.b	#$80,IO_GR_SPRITES_ON
	movem.l	(sp)+,d0-d2/a0-a3
	rts

; sprite slot D0 shows picture D1 (S_; -1 hides it) at D2, D3 of the screen. A sprite
; that would reach the status bar or is off the view is hidden. A new picture is just
; its address (and size) in the slot: nothing is copied
setspr:
	movem.l	d0-d4/a0-a1,-(sp)
	lea	slotptr,a0
	move.w	d0,d4
	lsl.w	#2,d4
	move.l	(a0,d4.w),a0
	tst.w	d1
	bmi	.hide
	cmp.w	#-16,d2
	ble	.hide
	cmp.w	#480,d2
	bge	.hide
	cmp.w	#-16,d3
	ble	.hide
	cmp.w	#VIEWH-16,d3
	bgt	.hide
	move.w	d2,d4
	ror.w	#8,d4
	move.w	d4,4(a0)
	move.w	d3,d4
	ror.w	#8,d4
	move.w	d4,6(a0)
	lea	slotimg,a1
	move.w	d0,d4
	add.w	d4,d4
	cmp.w	(a1,d4.w),d1
	beq	.on
	move.w	d1,(a1,d4.w)
	cmp.w	#S_SHELL,d1		; a new picture: where it is
	bne	.big
	move.b	#8,(a0)
	move.l	#gfx_shell,d4
	bra	.pt
.big:
	move.b	#16,(a0)
	moveq	#0,d4
	move.w	d1,d4
	lsl.l	#8,d4
	add.l	d4,d4
	add.l	#gfx_sprites,d4
.pt:
	ror.w	#8,d4			; (low byte first)
	swap	d4
	ror.w	#8,d4
	move.l	d4,14(a0)
.on:
	move.b	#$c0,1(a0)		; shown, its picture where +14 says
	bra	.x
.hide:
	clr.b	1(a0)
.x:
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; every slot hidden
hideall:
	movem.l	d0-d1,-(sp)
	moveq	#NSLOTS-1,d0
	moveq	#-1,d1
.h:
	bsr	setspr
	dbra	d0,.h
	movem.l	(sp)+,d0-d1
	rts

; the sprites for this frame: the tank, the shells, the drones, the explosions
sprites:
	movem.l	d0-d7/a0-a2,-(sp)
	moveq	#SL_TANK,d0		; the tank (blinking while it's safe), unless it has
	moveq	#-1,d1			; blown up
	cmp.w	#ST_DYING,state
	beq	.t
	cmp.w	#ST_OVER,state
	beq	.t
	tst.w	invuln
	beq	.tv
	btst	#1,frame+1
	beq	.t
.tv:
	move.w	pdir,d1
	add.w	#S_TANK,d1
.t:
	move.w	px,d2
	sub.w	camx,d2
	move.w	py,d3
	sub.w	camy,d3
	bsr	setspr
	lea	shells,a2		; the shells (8 x 8: their middle is 4, 4)
	moveq	#SL_SHELL,d0
.s:
	moveq	#-1,d1
	tst.w	(a2)
	beq	.s1
	moveq	#S_SHELL,d1
.s1:
	move.w	R_X(a2),d2
	subq.w	#4,d2
	sub.w	camx,d2
	move.w	R_Y(a2),d3
	subq.w	#4,d3
	sub.w	camy,d3
	bsr	setspr
	lea	16(a2),a2
	addq.w	#1,d0
	cmp.w	#SL_SHELL+NSHELLS,d0
	blo	.s
	lea	drones,a2		; the drones
	moveq	#SL_DRONE,d0
	moveq	#0,d7
.d:
	moveq	#-1,d1
	tst.w	(a2)
	beq	.d1
	move.w	frame,d1
	lsr.w	#2,d1
	add.w	d7,d1
	and.w	#3,d1
	addq.w	#S_DRONE,d1
.d1:
	move.w	R_X(a2),d2
	sub.w	camx,d2
	move.w	R_Y(a2),d3
	sub.w	camy,d3
	bsr	setspr
	lea	16(a2),a2
	addq.w	#1,d0
	addq.w	#1,d7
	cmp.w	#NDRONES,d7
	blo	.d
	lea	effects,a2		; the explosions
	moveq	#SL_EFFECT,d0
.e:
	moveq	#-1,d1
	tst.w	(a2)
	beq	.e1
	move.w	EF_T(a2),d1
	bmi	.e0
	ext.l	d1
	divu	#3,d1
	add.w	EF_F0(a2),d1
	bra	.e1
.e0:
	moveq	#-1,d1			; (not started yet)
.e1:
	move.w	R_X(a2),d2
	sub.w	camx,d2
	move.w	R_Y(a2),d3
	sub.w	camy,d3
	bsr	setspr
	lea	16(a2),a2
	addq.w	#1,d0
	cmp.w	#SL_EFFECT+NEFFECTS,d0
	blo	.e
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; ---- messages and the status bar ------------------------------------------------------------

; D0 = the message that should be on the screen: 0 none, 1 LEVEL nn, 2 HIVES DESTROYED,
; 3 GAME OVER, 4 GAME OVER and PRESS SPACE
bannerid:
	moveq	#0,d0
	cmp.w	#ST_PLAY,state
	bne	.n1
	tst.w	lvlbanner
	beq	.x
	moveq	#1,d0
	bra	.x
.n1:
	cmp.w	#ST_DONE,state
	bne	.n2
	moveq	#2,d0
	bra	.x
.n2:
	cmp.w	#ST_OVER,state
	bne	.x
	moveq	#3,d0
	cmp.w	#120,timer
	bhi	.x
	moveq	#4,d0
.x:
	rts

; message D0 (bannerid) across the middle of the view
drawbanner:
	movem.l	d0-d7/a0-a6,-(sp)
	cmp.w	#1,d0
	bne	.nl
	lea	strbuf,a0		; LEVEL nn
	lea	s_level,a1
.cp:
	move.b	(a1)+,(a0)+
	bne	.cp
	subq.l	#1,a0
	moveq	#0,d0
	move.w	level,d0
	moveq	#2,d1
	bsr	putnum
	lea	strbuf,a0
	move.w	#108,d1
	move.w	#$fe6,d2
	moveq	#3,d3
	bsr	banner
	bra	.x
.nl:
	cmp.w	#2,d0
	bne	.no
	lea	s_done,a0
	moveq	#96,d1
	move.w	#$6f6,d2
	moveq	#3,d3
	bsr	banner
	lea	strbuf,a0
	lea	s_bonus,a1
.cp2:
	move.b	(a1)+,(a0)+
	bne	.cp2
	subq.l	#1,a0
	moveq	#0,d0
	move.w	level,d0
	mulu	#1000,d0
	moveq	#5,d1
	bsr	putnum
	lea	strbuf,a0
	move.w	#136,d1
	move.w	#$fe6,d2
	moveq	#2,d3
	bsr	banner
	bra	.x
.no:
	cmp.w	#3,d0
	blo	.x
	move.w	d0,d7
	lea	s_over,a0
	moveq	#96,d1
	move.w	#$f53,d2
	moveq	#4,d3
	bsr	banner
	cmp.w	#4,d7
	bne	.x
	lea	s_space,a0
	move.w	#146,d1
	move.w	#$fff,d2
	moveq	#2,d3
	bsr	banner
.x:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; text A0 across the middle at row D1, color D2, size D3, with a black shadow
banner:
	movem.l	d0-d2,-(sp)
	moveq	#2,d0
	addq.w	#2,d1
	move.w	d2,-(sp)
	moveq	#0,d2
	bsr	ctextat
	move.w	(sp)+,d2
	moveq	#0,d0
	subq.w	#2,d1
	bsr	ctextat
	movem.l	(sp)+,d0-d2
	rts

; the status bar: score, tanks left, level, hives left (drawn when one of them changes)
drawstatus:
	movem.l	d0-d7/a0-a6,-(sp)
	tst.w	statusdirty
	bne	.draw
	move.l	score,d0
	cmp.l	shownscore,d0
	bne	.draw
	move.w	lives,d0
	cmp.w	shownlives,d0
	bne	.draw
	move.w	level,d0
	cmp.w	shownlevel,d0
	bne	.draw
	move.w	hivesleft,d0
	cmp.w	shownhives,d0
	beq	.x
.draw:
	clr.w	statusdirty
	move.l	score,shownscore
	move.w	lives,shownlives
	move.w	level,shownlevel
	move.w	hivesleft,shownhives
	moveq	#0,d0
	move.w	#VIEWH,d1
	move.w	#480,d2
	moveq	#16,d3
	move.w	#$112,d4
	bsr	fillrect
	moveq	#1,d3
	move.w	#$346,d4
	bsr	fillrect
	move.w	#VIEWH,d1
	move.w	#$8ac,d2
	moveq	#2,d3
	lea	s_score,a0
	moveq	#6,d0
	bsr	drawtext
	lea	s_lives,a0
	move.w	#6+13*12,d0
	bsr	drawtext
	lea	s_lvl,a0
	move.w	#6+21*12,d0
	bsr	drawtext
	lea	s_hives,a0
	move.w	#6+30*12,d0
	bsr	drawtext
	move.w	#$fe6,d2
	lea	numbuf,a0
	move.l	score,d0
	moveq	#6,d1
	bsr	putnum
	move.w	#VIEWH,d1
	move.w	#6+6*12,d0
	bsr	drawtext
	moveq	#0,d0
	move.w	lives,d0
	moveq	#1,d1
	bsr	putnum
	move.w	#VIEWH,d1
	move.w	#6+19*12,d0
	bsr	drawtext
	moveq	#0,d0
	move.w	level,d0
	moveq	#2,d1
	bsr	putnum
	move.w	#VIEWH,d1
	move.w	#6+27*12,d0
	bsr	drawtext
	moveq	#0,d0
	move.w	hivesleft,d0
	moveq	#2,d1
	bsr	putnum
	move.w	#VIEWH,d1
	move.w	#6+36*12,d0
	bsr	drawtext
.x:
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; the whole maze, 4 x 4 pixels a tile, with the drones and the tank
drawmap:
	movem.l	d0-d7/a0-a6,-(sp)
	moveq	#0,d0
	moveq	#0,d1
	move.w	#112,d2
	move.w	#VIEWH,d3
	moveq	#0,d4
	bsr	fillrect
	move.w	#112+256,d0
	bsr	fillrect
	lea	map,a2
	lea	maptab,a3
	moveq	#4,d2
	moveq	#4,d3
	moveq	#0,d1			; D1 = y, D0 = x
.y:
	move.w	#112,d0
.x:
	moveq	#0,d5
	move.b	(a2)+,d5
	cmp.w	#T_HIVE,d5
	blo	.t
	move.w	#$f31,d4
	btst	#3,mapblink+1
	beq	.f
	move.w	#$ff4,d4
	bra	.f
.t:
	add.w	d5,d5
	move.w	(a3,d5.w),d4
.f:
	bsr	fillrect
	addq.w	#4,d0
	cmp.w	#112+256,d0
	blo	.x
	addq.w	#4,d1
	cmp.w	#256,d1
	blo	.y
	bsr	mapdrones
	bsr	maptank
	lea	s_map,a0
	moveq	#32,d0
	moveq	#8,d1
	move.w	#$cde,d2
	moveq	#2,d3
	bsr	drawtext
	lea	s_anykey,a0
	moveq	#14,d0
	moveq	#30,d1
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; the map's blinking parts, every 4 frames: the hives' tiles, and the tank (on: its dot;
; off: the map under it again, and any drone there). Each is drawn straight over what
; was there, so nothing else on the screen changes
mapblinks:
	movem.l	d0-d7/a0-a2,-(sp)
	move.w	mapblink,d0
	and.w	#3,d0
	bne	.x
	bsr	vsync
	lea	hives,a2
	moveq	#NHIVES-1,d7
	lea	mul3,a0
.h:
	tst.w	(a2)
	beq	.hn
	move.w	R_X(a2),d0
	add.w	d0,d0
	move.w	(a0,d0.w),d0
	addq.w	#1,d0
	move.w	R_Y(a2),d1
	add.w	d1,d1
	move.w	(a0,d1.w),d1
	addq.w	#1,d1
	bsr	maptile
	addq.w	#1,d0
	bsr	maptile
	addq.w	#1,d1
	bsr	maptile
	subq.w	#1,d0
	bsr	maptile
.hn:
	lea	16(a2),a2
	dbra	d7,.h
	btst	#2,mapblink+1
	bne	.on
	move.w	px,d0			; (its dot covers at most 2 x 2 tiles)
	lsr.w	#4,d0
	move.w	py,d1
	lsr.w	#4,d1
	bsr	maptile
	addq.w	#1,d0
	bsr	maptile
	addq.w	#1,d1
	bsr	maptile
	subq.w	#1,d0
	bsr	maptile
	bsr	mapdrones
	bra	.x
.on:
	bsr	maptank
.x:
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; tile D0, D1 of the maze as its 4 x 4 block on the map (a hive blinks red and yellow)
maptile:
	movem.l	d0-d5/a0,-(sp)
	bsr	getmap
	move.w	d2,d5
	cmp.w	#T_HIVE,d5
	blo	.t
	move.w	#$f31,d4
	btst	#3,mapblink+1
	beq	.f
	move.w	#$ff4,d4
	bra	.f
.t:
	add.w	d5,d5
	lea	maptab,a0
	move.w	(a0,d5.w),d4
.f:
	lsl.w	#2,d0
	add.w	#112,d0
	lsl.w	#2,d1
	moveq	#4,d2
	moveq	#4,d3
	bsr	fillrect
	movem.l	(sp)+,d0-d5/a0
	rts

; the drones on the map
mapdrones:
	movem.l	d0-d4/d7/a2,-(sp)
	lea	drones,a2
	moveq	#NDRONES-1,d7
	moveq	#4,d2
	moveq	#4,d3
	move.w	#$e4f,d4
.d:
	tst.w	(a2)
	beq	.dn
	move.w	R_X(a2),d0
	lsr.w	#2,d0
	add.w	#112,d0
	move.w	R_Y(a2),d1
	lsr.w	#2,d1
	bsr	fillrect
.dn:
	lea	16(a2),a2
	dbra	d7,.d
	movem.l	(sp)+,d0-d4/d7/a2
	rts

; the tank's dot on the map, in the on half of its blink
maptank:
	movem.l	d0-d4,-(sp)
	btst	#2,mapblink+1
	beq	.x
	move.w	px,d0
	lsr.w	#2,d0
	add.w	#112,d0
	move.w	py,d1
	lsr.w	#2,d1
	moveq	#4,d2
	moveq	#4,d3
	move.w	#$ff0,d4
	bsr	fillrect
.x:
	movem.l	(sp)+,d0-d4
	rts

; ---- drawing on the screen (the blitter and the character plotter do it) ---------------------

; a D2 x D3 rectangle at D0, D1, color D4 ($0RGB): the blitter fills it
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

; tile picture D0 at D1, D2: the blitter copies it from gfx_tiles (16 x 16, 32 bytes a
; row), the part on the screen
blittile:
	movem.l	d0-d3,-(sp)
	move.b	#3,IO_GR_BLIT_MODE
	ext.l	d0
	lsl.l	#8,d0
	add.l	d0,d0
	add.l	#gfx_tiles,d0
	move.b	d0,IO_GR_BLIT_SRC
	lsr.l	#8,d0
	move.b	d0,IO_GR_BLIT_SRC+1
	lsr.l	#8,d0
	move.b	d0,IO_GR_BLIT_SRC+2
	moveq	#32,d3
	IOW	d3,IO_GR_BLIT_STRIDE
	moveq	#0,d3
	IOW	d3,IO_GR_BLIT_X1
	IOW	d3,IO_GR_BLIT_Y1
	moveq	#15,d3
	IOW	d3,IO_GR_BLIT_X2
	IOW	d3,IO_GR_BLIT_Y2
	IOW	d1,IO_GR_BLIT_DX
	IOW	d2,IO_GR_BLIT_DY
	move.b	#0,IO_GR_BLIT
	movem.l	(sp)+,d0-d3
	rts

; text A0 (ending with 0) at D0, D1, color D2, D3 times the size of the font: the
; character plotter draws it (with no background), moving along as it goes
drawtext:
	movem.l	d0-d3/a0,-(sp)
	IOW	d0,IO_GR_BLIT_DX
	IOW	d1,IO_GR_BLIT_DY
	IOW	d2,IO_GR_BLIT_COLOR
	move.b	d3,IO_GR_CHAR_SCALE
	move.w	#$8000,d0		; (no background)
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
	move.l	d0,-(sp)
	moveq	#0,d0
	bsr	ctextat
	move.l	(sp)+,d0
	rts

; the same, D0 pixels right of the middle
ctextat:
	movem.l	d0-d4/a1,-(sp)
	move.l	a0,a1
	moveq	#0,d4
.l:
	tst.b	(a1)+
	beq	.e
	addq.w	#1,d4
	bra	.l
.e:
	mulu	#3,d4			; half its width: length x 6 x size / 2
	mulu	d3,d4
	neg.w	d4
	add.w	#240,d4
	add.w	d4,d0
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a1
	rts

; D0.L as D1 decimal digits at A0, ending with a 0
putnum:
	movem.l	d0-d3/a0-a1,-(sp)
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
	blo	.w
	sub.l	d2,d0
	addq.b	#1,d3
	bra	.s
.w:
	move.b	d3,(a0)+
	dbra	d1,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d3/a0-a1
	rts

; ---- tables ----------------------------------------------------------------------------------

pow10:		dc.l	100000,10000,1000,100,10,1
dirx:		dc.w	0,1,1,1,0,-1,-1,-1		; the tank's 8 directions
diry:		dc.w	-1,-1,0,1,1,1,0,-1
cdx:		dc.w	0,1,0,-1			; a cell's 4 neighbours
cdy:		dc.w	-1,0,1,0
mul3:		dc.w	0,3,6,9,12,15,18,21,24,27,30,33,36,39,42,45,48,51,54,57,60,63
maptab:		dc.w	$234,$234,$79b,$b72,$831,$123	; the map's colors for tiles 0-5
bands:		dc.w	$002,$003,$103,$104,$204,$214,$213,$313	; the title's background
		dc.w	$312,$412,$411,$401,$301,$201,$101,$001
; the two tiles of the wall between a cell (whose top left wall tile is 3 x column,
; 3 x row) and its neighbour above, right, below, left: column, row offsets
passtab:	dc.b	1,0,2,0, 3,1,3,2, 1,3,2,3, 0,1,0,2
div3:		; a tile's cell: column / 3, at most 20
	dc.b	0,0,0,1,1,1,2,2,2,3,3,3,4,4,4,5,5,5,6,6,6,7,7,7,8,8,8,9,9,9
	dc.b	10,10,10,11,11,11,12,12,12,13,13,13,14,14,14,15,15,15,16,16,16
	dc.b	17,17,17,18,18,18,19,19,19,20,20,20,20,20

s_title:	dc.b	"IRON WARREN",0
s_help1:	dc.b	"LEFT/RIGHT TURN   UP/DOWN SPEED",0
s_help2:	dc.b	"SPACE FIRE  M MAP  P PAUSE  Q QUIT",0
s_help3:	dc.b	"BLAST EVERY HIVE IN THE WARREN",0
s_high:		dc.b	"HIGH SCORE "
numbuf:		dc.b	"000000",0
s_press:	dc.b	"PRESS SPACE TO START",0
s_paused:	dc.b	"PAUSED",0
s_level:	dc.b	"LEVEL ",0
s_done:		dc.b	"HIVES DESTROYED!",0
s_bonus:	dc.b	"BONUS ",0
s_over:		dc.b	"GAME OVER",0
s_space:	dc.b	"PRESS SPACE",0
s_score:	dc.b	"SCORE",0
s_lives:	dc.b	"TANKS",0
s_lvl:		dc.b	"LEVEL",0
s_hives:	dc.b	"HIVES",0
s_map:		dc.b	"MAP",0
s_anykey:	dc.b	"ANY KEY",0
	even

	include	"warrengfx.i"
	include	"warrensnd.i"

; ---- variables ---------------------------------------------------------------------------------

	even
score:		dc.l	0
lastticks:	dc.w	0		; IO_TICKS when the last frame began
lastpcx:	dc.w	0		; the tank's cell at the last bfs
lastpcy:	dc.w	0
bfsdirty:	dc.w	0		; a crate or a hive went: bfs again
	even
dmat:		ds.b	16		; (dmafill) the DMA parameter block
layerd:		ds.b	24		; the tile layer's parameter block (layerinit)
hiscore:	dc.l	0
nextlife:	dc.l	0		; the score that gives a tank more
state:		dc.w	0		; ST_
timer:		dc.w	0		; frames left in ST_DYING, ST_DONE, ST_OVER
frame:		dc.w	0		; frames since the level began
lives:		dc.w	0
level:		dc.w	0
px:		dc.w	0		; the tank: top left of its picture, in the maze
py:		dc.w	0
pdir:		dc.w	0		; 0-7, up then clockwise
pspeed:		dc.w	0		; -1 to 3
invuln:		dc.w	0		; frames it's safe for
cooldown:	dc.w	0		; frames until it can fire
pcx:		dc.w	0		; its cell
pcy:		dc.w	0
camx:		dc.w	0		; the view's top left, in the maze
camy:		dc.w	0
startcx:	dc.w	0		; the cell the tank starts in
startcy:	dc.w	0
nhives:		dc.w	0
hivesleft:	dc.w	0
spawnper:	dc.w	0		; frames between a hive's drones
maxdrones:	dc.w	0
dspeed:		dc.w	0		; a drone's speed, twentieths of a pixel a frame
ndrones:	dc.w	0
lvlbanner:	dc.w	0		; frames LEVEL nn still shows
gonext:		dc.w	0		; (for the main loop) on to the next level
goover:		dc.w	0		; back to the title
quitreq:	dc.w	0		; Q: back to the title
tblink:		dc.w	0		; frames on the title screen
mapblink:	dc.w	0
cstart:		dc.w	0
stackp:		dc.w	0
oldmode:	dc.b	0
nbdirs:		dc.b	0,0,0,0
strbuf:		ds.b	32
	even
redraw:		dc.w	0		; draw the whole view next frame
lastbanner:	dc.w	0		; the message on the screen (bannerid)
statusdirty:	dc.w	0		; draw the status bar next frame
shownscore:	dc.l	0		; what the status bar shows
shownlives:	dc.w	0
shownlevel:	dc.w	0
shownhives:	dc.w	0
slotptr:	ds.l	NSLOTS		; each sprite slot's address
slotimg:	ds.w	NSLOTS		; the picture in each slot (-1: none)
tables:
shells:		ds.b	NSHELLS*16	; (respawn clears the shells and the drones together)
drones:		ds.b	NDRONES*16
hives:		ds.b	NHIVES*16
effects:	ds.b	NEFFECTS*16
tablesend:
map:		ds.b	64*64		; the maze: a tile number each, row by row
dist:		ds.b	32*32		; a cell's distance from the tank: row x 32 + column
cellopen:	ds.b	32*32		; the walls each cell can be left by (cellsall)
visited:	ds.b	32*32		; (genmaze)
queuex:		ds.b	512		; (bfs)
queuey:		ds.b	512
stackx:		ds.b	512		; (genmaze)
stacky:		ds.b	512

	org	$34000			; the sounds (warrensnd.py)
	incbin	"warrensnd.bin"
