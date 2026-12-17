; walk3d68.s - Walk3D, a walk through a small 3D maze, for the 68000: the demonstration of
; the 3D hardware's stage 1 (docs/3d.md). walk3d816.a is the same for the 65816.
;
; Load it at $20000 and run it: ./bload -a 20000h walk3d/walk3d68.bin, then G 20000.
; Video mode 6. W A S D or the arrows walk and turn, Shift runs, Space opens and closes a
; door or pushes a loose stone, M turns mouse look on and off, Q quits.
;
; Everything is drawn by the 3D hardware from the command list walk3dgen.py built
; (FRAMELIST, in walk3dgfx.bin at $30000): RAYCAST draws the walls, the floor and the
; ceiling, SPRITE the lamps, barrels and pillars. Each frame the program only reads the
; keys, moves the player through the grid with GRIDMOVE, works the doors and push walls
; (bytes in the slide map and the map), puts the camera in the list and runs it, then
; flips the page at the console's next frame.

DATA		equ	$30000
	include	"walk3dgfx.i"

IO_KEYQ_SIZE	equ	$dffc00
IO_KEYQ_WAITING	equ	$dffc01
IO_KEYQ_DEQUEUE	equ	$dffc02
IO_KEYQ_CLEAR	equ	$dffc03
IO_CON_CLS	equ	$dffc10
IO_CON_CHAROUT	equ	$dffc12
IO_CON_CURSORH	equ	$dffc14
IO_CON_CURSORV	equ	$dffc15
IO_VIEWPAGE	equ	$dffc18
IO_DRAWPAGE	equ	$dffc19
IO_VIDMODE	equ	$dffc20
IO_VIDCONSOLE	equ	$dffc23
IO_TICKS	equ	$dffc24
IO_GR_BLIT_DX	equ	$dffc7a
IO_GR_BLIT_DY	equ	$dffc7c
IO_GR_SPRITES_ON equ	$dffc7e
IO_GR_LAYER	equ	$dffc84
IO_GR_BLIT_COLOR equ	$dffc8d
IO_GR_CHAR	equ	$dffc8f
IO_GR_CHAR_SCALE equ	$dffc9a
IO_GR_CHAR_BG	equ	$dffc9b
IO_G3_LIST	equ	$dffe00
IO_G3_GO	equ	$dffe03
IO_FX_OP	equ	$dffe10
IO_FX_A		equ	$dffe14
IO_FX_B		equ	$dffe18
IO_FX_R		equ	$dffe20
IO_MOUSE_REL	equ	$dffe30
IO_MOUSE_DX	equ	$dffe31
IO_MOUSE_TAKE	equ	$dffe36
IO_VID_FLIP	equ	$dffe3a
IO_KEYMAP	equ	$dffe40
IO_KEYMAP_OK	equ	$dffe60

; keys in the key map (USB HID codes)
K_A		equ	$04
K_D		equ	$07
K_M		equ	$10
K_Q		equ	$14
K_S		equ	$16
K_W		equ	$1a
K_SPACE		equ	$2c
K_RIGHT		equ	$4f
K_LEFT		equ	$50
K_DOWN		equ	$51
K_UP		equ	$52
K_LSHIFT	equ	$e1
K_RSHIFT	equ	$e5

TURNRATE	equ	300		; binary angle steps a tick (60 ticks a second)
WALKRATE	equ	$0d00		; 16.16 cells a tick: 3 a second
RUNRATE		equ	$1a00		; and running, 6
QTURN		equ	2048		; a turn key without the key map: 1/32 of a turn
MOUSETURN	equ	12		; binary angle steps a mouse pixel (about 0.07 degrees)
USEREACH	equ	$1c000		; 1.75: how far Space reaches
DOORRATE	equ	8		; slide steps a tick: a door opens in half a second
PUSHRATE	equ	3		; a push wall moves a cell in 1.4 seconds
NMOVERS		equ	8		; doors and push walls moving at once
MV_KIND		equ	0		; a mover: 0 free, 1 a door, 2 a push wall
MV_DIR		equ	1		; a door: 1 opening, -1 closing; a push wall: 0-3
MV_CELL		equ	2		; the cell (y x MAPW + x)
MV_PROG		equ	4		; a push wall: how far it is into its move (0-255)
MV_LEFT		equ	6		; a push wall: the cells it still goes
MV_SIZE		equ	8

; a long between big endian (the 68000's) and little endian (the hardware's)
	macro	LEL
	ror.w	#8,\1
	swap	\1
	ror.w	#8,\1
	endm

; Z clear while the key is held
	macro	KEYDOWN
	btst	#((\1)&7),IO_KEYMAP+((\1)>>3)
	endm

; IO_G3_LIST = the list at \1 (uses d0)
	macro	SETLIST
	move.l	#\1,d0
	move.b	d0,IO_G3_LIST
	lsr.l	#8,d0
	move.b	d0,IO_G3_LIST+1
	lsr.l	#8,d0
	move.b	d0,IO_G3_LIST+2
	endm

	org	$20000

start:
	movem.l	d0-d7/a0-a6,-(sp)
	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	clr.b	IO_GR_SPRITES_ON
	clr.l	IO_GR_LAYER
	move.b	d0,IO_KEYQ_CLEAR
	; where the walk starts: the camera walk3dgen.py put in the list
	move.l	L_CAMERA+4,d0
	LEL	d0
	move.l	d0,posx
	move.l	L_CAMERA+8,d0
	LEL	d0
	move.l	d0,posy
	move.w	L_CAMERA+16,d0
	ror.w	#8,d0
	move.w	d0,yaw
	lea	movers,a0
	moveq	#NMOVERS*MV_SIZE/4-1,d0
.clr	clr.l	(a0)+
	dbra	d0,.clr
	clr.b	prevuse
	clr.b	prevm
	move.b	#1,back			; draw on page 1 while 0 is shown
	clr.b	IO_VIEWPAGE
	bsr	getticks
	move.w	d0,lastticks

loop:
	; the time since the last frame, in ticks (at most 8)
	bsr	getticks
	move.w	d0,d1
	sub.w	lastticks,d1
	move.w	d0,lastticks
	cmp.w	#8,d1
	bls.s	.dtok
	moveq	#8,d1
.dtok	move.w	d1,dt
	clr.w	turn
	clr.w	fwd
	clr.w	strafe
	clr.b	use
	clr.b	togglem
	clr.b	run
	tst.b	IO_KEYMAP_OK
	bpl	queue			; (no key map: tconsole, nconsole)
	; the keys held
	KEYDOWN	K_LEFT
	beq.s	.k1
	addq.w	#1,turn
.k1	KEYDOWN	K_RIGHT
	beq.s	.k2
	subq.w	#1,turn
.k2	KEYDOWN	K_W
	bne.s	.k3
	KEYDOWN	K_UP
	beq.s	.k4
.k3	addq.w	#1,fwd
.k4	KEYDOWN	K_S
	bne.s	.k5
	KEYDOWN	K_DOWN
	beq.s	.k6
.k5	subq.w	#1,fwd
.k6	KEYDOWN	K_D
	beq.s	.k7
	addq.w	#1,strafe
.k7	KEYDOWN	K_A
	beq.s	.k8
	subq.w	#1,strafe
.k8	KEYDOWN	K_LSHIFT
	bne.s	.k9
	KEYDOWN	K_RSHIFT
	beq.s	.k10
.k9	st	run
.k10	KEYDOWN	K_SPACE			; Space and M: the moment they go down
	sne	d0
	move.b	prevuse,d1
	move.b	d0,prevuse
	not.b	d1
	and.b	d1,d0
	move.b	d0,use
	KEYDOWN	K_M
	sne	d0
	move.b	prevm,d1
	move.b	d0,prevm
	not.b	d1
	and.b	d1,d0
	move.b	d0,togglem
	KEYDOWN	K_Q
	bne	quit
	move.b	d0,IO_KEYQ_CLEAR	; (the characters aren't wanted)
	bra	inputdone

; without a key map, each key in the queue is a tenth of a second's step
queue:
	tst.b	IO_KEYQ_SIZE
	beq	inputdone
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	move.w	#6,dt
	cmp.b	#'A',d0
	blo.s	.q0
	cmp.b	#'Z',d0
	bhi.s	.q0
	add.b	#$20,d0			; (lower case)
.q0	cmp.b	#'w',d0
	beq.s	.qf
	cmp.b	#9,d0			; (Up)
	beq.s	.qf
	cmp.b	#'s',d0
	beq.s	.qb
	cmp.b	#10,d0			; (Down)
	beq.s	.qb
	cmp.b	#'a',d0
	beq.s	.ql
	cmp.b	#'d',d0
	beq.s	.qr
	cmp.b	#8,d0			; (Left)
	beq.s	.qtl
	cmp.b	#',',d0
	beq.s	.qtl
	cmp.b	#11,d0			; (Right)
	beq.s	.qtr
	cmp.b	#'.',d0
	beq.s	.qtr
	cmp.b	#' ',d0
	beq.s	.qu
	cmp.b	#'m',d0
	beq.s	.qm
	cmp.b	#'q',d0
	beq	quit
	bra.s	inputdone
.qf	addq.w	#1,fwd
	bra.s	inputdone
.qb	subq.w	#1,fwd
	bra.s	inputdone
.ql	subq.w	#1,strafe
	bra.s	inputdone
.qr	addq.w	#1,strafe
	bra.s	inputdone
.qtl	add.w	#QTURN,yaw		; (exactly: 8 keys turn a quarter)
	bra.s	inputdone
.qtr	sub.w	#QTURN,yaw
	bra.s	inputdone
.qu	st	use
	bra.s	inputdone
.qm	st	togglem

inputdone:
	; mouse look: M turns it on and off; the motion turns the view
	tst.b	togglem
	beq.s	.m1
	eor.b	#$80,IO_MOUSE_REL
.m1	move.b	d0,IO_MOUSE_TAKE
	move.b	IO_MOUSE_DX+1,d0
	lsl.w	#8,d0
	move.b	IO_MOUSE_DX,d0
	muls	#MOUSETURN,d0
	sub.w	d0,yaw
	move.w	turn,d0
	muls	dt,d0
	muls	#TURNRATE,d0
	add.w	d0,yaw
	bsr	walk
	tst.b	use
	beq.s	.u1
	bsr	douse
.u1	bsr	movers_tick
	; the camera into the list, and draw on the page that isn't shown
	move.l	posx,d0
	LEL	d0
	move.l	d0,L_CAMERA+4
	move.l	posy,d0
	LEL	d0
	move.l	d0,L_CAMERA+8
	move.w	yaw,d0
	ror.w	#8,d0
	move.w	d0,L_CAMERA+16
	move.b	back,IO_DRAWPAGE
	SETLIST	FRAMELIST
	move.b	d0,IO_G3_GO
	bsr	hud
	; show it from the console's next frame; wait until it is shown
	move.b	back,IO_VID_FLIP
.fw	btst	#7,IO_VID_FLIP
	beq.s	.fw1
	tst.b	IO_VIDCONSOLE
	bmi.s	.fw
.fw1	eor.b	#1,back
	bra	loop

quit:
	clr.b	IO_MOUSE_REL
	clr.b	IO_VIEWPAGE
	clr.b	IO_DRAWPAGE
	move.b	d0,IO_KEYQ_CLEAR
	move.b	oldmode,IO_VIDMODE
	move.b	#' ',IO_CON_CHAROUT	; (a clean text screen: page 0 held the pictures)
	move.b	d0,IO_CON_CLS
	clr.b	IO_CON_CURSORH
	clr.b	IO_CON_CURSORV
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; d0.w = IO_TICKS
getticks:
	move.b	IO_TICKS+1,d0
	lsl.w	#8,d0
	move.b	IO_TICKS,d0
	rts

; walk: fwd and strafe (-1, 0, 1) for dt ticks, through the grid with GRIDMOVE
walk:
	move.w	fwd,d0
	or.w	strafe,d0
	beq	.done
	moveq	#0,d0
	move.w	yaw,d0
	LEL	d0
	move.l	d0,IO_FX_A
	move.b	#6,IO_FX_OP		; sin and cos of the yaw
	move.l	IO_FX_R,d2
	LEL	d2			; d2 = sin
	move.l	IO_FX_R+4,d3
	LEL	d3			; d3 = cos
	; forward is (cos, sin), right is (sin, -cos)
	moveq	#0,d4			; d4, d5 = the direction
	moveq	#0,d5
	tst.w	fwd
	beq.s	.f0
	bpl.s	.fp
	sub.l	d3,d4
	sub.l	d2,d5
	bra.s	.f0
.fp	add.l	d3,d4
	add.l	d2,d5
.f0	tst.w	strafe
	beq.s	.st0
	bpl.s	.stp
	sub.l	d2,d4
	add.l	d3,d5
	bra.s	.st0
.stp	add.l	d2,d4
	sub.l	d3,d5
.st0	move.l	#WALKRATE,d6
	tst.b	run
	beq.s	.rn
	move.l	#RUNRATE,d6
.rn	mulu	dt,d6			; d6 = how far
	move.l	d6,d0
	LEL	d0
	move.l	d0,IO_FX_B
	move.l	d4,d0
	LEL	d0
	move.l	d0,IO_FX_A
	move.b	#2,IO_FX_OP		; dx = the direction's x times how far
	move.l	IO_FX_R,M_MOVE+12	; (little endian, as the list wants it)
	move.l	d5,d0
	LEL	d0
	move.l	d0,IO_FX_A
	move.b	#2,IO_FX_OP
	move.l	IO_FX_R,M_MOVE+16
	move.l	posx,d0
	LEL	d0
	move.l	d0,M_MOVE+4
	move.l	posy,d0
	LEL	d0
	move.l	d0,M_MOVE+8
	SETLIST	MOVELIST
	move.b	d0,IO_G3_GO
	move.l	MOVERES,d0
	LEL	d0
	move.l	d0,posx
	move.l	MOVERES+4,d0
	LEL	d0
	move.l	d0,posy
.done	rts

; Space: what the middle of the view sees, if it's near: a door opens or closes, a loose
; stone is pushed away from the player
douse:
	lea	HITS+(240*12),a0
	move.l	(a0),d0
	LEL	d0
	cmp.l	#USEREACH,d0
	bhi	.done
	moveq	#0,d1
	move.b	5(a0),d1
	mulu	#MAPW,d1
	moveq	#0,d0
	move.b	4(a0),d0
	add.w	d0,d1			; d1 = the cell
	move.b	7(a0),d0		; its wall type
	cmp.b	#4,d0
	beq.s	.door
	cmp.b	#5,d0
	beq.s	.door
	cmp.b	#10,d0
	beq	.push
.done	rts
.door	bsr	findmover		; a2 = its mover, or a free one (Z: none)
	beq.s	.done
	lea	SLIDE,a1
	tst.b	MV_KIND(a2)
	beq.s	.idle
	tst.b	MV_DIR(a2)		; moving: turn it round
	bmi.s	.open
	bra.s	.close
.idle	tst.b	(a1,d1.w)		; still: closed opens, open closes
	bne.s	.close
.open	move.b	#1,MV_KIND(a2)
	move.b	#1,MV_DIR(a2)
	move.w	d1,MV_CELL(a2)
	rts
.close	bsr	nearcell		; (not on the player)
	beq.s	.done
	move.b	#1,MV_KIND(a2)
	move.b	#-1,MV_DIR(a2)
	move.w	d1,MV_CELL(a2)
	rts
.push	move.w	yaw,d2			; away from the player: the axis nearest the yaw
	add.w	#8192,d2
	rol.w	#2,d2
	and.w	#3,d2
	bsr	nextcell
	bmi.s	.done
	lea	MAP,a1
	tst.b	(a1,d0.w)
	bne.s	.done			; (something in the way)
	bsr	findmover
	beq.s	.done
	move.b	#2,MV_KIND(a2)
	move.b	d2,MV_DIR(a2)
	move.w	d1,MV_CELL(a2)
	clr.w	MV_PROG(a2)
	move.b	#2,MV_LEFT(a2)		; two cells, as far as it can
	add.b	#6,d2
	move.b	d2,(a1,d1.w)		; (wall types 6-9: a push wall moving +x, +y, -x, -y)
	rts

; a2 = the mover of cell d1, else a free one; Z set if there's neither
findmover:
	lea	movers,a2
	moveq	#NMOVERS-1,d0
	sub.l	a3,a3
.fl	tst.b	MV_KIND(a2)
	bne.s	.used
	cmp.w	#0,a3
	bne.s	.nx
	move.l	a2,a3			; (the first free one)
	bra.s	.nx
.used	cmp.w	MV_CELL(a2),d1
	beq.s	.found
.nx	lea	MV_SIZE(a2),a2
	dbra	d0,.fl
	move.l	a3,a2
	cmp.w	#0,a2
	rts
.found	moveq	#1,d0			; (Z clear)
	rts

; Z clear if the player is clear of cell d1 (more than 0.75 from its middle, either way)
nearcell:
	move.l	d1,d0
	divu	#MAPW,d0		; d0 = x in the high word, y in the low
	move.l	posy,d3
	moveq	#0,d4
	move.w	d0,d4
	swap	d4
	add.l	#$8000,d4		; the cell's middle
	sub.l	d4,d3
	bpl.s	.ay
	neg.l	d3
.ay	swap	d0
	move.l	posx,d5
	moveq	#0,d4
	move.w	d0,d4
	swap	d4
	add.l	#$8000,d4
	sub.l	d4,d5
	bpl.s	.ax
	neg.l	d5
.ax	cmp.l	#$c000,d3
	bhs.s	.clear
	cmp.l	#$c000,d5
	bhs.s	.clear
	moveq	#0,d0			; (Z set: the player is in the way)
	rts
.clear	moveq	#1,d0
	rts

; d0.w = the cell next to cell d1 in direction d2 (0 +x, 1 +y, 2 -x, 3 -y); N set if that
; is off the map
nextcell:
	move.l	d1,d0
	and.l	#$ffff,d0
	divu	#MAPW,d0		; x in the high word, y in the low
	cmp.b	#1,d2
	beq.s	.py
	cmp.b	#2,d2
	beq.s	.mx
	cmp.b	#3,d2
	beq.s	.my
	swap	d0			; +x
	cmp.w	#MAPW-1,d0
	bhs.s	.off
	move.w	d1,d0
	addq.w	#1,d0
	rts
.py	cmp.w	#MAPH-1,d0
	bhs.s	.off
	move.w	d1,d0
	add.w	#MAPW,d0
	rts
.mx	swap	d0
	tst.w	d0
	beq.s	.off
	move.w	d1,d0
	subq.w	#1,d0
	rts
.my	tst.w	d0
	beq.s	.off
	move.w	d1,d0
	sub.w	#MAPW,d0
	rts
.off	moveq	#-1,d0
	rts

; the doors and push walls that are moving, dt ticks on
movers_tick:
	lea	movers,a2
	lea	SLIDE,a1
	lea	MAP,a3
	moveq	#NMOVERS-1,d7
.mloop	move.b	MV_KIND(a2),d0
	beq	.next
	move.w	MV_CELL(a2),d1
	cmp.b	#1,d0
	bne.s	.pw
	; a door
	moveq	#0,d2
	move.b	(a1,d1.w),d2
	move.w	dt,d3
	mulu	#DOORRATE,d3
	tst.b	MV_DIR(a2)
	bmi.s	.dcl
	add.w	d3,d2
	cmp.w	#255,d2
	blo.s	.dset
	move.w	#255,d2			; (open)
	clr.b	MV_KIND(a2)
	bra.s	.dset
.dcl	sub.w	d3,d2
	bgt.s	.dset
	moveq	#0,d2			; (shut)
	clr.b	MV_KIND(a2)
.dset	move.b	d2,(a1,d1.w)
	bra.s	.next
	; a push wall
.pw	move.w	dt,d3
	mulu	#PUSHRATE,d3
	add.w	MV_PROG(a2),d3
	cmp.w	#256,d3
	blo.s	.pset
	sub.w	#256,d3			; into the next cell
	moveq	#0,d2
	move.b	MV_DIR(a2),d2
	bsr	nextcell
	move.b	(a3,d1.w),(a3,d0.w)
	clr.b	(a3,d1.w)
	clr.b	(a1,d1.w)
	move.w	d0,d1
	move.w	d0,MV_CELL(a2)
	subq.b	#1,MV_LEFT(a2)
	beq.s	.stop
	bsr	nextcell		; on into the one after, if it's empty
	bmi.s	.stop
	tst.b	(a3,d0.w)
	bne.s	.stop
.pset	move.w	d3,MV_PROG(a2)
	move.b	d3,(a1,d1.w)
	bra.s	.next
.stop	move.b	#2,(a3,d1.w)		; (it stays: plain stone)
	clr.b	(a1,d1.w)
	clr.b	MV_KIND(a2)
.next	lea	MV_SIZE(a2),a2
	dbra	d7,.mloop
	rts

; the help line in the status bar, with the character plotter
hud:
	move.w	#60,d0
	ror.w	#8,d0
	move.w	d0,IO_GR_BLIT_DX
	move.w	#252,d0
	ror.w	#8,d0
	move.w	d0,IO_GR_BLIT_DY
	move.b	#1,IO_GR_CHAR_SCALE
	move.b	#$ff,IO_GR_BLIT_COLOR	; (odd addresses: a byte at a time)
	move.b	#$0f,IO_GR_BLIT_COLOR+1
	clr.b	IO_GR_CHAR_BG
	move.b	#$80,IO_GR_CHAR_BG+1	; (no background)
	lea	helptext,a0
.ch	move.b	(a0)+,d0
	beq.s	.cd
	move.b	d0,IO_GR_CHAR
	bra.s	.ch
.cd	rts

helptext:
	dc.b	"WASD/ARROWS WALK  SHIFT RUN  SPACE OPEN/PUSH  M MOUSE  Q QUIT",0
	even

posx:		ds.l	1		; where the player is (16.16)
posy:		ds.l	1
yaw:		ds.w	1
dt:		ds.w	1		; ticks since the last frame
lastticks:	ds.w	1
turn:		ds.w	1		; this frame's: -1, 0, 1
fwd:		ds.w	1
strafe:		ds.w	1
movers:		ds.b	NMOVERS*MV_SIZE
oldmode:	ds.b	1
back:		ds.b	1		; the page drawn on
prevuse:	ds.b	1		; Space and M as they were
prevm:		ds.b	1
use:		ds.b	1		; this frame's: $FF Space, M pressed; Shift held
togglem:	ds.b	1
run:		ds.b	1
	even

	dcb.b	DATA-*,0		; the data at $30000
	incbin	"walk3dgfx.bin"
