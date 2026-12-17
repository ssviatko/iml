; mesh3d68.s - Mesh3D, a walk round a room built of triangles (Quake style), for the 68000:
; the demonstration of the 3D hardware's stage 3 (docs/3d.md). mesh3d816.a is the same for
; the 65816.
;
; Load it at $20000 and run it: ./bload -a 20000h mesh3d/mesh3d68.bin, then G 20000.
; Video mode 6. W A S D or the arrows walk and turn, Shift runs, Space jumps (and swims up,
; and out of the pool), M turns mouse look on and off (up and down too), Q quits.
;
; mesh3dgen.py built the room (light maps baked, shadows and all), the crystal, the lift
; and the command lists, in mesh3dgfx.bin at $30000. At the start INITLIST gives the
; hardware the collision mesh (COLLIDEMESH). Each frame the program:
;   * reads the keys and the mouse;
;   * moves the lift (its matrix, in FRAMELIST to draw it and in MOVERS to collide with
;     it), and turns the crystal (its matrix);
;   * moves the player with TRACE: a box that slides along walls, climbs steps, and says
;     whether it stands on the ground, and on what (the lift carries what stands on it);
;     the program adds gravity, jumping and swimming;
;   * runs FRAMELIST (CAMERA in full 3D, the room, the lift, the crystal, the lamps, the
;     water, the status bar and the compass, SCREENTRIS), tints the screen blue while the
;     eyes are under water, and flips the page at the console's next frame.

DATA		equ	$30000
	include	"mesh3dgfx.i"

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
MAXPITCH	equ	14000		; how far up and down the view looks (77 degrees)
GRAVITY		equ	$ff		; 16.16 units a tick a tick: 14 a second a second
JUMP		equ	$1555		; a jump's speed up: 5 a second (0.9 high)
SWIM		equ	$0aaa		; swimming up: 2.5 a second
SINKMAX		equ	$0444		; sinking in the water: at most 1 a second
SURFBAND	equ	$2800		; this near the water's surface, Space jumps out
STEPDOWN	equ	$6666		; on the ground, each move reaches 0.4 down for it
HALFZ		equ	$7333		; the player's box: half its height (0.45)
LIFTX		equ	$f0000		; the lift's middle: 15, 3
LIFTY		equ	$30000
LIFTREACH	equ	$14000		; 1.25: the lift's half width and the box's
LIFTRATE	equ	$0444		; 1 unit a second
LIFTPAUSE	equ	150		; ticks it waits at each end
CRYSPIN		equ	180		; the crystal's turn a tick
ROLLAMT		equ	600		; the view's lean while strafing
POOLTINT	equ	$038		; the tint while the eyes are under water
POOLAMT		equ	80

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

; the long \1 into the list at \2, little endian
	macro	PUTL
	move.l	\1,d0
	LEL	d0
	move.l	d0,\2
	endm

	org	$20000

start:
	movem.l	d0-d7/a0-a6,-(sp)
	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	clr.b	IO_GR_SPRITES_ON
	clr.l	IO_GR_LAYER
	move.b	d0,IO_KEYQ_CLEAR
	SETLIST	INITLIST		; the collision mesh
	move.b	d0,IO_G3_GO
	bsr	reset
	clr.w	pitch
	clr.w	roll
	move.l	#LIFTLOW,liftz
	clr.w	liftdir
	move.w	#LIFTPAUSE,ltimer
	clr.w	cryang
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
	clr.b	jump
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
.k10	KEYDOWN	K_SPACE			; Space: while held
	sne	jump
	KEYDOWN	K_M			; M: the moment it goes down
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
	beq.s	.qj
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
.qj	st	jump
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
	bsr	lift
	bsr	crystal
	bsr	move
	bsr	lean
	; the tint: blue while the eyes are under water
	moveq	#0,d1
	move.l	pz,d0
	add.l	#EYE,d0
	bsr	inpool
	beq.s	.t1
	move.b	#POOLTINT&$ff,IO_VID_TINT
	move.b	#POOLTINT>>8,IO_VID_TINT+1
	move.b	#POOLAMT,d1
.t1	move.b	d1,IO_VID_TINT_AMT
	; the camera into the list
	PUTL	px,L_CAMERA+4
	PUTL	py,L_CAMERA+8
	move.l	pz,d0
	add.l	#EYE,d0
	LEL	d0
	move.l	d0,L_CAMERA+12
	move.w	yaw,d0
	ror.w	#8,d0
	move.w	d0,L_CAMERA+16
	move.w	pitch,d0
	ror.w	#8,d0
	move.w	d0,L_CAMERA+18
	move.w	roll,d0
	ror.w	#8,d0
	move.w	d0,L_CAMERA+20
	bsr	compass
	; draw on the page that isn't shown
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

; the player at the start, standing still
reset:
	move.l	#START_X,px
	move.l	#START_Y,py
	move.l	#START_Z,pz
	move.w	#START_YAW,yaw
	clr.l	vz
	clr.b	ground
	clr.b	riding
	rts

; d0.w = IO_TICKS
getticks:
	move.b	IO_TICKS+1,d0
	lsl.w	#8,d0
	move.b	IO_TICKS,d0
	rts

; d0 = d0 times d1 (16.16), with the fixed point unit
fxmul:
	LEL	d0
	move.l	d0,IO_FX_A
	LEL	d1
	move.l	d1,IO_FX_B
	LEL	d1
	move.b	#2,IO_FX_OP
	move.l	IO_FX_R,d0
	LEL	d0
	rts

; d0 = the sine of the binary angle d0.w, d1 = its cosine (16.16)
sincos:
	and.l	#$ffff,d0
	LEL	d0
	move.l	d0,IO_FX_A
	move.b	#6,IO_FX_OP
	move.l	IO_FX_R,d0
	LEL	d0
	move.l	IO_FX_R+4,d1
	LEL	d1
	rts

; Z clear if height d0 is under the water's surface with px, py over the pool
inpool:
	cmp.l	#WATERZ,d0
	bge.s	.no
	move.l	px,d0
	cmp.l	#POOLX0,d0
	blt.s	.no
	cmp.l	#POOLX1,d0
	bgt.s	.no
	move.l	py,d0
	cmp.l	#POOLY0,d0
	blt.s	.no
	cmp.l	#POOLY1,d0
	bgt.s	.no
	moveq	#1,d0
	rts
.no	moveq	#0,d0
	rts

; the lift, dt ticks on: it waits LIFTPAUSE ticks at each end, then goes to the other (but
; back up if it would come down on the player); its height into both matrices, and how far
; it went in ldelta
lift:
	move.l	liftz,d2
	move.l	d2,d3			; d3 = where it was
	move.w	liftdir,d1
	bne.s	.go
	move.w	dt,d0
	sub.w	d0,ltimer
	bgt	.set
	moveq	#1,d1			; (time to go: up from the bottom, down from the top)
	cmp.l	#LIFTTOP,d2
	blt.s	.dir
	moveq	#-1,d1
.dir	move.w	d1,liftdir
.go	move.w	dt,d0
	mulu	#LIFTRATE,d0
	tst.w	d1
	bmi.s	.down
	add.l	d0,d2
	cmp.l	#LIFTTOP,d2
	blt.s	.set
	move.l	#LIFTTOP,d2
	bra.s	.stop
.down	; the player under it: it goes back up
	move.l	px,d4
	sub.l	#LIFTX,d4
	bpl.s	.a1
	neg.l	d4
.a1	cmp.l	#LIFTREACH,d4
	bhs.s	.free
	move.l	py,d4
	sub.l	#LIFTY,d4
	bpl.s	.a2
	neg.l	d4
.a2	cmp.l	#LIFTREACH,d4
	bhs.s	.free
	move.l	pz,d4
	cmp.l	d2,d4
	bge.s	.free			; (on it, not under it)
	add.l	#HALFZ+$5000,d4		; the head, and a margin over the slab's 1/4
	cmp.l	d2,d4
	blt.s	.free
	move.w	#1,liftdir
	bra.s	.set
.free	sub.l	d0,d2
	cmp.l	#LIFTLOW,d2
	bgt.s	.set
	move.l	#LIFTLOW,d2
.stop	clr.w	liftdir
	move.w	#LIFTPAUSE,ltimer
.set	move.l	d2,liftz
	sub.l	d2,d3
	neg.l	d3
	move.l	d3,ldelta
	LEL	d2
	move.l	d2,L_MATLIFT+48		; (the matrix's z: its twelfth long)
	move.l	d2,M_MOVERS+60
	rts

; the crystal, dt ticks on: turning, and bobbing up and down
crystal:
	move.w	dt,d0
	mulu	#CRYSPIN,d0
	add.w	d0,cryang
	move.w	cryang,d0
	bsr	sincos			; its matrix: z round by the angle
	move.l	d1,d2
	LEL	d2
	move.l	d2,L_MATCRY+4
	move.l	d2,L_MATCRY+24
	move.l	d0,d2
	LEL	d2
	move.l	d2,L_MATCRY+20
	neg.l	d0
	LEL	d0
	move.l	d0,L_MATCRY+8
	move.w	cryang,d0		; up and down: an eighth of a unit
	mulu	#3,d0
	bsr	sincos
	asr.l	#3,d0
	add.l	#CRYZ,d0
	LEL	d0
	move.l	d0,L_MATCRY+48
	rts

; the player's move, with TRACE: walking, gravity, jumping and swimming, carried by the lift
move:
	moveq	#0,d6			; d6, d7 = the step across
	moveq	#0,d7
	move.w	fwd,d0
	or.w	strafe,d0
	beq	.still
	move.w	yaw,d0
	bsr	sincos
	move.l	d0,d2			; d2 = sin
	move.l	d1,d3			; d3 = cos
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
.st0	move.l	#WALKRATE,d1
	tst.b	run
	beq.s	.rn
	move.l	#RUNRATE,d1
.rn	mulu	dt,d1			; d1 = how far
	move.l	d4,d0
	bsr	fxmul
	move.l	d0,d6
	move.l	d5,d0
	bsr	fxmul
	move.l	d0,d7
.still	; on the lift: it carries the player
	tst.b	riding
	beq.s	.r0
	move.l	ldelta,d0
	add.l	d0,pz
.r0	move.l	pz,d0			; in the water?
	bsr	inpool
	sne	wet
	; Space: jumps from the ground; in the water swims up, and near the top jumps out
	tst.b	jump
	beq.s	.j9
	tst.b	ground
	beq.s	.j1
	move.l	#JUMP,vz
	clr.b	ground
	bra.s	.j9
.j1	tst.b	wet
	beq.s	.j9
	cmp.l	#WATERZ-SURFBAND,pz
	blt.s	.j2
	move.l	#JUMP,vz
	bra.s	.j9
.j2	cmp.l	#SWIM,vz
	bge.s	.j9
	move.l	#SWIM,vz
.j9	; gravity (a quarter of it in the water, and slow sinking)
	move.w	dt,d0
	mulu	#GRAVITY,d0
	tst.b	wet
	beq.s	.g1
	lsr.l	#2,d0
.g1	sub.l	d0,vz
	tst.b	wet
	beq.s	.g2
	cmp.l	#-SINKMAX,vz
	bge.s	.g2
	move.l	#-SINKMAX,vz
.g2	; the step up and down: on the ground, reach down for it; else vz for dt ticks
	tst.b	ground
	beq.s	.z0
	tst.l	vz
	bgt.s	.z0
	clr.l	vz
	move.l	#-STEPDOWN,d5
	bra.s	.z3
.z0	moveq	#0,d5
	move.l	vz,d0
	move.w	dt,d1
	bra.s	.z2
.z1	add.l	d0,d5
.z2	dbra	d1,.z1
.z3	; TRACE from where the player is to there
	PUTL	px,M_TRACE+4
	PUTL	py,M_TRACE+8
	PUTL	pz,M_TRACE+12
	move.l	px,d0
	add.l	d6,d0
	LEL	d0
	move.l	d0,M_TRACE+16
	move.l	py,d0
	add.l	d7,d0
	LEL	d0
	move.l	d0,M_TRACE+20
	move.l	pz,d0
	add.l	d5,d0
	LEL	d0
	move.l	d0,M_TRACE+24
	SETLIST	MOVELIST		; (the lift where it is now, then the move)
	move.b	d0,IO_G3_GO
	move.l	TRACERES+4,d0
	LEL	d0
	move.l	d0,px
	move.l	TRACERES+8,d0
	LEL	d0
	move.l	d0,py
	move.l	TRACERES+12,d0
	LEL	d0
	move.l	d0,pz
	move.b	TRACERES+34,d2		; the flags
	btst	#1,d2			; stuck in something: up a little, out of it
	beq.s	.s0
	add.l	#$1000,pz
.s0	btst	#2,d2			; on the ground: on the lift?
	sne	ground
	clr.b	riding
	tst.b	ground
	beq.s	.air
	tst.b	TRACERES+32		; (the mover: 0 the lift, $FF none)
	seq	riding
	bra.s	.fell
.air	btst	#0,d2			; a ceiling: the jump ends
	beq.s	.fell
	move.l	TRACERES+24,d0		; (the normal's z)
	LEL	d0
	cmp.l	#-$8000,d0
	bgt.s	.fell
	tst.l	vz
	ble.s	.fell
	clr.l	vz
.fell	cmp.l	#-$40000,pz		; out of the room somehow: back to the start
	bge.s	.done
	bsr	reset
.done	rts

; the view leans a little while strafing: a quarter of the way a tick
lean:
	move.w	strafe,d1
	muls	#ROLLAMT,d1		; d1 = where it goes
	move.w	roll,d0
	move.w	dt,d2
	bra.s	.l2
.l1	move.w	d1,d3
	sub.w	d0,d3
	asr.w	#2,d3
	bne.s	.l3
	move.w	d1,d0
	bra.s	.l2
.l3	add.w	d3,d0
.l2	dbra	d2,.l1
	move.w	d0,roll
	rts

; the compass's needle, turned for the yaw: north (y) the crystal's color, south the metal's
compass:
	move.w	#$4000,d0
	sub.w	yaw,d0			; north, against the way the player looks
	bsr	sincos
	asl.l	#2,d0			; d2, d3 = 4 sin, 4 cos (16.16)
	move.l	d0,d2
	asl.l	#2,d1
	move.l	d1,d3
	; the tip: 12 along (-sin, -cos) from the middle; the tail the other way
	move.l	d2,d4
	add.l	d2,d4
	add.l	d2,d4			; d4 = 12 sin
	move.l	d3,d5
	add.l	d3,d5
	add.l	d3,d5			; d5 = 12 cos
	lea	L_COMPASS+6,a0
	move.l	d4,d0
	neg.l	d0
	bsr	.x
	move.l	d5,d0
	neg.l	d0
	bsr	.y
	lea	L_COMPASS+6+56,a0
	move.l	d4,d0
	bsr	.x
	move.l	d5,d0
	bsr	.y
	; the sides: 4 along (cos, -sin), and the other way, in both triangles
	lea	L_COMPASS+6+17,a0
	bsr	.side
	lea	L_COMPASS+6+56+34,a0
	bsr	.side
	lea	L_COMPASS+6+34,a0
	bsr	.oside
	lea	L_COMPASS+6+56+17,a0
.oside	move.l	d3,d0
	neg.l	d0
	bsr	.x
	move.l	d2,d0
	bra.s	.y
.side	move.l	d3,d0
	bsr	.x
	move.l	d2,d0
	neg.l	d0
	bra.s	.y
	; the corner at a0: x = COMPX + d0 (16.16), y likewise; bytes (odd addresses)
.x	add.l	#$8000,d0
	swap	d0
	add.w	#COMPX,d0
	move.b	d0,(a0)
	lsr.w	#8,d0
	move.b	d0,1(a0)
	rts
.y	add.l	#$8000,d0
	swap	d0
	add.w	#COMPY,d0
	move.b	d0,2(a0)
	lsr.w	#8,d0
	move.b	d0,3(a0)
	rts

; the help line in the status bar, with the character plotter
hud:
	move.w	#24,d0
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
	dc.b	"WASD/ARROWS WALK  SHIFT RUN  SPACE JUMP/SWIM  M MOUSE  Q QUIT",0
	even

px:		ds.l	1		; the player's box: its middle (16.16)
py:		ds.l	1
pz:		ds.l	1
vz:		ds.l	1		; its speed up, a tick
liftz:		ds.l	1		; the lift's top
ldelta:		ds.l	1		; how far it went this frame
yaw:		ds.w	1
pitch:		ds.w	1
roll:		ds.w	1
liftdir:	ds.w	1		; 1 up, -1 down, 0 waiting
ltimer:		ds.w	1		; ticks still to wait
cryang:		ds.w	1		; the crystal's turn
dt:		ds.w	1		; ticks since the last frame
lastticks:	ds.w	1
turn:		ds.w	1		; this frame's: -1, 0, 1
fwd:		ds.w	1
strafe:		ds.w	1
oldmode:	ds.b	1
back:		ds.b	1		; the page drawn on
prevm:		ds.b	1		; M as it was
jump:		ds.b	1		; this frame's: $FF Space held, M pressed, Shift held
togglem:	ds.b	1
run:		ds.b	1
ground:		ds.b	1		; $FF standing on something
riding:		ds.b	1		; $FF on the lift
wet:		ds.b	1		; $FF in the water
	even

	dcb.b	DATA-*,0		; the data at $30000
	incbin	"mesh3dgfx.bin"
