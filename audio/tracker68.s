; tracker68.s - the IML tracker (docs/tracker.md) for the 68000. tracker816.a is the same
; for the 65816, routine for routine.
;
; Load it at $20000 and run it in fconsole: ./bload -a 20000h audio/tracker68.bin, then
; G 20000. Video mode 6, with the mouse.
;
; A song is 32 tracks, each playing one sound from a palette of 256 on its own voice (track
; n, voice n). The tempo lock (docs/audio.md) runs it: its interrupt comes 24 times a
; quarter (PPQ 24), and its handler, in the system ROM's IRQ chain, plays the events that
; start at that pulse and releases the ones whose length has run out. The roll shows 1, 2,
; 3, 4, 6, 12 or 24 slots a quarter; an event starts at a slot and can end at any pulse.
;
; An event: a MIDI note (12-127, C0-G9), a volume (0-99), a pan (L50-R50), a filter (0
; open, 1-99 darker: the cutoff halves each 10) and a length in pulses. It plays the
; track's sound at the rate that gives that note: the sound's rate times 2^((note - its
; root note) / 12), up to 28000.
;
; Memory:
;   $20000   the program
;   $30000   the MLI's I/O buffer (1K); $30400 path work; $30800 a file buffer (4K)
;   $32000   the palette: 256 sounds of 64 bytes (PE_*)
;   $36000   a directory read whole (40K)
;   $40000   the global track (GLOB): a cell of 8 bytes for each pulse, up to $7FFFF
;   $80000 - $CFFFFF  the rest of the song, in all the rest of memory: the grid (each
;            pulse's 32 cells of 8 bytes, CE_*, pulse after pulse) from $80000 up, as long
;            as the song;
;            the sounds' samples from $CFFFFF down; between them, free, the undo records
;            (from the grid up) and the clipboard (in the middle of the free room). A
;            longer song or more sounds take free room; the undo history and the
;            clipboard go when they're in the way. A song or MOD file being loaded is
;            read whole at the top

SYSVEC		equ	$1030		; the system ROM's calls (docs/mouse.md)
IRQ_ADD		equ	1
IRQ_REMOVE	equ	2
MOUSE_ON	equ	16
MOUSE_OFF	equ	17
MOUSE_SHOW	equ	18
MOUSE_SHAPE	equ	20
MOUSE_CALLBACK	equ	24
MLI		equ	$1010		; the MLI (docs/mli-asm.md)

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
IO_DMA		equ	$dffc2e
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
IO_DMA_TABLE	equ	$dffc9d
IO_SND_REG_WRITE equ	$dffd01		; the sound (docs/audio.md)
IO_SND_REG	equ	$dffd02
IO_SND_REG_SELECT equ	$dffd06
IO_SND_TRIGGER	equ	$dffd07
IO_SND_RELEASE	equ	$dffd08
IO_SND_OFF	equ	$dffd09
IO_SND_AVAILABLE equ	$dffd10
IO_SND_ON	equ	$dffd11
IO_SND_ALLNOTESOFF equ	$dffd12
IO_SND_MASTER_VOL equ	$dffd13
IO_SND_MUTE	equ	$dffd20
IO_SND_SOLO	equ	$dffd24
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
IO_KEYMAP	equ	$dffe40		; the keys held (USB HID codes, a bit each)
IO_KEYMAP_OK	equ	$dffe60

; memory
IOBUF		equ	$30000
DIRPATH		equ	$30400		; a directory's path, counted (LOAD DIR)
FBUF		equ	$30800		; a file buffer: headers, events
FBUFSZ		equ	$1000
PAL		equ	$32000		; the palette
DIRBUF		equ	$36000		; a directory, read whole
DIRMAX		equ	$a000
GLOB		equ	$40000		; the global track: a cell (8 bytes) for each pulse
GRID		equ	$80000		; the grid (up)
MEMTOP		equ	$d00000		; the samples (down from here)
MAXP		equ	32760		; the most pulses in a song (1365 quarters)
ROWSZ		equ	256		; a pulse's cells (32 of 8 bytes)
MCOUNT		equ	1408		; (MOD import) where in FBUF each pair's notes are counted
UNUSEDWARN	equ	8		; SAVE warns of this many sounds no track plays

NTRK		equ	32		; tracks
NVIS		equ	8		; tracks on the screen
PPQ		equ	24
MAXSCAN		equ	4096		; how far back the roll looks for an event still sounding

; a sound in the palette (64 bytes)
PE_NAME		equ	0		; its name: 15 characters, then 0
PE_BASE		equ	16		; .l its samples (0: no sound here)
PE_LEN		equ	20		; .l how many
PE_LS		equ	24		; .l the loop's start (from the first sample)
PE_LE		equ	28		; .l the loop's end, its last sample (0: no loop)
PE_RATE		equ	32		; .w samples a second, at the root note
PE_ROOT		equ	34		; .b the root note (MIDI)
PESZ		equ	64

; an event, a cell of the grid (8 bytes)
CE_NOTE		equ	0		; the note (0: no event)
CE_VOL		equ	1		; 0-99
CE_PAN		equ	2		; -50 .. 50
CE_FILT		equ	3		; 0-99
CE_LEN		equ	4		; .w pulses
CE_FLAGS	equ	6		; bit 0: CUT (stopped at once at its end; else let go)

; a cell of the global track (8 bytes; track -1, left of track 1)
GC_FLAGS	equ	0		; bit 0: a tempo change, bit 1: a swing change (0: none)
GC_SWING	equ	1		; the swing, 50-75
GC_TEMPO	equ	2		; .w the tempo, 32-287

; the screen
ROWA		equ	14		; the file and edit buttons
ROWB		equ	30		; the transport, the position, the octave, the step
ROWC		equ	46		; the song's settings
BTNH		equ	13
HEADY		equ	62		; the tracks' headings (19 high)
GRIDY		equ	84		; the roll: NROWS rows of ROWH
ROWH		equ	9
NROWS		equ	16
LABW		equ	42		; the rows' positions, at the left
TRKW		equ	54		; a track's column
EVY		equ	232		; the event's fields (the sounds view: its buttons)
MSGY		equ	248
HELPY		equ	261
LISTY		equ	86		; the sounds view's list (NROWS rows of ROWH)
X_POS		equ	248

C_PAPER		equ	$001
C_TOP		equ	$124
C_TITLE		equ	$fd0
C_TEXT		equ	$fff
C_INFO		equ	$8cf
C_HELP		equ	$999
C_MSG		equ	$fd6
C_BTN		equ	$346
C_LIT		equ	$2a4
C_LABEL		equ	$bbb
C_ROW		equ	$112
C_QTR		equ	$223
C_MEAS		equ	$335
C_SEL		equ	$046
C_SELBAR	equ	$eff
C_PAST		equ	$000
C_HEAD		equ	$123
C_HEADCUR	equ	$247
C_PLAYROW	equ	$fd0
C_CURSOR	equ	$fff
C_MUTE		equ	$c33
C_SOLO		equ	$cc2
C_OFF		equ	$333
C_DIM		equ	$556
C_GLOB		equ	$ccc

; the controls (buttons, keys)
B_NEW		equ	0
B_LOAD		equ	1
B_SAVE		equ	2
B_VIEW		equ	3
B_UNDO		equ	4
B_REDO		equ	5
B_CUT		equ	6
B_COPY		equ	7
B_PASTE		equ	8
B_DELETE	equ	9
B_ALL		equ	10
B_QUIT		equ	11
B_REW		equ	12
B_PLAY		equ	13
B_PAUSE		equ	14
B_STOP		equ	15
B_FF		equ	16
B_LOOP		equ	17
B_OCTM		equ	18		; then + for each: B_OCTM+1 ...
B_STEPM		equ	20
B_TEMPOM	equ	22
B_QPMM		equ	24
B_BARSM		equ	26
B_ROLLM		equ	28
B_SWINGM	equ	30
B_MIXM		equ	32
B_NOTEM		equ	34		; the event's fields: note, volume, pan, filter
B_VOLM		equ	36
B_PANM		equ	38
B_FILTM		equ	40
B_LENMM		equ	42		; the length: -slot, -1, +1, +slot
B_TRKL		equ	46
B_TRKR		equ	47
B_SLOAD		equ	48		; the sounds view
B_SDIR		equ	49
B_ROOTM		equ	50
B_SPLAY		equ	52
B_ASSIGN	equ	53
B_SCLEAR	equ	54
B_SRATE		equ	55
B_PAGEL		equ	56
B_PAGER		equ	57
B_TOGGLE	equ	58		; (keys) space: play or pause
B_FROMCUR	equ	59		; Return: play from the cursor
B_ENDT		equ	60		; the event's end: REL or CUT
B_SSAVE		equ	61		; (the sounds view) SAVE FILE
B_GTEMPOM	equ	62		; the global track's fields: tempo, swing (- then +)
B_GSWINGM	equ	64
NCMDS		equ	66

; button flags
F_ROLL		equ	1		; shown in the roll view
F_SOUNDS	equ	2		; in the sounds view
F_BOTH		equ	3
F_REPEAT	equ	4		; held down, it repeats
F_EV		equ	8		; (the event's fields) shown for a sound track's cursor
F_GL		equ	16		; shown for the global track's cursor

RINGN		equ	64		; the mouse's event ring

; a word to the soft switches, low byte first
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

	org	$20000

start:
	movem.l	d0-d7/a0-a6,-(sp)
	move.l	sp,oldsp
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
	bsr	clearpal		; no sounds
	bsr	initsong		; an empty song, its settings
	move.w	#B_NOTEM,lastfield
	clr.w	view
	clr.w	drag
	move.w	#-1,rptid
	clr.w	prevcnt
	clr.w	playing
	clr.b	ended
	clr.b	quitreq
	move.w	#-1,shownpos
	move.b	#$80,IO_SND_ON		; the sound: on
	move.b	#$ff,IO_SND_MASTER_VOL
	move.b	#$ff,IO_SND_MASTER_VOL+1
	bsr	setmix
	bsr	setmutes
	; the tempo lock, with interrupts held off: enabled, stopped at 0:0:0 (the strobe the
	; enable sets taken, so the first PLAY plays 0:0:0)
	or.w	#$0700,sr
	move.b	#PPQ,IO_TEMPO_PPQ
	bsr	settempo
	move.b	#$80,IO_TEMPO_ENABLE
	clr.b	IO_TEMPO_STARTSTOP
	clr.b	IO_TEMPO_PULSE_STROBE
	move.b	d0,IO_TEMPO_RESET
	moveq	#IRQ_ADD,d0
	lea	tempoirq(pc),a0
	jsr	SYSVEC
	move.w	oldsr,sr
	bsr	drawall
	moveq	#MOUSE_CALLBACK,d0
	lea	callback(pc),a0
	jsr	SYSVEC
	moveq	#MOUSE_ON,d0
	jsr	SYSVEC
	bcs	nomouse
	lea	s_hello(pc),a0
	bsr	message
.loop:
	bsr	getevent
	bcs	.tick
	bsr	mouseevent
	bra	.loop
.tick:
	move.b	IO_TICKS,d0		; 60 times a second
	cmp.b	lasttick,d0
	beq	.key
	move.b	d0,lasttick
	bsr	tick
.key:
	tst.b	quitreq
	bne	.quit
	tst.b	IO_KEYQ_SIZE
	beq	.loop
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	keycmd
	bra	.loop
.quit:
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
	clr.b	IO_TEMPO_ENABLE		; (no more pulses)
	moveq	#IRQ_REMOVE,d0
	lea	tempoirq(pc),a0
	jsr	SYSVEC
	clr.b	IO_SND_ON		; (every voice stops)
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
	bsr	message
.w:	tst.b	IO_KEYQ_SIZE
	beq	.w
	bra	exit

; a new song: its settings, no events, the undo history empty, the cursor at the start
initsong:
	move.w	#120,bpm
	move.w	#4,qpm
	move.w	#50,swing
	move.w	#16,bars
	move.w	#3,roll			; 4 slots a quarter
	move.w	#1,loopon
	move.w	#1,step
	move.w	#4,octave
	move.w	#2,mix
	lea	trksnd,a0		; track n plays sound n
	moveq	#0,d0
.t:	move.b	d0,(a0)+
	addq.w	#1,d0
	cmp.w	#NTRK,d0
	blo	.t
	clr.l	mute
	clr.l	solo
	lea	dcell,a0		; the event new notes are made from
	move.b	#60,(a0)+
	move.b	#80,(a0)+
	clr.b	(a0)+
	clr.b	(a0)+
	move.w	#6,(a0)+
	clr.w	(a0)
	lea	dgcell,a0		; the global event new ones are made from: the tempo
	move.l	#$01320078,(a0)+	; (1: a tempo; swing 50, tempo 120)
	clr.l	(a0)
	move.l	#GLOB,d0		; the global track empty
	move.l	#MAXP*8,d1
	moveq	#0,d2
	bsr	dmafill
	clr.w	gany
	clr.w	curtrk
	clr.w	currow
	clr.w	toprow
	clr.w	trkleft
	clr.w	selon
	clr.w	palsel
	clr.w	dirty
	lea	songname,a0
	lea	s_untitled(pc),a1
	bsr	strcpy
	clr.w	clipok			; (the clipboard empty)
	clr.l	undobase
	move.l	#GRID,gridhi		; no events: the grid cleared as derive makes it
	move.l	#GRID,gridkeep
	bra	derive

; what follows from the settings: the slot (pulses a row), the song's length in pulses, its
; rows, the most measures it can have
derive:
	movem.l	d0-d1/a0,-(sp)
	lea	rolltab(pc),a0
	move.w	roll,d0
	add.w	d0,d0
	moveq	#PPQ,d1
	divu	(a0,d0.w),d1
	move.w	d1,slot
	move.w	qpm,d0
	mulu	#PPQ,d0
	move.w	d0,mlen			; pulses a measure
	move.l	poolbot,d1		; the most measures: as many pulses as memory holds (up
	sub.l	#GRID,d1		; to the sounds), MAXP at most
	lsr.l	#8,d1
	cmp.l	#MAXP,d1
	bls	.m
	move.l	#MAXP,d1
.m:	divu	d0,d1
	tst.w	d1
	bne	.m1
	moveq	#1,d1
.m1:	move.w	d1,maxbars
	move.w	bars,d1
	cmp.w	maxbars,d1
	bls	.b
	move.w	maxbars,d1
	move.w	d1,bars
.b:	mulu	d1,d0
	move.l	d0,songp
	divu	slot,d0
	move.w	d0,nrows
	move.w	currow,d0		; the cursor inside the song
	cmp.w	nrows,d0
	blo	.c
	move.w	nrows,d0
	subq.w	#1,d0
	move.w	d0,currow
.c:	bsr	setgrid
	movem.l	(sp)+,d0-d1/a0
	rts

; the tempo lock's settings: the tempo (32 less), the swing, the quarters a measure
settempo:
	move.l	d0,-(sp)
	move.b	qpm+1,IO_TEMPO_QPM
	bsr	curpulse		; the tempo and swing at the position (playing: the next
	tst.w	playing			; pulse's)
	beq	.p
	addq.w	#1,d0
.p:	bsr	gsync
	move.l	(sp)+,d0
	rts

; the tempo lock's tempo and swing as they are at pulse D0.W: the song's, then the global
; track's changes up to it
gsync:
	movem.l	d0-d3/a0,-(sp)
	move.w	bpm,d1
	move.w	swing,d2
	tst.w	gany
	beq	.w
	and.l	#$ffff,d0
	cmp.l	songp,d0
	blo	.p
	move.l	songp,d0
	subq.l	#1,d0
	bmi	.w
.p:	move.w	d0,d3
	lea	GLOB,a0
.l:	tst.b	(a0)
	beq	.n
	btst	#0,(a0)
	beq	.l1
	move.w	GC_TEMPO(a0),d1
.l1:	btst	#1,(a0)
	beq	.n
	moveq	#0,d2
	move.b	GC_SWING(a0),d2
.n:	addq.l	#8,a0
	dbra	d3,.l
.w:	sub.w	#32,d1
	move.b	d1,IO_TEMPO_BPM
	move.b	d2,IO_TEMPO_SWING
	movem.l	(sp)+,d0-d3/a0
	rts

; the global cell at A0 to the tempo lock (interrupt time: the next pulse's)
gapply:
	move.l	d0,-(sp)
	btst	#0,(a0)
	beq	.s
	move.w	GC_TEMPO(a0),d0
	sub.w	#32,d0
	move.b	d0,IO_TEMPO_BPM
.s:	btst	#1,(a0)
	beq	.r
	move.b	GC_SWING(a0),IO_TEMPO_SWING
.r:	move.l	(sp)+,d0
	rts

; after the global track changed: (playing) the tempo lock told
gchanged:
	move.w	#1,gany
	tst.w	playing
	beq	.r
	bsr	settempo
.r:	rts

setmix:
	move.b	mix+1,IO_SND_MIX
	rts

; the tracks muted and soloed to the sound's IO_SND_MUTE and IO_SND_SOLO (bit n: track n)
setmutes:
	move.l	d0,-(sp)
	move.l	mute,d0
	move.b	d0,IO_SND_MUTE
	lsr.l	#8,d0
	move.b	d0,IO_SND_MUTE+1
	lsr.l	#8,d0
	move.b	d0,IO_SND_MUTE+2
	lsr.l	#8,d0
	move.b	d0,IO_SND_MUTE+3
	move.l	solo,d0
	move.b	d0,IO_SND_SOLO
	lsr.l	#8,d0
	move.b	d0,IO_SND_SOLO+1
	lsr.l	#8,d0
	move.b	d0,IO_SND_SOLO+2
	lsr.l	#8,d0
	move.b	d0,IO_SND_SOLO+3
	move.l	(sp)+,d0
	rts

; 60 times a second: a song that ended, the position, following it, the preview's end, a
; button held down
tick:
	tst.b	ended
	beq	.pos
	clr.b	ended			; the end (not looping): the notes let go, back to the start
	clr.w	playing
	bsr	releaseall
	bsr	pos0
	bsr	drawtransport
.pos:	bsr	curpulse		; the position the tempo lock shows
	cmp.w	shownpos,d0
	beq	.prev
	move.w	d0,shownpos
	bsr	drawpos
	tst.w	view
	bne	.prev
	moveq	#0,d1			; its row
	move.w	d0,d1
	divu	slot,d1
	tst.w	playing			; playing: the roll follows it
	beq	.lab
	cmp.w	nrows,d1
	bhs	.lab
	cmp.w	toprow,d1
	blo	.jump
	move.w	toprow,d2
	add.w	#NROWS,d2
	cmp.w	d2,d1
	blo	.lab
.jump:	move.w	d1,toprow
	bsr	clamptop
	bsr	drawgrid
	bra	.prev
.lab:	bsr	drawlabels
.prev:	tst.w	prevcnt			; a note being tried: let go when its time is up
	beq	.rpt
	subq.w	#1,prevcnt
	bne	.rpt
	move.b	prevvoice+1,IO_SND_RELEASE
.rpt:	tst.w	rptid			; a button held: again, 12 times a second
	bmi	.r
	subq.w	#1,rptcnt
	bne	.r
	move.w	#5,rptcnt
	move.w	rptid,d0
	bra	command
.r:	rts

; D0.W = the absolute pulse the tempo lock shows (songp if it's past the song)
curpulse:
	movem.l	d1-d2,-(sp)
	moveq	#0,d0
	move.b	IO_TEMPO_MEASURE+1,d0
	lsl.w	#8,d0
	move.b	IO_TEMPO_MEASURE,d0
	cmp.w	bars,d0
	bhs	.past
	mulu	mlen,d0
	moveq	#0,d1
	move.b	IO_TEMPO_QUARTER,d1
	mulu	#PPQ,d1
	add.l	d1,d0
	move.b	IO_TEMPO_PULSE,d1
	add.l	d1,d0
	cmp.l	songp,d0
	blo	.r
.past:	move.l	songp,d0
.r:	movem.l	(sp)+,d1-d2
	rts

; the position: 0:0:0 (the next pulse plays it)
pos0:
	clr.b	IO_TEMPO_MEASURE
	clr.b	IO_TEMPO_MEASURE+1
	clr.b	IO_TEMPO_QUARTER
	clr.b	IO_TEMPO_PULSE
	move.l	d0,-(sp)		; (the tempo and swing there)
	moveq	#0,d0
	bsr	gsync
	move.l	(sp)+,d0
	rts

; the position: pulse D0.W (the next pulse plays it)
setpos:
	movem.l	d0-d1,-(sp)
	and.l	#$ffff,d0
	divu	mlen,d0
	move.b	d0,IO_TEMPO_MEASURE
	ror.w	#8,d0
	move.b	d0,IO_TEMPO_MEASURE+1
	rol.w	#8,d0
	swap	d0
	moveq	#0,d1
	move.w	d0,d1
	divu	#PPQ,d1
	move.b	d1,IO_TEMPO_QUARTER
	swap	d1
	move.b	d1,IO_TEMPO_PULSE
	movem.l	(sp)+,d0-d1
	bra	gsync			; (the tempo and swing there)

; every voice let go (the notes ring out); the gates cleared
releaseall:
	movem.l	d0/a0,-(sp)
	lea	gates,a0
	moveq	#0,d0
.r:	clr.w	(a0)+
	move.b	d0,IO_SND_RELEASE
	addq.w	#1,d0
	cmp.w	#NTRK,d0
	blo	.r
	movem.l	(sp)+,d0/a0
	rts

; every voice stopped at once
silence:
	movem.l	d0/a0,-(sp)
	move.b	d0,IO_SND_ALLNOTESOFF
	lea	gates,a0
	moveq	#NTRK-1,d0
.g:	clr.w	(a0)+
	dbra	d0,.g
	clr.w	prevcnt
	movem.l	(sp)+,d0/a0
	rts

; ---- interrupt time ---------------------------------------------------------------------

; the tempo lock's handler, in the system ROM's IRQ chain. Its interrupt: a pulse
; (IO_TEMPO_PULSE_STROBE). It takes it; counts down the gates (a release when one runs
; out); plays each track's event at this pulse (its gate: the event's length); and at the
; song's last pulse goes back to the start (looping) or stops. Carry clear: it was ours
tempoirq:
	tst.b	IO_TEMPO_PULSE_STROBE
	bpl	.no
	clr.b	IO_TEMPO_PULSE_STROBE
	bsr	curpulse
	cmp.l	songp,d0
	bhs	.last			; (past the end: moved there)
	move.w	d0,d7			; D7: the pulse
	lea	gates,a1		; the gates
	moveq	#0,d1
.g:	move.w	(a1),d2
	beq	.gn
	subq.w	#1,d2
	move.w	d2,(a1)
	bne	.gn
	lea	gatecut,a3		; (a CUT event stops at once)
	tst.b	(a3,d1.w)
	bne	.cut
	move.b	d1,IO_SND_RELEASE
	bra	.gn
.cut:	move.b	d1,IO_SND_OFF
.gn:	addq.l	#2,a1
	addq.w	#1,d1
	cmp.w	#NTRK,d1
	blo	.g
	moveq	#0,d0			; each track's cell at this pulse
	move.w	d7,d0
	lsl.l	#8,d0
	add.l	#GRID,d0
	move.l	d0,a2
	moveq	#0,d6			; D6: the track
.t:	tst.b	(a2)
	beq	.tn
	move.w	d6,d0
	move.l	a2,a0
	bsr	playcell
	lea	gates,a1
	move.w	d6,d1
	add.w	d1,d1
	move.w	CE_LEN(a2),(a1,d1.w)
	lea	gatecut,a1
	move.b	CE_FLAGS(a2),d1
	and.b	#1,d1
	move.b	d1,(a1,d6.w)
.tn:	addq.l	#8,a2
	addq.w	#1,d6
	cmp.w	#NTRK,d6
	blo	.t
	moveq	#0,d0			; the last pulse?
	move.w	d7,d0
	addq.l	#1,d0
	cmp.l	songp,d0
	bhs	.last
	lsl.l	#3,d0			; (no: the next pulse's tempo and swing changes, before
	add.l	#GLOB,d0		; the tempo lock times it)
	move.l	d0,a0
	tst.b	(a0)
	beq	.done
	bsr	gapply
	bra	.done
.last:	tst.w	loopon
	beq	.end
	bsr	pos0			; (the next pulse plays 0:0:0)
	bra	.done
.end:	clr.b	IO_TEMPO_STARTSTOP
	move.b	#1,ended
.done:	andi	#$fe,ccr
	rts
.no:	ori	#1,ccr
	rts

; play the event at A0 on track D0's voice, with the track's sound
playcell:
	movem.l	d1/a3,-(sp)
	lea	trksnd,a3
	moveq	#0,d1
	move.b	(a3,d0.w),d1
	lsl.w	#6,d1
	lea	PAL,a3
	adda.w	d1,a3
	bsr	playnote
	movem.l	(sp)+,d1/a3
	rts

; play the event at A0 (its note, volume, pan, filter) on voice D0 with the sound at A3
; (nothing if there's none). The registers: 0-3 the sound and its loop, 4 the rate, 5 the
; volume, 6 the pan, 7 the filter; then a trigger
playnote:
	movem.l	d1-d4/a3,-(sp)
	move.l	PE_BASE(a3),d2
	beq	.r
	moveq	#0,d1			; 0: the start
	bsr	setreg
	move.l	d2,d4
	add.l	PE_LEN(a3),d2		; 1: the end (its last sample)
	subq.l	#1,d2
	moveq	#1,d1
	bsr	setreg
	moveq	#0,d2			; 2, 3: the loop (0, 0: none)
	moveq	#0,d3
	tst.l	PE_LE(a3)
	beq	.nl
	move.l	d4,d2
	add.l	PE_LS(a3),d2
	move.l	d4,d3
	add.l	PE_LE(a3),d3
.nl:	moveq	#2,d1
	bsr	setreg
	move.l	d3,d2
	moveq	#3,d1
	bsr	setreg
	moveq	#0,d1			; 4: the rate for the note
	move.b	CE_NOTE(a0),d1
	moveq	#0,d2
	move.b	PE_ROOT(a3),d2
	sub.w	d2,d1
	move.w	PE_RATE(a3),d2
	bsr	noterate
	moveq	#4,d1
	bsr	setreg
	moveq	#0,d2			; 5: the volume, 0-99 to 0-FFFF
	move.b	CE_VOL(a0),d2
	mulu	#662,d2
	cmp.l	#$ffff,d2
	bls	.v
	move.l	#$ffff,d2
.v:	moveq	#5,d1
	bsr	setreg
	move.b	CE_PAN(a0),d2		; 6: the pan, -50 .. 50 to -32750 .. 32750
	ext.w	d2
	muls	#655,d2
	and.l	#$ffff,d2
	moveq	#6,d1
	bsr	setreg
	moveq	#0,d2			; 7: the filter's cutoff (0: none)
	move.b	CE_FILT(a0),d2
	add.w	d2,d2
	lea	filttab(pc),a3
	move.w	(a3,d2.w),d2
	moveq	#7,d1
	bsr	setreg
	move.b	d0,IO_SND_TRIGGER
.r:	movem.l	(sp)+,d1-d4/a3
	rts

; D2.L = the rate (D2.W, the sound's) for a note D1.W semitones above its root (below if
; negative): times 2^(D1 / 12), 1-28000
noterate:
	movem.l	d1/d3/a0,-(sp)
	add.w	#120,d1			; (10 octaves up, to divide)
	ext.l	d1
	divu	#12,d1			; the octave + 10, the semitone
	move.l	d1,d3
	swap	d3
	add.w	d3,d3
	lea	semitab(pc),a0
	mulu	(a0,d3.w),d2		; the rate times 2^(semitone / 12), times 32768
	moveq	#25,d3			; then / 2^(15 - octave)
	sub.w	d1,d3
	bmi	.hi
	lsr.l	d3,d2
	cmp.l	#28000,d2
	bls	.lo
.hi:	move.l	#28000,d2
.lo:	tst.l	d2
	bne	.r
	moveq	#1,d2
.r:	movem.l	(sp)+,d1/d3/a0
	rts

; register D1 of voice D0 to D2 (the low 3 bytes)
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

; try the event at A0 on track D0 (its voice, its sound), outside the interrupt: let go
; after a third of a second
trycell:
	move.w	sr,-(sp)
	or.w	#$0700,sr
	bsr	playcell
	move.w	(sp)+,sr
	move.w	d0,prevvoice
	move.w	#20,prevcnt
	rts

; try the note at A0 with the sound at A3 on track D0's voice
trynote:
	move.w	sr,-(sp)
	or.w	#$0700,sr
	bsr	playnote
	move.w	(sp)+,sr
	move.w	d0,prevvoice
	move.w	#20,prevcnt
	rts

; ---- the mouse --------------------------------------------------------------------------

; the callback (interrupt time): D0 = the event, D1 = x, D2 = y, D3 = the button. Into the
; ring (a move right behind a move takes its place)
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
	bne	.add
	adda.w	d5,a0
	bra	.store
.add:	move.w	d4,d5
	addq.w	#1,d5
	and.w	#RINGN-1,d5
	cmp.w	rtail,d5
	beq	.full
	lea	ring,a0
	lsl.w	#3,d4
	adda.w	d4,a0
	bsr	.store
	move.w	d5,rhead
.full:	rts
.store:	move.w	d0,(a0)+
	move.w	d3,(a0)+
	move.w	d1,(a0)+
	move.w	d2,(a0)
	rts

; the next event from the ring: D0 = the event, D1 = x, D2 = y, D3 = the button, carry
; clear; carry set if there's none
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
.none:	ori	#1,ccr
	rts

flushevents:
	move.w	rhead,rtail
	clr.w	drag
	move.w	#-1,rptid
	rts

; an event: D0 = 1 press, 2 release, 3 move; D1 = x, D2 = y, D3 = the button
mouseevent:
	cmp.w	#2,d0
	bne	.nr
	clr.w	drag			; a release: no drag, no button held
	move.w	#-1,rptid
	rts
.nr:	cmp.w	#3,d0
	bne	.press
	move.w	drag,d4			; a move: the drag goes on
	cmp.w	#1,d4
	beq	selmove
	cmp.w	#2,d4
	beq	sizemove
	rts
.press:	cmp.w	#4,d3			; the wheel
	beq	.wup
	cmp.w	#5,d3
	beq	.wdn
	bsr	hitbutton
	bcs	.area
	cmp.w	#1,d3
	bne	.r
	move.w	6(a1),d0		; a button: its control (held, it repeats)
	btst	#2,13(a1)
	beq	command
	move.w	d0,rptid
	move.w	#20,rptcnt
	move.w	#3,drag
	bra	command
.area:	tst.w	view
	bne	.sv
	cmp.w	#HEADY,d2		; the roll: the headings, the positions, the cells
	blo	.r
	cmp.w	#GRIDY-2,d2
	blo	headclick
	cmp.w	#GRIDY+NROWS*ROWH,d2
	bhs	.r
	cmp.w	#LABW,d1
	blo	labelclick
	cmp.w	#LABW+NVIS*TRKW,d1
	bhs	.r
	cmp.w	#1,d3
	beq	gridpress
	cmp.w	#3,d3
	beq	gridright
	rts
.sv:	cmp.w	#LISTY,d2		; the sounds view: the list
	blo	.r
	cmp.w	#LISTY+NROWS*ROWH,d2
	bhs	.r
	cmp.w	#1,d3
	beq	listclick
.r:	rts
.wup:	moveq	#-4,d0
	bra	wheel
.wdn:	moveq	#4,d0
	bra	wheel

; A1 = the button at D1, D2 (shown in this view), carry clear; carry set if none
hitbutton:
	movem.l	d0/d4,-(sp)
	moveq	#F_ROLL,d4
	tst.w	view
	beq	.v
	moveq	#F_SOUNDS,d4
.v:	lea	btns,a1
.b:	move.w	(a1),d0
	bmi	.none
	move.l	d2,-(sp)		; (shown: as drawn, the event's fields by the cursor's
	move.w	12(a1),d2		; track)
	bsr	inview
	movem.l	(sp)+,d2
	beq	.n
	move.w	(a1),d0
	cmp.w	d0,d1
	blt	.n
	add.w	4(a1),d0
	cmp.w	d0,d1
	bge	.n
	move.w	2(a1),d0
	cmp.w	d0,d2
	blt	.n
	add.w	#BTNH,d0
	cmp.w	d0,d2
	bge	.n
	movem.l	(sp)+,d0/d4
	andi	#$fe,ccr
	rts
.n:	lea	16(a1),a1
	bra	.b
.none:	movem.l	(sp)+,d0/d4
	ori	#1,ccr
	rts

; the wheel, D0 = -4 or 4: the roll scrolls (the sounds view: a page)
wheel:
	tst.w	view
	bne	.s
	add.w	d0,toprow
	bsr	clamptop
	bra	drawgrid
.s:	tst.w	d0
	bmi	c_pagel
	bra	c_pager

; D0 = the track, D1 = the row of the cell at x = D1, y = D2 (kept inside the roll)
gridcell:
	move.l	d2,-(sp)
	sub.w	#LABW,d1
	bpl	.x1
	moveq	#0,d1
.x1:	cmp.w	#NVIS*TRKW,d1
	blo	.x2
	move.w	#NVIS*TRKW-1,d1
.x2:	ext.l	d1
	divu	#TRKW,d1
	move.w	d1,d0
	add.w	trkleft,d0
	sub.w	#GRIDY,d2
	bpl	.y1
	moveq	#0,d2
.y1:	cmp.w	#NROWS*ROWH,d2
	blo	.y2
	move.w	#NROWS*ROWH-1,d2
.y2:	ext.l	d2
	divu	#ROWH,d2
	move.w	d2,d1
	add.w	toprow,d1
	cmp.w	nrows,d1
	blo	.r
	move.w	nrows,d1
	subq.w	#1,d1
.r:	move.l	(sp)+,d2
	rts

; a click on the tracks' headings: line 1 (the sound) chooses the track and shows the
; sounds; line 2 has M (mute) and S (solo)
headclick:
	sub.w	#LABW,d1
	bmi	.r
	ext.l	d1
	divu	#TRKW,d1
	cmp.w	#NVIS,d1
	bhs	.r
	move.w	d1,d0
	add.w	trkleft,d0		; D0: the track
	bmi	.glob
	swap	d1			; D1: the x in its column
	cmp.w	#HEADY+10,d2
	blo	.name
	cmp.w	#2,d1
	blo	.r
	cmp.w	#13,d1
	blo	.mute
	cmp.w	#15,d1
	blo	.r
	cmp.w	#26,d1
	bhs	.r
	move.l	solo,d1
	bchg	d0,d1
	move.l	d1,solo
	bra	.ms
.mute:	move.l	mute,d1
	bchg	d0,d1
	move.l	d1,mute
.ms:	bsr	setmutes
	bra	drawheader
.glob:	move.w	d0,curtrk		; (the global track: the cursor there)
	clr.w	selon
	bsr	pickup
	bra	showroll
.name:	move.w	d0,curtrk
	lea	trksnd,a0
	moveq	#0,d1
	move.b	(a0,d0.w),d1
	move.w	d1,palsel
	move.w	#1,view
	clr.w	selon
	bsr	drawall
	lea	s_choose(pc),a0
	bra	message
.r:	rts

; a click on the rows' positions: playing goes on from there
labelclick:
	sub.w	#GRIDY,d2
	ext.l	d2
	divu	#ROWH,d2
	add.w	toprow,d2
	cmp.w	nrows,d2
	bhs	.r
	move.w	d2,d0
	mulu	slot,d0
	bra	setpos
.r:	rts

; the left button on a cell: the cursor there and a selection begun (a drag makes it);
; on the bottom of an event's bar, its end is taken: a drag sets its length
gridpress:
	move.w	d2,d5			; D5: the y
	bsr	gridcell
	move.w	d0,d6			; D6: the track, D7: the row
	move.w	d1,d7
	tst.w	d6			; (the global track's events have no length)
	bmi	.sel
	; the event whose bar ends near: the last one starting before the pulse 4 pixels down
	move.w	d5,d0
	addq.w	#4,d0
	bsr	ypulse
	move.w	d0,d1
	cmp.w	songp+2,d1
	blo	.p
	move.w	songp+2,d1
.p:	tst.w	d1
	beq	.sel
	subq.w	#1,d1
	move.w	d6,d0
	bsr	findback
	bcs	.sel
	move.w	d1,d3			; D3: its start
	bsr	evend			; D2: its end
	move.w	toprow,d0
	mulu	slot,d0
	cmp.w	d0,d2			; (an end above the roll: no)
	blo	.sel
	move.w	d2,d0
	bsr	pixely			; its bar's bottom: y1 - 4 .. y1 - 1
	cmp.w	d0,d5
	bge	.sel
	subq.w	#4,d0
	cmp.w	d0,d5
	blt	.sel
	move.w	d6,grabtrk		; taken
	move.w	d3,grabq
	move.w	#2,drag
	move.w	d6,d0
	moveq	#1,d1
	move.w	d3,d2
	moveq	#1,d3
	bsr	pushundo
	move.w	d6,curtrk
	moveq	#0,d0
	move.w	grabq,d0
	divu	slot,d0
	move.w	d0,currow
	clr.w	selon
	bsr	pickup
	bra	showroll
.sel:	move.w	d6,curtrk		; the cursor, and a selection's anchor
	move.w	d7,currow
	move.w	d6,selat
	move.w	d7,selar
	move.w	d6,selbt
	move.w	d7,selbr
	clr.w	selon
	move.w	#1,drag
	bsr	pickup
	bra	showroll

; a move while selecting: the selection to the cell under the pointer (the roll scrolls at
; its edges)
selmove:
	moveq	#0,d4			; D4: scrolled
	cmp.w	#GRIDY,d2
	bge	.d
	tst.w	toprow
	beq	.d
	subq.w	#1,toprow
	moveq	#1,d4
.d:	cmp.w	#GRIDY+NROWS*ROWH,d2
	blt	.l
	move.w	toprow,d0
	add.w	#NROWS,d0
	cmp.w	nrows,d0
	bhs	.l
	addq.w	#1,toprow
	moveq	#1,d4
.l:	cmp.w	#LABW,d1
	bge	.rt
	cmp.w	#-1,trkleft		; (the global track at the left)
	beq	.rt
	subq.w	#1,trkleft
	moveq	#1,d4
.rt:	cmp.w	#LABW+NVIS*TRKW,d1
	blt	.c
	cmp.w	#NTRK-NVIS,trkleft
	bge	.c
	addq.w	#1,trkleft
	moveq	#1,d4
.c:	bsr	gridcell
	tst.w	d4
	bne	.new
	cmp.w	selbt,d0
	bne	.new
	cmp.w	selbr,d1
	beq	.r
.new:	move.w	d0,selbt
	move.w	d1,selbr
	move.w	d0,curtrk
	move.w	d1,currow
	clr.w	selon
	cmp.w	selat,d0
	bne	.on
	cmp.w	selar,d1
	beq	.show
.on:	move.w	#1,selon
.show:	bsr	pickup
	bra	showroll
.r:	rts

; a move while an event's end is held: its length to the pulse under the pointer
sizemove:
	cmp.w	#GRIDY,d2
	bge	.y1
	move.w	#GRIDY,d2
.y1:	cmp.w	#GRIDY+NROWS*ROWH,d2
	ble	.y2
	move.w	#GRIDY+NROWS*ROWH,d2
.y2:	move.w	d2,d0			; the end: the pulse at the pixel below, rounded
	addq.w	#1,d0
	bsr	ypulser
	sub.w	grabq,d0
	bgt	.l1
	moveq	#1,d0
.l1:	move.w	grabtrk,d1
	exg	d0,d1
	move.w	d1,-(sp)
	move.w	grabq,d1
	bsr	celladdr
	move.l	d0,a0
	move.w	(sp)+,d1
	cmp.w	CE_LEN(a0),d1
	beq	.r
	move.w	d1,CE_LEN(a0)
	move.w	d1,dcell+CE_LEN
	move.w	#1,dirty
	bsr	drawgrid
	bra	drawevbar
.r:	rts

; the right button on a cell: its event deleted, or (none there) a new one made from the
; event's fields
gridright:
	bsr	gridcell
	move.w	d0,curtrk
	move.w	d1,currow
	clr.w	selon
	move.w	d1,d7
	mulu	slot,d7			; D7: the row's first pulse
	move.w	d7,d1
	move.w	slot,d2
	bsr	findev
	bcs	.new
	move.w	d1,d2			; delete it
	move.w	d0,-(sp)
	moveq	#1,d1
	moveq	#1,d3
	bsr	pushundo
	move.w	(sp)+,d0
	move.w	d2,d1
	move.w	d0,-(sp)
	bsr	celladdr
	move.l	d0,a0
	clr.l	(a0)+
	clr.l	(a0)
	move.w	(sp)+,d0
	tst.w	d0
	bpl	.done
	bsr	gchanged
	bra	.done
.new:	move.w	d7,d1
	tst.w	d0
	bmi	.gnew
	move.b	dcell+CE_NOTE,d2	; (a note: the one the fields show)
	bsr	putevent
	bra	.done
.gnew:	bsr	putgev
.done:	move.w	#1,dirty
	bra	showroll

; a click on the sounds view's list: that sound chosen and tried
listclick:
	sub.w	#LISTY,d2
	ext.l	d2
	divu	#ROWH,d2
	move.w	palsel,d0
	and.w	#$f0,d0
	add.w	d2,d0
	move.w	d0,palsel
	bsr	drawsounds
	bra	c_splay

; ---- keys -------------------------------------------------------------------------------

; Z clear if the key with HID code D1 is held (never, if the console has no key map)
held:
	movem.l	d0-d1/a0,-(sp)
	tst.b	IO_KEYMAP_OK
	bpl	.no
	lea	IO_KEYMAP,a0
	move.w	d1,d0
	lsr.w	#3,d0
	and.w	#7,d1
	btst	d1,(a0,d0.w)
	eori	#4,ccr			; (Z clear: held)
	movem.l	(sp)+,d0-d1/a0
	rts
.no:	movem.l	(sp)+,d0-d1/a0
	ori	#4,ccr
	rts

; Z clear if a Shift key is held
shifted:
	move.l	d1,-(sp)
	move.w	#$e1,d1
	bsr	held
	bne	.r
	move.w	#$e5,d1
	bsr	held
.r:	movem.l	(sp)+,d1		; (movem: the flags stay)
	rts

; a key D0. The codes the consoles share are told apart by the key map: 8 is Backspace or
; Left, 9 Tab or Up (the consoles send Tab as 21, Ctrl-U), 3 Page Down or Ctrl-C, 18 Page
; Up or Ctrl-R, 22 Insert or Ctrl-V
keycmd:
	cmp.b	#27,d0
	beq	k_esc
	cmp.b	#13,d0
	beq	k_return
	cmp.b	#' ',d0
	bne	.k8
	moveq	#B_TOGGLE,d0
	bra	command
.k8:	cmp.b	#8,d0
	bne	.k9
	moveq	#$2a,d1
	bsr	held
	bne	k_delete
	moveq	#-1,d0
	moveq	#0,d1
	bra	k_move
.k9:	cmp.b	#$15,d0			; (the consoles send the Tab key as Ctrl-U)
	beq	.tab
	cmp.b	#9,d0
	bne	.k10
	moveq	#$2b,d1
	bsr	held
	beq	.up
.tab:	moveq	#1,d0			; Tab: the next track
	moveq	#0,d1
	bra	k_move
.up:	moveq	#0,d0
	moveq	#-1,d1
	bra	k_move
.k10:	cmp.b	#10,d0
	bne	.k11
	moveq	#0,d0
	moveq	#1,d1
	bra	k_move
.k11:	cmp.b	#11,d0
	bne	.k18
	moveq	#1,d0
	moveq	#0,d1
	bra	k_move
.k18:	cmp.b	#18,d0
	bne	.k3
	moveq	#$4b,d1
	bsr	held
	beq	.r
	moveq	#0,d0
	moveq	#-NROWS,d1
	bra	k_move
.k3:	cmp.b	#3,d0
	bne	.k22
	moveq	#$4e,d1
	bsr	held
	bne	.pgdn
	moveq	#B_COPY,d0
	bra	command
.pgdn:	moveq	#0,d0
	moveq	#NROWS,d1
	bra	k_move
.k22:	cmp.b	#22,d0
	bne	.k127
	moveq	#$49,d1
	bsr	held
	bne	.r
	moveq	#B_PASTE,d0
	bra	command
.k127:	cmp.b	#127,d0
	beq	k_delete
	lea	ctrlkeys(pc),a0		; Ctrl and the other keys with a control
.c:	move.b	(a0)+,d1
	beq	.notes
	move.b	(a0)+,d2
	cmp.b	d1,d0
	bne	.c
	moveq	#0,d0
	move.b	d2,d0
	bra	command
.notes:	bsr	upper			; a note: the piano keys
	lea	piano(pc),a0
.n:	move.b	(a0)+,d1
	beq	.r
	move.b	(a0)+,d2
	cmp.b	d1,d0
	bne	.n
	moveq	#0,d0
	move.b	d2,d0
	bra	k_note
.r:	rts

; Escape: the selection off; or the roll again (from the sounds); or stop
k_esc:
	tst.w	selon
	beq	.v
	clr.w	selon
	bra	showroll
.v:	tst.w	view
	beq	.s
	clr.w	view
	bra	drawall
.s:	moveq	#B_STOP,d0
	bra	command

; Return: the sounds view: the sound chosen for the cursor's track; the roll: play from the
; cursor
k_return:
	moveq	#B_ASSIGN,d0
	tst.w	view
	bne	command
	moveq	#B_FROMCUR,d0
	bra	command

; Delete, Backspace: the selection's events, or the cursor's (the sounds view: the sound)
k_delete:
	moveq	#B_SCLEAR,d0
	tst.w	view
	bne	command
	moveq	#B_DELETE,d0
	bra	command

; an arrow: the cursor D0 tracks and D1 rows on (with Shift, the selection with it). The
; sounds view: the sound chosen, up and down
k_move:
	tst.w	view
	beq	.roll
	add.w	palsel,d1
	bpl	.s1
	moveq	#0,d1
.s1:	cmp.w	#255,d1
	bls	.s2
	move.w	#255,d1
.s2:	move.w	d1,palsel
	bra	drawsounds
.roll:	add.w	curtrk,d0
	cmp.w	#-1,d0			; (-1: the global track)
	bge	.t1
	moveq	#-1,d0
.t1:	cmp.w	#NTRK,d0
	blt	.t2
	moveq	#NTRK-1,d0
.t2:	add.w	currow,d1
	bpl	.r1
	moveq	#0,d1
.r1:	cmp.w	nrows,d1
	blo	.r2
	move.w	nrows,d1
	subq.w	#1,d1
.r2:	bsr	shifted
	beq	.nosel
	tst.w	selon
	bne	.ext
	move.w	curtrk,selat		; (the selection starts at the cursor)
	move.w	currow,selar
	move.w	#1,selon
.ext:	move.w	d0,selbt
	move.w	d1,selbr
	bra	.cur
.nosel:	clr.w	selon
.cur:	move.w	d0,curtrk
	move.w	d1,currow
	bsr	scrollto
	bsr	pickup
	bra	showroll

; a piano key: D0 semitones above C of the octave chosen. The roll: an event there, made
; from the fields with this note, and the cursor STEP rows down; the sounds view: the
; chosen sound tried at the note
k_note:
	move.w	octave,d1
	addq.w	#1,d1
	mulu	#12,d1
	add.w	d1,d0
	cmp.w	#12,d0
	bhs	.n1
	moveq	#12,d0
.n1:	cmp.w	#127,d0
	bls	.n2
	moveq	#127,d0
.n2:	move.b	d0,dcell+CE_NOTE
	tst.w	view
	bne	c_splay
	move.w	d0,d2
	move.w	curtrk,d0
	move.w	currow,d1
	mulu	slot,d1
	tst.w	d0
	bmi	.g
	bsr	putevent
	bra	.on
.g:	bsr	putgev			; (the global track: the fields' tempo and swing)
.on:	move.w	currow,d0		; the cursor on
	add.w	step,d0
	cmp.w	nrows,d0
	blo	.c
	move.w	nrows,d0
	subq.w	#1,d0
.c:	move.w	d0,currow
	clr.w	selon
	move.w	#1,dirty
	bsr	scrollto
	bra	showroll

; a new event on track D0 at pulse D1: the fields' event with note D2.B; tried at once
putevent:
	movem.l	d0-d3/a0-a1,-(sp)
	move.w	d1,d2
	moveq	#1,d1
	moveq	#1,d3
	bsr	pushundo
	move.w	d2,d1
	move.w	d0,-(sp)
	bsr	celladdr
	move.l	d0,a0
	move.w	(sp)+,d0
	lea	dcell,a1
	move.l	(a1),(a0)
	move.l	4(a1),4(a0)
	move.b	11(sp),CE_NOTE(a0)	; (D2.B, as it was saved; D0.W pushed above it)
	bsr	trycell
	movem.l	(sp)+,d0-d3/a0-a1
	rts

; a new event on the global track at pulse D1: the global fields' (a tempo, if they're
; both off)
putgev:
	movem.l	d0-d3/a0,-(sp)
	move.w	d1,d2
	moveq	#-1,d0
	moveq	#1,d1
	moveq	#1,d3
	bsr	pushundo
	move.w	d2,d1
	bsr	celladdr
	move.l	d0,a0
	tst.b	dgcell
	bne	.c
	bset	#0,dgcell
	move.w	bpm,dgcell+GC_TEMPO
.c:	move.l	dgcell,(a0)
	move.l	dgcell+4,4(a0)
	bsr	gchanged
	movem.l	(sp)+,d0-d3/a0
	rts

; ---- commands ---------------------------------------------------------------------------

; control D0
command:
	cmp.w	#NCMDS,d0
	bhs	.r
	lsl.w	#2,d0
	lea	cmdtab,a0
	move.l	(a0,d0.w),a0
	jmp	(a0)
.r:	rts

c_new:
	bsr	asklose
	bcs	.r
	bsr	stopplay
	bsr	initsong
	bsr	settempo
	bsr	setmix
	bsr	setmutes
	bsr	pos0
	bsr	drawall
	lea	s_newsong(pc),a0
	bra	message
.r:	rts

c_load:
	bsr	asklose
	bcs	.r
	lea	songname,a1
	bsr	askname
	bcs	.r
	bsr	stopplay
	bsr	loadfile
.r:	rts

c_save:
	bsr	savewarn
	bcs	.r
	lea	songname,a1
	bsr	askname
	bcs	.r
	bra	savesong
.r:	rts

c_view:
	tst.w	curtrk			; (the sounds view: a sound track's cursor)
	bpl	.v
	clr.w	curtrk
.v:	eor.w	#1,view
	clr.w	selon
	bra	drawall

c_quit:
	lea	s_quit(pc),a0
	tst.w	dirty
	beq	.a
	lea	s_quitlose(pc),a0
.a:	bsr	askyn
	bcs	.r
	move.b	#1,quitreq
.r:	rts

; playing: PLAY goes on from the position; PAUSE stops there (or goes on); STOP stops and
; goes back to the start; REW and FF move a measure
c_play:
	tst.w	playing
	bne	.r
	move.w	#1,playing
	move.b	#$80,IO_TEMPO_STARTSTOP
	bra	drawtransport
.r:	rts

c_toggle:
c_pause:
	tst.w	playing
	beq	c_play
stopplay:
	clr.b	IO_TEMPO_STARTSTOP
	clr.w	playing
	bsr	silence
	bra	drawtransport

c_stop:
	bsr	stopplay
	bra	pos0

c_fromcur:
	move.w	currow,d0
	mulu	slot,d0
	bsr	setpos
	bra	c_play

c_rew:
	bsr	curpulse		; the measure's start, or (near it) the one before
	and.l	#$ffff,d0
	divu	mlen,d0
	move.l	d0,d1
	swap	d1
	cmp.w	#PPQ/2,d1
	bhs	.m
	subq.w	#1,d0
	bpl	.m
	moveq	#0,d0
.m:	mulu	mlen,d0
	bra	setpos

c_ff:
	bsr	curpulse		; the next measure's start (if there is one)
	and.l	#$ffff,d0
	divu	mlen,d0
	addq.w	#1,d0
	cmp.w	bars,d0
	bhs	.r
	mulu	mlen,d0
	bra	setpos
.r:	rts

c_loop:
	eor.w	#1,loopon
	bra	drawtransport

; the settings: the word at A0 plus D1, kept within D2 .. D3; D4 nonzero if it changed
bump:
	move.w	(a0),d0
	add.w	d1,d0
	cmp.w	d2,d0
	bge	.1
	move.w	d2,d0
.1:	cmp.w	d3,d0
	ble	.2
	move.w	d3,d0
.2:	moveq	#0,d4
	cmp.w	(a0),d0
	beq	.r
	move.w	d0,(a0)
	moveq	#1,d4
.r:	rts

c_octm:	moveq	#-1,d1
	bra	c_oct
c_octp:	moveq	#1,d1
c_oct:	lea	octave,a0
	moveq	#0,d2
	moveq	#8,d3
	bsr	bump
	bra	drawvalues

c_stepm: moveq	#-1,d1
	bra	c_step
c_stepp: moveq	#1,d1
c_step:	lea	step,a0
	moveq	#0,d2
	moveq	#16,d3
	bsr	bump
	bra	drawvalues

c_tempom: moveq	#-1,d1
	bra	c_tempo
c_tempop: moveq	#1,d1
c_tempo: lea	bpm,a0
	moveq	#32,d2
	move.w	#287,d3
	bsr	bump
	bsr	settempo
	tst.w	d4
	beq	.r
	move.w	#1,dirty
.r:	bra	drawvalues

c_swingm: moveq	#-1,d1
	bra	c_swing
c_swingp: moveq	#1,d1
c_swing: lea	swing,a0
	moveq	#50,d2
	moveq	#75,d3
	bsr	bump
	bsr	settempo
	tst.w	d4
	beq	.r
	move.w	#1,dirty
.r:	bra	drawvalues

c_mixm:	moveq	#1,d1			; (less: a bigger divisor)
	bra	c_mix
c_mixp:	moveq	#-1,d1
c_mix:	lea	mix,a0
	moveq	#0,d2
	moveq	#5,d3
	bsr	bump
	bsr	setmix
	tst.w	d4
	beq	.r
	move.w	#1,dirty
.r:	bra	drawvalues

c_qpmm:	moveq	#-1,d1
	bra	c_qpm
c_qpmp:	moveq	#1,d1
c_qpm:	lea	qpm,a0
	moveq	#1,d2
	moveq	#32,d3
	bsr	bump
	tst.w	d4
	beq	.r
	bsr	settempo
	bra	c_song
.r:	rts

c_barsm: moveq	#-1,d1
	bra	c_bars
c_barsp: moveq	#1,d1
c_bars:	lea	bars,a0
	moveq	#1,d2
	move.w	maxbars,d3
	bsr	bump
	tst.w	d4
	beq	c_songr
; the song's shape changed: what follows from it, and the screen (the sounds view shows
; the room left)
c_song:	bsr	derive
	clr.w	selon
	bsr	clamptop
	move.w	#1,dirty
	bsr	drawvalues
	tst.w	view
	beq	drawgrid
	bra	drawsounds
c_songr: rts

c_rollm: moveq	#-1,d1
	bra	c_roll
c_rollp: moveq	#1,d1
c_roll:	move.w	slot,d5			; (the old slot: the cursor stays at its pulse)
	move.w	currow,d6
	move.w	toprow,d7
	lea	roll,a0
	moveq	#0,d2
	moveq	#6,d3
	bsr	bump
	tst.w	d4
	beq	.r
	bsr	derive
	mulu	d5,d6
	divu	slot,d6
	move.w	d6,currow
	mulu	d5,d7
	divu	slot,d7
	move.w	d7,toprow
	bra	c_song
.r:	rts

; the event's fields: the selection's events, or the cursor's (and the fields new events
; are made from)
c_notem: moveq	#0,d0
	moveq	#-1,d1
	bra	fieldchange
c_notep: moveq	#0,d0
	moveq	#1,d1
	bra	fieldchange
c_volm:	moveq	#1,d0
	moveq	#-1,d1
	bra	fieldchange
c_volp:	moveq	#1,d0
	moveq	#1,d1
	bra	fieldchange
c_panm:	moveq	#2,d0
	moveq	#-1,d1
	bra	fieldchange
c_panp:	moveq	#2,d0
	moveq	#1,d1
	bra	fieldchange
c_filtm: moveq	#3,d0
	moveq	#-1,d1
	bra	fieldchange
c_filtp: moveq	#3,d0
	moveq	#1,d1
	bra	fieldchange
c_lenmm: moveq	#4,d0
	move.w	slot,d1
	neg.w	d1
	bra	fieldchange
c_lenm:	moveq	#4,d0
	moveq	#-1,d1
	bra	fieldchange
c_lenp:	moveq	#4,d0
	moveq	#1,d1
	bra	fieldchange
c_lenpp: moveq	#4,d0
	move.w	slot,d1
	bra	fieldchange
c_endt:	moveq	#5,d0
	moveq	#1,d1
	bra	fieldchange

; < and >: 8 tracks on; left of tracks 1-8, the global track (with tracks 1-7)
c_trkl:	tst.w	trkleft
	bmi	.r
	bne	.p
	move.w	#-1,trkleft
	bra	showroll
.p:	moveq	#-NVIS,d0
	bra	c_trk
.r:	rts
c_trkr:	tst.w	trkleft
	bpl	.p
	clr.w	trkleft
	bra	showroll
.p:	moveq	#NVIS,d0
c_trk:	add.w	trkleft,d0
	bpl	.1
	moveq	#0,d0
.1:	cmp.w	#NTRK-NVIS,d0
	bls	.2
	moveq	#NTRK-NVIS,d0
.2:	move.w	d0,trkleft
	bra	showroll

; ---- the sounds view's commands

c_pagel: moveq	#-16,d0
	bra	c_page
c_pager: moveq	#16,d0
c_page:	add.w	palsel,d0
	bmi	.r
	cmp.w	#256,d0
	bhs	.r
	move.w	d0,palsel
	bra	drawsounds
.r:	rts

; A3 = the chosen sound's palette entry
palp:
	move.l	d0,-(sp)
	move.w	palsel,d0
	lsl.w	#6,d0
	lea	PAL,a3
	adda.w	d0,a3
	move.l	(sp)+,d0
	rts

; the chosen sound tried at the fields' note (its root note, from a click)
c_splay:
	bsr	palp
	lea	trycellb,a0
	move.b	dcell+CE_NOTE,(a0)
	move.b	#80,CE_VOL(a0)
	clr.b	CE_PAN(a0)
	clr.b	CE_FILT(a0)
	move.w	curtrk,d0
	bra	trynote

c_assign:
	move.w	curtrk,d0
	lea	trksnd,a0
	move.b	palsel+1,(a0,d0.w)
	move.w	#1,dirty
	bsr	drawsounds
	lea	s_assigned(pc),a0
	bra	message

c_rootm: moveq	#-1,d1
	bra	c_root
c_rootp: moveq	#1,d1
c_root:	bsr	palp
	tst.l	PE_BASE(a3)
	beq	.r
	moveq	#0,d0
	move.b	PE_ROOT(a3),d0
	add.w	d1,d0
	cmp.w	#127,d0
	bhi	.r
	move.b	d0,PE_ROOT(a3)
	move.w	#1,dirty
	bra	drawsounds
.r:	rts

c_srate:
	bsr	palp
	tst.l	PE_BASE(a3)
	beq	.r
	lea	s_askrate(pc),a0
	moveq	#0,d0
	move.w	PE_RATE(a3),d0
	bsr	asknum
	bcs	.r
	cmp.l	#1000,d0
	blo	badnum
	cmp.l	#28000,d0
	bhi	badnum
	move.w	d0,PE_RATE(a3)
	move.w	#1,dirty
	bra	drawsounds
.r:	rts

c_sclear:
	bsr	palp
	tst.l	PE_BASE(a3)
	beq	.r
	lea	s_askclear(pc),a0
	bsr	askyn
	bcs	.r
	bsr	silence
	clr.l	PE_BASE(a3)		; (its samples' room is taken back when it's needed)
	clr.b	PE_NAME(a3)
	move.w	#1,dirty
	bra	drawsounds
.r:	rts

c_sload:
	lea	s_empty0(pc),a1
	bsr	askname
	bcs	.r
	move.w	palsel,d0		; into the chosen entry (or the first free one after it)
	bsr	freeentry
	bcs	palfull
	move.w	d0,palsel
	bsr	loadsnd
	bcs	.r
	move.w	#1,dirty
	bsr	drawsounds
	lea	s_loaded(pc),a0
	bra	message
.r:	rts

; SAVE FILE: the chosen sound as an SND file by itself (its name offered as the file's)
c_ssave:
	move.w	palsel,d0
	lsl.w	#6,d0
	lea	PAL,a3
	adda.w	d0,a3
	tst.l	PE_BASE(a3)
	beq	.none
	bsr	sndname			; strbuf: a file name from its name
	lea	strbuf,a1
	bsr	askname
	bcs	.r
	bsr	savesnd
	bcs	.r
	lea	s_sndsaved(pc),a0
	bra	message
.none:	lea	s_nosnd(pc),a0
	bra	message
.r:	rts

c_sdir:
	lea	s_askdir(pc),a0
	lea	dirname,a1
	moveq	#64,d0
	moveq	#0,d1
	bsr	prompt
	bcs	.r
	bsr	loaddir
	move.w	#1,dirty
	bra	drawsounds
.r:	rts

; ---- the grid ---------------------------------------------------------------------------

; D0.L = the address of track D0.W's cell at pulse D1.W
celladdr:
	tst.w	d0
	bmi	.g
	move.l	d1,-(sp)
	and.l	#$ffff,d1
	lsl.l	#8,d1
	and.l	#$ffff,d0
	lsl.w	#3,d0
	add.l	d1,d0
	add.l	#GRID,d0
	move.l	(sp)+,d1
	rts
.g:	moveq	#0,d0			; (the global track's)
	move.w	d1,d0
	lsl.l	#3,d0
	add.l	#GLOB,d0
	rts

; D3.L = from one cell of track D0 to the next pulse's (the global track: 8)
cstride:
	move.l	#ROWSZ,d3
	tst.w	d0
	bpl	.r
	moveq	#8,d3
.r:	rts

; the first event on track D0 from pulse D1, D2 pulses: carry clear, D1 = its pulse, A0 =
; its cell; carry set if there's none
findev:
	movem.l	d0/d2-d3,-(sp)
	tst.w	d2
	beq	.none
	bsr	cstride
	bsr	celladdr
	move.l	d0,a0
	subq.w	#1,d2
.l:	tst.b	(a0)
	bne	.found
	adda.l	d3,a0
	addq.w	#1,d1
	dbra	d2,.l
.none:	movem.l	(sp)+,d0/d2-d3
	ori	#1,ccr
	rts
.found:	movem.l	(sp)+,d0/d2-d3
	andi	#$fe,ccr
	rts

; the last event on track D0 at pulse D1 or before (at most MAXSCAN back): carry clear, D1 =
; its pulse, A0 = its cell; carry set if there's none
findback:
	movem.l	d0/d2-d3,-(sp)
	bsr	cstride
	bsr	celladdr
	move.l	d0,a0
	move.w	#MAXSCAN-1,d2
.l:	tst.b	(a0)
	bne	.found
	tst.w	d1
	beq	.none
	suba.l	d3,a0
	subq.w	#1,d1
	dbra	d2,.l
.none:	movem.l	(sp)+,d0/d2-d3
	ori	#1,ccr
	rts
.found:	movem.l	(sp)+,d0/d2-d3
	andi	#$fe,ccr
	rts

; D2.W = where the event at A0 (pulse D1) stops sounding: its length on, or the next event
; on its track, or the song's end, whichever is first
evend:
	movem.l	d1/d3/a0,-(sp)
	moveq	#0,d2
	move.w	d1,d2
	moveq	#0,d3
	move.w	CE_LEN(a0),d3
	add.l	d3,d2
	cmp.l	songp,d2
	bls	.s
	move.l	songp,d2
.s:	move.w	d2,d3			; the cells between
	sub.w	d1,d3
	subq.w	#2,d3
	bmi	.r
.l:	lea	ROWSZ(a0),a0
	addq.w	#1,d1
	tst.b	(a0)
	bne	.cut
	dbra	d3,.l
	bra	.r
.cut:	move.w	d1,d2
.r:	movem.l	(sp)+,d1/d3/a0
	rts

; D0.W = the pulse at y = D0 in the roll (ypulser: rounded to the nearest)
ypulse:
	movem.l	d1-d2,-(sp)
	moveq	#0,d2
	bra	ypul
ypulser:
	movem.l	d1-d2,-(sp)
	moveq	#ROWH/2,d2
ypul:	sub.w	#GRIDY,d0
	bpl	.1
	moveq	#0,d0
.1:	mulu	slot,d0
	add.l	d2,d0
	divu	#ROWH,d0
	move.w	toprow,d1
	mulu	slot,d1
	add.w	d1,d0
	movem.l	(sp)+,d1-d2
	rts

; D0.W = the y of pulse D0 (at or below the roll's top)
pixely:
	move.l	d1,-(sp)
	move.w	toprow,d1
	mulu	slot,d1
	sub.w	d1,d0
	move.w	slot,d1			; (no further than just below the roll)
	mulu	#NROWS+1,d1
	cmp.w	d1,d0
	bls	.1
	move.w	d1,d0
.1:	mulu	#ROWH,d0
	divu	slot,d0
	add.w	#GRIDY,d0
	move.l	(sp)+,d1
	rts

; the roll scrolled so the cursor shows
scrollto:
	move.l	d0,-(sp)
	move.w	currow,d0
	cmp.w	toprow,d0
	bhs	.1
	move.w	d0,toprow
.1:	sub.w	#NROWS-1,d0
	bmi	.2
	cmp.w	toprow,d0
	bls	.2
	move.w	d0,toprow
.2:	move.w	curtrk,d0
	cmp.w	trkleft,d0
	bge	.3
	move.w	d0,trkleft
.3:	subq.w	#NVIS-1,d0
	bmi	.4
	cmp.w	trkleft,d0
	ble	.4
	move.w	d0,trkleft
.4:	move.l	(sp)+,d0
	bra	clamptop

; the roll's top row kept within the song (the last rows at the bottom at most)
clamptop:
	move.l	d0,-(sp)
	move.w	nrows,d0
	sub.w	#NROWS,d0
	bpl	.1
	moveq	#0,d0
.1:	tst.w	toprow
	bpl	.2
	clr.w	toprow
.2:	cmp.w	toprow,d0
	bge	.3
	move.w	d0,toprow
.3:	move.l	(sp)+,d0
	rts

; the cursor on an event: the fields show it (and new events are made from it)
pickup:
	movem.l	d0-d2/a0,-(sp)
	move.w	curtrk,d0
	move.w	currow,d1
	mulu	slot,d1
	move.w	slot,d2
	bsr	findev
	bcs	.r
	tst.w	d0
	bmi	.g
	move.l	(a0),dcell
	move.l	4(a0),dcell+4
	bra	.r
.g:	move.l	(a0),dgcell		; (the global track's fields)
	move.l	4(a0),dgcell+4
.r:	movem.l	(sp)+,d0-d2/a0
	rts

; what an edit works on: the selection, or the cursor's cell. D0 = the first track, D1 =
; the tracks, D2 = the first pulse, D3 = the pulses (0: none, past the song's end)
editrect:
	tst.w	selon
	beq	.cur
	move.w	selat,d0
	move.w	selbt,d1
	cmp.w	d1,d0
	ble	.1
	exg	d0,d1
.1:	sub.w	d0,d1
	addq.w	#1,d1
	move.w	selar,d2
	move.w	selbr,d3
	cmp.w	d3,d2
	bls	.2
	exg	d2,d3
.2:	sub.w	d2,d3
	addq.w	#1,d3
	mulu	slot,d2
	mulu	slot,d3
	bra	.clip
.cur:	move.w	curtrk,d0
	moveq	#1,d1
	move.w	currow,d2
	mulu	slot,d2
	move.w	slot,d3
.clip:	move.l	d4,-(sp)
	move.w	songp+2,d4
	sub.w	d2,d4
	bpl	.3
	moveq	#0,d4
.3:	cmp.w	d4,d3
	bls	.4
	move.w	d4,d3
.4:	move.l	(sp)+,d4
	rts

; the screen after an edit (the roll view)
showroll:
	tst.w	view
	bne	.r
	bsr	drawheader
	bsr	drawgrid
	bra	drawevbar
.r:	rts

; ---- undo -------------------------------------------------------------------------------

; the undo history empty (its records start above the grid's kept cells)
resetundo:
	move.l	gridkeep,undobase
	move.l	gridkeep,undocur
	move.l	gridkeep,undotop
	rts

; the grid as long as the song (gridhi: its end). The cells it takes that weren't the
; grid's are cleared (gridkeep: the end of what's still the grid's, from a longer song);
; undo records and the clipboard there are gone
setgrid:
	movem.l	d0-d2,-(sp)
	move.l	songp,d0
	lsl.l	#8,d0
	add.l	#GRID,d0
	move.l	d0,gridhi
	move.l	gridkeep,d1
	cmp.l	d1,d0
	bls	.k
	move.l	d0,gridkeep
	exg	d0,d1
	sub.l	d0,d1
	moveq	#0,d2
	bsr	dmafill
.k:	move.l	gridkeep,d0
	cmp.l	undobase,d0
	bls	.u
	bsr	resetundo
.u:	tst.w	clipok
	beq	.r
	cmp.l	clipaddr,d0
	bls	.r
	clr.w	clipok
.r:	movem.l	(sp)+,d0-d2
	rts

; the sounds will reach down to D0 (at or above gridhi): what's there is taken (cells kept
; from a longer song, the undo records, the clipboard)
claim:
	move.l	d1,-(sp)
	cmp.l	gridkeep,d0
	bhs	.1
	move.l	gridhi,gridkeep
.1:	cmp.l	undotop,d0
	bhs	.2
	bsr	resetundo
.2:	tst.w	clipok
	beq	.3
	bsr	clipend
	cmp.l	d0,d1
	bls	.3
	clr.w	clipok
.3:	move.l	(sp)+,d1
	rts

; D1 = the clipboard's end
clipend:
	move.w	clipnt,d1
	mulu	clipnp,d1
	lsl.l	#3,d1
	add.l	clipaddr,d1
	rts

; tracks D0 .. D0 + D1 - 1 (D0 -1: the global track first), pulses D2 .. D2 + D3 - 1, to
; A0 (A0 moves past them): the global track's cells first (D3 of them), then the tracks'
; (D3 rows); the clipboard and the undo records hold them so
rectout:
	movem.l	d0-d5,-(sp)
	tst.w	d0
	bpl	.t
	movem.l	d1-d2,-(sp)
	moveq	#0,d0
	move.w	d2,d0
	lsl.l	#3,d0
	add.l	#GLOB,d0
	moveq	#0,d1
	move.w	d3,d1
	lsl.l	#3,d1
	move.l	a0,d2
	bsr	dmacopy
	adda.l	d1,a0
	movem.l	(sp)+,d1-d2
	moveq	#0,d0
	subq.w	#1,d1
	beq	.r
.t:	move.w	d1,d5
	lsl.w	#3,d5
	ext.l	d5
	move.w	d2,d1
	bsr	celladdr
	bsr	rowsout
.r:	movem.l	(sp)+,d0-d5
	rts

; the cells of rectout's D0 .. D3 cleared
rectclear:
	movem.l	d0-d7,-(sp)
	tst.w	d0
	bpl	.t
	movem.l	d1-d2,-(sp)
	moveq	#0,d0
	move.w	d2,d0
	lsl.l	#3,d0
	add.l	#GLOB,d0
	moveq	#0,d1
	move.w	d3,d1
	lsl.l	#3,d1
	moveq	#0,d2
	bsr	dmafill
	movem.l	(sp)+,d1-d2
	moveq	#0,d0
	subq.w	#1,d1
	beq	.r
.t:	move.w	d1,d5			; D5: a row's bytes
	lsl.w	#3,d5
	ext.l	d5
	move.w	d2,d1
	bsr	celladdr
	moveq	#0,d2
	cmp.w	#ROWSZ,d5		; (whole rows: at once)
	bne	.rows
	moveq	#0,d1
	move.w	d3,d1
	lsl.l	#8,d1
	bsr	dmafill
	bra	.r
.rows:	move.w	d3,d7
	subq.w	#1,d7
	move.l	d5,d1
.rw:	bsr	dmafill
	add.l	#ROWSZ,d0
	dbra	d7,.rw
.r:	movem.l	(sp)+,d0-d7
	rts

; copy D3 rows of D5 bytes from D0 (ROWSZ apart: the grid's) to A0 (one after another);
; A0 moves past them
rowsout:
	movem.l	d0-d2/d7,-(sp)
	cmp.w	#ROWSZ,d5		; (whole rows: at once)
	bne	.rows
	moveq	#0,d1
	move.w	d3,d1
	lsl.l	#8,d1
	move.l	a0,d2
	bsr	dmacopy
	adda.l	d1,a0
	bra	.r
.rows:	move.w	d3,d7
	subq.w	#1,d7
	move.l	d5,d1
.rw:	move.l	a0,d2
	bsr	dmacopy
	adda.l	d5,a0
	add.l	#ROWSZ,d0
	dbra	d7,.rw
.r:	movem.l	(sp)+,d0-d2/d7
	rts

; before an edit: an undo record of tracks D0 .. D0 + D1 - 1, pulses D2 .. D2 + D3 - 1. A
; record is its place (4 words), its size (.l), 4 spare bytes, the cells (D3 rows of D1),
; then its size again. The redo records past it are dropped. With no room: the history
; starts again; then the clipboard goes (not while pasting: keepclip); then the cells kept
; past the song's end
pushundo:
	movem.l	d0-d7/a0-a1,-(sp)
	move.l	undocur,undotop
	tst.w	d1
	beq	.r
	tst.w	d3
	beq	.r
	move.w	d1,d4			; D4: the cells' bytes, D6: the record's
	mulu	d3,d4
	lsl.l	#3,d4
	move.l	d4,d6
	add.l	#20,d6
	bsr	.fits
	bcc	.ok
	bsr	resetundo
	bsr	.fits
	bcc	.ok
	tst.w	keepclip
	bne	.kc
	clr.w	clipok
	bsr	.fits
	bcc	.ok
.kc:	move.l	gridhi,gridkeep
	bsr	resetundo
	bsr	.fits
	bcs	.big
.ok:	move.l	undocur,a0
	move.w	d0,(a0)+
	move.w	d1,(a0)+
	move.w	d2,(a0)+
	move.w	d3,(a0)+
	move.l	d4,(a0)+
	clr.l	(a0)+
	bsr	rectout
	move.l	d4,(a0)+
	move.l	a0,undocur
	move.l	a0,undotop
.r:	movem.l	(sp)+,d0-d7/a0-a1
	rts
.big:	lea	s_bigundo(pc),a0	; (too big to keep: no undo for this one)
	bsr	message
	bra	.r
; carry clear if a record of D6 bytes fits at undocur (below the clipboard, the sounds)
.fits:	movem.l	d0-d1,-(sp)
	move.l	poolbot,d1
	tst.w	clipok
	beq	.f1
	move.l	clipaddr,d1
.f1:	move.l	undocur,d0
	add.l	d6,d0
	cmp.l	d1,d0
	movem.l	(sp)+,d0-d1		; (the flags stay)
	bhi	.no
	andi	#$fe,ccr
	rts
.no:	ori	#1,ccr
	rts

; the record at A0's cells and the grid's swapped (an undo, or a redo); the cursor to its
; corner
swaprec:
	movem.l	d0-d7/a0-a2,-(sp)
	lea	16(a0),a1		; A1: the record's cells
	move.w	2(a0),d5		; D5: the tracks
	move.w	(a0),d0
	bpl	.t
	move.w	4(a0),d1		; (the global track's first: D3 cells)
	bsr	celladdr
	move.l	d0,a2
	move.w	6(a0),d6
	add.w	d6,d6
	subq.w	#1,d6
.gl:	move.l	(a2),d1
	move.l	(a1),(a2)+
	move.l	d1,(a1)+
	dbra	d6,.gl
	bsr	gchanged
	moveq	#0,d0
	subq.w	#1,d5
	beq	.cur
.t:	move.w	4(a0),d1
	bsr	celladdr
	move.l	d0,a2			; A2: the grid's row
	add.w	d5,d5			; D5: longs a row, less 1
	subq.w	#1,d5
	move.w	6(a0),d7		; D7: rows, less 1
	subq.w	#1,d7
.rw:	move.l	a2,d0
	move.w	d5,d6
.l:	move.l	(a2),d1
	move.l	(a1),(a2)+
	move.l	d1,(a1)+
	dbra	d6,.l
	move.l	d0,a2
	lea	ROWSZ(a2),a2
	dbra	d7,.rw
.cur:	move.w	(a0),curtrk
	moveq	#0,d0
	move.w	4(a0),d0
	divu	slot,d0
	cmp.w	nrows,d0
	blo	.c
	move.w	nrows,d0
	subq.w	#1,d0
.c:	move.w	d0,currow
	clr.w	selon
	bsr	scrollto
	bsr	pickup
	movem.l	(sp)+,d0-d7/a0-a2
	rts

c_undo:
	move.l	undocur,a0
	cmpa.l	undobase,a0
	beq	.none
	move.l	-4(a0),d0		; the record before
	suba.l	d0,a0
	suba.w	#20,a0
	move.l	a0,undocur
	bsr	swaprec
	bra	edited
.none:	lea	s_noundo(pc),a0
	bra	message

c_redo:
	move.l	undocur,a0
	cmpa.l	undotop,a0
	beq	.none
	bsr	swaprec
	move.l	8(a0),d0
	lea	20(a0,d0.l),a0
	move.l	a0,undocur
	bra	edited
.none:	lea	s_noredo(pc),a0
	bra	message

edited:
	move.w	#1,dirty
	tst.w	view
	beq	showroll
	clr.w	view
	bra	drawall

; ---- the clipboard ----------------------------------------------------------------------

; the edit's cells to the clipboard (clipnp rows of clipnt cells), in the middle of the
; free room (the undo history goes if it must): carry set if there are none, or no room
copysel:
	movem.l	d0-d7/a0-a1,-(sp)
	bsr	editrect
	tst.w	d3
	beq	.none
	move.w	d1,d4			; D4: its bytes
	mulu	d3,d4
	lsl.l	#3,d4
	clr.w	clipok
	bsr	.place
	bcc	.ok
	bsr	resetundo
	bsr	.place
	bcc	.ok
	move.l	gridhi,gridkeep
	bsr	resetundo
	bsr	.place
	bcs	.big
.ok:	move.w	d1,clipnt
	move.w	d3,clipnp
	move.w	#1,clipok
	clr.w	clipg			; (the global track's cells first, if it's there)
	tst.w	d0
	bpl	.o
	move.w	#1,clipg
.o:	move.l	clipaddr,a0
	bsr	rectout
	movem.l	(sp)+,d0-d7/a0-a1
	andi	#$fe,ccr
	rts
.big:	lea	s_clipbig(pc),a0
	bsr	message
.none:	movem.l	(sp)+,d0-d7/a0-a1
	ori	#1,ccr
	rts
; clipaddr: the middle of the room between the undo records and the sounds, if D4 bytes
; fit there (carry set if not)
.place:	movem.l	d0,-(sp)
	move.l	poolbot,d0
	sub.l	undotop,d0
	cmp.l	d4,d0
	blo	.pn
	sub.l	d4,d0
	lsr.l	#1,d0
	and.l	#-2,d0
	add.l	undotop,d0
	move.l	d0,clipaddr
	movem.l	(sp)+,d0
	andi	#$fe,ccr
	rts
.pn:	movem.l	(sp)+,d0
	ori	#1,ccr
	rts

c_copy:
	bsr	copysel
	bcs	.r
	lea	s_copied(pc),a0
	bra	message
.r:	rts

c_cut:
	bsr	copysel
	bcs	c_delr
c_delete:
	bsr	editrect
	tst.w	d3
	beq	c_delr
	bsr	pushundo
	bsr	rectclear
	tst.w	d0
	bpl	.done
	bsr	gchanged
.done:	move.w	#1,dirty
	bra	showroll
c_delr:	rts

; the clipboard at the cursor (as much as fits), then selected. Its global track's cells
; go only to the global track; at the global track, its tracks' go to tracks 1 on
c_paste:
	tst.w	clipok
	beq	.empty
	move.l	clipaddr,a1		; A1: its tracks' cells, D4: their tracks
	move.w	clipnt,d4
	moveq	#0,d6			; D6: 1 if the global track's are pasted
	tst.w	clipg
	beq	.ng
	moveq	#0,d0
	move.w	clipnp,d0
	lsl.l	#3,d0
	adda.l	d0,a1
	subq.w	#1,d4
	tst.w	curtrk
	bpl	.ng
	moveq	#1,d6
.ng:	move.w	curtrk,d0		; D0: the first track
	bpl	.t0
	moveq	#0,d0
.t0:	move.w	d4,d1			; D1: the tracks pasted
	moveq	#NTRK,d5
	sub.w	d0,d5
	cmp.w	d5,d1
	bls	.1
	move.w	d5,d1
.1:	move.w	currow,d2		; D2: the pulse, D3: the pulses
	mulu	slot,d2
	move.w	songp+2,d3
	sub.w	d2,d3
	cmp.w	clipnp,d3
	bls	.2
	move.w	clipnp,d3
.2:	tst.w	d3
	beq	.r
	move.w	d1,d5
	add.w	d6,d5
	beq	.r
	movem.w	d0-d3,-(sp)		; (the place, for the selection)
	sub.w	d6,d0			; the undo record: the global track too, if it's pasted
	move.w	d5,d1
	move.w	#1,keepclip		; (the undo record mustn't take the clipboard's room)
	bsr	pushundo
	clr.w	keepclip
	movem.w	(sp),d0-d3
	tst.w	d6
	beq	.tr
	movem.l	d0-d3,-(sp)		; the global track's cells
	move.l	clipaddr,d0
	moveq	#0,d1
	move.w	d3,d1
	lsl.l	#3,d1
	moveq	#0,d3
	move.w	d2,d3
	lsl.l	#3,d3
	add.l	#GLOB,d3
	move.l	d3,d2
	bsr	dmacopy
	movem.l	(sp)+,d0-d3
	bsr	gchanged
.tr:	tst.w	d1
	beq	.sel
	move.w	d1,d5			; the tracks': D5 bytes a row, D4 the clipboard's
	lsl.w	#3,d5
	ext.l	d5
	lsl.w	#3,d4
	ext.l	d4
	move.w	d2,d1
	bsr	celladdr
	move.l	d0,d2
	move.l	a1,d0
	move.w	d3,d7
	subq.w	#1,d7
	move.l	d5,d1
.rw:	bsr	dmacopy
	add.l	d4,d0
	add.l	#ROWSZ,d2
	dbra	d7,.rw
.sel:	movem.w	(sp)+,d0-d3
	move.w	d0,selbt
	add.w	d1,selbt
	subq.w	#1,selbt
	sub.w	d6,d0
	move.w	d0,selat
	move.w	currow,selar
	moveq	#0,d0			; the rows it covers
	move.w	d3,d0
	add.w	slot,d0
	subq.w	#1,d0
	divu	slot,d0
	add.w	currow,d0
	subq.w	#1,d0
	move.w	d0,selbr
	move.w	#1,selon
	move.w	#1,dirty
	bra	showroll
.empty:	lea	s_clipempty(pc),a0
	bra	message
.r:	rts

c_all:
	move.w	#-1,selat		; (the global track too)
	clr.w	selar
	move.w	#NTRK-1,selbt
	move.w	nrows,d0
	subq.w	#1,d0
	move.w	d0,selbr
	move.w	#1,selon
	bra	showroll

; ---- the event's fields -----------------------------------------------------------------

; field D0 (0 note, 1 volume, 2 pan, 3 filter, 4 length, 5 the end) changed by D1: in each of the
; selection's events, or the cursor's (whose values the fields then show), or (no event
; there) in the fields alone
fieldchange:
	move.w	d0,fld
	move.w	d1,fdelta
	tst.w	selon
	beq	.one
	bsr	editrect
	tst.w	d3
	beq	.r
	tst.w	d0			; (not the global track's cells)
	bpl	.s
	addq.w	#1,d0
	subq.w	#1,d1
	beq	.r
.s:	bsr	pushundo
	move.w	d1,d7
	subq.w	#1,d7
	move.w	d0,d6
.t:	move.w	d6,d0
	move.w	d2,d1
	bsr	celladdr
	move.l	d0,a0
	move.w	d3,d5
	subq.w	#1,d5
.c:	tst.b	(a0)
	beq	.cn
	bsr	applyf
.cn:	lea	ROWSZ(a0),a0
	dbra	d5,.c
	addq.w	#1,d6
	dbra	d7,.t
	move.w	#1,dirty
	bra	showroll
.one:	move.w	curtrk,d0
	bmi	.r
	move.w	currow,d1
	mulu	slot,d1
	move.w	slot,d2
	bsr	findev
	bcs	.def
	move.w	d1,d2
	moveq	#1,d1
	moveq	#1,d3
	bsr	pushundo
	bsr	applyf
	move.l	(a0),dcell
	move.l	4(a0),dcell+4
	move.w	#1,dirty
	tst.w	fld			; (a new note: heard)
	bne	showroll
	bsr	trycell
	bra	showroll
.def:	lea	dcell,a0
	bsr	applyf
	bra	drawevbar
.r:	rts

; the global track's fields, D0: 0 the tempo, 1 the swing, changed by D1: in each of the
; selection's global events (that have it), or the cursor's (whose values the fields then
; show), or (no event there) in the fields alone. A field that's off comes on at the
; song's value; below its least, it goes off (and an event with neither goes)
c_gtempom: moveq	#0,d0
	moveq	#-1,d1
	bra	gfield
c_gtempop: moveq	#0,d0
	moveq	#1,d1
	bra	gfield
c_gswingm: moveq	#1,d0
	moveq	#-1,d1
	bra	gfield
c_gswingp: moveq	#1,d0
	moveq	#1,d1
gfield:
	move.w	d0,fld
	move.w	d1,fdelta
	clr.w	gsel
	tst.w	selon
	beq	.one
	bsr	editrect
	tst.w	d0
	bpl	.r
	tst.w	d3
	beq	.r
	moveq	#1,d1			; (the global track's cells)
	bsr	pushundo
	move.w	d2,d1
	bsr	celladdr
	move.l	d0,a0
	move.w	#1,gsel
	move.w	d3,d5
	subq.w	#1,d5
.c:	tst.b	(a0)
	beq	.cn
	bsr	gadj
.cn:	addq.l	#8,a0
	dbra	d5,.c
	clr.w	gsel
	bra	.done
.one:	moveq	#-1,d0
	move.w	currow,d1
	mulu	slot,d1
	move.w	slot,d2
	bsr	findev
	bcs	.def
	move.w	d1,d2
	moveq	#1,d1
	moveq	#1,d3
	bsr	pushundo
	bsr	gadj
	move.l	(a0),dgcell
	move.l	4(a0),dgcell+4
.done:	move.w	#1,dirty
	bsr	gchanged
	bra	showroll
.def:	lea	dgcell,a0
	bsr	gadj
	bra	drawevbar
.r:	rts

; field fld of the global cell at A0 plus fdelta (gsel: only if it has it, kept within its
; range)
gadj:
	movem.l	d0-d2,-(sp)
	tst.w	fld
	bne	.sw
	btst	#0,(a0)			; the tempo
	bne	.t1
	tst.w	gsel
	bne	.r
	bset	#0,(a0)
	move.w	bpm,GC_TEMPO(a0)
	bra	.r
.t1:	move.w	GC_TEMPO(a0),d0
	add.w	fdelta,d0
	cmp.w	#32,d0
	bge	.t2
	moveq	#32,d0
	tst.w	gsel
	bne	.t2
	bclr	#0,(a0)
	clr.w	GC_TEMPO(a0)
	bra	.r
.t2:	cmp.w	#287,d0
	ble	.t3
	move.w	#287,d0
.t3:	move.w	d0,GC_TEMPO(a0)
	bra	.r
.sw:	btst	#1,(a0)			; the swing
	bne	.s1
	tst.w	gsel
	bne	.r
	bset	#1,(a0)
	move.b	swing+1,GC_SWING(a0)
	bra	.r
.s1:	moveq	#0,d0
	move.b	GC_SWING(a0),d0
	add.w	fdelta,d0
	cmp.w	#50,d0
	bge	.s2
	moveq	#50,d0
	tst.w	gsel
	bne	.s2
	bclr	#1,(a0)
	clr.b	GC_SWING(a0)
	bra	.r
.s2:	cmp.w	#75,d0
	ble	.s3
	moveq	#75,d0
.s3:	move.b	d0,GC_SWING(a0)
.r:	movem.l	(sp)+,d0-d2
	rts

; field fld of the event at A0 plus fdelta, kept within its range
applyf:
	movem.l	d0-d2,-(sp)
	move.w	fld,d1
	cmp.w	#5,d1
	beq	.end
	cmp.w	#4,d1
	beq	.len
	cmp.w	#2,d1
	beq	.pan
	moveq	#0,d0
	move.b	(a0,d1.w),d0
	add.w	fdelta,d0
	moveq	#99,d2			; (the volume, the filter: 0-99)
	tst.w	d1
	bne	.v
	moveq	#12,d2			; (the note: 12-127)
	cmp.w	d2,d0
	bge	.n
	move.w	d2,d0
.n:	moveq	#127,d2
.v:	tst.w	d0
	bpl	.v1
	moveq	#0,d0
.v1:	cmp.w	d2,d0
	ble	.v2
	move.w	d2,d0
.v2:	move.b	d0,(a0,d1.w)
	bra	.r
.pan:	move.b	CE_PAN(a0),d0
	ext.w	d0
	add.w	fdelta,d0
	cmp.w	#-50,d0
	bge	.p1
	moveq	#-50,d0
.p1:	cmp.w	#50,d0
	ble	.p2
	moveq	#50,d0
.p2:	move.b	d0,CE_PAN(a0)
	bra	.r
.len:	moveq	#0,d0			; (in 32 bits: MAXP + a slot doesn't wrap)
	move.w	CE_LEN(a0),d0
	move.w	fdelta,d2
	ext.l	d2
	add.l	d2,d0
	cmp.l	#1,d0
	bge	.l1
	moveq	#1,d0
.l1:	cmp.l	#MAXP,d0
	ble	.l2
	move.l	#MAXP,d0
.l2:	move.w	d0,CE_LEN(a0)
	bra	.r
.end:	bchg	#0,CE_FLAGS(a0)		; (REL <-> CUT)
.r:	movem.l	(sp)+,d0-d2
	rts

; ---- the palette ------------------------------------------------------------------------

; no sounds; all the samples' room free
clearpal:
	movem.l	d0-d2,-(sp)
	move.l	#PAL,d0
	move.l	#256*PESZ,d1
	moveq	#0,d2
	bsr	dmafill
	move.l	#MEMTOP,poolbot
	movem.l	(sp)+,d0-d2
	rts

; D0 = the first palette entry with no sound, from D0 on (round to 0): carry set if all
; 256 have one
freeentry:
	movem.l	d1-d2/a0,-(sp)
	move.w	#255,d2
.e:	and.w	#255,d0
	move.w	d0,d1
	lsl.w	#6,d1
	lea	PAL,a0
	tst.l	PE_BASE(a0,d1.w)
	beq	.got
	addq.w	#1,d0
	dbra	d2,.e
	movem.l	(sp)+,d1-d2/a0
	ori	#1,ccr
	rts
.got:	movem.l	(sp)+,d1-d2/a0
	andi	#$fe,ccr
	rts

palfull:
	lea	s_palfull(pc),a0
	bra	message

; the samples moved up together, to the top of memory (the room of sounds cleared, and
; any gaps, taken back): poolbot below the last
compact:
	movem.l	d0-d5/a0-a1,-(sp)
	bsr	silence			; (the voices point at samples)
	move.l	#MEMTOP,d3		; D3: where the next one ends
	moveq	#-1,d5			; D5: the place of the one moved last (before it moved)
.next:	sub.l	a1,a1			; the sound with the highest samples below D5
	moveq	#0,d4
	lea	PAL,a0
	move.w	#255,d0
.e:	move.l	PE_BASE(a0),d1
	beq	.en
	cmp.l	d5,d1
	bhs	.en
	cmp.l	d4,d1
	bls	.en
	move.l	d1,d4
	move.l	a0,a1
.en:	lea	PESZ(a0),a0
	dbra	d0,.e
	move.l	a1,d0
	beq	.done
	move.l	d4,d5
	move.l	PE_LEN(a1),d1		; up, to end at D3
	move.l	d3,d2
	sub.l	d1,d2
	and.l	#-2,d2
	move.l	d4,d0
	bsr	dmacopy
	move.l	d2,PE_BASE(a1)
	move.l	d2,d3
	bra	.next
.done:	move.l	d3,poolbot
	movem.l	(sp)+,d0-d5/a0-a1
	rts

; the sound file named in path (its name in name) into palette entry D0: carry set if it
; couldn't be (the message says why). It's read whole just below the other sounds, and
; its samples end up there
loadsnd:
	movem.l	d0-d7/a0-a3,-(sp)
	move.w	d0,d7
	lea	s_loading(pc),a0
	bsr	message
	moveq	#0,d6			; D6: tidied up already
.try:	bsr	readtop
	bcc	.got
	cmp.b	#$ff,d0
	bne	.mli
	tst.w	d6			; (no room: the room of sounds cleared, then again)
	bne	.room
	moveq	#1,d6
	bsr	compact
	bra	.try
.got:	bsr	parsesnd
	bcs	.bad
	move.l	poolbot,d5		; the samples: up against the other sounds
	sub.l	d0,d5
	and.l	#-2,d5
	movem.l	d0-d2,-(sp)
	move.l	d0,d1
	move.l	a0,d0
	move.l	d5,d2
	bsr	dmacopy
	movem.l	(sp)+,d0-d2
	move.l	d5,poolbot
	move.w	d7,d6
	lsl.w	#6,d6
	lea	PAL,a3
	adda.w	d6,a3
	move.l	d5,PE_BASE(a3)
	move.l	d0,PE_LEN(a3)
	move.l	d3,PE_LS(a3)
	move.l	d4,PE_LE(a3)
	move.w	d1,PE_RATE(a3)
	move.b	d2,PE_ROOT(a3)
	bsr	setname
	bsr	derive			; (the song's room is less)
	movem.l	(sp)+,d0-d7/a0-a3
	andi	#$fe,ccr
	rts
.mli:	bsr	mlierror
	bra	.err
.room:	lea	s_noroom(pc),a0
	bsr	message
	bra	.err
.bad:	lea	s_badfile(pc),a0
	bsr	message
.err:	movem.l	(sp)+,d0-d7/a0-a3
	ori	#1,ccr
	rts

; the name of the sound at A3: what follows the last "/" of name (15 characters at most)
setname:
	movem.l	d0-d1/a0-a1,-(sp)
	lea	name,a0
	move.l	a0,a1
.l:	move.b	(a0)+,d0
	beq	.e
	cmp.b	#'/',d0
	bne	.l
	move.l	a0,a1
	bra	.l
.e:	lea	PE_NAME(a3),a0
	moveq	#14,d1
.c:	move.b	(a1)+,(a0)+
	dbeq	d1,.c
	clr.b	(a0)
	movem.l	(sp)+,d0-d1/a0-a1
	rts

; the sound file read (D0 bytes at A0) as 8 bit samples there: D0 = how many, D1 = the
; rate, D2 = the root note, D3 = the loop's start, D4 = its end (0: no loop), carry clear;
; carry set: not a file this can read. AIFF (FORM AIFF with COMM and SSND; 8 or 16 bit,
; mono or stereo); INST gives the root note (60 without it) and the sustain loop, between
; two of MARK's markers
parsesnd:
	movem.l	d5-d7/a1-a6,-(sp)
	move.l	d0,d7			; D7: the file's size
	cmp.l	#12,d7
	blo	.bad
	cmp.l	#'FORM',(a0)
	bne	.bad
	cmp.l	#'AIFF',8(a0)
	bne	.bad
	lea	12(a0),a1		; the chunks
	lea	(a0,d7.l),a3		; (the end)
	sub.l	a2,a2			; A2: COMM's data, A4: SSND's, A5: INST's (markp: MARK's)
	sub.l	a4,a4
	sub.l	a5,a5
	clr.l	markp
.ch:	lea	8(a1),a6
	cmpa.l	a3,a6
	bhi	.chend
	move.l	4(a1),d0
	cmp.l	#'COMM',(a1)
	bne	.c2
	move.l	a6,a2
.c2:	cmp.l	#'SSND',(a1)
	bne	.c3
	move.l	a6,a4
.c3:	cmp.l	#'INST',(a1)
	bne	.c4
	move.l	a6,a5
.c4:	cmp.l	#'MARK',(a1)
	bne	.c5
	move.l	a6,markp
.c5:	addq.l	#1,d0			; the next chunk (sizes are padded to even)
	and.l	#-2,d0
	adda.l	d0,a6
	move.l	a6,a1
	bra	.ch
.chend:	move.l	a2,d0
	beq	.bad
	move.l	a4,d0
	beq	.bad
	move.b	#60,proot		; the root note and the loop (before the samples go over
	clr.l	pls			; the chunks)
	clr.l	ple
	move.l	a5,d0
	beq	.noinst
	move.b	(a5),d0
	bmi	.r0
	move.b	d0,proot
.r0:	tst.w	8(a5)			; (the sustain loop's mode: 0 none)
	beq	.noinst
	move.w	10(a5),d0
	bsr	findmark
	bcs	.noinst
	move.l	d0,d6
	move.w	12(a5),d0
	bsr	findmark
	bcs	.noinst
	subq.l	#1,d0			; (the end marker is past the loop's last sample)
	move.l	d6,pls
	move.l	d0,ple
.noinst:
	move.w	(a2),d0			; the channels: 1 or 2
	beq	.bad
	cmp.w	#2,d0
	bhi	.bad
	move.w	6(a2),d1		; the bits: up to 16
	beq	.bad
	cmp.w	#16,d1
	bhi	.bad
	moveq	#0,d6			; D6: log2 of a frame's bytes, D5: its bytes
	cmp.w	#8,d1
	bls	.b8
	addq.w	#1,d6
.b8:	cmp.w	#2,d0
	bne	.c1
	addq.w	#1,d6
.c1:	moveq	#1,d5
	lsl.w	d6,d5
	move.l	2(a2),pframes
	move.l	a2,a1			; the rate
	bsr	getext
	cmp.l	#1000,d0
	bhs	.rt
	move.l	#1000,d0
.rt:	move.w	d0,prate
	move.l	a4,d0			; the samples: + 8 + the offset
	add.l	(a4),d0
	addq.l	#8,d0
	move.l	a3,d1			; the frames there are, at most
	sub.l	d0,d1
	bmi	.bad
	lsr.l	d6,d1
	cmp.l	pframes,d1
	bhs	.f2
	move.l	d1,pframes
.f2:	move.l	pframes,d1
	beq	.bad
	move.l	d0,a1			; each frame's first byte (its first channel's high byte)
	move.l	a0,a2
.cp:	move.b	(a1),(a2)+
	adda.w	d5,a1
	subq.l	#1,d1
	bne	.cp
	move.l	pframes,d0
	move.l	pls,d3			; the loop: inside the sound, or none
	move.l	ple,d4
	beq	.nl
	cmp.l	d4,d3
	bhs	.nl
	cmp.l	d0,d4
	blo	.ok
.nl:	moveq	#0,d3
	moveq	#0,d4
.ok:	moveq	#0,d1
	move.w	prate,d1
	moveq	#0,d2
	move.b	proot,d2
	movem.l	(sp)+,d5-d7/a1-a6
	andi	#$fe,ccr
	rts
.bad:	movem.l	(sp)+,d5-d7/a1-a6
	ori	#1,ccr
	rts

; D0.L = the position of MARK's marker D0.W: carry set if there's none
findmark:
	movem.l	d1-d2/a0,-(sp)
	move.l	markp,a0
	move.l	a0,d1
	beq	.no
	move.w	(a0)+,d2
	beq	.no
	subq.w	#1,d2
.m:	cmp.w	(a0),d0
	beq	.yes
	moveq	#0,d1			; the next: id, position, then its name (a counted string
	move.b	6(a0),d1		; padded to even)
	addq.w	#2,d1
	and.w	#-2,d1
	lea	6(a0,d1.w),a0
	dbra	d2,.m
.no:	movem.l	(sp)+,d1-d2/a0
	ori	#1,ccr
	rts
.yes:	move.l	2(a0),d0
	movem.l	(sp)+,d1-d2/a0
	andi	#$fe,ccr
	rts

; D0 = the 80 bit IEEE extended number at A1 + 8 (COMM's rate) as an integer (1-65535;
; out of range: 22050)
getext:
	movem.l	d1-d2,-(sp)
	move.w	8(a1),d1
	and.w	#$7fff,d1
	sub.w	#16383,d1		; the exponent
	bmi	.bad
	cmp.w	#15,d1
	bhi	.bad
	move.l	10(a1),d0		; the mantissa's top 32 bits
	moveq	#31,d2
	sub.w	d1,d2
	lsr.l	d2,d0
	movem.l	(sp)+,d1-d2
	rts
.bad:	move.l	#22050,d0
	movem.l	(sp)+,d1-d2
	rts

; every SND file (type $D8) in the directory named in dirname into the palette's free
; entries (from the chosen one on)
loaddir:
	movem.l	d0-d7/a0-a3,-(sp)
	lea	dirname,a0		; its path, counted, without a final "/"
	lea	path+1,a1
	moveq	#0,d0
.c:	move.b	(a0)+,d1
	beq	.ce
	move.b	d1,(a1)+
	addq.w	#1,d0
	bra	.c
.ce:	tst.w	d0
	beq	.r
	cmp.b	#'/',-1(a1)
	bne	.p
	subq.w	#1,d0
	beq	.r
.p:	move.b	d0,path
	lea	path,a0			; (kept: DIRPATH)
	lea	DIRPATH,a1
	moveq	#65,d1
.k:	move.b	(a0)+,(a1)+
	dbra	d1,.k
	lea	s_loading(pc),a0
	bsr	message
	move.l	#DIRBUF,d2		; the directory, whole
	move.l	#DIRMAX,d1
	bsr	readinto
	bcs	.mli
	move.l	d0,d7			; D7: its size
	moveq	#0,d5			; D5: loaded, D3: not
	moveq	#0,d3
	moveq	#0,d6			; D6: the block
.blk:	move.l	d6,d0
	add.l	#512,d0
	cmp.l	d7,d0
	bhi	.done
	moveq	#0,d4			; D4: the entry (13 a block, 39 bytes each)
.ent:	move.l	d6,d0			; (the first is the directory's header)
	or.w	d4,d0
	beq	.next
	lea	DIRBUF,a2
	adda.l	d6,a2
	move.w	d4,d0
	mulu	#39,d0
	lea	4(a2,d0.w),a2
	move.b	(a2),d0			; a file (storage type 1-3) of type $D8
	move.b	d0,d1
	lsr.b	#4,d1
	beq	.next
	cmp.b	#3,d1
	bhi	.next
	cmp.b	#$d8,$10(a2)
	bne	.next
	and.w	#15,d0			; its path: the directory's, "/", its name
	lea	DIRPATH,a0
	moveq	#0,d1
	move.b	(a0),d1
	move.w	d1,d2
	add.w	d0,d2
	addq.w	#1,d2
	cmp.w	#64,d2
	bhi	.next
	move.b	d2,path
	lea	path+1,a1
	addq.l	#1,a0
	subq.w	#1,d1
.pc:	move.b	(a0)+,(a1)+
	dbra	d1,.pc
	move.b	#'/',(a1)+
	lea	1(a2),a0
	lea	name,a3
	subq.w	#1,d0
.nc:	move.b	(a0),(a1)+
	move.b	(a0)+,(a3)+
	dbra	d0,.nc
	clr.b	(a3)
	move.w	palsel,d0
	bsr	freeentry
	bcs	.full
	move.w	d0,palsel
	bsr	loadsnd
	bcs	.fail
	addq.w	#1,d5
	bra	.next
.fail:	addq.w	#1,d3
.next:	addq.w	#1,d4
	cmp.w	#13,d4
	blo	.ent
	add.l	#512,d6
	bra	.blk
.full:	bsr	palfull
	bra	.r
.done:	lea	strbuf,a0		; "LOADED n SOUNDS" (", m COULDN'T BE READ")
	lea	s_loadedn(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	d5,d0
	bsr	putdec
	lea	s_sounds(pc),a1
	bsr	strcpy
	tst.w	d3
	beq	.m
	lea	s_comma(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	d3,d0
	bsr	putdec
	lea	s_unread(pc),a1
	bsr	strcpy
.m:	lea	strbuf,a0
	bsr	message
.r:	movem.l	(sp)+,d0-d7/a0-a3
	rts
.mli:	bsr	mlierror
	bra	.r

; ---- files ------------------------------------------------------------------------------

; path into the MLI's tables
setpaths:
	movem.l	d0/a0,-(sp)
	move.l	#path,d0
	lea	p_open+1,a0
	bsr	stle24
	lea	p_create+1,a0
	bsr	stle24
	lea	p_destroy+1,a0
	bsr	stle24
	movem.l	(sp)+,d0/a0
	rts

; open the file named in path: carry set, D0 = the MLI error
fopen:
	bsr	setpaths
	movem.l	d6/a6,-(sp)
	MLICALL	$c8,p_open
	bne	.e
	move.b	p_open+7,p_rw+1
	move.b	p_open+7,p_close+1
	moveq	#0,d0
.e:	movem.l	(sp)+,d6/a6		; (the flags stay)
	rts

; a new file named in path, of type D0.B (the old one gone), open: carry set, D0 = the
; MLI error
fcreate:
	move.b	d0,p_create+5
	bsr	setpaths
	movem.l	d6/a6,-(sp)
	MLICALL	$c1,p_destroy		; (an error: there was none)
	MLICALL	$c0,p_create
	movem.l	(sp)+,d6/a6
	bne	.e
	bra	fopen
.e:	rts

fclose:
	movem.l	d0/d6/a6,-(sp)
	MLICALL	$cc,p_close
	movem.l	(sp)+,d0/d6/a6
	rts

; read D1.W bytes (at most) to D0: D0.L = how many it read (0: the file's end); carry
; set, D0 = the MLI error
fread:
	movem.l	d1/d6/a0/a6,-(sp)
	lea	p_rw+2,a0
	bsr	stle24
	move.w	d1,d0
	lea	p_rw+5,a0
	bsr	stle
	MLICALL	$ca,p_rw
	cmp.b	#$4c,d0			; (the end of the file)
	beq	.eof
	tst.b	d0
	bne	.e
	moveq	#0,d0
	move.b	p_rw+8,d0
	lsl.w	#8,d0
	move.b	p_rw+7,d0
	movem.l	(sp)+,d1/d6/a0/a6
	andi	#$fe,ccr
	rts
.eof:	moveq	#0,d0
	movem.l	(sp)+,d1/d6/a0/a6
	rts
.e:	movem.l	(sp)+,d1/d6/a0/a6
	ori	#1,ccr
	rts

; write D1.W bytes from D0: carry set, D0 = the MLI error
fwrite:
	movem.l	d1/d6/a0/a6,-(sp)
	lea	p_rw+2,a0
	bsr	stle24
	move.w	d1,d0
	lea	p_rw+5,a0
	bsr	stle
	MLICALL	$cb,p_rw
	movem.l	(sp)+,d1/d6/a0/a6
	rts

; read D1.L bytes (at most) to D0, 32K at a time: D0.L = how many it read; carry set, D0 =
; the MLI error
freadall:
	movem.l	d1-d3,-(sp)
	move.l	d0,d2			; D2: where, D3: read so far
	moveq	#0,d3
.r:	move.l	(sp),d1
	sub.l	d3,d1
	beq	.done
	cmp.l	#$8000,d1
	bls	.r1
	move.l	#$8000,d1
.r1:	move.l	d2,d0
	add.l	d3,d0
	bsr	fread
	bcs	.e
	tst.l	d0
	beq	.done
	add.l	d0,d3
	bra	.r
.done:	move.l	d3,d0
	movem.l	(sp)+,d1-d3
	andi	#$fe,ccr
	rts
.e:	movem.l	(sp)+,d1-d3
	ori	#1,ccr
	rts

; write D1.L bytes from D0, 32K at a time: carry set, D0 = the MLI error
fwriteall:
	movem.l	d1-d3,-(sp)
	move.l	d0,d2			; D2: where, D3: what's left
	move.l	d1,d3
.w:	move.l	d3,d1
	beq	.done
	cmp.l	#$8000,d1
	bls	.w1
	move.l	#$8000,d1
.w1:	sub.l	d1,d3
	move.l	d2,d0
	add.l	d1,d2
	bsr	fwrite
	bcs	.e
	bra	.w
.done:	movem.l	(sp)+,d1-d3
	andi	#$fe,ccr
	rts
.e:	movem.l	(sp)+,d1-d3
	ori	#1,ccr
	rts

; strbuf: a ProDOS file name made from the name of the sound at A3: its letters, digits and
; dots, upper case, starting with a letter, 15 at most (".SND" added if it has no dot)
sndname:
	movem.l	d0-d2/a0-a1,-(sp)
	lea	PE_NAME(a3),a1
	lea	strbuf,a0
	moveq	#0,d1			; D1: the length, D2: a dot in it
	moveq	#0,d2
.c:	move.b	(a1)+,d0
	beq	.e
	bsr	upper
	cmp.b	#'.',d0
	beq	.dot
	cmp.b	#'A',d0
	blo	.dg
	cmp.b	#'Z',d0
	bls	.put
.dg:	cmp.b	#'0',d0
	blo	.c
	cmp.b	#'9',d0
	bhi	.c
	tst.w	d1			; (a digit first: an S before it)
	bne	.put
	move.b	#'S',(a0)+
	addq.w	#1,d1
	bra	.put
.dot:	tst.w	d1			; (not first)
	beq	.c
	moveq	#1,d2
.put:	cmp.w	#15,d1
	bhs	.e
	move.b	d0,(a0)+
	addq.w	#1,d1
	bra	.c
.e:	tst.w	d1			; (nothing: SOUND)
	bne	.x
	lea	s_sound(pc),a1
.s:	move.b	(a1)+,(a0)+
	bne	.s
	subq.l	#1,a0
	moveq	#5,d1
.x:	tst.w	d2
	bne	.z
	cmp.w	#11,d1			; (room for .SND)
	bls	.add
	lea	strbuf+11,a0
.add:	lea	s_dotsnd(pc),a1
.a:	move.b	(a1)+,(a0)+
	bne	.a
	subq.l	#1,a0
.z:	clr.b	(a0)
	movem.l	(sp)+,d0-d2/a0-a1
	rts

; the sound at A3 saved by itself to the file named in path, as an SND file (AIFF, type $D8,
; as loadsnd reads it): COMM, MARK (the loop's two markers, if it has one), INST (its root
; note, the loop as its sustain loop), SSND. Carry set if it couldn't be (the message says
; why)
savesnd:
	movem.l	d0-d3/a0,-(sp)
	lea	s_saving(pc),a0
	bsr	message
	move.l	PE_LEN(a3),d1		; D1: the samples, D2: the header's size
	moveq	#82,d2
	tst.l	PE_LE(a3)
	beq	.h
	moveq	#108,d2
.h:	lea	FBUF,a0
	move.l	#'FORM',(a0)+
	move.l	d1,d0			; (the header and the samples, padded to even, less 8)
	addq.l	#1,d0
	and.l	#-2,d0
	add.l	d2,d0
	subq.l	#8,d0
	move.l	d0,(a0)+
	move.l	#'AIFF',(a0)+
	move.l	#'COMM',(a0)+
	move.l	#18,(a0)+
	move.w	#1,(a0)+		; 1 channel
	move.l	d1,(a0)+		; the frames
	move.w	#8,(a0)+		; 8 bits
	moveq	#0,d0			; the rate, 80 bit extended
	move.w	PE_RATE(a3),d0
	bsr	putext
	tst.l	PE_LE(a3)
	beq	.i
	move.l	#'MARK',(a0)+		; the markers: 1 the loop's start, 2 past its end
	move.l	#18,(a0)+
	move.w	#2,(a0)+
	move.w	#1,(a0)+
	move.l	PE_LS(a3),(a0)+
	clr.w	(a0)+			; (no name)
	move.w	#2,(a0)+
	move.l	PE_LE(a3),d0
	addq.l	#1,d0
	move.l	d0,(a0)+
	clr.w	(a0)+
.i:	move.l	#'INST',(a0)+
	move.l	#20,(a0)+
	move.b	PE_ROOT(a3),(a0)+	; the root note
	clr.b	(a0)+			; no detune
	clr.b	(a0)+			; notes 0-127, velocities 1-127
	move.b	#127,(a0)+
	move.b	#1,(a0)+
	move.b	#127,(a0)+
	clr.w	(a0)+			; no gain
	moveq	#0,d0			; the sustain loop: forward, markers 1 to 2 (0: none)
	tst.l	PE_LE(a3)
	beq	.sl
	moveq	#1,d0
.sl:	move.w	d0,(a0)+
	move.w	#1,(a0)+
	move.w	#2,(a0)+
	clr.w	(a0)+			; no release loop
	clr.l	(a0)+
	move.l	#'SSND',(a0)+
	move.l	d1,d0
	addq.l	#8,d0
	move.l	d0,(a0)+
	clr.l	(a0)+			; offset, block size
	clr.l	(a0)+
	move.w	#$d8,d0
	bsr	fcreate
	bcs	.mli
	move.l	d1,d3
	move.l	#FBUF,d0		; the header
	move.l	d2,d1
	bsr	fwrite
	bcs	.cerr
	move.l	PE_BASE(a3),d0		; the samples
	move.l	d3,d1
	bsr	fwriteall
	bcs	.cerr
	btst	#0,d3			; (an odd length: a pad byte)
	beq	.cl
	clr.b	onebyte
	move.l	#onebyte,d0
	moveq	#1,d1
	bsr	fwrite
	bcs	.cerr
.cl:	bsr	fclose
	movem.l	(sp)+,d0-d3/a0
	andi	#$fe,ccr
	rts
.cerr:	bsr	fclose
.mli:	bsr	mlierror
	movem.l	(sp)+,d0-d3/a0
	ori	#1,ccr
	rts

; the integer D0 (1-65535) at A0 as an 80 bit IEEE extended number; A0 moves past it
putext:
	movem.l	d1-d2,-(sp)
	moveq	#15,d1			; the top bit
.b:	btst	d1,d0
	bne	.f
	subq.w	#1,d1
	bpl	.b
	clr.l	(a0)+			; (0)
	clr.l	(a0)+
	clr.w	(a0)+
	bra	.r
.f:	move.w	#16383,d2
	add.w	d1,d2
	move.w	d2,(a0)+		; the exponent
	moveq	#31,d2
	sub.w	d1,d2
	lsl.l	d2,d0
	move.l	d0,(a0)+		; the mantissa
	clr.l	(a0)+
.r:	movem.l	(sp)+,d1-d2
	rts

; the file open: D0 = its size (GET_EOF); carry set, D0 = the MLI error
fgeteof:
	movem.l	d6/a6,-(sp)
	move.b	p_open+7,p_eof+1
	MLICALL	$d1,p_eof
	bne	.e
	moveq	#0,d0
	move.b	p_eof+4,d0
	lsl.l	#8,d0
	move.b	p_eof+3,d0
	lsl.l	#8,d0
	move.b	p_eof+2,d0
	movem.l	(sp)+,d6/a6
	andi	#$fe,ccr
	rts
.e:	movem.l	(sp)+,d6/a6
	rts

; the file named in path read whole to the top of the free room (just below the sounds):
; A0 = where, D0 = its size, carry clear; carry set, D0 = the MLI error ($FF: no room)
readtop:
	movem.l	d1-d2,-(sp)
	bsr	fopen
	bcs	.e
	bsr	fgeteof
	bcs	.ce
	move.l	d0,d1			; D1: its size
	move.l	poolbot,d0
	sub.l	gridhi,d0
	cmp.l	d1,d0
	blo	.full
	move.l	poolbot,d2		; D2: where it goes
	sub.l	d1,d2
	and.l	#-2,d2
	move.l	d2,d0
	bsr	claim
	bsr	freadall
	bcs	.ce
	bsr	fclose
	move.l	d2,a0
	movem.l	(sp)+,d1-d2
	andi	#$fe,ccr
	rts
.full:	bsr	fclose
	moveq	#-1,d0
	bra	.e
.ce:	bsr	fclose
.e:	movem.l	(sp)+,d1-d2
	ori	#1,ccr
	rts

; read the file named in path whole to D2, D1 bytes at most: D0 = its size, D4 nonzero if
; there was more; carry set, D0 = the MLI error
readinto:
	movem.l	d1-d3,-(sp)
	bsr	fopen
	bcs	.e
	move.l	d2,d0
	bsr	freadall
	bcs	.ce
	move.l	d0,d3
	moveq	#0,d4
	cmp.l	(sp),d3			; (all it could take: is there more?)
	bne	.cl
	move.l	#onebyte,d0
	moveq	#1,d1
	bsr	fread
	bcs	.ce
	tst.l	d0
	beq	.cl
	moveq	#1,d4
.cl:	bsr	fclose
	move.l	d3,d0
	movem.l	(sp)+,d1-d3
	andi	#$fe,ccr
	rts
.ce:	bsr	fclose
.e:	movem.l	(sp)+,d1-d3
	ori	#1,ccr
	rts

; ---- songs ------------------------------------------------------------------------------

; A song file (type $D5, aux $0000) holds everything the song needs, its samples too, as a
; MOD file does. Its numbers are big endian:
;   0   "IMLTRAK1"
;   8   the tempo, quarters a measure, swing, measures, roll, loop, step, octave, mix
;       (words); to 32
;   32  each track's sound (32 bytes)
;   64  the tracks muted (.l), soloed (.l)
;   72  the sounds (.w), 6 spare bytes
;   80  each sound in the palette (the tracks' and every other one loaded): its palette
;       entry (.w), root note (.w), rate (.w), 0 (.w), length, loop start, loop end (.l
;       each), name (16); then its samples (padded to even)
;   then the events (.l), and each: its track, note (bytes), pulse (.w), volume, pan,
;       filter, flags (bytes), length (.w)
;   then the global track's events (.l), and each: its pulse (.w), flags (bit 0 a tempo,
;       bit 1 a swing), swing (bytes), tempo (.w). (Older files end before them.)

; the sounds in the palette no track plays: D0 = how many, D1 = their bytes (usedmap: 1
; for each sound a track plays)
unused:
	movem.l	d2/a0-a1,-(sp)
	lea	usedmap,a1
	moveq	#63,d0
.c:	clr.l	(a1)+
	dbra	d0,.c
	lea	trksnd,a0
	lea	usedmap,a1
	moveq	#NTRK-1,d0
.t:	moveq	#0,d1
	move.b	(a0)+,d1
	move.b	#1,(a1,d1.w)
	dbra	d0,.t
	moveq	#0,d0
	moveq	#0,d1
	lea	PAL,a0
	move.w	#255,d2
.e:	tst.l	PE_BASE(a0)
	beq	.n
	tst.b	(a1)
	bne	.n
	addq.w	#1,d0
	add.l	PE_LEN(a0),d1
.n:	addq.l	#1,a1
	lea	PESZ(a0),a0
	dbra	d2,.e
	movem.l	(sp)+,d2/a0-a1
	rts

; SAVE: with many sounds loaded that no track plays, a reminder that they're saved too
; first: carry set if the save's not wanted
savewarn:
	movem.l	d0-d1/a0-a1,-(sp)
	bsr	unused
	cmp.w	#UNUSEDWARN,d0
	blo	.ok
	lea	strbuf,a0		; "n SOUNDS NO TRACK PLAYS ARE SAVED TOO (nK). SAVE? Y/N"
	bsr	putdec
	lea	s_unused1(pc),a1
	bsr	strcpy
	move.l	d1,d0
	add.l	#1023,d0
	moveq	#10,d1
	lsr.l	d1,d0
	bsr	putdec
	lea	s_unused2(pc),a1
	bsr	strcpy
	lea	strbuf,a0
	bsr	askyn
	bcs	.no
.ok:	movem.l	(sp)+,d0-d1/a0-a1
	andi	#$fe,ccr
	rts
.no:	lea	s_notsaved(pc),a0
	bsr	message
	movem.l	(sp)+,d0-d1/a0-a1
	ori	#1,ccr
	rts

; save the song to the file named in path (its name in name)
savesong:
	movem.l	d0-d7/a0-a3,-(sp)
	lea	s_saving(pc),a0
	bsr	message
	move.w	#$d5,d0
	bsr	fcreate
	bcs	.mli
	lea	FBUF,a0			; the header
	move.l	#'IMLT',(a0)+
	move.l	#'RAK1',(a0)+
	move.w	bpm,(a0)+
	move.w	qpm,(a0)+
	move.w	swing,(a0)+
	move.w	bars,(a0)+
	move.w	roll,(a0)+
	move.w	loopon,(a0)+
	move.w	step,(a0)+
	move.w	octave,(a0)+
	move.w	mix,(a0)+
	clr.w	(a0)+
	clr.l	(a0)+
	lea	trksnd,a1
	moveq	#NTRK-1,d0
.ts:	move.b	(a1)+,(a0)+
	dbra	d0,.ts
	move.l	mute,(a0)+
	move.l	solo,(a0)+
	moveq	#0,d1			; the sounds: every one loaded
	moveq	#0,d0
.cs:	bsr	.has
	beq	.cs1
	addq.w	#1,d1
.cs1:	addq.w	#1,d0
	cmp.w	#256,d0
	blo	.cs
	move.w	d1,(a0)+
	clr.w	(a0)+
	clr.l	(a0)+
	move.l	#FBUF,d0
	moveq	#80,d1
	bsr	fwrite
	bcs	.cerr
	moveq	#0,d7			; each of them
.s:	move.w	d7,d0
	bsr	.has
	beq	.sn
	lea	FBUF,a0
	move.w	d7,(a0)+
	moveq	#0,d0
	move.b	PE_ROOT(a3),d0
	move.w	d0,(a0)+
	move.w	PE_RATE(a3),(a0)+
	clr.w	(a0)+
	move.l	PE_LEN(a3),(a0)+
	move.l	PE_LS(a3),(a0)+
	move.l	PE_LE(a3),(a0)+
	lea	PE_NAME(a3),a1
	moveq	#15,d0
.sc:	move.b	(a1)+,(a0)+
	dbra	d0,.sc
	move.l	#FBUF,d0
	moveq	#40,d1
	bsr	fwrite
	bcs	.cerr
	move.l	PE_BASE(a3),d0
	move.l	PE_LEN(a3),d1
	bsr	fwriteall
	bcs	.cerr
	btst	#0,PE_LEN+3(a3)
	beq	.sn
	move.l	#onebyte,d0
	clr.b	onebyte
	moveq	#1,d1
	bsr	fwrite
	bcs	.cerr
.sn:	addq.w	#1,d7
	cmp.w	#256,d7
	blo	.s
	moveq	#0,d5			; the events: how many (the grid's cells, in order)
	move.l	#GRID,a1
	move.l	songp,d2
	lsl.l	#5,d2			; (cells)
.cc:	tst.b	(a1)
	beq	.cn
	addq.l	#1,d5
.cn:	addq.l	#8,a1
	subq.l	#1,d2
	bne	.cc
	move.l	d5,FBUF
	move.l	#FBUF,d0
	moveq	#4,d1
	bsr	fwrite
	bcs	.cerr
	lea	FBUF,a0			; then each, a buffer at a time
	move.l	#GRID,a1
	moveq	#0,d5			; D5: the pulse
.p:	moveq	#0,d6			; D6: the track
.t:	tst.b	(a1)
	beq	.tn
	move.b	d6,(a0)+
	move.b	CE_NOTE(a1),(a0)+
	move.w	d5,(a0)+
	move.b	CE_VOL(a1),(a0)+
	move.b	CE_PAN(a1),(a0)+
	move.b	CE_FILT(a1),(a0)+
	move.b	CE_FLAGS(a1),(a0)+
	move.w	CE_LEN(a1),(a0)+
	cmpa.l	#FBUF+FBUFSZ-10,a0
	blo	.tn
	bsr	.flush
	bcs	.cerr
.tn:	addq.l	#8,a1
	addq.w	#1,d6
	cmp.w	#NTRK,d6
	blo	.t
	addq.w	#1,d5
	cmp.w	songp+2,d5
	blo	.p
	bsr	.flush
	bcs	.cerr
	moveq	#0,d5			; the global events: how many, then each
	move.l	#GLOB,a1
	move.l	songp,d2
.gc:	tst.b	(a1)
	beq	.gc1
	addq.l	#1,d5
.gc1:	addq.l	#8,a1
	subq.l	#1,d2
	bne	.gc
	move.l	d5,FBUF
	move.l	#FBUF,d0
	moveq	#4,d1
	bsr	fwrite
	bcs	.cerr
	lea	FBUF,a0
	move.l	#GLOB,a1
	moveq	#0,d5
.gp:	tst.b	(a1)
	beq	.gn
	move.w	d5,(a0)+
	move.b	GC_FLAGS(a1),(a0)+
	move.b	GC_SWING(a1),(a0)+
	move.w	GC_TEMPO(a1),(a0)+
	cmpa.l	#FBUF+FBUFSZ-6,a0
	blo	.gn
	bsr	.flush
	bcs	.cerr
.gn:	addq.l	#8,a1
	addq.w	#1,d5
	cmp.w	songp+2,d5
	blo	.gp
	bsr	.flush
	bcs	.cerr
	bsr	fclose
	lea	name,a1			; the song's name: the file's
	bsr	songfrom
	clr.w	dirty
	bsr	drawtitle
	lea	s_saved(pc),a0
	bsr	message
	bra	.r
.cerr:	bsr	fclose
.mli:	bsr	mlierror
.r:	movem.l	(sp)+,d0-d7/a0-a3
	rts
.flush:	move.l	a0,d1			; the buffer (to A0) written
	sub.l	#FBUF,d1
	lea	FBUF,a0
	beq	.f0
	move.l	a0,d0
	bra	fwrite
.f0:	rts
; Z clear if palette entry D0 has a sound (A3: the entry)
.has:	move.w	d0,-(sp)
	lsl.w	#6,d0
	lea	PAL,a3
	adda.w	d0,a3
	move.w	(sp)+,d0
	tst.l	PE_BASE(a3)
	rts

; songname: what follows the last "/" of the string at A1 (15 characters at most)
songfrom:
	movem.l	d0-d1/a0-a1,-(sp)
	move.l	a1,a0
.l:	move.b	(a0)+,d0
	beq	.e
	cmp.b	#'/',d0
	bne	.l
	move.l	a0,a1
	bra	.l
.e:	lea	songname,a0
	moveq	#14,d1
.c:	move.b	(a1)+,(a0)+
	dbeq	d1,.c
	clr.b	(a0)
	movem.l	(sp)+,d0-d1/a0-a1
	rts

; LOAD: the file named in path (its name in name): a song, or a MOD to import. Its start
; is looked at first (nothing's lost if it's neither); then the song and the sounds are
; cleared, and it's read whole to the top of memory: its samples stay there
loadfile:
	movem.l	d0-d7/a0-a3,-(sp)
	lea	s_loading(pc),a0
	bsr	message
	bsr	fopen
	bcs	.mli
	bsr	fgeteof
	bcs	.cmli
	move.l	d0,loadsize
	cmp.l	#1084,d0		; its start to FBUF
	bls	.l1
	move.l	#1084,d0
.l1:	move.l	d0,d1
	move.l	#FBUF,d0
	bsr	fread
	bcs	.cmli
	bsr	fclose
	move.l	#FBUF,lbuf
	moveq	#1,d7			; D7: 1 a song, 0 a MOD
	cmp.l	#80,loadsize
	blo	.mod
	cmp.l	#'IMLT',FBUF
	bne	.mod
	cmp.l	#'RAK1',FBUF+4
	beq	.kind
.mod:	moveq	#0,d7
	bsr	ismod
	bcs	.not
.kind:	move.l	#MEMTOP-GRID-16*4*PPQ*ROWSZ,d0	; (room for it, and the empty song)
	cmp.l	loadsize,d0
	blo	.big
	bsr	silence
	bsr	clearpal
	bsr	initsong
	bsr	readtop
	bcs	.mli
	move.l	a0,lbuf
	move.l	a0,poolbot		; (the samples, in it, stay)
	tst.w	d7
	beq	.m
	bsr	songmem
	bra	.r
.m:	bsr	ismod			; (again, where it is now)
	bsr	modimport
	bra	.r
.not:	lea	s_notsong(pc),a0
	bsr	message
	bra	.r
.big:	lea	s_toobig(pc),a0
	bsr	message
	bra	.r
.cmli:	bsr	fclose
.mli:	bsr	mlierror
.r:	movem.l	(sp)+,d0-d7/a0-a3
	rts

; the grid cleared for D0 pulses of the file at lbuf (fewer if memory's short: up to the
; file, MAXP at most): mmaxp = how many
prepgrid:
	movem.l	d0-d2,-(sp)
	move.l	lbuf,d1
	sub.l	#GRID,d1
	lsr.l	#8,d1
	cmp.l	d1,d0
	bls	.1
	move.l	d1,d0
.1:	cmp.l	#MAXP,d0
	bls	.2
	move.l	#MAXP,d0
.2:	move.w	d0,mmaxp
	move.l	d0,d1
	lsl.l	#8,d1
	beq	.r
	move.l	d1,-(sp)
	move.l	#GRID,d0
	moveq	#0,d2
	bsr	dmafill
	move.l	(sp)+,d1
	add.l	#GRID,d1
	cmp.l	gridkeep,d1
	bls	.r
	move.l	d1,gridkeep
.r:	movem.l	(sp)+,d0-d2
	rts

; after loading: the samples packed at the top, the song made as long as it is (bars), the
; cells past its end let go, no undo history
loaded:
	bsr	compact
	bsr	derive
	move.l	gridhi,gridkeep
	bra	resetundo

; the song file at lbuf (loadsize bytes; the song and the palette cleared) loaded: its
; settings, its sounds (their samples left where they are) and its events
songmem:
	movem.l	d0-d7/a0-a4,-(sp)
	move.l	lbuf,a2
	move.l	a2,a4			; A4: the end
	add.l	loadsize,a4
	lea	8(a2),a0		; the settings, kept within their ranges
	lea	settab(pc),a1
.st:	move.l	(a1)+,d0
	beq	.sd
	move.l	d0,a3
	move.w	(a0)+,d1
	cmp.w	(a1)+,d1
	bge	.s1
	move.w	-2(a1),d1
.s1:	cmp.w	(a1)+,d1
	ble	.s2
	move.w	-2(a1),d1
.s2:	move.w	d1,(a3)
	bra	.st
.sd:	lea	32(a2),a0
	lea	trksnd,a1
	moveq	#NTRK-1,d0
.ts:	move.b	(a0)+,(a1)+
	dbra	d0,.ts
	move.l	64(a2),mute
	move.l	68(a2),solo
	move.w	72(a2),d7		; D7: the sounds
	lea	80(a2),a0
	subq.w	#1,d7
	bmi	.ev
.s:	lea	40(a0),a1		; each sound: its header, its samples
	cmpa.l	a4,a1
	bhi	.short
	move.l	8(a0),d1
	lea	(a1,d1.l),a3
	cmpa.l	a4,a3
	bhi	.short
	moveq	#0,d0
	move.b	1(a0),d0
	lsl.w	#6,d0
	lea	PAL,a3
	adda.w	d0,a3
	move.l	a1,PE_BASE(a3)
	move.l	d1,PE_LEN(a3)
	move.l	12(a0),PE_LS(a3)
	move.l	16(a0),PE_LE(a3)
	move.w	4(a0),PE_RATE(a3)
	move.b	3(a0),PE_ROOT(a3)
	movem.l	a0-a1,-(sp)
	lea	20(a0),a0
	lea	PE_NAME(a3),a1
	moveq	#14,d0
.nm:	move.b	(a0)+,(a1)+
	dbra	d0,.nm
	clr.b	(a1)
	movem.l	(sp)+,a0-a1
	addq.l	#1,d1
	and.l	#-2,d1
	lea	(a1,d1.l),a0
	dbra	d7,.s
.ev:	moveq	#0,d0			; the grid: the song's pulses
	move.w	bars,d0
	mulu	qpm,d0
	mulu	#PPQ,d0
	bsr	prepgrid
	lea	4(a0),a1		; the events: how many, then each
	cmpa.l	a4,a1
	bhi	.short
	move.l	(a0),d7
	move.l	a1,a0
.e:	tst.l	d7
	beq	.done
	lea	10(a0),a1
	cmpa.l	a4,a1
	bhi	.short
	moveq	#0,d0			; its cell, if it's inside a track
	move.b	(a0),d0
	and.w	#NTRK-1,d0
	move.w	2(a0),d1
	cmp.w	mmaxp,d1
	bhs	.e3
	cmp.b	#12,1(a0)
	blo	.e3
	bsr	celladdr
	move.l	d0,a3
	move.b	1(a0),CE_NOTE(a3)
	move.b	4(a0),CE_VOL(a3)
	move.b	5(a0),CE_PAN(a3)
	move.b	6(a0),CE_FILT(a3)
	move.b	7(a0),CE_FLAGS(a3)
	move.w	8(a0),d0
	bne	.e4
	moveq	#1,d0
.e4:	move.w	d0,CE_LEN(a3)
.e3:	move.l	a1,a0
	subq.l	#1,d7
	bra	.e
.done:	lea	4(a0),a1		; the global events (if the file has them): how many,
	cmpa.l	a4,a1			; then each
	bhi	.gd
	move.l	(a0),d7
	move.l	a1,a0
.g:	tst.l	d7
	beq	.gd
	lea	6(a0),a1
	cmpa.l	a4,a1
	bhi	.short
	move.w	(a0),d1
	cmp.w	mmaxp,d1
	bhs	.g3
	moveq	#-1,d0
	bsr	celladdr
	move.l	d0,a3
	move.b	2(a0),d2		; (each change only if it's in range)
	and.b	#3,d2
	move.w	4(a0),d0
	cmp.w	#32,d0
	blo	.g1
	cmp.w	#287,d0
	bls	.g2
.g1:	bclr	#0,d2
	moveq	#0,d0
.g2:	move.w	d0,GC_TEMPO(a3)
	move.b	3(a0),d0
	cmp.b	#50,d0
	blo	.g4
	cmp.b	#75,d0
	bls	.g5
.g4:	bclr	#1,d2
	moveq	#0,d0
.g5:	move.b	d0,GC_SWING(a3)
	move.b	d2,GC_FLAGS(a3)
	beq	.g3
	move.w	#1,gany
.g3:	move.l	a1,a0
	subq.l	#1,d7
	bra	.g
.gd:	lea	s_songloaded(pc),a0
	bra	.fin
.short:	lea	s_short(pc),a0
.fin:	move.l	a0,-(sp)
	bsr	loaded
	lea	name,a1
	bsr	songfrom
	clr.w	dirty
	bsr	settempo
	bsr	setmix
	bsr	setmutes
	bsr	pos0
	bsr	drawall
	move.l	(sp)+,a0
	bsr	message
	movem.l	(sp)+,d0-d7/a0-a4
	rts

; the settings in a song file, in order: where each goes, its least and most
settab:	dc.l	bpm
	dc.w	32,287
	dc.l	qpm
	dc.w	1,32
	dc.l	swing
	dc.w	50,75
	dc.l	bars
	dc.w	1,MAXP/PPQ
	dc.l	roll
	dc.w	0,6
	dc.l	loopon
	dc.w	0,1
	dc.l	step
	dc.w	0,16
	dc.l	octave
	dc.w	0,8
	dc.l	mix
	dc.w	0,5
	dc.l	0

; ---- MOD files --------------------------------------------------------------------------

; Carry clear if the file at lbuf (its start, at least) is a MOD: a 31 sample one (its tag at 1080: M.K., M!K!, FLT4,
; 4CHN, 6CHN, 8CHN, FLT8, OKTA, CD81, nCHN or nnCH) or an old 15 sample one (no tag, the
; sizes adding up). Sets mnch, mnsamp, msonglen, morder, mpat, mnpat, mrowb, msamp
ismod:
	movem.l	d0-d3/a0-a2,-(sp)
	move.l	lbuf,a0
	cmp.l	#1084,loadsize
	blo	.old
	move.l	1080(a0),d0
	lea	modtags(pc),a1
.t:	move.l	(a1)+,d1
	beq	.xx
	move.w	(a1)+,d2
	cmp.l	d1,d0
	bne	.t
	bra	.nch
.xx:	cmp.w	#'CH',d0		; "nnCH"
	bne	.x1
	moveq	#0,d1
	move.b	1080(a0),d1
	sub.b	#'0',d1
	cmp.b	#9,d1
	bhi	.old
	mulu	#10,d1
	moveq	#0,d2
	move.b	1081(a0),d2
	sub.b	#'0',d2
	cmp.b	#9,d2
	bhi	.old
	add.w	d1,d2
	bra	.nch
.x1:	and.l	#$ffffff,d0		; "nCHN"
	cmp.l	#'CHN',d0
	bne	.old
	moveq	#0,d2
	move.b	1080(a0),d2
	sub.b	#'0',d2
.nch:	tst.w	d2
	beq	.old
	cmp.w	#32,d2
	bhi	.old
	move.w	d2,mnch
	move.w	#31,mnsamp
	lea	950(a0),a1
	lea	1084(a0),a2
	bra	.geo
.old:	cmp.l	#600,loadsize		; 15 samples: their volumes 0-64
	blo	.no
	move.w	#4,mnch
	move.w	#15,mnsamp
	lea	20+25(a0),a1
	moveq	#14,d0
.ov:	cmp.b	#64,(a1)
	bhi	.no
	lea	30(a1),a1
	dbra	d0,.ov
	lea	470(a0),a1
	lea	600(a0),a2
.geo:	moveq	#0,d0			; the song's length: 1-128
	move.b	(a1),d0
	beq	.no
	cmp.w	#128,d0
	bhi	.no
	move.w	d0,msonglen
	addq.l	#2,a1
	move.l	a1,morder
	move.l	a2,mpat
	moveq	#0,d1			; the patterns: the highest in the order table, + 1
	moveq	#127,d2
.o:	moveq	#0,d3
	move.b	(a1)+,d3
	cmp.w	d1,d3
	bls	.o1
	move.w	d3,d1
.o1:	dbra	d2,.o
	cmp.w	#127,d1
	bhi	.no
	addq.w	#1,d1
	move.w	d1,mnpat
	move.w	mnch,d0			; the samples follow the patterns (in the file)
	lsl.w	#2,d0
	move.w	d0,mrowb
	lsl.w	#6,d0
	mulu	d1,d0
	add.l	a2,d0
	move.l	d0,msamp
	move.l	loadsize,d1
	add.l	a0,d1
	cmp.l	d1,d0
	bhi	.no
	movem.l	(sp)+,d0-d3/a0-a2
	andi	#$fe,ccr
	rts
.no:	movem.l	(sp)+,d0-d3/a0-a2
	ori	#1,ccr
	rts

; the MOD at lbuf made into a song (the song and the palette cleared). Its samples (left
; where they are) become palette entries 0-30 (rate 8287 Hz at C-2, finetune kept, root note 60, the loop); the order
; table is played through, pattern after pattern (breaks and jumps followed; a jump back
; ends it), each row a 16th (6 pulses) in the song, so every measure is there in the
; roll. Each channel's notes with each sample are a track (32 at most); a note lasts until
; the channel's next note or cut, and is cut there (its end CUT). The tempo is the first
; row's, and each change after it (Fxx: speed and tempo) a global event; the volume from the sample, or the note's Cxx; the pan from
; the Amiga's (channels 1 and 4 left, 2 and 3 right). Other effects are left out
modimport:
	movem.l	d0-d7/a0-a5,-(sp)
	move.l	#MAXP,d0		; the grid: as long as can be
	bsr	prepgrid
	lea	FBUF,a0			; the tables: each channel's tracks (by sample), the
	move.w	#1023,d0		; channels, the samples
.f:	move.b	#$ff,(a0)+
	dbra	d0,.f
	move.w	#(MCOUNT+2048-1024)/4-1,d0	; (and each pair's notes)
.z:	clr.l	(a0)+
	dbra	d0,.z
	move.l	msamp,a1		; A1: the samples, A2: their headers, A5: the end
	move.l	lbuf,a2
	move.l	a2,a5
	add.l	loadsize,a5
	lea	20(a2),a2
	moveq	#0,d7			; D7: the sample
.smp:	moveq	#0,d1
	move.w	22(a2),d1		; its length (in words)
	add.l	d1,d1
	move.l	d1,d6			; D6: its length in the file
	move.l	a5,d0			; (what of it the file has)
	sub.l	a1,d0
	ble	.skip
	cmp.l	d0,d1
	bls	.s1
	move.l	d0,d1
.s1:	cmp.l	#2,d1
	bls	.skip
	move.w	d7,d0
	lsl.w	#6,d0
	lea	PAL,a3
	adda.w	d0,a3
	move.l	a1,PE_BASE(a3)
	move.l	d1,PE_LEN(a3)
	moveq	#0,d3			; the loop: from its start, its length (words)
	move.w	26(a2),d3
	add.l	d3,d3
	moveq	#0,d4
	move.w	28(a2),d4
	add.l	d4,d4
	cmp.l	#2,d4
	bls	.nl
	add.l	d3,d4
	subq.l	#1,d4
	cmp.l	d1,d4
	blo	.l1
	move.l	d1,d4
	subq.l	#1,d4
.l1:	cmp.l	d4,d3
	bhs	.nl
	move.l	d3,PE_LS(a3)
	move.l	d4,PE_LE(a3)
	bra	.ld
.nl:	clr.l	PE_LS(a3)
	clr.l	PE_LE(a3)
.ld:	moveq	#0,d0			; the rate: 8287 Hz, finetuned
	move.b	24(a2),d0
	and.w	#15,d0
	add.w	d0,d0
	lea	fttab(pc),a0
	move.w	(a0,d0.w),d0
	mulu	#8287,d0
	moveq	#15,d3
	lsr.l	d3,d0
	move.w	d0,PE_RATE(a3)
	move.b	#60,PE_ROOT(a3)
	lea	PE_NAME(a3),a0		; its name (what can be shown, upper case)
	move.l	a2,a4
	moveq	#14,d3
.nm:	move.b	(a4)+,d0
	beq	.nme
	cmp.b	#32,d0
	blo	.nmx
	cmp.b	#126,d0
	bls	.nmp
.nmx:	moveq	#' ',d0
.nmp:	bsr	upper
	move.b	d0,(a0)+
	dbra	d3,.nm
.nme:	clr.b	(a0)
	lea	PE_NAME(a3),a0		; (nothing, or spaces: "SAMPLE nn")
.sp:	move.b	(a0)+,d0
	beq	.unnamed
	cmp.b	#' ',d0
	beq	.sp
	bra	.named
.unnamed:
	lea	PE_NAME(a3),a0
	lea	s_sample(pc),a4
.un:	move.b	(a4)+,(a0)+
	bne	.un
	subq.l	#1,a0
	moveq	#0,d0
	move.w	d7,d0
	addq.w	#1,d0
	movem.l	d1,-(sp)
	moveq	#2,d1
	bsr	putnum
	movem.l	(sp)+,d1
.named:	lea	FBUF+1280,a0		; its volume (0-64)
	move.w	d7,d0
	add.w	d0,d0
	move.b	25(a2),d3
	cmp.b	#64,d3
	bls	.v
	moveq	#64,d3
.v:	move.b	d3,(a0,d0.w)
.skip:	adda.l	d6,a1
	lea	30(a2),a2
	addq.w	#1,d7
	cmp.w	mnsamp,d7
	blo	.smp
	clr.w	ntr
	clr.w	mshare
	clr.w	mpass			; first each channel's notes with each sample counted,
	bsr	modwalk			; then the tracks for them, then the notes (and the
	bsr	modalloc		; tempo: the first row's, then its changes)
	move.w	#6,mspeed		; (the speed and tempo as the MOD starts: Fxx changes
	move.w	#125,mtempo		; them as it plays)
	move.w	#-1,mlastq
	move.w	#1,mpass
	bsr	modwalk			; (D5: the pulses)
.end:	lea	FBUF+1024,a0		; each channel's last note: to the end
	moveq	#0,d7
.cl:	move.l	4(a0),d0
	beq	.cn
	move.l	d0,a1
	move.w	d5,d1
	sub.w	2(a0),d1
	bgt	.c1
	moveq	#1,d1
.c1:	move.w	d1,CE_LEN(a1)
.cn:	addq.l	#8,a0
	addq.w	#1,d7
	cmp.w	mnch,d7
	blo	.cl
	moveq	#0,d0			; the song: whole measures of 4 quarters
	move.w	d5,d0
	add.l	#4*PPQ-1,d0
	divu	#4*PPQ,d0
	tst.w	d0
	bne	.m1
	moveq	#1,d0
.m1:	move.w	d0,bars
	tst.w	mshare
	beq	.m2
	bsr	modclamp
.m2:	bsr	moddecim
	bsr	loaded
	lea	name,a1
	bsr	songfrom
	move.w	#1,dirty
	bsr	settempo
	bsr	setmix
	bsr	setmutes
	bsr	pos0
	bsr	drawall
	lea	strbuf,a0		; "MOD IMPORTED: n TRACKS, n NOTES" (", n LEFT OUT")
	lea	s_modok(pc),a1		; (", CUT AT 256 MEASURES")
	bsr	strcpy
	moveq	#0,d0
	move.w	ntr,d0
	bsr	putdec
	lea	s_tracks(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	mnotes,d0
	bsr	putdec
	lea	s_notes(pc),a1
	bsr	strcpy
	tst.w	mdrop
	beq	.d1
	lea	s_comma(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	mdrop,d0
	bsr	putdec
	lea	s_leftout(pc),a1
	bsr	strcpy
.d1:	tst.w	mshare
	beq	.d3
	lea	s_shared(pc),a1
	bsr	strcpy
.d3:	tst.w	mtrunc
	beq	.d2
	lea	s_modcut(pc),a1
	bsr	strcpy
.d2:	lea	strbuf,a0
	bsr	message
	movem.l	(sp)+,d0-d7/a0-a5
	rts

; the order table played through (pass mpass: 0 counts each channel's notes with each
; sample, 1 makes them): D5 = the pulses
modwalk:
	lea	FBUF+1024,a0		; the channels: no sample, no note
	moveq	#255/4,d0
.cz:	clr.l	(a0)+
	dbra	d0,.cz
	clr.w	mord			; the orders, played through
	clr.w	mstart
	clr.w	mnotes
	clr.w	mdrop
	clr.w	mtrunc
	moveq	#0,d5			; D5: the pulse
.ord:	move.w	mord,d0
	cmp.w	msonglen,d0
	bhs	.r
	move.l	morder,a0
	moveq	#0,d1
	move.b	(a0,d0.w),d1
	move.w	mrowb,d0
	lsl.w	#6,d0
	mulu	d0,d1
	add.l	mpat,d1
	move.l	d1,mpatp
	move.w	mstart,d6		; D6: the row
	clr.w	mstart
.row:	cmp.w	#64,d6
	bhs	.nexto
	move.w	d5,d0
	addq.w	#6,d0
	cmp.w	mmaxp,d0
	bhi	.trunc
	move.w	#-1,mbrk
	move.w	#-1,mjump
	move.l	mpatp,a2
	move.w	d6,d0
	mulu	mrowb,d0
	adda.l	d0,a2
	tst.w	mpass			; (making the notes: the row's tempo too)
	beq	.c0
	bsr	modfx
.c0:	moveq	#0,d7			; D7: the channel
.ch:	bsr	modcell
	addq.l	#4,a2
	addq.w	#1,d7
	cmp.w	mnch,d7
	blo	.ch
	addq.w	#6,d5
	move.w	mjump,d0		; Bxx: a jump (back: the song ends)
	bmi	.nj
	cmp.w	mord,d0
	bls	.r
	move.w	d0,mord
	move.w	mbrk,d0
	bpl	.js
	moveq	#0,d0
.js:	move.w	d0,mstart
	bra	.ord
.nj:	move.w	mbrk,d0			; Dxx: on to the next order, at that row
	bmi	.nb
	move.w	d0,mstart
	addq.w	#1,mord
	bra	.ord
.nb:	addq.w	#1,d6
	bra	.row
.nexto:	addq.w	#1,mord
	bra	.ord
.trunc:	move.w	#1,mtrunc
.r:	rts

; the row at A2 (pulse D5): its Fxx set the speed (under 32) or the tempo (32 on). The
; tempo they make (a quarter is 4 rows: the tempo x 6 / the speed, 32-287) is the song's at
; the first row; after it, a change is a global event
modfx:
	movem.l	d0-d2/a2,-(sp)
	move.w	mnch,d2
	subq.w	#1,d2
.fx:	move.b	2(a2),d0
	and.b	#15,d0
	cmp.b	#15,d0
	bne	.fn
	moveq	#0,d0
	move.b	3(a2),d0
	beq	.fn			; (F00: stop, left out)
	cmp.w	#32,d0
	bhs	.ft
	move.w	d0,mspeed
	bra	.fn
.ft:	move.w	d0,mtempo
.fn:	addq.l	#4,a2
	dbra	d2,.fx
	move.w	mtempo,d0
	mulu	#6,d0
	divu	mspeed,d0
	cmp.w	#32,d0
	bhs	.b1
	moveq	#32,d0
.b1:	cmp.w	#287,d0
	bls	.b2
	move.w	#287,d0
.b2:	tst.w	mlastq
	bpl	.ch
	move.w	d0,bpm			; (the first row: the song's)
	move.w	d0,mlastq
	bra	.r
.ch:	cmp.w	mlastq,d0
	beq	.r
	move.w	d0,mlastq
	moveq	#0,d1
	move.w	d5,d1
	lsl.l	#3,d1
	add.l	#GLOB,d1
	move.l	d1,a2
	bset	#0,GC_FLAGS(a2)
	move.w	d0,GC_TEMPO(a2)
	move.w	#1,gany
.r:	movem.l	(sp)+,d0-d2/a2
	rts

; the tracks for the pairs (channel, sample) that play notes: first each sample gets one,
; for the channel that plays it most; then the busiest other pairs, while there are
; tracks; the others share their sample's first track (mshare)
modalloc:
	movem.l	d0-d5/a0-a2,-(sp)
	lea	FBUF+MCOUNT,a0		; A0: the notes, A1: the tracks (by pair), A2: their sounds
	lea	FBUF,a1
	lea	trksnd,a2
	moveq	#0,d1			; D1: the sample
.s:	moveq	#0,d4			; (the most notes, by channel D3)
	moveq	#-1,d3
	moveq	#0,d2
.c:	move.w	d2,d0
	lsl.w	#5,d0
	add.w	d1,d0
	add.w	d0,d0
	move.w	(a0,d0.w),d5
	cmp.w	d4,d5
	bls	.cn
	move.w	d5,d4
	move.w	d2,d3
.cn:	addq.w	#1,d2
	cmp.w	mnch,d2
	blo	.c
	tst.w	d3
	bmi	.sn
	move.w	d3,d0
	lsl.w	#5,d0
	add.w	d1,d0
	move.w	ntr,d2
	move.b	d2,(a1,d0.w)
	move.b	d1,(a2,d2.w)
	addq.w	#1,ntr
.sn:	addq.w	#1,d1
	cmp.w	mnsamp,d1
	blo	.s
.more:	cmp.w	#NTRK,ntr		; the busiest pair without one
	bhs	.share
	moveq	#0,d4
	moveq	#-1,d3
	moveq	#0,d0
.p:	cmp.b	#$ff,(a1,d0.w)
	bne	.pn
	move.w	d0,d2
	add.w	d2,d2
	move.w	(a0,d2.w),d5
	cmp.w	d4,d5
	bls	.pn
	move.w	d5,d4
	move.w	d0,d3
.pn:	addq.w	#1,d0
	cmp.w	#1024,d0
	blo	.p
	tst.w	d3
	bmi	.r
	move.w	ntr,d2
	move.b	d2,(a1,d3.w)
	and.w	#31,d3
	move.b	d3,(a2,d2.w)
	addq.w	#1,ntr
	bra	.more
.share:	moveq	#0,d0			; the rest: their sample's first track
.h:	cmp.b	#$ff,(a1,d0.w)
	bne	.hn
	move.w	d0,d2
	add.w	d2,d2
	tst.w	(a0,d2.w)
	beq	.hn
	move.w	d0,d1
	and.w	#31,d1
	moveq	#0,d2
.f:	cmp.b	(a2,d2.w),d1
	beq	.fd
	addq.w	#1,d2
	cmp.w	ntr,d2
	blo	.f
	bra	.hn
.fd:	move.b	d2,(a1,d0.w)
	move.w	#1,mshare
.hn:	addq.w	#1,d0
	cmp.w	#1024,d0
	blo	.h
.r:	movem.l	(sp)+,d0-d5/a0-a2
	rts

; channels sharing a track: each of its notes ends by the next one's start (D5: the
; song's pulses)
modclamp:
	movem.l	d0-d4/a0-a1,-(sp)
	moveq	#0,d4			; D4: the track
.t:	move.w	d4,d0
	moveq	#0,d1
	bsr	celladdr
	move.l	d0,a0
	sub.l	a1,a1			; A1: its note before, at pulse D3
	moveq	#0,d1			; D1: the pulse
.p:	cmp.w	d5,d1
	bhs	.tn
	tst.b	(a0)
	beq	.n
	move.l	a1,d0
	beq	.k
	move.w	d1,d0
	sub.w	d3,d0
	cmp.w	CE_LEN(a1),d0
	bhs	.k
	move.w	d0,CE_LEN(a1)
.k:	move.l	a0,a1
	move.w	d1,d3
.n:	lea	ROWSZ(a0),a0
	addq.w	#1,d1
	bra	.p
.tn:	addq.w	#1,d4
	cmp.w	ntr,d4
	blo	.t
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; the MOD's cell at A2: channel D7, at pulse D5. A sample number makes it the channel's;
; a period plays a note with the channel's sample (on its track); Bxx, Dxx set mjump,
; mbrk; C00 and ECx cut the channel's note
modcell:
	movem.l	d0-d4/a0-a1/a3,-(sp)
	lea	FBUF+1024,a3		; A3: the channel
	move.w	d7,d0
	lsl.w	#3,d0
	adda.w	d0,a3
	moveq	#0,d1			; D1: the sample
	move.b	(a2),d1
	and.b	#$f0,d1
	move.b	2(a2),d0
	lsr.b	#4,d0
	or.b	d0,d1
	moveq	#0,d2			; D2: the period
	move.b	(a2),d2
	and.w	#15,d2
	lsl.w	#8,d2
	move.b	1(a2),d2
	moveq	#0,d3			; D3: the effect, D4: its parameter
	move.b	2(a2),d3
	and.w	#15,d3
	moveq	#0,d4
	move.b	3(a2),d4
	tst.w	d1
	beq	.ns
	cmp.w	mnsamp,d1
	bhi	.ns
	move.b	d1,(a3)
.ns:	cmp.w	#$b,d3			; Bxx: a jump to order xx
	bne	.e1
	move.w	d4,mjump
.e1:	cmp.w	#$d,d3			; Dxx: a break to row xx (in decimal)
	bne	.e2
	move.w	d4,d0
	lsr.w	#4,d0
	mulu	#10,d0
	move.w	d4,d1
	and.w	#15,d1
	add.w	d1,d0
	cmp.w	#63,d0
	bls	.e1b
	moveq	#0,d0
.e1b:	move.w	d0,mbrk
.e2:	tst.w	d2			; a note?
	beq	.nonote
	moveq	#0,d1
	move.b	(a3),d1
	beq	.nonote
	subq.w	#1,d1			; D1: the sample (0-30)
	move.w	d1,d0
	lsl.w	#6,d0
	lea	PAL,a0
	tst.l	PE_BASE(a0,d0.w)
	beq	.nonote
	tst.w	mpass
	bne	.p2
	lea	FBUF+MCOUNT,a0		; (counting: one more for the pair)
	move.w	d7,d0
	lsl.w	#5,d0
	add.w	d1,d0
	add.w	d0,d0
	addq.w	#1,(a0,d0.w)
	bra	.r
.p2:	bsr	.close			; the channel's note before ends here
	lea	FBUF+1280,a0		; the volume: the sample's, or Cxx
	move.w	d1,d0
	add.w	d0,d0
	adda.w	d0,a0
	moveq	#0,d0
	move.b	(a0),d0
	cmp.w	#$c,d3
	bne	.vol
	move.w	d4,d0
	cmp.w	#64,d0
	bls	.vol
	moveq	#64,d0
.vol:	mulu	#99,d0			; (0-64 to 0-99)
	lsr.w	#6,d0
	move.w	d0,mvol
	move.w	d2,d0			; the note
	bsr	pernote
	cmp.b	1(a0),d0		; (the highest the sample plays)
	bls	.mx
	move.b	d0,1(a0)
.mx:	move.w	d0,mnote
	lea	FBUF,a0			; its track: the channel's with this sample
	move.w	d7,d0
	lsl.w	#5,d0
	add.w	d1,d0
	moveq	#0,d3
	move.b	(a0,d0.w),d3
	cmp.b	#$ff,d3
	bne	.got
	move.w	ntr,d3			; (a new one)
	cmp.w	#NTRK,d3
	bhs	.drop
	move.b	d3,(a0,d0.w)
	addq.w	#1,ntr
	lea	trksnd,a0
	move.b	d1,(a0,d3.w)
.got:	move.w	d3,d0
	move.w	d5,d1
	bsr	celladdr
	move.l	d0,a1
	move.b	mnote+1,CE_NOTE(a1)
	move.b	mvol+1,CE_VOL(a1)
	moveq	#25,d0			; the pan: channels 1, 4 (and 5, 8 ...) left
	move.w	d7,d1
	and.w	#3,d1
	beq	.pl
	cmp.w	#3,d1
	bne	.pr
.pl:	moveq	#-25,d0
.pr:	move.b	d0,CE_PAN(a1)
	clr.b	CE_FILT(a1)
	move.w	#1,CE_LEN(a1)
	move.b	#1,CE_FLAGS(a1)
	move.w	d5,2(a3)
	move.l	a1,4(a3)
	addq.w	#1,mnotes
	bra	.r
.drop:	addq.w	#1,mdrop
	bra	.r
.nonote:
	cmp.w	#$c,d3			; C00: a cut
	bne	.ec
	tst.w	d4
	bne	.r
	bsr	.close
	bra	.r
.ec:	cmp.w	#$e,d3			; ECx: a cut x ticks into the row
	bne	.r
	move.w	d4,d0
	lsr.w	#4,d0
	cmp.w	#$c,d0
	bne	.r
	move.w	d4,d0
	and.w	#15,d0
	mulu	#6,d0
	divu	mspeed,d0
	move.w	d5,-(sp)
	add.w	d0,d5
	bsr	.close
	move.w	(sp)+,d5
.r:	movem.l	(sp)+,d0-d4/a0-a1/a3
	rts
; the channel's note (if any) ends at pulse D5
.close:	move.l	d0,-(sp)
	move.l	4(a3),d0
	beq	.c0
	move.l	a1,-(sp)
	move.l	d0,a1
	move.w	d5,d0
	sub.w	2(a3),d0
	bgt	.c1
	moveq	#1,d0
.c1:	move.w	d0,CE_LEN(a1)
	move.l	(sp)+,a1
	clr.l	4(a3)
.c0:	move.l	(sp)+,d0
	rts

; D0 = the note (C-1 of the MOD's 3 octaves is 48) whose period is nearest D0
pernote:
	movem.l	d1-d4/a0,-(sp)
	lea	pertab(pc),a0
	moveq	#0,d1			; D1: the best, D2: how far it is
	move.w	#$7fff,d2
	moveq	#0,d3
.l:	move.w	(a0)+,d4
	sub.w	d0,d4
	bpl	.p
	neg.w	d4
.p:	cmp.w	d2,d4
	bhs	.n
	move.w	d4,d2
	move.w	d3,d1
.n:	addq.w	#1,d3
	cmp.w	#36,d3
	blo	.l
	move.w	d1,d0
	add.w	#48,d0
	movem.l	(sp)+,d1-d4/a0
	rts

; each MOD sample whose highest note would pass 28000 Hz: halved (every other sample, half
; the rate)
moddecim:
	movem.l	d0-d4/a0-a3,-(sp)
	moveq	#0,d3			; D3: the sample
.s:	lea	FBUF+1280,a0
	move.w	d3,d0
	add.w	d0,d0
	moveq	#0,d1
	move.b	1(a0,d0.w),d1
	beq	.n
	move.w	d3,d0
	lsl.w	#6,d0
	lea	PAL,a3
	adda.w	d0,a3
	move.l	PE_BASE(a3),d0
	beq	.n
	sub.w	#60,d1
	move.w	PE_RATE(a3),d2
	bsr	noterate
	cmp.l	#28000,d2
	blo	.n
	move.l	d0,a0			; halved, in place
	move.l	d0,a1
	move.l	PE_LEN(a3),d4
	lsr.l	#1,d4
	move.l	d4,PE_LEN(a3)
	beq	.n
.h:	move.b	(a1),(a0)+
	addq.l	#2,a1
	subq.l	#1,d4
	bne	.h
	move.l	PE_LS(a3),d0
	lsr.l	#1,d0
	move.l	d0,PE_LS(a3)
	move.l	PE_LE(a3),d0
	lsr.l	#1,d0
	move.l	d0,PE_LE(a3)
	cmp.l	PE_LS(a3),d0
	bhi	.lp
	clr.l	PE_LS(a3)
	clr.l	PE_LE(a3)
.lp:	move.w	PE_RATE(a3),d0
	lsr.w	#1,d0
	move.w	d0,PE_RATE(a3)
.n:	addq.w	#1,d3
	cmp.w	mnsamp,d3
	blo	.s
	movem.l	(sp)+,d0-d4/a0-a3
	rts

; the MOD tags with their channels
modtags:
	dc.l	'M.K.'
	dc.w	4
	dc.l	'M!K!'
	dc.w	4
	dc.l	'FLT4'
	dc.w	4
	dc.l	'4CHN'
	dc.w	4
	dc.l	'6CHN'
	dc.w	6
	dc.l	'8CHN'
	dc.w	8
	dc.l	'FLT8'
	dc.w	8
	dc.l	'OKTA'
	dc.w	8
	dc.l	'CD81'
	dc.w	8
	dc.l	0
; the periods of the MOD's 3 octaves (finetune 0), C-1 to B-3
pertab:	dc.w	856,808,762,720,678,640,604,570,538,508,480,453
	dc.w	428,404,381,360,339,320,302,285,269,254,240,226
	dc.w	214,202,190,180,170,160,151,143,135,127,120,113

; ---- drawing ----------------------------------------------------------------------------

drawall:
	movem.l	d0-d4/a0-a1,-(sp)
	bsr	evmodeis		; (the event's fields drawn for the cursor's track)
	move.w	d0,evmode
	moveq	#0,d0			; the paper
	moveq	#0,d1
	move.w	#480,d2
	move.w	#272,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	bsr	drawtitle
	lea	labels,a1		; the labels shown in this view
.l:	move.w	(a1)+,d0
	bmi	.ld
	move.w	(a1)+,d1
	move.l	(a1)+,a0
	move.w	(a1)+,d2
	bsr	inview
	beq	.l
	move.w	#C_LABEL,d2
	moveq	#1,d3
	bsr	drawtext
	bra	.l
.ld:	bsr	drawbuttons
	bsr	drawvalues
	move.w	#-1,shownpos		; (the position, at the next tick)
	lea	s_helproll(pc),a0
	tst.w	view
	beq	.h
	lea	s_helpsnd(pc),a0
.h:	moveq	#0,d0
	move.w	#HELPY,d1
	move.w	#C_HELP,d2
	moveq	#1,d3
	bsr	drawtext
	tst.w	view
	bne	.s
	bsr	drawheader
	bsr	drawgrid
	bra	.r
.s:	bsr	drawsounds
.r:	movem.l	(sp)+,d0-d4/a0-a1
	rts

; Z clear if flags D2 include this view
inview:
	move.l	d3,-(sp)
	moveq	#F_ROLL,d3
	tst.w	view
	beq	.v
	moveq	#F_SOUNDS,d3
.v:	and.w	d2,d3
	beq	.r
	tst.w	view			; (the roll: F_EV, F_GL by the cursor's track)
	bne	.y
	btst	#3,d2
	beq	.g
	tst.w	curtrk
	bmi	.no
	bra	.y
.g:	btst	#4,d2
	beq	.y
	tst.w	curtrk
	bpl	.no
.y:	moveq	#1,d3
	bra	.r
.no:	moveq	#0,d3
.r:	movem.l	(sp)+,d3		; (the flags stay)
	rts

; the title line: the program, the song's name (* if it's changed), the sound device
drawtitle:
	movem.l	d0-d4/a0-a1,-(sp)
	moveq	#0,d0
	moveq	#0,d1
	move.w	#480,d2
	moveq	#ROWA-2,d3
	move.w	#C_TOP,d4
	bsr	fillrect
	lea	s_title(pc),a0
	moveq	#4,d0
	moveq	#2,d1
	move.w	#C_TITLE,d2
	moveq	#1,d3
	bsr	drawtext
	lea	strbuf,a0
	lea	s_song(pc),a1
	bsr	strcpy
	lea	songname,a1
	bsr	strcpy
	tst.w	dirty
	beq	.c
	move.b	#'*',(a0)+
	clr.b	(a0)
.c:	lea	strbuf,a0
	move.w	#140,d0
	move.w	#C_TEXT,d2
	bsr	drawtext
	lea	s_device(pc),a0
	tst.b	IO_SND_AVAILABLE
	bmi	.d
	lea	s_nodevice(pc),a0
.d:	move.w	#330,d0
	move.w	#C_INFO,d2
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; the buttons shown in this view
drawbuttons:
	movem.l	d2/a1,-(sp)
	lea	btns,a1
.b:	tst.w	(a1)
	bmi	.x
	move.w	12(a1),d2
	bsr	inview
	beq	.n
	bsr	button
.n:	lea	16(a1),a1
	bra	.b
.x:	movem.l	(sp)+,d2/a1
	rts

; the button for control D0 (if this view shows it)
drawbtn:
	movem.l	d2/a1,-(sp)
	lea	btns,a1
.b:	tst.w	(a1)
	bmi	.x
	cmp.w	6(a1),d0
	bne	.n
	move.w	12(a1),d2
	bsr	inview
	beq	.n
	bsr	button
.n:	lea	16(a1),a1
	bra	.b
.x:	movem.l	(sp)+,d2/a1
	rts

; PLAY (lit while it plays), LOOP (lit when on), the title (the song changed)
drawtransport:
	move.l	d0,-(sp)
	moveq	#B_PLAY,d0
	bsr	drawbtn
	moveq	#B_LOOP,d0
	bsr	drawbtn
	move.l	(sp)+,d0
	rts

; the button at A1 (x, y, width, control, text, flags)
button:
	movem.l	d0-d4/a0,-(sp)
	move.w	#C_BTN,d4
	move.w	6(a1),d0
	cmp.w	#B_PLAY,d0
	bne	.l1
	tst.w	playing
	beq	.c
	move.w	#C_LIT,d4
.l1:	cmp.w	#B_LOOP,d0
	bne	.c
	tst.w	loopon
	beq	.c
	move.w	#C_LIT,d4
.c:	move.l	8(a1),a0
	cmp.w	#B_ENDT,d0		; (the end's button: REL or CUT)
	bne	.vw
	lea	s_rel(pc),a0
	btst	#0,dcell+CE_FLAGS
	beq	.t
	lea	s_cut(pc),a0
	bra	.t
.vw:	cmp.w	#B_VIEW,d0		; (the view's button: the other view's name)
	bne	.t
	lea	s_sounds2(pc),a0
	tst.w	view
	beq	.t
	lea	s_roll(pc),a0
.t:	move.w	(a1),d0
	move.w	2(a1),d1
	move.w	4(a1),d2
	moveq	#BTNH,d3
	bsr	fillrect
	move.w	d1,d3			; the text centered: x + (width - 6 length) / 2
	bsr	strlen
	mulu	#6,d1
	sub.w	d1,d2
	asr.w	#1,d2
	add.w	d2,d0
	move.w	d3,d1
	addq.w	#3,d1
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a0
	rts

; the values shown in this view (the settings, the event's fields)
; the event's fields: a sound track's, or (its cursor there) the global track's
drawevbar:
	movem.l	d0-d4/a0-a1,-(sp)
	bsr	evmodeis
	cmp.w	evmode,d0
	beq	.v
	move.w	d0,evmode
	tst.w	view
	bne	.v
	moveq	#0,d0			; (the other ones: their labels and buttons)
	move.w	#EVY,d1
	move.w	#480,d2
	moveq	#BTNH,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	lea	labels,a1
.l:	move.w	(a1)+,d0
	bmi	.ld
	move.w	(a1)+,d1
	move.l	(a1)+,a0
	move.w	(a1)+,d2
	cmp.w	#EVY+3,d1
	bne	.l
	bsr	inview
	beq	.l
	move.w	#C_LABEL,d2
	moveq	#1,d3
	bsr	drawtext
	bra	.l
.ld:	lea	btns,a1
.b:	tst.w	(a1)
	bmi	.v
	cmp.w	#EVY,2(a1)
	bne	.bn
	move.w	12(a1),d2
	bsr	inview
	beq	.bn
	bsr	button
.bn:	lea	16(a1),a1
	bra	.b
.v:	movem.l	(sp)+,d0-d4/a0-a1
	bra	drawvalues

; D0 = 1 if the cursor is on the global track, else 0
evmodeis:
	moveq	#0,d0
	tst.w	curtrk
	bpl	.r
	moveq	#1,d0
.r:	rts

drawvalues:
	movem.l	d0-d4/a0-a2,-(sp)
	lea	values,a2
.v:	move.w	(a2),d0
	bmi	.x
	move.w	8(a2),d2
	bsr	inview
	beq	.n
	lea	strbuf,a0
	move.w	6(a2),d1
	add.w	d1,d1
	move.w	.tab(pc,d1.w),d1
	jsr	.tab(pc,d1.w)
	move.w	(a2),d0			; its box cleared, the text in it
	move.w	2(a2),d1
	addq.w	#3,d1
	move.w	4(a2),d2
	moveq	#8,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	lea	strbuf,a0
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	drawtext
.n:	lea	10(a2),a2
	bra	.v
.x:	moveq	#B_ENDT,d0		; (and the end's button)
	bsr	drawbtn
	movem.l	(sp)+,d0-d4/a0-a2
	rts
.tab:	dc.w	.tempo-.tab,.qpm-.tab,.bars-.tab,.roll-.tab,.swing-.tab,.mix-.tab
	dc.w	.oct-.tab,.step-.tab,.note-.tab,.vol-.tab,.pan-.tab,.filt-.tab,.len-.tab
	dc.w	.gt-.tab,.gs-.tab
.gt:	btst	#0,dgcell		; the global fields: "--" when off
	beq	.off
	move.w	dgcell+GC_TEMPO,d0
	moveq	#3,d1
	bra	.num
.gs:	btst	#1,dgcell
	beq	.off
	moveq	#0,d0
	move.b	dgcell+GC_SWING,d0
	moveq	#2,d1
	bra	.num
.off:	move.b	#'-',(a0)+
	move.b	#'-',(a0)+
	clr.b	(a0)
	rts
.tempo:	move.w	bpm,d0
	moveq	#3,d1
	bra	.num
.qpm:	move.w	qpm,d0
	moveq	#2,d1
	bra	.num
.bars:	move.w	bars,d0
	moveq	#3,d1
	bra	.num
.roll:	lea	rolltab(pc),a1
	move.w	roll,d0
	add.w	d0,d0
	move.w	(a1,d0.w),d0
	moveq	#2,d1
	bra	.num
.swing:	move.w	swing,d0
	moveq	#2,d1
	bra	.num
.oct:	move.w	octave,d0
	moveq	#1,d1
	bra	.num
.step:	move.w	step,d0
	moveq	#2,d1
	bra	.num
.vol:	moveq	#0,d0
	move.b	dcell+CE_VOL,d0
	moveq	#2,d1
	bra	.num
.filt:	moveq	#0,d0
	move.b	dcell+CE_FILT,d0
	moveq	#2,d1
	bra	.num
.len:	move.w	dcell+CE_LEN,d0
	moveq	#5,d1
.num:	and.l	#$ffff,d0
	bra	putnum
.mix:	move.b	#'/',(a0)+		; "/1" ... "/32"
	moveq	#1,d0
	move.w	mix,d1
	lsl.w	d1,d0
	bra	putdec
.note:	moveq	#0,d0
	move.b	dcell+CE_NOTE,d0
	bra	notename
.pan:	move.b	dcell+CE_PAN,d0
	bra	panname

; the position the tempo lock shows: "POS 001.01.00" (measure, quarter, pulse)
drawpos:
	movem.l	d0-d4/a0-a1,-(sp)
	lea	strbuf,a0
	lea	s_pos(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	shownpos,d0
	cmp.l	songp,d0
	blo	.in
	lea	s_end(pc),a1
	bsr	strcpy
	bra	.d
.in:	bsr	posname
.d:	move.w	#X_POS,d0
	move.w	#ROWB+3,d1
	move.w	#80,d2
	moveq	#8,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	lea	strbuf,a0
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; pulse D0 as "001.01.00" at A0 (measure and quarter from 1, the pulse in the quarter)
posname:
	movem.l	d0-d2,-(sp)
	and.l	#$ffff,d0
	divu	mlen,d0
	move.l	d0,d2
	and.l	#$ffff,d0
	addq.w	#1,d0
	moveq	#3,d1
	bsr	putnum
	move.b	#'.',(a0)+
	swap	d2
	and.l	#$ffff,d2
	divu	#PPQ,d2
	moveq	#0,d0
	move.w	d2,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	move.b	#'.',(a0)+
	swap	d2
	moveq	#0,d0
	move.w	d2,d0
	moveq	#2,d1
	bsr	putnum
	movem.l	(sp)+,d0-d2
	rts

; the tracks' headings: the number and the sound, M and S, the sound's number
drawheader:
	movem.l	d0-d7/a0-a1,-(sp)
	moveq	#0,d7			; D7: the column
.c:	move.w	d7,d6
	add.w	trkleft,d6		; D6: the track
	move.w	d7,d5
	mulu	#TRKW,d5
	add.w	#LABW,d5		; D5: the x
	move.w	d5,d0
	addq.w	#1,d0
	move.w	#HEADY,d1
	moveq	#TRKW-2,d2
	moveq	#19,d3
	move.w	#C_HEAD,d4
	cmp.w	curtrk,d6
	bne	.h
	move.w	#C_HEADCUR,d4
.h:	bsr	fillrect
	tst.w	d6			; (the global track: its name)
	bpl	.snd
	lea	s_global(pc),a0
	move.w	d5,d0
	addq.w	#3,d0
	move.w	#HEADY+1,d1
	move.w	#C_GLOB,d2
	moveq	#1,d3
	bsr	drawtext
	bra	.next
.snd:	lea	strbuf,a0		; "01 NAME..": the number, 6 of the name
	moveq	#0,d0
	move.w	d6,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	move.b	#' ',(a0)+
	lea	trksnd,a1
	moveq	#0,d0
	move.b	(a1,d6.w),d0
	lsl.w	#6,d0
	lea	PAL,a1
	adda.w	d0,a1
	moveq	#4,d0
	tst.l	PE_BASE(a1)
	bne	.nm
	lea	s_nosound(pc),a1
.nm:	move.b	(a1)+,(a0)+
	dbeq	d0,.nm
	clr.b	(a0)
	lea	strbuf,a0
	move.w	d5,d0
	addq.w	#3,d0
	move.w	#HEADY+1,d1
	lea	trkcol(pc),a1
	move.w	d6,d2
	and.w	#7,d2
	add.w	d2,d2
	move.w	(a1,d2.w),d2
	moveq	#1,d3
	bsr	drawtext
	move.w	d5,d0			; M
	addq.w	#2,d0
	move.w	#HEADY+10,d1
	moveq	#11,d2
	moveq	#8,d3
	move.l	mute,d4
	btst	d6,d4
	beq	.m
	move.w	#C_MUTE,d4
	bra	.m1
.m:	move.w	#C_OFF,d4
.m1:	bsr	fillrect
	lea	s_m(pc),a0
	addq.w	#3,d0
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	move.w	d5,d0			; S
	add.w	#15,d0
	moveq	#11,d2
	moveq	#8,d3
	move.l	solo,d4
	btst	d6,d4
	beq	.s
	move.w	#C_SOLO,d4
	bra	.s1
.s:	move.w	#C_OFF,d4
.s1:	bsr	fillrect
	lea	s_s(pc),a0
	addq.w	#3,d0
	move.w	#C_TEXT,d2
	moveq	#1,d3
	bsr	drawtext
	lea	strbuf,a0		; the sound's number, in hex
	lea	trksnd,a1
	moveq	#0,d1
	move.b	(a1,d6.w),d1
	moveq	#2,d2
	bsr	puthex
	lea	strbuf,a0
	move.w	d5,d0
	add.w	#34,d0
	move.w	#HEADY+10,d1
	move.w	#C_LABEL,d2
	moveq	#1,d3
	bsr	drawtext
.next:	addq.w	#1,d7
	cmp.w	#NVIS,d7
	blo	.c
	movem.l	(sp)+,d0-d7/a0-a1
	rts

; the roll: the rows' positions, the tracks' columns
drawgrid:
	movem.l	d0,-(sp)
	bsr	selbounds
	bsr	drawlabels
	moveq	#0,d0
.c:	bsr	drawcol
	addq.w	#1,d0
	cmp.w	#NVIS,d0
	blo	.c
	movem.l	(sp)+,d0
	rts

; the selection's bounds (selt0 .. selt1, selr0 .. selr1)
selbounds:
	movem.l	d0-d1,-(sp)
	move.w	selat,d0
	move.w	selbt,d1
	cmp.w	d1,d0
	ble	.1
	exg	d0,d1
.1:	move.w	d0,selt0
	move.w	d1,selt1
	move.w	selar,d0
	move.w	selbr,d1
	cmp.w	d1,d0
	bls	.2
	exg	d0,d1
.2:	move.w	d0,selr0
	move.w	d1,selr1
	movem.l	(sp)+,d0-d1
	rts

; Z clear if track D0's row D1 is selected
insel:
	tst.w	selon
	beq	.r
	cmp.w	selt0,d0
	blt	.no
	cmp.w	selt1,d0
	bgt	.no
	cmp.w	selr0,d1
	blo	.no
	cmp.w	selr1,d1
	bhi	.no
	andi	#$fb,ccr		; (Z clear)
	rts
.no:	ori	#4,ccr
.r:	rts

; the rows' positions: "001.01" at each quarter (white at a measure); the row with the
; position the tempo lock shows lit
drawlabels:
	movem.l	d0-d7/a0,-(sp)
	moveq	#0,d7			; D7: the row on the screen
.r:	move.w	toprow,d6
	add.w	d7,d6			; D6: the row
	move.w	d7,d5
	mulu	#ROWH,d5
	add.w	#GRIDY,d5		; D5: its y
	moveq	#0,d0
	move.w	d5,d1
	moveq	#LABW-1,d2
	moveq	#ROWH-1,d3
	move.w	#C_PAST,d4
	cmp.w	nrows,d6
	bhs	.fill
	move.w	d6,d0
	mulu	slot,d0
	move.w	d0,d6			; D6: its first pulse
	move.w	#C_PAPER,d4
	move.w	shownpos,d0
	sub.w	d6,d0
	bmi	.np
	cmp.w	slot,d0
	bhs	.np
	move.w	#C_PLAYROW,d4
.np:	moveq	#0,d0
	bsr	fillrect
	moveq	#0,d0			; at a quarter: its place
	move.w	d6,d0
	divu	mlen,d0
	move.l	d0,d1
	swap	d1			; (the pulse in the measure)
	move.w	d1,d2
	ext.l	d2
	divu	#PPQ,d2
	swap	d2
	tst.w	d2
	bne	.n
	lea	strbuf,a0
	move.w	d6,d0
	bsr	posname
	clr.b	-3(a0)			; ("001.01": the pulse cut off)
	move.w	#C_LABEL,d2
	tst.w	d1
	bne	.c1
	move.w	#C_TEXT,d2
.c1:	cmp.w	#C_PLAYROW,d4
	bne	.c2
	moveq	#0,d2
.c2:	lea	strbuf,a0
	moveq	#2,d0
	move.w	d5,d1
	addq.w	#1,d1
	moveq	#1,d3
	bsr	drawtext
.n:	addq.w	#1,d7
	cmp.w	#NROWS,d7
	blo	.r
	movem.l	(sp)+,d0-d7/a0
	rts
.fill:	moveq	#0,d0
	bsr	fillrect
	bra	.n

; track column D0 (0-7 on the screen): its cells (selected, a measure's or a quarter's
; first, or not; black past the song), the bars of its events, the cursor
drawcol:
	movem.l	d0-d7/a0-a2,-(sp)
	move.w	d0,d1
	mulu	#TRKW,d1
	add.w	#LABW,d1
	move.w	d1,cx
	add.w	trkleft,d0
	move.w	d0,ct
	moveq	#0,d7			; D7: the row on the screen
.row:	move.w	toprow,d6
	add.w	d7,d6			; D6: the row
	move.w	#C_PAST,d4
	cmp.w	nrows,d6
	bhs	.fill
	move.w	ct,d0
	move.w	d6,d1
	bsr	insel
	beq	.ns
	move.w	#C_SEL,d4
	bra	.fill
.ns:	move.w	#C_ROW,d4
	moveq	#0,d0
	move.w	d6,d0
	mulu	slot,d0
	move.l	d0,d1
	divu	#PPQ,d1
	swap	d1
	tst.w	d1
	bne	.fill
	move.w	#C_QTR,d4
	divu	mlen,d0
	swap	d0
	tst.w	d0
	bne	.fill
	move.w	#C_MEAS,d4
.fill:	move.w	cx,d0
	addq.w	#1,d0
	move.w	d7,d1
	mulu	#ROWH,d1
	add.w	#GRIDY,d1
	moveq	#TRKW-2,d2
	moveq	#ROWH-1,d3
	bsr	fillrect
	add.w	d3,d1			; the line under it too: a bar drawn before may have
	moveq	#1,d3			; crossed it
	move.w	#C_PAPER,d4
	bsr	fillrect
	addq.w	#1,d7
	cmp.w	#NROWS,d7
	blo	.row
	move.w	toprow,d0		; the pulses in view: vp0 .. vp1
	mulu	slot,d0
	move.w	d0,vp0
	move.w	slot,d1
	mulu	#NROWS,d1
	add.w	d0,d1
	cmp.w	songp+2,d1
	bls	.v
	move.w	songp+2,d1
.v:	move.w	d1,vp1
	cmp.w	vp0,d1
	bls	.cur
	tst.w	ct			; (the global track: its events)
	bpl	.back
	bsr	drawgev
	bra	.cur
.back:	move.w	vp0,d1			; an event from before, still sounding
	beq	.scan
	subq.w	#1,d1
	move.w	ct,d0
	bsr	findback
	bcs	.scan
	bsr	drawbar
.scan:	move.w	ct,d0			; the events in view
	move.w	vp0,d1
	bsr	celladdr
	move.l	d0,a2
	move.w	vp0,d5
.s:	tst.b	(a2)
	beq	.sn
	move.w	ct,d0
	move.w	d5,d1
	move.l	a2,a0
	bsr	drawbar
.sn:	lea	ROWSZ(a2),a2
	addq.w	#1,d5
	cmp.w	vp1,d5
	blo	.s
.cur:	move.w	ct,d0			; the cursor
	cmp.w	curtrk,d0
	bne	.r
	move.w	currow,d1
	sub.w	toprow,d1
	bmi	.r
	cmp.w	#NROWS,d1
	bhs	.r
	mulu	#ROWH,d1
	add.w	#GRIDY,d1
	move.w	cx,d0
	addq.w	#1,d0
	moveq	#TRKW-2,d2
	moveq	#ROWH-1,d3
	move.w	#C_CURSOR,d4
	bsr	frame
.r:	movem.l	(sp)+,d0-d7/a0-a2
	rts

; the global track's events in view (vp0 .. vp1), each a row's bar with its changes:
; "T150", "S60", "T150 S60"
drawgev:
	movem.l	d0-d7/a0-a1,-(sp)
	moveq	#-1,d0
	move.w	vp0,d1
	bsr	celladdr
	move.l	d0,a1			; A1: the cell, D6: its pulse
	move.w	vp0,d6
.e:	tst.b	(a1)
	beq	.n
	moveq	#0,d0			; its row's top
	move.w	d6,d0
	divu	slot,d0
	move.w	d0,d5			; (D5: the row)
	mulu	slot,d0
	bsr	pixely
	move.w	d0,d1
	move.w	d0,d7			; (D7: its y)
	move.w	#C_GLOB,d4
	moveq	#-1,d0
	exg	d1,d5
	bsr	insel
	exg	d1,d5
	beq	.c
	move.w	#C_SELBAR,d4
.c:	move.w	cx,d0
	addq.w	#2,d0
	moveq	#TRKW-4,d2
	moveq	#ROWH-1,d3
	bsr	fillrect
	lea	strbuf,a0
	btst	#0,(a1)
	beq	.s
	move.b	#'T',(a0)+
	moveq	#0,d0
	move.w	GC_TEMPO(a1),d0
	moveq	#3,d1
	bsr	putnum
	btst	#1,(a1)
	beq	.t
	move.b	#' ',(a0)+
.s:	btst	#1,(a1)
	beq	.t
	move.b	#'S',(a0)+
	moveq	#0,d0
	move.b	GC_SWING(a1),d0
	moveq	#2,d1
	bsr	putnum
.t:	clr.b	(a0)
	lea	strbuf,a0
	move.w	cx,d0
	addq.w	#4,d0
	move.w	d7,d1
	addq.w	#1,d1
	moveq	#0,d2
	moveq	#1,d3
	bsr	drawtext
.n:	addq.l	#8,a1
	addq.w	#1,d6
	cmp.w	vp1,d6
	blo	.e
	movem.l	(sp)+,d0-d7/a0-a1
	rts

; the bar of the event at A0 (track D0, pulse D1): from its start to where it stops, as
; much as is in view, in its track's color (white-blue if selected); its note and volume
; at its start
drawbar:
	movem.l	d0-d7/a0-a1,-(sp)
	move.w	d1,d6			; D6: the start
	bsr	evend
	move.w	d2,d7			; D7: the end
	move.w	d6,d4			; what's in view
	cmp.w	vp0,d4
	bhs	.1
	move.w	vp0,d4
.1:	move.w	d7,d5
	cmp.w	vp1,d5
	bls	.2
	move.w	vp1,d5
.2:	cmp.w	d4,d5
	bls	.r
	moveq	#0,d0			; its top and bottom: the whole rows it touches, so a
	move.w	d4,d0			; note shorter than a row still fills its row
	divu	slot,d0
	mulu	slot,d0
	bsr	pixely
	move.w	d0,d1
	moveq	#0,d0
	move.w	d5,d0
	add.w	slot,d0
	subq.w	#1,d0
	divu	slot,d0
	mulu	slot,d0
	bsr	pixely
	move.w	d0,d3
	sub.w	d1,d3
	subq.w	#1,d3
	bgt	.h
	moveq	#1,d3
.h:	move.w	ct,d0			; its color
	and.w	#7,d0
	add.w	d0,d0
	lea	trkcol(pc),a1
	move.w	(a1,d0.w),d4
	move.w	ct,d0
	movem.l	d1,-(sp)
	moveq	#0,d1
	move.w	d6,d1
	divu	slot,d1
	bsr	insel
	movem.l	(sp)+,d1
	beq	.c
	move.w	#C_SELBAR,d4
.c:	move.w	cx,d0
	addq.w	#2,d0
	moveq	#TRKW-4,d2
	bsr	fillrect
	cmp.w	vp0,d6			; its start in view: the note and the volume
	blo	.r
	lea	strbuf,a1
	exg	a0,a1
	moveq	#0,d0
	move.b	CE_NOTE(a1),d0
	bsr	notename
	move.b	#' ',(a0)+
	moveq	#0,d0
	move.b	CE_VOL(a1),d0
	moveq	#2,d1
	bsr	putnum
	lea	strbuf,a0
	move.w	cx,d0
	addq.w	#4,d0
	moveq	#0,d1			; (at the top of its row)
	move.w	d6,d1
	divu	slot,d1
	mulu	slot,d1
	exg	d0,d1
	bsr	pixely
	exg	d0,d1
	addq.w	#1,d1
	moveq	#0,d2
	moveq	#1,d3
	bsr	drawtext
.r:	movem.l	(sp)+,d0-d7/a0-a1
	rts

; a frame: D0, D1 its corner, D2 x D3 its size, color D4
frame:
	movem.l	d0-d3/d5-d6,-(sp)
	move.w	d2,d5
	move.w	d3,d6
	moveq	#1,d3			; the top, the bottom
	bsr	fillrect
	add.w	d6,d1
	subq.w	#1,d1
	bsr	fillrect
	sub.w	d6,d1			; the left, the right
	addq.w	#1,d1
	moveq	#1,d2
	move.w	d6,d3
	bsr	fillrect
	add.w	d5,d0
	subq.w	#1,d0
	bsr	fillrect
	movem.l	(sp)+,d0-d3/d5-d6
	rts

; the sounds view: the palette, 16 at a time
drawsounds:
	movem.l	d0-d7/a0-a3,-(sp)
	moveq	#0,d0
	move.w	#HEADY,d1
	move.w	#480,d2
	move.w	#EVY-HEADY-2,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	lea	strbuf,a0		; "SOUND PALETTE  PAGE n OF 16"
	lea	s_palette(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	palsel,d0
	lsr.w	#4,d0
	addq.w	#1,d0
	bsr	putdec
	lea	s_of16(pc),a1
	bsr	strcpy
	lea	strbuf,a0
	moveq	#2,d0
	move.w	#HEADY+2,d1
	move.w	#C_TITLE,d2
	moveq	#1,d3
	bsr	drawtext
	lea	strbuf,a0		; "FREE nK": what's between the song and the sounds
	lea	s_free(pc),a1
	bsr	strcpy
	move.l	poolbot,d0
	sub.l	gridhi,d0
	moveq	#10,d1
	lsr.l	d1,d0
	bsr	putdec
	move.b	#'K',(a0)+
	clr.b	(a0)
	lea	strbuf,a0
	move.w	#186,d0
	move.w	#HEADY+2,d1
	move.w	#C_INFO,d2
	moveq	#1,d3
	bsr	drawtext
	lea	strbuf,a0		; "TRACK 01 PLAYS 05"
	lea	s_track(pc),a1
	bsr	strcpy
	moveq	#0,d0
	move.w	curtrk,d0
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	lea	s_plays(pc),a1
	bsr	strcpy
	lea	trksnd,a1
	move.w	curtrk,d0
	moveq	#0,d1
	move.b	(a1,d0.w),d1
	moveq	#2,d2
	bsr	puthex
	lea	strbuf,a0
	move.w	#300,d0
	move.w	#HEADY+2,d1
	move.w	#C_INFO,d2
	bsr	drawtext
	lea	s_cols(pc),a0		; the columns' names
	moveq	#2,d0
	move.w	#LISTY-10,d1
	move.w	#C_LABEL,d2
	bsr	drawtext
	moveq	#0,d7			; D7: the row
.row:	move.w	palsel,d6
	and.w	#$f0,d6
	add.w	d7,d6			; D6: the entry
	move.w	d7,d5
	mulu	#ROWH,d5
	add.w	#LISTY,d5		; D5: the y
	cmp.w	palsel,d6
	bne	.nsel
	moveq	#0,d0
	move.w	d5,d1
	move.w	#480,d2
	moveq	#ROWH-1,d3
	move.w	#C_SEL,d4
	bsr	fillrect
.nsel:	move.w	d6,d0			; ">": the cursor's track plays it
	lea	trksnd,a1
	move.w	curtrk,d1
	cmp.b	(a1,d1.w),d0
	bne	.nm
	lea	s_gt(pc),a0
	moveq	#2,d0
	move.w	d5,d1
	addq.w	#1,d1
	move.w	#C_TITLE,d2
	moveq	#1,d3
	bsr	drawtext
.nm:	lea	strbuf,a0		; its number
	move.w	d6,d1
	moveq	#2,d2
	bsr	puthex
	lea	strbuf,a0
	moveq	#8,d0
	move.w	d5,d1
	addq.w	#1,d1
	move.w	#C_LABEL,d2
	moveq	#1,d3
	bsr	drawtext
	move.w	d6,d0
	lsl.w	#6,d0
	lea	PAL,a3
	adda.w	d0,a3
	tst.l	PE_BASE(a3)
	bne	.full
	lea	s_dash(pc),a0
	moveq	#26,d0
	move.w	#C_DIM,d2
	bsr	drawtext
	bra	.next
.full:	lea	PE_NAME(a3),a0		; its name
	moveq	#26,d0
	move.w	#C_TEXT,d2
	bsr	drawtext
	move.w	#C_INFO,d2
	lea	strbuf,a0		; its rate
	moveq	#0,d0
	move.w	PE_RATE(a3),d0
	moveq	#5,d1
	bsr	putnum
	move.w	d5,d1
	addq.w	#1,d1
	lea	strbuf,a0
	move.w	#122,d0
	bsr	drawtext
	lea	strbuf,a0		; its root note
	moveq	#0,d0
	move.b	PE_ROOT(a3),d0
	bsr	notename
	lea	strbuf,a0
	move.w	#164,d0
	bsr	drawtext
	lea	strbuf,a0		; its length
	move.l	PE_LEN(a3),d0
	moveq	#7,d1
	bsr	putnum
	move.w	d5,d1
	addq.w	#1,d1
	lea	strbuf,a0
	move.w	#194,d0
	bsr	drawtext
	lea	strbuf,a0		; its loop
	tst.l	PE_LE(a3)
	bne	.lp
	lea	s_dash(pc),a1
	bsr	strcpy
	bra	.lpd
.lp:	move.l	PE_LS(a3),d0
	bsr	putdec
	move.b	#'-',(a0)+
	move.l	PE_LE(a3),d0
	bsr	putdec
.lpd:	lea	strbuf,a0
	move.w	#248,d0
	bsr	drawtext
	lea	strbuf,a0		; the tracks that play it (5 at most)
	clr.b	(a0)
	lea	trksnd,a1
	moveq	#0,d0
	moveq	#5,d4
.tk:	cmp.b	(a1,d0.w),d6
	bne	.tn
	subq.w	#1,d4
	bmi	.tm
	move.l	d0,-(sp)
	addq.w	#1,d0
	moveq	#2,d1
	bsr	putnum
	move.b	#' ',(a0)+
	clr.b	(a0)
	move.l	(sp)+,d0
.tn:	addq.w	#1,d0
	cmp.w	#NTRK,d0
	blo	.tk
	bra	.td
.tm:	move.b	#'+',(a0)+
	clr.b	(a0)
.td:	lea	strbuf,a0
	move.w	#350,d0
	move.w	d5,d1
	addq.w	#1,d1
	move.w	#C_LABEL,d2
	bsr	drawtext
.next:	addq.w	#1,d7
	cmp.w	#NROWS,d7
	blo	.row
	movem.l	(sp)+,d0-d7/a0-a3
	rts

; ---- messages and questions -------------------------------------------------------------

message:
	movem.l	d0-d4/a0,-(sp)
	moveq	#0,d0
	move.w	#MSGY,d1
	move.w	#480,d2
	moveq	#11,d3
	move.w	#C_PAPER,d4
	bsr	fillrect
	addq.w	#1,d1
	move.w	#C_MSG,d2
	moveq	#1,d3
	bsr	drawtext
	movem.l	(sp)+,d0-d4/a0
	rts

clearmsg:
	move.l	a0,-(sp)
	lea	s_empty0(pc),a0
	bsr	message
	move.l	(sp)+,a0
	rts

badnum:
	lea	s_badnum(pc),a0
	bra	message

; the MLI error D0.B: "MLI ERROR $xx"
mlierror:
	movem.l	d1-d2/a0-a1,-(sp)
	lea	strbuf,a0
	lea	s_mlierr(pc),a1
	bsr	strcpy
	moveq	#0,d1
	move.b	d0,d1
	moveq	#2,d2
	bsr	puthex
	lea	strbuf,a0
	bsr	message
	movem.l	(sp)+,d1-d2/a0-a1
	rts

; the song isn't saved: ask first. Carry set: no
asklose:
	tst.w	dirty
	beq	.ok
	lea	s_lose(pc),a0
	bra	askyn
.ok:	andi	#$fe,ccr
	rts

; question A0, Y or N: carry clear for Y
askyn:
	bsr	message
	bsr	flushevents
.k:	tst.b	IO_KEYQ_SIZE
	beq	.k
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#'Y',d0
	bne	.no
	bsr	clearmsg
	andi	#$fe,ccr
	rts
.no:	bsr	clearmsg
	ori	#1,ccr
	rts

; ask for a file name (into name, and path counted), starting as the string at A1 (empty
; if it's UNTITLED). Carry set: cancelled, or empty
askname:
	movem.l	d0-d1/a0-a2,-(sp)
	lea	name,a0
	clr.b	(a0)
	move.l	a1,a2			; (UNTITLED: start empty)
	lea	s_untitled(pc),a0
.u:	move.b	(a2)+,d0
	cmp.b	(a0)+,d0
	bne	.cp
	tst.b	d0
	bne	.u
	bra	.k
.cp:	cmpa.l	#name,a1
	beq	.k
	lea	name,a0
	bsr	strcpy
.k:	lea	s_askname(pc),a0
	lea	name,a1
	moveq	#64,d0
	moveq	#0,d1
	bsr	prompt
	bcs	.r
	lea	name,a0			; counted, in path
	lea	path+1,a1
	moveq	#0,d0
.l:	move.b	(a0)+,(a1)+
	beq	.e
	addq.w	#1,d0
	bra	.l
.e:	move.b	d0,path
	tst.w	d0
	bne	.ok
	ori	#1,ccr
.r:	movem.l	(sp)+,d0-d1/a0-a2
	rts
.ok:	movem.l	(sp)+,d0-d1/a0-a2
	andi	#$fe,ccr
	rts

; ask A0 for a number, starting as D0: D0 = the answer, carry clear; carry set: cancelled
asknum:
	movem.l	d1-d2/a0-a1,-(sp)
	move.l	a0,-(sp)
	lea	numtxt,a0		; the starting value, as text
	bsr	putdec
	move.l	(sp)+,a0
	lea	numtxt,a1
	moveq	#7,d0
	moveq	#1,d1
	bsr	prompt
	bcs	.r
	lea	numtxt,a0
	moveq	#0,d0
	tst.b	(a0)
	beq	.no
.l:	moveq	#0,d1
	move.b	(a0)+,d1
	beq	.ok
	sub.b	#'0',d1
	move.l	d0,d2			; x 10 + the digit
	lsl.l	#2,d0
	add.l	d2,d0
	add.l	d0,d0
	add.l	d1,d0
	bra	.l
.ok:	movem.l	(sp)+,d1-d2/a0-a1
	andi	#$fe,ccr
	rts
.no:	ori	#1,ccr
.r:	movem.l	(sp)+,d1-d2/a0-a1
	rts

; prompt A0 on the message line; the answer (ending with 0, at most D0 characters, upper
; case; D1 nonzero: digits only) edited in A1, which holds what it starts as. Return:
; carry clear; Escape: carry set
prompt:
	movem.l	d0-d6/a0-a2,-(sp)
	move.l	a0,a2
	move.w	d0,d5
	move.w	d1,d6
	bsr	flushevents
.draw:	lea	strbuf,a0
	move.l	a1,-(sp)
	move.l	a2,a1
	bsr	strcpy
	move.l	(sp),a1
	bsr	strcpy
	move.b	#'_',(a0)+
	clr.b	(a0)
	move.l	(sp)+,a1
	lea	strbuf,a0
	bsr	message
.key:	tst.b	IO_KEYQ_SIZE
	beq	.key
	moveq	#0,d0
	move.b	IO_KEYQ_WAITING,d0
	move.b	d0,IO_KEYQ_DEQUEUE
	bsr	upper
	cmp.b	#13,d0
	beq	.done
	cmp.b	#27,d0
	beq	.cancel
	move.l	a1,a0			; its length
	moveq	#0,d2
.len:	tst.b	(a0)+
	beq	.lg
	addq.w	#1,d2
	bra	.len
.lg:	cmp.b	#8,d0
	beq	.del
	cmp.b	#127,d0
	beq	.del
	cmp.w	d5,d2
	bhs	.key
	tst.w	d6
	beq	.any
	cmp.b	#'0',d0
	blo	.key
	cmp.b	#'9',d0
	bhi	.key
	bra	.put
.any:	cmp.b	#32,d0
	blo	.key
	cmp.b	#126,d0
	bhi	.key
.put:	move.b	d0,(a1,d2.w)
	clr.b	1(a1,d2.w)
	bra	.draw
.del:	tst.w	d2
	beq	.key
	clr.b	-1(a1,d2.w)
	bra	.draw
.done:	bsr	flushevents
	bsr	clearmsg
	movem.l	(sp)+,d0-d6/a0-a2
	andi	#$fe,ccr
	rts
.cancel:
	bsr	flushevents
	bsr	clearmsg
	movem.l	(sp)+,d0-d6/a0-a2
	ori	#1,ccr
	rts

; ---- helpers ----------------------------------------------------------------------------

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
	beq	.done
	move.b	d0,IO_GR_CHAR
	bra	.ch
.done:	movem.l	(sp)+,d0-d3/a0
	rts

; D1 = the length of the string at A0
strlen:
	move.l	a0,-(sp)
	moveq	#0,d1
.l:	tst.b	(a0)+
	beq	.e
	addq.w	#1,d1
	bra	.l
.e:	move.l	(sp)+,a0
	rts

; copy the string at A1 to A0 (then a 0); A0 moves to the 0, A1 past it
strcpy:
	move.b	(a1)+,(a0)
	beq	.r
	addq.l	#1,a0
	bra	strcpy
.r:	rts

; D0.L as D1 decimal digits (1-7) at A0 (then a 0); A0 moves to the 0
putnum:
	movem.l	d0-d3/a1,-(sp)
	lea	pow10(pc),a1
	moveq	#7,d2
	sub.w	d1,d2
	lsl.w	#2,d2
	adda.w	d2,a1
	subq.w	#1,d1
.d:	move.l	(a1)+,d2
	moveq	#'0',d3
.s:	cmp.l	d2,d0
	blo	.w
	sub.l	d2,d0
	addq.b	#1,d3
	bra	.s
.w:	move.b	d3,(a0)+
	dbra	d1,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d3/a1
	rts

; D0.L in decimal (no leading zeros) at A0 (then a 0); A0 moves to the 0
putdec:
	movem.l	d0-d3/a1,-(sp)
	lea	pow10(pc),a1
	moveq	#0,d3			; D3: a digit put already
.d:	move.l	(a1)+,d2
	beq	.e
	moveq	#'0',d1
.s:	cmp.l	d2,d0
	blo	.w
	sub.l	d2,d0
	addq.b	#1,d1
	bra	.s
.w:	tst.w	d3
	bne	.p
	cmp.b	#'0',d1
	bne	.p
	cmp.l	#1,d2			; (0 alone: "0")
	bne	.d
.p:	move.b	d1,(a0)+
	moveq	#1,d3
	bra	.d
.e:	clr.b	(a0)
	movem.l	(sp)+,d0-d3/a1
	rts

; D1 as D2 hex digits at A0 (then a 0); A0 moves to the 0
puthex:
	movem.l	d0-d2/a1,-(sp)
	lea	hexdig(pc),a1
	subq.w	#1,d2
.d:	move.w	d2,d0
	lsl.w	#2,d0
	move.l	d1,-(sp)
	lsr.l	d0,d1
	and.w	#15,d1
	move.b	(a1,d1.w),(a0)+
	move.l	(sp)+,d1
	dbra	d2,.d
	clr.b	(a0)
	movem.l	(sp)+,d0-d2/a1
	rts

; note D0 (MIDI) as "C-4", "C#4" ... at A0 (then a 0); A0 moves to the 0
notename:
	movem.l	d0-d1/a1,-(sp)
	and.l	#$ff,d0
	divu	#12,d0
	move.l	d0,d1
	swap	d1
	add.w	d1,d1
	lea	notetab(pc),a1
	move.b	(a1,d1.w),(a0)+
	move.b	1(a1,d1.w),(a0)+
	subq.w	#1,d0
	add.b	#'0',d0
	move.b	d0,(a0)+
	clr.b	(a0)
	movem.l	(sp)+,d0-d1/a1
	rts

; the pan D0.B as "L50" ... "C" ... "R50" at A0 (then a 0); A0 moves to the 0
panname:
	movem.l	d0-d1,-(sp)
	ext.w	d0
	bne	.lr
	move.b	#'C',(a0)+
	clr.b	(a0)
	bra	.r
.lr:	move.b	#'R',(a0)+
	tst.w	d0
	bpl	.n
	move.b	#'L',-1(a0)
	neg.w	d0
.n:	ext.l	d0
	moveq	#2,d1
	bsr	putnum
.r:	movem.l	(sp)+,d0-d1
	rts

; D0.B in upper case
upper:
	cmp.b	#'a',d0
	blo	.r
	cmp.b	#'z',d0
	bhi	.r
	sub.b	#32,d0
.r:	rts

; D0.W at A0, low byte first
stle:
	move.b	d0,(a0)
	ror.w	#8,d0
	move.b	d0,1(a0)
	ror.w	#8,d0
	rts

; the low 3 bytes of D0 at A0, low byte first
stle24:
	move.l	d0,-(sp)
	move.b	d0,(a0)
	lsr.l	#8,d0
	move.b	d0,1(a0)
	lsr.l	#8,d0
	move.b	d0,2(a0)
	move.l	(sp)+,d0
	rts

; D0.L at A0, low byte first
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

; copy D1 bytes from D0 to D2 (they may overlap)
dmacopy:
	movem.l	d0-d1/a0,-(sp)
	tst.l	d1
	beq	.r
	lea	dmat,a0
	move.b	#1,(a0)
	clr.b	1(a0)
	lea	2(a0),a0
	bsr	stle32
	move.l	d2,d0
	lea	dmat+6,a0
	bsr	stle32
	move.l	d1,d0
	lea	dmat+10,a0
	bsr	stle32
	bsr	dmago
.r:	movem.l	(sp)+,d0-d1/a0
	rts

; fill D1 bytes at D0 with the byte D2
dmafill:
	movem.l	d0-d1/a0,-(sp)
	tst.l	d1
	beq	.r
	lea	dmat,a0
	move.b	#2,(a0)
	clr.b	1(a0)
	move.b	d2,14(a0)
	lea	6(a0),a0
	bsr	stle32
	move.l	d1,d0
	lea	dmat+10,a0
	bsr	stle32
	bsr	dmago
.r:	movem.l	(sp)+,d0-d1/a0
	rts

dmago:
	move.l	d0,-(sp)
	move.l	#dmat,d0
	move.b	d0,IO_DMA_TABLE
	lsr.l	#8,d0
	move.b	d0,IO_DMA_TABLE+1
	lsr.l	#8,d0
	move.b	d0,IO_DMA_TABLE+2
	move.b	#0,IO_DMA
	move.l	(sp)+,d0
	rts

; ---- data -------------------------------------------------------------------------------

	even
pow10:		dc.l	1000000,100000,10000,1000,100,10,1,0
rolltab:	dc.w	1,2,3,4,6,12,24		; the roll's slots a quarter
trkcol:		dc.w	$f64,$fc4,$8f8,$4df,$99f,$c8f,$f8c,$ccc	; the tracks' colors (8 apart)
; 2^(n/12) times 32768, n = 0-11
semitab:
	dc.w	32768,34716,36781,38968,41285,43740,46341,49097,52016,55109,58386,61858
; the filter's cutoff for 0-99 (0: none; then 16000 Hz, halving each 10)
filttab:
	dc.w	0,16000,14929,13929,12996,12126,11314,10556,9849,9190
	dc.w	8574,8000,7464,6964,6498,6063,5657,5278,4925,4595
	dc.w	4287,4000,3732,3482,3249,3031,2828,2639,2462,2297
	dc.w	2144,2000,1866,1741,1625,1516,1414,1320,1231,1149
	dc.w	1072,1000,933,871,812,758,707,660,616,574
	dc.w	536,500,467,435,406,379,354,330,308,287
	dc.w	268,250,233,218,203,189,177,165,154,144
	dc.w	134,125,117,109,102,95,88,82,77,72
	dc.w	67,62,58,54,51,47,44,41,38,36
	dc.w	33,31,29,27,25,24,22,21,20,20

; the buttons: x, y, width, control, text, flags
	macro	BTN
	dc.w	\1,\2,\3,\4
	dc.l	\5
	dc.w	\6,0
	endm
btns:
	BTN	1,ROWA,38,B_NEW,b_new,F_BOTH
	BTN	41,ROWA,38,B_LOAD,b_load,F_BOTH
	BTN	81,ROWA,38,B_SAVE,b_save,F_BOTH
	BTN	121,ROWA,38,B_VIEW,s_sounds2,F_BOTH
	BTN	161,ROWA,38,B_UNDO,b_undo,F_BOTH
	BTN	201,ROWA,38,B_REDO,b_redo,F_BOTH
	BTN	241,ROWA,38,B_CUT,b_cut,F_BOTH
	BTN	281,ROWA,38,B_COPY,b_copy,F_BOTH
	BTN	321,ROWA,38,B_PASTE,b_paste,F_BOTH
	BTN	361,ROWA,38,B_DELETE,b_delete,F_BOTH
	BTN	401,ROWA,38,B_ALL,b_all,F_BOTH
	BTN	441,ROWA,38,B_QUIT,b_quit,F_BOTH
	BTN	1,ROWB,38,B_REW,b_rew,F_BOTH|F_REPEAT
	BTN	41,ROWB,38,B_PLAY,b_play,F_BOTH
	BTN	81,ROWB,38,B_PAUSE,b_pause,F_BOTH
	BTN	121,ROWB,38,B_STOP,b_stop,F_BOTH
	BTN	161,ROWB,38,B_FF,b_ff,F_BOTH|F_REPEAT
	BTN	201,ROWB,38,B_LOOP,b_loop,F_BOTH
	BTN	354,ROWB,12,B_OCTM,b_minus,F_BOTH|F_REPEAT
	BTN	378,ROWB,12,B_OCTM+1,b_plus,F_BOTH|F_REPEAT
	BTN	422,ROWB,12,B_STEPM,b_minus,F_BOTH|F_REPEAT
	BTN	452,ROWB,12,B_STEPM+1,b_plus,F_BOTH|F_REPEAT
	BTN	34,ROWC,12,B_TEMPOM,b_minus,F_BOTH|F_REPEAT
	BTN	68,ROWC,12,B_TEMPOM+1,b_plus,F_BOTH|F_REPEAT
	BTN	106,ROWC,12,B_QPMM,b_minus,F_BOTH|F_REPEAT
	BTN	134,ROWC,12,B_QPMM+1,b_plus,F_BOTH|F_REPEAT
	BTN	178,ROWC,12,B_BARSM,b_minus,F_BOTH|F_REPEAT
	BTN	212,ROWC,12,B_BARSM+1,b_plus,F_BOTH|F_REPEAT
	BTN	256,ROWC,12,B_ROLLM,b_minus,F_BOTH|F_REPEAT
	BTN	284,ROWC,12,B_ROLLM+1,b_plus,F_BOTH|F_REPEAT
	BTN	334,ROWC,12,B_SWINGM,b_minus,F_BOTH|F_REPEAT
	BTN	362,ROWC,12,B_SWINGM+1,b_plus,F_BOTH|F_REPEAT
	BTN	400,ROWC,12,B_MIXM,b_minus,F_BOTH|F_REPEAT
	BTN	434,ROWC,12,B_MIXM+1,b_plus,F_BOTH|F_REPEAT
	BTN	28,EVY,12,B_NOTEM,b_minus,F_ROLL|F_EV|F_REPEAT
	BTN	62,EVY,12,B_NOTEM+1,b_plus,F_ROLL|F_EV|F_REPEAT
	BTN	102,EVY,12,B_VOLM,b_minus,F_ROLL|F_EV|F_REPEAT
	BTN	130,EVY,12,B_VOLM+1,b_plus,F_ROLL|F_EV|F_REPEAT
	BTN	170,EVY,12,B_PANM,b_minus,F_ROLL|F_EV|F_REPEAT
	BTN	204,EVY,12,B_PANM+1,b_plus,F_ROLL|F_EV|F_REPEAT
	BTN	250,EVY,12,B_FILTM,b_minus,F_ROLL|F_EV|F_REPEAT
	BTN	278,EVY,12,B_FILTM+1,b_plus,F_ROLL|F_EV|F_REPEAT
	BTN	318,EVY,14,B_LENMM,b_ll,F_ROLL|F_EV|F_REPEAT
	BTN	334,EVY,12,B_LENMM+1,b_l,F_ROLL|F_EV|F_REPEAT
	BTN	380,EVY,12,B_LENMM+2,b_r,F_ROLL|F_EV|F_REPEAT
	BTN	394,EVY,14,B_LENMM+3,b_rr,F_ROLL|F_EV|F_REPEAT
	BTN	434,EVY,40,B_ENDT,s_rel,F_ROLL|F_EV
	BTN	34,EVY,12,B_GTEMPOM,b_minus,F_ROLL|F_GL|F_REPEAT
	BTN	68,EVY,12,B_GTEMPOM+1,b_plus,F_ROLL|F_GL|F_REPEAT
	BTN	124,EVY,12,B_GSWINGM,b_minus,F_ROLL|F_GL|F_REPEAT
	BTN	152,EVY,12,B_GSWINGM+1,b_plus,F_ROLL|F_GL|F_REPEAT
	BTN	1,HEADY+3,19,B_TRKL,b_l,F_ROLL
	BTN	21,HEADY+3,19,B_TRKR,b_r,F_ROLL
	BTN	2,EVY,56,B_SLOAD,b_sload,F_SOUNDS
	BTN	60,EVY,52,B_SDIR,b_sdir,F_SOUNDS
	BTN	114,EVY,40,B_ROOTM,b_rootm,F_SOUNDS|F_REPEAT
	BTN	156,EVY,40,B_ROOTM+1,b_rootp,F_SOUNDS|F_REPEAT
	BTN	198,EVY,46,B_SPLAY,b_play,F_SOUNDS
	BTN	246,EVY,44,B_ASSIGN,b_assign,F_SOUNDS
	BTN	292,EVY,38,B_SCLEAR,b_clear,F_SOUNDS
	BTN	332,EVY,34,B_SRATE,b_rate,F_SOUNDS
	BTN	370,EVY,14,B_PAGEL,b_l,F_SOUNDS|F_REPEAT
	BTN	386,EVY,14,B_PAGER,b_r,F_SOUNDS|F_REPEAT
	BTN	402,EVY,60,B_SSAVE,b_ssave,F_SOUNDS
	dc.w	-1

; the labels: x, y, text, flags
	macro	LBL
	dc.w	\1,\2
	dc.l	\3
	dc.w	\4
	endm
labels:
	LBL	334,ROWB+3,l_oct,F_BOTH
	LBL	396,ROWB+3,l_step,F_BOTH
	LBL	2,ROWC+3,l_tempo,F_BOTH
	LBL	86,ROWC+3,l_qpm,F_BOTH
	LBL	152,ROWC+3,l_bars,F_BOTH
	LBL	230,ROWC+3,l_roll,F_BOTH
	LBL	302,ROWC+3,l_swing,F_BOTH
	LBL	380,ROWC+3,l_mix,F_BOTH
	LBL	2,EVY+3,l_note,F_ROLL|F_EV
	LBL	82,EVY+3,l_vol,F_ROLL|F_EV
	LBL	150,EVY+3,l_pan,F_ROLL|F_EV
	LBL	224,EVY+3,l_filt,F_ROLL|F_EV
	LBL	298,EVY+3,l_len,F_ROLL|F_EV
	LBL	414,EVY+3,s_end,F_ROLL|F_EV
	LBL	2,EVY+3,l_tempo,F_ROLL|F_GL
	LBL	92,EVY+3,l_swing,F_ROLL|F_GL
	LBL	180,EVY+3,l_global,F_ROLL|F_GL
	dc.w	-1

; the values: x, y, width, what (drawvalues), flags
values:
	dc.w	48,ROWC,18,0,F_BOTH
	dc.w	120,ROWC,12,1,F_BOTH
	dc.w	192,ROWC,18,2,F_BOTH
	dc.w	270,ROWC,12,3,F_BOTH
	dc.w	348,ROWC,12,4,F_BOTH
	dc.w	414,ROWC,18,5,F_BOTH
	dc.w	368,ROWB,8,6,F_BOTH
	dc.w	436,ROWB,12,7,F_BOTH
	dc.w	42,EVY,18,8,F_ROLL|F_EV
	dc.w	116,EVY,12,9,F_ROLL|F_EV
	dc.w	184,EVY,18,10,F_ROLL|F_EV
	dc.w	264,EVY,12,11,F_ROLL|F_EV
	dc.w	348,EVY,30,12,F_ROLL|F_EV
	dc.w	48,EVY,18,13,F_ROLL|F_GL
	dc.w	138,EVY,12,14,F_ROLL|F_GL
	dc.w	-1

; the controls' routines
cmdtab:	dc.l	c_new,c_load,c_save,c_view,c_undo,c_redo,c_cut,c_copy,c_paste,c_delete
	dc.l	c_all,c_quit,c_rew,c_play,c_pause,c_stop,c_ff,c_loop
	dc.l	c_octm,c_octp,c_stepm,c_stepp,c_tempom,c_tempop,c_qpmm,c_qpmp
	dc.l	c_barsm,c_barsp,c_rollm,c_rollp,c_swingm,c_swingp,c_mixm,c_mixp
	dc.l	c_notem,c_notep,c_volm,c_volp,c_panm,c_panp,c_filtm,c_filtp
	dc.l	c_lenmm,c_lenm,c_lenp,c_lenpp,c_trkl,c_trkr
	dc.l	c_sload,c_sdir,c_rootm,c_rootp,c_splay,c_assign,c_sclear,c_srate
	dc.l	c_pagel,c_pager,c_toggle,c_fromcur,c_endt,c_ssave
	dc.l	c_gtempom,c_gtempop,c_gswingm,c_gswingp

; the finetunes 0-7, then -8 to -1: 2^(n/96), x32768
fttab:	dc.w	32768,33005,33245,33486,33728,33973,34219,34467,30929,31153,31379,31606,31835,32066,32298,32532

; Ctrl and the other keys with a control: the key, the control
ctrlkeys:
	dc.b	24,B_CUT, 26,B_UNDO, 25,B_REDO, 1,B_ALL, 19,B_SAVE, 15,B_LOAD, 14,B_NEW
	dc.b	17,B_QUIT, 16,B_VIEW, 12,B_LOOP, '[',B_OCTM, ']',B_OCTM+1
	dc.b	'-',B_STEPM, '=',B_STEPM+1, '+',B_STEPM+1, '<',B_TRKL, '>',B_TRKR, 0
; the piano keys: the key, the semitone above C (two octaves, from Z and from Q)
piano:
	dc.b	'Z',0,'S',1,'X',2,'D',3,'C',4,'V',5,'G',6,'B',7,'H',8,'N',9,'J',10,'M',11
	dc.b	',',12,'L',13,'.',14,';',15,'/',16
	dc.b	'Q',12,'2',13,'W',14,'3',15,'E',16,'R',17,'5',18,'T',19,'6',20,'Y',21
	dc.b	'7',22,'U',23,'I',24,'9',25,'O',26,'0',27,'P',28,0
notetab:	dc.b	"C-C#D-D#E-F-F#G-G#A-A#B-"
hexdig:		dc.b	"0123456789ABCDEF"

b_new:		dc.b	"NEW",0
b_load:		dc.b	"LOAD",0
b_save:		dc.b	"SAVE",0
b_undo:		dc.b	"UNDO",0
b_redo:		dc.b	"REDO",0
b_cut:		dc.b	"CUT",0
b_copy:		dc.b	"COPY",0
b_paste:	dc.b	"PASTE",0
b_delete:	dc.b	"DELETE",0
b_all:		dc.b	"ALL",0
b_quit:		dc.b	"QUIT",0
b_rew:		dc.b	"REW",0
b_play:		dc.b	"PLAY",0
b_pause:	dc.b	"PAUSE",0
b_stop:		dc.b	"STOP",0
b_ff:		dc.b	"FF",0
b_loop:		dc.b	"LOOP",0
b_minus:	dc.b	"-",0
b_plus:		dc.b	"+",0
b_ll:		dc.b	"<<",0
b_l:		dc.b	"<",0
b_r:		dc.b	">",0
b_rr:		dc.b	">>",0
b_sload:	dc.b	"LOAD FILE",0
b_sdir:		dc.b	"LOAD DIR",0
b_rootm:	dc.b	"ROOT -",0
b_rootp:	dc.b	"ROOT +",0
b_assign:	dc.b	"ASSIGN",0
b_clear:	dc.b	"CLEAR",0
b_rate:		dc.b	"RATE",0
b_ssave:	dc.b	"SAVE FILE",0
l_oct:		dc.b	"OCT",0
l_step:		dc.b	"STEP",0
l_tempo:	dc.b	"TEMPO",0
l_global:	dc.b	"(-- OFF) RIGHT CLICK: AN EVENT",0
s_global:	dc.b	"GLOBAL",0
l_qpm:		dc.b	"QPM",0
l_bars:		dc.b	"BARS",0
l_roll:		dc.b	"ROLL",0
l_swing:	dc.b	"SWING",0
l_mix:		dc.b	"MIX",0
l_note:		dc.b	"NOTE",0
l_vol:		dc.b	"VOL",0
l_pan:		dc.b	"PAN",0
l_filt:		dc.b	"FILT",0
l_len:		dc.b	"LEN",0
s_sounds2:	dc.b	"SOUNDS",0
s_roll:		dc.b	"ROLL",0
s_title:	dc.b	"IML TRACKER",0
s_song:		dc.b	"SONG: ",0
s_device:	dc.b	"SOUND DEVICE: PLAYING",0
s_nodevice:	dc.b	"NO SOUND DEVICE",0
s_untitled:	dc.b	"UNTITLED",0
s_hello:	dc.b	"IML TRACKER: SOUNDS SHOWS THE PALETTE; LOAD DIR READS A FOLDER OF SND FILES",0
s_nomouse:	dc.b	"NO MOUSE SUPPORT IN ROM. ANY KEY TO LEAVE",0
s_helproll:	dc.b	"NOTES Z-M Q-I  [ ] OCT  RIGHT CLICK ADD/DEL  ^Z ^Y UNDO  ^X ^C ^V  RET PLAY",0
s_helpsnd:	dc.b	"CLICK OR NOTE KEYS: HEAR IT  RETURN: TO THE TRACK  DEL: CLEAR  ESC: THE ROLL",0
s_choose:	dc.b	"CHOOSE THE TRACK'S SOUND: CLICK IT, THEN ASSIGN (OR RETURN)",0
s_newsong:	dc.b	"A NEW SONG (THE SOUNDS STAY)",0
s_quit:		dc.b	"QUIT THE TRACKER? (Y/N)",0
s_quitlose:	dc.b	"THE SONG ISN'T SAVED. QUIT ANYWAY? (Y/N)",0
s_lose:		dc.b	"THE SONG ISN'T SAVED. LOSE IT? (Y/N)",0
s_assigned:	dc.b	"ASSIGNED TO THE TRACK",0
s_askrate:	dc.b	"RATE AT THE ROOT NOTE (1000-28000): ",0
s_askclear:	dc.b	"CLEAR THIS SOUND? (Y/N)",0
s_loaded:	dc.b	"LOADED",0
s_askdir:	dc.b	"DIRECTORY: ",0
s_askname:	dc.b	"FILE NAME: ",0
s_palfull:	dc.b	"THE PALETTE IS FULL (256 SOUNDS)",0
s_loading:	dc.b	"LOADING...",0
s_saving:	dc.b	"SAVING...",0
s_noroom:	dc.b	"NOT ENOUGH ROOM (THE SONG AND THE SOUNDS SHARE 12.8 MB)",0
s_toobig:	dc.b	"TOO BIG TO LOAD",0
s_sample:	dc.b	"SAMPLE ",0
s_modok:	dc.b	"MOD IMPORTED: ",0
s_tracks:	dc.b	" TRACKS, ",0
s_notes:	dc.b	" NOTES",0
s_leftout:	dc.b	" LEFT OUT (OVER 32 TRACKS)",0
s_shared:	dc.b	", SOME CHANNELS SHARE TRACKS",0
s_modcut:	dc.b	", CUT AT THE SONG'S MOST",0
s_clipbig:	dc.b	"NOT ENOUGH ROOM TO COPY THAT",0
s_free:		dc.b	"FREE ",0
s_rel:		dc.b	"REL",0
s_cut:		dc.b	"CUT",0
s_unused1:	dc.b	" SOUNDS NO TRACK PLAYS ARE SAVED TOO (",0
s_unused2:	dc.b	"K). SAVE? (Y/N)",0
s_notsaved:	dc.b	"NOT SAVED",0
s_badfile:	dc.b	"NOT AN SND FILE THIS CAN READ (AIFF: 8 OR 16 BIT)",0
s_loadedn:	dc.b	"LOADED ",0
s_sounds:	dc.b	" SOUNDS",0
s_comma:	dc.b	", ",0
s_unread:	dc.b	" COULDN'T BE READ",0
s_sndsaved:	dc.b	"SAVED (AN SND FILE, TYPE $D8)",0
s_nosnd:	dc.b	"NO SOUND THERE TO SAVE",0
s_sound:	dc.b	"SOUND",0
s_dotsnd:	dc.b	".SND",0
s_saved:	dc.b	"SAVED (A SONG FILE, TYPE $D5)",0
s_songloaded:	dc.b	"SONG LOADED",0
s_notsong:	dc.b	"NOT A SONG OR A MOD FILE",0
s_short:	dc.b	"THE SONG FILE ENDS TOO SOON (WHAT WAS THERE IS LOADED)",0
s_bigundo:	dc.b	"TOO BIG TO UNDO (THE UNDO HISTORY IS CLEARED)",0
s_noundo:	dc.b	"NOTHING TO UNDO",0
s_noredo:	dc.b	"NOTHING TO REDO",0
s_copied:	dc.b	"COPIED",0
s_clipempty:	dc.b	"THE CLIPBOARD IS EMPTY",0
s_badnum:	dc.b	"OUT OF RANGE",0
s_mlierr:	dc.b	"MLI ERROR $",0
s_pos:		dc.b	"POS ",0
s_end:		dc.b	"END",0
s_nosound:	dc.b	"(NONE)",0
s_m:		dc.b	"M",0
s_s:		dc.b	"S",0
s_palette:	dc.b	"SOUND PALETTE  PAGE ",0
s_of16:		dc.b	" OF 16",0
s_track:	dc.b	"TRACK ",0
s_plays:	dc.b	" PLAYS ",0
s_cols:		dc.b	" NO NAME            RATE   ROOT LENGTH   LOOP             TRACKS",0
s_gt:		dc.b	">",0
s_dash:		dc.b	"-",0
s_empty0:	dc.b	0
	even

; ---- MLI parameter tables
p_open:		dc.b	3,0,0,0
		dc.b	IOBUF&$ff,(IOBUF>>8)&$ff,IOBUF>>16
		dc.b	0
p_rw:		dc.b	4,0,0,0,0,0,0,0,0
p_close:	dc.b	1,0
p_eof:		dc.b	2,0,0,0,0
p_destroy:	dc.b	1,0,0,0
p_create:	dc.b	7,0,0,0,$c3,$d5,0,0,$01,0,0,0,0
	even

; ---- variables
oldsp:		dc.l	0
songp:		dc.l	0		; the song's length in pulses
undocur:	dc.l	0		; the undo records: the next (or the one to redo)
undotop:	dc.l	0		; and the end of the ones to redo
poolbot:	dc.l	0		; the samples' bottom (they reach to MEMTOP)
gridhi:		dc.l	0		; the grid's end (the song's)
gridkeep:	dc.l	0		; the end of the cells that are the grid's (past gridhi: cleared)
undobase:	dc.l	0		; the undo records' start
clipaddr:	dc.l	0		; the clipboard
loadsize:	dc.l	0		; the file being loaded: its size, where it is
lbuf:		dc.l	0
morder:		dc.l	0		; (MOD import) the order table, patterns, samples, pattern
mpat:		dc.l	0
msamp:		dc.l	0
mpatp:		dc.l	0
markp:		dc.l	0		; (parsesnd) MARK's data
pframes:	dc.l	0		; (parsesnd) the frames, the loop
pls:		dc.l	0
ple:		dc.l	0
mute:		dc.l	0		; the tracks muted, soloed (bit n: track n)
solo:		dc.l	0
oldsr:		dc.w	0
bpm:		dc.w	0		; the song's settings
qpm:		dc.w	0
swing:		dc.w	0
bars:		dc.w	0
roll:		dc.w	0		; (rolltab's index)
loopon:		dc.w	0
step:		dc.w	0		; rows the cursor moves after a note
octave:		dc.w	0		; the piano keys' octave
mix:		dc.w	0		; IO_SND_MIX
slot:		dc.w	0		; pulses a row
mlen:		dc.w	0		; pulses a measure
maxbars:	dc.w	0
nrows:		dc.w	0		; the song's rows
view:		dc.w	0		; 0 the roll, 1 the sounds
drag:		dc.w	0		; 1 selecting, 2 an event's end, 3 a button held
rptid:		dc.w	0		; the button held (-1: none), ticks until it repeats
rptcnt:		dc.w	0
prevcnt:	dc.w	0		; a note being tried: ticks until it's let go, its voice
prevvoice:	dc.w	0
playing:	dc.w	0
shownpos:	dc.w	0		; the position shown (a pulse)
curtrk:		dc.w	0		; the cursor (its track: -1 the global track)
gany:		dc.w	0		; nonzero: the global track may have events
evmode:		dc.w	0		; the event's fields shown: 0 a sound track's, 1 the global
gsel:		dc.w	0		; (gadj) a selection's
clipg:		dc.w	0		; the clipboard has the global track's cells (first)
dgcell:		ds.b	8		; the global event new ones are made from
currow:		dc.w	0
toprow:		dc.w	0		; the roll's first row, first track
trkleft:	dc.w	0
selon:		dc.w	0		; a selection: from selat, selar (the anchor) to selbt, selbr
selat:		dc.w	0
selar:		dc.w	0
selbt:		dc.w	0
selbr:		dc.w	0
selt0:		dc.w	0		; (drawgrid) its bounds
selt1:		dc.w	0
selr0:		dc.w	0
selr1:		dc.w	0
palsel:		dc.w	0		; the sound chosen in the sounds view
dirty:		dc.w	0		; the song changed since it was saved
grabtrk:	dc.w	0		; the event whose end is held
grabq:		dc.w	0
fld:		dc.w	0		; (fieldchange) the field, the change
fdelta:		dc.w	0
lastfield:	dc.w	0
clipok:		dc.w	0		; the clipboard holds cells
keepclip:	dc.w	0		; (pushundo) the clipboard stays
mmaxp:		dc.w	0		; (loading) the pulses the grid can have
mnch:		dc.w	0		; (MOD import) channels, samples, orders, patterns, a row's bytes
mnsamp:		dc.w	0
msonglen:	dc.w	0
mnpat:		dc.w	0
mrowb:		dc.w	0
mspeed:		dc.w	0
mtempo:		dc.w	0
mlastq:		dc.w	0		; (modimport) the tempo so far (-1: none yet)
mord:		dc.w	0
mstart:		dc.w	0
mbrk:		dc.w	0
mjump:		dc.w	0
ntr:		dc.w	0
mnotes:		dc.w	0
mdrop:		dc.w	0
mtrunc:		dc.w	0
mpass:		dc.w	0		; (MOD import) 0 counting, 1 making the notes
mshare:		dc.w	0		; (MOD import) channels share tracks
mvol:		dc.w	0
mnote:		dc.w	0
clipnt:		dc.w	0		; the clipboard: tracks, pulses
clipnp:		dc.w	0
cx:		dc.w	0		; (drawcol) the column's x, its track, the pulses in view
ct:		dc.w	0
vp0:		dc.w	0
vp1:		dc.w	0
prate:		dc.w	0		; (parsesnd) the rate
rhead:		dc.w	0		; the event ring
rtail:		dc.w	0
ended:		dc.b	0		; (the handler) the song ended
quitreq:	dc.b	0
lasttick:	dc.b	0
oldmode:	dc.b	0
proot:		dc.b	0		; (parsesnd) the root note
onebyte:	dc.b	0
	even
dcell:		ds.b	8		; the event's fields: new events are made from it
trycellb:	ds.b	8		; (c_splay) a note to try
trksnd:		ds.b	NTRK		; each track's sound
gatecut:	ds.b	NTRK		; (the handler) each track's note ends with a cut
usedmap:	ds.b	256		; (unused) the sounds the tracks play
gates:		ds.w	NTRK		; each track's pulses until its release (0: none)
dmat:		ds.b	16		; the DMA's parameter block
path:		ds.b	66		; a counted pathname
name:		ds.b	66		; the file name (as typed)
dirname:	ds.b	66		; the directory LOAD DIR reads (as typed)
numtxt:		ds.b	10
songname:	ds.b	16
strbuf:		ds.b	100
ring:		ds.b	RINGN*8
progend:
