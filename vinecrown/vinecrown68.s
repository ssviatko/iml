; vinecrown68.s - Vinecrown, a first person climb of an overgrown jungle ziggurat, for the
; 68000. vinecrown816.a is the same for the 65816. It runs on the 3D hardware's stage 3
; (docs/3d.md): textured triangles with light maps, and collision against them.
;
; Load it at $20000 and run it: ./bload -a 20000h vinecrown/vinecrown68.bin, then G 20000.
; W A S D or the arrows walk and turn, Shift runs, Space jumps (and swims), F, Ctrl or the
; left mouse button swings the machete, M turns mouse look on and off, T the sound on and
; off, Q quits. The sound effects (vinesnd.py, at $2B0000) play through audio/snddrv68.i.
;
; vinegen.py built the data: the common part (VINECOMMON, at $30000: the textures, the
; creatures' models, the lists drawn before and after the world) and the phase (PHASE7, the
; ziggurat, at $400000: its level, light maps, things, tables and lists, found through the
; header at its start). The program loads them, and the sounds (VINESND, at $2B0000), from
; /VC with the MLI when it starts. Each frame the program reads the keys and the mouse,
; moves the stones (gates, crushers, platforms) and cuts vines, moves the player (TRACE),
; swings the machete, runs the enemies (a sight line and a move each: SIGHTLIST and
; ENEMYLIST, one TRACE an enemy), picks things up, throws the darts, and draws the frame
; (PRELIST, the phase's world list, POSTLIST), the status bar and the messages.

	include	"vinecommon.i"
SOUNDS		equ	$2B0000		; vinesnd.bin
MLI		equ	$1010		; the MLI's vector (docs/mli-asm.md)
MLI_OPEN	equ	$c8
MLI_READ	equ	$ca
MLI_CLOSE	equ	$cc
MLI_CREATE	equ	$c0
MLI_WRITE	equ	$cb
E_EOF		equ	$4c		; the MLI's end of file
E_DUP		equ	$47		; (CREATE: the file is there already)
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
IO_RANDBYTE	equ	$dffc21		; (a random byte each read)
IO_DMA		equ	$dffc2e		; (write) do the DMA
IO_DMA_TABLE	equ	$dffc9d		; the DMA's parameter block (3 bytes, little-endian)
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
K_C		equ	$06
K_1		equ	$1e		; (1-9, then 0 at $27)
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
HERBHP		equ	40		; a healing herb
LANTL		equ	200		; the lantern's light at the eye, and its reach (16.16)
LANTR		equ	$70000
TORCHL		equ	255		; the torch's (brighter, farther; less its flicker)
TORCHR		equ	$B0000
TORCHFUEL	equ	4*60*60		; the torch burns 4 minutes
PHASEHP		equ	25		; health restored at a phase's start
STARTLIVES	equ	3
MAXLIVES	equ	9
SVMAGIC		equ	$56435356	; "VCSV": the save file's first bytes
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
DROPG		equ	$ff		; things that fall: the gravity (16.16 a tick a tick)
PUSHV		equ	$1800		; a blow's push: 16.16 units a tick (5.6 a second)
PUSHT		equ	18		; for this many ticks
SPEARDMG	equ	18
PITDMG		equ	25		; a fall into a pit
MUDDMG		equ	5
SINKRATE	equ	$e0		; sinking in mud: 16.16 units a tick
MUDMAX		equ	$c000		; as deep as it pulls you
MUDDEEP		equ	$8000		; this deep it hurts
MUDNOJUMP	equ	$6000		; and this deep you can't jump
HZWAIT		equ	30		; ticks between hurts by fire, steam or thorns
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
E_MODE		equ	56		; (words) its behaviour's own state (0: as a walker)
E_T2		equ	58		; and its timer
E_HOMEX		equ	60		; (longs) where it started (a flier circles it)
E_HOMEY		equ	64
E_HOMEZ		equ	68
E_MZ		equ	72		; a flier's or swimmer's move up, this frame
E_CARRY		equ	76		; (word) a thief: 1 carrying what it stole; a pouncer: its leap hit
ESZ		equ	80
; the behaviours (the type's ET_BEH)
B_POUNCE	equ	1		; stalks, crouches, leaps at you
B_FLY		equ	2		; flies at you, bites, flies off; circles where it started
B_LURK		equ	3		; hangs still till you come under it, then drops
B_THIEF		equ	4		; snatches some treasure and runs; strike it to get it back
B_THROW		equ	5		; keeps its distance and throws spears
B_CLING		equ	6		; swims at you in the water, clings on and drains you till struck
B_WANDER	equ	7		; (the harmless, from here on) grazes, ambles, flees from you
SPREADT		equ	60		; a fire catches from one near that has burned this long (ticks)
SPREADR		equ	$30000		; (within 3 across)
BURNT		equ	700		; a fire that burns out: after this long (ticks)
GAST		equ	150		; a pocket of swamp gas (its flag bit 3) burns this long,
REARMT		equ	420		; and can flare again this long after
JAGNEAR		equ	$60000		; the birds fly off from a jaguar hunting within 6
B_PERCH		equ	8		; sits, flies off when you come near, lands again further on
B_SHOAL		equ	9		; swims round with its shoal, darts off from you
B_GLOW		equ	10		; fireflies: drift round where they started
FLEER		equ	$40000		; a wanderer flees when you come within 4
PERCHR		equ	$38000		; a percher flies off within 3.5
STANDT		equ	50		; ticks the machete is stood down
ASTAND		equ	-6500		; its angle, stood down (the blade tipped over, toward the middle)
SDROP		equ	5		; pixels the grip drops a step (12 steps)
LOADWAIT	equ	180		; ticks of loading before it says so (3 seconds)
LEAPMIN		equ	$28000		; a pouncer leaps from 2.5 to 6.5 away
LEAPMAX		equ	$68000
CROUCHT		equ	28		; ticks it crouches first
LEAPV		equ	$2666		; the leap: 9 a second across, 3.75 up
LEAPVZ		equ	$1000
LEAPGAP		equ	120		; ticks before it leaps again
FLEET		equ	150		; ticks a thief runs off
LURKR		equ	$24000		; a lurker drops when you are within 2.25 across, below it
KEEPNEAR	equ	$38000		; a thrower backs off nearer than 3.5, comes closer past 9
KEEPFAR		equ	$90000
THROWGAP	equ	100		; ticks between its throws
SPEARSPD		equ	$2aaa		; a thrown spear flies 10 a second
DRAINT		equ	45		; a clinger drains its damage this often
; a thrown spear, in RAM (projram)
PR_X		equ	0
PR_Y		equ	4
PR_Z		equ	8
PR_VX		equ	12
PR_VY		equ	16
PR_VZ		equ	20
PR_LIFE		equ	24		; (words) ticks it flies on (0: none)
PR_DMG		equ	26
PR_YAW		equ	28
PRSZ		equ	32
ETURN		equ	500		; an enemy turns this much a tick (binary angle)

; a mover, in RAM
MV_Z		equ	0		; its height (the matrix's z)
MV_DZ		equ	4		; how far it moved this frame
MV_STATE	equ	8
MV_TIMER	equ	10
MV_T		equ	12		; a falling one's speed, a boulder's distance (16.16)
MV_HIT		equ	16		; (a word) ticks till it can hurt again
MSZ		equ	20

; the enemy type table (vinegen.py; little endian)
ET_HXY		equ	16
ET_HZ		equ	20
ET_SPEED	equ	24
ET_REACH	equ	28
ET_HP		equ	32
ET_DMG		equ	34
ET_WINDUP	equ	36
ET_SIGHT	equ	40
ET_POSE		equ	44		; (bytes) its first pose's number in POSEADDR (the low byte: ET_POSEW)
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
	clr.b	vidup
	bsr	loadstart
	bsr	loadall			; the data, the sounds and the phase, from /VC
	beq.s	.ok
	bsr	loadfail		; (couldn't: say why, back to the monitor)
	movem.l	(sp)+,d0-d7/a0-a6
	rts
.ok	move.b	IO_VIDMODE,oldmode
	move.b	#6,IO_VIDMODE
	st	vidup			; (loading from now on says so on the screen)
	clr.b	IO_GR_SPRITES_ON
	clr.l	IO_GR_LAYER
	or.b	#$80,IO_MOUSE_REL	; (mouse look on from the start: M lets the mouse go)
	move.b	d0,IO_KEYQ_CLEAR
	move.b	d0,IO_MOUSEQ_CLEAR
	bsr	snd_init
	clr.w	pitch
	clr.b	prevm
	clr.b	prevatk
	move.b	#1,back			; draw on page 1 while 0 is shown
	clr.b	IO_VIEWPAGE
	bsr	newgame
	clr.w	msgtime			; (no message on the title)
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
	clr.b	askch			; Q asked "quit?": all stands still till a key answers
	tst.b	askq			; (Y quits; Q, or its repeat, still asks; any other goes on)
	beq.s	.aq1
	clr.w	dt
	tst.b	IO_KEYQ_SIZE
	beq.s	.aq1
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	or.b	#$20,d0			; (lower case)
	move.b	d0,askch
	cmp.b	#'y',d0
	bne.s	.aq1
	clr.b	askq			; yes: on the title, quit; in the game, back to the title
	clr.w	msgtime			; (the journey goes on from its last waystone: C)
	clr.b	askch
	tst.b	title
	bne	quit
	clr.b	inter
	st	title
	bsr	newgame
	clr.w	msgtime
.aq1	bsr	input
	tst.b	askq
	beq.s	.aq3
	clr.w	fwd			; (asking: the keys do nothing else)
	clr.w	strafe
	clr.b	jump
	clr.b	jumpnew
	clr.b	attack
	clr.b	togglem
	clr.b	togglet
	clr.b	keyc
	clr.w	numkey
	clr.b	quitnow
	move.b	askch,d0
	beq.s	.aq4
	cmp.b	#'q',d0
	beq.s	.aq4
	clr.b	askq			; (no: back to the game)
	clr.w	msgtime
	bra.s	.aq4
.aq3	tst.b	quitnow
	beq.s	.aq4
	clr.b	quitnow
	st	askq
	lea	m_askq,a0
	tst.b	title
	bne.s	.aq5
	lea	m_askt,a0
.aq5	bsr	say
.aq4
	tst.b	togglet			; T: the sound on or off (the driver's modes: all, silent)
	beq.s	.t1
	bsr	snd_cycle
	cmp.w	#1,snd_mode
	bne.s	.t1
	bsr	snd_cycle
.t1	tst.b	inter			; between phases: the intermission's screen
	beq.s	.ti
	bsr	interframe
	bra	.mt
.ti	tst.b	title			; the title: the view turns slowly till the game begins
	beq	.gm
	tst.b	togglem			; (M and T work here too)
	beq.s	.tm
	eor.b	#$80,IO_MOUSE_REL
.tm	move.b	d0,IO_MOUSE_TAKE	; (the mouse's motion isn't wanted yet)
	move.w	dt,d0
	mulu	#TITLETURN,d0
	add.w	d0,yaw
	move.w	dt,d0			; (a message here fades too)
	sub.w	d0,msgtime
	bpl.s	.tm1
	clr.w	msgtime
.tm1	tst.b	jumpnew			; Space, F, Ctrl or a click: a new journey
	bne.s	.go
	tst.b	attack
	bne.s	.go
	tst.b	keyc			; C: go on from the last waystone
	bne.s	.cont
	move.w	numkey,d0		; 0-7: start at that phase
	beq	.td
	cmp.w	#10,d0
	bne.s	.sel
	moveq	#0,d0
.sel	cmp.w	#7,d0
	bhi	.td
	bra.s	.ld
.go	move.w	firstph,d0
.ld	cmp.w	loaded,d0
	beq.s	.go0
	bsr	loadphase
	bne	.nf
.go0	or.b	#$80,IO_MOUSE_REL	; (however it began: mouse look on; M lets it go)
	clr.b	title
	bsr	newjourney
	st	nojump			; (the Space that began isn't a jump)
	bra.s	.td
.cont	tst.b	hassave
	beq.s	.td
	move.w	snapbuf+phasenum-sv_begin,d0
	cmp.w	loaded,d0
	beq.s	.c1
	bsr	loadphase
	bne.s	.nf
.c1	or.b	#$80,IO_MOUSE_REL
	clr.b	title
	bsr	snaprestore
	lea	m_cont,a0
	bsr	say
	bra.s	.td
.nf	lea	m_noph,a0		; (no such phase on the volume)
	bsr	say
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
.p2	tst.b	over			; Space after the end: rise again, or the title
	beq.s	.play
	tst.b	jumpnew
	beq.s	.play
	cmp.b	#1,over
	bne.s	.tt
	tst.w	lives
	beq.s	.tt
	bsr	rise
	bra.s	.play
.tt	st	title
	bsr	newgame
	clr.w	msgtime
	bra	.td
.play	bsr	movers
	bsr	hazards
	bsr	move
	bsr	bodies
	bsr	machete
	bsr	enemies
	bsr	projectiles
	bsr	pickups
	bsr	waystones
	bsr	sockets
	bsr	useitem
	bsr	darts
	bsr	spikes
	bsr	wade
	bsr	checkexit
	tst.b	over			; the clocks
	bne.s	.ck
	moveq	#0,d0
	move.w	dt,d0
	add.l	d0,phticks
	add.l	d0,totticks
.ck
	bsr	waterflow
	bsr	lamp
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
	tst.b	inter
	beq.s	.mw
	RUN	BLANKLIST		; (between phases: black)
	bra.s	.tx
.mw	RUN	PRELIST			; where it draws, the camera, clear
	RUNV	ph_world		; the phase's world
	RUN	POSTLIST		; the machete, the status bar
.tx	bsr	text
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
	clr.w	numkey
	clr.b	keyc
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
	KEYDOWN	K_C			; C: the moment it goes down
	sne	d0
	move.b	prevc,d1
	move.b	d0,prevc
	not.b	d1
	and.b	d1,d0
	move.b	d0,keyc
	; 1-9 and 0: the moment one goes down (numkey 1-9, 10 for 0)
	moveq	#0,d2			; (the keys down, a bit each)
	moveq	#9,d1
.nk	move.w	d1,d0
	add.w	#K_1,d0
	move.w	d0,d3
	lsr.w	#3,d3
	lea	IO_KEYMAP,a0
	btst	d0,(a0,d3.w)
	beq.s	.nk1
	bset	d1,d2
.nk1	dbra	d1,.nk
	move.w	prevnum,d1
	move.w	d2,prevnum
	not.w	d1
	and.w	d1,d2
	beq.s	.nk3
	moveq	#0,d1
.nk2	addq.w	#1,d1
	lsr.w	#1,d2
	bcc.s	.nk2
	move.w	d1,numkey
.nk3	KEYDOWN	K_Q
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
	beq	.qf
	cmp.b	#9,d0			; (Up)
	beq	.qf
	cmp.b	#'s',d0
	beq	.qb
	cmp.b	#10,d0			; (Down)
	beq	.qb
	cmp.b	#'a',d0
	beq	.ql
	cmp.b	#'d',d0
	beq	.qr
	cmp.b	#8,d0			; (Left)
	beq	.qtl
	cmp.b	#',',d0
	beq	.qtl
	cmp.b	#11,d0			; (Right)
	beq	.qtr
	cmp.b	#'.',d0
	beq	.qtr
	cmp.b	#' ',d0
	beq	.qj
	cmp.b	#'f',d0
	beq	.qa
	cmp.b	#'m',d0
	beq	.qm
	cmp.b	#'q',d0
	beq	.qq
	cmp.b	#'t',d0
	beq.s	.qt
	cmp.b	#'c',d0
	beq.s	.qc
	cmp.b	#'0',d0			; 1-9, 0
	blo.s	.qd
	cmp.b	#'9',d0
	bhi.s	.qd
	sub.b	#'0',d0
	bne.s	.qn
	moveq	#10,d0
.qn	and.w	#$ff,d0
	move.w	d0,numkey
.qd	rts
.qc	st	keyc
	rts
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

; a new journey, in the phase loaded: 3 lives, nothing found, an empty pack; the phase's
; start is saved
newjourney:
	move.w	#STARTLIVES,lives
	clr.l	score
	clr.w	relics
	clr.l	totticks
	lea	inv,a0
	moveq	#NSLOT-1,d0
.c	clr.b	(a0)+
	dbra	d0,.c
	clr.b	lampon
	move.w	loaded,d0		; (begun part way along, a phase picked on the title: what the
	cmp.w	#2,d0			; phases before would have given: the village's lantern, the
	blo.s	.k			; gorge's torch, fresh)
	move.b	#5,inv
	cmp.w	#4,d0
	blo.s	.k
	move.b	#6,inv+1
	move.w	#TORCHFUEL,torchfuel
.k	bsr	newgame
	bra	snapsave

; the phase as it starts, with full health (the title, a new journey)
newgame:
	move.w	#MAXHEALTH,health
; the phase as it starts (health as it is)
newphase:
	move.l	ph_startx,px
	move.l	ph_starty,py
	move.l	ph_startz,pz
	move.w	ph_yaw,yaw
	bsr	playerfresh
	clr.w	idols
	clr.w	relicnow
	clr.l	phticks
	clr.w	savemask
	move.w	#-1,cursave
	clr.w	opened
	move.w	loaded,phasenum
	move.l	ph_sname,a0		; (its name, for the title's "continue")
	lea	sv_name,a1
	bsr	strcpy
	move.w	#300,msgtime
	move.l	ph_smstart,msgptr
	; the movers where they start
	move.l	ph_movertab,a0
	lea	mvram,a1
	COUNT	ph_nmovers,d7,.mv9
.mv	GETL	16(a0),d0
	move.l	d0,MV_Z(a1)
	clr.l	MV_DZ(a1)
	clr.w	MV_STATE(a1)
	move.w	2(a0),d0		; (the phase: the first wait; a swing's clock)
	ror.w	#8,d0
	move.w	d0,MV_TIMER(a1)
	clr.l	MV_T(a1)
	clr.w	MV_HIT(a1)
	lea	64(a0),a0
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
	clr.w	E_MODE(a1)		; (a lurker starts hidden: mode 1)
	cmp.b	#B_LURK,ET_BEH(a2)
	bne.s	.en1
	move.w	#1,E_MODE(a1)
.en1	clr.w	E_T2(a1)
	clr.w	E_CARRY(a1)
	clr.l	E_MZ(a1)
	move.l	E_X(a1),E_HOMEX(a1)
	move.l	E_Y(a1),E_HOMEY(a1)
	move.l	E_Z(a1),E_HOMEZ(a1)
	lea	16(a0),a0
	lea	ESZ(a1),a1
	dbra	d7,.en
	lea	projram,a0		; no spears in flight
	moveq	#MAXPROJ-1,d0
.pr	clr.w	PR_LIFE(a0)
	lea	PRSZ(a0),a0
	dbra	d0,.pr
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
	tst.b	15(a1)			; (set off by a plate: waiting for it, -1)
	beq.s	.dr1
	moveq	#-1,d0
.dr1	move.w	d0,(a0)+		; the timer
	lea	16(a1),a1
	dbra	d7,.dr
.dr9	; the hazards: each idle (a vent: its first wait)
	lea	hzram,a0
	move.l	ph_hazards,a1
	COUNT	ph_nhaz,d7,.hz9
.hz	clr.w	(a0)+
	moveq	#0,d0
	cmp.b	#1,(a1)
	bne.s	.hz1
	move.w	28(a1),d0
	ror.w	#8,d0
.hz1	move.w	d0,(a0)+
	lea	32(a1),a1
	dbra	d7,.hz
.hz9	lea	hzage,a0		; (no fire has burned yet)
	moveq	#MAXHAZ-1,d0
.ha	clr.w	(a0)+
	dbra	d0,.ha
	lea	platest,a0
	moveq	#MAXPLATE-1,d0
.pl	clr.b	(a0)+
	dbra	d0,.pl
	rts

; the player as after a fall or a load: still, unhurt this moment, the view level
playerfresh:
	clr.w	pitch
	clr.w	roll
	clr.l	vz
	clr.b	ground
	move.w	#-1,riding
	clr.w	flash
	clr.w	swing
	clr.w	spiketime
	clr.b	over
	clr.l	deadeye
	clr.w	pusht
	clr.l	sink
	clr.b	inmud
	clr.w	hztime
	move.l	px,safex		; (the safe place: here)
	move.l	py,safey
	move.l	pz,safez
	rts

; copy the zero ended string at a0 to a1 (at most 63 characters and the zero)
strcpy:
	movem.l	d0/a0-a1,-(sp)
	moveq	#62,d0
.c	move.b	(a0)+,(a1)+
	dbeq	d0,.c
	clr.b	(a1)
	movem.l	(sp)+,d0/a0-a1
	rts

; a2 = the type table entry of the enemy at a1
etype:
	move.w	E_TYPE(a1),d0
	lsl.w	#6,d0
	lea	ETYPES,a2
	add.w	d0,a2
	rts

; ---- loading: the common data, the sounds and the phase, from /VC ----------------------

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
	moveq	#1,d2			; the journey's first phase on the volume (1, else 2 ...)
.p	move.w	d2,d0
	bsr	loadphase
	beq.s	.ok
	addq.w	#1,d2
	cmp.w	#8,d2
	blo.s	.p
	bra.s	.x			; (none: PHASE7's error)
.ok	move.w	d2,firstph
	bsr	loadsave		; (the save file, if there is one)
	moveq	#0,d0
.x	rts

; load phase d0 (PHASEn) and set it up (its header, its collision mesh): Z set if it
; worked, else d0 = the error and a0 = its path
loadphase:
	movem.l	d1-d2/a1,-(sp)
	tst.b	vidup			; (in the game: its own clock for the loading line)
	beq.s	.l0
	bsr	loadstart
.l0	add.b	#'0',d0
	move.b	d0,f_phase+10
	lea	f_phase,a0
	move.l	#PHASE,d1
	bsr	loadfile
	bne.s	.x
	bsr	phaseset
	bne.s	.x
	RUNV	ph_init			; its collision mesh
	moveq	#0,d0
.x	movem.l	(sp)+,d1-d2/a1		; (movem keeps the flags)
	rts

; load the file whose path (a counted string) is at a0 into memory at d1, 32K a READ until
; its end: Z set if it worked, else d0 = the MLI's error (every register but d0 is kept). A
; packed file (vcpack.c: its header "VCZ1", the unpacked size, the packed size, GAP) is read
; to GAP bytes past d1 and unpacked down to d1
loadfile:
	movem.l	d1-d6/a0-a3/a6,-(sp)
	lea	mli_open+1,a1
	move.l	a0,d0
	bsr	put24
	lea	mli_open+4,a1
	move.l	#iobuf,d0
	bsr	put24
	move.b	#MLI_OPEN,d6
	lea	mli_open,a6
	jsr	MLI
	bne	.x
	move.b	mli_open+7,mli_read+1	; (its ref_num)
	move.b	mli_open+7,mli_close+1
	lea	mli_read+2,a1		; its first 16 bytes: packed?
	move.l	#vzhdr,d0
	bsr	put24
	move.b	#16,mli_read+5
	clr.b	mli_read+6
	move.b	#MLI_READ,d6
	lea	mli_read,a6
	jsr	MLI
	bne.s	.e
	moveq	#0,d5
	move.l	vzhdr,d0
	cmp.l	#$56435a31,d0		; "VCZ1"
	bne.s	.np
	move.l	d1,d5			; (packed: where it goes, and the packed bytes past GAP)
	GETL	vzhdr+12,d0
	add.l	d0,d1
	move.l	d1,d4
	bra.s	.r
.np	moveq	#0,d0			; (not: those bytes are its first)
	move.b	mli_read+7,d0
	lea	vzhdr,a0
	movea.l	d1,a1
	add.l	d0,d1
	bra.s	.c1
.c0	move.b	(a0)+,(a1)+
.c1	dbra	d0,.c0
.r	lea	mli_read+2,a1		; READ 32K more, to d1
	move.l	d1,d0
	bsr	put24
	clr.b	mli_read+5
	move.b	#$80,mli_read+6
	move.b	#MLI_READ,d6
	lea	mli_read,a6
	jsr	MLI
	bne.s	.e
	moveq	#0,d0			; d1 += how many it read
	move.b	mli_read+8,d0
	lsl.w	#8,d0
	move.b	mli_read+7,d0
	add.l	d0,d1
	bsr	loadtick
	bra.s	.r
.e	moveq	#0,d2			; the end of the file: done
	cmp.b	#E_EOF,d0
	beq.s	.c
	move.l	d0,d2			; (another error)
.c	move.b	#MLI_CLOSE,d6
	lea	mli_close,a6
	jsr	MLI
	move.l	d2,d0			; Z set if it worked
	bne.s	.x
	tst.l	d5			; packed: unpack it
	beq.s	.x
	movea.l	d4,a0
	movea.l	d5,a1
	GETL	vzhdr+4,d3
	bsr	unpack
	moveq	#0,d0
.x	movem.l	(sp)+,d1-d6/a0-a3/a6	; (movem keeps the flags)
	rts

; unpack the packed bytes at a0 (vcpack.c's sequences) to a1, d3 bytes of them; a dot of
; the loading line each 32K. Changes d0-d6/a0-a3
unpack:
	move.l	a1,a2
	add.l	d3,a2			; (the end)
	move.l	a1,d6
	add.l	#$8000,d6		; (the next dot)
.tok	moveq	#0,d2			; a token: the literals' count, the match's length
	move.b	(a0)+,d2
	move.l	d2,d0
	lsr.w	#4,d0
	beq.s	.m
	cmp.w	#15,d0
	bne.s	.l
.le	moveq	#0,d1
	move.b	(a0)+,d1
	add.l	d1,d0
	cmp.w	#255,d1
	beq.s	.le
.l	bsr	vzcopy			; the literals
.m	cmp.l	a2,a1			; (the output complete: the end)
	bhs.s	.x
	moveq	#0,d0			; the match: its offset back
	move.b	(a0)+,d0
	moveq	#0,d1
	move.b	(a0)+,d1
	lsl.w	#8,d1
	or.w	d1,d0
	and.w	#15,d2
	cmp.w	#15,d2
	bne.s	.mc
.me	moveq	#0,d1
	move.b	(a0)+,d1
	add.l	d1,d2
	cmp.w	#255,d1
	beq.s	.me
.mc	addq.l	#4,d2
	movea.l	a1,a3
	suba.l	d0,a3
	cmp.l	d2,d0			; (nearer than its length: it repeats itself, byte by byte)
	blo.s	.ov
	exg	a0,a3
	move.l	d2,d0
	bsr	vzcopy
	exg	a0,a3
	bra.s	.t
.ov	move.b	(a3)+,(a1)+
	subq.l	#1,d2
	bne.s	.ov
.t	cmp.l	d6,a1
	blo.s	.tok
	add.l	#$8000,d6
	bsr	loadtick
	bra.s	.tok
.x	rts

; copy d0.l bytes from a0 to a1 (they don't overlap), both moved past them: long runs by the
; DMA
vzcopy:
	cmp.l	#32,d0
	bhs.s	.d
	subq.w	#1,d0
	bmi.s	.x
.b	move.b	(a0)+,(a1)+
	dbra	d0,.b
.x	rts
.d	movem.l	d0-d1/a2,-(sp)
	lea	vzdma,a2
	move.w	#$0100,(a2)		; copy
	move.l	a0,d1
	bsr.s	.le
	move.l	d1,2(a2)
	move.l	a1,d1
	bsr.s	.le
	move.l	d1,6(a2)
	move.l	d0,d1
	bsr.s	.le
	move.l	d1,10(a2)
	move.l	a2,d1
	move.b	d1,IO_DMA_TABLE
	lsr.l	#8,d1
	move.b	d1,IO_DMA_TABLE+1
	lsr.l	#8,d1
	move.b	d1,IO_DMA_TABLE+2
	move.b	d1,IO_DMA
	movem.l	(sp)+,d0-d1/a2
	add.l	d0,a0
	add.l	d0,a1
	rts
.le	ror.w	#8,d1			; (little-endian)
	swap	d1
	ror.w	#8,d1
	rts

; a load begins: its time, no dots yet
loadstart:
	move.l	d0,-(sp)
	bsr	getticks
	move.w	d0,loadt0
	clr.w	loadn
	move.l	(sp)+,d0
	rts

; after each READ: once a load has taken LOADWAIT ticks, it says so, with a dot each 4 READs
; (128K) - on the text screen while the game starts, on the page shown afterwards
loadtick:
	movem.l	d0-d2/a0-a2,-(sp)
	bsr	getticks
	sub.w	loadt0,d0
	cmp.w	#LOADWAIT,d0
	blo	.x
	addq.w	#1,loadn
	move.w	loadn,d0
	tst.b	vidup
	bne.s	.g
	cmp.w	#1,d0			; the text screen: the words once, then the dots
	bne.s	.t1
	lea	t_loadcon,a1
	bsr	conprint
	bra	.x
.t1	and.w	#3,d0
	bne	.x
	move.b	#'.',IO_CON_CHAROUT
	move.b	d0,IO_CON_REGISTER
	bra	.x
.g	lea	msgbuf2,a2		; the page shown: "LOADING" and up to 24 dots, on black
	lea	t_load2,a0
	bsr	sb_str
	move.w	loadn,d1
	lsr.w	#2,d1
	and.w	#31,d1
	cmp.w	#24,d1
	bls.s	.g1
	moveq	#24,d1
.g1	moveq	#'.',d0
	bra.s	.g3
.g2	move.b	d0,(a2)+
.g3	dbra	d1,.g2
	moveq	#3,d1			; (spaces after: over the last frame's words)
.g4	move.b	#' ',(a2)+
	dbra	d1,.g4
	clr.b	(a2)
	move.b	IO_VIEWPAGE,IO_DRAWPAGE
	move.b	#1,IO_GR_CHAR_SCALE
	clr.b	IO_GR_CHAR_BG		; (black behind it)
	clr.b	IO_GR_CHAR_BG+1
	move.w	#$fe8,d0
	move.w	#8,d1
	move.w	#263,d2
	lea	msgbuf2,a0
	bsr	print
.x	movem.l	(sp)+,d0-d2/a0-a2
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
	bne	.bad
	move.w	PHASE+PH_VERSION,d0
	ror.w	#8,d0
	cmp.w	#PH_VERSIONV,d0
	bne	.bad
	move.w	PHASE+PH_NUMBER,d0
	ror.w	#8,d0
	move.w	d0,loaded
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
	moveq	#27-1,d2		; 27 longs
.l	GETL	(a0)+,d0
	move.l	d0,(a1)+
	dbra	d2,.l
	moveq	#7-1,d2			; 7 words
.w2	move.w	(a0)+,d0
	ror.w	#8,d0
	move.w	d0,(a1)+
	dbra	d2,.w2
	moveq	#4-1,d2			; (version 3) 4 longs
.l3	GETL	(a0)+,d0
	move.l	d0,(a1)+
	dbra	d2,.l3
	moveq	#3-1,d2			; 3 words
.w3	move.w	(a0)+,d0
	ror.w	#8,d0
	move.w	d0,(a1)+
	dbra	d2,.w3
	GETL	(a0)+,d0		; (version 4) 1 long, 1 word
	move.l	d0,(a1)+
	move.w	(a0)+,d0
	ror.w	#8,d0
	move.w	d0,(a1)+
	GETL	(a0)+,d0		; (version 5) 1 long, 1 word
	move.l	d0,(a1)+
	move.w	(a0)+,d0
	ror.w	#8,d0
	move.w	d0,(a1)+
	cmp.w	#MAXSOCK,ph_nsock
	bhi	.bad
	cmp.w	#MAXPROJ,ph_nproj
	bhi	.bad
	cmp.w	#MAXEN,ph_nen		; (no more of anything than the tables hold)
	bhi.s	.bad
	cmp.w	#MAXPICK,ph_npick
	bhi.s	.bad
	cmp.w	#MAXDART,ph_ndart
	bhi.s	.bad
	cmp.w	#MAXMOV,ph_nmovers
	bhi.s	.bad
	cmp.w	#MAXSAVE,ph_nsave
	bhi.s	.bad
	cmp.w	#MAXHAZ,ph_nhaz
	bhi.s	.bad
	cmp.w	#MAXPART,ph_npart
	bhi.s	.bad
	cmp.w	#MAXPLATE,ph_nplate
	bhi.s	.bad
	move.l	ph_sprexit,a0		; (the way out's light: where it shows)
	GETL	8(a0),d0
	move.l	d0,glowz
	moveq	#0,d0
	rts
.bad	lea	f_phase,a0
	move.l	#E_BADDATA,d0
	rts

; ---- saving: the journey's state (sv_begin-sv_end) at a waystone, in snapbuf and SAVE68 ------

; the journey's state into snapbuf and onto the volume
snapsave:
	movem.l	d0/a0-a1,-(sp)
	move.l	#SVMAGIC,sv_magic
	move.w	#SVSIZE,sv_size
	lea	sv_begin,a0
	lea	snapbuf,a1
	move.w	#SVSIZE/2-1,d0
.c	move.w	(a0)+,(a1)+
	dbra	d0,.c
	st	hassave
	bsr	savefile
	movem.l	(sp)+,d0/a0-a1
	rts

; snapbuf back into the journey's state (the player as after a fall)
snaprestore:
	movem.l	d0/d7/a0-a1,-(sp)
	lea	snapbuf,a0
	lea	sv_begin,a1
	move.w	#SVSIZE/2-1,d0
.c	move.w	(a0)+,(a1)+
	dbra	d0,.c
	bsr	playerfresh
	lea	enram,a1		; (each enemy's light set again)
	COUNT	ph_nen,d7,.e9
.e	move.w	#-1,E_LIGHT(a1)
	lea	ESZ(a1),a1
	dbra	d7,.e
.e9	movem.l	(sp)+,d0/d7/a0-a1
	rts

; fallen, with lives left: back to the last waystone (or the phase's start), healed
rise:
	move.w	lives,d2
	bsr	snaprestore
	move.w	d2,lives
	move.w	#MAXHEALTH,health
	move.w	d2,snapbuf+lives-sv_begin	; (the save knows the life is gone)
	move.w	#MAXHEALTH,snapbuf+health-sv_begin
	bsr	savefile
	lea	m_rise,a0
	bra	say

; snapbuf into SAVE68 (made if it isn't there): Z set if it worked
savefile:
	movem.l	d1-d2/d6/a0-a1/a6,-(sp)
	lea	mli_create+1,a1
	move.l	#f_save,d0
	bsr	put24
	move.b	#MLI_CREATE,d6
	lea	mli_create,a6
	jsr	MLI
	beq.s	.o
	cmp.b	#E_DUP,d0
	bne.s	.x
.o	bsr	opensave
	bne.s	.x
	move.b	#MLI_WRITE,d6
	lea	mli_sv,a6
	jsr	MLI
	move.l	d0,d2
	move.b	#MLI_CLOSE,d6
	lea	mli_close,a6
	jsr	MLI
	move.l	d2,d0
	tst.b	d0
.x	movem.l	(sp)+,d1-d2/d6/a0-a1/a6
	rts

; SAVE68 into snapbuf: hassave set if it is a good one (this program's, the right size)
loadsave:
	movem.l	d0-d2/d6/a0-a1/a6,-(sp)
	clr.b	hassave
	bsr	opensave
	bne.s	.x
	move.b	#MLI_READ,d6
	lea	mli_sv,a6
	jsr	MLI
	move.l	d0,d2
	move.b	#MLI_CLOSE,d6
	lea	mli_close,a6
	jsr	MLI
	tst.b	d2
	bne.s	.x
	cmp.l	#SVMAGIC,snapbuf
	bne.s	.x
	cmp.w	#SVSIZE,snapbuf+4
	bne.s	.x
	st	hassave
.x	movem.l	(sp)+,d0-d2/d6/a0-a1/a6
	rts

; OPEN SAVE68, and mli_sv and mli_close set for it: Z set if it opened (uses d0, d6, a1, a6)
opensave:
	lea	mli_open+1,a1
	move.l	#f_save,d0
	bsr	put24
	lea	mli_open+4,a1
	move.l	#iobuf,d0
	bsr	put24
	move.b	#MLI_OPEN,d6
	lea	mli_open,a6
	jsr	MLI
	bne.s	.x
	move.b	mli_open+7,mli_sv+1
	move.b	mli_open+7,mli_close+1
	lea	mli_sv+2,a1
	move.l	#snapbuf,d0
	bsr	put24
	move.b	#SVSIZE&255,mli_sv+5
	move.b	#SVSIZE>>8,mli_sv+6
	moveq	#0,d0
.x	rts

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

; the water flows, the wet rock glints: each animated texture's entry takes the next of its
; frames every 8 ticks (ANIMTAB: the entry, then the frames, 36 bytes each)
waterflow:
	bsr	getticks
	lsr.w	#1,d0
	and.w	#(NWATERF-1)<<2,d0
	lea	ANIMTAB,a0
	moveq	#NANIM-1,d1
.next	move.l	(a0),d2			; (little-endian: the entry's address)
	ror.w	#8,d2
	swap	d2
	ror.w	#8,d2
	move.l	d2,a1
	move.l	4(a0,d0.w),(a1)		; (copied as it is: little-endian both)
	lea	4+4*NWATERF(a0),a0
	dbra	d1,.next
	rts

; the light the player carries: the lantern or the torch, lit (lampon: its kind) while it
; is still in the pack; the torch burns down (torchfuel, ticks) and is gone. Into the
; phase's LIGHT command when it is mode 4 (the caves): the lamp's light (+5) and reach (+12)
lamp:
	move.b	lampon,d1
	beq.s	.set
	lea	inv,a0			; (still in the pack?)
	moveq	#NSLOT-1,d0
.f	cmp.b	(a0)+,d1
	beq.s	.has
	dbra	d0,.f
	clr.b	lampon
	moveq	#0,d1
	bra.s	.set
.has	cmp.b	#6,d1
	bne.s	.set
	tst.b	over
	bne.s	.set
	move.w	dt,d0
	sub.w	d0,torchfuel
	bgt.s	.set
	clr.w	torchfuel		; (burned out: gone from the pack)
	clr.b	-1(a0)
	clr.b	lampon
	lea	m_torchout,a0
	bsr	say
	moveq	#0,d1
.set	GETA	PHASE+PH_LIGHTC,a0,d0
	cmp.b	#4,4(a0)
	bne.s	.x
	moveq	#0,d2			; (d2: the light, d3: the reach, 16.16)
	moveq	#0,d3
	cmp.b	#5,d1
	bne.s	.s1
	move.w	#LANTL,d2
	move.l	#LANTR,d3
	bra.s	.s2
.s1	cmp.b	#6,d1
	bne.s	.s2
	moveq	#0,d1			; (the torch flickers: a new step every 4 ticks, from
	bsr	getticks		; the hardware's random byte, 0-31)
	lsr.w	#2,d0
	cmp.w	flicktime,d0
	beq.s	.s3
	move.w	d0,flicktime
	move.b	IO_RANDBYTE,d1
	and.b	#31,d1
	move.b	d1,flickamt
.s3	move.b	flickamt,d1
	move.w	#TORCHL,d2
	sub.w	d1,d2
	move.l	#TORCHR,d3
	lsl.l	#8,d1
	lsl.l	#3,d1
	sub.l	d1,d3
.s2	move.b	d2,5(a0)
	LEL	d3
	move.l	d3,12(a0)
.x	rts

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
; a spear hurts the player d0, cut to 30% by a shield in the pack (at least 1)
spearhurt:
	movem.l	d1/a0,-(sp)
	lea	inv,a0
	moveq	#NSLOT-1,d1
.s	cmp.b	#7,(a0)+
	dbeq	d1,.s
	bne.s	.s1
	and.l	#$ffff,d0
	mulu	#3,d0
	add.l	#5,d0
	divu	#10,d0
	tst.w	d0
	bne.s	.s1
	moveq	#1,d0
.s1	movem.l	(sp)+,d1/a0
	; (on into hurt)
hurt:
	tst.b	over
	bne	.d
	sub.w	d0,health
	move.w	#170,flash
	tst.w	health
	bgt.s	.h1
	; no health left: a totem of undying in the pack saves you, once
	movem.l	d1/a0,-(sp)		; (hurt keeps d1-d7, a0-a6)
	lea	inv,a0
	moveq	#NSLOT-1,d1
.t	cmp.b	#3,(a0)+
	dbeq	d1,.t
	bne.s	.fall
	clr.b	-1(a0)
	move.w	#MAXHEALTH,health
	moveq	#SFX_TOTEM,d0
	bsr	sfx
	lea	m_totem,a0
	bsr	say
	bsr	totemblast
	movem.l	(sp)+,d1/a0
	rts
.fall	movem.l	(sp)+,d1/a0
	clr.w	health
	moveq	#SFX_DEAD,d0
	bsr	sfx
	move.b	#1,over			; (1: fallen)
	tst.w	lives
	beq.s	.f1
	subq.w	#1,lives
.f1	move.l	#m_dead,msgptr
	move.w	#30000,msgtime
.d	rts
.h1	moveq	#SFX_HURT,d0
	bra	sfx

; the totem's blast: every enemy within 3 across (and 2 in height) falls dead
totemblast:
	movem.l	d0-d1/d7/a1-a2,-(sp)
	lea	enram,a1
	COUNT	ph_nen,d7,.x
.e	cmp.w	#5,E_STATE(a1)
	bge.s	.n
	bsr	etype			; (not the harmless)
	cmp.b	#B_WANDER,ET_BEH(a2)
	bhs.s	.n
	move.l	E_Z(a1),d0
	sub.l	pz,d0
	bpl.s	.z
	neg.l	d0
.z	cmp.l	#$20000,d0
	bhs.s	.n
	move.l	E_X(a1),d0
	sub.l	px,d0
	move.l	E_Y(a1),d1
	sub.l	py,d1
	bsr	hypot
	cmp.l	#$30000,d0
	bhs.s	.n
	clr.w	E_HP(a1)
	move.w	#5,E_STATE(a1)
	move.w	#DEADT,E_TIMER(a1)
	moveq	#3,d0
	bsr	esfx
.n	lea	ESZ(a1),a1
	dbra	d7,.e
.x	movem.l	(sp)+,d0-d1/d7/a1-a2
	rts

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
	bra.s	sfxr
sfxrng:					; (heard within d4)
	movem.l	d0-d4,-(sp)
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

; the crusher a0's effect d0: heard only in its rooms. Keeps every register
csfx:
	bsr	onground
	beq.s	.x
	bsr	msfx
.x	rts

; NE if the player is in the rooms where the crushers and timed darts are heard
; (HEARCRUSH, 6 bytes a zone: cells x0 <= x < x1, y0 <= y < y1, and the whole part of the
; player's height z0 <= z < z1, signed: a floor each). Keeps every register
onground:
	movem.l	d0-d4/a1,-(sp)
	move.w	pz,d0			; (the whole parts: z, the cell)
	move.w	px,d1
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
	move.b	4(a1),d4
	ext.w	d4
	cmp.w	d4,d0
	blt.s	.n
	move.b	5(a1),d4
	ext.w	d4
	cmp.w	d4,d0
	bge.s	.n
	moveq	#1,d4			; (NE; movem keeps the flags)
	bra.s	.x
.n	addq.l	#6,a1
	dbra	d3,.r
.no	moveq	#0,d4			; (EQ)
.x	movem.l	(sp)+,d0-d4/a1
	rts

; effect d0 from x d1, y d2, z d3 (16.16), heard within d4 across and up or down. Keeps
; every register
hsfx:
	movem.l	d0-d4,-(sp)
	sub.l	pz,d3
	bpl.s	.z
	neg.l	d3
.z	cmp.l	d4,d3
	blo	sfxr
	movem.l	(sp)+,d0-d4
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
	cmp.b	#4,d0
	beq	.drop
	cmp.b	#5,d0
	beq	.roll
	cmp.b	#6,d0
	beq	.swing
	cmp.b	#7,d0
	beq	.clps
	cmp.b	#8,d0
	beq	.cover
	cmp.b	#9,d0
	beq	.sway
	cmp.b	#10,d0
	beq	.topl
	bra	.set			; (vines: cut by the machete)
.topl	; a dead tree: set off, it creaks, then topples about its foot (its angle growing as the
	; time squared, to its spin in rate ticks), lands with a thud, hurting the player it
	; lands on, and lies there (a way over the water)
	move.w	MV_STATE(a1),d0
	beq	.tp0
	cmp.w	#1,d0
	beq	.tp1
	cmp.w	#2,d0
	beq	.tp2
.tpd	GETL	52(a0),d0		; (down: its whole angle)
	bra	.tpm
.tp0	bsr	mtrig
	bcc	.tpz
	move.w	#1,MV_STATE(a1)
	move.w	60(a0),d0
	ror.w	#8,d0
	move.w	d0,MV_TIMER(a1)
	moveq	#SFX_CREAK,d0
	bsr	msfx
.tpz	moveq	#0,d0
	bra	.tpm
.tp1	sub.w	d2,MV_TIMER(a1)
	bgt	.tpz
	move.w	#2,MV_STATE(a1)
	clr.w	MV_TIMER(a1)
	bra	.tpz
.tp2	move.w	MV_TIMER(a1),d0
	add.w	d2,d0
	move.w	62(a0),d1
	ror.w	#8,d1
	cmp.w	d1,d0
	blo	.tp3
	move.w	#3,MV_STATE(a1)		; landed
	moveq	#SFX_THUD,d0
	bsr	msfx
	bsr	tlands
	bra	.tpd
.tp3	move.w	d0,MV_TIMER(a1)
	moveq	#0,d4			; (t / rate, squared, as a fraction)
	move.w	d0,d4
	swap	d4
	divu	d1,d4
	and.l	#$ffff,d4
	move.l	d4,d0
	mulu	d4,d0
	clr.w	d0
	swap	d0
	move.l	d0,d1
	GETL	52(a0),d0
	bsr	fxmul
.tpm	GETL	20(a0),d1		; d0: its angle
	move.l	d1,mtx
	GETL	24(a0),d1
	move.l	d1,mty
	GETL	16(a0),d1
	move.l	d1,mtz
	move.w	56(a0),d1
	ror.w	#8,d1
	bsr	rotmat
	bsr	putmat
	clr.l	MV_DZ(a1)
	bra	.nx
.sway	; a rope bridge: it rocks about its long axis, a few degrees (the swing's matrix,
	; without the blow; you stand on its still copy, which can't be seen)
	move.w	MV_TIMER(a1),d0
	move.w	62(a0),d1
	ror.w	#8,d1
	mulu	d2,d1
	add.w	d1,d0
	move.w	d0,MV_TIMER(a1)
	bsr	sincos
	GETL	52(a0),d1
	bsr	fxmul			; d0: its angle
	GETL	20(a0),d1
	move.l	d1,mtx
	GETL	24(a0),d1
	move.l	d1,mty
	GETL	16(a0),d1
	move.l	d1,mtz
	move.w	56(a0),d1
	ror.w	#8,d1
	bsr	rotmat
	bsr	putmat
	clr.l	MV_DZ(a1)
	bra	.nx
.drop	; a falling thing: set off, it creaks, waits, falls; it hurts the player it meets
	move.w	MV_STATE(a1),d0
	beq	.dr0
	cmp.w	#1,d0
	beq	.dr1
	cmp.w	#2,d0
	beq	.dr2
	bra	.set			; (3 down, 4 broken)
.dr0	bsr	mtrig
	bcc	.set
	move.w	#1,MV_STATE(a1)
	move.w	60(a0),d0
	ror.w	#8,d0
	move.w	d0,MV_TIMER(a1)
	moveq	#SFX_CREAK,d0
	bsr	msfx
	bra	.set
.dr1	sub.w	d2,MV_TIMER(a1)
	bgt	.set
	move.w	#2,MV_STATE(a1)
	clr.l	MV_T(a1)
	bra	.set
.dr2	bsr	mfall
	bsr	under
	bcc	.dr3
	move.w	58(a0),d0
	ror.w	#8,d0
	bsr	hurt
	moveq	#SFX_CRUSH,d0
	bsr	msfx
	move.w	#4,MV_STATE(a1)		; (it breaks on you)
	move.l	#-200<<16,d6
	bra	.set
.dr3	cmp.l	d3,d6
	bgt	.set
	move.l	d3,d6
	move.w	#3,MV_STATE(a1)
	moveq	#SFX_THUD,d0
	bsr	msfx
	bra	.set
.clps	; a plank: stepped on, it creaks, then gives way
	move.w	MV_STATE(a1),d0
	beq	.cl0
	cmp.w	#1,d0
	beq	.cl1
	cmp.w	#2,d0
	beq	.cl2
	bra	.set
.cl0	cmp.w	riding,d7
	bne	.set
	move.w	#1,MV_STATE(a1)
	move.w	60(a0),d0
	ror.w	#8,d0
	move.w	d0,MV_TIMER(a1)
	moveq	#SFX_CREAK,d0
	bsr	msfx
	bra	.set
.cl1	sub.w	d2,MV_TIMER(a1)
	bgt	.set
	move.w	#2,MV_STATE(a1)
	clr.l	MV_T(a1)
	moveq	#SFX_CRACK,d0
	bsr	msfx
	bra	.set
.cl2	bsr	mfall			; (faster than the player falls: it doesn't carry them)
	bsr	mfall
	cmp.l	d3,d6
	bgt	.setnd
	move.l	d3,d6
	move.w	#3,MV_STATE(a1)
	bra	.setnd
.cover	; leaves over a pit: they fall in under the player
	tst.w	MV_STATE(a1)
	bne	.cv1
	GETL	20(a0),d0
	sub.l	px,d0
	bpl	.cv2
	neg.l	d0
.cv2	GETL	40(a0),d1
	cmp.l	d1,d0
	bhs	.set
	GETL	24(a0),d0
	sub.l	py,d0
	bpl	.cv3
	neg.l	d0
.cv3	GETL	44(a0),d1
	cmp.l	d1,d0
	bhs	.set
	move.l	pz,d0
	sub.l	#HALFZ,d0
	sub.l	d6,d0
	cmp.l	#$1800,d0
	bgt	.set
	move.w	#1,MV_STATE(a1)
	clr.l	MV_T(a1)
	moveq	#SFX_LEAVES,d0
	bsr	msfx
	bra	.set
.cv1	cmp.w	#1,MV_STATE(a1)
	bne	.set
	bsr	mfall
	cmp.l	d3,d6
	bgt	.set
	move.l	d3,d6
	move.w	#2,MV_STATE(a1)
	bra	.set
.roll	; a boulder: set off, it rolls its way, turning, and stops at the end; it hurts and
	; pushes the player it meets
	bsr	hitwait
	move.w	MV_STATE(a1),d0
	beq	.ro0
	cmp.w	#1,d0
	beq	.ro1
	cmp.w	#2,d0
	beq	.ro2
	bra	.rom
.ro0	bsr	mtrig
	bcc	.rom
	move.w	#1,MV_STATE(a1)
	move.w	60(a0),d0
	ror.w	#8,d0
	move.w	d0,MV_TIMER(a1)
	bra	.rom
.ro1	sub.w	d2,MV_TIMER(a1)
	bgt	.rom
	move.w	#2,MV_STATE(a1)
	clr.w	MV_TIMER(a1)
	bra	.rom
.ro2	GETL	48(a0),d0
	move.w	d2,d1
	bra	.ro4
.ro3	add.l	d0,MV_T(a1)
.ro4	dbra	d1,.ro3
	GETL	44(a0),d0
	cmp.l	MV_T(a1),d0
	bgt	.ro5
	move.l	d0,MV_T(a1)
	move.w	#3,MV_STATE(a1)
	moveq	#SFX_THUD,d0
	bsr	rollsfx
	bra	.rom
.ro5	sub.w	d2,MV_TIMER(a1)		; (its rumble)
	bgt	.rom
	move.w	#26,MV_TIMER(a1)
	moveq	#SFX_RUMBLE,d0
	bsr	rollsfx
.rom	bsr	rollpos			; where it is now
	cmp.w	#2,MV_STATE(a1)
	bne	.ro9
	move.l	mtx,d0
	sub.l	px,d0
	move.l	mty,d1
	sub.l	py,d1
	bsr	hypot
	GETL	40(a0),d1		; (from 0.45 off: pushed before it reaches the box)
	add.l	#$7333,d1
	cmp.l	d1,d0
	bhs	.ro9
	move.l	pz,d0
	sub.l	mtz,d0
	bpl	.ro6
	neg.l	d0
.ro6	GETL	40(a0),d1
	add.l	#HALFZ,d1
	cmp.l	d1,d0
	bhs	.ro9
	move.w	56(a0),d0		; (pushed ahead of it while it touches)
	ror.w	#8,d0
	bsr	pushdir
	move.w	MV_HIT(a1),d0		; (it hurts once while it touches)
	move.w	#90,MV_HIT(a1)
	tst.w	d0
	bne	.ro9
	move.w	58(a0),d0
	ror.w	#8,d0
	bsr	hurt
.ro9	GETL	52(a0),d1		; turned by how far it has rolled
	move.l	MV_T(a1),d0
	bsr	fxmul
	move.w	56(a0),d1
	ror.w	#8,d1
	lsr.w	#1,d1			; (along x: about y; along y: about x)
	bsr	rotmat
	bsr	putmat
	clr.l	MV_DZ(a1)
	bra	.nx
.swing	; a log or blade on a rope: its clock goes round, its angle the amplitude times the
	; clock's sine; it hurts and knocks back the player it meets
	bsr	hitwait
	move.w	MV_TIMER(a1),d1
	move.w	62(a0),d0
	ror.w	#8,d0
	mulu	d2,d0
	add.w	d1,d0
	move.w	d0,MV_TIMER(a1)
	eor.w	d0,d1			; (past the middle either way: a whoosh)
	bpl	.sw1
	movem.l	d0-d2,-(sp)
	moveq	#SFX_SWISH,d0
	GETL	20(a0),d1
	GETL	24(a0),d2
	bsr	sfxnear
	movem.l	(sp)+,d0-d2
.sw1	bsr	sincos
	move.l	d1,-(sp)		; (the cosine: the way it swings now)
	GETL	52(a0),d1
	bsr	fxmul			; d0: its angle
	GETL	20(a0),d1
	move.l	d1,mtx
	GETL	24(a0),d1
	move.l	d1,mty
	GETL	16(a0),d1
	move.l	d1,mtz
	move.w	56(a0),d1
	ror.w	#8,d1
	bsr	rotmat
	bsr	putmat
	bsr	sincos			; where the part that hits is: d4 = arm sin, d3 = its z
	move.l	d1,d3
	GETL	44(a0),d1
	bsr	fxmul
	move.l	d0,d4
	move.l	d3,d0
	bsr	fxmul
	move.l	mtz,d3
	sub.l	d0,d3
	move.w	56(a0),d0
	ror.w	#8,d0
	tst.w	d0
	bne	.sw2
	move.l	mtx,d0			; (across x: its x the pivot's less arm sin)
	sub.l	d4,d0
	sub.l	px,d0
	move.l	mty,d1
	sub.l	py,d1
	bra	.sw3
.sw2	move.l	mty,d0			; (across y: its y the pivot's plus arm sin)
	add.l	d4,d0
	sub.l	py,d0
	move.l	mtx,d1
	sub.l	px,d1
.sw3	tst.l	d0			; d0: how far along its swing, d1: across it
	bpl	.sw4
	neg.l	d0
.sw4	tst.l	d1
	bpl	.sw5
	neg.l	d1
.sw5	GETL	40(a0),d4
	add.l	#$4000,d4
	cmp.l	d4,d0
	bhs	.sw9
	GETL	28(a0),d4
	add.l	#$4000,d4
	cmp.l	d4,d1
	bhs	.sw9
	move.l	pz,d0
	sub.l	d3,d0
	bpl	.sw6
	neg.l	d0
.sw6	cmp.l	#HALFZ+$3333,d0
	bhs	.sw9
	tst.w	MV_HIT(a1)
	bne	.sw9
	move.w	#40,MV_HIT(a1)
	move.w	58(a0),d0
	ror.w	#8,d0
	bsr	hurt
	move.w	56(a0),d0		; knocked the way it swings
	ror.w	#8,d0
	add.w	d0,d0			; (0 across x: 0 +x, 1 -x; 1 across y: 2 +y, 3 -y)
	tst.l	(sp)
	bmi	.sw7
	tst.w	d0
	bne	.sw8
	moveq	#1,d0			; (across x, the angle growing: towards -x)
	bra	.sw8
.sw7	tst.w	d0
	beq	.sw8
	moveq	#3,d0
.sw8	bsr	pushdir
.sw9	addq.l	#4,sp
	clr.l	MV_DZ(a1)
	bra	.nx
.gate	; it sinks (or, its way 1, lifts) once the idols it wants are found (and once moving,
	; goes on)
	tst.w	MV_STATE(a1)
	bne.s	.g0
	moveq	#0,d0
	move.b	1(a0),d0
	cmp.w	idols,d0
	bgt.s	.sealed
.g0	tst.b	56(a0)
	bne.s	.gu
	cmp.l	d3,d6
	ble	.set
	bsr.s	.gs
	mulu	#GATERATE,d2
	sub.l	d2,d6
	cmp.l	d3,d6
	bge	.set
	move.l	d3,d6
	bra	.set
.gu	cmp.l	d4,d6			; (lifting: up to its high)
	bge	.set
	bsr.s	.gs
	mulu	#GATERATE,d2
	add.l	d2,d6
	cmp.l	d4,d6
	ble	.set
	move.l	d4,d6
	bra	.set
.gs	tst.w	MV_STATE(a1)		; (it begins: its sound, the message)
	bne.s	.gs1
	move.w	#1,MV_STATE(a1)
	moveq	#SFX_GRIND,d0
	bsr	msfx
	move.l	a0,-(sp)
	lea	m_gate,a0
	bsr	say
	move.l	(sp)+,a0
.gs1	rts
.sealed	; near it, sealed: say what it wants
	bsr	nearmover
	bcc	.set
	tst.w	msgtime
	bne	.set
	move.l	d0,-(sp)
	moveq	#SFX_THUNK,d0
	bsr	sfx
	move.l	(sp)+,d0
	movem.l	d0/a0/a2,-(sp)		; "SEALED: IT WANTS n IDOLS"
	lea	msgbuf,a2
	lea	t_sealed,a0
	bsr	sb_str
	and.l	#$ff,d0
	bsr	sb_num
	lea	t_sp,a0
	bsr	sb_str
	move.l	ph_stname,a0
	bsr	sb_str
	clr.b	(a2)
	lea	msgbuf,a0
	bsr	say
	movem.l	(sp)+,d0/a0/a2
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
.setnd	move.l	d6,MV_Z(a1)		; (moved, but carrying nothing)
	clr.l	MV_DZ(a1)
	bra.s	.wz
.set	move.l	d6,MV_Z(a1)
	sub.l	d5,d6
	move.l	d6,MV_DZ(a1)
.wz	move.l	MV_Z(a1),d0		; into its matrix in the world list and in MOVERS
	LEL	d0
	GETL	4(a0),d1
	move.l	d1,a2
	move.l	d0,48(a2)
	move.w	d7,d1
	lsl.w	#6,d1
	move.l	ph_mmovers,a2
	add.w	#60,a2
	move.l	d0,(a2,d1.w)
.nx	lea	64(a0),a0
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
	GETL	40(a0),d1		; (its half size + the box's 1/4)
	add.l	#$4000,d1
	GETL	20(a0),d0
	sub.l	px,d0
	bpl.s	.u1
	neg.l	d0
.u1	cmp.l	d1,d0
	bhs.s	.no
	GETL	24(a0),d0
	sub.l	py,d0
	bpl.s	.u2
	neg.l	d0
.u2	cmp.l	d1,d0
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

; C set if the player is in the trigger of the mover at a0: within its radius across, and
; within 4 up or down of where the mover starts
mtrig:
	movem.l	d0-d1,-(sp)
	GETL	36(a0),d0
	tst.l	d0
	beq.s	.no
	GETL	28(a0),d0
	sub.l	px,d0
	GETL	32(a0),d1
	sub.l	py,d1
	bsr	hypot
	GETL	36(a0),d1
	cmp.l	d1,d0
	bhs.s	.no
	GETL	16(a0),d0
	sub.l	pz,d0
	bpl.s	.t1
	neg.l	d0
.t1	cmp.l	#$40000,d0
	bhs.s	.no
	movem.l	(sp)+,d0-d1
	ori.b	#1,ccr
	rts
.no	movem.l	(sp)+,d0-d1
	andi.b	#$fe,ccr
	rts

; a falling mover (a1): faster by the gravity each tick, d6 lower by its speed (d2 = dt)
mfall:
	move.l	d1,-(sp)
	move.w	d2,d1
	bra.s	.f2
.f1	add.l	#DROPG,MV_T(a1)
	sub.l	MV_T(a1),d6
.f2	dbra	d1,.f1
	move.l	(sp)+,d1
	rts

; the mover a1's wait till it can hurt again, less d2 ticks
hitwait:
	move.l	d0,-(sp)
	move.w	MV_HIT(a1),d0
	sub.w	d2,d0
	bpl.s	.h
	moveq	#0,d0
.h	move.w	d0,MV_HIT(a1)
	move.l	(sp)+,d0
	rts

; mtx, mty, mtz = where the boulder a0 (a1) is: its start, moved along its way
rollpos:
	movem.l	d0-d1,-(sp)
	GETL	20(a0),d0
	move.l	d0,mtx
	GETL	24(a0),d0
	move.l	d0,mty
	GETL	16(a0),d0
	move.l	d0,mtz
	move.w	56(a0),d0
	ror.w	#8,d0
	move.l	MV_T(a1),d1
	btst	#0,d0
	beq.s	.p
	neg.l	d1
.p	btst	#1,d0
	bne.s	.y
	add.l	d1,mtx
	bra.s	.x
.y	add.l	d1,mty
.x	movem.l	(sp)+,d0-d1
	rts

; the boulder a0's effect d0, where it is now
rollsfx:
	movem.l	d1-d2,-(sp)
	bsr	rollpos
	move.l	mtx,d1
	move.l	mty,d2
	bsr	sfxat
	movem.l	(sp)+,d1-d2
	rts

; the player pushed the way d0 (0 +x, 1 -x, 2 +y, 3 -y) for PUSHT ticks. Keeps every register
pushdir:
	movem.l	d0-d1,-(sp)
	clr.l	pushx
	clr.l	pushy
	move.l	#PUSHV,d1
	btst	#0,d0
	beq.s	.p
	neg.l	d1
.p	btst	#1,d0
	bne.s	.y
	move.l	d1,pushx
	bra.s	.x
.y	move.l	d1,pushy
.x	move.w	#PUSHT,pusht
	movem.l	(sp)+,d0-d1
	rts

; mat = a matrix turning by the binary angle d0.w about y (d1 = 0) or x (d1 = 1), then
; moving to mtx, mty, mtz. Keeps every register
; the dead tree a0 has landed: the player under it (along its fall, within its length; across
; it, within its size and their half width; low enough) is hurt and pushed off to the side
tlands:
	movem.l	d0-d4,-(sp)
	move.l	pz,d0
	GETL	16(a0),d1
	sub.l	d1,d0
	cmp.l	#$18000,d0
	bge	.x
	GETL	52(a0),d4		; (the way it falls: the sign of its spin)
	move.w	56(a0),d0
	ror.w	#8,d0
	tst.w	d0
	bne.s	.ay
	move.l	px,d0			; (about y: it falls along x)
	GETL	20(a0),d1
	sub.l	d1,d0
	move.l	py,d1
	GETL	24(a0),d2
	sub.l	d2,d1
	moveq	#2,d3			; (pushed +y or -y)
	bra.s	.c
.ay	GETL	24(a0),d0		; (about x: it falls along -y)
	sub.l	py,d0
	move.l	px,d1
	GETL	20(a0),d2
	sub.l	d2,d1
	moveq	#0,d3			; (pushed +x or -x)
.c	tst.l	d4
	bpl.s	.c1
	neg.l	d0
.c1	tst.l	d0			; d0: how far along it, d1: across it
	ble.s	.x
	GETL	44(a0),d2
	cmp.l	d2,d0
	bge.s	.x
	tst.l	d1
	bpl.s	.c2
	neg.l	d1
	addq.w	#1,d3			; (on the minus side: pushed that way)
.c2	GETL	40(a0),d2
	add.l	#$4000,d2
	cmp.l	d2,d1
	bge.s	.x
	move.w	58(a0),d0
	ror.w	#8,d0
	bsr	hurt
	move.w	d3,d0
	bsr	pushdir
.x	movem.l	(sp)+,d0-d4
	rts

rotmat:
	movem.l	d0-d4/a2,-(sp)
	move.w	d1,d4
	bsr	sincos			; d0 sin, d1 cos
	lea	mat,a2
	move.l	#$10000,d2
	moveq	#0,d3
	tst.w	d4
	bne.s	.ax
	move.l	d1,(a2)			; about y: c 0 s, 0 1 0, -s 0 c
	move.l	d3,4(a2)
	move.l	d0,8(a2)
	move.l	d3,16(a2)
	move.l	d2,20(a2)
	move.l	d3,24(a2)
	move.l	d3,36(a2)
	move.l	d1,40(a2)
	neg.l	d0
	move.l	d0,32(a2)
	bra.s	.t
.ax	move.l	d2,(a2)			; about x: 1 0 0, 0 c -s, 0 s c
	move.l	d3,4(a2)
	move.l	d3,8(a2)
	move.l	d3,16(a2)
	move.l	d1,20(a2)
	move.l	d3,32(a2)
	move.l	d0,36(a2)
	move.l	d1,40(a2)
	neg.l	d0
	move.l	d0,24(a2)
.t	move.l	mtx,12(a2)
	move.l	mty,28(a2)
	move.l	mtz,44(a2)
	movem.l	(sp)+,d0-d4/a2
	rts

; mat into the matrix of mover a0 (number d7) in the world list and in MOVERS. Keeps every
; register
putmat:
	movem.l	d0-d2/a2-a4,-(sp)
	GETA	4(a0),a2,d0
	addq.l	#4,a2
	move.l	ph_mmovers,a3
	move.w	d7,d0
	lsl.w	#6,d0
	lea	16(a3,d0.w),a3
	lea	mat,a4
	moveq	#12-1,d2
.c	move.l	(a4)+,d0
	LEL	d0
	move.l	d0,(a2)+
	move.l	d0,(a3)+
	dbra	d2,.c
	movem.l	(sp)+,d0-d2/a2-a4
	rts

; does the fire at a0 catch? Z clear if a fire burning near it (within SPREADR across) has
; burned SPREADT ticks or more. keeps the registers
catches:
	movem.l	d0-d3/d6/a2-a4,-(sp)
	GETL	4(a0),d2
	GETL	8(a0),d3
	move.l	ph_hazards,a2
	lea	hzram,a3
	lea	hzage,a4
	moveq	#0,d6
.c	tst.b	(a2)
	bne	.n
	cmp.w	#1,(a3)
	bne	.n
	move.w	d6,d0
	add.w	d0,d0
	cmp.w	#SPREADT,(a4,d0.w)
	blo	.n
	GETL	4(a2),d0
	sub.l	d2,d0
	bpl	.c1
	neg.l	d0
.c1	cmp.l	#SPREADR,d0
	bhs	.n
	GETL	8(a2),d0
	sub.l	d3,d0
	bpl	.c2
	neg.l	d0
.c2	cmp.l	#SPREADR,d0
	bhs	.n
	moveq	#1,d0
	bra	.x
.n	lea	32(a2),a2
	addq.l	#4,a3
	addq.w	#1,d6
	cmp.w	ph_nhaz,d6
	blo	.c
	moveq	#0,d0
.x	movem.l	(sp)+,d0-d3/d6/a2-a4	; (the flags stay)
	rts

; ---- the hazards: fire, steam vents, currents, thorns, the particles, the plates, the mud,
; the safe place -------------------------------------------------------------------------------

hazards:
	clr.l	driftx
	clr.l	drifty
	move.w	hztime,d0
	sub.w	dt,d0
	bpl.s	.t0
	moveq	#0,d0
.t0	move.w	d0,hztime
	move.l	ph_hazards,a0
	lea	hzram,a1		; (each: its state, its timer)
	moveq	#0,d7
	tst.w	ph_nhaz
	beq	.parts
.h	moveq	#0,d0
	move.b	(a0),d0
	beq	.fire
	cmp.b	#1,d0
	beq	.vent
	cmp.b	#2,d0
	beq	.curr
	cmp.b	#4,d0
	beq	.sweep
	cmp.b	#5,d0
	beq	.snd
	cmp.b	#6,d0
	beq	.cold
	bra	.thorn
.cold	tst.b	wet			; in icy water in its box: every b ticks there, hurt
	beq.s	.cd0
	GETL	4(a0),d0
	sub.l	px,d0
	bpl.s	.cd1
	neg.l	d0
.cd1	GETL	16(a0),d1
	cmp.l	d1,d0
	bhs.s	.cd0
	GETL	8(a0),d0
	sub.l	py,d0
	bpl.s	.cd2
	neg.l	d0
.cd2	GETL	20(a0),d1
	cmp.l	d1,d0
	bhs.s	.cd0
	move.w	2(a1),d0
	add.w	dt,d0
	move.w	d0,2(a1)
	move.w	26(a0),d1
	ror.w	#8,d1
	cmp.w	d1,d0
	blo	.next
	clr.w	2(a1)
	move.l	a0,-(sp)
	lea	m_cold,a0
	bsr	say
	move.l	(sp)+,a0
	move.w	2(a0),d0
	ror.w	#8,d0
	bsr	hurt
	bra	.next
.cd0	clr.w	2(a1)
	bra	.next
.snd	move.w	2(a1),d0		; a sound from a place: every b ticks, heard within rx of it
	sub.w	dt,d0			; (and within rx up or down): its near effect a within ry,
	bpl	.sd9			; its far one (c less 1; 0: none) beyond
	move.w	26(a0),d0
	ror.w	#8,d0
	move.w	d0,2(a1)
	GETL	16(a0),d4
	GETL	12(a0),d0
	sub.l	pz,d0
	bpl.s	.sd1
	neg.l	d0
.sd1	cmp.l	d4,d0
	bhs	.next
	GETL	4(a0),d0
	sub.l	px,d0
	GETL	8(a0),d1
	sub.l	py,d1
	bsr	hypot
	cmp.l	d4,d0
	bhs	.next
	GETL	20(a0),d1
	cmp.l	d1,d0
	bhs.s	.sd2
	move.w	24(a0),d0
	ror.w	#8,d0
	bra.s	.sd3
.sd2	move.w	28(a0),d0
	ror.w	#8,d0
	subq.w	#1,d0
	bmi	.next
.sd3	GETL	4(a0),d1
	GETL	8(a0),d2
	bsr	sfxrng
	bra	.next
.sd9	move.w	d0,2(a1)
	bra	.next
.next	lea	32(a0),a0
	addq.l	#4,a1
	addq.w	#1,d7
	cmp.w	ph_nhaz,d7
	blt	.h
.parts	bsr	particles
	bsr	plates
	bsr	mud
	bra	safeplace
.fire	move.w	(a1),d0			; 1: alight, 3: burnt out
	cmp.w	#3,d0
	beq	.fgas
	tst.w	d0
	bne	.f1
	btst	#1,1(a0)		; (catching from a fire burning near it)
	beq	.fn
	bsr	catches
	beq	.fout
	bra	.fig
.fn	btst	#0,1(a0)		; (lit from the start, or when you come near)
	beq	.f0
	bsr	hzdist
	tst.l	d1
	bpl	.f9
	neg.l	d1
.f9	cmp.l	#$30000,d1
	bhs	.fout
	move.w	24(a0),d1
	ror.w	#8,d1
	and.l	#$ffff,d1
	lsl.l	#8,d1
	cmp.l	d1,d0
	bhs	.fout
.fig	moveq	#SFX_IGNITE,d0
	move.l	#$c0000,d4
	bsr	hzsnd
.f0	move.w	#1,(a1)
	lea	hzage,a2
	move.w	d7,d0
	add.w	d0,d0
	clr.w	(a2,d0.w)
.f1	lea	hzage,a2		; (how long it has burned)
	move.w	d7,d0
	add.w	d0,d0
	move.w	(a2,d0.w),d1
	add.w	dt,d1
	cmp.w	#$7000,d1
	blo	.fa
	move.w	#$7000,d1
.fa	move.w	d1,(a2,d0.w)
	btst	#2,1(a0)		; (one that burns out: gone after BURNT; gas, after GAST)
	beq	.fb
	move.w	#BURNT,d2
	btst	#3,1(a0)
	beq.s	.fc
	move.w	#GAST,d2
.fc	cmp.w	d2,d1
	blo	.fb
	move.w	#3,(a1)
	bra	.fout
.fgas	btst	#3,1(a0)		; (burnt out: a pocket of gas fills again, REARMT on)
	beq	.fout
	lea	hzage,a2
	move.w	d7,d0
	add.w	d0,d0
	move.w	(a2,d0.w),d1
	add.w	dt,d1
	move.w	d1,(a2,d0.w)
	cmp.w	#GAST+REARMT,d1
	blo	.fout
	clr.w	(a1)
	bra	.fout
.fb	move.w	ticksum,d0		; it flickers: its height h (1 + sin / 8)
	mulu	#1500,d0
	move.w	d7,d1
	mulu	#9973,d1
	add.w	d1,d0
	bsr	sincos
	asr.l	#3,d0
	add.l	#$10000,d0
	GETL	20(a0),d1
	bsr	fxmul
	LEL	d0
	GETA	28(a0),a2,d1		; its MATRIX: r, r, the height; where it is
	move.l	16(a0),4(a2)
	clr.l	8(a2)
	clr.l	12(a2)
	move.l	4(a0),16(a2)
	clr.l	20(a2)
	move.l	16(a0),24(a2)
	clr.l	28(a2)
	move.l	8(a0),32(a2)
	clr.l	36(a2)
	clr.l	40(a2)
	move.l	d0,44(a2)
	move.l	12(a0),48(a2)
	bsr	hzdist			; in it: hurts
	GETL	16(a0),d2
	add.l	#$4000,d2
	cmp.l	d2,d0
	bhs	.f3
	cmp.l	#-HALFZ,d1
	ble	.f3
	GETL	20(a0),d2
	add.l	#HALFZ,d2
	cmp.l	d2,d1
	bge	.f3
	bsr	hzhurt
.f3	move.w	dt,d0			; the crackle
	sub.w	d0,2(a1)
	bgt	.next
	move.w	#50,2(a1)
	moveq	#SFX_CRACKLE,d0
	move.l	#$60000,d4
	bsr	hzsnd
	bra	.next
.fout	GETA	28(a0),a2,d1		; (not alight: hidden)
	move.l	#$000038ff,48(a2)
	bra	.next
.vent	move.w	dt,d0			; 0 waiting, 1 warning (a hiss), 2 the blast
	sub.w	d0,2(a1)
	bgt	.v1
	move.w	(a1),d0
	addq.w	#1,d0
	cmp.w	#3,d0
	blo.s	.v0
	moveq	#0,d0
.v0	move.w	d0,(a1)
	cmp.w	#1,d0
	bne.s	.va
	move.w	#40,2(a1)
	moveq	#SFX_HISS,d0
	move.l	#$60000,d4
	btst	#0,1(a0)		; (a flame jet: quieter, heard about 80% as far)
	beq.s	.vhs
	moveq	#SFX_JETHISS,d0
	move.l	#$50000,d4
.vhs	bsr	hzsnd
	bra.s	.v1
.va	cmp.w	#2,d0
	bne.s	.vb
	move.w	26(a0),d0
	ror.w	#8,d0
	move.w	d0,2(a1)
	moveq	#SFX_STEAM,d0
	move.l	#$a0000,d4
	btst	#0,1(a0)		; (a flame jet, its flag 1: a roar of fire, 80% as loud and far)
	beq.s	.vst
	moveq	#SFX_JETROAR,d0
	move.l	#$80000,d4
.vst	bsr	hzsnd
	bra.s	.v1
.vb	move.w	24(a0),d0		; (waits its period less the warning and the blast)
	ror.w	#8,d0
	move.w	26(a0),d1
	ror.w	#8,d1
	sub.w	d1,d0
	sub.w	#40,d0
	move.w	d0,2(a1)
.v1	cmp.w	#2,(a1)
	bne	.next
	bsr	hzdist			; in the blast: thrown up and scalded
	GETL	16(a0),d2
	add.l	#$3333,d2
	cmp.l	d2,d0
	bhs	.next
	sub.l	#HALFZ,d1
	cmp.l	#-$4ccc,d1
	blt	.next
	GETL	20(a0),d2
	cmp.l	d2,d1
	bge	.next
	cmp.l	#$9999,d1		; (near the floor: thrown up)
	bge.s	.v2
	moveq	#0,d0
	move.w	30(a0),d0
	ror.w	#8,d0
	cmp.l	vz,d0
	ble.s	.v2
	move.l	d0,vz
	clr.b	ground
.v2	bsr	hzhurt
	bra	.next
.curr	tst.b	wet			; in the water there: carried along
	beq	.next
	GETL	4(a0),d0
	sub.l	px,d0
	bpl.s	.c1
	neg.l	d0
.c1	GETL	16(a0),d1
	cmp.l	d1,d0
	bhs	.next
	GETL	8(a0),d0
	sub.l	py,d0
	bpl.s	.c2
	neg.l	d0
.c2	GETL	20(a0),d1
	cmp.l	d1,d0
	bhs	.next
	move.w	24(a0),d0
	ror.w	#8,d0
	muls	dt,d0
	add.l	d0,driftx
	move.w	26(a0),d0
	ror.w	#8,d0
	muls	dt,d0
	add.l	d0,drifty
	bra	.next
.sweep	tst.b	wet			; in the water in its box: carried to its landing (x, y
	beq	.next			; at +24, +26: 8.8; z at +12), hurt, with a splash
	GETL	4(a0),d0
	sub.l	px,d0
	bpl.s	.sw1
	neg.l	d0
.sw1	GETL	16(a0),d1
	cmp.l	d1,d0
	bhs	.next
	GETL	8(a0),d0
	sub.l	py,d0
	bpl.s	.sw2
	neg.l	d0
.sw2	GETL	20(a0),d1
	cmp.l	d1,d0
	bhs	.next
	moveq	#0,d0
	move.w	24(a0),d0
	ror.w	#8,d0
	lsl.l	#8,d0
	move.l	d0,px
	move.l	d0,safex
	moveq	#0,d0
	move.w	26(a0),d0
	ror.w	#8,d0
	lsl.l	#8,d0
	move.l	d0,py
	move.l	d0,safey
	GETL	12(a0),d0
	move.l	d0,pz
	move.l	d0,safez
	clr.l	vz
	clr.b	wet
	moveq	#SFX_SPLASH,d0
	bsr	sfx
	move.l	a0,-(sp)
	lea	m_swept,a0
	bsr	say
	move.l	(sp)+,a0
	move.w	2(a0),d0
	ror.w	#8,d0
	bsr	hurt
	bra	.next
.thorn	GETL	12(a0),d0		; touching it (level with it): hurts, and pushed out
	move.l	pz,d1
	add.l	#HALFZ,d1
	cmp.l	d0,d1
	ble	.next
	move.w	24(a0),d2
	ror.w	#8,d2
	and.l	#$ffff,d2
	lsl.l	#8,d2
	add.l	d0,d2
	move.l	pz,d1
	sub.l	#HALFZ,d1
	cmp.l	d2,d1
	bge	.next
	GETL	4(a0),d5		; d5, d6: from the player to it
	sub.l	px,d5
	move.l	d5,d0
	bpl.s	.th1
	neg.l	d0
.th1	GETL	16(a0),d1		; d1, d2: how far into it (with the box)
	add.l	#$4f5c,d1
	sub.l	d0,d1
	ble	.next
	GETL	8(a0),d6
	sub.l	py,d6
	move.l	d6,d0
	bpl.s	.th2
	neg.l	d0
.th2	GETL	20(a0),d2
	add.l	#$4f5c,d2
	sub.l	d0,d2
	ble	.next
	bsr	hzhurt
	cmp.l	d2,d1			; (out the shorter way)
	bgt.s	.th4
	moveq	#0,d0
	tst.l	d5
	ble.s	.th5
	moveq	#1,d0
	bra.s	.th5
.th4	moveq	#2,d0
	tst.l	d6
	ble.s	.th5
	moveq	#3,d0
.th5	bsr	pushdir
	move.w	#8,pusht
	bra	.next

; d0 = how far the player is across from the hazard a0, d1 = how far above it
hzdist:
	GETL	4(a0),d0
	sub.l	px,d0
	GETL	8(a0),d1
	sub.l	py,d1
	bsr	hypot
	move.l	d0,-(sp)
	move.l	pz,d1
	GETL	12(a0),d0
	sub.l	d0,d1
	move.l	(sp)+,d0
	rts

; the hazard a0 hurts the player its damage (not again for HZWAIT ticks)
hzhurt:
	tst.w	hztime
	bne.s	.x
	tst.b	over
	bne.s	.x
	move.w	#HZWAIT,hztime
	move.w	2(a0),d0
	ror.w	#8,d0
	bra	hurt
.x	rts

; the hazard a0's effect d0, heard within d4. Keeps every register
hzsnd:
	movem.l	d1-d3,-(sp)
	GETL	4(a0),d1
	GETL	8(a0),d2
	GETL	12(a0),d3
	bsr	hsfx
	movem.l	(sp)+,d1-d3
	rts

; each particle's height: rising through its cycle while its hazard is alight or blowing
; (a vent warning: low), else hidden
particles:
	move.l	ph_ptab,a0
	COUNT	ph_npart,d7,.x
.p	GETA	(a0),a2,d0
	move.w	4(a0),d0
	ror.w	#8,d0
	move.w	d0,d1
	lsl.w	#2,d1
	lea	hzram,a1
	move.w	(a1,d1.w),d2		; its hazard's state
	lsl.w	#5,d0
	move.l	ph_hazards,a1
	move.b	(a1,d0.w),d0		; and kind
	GETL	20(a0),d1		; how far it rises
	tst.b	d0
	bne.s	.v
	cmp.w	#1,d2
	bne.s	.hide
	bra.s	.go
.v	cmp.w	#2,d2
	beq.s	.go
	cmp.w	#1,d2
	bne.s	.hide
	asr.l	#2,d1
.go	move.w	ticksum,d0
	move.w	6(a0),d3
	ror.w	#8,d3
	mulu	d3,d0
	move.w	8(a0),d3
	ror.w	#8,d3
	add.w	d3,d0
	and.l	#$ffff,d0
	bsr	fxmul
	GETL	16(a0),d1
	add.l	d1,d0
	LEL	d0
	move.l	d0,8(a2)
	bra.s	.n
.hide	move.l	#$000038ff,8(a2)
.n	lea	24(a0),a0
	dbra	d7,.p
.x	rts

; the pressure plates: stepping on one clicks and sets off its darts
plates:
	move.l	ph_plates,a0
	lea	platest,a1
	moveq	#0,d7
	tst.w	ph_nplate
	beq	.x
.p	moveq	#0,d1			; d1: standing on it
	tst.b	ground
	beq.s	.s
	GETL	(a0),d0
	cmp.l	px,d0
	bgt.s	.s
	GETL	4(a0),d0
	cmp.l	px,d0
	blt.s	.s
	GETL	8(a0),d0
	cmp.l	py,d0
	bgt.s	.s
	GETL	12(a0),d0
	cmp.l	py,d0
	blt.s	.s
	move.l	pz,d0
	sub.l	#HALFZ,d0
	GETL	16(a0),d2
	sub.l	d2,d0
	bpl.s	.a
	neg.l	d0
.a	cmp.l	#$3000,d0
	bhs.s	.s
	moveq	#1,d1
.s	tst.b	d1
	beq.s	.w
	tst.b	(a1,d7.w)
	bne.s	.w
	moveq	#SFX_CLICK,d0
	bsr	sfx
	bsr	platedarts
.w	move.b	d1,(a1,d7.w)
	lea	24(a0),a0
	addq.w	#1,d7
	cmp.w	ph_nplate,d7
	blt	.p
.x	rts

; the darts of plate d7 (+1) set off, each after its delay. Keeps every register
platedarts:
	movem.l	d0-d2/a0-a1,-(sp)
	move.l	ph_darts,a0
	lea	dartram,a1
	move.w	d7,d2
	addq.w	#1,d2
	COUNT	ph_ndart,d1,.x
.d	move.b	15(a0),d0
	cmp.b	d2,d0
	bne.s	.n
	tst.w	4(a1)
	bpl.s	.n
	move.w	12(a0),d0
	ror.w	#8,d0
	addq.w	#1,d0
	move.w	d0,4(a1)
.n	lea	16(a0),a0
	addq.l	#6,a1
	dbra	d1,.d
.x	movem.l	(sp)+,d0-d2/a0-a1
	rts

; sinking mud (the ground's surface byte 3): it slows you, pulls you down, and deep, hurts
mud:
	moveq	#0,d1
	tst.b	over
	bne.s	.m0
	tst.b	ground
	beq.s	.m0
	cmp.b	#3,surf
	bne.s	.m0
	moveq	#1,d1
.m0	tst.b	d1
	beq.s	.out
	tst.b	inmud
	bne.s	.in
	moveq	#SFX_SQUELCH,d0
	bsr	sfx
	lea	m_mud,a0
	bsr	say
.in	move.w	dt,d0
	mulu	#SINKRATE,d0
	add.l	d0,sink
	cmp.l	#MUDMAX,sink
	ble.s	.m1
	move.l	#MUDMAX,sink
.m1	cmp.l	#MUDDEEP,sink
	blt.s	.m2
	move.w	dt,d0
	sub.w	d0,mudtime
	bgt.s	.m2
	move.w	#45,mudtime
	moveq	#SFX_SQUELCH,d0
	bsr	sfx
	move.w	#MUDDMG,d0
	bsr	hurt
	bra.s	.m2
.out	move.w	dt,d0
	mulu	#SINKRATE*4,d0
	sub.l	d0,sink
	bpl.s	.m2
	clr.l	sink
.m2	move.b	d1,inmud
	rts

; the last safe place: where the player stood still on plain ground, not on a mover or in
; the water, a third of a second ago or less
safeplace:
	tst.b	ground
	beq.s	.x
	tst.w	riding
	bpl.s	.x
	tst.b	surf
	bne.s	.x
	tst.b	wet
	bne.s	.x
	tst.b	over
	bne.s	.x
	move.w	dt,d0
	sub.w	d0,safetime
	bgt.s	.x
	move.w	#20,safetime
	move.l	px,safex
	move.l	py,safey
	move.l	pz,safez
.x	rts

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
	tst.b	inmud			; (in mud: 3/8 as fast)
	beq.s	.mu
	asr.l	#1,d6
	move.l	d6,d0
	asr.l	#2,d0
	sub.l	d0,d6
	asr.l	#1,d7
	move.l	d7,d0
	asr.l	#2,d0
	sub.l	d0,d7
.mu	tst.b	inwade			; (wading: 3/4 as fast; waist-deep, half)
	beq.s	.mu1
	cmp.b	#2,inwade
	bne.s	.mu0
	asr.l	#1,d6
	asr.l	#1,d7
	bra.s	.mu1
.mu0	move.l	d6,d0
	asr.l	#2,d0
	sub.l	d0,d6
	move.l	d7,d0
	asr.l	#2,d0
	sub.l	d0,d7
.mu1	move.w	dt,d0			; (the machete bobs while walking)
	add.w	d0,bob
.still	tst.b	onslip			; (on something slippery: the slide changes slowly)
	beq	.sl0
	move.l	slipx,d0
	move.l	d6,d1
	sub.l	d0,d1
	asr.l	#4,d1
	add.l	d1,d0
	move.l	d0,slipx
	move.l	d0,d6
	move.l	slipy,d0
	move.l	d7,d1
	sub.l	d0,d1
	asr.l	#4,d1
	add.l	d1,d0
	move.l	d0,slipy
	move.l	d0,d7
	bra	.sl1
.sl0	move.l	d6,slipx
	move.l	d7,slipy
.sl1	tst.w	pusht			; a blow's push, a current's drift
	beq.s	.pu0
	move.w	dt,d0
	sub.w	d0,pusht
	bpl.s	.pu1
	clr.w	pusht
.pu1	move.w	dt,d0
	bra.s	.pu3
.pu2	add.l	pushx,d6
	add.l	pushy,d7
.pu3	dbra	d0,.pu2
.pu0	add.l	driftx,d6
	add.l	drifty,d7
	; on a mover: it carries the player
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
	cmp.l	#MUDNOJUMP,sink		; (too deep in mud to jump)
	bge.s	.j9
	cmp.b	#2,inwade		; (or in water to the waist)
	beq.s	.j9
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
.fell	move.l	ph_voidz,d0		; into a pit (or out of the world): back to the
	cmp.l	pz,d0			; last safe place, hurt
	ble.s	.done
	moveq	#SFX_SCREAM,d0
	bsr	sfx
	move.l	safex,px
	move.l	safey,py
	move.l	safez,pz
	clr.l	vz
	lea	m_pit,a0
	bsr	say
	move.w	#PITDMG,d0
	bsr	hurt
.done	rts

; wading in the shallows (the ground's surface byte 4: a paddy, knee-deep): slower, a splash
; going in; waist-deep (surface 6: the swamp's): half as fast, and no jumping (inwade 2)
wade:
	moveq	#0,d1
	tst.b	ground
	beq.s	.w0
	cmp.b	#6,surf
	bne.s	.wa
	moveq	#2,d1
	bra.s	.wb
.wa	cmp.b	#4,surf
	bne.s	.w0
	moveq	#1,d1
.wb	tst.b	inwade
	bne.s	.w0
	moveq	#SFX_SPLASH,d0
	bsr	sfx
.w0	move.b	d1,inwade
	moveq	#0,d1			; (and on something slippery: surface 5)
	tst.b	ground
	beq	.w1
	cmp.b	#5,surf
	seq	d1
.w1	move.b	d1,onslip
	rts

; the solid creatures (the type's flag bit 1: the water buffalo): the player can't walk into
; one, and is put back out of it by the side they are least far in
bodies:
	tst.b	over
	bne	.x
	lea	enram,a1
	COUNT	ph_nen,d7,.x
.e	cmp.w	#5,E_STATE(a1)
	bhs	.n
	bsr	etype
	btst	#1,ET_FLG(a2)
	beq	.n
	GETL	ET_HZ(a2),d2		; the heights overlap? (and the player's half height)
	add.l	#$7333,d2
	move.l	pz,d0
	sub.l	E_Z(a1),d0
	bpl.s	.z
	neg.l	d0
.z	cmp.l	d2,d0
	bge.s	.n
	GETL	ET_HXY(a2),d2		; across, the sizes added (the player's half width 0.25)
	add.l	#$4000,d2
	move.l	px,d0
	sub.l	E_X(a1),d0
	move.l	d0,d3
	bpl.s	.ax
	neg.l	d3
.ax	cmp.l	d2,d3
	bge.s	.n
	move.l	py,d1
	sub.l	E_Y(a1),d1
	move.l	d1,d4
	bpl.s	.ay
	neg.l	d4
.ay	cmp.l	d2,d4
	bge.s	.n
	cmp.l	d4,d3			; (out across x if it is farther across x than y)
	blt.s	.oy
	move.l	d2,d3
	tst.l	d0
	bpl.s	.ox
	neg.l	d3
.ox	add.l	E_X(a1),d3
	move.l	d3,px
	bra.s	.n
.oy	move.l	d2,d4
	tst.l	d1
	bpl.s	.oy1
	neg.l	d4
.oy1	add.l	E_Y(a1),d4
	move.l	d4,py
.n	lea	ESZ(a1),a1
	dbra	d7,.e
.x	rts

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

; with the quota found, in the way out: the phase is done
checkexit:
	tst.b	over
	bne.s	.d
	move.w	idols,d0
	cmp.w	ph_quota,d0
	blt.s	.d
	move.l	px,d0
	cmp.l	ph_exitx0,d0
	blt.s	.d
	cmp.l	ph_exitx1,d0
	bgt.s	.d
	move.l	py,d0
	cmp.l	ph_exity0,d0
	blt.s	.d
	cmp.l	ph_exity1,d0
	bgt.s	.d
	move.l	pz,d0			; (the feet)
	sub.l	#HALFZ,d0
	cmp.l	ph_exitz,d0
	bge.s	phasedone
.d	rts

; the phase is done: the score for the treasure beyond the quota and the relic; then the
; intermission, or at the journey's end the crown
phasedone:
	moveq	#SFX_WIN,d0
	bsr	sfx
	move.w	idols,d0
	sub.w	ph_quota,d0
	ble.s	.s1
	mulu	ph_tvalue,d0
	add.l	d0,score
.s1	tst.w	relicnow
	beq.s	.s2
	moveq	#0,d0
	move.w	ph_rvalue,d0
	add.l	d0,score
.s2	tst.w	ph_next
	bne.s	.i
	move.b	#2,over			; (2: won)
	move.l	#m_won,msgptr
	move.w	#30000,msgtime
	rts
.i	; the phase's numbers for the intermission (the next phase's load overwrites its header)
	move.l	ph_sname,a0
	lea	lastname,a1
	bsr	strcpy
	move.l	ph_stname,a0
	lea	lasttname,a1
	bsr	strcpy
	move.w	idols,lastfound
	move.w	ph_ntreas,lastntreas
	move.w	ph_quota,lastquota
	move.w	relicnow,lastrelic
	move.l	phticks,lastphticks
	cmp.w	#MAXLIVES,lives		; a life for the phase
	bhs.s	.l
	addq.w	#1,lives
.l	lea	inv,a0			; the totems last the phase alone
	moveq	#NSLOT-1,d0
.t	cmp.b	#3,(a0)+
	bne.s	.t1
	clr.b	-1(a0)
.t1	dbra	d0,.t
	clr.w	msgtime
	move.b	#1,inter
	rts

; a frame between phases: 1 shows "loading", 2 loads the next phase, 3 waits for Space
; (then the phase begins), 4 couldn't load it (Space: the title)
interframe:
	move.w	lastticks,d1		; (a frame a tick: it draws little)
.wt	bsr	getticks
	cmp.w	d1,d0
	beq.s	.wt
	move.b	inter,d0
	cmp.b	#1,d0
	bne.s	.i2
	move.b	#2,inter
	rts
.i2	cmp.b	#2,d0
	bne.s	.i3
	move.w	ph_next,d2		; (a phase not on the volume yet: the next after it)
.ld	move.w	d2,d0
	bsr	loadphase
	beq.s	.ok
	addq.w	#1,d2
	cmp.w	#8,d2
	blo.s	.ld
	bra.s	.no
.ok	move.b	#3,inter
	rts
.no	move.b	#4,inter
	rts
.i3	tst.b	jumpnew
	bne.s	.go
	tst.b	attack
	beq.s	.x
.go	cmp.b	#3,inter
	bne.s	.tt
	clr.b	inter
	add.w	#PHASEHP,health		; (some health back)
	cmp.w	#MAXHEALTH,health
	ble.s	.h
	move.w	#MAXHEALTH,health
.h	bsr	newphase
	bsr	snapsave		; (the phase's start is saved)
	st	nojump
	rts
.tt	clr.b	inter
	st	title
	bsr	newgame
	clr.w	msgtime
	rts
.x	rts

; the waystones: each lit once reached; reaching one (not the last one) saves the journey
waystones:
	move.l	ph_saves,a0
	move.l	ph_sprsave,a4
	moveq	#0,d7
	tst.w	ph_nsave
	beq	.x
.w	move.b	#110,d0
	btst	d7,savemask+1
	beq.s	.l
	move.b	#255,d0
.l	move.b	d0,30(a4)
	tst.b	over
	bne.s	.n
	cmp.w	cursave,d7
	beq.s	.n
	GETL	(a0),d0
	sub.l	px,d0
	GETL	4(a0),d1
	sub.l	py,d1
	bsr	hypot
	cmp.l	#$c000,d0
	bge.s	.n
	move.l	pz,d0			; (the feet, against its floor)
	sub.l	#HALFZ,d0
	GETL	8(a0),d1
	sub.l	d1,d0
	cmp.l	#-$4000,d0
	blt.s	.n
	cmp.l	#$14000,d0
	bge.s	.n
	move.w	d7,cursave
	bset	d7,savemask+1
	bsr	snapsave
	moveq	#SFX_SAVE,d0
	bsr	sfx
	move.l	a0,-(sp)
	lea	m_saved,a0
	bsr	say
	move.l	(sp)+,a0
.n	lea	16(a0),a0
	lea	32(a4),a4
	addq.w	#1,d7
	cmp.w	ph_nsave,d7
	blt	.w
.x	rts

; the sockets (the jungle's arch): one lit for each treasure found
sockets:
	move.l	ph_sprsock,a4
	COUNT	ph_nsock,d7,.x
	moveq	#0,d6
.s	move.b	#90,d0
	cmp.w	idols,d6
	bge	.l
	move.b	#255,d0
.l	move.b	d0,30(a4)
	lea	32(a4),a4
	addq.w	#1,d6
	dbra	d7,.s
.x	rts

; 1-8: use what is in that place in the pack
useitem:
	move.w	numkey,d0
	beq	.x
	cmp.w	#NSLOT,d0
	bhi	.x
	tst.b	over
	bne	.x
	lea	inv-1,a0
	add.w	d0,a0
	move.b	(a0),d1
	beq	.x
	cmp.b	#4,d1
	bne.s	.t
	cmp.w	#MAXHEALTH,health	; a herb heals
	blt.s	.h
	lea	m_nothurt,a0
	bra	say
.h	add.w	#HERBHP,health
	cmp.w	#MAXHEALTH,health
	ble.s	.h1
	move.w	#MAXHEALTH,health
.h1	clr.b	(a0)
	moveq	#SFX_HERB,d0
	bsr	sfx
	lea	m_useherb,a0
	bra	say
.t	lea	m_totemuse,a0		; (a totem works by itself)
	cmp.b	#3,d1
	beq.s	.t1
	lea	m_shielduse,a0		; (and a shield)
	cmp.b	#7,d1
	beq.s	.t1
	cmp.b	lampon,d1		; the lantern, the torch: lit, or put out
	beq.s	.t2
	move.b	d1,lampon
	lea	m_lamplit,a0
	cmp.b	#5,d1
	beq.s	.t1
	lea	m_torchlit,a0
.t1	bra	say
.t2	clr.b	lampon
	lea	m_lampout,a0
	bra	say
.x	rts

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
	GETL	PHASE+PH_SKYY,d1	; (the caves: the sky only past SKYY, where the shaft opens;
	tst.l	d1
	beq.s	.c9			; elsewhere it goes far down, out of sight, so no crack in
	cmp.l	py,d1			; the rock shows it)
	ble.s	.c9
	move.l	pz,d0
	sub.l	#20000<<16,d0
	LEL	d0
	move.l	d0,48(a0)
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
	sub.l	sink,d0			; (sunk in mud)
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
	tst.w	standdown		; (stood down: nothing till it is back up)
	beq.s	.m0
	move.w	standdown,d0
	sub.w	dt,d0
	bpl.s	.m1
	moveq	#0,d0
.m1	move.w	d0,standdown
	rts
.m0	tst.w	swing
	bne.s	.sw
	tst.b	over
	bne.s	.d
	tst.b	attack
	beq.s	.d
	bsr	harmnear		; only a harmless creature in reach: the blade lowered
	beq.s	.m2
	move.w	#STANDT,standdown
	moveq	#SFX_SHEATHE,d0
	bsr	sfx
	lea	m_harmless,a0
	bra	say
.m2	move.w	#SWINGT,swing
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
	cmp.b	#B_WANDER,ET_BEH(a2)	; (the harmless: the blade passes through)
	bhs	.n
	bsr	inreach
	beq	.n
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
	bsr	hitbeh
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

; d0 = 1 (Z clear) if the enemy a1 (type a2) is in the machete's reach: near enough in height,
; within its edge plus REACH across, and ahead (60 degrees either way); else 0 (Z set)
inreach:
	movem.l	d1-d4,-(sp)
	move.l	E_Z(a1),d0
	sub.l	pz,d0
	bpl.s	.h0
	neg.l	d0
.h0	cmp.l	#$14000,d0
	bhs.s	.no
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
	bge.s	.no
	move.w	yaw,d2
	bsr	along			; d0 = how far ahead
	move.l	d4,d1
	lsr.l	#1,d1			; ahead at least half the distance
	cmp.l	d1,d0
	blt.s	.no
	moveq	#1,d0
	bra.s	.x
.no	moveq	#0,d0
.x	movem.l	(sp)+,d1-d4
	tst.l	d0
	rts

; d0 = 1 (Z clear) if a harmless creature is in the machete's reach and nothing else is
harmnear:
	movem.l	d1-d7/a1-a2,-(sp)
	moveq	#0,d6
	lea	enram,a1
	COUNT	ph_nen,d7,.x
.e	cmp.w	#5,E_STATE(a1)
	bge.s	.n
	bsr	etype
	bsr	inreach
	beq.s	.n
	cmp.b	#B_WANDER,ET_BEH(a2)
	blo.s	.no			; (something to strike: a swing)
	moveq	#1,d6
.n	lea	ESZ(a1),a1
	dbra	d7,.e
.x	move.l	d6,d0
	movem.l	(sp)+,d1-d7/a1-a2
	tst.l	d0
	rts
.no	moveq	#0,d6
	bra.s	.x

; the enemy a1 (type a2) is struck: a thief drops what it stole and runs, a clinger lets go,
; a lurker drops, a pouncer's leap ends
hitbeh:
	movem.l	d0/a0,-(sp)
	cmp.b	#B_THIEF,ET_BEH(a2)
	bne.s	.o
	move.w	#1,E_MODE(a1)
	move.w	#FLEET,E_T2(a1)
	tst.w	E_CARRY(a1)
	beq.s	.x
	clr.w	E_CARRY(a1)
	addq.w	#1,idols
	moveq	#SFX_COIN,d0
	bsr	sfx
	lea	m_gotback,a0
	bsr	say
	bra.s	.x
.o	clr.w	E_MODE(a1)
.x	movem.l	(sp)+,d0/a0
	rts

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
.n	lea	64(a0),a0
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
	clr.w	sdf
	tst.w	standdown
	beq.s	.n0
	moveq	#STANDT,d1		; stood down: 12 ticks lowering, held, 12 raising
	sub.w	standdown,d1
	bmi.s	.sd0			; (more than STANDT left: held)
	cmp.w	#12,d1
	blt.s	.sd1
.sd0	move.w	standdown,d1
	cmp.w	#12,d1
	blt.s	.sd1
	moveq	#12,d1
.sd1	move.w	d1,sdf
	move.w	#ASTAND-AIDLE,d0
	muls	d1,d0
	divs	#12,d0
	add.w	#AIDLE,d0
	bra	.a3
.n0	moveq	#SWINGT,d1		; d1 = the ticks since the swing began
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
	move.w	sdf,d0			; (stood down: lower, and a little to the right)
	mulu	#SDROP,d0
	add.w	d0,d7
	lsr.w	#2,d0
	add.w	d0,d6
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

; the health bar's length, the pack's pictures, the way out's light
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
	lea	L_HUD+6+32+20,a0	; the pack: each place's picture
	lea	inv,a1
	lea	itemtex,a2
	moveq	#NSLOT-1,d1
.i	moveq	#0,d0
	move.b	(a1)+,d0
	add.w	d0,d0
	move.w	(a2,d0.w),d0
	move.b	d0,(a0)
	lsr.w	#8,d0
	move.b	d0,1(a0)
	lea	32(a0),a0
	dbra	d1,.i
	move.l	ph_sprexit,a0		; the way out's light, once it is open
	move.l	#$000038ff,d0		; (z -200: out of sight)
	move.w	idols,d1
	cmp.w	ph_quota,d1
	blt.s	.g
	move.l	glowz,d0
	LEL	d0
.g	move.l	d0,8(a0)
	rts
.x	move.b	d0,(a0)
	move.w	d0,d1
	lsr.w	#8,d1
	move.b	d1,1(a0)
	rts

; ---- the enemies ----------------------------------------------------------------------------------

enemies:
	move.w	jagt,d0			; (a jaguar's hunting, heard by the birds)
	sub.w	dt,d0
	bpl	.jt
	moveq	#0,d0
.jt	move.w	d0,jagt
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
	clr.l	E_MZ(a1)
	moveq	#0,d2
	move.b	ET_BEH(a2),d2
	move.w	d2,ebeh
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
.alive	cmp.w	#B_WANDER,ebeh		; (the harmless: their own ways)
	bhs	.harm
	; sees the player (no wall between, near enough, the player alive)?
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
	cmp.w	#B_LURK,ebeh		; (a lurker hiding, a clinger holding on)
	bne.s	.al1
	tst.w	E_MODE(a1)
	bne	.lurk
.al1	cmp.w	#B_CLING,ebeh
	bne.s	.al2
	tst.w	E_MODE(a1)
	bne	.latch
.al2	cmp.w	#4,d2
	beq	.reel
	cmp.w	#3,d2
	beq	.strike
	; waiting or hunting (E_TIMER: the pause after a strike)
	move.w	dt,d3
	sub.w	d3,E_TIMER(a1)
	bpl.s	.cd
	clr.w	E_TIMER(a1)
.cd	tst.w	E_ALERT(a1)
	beq	.idle
	cmp.w	#1,d2			; (it has just seen the player: its sound)
	bne.s	.cd1
	move.l	d0,-(sp)		; (d0, d1: to the player, for the walk)
	moveq	#0,d0
	bsr	esfx
	move.l	(sp)+,d0
.cd1	move.w	#2,E_STATE(a1)
	tst.b	over
	bne	.grav
	move.w	ebeh,d3			; (each behaviour its own way)
	cmp.w	#B_POUNCE,d3
	beq	.pounce
	cmp.w	#B_FLY,d3
	beq	.fly
	cmp.w	#B_THIEF,d3
	beq	.thief
	cmp.w	#B_THROW,d3
	beq	.throw
	cmp.w	#B_CLING,d3
	beq	.swim
.reachck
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
	btst	#3,ET_FLG(a2)		; (a crocodile in the water: 3 times as fast)
	beq.s	.wk1
	move.l	d0,-(sp)
	GETL	PHASE+PH_FLOATZ,d0
	add.l	#$1000,d0
	cmp.l	E_Z(a1),d0
	blt.s	.wk0
	mulu	#3,d1
.wk0	move.l	(sp)+,d0
.wk1	mulu	dt,d1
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
	cmp.w	#B_THROW,ebeh		; (a thrower's throw: a spear)
	bne.s	.sk1
	tst.w	E_MODE(a1)
	beq.s	.sk1
	clr.w	E_MODE(a1)
	move.w	#THROWGAP,E_T2(a1)
	bsr	throwspear
	bra	.grav
.sk1	GETL	ET_REACH(a2),d3
	add.l	#$6000,d3
	cmp.l	E_DIST(a1),d3
	blt	.sk8
	move.l	E_Z(a1),d3
	sub.l	pz,d3
	bpl.s	.z2
	neg.l	d3
.z2	cmp.l	#$18000,d3
	bhs	.sk8
	cmp.w	#B_THIEF,ebeh
	beq	.steal
	cmp.w	#B_CLING,ebeh
	beq	.clamp
	move.w	ET_DMG(a2),d0
	ror.w	#8,d0
	bsr	hurt
.sk8	cmp.w	#B_FLY,ebeh		; (a flier, hit or miss: off, to come again)
	bne	.grav
	move.w	#1,E_MODE(a1)
	move.w	#50,E_T2(a1)
	bra	.grav
.steal	; a thief: snatches one treasure and runs (none: a bite, and it runs)
	move.w	#1,E_MODE(a1)
	move.w	#FLEET,E_T2(a1)
	tst.w	idols
	beq.s	.st1
	subq.w	#1,idols
	move.w	#1,E_CARRY(a1)
	move.w	#FLEET*2,E_T2(a1)
	moveq	#SFX_STEAL,d0
	bsr	sfx
	lea	m_steal,a0
	bsr	say
	bra	.grav
.st1	move.w	ET_DMG(a2),d0
	ror.w	#8,d0
	bsr	hurt
	bra	.grav
.clamp	; a clinger: holds on
	move.w	#1,E_MODE(a1)
	move.w	#DRAINT,E_T2(a1)
	lea	m_leech,a0
	bsr	say
	bra	.grav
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
.grav	; gravity, and its TRACE: from where it is by the move (a flier, a swimmer: its own
	; move up instead)
	bsr	floats
	beq.s	.gr0
	clr.l	E_VZ(a1)
	move.l	E_MZ(a1),d5
	bra.s	.g3
.gr0	move.w	dt,d0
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
.idle	; not hunting: a flier circles where it started, a swimmer drifts there; the rest wait
	move.w	ebeh,d3
	cmp.w	#B_FLY,d3
	beq.s	.id1
	cmp.w	#B_CLING,d3
	bne	.grav
	bsr	einwater
	beq	.grav
.id1	move.w	E_ANIM(a1),d0
	mulu	#150,d0
	bsr	sincos
	move.l	d0,d4
	move.l	d1,d0
	move.l	#$13333,d1		; (1.2 round)
	bsr	fxmul
	add.l	E_HOMEX(a1),d0
	move.l	d0,ftx
	move.l	d4,d0
	move.l	#$13333,d1
	bsr	fxmul
	add.l	E_HOMEY(a1),d0
	move.l	d0,fty
	move.l	E_HOMEZ(a1),ftz
	bsr	flyto
	bra	.grav
.pounce	; a pouncer: crouches, then leaps at the player (the birds near it fly off)
	move.l	E_X(a1),jagx
	move.l	E_Y(a1),jagy
	move.w	#60,jagt
	move.w	E_MODE(a1),d3
	cmp.w	#1,d3
	beq	.pcr
	cmp.w	#2,d3
	beq	.plp
	move.w	dt,d3			; (its wait between leaps)
	sub.w	d3,E_T2(a1)
	bpl.s	.pc0
	clr.w	E_T2(a1)
.pc0	tst.w	E_T2(a1)
	bne	.reachck
	tst.w	E_TIMER(a1)
	bne	.reachck
	btst	#0,34(a4)		; (it sees the player)
	bne	.reachck
	move.l	E_DIST(a1),d3
	cmp.l	#LEAPMIN,d3
	blt	.reachck
	cmp.l	#LEAPMAX,d3
	bgt	.reachck
	move.l	E_Z(a1),d3
	sub.l	pz,d3
	bpl.s	.pc1
	neg.l	d3
.pc1	cmp.l	#$10000,d3
	bhs	.reachck
	tst.b	E_GROUND(a1)
	beq	.reachck
	move.w	#1,E_MODE(a1)
	move.w	#CROUCHT,E_T2(a1)
	bra	.grav
.pcr	move.w	dt,d3			; crouching
	sub.w	d3,E_T2(a1)
	bgt	.grav
	move.w	#2,E_MODE(a1)		; the leap: at the player, and up
	clr.w	E_T2(a1)
	clr.w	E_CARRY(a1)
	bsr	atan2
	bsr	sincos
	move.l	d0,d4
	move.l	d1,d0
	move.l	#LEAPV,d1
	bsr	fxmul
	move.l	d0,E_KBX(a1)
	move.l	d4,d0
	move.l	#LEAPV,d1
	bsr	fxmul
	move.l	d0,E_KBY(a1)
	move.l	#LEAPVZ,E_VZ(a1)
	clr.b	E_GROUND(a1)
	moveq	#1,d0
	bsr	esfx
	bra	.grav
.plp	move.w	dt,d3			; in the air: on along the leap
	add.w	d3,E_T2(a1)
	move.w	dt,d4
	bra.s	.pl1
.pl0	move.l	E_KBX(a1),d3
	add.l	d3,E_MX(a1)
	move.l	E_KBY(a1),d3
	add.l	d3,E_MY(a1)
.pl1	dbra	d4,.pl0
	tst.w	E_CARRY(a1)		; it meets the player: hurts (once), knocks them on
	bne.s	.pl2
	GETL	ET_HXY(a2),d3
	add.l	#$8000,d3
	cmp.l	E_DIST(a1),d3
	blt.s	.pl2
	move.l	E_Z(a1),d3
	sub.l	pz,d3
	bpl.s	.pl3
	neg.l	d3
.pl3	cmp.l	#$10000,d3
	bhs.s	.pl2
	move.w	#1,E_CARRY(a1)
	move.w	ET_DMG(a2),d0
	ror.w	#8,d0
	bsr	hurt
	bsr	kbpush
.pl2	cmp.w	#8,E_T2(a1)		; landed: a pause, and a while before the next
	blt	.grav
	tst.b	E_GROUND(a1)
	beq	.grav
	clr.w	E_MODE(a1)
	move.w	#COOLDOWN,E_TIMER(a1)
	move.w	#LEAPGAP,E_T2(a1)
	clr.l	E_KBX(a1)
	clr.l	E_KBY(a1)
	bra	.grav
.fly	; a flier: at the player's middle, a bite in reach; after it, off and up a while
	tst.w	E_MODE(a1)
	bne	.fr
	tst.w	E_TIMER(a1)
	bne.s	.fl1
	GETL	ET_REACH(a2),d3
	cmp.l	E_DIST(a1),d3
	blt.s	.fl1
	move.l	E_Z(a1),d3
	sub.l	pz,d3
	bpl.s	.fl0
	neg.l	d3
.fl0	cmp.l	#$c000,d3
	bhs.s	.fl1
	move.w	#3,E_STATE(a1)
	move.w	ET_WINDUP(a2),d3
	ror.w	#8,d3
	move.w	d3,E_TIMER(a1)
	bra	.grav
.fl1	move.l	px,ftx
	move.l	py,fty
	move.l	pz,d3
	add.l	#$3000,d3
	move.l	d3,ftz
	bsr	flyto
	bra	.grav
.fr	move.w	dt,d3
	sub.w	d3,E_T2(a1)
	bgt.s	.fr1
	clr.w	E_MODE(a1)
.fr1	move.l	E_X(a1),d3		; (away from the player, up)
	add.l	d3,d3
	sub.l	px,d3
	move.l	d3,ftx
	move.l	E_Y(a1),d3
	add.l	d3,d3
	sub.l	py,d3
	move.l	d3,fty
	move.l	pz,d3
	add.l	#$18000,d3
	move.l	d3,ftz
	bsr	flyto
	bra	.grav
.thief	; a thief: comes to snatch (mode 0), runs off (1), keeps away with its loot (2)
	move.w	E_MODE(a1),d3
	beq	.reachck
	cmp.w	#1,d3
	bne.s	.tr
	move.w	dt,d3
	sub.w	d3,E_T2(a1)
	bgt.s	.tf
	move.w	#2,E_MODE(a1)		; (run far enough: it rests, or with nothing, comes again)
	tst.w	E_CARRY(a1)
	bne	.grav
	clr.w	E_MODE(a1)
	move.w	#COOLDOWN*3,E_TIMER(a1)
	bra	.grav
.tf	neg.l	d0			; away from the player, a quarter faster
	neg.l	d1
	bsr	atan2
	bsr	sincos
	move.l	d0,d4
	move.l	d1,d0
	GETL	ET_SPEED(a2),d1
	move.l	d1,d3
	asr.l	#2,d3
	add.l	d3,d1
	mulu	dt,d1
	move.l	d1,d3
	bsr	fxmul
	move.l	d0,E_MX(a1)
	move.l	d4,d0
	move.l	d3,d1
	bsr	fxmul
	move.l	d0,E_MY(a1)
	bra	.grav
.tr	cmp.l	#$40000,E_DIST(a1)	; resting: off again when the player comes within 4
	bgt	.grav
	move.w	#1,E_MODE(a1)
	move.w	#FLEET,E_T2(a1)
	moveq	#0,d0
	bsr	esfx
	bra	.grav
.throw	; a thrower: too near, it backs off (or strikes in reach); too far, it comes; between,
	; it throws a spear when it sees the player
	move.w	dt,d3
	sub.w	d3,E_T2(a1)
	bpl.s	.tw0
	clr.w	E_T2(a1)
.tw0	move.l	E_DIST(a1),d3
	cmp.l	#KEEPNEAR,d3
	bge.s	.tw1
	GETL	ET_REACH(a2),d4
	cmp.l	d4,d3
	ble	.reachck
	neg.l	d0
	neg.l	d1
	bra	.walk
.tw1	cmp.l	#KEEPFAR,d3
	bgt	.walk
	btst	#0,34(a4)
	bne	.walk
	tst.w	E_T2(a1)
	bne	.grav
	tst.w	E_TIMER(a1)
	bne	.grav
	move.w	#3,E_STATE(a1)
	move.w	#1,E_MODE(a1)
	move.w	ET_WINDUP(a2),d3
	ror.w	#8,d3
	move.w	d3,E_TIMER(a1)
	bra	.grav
.swim	; a clinger: in the water, swims at the player when they are in it too, and clings;
	; out of it, stranded
	bsr	einwater
	beq	.grav
	tst.b	wet
	beq	.id1
	tst.w	E_TIMER(a1)
	bne.s	.sw1
	GETL	ET_REACH(a2),d3
	cmp.l	E_DIST(a1),d3
	blt.s	.sw1
	move.l	E_Z(a1),d3
	sub.l	pz,d3
	bpl.s	.sw0
	neg.l	d3
.sw0	cmp.l	#$e000,d3
	bhs.s	.sw1
	move.w	#3,E_STATE(a1)
	move.w	ET_WINDUP(a2),d3
	ror.w	#8,d3
	move.w	d3,E_TIMER(a1)
	bra	.grav
.sw1	move.l	px,ftx
	move.l	py,fty
	move.l	pz,ftz
	bsr	flyto
.sw2	move.l	ph_waterz,d3		; (not out of the water)
	sub.l	#$1800,d3
	sub.l	E_Z(a1),d3
	cmp.l	E_MZ(a1),d3
	bge	.grav
	move.l	d3,E_MZ(a1)
	bra	.grav
.lurk	; a lurker hiding: still, till the player comes under it; then it drops and hunts
	tst.b	over
	bne	.still
	cmp.l	#LURKR,E_DIST(a1)
	bgt	.still
	move.l	pz,d3
	cmp.l	E_Z(a1),d3
	bge	.still
	clr.w	E_MODE(a1)
	move.w	#2,E_STATE(a1)
	move.w	#ALERTT,E_ALERT(a1)
	clr.l	E_VZ(a1)
	clr.b	E_GROUND(a1)
	moveq	#0,d0
	bsr	esfx
	bra	.grav
.latch	; a clinger holding on: in front of the player, low, draining them
	move.w	dt,d3
	sub.w	d3,E_T2(a1)
	bgt.s	.la1
	move.w	#DRAINT,E_T2(a1)
	tst.b	over
	bne.s	.la1
	move.w	ET_DMG(a2),d0
	ror.w	#8,d0
	bsr	hurt
.la1	move.w	yaw,d0
	bsr	sincos
	move.l	d0,d4
	move.l	d1,d0
	move.l	#$7333,d1		; (0.45 in front)
	bsr	fxmul
	add.l	px,d0
	LEL	d0
	move.l	d0,4(a3)
	move.l	d0,16(a3)
	move.l	d4,d0
	move.l	#$7333,d1
	bsr	fxmul
	add.l	py,d0
	LEL	d0
	move.l	d0,8(a3)
	move.l	d0,20(a3)
	move.l	pz,d0
	sub.l	#$6000,d0
	LEL	d0
	move.l	d0,12(a3)
	move.l	d0,24(a3)
	rts
.still	move.l	E_X(a1),d0		; (no move, no fall)
	LEL	d0
	move.l	d0,4(a3)
	move.l	d0,16(a3)
	move.l	E_Y(a1),d0
	LEL	d0
	move.l	d0,8(a3)
	move.l	d0,20(a3)
	move.l	E_Z(a1),d0
	LEL	d0
	move.l	d0,12(a3)
	move.l	d0,24(a3)
	rts
.harm	move.w	dt,d3			; the harmless: each its own way (T2 its timer)
	add.w	d3,E_ANIM(a1)
	sub.w	d3,E_T2(a1)
	bpl.s	.hm0
	clr.w	E_T2(a1)
.hm0	move.w	ebeh,d3
	cmp.w	#B_PERCH,d3
	beq	.perch
	cmp.w	#B_SHOAL,d3
	beq	.shoal
	cmp.w	#B_GLOW,d3
	beq	.glow
	; a wanderer: grazes (mode 0), ambles to a place near where it started (2), and flees
	; from the player (1) while they are near, and a while after; a calm one (flag bit 2)
	; grazes on where it is
	btst	#2,ET_FLG(a2)
	beq.s	.wd0
	clr.w	E_MODE(a1)
	bra	.grav
.wd0	tst.b	over
	bne.s	.wd2
	cmp.l	#FLEER,E_DIST(a1)
	bgt.s	.wd2
	cmp.w	#1,E_MODE(a1)
	beq.s	.wd1
	move.w	#1,E_MODE(a1)		; (startled: its sound)
	move.l	d0,-(sp)
	moveq	#0,d0
	bsr	esfx
	move.l	(sp)+,d0
.wd1	move.w	#FLEET,E_T2(a1)
.wd2	move.w	E_MODE(a1),d3
	cmp.w	#1,d3
	bne.s	.wd3
	tst.w	E_T2(a1)		; fleeing
	beq	.wd5
	neg.l	d0
	neg.l	d1
	move.l	#$10000,d2
	bsr	emove
	bra	.grav
.wd3	cmp.w	#2,d3
	bne.s	.wd4
	tst.w	E_T2(a1)		; ambling there (E_KBX, E_KBY: the place)
	beq	.wd5
	move.l	E_KBX(a1),d0
	sub.l	E_X(a1),d0
	move.l	E_KBY(a1),d1
	sub.l	E_Y(a1),d1
	movem.l	d0-d1,-(sp)
	bsr	hypot
	cmp.l	#$4000,d0
	movem.l	(sp)+,d0-d1		; (the flags stay)
	blt	.wd5
	move.l	#$5000,d2
	bsr	emove
	bra	.grav
.wd4	tst.w	E_T2(a1)		; grazing: then off to another place within 2.5
	bne	.grav
	move.w	#2,E_MODE(a1)
	move.w	#240,E_T2(a1)
	move.w	E_ANIM(a1),d0
	mulu	#40503,d0
	bsr	sincos
	move.l	d0,d4
	move.l	d1,d0
	move.l	#$28000,d1
	bsr	fxmul
	add.l	E_HOMEX(a1),d0
	move.l	d0,E_KBX(a1)
	move.l	d4,d0
	move.l	#$28000,d1
	bsr	fxmul
	add.l	E_HOMEY(a1),d0
	move.l	d0,E_KBY(a1)
	bra	.grav
.wd5	clr.w	E_MODE(a1)		; grazes a while
	move.w	E_ANIM(a1),d3
	and.w	#127,d3
	add.w	#150,d3
	move.w	d3,E_T2(a1)
	bra	.grav
.perch	; a percher: sits still (mode 0); the player near (or a jaguar hunting near it), it
	; flies off up and away (1), then glides down ahead till it lands (2)
	tst.b	over
	bne	.pe2
	tst.w	jagt
	beq	.pj
	move.l	E_X(a1),d3
	sub.l	jagx,d3
	bpl	.pj1
	neg.l	d3
.pj1	cmp.l	#JAGNEAR,d3
	bhs	.pj
	move.l	E_Y(a1),d3
	sub.l	jagy,d3
	bpl	.pj2
	neg.l	d3
.pj2	cmp.l	#JAGNEAR,d3
	blo	.pst
.pj	cmp.l	#PERCHR,E_DIST(a1)
	bgt.s	.pe2
	move.l	E_Z(a1),d3
	sub.l	pz,d3
	bpl.s	.pe0
	neg.l	d3
.pe0	cmp.l	#$30000,d3
	bhs.s	.pe2
.pst	cmp.w	#1,E_MODE(a1)
	beq.s	.pe1
	move.w	#1,E_MODE(a1)		; (startled: its sound)
	move.l	d0,-(sp)
	moveq	#0,d0
	bsr	esfx
	move.l	(sp)+,d0
.pe1	move.w	#100,E_T2(a1)
.pe2	move.w	E_MODE(a1),d3
	beq	.still
	cmp.w	#1,d3
	bne.s	.pe5
	tst.w	E_T2(a1)
	bne.s	.pe3
	move.w	#2,E_MODE(a1)		; (far enough: down to land)
	move.w	#300,E_T2(a1)
.pe3	move.l	E_X(a1),d3		; away from the player, and up
	add.l	d3,d3
	sub.l	px,d3
	move.l	d3,ftx
	move.l	E_Y(a1),d3
	add.l	d3,d3
	sub.l	py,d3
	move.l	d3,fty
	move.l	E_HOMEZ(a1),d3
	cmp.l	pz,d3
	bge.s	.pe4
	move.l	pz,d3
.pe4	add.l	#$18000,d3
	move.l	d3,ftz
	bsr	flyto
	bra	.grav
.pe5	tst.b	E_GROUND(a1)		; gliding down ahead (the way it faces)
	bne.s	.pe6
	tst.w	E_T2(a1)
	beq.s	.pe6
	move.w	E_FACE(a1),d0
	bsr	sincos
	add.l	E_X(a1),d1
	move.l	d1,ftx
	add.l	E_Y(a1),d0
	move.l	d0,fty
	move.l	E_Z(a1),d3
	sub.l	#$10000,d3
	move.l	d3,ftz
	bsr	flyto
	bra	.grav
.pe6	clr.w	E_MODE(a1)		; landed (or tired of looking): sits
	moveq	#1,d0
	bsr	esfx
	bra	.still
.shoal	; a fish: swims round where it started with its shoal; darts off from the player
	; swimming near it
	tst.b	wet
	beq.s	.sh2
	cmp.l	#$18000,E_DIST(a1)
	bgt.s	.sh2
	tst.w	E_T2(a1)
	bne.s	.sh1
	move.l	d0,-(sp)
	moveq	#0,d0
	bsr	esfx
	move.l	(sp)+,d0
.sh1	move.w	#40,E_T2(a1)
.sh2	tst.w	E_T2(a1)
	beq.s	.sh3
	move.l	E_X(a1),d3		; darting away, at its depth
	add.l	d3,d3
	sub.l	px,d3
	move.l	d3,ftx
	move.l	E_Y(a1),d3
	add.l	d3,d3
	sub.l	py,d3
	move.l	d3,fty
	move.l	E_Z(a1),ftz
	bra.s	.sh4
.sh3	move.l	#$c000,d2		; round where it started, 0.75 out
	move.w	#120,d3
	bsr	circle
	move.l	E_HOMEZ(a1),ftz
.sh4	bsr	flyto
	bra	.sw2
.glow	; fireflies: drift round where they started, bobbing; drift off from the player near
	cmp.l	#$18000,E_DIST(a1)
	bgt.s	.gw1
	move.w	#60,E_T2(a1)
.gw1	tst.w	E_T2(a1)
	beq.s	.gw2
	move.l	E_X(a1),d3
	add.l	d3,d3
	sub.l	px,d3
	move.l	d3,ftx
	move.l	E_Y(a1),d3
	add.l	d3,d3
	sub.l	py,d3
	move.l	d3,fty
	move.l	E_HOMEZ(a1),ftz
	bra.s	.gw3
.gw2	move.l	#$8000,d2		; round, half a unit out
	moveq	#60,d3
	bsr	circle
	move.w	E_ANIM(a1),d0		; bobbing a quarter up and down
	mulu	#90,d0
	bsr	sincos
	asr.l	#2,d0
	add.l	E_HOMEZ(a1),d0
	move.l	d0,ftz
.gw3	bsr	flyto
	bra	.grav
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

; d0 = 1 (Z clear) if the enemy a1 floats this frame: a flier alive, a clinger alive in the
; water or holding on; else 0 (Z set)
floats:
	cmp.w	#5,E_STATE(a1)
	bhs.s	.no
	bsr	etype
	btst	#3,ET_FLG(a2)		; (a crocodile, asleep too: floats at the phase's FLOATZ, its
	beq.s	.nc			; eyes out of the water, when it is that low; higher, it walks)
	GETL	PHASE+PH_FLOATZ,d0
	cmp.l	E_Z(a1),d0
	blt.s	.no
	sub.l	E_Z(a1),d0
	move.l	d0,E_MZ(a1)
	bra.s	.yes
.nc	tst.w	E_STATE(a1)
	beq.s	.no
	cmp.w	#B_FLY,ebeh
	beq.s	.yes
	cmp.w	#B_PERCH,ebeh		; (the percher, the shoal, the glow)
	bhs.s	.yes
	cmp.w	#B_CLING,ebeh
	bne.s	.no
	tst.w	E_MODE(a1)
	bne.s	.yes
	bra	einwater
.yes	moveq	#1,d0
	rts
.no	moveq	#0,d0
	rts

; d0 = 1 (Z clear) if the enemy a1 is in the pool's water, else 0 (Z set)
einwater:
	move.l	E_Z(a1),d0
	cmp.l	ph_waterz,d0
	bge.s	.no
	move.l	E_X(a1),d0
	cmp.l	ph_poolx0,d0
	blt.s	.no
	cmp.l	ph_poolx1,d0
	bgt.s	.no
	move.l	E_Y(a1),d0
	cmp.l	ph_pooly0,d0
	blt.s	.no
	cmp.l	ph_pooly1,d0
	bgt.s	.no
	moveq	#1,d0
	rts
.no	moveq	#0,d0
	rts

; the enemy a1 (type a2) flies or swims toward ftx, fty, ftz at its speed, weaving: its move
; across (E_MX, E_MY) and up (E_MZ)
flyto:
	movem.l	d0-d4,-(sp)
	GETL	ET_SPEED(a2),d4
	mulu	dt,d4			; d4: how far this frame
	move.l	ftx,d0
	sub.l	E_X(a1),d0
	move.l	fty,d1
	sub.l	E_Y(a1),d1
	movem.l	d0-d1,-(sp)
	bsr	hypot
	move.l	d0,d2
	movem.l	(sp)+,d0-d1
	cmp.l	d4,d2			; (near: right there)
	bgt.s	.f1
	move.l	d0,E_MX(a1)
	move.l	d1,E_MY(a1)
	bra.s	.z
.f1	bsr	atan2			; (the way, weaving either side)
	move.w	d0,d3
	move.w	E_ANIM(a1),d0
	mulu	#700,d0
	bsr	sincos
	asr.l	#4,d0
	add.w	d0,d3
	move.w	d3,d0
	bsr	sincos
	move.l	d0,d2
	move.l	d1,d0
	move.l	d4,d1
	bsr	fxmul
	move.l	d0,E_MX(a1)
	move.l	d2,d0
	move.l	d4,d1
	bsr	fxmul
	move.l	d0,E_MY(a1)
.z	move.l	ftz,d0			; up or down, at most as far
	sub.l	E_Z(a1),d0
	cmp.l	d4,d0
	ble.s	.z1
	move.l	d4,d0
.z1	neg.l	d4
	cmp.l	d4,d0
	bge.s	.z2
	move.l	d4,d0
.z2	move.l	d0,E_MZ(a1)
	movem.l	(sp)+,d0-d4
	rts

; the enemy a1 (type a2) moves the way of the vector d0, d1 at its speed times d2 (16.16)
emove:
	movem.l	d0-d4,-(sp)
	bsr	atan2
	bsr	sincos
	move.l	d0,d3			; sin
	move.l	d1,d4			; cos
	GETL	ET_SPEED(a2),d0
	move.l	d2,d1
	bsr	fxmul
	mulu	dt,d0			; (under 1: a word)
	move.l	d0,d2
	move.l	d4,d0
	move.l	d2,d1
	bsr	fxmul
	move.l	d0,E_MX(a1)
	move.l	d3,d0
	move.l	d2,d1
	bsr	fxmul
	move.l	d0,E_MY(a1)
	movem.l	(sp)+,d0-d4
	rts

; ftx, fty = a point d2 (16.16) from where the enemy a1 started, going round as its E_ANIM
; times d3.w
circle:
	movem.l	d0-d4,-(sp)
	move.w	E_ANIM(a1),d0
	mulu	d3,d0
	bsr	sincos
	move.l	d0,d4
	move.l	d1,d0
	move.l	d2,d1
	bsr	fxmul
	add.l	E_HOMEX(a1),d0
	move.l	d0,ftx
	move.l	d4,d0
	move.l	d2,d1
	bsr	fxmul
	add.l	E_HOMEY(a1),d0
	move.l	d0,fty
	movem.l	(sp)+,d0-d4
	rts

; the player knocked on the way the pouncer a1 leaps (the more of its kbx, kby)
kbpush:
	movem.l	d0-d3,-(sp)
	move.l	E_KBX(a1),d1
	move.l	d1,d0
	bpl.s	.k1
	neg.l	d0
.k1	move.l	E_KBY(a1),d2
	move.l	d2,d3
	bpl.s	.k2
	neg.l	d3
.k2	cmp.l	d3,d0
	blt.s	.ky
	moveq	#0,d0
	tst.l	d1
	bpl.s	.k3
	moveq	#1,d0
	bra.s	.k3
.ky	moveq	#2,d0
	tst.l	d2
	bpl.s	.k3
	moveq	#3,d0
.k3	bsr	pushdir
	movem.l	(sp)+,d0-d3
	rts

; the thrower a1 throws a spear at the player (if one is free): from its shoulder, at the
; player's middle, flying straight at SPEARSPD
throwspear:
	movem.l	d0-d4/a0,-(sp)
	lea	projram,a0
	moveq	#MAXPROJ-1,d4
.f	tst.w	PR_LIFE(a0)
	beq.s	.got
	lea	PRSZ(a0),a0
	dbra	d4,.f
	bra	.x
.got	move.l	E_X(a1),PR_X(a0)
	move.l	E_Y(a1),PR_Y(a0)
	move.l	E_Z(a1),d0
	add.l	#$4000,d0
	move.l	d0,PR_Z(a0)
	move.l	px,d0
	sub.l	E_X(a1),d0
	move.l	py,d1
	sub.l	E_Y(a1),d1
	bsr	atan2
	move.w	d0,PR_YAW(a0)
	bsr	sincos
	move.l	d0,d2
	move.l	d1,d0
	move.l	#SPEARSPD,d1
	bsr	fxmul
	move.l	d0,PR_VX(a0)
	move.l	d2,d0
	move.l	#SPEARSPD,d1
	bsr	fxmul
	move.l	d0,PR_VY(a0)
	move.l	E_DIST(a1),d0		; its time: the distance / SPEARSPD (ticks)
	divu	#SPEARSPD,d0
	and.l	#$ffff,d0
	bne.s	.t1
	moveq	#1,d0
.t1	move.l	pz,d1			; up or down by the difference over that time
	sub.l	PR_Z(a0),d1
	divs	d0,d1
	ext.l	d1
	move.l	d1,PR_VZ(a0)
	add.w	#12,d0
	move.w	d0,PR_LIFE(a0)
	move.w	ET_DMG(a2),d0
	ror.w	#8,d0
	move.w	d0,PR_DMG(a0)
.x	movem.l	(sp)+,d0-d4/a0
	rts

; the thrown spears: each flies on, hurts the player it meets, and its MATRIX follows it
projectiles:
	lea	projram,a1
	move.l	ph_proj,a0
	COUNT	ph_nproj,d7,.x
.p	GETA	(a0),a2,d0
	tst.w	PR_LIFE(a1)
	beq	.hide
	move.w	dt,d0
	sub.w	d0,PR_LIFE(a1)
	bgt.s	.m
	clr.w	PR_LIFE(a1)
	bra	.hide
.m	move.w	dt,d1
	bra.s	.m1
.m0	move.l	PR_VX(a1),d0
	add.l	d0,PR_X(a1)
	move.l	PR_VY(a1),d0
	add.l	d0,PR_Y(a1)
	move.l	PR_VZ(a1),d0
	add.l	d0,PR_Z(a1)
.m1	dbra	d1,.m0
	move.l	PR_X(a1),d0		; meets the player?
	sub.l	px,d0
	bpl.s	.a0
	neg.l	d0
.a0	cmp.l	#$6000,d0
	bhs.s	.show
	move.l	PR_Y(a1),d0
	sub.l	py,d0
	bpl.s	.a1
	neg.l	d0
.a1	cmp.l	#$6000,d0
	bhs.s	.show
	move.l	PR_Z(a1),d0
	sub.l	pz,d0
	bpl.s	.a2
	neg.l	d0
.a2	cmp.l	#HALFZ,d0
	bhs.s	.show
	move.w	PR_DMG(a1),d0
	bsr	spearhurt
	clr.w	PR_LIFE(a1)
	bra.s	.hide
.show	move.w	PR_YAW(a1),d0		; its MATRIX: turned the way it flies, where it is
	bsr	sincos
	LEL	d1
	move.l	d1,4(a2)
	move.l	d1,24(a2)
	LEL	d0
	move.l	d0,20(a2)
	LEL	d0
	neg.l	d0
	LEL	d0
	move.l	d0,8(a2)
	PUTL	PR_X(a1),16(a2)
	PUTL	PR_Y(a1),32(a2)
	PUTL	PR_Z(a1),48(a2)
	bra.s	.n
.hide	move.l	#$000038ff,48(a2)	; (z -200: out of sight)
.n	lea	PRSZ(a1),a1
	addq.l	#4,a0
	dbra	d7,.p
.x	rts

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
	move.l	E_Z(a1),d0		; (fell out of the world: below the phase's VOIDZ)
	cmp.l	ph_voidz,d0
	bge.s	.in
	move.w	#6,E_STATE(a1)
	bra	.hide
.in	; facing: toward the player while it hunts, else the way it moves; it turns smoothly
	move.w	E_STATE(a1),d0
	cmp.w	#4,d0
	bhs.s	.fk			; (reeling or dead: no turn)
	cmp.w	#2,d0
	blo.s	.fm
	cmp.b	#B_THIEF,ET_BEH(a2)	; (a thief running off: the way it runs)
	bne.s	.fp
	tst.w	E_MODE(a1)
	bne.s	.fm
.fp	move.l	px,d0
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
	cmp.w	#4,d0			; (alive, not reeling: the behaviours' own)
	bhs.s	.b9
	cmp.b	#B_LURK,ET_BEH(a2)	; a lurker hiding: hanging, curled
	bne.s	.b1
	tst.w	E_MODE(a1)
	bne	.pz
.b1	cmp.b	#B_POUNCE,ET_BEH(a2)
	bne.s	.b9
	move.w	E_MODE(a1),d2
	beq.s	.b9
	moveq	#P_STRIKE0+4,d1		; leaping
	cmp.w	#2,d2
	beq	.pz
	moveq	#CROUCHT,d1		; crouching: the wind up's frames
	sub.w	E_T2(a1),d1
	lsl.w	#2,d1
	ext.l	d1
	divu	#CROUCHT,d1
	cmp.w	#3,d1
	bls.s	.b2
	moveq	#3,d1
.b2	add.w	#P_STRIKE0,d1
	bra	.pz
.b9	moveq	#P_HURT,d1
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
	cmp.w	#COOLDOWN,d2
	bhi.s	.p5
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
.pz	move.w	ET_POSEW(a2),d0
	ror.w	#8,d0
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
.l0	btst	#0,ET_FLG(a2)		; (fireflies: their own light)
	beq.s	.l2
	moveq	#15,d1
.l2	cmp.w	E_LIGHT(a1),d1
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
	move.b	12(a0),d0		; (the treasure, the relic and totems bob)
	beq.s	.p0
	cmp.b	#3,d0
	bhi.s	.p0
	move.w	ticksum,d0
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
	move.b	12(a0),d0
	cmp.b	#1,d0
	beq	.treas
	cmp.b	#2,d0
	beq	.relic
	cmp.b	#3,d0
	bhs	.item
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
	bra	.hid
.treas	st	(a1)			; the treasure: "A JADE IDOL! 2 OF 3"
	addq.w	#1,idols
	moveq	#SFX_COIN,d0
	tst.w	ph_tsound
	beq.s	.ts
	moveq	#SFX_IDOL,d0
.ts	bsr	sfx
	movem.l	a0/a2,-(sp)
	lea	msgbuf,a2
	move.l	ph_smfound,a0
	bsr	sb_str
	move.w	idols,d0
	cmp.w	ph_quota,d0
	bgt.s	.ex
	lea	t_sp,a0
	bsr	sb_str
	moveq	#0,d0
	move.w	idols,d0
	bsr	sb_num
	lea	t_of,a0
	bsr	sb_str
	moveq	#0,d0
	move.w	ph_quota,d0
	bsr	sb_num
	bra.s	.ex1
.ex	lea	t_extra,a0
	bsr	sb_str
.ex1	clr.b	(a2)
	lea	msgbuf,a0
	bsr	say
	move.w	idols,d0		; the quota: the way out opens
	cmp.w	ph_quota,d0
	bne.s	.ex2
	tst.w	opened
	bne.s	.ex2
	move.w	#1,opened
	move.l	ph_smopen,a0
	bsr	say
	moveq	#SFX_OPEN,d0
	bsr	sfx
.ex2	movem.l	(sp)+,a0/a2
	bra	.hid
.relic	st	(a1)
	move.w	#1,relicnow
	addq.w	#1,relics
	moveq	#SFX_RELIC,d0
	bsr	sfx
	move.l	a0,-(sp)
	lea	m_relic,a0
	bsr	say
	move.l	(sp)+,a0
	bra.s	.hid
.item	cmp.b	#7,d0			; a shield: one only
	bne.s	.itm
	lea	inv,a2
	moveq	#NSLOT-1,d1
.ish	cmp.b	#7,(a2)+
	dbeq	d1,.ish
	bne.s	.itm
	bra	.n
.itm	lea	inv,a2			; a totem or a herb: into the pack's first empty place
	moveq	#NSLOT-1,d1
.it	tst.b	(a2)+
	dbeq	d1,.it
	beq.s	.it1
	move.l	a0,-(sp)		; (full: it stays)
	lea	m_full,a0
	bsr	say
	move.l	(sp)+,a0
	bra.s	.n
.it1	move.b	d0,-1(a2)
	st	(a1)
	move.l	a0,-(sp)
	lea	m_gettotem,a0
	cmp.b	#3,d0
	beq.s	.it2
	lea	m_getherb,a0
	cmp.b	#4,d0
	beq.s	.it2
	lea	m_getlamp,a0
	cmp.b	#5,d0
	beq.s	.it2
	lea	m_getshield,a0
	cmp.b	#7,d0
	beq.s	.it2
	lea	m_gettorch,a0
	move.w	#TORCHFUEL,torchfuel	; (a torch: fresh)
.it2	bsr	say
	moveq	#SFX_FRUIT,d0
	bsr	sfx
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
	tst.b	15(a0)			; set off by a plate: waiting (-1), or its delay
	beq.s	.tm
	tst.w	4(a1)
	bmi	.fly
	sub.w	d0,4(a1)
	bgt	.fly
	move.w	#-1,4(a1)
	clr.l	(a1)
	movem.l	d1-d2,-(sp)
	GETL	(a0),d1
	GETL	4(a0),d2
	moveq	#SFX_DART,d0
	bsr	sfxnear
	movem.l	(sp)+,d1-d2
	bra.s	.fly
.tm	sub.w	d0,4(a1)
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
	bmi	.hid
	move.w	dt,d0
	mulu	#DARTRATE,d0
	add.l	d0,d1
	cmp.l	ph_dartlen,d1
	bge	.gone
	move.l	d1,(a1)
	GETL	4(a0),d2		; where it is: the start, moved along its way by its flight
	GETL	(a0),d3
	move.b	14(a0),d0
	and.b	#3,d0
	beq.s	.w0
	cmp.b	#1,d0
	beq.s	.w1
	cmp.b	#2,d0
	beq.s	.w2
	sub.l	d1,d3
	bra.s	.w3
.w0	sub.l	d1,d2
	bra.s	.w3
.w1	add.l	d1,d2
	bra.s	.w3
.w2	add.l	d1,d3
.w3	GETL	8(a0),d4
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
	tst.b	14(a0)
	bpl.s	.a3
	move.w	#SPEARDMG,d0
	bsr	spearhurt
	bra.s	.gone
.a3	bsr	hurt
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
	tst.b	inter
	bne	itext
	tst.b	title
	bne	ttext
	move.w	#$aaa,d0		; the bar's second line: the message, or the help
	move.w	#8,d1
	move.w	#263,d2
	lea	helptext,a0
	tst.w	msgtime
	beq.s	.h
	tst.b	over
	bne.s	.h
	move.w	#$fe8,d0
	move.l	msgptr,a0
.h	bsr	print
	lea	msgbuf2,a2		; its first: "IDOLS 1/3", the lives, the relic
	move.l	ph_stname,a0
	bsr	sb_str
	lea	t_sp,a0
	bsr	sb_str
	moveq	#0,d0
	move.w	idols,d0
	bsr	sb_num
	move.b	#'/',(a2)+
	move.w	ph_quota,d0
	bsr	sb_num
	clr.b	(a2)
	move.w	#$dcb,d0
	move.w	idols,d1
	cmp.w	ph_quota,d1
	blt.s	.q
	move.w	#$8f8,d0
.q	move.w	#160,d1
	move.w	#247,d2
	lea	msgbuf2,a0
	bsr	print
	lea	msgbuf2,a2
	lea	t_lives2,a0
	bsr	sb_str
	moveq	#0,d0
	move.w	lives,d0
	bsr	sb_num
	clr.b	(a2)
	move.w	#$dcb,d0
	move.w	#262,d1
	move.w	#247,d2			; (print turns d1, d2 round)
	lea	msgbuf2,a0
	bsr	print
	tst.w	relicnow
	beq.s	.t1
	move.w	#$fc4,d0
	move.w	#308,d1
	move.w	#247,d2
	lea	t_relicbar,a0
	bsr	print
.t1	tst.b	over			; the end: big, in the middle of the view
	beq	.d
	move.b	#2,IO_GR_CHAR_SCALE
	move.w	#$fd6,d0
	move.l	msgptr,a0
	cmp.b	#1,over
	bne.s	.t2
	move.w	#$f44,d0
	tst.w	lives
	bne.s	.t2
	lea	m_over,a0
.t2	move.w	#96,d2
	moveq	#12,d3
	bsr	cprint
	move.b	#1,IO_GR_CHAR_SCALE
	moveq	#6,d3
	move.w	#$fff,d0
	move.w	#128,d2
	lea	m_againr,a0
	cmp.b	#1,over
	bne.s	.t3
	tst.w	lives
	bne.s	.t4
.t3	lea	m_againt,a0
.t4	bsr	cprint
	cmp.b	#2,over			; the journey's end: what it took
	bne.s	.d
	lea	msgbuf2,a2
	lea	t_treas+3,a0
	bsr	sb_str
	move.l	score,d0
	bsr	sb_num
	lea	t_relics,a0
	bsr	sb_str
	moveq	#0,d0
	move.w	relics,d0
	bsr	sb_num
	lea	t_time3,a0
	bsr	sb_str
	move.l	totticks,d0
	bsr	sb_time
	clr.b	(a2)
	move.w	#$fd6,d0
	move.w	#146,d2
	lea	msgbuf2,a0
	bsr	cprint
.d	rts

; between phases: the phase done (its treasure, the relic, the time), then the next one
itext:
	move.b	#2,IO_GR_CHAR_SCALE
	moveq	#12,d3
	move.w	#$7d5,d0
	move.w	#36,d2
	lea	lastname,a0
	bsr	cprint
	move.b	#1,IO_GR_CHAR_SCALE
	moveq	#6,d3
	move.w	#$dcb,d0
	move.w	#62,d2
	lea	t_complete,a0
	bsr	cprint
	lea	msgbuf2,a2		; "COINS 6 OF 7 (5 NEEDED)"
	lea	lasttname,a0
	bsr	sb_str
	lea	t_sp,a0
	bsr	sb_str
	moveq	#0,d0
	move.w	lastfound,d0
	bsr	sb_num
	lea	t_of,a0
	bsr	sb_str
	move.w	lastntreas,d0
	bsr	sb_num
	lea	t_needed,a0
	bsr	sb_str
	move.w	lastquota,d0
	bsr	sb_num
	lea	t_needed2,a0
	bsr	sb_str
	clr.b	(a2)
	move.w	#$fff,d0
	move.w	#86,d2
	lea	msgbuf2,a0
	bsr	cprint
	lea	t_relicn,a0
	tst.w	lastrelic
	beq.s	.r
	lea	t_relicy,a0
.r	move.w	#100,d2
	bsr	cprint
	lea	msgbuf2,a2		; "TIME 3:12   TREASURE 1200   LIVES 4"
	lea	t_time,a0
	bsr	sb_str
	move.l	lastphticks,d0
	bsr	sb_time
	lea	t_treas,a0
	bsr	sb_str
	move.l	score,d0
	bsr	sb_num
	lea	t_lives,a0
	bsr	sb_str
	moveq	#0,d0
	move.w	lives,d0
	bsr	sb_num
	clr.b	(a2)
	move.w	#$fff,d0
	move.w	#114,d2
	lea	msgbuf2,a0
	bsr	cprint
	cmp.b	#4,inter
	beq.s	.no
	move.w	#$aaa,d0
	move.w	#150,d2
	lea	t_next,a0
	bsr	cprint
	cmp.b	#3,inter
	beq.s	.nx
	move.w	#$fe8,d0		; (1, 2: loading it)
	move.w	#172,d2
	lea	t_loading,a0
	bra	cprint
.nx	move.b	#2,IO_GR_CHAR_SCALE
	moveq	#12,d3
	move.w	#$7d5,d0
	move.w	#166,d2
	move.l	ph_sname,a0
	bsr	cprint
	move.b	#1,IO_GR_CHAR_SCALE
	moveq	#6,d3
	move.w	#$dcb,d0
	move.w	#194,d2
	move.l	ph_sdesc,a0
	bsr	cprint
	move.w	#$fe8,d0
	move.w	#222,d2
	lea	t_goon,a0
	bra	cprint
.no	move.w	#$f44,d0		; (4: it isn't on the volume)
	move.w	#166,d2
	lea	t_noload,a0
	bsr	cprint
	move.w	#$fff,d0
	move.w	#190,d2
	lea	m_againt,a0
	bra	cprint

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
	move.w	#80,d2
	lea	t_tag,a0
	bsr	cprint
	move.w	#$999,d0		; (the trademark and the copyright)
	move.w	#92,d2
	lea	t_tm,a0
	bsr	cprint
	move.w	#101,d2
	lea	t_copy,a0
	bsr	cprint
	move.w	#$fff,d0
	move.w	#116,d2
	lea	t_mouse0,a0
	btst	#7,IO_MOUSE_REL
	beq.s	.m0
	lea	t_mouse1,a0
.m0	bsr	cprint
	move.w	#128,d2
	lea	t_snd1,a0
	tst.w	snd_mode
	beq.s	.s0
	lea	t_snd0,a0
.s0	bsr	cprint
	move.w	#$fe8,d0
	move.w	#150,d2
	lea	t_begin,a0
	bsr	cprint
	tst.b	hassave			; "C  CONTINUE: THE ZIGGURAT"
	beq.s	.c
	lea	msgbuf2,a2
	lea	t_cont,a0
	bsr	sb_str
	lea	snapbuf+sv_name-sv_begin,a0
	bsr	sb_str
	move.b	#' ',(a2)+
	clr.b	(a2)
	move.w	#164,d2
	lea	msgbuf2,a0
	bsr	cprint
.c	move.w	#$aaa,d0
	move.w	#180,d2
	lea	t_select,a0
	bsr	cprint
	move.w	#192,d2
	lea	t_phases,a0
	bsr	cprint
	move.w	#202,d2
	lea	t_phases2,a0
	bsr	cprint
	move.w	#214,d2
	lea	t_quit,a0
	bsr	cprint
	tst.w	msgtime			; (a message: the phase isn't there)
	beq.s	.x
	move.w	#$f44,d0
	move.w	#228,d2
	move.l	msgptr,a0
	bra	cprint
.x	rts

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

; ---- building strings: a2 is where the next character goes ----

; the zero ended string at a0 (a2 moves on)
sb_str:
	move.l	a0,-(sp)
.c	move.b	(a0)+,(a2)
	beq.s	.x
	addq.l	#1,a2
	bra.s	.c
.x	move.l	(sp)+,a0
	rts

; d0.l in decimal (a2 moves on; d0 kept)
sb_num:
	movem.l	d0-d3,-(sp)
	moveq	#0,d3			; (the digits, on the stack)
.d	bsr	div10
	move.w	d1,-(sp)
	addq.w	#1,d3
	tst.l	d0
	bne.s	.d
.p	move.w	(sp)+,d1
	add.b	#'0',d1
	move.b	d1,(a2)+
	subq.w	#1,d3
	bne.s	.p
	movem.l	(sp)+,d0-d3
	rts

; d0.l ticks (60 a second) as M:SS, or H:MM:SS (a2 moves on)
sb_time:
	movem.l	d0-d2,-(sp)
	divu	#60,d0			; (seconds: up to 18 hours)
	and.l	#$ffff,d0
	divu	#60,d0
	move.l	d0,d2			; d2: seconds (high), minutes (low)
	and.l	#$ffff,d0
	cmp.w	#60,d0
	blo.s	.m
	divu	#60,d0			; hours, then the minutes as 2 digits
	move.l	d0,d1
	and.l	#$ffff,d0
	bsr	sb_num
	move.b	#':',(a2)+
	swap	d1
	moveq	#0,d0
	move.w	d1,d0
	bsr	sb_2
	bra.s	.s
.m	bsr	sb_num
.s	move.b	#':',(a2)+
	swap	d2
	moveq	#0,d0
	move.w	d2,d0
	bsr	sb_2
	movem.l	(sp)+,d0-d2
	rts

; d0 (0-99) as two digits
sb_2:
	cmp.w	#10,d0
	bhs	sb_num
	move.b	#'0',(a2)+
	bra	sb_num

; d0.l /= 10, d1.w = the remainder
div10:
	moveq	#0,d1
	swap	d0
	move.w	d0,d1
	divu	#10,d1
	move.w	d1,d0
	swap	d0
	move.w	d0,d1
	divu	#10,d1
	move.w	d1,d0
	swap	d1
	rts

helptext:	dc.b	"WASD MOVE  SPACE JUMP  F/CTRL/CLICK SWING  1-8 USE  M MOUSE  T SOUND  Q TITLE",0
m_gate:		dc.b	"A GATE SINKS INTO THE STONE",0
m_vine:		dc.b	"YOU CUT THROUGH THE VINES",0
m_fruit:	dc.b	"SWEET FRUIT RESTORES YOU",0
m_wake:		dc.b	"STONE STIRS SOMEWHERE ABOVE...",0
m_dead:		dc.b	"YOU HAVE FALLEN",0
m_over:		dc.b	"THE JUNGLE CLAIMS YOU",0
m_won:		dc.b	"THE CROWN OF VINES IS YOURS",0
m_againr:	dc.b	"SPACE TO RISE AGAIN",0
m_againt:	dc.b	"SPACE FOR THE TITLE",0
m_rise:		dc.b	"YOU RISE AGAIN AT THE LAST WAYSTONE",0
m_cont:		dc.b	"YOUR JOURNEY GOES ON",0
m_saved:	dc.b	"THE WAYSTONE KEEPS YOUR JOURNEY",0
m_relic:	dc.b	"THE RELIC OF THIS PLACE IS YOURS!",0
m_full:		dc.b	"YOUR PACK IS FULL",0
m_gettotem:	dc.b	"A TOTEM OF UNDYING: IT WILL SAVE YOU ONCE",0
m_getherb:	dc.b	"A HEALING HERB: PRESS ITS NUMBER TO USE IT",0
m_useherb:	dc.b	"THE HERB HEALS YOU",0
m_nothurt:	dc.b	"YOU ARE NOT HURT",0
m_totemuse:	dc.b	"THE TOTEM WILL SAVE YOU WHEN YOU FALL",0
m_getshield:	dc.b	"A SHIELD! SPEARS WILL HURT YOU LESS",0
m_shielduse:	dc.b	"YOUR SHIELD TURNS SPEARS ASIDE BY ITSELF",0
m_getlamp:	dc.b	"A LANTERN! IN THE DARK, PRESS ITS NUMBER TO LIGHT IT",0
m_cold:		dc.b	"THE WATER IS ICY COLD. GET OUT!",0
m_lamplit:	dc.b	"THE LANTERN IS LIT",0
m_torchlit:	dc.b	"THE TORCH BLAZES UP. IT WILL NOT BURN FOR EVER",0
m_lampout:	dc.b	"YOU PUT THE LIGHT OUT",0
m_torchout:	dc.b	"THE TORCH HAS BURNED OUT",0
m_gettorch:	dc.b	"A TORCH! BRIGHTER THAN THE LANTERN, IF NOT FOR AS LONG",0
m_totem:	dc.b	"THE TOTEM CRUMBLES. YOU LIVE ON!",0
m_noph:		dc.b	"THAT PHASE ISN'T ON THE VOLUME",0
m_askq:		dc.b	"QUIT VINECROWN? Y QUITS, ANY OTHER KEY GOES ON",0
m_askt:		dc.b	"BACK TO THE TITLE? Y GOES, ANY OTHER KEY STAYS",0
m_pit:		dc.b	"YOU FALL INTO THE DARK",0
m_swept:	dc.b	"THE RIVER SWEEPS YOU DOWNSTREAM",0
m_steal:	dc.b	"A THIEF! IT RUNS OFF WITH YOUR TREASURE",0
m_gotback:	dc.b	"YOU GET YOUR TREASURE BACK",0
m_leech:	dc.b	"A LEECH! STRIKE IT TO GET IT OFF",0
m_harmless:	dc.b	"IT MEANS YOU NO HARM",0
m_mud:		dc.b	"SINKING MUD! GET OUT OF IT",0
t_sp:		dc.b	" ",0
t_of:		dc.b	" OF ",0
t_extra:	dc.b	" (EXTRA)",0
t_sealed:	dc.b	"SEALED: IT WANTS ",0
t_lives2:	dc.b	"LIVES ",0
t_relicbar:	dc.b	"RELIC",0
t_complete:	dc.b	"PHASE COMPLETE",0
t_needed:	dc.b	" (",0
t_needed2:	dc.b	" NEEDED)",0
t_relicy:	dc.b	"THE RELIC: FOUND",0
t_relicn:	dc.b	"THE RELIC: NOT FOUND",0
t_time:		dc.b	"TIME ",0
t_time3:	dc.b	"   TIME ",0
t_treas:	dc.b	"   TREASURE ",0
t_relics:	dc.b	"   RELICS ",0
t_lives:	dc.b	"   LIVES ",0
t_next:		dc.b	"NEXT",0
t_loading:	dc.b	"LOADING...",0
t_goon:		dc.b	"SPACE TO GO ON",0
t_noload:	dc.b	"THE NEXT PHASE ISN'T ON THE VOLUME",0
t_cont:		dc.b	" C  CONTINUE: ",0
t_select:	dc.b	" 0-7  START AT A PHASE ",0
t_tm:		dc.b	" VINECROWN IS A REGISTERED TRADEMARK OF GOOD NEIGHBORS LLC ",0
t_copy:		dc.b	" COPYRIGHT (C) 2026 GOOD NEIGHBORS LLC. ALL RIGHTS RESERVED ",0
t_phases:	dc.b	"1 VILLAGE  2 JUNGLE  3 GORGE  4 CAVES  5 SWAMP",0
t_phases2:	dc.b	"6 LOST CITY  7 ZIGGURAT  0 PROVING GROUND",0
t_name:		dc.b	"VINECROWN",0
t_tag:		dc.b	" THROUGH THE JUNGLE TO THE OVERGROWN ZIGGURAT. ONE MACHETE. ",0
t_mouse0:	dc.b	" M  MOUSE LOOK: OFF (THE MOUSE IS FREE) ",0
t_mouse1:	dc.b	" M  MOUSE LOOK: ON  ",0
t_snd0:		dc.b	" T  SOUND: OFF      ",0
t_snd1:		dc.b	" T  SOUND: ON       ",0
t_begin:	dc.b	" SPACE, F OR A CLICK: A NEW JOURNEY ",0
t_quit:		dc.b	" Q TO QUIT ",0
	even

f_common:	dc.b	14,"/VC/VINECOMMON"
f_sound:	dc.b	11,"/VC/VINESND"
f_phase:	dc.b	10,"/VC/PHASE7"		; (the digit: loadphase's)
f_save:		dc.b	10,"/VC/SAVE68"
t_cant:		dc.b	13,"VINECROWN: CAN'T LOAD ",0
t_loadcon:	dc.b	13,"VINECROWN: LOADING, PLEASE WAIT ",0
t_load2:	dc.b	"LOADING",0
t_err:		dc.b	" (ERROR $",0
t_err2:		dc.b	")",13,0
	even
; the MLI's parameter tables (little endian, 24 bit pointers: filled in as they are used)
mli_open:	dc.b	3,0,0,0,0,0,0,0		; OPEN: path, I/O buffer, ref_num
mli_read:	dc.b	4,0,0,0,0,0,$80,0,0	; READ: ref_num, buffer, request ($8000), got
mli_close:	dc.b	1,0			; CLOSE: ref_num
mli_create:	dc.b	7,0,0,0,$c3,$06,0,0,$01,0,0,0,0	; CREATE: path, access, BIN, a file
mli_sv:		dc.b	4,0,0,0,0,0,0,0,0	; READ/WRITE the save: ref_num, snapbuf, its size
	even
; the pack's kinds' pictures: empty, (1, 2: not kept), a totem, a herb, the lantern, a torch, a shield
itemtex:	dc.w	T_SLOT,T_SLOT,T_SLOT,T_TOTEM,T_HERB,T_LANTERN,T_TORCH,T_SHIELD
; the torch's flicker: its light less flickamt (and its reach, /32 a unit), drawn afresh
; when flicktime (the ticks / 4) moves on
flicktime:	dc.w	0
flickamt:	dc.b	0
lampon:		dc.b	0		; the light carried: 0 none, 5 the lantern, 6 the torch
	even

; each enemy type's sounds: noticing the player, striking, hit, dying
esounds:	dc.b	SFX_HISS,SFX_LASH,SFX_HIT,SFX_VIPERDIE
		dc.b	SFX_RUSTLE,SFX_LASH,SFX_HIT,SFX_CREEPDIE
		dc.b	SFX_GROAN,SFX_SLAM,SFX_CLANG,SFX_CRUMBLE
		dc.b	SFX_GROWL,SFX_ROAR,SFX_HIT,SFX_YOWL		; jaguar
		dc.b	SFX_SQUEAK,SFX_BITE,SFX_HIT,SFX_BATDIE		; bat
		dc.b	SFX_SKITTER,SFX_BITE,SFX_HIT,SFX_CHITTER	; cave spider
		dc.b	SFX_CHATTER,SFX_CHATTER,SFX_HIT,SFX_SHRIEK	; macaque
		dc.b	SFX_WARCRY,SFX_THROW,SFX_HIT,SFX_GUARDDIE	; masked guardian
		dc.b	SFX_SLURP,SFX_SLURP,SFX_HIT,SFX_SQUELCH		; leech
		dc.b	SFX_SNORT,SFX_SNORT,SFX_HIT,SFX_SNORT		; deer
		dc.b	SFX_SQUAWK,SFX_FLUTTER,SFX_HIT,SFX_SQUAWK	; parrot (1: landing)
		dc.b	SFX_BLUB,SFX_BLUB,SFX_HIT,SFX_BLUB		; fish
		dc.b	SFX_BLUB,SFX_BLUB,SFX_HIT,SFX_BLUB		; fireflies (silent)
		dc.b	SFX_MOO,SFX_MOO,SFX_HIT,SFX_MOO			; water buffalo
		dc.b	SFX_CLUCK,SFX_CLUCK,SFX_HIT,SFX_CLUCK		; chicken
		dc.b	SFX_CROAK,SFX_CROAK,SFX_HIT,SFX_CROAK		; frog
		dc.b	SFX_BLUB,SFX_BLUB,SFX_HIT,SFX_BLUB		; carp
		dc.b	SFX_FLUTTER,SFX_FLUTTER,SFX_HIT,SFX_FLUTTER	; butterflies
		dc.b	SFX_PEACOCK,SFX_PEACOCK,SFX_HIT,SFX_PEACOCK	; peacock
		dc.b	SFX_BUZZ,SFX_BUZZ,SFX_HIT,SFX_BUZZ	; hornets
		dc.b	SFX_EAGLECRY,SFX_EAGLECRY,SFX_HIT,SFX_EAGLECRY	; eagle
		dc.b	SFX_EGRETCROAK,SFX_EGRETCROAK,SFX_HIT,SFX_EGRETCROAK	; egret
		dc.b	SFX_FLUTTER,SFX_FLUTTER,SFX_HIT,SFX_FLUTTER	; glowing moths
		dc.b	SFX_BLUB,SFX_BLUB,SFX_HIT,SFX_BLUB		; cave fish
		dc.b	SFX_HISS,SFX_SNAP,SFX_HIT,SFX_GROAN		; crocodile
		dc.b	SFX_FLUTTER,SFX_FLUTTER,SFX_HIT,SFX_FLUTTER	; dragonflies
		dc.b	SFX_CHATTER,SFX_CHATTER,SFX_HIT,SFX_CHATTER	; monkeys
		dc.b	SFX_SQUEAK,SFX_SQUEAK,SFX_HIT,SFX_SQUEAK	; dusk bats
		dc.b	SFX_WARCRY,SFX_THROW,SFX_HIT,SFX_GUARDDIE	; natives

	include	"../audio/snddrv68.i"
	include	"vinesnd.i"
	even

; ---- the game's state ---------------------------------------------------------------------------

; the journey's state: what a waystone saves (snapbuf, the save file), all together
sv_begin:
sv_magic:	ds.l	1		; SVMAGIC
sv_size:	ds.w	1		; SVSIZE
phasenum:	ds.w	1		; the phase it is in
px:		ds.l	1		; the player's box: its middle (16.16)
py:		ds.l	1
pz:		ds.l	1
score:		ds.l	1		; the treasure score
phticks:	ds.l	1		; the time in this phase, and in all (ticks)
totticks:	ds.l	1
yaw:		ds.w	1
health:		ds.w	1
idols:		ds.w	1		; the phase's treasure found (idols, coins ...)
lives:		ds.w	1
relics:		ds.w	1		; relics found on the journey
relicnow:	ds.w	1		; this phase's relic found
savemask:	ds.w	1		; the waystones reached (bits)
cursave:	ds.w	1		; the last one reached (-1: none since the phase began)
opened:		ds.w	1		; the way out has opened
inv:		ds.b	NSLOT		; the pack: 0 empty, 3 a totem, 4 a herb, 5 the lantern, 6 a torch, 7 a shield
sv_name:	ds.b	64		; the phase's name
taken:		ds.b	MAXPICK
	even
mvram:		ds.b	MSZ*MAXMOV
enram:		ds.b	ESZ*MAXEN
dartram:	ds.b	6*MAXDART	; per dart: its flight so far (-1 none), the timer
	even
hzram:		ds.w	2*MAXHAZ	; per hazard: its state, its timer
hzage:		ds.w	MAXHAZ		; per fire: how long it has burned (ticks)
projram:	ds.b	PRSZ*MAXPROJ	; the thrown spears
	even
torchfuel:	ds.w	1		; the torch's time left (ticks)
sv_end:
SVSIZE		equ	sv_end-sv_begin
snapbuf:	ds.b	SVSIZE		; the last save
lastname:	ds.b	64		; the phase just done, for the intermission
lasttname:	ds.b	64
msgbuf:		ds.b	96		; messages built (sb_)
msgbuf2:	ds.b	96		; and the status bar's and screens' lines
lastphticks:	ds.l	1
safex:		ds.l	1		; the last safe place (a fall into a pit comes back here)
safey:		ds.l	1
safez:		ds.l	1
pushx:		ds.l	1		; a blow's push, a tick (pusht ticks)
pushy:		ds.l	1
driftx:		ds.l	1		; a current's, this frame
drifty:		ds.l	1
sink:		ds.l	1		; how far sunk in mud
mtx:		ds.l	1		; a mover's matrix: where it goes, its numbers (rotmat)
mty:		ds.l	1
mtz:		ds.l	1
mat:		ds.l	12
pusht:		ds.w	1
safetime:	ds.w	1
hztime:		ds.w	1		; till a hazard can hurt again
mudtime:	ds.w	1
platest:	ds.b	MAXPLATE	; each plate stood on last frame
inmud:		ds.b	1
inwade:		ds.b	1		; wading in the shallows
onslip:		ds.b	1		; standing on something slippery
	even
slipx:		ds.l	1		; the slide on it (a frame's step)
slipy:		ds.l	1
jagx:		ds.l	1		; a jaguar hunting: where it is (the perchers fly off from it)
jagy:		ds.l	1
jagt:		ds.w	1		; (while this counts down)
	even
ebeh:		ds.w	1		; think: the enemy's behaviour
ftx:		ds.l	1		; flyto: where to
fty:		ds.l	1
ftz:		ds.l	1
	even
glowz:		ds.l	1		; the way out's light's z
lastfound:	ds.w	1
lastntreas:	ds.w	1
lastquota:	ds.w	1
lastrelic:	ds.w	1
firstph:	ds.w	1		; the journey's first phase on the volume
loaded:		ds.w	1		; the phase in memory
numkey:		ds.w	1		; 1-9, 10 (0): the number key just pressed
prevnum:	ds.w	1
hassave:	ds.b	1		; snapbuf holds a save
inter:		ds.b	1		; between phases (interframe)
keyc:		ds.b	1
prevc:		ds.b	1
vz:		ds.l	1		; its speed up, a tick
lastvz:		ds.l	1
deadeye:	ds.l	1		; how far the eyes have sunk (fallen)
msgptr:		ds.l	1
pitch:		ds.w	1
roll:		ds.w	1
riding:		ds.w	1		; the mover stood on (-1 none)
flash:		ds.w	1		; the red tint's strength
swing:		ds.w	1		; ticks left of the machete's swing
standdown:	ds.w	1		; ticks left of its stand-down
sdf:		ds.w	1		; drawmachete: how far down (0-12)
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
vidup:		ds.b	1		; the game's screen is up (loading says so there)
	even
loadt0:		ds.w	1		; when the load began (ticks)
loadn:		ds.w	1		; READs since it began saying so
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
askq:		ds.b	1		; Q pressed: asking whether to quit
askch:		ds.b	1		; the key that answered (lower case)
ground:		ds.b	1
wet:		ds.b	1
surf:		ds.b	1		; the ground's surface byte
over:		ds.b	1		; 0 playing, 1 fallen, 2 won
	even
; the phase's header, as the program uses it (big endian; the same order as the header's
; fields from PH_WORLD on: 19 addresses, 8 words, 27 longs, 7 words)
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
ph_sname:	ds.l	1		; (version 2) its words: its name, a line about it, the treasure's
ph_sdesc:	ds.l	1		; name, the message at the start, on finding one, at the quota
ph_stname:	ds.l	1
ph_smstart:	ds.l	1
ph_smfound:	ds.l	1
ph_smopen:	ds.l	1
ph_saves:	ds.l	1		; the waystones' table
ph_sprsave:	ds.l	1		; their sprites
ph_sprexit:	ds.l	1		; the way out's light's sprite
ph_exitx0:	ds.l	1		; the way out: x0, x1, y0, y1, the lowest z
ph_exitx1:	ds.l	1
ph_exity0:	ds.l	1
ph_exity1:	ds.l	1
ph_exitz:	ds.l	1
ph_quota:	ds.w	1		; the treasure needed
ph_ntreas:	ds.w	1		; the treasure there is
ph_next:	ds.w	1		; the next phase (0: the journey ends)
ph_tvalue:	ds.w	1		; the score: a treasure beyond the quota, the relic
ph_rvalue:	ds.w	1
ph_nsave:	ds.w	1		; how many waystones
ph_tsound:	ds.w	1		; the treasure's sound: 0 a coin's, 1 an idol's
ph_hazards:	ds.l	1		; (version 3) the hazards' table
ph_ptab:	ds.l	1		; the particles' table
ph_plates:	ds.l	1		; the plates'
ph_voidz:	ds.l	1		; below this: fallen into a pit
ph_nhaz:	ds.w	1
ph_npart:	ds.w	1
ph_nplate:	ds.w	1
ph_proj:	ds.l	1		; (version 4) the thrown spears' MATRIX commands
ph_nproj:	ds.w	1
ph_sprsock:	ds.l	1		; (version 5) the sockets' sprites (lit as the treasure is found)
ph_nsock:	ds.w	1
iobuf:		ds.b	1024		; the MLI's buffer for an open file
vzhdr:		ds.b	16		; a file's first bytes: a packed file's header
vzdma:		ds.b	16		; the DMA's parameter block (unpacking)
