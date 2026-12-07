; snddrv68.i - the games' sound driver for the 68000 (docs/game-sound.md). snddrv816.a is
; the same for the 65816, routine for routine. A game includes it (and its tables, made
; by sndlib.py: snd_fxtab, snd_intab, snd_songs) and calls:
;
;   snd_init     the sound on, the mix / 2, everything quiet (at the start)
;   snd_quit     everything off (before going back to the monitor)
;   sfx_play     effect D0 (SFX_...), pan D1.W (-32768 left .. 32767 right)
;   mus_start    song D0 (MUS_...), from its start
;   mus_stop     no music
;   mus_hush     the music's notes quiet for a pause (mus_tick goes on where it was)
;   mus_tick     once a frame (or more often): the music, by the clock (IO_TICKS)
;   snd_cycle    the sound mode: all on, effects only (no music), silent, all on ...
;
; Every routine keeps every register. The music plays on voices 0-3, a channel each; the
; effects take voices 4-11 in turn, so up to 8 overlap and the oldest makes way.

SND_REG_WRITE	equ	$1bfd01
SND_REG		equ	$1bfd02
SND_REG_SELECT	equ	$1bfd06
SND_TRIGGER	equ	$1bfd07
SND_RELEASE	equ	$1bfd08
SND_OFF		equ	$1bfd09
SND_ON		equ	$1bfd11
SND_ALLOFF	equ	$1bfd12
SND_MASTER	equ	$1bfd13
SND_MUTE	equ	$1bfd20
SND_SOLO	equ	$1bfd24
SND_MIX		equ	$1bfd28
SND_GAMEMIX	equ	1		; the games' mix: the sum / 2 (docs/audio.md)
SND_TICKS	equ	$1bfc24

SND_FXFIRST	equ	4		; the effects' voices: 4-11
SND_FXN		equ	8

; a channel's state (snd_ch: 4 of these)
CH_PTR		equ	0		; .l the next event
CH_START	equ	4		; .l the stream's start (where a loop goes)
CH_WAIT		equ	8		; .w ticks until the next event
CH_INST		equ	10		; .w the instrument (x 24: its offset in snd_intab)
CH_PAN		equ	12		; .w
CH_ACT		equ	14		; .w nonzero while it plays
CH_SIZE		equ	16

snd_init:
	movem.l	d0/a0,-(sp)
	move.b	#$80,SND_ON		; (the voice registers cleared)
	move.b	#$ff,SND_MASTER
	move.b	#$ff,SND_MASTER+1
	move.b	#SND_GAMEMIX,SND_MIX
	moveq	#0,d0
	move.b	d0,SND_MUTE
	move.b	d0,SND_MUTE+1
	move.b	d0,SND_MUTE+2
	move.b	d0,SND_MUTE+3
	move.b	d0,SND_SOLO
	move.b	d0,SND_SOLO+1
	move.b	d0,SND_SOLO+2
	move.b	d0,SND_SOLO+3
	lea	snd_ch,a0
	moveq	#4*CH_SIZE/2-1,d0
.c:
	clr.w	(a0)+
	dbra	d0,.c
	clr.w	snd_nextfx
	move.b	SND_TICKS,snd_last
	movem.l	(sp)+,d0/a0
	rts

snd_quit:
	move.b	#0,SND_ALLOFF
	move.b	#0,SND_ON
	rts

; all on -> effects only -> silent -> all on
snd_cycle:
	move.l	d0,-(sp)
	move.w	snd_mode,d0
	addq.w	#1,d0
	cmp.w	#3,d0
	blo	.s
	moveq	#0,d0
.s:
	move.w	d0,snd_mode
	beq	.r
	moveq	#3,d0			; music off: its voices quiet (the song waits where it is)
.o:
	move.b	d0,SND_OFF
	dbra	d0,.o
	cmp.w	#2,snd_mode
	bne	.r
	move.b	#0,SND_ALLOFF		; silent: the effects too
.r:
	move.b	SND_TICKS,snd_last
	move.l	(sp)+,d0
	rts

; effect D0, pan D1
sfx_play:
	movem.l	d0-d3/a0,-(sp)
	cmp.w	#2,snd_mode
	beq	.r
	lea	snd_fxtab,a0
	mulu	#12,d0
	adda.l	d0,a0
	move.w	snd_nextfx,d0		; the voice: the next in turn
	addq.w	#1,snd_nextfx
	and.w	#SND_FXN-1,d0
	addq.w	#SND_FXFIRST,d0
	move.b	d0,SND_OFF
	move.w	d1,d3			; (the pan)
	moveq	#0,d1
	move.l	(a0)+,d2		; start, end
	bsr	snd_setreg
	moveq	#1,d1
	move.l	(a0)+,d2
	bsr	snd_setreg
	moveq	#2,d1			; no loop
	moveq	#0,d2
	bsr	snd_setreg
	moveq	#3,d1
	bsr	snd_setreg
	moveq	#4,d1			; the rate, the volume
	move.w	(a0)+,d2
	bsr	snd_setreg
	moveq	#5,d1
	move.w	(a0)+,d2
	bsr	snd_setreg
	moveq	#6,d1
	move.w	d3,d2
	bsr	snd_setreg
	move.b	d0,SND_TRIGGER
.r:
	movem.l	(sp)+,d0-d3/a0
	rts

; song D0 from its start
mus_start:
	movem.l	d0-d1/a0-a1,-(sp)
	bsr	mus_stop
	lea	snd_songs,a1
	lsl.w	#4,d0
	adda.w	d0,a1
	lea	snd_ch,a0
	moveq	#3,d1
.c:
	move.l	(a1)+,d0
	move.l	d0,CH_PTR(a0)
	move.l	d0,CH_START(a0)
	move.w	#1,CH_WAIT(a0)
	clr.w	CH_INST(a0)
	clr.w	CH_PAN(a0)
	tst.l	d0
	sne	d0
	ext.w	d0
	move.w	d0,CH_ACT(a0)
	lea	CH_SIZE(a0),a0
	dbra	d1,.c
	move.b	SND_TICKS,snd_last
	movem.l	(sp)+,d0-d1/a0-a1
	rts

mus_stop:
	movem.l	d0/a0,-(sp)
	lea	snd_ch,a0
	moveq	#3,d0
.c:
	clr.w	CH_ACT(a0)
	move.b	d0,SND_OFF
	lea	CH_SIZE(a0),a0
	dbra	d0,.c
	movem.l	(sp)+,d0/a0
	rts

mus_hush:
	move.l	d0,-(sp)
	moveq	#3,d0
.o:
	move.b	d0,SND_OFF
	dbra	d0,.o
	move.l	(sp)+,d0
	rts

; the music: a tick for each tick of the clock since the last call (up to 8 at once)
mus_tick:
	movem.l	d0-d7/a0-a2,-(sp)
	move.b	SND_TICKS,d7
	move.b	d7,d6
	sub.b	snd_last,d6		; D6: the ticks since
	move.b	d7,snd_last
	tst.w	snd_mode
	bne	.r			; (no music: it waits where it is)
	and.w	#$ff,d6
	beq	.r
	cmp.w	#8,d6
	bls	.t
	moveq	#8,d6
.t:
	lea	snd_ch,a0
	moveq	#0,d5			; D5: the channel (its voice)
.c:
	tst.w	CH_ACT(a0)
	beq	.nc
	subq.w	#1,CH_WAIT(a0)
	bne	.nc
	bsr	snd_events
.nc:
	lea	CH_SIZE(a0),a0
	addq.w	#1,d5
	cmp.w	#4,d5
	blo	.c
	subq.w	#1,d6
	bne	.t
.r:
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; channel A0 (voice D5): its events, up to the next that takes time
snd_events:
	move.l	CH_PTR(a0),a1
.e:
	moveq	#0,d0
	move.b	(a1)+,d0
	bmi	.ev
	moveq	#0,d1			; a note: D0 for (A1) ticks
	move.b	(a1)+,d1
	move.w	d1,CH_WAIT(a0)
	move.l	a1,CH_PTR(a0)
	bra	snd_note
.ev:
	cmp.b	#$80,d0
	bne	.e1
	move.b	(a1)+,d1		; a rest: the note released
	and.w	#$ff,d1
	move.w	d1,CH_WAIT(a0)
	move.b	d5,SND_RELEASE
	bra	.out
.e1:
	cmp.b	#$81,d0
	bne	.e3
	move.b	(a1)+,d0		; the instrument
	and.w	#$ff,d0
	mulu	#24,d0
	move.w	d0,CH_INST(a0)
	bra	.e
.e3:
	cmp.b	#$83,d0
	bne	.e4
	move.b	(a1)+,d0		; a drum: an effect on this voice
	and.w	#$ff,d0
	move.b	(a1)+,d1
	and.w	#$ff,d1
	move.w	d1,CH_WAIT(a0)
	move.l	a1,CH_PTR(a0)
	bra	snd_drum
.e4:
	cmp.b	#$84,d0
	bne	.e5
	move.b	(a1)+,d0		; the pan
	ext.w	d0
	lsl.w	#8,d0
	move.w	d0,CH_PAN(a0)
	bra	.e
.e5:
	cmp.b	#$85,d0
	bne	.e6
	move.b	(a1)+,d1		; a longer note or rest: wait on
	and.w	#$ff,d1
	move.w	d1,CH_WAIT(a0)
	bra	.out
.e6:
	cmp.b	#$fe,d0
	bne	.e7
	clr.w	CH_ACT(a0)		; the end: the last note let go
	move.b	d5,SND_RELEASE
	bra	.out
.e7:
	move.l	CH_START(a0),a1		; ($ff) the loop: from the start
	bra	.e
.out:
	move.l	a1,CH_PTR(a0)
	rts

; note D0 on channel A0, voice D5
snd_note:
	lea	snd_intab,a2
	adda.w	CH_INST(a0),a2
	move.w	d0,d3			; D3: the note
	move.w	d5,d0			; D0: the voice
	move.b	d0,SND_OFF
	moveq	#0,d1			; start, end, loop start, loop end
.r:
	move.l	(a2)+,d2
	bsr	snd_setreg
	addq.w	#1,d1
	cmp.w	#4,d1
	blo	.r
	move.l	(a2)+,a1		; the rate: from the instrument's table
	add.w	d3,d3
	moveq	#0,d2
	move.w	(a1,d3.w),d2
	bsr	snd_setreg
	moveq	#5,d1			; the volume, the pan
	move.w	(a2),d2
	bsr	snd_setreg
	moveq	#6,d1
	move.w	CH_PAN(a0),d2
	bsr	snd_setreg
	move.b	d0,SND_TRIGGER
	move.l	CH_PTR(a0),a1
	rts

; drum D0 (an effect) on channel A0, voice D5
snd_drum:
	lea	snd_fxtab,a2
	mulu	#12,d0
	adda.l	d0,a2
	move.w	d5,d0
	move.b	d0,SND_OFF
	moveq	#0,d1
	move.l	(a2)+,d2
	bsr	snd_setreg
	moveq	#1,d1
	move.l	(a2)+,d2
	bsr	snd_setreg
	moveq	#2,d1
	moveq	#0,d2
	bsr	snd_setreg
	moveq	#3,d1
	bsr	snd_setreg
	moveq	#4,d1
	move.w	(a2)+,d2
	bsr	snd_setreg
	moveq	#5,d1
	move.w	(a2)+,d2
	bsr	snd_setreg
	moveq	#6,d1
	move.w	CH_PAN(a0),d2
	bsr	snd_setreg
	move.b	d0,SND_TRIGGER
	rts

; register D1 of voice D0 = D2 (24 bits; keeps every register)
snd_setreg:
	move.l	d2,-(sp)
	move.b	d2,SND_REG
	lsr.l	#8,d2
	move.b	d2,SND_REG+1
	lsr.l	#8,d2
	move.b	d2,SND_REG+2
	move.b	#0,SND_REG+3
	move.b	d1,SND_REG_SELECT
	move.b	d0,SND_REG_WRITE
	move.l	(sp)+,d2
	rts

	even
snd_ch:		ds.b	4*CH_SIZE	; the music's channels
snd_nextfx:	dc.w	0		; the effects' next voice
snd_mode:	dc.w	0		; 0 all on, 1 effects only, 2 silent
snd_last:	dc.b	0		; IO_TICKS (its low byte) at the last mus_tick
	even
