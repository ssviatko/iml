; sys68.s - the 68000 system ROM: interrupts, fatal errors and the mouse (docs/mouse.md)
;
; Assemble with vasm: vasmm68k_mot -Fbin -m68000 -opt-brajmp -o sys68.bin sys68.s
; The image is loaded at $ff0000 (m68k.c). sys816.a is the same for the 65816, routine for
; routine.
;
; The monitor checks for "IMLSYSTM" at +8 at power on and reset. If it's there, it points
; the SYS vector ($001030) at +0 and the IRQ vector ($001038) at +20, and calls +28. The
; 68000's interrupt autovectors (levels 1-6) all go to the IRQ vector.
;
; Calling it: the function number in D0.B, then jsr $1030. Numbers in D1.W and D2.W, a
; pointer in A0. It returns D0.L = 0, carry clear (Z set) when it worked; D0.L = an error
; number, carry set when it didn't. Results in D1-D3 or A0. Other registers are kept.

SYSBASE		equ	$ff0000
IO		equ	$dffc00
IO_MOUSEQ_INT	equ	IO+$07
IO_MOUSE_EVENT_X equ	IO+$08
IO_MOUSE_EVENT_Y equ	IO+$0a
IO_MOUSE_BUTTON	equ	IO+$0c
IO_MOUSE_STROBE	equ	IO+$0d
IO_MOUSEQ_CLEAR	equ	IO+$0f
IO_CON_CLS	equ	IO+$10
IO_CON_COLOR	equ	IO+$11
IO_CON_CHAROUT	equ	IO+$12
IO_CON_REGISTER	equ	IO+$13
IO_CON_CURSORH	equ	IO+$14
IO_CON_CURSORV	equ	IO+$15
IO_CON_CURSOR	equ	IO+$16
IO_VIDMODE	equ	IO+$20
IO_VIEWPAGE	equ	IO+$18		; the video page shown
IO_DRAWPAGE	equ	IO+$19		; the video page drawn on
IO_GR_SPRITES_ON equ	IO+$7e
IO_GR_SPRITE_TABLE equ	IO+$80
IO_GR_LAYER	equ	IO+$84

; the system's RAM, $001048-$0010ff (the vectors are at $001030-$001047)
HANDLERS	equ	$1050		; 8 IRQ handlers, 4 bytes each, 0 = a free slot
NHANDLERS	equ	8
M_ON		equ	$1070		; nonzero: MOUSE_ON
M_SHOWN		equ	$1071		; nonzero: the cursor is shown
M_X		equ	$1072		; (word) where the mouse is
M_Y		equ	$1074
M_BTNS		equ	$1076		; buttons held: bit n-1 for button n
M_LBTN		equ	$1077		; the last button pressed (0: none yet)
M_LX		equ	$1078		; (word) where it was pressed
M_LY		equ	$107a
M_CB		equ	$107c		; (long) the callback, 0 = none
M_CUR		equ	$1080		; (long) the cursor: a 516 byte cursor record
M_OWN		equ	$1088		; nonzero: the sprite table is ours (MOUSE_ON set it up)
SER_CB		equ	$10d0		; 4 longs: each serial port's callback, 0 = none
SPRTAB		equ	$1090		; our sprite table: count, pad, then the cursor's sprite
SPR		equ	SPRTAB+2	; the cursor's sprite (18 bytes, little endian)

VERSION		equ	$0100
NFUNCS		equ	49

; errors
E_FUNC		equ	1		; no such function
E_ARG		equ	2		; a bad number or pointer
E_FULL		equ	3		; no free IRQ handler slot
E_NOTFOUND	equ	4		; no such IRQ handler
E_MODE		equ	5		; not a graphics mode

	org SYSBASE

	dc.w $4ef9			; +0 jmp sys_call
	dc.l sys_call
	dc.w 0
	dc.b "IMLSYSTM"			; +8
	dc.l SYSBASE			; +16 where it was assembled for
	dc.w $4ef9			; +20 jmp sys_irq
	dc.l sys_irq
	dc.w 0
	dc.w $4ef9			; +28 jmp sys_reset
	dc.l sys_reset
	dc.w 0

; ---------------------------------------------------------------- calls

functab:
	dc.l f_version			; 0 SYS_VERSION: D1 = the version ($0100)
	dc.l f_irqadd			; 1 IRQ_ADD: A0 = a handler
	dc.l f_irqremove		; 2 IRQ_REMOVE: A0 = the handler
	dc.l f_fatal			; 3 FATAL: A0 = the message
	dcb.l 12,0			; 4-15
	dc.l f_mouseon			; 16 MOUSE_ON
	dc.l f_mouseoff			; 17 MOUSE_OFF
	dc.l f_show			; 18 MOUSE_SHOW
	dc.l f_hide			; 19 MOUSE_HIDE
	dc.l f_shape			; 20 MOUSE_SHAPE: D1 = a ROM cursor 0-5
	dc.l f_custom			; 21 MOUSE_CUSTOM: A0 = a cursor record
	dc.l f_state			; 22 MOUSE_STATE: D1 = x, D2 = y, D3 = buttons held
	dc.l f_lastpress		; 23 MOUSE_LASTPRESS: D1 = x, D2 = y, D3 = the button
	dc.l f_callback			; 24 MOUSE_CALLBACK: A0 = the callback, 0 = none
	dc.l f_sprite			; 25 MOUSE_SPRITE: A0 = the cursor's sprite
	dc.l f_cursors			; 26 MOUSE_CURSORS: A0 = the ROM cursor table
	dc.l f_serialon			; 27 SERIAL_ON: D1 = port, D2 = events, A0 = the callback
	dc.l f_serialoff		; 28 SERIAL_OFF: D1 = port
	dcb.l 3,0			; 29-31
	dc.l f_gsize			; 32 GFX_SIZE: D1 = width, D2 = height
	dc.l f_gcls			; 33 GFX_CLS
	dc.l f_gpen			; 34 GFX_PEN: D1.W = the colour
	dc.l f_ggetpen			; 35 GFX_GETPEN: D1 = the colour
	dc.l f_gplot			; 36 GFX_PLOT: (D1, D2)
	dc.l f_gline			; 37 GFX_LINE: (D1, D2)-(D3, D4)
	dc.l f_grect			; 38 GFX_RECT
	dc.l f_gfillrect		; 39 GFX_FILLRECT
	dc.l f_gcircle			; 40 GFX_CIRCLE
	dc.l f_gfillcircle		; 41 GFX_FILLCIRCLE
	dc.l f_ggradrect		; 42 GFX_GRADRECT: D5.W start, D6.W end, A0 the angle
	dc.l f_ggradcircle		; 43 GFX_GRADCIRCLE
	dc.l f_gdither			; 44 GFX_DITHER: D1 = 0 off
	dc.l f_gtext			; 45 GFX_TEXT: (D1, D2), A0 = text, D3 = length
	dc.l f_gtextwidth		; 46 GFX_TEXTWIDTH: A0, D3 -> D1
	dc.l f_gfont			; 47 GFX_FONT: A0 = the font
	dc.l f_gpixat			; 48 GFX_PIXAT: (D1, D2) -> D1 = the pixel's colour

sys_call:
	move.l a1,-(sp)
	cmp.b #NFUNCS,d0
	bhs.s .bad
	move.l d0,-(sp)
	and.w #$ff,d0
	add.w d0,d0
	add.w d0,d0
	lea functab(pc),a1
	move.l (a1,d0.w),a1
	move.l (sp)+,d0
	cmp.w #0,a1
	beq.s .bad
	jsr (a1)
	move.l (sp)+,a1			; (the flags are kept)
	rts
.bad:
	move.l (sp)+,a1
	moveq #E_FUNC,d0
	ori #1,ccr
	rts

ok:
	moveq #0,d0			; D0 = 0, Z set, carry clear
	rts
err_arg:
	moveq #E_ARG,d0
	ori #1,ccr
	rts

f_version:
	move.w #VERSION,d1
	bra.s ok

; ---------------------------------------------------------------- interrupts

; IRQ_ADD: A0 = a handler to add to the chain (already there: nothing changes)
f_irqadd:
	movem.l d1/a1,-(sp)
	bsr.s irqfind
	beq.s .done			; already there
	move.l a0,-(sp)
	sub.l a0,a0
	bsr.s irqfind			; a free slot
	move.l (sp)+,a0
	bne.s .full
	move.l a0,(a1)
.done:
	movem.l (sp)+,d1/a1
	bra.s ok
.full:
	movem.l (sp)+,d1/a1
	moveq #E_FULL,d0
	ori #1,ccr
	rts

; IRQ_REMOVE: A0 = the handler to take out of the chain
f_irqremove:
	movem.l d1/a1,-(sp)
	bsr.s irqfind
	bne.s .no
	clr.l (a1)
	movem.l (sp)+,d1/a1
	bra.s ok
.no:
	movem.l (sp)+,d1/a1
	moveq #E_NOTFOUND,d0
	ori #1,ccr
	rts

; the slot holding A0 (0: a free slot): A1 = the slot and Z set, or Z clear: none
irqfind:
	lea HANDLERS,a1
	moveq #NHANDLERS-1,d1
.l:
	cmp.l (a1),a0
	beq.s .r
	addq.l #4,a1
	dbra d1,.l
	moveq #1,d1			; Z clear
.r:
	rts

; the IRQ vector: offer the interrupt to each handler in turn until one takes it. A
; handler is called (jsr) in supervisor mode, at the interrupt's level: it may change any
; register, and returns with carry clear if it dealt with the interrupt, carry set if it
; wasn't its device. Nobody claiming it is a fatal error
sys_irq:
	movem.l d0-d7/a0-a6,-(sp)
	lea HANDLERS,a5
	moveq #NHANDLERS-1,d7
.l:
	move.l (a5)+,d0
	beq.s .n
	move.l d0,a0
	movem.l d7/a5,-(sp)
	jsr (a0)
	movem.l (sp)+,d7/a5		; (MOVEM keeps the flags)
	bcc.s .done
.n:
	dbra d7,.l
	lea unclaimed(pc),a0
	bra fatal
.done:
	movem.l (sp)+,d0-d7/a0-a6
	rte

unclaimed:
	dc.b "UNCLAIMED INTERRUPT",0
	even

; ---------------------------------------------------------------- the serial ports

IO_SER_PORTS	equ	$dffd71		; (docs/serial.md)
IO_SER_SELECT	equ	$dffd70
IO_SER_INTEN	equ	$dffd76
IO_SER_INT	equ	$dffd77

; SERIAL_ON: D1 = a port 0-3, D2 = which events interrupt (IO_SER_INTEN's bits), A0 = the
; callback. It's called in supervisor mode with D1.B = the port and D2.B = the events that
; happened (IO_SER_INT, already cleared); it may change any register. Received data
; interrupts for as long as bytes are waiting, so the callback takes them all. Lowers the
; interrupt mask to 0
f_serialon:
	cmp.w #3,d1
	bhi err_arg
	tst.b d2
	beq err_arg
	cmp.w #0,a0
	beq err_arg
	movem.l d1/a0-a2,-(sp)
	move.l a0,a2
	lea m_serial(pc),a0
	bsr f_irqadd
	bcs.s .full
	lea SER_CB,a0
	move.w d1,a1
	add.w a1,a1
	add.w a1,a1
	move.l a2,0(a0,a1.w)
	move.b IO_SER_SELECT,-(sp)
	move.b d1,IO_SER_SELECT
	move.b #$1f,IO_SER_INT		; (nothing that happened before)
	move.b d2,IO_SER_INTEN
	move.b (sp)+,IO_SER_SELECT
	andi.w #$f8ff,sr
	movem.l (sp)+,d1/a0-a2
	bra ok
.full:
	movem.l (sp)+,d1/a0-a2
	moveq #E_FULL,d0
	ori #1,ccr
	rts

; SERIAL_OFF: D1 = the port: no more interrupts from it
f_serialoff:
	cmp.w #3,d1
	bhi err_arg
	movem.l d1/a0,-(sp)
	move.b IO_SER_SELECT,-(sp)
	move.b d1,IO_SER_SELECT
	clr.b IO_SER_INTEN
	move.b (sp)+,IO_SER_SELECT
	lea SER_CB,a0
	add.w d1,d1
	add.w d1,d1
	clr.l 0(a0,d1.w)
	tst.l (a0)+
	bne.s .r
	tst.l (a0)+
	bne.s .r
	tst.l (a0)+
	bne.s .r
	tst.l (a0)
	bne.s .r
	lea m_serial(pc),a0
	bsr f_irqremove			; (not there: no matter)
.r:
	movem.l (sp)+,d1/a0
	bra ok

; the serial ports' IRQ handler: the callback of every port that's interrupting. Carry
; clear if one of ours was, set if not
m_serial:
	move.b IO_SER_SELECT,-(sp)
	moveq #0,d4			; the port
	moveq #0,d5			; ours
.l:
	move.b IO_SER_PORTS,d0
	moveq #4,d1
	add.w d4,d1
	btst d1,d0
	beq.s .n
	lea SER_CB,a0
	move.w d4,d1
	add.w d1,d1
	add.w d1,d1
	move.l 0(a0,d1.w),d0
	beq.s .n
	moveq #1,d5
	move.b d4,IO_SER_SELECT
	moveq #0,d2
	move.b IO_SER_INT,d2
	move.b d2,IO_SER_INT
	move.l d0,a0
	move.w d4,d1
	movem.l d4-d5,-(sp)
	jsr (a0)
	movem.l (sp)+,d4-d5
.n:
	addq.w #1,d4
	cmp.w #4,d4
	blo.s .l
	move.b (sp)+,IO_SER_SELECT
	tst.w d5
	beq.s .no
	andi #$fe,ccr
	rts
.no:
	ori #1,ccr
	rts

; ---------------------------------------------------------------- fatal errors

; FATAL: A0 = the message (0 terminated, up to 40 characters shown). Interrupts off, the
; mouse, the sprites and the tile layer off, then the 40 column text screen in red with
; the message in the middle. It never returns: Ctrl-Alt-End resets the machine
f_fatal:
fatal:
	move.w #$2700,sr
	clr.b IO_MOUSEQ_INT
	clr.b IO_GR_SPRITES_ON
	clr.b IO_GR_LAYER
	clr.b IO_GR_LAYER+1
	clr.b IO_GR_LAYER+2
	clr.b IO_GR_LAYER+3
	clr.b IO_VIEWPAGE		; page 0 shown and drawn on
	clr.b IO_DRAWPAGE
	clr.b IO+$06			; no purple mouse cell (IO_MOUSE_CELL)
	move.b #9,IO_VIDMODE		; 80 column text
	clr.b IO_CON_CURSOR
	move.b #$01,IO_CON_COLOR	; red on black
	move.b #' ',IO_CON_CHAROUT
	move.b d0,IO_CON_CLS
	move.l a0,a1
	lea .title(pc),a0
	moveq #6,d1
	bsr.s center
	move.l a1,a0
	moveq #8,d1
	bsr.s center
	lea .reset(pc),a0
	moveq #10,d1
	bsr.s center
.hang:
	bra.s .hang
.title:
	dc.b "*** FATAL ERROR ***",0
.reset:
	dc.b "PRESS CTRL-ALT-END TO RESET",0
	even

; print the string at A0 in the middle of row D1 of the 40 column screen
center:
	moveq #0,d0
.len:
	tst.b (a0,d0.w)
	beq.s .l2
	addq.w #1,d0
	cmp.w #40,d0
	blo.s .len
.l2:
	move.b d1,IO_CON_CURSORV
	moveq #40,d1
	sub.w d0,d1
	lsr.w #1,d1
	move.b d1,IO_CON_CURSORH
	subq.w #1,d0
	bmi.s .r
.p:
	move.b (a0)+,IO_CON_CHAROUT
	move.b d0,IO_CON_REGISTER
	dbra d0,.p
.r:
	rts

; ---------------------------------------------------------------- the mouse

; power on and reset: no handlers, the mouse off, the arrow cursor
sys_reset:
	movem.l d0-d1/a0-a1,-(sp)
	clr.b IO_MOUSEQ_INT
	move.b d0,IO_MOUSEQ_CLEAR
	lea HANDLERS,a0
	moveq #NHANDLERS-1,d0
.c:
	clr.l (a0)+
	dbra d0,.c
	clr.b M_ON
	move.b #1,M_SHOWN
	clr.w M_X
	clr.w M_Y
	clr.b M_BTNS
	clr.b M_LBTN
	clr.w M_LX
	clr.w M_LY
	clr.l M_CB
	clr.l SER_CB
	clr.l SER_CB+4
	clr.l SER_CB+8
	clr.l SER_CB+12
	clr.b M_OWN
	lea SPRTAB,a0			; our sprite table: 1 sprite, the cursor (hidden)
	move.b #1,(a0)+
	clr.b (a0)+
	move.b #16,(a0)+		; +0 16 x 16
	move.b #$40,(a0)+		; +1 hidden, the pixels are at the pointer
	move.b #1,(a0)+			; +2 copy
	clr.b (a0)+			; +3
	moveq #13,d0			; +4 x, +6 y, +8 next, +12 key, +14 pixels
.z:
	clr.b (a0)+
	dbra d0,.z
	lea cur_arrow,a0
	bsr setcur
	bsr g_reset
	movem.l (sp)+,d0-d1/a0-a1
	rts

; MOUSE_ON: clear the queue, start tracking the mouse with interrupts and show the
; cursor. If no sprites are on, the cursor gets a sprite table of its own; if they are,
; the program links the cursor's sprite (MOUSE_SPRITE) into its table. Lowers the
; interrupt mask to 0 (the caller must be in supervisor mode)
f_mouseon:
	movem.l d1/a0-a1,-(sp)
	tst.b M_ON
	bne.s .done
	move.b d0,IO_MOUSEQ_CLEAR
	clr.b M_BTNS
	lea m_irq(pc),a0
	bsr f_irqadd
	bcs.s .full
	cmp.b #$80,IO_GR_SPRITES_ON
	beq.s .theirs
	move.l #SPRTAB,d0		; the sprite table: ours
	lea IO_GR_SPRITE_TABLE,a0
	bsr stle32
	move.b #$80,IO_GR_SPRITES_ON
	move.b #1,M_OWN
.theirs:
	move.b #1,M_ON
	move.b #1,M_SHOWN
	bsr m_vis
	bsr m_place
	move.b #$80,IO_MOUSEQ_INT
	andi.w #$f8ff,sr
.done:
	movem.l (sp)+,d1/a0-a1
	bra ok
.full:
	movem.l (sp)+,d1/a0-a1
	moveq #E_FULL,d0
	ori #1,ccr
	rts

; MOUSE_OFF: no more mouse interrupts, the cursor hidden (and our sprite table off)
f_mouseoff:
	movem.l d1/a0-a1,-(sp)
	clr.b IO_MOUSEQ_INT
	move.b d0,IO_MOUSEQ_CLEAR
	lea m_irq(pc),a0
	bsr f_irqremove
	clr.b M_ON
	clr.b M_BTNS
	move.b #$40,SPR+1
	tst.b M_OWN
	beq.s .r
	clr.b IO_GR_SPRITES_ON
	clr.b M_OWN
.r:
	movem.l (sp)+,d1/a0-a1
	bra ok

f_show:
	move.b #1,M_SHOWN
	bsr.s m_vis
	bra ok

f_hide:
	clr.b M_SHOWN
	bsr.s m_vis
	bra ok

; the cursor's sprite shown while the mouse is on and the cursor isn't hidden
m_vis:
	move.b #$40,SPR+1
	tst.b M_ON
	beq.s .r
	tst.b M_SHOWN
	beq.s .r
	move.b #$c0,SPR+1
.r:
	rts

; MOUSE_SHAPE: D1.W = the ROM cursor 0-5
f_shape:
	cmp.w #NCURSORS,d1
	bhs err_arg
	move.l a0,-(sp)
	move.w d1,d0
	mulu #516,d0
	lea cur_arrow,a0
	add.l d0,a0
	bsr.s setcur
	move.l (sp)+,a0
	bra ok

; MOUSE_CUSTOM: A0 = a cursor record (hot spot x, y, key, 16 x 16 pixels)
f_custom:
	move.l a0,d0
	beq err_arg
	bsr.s setcur
	bra ok

; the cursor: A0 = its record. Keeps A0
setcur:
	movem.l d0-d1/a0-a1,-(sp)
	move.l a0,M_CUR
	move.b 2(a0),SPR+12		; the see-through color
	move.b 3(a0),SPR+13
	move.l a0,d0			; the pixels
	addq.l #4,d0
	lea SPR+14,a0
	bsr.s stle32
	bsr.s m_place
	movem.l (sp)+,d0-d1/a0-a1
	rts

; put the cursor's sprite where the mouse is, less the hot spot. Changes D0-D1/A0
m_place:
	move.l M_CUR,a0
	moveq #0,d0
	move.b (a0),d0
	move.w M_X,d1
	sub.w d0,d1
	move.b d1,SPR+4
	lsr.w #8,d1
	move.b d1,SPR+5
	move.b 1(a0),d0
	move.w M_Y,d1
	sub.w d0,d1
	move.b d1,SPR+6
	lsr.w #8,d1
	move.b d1,SPR+7
	rts

; store D0.L little endian at A0 (4 bytes). Changes D0
stle32:
	move.b d0,(a0)
	lsr.l #8,d0
	move.b d0,1(a0)
	lsr.l #8,d0
	move.b d0,2(a0)
	lsr.l #8,d0
	move.b d0,3(a0)
	rts

f_state:
	move.w M_X,d1
	move.w M_Y,d2
	moveq #0,d3
	move.b M_BTNS,d3
	bra ok

f_lastpress:
	move.w M_LX,d1
	move.w M_LY,d2
	moveq #0,d3
	move.b M_LBTN,d3
	bra ok

f_callback:
	move.l a0,M_CB
	bra ok

f_sprite:
	lea SPR,a0
	bra ok

f_cursors:
	lea cursortab,a0
	bra ok

; the mouse's IRQ handler: take every event in the queue. For each: where the mouse is,
; the buttons, the cursor's sprite, then the callback (if there is one) with D0.W = the
; event (1 press, 2 release, 3 move), D1.W = x, D2.W = y, D3.W = the button. Carry clear
; if there was an event (the interrupt was the mouse's), set if not
m_irq:
	moveq #0,d4
.l:
	moveq #0,d0
	move.b IO_MOUSE_STROBE,d0
	beq .end
	moveq #1,d4
	moveq #0,d1
	move.b IO_MOUSE_EVENT_X+1,d1
	lsl.w #8,d1
	move.b IO_MOUSE_EVENT_X,d1
	moveq #0,d2
	move.b IO_MOUSE_EVENT_Y+1,d2
	lsl.w #8,d2
	move.b IO_MOUSE_EVENT_Y,d2
	moveq #0,d3
	move.b IO_MOUSE_BUTTON,d3
	move.b d0,IO_MOUSE_STROBE	; the next event
	move.w d1,M_X
	move.w d2,M_Y
	cmp.b #2,d0
	bhi.s .moved
	move.b d3,d5			; a button: its bit (buttons 1-8)
	subq.b #1,d5
	cmp.b #8,d5
	bhs.s .moved
	cmp.b #1,d0
	bne.s .up
	bset d5,M_BTNS
	move.b d3,M_LBTN
	move.w d1,M_LX
	move.w d2,M_LY
	bra.s .moved
.up:
	bclr d5,M_BTNS
.moved:
	movem.l d0-d1,-(sp)
	bsr m_place
	movem.l (sp)+,d0-d1
	move.l M_CB,d5
	beq .l
	move.l d5,a0
	move.l d4,-(sp)
	jsr (a0)
	move.l (sp)+,d4
	bra .l
.end:
	tst.b d4
	beq.s .no
	moveq #0,d0			; carry clear: it was ours
	rts
.no:
	ori #1,ccr
	rts

; ---------------------------------------------------------------- the ROM cursors

	include "sysgfx68.i"

NCURSORS	equ	6
	even
	include "syscur.i"
