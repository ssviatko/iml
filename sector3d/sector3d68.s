; sector3d68.s - Sector3D, a walk through a small sector level (Doom style), for the
; 68000: the demonstration of the 3D hardware's stage 2 (docs/3d.md). sector3d816.a is
; the same for the 65816.
;
; Load it at $20000 and run it: ./bload -a 20000h sector3d/sector3d68.bin, then G 20000.
; Video mode 6. W A S D or the arrows walk and turn, Shift runs, Space opens and closes the
; door, M turns mouse look on and off (up and down too), Q quits.
;
; sector3dgen.py built the level (bspbuild.py made its BSP tree) and the command lists, in
; sector3dgfx.bin at $30000. Each frame the program:
;   * reads the keys and moves the player with SECTORMOVE (it slides along walls, climbs
;     the stairs, and says which sector the player is in and the floor's height there);
;   * works the door: its sector's ceiling height, one long in the sector table;
;   * throws the fountain's drops (PARTICLES, drawn additive);
;   * runs FRAMELIST (the settings and FRAMEBEGIN), then walks the BSP tree nearest first,
;     running SEGS for each subsector, until IO_G3_FULL says every column is closed; then
;     POSTLIST (the sprites, the drops and the status bar);
;   * tints the screen blue while the player stands in the pool, and flips the page at
;     the console's next frame.

DATA		equ	$30000
	include	"sector3dgfx.i"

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
IO_G3_FULL	equ	$dffe05
IO_FX_OP	equ	$dffe10
IO_FX_A		equ	$dffe14
IO_FX_B		equ	$dffe18
IO_FX_R		equ	$dffe20
IO_MOUSE_REL	equ	$dffe30
IO_MOUSE_DX	equ	$dffe31
IO_MOUSE_DY	equ	$dffe33
IO_MOUSE_TAKE	equ	$dffe36
IO_VID_FLIP	equ	$dffe3a
IO_VID_TINT_AMT	equ	$dffe3b
IO_VID_TINT	equ	$dffe3c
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
WALKRATE	equ	$0d00		; 16.16 units a tick: 3 a second
RUNRATE		equ	$1a00		; and running, 6
QTURN		equ	2048		; a turn key without the key map: 1/32 of a turn
MOUSETURN	equ	12		; binary angle steps a mouse pixel
MOUSEPITCH	equ	12
MAXPITCH	equ	6000		; how far up and down the view looks (about 33 degrees)
DOORX		equ	$84000		; the doorway's middle: 8.25, 9.75
DOORY		equ	$9c000
USEREACH	equ	$18000		; 1.5: how far Space reaches
DOORRATE	equ	$b60		; the door's rise a tick: 2 units in 0.75 seconds
POOLTINT	equ	$038		; the tint while in the pool
POOLAMT		equ	72
GRAVITY		equ	98		; the drops: 16.16 units a tick a tick
SPOUTZ		equ	$8c00		; where they start: 0.55 up
WATERZ		equ	-$6000		; where they end: the pool's surface, -0.375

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
	; where the walk starts: the camera sector3dgen.py put in the list
	move.l	L_CAMERA+4,d0
	LEL	d0
	move.l	d0,posx
	move.l	L_CAMERA+8,d0
	LEL	d0
	move.l	d0,posy
	move.w	L_CAMERA+16,d0
	ror.w	#8,d0
	move.w	d0,yaw
	clr.w	pitch
	move.w	#START_SECTOR,sector
	move.l	SECTORS+START_SECTOR*16,d0	; the floor there
	LEL	d0
	move.l	d0,feet
	add.l	#EYE,d0
	move.l	d0,viewz
	clr.l	doorz
	clr.w	doordir
	clr.b	prevuse
	clr.b	prevm
	move.w	#$1234,seed
	lea	ppos,a0			; the drops: waiting under the floor
	moveq	#NPART-1,d0
.pp	clr.l	(a0)+
	clr.l	(a0)+
	move.l	#-$20000,(a0)+
	dbra	d0,.pp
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
	; mouse look: M turns it on and off; across turns, up and down looks
	tst.b	togglem
	beq.s	.m1
	eor.b	#$80,IO_MOUSE_REL
.m1	move.b	d0,IO_MOUSE_TAKE
	move.b	IO_MOUSE_DX+1,d0
	lsl.w	#8,d0
	move.b	IO_MOUSE_DX,d0
	muls	#MOUSETURN,d0
	sub.w	d0,yaw
	move.b	IO_MOUSE_DY+1,d0
	lsl.w	#8,d0
	move.b	IO_MOUSE_DY,d0
	muls	#MOUSEPITCH,d0
	move.w	pitch,d1
	ext.l	d1
	sub.l	d0,d1
	cmp.l	#MAXPITCH,d1
	ble.s	.p1
	move.l	#MAXPITCH,d1
.p1	cmp.l	#-MAXPITCH,d1
	bge.s	.p2
	move.l	#-MAXPITCH,d1
.p2	move.w	d1,pitch
	move.w	turn,d0
	muls	dt,d0
	muls	#TURNRATE,d0
	add.w	d0,yaw
	bsr	walk
	tst.b	use
	beq.s	.u1
	bsr	douse
.u1	bsr	door_tick
	bsr	eyes
	bsr	drops
	; the tint: blue in the pool
	moveq	#0,d0
	cmp.w	#S_POOL,sector
	bne.s	.t1
	move.b	#POOLTINT&$ff,IO_VID_TINT
	move.b	#POOLTINT>>8,IO_VID_TINT+1
	move.b	#POOLAMT,d0
.t1	move.b	d0,IO_VID_TINT_AMT
	; the camera into the list, and draw on the page that isn't shown
	move.l	posx,d0
	LEL	d0
	move.l	d0,L_CAMERA+4
	move.l	posy,d0
	LEL	d0
	move.l	d0,L_CAMERA+8
	move.l	viewz,d0
	LEL	d0
	move.l	d0,L_CAMERA+12
	move.w	yaw,d0
	ror.w	#8,d0
	move.w	d0,L_CAMERA+16
	move.w	pitch,d0
	ror.w	#8,d0
	move.w	d0,L_CAMERA+18
	move.b	back,IO_DRAWPAGE
	SETLIST	FRAMELIST
	move.b	d0,IO_G3_GO
	bsr	bspwalk
	SETLIST	POSTLIST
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
	clr.b	IO_VID_TINT_AMT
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

; walk: fwd and strafe (-1, 0, 1) for dt ticks, through the level with SECTORMOVE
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
	move.l	IO_FX_R,M_MOVE+16	; (little endian, as the list wants it)
	move.l	d5,d0
	LEL	d0
	move.l	d0,IO_FX_A
	move.b	#2,IO_FX_OP
	move.l	IO_FX_R,M_MOVE+20
	move.l	posx,d0
	LEL	d0
	move.l	d0,M_MOVE+4
	move.l	posy,d0
	LEL	d0
	move.l	d0,M_MOVE+8
	move.l	feet,d0
	LEL	d0
	move.l	d0,M_MOVE+12
	move.w	sector,d0
	ror.w	#8,d0
	move.w	d0,M_MOVE+36
	SETLIST	MOVELIST
	move.b	d0,IO_G3_GO
	move.l	MOVERES,d0
	LEL	d0
	move.l	d0,posx
	move.l	MOVERES+4,d0
	LEL	d0
	move.l	d0,posy
	move.l	MOVERES+8,d0		; the floor where it ended: the feet go there
	LEL	d0
	move.l	d0,feet
	move.w	MOVERES+12,d0
	ror.w	#8,d0
	move.w	d0,sector
.done	rts

; the eyes follow the feet, smoothly: an eighth of the way a tick
eyes:
	move.l	feet,d1
	add.l	#EYE,d1			; d1 = where they go
	move.l	viewz,d0
	move.w	dt,d2
	bra.s	.e2
.e1	move.l	d1,d3
	sub.l	d0,d3
	asr.l	#3,d3
	bne.s	.e3
	move.l	d1,d0			; (near enough)
	bra.s	.e2
.e3	add.l	d3,d0
.e2	dbra	d2,.e1
	move.l	d0,viewz
	rts

; Space: the door opens or closes if the player is near it
douse:
	move.l	posx,d0
	sub.l	#DOORX,d0
	bpl.s	.a1
	neg.l	d0
.a1	cmp.l	#USEREACH,d0
	bhs.s	.done
	move.l	posy,d1
	sub.l	#DOORY,d1
	bpl.s	.a2
	neg.l	d1
.a2	cmp.l	#USEREACH,d1
	bhs.s	.done
	tst.w	doordir			; moving: turn it round
	bmi.s	.open
	bgt.s	.close
	tst.l	doorz			; still: shut opens, open shuts
	bne.s	.close
.open	move.w	#1,doordir
.done	rts
.close	cmp.l	#$c000,d0		; (not on the player: within 0.75 of the doorway)
	bhs.s	.shut
	cmp.l	#$c000,d1
	blo.s	.done
.shut	move.w	#-1,doordir
	rts

; the door moving, dt ticks on: its sector's ceiling in the table
door_tick:
	move.w	doordir,d1
	beq.s	.done
	move.w	dt,d0
	mulu	#DOORRATE,d0
	move.l	doorz,d2
	tst.w	d1
	bmi.s	.down
	add.l	d0,d2
	cmp.l	#DOOR_OPEN,d2
	blt.s	.set
	move.l	#DOOR_OPEN,d2		; (open)
	clr.w	doordir
	bra.s	.set
.down	sub.l	d0,d2
	bgt.s	.set
	moveq	#0,d2			; (shut)
	clr.w	doordir
.set	move.l	d2,doorz
	LEL	d2
	move.l	d2,SECTORS+S_DOOR*16+4
.done	rts

; walk the BSP tree from ROOT, nearest first: each subsector's segs drawn by SEGLIST,
; until every column is closed (IO_G3_FULL)
bspwalk:
	lea	bspstack,a4
	move.w	#ROOT,(a4)+
.next	cmp.l	#bspstack,a4
	beq	.done
	tst.b	IO_G3_FULL
	bmi	.done
	move.w	-(a4),d0
	bmi	.leaf			; (bit 15: a subsector)
	mulu	#20,d0
	lea	NODES,a0
	add.l	d0,a0
	; which side of the partition the player is on: (x - px) dy against (y - py) dx
	move.l	(a0),d1
	LEL	d1
	move.l	posx,d2
	sub.l	d1,d2
	LEL	d2
	move.l	d2,IO_FX_A
	move.l	12(a0),IO_FX_B		; (dy: little endian already)
	move.b	#2,IO_FX_OP
	move.l	IO_FX_R,d3
	LEL	d3
	move.l	4(a0),d1
	LEL	d1
	move.l	posy,d2
	sub.l	d1,d2
	LEL	d2
	move.l	d2,IO_FX_A
	move.l	8(a0),IO_FX_B
	move.b	#2,IO_FX_OP
	move.l	IO_FX_R,d4
	LEL	d4
	move.w	16(a0),d5		; the right child
	ror.w	#8,d5
	move.w	18(a0),d6		; the left
	ror.w	#8,d6
	cmp.l	d4,d3
	ble.s	.left
	move.w	d6,(a4)+		; on the right: it first (pushed last)
	move.w	d5,(a4)+
	bra	.next
.left	move.w	d5,(a4)+
	move.w	d6,(a4)+
	bra	.next
.leaf	and.w	#$7fff,d0
	lsl.w	#3,d0
	lea	SUBSECTORS,a0
	move.w	(a0,d0.w),L_SEGS+8	; its first seg and how many (little endian)
	move.w	2(a0,d0.w),L_SEGS+10
	SETLIST	SEGLIST
	move.b	d0,IO_G3_GO
	bra	.next
.done	rts

; the fountain's drops, dt ticks on: each falls, and one that reaches the water is thrown
; up again from the spout (one a tick, so they spread out)
drops:
	move.w	dt,d7
	bra	.tick
.t0	clr.b	spawned
	lea	pvel,a1
	lea	ppos,a2
	moveq	#NPART-1,d6
.p0	move.l	8(a2),d0		; z
	cmp.l	#WATERZ,d0
	bgt.s	.fly
	tst.b	spawned
	bne.s	.pn
	st	spawned
	bsr	rand
	and.l	#$7ff,d0
	sub.l	#$400,d0
	move.l	d0,(a1)			; vx, vy: -1/64 - 1/64 a tick
	bsr	rand
	and.l	#$7ff,d0
	sub.l	#$400,d0
	move.l	d0,4(a1)
	bsr	rand
	and.l	#$3ff,d0
	add.l	#$a00,d0
	move.l	d0,8(a1)		; vz
	move.l	#$40000,(a2)		; from the spout at 4, 4
	move.l	#$40000,4(a2)
	move.l	#SPOUTZ,8(a2)
	bra.s	.pn
.fly	sub.l	#GRAVITY,8(a1)
	move.l	(a1),d0
	add.l	d0,(a2)
	move.l	4(a1),d0
	add.l	d0,4(a2)
	move.l	8(a1),d0
	add.l	d0,8(a2)
.pn	lea	12(a1),a1
	lea	12(a2),a2
	dbra	d6,.p0
.tick	dbra	d7,.t0
	; into the list
	lea	ppos,a2
	lea	PARTS,a0
	moveq	#NPART-1,d6
.c0	move.l	(a2)+,d0
	LEL	d0
	move.l	d0,(a0)
	move.l	(a2)+,d0
	LEL	d0
	move.l	d0,4(a0)
	move.l	(a2)+,d0
	LEL	d0
	move.l	d0,8(a0)
	lea	16(a0),a0
	dbra	d6,.c0
	rts

; d0.w = a pseudo random number
rand:
	move.w	seed,d0
	mulu	#25173,d0
	add.w	#13849,d0
	move.w	d0,seed
	ror.w	#5,d0
	ext.l	d0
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
	dc.b	"WASD/ARROWS WALK  SHIFT RUN  SPACE DOOR  M MOUSE LOOK  Q QUIT",0
	even

posx:		ds.l	1		; where the player is (16.16)
posy:		ds.l	1
feet:		ds.l	1		; the floor under the player
viewz:		ds.l	1		; the eyes' height
doorz:		ds.l	1		; the door's ceiling: 0 shut, DOOR_OPEN open
ppos:		ds.l	NPART*3		; the drops: x, y, z
pvel:		ds.l	NPART*3		; and how they move a tick
bspstack:	ds.w	64
yaw:		ds.w	1
pitch:		ds.w	1
sector:		ds.w	1		; the sector the player is in
doordir:	ds.w	1		; 1 opening, -1 shutting, 0 still
seed:		ds.w	1
dt:		ds.w	1		; ticks since the last frame
lastticks:	ds.w	1
turn:		ds.w	1		; this frame's: -1, 0, 1
fwd:		ds.w	1
strafe:		ds.w	1
oldmode:	ds.b	1
back:		ds.b	1		; the page drawn on
prevuse:	ds.b	1		; Space and M as they were
prevm:		ds.b	1
use:		ds.b	1		; this frame's: $FF Space, M pressed; Shift held
togglem:	ds.b	1
run:		ds.b	1
spawned:	ds.b	1		; a drop thrown this tick
	even

	dcb.b	DATA-*,0		; the data at $30000
	incbin	"sector3dgfx.bin"
