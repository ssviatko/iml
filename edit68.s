; edit68.s - the IML screen editor for the 68000 (docs/editor.md). The 65816 one (edit816.a)
; is the same editor, routine for routine: the same keys, the same screen, the same results.
; Assembled at EDBASE (the next $100 boundary above the MLI; the Makefile works it out).
;
; Calling it:  lea table,a6 / jsr $1028 (the EDIT vector, set by the monitor at reset)
; or, to edit a file, jsr +4 (the ROM filer's E): the table's +9 is then a pointer to the
; file's name (counted), which is loaded (an empty text if it isn't there) and is the name
; ^O S offers; ^O X asks before changes that haven't been saved are lost
;   table +0  the buffer (3 bytes, little endian): all of it is used while the editor
;             runs (the gap buffer), so it mustn't overlap $DEB000-$DECFFF
;         +3  its size (3 bytes): the most it can hold, the final zero included
;         +6  (returned) the length of the text (3 bytes)
; The text is lines ending with a return ($0D), then a zero byte. Every register is kept.
;
; The buffer is a gap buffer while the editor runs: the text before the gap at the start,
; the text after it at the end (ending at size-1), the free room between. Edits move the
; gap to where they are, copying only the text between there and where it was; reading
; steps over it. When the editor ends the gap goes to the end of the text, which joins it
; up again, and a zero byte ends it.
;
; The screen: mode 9 (80 x 34), rows 0-32 the text, row 33 the status bar. What was on the
; screen (and the video mode, the colors and the cursor) comes back when the editor ends.
;
; RAM: $DEB000-$DECFFF (the I/O buffer, the saved screen, names, variables)

	ifnd EDBASE
EDBASE	equ	$fd8000
	endif

IO		equ	$dffc00
IO_KEYQ_SIZE	equ	IO+$00
IO_KEYQ_WAITING	equ	IO+$01
IO_KEYQ_DEQUEUE	equ	IO+$02
IO_MOUSEQ_INT	equ	IO+$07		; the mouse (docs/mouse.md)
IO_MOUSE_EVENT_X equ	IO+$08
IO_MOUSE_EVENT_Y equ	IO+$0a
IO_MOUSE_BUTTON	equ	IO+$0c
IO_MOUSE_STROBE	equ	IO+$0d
IO_MOUSEQ_CLEAR	equ	IO+$0f
IO_CON_COLOR	equ	IO+$11
IO_CON_CURSORH	equ	IO+$14
IO_CON_CURSORV	equ	IO+$15
IO_CON_CURSOR	equ	IO+$16
IO_VIDMODE	equ	IO+$20
IO_VIEWPAGE	equ	IO+$18		; the video page shown
IO_DRAWPAGE	equ	IO+$19		; the video page drawn on
VID		equ	$e00000
MLI		equ	$1010
; the screen: 80 x 34 (mode 9), or 160 x 68 if the editor was started in mode 10. e_cols
; and e_rows say which; the text has e_rows rows, the status bar is the row after them
SCRBYTES	equ	160*68*2	; the most it uses of video page 0 (saved, put back)
MPURPLE		equ	3		; the mouse cursor's color (the background of its cell)
CHUNK		equ	$8000		; READ and WRITE this much at a time

; RAM
E_IOBUF		equ	$deb000		; OPEN's I/O buffer (1024)
E_TABS		equ	$deb400		; the tab stops: a bit for each of columns 0-255 (32)
E_SCR		equ	$df0000		; the screen as it was (SCRBYTES: 21760)
E_FNAME		equ	$deca00		; the file name (counted)
E_FIND		equ	$deca48		; the text to find (counted)
E_INP		equ	$deca90		; a prompt's input (counted)
E_SBUF		equ	$decae0		; the status bar being built (up to 160)
E_MBUF		equ	$decb40		; a message being built (48)
E_PARM		equ	$decb80		; an MLI parameter table (32)
E_FMODE		equ	$decbd0		; 1: editing a file (started at +4)
E_ROWS		equ	$decd00		; (l x e_rows+1) where each row started in the text (render)
EV		equ	$decc00		; the variables (A5)

; variables (from A5). Positions in the text are offsets from the buffer's start
e_size		equ	0		; (l) the buffer's size
e_len		equ	4		; (l) the text's length
e_cur		equ	8		; (l) the cursor
e_top		equ	12		; (l) the start of the line at the top of the screen
e_topln		equ	16		; (l) its line number (0 = the first)
e_lcol		equ	20		; (l) the column at the left of the screen
e_goal		equ	24		; (l) the column up and down try to keep
e_bks		equ	28		; (l) the block: its start,
e_bke		equ	32		; (l) and its end (shown if e_blk and e_bks < e_bke)
e_row		equ	36		; (l) the cursor's row on the screen (visible)
e_col		equ	40		; (l) its column in the line (visible)
e_tbl		equ	44		; (l) the caller's table
e_msg		equ	48		; (l) a message for the status bar (0 = none)
e_sp		equ	52		; (l) the stack at the start (k_exit)
e_ref		equ	56		; (l) a file's ref_num (0 = none open)
e_n		equ	60		; (l) READ/WRITE: the bytes to move,
e_got		equ	64		; (l) and those moved so far
e_wpos		equ	68		; (l) WRITE: where from
e_blk		equ	72		; the block is shown
e_showcr	equ	73		; returns are shown
e_ins		equ	74		; insert (else overwrite)
e_vert		equ	75		; the last command moved up or down (keeps e_goal)
e_pfx		equ	76		; ^O or ^Q waiting for its letter ('O', 'Q'), else 0
e_norm		equ	77		; the text color,
e_inv		equ	78		; and inverted
e_mode		equ	79		; the screen as it was: the video mode,
e_color		equ	80		; the color,
e_ch		equ	81		; the cursor
e_cv		equ	82
e_cflag		equ	83
e_gs		equ	84		; (l) the gap: where it is in the text,
e_gl		equ	88		; (l) its length (size - 1 - len),
e_gsa		equ	92		; (l) its address,
e_gea		equ	96		; (l) and the address of the text after it
e_mx		equ	100		; (w) the mouse: its column (-1: not seen yet),
e_my		equ	102		; (w) its row
e_maddr		equ	104		; (l) the color byte of the cell the mouse cursor is on,
e_manc		equ	108		; (l) a drag: where it started in the text
e_mcol		equ	112		; the cell's color before the mouse cursor,
e_mhc		equ	113		; and with it
e_mon		equ	114		; the mouse cursor is drawn
e_drag		equ	115		; the left button is held: a drag marks the block
e_mint		equ	116		; IO_MOUSEQ_INT as it was
e_sup		equ	117		; started in supervisor mode (e_sr is kept)
e_sr		equ	118		; (w) SR as it was
e_mod		equ	120		; the text has changed since it was loaded or saved
e_part		equ	121		; a drag changed only the block: redraw e_plo-e_phi's rows
e_rtop		equ	124		; (l) e_top when E_ROWS was made (-1: the screen is stale)
e_rlcol		equ	128		; (l) e_lcol then
e_plo		equ	132		; (l) a drag: the text that may have changed color, from
e_phi		equ	136		; (l) here to here
e_vpage		equ	140		; the video page shown, as it was (the editor uses page 0)
e_dpage		equ	141		; the video page drawn on, as it was
e_cols		equ	144		; (l) the screen's columns (80 or 160)
e_rows		equ	148		; (l) the text's rows (33 or 67; the status bar below them)
; what has changed since the screen was drawn (update draws only that)
e_dlo		equ	152		; (l) the first position in the text that changed (-1: none)
e_rlen		equ	156		; (l) e_len when it was drawn
e_obks		equ	160		; (l) the block then (moved with the text, as e_bks and
e_obke		equ	164		; (l) e_bke are)
e_oblk		equ	168		; e_blk then
e_ocr		equ	169		; e_showcr then
e_dall		equ	170		; the change may go past the cursor's line (a return, a
					; block, a file): the rows from e_dlo's down are drawn again
e_lnew		equ	171		; loadfile: a file that isn't there is a new one
e_rmod		equ	172		; readopen: e_mod as it was
e_lcur		equ	176		; (l) loadfile: the cursor as it was,
e_llen		equ	180		; (l) and the text's length

; ---------------------------------------------------------------- macros

; RD24 off,An,Dn: Dn.l = the little endian 3 byte number at off(An)
	macro RD24
	moveq #0,\3
	move.b \1+2(\2),\3
	swap \3
	move.b \1+1(\2),\3
	lsl.w #8,\3
	move.b \1(\2),\3
	endm

; WR24 off,An,Dn: the low 3 bytes of Dn to off(An), little endian (Dn kept)
	macro WR24
	move.b \3,\1(\2)
	ror.l #8,\3
	move.b \3,\1+1(\2)
	ror.l #8,\3
	move.b \3,\1+2(\2)
	swap \3
	endm

; PHYS Dn,An: An = the address of the text's byte Dn (past the gap if it's after it)
	macro PHYS
	lea (a4,\1.l),\2
	cmp.l e_gs(a5),\1
	bcs .h\@
	adda.l e_gl(a5),\2
.h\@:
	endm

; NEXT An: An on to the next byte of the text (over the gap)
	macro NEXT
	addq.l #1,\1
	cmpa.l e_gsa(a5),\1
	bne .n\@
	move.l e_gea(a5),\1
.n\@:
	endm

; PREV An: An back to the byte before (over the gap)
	macro PREV
	cmpa.l e_gea(a5),\1
	bne .p\@
	move.l e_gsa(a5),\1
.p\@:
	subq.l #1,\1
	endm

; MSG text: show text in the status bar (after this key)
	macro MSG
	lea .m\@(pc),a0
	move.l a0,e_msg(a5)
	bra .e\@
.m\@:	dc.b \1,0
	even
.e\@:
	endm

; ---------------------------------------------------------------- the header

	org EDBASE

	bra.w editor			; +0 the editor
	bra.w editfile			; +4 the editor, on a file
	dc.b "IMLEDITR"			; +8
	dc.l EDBASE			; +16 where this was assembled for
	dc.w $0100			; +20 version

; ---------------------------------------------------------------- start and end

editfile:
	move.b #1,E_FMODE
	bra edstart
editor:
	clr.b E_FMODE
edstart:
	movem.l d0-d7/a0-a6,-(sp)
	lea EV,a5
	move.l sp,e_sp(a5)
	move.l a6,e_tbl(a5)
	RD24 0,a6,d0
	move.l d0,a4			; A4: the buffer
	RD24 3,a6,d0
	tst.l d0
	bne .go
	WR24 6,a6,d0			; no room at all: a length of 0
	bra edret
.go:
	move.l d0,e_size(a5)
	subq.l #1,d0			; the longest text
	moveq #0,d1
.z:
	cmp.l d0,d1
	bcc .cut
	tst.b (a4,d1.l)
	beq .len
	addq.l #1,d1
	bra .z
.cut:
	clr.b (a4,d1.l)			; (no zero: it ends where the buffer does)
.len:
	move.l d1,e_len(a5)
	move.l d1,e_gs(a5)		; the gap: after the text
	move.l e_size(a5),d0
	subq.l #1,d0
	sub.l d1,d0
	move.l d0,e_gl(a5)
	bsr setga
	moveq #0,d0
	move.l d0,e_cur(a5)
	move.l d0,e_top(a5)
	move.l d0,e_topln(a5)
	move.l d0,e_lcol(a5)
	move.l d0,e_goal(a5)
	move.l d0,e_bks(a5)
	move.l d0,e_bke(a5)
	move.l d0,e_msg(a5)
	move.l d0,e_ref(a5)
	clr.b e_blk(a5)
	move.b #1,e_showcr(a5)
	move.b #1,e_ins(a5)
	clr.b e_pfx(a5)
	lea E_TABS,a0			; a tab stop every 8 columns (1, 9, 17 ...)
	moveq #31,d0
.tb:
	move.b #1,(a0)+
	dbra d0,.tb
	clr.b E_FNAME
	clr.b E_FIND
	; keep the screen
	move.b IO_VIDMODE,e_mode(a5)
	move.b IO_CON_COLOR,e_color(a5)
	move.b IO_CON_CURSORH,e_ch(a5)
	move.b IO_CON_CURSORV,e_cv(a5)
	move.b IO_CON_CURSOR,e_cflag(a5)
	move.b IO_VIEWPAGE,e_vpage(a5)	; (page 0 while the editor runs)
	move.b IO_DRAWPAGE,e_dpage(a5)
	clr.b IO_VIEWPAGE
	clr.b IO_DRAWPAGE
	lea VID,a0
	lea E_SCR,a1
	move.w #SCRBYTES-1,d0
.sv:
	move.b (a0)+,(a1)+
	dbra d0,.sv
	move.b IO_CON_COLOR,d0		; the text in the console's color (white on black
	move.b d0,d1			; if it has the same color for both)
	lsr.b #4,d1
	move.b d0,d2
	and.b #$0f,d2
	cmp.b d1,d2
	bne .c
	moveq #$0f,d0
.c:
	move.b d0,e_norm(a5)
	ror.b #4,d0
	move.b d0,e_inv(a5)
	moveq #80,d0			; mode 10 stays (160 x 68); anything else is 9 (80 x 34)
	moveq #33,d1
	cmp.b #10,IO_VIDMODE
	bne .m9
	move.l #160,d0
	moveq #67,d1
.m9:
	move.l d0,e_cols(a5)
	move.l d1,e_rows(a5)
	cmp.b #10,IO_VIDMODE
	beq .m10
	move.b #9,IO_VIDMODE
.m10:
	move.b #$80,IO_CON_CURSOR
	; the mouse: polled. In supervisor mode, interrupts are masked and IO_MOUSEQ_INT is
	; $80 (so fconsole hides X's pointer over the window: the cursor is a purple cell)
	move.w #-1,e_mx(a5)
	clr.b e_mon(a5)
	clr.b e_drag(a5)
	move.b IO_MOUSEQ_INT,e_mint(a5)
	clr.b e_sup(a5)
	clr.b IO_MOUSEQ_INT
	move.w sr,d0
	btst #13,d0
	beq .us
	move.w d0,e_sr(a5)
	st e_sup(a5)
	ori.w #$0700,sr
	move.b #$80,IO_MOUSEQ_INT
.us:
	move.b d0,IO_MOUSEQ_CLEAR
	clr.b e_mod(a5)
	clr.b e_part(a5)
	moveq #-1,d0
	move.l d0,e_rtop(a5)
	tst.b E_FMODE			; a file to edit: loaded (its name at +9)
	beq .main
	move.l e_tbl(a5),a0
	RD24 9,a0,d0
	move.l d0,a0
	lea E_INP,a1
	bsr copyname
	bsr loadnew

; the main loop: show what changed (unless more keys are waiting), then do a key. After
; a drag only the rows whose colors changed are drawn again (prender)
.main:
	bsr visible
	tst.b IO_KEYQ_SIZE
	bne .sk
	tst.b e_part(a5)
	beq .fr
	cmp.l #-1,e_dlo(a5)		; (and the text hasn't changed)
	bne .fr
	bsr prender
	bra .k
.fr:
	bsr update
	bra .k
.sk:
	cmp.l #-1,e_dlo(a5)		; (not drawn: by the time it is, the cursor may be on
	beq .k				; another line)
	move.b #1,e_dall(a5)
.k:
	clr.b e_part(a5)
	bsr getev
	clr.l e_msg(a5)
	clr.b e_vert(a5)
	bsr command
	tst.b e_vert(a5)
	bne .main
	move.l e_cur(a5),d0		; anything but up and down: the column to keep
	move.l d0,d2
	bsr linestart
	move.l d0,d1
	move.l d2,d0
	bsr vcol
	move.l d0,e_goal(a5)
	bra .main

; ^O X: the end. Editing a file, with changes that haven't been saved: asks first
k_exit:
	tst.b E_FMODE
	beq exit
	tst.b e_mod(a5)
	beq exit
	lea .q(pc),a0
	bsr ask
	cmp.b #'N',d0
	beq exit
	cmp.b #'Y',d0
	bne .r				; (anything else: go on editing)
	lea E_FNAME,a0
	lea E_INP,a1
	bsr copyname
	moveq #0,d0
	move.l e_len(a5),d1
	bsr savefile
	tst.b e_mod(a5)
	beq exit			; (saved)
.r:
	rts
.q:
	dc.b "Save the changes (Y/N, Esc goes on editing)? ",0
	even

; the end. The screen as it was, the length in the table
exit:
	move.l e_sp(a5),sp
	lea E_SCR,a0
	lea VID,a1
	move.w #SCRBYTES-1,d0
.l:
	move.b (a0)+,(a1)+
	dbra d0,.l
	move.b e_mode(a5),IO_VIDMODE
	move.b e_color(a5),IO_CON_COLOR
	move.b e_ch(a5),IO_CON_CURSORH
	move.b e_cv(a5),IO_CON_CURSORV
	move.b e_cflag(a5),IO_CON_CURSOR
	move.b e_vpage(a5),IO_VIEWPAGE
	move.b e_dpage(a5),IO_DRAWPAGE
	move.l e_len(a5),d0		; the text joined up again, and a zero after it
	bsr gapto
	clr.b (a4,d0.l)
	move.l e_tbl(a5),a6
	WR24 6,a6,d0
	move.b d0,IO_MOUSEQ_CLEAR	; the mouse as it was
	move.b e_mint(a5),IO_MOUSEQ_INT
	tst.b e_sup(a5)
	beq edret
	move.w e_sr(a5),sr
edret:
	movem.l (sp)+,d0-d7/a0-a6
	rts

; wait for a key -> D0.L. Meanwhile the mouse cursor follows the mouse (its other events
; are dropped)
getkey:
	tst.b IO_KEYQ_SIZE
	bne .k
	tst.b IO_MOUSE_STROBE
	beq getkey
	movem.l d1-d4,-(sp)
	bsr mtake
	movem.l (sp)+,d1-d4
	bra getkey
.k:
	moveq #0,d0
	move.b IO_KEYQ_WAITING,d0
	move.b d0,IO_KEYQ_DEQUEUE
	rts

; (the main loop) wait for a key or the mouse -> D0.L: the key, or 0 when the mouse has
; moved the cursor or the block. The wheel (buttons 4 and 5) is the up and down arrows.
; A left click anywhere drops the block; in the text it puts the cursor there, and a drag
; from there marks the block from where it started to where the mouse is
getev:
	tst.b IO_KEYQ_SIZE
	bne getkey
	tst.b IO_MOUSE_STROBE
	beq getev
	bsr mtake
	cmp.b #1,d4
	beq .press
	cmp.b #3,d4
	bne getev
	tst.b e_drag(a5)		; a move: with the left button held?
	beq getev
	move.l e_cur(a5),e_plo(a5)	; (where the cursor was)
.dm:
	bsr mpos
	move.l d0,e_cur(a5)
	cmp.b #3,IO_MOUSE_STROBE	; more moves waiting: only the last counts (a slow
	bne .dd				; CPU doesn't fall behind the mouse)
	bsr mtake
	bra .dm
.dd:
	move.l e_plo(a5),d1		; the colors change between the old and the new
	cmp.l d1,d0			; cursor: those rows are drawn again
	bcc .dl
	exg d0,d1
.dl:
	move.l d1,e_plo(a5)
	move.l d0,e_phi(a5)
	st e_part(a5)
	move.l e_cur(a5),d0
	move.l e_manc(a5),d1
	cmp.l d1,d0
	bcc .o
	exg d0,d1
.o:
	move.l d1,e_bks(a5)
	move.l d0,e_bke(a5)
	cmp.l d1,d0
	sne d0
	and.b #1,d0
	move.b d0,e_blk(a5)
	moveq #0,d0
	rts
.press:
	moveq #9,d0
	cmp.b #4,d3			; the wheel
	beq .r
	moveq #10,d0
	cmp.b #5,d3
	beq .r
	cmp.b #1,d3
	bne getev
	clr.b e_blk(a5)			; a click: no block
	moveq #0,d0
	cmp.w e_rows+2(a5),d2
	bcc .r				; (on the status bar)
	bsr mpos
	move.l d0,e_cur(a5)
	move.l d0,e_manc(a5)
	move.b #1,e_drag(a5)
	moveq #0,d0
.r:
	rts

; take the mouse's event off the queue -> D1 = its column, D2 its row (both kept on the
; screen), D3 the button, D4 the event (1 press, 2 release, 3 move). The mouse cursor
; moves; a release of the left button ends a drag. Keeps all but D0-D4
mtake:
	moveq #0,d1
	move.b IO_MOUSE_EVENT_X,d1	; (modes 9 and 10: under 256)
	moveq #0,d2
	move.b IO_MOUSE_EVENT_Y,d2
	moveq #0,d3
	move.b IO_MOUSE_BUTTON,d3
	moveq #0,d4
	move.b IO_MOUSE_STROBE,d4
	move.b d4,IO_MOUSE_STROBE	; the next one
	cmp.b #2,d4
	bne .p
	cmp.b #1,d3
	bne .p
	clr.b e_drag(a5)
.p:
	cmp.w e_cols+2(a5),d1
	bcs .x
	move.w e_cols+2(a5),d1
	subq.w #1,d1
.x:
	cmp.w e_rows+2(a5),d2
	bls .y
	move.w e_rows+2(a5),d2
.y:
	cmp.w e_mx(a5),d1
	bne .mv
	cmp.w e_my(a5),d2
	beq .r
.mv:
	bsr mhide
	move.w d1,e_mx(a5)
	move.w d2,e_my(a5)
	bsr mshow
.r:
	rts

; the mouse cursor off: its cell's color back (unless it has been drawn over). Keeps all
mhide:
	tst.b e_mon(a5)
	beq .r
	clr.b e_mon(a5)
	movem.l d0/a0,-(sp)
	move.l e_maddr(a5),a0
	move.b e_mhc(a5),d0
	cmp.b (a0),d0
	bne .x
	move.b e_mcol(a5),(a0)
.x:
	movem.l (sp)+,d0/a0
.r:
	rts

; the mouse cursor on (once the mouse has been seen): its cell's background purple (the
; text on it white if it was purple). Keeps all
mshow:
	tst.w e_mx(a5)
	bmi .r
	movem.l d0-d1/a0,-(sp)
	move.w e_my(a5),d0
	mulu e_cols+2(a5),d0
	add.l d0,d0
	move.w e_mx(a5),d1
	add.w d1,d1
	add.w d1,d0
	lea VID+1,a0
	adda.l d0,a0
	move.l a0,e_maddr(a5)
	move.b (a0),d0
	move.b d0,e_mcol(a5)
	and.b #$0f,d0
	cmp.b #MPURPLE,d0
	bne .f
	moveq #$0f,d0
.f:
	or.b #MPURPLE<<4,d0
	move.b d0,(a0)
	move.b d0,e_mhc(a5)
	st e_mon(a5)
	movem.l (sp)+,d0-d1/a0
.r:
	rts

; the text's position at screen row D2, column D1: on the end of the line if it's
; shorter, on the last line if the text ends above (a row below the text's rows is the
; last). -> D0. Keeps all but D0, A0
mpos:
	movem.l d1-d4,-(sp)
	move.l d1,d3
	cmp.w e_rows+2(a5),d2
	bcs .a
	move.w e_rows+2(a5),d2
	subq.w #1,d2
.a:
	move.l e_top(a5),d0
.l:
	move.l d0,d4			; the line's start
	bsr lineend
	tst.w d2
	beq .c
	cmp.l e_len(a5),d0
	bcc .c				; the last line
	addq.l #1,d0
	subq.w #1,d2
	bra .l
.c:
	move.l d4,d0
	move.l d3,d1
	add.l e_lcol(a5),d1
	bsr vpos
	movem.l (sp)+,d1-d4
	rts

; ---------------------------------------------------------------- the keys

; do the key in D0
command:
	lea keytab(pc),a0
.l:
	move.w (a0)+,d1
	bmi .ch
	cmp.b d1,d0
	beq .f
	addq.l #2,a0
	bra .l
.f:
	move.w (a0),d1
	lea keytab(pc),a0
	jmp (a0,d1.w)
.ch:
	cmp.b #$20,d0			; other control keys do nothing
	bcc typechar
	rts

keytab:
	dc.w $09,k_up-keytab		; up arrow (^I)
	dc.w $05,k_up-keytab		; ^E
	dc.w $0a,k_down-keytab		; down arrow (^J)
	dc.w $18,k_down-keytab		; ^X
	dc.w $08,k_left-keytab		; left arrow (^H)
	dc.w $13,k_left-keytab		; ^S
	dc.w $0b,k_right-keytab		; right arrow (^K)
	dc.w $04,k_right-keytab		; ^D
	dc.w $01,k_wleft-keytab		; ^A
	dc.w $06,k_wright-keytab	; ^F
	dc.w $12,k_pgup-keytab		; ^R
	dc.w $03,k_pgdn-keytab		; ^C
	dc.w $17,k_scrup-keytab		; ^W
	dc.w $1a,k_scrdn-keytab		; ^Z
	dc.w $07,k_delc-keytab		; ^G
	dc.w $7f,k_bs-keytab		; Delete
	dc.w $14,k_delw-keytab		; ^T
	dc.w $19,k_dell-keytab		; ^Y
	dc.w $16,k_ins-keytab		; ^V
	dc.w $0e,k_split-keytab		; ^N
	dc.w $0d,k_enter-keytab		; Return
	dc.w $0c,k_again-keytab		; ^L
	dc.w $11,k_quick-keytab		; ^Q
	dc.w $0f,k_block-keytab		; ^O
	dc.w $15,k_tab-keytab		; the Tab key (^U)
	dc.w -1
qtab:
	dc.w 'S',k_home-keytab
	dc.w 'D',k_end-keytab
	dc.w 'R',k_top-keytab
	dc.w 'C',k_bot-keytab
	dc.w 'Y',k_dele-keytab
	dc.w 'F',k_find-keytab
	dc.w -1
otab:
	dc.w 'B',k_bb-keytab
	dc.w 'K',k_bk-keytab
	dc.w 'H',k_bh-keytab
	dc.w 'C',k_bc-keytab
	dc.w 'V',k_bv-keytab
	dc.w 'Y',k_by-keytab
	dc.w 'R',k_read-keytab
	dc.w 'L',k_load-keytab
	dc.w 'S',k_save-keytab
	dc.w 'W',k_write-keytab
	dc.w 'D',k_crs-keytab
	dc.w 'I',k_tset-keytab
	dc.w 'N',k_tclr-keytab
	dc.w 'X',k_exit-keytab
	dc.w -1

; ^Q, ^O: the menu in the status bar, then the letter (or its control key)
k_quick:
	move.b #'Q',e_pfx(a5)
	lea qtab(pc),a1
	bra prefix
k_block:
	move.b #'O',e_pfx(a5)
	lea otab(pc),a1
prefix:
	tst.b IO_KEYQ_SIZE
	bne .k
	bsr render
.k:
	bsr getkey
	clr.b e_pfx(a5)
	cmp.b #$20,d0
	bcc .u
	add.b #$40,d0
.u:
	cmp.b #'a',d0
	bcs .l
	cmp.b #'z'+1,d0
	bcc .l
	sub.b #$20,d0
.l:
	move.w (a1)+,d1
	bmi .r
	cmp.b d1,d0
	beq .f
	addq.l #2,a1
	bra .l
.f:
	move.w (a1),d1
	lea keytab(pc),a0
	jmp (a0,d1.w)
.r:
	rts

; ---------------------------------------------------------------- moving

k_up:
	st e_vert(a5)
	move.l e_cur(a5),d0
	bsr linestart
	tst.l d0
	beq .r				; the first line
	subq.l #1,d0
	bsr linestart			; the line above
	move.l e_goal(a5),d1
	bsr vpos
	move.l d0,e_cur(a5)
.r:
	rts

k_down:
	st e_vert(a5)
	move.l e_cur(a5),d0
	bsr lineend
	cmp.l e_len(a5),d0
	bcc .r				; the last line
	addq.l #1,d0			; the next line
	move.l e_goal(a5),d1
	bsr vpos
	move.l d0,e_cur(a5)
.r:
	rts

k_left:
	tst.l e_cur(a5)
	beq .r
	subq.l #1,e_cur(a5)
.r:
	rts

k_right:
	move.l e_cur(a5),d0
	cmp.l e_len(a5),d0
	bcc .r
	addq.l #1,e_cur(a5)
.r:
	rts

; ^F: the start of the next word (words end at spaces and returns)
k_wright:
	move.l e_cur(a5),d1
	move.l e_len(a5),d3
	PHYS d1,a1
.a:
	cmp.l d3,d1
	bcc .s
	move.b (a1),d2
	cmp.b #' ',d2
	beq .b
	cmp.b #13,d2
	beq .b
	addq.l #1,d1
	NEXT a1
	bra .a
.b:
	cmp.l d3,d1
	bcc .s
	move.b (a1),d2
	cmp.b #' ',d2
	beq .n
	cmp.b #13,d2
	bne .s
.n:
	addq.l #1,d1
	NEXT a1
	bra .b
.s:
	move.l d1,e_cur(a5)
	rts

; ^A: the start of this word, or of the one before
k_wleft:
	move.l e_cur(a5),d1
	PHYS d1,a1			; (A1: the byte at D1, A0: the one before)
.a:
	tst.l d1
	beq .s
	move.l a1,a0
	PREV a0
	move.b (a0),d2
	cmp.b #' ',d2
	beq .n
	cmp.b #13,d2
	bne .b
.n:
	subq.l #1,d1
	move.l a0,a1
	bra .a
.b:
	tst.l d1
	beq .s
	move.l a1,a0
	PREV a0
	move.b (a0),d2
	cmp.b #' ',d2
	beq .s
	cmp.b #13,d2
	beq .s
	subq.l #1,d1
	move.l a0,a1
	bra .b
.s:
	move.l d1,e_cur(a5)
	rts

; ^R: a screen up (the text and the cursor move together)
k_pgup:
	move.l e_rows(a5),d7
	subq.w #2,d7
.l:
	move.l e_top(a5),d0
	beq .c
	subq.l #1,d0
	bsr linestart
	move.l d0,e_top(a5)
	subq.l #1,e_topln(a5)
.c:
	bsr k_up
	dbra d7,.l
	rts

; ^C: a screen down
k_pgdn:
	st e_vert(a5)
	move.l e_rows(a5),d7
	subq.w #2,d7
.l:
	move.l e_cur(a5),d0
	bsr lineend
	cmp.l e_len(a5),d0
	bcc .r				; on the last line
	bsr k_down
	move.l e_top(a5),d0
	bsr lineend
	addq.l #1,d0
	move.l d0,e_top(a5)
	addq.l #1,e_topln(a5)
	dbra d7,.l
.r:
	rts

; ^W: the text down a line (the cursor stays on the screen)
k_scrup:
	st e_vert(a5)
	move.l e_top(a5),d0
	beq .r
	subq.l #1,d0
	bsr linestart
	move.l d0,e_top(a5)
	subq.l #1,e_topln(a5)
	move.l e_row(a5),d0
	addq.l #1,d0
	cmp.l e_rows(a5),d0
	bcs .r
	bra k_up			; it was on the bottom row
.r:
	rts

; ^Z: the text up a line
k_scrdn:
	st e_vert(a5)
	move.l e_top(a5),d0
	bsr lineend
	cmp.l e_len(a5),d0
	bcc .r				; the top line is the last
	addq.l #1,d0
	move.l d0,e_top(a5)
	addq.l #1,e_topln(a5)
	tst.l e_row(a5)
	bne .r
	bra k_down			; it was on the top row
.r:
	rts

; ^Q S, ^Q D, ^Q R, ^Q C: the start or end of the line, of the text
k_home:
	move.l e_cur(a5),d0
	bsr linestart
	move.l d0,e_cur(a5)
	rts
k_end:
	move.l e_cur(a5),d0
	bsr lineend
	move.l d0,e_cur(a5)
	rts
k_top:
	clr.l e_cur(a5)
	rts
k_bot:
	move.l e_len(a5),e_cur(a5)
	rts

; ---------------------------------------------------------------- typing and deleting

; a character: inserted, or (overwrite) in place of the one at the cursor (not a return)
typechar:
	move.l e_cur(a5),d1
	tst.b e_ins(a5)
	bne .i
	cmp.l e_len(a5),d1
	bcc .i
	PHYS d1,a0
	cmp.b #13,(a0)
	beq .i
	move.b d0,(a0)
	move.b #1,e_mod(a5)
	move.l d1,d0
	bsr dmark
	addq.l #1,e_cur(a5)
	rts
.i:
tcins:
	move.l d0,d2
	moveq #1,d1
	bsr room
	bcs .r
	move.l e_cur(a5),d0
	bsr gap
	move.b d2,(a4,d0.l)
	cmp.b #13,d2
	bne .nr
	move.b #1,e_dall(a5)
.nr:
	addq.l #1,e_cur(a5)
.r:
	rts

; Return: a new line
k_enter:
	moveq #13,d0
	bra tcins

; ^N: a new line after the cursor
k_split:
	moveq #1,d1
	bsr room
	bcs .r
	move.l e_cur(a5),d0
	bsr gap
	move.b #13,(a4,d0.l)
	move.b #1,e_dall(a5)
.r:
	rts

; ^G: the character at the cursor goes
k_delc:
	move.l e_cur(a5),d0
	cmp.l e_len(a5),d0
	bcc .r
	moveq #1,d1
	bra cut
.r:
	rts

; Delete: the character before the cursor goes
k_bs:
	move.l e_cur(a5),d0
	beq .r
	subq.l #1,d0
	move.l d0,e_cur(a5)
	moveq #1,d1
	bra cut
.r:
	rts

; ^T: the word at the cursor goes, and the spaces after it (at a return: the return)
k_delw:
	move.l e_cur(a5),d0
	move.l d0,d1
	move.l e_len(a5),d3
	cmp.l d3,d1
	bcc .r
	PHYS d1,a1
	move.b (a1),d2
	cmp.b #13,d2
	bne .w
	addq.l #1,d1
	bra .cut
.w:
	cmp.l d3,d1
	bcc .cut
	move.b (a1),d2
	cmp.b #' ',d2
	beq .sp
	cmp.b #13,d2
	beq .cut
	addq.l #1,d1
	NEXT a1
	bra .w
.sp:
	cmp.l d3,d1
	bcc .cut
	cmp.b #' ',(a1)
	bne .cut
	addq.l #1,d1
	NEXT a1
	bra .sp
.cut:
	sub.l d0,d1
	bra cut
.r:
	rts

; ^Y: the line goes (with its return)
k_dell:
	move.l e_cur(a5),d0
	bsr lineend
	cmp.l e_len(a5),d0
	bcc .l
	addq.l #1,d0
.l:
	move.l d0,d1
	move.l e_cur(a5),d0
	bsr linestart
	move.l d0,e_cur(a5)
	sub.l d0,d1
	bra cut

; ^Q Y: the rest of the line goes
k_dele:
	move.l e_cur(a5),d0
	bsr lineend
	move.l d0,d1
	move.l e_cur(a5),d0
	sub.l d0,d1
	bra cut

; ^V: insert or overwrite
k_ins:
	eor.b #1,e_ins(a5)
	rts

; ^O D: returns and tabs shown or not
k_crs:
	eor.b #1,e_showcr(a5)
	rts

; the Tab key (^U): a tab ($09) typed
k_tab:
	moveq #9,d0
	bra typechar

; ^O I: a tab stop at a column (Escape: the cursor's)
k_tset:
	lea .p(pc),a0
	bsr tcol
	tst.l d0
	bmi tbad
	bsr tbit
	bset d0,(a0)
	bra tchg
.p:
	dc.b "Tab at column? (Esc: the cursor's) ",0
	even

; ^O N: the tab stop at a column cleared (Escape: the cursor's; A: all of them)
k_tclr:
	lea .p(pc),a0
	bsr tcol
	cmp.l #-2,d0
	beq .all
	tst.l d0
	bmi tbad
	bsr tbit
	bclr d0,(a0)
	bra tchg
.all:
	lea E_TABS,a0
	moveq #31,d0
.c:
	clr.b (a0)+
	dbra d0,.c
	bra tchg
.p:
	dc.b "Clear tab at column? (Esc: the cursor's, A: all) ",0
	even

tbad:
	MSG "No such column"
	rts

; the tab stops have changed: all of the screen is drawn again
tchg:
	moveq #-1,d0
	move.l d0,e_rtop(a5)
	rts

; column D0 -> A0 = its byte in E_TABS (D0 & 7 its bit, as BSET takes it). Keeps all
; but A0
tbit:
	move.l d0,-(sp)
	lsr.w #3,d0
	lea E_TABS,a0
	adda.w d0,a0
	move.l (sp)+,d0
	rts

; ask for a column, the prompt at A0 -> D0: the column (0 = the first; up to 255), the
; cursor's for Escape, -2 for A, or -1 for anything else. Keeps all but D0, A0
tcol:
	movem.l d1-d2/a1,-(sp)
	clr.b E_INP
	lea E_INP,a1
	bsr prompt
	bcs .cur
	moveq #0,d0
	moveq #0,d1
	move.b (a1)+,d1			; its length
	beq .bad
	move.b (a1),d2
	or.b #$20,d2
	cmp.b #'a',d2
	bne .num
	cmp.b #1,d1
	bne .bad
	moveq #-2,d0
	bra .r
.num:
	subq.w #1,d1
.d:
	moveq #0,d2
	move.b (a1)+,d2
	sub.b #'0',d2
	bcs .bad
	cmp.b #10,d2
	bcc .bad
	mulu #10,d0
	add.l d2,d0
	cmp.l #256,d0
	bhi .bad
	dbra d1,.d
	subq.l #1,d0			; (column 1 is 0)
	bcs .bad
	bra .r
.cur:
	move.l e_col(a5),d0
	cmp.l #256,d0
	bcs .r
.bad:
	moveq #-1,d0
.r:
	movem.l (sp)+,d1-d2/a1
	rts

; ---------------------------------------------------------------- finding

; ^Q F: find (from the cursor; upper and lower case are the same)
k_find:
	lea .p(pc),a0
	lea E_FIND,a1
	bsr prompt
	bcs .r
	tst.b E_FIND
	beq .r
	move.l e_cur(a5),d0
	bra search
.r:
	rts
.p:
	dc.b "Find: ",0
	even

; ^L: find it again (from after the cursor)
k_again:
	tst.b E_FIND
	beq .r
	move.l e_cur(a5),d0
	addq.l #1,d0
	bra search
.r:
	rts

; look for E_FIND from D0 on: the cursor goes there, or "Not found"
search:
	moveq #0,d3
	move.b E_FIND,d3		; its length
	move.l e_len(a5),d4
	sub.l d3,d4			; the last place it can start
	bcs .nf
.l:
	cmp.l d4,d0
	bhi .nf
	PHYS d0,a0
	lea E_FIND+1,a1
	move.w d3,d2
	subq.w #1,d2
.c:
	move.b (a0),d1
	NEXT a0
	bsr fold
	move.b d1,d5
	move.b (a1)+,d1
	bsr fold
	cmp.b d1,d5
	bne .n
	dbra d2,.c
	move.l d0,e_cur(a5)
	rts
.n:
	addq.l #1,d0
	bra .l
.nf:
	MSG "Not found"
	rts

; D1.B in upper case
fold:
	cmp.b #'a',d1
	bcs .r
	cmp.b #'z'+1,d1
	bcc .r
	sub.b #$20,d1
.r:
	rts

; ---------------------------------------------------------------- blocks

; ^O B, ^O K: the block starts, ends at the cursor
k_bb:
	move.l e_cur(a5),e_bks(a5)
	move.b #1,e_blk(a5)
	rts
k_bk:
	move.l e_cur(a5),e_bke(a5)
	move.b #1,e_blk(a5)
	rts

; ^O H: the block shown or hidden
k_bh:
	eor.b #1,e_blk(a5)
	rts

; is there a block (shown, its start before its end)? -> D2 = the start, D3 = the end,
; D1 = its length, carry clear. Else "No block" and carry set
chkblk:
	tst.b e_blk(a5)
	beq .no
	move.l e_bks(a5),d2
	move.l e_bke(a5),d3
	move.l d3,d1
	sub.l d2,d1
	bls .no
	rts				; (carry clear)
.no:
	MSG "No block"
	ori.b #1,ccr
	rts

; ^O C: a copy of the block at the cursor (the copy becomes the block)
k_bc:
	bsr chkblk
	bcs .r
	move.l e_cur(a5),d0
	cmp.l d2,d0
	bls .ok
	cmp.l d3,d0
	bcs inblk			; inside it
.ok:
	bsr room
	bcs .r
	bsr gap				; (the block moves up if it was after the cursor)
	move.l e_bks(a5),d2		; (all on one side of the gap: in a row)
	PHYS d2,a0
	lea (a4,d0.l),a1
	move.l d1,d3
.c:
	move.b (a0)+,(a1)+
	subq.l #1,d3
	bne .c
	move.l d0,e_bks(a5)
	add.l d1,d0
	move.l d0,e_bke(a5)
.r:
	rts
inblk:
	MSG "The cursor is in the block"
	rts

; ^O V: the block moves to the cursor
k_bv:
	bsr chkblk
	bcs .r
	move.l e_cur(a5),d0
	cmp.l d2,d0
	bcs .bef
	cmp.l d3,d0
	bls inblk
	bsr joined
	; after it: [start, end) [end, cursor) -> [end, cursor) [start, end)
	move.l d0,d4
	move.l d2,d0
	move.l d3,d5
	bsr reverse			; (D0, D5)
	move.l d3,d0
	move.l d4,d5
	bsr reverse
	move.l d2,d0
	move.l d4,d5
	bsr reverse
	move.l d4,d0
	sub.l d1,d0
	move.l d0,e_bks(a5)
	move.l d0,e_cur(a5)
	move.l d4,e_bke(a5)
	bra fixtop
.bef:
	bsr joined
	; before it: [cursor, start) [start, end) -> [start, end) [cursor, start)
	move.l d0,d4
	move.l d2,d5
	bsr reverse
	move.l d2,d0
	move.l d3,d5
	bsr reverse
	move.l d4,d0
	move.l d3,d5
	bsr reverse
	move.l d4,e_bks(a5)
	move.l d4,d0
	add.l d1,d0
	move.l d0,e_bke(a5)
	bra fixtop
.r:
	rts

; ^O Y: the block goes
k_by:
	bsr chkblk
	bcs .r
	move.l e_cur(a5),d0
	cmp.l d3,d0
	bcs .in
	sub.l d1,d0			; after it
	bra .s
.in:
	cmp.l d2,d0
	bls .s0				; before it
	move.l d2,d0			; inside it
.s:
	move.l d0,e_cur(a5)
.s0:
	move.l d2,d0
	bsr cut
	clr.b e_blk(a5)
.r:
	rts

; the gap after the text, so it's all in a row (A4 + its offset). Keeps all
joined:
	move.l d0,-(sp)
	move.l e_len(a5),d0
	bsr gapto
	move.l (sp)+,d0
	rts

; reverse the bytes from D0 up to D5 (the text joined). Keeps all but A0-A1, D6
reverse:
	move.b #1,e_mod(a5)
	bsr dmark
	move.b #1,e_dall(a5)
	lea (a4,d0.l),a0
	lea (a4,d5.l),a1
.l:
	cmpa.l a1,a0
	bcc .r
	move.b -(a1),d6
	cmpa.l a1,a0
	bcc .r
	move.b (a0),(a1)
	move.b d6,(a0)+
	bra .l
.r:
	rts

; ---------------------------------------------------------------- files

; ^O R: a file is read in at the cursor
k_read:
	clr.b E_INP
	lea .p(pc),a0
	lea E_INP,a1
	bsr prompt
	bcs .r
	tst.b E_INP
	bne readin
.r:
	rts
.p:
	dc.b "Read file: ",0
	even

; read the file E_INP in at the cursor (it becomes the name if there isn't one)
readin:
	bsr fopen
	bne ferr
; (the file is open)
readopen:
	move.b e_mod(a5),e_rmod(a5)
	lea E_PARM,a0			; GET_EOF
	move.b #2,(a0)
	move.b e_ref+3(a5),1(a0)
	move.b #$d1,d0
	bsr callmli
	bne ferr
	RD24 2,a0,d1
	move.l d1,e_n(a5)
	bsr room
	bcs fclose			; (room said "Buffer full")
	move.l e_cur(a5),d0
	bsr gap
	move.b #1,e_dall(a5)
	clr.l e_got(a5)
.rd:
	move.l e_n(a5),d2
	sub.l e_got(a5),d2
	beq .done
	cmp.l #CHUNK,d2
	bls .rq
	move.l #CHUNK,d2
.rq:
	lea E_PARM,a0			; READ
	move.b #4,(a0)
	move.b e_ref+3(a5),1(a0)
	move.l a4,d0
	add.l e_cur(a5),d0
	add.l e_got(a5),d0
	WR24 2,a0,d0
	move.b d2,5(a0)
	lsr.w #8,d2
	move.b d2,6(a0)
	move.b #$ca,d0
	bsr callmli
	beq .got
	cmp.b #$4c,d0
	beq .done			; (the end, sooner than GET_EOF said)
	move.l d0,-(sp)			; an error: what was read in goes again
	move.l e_cur(a5),d0
	move.l e_n(a5),d1
	bsr cut
	move.b e_rmod(a5),e_mod(a5)
	move.l (sp)+,d0
	bra ferr
.got:
	moveq #0,d0
	move.b 8(a0),d0
	lsl.w #8,d0
	move.b 7(a0),d0
	tst.l d0
	beq .done
	add.l d0,e_got(a5)
	bra .rd
.done:
	bsr .short
	move.l e_cur(a5),d0		; zero bytes would end the text: spaces
	move.l e_got(a5),d1
	lea (a4,d0.l),a0
	bra .ze
.zl:
	tst.b (a0)+
	bne .ze
	move.b #' ',-1(a0)
.ze:
	subq.l #1,d1
	bpl .zl
	tst.b E_FNAME			; the file's name for ^O S, if there isn't one yet
	bne fclose
	bsr inpname
	bra fclose
.short:					; the room not read into goes again
	move.l e_cur(a5),d0
	add.l e_got(a5),d0
	move.l e_n(a5),d1
	sub.l e_got(a5),d1
	bra cut

; ^O L: a file in place of the text (if the text has changes, after asking)
k_load:
	tst.b e_mod(a5)
	beq .go
	lea .q(pc),a0
	bsr ask
	cmp.b #'Y',d0
	bne .r
.go:
	clr.b E_INP
	lea .p(pc),a0
	lea E_INP,a1
	bsr prompt
	bcs .r
	tst.b E_INP
	beq .r
	bra loadfile
.r:
	rts
.p:
	dc.b "Load file: ",0
.q:
	dc.b "The text has changes that haven't been saved. Load anyway (Y/N)? ",0
	even

; the text becomes the file E_INP, which becomes the name. A file that isn't there: an
; empty text, "New file"
; the text becomes the file E_INP, which becomes the name. An error (File not found
; too) is shown and changes nothing. If the file fits beside the text, it's read in after
; it and the text goes only once it's all in; else the text goes first (a READ error then
; leaves an empty text). loadnew (editing a file, at the start): a file that isn't there
; gives an empty text, "New file"
loadnew:
	move.b #1,e_lnew(a5)
	bra lfgo
loadfile:
	clr.b e_lnew(a5)
lfgo:
	bsr fopen
	beq .op
	tst.b e_lnew(a5)
	beq ferr
	cmp.b #$46,d0			; (File not found: a new file)
	bne ferr
	bsr lfclear
	bsr inpname
	clr.b e_mod(a5)
	MSG "New file"
	rts
.op:
	lea E_PARM,a0			; GET_EOF
	move.b #2,(a0)
	move.b e_ref+3(a5),1(a0)
	move.b #$d1,d0
	bsr callmli
	bne ferr
	RD24 2,a0,d1
	move.l e_size(a5),d2
	subq.l #1,d2
	cmp.l d1,d2
	bcs .full			; (more than the buffer holds)
	sub.l e_len(a5),d2
	cmp.l d1,d2
	bcs .inpl			; (no room beside the text)
	move.l e_cur(a5),e_lcur(a5)	; after the text
	move.l e_len(a5),e_llen(a5)
	move.l e_len(a5),e_cur(a5)
	bsr readopen
	tst.l e_msg(a5)
	beq .ok
	move.l e_lcur(a5),e_cur(a5)	; (an error: nothing changed)
	rts
.ok:
	moveq #0,d0			; the text goes
	move.l e_llen(a5),d1
	bsr cut
	bsr lfpos
	bra .fin
.inpl:
	bsr lfclear
	bsr readopen
	tst.l e_msg(a5)
	bne .r
.fin:
	bsr inpname
	clr.b e_mod(a5)
.r:
	rts
.full:
	MSG "Buffer full"
	bra fclose
lfclear:				; an empty text
	moveq #0,d0
	move.l e_len(a5),d1
	bsr cut
lfpos:					; everything at its start
	moveq #0,d0
	move.l d0,e_cur(a5)
	move.l d0,e_top(a5)
	move.l d0,e_topln(a5)
	move.l d0,e_lcol(a5)
	move.l d0,e_bks(a5)
	move.l d0,e_bke(a5)
	clr.b e_blk(a5)
	clr.b e_drag(a5)
	rts

; ask the question at A0 in the status bar -> D0 = the key (a letter in upper case).
; Keeps all but D0
ask:
	movem.l d1/a0-a2,-(sp)
	lea E_SBUF,a2
	bsr sstr
	move.l a2,d1
	sub.l #E_SBUF,d1
	move.b d1,IO_CON_CURSORH
	move.b e_rows+3(a5),IO_CON_CURSORV
	move.l e_cols(a5),d1
	bsr spad
	lea E_SBUF,a0
	bsr srow
	bsr getkey
	cmp.b #'a',d0
	bcs .r
	cmp.b #'z'+1,d0
	bcc .r
	sub.b #$20,d0
.r:
	movem.l (sp)+,d1/a0-a2
	rts

; ^O S: the text is saved (the name asked for, the last one offered)
k_save:
	lea E_FNAME,a0
	lea E_INP,a1
	bsr copyname
	lea .p(pc),a0
	lea E_INP,a1
	bsr prompt
	bcs .r
	tst.b E_INP
	beq .r
	bsr inpname
	moveq #0,d0
	move.l e_len(a5),d1
	bra savefile
.r:
	rts
.p:
	dc.b "Save as: ",0
	even

; ^O W: the block is written to a file
k_write:
	bsr chkblk
	bcs .r
	clr.b E_INP
	lea .p(pc),a0
	lea E_INP,a1
	bsr prompt
	bcs .r
	tst.b E_INP
	beq .r
	bsr chkblk
	move.l d2,d0
	bra savefile
.r:
	rts
.p:
	dc.b "Write the block to: ",0
	even

; save D1 bytes from D0 as the file E_INP (a text file, made if it isn't there)
savefile:
	move.l d0,e_wpos(a5)
	move.l d1,e_n(a5)
	bsr joined			; (WRITE takes it from the buffer, in a row)
	lea E_PARM,a0			; CREATE
	move.b #7,(a0)
	move.l #E_INP,d0
	WR24 1,a0,d0
	move.b #$c3,4(a0)
	move.b #$04,5(a0)		; TXT
	clr.b 6(a0)
	clr.b 7(a0)
	move.b #$01,8(a0)
	clr.b 9(a0)
	clr.b 10(a0)
	clr.b 11(a0)
	clr.b 12(a0)
	move.b #$c0,d0
	bsr callmli
	beq .o
	cmp.b #$47,d0			; it's there already
	bne ferr
.o:
	bsr fopen
	bne ferr
	lea E_PARM,a0			; SET_EOF 0
	move.b #2,(a0)
	move.b e_ref+3(a5),1(a0)
	clr.b 2(a0)
	clr.b 3(a0)
	clr.b 4(a0)
	move.b #$d0,d0
	bsr callmli
	bne ferr
	clr.l e_got(a5)
.w:
	move.l e_n(a5),d2
	sub.l e_got(a5),d2
	beq .done
	cmp.l #CHUNK,d2
	bls .rq
	move.l #CHUNK,d2
.rq:
	lea E_PARM,a0			; WRITE
	move.b #4,(a0)
	move.b e_ref+3(a5),1(a0)
	move.l a4,d0
	add.l e_wpos(a5),d0
	add.l e_got(a5),d0
	WR24 2,a0,d0
	move.b d2,5(a0)
	ror.w #8,d2
	move.b d2,6(a0)
	ror.w #8,d2
	move.b #$cb,d0
	bsr callmli
	bne ferr
	add.l d2,e_got(a5)
	bra .w
.done:
	tst.l e_wpos(a5)		; the whole text: it's as the file is now
	bne .sv
	move.l e_n(a5),d0
	cmp.l e_len(a5),d0
	bne .sv
	clr.b e_mod(a5)
.sv:
	MSG "Saved"
	bra fclose

; OPEN E_INP -> e_ref, D0 = the error (Z set if none)
fopen:
	lea E_PARM,a0
	move.b #3,(a0)
	move.l #E_INP,d0
	WR24 1,a0,d0
	move.l #E_IOBUF,d0
	WR24 4,a0,d0
	move.b #$c8,d0
	bsr callmli
	bne .r
	move.b 7(a0),e_ref+3(a5)
	moveq #0,d0			; (Z set)
.r:
	rts

; an MLI error: shown, and the file closed if one is open
ferr:
	bsr mlierr
; close the file if one is open (keeps the message)
fclose:
	tst.l e_ref(a5)
	beq .r
	lea E_PARM,a0
	move.b #1,(a0)
	move.b e_ref+3(a5),1(a0)
	clr.l e_ref(a5)
	move.b #$cc,d0
	bsr callmli
	beq .r
	tst.l e_msg(a5)			; (a first error is the one shown)
	bne .r
	bsr mlierr
.r:
	rts

; the MLI call D0.B with the table at E_PARM -> D0 = the error, Z set if none. A0 =
; E_PARM. Keeps the rest
callmli:
	movem.l d6/a6,-(sp)
	move.b d0,d6
	lea E_PARM,a6
	jsr MLI
	movem.l (sp)+,d6/a6
	lea E_PARM,a0
	and.l #$ff,d0
	rts

; the message for the MLI error D0.B: "Error $xx" and what it means
mlierr:
	movem.l d0-d2/a0-a2,-(sp)
	lea E_MBUF,a2
	lea .e(pc),a0
	bsr sstr
	move.b d0,d1
	lsr.b #4,d1
	bsr .hex
	move.b d0,d1
	bsr .hex
	lea errtab(pc),a0
.l:
	move.b (a0)+,d1
	beq .x				; not in the table
	cmp.b d1,d0
	beq .f
.s:
	tst.b (a0)+
	bne .s
	bra .l
.f:
	move.b #':',(a2)+
	move.b #' ',(a2)+
	bsr sstr
.x:
	clr.b (a2)
	move.l #E_MBUF,e_msg(a5)
	movem.l (sp)+,d0-d2/a0-a2
	rts
.hex:
	and.b #$0f,d1
	add.b #'0',d1
	cmp.b #'9'+1,d1
	bcs .h
	addq.b #7,d1
.h:
	move.b d1,(a2)+
	rts
.e:
	dc.b "Error $",0
	even

errtab:
	dc.b $27,"I/O error",0
	dc.b $28,"No device",0
	dc.b $2b,"Write protected",0
	dc.b $40,"Bad path name",0
	dc.b $42,"Too many files open",0
	dc.b $44,"Path not found",0
	dc.b $45,"Volume not found",0
	dc.b $46,"File not found",0
	dc.b $47,"Duplicate name",0
	dc.b $48,"Disk full",0
	dc.b $49,"Directory full",0
	dc.b $4e,"Access denied",0
	dc.b $50,"File is open",0
	dc.b $52,"Not a ProDOS volume",0
	dc.b 0
	even

; E_INP becomes the file's name (E_FNAME)
inpname:
	lea E_INP,a0
	lea E_FNAME,a1
; copy the counted string at A0 to A1
copyname:
	moveq #0,d0
	move.b (a0),d0
.l:
	move.b (a0)+,(a1)+
	dbra d0,.l
	rts

; ---------------------------------------------------------------- the text

; the start of the line holding D0 -> D0. Keeps all but A0
linestart:
	tst.l d0
	beq .r
	PHYS d0,a0
.l:
	PREV a0
	cmp.b #13,(a0)
	beq .r
	subq.l #1,d0
	bne .l
.r:
	rts

; the end of the line holding D0 (its return, or the end of the text) -> D0. Keeps all
; but A0, D1
lineend:
	move.l e_len(a5),d1
	PHYS d0,a0
.l:
	cmp.l d1,d0
	bcc .r
	cmp.b #13,(a0)
	beq .r
	NEXT a0
	addq.l #1,d0
	bra .l
.r:
	rts

; the columns a tab at column D0 (0 = the first) takes: to the next tab stop, or 1 when
; there's none after it (E_TABS has columns 0-255) -> D0. Keeps all but D0
tabw:
	movem.l d1-d2/a0,-(sp)
	lea E_TABS,a0
	move.l d0,d1
.l:
	addq.l #1,d1
	cmp.l #256,d1
	bcc .one
	move.l d1,d2
	lsr.w #3,d2
	btst d1,(a0,d2.w)		; (bit D1 & 7 of byte D1 / 8)
	beq .l
	sub.l d0,d1
	move.l d1,d0
	bra .r
.one:
	moveq #1,d0
.r:
	movem.l (sp)+,d1-d2/a0
	rts

; the column on the screen of the text's position D0, in the line starting at D1 (tabs
; reach to their tab stops) -> D0. Keeps all but D0
vcol:
	movem.l d1-d3/a0,-(sp)
	move.l d0,d2
	moveq #0,d3			; the column
	PHYS d1,a0
.l:
	cmp.l d2,d1
	bcc .r
	cmp.b #9,(a0)
	bne .o
	move.l d3,d0
	bsr tabw
	add.l d0,d3
	bra .n
.o:
	addq.l #1,d3
.n:
	NEXT a0
	addq.l #1,d1
	bra .l
.r:
	move.l d3,d0
	movem.l (sp)+,d1-d3/a0
	rts

; the position in the line starting at D0 that is at column D1 on the screen (on a tab
; that covers it; the line's end if it's shorter) -> D0. Keeps all but D0
vpos:
	movem.l d1-d4/a0,-(sp)
	move.l d1,d2			; the column wanted
	move.l d0,d1			; the position
	moveq #0,d3			; its column
	move.l e_len(a5),d4
	PHYS d1,a0
.l:
	cmp.l d4,d1
	bcc .r
	cmp.b #13,(a0)
	beq .r
	moveq #1,d0
	cmp.b #9,(a0)
	bne .w
	move.l d3,d0
	bsr tabw
.w:
	add.l d3,d0			; the column after it
	cmp.l d2,d0
	bhi .r
	move.l d0,d3
	NEXT a0
	addq.l #1,d1
	bra .l
.r:
	move.l d1,d0
	movem.l (sp)+,d1-d4/a0
	rts

; is there room for D1 more bytes? carry clear if so, else "Buffer full" and carry set
room:
	move.l d0,-(sp)
	move.l e_size(a5),d0
	subq.l #1,d0
	sub.l e_len(a5),d0
	cmp.l d1,d0
	bcs .no
	move.l (sp)+,d0
	rts				; (carry clear)
.no:
	move.l (sp)+,d0
	MSG "Buffer full"
	ori.b #1,ccr
	rts

; the gap to D0 (moving the text between there and where it was). Keeps all
gapto:
	movem.l d1-d2/a0-a1,-(sp)
	move.l e_gs(a5),d1
	cmp.l d1,d0
	beq .r
	tst.l e_gl(a5)
	beq .s				; (no gap: nothing to move)
	cmp.l d1,d0
	bcs .dn
	lea (a4,d1.l),a1		; later: the text after the gap comes down
	move.l a1,a0
	adda.l e_gl(a5),a0
	move.l d0,d2
	sub.l d1,d2
.f:
	move.b (a0)+,(a1)+
	subq.l #1,d2
	bne .f
	bra .s
.dn:
	lea (a4,d1.l),a0		; sooner: the text before the gap goes up
	move.l a0,a1
	adda.l e_gl(a5),a1
	move.l d1,d2
	sub.l d0,d2
.b:
	move.b -(a0),-(a1)
	subq.l #1,d2
	bne .b
.s:
	move.l d0,e_gs(a5)
	bsr setga
.r:
	movem.l (sp)+,d1-d2/a0-a1
	rts

; e_gsa and e_gea from e_gs and e_gl. Keeps all
setga:
	move.l a0,-(sp)
	move.l a4,a0
	add.l e_gs(a5),a0
	move.l a0,e_gsa(a5)
	add.l e_gl(a5),a0
	move.l a0,e_gea(a5)
	move.l (sp)+,a0
	rts

; make room for D1 bytes at D0: the gap goes there and they come out of it, so they're at
; A4 + D0 on (the block moves with the text after them). Keeps all
gap:
	move.l d2,-(sp)
	move.b #1,e_mod(a5)
	bsr dmark
	cmp.l #1,d1			; (more than one byte: they may hold a return)
	beq .0
	move.b #1,e_dall(a5)
.0:
	bsr gapto
	add.l d1,e_gs(a5)
	sub.l d1,e_gl(a5)
	add.l d1,e_len(a5)
	bsr setga
	move.l e_bks(a5),d2		; a block that starts here or later moves
	cmp.l d0,d2
	bcs .1
	add.l d1,e_bks(a5)
.1:
	move.l e_bke(a5),d2		; one that ends after here grows or moves
	cmp.l d0,d2
	bls .2
	add.l d1,e_bke(a5)
.2:
	move.l e_obks(a5),d2		; (the block as drawn, the same)
	cmp.l d0,d2
	bcs .3
	add.l d1,e_obks(a5)
.3:
	move.l e_obke(a5),d2
	cmp.l d0,d2
	bls .4
	add.l d1,e_obke(a5)
.4:
	move.l (sp)+,d2
	rts

; D1 bytes at D0 go: the gap goes there and takes them in (the block and the top of the
; screen follow). Keeps all
cut:
	movem.l d0-d3/a0-a1,-(sp)
	tst.l d1
	beq .r
	move.b #1,e_mod(a5)
	bsr gapto
	bsr dmark
	move.l e_gea(a5),a0		; a return among them: the rows below change too
	move.l d1,d3
.cs:
	cmp.b #13,(a0)+
	beq .cr
	subq.l #1,d3
	bne .cs
	bra .cd
.cr:
	move.b #1,e_dall(a5)
.cd:
	add.l d1,e_gl(a5)
	sub.l d1,e_len(a5)
	bsr setga
	move.l d0,d2
	add.l d1,d2			; the end of what went
	lea e_bks(a5),a0
	bsr .adj
	lea e_bke(a5),a0
	bsr .adj
	lea e_obks(a5),a0
	bsr .adj
	lea e_obke(a5),a0
	bsr .adj
	cmp.l e_top(a5),d0
	bcc .r
	lea e_top(a5),a0		; before the top of the screen
	bsr .adj
	bsr fixtop
.r:
	movem.l (sp)+,d0-d3/a0-a1
	rts
.adj:					; a position at A0: after the end moves down, inside goes
	move.l (a0),d3			; to the start
	cmp.l d2,d3
	bcs .a1
	sub.l d1,(a0)
	rts
.a1:
	cmp.l d0,d3
	bls .a2
	move.l d0,(a0)
.a2:
	rts

; the top of the screen back on the start of a line, and its line number counted
; (after the text before it changed). Keeps all
fixtop:
	movem.l d0-d2/a0,-(sp)
	move.l e_top(a5),d0
	cmp.l e_len(a5),d0
	bls .a
	move.l e_len(a5),d0
.a:
	bsr linestart
	move.l d0,e_top(a5)
	moveq #0,d1
	moveq #0,d2
	PHYS d2,a0
	move.l d0,d2
	bra .e
.c:
	cmp.b #13,(a0)
	bne .n
	addq.l #1,d1
.n:
	NEXT a0
.e:
	subq.l #1,d2
	bpl .c
	move.l d1,e_topln(a5)
	movem.l (sp)+,d0-d2/a0
	rts

; ---------------------------------------------------------------- the screen

; move the top of the screen and the left column so the cursor is on the screen; work
; out e_row and e_col
visible:
	move.l e_cur(a5),d0
	bsr linestart
	move.l d0,d4			; the cursor's line
.u:
	move.l e_top(a5),d0		; above the top: the top goes up a line at a time
	cmp.l d4,d0
	bls .d
	subq.l #1,d0
	bsr linestart
	move.l d0,e_top(a5)
	subq.l #1,e_topln(a5)
	bra .u
.d:
	moveq #0,d5			; the rows from the top to the cursor's line
.c:
	cmp.l d4,d0
	bcc .s
	bsr lineend
	addq.l #1,d0
	addq.l #1,d5
	bra .c
.s:
	cmp.l e_rows(a5),d5		; below the bottom: the top comes down
	bcs .h
	move.l e_top(a5),d0
	bsr lineend
	addq.l #1,d0
	move.l d0,e_top(a5)
	addq.l #1,e_topln(a5)
	subq.l #1,d5
	bra .s
.h:
	move.l d5,e_row(a5)
	move.l e_cur(a5),d0
	move.l d4,d1
	bsr vcol
	move.l d0,e_col(a5)
	move.l e_lcol(a5),d1		; the column: on the screen, or the screen moves
	cmp.l d1,d0			; (to have the cursor 60 columns in)
	bcs .x
	add.l e_cols(a5),d1
	cmp.l d1,d0
	bcs .r
.x:
	moveq #0,d1
	sub.l #60,d0
	bcs .y
	move.l d0,d1
.y:
	move.l d1,e_lcol(a5)
.r:
	rts

; draw the text, the status bar and the cursor. Where each row starts in the text goes
; in E_ROWS, for prender
render:
	movem.l d0-d7/a0-a3,-(sp)
	clr.b e_mon(a5)			; (all of the screen is drawn again)
	lea VID,a1
	move.l e_top(a5),d2		; where the row starts in the text
	PHYS d2,a3			; (A3: its address)
	move.l e_len(a5),d5
	moveq #0,d7			; past the end of the text
	moveq #0,d6			; the row
	lea E_ROWS,a2
rnloop:					; (update: from row D6, its entry at A2)
.row:
	move.l d2,(a2)+
	cmp.w e_rows+2(a5),d6
	bcc .stat
	bsr drow
	addq.w #1,d6
	bra .row
.stat:
	move.l e_top(a5),e_rtop(a5)
	move.l e_lcol(a5),e_rlcol(a5)
	bsr rfin
	bsr snap
	movem.l (sp)+,d0-d7/a0-a3
	rts

; after a drag: only the rows with text from e_plo to e_phi drawn again (all of the
; screen when it has moved since render, or wasn't drawn)
prender:
	move.l e_top(a5),d0
	cmp.l e_rtop(a5),d0
	bne render
	move.l e_lcol(a5),d0
	cmp.l e_rlcol(a5),d0
	bne render
	movem.l d0-d7/a0-a3,-(sp)
	bsr mhide			; (its cell may be drawn again)
	lea VID,a1
	lea E_ROWS,a2
	move.l e_len(a5),d5
	moveq #0,d6
.r:
	cmp.w e_rows+2(a5),d6
	bcc .f
	move.l (a2)+,d2			; the row's start
	cmp.l e_phi(a5),d2
	bhi .f				; (this row and the rest are after it)
	move.l (a2),d0			; the next row's
	cmp.l e_plo(a5),d0
	bls .s
	PHYS d2,a3
	moveq #0,d7
	bsr drow
	bra .n
.s:
	adda.l e_cols(a5),a1
	adda.l e_cols(a5),a1
.n:
	addq.w #1,d6
	bra .r
.f:
	bsr rfin
	bsr snap
	movem.l (sp)+,d0-d7/a0-a3
	rts

; show what has changed since the screen was drawn: all of it if it has moved (up, down
; or sideways), the block was marked, hidden or moved, or returns were shown or hidden;
; else the rows from e_dlo's down if the change may go past the cursor's line (e_dall),
; else the cursor's row if the text changed (the rows below it as they were, moved in
; the text), and always the status bar and the cursor
update:
	move.l e_top(a5),d0
	cmp.l e_rtop(a5),d0
	bne render
	move.l e_lcol(a5),d0
	cmp.l e_rlcol(a5),d0
	bne render
	move.l e_bks(a5),d0
	cmp.l e_obks(a5),d0
	bne render
	move.l e_bke(a5),d0
	cmp.l e_obke(a5),d0
	bne render
	move.b e_blk(a5),d0
	cmp.b e_oblk(a5),d0
	bne render
	move.b e_showcr(a5),d0
	cmp.b e_ocr(a5),d0
	bne render
	movem.l d0-d7/a0-a3,-(sp)
	bsr mhide			; (its cell may be drawn again)
	move.l e_dlo(a5),d0
	cmp.l #-1,d0
	beq .fin			; (the text hasn't changed)
	move.l e_len(a5),d5
	moveq #0,d7
	tst.b e_dall(a5)
	bne .from
	move.l e_row(a5),d6		; the cursor's row
	move.l e_cur(a5),d0
	bsr linestart
	move.l d0,d2
	PHYS d2,a3
	bsr .vid
	bsr drow
	move.l e_len(a5),d0		; the rows below: where they start moved
	sub.l e_rlen(a5),d0
	lea E_ROWS+4,a2
	move.l d6,d1
	lsl.l #2,d1
	adda.l d1,a2
	move.l e_rows(a5),d1		; (the rows after it, and the end of the last)
	sub.l d6,d1
.sh:
	add.l d0,(a2)+
	subq.l #1,d1
	bne .sh
.fin:
	bsr rfin
	bsr snap
	movem.l (sp)+,d0-d7/a0-a3
	rts
.from:					; the rows from the one before e_dlo down (it starts
	lea E_ROWS+4,a2			; sooner, so its start hasn't moved)
	moveq #0,d6
	move.l e_rows(a5),d1
	subq.l #1,d1
	beq .fr
.fl:
	cmp.l (a2)+,d0
	bls .fr
	addq.l #1,d6
	subq.l #1,d1
	bne .fl
.fr:
	lea E_ROWS,a2
	move.l d6,d1
	lsl.l #2,d1
	adda.l d1,a2
	move.l (a2),d2
	PHYS d2,a3
	bsr .vid
	bra rnloop			; (render's loop, from that row: it pulls the registers)
.vid:					; A1 = row D6 on the screen
	move.l d6,d1
	mulu e_cols+2(a5),d1
	add.l d1,d1
	lea VID,a1
	adda.l d1,a1
	rts

; the screen as drawn: nothing has changed since. Keeps all
snap:
	move.l e_len(a5),e_rlen(a5)
	move.l e_bks(a5),e_obks(a5)
	move.l e_bke(a5),e_obke(a5)
	move.b e_blk(a5),e_oblk(a5)
	move.b e_showcr(a5),e_ocr(a5)
	move.l #-1,e_dlo(a5)
	clr.b e_dall(a5)
	rts

; the text from D0 has changed (e_dlo the smallest). Keeps all
dmark:
	cmp.l e_dlo(a5),d0
	bcc .r
	move.l d0,e_dlo(a5)
.r:
	rts

; the status bar, the cursor and the mouse cursor (render, prender)
rfin:
	bsr status
	move.l e_col(a5),d0
	sub.l e_lcol(a5),d0
	move.b d0,IO_CON_CURSORH
	move.b e_row+3(a5),IO_CON_CURSORV
	bra mshow

; draw a row at A1 (moved on to the next row): its text from D2 (A3 its address; both
; moved on to the next row's start). D5 the text's length, D7 set: the text has ended
drow:
	movem.l d4/d6,-(sp)
	moveq #0,d3			; the column on the screen
	moveq #0,d4			; the column in the line (left of the screen: not drawn)
	tst.b d7
	bne .fill
.ch:
	cmp.w e_cols+2(a5),d3
	bcc .long
	cmp.l d5,d2
	bcc .eot
	move.b (a3),d0
	move.b e_norm(a5),d1		; the block inverted
	tst.b e_blk(a5)
	beq .na
	cmp.l e_bks(a5),d2
	bcs .na
	cmp.l e_bke(a5),d2
	bcc .na
	move.b e_inv(a5),d1
.na:
	addq.l #1,d2
	NEXT a3
	cmp.b #13,d0
	beq .cr
	cmp.b #9,d0
	beq .tab
	cmp.l e_lcol(a5),d4
	bcs .lf
	move.b d0,(a1)+
	move.b d1,(a1)+
	addq.w #1,d3
.lf:
	addq.l #1,d4
	bra .ch
.tab:					; a tab: blanks to the next tab stop, the first its
	move.l d4,d0			; symbol (character $09) when returns are shown
	bsr tabw
	move.l d0,d6			; (D6: the columns left)
	moveq #' ',d0
	tst.b e_showcr(a5)
	beq .tl
	moveq #9,d0
.tl:
	cmp.l e_lcol(a5),d4
	bcs .tn
	cmp.w e_cols+2(a5),d3
	bcc .long
	move.b d0,(a1)+
	move.b d1,(a1)+
	addq.w #1,d3
.tn:
	moveq #' ',d0
	addq.l #1,d4
	subq.l #1,d6
	bne .tl
	bra .ch
.cr:
	tst.b e_showcr(a5)		; a return: its symbol (character $0D)
	beq .fill
	cmp.l e_lcol(a5),d4
	bcs .fill
	move.b d0,(a1)+
	move.b d1,(a1)+
	addq.w #1,d3
	bra .fill
.eot:
	st d7
.fill:
	move.b e_norm(a5),d1
.f:
	cmp.w e_cols+2(a5),d3
	bcc .next
	move.b #' ',(a1)+
	move.b d1,(a1)+
	addq.w #1,d3
	bra .f
.long:					; the rest of the line is right of the screen
	cmp.l d5,d2
	bcc .le
	cmp.b #13,(a3)
	beq .lc
	addq.l #1,d2
	NEXT a3
	bra .long
.lc:
	addq.l #1,d2
	NEXT a3
	bra .next
.le:
	st d7
.next:
	movem.l (sp)+,d4/d6
	rts

; the status bar: a message, the ^O or ^Q menu, or where the cursor is
status:
	lea E_SBUF,a2
	move.l e_msg(a5),d0
	beq .pf
	move.l d0,a0
	bsr sstr
	bra .pad
.pf:
	move.b e_pfx(a5),d0
	beq .n
	lea omenu(pc),a0
	cmp.b #'O',d0
	beq .m
	lea qmenu(pc),a0
.m:
	bsr sstr
	bra .pad
.n:
	lea st_ln(pc),a0
	bsr sstr
	move.l e_topln(a5),d0
	add.l e_row(a5),d0
	addq.l #1,d0
	bsr sdec
	lea st_co(pc),a0
	bsr sstr
	move.l e_col(a5),d0
	addq.l #1,d0
	bsr sdec
	lea st_le(pc),a0
	bsr sstr
	move.l e_len(a5),d0
	bsr sdec
	lea st_fr(pc),a0
	bsr sstr
	move.l e_size(a5),d0
	subq.l #1,d0
	sub.l e_len(a5),d0
	bsr sdec
	lea st_in(pc),a0
	tst.b e_ins(a5)
	bne .i
	lea st_ov(pc),a0
.i:
	bsr sstr
	tst.b e_showcr(a5)
	beq .nc
	lea st_cr(pc),a0
	bsr sstr
.nc:
	move.l e_cols(a5),d1
	sub.l #11,d1			; (the menu hint at the right end)
	bsr spad
	lea st_mn(pc),a0
	bsr sstr
.pad:
	move.l e_cols(a5),d1
	bsr spad
	lea E_SBUF,a0			; to the screen, inverted
; put the e_cols characters at A0 on the status row. Keeps all
srow:
	movem.l d0-d1/a0-a1,-(sp)
	move.l e_rows(a5),d0
	mulu e_cols+2(a5),d0
	add.l d0,d0
	lea VID,a1
	adda.l d0,a1
	move.b e_inv(a5),d1
	move.l e_cols(a5),d0
	subq.w #1,d0
.w:
	move.b (a0)+,(a1)+
	move.b d1,(a1)+
	dbra d0,.w
	movem.l (sp)+,d0-d1/a0-a1
	rts
st_ln:
	dc.b "Line ",0
st_co:
	dc.b "  Col ",0
st_le:
	dc.b "  Len ",0
st_fr:
	dc.b "  Free ",0
st_in:
	dc.b "  Ins",0
st_ov:
	dc.b "  Ovr",0
st_cr:
	dc.b "  CR",0
st_mn:
	dc.b "^O ^Q menus",0
omenu:
	dc.b "^O B/K blk H hide C copy V mov Y del R read L load S save W write I/N tab D CR X",0
qmenu:
	dc.b "^Q S start of line D end of line R top C bottom Y delete to end F find",0
	even

; the zero terminated string at A0 to A2 (the status bar). Keeps all but A0, A2
sstr:
	move.b (a0)+,(a2)+
	bne sstr
	subq.l #1,a2
	rts

; spaces to A2 up to column D1 of E_SBUF. Keeps all but A2
spad:
	move.l d0,-(sp)
.l:
	move.l a2,d0
	sub.l #E_SBUF,d0
	cmp.l d1,d0
	bcc .r
	move.b #' ',(a2)+
	bra .l
.r:
	move.l (sp)+,d0
	rts

; D0 (unsigned) in decimal to A2. Keeps all but A2
sdec:
	movem.l d0-d3/a0,-(sp)
	lea .p(pc),a0
	moveq #0,d3			; a digit was put
.l:
	move.l (a0)+,d1
	cmp.l #1,d1
	beq .one
	moveq #'0',d2
.s:
	cmp.l d1,d0
	bcs .d
	sub.l d1,d0
	addq.b #1,d2
	bra .s
.d:
	cmp.b #'0',d2
	bne .p1
	tst.b d3
	beq .l
.p1:
	st d3
	move.b d2,(a2)+
	bra .l
.one:
	add.b #'0',d0
	move.b d0,(a2)+
	movem.l (sp)+,d0-d3/a0
	rts
.p:
	dc.l 1000000000,100000000,10000000,1000000,100000,10000,1000,100,10,1

; ask for a line in the status bar: A0 = the prompt, A1 = the counted string to edit (up
; to 64 characters; it starts as it is). Return takes it (carry clear), Escape doesn't
; (carry set). Delete and the left arrow rub out. Keeps all
prompt:
	movem.l d0-d3/a0-a3,-(sp)
	move.l a0,a3
.draw:
	lea E_SBUF,a2
	move.l a3,a0
	bsr sstr
	moveq #0,d1
	move.b (a1),d1
	lea 1(a1),a0
	bra .ce
.cl:
	move.b (a0)+,(a2)+
.ce:
	dbra d1,.cl
	move.l a2,d3
	sub.l #E_SBUF,d3		; the cursor
	move.l e_cols(a5),d1
	bsr spad
	lea E_SBUF,a0
	bsr srow
	move.b d3,IO_CON_CURSORH
	move.b e_rows+3(a5),IO_CON_CURSORV
	bsr getkey
	cmp.b #13,d0
	beq .ok
	cmp.b #$1b,d0
	beq .can
	cmp.b #8,d0
	beq .bs
	cmp.b #$7f,d0
	beq .bs
	cmp.b #$20,d0
	bcs .draw
	moveq #0,d1
	move.b (a1),d1
	cmp.b #64,d1
	bcc .draw
	move.b d0,1(a1,d1.w)
	addq.b #1,(a1)
	bra .draw
.bs:
	tst.b (a1)
	beq .draw
	subq.b #1,(a1)
	bra .draw
.ok:
	movem.l (sp)+,d0-d3/a0-a3
	andi.b #$fe,ccr
	rts
.can:
	movem.l (sp)+,d0-d3/a0-a3
	ori.b #1,ccr
	rts
