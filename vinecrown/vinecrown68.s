; vinecrown68.s - Vinecrown, a first person climb of an overgrown jungle ziggurat, for the
; 68000. vinecrown816.a is the same for the 65816. It runs on the 3D hardware's stage 3
; (docs/3d.md): textured triangles with light maps, and collision against them.
;
; Load it at $20000 and run it: ./bload -a 20000h vinecrown/vinecrown68.bin, then G 20000.
; W A S D or the arrows walk and turn, Shift runs, Space jumps (and swims), F, Ctrl or the
; left mouse button swings the machete, M turns mouse look on and off, T the sound on and
; off, Q quits. The sound effects (vinesnd.py, at $200000) play through audio/snddrv68.i.
;
; vinegen.py built the data: the common part (VINECOMMON, at $30000: the textures, the
; creatures' models, the lists drawn before and after the world) and the phase (PHASE7, the
; ziggurat, at $400000: its level, light maps, things, tables and lists, found through the
; header at its start). The program loads them, and the sounds (VINESND, at $200000), from
; /GAMES/VC with the MLI when it starts. Each frame the program reads the keys and the mouse,
; moves the stones (gates, crushers, platforms) and cuts vines, moves the player (TRACE),
; swings the machete, runs the enemies (a sight line and a move each: SIGHTLIST and
; ENEMYLIST, one TRACE an enemy), picks things up, throws the darts, and draws the frame
; (PRELIST, the phase's world list, POSTLIST), the status bar and the messages.

	include	"vinecommon.i"
SOUNDS		equ	$200000		; vinesnd.bin
MLI		equ	$1010		; the MLI's vector (docs/mli-asm.md)
MLI_OPEN	equ	$c8
MLI_READ	equ	$ca
MLI_CLOSE	equ	$cc
E_EOF		equ	$4c		; the MLI's end of file
E_BADDATA	equ	$ff		; (ours: not a Vinecrown phase)

IO_MOUSE_BUTTON	equ	$dffc0c
IO_MOUSE_STROBE	equ	$dffc0d
IO_MOUSEQ_SIZE	equ	$dffc0e
IO_MOUSEQ_CLEAR	equ	$dffc0f
IO_KEYQ_SIZE	equ	$dffc00
IO_KEYQ_WAITING	equ	$dffc01
IO_KEYQ_DEQUEUE	equ	$dffc02
IO_KEYQ_CLEAR	equ	$dffc03
IO_CON_CLS	equ	$dffc10
IO_CON_CHAROUT	equ	$dffc12
IO_CON_REGISTER	equ	$dffc13		; (prints IO_CON_CHAROUT)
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
IO_FX_C		equ	$dffe1c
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
K_F		equ	$09
K_M		equ	$10
K_Q		equ	$14
K_T		equ	$17
K_S		equ	$16
K_W		equ	$1a
K_SPACE		equ	$2c
K_RIGHT		equ	$4f
K_LEFT		equ	$50
K_DOWN		equ	$51
K_UP		equ	$52
K_LCTRL		equ	$e0
K_LSHIFT	equ	$e1
K_RCTRL		equ	$e4
K_RSHIFT	equ	$e5

TURNRATE	equ	300		; binary angle steps a tick (60 ticks a second)
WALKRATE	equ	$0d00		; 16.16 units a tick: 3 a second
RUNRATE		equ	$1a00		; and running, 6
QTURN		equ	2048		; a turn key without the key map: 1/32 of a turn
MOUSETURN	equ	12		; binary angle steps a mouse pixel
MOUSEPITCH	equ	12
MAXPITCH	equ	14000		; how far up and down the view looks (77 degrees)
GRAVITY		equ	$ff		; 16.16 units a tick a tick: 14 a second a second
JUMP		equ	$1555		; a jump's speed up: 5 a second
SWIM		equ	$0aaa		; swimming up: 2.5 a second
SINKMAX		equ	$0444		; sinking in the water: at most 1 a second
SURFBAND	equ	$2800		; this near the water's surface, Space jumps out
STEPDOWN	equ	$8ccc		; on the ground, each move reaches 0.55 down for it
FALLV		equ	$2400		; landing faster than this (8.4 a second) hurts
ROLLAMT		equ	600		; the view's lean while strafing
MAXHEALTH	equ	100
FRUITHP		equ	30
SWINGT		equ	18		; the machete's swing, ticks
SWINGHIT	equ	7		; the tick it lands
REACH		equ	$1b333		; 1.7: the machete's reach
VINEREACH	equ	$1d99a		; 1.85: and for cutting vines
KNOCK		equ	$1800		; an enemy's knock back, a tick
HURTT		equ	14		; ticks an enemy reels
DEADT		equ	90		; ticks it lies dead
ALERTT		equ	180		; ticks it hunts after it last saw the player
COOLDOWN	equ	50		; ticks between an enemy's strikes
SNDFAR		equ	$c0000		; sounds farther than 12 aren't heard
DARTFAR		equ	$50000		; (the darts': 5)
LANDV		equ	$0d00		; landing faster than this (3 a second) thuds
TITLETURN	equ	40		; the title's view turns this much a tick
GATERATE	equ	$0444		; gates sink 1 a second
CRUSHFALL	equ	$2222		; crushers fall 8 a second
CRUSHRISE	equ	$0555		; and rise 1.25
CRUSHUP		equ	70		; ticks up
CRUSHDOWN	equ	40		; ticks down
CRUSHDMG	equ	30
PLATRATE	equ	$0444		; platforms: 1 a second
PLATWAIT	equ	150
DARTRATE	equ	$2000		; darts fly 8 a second
DARTPERIOD	equ	75
DARTDMG		equ	10
SPIKEDMG	equ	6
TINTRED		equ	$f00
POOLTINT	equ	$038
POOLAMT		equ	80

; an enemy, in RAM
E_X		equ	0		; the box's center (16.16)
E_Y		equ	4
E_Z		equ	8
E_VZ		equ	12
E_KBX		equ	16		; knock back, a tick
E_KBY		equ	20
E_MX		equ	24		; this frame's move
E_MY		equ	28
E_DIST		equ	32		; the distance to the player (across)
E_TYPE		equ	36		; (words)
E_STATE		equ	38		; 0 asleep, 1 waiting, 2 hunting, 3 striking, 4 reeling, 5 dead, 6 gone
E_HP		equ	40
E_TIMER		equ	42
E_ALERT		equ	44
E_ANIM		equ	46
E_FLAGS		equ	48
E_GROUND	equ	50		; (bytes)
E_FACE		equ	52		; (words) the way it faces (binary angle)
E_LIGHT		equ	54		; the LMUL row its triangles are lit by (-1: none yet)
ESZ		equ	56
ETURN		equ	500		; an enemy turns this much a tick (binary angle)

; a mover, in RAM
MV_Z		equ	0		; its height (the matrix's z)
MV_DZ		equ	4		; how far it moved this frame
MV_STATE	equ	8
MV_TIMER	equ	10
MSZ		equ	12

; the enemy type table (vinegen.py; little endian)
ET_HXY		equ	16
ET_HZ		equ	20
ET_SPEED	equ	24
ET_REACH	equ	28
ET_HP		equ	32
ET_DMG		equ	34
ET_WINDUP	equ	36
ET_SIGHT	equ	40
ET_POSE		equ	44		; (bytes) its first pose's number in POSEADDR
ET_WSH		equ	45		; the walk's frames: ticks a frame (a shift)
ET_ISH		equ	46		; the idle frames' (a shift)
ET_STRK		equ	47		; the wind up's frames a tick (/256)
ET_NTRI		equ	48		; (words, little endian) its triangles
ET_LBASE	equ	52		; (long, little endian) its triangles' own light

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

; run the list at \1 (uses d0)
	macro	RUN
	move.l	#\1,d0
	move.b	d0,IO_G3_LIST
	lsr.l	#8,d0
	move.b	d0,IO_G3_LIST+1
	lsr.l	#8,d0
	move.b	d0,IO_G3_LIST+2
	move.b	d0,IO_G3_GO
	endm

; run the list whose address is in the long \1 (uses d0)
	macro	RUNV
	move.l	\1,d0
	move.b	d0,IO_G3_LIST
	lsr.l	#8,d0
	move.b	d0,IO_G3_LIST+1
	lsr.l	#8,d0
	move.b	d0,IO_G3_LIST+2
	move.b	d0,IO_G3_GO
	endm

; \2 = the count in the word \1, less one, for dbra; to \3 if there are none
	macro	COUNT
	move.w	\1,\2
	subq.w	#1,\2
	bmi	\3
	endm

; the long \1 into \2, little endian (uses d0)
	macro	PUTL
	move.l	\1,d0
	LEL	d0
	move.l	d0,\2
	endm

; the address register \2 = the little endian long at \1 (uses \3)
	macro	GETA
	move.l	\1,\3
	LEL	\3
	move.l	\3,\2
	endm

; \2 = the little endian long at \1
	macro	GETL
	move.l	\1,\2
	LEL	\2
	endm

	org	$20000

start:
	movem.l	d0-d7/a0-a6,-(sp)
	bsr	loadall			; the data, the sounds and the phase, from /GAMES/VC
	beq.s	.ok
	bsr	loadfail		; (couldn't: say why, back to the monitor)
	movem.l	(sp)+,d0-d7/a0-a6
	rts
.ok	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	clr.b	IO_GR_SPRITES_ON
	clr.l	IO_GR_LAYER
	move.b	d0,IO_KEYQ_CLEAR
	move.b	d0,IO_MOUSEQ_CLEAR
	RUNV	ph_init			; the collision mesh
	bsr	snd_init
	clr.w	pitch
	clr.b	prevm
	clr.b	prevatk
	move.b	#1,back			; draw on page 1 while 0 is shown
	clr.b	IO_VIEWPAGE
	bsr	newgame
	st	title			; the title first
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
	bsr	input
	tst.b	quitnow
	bne	quit
	tst.b	togglet			; T: the sound on or off (the driver's modes: all, silent)
	beq.s	.t1
	bsr	snd_cycle
	cmp.w	#1,snd_mode
	bne.s	.t1
	bsr	snd_cycle
.t1	tst.b	title			; the title: the view turns slowly till the game begins
	beq.s	.gm
	tst.b	togglem			; (M and T work here too)
	beq.s	.tm
	eor.b	#$80,IO_MOUSE_REL
.tm	move.b	d0,IO_MOUSE_TAKE	; (the mouse's motion isn't wanted yet)
	move.w	dt,d0
	mulu	#TITLETURN,d0
	add.w	d0,yaw
	tst.b	jumpnew			; Space, F, Ctrl or a click: begin
	bne.s	.go
	tst.b	attack
	beq.s	.td
.go	tst.b	clicked			; (begun by a click: mouse look on)
	beq.s	.go1
	or.b	#$80,IO_MOUSE_REL
.go1	clr.b	title
	bsr	newgame
	st	nojump			; (the Space that began isn't a jump)
.td	bsr	camera
	bsr	drawmachete
	bsr	hudbar
	bra	.mt
.gm	; mouse look
	tst.b	togglem
	beq.s	.m1
	eor.b	#$80,IO_MOUSE_REL
.m1	move.b	d0,IO_MOUSE_TAKE
	move.b	IO_MOUSE_DX+1,d0
	lsl.w	#8,d0
	move.b	IO_MOUSE_DX,d0
	muls	#MOUSETURN,d0
	move.b	IO_MOUSE_DY+1,d2
	lsl.w	#8,d2
	move.b	IO_MOUSE_DY,d2
	muls	#MOUSEPITCH,d2
	tst.b	over			; (dead or won: the view holds still)
	bne.s	.p2
	sub.w	d0,yaw
	move.w	pitch,d1
	ext.l	d1
	sub.l	d2,d1
	cmp.l	#MAXPITCH,d1
	ble.s	.p1
	move.l	#MAXPITCH,d1
.p1	cmp.l	#-MAXPITCH,d1
	bge.s	.p0
	move.l	#-MAXPITCH,d1
.p0	move.w	d1,pitch
	move.w	turn,d0
	muls	dt,d0
	muls	#TURNRATE,d0
	add.w	d0,yaw
.p2	tst.b	over			; Space after the end: again
	beq.s	.play
	tst.b	jumpnew
	beq.s	.play
	bsr	newgame
.play	bsr	movers
	bsr	move
	bsr	machete
	bsr	enemies
	bsr	pickups
	bsr	darts
	bsr	spikes
	bsr	checkwin
	bsr	lean
	bsr	tint
	bsr	camera
	bsr	drawmachete
	bsr	hudbar
	move.w	dt,d0			; the message fades
	sub.w	d0,msgtime
	bpl.s	.mt
	clr.w	msgtime
.mt	; draw on the page that isn't shown
	move.b	back,IO_DRAWPAGE
	RUN	PRELIST			; where it draws, the camera, clear
	RUNV	ph_world		; the phase's world
	RUN	POSTLIST		; the machete, the status bar
	bsr	text
	; show it from the console's next frame; wait until it is shown
	move.b	back,IO_VID_FLIP
.fw	btst	#7,IO_VID_FLIP
	beq.s	.fw1
	tst.b	IO_VIDCONSOLE
	bmi.s	.fw
.fw1	eor.b	#1,back
	bra	loop

quit:
	bsr	snd_quit
	clr.b	IO_MOUSE_REL
	clr.b	IO_VID_TINT_AMT
	clr.b	IO_VIEWPAGE
	clr.b	IO_DRAWPAGE
	move.b	d0,IO_KEYQ_CLEAR
	move.b	d0,IO_MOUSEQ_CLEAR
	move.b	oldmode,IO_VIDMODE
	move.b	#' ',IO_CON_CHAROUT	; (a clean text screen: page 0 held the pictures)
	move.b	d0,IO_CON_CLS
	clr.b	IO_CON_CURSORH
	clr.b	IO_CON_CURSORV
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; ---- input ---------------------------------------------------------------------------------

input:
	clr.w	turn
	clr.w	fwd
	clr.w	strafe
	clr.b	jump
	clr.b	jumpnew
	clr.b	togglem
	clr.b	run
	clr.b	attack
	clr.b	quitnow
	clr.b	togglet
	clr.b	clicked
	; the left mouse button: a press in the mouse queue swings
.mq	tst.b	IO_MOUSEQ_SIZE
	beq.s	.mq1
	cmp.b	#1,IO_MOUSE_STROBE
	bne.s	.mq0
	cmp.b	#1,IO_MOUSE_BUTTON
	bne.s	.mq0
	st	attack
	st	clicked
.mq0	move.b	d0,IO_MOUSE_STROBE
	bra.s	.mq
.mq1	tst.b	IO_KEYMAP_OK
	bpl	queue			; (no key map: tconsole, nconsole)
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
.k10	KEYDOWN	K_SPACE			; Space: held, and the moment it goes down
	sne	d0
	move.b	d0,jump
	move.b	prevjump,d1
	move.b	d0,prevjump
	not.b	d1
	and.b	d1,d0
	move.b	d0,jumpnew
	tst.b	nojump			; (held since the title: no jump till it's let go)
	beq.s	.nj
	tst.b	jump
	bne.s	.nj1
	clr.b	nojump
.nj1	clr.b	jump
	clr.b	jumpnew
.nj	moveq	#0,d0			; F or Ctrl: the moment one goes down
	KEYDOWN	K_F
	beq.s	.a1
	st	d0
.a1	KEYDOWN	K_LCTRL
	beq.s	.a2
	st	d0
.a2	KEYDOWN	K_RCTRL
	beq.s	.a3
	st	d0
.a3	move.b	prevatk,d1
	move.b	d0,prevatk
	not.b	d1
	and.b	d1,d0
	or.b	d0,attack
	KEYDOWN	K_M			; M: the moment it goes down
	sne	d0
	move.b	prevm,d1
	move.b	d0,prevm
	not.b	d1
	and.b	d1,d0
	move.b	d0,togglem
	KEYDOWN	K_T			; T: the moment it goes down
	sne	d0
	move.b	prevt,d1
	move.b	d0,prevt
	not.b	d1
	and.b	d1,d0
	move.b	d0,togglet
	KEYDOWN	K_Q
	sne	quitnow
	move.b	d0,IO_KEYQ_CLEAR	; (the characters aren't wanted)
	rts

; without a key map, each key in the queue is a tenth of a second's step
queue:
	tst.b	IO_KEYQ_SIZE
	beq	.qd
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
	cmp.b	#'f',d0
	beq.s	.qa
	cmp.b	#'m',d0
	beq.s	.qm
	cmp.b	#'q',d0
	beq.s	.qq
	cmp.b	#'t',d0
	beq.s	.qt
.qd	rts
.qt	st	togglet
	rts
.qf	addq.w	#1,fwd
	rts
.qb	subq.w	#1,fwd
	rts
.ql	subq.w	#1,strafe
	rts
.qr	addq.w	#1,strafe
	rts
.qtl	add.w	#QTURN,yaw		; (exactly: 8 keys turn a quarter)
	rts
.qtr	sub.w	#QTURN,yaw
	rts
.qj	st	jump
	st	jumpnew
	rts
.qa	st	attack
	rts
.qm	st	togglem
	rts
.qq	st	quitnow
	rts

; ---- a new game: everything as it starts ---------------------------------------------------------

newgame:
	move.l	ph_startx,px
	move.l	ph_starty,py
	move.l	ph_startz,pz
	move.w	ph_yaw,yaw
	clr.w	pitch
	clr.w	roll
	clr.l	vz
	clr.b	ground
	move.w	#-1,riding
	move.w	#MAXHEALTH,health
	clr.w	idols
	clr.w	flash
	clr.w	swing
	clr.w	spiketime
	clr.b	over
	clr.l	deadeye
	move.w	#300,msgtime
	move.l	#m_start,msgptr
	; the movers where they start
	move.l	ph_movertab,a0
	lea	mvram,a1
	COUNT	ph_nmovers,d7,.mv9
.mv	GETL	16(a0),d0
	move.l	d0,MV_Z(a1)
	clr.l	MV_DZ(a1)
	clr.w	MV_STATE(a1)
	move.w	2(a0),d0		; (the phase: the first wait)
	ror.w	#8,d0
	move.w	d0,MV_TIMER(a1)
	lea	32(a0),a0
	lea	MSZ(a1),a1
	dbra	d7,.mv
.mv9	; the enemies
	move.l	ph_enemies,a0
	lea	enram,a1
	COUNT	ph_nen,d7,.en9
.en	GETL	(a0),d0
	move.l	d0,E_X(a1)
	GETL	4(a0),d0
	move.l	d0,E_Y(a1)
	GETL	8(a0),d0
	move.l	d0,E_Z(a1)
	clr.l	E_VZ(a1)
	clr.l	E_KBX(a1)
	clr.l	E_KBY(a1)
	moveq	#0,d0
	move.b	12(a0),d0
	move.w	d0,E_TYPE(a1)
	move.b	13(a0),d0
	move.w	d0,E_FLAGS(a1)
	sne	d1			; asleep if it waits for idols, else waiting
	ext.w	d1
	addq.w	#1,d1
	move.w	d1,E_STATE(a1)
	bsr	etype			; a2 = its type
	move.w	ET_HP(a2),d0
	ror.w	#8,d0
	move.w	d0,E_HP(a1)
	clr.w	E_TIMER(a1)
	clr.w	E_ALERT(a1)
	move.w	d7,d0			; (each moves out of step with the others)
	mulu	#37,d0
	move.w	d0,E_ANIM(a1)
	clr.b	E_GROUND(a1)
	move.w	14(a0),d0
	ror.w	#8,d0
	move.w	d0,E_FACE(a1)
	move.w	#-1,E_LIGHT(a1)
	lea	16(a0),a0
	lea	ESZ(a1),a1
	dbra	d7,.en
.en9	; the pickups, the darts, the idols in the status bar
	lea	taken,a0
	COUNT	ph_npick,d7,.pk9
.pk	clr.b	(a0)+
	dbra	d7,.pk
.pk9	lea	dartram,a0
	move.l	ph_darts,a1
	COUNT	ph_ndart,d7,.dr9
.dr	clr.l	(a0)+			; the flight so far (-1: none)
	subq.l	#1,-4(a0)
	move.w	12(a1),d0
	ror.w	#8,d0
	move.w	d0,(a0)+		; the timer
	lea	16(a1),a1
	dbra	d7,.dr
.dr9	rts

; a2 = the type table entry of the enemy at a1
etype:
	move.w	E_TYPE(a1),d0
	lsl.w	#6,d0
	lea	ETYPES,a2
	add.w	d0,a2
	rts

; ---- loading: the common data, the sounds and the phase, from /GAMES/VC ----------------------

; Z set if all three loaded; else d0 = the error (the MLI's, or E_BADDATA) and a0 = the
; failing file's path
loadall:
	lea	f_common,a0
	move.l	#COMMON,d1
	bsr	loadfile
	bne.s	.x
	lea	f_sound,a0
	move.l	#SOUNDS,d1
	bsr	loadfile
	bne.s	.x
	lea	f_phase7,a0
	move.l	#PHASE,d1
	bsr	loadfile
	bne.s	.x
	bsr	phaseset
.x	rts

; load the file whose path (a counted string) is at a0 into memory at d1, 32K a READ until
; its end: Z set if it worked, else d0 = the MLI's error (every register but d0 is kept)
loadfile:
	movem.l	d1-d2/d6/a0-a1/a6,-(sp)
	lea	mli_open+1,a1
	move.l	a0,d0
	bsr	put24
	lea	mli_open+4,a1
	move.l	#iobuf,d0
	bsr	put24
	move.b	#MLI_OPEN,d6
	lea	mli_open,a6
	jsr	MLI
	bne.s	.x
	move.b	mli_open+7,mli_read+1	; (its ref_num)
	move.b	mli_open+7,mli_close+1
.r	lea	mli_read+2,a1		; READ 32K more, to d1
	move.l	d1,d0
	bsr	put24
	move.b	#MLI_READ,d6
	lea	mli_read,a6
	jsr	MLI
	bne.s	.e
	moveq	#0,d0			; d1 += how many it read
	move.b	mli_read+8,d0
	lsl.w	#8,d0
	move.b	mli_read+7,d0
	add.l	d0,d1
	bra.s	.r
.e	moveq	#0,d2			; the end of the file: done
	cmp.b	#E_EOF,d0
	beq.s	.c
	move.l	d0,d2			; (another error)
.c	move.b	#MLI_CLOSE,d6
	lea	mli_close,a6
	jsr	MLI
	move.l	d2,d0			; Z set if it worked
.x	movem.l	(sp)+,d1-d2/d6/a0-a1/a6	; (movem keeps the flags)
	rts

; the low 24 bits of d0 at a1, little endian (d0 kept)
put24:
	move.b	d0,(a1)
	ror.l	#8,d0
	move.b	d0,1(a1)
	ror.l	#8,d0
	move.b	d0,2(a1)
	rol.l	#8,d0
	rol.l	#8,d0
	rts

; the phase just loaded at PHASE: check its header, and copy it into ph_world... (big
; endian). Z set if it is good; else d0 = E_BADDATA and a0 = its path
phaseset:
	GETL	PHASE+PH_MAGIC,d0
	cmp.l	#PH_MAGICV,d0
	bne.s	.bad
	lea	PHASE+PH_WORLD,a0
	lea	ph_world,a1
	moveq	#19-1,d2		; 19 addresses
.a	GETL	(a0)+,d0
	move.l	d0,(a1)+
	dbra	d2,.a
	moveq	#8-1,d2			; 8 words
.w	move.w	(a0)+,d0
	ror.w	#8,d0
	move.w	d0,(a1)+
	dbra	d2,.w
	moveq	#13-1,d2		; 13 longs
.l	GETL	(a0)+,d0
	move.l	d0,(a1)+
	dbra	d2,.l
	cmp.w	#MAXEN,ph_nen		; (no more of anything than the tables hold)
	bhi.s	.bad
	cmp.w	#MAXPICK,ph_npick
	bhi.s	.bad
	cmp.w	#MAXDART,ph_ndart
	bhi.s	.bad
	cmp.w	#MAXMOV,ph_nmovers
	bhi.s	.bad
	moveq	#0,d0
	rts
.bad	lea	f_phase7,a0
	move.l	#E_BADDATA,d0
	rts

; couldn't load: "VINECROWN: CAN'T LOAD path (ERROR $xx)" on the text screen (d0 = the
; error, a0 = the path)
loadfail:
	move.l	d0,d2
	lea	t_cant,a1
	bsr	conprint
	moveq	#0,d1			; the path: a counted string
	move.b	(a0)+,d1
	bra.s	.p1
.p	move.b	(a0)+,IO_CON_CHAROUT
	move.b	d0,IO_CON_REGISTER
.p1	dbra	d1,.p
	lea	t_err,a1
	bsr	conprint
	move.b	d2,d0			; the error in hex
	lsr.b	#4,d0
	bsr	conhex
	move.b	d2,d0
	bsr	conhex
	lea	t_err2,a1
	bra	conprint

; the zero-ended string at a1 to the text screen
conprint:
	move.b	(a1)+,d0
	beq.s	.x
	move.b	d0,IO_CON_CHAROUT
	move.b	d0,IO_CON_REGISTER
	bra.s	conprint
.x	rts

; the low 4 bits of d0 as a hex digit to the text screen
conhex:
	and.b	#15,d0
	add.b	#'0',d0
	cmp.b	#'9',d0
	bls.s	.d
	addq.b	#7,d0
.d	move.b	d0,IO_CON_CHAROUT
	move.b	d0,IO_CON_REGISTER
	rts

; ---- little helpers ----------------------------------------------------------------------------

getticks:
	move.b	IO_TICKS+1,d0
	lsl.w	#8,d0
	move.b	IO_TICKS,d0
	rts

; d0 = d0 times d1 (16.16)
fxmul:
	LEL	d0
	move.l	d0,IO_FX_A
	LEL	d1
	move.l	d1,IO_FX_B
	LEL	d1
	move.b	#2,IO_FX_OP
	GETL	IO_FX_R,d0
	rts

; d0 = the sine of the binary angle d0.w, d1 = its cosine (16.16)
sincos:
	and.l	#$ffff,d0
	LEL	d0
	move.l	d0,IO_FX_A
	move.b	#6,IO_FX_OP
	GETL	IO_FX_R,d0
	GETL	IO_FX_R+4,d1
	rts

; d0.w = the binary angle of the vector d0, d1
atan2:
	LEL	d0
	move.l	d0,IO_FX_A
	LEL	d1
	move.l	d1,IO_FX_B
	move.b	#7,IO_FX_OP
	GETL	IO_FX_R,d0
	rts

; d0 = the length of the vector d0, d1
hypot:
	LEL	d0
	move.l	d0,IO_FX_A
	LEL	d1
	move.l	d1,IO_FX_B
	move.b	#9,IO_FX_OP
	GETL	IO_FX_R,d0
	rts

; d0 = d0 cos d2 + d1 sin d2: how far the vector d0, d1 goes along the angle d2.w
along:
	LEL	d0
	move.l	d0,IO_FX_A
	LEL	d1
	move.l	d1,IO_FX_B
	move.l	d2,d0
	and.l	#$ffff,d0
	LEL	d0
	move.l	d0,IO_FX_C
	move.b	#11,IO_FX_OP
	GETL	IO_FX_R,d0
	rts

; d0.b = the light at d0, d1, d2 (x, y, z: 16.16), from the light grid
lightat:
	sub.l	ph_gridz0,d2
	asr.l	#8,d2			; half units of height
	asr.l	#7,d2
	bpl.s	.z0
	moveq	#0,d2
.z0	cmp.l	#37,d2
	ble.s	.z1
	moveq	#37,d2
.z1	swap	d0
	ext.l	d0
	bpl.s	.x0
	moveq	#0,d0
.x0	moveq	#0,d3
	move.w	ph_gridw,d3
	subq.l	#1,d3
	cmp.l	d3,d0
	ble.s	.x1
	move.l	d3,d0
.x1	swap	d1
	ext.l	d1
	bpl.s	.y0
	moveq	#0,d1
.y0	moveq	#0,d3
	move.w	ph_gridh,d3
	subq.l	#1,d3
	cmp.l	d3,d1
	ble.s	.y1
	move.l	d3,d1
.y1	mulu	ph_gridh,d2
	add.l	d1,d2
	mulu	ph_gridw,d2
	add.l	d0,d2
	move.l	ph_lgrid,a0
	move.b	(a0,d2.l),d0
	rts

; the player takes d0.w damage
hurt:
	tst.b	over
	bne.s	.d
	sub.w	d0,health
	move.w	#170,flash
	moveq	#SFX_HURT,d0
	tst.w	health
	bgt.s	.h1
	moveq	#SFX_DEAD,d0
.h1	bsr	sfx
	tst.w	health
	bgt.s	.d
	clr.w	health
	move.b	#1,over			; (1: fallen)
	move.l	#m_dead,msgptr
	move.w	#30000,msgtime
.d	rts

; a message: a0
say:
	move.l	a0,msgptr
	move.w	#200,msgtime
	rts

; ---- the sounds -------------------------------------------------------------------------------

; effect d0 straight ahead. Keeps every register
sfx:
	move.l	d1,-(sp)
	moveq	#0,d1
	bsr	sfx_play
	move.l	(sp)+,d1
	rts

; effect d0 from x d1, y d2 (16.16): panned by where it is from the way the player looks,
; and not heard farther than SNDFAR (sfxnear: DARTFAR). Keeps every register
sfxnear:
	movem.l	d0-d4,-(sp)
	move.l	#DARTFAR,d4
	bra.s	sfxr
sfxat:
	movem.l	d0-d4,-(sp)
	move.l	#SNDFAR,d4
sfxr	move.w	d0,d3
	move.l	d1,d0
	sub.l	px,d0
	move.l	d2,d1
	sub.l	py,d1
	movem.l	d0-d1,-(sp)
	bsr	hypot
	cmp.l	d4,d0
	movem.l	(sp)+,d0-d1		; (the flags stay)
	bhs.s	.x
	bsr	atan2			; its angle, less the yaw: the sine says how far left
	sub.w	yaw,d0
	bsr	sincos
	asr.l	#1,d0
	move.l	d0,d1
	asr.l	#2,d1
	sub.l	d1,d0			; (3/4 of the way to the side at most)
	neg.l	d0
	move.l	d0,d1
	moveq	#0,d0
	move.w	d3,d0
	bsr	sfx_play
.x	movem.l	(sp)+,d0-d4
	rts

; the enemy at a1 makes its sound d0 (0 noticing, 1 striking, 2 hit, 3 dying). Keeps every
; register
esfx:
	movem.l	d0-d2/a0,-(sp)
	move.w	E_TYPE(a1),d1
	lsl.w	#2,d1
	add.w	d1,d0
	lea	esounds,a0
	moveq	#0,d1
	move.b	(a0,d0.w),d1
	move.l	d1,d0
	move.l	E_X(a1),d1
	move.l	E_Y(a1),d2
	bsr	sfxat
	movem.l	(sp)+,d0-d2/a0
	rts

; the crusher a0's effect d0: heard only in the ground floor's rooms. Keeps every register
csfx:
	bsr	onground
	beq.s	.x
	bsr	msfx
.x	rts

; NE if the player is in the temple's ground floor rooms, where the crushers and darts are
; heard (HEARCRUSH: cells x0 <= x < x1, y0 <= y < y1, the player below HEARZ). Keeps every
; register
onground:
	movem.l	d1-d4/a1,-(sp)
	move.l	pz,d1
	cmp.l	ph_hearz,d1
	bge.s	.no
	move.w	px,d1			; (the cell: the whole parts)
	move.w	py,d2
	move.l	ph_hear,a1
	COUNT	ph_nhear,d3,.no
.r	moveq	#0,d4
	move.b	(a1),d4
	cmp.w	d4,d1
	blt.s	.n
	move.b	2(a1),d4
	cmp.w	d4,d1
	bge.s	.n
	move.b	1(a1),d4
	cmp.w	d4,d2
	blt.s	.n
	move.b	3(a1),d4
	cmp.w	d4,d2
	bge.s	.n
	moveq	#1,d4			; (NE; movem keeps the flags)
	bra.s	.x
.n	addq.l	#4,a1
	dbra	d3,.r
.no	moveq	#0,d4			; (EQ)
.x	movem.l	(sp)+,d1-d4/a1
	rts

; the effect of mover a0 at its place
msfx:
	movem.l	d1-d2,-(sp)
	GETL	20(a0),d1
	GETL	24(a0),d2
	bsr	sfxat
	movem.l	(sp)+,d1-d2
	rts

; ---- the movers -------------------------------------------------------------------------------

movers:
	move.l	ph_movertab,a0
	lea	mvram,a1
	moveq	#0,d7			; (the mover's number)
	tst.w	ph_nmovers
	beq	.end
.next	move.l	MV_Z(a1),d6		; d6 = where it is
	move.l	d6,d5			; d5 = where it was
	GETL	8(a0),d3		; d3, d4 = its low and high
	GETL	12(a0),d4
	move.w	dt,d2
	moveq	#0,d0
	move.b	(a0),d0
	beq	.gate
	cmp.b	#1,d0
	beq	.crush
	cmp.b	#2,d0
	beq	.plat
	bra	.set			; (vines: cut by the machete)
.gate	; it sinks once the idols it wants are found
	moveq	#0,d0
	move.b	1(a0),d0
	cmp.w	idols,d0
	bgt.s	.sealed
	cmp.l	d3,d6
	ble	.set
	tst.w	MV_STATE(a1)
	bne.s	.g1
	move.w	#1,MV_STATE(a1)
	moveq	#SFX_GRIND,d0
	bsr	msfx
	move.l	a0,-(sp)
	lea	m_gate,a0
	bsr	say
	move.l	(sp)+,a0
.g1	mulu	#GATERATE,d2
	sub.l	d2,d6
	cmp.l	d3,d6
	bge	.set
	move.l	d3,d6
	bra	.set
.sealed	; near it, sealed: say what it wants
	bsr	nearmover
	bcc	.set
	tst.w	msgtime
	bne	.set
	move.l	d0,-(sp)
	moveq	#SFX_THUNK,d0
	bsr	sfx
	move.l	(sp)+,d0
	move.l	a0,-(sp)
	lea	m_seal2,a0
	cmp.b	#2,d0
	beq.s	.s2
	lea	m_seal3,a0
.s2	bsr	say
	move.l	(sp)+,a0
	bra	.set
.crush	move.w	MV_STATE(a1),d0
	beq.s	.cwait			; 0 up, waiting
	cmp.w	#1,d0
	beq.s	.cfall
	cmp.w	#2,d0
	beq.s	.cwait			; 2 down, waiting
	; 3 rising
	mulu	#CRUSHRISE,d2
	add.l	d2,d6
	cmp.l	d4,d6
	blt	.set
	move.l	d4,d6
	clr.w	MV_STATE(a1)
	move.w	#CRUSHUP,MV_TIMER(a1)
	bra	.set
.cwait	sub.w	d2,MV_TIMER(a1)
	bgt	.set
	addq.w	#1,MV_STATE(a1)
	bra	.set
.cfall	mulu	#CRUSHFALL,d2
	sub.l	d2,d6
	; the player under it: hurt, and it goes back up
	bsr	under
	bcc.s	.cf1
	move.w	#3,MV_STATE(a1)
	move.l	d5,d6
	moveq	#SFX_CRUSH,d0
	bsr	csfx
	move.w	#CRUSHDMG,d0
	bsr	hurt
	bra	.set
.cf1	cmp.l	d3,d6
	bgt	.set
	move.l	d3,d6
	moveq	#SFX_CRUSH,d0		; (slammed down)
	bsr	csfx
	move.w	#2,MV_STATE(a1)
	move.w	#CRUSHDOWN,MV_TIMER(a1)
	bra	.set
.plat	move.w	MV_STATE(a1),d0
	bne.s	.p1
	; 0 waiting
	sub.w	d2,MV_TIMER(a1)
	bgt	.set
	move.w	#1,MV_STATE(a1)		; up from the bottom, down from the top
	cmp.l	d3,d6
	beq	.set
	move.w	#2,MV_STATE(a1)
	bra	.set
.p1	mulu	#PLATRATE,d2
	cmp.w	#1,d0
	bne.s	.pdown
	add.l	d2,d6
	cmp.l	d4,d6
	blt	.set
	move.l	d4,d6
	bra.s	.pstop
.pdown	sub.l	d2,d6
	bsr	under			; (on the player: back up)
	bcc.s	.pd1
	move.w	#1,MV_STATE(a1)
	move.l	d5,d6
	bra.s	.set
.pd1	cmp.l	d3,d6
	bgt.s	.set
	move.l	d3,d6
.pstop	clr.w	MV_STATE(a1)
	move.w	#PLATWAIT,MV_TIMER(a1)
.set	move.l	d6,MV_Z(a1)
	sub.l	d5,d6
	move.l	d6,MV_DZ(a1)
	move.l	MV_Z(a1),d0		; into its matrix in the world list and in MOVERS
	LEL	d0
	GETL	4(a0),d1
	move.l	d1,a2
	move.l	d0,48(a2)
	move.w	d7,d1
	lsl.w	#6,d1
	move.l	ph_mmovers,a2
	add.w	#60,a2
	move.l	d0,(a2,d1.w)
	lea	32(a0),a0
	lea	MSZ(a1),a1
	addq.w	#1,d7
	cmp.w	ph_nmovers,d7
	blt	.next
.end	rts

; C set if the player is within 1.8 of the mover at a0 across, and level with it (d6: its z)
nearmover:
	movem.l	d0-d1,-(sp)
	GETL	20(a0),d0
	sub.l	px,d0
	GETL	24(a0),d1
	sub.l	py,d1
	bsr	hypot
	cmp.l	#$1cccc,d0
	bhs.s	.no
	move.l	pz,d0			; and level with it (d6, its bottom: 2.5 high)
	sub.l	d6,d0
	cmp.l	#-$10000,d0
	blt.s	.no
	cmp.l	#$38000,d0
	bgt.s	.no
	movem.l	(sp)+,d0-d1
	ori.b	#1,ccr
	rts
.no	movem.l	(sp)+,d0-d1
	andi.b	#$fe,ccr
	rts

; C set if the block of the mover at a0 (2 x 2, its bottom at d6) is coming down on the
; player: over the player's square, its bottom below the head, and the player not on it
under:
	movem.l	d0-d1,-(sp)
	GETL	20(a0),d0
	sub.l	px,d0
	bpl.s	.u1
	neg.l	d0
.u1	cmp.l	#$14000,d0		; (1 + the box's 1/4)
	bhs.s	.no
	GETL	24(a0),d0
	sub.l	py,d0
	bpl.s	.u2
	neg.l	d0
.u2	cmp.l	#$14000,d0
	bhs.s	.no
	move.l	pz,d0
	cmp.l	d6,d0
	bge.s	.no			; (on it)
	add.l	#HALFZ,d0
	cmp.l	d6,d0
	blt.s	.no
	movem.l	(sp)+,d0-d1
	ori.b	#1,ccr
	rts
.no	movem.l	(sp)+,d0-d1
	andi.b	#$fe,ccr
	rts

; ---- the player ---------------------------------------------------------------------------------

; Z clear if height d0 is under the water's surface with px, py over the pool
inpool:
	cmp.l	ph_waterz,d0
	bge.s	.no
	move.l	px,d0
	cmp.l	ph_poolx0,d0
	blt.s	.no
	cmp.l	ph_poolx1,d0
	bgt.s	.no
	move.l	py,d0
	cmp.l	ph_pooly0,d0
	blt.s	.no
	cmp.l	ph_pooly1,d0
	bgt.s	.no
	moveq	#1,d0
	rts
.no	moveq	#0,d0
	rts

move:
	moveq	#0,d6			; d6, d7 = the step across
	moveq	#0,d7
	tst.b	over
	bne	.still
	move.w	fwd,d0
	or.w	strafe,d0
	beq	.still
	move.w	yaw,d0
	bsr	sincos
	move.l	d0,d2			; sin
	move.l	d1,d3			; cos
	moveq	#0,d4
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
.rn	mulu	dt,d1
	move.l	d4,d0
	bsr	fxmul
	move.l	d0,d6
	move.l	d5,d0
	bsr	fxmul
	move.l	d0,d7
	move.w	dt,d0			; (the machete bobs while walking)
	add.w	d0,bob
.still	; on a mover: it carries the player
	move.w	riding,d0
	bmi.s	.r0
	mulu	#MSZ,d0
	lea	mvram,a0
	move.l	MV_DZ(a0,d0.w),d0
	add.l	d0,pz
.r0	move.l	pz,d0
	bsr	inpool
	sne	d0
	move.b	wet,d1
	move.b	d0,wet
	beq.s	.w0
	tst.b	d1
	bne.s	.w0
	moveq	#SFX_SPLASH,d0		; into the water
	bsr	sfx
.w0	tst.b	over
	bne.s	.j9
	tst.b	jump
	beq.s	.j9
	tst.b	ground
	beq.s	.j1
	move.l	#JUMP,vz
	clr.b	ground
	moveq	#SFX_JUMP,d0
	bsr	sfx
	bra.s	.j9
.j1	tst.b	wet
	beq.s	.j9
	move.l	ph_waterz,d0
	sub.l	#SURFBAND,d0
	cmp.l	pz,d0
	bgt.s	.j2
	move.l	#JUMP,vz
	bra.s	.j9
.j2	cmp.l	#SWIM,vz
	bge.s	.j9
	move.l	#SWIM,vz
.j9	move.l	vz,lastvz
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
.g2	tst.b	ground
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
.z3	move.l	ph_mtrace,a0		; the player's TRACE in the move list
	PUTL	px,4(a0)
	PUTL	py,8(a0)
	PUTL	pz,12(a0)
	move.l	px,d0
	add.l	d6,d0
	LEL	d0
	move.l	d0,16(a0)
	move.l	py,d0
	add.l	d7,d0
	LEL	d0
	move.l	d0,20(a0)
	move.l	pz,d0
	add.l	d5,d0
	LEL	d0
	move.l	d0,24(a0)
	RUNV	ph_move			; (the movers where they are now, then the move)
	GETL	TRACERES+4,d0
	move.l	d0,px
	GETL	TRACERES+8,d0
	move.l	d0,py
	GETL	TRACERES+12,d0
	move.l	d0,pz
	move.b	TRACERES+34,d2
	btst	#1,d2			; stuck: up a little
	beq.s	.s0
	add.l	#$1000,pz
.s0	move.b	ground,d3		; (on the ground before)
	btst	#2,d2
	sne	ground
	move.w	#-1,riding
	tst.b	ground
	beq.s	.air
	moveq	#0,d0			; on a mover?
	move.b	TRACERES+32,d0
	cmp.b	#$ff,d0
	beq.s	.nr
	move.w	d0,riding
.nr	move.b	TRACERES+33,surf
	tst.b	d3			; landing: a thud, and landing hard hurts
	bne.s	.fell
	cmp.l	#-LANDV,lastvz
	bgt.s	.fell
	moveq	#SFX_LAND,d0
	bsr	sfx
	move.l	lastvz,d0
	neg.l	d0
	sub.l	#FALLV,d0
	ble.s	.fell
	lsr.l	#8,d0
	bsr	hurt
	bra.s	.fell
.air	clr.b	surf
	btst	#0,d2			; a ceiling: the jump ends
	beq.s	.fell
	GETL	TRACERES+24,d0
	cmp.l	#-$8000,d0
	bgt.s	.fell
	tst.l	vz
	ble.s	.fell
	clr.l	vz
.fell	cmp.l	#-$a0000,pz		; out of the world somehow: back to the start
	bge.s	.done
	move.l	ph_startx,px
	move.l	ph_starty,py
	move.l	ph_startz,pz
	clr.l	vz
.done	rts

; standing in a spike pit hurts
spikes:
	tst.b	ground
	beq.s	.no
	cmp.b	#2,surf
	bne.s	.no
	move.w	dt,d0
	sub.w	d0,spiketime
	bgt.s	.d
	move.w	#20,spiketime
	move.w	#SPIKEDMG,d0
	bra	hurt
.no	clr.w	spiketime
.d	rts

; at the altar with the three idols: the end
checkwin:
	tst.b	over
	bne.s	.d
	cmp.w	#3,idols
	blt.s	.d
	cmp.l	#$80000,pz
	blt.s	.d
	move.l	ph_altarx,d0
	sub.l	px,d0
	move.l	ph_altary,d1
	sub.l	py,d1
	bsr	hypot
	cmp.l	#$16666,d0
	bhs.s	.d
	move.b	#2,over			; (2: won)
	moveq	#SFX_WIN,d0
	bsr	sfx
	move.l	#m_won,msgptr
	move.w	#30000,msgtime
.d	rts

; the view leans a little while strafing
lean:
	move.w	strafe,d1
	muls	#ROLLAMT,d1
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

; the screen tint: red when hurt (fading), blue under water
tint:
	move.w	dt,d0
	lsl.w	#2,d0
	sub.w	d0,flash
	bpl.s	.t0
	clr.w	flash
.t0	move.w	flash,d1
	beq.s	.t1
	move.b	#TINTRED&$ff,IO_VID_TINT
	move.b	#TINTRED>>8,IO_VID_TINT+1
	move.b	d1,IO_VID_TINT_AMT
	rts
.t1	move.l	pz,d0
	add.l	#EYE,d0
	bsr	inpool
	beq.s	.t2
	move.b	#POOLTINT&$ff,IO_VID_TINT
	move.b	#POOLTINT>>8,IO_VID_TINT+1
	move.b	#POOLAMT,IO_VID_TINT_AMT
	rts
.t2	clr.b	IO_VID_TINT_AMT
	rts

; the camera into the list (fallen: the eyes sink to the floor)
camera:
	move.l	ph_skym,d0		; the sky's dome goes with the player (if there is one)
	beq.s	.c9
	move.l	d0,a0
	PUTL	px,16(a0)
	PUTL	py,32(a0)
	PUTL	pz,48(a0)
.c9	cmp.b	#1,over
	bne.s	.c0
	cmp.l	#$5000,deadeye
	bge.s	.c0
	move.w	dt,d0
	mulu	#$100,d0
	add.l	d0,deadeye
.c0	PUTL	px,L_CAMERA+4
	PUTL	py,L_CAMERA+8
	move.l	pz,d0
	add.l	#EYE,d0
	sub.l	deadeye,d0
	LEL	d0
	move.l	d0,L_CAMERA+12
	move.w	yaw,d0
	ror.w	#8,d0
	move.w	d0,L_CAMERA+16
	move.w	pitch,d0
	ror.w	#8,d0
	move.w	d0,L_CAMERA+18
	move.w	roll,d0
	cmp.b	#1,over
	bne.s	.c1
	move.w	#3000,d0		; (fallen: the view on its side)
.c1	ror.w	#8,d0
	move.w	d0,L_CAMERA+20
	rts

; ---- the machete --------------------------------------------------------------------------------

machete:
	tst.w	swing
	bne.s	.sw
	tst.b	over
	bne.s	.d
	tst.b	attack
	beq.s	.d
	move.w	#SWINGT,swing
	moveq	#SFX_SWING,d0
	bra	sfx
.sw	move.w	swing,d1		; the tick it lands passes: hit
	move.w	d1,d0
	sub.w	dt,d0
	bpl.s	.s1
	moveq	#0,d0
.s1	move.w	d0,swing
	cmp.w	#SWINGT-SWINGHIT,d1
	ble.s	.d
	cmp.w	#SWINGT-SWINGHIT,d0
	bgt.s	.d
	bsr	hitenemies
	bsr	cutvines
.d	rts

; every enemy in front of the player within reach takes a blow
hitenemies:
	lea	enram,a1
	COUNT	ph_nen,d7,.x
.e	move.w	E_STATE(a1),d0
	cmp.w	#5,d0
	bge	.n			; (dead, gone)
	bsr	etype
	move.l	E_Z(a1),d0		; near enough in height
	sub.l	pz,d0
	bpl.s	.h0
	neg.l	d0
.h0	cmp.l	#$14000,d0
	bhs	.n
	move.l	E_X(a1),d0
	sub.l	px,d0
	move.l	E_Y(a1),d1
	sub.l	py,d1
	movem.l	d0-d1,-(sp)
	bsr	hypot
	move.l	d0,d4			; d4 = the distance
	movem.l	(sp)+,d0-d1
	GETL	ET_HXY(a2),d3
	add.l	#REACH,d3
	cmp.l	d3,d4
	bge	.n
	move.w	yaw,d2
	bsr	along			; d0 = how far ahead
	move.l	d4,d1
	lsr.l	#1,d1			; ahead at least half the distance (60 degrees each way)
	cmp.l	d1,d0
	blt	.n
	; a hit: it reels back, and dies at no health left
	move.w	yaw,d0
	bsr	sincos
	move.l	d0,d5			; sin
	move.l	d1,d0			; cos
	move.l	#KNOCK,d1
	bsr	fxmul
	move.l	d0,E_KBX(a1)
	move.l	d5,d0
	move.l	#KNOCK,d1
	bsr	fxmul
	move.l	d0,E_KBY(a1)
	move.w	#ALERTT,E_ALERT(a1)
	moveq	#2,d0			; (its sound hit)
	bsr	esfx
	subq.w	#1,E_HP(a1)
	bgt.s	.reel
	move.w	#5,E_STATE(a1)
	move.w	#DEADT,E_TIMER(a1)
	moveq	#3,d0			; (and dying)
	bsr	esfx
	bra.s	.n
.reel	move.w	#4,E_STATE(a1)
	move.w	#HURTT,E_TIMER(a1)
.n	lea	ESZ(a1),a1
	dbra	d7,.e
.x	rts

; a vine curtain in front within reach is cut
cutvines:
	move.l	ph_movertab,a0
	lea	mvram,a1
	COUNT	ph_nmovers,d7,.x
.v	cmp.b	#3,(a0)
	bne.s	.n
	tst.w	MV_STATE(a1)
	bne.s	.n
	GETL	20(a0),d0
	sub.l	px,d0
	GETL	24(a0),d1
	sub.l	py,d1
	movem.l	d0-d1,-(sp)
	bsr	hypot
	move.l	d0,d4
	movem.l	(sp)+,d0-d1
	cmp.l	#VINEREACH,d4
	bge.s	.n
	move.w	yaw,d2
	bsr	along
	tst.l	d0
	ble.s	.n
	move.w	#1,MV_STATE(a1)		; cut: out of the world
	moveq	#SFX_CUT,d0
	bsr	msfx
	GETL	8(a0),d0
	move.l	d0,MV_Z(a1)
	move.l	a0,-(sp)
	lea	m_vine,a0
	bsr	say
	move.l	(sp)+,a0
.n	lea	32(a0),a0
	lea	MSZ(a1),a1
	dbra	d7,.v
.x	rts

; the machete's two triangles on the screen: turned about its grip, swinging, bobbing
MPX		equ	418		; the grip
MPY		equ	262
MLEN		equ	170
MHW		equ	17
AIDLE		equ	-2200
ARAISE		equ	6500
AEND		equ	-11500
drawmachete:
	moveq	#SWINGT,d1		; d1 = the ticks since the swing began
	sub.w	swing,d1
	tst.w	swing
	bne.s	.a0
	move.w	#AIDLE,d0		; idle
	bra.s	.a3
.a0	cmp.w	#4,d1
	bge.s	.a1
	move.w	#ARAISE-AIDLE,d0	; raising: 4 ticks
	muls	d1,d0
	asr.l	#2,d0
	add.w	#AIDLE,d0
	bra.s	.a3
.a1	cmp.w	#10,d1
	bge.s	.a2
	subq.w	#4,d1			; the cut: 6 ticks
	move.w	#AEND-ARAISE,d0
	muls	d1,d0
	divs	#6,d0
	add.w	#ARAISE,d0
	bra.s	.a3
.a2	sub.w	#10,d1			; back: 8 ticks
	move.w	#AIDLE-AEND,d0
	muls	d1,d0
	asr.l	#3,d0
	add.w	#AEND,d0
.a3	bsr	sincos			; d0 = sin, d1 = cos (16.16) -> /4 to fit a word
	asr.l	#2,d0
	asr.l	#2,d1
	move.w	d0,d4			; d4 = sin/4, d5 = cos/4
	move.w	d1,d5
	; the grip bobs while walking
	move.w	bob,d0
	mulu	#700,d0
	bsr	sincos
	asr.l	#8,d0
	asr.l	#6,d0			; +-4 pixels
	move.w	#MPX,d6
	add.w	d0,d6
	asr.l	#8,d1
	asr.l	#7,d1
	bpl.s	.b0
	neg.l	d1
.b0	move.w	#MPY,d7
	add.w	d1,d7			; d6, d7 = the grip
	; d = (sin, -cos) along the blade, p = (cos, sin) across it
	lea	L_MACHETE+6,a0
	move.w	#-MHW,d0		; c0 = P - p hw + d L
	move.w	#MLEN,d1
	bsr	.corner
	lea	L_MACHETE+6+56,a0
	bsr	.corner
	lea	L_MACHETE+6+17,a0	; c1 = P + p hw + d L
	move.w	#MHW,d0
	move.w	#MLEN,d1
	bsr	.corner
	lea	L_MACHETE+6+34,a0	; c2 = P + p hw
	move.w	#MHW,d0
	moveq	#0,d1
	bsr	.corner
	lea	L_MACHETE+6+56+17,a0
	bsr	.corner
	lea	L_MACHETE+6+56+34,a0	; c3 = P - p hw
	move.w	#-MHW,d0
	moveq	#0,d1
	; the corner at a0: P + p d0 + d d1, as bytes (odd addresses)
.corner	movem.l	d0-d3,-(sp)
	move.w	d0,d2
	muls	d5,d2			; across x: d0 cos
	move.w	d1,d3
	muls	d4,d3			; along x: d1 sin
	add.l	d3,d2
	asr.l	#8,d2
	asr.l	#6,d2
	add.w	d6,d2
	move.b	d2,(a0)
	lsr.w	#8,d2
	move.b	d2,1(a0)
	move.w	d0,d2
	muls	d4,d2			; across y: d0 sin
	move.w	d1,d3
	muls	d5,d3			; along y: -d1 cos
	sub.l	d3,d2
	asr.l	#8,d2
	asr.l	#6,d2
	add.w	d7,d2
	move.b	d2,2(a0)
	lsr.w	#8,d2
	move.b	d2,3(a0)
	movem.l	(sp)+,d0-d3
	rts

; the health bar's length and the idols in the status bar
hudbar:
	move.w	health,d0
	mulu	#BARW,d0
	divu	#MAXHEALTH,d0
	add.w	#BARX,d0
	lea	L_HBAR+6+17,a0
	bsr.s	.x
	lea	L_HBAR+6+34,a0
	bsr.s	.x
	lea	L_HBAR+6+56+17,a0
	bsr.s	.x
	lea	L_HUD+6+32+30,a0	; the idols: bright once found
	moveq	#0,d1
.i	moveq	#50,d2
	cmp.w	idols,d1
	bge.s	.i1
	move.b	#255,d2
.i1	move.b	d2,(a0)
	lea	32(a0),a0
	addq.w	#1,d1
	cmp.w	#3,d1
	blt.s	.i
	rts
.x	move.b	d0,(a0)
	move.w	d0,d1
	lsr.w	#8,d1
	move.b	d1,1(a0)
	rts

; ---- the enemies ----------------------------------------------------------------------------------

enemies:
	; wake the sleepers once enough idols are found
	lea	enram,a1
	COUNT	ph_nen,d7,.x
.w	tst.w	E_STATE(a1)
	bne.s	.w1
	move.w	E_FLAGS(a1),d0
	moveq	#2,d1
	btst	#0,d0
	bne.s	.w0
	moveq	#3,d1
.w0	cmp.w	idols,d1
	bgt.s	.w1
	move.w	#2,E_STATE(a1)
	move.w	#ALERTT,E_ALERT(a1)
	lea	m_wake,a0
	cmp.l	msgptr,a0		; (once, however many wake)
	beq.s	.w2
	moveq	#SFX_STIR,d0
	bsr	sfx
.w2	bsr	say
.w1	lea	ESZ(a1),a1
	dbra	d7,.w
	; the sight lines: from each awake enemy's eyes to the player's
	lea	enram,a1
	move.l	ph_sight,a3
	move.w	ph_nen,d7
	subq.w	#1,d7
.s	bsr	etype
	move.l	E_X(a1),d0
	move.l	E_Y(a1),d1
	move.l	E_Z(a1),d2
	GETL	ET_HZ(a2),d3
	asr.l	#1,d3
	add.l	d3,d2
	LEL	d0
	move.l	d0,4(a3)
	LEL	d1
	move.l	d1,8(a3)
	LEL	d2
	move.l	d2,12(a3)
	move.l	4(a3),16(a3)		; (the end: the start, unless it looks)
	move.l	8(a3),20(a3)
	move.l	12(a3),24(a3)
	move.w	E_STATE(a1),d0
	beq.s	.s1
	cmp.w	#5,d0
	bge.s	.s1
	move.l	px,d0
	LEL	d0
	move.l	d0,16(a3)
	move.l	py,d0
	LEL	d0
	move.l	d0,20(a3)
	move.l	pz,d0
	add.l	#EYE,d0
	LEL	d0
	move.l	d0,24(a3)
.s1	lea	52(a3),a3
	lea	ESZ(a1),a1
	dbra	d7,.s
	RUNV	ph_sight
	; each one's mind, and its move
	lea	enram,a1
	move.l	ph_enlist,a3
	move.l	ph_sres,a4
	moveq	#0,d7
.e	bsr	think
	lea	52(a3),a3
	lea	40(a4),a4
	lea	ESZ(a1),a1
	addq.w	#1,d7
	cmp.w	ph_nen,d7
	blt.s	.e
	RUNV	ph_enlist
	; where they ended, and their pictures
	lea	enram,a1
	move.l	ph_eres,a3
	move.l	ph_enmodel,a4
	move.w	ph_nen,d7
	subq.w	#1,d7
.r	bsr	settle
	lea	40(a3),a3
	lea	16(a4),a4
	lea	ESZ(a1),a1
	dbra	d7,.r
.x	rts

; the enemy at a1 decides, and its TRACE at a3 is filled in (its sight line's result at a4)
think:
	bsr	etype
	clr.l	E_MX(a1)
	clr.l	E_MY(a1)
	move.l	px,d0			; d0, d1 = to the player
	sub.l	E_X(a1),d0
	move.l	py,d1
	sub.l	E_Y(a1),d1
	movem.l	d0-d1,-(sp)
	bsr	hypot
	move.l	d0,E_DIST(a1)
	movem.l	(sp)+,d0-d1
	move.w	E_STATE(a1),d2
	beq	.grav			; asleep
	cmp.w	#5,d2
	blt.s	.alive
	cmp.w	#6,d2
	beq	.none			; gone
	move.w	dt,d3			; dead: lies there a while
	sub.w	d3,E_TIMER(a1)
	bgt	.grav
	move.w	#6,E_STATE(a1)
	bra	.none
.alive	; sees the player (no wall between, near enough, the player alive)?
	tst.b	over
	bne.s	.nosee
	btst	#0,34(a4)
	bne.s	.nosee
	GETL	ET_SIGHT(a2),d3
	cmp.l	E_DIST(a1),d3
	blt.s	.nosee
	move.w	#ALERTT,E_ALERT(a1)
.nosee	move.w	dt,d3
	sub.w	d3,E_ALERT(a1)
	bpl.s	.al
	clr.w	E_ALERT(a1)
.al	add.w	d3,E_ANIM(a1)
	cmp.w	#4,d2
	beq	.reel
	cmp.w	#3,d2
	beq	.strike
	; waiting or hunting (E_TIMER: the pause after a strike)
	move.w	dt,d3
	sub.w	d3,E_TIMER(a1)
	bpl.s	.cd
	clr.w	E_TIMER(a1)
.cd	tst.w	E_ALERT(a1)
	beq	.grav
	cmp.w	#1,d2			; (it has just seen the player: its sound)
	bne.s	.cd1
	move.l	d0,-(sp)		; (d0, d1: to the player, for the walk)
	moveq	#0,d0
	bsr	esfx
	move.l	(sp)+,d0
.cd1	move.w	#2,E_STATE(a1)
	tst.b	over
	bne	.grav
	GETL	ET_REACH(a2),d3		; near enough to strike?
	cmp.l	E_DIST(a1),d3
	blt.s	.walk
	tst.w	E_TIMER(a1)
	bne	.grav
	move.l	E_Z(a1),d3
	sub.l	pz,d3
	bpl.s	.zz
	neg.l	d3
.zz	cmp.l	#$18000,d3
	bhs.s	.walk
	move.w	#3,E_STATE(a1)
	move.w	ET_WINDUP(a2),d3
	ror.w	#8,d3
	move.w	d3,E_TIMER(a1)
	bra	.grav
.walk	cmp.l	#$c000,E_DIST(a1)	; (not into the player)
	blt	.grav
	bsr	atan2			; toward the player
	bsr	sincos
	move.l	d0,d4			; sin
	move.l	d1,d0			; cos
	GETL	ET_SPEED(a2),d1
	mulu	dt,d1
	bsr	fxmul
	move.l	d0,E_MX(a1)
	move.l	d4,d0
	bsr	fxmul
	move.l	d0,E_MY(a1)
	bra	.grav
.strike	move.w	dt,d3
	sub.w	d3,E_TIMER(a1)
	bgt	.grav
	; the blow lands if the player is still in reach; then a pause
	move.w	#2,E_STATE(a1)
	move.w	#COOLDOWN,E_TIMER(a1)
	moveq	#1,d0
	bsr	esfx
	GETL	ET_REACH(a2),d3
	add.l	#$6000,d3
	cmp.l	E_DIST(a1),d3
	blt	.grav
	move.l	E_Z(a1),d3
	sub.l	pz,d3
	bpl.s	.z2
	neg.l	d3
.z2	cmp.l	#$18000,d3
	bhs	.grav
	move.w	ET_DMG(a2),d0
	ror.w	#8,d0
	bsr	hurt
	bra.s	.grav
.reel	move.w	dt,d4			; knock back: kbx, kby a tick
	bra.s	.k1
.k0	move.l	E_KBX(a1),d3
	add.l	d3,E_MX(a1)
	move.l	E_KBY(a1),d3
	add.l	d3,E_MY(a1)
.k1	dbra	d4,.k0
	move.w	dt,d3
	sub.w	d3,E_TIMER(a1)
	bgt.s	.grav
	move.w	#2,E_STATE(a1)
.grav	; gravity, and its TRACE: from where it is by the move
	move.w	dt,d0
	mulu	#GRAVITY,d0
	sub.l	d0,E_VZ(a1)
	tst.b	E_GROUND(a1)
	beq.s	.g1
	tst.l	E_VZ(a1)
	bgt.s	.g1
	clr.l	E_VZ(a1)
	move.l	#-STEPDOWN,d5
	bra.s	.g3
.g1	moveq	#0,d5
	move.l	E_VZ(a1),d0
	move.w	dt,d1
	bra.s	.g2
.gl	add.l	d0,d5
.g2	dbra	d1,.gl
.g3	move.l	E_X(a1),d0
	LEL	d0
	move.l	d0,4(a3)
	move.l	E_Y(a1),d0
	LEL	d0
	move.l	d0,8(a3)
	move.l	E_Z(a1),d0
	LEL	d0
	move.l	d0,12(a3)
	move.l	E_X(a1),d0
	add.l	E_MX(a1),d0
	LEL	d0
	move.l	d0,16(a3)
	move.l	E_Y(a1),d0
	add.l	E_MY(a1),d0
	LEL	d0
	move.l	d0,20(a3)
	move.l	E_Z(a1),d0
	add.l	d5,d0
	LEL	d0
	move.l	d0,24(a3)
	rts
.none	move.l	E_X(a1),d0		; (no move)
	LEL	d0
	move.l	d0,4(a3)
	move.l	d0,16(a3)
	move.l	E_Y(a1),d0
	LEL	d0
	move.l	d0,8(a3)
	move.l	d0,20(a3)
	move.l	#$fff60000,d0		; (out of the way, far below)
	LEL	d0
	move.l	d0,12(a3)
	move.l	d0,24(a3)
	rts

; the enemy at a1 takes its TRACE's result at a3; its model's commands at a4 (ENMODEL)
settle:
	bsr	etype
	move.w	E_STATE(a1),d0
	cmp.w	#6,d0
	beq	.hide
	GETL	4(a3),d0
	move.l	d0,E_X(a1)
	GETL	8(a3),d0
	move.l	d0,E_Y(a1)
	GETL	12(a3),d0
	move.l	d0,E_Z(a1)
	btst	#2,34(a3)
	sne	E_GROUND(a1)
	cmp.l	#-$a0000,E_Z(a1)	; (fell out of the world)
	bge.s	.in
	move.w	#6,E_STATE(a1)
	bra	.hide
.in	; facing: toward the player while it hunts, else the way it moves; it turns smoothly
	move.w	E_STATE(a1),d0
	cmp.w	#4,d0
	bhs.s	.fk			; (reeling or dead: no turn)
	cmp.w	#2,d0
	blo.s	.fm
	move.l	px,d0
	sub.l	E_X(a1),d0
	move.l	py,d1
	sub.l	E_Y(a1),d1
	bra.s	.ft
.fm	move.l	E_MX(a1),d0
	move.l	E_MY(a1),d1
	move.l	d0,d2
	or.l	d1,d2
	beq.s	.fk
.ft	bsr	atan2
	sub.w	E_FACE(a1),d0		; the turn wanted
	move.w	dt,d1
	mulu	#ETURN,d1
	cmp.w	#$7fff,d1
	bls.s	.t0
	move.w	#$7fff,d1
.t0	cmp.w	d1,d0
	ble.s	.t1
	move.w	d1,d0
.t1	neg.w	d1
	cmp.w	d1,d0
	bge.s	.t2
	move.w	d1,d0
.t2	add.w	d0,E_FACE(a1)
.fk	; the matrix: turned by the facing, at its feet
	GETA	(a4),a0,d0
	move.w	E_FACE(a1),d0
	bsr	sincos
	LEL	d1
	move.l	d1,4(a0)		; cos  -sin
	move.l	d1,24(a0)		; sin   cos
	LEL	d0
	move.l	d0,20(a0)
	LEL	d0
	neg.l	d0
	LEL	d0
	move.l	d0,8(a0)
	PUTL	E_X(a1),16(a0)
	PUTL	E_Y(a1),32(a0)
	GETL	ET_HZ(a2),d1
	move.l	E_Z(a1),d0
	sub.l	d1,d0
	LEL	d0
	move.l	d0,48(a0)
	; the pose (d1: its number within the type's)
	move.w	E_STATE(a1),d0
	moveq	#P_SLEEP,d1
	tst.w	d0
	beq	.pz
	moveq	#P_HURT,d1
	cmp.w	#4,d0
	beq	.pz
	cmp.w	#5,d0
	bne.s	.p1
	move.w	#DEADT,d1		; dead: falls over a frame each 4 ticks
	sub.w	E_TIMER(a1),d1
	lsr.w	#2,d1
	cmp.w	#5,d1
	bls.s	.p0
	moveq	#5,d1
.p0	add.w	#P_DEAD0,d1
	bra	.pz
.p1	cmp.w	#3,d0
	bne.s	.p3
	move.w	ET_WINDUP(a2),d1	; striking: the wind up's frames by the time so far
	ror.w	#8,d1
	sub.w	E_TIMER(a1),d1
	bpl.s	.p2
	moveq	#0,d1
.p2	moveq	#0,d2
	move.b	ET_STRK(a2),d2
	mulu	d2,d1
	lsr.l	#8,d1
	cmp.w	#3,d1
	bls.s	.p2a
	moveq	#3,d1
.p2a	add.w	#P_STRIKE0,d1
	bra.s	.pz
.p3	cmp.w	#2,d0			; just after a blow: the blow, then its follow through
	bne.s	.p5
	move.w	E_TIMER(a1),d2
	moveq	#P_STRIKE0+4,d1
	cmp.w	#COOLDOWN-12,d2
	bgt.s	.pz
	moveq	#P_STRIKE0+5,d1
	cmp.w	#COOLDOWN-24,d2
	bgt.s	.pz
.p5	moveq	#0,d2			; walking or standing
	move.b	ET_ISH(a2),d2
	moveq	#0,d1			; (IDLE0)
	tst.l	E_MX(a1)
	bne.s	.p6
	tst.l	E_MY(a1)
	beq.s	.p7
.p6	move.b	ET_WSH(a2),d2
	moveq	#P_WALK0,d1
.p7	move.w	E_ANIM(a1),d3
	lsr.w	d2,d3
	and.w	#7,d3
	add.w	d3,d1
.pz	moveq	#0,d0
	move.b	ET_POSE(a2),d0
	add.w	d0,d1
	lsl.w	#2,d1
	lea	POSEADDR,a0
	move.l	(a0,d1.w),d0		; (little endian both)
	GETA	4(a4),a0,d1
	move.l	d0,4(a0)
	; the light: the light grid's level here (or a flash while it reels), on each triangle's own
	move.l	E_X(a1),d0
	move.l	E_Y(a1),d1
	move.l	E_Z(a1),d2
	bsr	lightat
	moveq	#0,d1
	move.b	d0,d1
	lsr.w	#4,d1
	cmp.w	#4,E_STATE(a1)
	bne.s	.l0
	moveq	#16,d1
.l0	cmp.w	E_LIGHT(a1),d1
	beq.s	.l9
	move.w	d1,E_LIGHT(a1)
	lsl.w	#8,d1
	lea	LMUL,a0
	add.w	d1,a0			; (the row)
	GETA	ET_LBASE(a2),a5,d2
	GETA	8(a4),a6,d2
	lea	40(a6),a6		; (the first triangle's light)
	move.w	ET_NTRI(a2),d2
	ror.w	#8,d2
	subq.w	#1,d2
	moveq	#0,d0
.l1	move.b	(a5)+,d0
	move.b	(a0,d0.w),(a6)
	lea	36(a6),a6
	dbra	d2,.l1
.l9	rts
.hide	GETA	(a4),a0,d0
	move.l	#$000038ff,48(a0)	; (z -200: out of sight)
	rts

; ---- pickups and darts ---------------------------------------------------------------------------

pickups:
	move.l	ph_pickups,a0
	lea	taken,a1
	move.l	ph_sprpick,a4
	COUNT	ph_npick,d7,.x
.p	tst.b	(a1)
	bne	.hid
	GETL	8(a0),d4		; the bottom
	move.l	8(a0),8(a4)
	tst.b	12(a0)
	beq.s	.p0
	move.w	ticksum,d0		; (idols bob)
	mulu	#500,d0
	bsr	sincos
	asr.l	#4,d0
	add.l	d0,d4
	add.l	#$4000,d4
	move.l	d4,d0
	LEL	d0
	move.l	d0,8(a4)
.p0	tst.b	over
	bne	.n
	GETL	(a0),d0
	sub.l	px,d0
	GETL	4(a0),d1
	sub.l	py,d1
	bsr	hypot
	cmp.l	#$c000,d0
	bge	.n
	move.l	pz,d0
	sub.l	d4,d0
	bmi	.n
	cmp.l	#$18000,d0
	bge	.n
	tst.b	12(a0)
	bne.s	.idol
	cmp.w	#MAXHEALTH,health	; fruit: only when hurt
	bge	.n
	add.w	#FRUITHP,health
	cmp.w	#MAXHEALTH,health
	ble.s	.f1
	move.w	#MAXHEALTH,health
.f1	st	(a1)
	moveq	#SFX_FRUIT,d0
	bsr	sfx
	move.l	a0,-(sp)
	lea	m_fruit,a0
	bsr	say
	move.l	(sp)+,a0
	bra.s	.hid
.idol	st	(a1)
	addq.w	#1,idols
	moveq	#SFX_IDOL,d0
	bsr	sfx
	move.l	a0,-(sp)
	lea	m_idol1,a0
	cmp.w	#1,idols
	beq.s	.i1
	lea	m_idol2,a0
	cmp.w	#2,idols
	beq.s	.i1
	lea	m_idol3,a0
.i1	bsr	say
	move.l	(sp)+,a0
.hid	move.l	#$000038ff,8(a4)
.n	lea	16(a0),a0
	addq.l	#1,a1
	lea	32(a4),a4
	dbra	d7,.p
.x	move.w	dt,d0
	add.w	d0,ticksum
	rts

; the dart throwers: each throws a dart every DARTPERIOD ticks, which flies south across the
; corridor and hurts the player it meets
darts:
	move.l	ph_darts,a0
	lea	dartram,a1
	move.l	ph_sprdart,a4
	COUNT	ph_ndart,d7,.x
.d	move.w	dt,d0
	sub.w	d0,4(a1)
	bgt.s	.fly
	move.w	#DARTPERIOD,4(a1)
	clr.l	(a1)			; thrown
	bsr	onground		; (heard only on the ground floor, like the crushers)
	beq.s	.fly
	movem.l	d1-d2,-(sp)
	GETL	(a0),d1
	GETL	4(a0),d2
	moveq	#SFX_DART,d0
	bsr	sfxnear
	movem.l	(sp)+,d1-d2
.fly	move.l	(a1),d1
	bmi.s	.hid
	move.w	dt,d0
	mulu	#DARTRATE,d0
	add.l	d0,d1
	cmp.l	ph_dartlen,d1
	bge.s	.gone
	move.l	d1,(a1)
	GETL	4(a0),d2		; y = the start's less the flight
	sub.l	d1,d2
	GETL	(a0),d3
	GETL	8(a0),d4
	move.l	d3,d0			; meets the player?
	sub.l	px,d0
	bpl.s	.a0
	neg.l	d0
.a0	cmp.l	#$5800,d0
	bhs.s	.show
	move.l	d2,d0
	sub.l	py,d0
	bpl.s	.a1
	neg.l	d0
.a1	cmp.l	#$5800,d0
	bhs.s	.show
	move.l	d4,d0
	sub.l	pz,d0
	bpl.s	.a2
	neg.l	d0
.a2	cmp.l	#HALFZ,d0
	bhs.s	.show
	move.w	#DARTDMG,d0
	bsr	hurt
.gone	move.l	#-1,(a1)
.hid	move.l	#$000038ff,8(a4)
	bra.s	.n
.show	move.l	d3,d0
	LEL	d0
	move.l	d0,(a4)
	move.l	d2,d0
	LEL	d0
	move.l	d0,4(a4)
	sub.l	#$3000,d4
	LEL	d4
	move.l	d4,8(a4)
.n	lea	16(a0),a0
	addq.l	#6,a1
	lea	32(a4),a4
	dbra	d7,.d
.x	rts

; ---- the words on the screen ------------------------------------------------------------------

text:
	move.b	#1,IO_GR_CHAR_SCALE
	clr.b	IO_GR_CHAR_BG
	move.b	#$80,IO_GR_CHAR_BG+1	; (no background)
	move.w	#$aaa,d0
	move.w	#8,d1
	move.w	#263,d2
	lea	helptext,a0
	bsr	print
	tst.b	title
	bne	ttext
	tst.w	msgtime			; the message, in the bar
	beq.s	.t1
	tst.b	over
	bne.s	.t1
	move.w	#$fe8,d0
	move.w	#256,d1
	move.w	#247,d2
	move.l	msgptr,a0
	bsr	print
.t1	tst.b	over			; the end: big, in the middle of the view
	beq.s	.d
	move.b	#2,IO_GR_CHAR_SCALE
	move.l	msgptr,a0
	bsr	strlen
	mulu	#12,d0
	move.w	#240,d1
	lsr.w	#1,d0
	sub.w	d0,d1
	move.w	#$fd6,d0
	cmp.b	#1,over
	bne.s	.t2
	move.w	#$f44,d0
.t2	move.w	#96,d2
	move.l	msgptr,a0
	bsr	print
	move.w	#$fff,d0
	move.w	#240-19*6,d1
	move.w	#128,d2
	lea	m_again,a0
	bsr	print
.d	rts

; the title's words, over the view
ttext:
	move.b	#4,IO_GR_CHAR_SCALE
	move.w	#$7d5,d0
	move.w	#36,d2
	lea	t_name,a0
	moveq	#24,d3
	bsr	cprint
	move.b	#1,IO_GR_CHAR_SCALE
	clr.b	IO_GR_CHAR_BG+1		; (on black, to be read over the view)
	moveq	#6,d3
	move.w	#$dcb,d0
	move.w	#82,d2
	lea	t_tag,a0
	bsr	cprint
	move.w	#$fff,d0
	move.w	#112,d2
	lea	t_mouse0,a0
	btst	#7,IO_MOUSE_REL
	beq.s	.m0
	lea	t_mouse1,a0
.m0	bsr	cprint
	move.w	#126,d2
	lea	t_snd1,a0
	tst.w	snd_mode
	beq.s	.s0
	lea	t_snd0,a0
.s0	bsr	cprint
	move.w	#$fe8,d0
	move.w	#156,d2
	lea	t_begin,a0
	bsr	cprint
	move.w	#$aaa,d0
	move.w	#170,d2
	lea	t_quit,a0
	bra	cprint

; the string at a0 across the middle of the view at y d2, in color d0, its characters d3
; wide
cprint:
	move.l	d0,-(sp)
	bsr	strlen
	mulu	d3,d0
	lsr.w	#1,d0
	move.w	#240,d1
	sub.w	d0,d1
	move.l	(sp),d0
	bsr	print
	move.l	(sp)+,d0		; (the color stays for the next)
	rts

; the string at a0 at x d1, y d2, in color d0
print:
	ror.w	#8,d1
	move.w	d1,IO_GR_BLIT_DX
	ror.w	#8,d2
	move.w	d2,IO_GR_BLIT_DY
	move.b	d0,IO_GR_BLIT_COLOR	; (odd addresses: a byte at a time)
	lsr.w	#8,d0
	move.b	d0,IO_GR_BLIT_COLOR+1
.c	move.b	(a0)+,d0
	beq.s	.e
	move.b	d0,IO_GR_CHAR
	bra.s	.c
.e	rts

; d0 = the length of the string at a0
strlen:
	moveq	#0,d0
.l	tst.b	(a0,d0.w)
	beq.s	.e
	addq.w	#1,d0
	bra.s	.l
.e	rts

helptext:	dc.b	"WASD MOVE  SPACE JUMP  F/CTRL/CLICK SWING  M MOUSE  T SOUND  Q QUIT",0
m_start:	dc.b	"CLIMB TO THE SHRINE. FIND 3 IDOLS",0
m_gate:		dc.b	"A GATE SINKS INTO THE STONE",0
m_seal2:	dc.b	"SEALED: IT WANTS TWO IDOLS",0
m_seal3:	dc.b	"SEALED: IT WANTS THREE IDOLS",0
m_vine:		dc.b	"YOU CUT THROUGH THE VINES",0
m_fruit:	dc.b	"SWEET FRUIT RESTORES YOU",0
m_idol1:	dc.b	"A JADE IDOL! (1 OF 3)",0
m_idol2:	dc.b	"A JADE IDOL! (2 OF 3)",0
m_idol3:	dc.b	"THE THIRD IDOL! TO THE SHRINE",0
m_wake:		dc.b	"STONE STIRS SOMEWHERE ABOVE...",0
m_dead:		dc.b	"YOU HAVE FALLEN",0
m_won:		dc.b	"THE CROWN OF VINES IS YOURS",0
m_again:	dc.b	"SPACE TO PLAY AGAIN",0
t_name:		dc.b	"VINECROWN",0
t_tag:		dc.b	" AN OVERGROWN ZIGGURAT. THREE JADE IDOLS. ONE MACHETE. ",0
t_mouse0:	dc.b	" M  MOUSE LOOK: OFF ",0
t_mouse1:	dc.b	" M  MOUSE LOOK: ON  ",0
t_snd0:		dc.b	" T  SOUND: OFF      ",0
t_snd1:		dc.b	" T  SOUND: ON       ",0
t_begin:	dc.b	" SPACE, F OR A CLICK TO BEGIN ",0
t_quit:		dc.b	" Q TO QUIT ",0
	even

f_common:	dc.b	20,"/GAMES/VC/VINECOMMON"
f_sound:	dc.b	17,"/GAMES/VC/VINESND"
f_phase7:	dc.b	16,"/GAMES/VC/PHASE7"
t_cant:		dc.b	13,"VINECROWN: CAN'T LOAD ",0
t_err:		dc.b	" (ERROR $",0
t_err2:		dc.b	")",13,0
	even
; the MLI's parameter tables (little endian, 24 bit pointers: filled in as they are used)
mli_open:	dc.b	3,0,0,0,0,0,0,0		; OPEN: path, I/O buffer, ref_num
mli_read:	dc.b	4,0,0,0,0,0,$80,0,0	; READ: ref_num, buffer, request ($8000), got
mli_close:	dc.b	1,0			; CLOSE: ref_num
	even

; each enemy type's sounds: noticing the player, striking, hit, dying
esounds:	dc.b	SFX_HISS,SFX_LASH,SFX_HIT,SFX_VIPERDIE
		dc.b	SFX_RUSTLE,SFX_LASH,SFX_HIT,SFX_CREEPDIE
		dc.b	SFX_GROAN,SFX_SLAM,SFX_CLANG,SFX_CRUMBLE

	include	"../audio/snddrv68.i"
	include	"vinesnd.i"
	even

; ---- the game's state ---------------------------------------------------------------------------

px:		ds.l	1		; the player's box: its middle (16.16)
py:		ds.l	1
pz:		ds.l	1
vz:		ds.l	1		; its speed up, a tick
lastvz:		ds.l	1
deadeye:	ds.l	1		; how far the eyes have sunk (fallen)
msgptr:		ds.l	1
mvram:		ds.b	MSZ*MAXMOV
	even
enram:		ds.b	ESZ*MAXEN
dartram:	ds.b	6*MAXDART	; per dart: its flight so far (-1 none), the timer
yaw:		ds.w	1
pitch:		ds.w	1
roll:		ds.w	1
riding:		ds.w	1		; the mover stood on (-1 none)
health:		ds.w	1
idols:		ds.w	1
flash:		ds.w	1		; the red tint's strength
swing:		ds.w	1		; ticks left of the machete's swing
spiketime:	ds.w	1
msgtime:	ds.w	1
bob:		ds.w	1
ticksum:	ds.w	1
dt:		ds.w	1
lastticks:	ds.w	1
turn:		ds.w	1
fwd:		ds.w	1
strafe:		ds.w	1
oldmode:	ds.b	1
back:		ds.b	1
prevm:		ds.b	1
prevjump:	ds.b	1
prevatk:	ds.b	1
prevt:		ds.b	1
title:		ds.b	1		; the title is up
nojump:		ds.b	1		; Space held since the title
togglet:	ds.b	1
jump:		ds.b	1
jumpnew:	ds.b	1
togglem:	ds.b	1
run:		ds.b	1
attack:		ds.b	1
clicked:	ds.b	1		; a mouse button press this frame
quitnow:	ds.b	1
ground:		ds.b	1
wet:		ds.b	1
surf:		ds.b	1		; the ground's surface byte
over:		ds.b	1		; 0 playing, 1 fallen, 2 won
taken:		ds.b	MAXPICK
	even
; the phase's header, as the program uses it (big endian; the same order as the header's
; fields from PH_WORLD on: 19 addresses, 8 words, 13 longs)
ph_world:	ds.l	1		; its world list
ph_init:	ds.l	1		; the init list (COLLIDEMESH)
ph_move:	ds.l	1		; the move list (MOVERS, the player's TRACE)
ph_enlist:	ds.l	1		; the enemies' TRACEs
ph_sight:	ds.l	1		; their sight lines
ph_mtrace:	ds.l	1		; the player's TRACE
ph_mmovers:	ds.l	1		; MOVERS
ph_skym:	ds.l	1		; the sky's MATRIX (0: no sky)
ph_enmodel:	ds.l	1		; each enemy's model's commands
ph_eres:	ds.l	1		; the enemies' TRACE results
ph_sres:	ds.l	1		; their sight lines' results
ph_enemies:	ds.l	1		; the tables: the enemies
ph_pickups:	ds.l	1		; the pickups
ph_darts:	ds.l	1		; the dart throwers
ph_movertab:	ds.l	1		; the movers
ph_hear:	ds.l	1		; where the crushers and darts are heard
ph_lgrid:	ds.l	1		; the light grid
ph_sprpick:	ds.l	1		; the pickups' sprites
ph_sprdart:	ds.l	1		; the darts' sprites
ph_nen:		ds.w	1		; how many enemies
ph_npick:	ds.w	1		; pickups
ph_ndart:	ds.w	1		; dart throwers
ph_nmovers:	ds.w	1		; movers
ph_nhear:	ds.w	1		; hearing zones
ph_gridw:	ds.w	1		; the light grid's width, height (cells)
ph_gridh:	ds.w	1
ph_yaw:		ds.w	1		; the way you face at the start
ph_startx:	ds.l	1		; where you start (16.16)
ph_starty:	ds.l	1
ph_startz:	ds.l	1
ph_altarx:	ds.l	1		; the altar
ph_altary:	ds.l	1
ph_poolx0:	ds.l	1		; the pool
ph_poolx1:	ds.l	1
ph_pooly0:	ds.l	1
ph_pooly1:	ds.l	1
ph_waterz:	ds.l	1		; its surface
ph_hearz:	ds.l	1		; the crushers are heard below this
ph_gridz0:	ds.l	1		; the light grid's bottom
ph_dartlen:	ds.l	1		; how far a dart flies
iobuf:		ds.b	1024		; the MLI's buffer for an open file
