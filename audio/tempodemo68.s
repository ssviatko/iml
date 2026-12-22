; tempodemo68.s - the tempo lock demo (docs/audio.md) for the 68000. tempodemo816.a is the
; same for the 65816, routine for routine.
;
; Load it at $20000 and run it in fconsole: ./bload -a 20000h audio/tempodemo68.bin, then
; G 20000. Its sounds and its song (tempogen.py's temposnd.bin, temposnd.i) are part of the
; file, the sounds at $30000.
;
; It plays a song to the tempo lock: a beat on sounds 0-3 (kick, snare, hi hat, toms), the
; melody on sound 4 and the bass on sound 5, each on its own voice. The tempo lock's
; interrupt comes at each pulse; its handler (in the system ROM's IRQ chain) plays the
; song's step on each 16th (every PPQ / 4 pulses: 0, 6, 12, 18 at 24 a quarter) and
; releases a held note when its gate, counted in pulses, runs out.
;
; Video mode 6, with the mouse:
;
;   PLAY, STOP     IO_TEMPO_STARTSTOP (STOP also stops every voice); RESET IO_TEMPO_RESET
;   TEMPO          -10 -1 +1 +10: IO_TEMPO_BPM, 32-287 beats a minute
;   SWING          - +: IO_TEMPO_SWING, 50-75%
;   PPQ            12 or 24 pulses a quarter (IO_TEMPO_PPQ)
;   GO TO          a measure and a quarter, then GO: written to IO_TEMPO_MEASURE and
;                  IO_TEMPO_QUARTER (pulse 0); the next pulse plays from there
;   the grid       the measure playing (the song is 8 measures long, over and over): a
;                  row a track, a column a 16th, the lead's and the bass's notes named;
;                  the mark above it follows the steps. Click a track's name to mute it
;
; The position the tempo lock shows (IO_TEMPO_MEASURE, QUARTER, PULSE) is along the top.
; Keys: space PLAY/STOP, R RESET, - = the tempo down and up, [ ] the swing, P the PPQ, G
; GO, 1-6 mute the tracks, Q quits.

SYSVEC		equ	$1030		; the system ROM's calls (docs/mouse.md)
IRQ_ADD		equ	1
IRQ_REMOVE	equ	2
MOUSE_ON	equ	16
MOUSE_OFF	equ	17
MOUSE_SHOW	equ	18
MOUSE_SHAPE	equ	20
MOUSE_CALLBACK	equ	24

IO_KEYQ_SIZE	equ	$dffc00
IO_KEYQ_WAITING	equ	$dffc01
IO_KEYQ_DEQUEUE	equ	$dffc02
IO_KEYQ_CLEAR	equ	$dffc03
IO_CON_CLS	equ	$dffc10
IO_CON_CHAROUT	equ	$dffc12
IO_CON_CURSORH	equ	$dffc14
IO_CON_CURSORV	equ	$dffc15
IO_VIDMODE	equ	$dffc20
IO_TICKS	equ	$dffc24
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

IO_SND_REG	equ	$dffd02		; the sound (docs/audio.md)
IO_SND_REG_WRITE equ	$dffd01
IO_SND_REG_SELECT equ	$dffd06
IO_SND_TRIGGER	equ	$dffd07
IO_SND_RELEASE	equ	$dffd08
IO_SND_AVAILABLE equ	$dffd10
IO_SND_ON	equ	$dffd11
IO_SND_ALLNOTESOFF equ	$dffd12
IO_SND_MUTE	equ	$dffd20
IO_SND_MIX	equ	$dffd28

IO_TEMPO_ENABLE	equ	$dffd40		; the tempo lock
IO_TEMPO_RESET	equ	$dffd41
IO_TEMPO_STARTSTOP equ	$dffd42
IO_TEMPO_PULSE_STROBE equ $dffd43
IO_TEMPO_MEASURE equ	$dffd44
IO_TEMPO_QUARTER equ	$dffd46
IO_TEMPO_PULSE	equ	$dffd47
IO_TEMPO_BPM	equ	$dffd48
IO_TEMPO_PPQ	equ	$dffd49
IO_TEMPO_SWING	equ	$dffd4a
IO_TEMPO_QPM	equ	$dffd4b

RINGN		equ	64		; the mouse's event ring: 64 events of 8 bytes

; the screen
TOPH		equ	40
ROW1		equ	46		; the transport and the position
ROW2		equ	72		; the tempo, the swing, the PPQ
ROW3		equ	98		; go to
BTNH		equ	18
MARKY		equ	130		; the step mark
GRIDY		equ	138		; the grid's first row
GRIDH		equ	18		; a row
GRIDX		equ	64		; its first column
CELLW		equ	26		; a column
X_POS		equ	236		; the position
X_TEMPO		equ	130		; the values
X_SWING		equ	320
X_GOM		equ	124
X_GOQ		equ	266

; the controls
B_PLAY		equ	0
B_STOP		equ	1
B_RESET		equ	2
B_TM10		equ	3
B_TM1		equ	4
B_TP1		equ	5
B_TP10		equ	6
B_SWM		equ	7
B_SWP		equ	8
B_PPQ		equ	9
B_MM		equ	10
B_MP		equ	11
B_QM		equ	12
B_QP		equ	13
B_GO		equ	14
B_TOGGLE	equ	15		; (space: PLAY or STOP)
B_MUTE		equ	20		; 20-25: the tracks' names

C_TOP		equ	$124		; colors
C_LINE		equ	$48c
C_PAPER		equ	$001
C_TITLE		equ	$fd0
C_TEXT		equ	$fff
C_INFO		equ	$8cf
C_HELP		equ	$999
C_BTN		equ	$346
C_PLAYING	equ	$2a4
C_EMPTY		equ	$112
C_BEAT		equ	$223
C_MUTED		equ	$555
C_MARK		equ	$fd0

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
	move.w	sr,oldsr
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
	move.w	#120,bpm
	move.b	#50,swing
	move.b	#24,ppq
	clr.w	gomeas
	clr.b	goquar
	clr.b	mute
	clr.b	playing
	move.w	#-1,curstep
	move.w	#-1,shownstep
	move.w	#-1,shownmeas
	move.l	#-1,shownpos
	lea	gates,a0
	moveq	#NTRACKS-1,d0
.gc:	clr.w	(a0)+
	dbra	d0,.gc
	; the sound: on, the mix / 4, each track's voice set up
	move.b	#$80,IO_SND_ON
	move.b	#2,IO_SND_MIX
	clr.b	IO_SND_MUTE
	bsr	voices
	; the tempo lock, with interrupts held off: enabled, stopped at 0:0:0 (the strobe the
	; enable sets taken, so the first PLAY plays 0:0:0)
	or.w	#$0700,sr
	bsr	settempo
	move.b	#24,IO_TEMPO_PPQ
	move.b	#50,IO_TEMPO_SWING
	move.b	#4,IO_TEMPO_QPM
	move.b	#$80,IO_TEMPO_ENABLE
	clr.b	IO_TEMPO_STARTSTOP
	clr.b	IO_TEMPO_PULSE_STROBE
	move.b	d0,IO_TEMPO_RESET
	moveq	#IRQ_ADD,d0
	lea	tempoirq(pc),a0
	jsr	SYSVEC
	move.w	oldsr,sr
	bsr	drawscreen
	moveq	#MOUSE_CALLBACK,d0
	lea	callback(pc),a0
	jsr	SYSVEC
	moveq	#MOUSE_ON,d0
	jsr	SYSVEC
.loop:
	bsr	getevent
	bcs.s	.tick
	bsr	event
	bra.s	.loop
.tick:
	move.b	IO_TICKS,d0		; 60 times a second: the position, the grid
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
	lea	keys(pc),a0		; a key: the control it stands for
.k:	move.b	(a0)+,d1
	beq.s	.k2
	move.b	(a0)+,d2
	cmp.b	d1,d0
	bne.s	.k
	moveq	#0,d0
	move.b	d2,d0
	bsr	control
	bra.s	.loop
.k2:	sub.b	#'1',d0			; 1-6: mute
	cmp.b	#NTRACKS,d0
	bhs.s	.loop
	and.w	#$ff,d0
	add.w	#B_MUTE,d0
	bsr	control
	bra.s	.loop
.quit:
	clr.b	IO_TEMPO_ENABLE		; (no more pulses)
	moveq	#IRQ_REMOVE,d0
	lea	tempoirq(pc),a0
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
	move.b	oldmode,IO_VIDMODE
	move.b	#' ',IO_CON_CHAROUT
	move.b	d0,IO_CON_CLS
	clr.b	IO_CON_CURSORH
	clr.b	IO_CON_CURSORV
	move.b	d0,IO_KEYQ_CLEAR
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; every track's voice: its sound (registers 0-3), its volume, pan and filter
voices:
	movem.l	d0-d2/a0,-(sp)
	lea	trktab,a0
	moveq	#0,d0
.v:	moveq	#0,d1
.r:	move.l	(a0)+,d2
	bsr	setreg
	addq.w	#1,d1
	cmp.w	#4,d1
	blo.s	.r
	moveq	#0,d2
	move.w	(a0)+,d2		; the pan
	moveq	#6,d1
	bsr	setreg
	move.w	(a0)+,d2		; the filter
	moveq	#7,d1
	bsr	setreg
	move.w	(a0)+,d2		; the volume, 0-255 to 0-FFFF
	mulu	#257,d2
	moveq	#5,d1
	bsr	setreg
	addq.l	#2,a0
	addq.w	#1,d0
	cmp.w	#NTRACKS,d0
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

; the tempo to IO_TEMPO_BPM (32 less)
settempo:
	move.w	bpm,d0
	sub.w	#32,d0
	move.b	d0,IO_TEMPO_BPM
	rts

; ---- interrupt time ---------------------------------------------------------------------

; the tempo lock's handler, in the system ROM's IRQ chain. Its interrupt: a pulse
; (IO_TEMPO_PULSE_STROBE). It takes it, counts down the held notes' gates (a release when
; one runs out), and on each 16th plays the song's step there: for each track with a note,
; its rate and volume, a trigger, and its gate (in pulses at 24 a quarter: halved at 12).
; Carry clear: it was ours; carry set: it wasn't
tempoirq:
	tst.b	IO_TEMPO_PULSE_STROBE
	bpl	.no
	clr.b	IO_TEMPO_PULSE_STROBE
	lea	gates,a1		; the gates
	moveq	#0,d0
.g:	move.w	(a1),d1
	beq.s	.gn
	subq.w	#1,d1
	move.w	d1,(a1)
	bne.s	.gn
	move.b	d0,IO_SND_RELEASE
.gn:	addq.l	#2,a1
	addq.w	#1,d0
	cmp.w	#NTRACKS,d0
	blo.s	.g
	moveq	#0,d1			; a 16th? the pulse a whole number of PPQ / 4
	move.b	IO_TEMPO_PPQ,d1
	lsr.w	#2,d1
	moveq	#0,d0
	move.b	IO_TEMPO_PULSE,d0
	divu	d1,d0			; (the 16th in the quarter; the remainder above)
	move.l	d0,d2
	swap	d2
	tst.w	d2
	bne	.done
	moveq	#0,d2
	move.b	IO_TEMPO_QUARTER,d2
	cmp.w	#4,d2
	bhs	.done
	lsl.w	#2,d2
	add.w	d0,d2			; the step in the measure
	moveq	#0,d3
	move.b	IO_TEMPO_MEASURE,d3
	and.w	#NMEAS-1,d3
	lsl.w	#4,d3
	add.w	d3,d2			; the step in the song
	move.w	d2,curstep
	mulu	#NTRACKS*4,d2
	lea	song,a1
	adda.l	d2,a1
	moveq	#0,d0			; each track
.t:	moveq	#0,d2
	move.w	(a1),d2			; its rate (0: nothing)
	beq.s	.tn
	moveq	#4,d1
	bsr	setreg
	moveq	#0,d2			; its volume, 0-255 to 0-FFFF
	move.b	2(a1),d2
	mulu	#257,d2
	moveq	#5,d1
	bsr	setreg
	move.b	d0,IO_SND_TRIGGER
	moveq	#0,d2			; its gate
	move.b	3(a1),d2
	cmp.b	#24,IO_TEMPO_PPQ
	beq.s	.g24
	addq.w	#1,d2
	lsr.w	#1,d2
.g24:	lea	gates,a2
	move.w	d0,d3
	add.w	d3,d3
	move.w	d2,(a2,d3.w)
.tn:	addq.l	#4,a1
	addq.w	#1,d0
	cmp.w	#NTRACKS,d0
	blo.s	.t
.done:	andi	#$fe,ccr
	rts
.no:	ori	#1,ccr
	rts

; the mouse callback: D0 = the event, D1 = x, D2 = y, D3 = the button. Into the ring (a
; move right behind a move takes its place)
callback:
	move.w	rhead,d4
	cmp.w	rtail,d4
	beq.s	.add
	move.w	d4,d5
	subq.w	#1,d5
	and.w	#RINGN-1,d5
	lsl.w	#3,d5
	lea	ring,a0
	cmp.w	#3,(a0,d5.w)
	bne.s	.add
	cmp.w	#3,d0
	bne.s	.add
	adda.w	d5,a0
	bra.s	.store
.add:	move.w	d4,d5
	addq.w	#1,d5
	and.w	#RINGN-1,d5
	cmp.w	rtail,d5
	beq.s	.full
	lea	ring,a0
	lsl.w	#3,d4
	adda.w	d4,a0
	bsr.s	.store
	move.w	d5,rhead
.full:	rts
.store:	move.w	d0,(a0)+
	move.w	d3,(a0)+
	move.w	d1,(a0)+
	move.w	d2,(a0)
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
.none:	ori	#1,ccr
	rts

; an event: a left press on a control works it
event:
	cmp.w	#1,d0
	bne.s	.r
	cmp.w	#1,d3
	bne.s	.r
	lea	btns(pc),a0		; the buttons
.b:	move.w	(a0),d0
	bmi.s	.names
	cmp.w	d0,d1
	blt.s	.bn
	add.w	4(a0),d0
	cmp.w	d0,d1
	bge.s	.bn
	move.w	2(a0),d0
	cmp.w	d0,d2
	blt.s	.bn
	add.w	#BTNH,d0
	cmp.w	d0,d2
	bge.s	.bn
	move.w	6(a0),d0
	bra	control
.bn:	lea	12(a0),a0
	bra.s	.b
.names:	cmp.w	#GRIDX-4,d1		; a track's name: mute it
	bge.s	.r
	sub.w	#GRIDY,d2
	bmi.s	.r
	ext.l	d2
	divu	#GRIDH,d2
	cmp.w	#NTRACKS,d2
	bhs.s	.r
	move.w	d2,d0
	add.w	#B_MUTE,d0
	bra	control
.r:	rts

; control D0 worked
control:
	cmp.w	#B_MUTE,d0
	bhs	.mute
	add.w	d0,d0
	move.w	.tab(pc,d0.w),d0
	jmp	.tab(pc,d0.w)
.tab:	dc.w	.play-.tab,.stop-.tab,.reset-.tab,.tm10-.tab,.tm1-.tab,.tp1-.tab,.tp10-.tab
	dc.w	.swm-.tab,.swp-.tab,.ppq-.tab,.mm-.tab,.mp-.tab,.qm-.tab,.qp-.tab,.go-.tab
	dc.w	.toggle-.tab
.toggle: tst.b	playing
	bne.s	.stop
.play:	move.b	#1,playing
	move.b	#$80,IO_TEMPO_STARTSTOP
	bra	drawtransport
.stop:	clr.b	playing
	clr.b	IO_TEMPO_STARTSTOP
	move.b	d0,IO_SND_ALLNOTESOFF
	lea	gates,a0
	moveq	#NTRACKS-1,d0
.sg:	clr.w	(a0)+
	dbra	d0,.sg
	bra	drawtransport
.reset:	move.b	d0,IO_TEMPO_RESET	; (back to 0:0:0: playing, it plays from there at once)
	rts
.tm10:	moveq	#-10,d1
	bra.s	.tempo
.tm1:	moveq	#-1,d1
	bra.s	.tempo
.tp1:	moveq	#1,d1
	bra.s	.tempo
.tp10:	moveq	#10,d1
.tempo:	move.w	bpm,d0
	add.w	d1,d0
	cmp.w	#32,d0
	bge.s	.t1
	moveq	#32,d0
.t1:	cmp.w	#287,d0
	ble.s	.t2
	move.w	#287,d0
.t2:	move.w	d0,bpm
	bsr	settempo
	bra	drawvalues
.swm:	cmp.b	#50,swing
	bls	drawvalues
	subq.b	#1,swing
	bra.s	.sw
.swp:	cmp.b	#75,swing
	bhs	drawvalues
	addq.b	#1,swing
.sw:	move.b	swing,IO_TEMPO_SWING
	bra	drawvalues
.ppq:	moveq	#36,d0			; 12 <-> 24
	sub.b	ppq,d0
	move.b	d0,ppq
	move.b	d0,IO_TEMPO_PPQ
	bra	drawvalues
.mm:	subq.w	#1,gomeas
	bra	drawvalues
.mp:	addq.w	#1,gomeas
	bra	drawvalues
.qm:	subq.b	#1,goquar
	and.b	#3,goquar
	bra	drawvalues
.qp:	addq.b	#1,goquar
	and.b	#3,goquar
	bra	drawvalues
.go:	move.w	gomeas,d0		; the position: the next pulse plays it
	IOW	d0,IO_TEMPO_MEASURE
	move.b	goquar,IO_TEMPO_QUARTER
	clr.b	IO_TEMPO_PULSE
	rts
.mute:	sub.w	#B_MUTE,d0
	bchg	d0,mute
	move.b	mute,IO_SND_MUTE
	move.w	#-1,shownmeas		; (the grid again: the names show it)
	rts

; ---- drawing ----------------------------------------------------------------------------

drawscreen:
	moveq	#0,d0			; the paper
	moveq	#0,d1
	move.w	#480,d2
	move.w	#272,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	moveq	#TOPH,d3		; the top
	move.w	#C_TOP,d4
	bsr	fillrect
	move.w	#TOPH,d1
	moveq	#2,d3
	move.w	#C_LINE,d4
	bsr	fillrect
	lea	s_title(pc),a0
	moveq	#3,d1
	move.w	#C_TITLE,d2
	moveq	#2,d3
	bsr	ctext
	lea	s_device(pc),a0
	tst.b	IO_SND_AVAILABLE
	bmi.s	.dev
	lea	s_nodevice(pc),a0
.dev:	moveq	#24,d1
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	ctext
	lea	labels(pc),a1		; the labels
.l:	move.w	(a1)+,d0
	bmi.s	.ld
	move.w	(a1)+,d1
	move.l	(a1)+,a0
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	bra.s	.l
.ld:	lea	s_help(pc),a0
	move.w	#258,d1
	move.w	#C_HELP,d2
	moveq	#1,d3
	bsr	ctext
	bsr	drawtransport
	bsr	drawbuttons
	bra	drawvalues

; every button but the transport's (PLAY's color shows the playing)
drawbuttons:
	movem.l	d0-d7/a0-a1,-(sp)
	lea	btns+3*12(pc),a1
.b:	move.w	(a1),d0
	bmi.s	.x
	move.w	#C_BTN,d4
	bsr	button
	lea	12(a1),a1
	bra.s	.b
.x:	movem.l	(sp)+,d0-d7/a0-a1
	rts

drawtransport:
	movem.l	d0-d7/a0-a1,-(sp)
	lea	btns(pc),a1
	move.w	#C_BTN,d4
	tst.b	playing
	beq.s	.p
	move.w	#C_PLAYING,d4
.p:	bsr	button
	lea	12(a1),a1
	move.w	#C_BTN,d4
	bsr	button
	lea	12(a1),a1
	bsr	button
	movem.l	(sp)+,d0-d7/a0-a1
	rts

; the button at A1 (x, y, width, control, text), color D4
button:
	movem.l	d0-d4/a0,-(sp)
	move.w	(a1),d0
	move.w	2(a1),d1
	move.w	4(a1),d2
	moveq	#BTNH,d3
	bsr	fillrect
	move.l	8(a1),a0
	cmp.w	#B_PPQ,6(a1)		; (PPQ: its value)
	bne.s	.t
	lea	s_ppq24(pc),a0
	cmp.b	#24,ppq
	beq.s	.t
	lea	s_ppq12(pc),a0
.t:	move.w	d1,d3			; (the y)
	bsr	strlen			; the text centered: x + (width - 6 length) / 2
	mulu	#6,d1
	sub.w	d1,d2
	lsr.w	#1,d2
	add.w	d2,d0
	move.w	d3,d1
	addq.w	#5,d1
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a0
	rts

; the values: the tempo, the swing, the PPQ, where to go
drawvalues:
	movem.l	d0-d4/a0,-(sp)
	lea	strbuf,a0		; "120 BPM"
	moveq	#0,d0
	move.w	bpm,d0
	moveq	#3,d1
	bsr	putnum
	lea	s_bpm(pc),a1
	bsr	strcpy
	move.w	#X_TEMPO,d0
	move.w	#ROW2,d1
	moveq	#44,d2
	bsr	value
	lea	strbuf,a0		; "50%"
	moveq	#0,d0
	move.b	swing,d0
	moveq	#2,d1
	bsr	putnum
	move.b	#'%',(a0)+
	clr.b	(a0)
	move.w	#X_SWING,d0
	moveq	#20,d2
	bsr	value
	lea	strbuf,a0		; the measure to go to
	moveq	#0,d0
	move.w	gomeas,d0
	moveq	#5,d1
	bsr	putnum
	move.w	#X_GOM,d0
	move.w	#ROW3,d1
	moveq	#32,d2
	bsr	value
	lea	strbuf,a0		; and the quarter
	moveq	#0,d0
	move.b	goquar,d0
	moveq	#1,d1
	bsr	putnum
	move.w	#X_GOQ,d0
	moveq	#8,d2
	bsr	value
	lea	btns+B_PPQ*12(pc),a1	; the PPQ button
	move.w	#C_BTN,d4
	bsr	button
	movem.l	(sp)+,d0-d4/a0
	rts

; strbuf at D0, row D1 (its paper cleared D2 wide first)
value:
	movem.l	d0-d4/a0,-(sp)
	move.w	d1,-(sp)
	addq.w	#5,d1
	moveq	#8,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	lea	strbuf,a0
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	drawtext
	move.w	(sp)+,d1
	movem.l	(sp)+,d0-d4/a0
	rts

; 60 times a second: the position (when it changes), the grid (a new measure), the mark
refresh:
	move.l	IO_TEMPO_MEASURE,d0	; (the four bytes: measure, quarter, pulse)
	cmp.l	shownpos,d0
	beq.s	.g
	move.l	d0,shownpos
	bsr	drawpos
.g:	move.w	curstep,d0
	bmi.s	.r
	move.w	d0,d1
	lsr.w	#4,d1			; the song's measure
	cmp.w	shownmeas,d1
	beq.s	.m
	move.w	d1,shownmeas
	bsr	drawgrid
	move.w	#-1,shownstep
.m:	cmp.w	shownstep,d0
	beq.s	.r
	bsr	drawmark
.r:	rts

; "MEASURE 00000  QUARTER 0  PULSE 00"
drawpos:
	movem.l	d0-d4/a0-a1,-(sp)
	lea	strbuf,a0
	lea	s_meas(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.b	IO_TEMPO_MEASURE+1,d0
	lsl.w	#8,d0
	move.b	IO_TEMPO_MEASURE,d0
	moveq	#5,d1
	bsr	putnum
	lea	s_quar(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.b	IO_TEMPO_QUARTER,d0
	moveq	#1,d1
	bsr	putnum
	lea	s_pulse(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.b	IO_TEMPO_PULSE,d0
	moveq	#2,d1
	bsr	putnum
	move.w	#X_POS,d0
	move.w	#ROW1,d1
	move.w	#480-X_POS,d2
	bsr	value
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; the grid: the song's measure shownmeas, its 6 tracks' 16 steps
drawgrid:
	movem.l	d0-d7/a0-a2,-(sp)
	moveq	#0,d6			; D6: the track
.t:	moveq	#0,d0			; its name (grey if muted)
	move.w	d6,d1
	mulu	#GRIDH,d1
	add.w	#GRIDY,d1
	move.w	#GRIDX-4,d2
	moveq	#GRIDH-2,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	moveq	#8,d0
	addq.w	#4,d1
	lea	trknames,a0
	move.w	d6,d2
	lsl.w	#3,d2
	adda.w	d2,a0
	lea	trkcol(pc),a1
	move.w	d6,d2
	add.w	d2,d2
	move.w	(a1,d2.w),d2
	btst	d6,mute
	beq.s	.nm
	move.w	#C_MUTED,d2
.nm:	moveq	#1,d3
	bsr	drawtext
	moveq	#0,d7			; D7: the step
.s:	bsr	drawcell
	addq.w	#1,d7
	cmp.w	#16,d7
	blo.s	.s
	addq.w	#1,d6
	cmp.w	#NTRACKS,d6
	blo.s	.t
	movem.l	(sp)+,d0-d7/a0-a2
	rts
trkcol:	dc.w	$f64,$fc4,$8f8,$f8c,$6cf,$c8f

; the cell of track D6, step D7 (of measure shownmeas)
drawcell:
	movem.l	d0-d7/a0-a1,-(sp)
	move.w	shownmeas,d5		; the song's step
	lsl.w	#4,d5
	add.w	d7,d5
	move.w	d5,d0
	mulu	#NTRACKS*4,d0
	lea	song,a0
	adda.l	d0,a0
	move.w	d6,d0
	lsl.w	#2,d0
	adda.w	d0,a0
	move.w	#C_EMPTY,d4		; empty, or the track's color
	move.w	d7,d0
	and.w	#3,d0
	bne.s	.e
	move.w	#C_BEAT,d4
.e:	tst.w	(a0)
	beq.s	.c
	lea	trkcol(pc),a1
	move.w	d6,d0
	add.w	d0,d0
	move.w	(a1,d0.w),d4
	cmp.b	#160,2(a0)		; (quieter: darker)
	bhs.s	.c
	lsr.w	#1,d4
	and.w	#$777,d4
.c:	move.w	d7,d0
	mulu	#CELLW,d0
	add.w	#GRIDX,d0
	move.w	d6,d1
	mulu	#GRIDH,d1
	add.w	#GRIDY,d1
	move.w	#CELLW-2,d2
	moveq	#GRIDH-2,d3
	bsr	fillrect
	cmp.w	#4,d6			; the lead's and the bass's notes
	blo.s	.x
	tst.w	(a0)
	beq.s	.x
	lea	songnames,a0
	lsl.w	#3,d5
	adda.w	d5,a0
	cmp.w	#5,d6
	bne.s	.n
	addq.l	#4,a0
.n:	lea	strbuf,a1
	move.b	(a0)+,(a1)+
	move.b	(a0)+,(a1)+
	move.b	(a0)+,(a1)+
	clr.b	(a1)
	lea	strbuf,a0
	addq.w	#3,d0
	addq.w	#4,d1
	moveq	#0,d2			; (black on the color)
	moveq	#1,d3
	bsr	drawtext
.x:	movem.l	(sp)+,d0-d7/a0-a1
	rts

; the mark over the step playing (curstep), off the one before
drawmark:
	movem.l	d0-d4,-(sp)
	move.w	d0,-(sp)
	move.w	#GRIDX,d0		; (the whole row cleared: the mark moves on)
	move.w	#MARKY,d1
	move.w	#16*CELLW,d2
	moveq	#5,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	move.w	(sp)+,d0
	move.w	d0,shownstep
	and.w	#15,d0
	mulu	#CELLW,d0
	add.w	#GRIDX,d0
	move.w	#CELLW-2,d2
	move.w	#C_MARK,d4
	bsr	fillrect
	movem.l	(sp)+,d0-d4
	rts

; a rectangle: D0, D1 its corner, D2 x D3 its size, color D4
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

; text A0 (ending with 0) at D0, D1, color D2, D3 times the size of the font
drawtext:
	movem.l	d0-d3/a0,-(sp)
	IOW	d0,IO_GR_BLIT_DX
	IOW	d1,IO_GR_BLIT_DY
	IOW	d2,IO_GR_BLIT_COLOR
	move.b	d3,IO_GR_CHAR_SCALE
	move.w	#$8000,d0
	IOW	d0,IO_GR_CHAR_BG
.ch:	move.b	(a0)+,d0
	beq.s	.done
	move.b	d0,IO_GR_CHAR
	bra.s	.ch
.done:	movem.l	(sp)+,d0-d3/a0
	rts

; text A0 centered across the screen at row D1, color D2, size D3
ctext:
	movem.l	d0-d1/d4,-(sp)
	move.w	d1,d4
	bsr	strlen
	mulu	#3,d1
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
.l:	tst.b	(a0)+
	beq.s	.e
	addq.w	#1,d1
	bra.s	.l
.e:	move.l	(sp)+,a0
	rts

; copy the string at A1 to A0 (then a 0); A0 moves to the 0
strcpy:
	move.b	(a1)+,(a0)
	beq.s	.r
	addq.l	#1,a0
	bra.s	strcpy
.r:	rts

; D0.L as D1 decimal digits at A0 (then a 0); A0 moves to the 0
putnum:
	movem.l	d0-d3/a1,-(sp)
	lea	pow10,a1
	moveq	#6,d2
	sub.w	d1,d2
	lsl.w	#2,d2
	adda.w	d2,a1
	subq.w	#1,d1
.d:	move.l	(a1)+,d2
	moveq	#'0',d3
.s:	cmp.l	d2,d0
	blo.s	.w
	sub.l	d2,d0
	addq.b	#1,d3
	bra.s	.s
.w:	move.b	d3,(a0)+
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
.r:	rts

; ---- data -------------------------------------------------------------------------------

; the buttons: x, y, width, control, text
	even
btns:	dc.w	20,ROW1,60,B_PLAY
	dc.l	s_play
	dc.w	86,ROW1,60,B_STOP
	dc.l	s_stop
	dc.w	152,ROW1,60,B_RESET
	dc.l	s_reset
	dc.w	62,ROW2,30,B_TM10
	dc.l	s_m10
	dc.w	96,ROW2,26,B_TM1
	dc.l	s_m1
	dc.w	178,ROW2,26,B_TP1
	dc.l	s_p1
	dc.w	208,ROW2,30,B_TP10
	dc.l	s_p10
	dc.w	296,ROW2,18,B_SWM
	dc.l	s_minus
	dc.w	344,ROW2,18,B_SWP
	dc.l	s_plus
	dc.w	390,ROW2,70,B_PPQ
	dc.l	s_ppq24
	dc.w	100,ROW3,18,B_MM
	dc.l	s_minus
	dc.w	160,ROW3,18,B_MP
	dc.l	s_plus
	dc.w	242,ROW3,18,B_QM
	dc.l	s_minus
	dc.w	278,ROW3,18,B_QP
	dc.l	s_plus
	dc.w	310,ROW3,40,B_GO
	dc.l	s_go
	dc.w	-1
; the labels: x, y, text
labels:	dc.w	20,ROW2+5
	dc.l	s_tempo
	dc.w	250,ROW2+5
	dc.l	s_swing
	dc.w	20,ROW3+5
	dc.l	s_goto
	dc.w	186,ROW3+5
	dc.l	s_quarter
	dc.w	8,MARKY-2
	dc.l	s_step
	dc.w	-1
; the keys: the key, the control
keys:	dc.b	' ',B_TOGGLE, 'R',B_RESET, '-',B_TM1, '=',B_TP1, '+',B_TP1, '[',B_SWM, ']',B_SWP
	dc.b	'P',B_PPQ, 'G',B_GO, 0
	even
pow10:	dc.l	100000,10000,1000,100,10,1
s_title:	dc.b	"IML TEMPO LOCK DEMO",0
s_device:	dc.b	"SOUND DEVICE: PLAYING",0
s_nodevice:	dc.b	"NO SOUND DEVICE: THE SONG PLAYS IN SILENCE",0
s_play:		dc.b	"PLAY",0
s_stop:		dc.b	"STOP",0
s_reset:	dc.b	"RESET",0
s_m10:		dc.b	"-10",0
s_m1:		dc.b	"-1",0
s_p1:		dc.b	"+1",0
s_p10:		dc.b	"+10",0
s_minus:	dc.b	"-",0
s_plus:		dc.b	"+",0
s_ppq12:	dc.b	"PPQ 12",0
s_ppq24:	dc.b	"PPQ 24",0
s_go:		dc.b	"GO",0
s_tempo:	dc.b	"TEMPO",0
s_swing:	dc.b	"SWING",0
s_goto:		dc.b	"GO TO MEASURE",0
s_quarter:	dc.b	"QUARTER",0
s_step:		dc.b	"STEP",0
s_bpm:		dc.b	" BPM",0
s_meas:		dc.b	"MEASURE ",0
s_quar:		dc.b	"  QUARTER ",0
s_pulse:	dc.b	"  PULSE ",0
s_help:		dc.b	"SPACE PLAY/STOP  R RESET  - = TEMPO  [ ] SWING  P PPQ  G GO  1-6 MUTE  Q QUIT",0
	even

	include	"temposnd.i"

	even
oldsr:		dc.w	0
rhead:		dc.w	0		; the event ring: where the callback puts the next
rtail:		dc.w	0		; where the main loop takes the next
bpm:		dc.w	0		; the tempo, 32-287
gomeas:		dc.w	0		; where GO goes: the measure
curstep:	dc.w	0		; the step the handler played last (-1: none yet)
shownstep:	dc.w	0		; the step marked
shownmeas:	dc.w	0		; the song's measure on the grid
shownpos:	dc.l	0		; the position shown (IO_TEMPO_MEASURE's four bytes)
gates:		ds.w	NTRACKS		; each track's pulses until its release (0: none)
goquar:		dc.b	0		; and the quarter
swing:		dc.b	0
ppq:		dc.b	0
mute:		dc.b	0		; the tracks muted (bit n: track n)
playing:	dc.b	0
lasttick:	dc.b	0
oldmode:	dc.b	0
	even
strbuf:		ds.b	64
ring:		ds.b	RINGN*8

; the sounds, at $30000
	org	$30000
	incbin	"temposnd.bin"
