;
; forthgfx68.i: the 68000 Forth's graphics, copied from BASIC (basic.s) with its labels
; given fg_. A6 = Forth's variables (A4) while they run; D_ names are their fields there.
; Made once by a script; change it here now.

fg_vidbase:
	move.l d0,-(sp)
	moveq #3,d0
	and.b IO_DRAWPAGE,d0
	swap d0
	lsl.l #2,d0
	add.l #VIDSTART,d0
	move.l d0,a0
	move.l (sp)+,d0
	rts
; the same in A3. Keeps all else
fg_vidbase3:
	move.l a0,-(sp)
	bsr fg_vidbase
	move.l a0,a3
	move.l (sp)+,a0
	rts

; PAGE n: video page n (0-3) viewed and drawn on. VIEWPAGE n: the page the console shows
; (the sprites and the tile layer over it). DRAWPAGE n: the page the text console, the
; graphics statements, the blitter and the character plotter draw on. D0 = the TX number
fg_pset:
	moveq #0,d0			; whole coordinates: anything off the screen (however
	move.w D_GW(a6),d0		; far) is left out, never wrapped around onto it
	cmp.l d0,d2
	bcc .r
	move.w D_GH(a6),d0
	cmp.l d0,d3
	bcc .r
	move.w d3,d0
	mulu D_GROW(a6),d0
	bsr fg_vidbase
	add.l d0,a0
	moveq #0,d1
	move.w d2,d1
	tst.b D_GDEEP(a6)
	beq .n
	add.l d1,d1
	tst.b D_GRAD(a6)
	bne .g
	move.w d7,(a0,d1.l)
	rts
.g:
	add.l d1,a0
	bsr fg_gradpix			; -> D0, the pixel (bytes swapped)
	move.w d0,(a0)
	rts
.n:
	lsr.w #1,d1
	add.l d1,a0
	move.b (a0),d1
	btst #0,d2
	bne .odd
	and.b #$0f,d1			; the even pixel is the high nibble
	move.b d7,d0
	and.b #$f0,d0
	bra .s
.odd:
	and.b #$f0,d1
	move.b d7,d0
	and.b #$0f,d0
.s:
	or.b d0,d1
	move.b d1,(a0)
.r:
	rts

; fill the rectangle (D2, D3)-(D4, D5), all on the screen and in order, in color D7 with
; the blitter (IO_GR_BLIT mode 5, on DRAWPAGE). keeps everything but D0
fg_bfill:
	move.b #5,IO_BLIT+1		; the mode: fill
	move.w d2,d0			; X1, Y1, X2, Y2 (little endian)
	ror.w #8,d0
	move.w d0,IO_BLIT+2
	move.w d3,d0
	ror.w #8,d0
	move.w d0,IO_BLIT+4
	move.w d4,d0
	ror.w #8,d0
	move.w d0,IO_BLIT+6
	move.w d5,d0
	ror.w #8,d0
	move.w d0,IO_BLIT+8
	tst.b D_GDEEP(a6)		; the color, low byte first
	beq .n
	move.w d7,d0			; (D7 has its bytes swapped already)
	lsr.w #8,d0
	move.b d0,IO_BLIT+$1d
	move.b d7,IO_BLIT+$1e
	bra .go
.n:
	move.b d7,IO_BLIT+$1d		; (the color number in both nibbles: the blitter
	clr.b IO_BLIT+$1e		; takes the low one)
.go:
	move.b d0,IO_BLIT		; go
	rts

; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
fg_hline:
	moveq #0,d0
	move.w D_GH(a6),d0
	cmp.l d0,d3			; (unsigned: a row above the screen is huge)
	bcc .r
	movem.l d2/d4,-(sp)
	tst.l d2
	bpl .a
	moveq #0,d2
.a:
	moveq #0,d0
	move.w D_GW(a6),d0
	subq.l #1,d0
	cmp.l d0,d4
	ble .b
	move.l d0,d4
.b:
	cmp.l d4,d2
	bgt .e
	tst.b D_GRAD(a6)
	bne .px				; a gradient: pixel by pixel
	move.l d5,-(sp)
	move.l d3,d5
	bsr fg_bfill			; otherwise the whole run at once
	move.l (sp)+,d5
	bra .e
.px:
	bsr fg_pset
	addq.l #1,d2
	cmp.l d4,d2
	ble .px
.e:
	movem.l (sp)+,d2/d4
.r:
	rts

; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
fg_dline:
	; wholly to one side of the screen: nothing to draw
	moveq #0,d0
	move.w D_GW(a6),d0
	tst.l d2
	bpl .l1
	tst.l d4
	bmi .r
.l1:
	cmp.l d0,d2
	blt .l2
	cmp.l d0,d4
	bge .r
.l2:
	move.w D_GH(a6),d0
	tst.l d3
	bpl .l3
	tst.l d5
	bmi .r
.l3:
	cmp.l d0,d3
	blt .l4
	cmp.l d0,d5
	bge .r
.l4:
	; short enough to step along (every end within +-16384)?
	move.l #16384,d0
	move.l #-16384,d1
	cmp.l d0,d2
	bge .split
	cmp.l d1,d2
	blt .split
	cmp.l d0,d3
	bge .split
	cmp.l d1,d3
	blt .split
	cmp.l d0,d4
	bge .split
	cmp.l d1,d4
	blt .split
	cmp.l d0,d5
	bge .split
	cmp.l d1,d5
	blt .split
	bra fg_dline_raw
.split:
	; in two at the middle (worked out without overflowing)
	movem.l d2-d5,-(sp)
	move.l d2,d0
	asr.l #1,d0
	move.l d4,d1
	asr.l #1,d1
	add.l d1,d0
	move.l d2,d1
	and.l d4,d1
	and.l #1,d1
	add.l d1,d0			; the middle x
	move.l d3,d1
	asr.l #1,d1
	move.l d5,d6
	asr.l #1,d6
	add.l d6,d1
	move.l d3,d6
	and.l d5,d6
	and.l #1,d6
	add.l d6,d1			; the middle y
	movem.l d0-d1,-(sp)		; mx, my, x0, y0, x1, y1
	move.l 8(sp),d2
	move.l 12(sp),d3
	move.l (sp),d4
	move.l 4(sp),d5
	bsr fg_dline
	movem.l (sp)+,d2-d3
	move.l 8(sp),d4
	move.l 12(sp),d5
	bsr fg_dline
	lea 16(sp),sp
.r:
	rts

; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
fg_dline_raw:
	move.l d4,d0
	sub.l d2,d0
	moveq #1,d1
	tst.l d0
	bpl .x
	neg.l d0
	moveq #-1,d1
.x:
	move.l d0,a1			; dx
	move.l d1,a3			; sx
	move.l d5,d0
	sub.l d3,d0
	moveq #1,d1
	tst.l d0
	bpl .y
	neg.l d0
	moveq #-1,d1
.y:
	neg.l d0
	move.l d0,a2			; -dy
	move.l d1,a4			; sy
	move.l a1,d6
	add.l a2,d6			; err
.l:
	bsr fg_pset
	cmp.l d4,d2
	bne .s
	cmp.l d5,d3
	beq .r
.s:
	move.l d6,d0
	add.l d0,d0			; e2
	cmp.l a2,d0
	blt .n1
	add.l a2,d6
	add.l a3,d2
.n1:
	cmp.l a1,d0
	bgt .l
	add.l a1,d6
	add.l a4,d3
	bra .l
.r:
	rts

; PLOT(x, y [, color])
fg_gorder:
	cmp.l d4,d2
	ble .x
	exg d2,d4
.x:
	cmp.l d5,d3
	ble .y
	exg d3,d5
.y:
	rts

; RECTANGLE(x1, y1, x2, y2 [, color])
fg_fillrect_core:
	bsr fg_gorder
	tst.l d3			; only the rows on the screen
	bpl .a
	moveq #0,d3
.a:
	moveq #0,d0
	move.w D_GH(a6),d0
	subq.l #1,d0
	cmp.l d0,d5
	ble .c
	move.l d0,d5
.c:
	tst.b D_GRAD(a6)
	bne .l				; a gradient: row by row, pixel by pixel
	cmp.l d5,d3
	bgt .r
	tst.l d2			; and the columns: then the blitter fills it all
	bpl .x
	moveq #0,d2
.x:
	moveq #0,d0
	move.w D_GW(a6),d0
	subq.l #1,d0
	cmp.l d0,d4
	ble .y
	move.l d0,d4
.y:
	cmp.l d4,d2
	bgt .r
	bra fg_bfill
.l:
	cmp.l d5,d3
	bgt .r
	bsr fg_hline
	addq.l #1,d3
	bra .l
.r:
	rts

; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
E_X0		equ	-4
E_Y0		equ	-8
E_X1		equ	-12
E_Y1		equ	-16
E_A		equ	-20
E_B		equ	-24
E_B1		equ	-28
E_DX		equ	-32
E_DY		equ	-36
E_ERR		equ	-40
E_FILL		equ	-44
fg_ellipse_core:
	bsr fg_gorder
	link a4,#-44
	move.l d6,E_FILL(a4)
	move.l d4,d0
	sub.l d2,d0			; a
	move.l d5,d1
	sub.l d3,d1			; b
	cmp.l #512,d0
	bhi .big
	cmp.l #512,d1
	bhi .big
	move.l d0,E_A(a4)
	move.l d1,E_B(a4)
	moveq #1,d6
	and.l d1,d6			; b1 = b & 1
	; dx = 4*(1-a)*b*b
	move.l d1,d0
	mulu d1,d0			; b*b
	move.l E_A(a4),d1
	subq.l #1,d1			; a-1 (0 or more)
	bsr fg_mul32lo
	lsl.l #2,d0
	neg.l d0
	move.l d0,E_DX(a4)
	; dy = 4*(b1+1)*a*a
	move.l E_A(a4),d0
	mulu d0,d0			; a*a
	move.l d0,d1
	lsl.l #2,d1
	tst.l d6
	beq .d1
	add.l d1,d1
.d1:
	move.l d1,E_DY(a4)
	; err = dx + dy + b1*a*a
	move.l E_DX(a4),d1
	add.l E_DY(a4),d1
	tst.l d6
	beq .e1
	add.l d0,d1
.e1:
	move.l d1,E_ERR(a4)
	; y0 += (b+1)/2, y1 = y0 - b1
	move.l E_B(a4),d1
	addq.l #1,d1
	asr.l #1,d1
	add.l d1,d3
	move.l d3,d5
	sub.l d6,d5
	; a = 8*a*a, b1 = 8*b*b
	lsl.l #3,d0
	move.l d0,E_A(a4)
	move.l E_B(a4),d0
	mulu d0,d0
	lsl.l #3,d0
	move.l d0,E_B1(a4)
	move.l d2,E_X0(a4)
	move.l d3,E_Y0(a4)
	move.l d4,E_X1(a4)
	move.l d5,E_Y1(a4)
.loop:
	move.l E_X0(a4),d2
	move.l E_X1(a4),d4
	move.l E_Y0(a4),d3
	bsr .row
	move.l E_Y1(a4),d3
	bsr .row
	move.l E_ERR(a4),d0
	add.l d0,d0			; e2
	cmp.l E_DY(a4),d0
	bgt .nx
	addq.l #1,E_Y0(a4)		; y step
	subq.l #1,E_Y1(a4)
	move.l E_A(a4),d1
	add.l d1,E_DY(a4)
	move.l E_DY(a4),d1
	add.l d1,E_ERR(a4)
.nx:
	cmp.l E_DX(a4),d0
	bge .xs
	move.l E_ERR(a4),d1
	add.l d1,d1
	cmp.l E_DY(a4),d1
	ble .ny
.xs:
	addq.l #1,E_X0(a4)		; x step
	subq.l #1,E_X1(a4)
	move.l E_B1(a4),d1
	add.l d1,E_DX(a4)
	move.l E_DX(a4),d1
	add.l d1,E_ERR(a4)
.ny:
	move.l E_X0(a4),d0
	cmp.l E_X1(a4),d0
	ble .loop
	; flat ellipses: finish the tips
.tip:
	move.l E_Y0(a4),d0
	sub.l E_Y1(a4),d0
	move.l d5,d1
	move.l E_B(a4),d1
	cmp.l d1,d0
	bge .done
	move.l E_X0(a4),d2
	subq.l #1,d2
	move.l E_X1(a4),d4
	addq.l #1,d4
	move.l E_Y0(a4),d3
	bsr .row
	addq.l #1,E_Y0(a4)
	move.l E_Y1(a4),d3
	bsr .row
	subq.l #1,E_Y1(a4)
	bra .tip
.done:
	unlk a4
	rts
.big:
	unlk a4				; more than 512 across: row by row instead
	bra fg_bigellipse
.fc:
	unlk a4
	bra fg_fc
; row D3: the points D2 and D4, or everything between them
.row:
	tst.l E_FILL(a4)
	bne fg_hline
	bsr fg_pset
	exg d2,d4
	bsr fg_pset
	exg d2,d4
	rts

fg_bigellipse:
	cmp.l d2,d4
	beq .vl				; no width: a line
	cmp.l d3,d5
	beq .hl				; no height
	movem.l d2-d7,-(sp)
	; the middle and the half sizes
	move.l d2,d1
	bsr fg_bf_ldi
	move.l d4,d1
	bsr fg_bf_argi
	move.b #X,FP_ADD
	bsr fg_bf_half
	lea D_ECX(a6),a3
	bsr fg_bf_st
	move.l 8(sp),d1
	bsr fg_bf_ldi
	move.l (sp),d1
	bsr fg_bf_argi
	move.b #X,FP_SUB
	bsr fg_bf_half
	lea D_EA(a6),a3
	bsr fg_bf_st
	move.l 4(sp),d1
	bsr fg_bf_ldi
	move.l 12(sp),d1
	bsr fg_bf_argi
	move.b #X,FP_ADD
	bsr fg_bf_half
	lea D_ECY(a6),a3
	bsr fg_bf_st
	move.l 12(sp),d1
	bsr fg_bf_ldi
	move.l 4(sp),d1
	bsr fg_bf_argi
	move.b #X,FP_SUB
	bsr fg_bf_half
	lea D_EB(a6),a3
	bsr fg_bf_st
	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
	move.l 4(sp),d3
	bpl .r0
	moveq #0,d3
.r0:
.rl:
	moveq #0,d0
	move.w D_GH(a6),d0
	cmp.l d0,d3
	bge .rd
	cmp.l 12(sp),d3
	bgt .rd
	move.l d3,d1
	lea D_ECY(a6),a1
	lea D_EB(a6),a2
	lea D_ECX(a6),a3
	lea D_EA(a6),a4
	bsr fg_bf_span			; -> D2, D4 (or N set: no span)
	bmi .rn
	move.l 20(sp),d7		; the color
	tst.l 16(sp)			; fill?
	bne .rf
	bsr fg_pset
	exg d2,d4
	bsr fg_pset
	bra .rn
.rf:
	bsr fg_hline
.rn:
	addq.l #1,d3
	bra .rl
.rd:
	tst.l 16(sp)
	bne .done
	; the outline needs the columns too (where it's steep, rows leave gaps)
	move.l (sp),d2
	bpl .c0
	moveq #0,d2
.c0:
.cl:
	moveq #0,d0
	move.w D_GW(a6),d0
	cmp.l d0,d2
	bge .done
	cmp.l 8(sp),d2
	bgt .done
	move.l d2,d1
	move.l d2,-(sp)
	lea D_ECX(a6),a1
	lea D_EA(a6),a2
	lea D_ECY(a6),a3
	lea D_EB(a6),a4
	bsr fg_bf_span			; -> D2, D4: the top and bottom
	bmi .cn
	move.l d2,d3
	move.l (sp),d2
	move.l 24(sp),d7
	bsr fg_pset
	move.l d4,d3
	bsr fg_pset
.cn:
	move.l (sp)+,d2
	addq.l #1,d2
	bra .cl
.done:
	movem.l (sp)+,d2-d7
	rts
.vl:
	move.l d2,d4
	bra fg_dline
.hl:
	bra fg_hline

; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
; and middle (A3) and half size (A4) the other way: the two ends of the span across it
; -> D2, D4 (clamped to -1..32767). N set if it doesn't reach that row. keeps D3, D5-D7
fg_bf_span:
	movem.l a1-a4,-(sp)		; middle, half; other middle, other half
	bsr fg_bf_ldi			; ((D1 - middle) / half) ^ 2
	move.l (sp),a0
	bsr fg_bf_arg
	move.b #X,FP_SUB
	move.l 4(sp),a0
	bsr fg_bf_arg
	move.b #X,FP_DIV
	lea FPACC,a0
	bsr fg_bf_arg
	move.b #X,FP_MUL
	lea D_ET(a6),a3
	bsr fg_bf_st
	move.b #X+1,FP_INIT		; 1 - that
	lea D_ET(a6),a0
	bsr fg_bf_arg
	move.b #X,FP_SUB
	move.b #X,FP_CLASS
	btst #1,FPCOND
	bne .none			; negative: the ellipse doesn't reach this far
	move.b #X+1,FP_FUNC		; sqrt * the other half: how far either side
	move.l 12(sp),a0
	bsr fg_bf_arg
	move.b #X,FP_MUL
	lea D_ET(a6),a3
	bsr fg_bf_st
	move.l 8(sp),a0			; other middle - that
	lea FPACC,a3
	bsr fg_fcopy
	lea D_ET(a6),a0
	bsr fg_bf_arg
	move.b #X,FP_SUB
	bsr fg_bf_int
	move.l d1,d2
	move.l 8(sp),a0			; other middle + that
	lea FPACC,a3
	bsr fg_fcopy
	lea D_ET(a6),a0
	bsr fg_bf_arg
	move.b #X,FP_ADD
	bsr fg_bf_int
	move.l d1,d4
	movem.l (sp)+,a1-a4
	moveq #0,d0
	rts
.none:
	movem.l (sp)+,a1-a4
	moveq #-1,d0
	rts

; D1 (32 bits, signed) -> FACC / FARG
fg_bf_ldi:
	move.l d1,-(sp)
	move.l d1,d0
	smi d0
	ext.w d0
	ext.l d0
	move.l (sp)+,d1
	bsr fg_wrfpint
	move.b #X,FP_ILOAD
	rts
fg_bf_argi:
	move.l d1,d0
	smi d0
	ext.w d0
	ext.l d0
	bsr fg_wrfpint
	move.b #XA,FP_ILOAD
	rts
; FARG = the float at A0
fg_bf_arg:
	move.l a3,-(sp)
	lea FPARG,a3
	bsr fg_fcopy
	move.l (sp)+,a3
	rts
; the float at A3 = FACC
fg_bf_st:
	move.l a0,-(sp)
	lea FPACC,a0
	bsr fg_fcopy
	move.l (sp)+,a0
	rts
; FACC = FACC / 2
fg_bf_half:
	move.b #XA+2,FP_INIT
	move.b #X,FP_DIV
	rts
; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
fg_bf_int:
	move.b #X+7,FP_FUNC
	move.b #X,FP_ISAVEC
	bsr fg_rdfpint
	tst.l d0
	bmi .neg
	bne .big
	cmp.l #32767,d1
	bhi .big
	rts
.neg:
	moveq #-1,d1
	rts
.big:
	move.l #32767,d1
	rts

; DRAWTEXT(x, y, text$ [, color]): text in BASIC's fg_font (see "fg_font" at the end), the top
; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
; letters' pixels are drawn; anything off the screen is left out
fg_gradcore:			; D6 = 1: an ellipse; D_GARG = x1 y1 x2 y2 start end degrees
	tst.b D_GDEEP(a6)
	beq .r				; modes 0-3: nothing to do
	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
	; fixed point, 4096 = 1
	move.l D_GARG+24(a6),d1		; the angle (whole degrees)
	bsr fg_bf_ldi
	move.b #XA+16,FP_INIT		; FARG = pi
	move.b #X,FP_MUL
	moveq #0,d0
	move.l #180,d1
	bsr fg_wrfpint
	move.b #XA,FP_ILOAD
	move.b #X,FP_DIV		; radians
	lea FPACC,a0
	lea D_VC+4(a6),a3
	bsr fg_fcopy
	move.b #X,FP_SIN
	bsr .fix
	neg.w d1
	move.w d1,D_GDX(a6)
	lea D_VC+4(a6),a0
	lea FPACC,a3
	bsr fg_fcopy
	move.b #X,FP_COS
	bsr .fix
	move.w d1,D_GDY(a6)
	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
	move.l D_GARG+16(a6),d4		; start
	move.l D_GARG+20(a6),d5		; end
	lea D_GC1(a6),a0
	lea D_GDR(a6),a2
	moveq #8,d3			; red, then green, then blue
.cl:
	move.l d4,d0
	lsr.l d3,d0
	and.w #15,d0
	mulu #17,d0
	move.b d0,(a0)+
	move.l d5,d1
	lsr.l d3,d1
	and.w #15,d1
	mulu #17,d1
	sub.w d0,d1
	move.w d1,(a2)+
	subq.w #4,d3
	bpl .cl
	lsr.w #8,d4
	and.b #$f0,d4
	move.b d4,(a0)			; the start color's bits 12-15 (shifted down 8)
	; the corners, in order
	movem.l D_GARG(a6),d2-d5
	bsr fg_gorder
	movem.l d2-d5,-(sp)		; x0 y0 x1 y1
	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
	lea -32(sp),sp
	move.w D_GDX(a6),d3
	ext.l d3
	move.l 32(sp),d1
	bsr .m64
	movem.l d0-d1,(sp)
	move.l 40(sp),d1
	bsr .m64
	movem.l d0-d1,8(sp)
	move.w D_GDY(a6),d3
	ext.l d3
	move.l 36(sp),d1
	bsr .m64
	movem.l d0-d1,16(sp)
	move.l 44(sp),d1
	bsr .m64
	movem.l d0-d1,24(sp)
	tst.w d6
	bne .ell
	; a rectangle: the smallest and largest of the corners' sums
	movem.l (sp),d0-d3
	bsr .min64
	movem.l d0-d1,D_GMIN(a6)
	movem.l (sp),d0-d3
	bsr .max64
	movem.l d0-d1,D_GRANGE(a6)	; (the max, for now)
	movem.l 16(sp),d0-d3
	bsr .min64
	movem.l D_GMIN(a6),d2-d3
	add.l d3,d1
	addx.l d2,d0
	movem.l d0-d1,D_GMIN(a6)
	movem.l 16(sp),d0-d3
	bsr .max64
	movem.l D_GRANGE(a6),d2-d3
	add.l d3,d1
	addx.l d2,d0			; the max
	bra .range
.ell:
	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
	movem.l 8(sp),d0-d1
	movem.l (sp),d2-d3
	sub.l d3,d1
	subx.l d2,d0
	asr.l #1,d0
	roxr.l #1,d1			; A
	bsr .sq
	lea FPACC,a0
	lea D_VC+4(a6),a3
	bsr fg_fcopy
	movem.l 24(sp),d0-d1
	movem.l 16(sp),d2-d3
	sub.l d3,d1
	subx.l d2,d0
	asr.l #1,d0
	roxr.l #1,d1			; B
	bsr .sq
	lea D_VC+4(a6),a0
	lea FPARG,a3
	bsr fg_fcopy
	move.b #X,FP_ADD
	move.b #X+1,FP_FUNC		; sqrt
	move.b #X+7,FP_FUNC		; rounded
	move.b #X,FP_ISAVEC
	bsr fg_rdfpint
	movem.l d0-d1,D_GRANGE(a6)	; e, for now
	movem.l (sp),d0-d1		; the middle: the sum of all four, halved
	movem.l 8(sp),d2-d3
	add.l d3,d1
	addx.l d2,d0
	movem.l 16(sp),d2-d3
	add.l d3,d1
	addx.l d2,d0
	movem.l 24(sp),d2-d3
	add.l d3,d1
	addx.l d2,d0
	asr.l #1,d0
	roxr.l #1,d1
	movem.l D_GRANGE(a6),d2-d3
	movem.l d0-d1,-(sp)
	sub.l d3,d1			; middle - e
	subx.l d2,d0
	movem.l d0-d1,D_GMIN(a6)
	movem.l (sp)+,d0-d1
	add.l d3,d1			; middle + e
	addx.l d2,d0
.range:
	; D0:D1 = the max: the range is max - min
	movem.l D_GMIN(a6),d2-d3
	sub.l d3,d1
	subx.l d2,d0
	movem.l d0-d1,D_GRANGE(a6)
	moveq #0,d2			; the shift that brings it under 65536
.sh:
	tst.l d0
	bne .s1
	cmp.l #$10000,d1
	bcs .sd
.s1:
	lsr.l #1,d0
	roxr.l #1,d1
	addq.w #1,d2
	bra .sh
.sd:
	lea 32(sp),sp
	move.w d2,D_GSHIFT(a6)
	move.w d1,D_GRNG16(a6)
	movem.l (sp)+,d2-d5
	st D_GRAD(a6)
	tst.w d6
	bne .c
	bsr fg_fillrect_core
	bra .done
.c:
	moveq #1,d6
	bsr fg_ellipse_core
.done:
	clr.b D_GRAD(a6)
.r:
	rts
.fc:
	bra fg_fc
; FACC * 4096, rounded -> D1
.fix:
	moveq #0,d0
	move.l #4096,d1
	bsr fg_wrfpint
	move.b #XA,FP_ILOAD
	move.b #X,FP_MUL
	move.b #X+7,FP_FUNC
	move.b #X,FP_ISAVEC
	bra fg_rdfpint
; D1 (32 bits, signed) * D3 (32 bits, signed) -> D0:D1 (64 bits)
.m64:
	movem.l d2-d3,-(sp)
	move.l d1,d0
	smi d0
	ext.w d0
	ext.l d0
	move.l d3,d2
	smi d2
	ext.w d2
	ext.l d2
	bsr fg_mul64
	movem.l (sp)+,d2-d3
	rts
; the smaller / larger of D0:D1 and D2:D3 (signed) -> D0:D1
.min64:
	bsr fg_cmp64
	cmp.b #4,d4
	bne .mr
	move.l d2,d0
	move.l d3,d1
.mr:
	rts
.max64:
	bsr fg_cmp64
	cmp.b #2,d4
	bne .mr
	move.l d2,d0
	move.l d3,d1
	rts
; D0:D1 (a 64 bit integer) squared, as a float in FACC
.sq:
	bsr fg_wrfpint
	move.b #X,FP_ILOAD
	lea FPACC,a0
	lea FPARG,a3
	bsr fg_fcopy
	move.b #X,FP_MUL
	rts

; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, bytes swapped). keeps
; everything else
fg_gradpix:
	movem.l d1-d6/a0-a1,-(sp)
	move.w d2,d1
	muls D_GDX(a6),d1
	move.w d3,d0
	muls D_GDY(a6),d0
	add.l d0,d1			; the value here (64 bits)
	smi d0
	ext.w d0
	ext.l d0
	movem.l D_GMIN(a6),d4-d5	; how far along from the start
	sub.l d5,d1
	subx.l d4,d0
	bpl .p
	moveq #0,d0
	moveq #0,d1
.p:
	movem.l D_GRANGE(a6),d4-d5	; no further than the end
	cmp.l d4,d0
	bhi .end
	bcs .q
	cmp.l d5,d1
	bls .q
.end:
	move.l d4,d0
	move.l d5,d1
.q:
	moveq #0,d5			; the fraction, 0-256
	move.w D_GRNG16(a6),d4
	beq .f
	move.w D_GSHIFT(a6),d6		; shift right: then it's under 65536
	cmp.w #32,d6
	bcs .s32
	sub.w #32,d6
	lsr.l d6,d0
	move.l d0,d1
	bra .sd
.s32:
	lsr.l d6,d1
	neg.w d6
	add.w #32,d6
	lsl.l d6,d0			; (by 32 when the shift is 0: nothing left)
	or.l d0,d1
.sd:
	and.l #$ffff,d1
	lsl.l #8,d1
	divu d4,d1
	move.w d1,d5
	cmp.w #256,d5
	bls .f
	move.w #256,d5
.f:
	; the dither for this pixel
	move.w d3,d4
	and.w #3,d4
	lsl.w #2,d4
	move.w d2,d6
	and.w #3,d6
	add.w d6,d4
	moveq #8,d6			; no dither: round to the nearest level
	tst.b D_NODITHER(a6)
	bne .nd
	move.b .bayer(pc,d4.w),d6
.nd:
	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
	moveq #0,d0			; the pixel
	lea D_GC1(a6),a0
	lea D_GDR(a6),a1
	moveq #2,d4
.ch:
	move.w (a1)+,d1
	muls d5,d1
	asr.l #8,d1
	moveq #0,d2
	move.b (a0)+,d2
	add.w d1,d2
	add.w d6,d2			; dither
	lsr.w #4,d2
	cmp.w #15,d2
	bls .cc
	moveq #15,d2
.cc:
	lsl.w #4,d0
	or.w d2,d0
	dbra d4,.ch
	moveq #0,d1
	move.b D_GC1+3(a6),d1		; the start color's bits 12-15
	lsl.w #8,d1
	or.w d1,d0
	ror.w #8,d0			; video memory is low byte first
	movem.l (sp)+,d1-d6/a0-a1
	rts
.bayer:
	dc.b 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

; ---------------------------------------------------------------- numbers

; the 10 byte float at A0 to A3. keeps all registers
fg_fcopy:
	move.l (a0),(a3)
	move.l 4(a0),4(a3)
	move.w 8(a0),8(a3)
	rts

; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
fg_wrfpint:
	movem.l d0-d2/a3,-(sp)
	lea FPINT,a3
	moveq #3,d2
.l:
	move.b d1,(a3)+
	lsr.l #8,d1
	dbra d2,.l
	moveq #3,d2
.h:
	move.b d0,(a3)+
	lsr.l #8,d0
	dbra d2,.h
	movem.l (sp)+,d0-d2/a3
	rts

; FPINT -> D0:D1
fg_rdfpint:
	move.l a3,-(sp)
	move.l d2,-(sp)
	lea FPINT+8,a3
	moveq #3,d2
.h:
	lsl.l #8,d0
	move.b -(a3),d0
	dbra d2,.h
	moveq #3,d2
.l:
	lsl.l #8,d1
	move.b -(a3),d1
	dbra d2,.l
	move.l (sp)+,d2
	move.l (sp)+,a3
	rts

; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
fg_cmp64:
	cmp.l d2,d0
	blt .lt
	bgt .gt
	cmp.l d3,d1
	bcs .lt
	bhi .gt
	moveq #1,d4
	rts
.lt:
	moveq #2,d4
	rts
.gt:
	moveq #4,d4
	rts

; D0 = D0 * D1, the low 32 bits. keeps D1-D7
fg_mul32lo:
	movem.l d1-d3,-(sp)
	move.l d0,d2
	mulu d1,d2			; alo*blo
	move.l d0,d3
	swap d3
	mulu d1,d3			; ahi*blo
	swap d1
	mulu d1,d0			; alo*bhi
	add.w d3,d0
	swap d0
	clr.w d0
	add.l d2,d0
	movem.l (sp)+,d1-d3
	rts

; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
fg_umul32:
	movem.l d2-d5,-(sp)
	move.l d0,d2
	swap d2				; ahi
	move.l d1,d3
	swap d3				; bhi
	move.w d0,d4
	mulu d1,d4			; P0 = alo*blo
	move.w d2,d5
	mulu d1,d5			; P1 = ahi*blo
	mulu d3,d0			; P2 = alo*bhi
	mulu d2,d3			; P3 = ahi*bhi
	moveq #0,d2
	add.l d5,d0			; mid = P1+P2
	addx.w d2,d2			; its carry
	swap d2				; carry << 16
	swap d0
	move.l d0,d5
	clr.w d5			; mid << 16 (low 32 bits)
	and.l #$ffff,d0
	add.l d2,d0			; mid >> 16
	add.l d5,d4			; lo
	moveq #0,d5
	addx.l d5,d3
	add.l d0,d3			; hi
	move.l d3,d0
	move.l d4,d1
	movem.l (sp)+,d2-d5
	rts

; D0:D1 = D0:D1 * D2:D3 (the low 64 bits)
fg_mul64:
	movem.l d2-d7,-(sp)
	move.l d0,d6			; ahi
	move.l d2,d7			; bhi
	move.l d1,d4			; alo
	move.l d3,d5			; blo
	move.l d4,d0
	move.l d5,d1
	bsr fg_umul32
	move.l d0,d2
	move.l d1,d3
	move.l d6,d0
	move.l d5,d1
	bsr fg_mul32lo
	add.l d0,d2
	move.l d4,d0
	move.l d7,d1
	bsr fg_mul32lo
	add.l d0,d2
	move.l d2,d0
	move.l d3,d1
	movem.l (sp)+,d2-d7
	rts

; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
; the sign of the dividend)
	even
fg_font:
	dc.b 3,$00,$00,$00,$00,$00,$00,$00,$00,$00	; space
	dc.b 2,$c0,$c0,$c0,$c0,$c0,$00,$c0,$00,$00	; !
	dc.b 5,$d8,$d8,$00,$00,$00,$00,$00,$00,$00	; "
	dc.b 6,$48,$fc,$48,$48,$fc,$48,$00,$00,$00	; #
	dc.b 6,$20,$78,$d0,$78,$2c,$78,$20,$00,$00	; $
	dc.b 6,$c4,$c8,$10,$20,$4c,$8c,$00,$00,$00	; %
	dc.b 7,$70,$d8,$70,$76,$dc,$cc,$76,$00,$00	; &
	dc.b 2,$c0,$c0,$00,$00,$00,$00,$00,$00,$00	; '
	dc.b 3,$20,$60,$c0,$c0,$c0,$60,$20,$00,$00	; (
	dc.b 3,$80,$c0,$60,$60,$60,$c0,$80,$00,$00	; )
	dc.b 5,$00,$a8,$70,$f8,$70,$a8,$00,$00,$00	; *
	dc.b 6,$00,$30,$30,$fc,$30,$30,$00,$00,$00	; +
	dc.b 2,$00,$00,$00,$00,$00,$c0,$c0,$40,$80	; ,
	dc.b 4,$00,$00,$00,$f0,$00,$00,$00,$00,$00	; -
	dc.b 2,$00,$00,$00,$00,$00,$c0,$c0,$00,$00	; .
	dc.b 5,$18,$10,$30,$20,$60,$40,$c0,$00,$00	; /
	dc.b 6,$78,$cc,$dc,$ec,$cc,$cc,$78,$00,$00	; 0
	dc.b 4,$30,$70,$f0,$30,$30,$30,$30,$00,$00	; 1
	dc.b 6,$78,$cc,$0c,$38,$60,$c0,$fc,$00,$00	; 2
	dc.b 6,$78,$cc,$0c,$38,$0c,$cc,$78,$00,$00	; 3
	dc.b 6,$18,$38,$78,$d8,$fc,$18,$18,$00,$00	; 4
	dc.b 6,$fc,$c0,$f8,$0c,$0c,$cc,$78,$00,$00	; 5
	dc.b 6,$38,$60,$c0,$f8,$cc,$cc,$78,$00,$00	; 6
	dc.b 6,$fc,$0c,$18,$30,$30,$60,$60,$00,$00	; 7
	dc.b 6,$78,$cc,$cc,$78,$cc,$cc,$78,$00,$00	; 8
	dc.b 6,$78,$cc,$cc,$7c,$0c,$18,$70,$00,$00	; 9
	dc.b 2,$00,$00,$c0,$c0,$00,$c0,$c0,$00,$00	; :
	dc.b 2,$00,$00,$c0,$c0,$00,$c0,$c0,$40,$80	; ;
	dc.b 5,$18,$30,$60,$c0,$60,$30,$18,$00,$00	; <
	dc.b 5,$00,$00,$f8,$00,$f8,$00,$00,$00,$00	; =
	dc.b 5,$c0,$60,$30,$18,$30,$60,$c0,$00,$00	; >
	dc.b 6,$78,$cc,$0c,$18,$30,$00,$30,$00,$00	; ?
	dc.b 7,$7c,$c6,$de,$da,$de,$c0,$7c,$00,$00	; @
	dc.b 6,$30,$78,$cc,$cc,$fc,$cc,$cc,$00,$00	; A
	dc.b 6,$f8,$cc,$cc,$f8,$cc,$cc,$f8,$00,$00	; B
	dc.b 6,$78,$cc,$c0,$c0,$c0,$cc,$78,$00,$00	; C
	dc.b 6,$f0,$d8,$cc,$cc,$cc,$d8,$f0,$00,$00	; D
	dc.b 5,$f8,$c0,$c0,$f0,$c0,$c0,$f8,$00,$00	; E
	dc.b 5,$f8,$c0,$c0,$f0,$c0,$c0,$c0,$00,$00	; F
	dc.b 6,$78,$cc,$c0,$dc,$cc,$cc,$7c,$00,$00	; G
	dc.b 6,$cc,$cc,$cc,$fc,$cc,$cc,$cc,$00,$00	; H
	dc.b 2,$c0,$c0,$c0,$c0,$c0,$c0,$c0,$00,$00	; I
	dc.b 5,$18,$18,$18,$18,$18,$d8,$70,$00,$00	; J
	dc.b 6,$cc,$d8,$f0,$e0,$f0,$d8,$cc,$00,$00	; K
	dc.b 5,$c0,$c0,$c0,$c0,$c0,$c0,$f8,$00,$00	; L
	dc.b 7,$c6,$ee,$fe,$d6,$c6,$c6,$c6,$00,$00	; M
	dc.b 7,$c6,$e6,$f6,$de,$ce,$c6,$c6,$00,$00	; N
	dc.b 6,$78,$cc,$cc,$cc,$cc,$cc,$78,$00,$00	; O
	dc.b 6,$f8,$cc,$cc,$f8,$c0,$c0,$c0,$00,$00	; P
	dc.b 6,$78,$cc,$cc,$cc,$dc,$d8,$6c,$00,$00	; Q
	dc.b 6,$f8,$cc,$cc,$f8,$f0,$d8,$cc,$00,$00	; R
	dc.b 6,$78,$cc,$c0,$78,$0c,$cc,$78,$00,$00	; S
	dc.b 6,$fc,$30,$30,$30,$30,$30,$30,$00,$00	; T
	dc.b 6,$cc,$cc,$cc,$cc,$cc,$cc,$78,$00,$00	; U
	dc.b 6,$cc,$cc,$cc,$cc,$cc,$78,$30,$00,$00	; V
	dc.b 7,$c6,$c6,$c6,$d6,$fe,$ee,$c6,$00,$00	; W
	dc.b 6,$cc,$cc,$78,$30,$78,$cc,$cc,$00,$00	; X
	dc.b 6,$cc,$cc,$cc,$78,$30,$30,$30,$00,$00	; Y
	dc.b 6,$fc,$0c,$18,$30,$60,$c0,$fc,$00,$00	; Z
	dc.b 3,$e0,$c0,$c0,$c0,$c0,$c0,$e0,$00,$00	; [
	dc.b 5,$c0,$40,$60,$20,$30,$10,$18,$00,$00	; \
	dc.b 3,$e0,$60,$60,$60,$60,$60,$e0,$00,$00	; ]
	dc.b 6,$30,$78,$cc,$00,$00,$00,$00,$00,$00	; ^
	dc.b 6,$00,$00,$00,$00,$00,$00,$00,$00,$fc	; _
	dc.b 3,$c0,$60,$00,$00,$00,$00,$00,$00,$00	; `
	dc.b 6,$00,$00,$78,$0c,$7c,$cc,$7c,$00,$00	; a
	dc.b 6,$c0,$c0,$f8,$cc,$cc,$cc,$f8,$00,$00	; b
	dc.b 5,$00,$00,$78,$c0,$c0,$c0,$78,$00,$00	; c
	dc.b 6,$0c,$0c,$7c,$cc,$cc,$cc,$7c,$00,$00	; d
	dc.b 6,$00,$00,$78,$cc,$fc,$c0,$78,$00,$00	; e
	dc.b 4,$30,$60,$f0,$60,$60,$60,$60,$00,$00	; f
	dc.b 6,$00,$00,$7c,$cc,$cc,$cc,$7c,$0c,$78	; g
	dc.b 6,$c0,$c0,$f8,$cc,$cc,$cc,$cc,$00,$00	; h
	dc.b 2,$c0,$00,$c0,$c0,$c0,$c0,$c0,$00,$00	; i
	dc.b 4,$30,$00,$30,$30,$30,$30,$30,$30,$e0	; j
	dc.b 6,$c0,$c0,$cc,$d8,$f0,$d8,$cc,$00,$00	; k
	dc.b 2,$c0,$c0,$c0,$c0,$c0,$c0,$c0,$00,$00	; l
	dc.b 8,$00,$00,$fe,$db,$db,$db,$db,$00,$00	; m
	dc.b 6,$00,$00,$f8,$cc,$cc,$cc,$cc,$00,$00	; n
	dc.b 6,$00,$00,$78,$cc,$cc,$cc,$78,$00,$00	; o
	dc.b 6,$00,$00,$f8,$cc,$cc,$cc,$f8,$c0,$c0	; p
	dc.b 6,$00,$00,$7c,$cc,$cc,$cc,$7c,$0c,$0c	; q
	dc.b 5,$00,$00,$d8,$e0,$c0,$c0,$c0,$00,$00	; r
	dc.b 6,$00,$00,$7c,$c0,$78,$0c,$f8,$00,$00	; s
	dc.b 4,$60,$60,$f0,$60,$60,$60,$30,$00,$00	; t
	dc.b 6,$00,$00,$cc,$cc,$cc,$cc,$7c,$00,$00	; u
	dc.b 6,$00,$00,$cc,$cc,$cc,$78,$30,$00,$00	; v
	dc.b 8,$00,$00,$c3,$db,$db,$db,$66,$00,$00	; w
	dc.b 6,$00,$00,$cc,$78,$30,$78,$cc,$00,$00	; x
	dc.b 6,$00,$00,$cc,$cc,$cc,$cc,$7c,$0c,$78	; y
	dc.b 6,$00,$00,$fc,$18,$30,$60,$fc,$00,$00	; z
	dc.b 4,$30,$60,$60,$c0,$60,$60,$30,$00,$00	; {
	dc.b 2,$c0,$c0,$c0,$c0,$c0,$c0,$c0,$c0,$c0	; |
	dc.b 4,$c0,$60,$60,$30,$60,$60,$c0,$00,$00	; }
	dc.b 6,$00,$00,$64,$98,$00,$00,$00,$00,$00	; ~
	dc.b 5,$f8,$88,$88,$88,$88,$88,$f8,$00,$00	; box
fg_fontend:
