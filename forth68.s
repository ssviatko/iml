; forth68.s - IML Forth for the 68000: a native code Forth compiler (docs/forth.md)
;
; Loaded by m68k at $FF4000, in bank $FF after the system ROM (sys68.bin). The monitor's
; FO and the ROM filer's FO call $FF4000; a saved program's stub (at $020000) jumps to
; $FF4004. Built with vasm (Motorola syntax): make m68k.
;
; The compiler is subroutine threaded: a colon definition is 68000 code, a JSR (or BSR)
; for each word it uses, and the small words are copied in instead of called (inlined).
; Literals, IF, loops and the rest compile to short instruction sequences, so a definition
; runs as machine code and nothing interprets it. It's the Z80's Forth (zforth.z80) with
; 32 bit cells, 80 bit reals and graphics: the words they share behave the same.
;
; Registers while Forth runs:
;   D7  the top of the data stack (TOS)
;   A5  the data stack pointer: (A5) is the second item. It grows down from FZ_DS0
;   A7  the return stack (JSR and RTS), from FZ_RS0
;   A4  the kernel's variables (FV)
;   D0-D6, A0-A3, A6: free in every word (A6 is the MLI's parameter pointer)
;
; A word in the dictionary (every header and every xt is on an even address):
;   +0  the link: the previous word's header (4), 0 at the end
;   +4  flags and length: $80 immediate, $40 compile only, $20 hidden; length 1-31
;   +5  the name (upper case), then a byte to make it even if it needs one
;   +n  the inline length (2): how many code bytes COMPILE, copies (0: a JSR/BSR)
;   +n+2 the code: the xt (execution token) is its address
;
; An inline word's first (inline length) bytes are what COMPILE, copies: no PC relative
; branch or BSR out of them (a JSR or JMP to an absolute address is fine), and no jumps
; into them from outside. Its RTS follows (so it can be called too).
;
; Memory: Forth's variables and buffers are at $DE6000-$DE7DFF (FZG); the dictionary and
; saved programs start at $020000 (the image header) and go up to FZ_LIMIT, the stacks
; above it.

IO		equ $dffc00
IO_KEYQ_SIZE	equ IO+$00
IO_KEYQ_WAITING	equ IO+$01
IO_KEYQ_DEQUEUE	equ IO+$02
IO_DMA		equ IO+$2e	; (write) do the DMA (docs/accelerators.md)
IO_DMA_STATUS	equ IO+$2f
IO_DMA_TABLE	equ IO+$9d	; its parameter block's address (3 bytes, low first)
IO_CON_CLS	equ IO+$10
IO_CON_COLOR	equ IO+$11
IO_CON_CHAROUT	equ IO+$12
IO_CON_REGISTER	equ IO+$13
IO_CON_CURSORH	equ IO+$14
IO_CON_CURSORV	equ IO+$15
IO_VIDMODE	equ IO+$20
IO_CLOCK_MS	equ IO+$a8
IO_CLOCK_HOUR	equ IO+$aa
IO_CLOCK_MIN	equ IO+$ab
IO_CLOCK_SEC	equ IO+$ac
IO_CLOCK_MON	equ IO+$ad
IO_CLOCK_DOM	equ IO+$ae
IO_CLOCK_YEAR	equ IO+$af
IO_CLOCK_UPD	equ IO+$b2
IO_TICKS	equ IO+$24
IO_GR_NEARCOLOR	equ IO+$6d	; the color stepper: the color (2 bytes, little endian)
IO_GR_NEARLATCH	equ IO+$6f	; (write) the next nearest color

MLIVEC		equ $1010	; the MLI (JSR; D6.B the call, A6 the parameters)
FILERVEC	equ $1018	; the ROM filer
CATVEC		equ $1020	; a catalog (A0 = a counted pathname or 0)
EDITVEC		equ $1028	; the screen editor (JMP abs.l: the address at +2)

FZ_KBASE	equ $ff4000	; the kernel

FZ_IMG		equ $020000	; the image header (saved with a program): the stub, then
FZI_SIG1	equ $020080	; the kernel's signature it was saved with (4)
FZI_SIG2	equ $020084	; (4)
FZH_DP		equ $020088	; HERE as the dictionary was saved (fz_sync)
FZH_LATEST	equ $02008c	; and its newest word's header
FZI_BOOT	equ $020090	; the word a saved program runs (0: the interpreter)
FZ_DICT		equ $020100	; the dictionary starts here
FZ_LIMIT	equ $cf8000	; and ends before here (the stacks)

FZG		equ $de6000	; Forth's globals: $DE6000-$DE7DFF (bank $DE is the system's; Forth
				; and BASIC never run together)
FV		equ FZG		; the kernel's variables ($DE6000-$DE61FF), A4 points here
FZ_DIRTY	equ FZG+$3f0	; "DIRT": a linked program's window covered the dictionary at
				; $020000, so the next FO starts an empty one (fz_init keeps it;
				; nothing is written inside a program's window)
FZ_DIRTM	equ $44495254
FZI_DP		equ FV+$1c8	; HERE (fv_dp), absolute: a linked program never touches the
FZI_LATEST	equ FV+$1cc	; image header at $020000 (fv_lt)
FZ_TIB		equ FZG+$400	; the keyboard's input line (256)
FZ_PATH		equ FZG+$500	; a counted pathname for the MLI (80)
FZ_PATH2	equ FZG+$550	; and a second one (RENAME-FILE) (80)
FZ_WBUF		equ FZG+$600	; WORD's buffer (256)
FZ_SBUF		equ FZG+$700	; two buffers for S" while interpreting (256 each)
FZ_LASTF	equ FZG+$900	; the file EDIT and INCLUDE used last (counted, 80)
FZ_HOLD		equ FZG+$a00	; pictured numbers are built down from here (to FZG+$980)
FZ_PAD		equ FZG+$a00	; PAD (256)
FZ_FBUF		equ FZG+$b00	; real numbers in and out: text (64)
FZ_LNB		equ FZG+$c00	; three line buffers, one for each INCLUDE level (256 each)
FZ_LNLEN	equ 256
FZ_IOB		equ FZG+$1200	; three 1K I/O buffers for open files (OPEN's)
FZ_DSLIM	equ $cf8020	; the interactive Forth's stacks, the top of its window (a linked
FZ_DS0		equ $cfc000	; program's: the top of its own; fv_ds0 ...): the data stack
FZ_RSLIM	equ $cfc040	; $CF8000-$CFBFFF (overflow below FZ_DSLIM), the return stack
FZ_RS0		equ $d00000	; $CFC000-$CFFFFF

; the variables: offsets from A4
fv_osp		equ $00		; the caller's A7 (BYE goes back with it)
fv_state	equ $04		; STATE: 0 interpreting, -1 compiling
fv_base		equ $08		; BASE
fv_in		equ $0c		; >IN
fv_src		equ $10		; the input line: its address,
fv_slen		equ $14		; its length,
fv_sid		equ $18		; and SOURCE-ID (0 keyboard, -1 EVALUATE, else a file)
fv_hld		equ $1c		; pictured numbers: the next character goes before this
fv_csp		equ $20		; A5 at : (; checks the control structures are closed)
fv_leave	equ $24		; the LEAVEs of the loop being compiled (a chain)
fv_lcall	equ $28		; where COMPILE, put its last JSR/BSR (; makes it a JMP/BRA)
fv_llit		equ $2c		; HERE just after the last literal compiled
fv_lbl		equ $30		; the last place code jumps to (no peephole across it)
fv_lxt		equ $34		; the xt of the definition being compiled (RECURSE)
fv_lhdr		equ $38		; and its header (0: :NONAME)
fv_hand		equ $3c		; the newest CATCH frame (0: none)
fv_tmp		equ $40		; work
fv_ptmp		equ $44		; work
fv_abqa		equ $48		; ABORT"'s message (counted)
fv_bufs		equ $4c		; the files using the I/O buffers 0-2 (0: free) (3)
fv_incd		equ $4f		; the INCLUDE depth (1)
fv_sbn		equ $50		; the S" buffer to use next (1)
fv_dlm		equ $51		; parse: the delimiter (1)
fv_hflg		equ $52		; header: its flags (1)
fv_cr		equ $53		; a return (13), for WRITE-LINE (1)
fv_eline	equ $54		; an error in a file: its line number (0: none),
fv_elsrc	equ $58		; the line,
fv_ellen	equ $5c		; and its length
fv_line		equ $60		; the line number in the file being included
fv_parm		equ $64		; the MLI's parameters (24)
fv_etab		equ $7c		; the editor's table (16)
fv_wa		equ $8c		; the name last parsed: where,
fv_wl		equ $90		; and its length
fv_ftmp		equ $94		; find, header: the name
fv_acc		equ $98		; number conversion: the number (8: high, low),
fv_nbase	equ $a0		; the base,
fv_nsign	equ $a4		; a minus sign (1),
fv_ndbl		equ $a5		; a point: a double (1),
fv_ndig		equ $a6		; any digits (1)
fv_rref		equ $a7		; read a line: the file (1),
fv_lstart	equ $a8		; HERE at : (an error takes the definition back out),
fv_lprev	equ $ac		; and the newest word then
fv_rbuf		equ $b0		; read a line: the buffer,
fv_rmax		equ $b4		; and its size
fv_iref		equ $b8		; the files INCLUDE has open (3)
fv_selse	equ $bb		; [IF]: whether an [ELSE] ends it (1),
fv_sdep		equ $bc		; and the nesting
fv_hdr		equ $c0		; header: where it starts
fv_ewrd		equ $c4		; the word an error is about (counted, 32)
fv_llst		equ $e4		; where the last literal compiled starts
fv_llst2	equ $e8		; and the one just before it, if they're together (0: none),
fv_llst3	equ $ec		; and the one before that
fv_tmp2		equ $f4		; work
fv_tmp3		equ $f8		; work
fv_fdig		equ $fc		; real numbers: digits PRECISION (and F. etc.) show
fv_gcol		equ $100	; graphics: the color (GRCOLOR),
fv_gw		equ $104	; the screen's width
fv_gh		equ $106	; and height in pixels (2 each),
fv_grow		equ $108	; the bytes in a row (2),
fv_gdeep	equ $10a	; a 4096 color mode (1),
fv_ggrad	equ $10b	; drawing a gradient (1),
fv_gmode	equ $10d	; the mode GR set (1)
fv_gtmp		equ $110	; graphics work (48)
fv_tkdp		equ $140	; TURNKEY: HERE before it,
fv_tklt		equ $144	; and the newest word,
fv_tklen	equ $148	; the program's length,
fv_tkxt		equ $14c	; the word it runs,
fv_tkn		equ $150	; and its addresses (the relocations)
fv_tkrl		equ $154	; name.S: the relocations (the object's list),
fv_tkhd		equ $158	; the program's headers (and xts),
fv_tknh		equ $15c	; how many,
fv_tkhi		equ $160	; the next one,
fv_tkhn		equ $164	; how many are left,
fv_tkce		equ $168	; the one being written,
fv_tkx		equ $16c	; its xt (an offset),
fv_tkmk		equ $170	; the labels (a bit for each word of the program),
fv_tkrm		equ $174	; the ROM's routines it uses (8 each: the address, a header),
fv_tknr		equ $178	; how many,
fv_tkt		equ $17c	; the text,
fv_tkp		equ $180	; where the next character goes,
fv_tkia		equ $184	; the instruction being written: where it starts
fv_tkie		equ $188	; and ends,
fv_tkps		equ $18c	; the pass (1): 0 finds the labels, 1 writes the text
fv_tklh		equ $190	; TURNKEY: the program's newest word (its header)
fv_prog		equ $198	; a linked program: whether it's one (1)
fv_lcpy		equ $1a0	; where COMPILE, last copied an inline word (0: none),
fv_lcxt		equ $1a4	; and its xt (IF fuses a comparison into its branch)
fv_ds0		equ $1a8	; the data stack: A5 when it's empty,
fv_dslim	equ $1ac	; A5's least (below: stack overflow),
fv_rs0		equ $1b0	; the return stack: SP when it's empty,
fv_rslim	equ $1b4	; and SP's least
fv_htop		equ $1b8	; the heap (ALLOCATE): its top (exclusive),
fv_hbot		equ $1bc	; its bottom (it grows down from fv_htop),
fv_hfree	equ $1c0	; its free blocks (a list in address order, 0 ends it),
fv_dlim		equ $1c4	; and the dictionary's end: fv_hbot - 256
fv_dp		equ $1c8	; HERE: the next free byte of the dictionary (the image's
fv_lt		equ $1cc	; FZH_DP while interactive), and the newest word's header
fv_seed		equ $1e0		; RANDOM's seed (0: take one from IO_RANDBYTE)
fv_ovec		equ $1f0	; the exception vectors 2-5 as they were (16: fz_init keeps them)
; (offsets $200-$3FF: TURNKEY's; fz_init clears only fv_split of them)
fv_dtop		equ $200	; TURNKEY: the data segment's end (fv_split), and its HERE
fv_ddp		equ $204	; (as fv_dlim and FZI_DP: fz_dpa)
fv_btop		equ $208	; the BSS's end,
fv_bdp		equ $20c	; and its HERE
fv_split	equ $210	; whether data goes to the segments (1): TURNKEY compiling
fv_tkca		equ $214	; the pass's code base, data base and BSS base
fv_tkda		equ $218
fv_tkba		equ $21c
fv_tkcb		equ $220	; the second compile's (the first's: fv_tkca ...)
fv_tkdb		equ $224
fv_tkbb		equ $228
fv_tkcl		equ $22c	; the lengths: code, data, BSS
fv_tkdl		equ $230
fv_tkbl		equ $234
fv_org		equ $238	; the directives: ORG (0: none),
fv_htopd	equ $23c	; HEAPTOP (inclusive),
fv_dorg		equ $240	; DATAORG (0: after the code),
fv_borg		equ $244	; BSSORG (0: after the data),
fv_dss		equ $248	; DSTACK,
fv_rss		equ $24c	; RSTACK
fv_tkr		equ $250	; TURNKEY's memory: from here
fv_tkre		equ $254	; to here,
fv_tkdl0	equ $258	; and the dictionary's end before it (fv_dlim)
fv_tkil		equ $25c	; name.S: the code and data's length (as stored)
fv_tksb		equ $260	; and where they are (at the code's compile address)
fv_dmab		equ $264	; the DMA's parameter block (16)

; ---------------------------------------------------------------- headers

LASTH	set 0

; HEAD label,flags,name: a word that's called (inline length 0)
HEAD	macro
	cnop 0,2
\1_h:	dc.l LASTH
LASTH	set \1_h
	dc.b \2+(\1_e-\1_n)
\1_n:	dc.b \3
\1_e:
	cnop 0,2
	dc.w 0
\1:
	endm

; HEADI label,flags,name: an inline word; its RTS has the label label_r
HEADI	macro
	cnop 0,2
\1_h:	dc.l LASTH
LASTH	set \1_h
	dc.b \2+(\1_e-\1_n)
\1_n:	dc.b \3
\1_e:
	cnop 0,2
	dc.w \1_r-\1
\1:
	endm

; print the zero terminated string: PSTR <"text",13>
PSTR	macro
	bsr fz_pstr
	dc.b \1,0
	even
	endm

; throw the error n
THROWN	macro
	move.l #\1,d0
	bra fz_throwd0
	endm

	org FZ_KBASE

; ---------------------------------------------------------------- the entry points

fz_base:
	bra.w fz_cold		; $FF4000: FO in the monitor or the filer (A0 = a counted
	bra.w fz_image		; $FF4004: a saved program's stub      pathname or 0)
fz_ksig1:	dc.l fz_kend	; $FF4008: the signature a saved program must match
fz_ksig2:	dc.l fz_lastrom	; $FF400C
	dc.b "IMLFORTH"		; $FF4010: what the monitors look for
	bra.w fz_prog		; $FF4018: a linked program (LINK): A0 = its word, A1 = HERE

; the stub at the start of a saved program ($020000): RU in the filer calls it. It checks
; the kernel is the one it was saved with and jumps to fz_image. Copied to $020000 by
; fz_fresh (so it uses only absolute addresses, $020000's)
fzs_start:			; ((x).l: vasm would make them PC relative)
	move.l (fz_ksig1).l,d0
	cmp.l FZI_SIG1,d0
	bne .bad
	move.l (fz_ksig2).l,d0
	cmp.l FZI_SIG2,d0
	bne .bad
	cmp.l #"IMLF",(fz_base+$10).l
	bne .bad
	jmp (fz_base+4).l
.bad:
	lea FZ_IMG+fzs_msg-fzs_start,a0
.l:	move.b (a0)+,d0
	beq .r
	move.b d0,IO_CON_CHAROUT
	move.b d0,IO_CON_REGISTER
	bra .l
.r:	rts
fzs_msg:	dc.b "This program needs another Forth ROM",13,0
	even
fzs_end:

fz_cold:			; A0 = a counted pathname to INCLUDE first, or 0
	bsr fz_nested
	bcs .r
	movem.l d0-d7/a0-a6,-(sp)
	lea FV,a4
	move.l sp,fv_osp(a4)
	lea FZ_RS0,sp
	move.l a0,-(sp)
	bsr fz_valid		; a dictionary at $020000 already? Then it's kept
	beq .k
	bsr fz_fresh
.k:	bsr fz_init
	bsr fz_unsync
	bsr fz_hook
	PSTR <"IML Forth  ">
	bsr fzx_unused
	bsr fzx_udot
	PSTR <"bytes free",13>
	move.l (sp)+,d0
	beq fz_quit
	move.l d0,a0
	moveq #0,d0
	move.b (a0)+,d0
	move.l d7,-(a5)		; ( c-addr u ) of the name
	move.l a0,-(a5)
	move.l d0,d7
	lea fzx_included,a0
	bsr fz_try
	bra fz_quit
.r:	rts

fz_image:			; a saved program: its word, or the interpreter
	bsr fz_nested
	bcs .r
	movem.l d0-d7/a0-a6,-(sp)
	lea FV,a4
	move.l sp,fv_osp(a4)
	lea FZ_RS0,sp
	clr.l FZ_DIRTY		; (RU just loaded this dictionary)
	bsr fz_init
	bsr fz_unsync
	bsr fz_hook
	move.l FZI_BOOT,d0
	beq fz_quit
	move.l d0,a0
	bsr fz_try
	bra fzx_bye
.r:	rts

fz_prog:			; a linked program (its start, fzl_start, jumps here): A0 = its
	bsr fz_nested		; parameters (fzl_entry), A2 = its start. Everything it uses
	bcs .r			; is in its memory, from A2 to the top: the stacks at the top,
	movem.l d0-d7/a0-a6,-(sp)	; the heap below them
	lea FV,a4
	move.l sp,fv_osp(a4)
	movem.l a0/a2,-(sp)
	bsr fz_init
	bsr fz_hook
	movem.l (sp)+,a0/a2
	st fv_prog(a4)
	move.l 28(a0),d0	; the return stack: the top down
	move.l d0,fv_rs0(a4)
	sub.l 36(a0),d0
	move.l d0,fv_ds0(a4)	; the data stack under it
	move.l d0,d1
	add.l #$40,d1
	move.l d1,fv_rslim(a4)
	sub.l 32(a0),d0
	move.l d0,d1
	add.l #$20,d1
	move.l d1,fv_dslim(a4)
	move.l d0,fv_htop(a4)	; the heap under them
	move.l d0,fv_hbot(a4)
	sub.l #$100,d0
	move.l d0,fv_dlim(a4)
	move.l fv_rs0(a4),sp
	move.l fv_ds0(a4),a5
	cmpa.l FZH_DP,a2	; over the dictionary at $020000? Then the next Forth starts
	bcc .k			; with an empty one
	cmp.l #FZ_IMG,28(a0)
	bls .k
	move.l #FZ_DIRTM,FZ_DIRTY
.k:	move.l a0,a6		; the data to where it runs, by DMA (the first time: then
	move.l 8(a6),a0		; it's there, and G at the start again keeps what it holds,
	move.l 12(a6),a1	; as when it's together with the code)
	move.l a1,8(a6)
	move.l 16(a6),d0
	cmpa.l a0,a1
	beq .z
	moveq #1,d1
	bsr fz_dma
.z:	move.l 20(a6),a1	; the BSS: 0, by DMA
	move.l 24(a6),d0
	moveq #2,d1
	moveq #0,d2
	bsr fz_dma
	move.l 4(a6),FZI_DP
	move.l #fz_lastrom,FZI_LATEST
	move.l (a6),a0
	bsr fz_try
	bra fzx_bye
.r:	rts

fz_dma:				; the DMA: D1 1 copies D0 bytes from A0 to A1 (they may
	tst.l d0		; overlap), 2 fills D0 bytes at A1 with the byte D2. Uses A2
	beq .r
	lea fv_dmab(a4),a2
	move.b d1,(a2)
	clr.b 1(a2)
	move.l d0,-(sp)
	bsr .le
	move.l d0,10(a2)
	move.l a0,d0
	bsr .le
	move.l d0,2(a2)
	move.l a1,d0
	bsr .le
	move.l d0,6(a2)
	move.b d2,14(a2)
	clr.b 15(a2)
	move.l a2,d0
	move.b d0,IO_DMA_TABLE
	lsr.l #8,d0
	move.b d0,IO_DMA_TABLE+1
	lsr.l #8,d0
	move.b d0,IO_DMA_TABLE+2
	move.b d0,IO_DMA
	move.l (sp)+,d0
.r:	rts
.le:	ror.w #8,d0		; (D0 little endian)
	swap d0
	ror.w #8,d0
	rts

fz_nested:			; carry set (and a message) if Forth is running already: the
	lea 4(sp),a1		; caller's stack is Forth's stacks (the last ones it had)
	cmpa.l (FV+fv_dslim).l,a1
	bcs .no
	cmpa.l (FV+fv_rs0).l,a1
	bhi .no
	PSTR <"Forth is running already",13>
	ori.b #1,ccr
	rts
.no:	andi.b #$fe,ccr
	rts

fz_valid:			; Z if $020000 holds this kernel's dictionary
	move.l FZI_SIG1,d0
	cmp.l fz_ksig1,d0
	bne .r
	move.l FZI_SIG2,d0
	cmp.l fz_ksig2,d0
	bne .r
	cmp.l #FZ_DIRTM,FZ_DIRTY	; (a program was over it)
	beq .no
	move.l FZH_DP,d0	; HERE in FZ_DICT..FZ_LIMIT
	cmp.l #FZ_DICT,d0
	bcs .no
	cmp.l #FZ_LIMIT,d0
	bcc .no
	cmp.b d0,d0		; (Z)
.r:	rts
.no:	moveq #1,d0		; (NZ)
	rts

fz_fresh:			; an empty dictionary: the stub and the header at $020000
	lea fzs_start(pc),a0
	lea FZ_IMG,a1
	move.w #(fzs_end-fzs_start)/2-1,d0
.c:	move.w (a0)+,(a1)+
	dbra d0,.c
	move.l fz_ksig1,FZI_SIG1
	move.l fz_ksig2,FZI_SIG2
	clr.l FZ_DIRTY
	move.l #FZ_DICT,FZH_DP
	move.l #fz_lastrom,FZH_LATEST
	clr.l FZI_BOOT
	rts

fz_unsync:			; HERE and the newest word from the image header
	move.l FZH_DP,FZI_DP
	move.l FZH_LATEST,FZI_LATEST
	rts

fz_sync:			; HERE and the newest word to the image header (not in a
	tst.b fv_prog(a4)	; linked program)
	bne .r
	move.l FZI_DP,FZH_DP
	move.l FZI_LATEST,FZH_LATEST
.r:	rts

fz_init:			; the variables, an empty data stack, input from the keyboard
	lea 4(a4),a0		; (everything 0 first, but fv_osp and fv_ovec)
	move.w #(fv_ovec-4)/4-1,d0
.c:	clr.l (a0)+
	dbra d0,.c
	move.l #FZ_DS0,fv_ds0(a4)	; the interactive Forth's stacks (fz_prog: a
	move.l #FZ_DSLIM,fv_dslim(a4)	; program's)
	move.l #FZ_RS0,fv_rs0(a4)
	move.l #FZ_RSLIM,fv_rslim(a4)
	move.l #FZ_LIMIT,fv_htop(a4)	; an empty heap
	move.l #FZ_LIMIT,fv_hbot(a4)
	move.l #FZ_LIMIT-$100,fv_dlim(a4)
	clr.b fv_split(a4)
	move.l fv_ds0(a4),a5
	moveq #0,d7
	moveq #10,d0
	move.l d0,fv_base(a4)
	move.b #13,fv_cr(a4)
	clr.b FZ_LASTF
	moveq #17,d0		; reals: 17 digits
	move.l d0,fv_fdig(a4)
	move.w #$fff,d1		; graphics: the pen white, gradients dithered
	moveq #34,d0		; (GFX_PEN, GFX_DITHER: an error, no system ROM, is ignored)
	jsr $1030
	moveq #1,d1
	moveq #44,d0
	jsr $1030
	bra fz_kbsrc

fz_hook:			; bus error, address error, illegal instruction, zero divide:
	lea 8,a0		; THROWs (BYE puts the vectors back). Bus error, address error, illegal instruction, zero
	lea fv_ovec(a4),a1	; divide: THROWs (BYE puts the vectors back)
	move.l (a0),(a1)+
	move.l #fz_xbus,(a0)+
	move.l (a0),(a1)+
	move.l #fz_xaddr,(a0)+
	move.l (a0),(a1)+
	move.l #fz_xill,(a0)+
	move.l (a0),(a1)+
	move.l #fz_xdiv,(a0)+
	rts

fz_kbsrc:			; input from the keyboard (an empty line)
	clr.l fv_sid(a4)
	clr.l fv_slen(a4)
	clr.l fv_in(a4)
	move.l #FZ_TIB,fv_src(a4)
	rts

fz_vback:			; the exception vectors back as they were
	lea 8,a0
	lea fv_ovec(a4),a1
	move.l (a1)+,(a0)+
	move.l (a1)+,(a0)+
	move.l (a1)+,(a0)+
	move.l (a1)+,(a0)+
	rts

; exceptions while Forth runs: THROWs. The 68000's exception frame is left on the return
; stack, which THROW resets anyway
fz_xbus:
	move.l #-9,d0		; invalid memory address
	bra fz_xthrow
fz_xaddr:
	move.l #-23,d0		; address alignment
	bra fz_xthrow
fz_xill:
	move.l #-9,d0
	bra fz_xthrow
fz_xdiv:
	move.l #-10,d0		; division by zero
fz_xthrow:
	lea FV,a4
	bra fz_throwd0

; ---------------------------------------------------------------- QUIT and the interpreter

fz_quit:			; QUIT: an empty return stack, lines from the keyboard
	move.l fv_rs0(a4),sp
	clr.l fv_hand(a4)
	clr.l fv_state(a4)
	bsr fz_closeinc
	bsr fz_kbsrc
.l:	lea fz_qline(pc),a0
	bsr fz_try
	bra .l

fz_qline:			; read a line, interpret it, then " ok"
	bsr fz_kbsrc
	bsr fz_refill
	bsr fz_interpret
	tst.l fv_state(a4)
	bne .c
	bsr fz_sync
	PSTR <" ok",13>
	rts
.c:	PSTR <" compiled",13>
	rts

fz_closeinc:			; close the files INCLUDE left open (QUIT)
	lea fv_iref(a4),a2
	moveq #2,d2
.l:	move.b (a2),d0
	clr.b (a2)+
	tst.b d0
	beq .n
	bsr fz_close
.n:	dbra d2,.l
	clr.b fv_incd(a4)
	rts

fz_try:				; run the word A0; an error (a THROW nothing CATCHes): print it
	bsr fz_catcha0		; and start again with an empty stack
	move.l d7,d0
	move.l (a5)+,d7
	tst.l d0
	bne fz_error
	rts

fz_interpret:			; interpret the rest of the input line
.l:	bsr fz_pname
	beq .r
	bsr fz_find
	bcs .num
	tst.l fv_state(a4)
	beq .ex
	tst.b d1
	bmi .ex
	bsr fz_compxt		; compiling, and it isn't immediate
	bra .l
.ex:	btst #6,d1
	beq .x1
	tst.l fv_state(a4)
	beq fz_conly
.x1:	jsr (a0)
	cmp.l fv_ds0(a4),a5	; the stacks still in range?
	bhi .under
	cmp.l fv_dslim(a4),a5
	bcs .over
	cmp.l fv_rslim(a4),sp
	bcs .rover
	bra .l
.r:	rts
.under:	THROWN -4
.over:	THROWN -3
.rover:	THROWN -5
.num:	bsr fz_number
	bcs fz_undef
	tst.l fv_state(a4)
	beq .l
	cmp.b #2,d1		; compiling: literals
	beq .dbl
	cmp.b #3,d1
	beq .real
	move.l d7,d0
	move.l (a5)+,d7
	bsr fz_lit
	bra .l
.dbl:	move.l (a5)+,d0		; (the low cell first)
	bsr fz_lit
	move.l d7,d0
	move.l (a5)+,d7
	bsr fz_lit
	bra .l
.real:	bsr fz_flit
	bra .l

fz_undef:			; THROW -13 (the word isn't defined) or -14 (it's compile only),
	moveq #-13,d2		; with the word for the message
	bra fz_undef1
fz_conly:
	moveq #-14,d2
fz_undef1:
	move.l fv_wl(a4),d0
	cmp.l #31,d0
	bls .s
	moveq #31,d0
.s:	lea fv_ewrd(a4),a1
	move.b d0,(a1)+
	move.l fv_wa(a4),a0
	bra .c1
.c:	move.b (a0)+,(a1)+
.c1:	dbra d0,.c
	move.l d2,d0
	bra fz_throwd0

; ---------------------------------------------------------------- parsing

fz_pname:			; A0 = the next name in the input (blank delimited), D0 = its
	move.l fv_slen(a4),d1	; length; >IN goes past it and one delimiter. Z if there's
	move.l fv_in(a4),d0	; none (a character up to $20 is a blank). Keeps D7
	sub.l d0,d1
	bls .none
	move.l fv_src(a4),a0
	add.l d0,a0
.skip:	cmp.b #' ',(a0)
	bhi .word
	addq.l #1,a0
	subq.l #1,d1
	bne .skip
	bra .none
.word:	move.l a0,fv_wa(a4)
.w1:	addq.l #1,a0
	subq.l #1,d1
	beq .e
	cmp.b #' ',(a0)
	bhi .w1
.e:	move.l a0,d0
	sub.l fv_wa(a4),d0
	move.l d0,fv_wl(a4)
	tst.l d1
	beq .e2
	addq.l #1,a0
.e2:	sub.l fv_src(a4),a0
	move.l a0,fv_in(a4)
	move.l fv_wa(a4),a0
	tst.l d0			; (NZ)
	rts
.none:	move.l fv_slen(a4),fv_in(a4)
	moveq #0,d0
	move.l d0,fv_wl(a4)
	rts

fz_parse:			; A0 = the input up to the delimiter D0 (BL: any blank), D0 = its
	move.b d0,fv_dlm(a4)	; length; >IN goes past the delimiter. Keeps D7
	move.l fv_slen(a4),d1
	move.l fv_in(a4),d0
	move.l fv_src(a4),a0
	add.l d0,a0
	sub.l d0,d1
	bhi .s
	move.l fv_slen(a4),fv_in(a4)	; nothing left
	move.l fv_src(a4),a0
	add.l fv_slen(a4),a0
	moveq #0,d0
	rts
.s:	move.l a0,a1
.l:	bsr fz_isdlm
	beq .d
	addq.l #1,a1
	subq.l #1,d1
	bne .l
	move.l a1,d0		; the end and no delimiter
	sub.l a0,d0
	move.l fv_slen(a4),fv_in(a4)
	rts
.d:	move.l a1,d0
	sub.l a0,d0
	addq.l #1,a1
	sub.l fv_src(a4),a1
	move.l a1,fv_in(a4)
	rts

fz_isdlm:			; Z if (A1) is the delimiter fv_dlm (BL: any blank). Keeps all
	move.l d0,-(sp)		; but the flags
	move.b fv_dlm(a4),d0
	cmp.b #' ',d0
	bne .c
	cmp.b #' ',(a1)
	bhi .n
	cmp.b d0,d0
	bra .r
.c:	cmp.b (a1),d0
	bra .r
.n:	moveq #1,d0
.r:	movem.l (sp)+,d0	; (MOVEM keeps the flags)
	rts

fz_skipdlm:			; >IN past the delimiters D0
	move.b d0,fv_dlm(a4)
.l:	move.l fv_in(a4),d1
	cmp.l fv_slen(a4),d1
	bcc .r
	move.l fv_src(a4),a1
	add.l d1,a1
	bsr fz_isdlm
	bne .r
	addq.l #1,fv_in(a4)
	bra .l
.r:	rts

fz_refill:			; the next line of the input: carry set if there isn't one
	move.l fv_sid(a4),d0	; (EVALUATE, the end of a file)
	beq .kb
	cmp.l #-1,d0
	beq .no
	move.l fv_src(a4),a0	; a file: into its line buffer
	move.l #FZ_LNLEN,d1
	bsr fz_rdline
	bcc .ok
	tst.l d0
	beq .no
	bra fz_throwd0		; an error
.ok:	move.l d1,fv_slen(a4)
	clr.l fv_in(a4)
	addq.l #1,fv_line(a4)
	andi.b #$fe,ccr
	rts
.no:	ori.b #1,ccr
	rts
.kb:	move.l d7,-(a5)
	move.l #FZ_TIB,-(a5)
	move.l #FZ_LNLEN-1,d7
	bsr fzx_accept
	move.l d7,fv_slen(a4)
	move.l (a5)+,d7
	move.l #FZ_TIB,fv_src(a4)
	clr.l fv_in(a4)
	andi.b #$fe,ccr
	rts

; ---------------------------------------------------------------- the dictionary

fz_find:			; find the name A0 (length D0, case ignored): carry clear, A0 =
	cmp.l #31,d0		; its xt and D1.B = its flags ($80 immediate, $40 compile
	bhi .no		; only); carry set if it isn't there (A0, D0 kept). Keeps D7
	tst.l d0
	beq .no
	move.l a0,fv_ftmp(a4)
	move.l FZI_LATEST,a1
.lp:	move.l a1,d1
	beq .no
	move.b 4(a1),d1
	and.b #$3f,d1		; (a hidden word's length never matches)
	cmp.b d0,d1
	bne .next
	lea 5(a1),a2
	move.l fv_ftmp(a4),a3
	move.w d0,d2
	subq.w #1,d2
.c:	move.b (a3)+,d3
	cmp.b #'a',d3
	bcs .c1
	cmp.b #'z'+1,d3
	bcc .c1
	sub.b #$20,d3
.c1:	cmp.b (a2)+,d3
	bne .next
	dbra d2,.c
	move.l a2,d2		; found: past the name, even, then the inline length
	addq.l #1,d2
	and.b #$fe,d2
	addq.l #2,d2
	move.l d2,a0
	move.b 4(a1),d1
	and.b #$c0,d1
	andi.b #$fe,ccr
	rts
.next:	move.l (a1),a1
	bra .lp
.no:	move.l fv_ftmp(a4),a0
	ori.b #1,ccr
	rts

fz_xtname:			; A1 = the header of the xt A0 (0 if it isn't a word's)
	move.l FZI_LATEST,a1
.l:	move.l a1,d1
	beq .r
	moveq #0,d1
	move.b 4(a1),d1
	and.b #$1f,d1
	lea 5+1+2(a1,d1.w),a2	; past the name, even, past the inline length
	move.l a2,d1
	and.b #$fe,d1
	cmp.l d1,a0
	beq .r
	move.l (a1),a1
	bra .l
.r:	rts

fz_tick:			; parse a name and find it: A0 = its xt, D1 = its flags. THROW
	bsr fz_pname		; -16 if there's no name, -13 if it isn't defined
	beq fz_noname
	bsr fz_find
	bcs fz_undef
	rts

fz_noname:
	THROWN -16

fz_header:			; a header for the name A0 (length D0), linked in as the newest
	move.b d1,fv_hflg(a4)	; word, with the flags D1 (and an inline length of 0). Keeps D7
	tst.l d0
	beq fz_noname
	cmp.l #31,d0
	bhi .long
	bsr fz_align
	move.l FZI_DP,a1
	move.l a1,fv_hdr(a4)
	move.l FZI_LATEST,(a1)+
	move.b fv_hflg(a4),d1
	or.b d0,d1
	move.b d1,(a1)+
	subq.w #1,d0
.c:	move.b (a0)+,d1
	cmp.b #'a',d1
	bcs .c1
	cmp.b #'z'+1,d1
	bcc .c1
	sub.b #$20,d1
.c1:	move.b d1,(a1)+
	dbra d0,.c
	move.l a1,d0		; even, then the inline length
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,a1
	clr.w (a1)+
	move.l a1,FZI_DP
	bsr fz_room
	move.l fv_hdr(a4),FZI_LATEST
	rts
.long:	THROWN -19

fz_phdr:			; parse a name and make a header for it (flags D1)
	move.b d1,-(sp)
	bsr fz_pname
	move.b (sp)+,d1
	bra fz_header

; ---------------------------------------------------------------- compiling

fz_room:			; THROW -8 if HERE is past the end of the dictionary (fv_dlim:
	move.l a0,-(sp)		; 256 bytes below the heap). Keeps every register
	move.l FZI_DP,a0
	cmpa.l fv_dlim(a4),a0
	movem.l (sp)+,a0	; (the flags kept)
	bcc fz_dfull
	rts
fz_dfull:
	THROWN -8

fz_align:			; HERE even. Keeps every register
	btst #0,FZI_DP+3
	beq .r
	addq.l #1,FZI_DP
.r:	rts

fz_cw:				; compile the 16 bit word D0 (HERE must be even). Keeps all but A0
	move.l FZI_DP,a0
	move.w d0,(a0)+
	move.l a0,FZI_DP
	cmpa.l fv_dlim(a4),a0
	bcc fz_dfull
	rts

fz_cl:				; compile the long D0 (HERE even). Keeps all but A0
	move.l FZI_DP,a0
	move.l d0,(a0)+
	move.l a0,FZI_DP
	cmpa.l fv_dlim(a4),a0
	bcc fz_dfull
	rts

fz_dpa:				; A1 = where the data space's HERE is: FZI_DP, or fv_ddp while
	lea FZI_DP,a1		; TURNKEY compiles (its end is at -4(A1) either way). Keeps all
	tst.b fv_split(a4)	; else
	beq .r
	lea fv_ddp(a4),a1
.r:	rts

fz_dalign:			; the data space's HERE even. Keeps all but A1
	bsr fz_dpa
	btst #0,3(a1)
	beq .r
	addq.l #1,(a1)
.r:	rts

fz_dcl:				; the long D0 into the data space (aligned). Keeps all but A0/A1
	bsr fz_dpa
	move.l (a1),a0
	move.l d0,(a0)+
fz_dend:			; (A0: the data space's new HERE)
	move.l a0,(a1)
	cmpa.l -4(a1),a0
	bcc fz_dfull
	rts

fz_dcw:				; the 16 bit word D0 into the data space (aligned)
	bsr fz_dpa
	move.l (a1),a0
	move.w d0,(a0)+
	bra fz_dend

fz_cjsr:			; compile JSR D0 (the kernel's own: no tail call made of it)
	move.l d0,-(sp)
	move.w #$4eb9,d0
	bsr fz_cw
	move.l (sp)+,d0
	bra fz_cl

fz_lit:				; compile the literal D0: MOVE.L D7,-(A5) then MOVEQ #n,D7 or
	move.l d0,-(sp)		; MOVE.L #n,D7. Keeps D7
	move.l FZI_DP,d0	; (right after another literal: remember them)
	cmp.l fv_llit(a4),d0
	bne .n
	move.l fv_llst2(a4),fv_llst3(a4)
	move.l fv_llst(a4),fv_llst2(a4)
	bra .m
.n:	clr.l fv_llst3(a4)
	clr.l fv_llst2(a4)
.m:	move.l d0,fv_llst(a4)
	move.w #$2b07,d0
	bsr fz_cw
	move.l (sp)+,d0
	move.l d0,d1
	ext.w d1
	ext.l d1
	cmp.l d0,d1
	bne .l
	and.w #$ff,d0
	or.w #$7e00,d0
	bsr fz_cw
	bra .e
.l:	move.l d0,-(sp)
	move.w #$2e3c,d0
	bsr fz_cw
	move.l (sp)+,d0
	bsr fz_cl
.e:	move.l FZI_DP,fv_llit(a4)
	rts

fz_fwd:				; push HERE, and compile a 0 word there (a branch's
	move.l d7,-(a5)		; displacement, to be resolved)
	move.l FZI_DP,d7
	moveq #0,d0
	bra fz_cw

fz_then:			; resolve the forward displacement at TOS to HERE
	move.l d7,a0
	move.l FZI_DP,d0
	move.l d0,fv_lbl(a4)
	sub.l a0,d0
	bsr fz_disp
	move.w d0,(a0)
	move.l (a5)+,d7
	rts

fz_back:			; compile a displacement back to the address D0
	move.l FZI_DP,d1
	sub.l d1,d0
	bsr fz_disp
	bra fz_cw

fz_disp:			; THROW if D0 doesn't fit a branch's 16 bits
	move.w d0,d1
	ext.l d1
	cmp.l d0,d1
	bne .big
	rts
.big:	THROWN -258		; (a definition too long for a branch)

fz_atlit:			; Z if the last thing compiled is a literal (and nothing jumps
	move.l FZI_DP,d0	; to HERE). Keeps all but D0
	cmp.l fv_llit(a4),d0
	bne .r
	cmp.l fv_lbl(a4),d0
	beq .n
	cmp.b d0,d0
.r:	rts
.n:	moveq #1,d0
	rts

fz_unlit:			; take the literal back out: D0 = its value, HERE back
	move.l fv_llst(a4),a0
	move.l a0,FZI_DP
fz_litv:			; the value of the literal code at A0: D0
	cmp.w #$2e3c,2(a0)	; MOVE.L #n,D7 or MOVEQ #n,D7
	bne .q
	move.l 4(a0),d0
	rts
.q:	move.b 3(a0),d0
	ext.w d0
	ext.l d0
	rts

fz_compxt:			; COMPILE, the xt A0: copy its code (an inline word), or a
	movem.l d1-d3/a1,-(sp)	; JSR/BSR. Keeps D7. After a literal, @ ! + - become one
	bsr fz_atlit		; instruction, F@ F! four. Words in fz_fold1 after a
	bne .np			; literal, fz_fold2 after two, are worked out now (constant
	move.l fv_llst2(a4),d1	; folding): the word runs, and its answer is the literal.
	beq .f1			; Two literals then ! store the one in the other
	cmp.l fv_lbl(a4),d1
	blo .f1
	lea fz_fold2(pc),a1
	bsr fz_inlist
	beq .fold2
	cmp.l #fzx_store,a0
	beq .lstore
.f1:	lea fz_fold1(pc),a1
	bsr fz_inlist
	beq .fold1
	cmp.l #fzx_fetch,a0
	beq .pfetch
	cmp.l #fzx_store,a0
	beq .pstore
	cmp.l #fzx_plus,a0
	beq .pplus
	cmp.l #fzx_minus,a0
	beq .pminus
	cmp.l #fzx_ffetch,a0
	beq .pffetch
	cmp.l #fzx_fstore,a0
	beq .pfstore
	cmp.l #fzx_splus,a0
	beq .psplus
	cmp.l #fzx_sminus,a0
	beq .psminus
.np:	move.w -2(a0),d1	; the inline length
	beq .call
	cmp.w #$2b07,(a0)	; a constant, a variable (MOVE.L D7,-(A5) MOVE.L #n,D7):
	bne .copy		; a literal
	cmp.w #$2e3c,2(a0)
	bne .copy
	cmp.w #8,d1
	bne .copy
	move.l 4(a0),d0
	bsr fz_lit
	bra .x
.copy:	move.l FZI_DP,a1
	move.l a1,fv_lcpy(a4)
	move.l a0,fv_lcxt(a4)
	lsr.w #1,d1
	subq.w #1,d1
.c:	move.w (a0)+,(a1)+
	dbra d1,.c
	move.l a1,FZI_DP
	bsr fz_room
	bra .x
.call:	move.l FZI_DP,a1
	move.l a1,fv_lcall(a4)
	move.l a0,d0		; near enough for a BSR.W?
	sub.l a1,d0
	subq.l #2,d0
	move.w d0,d1
	ext.l d1
	cmp.l d0,d1
	bne .jsr
	move.l d0,-(sp)
	move.w #$6100,d0
	bsr fz_cw
	move.l (sp)+,d0
	bsr fz_cw
	bra .x
.jsr:	move.l a0,-(sp)
	move.w #$4eb9,d0
	bsr fz_cw
	move.l (sp)+,d0
	bsr fz_cl
	bra .x
.pfetch:			; n @  ->  MOVE.L D7,-(A5) MOVE.L n,D7
	bsr fz_unlit
	move.l d0,-(sp)
	move.w #$2b07,d0
	bsr fz_cw
	move.w #$2e39,d0
	bsr fz_cw
	move.l (sp)+,d0
	bsr fz_cl
	bra .pend
.pstore:			; n !  ->  MOVE.L D7,n  MOVE.L (A5)+,D7
	bsr fz_unlit
	move.l d0,-(sp)
	move.w #$23c7,d0
	bsr fz_cw
	move.l (sp)+,d0
	bsr fz_cl
	move.w #$2e1d,d0
	bsr fz_cw
	bra .pend
.pplus:				; n +  ->  ADDQ.L #n,D7 or ADD.L #n,D7
	bsr fz_unlit
	bsr fz_caddi
	bra .pend
.pminus:			; n -  ->  SUBQ.L #n,D7 or SUB.L #n,D7 (n itself in the code,
	bsr fz_unlit		; not -n: TURNKEY finds an address in it)
	cmp.l #8,d0
	bgt .pm1
	cmp.l #-8,d0
	blt .pm1
	neg.l d0
	bsr fz_caddi
	bra .pend
.pm1:	move.l d0,-(sp)		; SUBI.L #n,D7
	move.w #$0487,d0
	bsr fz_cw
	move.l (sp)+,d0
	bsr fz_cl
	bra .pend
.pffetch:			; n F@  ->  MOVE.L D7,-(A5) MOVE.L n+8,-(A5) MOVE.L n+4,-(A5)
	bsr fz_unlit		;           MOVE.L n,D7
	move.l d0,d2
	move.w #$2b07,d0
	bsr fz_cw
	move.w #$2b39,d0
	bsr fz_cw
	move.l d2,d0
	addq.l #8,d0
	bsr fz_cl
	move.w #$2b39,d0
	bsr fz_cw
	move.l d2,d0
	addq.l #4,d0
	bsr fz_cl
	move.w #$2e39,d0
	bsr fz_cw
	move.l d2,d0
	bsr fz_cl
	bsr fz_room
	bra .pend
.pfstore:			; n F!  ->  MOVE.L D7,n MOVE.L (A5)+,n+4 MOVE.L (A5)+,n+8
	bsr fz_unlit		;           MOVE.L (A5)+,D7
	move.l d0,d2
	move.w #$23c7,d0
	bsr fz_cw
	move.l d2,d0
	bsr fz_cl
	move.w #$23dd,d0
	bsr fz_cw
	move.l d2,d0
	addq.l #4,d0
	bsr fz_cl
	move.w #$23dd,d0
	bsr fz_cw
	move.l d2,d0
	addq.l #8,d0
	bsr fz_cl
	move.w #$2e1d,d0
	bsr fz_cw
	bsr fz_room
	bra .pend
.psplus:			; n S+  ->  ADDI.W #n,D7  ANDI.L #$FFFF,D7
	move.w #$0647,d1
	bra .ps
.psminus:			; n S-  ->  SUBI.W #n,D7  ANDI.L #$FFFF,D7
	move.w #$0447,d1
.ps:	bsr fz_unlit
	move.l d0,d2
	move.w d1,d0
	bsr fz_cw
	move.w d2,d0
	bsr fz_cw
	move.w #$0287,d0
	bsr fz_cw
	move.l #$ffff,d0
	bsr fz_cl
	bra .pend
.fold2:				; n1 n2 op  ->  the literal n3
	move.l a0,a1
	move.l fv_llst2(a4),a0
	bsr fz_litv
	move.l d0,d2
	move.l fv_llst(a4),a0
	bsr fz_litv
	move.l d7,-(a5)
	move.l d2,-(a5)
	move.l d0,d7
	jsr (a1)
	move.l d7,d0
	move.l (a5)+,d7
	move.l fv_llst2(a4),a0
	move.l a0,FZI_DP
	clr.l fv_llit(a4)
	move.l fv_llst3(a4),d1	; (still after the one before them)
	beq .f2n
	move.l a0,fv_llit(a4)
	move.l d1,fv_llst(a4)
	clr.l fv_llst2(a4)
.f2n:	bsr fz_lit
	bra .x
.fold1:				; n1 op  ->  the literal n2 (still after the one before it)
	move.l a0,a1
	move.l fv_llst(a4),a0
	bsr fz_litv
	move.l d7,-(a5)
	move.l d0,d7
	jsr (a1)
	move.l d7,d0
	move.l (a5)+,d7
	move.l fv_llst(a4),a0
	move.l a0,FZI_DP
	clr.l fv_llit(a4)
	move.l fv_llst2(a4),d1
	beq .f1n
	move.l a0,fv_llit(a4)
	move.l d1,fv_llst(a4)
	move.l fv_llst3(a4),fv_llst2(a4)
.f1n:	bsr fz_lit
	bra .x
.lstore:			; n1 n2 !  ->  MOVE.L #n1,n2
	move.l fv_llst2(a4),a0
	bsr fz_litv
	move.l d0,d2
	move.l fv_llst(a4),a0
	bsr fz_litv
	move.l d0,d3
	move.l fv_llst2(a4),FZI_DP
	move.w #$23fc,d0
	bsr fz_cw
	move.l d2,d0
	bsr fz_cl
	move.l d3,d0
	bsr fz_cl
	bsr fz_room
.pend:	clr.l fv_llit(a4)
.x:	movem.l (sp)+,d1-d3/a1
	rts

fz_inlist:			; Z if A0 is in the list at A1 (longs, 0 ends it)
	move.l (a1)+,d0
	beq .n
	cmp.l d0,a0
	bne fz_inlist
	rts
.n:	moveq #1,d0
	rts

fz_fold2:			; ( n1 n2 -- n3 ) words with nothing but the answer
	dc.l fzx_plus,fzx_minus,fzx_star,fzx_and,fzx_or,fzx_xor,fzx_lshift,fzx_rshift
	dc.l fzx_eq,fzx_ne,fzx_less,fzx_greater,fzx_uless,fzx_ugreater,fzx_min,fzx_max
	dc.l fzx_splus,fzx_sminus,fzx_sstar,0
fz_fold1:			; ( n1 -- n2 )
	dc.l fzx_negate,fzx_invert,fzx_1plus,fzx_1minus,fzx_2star,fzx_2slash,fzx_cells
	dc.l fzx_cellp,fzx_abs,fzx_zeq,fzx_zne,fzx_zless,fzx_zgreater,fzx_snegate,fzx_s1plus
	dc.l fzx_s1minus,0

fz_caddi:			; compile D7 += D0
	tst.l d0
	beq .r
	cmp.l #8,d0		; (signed: 1-8 ADDQ, -8..-1 SUBQ, else ADD.L)
	bgt .g
	tst.l d0
	bmi .n
	and.w #7,d0		; ADDQ.L #1-8,D7
	lsl.w #8,d0
	add.w d0,d0
	or.w #$5087,d0
	bra fz_cw
.n:	cmp.l #-8,d0
	blt .g
	neg.l d0		; SUBQ.L #1-8,D7
	and.w #7,d0
	lsl.w #8,d0
	add.w d0,d0
	or.w #$5187,d0
	bra fz_cw
.g:	move.l d0,-(sp)		; ADD.L #n,D7
	move.w #$0687,d0
	bsr fz_cw
	move.l (sp)+,d0
	bra fz_cl
.r:	rts

fz_cret:			; compile EXIT: an RTS, and a JSR/BSR just before it becomes a
	move.l FZI_DP,a0	; JMP/BRA (a tail call)
	move.l fv_lcall(a4),a1
	cmp.w #$6100,(a1)
	bne .j
	lea 4(a1),a2
	cmp.l a2,a0
	bne .x
	move.w #$6000,(a1)
	bra .x
.j:	lea 6(a1),a2
	cmp.l a2,a0
	bne .x
	cmp.w #$4eb9,(a1)
	bne .x
	move.w #$4ef9,(a1)
.x:	move.w #$4e75,d0
	bra fz_cw

fz_startdef:			; start compiling a definition
	clr.l fv_lcall(a4)
	clr.l fv_llit(a4)
	clr.l fv_lbl(a4)
	clr.l fv_leave(a4)
	clr.l fv_lcpy(a4)
	move.l a5,fv_csp(a4)
	move.l #-1,fv_state(a4)
	rts

fz_savedef:			; remember HERE and the newest word (an error takes the definition
	move.l FZI_DP,fv_lstart(a4)	; out again)
	move.l FZI_LATEST,fv_lprev(a4)
	rts

; ---------------------------------------------------------------- numbers

fz_number:			; convert the name A0 (length D0): carry clear and the number
	move.l a0,fv_tmp2(a4)	; pushed, D1 = 1 (a single), 2 (a double) or 3 (a real);
	move.l d0,fv_tmp3(a4)	; carry set if it isn't a number. Prefixes: $ hex, # decimal,
	move.l d0,d2		; % binary; 'c' is a character. Suffixes: a point (a double),
	beq .fail		; U (unsigned single), L (double), UL or LU (unsigned double);
	move.l fv_base(a4),d5	; R or an E exponent make it a real (fz_realnum)
	cmp.l #3,d2
	bne .pfx
	cmp.b #$27,(a0)
	bne .pfx
	cmp.b #$27,2(a0)
	bne .pfx
	moveq #0,d4
	move.b 1(a0),d4
	moveq #0,d3
	moveq #0,d6
	bra .end
.pfx:	move.b (a0),d1
	moveq #16,d0
	cmp.b #'$',d1
	beq .p1
	moveq #10,d0
	cmp.b #'#',d1
	beq .p1
	moveq #2,d0
	cmp.b #'%',d1
	bne .sg
.p1:	move.l d0,d5
	addq.l #1,a0
	subq.l #1,d2
	beq .fail
.sg:	moveq #0,d6		; D6: bit 0 minus, 1 double, 2 digits, 3 overflow, 4 U, 5 L, 6 S
	moveq #0,d3
	moveq #0,d4
	cmp.b #'-',(a0)
	bne .sf
	bset #0,d6
	addq.l #1,a0
	subq.l #1,d2
	beq .fail
.sf:	move.b -1(a0,d2.l),d0	; S alone: a short (a cell that fits 16 bits)
	and.b #$df,d0
	cmp.b #'S',d0
	bne .sf2
	bsr .sdig
	bcc .sf2
	bset #6,d6
	subq.l #1,d2
	beq .fail
	bra .lp
.sf2:	moveq #1,d1		; the suffixes: up to two of U and L at the end, each not a
.s1:	move.b -1(a0,d2.l),d0	; digit in the base
	and.b #$df,d0
	cmp.b #'U',d0
	bne .s2
	bsr .sdig
	bcc .lp
	bset #4,d6
	bne .fail
	bra .s3
.s2:	cmp.b #'L',d0
	bne .lp
	bsr .sdig
	bcc .lp
	bset #5,d6
	bne .fail
.s3:	subq.l #1,d2
	beq .fail
	dbra d1,.s1
.lp:	move.b (a0),d0
	cmp.b #'.',d0
	bne .dg
	cmp.l #1,d2		; a point: only at the end, and no suffix
	bne .fail
	move.b d6,d0
	and.b #$70,d0
	bne .fail
	bset #1,d6
	bra .chk
.dg:	bsr fz_digit
	bcs .fail
	bsr fz_accmul
	bcc .d1
	bset #3,d6
.d1:	bset #2,d6
	addq.l #1,a0
	subq.l #1,d2
	bne .lp
.chk:	btst #2,d6
	beq .fail
	btst #6,d6		; S: -32768 to 65535
	beq .c0
	btst #3,d6
	bne .bad
	tst.l d3
	bne .bad
	cmp.l #$10000,d4
	bcc .bad
	btst #0,d6
	beq .end
	cmp.l #$8000,d4
	bhi .bad
	neg.w d4		; (minus: a short is 16 bits, the high 16 bits 0)
	and.l #$ffff,d4
	bclr #0,d6
	bra .end
.c0:	btst #4,d6		; unsigned: no minus, no overflow
	beq .c1
	btst #0,d6
	bne .bad
	btst #3,d6
	bne .bad
	btst #5,d6
	bne .c2
	tst.l d3		; U: it fits 32 bits
	bne .bad
	bra .end
.c1:	btst #5,d6		; L: no overflow, and in the signed range
	beq .end
	btst #3,d6
	bne .bad
	tst.l d3
	bpl .c2
	btst #0,d6		; (-2^63 is the only one with the top bit set)
	beq .bad
	cmp.l #$80000000,d3
	bne .bad
	tst.l d4
	bne .bad
.c2:	bset #1,d6		; U L: a double
.end:	btst #0,d6		; the sign
	beq .e1
	neg.l d4
	negx.l d3
.e1:	move.l d7,-(a5)
	move.l d4,d7
	moveq #1,d1
	btst #1,d6
	beq .ok
	move.l d7,-(a5)
	move.l d3,d7
	moveq #2,d1
.ok:	andi.b #$fe,ccr
	rts
.sdig:	movem.l d0/d1,-(sp)	; carry set if the suffix letter D0 isn't a digit in the base
	bsr fz_digit
	movem.l (sp)+,d0/d1
	rts
.bad:	THROWN -24		; a number, but out of its type's range
.fail:	move.l fv_tmp2(a4),a0	; a real, then?
	move.l fv_tmp3(a4),d0
	bra fz_realnum

fz_digit:			; D0 = the digit D0.B's value in the base D5 (carry: not one)
	and.l #$ff,d0
	sub.b #'0',d0
	bcs .r
	cmp.b #10,d0
	bcs .b
	sub.b #'A'-'0',d0
	bcs .r
	cmp.b #26,d0
	bcs .a
	sub.b #'a'-'A',d0
	bcs .r
	cmp.b #26,d0
	bcc .no
.a:	add.b #10,d0
.b:	cmp.l d5,d0		; (carry if it's below the base)
	bcc .no
	andi.b #$fe,ccr
.r:	rts
.no:	ori.b #1,ccr
	rts

fz_accmul:			; D3:D4 = D3:D4 * D5 + D0 (64 bits). Carry set if it overflowed
	movem.l d0-d2/d6,-(sp)	; 64 bits. Keeps the rest
	moveq #0,d6
	move.l d4,d0
	move.l d5,d1
	bsr fz_umul		; D0:D1 = low * base
	move.l d1,d4
	move.l d0,d2
	move.l d3,d0
	move.l d5,d1
	bsr fz_umul		; D0:D1 = high * base
	tst.l d0
	sne d6
	add.l d2,d1
	bcc .1
	st d6
.1:	move.l d1,d3
	move.l (sp),d0
	add.l d0,d4
	moveq #0,d0
	addx.l d0,d3
	bcc .2
	st d6
.2:	tst.b d6
	movem.l (sp)+,d0-d2/d6	; (MOVEM keeps the flags)
	beq .r
	ori.b #1,ccr
	rts
.r:	andi.b #$fe,ccr
	rts

fz_umul:			; D0:D1 = D0 * D1 (unsigned 64 bit product: D0 high). Keeps the rest
	movem.l d2-d4,-(sp)
	move.l d0,d2
	move.l d1,d3
	move.w d2,d4
	mulu d3,d4		; al*bl
	move.l d2,d0
	swap d0
	mulu d3,d0		; ah*bl
	swap d3
	move.w d2,d1
	mulu d3,d1		; al*bh
	swap d2
	mulu d2,d3		; ah*bh
	add.l d1,d0		; the middle (it can carry)
	bcc .n
	add.l #$10000,d3
.n:	move.l d0,d1
	swap d1
	clr.w d1
	clr.w d0
	swap d0
	add.l d1,d4
	addx.l d0,d3
	move.l d3,d0
	move.l d4,d1
	movem.l (sp)+,d2-d4
	rts

fz_smul:			; D0:D1 = D0 * D1, signed
	movem.l d2-d3,-(sp)
	move.l d0,d2
	move.l d1,d3
	bsr fz_umul
	tst.l d2		; (a negative factor: take the other one off the high part)
	bpl .1
	sub.l d3,d0
.1:	tst.l d3
	bpl .2
	sub.l d2,d0
.2:	movem.l (sp)+,d2-d3
	rts

fz_udiv:			; D0:D1 / D2 (unsigned, D0 the high part): D1 = the quotient,
	tst.l d2		; D0 = the remainder. Carry set if it overflows (or D2 = 0)
	beq .ov
	cmp.l d2,d0
	bcc .ov
	move.l d3,-(sp)
	moveq #31,d3
.l:	add.l d1,d1
	addx.l d0,d0
	bcs .big
	cmp.l d2,d0
	bcs .n
.big:	sub.l d2,d0
	addq.l #1,d1
.n:	dbra d3,.l
	move.l (sp)+,d3
	andi.b #$fe,ccr
	rts
.ov:	ori.b #1,ccr
	rts

fz_sdiv:			; D0:D1 / D2, signed and symmetric: D1 = the quotient, D0 = the
	movem.l d3-d4,-(sp)	; remainder (the dividend's sign). THROW -10 for 0, -11 if
	move.l d0,d3		; the quotient doesn't fit
	move.l d0,d4
	eor.l d2,d4
	tst.l d0
	bpl .1
	neg.l d1
	negx.l d0
.1:	tst.l d2
	bpl .2
	neg.l d2
.2:	bsr fz_udiv
	bcs .ov
	tst.l d4
	bpl .3
	neg.l d1
.3:	tst.l d3
	bpl .4
	neg.l d0
.4:	movem.l (sp)+,d3-d4
	rts
.ov:	tst.l d2
	beq fz_div0
	THROWN -11
fz_div0:
	THROWN -10

fz_fdiv:			; D0:D1 / D2, floored: D1 = the quotient, D0 = the remainder
	move.l d2,-(sp)
	bsr fz_sdiv
	move.l (sp)+,d2
	tst.l d0
	beq .r
	move.l d0,-(sp)
	eor.l d2,(sp)+		; (remainder and divisor of different signs: one down)
	bpl .r
	subq.l #1,d1
	add.l d2,d0
.r:	rts

fz_hold:			; put the character D0 in front of the pictured number
	move.l fv_hld(a4),a0
	move.b d0,-(a0)
	move.l a0,fv_hld(a4)
	rts

; ---------------------------------------------------------------- CATCH and THROW

fz_error:			; print the message for the error D0, and start again: an empty
	move.l d0,-(sp)		; data stack, interpreting, the keyboard. A definition being
	tst.l fv_state(a4)	; compiled is taken out
	beq .1
	move.l fv_lstart(a4),FZI_DP
	move.l fv_lprev(a4),FZI_LATEST
.1:	cmp.b #8,IO_VIDMODE	; a graphics mode: back to text (as BASIC does)
	bcc .t
	moveq #9,d0
	bsr fz_setmode
	clr.b IO+$18		; (IO_VIEWPAGE, IO_DRAWPAGE)
	clr.b IO+$19
.t:	move.l (sp)+,d0
	bsr fz_pmsg
	move.l fv_eline(a4),d0	; in a file: the line
	beq .2
	PSTR <"Line ">
	move.l d7,-(a5)
	move.l d0,d7
	bsr fz_fmtu
	bsr fzx_type
	PSTR <":",13>
	move.l d7,-(a5)
	move.l fv_elsrc(a4),d7
	move.l d7,-(a5)
	move.l fv_ellen(a4),d7
	bsr fzx_type
	bsr fz_crx
.2:	move.l fv_ds0(a4),a5
	moveq #0,d7
	clr.l fv_state(a4)
	clr.l fv_eline(a4)
	clr.l fv_hand(a4)
	bra fz_kbsrc

fz_crx:				; a return. Keeps every register
	move.l d0,-(sp)
	moveq #13,d0
	bsr putc
	move.l (sp)+,d0
	rts

fz_pmsg:			; print the message for the error D0 (and a return)
	cmp.l #-1,d0
	beq .r		; ABORT: none
	cmp.l #-2,d0
	bne .1
	move.l fv_abqa(a4),a0	; ABORT": its own
	moveq #0,d0
	move.b (a0)+,d0
	bsr fz_ptype
	bra fz_crx
.1:	cmp.l #-13,d0
	bne .2
	bsr .w
	PSTR <" ?",13>
.r:	rts
.2:	cmp.l #-14,d0
	bne .3
	bsr .w
	PSTR <" is compile only",13>
	rts
.3:	move.l d0,d2
	tst.l d0		; 1-255: an MLI error
	ble .t
	cmp.l #255,d0
	bhi .t
	PSTR <"MLI error $">
	bsr phex8
.t:	lea fz_msgs(pc),a0	; the table
.4:	move.w (a0)+,d1
	beq .n
	ext.l d1
	cmp.l d1,d2
	beq .5
.6:	tst.b (a0)+		; (past its text)
	bne .6
	move.l a0,d1
	addq.l #1,d1
	and.b #$fe,d1
	move.l d1,a0
	bra .4
.5:	tst.l d2
	bmi .7
	moveq #' ',d0
	bsr putc
.7:	bsr puts
	bra fz_crx
.n:	tst.l d2		; not in the table
	bgt fz_crx
	PSTR <"Error ">
	move.l d7,-(a5)
	move.l d2,d7
	bsr fzx_dot
	bra fz_crx
.w:	lea fv_ewrd(a4),a0
	moveq #0,d0
	move.b (a0)+,d0
fz_ptype:			; print D0 characters at A0
	tst.l d0
	beq .r
	subq.l #1,d0
.l:	move.l d0,-(sp)
	move.b (a0)+,d0
	bsr putc
	move.l (sp)+,d0
	dbra d0,.l
	sub.l #$10000,d0	; (more than 65536)
	bpl .l
.r:	rts

MSG	macro
	dc.w \1
	dc.b \2,0
	even
	endm

fz_msgs:
	MSG -3,"Stack overflow"
	MSG -4,"Stack underflow"
	MSG -5,"Return stack overflow"
	MSG -8,"Dictionary full"
	MSG -9,"Invalid memory address"
	MSG -10,"Division by zero"
	MSG -11,"Result out of range"
	MSG -16,"Name expected"
	MSG -19,"Name too long"
	MSG -21,"DEFER not set"
	MSG -22,"Control structures don't match"
	MSG -23,"Address alignment"
	MSG -24,"Invalid number"
	MSG -28,"User interrupt"
	MSG -32,"Not a VALUE or a DEFER"
	MSG -42,"Real division by zero"
	MSG -43,"Real result out of range"
	MSG -46,"Invalid real"
	MSG -256,"INCLUDE nested too deep"
	MSG -258,"Definition too long"
	MSG -260,"Not in a graphics mode"
	MSG $27,"(I/O error)"
	MSG $28,"(no device)"
	MSG $2b,"(write protected)"
	MSG $40,"(bad pathname)"
	MSG $42,"(too many files open)"
	MSG $43,"(not an open file)"
	MSG $44,"(path not found)"
	MSG $45,"(volume not found)"
	MSG $46,"(file not found)"
	MSG $47,"(duplicate name)"
	MSG $48,"(disk full)"
	MSG $49,"(directory full)"
	MSG $4a,"(not that kind of file)"
	MSG $4b,"(unsupported storage type)"
	MSG $4c,"(end of file)"
	MSG $4d,"(position out of range)"
	MSG $4e,"(locked)"
	MSG $50,"(file is open)"
	MSG $53,"(invalid parameter)"
	MSG $56,"(bad buffer address)"
	dc.w 0

fz_pstr:			; print the zero terminated string after the call. Keeps every
	movem.l d0/a0,-(sp)	; register
	move.l 8(sp),a0
.l:	move.b (a0)+,d0
	beq .e
	bsr putc
	bra .l
.e:	move.l a0,d0
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,8(sp)
	movem.l (sp)+,d0/a0
	rts

; ---------------------------------------------------------------- the console

putc:				; print D0.B. Keeps every register
	move.b d0,IO_CON_CHAROUT
	move.b d0,IO_CON_REGISTER
	rts

puts:				; print the zero terminated string A0 (A0 ends past it)
	move.l d0,-(sp)
.l:	move.b (a0)+,d0
	beq .e
	bsr putc
	bra .l
.e:	move.l (sp)+,d0
	rts

getc:				; D0 = the next key (waiting for one)
	tst.b IO_KEYQ_SIZE
	beq getc
	moveq #0,d0
	move.b IO_KEYQ_WAITING,d0
	move.b d0,IO_KEYQ_DEQUEUE
	rts

phex8:				; print D0.B in hex. Keeps every register
	move.l d0,-(sp)
	lsr.b #4,d0
	bsr .n
	move.l (sp),d0
	bsr .n
	move.l (sp)+,d0
	rts
.n:	and.b #$0f,d0
	add.b #'0',d0
	cmp.b #'9'+1,d0
	bcs .p
	addq.b #7,d0
.p:	bra putc

phex24:				; print D0's low 24 bits in hex. Keeps every register
	move.l d0,-(sp)
	swap d0
	bsr phex8
	move.l (sp),d0
	lsr.w #8,d0
	bsr phex8
	move.l (sp),d0
	bsr phex8
	move.l (sp)+,d0
	rts

fz_setmode:			; video mode D0, the cursor to the top left, a clear screen
	move.b d0,IO_VIDMODE
	clr.b IO_CON_CURSORH
	clr.b IO_CON_CURSORV
	move.b #' ',IO_CON_CHAROUT
	move.b d0,IO_CON_CLS
	rts

; ---------------------------------------------------------------- files (the MLI)

fz_mli:				; the MLI call D0.B, with fv_parm: D0 = the error (0: none),
	movem.l d6/a6,-(sp)	; carry set if there is one. Keeps the rest
	move.b d0,d6
	lea fv_parm(a4),a6
	jsr MLIVEC
	movem.l (sp)+,d6/a6
	rts

fz_p24:				; the 24 bit little endian number D0 at (A1). Keeps the rest
	move.l d0,-(sp)
	move.b d0,(a1)
	lsr.l #8,d0
	move.b d0,1(a1)
	lsr.l #8,d0
	move.b d0,2(a1)
	move.l (sp)+,d0
	rts

fz_g24:				; D0 = the 24 bit little endian number at (A1)
	moveq #0,d0
	move.b 2(a1),d0
	lsl.l #8,d0
	move.b 1(a1),d0
	lsl.l #8,d0
	move.b (a1),d0
	rts

fz_ppath:			; fv_parm+1 = FZ_PATH (a 24 bit pointer)
	lea fv_parm+1(a4),a1
	move.l #FZ_PATH,d0
	bra fz_p24

fz_open:			; OPEN the file FZ_PATH, in a free I/O buffer: D0 = its reference
	lea fv_bufs(a4),a2	; number (the fileid), or carry set and D0 = the error
	moveq #0,d1
.l:	tst.b (a2,d1.w)
	beq .f
	addq.w #1,d1
	cmp.w #3,d1
	bcs .l
	moveq #$42,d0
	ori.b #1,ccr
	rts
.f:	move.b #3,fv_parm(a4)
	bsr fz_ppath
	move.l d1,d0
	moveq #10,d2
	lsl.l d2,d0
	add.l #FZ_IOB,d0
	lea fv_parm+4(a4),a1
	bsr fz_p24
	moveq #-$38,d0		; ($C8)
	bsr fz_mli
	bcs .r
	moveq #0,d0
	move.b fv_parm+7(a4),d0
	move.b d0,(a2,d1.w)
	andi.b #$fe,ccr
.r:	rts

fz_close:			; CLOSE the file D0, and free its I/O buffer: D0 = the error,
	move.b d0,fv_parm+1(a4)	; carry
	lea fv_bufs(a4),a1
	moveq #2,d1
.l:	cmp.b (a1),d0
	bne .n
	clr.b (a1)
.n:	addq.l #1,a1
	dbra d1,.l
	move.b #1,fv_parm(a4)
	moveq #-$34,d0		; ($CC)
	bra fz_mli

fz_rw:				; READ (D0 = $CA) or WRITE ($CB) D1 bytes (up to 65535) at A0, the
	move.b #4,fv_parm(a4)	; file fv_rref: D1 = the bytes moved, carry and D0 = the error
	move.b fv_rref(a4),fv_parm+1(a4)
	move.l d0,-(sp)
	move.l a0,d0
	lea fv_parm+2(a4),a1
	bsr fz_p24
	move.b d1,fv_parm+5(a4)
	lsr.w #8,d1
	move.b d1,fv_parm+6(a4)
	clr.b fv_parm+7(a4)
	clr.b fv_parm+8(a4)
	move.l (sp)+,d0
	bsr fz_mli
	moveq #0,d1
	move.b fv_parm+8(a4),d1
	lsl.w #8,d1
	move.b fv_parm+7(a4),d1
	tst.b d0		; (the flags again)
	beq .ok
	ori.b #1,ccr
	rts
.ok:	andi.b #$fe,ccr
	rts

fz_rwall:			; READ or WRITE (D0) D1 bytes at A0, any number: D1 = the bytes
	movem.l d2-d4/a2,-(sp)	; moved, carry and D0 = the error
	move.l d0,d2
	move.l d1,d3		; the bytes to go
	moveq #0,d4		; and moved
	move.l a0,a2
.l:	tst.l d3
	beq .ok
	move.l d3,d1
	cmp.l #$8000,d1
	bls .1
	move.l #$8000,d1
.1:	move.l d2,d0
	move.l a2,a0
	bsr fz_rw
	bcs .er
	add.l d1,d4
	add.l d1,a2
	sub.l d1,d3
	cmp.l #$8000,d1		; a short read: the end of the file
	bcs .ok
	bra .l
.ok:	move.l d4,d1
	moveq #0,d0
	movem.l (sp)+,d2-d4/a2
	rts
.er:	add.l d1,d4
	move.l d4,d1
	movem.l (sp)+,d2-d4/a2
	ori.b #1,ccr
	rts

fz_mark:			; GET_MARK (D0 = $CF) or SET_MARK ($CE) of the file fv_rref
	move.b #2,fv_parm(a4)
	move.b fv_rref(a4),fv_parm+1(a4)
	bra fz_mli

fz_rdline:			; read a line of the file D0 into A0, at most D1 characters: D1 =
	move.b d0,fv_rref(a4)	; its length (without the line end), carry clear. At the end
	move.l a0,fv_rbuf(a4)	; of the file: carry set, D0 = 0. An error: carry, D0 = it.
	move.l d1,fv_rmax(a4)	; A line ends with a return, a line feed (Unix) or both (DOS):
	moveq #-$36,d0		; it reads a block, finds the end, and sets the mark back to
	bsr fz_rw		; just after it ($CA: READ)
	bcc .1
	cmp.b #$4c,d0
	beq .eof
	ori.b #1,ccr
	rts
.1:	tst.l d1
	bne .2
.eof:	moveq #0,d0		; the end of the file
	ori.b #1,ccr
	rts
.2:	move.l fv_rbuf(a4),a0	; A0: the scan, D2: the bytes left, D1: the line's length
	move.l d1,d2
	moveq #0,d1
.3:	move.b (a0)+,d0
	cmp.b #13,d0
	beq .cr
	cmp.b #10,d0
	beq .lf
	addq.l #1,d1
	subq.l #1,d2
	bne .3
	andi.b #$fe,ccr		; no line end: all of it
	rts
.cr:	subq.l #1,d2		; a return: a line feed after it goes too
	beq .pk		; the return ended the block: look at the next byte
	cmp.b #10,(a0)
	bne .bk
	subq.l #1,d2
	bra .bk
.lf:	subq.l #1,d2
.bk:	tst.l d2		; give the D2 bytes after the line end back to the file
	beq .ok
	move.l d1,-(sp)
	moveq #-$31,d0		; ($CF: GET_MARK)
	bsr fz_mark
	bcs .er
	lea fv_parm+2(a4),a1
	bsr fz_g24
	sub.l d2,d0
	bsr fz_p24
	moveq #-$32,d0		; ($CE: SET_MARK)
	bsr fz_mark
.er:	movem.l (sp)+,d1	; (the flags stay)
	rts
.ok:	andi.b #$fe,ccr
	rts
.pk:	move.l d1,-(sp)		; a line feed next? (READ one byte)
	clr.w -(sp)
	move.l sp,a0
	moveq #1,d1
	moveq #-$36,d0
	bsr fz_rw
	scs d2
	move.w (sp)+,d0
	move.l (sp)+,d1
	tst.b d2
	bne .ok		; nothing more (or an error the next read reports)
	lsr.w #8,d0
	cmp.b #10,d0
	beq .ok		; a line feed: it's gone
	moveq #1,d2
	bra .bk

fz_setpath:			; the pathname A0 (length D0) to the counted FZ_PATH (A1 there:
	lea FZ_PATH,a1		; fz_setp2)
fz_setp2:
	cmp.l #79,d0
	bls .1
	moveq #79,d0
.1:	move.b d0,(a1)+
	bra .c1
.c:	move.b (a0)+,(a1)+
.c1:	dbra d0,.c
	rts

fz_setpath2:			; the same, to FZ_PATH2
	lea FZ_PATH2,a1
	bra fz_setp2
fz_setlast:			; the same, to FZ_LASTF
	lea FZ_LASTF,a1
	bra fz_setp2

fz_pathds:			; ( c-addr u -- ) the pathname to FZ_PATH
	move.l d7,d0
	move.l (a5)+,a0
	move.l (a5)+,d7
	bra fz_setpath

fz_ior:				; ( -- ior ): 0, or D0 if carry is set
	move.l d7,-(a5)
	bcs .e
	moveq #0,d7
	rts
.e:	moveq #0,d7
	move.b d0,d7
	rts

fz_getinfo:			; GET_FILE_INFO on FZ_PATH: carry and D0 = the error; else
	move.b #$0a,fv_parm(a4)	; fv_parm+5 = its type, +8 its storage type
	bsr fz_ppath
	moveq #-$3c,d0		; ($C4)
	bra fz_mli

fz_destroy:			; DESTROY FZ_PATH
	move.b #1,fv_parm(a4)
	bsr fz_ppath
	moveq #-$3f,d0		; ($C1)
	bra fz_mli

fz_mkfile:			; FZ_PATH: a new empty file of the type D0.B and aux type D1.W
	move.b d0,fv_tmp3(a4)	; (one there of that type is replaced; carry and D0 = the
	move.w d1,fv_tmp3+2(a4)	; error)
	bsr fz_getinfo
	bcc .th
	cmp.b #$46,d0
	beq .new
	ori.b #1,ccr
	rts
.th:	cmp.b #$0d,fv_parm+8(a4)	; it's there: a file of that type?
	bcc .4a
	move.b fv_parm+5(a4),d0
	cmp.b fv_tmp3(a4),d0
	bne .4a
	bsr fz_destroy
	bcs .r
.new:	move.b #7,fv_parm(a4)
	bsr fz_ppath
	move.b #$c3,fv_parm+4(a4)
	move.b fv_tmp3(a4),fv_parm+5(a4)
	move.b fv_tmp3+3(a4),fv_parm+6(a4)	; (little endian)
	move.b fv_tmp3+2(a4),fv_parm+7(a4)
	move.b #1,fv_parm+8(a4)
	clr.b fv_parm+9(a4)	; (the dates: now)
	clr.b fv_parm+10(a4)
	clr.b fv_parm+11(a4)
	clr.b fv_parm+12(a4)
	moveq #-$40,d0		; ($C0)
	bra fz_mli
.4a:	moveq #$4a,d0
	ori.b #1,ccr
.r:	rts

; ---------------------------------------------------------------- the words

; ---- the stack

	HEADI fzx_dup,0,"DUP"
	move.l d7,-(a5)
fzx_dup_r:	rts

	HEADI fzx_drop,0,"DROP"
	move.l (a5)+,d7
fzx_drop_r:	rts

	HEADI fzx_swap,0,"SWAP"
	move.l (a5),d0
	move.l d7,(a5)
	move.l d0,d7
fzx_swap_r:	rts

	HEADI fzx_over,0,"OVER"
	move.l d7,-(a5)
	move.l 4(a5),d7
fzx_over_r:	rts

	HEADI fzx_nip,0,"NIP"
	addq.l #4,a5
fzx_nip_r:	rts

	HEADI fzx_tuck,0,"TUCK"
	move.l (a5),d0
	move.l d7,(a5)
	move.l d0,-(a5)
fzx_tuck_r:	rts

	HEADI fzx_rot,0,"ROT"
	move.l 4(a5),d0
	move.l (a5),4(a5)
	move.l d7,(a5)
	move.l d0,d7
fzx_rot_r:	rts

	HEADI fzx_mrot,0,"-ROT"
	move.l d7,d0
	move.l (a5),d7
	move.l 4(a5),(a5)
	move.l d0,4(a5)
fzx_mrot_r:	rts

	HEADI fzx_qdup,0,"?DUP"
	tst.l d7
	beq .z
	move.l d7,-(a5)
.z:
fzx_qdup_r:	rts

	HEADI fzx_2dup,0,"2DUP"
	move.l (a5),d0
	move.l d7,-(a5)
	move.l d0,-(a5)
fzx_2dup_r:	rts

	HEADI fzx_2drop,0,"2DROP"
	addq.l #4,a5
	move.l (a5)+,d7
fzx_2drop_r:	rts

	HEADI fzx_2swap,0,"2SWAP"
	move.l (a5),d0
	move.l 4(a5),d1
	move.l 8(a5),(a5)
	move.l d7,4(a5)
	move.l d0,8(a5)
	move.l d1,d7
fzx_2swap_r:	rts

	HEADI fzx_2over,0,"2OVER"
	move.l d7,-(a5)
	move.l 12(a5),-(a5)
	move.l 12(a5),d7
fzx_2over_r:	rts

	HEADI fzx_pick,0,"PICK"
	lsl.l #2,d7
	move.l (a5,d7.l),d7
fzx_pick_r:	rts

	HEAD fzx_roll,0,"ROLL"
	move.l d7,d0
	move.l (a5)+,d7
	tst.l d0
	beq .r
	lsl.l #2,d0		; ( x[u] ... x[0] -- x[u-1] ... x[0] x[u] )
	move.l d7,-(a5)
	lea (a5,d0.l),a0
	move.l (a0),d7
.l:	move.l -4(a0),(a0)
	subq.l #4,a0
	cmp.l a5,a0
	bhi .l
	addq.l #4,a5
.r:	rts

	HEADI fzx_depth,0,"DEPTH"
	move.l d7,-(a5)
	move.l fv_ds0(a4),d7
	sub.l a5,d7
	asr.l #2,d7
	subq.l #1,d7
fzx_depth_r:	rts

	HEADI fzx_tor,$40,">R"
	move.l d7,-(sp)
	move.l (a5)+,d7
fzx_tor_r:	rts

	HEADI fzx_rfrom,$40,"R>"
	move.l d7,-(a5)
	move.l (sp)+,d7
fzx_rfrom_r:	rts

	HEADI fzx_rfetch,$40,"R@"
	move.l d7,-(a5)
	move.l (sp),d7
fzx_rfetch_r:	rts

	HEADI fzx_2tor,$40,"2>R"
	move.l (a5)+,-(sp)
	move.l d7,-(sp)
	move.l (a5)+,d7
fzx_2tor_r:	rts

	HEADI fzx_2rfrom,$40,"2R>"
	move.l d7,-(a5)
	move.l (sp)+,d7
	move.l (sp)+,-(a5)
fzx_2rfrom_r:	rts

	HEADI fzx_2rfetch,$40,"2R@"
	move.l d7,-(a5)
	move.l 4(sp),-(a5)
	move.l (sp),d7
fzx_2rfetch_r:	rts

; ---- arithmetic

	HEADI fzx_plus,0,"+"
	add.l (a5)+,d7
fzx_plus_r:	rts

	HEADI fzx_minus,0,"-"
	neg.l d7
	add.l (a5)+,d7
fzx_minus_r:	rts

	HEADI fzx_and,0,"AND"
	and.l (a5)+,d7
fzx_and_r:	rts

	HEADI fzx_or,0,"OR"
	or.l (a5)+,d7
fzx_or_r:	rts

	HEADI fzx_xor,0,"XOR"
	move.l (a5)+,d0
	eor.l d0,d7
fzx_xor_r:	rts

	HEADI fzx_invert,0,"INVERT"
	not.l d7
fzx_invert_r:	rts

; CAND COR CXOR CINVERT, SAND SOR SXOR SINVERT ( x1 x2 -- x3 ) ( x -- x' ): the logic on
; the low 8 (C) or 16 (S) bits only, x1's other bits left as they are. 2AND 2OR 2XOR
; ( d1 d2 -- d3 ), 2INVERT ( d -- d' ): on doubles (64 bits)
	HEAD fzx_cand,0,"CAND"
	or.l #$ffffff00,d7
	and.l (a5)+,d7
	rts
	HEAD fzx_cor,0,"COR"
	and.l #$ff,d7
	or.l (a5)+,d7
	rts
	HEAD fzx_cxor,0,"CXOR"
	and.l #$ff,d7
	move.l (a5)+,d0
	eor.l d0,d7
	rts
	HEAD fzx_cinvert,0,"CINVERT"
	eor.l #$ff,d7
	rts
	HEAD fzx_sand,0,"SAND"
	or.l #$ffff0000,d7
	and.l (a5)+,d7
	rts
	HEAD fzx_sor,0,"SOR"
	and.l #$ffff,d7
	or.l (a5)+,d7
	rts
	HEAD fzx_sxor,0,"SXOR"
	and.l #$ffff,d7
	move.l (a5)+,d0
	eor.l d0,d7
	rts
	HEAD fzx_sinvert,0,"SINVERT"
	eor.l #$ffff,d7
	rts
	HEAD fzx_2and,0,"2AND"
	move.l (a5)+,d0		; (d2's low cell; d7 its high one)
	and.l (a5)+,d7
	and.l d0,(a5)
	rts
	HEAD fzx_2or,0,"2OR"
	move.l (a5)+,d0		; (d2's low cell; d7 its high one)
	or.l (a5)+,d7
	or.l d0,(a5)
	rts
	HEAD fzx_2xor,0,"2XOR"
	move.l (a5)+,d0
	move.l (a5)+,d1
	eor.l d1,d7
	eor.l d0,(a5)
	rts
	HEAD fzx_2invert,0,"2INVERT"
	not.l d7
	not.l (a5)
	rts

	HEADI fzx_negate,0,"NEGATE"
	neg.l d7
fzx_negate_r:	rts

	HEADI fzx_1plus,0,"1+"
	addq.l #1,d7
fzx_1plus_r:	rts

	HEADI fzx_1minus,0,"1-"
	subq.l #1,d7
fzx_1minus_r:	rts

	HEADI fzx_2star,0,"2*"
	add.l d7,d7
fzx_2star_r:	rts

	HEADI fzx_2slash,0,"2/"
	asr.l #1,d7
fzx_2slash_r:	rts

	HEADI fzx_lshift,0,"LSHIFT"
	move.l d7,d0
	move.l (a5)+,d7
	lsl.l d0,d7
fzx_lshift_r:	rts

	HEADI fzx_rshift,0,"RSHIFT"
	move.l d7,d0
	move.l (a5)+,d7
	lsr.l d0,d7
fzx_rshift_r:	rts

; CLSHIFT CRSHIFT SLSHIFT SRSHIFT ( x u -- x' ): x's low 8 (C) or 16 (S) bits shifted u
; places, zeros coming in (logical), the rest of x left as it is. 2LSHIFT 2RSHIFT
; ( d u -- d' ): the 64 bit double d shifted u places (logical)
	HEAD fzx_clshift,0,"CLSHIFT"
	move.l #$ff,d1
	bra.s fz_nlsh
	HEAD fzx_slshift,0,"SLSHIFT"
	move.l #$ffff,d1
fz_nlsh:
	bsr.s fz_ncnt
	bcc.s fz_nmrg
	lsl.l d0,d2
	bra.s fz_nmrg
	HEAD fzx_crshift,0,"CRSHIFT"
	move.l #$ff,d1
	bra.s fz_nrsh
	HEAD fzx_srshift,0,"SRSHIFT"
	move.l #$ffff,d1
fz_nrsh:
	bsr.s fz_ncnt
	bcc.s fz_nmrg
	lsr.l d0,d2
fz_nmrg:			; x = x's other bits (outside the mask D1) + D2's in it
	and.l d1,d2
	not.l d1
	and.l d1,d7
	or.l d2,d7
	rts
fz_ncnt:			; D0 = the count (dropped), D7 = x, D2 = x AND D1. carry clear (and
	move.l d7,d0		; D2 = 0) if the count is 16 or more
	move.l (a5)+,d7
	move.l d7,d2
	and.l d1,d2
	cmp.l #16,d0
	bcs.s .r
	moveq #0,d2		; (carry clear)
.r:	rts

	HEAD fzx_2lshift,0,"2LSHIFT"	; ( d u -- d' )
	move.l d7,d0
	move.l (a5)+,d7		; the high cell
	move.l (a5),d1		; the low one
	cmp.l #64,d0
	bcc.s fz_2shz
	tst.l d0
	beq.s .r
.l:	add.l d1,d1
	addx.l d7,d7
	subq.l #1,d0
	bne.s .l
.r:	move.l d1,(a5)
	rts
fz_2shz:
	moveq #0,d7
	clr.l (a5)
	rts
	HEAD fzx_2rshift,0,"2RSHIFT"	; ( d u -- d' )
	move.l d7,d0
	move.l (a5)+,d7
	move.l (a5),d1
	cmp.l #64,d0
	bcc.s fz_2shz
	tst.l d0
	beq.s .r
.l:	lsr.l #1,d7
	roxr.l #1,d1
	subq.l #1,d0
	bne.s .l
.r:	move.l d1,(a5)
	rts

	HEADI fzx_abs,0,"ABS"
	tst.l d7
	bpl .p
	neg.l d7
.p:
fzx_abs_r:	rts

	HEADI fzx_max,0,"MAX"
	move.l (a5)+,d0
	cmp.l d0,d7
	bge .k
	move.l d0,d7
.k:
fzx_max_r:	rts

	HEADI fzx_min,0,"MIN"
	move.l (a5)+,d0
	cmp.l d0,d7
	ble .k
	move.l d0,d7
.k:
fzx_min_r:	rts

; S+ S- S* ( s1 s2 -- s3 ), SNEGATE S1+ S1- ( s -- s' ): shorts, 16 bit arithmetic: the
; answer's low 16 bits, its high 16 bits 0. S/ SMOD: / and MOD on s1 and s2 as signed 16
; bit numbers, the answer's low 16 bits
	HEADI fzx_splus,0,"S+"
	move.l (a5)+,d0
	add.w d0,d7
	and.l #$ffff,d7
fzx_splus_r:	rts

	HEADI fzx_sminus,0,"S-"
	move.l (a5)+,d0
	sub.w d7,d0
	moveq #0,d7
	move.w d0,d7
fzx_sminus_r:	rts

	HEADI fzx_sstar,0,"S*"
	move.l (a5)+,d0
	mulu.w d0,d7
	and.l #$ffff,d7
fzx_sstar_r:	rts

	HEAD fzx_sslash,0,"S/"
	bsr fz_sext2
	jsr fzx_slash
	and.l #$ffff,d7
	rts

	HEAD fzx_smod,0,"SMOD"
	bsr fz_sext2
	jsr fzx_mod
	and.l #$ffff,d7
	rts

fz_sext2:			; the top two items' low 16 bits, sign extended
	ext.l d7
	move.w 2(a5),d0
	ext.l d0
	move.l d0,(a5)
	rts

	HEADI fzx_snegate,0,"SNEGATE"
	neg.w d7
	and.l #$ffff,d7
fzx_snegate_r:	rts

	HEADI fzx_s1plus,0,"S1+"
	addq.w #1,d7
	and.l #$ffff,d7
fzx_s1plus_r:	rts

	HEADI fzx_s1minus,0,"S1-"
	subq.w #1,d7
	and.l #$ffff,d7
fzx_s1minus_r:	rts

	HEAD fzx_star,0,"*"
	move.l (a5)+,d0
	move.l d7,d1
	bsr fz_umul
	move.l d1,d7
	rts

	HEAD fzx_umstar,0,"UM*"
	move.l (a5),d0
	move.l d7,d1
	bsr fz_umul
	move.l d1,(a5)
	move.l d0,d7
	rts

	HEAD fzx_mstar,0,"M*"
	move.l (a5),d0
	move.l d7,d1
	bsr fz_smul
	move.l d1,(a5)
	move.l d0,d7
	rts

	HEAD fzx_ummod,0,"UM/MOD"	; ( ud u -- r q )
	move.l d7,d2
	move.l (a5)+,d0
	move.l (a5),d1
	bsr fz_udiv
	bcs .e
	move.l d0,(a5)
	move.l d1,d7
	rts
.e:	tst.l d2
	beq fz_div0
	THROWN -11

	HEAD fzx_smrem,0,"SM/REM"	; ( d n -- r q )
	move.l d7,d2
	move.l (a5)+,d0
	move.l (a5),d1
	bsr fz_sdiv
	move.l d0,(a5)
	move.l d1,d7
	rts

	HEAD fzx_fmmod,0,"FM/MOD"
	move.l d7,d2
	move.l (a5)+,d0
	move.l (a5),d1
	bsr fz_fdiv
	move.l d0,(a5)
	move.l d1,d7
	rts

fz_ndiv:			; D1 = (A5) / D7 (32 bits, symmetric), D0 = the remainder; the
	move.l d7,d2		; divisor dropped
	move.l (a5),d1
	move.l d1,d0
	add.l d0,d0
	subx.l d0,d0
	bsr fz_sdiv
	move.l (a5)+,d7
	rts

	HEAD fzx_slmod,0,"/MOD"
	bsr fz_ndiv
	move.l d0,d7		; ( r q )
	move.l d7,-(a5)
	move.l d1,d7
	rts

	HEAD fzx_slash,0,"/"
	bsr fz_ndiv
	move.l d1,d7
	rts

	HEAD fzx_mod,0,"MOD"
	bsr fz_ndiv
	move.l d0,d7
	rts

fz_ssmod:			; ( n1 n2 n3 -- ) D1 = n1*n2/n3, D0 = the remainder
	move.l d7,d2
	move.l (a5)+,d0
	move.l (a5)+,d1
	move.l d2,-(sp)
	bsr fz_smul
	move.l (sp)+,d2
	bsr fz_sdiv
	move.l (a5)+,d7
	rts

	HEAD fzx_ssmod,0,"*/MOD"
	bsr fz_ssmod
	move.l d7,-(a5)
	move.l d0,-(a5)
	move.l d1,d7
	rts

	HEAD fzx_ssl,0,"*/"
	bsr fz_ssmod
	move.l d7,-(a5)
	move.l d1,d7
	rts

	HEADI fzx_stod,0,"G>D"
	move.l d7,-(a5)
	add.l d7,d7
	subx.l d7,d7
fzx_stod_r:	rts

	HEADI fzx_dtos,0,"D>G"
	move.l (a5)+,d7
fzx_dtos_r:	rts

; The conversions between the sizes: C a character (8 bits), S a short (16), G a single
; cell (32), D a double (64). Each reads only its source's bits. Widening sign extends
; (C>G C>D S>G S>D G>D; C>S to 16 bits, as a short always has its high 16 bits 0), or
; zero extends with a U in front (UC>S UC>G UC>D US>G US>D
; UG>D); narrowing keeps the low bits, the rest of the cell 0 (S>C G>C D>C G>S D>S D>G)
	HEAD fzx_ctog,0,"C>G"
fz_c2g:	ext.w d7
	ext.l d7
	rts
	HEAD fzx_ctos,0,"C>S"
	ext.w d7
	and.l #$ffff,d7
	rts
	HEAD fzx_stog,0,"S>G"
	ext.l d7
	rts
	HEAD fzx_ctod,0,"C>D"
	ext.w d7
	ext.l d7
	bra.s fz_g2d
	HEAD fzx_sstod,0,"S>D"
	ext.l d7
fz_g2d:	move.l d7,-(a5)		; (the high cell: the sign)
	add.l d7,d7
	subx.l d7,d7
	rts
	HEAD fzx_uctog,0,"UC>G"
fz_lo8:	and.l #$ff,d7
	rts
	HEAD fzx_uctos,0,"UC>S"
	bra.s fz_lo8
	HEAD fzx_stoc,0,"S>C"
	bra.s fz_lo8
	HEAD fzx_gtoc,0,"G>C"
	bra.s fz_lo8
	HEAD fzx_ustog,0,"US>G"
fz_lo16:
	and.l #$ffff,d7
	rts
	HEAD fzx_gtos,0,"G>S"
	bra.s fz_lo16
	HEAD fzx_uctod,0,"UC>D"
	and.l #$ff,d7
	bra.s fz_ug2d
	HEAD fzx_ustod,0,"US>D"
	and.l #$ffff,d7
	bra.s fz_ug2d
	HEAD fzx_ugtod,0,"UG>D"
fz_ug2d:
	move.l d7,-(a5)
	moveq #0,d7
	rts
	HEAD fzx_dtoc,0,"D>C"
	move.l (a5)+,d7
	bra fz_lo8
	HEAD fzx_dtosh,0,"D>S"
	move.l (a5)+,d7
	bra fz_lo16

	HEADI fzx_dplus,0,"D+"
	move.l (a5)+,d0
	move.l (a5)+,d1
	add.l d0,(a5)
	addx.l d1,d7
fzx_dplus_r:	rts

	HEADI fzx_dminus,0,"D-"
	move.l (a5)+,d0
	move.l (a5)+,d1
	sub.l d0,(a5)
	subx.l d7,d1
	move.l d1,d7
fzx_dminus_r:	rts

	HEADI fzx_dnegate,0,"DNEGATE"
	neg.l (a5)
	negx.l d7
fzx_dnegate_r:	rts

	HEADI fzx_dabs,0,"DABS"
	tst.l d7
	bpl .p
	neg.l (a5)
	negx.l d7
.p:
fzx_dabs_r:	rts

	HEADI fzx_dzeq,0,"D0="
	or.l (a5)+,d7
	seq d7
	ext.w d7
	ext.l d7
fzx_dzeq_r:	rts

	HEAD fzx_deq,0,"D="
	move.l (a5)+,d0		; ( d1lo d1hi d2lo d2hi )
	move.l (a5)+,d1
	move.l (a5)+,d2
	cmp.l d1,d7
	bne .n
	cmp.l d2,d0
	bne .n
	moveq #-1,d7
	rts
.n:	moveq #0,d7
	rts

	HEAD fzx_dless,0,"D<"
	move.l (a5)+,d0		; d2lo
	move.l (a5)+,d1		; d1hi
	move.l (a5)+,d2		; d1lo
	cmp.l d7,d1
	blt .t
	bgt .f
	cmp.l d0,d2
	bcs .t
.f:	moveq #0,d7
	rts
.t:	moveq #-1,d7
	rts

	HEAD fzx_mplus,0,"M+"		; ( d n -- d' )
	move.l d7,d0
	move.l (a5)+,d7
	move.l d0,d1
	add.l d1,d1
	subx.l d1,d1		; (n's high cell)
	add.l d0,(a5)
	addx.l d1,d7
	rts

; ---- comparisons

	HEADI fzx_eq,0,"="
	cmp.l (a5)+,d7
	seq d7
	ext.w d7
	ext.l d7
fzx_eq_r:	rts

	HEADI fzx_ne,0,"<>"
	cmp.l (a5)+,d7
	sne d7
	ext.w d7
	ext.l d7
fzx_ne_r:	rts

	HEADI fzx_less,0,"<"
	cmp.l (a5)+,d7
	sgt d7
	ext.w d7
	ext.l d7
fzx_less_r:	rts

	HEADI fzx_greater,0,">"
	cmp.l (a5)+,d7
	slt d7
	ext.w d7
	ext.l d7
fzx_greater_r:	rts

	HEADI fzx_uless,0,"U<"
	cmp.l (a5)+,d7
	shi d7
	ext.w d7
	ext.l d7
fzx_uless_r:	rts

	HEADI fzx_ugreater,0,"U>"
	cmp.l (a5)+,d7
	scs d7
	ext.w d7
	ext.l d7
fzx_ugreater_r:	rts

	HEADI fzx_zeq,0,"0="
	tst.l d7
	seq d7
	ext.w d7
	ext.l d7
fzx_zeq_r:	rts

	HEADI fzx_zne,0,"0<>"
	tst.l d7
	sne d7
	ext.w d7
	ext.l d7
fzx_zne_r:	rts

	HEADI fzx_zless,0,"0<"
	tst.l d7
	smi d7
	ext.w d7
	ext.l d7
fzx_zless_r:	rts

	HEADI fzx_zgreater,0,"0>"
	tst.l d7
	sgt d7
	ext.w d7
	ext.l d7
fzx_zgreater_r:	rts

	HEADI fzx_within,0,"WITHIN"	; ( n lo hi -- f ): (n-lo) u< (hi-lo)
	move.l (a5)+,d0
	move.l (a5)+,d1
	sub.l d0,d7
	sub.l d0,d1
	cmp.l d7,d1
	scs d7
	ext.w d7
	ext.l d7
fzx_within_r:	rts

; ---- memory

	HEADI fzx_fetch,0,"@"
	move.l d7,a0
	move.l (a0),d7
fzx_fetch_r:	rts

	HEADI fzx_store,0,"!"
	move.l d7,a0
	move.l (a5)+,(a0)
	move.l (a5)+,d7
fzx_store_r:	rts

	HEADI fzx_cfetch,0,"C@"
	move.l d7,a0
	moveq #0,d7
	move.b (a0),d7
fzx_cfetch_r:	rts

	HEADI fzx_cstore,0,"C!"
	move.l d7,a0
	move.l (a5)+,d0
	move.b d0,(a0)
	move.l (a5)+,d7
fzx_cstore_r:	rts

	HEADI fzx_wfetch,0,"W@"
	move.l d7,a0
	moveq #0,d7
	move.w (a0),d7
fzx_wfetch_r:	rts

	HEADI fzx_wstore,0,"W!"
	move.l d7,a0
	move.l (a5)+,d0
	move.w d0,(a0)
	move.l (a5)+,d7
fzx_wstore_r:	rts

	HEADI fzx_sfetch,0,"S@"		; ( addr -- s ) a short: 16 bits, the high 16 bits 0
	move.l d7,a0
	moveq #0,d7
	move.w (a0),d7
fzx_sfetch_r:	rts

	HEADI fzx_sstore,0,"S!"		; ( n addr -- ) a short: the low 16 bits
	move.l d7,a0
	move.l (a5)+,d0
	move.w d0,(a0)
	move.l (a5)+,d7
fzx_sstore_r:	rts

	HEADI fzx_pstore,0,"+!"
	move.l d7,a0
	move.l (a5)+,d0
	add.l d0,(a0)
	move.l (a5)+,d7
fzx_pstore_r:	rts

	HEADI fzx_2store,0,"2!"
	move.l d7,a0
	move.l (a5)+,(a0)+
	move.l (a5)+,(a0)
	move.l (a5)+,d7
fzx_2store_r:	rts

	HEADI fzx_2fetch,0,"2@"
	move.l d7,a0
	move.l 4(a0),-(a5)
	move.l (a0),d7
fzx_2fetch_r:	rts

	HEAD fzx_fill,0,"FILL"		; ( addr u c -- )
	move.l d7,d0
	move.l (a5)+,d1
	move.l (a5)+,a0
	move.l (a5)+,d7
fz_fill:			; D1 bytes at A0 = D0.B
	tst.l d1
	beq .r
.l:	move.b d0,(a0)+
	subq.l #1,d1
	bne .l
.r:	rts

	HEAD fzx_erase,0,"ERASE"
	moveq #0,d0
	bra fz_fill2
	HEAD fzx_blank,0,"BLANK"
	moveq #' ',d0
fz_fill2:
	move.l d7,d1
	move.l (a5)+,a0
	move.l (a5)+,d7
	bra fz_fill

	HEAD fzx_move,0,"MOVE"		; ( from to u -- )
	move.l d7,d0
	move.l (a5)+,a1
	move.l (a5)+,a0
	move.l (a5)+,d7
	cmp.l a0,a1
	bhi fz_cmoveup
fz_cmove:			; copy D0 bytes from A0 to A1, the first first
	tst.l d0
	beq .r
.l:	move.b (a0)+,(a1)+
	subq.l #1,d0
	bne .l
.r:	rts
fz_cmoveup:			; the last first
	add.l d0,a0
	add.l d0,a1
	tst.l d0
	beq .r
.l:	move.b -(a0),-(a1)
	subq.l #1,d0
	bne .l
.r:	rts

	HEAD fzx_cmove,0,"CMOVE"
	move.l d7,d0
	move.l (a5)+,a1
	move.l (a5)+,a0
	move.l (a5)+,d7
	bra fz_cmove

	HEAD fzx_cmoveb,0,"CMOVE>"
	move.l d7,d0
	move.l (a5)+,a1
	move.l (a5)+,a0
	move.l (a5)+,d7
	bra fz_cmoveup

	HEADI fzx_count,0,"COUNT"
	move.l d7,a0
	moveq #0,d7
	move.b (a0)+,d7
	move.l a0,-(a5)
fzx_count_r:	rts

	HEAD fzx_here,0,"HERE"		; (the data space's: TURNKEY's data segment while it
	move.l d7,-(a5)		; compiles)
	bsr fz_dpa
	move.l (a1),d7
	rts

	HEAD fzx_allot,0,"ALLOT"
	bsr fz_dpa
	add.l d7,(a1)
	move.l (a5)+,d7
	move.l (a1),a0
	cmpa.l -4(a1),a0
	bcc fz_dfull
	rts

	HEAD fzx_comma,0,","
	bsr fz_dalign
	move.l d7,d0
	move.l (a5)+,d7
	bra fz_dcl

	HEAD fzx_ccomma,0,"C,"
	bsr fz_dpa
	move.l (a1),a0
	move.b d7,(a0)+
	move.l (a5)+,d7
	bra fz_dend

	HEAD fzx_wcomma,0,"W,"
	bsr fz_dalign
	move.l d7,d0
	move.l (a5)+,d7
	bra fz_dcw

	HEAD fzx_unused,0,"UNUSED"
	move.l d7,-(a5)
	move.l fv_hbot(a4),d7	; (up to the heap)
	sub.l FZI_DP,d7
	rts

; ---- the heap: ALLOCATE, FREE, RESIZE. Blocks are taken from the top of the free memory
; down (fv_htop to fv_hbot), above HERE. A block: +0 its size (the 8 byte header
; included, a multiple of 8, at least 16), +4 "HEAP" (in use) or "FREE", then the data;
; a free block's +8 is the next free one. Free blocks are in address order, a freed block
; joins its free neighbours, and the lowest goes back to the free memory.

	HEAD fzx_allocate,0,"ALLOCATE"	; ( u -- a-addr ior )
	move.l d7,d0
	bsr fz_halloc
	move.l a0,-(a5)
	move.l d1,d7
	rts

	HEAD fzx_free,0,"FREE"		; ( a-addr -- ior )
	move.l d7,a0
	bsr fz_hfree
	move.l d1,d7
	rts

	HEAD fzx_resize,0,"RESIZE"	; ( a-addr u -- a-addr2 ior )
	move.l (a5),a0
	bsr fz_hcheck
	bne .bad
	move.l d7,d0
	bsr fz_hsize
	bcs .bad
	cmp.l (a0),d0
	bls .same		; (it fits: the same block)
	move.l a0,a3
	move.l d7,d0
	bsr fz_halloc
	tst.l d1
	bne .bad
	move.l (a3),d0		; copy the old data (as much as fits)
	subq.l #8,d0
	cmp.l d7,d0
	bls .c
	move.l d7,d0
.c:	addq.l #3,d0
	lsr.l #2,d0
	lea 8(a3),a1
	move.l a0,a2
.cl:	subq.l #1,d0
	bcs .cd
	move.l (a1)+,(a2)+
	bra .cl
.cd:	move.l a0,-(sp)
	lea 8(a3),a0
	bsr fz_hfree
	move.l (sp)+,(a5)
.same:	moveq #0,d7
	rts
.bad:	moveq #-61,d7		; (the old block kept)
	rts

fz_hsize:			; D0 = the block size for D0 bytes; carry set if too big
	cmp.l #$7ffffff0,d0
	bhi .big
	add.l #15,d0
	and.b #$f8,d0
	cmp.l #16,d0
	bcc .r
	moveq #16,d0
.r:	andi.b #$fe,ccr
	rts
.big:	ori.b #1,ccr
	rts

fz_halloc:			; ALLOCATE D0 bytes: A0 = the data, D1 = 0; or A0 = 0, D1 = -59.
	bsr fz_hsize		; Changes D0-D2, A1 (not A3)
	bcs .fail
	lea fv_hfree(a4),a1	; A1: the link to the block (the list's start or a block's +8)
.l:	move.l (a1),d1
	beq .new
	move.l d1,a0
	move.l (a0),d2
	cmp.l d0,d2
	bcc .fit
	lea 8(a0),a1
	bra .l
.fit:	sub.l d0,d2		; a free block big enough: its top part, or all of it
	cmp.l #16,d2
	bcs .all
	move.l d2,(a0)
	add.l d2,a0
	move.l d0,(a0)
	bra .used
.all:	move.l 8(a0),(a1)
	bra .used
.new:	move.l fv_hbot(a4),d1	; below the heap, if that leaves 256 bytes above HERE
	sub.l d0,d1
	bcs .fail
	move.l FZI_DP,d2
	add.l #$100,d2
	cmp.l d2,d1
	bcs .fail
	move.l d1,a0
	move.l d1,fv_hbot(a4)
	sub.l #$100,d1
	move.l d1,fv_dlim(a4)
	move.l d0,(a0)
.used:	move.l #"HEAP",4(a0)
	addq.l #8,a0
	moveq #0,d1
	rts
.fail:	sub.l a0,a0
	moveq #-59,d1
	rts

fz_hcheck:			; A0 = a block's data: A0 = its header, Z if it's a block in use.
	subq.l #8,a0		; Changes D1
	move.l a0,d1
	and.l #7,d1
	bne .no
	cmpa.l fv_hbot(a4),a0
	bcs .no
	cmpa.l fv_htop(a4),a0
	bcc .no
	cmp.l #"HEAP",4(a0)
	bne .no
	moveq #0,d1
	rts
.no:	moveq #1,d1
	rts

fz_hfree:			; FREE the block A0: D1 = 0, or -60. Changes D1-D2, A0-A2 (not A3)
	bsr fz_hcheck
	bne .bad
	move.l #"FREE",4(a0)
	lea fv_hfree(a4),a1	; its place in the list: A2 the free block before it (0: none)
	sub.l a2,a2
.l:	move.l (a1),d1
	beq .ins
	cmp.l a0,d1
	bhi .ins
	move.l d1,a2
	lea 8(a2),a1
	bra .l
.ins:	move.l d1,8(a0)
	move.l a0,(a1)
	tst.l d1		; the one after it next to it? Then one block
	beq .b
	move.l a0,d2
	add.l (a0),d2
	cmp.l d1,d2
	bne .b
	move.l d1,a1
	move.l (a1),d2
	add.l d2,(a0)
	move.l 8(a1),8(a0)
.b:	move.l a2,d2		; and the one before it
	beq .bot
	add.l (a2),d2
	cmp.l a0,d2
	bne .bot
	move.l (a0),d2
	add.l d2,(a2)
	move.l 8(a0),8(a2)
.bot:	move.l fv_hfree(a4),d1	; the lowest free block at the bottom: back to free memory
	cmp.l fv_hbot(a4),d1
	bne .ok
	move.l d1,a0
	move.l 8(a0),fv_hfree(a4)
	add.l (a0),d1
	move.l d1,fv_hbot(a4)
	sub.l #$100,d1
	move.l d1,fv_dlim(a4)
.ok:	moveq #0,d1
	rts
.bad:	moveq #-60,d1
	rts

	HEADI fzx_cellp,0,"CELL+"
	addq.l #4,d7
fzx_cellp_r:	rts

	HEADI fzx_cells,0,"CELLS"
	add.l d7,d7
	add.l d7,d7
fzx_cells_r:	rts

	HEADI fzx_charp,0,"CHAR+"
	addq.l #1,d7
fzx_charp_r:	rts

	HEAD fzx_chars,$80,"CHARS"	; (nothing to do)
	rts

	HEAD fzx_align,0,"ALIGN"
	bra fz_dalign

	HEADI fzx_aligned,0,"ALIGNED"
	addq.l #1,d7
	and.b #$fe,d7
fzx_aligned_r:	rts

; ---- constants and variables of the system (a constant compiles as a literal)

CONST	macro			; label,name,value
	HEADI \1,0,\2
	move.l d7,-(a5)
	move.l #\3,d7
\1_r:	rts
	endm

	CONST fzx_bl,"BL",32
	CONST fzx_true,"TRUE",-1
	CONST fzx_false,"FALSE",0
	CONST fzx_state,"STATE",FV+fv_state
	CONST fzx_base,"BASE",FV+fv_base
	CONST fzx_toin,">IN",FV+fv_in
	CONST fzx_pad,"PAD",FZ_PAD

	HEAD fzx_sourceid,0,"SOURCE-ID"
	move.l d7,-(a5)
	move.l fv_sid(a4),d7
	rts

	HEAD fzx_source,0,"SOURCE"
	move.l d7,-(a5)
	move.l fv_src(a4),-(a5)
	move.l fv_slen(a4),d7
	rts

	HEAD fzx_decimal,0,"DECIMAL"
	moveq #10,d0
	move.l d0,fv_base(a4)
	rts

	HEAD fzx_hex,0,"HEX"
	moveq #16,d0
	move.l d0,fv_base(a4)
	rts

; ---- CATCH and THROW

	HEAD fzx_catch,0,"CATCH"	; ( xt -- n ): the frame is A5, TOS, the frame before
	move.l d7,a0
	move.l (a5)+,d7
fz_catcha0:			; (the xt in A0)
	move.l a5,-(sp)
	move.l d7,-(sp)
	move.l fv_hand(a4),-(sp)
	move.l sp,fv_hand(a4)
	jsr (a0)
	move.l (sp)+,fv_hand(a4)
	addq.l #8,sp
	move.l d7,-(a5)
	moveq #0,d7
	rts

	HEAD fzx_throw,0,"THROW"	; ( n -- ): back to the newest CATCH, which returns n
	move.l d7,d0
	move.l (a5)+,d7
fz_throwd0:			; (n in D0; 0: nothing)
	tst.l d0
	beq .r
	move.l fv_hand(a4),d1
	beq .none
	move.l d1,sp
	move.l (sp)+,fv_hand(a4)
	move.l (sp)+,d7
	move.l (sp)+,a5
	move.l d7,-(a5)
	move.l d0,d7
.r:	rts
.none:	bsr fz_error
	bra fz_quit

	HEAD fzx_abort,0,"ABORT"
	moveq #-1,d0
	bra fz_throwd0

	HEAD fzx_execute,0,"EXECUTE"
	move.l d7,a0
	move.l (a5)+,d7
	jmp (a0)

	HEAD fzx_bye,0,"BYE"
	bsr fz_crx
	tst.l fv_state(a4)	; (not halfway through a definition)
	bne .1
	bsr fz_sync
.1:	bsr fz_vback
	move.l fv_osp(a4),sp
	movem.l (sp)+,d0-d7/a0-a6
	rts

	HEAD fzx_quit,0,"QUIT"
	bra fz_quit

; ---- compiling: definitions

	HEAD fzx_colon,0,":"
	bsr fz_savedef
	moveq #$20,d1		; (hidden until ;)
	bsr fz_phdr
	move.l FZI_LATEST,fv_lhdr(a4)
	move.l FZI_DP,fv_lxt(a4)
	bra fz_startdef

	HEAD fzx_noname,0,":NONAME"
	bsr fz_savedef
	bsr fz_align
	moveq #0,d0		; (the inline length before the xt)
	bsr fz_cw
	clr.l fv_lhdr(a4)
	move.l d7,-(a5)
	move.l FZI_DP,d7
	move.l d7,fv_lxt(a4)
	bra fz_startdef

	HEAD fzx_semi,$c0,";"
	bsr fz_cret
	cmp.l fv_csp(a4),a5
	bne .bad
	move.l fv_lhdr(a4),d0	; it can be found now
	beq .1
	move.l d0,a0
	bclr #5,4(a0)
.1:	clr.l fv_state(a4)
	rts
.bad:	THROWN -22

	HEAD fzx_lbrack,$80,"["
	clr.l fv_state(a4)
	rts

	HEAD fzx_rbrack,0,"]"
	move.l #-1,fv_state(a4)
	rts

	HEAD fzx_immed,0,"IMMEDIATE"
	move.l FZI_LATEST,a0
	bset #7,4(a0)
	rts

	HEAD fzx_recurse,$c0,"RECURSE"
	move.l fv_lxt(a4),a0
	bra fz_compxt

	HEAD fzx_exit,$c0,"EXIT"
	bra fz_cret

	HEAD fzx_literal,$c0,"LITERAL"
	move.l d7,d0
	move.l (a5)+,d7
	bra fz_lit

	HEAD fzx_2literal,$c0,"2LITERAL"
	move.l (a5)+,d0
	bsr fz_lit
	bra fzx_literal

	HEAD fzx_compilec,0,"COMPILE,"
	move.l d7,a0
	move.l (a5)+,d7
	bra fz_compxt

	HEAD fzx_tick,0,39
	bsr fz_tick
	move.l d7,-(a5)
	move.l a0,d7
	rts

	HEAD fzx_btick,$c0,"[']"
	bsr fz_tick
	move.l a0,d0
	bra fz_lit

	HEAD fzx_postpone,$c0,"POSTPONE"
	bsr fz_tick
	tst.b d1
	bmi fz_compxt		; immediate: compiled now
	move.l a0,d0		; else: code that compiles it
	bsr fz_lit
	move.l #fzx_compilec,d0
	bra fz_cjsr

	HEAD fzx_char,0,"CHAR"
	bsr fz_pname
	beq fz_noname
	move.l d7,-(a5)
	moveq #0,d7
	move.b (a0),d7
	rts

	HEAD fzx_bchar,$c0,"[CHAR]"
	bsr fz_pname
	beq fz_noname
	moveq #0,d0
	move.b (a0),d0
	bra fz_lit

; ---- control structures (compiling)
;
; IF and UNTIL: MOVE.L D7,D0 / MOVE.L (A5)+,D7 / TST.L D0 / BEQ.W. A DO loop's frame on the
; return stack: (index - limit) EOR $80000000 on top, limit EOR $80000000 under it, so the
; index is their sum and the loop ends when adding to the top overflows (BVC loops).

fz_ctest:			; compile the test of IF, WHILE and UNTIL: D0 = the branch's opcode.
	move.l fv_lcpy(a4),d0	; A comparison just before it (an inline word that ends SCC D7
	beq .n			; / EXT.W D7 / EXT.L D7, nothing jumping into it) keeps its
	cmp.l fv_lbl(a4),d0	; test and drops the flag: CMP.L (A5)+,D7 / MOVEM.L (A5)+,D7 /
	blo .n			; Bcc.W (the opposite condition). After a literal n it's
	move.l d0,a0		; CMP.L #n,D7 (MOVEQ #n,D0 / CMP.L D0,D7) / MOVEM.L / Bcc.W
	move.l fv_lcxt(a4),a1
	cmp.w #8,-2(a1)
	bne .n
	lea 8(a0),a1
	cmp.l FZI_DP,a1
	bne .n
	move.w 2(a0),d1
	and.w #$f0ff,d1
	cmp.w #$50c7,d1
	bne .n
	cmp.l #$488748c7,4(a0)
	bne .n
	moveq #0,d1		; the condition
	move.b 2(a0),d1
	and.w #$0f,d1
	clr.l fv_lcpy(a4)
	cmp.w #$be9d,(a0)	; CMP.L (A5)+,D7 right after a literal?
	bne .r
	cmp.l fv_llit(a4),d0
	bne .r
	move.l fv_llst(a4),d2
	cmp.l fv_lbl(a4),d2
	blo .r
	move.b .swap(pc,d1.w),d1	; (the operands the other way round)
	move.l d2,a0
	bsr fz_litv
	move.l d2,FZI_DP
	clr.l fv_llit(a4)
	move.l d0,d2
	move.b d0,d0
	ext.w d0
	ext.l d0
	cmp.l d2,d0
	bne .big
	and.w #$ff,d0		; MOVEQ #n,D0 / CMP.L D0,D7
	or.w #$7000,d0
	bsr fz_cw
	move.w #$be80,d0
	bsr fz_cw
	bra .m
.swap:	dc.b 0,1,5,4,3,2,6,7,8,9,10,11,15,14,13,12
.big:	move.w #$0c87,d0	; CMP.L #n,D7
	bsr fz_cw
	move.l d2,d0
	bsr fz_cl
	bra .m
.r:	addq.l #2,a0		; (the CMP or TST stays)
	move.l a0,FZI_DP
.m:	move.w #$4cdd,d0	; MOVEM.L (A5)+,D7 (the flags kept)
	bsr fz_cw
	move.w #$0080,d0
	bsr fz_cw
	eor.w #1,d1		; Bcc.W past the code when it's false
	lsl.w #8,d1
	move.w d1,d0
	or.w #$6000,d0
	rts
.n:	move.w #$2007,d0	; MOVE.L D7,D0 / MOVE.L (A5)+,D7 / TST.L D0 / BEQ.W
	bsr fz_cw
	move.w #$2e1d,d0
	bsr fz_cw
	move.w #$4a80,d0
	bsr fz_cw
	move.w #$6700,d0
	rts

	HEAD fzx_if,$c0,"IF"
	bsr fz_ctest
	bsr fz_cw
	bra fz_fwd

	HEAD fzx_else,$c0,"ELSE"
	move.w #$6000,d0	; BRA.W
	bsr fz_cw
	bsr fz_fwd
	move.l (a5),d0		; SWAP
	move.l d7,(a5)
	move.l d0,d7
	bra fz_then

	HEAD fzx_then,$c0,"THEN"
	bra fz_then

	HEAD fzx_begin,$c0,"BEGIN"
	move.l d7,-(a5)
	move.l FZI_DP,d7
	move.l d7,fv_lbl(a4)
	rts

	HEAD fzx_until,$c0,"UNTIL"
	bsr fz_ctest
fz_cback:			; compile the branch D0 back to TOS (dropped)
	bsr fz_cw
	move.l d7,d0
	move.l (a5)+,d7
	bra fz_back

	HEAD fzx_again,$c0,"AGAIN"
	move.w #$6000,d0
	bra fz_cback

	HEAD fzx_while,$c0,"WHILE"
	bsr fzx_if
	move.l (a5),d0
	move.l d7,(a5)
	move.l d0,d7
	rts

	HEAD fzx_repeat,$c0,"REPEAT"
	bsr fzx_again
	bra fz_then

fz_cdo:				; compile DO's code: the frame from ( limit index )
	lea fz_docode(pc),a1
	moveq #8-1,d1
.c:	move.w (a1)+,d0
	bsr fz_cw
	dbra d1,.c
	move.l d7,-(a5)		; ( leaves dest )
	move.l fv_leave(a4),d7
	clr.l fv_leave(a4)
	move.l d7,-(a5)
	move.l FZI_DP,d7
	move.l d7,fv_lbl(a4)
	rts
fz_docode:
	dc.w $201d		; MOVE.L (A5)+,D0
	dc.w $0a80,$8000,0	; EORI.L #$80000000,D0
	dc.w $2f00		; MOVE.L D0,-(A7)
	dc.w $9e80		; SUB.L D0,D7
	dc.w $2f07		; MOVE.L D7,-(A7)
	dc.w $2e1d		; MOVE.L (A5)+,D7

fz_cleave:			; compile BEQ.W/BRA.W D0 to the loop's end (a LEAVE: chained)
	bsr fz_cw
	move.l FZI_DP,d1
	move.l fv_leave(a4),d0
	beq .z
	neg.l d0
	add.l d1,d0		; (the distance back to the LEAVE before)
.z:	move.l d1,fv_leave(a4)
	bra fz_cw

	HEAD fzx_do,$c0,"DO"
	bra fz_cdo

	HEAD fzx_qdo,$c0,"?DO"
	bsr fz_cdo
	move.w #$0c97,d0	; CMPI.L #$80000000,(A7)
	bsr fz_cw
	move.l #$80000000,d0
	bsr fz_cl
	move.w #$6700,d0
	bra fz_cleave

	HEAD fzx_leave,$c0,"LEAVE"
	move.w #$6000,d0
	bra fz_cleave

fz_cloop:			; the end of a loop: the branch back, the LEAVEs, UNLOOP
	move.w #$6800,d0	; BVC.W
	bsr fz_cw
	move.l d7,d0
	move.l (a5)+,d7
	bsr fz_back
	move.l FZI_DP,d2	; the LEAVEs: here
	move.l d2,fv_lbl(a4)
	move.l fv_leave(a4),d1
.l:	tst.l d1
	beq .e
	move.l d1,a0
	move.w (a0),d0
	ext.l d0
	move.l d2,d3
	sub.l a0,d3
	move.w d3,(a0)
	tst.l d0
	beq .e
	sub.l d0,d1
	bra .l
.e:	move.l d7,fv_leave(a4)
	move.l (a5)+,d7
	move.w #$508f,d0	; ADDQ.L #8,A7
	bra fz_cw

	HEAD fzx_loop,$c0,"LOOP"
	move.w #$5297,d0	; ADDQ.L #1,(A7)
	bsr fz_cw
	bra fz_cloop

	HEAD fzx_ploop,$c0,"+LOOP"
	move.w #$df97,d0	; ADD.L D7,(A7)
	bsr fz_cw
	move.w #$4cdd,d0	; MOVEM.L (A5)+,D7 (the flags stay)
	bsr fz_cw
	move.w #$0080,d0
	bsr fz_cw
	bra fz_cloop

	HEADI fzx_unloop,$40,"UNLOOP"
	addq.l #8,sp
fzx_unloop_r:	rts

	HEADI fzx_i,$40,"I"
	move.l d7,-(a5)
	move.l (sp),d7
	add.l 4(sp),d7
fzx_i_r:	rts

	HEADI fzx_j,$40,"J"
	move.l d7,-(a5)
	move.l 8(sp),d7
	add.l 12(sp),d7
fzx_j_r:	rts

	HEAD fzx_case,$c0,"CASE"
	move.l d7,-(a5)
	moveq #0,d7
	rts

	HEAD fzx_of,$c0,"OF"
	move.w #$be95,d0	; CMP.L (A5),D7
	bsr fz_cw
	move.w #$4cdd,d0	; MOVEM.L (A5)+,D7
	bsr fz_cw
	move.w #$0080,d0
	bsr fz_cw
	move.w #$6600,d0	; BNE.W
	bsr fz_cw
	bsr fz_fwd
	move.w #$2e1d,d0	; MOVE.L (A5)+,D7
	bra fz_cw

	HEAD fzx_endof,$c0,"ENDOF"
	bra fzx_else

	HEAD fzx_endcase,$c0,"ENDCASE"
	move.w #$2e1d,d0
	bsr fz_cw
.l:	tst.l d7
	beq .e
	bsr fz_then
	bra .l
.e:	move.l (a5)+,d7
	rts

; ---- defining words

fz_hdrxt:			; A0 = the xt of the header A0. Keeps the rest
	move.l d0,-(sp)
	moveq #0,d0
	move.b 4(a0),d0
	and.b #$1f,d0
	lea 5+1(a0,d0.w),a0
	move.l a0,d0
	and.b #$fe,d0
	addq.l #2,d0
	move.l d0,a0
	move.l (sp)+,d0
	rts

fz_ilen:			; the inline length of the newest word = D0
	move.l a0,-(sp)
	move.l FZI_LATEST,a0
	bsr fz_hdrxt
	move.w d0,-2(a0)
	move.l (sp)+,a0
	rts

	HEAD fzx_create,0,"CREATE"	; MOVE.L D7,-(A5) MOVE.L #body,D7 RTS NOP NOP (DOES>
	moveq #0,d1		; makes the RTS a JMP). The body: the data space's HERE (just
	bsr fz_phdr		; after the code, or TURNKEY's data segment)
	move.l FZI_DP,-(sp)
	move.w #$2b07,d0
	bsr fz_cw
	move.w #$2e3c,d0
	bsr fz_cw
	moveq #0,d0
	bsr fz_cl
	move.w #$4e75,d0
	bsr fz_cw
	move.w #$4e71,d0
	bsr fz_cw
	bsr fz_cw
	bsr fz_dalign
	move.l (sp)+,a0
	move.l (a1),4(a0)
	moveq #8,d0
	bra fz_ilen

	HEAD fzx_does,$c0,"DOES>"
	move.l #fz_does,d0
	bsr fz_cjsr
	move.l FZI_DP,fv_lbl(a4)	; (code jumps here)
	clr.l fv_lcall(a4)
	rts
fz_does:			; (the defining word runs this) the newest word jumps to the
	move.l (sp)+,d0		; code after DOES>, and the defining word returns
	move.l FZI_LATEST,a0
	bsr fz_hdrxt
	move.w #$4ef9,8(a0)
	move.l d0,10(a0)
	clr.w -2(a0)		; (it's called now, not copied)
	rts

	HEADI fzx_tobody,0,">BODY"	; (the address in CREATE's code)
	move.l d7,a0
	move.l 4(a0),d7
fzx_tobody_r:	rts

	HEAD fzx_variable,0,"VARIABLE"
	bsr fzx_create
	moveq #0,d0
	bra fz_dcl

	HEAD fzx_2variable,0,"2VARIABLE"
	bsr fzx_create
	moveq #0,d0
	bsr fz_dcl
	bra fz_dcl

	HEAD fzx_svariable,0,"SVARIABLE"	; a short variable (2 bytes: S@ S!)
	bsr fzx_create
	moveq #0,d0
	bra fz_dcw

	HEAD fzx_buffer,0,"BUFFER:"	; ( u "name" -- ) (TURNKEY: in the BSS, 0 when the
	tst.b fv_split(a4)	; program starts)
	bne .b
	bsr fzx_create
	bra fzx_allot
.b:	bsr fzx_create
	move.l FZI_LATEST,a0
	bsr fz_hdrxt
	move.l fv_bdp(a4),d0	; (aligned to 4)
	addq.l #3,d0
	and.b #$fc,d0
	move.l d0,4(a0)
	add.l d7,d0
	move.l (a5)+,d7
	move.l d0,fv_bdp(a4)
	cmp.l fv_btop(a4),d0
	bcc fz_dfull
	rts

	HEAD fzx_constant,0,"CONSTANT"	; MOVE.L D7,-(A5) MOVE.L #n,D7 RTS (a literal)
	moveq #0,d1
	bsr fz_phdr
	move.w #$2b07,d0
	bsr fz_cw
	move.w #$2e3c,d0
	bsr fz_cw
	move.l d7,d0
	move.l (a5)+,d7
	bsr fz_cl
	move.w #$4e75,d0
	bsr fz_cw
	moveq #8,d0
	bra fz_ilen

	HEAD fzx_2constant,0,"2CONSTANT"
	moveq #0,d1
	bsr fz_phdr
	move.w #$2b07,d0
	bsr fz_cw
	move.w #$2e3c,d0
	bsr fz_cw
	move.l (a5)+,d0
	bsr fz_cl
	move.w #$2b07,d0
	bsr fz_cw
	move.w #$2e3c,d0
	bsr fz_cw
	move.l d7,d0
	move.l (a5)+,d7
	bsr fz_cl
	move.w #$4e75,d0
	bsr fz_cw
	moveq #16,d0
	bra fz_ilen

	HEAD fzx_value,0,"VALUE"	; MOVE.L D7,-(A5) MOVE.L body,D7 RTS NOP; the value in the
	moveq #0,d1		; data space
	bsr fz_phdr
	move.w #$2b07,d0
	bsr fz_cw
	move.w #$2e39,d0
	bsr fz_cw
	move.l FZI_DP,-(sp)
	moveq #0,d0
	bsr fz_cl
	move.w #$4e75,d0
	bsr fz_cw
	move.w #$4e71,d0
	bsr fz_cw
	bsr fz_dalign
	move.l (sp)+,a0
	move.l (a1),(a0)
	move.l d7,d0
	move.l (a5)+,d7
	bsr fz_dcl
	moveq #8,d0
	bra fz_ilen

fz_valaddr:			; parse a VALUE's name: A0 = where its value is
	bsr fz_tick
	cmp.w #$2b07,(a0)
	bne fz_notval
	cmp.w #$2e39,2(a0)
	bne fz_notval
	move.l 4(a0),a0
	rts
fz_notval:
	THROWN -32

fz_defaddr:			; parse a DEFER's name: A0 = where its xt is
	bsr fz_tick
	cmp.w #$4ef9,(a0)
	bne fz_notval
	addq.l #2,a0
	rts

fz_storeto:			; store TOS at A0 (interpreting), or compile code that does
	tst.l fv_state(a4)
	bne .c
	move.l d7,(a0)
	move.l (a5)+,d7
	rts
.c:	move.l a0,-(sp)
	move.w #$23c7,d0	; MOVE.L D7,addr  MOVE.L (A5)+,D7
	bsr fz_cw
	move.l (sp)+,d0
	bsr fz_cl
	move.w #$2e1d,d0
	bra fz_cw

fz_fetchfrom:			; push the cell at A0 (interpreting), or compile code that does
	tst.l fv_state(a4)
	bne .c
	move.l d7,-(a5)
	move.l (a0),d7
	rts
.c:	move.l a0,-(sp)
	move.w #$2b07,d0	; MOVE.L D7,-(A5)  MOVE.L addr,D7
	bsr fz_cw
	move.w #$2e39,d0
	bsr fz_cw
	move.l (sp)+,d0
	bra fz_cl

	HEAD fzx_to,$80,"TO"
	bsr fz_valaddr
	bra fz_storeto

	HEAD fzx_defer,0,"DEFER"	; JMP xt
	moveq #0,d1
	bsr fz_phdr
	move.w #$4ef9,d0
	bsr fz_cw
	move.l #fz_dnset,d0
	bra fz_cl
fz_dnset:
	THROWN -21

	HEAD fzx_defers,0,"DEFER!"	; ( xt2 xt1 -- )
	move.l d7,a0
	move.l (a5)+,2(a0)
	move.l (a5)+,d7
	rts

	HEAD fzx_deferf,0,"DEFER@"
	move.l d7,a0
	move.l 2(a0),d7
	rts

	HEAD fzx_is,$80,"IS"
	bsr fz_defaddr
	bra fz_storeto

	HEAD fzx_actionof,$80,"ACTION-OF"
	bsr fz_defaddr
	bra fz_fetchfrom

	HEAD fzx_marker,0,"MARKER"	; MOVE.L #here,D0 MOVE.L #latest,D1 JMP fz_domark
	move.l FZI_DP,d2
	move.l FZI_LATEST,d3
	moveq #0,d1
	bsr fz_phdr
	move.w #$203c,d0
	bsr fz_cw
	move.l d2,d0
	bsr fz_cl
	move.w #$223c,d0
	bsr fz_cw
	move.l d3,d0
	bsr fz_cl
	move.w #$4ef9,d0
	bsr fz_cw
	move.l #fz_domark,d0
	bra fz_cl
fz_domark:
	move.l d0,FZI_DP
	move.l d1,FZI_LATEST
	rts

; ---- strings and comments

fz_cstr:			; compile JSR D0 and the string up to the delimiter " (counted)
	bsr fz_cjsr
	moveq #'"',d0
	bsr fz_parse
fz_cstr2:			; (the string A0, length D0)
	cmp.l #255,d0
	bls .1
	move.l #255,d0
.1:	move.l FZI_DP,a1
	move.b d0,(a1)+
	bra .c1
.c:	move.b (a0)+,(a1)+
.c1:	dbra d0,.c
	move.l a1,FZI_DP
	bsr fz_align
	bra fz_room

fz_strend:			; A0 = the counted string A0; A1 = the even address past it
	moveq #0,d0
	move.b (a0),d0
	lea 2(a0,d0.w),a1
	move.l a1,d0
	and.b #$fe,d0
	move.l d0,a1
	rts

fz_slit:			; ( -- c-addr u ) the string after the JSR
	move.l (sp)+,a0
	bsr fz_strend
	move.l d7,-(a5)
	pea 1(a0)
	move.l (sp)+,-(a5)
	moveq #0,d7
	move.b (a0),d7
	jmp (a1)

fz_clit:			; ( -- c-addr ) the counted string after the JSR
	move.l (sp)+,a0
	bsr fz_strend
	move.l d7,-(a5)
	move.l a0,d7
	jmp (a1)

fz_dotq:			; print the string after the JSR
	move.l (sp)+,a0
	bsr fz_strend
	move.l a1,-(sp)
	moveq #0,d0
	move.b (a0)+,d0
	bra fz_ptype

fz_abq:				; ( flag -- ) ABORT" with the string after the JSR
	move.l (sp)+,a0
	bsr fz_strend
	move.l d7,d0
	move.l (a5)+,d7
	tst.l d0
	bne .t
	jmp (a1)
.t:	move.l a0,fv_abqa(a4)
	moveq #-2,d0
	bra fz_throwd0

	HEAD fzx_squote,$80,'S"'
	tst.l fv_state(a4)
	beq .i
	move.l #fz_slit,d0
	bra fz_cstr
.i:	moveq #'"',d0		; interpreting: into one of two buffers, in turn
	bsr fz_parse
	cmp.l #255,d0
	bls .1
	move.l #255,d0
.1:	lea FZ_SBUF,a1
	bchg #0,fv_sbn(a4)
	beq .2
	lea 256(a1),a1
.2:	move.l d7,-(a5)
	move.l a1,-(a5)
	move.l d0,d7
	bra fz_cmove

	HEAD fzx_cquote,$c0,'C"'
	move.l #fz_clit,d0
	bra fz_cstr

	HEAD fzx_dotquote,$80,'."'
	tst.l fv_state(a4)
	beq .i
	move.l #fz_dotq,d0
	bra fz_cstr
.i:	moveq #'"',d0
	bsr fz_parse
	bra fz_ptype

	HEAD fzx_abortq,$c0,'ABORT"'
	move.l #fz_abq,d0
	bra fz_cstr

	HEAD fzx_paren,$80,"("
	moveq #')',d0
	bra fz_parse

	HEAD fzx_bslash,$80,92
	move.l fv_slen(a4),fv_in(a4)
	rts

	HEAD fzx_dotparen,$80,".("
	moveq #')',d0
	bsr fz_parse
	bra fz_ptype

	HEAD fzx_parse,0,"PARSE"	; ( char -- c-addr u )
	move.l d7,d0
	bsr fz_parse
	move.l a0,-(a5)
	move.l d0,d7
	rts

	HEAD fzx_parsename,0,"PARSE-NAME"
	bsr fz_pname
	move.l d7,-(a5)
	move.l a0,-(a5)
	move.l d0,d7
	rts

	HEAD fzx_word,0,"WORD"		; ( char -- c-addr )
	move.l d7,d0
	bsr fz_skipdlm
	move.l d7,d0
	bsr fz_parse
	cmp.l #254,d0
	bls .1
	move.l #254,d0
.1:	lea FZ_WBUF,a1
	move.l a1,d7
	move.b d0,(a1)+
	bra .c1
.c:	move.b (a0)+,(a1)+
.c1:	dbra d0,.c
	move.b #' ',(a1)
	rts

	HEAD fzx_find,0,"FIND"		; ( c-addr -- c-addr 0 | xt 1 | xt -1 )
	move.l d7,a0
	moveq #0,d0
	move.b (a0)+,d0
	bsr fz_find
	bcs .no
	move.l a0,d7
	move.l d7,-(a5)
	moveq #1,d7
	tst.b d1
	bmi .r
	moveq #-1,d7
.r:	rts
.no:	move.l d7,-(a5)
	moveq #0,d7
	rts

	HEAD fzx_tonumber,0,">NUMBER"	; ( ud1 c-addr1 u1 -- ud2 c-addr2 u2 )
	move.l d7,d2
	move.l (a5)+,a0
	move.l (a5)+,d3		; high
	move.l (a5)+,d4		; low
	move.l fv_base(a4),d5
.l:	tst.l d2
	beq .e
	move.b (a0),d0
	bsr fz_digit
	bcs .e
	bsr fz_accmul
	addq.l #1,a0
	subq.l #1,d2
	bra .l
.e:	move.l d4,-(a5)
	move.l d3,-(a5)
	move.l a0,-(a5)
	move.l d2,d7
	rts

fz_pushsrc:			; push the input's state on the return stack (under the return)
	move.l (sp)+,a0
	move.l fv_sid(a4),-(sp)
	move.l fv_src(a4),-(sp)
	move.l fv_slen(a4),-(sp)
	move.l fv_in(a4),-(sp)
	move.l fv_line(a4),-(sp)
	jmp (a0)

fz_popsrc:			; and back. Keeps D0
	move.l (sp)+,a0
	move.l (sp)+,fv_line(a4)
	move.l (sp)+,fv_in(a4)
	move.l (sp)+,fv_slen(a4)
	move.l (sp)+,fv_src(a4)
	move.l (sp)+,fv_sid(a4)
	jmp (a0)

	HEAD fzx_evaluate,0,"EVALUATE"	; ( i*x c-addr u -- j*x )
	bsr fz_pushsrc
	move.l d7,fv_slen(a4)
	move.l (a5)+,fv_src(a4)
	move.l (a5)+,d7
	clr.l fv_in(a4)
	move.l #-1,fv_sid(a4)
	lea fz_interpret(pc),a0
	bsr fz_catcha0
	move.l d7,d0
	move.l (a5)+,d7
	bsr fz_popsrc
	bra fz_throwd0

	HEAD fzx_refill,0,"REFILL"
	bsr fz_refill
	scc d0
	ext.w d0
	ext.l d0
	move.l d7,-(a5)
	move.l d0,d7
	rts

; ---- output

	HEAD fzx_emit,0,"EMIT"
	move.b d7,d0
	bsr putc
	move.l (a5)+,d7
	rts

	HEAD fzx_cr,0,"CR"
	bra fz_crx

	HEAD fzx_space,0,"SPACE"
	moveq #' ',d0
	bra putc

fz_brk:				; Esc waiting: take it and THROW -28 (else nothing, and every
	tst.b IO_KEYQ_SIZE	; register kept). A long SPACES or field can be stopped
	beq .r
	cmp.b #27,IO_KEYQ_WAITING
	bne .r
	move.b d0,IO_KEYQ_DEQUEUE
	moveq #-28,d0
	bra fz_throwd0
.r:	rts

	HEAD fzx_spaces,0,"SPACES"
	move.l d7,d1
	move.l (a5)+,d7
	moveq #' ',d0
.l:	tst.l d1
	ble .r
	bsr fz_brk
	bsr putc
	subq.l #1,d1
	bra .l
.r:	rts

	HEAD fzx_type,0,"TYPE"
	move.l d7,d0
	move.l (a5)+,a0
	move.l (a5)+,d7
	bra fz_ptype

	HEAD fzx_zcount,0,"ZCOUNT"	; ( z -- c-addr u ) a zero-terminated string's text and
	move.l d7,a0		; length (the bytes before its 0)
	move.l d7,-(a5)
.l:	tst.b (a0)+
	bne .l
	move.l a0,d7
	sub.l (a5),d7
	subq.l #1,d7
	rts

	HEAD fzx_ztype,0,"ZTYPE"	; ( z -- ) print a zero-terminated string
	bsr fzx_zcount
	bra fzx_type

	HEAD fzx_key,0,"KEY"
	bsr getc
	move.l d7,-(a5)
	move.l d0,d7
	rts

	HEAD fzx_keyq,0,"KEY?"
	move.l d7,-(a5)
	tst.b IO_KEYQ_SIZE
	sne d7
	ext.w d7
	ext.l d7
	rts

	HEAD fzx_accept,0,"ACCEPT"	; ( c-addr n1 -- n2 ): a line from the keyboard
	move.l d7,d2		; (backspace edits)
	move.l (a5)+,a1
	moveq #0,d3
.l:	bsr getc
	cmp.b #13,d0
	beq .d
	cmp.b #8,d0
	beq .bs
	cmp.b #127,d0
	beq .bs
	cmp.b #' ',d0
	bcs .l
	cmp.l d2,d3
	bcc .l
	move.b d0,(a1)+
	addq.l #1,d3
	bsr putc
	bra .l
.bs:	tst.l d3
	beq .l
	subq.l #1,a1
	subq.l #1,d3
	bsr fz_pstr
	dc.b 8," ",8,0
	even
	bra .l
.d:	move.l d3,d7
	moveq #' ',d0
	bra putc

	HEAD fzx_zaccept,0,"ZACCEPT"	; ( c-addr n -- u ) as ACCEPT, with a 0 after the text:
	tst.l d7		; n is the buffer's size, the 0 included (u is at most n-1)
	bgt .a
	addq.l #4,a5		; (n under 1: nothing read or stored)
	moveq #0,d7
	rts
.a:	move.l (a5),-(sp)	; (c-addr, for the 0)
	subq.l #1,d7
	bsr fzx_accept
	move.l (sp)+,a0
	clr.b (a0,d7.l)
	rts

; ---- numbers out

	HEAD fzx_lthash,0,"<#"
	move.l #FZ_HOLD,fv_hld(a4)
	rts

	HEAD fzx_hold,0,"HOLD"
	move.l d7,d0
	move.l (a5)+,d7
	bra fz_hold

	HEAD fzx_holds,0,"HOLDS"	; ( c-addr u -- )
	move.l d7,d1
	move.l (a5)+,a1
	move.l (a5)+,d7
	add.l d1,a1
	move.l fv_hld(a4),a0
	bra .c1
.c:	move.b -(a1),-(a0)
	subq.l #1,d1
.c1:	tst.l d1
	bne .c
	move.l a0,fv_hld(a4)
	rts

	HEAD fzx_hash,0,"#"		; ( ud -- ud' )
fz_hash:
	move.l fv_base(a4),d2
	move.l d7,d1
	moveq #0,d0
	bsr fz_udiv
	move.l d1,d7
	move.l (a5),d1
	bsr fz_udiv
	move.l d1,(a5)
	cmp.b #10,d0
	bcs .d
	addq.b #7,d0
.d:	add.b #'0',d0
	bra fz_hold

	HEAD fzx_hashs,0,"#S"
fz_hashs:
	bsr fz_hash
	move.l d7,d0
	or.l (a5),d0
	bne fz_hashs
	rts

	HEAD fzx_hashgt,0,"#>"		; ( ud -- c-addr u )
	addq.l #4,a5
	move.l fv_hld(a4),d7
	move.l d7,-(a5)
	move.l #FZ_HOLD,d7
	sub.l (a5),d7
	rts

	HEAD fzx_sign,0,"SIGN"
	move.l d7,d1
	move.l (a5)+,d7
	tst.l d1
	bpl .r
	moveq #'-',d0
	bra fz_hold
.r:	rts

fz_fmtd:			; ( d -- c-addr u ) signed
	move.l d7,d4
	tst.l d7
	bpl .p
	neg.l (a5)
	negx.l d7
.p:	bsr fzx_lthash
	bsr fz_hashs
	tst.l d4
	bpl .q
	moveq #'-',d0
	bsr fz_hold
.q:	bra fzx_hashgt

fz_fmtu:			; ( u -- c-addr u )
	move.l d7,-(a5)
	moveq #0,d7
fz_fmtud:			; ( ud -- c-addr u )
	bsr fzx_lthash
	bsr fz_hashs
	bra fzx_hashgt

fz_typesp:			; TYPE then a space
	bsr fzx_type
	moveq #' ',d0
	bra putc

	HEAD fzx_dot,0,"."
	bsr fzx_stod
	bsr fz_fmtd
	bra fz_typesp

	HEAD fzx_udot,0,"U."
	bsr fz_fmtu
	bra fz_typesp

fz_typer:			; ( c-addr u n -- ) TYPE right aligned in n characters
	move.l d7,d1
	move.l (a5)+,d7
	sub.l d7,d1
	moveq #' ',d0
.l:	tst.l d1
	ble fzx_type
	bsr fz_brk
	bsr putc
	subq.l #1,d1
	bra .l

	HEAD fzx_dotr,0,".R"		; ( n w -- )
	move.l d7,-(sp)
	move.l (a5)+,d7
	bsr fzx_stod
	bsr fz_fmtd
	move.l d7,-(a5)
	move.l (sp)+,d7
	bra fz_typer

	HEAD fzx_udotr,0,"U.R"
	move.l d7,-(sp)
	move.l (a5)+,d7
	bsr fz_fmtu
	move.l d7,-(a5)
	move.l (sp)+,d7
	bra fz_typer

	HEAD fzx_ddot,0,"D."
	bsr fz_fmtd
	bra fz_typesp

	HEAD fzx_ddotr,0,"D.R"
	move.l d7,-(sp)
	move.l (a5)+,d7
	bsr fz_fmtd
	move.l d7,-(a5)
	move.l (sp)+,d7
	bra fz_typer

	HEAD fzx_uddot,0,"UD."
	bsr fz_fmtud
	bra fz_typesp

; ---- files (fileid: the MLI's reference number; ior: 0, or the MLI's error)

	CONST fzx_ro,"R/O",1
	CONST fzx_wo,"W/O",2
	CONST fzx_rw,"R/W",3

	HEADI fzx_bin,0,"BIN"
	or.w #$100,d7
fzx_bin_r:	rts

	HEAD fzx_openf,0,"OPEN-FILE"	; ( c-addr u fam -- fileid ior )
	move.l (a5)+,d7
	bsr fz_pathds
	bsr fz_open
	bcs .e
	move.l d7,-(a5)
	moveq #0,d7
	move.b d0,d7
	move.l d7,-(a5)
	moveq #0,d7
	rts
.e:	move.l d7,-(a5)
	clr.l -(a5)
	moveq #0,d7
	move.b d0,d7
	rts

	HEAD fzx_createf,0,"CREATE-FILE"	; ( c-addr u fam -- fileid ior )
	move.l d7,d2
	move.l (a5)+,d7
	bsr fz_pathds
	moveq #$04,d0		; TXT, or BIN
	btst #8,d2
	beq .t
	moveq #$06,d0
.t:	moveq #0,d1
	bsr fz_mkfile
	bcs .e
	bsr fz_open
	bcs .e
	move.l d7,-(a5)
	moveq #0,d7
	move.b d0,d7
	move.l d7,-(a5)
	moveq #0,d7
	rts
.e:	move.l d7,-(a5)
	moveq #0,d7
	move.l d7,-(a5)
	move.b d0,d7
	rts

	HEAD fzx_closef,0,"CLOSE-FILE"	; ( fileid -- ior )
	move.l d7,d0
	move.l (a5)+,d7
	bsr fz_close
	bra fz_ior

	HEAD fzx_readf,0,"READ-FILE"	; ( c-addr u1 fileid -- u2 ior )
	move.b d7,fv_rref(a4)
	move.l (a5)+,d1
	move.l (a5)+,a0
	moveq #-$36,d0		; ($CA)
fz_rwf:
	bsr fz_rwall
	bcc .ok
	cmp.b #$4c,d0		; the end of the file: what was read, no error
	beq .ok
	move.l d1,d7
	ori.b #1,ccr
	bra fz_ior
.ok:	move.l d1,d7
	andi.b #$fe,ccr
	bra fz_ior

	HEAD fzx_writef,0,"WRITE-FILE"	; ( c-addr u fileid -- ior )
	move.b d7,fv_rref(a4)
	move.l (a5)+,d1
	move.l (a5)+,a0
	move.l (a5)+,d7
	moveq #-$35,d0		; ($CB)
	bsr fz_rwall
	bra fz_ior

	HEAD fzx_readline,0,"READ-LINE"	; ( c-addr u1 fileid -- u2 flag ior )
	move.l d7,d0
	move.l (a5)+,d1
	move.l (a5)+,a0
	bsr fz_rdline
	bcc .ok
	moveq #0,d7		; the end (ior 0) or an error
	move.l d7,-(a5)
	move.l d7,-(a5)
	move.b d0,d7
	rts
.ok:	move.l d1,d7
	move.l d7,-(a5)
	moveq #-1,d7
	move.l d7,-(a5)
	moveq #0,d7
	rts

	HEAD fzx_writeline,0,"WRITE-LINE"	; ( c-addr u fileid -- ior )
	move.b d7,fv_rref(a4)
	move.l (a5)+,d1
	move.l (a5)+,a0
	move.l (a5)+,d7
	moveq #-$35,d0
	bsr fz_rwall
	bcs fz_ior
	lea fv_cr(a4),a0
	moveq #1,d1
	moveq #-$35,d0
	bsr fz_rw
	bra fz_ior

fz_ref:				; fv_parm+1 = the fileid TOS (dropped), +0 = 2
	move.b #2,fv_parm(a4)
	move.b d7,fv_parm+1(a4)
	move.b d7,fv_rref(a4)
	move.l (a5)+,d7
	rts

fz_posres:			; ( -- ud ior ) the 24 bit number at fv_parm+2 (or the error)
	bcs .e
	lea fv_parm+2(a4),a1
	bsr fz_g24
	move.l d7,-(a5)
	move.l d0,-(a5)
	moveq #0,d7
	move.l d7,-(a5)
	rts
.e:	move.l d7,-(a5)
	moveq #0,d1
	move.l d1,-(a5)
	move.l d1,-(a5)
	moveq #0,d7
	move.b d0,d7
	rts

	HEAD fzx_filesize,0,"FILE-SIZE"	; ( fileid -- ud ior )
	bsr fz_ref
	moveq #-$2f,d0		; ($D1: GET_EOF)
	bsr fz_mli
	bra fz_posres

	HEAD fzx_filepos,0,"FILE-POSITION"	; ( fileid -- ud ior )
	bsr fz_ref
	moveq #-$31,d0		; ($CF: GET_MARK)
	bsr fz_mli
	bra fz_posres

fz_setpos:			; ( ud fileid -- ior ) the call D1 with the position
	bsr fz_ref
	move.l (a5)+,d0		; (the low cell; the high one must be 0)
	move.l (a5)+,d7
	lea fv_parm+2(a4),a1
	bsr fz_p24
	move.l d1,d0
	bsr fz_mli
	bra fz_ior

	HEAD fzx_reposf,0,"REPOSITION-FILE"
	moveq #-$32,d1		; ($CE: SET_MARK)
	bra fz_setpos

	HEAD fzx_resizef,0,"RESIZE-FILE"
	moveq #-$30,d1		; ($D0: SET_EOF)
	bra fz_setpos

	HEAD fzx_flushf,0,"FLUSH-FILE"	; ( fileid -- ior )
	bsr fz_ref
	move.b #1,fv_parm(a4)
	moveq #-$33,d0		; ($CD)
	bsr fz_mli
	bra fz_ior

	HEAD fzx_deletef,0,"DELETE-FILE"	; ( c-addr u -- ior )
	bsr fz_pathds
	bsr fz_destroy
	bra fz_ior

	HEAD fzx_renamef,0,"RENAME-FILE"	; ( c-addr1 u1 c-addr2 u2 -- ior )
	move.l d7,d0
	move.l (a5)+,a0
	move.l (a5)+,d7
	bsr fz_setpath2
	bsr fz_pathds
	move.b #2,fv_parm(a4)
	bsr fz_ppath
	lea fv_parm+4(a4),a1
	move.l #FZ_PATH2,d0
	bsr fz_p24
	moveq #-$3e,d0		; ($C2)
	bsr fz_mli
	bra fz_ior

	HEAD fzx_inclf,0,"INCLUDE-FILE"	; ( fileid -- ): interpret the file's lines, then
	moveq #0,d2		; close it
	move.b fv_incd(a4),d2
	cmp.b #3,d2
	bcs .1
	THROWN -256
.1:	bsr fz_pushsrc
	move.l d7,fv_sid(a4)
	lea fv_iref(a4),a0	; the file in fv_iref, the line buffer for this depth
	move.b d7,(a0,d2.w)
	move.l d2,d0
	lsl.l #8,d0
	add.l #FZ_LNB,d0
	move.l d0,fv_src(a4)
	addq.b #1,fv_incd(a4)
	clr.l fv_slen(a4)
	clr.l fv_in(a4)
	clr.l fv_line(a4)
	move.l (a5)+,d7
	lea fz_incl(pc),a0
	bsr fz_catcha0
	move.l d7,d0		; an error: where (unless a file inside said already)
	move.l (a5)+,d7
	tst.l d0
	beq .4
	tst.l fv_eline(a4)
	bne .4
	move.l fv_line(a4),fv_eline(a4)
	move.l fv_src(a4),fv_elsrc(a4)
	move.l fv_slen(a4),fv_ellen(a4)
.4:	move.l d0,-(sp)
	subq.b #1,fv_incd(a4)
	moveq #0,d2
	move.b fv_incd(a4),d2
	lea fv_iref(a4),a0
	clr.b (a0,d2.w)
	move.l fv_sid(a4),d0
	bsr fz_close
	move.l (sp)+,d0
	bsr fz_popsrc
	bra fz_throwd0

fz_incl:			; interpret lines until the end of the file
	bsr fz_refill
	bcs .r
	bsr fz_interpret
	bra fz_incl
.r:	rts

	HEAD fzx_included,0,"INCLUDED"	; ( c-addr u -- )
	bsr fz_pathds
	lea FZ_PATH,a0		; (the name is the one EDIT edits next)
	lea FZ_LASTF,a1
	moveq #80/4-1,d0
.c:	move.l (a0)+,(a1)+
	dbra d0,.c
	bsr fz_open
	bcc .ok
	bra fz_throwd0
.ok:	move.l d7,-(a5)
	move.l d0,d7
	bra fzx_inclf

	HEAD fzx_include,0,"INCLUDE"
	bsr fz_pname
	beq fz_noname
	move.l d7,-(a5)
	move.l a0,-(a5)
	move.l d0,d7
	bra fzx_included

; ---- saving programs

	HEAD fzx_save,0,"SAVE"		; SAVE name: the dictionary as a program that starts
	moveq #0,d2		; Forth
	bra fz_saveimg

fz_saveimg:			; save $020000-HERE as the BIN file named next (aux type 0)
	move.l d2,fv_tmp(a4)
	bsr fz_pname
	beq fz_noname
	bsr fz_setpath
	move.l fv_tmp(a4),FZI_BOOT
	bsr fz_sync
	moveq #$06,d0
	moveq #0,d1
	bsr fz_mkfile
	bcs .e
	bsr fz_open
	bcs .e
	move.b d0,fv_rref(a4)
	lea FZ_IMG,a0
	move.l FZI_DP,d1
	sub.l a0,d1
	moveq #-$35,d0
	bsr fz_rwall
	move.l d0,-(sp)
	move.b fv_rref(a4),d0
	bsr fz_close
	move.l (sp)+,d0
	tst.b d0
	bne .e
	clr.l FZI_BOOT
	PSTR <"Saved ">
	move.l d7,-(a5)
	move.l FZI_DP,d7
	sub.l #FZ_IMG,d7
	bsr fzx_udot
	PSTR <"bytes",13>
	rts
.e:	clr.l FZI_BOOT
	and.l #$ff,d0
	bra fz_throwd0

; ---- compiling programs: TURNKEY and LINK (docs/forth.md, "Compiling programs")
;
; TURNKEY name.FS compiles the file with only the ROM's words, into three segments: the
; code (and the headers), the data (VARIABLE, VALUE, CREATE ... , ALLOT: the data space)
; and the BSS (BUFFER:, not stored: 0 when the program starts). It compiles it once to
; measure it, then twice with each segment somewhere else: the two are the same but for
; the program's own addresses, which differ by each segment's distance (a multiple of
; 64K, and not the same for any two): those are its relocations. It writes name.O (the
; object: below) and name.S (the code as vasm source). The ROM's routines the program
; calls stay where they are (JSR abs.l), so a linked program needs this Forth ROM.
;
; name.O:  +0 "IMLO"  +4 the CPU (1: 68000), the format (2), 0, 0  +8 the ROM's
;          signature (fz_ksig1, fz_ksig2)  +16 where the code was compiled  +20 its
;          length  +24 the word it runs (an offset)  +28 the newest word's header (an
;          offset)  +32 the number of relocations  +36 where the data was compiled
;          +40 its length  +44 where the BSS was  +48 its length  +52 ORG (0: none)
;          +56 HEAPTOP  +60 DATAORG (0: none)  +64 BSSORG (0: none)  +68 DSTACK
;          +72 RSTACK  +76 the code (padded to 4), the data (padded to 4), then the
;          relocations: the offset (in the code and data as stored) of a cell that holds
;          one of the program's addresses, in bits 0-29, and what it points at in bits
;          30-31 (0 the code, 1 the data, 2 the BSS)
;
; LINK name (at the object's ORG) or addr LINKAT name writes the BIN file name to run
; there (RU name addr): fzl_start, the code, the data, all with their addresses for
; where they run (aux type: addr / 256).

TKO_HDR		equ 76

	HEAD fzx_org,0,"ORG"		; ORG addr: where LINK puts the program (TURNKEY)
	move.w #fv_org,d2
	bra fz_direct

	HEAD fzx_heaptop,0,"HEAPTOP"	; HEAPTOP addr: the last byte of its memory
	move.w #fv_htopd,d2
	bra fz_direct

	HEAD fzx_dataorg,0,"DATAORG"	; DATAORG addr: where its data goes
	move.w #fv_dorg,d2
	bra fz_direct

	HEAD fzx_bssorg,0,"BSSORG"	; BSSORG addr: where its BSS goes
	move.w #fv_borg,d2
	bra fz_direct

	HEAD fzx_dstack,0,"DSTACK"	; DSTACK u: its data stack's size
	move.w #fv_dss,d2
	bra fz_direct

	HEAD fzx_rstack,0,"RSTACK"	; RSTACK u: its return stack's size
	move.w #fv_rss,d2
fz_direct:			; parse a number into the variable at D2(A4)
	move.w d2,-(sp)
	bsr fz_pname
	beq fz_noname
	bsr fz_number
	bcs .bad
	cmp.b #1,d1
	bne .bad
	move.w (sp)+,d2
	move.l d7,(a4,d2.w)
	move.l (a5)+,d7
	rts
.bad:	THROWN -24

fz_tkdefs:			; the directives' defaults
	clr.l fv_org(a4)
	move.l #FZ_RS0-1,fv_htopd(a4)
	clr.l fv_dorg(a4)
	clr.l fv_borg(a4)
	move.l #1024,fv_dss(a4)
	move.l #1024,fv_rss(a4)
	rts

	HEAD fzx_turnkey,0,"TURNKEY"	; TURNKEY name: compile the file into name.O and name.S
	bsr fz_pname
	beq fz_noname
	bsr fz_setpath2		; (the source's name stays in FZ_PATH2)
	move.l FZI_DP,fv_tkdp(a4)
	move.l FZI_LATEST,fv_tklt(a4)
	move.l fv_dlim(a4),fv_tkdl0(a4)
	move.l FZI_DP,d0	; its memory: from a bank above HERE to the heap's bank
	add.l #$1ffff,d0
	clr.w d0
	move.l d0,fv_tkr(a4)
	move.l fv_dlim(a4),d1
	clr.w d1
	move.l d1,fv_tkre(a4)
	sub.l d0,d1
	bls fz_dfull
	cmp.l #$80000,d1
	bcs fz_dfull
	lsr.l #1,d1		; to measure it: the code at the start, the data half way,
	clr.w d1		; the BSS's addresses after that (no memory)
	move.l d0,fv_tkca(a4)
	add.l d1,d0
	move.l d0,fv_tkda(a4)
	sub.l #$100,d0
	move.l d0,fv_dlim(a4)
	add.l #$100,d0
	lsr.l #1,d1
	add.l d1,d0
	move.l d0,fv_tkba(a4)
	sub.l #$100,d0
	move.l d0,fv_dtop(a4)
	move.l #$7fffffff,fv_btop(a4)
	lea fv_tkca(a4),a0
	bsr fz_tkpass
	move.l fv_tkcl(a4),d0	; each segment's room: its length + 256, to 64K
	bsr fz_tkround
	move.l d0,d4		; D4: the code's
	move.l fv_tkdl(a4),d0
	bsr fz_tkround
	move.l d0,d5		; D5: the data's
	move.l fv_tkbl(a4),d0
	bsr fz_tkround
	move.l d0,d6		; D6: the BSS's
	move.l d4,d0		; all it needs: both compiles of the code and data, the BSS
	add.l d5,d0		; (its two places overlap), the object and name.S
	add.l d0,d0
	add.l d6,d0
	add.l #$30000,d0
	move.l fv_tkcl(a4),d1
	add.l fv_tkdl(a4),d1
	move.l d1,d2		; (x 12)
	add.l d1,d1
	add.l d2,d1
	lsl.l #2,d1
	add.l d1,d0
	move.l fv_tkre(a4),d1
	sub.l fv_tkr(a4),d1
	cmp.l d1,d0
	bhi .room
	move.l fv_tkr(a4),d0	; the places: A's code, data, BSS; B's BSS 128K above A's
	move.l d0,fv_tkca(a4)
	add.l d4,d0
	move.l d0,fv_tkda(a4)
	add.l d5,d0
	move.l d0,fv_tkba(a4)
	add.l #$20000,d0
	move.l d0,fv_tkbb(a4)
	add.l d6,d0		; then B's code, and its data 64K further
	move.l d0,fv_tkcb(a4)
	add.l d4,d0
	add.l #$10000,d0
	move.l d0,fv_tkdb(a4)
	move.l fv_tkca(a4),a0	; clear what the compiles use (what ALLOT leaves is 0)
	move.l fv_tkcl(a4),d0
	bsr fz_tkclr
	move.l fv_tkcb(a4),a0
	bsr fz_tkclr
	move.l fv_tkda(a4),a0
	move.l fv_tkdl(a4),d0
	bsr fz_tkclr
	move.l fv_tkdb(a4),a0
	bsr fz_tkclr
	movem.l d4-d6,-(sp)	; the first compile
	lea fv_tkca(a4),a0
	bsr fz_tklims
	bsr fz_tkpass
	movem.l fv_tkcl(a4),d1-d3	; (its lengths)
	movem.l d1-d3,-(sp)
	move.l FZI_LATEST,a0	; the word it runs: the file's last one
	cmp.l #fz_lastrom,a0
	beq .none
	move.l a0,fv_tklh(a4)
	bsr fz_hdrxt
	move.l a0,fv_tkxt(a4)
	movem.l 12(sp),d4-d6	; the second
	lea fv_tkcb(a4),a0
	bsr fz_tklims
	bsr fz_tkpass
	bsr fz_tkback
	movem.l (sp)+,d1-d3
	lea 12(sp),sp
	cmp.l fv_tkcl(a4),d1
	bne fz_tkdiff
	cmp.l fv_tkdl(a4),d2
	bne fz_tkdiff
	cmp.l fv_tkbl(a4),d3
	bne fz_tkdiff
	move.l fv_tkdb(a4),d0	; the object goes after the second compile's data
	add.l fv_tkdl(a4),d0
	add.l #$103,d0
	and.b #$fc,d0
	move.l d0,a2
	move.l #"IMLO",(a2)
	move.l #$01020000,4(a2)
	move.l fz_ksig1,8(a2)
	move.l fz_ksig2,12(a2)
	move.l fv_tkca(a4),16(a2)
	move.l fv_tkcl(a4),20(a2)
	move.l fv_tkxt(a4),d0
	sub.l fv_tkca(a4),d0
	move.l d0,24(a2)
	move.l fv_tklh(a4),d0
	sub.l fv_tkca(a4),d0
	move.l d0,28(a2)
	move.l fv_tkda(a4),36(a2)
	move.l fv_tkdl(a4),40(a2)
	move.l fv_tkba(a4),44(a2)
	move.l fv_tkbl(a4),48(a2)
	lea fv_org(a4),a0
	lea 52(a2),a1
	moveq #5,d0
.h:	move.l (a0)+,(a1)+
	dbra d0,.h
	move.l fv_tkca(a4),a0	; the code and data, as the first compile made them
	move.l fv_tkcl(a4),d0
	bsr fz_tkcopy
	move.l fv_tkda(a4),a0
	move.l fv_tkdl(a4),d0
	bsr fz_tkcopy
	move.l a1,a3		; the relocations
	moveq #0,d5
	move.l fv_tkca(a4),a0
	move.l fv_tkcb(a4),a1
	move.l fv_tkcl(a4),d4
	moveq #0,d3
	bsr fz_tkdscan
	move.l fv_tkda(a4),a0
	move.l fv_tkdb(a4),a1
	move.l fv_tkdl(a4),d4
	move.l fv_tkcl(a4),d3
	addq.l #3,d3
	and.b #$fc,d3
	bsr fz_tkdscan
	move.l d5,32(a2)
	move.l d5,fv_tkn(a4)
	moveq #'O',d0		; name.O
	bsr fz_tkname
	move.l a2,a0
	move.l a3,d1
	sub.l a2,d1
	moveq #0,d2
	move.l a2,-(sp)
	bsr fz_wrbin		; (which uses A2)
	move.l (sp)+,a2		; name.S
	bsr fz_tksrc
	PSTR <"Compiled code ">
	move.l d7,-(a5)
	move.l fv_tkcl(a4),d7
	bsr fzx_udot
	PSTR <"data ">
	move.l d7,-(a5)
	move.l fv_tkdl(a4),d7
	bsr fzx_udot
	PSTR <"BSS ">
	move.l d7,-(a5)
	move.l fv_tkbl(a4),d7
	bsr fzx_udot
	PSTR <"bytes, ">
	move.l d7,-(a5)
	move.l fv_tkn(a4),d7
	bsr fzx_udot
	PSTR <"addresses to relocate",13>
	rts
.none:	bsr fz_tkback
	PSTR <"TURNKEY: the file defines no words",13>
	THROWN -1
.room:	bsr fz_tkback
	PSTR <"TURNKEY: not enough memory to compile it",13>
	THROWN -8

fz_tkround:			; D0 = (D0 + 256) up to a multiple of 64K
	add.l #$100+$ffff,d0
	clr.w d0
	rts

fz_tkclr:			; clear D0 + 256 bytes at A0, by DMA (D0 kept)
	movem.l d0-d2/a1,-(sp)
	add.l #$100,d0
	move.l a0,a1
	moveq #2,d1
	moveq #0,d2
	bsr fz_dma
	movem.l (sp)+,d0-d2/a1
	rts

fz_tkcopy:			; copy D0 bytes from A0 to A1, padded with 0 to 4
	addq.l #3,d0
	lsr.l #2,d0
	bra .c1
.c:	move.l (a0)+,(a1)+
.c1:	subq.l #1,d0
	bcc .c			; (the padding: the compiles leave 0 after the end)
	rts

fz_tklims:			; the segments' ends for the compile at A0 (code, data, BSS
	move.l (a0),d0		; bases), from their room D4, D5, D6 (A0 kept)
	add.l d4,d0
	sub.l #$80,d0
	move.l d0,fv_dlim(a4)
	move.l 4(a0),d0
	add.l d5,d0
	sub.l #$80,d0
	move.l d0,fv_dtop(a4)
	move.l 8(a0),d0
	add.l d6,d0
	move.l d0,fv_btop(a4)
	rts

fz_tkdscan:			; the relocations in a segment: A0 and A1 its two compiles, D4
	moveq #0,d6		; its length, D3 its offset in the object; A3 the list, D5 the
.dl:	move.l d6,d0		; count (both advanced)
	addq.l #4,d0
	cmp.l d4,d0
	bhi .dt
	move.w (a0,d6.l),d0	; a word the same in both: not an address
	cmp.w (a1,d6.l),d0
	bne .dr
	addq.l #2,d6
	bra .dl
.dr:	move.l (a0,d6.l),d0	; (an address's high word always differs)
	move.l (a1,d6.l),d1
	sub.l d0,d1
	bsr fz_tkcls
	bcs fz_tkdiff
	move.l d6,d0
	add.l d3,d0
	or.l d2,d0
	move.l d0,(a3)+
	addq.l #1,d5
	addq.l #4,d6
	bra .dl
.dt:	cmp.l d4,d6		; the last bytes: the same
	bcc .r
	move.b (a0,d6.l),d0
	cmp.b (a1,d6.l),d0
	bne fz_tkdiff
	addq.l #1,d6
	bra .dt
.r:	rts

fz_tkcls:			; the address D0 (the first compile's) that moved D1: D2 = its
	move.l fv_tkcb(a4),d2	; segment (bits 30-31); carry set if it's none
	sub.l fv_tkca(a4),d2
	cmp.l d2,d1
	bne .d
	sub.l fv_tkca(a4),d0
	cmp.l fv_tkcl(a4),d0
	bhi .no
	moveq #0,d2
	rts
.d:	move.l fv_tkdb(a4),d2
	sub.l fv_tkda(a4),d2
	cmp.l d2,d1
	bne .b
	sub.l fv_tkda(a4),d0
	cmp.l fv_tkdl(a4),d0
	bhi .no
	move.l #$40000000,d2
	rts
.b:	move.l fv_tkbb(a4),d2
	sub.l fv_tkba(a4),d2
	cmp.l d2,d1
	bne .no
	sub.l fv_tkba(a4),d0
	cmp.l fv_tkbl(a4),d0
	bhi .no
	move.l #$80000000,d2
	rts
.no:	ori.b #1,ccr
	rts

fz_tkdiff:			; the two compiles aren't the same but for addresses
	bsr fz_tkback
	PSTR <"TURNKEY: the file compiles differently each time",13>
	THROWN -1

fz_tkpass:			; compile the file FZ_PATH2 with the segments at A0 (code, data
	move.l a0,-(sp)		; and BSS bases: fv_tkca or fv_tkcb), only the ROM's words
	move.l (a0)+,FZI_DP	; seen: fv_tkcl, fv_tkdl, fv_tkbl their lengths after it
	move.l (a0)+,fv_ddp(a4)
	move.l (a0),fv_bdp(a4)
	move.l #fz_lastrom,FZI_LATEST
	move.b #1,fv_split(a4)
	bsr fz_tkdefs
	move.l d7,-(a5)		; ( c-addr u ) INCLUDED, CATCHed
	pea FZ_PATH2+1
	move.l (sp)+,-(a5)
	moveq #0,d7
	move.b FZ_PATH2,d7
	lea fzx_included,a0
	bsr fz_catcha0
	clr.b fv_split(a4)
	move.l d7,d0
	move.l (a5)+,d7
	tst.l d0
	bne .err
	tst.l fv_state(a4)
	bne .open
	move.l (sp)+,a0
	move.l FZI_DP,d0
	move.l fv_ddp(a4),d1
	move.l fv_bdp(a4),d2
	sub.l (a0)+,d0
	sub.l (a0)+,d1
	sub.l (a0),d2
	movem.l d0-d2,fv_tkcl(a4)
	rts
.open:	moveq #-22,d0		; (a definition left open: control structure mismatch)
.err:	addq.l #4,sp
	clr.l fv_state(a4)	; (so the error doesn't take a definition out of the ROM's
	move.l d0,-(sp)		; dictionary)
	bsr fz_tkback
	move.l (sp)+,d0
	bra fz_throwd0

fz_tkback:			; the dictionary back as it was before TURNKEY
	move.l fv_tkdp(a4),FZI_DP
	move.l fv_tklt(a4),FZI_LATEST
	move.l fv_tkdl0(a4),fv_dlim(a4)
	clr.b fv_split(a4)
	rts

fz_tkname:			; FZ_PATH = FZ_PATH2 with the extension D0.B (EX.FS: EX.O),
	lea FZ_PATH2,a0		; or without one (D0 = 0)
	lea FZ_PATH,a1
	moveq #0,d1
	move.b (a0)+,d1		; D1: the length
	move.l d1,d2		; D2: where the extension starts (none: the end)
	moveq #0,d3
.s:	cmp.l d1,d3
	bcc .e
	move.b (a0,d3.l),d4
	cmp.b #'/',d4
	bne .s1
	move.l d1,d2		; (a point before a / isn't an extension)
.s1:	cmp.b #'.',d4
	bne .s2
	move.l d3,d2
.s2:	addq.l #1,d3
	bra .s
.e:	cmp.l #77,d2
	bls .1
	moveq #77,d2
.1:	move.b d2,d3
	tst.b d0
	beq .2
	addq.b #2,d3
.2:	move.b d3,(a1)+
	bra .c1
.c:	move.b (a0)+,(a1)+
.c1:	dbra d2,.c
	tst.b d0
	beq .r
	move.b #'.',(a1)+
	move.b d0,(a1)+
.r:	rts

fz_wrbin:			; write D1 bytes at A0 as the BIN file FZ_PATH, aux type D2.W
	moveq #$06,d0		; (THROWs an error)
fz_wrfile:			; (the same, the file type D0.B)
	movem.l d1/a0,-(sp)
	move.w d2,d1
	bsr fz_mkfile
	bcs .e
	bsr fz_open
	bcs .e
	move.b d0,fv_rref(a4)
	movem.l (sp)+,d1/a0
	moveq #-$35,d0
	bsr fz_rwall
	move.l d0,-(sp)
	move.b fv_rref(a4),d0
	bsr fz_close
	move.l (sp)+,d0
	tst.b d0
	bne .e2
	rts
.e:	addq.l #8,sp
.e2:	and.l #$ff,d0
	bra fz_throwd0

; name.S: the program disassembled (the monitor's disassembler at MONDIS), as vasm source
; that makes the same bytes. Labels: w_name for its words, Lnnnn for the places it jumps
; to and its addresses point at; the ROM's routines are equates: f_name for its words,
; fz_ names for a few others, rom_nnnnnn for the rest. Headers, strings and CREATEd data
; are DC lines. Pass 0 finds the labels and the ROM's routines, pass 1 writes the text.

MONDIS		equ $fc0404	; the 68000 monitor's disassembler (mrom.s)

fz_tksrc:			; write name.S from the object at A2: its code and data together
	cmp.w #$6000,MONDIS	; at the code's compile address (as if the data came after
	bne .r			; the code, the BSS after the data)
	move.l 16(a2),a1	; (the code's compile address)
	move.l a1,fv_tksb(a4)
	move.l 20(a2),d0	; the code and data, from the object
	addq.l #3,d0
	and.b #$fc,d0
	move.l d0,d3		; D3: where the data starts
	move.l 40(a2),d1
	addq.l #3,d1
	and.b #$fc,d1
	add.l d0,d1
	move.l d1,fv_tkil(a4)
	lea TKO_HDR(a2),a0
	move.l a0,-(sp)
	move.l d1,d0
	lsr.l #2,d0
	bra .cp1
.cp:	move.l (a0)+,(a1)+
.cp1:	subq.l #1,d0
	bcc .cp
	move.l a0,fv_tkrl(a4)	; the relocations: those into the data and BSS moved there
	move.l 32(a2),d5	; (and only their offsets left)
	move.l 36(a2),d1	; D1: how far the data moves,
	sub.l fv_tksb(a4),d1
	sub.l d3,d1
	move.l 44(a2),d2	; D2: the BSS
	sub.l fv_tksb(a4),d2
	sub.l fv_tkil(a4),d2
	move.l fv_tksb(a4),a1
	bra .x1
.x:	move.l (a0),d0
	move.l d0,d6
	and.l #$3fffffff,d0
	move.l d0,(a0)+
	btst #30,d6
	beq .x2
	sub.l d1,(a1,d0.l)
.x2:	btst #31,d6
	beq .x1
	sub.l d2,(a1,d0.l)
.x1:	subq.l #1,d5
	bcc .x
	move.l fv_tkil(a4),d4	; D4: how far labels go (the BSS's end)
	add.l 48(a2),d4
	move.l d4,fv_tklen(a4)
	move.l (sp)+,a0
	move.l 20(a2),fv_tkcl(a4)
	move.l fv_tkrl(a4),a0
	move.l 32(a2),d0
	lsl.l #2,d0
	add.l d0,a0
	move.l a0,d0
	addq.l #3,d0
	and.b #$fc,d0
	move.l d0,a0
	move.l a0,fv_tkhd(a4)	; the headers, newest first: (header, xt) offsets
	move.l 28(a2),d0
	add.l fv_tksb(a4),d0
	moveq #0,d5
.hw:	move.l d0,d1
	sub.l fv_tksb(a4),d1
	bcs .hd
	cmp.l d4,d1
	bcc .hd
	move.l a0,a3
	move.l d0,a0
	move.l (a0),d6		; (the link)
	bsr fz_hdrxt
	move.l a0,d0
	sub.l fv_tksb(a4),d0
	move.l a3,a0
	move.l d1,(a0)+
	move.l d0,(a0)+
	addq.l #1,d5
	move.l d6,d0
	bra .hw
.hd:	move.l d5,fv_tknh(a4)
	move.l fv_tkhd(a4),a1	; first to last
	move.l a0,a3
.rv:	lea -8(a3),a3
	cmp.l a1,a3
	bls .rd
	move.l (a1),d0
	move.l (a3),(a1)
	move.l d0,(a3)
	move.l 4(a1),d0
	move.l 4(a3),4(a1)
	move.l d0,4(a3)
	addq.l #8,a1
	bra .rv
.rd:	move.l a0,fv_tkmk(a4)	; the labels: none yet
	move.l d4,d0
	lsr.l #6,d0
	addq.l #2,d0
.mc:	clr.l (a0)+
	subq.l #1,d0
	bne .mc
	move.l a0,fv_tkrm(a4)
	clr.l fv_tknr(a4)
	lea 4096(a0),a0		; (512 of the ROM's routines at most)
	move.l a0,fv_tkt(a4)
	move.l a0,fv_tkp(a4)
	move.l fv_tkrl(a4),a1	; what the relocations point at gets a label
	move.l 32(a2),d5
	bra .m1
.m:	move.l (a1)+,d0
	move.l fv_tksb(a4),a0
	move.l (a0,d0.l),d0
	sub.l fv_tksb(a4),d0
	bsr fz_tkmark
.m1:	subq.l #1,d5
	bcc .m
	clr.b fv_tkps(a4)	; pass 0
	bsr fz_tkwalk
	move.b #1,fv_tkps(a4)	; pass 1
	lea .h1(pc),a0
	bsr fz_tks
	lea FZ_PATH2,a0
	moveq #0,d1
	move.b (a0)+,d1
	bsr fz_tkn
	lea .h2(pc),a0
	bsr fz_tks
	move.l fv_tkrm(a4),a3	; the ROM's routines
	move.l fv_tknr(a4),d5
	bra .q1
.q:	move.l a3,a1
	bsr fz_tkrname
	lea .equ(pc),a0
	bsr fz_tks
	move.l (a3),d0
	moveq #6,d1
	bsr fz_tkhex
	move.l 4(a3),d0
	beq .q2
	lea .cmt(pc),a0
	bsr fz_tks
	move.l d0,a0
	moveq #0,d1
	move.b 4(a0),d1
	and.b #$1f,d1
	addq.l #5,a0
	bsr fz_tkn
.q2:	bsr fz_tknl
	addq.l #8,a3
.q1:	subq.l #1,d5
	bcc .q
	lea .org(pc),a0
	bsr fz_tks
	move.l fv_tksb(a4),d0
	moveq #6,d1
	bsr fz_tkhex
	bsr fz_tknl
	bsr fz_tkwalk
	moveq #'S',d0		; write it: name.S
	bsr fz_tkname
	move.l fv_tkt(a4),a0
	move.l fv_tkp(a4),d1
	sub.l a0,d1
	moveq #$04,d0		; (TXT)
	moveq #0,d2
	bra fz_wrfile
.r:	rts
.h1:	dc.b "; Compiled by IML Forth's TURNKEY (68000) from ",0
.h2:	dc.b 13,"; The program as it was compiled: its code, then its data, with the",13
	dc.b "; BSS's labels after them (as if the three were together at the code's",13
	dc.b "; address: LINK moves each). Labels: w_ its words, L the places it",13
	dc.b "; jumps to and points at. It calls the Forth ROM's routines (the",13
	dc.b "; equates). The same bytes as the object's code and data:",13
	dc.b ";   vasmm68k_mot -Fbin -m68000 -no-opt -o name.bin name.s",13,13,0
.equ:	dc.b 9,"equ $",0
.cmt:	dc.b 9,"; ",0
.org:	dc.b 13,9,"org $",0
	even

fz_tkwalk:			; one pass over the program: its headers, code and data
	move.l fv_tkhd(a4),a0
	move.l a0,fv_tkhi(a4)
	move.l fv_tknh(a4),fv_tkhn(a4)
	moveq #-1,d0
	move.l d0,fv_tkx(a4)
	moveq #0,d0		; before the first header: data
	move.l fv_tkcl(a4),d1
	tst.l fv_tknh(a4)
	beq .d0
	move.l (a0),d1
.d0:	bsr fz_tkdata
.l:	subq.l #1,fv_tkhn(a4)
	bcs .e
	move.l fv_tkhi(a4),a0
	move.l a0,fv_tkce(a4)
	move.l (a0)+,d2		; D2: the header
	move.l (a0)+,d3		; D3: the xt
	move.l fv_tkcl(a4),d4	; D4: the next header (or the code's end)
	tst.l fv_tkhn(a4)
	beq .1
	move.l (a0),d4
.1:	move.l a0,fv_tkhi(a4)
	move.l d3,fv_tkx(a4)
	move.l d2,d0
	bsr fz_tkhdr
	move.l d4,d5		; D5: the end of the code. CREATE, VARIABLE and DOES>
	move.l fv_tksb(a4),a1		; (MOVE.L D7,-(A5) MOVE.L #body,D7 RTS NOP NOP, or a JMP)
	add.l d3,a1		; and VALUE (MOVE.L body,D7 RTS NOP): data after 14 or
	cmp.w #$2b07,(a1)	; 12 bytes
	bne .c
	move.l 4(a1),d0
	sub.l fv_tksb(a4),d0
	sub.l d3,d0
	cmp.w #$2e3c,2(a1)
	bne .v
	cmp.l #14,d0
	bne .c
	moveq #14,d5
	add.l d3,d5
	bra .c
.v:	cmp.w #$2e39,2(a1)
	bne .c
	cmp.l #12,d0
	bne .c
	moveq #12,d5
	add.l d3,d5
.c:	cmp.l d4,d5
	bls .c2
	move.l d4,d5
.c2:	move.l d3,d0
	move.l d5,d1
	bsr fz_tkcode
	move.l d5,d0
	move.l d4,d1
	bsr fz_tkdata
	bra .l
.e:	move.l fv_tkcl(a4),d0	; the data segment (the code's padding first)
	move.l fv_tkil(a4),d1
	bsr fz_tkdata
	move.l fv_tkil(a4),d2	; labels after it (the BSS): equates
.b:	cmp.l fv_tklen(a4),d2
	bhi .r
	move.l d2,d0		; (32 words with no label: a long of the marks 0)
	and.w #63,d0
	bne .b1
	move.l d2,d0
	lsr.l #4,d0
	move.l fv_tkmk(a4),a0
	tst.l (a0,d0.l)
	bne .b1
	add.l #64,d2
	bra .b
.b1:	move.l d2,d0
	bsr fz_tkmarked
	beq .bn
	moveq #'L',d0
	bsr fz_tkc
	move.l d2,d0
	bsr fz_tkoff
	lea .eq(pc),a0
	bsr fz_tks
	move.l d2,d0
	sub.l fv_tkil(a4),d0
	moveq #6,d1
	bsr fz_tkhex
	bsr fz_tknl
.bn:	addq.l #2,d2
	bra .b
.r:	rts
.eq:	dc.b 9,"equ *+$",0
	even

fz_tkhdr:			; a header (at the offset D0) as DC lines
	movem.l d0-d6/a0-a3,-(sp)
	move.l d0,d2
	bsr fz_tknl
	lea .sc(pc),a0
	bsr fz_tks
	move.l fv_tksb(a4),a3
	add.l d2,a3
	moveq #0,d3
	move.b 4(a3),d3
	and.b #$1f,d3
	lea 5(a3),a0
	move.l d3,d1
	bsr fz_tkn
	bsr fz_tknl
	move.l d2,d0
	bsr fz_tkdef
	lea .dl(pc),a0		; the link
	bsr fz_tks
	move.l d2,d0
	bsr fz_tkdlong
	bsr fz_tknl
	lea .db(pc),a0		; the flags and length
	bsr fz_tks
	moveq #'$',d0
	bsr fz_tkc
	moveq #0,d0
	move.b 4(a3),d0
	moveq #2,d1
	bsr fz_tkhex
	bsr fz_tknl
	lea .db(pc),a0		; the name
	bsr fz_tks
	lea 5(a3),a0
	move.l d3,d1
	bsr fz_tkbytes
	btst #0,d3		; (5 + length odd: a byte to make it even)
	bne .2
	lea .pad(pc),a0
	bsr fz_tks
.2:	bsr fz_tknl
	lea .dw(pc),a0		; the inline length
	bsr fz_tks
	move.l fv_tkx(a4),d0
	move.l fv_tksb(a4),a0
	move.w -2(a0,d0.l),d0
	moveq #4,d1
	bsr fz_tkhex
	bsr fz_tknl
	movem.l (sp)+,d0-d6/a0-a3
	rts
.sc:	dc.b "; ",0
.dl:	dc.b 9,"dc.l ",0
.db:	dc.b 9,"dc.b ",0
.dw:	dc.b 9,"dc.w $",0
.pad:	dc.b ",0",0
	even

fz_tkcode:			; the code from the offset D0 to D1, disassembled
	movem.l d0-d6/a0-a3,-(sp)
	move.l d0,d2		; D2: here, D3: the end
	move.l d1,d3
.l:	cmp.l d3,d2
	bcc .r
	move.l d2,d0
	bsr fz_tkdef
	move.l fv_tksb(a4),a0
	add.l d2,a0
	move.l a0,fv_tkia(a4)
	move.l a4,-(sp)
	move.l a0,a4
	jsr MONDIS
	move.l a4,d0
	move.l (sp)+,a4
	move.l d0,fv_tkie(a4)
	sub.l fv_tksb(a4),d0
	cmp.l d3,d0		; (past the end: the rest is data)
	bhi .past
	move.l d0,d4		; D4: the next instruction
	bsr fz_tkins
	move.l d2,d0		; labels inside the instruction (equ *-n)
.in:	addq.l #2,d0
	cmp.l d4,d0
	bcc .in2
	bsr fz_tkmarked
	beq .in
	bsr fz_tkequ
	bra .in
.in2:	move.l fv_tksb(a4),a1		; JSR to a routine with a string after the call
	cmp.w #$4eb9,(a1,d2.l)
	bne .n
	move.l 2(a1,d2.l),d0
	lea fz_tkstrs(pc),a0
.s:	move.l (a0)+,d1
	beq .n
	cmp.l d0,d1
	bne .s
	moveq #0,d0		; the counted string, then a byte to make it even
	move.b (a1,d4.l),d0
	addq.l #2,d0
	add.l d4,d0
	and.b #$fe,d0
	cmp.l d3,d0
	bhi .n
	move.l d0,d5
	lea .db(pc),a0
	bsr fz_tks
	lea (a1,d4.l),a0
	moveq #0,d1
	move.b (a0),d1
	addq.l #1,d1
	move.l d5,d0
	sub.l d4,d0
	cmp.l d0,d1
	beq .s2
	bsr fz_tkbytes
	lea .pad(pc),a0
	bsr fz_tks
	bra .s3
.s2:	bsr fz_tkbytes
.s3:	bsr fz_tknl
	move.l d5,d2
	bra .l
.n:	move.l d4,d2
	bra .l
.past:	move.l d2,d0
	move.l d3,d1
	bsr fz_tkdata
.r:	movem.l (sp)+,d0-d6/a0-a3
	rts
.db:	dc.b 9,"dc.b ",0
.pad:	dc.b ",0",0
	even
fz_tkstrs:	dc.l fz_dotq,fz_slit,fz_clit,fz_abq,0

fz_tkequ:			; the label at the offset D0, inside the instruction that ends
	movem.l d0-d1/a0,-(sp)	; at fv_tkie: Lnnnn equ *-n
	move.l d0,d1
	moveq #'L',d0
	bsr fz_tkc
	move.l d1,d0
	bsr fz_tkoff
	lea .e(pc),a0
	bsr fz_tks
	move.l fv_tkie(a4),d0
	sub.l fv_tksb(a4),d0
	sub.l d1,d0
	moveq #2,d1
	bsr fz_tkhex
	bsr fz_tknl
	movem.l (sp)+,d0-d1/a0
	rts
.e:	dc.b 9,"equ *-$",0
	even

fz_tkdata:			; the data from the offset D0 to D1: DC lines (DC.L for an
	movem.l d0-d6/a0-a3,-(sp)	; address, DCB.B for a run of zeros)
	move.l d0,d2
	move.l d1,d3
	move.l fv_tksb(a4),a3
.l:	cmp.l d3,d2
	bcc .r
	move.l d2,d0
	bsr fz_tkdef
	bsr fz_tkisrel
	bne .nr
	move.l d2,d0
	addq.l #4,d0
	cmp.l d3,d0
	bhi .nr
	lea .dl(pc),a0
	bsr fz_tks
	move.l d2,d0
	bsr fz_tkdlong
	bsr fz_tknl
	addq.l #4,d2
	bra .l
.nr:	move.l d2,d4		; zeros: how many?
.z:	cmp.l d3,d4
	bcc .z2
	tst.b (a3,d4.l)
	bne .z2
	addq.l #1,d4
	btst #0,d4
	bne .z
	move.l d4,d0
	bsr fz_tkmarked
	bne .z2
	bsr fz_tkisrel
	bne .z
.z2:	move.l d4,d0
	sub.l d2,d0
	cmp.l #8,d0
	bcs .w
	lea .dz(pc),a0
	bsr fz_tks
	moveq #6,d1
	bsr fz_tkhex
	lea .dz2(pc),a0
	bsr fz_tks
	move.l d4,d2
	bra .l
.w:	move.l d3,d0		; words: up to 8 on a line
	sub.l d2,d0
	cmp.l #2,d0
	bcs .b
	btst #0,d2
	bne .b
	lea .dw(pc),a0
	bsr fz_tks
	moveq #7,d5
.w1:	moveq #'$',d0
	bsr fz_tkc
	move.w (a3,d2.l),d0
	moveq #4,d1
	bsr fz_tkhex
	addq.l #2,d2
	move.l d3,d0
	sub.l d2,d0
	cmp.l #2,d0
	bcs .w2
	move.l d2,d0
	bsr fz_tkmarked
	bne .w2
	bsr fz_tkisrel
	beq .w2
	tst.l (a3,d2.l)		; (a run of zeros next: stop)
	beq .w2
	subq.l #1,d5
	beq .w2
	moveq #',',d0
	bsr fz_tkc
	bra .w1
.w2:	bsr fz_tknl
	bra .l
.b:	lea .db(pc),a0
	bsr fz_tks
	moveq #'$',d0
	bsr fz_tkc
	move.b (a3,d2.l),d0
	moveq #2,d1
	bsr fz_tkhex
	bsr fz_tknl
	addq.l #1,d2
	bra .l
.r:	movem.l (sp)+,d0-d6/a0-a3
	rts
.dl:	dc.b 9,"dc.l ",0
.dw:	dc.b 9,"dc.w ",0
.db:	dc.b 9,"dc.b ",0
.dz:	dc.b 9,"dcb.b $",0
.dz2:	dc.b ",0",13,0
	even

fz_tkdlong:			; the long at the offset D0: a label (an address) or hex
	movem.l d0-d1/a0,-(sp)
	move.l fv_tksb(a4),a0
	move.l (a0,d0.l),d1
	bsr fz_tkisrel
	bne .h
	move.l d1,d0
	sub.l fv_tksb(a4),d0
	bsr fz_tklab
	bra .r
.h:	moveq #'$',d0
	bsr fz_tkc
	move.l d1,d0
	moveq #8,d1
	bsr fz_tkhex
.r:	movem.l (sp)+,d0-d1/a0
	rts

fz_tkins:			; the instruction text A0 (the disassembler's), its numbers
	movem.l d0-d6/a0-a3,-(sp)	; made labels and names: a line
	move.l a0,a2
	moveq #9,d0
	bsr fz_tkc
	moveq #0,d5		; D5: a branch (its number is a target)
	cmp.b #'D',(a2)
	bne .b1
	cmp.b #'B',1(a2)
	bne .mn
	moveq #1,d5
	bra .mn
.b1:	cmp.b #'B',(a2)
	bne .mn
	moveq #1,d5
	lea .nb(pc),a0		; (not BCHG BCLR BSET BTST)
.b2:	tst.b (a0)
	beq .mn
	move.b 1(a2),d0
	cmp.b (a0)+,d0
	bne .b3
	move.b 2(a2),d0
	cmp.b (a0)+,d0
	bne .b4
	move.b 3(a2),d0
	cmp.b (a0)+,d0
	bne .b2
	moveq #0,d5
	bra .mn
.b3:	addq.l #1,a0
.b4:	addq.l #1,a0
	bra .b2
.mn:	move.b (a2)+,d0		; the mnemonic
	beq .end
	cmp.b #' ',d0
	beq .sp
	bsr fz_tkc
	bra .mn
.sp:	cmp.b #' ',(a2)
	bne .ops
	addq.l #1,a2
	bra .sp
.ops:	tst.b (a2)
	beq .end
	moveq #9,d0
	bsr fz_tkc
.o:	move.b (a2)+,d0
	beq .end
	cmp.b #'$',d0
	beq .num
	bsr fz_tkc
	bra .o
.num:	move.l a2,a3		; A3: its digits, D2: how many, D1: its value
	moveq #0,d1
	moveq #0,d2
.h:	move.b (a2),d0
	sub.b #'0',d0
	bcs .hd
	cmp.b #10,d0
	bcs .h1
	sub.b #'A'-'0'-10,d0
	cmp.b #10,d0
	bcs .hd
	cmp.b #16,d0
	bcc .hd
.h1:	lsl.l #4,d1
	or.b d0,d1
	addq.l #1,a2
	addq.l #1,d2
	bra .h
.hd:	cmp.b #'#',-2(a3)	; #n: an immediate
	beq .imm
	cmp.b #'.',(a2)		; n.W: absolute short, ($n).w
	bne .n1
	cmp.b #'W',1(a2)
	bne .n1
	addq.l #2,a2
	moveq #'(',d0
	bsr fz_tkc
	bsr .dig
	lea .w(pc),a0
	bsr fz_tks
	bra .o
.n1:	cmp.b #'(',(a2)
	bne .n2
	cmp.b #'P',1(a2)	; n(PC: PC relative, a target
	beq .tgt
	bra .copy		; n(An): a displacement
.n2:	tst.b d5
	bne .tgt
	cmp.l #8,d2		; 8 digits: absolute long, ($n).l
	bne .copy
	bsr fz_tkaddr
	bcc .o
	moveq #'(',d0
	bsr fz_tkc
	bsr .dig
	lea .l(pc),a0
	bsr fz_tks
	bra .o
.imm:	bsr fz_tkaddr
	bcc .o
	bra .copy
.tgt:	move.l d1,d0		; in the program: a label
	sub.l fv_tksb(a4),d0
	cmp.l fv_tklen(a4),d0
	bhi .t2
	bsr fz_tklab
	bra .o
.t2:	move.l d1,d0
	bsr fz_tkrom
	bcc .o
.copy:	bsr .dig
	bra .o
.end:	bsr fz_tknl
	movem.l (sp)+,d0-d6/a0-a3
	rts
.dig:	moveq #'$',d0		; $ and the digits as they were
	bsr fz_tkc
	move.l a3,a0
	move.l d2,d1
	bra fz_tkn
.nb:	dc.b "CHGCLRSETTST",0
.w:	dc.b ").w",0
.l:	dc.b ").l",0
	even

fz_tkaddr:			; the address D1 in the instruction: a label (in the program,
	movem.l d0/a0,-(sp)	; with a relocation in the instruction) or the ROM's routine:
	move.l d1,d0		; carry clear. Carry set: neither (nothing written)
	sub.l fv_tksb(a4),d0
	cmp.l fv_tklen(a4),d0
	bhi .rom
	move.l fv_tkia(a4),d0
	sub.l fv_tksb(a4),d0
	bsr fz_tklb
	move.l fv_tkn(a4),d0
	lsl.l #2,d0
	add.l fv_tkrl(a4),d0
	cmp.l d0,a0
	bcc .no
	move.l fv_tkie(a4),d0
	sub.l fv_tksb(a4),d0
	cmp.l (a0),d0
	bls .no
	move.l d1,d0
	sub.l fv_tksb(a4),d0
	bsr fz_tklab
	andi.b #$fe,ccr
	bra .r
.rom:	move.l d1,d0
	bsr fz_tkrom
	bra .r
.no:	ori.b #1,ccr
.r:	movem.l (sp)+,d0/a0
	rts

fz_tkrom:			; D0 in the ROM: pass 0 lists it, pass 1 writes its name;
	movem.l d0-d3/a0-a1,-(sp)	; carry clear. Carry set: not the ROM (nothing written)
	cmp.l #FZ_KBASE,d0
	bcs .no
	cmp.l #fz_kend,d0
	bcc .no
	move.l fv_tkrm(a4),a1
	move.l fv_tknr(a4),d1
	bra .f1
.f:	cmp.l (a1),d0
	beq .got
	addq.l #8,a1
.f1:	subq.l #1,d1
	bcc .f
	tst.b fv_tkps(a4)	; (pass 1: not listed, no room for it)
	bne .no
	cmp.l #512,fv_tknr(a4)
	bcc .no
	move.l d0,(a1)		; list it, with the header of the ROM's word with this xt
	clr.l 4(a1)
	move.l d0,d2
	move.l #fz_lastrom,d1
.w:	tst.l d1
	beq .nw
	move.l d1,a0
	move.l (a0),d3
	bsr fz_hdrxt
	cmp.l a0,d2
	beq .hw
	move.l d3,d1
	bra .w
.hw:	move.l d1,4(a1)
.nw:	addq.l #1,fv_tknr(a4)
	bra .ok
.got:	tst.b fv_tkps(a4)
	beq .ok
	bsr fz_tkrname
.ok:	andi.b #$fe,ccr
	bra .r
.no:	ori.b #1,ccr
.r:	movem.l (sp)+,d0-d3/a0-a1
	rts

fz_tkrname:			; the name of the ROM's routine A1 (an entry in the list)
	movem.l d0-d1/a0-a3,-(sp)
	move.l 4(a1),d0
	beq .i
	move.l d0,a3		; a word: f_name
	moveq #'f',d0
	bsr fz_tkc
	moveq #'_',d0
	bsr fz_tkc
	bsr fz_tksan
	bra .r
.i:	lea fz_tkint(pc),a0	; one of the others with a name
.il:	move.l (a0)+,d0
	beq .x
	cmp.l (a1),d0
	beq .is
.is1:	tst.b (a0)+
	bne .is1
	move.l a0,d0
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,a0
	bra .il
.is:	bsr fz_tks
	bra .r
.x:	lea .rom(pc),a0		; rom_nnnnnn
	bsr fz_tks
	move.l (a1),d0
	moveq #6,d1
	bsr fz_tkhex
.r:	movem.l (sp)+,d0-d1/a0-a3
	rts
.rom:	dc.b "rom_",0
	even
fz_tkint:	dc.l fz_dotq
	dc.b "fz_dotq",0
	even
	dc.l fz_slit
	dc.b "fz_slit",0
	even
	dc.l fz_clit
	dc.b "fz_clit",0
	even
	dc.l fz_abq
	dc.b "fz_abq",0
	even
	dc.l fz_does
	dc.b "fz_does",0
	even
	dc.l fz_dnset
	dc.b "fz_dnset",0
	even
	dc.l fz_domark
	dc.b "fz_domark",0
	even
	dc.l 0

fz_tklab:			; the label for the offset D0: pass 0 marks it, pass 1 writes
	movem.l d0-d1/a0,-(sp)	; it (w_name for an xt, else Lnnnn; an odd offset is the
	bclr #0,d0		; label before it +1: labels are on words)
	tst.b fv_tkps(a4)
	bne .p
	bsr fz_tkmark
	bra .r
.p:	move.l fv_tkhd(a4),a0
	move.l fv_tknh(a4),d1
	bra .x1
.x:	cmp.l 4(a0),d0
	beq .nm
	addq.l #8,a0
.x1:	subq.l #1,d1
	bcc .x
	move.l d0,d1
	moveq #'L',d0
	bsr fz_tkc
	move.l d1,d0
	bsr fz_tkoff
	bra .r
.nm:	bsr fz_tkwname
.r:	tst.b fv_tkps(a4)
	beq .r2
	btst #0,3(sp)
	beq .r2
	moveq #'+',d0
	bsr fz_tkc
	moveq #'1',d0
	bsr fz_tkc
.r2:	movem.l (sp)+,d0-d1/a0
	rts

fz_tkdef:			; the label at the offset D0, if there's one: a line
	movem.l d0-d1/a0,-(sp)
	cmp.l fv_tkx(a4),d0
	bne .m
	move.l fv_tkce(a4),a0
	bsr fz_tkwname
	bra .c
.m:	bsr fz_tkmarked
	beq .r
	move.l d0,d1
	moveq #'L',d0
	bsr fz_tkc
	move.l d1,d0
	bsr fz_tkoff
.c:	moveq #':',d0
	bsr fz_tkc
	bsr fz_tknl
.r:	movem.l (sp)+,d0-d1/a0
	rts

fz_tkwname:			; w_name of the program's word A0 (an entry: header, xt):
	movem.l d0-d4/a0-a3,-(sp)	; _xt after it if another word has the same name
	move.l a0,a2
	moveq #'w',d0
	bsr fz_tkc
	moveq #'_',d0
	bsr fz_tkc
	move.l fv_tksb(a4),a3
	add.l (a2),a3
	bsr fz_tksan
	move.l fv_tkhd(a4),a0
	move.l fv_tknh(a4),d4
	bra .d1
.d:	cmp.l a0,a2
	beq .dn
	move.l fv_tksb(a4),a1
	add.l (a0),a1
	moveq #0,d0		; the same name?
	move.b 4(a1),d0
	and.b #$1f,d0
	moveq #0,d1
	move.b 4(a3),d1
	and.b #$1f,d1
	cmp.b d0,d1
	bne .dn
	subq.w #1,d0
.c:	move.b 5(a1,d0.w),d1
	cmp.b 5(a3,d0.w),d1
	bne .dn
	dbra d0,.c
	moveq #'_',d0
	bsr fz_tkc
	move.l 4(a2),d0
	bsr fz_tkoff
	bra .r
.dn:	addq.l #8,a0
.d1:	subq.l #1,d4
	bcc .d
.r:	movem.l (sp)+,d0-d4/a0-a3
	rts

fz_tksan:			; the name of the header A3 as letters a label can have:
	movem.l d0-d2/a0-a1,-(sp)	; lower case, and a word for each other character
	moveq #0,d2
	move.b 4(a3),d2
	and.b #$1f,d2
	lea 5(a3),a1
	bra .n
.l:	move.b (a1)+,d0
	cmp.b #'A',d0
	bcs .o
	cmp.b #'Z',d0
	bhi .lc
	add.b #32,d0
	bra .put
.lc:	cmp.b #'_',d0
	beq .put
	cmp.b #'a',d0
	bcs .o
	cmp.b #'z',d0
	bls .put
.o:	cmp.b #'0',d0
	bcs .s
	cmp.b #'9',d0
	bls .put
.s:	lea fz_tksym(pc),a0	; a symbol: its word
.sl:	move.b (a0)+,d1
	beq .hx
	cmp.b d0,d1
	beq .sw
.ss:	tst.b (a0)+
	bne .ss
	bra .sl
.sw:	bsr fz_tks
	bra .n
.hx:	moveq #2,d1		; (else its hex)
	and.l #$ff,d0
	bsr fz_tkhex
	bra .n
.put:	bsr fz_tkc
.n:	dbra d2,.l
	movem.l (sp)+,d0-d2/a0-a1
	rts
fz_tksym:	dc.b ".dot",0,"+plus",0,"-minus",0,"*star",0,"/slash",0,"@fetch",0
	dc.b "!store",0,"<lt",0,">gt",0,"=eq",0,39,"tick",0,34,"quote",0,",comma",0
	dc.b "?query",0,"#num",0,"(lp",0,")rp",0,"[lb",0,"]rb",0,":colon",0
	dc.b ";semi",0,"&amp",0,"%pct",0,"$dollar",0,"^hat",0,"~tilde",0,"|bar",0
	dc.b 92,"bslash",0,"{lc",0,"}rc",0,0
	even

fz_tkmark:			; a label at the offset D0 (0 to the length). Keeps every
	movem.l d0-d1/a0,-(sp)	; register
	cmp.l fv_tklen(a4),d0
	bhi .r
	lsr.l #1,d0
	move.l d0,d1
	lsr.l #3,d0
	move.l fv_tkmk(a4),a0
	bset d1,(a0,d0.l)
.r:	movem.l (sp)+,d0-d1/a0
	rts

fz_tkmarked:			; NE if there's a label at the offset D0. Keeps every register
	movem.l d0-d1/a0,-(sp)
	cmp.l fv_tklen(a4),d0
	bhi .no
	btst #0,d0
	bne .no
	lsr.l #1,d0
	move.l d0,d1
	lsr.l #3,d0
	move.l fv_tkmk(a4),a0
	btst d1,(a0,d0.l)
	bra .r
.no:	cmp.b d0,d0		; (EQ)
.r:	movem.l (sp)+,d0-d1/a0
	rts

fz_tklb:			; A0 = the first relocation at the offset D0 or after it (or
	movem.l d1-d3,-(sp)	; the end of the list). Keeps the rest
	move.l fv_tkrl(a4),a0
	move.l fv_tkn(a4),d1
.l:	tst.l d1
	beq .r
	move.l d1,d2
	lsr.l #1,d2
	move.l d2,d3
	lsl.l #2,d3
	cmp.l (a0,d3.l),d0
	bls .lo
	lea 4(a0,d3.l),a0
	sub.l d2,d1
	subq.l #1,d1
	bra .l
.lo:	move.l d2,d1
	bra .l
.r:	movem.l (sp)+,d1-d3
	rts

fz_tkisrel:			; EQ if a relocation is at the offset D0. Keeps every register
	movem.l d1/a0,-(sp)
	bsr fz_tklb
	move.l fv_tkn(a4),d1
	lsl.l #2,d1
	add.l fv_tkrl(a4),d1
	cmp.l d1,a0
	bcc .no
	cmp.l (a0),d0
	bra .r
.no:	tst.l fv_tkrl(a4)	; (NE)
.r:	movem.l (sp)+,d1/a0
	rts

fz_tkoff:			; the offset D0 in hex (4 digits, or 6). Keeps every register
	movem.l d0-d1,-(sp)
	moveq #4,d1
	cmp.l #$10000,d0
	bcs .1
	moveq #6,d1
.1:	bsr fz_tkhex
	movem.l (sp)+,d0-d1
	rts

fz_tkhex:			; D0 in hex, D1 digits. Keeps every register
	movem.l d0-d2,-(sp)
	move.l d0,d2
	move.l d1,d0
	lsl.l #2,d0
	ror.l d0,d2		; (the first digit at the top)
	subq.w #1,d1
.l:	rol.l #4,d2
	move.b d2,d0
	and.b #15,d0
	add.b #'0',d0
	cmp.b #'9',d0
	bls .p
	addq.b #7,d0
.p:	bsr fz_tkc
	dbra d1,.l
	movem.l (sp)+,d0-d2
	rts

fz_tkbytes:			; D1 bytes at A0 for DC.B: "text" and $nn, with commas
	movem.l d0-d3/a0,-(sp)
	moveq #0,d2		; D2: in quotes
	moveq #0,d3		; D3: something written
	bra .n
.l:	move.b (a0)+,d0
	cmp.b #' ',d0
	bcs .x
	cmp.b #126,d0
	bhi .x
	cmp.b #'"',d0
	beq .x
	tst.b d2
	bne .p
	tst.b d3
	beq .q
	move.b d0,-(sp)
	moveq #',',d0
	bsr fz_tkc
	move.b (sp)+,d0
.q:	move.b d0,-(sp)
	moveq #'"',d0
	bsr fz_tkc
	move.b (sp)+,d0
	moveq #1,d2
.p:	bsr fz_tkc
	moveq #1,d3
	bra .n
.x:	tst.b d2
	beq .x1
	move.b d0,-(sp)
	moveq #'"',d0
	bsr fz_tkc
	move.b (sp)+,d0
	moveq #0,d2
.x1:	tst.b d3
	beq .x2
	move.b d0,-(sp)
	moveq #',',d0
	bsr fz_tkc
	move.b (sp)+,d0
.x2:	move.b d0,-(sp)
	moveq #'$',d0
	bsr fz_tkc
	moveq #0,d0
	move.b (sp)+,d0
	move.l d1,-(sp)
	moveq #2,d1
	bsr fz_tkhex
	move.l (sp)+,d1
	moveq #1,d3
.n:	dbra d1,.l
	tst.b d2
	beq .r
	moveq #'"',d0
	bsr fz_tkc
.r:	movem.l (sp)+,d0-d3/a0
	rts

fz_tkn:				; D1 characters at A0. Keeps every register
	movem.l d0-d1/a0,-(sp)
	bra .n
.l:	move.b (a0)+,d0
	bsr fz_tkc
.n:	dbra d1,.l
	movem.l (sp)+,d0-d1/a0
	rts

fz_tks:				; the zero terminated string A0. Keeps every register
	movem.l d0/a0,-(sp)
.l:	move.b (a0)+,d0
	beq .r
	bsr fz_tkc
	bra .l
.r:	movem.l (sp)+,d0/a0
	rts

fz_tknl:			; a return. Keeps every register
	move.l d0,-(sp)
	moveq #13,d0
	bsr fz_tkc
	move.l (sp)+,d0
	rts

fz_tkc:				; the character D0 (pass 1 only). Keeps every register
	tst.b fv_tkps(a4)
	beq .r
	move.l a0,-(sp)
	move.l fv_tkp(a4),a0
	move.b d0,(a0)+
	move.l a0,fv_tkp(a4)
	cmpa.l fv_dlim(a4),a0
	bcc .full
	move.l (sp)+,a0
.r:	rts
.full:	move.l (sp)+,a0
	bra fz_dfull

	HEAD fzx_link,0,"LINK"		; LINK name: name.O as the BIN file name, to run at the
	moveq #0,d0		; object's ORG ($010000 if it has none)
	bra fz_link

	HEAD fzx_linkat,0,"LINKAT"	; ( addr "name" -- ) the same, to run at addr
	move.l d7,d0
	move.l (a5)+,d7
	tst.l d0
	beq fz_lkbad
fz_link:			; (D0: the address, 0 for the object's)
	move.l d0,-(sp)
	bsr fz_pname
	beq fz_noname
	bsr fz_setpath2
	moveq #'O',d0
	bsr fz_tkname
	bsr fz_open
	bcs .e
	move.b d0,fv_rref(a4)
	move.l FZI_DP,d0	; the object goes in the free memory (fz_open used A2)
	add.l #$103,d0
	and.b #$fc,d0
	move.l d0,a2
	move.l a2,a0		; the header
	moveq #TKO_HDR,d1
	moveq #-$36,d0
	bsr fz_rwall
	bcs .ec
	cmp.l #"IMLO",(a2)
	bne .notob
	cmp.w #$0102,4(a2)
	bne .notob
	move.l fz_ksig1,d0	; for this ROM?
	cmp.l 8(a2),d0
	bne .rom
	move.l fz_ksig2,d0
	cmp.l 12(a2),d0
	bne .rom
	move.l 20(a2),d4	; D4: the code's length, padded to 4
	addq.l #3,d4
	and.b #$fc,d4
	move.l 40(a2),d1	; D1: the code, data and relocations
	addq.l #3,d1
	and.b #$fc,d1
	add.l d4,d1
	move.l d1,d5		; D5: the code and data
	move.l 32(a2),d0
	lsl.l #2,d0
	add.l d0,d1
	move.l a2,d0		; (room for it, and for the BIN after it)
	add.l d1,d0
	add.l d1,d0
	add.l #$f00,d0
	cmp.l fv_dlim(a4),d0
	bcc .full
	lea TKO_HDR(a2),a0
	moveq #-$36,d0
	bsr fz_rwall
	bcs .ec
	move.b fv_rref(a4),d0
	bsr fz_close
	move.l (sp)+,d6		; D6: where it goes (ORG)
	bne .o
	move.l 52(a2),d6
	bne .o
	move.l #$010000,d6
.o:	btst #0,d6
	bne fz_lkbad
	cmp.l #$010000,d6
	bcs .low
	lea TKO_HDR(a2,d5.l),a6	; A6: the BIN, after the object (its relocations)
	move.l 32(a2),d0
	lsl.l #2,d0
	add.l d0,a6
	move.l a6,d0
	addq.l #3,d0
	and.b #$fc,d0
	move.l d0,a6
	lea fzl_start(pc),a0
	move.l a6,a1
	move.w #FZL_LEN/2-1,d0
.c:	move.w (a0)+,(a1)+
	dbra d0,.c
	move.l fz_ksig1,fzl_sig1-fzl_start(a6)
	move.l fz_ksig2,fzl_sig2-fzl_start(a6)
	lea fzl_entry-fzl_start(a6),a3	; A3: the parameters
	move.l d6,d3		; D3: the code's address
	add.l #FZL_LEN,d3
	move.l 24(a2),d0
	add.l d3,d0
	move.l d0,(a3)		; the word it runs
	move.l d3,d0		; the data as loaded: after the code
	add.l d4,d0
	move.l d0,8(a3)
	move.l 60(a2),d1	; where it runs (DATAORG, or there)
	bne .d1
	move.l d0,d1
.d1:	btst #0,d1
	bne fz_lkbad
	move.l d1,12(a3)
	move.l 40(a2),16(a3)
	move.l 64(a2),d0	; the BSS (BSSORG, or after the data)
	bne .b1
	move.l d1,d0
	add.l 40(a2),d0
	addq.l #3,d0
	and.b #$fc,d0
.b1:	btst #0,d0
	bne fz_lkbad
	move.l d0,20(a3)
	move.l 48(a2),24(a3)
	move.l 56(a2),d0	; the top: HEAPTOP + 1, to 4 (and in $010000-$CFFFFF)
	addq.l #1,d0
	and.b #$fc,d0
	cmp.l #FZ_RS0,d0
	bhi .win
	move.l d0,28(a3)
	move.l 68(a2),d0	; the stacks' sizes, to 4 (256 at least)
	bsr .sz
	move.l d0,32(a3)
	move.l 72(a2),d0
	bsr .sz
	move.l d0,36(a3)
	move.l 28(a3),d2	; D2: the heap's top (the stacks below the top)
	sub.l 32(a3),d2
	bcs .win
	sub.l 36(a3),d2
	bcs .win
	move.l d3,d0		; HERE: past the code, the data and the BSS (and the data as
	add.l 20(a2),d0		; loaded), to 4
	move.l 12(a3),d1
	add.l 16(a3),d1
	bsr .max
	move.l 20(a3),d1
	add.l 24(a3),d1
	bsr .max
	move.l 8(a3),d1
	add.l 16(a3),d1
	bsr .max
	addq.l #3,d0
	and.b #$fc,d0
	move.l d0,4(a3)
	add.l #$100,d0		; (and 256 bytes free under the heap at least)
	cmp.l d2,d0
	bhi .win
	cmp.l 12(a3),d6		; the data and BSS in the window, and not over the code or
	bhi .win		; each other
	cmp.l 20(a3),d6
	bhi .win
	move.l d6,d0		; (the code: from the start)
	move.l d3,d1
	add.l 20(a2),d1
	move.l 12(a3),d2
	move.l 16(a3),d4
	add.l d2,d4
	bsr .ovl
	move.l 20(a3),d2
	move.l 24(a3),d4
	add.l d2,d4
	bsr .ovl
	move.l 12(a3),d0
	move.l 16(a3),d1
	add.l d0,d1
	bsr .ovl
	lea TKO_HDR(a2),a0	; the code and data, then their addresses made right
	lea FZL_LEN(a6),a1
	move.l d5,d0
	lsr.l #2,d0
	bra .p1
.p:	move.l (a0)+,(a1)+
.p1:	subq.l #1,d0
	bcc .p
	lea FZL_LEN(a6),a1
	move.l 32(a2),d4
	bra .r1
.r:	move.l (a0)+,d0
	move.l d3,d1		; the code: + (its address - where it was compiled)
	sub.l 16(a2),d1
	btst #30,d0
	beq .r2
	move.l 12(a3),d1	; the data
	sub.l 36(a2),d1
.r2:	btst #31,d0
	beq .r3
	move.l 20(a3),d1	; the BSS
	sub.l 44(a2),d1
.r3:	and.l #$3fffffff,d0
	add.l d1,(a1,d0.l)
.r1:	subq.l #1,d4
	bcc .r
	moveq #0,d0		; FZ_PATH: name (the BIN)
	bsr fz_tkname
	move.l a6,a0		; write it
	move.l d5,d1
	add.l #FZL_LEN,d1
	move.l d1,-(sp)
	move.l d6,d2
	lsr.l #8,d2
	bsr fz_wrbin
	PSTR <"Linked ">
	move.l d7,-(a5)
	move.l (sp)+,d7
	bsr fzx_udot
	PSTR <"bytes at $">
	move.l d6,d0
	bsr phex24
	PSTR <", memory to $">
	move.l 28(a3),d0
	subq.l #1,d0
	bsr phex24
	PSTR <13>
	rts
.sz:	addq.l #3,d0
	and.b #$fc,d0
	cmp.l #$100,d0
	bcs fz_lkbad
	rts
.max:	cmp.l d1,d0		; D0 = the larger of D0 and D1
	bcc .mr
	move.l d1,d0
.mr:	rts
.ovl:	cmp.l d0,d1		; D0-D1 and D2-D4 overlap (neither empty): an error
	beq .or
	cmp.l d2,d4
	beq .or
	cmp.l d4,d0
	bcc .or
	cmp.l d1,d2
	bcc .or
	PSTR <"LINK: the program's code, data and BSS overlap",13>
	THROWN -1
.or:	rts
.low:	PSTR <"LINK: the address must be $010000 or above",13>
	THROWN -1
.win:	PSTR <"LINK: the program doesn't fit in its memory (ORG to HEAPTOP)",13>
	THROWN -1
.notob:	moveq #-1,d0
	lea fz_tknob(pc),a0
	bra .msg
.rom:	moveq #-1,d0
	lea fz_tkromm(pc),a0
	bra .msg
.full:	moveq #-8,d0
	bra .ec
.e:	addq.l #4,sp
	and.l #$ff,d0
	bra fz_throwd0
.ec:	addq.l #4,sp
	move.l d0,-(sp)
	move.b fv_rref(a4),d0
	bsr fz_close
	move.l (sp)+,d0
	and.l #$ff,d0
	bra fz_throwd0
.msg:	addq.l #4,sp
	move.l d0,-(sp)
	move.l a0,-(sp)
	move.b fv_rref(a4),d0
	bsr fz_close
	move.l (sp)+,a0
	bsr puts
	move.l (sp)+,d0
	bra fz_throwd0
fz_lkbad:
	THROWN -24		; (an odd address, a stack under 256 bytes)
fz_tknob:	dc.b "LINK: not an object file from this TURNKEY",13,0
fz_tkromm:	dc.b "LINK: the object was compiled for another Forth ROM",13,0
	even

; the start of a linked program (LINK copies it, then fills in the parameters): it checks
; the ROM is the one the program was compiled for and goes to fz_prog
fzl_start:			; ((x).l: vasm would make them PC relative)
	move.l (fz_ksig1).l,d0
	cmp.l fzl_sig1(pc),d0
	bne.s .bad
	move.l (fz_ksig2).l,d0
	cmp.l fzl_sig2(pc),d0
	bne.s .bad
	lea fzl_entry(pc),a0
	lea fzl_start(pc),a2
	jmp (fz_base+$18).l
.bad:	lea fzl_msg(pc),a0
.l:	move.b (a0)+,d0
	beq.s .r
	move.b d0,IO_CON_CHAROUT
	move.b d0,IO_CON_REGISTER
	bra.s .l
.r:	rts
fzl_sig1:	dc.l 0		; the ROM's signature
fzl_sig2:	dc.l 0
fzl_entry:	dc.l 0		; +0 the word the program runs
	dc.l 0			; +4 HERE: past the code, data and BSS
	dc.l 0			; +8 the data as loaded,
	dc.l 0			; +12 where it runs,
	dc.l 0			; +16 its length
	dc.l 0			; +20 the BSS,
	dc.l 0			; +24 its length
	dc.l 0			; +28 the top of the program's memory (HEAPTOP + 1)
	dc.l 0			; +32 the data stack's size
	dc.l 0			; +36 the return stack's size
fzl_msg:	dc.b "This program needs another Forth ROM",13,0
	even
fzl_end:
FZL_LEN		equ (fzl_end-fzl_start+3)&-4

; ---- the IML

	HEAD fzx_edit,0,"EDIT"		; EDIT [name]: the screen editor on a file (the last one
	bsr fz_pname		; INCLUDEd or EDITed if there's no name), in the free memory
	beq .1
	bsr fz_setlast
.1:	tst.b FZ_LASTF
	beq fz_noname
	move.l EDITVEC+2,a1	; an editor?
	cmp.l #"IMLE",8(a1)
	bne .no
	move.l FZI_DP,d0	; the buffer: from HERE + 256 to the heap
	add.l #$1ff,d0
	clr.b d0
	move.l d0,a0
	clr.b (a0)
	lea fv_etab(a4),a6
	move.l a6,a1
	bsr fz_p24
	move.l fv_hbot(a4),d1
	sub.l d0,d1
	cmp.l #$400,d1
	bcs fz_dfull
	move.l d1,d0
	lea 3(a6),a1
	bsr fz_p24
	move.l #FZ_LASTF,d0
	lea 9(a6),a1
	bsr fz_p24
	move.l EDITVEC+2,a1
	movem.l d7/a4-a5,-(sp)
	jsr 4(a1)
	movem.l (sp)+,d7/a4-a5
	rts
.no:	PSTR <"No editor",13>
	rts

	HEAD fzx_filer,0,"FILER"
	movem.l d7/a4-a5,-(sp)
	jsr FILERVEC
	movem.l (sp)+,d7/a4-a5
	rts

	HEAD fzx_cat,0,"CAT"		; CAT [path]: a catalog
	bsr fz_pname
	sub.l a0,a0
	beq .1
	bsr fz_setpath
	lea FZ_PATH,a0
.1:	movem.l d7/a4-a5,-(sp)
	jsr CATVEC
	movem.l (sp)+,d7/a4-a5
	rts

	HEAD fzx_mode,0,"MODE"
	move.l d7,d0
	move.l (a5)+,d7
	bra fz_setmode

	HEAD fzx_page,0,"PAGE"
	clr.b IO_CON_CURSORH
	clr.b IO_CON_CURSORV
	move.b #' ',IO_CON_CHAROUT
	move.b d0,IO_CON_CLS
	rts

	HEAD fzx_atxy,0,"AT-XY"
	move.b d7,IO_CON_CURSORV
	move.l (a5)+,d7
	move.b d7,IO_CON_CURSORH
	move.l (a5)+,d7
	rts

	HEAD fzx_color,0,"COLOR"
	move.b d7,IO_CON_COLOR
	move.l (a5)+,d7
	rts

	HEAD fzx_cold,0,"COLD"
	bsr fz_fresh
	bsr fz_init
	bsr fz_unsync
	PSTR <"Dictionary empty",13>
	bra fz_quit

; ---- tools

	HEAD fzx_dots,0,".S"		; <depth> and the items, the top last
	bsr fzx_depth
	moveq #'<',d0
	bsr putc
	bsr fz_fmtu
	bsr fzx_type
	bsr fz_pstr
	dc.b "> ",0
	even
	move.l d7,-(a5)		; (now every item is in memory)
	move.l fv_ds0(a4),a2
	subq.l #8,a2
.l:	cmp.l a5,a2
	bcs .e
	move.l (a2),d7
	move.l d7,-(a5)
	bsr fzx_dot
	subq.l #4,a2
	bra .l
.e:	move.l (a5)+,d7
	rts

	HEAD fzx_quest,0,"?"
	move.l d7,a0
	move.l (a0),d7
	bra fzx_dot

	HEAD fzx_dump,0,"DUMP"		; ( addr u -- ) in hex, 16 bytes a line
	move.l d7,d2
	move.l (a5)+,a2
	move.l (a5)+,d7
.l:	tst.l d2
	beq .r
	bsr fz_crx
	move.l a2,d0
	bsr phex24
	moveq #':',d0
	bsr putc
	move.l a2,a3
	moveq #16,d3
	move.l d2,d4
.h:	tst.l d4
	beq .p
	moveq #' ',d0
	bsr putc
	move.b (a3)+,d0
	bsr phex8
	subq.l #1,d4
	subq.l #1,d3
	bne .h
	bra .t
.p:	PSTR <"   ">		; (pad a short line)
	subq.l #1,d3
	bne .p
.t:	PSTR <"  ">
	moveq #16,d3
.c:	tst.l d2
	beq .r
	move.b (a2)+,d0
	cmp.b #' ',d0
	bcs .d
	cmp.b #127,d0
	bcs .o
.d:	moveq #'.',d0
.o:	bsr putc
	subq.l #1,d2
	subq.l #1,d3
	bne .c
	bra .l
.r:	bra fz_crx

	HEAD fzx_words,0,"WORDS"	; the names, the newest first
	bsr fz_crx
	move.l FZI_LATEST,a2
	moveq #0,d2		; (the column)
.l:	move.l a2,d0
	beq .x
	move.b 4(a2),d0
	btst #5,d0
	bne .n
	and.l #$1f,d0
	move.l d0,d3
	add.l d2,d0		; past column 70: a new line first
	addq.l #1,d0
	cmp.l #72,d0
	bcs .1
	bsr fz_crx
	move.l d3,d0
	addq.l #1,d0
.1:	move.l d0,d2
	lea 5(a2),a0
	move.l d3,d0
	bsr fz_ptype
	moveq #' ',d0
	bsr putc
.n:	move.l (a2),a2
	bra .l
.x:	bra fz_crx

; ---- conditional compiling

fz_streq:			; Z if the name A0 (length D0) is the counted string A1 (upper
	movem.l d0-d1/a0-a1,-(sp)	; case; the name's case ignored). Keeps all but flags
	cmp.b (a1)+,d0
	bne .x
	tst.b d0
	beq .x
	subq.w #1,d0
.l:	move.b (a0)+,d1
	cmp.b #'a',d1
	bcs .1
	cmp.b #'z'+1,d1
	bcc .1
	sub.b #$20,d1
.1:	cmp.b (a1)+,d1
	bne .x
	dbra d0,.l
	cmp.b d0,d0
.x:	movem.l (sp)+,d0-d1/a0-a1
	rts

fz_skip:			; skip words (and lines) up to the [THEN] (or with D0 nonzero,
	move.b d0,fv_selse(a4)	; [ELSE]) that matches
	clr.l fv_sdep(a4)
.l:	bsr fz_pname
	bne .2
	bsr fz_refill
	bcc .l
	rts
.2:	lea fzs_if(pc),a1
	bsr fz_streq
	bne .3
	addq.l #1,fv_sdep(a4)
	bra .l
.3:	lea fzs_else(pc),a1
	bsr fz_streq
	bne .4
	tst.l fv_sdep(a4)
	bne .l
	tst.b fv_selse(a4)
	beq .l
	rts
.4:	lea fzs_then(pc),a1
	bsr fz_streq
	bne .l
	tst.l fv_sdep(a4)
	beq .x
	subq.l #1,fv_sdep(a4)
	bra .l
.x:	rts
fzs_if:		dc.b 4,"[IF]"
fzs_else:	dc.b 6,"[ELSE]"
fzs_then:	dc.b 6,"[THEN]"
	even

	HEAD fzx_bif,$80,"[IF]"
	move.l d7,d0
	move.l (a5)+,d7
	tst.l d0
	bne .r
	moveq #1,d0
	bra fz_skip
.r:	rts

	HEAD fzx_belse,$80,"[ELSE]"
	moveq #0,d0
	bra fz_skip

	HEAD fzx_bthen,$80,"[THEN]"
	rts

	HEAD fzx_bdef,$80,"[DEFINED]"
	bsr fz_pname
	bsr fz_find
	scc d0
fz_flagd0:			; push the flag D0.B
	ext.w d0
	ext.l d0
	move.l d7,-(a5)
	move.l d0,d7
	rts

	HEAD fzx_bundef,$80,"[UNDEFINED]"
	bsr fz_pname
	bsr fz_find
	scs d0
	bra fz_flagd0

; ---- strings

	HEAD fzx_compare,0,"COMPARE"	; ( c-addr1 u1 c-addr2 u2 -- n )
	move.l d7,d2		; u2
	move.l (a5)+,a1		; c-addr2
	move.l (a5)+,d1		; u1
	move.l (a5)+,a0		; c-addr1
.l:	tst.l d1		; either one ended?
	beq .e1
	tst.l d2
	beq .gt
	cmpm.b (a1)+,(a0)+
	bhi .gt		; the first's byte is bigger
	bcs .lt
	subq.l #1,d1
	subq.l #1,d2
	bra .l
.e1:	moveq #0,d7		; the first ended: equal if the second did too
	tst.l d2
	beq .r
.lt:	moveq #-1,d7
.r:	rts
.gt:	moveq #1,d7
	rts

	HEADI fzx_sstring,0,"/STRING"	; ( c-addr u n -- c-addr+n u-n )
	move.l d7,d0
	move.l (a5)+,d7
	sub.l d0,d7
	add.l d0,(a5)
fzx_sstring_r:	rts

	HEAD fzx_trailing,0,"-TRAILING"	; ( c-addr u -- c-addr u2 )
	move.l (a5),a0
.l:	tst.l d7
	beq .r
	cmp.b #' ',-1(a0,d7.l)
	bne .r
	subq.l #1,d7
	bra .l
.r:	rts

	HEAD fzx_search,0,"SEARCH"	; ( c-addr1 u1 c-addr2 u2 -- c-addr3 u3 flag )
	move.l d7,d2		; u2
	move.l (a5),a2		; c-addr2
	move.l 4(a5),d1		; u1
	move.l 8(a5),a0		; c-addr1
.l:	cmp.l d2,d1		; u1 < u2: not there
	bcs .no
	move.l a0,a3		; here?
	move.l a2,a1
	move.l d2,d3
.c:	tst.l d3
	beq .yes
	cmpm.b (a1)+,(a3)+
	bne .n
	subq.l #1,d3
	bra .c
.n:	addq.l #1,a0
	subq.l #1,d1
	bra .l
.yes:	addq.l #4,a5
	move.l a0,4(a5)
	move.l d1,(a5)
	moveq #-1,d7
	rts
.no:	addq.l #4,a5
	moveq #0,d7
	rts

	HEAD fzx_env,0,"ENVIRONMENT?"	; ( c-addr u -- false ): nothing is answered
	addq.l #4,a5
	moveq #0,d7
	rts

	HEAD fzx_ms,0,"MS"		; ( u -- ) wait u milliseconds (the clock's)
.l:	tst.l d7
	beq .r
	move.b d0,IO_CLOCK_UPD
	move.b IO_CLOCK_MS,d1
.w:	move.b d0,IO_CLOCK_UPD
	cmp.b IO_CLOCK_MS,d1
	beq .w
	subq.l #1,d7
	bra .l
.r:	move.l (a5)+,d7
	rts

; ---- the mouse, the frame counter and random numbers (the same words on every CPU)
	HEAD fzx_mrel,0,"MOUSE-REL"	; ( flag -- ) relative mouse mode on (true) or off
	tst.l d7
	sne d0
	and.b #$80,d0
	move.b d0,IO+$230	; IO_MOUSE_REL
	move.b d0,IO+$236	; IO_MOUSE_TAKE: the motion so far is dropped
	move.l (a5)+,d7
	rts

	HEAD fzx_mdxy,0,"MOUSE-DXY"	; ( -- dx dy ) the motion since the last MOUSE-DXY
	move.l d7,-(a5)
	move.b d0,IO+$236	; IO_MOUSE_TAKE
	move.b IO+$232,d0	; IO_MOUSE_DX (little endian, signed)
	lsl.w #8,d0
	move.b IO+$231,d0
	ext.l d0
	move.l d0,-(a5)
	move.b IO+$234,d7	; IO_MOUSE_DY
	lsl.w #8,d7
	move.b IO+$233,d7
	ext.l d7
	rts

	HEAD fzx_mbut,0,"MOUSE-BUTTON"	; ( -- n ) the last button pressed (0: none); empties the queue
	move.l d7,-(a5)
	moveq #0,d7
.l:	move.b IO+$0d,d0	; IO_MOUSE_STROBE
	beq .r
	cmp.b #1,d0		; a press?
	bne .n
	move.b IO+$0c,d7	; IO_MOUSE_BUTTON
.n:	move.b d0,IO+$0d	; the next event
	bra .l
.r:	rts

; ---- the serial ports (docs/serial.md; the same words on every CPU). A port is 0-3. A word
; that waits stops for Esc, and throws -37 if the port isn't open
fz_sport:			; D7 = a port -> A1 = its data registers. Keeps D7
	move.w d7,d0
	and.w #3,d0
	lsl.w #2,d0
	lea IO+$160,a1
	adda.w d0,a1
	rts

fz_swait:			; one look while waiting for the port at A1
	btst #2,(a1)
	beq .c
	bra fz_brk
.c:	THROWN -37

	HEAD fzx_seropen,0,"SER-OPEN?"	; ( port -- flag )
	bsr fz_sport
	btst #2,(a1)
	sne d7
	ext.w d7
	ext.l d7
	rts

	HEAD fzx_serkeyq,0,"SER-KEY?"	; ( port -- u ) bytes waiting (0-255)
	bsr fz_sport
	moveq #0,d7
	move.b 3(a1),d7
	rts

	HEAD fzx_serkey,0,"SER-KEY"	; ( port -- c ) wait for a byte
	bsr fz_sport
.w:	btst #0,(a1)
	bne .g
	bsr fz_swait
	bra .w
.g:	moveq #0,d7
	move.b 1(a1),d7
	move.b d7,1(a1)			; (taken)
	rts

	HEAD fzx_seremit,0,"SER-EMIT"	; ( c port -- )
	bsr fz_sport
	move.l (a5)+,d1
.w:	btst #1,(a1)
	bne .s
	bsr fz_swait
	bra .w
.s:	move.b d1,2(a1)
	move.l (a5)+,d7
	rts

	HEAD fzx_sertype,0,"SER-TYPE"	; ( c-addr u port -- )
	bsr fz_sport
	move.l (a5)+,d1
	move.l (a5)+,a0
.l:	tst.l d1
	beq .r
.w:	btst #1,(a1)
	bne .s
	bsr fz_swait
	bra .w
.s:	move.b (a0)+,2(a1)
	subq.l #1,d1
	bra .l
.r:	move.l (a5)+,d7
	rts

	HEAD fzx_serread,0,"SER-READ"	; ( c-addr u port -- u2 ) what's waiting, up to u
	bsr fz_sport
	move.l (a5)+,d1
	move.l (a5)+,a0
	moveq #0,d7
.l:	cmp.l d1,d7
	beq .r
	btst #0,(a1)
	beq .r
	move.b 1(a1),(a0)+
	move.b d0,1(a1)
	addq.l #1,d7
	bra .l
.r:	rts

	HEAD fzx_sersetup,0,"SER-SETUP"	; ( baud frame flow port -- ) the codes of IO_SER_BAUD,
	move.b IO+$170,d1		; IO_SER_FORMAT and IO_SER_FLOW
	move.b d7,d0
	and.b #3,d0
	move.b d0,IO+$170
	move.l (a5)+,d0
	move.b d0,IO+$174
	move.l (a5)+,d0
	move.b d0,IO+$173
	move.l (a5)+,d0
	move.b d0,IO+$172
	move.b d1,IO+$170
	move.l (a5)+,d7
	rts

	HEAD fzx_frames,0,"FRAMES"	; ( -- u ) frames the console has shown (0-65535)
	move.l d7,-(a5)
	bsr fz_frames
	move.l d0,d7
	rts

fz_frames:			; D0 = IO_VID_FRAMES (the high byte read again, so it doesn't tear)
.l:	moveq #0,d0
	move.b IO+$239,d0
	lsl.w #8,d0
	move.b IO+$238,d0
	move.w d0,d1
	lsr.w #8,d1
	cmp.b IO+$239,d1
	bne .l
	rts

	HEAD fzx_random,0,"RANDOM"	; ( u -- n ) a random number from 0 to u-1 (0 if u is 0)
	move.l fv_seed(a4),d0
	bne .s
	moveq #3,d1		; no seed: 4 bytes from IO_RANDBYTE
.b:	move.b d0,IO+$21
	lsl.l #8,d0
	move.b IO+$21,d0
	dbra d1,.b
	or.b #1,d0
.s:	move.l d0,d1		; xorshift32
	lsl.l #8,d1
	lsl.l #5,d1
	eor.l d1,d0
	move.l d0,d1
	clr.w d1
	swap d1
	lsr.l #1,d1
	eor.l d1,d0
	move.l d0,d1
	lsl.l #5,d1
	eor.l d1,d0
	move.l d0,fv_seed(a4)
	move.l d7,d1
	bsr fz_umul		; the high cell of seed * u
	move.l d0,d7
	rts

	HEAD fzx_randomize,0,"RANDOMIZE"	; ( u -- ) seed RANDOM (0: from IO_RANDBYTE)
	move.l d7,fv_seed(a4)
	move.l (a5)+,d7
	rts

	HEAD fzx_timedate,0,"TIME&DATE"	; ( -- sec min hour day month year )
	move.b d0,IO_CLOCK_UPD
	move.l d7,-(a5)
	moveq #0,d0
	move.b IO_CLOCK_SEC,d0
	move.l d0,-(a5)
	move.b IO_CLOCK_MIN,d0
	move.l d0,-(a5)
	move.b IO_CLOCK_HOUR,d0
	move.l d0,-(a5)
	move.b IO_CLOCK_DOM,d0
	move.l d0,-(a5)
	move.b IO_CLOCK_MON,d0
	addq.b #1,d0
	move.l d0,-(a5)
	moveq #0,d7
	move.b IO_CLOCK_YEAR+1,d7
	lsl.w #8,d7
	move.b IO_CLOCK_YEAR,d7
	rts

; ---- 64 bit integers (doubles: two cells, the high one on top)

fz_dpop2:			; ( d1 d2 -- ) D0:D1 = d1, D2:D3 = d2 (high:low)
	move.l d7,d2
	move.l (a5)+,d3
	move.l (a5)+,d0
	move.l (a5)+,d1
	move.l (a5)+,d7
	rts

fz_dpush:			; ( -- d ) D0:D1 (high:low)
	move.l d7,-(a5)
	move.l d1,-(a5)
	move.l d0,d7
	rts

fz_dudiv:			; D0:D1 / D2:D3 unsigned: D0:D1 = the quotient, D4:D5 = the
	move.l d2,d4		; remainder. THROW -10 if D2:D3 is 0
	or.l d3,d4
	beq fz_div0
	moveq #0,d4
	moveq #0,d5
	moveq #63,d6
.l:	add.l d1,d1		; (R:N) << 1
	addx.l d0,d0
	addx.l d5,d5
	addx.l d4,d4
	cmp.l d2,d4		; R >= D?
	bcs .n
	bne .s
	cmp.l d3,d5
	bcs .n
.s:	sub.l d3,d5
	subx.l d2,d4
	addq.l #1,d1
.n:	dbra d6,.l
	rts

fz_ddiv:			; D0:D1 / D2:D3 signed, symmetric: D0:D1 = the quotient, D4:D5 =
	move.l d0,-(sp)		; the remainder (the dividend's sign)
	move.l d0,-(sp)
	eor.l d2,(sp)
	tst.l d0
	bpl .1
	neg.l d1
	negx.l d0
.1:	tst.l d2
	bpl .2
	neg.l d3
	negx.l d2
.2:	bsr fz_dudiv
	tst.l (sp)+
	bpl .3
	neg.l d1
	negx.l d0
.3:	tst.l (sp)+
	bpl .4
	neg.l d5
	negx.l d4
.4:	rts

	HEAD fzx_dstar,0,"D*"		; ( d1 d2 -- d3 ) the low 64 bits of the product
	bsr fz_dpop2
	movem.l d0-d3,-(sp)	; lo1*lo2 (64), plus (hi1*lo2 + lo1*hi2) << 32
	move.l d1,d0
	move.l d3,d1
	bsr fz_umul
	move.l d0,d4
	move.l d1,d5
	move.l (sp),d0		; hi1 * lo2
	move.l 12(sp),d1
	bsr fz_umul
	add.l d1,d4
	move.l 4(sp),d0		; lo1 * hi2
	move.l 8(sp),d1
	bsr fz_umul
	add.l d1,d4
	lea 16(sp),sp
	move.l d4,d0
	move.l d5,d1
	bra fz_dpush

	HEAD fzx_dslash,0,"D/"
	bsr fz_dpop2
	bsr fz_ddiv
	bra fz_dpush

	HEAD fzx_dmod,0,"DMOD"
	bsr fz_dpop2
	bsr fz_ddiv
	move.l d4,d0
	move.l d5,d1
	bra fz_dpush

	HEAD fzx_dslmod,0,"D/MOD"	; ( d1 d2 -- drem dquot )
	bsr fz_dpop2
	bsr fz_ddiv
fz_dpush2:
	movem.l d0-d1,-(sp)
	move.l d4,d0
	move.l d5,d1
	bsr fz_dpush
	movem.l (sp)+,d0-d1
	bra fz_dpush

	HEAD fzx_udslmod,0,"UD/MOD"	; ( ud1 ud2 -- urem uquot )
	bsr fz_dpop2
	bsr fz_dudiv
	bra fz_dpush2

	HEAD fzx_dmax,0,"DMAX"
	bsr fz_dpop2
	cmp.l d2,d0
	blt fz_dtake2
	bgt fz_dtake1
	cmp.l d3,d1
	bcs fz_dtake2
fz_dtake1:
	bra fz_dpush
fz_dtake2:
	move.l d2,d0
	move.l d3,d1
	bra fz_dpush

	HEAD fzx_dmin,0,"DMIN"
	bsr fz_dpop2
	cmp.l d2,d0
	blt fz_dtake1
	bgt fz_dtake2
	cmp.l d3,d1
	bcs fz_dtake1
	bra fz_dtake2

	HEADI fzx_d2star,0,"D2*"
	move.l (a5),d0
	add.l d0,d0
	move.l d0,(a5)
	addx.l d7,d7
fzx_d2star_r:	rts

	HEADI fzx_d2slash,0,"D2/"
	asr.l #1,d7
	move.l (a5),d0
	roxr.l #1,d0
	move.l d0,(a5)
fzx_d2slash_r:	rts

	HEADI fzx_dzless,0,"D0<"
	addq.l #4,a5
	tst.l d7
	smi d7
	ext.w d7
	ext.l d7
fzx_dzless_r:	rts

	HEAD fzx_duless,0,"DU<"
	bsr fz_dpop2
	cmp.l d2,d0
	bcs fz_dtrue
	bne fz_dfalse
	cmp.l d3,d1
	bcs fz_dtrue
fz_dfalse:
	move.l d7,-(a5)
	moveq #0,d7
	rts
fz_dtrue:
	move.l d7,-(a5)
	moveq #-1,d7
	rts

	HEAD fzx_dgreater,0,"D>"
	bsr fz_dpop2
	cmp.l d2,d0
	bgt fz_dtrue
	blt fz_dfalse
	cmp.l d3,d1
	bhi fz_dtrue
	bra fz_dfalse

	HEAD fzx_dne,0,"D<>"
	bsr fz_dpop2
	cmp.l d2,d0
	bne fz_dtrue
	cmp.l d3,d1
	bne fz_dtrue
	bra fz_dfalse

	HEAD fzx_uddotr,0,"UD.R"	; ( ud n -- )
	move.l d7,-(sp)
	move.l (a5)+,d7
	bsr fz_fmtud
	move.l d7,-(a5)
	move.l (sp)+,d7
	bra fz_typer

; ---- reals: 80 bit (the FPU's Intel extended format), three cells on the data stack
;
; In memory a real is 12 bytes: the 10 bytes as the FPU's FACC holds them (little endian),
; then 2 zero bytes. On the stack it's those bytes as three cells, the first cell (the
; lowest address) on top, as 2@ does. The FPU (README "Floating point") does the work.

FACC		equ IO+$e0
FARG		equ IO+$f0
FPINT		equ IO+$d8
FPASCII		equ IO+$c0
FPCOND		equ IO+$bf
FP_CONST	equ IO+$40
FP_MUL		equ IO+$42
FP_DIV		equ IO+$43
FP_ADD		equ IO+$44
FP_SUB		equ IO+$45
FP_LN		equ IO+$46
FP_ILOAD	equ IO+$47
FP_EXP		equ IO+$49
FP_SIN		equ IO+$4a
FP_COS		equ IO+$4b
FP_TAN		equ IO+$4c
FP_ATN		equ IO+$4d
FP_POW		equ IO+$4e
FP_CMP		equ IO+$4f
FP_FROMA	equ IO+$50
FP_TOAG		equ IO+$51
FP_FUNC		equ IO+$52
FP_CLASS	equ IO+$53
FP_ISAVEC	equ IO+$54
FP_TOAF		equ IO+$55
FP_TOAE		equ IO+$56
FPX		equ $20		; a command's bit 5: extended (80 bit); bit 6: FARG

fz_fpop:			; pop a real into the FPU register A1 (FACC or FARG)
	move.l d7,d0		; (the first cell)
	moveq #3,d1
.a:	rol.l #8,d0
	move.b d0,(a1)+
	dbra d1,.a
	move.l (a5)+,d0
	moveq #3,d1
.b:	rol.l #8,d0
	move.b d0,(a1)+
	dbra d1,.b
	move.l (a5)+,d0
	moveq #3,d1
.c:	rol.l #8,d0
	move.b d0,(a1)+
	dbra d1,.c
	move.l (a5)+,d7
	rts

fz_fpush:			; push the real in the FPU register A1
	move.l d7,-(a5)
	lea 8(a1),a1		; (the last cell first)
	moveq #2,d2
.l:	moveq #3,d1
.b:	lsl.l #8,d0
	move.b (a1)+,d0
	dbra d1,.b
	move.l d0,-(a5)
	subq.l #8,a1
	dbra d2,.l
	move.l (a5)+,d7		; (the last one pushed is the first cell)
	rts

fz_fpopa:			; pop into FACC
	lea FACC,a1
	bra fz_fpop
fz_fpopb:			; pop into FARG
	lea FARG,a1
	bra fz_fpop
fz_fpusha:			; push FACC
	lea FACC,a1
	bra fz_fpush

fz_fop2:			; ( r1 r2 -- r3 ): r1 to FACC, r2 to FARG, the operation at A2
	bsr fz_fpopb
	bsr fz_fpopa
	move.b #FPX,(a2)
	bra fz_fpusha

fz_fop1:			; ( r1 -- r2 ): the unary operation D2.B at A2 on FACC
	bsr fz_fpopa
	move.b d2,(a2)
	bra fz_fpusha

	HEAD fzx_fplus,0,"F+"
	lea FP_ADD,a2
	bra fz_fop2

	HEAD fzx_fminus,0,"F-"
	lea FP_SUB,a2
	bra fz_fop2

	HEAD fzx_fstar,0,"F*"
	lea FP_MUL,a2
	bra fz_fop2

	HEAD fzx_fslash,0,"F/"
	bsr fz_fpopb
	bsr fz_fpopa
	move.b #FPX,FP_DIV
	tst.b FPCOND
	bmi .z
	bra fz_fpusha
.z:	THROWN -42

	HEAD fzx_fpow,0,"F**"
	lea FP_POW,a2
	bra fz_fop2

FUN	macro			; label,name,address,command
	HEAD \1,0,\2
	lea \3,a2
	move.b #\4,d2
	bra fz_fop1
	endm

	FUN fzx_fnegate,"FNEGATE",FP_FUNC,FPX+3
	FUN fzx_fabs,"FABS",FP_FUNC,FPX+2
	FUN fzx_fsqrt,"FSQRT",FP_FUNC,FPX+1
	FUN fzx_floor,"FLOOR",FP_FUNC,FPX+4
	FUN fzx_fceil,"FCEIL",FP_FUNC,FPX+5
	FUN fzx_ftrunc,"FTRUNC",FP_FUNC,FPX+6
	FUN fzx_fround,"FROUND",FP_FUNC,FPX+7
	FUN fzx_fasin,"FASIN",FP_FUNC,FPX+8
	FUN fzx_facos,"FACOS",FP_FUNC,FPX+9
	FUN fzx_flog,"FLOG",FP_FUNC,FPX+0
	FUN fzx_fln,"FLN",FP_LN,FPX
	FUN fzx_fexp,"FEXP",FP_EXP,FPX
	FUN fzx_fsin,"FSIN",FP_SIN,FPX
	FUN fzx_fcos,"FCOS",FP_COS,FPX
	FUN fzx_ftan,"FTAN",FP_TAN,FPX
	FUN fzx_fatan,"FATAN",FP_ATN,FPX

	HEAD fzx_pi,0,"PI"
	move.b #FPX+16,FP_CONST	; (memio_driver.c: 0-5, 10, 100, -1..-5, -10, then pi = 16)
	bra fz_fpusha

fz_fcmp:			; ( r1 r2 -- ) D0.B = FPCOND after FACC (r1) vs FARG (r2):
	bsr fz_fpopb		; 1 equal, 2 less, 4 greater, 8 unordered
	bsr fz_fpopa
	move.b #FPX,FP_CMP
	move.b FPCOND,d0
	rts

FCMP	macro			; label,name,mask
	HEAD \1,0,\2
	bsr fz_fcmp
	and.b #\3,d0
	sne d0
	bra fz_flagd0
	endm

	FCMP fzx_feq,"F=",1
	FCMP fzx_fless,"F<",2
	FCMP fzx_fgreater,"F>",4

	HEAD fzx_fzeq,0,"F0="
	bsr fz_fpopa
	move.b #FPX,FP_CLASS
	move.b FPCOND,d0
	and.b #1,d0
	sne d0
	bra fz_flagd0

	HEAD fzx_fzless,0,"F0<"
	bsr fz_fpopa
	move.b #FPX,FP_CLASS
	move.b FPCOND,d0
	and.b #2,d0
	sne d0
	bra fz_flagd0

	HEAD fzx_fmax,0,"FMAX"
	move.l d7,-(a5)		; ( r1 r2 ): r1 < r2: r2
	bsr fz_fover2
	bsr fz_fcmp
	btst #1,d0
	bne fzx_fnip
	bra fzx_fdrop

	HEAD fzx_fmin,0,"FMIN"
	move.l d7,-(a5)
	bsr fz_fover2
	bsr fz_fcmp
	btst #1,d0
	bne fzx_fdrop
	bra fzx_fnip

fz_fover2:			; (after a DUP) ( r1 r2 -- r1 r2 r1 r2 ) (the DUP undone)
	move.l (a5)+,d7
	move.l d7,-(a5)
	move.l 20(a5),-(a5)
	move.l 20(a5),-(a5)
	move.l 20(a5),-(a5)
	move.l 20(a5),-(a5)
	move.l 20(a5),-(a5)
	move.l 20(a5),d7
	rts

	HEADI fzx_fdup,0,"FDUP"
	move.l d7,-(a5)
	move.l 8(a5),-(a5)
	move.l 8(a5),-(a5)
fzx_fdup_r:	rts

	HEADI fzx_fdrop,0,"FDROP"
	addq.l #8,a5
	move.l (a5)+,d7
fzx_fdrop_r:	rts

	HEADI fzx_fnip,0,"FNIP"	; ( r1 r2 -- r2 )
	move.l (a5)+,d0
	move.l (a5)+,d1
	move.l d1,8(a5)
	move.l d0,4(a5)
	addq.l #4,a5
fzx_fnip_r:	rts

	HEAD fzx_fswap,0,"FSWAP"
	move.l d7,-(a5)		; (all six in memory: swap 0-2 with 3-5)
	moveq #2,d1
	move.l a5,a0
.l:	move.l (a0),d0
	move.l 12(a0),(a0)+
	move.l d0,8(a0)
	dbra d1,.l
	move.l (a5)+,d7
	rts

	HEAD fzx_fover,0,"FOVER"
	move.l d7,-(a5)
	move.l 20(a5),-(a5)
	move.l 20(a5),-(a5)
	move.l 20(a5),d7
	rts

	HEAD fzx_frot,0,"FROT"		; ( r1 r2 r3 -- r2 r3 r1 )
	move.l d7,-(a5)
	move.l 32(a5),-(sp)	; r1 out
	move.l 28(a5),-(sp)
	move.l 24(a5),-(sp)
	lea 32(a5),a0		; r2 r3 up three cells
	moveq #5,d1
.l:	move.l -12(a0),(a0)
	subq.l #4,a0
	dbra d1,.l
	move.l (sp)+,(a5)	; r1 on top
	move.l (sp)+,4(a5)
	move.l (sp)+,8(a5)
	move.l (a5)+,d7
	rts

	HEAD fzx_ffetch,0,"F@"		; ( addr -- r )
	move.l d7,a0
	move.l 8(a0),-(a5)
	move.l 4(a0),-(a5)
	move.l (a0),d7
	rts

	HEAD fzx_fstore,0,"F!"		; ( r addr -- )
	move.l d7,a0
	move.l (a5)+,(a0)+
	move.l (a5)+,(a0)+
	move.l (a5)+,(a0)
	move.l (a5)+,d7
	rts

	HEAD fzx_fcomma,0,"F,"
	bsr fz_dalign
	move.l (a1),d0
	move.l d0,a0
	lea 12(a0),a0
	bsr fz_dend
	move.l d7,-(a5)
	move.l d0,d7
	bra fzx_fstore

	HEADI fzx_floatp,0,"FLOAT+"
	add.l #12,d7
fzx_floatp_r:	rts

	HEAD fzx_floats,0,"FLOATS"
	move.l d7,d0
	add.l d7,d7
	add.l d0,d7
	add.l d7,d7
	add.l d7,d7
	rts

	HEAD fzx_falign,0,"FALIGN"
	bra fz_dalign

	HEADI fzx_faligned,0,"FALIGNED"
	addq.l #1,d7
	and.b #$fe,d7
fzx_faligned_r:	rts

	HEAD fzx_fvariable,0,"FVARIABLE"
	bsr fzx_create
	moveq #0,d0
	bsr fz_dcl
	bsr fz_dcl
	bra fz_dcl

	HEAD fzx_fconstant,0,"FCONSTANT"	; the code of FLITERAL, then RTS
	moveq #0,d1
	bsr fz_phdr
	bsr fz_flit
	move.w #$4e75,d0
	bsr fz_cw
	moveq #24,d0		; (copied in when it's compiled)
	bra fz_ilen

	HEAD fzx_fliteral,$c0,"FLITERAL"
fz_flit:			; compile the real on the stack as three literals (the deepest
	move.l 4(a5),d0		; first). (MOVE.L #n,D7 each time: 24 bytes)
	bsr .l
	move.l (a5),d0
	bsr .l
	move.l d7,d0
	bsr .l
	addq.l #8,a5
	move.l (a5)+,d7
	rts
.l:	move.l d0,-(sp)
	move.w #$2b07,d0
	bsr fz_cw
	move.w #$2e3c,d0
	bsr fz_cw
	move.l (sp)+,d0
	bra fz_cl

fz_fint:			; FPINT = the 64 bit integer D0:D1 (high:low)
	lea FPINT,a1
	moveq #3,d2
.a:	move.b d1,(a1)+
	lsr.l #8,d1
	dbra d2,.a
	moveq #3,d2
.b:	move.b d0,(a1)+
	lsr.l #8,d0
	dbra d2,.b
	rts

	HEAD fzx_stof,0,"G>F"
	move.l d7,d1
	move.l (a5)+,d7
	move.l d1,d0
	add.l d0,d0
	subx.l d0,d0
fz_dtof:
	bsr fz_fint
	move.b #FPX,FP_ILOAD
	bra fz_fpusha

	HEAD fzx_dtof,0,"D>F"
	move.l d7,d0
	move.l (a5)+,d1
	move.l (a5)+,d7
	bra fz_dtof

fz_ftoint:			; ( r -- ) D0:D1 = its integer part (truncated, 64 bits)
	bsr fz_fpopa
	move.b #FPX,FP_ISAVEC
	tst.b FPCOND
	bne .big
	lea FPINT+8,a1
	moveq #3,d2
.a:	lsl.l #8,d0
	move.b -(a1),d0
	dbra d2,.a
	moveq #3,d2
.b:	lsl.l #8,d1
	move.b -(a1),d1
	dbra d2,.b
	rts
.big:	THROWN -43

	HEAD fzx_ftod,0,"F>D"
	bsr fz_ftoint
	bra fz_dpush

	HEAD fzx_ftos,0,"F>G"
	bsr fz_ftoint
	move.l d7,-(a5)
	move.l d1,d7
	rts

; text: >FLOAT and the number reader use the FPU's FP_FROM_ASCII on a cleaned up copy

fz_realnum:			; the name A0 (length D0) as a real: carry clear, the real
	cmp.l #10,fv_base(a4)	; pushed and D1 = 3; carry set if it isn't one. Only in
	bne .no			; decimal: [-|+]digits[.digits][E[-|+][digits]][R], with
	bsr fz_rtext		; an E or an R
	bcs .no
	tst.b d3
	beq .no
	move.b #FPX,FP_FROMA
	btst #6,FPCOND
	bne .no
	bsr fz_fpusha
	moveq #3,d1
	andi.b #$fe,ccr
	rts
.no:	ori.b #1,ccr
	rts

fz_rtext:			; the real A0 (length D0) to FPASCII, made up for strtold: carry
	lea FPASCII,a1		; set if its form is wrong. D3.B nonzero if it had an E or R
	moveq #0,d3
	moveq #0,d4		; mantissa digits
	cmp.l #30,d0
	bhi .bad
	move.l a0,a2
	add.l d0,a2		; the end
	cmp.l a2,a0
	beq .bad
	move.b -1(a2),d1	; R at the end
	and.b #$df,d1
	cmp.b #'R',d1
	bne .s
	subq.l #1,a2
	st d3
.s:	cmp.l a2,a0
	beq .bad
	move.b (a0),d1		; a sign
	cmp.b #'-',d1
	beq .sg
	cmp.b #'+',d1
	bne .m
.sg:	move.b (a0)+,(a1)+
.m:	bsr .dig		; digits
	cmp.l a2,a0
	beq .e
	cmp.b #'.',(a0)
	bne .x
	move.b (a0)+,(a1)+
	bsr .dig
.x:	tst.l d4
	beq .bad
	cmp.l a2,a0
	beq .e
	move.b (a0)+,d1		; E
	and.b #$df,d1
	cmp.b #'E',d1
	bne .bad
	move.b #'E',(a1)+
	st d3
	moveq #0,d4
	cmp.l a2,a0
	beq .z
	move.b (a0),d1
	cmp.b #'-',d1
	beq .es
	cmp.b #'+',d1
	bne .ed
.es:	move.b (a0)+,(a1)+
.ed:	bsr .dig
	tst.l d4
	bne .y
.z:	move.b #'0',(a1)+	; (no exponent digits: 0)
.y:	cmp.l a2,a0
	bne .bad
	bra .ok
.e:	tst.l d4		; (a mantissa without digits)
	beq .bad
.ok:	clr.b (a1)
	andi.b #$fe,ccr
	rts
.dig:	cmp.l a2,a0
	beq .dr
	move.b (a0),d1
	cmp.b #'0',d1
	bcs .dr
	cmp.b #'9'+1,d1
	bcc .dr
	move.b (a0)+,(a1)+
	addq.l #1,d4
	bra .dig
.dr:	rts
.bad:	ori.b #1,ccr
	rts

	HEAD fzx_tofloat,0,">FLOAT"	; ( c-addr u -- r true | false )
	move.l d7,d0
	move.l (a5)+,a0
	move.l (a5)+,d7
	move.l a0,a2		; (blanks: 0)
	move.l d0,d1
.b:	tst.l d1
	beq .zero
	cmp.b #' ',(a2)+
	bne .n
	subq.l #1,d1
	bra .b
.n:	bsr fz_rtext		; (an E or an R isn't needed here)
	bcs .no
	move.b #FPX,FP_FROMA
	btst #6,FPCOND
	bne .no
	bsr fz_fpusha
	move.l d7,-(a5)
	moveq #-1,d7
	rts
.zero:	move.b #FPX+0,FP_CONST
	bsr fz_fpusha
	move.l d7,-(a5)
	moveq #-1,d7
	rts
.no:	move.l d7,-(a5)
	moveq #0,d7
	rts

	HEAD fzx_precision,0,"PRECISION"
	move.l d7,-(a5)
	move.l fv_fdig(a4),d7
	rts

	HEAD fzx_setprec,0,"SET-PRECISION"
	move.l d7,d0
	move.l (a5)+,d7
	tst.l d0
	ble .1
	cmp.l #18,d0
	bls .2
.1:	moveq #17,d0
.2:	move.l d0,fv_fdig(a4)
	rts

fz_fout:			; ( r -- ) print the real with the conversion at A2 (D2.B the digits
	bsr fz_fpopa		; field), then a space
	move.b d2,(a2)
	lea FPASCII,a0
	bsr puts
	moveq #' ',d0
	bra putc

	HEAD fzx_fdot,0,"F."		; the shortest form, PRECISION significant digits
	lea FP_TOAG,a2
	move.l fv_fdig(a4),d2
	or.b #FPX,d2
	bra fz_fout

	HEAD fzx_fsdot,0,"FS."		; with an exponent, PRECISION digits in all
	lea FP_TOAE,a2
	move.l fv_fdig(a4),d2
	subq.l #1,d2
	or.b #FPX,d2
	bra fz_fout

	HEAD fzx_fedot,0,"FE."		; the same (engineering form isn't done)
	bra fzx_fsdot

	HEAD fzx_fdotf,0,"F.R"		; ( r n -- ) fixed point, n digits after the point
	move.l d7,d2
	move.l (a5)+,d7
	and.b #$1f,d2
	or.b #FPX,d2
	lea FP_TOAF,a2
	bra fz_fout

; ---- graphics: BASIC's Graphics section, drawn by the system ROM (sysgfx68.i, its SYS
; functions 32-47: docs/mouse.md)

SYSVEC		equ $1030	; D0.B the function; carry set: D0 = the error
GFX_SIZE	equ 32
GFX_CLS		equ 33
GFX_PEN		equ 34
GFX_GETPEN	equ 35
GFX_PLOT	equ 36
GFX_LINE	equ 37
GFX_RECT	equ 38
GFX_FILLRECT	equ 39
GFX_CIRCLE	equ 40
GFX_FILLCIRCLE	equ 41
GFX_GRADRECT	equ 42
GFX_GRADCIRCLE	equ 43
GFX_DITHER	equ 44
GFX_TEXT	equ 45
GFX_TEXTWIDTH	equ 46
GFX_PIXAT	equ 48
IO_VIEWPAGE	equ IO+$18
IO_DRAWPAGE	equ IO+$19

fg_fc:	THROWN -24

fz_gsys:			; the SYS call D0: an error is a THROW (5: not a graphics mode -260,
	jsr SYSVEC		; 2: a coordinate out of range -24, 1: no system ROM -260)
	bcs .e
	rts
.e:	cmp.b #2,d0
	beq fg_fc
	THROWN -260

fz_gpop4:			; ( x1 y1 x2 y2 -- ) D1-D4
	move.l d7,d4
	move.l (a5)+,d3
	move.l (a5)+,d2
	move.l (a5)+,d1
	move.l (a5)+,d7
	rts

	HEAD fzx_gr,0,"GR"		; ( mode -- ) 0-6, and a clear screen
	cmp.l #7,d7
	bcc fg_fc
	move.b d7,IO_VIDMODE
	move.l (a5)+,d7
	bra fzx_grcls

	HEAD fzx_text,0,"TEXT"		; ( mode -- ) 8, 9 or 10, and a clear screen
	cmp.l #8,d7
	bcs fg_fc
	cmp.l #10,d7
	bhi fg_fc
	move.l d7,d0
	move.l (a5)+,d7
	bra fz_setmode

	HEAD fzx_grcls,0,"GRCLS"	; clear the graphics screen (DRAWPAGE) to black
	moveq #GFX_CLS,d0
	bra fz_gsys

fz_scrsz:			; the screen's size: D1 = width, D2 = height (pixels or characters)
	cmp.b #7,IO_VIDMODE
	bcc .t
	moveq #GFX_SIZE,d0
	bra fz_gsys
.t:	moveq #80,d1
	moveq #34,d2
	cmp.b #9,IO_VIDMODE
	beq .r
	cmp.b #10,IO_VIDMODE
	beq .x
	moveq #40,d1
	moveq #17,d2
.r:	rts
.x:	move.l #160,d1
	moveq #68,d2
	rts

	HEAD fzx_scrw,0,"SCRW"
	bsr fz_scrsz
	move.l d7,-(a5)
	move.l d1,d7
	rts

	HEAD fzx_scrh,0,"SCRH"
	bsr fz_scrsz
	move.l d7,-(a5)
	move.l d2,d7
	rts

	HEAD fzx_grcolor,0,"GRCOLOR"	; ( c -- ) 0-15, or 16 bits $RGB in modes 4-6
	cmp.l #$10000,d7
	bcc fg_fc
	move.l d7,d1
	move.l (a5)+,d7
	moveq #GFX_PEN,d0
	bra fz_gsys

	HEAD fzx_grcolorf,0,"GRCOLOR@"
	moveq #GFX_GETPEN,d0
	bsr fz_gsys
	move.l d7,-(a5)
	move.l d1,d7
	rts

	HEAD fzx_pixat,0,"PIXAT"	; ( x y -- c ) the colour of a pixel (12 bits: no fill bits)
	move.l d7,d2
	move.l (a5)+,d1
	moveq #GFX_PIXAT,d0
	bsr fz_gsys
	move.l d1,d7
	rts

	HEAD fzx_nearcolor,0,"NEARCOLOR"	; ( c -- c' ) a color near c: the color stepper
	move.b d7,IO_GR_NEARCOLOR	; (little endian)
	lsr.w #8,d7
	move.b d7,IO_GR_NEARCOLOR+1
	move.b d7,IO_GR_NEARLATCH
	moveq #0,d7
	move.b IO_GR_NEARCOLOR+1,d7
	lsl.w #8,d7
	move.b IO_GR_NEARCOLOR,d7
	rts

	HEAD fzx_plot,0,"PLOT"		; ( x y -- )
	move.l d7,d2
	move.l (a5)+,d1
	move.l (a5)+,d7
	moveq #GFX_PLOT,d0
	bra fz_gsys

GFOUR	macro			; label,name,function: ( x1 y1 x2 y2 -- )
	HEAD \1,0,\2
	bsr fz_gpop4
	moveq #\3,d0
	bra fz_gsys
	endm

	GFOUR fzx_line,"LINE",GFX_LINE
	GFOUR fzx_rect,"RECTANGLE",GFX_RECT
	GFOUR fzx_frect,"FILLRECTANGLE",GFX_FILLRECT
	GFOUR fzx_circle,"CIRCLE",GFX_CIRCLE
	GFOUR fzx_fcircle,"FILLCIRCLE",GFX_FILLCIRCLE

	HEAD fzx_gradrect,0,"GRADRECTANGLE"	; ( x1 y1 x2 y2 start end degrees -- )
	moveq #GFX_GRADRECT,d0
	bra fz_ggrad
	HEAD fzx_gradcirc,0,"GRADCIRCLE"
	moveq #GFX_GRADCIRCLE,d0
fz_ggrad:
	move.l d0,-(sp)
	cmp.l #360,d7		; the angle: 0-360 degrees, made a real (FPU form)
	bhi fg_fc
	move.l d7,d1
	moveq #0,d0
	bsr fz_fint
	move.b #FPX,FP_ILOAD
	move.l (a5)+,d6		; the colours
	move.l (a5)+,d5
	move.l (a5)+,d7
	cmp.l #$10000,d5
	bcc fg_fc
	cmp.l #$10000,d6
	bcc fg_fc
	bsr fz_gpop4
	lea FACC,a0
	move.l (sp)+,d0
	bra fz_gsys

	HEAD fzx_dither,0,"DITHER"	; ( flag -- ) gradients dithered (true, the start) or banded
	move.l d7,d1
	move.l (a5)+,d7
	moveq #GFX_DITHER,d0
	bra fz_gsys

	HEAD fzx_drawtext,0,"DRAWTEXT"	; ( x y c-addr u -- ) in the system font, colour GRCOLOR
	move.l d7,d3
	move.l (a5)+,a0
	move.l (a5)+,d2
	move.l (a5)+,d1
	move.l (a5)+,d7
	moveq #GFX_TEXT,d0
	bra fz_gsys

	HEAD fzx_textwidth,0,"TEXTWIDTH"	; ( c-addr u -- n ) DRAWTEXT's width in pixels
	move.l d7,d3
	move.l (a5)+,a0
	moveq #GFX_TEXTWIDTH,d0
	bsr fz_gsys
	move.l d1,d7
	rts

fz_pgarg:			; ( n -- ) D0 = n, 0-3
	move.l d7,d0
	cmp.l #4,d0
	bcc fg_fc
	move.l (a5)+,d7
	rts

	HEAD fzx_viewpage,0,"VIEWPAGE"	; ( n -- ) the video page shown
	bsr fz_pgarg
	move.b d0,IO_VIEWPAGE
	rts

	HEAD fzx_drawpage,0,"DRAWPAGE"	; ( n -- ) the page drawn on
	bsr fz_pgarg
	move.b d0,IO_DRAWPAGE
	rts

	HEAD fzx_grpage,0,"GRPAGE"	; ( n -- ) both (BASIC's PAGE n)
	bsr fz_pgarg
	move.b d0,IO_VIEWPAGE
	move.b d0,IO_DRAWPAGE
	rts

	HEAD fzx_viewpagef,0,"VIEWPAGE@"
	move.l d7,-(a5)
	moveq #3,d7
	and.b IO_VIEWPAGE,d7
	rts

	HEAD fzx_drawpagef,0,"DRAWPAGE@"
	move.l d7,-(a5)
	moveq #3,d7
	and.b IO_DRAWPAGE,d7
	rts

; ---- HELP: the help text (forthhelp.txt made into forthhelp.bin, loaded at FZ_HELP)

FZ_HELP		equ $fb0000	; "IMLFHELP", then: a counted name, its text (13 ends a line), a 0

	HEAD fzx_help,0,"HELP"		; ( "name" -- ) HELP alone: the topics
	bsr fz_pname
	tst.l d0
	bne .n
	lea .top(pc),a0
	moveq #6,d0
.n:	cmp.l #"IMLF",FZ_HELP
	bne .none
	cmp.l #"HELP",FZ_HELP+4
	bne .none
	lea FZ_HELP+8,a1
.l:	moveq #0,d1		; each entry
	move.b (a1),d1
	beq .nf
	bsr fz_streq
	beq .got
	lea 1(a1,d1.w),a1
.s:	tst.b (a1)+
	bne .s
	bra .l
.got:	lea 1(a1,d1.w),a2	; its text, a screenful at a time
	moveq #34,d4		; (the rows less 1, the columns: long lines wrap)
	moveq #80,d6
	cmp.b #10,IO_VIDMODE
	bne .r9
	moveq #68,d4
	move.l #160,d6
.r9:	cmp.b #8,IO_VIDMODE
	bne .r8
	moveq #17,d4
	moveq #40,d6
.r8:	subq.l #1,d4
	moveq #0,d3
	bsr fz_crx
.c0:	moveq #0,d5		; the column
.c:	move.b (a2)+,d0
	beq .done
	cmp.b #13,d0
	beq .eol
	bsr putc
	addq.l #1,d5
	cmp.l d6,d5
	bcs .c
	addq.l #1,d3		; (wrapped onto the next row)
	moveq #0,d5
	bra .c
.eol:	addq.l #1,d3
	bsr fz_crx
	cmp.l d4,d3
	bcs .c0
	tst.b (a2)
	beq .done
	bsr fz_pstr
	dc.b "-- more --",0
	even
	bsr getc
	clr.b IO_CON_CURSORH	; (the prompt rubbed out)
	bsr fz_pstr
	dc.b "          ",0
	even
	clr.b IO_CON_CURSORH
	cmp.b #27,d0		; Esc: stop
	beq .done
	moveq #0,d3
	bra .c0
.done:	rts
.nf:	move.l a0,-(sp)
	move.l d0,-(sp)
	bsr fz_pstr
	dc.b "No help for ",0
	even
	move.l (sp)+,d0
	move.l (sp)+,a0
	bsr fz_ptype
	bsr fz_pstr
	dc.b " (HELP lists the topics)",13,0
	even
	rts
.none:	bsr fz_pstr
	dc.b "No help text (forthhelp.bin)",13,0
	even
	rts
.top:	dc.b "TOPICS"
	even

fz_lastrom	equ LASTH	; the newest word in the ROM: the dictionary starts here

fz_kend:
