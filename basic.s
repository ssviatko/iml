; IML BASIC for the 68000 (see docs/basic68.md)
;
; Assemble with vasm (Motorola syntax):
;   vasmm68k_mot -Fbin -m68000 -opt-brajmp -DBASE=<address> -o basic.bin basic.s
; BASE is the next $100 boundary above the end of the monitor; the Makefile works it out
; from the size of mrom.bin, and m68k.c loads basic.bin there.
;
; Entry points: BASE+0 cold start (clears everything), BASE+4 warm start (keeps the program
; and the variables). The monitor's B and W commands call them, and MONITOR (or BYE) goes
; back to the monitor.
;
; Memory: everything BASIC keeps is between LOMEM and HIMEM (default $10000-$cfffff), so
; that block can be saved with bsave and loaded back with bload:
;   LOMEM            BASIC's internal variables, buffers and FOR/GOSUB/WHILE/REPEAT stack
;   LOMEM+D_SIZE     the program, growing up
;   after it         the string heap, growing up
;   ...              free; temporary strings are made at the top of the free space
;   HIMEM            the variable table, growing down from HIMEM
; The long at $001000 holds LOMEM, so that the warm start can find it.
;
; Registers while BASIC runs: A5 = text pointer, A6 = LOMEM (the internal variables).
; Every other register is scratch: a routine can change D0-D7/A0-A4 unless it says it doesn't.

	ifnd BASE
BASE	equ	$fc2a00
	endif

; ---------------------------------------------------------------- hardware

IO		equ	$dffc00
IO_KEYQ_SIZE	equ	IO+$00
IO_KEYQ_WAITING	equ	IO+$01
IO_KEYQ_DEQUEUE	equ	IO+$02
IO_KEYQ_FIND	equ	IO+$04		; write a key: take it out of the queue if it's there
IO_KEYQ_FOUND	equ	IO+$05		; 1 if it was
IO_CON_CLS	equ	IO+$10
IO_CON_COLOR	equ	IO+$11
IO_CON_CHAROUT	equ	IO+$12
IO_CON_REGISTER	equ	IO+$13
IO_CON_CURSORH	equ	IO+$14
IO_CON_CURSORV	equ	IO+$15
IO_VIDMODE	equ	IO+$20
IO_VIEWPAGE	equ	IO+$18		; the video page shown (0-3)
IO_DRAWPAGE	equ	IO+$19		; the video page drawn on (0-3)
IO_RANDBYTE	equ	IO+$21
IO_VIDBUSY	equ	IO+$22		; $80 while the console draws a frame
IO_VIDCON	equ	IO+$23		; $80 if a console that draws the screen is there
IO_TICKS	equ	IO+$24		; 2 bytes: 60 a second
IO_BLIT		equ	IO+$70		; the blitter (docs/accelerators.md): write to start it
IO_SPRON	equ	IO+$7e		; $80: the sprites on
IO_MCELL	equ	IO+$06		; $80: the consoles show the text cell under the mouse in purple
SYSVEC		equ	$1030		; the system ROM's calls (docs/mouse.md): D0 = the function
MRING		equ	$dfee00		; the mouse queue the ROM's callback (mcallback) fills, at
					; interrupt time: a fixed place, so the callback needs no
					; registers to find it ($DFEE00-$DFEF1F, system RAM)
MR_HEAD		equ	0		; .w where the callback puts the next event (0-248, by 8)
MR_TAIL		equ	2		; .w where MOUSEEVENT (or ON MOUSE) takes the next
MR_WHEEL	equ	12		; .w the latest wheel notch (button 4 or up, pressed), until
					; MOUSEB reads it or an event is taken (0: none)
MR_EVW		equ	14		; .w the button of the event taken last (ON MOUSE's, MOUSEEVENT's:
					; a press or release), until MOUSEB reads it (0: a move)
MR_T0		equ	16		; 4 words of scratch for the 65816 callback (b816sx.a)
MR_EV		equ	32		; 32 events of 8 bytes: .w kind, button, x, y (one is
MR_EVSZ		equ	256		; always left empty: up to 31 wait), to $DFEF1F
IO_SPRTAB	equ	IO+$80		; 4 bytes: the sprite table's address
IO_LAYER	equ	IO+$84		; 4 bytes: the tile layer's parameter block (0: none)
IO_CLOCK_EPOCH	equ	IO+$a0		; 8 bytes, little endian: seconds since 1970 (UTC)
IO_CLOCK_MS	equ	IO+$a8		; 2 bytes: milliseconds
IO_CLOCK_HOUR	equ	IO+$aa
IO_CLOCK_MINUTE	equ	IO+$ab
IO_CLOCK_SECOND	equ	IO+$ac
IO_CLOCK_MONTH	equ	IO+$ad		; 0-11
IO_CLOCK_DOM	equ	IO+$ae
IO_CLOCK_YEAR	equ	IO+$af		; 2 bytes
IO_CLOCK_DOW	equ	IO+$b1		; 0-6, Sunday = 0
IO_CLOCK_UPDATE	equ	IO+$b2		; write: read the clock into the above
IO_SND_REG_WRITE equ	IO+$101		; the sound (docs/audio.md), for BEEP: write a voice
IO_SND_REG	equ	IO+$102		; 4 bytes: a register's value
IO_SND_REG_SELECT equ	IO+$106		; the register
IO_SND_TRIGGER	equ	IO+$107		; write a voice: it starts
IO_SND_OFF	equ	IO+$109		; write a voice: it stops
IO_SND_ON	equ	IO+$111		; $80: sound on
IO_SND_MIX	equ	IO+$128		; the mix: the voices' sum / 2^n
BEEPVOICE	equ	31		; BEEP's voice
IO_SND_REG_READ	equ	IO+$100		; write a voice: its register (IO_SND_REG_SELECT) -> IO_SND_REG
IO_SND_RELEASE	equ	IO+$108		; write a voice: it plays past its loop to its end
IO_SND_AVAIL	equ	IO+$110		; $80: the console makes sound
IO_SND_ALLOFF	equ	IO+$112		; write anything: every voice stops
IO_SND_MASTER	equ	IO+$113		; 2 bytes, little endian: the master volume
IO_SND_PLAYING	equ	IO+$115		; 4 bytes, little endian: a bit for each voice playing
IO_SND_STROBE	equ	IO+$11a		; $80: a voice ended by itself (write 0: taken, the next shows)
IO_SND_SOURCE	equ	IO+$11b		; which voice
IO_SND_IMASK	equ	IO+$11c		; 4 bytes: the voices whose end shows in IO_SND_STROBE
IO_SND_MUTE	equ	IO+$120		; 4 bytes: muted voices
IO_SND_SOLO	equ	IO+$124		; 4 bytes: soloed voices

MLI_ENTRY	equ	$1010		; the ProDOS 8 MLI in ROM (docs/mli.md): D6.B call, A6 table
MLI_FILER	equ	$1018		; the ROM filer's command line (returns when it quits)
MLI_EMAGIC	equ	$1284		; "EDBF" while FILER runs: the filer's E edits in BASIC's
MLI_EBUF	equ	$1288		; free memory, here,
MLI_ESIZE	equ	$128c		; this long
MLI_CATALOG	equ	$1020		; print a catalog: A0 = counted path (0 = the prefix)
EDVEC		equ	$1028		; the screen editor (docs/editor.md): JMP abs.l, A6 = its table
MLI_FBUFS	equ	$de8000		; the I/O buffers of files #1-#8, 1024 bytes each
MLI_LSBUF	equ	$dea400		; the I/O buffer of LOAD and SAVE
MLI_LTBUF	equ	$dea800		; LOADTEXT: a line of the file (2048 bytes)
LTMAX		equ	2047		; (the longest line LOADTEXT takes)
BASTOP		equ	MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
					; file, filer and LOAD/SAVE buffers are above it

FP_INIT		equ	IO+$40		; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
FP_MUL		equ	IO+$42
FP_DIV		equ	IO+$43
FP_ADD		equ	IO+$44
FP_SUB		equ	IO+$45
FP_LN		equ	IO+$46
FP_ILOAD	equ	IO+$47
FP_EXP		equ	IO+$49
FP_SIN		equ	IO+$4a
FP_COS		equ	IO+$4b
FP_TAN		equ	IO+$4c
FP_ATN		equ	IO+$4d
FP_POW		equ	IO+$4e
FP_CMP		equ	IO+$4f
FP_FROMA	equ	IO+$50
FP_TOA		equ	IO+$51
FP_FUNC		equ	IO+$52		; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
FP_CLASS	equ	IO+$53		; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
FP_ISAVEC	equ	IO+$54		; to FPINT, FPCOND $20 if out of range
FP_TOAF		equ	IO+$55		; fixed point text, low bits = decimals
FP_TOAE		equ	IO+$56		; exponent text
FPCOND		equ	$dffcbf
FPASCII		equ	$dffcc0
FPINT		equ	$dffcd8
FPACC		equ	$dffce0
FPARG		equ	$dffcf0
X		equ	$20		; extended (80 bit) operation on FACC
XA		equ	$60		; extended operation on FARG

BRKKEY		equ	26		; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
BPTR		equ	$1000		; LOMEM of the BASIC in memory (for the warm start)
STACKTOP	equ	$10000		; the 68000 stack (shared with the monitor)
STKLIMIT	equ	$3000		; expressions nested deeper than this: FORMULA TOO COMPLEX
DEF_LOMEM	equ	$10000
DEF_HIMEM	equ	$cfffff
RAMTOP		equ	$e00000		; video memory starts here
X1CEND		equ	$1000000		; the end of memory (UNPACK can read the ROM too)
MAGIC		equ	'IMLF'		; (changes when the layout of the block does)

; ---------------------------------------------------------------- internal variables (at LOMEM, A6)

D_MAGIC		equ	0
D_LOMEM		equ	4		; where this block was set up (checked by the warm start)
D_HIMEM		equ	8		; HIMEM as given (last usable byte)
D_MEMTOP	equ	12		; HIMEM+1, even: the variable table grows down from here
D_PRGEND	equ	16		; the zero word that ends the program
D_VARBOT	equ	20		; bottom of the variable table
D_STRBOT	equ	24		; string heap: start
D_STRTOP	equ	28		; string heap: next free byte
D_TMPPTR	equ	32		; temporary strings: grow down from VARBOT, reset every statement
D_GARBAGE	equ	36		; bytes of dead strings in the heap
D_CURLIN	equ	40		; line being run (D_DIRBUF for a direct command)
D_STMT		equ	44		; start of the statement being run
D_CSP		equ	48		; control stack pointer (grows down)
D_DATLIN	equ	52		; READ position: line,
D_DATPTR	equ	56		; and text pointer
D_CONTLIN	equ	60		; CONT: line,
D_CONTPTR	equ	64		; and text pointer (0 = can't continue)
D_GCROOT	equ	68		; garbage collection: one more string pointer to update
D_FORVAR	equ	72		; FOR: variable address
D_INSAVE	equ	76		; INPUT: start of the statement, to redo it
D_SWDEFP	equ	80		; SWITCH: DEFAULT text pointer (0 = none),
D_SWDEFL	equ	84		; and line
D_SLIF		equ	88		; .b running the THEN part of a one line IF
D_TRACE		equ	89		; .b TRON
D_DATIN		equ	90		; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
D_FORKIND	equ	92		; .w FOR: variable kind
D_NAMELEN	equ	94		; .w name just parsed
D_NAME		equ	96		; 32 bytes
D_VA		equ	128		; value accumulator (16 bytes)
D_VB		equ	144		; left operand
D_VC		equ	160		; scratch value
D_VZERO		equ	176		; 16 zero bytes: the value of a missing array element
D_SWVAL		equ	192		; SWITCH value
D_FORLIM	equ	208		; FOR limit
D_FORSTEP	equ	224		; FOR step
D_WORK		equ	240		; 8 bytes
D_NUMBUF	equ	256		; 64 bytes: number to text
D_SCRATCH	equ	320		; 64 bytes: text to number
D_WORD		equ	384		; 64 bytes: keyword being crunched
D_GARG		equ	448		; 8 longs: graphics statement arguments
D_GCNT		equ	480		; .w how many
D_GRCOLOR	equ	482		; .w GRCOLOR
D_GW		equ	484		; .w screen width in pixels
D_GH		equ	486		; .w height
D_GROW		equ	488		; .w bytes per row
D_GDEEP		equ	490		; .b 1 = 4096 colors (2 bytes per pixel)
D_SPRAREA	equ	492		; the sprite area: its start,
D_SPRLEN	equ	496		; and length
D_PMLO		equ	500		; ?Protected memory: what's in the way, from,
D_PMHI		equ	504		; to,
D_PMWHAT	equ	508		; and its name
D_INBUF		equ	512		; 256 bytes: input line
D_ONERR		equ	1800		; ON ERROR GOTO line
D_ERRLIN	equ	1804		; the line (pointer) of the last trapped error
D_ERRSTMT	equ	1808		; and its statement
D_FNFRAME	equ	1812		; the innermost FN call's parameters (0 = none)
D_UFMT		equ	1816		; PRINT USING: the format,
D_UFLEN		equ	1820		; its length,
D_UPOS		equ	1824		; where we are in it
D_ERRNUM	equ	1828		; ERR
D_ERRLINE	equ	1832		; ERL
D_ERRCODE	equ	1836		; .w the error (our number)
D_ONERRF	equ	1838		; .b ON ERROR is set
D_INERR		equ	1839		; .b running an error handler
D_UNL		equ	1840		; .b PRINT USING: no new line at the end
D_UTYPE		equ	1841		; .b field: 1 number, 2 !, 3 \ \, 4 &
D_UBEF		equ	1842		; .w positions before the point
D_UDIG		equ	1844		; .w # positions before the point
D_UDEC		equ	1846		; .w digits after the point
D_UPT		equ	1848		; .b there is a point
D_UCOMMA	equ	1849		; .b commas
D_UPLUS		equ	1850		; .b leading +
D_UTRAIL	equ	1851		; .b trailing sign: 1 -, 2 +
D_USTAR		equ	1852		; .b ** fill
D_UDOLLAR	equ	1853		; .b $
D_UEXP		equ	1854		; .b ^^^^
D_UWID		equ	1856		; .w \ \ width
D_RNEW		equ	1860		; RENUM: new first number,
D_RFROM		equ	1864		; from this old line,
D_RSTEP		equ	1868		; step
D_LBLCNT	equ	1872		; .w labels in the cache
D_LBLOK		equ	1874		; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
D_STMTSP	equ	1876		; the stack pointer each statement starts with
D_TMPBASE	equ	1880		; temporary strings start here (0 = at VARBOT)
D_GCFLOOR	equ	1884		; garbage collection leaves the heap below this alone (0 = none)
D_CALLFR	equ	1888		; the innermost multi-line FN/PROC call's frame (0 = none)
D_PGROW		equ	1892		; .w HELP's pager: rows since the last pause
D_GRAD		equ	1894		; .b drawing a gradient: pset works out each pixel's color
D_GDX		equ	1896		; gradient: the change along x (fixed point, 4096 = 1)
D_GDY		equ	1898		; .w and along y
D_GMIN		equ	1924		; the value at the start color (64 bits)
D_GRANGE	equ	1932		; from there to the end color (64 bits)
D_ECX		equ	1940		; big ellipses: the middle x (a float, 10 bytes),
D_ECY		equ	1952		; the middle y,
D_EA		equ	1964		; half the width,
D_EB		equ	1976		; half the height,
D_ET		equ	1988		; and a scratch value
D_OUTPTR	equ	2000		; when not 0, putc writes here instead (MLIST)
D_INGP		equ	2004		; INGEST: where it is in the text,
D_INGN		equ	2008		; lines taken in,
D_INGL		equ	2012		; and the text line it's on
D_FREF		equ	2016		; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
D_FMODE		equ	2024		; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
					; the last line ended with a CR (a LF next is skipped)
D_FCOL		equ	2032		; 8 bytes: the column PRINT # is at in each file (stops at 255)
D_FOUT		equ	2040		; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
D_LSREF		equ	2041		; .b LOADTEXT's file (its ref_num) while it reads it, else 0
D_EDP		equ	2042		; EDIT: where it is in the edited text (0 = not taking it in)
D_PMSND		equ	2046		; .w ?Protected memory by a sound: its number
D_SNDLINE	equ	1900		; ON SOUND GOSUB: the line,
D_SNDV		equ	1904		; .w the voice whose end called it (-1: none yet; VOICEEND),
D_SNDF		equ	1906		; .b ON SOUND is set,
D_SNDIN		equ	1907		; .b its handler is running (no other event until it RETURNs)
D_GSHIFT	equ	1908		; .w shift that brings the range under 65536
D_GRNG16	equ	1910		; .w the range shifted
D_GC1		equ	1912		; 3 bytes: the start color's red, green, blue, then .b its
				; bits 12-15 (fill mode), which every pixel gets
D_GDR		equ	1916		; .w end - start: red
D_GDG		equ	1918		; .w green
D_GDB		equ	1920		; .w blue
D_NODITHER	equ	1922		; .b DITHER 0 (zero, the start: gradients are dithered)
D_CRUNCH	equ	768		; 512 bytes: crunched program line
D_DIRBUF	equ	1280		; a direct command as a line: length, $ffff, text, then a zero word
D_CSTBOT	equ	2048		; control stack
D_CSTTOP	equ	10176		; (the mouse's variables are above it)
D_MLINE		equ	10176		; ON MOUSE GOSUB: the line,
D_MF		equ	10180		; .b ON MOUSE is set,
D_MIN		equ	10181		; .b its handler is running (no other press until it RETURNs)
D_MON		equ	10182		; .b MOUSE ON
D_SPRF		equ	10183		; .b SPRITES 1 (BASIC's table shown; the hardware's switch is
					; on for the mouse cursor too)
D_EVK		equ	10184		; .w the last event MOUSEEVENT took (or ON MOUSE's press): kind,
D_EVB		equ	10186		; .w button,
D_EVX		equ	10188		; .w x,
D_EVY		equ	10190		; .w y
D_MCUR		equ	10192		; .l the ROM's cursor sprite (MOUSE_SPRITE)
D_MTAB		equ	10196		; 20 bytes: a sprite table of a hidden sprite, then the
					; cursor's: what shows while the mouse is on and SPRITES 0
D_LBLTAB	equ	10240		; label cache: LBLMAX entries of LB_SIZE
D_SIZE		equ	16384		; the program starts here

; label cache entries (built when a label is first looked up, dropped when the program
; or the variables are cleared)
LB_NAME		equ	0		; the name, in the program text (after the *)
LB_LINE		equ	4		; the line it starts
LB_HASH		equ	8		; .w
LB_LEN		equ	10		; .w
LB_SIZE		equ	12
LBLMAX		equ	(D_SIZE-D_LBLTAB)/LB_SIZE

MAXLINE		equ	500		; crunched line length limit

; an FN call's parameters, on the stack: entries are laid out like variables
FN_PREV		equ	0		; the call outside this one
FN_CNT		equ	4		; .w parameters
FN_KIND		equ	6		; .w the function's kind
FN_CALLER	equ	8		; the caller's text pointer
FN_EXPR		equ	12		; the definition's expression
FN_ENT		equ	16
FN_ESIZE	equ	56		; size.l, kind.b, namelen.b, name (32), data (16)
FN_MAX		equ	8
FN_SIZE		equ	FN_ENT+FN_MAX*FN_ESIZE

; a program line: length.w (whole line, even), number.l, the crunched text, a zero
LNUM		equ	2		; offset of the line number
LH		equ	6		; offset of the text
DIRECT		equ	$ffffffff	; the line number of a direct command

; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
; byte order, 10 bytes), or string (pointer.l, length.l)
T_INT		equ	1
T_FLT		equ	2
T_STR		equ	3

; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
K_INT		equ	1		; 32 bit integer (4 bytes)
K_LONG		equ	2		; 64 bit integer (8 bytes)
K_FLT		equ	3		; 80 bit float (10 bytes)
K_STR		equ	4		; string descriptor: pointer.l, length.l (8 bytes)

; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
; array data: ndims.w, count.l * ndims, elements
; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)

; control stack frames
FRAME		equ	52
F_FOR		equ	1
F_GOSUB		equ	2
F_WHILE		equ	3
F_REPEAT	equ	4
F_CALL		equ	5		; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
FR_TYPE		equ	0		; .w
FR_KIND		equ	2		; .w FOR: variable kind
FR_VAR		equ	4		; FOR: variable address
FR_LINE		equ	8
FR_TEXT		equ	12
FR_LIMIT	equ	16		; FOR: limit value (16)
FR_STEP		equ	32		; FOR: step value (16)
FR_SLIF		equ	48		; .b

; operators for binop
OP_ADD		equ	1
OP_SUB		equ	2
OP_MUL		equ	3
OP_DIV		equ	4
OP_IDIV		equ	5
OP_MOD		equ	6
OP_POW		equ	7
OP_AND		equ	8
OP_OR		equ	9
OP_XOR		equ	10
OP_REL		equ	16		; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
OP_EQ		equ	OP_REL+1
OP_LT		equ	OP_REL+2
OP_LE		equ	OP_REL+3
OP_GT		equ	OP_REL+4
OP_GE		equ	OP_REL+5
OP_NE		equ	OP_REL+6

; error numbers (index into errmsgs)
E_SN		equ	0		; syntax
E_OM		equ	1		; out of memory
E_US		equ	2		; undefined statement (line)
E_TM		equ	3		; type mismatch
E_OV		equ	4		; overflow
E_DZ		equ	5		; division by zero
E_FC		equ	6		; illegal function call
E_NF		equ	7		; NEXT without FOR
E_RG		equ	8		; RETURN without GOSUB
E_OD		equ	9		; out of data
E_BS		equ	10		; bad subscript
E_DD		equ	11		; redimensioned array
E_LS		equ	12		; string too long
E_CN		equ	13		; can't continue
E_ST		equ	14		; formula too complex
E_WW		equ	15		; WEND without WHILE
E_UR		equ	16		; UNTIL without REPEAT
E_WH		equ	17		; WHILE without WEND
E_IF		equ	18		; IF without ENDIF
E_SW		equ	19		; SWITCH without ENDSWITCH
E_LL		equ	20		; line too long
E_UF		equ	21		; undefined function
E_RW		equ	22		; RESUME without error
E_UP		equ	23		; unprintable error (ERROR n with a number BASIC doesn't use)
E_ID		equ	24		; illegal direct
E_UL		equ	25		; undefined label
E_AN		equ	26		; array not dimensioned
E_DF		equ	27		; DEF without END FN/END PROC
E_EF		equ	28		; END FN without RETURN
E_EP		equ	29		; END PROC without PROC
E_NP		equ	30		; not a packed program (or a damaged one)
E_PV		equ	31		; packed by a different version of BASIC
E_BN		equ	32		; bad file number (not 1-8, or not open)
E_FNF		equ	33		; file not found
E_BM		equ	34		; bad file mode (INPUT # from an output file, ...)
E_AO		equ	35		; file already open
E_IO		equ	36		; device I/O error (and any other ProDOS error)
E_FE		equ	37		; file already exists
E_DK		equ	38		; disk full
E_IE		equ	39		; input past end
E_NM		equ	40		; bad file name
E_TF		equ	41		; too many files
E_DU		equ	42		; device unavailable
E_PD		equ	43		; permission denied
E_PN		equ	44		; path not found
E_PM		equ	45		; protected memory (D_PMWHAT, D_PMLO, D_PMHI say what)
E_DM		equ	46		; direct mode only (MAKEDATA in a program)
E_LAST		equ	46		; the last error number

; ---------------------------------------------------------------- tokens

TK_END		equ	$80		; statements, in the order of stmttab
TK_FOR		equ	$81
TK_NEXT		equ	$82
TK_DATA		equ	$83
TK_INPUT	equ	$84
TK_DIM		equ	$85
TK_READ		equ	$86
TK_LET		equ	$87
TK_GOTO		equ	$88
TK_RUN		equ	$89
TK_IF		equ	$8a
TK_RESTORE	equ	$8b
TK_GOSUB	equ	$8c
TK_RETURN	equ	$8d
TK_REM		equ	$8e
TK_STOP		equ	$8f
TK_ON		equ	$90
TK_POKE		equ	$91
TK_PRINT	equ	$92
TK_CONT		equ	$93
TK_LIST		equ	$94
TK_CLEAR	equ	$95
TK_NEW		equ	$96
TK_CLS		equ	$97
TK_LOCATE	equ	$98
TK_COLOR	equ	$99
TK_WHILE	equ	$9a
TK_WEND		equ	$9b
TK_REPEAT	equ	$9c
TK_UNTIL	equ	$9d
TK_SWITCH	equ	$9e
TK_CASE		equ	$9f
TK_DEFAULT	equ	$a0
TK_ENDSWITCH	equ	$a1
TK_ELSE		equ	$a2
TK_ENDIF	equ	$a3
TK_CALL		equ	$a4
TK_MONITOR	equ	$a5
TK_BYE		equ	$a6
TK_DELETE	equ	$a7
TK_RANDOMIZE	equ	$a8
TK_TRON		equ	$a9
TK_TROFF	equ	$aa
TK_LINE		equ	$ab
TK_APOS		equ	$ac		; ' (a REM)
TK_LOMEM	equ	$ad
TK_HIMEM	equ	$ae
TK_GR		equ	$af
TK_TEXT		equ	$b0
TK_GRCLS	equ	$b1
TK_PLOT		equ	$b2
TK_GRCOLOR	equ	$b3
TK_RECTANGLE	equ	$b4
TK_CIRCLE	equ	$b5
TK_FILLRECT	equ	$b6
TK_FILLCIRCLE	equ	$b7
TK_DEF		equ	$b8
TK_SWAP		equ	$b9
TK_RENUM	equ	$ba
TK_RESUME	equ	$bb
TK_ERROR	equ	$bc
TK_ELSEIF	equ	$bd
TK_LABELS	equ	$be
TK_ARRAYS	equ	$bf
TK_PROC		equ	$c0
TK_LASTST	equ	$c0		; last statement token
TK_THEN		equ	$c1		; other keywords
TK_TO		equ	$c2
TK_STEP		equ	$c3
TK_AND		equ	$c4
TK_OR		equ	$c5
TK_XOR		equ	$c6
TK_NOT		equ	$c7
TK_MOD		equ	$c8
TK_TAB		equ	$c9
TK_SPC		equ	$ca
TK_USING	equ	$cb
TK_FN		equ	$cc
TK_FIRSTFN	equ	$cd		; functions, in the order of fntab
TK_EXT		equ	$ff		; a two byte token: $ff, then TX_... (1-32, so it never
					; looks like another token, a quote, a colon or an end of line)
TX_TIMEGET	equ	1		; the statement
TX_FIRSTFN	equ	2		; then functions, in the order of fntab2
TX_LASTFN	equ	11
TX_HELP		equ	12		; a statement
TX_PACK		equ	13		; a statement
TX_UNPACK	equ	14		; a statement
TX_GRADRECT	equ	15		; a statement
TX_GRADCIRCLE	equ	16		; a statement
TX_DITHER	equ	17		; a statement
TX_DRAWTEXT	equ	18		; a statement
TX_TEXTWIDTH	equ	19		; a function
TX_MLIST	equ	20		; a statement
TX_INGEST	equ	21		; a statement
TX_OPEN		equ	22		; statements: files (OPEN ... RMDIR, in the order of fsttab)
TX_CLOSE	equ	23
TX_WRITE	equ	24
TX_KILL		equ	25
TX_NAME		equ	26
TX_PREFIX	equ	27
TX_CATALOG	equ	28
TX_FILER	equ	29
TX_MKDIR	equ	30
TX_RMDIR	equ	31
TX_SLEEP	equ	32		; a statement (32: a space, never a quote, colon or token)
; the sprites: 33, then 35-54 (34 is a quote: never used, a dummy in kwtab2). Up to 57:
; never a quote, a colon, a zero or a token, so the scanners that step over a line byte by
; byte (skipstmt and the rest) aren't fooled
TX_SPRITES	equ	33		; a statement
TX_SPRITE	equ	35		; statements, in the order of sprstab
TX_LOADSHAPES	equ	44
TX_SAVESHAPES	equ	45
TX_FRAME	equ	49
TX_SHAPESIZE	equ	50		; functions, in the order of sprftab
TX_TICKS	equ	54
; the tiles: 55-57, then 59 up (58 is a colon: a dummy in kwtab2). Codes from 59 to 127
; are as safe as 35-57: the byte by byte scanners only look for a zero, a quote, a colon
; and tokens ($80 up), and look for * and digits only where a statement or a jump target
; starts, never right after $FF
TX_TILES	equ	55		; statements, in sprstab too
TX_LOADTILES	equ	57
TX_LOADMAP	equ	62
TX_SAVEMAP	equ	63
TX_TILE		equ	64		; a statement, and a function: TILE(x, y)
TX_TILEKEY	equ	68		; a statement
TX_TILEAT	equ	69		; a function
; the sound: statements 70-91 (SOUND only in ON SOUND GOSUB), functions 92-97. SOUNDRATE
; and VOICEREG are functions too (sprftab at their codes)
TX_SOUNDS	equ	70
TX_LOADSOUND	equ	71
TX_SAVESOUND	equ	72
TX_SOUNDRATE	equ	75
TX_VOICEREG	equ	86
TX_SOUND	equ	91
TX_SNDLAST	equ	97		; the last sound token
TX_TYPE		equ	98		; a statement
TX_ASSETMEM	equ	99		; a statement, and a function
TX_PAGE		equ	100		; a statement
TX_VIEWPAGE	equ	101		; a statement, and a function
TX_DRAWPAGE	equ	102		; a statement, and a function
TX_MAKEDATA	equ	103		; a statement
TX_MOUSE	equ	104		; a statement (MOUSE ON, MOUSE OFF; ON MOUSE GOSUB)
TX_MOUSESHAPE	equ	105		; a statement
TX_MOUSEX	equ	106		; functions, in the order of mfntab
TX_EVENTB	equ	112
TX_SCRW		equ	113		; functions: the screen's size (in mfntab too)
TX_SCRH		equ	114		; (the last two byte token)

; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
; the lines and their checksum, then the lines as they are stored
PACKVER		equ	5		; (2: the sprite keywords, 3: the tiles, 4: the sound, 5: TYPE ... SCRH. Older packs unpack)
PK_HDR		equ	20		; header size
TK_MID		equ	TK_FIRSTFN+27
TK_ERR		equ	TK_FIRSTFN+38	; (ON ERR GOTO: ON ERROR GOTO, as Applesoft's ONERR)
TK_EOF		equ	$f7
TK_LOF		equ	$f8
TK_SAVE		equ	$f9		; statements after the functions (newstmt checks for them)
TK_LOAD		equ	$fa
TK_SAVETEXT	equ	$fb
TK_LOADTEXT	equ	$fc
TK_EDIT		equ	$fd
TK_BEEP		equ	$fe
TK_LASTFN	equ	$f8

; ---------------------------------------------------------------- macros

	macro ERROR
	moveq #\1,d0
	jmp error
	endm

; print the string that follows (zero terminated). keeps all registers
	macro PRINTS
	bsr pstr
	dc.b \1,0
	even
	endm

; ---------------------------------------------------------------- entry

	org BASE

	bra.w cold
	bra.w warm
	dc.b "IMLBASIC"			; the monitor and m68k.c look for this
	dc.l BASE			; where this was assembled for
	dc.w $0100			; version 1.0

cold:
	lea STACKTOP,sp
	move.l #DEF_LOMEM,a6
	move.l #DEF_HIMEM,d0
	bsr setup
	bsr mliclose0			; (files left open before a reset)
	bsr do_new
	jsr spcold			; (the sprite area empty)
	clr.b IO_VIEWPAGE		; (video page 0 shown and drawn on)
	clr.b IO_DRAWPAGE
	bsr banner
	bra ready

warm:
	lea STACKTOP,sp
	move.l BPTR,a6			; where BASIC was last
	bsr checkblock
	beq .ok
	move.l #DEF_LOMEM,a6		; or the default place (an image just loaded with bload)
	bsr checkblock
	bne cold
.ok:
	move.l a6,BPTR
	clr.b D_MON(a6)			; (a reset turned the mouse off)
	clr.b D_MF(a6)
	clr.b D_MIN(a6)
	clr.b IO_MCELL
	clr.b D_SPRF(a6)		; SPRITES as the hardware has it
	tst.b IO_SPRON
	bpl .so
	st D_SPRF(a6)
.so:
	tst.l D_EDP(a6)			; stopped while EDIT took its text in: memory as it was
	beq .ne
	clr.l D_EDP(a6)
	move.l D_HIMEM(a6),d0
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,D_MEMTOP(a6)
	bsr clear_all
.ne:
	bsr checkprog			; the program could have been changed from outside
	beq .same
	PRINTS <"Program changed: variables cleared",13>
	bsr clear_all
.same:
	clr.b D_LBLOK(a6)
	clr.l D_CONTPTR(a6)
	lea D_CSTTOP(a6),a0
	move.l a0,D_CSP(a6)
	bsr banner
	bra ready

; is there a BASIC block at A6? Z set if so
checkblock:
	move.l a6,d0
	btst #0,d0
	bne .no
	cmp.l #DEF_LOMEM,d0
	bcs .no
	cmp.l #BASTOP-D_SIZE,d0
	bcc .no
	cmp.l #MAGIC,D_MAGIC(a6)
	bne .no
	cmp.l #BASTOP,D_HIMEM(a6)	; (a block must stay below the file buffers)
	bcc .no
	cmp.l D_LOMEM(a6),d0
	rts
.no:
	moveq #1,d0			; clear Z
	rts

; walk the program: Z set if it's intact and ends at D_PRGEND. Otherwise it's cut off at
; the first bad line (or emptied), D_PRGEND is updated and Z is clear
checkprog:
	lea D_SIZE(a6),a0
	move.l D_MEMTOP(a6),a2
	moveq #0,d3			; the next line number must be at least this
.l:
	move.w (a0),d0
	beq .end
	btst #0,d0
	bne .bad
	cmp.w #LH+1,d0
	bcs .bad
	move.l LNUM(a0),d1
	cmp.l #DIRECT,d1
	bcc .bad
	cmp.l d3,d1
	bcs .bad
	move.l d1,d3
	addq.l #1,d3
	lea (a0,d0.w),a1
	cmpa.l a2,a1
	bcc .bad
	move.l a1,a0
	bra .l
.bad:
	clr.w (a0)
.end:
	cmpa.l D_PRGEND(a6),a0
	beq .r
	move.l a0,D_PRGEND(a6)
	moveq #1,d0			; changed: clear Z
.r:
	rts

; set up an empty block at A6 with HIMEM D0
setup:
	move.l a6,BPTR
	move.l #MAGIC,D_MAGIC(a6)
	move.l a6,D_LOMEM(a6)
	move.l d0,D_HIMEM(a6)
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,D_MEMTOP(a6)
	clr.l D_EDP(a6)
	clr.b D_TRACE(a6)
	move.w #$fff,D_GRCOLOR(a6)	; white in every mode
	move.l #SPR_AREA,D_SPRAREA(a6)	; the default sprite area
	move.l #SPR_LEN,D_SPRLEN(a6)
	clr.b D_NODITHER(a6)		; gradients dithered
	clr.w D_MF(a6)			; ON MOUSE off (D_MF, D_MIN)
	clr.w D_MON(a6)			; the mouse off, SPRITES 0 (D_MON, D_SPRF)
	bsr nofiles
	lea D_VZERO(a6),a0
	clr.l (a0)+
	clr.l (a0)+
	clr.l (a0)+
	clr.l (a0)+
	rts

; no files open in the block at A6 (D_FREF ... D_FOUT)
nofiles:
	lea D_FREF(a6),a0
	moveq #7,d1
.f:
	clr.l (a0)+
	dbra d1,.f
	rts

banner:
	PRINTS <"IML BASIC 68000 1.0",13>
	bsr fre
	bsr pint
	PRINTS <" bytes free",13>
	rts

; free bytes in D0:D1 (as an int64)
fre:
	move.l D_TMPPTR(a6),d1
	sub.l D_STRTOP(a6),d1
	add.l D_GARBAGE(a6),d1
	moveq #0,d0
	rts

; ---------------------------------------------------------------- command loop

ready:
	lea STACKTOP,sp
	bsr toplevel
	bsr col0
	PRINTS <"Ready",13>
main:
	lea STACKTOP,sp
	bsr toplevel
	move.l D_VARBOT(a6),D_TMPPTR(a6)
	bsr inputline
	bmi main			; Ctrl-Z
	move.l a0,a5
	bsr peek
	beq main
	cmp.b #'0',d0
	bcs .direct
	cmp.b #'9'+1,d0
	bcs .number
.direct:
	lea D_DIRBUF+LH(a6),a1
	bsr crunch
	lea D_DIRBUF(a6),a0
	move.l a1,d0
	sub.l a0,d0
	addq.l #1,d0
	and.b #$fe,d0
	move.w d0,(a0)
	move.l #DIRECT,LNUM(a0)
	clr.w (a0,d0.w)			; no line after it
	move.l a0,D_CURLIN(a6)
	lea LH(a0),a5
	clr.b D_SLIF(a6)
	jmp newstmt

.number:
	bsr linenum
	move.l d0,d7
	bsr skipsp
	lea D_CRUNCH(a6),a1
	bsr crunch
	lea D_CRUNCH(a6),a0
	move.l a1,d6
	sub.l a0,d6			; length with the final zero
	cmp.l #1,d6
	bne .ins
	moveq #0,d6			; no text: delete the line
.ins:
	bsr edit_line
	bsr clear_all
	clr.l D_CONTPTR(a6)
	bra main

; back at the top level: no FN/PROC is running
toplevel:
	clr.b D_GRAD(a6)
	clr.l D_OUTPTR(a6)		; output back on the screen
	clr.b D_FOUT(a6)
	move.l #STACKTOP,D_STMTSP(a6)
	clr.l D_TMPBASE(a6)
	clr.l D_GCFLOOR(a6)
	clr.l D_CALLFR(a6)
	clr.l D_FNFRAME(a6)
	rts

; parse a line number at A5 into D0 (0-4294967294). keeps D2-D7
linenum:
	bsr peek
	cmp.b #'0',d0
	bcs .sn
	cmp.b #'9'+1,d0
	bcc .sn
	move.l d2,-(sp)
	moveq #0,d0
	moveq #0,d1
.l:
	move.b (a5),d1
	sub.b #'0',d1
	bcs .e
	cmp.b #10,d1
	bcc .e
	addq.l #1,a5
	cmp.l #429496729,d0		; *10 would overflow
	bhi .sn2
	move.l d0,d2
	lsl.l #3,d0
	add.l d2,d0
	add.l d2,d0
	add.l d1,d0
	bcs .sn2
	cmp.l #DIRECT,d0
	beq .sn2
	bra .l
.e:
	move.l (sp)+,d2
	rts
.sn2:
	move.l (sp)+,d2
.sn:
	ERROR E_SN

; is D0.B the start of a jump target (a digit or the * of a label)? carry clear if so
isjump:
	cmp.b #'*',d0
	bne isdigit
	andi.b #$fe,ccr
	rts

; a line number or a *label at A5 -> D0 = the line number. keeps D2-D7
jumpline:
	bsr peek
	cmp.b #'*',d0
	bne linenum
	movem.l d2/a0-a2,-(sp)
	addq.l #1,a5
	move.l a5,a2			; the name
.n:
	move.b (a5),d0
	bsr islabel
	bcs .e
	addq.l #1,a5
	bra .n
.e:
	move.l a5,d2
	sub.l a2,d2			; its length
	beq .sn
	bsr lblfind
	move.l a0,d0
	beq .ul
	move.l LNUM(a0),d0
	movem.l (sp)+,d2/a0-a2
	rts
.ul:
	movem.l (sp)+,d2/a0-a2
	ERROR E_UL
.sn:
	movem.l (sp)+,d2/a0-a2
	ERROR E_SN

; the line that label A2 (D2 characters) starts -> A0, or 0. keeps D2/A2
lblfind:
	movem.l d1/d3-d4/a1/a3,-(sp)
	tst.b D_LBLOK(a6)
	bne .c
	bsr lblbuild
.c:
	bsr lblhash			; -> D3
	lea D_LBLTAB(a6),a3
	move.w D_LBLCNT(a6),d4
	bra .e
.l:
	cmp.w LB_HASH(a3),d3
	bne .n
	cmp.w LB_LEN(a3),d2
	bne .n
	move.l LB_NAME(a3),a0
	move.l a2,a1
	move.w d2,d1
	subq.w #1,d1
.cc:
	cmpm.b (a0)+,(a1)+
	bne .n
	dbra d1,.cc
	move.l LB_LINE(a3),a0
	bra .r
.n:
	lea LB_SIZE(a3),a3
.e:
	dbra d4,.l
	suba.l a0,a0
	cmp.b #2,D_LBLOK(a6)
	bne .r
	bsr lblscan			; the cache is full: look through the program
.r:
	movem.l (sp)+,d1/d3-d4/a1/a3
	rts

; hash of the label A2 (D2 characters) -> D3.W. keeps the rest
lblhash:
	movem.l d0-d1/a2,-(sp)
	moveq #0,d3
	move.w d2,d1
	subq.w #1,d1
.l:
	move.w d3,d0
	lsl.w #5,d3
	sub.w d0,d3			; * 31
	moveq #0,d0
	move.b (a2)+,d0
	add.w d0,d3
	dbra d1,.l
	movem.l (sp)+,d0-d1/a2
	rts

; the label at the start of line A0 -> A1 = its name, D0 = its length (0 if none)
lblat:
	lea LH(a0),a1
.s:
	cmp.b #' ',(a1)+
	beq .s
	moveq #0,d0
	cmp.b #'*',-1(a1)
	bne .r
	move.l a1,-(sp)
.l:
	move.b (a1)+,d0
	bsr islabel
	bcc .l
	move.l a1,d0
	move.l (sp)+,a1
	sub.l a1,d0
	subq.l #1,d0
.r:
	rts

; build the label cache from the program (the first line with a label wins)
lblbuild:
	movem.l d0-d4/a0-a4,-(sp)
	clr.w D_LBLCNT(a6)
	move.b #1,D_LBLOK(a6)
	lea D_SIZE(a6),a0
.l:
	tst.w (a0)
	beq .done
	bsr lblat
	tst.l d0
	beq .nx
	move.l a1,a2
	move.l d0,d2
	bsr lblhash
	; already there?
	lea D_LBLTAB(a6),a3
	move.w D_LBLCNT(a6),d4
	bra .de
.dl:
	cmp.w LB_HASH(a3),d3
	bne .dn
	cmp.w LB_LEN(a3),d2
	bne .dn
	move.l LB_NAME(a3),a4
	move.l a2,a1
	move.w d2,d1
	subq.w #1,d1
.dc:
	cmpm.b (a4)+,(a1)+
	bne .dn
	dbra d1,.dc
	bra .nx				; a duplicate: the first one counts
.dn:
	lea LB_SIZE(a3),a3
.de:
	dbra d4,.dl
	cmp.w #LBLMAX,D_LBLCNT(a6)
	bcs .add
	move.b #2,D_LBLOK(a6)		; full: the rest are found by looking
	bra .nx
.add:
	move.l a2,LB_NAME(a3)
	move.l a0,LB_LINE(a3)
	move.w d3,LB_HASH(a3)
	move.w d2,LB_LEN(a3)
	addq.w #1,D_LBLCNT(a6)
.nx:
	adda.w (a0),a0
	bra .l
.done:
	movem.l (sp)+,d0-d4/a0-a4
	rts

; look through the program for label A2 (D2 characters) -> A0 line, or 0. keeps D2/A2
lblscan:
	movem.l d0-d1/a1/a3,-(sp)
	lea D_SIZE(a6),a0
.l:
	tst.w (a0)
	beq .no
	bsr lblat
	cmp.l d2,d0
	bne .n
	move.l a2,a3
	move.w d2,d1
	subq.w #1,d1
.c:
	cmpm.b (a1)+,(a3)+
	bne .n
	dbra d1,.c
	bra .r
.n:
	adda.w (a0),a0
	bra .l
.no:
	suba.l a0,a0
.r:
	movem.l (sp)+,d0-d1/a1/a3
	rts

; ARRAYS: list the arrays (in the order they were made): name(largest indexes),
; elements, bytes
st_arrays:
	; count them first, then show the oldest (highest in memory) first
	moveq #0,d5
	move.l D_VARBOT(a6),a0
.c:
	cmpa.l D_MEMTOP(a6),a0
	bcc .show
	tst.b 4(a0)
	bpl .cn
	addq.l #1,d5
.cn:
	adda.l (a0),a0
	bra .c
.show:
	tst.l d5
	beq .r
	subq.l #1,d5			; the one to show: number D5 from the bottom
	move.l D_VARBOT(a6),a0
	move.l d5,d4
.f:
	tst.b 4(a0)
	bpl .fn
	subq.l #1,d4
	bmi .got
.fn:
	adda.l (a0),a0
	bra .f
.got:
	move.l a0,a4
	; the name and its suffix
	lea 6(a4),a0
	moveq #0,d1
	move.b 5(a4),d1
	bsr putn
	moveq #0,d0
	move.b 4(a4),d0
	and.b #$7f,d0
	lea .sfx(pc),a0
	move.b (a0,d0.w),d0
	beq .np
	bsr putc
.np:
	moveq #'(',d0
	bsr putc
	move.l a4,a0
	bsr vardata			; A1 = ndims.w, counts
	move.w (a1)+,d3
	subq.w #1,d3
	moveq #1,d6			; elements
.d:
	move.l (a1)+,d1
	move.l d1,-(sp)
	subq.l #1,d1			; the largest index
	moveq #0,d0
	movem.l d3/a1,-(sp)
	bsr pint
	movem.l (sp)+,d3/a1
	move.l (sp)+,d1
	move.l d6,d0
	bsr mul32lo
	move.l d0,d6
	tst.w d3
	beq .de
	moveq #',',d0
	bsr putc
.de:
	dbra d3,.d
	moveq #')',d0
	bsr putc
.p1:
	bsr space
	cmp.b #24,IO_CON_CURSORH
	bcs .p1
	moveq #0,d0
	move.l d6,d1
	bsr pint
	PRINTS " elements, "
	moveq #0,d0			; bytes: elements * size + the header
	move.b 4(a4),d0
	and.w #$7f,d0
	lea ksize(pc),a0
	moveq #0,d1
	move.b (a0,d0.w),d1
	move.l d6,d0
	bsr mul32lo
	move.l d0,d7			; (vardata changes D0)
	move.l a4,a0
	bsr vardata
	move.l d7,d0
	move.w (a1),d1
	lsl.w #2,d1
	addq.w #2,d1
	add.l d1,d0
	move.l a1,d1
	sub.l a4,d1
	add.l d0,d1
	moveq #0,d0
	bsr pint
	PRINTS <" bytes",13>
	bsr brkkey
	bne .r
	bra .show
.r:
	rts
.sfx:
	dc.b 0,'%','&',0,'$'
	even

; LABELS: list the labels and their lines
st_labels:
	lea D_SIZE(a6),a0
.l:
	tst.w (a0)
	beq .r
	bsr lblat
	tst.l d0
	beq .nx
	movem.l a0,-(sp)
	move.l a1,a2
	move.l d0,d2
	moveq #'*',d0
	bsr putc
	move.l a2,a0
	move.l d2,d1
	bsr putn
.pad:
	bsr space			; the line number in column 20 (or after a space)
	cmp.b #20,IO_CON_CURSORH
	bcs .pad
	movem.l (sp),a0
	moveq #0,d0
	move.l LNUM(a0),d1
	bsr pint
	bsr lblfind			; the one a jump would go to
	cmpa.l (sp),a0
	beq .ok
	PRINTS "  (duplicate: not used)"
.ok:
	bsr crlf
	movem.l (sp)+,a0
	bsr brkkey
	bne .r
.nx:
	adda.w (a0),a0
	bra .l
.r:
	rts

; can D0.B be in a label (letters, digits, _)? carry clear if so
islabel:
	cmp.b #'_',d0
	beq .y
	bsr isalpha
	bcc .y
	bra isdigit
.y:
	andi.b #$fe,ccr
	rts

; ---------------------------------------------------------------- program lines

; line D0 -> A0 = the first line with that number or above (or the end of the program).
; D1 = 1 if it's that line exactly. keeps D0
findline:
	lea D_SIZE(a6),a0
findfrom:
	moveq #0,d1
.l:
	tst.w (a0)
	beq .r
	cmp.l LNUM(a0),d0
	bls .f
	adda.w (a0),a0
	bra .l
.f:
	bne .r
	moveq #1,d1
.r:
	rts

; replace, insert or delete line D7 with the D6 bytes at D_CRUNCH (D6 = 0: delete)
edit_line:
	move.l d7,d0
	bsr findline
	tst.l d1
	beq .ins
	; delete the old line
	moveq #0,d0
	move.w (a0),d0
	lea (a0,d0.l),a1		; from
	move.l D_PRGEND(a6),d1
	addq.l #2,d1
	sub.l a1,d1			; bytes to move
	move.l a0,a2
	bsr movedown
	sub.l d0,D_PRGEND(a6)
.ins:
	tst.l d6
	beq .r
	move.l d6,d5
	addq.l #LH+1,d5
	and.b #$fe,d5			; new line size
	move.l D_PRGEND(a6),a1
	lea (a1,d5.l),a1
	lea 2+1024(a1),a1
	cmpa.l D_MEMTOP(a6),a1
	bcc .om
	; open a gap
	move.l D_PRGEND(a6),a1
	addq.l #2,a1			; end of the block to move
	move.l a1,d1
	sub.l a0,d1			; bytes
	bsr moveup			; moves [A0, A1) up by D5
	add.l d5,D_PRGEND(a6)
	move.w d5,(a0)+
	move.l d7,(a0)+
	lea D_CRUNCH(a6),a1
	move.l d6,d0
	subq.w #1,d0
.c:
	move.b (a1)+,(a0)+
	dbra d0,.c
	btst #0,d6			; LH + an odd length: there's a padding byte
	beq .r
	clr.b (a0)
.r:
	rts
.om:
	ERROR E_OM

; copy D1 bytes from A1 down to A2 (A2 < A1), word aligned. keeps D0/D5
movedown:
	lsr.l #1,d1
	beq .r
	subq.l #1,d1
.l:
	move.w (a1)+,(a2)+
	subq.l #1,d1
	bpl .l
.r:
	rts

; move the D1 bytes ending at A1 up by D5 bytes (word aligned). keeps A0/D5
moveup:
	lea (a1,d5.l),a2
	lsr.l #1,d1
	beq .r
	subq.l #1,d1
.l:
	move.w -(a1),-(a2)
	subq.l #1,d1
	bpl .l
.r:
	rts

; NEW: no program, nothing else either
do_new:
	lea D_SIZE(a6),a0
	clr.w (a0)
	move.l a0,D_PRGEND(a6)
	clr.l D_CONTPTR(a6)
	; fall into clear_all

; CLEAR: forget the variables, strings, the control stack and the READ position, and
; close the files
clear_all:
	jsr mouseclear			; (the mouse off, ON MOUSE off)
	jsr spclear			; (the sprites hidden and off)
	jsr sndclear			; (the voices stopped, ON SOUND off)
	bsr closeall
	move.l D_MEMTOP(a6),a0
	move.l a0,D_VARBOT(a6)
	move.l a0,D_TMPPTR(a6)
	move.l D_PRGEND(a6),a0
	addq.l #2,a0
	move.l a0,D_STRBOT(a6)
	move.l a0,D_STRTOP(a6)
	clr.l D_GARBAGE(a6)
	clr.l D_GCROOT(a6)
	clr.b D_ONERRF(a6)
	clr.b D_INERR(a6)
	clr.b D_LBLOK(a6)
	lea D_CSTTOP(a6),a0
	move.l a0,D_CSP(a6)
	lea D_SIZE(a6),a0
	; fall into restore_at

; RESTORE to the line at A0
restore_at:
	move.l a0,D_DATLIN(a6)
	addq.l #LH,a0
	move.l a0,D_DATPTR(a6)
	clr.b D_DATIN(a6)
	rts

; ---------------------------------------------------------------- console

; print D0.B. keeps all registers
putc:
	tst.l D_OUTPTR(a6)
	bne .mem
	tst.b D_FOUT(a6)
	bne .file
	move.b d0,IO_CON_CHAROUT
	move.b d0,IO_CON_REGISTER
	rts
.file:
	movem.l d0-d3/a0,-(sp)
	move.b d0,-(sp)			; (the byte at (sp))
	moveq #0,d3
	move.b D_FOUT(a6),d3
	subq.w #1,d3
	move.l sp,a0
	moveq #1,d2
	bsr fwrite
	addq.l #2,sp
	movem.l (sp)+,d0-d3/a0
	rts
.mem:
	move.l a0,-(sp)
	move.l D_OUTPTR(a6),a0
	move.b d0,(a0)
	cmp.b #13,d0
	bne .n
	move.b #10,(a0)			; lines end with a line feed in memory
.n:
	addq.l #1,a0
	move.l a0,D_OUTPTR(a6)
	move.l (sp)+,a0
	rts

crlf:
	move.l d0,-(sp)
	moveq #13,d0
	bsr putc
	move.l (sp)+,d0
	rts

space:
	move.l d0,-(sp)
	moveq #' ',d0
	bsr putc
	move.l (sp)+,d0
	rts

; start a new line unless the cursor is at the left edge
col0:
	tst.b IO_CON_CURSORH
	beq .r
	bsr crlf
.r:
	rts

; print the zero terminated string after the call. keeps all registers
pstr:
	move.l a0,-(sp)
	move.l d0,-(sp)
	move.l 8(sp),a0
.l:
	move.b (a0)+,d0
	beq .e
	bsr putc
	bra .l
.e:
	move.l a0,d0
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,8(sp)
	move.l (sp)+,d0
	move.l (sp)+,a0
	rts

; print the zero terminated string at A0. keeps all registers
puts:
	tst.b D_FOUT(a6)		; to a file: in one WRITE
	beq .c
	tst.l D_OUTPTR(a6)
	bne .c
	movem.l d0-d1/a0,-(sp)
	moveq #-1,d1
.n:
	addq.l #1,d1
	tst.b (a0,d1.l)
	bne .n
	bsr putn
	movem.l (sp)+,d0-d1/a0
	rts
.c:
	movem.l d0/a0,-(sp)
.l:
	move.b (a0)+,d0
	beq .e
	bsr putc
	bra .l
.e:
	movem.l (sp)+,d0/a0
	rts

; print D1 bytes at A0 (-> A0 after them, D1 = 0)
putn:
	tst.l d1
	beq .r
	tst.b D_FOUT(a6)		; to a file: in one WRITE
	beq .l
	tst.l D_OUTPTR(a6)
	bne .l
	movem.l d2-d3,-(sp)
	moveq #0,d3
	move.b D_FOUT(a6),d3
	subq.w #1,d3
	move.l d1,d2
	bsr fwrite
	adda.l d1,a0
	moveq #0,d1
	movem.l (sp)+,d2-d3
	rts
.l:
	move.b (a0)+,d0
	bsr putc
	subq.l #1,d1
	bne .l
.r:
	rts

; print D0:D1 as a signed decimal number
pint:
	bsr itoa
	bra puts

; wait for a key -> D0
getkey:
	tst.b IO_KEYQ_SIZE
	beq getkey
	moveq #0,d0
	move.b IO_KEYQ_WAITING,d0
	move.b d0,IO_KEYQ_DEQUEUE
	rts

; read a line into D_INBUF -> A0. N set (D0 = -1) if Ctrl-Z was pressed
inputline:
	lea D_INBUF(a6),a0
	moveq #0,d1
.l:
	bsr getkey
	cmp.b #13,d0
	beq .cr
	cmp.b #8,d0
	beq .bs
	cmp.b #BRKKEY,d0
	beq .brk
	cmp.b #' ',d0
	bcs .l
	cmp.w #250,d1
	bcc .l
	move.b d0,(a0)+
	addq.w #1,d1
	bsr putc
	bra .l
.bs:
	tst.w d1
	beq .l
	subq.w #1,d1
	subq.l #1,a0
	PRINTS <8," ",8>
	bra .l
.cr:
	clr.b (a0)
	bsr crlf
	lea D_INBUF(a6),a0
	moveq #0,d0
	rts
.brk:
	PRINTS <"^Z",13>
	moveq #-1,d0
	rts

; ---------------------------------------------------------------- text scanning

; skip spaces at A5
skipsp:
	cmp.b #' ',(a5)+
	beq skipsp
	subq.l #1,a5
	rts

; skip spaces at A5, then D0 = the next character (not taken). Z set at the end of the line.
; A ' comment counts as the end of the line (D0 = 0), so it can follow any statement
peek:
	cmp.b #' ',(a5)
	bne .p
	addq.l #1,a5
	bra peek
.p:
	move.b (a5),d0
	cmp.b #TK_APOS,d0
	beq .c
	tst.b d0
	rts
.c:
	moveq #0,d0
	rts

; the next character must be D0, take it
expect:
	move.l d0,-(sp)
	bsr peek
	cmp.b 3(sp),d0
	bne .sn
	addq.l #1,a5
	addq.l #4,sp
	rts
.sn:
	ERROR E_SN

	macro EXPECT
	moveq #\1,d0
	bsr expect
	endm

; is D0.B a letter? carry clear if so
isalpha:
	cmp.b #'A',d0
	bcs .no
	cmp.b #'Z'+1,d0
	bcs .yes
	cmp.b #'a',d0
	bcs .no
	cmp.b #'z'+1,d0
	bcc .no
.yes:
	andi.b #$fe,ccr
	rts
.no:
	ori.b #1,ccr
	rts

; is D0.B a digit? carry clear if so
isdigit:
	cmp.b #'0',d0
	bcs .no
	cmp.b #'9'+1,d0
	bcc .no
	andi.b #$fe,ccr
	rts
.no:
	ori.b #1,ccr
	rts

; A0 at a statement: move it to the ':' or the zero that ends it (keeps D1-D7/A1-A4)
skipstmt:
.l:
	move.b (a0),d0
	beq .e
	cmp.b #':',d0
	beq .e
	cmp.b #'"',d0
	bne .t
	addq.l #1,a0
.q:
	move.b (a0),d0
	beq .e
	addq.l #1,a0
	cmp.b #'"',d0
	bne .q
	bra .l
.t:
	cmp.b #TK_REM,d0
	beq skipeol
	cmp.b #TK_APOS,d0
	beq skipeol
	addq.l #1,a0
	bra .l
.e:
	rts

; A0 to the zero at the end of the line
skipeol:
	tst.b (a0)+
	bne skipeol
	subq.l #1,a0
	rts

; A0 at the ':' or zero after a statement in line A1: go to the start of the next statement
; (into the next line if need be). N set (D0 = -1) at the end of the program
nextstmt:
	tst.b (a0)
	beq .nl
	addq.l #1,a0
	moveq #0,d0
	rts
.nl:
	adda.w (a1),a1
	tst.w (a1)
	beq .end
	lea LH(a1),a0
	moveq #0,d0
	rts
.end:
	moveq #-1,d0
	rts

; skip spaces at A0, D0 = the next byte
peeka0:
	cmp.b #' ',(a0)
	bne .p
	addq.l #1,a0
	bra peeka0
.p:
	move.b (a0),d0
	rts

; ---------------------------------------------------------------- tokenizer

; crunch the text at A5 into tokens at A1. Keywords are whole words, so they have to be
; separated from names (FOR I=1 TO 10, not FORI=1TO10). Letters outside strings, REM and
; DATA are made upper case. Returns A1 after the final zero
crunch:
	move.l a1,a3			; start, for the length check
.l:
	move.l a1,d0
	sub.l a3,d0
	cmp.l #MAXLINE,d0
	bcc .ll
	move.b (a5)+,d0
	beq .end
	cmp.b #'"',d0
	beq .str
	cmp.b #'?',d0
	beq .print
	cmp.b #$27,d0
	beq .apos
	cmp.b #'*',d0
	beq .star
	bsr isalpha
	bcc .word
	move.b d0,(a1)+
	bra .l
.print:
	move.b #TK_PRINT,(a1)+
	bra .l
.star:
	; *name is a label at the start of a statement or after GOTO, GOSUB, THEN, ELSE,
	; RESTORE, RUN, RESUME or a comma (ON ... GOTO); anywhere else * multiplies
	move.b d0,(a1)+
	move.b (a5),d0
	bsr isalpha
	bcs .l
	move.l a1,a2
	subq.l #1,a2
.sb:
	cmpa.l a3,a2
	beq .lab			; the start of the line
	move.b -(a2),d0
	cmp.b #' ',d0
	beq .sb
	lea .after(pc),a4
.sa:
	tst.b (a4)
	beq .l
	cmp.b (a4)+,d0
	bne .sa
.lab:
	move.b (a5),d0
	bsr islabel
	bcs .l
	addq.l #1,a5
	cmp.b #'a',d0
	bcs .lu
	cmp.b #'z'+1,d0
	bcc .lu
	sub.b #$20,d0
.lu:
	move.b d0,(a1)+
	bra .lab
.after:
	dc.b ':',',',TK_GOTO,TK_GOSUB,TK_THEN,TK_ELSE,TK_RESTORE,TK_RUN,TK_RESUME,0
	even
.apos:
	move.b #TK_APOS,(a1)+
	bra .raw
.str:
	move.b d0,(a1)+
.sl:
	move.b (a5)+,d0
	beq .end
	move.b d0,(a1)+
	cmp.b #'"',d0
	bne .sl
	bra .l
.word:
	; a name or a keyword: letters and digits, then maybe $ % &
	lea D_WORD(a6),a2
	moveq #0,d2			; length
	subq.l #1,a5
.wl:
	move.b (a5),d0
	bsr isalpha
	bcc .wc
	bsr isdigit
	bcs .wsfx
.wc:
	cmp.b #'a',d0
	bcs .wu
	sub.b #$20,d0
.wu:
	addq.l #1,a5
	cmp.w #40,d2
	bcc .wl			; much too long to be anything; the name check catches it
	move.b d0,(a2)+
	addq.w #1,d2
	bra .wl
.wsfx:
	cmp.b #'$',d0
	beq .ws
	cmp.b #'%',d0
	beq .ws
	cmp.b #'&',d0
	bne .we
	cmp.b #'H',1(a5)		; A&H.. would be odd; &H after a name is not a suffix
	beq .we
	cmp.b #'h',1(a5)
	beq .we
.ws:
	addq.l #1,a5
	move.b d0,(a2)+
	addq.w #1,d2
.we:
	clr.b (a2)
	bsr findkw
	tst.w d0
	bne .kw
	; FNname / PROCname: the FN or PROC keyword, then the name
	lea D_WORD(a6),a2
	cmp.b #'F',(a2)
	bne .pr
	cmp.b #'N',1(a2)
	bne .name
	move.b 2(a2),d0
	bsr isalpha
	bcs .name
	move.b #TK_FN,(a1)+
	addq.l #2,a2
	bra .nl
.pr:
	cmp.b #'P',(a2)
	bne .name
	cmp.b #'R',1(a2)
	bne .name
	cmp.b #'O',2(a2)
	bne .name
	cmp.b #'C',3(a2)
	bne .name
	move.b 4(a2),d0
	bsr isalpha
	bcs .name
	move.b #TK_PROC,(a1)+
	addq.l #4,a2
	bra .nl
.kw:
	cmp.w #TK_EXT*256,d0
	bcs .k1
	move.b #TK_EXT,(a1)+		; a two byte token
	move.b d0,(a1)+
	bra .l
.k1:
	move.b d0,(a1)+
	cmp.b #TK_REM,d0
	beq .raw
	cmp.b #TK_DATA,d0
	beq .data
	bra .l
.name:
	lea D_WORD(a6),a2
.nl:
	move.b (a2)+,d0
	beq .l
	move.b d0,(a1)+
	bra .nl
.raw:
	; the rest of the line as it is
	move.l a1,d0
	sub.l a3,d0
	cmp.l #MAXLINE,d0
	bcc .ll
	move.b (a5)+,d0
	beq .end
	move.b d0,(a1)+
	bra .raw
.data:
	; as it is, up to a ':' outside quotes
	moveq #0,d1			; in quotes
.dl:
	move.l a1,d0
	sub.l a3,d0
	cmp.l #MAXLINE,d0
	bcc .ll
	move.b (a5),d0
	beq .end0
	cmp.b #'"',d0
	bne .dq
	not.b d1
.dq:
	tst.b d1
	bne .dc
	cmp.b #':',d0
	beq .l
.dc:
	addq.l #1,a5
	move.b d0,(a1)+
	bra .dl
.end0:
	addq.l #1,a5
.end:
	clr.b (a1)+
	rts
.ll:
	ERROR E_LL

; look up the word at D_WORD. D0 = its token, or 0
findkw:
	movem.l a0/a2/d1,-(sp)
	lea kwtab(pc),a0
	move.w #$80,d1
	bsr .find
	bne .r
	lea kwtab2(pc),a0
	move.w #TK_EXT*256+1,d1		; two byte tokens
	bsr .find
.r:
	movem.l (sp)+,a0/a2/d1
	rts
; look in table A0 (numbered from D1): D0 = the token, Z clear if found
.find:
.l:
	tst.b (a0)
	beq .no				; end of the table
	lea D_WORD(a6),a2
.c:
	move.b (a0)+,d0
	cmp.b (a2)+,d0
	bne .skip
	tst.b d0
	bne .c
	move.w d1,d0
	rts
.skip:
	tst.b d0
	beq .n
.s:
	tst.b (a0)+
	bne .s
.n:
	addq.w #1,d1
	bra .l
.no:
	moveq #0,d0
	rts

; print keyword D0 (a token)
putkw:
	movem.l d0-d1/a0,-(sp)
	lea kwtab(pc),a0
	and.w #$7f,d0
	bra .f
.s:
	tst.b (a0)+
	bne .s
.f:
	dbra d0,.s
	bsr puts
	movem.l (sp)+,d0-d1/a0
	rts

; print two byte keyword D0 (the TX_ number). keeps all registers
putkwx:
	movem.l d0-d1/a0,-(sp)
	lea kwtab2(pc),a0
	and.w #$ff,d0
	subq.w #1,d0
	bra .f
.s:
	tst.b (a0)+
	bne .s
.f:
	dbra d0,.s
	bsr puts
	movem.l (sp)+,d0-d1/a0
	rts

; the keywords with two byte tokens ($ff, then 1, 2, ...)
kwtab2:
	dc.b "TIMEGET",0,"TIME$",0,"TIMEYEAR",0,"TIMEMONTH",0,"TIMEDOM",0,"TIMEDOW",0
	dc.b "TIMEHOUR",0,"TIMEMINUTE",0,"TIMESECOND",0,"TIMEMS",0,"TIMEEPOCH",0
	dc.b "HELP",0,"PACK",0,"UNPACK",0,"GRADRECTANGLE",0,"GRADCIRCLE",0,"DITHER",0,"DRAWTEXT",0,"TEXTWIDTH",0,"MLIST",0,"INGEST",0
	dc.b "OPEN",0,"CLOSE",0,"WRITE",0,"KILL",0,"NAME",0,"PREFIX",0,"CATALOG",0,"FILER",0
	dc.b "MKDIR",0,"RMDIR",0
	dc.b "SLEEP",0
	dc.b "SPRITES",0,1,0,"SPRITE",0,"SPRITEMOVE",0,"SPRITESHAPE",0,"SPRITEHIDE",0
	dc.b "SPRITESHOW",0,"SHAPE",0,"SHAPEPLOT",0,"SHAPEROW",0,"SHAPEGRAB",0,"LOADSHAPES",0
	dc.b "SAVESHAPES",0,"SHAPECLEAR",0,"STAMP",0,"SPRITEMEM",0,"FRAME",0
	dc.b "SHAPESIZE",0,"SPRITEX",0,"SPRITEY",0,"SPRITEHIT",0,"TICKS",0
	dc.b "TILES",0,"TILESET",0,"LOADTILES",0,1,0,"TILEGRAB",0,"TILEROW",0,"TILEMAP",0
	dc.b "LOADMAP",0,"SAVEMAP",0,"TILE",0,"MAPROW",0,"SCROLL",0,"TILEWINDOW",0
	dc.b "TILEKEY",0,"TILEAT",0
	dc.b "SOUNDS",0,"LOADSOUND",0,"SAVESOUND",0,"MAKESOUND",0,"SOUNDLOOP",0,"SOUNDRATE",0
	dc.b "SOUNDCLEAR",0,"VOICE",0,"TRIGGER",0,"RELEASE",0,"PLAY",0,"VOICEOFF",0
	dc.b "VOICERATE",0,"VOICEVOL",0,"VOICEPAN",0,"VOICEFILTER",0,"VOICEREG",0,"VOICEMUTE",0
	dc.b "VOICESOLO",0,"SOUNDVOL",0,"SOUNDMIX",0,"SOUND",0
	dc.b "PLAYING",0,"VOICEPOS",0,"SOUNDLEN",0,"SOUNDADDR",0,"SOUNDAVAIL",0,"VOICEEND",0
	dc.b "TYPE",0,"ASSETMEM",0,"PAGE",0,"VIEWPAGE",0,"DRAWPAGE",0,"MAKEDATA",0
	dc.b "MOUSE",0,"MOUSESHAPE",0,"MOUSEX",0,"MOUSEY",0,"MOUSEB",0,"MOUSEEVENT",0
	dc.b "EVENTX",0,"EVENTY",0,"EVENTB",0,"SCRW",0,"SCRH",0
	dc.b 0
	even

; the keywords in token order (from $80). A word is a keyword only if it matches exactly
kwtab:
	dc.b "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
	dc.b "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
	dc.b "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
	dc.b "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
	dc.b "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
	dc.b "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
	dc.b "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
	dc.b "FILLRECTANGLE",0,"FILLCIRCLE",0
	dc.b "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
	; $c1
	dc.b "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
	dc.b "USING",0,"FN",0
	; $cd: functions
	dc.b "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
	dc.b "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
	dc.b "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
	dc.b "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
	dc.b "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
	dc.b "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0,"EDIT",0,"BEEP",0
	dc.b 0
	even

; ---------------------------------------------------------------- LIST, DELETE

; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
range:
	moveq #0,d6
	move.l #DIRECT-1,d7
	moveq #0,d5
	bsr peek
	bsr isdigit
	bcs .dash
	bsr linenum
	move.l d0,d6
	move.l d0,d7
	moveq #1,d5
	bsr peek
.dash:
	cmp.b #'-',d0
	bne .r
	addq.l #1,a5
	moveq #1,d5
	move.l #DIRECT-1,d7
	bsr peek
	bsr isdigit
	bcs .r
	bsr linenum
	move.l d0,d7
.r:
	rts

st_list:
	bsr range
	move.l d6,d0
	bsr findline
	bsr pgstart
.l:
	tst.w (a0)
	beq .done
	move.l LNUM(a0),d0
	cmp.l d7,d0
	bhi .done
	bsr listline
	bsr linelen			; the rows it took (a long line wraps)
	move.l d0,-(sp)
	bsr scrsize
	move.l d0,d1			; (the width)
	move.l (sp)+,d0
	divu d1,d0
	and.l #$ffff,d0
	addq.l #1,d0
	bsr pgrows			; a full screen: wait for space
	bmi .done
	adda.w (a0),a0
	bsr brkkey
	beq .l
.done:
	jmp ready

; how many characters LIST prints for line A0 -> D0. keeps everything else
linelen:
	movem.l d1-d3/a0-a2,-(sp)
	move.l a0,a2
	moveq #0,d0
	move.l LNUM(a2),d1
	bsr itoa			; the number
	moveq #1,d3			; and the space after it
.n:
	tst.b (a0)+
	beq .t
	addq.l #1,d3
	bra .n
.t:
	lea LH(a2),a1
	moveq #0,d2			; in quotes
.l:
	move.b (a1)+,d0
	beq .e
	cmp.b #'"',d0
	bne .q
	not.b d2
.q:
	tst.b d2
	bne .one
	tst.b d0
	bpl .one
	cmp.b #TK_EXT,d0
	bne .kw
	move.b (a1)+,d0
	bsr kwname2
	bra .kl
.kw:
	move.b d0,d1
	bsr kwname
.kl:
	tst.b (a0)+
	beq .kd
	addq.l #1,d3
	bra .kl
.kd:
	cmp.b #TK_REM,d1
	beq .raw
	cmp.b #TK_APOS,d1
	beq .raw
	bra .l
.raw:
	tst.b (a1)+
	beq .e
	addq.l #1,d3
	bra .raw
.one:
	addq.l #1,d3
	bra .l
.e:
	move.l d3,d0
	movem.l (sp)+,d1-d3/a0-a2
	rts

; print line A0 (number, a space, the text). keeps A0
listline:
	movem.l a0-a1,-(sp)
	move.l a0,a1
	move.l LNUM(a1),d1
	moveq #0,d0
	bsr pint
	bsr space
	lea LH(a1),a1
	moveq #0,d1			; in quotes
.l:
	move.b (a1)+,d0
	beq .e
	cmp.b #'"',d0
	bne .t
	not.b d1
.t:
	tst.b d1
	bne .c
	tst.b d0
	bpl .c
	cmp.b #TK_EXT,d0
	bne .k
	move.b (a1)+,d0
	bsr putkwx
	bra .l
.k:
	bsr putkw
	cmp.b #TK_REM,d0
	beq .raw
	cmp.b #TK_APOS,d0
	beq .raw
	bra .l
.c:
	bsr putc
	bra .l
.raw:
	move.b (a1)+,d0
	beq .e
	bsr putc
	bra .raw
.e:
	bsr crlf
	movem.l (sp)+,a0-a1
	rts

; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
brkkey:
	tst.b IO_KEYQ_SIZE
	beq .r
	move.b #BRKKEY,IO_KEYQ_FIND	; anywhere in the queue
	moveq #0,d0
	move.b IO_KEYQ_FOUND,d0
.r:
	rts

st_delete:
	bsr range
	tst.l d5
	beq .sn
.l:
	move.l d6,d0
	bsr findline
	tst.w (a0)
	beq .done
	move.l LNUM(a0),d0
	cmp.l d7,d0
	bhi .done
	move.l d0,d6			; delete this one
	movem.l d6-d7,-(sp)
	move.l d0,d7
	moveq #0,d6
	bsr edit_line
	movem.l (sp)+,d6-d7
	bra .l
.done:
	bsr clear_all
	clr.l D_CONTPTR(a6)
	jmp ready
.sn:
	ERROR E_SN

; ---------------------------------------------------------------- running

; start the statement at A5 (or the ':' or end of line before it)
newstmt:
	move.l D_STMTSP(a6),sp		; (STACKTOP, or the base of an FN/PROC call)
	tst.b IO_KEYQ_SIZE		; Ctrl-Z? (even behind keys typed ahead)
	beq .nb
	move.b #BRKKEY,IO_KEYQ_FIND
	tst.b IO_KEYQ_FOUND
	bne do_break
.nb:
	tst.b D_SNDF(a6)		; ON SOUND: a voice that ended calls its handler
	beq .nsd
	jsr sndpoll
.nsd:
	tst.b D_MF(a6)			; ON MOUSE: a press calls its handler
	beq .nmo
	jsr mpoll
.nmo:
	move.l D_VARBOT(a6),d0		; temporaries start again (below the caller's, in a call)
	move.l D_TMPBASE(a6),d1
	beq .tb
	cmp.l d0,d1
	bcc .tb
	move.l d1,d0
.tb:
	move.l d0,D_TMPPTR(a6)
	; low on space and some of the heap is dead: compact it now, while no temporary
	; string can be pointing into it
	tst.l D_GARBAGE(a6)
	beq .s
	move.l D_TMPPTR(a6),d0
	sub.l D_STRTOP(a6),d0
	cmp.l #$22000,d0
	bcc .s
	bsr gc
.s:
	move.b (a5)+,d0
	cmp.b #' ',d0
	beq .s
	cmp.b #':',d0
	beq .s
	tst.b d0
	beq nextline
	lea -1(a5),a0
	move.l a0,D_STMT(a6)
	tst.b d0
	bpl ns_let
	cmp.b #TK_MID,d0
	bne .nm
	bsr st_midset
	bra after_stmt
.nm:
	cmp.b #TK_SAVE,d0
	bne .nl
	bsr st_save
	bra after_stmt
.nl:
	cmp.b #TK_LOAD,d0
	bne .nt
	bsr st_load
	bra after_stmt
.nt:
	cmp.b #TK_SAVETEXT,d0
	bne .nu
	bsr st_savetext
	bra after_stmt
.nu:
	cmp.b #TK_LOADTEXT,d0
	bne .nk
	bsr st_loadtext
	bra after_stmt
.nk:
	cmp.b #TK_EDIT,d0
	bne .nb2
	bra st_edit			; (it ends at ready)
.nb2:
	cmp.b #TK_BEEP,d0
	bne .ne
	bsr st_beep
	bra after_stmt
.ne:
	cmp.b #TK_EXT,d0
	bne .nx
	move.b (a5)+,d0			; a two byte token: TIMEGET and HELP are statements
	cmp.b #TX_OPEN,d0		; the file statements: from a table
	bcs .hp
	cmp.b #TX_RMDIR,d0
	bhi .sl
	sub.b #TX_OPEN,d0
	and.w #$ff,d0
	add.w d0,d0
	add.w d0,d0
	lea fsttab(pc),a0
	move.l (a0,d0.w),a0
	jsr (a0)
	bra after_stmt
.sl:
	cmp.b #TX_SLEEP,d0
	bne .sp
	bsr st_sleep
	bra after_stmt
.sp:
	cmp.b #TX_SPRITES,d0
	bne .sq
	jsr st_sprites
	bra after_stmt
.sq:
	cmp.b #TX_TYPE,d0
	bne .sa
	jsr st_type
	bra after_stmt
.sa:
	cmp.b #TX_ASSETMEM,d0
	bne .pg
	jsr st_assetmem
	bra after_stmt
.pg:
	cmp.b #TX_PAGE,d0
	bcs .sr
	cmp.b #TX_DRAWPAGE,d0
	bhi .sr
	jsr st_page			; PAGE, VIEWPAGE, DRAWPAGE (D0 = which)
	bra after_stmt
.sr:
	cmp.b #TX_MAKEDATA,d0
	bne .mo
	jmp st_makedata
.mo:
	cmp.b #TX_MOUSE,d0
	bne .ms
	jsr st_mouse
	bra after_stmt
.ms:
	cmp.b #TX_MOUSESHAPE,d0
	bne .sm
	jsr st_mouseshape
	bra after_stmt
.sm:
	cmp.b #TX_SPRITE,d0
	bcs ns_sn
	cmp.b #TX_SNDLAST,d0
	bhi ns_sn
	sub.b #TX_SPRITE,d0
	and.w #$ff,d0
	add.w d0,d0
	add.w d0,d0
	lea sprstab,a0
	move.l (a0,d0.w),a0
	jsr (a0)
	bra after_stmt
.hp:
	cmp.b #TX_HELP,d0
	bne .pk
	bsr st_help
	bra after_stmt
.pk:
	cmp.b #TX_PACK,d0
	bne .up
	bsr st_pack
	bra after_stmt
.up:
	cmp.b #TX_UNPACK,d0
	bne .gr
	bsr st_unpack
	bra after_stmt
.gr:
	cmp.b #TX_GRADRECT,d0
	bne .gc
	bsr st_gradrect
	bra after_stmt
.gc:
	cmp.b #TX_GRADCIRCLE,d0
	bne .di
	bsr st_gradcircle
	bra after_stmt
.di:
	cmp.b #TX_DITHER,d0
	bne .dt
	bsr st_dither
	bra after_stmt
.dt:
	cmp.b #TX_DRAWTEXT,d0
	bne .ml
	bsr st_drawtext
	bra after_stmt
.ml:
	cmp.b #TX_MLIST,d0
	bne .ig
	bsr st_mlist
	bra after_stmt
.ig:
	cmp.b #TX_INGEST,d0
	bne .tg
	bsr st_ingest
	bra after_stmt
.tg:
	cmp.b #TX_TIMEGET,d0
	bne ns_sn
	bsr st_timeget
	bra after_stmt
.nx:
	cmp.b #TK_LASTST,d0
	bhi ns_sn
	and.w #$7f,d0
	add.w d0,d0
	add.w d0,d0
	lea stmttab(pc),a0
	move.l (a0,d0.w),a0
	jsr (a0)
after_stmt:
	bsr peek
	beq newstmt
	cmp.b #':',d0
	beq newstmt
	cmp.b #TK_ELSE,d0
	beq newstmt
ns_sn:
	ERROR E_SN
ns_let:
	cmp.b #'*',d0			; *label: nothing to do
	bne .nl
.lb:
	move.b (a5),d0
	bsr islabel
	bcs after_stmt
	addq.l #1,a5
	bra .lb
.nl:
	subq.l #1,a5
	bsr isalpha
	bcs ns_sn
	bsr st_let
	bra after_stmt

stmttab:
	dc.l st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
	dc.l st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
	dc.l st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
	dc.l st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
	dc.l st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
	dc.l st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
	dc.l st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
	dc.l st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc

; the end of a line: go on to the next one
nextline:
	move.l D_CURLIN(a6),a0
	cmp.l #DIRECT,LNUM(a0)
	beq .direct
	adda.w (a0),a0
	tst.w (a0)
	beq .end
	bsr enterline
	bra newstmt
.end:
	tst.l D_CALLFR(a6)		; the end of the program in an FN/PROC body
	beq .pend
	ERROR E_DF
.pend:
	bsr closeall			; the program ended: as END
	jsr sndhalt
.direct:
	jmp ready

; make A0 the current line, A5 its start
enterline:
	move.l a0,D_CURLIN(a6)
	lea LH(a0),a5
	clr.b D_SLIF(a6)
	tst.b D_TRACE(a6)
	beq .r
	moveq #'[',d0
	bsr putc
	moveq #0,d0
	move.l LNUM(a0),d1
	bsr pint
	moveq #']',d0
	bsr putc
	move.l D_CURLIN(a6),a0
.r:
	rts

; go to line D0
goline:
	bsr findline
	tst.l d1
	beq .us
	bsr enterline
	bra newstmt
.us:
	ERROR E_US

; ---------------------------------------------------------------- errors and break

error:
	lea STACKTOP,sp
	bsr lsabort			; (LOADTEXT's file, if it was reading one)
	tst.l D_EDP(a6)
	bne ederr			; EDIT taking in its text: on to the next line
	move.l D_CALLFR(a6),d2		; inside an FN/PROC body: not trapped
	move.l d2,-(sp)
	bsr toplevel
	move.l (sp)+,d2
	cmp.w #E_UP,d0
	beq .num
	lea gwnum(pc),a0
	moveq #0,d1
	move.b (a0,d0.w),d1
	move.l d1,D_ERRNUM(a6)
.num:
	move.w d0,D_ERRCODE(a6)
	move.l D_CURLIN(a6),a0
	move.l LNUM(a0),D_ERRLINE(a6)
	cmp.l #DIRECT,LNUM(a0)
	bne .p
	clr.l D_ERRLINE(a6)
	bra .show			; direct commands aren't trapped
.p:
	tst.l d2
	bne .show
	tst.b D_ONERRF(a6)
	beq .show
	tst.b D_INERR(a6)
	bne .show			; an error in the handler stops the program
	move.l a0,D_ERRLIN(a6)
	move.l D_STMT(a6),D_ERRSTMT(a6)
	move.l d0,d7
	move.l D_ONERR(a6),d0
	bsr findline
	tst.l d1
	beq .nh
	st D_INERR(a6)
	bsr enterline
	jmp newstmt
.nh:
	move.l d7,d0
.show:
	clr.b D_INERR(a6)
	tst.l D_ERRLINE(a6)		; a program stopped: its voices too
	beq .sv
	jsr sndhalt
.sv:
	move.l d0,d7
	bsr textback
	bsr col0
	moveq #'?',d0
	bsr putc
	lea errmsgs(pc),a0
	bra .f
.s:
	tst.b (a0)+
	bne .s
.f:
	dbra d7,.s
	bsr puts
	cmp.w #E_UP,D_ERRCODE(a6)
	bne .e
	moveq #0,d0
	move.l D_ERRNUM(a6),d1
	bsr space
	bsr pint
.e:
	PRINTS " error"
	bsr inline
	cmp.w #E_PM,D_ERRCODE(a6)
	bne .np
	jsr pmshow
.np:
	bsr crlf
	clr.l D_CONTPTR(a6)
	lea D_CSTTOP(a6),a0
	move.l a0,D_CSP(a6)
	jmp ready

; print " in <line>" unless it was a direct command
inline:
	move.l D_CURLIN(a6),a0
	cmp.l #DIRECT,LNUM(a0)
	beq .r
	PRINTS " in "
	moveq #0,d0
	move.l LNUM(a0),d1
	bsr pint
.r:
	rts

errmsgs:
	dc.b "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
	dc.b "Overflow",0,"Division by zero",0,"Illegal function call",0
	dc.b "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
	dc.b "Bad subscript",0,"Redimensioned array",0,"String too long",0
	dc.b "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
	dc.b "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
	dc.b "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
	dc.b "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
	dc.b "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
	dc.b "Not a packed program",0,"Packed by another BASIC version",0
	dc.b "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
	dc.b "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
	dc.b "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
	dc.b "Path not found",0,"Protected memory",0,"Direct mode only",0
	even

; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
gwnum:
	dc.b 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
	dc.b 39,40
	dc.b 52,53,54,55,57,58,61,62,64,67,68,70,76,41,77
	even

; Ctrl-Z: stop, remembering where for CONT
do_break:
	jsr sndalloff			; (the voices stopped)
	bsr textback
	bsr col0
	tst.l D_CALLFR(a6)
	beq .top
	bsr toplevel			; stopped inside an FN/PROC: no CONT
	lea D_CSTTOP(a6),a0
	move.l a0,D_CSP(a6)
	PRINTS "Break"
	bsr inline
	bsr crlf
	clr.l D_CONTPTR(a6)
	jmp ready
.top:
	move.l a5,D_CONTPTR(a6)
	move.l D_CURLIN(a6),a0
	move.l a0,D_CONTLIN(a6)
	cmp.l #DIRECT,LNUM(a0)
	bne .p
	clr.l D_CONTPTR(a6)		; can't continue a direct command
.p:
	PRINTS "Break"
	bsr inline
	bsr crlf
	jmp ready

; ---------------------------------------------------------------- simple statements

st_end:
	bsr peek
	cmp.b #TK_PROC,d0
	beq .proc
	cmp.b #TK_FN,d0
	beq .fn
	clr.l D_CONTPTR(a6)
	bsr closeall
	jsr sndhalt			; (the voices stopped)
	jmp ready
.proc:
	addq.l #1,a5
	move.l D_CALLFR(a6),d0
	beq .ep
	move.l d0,a0
	cmp.w #2,FN_TYPE(a0)
	bne .ep
	bra endcall
.fn:
	ERROR E_EF			; an FN has to end with RETURN value
.ep:
	ERROR E_EP

; the end of a multi-line FN/PROC: drop its control stack, back to ucall
endcall:
	move.l D_CSP(a6),a0
	lea D_CSTTOP(a6),a1
.l:
	cmpa.l a1,a0
	bcc .r
	cmp.w #F_CALL,FR_TYPE(a0)
	beq .f
	lea FRAME(a0),a0
	bra .l
.f:
	lea FRAME(a0),a0
	move.l a0,D_CSP(a6)
.r:
	move.l D_STMTSP(a6),sp
	rts

st_stop:
	bra do_break

st_new:
	bsr do_new
	jmp ready

st_clear:
	bra clear_all

st_cont:
	move.l D_CONTPTR(a6),d0
	beq .cn
	move.l d0,a5
	clr.l D_CONTPTR(a6)
	move.l D_CONTLIN(a6),D_CURLIN(a6)
	clr.b D_SLIF(a6)
	bra newstmt
.cn:
	ERROR E_CN

st_rem:
	move.l a5,a0
	bsr skipeol
	move.l a0,a5
	rts

st_data:
	move.l a5,a0
	bsr skipstmt
	move.l a0,a5
	rts

st_monitor:
	jsr mouseclear			; (the mouse off)
	jsr sndalloff			; (the voices stopped)
	clr.b IO_SPRON			; (the sprites off)
	jsr layoff			; (and the tile layer)
	moveq #9,d0
	trap #15

st_tron:
	st D_TRACE(a6)
	rts
st_troff:
	clr.b D_TRACE(a6)
	rts

st_randomize:
	bsr peek			; the random numbers come from the machine: nothing to seed
	beq .r
	cmp.b #':',d0
	beq .r
	bsr eval
.r:
	rts

st_cls:
	move.b #' ',IO_CON_CHAROUT
	move.b d0,IO_CON_CLS
	clr.b IO_CON_CURSORH
	clr.b IO_CON_CURSORV
	rts

; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
st_locate:
	moveq #1,d0
	moveq #2,d1
	bsr gargs
	move.l D_GARG(a6),d3		; column
	move.l D_GARG+4(a6),d2		; row
	cmp.w #1,D_GCNT(a6)
	bne .chk
	move.l d3,d2			; just a row: column 0
	moveq #0,d3
.chk:
	bsr scrsize
	cmp.l d0,d3
	bcc .fc
	cmp.l d1,d2
	bcc .fc
	move.b d3,IO_CON_CURSORH
	move.b d2,IO_CON_CURSORV
	rts
.fc:
	ERROR E_FC

; COLOR(foreground [, background]): text colors, 0-15
st_color:
	moveq #1,d0
	moveq #2,d1
	bsr gargs
	move.l D_GARG(a6),d1
	cmp.l #16,d1
	bcc .fc
	move.b IO_CON_COLOR,d2
	and.b #$f0,d2
	or.b d1,d2
	cmp.w #2,D_GCNT(a6)
	bne .set
	move.l D_GARG+4(a6),d1
	cmp.l #16,d1
	bcc .fc
	lsl.b #4,d1
	and.b #$0f,d2
	or.b d1,d2
.set:
	move.b d2,IO_CON_COLOR
	rts
.fc:
	ERROR E_FC

; POKE address, byte
st_poke:
	bsr evaladdr
	move.l d1,-(sp)
	EXPECT ','
	bsr evalbyte
	move.l (sp)+,a0
	move.b d1,(a0)
	rts

; CALL address [, D0 [, D1 ...]]
st_call:
	bsr docall
	rts

; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON

st_run:
	bsr peek
	bsr isjump
	bcs .top
	bsr jumpline
	move.l d0,-(sp)
	bsr clear_all
	clr.l D_CONTPTR(a6)
	move.l (sp)+,d0
	bra goline
.top:
	bsr clear_all
	clr.l D_CONTPTR(a6)
	lea D_SIZE(a6),a0
	tst.w (a0)
	beq .r
	bsr enterline
	bra newstmt
.r:
	jmp ready

st_goto:
	bsr jumpline
	bra goline

st_gosub:
	bsr jumpline
	move.l d0,-(sp)
	bsr gosubframe
	move.l (sp)+,d0
	bra goline

; push a GOSUB frame returning to A5
gosubframe:
	bsr pushframe
	move.w #F_GOSUB,FR_TYPE(a0)
	clr.w FR_KIND(a0)		; (1: ON SOUND's, 2: ON MOUSE's)
	move.l D_CURLIN(a6),FR_LINE(a0)
	move.l a5,FR_TEXT(a0)
	move.b D_SLIF(a6),FR_SLIF(a0)
	rts

; make room for a frame on the control stack -> A0
pushframe:
	move.l D_CSP(a6),a0
	lea -FRAME(a0),a0
	lea D_CSTBOT(a6),a1
	cmpa.l a1,a0
	bcs .om
	move.l a0,D_CSP(a6)
	rts
.om:
	ERROR E_OM

st_return:
	bsr peek			; RETURN value: the end of an FN
	beq .g
	cmp.b #':',d0
	beq .g
	cmp.b #TK_ELSE,d0
	beq .g
	move.l D_CALLFR(a6),d0
	beq .rg
	move.l d0,a0
	cmp.w #1,FN_TYPE(a0)
	bne .rg
	bsr eval
	bra endcall
.g:
	move.l D_CSP(a6),a0
	lea D_CSTTOP(a6),a1
.l:
	cmpa.l a1,a0
	bcc .rg
	cmp.w #F_GOSUB,FR_TYPE(a0)
	beq .f
	cmp.w #F_CALL,FR_TYPE(a0)
	beq .rg
	lea FRAME(a0),a0
	bra .l
.f:
	move.l FR_LINE(a0),D_CURLIN(a6)
	move.l FR_TEXT(a0),a5
	move.b FR_SLIF(a0),D_SLIF(a6)
	move.w FR_KIND(a0),d0
	lea FRAME(a0),a0
	move.l a0,D_CSP(a6)
	tst.w d0
	beq after_stmt
	cmp.w #2,d0
	beq .mret
	clr.b D_SNDIN(a6)		; the end of ON SOUND's handler: back to the statement it
	bra newstmt			; came before
.mret:
	clr.b D_MIN(a6)			; the same for ON MOUSE's
	bra newstmt
.rg:
	ERROR E_RG

; ON expr GOTO/GOSUB line, line, ...
st_on:
	bsr peek
	cmp.b #TK_ERROR,d0
	beq st_onerror
	cmp.b #TK_EXT,d0		; ON SOUND GOSUB
	bne .nsd
	cmp.b #TX_SOUND,1(a5)
	bne .nmo
	jmp st_onsound
.nmo:
	cmp.b #TX_MOUSE,1(a5)		; ON MOUSE GOSUB
	bne .nsd
	jmp st_onmouse
.nsd:
	cmp.b #TK_ERR,d0		; ON ERR GOTO line: the same as ON ERROR GOTO (ON (ERR)
	bne .ne				; GOTO ... is the computed GOTO)
	move.l a5,-(sp)
	addq.l #1,a5
	bsr peek
	move.l (sp)+,a5
	cmp.b #TK_GOTO,d0
	beq st_onerror
.ne:
	bsr evalint
	move.l d1,d7			; the choice (only the low long matters if the high is 0)
	tst.l d0
	beq .k
	moveq #0,d7			; way out of range: nothing chosen
.k:
	bsr peek
	move.b d0,d6
	cmp.b #TK_GOTO,d0
	beq .ok
	cmp.b #TK_GOSUB,d0
	bne .sn
.ok:
	addq.l #1,a5
	moveq #0,d5			; the line chosen, if any
	moveq #0,d4			; found one
.l:
	bsr jumpline
	subq.l #1,d7
	bne .n
	move.l d0,d5
	moveq #1,d4
.n:
	bsr peek
	cmp.b #',',d0
	bne .e
	addq.l #1,a5
	bra .l
.e:
	tst.l d4
	beq .r
	cmp.b #TK_GOSUB,d6
	bne .g
	move.l d5,-(sp)
	bsr gosubframe
	move.l (sp)+,d5
.g:
	move.l d5,d0
	bra goline
.r:
	rts
.sn:
	ERROR E_SN

; ---------------------------------------------------------------- IF, ELSE, ENDIF

; IF cond THEN stmts [ELSE stmts]      on one line
; IF cond THEN line [ELSE line]
; IF cond GOTO line [ELSE ...]
; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
st_if:
	bsr evaltruth
	move.l d0,d7
	bsr peek
	cmp.b #TK_GOTO,d0
	beq .goto
	cmp.b #TK_THEN,d0
	bne .sn
	addq.l #1,a5
	bsr peek
	beq .block
	cmp.b #TK_REM,d0
	beq .block
	cmp.b #TK_APOS,d0
	beq .block
	tst.l d7
	beq .false
	bsr isjump
	bcs .stmts
	bsr jumpline
	bra goline
.stmts:
	st D_SLIF(a6)
	bra newstmt
.goto:
	addq.l #1,a5
	tst.l d7
	beq .false
	bsr jumpline
	bra goline
.block:
	tst.l d7
	beq .bfalse
	move.l a5,a0			; true: on to the next line
	bsr skipeol
	move.l a0,a5
	rts
.bfalse:
	moveq #0,d6			; find ELSE or ENDIF
	bra skipblock
.false:
	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
	move.l a5,a0
	moveq #0,d1
.fl:
	move.b (a0)+,d0
	beq .none
	cmp.b #'"',d0
	bne .ft
.fq:
	move.b (a0)+,d0
	beq .none
	cmp.b #'"',d0
	bne .fq
	bra .fl
.ft:
	cmp.b #TK_REM,d0
	beq .none
	cmp.b #TK_APOS,d0
	beq .none
	cmp.b #TK_IF,d0
	bne .fe
	addq.l #1,d1
	bra .fl
.fe:
	cmp.b #TK_ELSE,d0
	bne .fl
	subq.l #1,d1
	bpl .fl
	move.l a0,a5			; after the ELSE
	bsr peek
	bsr isjump
	bcs newstmt
	bsr jumpline
	bra goline
.none:
	bra nextline
.sn:
	ERROR E_SN

; ELSE reached by running: the end of a THEN part
st_else:
	tst.b D_SLIF(a6)
	beq .block
	clr.b D_SLIF(a6)
	bra nextline
.block:
	moveq #1,d6			; find ENDIF
	; fall into skipblock

; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
skipblock:
	move.l a5,a0
	move.l D_CURLIN(a6),a1
	moveq #0,d5			; nesting
	bsr skipstmt
.l:
	bsr nextstmt
	bmi .if
	bsr peeka0
	cmp.b #TK_IF,d0
	beq .nif
	cmp.b #TK_ENDIF,d0
	beq .end
	cmp.b #TK_ELSE,d0
	beq .else
	cmp.b #TK_ELSEIF,d0
	beq .elseif
.sk:
	bsr skipstmt
	bra .l
.elseif:
	tst.l d5
	bne .sk1
	tst.l d6
	bne .sk1
	; test it: true runs this part, false keeps looking
	lea 1(a0),a5
	move.l a1,D_CURLIN(a6)
	bsr evaltruth
	move.l d0,d7
	bsr peek
	cmp.b #TK_THEN,d0
	bne .et
	addq.l #1,a5
.et:
	clr.b D_SLIF(a6)
	tst.l d7
	bne newstmt
	move.l a5,a0
	move.l D_CURLIN(a6),a1
	moveq #0,d5
	moveq #0,d6
	bra .sk
.nif:
	bsr isblockif
	bne .nb
	addq.l #1,d5
.nb:
	bsr skipeol
	bra .l
.end:
	subq.l #1,d5
	bpl .sk1
	addq.l #1,a0			; found: carry on after ENDIF
	bra .found
.sk1:
	addq.l #1,a0
	bra .sk
.else:
	tst.l d5
	bne .sk1
	tst.l d6
	bne .sk1
	addq.l #1,a0
.found:
	move.l a0,a5
	move.l a1,D_CURLIN(a6)
	clr.b D_SLIF(a6)
	bra newstmt
.if:
	ERROR E_IF

; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
isblockif:
	move.l a0,a2
.l:
	move.b (a2)+,d0
	beq .no
	cmp.b #'"',d0
	bne .t
.q:
	move.b (a2)+,d0
	beq .no
	cmp.b #'"',d0
	bne .q
	bra .l
.t:
	cmp.b #TK_REM,d0
	beq .no
	cmp.b #TK_APOS,d0
	beq .no
	cmp.b #TK_THEN,d0
	bne .l
.s:
	move.b (a2)+,d0
	cmp.b #' ',d0
	beq .s
	tst.b d0
	beq .yes
	cmp.b #TK_REM,d0
	beq .yes
	cmp.b #TK_APOS,d0
	beq .yes
.no:
	moveq #1,d0
	rts
.yes:
	moveq #0,d0
	rts

st_endif:
	rts

; ---------------------------------------------------------------- WHILE, REPEAT

st_while:
	bsr evaltruth
	tst.l d0
	beq .skip
	; true: push a frame that comes back to this WHILE, unless it's already there
	move.l D_CSP(a6),a0
	lea D_CSTTOP(a6),a1
	cmpa.l a1,a0
	bcc .push
	cmp.w #F_WHILE,FR_TYPE(a0)
	bne .push
	move.l D_STMT(a6),d0
	cmp.l FR_TEXT(a0),d0
	beq .r
.push:
	bsr pushframe
	move.w #F_WHILE,FR_TYPE(a0)
	move.l D_CURLIN(a6),FR_LINE(a0)
	move.l D_STMT(a6),FR_TEXT(a0)
	move.b D_SLIF(a6),FR_SLIF(a0)
.r:
	rts
.skip:
	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
	move.l D_CSP(a6),a0
	lea D_CSTTOP(a6),a1
	cmpa.l a1,a0
	bcc .s
	cmp.w #F_WHILE,FR_TYPE(a0)
	bne .s
	move.l D_STMT(a6),d0
	cmp.l FR_TEXT(a0),d0
	bne .s
	lea FRAME(a0),a0
	move.l a0,D_CSP(a6)
.s:
	move.l a5,a0
	move.l D_CURLIN(a6),a1
	moveq #0,d5
	bsr skipstmt
.l:
	bsr nextstmt
	bmi .wh
	bsr peeka0
	cmp.b #TK_WHILE,d0
	bne .w
	addq.l #1,d5
	bra .n
.w:
	cmp.b #TK_WEND,d0
	bne .n
	subq.l #1,d5
	bpl .n
	addq.l #1,a0
	move.l a0,a5
	move.l a1,D_CURLIN(a6)
	clr.b D_SLIF(a6)
	bra after_stmt
.n:
	bsr skipstmt
	bra .l
.wh:
	ERROR E_WH

; WEND: back to the WHILE, which tests again
st_wend:
	move.l D_CSP(a6),a0
	lea D_CSTTOP(a6),a1
	cmpa.l a1,a0
	bcc .ww
	cmp.w #F_WHILE,FR_TYPE(a0)
	bne .ww
	move.l FR_LINE(a0),D_CURLIN(a6)
	move.l FR_TEXT(a0),a5
	move.b FR_SLIF(a0),D_SLIF(a6)
	bra newstmt
.ww:
	ERROR E_WW

st_repeat:
	bsr pushframe
	move.w #F_REPEAT,FR_TYPE(a0)
	move.l D_CURLIN(a6),FR_LINE(a0)
	move.l a5,FR_TEXT(a0)
	move.b D_SLIF(a6),FR_SLIF(a0)
	rts

st_until:
	move.l D_CSP(a6),a0
	lea D_CSTTOP(a6),a1
	cmpa.l a1,a0
	bcc .ur
	cmp.w #F_REPEAT,FR_TYPE(a0)
	bne .ur
	bsr evaltruth
	move.l D_CSP(a6),a0
	tst.l d0
	bne .done
	move.l FR_LINE(a0),D_CURLIN(a6)
	move.l FR_TEXT(a0),a5
	move.b FR_SLIF(a0),D_SLIF(a6)
	bra newstmt
.done:
	lea FRAME(a0),a0
	move.l a0,D_CSP(a6)
	rts
.ur:
	ERROR E_UR

; ---------------------------------------------------------------- SWITCH

; SWITCH expr
; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
; DEFAULT                      (statements when no CASE matches)
; ENDSWITCH
st_switch:
	bsr eval
	lea D_VA(a6),a0
	lea D_SWVAL(a6),a1
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	clr.l D_SWDEFP(a6)
	move.l a5,a0
	move.l D_CURLIN(a6),a1
	moveq #0,d5			; nesting
	bsr skipstmt
.l:
	bsr nextstmt
	bmi .sw
	bsr peeka0
	cmp.b #TK_SWITCH,d0
	beq .nest
	cmp.b #TK_ENDSWITCH,d0
	beq .endsw
	tst.l d5
	bne .n
	cmp.b #TK_DEFAULT,d0
	beq .def
	cmp.b #TK_CASE,d0
	beq .case
.n:
	bsr skipstmt
	bra .l
.nest:
	addq.l #1,d5
	bra .n
.endsw:
	subq.l #1,d5
	bpl .n1
	; no CASE matched
	move.l D_SWDEFP(a6),d0
	beq .past
	move.l d0,a0
	move.l D_SWDEFL(a6),a1
	bra .go
.past:
	addq.l #1,a0
.go:
	move.l a0,a5
	move.l a1,D_CURLIN(a6)
	clr.b D_SLIF(a6)
	bra newstmt
.n1:
	addq.l #1,a0
	bra .n
.def:
	tst.l D_SWDEFP(a6)
	bne .n1
	lea 1(a0),a2
	move.l a2,D_SWDEFP(a6)
	move.l a1,D_SWDEFL(a6)
	bra .n1
.case:
	lea 1(a0),a5
	move.l a1,D_CURLIN(a6)		; for errors in the values
.cl:
	bsr eval
	lea D_SWVAL(a6),a0
	lea D_VB(a6),a1
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	moveq #OP_EQ,d0
	bsr binop
	tst.l D_VA+8(a6)
	bne .match
	bsr peek
	cmp.b #',',d0
	bne .cn
	addq.l #1,a5
	bra .cl
.cn:
	move.l a5,a0
	move.l D_CURLIN(a6),a1
	moveq #0,d5
	bra .n
.match:
	move.l a5,a0
	bsr skipstmt			; past the rest of the values
	move.l a0,a5
	clr.b D_SLIF(a6)
	bra newstmt
.sw:
	ERROR E_SW

; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
st_case:
	move.l a5,a0
	move.l D_CURLIN(a6),a1
	moveq #0,d5
	bsr skipstmt
.l:
	bsr nextstmt
	bmi .sw
	bsr peeka0
	cmp.b #TK_SWITCH,d0
	bne .e
	addq.l #1,d5
	bra .n
.e:
	cmp.b #TK_ENDSWITCH,d0
	bne .n
	subq.l #1,d5
	bpl .n
	addq.l #1,a0
	move.l a0,a5
	move.l a1,D_CURLIN(a6)
	clr.b D_SLIF(a6)
	bra after_stmt
.n:
	bsr skipstmt
	bra .l
.sw:
	ERROR E_SW

st_endsw:
	rts

; ---------------------------------------------------------------- FOR, NEXT

st_for:
	bsr getname
	cmp.b #'(',(a5)
	beq .sn
	cmp.w #K_STR,d7
	beq .tm
	bsr scalar			; -> A1
	move.l a1,D_FORVAR(a6)
	move.w d7,D_FORKIND(a6)
	EXPECT '='
	bsr evalnum
	move.l D_FORVAR(a6),a1
	move.w D_FORKIND(a6),d7
	bsr assign
	bsr peek
	cmp.b #TK_TO,d0
	bne .sn
	addq.l #1,a5
	bsr evalnum
	bsr forconv
	lea D_VA(a6),a0
	lea D_FORLIM(a6),a1
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	bsr peek
	cmp.b #TK_STEP,d0
	bne .one
	addq.l #1,a5
	bsr evalnum
	bra .st
.one:
	lea D_VA(a6),a0
	move.w #T_INT,(a0)
	clr.l 4(a0)
	move.l #1,8(a0)
.st:
	bsr forconv
	lea D_VA(a6),a0
	lea D_FORSTEP(a6),a1
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	move.l (a0)+,(a1)+
	; a FOR for the same variable that's still on the stack goes, with everything above it
	move.l D_CSP(a6),a0
	lea D_CSTTOP(a6),a1
	move.l D_FORVAR(a6),d1
.fl:
	cmpa.l a1,a0
	bcc .push
	cmp.w #F_CALL,FR_TYPE(a0)
	beq .push
	cmp.w #F_FOR,FR_TYPE(a0)
	bne .fn
	cmp.l FR_VAR(a0),d1
	bne .fn
	lea FRAME(a0),a0
	move.l a0,D_CSP(a6)
	bra .push
.fn:
	lea FRAME(a0),a0
	bra .fl
.push:
	bsr pushframe
	move.w #F_FOR,FR_TYPE(a0)
	move.w D_FORKIND(a6),FR_KIND(a0)
	move.l D_FORVAR(a6),FR_VAR(a0)
	move.l D_CURLIN(a6),FR_LINE(a0)
	move.l a5,FR_TEXT(a0)
	move.b D_SLIF(a6),FR_SLIF(a0)
	lea D_FORLIM(a6),a1
	lea FR_LIMIT(a0),a2
	moveq #7,d0
.c1:
	move.l (a1)+,(a2)+		; limit and step (they're next to each other)
	dbra d0,.c1
	rts
.sn:
	ERROR E_SN
.tm:
	ERROR E_TM

; the FOR limit or step in VA to the type of the loop variable
forconv:
	lea D_VA(a6),a0
	cmp.w #K_FLT,D_FORKIND(a6)
	beq toflt
	bra toint

st_next:
	moveq #0,d7			; variable address, 0 = any
	bsr peek
	bsr isalpha
	bcs .find
	bsr getname
	bsr findvar
	move.l a0,d0
	beq .nf
	bsr vardata
	move.l a1,d7
.find:
	move.l D_CSP(a6),a2
	lea D_CSTTOP(a6),a1
.l:
	cmpa.l a1,a2
	bcc .nf
	cmp.w #F_FOR,FR_TYPE(a2)
	bne .skip
	tst.l d7
	beq .found
	cmp.l FR_VAR(a2),d7
	beq .found
.skip:
	cmp.w #F_GOSUB,FR_TYPE(a2)
	beq .nf
	cmp.w #F_CALL,FR_TYPE(a2)
	beq .nf
	lea FRAME(a2),a2
	bra .l
.found:
	move.l a2,D_CSP(a6)
	move.l FR_VAR(a2),a1
	move.w FR_KIND(a2),d0
	cmp.w #K_FLT,d0
	beq .flt
	; integer: var += step, compare with the limit
	cmp.w #K_INT,d0
	bne .long
	move.l (a1),d1
	smi d0
	ext.w d0
	ext.l d0
	bra .ia
.long:
	move.l (a1),d0
	move.l 4(a1),d1
.ia:
	add.l FR_STEP+8(a2),d1
	move.l FR_STEP+4(a2),d2
	addx.l d2,d0
	cmp.w #K_INT,FR_KIND(a2)
	bne .sl
	move.l d1,(a1)
	move.l d1,d0			; compare the 32 bit value, sign extended
	smi d0
	ext.w d0
	ext.l d0
	bra .ic
.sl:
	move.l d0,(a1)
	move.l d1,4(a1)
.ic:
	move.l FR_LIMIT+4(a2),d2
	move.l FR_LIMIT+8(a2),d3
	bsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
	tst.l FR_STEP+4(a2)
	bra .test
.flt:
	move.l a1,a0
	lea FPACC,a3
	bsr fcopy
	lea FR_STEP+4(a2),a0
	lea FPARG,a3
	bsr fcopy
	move.b #X,FP_ADD
	bsr fcheck
	lea FPACC,a0
	move.l a1,a3
	bsr fcopy
	lea FR_LIMIT+4(a2),a0
	lea FPARG,a3
	bsr fcopy
	move.b #X,FP_CMP
	moveq #0,d4
	move.b FPCOND,d4
	tst.b FR_STEP+13(a2)		; the sign of the step
.test:
	bmi .neg
	and.b #3,d4			; step >= 0: go on while var <= limit
	bra .t
.neg:
	and.b #5,d4			; step < 0: go on while var >= limit
.t:
	beq .done
	move.l FR_LINE(a2),D_CURLIN(a6)
	move.l FR_TEXT(a2),a5
	move.b FR_SLIF(a2),D_SLIF(a6)
	bra newstmt
.done:
	lea FRAME(a2),a2
	move.l a2,D_CSP(a6)
	bsr peek
	cmp.b #',',d0
	bne .r
	addq.l #1,a5
	bra st_next
.r:
	rts
.nf:
	ERROR E_NF

; ---------------------------------------------------------------- LET, PRINT

st_let:
	bsr target			; -> A1, D7
	move.l a1,-(sp)
	move.w d7,-(sp)
	EXPECT '='
	bsr eval
	move.w (sp)+,d7
	move.l (sp)+,a1
	bra assign

; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
st_print:
	bsr pfile
	bsr peek
	cmp.b #TK_USING,d0
	bne .nu
	bsr st_using
	bra .done
.nu:
	moveq #0,d7			; 1: the last item was ; or , (no new line)
.l:
	bsr peek
	beq .end
	cmp.b #':',d0
	beq .end
	cmp.b #TK_ELSE,d0
	beq .end
	moveq #1,d7
	cmp.b #';',d0
	bne .c
	addq.l #1,a5
	bra .l
.c:
	cmp.b #',',d0
	bne .t
	addq.l #1,a5
	tst.b D_FOUT(a6)
	bne .fz
.z:
	bsr space			; to the next 14 column zone
	moveq #0,d0
	move.b IO_CON_CURSORH,d0
	divu #14,d0
	swap d0
	tst.w d0
	bne .z
	bra .l
.fz:
	bsr outcol			; a file: 14 - column MOD 14 spaces
	divu #14,d0
	swap d0
	moveq #14,d1
	sub.w d0,d1
.fzl:
	bsr space
	subq.w #1,d1
	bne .fzl
	bra .l
.t:
	cmp.b #TK_TAB,d0
	bne .s
	addq.l #1,a5
	bsr parenbytep			; TAB(0) is the first column
.tl:
	bsr outcol
	cmp.b d0,d1
	bls .l
	bsr space
	bra .tl
.s:
	cmp.b #TK_SPC,d0
	bne .e
	addq.l #1,a5
	bsr parenbytep
.sl:
	tst.b d1
	beq .l
	bsr space
	subq.b #1,d1
	bra .sl
.e:
	bsr evalp
	bsr printva
	moveq #0,d7
	bra .l
.end:
	tst.l d7
	bne .done
	bsr crlf
.done:
	clr.b D_FOUT(a6)		; output back on the screen
	rts

; ( byte expression ) -> D1
parenbyte:
	EXPECT '('
	bsr evalbyte
	EXPECT ')'
	rts

; parenbyte while printing to a file: as evalp
parenbytep:
	move.b D_FOUT(a6),-(sp)
	clr.b D_FOUT(a6)
	bsr parenbyte
	move.b (sp)+,D_FOUT(a6)
	rts

; eval while printing (PRINT, WRITE): the expression could call a function that prints
; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
evalp:
	move.b D_FOUT(a6),-(sp)
	clr.b D_FOUT(a6)
	bsr eval
	move.b (sp)+,D_FOUT(a6)
	rts

; print VA: strings as they are, numbers with a space (or -) in front and a space after
printva:
	cmp.w #T_STR,D_VA(a6)
	bne .n
	move.l D_VA+4(a6),a0
	move.l D_VA+8(a6),d1
	bra putn
.n:
	bsr numtext			; -> A0
	cmp.b #'-',(a0)
	beq .p
	bsr space
.p:
	bsr puts
	bra space

; ---------------------------------------------------------------- INPUT, LINE INPUT

st_input:
	bsr peek
	cmp.b #'#',d0
	beq st_finput
	move.l a5,D_INSAVE(a6)
.again:
	bsr peek
	cmp.b #'"',d0
	bne .q
	bsr eval			; the prompt
	bsr printva
	bsr peek
	cmp.b #',',d0
	beq .np
	EXPECT ';'
	bra .q
.np:
	addq.l #1,a5
	bra .read
.q:
	PRINTS "? "
.read:
	move.l a5,-(sp)
	bsr inputline
	bmi .brk
	move.l (sp)+,a5
	move.l a0,a3			; the typed line
.var:
	move.l a3,-(sp)
	bsr target			; -> A1, D7
	move.l (sp)+,a3
	movem.l a1/a3,-(sp)
	move.w d7,-(sp)
	move.l a3,a0
	bsr field			; -> A0 = text, D1 = length, A3 after the field
	move.w (sp)+,d7
	move.l (sp)+,a1
	addq.l #4,sp
	cmp.w #K_STR,d7
	bne .num
	move.l a0,D_VA+4(a6)
	move.l d1,D_VA+8(a6)
	move.w #T_STR,D_VA(a6)
	bra .set
.num:
	move.l d1,d0
	movem.l a1/a3,-(sp)
	move.w d7,-(sp)
	bsr strnum
	move.w (sp)+,d7
	movem.l (sp)+,a1/a3
	tst.l d0
	bne .redo
.set:
	move.l a3,-(sp)
	bsr assign
	move.l (sp)+,a3
	bsr peek
	cmp.b #',',d0
	bne .done
	addq.l #1,a5
	move.l a3,a0
	bsr peeka0
	tst.b d0
	beq .redo			; not enough typed
	bra .var
.done:
	move.l a3,a0
	bsr peeka0
	tst.b d0
	beq .r
	PRINTS <"?Extra ignored",13>
.r:
	rts
.redo:
	PRINTS <"?Redo from start",13>
	move.l D_INSAVE(a6),a5
	bra .again
.brk:
	move.l D_STMT(a6),a5
	bra do_break

; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
field:
	bsr peeka0
	cmp.b #'"',d0
	bne .u
	addq.l #1,a0
	move.l a0,a2
.q:
	move.b (a0),d0
	beq .qe
	addq.l #1,a0
	cmp.b #'"',d0
	bne .q
	move.l a0,d1
	subq.l #1,d1
	bra .ql
.qe:
	move.l a0,d1
.ql:
	sub.l a2,d1
	bsr peeka0
	bra .comma
.u:
	move.l a0,a2
.ul:
	move.b (a0),d0
	beq .ue
	cmp.b #',',d0
	beq .ue
	addq.l #1,a0
	bra .ul
.ue:
	move.l a0,a1			; trim spaces off the end
.ut:
	cmpa.l a2,a1
	bls .uz
	cmp.b #' ',-1(a1)
	bne .uz
	subq.l #1,a1
	bra .ut
.uz:
	move.l a1,d1
	sub.l a2,d1
.comma:
	cmp.b #',',(a0)
	bne .r
	addq.l #1,a0
.r:
	move.l a0,a3
	move.l a2,a0
	rts

; LINE INPUT ["prompt";] string variable: the whole line
st_line:
	bsr peek
	cmp.b #TK_INPUT,d0
	bne st_gline
	addq.l #1,a5
	bsr peek
	cmp.b #'#',d0
	beq st_flinput
	cmp.b #'"',d0
	bne .v
	bsr eval
	bsr printva
	bsr peek
	cmp.b #',',d0
	beq .c
	EXPECT ';'
	bra .v
.c:
	addq.l #1,a5
.v:
	bsr target
	cmp.w #K_STR,d7
	bne .tm
	movem.l a1,-(sp)
	move.l a5,-(sp)
	bsr inputline
	bmi .brk
	move.l (sp)+,a5
	movem.l (sp)+,a1
	move.l a0,D_VA+4(a6)
	move.w #T_STR,D_VA(a6)
	moveq #-1,d1
.len:
	addq.l #1,d1
	tst.b (a0)+
	bne .len
	move.l d1,D_VA+8(a6)
	moveq #K_STR,d7
	bra assign
.brk:
	move.l D_STMT(a6),a5
	bra do_break
.sn:
	ERROR E_SN
.tm:
	ERROR E_TM

; ---------------------------------------------------------------- READ, DATA, RESTORE

st_read:
.l:
	bsr target			; -> A1, D7
	movem.l a1,-(sp)
	move.w d7,-(sp)
	bsr dataitem			; -> A0, D1
	move.w (sp)+,d7
	movem.l (sp)+,a1
	cmp.w #K_STR,d7
	bne .num
	move.l a0,D_VA+4(a6)
	move.l d1,D_VA+8(a6)
	move.w #T_STR,D_VA(a6)
	bra .set
.num:
	move.l d1,d0
	movem.l a1,-(sp)
	move.w d7,-(sp)
	bsr strnum
	move.w (sp)+,d7
	movem.l (sp)+,a1
	tst.l d0
	bne .sn
.set:
	bsr assign
	bsr peek
	cmp.b #',',d0
	bne .r
	addq.l #1,a5
	bra .l
.r:
	rts
.sn:
	move.l D_DATLIN(a6),D_CURLIN(a6)	; the error is in the DATA line
	ERROR E_SN

; the next DATA item -> A0 = text, D1 = length
dataitem:
	move.l D_DATPTR(a6),a0
	move.l D_DATLIN(a6),a1
	move.b D_DATIN(a6),d0
	beq .search
	cmp.b #1,d0
	beq .item
	bsr peeka0			; after an item: a comma, or the end of the statement
	cmp.b #',',d0
	bne .search
	addq.l #1,a0
	bra .item
.search:
	tst.w (a1)			; no program at all
	beq .od
.sl:
	bsr peeka0
	beq .next
	cmp.b #':',d0
	beq .next
	cmp.b #TK_DATA,d0
	beq .found
	bsr skipstmt
.next:
	bsr nextstmt
	bmi .od
	bra .sl
.found:
	addq.l #1,a0
.item:
	bsr peeka0
	cmp.b #'"',d0
	bne .u
	addq.l #1,a0
	move.l a0,a2
.q:
	move.b (a0),d0
	beq .qe
	addq.l #1,a0
	cmp.b #'"',d0
	bne .q
	move.l a0,d1
	subq.l #1,d1
	bra .ql
.qe:
	move.l a0,d1
.ql:
	sub.l a2,d1
	bra .save
.u:
	move.l a0,a2
.ul:
	move.b (a0),d0
	beq .ue
	cmp.b #',',d0
	beq .ue
	cmp.b #':',d0
	beq .ue
	addq.l #1,a0
	bra .ul
.ue:
	move.l a0,a3
.ut:
	cmpa.l a2,a3
	bls .uz
	cmp.b #' ',-1(a3)
	bne .uz
	subq.l #1,a3
	bra .ut
.uz:
	move.l a3,d1
	sub.l a2,d1
.save:
	move.l a0,D_DATPTR(a6)
	move.l a1,D_DATLIN(a6)
	move.b #2,D_DATIN(a6)
	move.l a2,a0
	rts
.od:
	ERROR E_OD

; RESTORE [line]
st_restore:
	bsr peek
	bsr isjump
	bcs .top
	bsr jumpline
	bsr findline
	tst.l d1
	beq .us
	bra restore_at
.top:
	lea D_SIZE(a6),a0
	bra restore_at
.us:
	ERROR E_US

; ---------------------------------------------------------------- DIM

st_dim:
	bsr getname
	cmp.b #'(',(a5)
	bne .sn
	lea -SUBBLK(sp),sp
	bsr subscripts			; -> D6 = number of dimensions, the largest indexes at (sp)
	move.l sp,a0
	move.w d6,d0
	subq.w #1,d0
.c:
	addq.l #1,(a0)+			; counts are one more than the largest index
	dbra d0,.c
	or.b #$80,d7
	bsr findvar
	move.l a0,d0
	bne .dd
	move.l sp,a2
	bsr makearray
	lea SUBBLK(sp),sp
	bsr peek
	cmp.b #',',d0
	bne .r
	addq.l #1,a5
	bra st_dim
.r:
	rts
.sn:
	ERROR E_SN
.dd:
	ERROR E_DD

; ---------------------------------------------------------------- LOMEM, HIMEM

; LOMEM address: use the BASIC buffer there, or start a new empty one there
st_lomem:
	bsr evaladdr
	move.l d1,d0
	btst #0,d0
	bne .fc
	cmp.l #DEF_LOMEM,d0
	bcs .fc
	bsr closeall			; (the files belong to this block)
	move.l a6,-(sp)
	move.l d0,a6
	bsr checkblock
	beq .use
	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
	; current one is below the new buffer)
	move.l (sp),a0
	move.l D_HIMEM(a0),d0
	cmp.l #BASTOP,d0
	bcs .hb
	move.l #DEF_HIMEM,d0
.hb:
	move.l a6,d1
	add.l #D_SIZE+1024,d1
	cmp.l d1,d0
	bcc .hm
	move.l #DEF_HIMEM,d0
	cmp.l d1,d0
	bcs .fc1
.hm:
	move.l d0,d1			; not over the sprite area or shapes in use (an
	move.l a6,d0			; error goes back to the old block)
	move.l (sp),a6
	jsr spblock
	move.l d0,a6
	move.l d1,d0
	bsr setup
	bsr do_new
	addq.l #4,sp
	jmp ready
.use:
	addq.l #4,sp
	move.l a6,BPTR
	bsr nofiles			; (closed with the old block: none of its files are open)
	clr.b D_LBLOK(a6)
	bsr checkprog
	beq .ok
	bsr clear_all
.ok:
	clr.l D_CONTPTR(a6)
	lea D_CSTTOP(a6),a0
	move.l a0,D_CSP(a6)
	jmp ready
.fc1:
	move.l (sp)+,a6
.fc:
	ERROR E_FC

; HIMEM address: the last byte the variables can use. Clears the variables
st_himem:
	bsr evaladdr
	move.l d1,d0
	cmp.l #BASTOP,d0		; (below the file buffers)
	bcc .fc
	move.l D_PRGEND(a6),d2
	add.l #1024,d2
	cmp.l d2,d0
	bcs .fc
	move.l d0,d1			; not over the sprite area or shapes in use
	move.l a6,d0
	jsr spblock
	move.l d1,d0
	move.l d0,D_HIMEM(a6)
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,D_MEMTOP(a6)
	bra clear_all
.fc:
	ERROR E_FC

; ---------------------------------------------------------------- variables

; parse a name at A5 into D_NAME/D_NAMELEN. D7 = its kind from the suffix
getname:
	bsr peek
	bsr isalpha
	bcs .sn
	lea D_NAME(a6),a0
	moveq #0,d1
.l:
	move.b (a5),d0
	bsr isalpha
	bcc .c
	bsr isdigit
	bcs .sfx
.c:
	cmp.b #'a',d0			; (crunch made it upper case already, apart from DATA/INPUT text)
	bcs .u
	sub.b #$20,d0
.u:
	addq.l #1,a5
	cmp.w #32,d1
	bcc .sn
	move.b d0,(a0)+
	addq.w #1,d1
	bra .l
.sfx:
	move.w d1,D_NAMELEN(a6)
	moveq #K_FLT,d7
	cmp.b #'$',d0
	bne .i
	moveq #K_STR,d7
	bra .t
.i:
	cmp.b #'%',d0
	bne .lg
	moveq #K_INT,d7
	bra .t
.lg:
	cmp.b #'&',d0
	bne .r
	cmp.b #'H',1(a5)		; &H after a name starts a number, not a suffix
	beq .r
	moveq #K_LONG,d7
.t:
	addq.l #1,a5
.r:
	rts
.sn:
	ERROR E_SN

; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0. keeps D7
findvar:
	move.l D_FNFRAME(a6),d0
	beq .vars
	cmp.b #$40,d7
	bcc .vars
	move.l d0,a2
	move.w D_NAMELEN(a6),d2
.fr:
	move.w FN_CNT(a2),d1
	lea FN_ENT(a2),a0
	bra .fe
.fl:
	cmp.b 4(a0),d7
	bne .fn
	cmp.b 5(a0),d2
	bne .fn
	lea 6(a0),a1
	lea D_NAME(a6),a3
	move.w d2,d0
	subq.w #1,d0
.fc:
	cmpm.b (a1)+,(a3)+
	bne .fn
	dbra d0,.fc
	rts				; a parameter: A0 is laid out like a variable
.fn:
	lea FN_ESIZE(a0),a0
.fe:
	dbra d1,.fl
	move.l FN_PREV(a2),d0		; the next call out
	move.l d0,a2
	bne .fr
.vars:
	move.l D_VARBOT(a6),a0
	move.l D_MEMTOP(a6),a2
	move.w D_NAMELEN(a6),d2
.l:
	cmpa.l a2,a0
	bcc .nf
	cmp.b 4(a0),d7
	bne .nx
	cmp.b 5(a0),d2
	bne .nx
	lea 6(a0),a1
	lea D_NAME(a6),a3
	move.w d2,d1
	subq.w #1,d1
.c:
	cmpm.b (a1)+,(a3)+
	bne .nx
	dbra d1,.c
	rts
.nx:
	adda.l (a0),a0
	bra .l
.nf:
	suba.l a0,a0
	rts

; A0 = a variable entry -> A1 = its data
vardata:
	moveq #0,d0
	move.b 5(a0),d0
	addq.w #1,d0
	and.b #$fe,d0
	lea 6(a0,d0.w),a1
	rts

; sizes of the kinds
ksize:
	dc.b 0,4,8,10,8
	even

; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
scalar:
	bsr findvar
	move.l a0,d0
	beq .new
	bra vardata
.new:
	moveq #0,d6
	lea ksize(pc),a0
	move.b (a0,d7.w),d6
	bra newvar

; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
; (zeroed). Only done when no temporary strings are in use. keeps D7
newvar:
	move.w D_NAMELEN(a6),d0
	addq.w #1,d0
	and.w #$fffe,d0
	ext.l d0
	addq.l #6,d0
	add.l d6,d0			; entry size
	bsr .room
	bcc .ok
	tst.l D_GARBAGE(a6)
	beq .om
	movem.l d0/d6-d7,-(sp)
	bsr gc
	movem.l (sp)+,d0/d6-d7
	bsr .room
	bcs .om
.ok:
	; the new entry goes below any temporary strings still in use (an FN body making a
	; variable while the caller is half way through an expression); its size then covers
	; them too, so the table can still be walked
	move.l D_TMPPTR(a6),a0
	suba.l d0,a0
	move.l D_VARBOT(a6),d1
	sub.l a0,d1
	move.l a0,D_VARBOT(a6)
	move.l a0,D_TMPPTR(a6)
	move.l d1,(a0)
	move.b d7,4(a0)
	move.w D_NAMELEN(a6),d0
	move.b d0,5(a0)
	lea 6(a0),a1
	lea D_NAME(a6),a2
	subq.w #1,d0
.n:
	move.b (a2)+,(a1)+
	dbra d0,.n
	bsr vardata
	move.l a1,a2
	move.l d6,d0
	beq .r
	lsr.l #1,d0
	subq.l #1,d0
.z:
	clr.w (a2)+
	subq.l #1,d0
	bpl .z
.r:
	rts
.om:
	ERROR E_OM
.room:					; carry set if D0 bytes don't fit below the variables
	move.l D_TMPPTR(a6),d1
	sub.l D_STRTOP(a6),d1
	sub.l #256,d1
	bcs .rr
	cmp.l d0,d1
.rr:
	rts

; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
target:
	bsr getname
	cmp.b #'(',(a5)
	bne scalar
	moveq #1,d5			; make the array if it isn't there
	bra arrayref

; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
; SUBBLK bytes on the stack: the values go there (up to 8). D6 = how many. Keeps the name
; and D7 (expressions in the subscripts can use other variables)
SUBBLK		equ	72
subscripts:
	move.w D_NAMELEN(a6),4+32(sp)
	move.w d7,4+34(sp)
	lea D_NAME(a6),a0
	lea 4+36(sp),a1
	moveq #7,d0
.sv:
	move.l (a0)+,(a1)+
	dbra d0,.sv
	clr.w 4+68(sp)
	addq.l #1,a5			; the (
.l:
	bsr eval
	lea D_VA(a6),a0
	bsr toint
	tst.l d0
	bne .bs
	cmp.l #$1000000,d1
	bcc .bs
	move.w 4+68(sp),d0
	cmp.w #8,d0
	bcc .bs
	add.w d0,d0
	add.w d0,d0
	move.l d1,4(sp,d0.w)
	addq.w #1,4+68(sp)
	bsr peek
	addq.l #1,a5
	cmp.b #',',d0
	beq .l
	cmp.b #')',d0
	bne .sn
	move.w 4+32(sp),D_NAMELEN(a6)
	move.w 4+34(sp),d7
	lea 4+36(sp),a0
	lea D_NAME(a6),a1
	moveq #7,d0
.rs:
	move.l (a0)+,(a1)+
	dbra d0,.rs
	move.w 4+68(sp),d6
	ext.l d6
	rts
.bs:
	ERROR E_BS
.sn:
	ERROR E_SN

; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
; DIM (D5 isn't used any more)
; -> A1 element, D7 kind
arrayref:
	move.w d5,-(sp)
	lea -SUBBLK(sp),sp
	bsr subscripts
	move.w SUBBLK(sp),d5
	or.b #$80,d7
	bsr findvar
	move.l a0,d0
	bne .have
	ERROR E_AN			; no DIM for it
.have:
	bsr vardata			; A1 = ndims.w, counts
	cmp.w (a1)+,d6
	bne .bs
	; offset = ((i0 * c1 + i1) * c2 + i2) ...
	moveq #0,d0
	move.l sp,a2			; indexes
	move.w d6,d3
	subq.w #1,d3
.o:
	move.l (a1)+,d1			; count
	move.l (a2)+,d2			; index
	cmp.l d1,d2
	bcc .bs
	bsr mul32lo			; D0 = D0 * D1
	add.l d2,d0
	dbra d3,.o
	moveq #0,d1
	and.w #$7f,d7
	lea ksize(pc),a0
	move.b (a0,d7.w),d1
	bsr mul32lo
	add.l d0,a1
.r:
	and.w #$7f,d7
	lea SUBBLK+2(sp),sp
	rts
.bs:
	ERROR E_BS

; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
makearray:
	or.b #$80,d7
	moveq #1,d4			; elements
	move.l a2,a3
	move.w d6,d3
	subq.w #1,d3
.t:
	move.l d4,d0
	move.l (a3)+,d1
	beq .fc
	bsr umul32
	tst.l d0
	bne .fc
	cmp.l #$1000000,d1
	bcc .fc
	move.l d1,d4
	dbra d3,.t
	moveq #0,d1
	move.b d7,d1
	and.b #$7f,d1
	lea ksize(pc),a0
	move.b (a0,d1.w),d1
	move.l d4,d0
	bsr mul32lo			; bytes of elements
	movem.l d6/a2,-(sp)
	move.l d6,d1
	add.l d1,d1
	add.l d1,d1
	addq.l #2,d1
	add.l d1,d0
	move.l d0,d6			; data size
	bsr newvar
	movem.l (sp)+,d6/a2
	move.w d6,(a1)+
	subq.w #1,d6
.c:
	move.l (a2)+,(a1)+
	dbra d6,.c
	rts
.fc:
	ERROR E_FC

; store VA in the variable at A1 of kind D7
assign:
	cmp.w #K_STR,d7
	beq .str
	cmp.w #T_STR,D_VA(a6)
	beq .tm
	lea D_VA(a6),a0
	cmp.w #K_FLT,d7
	beq .flt
	movem.l a1/d7,-(sp)
	bsr toint
	movem.l (sp)+,a1/d7
	cmp.w #K_INT,d7
	beq .i32
	move.l d0,(a1)+
.i32:
	move.l d1,(a1)
	rts
.flt:
	move.l a1,-(sp)
	bsr toflt
	move.l (sp)+,a3
	lea D_VA+4(a6),a0
	bra fcopy
.str:
	cmp.w #T_STR,D_VA(a6)
	bne .tm
	bra strassign
.tm:
	ERROR E_TM

; load the variable at A1 of kind D7 into VA
loadvar:
	lea D_VA(a6),a0
	cmp.w #K_STR,d7
	beq .str
	cmp.w #K_FLT,d7
	beq .flt
	move.w #T_INT,(a0)
	cmp.w #K_INT,d7
	beq .i32
	move.l (a1)+,4(a0)
	move.l (a1),8(a0)
	rts
.i32:
	move.l (a1),d1
	move.l d1,8(a0)
	smi d0
	ext.w d0
	ext.l d0
	move.l d0,4(a0)
	rts
.flt:
	move.w #T_FLT,(a0)
	move.l (a1)+,4(a0)
	move.l (a1)+,8(a0)
	move.w (a1),12(a0)
	rts
.str:
	move.w #T_STR,(a0)
	move.l (a1)+,4(a0)
	move.l (a1),8(a0)
	rts

; ---------------------------------------------------------------- expressions

; evaluate the expression at A5 into VA
eval:
	cmpa.l #STKLIMIT,sp
	bcs .st
	bra ex_xor
.st:
	ERROR E_ST

; push VA on the stack (keeps D0 and D7), pop into VB
	macro PUSHVA
	movem.l D_VA(a6),d1-d4
	movem.l d1-d4,-(sp)
	endm
	macro POPVB
	movem.l (sp)+,d1-d4
	movem.l d1-d4,D_VB(a6)
	endm

ex_xor:
	bsr ex_or
.l:
	bsr peek
	cmp.b #TK_XOR,d0
	bne .r
	addq.l #1,a5
	PUSHVA
	bsr ex_or
	POPVB
	moveq #OP_XOR,d0
	bsr binop
	bra .l
.r:
	rts

ex_or:
	bsr ex_and
.l:
	bsr peek
	cmp.b #TK_OR,d0
	bne .r
	addq.l #1,a5
	PUSHVA
	bsr ex_and
	POPVB
	moveq #OP_OR,d0
	bsr binop
	bra .l
.r:
	rts

ex_and:
	bsr ex_not
.l:
	bsr peek
	cmp.b #TK_AND,d0
	bne .r
	addq.l #1,a5
	PUSHVA
	bsr ex_not
	POPVB
	moveq #OP_AND,d0
	bsr binop
	bra .l
.r:
	rts

ex_not:
	bsr peek
	cmp.b #TK_NOT,d0
	bne ex_rel
	addq.l #1,a5
	bsr ex_not
	lea D_VA(a6),a0
	bsr toint
	not.l d0
	not.l d1
	movem.l d0-d1,D_VA+4(a6)
	rts

ex_rel:
	bsr ex_add
.l:
	bsr peek
	moveq #0,d7			; mask
.o:
	cmp.b #'=',d0
	bne .lt
	or.b #1,d7
	bra .n
.lt:
	cmp.b #'<',d0
	bne .gt
	or.b #2,d7
	bra .n
.gt:
	cmp.b #'>',d0
	bne .e
	or.b #4,d7
.n:
	addq.l #1,a5
	move.b (a5),d0
	bra .o
.e:
	tst.b d7
	beq .r
	cmp.b #7,d7			; <=> isn't an operator
	beq .sn
	move.w d7,-(sp)
	PUSHVA
	bsr ex_add
	POPVB
	move.w (sp)+,d0
	add.w #OP_REL,d0
	bsr binop
	bra .l
.r:
	rts
.sn:
	ERROR E_SN

ex_add:
	bsr ex_mod
.l:
	bsr peek
	moveq #OP_ADD,d7
	cmp.b #'+',d0
	beq .o
	moveq #OP_SUB,d7
	cmp.b #'-',d0
	bne .r
.o:
	addq.l #1,a5
	move.w d7,-(sp)
	PUSHVA
	bsr ex_mod
	POPVB
	move.w (sp)+,d0
	bsr binop
	bra .l
.r:
	rts

ex_mod:
	bsr ex_idiv
.l:
	bsr peek
	cmp.b #TK_MOD,d0
	bne .r
	addq.l #1,a5
	PUSHVA
	bsr ex_idiv
	POPVB
	moveq #OP_MOD,d0
	bsr binop
	bra .l
.r:
	rts

ex_idiv:
	bsr ex_mul
.l:
	bsr peek
	cmp.b #'\',d0
	bne .r
	addq.l #1,a5
	PUSHVA
	bsr ex_mul
	POPVB
	moveq #OP_IDIV,d0
	bsr binop
	bra .l
.r:
	rts

ex_mul:
	bsr ex_neg
.l:
	bsr peek
	moveq #OP_MUL,d7
	cmp.b #'*',d0
	beq .o
	moveq #OP_DIV,d7
	cmp.b #'/',d0
	bne .r
.o:
	addq.l #1,a5
	move.w d7,-(sp)
	PUSHVA
	bsr ex_neg
	POPVB
	move.w (sp)+,d0
	bsr binop
	bra .l
.r:
	rts

; unary minus binds less tightly than ^ (-2^2 is -4)
ex_neg:
	bsr peek
	cmp.b #'-',d0
	beq .neg
	cmp.b #'+',d0
	bne ex_pow
	addq.l #1,a5
	bra ex_neg
.neg:
	addq.l #1,a5
	bsr ex_neg
	bra negva

ex_pow:
	bsr primary
.l:
	bsr peek
	cmp.b #'^',d0
	bne .r
	addq.l #1,a5
	PUSHVA
	bsr powarg
	POPVB
	moveq #OP_POW,d0
	bsr binop
	bra .l
.r:
	rts
powarg:					; the right side of ^ can have a sign (2^-1)
	bsr peek
	cmp.b #'-',d0
	beq .neg
	cmp.b #'+',d0
	bne primary
	addq.l #1,a5
	bra powarg
.neg:
	addq.l #1,a5
	bsr powarg
	bra negva

; VA = -VA
negva:
	move.w D_VA(a6),d0
	cmp.w #T_INT,d0
	bne .f
	movem.l D_VA+4(a6),d0-d1
	neg.l d1
	negx.l d0
	movem.l d0-d1,D_VA+4(a6)
	rts
.f:
	cmp.w #T_FLT,d0
	bne .tm
	eor.b #$80,D_VA+13(a6)		; the sign is the top bit of the last byte
	rts
.tm:
	ERROR E_TM

primary:
	cmpa.l #STKLIMIT,sp
	bcs .st
	bsr peek
	bsr isdigit
	bcc .num
	cmp.b #'.',d0
	beq .num
	cmp.b #'&',d0
	beq .num
	cmp.b #'"',d0
	beq .str
	cmp.b #'(',d0
	beq .par
	bsr isalpha
	bcc .var
	cmp.b #TK_FIRSTFN,d0
	bcs .kw
	cmp.b #TK_LASTFN,d0
	bhi .ext
	addq.l #1,a5
	sub.b #TK_FIRSTFN,d0
	and.w #$ff,d0
	add.w d0,d0
	add.w d0,d0
	lea fntab(pc),a0
	move.l (a0,d0.w),a0
	jmp (a0)
.kw:
	addq.l #1,a5
	cmp.b #TK_CALL,d0
	beq fn_call
	cmp.b #TK_LOMEM,d0
	beq fn_lomem
	cmp.b #TK_HIMEM,d0
	beq fn_himem
	cmp.b #TK_FN,d0
	beq fn_user
.sn:
	ERROR E_SN
.st:
	ERROR E_ST
.num:
	move.l a5,a0
	bsr parsenum
	bmi .sn
	move.l a0,a5
	rts
.str:
	addq.l #1,a5
	move.l a5,a0
.sl:
	move.b (a5),d0
	beq .se
	addq.l #1,a5
	cmp.b #'"',d0
	bne .sl
	move.l a5,d1
	subq.l #1,d1
	bra .sz
.se:
	move.l a5,d1
.sz:
	sub.l a0,d1
	move.w #T_STR,D_VA(a6)
	move.l a0,D_VA+4(a6)
	move.l d1,D_VA+8(a6)
	rts
.par:
	addq.l #1,a5
	bsr eval
	EXPECT ')'
	rts
.var:
	bsr getname
	cmp.b #'(',(a5)
	bne .scalar
	moveq #0,d5
	bsr arrayref
	bra loadvar
.scalar:
	bsr findvar
	move.l a0,d0
	beq .zero
	bsr vardata
	bra loadvar
.zero:
	lea D_VZERO(a6),a1		; a variable that doesn't exist yet reads as 0 or ""
	bra loadvar

; a two byte token in an expression
.ext:
	cmp.b #TK_EXT,d0
	bne .sn
	addq.l #1,a5
	moveq #0,d0
	move.b (a5)+,d0
	cmp.b #TX_TEXTWIDTH,d0
	beq fn_textwidth
	cmp.b #TX_ASSETMEM,d0
	bne .x0
	jmp fn_assetmem
.x0:
	cmp.b #TX_VIEWPAGE,d0
	bne .x2
	jmp fn_viewpage
.x2:
	cmp.b #TX_DRAWPAGE,d0
	bne .x4
	jmp fn_drawpage
.x4:
	cmp.b #TX_MOUSEX,d0
	bcs .x3
	cmp.b #TX_SCRH,d0
	bhi .sn
	sub.b #TX_MOUSEX,d0
	add.w d0,d0
	add.w d0,d0
	lea mfntab,a0
	move.l (a0,d0.w),a0
	jmp (a0)
.x3:
	cmp.b #TX_SHAPESIZE,d0
	bcs .x1
	cmp.b #TX_SNDLAST,d0
	bhi .sn
	sub.b #TX_SHAPESIZE,d0
	add.w d0,d0
	add.w d0,d0
	lea sprftab,a0
	move.l (a0,d0.w),a0
	jmp (a0)
.x1:
	cmp.b #TX_FIRSTFN,d0
	bcs .sn
	cmp.b #TX_LASTFN,d0
	bhi .sn
	sub.b #TX_FIRSTFN,d0
	add.w d0,d0
	add.w d0,d0
	lea fntab2(pc),a0
	move.l (a0,d0.w),a0
	jmp (a0)

fntab2:
	dc.l fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
	dc.l fn_tms,fn_tepoch

fntab:
	dc.l fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
	dc.l fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
	dc.l fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
	dc.l fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
	dc.l fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
	dc.l fn_eof,fn_lof

; ---------------------------------------------------------------- operators

; VA = VB op VA, D0 = the operator
binop:
	move.w d0,d7
	move.w D_VB(a6),d1
	move.w D_VA(a6),d2
	cmp.w #T_STR,d1
	beq .str
	cmp.w #T_STR,d2
	beq .tm
	cmp.w #OP_DIV,d7
	beq .float
	cmp.w #OP_POW,d7
	beq .float
	cmp.w #OP_IDIV,d7
	beq .int
	cmp.w #OP_MOD,d7
	beq .int
	cmp.w #OP_AND,d7
	bcc .int0			; AND OR XOR (and the comparisons, checked next)
	bra .mixed
.int0:
	cmp.w #OP_REL,d7
	bcs .int
.mixed:
	cmp.w #T_INT,d1			; + - * and comparisons: integers if both are
	bne .float
	cmp.w #T_INT,d2
	bne .float
.int:
	lea D_VB(a6),a0
	bsr toint
	movem.l d0-d1,-(sp)
	lea D_VA(a6),a0
	bsr toint
	move.l d0,d2
	move.l d1,d3
	movem.l (sp)+,d0-d1
	; D0:D1 = left, D2:D3 = right
	cmp.w #OP_REL,d7
	bcc .icmp
	move.w d7,d4
	add.w d4,d4
	move.w .it-2(pc,d4.w),d4
	jsr .it(pc,d4.w)
.iset:
	move.w #T_INT,D_VA(a6)
	movem.l d0-d1,D_VA+4(a6)
	rts
.it:
	dc.w .iadd-.it,.isub-.it,.imul-.it,0,.idiv-.it,.imod-.it,0,.iand-.it,.ior-.it,.ixor-.it
.iadd:
	add.l d3,d1
	addx.l d2,d0
	rts
.isub:
	sub.l d3,d1
	subx.l d2,d0
	rts
.imul:
	bra mul64
.idiv:
	bra divs64
.imod:
	bsr divs64
	move.l d2,d0
	move.l d3,d1
	rts
.iand:
	and.l d2,d0
	and.l d3,d1
	rts
.ior:
	or.l d2,d0
	or.l d3,d1
	rts
.ixor:
	eor.l d2,d0
	eor.l d3,d1
	rts
.icmp:
	bsr cmp64
	bra .relres
.float:
	lea D_VB(a6),a0
	bsr toflt
	lea D_VA(a6),a0
	bsr toflt
	lea D_VB+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	lea D_VA+4(a6),a0
	lea FPARG,a3
	bsr fcopy
	cmp.w #OP_REL,d7
	bcc .fcmp
	move.w d7,d4
	lsl.w #2,d4
	lea .ft-4(pc),a0
	move.l (a0,d4.w),a0
	move.b #X,(a0)
	cmp.w #OP_DIV,d7
	bne .fk
	tst.b FPCOND
	bmi .dz
.fk:
	bsr fcheck
	lea FPACC,a0
	lea D_VA+4(a6),a3
	bsr fcopy
	move.w #T_FLT,D_VA(a6)
	rts
.ft:
	dc.l FP_ADD,FP_SUB,FP_MUL,FP_DIV,0,0,FP_POW
.fcmp:
	move.b #X,FP_CMP
	moveq #0,d4
	move.b FPCOND,d4
.relres:
	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants D7-OP_REL
	sub.w #OP_REL,d7
	and.b d7,d4
	sne d0
	ext.w d0
	ext.l d0
	move.l d0,d1
	bra .iset
.str:
	cmp.w #T_STR,d2
	bne .tm
	cmp.w #OP_ADD,d7
	beq concat
	cmp.w #OP_REL,d7
	bcs .tm
	bsr strcmp
	bra .relres
.dz:
	ERROR E_DZ
.tm:
	ERROR E_TM

; ---------------------------------------------------------------- graphics

VIDSTART	equ	$e00000

; arguments for a statement, with or without parentheses: D0 = fewest, D1 = most.
; -> D_GARG (each a 32 bit integer), D_GCNT
gargs:
	movem.w d0-d1,-(sp)
	clr.w D_GCNT(a6)
	moveq #0,d0
	move.w d0,-(sp)			; parentheses?
	bsr peek
	cmp.b #'(',d0
	bne .l
	addq.l #1,a5
	move.w #1,(sp)
.l:
	bsr evalint
	move.l d1,d2			; it has to fit in 32 bits, signed
	smi d2
	ext.w d2
	ext.l d2
	cmp.l d2,d0
	bne .fc
	move.w D_GCNT(a6),d0
	cmp.w 4(sp),d0
	bcc .sn				; too many
	lsl.w #2,d0
	lea D_GARG(a6),a0
	move.l d1,(a0,d0.w)
	addq.w #1,D_GCNT(a6)
	bsr peek
	cmp.b #',',d0
	bne .e
	addq.l #1,a5
	bra .l
.e:
	tst.w (sp)+
	beq .c
	EXPECT ')'
.c:
	movem.w (sp)+,d0-d1
	cmp.w D_GCNT(a6),d0
	bhi .sn
	rts
.sn:
	ERROR E_SN
.fc:
	ERROR E_FC

; the text screen's size: D0 = the columns, D1 = the rows (mode 9: 80 x 34, 10: 160 x 68,
; anything else 40 x 17). Keeps D2-D7/A0-A6
scrsize:
	moveq #80,d0
	moveq #34,d1
	cmp.b #9,IO_VIDMODE
	beq .r
	cmp.b #10,IO_VIDMODE
	beq .t
	moveq #40,d0
	moveq #17,d1
.r:
	rts
.t:
	move.l #160,d0
	moveq #68,d1
	rts

; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
textback:
	cmp.b #8,IO_VIDMODE
	bcc .r
	move.b #9,IO_VIDMODE
	bsr st_cls
.r:
	rts

; GR(mode): 0, 1, 2, 3 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
st_gr:
	moveq #1,d0
	moveq #1,d1
	bsr gargs
	move.l D_GARG(a6),d0
	cmp.l #7,d0
	bcc .fc
	move.b d0,IO_VIDMODE
	bra st_grcls
.fc:
	ERROR E_FC

; TEXT(mode): 8 (40 columns), 9 (80 columns) or 10 (160 columns). Clears the screen
st_text:
	moveq #1,d0
	moveq #1,d1
	bsr gargs
	move.l D_GARG(a6),d0
	cmp.l #8,d0
	bcs .fc
	cmp.l #10,d0
	bhi .fc

	move.b d0,IO_VIDMODE
	bra st_cls
.fc:
	ERROR E_FC

; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
; graphics mode: Illegal function call
gsetup:
	moveq #0,d0
	move.b IO_VIDMODE,d0
	cmp.w #7,d0
	bcc .fc
	lsl.w #3,d0
	lea .t(pc,d0.w),a0
	move.w (a0)+,D_GW(a6)
	move.w (a0)+,D_GH(a6)
	move.w (a0)+,D_GROW(a6)
	move.w (a0)+,d0
	move.b d0,D_GDEEP(a6)
	rts
.t:
	dc.w 120,68,60,0, 240,136,120,0, 480,272,240,0, 960,544,480,0
	dc.w 120,68,240,1, 240,136,480,1, 480,272,960,1
.fc:
	ERROR E_FC

; A0 = the start of the video page drawn on (IO_DRAWPAGE: VIDSTART + page * $40000).
; Keeps all else
vidbase:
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
vidbase3:
	move.l a0,-(sp)
	bsr vidbase
	move.l a0,a3
	move.l (sp)+,a0
	rts

; PAGE n: video page n (0-3) viewed and drawn on. VIEWPAGE n: the page the console shows
; (the sprites and the tile layer over it). DRAWPAGE n: the page the text console, the
; graphics statements, the blitter and the character plotter draw on. D0 = the TX number
st_page:
	move.w d0,-(sp)
	jsr evalint
	tst.l d0
	bne .fc
	cmp.l #4,d1
	bcc .fc
	move.w (sp)+,d0
	cmp.b #TX_DRAWPAGE,d0
	beq .d
	move.b d1,IO_VIEWPAGE
	cmp.b #TX_VIEWPAGE,d0
	beq .r
.d:
	move.b d1,IO_DRAWPAGE
.r:
	rts
.fc:
	ERROR E_FC

; VIEWPAGE: the page shown. DRAWPAGE: the page drawn on
fn_viewpage:
	moveq #0,d1
	move.b IO_VIEWPAGE,d1
	moveq #0,d0
	jmp setint
fn_drawpage:
	moveq #0,d1
	move.b IO_DRAWPAGE,d1
	moveq #0,d0
	jmp setint

; GRCLS: clear the graphics screen to black
st_grcls:
	bsr gsetup
	move.w D_GH(a6),d0
	mulu D_GROW(a6),d0
	lsr.l #2,d0
	subq.l #1,d0
	bsr vidbase
.c:
	clr.l (a0)+
	subq.l #1,d0
	bpl .c
	rts

; GRCOLOR(color): the color for drawing when none is given
st_grcolor:
	moveq #1,d0
	moveq #1,d1
	bsr gargs
	move.l D_GARG(a6),d0
	cmp.l #$10000,d0
	bcc .fc
	move.w d0,D_GRCOLOR(a6)
	rts
.fc:
	ERROR E_FC

; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
; 4096 color modes: 16 bits, bytes swapped (video memory is low byte first)
gcolor:
	cmp.w D_GCNT(a6),d0
	bcc .def
	lsl.w #2,d0
	lea D_GARG(a6),a0
	move.l (a0,d0.w),d7
	tst.b D_GDEEP(a6)
	bne .deep
	cmp.l #16,d7
	bcc .fc
	bra .nib
.deep:
	cmp.l #$10000,d7
	bcc .fc
	bra .sw
.def:
	moveq #0,d7
	move.w D_GRCOLOR(a6),d7
	tst.b D_GDEEP(a6)
	bne .sw
	and.w #15,d7
.nib:
	move.b d7,d0
	lsl.b #4,d0
	or.b d0,d7
	rts
.sw:
	ror.w #8,d7
	rts
.fc:
	ERROR E_FC

; coordinates in D_GARG must be within -32768..32767
gcoords:
	lea D_GARG(a6),a0
	move.w D_GCNT(a6),d1
	subq.w #1,d1
.l:
	move.l (a0)+,d0
	cmp.l #-32768,d0
	blt .fc
	cmp.l #32767,d0
	bgt .fc
	dbra d1,.l
	rts
.fc:
	ERROR E_FC

; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
pset:
	moveq #0,d0			; whole coordinates: anything off the screen (however
	move.w D_GW(a6),d0		; far) is left out, never wrapped around onto it
	cmp.l d0,d2
	bcc .r
	move.w D_GH(a6),d0
	cmp.l d0,d3
	bcc .r
	move.w d3,d0
	mulu D_GROW(a6),d0
	bsr vidbase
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
	bsr gradpix			; -> D0, the pixel (bytes swapped)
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
bfill:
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
hline:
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
	bsr bfill			; otherwise the whole run at once
	move.l (sp)+,d5
	bra .e
.px:
	bsr pset
	addq.l #1,d2
	cmp.l d4,d2
	ble .px
.e:
	movem.l (sp)+,d2/d4
.r:
	rts

; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
dline:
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
	bra dline_raw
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
	bsr dline
	movem.l (sp)+,d2-d3
	move.l 8(sp),d4
	move.l 12(sp),d5
	bsr dline
	lea 16(sp),sp
.r:
	rts

; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
dline_raw:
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
	bsr pset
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
st_plot:
	moveq #2,d0
	moveq #3,d1
	bsr gargs
	bsr gsetup
	moveq #2,d0
	bsr gcolor
	movem.l D_GARG(a6),d2-d3
	bra pset

; LINE(x1, y1, x2, y2 [, color])
st_gline:
	bsr gfour
	bra dline

; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
gfour:
	moveq #4,d0
	moveq #5,d1
	bsr gargs
	bsr gsetup
	moveq #4,d0
	bsr gcolor
	movem.l D_GARG(a6),d2-d5
	rts

; put the corners in order: D2 <= D4, D3 <= D5
gorder:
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
st_rect:
	bsr gfour
	bsr gorder
	bsr hline			; top
	exg d3,d5
	bsr hline			; bottom
	exg d3,d5
	movem.l d2-d5,-(sp)
	move.l d2,d4
	bsr dline			; left
	movem.l (sp)+,d2-d5
	move.l d4,d2
	bra dline			; right

; FILLRECTANGLE(x1, y1, x2, y2 [, color])
st_fillrect:
	bsr gfour
fillrect_core:
	bsr gorder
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
	bra bfill
.l:
	cmp.l d5,d3
	bgt .r
	bsr hline
	addq.l #1,d3
	bra .l
.r:
	rts

; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
st_circle:
	moveq #0,d6
	bra ellipse
; FILLCIRCLE(x1, y1, x2, y2 [, color])
st_fillcircle:
	moveq #1,d6

; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
; pixels wide and high (to keep the arithmetic in 32 bits)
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
ellipse:
	move.l d6,-(sp)
	bsr gfour
	move.l (sp)+,d6
ellipse_core:
	bsr gorder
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
	bsr mul32lo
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
	bra bigellipse
.fc:
	unlk a4
	ERROR E_FC
; row D3: the points D2 and D4, or everything between them
.row:
	tst.l E_FILL(a4)
	bne hline
	bsr pset
	exg d2,d4
	bsr pset
	exg d2,d4
	rts

; ---------------------------------------------------------------- DEF FN, DEF PROC

; an FN/PROC call's frame on the stack: the parameters (laid out like variables), then
; what the call has to put back
FN_TYPE		equ	FN_SIZE+0	; .w 1 FN, 2 PROC
FN_MULTI	equ	FN_SIZE+2	; .w a multi-line body
FN_LINE		equ	FN_SIZE+4	; the DEF's line
FN_SCURL	equ	FN_SIZE+8	; saved: D_CURLIN
FN_SSTMT	equ	FN_SIZE+12	; D_STMT
FN_SSP		equ	FN_SIZE+16	; D_STMTSP
FN_STMPB	equ	FN_SIZE+20	; D_TMPBASE
FN_SGCF		equ	FN_SIZE+24	; D_GCFLOOR
FN_SCALL	equ	FN_SIZE+28	; D_CALLFR
FN_SSLIF	equ	FN_SIZE+32	; .b D_SLIF
FN_SAVE1	equ	FN_SIZE+36	; D_FORVAR..D_NAME (72-127)
FN_SAVE2	equ	FN_SAVE1+56	; D_SWVAL..D_FORSTEP (192-239)
FN_SAVE3	equ	FN_SAVE2+48	; PRINT USING (1816-1859)
FN_XSIZE	equ	FN_SAVE3+44
K_PROC		equ	5		; the kind of a PROC definition ($40 + 5)

; DEF FNname[(param, ...)] = expression            one line
; DEF FNname[(param, ...)] ... RETURN value ... END FN
; DEF PROCname[(param, ...)] ... END PROC
st_def:
	move.l D_CURLIN(a6),a0
	cmp.l #DIRECT,LNUM(a0)
	beq .id
	bsr peek
	move.l #TK_FN,d6
	cmp.b #TK_FN,d0
	beq .ok
	move.l #TK_PROC,d6
	cmp.b #TK_PROC,d0
	bne .sn
.ok:
	addq.l #1,a5
	move.w d6,-(sp)
	bsr getname
	move.w (sp)+,d6
	cmp.w #TK_PROC,d6
	bne .k
	moveq #K_PROC,d7
.k:
	or.b #$40,d7
	move.w d6,-(sp)
	bsr findvar
	move.l a0,d0
	beq .new
	bsr vardata
	bra .set
.new:
	moveq #8,d6
	bsr newvar
.set:
	move.w (sp)+,d6
	move.l a5,(a1)			; the parameters, then = expression or the body
	move.l D_CURLIN(a6),4(a1)
	; past the parameters
	bsr peek
	cmp.b #'(',d0
	bne .np
.pp:
	move.b (a5)+,d0
	beq .sn
	cmp.b #')',d0
	bne .pp
.np:
	bsr peek
	cmp.b #'=',d0
	bne .multi
	cmp.w #TK_PROC,d6
	beq .sn
	move.l a5,a0			; one line: nothing to run here
	bsr skipstmt
	move.l a0,a5
	rts
.multi:
	; running into a multi-line definition: go past its END FN / END PROC
	move.l a5,a0
	move.l D_CURLIN(a6),a1
	moveq #0,d5			; block IF depth
	bsr skipstmt
.l:
	bsr nextstmt
	bmi .df
	bsr peeka0
	cmp.b #TK_IF,d0
	beq .if
	cmp.b #TK_ENDIF,d0
	beq .endif
	cmp.b #TK_END,d0
	bne .n
	tst.l d5
	bne .n
	move.l a0,a2
	addq.l #1,a2
.e:
	cmp.b #' ',(a2)+
	beq .e
	cmp.b -1(a2),d6
	bne .n
	move.l a2,a5			; found: carry on after it
	move.l a1,D_CURLIN(a6)
	clr.b D_SLIF(a6)
	bra after_stmt
.if:
	bsr isblockif
	bne .ie
	addq.l #1,d5
.ie:
	bsr skipeol
	bra .l
.endif:
	tst.l d5
	beq .n
	subq.l #1,d5
.n:
	bsr skipstmt
	bra .l
.df:
	ERROR E_DF
.sn:
	ERROR E_SN
.id:
	ERROR E_ID

; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
udef:
	bsr findvar
	move.l a0,d0
	beq .look
	bra vardata
.look:
	movem.l d6-d7,-(sp)
	move.l #TK_FN,d6
	cmp.b #$40+K_PROC,d7
	bne .t
	move.l #TK_PROC,d6
.t:
	lea D_SIZE(a6),a1
.l:
	tst.w (a1)
	beq .uf
	lea LH(a1),a0
	bsr peeka0
	cmp.b #TK_DEF,d0
	bne .nx
	addq.l #1,a0
	bsr peeka0
	cmp.b d6,d0
	bne .nx
	addq.l #1,a0
	bsr peeka0
	; the same name?
	lea D_NAME(a6),a2
	move.w D_NAMELEN(a6),d1
	subq.w #1,d1
.c:
	cmpm.b (a0)+,(a2)+
	bne .nx
	dbra d1,.c
	move.b (a0),d0			; the name has to end here
	bsr isalpha
	bcc .nx
	bsr isdigit
	bcc .nx
	; and have the same type
	moveq #K_FLT,d1
	cmp.b #'$',d0
	bne .s1
	moveq #K_STR,d1
.s1:
	cmp.b #'%',d0
	bne .s2
	moveq #K_INT,d1
.s2:
	cmp.b #'&',d0
	bne .s3
	moveq #K_LONG,d1
.s3:
	cmp.b #K_FLT,d1
	beq .s4
	addq.l #1,a0			; past the suffix
.s4:
	cmp.w #TK_PROC,d6
	bne .s5
	cmp.b #K_FLT,d1			; a PROC name has no suffix
	bne .nx
	moveq #K_PROC,d1
.s5:
	or.b #$40,d1
	cmp.b d1,d7
	bne .nx
	; found: remember it
	movem.l a0-a1,-(sp)
	moveq #8,d6
	bsr newvar
	movem.l (sp)+,a0/a2
	move.l a0,(a1)
	move.l a2,4(a1)
	movem.l (sp)+,d6-d7
	rts
.nx:
	adda.w (a1),a1
	bra .l
.uf:
	movem.l (sp)+,d6-d7
	ERROR E_UF

; FNname[(arg, ...)]: a user function
fn_user:
	bsr getname
	or.b #$40,d7
	moveq #1,d5
	bra ucall

; PROCname[(arg, ...)]: run a procedure
st_proc:
	bsr getname
	cmp.b #K_FLT,d7			; no suffix
	bne .sn
	moveq #$40+K_PROC,d7
	moveq #2,d5
	bra ucall
.sn:
	ERROR E_SN

; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
ucall:
	move.w d5,-(sp)
	bsr udef			; -> A1
	move.w (sp)+,d5
	lea -FN_XSIZE(sp),sp
	move.w d5,FN_TYPE(sp)
	clr.w FN_CNT(sp)
	and.w #$3f,d7
	move.w d7,FN_KIND(sp)
	move.l a5,FN_CALLER(sp)
	move.l 4(a1),FN_LINE(sp)
	move.l (a1),a5			; the definition
	; the parameter names
	bsr peek
	cmp.b #'(',d0
	bne .np
	addq.l #1,a5
.pl:
	move.w FN_CNT(sp),d0
	cmp.w #FN_MAX,d0
	bcc .sn
	mulu #FN_ESIZE,d0
	lea FN_ENT(sp,d0.l),a2
	move.l a2,-(sp)
	bsr getname
	move.l (sp)+,a2
	move.b d7,4(a2)
	move.w D_NAMELEN(a6),d0
	move.b d0,5(a2)
	lea 6(a2),a3
	lea D_NAME(a6),a0
	subq.w #1,d0
.cn:
	move.b (a0)+,(a3)+
	dbra d0,.cn
	addq.w #1,FN_CNT(sp)
	bsr peek
	addq.l #1,a5
	cmp.b #',',d0
	beq .pl
	cmp.b #')',d0
	bne .sn
.np:
	clr.w FN_MULTI(sp)
	bsr peek
	cmp.b #'=',d0
	bne .mul
	cmp.w #2,FN_TYPE(sp)
	beq .sn
	addq.l #1,a5
	bra .ex
.mul:
	move.w #1,FN_MULTI(sp)		; the body starts after the DEF statement
.ex:
	move.l a5,FN_EXPR(sp)
	; the arguments, worked out where the function is used
	move.l FN_CALLER(sp),a5
	tst.w FN_CNT(sp)
	beq .go
	EXPECT '('
	moveq #0,d0
.al:
	move.w d0,-(sp)
	bsr eval
	move.w (sp)+,d0
	move.w d0,d1
	mulu #FN_ESIZE,d1
	lea FN_ENT(sp,d1.l),a0
	move.w d0,-(sp)
	bsr vardata			; A1 = the parameter's data
	moveq #0,d7
	move.b 4(a0),d7
	clr.l (a1)			; (a fresh parameter: nothing to free)
	clr.l 4(a1)
	cmp.w #K_STR,d7
	bne .an
	cmp.w #T_STR,D_VA(a6)
	bne .tm
	move.l D_VA+4(a6),(a1)		; strings are passed as they are
	move.l D_VA+8(a6),4(a1)
	bra .ad
.an:
	bsr assign
.ad:
	move.w (sp)+,d0
	addq.w #1,d0
	cmp.w FN_CNT(sp),d0
	beq .ae
	move.w d0,-(sp)
	EXPECT ','
	move.w (sp)+,d0
	bra .al
.ae:
	EXPECT ')'
.go:
	move.l D_FNFRAME(a6),FN_PREV(sp)
	move.l sp,D_FNFRAME(a6)
	move.l a5,FN_CALLER(sp)
	tst.w FN_MULTI(sp)
	bne .body
	; one line: the expression
	move.l FN_EXPR(sp),a5
	bsr eval
	bsr peek			; the definition has to end there
	beq .end
	cmp.b #':',d0
	bne .sn
	bra .end
.body:
	; run the body like a program, until RETURN value or END PROC
	move.l D_CURLIN(a6),FN_SCURL(sp)
	move.l D_STMT(a6),FN_SSTMT(sp)
	move.l D_STMTSP(a6),FN_SSP(sp)
	move.l D_TMPBASE(a6),FN_STMPB(sp)
	move.l D_GCFLOOR(a6),FN_SGCF(sp)
	move.l D_CALLFR(a6),FN_SCALL(sp)
	move.b D_SLIF(a6),FN_SSLIF(sp)
	lea 72(a6),a0
	lea FN_SAVE1(sp),a1
	moveq #56/2-1,d0
.s1:
	move.w (a0)+,(a1)+
	dbra d0,.s1
	lea D_SWVAL(a6),a0
	lea FN_SAVE2(sp),a1
	moveq #48/2-1,d0
.s2:
	move.w (a0)+,(a1)+
	dbra d0,.s2
	lea D_UFMT(a6),a0
	lea FN_SAVE3(sp),a1
	moveq #44/2-1,d0
.s3:
	move.w (a0)+,(a1)+
	dbra d0,.s3
	bsr pushframe
	move.w #F_CALL,FR_TYPE(a0)
	move.l sp,D_CALLFR(a6)
	move.l D_TMPPTR(a6),D_TMPBASE(a6)	; the caller's temporaries stay put
	move.l D_STRTOP(a6),D_GCFLOOR(a6)	; and so do the strings it can see
	move.l FN_LINE(sp),D_CURLIN(a6)
	move.l FN_EXPR(sp),a5
	clr.b D_SLIF(a6)
	bsr .run			; comes back at RETURN value / END PROC
	move.l FN_SCURL(sp),D_CURLIN(a6)
	move.l FN_SSTMT(sp),D_STMT(a6)
	move.l FN_SSP(sp),D_STMTSP(a6)
	move.l FN_STMPB(sp),D_TMPBASE(a6)
	move.l FN_SGCF(sp),D_GCFLOOR(a6)
	move.l FN_SCALL(sp),D_CALLFR(a6)
	move.b FN_SSLIF(sp),D_SLIF(a6)
	lea FN_SAVE1(sp),a0
	lea 72(a6),a1
	moveq #56/2-1,d0
.r1:
	move.w (a0)+,(a1)+
	dbra d0,.r1
	lea FN_SAVE2(sp),a0
	lea D_SWVAL(a6),a1
	moveq #48/2-1,d0
.r2:
	move.w (a0)+,(a1)+
	dbra d0,.r2
	lea FN_SAVE3(sp),a0
	lea D_UFMT(a6),a1
	moveq #44/2-1,d0
.r3:
	move.w (a0)+,(a1)+
	dbra d0,.r3
	; string parameters given new values in the body own heap blocks: let them go
	move.w FN_CNT(sp),d3
	lea FN_ENT(sp),a0
	bra .fe
.fp:
	cmp.b #K_STR,4(a0)
	bne .fx
	move.l a0,-(sp)
	bsr vardata
	bsr freestr
	move.l (sp)+,a0
.fx:
	lea FN_ESIZE(a0),a0
.fe:
	dbra d3,.fp
.end:
	move.l FN_PREV(sp),D_FNFRAME(a6)
	move.l FN_CALLER(sp),a5
	move.w FN_KIND(sp),d7
	move.w FN_TYPE(sp),d5
	lea FN_XSIZE(sp),sp
	cmp.w #2,d5
	beq .rts			; a PROC gives nothing back
	; the result as the function's type
	cmp.w #K_STR,d7
	bne .rn
	cmp.w #T_STR,D_VA(a6)
	bne .tm
	rts
.rn:
	cmp.w #T_STR,D_VA(a6)
	beq .tm
	lea D_VA(a6),a0
	cmp.w #K_FLT,d7
	beq toflt
	bsr toint
	cmp.w #K_INT,d7
	bne .rts
	move.l d1,d0			; 32 bits
	smi d0
	ext.w d0
	ext.l d0
	bra setint
.rts:
	rts
.run:
	move.l sp,D_STMTSP(a6)		; each statement in the body starts from here
	bra newstmt
.sn:
	ERROR E_SN
.tm:
	ERROR E_TM

; ---------------------------------------------------------------- SWAP, MID$ =

; SWAP var, var (the same type)
st_swap:
	bsr target
	movem.l a1/d7,-(sp)
	EXPECT ','
	bsr target
	movem.l (sp)+,a2/d6
	cmp.w d6,d7
	bne .tm
	lea ksize(pc),a0
	moveq #0,d0
	move.b (a0,d7.w),d0
	lsr.w #1,d0
	subq.w #1,d0
	move.l a1,a0
	move.l a2,a3
.s:
	move.w (a0),d1
	move.w (a3),(a0)+
	move.w d1,(a3)+
	dbra d0,.s
	cmp.w #K_STR,d7
	bne .r
	; the heap blocks know who owns them
	move.l a1,a0
	move.l a2,a3
	bsr .own
	move.l a2,a0
	move.l a1,a3
.own:					; A0 now holds what A3 had
	move.l (a0),d0
	beq .r
	move.l d0,a4
	subq.l #8,a4
	cmpa.l (a4),a3
	bne .r
	move.l a0,(a4)
.r:
	rts
.tm:
	ERROR E_TM

; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
st_midset:
	EXPECT '('
	bsr target
	cmp.w #K_STR,d7
	bne .tm
	move.l a1,-(sp)
	EXPECT ','
	bsr evalint
	tst.l d0
	bne .fc
	tst.l d1
	beq .fc
	move.l d1,-(sp)
	move.l #65535,d1
	bsr peek
	cmp.b #',',d0
	bne .nn
	addq.l #1,a5
	bsr evalint
	tst.l d0
	bne .fc
.nn:
	move.l d1,-(sp)
	EXPECT ')'
	EXPECT '='
	bsr evalstr
	move.l (sp)+,d2			; n
	move.l (sp)+,d1			; start
	move.l (sp)+,a1			; the variable
	move.l 4(a1),d3			; its length
	cmp.l d3,d1
	bhi .fc
	sub.l d1,d3
	addq.l #1,d3			; room from start to the end
	move.l D_VA+8(a6),d0
	cmp.l d2,d0
	bls .a
	move.l d2,d0
.a:
	cmp.l d3,d0
	bls .b
	move.l d3,d0
.b:
	move.l (a1),a1
	add.l d1,a1
	subq.l #1,a1
	move.l D_VA+4(a6),a0
	bra movebytes
.fc:
	ERROR E_FC
.tm:
	ERROR E_TM

; copy D0 bytes from A0 to A1, the right way round if they overlap
movebytes:
	tst.l d0
	beq .r
	cmpa.l a0,a1
	bcs copyb
	beq .r
	add.l d0,a0
	add.l d0,a1
.l:
	move.b -(a0),-(a1)
	subq.l #1,d0
	bne .l
.r:
	rts

; ELSEIF reached by running: the end of a THEN part, go past ENDIF
st_elseif:
	moveq #1,d6
	bra skipblock

; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR

; ON ERROR GOTO line (0 = off)
st_onerror:
	addq.l #1,a5
	bsr peek
	cmp.b #TK_GOTO,d0
	bne .sn
	addq.l #1,a5
	bsr jumpline
	tst.l d0
	beq .off
	move.l d0,D_ONERR(a6)
	st D_ONERRF(a6)
	rts
.off:
	clr.b D_ONERRF(a6)
	tst.b D_INERR(a6)
	beq .r
	; inside the handler: stop with the error after all
	clr.b D_INERR(a6)
	move.l D_ERRLIN(a6),D_CURLIN(a6)
	moveq #0,d0
	move.w D_ERRCODE(a6),d0
	jmp error
.r:
	rts
.sn:
	ERROR E_SN

; RESUME [0 | NEXT | line]
st_resume:
	tst.b D_INERR(a6)
	beq .rw
	bsr peek
	beq .same
	cmp.b #':',d0
	beq .same
	cmp.b #TK_ELSE,d0
	beq .same
	cmp.b #TK_NEXT,d0
	beq .next
	bsr jumpline
	tst.l d0
	beq .same
	clr.b D_INERR(a6)
	bra goline
.same:
	clr.b D_INERR(a6)
	move.l D_ERRLIN(a6),D_CURLIN(a6)
	move.l D_ERRSTMT(a6),a5
	clr.b D_SLIF(a6)
	bra newstmt
.next:
	clr.b D_INERR(a6)
	move.l D_ERRLIN(a6),D_CURLIN(a6)
	move.l D_ERRSTMT(a6),a0
	bsr skipstmt
	move.l a0,a5
	clr.b D_SLIF(a6)
	bra newstmt
.rw:
	ERROR E_RW

; ERROR n: cause error n (1-255)
st_error:
	clr.l D_PMWHAT(a6)		; ERROR 41 has no range to show
	bsr evalint
	tst.l d0
	bne .fc
	tst.l d1
	beq .fc
	cmp.l #256,d1
	bcc .fc
	lea gwnum(pc),a0
	moveq #0,d0
.l:
	cmp.b (a0,d0.w),d1
	beq .e
	addq.w #1,d0
	cmp.w #E_LAST+1,d0
	bcs .l
	move.l d1,D_ERRNUM(a6)
	moveq #E_UP,d0
.e:
	jmp error
.fc:
	ERROR E_FC

fn_err:
	move.l D_ERRNUM(a6),d1
	moveq #0,d0
	bra setint
fn_erl:
	move.l D_ERRLINE(a6),d1
	moveq #0,d0
	bra setint

; ---------------------------------------------------------------- PRINT USING

; PRINT USING format$; item [, or ; item ...]
st_using:
	addq.l #1,a5
	move.b D_FOUT(a6),-(sp)		; (as evalp)
	clr.b D_FOUT(a6)
	bsr evalstr
	move.b (sp)+,D_FOUT(a6)
	move.l D_VA+4(a6),D_UFMT(a6)
	move.l D_VA+8(a6),D_UFLEN(a6)
	beq .fc
	clr.l D_UPOS(a6)
	clr.b D_UNL(a6)
	bsr peek
	cmp.b #';',d0
	beq .s
	cmp.b #',',d0
	bne .sn
.s:
	addq.l #1,a5
.item:
	bsr peek
	beq .fin
	cmp.b #':',d0
	beq .fin
	cmp.b #TK_ELSE,d0
	beq .fin
	moveq #1,d0			; print up to the next field, going round if need be
	bsr ufield
	bsr evalp
	cmp.b #1,D_UTYPE(a6)
	beq .num
	cmp.w #T_STR,D_VA(a6)
	bne .tm
	bsr ustr
	bra .sep
.num:
	cmp.w #T_STR,D_VA(a6)
	beq .tm
	bsr unum
.sep:
	clr.b D_UNL(a6)
	bsr peek
	cmp.b #';',d0
	beq .more
	cmp.b #',',d0
	bne .fin
.more:
	addq.l #1,a5
	st D_UNL(a6)
	bra .item
.fin:
	moveq #0,d0			; the text after the last field
	bsr ufield
	tst.b D_UNL(a6)
	bne .r
	bsr crlf
.r:
	rts
.fc:
	ERROR E_FC
.sn:
	ERROR E_SN
.tm:
	ERROR E_TM

; print the format's text from D_UPOS up to the next field and read that field into D_U...
; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
; the end
ufield:
	move.l d0,d4
	moveq #0,d5			; went round already
	move.l D_UFMT(a6),a2
.l:
	move.l D_UPOS(a6),d3
	cmp.l D_UFLEN(a6),d3
	bcs .c
	tst.l d4
	beq .none
	tst.l d5
	bne .fc
	moveq #1,d5
	clr.l D_UPOS(a6)
	bra .l
.c:
	lea (a2,d3.l),a0
	bsr ustart			; a field here?
	tst.b D_UTYPE(a6)
	bne .r
	move.b (a0),d0
	cmp.b #'_',d0			; _ prints the next character as it is
	bne .p
	addq.l #1,D_UPOS(a6)
	move.l D_UPOS(a6),d3
	cmp.l D_UFLEN(a6),d3
	bcc .l
	move.b 1(a0),d0
.p:
	bsr putc
	addq.l #1,D_UPOS(a6)
	bra .l
.none:
	clr.b D_UTYPE(a6)
.r:
	rts
.fc:
	ERROR E_FC

; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
ustart:
	clr.b D_UTYPE(a6)
	move.l D_UFMT(a6),a1
	add.l D_UFLEN(a6),a1		; the end
	move.b (a0),d0
	cmp.b #'!',d0
	bne .bs
	move.b #2,D_UTYPE(a6)
	addq.l #1,D_UPOS(a6)
	rts
.bs:
	cmp.b #'&',d0
	bne .bk
	move.b #4,D_UTYPE(a6)
	addq.l #1,D_UPOS(a6)
	rts
.bk:
	cmp.b #'\',d0
	bne .n
	lea 1(a0),a3
.bl:
	cmpa.l a1,a3
	bcc .no				; no closing \: just text
	cmp.b #' ',(a3)
	bne .be
	addq.l #1,a3
	bra .bl
.be:
	cmp.b #'\',(a3)
	bne .no
	addq.l #1,a3
	move.l a3,d0
	sub.l a0,d0
	move.w d0,D_UWID(a6)
	add.l d0,D_UPOS(a6)
	move.b #3,D_UTYPE(a6)
	rts
.n:
	; a number field? + # . $$ ** **$
	move.l a0,a3
	clr.l D_UBEF(a6)		; UBEF and UDIG
	clr.w D_UDEC(a6)
	clr.l D_UPT(a6)			; UPT UCOMMA UPLUS UTRAIL
	clr.l D_USTAR(a6)		; USTAR UDOLLAR UEXP
	cmp.b #'+',(a3)
	bne .st
	; + only starts a field if # or . (then #) or $$ or ** follows
	lea 1(a3),a4
	bsr .numahead
	bcs .no
	st D_UPLUS(a6)
	addq.w #1,D_UBEF(a6)
	addq.l #1,a3
.st:
	bsr .is2star
	bne .dl
	st D_USTAR(a6)
	addq.w #2,D_UBEF(a6)
	addq.l #2,a3
	cmpa.l a1,a3
	bcc .digs
	cmp.b #'$',(a3)
	bne .digs
	st D_UDOLLAR(a6)
	addq.w #1,D_UBEF(a6)
	addq.l #1,a3
	bra .digs
.dl:
	cmp.b #'$',(a3)
	bne .digs0
	lea 1(a3),a4
	cmpa.l a1,a4
	bcc .no
	cmp.b #'$',(a4)
	bne .no
	st D_UDOLLAR(a6)
	addq.w #2,D_UBEF(a6)
	addq.l #2,a3
	bra .digs
.digs0:
	; it has to start with # or .#
	move.l a3,a4
	bsr .numahead
	bcs .no
.digs:
	cmpa.l a1,a3
	bcc .end
	move.b (a3),d0
	cmp.b #'#',d0
	bne .cm
	addq.w #1,D_UBEF(a6)
	addq.w #1,D_UDIG(a6)
	addq.l #1,a3
	bra .digs
.cm:
	cmp.b #',',d0
	bne .pt
	tst.w D_UBEF(a6)		; a comma only counts inside the digits
	beq .end
	st D_UCOMMA(a6)
	addq.w #1,D_UBEF(a6)
	addq.l #1,a3
	bra .digs
.pt:
	cmp.b #'.',d0
	bne .ex
	st D_UPT(a6)
	addq.l #1,a3
.dd:
	cmpa.l a1,a3
	bcc .end
	cmp.b #'#',(a3)
	bne .ex
	addq.w #1,D_UDEC(a6)
	addq.l #1,a3
	bra .dd
.ex:
	; ^^^^
	lea 4(a3),a4
	cmpa.l a1,a4
	bhi .tr
	cmp.b #'^',(a3)
	bne .tr
	cmp.b #'^',1(a3)
	bne .tr
	cmp.b #'^',2(a3)
	bne .tr
	cmp.b #'^',3(a3)
	bne .tr
	st D_UEXP(a6)
	addq.l #4,a3
.tr:
	cmpa.l a1,a3
	bcc .end
	cmp.b #'-',(a3)
	bne .tp
	move.b #1,D_UTRAIL(a6)
	addq.l #1,a3
	bra .end
.tp:
	tst.b D_UPLUS(a6)
	bne .end
	cmp.b #'+',(a3)
	bne .end
	move.b #2,D_UTRAIL(a6)
	addq.l #1,a3
.end:
	move.b #1,D_UTYPE(a6)
	move.l a3,d0
	sub.l a0,d0
	add.l d0,D_UPOS(a6)
.no:
	rts
; does a number field start at A4? (# or .# or $$ or **) carry clear if so
.numahead:
	cmpa.l a1,a4
	bcc .nah
	move.b (a4),d0
	cmp.b #'#',d0
	beq .yes
	cmp.b #'.',d0
	bne .na2
	lea 1(a4),a4
	cmpa.l a1,a4
	bcc .nah
	cmp.b #'#',(a4)
	beq .yes
	bra .nah
.na2:
	cmp.b #'$',d0
	beq .na3
	cmp.b #'*',d0
	bne .nah
.na3:
	lea 1(a4),a4
	cmpa.l a1,a4
	bcc .nah
	cmp.b (a4),d0
	beq .yes
.nah:
	ori.b #1,ccr
	rts
.yes:
	andi.b #$fe,ccr
	rts
; ** at A3? Z set if so
.is2star:
	lea 1(a3),a4
	cmpa.l a1,a4
	bcc .n2
	cmp.b #'*',(a3)
	bne .n2
	cmp.b #'*',(a4)
	rts
.n2:
	moveq #1,d0
	rts

; print the string VA in the field just read
ustr:
	move.l D_VA+4(a6),a0
	move.l D_VA+8(a6),d1
	cmp.b #4,D_UTYPE(a6)
	beq putn			; & all of it
	moveq #1,d2			; ! one character
	cmp.b #2,D_UTYPE(a6)
	beq .w
	move.w D_UWID(a6),d2
.w:
	cmp.l d2,d1
	bls .p
	move.l d2,d1
.p:
	sub.l d1,d2			; padding
	bsr putn
.sp:
	tst.l d2
	beq .r
	bsr space
	subq.l #1,d2
	bra .sp
.r:
	rts

; print the number VA in the field just read
unum:
	lea D_VA(a6),a0
	bsr toflt
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X,FP_CLASS
	moveq #2,d7
	and.b FPCOND,d7			; D7 = negative
	move.b #X+2,FP_FUNC		; |x|
	moveq #0,d0
	move.w D_UDEC(a6),d0
	cmp.w #20,d0
	bcs .dc
	moveq #19,d0
.dc:
	or.b #X,d0
	tst.b D_UEXP(a6)
	bne .e
	move.b d0,FP_TOAF
	bra .t
.e:
	move.b d0,FP_TOAE
.t:
	btst #5,FPCOND
	bne .over
	; the digits before the point (or the mantissa's one digit), then the rest
	lea FPASCII,a0
	lea D_SCRATCH(a6),a1
	moveq #0,d3			; integer digits
.i:
	move.b (a0),d0
	beq .ie
	cmp.b #'.',d0
	beq .ie
	cmp.b #'E',d0
	beq .ie
	move.b d0,(a1)+
	addq.l #1,a0
	addq.w #1,d3
	bra .i
.ie:
	move.l a0,a4			; the rest: .digits and/or E+nn
	; "0" with no # before the point prints nothing there
	cmp.w #1,d3
	bne .bl
	cmp.b #'0',D_SCRATCH(a6)
	bne .bl
	tst.w D_UDIG(a6)
	bne .bl
	moveq #0,d3
.bl:
	; build the left part at D_NUMBUF: sign, $, digits with commas
	lea D_NUMBUF(a6),a1
	tst.b D_UPLUS(a6)
	beq .ns
	moveq #'+',d0
	tst.b d7
	beq .ps
	moveq #'-',d0
.ps:
	move.b d0,(a1)+
	bra .dol
.ns:
	tst.b D_UTRAIL(a6)
	bne .dol
	tst.b d7
	beq .dol
	move.b #'-',(a1)+
.dol:
	tst.b D_UDOLLAR(a6)
	beq .dg
	move.b #'$',(a1)+
.dg:
	lea D_SCRATCH(a6),a0
	move.w d3,d4			; digits left
	bra .de
.dl:
	move.b (a0)+,(a1)+
	subq.w #1,d4
	beq .de
	tst.b D_UCOMMA(a6)
	beq .de
	moveq #0,d0
	move.w d4,d0
	divu #3,d0
	swap d0
	tst.w d0
	bne .de
	move.b #',',(a1)+
.de:
	tst.w d4
	bne .dl
	; pad to the width
	move.l a1,d1
	lea D_NUMBUF(a6),a0
	sub.l a0,d1			; length
	moveq #0,d2
	move.w D_UBEF(a6),d2
	sub.l d1,d2
	bcc .pad
	moveq #'%',d0			; too wide: % and all of it
	bsr putc
	moveq #0,d2
.pad:
	moveq #' ',d0
	tst.b D_USTAR(a6)
	beq .pl
	moveq #'*',d0
.pl:
	tst.l d2
	beq .pp
	bsr putc
	subq.l #1,d2
	bra .pl
.pp:
	bsr putn
	; the point, the decimals and the exponent
	move.l a4,a0
	bsr puts
	; a trailing sign
	move.b D_UTRAIL(a6),d1
	beq .r
	moveq #'-',d0
	tst.b d7
	bne .tc
	moveq #' ',d0
	cmp.b #2,d1
	bne .tc
	moveq #'+',d0
.tc:
	bra putc
.r:
	rts
.over:
	moveq #'%',d0			; doesn't fit at all
	bsr putc
	bsr numtext
	bra puts

; ---------------------------------------------------------------- MAKEDATA

; MAKEDATA line, addr, len: DATA statements for the len bytes at addr, 16 to a line, as
; &Hxx, from line on in steps of 10 (as RENUM's), put in as if they had been typed (a line
; with the same number is replaced). Direct mode only (in a program: Direct mode only).
; Then back to Ready: the variables are cleared, as when a line is typed
st_makedata:
	move.l D_CURLIN(a6),a0
	cmp.l #DIRECT,LNUM(a0)
	bne .dm
	bsr linenum
	move.l d0,-(sp)			; the first line
	EXPECT ','
	jsr evalint
	tst.l d0
	bne .fc
	move.l d1,-(sp)			; the address
	EXPECT ','
	jsr evalint
	tst.l d0
	bne .fc
	tst.l d1
	beq .fc				; (at least one byte)
	move.l d1,d4			; the length
	bsr peek
	bne .sn				; (nothing after it)
	move.l (sp)+,a3
	move.l (sp)+,d7
	move.l a3,d0			; it has to be in the 16MB
	add.l d4,d0
	bcs .fc
	cmp.l #$1000000,d0
	bhi .fc
	move.l d4,d0			; and so does the last line number
	subq.l #1,d0
	lsr.l #4,d0			; lines - 1
	move.l d0,d1
	lsl.l #3,d0
	add.l d1,d1
	add.l d1,d0			; x 10
	add.l d7,d0
	bcs .fc
	cmp.l #DIRECT,d0
	beq .fc
.line:
	lea D_INBUF(a6),a1		; the line as it would be typed
	move.b #'D',(a1)+
	move.b #'A',(a1)+
	move.b #'T',(a1)+
	move.b #'A',(a1)+
	move.b #' ',(a1)+
	moveq #16,d3
	cmp.l d3,d4
	bcc .n
	move.l d4,d3
.n:
	sub.l d3,d4
	subq.w #1,d3
.b:
	move.b #'&',(a1)+
	move.b #'H',(a1)+
	move.b (a3)+,d0
	move.b d0,d1
	lsr.b #4,d1
	bsr .hex
	move.b d0,d1
	bsr .hex
	tst.w d3
	beq .nc
	move.b #',',(a1)+
.nc:
	dbra d3,.b
	clr.b (a1)
	movem.l d4/d7/a3,-(sp)
	lea D_INBUF(a6),a5
	lea D_CRUNCH(a6),a1
	bsr crunch
	lea D_CRUNCH(a6),a0
	move.l a1,d6
	sub.l a0,d6			; the length with the final zero
	movem.l (sp),d4/d7/a3
	bsr edit_line
	movem.l (sp)+,d4/d7/a3
	add.l #10,d7
	tst.l d4
	bne .line
	bsr clear_all
	clr.l D_CONTPTR(a6)
	jmp ready
; the low 4 bits of D1 as a hex digit at (A1)+
.hex:
	and.b #15,d1
	add.b #'0',d1
	cmp.b #'9'+1,d1
	bcs .h
	addq.b #7,d1
.h:
	move.b d1,(a1)+
	rts
.dm:
	ERROR E_DM
.fc:
	ERROR E_FC
.sn:
	ERROR E_SN

; ---------------------------------------------------------------- RENUM

; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
; starting at new (default 10), step apart (default 10), and change the line numbers in
; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
st_renum:
	moveq #10,d0
	move.l d0,D_RNEW(a6)
	move.l d0,D_RSTEP(a6)
	clr.l D_RFROM(a6)
	bsr peek
	bsr isdigit
	bcs .a2
	bsr linenum
	move.l d0,D_RNEW(a6)
	bsr peek
.a2:
	cmp.b #',',d0
	bne .go
	addq.l #1,a5
	bsr peek
	bsr isdigit
	bcs .a3
	bsr linenum
	move.l d0,D_RFROM(a6)
	bsr peek
.a3:
	cmp.b #',',d0
	bne .go
	addq.l #1,a5
	bsr linenum
	tst.l d0
	beq .fc
	move.l d0,D_RSTEP(a6)
.go:
	; the line before "from" has to stay below the new numbers, and the last new number
	; has to fit
	lea D_SIZE(a6),a0
	moveq #0,d4			; lines being renumbered
	moveq #-1,d5			; the line before "from" (none)
	move.l D_RFROM(a6),d0
.c:
	tst.w (a0)
	beq .ce
	cmp.l LNUM(a0),d0
	bls .in
	move.l LNUM(a0),d5
	bra .cn
.in:
	addq.l #1,d4
.cn:
	adda.w (a0),a0
	bra .c
.ce:
	tst.l d4
	beq .done
	cmp.l #-1,d5
	beq .lo
	cmp.l D_RNEW(a6),d5
	bcc .fc
.lo:
	move.l d4,d0
	subq.l #1,d0
	move.l D_RSTEP(a6),d1
	bsr umul32
	tst.l d0
	bne .fc
	add.l D_RNEW(a6),d1
	bcs .fc
	cmp.l #DIRECT,d1
	bcc .fc
	; pass 1: the references (the line numbers aren't changed yet)
	lea D_SIZE(a6),a0
.p1:
	tst.w (a0)
	beq .p2
	move.l a0,-(sp)
	bsr rnline
	move.l (sp)+,a0
	adda.w (a0),a0
	bra .p1
.p2:
	; pass 2: the line numbers
	lea D_SIZE(a6),a0
	move.l D_RNEW(a6),d1
	move.l D_RFROM(a6),d0
.q:
	tst.w (a0)
	beq .done
	cmp.l LNUM(a0),d0
	bhi .qn
	move.l d1,LNUM(a0)
	add.l D_RSTEP(a6),d1
.qn:
	adda.w (a0),a0
	bra .q
.done:
	bsr clear_all
	clr.l D_CONTPTR(a6)
	jmp ready
.fc:
	ERROR E_FC

; the new number for old line D0 -> D1, carry set if there's no such line
rnmap:
	movem.l d2/a0,-(sp)
	lea D_SIZE(a6),a0
	moveq #0,d2			; index among the renumbered lines
.l:
	tst.w (a0)
	beq .no
	cmp.l LNUM(a0),d0
	bne .n
	move.l d0,d1			; found; it keeps its number if it's before "from"
	cmp.l D_RFROM(a6),d0
	bcs .yes
	move.l d2,d0
	move.l D_RSTEP(a6),d1
	bsr mul32lo
	add.l D_RNEW(a6),d0
	move.l d0,d1
	bra .yes
.n:
	move.l LNUM(a0),d1
	cmp.l D_RFROM(a6),d1
	bcs .nx
	addq.l #1,d2
.nx:
	adda.w (a0),a0
	bra .l
.yes:
	movem.l (sp)+,d2/a0
	andi.b #$fe,ccr
	rts
.no:
	movem.l (sp)+,d2/a0
	ori.b #1,ccr
	rts

; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
rnline:
	move.l a0,a4			; the line
	lea LH(a0),a2			; from
	lea D_CRUNCH(a6),a3		; to
.l:
	move.b (a2)+,d0
	move.b d0,(a3)+
	beq .end
	cmp.b #'"',d0
	beq .str
	cmp.b #TK_REM,d0
	beq .raw
	cmp.b #TK_APOS,d0
	beq .raw
	cmp.b #TK_DATA,d0
	beq .data
	cmp.b #TK_GOTO,d0
	beq .list
	cmp.b #TK_GOSUB,d0
	beq .list
	cmp.b #TK_THEN,d0
	beq .one
	cmp.b #TK_ELSE,d0
	beq .one
	cmp.b #TK_RESTORE,d0
	beq .one
	cmp.b #TK_RUN,d0
	beq .one
	cmp.b #TK_RESUME,d0
	beq .one
	bra .l
.str:
	move.b (a2)+,d0
	move.b d0,(a3)+
	beq .end
	cmp.b #'"',d0
	bne .str
	bra .l
.raw:
	move.b (a2)+,(a3)+
	bne .raw
	bra .end
.data:
	moveq #0,d1
.dl:
	move.b (a2),d0
	beq .l
	cmp.b #'"',d0
	bne .dq
	not.b d1
.dq:
	tst.b d1
	bne .dc
	cmp.b #':',d0
	beq .l
.dc:
	move.b (a2)+,(a3)+
	bra .dl
.one:
	bsr .num
	bra .l
.list:
	bsr .num
	bcs .l
.ll:
	move.b (a2),d0			; , another number (ON ... GOTO)
	cmp.b #' ',d0
	bne .lc
	move.b (a2)+,(a3)+
	bra .ll
.lc:
	cmp.b #',',d0
	bne .l
	move.b (a2)+,(a3)+
	bsr .num
	bcc .ll
	bra .l
; spaces, then a line number to change. carry set if there was no number
.num:
	move.b (a2),d0
	cmp.b #' ',d0
	bne .nd
	move.b (a2)+,(a3)+
	bra .num
.nd:
	bsr isdigit
	bcs .nno
	; read it (an overflowing number is left alone)
	move.l a2,a1
	moveq #0,d0
	moveq #0,d1
.nr:
	move.b (a2),d1
	sub.b #'0',d1
	bcs .ne
	cmp.b #10,d1
	bcc .ne
	addq.l #1,a2
	cmp.l #429496729,d0
	bhi .nbig
	move.l d0,d2
	lsl.l #3,d0
	add.l d2,d0
	add.l d2,d0
	add.l d1,d0
	bcs .nbig
	bra .nr
.nbig:
	moveq #-1,d0
	bra .nr
.ne:
	move.l d0,d5
	bsr rnmap
	bcs .nf
	; write the new number
	moveq #0,d0
	movem.l a2-a4,-(sp)
	bsr itoa
	movem.l (sp)+,a2-a4
.nw:
	move.b (a0)+,d0
	beq .nok
	move.b d0,(a3)+
	bra .nw
.nf:
	; no such line: leave it, and say so
	movem.l a1-a4,-(sp)
	PRINTS "Undefined line "
	moveq #0,d0
	move.l d5,d1
	bsr pint
	PRINTS " in "
	moveq #0,d0
	move.l LNUM(a4),d1
	bsr pint
	bsr crlf
	movem.l (sp)+,a1-a4
.nc:
	cmpa.l a2,a1
	bcc .nok
	move.b (a1)+,(a3)+
	bra .nc
.nok:
	andi.b #$fe,ccr
	rts
.nno:
	ori.b #1,ccr
	rts
.end:
	; put it back in the line, which may be longer or shorter now
	move.l a3,d6
	lea D_CRUNCH(a6),a0
	sub.l a0,d6			; the text with its zero
	cmp.l #MAXLINE,d6
	bhi .ll2
	move.l d6,d5
	addq.l #LH+1,d5
	and.b #$fe,d5			; the new size
	moveq #0,d4
	move.w (a4),d4			; the old size
	move.l d5,d1
	sub.l d4,d1			; how much longer
	beq .copy
	bmi .shrink
	move.l D_PRGEND(a6),a1
	add.l d1,a1
	lea 2+1024(a1),a1
	cmpa.l D_MEMTOP(a6),a1
	bcc .om
	movem.l d1/d4-d6/a4,-(sp)
	lea (a4,d4.l),a0		; the rest of the program moves up
	move.l D_PRGEND(a6),a1
	addq.l #2,a1
	move.l d1,d5
	move.l a1,d1
	sub.l a0,d1
	bsr moveup
	movem.l (sp)+,d1/d4-d6/a4
	add.l d1,D_PRGEND(a6)
	bra .copy
.shrink:
	movem.l d1/d4-d6/a4,-(sp)
	lea (a4,d4.l),a1		; the rest of the program moves down
	lea (a4,d5.l),a2
	move.l D_PRGEND(a6),d1
	addq.l #2,d1
	sub.l a1,d1
	bsr movedown
	movem.l (sp)+,d1/d4-d6/a4
	add.l d1,D_PRGEND(a6)
.copy:
	move.w d5,(a4)
	lea LH(a4),a1
	lea D_CRUNCH(a6),a0
	move.l d6,d0
	bsr copyb
	btst #0,d6			; LH + an odd length: there's a padding byte
	beq .np
	clr.b (a1)
.np:
	rts
.om:
	ERROR E_OM
.ll2:
	ERROR E_LL

; ---------------------------------------------------------------- MLIST, INGEST

; is [A1, A1+D4) somewhere a pack or listing can go: RAM from $10000 up to the video
; memory, and not in BASIC's own block? Illegal function call if not. keeps everything
memrange:
	movem.l d0-d1,-(sp)
	move.l a1,d0
	cmp.l #DEF_LOMEM,d0
	bcs .fc
	add.l d4,d0
	cmp.l #BASTOP,d0		; (below the file buffers)
	bhi .fc
	move.l D_HIMEM(a6),d1
	addq.l #1,d1			; the block is [LOMEM, HIMEM+1)
	cmpa.l d1,a1
	bcc .ok				; starts above it
	cmp.l a6,d0
	bhi .fc				; ends inside or above its start
.ok:
	movem.l (sp)+,d0-d1
	rts
.fc:
	ERROR E_FC

; MLIST address: the program listing (as LIST shows it, each line ending with a line
; feed) at address, then a zero byte. Says how long that is, the zero included
st_mlist:
	bsr evaladdr
	move.l d1,a1
	bsr mltlen
	bsr memrange
	move.l a1,-(sp)
	bsr mlistto
	PRINTS "Listed "
	move.l d4,d1
	bsr pdechex
	PRINTS " bytes at $"
	move.l (sp)+,d1
	moveq #0,d0
	moveq #6,d2
	bsr hextext
	bsr puts
	bra crlf

; the length of the program's listing as MLIST makes it (every line with its line feed,
; then a zero) -> D4. Keeps the rest but D0
mltlen:
	move.l a0,-(sp)
	moveq #1,d4
	lea D_SIZE(a6),a0
.n:
	tst.w (a0)
	beq .e
	bsr linelen
	add.l d0,d4
	addq.l #1,d4
	adda.w (a0),a0
	bra .n
.e:
	move.l (sp)+,a0
	rts

; list the program at A1, as LIST shows it, each line ending with a line feed, then a
; zero (the room was checked: mltlen)
mlistto:
	move.l a1,D_OUTPTR(a6)		; putc writes there now
	lea D_SIZE(a6),a0
.l:
	tst.w (a0)
	beq .e
	bsr listline
	adda.w (a0),a0
	bra .l
.e:
	move.l D_OUTPTR(a6),a0
	clr.b (a0)
	clr.l D_OUTPTR(a6)		; back on the screen
	rts

; INGEST address: the text at address, up to a zero byte, is merged into the program a
; line at a time, as if it had been typed: a numbered line goes in (replacing one with
; that number), a number on its own deletes that line. Blank lines are skipped; lines
; end with a line feed, a carriage return, or both. The variables are cleared afterwards
st_ingest:
	bsr evaladdr
	move.l d1,a2
	move.l a2,a0			; find the end
.z:
	cmpa.l #X1CEND,a0
	bcc .fc				; no zero before the end of memory
	tst.b (a0)+
	bne .z
	move.l a0,d4
	sub.l a2,d4			; its length (with the zero)
	move.l a2,a1
	cmpa.l #DEF_LOMEM,a1		; it mustn't be where the program goes (or in low memory)
	bcs .fc
	move.l D_HIMEM(a6),d1
	addq.l #1,d1
	cmpa.l d1,a1
	bcc .ok
	move.l a1,d0
	add.l d4,d0
	cmp.l a6,d0
	bhi .fc
.ok:
	move.l a2,D_INGP(a6)
	clr.l D_INGN(a6)
	clr.l D_INGL(a6)
.line:
	addq.l #1,D_INGL(a6)
	move.l D_INGP(a6),a2
	bsr ingline			; -> A2 at the line's end
.eol:
	move.b (a2),d0			; past the line end: CR, LF or CR LF
	beq .done
	addq.l #1,a2
	cmp.b #13,d0
	bne .nx
	cmp.b #10,(a2)
	bne .nx
	addq.l #1,a2
.nx:
	move.l a2,D_INGP(a6)
	bra .line
.done:
	bsr clear_all
	clr.l D_CONTPTR(a6)
	PRINTS "Ingested "
	moveq #0,d0
	move.l D_INGN(a6),d1
	bsr pint
	PRINTS <" lines",13>
	jmp ready			; (the program has changed: anything running stops)
.fc:
	ERROR E_FC

; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
; had been typed: a numbered line goes in (replacing one with that number), a number on
; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
; line's end. The variables are cleared (clear_all). A line without a number: a message
; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
; A5 and every register but A6
ingline:
.sp:
	move.b (a2),d0			; leading spaces and tabs
	cmp.b #' ',d0
	beq .sk
	cmp.b #9,d0
	bne .se
.sk:
	addq.l #1,a2
	bra .sp
.se:
	tst.b d0
	beq .r
	cmp.b #13,d0
	beq .r				; a blank line
	cmp.b #10,d0
	beq .r
	; the line, up to its end, into a temporary copy (tabs made spaces)
	move.l a2,a0
	moveq #0,d0
.ll:
	move.b (a0)+,d1
	beq .le
	cmp.b #13,d1
	beq .le
	cmp.b #10,d1
	beq .le
	addq.l #1,d0
	bra .ll
.le:
	move.l d0,d3
	addq.l #1,d0
	cmp.l #65535,d0
	bhi .ls
	bsr talloc			; -> A0
	move.l a0,a5
	move.l a2,a1
	move.l d3,d0
	bra .ce
.cl:
	move.b (a1)+,d1
	cmp.b #9,d1
	bne .cs
	moveq #' ',d1
.cs:
	move.b d1,(a0)+
.ce:
	dbra d0,.cl
	clr.b (a0)
	move.l a1,D_INGP(a6)		; (at the end of this line)
	move.b (a5),d0
	bsr isdigit
	bcs .nonum
	; the same as a line typed in
	bsr linenum
	move.l d0,d7
	bsr skipsp
	lea D_CRUNCH(a6),a1
	bsr crunch
	lea D_CRUNCH(a6),a0
	move.l a1,d6
	sub.l a0,d6
	cmp.l #1,d6
	bne .ins
	moveq #0,d6			; just a number: delete that line
.ins:
	bsr edit_line
	bsr clear_all
	addq.l #1,D_INGN(a6)
	move.l D_INGP(a6),a2
.r:
	rts
.nonum:
	bsr clear_all
	clr.l D_CONTPTR(a6)
	PRINTS "Line "
	moveq #0,d0
	move.l D_INGL(a6),d1
	bsr pint
	PRINTS " of the text has no line number: "
	move.l a5,a0
	bsr puts
	bsr crlf
	ERROR E_SN
.ls:
	ERROR E_LL

; ---------------------------------------------------------------- PACK, UNPACK

; a big endian long at A0 (any address) -> D0, A0 after it
getlong:
	moveq #3,d1
.l:
	lsl.l #8,d0
	move.b (a0)+,d0
	dbra d1,.l
	rts
; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
putlong:
	rol.l #8,d0
	move.b d0,(a1)+
	rol.l #8,d0
	move.b d0,(a1)+
	rol.l #8,d0
	move.b d0,(a1)+
	rol.l #8,d0
	move.b d0,(a1)+
	rts

; the sum of D1 bytes at A0 -> D0
cksum:
	moveq #0,d0
	moveq #0,d2
	tst.l d1
	beq .r
.l:
	move.b (a0)+,d2
	add.l d2,d0
	subq.l #1,d1
	bne .l
.r:
	rts

; print D1 as decimal, then " ($hex)"
pdechex:
	move.l d1,-(sp)
	moveq #0,d0
	bsr pint
	PRINTS " ($"
	move.l (sp)+,d1
	moveq #0,d0
	moveq #1,d2
	bsr hextext
	bsr puts
	moveq #')',d0
	bra putc

; PACK address: the program, packed (see PACKVER) at address
st_pack:
	bsr evaladdr
	move.l d1,a1			; where
	bsr pklen
	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
	move.l a1,d0
	cmp.l #DEF_LOMEM,d0
	bcs .fc
	add.l d4,d0
	cmp.l #BASTOP,d0		; (below the file buffers)
	bhi .fc
	move.l D_HIMEM(a6),d1
	addq.l #1,d1			; the block is [LOMEM, HIMEM+1)
	cmpa.l d1,a1
	bcc .ok				; starts above it
	cmp.l a6,d0
	bhi .fc				; ends inside or above its start
.ok:
	move.l a1,-(sp)
	bsr packto
	move.l (sp)+,d5
	PRINTS "Packed "
	move.l d4,d1
	bsr pdechex
	PRINTS " bytes at $"
	move.l d5,d1
	moveq #0,d0
	moveq #6,d2
	bsr hextext
	bsr puts
	bra crlf
.fc:
	ERROR E_FC
pk_sig:
	dc.b "IMLBPROG"

; the program's lines -> A2, D3.L = their length (with the zero word), D4.L = the length of
; a pack of them. Keeps the rest
pklen:
	lea D_SIZE(a6),a2
	move.l D_PRGEND(a6),d3
	addq.l #2,d3
	sub.l a2,d3
	move.l d3,d4
	add.l #PK_HDR,d4
	rts

; pack the program (A2, D3 from pklen) at A1: the header, then the lines. Keeps D3-D7/A2-A6
packto:
	lea pk_sig(pc),a0
	moveq #7,d0
.s:
	move.b (a0)+,(a1)+
	dbra d0,.s
	move.l #PACKVER,d0
	bsr putlong
	move.l d3,d0
	bsr putlong
	move.l a2,a0
	move.l d3,d1
	bsr cksum
	bsr putlong
	move.l a2,a0			; the lines
	move.l d3,d0
	bra copyb

; UNPACK address: replace the program with the one packed at address (the variables
; are cleared). Everything is checked before the program is touched
st_unpack:
	bsr evaladdr
	move.l d1,a2			; the pack
	move.l #X1CEND,d7		; (it can be anywhere in memory)
	bsr unpackfrom
	PRINTS "Unpacked "
	moveq #0,d0
	move.l d5,d1
	bsr pint
	PRINTS <" lines",13>
	jmp ready

; replace the program with the pack at A2, which can't go past D7 (the variables are
; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
; is touched: Not a packed program, Packed by another BASIC version, Out of memory
unpackfrom:
	move.l a2,d0
	add.l #PK_HDR,d0
	cmp.l d7,d0
	bhi .np
	move.l a2,a0
	lea pk_sig(pc),a1
	moveq #7,d1
.s:
	cmpm.b (a0)+,(a1)+
	bne .np
	dbra d1,.s
	bsr getlong
	subq.l #1,d0			; (1 or 2)
	cmp.l #PACKVER,d0
	bcc .pv
	bsr getlong
	move.l d0,d3			; the lines' length
	bsr getlong
	move.l d0,d4			; their checksum
	; a sensible length that fits (with room to spare) in this block
	cmp.l #2,d3			; (2: an empty program, just the zero word)
	bcs .np
	btst #0,d3
	bne .np
	move.l a2,d0
	add.l #PK_HDR,d0
	add.l d3,d0
	cmp.l d7,d0
	bhi .np
	lea D_SIZE+1024(a6),a0
	add.l d3,a0
	cmpa.l D_MEMTOP(a6),a0
	bcc .om
	lea PK_HDR(a2),a0
	move.l d3,d1
	bsr cksum
	cmp.l d4,d0
	bne .np
	; the lines: each one's length is even and big enough, the numbers go up, the
	; text ends with a zero, and the zero word comes right at the end
	lea PK_HDR(a2),a0		; this line
	lea -2(a0,d3.l),a3		; where the zero word has to be
	moveq #0,d5			; lines
	moveq #0,d6			; the next number has to be at least this
.ln:
	moveq #0,d0
	move.b (a0),d0
	lsl.w #8,d0
	move.b 1(a0),d0			; the length (bytes: A0 can be odd)
	beq .end
	btst #0,d0
	bne .np
	cmp.w #LH+1,d0
	bcs .np
	lea (a0,d0.l),a1		; the next line
	cmpa.l a3,a1
	bhi .np
	move.l a0,-(sp)
	addq.l #LNUM,a0
	move.l d0,-(sp)
	bsr getlong
	move.l d0,d1
	move.l (sp)+,d0
	move.l (sp)+,a0
	cmp.l #DIRECT,d1
	bcc .np
	cmp.l d6,d1
	bcs .np
	move.l d1,d6
	addq.l #1,d6
	tst.b -1(a1)			; the text's zero (or the padding after it)
	beq .zok
	tst.b -2(a1)
	bne .np
.zok:
	addq.l #1,d5
	move.l a1,a0
	bra .ln
.end:
	cmpa.l a3,a0
	bne .np
	; all good: in it goes
	lea PK_HDR(a2),a0
	lea D_SIZE(a6),a1
	move.l d3,d0
	move.l d5,-(sp)
	bsr movebytes
	lea D_SIZE-2(a6),a0
	add.l d3,a0
	move.l a0,D_PRGEND(a6)
	bsr clear_all
	clr.l D_CONTPTR(a6)
	move.l (sp)+,d5
	rts
.np:
	ERROR E_NP
.pv:
	ERROR E_PV
.om:
	ERROR E_OM

; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
bigellipse:
	cmp.l d2,d4
	beq .vl				; no width: a line
	cmp.l d3,d5
	beq .hl				; no height
	movem.l d2-d7,-(sp)
	; the middle and the half sizes
	move.l d2,d1
	bsr bf_ldi
	move.l d4,d1
	bsr bf_argi
	move.b #X,FP_ADD
	bsr bf_half
	lea D_ECX(a6),a3
	bsr bf_st
	move.l 8(sp),d1
	bsr bf_ldi
	move.l (sp),d1
	bsr bf_argi
	move.b #X,FP_SUB
	bsr bf_half
	lea D_EA(a6),a3
	bsr bf_st
	move.l 4(sp),d1
	bsr bf_ldi
	move.l 12(sp),d1
	bsr bf_argi
	move.b #X,FP_ADD
	bsr bf_half
	lea D_ECY(a6),a3
	bsr bf_st
	move.l 12(sp),d1
	bsr bf_ldi
	move.l 4(sp),d1
	bsr bf_argi
	move.b #X,FP_SUB
	bsr bf_half
	lea D_EB(a6),a3
	bsr bf_st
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
	bsr bf_span			; -> D2, D4 (or N set: no span)
	bmi .rn
	move.l 20(sp),d7		; the color
	tst.l 16(sp)			; fill?
	bne .rf
	bsr pset
	exg d2,d4
	bsr pset
	bra .rn
.rf:
	bsr hline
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
	bsr bf_span			; -> D2, D4: the top and bottom
	bmi .cn
	move.l d2,d3
	move.l (sp),d2
	move.l 24(sp),d7
	bsr pset
	move.l d4,d3
	bsr pset
.cn:
	move.l (sp)+,d2
	addq.l #1,d2
	bra .cl
.done:
	movem.l (sp)+,d2-d7
	rts
.vl:
	move.l d2,d4
	bra dline
.hl:
	bra hline

; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
; and middle (A3) and half size (A4) the other way: the two ends of the span across it
; -> D2, D4 (clamped to -1..32767). N set if it doesn't reach that row. keeps D3, D5-D7
bf_span:
	movem.l a1-a4,-(sp)		; middle, half; other middle, other half
	bsr bf_ldi			; ((D1 - middle) / half) ^ 2
	move.l (sp),a0
	bsr bf_arg
	move.b #X,FP_SUB
	move.l 4(sp),a0
	bsr bf_arg
	move.b #X,FP_DIV
	lea FPACC,a0
	bsr bf_arg
	move.b #X,FP_MUL
	lea D_ET(a6),a3
	bsr bf_st
	move.b #X+1,FP_INIT		; 1 - that
	lea D_ET(a6),a0
	bsr bf_arg
	move.b #X,FP_SUB
	move.b #X,FP_CLASS
	btst #1,FPCOND
	bne .none			; negative: the ellipse doesn't reach this far
	move.b #X+1,FP_FUNC		; sqrt * the other half: how far either side
	move.l 12(sp),a0
	bsr bf_arg
	move.b #X,FP_MUL
	lea D_ET(a6),a3
	bsr bf_st
	move.l 8(sp),a0			; other middle - that
	lea FPACC,a3
	bsr fcopy
	lea D_ET(a6),a0
	bsr bf_arg
	move.b #X,FP_SUB
	bsr bf_int
	move.l d1,d2
	move.l 8(sp),a0			; other middle + that
	lea FPACC,a3
	bsr fcopy
	lea D_ET(a6),a0
	bsr bf_arg
	move.b #X,FP_ADD
	bsr bf_int
	move.l d1,d4
	movem.l (sp)+,a1-a4
	moveq #0,d0
	rts
.none:
	movem.l (sp)+,a1-a4
	moveq #-1,d0
	rts

; D1 (32 bits, signed) -> FACC / FARG
bf_ldi:
	move.l d1,-(sp)
	move.l d1,d0
	smi d0
	ext.w d0
	ext.l d0
	move.l (sp)+,d1
	bsr wrfpint
	move.b #X,FP_ILOAD
	rts
bf_argi:
	move.l d1,d0
	smi d0
	ext.w d0
	ext.l d0
	bsr wrfpint
	move.b #XA,FP_ILOAD
	rts
; FARG = the float at A0
bf_arg:
	move.l a3,-(sp)
	lea FPARG,a3
	bsr fcopy
	move.l (sp)+,a3
	rts
; the float at A3 = FACC
bf_st:
	move.l a0,-(sp)
	lea FPACC,a0
	bsr fcopy
	move.l (sp)+,a0
	rts
; FACC = FACC / 2
bf_half:
	move.b #XA+2,FP_INIT
	move.b #X,FP_DIV
	rts
; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
bf_int:
	move.b #X+7,FP_FUNC
	move.b #X,FP_ISAVEC
	bsr rdfpint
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

; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
; letters' pixels are drawn; anything off the screen is left out
st_drawtext:
	moveq #0,d0
	move.w d0,-(sp)			; parentheses?
	bsr peek
	cmp.b #'(',d0
	bne .a
	addq.l #1,a5
	move.w #1,(sp)
.a:
	bsr .coord
	move.l d1,D_GARG(a6)
	EXPECT ','
	bsr .coord
	move.l d1,D_GARG+4(a6)
	EXPECT ','
	bsr evalstr
	move.l D_VA+4(a6),-(sp)		; the text
	move.l D_VA+8(a6),-(sp)
	move.w #2,D_GCNT(a6)
	bsr peek
	cmp.b #',',d0
	bne .nc
	addq.l #1,a5
	bsr .coord
	move.l d1,D_GARG+8(a6)
	move.w #3,D_GCNT(a6)
.nc:
	tst.w 8(sp)
	beq .np
	EXPECT ')'
.np:
	bsr gsetup			; (not a graphics mode: Illegal function call)
	moveq #2,d0
	bsr gcolor			; -> D7
	move.l (sp)+,d4			; characters
	move.l (sp)+,a2
	addq.l #2,sp
	move.l D_GARG(a6),d5		; x
	move.l D_GARG+4(a6),d6		; y
.ch:
	tst.l d4
	beq .r
	subq.l #1,d4
	moveq #0,d0
	move.b (a2)+,d0
	sub.b #32,d0
	bcs .box
	cmp.b #95,d0
	bcs .g
.box:
	moveq #95,d0			; not in the font: a box
.g:
	mulu #10,d0
	lea font,a1
	add.l d0,a1
	moveq #0,d0
	move.b (a1)+,d0			; its width
	move.l d0,-(sp)
	move.l d6,d3			; row by row
	move.w #8,a4
.row:
	moveq #0,d0
	move.b (a1)+,d0
	beq .rn				; nothing on this row
	move.l d0,a3
	move.l d5,d2
.col:
	move.l d2,d0
	sub.l d5,d0
	cmp.l (sp),d0
	bcc .rn
	moveq #7,d1
	sub.l d0,d1			; bit 7 is the left pixel
	move.l a3,d0
	btst d1,d0
	beq .cn
	bsr pset
.cn:
	addq.l #1,d2
	bra .col
.rn:
	addq.l #1,d3
	subq.w #1,a4
	move.w a4,d0
	bpl .row
	move.l (sp)+,d0
	add.l d0,d5			; on to the next letter, a pixel further
	addq.l #1,d5
	bra .ch
.r:
	rts
; a whole number (32 bits) -> D1
.coord:
	bsr evalint
	move.l d1,d2
	smi d2
	ext.w d2
	ext.l d2
	cmp.l d2,d0
	bne fcerr
	rts

; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
; gaps between them; 0 for "")
fn_textwidth:
	bsr pstrarg
	move.l D_VA+4(a6),a2
	move.l D_VA+8(a6),d4
	moveq #0,d1			; the width
	tst.l d4
	beq .r
.l:
	moveq #0,d0
	move.b (a2)+,d0
	sub.b #32,d0
	bcs .box
	cmp.b #95,d0
	bcs .g
.box:
	moveq #95,d0
.g:
	mulu #10,d0
	lea font,a1
	moveq #0,d2
	move.b (a1,d0.l),d2
	add.l d2,d1
	addq.l #1,d1			; and the gap after it
	subq.l #1,d4
	bne .l
	subq.l #1,d1			; (no gap after the last one)
.r:
	moveq #0,d0
	bra setint

; ---------------------------------------------------------------- gradients

; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
st_dither:
	moveq #1,d0
	moveq #1,d1
	bsr gargs
	move.l D_GARG(a6),d0
	cmp.l #2,d0
	bcc .fc
	tst.l d0
	seq D_NODITHER(a6)		; 0: no dither
	rts
.fc:
	ERROR E_FC

; GRADRECTANGLE(x1, y1, x2, y2, start, end, angle)
; GRADCIRCLE(x1, y1, x2, y2, start, end, angle)
; Like FILLRECTANGLE / FILLCIRCLE, blending from the start color to the end color
; (12 bit $RGB, as in the 4096 color modes; the blend is worked out at 8 bits a channel
; and dithered, so it comes out smooth). The angle (0-360 degrees, clockwise like a
; compass) says where the start color is, seen from the middle: 0 = the top, 90 = the
; right edge, 180 = the bottom, 270 = the left; the end color is on the opposite side.
; Only in the 4096 color modes (4-6): in modes 0-2 nothing is drawn
st_gradrect:
	moveq #0,d6
	bra grad
st_gradcircle:
	moveq #1,d6
grad:
	move.w d6,-(sp)
	moveq #0,d0
	move.w d0,-(sp)			; parentheses?
	bsr peek
	cmp.b #'(',d0
	bne .a
	addq.l #1,a5
	move.w #1,(sp)
.a:
	moveq #0,d5			; argument
.al:
	move.w d5,-(sp)
	bsr evalint
	move.w (sp)+,d5
	move.l d1,d2			; it has to fit in 32 bits
	smi d2
	ext.w d2
	ext.l d2
	cmp.l d2,d0
	bne .fc
	cmp.w #4,d5
	bcs .st				; a coordinate (checked by gcoords)
	cmp.l #$10000,d1		; a color: 16 bits, $RGB and the fill bit
	bcc .fc
.st:
	move.w d5,d0
	lsl.w #2,d0
	lea D_GARG(a6),a0
	move.l d1,(a0,d0.w)
	move.w d5,-(sp)
	EXPECT ','
	move.w (sp)+,d5
	addq.w #1,d5
	cmp.w #6,d5
	bcs .al
	; the angle: 0-360
	bsr evalnum
	lea D_VA(a6),a0
	bsr toflt
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X,FP_CLASS
	btst #1,FPCOND
	bne .fc				; negative
	moveq #0,d0
	move.l #360,d1
	bsr wrfpint
	move.b #XA,FP_ILOAD
	move.b #X,FP_CMP
	btst #2,FPCOND
	bne .fc				; over 360
	tst.w (sp)+
	beq .np
	EXPECT ')'
.np:
	bsr gsetup			; (not a graphics mode: Illegal function call)
	move.w (sp)+,d6
	tst.b D_GDEEP(a6)
	beq .r				; modes 0-3: nothing to do
	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
	; fixed point, 4096 = 1
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #XA+16,FP_INIT		; FARG = pi
	move.b #X,FP_MUL
	moveq #0,d0
	move.l #180,d1
	bsr wrfpint
	move.b #XA,FP_ILOAD
	move.b #X,FP_DIV		; radians
	lea FPACC,a0
	lea D_VC+4(a6),a3
	bsr fcopy
	move.b #X,FP_SIN
	bsr .fix
	neg.w d1
	move.w d1,D_GDX(a6)
	lea D_VC+4(a6),a0
	lea FPACC,a3
	bsr fcopy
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
	bsr gorder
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
	bsr fcopy
	movem.l 24(sp),d0-d1
	movem.l 16(sp),d2-d3
	sub.l d3,d1
	subx.l d2,d0
	asr.l #1,d0
	roxr.l #1,d1			; B
	bsr .sq
	lea D_VC+4(a6),a0
	lea FPARG,a3
	bsr fcopy
	move.b #X,FP_ADD
	move.b #X+1,FP_FUNC		; sqrt
	move.b #X+7,FP_FUNC		; rounded
	move.b #X,FP_ISAVEC
	bsr rdfpint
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
	bsr fillrect_core
	bra .done
.c:
	moveq #1,d6
	bsr ellipse_core
.done:
	clr.b D_GRAD(a6)
.r:
	rts
.fc:
	ERROR E_FC
; FACC * 4096, rounded -> D1
.fix:
	moveq #0,d0
	move.l #4096,d1
	bsr wrfpint
	move.b #XA,FP_ILOAD
	move.b #X,FP_MUL
	move.b #X+7,FP_FUNC
	move.b #X,FP_ISAVEC
	bra rdfpint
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
	bsr mul64
	movem.l (sp)+,d2-d3
	rts
; the smaller / larger of D0:D1 and D2:D3 (signed) -> D0:D1
.min64:
	bsr cmp64
	cmp.b #4,d4
	bne .mr
	move.l d2,d0
	move.l d3,d1
.mr:
	rts
.max64:
	bsr cmp64
	cmp.b #2,d4
	bne .mr
	move.l d2,d0
	move.l d3,d1
	rts
; D0:D1 (a 64 bit integer) squared, as a float in FACC
.sq:
	bsr wrfpint
	move.b #X,FP_ILOAD
	lea FPACC,a0
	lea FPARG,a3
	bsr fcopy
	move.b #X,FP_MUL
	rts

; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, bytes swapped). keeps
; everything else
gradpix:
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
fcopy:
	move.l (a0),(a3)
	move.l 4(a0),4(a3)
	move.w 8(a0),8(a3)
	rts

; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
fcheck:
	move.b #X,FP_CLASS
	btst #5,FPCOND
	bne .ov
	btst #4,FPCOND
	bne .fc
	rts
.ov:
	ERROR E_OV
.fc:
	ERROR E_FC

; D0:D1 to FPINT (little endian). keeps all registers
wrfpint:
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
rdfpint:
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
toint:
	cmp.w #T_INT,(a0)
	bne .f
	movem.l 4(a0),d0-d1
	rts
.f:
	cmp.w #T_FLT,(a0)
	bne .tm
	move.l a3,-(sp)
	lea 4(a0),a0
	lea FPACC,a3
	bsr fcopy
	subq.l #4,a0
	move.b #X+7,FP_FUNC		; round
	move.b #X,FP_ISAVEC
	btst #5,FPCOND
	bne .ov
	bsr rdfpint
	move.w #T_INT,(a0)
	movem.l d0-d1,4(a0)
	move.l (sp)+,a3
	rts
.tm:
	ERROR E_TM
.ov:
	ERROR E_OV

; the value at A0 to a float, in place. keeps A0-A2
toflt:
	cmp.w #T_FLT,(a0)
	beq .r
	cmp.w #T_INT,(a0)
	bne .tm
	movem.l d0-d1/a3,-(sp)
	movem.l 4(a0),d0-d1
	bsr wrfpint
	move.b #X,FP_ILOAD
	move.w #T_FLT,(a0)+
	addq.l #2,a0
	lea FPACC,a3
	exg a0,a3
	bsr fcopy
	exg a0,a3
	subq.l #4,a0
	movem.l (sp)+,d0-d1/a3
.r:
	rts
.tm:
	ERROR E_TM

; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
cmp64:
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
mul32lo:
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
umul32:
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
mul64:
	movem.l d2-d7,-(sp)
	move.l d0,d6			; ahi
	move.l d2,d7			; bhi
	move.l d1,d4			; alo
	move.l d3,d5			; blo
	move.l d4,d0
	move.l d5,d1
	bsr umul32
	move.l d0,d2
	move.l d1,d3
	move.l d6,d0
	move.l d5,d1
	bsr mul32lo
	add.l d0,d2
	move.l d4,d0
	move.l d7,d1
	bsr mul32lo
	add.l d0,d2
	move.l d2,d0
	move.l d3,d1
	movem.l (sp)+,d2-d7
	rts

; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
; the sign of the dividend)
divs64:
	movem.l d4-d7,-(sp)
	move.l d2,d4
	or.l d3,d4
	beq .dz
	moveq #0,d6
	tst.l d0
	bpl .p1
	neg.l d1
	negx.l d0
	eori.b #3,d6
.p1:
	tst.l d2
	bpl .p2
	neg.l d3
	negx.l d2
	eori.b #1,d6
.p2:
	moveq #0,d4
	moveq #0,d5
	moveq #63,d7
.l:
	add.l d1,d1
	addx.l d0,d0
	addx.l d5,d5
	addx.l d4,d4
	cmp.l d2,d4
	bhi .sub
	bcs .nx
	cmp.l d3,d5
	bcs .nx
.sub:
	sub.l d3,d5
	subx.l d2,d4
	addq.l #1,d1
.nx:
	dbra d7,.l
	move.l d4,d2
	move.l d5,d3
	btst #0,d6
	beq .q
	neg.l d1
	negx.l d0
.q:
	btst #1,d6
	beq .r
	neg.l d3
	negx.l d2
.r:
	movem.l (sp)+,d4-d7
	rts
.dz:
	ERROR E_DZ

; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D2-D7
itoa:
	movem.l d2-d5/a1,-(sp)
	lea D_NUMBUF+40(a6),a0
	clr.b (a0)
	moveq #0,d5
	tst.l d0
	bpl .p
	neg.l d1
	negx.l d0
	moveq #1,d5
.p:
	movem.l d0-d1,D_WORK(a6)
.l:
	; divide the 4 words at D_WORK by 10
	lea D_WORK(a6),a1
	moveq #0,d2			; remainder
	moveq #3,d3
.d:
	swap d2
	move.w (a1),d2
	divu #10,d2
	move.w d2,(a1)+
	clr.w d2
	swap d2
	dbra d3,.d
	add.b #'0',d2
	move.b d2,-(a0)
	tst.l D_WORK(a6)
	bne .l
	tst.l D_WORK+4(a6)
	bne .l
	tst.l d5
	beq .r
	move.b #'-',-(a0)
.r:
	movem.l (sp)+,d2-d5/a1
	rts

; VA (a number) as text -> A0 (zero terminated), no spaces added
numtext:
	cmp.w #T_INT,D_VA(a6)
	bne .f
	movem.l D_VA+4(a6),d0-d1
	bra itoa
.f:
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X+18,FP_TOA		; 18 significant digits
	lea FPASCII,a1
	lea D_NUMBUF(a6),a0
	moveq #31,d0
.c:
	move.b (a1)+,(a0)+
	dbeq d0,.c
	clr.b (a0)
	lea D_NUMBUF(a6),a0
	cmp.b #'-',(a0)			; -0 is 0
	bne .r
	cmp.b #'0',1(a0)
	bne .r
	tst.b 2(a0)
	bne .r
	addq.l #1,a0
.r:
	rts

; is D0.B a hex digit? -> D0 = its value, carry clear if so
hexval:
	cmp.b #'a',d0
	bcs .u
	sub.b #$20,d0
.u:
	sub.b #'0',d0
	bcs .no
	cmp.b #10,d0
	bcs .ok
	subq.b #7,d0
	cmp.b #10,d0
	bcs .no
	cmp.b #16,d0
	bcc .no
.ok:
	andi.b #$fe,ccr
	rts
.no:
	ori.b #1,ccr
	rts

; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
hexnum:
	moveq #0,d0
	moveq #0,d1
	moveq #0,d2
.l:
	move.b (a0),d3
	exg d0,d3
	bsr hexval
	exg d0,d3
	bcs .e
	addq.l #1,a0
	addq.w #1,d2
	cmp.w #16,d2
	bhi .ov
	moveq #3,d4
.s:
	add.l d1,d1
	addx.l d0,d0
	dbra d4,.s
	or.b d3,d1
	bra .l
.e:
	rts
.ov:
	ERROR E_OV

; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
parsenum:
	cmp.b #'&',(a0)
	bne .h
	move.b 1(a0),d0
	cmp.b #'H',d0
	beq .amp
	cmp.b #'h',d0
	bne .fail
.amp:
	addq.l #2,a0
	bsr hexnum
	tst.w d2
	beq .fail
	bra .int
.h:
	; hex with an h at the end? (it has to start with a digit)
	move.l a0,a1
.hl:
	move.b (a1),d0
	bsr hexval
	bcs .he
	addq.l #1,a1
	bra .hl
.he:
	cmpa.l a0,a1
	beq .dec
	move.b (a1),d0
	cmp.b #'H',d0
	beq .hx
	cmp.b #'h',d0
	bne .dec
.hx:
	bsr hexnum
	addq.l #1,a0			; the h
	bra .int
.dec:
	move.l a0,a2			; start
	moveq #0,d2			; digits
	moveq #0,d3			; float?
.d1:
	move.b (a0),d0
	bsr isdigit
	bcs .pt
	addq.l #1,a0
	addq.w #1,d2
	bra .d1
.pt:
	cmp.b #'.',d0
	bne .ex
	moveq #1,d3
	addq.l #1,a0
.d2:
	move.b (a0),d0
	bsr isdigit
	bcs .ex
	addq.l #1,a0
	addq.w #1,d2
	bra .d2
.ex:
	tst.w d2
	beq .fail
	move.b (a0),d0
	cmp.b #'E',d0
	beq .e1
	cmp.b #'e',d0
	bne .chk
.e1:
	lea 1(a0),a1
	move.b (a1),d0
	cmp.b #'+',d0
	beq .e2
	cmp.b #'-',d0
	bne .e3
.e2:
	addq.l #1,a1
.e3:
	move.b (a1),d0
	bsr isdigit
	bcs .chk			; not an exponent after all
	moveq #1,d3
	move.l a1,a0
.e4:
	move.b (a0),d0
	bsr isdigit
	bcs .chk
	addq.l #1,a0
	bra .e4
.chk:
	tst.w d3
	bne .flt
	cmp.w #19,d2
	bhi .flt
	; an integer of up to 19 digits (too big for 64 bits signed: a float)
	move.l a2,a1
	moveq #0,d0
	moveq #0,d1
.il:
	cmpa.l a0,a1
	bcc .ichk
	moveq #0,d2
	move.b (a1)+,d2
	sub.b #'0',d2
	add.l d1,d1			; *10
	addx.l d0,d0
	move.l d0,d4
	move.l d1,d5
	add.l d1,d1
	addx.l d0,d0
	add.l d1,d1
	addx.l d0,d0
	add.l d5,d1
	addx.l d4,d0
	add.l d2,d1
	moveq #0,d2
	addx.l d2,d0
	bra .il
.ichk:
	tst.l d0
	bmi .flt
.int:
	move.w #T_INT,D_VA(a6)
	movem.l d0-d1,D_VA+4(a6)
	moveq #0,d0
	rts
.flt:
	; the driver reads it
	move.l a0,d0
	sub.l a2,d0
	cmp.l #31,d0
	bhi .fail
	lea FPASCII,a1
	subq.w #1,d0
.fc:
	move.b (a2)+,(a1)+
	dbra d0,.fc
	clr.b (a1)
	move.b #X,FP_FROMA
	btst #6,FPCOND
	bne .fail
	bsr fcheck
	move.l a0,-(sp)
	lea FPACC,a0
	lea D_VA+4(a6),a3
	bsr fcopy
	move.l (sp)+,a0
	move.w #T_FLT,D_VA(a6)
	moveq #0,d0
	rts
.fail:
	moveq #-1,d0
	rts

; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
strnum:
	cmp.l #63,d0
	bls .c
	moveq #63,d0
.c:
	lea D_SCRATCH(a6),a1
	bra .ce
.cl:
	move.b (a0)+,(a1)+
.ce:
	dbra d0,.cl
	clr.b (a1)
	lea D_SCRATCH(a6),a0
	bsr peeka0
	moveq #0,d7			; negative
	cmp.b #'-',d0
	bne .pl
	moveq #1,d7
	bra .sg
.pl:
	cmp.b #'+',d0
	bne .n
.sg:
	addq.l #1,a0
.n:
	move.b (a0),d0
	cmp.b #'.',d0
	beq .p
	cmp.b #'&',d0
	beq .p
	bsr isdigit
	bcs .none
.p:
	move.l d7,-(sp)
	bsr parsenum
	move.l (sp)+,d7
	tst.l d0
	bmi .none
	tst.l d7
	beq .e
	move.l a0,-(sp)
	bsr negva
	move.l (sp)+,a0
.e:
	bsr peeka0
	tst.b d0
	sne d0
	ext.w d0
	ext.l d0
	neg.l d0
	rts
.none:
	move.w #T_INT,D_VA(a6)
	clr.l D_VA+4(a6)
	clr.l D_VA+8(a6)
	moveq #-1,d0
	rts

; ---------------------------------------------------------------- strings

; room for D0 bytes of temporary string -> A0. keeps D0
talloc:
	move.l D_TMPPTR(a6),a0
	move.l d0,d1
	addq.l #1,d1
	and.b #$fe,d1
	suba.l d1,a0
	cmpa.l D_STRTOP(a6),a0
	bcs .om
	move.l a0,D_TMPPTR(a6)
	rts
.om:
	ERROR E_OM

; copy D0 bytes from A0 to A1
copyb:
	tst.l d0
	beq .r
.l:
	move.b (a0)+,(a1)+
	subq.l #1,d0
	bne .l
.r:
	rts

; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
mkstr:
	cmp.l #65535,d0
	bhi .ls
	bsr talloc
	move.w #T_STR,D_VA(a6)
	move.l a0,D_VA+4(a6)
	move.l d0,D_VA+8(a6)
	rts
.ls:
	ERROR E_LS

; VA = VB + VA (strings)
concat:
	move.l D_VB+8(a6),d0
	add.l D_VA+8(a6),d0
	cmp.l #65535,d0
	bhi .ls
	bsr talloc
	move.l a0,a1
	move.l a0,-(sp)
	move.l d0,-(sp)
	move.l D_VB+4(a6),a0
	move.l D_VB+8(a6),d0
	bsr copyb
	move.l D_VA+4(a6),a0
	move.l D_VA+8(a6),d0
	bsr copyb
	move.l (sp)+,D_VA+8(a6)
	move.l (sp)+,D_VA+4(a6)
	move.w #T_STR,D_VA(a6)
	rts
.ls:
	ERROR E_LS

; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
strcmp:
	move.l D_VB+4(a6),a0
	move.l D_VB+8(a6),d0
	move.l D_VA+4(a6),a1
	move.l D_VA+8(a6),d1
	move.l d0,d2
	cmp.l d1,d2
	bls .m
	move.l d1,d2
.m:
	tst.l d2
	beq .len
.l:
	cmpm.b (a1)+,(a0)+
	bcs .lt
	bhi .gt
	subq.l #1,d2
	bne .l
.len:
	cmp.l d1,d0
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

; size of a heap block holding D0 characters -> D1
	macro BLKSIZE
	move.l d0,d1
	addq.l #1,d1
	and.b #$fe,d1
	addq.l #8,d1
	endm

; store the string VA in the descriptor at A1 (a string variable)
strassign:
	move.l D_VA+8(a6),d0
	beq .empty
	BLKSIZE
	move.l D_STRTOP(a6),a0
	lea (a0,d1.l),a2
	cmpa.l D_TMPPTR(a6),a2
	bls .ok
	movem.l d0-d1/a1,-(sp)
	lea D_VA+4(a6),a0
	move.l a0,D_GCROOT(a6)		; the source can move too
	bsr gc
	movem.l (sp)+,d0-d1/a1
	move.l D_STRTOP(a6),a0
	lea (a0,d1.l),a2
	cmpa.l D_TMPPTR(a6),a2
	bhi .om
.ok:
	move.l a2,D_STRTOP(a6)
	move.l a1,(a0)+			; owner
	move.l d0,(a0)+			; length
	move.l a0,a3			; the characters
	movem.l d0/a1/a3,-(sp)
	move.l a0,a1
	move.l D_VA+4(a6),a0
	bsr copyb
	movem.l (sp)+,d0/a1/a3
	bsr freestr
	move.l a3,(a1)
	move.l d0,4(a1)
	rts
.empty:
	bsr freestr
	clr.l (a1)
	clr.l 4(a1)
	rts
.om:
	ERROR E_OM

; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
freestr:
	move.l (a1),d2
	beq .r
	btst #0,d2			; only a heap block can be let go of (a parameter can
	bne .r				; point at program text or a temporary string)
	cmp.l D_STRBOT(a6),d2
	bcs .r
	cmp.l D_STRTOP(a6),d2
	bcc .r
	move.l d2,a2
	subq.l #8,a2
	cmpa.l (a2),a1
	bne .r
	clr.l (a2)
	move.l d0,-(sp)
	move.l 4(a2),d0
	BLKSIZE
	add.l d1,D_GARBAGE(a6)
	move.l (sp)+,d0
.r:
	rts

; garbage collection: slide the live strings in the heap down over the dead ones. A live
; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update
gc:
	movem.l d0-d7/a0-a4,-(sp)
	move.l D_GCFLOOR(a6),d0		; in an FN/PROC call: only what the call made
	bne .fl
	move.l D_STRBOT(a6),d0
.fl:
	move.l d0,a0			; from
	move.l a0,a1			; to
	move.l D_STRTOP(a6),a2
.l:
	cmpa.l a2,a0
	bcc .done
	move.l 4(a0),d0
	BLKSIZE
	move.l (a0),d2			; owner
	beq .dead
	move.l d2,a3
	lea 8(a0),a4
	cmpa.l (a3),a4
	bne .dead
	lea 8(a1),a4
	move.l a4,(a3)			; the owner points at the new place
	move.l D_GCROOT(a6),d2
	beq .mv
	move.l d2,a3
	move.l (a3),d3			; root pointer
	lea 8(a0),a4
	cmp.l a4,d3
	bcs .mv
	add.l d0,a4
	cmp.l a4,d3
	bhi .mv
	add.l a1,d3
	sub.l a0,d3
	move.l d3,(a3)
.mv:
	cmpa.l a0,a1
	beq .same
	move.l d1,d3
	lsr.l #1,d3
	subq.l #1,d3
.c:
	move.w (a0)+,(a1)+
	subq.l #1,d3
	bpl .c
	bra .l
.same:
	adda.l d1,a0
	adda.l d1,a1
	bra .l
.dead:
	adda.l d1,a0
	bra .l
.done:
	move.l a1,D_STRTOP(a6)
	clr.l D_GARBAGE(a6)
	clr.l D_GCROOT(a6)
	movem.l (sp)+,d0-d7/a0-a4
	rts

; ---------------------------------------------------------------- evaluation helpers

evalnum:
	bsr eval
	cmp.w #T_STR,D_VA(a6)
	beq .tm
	rts
.tm:
	ERROR E_TM

evalstr:
	bsr eval
	cmp.w #T_STR,D_VA(a6)
	bne .tm
	rts
.tm:
	ERROR E_TM

; -> D0:D1
evalint:
	bsr evalnum
	lea D_VA(a6),a0
	bra toint

; a 24 bit address -> D1
evaladdr:
	bsr evalint
	tst.l d0
	bne .fc
	cmp.l #$1000000,d1
	bcc .fc
	rts
.fc:
	ERROR E_FC

; 0-255 -> D1
evalbyte:
	bsr evalint
	tst.l d0
	bne .fc
	cmp.l #256,d1
	bcc .fc
	rts
.fc:
	ERROR E_FC

; a condition -> D0 = 0 if false
evaltruth:
	bsr evalnum
	cmp.w #T_INT,D_VA(a6)
	bne .f
	move.l D_VA+4(a6),d0
	or.l D_VA+8(a6),d0
	rts
.f:
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X,FP_CLASS
	moveq #1,d0
	and.b FPCOND,d0
	eor.b #1,d0
	rts

; ( number ) -> VA
pnum:
	EXPECT '('
	bsr evalnum
	EXPECT ')'
	rts

; ( string ) -> VA
pstrarg:
	EXPECT '('
	bsr evalstr
	EXPECT ')'
	rts

; VA = the integer D0:D1
setint:
	move.w #T_INT,D_VA(a6)
	movem.l d0-d1,D_VA+4(a6)
	rts

; ---------------------------------------------------------------- numeric functions

; ( number ) as a float in FACC
pflt:
	bsr pnum
	lea D_VA(a6),a0
	bsr toflt
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bra fcopy

; FACC -> VA, after checking it
fresult:
	bsr fcheck
	lea FPACC,a0
	lea D_VA+4(a6),a3
	bsr fcopy
	move.w #T_FLT,D_VA(a6)
	rts

; FPCOND after FP_CLASS: zero or negative -> Illegal function call (for logs)
	macro POSITIVE
	move.b #X,FP_CLASS
	moveq #3,d0
	and.b FPCOND,d0
	bne fcerr
	endm

fcerr:
	ERROR E_FC

fn_sgn:
	bsr pnum
	cmp.w #T_INT,D_VA(a6)
	bne .f
	movem.l D_VA+4(a6),d0-d1
	tst.l d0
	bmi .neg
	or.l d0,d1
	beq .set
	moveq #1,d1
	bra .set
.f:
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X,FP_CLASS
	moveq #0,d1
	btst #0,FPCOND
	bne .set
	moveq #1,d1
	btst #1,FPCOND
	beq .set
.neg:
	moveq #-1,d1
.set:
	move.l d1,d0
	smi d0
	ext.w d0
	ext.l d0
	bra setint

; INT(number or string): the largest integer not above it. A string that isn't a number is 0
fn_int:
	moveq #X+4,d6			; floor
fn_round:
	EXPECT '('
	bsr eval
	EXPECT ')'
	cmp.w #T_STR,D_VA(a6)
	bne .n
	move.l D_VA+4(a6),a0
	move.l D_VA+8(a6),d0
	move.w d6,-(sp)
	bsr strnum
	move.w (sp)+,d6
	tst.l d0
	beq .n
	moveq #0,d0
	moveq #0,d1
	bra setint
.n:
	cmp.w #T_INT,D_VA(a6)
	beq .r
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b d6,FP_FUNC
	move.b #X,FP_ISAVEC
	btst #5,FPCOND
	bne .ov
	bsr rdfpint
	bra setint
.r:
	rts
.ov:
	ERROR E_OV

fn_fix:
	moveq #X+6,d6			; toward zero
	bra fn_round
fn_cint:
	moveq #X+7,d6			; nearest
	bra fn_round

fn_abs:
	bsr pnum
	cmp.w #T_INT,D_VA(a6)
	bne .f
	tst.l D_VA+4(a6)
	bmi negva
	rts
.f:
	and.b #$7f,D_VA+13(a6)
	rts

fn_sqr:
	bsr pflt
	move.b #X,FP_CLASS
	btst #1,FPCOND
	bne fcerr
	move.b #X+1,FP_FUNC
	bra fresult

fn_log:
	bsr pflt
	POSITIVE
	move.b #X,FP_LN
	bra fresult

fn_log10:
	bsr pflt
	POSITIVE
	move.b #X+0,FP_FUNC
	bra fresult

fn_exp:
	bsr pflt
	move.b #X,FP_EXP
	bra fresult

fn_sin:
	bsr pflt
	move.b #X,FP_SIN
	bra fresult
fn_cos:
	bsr pflt
	move.b #X,FP_COS
	bra fresult
fn_tan:
	bsr pflt
	move.b #X,FP_TAN
	bra fresult
fn_atn:
	bsr pflt
	move.b #X,FP_ATN
	bra fresult
fn_asn:
	bsr pflt
	move.b #X+8,FP_FUNC
	bra fresult
fn_acs:
	bsr pflt
	move.b #X+9,FP_FUNC
	bra fresult

fn_pi:
	move.b #X+16,FP_INIT
	bra fresult

; RND or RND(x): a random number from 0 up to (not including) 1
fn_rnd:
	bsr peek
	cmp.b #'(',d0
	bne .g
	bsr pnum
.g:
	moveq #7,d2
.b:
	move.b d0,IO_RANDBYTE		; makes a new random byte
	lsl.l #8,d1
	move.b IO_RANDBYTE,d1
	exg d0,d1
	dbra d2,.b			; (D0 and D1 swap each time: 8 bytes in all)
	and.l #$3fffffff,d0		; 62 bits
	bsr wrfpint
	move.b #X,FP_ILOAD
	move.l #$40000000,d0		; 2^62
	moveq #0,d1
	bsr wrfpint
	move.b #XA,FP_ILOAD
	move.b #X,FP_DIV
	bra fresult

; ---------------------------------------------------------------- time

; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
st_timeget:
	move.b d0,IO_CLOCK_UPDATE
	rts

; ---------------------------------------------------------------- SLEEP, BEEP

; SLEEP ms: wait ms milliseconds (0 to 2^32 - 1), by the clock; Ctrl-Z stops it. It waits
; up to 30000 ms at a time (clockms counts within a minute)
st_sleep:
	bsr evalint
	tst.l d0
	bne .fc
	movem.l d2-d4,-(sp)
	move.l d1,d3			; D3: the ms left
.chunk:
	tst.l d3
	beq .r
	move.l d3,d2			; D2: this time's
	cmp.l #30000,d2
	bls .c
	move.l #30000,d2
.c:
	sub.l d2,d3
	bsr clockms
	move.l d0,d4			; D4: when it began
.w:
	tst.b IO_KEYQ_SIZE		; Ctrl-Z?
	beq .nb
	move.b #BRKKEY,IO_KEYQ_FIND
	tst.b IO_KEYQ_FOUND
	beq .nb
	movem.l (sp)+,d2-d4
	bra do_break
.nb:
	bsr clockms
	sub.l d4,d0
	bpl .p
	add.l #60000,d0			; (past a minute)
.p:
	cmp.l d2,d0
	bcs .w
	bra .chunk
.r:
	movem.l (sp)+,d2-d4
	rts
.fc:
	ERROR E_FC

; D0 = the time within the minute, in ms, by the clock (keeps every other register)
clockms:
	movem.l d1/a0,-(sp)
	move.b d0,IO_CLOCK_UPDATE
	moveq #0,d0
	move.b IO_CLOCK_SECOND,d0
	mulu #1000,d0
	lea IO_CLOCK_MS,a0
	bsr tword
	add.l d1,d0
	movem.l (sp)+,d1/a0
	rts


; BEEP frequency, ms [, volume [, pan]]: a sine wave of 1-7000 Hz for 0-30000 ms, at a
; volume of 0-65535 (default $B000) and a pan of -32768 (left) to 32767 (right; default
; 0, the middle), on voice 31 (docs/audio.md), then silence. It waits (Ctrl-Z stops it). One cycle of the sine plays over and over:
; the longest of the tables (64 samples ... 4) that the rate (frequency x samples, up to
; 28000 a second) allows
st_beep:
	bsr evalint
	tst.l d0
	bne .fc
	tst.l d1
	beq .fc
	cmp.l #7001,d1
	bcc .fc
	move.l d1,-(sp)			; (the frequency)
	EXPECT ','
	bsr evalint
	tst.l d0
	bne .fc
	cmp.l #30001,d1
	bcc .fc
	move.l d1,-(sp)			; (the time)
	move.l #$b000,-(sp)		; (the volume and the pan, if they aren't given)
	clr.l -(sp)
	bsr peek
	cmp.b #',',d0
	bne .args
	addq.l #1,a5
	bsr evalint			; the volume: 0-65535
	tst.l d0
	bne .fc
	cmp.l #65536,d1
	bcc .fc
	move.l d1,4(sp)
	bsr peek
	cmp.b #',',d0
	bne .args
	addq.l #1,a5
	bsr evalint			; the pan: -32768 to 32767
	tst.l d0
	bne .neg
	cmp.l #32768,d1
	bcc .fc
	bra .pan
.neg:
	addq.l #1,d0			; (negative: D0 is -1, D1 at least -32768)
	bne .fc
	cmp.l #-32768,d1
	blt .fc
.pan:
	move.l d1,(sp)
.args:
	move.l (sp)+,d1			; D7: the volume (high word) and the pan (low)
	move.l (sp)+,d0
	swap d0
	move.w d1,d0
	move.l (sp)+,d3			; D3: the time
	move.l (sp)+,d2			; D2: the frequency
	tst.l d3
	beq .r
	movem.l d4-d7,-(sp)
	move.l d0,d7
	lea beepsine(pc),a0		; the table: 64 samples while they fit
	moveq #64,d4
.t:
	move.l d2,d0
	mulu d4,d0
	cmp.l #28000,d0
	bls .ok
	adda.w d4,a0			; (the next table follows)
	lsr.w #1,d4
	bra .t
.ok:
	tst.b IO_SND_ON			; the sound on, if it isn't (and then the mix / 1:
	bmi .on				; BEEP alone at its full level)
	move.b #$80,IO_SND_ON
	clr.b IO_SND_MIX
.on:
	move.l a0,d1			; start, end, loop start, loop end: the cycle
	moveq #0,d5
	bsr .reg
	add.l d4,d1
	subq.l #1,d1
	moveq #1,d5
	bsr .reg
	move.l a0,d1
	moveq #2,d5
	bsr .reg
	add.l d4,d1
	subq.l #1,d1
	moveq #3,d5
	bsr .reg
	move.l d0,d1			; the rate
	moveq #4,d5
	bsr .reg
	move.l d7,d1			; the volume, the pan, no filter
	clr.w d1
	swap d1
	moveq #5,d5
	bsr .reg
	moveq #0,d1
	move.w d7,d1
	moveq #6,d5
	bsr .reg
	moveq #0,d1
	moveq #7,d5
	bsr .reg
	move.b #BEEPVOICE,IO_SND_TRIGGER
	bsr .now			; wait: D3 ms by the clock
	move.l d0,d6
.w:
	tst.b IO_KEYQ_SIZE		; Ctrl-Z?
	beq .nb
	move.b #BRKKEY,IO_KEYQ_FIND
	tst.b IO_KEYQ_FOUND
	beq .nb
	move.b #BEEPVOICE,IO_SND_OFF
	movem.l (sp)+,d4-d7
	bra do_break
.nb:
	bsr .now
	sub.l d6,d0
	bpl .p
	add.l #60000,d0			; (past a minute)
.p:
	cmp.l d3,d0
	bcs .w
	move.b #BEEPVOICE,IO_SND_OFF
	movem.l (sp)+,d4-d7
.r:
	rts
.fc:
	ERROR E_FC
; register D5 of the voice = D1 (keeps D0-D4)
.reg:
	move.l d1,-(sp)
	move.b d1,IO_SND_REG
	lsr.l #8,d1
	move.b d1,IO_SND_REG+1
	lsr.l #8,d1
	move.b d1,IO_SND_REG+2
	clr.b IO_SND_REG+3
	move.b d5,IO_SND_REG_SELECT
	move.b #BEEPVOICE,IO_SND_REG_WRITE
	move.l (sp)+,d1
	rts
; D0 = the time within the minute, in ms (keeps D1-D7)
.now:
	move.l d1,-(sp)
	move.b d0,IO_CLOCK_UPDATE
	moveq #0,d0
	move.b IO_CLOCK_SECOND,d0
	mulu #1000,d0
	lea IO_CLOCK_MS,a0
	bsr tword
	add.l d1,d0
	move.l (sp)+,d1
	rts

; one cycle of a sine wave (8 bit signed), as 64 samples, then 32, 16, 8 and 4
beepsine:
	; 64 samples
	dc.b $00,$0c,$19,$25,$31,$3c,$47,$51,$5a,$62,$6a,$70,$75,$7a,$7d,$7e
	dc.b $7f,$7e,$7d,$7a,$75,$70,$6a,$62,$5a,$51,$47,$3c,$31,$25,$19,$0c
	dc.b $00,$f4,$e7,$db,$cf,$c4,$b9,$af,$a6,$9e,$96,$90,$8b,$86,$83,$82
	dc.b $81,$82,$83,$86,$8b,$90,$96,$9e,$a6,$af,$b9,$c4,$cf,$db,$e7,$f4
	; 32 samples
	dc.b $00,$19,$31,$47,$5a,$6a,$75,$7d,$7f,$7d,$75,$6a,$5a,$47,$31,$19
	dc.b $00,$e7,$cf,$b9,$a6,$96,$8b,$83,$81,$83,$8b,$96,$a6,$b9,$cf,$e7
	; 16 samples
	dc.b $00,$31,$5a,$75,$7f,$75,$5a,$31,$00,$cf,$a6,$8b,$81,$8b,$a6,$cf
	; 8 samples
	dc.b $00,$5a,$7f,$5a,$00,$a6,$81,$a6
	; 4 samples
	dc.b $00,$7f,$00,$81
	even

; a clock byte at A0 -> VA
tbyte:
	moveq #0,d1
	move.b (a0),d1
	moveq #0,d0
	bra setint
; a 16 bit little endian clock value at A0 -> D1
tword:
	moveq #0,d1
	move.b 1(a0),d1
	lsl.w #8,d1
	move.b (a0),d1
	rts

fn_tyear:
	lea IO_CLOCK_YEAR,a0
	bsr tword
	moveq #0,d0
	bra setint
fn_tms:
	lea IO_CLOCK_MS,a0
	bsr tword
	moveq #0,d0
	bra setint
fn_tmonth:
	lea IO_CLOCK_MONTH,a0
	bra tbyte
fn_tdom:
	lea IO_CLOCK_DOM,a0
	bra tbyte
fn_tdow:
	lea IO_CLOCK_DOW,a0
	bra tbyte
fn_thour:
	lea IO_CLOCK_HOUR,a0
	bra tbyte
fn_tminute:
	lea IO_CLOCK_MINUTE,a0
	bra tbyte
fn_tsecond:
	lea IO_CLOCK_SECOND,a0
	bra tbyte
fn_tepoch:
	lea IO_CLOCK_EPOCH+8,a0		; 8 bytes, little endian
	moveq #3,d2
.h:
	lsl.l #8,d0
	move.b -(a0),d0
	dbra d2,.h
	moveq #3,d2
.l:
	lsl.l #8,d1
	move.b -(a0),d1
	dbra d2,.l
	bra setint

; D1.W as D2 decimal digits (with leading zeros, more digits if it needs them) at A1
tdec:
	movem.l d0-d3/a0,-(sp)
	lea D_WORK+8(a6),a0
	moveq #0,d3			; digits
	and.l #$ffff,d1
.l:
	divu #10,d1
	swap d1
	add.b #'0',d1
	move.b d1,-(a0)
	clr.w d1
	swap d1
	addq.w #1,d3
	tst.w d1
	bne .l
.z:
	cmp.w d2,d3
	bcc .c
	move.b #'0',-(a0)
	addq.w #1,d3
	bra .z
.c:
	move.b (a0)+,(a1)+
	subq.w #1,d3
	bne .c
	movem.l (sp)+,d0-d3/a0
	rts

; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
fn_time:
	lea D_NUMBUF(a6),a1
	lea IO_CLOCK_YEAR,a0
	bsr tword
	moveq #4,d2
	bsr tdec
	move.b #'-',(a1)+
	moveq #0,d1
	move.b IO_CLOCK_MONTH,d1
	addq.w #1,d1
	moveq #2,d2
	bsr tdec
	move.b #'-',(a1)+
	move.b IO_CLOCK_DOM,d1
	bsr tdec
	move.b #'T',(a1)+
	move.b IO_CLOCK_HOUR,d1
	bsr tdec
	move.b #':',(a1)+
	move.b IO_CLOCK_MINUTE,d1
	bsr tdec
	move.b #':',(a1)+
	move.b IO_CLOCK_SECOND,d1
	bsr tdec
	move.b #'.',(a1)+
	lea IO_CLOCK_MS,a0
	bsr tword
	moveq #3,d2
	bsr tdec
	move.l a1,d0
	lea D_NUMBUF(a6),a0
	sub.l a0,d0
	bra copystr

; RNDBYTE or RNDBYTE(): a random byte, 0-255
fn_rndbyte:
	bsr peek
	cmp.b #'(',d0
	bne .g
	addq.l #1,a5
	EXPECT ')'
.g:
	move.b d0,IO_RANDBYTE
	moveq #0,d1
	move.b IO_RANDBYTE,d1
	moveq #0,d0
	bra setint

; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
fn_irnd:
	bsr pnum
	lea D_VA(a6),a0
	bsr toint
	tst.l d0
	bmi fcerr
	bne .ok
	tst.l d1
	beq fcerr
.ok:
	move.l d0,d2			; the limit
	move.l d1,d3
	moveq #7,d4			; 64 random bits, top bit cleared (so it's positive)
.b:
	move.b d0,IO_RANDBYTE
	lsl.l #8,d0
	move.l d1,d5
	rol.l #8,d5
	move.b d5,d0
	lsl.l #8,d1
	move.b IO_RANDBYTE,d1
	dbra d4,.b
	bclr #31,d0
	bsr divs64			; the remainder
	move.l d2,d0
	move.l d3,d1
	bra setint

; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
fn_root:
	EXPECT '('
	bsr evalnum
	lea D_VA(a6),a0
	bsr toflt
	PUSHVA
	EXPECT ','
	bsr evalnum
	EXPECT ')'
	POPVB				; VB = x, VA = n
	lea D_VA(a6),a0
	bsr toflt
	; VC = 1/n
	lea D_VA+4(a6),a0
	lea FPARG,a3
	bsr fcopy
	move.b #XA,FP_CLASS
	btst #0,FPCOND
	bne fcerr			; n = 0
	move.b #X+1,FP_INIT
	move.b #X,FP_DIV
	lea FPACC,a0
	lea D_VC+4(a6),a3
	bsr fcopy
	moveq #0,d7			; negate the result?
	lea D_VB+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X,FP_CLASS
	btst #1,FPCOND
	beq .pos
	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X+7,FP_FUNC
	lea FPACC,a0
	lea FPARG,a3
	bsr fcopy
	lea D_VA+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X,FP_CMP
	btst #0,FPCOND
	beq fcerr			; not an integer
	lea D_VA(a6),a0
	bsr toint
	btst #0,d1
	beq fcerr			; even
	lea D_VB+4(a6),a0
	lea FPACC,a3
	bsr fcopy
	move.b #X+2,FP_FUNC		; |x|
	moveq #1,d7
.pos:
	lea D_VC+4(a6),a0
	lea FPARG,a3
	bsr fcopy
	move.b #X,FP_POW
	tst.l d7
	beq fresult
	move.b #X+3,FP_FUNC		; negate
	bra fresult

fn_peek:
	EXPECT '('
	bsr evaladdr
	EXPECT ')'
	move.l d1,a0
	moveq #0,d1
	move.b (a0),d1
	moveq #0,d0
	bra setint

; FRE(x): BASIC's free memory; FRE(1)-FRE(5): the sprite area and the assets (spfre)
fn_fre:
	bsr pnum0
	cmp.w #T_STR,D_VA(a6)
	beq .b
	lea D_VA(a6),a0
	bsr toint
	tst.l d0
	bne .b
	subq.l #1,d1
	cmp.l #5,d1
	bcc .b
	addq.l #1,d1
	jsr spfre
	bra setint
.b:
	bsr fre
	bra setint

; ( anything ), ignored
pnum0:
	EXPECT '('
	bsr eval
	EXPECT ')'
	rts

fn_pos:
	bsr pnum0
	moveq #0,d1
	move.b IO_CON_CURSORH,d1	; 0 = the first column, like LOCATE
	moveq #0,d0
	bra setint

fn_lomem:
	move.l a6,d1
	moveq #0,d0
	bra setint
fn_himem:
	move.l D_HIMEM(a6),d1
	moveq #0,d0
	bra setint

; ---------------------------------------------------------------- CALL

; CALL address [, D0 [, D1 ...]]    (a statement)
; CALL(address [, D0 ...])          (a function: the value of D0 when it returns)
docall:
	moveq #0,d5
	bra callcore
fn_call:
	EXPECT '('
	moveq #1,d5
callcore:
	lea -44(sp),sp			; D0-D7, the address, the count, the form
	move.l sp,a0
	moveq #9,d0
.z:
	clr.l (a0)+
	dbra d0,.z
	move.w d5,40(sp)
	bsr evaladdr
	move.l d1,32(sp)
.l:
	bsr peek
	cmp.b #',',d0
	bne .e
	addq.l #1,a5
	bsr evalint
	move.l 36(sp),d0
	cmp.l #8,d0
	bcc fcerr
	lsl.l #2,d0
	move.l d1,(sp,d0.w)
	addq.l #1,36(sp)
	bra .l
.e:
	tst.w 40(sp)
	beq .go
	EXPECT ')'
.go:
	move.l 32(sp),a0
	movem.l (sp),d0-d7
	movem.l a5-a6,-(sp)
	jsr (a0)
	movem.l (sp)+,a5-a6
	lea 44(sp),sp
	move.l d0,d1
	smi d0
	ext.w d0
	ext.l d0
	bra setint

; ---------------------------------------------------------------- string functions

fn_len:
	bsr pstrarg
	move.l D_VA+8(a6),d1
	moveq #0,d0
	bra setint

fn_asc:
	bsr pstrarg
	tst.l D_VA+8(a6)
	beq fcerr
	move.l D_VA+4(a6),a0
	moveq #0,d1
	move.b (a0),d1
	moveq #0,d0
	bra setint

; VAL(string): the number at the start of it (0 if none)
fn_val:
	bsr pstrarg
	move.l D_VA+4(a6),a0
	move.l D_VA+8(a6),d0
	bra strnum

fn_chr:
	bsr pnum
	lea D_VA(a6),a0
	bsr toint
	tst.l d0
	bne fcerr
	cmp.l #256,d1
	bcc fcerr
	move.l d1,d2
	moveq #1,d0
	bsr mkstr
	move.b d2,(a0)
	rts

fn_str:
	bsr pnum
	bsr numtext
	moveq #0,d2			; add a space?
	cmp.b #'-',(a0)
	beq .l
	moveq #1,d2
.l:
	move.l a0,a2
	moveq #0,d0
.n:
	tst.b (a2)+
	beq .m
	addq.l #1,d0
	bra .n
.m:
	add.l d2,d0
	move.l a0,a2
	bsr mkstr
	tst.l d2
	beq .c
	move.b #' ',(a0)+
.c:
	move.b (a2)+,d0			; (not the zero: the string has no room for it)
	beq .e
	move.b d0,(a0)+
	bra .c
.e:
	rts

; ( string , n ) -> VA = the string, D1 = n (0-65535)
strn:
	EXPECT '('
	bsr evalstr
	PUSHVA
	EXPECT ','
	bsr evalint
	tst.l d0
	bne fcerr
	cmp.l #65536,d1
	bcc fcerr
	move.l d1,-(sp)
	EXPECT ')'
	move.l (sp)+,d5
	POPVB
	movem.l D_VB(a6),d0-d3
	movem.l d0-d3,D_VA(a6)
	move.l d5,d1
	rts

fn_left:
	bsr strn
	cmp.l D_VA+8(a6),d1
	bcc .r
	move.l d1,D_VA+8(a6)
.r:
	rts

fn_right:
	bsr strn
	move.l D_VA+8(a6),d0
	cmp.l d0,d1
	bcc .r
	sub.l d1,d0
	add.l d0,D_VA+4(a6)
	move.l d1,D_VA+8(a6)
.r:
	rts

; MID$(string, start [, length])
fn_mid:
	EXPECT '('
	bsr evalstr
	PUSHVA
	EXPECT ','
	bsr evalint
	tst.l d0
	bne fcerr
	tst.l d1
	beq fcerr
	cmp.l #65536,d1
	bcc fcerr
	move.l d1,-(sp)
	move.l #65535,d1		; the length if none is given
	bsr peek
	cmp.b #',',d0
	bne .nl
	addq.l #1,a5
	bsr evalint
	tst.l d0
	bne fcerr
	cmp.l #65536,d1
	bcc fcerr
.nl:
	move.l d1,-(sp)
	EXPECT ')'
	move.l (sp)+,d5			; length
	move.l (sp)+,d6			; start
	POPVB
	movem.l D_VB(a6),d1-d4
	movem.l d1-d4,D_VA(a6)
	move.l d5,d2
	move.l d6,d1
	move.l D_VA+8(a6),d0
	subq.l #1,d1
	cmp.l d0,d1
	bcs .in
	clr.l D_VA+8(a6)		; past the end
	rts
.in:
	add.l d1,D_VA+4(a6)
	sub.l d1,d0			; what's left
	cmp.l d0,d2
	bcc .all
	move.l d2,d0
.all:
	move.l d0,D_VA+8(a6)
	rts

; D0:D1 as hex digits (at least D2 of them) -> A0 text, D0 length
hextext:
	lea D_NUMBUF+40(a6),a0
	clr.b (a0)
	moveq #0,d3
.l:
	move.l d1,d4
	and.w #15,d4
	move.b .dig(pc,d4.w),-(a0)
	addq.w #1,d3
	moveq #3,d4
.s:
	lsr.l #1,d0
	roxr.l #1,d1
	dbra d4,.s
	cmp.w d2,d3
	bcs .l
	move.l d0,d4
	or.l d1,d4
	bne .l
	moveq #0,d0
	move.w d3,d0
	rts
.dig:
	dc.b "0123456789ABCDEF"

; VA = a temporary copy of D0 bytes at A0
copystr:
	move.l a0,a2
	bsr mkstr
	move.l a0,a1
	move.l a2,a0
	bra copyb

; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
fn_hex:
	bsr pnum
	lea D_VA(a6),a0
	bsr toint
	moveq #1,d2
	bsr hextext
	bra copystr

; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
; else that isn't hex gives 0
fn_dec:
	bsr pstrarg
	move.l D_VA+4(a6),a0
	move.l D_VA+8(a6),d0
	cmp.l #63,d0
	bls .c
	moveq #63,d0
.c:
	lea D_SCRATCH(a6),a1
	bra .ce
.cl:
	move.b (a0)+,(a1)+
.ce:
	dbra d0,.cl
	clr.b (a1)
	lea D_SCRATCH(a6),a0
	bsr peeka0
	cmp.b #'$',d0
	beq .p1
	cmp.b #'&',d0
	beq .amp
	cmp.b #'0',d0
	bne .num
	move.b 1(a0),d0
	cmp.b #'x',d0
	beq .p2
	cmp.b #'X',d0
	beq .p2
	bra .num
.amp:
	move.b 1(a0),d0
	cmp.b #'H',d0
	beq .p2
	cmp.b #'h',d0
	bne .zero
.p2:
	addq.l #1,a0
.p1:
	addq.l #1,a0
.num:
	bsr hexnum
	tst.w d2
	beq .zero
	move.b (a0),d2
	cmp.b #'h',d2
	beq .h
	cmp.b #'H',d2
	bne .e
.h:
	addq.l #1,a0
.e:
	movem.l d0-d1,-(sp)
	bsr peeka0
	movem.l (sp)+,d0-d1
	tst.b (a0)
	bne .zero
	bra setint
.zero:
	moveq #0,d0
	moveq #0,d1
	bra setint

; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
fn_instr:
	EXPECT '('
	moveq #1,d1
	move.l d1,-(sp)			; start
	bsr eval
	cmp.w #T_STR,D_VA(a6)
	beq .s
	lea D_VA(a6),a0
	bsr toint
	tst.l d0
	bne fcerr
	tst.l d1
	beq fcerr
	move.l d1,(sp)
	EXPECT ','
	bsr evalstr
.s:
	PUSHVA
	EXPECT ','
	bsr evalstr
	EXPECT ')'
	POPVB
	move.l (sp)+,d5			; start
	move.l D_VB+4(a6),a0		; string
	move.l D_VB+8(a6),d0
	move.l D_VA+4(a6),a1		; find
	move.l D_VA+8(a6),d1
	move.l d0,d2
	sub.l d1,d2			; last place it could start (0 based)
	bcs .no
	move.l d5,d3
	subq.l #1,d3			; place (0 based)
.l:
	cmp.l d2,d3
	bhi .no
	lea (a0,d3.l),a2
	move.l a1,a3
	move.l d1,d4
	beq .yes
.c:
	cmpm.b (a3)+,(a2)+
	bne .n
	subq.l #1,d4
	bne .c
.yes:
	move.l d3,d1
	addq.l #1,d1
	moveq #0,d0
	bra setint
.n:
	addq.l #1,d3
	bra .l
.no:
	moveq #0,d0
	moveq #0,d1
	bra setint

; STRING$(n, character code or string)
fn_string:
	EXPECT '('
	bsr evalint
	tst.l d0
	bne fcerr
	cmp.l #65536,d1
	bcc fcerr
	move.l d1,-(sp)
	EXPECT ','
	bsr eval
	EXPECT ')'
	cmp.w #T_STR,D_VA(a6)
	bne .n
	tst.l D_VA+8(a6)
	beq fcerr
	move.l D_VA+4(a6),a0
	moveq #0,d2
	move.b (a0),d2
	bra .m
.n:
	lea D_VA(a6),a0
	bsr toint
	tst.l d0
	bne fcerr
	cmp.l #256,d1
	bcc fcerr
	move.l d1,d2
.m:
	move.l (sp)+,d0
fillstr:
	bsr mkstr
	tst.l d0
	beq .r
.f:
	move.b d2,(a0)+
	subq.l #1,d0
	bne .f
.r:
	rts

fn_space:
	bsr pnum
	lea D_VA(a6),a0
	bsr toint
	tst.l d0
	bne fcerr
	cmp.l #65536,d1
	bcc fcerr
	move.l d1,d0
	moveq #' ',d2
	bra fillstr

fn_ucase:
	moveq #0,d5
	bra casestr
fn_lcase:
	moveq #1,d5
casestr:
	bsr pstrarg
	move.l D_VA+4(a6),a0
	move.l D_VA+8(a6),d0
	move.l a0,a2
	bsr mkstr
	tst.l d0
	beq .r
.l:
	move.b (a2)+,d1
	tst.b d5
	bne .lo
	cmp.b #'a',d1
	bcs .s
	cmp.b #'z'+1,d1
	bcc .s
	sub.b #$20,d1
	bra .s
.lo:
	cmp.b #'A',d1
	bcs .s
	cmp.b #'Z'+1,d1
	bcc .s
	add.b #$20,d1
.s:
	move.b d1,(a0)+
	subq.l #1,d0
	bne .l
.r:
	rts

; INKEY$: the key waiting, or "" if there's none
fn_inkey:
	moveq #0,d0
	tst.b IO_KEYQ_SIZE
	beq mkstr
	move.b IO_KEYQ_WAITING,d2
	move.b d0,IO_KEYQ_DEQUEUE
	moveq #1,d0
	bsr mkstr
	move.b d2,(a0)
	rts

; ---------------------------------------------------------------- files

; BASIC's files (docs/mli.md): numbers 1-8, each with a 1024 byte I/O buffer at
; MLI_FBUFS + (n-1)*1024. Routines work with "the file index" n-1 (0-7) in D3, which indexes
; D_FREF (the ProDOS ref_num, 0 = not open), D_FMODE (1 INPUT, 2 OUTPUT/APPEND; bit 7: the
; last line read ended with a CR) and D_FCOL (the column PRINT # is at). MLI parameter tables
; are made on the stack (byte by byte: their fields are at odd offsets). ProDOS errors become
; BASIC errors through ferr. Text files are TXT ($04) with lines ending in a CR (13);
; reading also takes a LF as a line end, and a CR then a LF as one.

; the file statements, from TX_OPEN on
fsttab:
	dc.l st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
	dc.l st_mkdir,st_rmdir

; call the MLI: D0.B = the call number, A0 = the parameter table -> D0.L = the ProDOS
; error, Z set if none. Keeps every other register
mli:
	movem.l d6/a6,-(sp)
	move.b d0,d6
	move.l a0,a6
	jsr MLI_ENTRY
	movem.l (sp)+,d6/a6
	tst.b d0
	rts

; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
; a reset). Keeps all but D0
mliclose0:
	move.l a0,-(sp)
	clr.w -(sp)
	move.b #1,(sp)			; +0 1, +1 ref_num 0
	move.l sp,a0
	move.b #$cc,d0
	bsr mli
	addq.l #2,sp
	move.l (sp)+,a0
	rts

; store D0.L as a 3 byte little endian pointer at A1 (a parameter table field). Keeps all
put24:
	move.l d0,-(sp)
	move.b d0,(a1)
	lsr.l #8,d0
	move.b d0,1(a1)
	lsr.l #8,d0
	move.b d0,2(a1)
	move.l (sp)+,d0
	rts

; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
ferr:
	lea .tab(pc),a0
.l:
	move.b (a0)+,d1
	beq .io
	cmp.b d1,d0
	beq .f
	addq.l #1,a0
	bra .l
.f:
	moveq #0,d0
	move.b (a0),d0
	jmp error
.io:
	moveq #E_IO,d0			; $27, $52 and anything else
	jmp error
.tab:
	dc.b $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
	dc.b $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
	dc.b 0
	even

; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
; 1-8. Keeps all but D3
fnum:
	tst.l d0
	bne .bn
	move.l d1,d3
	subq.l #1,d3
	cmp.l #8,d3
	bcc .bn
	rts
.bn:
	ERROR E_BN

; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
; D2.L = its mode (1 INPUT, 2 OUTPUT)
fileno:
	bsr peek
	cmp.b #'#',d0
	bne .n
	addq.l #1,a5
.n:
	bsr evalint
	bsr fnum
	; fall into fmode

; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
; Keeps all but D2/A0
fmode:
	lea D_FREF(a6),a0
	tst.b (a0,d3.w)
	beq .bn
	lea D_FMODE(a6),a0
	moveq #3,d2
	and.b (a0,d3.w),d2
	rts
.bn:
	ERROR E_BN

; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
pfile:
	clr.b D_FOUT(a6)
	bsr peek
	cmp.b #'#',d0
	bne .r
	bsr fileno
	cmp.b #2,d2
	bne .bm
	addq.b #1,d3
	move.b d3,D_FOUT(a6)
	bsr peek			; a comma, or nothing (PRINT #1: a new line)
	beq .r
	cmp.b #':',d0
	beq .r
	cmp.b #TK_ELSE,d0
	beq .r
	EXPECT ','
.r:
	rts
.bm:
	ERROR E_BM

; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
outcol:
	moveq #0,d0
	move.b D_FOUT(a6),d0
	beq .s
	move.l a0,-(sp)
	lea D_FCOL-1(a6),a0
	move.b (a0,d0.w),d0
	move.l (sp)+,a0
	rts
.s:
	move.b IO_CON_CURSORH,d0
	rts

; is the word at A0 (upper case, zero terminated) next at A5 (after spaces), as a whole
; word? If so A5 goes past it and Z is set (D0 = 0), else Z is clear. For AS, OUTPUT and
; APPEND, which aren't keywords. Keeps D1-D7/A1-A4
isword:
	bsr peek
	move.l a1,-(sp)
	move.l a5,a1
.l:
	move.b (a0)+,d0
	beq .e
	cmp.b (a1)+,d0
	beq .l
	bra .no
.e:
	move.b (a1),d0			; it mustn't go on as a longer name
	bsr islabel
	bcc .no
	cmp.b #'$',d0
	beq .no
	cmp.b #'%',d0
	beq .no
	cmp.b #'&',d0
	beq .no
	move.l a1,a5
	move.l (sp)+,a1
	moveq #0,d0
	rts
.no:
	move.l (sp)+,a1
	moveq #1,d0
	rts

w_as:
	dc.b "AS",0
w_output:
	dc.b "OUTPUT",0
w_append:
	dc.b "APPEND",0
	even

; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
; A1 (65 bytes). Keeps A1
getpath:
	move.l a1,-(sp)
	bsr evalstr
	move.l (sp)+,a1
	move.l D_VA+8(a6),d0
	cmp.l #64,d0
	bhi .nm
	move.b d0,(a1)
	move.l D_VA+4(a6),a0
	lea 1(a1),a2
	bra .e
.l:
	move.b (a0)+,(a2)+
.e:
	dbra d0,.l
	rts
.nm:
	ERROR E_NM

; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = the next character
stmtend:
	bsr peek
	beq .r
	cmp.b #':',d0
	beq .r
	cmp.b #TK_ELSE,d0
.r:
	rts

; MLI call D0.B with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
; ProDOS error, Z set if none. Keeps all but D0-D1
fcall2:
	movem.l d2/a0-a1,-(sp)
	subq.l #6,sp
	move.b d0,d2
	move.b #2,(sp)
	lea D_FREF(a6),a0
	move.b (a0,d3.w),1(sp)
	move.l d1,d0
	lea 2(sp),a1
	bsr put24
	move.l sp,a0
	move.b d2,d0
	bsr mli
	moveq #0,d1
	move.b 4(sp),d1
	lsl.l #8,d1
	move.b 3(sp),d1
	lsl.l #8,d1
	move.b 2(sp),d1
	addq.l #6,sp
	movem.l (sp)+,d2/a0-a1
	tst.b d0
	rts

; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
; a directory), access $C3, dated now; A0 = room for the 13 byte table -> D0.B = the ProDOS
; error, Z set if none. Keeps all but D0
create:
	move.l a1,-(sp)
	move.b #7,(a0)
	move.l a1,d0
	lea 1(a0),a1
	bsr put24
	move.b #$c3,4(a0)
	move.b d1,5(a0)
	clr.b 6(a0)
	clr.b 7(a0)
	move.b d2,8(a0)
	clr.b 9(a0)
	clr.b 10(a0)
	clr.b 11(a0)
	clr.b 12(a0)
	move.b #$c0,d0
	bsr mli
	move.l (sp)+,a1
	tst.b d0
	rts

; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
; is free afterwards even if the CLOSE failed. Keeps all but D0
closef:
	movem.l d1/a0,-(sp)
	lea D_FREF(a6),a0
	moveq #0,d0
	move.b (a0,d3.w),d1
	beq .r
	clr.b (a0,d3.w)
	lea D_FMODE(a6),a0
	clr.b (a0,d3.w)
	subq.l #2,sp
	move.b #1,(sp)
	move.b d1,1(sp)
	move.l sp,a0
	move.b #$cc,d0
	bsr mli
	addq.l #2,sp
.r:
	movem.l (sp)+,d1/a0
	tst.b d0
	rts

; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
; Keeps all registers
closeall:
	movem.l d0/d3,-(sp)
	clr.b D_FOUT(a6)
	moveq #7,d3
.l:
	bsr closef
	dbra d3,.l
	movem.l (sp)+,d0/d3
	rts

; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
fwrite:
	movem.l d1-d4/a0-a1,-(sp)
	lea -10(sp),sp			; the WRITE table
.l:
	tst.l d2
	beq .x
	move.l d2,d4			; at most 32K at a time
	cmp.l #$8000,d4
	bls .c
	move.l #$8000,d4
.c:
	move.b #4,(sp)
	lea D_FREF(a6),a1
	move.b (a1,d3.w),1(sp)
	move.l a0,d0
	lea 2(sp),a1
	bsr put24
	move.b d4,5(sp)
	move.w d4,d0
	lsr.w #8,d0
	move.b d0,6(sp)
	move.l a0,a1			; the data
	move.l sp,a0
	move.b #$cb,d0
	bsr mli
	bne ferr
	lea D_FCOL(a6),a0		; the column
	move.b (a0,d3.w),d1
	move.l d4,d0
	subq.l #1,d0
.cl:
	cmp.b #13,(a1)+
	bne .cn
	moveq #0,d1
	bra .ce
.cn:
	cmp.b #$ff,d1
	beq .ce
	addq.b #1,d1
.ce:
	subq.l #1,d0
	bpl .cl
	move.b d1,(a0,d3.w)
	move.l a1,a0
	sub.l d4,d2
	bra .l
.x:
	lea 10(sp),sp
	movem.l (sp)+,d1-d4/a0-a1
	rts

; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
; Keeps all but D0-D1
fback:
	move.l d0,-(sp)
	move.b #$cf,d0			; GET_MARK
	bsr fcall2
	bne .r
	sub.l (sp),d1
	move.b #$ce,d0			; SET_MARK
	bsr fcall2
	bne .r
	move.l a0,-(sp)
	lea D_FMODE(a6),a0
	bclr #7,(a0,d3.w)
	move.l (sp)+,a0
	moveq #0,d0
.r:
	addq.l #4,sp
	tst.b d0
	rts

; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
frdline:
	movem.l d3-d7/a1-a4,-(sp)
	lea -10(sp),sp			; the READ table
	move.l #256,d5			; the buffer's size
	move.l d5,d0
	addq.l #1,d0
	bsr talloc
	move.l a0,a4
	moveq #0,d4			; the bytes in it
.rd:
	move.b #4,(sp)
	lea D_FREF(a6),a1
	move.b (a1,d3.w),1(sp)
	lea (a4,d4.l),a0
	move.l a0,d0
	lea 2(sp),a1
	bsr put24
	move.l d5,d7
	sub.l d4,d7			; the request
	move.b d7,5(sp)
	move.w d7,d0
	lsr.w #8,d0
	move.b d0,6(sp)
	move.l sp,a0
	move.b #$ca,d0
	bsr mli
	beq .got
	cmp.b #$4c,d0
	bne ferr
	moveq #0,d2			; the end of the file
	tst.l d4
	bne .fin
	lea 10(sp),sp			; nothing at all
	movem.l (sp)+,d3-d7/a1-a4
	moveq #0,d1
	ori.b #1,ccr
	rts
.got:
	moveq #0,d6
	move.b 8(sp),d6
	lsl.w #8,d6
	move.b 7(sp),d6			; the bytes read
	lea D_FMODE(a6),a1
	bclr #7,(a1,d3.w)
	beq .nsk
	cmp.b #10,(a4)			; the LF of a CR LF: drop it
	bne .nsk
	subq.l #1,d6
	subq.l #1,d7
	lea 1(a4),a0
	move.l a4,a1
	move.l d6,d0
	bsr copyb
	tst.l d6
	beq .rd
.nsk:
	lea (a4,d4.l),a0		; a LF in what was read?
	moveq #0,d0
.lf:
	cmp.l d6,d0
	bcc .nolf
	cmp.b #10,(a0,d0.l)
	beq .islf
	addq.l #1,d0
	bra .lf
.islf:
	add.l d0,d4			; the line ends there
	sub.l d0,d6
	subq.l #1,d6			; the bytes read after the LF: go back
	beq .one
	move.l d6,d0
	bsr fback
	bne ferr
.one:
	moveq #1,d2
	bra .fin
.nolf:
	tst.l d6
	beq .short
	cmp.b #13,-1(a0,d6.l)
	bne .nocr
	add.l d6,d4			; a CR (the NEWLINE stop)
	subq.l #1,d4
	lea D_FMODE(a6),a1
	bset #7,(a1,d3.w)
	moveq #1,d2
	bra .fin
.nocr:
	add.l d6,d4
	cmp.l d7,d6
	bcs .short			; less than asked for: the end of the file
	cmp.l #65535,d5			; the buffer is full: twice the size
	bcc .ls
	add.l d5,d5
	cmp.l #65535,d5
	bls .g
	move.l #65535,d5
.g:
	move.l d5,d0
	addq.l #1,d0
	bsr talloc
	move.l a0,a1
	move.l a4,a0
	move.l a1,a4
	move.l d4,d0
	bsr copyb
	bra .rd
.short:
	moveq #0,d2
.fin:
	clr.b (a4,d4.l)
	move.l a4,a0
	move.l d4,d1
	lea 10(sp),sp
	movem.l (sp)+,d3-d7/a1-a4
	andi.b #$fe,ccr
	rts
.ls:
	ERROR E_LS

; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
;   APPEND: made if it isn't, written at its end
st_open:
	lea -80(sp),sp			; 0: the path (65), 66: the parameter table (13)
	move.l sp,a1
	bsr getpath
	move.b #TK_FOR,d0
	bsr expect
	moveq #1,d4			; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
	bsr peek
	cmp.b #TK_INPUT,d0
	bne .o
	addq.l #1,a5
	bra .as
.o:
	moveq #2,d4
	lea w_output(pc),a0
	bsr isword
	beq .as
	moveq #3,d4
	lea w_append(pc),a0
	bsr isword
	bne .sn
.as:
	lea w_as(pc),a0
	bsr isword
	bne .sn
	move.l d4,-(sp)
	bsr peek
	cmp.b #'#',d0
	bne .n
	addq.l #1,a5
.n:
	bsr evalint
	bsr fnum
	move.l (sp)+,d4
	lea D_FREF(a6),a0
	tst.b (a0,d3.w)
	bne .ao
	cmp.w #1,d4
	beq .open
	lea 66(sp),a0			; OUTPUT, APPEND: make it if it isn't there
	move.l sp,a1
	moveq #$04,d1			; TXT
	moveq #$01,d2
	bsr create
	beq .open
	cmp.b #$47,d0			; (it's there already)
	bne ferr
.open:
	lea 66(sp),a1
	move.b #3,(a1)+
	move.l sp,d0
	bsr put24			; +1 the path
	addq.l #3,a1
	move.l d3,d0
	moveq #10,d1
	lsl.l d1,d0
	add.l #MLI_FBUFS,d0
	bsr put24			; +4 the I/O buffer
	lea 66(sp),a0
	move.b #$c8,d0
	bsr mli
	bne ferr
	moveq #0,d5
	move.b 7(a0),d5			; +7 the ref_num
	lea D_FREF(a6),a0
	move.b d5,(a0,d3.w)
	lea D_FCOL(a6),a0
	clr.b (a0,d3.w)
	lea D_FMODE(a6),a0
	move.b #2,(a0,d3.w)
	cmp.w #1,d4
	bne .w
	move.b #1,(a0,d3.w)
	lea 66(sp),a0			; INPUT: NEWLINE on, at a CR
	move.b #3,(a0)
	move.b d5,1(a0)
	st 2(a0)
	move.b #13,3(a0)
	move.b #$c9,d0
	bsr mli
	bne .cerr
	bra .done
.w:
	moveq #0,d1
	move.b #$d0,d0			; OUTPUT: SET_EOF 0
	cmp.w #2,d4
	beq .set
	move.b #$d1,d0			; APPEND: GET_EOF, then SET_MARK there
	bsr fcall2
	bne .cerr
	move.b #$ce,d0
.set:
	bsr fcall2
	bne .cerr
.done:
	lea 80(sp),sp
	rts
.cerr:
	move.l d0,-(sp)			; close it again
	bsr closef
	move.l (sp)+,d0
	bra ferr
.ao:
	ERROR E_AO
.sn:
	ERROR E_SN

; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
; nothing
st_close:
	bsr stmtend
	beq .all
.l:
	bsr peek
	cmp.b #'#',d0
	bne .n
	addq.l #1,a5
.n:
	bsr evalint
	bsr fnum
	bsr closef
	bne ferr
	bsr peek
	cmp.b #',',d0
	bne .r
	addq.l #1,a5
	bra .l
.r:
	rts
.all:
	moveq #0,d4			; the first error
	moveq #7,d3
.a:
	bsr closef
	beq .an
	tst.b d4
	bne .an
	move.b d0,d4
.an:
	dbra d3,.a
	move.b d4,d0
	bne ferr
	rts

; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
; a CR (to file n, or the screen)
st_write:
	bsr pfile
.l:
	bsr stmtend
	beq .end
	bsr evalp
	cmp.w #T_STR,D_VA(a6)
	bne .num
	moveq #'"',d0
	bsr putc
	move.l D_VA+4(a6),a0
	move.l D_VA+8(a6),d1
	bsr putn
	moveq #'"',d0
	bsr putc
	bra .sep
.num:
	bsr numtext
	bsr puts
.sep:
	bsr peek
	cmp.b #',',d0
	beq .c
	cmp.b #';',d0
	bne .end
.c:
	addq.l #1,a5
	moveq #',',d0
	bsr putc
	bra .l
.end:
	bsr crlf
	clr.b D_FOUT(a6)
	rts

; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
; comma), from as many lines as it takes: a field that ends a line without a comma after
; it makes the next one start on a new line, and empty lines are skipped there. An empty
; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
; What's left of the last line is read by the next INPUT # (the file goes back to it)
st_finput:
	addq.l #1,a5
	bsr evalint
	bsr fnum
	bsr fmode
	cmp.b #1,d2
	bne .bm
	EXPECT ','
	lea -16(sp),sp			; 0: where it is in the line (0: no line yet), 4: the
	clr.l (sp)			; line's end, 8: the bytes that ended it, 12: the index
	move.l d3,12(sp)
.var:
	bsr target			; -> A1, D7
	move.l (sp),d0
	beq .rl
	move.l d0,a0
	bsr peeka0
	tst.b d0
	bne .fld
	move.l (sp),a0			; the end of the line: after a comma, an empty field
	cmp.b #',',-1(a0)
	beq .fld
.rl:
	move.l 12(sp),d3
	bsr frdline			; (keeps A1, D7)
	bcs .ie
	move.l a0,(sp)
	add.l d1,a0
	move.l a0,4(sp)
	move.l d2,8(sp)
	move.l (sp),a0
	bsr peeka0
	tst.b d0
	beq .rl				; an empty line
.fld:
	move.l (sp),a0
	move.l a1,-(sp)
	move.w d7,-(sp)
	bsr field			; -> A0, D1, A3 after it
	move.w (sp)+,d7
	move.l (sp)+,a1
	move.l a3,(sp)
	cmp.w #K_STR,d7
	bne .num
	move.l a0,D_VA+4(a6)
	move.l d1,D_VA+8(a6)
	move.w #T_STR,D_VA(a6)
	bra .set
.num:
	moveq #0,d0
	tst.l d1
	beq .zero
	move.l d1,d0
	move.l a1,-(sp)
	move.w d7,-(sp)
	bsr strnum
	move.w (sp)+,d7
	move.l (sp)+,a1
	tst.l d0
	bne .tm
	bra .set
.zero:
	bsr setint
.set:
	bsr assign
	bsr peek
	cmp.b #',',d0
	bne .done
	addq.l #1,a5
	bra .var
.done:
	move.l (sp),d0			; anything left on the line? the file goes back to it
	beq .x
	move.l d0,a0
	bsr peeka0
	tst.b d0
	beq .x
	move.l 4(sp),d0
	sub.l (sp),d0
	add.l 8(sp),d0
	move.l 12(sp),d3
	bsr fback
	bne ferr
.x:
	lea 16(sp),sp
	rts
.bm:
	ERROR E_BM
.ie:
	ERROR E_IE
.tm:
	ERROR E_TM

; LINE INPUT #n, var$: the next line, as it is
st_flinput:
	addq.l #1,a5
	bsr evalint
	bsr fnum
	bsr fmode
	cmp.b #1,d2
	bne .bm
	EXPECT ','
	move.l d3,-(sp)
	bsr target
	move.l (sp)+,d3
	cmp.w #K_STR,d7
	bne .tm
	bsr frdline			; (keeps A1, D7)
	bcs .ie
	move.l a0,D_VA+4(a6)
	move.l d1,D_VA+8(a6)
	move.w #T_STR,D_VA(a6)
	bra assign
.bm:
	ERROR E_BM
.ie:
	ERROR E_IE
.tm:
	ERROR E_TM

; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
fparen:
	EXPECT '('
	bsr fileno
	EXPECT ')'
	rts

; EOF(n): -1 if file n is at its end (nothing more to read), else 0
fn_eof:
	bsr fparen
	move.b #$d1,d0			; GET_EOF
	bsr fcall2
	bne ferr
	move.l d1,d4
	move.b #$cf,d0			; GET_MARK
	bsr fcall2
	bne ferr
	cmp.l d4,d1
	bcc .yes
	lea D_FMODE(a6),a0		; one byte left after a line that ended with a CR: the
	btst #7,(a0,d3.w)		; end, if it's the LF of a CR LF
	beq .no
	move.l d1,d5
	addq.l #1,d1
	cmp.l d4,d1
	bne .no
	lea -12(sp),sp			; READ it (into 10(sp))
	move.b #4,(sp)
	lea D_FREF(a6),a0
	move.b (a0,d3.w),1(sp)
	lea 10(sp),a0
	move.l a0,d0
	lea 2(sp),a1
	bsr put24
	move.b #1,5(sp)
	clr.b 6(sp)
	move.l sp,a0
	move.b #$ca,d0
	bsr mli
	bne ferr
	move.b 10(sp),d6
	lea 12(sp),sp
	cmp.b #10,d6
	bne .back
	lea D_FMODE(a6),a0
	bclr #7,(a0,d3.w)
	bra .yes
.back:
	move.l d5,d1			; not a LF: back to it
	move.b #$ce,d0
	bsr fcall2
	bne ferr
.no:
	moveq #0,d0
	moveq #0,d1
	bra setint
.yes:
	moveq #-1,d0
	moveq #-1,d1
	bra setint

; LOF(n): the length of file n in bytes
fn_lof:
	bsr fparen
	move.b #$d1,d0			; GET_EOF
	bsr fcall2
	bne ferr
	moveq #0,d0
	bra setint

; MLI call D4.B with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
pathop:
	lea -70(sp),sp			; 0: the table, 4: the path
	move.l d4,-(sp)
	lea 8(sp),a1
	bsr getpath
	move.l (sp)+,d4
	move.b #1,(sp)
	lea 4(sp),a0
	move.l a0,d0
	lea 1(sp),a1
	bsr put24
	move.l sp,a0
	move.b d4,d0
	bsr mli
	bne ferr
	lea 70(sp),sp
	rts

; KILL path$: delete a file (or an empty directory)
st_kill:
	move.b #$c1,d4			; DESTROY
	bra pathop

; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
st_prefix:
	bsr stmtend
	beq .show
	move.b #$c6,d4			; SET_PREFIX
	bra pathop
.show:
	lea -70(sp),sp			; 0: the table, 4: the prefix
	move.b #1,(sp)
	lea 4(sp),a0
	clr.b (a0)
	move.l a0,d0
	lea 1(sp),a1
	bsr put24
	move.l sp,a0
	move.b #$c7,d0			; GET_PREFIX
	bsr mli
	bne ferr
	lea 4(sp),a0
	moveq #0,d1
	move.b (a0)+,d1
	bsr putn
	bsr crlf
	lea 70(sp),sp
	rts

; NAME old$ AS new$: rename a file or directory (in the same directory)
st_name:
	lea -140(sp),sp			; 0: the table, 8: the old path, 74: the new one
	lea 8(sp),a1
	bsr getpath
	lea w_as(pc),a0
	bsr isword
	bne .sn
	lea 74(sp),a1
	bsr getpath
	move.b #2,(sp)
	lea 8(sp),a0
	move.l a0,d0
	lea 1(sp),a1
	bsr put24
	lea 74(sp),a0
	move.l a0,d0
	lea 4(sp),a1
	bsr put24
	move.l sp,a0
	move.b #$c2,d0			; RENAME
	bsr mli
	bne ferr
	lea 140(sp),sp
	rts
.sn:
	ERROR E_SN

; MKDIR path$: make a directory
st_mkdir:
	lea -80(sp),sp			; 0: the path, 66: the table
	move.l sp,a1
	bsr getpath
	lea 66(sp),a0
	moveq #$0f,d1			; DIR
	moveq #$0d,d2
	bsr create
	bne ferr
	lea 80(sp),sp
	rts

; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
st_rmdir:
	lea -86(sp),sp			; 0: the path, 66: the table (18)
	move.l sp,a1
	bsr getpath
	lea 66(sp),a0
	move.b #$0a,(a0)
	move.l sp,d0
	lea 1(a0),a1
	bsr put24
	move.b #$c4,d0			; GET_FILE_INFO
	bsr mli
	bne ferr
	cmp.b #$0d,8(a0)		; the storage type
	bne .pn
	move.b #1,(a0)
	move.b #$c1,d0			; DESTROY
	bsr mli
	bne ferr
	lea 86(sp),sp
	rts
.pn:
	ERROR E_PN

; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
st_catalog:
	lea -66(sp),sp
	bsr stmtend
	beq .p
	move.l sp,a1
	bsr getpath
	move.l sp,a0
	bra .go
.p:
	suba.l a0,a0
.go:
	bsr col0
	jsr MLI_CATALOG
	tst.b d0
	bne ferr
	lea 66(sp),sp
	rts

; FILER: the ROM filer's command line; back here when it quits
st_filer:
	bsr col0
	move.l D_STRTOP(a6),d0		; the filer's E edits in the free memory
	move.l d0,MLI_EBUF
	move.l D_TMPPTR(a6),d1
	sub.l d0,d1
	move.l d1,MLI_ESIZE
	move.l #$45444246,MLI_EMAGIC	; "EDBF"
	movem.l d0-d7/a0-a6,-(sp)
	jsr MLI_FILER
	movem.l (sp)+,d0-d7/a0-a6
	clr.l MLI_EMAGIC
	rts

; TYPE path$: show a file as text, a screenful at a time (space for more, another key
; stops). Lines may end with a CR, a LF or a CR then a LF; a tab goes on to the next
; multiple of 8 columns; other control characters aren't shown. A line wider than the
; screen goes on on the next row. The file is read 512 bytes at a time into the free
; memory (D_STRTOP), with the LOAD/SAVE I/O buffer. D3 = the column, D4 the screen's
; width, D5 the ref_num, D6 bit 0: the last byte was a CR, bit 1: the console has just
; gone on to the next row by itself (a full row), D7 the bytes left in the buffer
st_type:
	lea -92(sp),sp			; 0: the parameter table, 24: the path (as st_load's)
	lea 24(sp),a1
	bsr getpath
	move.l #512,d4
	bsr lsroom
	jsr textback			; (in a graphics mode the text wouldn't show)
	bsr col0
	jsr pgstart
	bsr lsopen
	bne ferr
	movem.l d0-d1,-(sp)
	bsr scrsize
	move.l d0,d4			; (the width)
	movem.l (sp)+,d0-d1
	moveq #0,d3
	moveq #0,d6
.rd:
	move.l sp,a0			; READ up to 512 bytes
	move.b #4,(a0)
	move.b d5,1(a0)
	move.l D_STRTOP(a6),d0
	lea 2(a0),a1
	bsr put24
	clr.b 5(a0)
	move.b #2,6(a0)
	move.b #$ca,d0
	bsr mli
	beq .got
	cmp.b #$4c,d0			; the end of the file
	beq .end
	move.l d0,d7			; another error: close the file first
	bsr lsclose
	move.l d7,d0
	bra ferr
.got:
	moveq #0,d7
	move.b 8(a0),d7
	lsl.w #8,d7
	move.b 7(a0),d7
	tst.w d7
	beq .end
	move.l D_STRTOP(a6),a2
.c:
	moveq #0,d0
	move.b (a2)+,d0
	bsr .ch
	bmi .stop			; (the reader stopped it)
	subq.w #1,d7
	bne .c
	bra .rd
.end:
	tst.w d3			; a last line without a line end
	beq .stop
	jsr crlf
.stop:
	bsr lsclose
	bne ferr
	lea 92(sp),sp
	rts
; show byte D0: N set (D0 = -1) if the reader wants to stop
.ch:
	cmp.b #10,d0
	bne .nlf
	bclr #0,d6			; a LF: right after a CR, nothing more
	bne .ok
	bra .eol
.nlf:
	bclr #0,d6
	cmp.b #13,d0
	bne .ncr
	bset #0,d6
.eol:
	bclr #1,d6			; after a full row the console is on the next row already
	bne .ok
	moveq #0,d3
	jsr crlf
	moveq #1,d0
	jmp pgrows
.ncr:
	cmp.b #9,d0
	beq .tab
	cmp.b #' ',d0
	bcs .ok				; other control characters aren't shown
	cmp.b #127,d0
	beq .ok
	bclr #1,d6
	jsr putc
	addq.w #1,d3
	cmp.w d4,d3
	bcs .ok
	moveq #0,d3			; a full row: the console goes on to the next one itself
	bset #1,d6
	moveq #1,d0
	jmp pgrows
.ok:
	moveq #0,d0
	rts
.tab:
	moveq #' ',d0
	bsr .ch
	bmi .tr
	move.w d3,d0
	and.w #7,d0
	bne .tab
.tr:
	rts

; ---------------------------------------------------------------- SAVE, LOAD

; SAVE path$: the program, packed as PACK makes it, as a BAS file ($FC). A file that's
; already there with that name is replaced, safely: the program goes into a new file
; SAVETEMP in the same directory first, and only when that's written and closed is the
; old file deleted and SAVETEMP renamed to the name. If anything goes wrong before that,
; SAVETEMP is deleted and the old file is left as it was. A directory (or volume) of that
; name is File already exists
st_save:
	lea -160(sp),sp			; 0: the parameter tables, 24: the path the MLI calls
					; use (SAVETEMP's), 92: the path
	lea 92(sp),a1
	bsr getpath
	moveq #0,d0
	move.b 92(sp),d0
	cmp.b #1,d0
	bls .ns
	cmp.b #'/',92(sp,d0.w)
	bne .ns
	subq.b #1,92(sp)		; (a final / is allowed)
.ns:
	bsr pklen			; A2 = the lines, D3 their length, D4 the pack's
	bsr lsroom
	move.l D_STRTOP(a6),a1		; the pack goes in the free memory
	bsr packto
	move.l #$fc,d6			; BAS
	; fall into savecommon

; (SAVE, SAVETEXT, in their 160 byte frame, the path at 92) write the D4 bytes at
; D_STRTOP as the file, type D6: through SAVETEMP in the same directory, which is then
; renamed to the name (a file there before is replaced; a directory: File already exists)
savecommon:
	move.b #$0a,(sp)		; GET_FILE_INFO: not a directory
	lea 92(sp),a1
	move.l a1,d0
	lea 1(sp),a1
	bsr put24
	move.l sp,a0
	move.b #$c4,d0
	bsr mli
	beq .gi
	cmp.b #$46,d0			; (not there is fine)
	bne ferr
	bra .tp
.gi:
	move.b 8(sp),d0
	cmp.b #$0d,d0
	beq .fe
	cmp.b #$0f,d0
	beq .fe
.tp:
	; SAVETEMP's path: the path's directory (up to its last /), then the name
	moveq #0,d1
	move.b 92(sp),d1
.ld:
	tst.w d1
	beq .ld2
	cmp.b #'/',92(sp,d1.w)
	beq .ld2
	subq.w #1,d1
	bra .ld
.ld2:
	lea 93(sp),a0
	lea 25(sp),a1
	move.w d1,d0
	bra .c1
.c0:
	move.b (a0)+,(a1)+
.c1:
	dbra d0,.c0
	lea savetemp(pc),a0
	moveq #0,d0
	move.b (a0)+,d0
	add.w d0,d1
	cmp.w #64,d1
	bls .c3
	moveq #$40,d0			; too long: Bad file name
	bra ferr
.c2:
	move.b (a0)+,(a1)+
.c3:
	dbra d0,.c2
	move.b d1,24(sp)
	move.b #1,(sp)			; DESTROY one left behind (not there is fine)
	bsr lspath
	move.l sp,a0
	move.b #$c1,d0
	bsr mli
	beq .cr
	cmp.b #$46,d0
	bne ferr
.cr:
	lea 24(sp),a1
	move.l d6,d1			; the file type
	moveq #1,d2
	move.l sp,a0
	bsr create
	bne ferr
	bsr lsopen
	bne .fail
	move.l D_STRTOP(a6),a2
	move.w #$1cb,d0			; WRITE (and CLOSE), errors back here
	bsr lsxfer
	bne .fail
	move.b #1,(sp)			; DESTROY the old file (not there is fine)
	lea 92(sp),a1
	move.l a1,d0
	lea 1(sp),a1
	bsr put24
	move.l sp,a0
	move.b #$c1,d0
	bsr mli
	beq .rn
	cmp.b #$46,d0
	bne .fail
.rn:
	move.b #2,(sp)			; RENAME SAVETEMP to the name (if that fails, the
	lea 24(sp),a1			; program is in SAVETEMP)
	move.l a1,d0
	lea 1(sp),a1
	bsr put24
	lea 92(sp),a1
	move.l a1,d0
	lea 4(sp),a1
	bsr put24
	move.l sp,a0
	move.b #$c2,d0
	bsr mli
	bne ferr
	lea 160(sp),sp
	rts
.fail:
	move.l d0,d7			; DESTROY SAVETEMP, then the error
	move.b #1,(sp)
	bsr lspath
	move.l sp,a0
	move.b #$c1,d0
	bsr mli
	move.l d7,d0
	bra ferr
.fe:
	moveq #$47,d0			; a directory: File already exists
	bra ferr
savetemp:
	dc.b 8,"SAVETEMP"
	even

; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
; with a return. Saved as SAVE does (through SAVETEMP)
st_savetext:
	lea -160(sp),sp			; (the same frame as SAVE's)
	lea 92(sp),a1
	bsr getpath
	moveq #0,d0
	move.b 92(sp),d0
	cmp.b #1,d0
	bls .ns
	cmp.b #'/',92(sp,d0.w)
	bne .ns
	subq.b #1,92(sp)		; (a final / is allowed)
.ns:
	bsr mltlen			; D4 = the listing's length, with its zero
	bsr lsroom
	move.l D_STRTOP(a6),a1		; the listing goes in the free memory
	bsr mlistto
	subq.l #1,d4			; (not the zero)
	move.l D_STRTOP(a6),a0		; line feeds become returns
	move.l d4,d0
	bra .ce
.cl:
	cmp.b #10,(a0)+
	bne .ce
	move.b #13,-1(a0)
.ce:
	subq.l #1,d0
	bpl .cl
	moveq #$04,d6			; TXT
	bra savecommon

; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
; lines end with a return, a line feed or both). The variables are cleared and the files
; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
; long). A file that isn't TXT: Bad file mode
st_loadtext:
	lea -92(sp),sp			; 0: the parameter tables, 20: the last line ended with a
	lea 24(sp),a1			; return, 24: the path
	bsr getpath
	move.b #$0a,(sp)		; GET_FILE_INFO: is it a text file?
	bsr lspath
	move.l sp,a0
	move.b #$c4,d0
	bsr mli
	bne ferr
	cmp.b #$04,5(sp)
	bne .bm
	cmp.b #$0d,8(sp)
	bcc .bm
	bsr lsopen
	move.b d5,D_LSREF(a6)		; (an error now closes it: lsabort)
	move.b #3,(sp)			; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
	move.b d5,1(sp)
	move.b #$f8,2(sp)
	move.b #$08,3(sp)
	move.l sp,a0
	move.b #$c9,d0
	bsr mli
	bne ferr
	bsr do_new			; the old program goes
	clr.l D_INGN(a6)
	clr.l D_INGL(a6)
	clr.b 20(sp)
.line:
	moveq #0,d3			; a line into MLI_LTBUF: its length
.rd:
	move.l #LTMAX,d2
	sub.l d3,d2
	beq .ll				; full, and no end yet
	move.b #4,(sp)			; READ (ingline changes D5: the ref is in D_LSREF)
	move.b D_LSREF(a6),1(sp)
	move.l #MLI_LTBUF,d0
	add.l d3,d0
	lea 2(sp),a1
	bsr put24
	move.b d2,5(sp)
	lsr.w #8,d2
	move.b d2,6(sp)
	move.l sp,a0
	move.b #$ca,d0
	bsr mli
	beq .got
	cmp.b #$4c,d0
	bne ferr
	tst.l d3
	beq .eof			; the end, after a whole line
	bra .end			; the last line, without an end
.got:
	moveq #0,d0
	move.b 8(sp),d0
	lsl.w #8,d0
	move.b 7(sp),d0
	add.l d0,d3
	lea MLI_LTBUF,a0
	move.b -1(a0,d3.l),d0		; what it stopped at
	cmp.b #13,d0
	beq .cr
	cmp.b #10,d0
	bne .rd				; a tab or the like (or the end of the file): read on
	subq.l #1,d3			; a line feed: right after a return it ends nothing
	tst.b 20(sp)
	beq .end
	clr.b 20(sp)
	tst.l d3
	beq .line
	bra .end
.cr:
	subq.l #1,d3
	st 20(sp)
	bra .end1
.end:
	clr.b 20(sp)
.end1:
	lea MLI_LTBUF,a2
	clr.b (a2,d3.l)
	addq.l #1,D_INGL(a6)
	bsr ingline
	bra .line
.eof:
	moveq #0,d5
	move.b D_LSREF(a6),d5
	clr.b D_LSREF(a6)
	bsr lsclose
	bne ferr
	bsr clear_all
	clr.l D_CONTPTR(a6)
	lea 92(sp),sp
	jmp ready
.bm:
	ERROR E_BM
.ll:
	ERROR E_LL

; EDIT: the program in the screen editor (docs/editor.md), as LIST shows it; when the
; editor ends, the text becomes the program, a line at a time as INGEST takes it (a line
; that has an error: the error is shown, and the next line goes on). The variables are
; cleared and the files closed; a running program stops. The text is in the free memory
; while it's edited (the editor can use all of it), and at the top of memory while it's
; taken in (MEMTOP is lowered below it, so the new program can't reach it)
st_edit:
	move.l EDVEC+2,a0		; is there an editor?
	cmp.w #$4ef9,EDVEC
	bne .du
	lea 8(a0),a0
	lea .sig(pc),a1
	moveq #7,d0
.c:
	cmpm.b (a0)+,(a1)+
	bne .du
	dbra d0,.c
	bsr clear_all
	bsr mltlen			; D4 = the listing's length, with its zero
	move.l D_STRTOP(a6),a1		; the free memory: the editor's buffer
	move.l D_MEMTOP(a6),d5
	sub.l a1,d5			; its size
	cmp.l d4,d5
	bcs .om
	move.l a1,-(sp)
	bsr mlistto
	move.l (sp),a0			; line feeds become returns
.cr:
	move.b (a0)+,d0
	beq .ed
	cmp.b #10,d0
	bne .cr
	move.b #13,-1(a0)
	bra .cr
.ed:
	move.l (sp),d0
	lea -10(sp),sp			; the table: the buffer, its size, the length
	move.l sp,a1
	bsr put24
	move.l d5,d0
	addq.l #3,a1
	bsr put24
	move.l a6,-(sp)
	lea 4(sp),a6
	jsr EDVEC
	move.l (sp)+,a6
	moveq #0,d4			; the length
	move.b 8(sp),d4
	swap d4
	move.b 7(sp),d4
	lsl.w #8,d4
	move.b 6(sp),d4
	lea 10(sp),sp
	move.l (sp)+,a2			; the text
	bsr do_new
	move.l D_MEMTOP(a6),d0		; the text (and its zero) to the top of memory
	sub.l d4,d0
	subq.l #1,d0
	and.b #$fe,d0
	move.l d0,a1
	move.l d4,d1
	addq.l #1,d1
	cmpa.l a2,a1
	bhi .up
.dn:
	move.b (a2)+,(a1)+
	subq.l #1,d1
	bne .dn
	bra .moved
.up:
	adda.l d1,a2
	adda.l d1,a1
.u:
	move.b -(a2),-(a1)
	subq.l #1,d1
	bne .u
.moved:
	move.l a1,D_EDP(a6)
	move.l a1,D_MEMTOP(a6)		; (the variables and temporaries stay under it)
	bsr clear_all
	clr.l D_INGN(a6)
	clr.l D_INGL(a6)
	bra edline
.du:
	ERROR E_DU
.om:
	ERROR E_OM
.sig:
	dc.b "IMLEDITR"
	even

; take in the edited text's lines from D_EDP (an error comes back here, at ederr)
edline:
	move.l D_EDP(a6),a2
	tst.b (a2)
	beq .done
	addq.l #1,D_INGL(a6)
	bsr ingline			; -> A2 at the line's end
	bsr edeol
	bra edline
.done:
	clr.l D_EDP(a6)			; memory as it was
	move.l D_HIMEM(a6),d0
	addq.l #1,d0
	and.b #$fe,d0
	move.l d0,D_MEMTOP(a6)
	bsr clear_all
	clr.l D_CONTPTR(a6)
	jmp ready

; past the line's end at A2 (a return, a line feed, or both) -> D_EDP
edeol:
	move.b (a2),d0
	beq .s
	addq.l #1,a2
	cmp.b #13,d0
	bne .s
	cmp.b #10,(a2)
	bne .s
	addq.l #1,a2
.s:
	move.l a2,D_EDP(a6)
	rts

; an error in the line of the edited text at D_EDP (error D0): shown with the line's
; number in the text, and on to the next line
ederr:
	move.w d0,d7
	bsr toplevel
	bsr col0
	moveq #'?',d0
	bsr putc
	lea errmsgs(pc),a0
	bra .f
.s:
	tst.b (a0)+
	bne .s
.f:
	dbra d7,.s
	bsr puts
	PRINTS " error in line "
	moveq #0,d0
	move.l D_INGL(a6),d1
	bsr pint
	PRINTS " of the text"
	bsr crlf
	move.l D_EDP(a6),a2		; the rest of the line
.l:
	move.b (a2),d0
	beq .e
	cmp.b #13,d0
	beq .e
	cmp.b #10,d0
	beq .e
	addq.l #1,a2
	bra .l
.e:
	bsr edeol
	bra edline

; an error stopped LOADTEXT while it had its file open: close it. Keeps every register
lsabort:
	tst.b D_LSREF(a6)
	beq .r
	movem.l d0/d5,-(sp)
	moveq #0,d5
	move.b D_LSREF(a6),d5
	clr.b D_LSREF(a6)
	bsr lsclose
	movem.l (sp)+,d0/d5
.r:
	rts

; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
; cleared and the files closed; a running program stops). A file of another type is a Bad
; file mode
st_load:
	lea -92(sp),sp			; 0: the parameter tables, 24: the path
	lea 24(sp),a1
	bsr getpath
	move.b #$0a,(sp)		; GET_FILE_INFO: is it a BAS file?
	bsr lspath
	move.l sp,a0
	move.b #$c4,d0
	bsr mli
	bne ferr
	cmp.b #$fc,5(sp)
	bne .bm
	bsr lsopen
	bne ferr
	move.b #2,(sp)			; GET_EOF: its length -> D4
	move.b d5,1(sp)
	move.l sp,a0
	move.b #$d1,d0
	bsr mli
	bne .ce
	moveq #0,d4
	move.b 4(sp),d4
	lsl.l #8,d4
	move.b 3(sp),d4
	lsl.l #8,d4
	move.b 2(sp),d4
	move.l D_TMPPTR(a6),d0		; room for it in the free memory?
	sub.l D_STRTOP(a6),d0
	cmp.l d4,d0
	bcs .om
	move.l D_STRTOP(a6),a2
	move.b #$ca,d0			; READ
	bsr lsxfer
	bne ferr
	move.l D_STRTOP(a6),a2
	move.l a2,d7
	add.l d4,d7			; (the pack can't go past what was read)
	lea 92(sp),sp
	bsr unpackfrom
	jmp ready
.bm:
	ERROR E_BM
.ce:
	move.l d0,d7			; an error with the file open: close it first
	bsr lsclose
	move.l d7,d0
	bra ferr
.om:
	bsr lsclose
	ERROR E_OM

; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
; strings)? Out of memory if not. Keeps all but D0
lsroom:
	move.l D_TMPPTR(a6),d0
	sub.l D_STRTOP(a6),d0
	cmp.l d4,d0
	bcs .om
	rts
.om:
	ERROR E_OM

; (in st_save/st_load's frame, called with one more return address on the stack) store the
; path's address (28(sp) here) as the pointer at +1 of the table at 4(sp). Keeps all but D0
lspath:
	move.l a1,-(sp)
	lea 32(sp),a1
	move.l a1,d0
	lea 9(sp),a1
	bsr put24
	move.l (sp)+,a1
	rts

; (in st_save/st_load's frame) OPEN the path with the LOAD/SAVE I/O buffer -> D5.B = the
; ref_num, D0.B = the error (Z set if none). Keeps all but D0
lsopen:
	movem.l a0-a1,-(sp)
	lea 12(sp),a0			; the table
	move.b #3,(a0)
	lea 36(sp),a1			; the path
	move.l a1,d0
	lea 1(a0),a1
	bsr put24
	move.l #MLI_LSBUF,d0
	lea 4(a0),a1
	bsr put24
	move.b #$c8,d0
	bsr mli
	bne .x
	move.b 7(a0),d5
	moveq #0,d0
.x:
	movem.l (sp)+,a0-a1		; (the flags stay)
	rts

; (in st_save/st_load's frame) READ (D0.B = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num
; D5, 32K at a time, then CLOSE -> D0.B = the CLOSE's error, Z set if none. Another ProDOS
; error (or a READ that comes up short) closes the file and is a BASIC error, or with bit 8
; of D0 set, comes back in D0 (Z clear; D7 is lost)
lsxfer:
	movem.l d2-d4/d6/a0-a3,-(sp)
	move.w d0,d6
	lea 36(sp),a0			; the table
	move.l a2,a3
.l:
	tst.l d4
	beq .c
	move.l #$8000,d2
	cmp.l d4,d2
	bls .n
	move.l d4,d2
.n:
	move.b #4,(a0)
	move.b d5,1(a0)
	move.l a3,d0
	lea 2(a0),a1
	bsr put24
	move.b d2,5(a0)
	move.w d2,d0
	lsr.w #8,d0
	move.b d0,6(a0)
	move.b d6,d0
	bsr mli
	bne .e
	moveq #0,d0
	move.b 8(a0),d0
	lsl.w #8,d0
	move.b 7(a0),d0
	tst.l d0
	beq .eof
	add.l d0,a3
	sub.l d0,d4
	bra .l
.eof:
	moveq #$4c,d0			; (shorter than it said)
.e:
	move.l d0,d7
	bsr lsclose0
	move.l d7,d0
	btst #8,d6
	beq ferr
	movem.l (sp)+,d2-d4/d6/a0-a3
	tst.b d0
	rts
.c:
	bsr lsclose0
	movem.l (sp)+,d2-d4/d6/a0-a3
	tst.b d0
	rts

; CLOSE ref_num D5 (a table on the stack) -> D0.B = the error, Z set if none. Keeps the rest
lsclose:
lsclose0:
	move.l a0,-(sp)
	subq.l #2,sp
	move.b #1,(sp)
	move.b d5,1(sp)
	move.l sp,a0
	move.b #$cc,d0
	bsr mli
	addq.l #2,sp
	move.l (sp)+,a0
	tst.b d0
	rts

; ---------------------------------------------------------------- HELP

; HELP              the manual (BASIC_README, built in), a screen at a time
; HELP keyword      a few lines about a keyword (HELP KEYWORDS lists them)
; HELP VARIABLES    types and limits; HELP OPERATORS
st_help:
	bsr textback			; (in a graphics mode the text wouldn't show)
	bsr pgstart
	bsr peek
	beq .manual
	cmp.b #':',d0
	beq .manual
	cmp.b #TK_ELSE,d0
	beq .manual
	; the topic: a keyword (a token) or a word
	lea D_WORD(a6),a1
	tst.b d0
	bpl .word
	addq.l #1,a5
	cmp.b #TK_EXT,d0
	bne .tk
	move.b (a5)+,d0
	bsr kwname2
	bra .cp
.tk:
	bsr kwname
.cp:
	move.b (a0)+,(a1)+
	bne .cp
	bra .find
.word:
	move.b (a5),d0
	cmp.b #'$',d0
	beq .wc
	cmp.b #'%',d0
	beq .wc
	cmp.b #'&',d0
	beq .wc
	bsr islabel
	bcs .we
.wc:
	cmp.b #'a',d0
	bcs .wu
	cmp.b #'z'+1,d0
	bcc .wu
	sub.b #$20,d0
.wu:
	move.b d0,(a1)+
	addq.l #1,a5
	lea D_WORD+40(a6),a0
	cmpa.l a0,a1
	bcs .word
.we:
	clr.b (a1)
.find:
	move.l a5,a0			; whatever else is on the statement (HELP FNX: FN)
	bsr skipstmt
	move.l a0,a5
	lea D_WORD(a6),a0
	tst.b (a0)
	beq .none
	lea .kws(pc),a1
	bsr strsame
	beq .list
	; the help table: names, an empty name, the text
	lea helptab(pc),a2
.l:
	tst.b (a2)
	beq .none			; the end of the table
	moveq #0,d3			; matched
.n:
	tst.b (a2)
	beq .ne
	lea D_WORD(a6),a0
	move.l a2,a1
	bsr strsame
	bne .ns
	moveq #1,d3
.ns:
	tst.b (a2)+
	bne .ns
	bra .n
.ne:
	addq.l #1,a2			; the text
	tst.l d3
	bne .show
.st:
	tst.b (a2)+
	bne .st
	bra .l
.show:
	move.l a2,a0
	bra pager
.manual:
	lea manual,a0
	bra pager
.none:
	PRINTS "No help for "
	lea D_WORD(a6),a0
	bsr puts
	PRINTS <". HELP KEYWORDS lists what there is, HELP the manual.",13>
	rts
.list:
	; HELP KEYWORDS: every name in the help table, in columns
	PRINTS <"HELP is there for these (HELP name):",13>
	moveq #1,d0			; (a row, for the pager)
	bsr pgrows
	bmi .lq
	lea helptab(pc),a2
	moveq #0,d4			; column
	bsr scrsize
	move.l d0,d7
	sub.w #14,d7			; the last column a name can start in
.ll:
	tst.b (a2)
	beq .le
.ln:
	tst.b (a2)
	beq .lt
	move.l a2,a0
	cmp.w d7,d4			; a new row?
	bls .lp
	bsr crlf
	moveq #1,d0			; a pause when the screen is full
	bsr pgrows
	bmi .lq				; (the reader stopped it)
	moveq #0,d4
.lp:
	bsr puts
.lsk:
	addq.w #1,d4
	tst.b (a2)+
	bne .lsk
.lpad:
	moveq #13,d0			; to the next 13 column stop
	move.w d4,d1
	ext.l d1
	divu d0,d1
	swap d1
	tst.w d1
	beq .ln
	bsr space
	addq.w #1,d4
	bra .lpad
.lt:
	addq.l #1,a2			; skip the text
.lts:
	tst.b (a2)+
	bne .lts
	bra .ll
.le:
	bsr crlf
.lq:
	rts
.kws:
	dc.b "KEYWORDS",0
	even

; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
strsame:
.l:
	move.b (a0)+,d0
	cmp.b (a1)+,d0
	bne .r
	tst.b d0
	bne .l
.r:
	rts

; the name of token D0 -> A0
kwname:
	lea kwtab(pc),a0
	and.w #$7f,d0
	bra .f
.s:
	tst.b (a0)+
	bne .s
.f:
	dbra d0,.s
	rts
; the name of two byte token D0 (the TX_ number) -> A0
kwname2:
	lea kwtab2(pc),a0
	and.w #$ff,d0
	subq.w #1,d0
	bra .f
.s:
	tst.b (a0)+
	bne .s
.f:
	dbra d0,.s
	rts

; the pager: start counting rows (D_PGROW) for a new piece of text
pgstart:
	clr.w D_PGROW(a6)
	rts

; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
; width (a long line's next lines keep its indent), stopping every screenful for a key:
; space goes on, anything else stops
pager:
	move.l a0,a2
	movem.l d0-d1,-(sp)
	bsr scrsize
	move.l d0,d5
	subq.w #1,d5			; the width we fill (one less than the screen's)
	movem.l (sp)+,d0-d1
.line:
	tst.b (a2)
	beq .done
	; the indent
	moveq #0,d4
.in:
	cmp.b #' ',(a2)
	bne .ie
	addq.l #1,a2
	addq.w #1,d4
	bra .in
.ie:
	move.w d5,d0
	lsr.w #1,d0
	cmp.w d0,d4			; at most half the width
	bls .is
	move.w d0,d4
.is:
	move.w d4,d3			; column
	bsr .indent
.w:
	; spaces before the next word
	moveq #0,d1
.sp:
	cmp.b #' ',(a2)
	bne .wl
	addq.l #1,a2
	addq.w #1,d1
	bra .sp
.wl:
	; the word's length
	move.l a2,a0
	moveq #0,d2
.wlc:
	move.b (a0)+,d0
	beq .wle
	cmp.b #10,d0
	beq .wle
	cmp.b #' ',d0
	beq .wle
	addq.w #1,d2
	bra .wlc
.wle:
	tst.w d2
	beq .eol			; the end of the line
	move.w d3,d0
	add.w d1,d0
	add.w d2,d0
	cmp.w d5,d0
	bls .fit
	cmp.w d4,d3			; doesn't fit: on the next line (unless it's the first word)
	beq .fit
	bsr .nl
	bmi .stop
	move.w d4,d3
	bsr .indent
	moveq #0,d1
.fit:
	add.w d1,d3
.fs:
	subq.w #1,d1
	bmi .fw
	bsr space
	bra .fs
.fw:
	add.w d2,d3
.fc:
	move.b (a2)+,d0
	bsr putc
	subq.w #1,d2
	bne .fc
	bra .w
.eol:
	cmp.b #10,(a2)
	bne .el
	addq.l #1,a2
.el:
	bsr .nl
	bmi .stop
	bra .line
.done:
.stop:
	rts
; the indent: D4 spaces
.indent:
	move.w d4,d0
.ii:
	subq.w #1,d0
	bmi .ir
	bsr space
	bra .ii
.ir:
	rts
; a new line, and a pause when the screen is full. N set if the reader wants to stop
.nl:
	bsr crlf
	moveq #1,d0
	bra pgrows

; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
; the reader wants to stop. keeps D1-D7/A1-A6
pgrows:
	add.w d0,D_PGROW(a6)
	move.l d1,-(sp)
	bsr scrsize
	move.l d1,d0
	subq.w #1,d0			; rows before a pause
	move.l (sp)+,d1
	cmp.w D_PGROW(a6),d0
	bhi pg_ok
	clr.w D_PGROW(a6)
; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
pgpause:
	move.l a0,-(sp)
	lea pg_more(pc),a0
	bsr puts
	bsr getkey
	move.l d0,-(sp)
	lea pg_more(pc),a0		; rub the prompt out
.rub:
	tst.b (a0)+
	beq .rd
	PRINTS <8," ",8>
	bra .rub
.rd:
	move.l (sp)+,d0
	move.l (sp)+,a0
	cmp.b #' ',d0
	bne pg_no
pg_ok:
	moveq #0,d0
	rts
pg_no:
	moveq #-1,d0
	rts
pg_more:
	dc.b "-- press space for more --",0
	even

; HELPTAB (made by a script: each entry is its names, each with a zero, an empty name,
; then the text with a zero; the table ends with an empty name)
helptab:
	dc.b "VARIABLES",0,0
	dc.b "VARIABLES",10
	dc.b "Names start with a letter, then letters and digits (up to 32 characters, all",10
	dc.b "significant). The last character gives the type:",10
	dc.b "  A$  string, up to 65535 characters",10
	dc.b "  A   floating point, 80 bit (about 19 digits, 1E-4951 to 1E+4932)",10
	dc.b "  A&  64 bit integer (-9223372036854775808 to 9223372036854775807)",10
	dc.b "  A%  32 bit integer (-2147483648 to 2147483647)",10
	dc.b "A, A$, A& and A% are different variables. An unset variable is 0 or ",34,34,".",10
	dc.b "Floats stored in integers are rounded; 64 bit values stored in 32 bits keep",10
	dc.b "the low 32 bits. Integer arithmetic is 64 bit and wraps around.",10
	dc.b "Arrays: DIM first (up to 8 dimensions, indexes from 0, up to 16,777,215",10
	dc.b "elements). Using an array without DIM is ",34,"Array not dimensioned",34,".",10
	dc.b "RUN, CLEAR, NEW and editing the program clear all variables.",10
	dc.b "Memory: everything is between LOMEM and HIMEM ($10000-$CFFFFF), about 13MB.",10
	dc.b "Strings and arrays share it; FRE(0) shows what's free. ARRAYS lists arrays.",10
	dc.b 0
	dc.b "OPERATORS",0,0
	dc.b "OPERATORS, highest priority first:",10
	dc.b "  ^             power (2^10 = 1024)",10
	dc.b "  -             negation (-2^2 = -4)",10
	dc.b "  * /           multiply, divide (/ always gives a float)",10
	dc.b "  ",92,"             integer divide (7",92,"2 = 3)",10
	dc.b "  MOD           remainder (-7 MOD 3 = -1)",10
	dc.b "  + -           add, subtract (+ also joins strings)",10
	dc.b "  = <> < > <= >=  compare (true -1, false 0); strings compare too",10
	dc.b "  NOT, AND, OR, XOR   bitwise on 64 bit integers",10
	dc.b 0
	dc.b "KEYWORDS",0,0
	dc.b 0
	dc.b "END",0,0
	dc.b "END                    end the program",10
	dc.b "END FN / END PROC      the end of a multi-line function or procedure (see DEF)",10
	dc.b 0
	dc.b "FOR",0,"TO",0,"STEP",0,"NEXT",0,0
	dc.b "FOR var = start TO end [STEP step] ... NEXT [var [, var]]",10
	dc.b "A counted loop; it always runs at least once. NEXT with no name ends the",10
	dc.b "innermost loop.   FOR I = 10 TO 1 STEP -1: PRINT I: NEXT",10
	dc.b 0
	dc.b "DATA",0,0
	dc.b "DATA item, item, ...",10
	dc.b "Values for READ: numbers or text (",34,"quoted",34," if it has commas or colons).",10
	dc.b 0
	dc.b "INPUT",0,0
	dc.b "INPUT [",34,"prompt",34,";] var [, var ...]",10
	dc.b "Read values typed at the keyboard, separated by commas. With ; after the",10
	dc.b "prompt a ",34,"? ",34," is shown; with a comma it isn't. Bad input: ",34,"?Redo from start",34,".",10
	dc.b "INPUT #n, var [, var ...]   fields from file n (HELP FILES)",10
	dc.b 0
	dc.b "DIM",0,0
	dc.b "DIM name(size [, size ...]) [, ...]",10
	dc.b "Make arrays: DIM A(10), B$(5,5), CUBE%(9,9,9). Indexes start at 0, so A(10)",10
	dc.b "has 11 elements. Up to 8 dimensions and 16,777,215 elements. See ARRAYS.",10
	dc.b 0
	dc.b "READ",0,0
	dc.b "READ var [, var ...]",10
	dc.b "Take the next values from the DATA statements. See RESTORE.",10
	dc.b 0
	dc.b "LET",0,0
	dc.b "[LET] var = expression",10
	dc.b "Assignment; LET can be left out.   LET A = 1: B$ = ",34,"x",34,10
	dc.b 0
	dc.b "GOTO",0,0
	dc.b "GOTO line   or   GOTO *label",10
	dc.b "Jump to a line.",10
	dc.b 0
	dc.b "RUN",0,0
	dc.b "RUN [line]",10
	dc.b "Clear the variables and run the program (from the start or from that line).",10
	dc.b 0
	dc.b "IF",0,"THEN",0,0
	dc.b "IF cond THEN statements [ELSE statements]    (one line)",10
	dc.b "IF cond THEN line [ELSE line]   or   IF cond GOTO line",10
	dc.b "IF cond THEN       (nothing after THEN: a block)",10
	dc.b "  ...",10
	dc.b "ELSEIF cond [THEN]",10
	dc.b "  ...",10
	dc.b "ELSE",10
	dc.b "  ...",10
	dc.b "ENDIF",10
	dc.b 0
	dc.b "ELSE",0,"ELSEIF",0,"ENDIF",0,0
	dc.b "ELSE, ELSEIF and ENDIF belong to IF: see HELP IF.",10
	dc.b 0
	dc.b "RESTORE",0,0
	dc.b "RESTORE [line]",10
	dc.b "READ starts again from the first DATA statement (or the first from that line).",10
	dc.b 0
	dc.b "GOSUB",0,"RETURN",0,0
	dc.b "GOSUB line ... RETURN",10
	dc.b "Call a subroutine; RETURN goes back to just after the GOSUB.",10
	dc.b "RETURN value ends a multi-line function (see DEF).",10
	dc.b 0
	dc.b "REM",0,"'",0,0
	dc.b "REM text   or   ' text",10
	dc.b "A comment; the rest of the line is ignored.",10
	dc.b 0
	dc.b "STOP",0,0
	dc.b "STOP",10
	dc.b "Stop the program as if Ctrl-Z had been pressed; CONT carries on.",10
	dc.b 0
	dc.b "ON",0,0
	dc.b "ON expr GOTO line, line, ...   /   ON expr GOSUB line, line, ...",10
	dc.b "Go to the first line if expr is 1, the second if 2, ... Out of range: nothing.",10
	dc.b "ON ERROR GOTO line: see HELP ERROR.",10
	dc.b 0
	dc.b "POKE",0,0
	dc.b "POKE address, byte",10
	dc.b "Store a byte (0-255) at a 24 bit address.   POKE &H20000, 65",10
	dc.b 0
	dc.b "PRINT",0,"?",0,0
	dc.b "PRINT [items]   (? is short for PRINT)",10
	dc.b "; prints the next item right after, , moves to the next 14 column zone, a",10
	dc.b "; or , at the end stops the new line. TAB(n) and SPC(n) move along.",10
	dc.b "PRINT USING format$; items: see HELP USING.",10
	dc.b "PRINT #n, items (and PRINT #n, USING ...) print to file n (HELP FILES).",10
	dc.b 0
	dc.b "USING",0,0
	dc.b "PRINT USING format$; item [; item ...]",10
	dc.b "  ###.##  digits and the point      ,  thousands commas",10
	dc.b "  + or -  sign                      $$ ** **$  dollar / star fill",10
	dc.b "  ^^^^    exponent                  !  ",92,"  ",92,"  &  strings, _ a literal",10
	dc.b "PRINT USING ",34,"Total: $$#,###.##",34,"; T",10
	dc.b 0
	dc.b "CONT",0,0
	dc.b "CONT",10
	dc.b "Carry on after Ctrl-Z or STOP.",10
	dc.b 0
	dc.b "LIST",0,0
	dc.b "LIST [from-to]",10
	dc.b "List the program, or part of it: LIST 100, LIST 100-200, LIST -50, LIST 300-",10
	dc.b "It stops after each screenful: space for more, any other key (or Ctrl-Z) stops.",10
	dc.b 0
	dc.b "CLEAR",0,0
	dc.b "CLEAR",10
	dc.b "Forget all variables and arrays, the FOR/GOSUB stack and the READ position.",10
	dc.b 0
	dc.b "NEW",0,0
	dc.b "NEW",10
	dc.b "Erase the program and the variables.",10
	dc.b 0
	dc.b "CLS",0,0
	dc.b "CLS",10
	dc.b "Clear the text screen.",10
	dc.b 0
	dc.b "LOCATE",0,0
	dc.b "LOCATE(column, row)   or   LOCATE(row)",10
	dc.b "Move the text cursor (from 0: columns 0-79, rows 0-33 in 80 columns;",10
	dc.b "0-159 and 0-67 in 160).",10
	dc.b 0
	dc.b "COLOR",0,0
	dc.b "COLOR(foreground [, background])",10
	dc.b "Text colors, 0-15.",10
	dc.b 0
	dc.b "WHILE",0,"WEND",0,0
	dc.b "WHILE cond ... WEND",10
	dc.b "A loop that runs while cond is true (maybe not at all).",10
	dc.b 0
	dc.b "REPEAT",0,"UNTIL",0,0
	dc.b "REPEAT ... UNTIL cond",10
	dc.b "A loop that runs until cond is true (at least once).",10
	dc.b 0
	dc.b "SWITCH",0,"CASE",0,"DEFAULT",0,"ENDSWITCH",0,0
	dc.b "SWITCH expr",10
	dc.b "CASE value [, value ...]",10
	dc.b "  ...",10
	dc.b "DEFAULT",10
	dc.b "  ...",10
	dc.b "ENDSWITCH",10
	dc.b "Runs the statements after the first matching CASE (or DEFAULT), up to the",10
	dc.b "next CASE/DEFAULT/ENDSWITCH. Numbers or strings.",10
	dc.b 0
	dc.b "CALL",0,0
	dc.b "CALL address [, v, ...]     call machine code. 68000: up to 8 values go in",10
	dc.b "                            D0-D7, return with RTS. 65816: up to 3 go in A,",10
	dc.b "                            X and Y (16 bits), return with RTL",10
	dc.b "X% = CALL(address [, v, ...])   the same, giving back D0 (65816: X:A)",10
	dc.b 0
	dc.b "MONITOR",0,"BYE",0,0
	dc.b "MONITOR (or BYE)",10
	dc.b "Go back to the monitor; BW there comes back with everything",10
	dc.b "kept.",10
	dc.b 0
	dc.b "DELETE",0,0
	dc.b "DELETE from-to",10
	dc.b "Delete program lines: DELETE 100, DELETE 100-200, DELETE -50, DELETE 300-",10
	dc.b 0
	dc.b "RANDOMIZE",0,0
	dc.b "RANDOMIZE [n]",10
	dc.b "Accepted, but not needed: the random numbers come from the machine.",10
	dc.b 0
	dc.b "TRON",0,"TROFF",0,0
	dc.b "TRON / TROFF",10
	dc.b "Trace on and off: each line number is shown in [brackets] as it runs.",10
	dc.b 0
	dc.b "LINE",0,0
	dc.b "LINE(x1, y1, x2, y2 [, color])   draw a line (see HELP GR)",10
	dc.b "LINE INPUT [",34,"prompt",34,";] var$      read a whole line into a string",10
	dc.b "LINE INPUT #n, var$                the next line of file n",10
	dc.b 0
	dc.b "LOMEM",0,"HIMEM",0,0
	dc.b "LOMEM address / HIMEM address",10
	dc.b "LOMEM switches to (or makes) the BASIC memory block there; HIMEM sets its top",10
	dc.b "(clears the variables). As functions they give the current values.",10
	dc.b "Defaults: $10000-$CFFFFF. The block can be saved with bsave and loaded with",10
	dc.b "bload, then W in the monitor.",10
	dc.b 0
	dc.b "GR",0,"TEXT",0,0
	dc.b "GR(mode): graphics, cleared. 0/1/2/3: 120x68, 240x136, 480x272, 960x544 in",10
	dc.b "16 colors; 4/5/6: the first three sizes in 4096 colors ($RGB; $1RGB fills,",10
	dc.b "see HELP FILL).",10
	dc.b "TEXT(8), TEXT(9) or TEXT(10): back to 40, 80 or 160 column text.",10
	dc.b "Drawing: GRCLS, GRCOLOR, PLOT, LINE, RECTANGLE, FILLRECTANGLE, CIRCLE,",10
	dc.b "FILLCIRCLE, GRADRECTANGLE, GRADCIRCLE, DITHER, DRAWTEXT.",10
	dc.b 0
	dc.b "FILL",0,0
	dc.b "Fill mode (modes 4-6): a color with bit 12 set, $1RGB (&H1F00 for red), is",10
	dc.b "drawn as $RGB, and the display paints that color over every black ($0000)",10
	dc.b "pixel after it on the same row, up to the right edge. Any other color ends",10
	dc.b "the fill; another $1RGB pixel starts a new one in its color. So a row of a",10
	dc.b "filled shape needs just its left edge (in $1RGB) and its right edge plus one",10
	dc.b "(in any color but $0000) drawn. Every color argument takes 16 bits, 0-$FFFF",10
	dc.b "(bits 13-15 are ignored). Shapes and tiles are 12 bit, 0-$FFF.",10
	dc.b "  GR(4): PLOT(10, 5, &H100F): PLOT(50, 5, &HFFF)   a blue run, x 10-49",10
	dc.b 0
	dc.b "PAGE",0,"VIEWPAGE",0,"DRAWPAGE",0,0
	dc.b "VIEWPAGE n   the video page (0-3) the console shows (the default: 0)",10
	dc.b "DRAWPAGE n   the video page text and graphics go to (the default: 0)",10
	dc.b "PAGE n       both at once.  VIEWPAGE, DRAWPAGE (functions): the pages now",10
	dc.b "Every mode has 4 pages, at $E00000, $E40000, $E80000 and $EC0000. Text, the",10
	dc.b "graphics statements, the blitter and DRAWTEXT go to DRAWPAGE; the sprites and",10
	dc.b "tiles show over VIEWPAGE. For flicker free animation draw the next frame on",10
	dc.b "the page not shown, then swap:",10
	dc.b "  10 P = 1 - P: DRAWPAGE P: GRCLS: ... draw ...: VIEWPAGE P: GOTO 10",10
	dc.b "PAGE 0 (or a cold start, or MONITOR) brings the text back into view.",10
	dc.b 0
	dc.b "GRCLS",0,0
	dc.b "GRCLS",10
	dc.b "Clear the graphics screen to black.",10
	dc.b 0
	dc.b "GRCOLOR",0,0
	dc.b "GRCOLOR(color)",10
	dc.b "The color used when a drawing command doesn't give one.",10
	dc.b 0
	dc.b "PLOT",0,0
	dc.b "PLOT(x, y [, color])",10
	dc.b "Set one pixel. (0,0) is the top left. Off the screen: nothing is drawn (this",10
	dc.b "goes for all the drawing commands: just the visible part of a shape is drawn).",10
	dc.b 0
	dc.b "RECTANGLE",0,"FILLRECTANGLE",0,0
	dc.b "RECTANGLE(x1, y1, x2, y2 [, color])  /  FILLRECTANGLE(...)",10
	dc.b "A rectangle with these opposite corners, outlined or filled.",10
	dc.b 0
	dc.b "CIRCLE",0,"FILLCIRCLE",0,0
	dc.b "CIRCLE(x1, y1, x2, y2 [, color])  /  FILLCIRCLE(...)",10
	dc.b "The circle (or ellipse) that fits in that rectangle, any size.",10
	dc.b 0
	dc.b "GRADRECTANGLE",0,"GRADCIRCLE",0,0
	dc.b "GRADRECTANGLE(x1, y1, x2, y2, start, end, angle)",10
	dc.b "GRADCIRCLE(x1, y1, x2, y2, start, end, angle)",10
	dc.b "Like FILLRECTANGLE / FILLCIRCLE, blending from the start color to the end",10
	dc.b "color ($RGB or $1RGB, see HELP FILL). The angle (0-360, a compass bearing) is where the start",10
	dc.b "color is, seen from the middle: 0 the top, 90 the right, 180 the bottom, 270",10
	dc.b "the left. Modes 4-6 only (modes 0-3: nothing is drawn).",10
	dc.b "  GRADRECTANGLE(0, 0, 479, 271, &HF00, &H00F, 270)   red left, blue right",10
	dc.b "The blend is dithered to look smooth (DITHER 0 turns that off).",10
	dc.b 0
	dc.b "DRAWTEXT",0,0
	dc.b "DRAWTEXT(x, y, text$ [, color])",10
	dc.b "Draw text in BASIC's font, its top left corner at (x, y), in GRCOLOR or the",10
	dc.b "color given. The font is 9 pixels tall (descenders included), proportional,",10
	dc.b "characters 32-126 (others are a box). Lines of text 10 pixels apart.",10
	dc.b "  DRAWTEXT(10, 10, ",34,"Hello, world",34,", &HFF0)",10
	dc.b "TEXTWIDTH(text$) is its width in pixels, to centre it:",10
	dc.b "  DRAWTEXT((480 - TEXTWIDTH(T$)) ",92," 2, 130, T$)",10
	dc.b 0
	dc.b "TEXTWIDTH",0,0
	dc.b "TEXTWIDTH(text$)   how many pixels wide DRAWTEXT draws the text (the letters",10
	dc.b "                   and the 1 pixel gaps between them; 0 for ",34,34,")",10
	dc.b "  DRAWTEXT((480 - TEXTWIDTH(T$)) ",92," 2, 130, T$)     centred in mode 6",10
	dc.b 0
	dc.b "DITHER",0,0
	dc.b "DITHER(0 or 1)",10
	dc.b "1 (the start): GRADRECTANGLE and GRADCIRCLE are dithered, so the blend looks",10
	dc.b "smooth. 0: plain bands of the 16 levels per channel.",10
	dc.b 0
	dc.b "SPRITES",0,0
	dc.b "SPRITES 1 / SPRITES 0   turn the hardware sprites on / off (each keeps its",10
	dc.b "shape and place). Shapes 0-255 are pictures; sprites 0-62 show them over the",10
	dc.b "picture in modes 4-6 without touching it. See SHAPE, LOADSHAPES, SPRITE, STAMP,",10
	dc.b "SPRITEHIT, FRAME and SPRITEMEM, and the manual's Sprites section.",10
	dc.b "  SHAPE 0, 8, 0: SHAPEROW 0, 3, ",34,"FFFFFFFFFFFFFFFFFFFFFFFF",34,10
	dc.b "  GR(6): SPRITES 1: SPRITE 0, 0, 100, 100",10
	dc.b 0
	dc.b "SHAPE",0,"SHAPEPLOT",0,"SHAPEROW",0,"SHAPESIZE",0,0
	dc.b "SHAPE n, size [, key]      make shape n (0-255): size x size pixels (8, 16 or",10
	dc.b "                           32), all key, the see-through color ($F0F if not",10
	dc.b "                           given). Sprites showing an old shape n show the new.",10
	dc.b "SHAPEPLOT n, x, y, color   set one of its pixels",10
	dc.b "SHAPEROW n, row, pixels$   set a row: 3 hex digits a pixel, ... for see-through",10
	dc.b "  SHAPE 1, 8, 0: SHAPEROW 1, 0, ",34,"......FFFFFFFFFFFF......",34,10
	dc.b "SHAPESIZE(n)               its size, or 0 if there's no shape n",10
	dc.b 0
	dc.b "SHAPEGRAB",0,0
	dc.b "SHAPEGRAB n, x, y [, size [, key]]",10
	dc.b "Make shape n from the screen (modes 4-6): the size x size square (16 if not",10
	dc.b "given) whose top left corner is x, y. Pixels off the screen come in as key",10
	dc.b "(the shape's old key, or $F0F, if not given).",10
	dc.b 0
	dc.b "LOADSHAPES",0,"SAVESHAPES",0,"SHAPECLEAR",0,0
	dc.b "LOADSHAPES path$ [, address [, first]]   a sprite editor table (a BIN file)",10
	dc.b "  becomes shapes first, first+1, ... (first is 0 if not given). At an (even)",10
	dc.b "  address it is used in place, so a big table goes outside BASIC's block:",10
	dc.b "    HIMEM &H14FFFF: LOADSHAPES ",34,"GAME.SPR",34,", &H150000",10
	dc.b "  No address (or 0): into the sprite area (see SPRITEMEM). If the table would",10
	dc.b "  land on protected memory ($0-$FFFF, BASIC's block, shapes in use, the sprite",10
	dc.b "  area's used part, $DE8000 up) it's a ?Protected memory error (ERR 41), and",10
	dc.b "  nothing is read. Shapes whose pixels it overwrites are forgotten first.",10
	dc.b "SAVESHAPES path$ [, first [, count]]   shapes as a table the editor can open",10
	dc.b "SHAPECLEAR   forget every shape, hide every sprite, empty the sprite area",10
	dc.b 0
	dc.b "SPRITE",0,"SPRITEMOVE",0,"SPRITESHAPE",0,"SPRITEHIDE",0,"SPRITESHOW",0,"SPRITEX",0,"SPRITEY",0,0
	dc.b "SPRITE n, shape, x, y [, mode]   show sprite n (0-62) as the shape at x, y",10
	dc.b "                       (-32768 to 32767). mode 1 copy (the default), 2 XOR.",10
	dc.b "                       A higher n is drawn on top.",10
	dc.b "SPRITEMOVE n, x, y     move it            SPRITESHAPE n, shape   change shape",10
	dc.b "SPRITEHIDE [n]         hide it (or all)   SPRITESHOW n           show it again",10
	dc.b "SPRITEX(n), SPRITEY(n) where it is",10
	dc.b "RUN, NEW and CLEAR hide every sprite and turn them off; shapes are kept.",10
	dc.b 0
	dc.b "SPRITEHIT",0,0
	dc.b "SPRITEHIT(a, b)   -1 if sprites a and b touch: somewhere both have a pixel",10
	dc.b "                  that isn't see-through (exact, not just the squares)",10
	dc.b "SPRITEHIT(a)      the lowest numbered sprite touching a, or -1",10
	dc.b "A hidden sprite touches nothing.",10
	dc.b "  H = SPRITEHIT(0): IF H >= 0 THEN SPRITEHIDE H: SC = SC + 10",10
	dc.b 0
	dc.b "STAMP",0,0
	dc.b "STAMP shape, x, y [, opaque]",10
	dc.b "Draw the shape into the picture at x, y with the blitter (modes 4-6; modes",10
	dc.b "0-3: nothing). Its see-through pixels are left out, or drawn too if opaque is",10
	dc.b "1. Tiles, backgrounds and marks left behind are drawn this way.",10
	dc.b 0
	dc.b "FRAME",0,"TICKS",0,0
	dc.b "FRAME   wait until the next frame is drawn (fconsole, qconsole or nconsole;",10
	dc.b "        otherwise the next 1/60 s tick), so changes made after it show",10
	dc.b "        together and sprites don't tear. Ctrl-Z stops it.",10
	dc.b "TICKS   the 60 Hz tick counter, 0-65535 (it wraps)",10
	dc.b "  10 X = X + 1: SPRITEMOVE 0, X, 100: FRAME: GOTO 10",10
	dc.b 0
	dc.b "SPRITEMEM",0,0
	dc.b "SPRITEMEM address           use a sprite table already in memory (put there",10
	dc.b "                            by bload, FILER or the editor's TO MEM): its",10
	dc.b "                            sprites become shapes 0, 1, ...",10
	dc.b "SPRITEMEM address, length   move the sprite area (4K to 1M; a SHAPECLEAR)",10
	dc.b "The sprite area (normally $DD8000-$DDFFFF) holds the hardware's sprite table",10
	dc.b "and the shapes of SHAPE, SHAPEGRAB and LOADSHAPES with no address. It fills",10
	dc.b "from the top down (tile sets, maps and sounds without an address go there",10
	dc.b "too); with HIMEM below it, it grows down to HIMEM. FRE(1)-FRE(5): its use.",10
	dc.b "HIMEM and LOMEM won't take in the area, shapes in use, or a tile set or map.",10
	dc.b "ASSETMEM moves the area's top (see ASSETMEM).",10
	dc.b 0
	dc.b "ASSETMEM",0,0
	dc.b "ASSETMEM address   move the sprite area so that its last byte is address (its",10
	dc.b "                   length stays; a SHAPECLEAR: its sounds and tiles go too)",10
	dc.b "ASSETMEM           (a function) the area's last byte: normally $DDFFFF",10
	dc.b "Shapes, tiles and sounds fill the memory from ASSETMEM down to HIMEM (when",10
	dc.b "HIMEM is below the area): the gap between them is the room for them (FRE(4)).",10
	dc.b "Above $DE7FFF are the file buffers, the soft switches, the video and the ROM.",10
	dc.b 0
	dc.b "TILES",0,"TILESET",0,"TILEKEY",0,0
	dc.b "TILESET size, count [, address]   a tile set: count (1-256) black tiles of",10
	dc.b "                    size x size pixels (8, 16, 32 or 64), in the sprite area",10
	dc.b "                    or at an (even) address. It replaces the old tile set.",10
	dc.b "                    A 16 x 16 tile is 512 bytes; the area has about 890K free",10
	dc.b "                    (more: SPRITEMEM, or an address above HIMEM).",10
	dc.b "TILES 1 / TILES 0   the tile layer on / off (on needs a tile set and a map).",10
	dc.b "                    The hardware draws the map's tiles behind the picture",10
	dc.b "                    (modes 4-6): it shows wherever the picture is the key.",10
	dc.b "TILEKEY color       that color (0, black, at the start)",10
	dc.b "RUN, NEW and CLEAR turn the layer off; the tile set and map are kept.",10
	dc.b "See TILEMAP, TILEROW, LOADTILES, SCROLL, and the manual's Tiles section.",10
	dc.b 0
	dc.b "TILEMAP",0,"TILE",0,"MAPROW",0,"TILEAT",0,0
	dc.b "TILEMAP w, h [, address]   a map of w x h cells (at most 1M), all tile 0",10
	dc.b "TILE x, y, n               cell x, y shows tile n (0-255)",10
	dc.b "TILE(x, y)                 the tile in cell x, y",10
	dc.b "MAPROW y, cells$           row y from the left: 2 hex digits a cell",10
	dc.b "  MAPROW 0, ",34,"0001010203",34,10
	dc.b "TILEAT(x, y)   the tile shown at screen pixel x, y (with the scroll and the",10
	dc.b "               window), or -1: what a player is standing on",10
	dc.b 0
	dc.b "TILEROW",0,"TILEGRAB",0,0
	dc.b "TILEROW n, row, pixels$   a row of tile n: 3 hex digits a pixel",10
	dc.b "TILEGRAB n, x, y          tile n from the screen (modes 4-6): the square whose",10
	dc.b "                          top left corner is x, y (off the screen: black)",10
	dc.b 0
	dc.b "LOADTILES",0,"LOADMAP",0,"SAVEMAP",0,0
	dc.b "LOADTILES path$ [, first]   a sprite editor table's sprites become tiles",10
	dc.b "                            first, first+1, ... of the tile set (it must have",10
	dc.b "                            room; a sprite of another size is skipped)",10
	dc.b "LOADMAP path$ [, address]   a map file (the sprite editor's MAP mode saves",10
	dc.b "                            them) becomes the map, in the sprite area or at",10
	dc.b "                            the address. Its tile size must match the set's.",10
	dc.b "SAVEMAP path$               save the map as a map file",10
	dc.b "  TILESET 16, 48: LOADTILES ",34,"DUNGEON.SPR",34,": LOADMAP ",34,"LEVEL1.MAP",34,10
	dc.b 0
	dc.b "SCROLL",0,"TILEWINDOW",0,0
	dc.b "SCROLL x, y          the map pixel shown at the screen's left edge and the",10
	dc.b "                     window's top row (-32768 to 32767; outside the map is",10
	dc.b "                     black)",10
	dc.b "TILEWINDOW top, bot  the layer shows only in screen rows top to bot - 1",10
	dc.b "                     (the rest, e.g. a status bar, is just the picture)",10
	dc.b "  10 SX = SX + 1: SCROLL SX, 0: FRAME: GOTO 10",10
	dc.b 0
	dc.b "SOUNDS",0,"LOADSOUND",0,"SAVESOUND",0,"MAKESOUND",0,0
	dc.b "SOUNDS 1 / SOUNDS 0     the sound on (every voice cleared) or off",10
	dc.b "LOADSOUND path$, n [, address]   an AIFF file (SND or BIN; mono or stereo, 8",10
	dc.b "                        or 16 bits, its rate and sustain loop) or raw 8 bit",10
	dc.b "                        unsigned samples (11025/s) as sound n (0-255), in the",10
	dc.b "                        sprite area or at an (even) address",10
	dc.b "SAVESOUND path$, n      sound n as an AIFF file (8 bit mono, its loop)",10
	dc.b "MAKESOUND n, length [, rate [, address]]   length samples of silence (fill",10
	dc.b "                        them with POKE SOUNDADDR(n) + i; signed bytes)",10
	dc.b "The first sound takes 5,120 bytes of the area (the directory). Big ones go",10
	dc.b "above HIMEM:  HIMEM &H14FFFF: LOADSOUND ",34,"MUSIC.AIF",34,", 0, &H150000",10
	dc.b 0
	dc.b "SOUNDLOOP",0,"SOUNDRATE",0,"SOUNDCLEAR",0,"SOUNDLEN",0,"SOUNDADDR",0,0
	dc.b "SOUNDLOOP n, start, end   sound n loops over samples start to end - 1 until",10
	dc.b "                          its voice is released (0, 0: no loop)",10
	dc.b "SOUNDRATE n, rate         its rate when VOICE or PLAY doesn't give one",10
	dc.b "SOUNDCLEAR                forget every sound, stop every voice",10
	dc.b "SOUNDLEN(n), SOUNDADDR(n), SOUNDRATE(n)   its length, address, rate (or 0)",10
	dc.b "SHAPECLEAR forgets the sounds in the sprite area (those at an address stay).",10
	dc.b 0
	dc.b "VOICE",0,"PLAY",0,"TRIGGER",0,"RELEASE",0,"VOICEOFF",0,0
	dc.b "VOICE v, n [, rate [, volume [, pan [, filter]]]]   voice v (0-31) set up to",10
	dc.b "                   play sound n: rate 1-28000 (the sound's own), volume",10
	dc.b "                   0-65535 (full), pan -32768 left to 32767 right (0), filter",10
	dc.b "                   0-65535 (0: none)",10
	dc.b "PLAY v, n [, ...]  the same, and started",10
	dc.b "TRIGGER v          start voice v (again)",10
	dc.b "RELEASE v          let it leave its loop and play on to the end",10
	dc.b "VOICEOFF [v]       stop voice v at once, or every voice",10
	dc.b "SOUNDS 1 first (else Illegal function call). END, an error, Ctrl-Z, RUN,",10
	dc.b "NEW, CLEAR and MONITOR stop every voice.",10
	dc.b 0
	dc.b "VOICERATE",0,"VOICEVOL",0,"VOICEPAN",0,"VOICEFILTER",0,"VOICEREG",0,"VOICEMUTE",0,"VOICESOLO",0,"SOUNDVOL",0,"SOUNDMIX",0,0
	dc.b "VOICERATE v, rate   VOICEVOL v, volume   VOICEPAN v, pan   VOICEFILTER v, f",10
	dc.b "                    change one setting, even while it plays",10
	dc.b "VOICEREG v, r, value   register r (0-7) as it is: 0 start, 1 end (the last",10
	dc.b "                    sample), 2 loop start, 3 loop end, 4 rate, 5 volume,",10
	dc.b "                    6 pan, 7 filter (docs/audio.md)",10
	dc.b "VOICEREG(v, r)      read one (8: where it is playing)",10
	dc.b "VOICEMUTE v, 1/0    mute it        VOICESOLO v, 1/0   only soloed voices heard",10
	dc.b "SOUNDVOL volume     the master volume (0-65535)",10
	dc.b "SOUNDMIX n          the voices' sum / 2^n (0-5; 2 at the start)",10
	dc.b 0
	dc.b "PLAYING",0,"VOICEPOS",0,"SOUNDAVAIL",0,"VOICEEND",0,"SOUND",0,0
	dc.b "ON SOUND GOSUB line   when a voice gets to its sound's end by itself, GOSUB",10
	dc.b "                      line between statements (one at a time; VOICEOFF",10
	dc.b "                      doesn't count). ON SOUND GOSUB 0: off",10
	dc.b "VOICEEND              the voice whose end called it (-1 before any)",10
	dc.b "PLAYING(v)            -1 if voice v is playing (a few ms behind PLAY), else 0;",10
	dc.b "                      PLAYING(-1): if any is",10
	dc.b "VOICEPOS(v)           the sample it is at, from its sound's start",10
	dc.b "SOUNDAVAIL            -1 if the console makes sound (fconsole with a device)",10
	dc.b "  10 ON SOUND GOSUB 100: PLAY 0, 0 ... 100 PLAY VOICEEND, 1: RETURN",10
	dc.b 0
	dc.b "DEF",0,"FN",0,0
	dc.b "DEF FNname(params) = expr            a one line function",10
	dc.b "DEF FNname(params) ... RETURN value ... END FN      over several lines",10
	dc.b "Use it as FNname(args). Parameters are local. Example:",10
	dc.b "  100 DEF FNSQ(X) = X * X",10
	dc.b 0
	dc.b "PROC",0,0
	dc.b "DEF PROCname(params) ... END PROC    a procedure",10
	dc.b "PROCname(args)                       run it (it gives nothing back)",10
	dc.b "END PROC can be used early inside an IF block.",10
	dc.b 0
	dc.b "SWAP",0,0
	dc.b "SWAP var, var",10
	dc.b "Exchange two variables (or array elements) of the same type.",10
	dc.b 0
	dc.b "RENUM",0,0
	dc.b "RENUM [new [, from [, step]]]",10
	dc.b "Renumber the lines (defaults 10, all, 10) and the GOTO/GOSUB/THEN/ELSE/ON/",10
	dc.b "RESTORE/RUN/RESUME line numbers that go with them. Labels don't change.",10
	dc.b 0
	dc.b "MAKEDATA",0,0
	dc.b "MAKEDATA line, addr, len",10
	dc.b "Make DATA statements for the len bytes at addr: 16 to a line, in hex (&H41,",10
	dc.b "&H42, ...), numbered from line in steps of 10. A line with the same number is",10
	dc.b "replaced, as when it's typed, and the variables are cleared. Direct mode only.",10
	dc.b "  MAKEDATA 1000, &H20000, 256     16 lines, 1000-1150",10
	dc.b 0
	dc.b "MOUSE",0,"MOUSESHAPE",0,"MOUSEX",0,"MOUSEY",0,"MOUSEB",0,"MOUSEEVENT",0
	dc.b "EVENTX",0,"EVENTY",0,"EVENTB",0,0
	dc.b "MOUSE ON / MOUSE OFF   follow the mouse (fconsole, qtconsole) and show its",10
	dc.b "cursor: the ROM's arrow in modes 4-6, the cell under it in purple in text.",10
	dc.b "RUN, NEW, CLEAR, EDIT and MONITOR turn it off.",10
	dc.b "MOUSESHAPE n   0 arrow, 1 I-beam, 2 cross, 3 watch, 4 hand, 5 move",10
	dc.b "MOUSEX, MOUSEY   where it is.  MOUSEB   the button held (1 left, 2 middle,",10
	dc.b "3 right), or 0; first, once, an event's button (a release's too) or the",10
	dc.b "latest wheel notch (4 up, 5 down)",10
	dc.b "MOUSEEVENT   the next event from the queue (up to 31 kept): 1 press, 2",10
	dc.b "release, 3 move, 0 none. EVENTX, EVENTY, EVENTB: where it was, its button.",10
	dc.b "ON MOUSE GOSUB line   each event GOSUBs line between statements, one at a time;",10
	dc.b "there MOUSEEVENT is its kind (1 press, 2 release, 3 move), EVENTX, EVENTY,",10
	dc.b "EVENTB its place and button. ON MOUSE GOSUB 0: off.",10
	dc.b "Positions are pixels in graphics modes, the column and row in text modes.",10
	dc.b "  10 MOUSE ON: ON MOUSE GOSUB 100",10
	dc.b "  20 GOTO 20",10
	dc.b "  100 IF MOUSEEVENT = 1 THEN LOCATE(EVENTX, EVENTY): PRINT ",34,"*",34,";",10
	dc.b "  110 RETURN",10
	dc.b 0
	dc.b "SCRW",0,"SCRH",0,0
	dc.b "SCRW, SCRH",10
	dc.b "The screen's width and height in the mode now in use: pixels in a graphics",10
	dc.b "mode (GR 2: 480, 272), characters in a text mode (TEXT 9: 80, 34).",10
	dc.b "  10 GR(1): LINE(0, 0, SCRW - 1, SCRH - 1)",10
	dc.b 0
	dc.b "RESUME",0,0
	dc.b "RESUME / RESUME NEXT / RESUME line",10
	dc.b "End an ON ERROR handler: retry the statement, go on after it, or go to a line.",10
	dc.b 0
	dc.b "ERROR",0,"ERR",0,"ERL",0,0
	dc.b "ON ERROR GOTO line   send errors to a handler (ON ERROR GOTO 0: off)",10
	dc.b "ON ERR GOTO line     the same (ON (ERR) GOTO ...: a GOTO by the number)",10
	dc.b "ERR, ERL             the error number and its line",10
	dc.b "ERROR n              cause error n",10
	dc.b "RESUME               end the handler (see HELP RESUME)",10
	dc.b "Files: 52 bad file number, 53 not found, 54 bad mode, 55 already open, 57 I/O,",10
	dc.b "58 exists, 61 disk full, 62 past end, 64 bad name, 67 too many files,",10
	dc.b "68 no device, 70 permission denied, 76 path not found",10
	dc.b 0
	dc.b "LABELS",0,0
	dc.b "LABELS",10
	dc.b "List the *labels and their lines. A line starting with *name can be used",10
	dc.b "instead of a line number: GOTO *LOOP, GOSUB *DRAW.",10
	dc.b 0
	dc.b "ARRAYS",0,0
	dc.b "ARRAYS",10
	dc.b "List the arrays: their dimensions, elements and bytes.",10
	dc.b 0
	dc.b "AND",0,"OR",0,"XOR",0,"NOT",0,0
	dc.b "AND, OR, XOR, NOT",10
	dc.b "Bitwise on 64 bit integers, and logical with comparisons (true is -1).",10
	dc.b "  IF A > 0 AND B > 0 THEN ...      PRINT 5 OR 2      (7)",10
	dc.b 0
	dc.b "MOD",0,0
	dc.b "a MOD b    the remainder of a ",92," b, with the sign of a:  -7 MOD 3 = -1",10
	dc.b 0
	dc.b "TAB",0,"SPC",0,0
	dc.b "TAB(n) / SPC(n)   in PRINT: move to column n (0 = the first) / print n spaces",10
	dc.b 0
	dc.b "SGN",0,0
	dc.b "SGN(x)     -1, 0 or 1",10
	dc.b 0
	dc.b "INT",0,0
	dc.b "INT(x)     the largest integer not above x: INT(-3.2) = -4",10
	dc.b "INT(s$)    a string as a number (0 if it isn't one)",10
	dc.b 0
	dc.b "FIX",0,0
	dc.b "FIX(x)     the integer part, toward zero: FIX(-3.7) = -3",10
	dc.b 0
	dc.b "CINT",0,0
	dc.b "CINT(x)    rounded to the nearest integer: CINT(2.5) = 3",10
	dc.b 0
	dc.b "ABS",0,0
	dc.b "ABS(x)     absolute value",10
	dc.b 0
	dc.b "SQR",0,0
	dc.b "SQR(x)     square root",10
	dc.b 0
	dc.b "ROOT",0,0
	dc.b "ROOT(x, n)   the nth root: ROOT(27, 3) = 3, ROOT(-8, 3) = -2",10
	dc.b 0
	dc.b "RND",0,0
	dc.b "RND or RND(x)   a random number, 0 <= r < 1",10
	dc.b 0
	dc.b "IRND",0,0
	dc.b "IRND(n)    a random integer from 0 to n-1:  IRND(6) + 1 is a die",10
	dc.b 0
	dc.b "RNDBYTE",0,0
	dc.b "RNDBYTE()  a random byte, 0-255",10
	dc.b 0
	dc.b "LOG",0,"LN",0,0
	dc.b "LOG(x), LN(x)   natural logarithm",10
	dc.b 0
	dc.b "LOG10",0,0
	dc.b "LOG10(x)   base 10 logarithm",10
	dc.b 0
	dc.b "EXP",0,0
	dc.b "EXP(x)     e to the power x",10
	dc.b 0
	dc.b "SIN",0,"COS",0,"TAN",0,0
	dc.b "SIN(x), COS(x), TAN(x)   x in radians",10
	dc.b 0
	dc.b "ATN",0,"ASN",0,"ACS",0,0
	dc.b "ATN(x), ASN(x), ACS(x)   arctangent, arcsine, arccosine (radians)",10
	dc.b 0
	dc.b "PI",0,0
	dc.b "PI         3.14159265358979324",10
	dc.b 0
	dc.b "PEEK",0,0
	dc.b "PEEK(address)   the byte at a 24 bit address",10
	dc.b 0
	dc.b "FRE",0,0
	dc.b "FRE(0)     free memory in bytes",10
	dc.b "FRE(1)     shapes' pixels     FRE(2)  the tile set and map",10
	dc.b "FRE(3)     sounds (and their directory)",10
	dc.b "FRE(4)     memory for them all: past HIMEM (if below the sprite area) to",10
	dc.b "           the area's end",10
	dc.b "FRE(5)     how much of it is still free",10
	dc.b "Lowering HIMEM gives shapes, tiles and sounds more room.",10
	dc.b 0
	dc.b "POS",0,0
	dc.b "POS(0)     the cursor's column (0 = the first)",10
	dc.b 0
	dc.b "LEN",0,0
	dc.b "LEN(s$)    the length of a string",10
	dc.b 0
	dc.b "ASC",0,0
	dc.b "ASC(s$)    the code of the first character",10
	dc.b 0
	dc.b "VAL",0,0
	dc.b "VAL(s$)    the number at the start of s$ (0 if none): VAL(",34,"3.5kg",34,") = 3.5",10
	dc.b 0
	dc.b "CHR$",0,0
	dc.b "CHR$(n)    the character with code n (0-255)",10
	dc.b 0
	dc.b "STR$",0,0
	dc.b "STR$(n)    a number as a string, as PRINT shows it: STR$(12) = ",34," 12",34,10
	dc.b 0
	dc.b "LEFT$",0,0
	dc.b "LEFT$(s$, n)    the first n characters",10
	dc.b 0
	dc.b "RIGHT$",0,0
	dc.b "RIGHT$(s$, n)   the last n characters",10
	dc.b 0
	dc.b "MID$",0,0
	dc.b "MID$(s$, start [, n])         n characters from position start (1 = the first)",10
	dc.b "MID$(var$, start [, n]) = x$  as a statement: replace characters in var$",10
	dc.b 0
	dc.b "HEX$",0,0
	dc.b "HEX$(n)    n in hex: HEX$(255) = ",34,"FF",34," (negative: 64 bit two's complement)",10
	dc.b 0
	dc.b "DEC",0,0
	dc.b "DEC(s$)    a hex string's value: DEC(",34,"FF",34,") = 255 ($, 0x, &H or h allowed)",10
	dc.b 0
	dc.b "INSTR",0,0
	dc.b "INSTR([start,] s$, find$)   where find$ is in s$ (1 = the first), or 0",10
	dc.b 0
	dc.b "STRING$",0,0
	dc.b "STRING$(n, c)   n copies of a character (a code or a string)",10
	dc.b 0
	dc.b "SPACE$",0,0
	dc.b "SPACE$(n)  n spaces",10
	dc.b 0
	dc.b "UCASE$",0,"LCASE$",0,0
	dc.b "UCASE$(s$), LCASE$(s$)   upper / lower case",10
	dc.b 0
	dc.b "INKEY$",0,0
	dc.b "INKEY$     the key waiting, or ",34,34," (it doesn't wait)",10
	dc.b 0
	dc.b "TIMEGET",0,"TIME$",0,"TIMEYEAR",0,"TIMEMONTH",0,"TIMEDOM",0,"TIMEDOW",0,"TIMEHOUR",0,"TIMEMINUTE",0,"TIMESECOND",0,"TIMEMS",0,"TIMEEPOCH",0,0
	dc.b "TIMEGET reads the clock; then (all from that moment, local time):",10
	dc.b "  TIME$  ",34,"2026-11-27T17:43:36.311",34,"    TIMEYEAR   TIMEMONTH (0-11)",10
	dc.b "  TIMEDOM (1-31)   TIMEDOW (0-6, 0 = Sunday)   TIMEHOUR   TIMEMINUTE",10
	dc.b "  TIMESECOND   TIMEMS (0-999)   TIMEEPOCH (seconds since 1970, UTC)",10
	dc.b "For timing use TIMEEPOCH * 1000 + TIMEMS (TIMEMS alone starts again each",10
	dc.b "second).",10
	dc.b 0
	dc.b "PACK",0,"UNPACK",0,0
	dc.b "PACK address     write the program, packed, at address (any free RAM from",10
	dc.b "                 $10000 to $DE7FFF outside BASIC's block; $DE0000 is always",10
	dc.b "                 free, $D00000 unless shapes, tiles or sounds fill it)",10
	dc.b "                 and say how many bytes it took",10
	dc.b "UNPACK address   replace the program with one packed there (checked first;",10
	dc.b "                 the variables are cleared)",10
	dc.b "Save a pack with bsave and load it back with bload:",10
	dc.b "  PACK &HD00000   ...   bsave -a D00000h -l <bytes> prog.pak",10
	dc.b "  bload -a D00000h prog.pak   ...   UNPACK &HD00000",10
	dc.b 0
	dc.b "MLIST",0,"INGEST",0,0
	dc.b "MLIST address    the listing (as LIST shows it, lines ending with a line",10
	dc.b "                 feed) at address, then a zero byte; says how long it is",10
	dc.b "INGEST address   merge the text at address (up to a zero byte) into the",10
	dc.b "                 program, as if typed: numbered lines go in, a number on its",10
	dc.b "                 own deletes that line (variables are cleared afterwards)",10
	dc.b "Edit a program as text with bsave/bload: MLIST &HD00000, bsave it, edit it,",10
	dc.b "end it with a zero byte, bload it back, then NEW: INGEST &HD00000.",10
	dc.b 0
	dc.b "FILES",0,"OPEN",0,"CLOSE",0,"WRITE",0,"EOF",0,"LOF",0,0
	dc.b "OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n    n = 1-8; OUTPUT empties the file",10
	dc.b "CLOSE [[#]n, ...]   (alone: all)      PRINT #n, items    PRINT #n, USING ...",10
	dc.b "WRITE [#n,] items   strings quoted, commas between   INPUT #n, vars",10
	dc.b "LINE INPUT #n, a$   EOF(n) -1 at the end   LOF(n) the length in bytes",10
	dc.b "Text files (TXT, lines end with a return). See HELP KILL, CATALOG, ERROR.",10
	dc.b "  OPEN ",34,"LOG",34," FOR APPEND AS #1: PRINT #1, TIME$: CLOSE #1",10
	dc.b 0
	dc.b "KILL",0,"NAME",0,"MKDIR",0,"RMDIR",0,"PREFIX",0,"CATALOG",0,"FILER",0,"TYPE",0,0
	dc.b "KILL path$   NAME old$ AS new$   MKDIR path$   RMDIR path$",10
	dc.b "PREFIX [path$]  set the prefix (alone: print it)   CATALOG [path$]  list",10
	dc.b "TYPE path$      show a file as text (space for more, another key stops)",10
	dc.b "FILER           the ROM filer (O volumes, P prefix, C catalog, D delete,",10
	dc.b "                R rename, M mkdir, CO copy, S/L save/load memory, T type,",10
	dc.b "                E edit a text file, Q quits)",10
	dc.b "Paths: /VOL/DIR/NAME, or partial (from the prefix).",10
	dc.b 0
	dc.b "SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0,0
	dc.b "SAVE path$    the program to disk: a BAS file, as PACK packs it",10
	dc.b "LOAD path$    a program SAVE made (the variables are cleared, files closed)",10
	dc.b "SAVETEXT path$  the program as a text file (TXT), as LIST shows it",10
	dc.b "LOADTEXT path$  a text file's numbered lines become the program (as INGEST)",10
	dc.b 0
	dc.b "BEEP",0,0
	dc.b "BEEP frequency, ms [, volume [, pan]]   a sine wave: 1-7000 Hz, for",10
	dc.b "       0-30000 ms (it waits; Ctrl-Z stops it), volume 0-65535 (45056 if not",10
	dc.b "       given), pan -32768 (left) to 32767 (right; 0 the middle if not given).",10
	dc.b "       Voice 31 of the sound (docs/audio.md), fconsole only; elsewhere it's",10
	dc.b "       silent but still waits.",10
	dc.b "  FOR F = 200 TO 1000 STEP 100: BEEP F, 50, 65535, (F - 600) * 80: NEXT",10
	dc.b 0
	dc.b "SLEEP",0,0
	dc.b "SLEEP ms   wait ms milliseconds (0 to 4294967295), by the clock; Ctrl-Z",10
	dc.b "           stops it.   SLEEP 500   SLEEP(1000)",10
	dc.b "  FOR I = 1 TO 5: PRINT I: SLEEP 1000: NEXT",10
	dc.b 0
	dc.b "EDIT",0,0
	dc.b "EDIT   the program in the screen editor (80 or 160 columns; docs/editor.md).",10
	dc.b "       ^O X ends it, and the text becomes the program again (a line with",10
	dc.b "       an error is reported and skipped). Arrows or ^E ^X ^S ^D move,",10
	dc.b "       Delete/^G delete, ^Y deletes a line, ^O and ^Q show their menus.",10
	dc.b "       ^O S save, ^O L load (in place of the text), ^O R read in. Mouse: a",10
	dc.b "       click moves the cursor, a drag marks a block, the wheel scrolls.",10
	dc.b 0
	dc.b "HELP",0,0
	dc.b "HELP            the whole manual (space for more, any other key stops)",10
	dc.b "HELP keyword    help on one keyword:  HELP PRINT, HELP MID$",10
	dc.b "HELP VARIABLES  types and limits     HELP OPERATORS    HELP KEYWORDS",10
	dc.b 0
	dc.b 0
	even
; HELPTAB end


; the manual (BASIC_README), as it is, ending with a zero
manual:
	incbin "BASIC_README"
	dc.b 0
	even

	dc.b "END OF BASIC"
	even

; the font (made by a script): for each character from 32 to 126, then a box for
; anything else: its width (1-8 pixels), then 9 rows (bit 7 is the left pixel).
; rows 0-6 are above the baseline, 7-8 below it; letters are 1 pixel apart
	cnop 0,256
font:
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
fontend:

	even

; ---------------------------------------------------------------- sprites

; Shapes (pictures, 0-255) and the hardware sprites (0-62), for modes 4-6
; (docs/basic-sprites.md). Everything lives in the sprite area (D_SPRAREA, D_SPRLEN; by
; default $DD8000-$DDFFFF, ending at ASSETMEM), whose fixed parts are at its top, counted back from its end E:
;   E-SH_SIZE   the header (ours, big endian): "SHPS", the start, the length, the floor
;               (the lowest address the area may use) and the free end (shapes' pixels
;               are allocated downwards from here)
;   +SH_TAB     the hardware's sprite table (little endian, as the hardware reads it):
;               the count (63), a pad byte, then 63 records of 18 bytes, linked in order:
;               +0 size (0: no shape), +1 $C0 shown (pixels at a pointer) or 0 hidden,
;               +2 1 copy / 2 XOR, +3 the shape's number (ours), +4 x, +6 y, +8 the next
;               record, +12 the see-through color, +14 the pixels' address
;   +SH_DIR     the shape directory: 256 entries of 8 bytes (ours, big endian): +0 size
;               (0: no shape), +1 1 if its pixels were allocated in the area by SHAPE or
;               SHAPEGRAB (they can be reused), +2 the see-through color, +4 the pixels
; The pixels are always little endian words ($0RGB), as the hardware and the sprite
; editor's files have them. A table loaded by LOADSHAPES (or taken by SPRITEMEM address)
; stays where it is, and its shapes point into it.

SPR_AREA	equ	$dd8000		; the default sprite area
SPR_LEN		equ	$8000
SPMAGIC		equ	$53485055	; "SHPU" (SHPS before the tiles, SHPT before the sound: an
					; old area is set up again)
SH_START	equ	4
SH_LEN		equ	8
SH_FLOOR	equ	12
SH_FREE		equ	16
SH_RAISE	equ	20		; .l the floor raised by things at an address (0: not)
SH_OFREE	equ	24		; .l SHAPECLEAR: where the used part started before
SH_TAB		equ	32
SH_REC		equ	34
SH_DIR		equ	1168
SH_LAY		equ	3216		; the tile layer's parameter block (24 bytes, little endian)
SH_TCNT		equ	3240		; .l how many tiles the tile set has (0: no tile set)
SH_MSZ		equ	3244		; .l the tile size LOADMAP's file gave (for SAVEMAP), or 0
SH_SDIR		equ	3248		; .l the sound directory (0: none yet)
SH_SIZE		equ	3252
NSND		equ	256		; sounds 0-255: their directory entries (BASIC's byte order)
SD_ADDR		equ	0		; .l the first sample (0: no sound)
SD_LEN		equ	4		; .l how many samples
SD_LS		equ	8		; .l the loop's first sample
SD_LE		equ	12		; .l the sample after the loop (0: no loop)
SD_RATE		equ	16		; .w samples a second
SD_AREA		equ	18		; .b 1: its memory is in the area (it may be reused)
SD_SIZE		equ	20
NSPR		equ	63
SR_SIZE		equ	18
SPRMAXF		equ	2+64*(14+2048)	; the biggest sprite table file
SPRMINF		equ	2+14+128	; the smallest

; a long D0 <-> little endian (bytes reversed). Keeps the rest
lel:
	ror.w #8,d0
	swap d0
	ror.w #8,d0
	rts

; A4 = the sprite area's header, D0 its start, D1 its length (not checked)
spaddr:
	move.l D_SPRAREA(a6),d0
	move.l D_SPRLEN(a6),d1
	btst #0,d0			; (sensible? a block from an older BASIC may not have them)
	bne .def
	btst #0,d1
	bne .def
	cmp.l #$1000,d1
	bcs .def
	cmp.l #$10000,d0
	bcs .def
	move.l d0,a4
	add.l d1,a4
	cmpa.l #MLI_FBUFS,a4
	bhi .def
	sub.w #SH_SIZE,a4
	rts
.def:
	move.l #SPR_AREA,d0
	move.l #SPR_LEN,d1
	move.l d0,D_SPRAREA(a6)
	move.l d1,D_SPRLEN(a6)
	move.l d0,a4
	add.l d1,a4
	sub.w #SH_SIZE,a4
	rts

; Z set if the area at A4 (from spaddr) has been set up. Keeps all
spvalid:
	cmp.l #SPMAGIC,(a4)
	bne .r
	cmp.l SH_START(a4),d0
	bne .r
	cmp.l SH_LEN(a4),d1
.r:
	rts

; A4 = the sprite area's header; an empty one is set up if there isn't one. Keeps all but
; D0-D1/A4
sparea:
	bsr spaddr
	bsr spvalid
	bne spinit
	; fall into spsetfl

; SH_FLOOR, the lowest address the area hands out: its base (just past HIMEM when HIMEM
; is below the area, so lowering HIMEM gives the area room to grow down; else its start),
; or higher if something at an address is in the way (SH_RAISE). Keeps all but D0-D1
spsetfl:
	move.l D_HIMEM(a6),d0
	addq.l #2,d0
	and.b #$fe,d0
	move.l SH_START(a4),d1
	cmp.l d1,d0
	bls .b
	move.l d1,d0
.b:
	move.l SH_RAISE(a4),d1
	cmp.l d0,d1
	bls .s
	move.l d1,d0
.s:
	move.l d0,SH_FLOOR(a4)
	rts

; a cold start: the sprites off, the sprite area empty
spcold:
	clr.b D_SPRF(a6)
	clr.b IO_SPRON
	move.b #0,IO_SND_ON		; (the sound off)
	bsr spaddr
	; fall into spinit

; set up an empty sprite area: header A4, start D0, length D1. Keeps all but D0-D1/A4
spinit:
	movem.l d2/a0,-(sp)
	move.b #0,IO_SND_ALLOFF		; (every sound is forgotten)
	move.l #SPMAGIC,(a4)
	move.l d0,SH_START(a4)
	move.l d1,SH_LEN(a4)
	move.l d0,SH_FLOOR(a4)
	move.l a4,SH_FREE(a4)
	clr.l 20(a4)
	clr.l 24(a4)
	clr.l 28(a4)
	move.w #NSPR*256,SH_TAB(a4)	; the count, a pad byte
	lea SH_REC(a4),a0
	moveq #NSPR-1,d2
.r:
	move.l #$00000100,(a0)		; no shape, hidden, copy
	clr.l 4(a0)
	move.l a0,d0
	add.l #SR_SIZE,d0
	tst.w d2
	bne .n
	moveq #0,d0			; (the last)
.n:
	bsr lel
	move.l d0,8(a0)
	clr.w 12(a0)
	clr.l 14(a0)
	lea SR_SIZE(a0),a0
	dbra d2,.r
	lea SH_DIR(a4),a0
	move.w #511+9,d2		; (and the layer's block, the tile count, the map's size, the
					; sound directory)
.d:
	clr.l (a0)+
	dbra d2,.d
	move.w #$ff7f,SH_LAY+12(a4)	; the window: rows 0 to 32766 (the whole screen)
	bsr layoff
	movem.l (sp)+,d2/a0
	bra sprhw			; (the mouse cursor linked, the table shown if SPRITES 1)

; RUN, NEW, CLEAR (clear_all): every sprite hidden, the sprites off. Keeps all
spclear:
	clr.b D_SPRF(a6)
	bsr sprhw
	bsr layoff
	movem.l d0-d2/a0/a4,-(sp)
	bsr spaddr
	bsr spvalid
	bne .r
	clr.b SH_LAY(a4)		; (the layer off)
	lea SH_REC+1(a4),a0
	moveq #NSPR-1,d2
.l:
	clr.b (a0)
	lea SR_SIZE(a0),a0
	dbra d2,.l
.r:
	movem.l (sp)+,d0-d2/a0/a4
	rts

; D1 = a shape number -> A1 = its directory entry (Illegal function call if not 0-255).
; Keeps all but D0/A1
shpent:
	cmp.l #256,d1
	bcc spfc
	move.l d1,d0
	lsl.w #3,d0
	lea SH_DIR(a4),a1
	add.w d0,a1
	rts

; the same, and the shape must exist
shpneed:
	bsr shpent
	tst.b (a1)
	beq spfc
	rts

; D1 = a sprite number -> A0 = its record (Illegal function call if not 0-62). Keeps all
; but D0/A0
sprent:
	cmp.l #NSPR,d1
	bcc spfc
	move.w d1,d0
	mulu #SR_SIZE,d0
	lea SH_REC(a4),a0
	add.l d0,a0
	rts

; D1 must be a 16 bit signed number (a coordinate)
spcoord:
	move.l d0,-(sp)
	move.w d1,d0
	ext.l d0
	cmp.l d1,d0
	bne spfc
	move.l (sp)+,d0
	rts

spfc:
	ERROR E_FC
spom:
	ERROR E_OM
spsn:
	ERROR E_SN

; record A0 shows shape D2.B (directory entry A1): its size, color, pixels. Keeps all
setrec:
	move.l d0,-(sp)
	move.b d2,3(a0)
	move.w 2(a1),d0
	ror.w #8,d0
	move.w d0,12(a0)
	move.l 4(a1),d0
	bsr lel
	move.l d0,14(a0)
	move.b (a1),(a0)
	move.l (sp)+,d0
	rts

; shape D2.B has changed (or gone): the sprites showing it follow. Keeps all
sprefresh:
	movem.l d0-d3/a0-a1,-(sp)
	moveq #0,d0
	move.b d2,d0
	lsl.w #3,d0
	lea SH_DIR(a4),a1
	add.w d0,a1
	lea SH_REC(a4),a0
	moveq #NSPR-1,d3
.l:
	tst.b (a0)
	beq .n
	cmp.b 3(a0),d2
	bne .n
	tst.b (a1)
	bne .set
	clr.b 1(a0)			; the shape is gone: hidden, no shape
	clr.b (a0)
	bra .n
.set:
	bsr setrec
.n:
	lea SR_SIZE(a0),a0
	dbra d3,.l
	movem.l (sp)+,d0-d3/a0-a1
	rts

; size D0.B -> D0.L = the bytes of its pixels. Keeps the rest
pixbytes:
	and.l #$ff,d0
	mulu d0,d0
	add.l d0,d0
	rts

; shape entry A1 gets new pixels of size D3 (allocated in the area, or its own old ones if
; they're big enough). Out of memory if there's no room. Keeps all but D0/A0
shpalloc:
	tst.b (a1)
	beq .new
	tst.b 1(a1)
	beq .new
	cmp.b (a1),d3
	bls .set			; (its own, and big enough)
.new:
	move.l d3,d0
	bsr pixbytes
	move.l SH_FREE(a4),a0
	sub.l d0,a0
	cmpa.l SH_FLOOR(a4),a0
	bcs spom
	move.l a0,SH_FREE(a4)
	move.l a0,4(a1)
	move.b #1,1(a1)
.set:
	move.b d3,(a1)
	rts

; forget every shape with pixels in D0..D1-1 (and hide the sprites showing them). Keeps all
spforget:
	movem.l d2-d4/a1,-(sp)
	lea SH_DIR(a4),a1
	moveq #0,d2
.l:
	tst.b (a1)
	beq .n
	move.l 4(a1),d3			; its pixels: D3..D4-1
	move.l d0,-(sp)
	move.b (a1),d0
	bsr pixbytes
	move.l d0,d4
	move.l (sp)+,d0
	add.l d3,d4
	cmp.l d1,d3
	bcc .n
	cmp.l d0,d4
	bls .n
	clr.b (a1)
	bsr sprefresh
.n:
	addq.l #8,a1
	addq.w #1,d2
	cmp.w #256,d2
	bcs .l
	movem.l (sp)+,d2-d4/a1
	rts

; may D0..D1-1 be written? D2.B = 1 to leave the sprite area out of it. If not:
; ?Protected memory (naming what's in the way). Keeps all but A0
sprotect:
	movem.l d3-d4,-(sp)
	cmp.l #$10000,d0
	bcs .sys
	move.l a6,d3			; BASIC's block
	move.l D_HIMEM(a6),d4
	cmp.l d4,d0
	bhi .nb
	cmp.l d3,d1
	bhi pmerr0
.nb:
	btst #0,d2
	bne .na
	move.l SH_FREE(a4),d3		; the area's used part
	move.l SH_START(a4),d4
	add.l SH_LEN(a4),d4
	cmp.l d4,d0
	bcc .na
	cmp.l d3,d1
	bls .na
	subq.l #1,d4
	lea pm_area(pc),a0
	bra pmerr
.na:
	btst #1,d2			; the tile set (unless it is being replaced)
	bne .nt
	bsr tsrange
	lea pm_tset(pc),a0
	bsr spovl
.nt:
	btst #2,d2			; the tile map (likewise)
	bne .nm
	bsr tmrange
	lea pm_tmap(pc),a0
	bsr spovl
.nm:
	btst #3,d2			; the sounds at addresses (likewise)
	bne .nn
	jsr sndovl
.nn:
	cmp.l #MLI_FBUFS,d1
	bhi .buf
	movem.l (sp)+,d3-d4
	rts
.sys:
	moveq #0,d3
	move.l #$ffff,d4
	lea pm_sys(pc),a0
	bra pmerr
.buf:
	move.l #MLI_FBUFS,d3
	move.l #$ffffff,d4
	lea pm_buf(pc),a0
	bra pmerr
pmerr0:
	lea pm_blk(pc),a0
; ?Protected memory: A0 = what, D3-D4 = where
pmerr:
	move.l a0,D_PMWHAT(a6)
	move.l d3,D_PMLO(a6)
	move.l d4,D_PMHI(a6)
	ERROR E_PM

pm_sys:
	dc.b "the system's memory",0
pm_blk:
	dc.b "BASIC's block",0
pm_area:
	dc.b "the sprite area",0
pm_buf:
	dc.b "buffers, video and ROM",0
pm_shp:
	dc.b "shapes in use",0
pm_tset:
	dc.b "the tile set",0
pm_tmap:
	dc.b "the tile map",0
	even

; HIMEM, LOMEM: may BASIC's block be D0..D1 (the last byte)? Not over the sprite area or
; a shape's pixels: ?Protected memory. Keeps all
spblock:
	movem.l d0-d4/a0-a1/a4,-(sp)
	move.l d0,d2
	move.l d1,d3
	addq.l #1,d3			; D2..D3-1
	bsr spaddr
	bsr spvalid
	bne .r
	move.l d0,d4			; the area: D0..D4-1 (from its used part's start if
	add.l d1,d4			; it has grown below its start)
	move.l SH_FREE(a4),d1
	cmp.l d0,d1
	bcc .lo
	move.l d1,d0
.lo:
	cmp.l d4,d2
	bcc .sh
	cmp.l d0,d3
	bls .sh
	move.l d0,d3
	subq.l #1,d4
	lea pm_area(pc),a0
	bra pmerr
.sh:
	lea SH_DIR(a4),a1
	move.w #255,d1
.l:
	tst.b (a1)
	beq .n
	move.b (a1),d0
	bsr pixbytes
	move.l 4(a1),d4
	add.l d4,d0			; its pixels: 4(a1)..D0-1
	cmp.l d0,d2
	bcc .n
	cmp.l 4(a1),d3
	bls .n
	move.l 4(a1),d3
	move.l d0,d4
	subq.l #1,d4
	lea pm_shp(pc),a0
	bra pmerr
.n:
	addq.l #8,a1
	dbra d1,.l
	move.l d2,d0			; the block: D0..D1-1
	move.l d3,d1
	bsr tsrange			; not over the tile set or the map either
	lea pm_tset(pc),a0
	bsr spovl
	bsr tmrange
	lea pm_tmap(pc),a0
	bsr spovl
	jsr sndovl			; or a sound
.r:
	movem.l (sp)+,d0-d4/a0-a1/a4
	rts

; print what's in the way after a ?Protected memory error: " (what $lo-$hi)"
pmshow:
	tst.l D_PMWHAT(a6)		; nothing recorded (ERROR 41): just the message
	bne .w
	rts
.w:
	jsr pstr
	dc.b " (",0
	even
	move.l D_PMWHAT(a6),a0
	jsr puts
	cmpa.l #pm_snd,a0
	bne .ns
	jsr space			; "sound n"
	moveq #0,d0
	moveq #0,d1
	move.w D_PMSND(a6),d1
	jsr pint
.ns:
	jsr pstr
	dc.b " $",0
	even
	move.l D_PMLO(a6),d1
	bsr phex6
	moveq #'-',d0
	jsr putc
	moveq #'$',d0
	jsr putc
	move.l D_PMHI(a6),d1
	bsr phex6
	clr.l D_PMWHAT(a6)		; shown once: a later ERROR 41 has no range
	moveq #')',d0
	jmp putc

; print D1 as 6 hex digits
phex6:
	lsl.l #8,d1
	moveq #5,d2
.l:
	rol.l #4,d1
	moveq #15,d0
	and.b d1,d0
	add.b #'0',d0
	cmp.b #'9'+1,d0
	bcs .p
	addq.b #7,d0
.p:
	jsr putc
	dbra d2,.l
	rts

; is there a sprite table at A0 (as the sprite editor makes them: a count of 1-64, then
; sprites of 8, 16 or 32 with their pixels, each +8 the next one's offset or address, 0 for
; the last), no longer than D4 bytes (0: any length)? Carry clear if so, D5 = the count,
; D6 = its length. Keeps all but D0-D3/D5-D6
spcheck:
	moveq #0,d5
	move.b (a0),d5
	beq .bad
	cmp.w #64,d5
	bhi .bad
	moveq #2,d6			; the offset of this sprite
	moveq #0,d3			; its number
.l:
	moveq #0,d0
	move.b (a0,d6.l),d0
	cmp.b #8,d0
	beq .s
	cmp.b #16,d0
	beq .s
	cmp.b #32,d0
	bne .bad
.s:
	btst #6,1(a0,d6.l)		; pixels at a pointer: not a table of ours
	bne .bad
	bsr pixbytes
	add.l #14,d0
	move.l d6,d2
	add.l d0,d2			; the next one's offset
	move.b 11(a0,d6.l),d1		; +8, little endian
	lsl.l #8,d1
	move.b 10(a0,d6.l),d1
	lsl.l #8,d1
	move.b 9(a0,d6.l),d1
	lsl.l #8,d1
	move.b 8(a0,d6.l),d1
	move.l d2,d6
	addq.w #1,d3
	cmp.w d5,d3
	beq .last
	cmp.l d2,d1			; an offset,
	beq .nx
	add.l a0,d2			; or an address
	cmp.l d2,d1
	bne .bad
.nx:
	tst.l d4
	beq .l
	cmp.l d4,d6
	bcs .l
	bra .bad
.last:
	tst.l d1
	bne .bad
	tst.l d4
	beq .ok
	cmp.l d4,d6
	bhi .bad
.ok:
	andi.b #$fe,ccr
	rts
.bad:
	ori.b #1,ccr
	rts

; the D5 sprites of the table at A0 become shapes D7, D7+1, ... (the shapes must fit:
; checked by the caller). Keeps all but D0-D3/A0-A1
spdefine:
	addq.l #2,a0
	move.l d7,d2
	move.w d5,d3
	subq.w #1,d3
.l:
	moveq #0,d1
	move.b d2,d1
	bsr shpent
	move.b (a0),(a1)		; its size,
	clr.b 1(a1)			; (not our own)
	move.w 12(a0),d0		; its see-through color,
	ror.w #8,d0
	and.w #$fff,d0
	move.w d0,2(a1)
	lea 14(a0),a0
	move.l a0,4(a1)			; its pixels
	bsr sprefresh
	move.b (a1),d0
	bsr pixbytes
	add.l d0,a0
	addq.b #1,d2
	dbra d3,.l
	rts

; the area at A4 overlaps D0..D1-1 below its free end: its floor goes up past D1
spfloor:
	move.l d2,-(sp)
	cmp.l SH_FREE(a4),d0
	bcc .r
	cmp.l SH_RAISE(a4),d1
	bls .r
	move.l d1,d2
	addq.l #1,d2
	and.b #$fe,d2
	move.l d2,SH_RAISE(a4)
	cmp.l SH_FLOOR(a4),d2
	bls .r
	move.l d2,SH_FLOOR(a4)
.r:
	move.l (sp)+,d2
	rts

; Ctrl-Z? (for waits)
spbrk:
	tst.b IO_KEYQ_SIZE
	beq .r
	move.b #BRKKEY,IO_KEYQ_FIND
	tst.b IO_KEYQ_FOUND
	beq.s *+8
	jmp do_break
.r:
	rts

; the tick counter -> D0.L (0-65535)
spticks:
	moveq #0,d0
	move.b IO_TICKS+1,d0
	lsl.w #8,d0
	move.b IO_TICKS,d0
	rts

; ---- the statements

; the sprite statements, from TX_SPRITE on
sprstab:
	dc.l st_sprite,st_spritemove,st_spriteshape,st_spritehide,st_spriteshow,st_shape
	dc.l st_shapeplot,st_shaperow,st_shapegrab,st_loadshapes,st_saveshapes,st_shapeclear
	dc.l st_stamp,st_spritemem,st_frame
	dc.l spsn,spsn,spsn,spsn,spsn			; (50-54: functions)
	dc.l st_tiles,st_tileset,st_loadtiles,spsn,st_tilegrab,st_tilerow,st_tilemap
	dc.l st_loadmap,st_savemap,st_tile,st_maprow,st_scroll,st_tilewindow,st_tilekey
	dc.l spsn					; (69: a function)
	dc.l st_sounds,st_loadsound,st_savesound,st_makesound,st_soundloop,st_soundrate
	dc.l st_soundclear,st_voice,st_trigger,st_release,st_play,st_voiceoff,st_voicerate
	dc.l st_voicevol,st_voicepan,st_voicefilter,st_voicereg,st_voicemute,st_voicesolo
	dc.l st_soundvol,st_soundmix,spsn			; (91: SOUND, only after ON)
	dc.l spsn,spsn,spsn,spsn,spsn,spsn		; (92-97: functions)
; and the functions, from TX_SHAPESIZE on
sprftab:
	dc.l fn_shapesize,fn_spritex,fn_spritey,fn_spritehit,fn_ticks
	dc.l spsn,spsn,spsn,spsn,spsn,spsn,spsn,spsn,spsn	; (55-63: statements)
	dc.l fn_tile,spsn,spsn,spsn,spsn,fn_tileat
	dc.l spsn,spsn,spsn,spsn,spsn,fn_soundrate		; (70-74: statements)
	dc.l spsn,spsn,spsn,spsn,spsn,spsn,spsn,spsn,spsn,spsn	; (76-85)
	dc.l fn_voicereg,spsn,spsn,spsn,spsn,spsn		; (87-91)
	dc.l fn_playing,fn_voicepos,fn_soundlen,fn_soundaddr,fn_soundavail,fn_voiceend

; SPRITES 1 / SPRITES 0: the hardware sprites on (showing our table) or off
st_sprites:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	move.l D_GARG(a6),d0
	cmp.l #2,d0
	bcc spfc
	tst.l d0
	beq .off
	bsr sparea
	st D_SPRF(a6)
	bra sprhw
.off:
	clr.b D_SPRF(a6)
	bra sprhw

; x D_GARG+4*D0, y the next -> the record A0's +4, +6 (little endian)
spxy:
	lsl.w #2,d0
	lea D_GARG(a6),a1
	add.w d0,a1
	move.l (a1)+,d1
	bsr spcoord
	ror.w #8,d1
	move.w d1,4(a0)
	move.l (a1),d1
	bsr spcoord
	ror.w #8,d1
	move.w d1,6(a0)
	rts

; SPRITE n, shape, x, y [, mode]: show sprite n as the shape at x, y (1 copy, 2 XOR)
st_sprite:
	moveq #4,d0
	moveq #5,d1
	jsr gargs
	bsr sparea
	moveq #1,d3			; the mode
	cmp.w #5,D_GCNT(a6)
	bne .m
	move.l D_GARG+16(a6),d3
	subq.l #1,d3
	cmp.l #2,d3
	bcc spfc
	addq.l #1,d3
.m:
	move.l D_GARG+4(a6),d1
	bsr shpneed
	move.l d1,d2
	move.l D_GARG(a6),d1
	bsr sprent
	move.l a1,-(sp)
	moveq #2,d0
	bsr spxy
	move.l (sp)+,a1
	move.b d3,2(a0)
	bsr setrec
	move.b #$c0,1(a0)
	rts

; SPRITEMOVE n, x, y
st_spritemove:
	moveq #3,d0
	moveq #3,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d1
	bsr sprent
	moveq #1,d0
	bra spxy

; SPRITESHAPE n, shape
st_spriteshape:
	moveq #2,d0
	moveq #2,d1
	jsr gargs
	bsr sparea
	move.l D_GARG+4(a6),d1
	bsr shpneed
	move.l d1,d2
	move.l D_GARG(a6),d1
	bsr sprent
	bra setrec

; SPRITEHIDE [n]: hide sprite n, or all of them
st_spritehide:
	jsr stmtend
	beq .all
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d1
	bsr sprent
	clr.b 1(a0)
	rts
.all:
	bsr sparea
	lea SH_REC+1(a4),a0
	moveq #NSPR-1,d2
.l:
	clr.b (a0)
	lea SR_SIZE(a0),a0
	dbra d2,.l
	rts

; SPRITESHOW n: show it again (it must have a shape)
st_spriteshow:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d1
	bsr sprent
	tst.b (a0)
	beq spfc
	move.b #$c0,1(a0)
	rts

; size D_GARG+4*D0 -> D3 (8, 16 or 32, else Illegal function call)
spsize:
	lsl.w #2,d0
	lea D_GARG(a6),a0
	move.l (a0,d0.w),d3
	cmp.l #8,d3
	beq .r
	cmp.l #16,d3
	beq .r
	cmp.l #32,d3
	bne spfc
.r:
	rts

; a color D_GARG+4*D0 -> D5 (0-$FFF, else Illegal function call)
spcolor:
	lsl.w #2,d0
	lea D_GARG(a6),a0
	move.l (a0,d0.w),d5
	cmp.l #$1000,d5
	bcc spfc
	rts

; fill shape A1's pixels with its see-through color. Keeps all but D0-D1/A0
spfill:
	move.l 4(a1),a0
	move.b (a1),d0
	bsr pixbytes
	lsr.l #1,d0
	subq.w #1,d0
	move.w 2(a1),d1
	ror.w #8,d1
.l:
	move.w d1,(a0)+
	dbra d0,.l
	rts

; SHAPE n, size [, key]: an empty shape (all see-through)
st_shape:
	moveq #2,d0
	moveq #3,d1
	jsr gargs
	bsr sparea
	moveq #1,d0
	bsr spsize
	move.l #$f0f,d5
	cmp.w #3,D_GCNT(a6)
	bne .k
	moveq #2,d0
	bsr spcolor
.k:
	move.l D_GARG(a6),d1
	bsr shpent
	move.l d1,d2
	bsr shpalloc
	move.w d5,2(a1)
	bsr spfill
	bra sprefresh

; SHAPEPLOT n, x, y, color: one pixel of the shape
st_shapeplot:
	moveq #4,d0
	moveq #4,d1
	jsr gargs
	bsr sparea
	moveq #3,d0
	bsr spcolor
	move.l D_GARG(a6),d1
	bsr shpneed
	moveq #0,d3
	move.b (a1),d3
	move.l D_GARG+4(a6),d1		; x
	cmp.l d3,d1
	bcc spfc
	move.l D_GARG+8(a6),d0		; y
	cmp.l d3,d0
	bcc spfc
	mulu d3,d0
	add.l d1,d0
	add.l d0,d0
	move.l 4(a1),a0
	ror.w #8,d5
	move.w d5,(a0,d0.l)
	rts

; a hex digit D0.B -> its value (Illegal function call if it isn't one)
sphexd:
	sub.b #'0',d0
	bcs spfc
	cmp.b #10,d0
	bcs .r
	and.b #$df,d0			; (lower case)
	sub.b #'A'-'0',d0
	bcs spfc
	cmp.b #6,d0
	bcc spfc
	add.b #10,d0
.r:
	rts

; SHAPEROW n, row, pixels$: a row of the shape, 3 hex digits a pixel ("..." see-through)
st_shaperow:
	moveq #0,d0
	move.w d0,-(sp)			; parentheses?
	jsr peek
	cmp.b #'(',d0
	bne .a
	addq.l #1,a5
	move.w #1,(sp)
.a:
	jsr evalint
	tst.l d0
	bne spfc
	move.l d1,D_GARG(a6)
	moveq #',',d0
	jsr expect
	jsr evalint
	tst.l d0
	bne spfc
	move.l d1,D_GARG+4(a6)
	moveq #',',d0
	jsr expect
	jsr evalstr
	tst.w (sp)+
	beq .np
	moveq #')',d0
	jsr expect
.np:
	bsr sparea
	move.l D_GARG(a6),d1
	bsr shpneed
	moveq #0,d3
	move.b (a1),d3
	move.l D_GARG+4(a6),d1		; the row
	cmp.l d3,d1
	bcc spfc
	move.l d3,d0
	mulu #3,d0
	cmp.l D_VA+8(a6),d0
	bne spfc
	mulu d3,d1
	add.l d1,d1
	move.l 4(a1),a0
	add.l d1,a0			; the row's pixels
	move.l D_VA+4(a6),a2		; the text
	move.w 2(a1),d4			; the see-through color, little endian
	ror.w #8,d4
	subq.w #1,d3
.p:
	cmp.b #'.',(a2)
	bne .h
	cmp.b #'.',1(a2)
	bne spfc
	cmp.b #'.',2(a2)
	bne spfc
	addq.l #3,a2
	move.w d4,(a0)+
	bra .n
.h:
	moveq #2,d2
	moveq #0,d1
.d:
	move.b (a2)+,d0
	bsr sphexd
	lsl.w #4,d1
	or.b d0,d1
	dbra d2,.d
	ror.w #8,d1
	move.w d1,(a0)+
.n:
	dbra d3,.p
	rts

; SHAPEGRAB n, x, y [, size [, key]]: the shape from the screen (modes 4-6)
st_shapegrab:
	moveq #3,d0
	moveq #5,d1
	jsr gargs
	jsr gsetup
	tst.b D_GDEEP(a6)
	beq spfc
	bsr sparea
	moveq #16,d3
	cmp.w #4,D_GCNT(a6)
	bcs .s
	moveq #3,d0
	bsr spsize
.s:
	move.l D_GARG(a6),d1
	bsr shpent
	move.l d1,d2
	move.l #$f0f,d5			; the key: given, the shape's own, or $F0F
	tst.b (a1)
	beq .k
	move.w 2(a1),d5
.k:
	cmp.w #5,D_GCNT(a6)
	bne .k2
	moveq #4,d0
	bsr spcolor
	move.l D_GARG(a6),d1
	bsr shpent
.k2:
	bsr shpalloc
	move.w d5,2(a1)
	ror.w #8,d5			; (little endian from here on)
	move.l 4(a1),a0
	moveq #0,d6			; the row
.r:
	move.l D_GARG+8(a6),d1
	add.l d6,d1			; the screen's y
	moveq #0,d7			; the column
.c:
	move.l d5,d0
	tst.l d1
	bmi .p
	moveq #0,d4
	move.w D_GH(a6),d4
	cmp.l d4,d1
	bcc .p
	move.l D_GARG+4(a6),d4
	add.l d7,d4			; the screen's x
	bmi .p
	moveq #0,d0
	move.w D_GW(a6),d0
	cmp.l d0,d4
	bcc .p0
	mulu d1,d0
	add.l d4,d0
	add.l d0,d0
	jsr vidbase3
	move.w (a3,d0.l),d0
	and.w #$ff0f,d0
	bra .p
.p0:
	move.l d5,d0
.p:
	move.w d0,(a0)+
	addq.l #1,d7
	cmp.l d3,d7
	bcs .c
	addq.l #1,d6
	cmp.l d3,d6
	bcs .r
	bra sprefresh

; SHAPECLEAR: forget every shape, hide every sprite, free the area's memory
st_shapeclear:
	bsr sparea
spshclr:
	lea SH_DIR(a4),a0
	move.w #511,d2
.d:
	clr.l (a0)+
	dbra d2,.d
	lea SH_REC(a4),a0
	moveq #NSPR-1,d2
.r:
	clr.w (a0)
	lea SR_SIZE(a0),a0
	dbra d2,.r
	move.l SH_FREE(a4),SH_OFREE(a4)	; (tinarea: what was the area's)
	move.l a4,SH_FREE(a4)
	clr.l SH_RAISE(a4)
	bsr spsetfl
	jsr sndshclr			; the sounds in the area: forgotten
	bra tclear			; the tile set and map: forgotten if they were in the area

; STAMP shape, x, y [, opaque]: draw the shape into the picture (modes 4-6) with the
; blitter: see-through pixels left out (or drawn too with opaque = 1)
st_stamp:
	moveq #3,d0
	moveq #4,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d1
	bsr shpneed
	moveq #4,d3			; transparent
	cmp.w #4,D_GCNT(a6)
	bne .o
	move.l D_GARG+12(a6),d0
	cmp.l #2,d0
	bcc spfc
	sub.l d0,d3			; opaque: 3
.o:
	move.l D_GARG+4(a6),d1
	bsr spcoord
	move.l D_GARG+8(a6),d1
	bsr spcoord
	jsr gsetup
	tst.b D_GDEEP(a6)
	beq .r				; modes 0-3: nothing
	move.b d3,IO_BLIT+1		; the mode
	clr.b IO_BLIT+2			; X1, Y1 = 0
	clr.b IO_BLIT+3
	clr.b IO_BLIT+4
	clr.b IO_BLIT+5
	moveq #0,d0
	move.b (a1),d0
	subq.b #1,d0
	move.b d0,IO_BLIT+6		; X2, Y2 = size - 1
	clr.b IO_BLIT+7
	move.b d0,IO_BLIT+8
	clr.b IO_BLIT+9
	move.l D_GARG+4(a6),d0
	move.b d0,IO_BLIT+$a		; DX, DY
	lsr.w #8,d0
	move.b d0,IO_BLIT+$b
	move.l D_GARG+8(a6),d0
	move.b d0,IO_BLIT+$c
	lsr.w #8,d0
	move.b d0,IO_BLIT+$d
	move.l 4(a1),d0
	move.b d0,IO_BLIT+$18		; the source
	lsr.l #8,d0
	move.b d0,IO_BLIT+$19
	lsr.l #8,d0
	move.b d0,IO_BLIT+$1a
	moveq #0,d0
	move.b (a1),d0
	add.w d0,d0
	move.b d0,IO_BLIT+$1b		; the stride
	lsr.w #8,d0
	move.b d0,IO_BLIT+$1c
	move.w 2(a1),d0
	move.b d0,IO_BLIT+$1d		; the see-through color
	lsr.w #8,d0
	move.b d0,IO_BLIT+$1e
	move.b d0,IO_BLIT		; go
.r:
	rts

; FRAME: wait until the console has drawn the next frame (or, with no console that
; draws, for the next tick)
st_frame:
	tst.b IO_VIDCON
	bpl .tick
	bsr spticks
	move.w d0,d3
.w1:
	bsr spbrk			; wait for it to start drawing (at most 6 ticks)
	tst.b IO_VIDBUSY
	bmi .w2
	bsr spticks
	sub.w d3,d0
	cmp.w #6,d0
	bcs .w1
	rts
.w2:
	bsr spticks
	move.w d0,d3
.w3:
	bsr spbrk			; and to finish (at most 6 ticks)
	tst.b IO_VIDBUSY
	bpl .r
	bsr spticks
	sub.w d3,d0
	cmp.w #6,d0
	bcs .w3
.r:
	rts
.tick:
	bsr spticks
	move.w d0,d3
.t:
	bsr spbrk
	bsr spticks
	cmp.w d3,d0
	beq .t
	rts

; LOADSHAPES path$ [, address [, first]]: a sprite table file (BIN) into memory at
; address (or in the sprite area), its sprites shapes first, first+1, ...
st_loadshapes:
	lea -92(sp),sp			; 0: the parameter tables, 24: the path
	lea 24(sp),a1
	jsr getpath
	moveq #-1,d0
	move.l d0,D_GARG(a6)		; no address
	clr.l D_GARG+4(a6)		; first 0
	jsr peek
	cmp.b #',',d0
	bne .go
	addq.l #1,a5
	jsr evaladdr
	tst.l d1
	beq .ar				; 0: the sprite area, as with no address
	btst #0,d1
	bne spfc			; (even)
	move.l d1,D_GARG(a6)
.ar:
	jsr peek
	cmp.b #',',d0
	bne .go
	addq.l #1,a5
	jsr evalint
	tst.l d0
	bne spfc
	cmp.l #256,d1
	bcc spfc
	move.l d1,D_GARG+4(a6)
.go:
	bsr sparea
	move.b #$0a,(sp)		; GET_FILE_INFO: is it a BIN file?
	jsr lspath
	move.l sp,a0
	move.b #$c4,d0
	jsr mli
	beq.s *+8
	jmp ferr
	cmp.b #$06,5(sp)
	bne .bm
	jsr lsopen
	beq.s *+8
	jmp ferr
	move.b d5,D_LSREF(a6)		; (an error now closes it)
	move.b #2,(sp)			; GET_EOF: its length -> D4
	move.b d5,1(sp)
	move.l sp,a0
	move.b #$d1,d0
	jsr mli
	beq.s *+8
	jmp ferr
	moveq #0,d4
	move.b 4(sp),d4
	lsl.l #8,d4
	move.b 3(sp),d4
	lsl.l #8,d4
	move.b 2(sp),d4
	cmp.l #SPRMINF,d4
	bcs spfc
	cmp.l #SPRMAXF,d4
	bhi spfc
	move.l SH_FREE(a4),D_GARG+8(a6)	; (to give back if the table is bad)
	move.l D_GARG(a6),d0
	bmi .area
	move.l d0,d1			; at the address: D0..D1-1
	add.l d4,d1
	moveq #0,d2
	bsr sprotect
	bsr spforget
	bsr spfloor
	move.l d0,a2
	bra .rd
.area:
	move.l d4,d0			; in the area
	addq.l #1,d0
	and.b #$fe,d0
	move.l SH_FREE(a4),a2
	sub.l d0,a2
	cmpa.l SH_FLOOR(a4),a2
	bcs spom
	move.l a2,SH_FREE(a4)
.rd:
	clr.b D_LSREF(a6)		; (lsxfer closes it)
	move.b #$ca,d0			; READ
	jsr lsxfer
	beq.s *+8
	jmp ferr
	move.l a2,a0
	bsr spcheck
	bcs .bad
	move.l D_GARG+4(a6),d7		; first
	move.l d7,d0
	add.l d5,d0
	cmp.l #257,d0
	bcc .bad
	move.l a2,a0
	bsr spdefine
	lea 92(sp),sp
	rts
.bad:
	tst.l D_GARG(a6)
	bpl spfc
	move.l D_GARG+8(a6),SH_FREE(a4)	; (in the area: its memory back)
	bra spfc
.bm:
	ERROR E_BM

; SAVESHAPES path$ [, first [, count]]: shapes as a sprite table file (BIN) the sprite
; editor can open
st_saveshapes:
	lea -160(sp),sp			; (SAVE's frame: the path at 92)
	lea 92(sp),a1
	jsr getpath
	clr.l D_GARG(a6)		; first
	clr.l D_GARG+4(a6)		; count: up to the last shape
	jsr peek
	cmp.b #',',d0
	bne .go
	addq.l #1,a5
	jsr evalint
	tst.l d0
	bne spfc
	cmp.l #256,d1
	bcc spfc
	move.l d1,D_GARG(a6)
	jsr peek
	cmp.b #',',d0
	bne .go
	addq.l #1,a5
	jsr evalint
	tst.l d0
	bne spfc
	tst.l d1
	beq spfc
	move.l d1,D_GARG+4(a6)
.go:
	bsr sparea
	move.l D_GARG+4(a6),d5		; the count
	bne .cn
	move.l #255,d1			; (the last shape there is, from first)
.f:
	bsr shpent
	tst.b (a1)
	bne .fl
	subq.l #1,d1
	cmp.l D_GARG(a6),d1
	bge .f
	bra spfc			; none
.fl:
	move.l d1,d5
	sub.l D_GARG(a6),d5
	addq.l #1,d5
.cn:
	cmp.l #65,d5
	bcc spfc
	move.l D_GARG(a6),d1
	add.l d5,d1
	cmp.l #257,d1
	bcc spfc
	moveq #2,d4			; the file's length (and each shape must be there)
	move.l D_GARG(a6),d1
	move.w d5,d3
	subq.w #1,d3
.len:
	bsr shpneed
	move.b (a1),d0
	bsr pixbytes
	add.l #14,d0
	add.l d0,d4
	addq.l #1,d1
	dbra d3,.len
	jsr lsroom
	move.l D_STRTOP(a6),a2		; it goes in the free memory
	move.l a2,a3
	move.b d5,(a3)+
	clr.b (a3)+
	move.l D_GARG(a6),d1
	move.w d5,d3
	subq.w #1,d3
.sp:
	bsr shpent
	move.b (a1),(a3)		; +0 size, +1 shown, +2 copy, +3 0, +4 x 0, +6 y 0
	move.b #$80,1(a3)
	move.b #1,2(a3)
	clr.b 3(a3)
	clr.b 4(a3)
	clr.b 5(a3)
	clr.b 6(a3)
	clr.b 7(a3)
	move.b (a1),d0
	bsr pixbytes
	move.l d0,d2			; the pixels' bytes
	moveq #0,d0			; +8 the next one's offset (0 for the last)
	tst.w d3
	beq .nx
	move.l a3,d0
	sub.l a2,d0
	add.l d2,d0
	add.l #14,d0
.nx:
	move.b d0,8(a3)
	lsr.l #8,d0
	move.b d0,9(a3)
	lsr.l #8,d0
	move.b d0,10(a3)
	lsr.l #8,d0
	move.b d0,11(a3)
	move.w 2(a1),d0			; +12 the see-through color
	move.b d0,12(a3)
	lsr.w #8,d0
	move.b d0,13(a3)
	lea 14(a3),a3
	move.l 4(a1),a0			; the pixels
	lsr.l #1,d2
	subq.w #1,d2
.px:
	move.b (a0)+,(a3)+
	move.b (a0)+,(a3)+
	dbra d2,.px
	addq.l #1,d1
	dbra d3,.sp
	moveq #$06,d6			; BIN
	jmp savecommon

; SPRITEMEM address: take the sprite table at address as shapes 0, 1, ...
; SPRITEMEM address, length: move the sprite area there (it starts empty)
st_spritemem:
	jsr evaladdr
	btst #0,d1
	bne spfc
	move.l d1,D_GARG(a6)
	jsr peek
	cmp.b #',',d0
	beq .move
	bsr sparea
	move.l D_GARG(a6),a0
	moveq #0,d4
	bsr spcheck
	bcs spfc
	move.l D_GARG(a6),d0
	move.l d0,d1
	add.l d6,d1
	moveq #0,d2
	bsr sprotect
	bsr spforget
	bsr spfloor
	move.l d0,a0
	moveq #0,d7
	bra spdefine
.move:
	addq.l #1,a5
	jsr evalint
	tst.l d0
	bne spfc
	btst #0,d1
	bne spfc
	cmp.l #$1000,d1
	bcs spfc
	cmp.l #$100001,d1
	bcc spfc
spmove:					; (ASSETMEM: D_GARG = the start, D1 = the length)
	move.l d1,D_GARG+4(a6)
	move.l D_GARG(a6),d0
	add.l d0,d1
	moveq #15,d2			; (the area, the tile set, the map and the sounds don't count:
					; they go)
	bsr sprotect
	bsr sparea			; the old area: its shapes go
	bsr spshclr
	clr.l (a4)
	move.l D_GARG(a6),D_SPRAREA(a6)
	move.l D_GARG+4(a6),D_SPRLEN(a6)
	bsr sparea			; the new one, empty
	bra sprhw			; (shown if SPRITES 1)

; ASSETMEM address: move the sprite area (the shapes', tiles' and sounds' memory, which
; fills from its top down) so that its last byte is address; its length stays the same.
; As SPRITEMEM address, length, it starts empty
st_assetmem:
	jsr evaladdr
	addq.l #1,d1			; the end (just past)
	btst #0,d1
	bne spfc
	move.l d1,d2
	bsr spaddr			; D1 = the length
	sub.l d1,d2			; the start
	bcs spfc
	cmp.l #$10000,d2
	bcs spfc
	move.l d2,D_GARG(a6)
	bra spmove

; ASSETMEM: the sprite area's last byte (the top of the assets' memory)
fn_assetmem:
	bsr spaddr
	add.l d0,d1
	subq.l #1,d1
	moveq #0,d0
	jmp setint

; ---- the functions

; ( n ) -> D1 (32 bits, 0 or more: Illegal function call if not)
sparg1:
	moveq #'(',d0
	jsr expect
	jsr evalint
	tst.l d0
	bne spfc
	moveq #')',d0
	jsr expect
	rts

; SHAPESIZE(n): 8, 16, 32, or 0 if there is no shape n
fn_shapesize:
	bsr sparg1
	move.l d1,-(sp)
	bsr sparea
	move.l (sp)+,d1
	bsr shpent
	moveq #0,d1
	move.b (a1),d1
	moveq #0,d0
	jmp setint

; SPRITEX(n), SPRITEY(n)
fn_spritex:
	moveq #4,d0
	bra spxyfn
fn_spritey:
	moveq #6,d0
spxyfn:
	move.w d0,-(sp)
	bsr sparg1
	move.l d1,-(sp)
	bsr sparea
	move.l (sp)+,d1
	move.w (sp)+,d2
	bsr sprent
	move.w (a0,d2.w),d1
	ror.w #8,d1
	ext.l d1
	smi d0
	ext.w d0
	ext.l d0
	jmp setint

; SPRITEHIT(a, b): -1 if they touch; SPRITEHIT(a): the lowest numbered sprite touching a,
; or -1
fn_spritehit:
	moveq #'(',d0
	jsr expect
	jsr evalint
	tst.l d0
	bne spfc
	move.l d1,-(sp)
	moveq #-1,d0
	move.l d0,-(sp)			; no b
	jsr peek
	cmp.b #',',d0
	bne .e
	addq.l #1,a5
	jsr evalint
	tst.l d0
	bne spfc
	move.l d1,(sp)
.e:
	moveq #')',d0
	jsr expect
	bsr sparea
	move.l (sp)+,d7
	move.l (sp)+,d1
	bsr sprent
	move.l a0,a2			; a
	tst.l d7
	bmi .any
	move.l d7,d1
	bsr sprent
	move.l a0,a1
	move.l a2,a0
	bsr sphit
	neg.l d0			; -1 or 0
	move.l d0,d1
	jmp setint
.any:
	moveq #0,d7
.l:
	move.l d7,d1
	bsr sprent
	cmpa.l a0,a2
	beq .n
	move.l a0,a1
	move.l a2,a0
	bsr sphit
	tst.l d0
	bne .f
.n:
	addq.l #1,d7
	cmp.l #NSPR,d7
	bcs .l
	moveq #-1,d7
.f:
	move.l d7,d1
	smi d0
	ext.w d0
	ext.l d0
	jmp setint

; TICKS: the 60 Hz tick counter (0-65535)
fn_ticks:
	jsr peek
	cmp.b #'(',d0
	bne .g
	addq.l #1,a5
	moveq #')',d0
	jsr expect
.g:
	bsr spticks
	move.l d0,d1
	moveq #0,d0
	jmp setint

; a record's x (D0 = 4) or y (6) at A0 -> D1 (signed). Keeps the rest
sprpos:
	move.w (a0,d0.w),d1
	ror.w #8,d1
	ext.l d1
	rts

; do sprites A0 and A1 touch (a pixel of both that isn't see-through in the same place;
; hidden sprites touch nothing)? D0 = 1 if so, else 0. Keeps the rest
sphit:
	movem.l d1-d7/a0-a4,-(sp)
	tst.b (a0)
	beq .no
	tst.b 1(a0)
	bpl .no
	tst.b (a1)
	beq .no
	tst.b 1(a1)
	bpl .no
	; across: D2 = the first column of both, D3 = past the last
	moveq #4,d0
	bsr sprpos
	move.l d1,d4			; a's x
	exg a0,a1
	bsr sprpos
	exg a0,a1
	move.l d1,d5			; b's x
	bsr .span
	bcs .no
	move.l d2,d6			; across: first, width
	move.l d3,d7
	sub.l d2,d7
	sub.l d4,d2			; a's column there
	sub.l d5,d6			; b's column there
	movem.l d2/d6-d7,-(sp)
	moveq #6,d0
	bsr sprpos
	move.l d1,d4			; a's y
	exg a0,a1
	bsr sprpos
	exg a0,a1
	move.l d1,d5			; b's y
	bsr .span
	movem.l (sp)+,d0/d6-d7		; (D0 = a's column, D6 = b's, D7 = the width)
	bcs .no
	sub.l d2,d3			; the height
	move.l d2,d1
	sub.l d4,d1			; a's row
	sub.l d5,d2			; b's row
	; a's first pixel: A2, row step D4; b's: A3, D5
	moveq #0,d4
	move.b (a0),d4
	mulu d4,d1
	add.l d0,d1
	add.l d1,d1
	move.l 14(a0),d0
	bsr lel
	move.l d0,a2
	add.l d1,a2
	moveq #0,d5
	move.b (a1),d5
	mulu d5,d2
	add.l d6,d2
	add.l d2,d2
	move.l 14(a1),d0
	bsr lel
	move.l d0,a3
	add.l d2,a3
	add.l d4,d4
	add.l d5,d5
	move.w 12(a0),d1		; the keys, as the pixels are read
	and.w #$ff0f,d1
	move.w 12(a1),d2
	and.w #$ff0f,d2
	subq.w #1,d3
	subq.w #1,d7
.r:
	move.l a2,a0
	move.l a3,a1
	move.w d7,d6
.c:
	move.w (a0)+,d0
	and.w #$ff0f,d0
	cmp.w d1,d0
	beq .s
	move.w (a1),d0
	and.w #$ff0f,d0
	cmp.w d2,d0
	bne .yes
.s:
	addq.l #2,a1
	dbra d6,.c
	add.l d4,a2
	add.l d5,a3
	dbra d3,.r
.no:
	moveq #0,d0
	movem.l (sp)+,d1-d7/a0-a4
	rts
.yes:
	moveq #1,d0
	movem.l (sp)+,d1-d7/a0-a4
	rts
; where a (D4, size (A0)) and b (D5, size (A1)) overlap along one axis: D2 = the first,
; D3 = past the last; carry set if they don't
.span:
	move.l d4,d2
	cmp.l d5,d2
	bge .s1
	move.l d5,d2
.s1:
	moveq #0,d0
	move.b (a0),d0
	move.l d4,d3
	add.l d0,d3
	move.b (a1),d0
	add.l d5,d0
	cmp.l d0,d3
	ble .s2
	move.l d0,d3
.s2:
	cmp.l d3,d2
	bge .s3
	andi.b #$fe,ccr
	rts
.s3:
	ori.b #1,ccr
	rts

; ---- the tile layer (docs/basic-tiles.md): a tile set (TILESET, LOADTILES, TILEGRAB,
; TILEROW), a map of tile numbers (TILEMAP, LOADMAP, TILE, MAPROW) and the hardware's
; parameter block for them at SH_LAY in the sprite area (little endian, as it reads it):
; +0 $80 on, +1 the tile size, +2 the map's width, +4 its height, +6 scroll x, +8 scroll
; y, +10 the window's top row, +12 the row below it, +14 the map, +18 the tile set, +22
; the overlay color. The set and the map go in the area (allocated as shapes are) or at
; an address (checked as LOADSHAPES's are). 0 at +14 / +18: no map / no tile set

; the tile layer off (IO_LAYER = 0). Keeps all
layoff:
	clr.b IO_LAYER
	clr.b IO_LAYER+1
	clr.b IO_LAYER+2
	clr.b IO_LAYER+3
	rts

; D0 = the tile set's address / the map's address (0: none). Keeps all but D0
tsaddr:
	move.l SH_LAY+18(a4),d0
	bra lel
tmaddr:
	move.l SH_LAY+14(a4),d0
	bra lel

; D0 = the bytes of one tile (0: no tile set). Keeps all but D0
tsbytes:
	moveq #0,d0
	move.b SH_LAY+1(a4),d0
	mulu d0,d0
	add.l d0,d0
	rts

; D0 = the map's cells (width x height). Keeps all but D0
tmcells:
	move.l d1,-(sp)
	move.w SH_LAY+2(a4),d0
	ror.w #8,d0
	move.w SH_LAY+4(a4),d1
	ror.w #8,d1
	mulu d1,d0
	move.l (sp)+,d1
	rts

; the tile set's / the map's memory: D3..D4-1 (D3 = D4 = 0: there isn't one). Keeps all
; but D3-D4
tsrange:
	move.l d0,-(sp)
	bsr tsaddr
	move.l d0,d3
	move.l d0,d4
	beq .r
	bsr tsbytes
	mulu SH_TCNT+2(a4),d0
	add.l d0,d4
.r:
	move.l (sp)+,d0
	rts
tmrange:
	move.l d0,-(sp)
	bsr tmaddr
	move.l d0,d3
	move.l d0,d4
	beq .r
	bsr tmcells
	add.l d0,d4
.r:
	move.l (sp)+,d0
	rts

; does D3..D4-1 (empty if D3 = D4) overlap D0..D1-1? Then ?Protected memory, A0 = what
spovl:
	cmp.l d3,d4
	beq .r
	cmp.l d4,d0
	bcc .r
	cmp.l d3,d1
	bls .r
	subq.l #1,d4
	bra pmerr
.r:
	rts

; store D0 at (A1) little endian. Keeps all
stlel:
	move.l d0,-(sp)
	bsr lel
	move.l d0,(a1)
	move.l (sp)+,d0
	rts

; SHAPECLEAR's part: a tile set or map in the area is forgotten (its memory is free
; again); one at an address stays, and keeps the floor above it
tclear:
	movem.l d0-d4,-(sp)
	bsr tsrange
	tst.l d3
	beq .m
	bsr tinarea
	bcc .s
	clr.l SH_LAY+18(a4)		; forgotten
	clr.l SH_TCNT(a4)
	clr.b SH_LAY+1(a4)
	bsr .off
	bra .m
.s:
	move.l d3,d0
	move.l d4,d1
	bsr spfloor
.m:
	bsr tmrange
	tst.l d3
	beq .r
	bsr tinarea
	bcc .t
	clr.l SH_LAY+14(a4)
	clr.l SH_LAY+2(a4)
	bsr .off
	bra .r
.t:
	move.l d3,d0
	move.l d4,d1
	bsr spfloor
.r:
	movem.l (sp)+,d0-d4
	rts
.off:
	clr.b SH_LAY(a4)
	bra layoff

; was D3 in the sprite area's used part (SHAPECLEAR's SH_OFREE to the end)? Carry set if
; so. Keeps all but D0
tinarea:
	move.l SH_OFREE(a4),d0
	cmp.l d0,d3
	bcs .no
	move.l SH_START(a4),d0
	add.l SH_LEN(a4),d0
	cmp.l d0,d3
	bcc .no
	ori.b #1,ccr
	rts
.no:
	andi.b #$fe,ccr
	rts

; the address argument D_GARG+8 (if there are 3) -> D0: -1 if not given or 0 (the area),
; else even (Illegal function call if not)
tgaddr:
	moveq #-1,d0
	cmp.w #3,D_GCNT(a6)
	bcs .r
	move.l D_GARG+8(a6),d0
	beq .a
	bmi spfc
	btst #0,d0
	bne spfc
	rts
.a:
	moveq #-1,d0
.r:
	rts

; room for D4 bytes for the tile set (D2 = 2) or the map (D2 = 4): at address D0 (checked
; like LOADSHAPES's; the floor goes up past it if it runs into the area) or, if D0 is -1,
; in the area -> A0. Keeps D2-D7
tplace:
	tst.l d0
	bmi .area
	move.l d0,d1
	add.l d4,d1
	bsr sprotect
	bsr spfloor
	move.l d0,a0
	rts
.area:
	move.l d4,d0
	addq.l #1,d0
	and.b #$fe,d0
	move.l SH_FREE(a4),a0
	sub.l d0,a0
	cmpa.l SH_FLOOR(a4),a0
	bcs spom
	move.l a0,SH_FREE(a4)
	rts

; tile D1 of the set -> A0 (Illegal function call if there's no tile set or no such tile),
; D3 = the tile size. Keeps all but D0/D3/A0
tileptr:
	bsr tsaddr
	tst.l d0
	beq spfc
	cmp.l SH_TCNT(a4),d1
	bcc spfc
	move.l d0,a0
	bsr tsbytes
	mulu d1,d0
	add.l d0,a0
	moveq #0,d3
	move.b SH_LAY+1(a4),d3
	rts

; the map's cell D1 (x), D2 (y) -> A0 (Illegal function call if there's no map, or it's
; outside it). Keeps all but D0/D3/A0
tcell:
	bsr tmaddr
	tst.l d0
	beq spfc
	move.l d0,a0
	moveq #0,d0
	move.w SH_LAY+2(a4),d0
	ror.w #8,d0
	cmp.l d0,d1
	bcc spfc
	moveq #0,d3
	move.w SH_LAY+4(a4),d3
	ror.w #8,d3
	cmp.l d3,d2
	bcc spfc
	mulu d2,d0
	add.l d0,a0
	add.l d1,a0
	rts

; TILES 1 / TILES 0: the tile layer on (it needs a tile set and a map) or off
st_tiles:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	move.l D_GARG(a6),d0
	cmp.l #2,d0
	bcc spfc
	bsr sparea
	tst.l D_GARG(a6)
	beq .off
	tst.l SH_LAY+14(a4)
	beq spfc
	tst.l SH_LAY+18(a4)
	beq spfc
	move.b #$80,SH_LAY(a4)
	lea SH_LAY(a4),a0
	move.l a0,d0
	move.b d0,IO_LAYER
	lsr.l #8,d0
	move.b d0,IO_LAYER+1
	lsr.l #8,d0
	move.b d0,IO_LAYER+2
	clr.b IO_LAYER+3
	rts
.off:
	clr.b SH_LAY(a4)
	bra layoff

; TILESET size, count [, address]: a new tile set of count (1-256) black tiles of size x
; size (8, 16, 32 or 64), in the area or at the address
st_tileset:
	moveq #2,d0
	moveq #3,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d3
	cmp.l #8,d3
	beq .s
	cmp.l #16,d3
	beq .s
	cmp.l #32,d3
	beq .s
	cmp.l #64,d3
	bne spfc
.s:
	move.l D_GARG+4(a6),d5
	beq spfc
	cmp.l #257,d5
	bcc spfc
	move.l d3,d4			; its bytes
	mulu d3,d4
	add.l d4,d4
	mulu d5,d4
	bsr tgaddr
	moveq #2,d2
	bsr tplace
	move.l a0,a1			; black
	move.l d4,d0
	lsr.l #2,d0
.c:
	clr.l (a1)+
	subq.l #1,d0
	bne .c
	move.b d3,SH_LAY+1(a4)
	move.l a0,d0
	lea SH_LAY+18(a4),a1
	bsr stlel
	move.l d5,SH_TCNT(a4)
	rts

; TILEMAP width, height [, address]: a new map, every cell tile 0, in the area or at the
; address. width and height 1-65535, at most 1M cells
st_tilemap:
	moveq #2,d0
	moveq #3,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d3
	subq.l #1,d3
	cmp.l #65535,d3
	bcc spfc
	addq.l #1,d3
	move.l D_GARG+4(a6),d5
	subq.l #1,d5
	cmp.l #65535,d5
	bcc spfc
	addq.l #1,d5
	move.l d3,d4
	mulu d5,d4
	cmp.l #$100001,d4
	bcc spfc
	bsr tgaddr
	moveq #4,d2
	bsr tplace
	move.l a0,a1
	move.l d4,d0
.c:
	clr.b (a1)+
	subq.l #1,d0
	bne .c
	clr.l SH_MSZ(a4)
	; fall into tmset

; the map is at A0, D3 x D5 cells: put that in the layer's block. Keeps all but D0/A1
tmset:
	move.w d3,d0
	ror.w #8,d0
	move.w d0,SH_LAY+2(a4)
	move.w d5,d0
	ror.w #8,d0
	move.w d0,SH_LAY+4(a4)
	move.l a0,d0
	lea SH_LAY+14(a4),a1
	bra stlel

; TILEGRAB n, x, y: tile n from the screen (modes 4-6): the square whose top left corner
; is x, y. Pixels off the screen come in black
st_tilegrab:
	moveq #3,d0
	moveq #3,d1
	jsr gargs
	jsr gsetup
	tst.b D_GDEEP(a6)
	beq spfc
	bsr sparea
	move.l D_GARG(a6),d1
	bsr tileptr
	moveq #0,d6			; the row
.r:
	move.l D_GARG+8(a6),d1
	add.l d6,d1			; the screen's y
	moveq #0,d7			; the column
.c:
	moveq #0,d0
	tst.l d1
	bmi .p
	moveq #0,d4
	move.w D_GH(a6),d4
	cmp.l d4,d1
	bcc .p
	move.l D_GARG+4(a6),d4
	add.l d7,d4			; the screen's x
	bmi .p
	moveq #0,d0
	move.w D_GW(a6),d0
	cmp.l d0,d4
	bcc .p0
	mulu d1,d0
	add.l d4,d0
	add.l d0,d0
	jsr vidbase3
	move.w (a3,d0.l),d0
	and.w #$ff0f,d0
	bra .p
.p0:
	moveq #0,d0
.p:
	move.w d0,(a0)+
	addq.l #1,d7
	cmp.l d3,d7
	bcs .c
	addq.l #1,d6
	cmp.l d3,d6
	bcs .r
	rts

; TILEROW n, row, pixels$: a row of tile n, 3 hex digits a pixel
st_tilerow:
	moveq #0,d0
	move.w d0,-(sp)			; parentheses?
	jsr peek
	cmp.b #'(',d0
	bne .a
	addq.l #1,a5
	move.w #1,(sp)
.a:
	jsr evalint
	tst.l d0
	bne spfc
	move.l d1,D_GARG(a6)
	moveq #',',d0
	jsr expect
	jsr evalint
	tst.l d0
	bne spfc
	move.l d1,D_GARG+4(a6)
	moveq #',',d0
	jsr expect
	jsr evalstr
	tst.w (sp)+
	beq .np
	moveq #')',d0
	jsr expect
.np:
	bsr sparea
	move.l D_GARG(a6),d1
	bsr tileptr
	move.l D_GARG+4(a6),d1		; the row
	cmp.l d3,d1
	bcc spfc
	move.l d3,d0
	mulu #3,d0
	cmp.l D_VA+8(a6),d0
	bne spfc
	mulu d3,d1
	add.l d1,d1
	add.l d1,a0			; the row's pixels
	move.l D_VA+4(a6),a2		; the text
	subq.w #1,d3
.p:
	moveq #2,d2
	moveq #0,d1
.d:
	move.b (a2)+,d0
	bsr sphexd
	lsl.w #4,d1
	or.b d0,d1
	dbra d2,.d
	ror.w #8,d1
	move.w d1,(a0)+
	dbra d3,.p
	rts

; TILE x, y, n: cell x, y of the map gets tile n
st_tile:
	moveq #3,d0
	moveq #3,d1
	jsr gargs
	bsr sparea
	move.l D_GARG+8(a6),d0
	cmp.l #256,d0
	bcc spfc
	move.l D_GARG(a6),d1
	move.l D_GARG+4(a6),d2
	bsr tcell
	move.b D_GARG+11(a6),(a0)
	rts

; MAPROW y, cells$: row y of the map from 2 hex digits a cell, from the left (as many
; cells as the string has, up to the map's width)
st_maprow:
	moveq #0,d0
	move.w d0,-(sp)			; parentheses?
	jsr peek
	cmp.b #'(',d0
	bne .a
	addq.l #1,a5
	move.w #1,(sp)
.a:
	jsr evalint
	tst.l d0
	bne spfc
	move.l d1,D_GARG(a6)
	moveq #',',d0
	jsr expect
	jsr evalstr
	tst.w (sp)+
	beq .np
	moveq #')',d0
	jsr expect
.np:
	bsr sparea
	moveq #0,d1
	move.l D_GARG(a6),d2
	bsr tcell			; the row's first cell
	move.l D_VA+8(a6),d4		; the length: even, up to 2 x the width
	btst #0,d4
	bne spfc
	moveq #0,d0
	move.w SH_LAY+2(a4),d0
	ror.w #8,d0
	add.l d0,d0
	cmp.l d0,d4
	bhi spfc
	lsr.l #1,d4
	beq .r
	move.l D_VA+4(a6),a2
	subq.l #1,d4
.c:
	move.b (a2)+,d0
	bsr sphexd
	move.b d0,d1
	lsl.b #4,d1
	move.b (a2)+,d0
	bsr sphexd
	or.b d0,d1
	move.b d1,(a0)+
	dbra d4,.c
.r:
	rts

; SCROLL x, y: the map pixel shown at the left edge, and in the window's top row
st_scroll:
	moveq #2,d0
	moveq #2,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d1
	bsr spcoord
	ror.w #8,d1
	move.w d1,SH_LAY+6(a4)
	move.l D_GARG+4(a6),d1
	bsr spcoord
	ror.w #8,d1
	move.w d1,SH_LAY+8(a4)
	rts

; TILEWINDOW top, bottom: the layer shows in screen rows top to bottom - 1 (0 <= top <
; bottom <= 32767)
st_tilewindow:
	moveq #2,d0
	moveq #2,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d0
	cmp.l #32767,d0
	bcc spfc
	move.l D_GARG+4(a6),d1
	cmp.l d0,d1
	ble spfc
	cmp.l #32768,d1
	bcc spfc
	ror.w #8,d0
	move.w d0,SH_LAY+10(a4)
	ror.w #8,d1
	move.w d1,SH_LAY+12(a4)
	rts

; TILEKEY color: the overlay color: where the picture has it, the layer shows through
st_tilekey:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	bsr sparea
	moveq #0,d0
	bsr spcolor
	ror.w #8,d5
	move.w d5,SH_LAY+22(a4)
	rts

; LOADTILES path$ [, first]: the sprites of a sprite table file (all the tile set's size)
; become tiles first, first+1, ...
; LOADMAP path$ [, address]: a map file (docs/sprite-editor.md, "TMAP") becomes the map,
; in the area or at the address
; Both read the file into the free memory (D_STRTOP) first. In st_load's frame
st_loadtiles:
	moveq #0,d7
	bra tload
st_loadmap:
	moveq #1,d7
tload:
	lea -92(sp),sp			; 0: the parameter tables, 24: the path
	move.l d7,D_GARG+12(a6)		; which
	lea 24(sp),a1
	jsr getpath
	moveq #-1,d0
	move.l d0,D_GARG(a6)		; first / the address: not given
	jsr peek
	cmp.b #',',d0
	bne .go
	addq.l #1,a5
	tst.l D_GARG+12(a6)
	bne .ad
	jsr evalint			; first
	tst.l d0
	bne spfc
	cmp.l #256,d1
	bcc spfc
	move.l d1,D_GARG(a6)
	bra .go
.ad:
	jsr evaladdr			; the address (0: the area)
	tst.l d1
	beq .go
	btst #0,d1
	bne spfc
	move.l d1,D_GARG(a6)
.go:
	bsr sparea
	tst.l D_GARG+12(a6)
	bne .gi
	tst.l SH_LAY+18(a4)		; tiles need a tile set
	beq spfc
.gi:
	move.b #$0a,(sp)		; GET_FILE_INFO: is it a BIN file?
	jsr lspath
	move.l sp,a0
	move.b #$c4,d0
	jsr mli
	beq.s *+8
	jmp ferr
	cmp.b #$06,5(sp)
	bne .bm
	jsr lsopen
	beq.s *+8
	jmp ferr
	move.b d5,D_LSREF(a6)		; (an error now closes it)
	move.b #2,(sp)			; GET_EOF: its length -> D4
	move.b d5,1(sp)
	move.l sp,a0
	move.b #$d1,d0
	jsr mli
	beq.s *+8
	jmp ferr
	moveq #0,d4
	move.b 4(sp),d4
	lsl.l #8,d4
	move.b 3(sp),d4
	lsl.l #8,d4
	move.b 2(sp),d4
	jsr lsroom			; it goes in the free memory
	move.l D_STRTOP(a6),a2
	clr.b D_LSREF(a6)		; (lsxfer closes it)
	move.b #$ca,d0			; READ
	jsr lsxfer
	beq.s *+8
	jmp ferr
	bsr sparea
	tst.l D_GARG+12(a6)
	bne .map
	bsr tfromspr
	bra .r
.map:
	bsr tfrommap
.r:
	lea 92(sp),sp
	rts
.bm:
	ERROR E_BM

; the sprite table at A2 (D4 bytes, read by LOADTILES) -> tiles D_GARG (-1: 0) on. A
; sprite of another size is skipped (so tile n is still sprite n - first)
tfromspr:
	move.l a2,a0
	bsr spcheck
	bcs spfc
	move.l D_GARG(a6),d7		; first
	bpl .f
	moveq #0,d7
.f:
	move.l d7,d0
	add.l d5,d0
	cmp.l SH_TCNT(a4),d0
	bhi spfc
	move.l d7,d1
	bsr tileptr			; where they go
	bsr tsbytes
	move.l d0,d6
	moveq #0,d3			; sprites the tile size become tiles; others are
	move.b SH_LAY+1(a4),d3		; skipped (their tiles stay as they were)
	moveq #0,d4			; (how many did)
	lea 2(a2),a1
	move.w d5,d2
	subq.w #1,d2
.t:
	moveq #0,d0
	move.b (a1),d0
	lea 14(a1),a1			; its pixels
	cmp.w d3,d0
	bne .sk
	addq.w #1,d4
	move.w d6,d1
	subq.w #1,d1
.b:
	move.b (a1)+,(a0)+
	dbra d1,.b
	dbra d2,.t
	bra .e
.sk:
	mulu d0,d0
	add.l d0,d0
	add.l d0,a1
	add.l d6,a0
	dbra d2,.t
.e:
	tst.w d4			; none the size: Illegal function call
	beq spfc
	rts

; the map file at A2 (D4 bytes, read by LOADMAP) -> the map, at D_GARG (-1: the area)
tfrommap:
	cmp.l #13,d4
	bcs spfc
	cmp.b #'T',(a2)
	bne spfc
	cmp.b #'M',1(a2)
	bne spfc
	cmp.b #'A',2(a2)
	bne spfc
	cmp.b #'P',3(a2)
	bne spfc
	moveq #0,d6			; the tile size
	move.b 4(a2),d6
	cmp.b #8,d6
	beq .s
	cmp.b #16,d6
	beq .s
	cmp.b #32,d6
	beq .s
	cmp.b #64,d6
	bne spfc
.s:
	tst.l SH_LAY+18(a4)		; with a tile set, the same size
	beq .s2
	cmp.b SH_LAY+1(a4),d6
	bne spfc
.s2:
	moveq #0,d3			; the width
	move.b 7(a2),d3
	lsl.w #8,d3
	move.b 6(a2),d3
	tst.w d3
	beq spfc
	moveq #0,d5			; the height
	move.b 9(a2),d5
	lsl.w #8,d5
	move.b 8(a2),d5
	tst.w d5
	beq spfc
	move.l d3,d0
	mulu d5,d0
	moveq #12,d1
	add.l d0,d1
	cmp.l d1,d4			; the file is the header and the cells
	bne spfc
	cmp.l #$100001,d0
	bcc spfc
	move.l d0,d4
	move.l D_GARG(a6),d0
	moveq #4,d2
	bsr tplace
	lea 12(a2),a1
	move.l a0,-(sp)
	move.l d4,d0
.c:
	move.b (a1)+,(a0)+
	subq.l #1,d0
	bne .c
	move.l (sp)+,a0
	move.l d6,SH_MSZ(a4)
	bra tmset

; SAVEMAP path$: the map as a map file ("TMAP", the tile size, the width, the height,
; the cells) that LOADMAP and the sprite editor can load
st_savemap:
	lea -160(sp),sp			; (SAVE's frame: the path at 92)
	lea 92(sp),a1
	jsr getpath
	bsr sparea
	bsr tmaddr
	tst.l d0
	beq spfc
	move.l d0,a0
	bsr tmcells
	move.l d0,d5
	moveq #12,d4
	add.l d0,d4
	jsr lsroom
	move.l D_STRTOP(a6),a3		; it goes in the free memory
	move.b #'T',(a3)+
	move.b #'M',(a3)+
	move.b #'A',(a3)+
	move.b #'P',(a3)+
	moveq #0,d0			; the tile size: the tile set's, LOADMAP's, or 16
	move.b SH_LAY+1(a4),d0
	bne .s
	move.l SH_MSZ(a4),d0
	bne .s
	moveq #16,d0
.s:
	move.b d0,(a3)+
	clr.b (a3)+
	move.b SH_LAY+2(a4),(a3)+	; the width and height (little endian already)
	move.b SH_LAY+3(a4),(a3)+
	move.b SH_LAY+4(a4),(a3)+
	move.b SH_LAY+5(a4),(a3)+
	clr.b (a3)+
	clr.b (a3)+
.c:
	move.b (a0)+,(a3)+
	subq.l #1,d5
	bne .c
	moveq #$06,d6			; BIN
	jmp savecommon

; ---- the functions

; ( a, b ) -> D1, D2 (32 bit numbers, either sign)
sparg2:
	moveq #'(',d0
	jsr expect
	jsr evalint
	bsr sp32
	move.l d1,-(sp)
	moveq #',',d0
	jsr expect
	jsr evalint
	bsr sp32
	move.l d1,d2
	moveq #')',d0
	jsr expect
	move.l (sp)+,d1
	rts
; D0:D1 must fit in 32 bits (signed)
sp32:
	tst.l d1
	bmi .n
	tst.l d0
	bne spfc
	rts
.n:
	cmp.l #-1,d0
	bne spfc
	rts

; TILE(x, y): the tile at cell x, y of the map
fn_tile:
	bsr sparg2
	move.l d1,-(sp)
	bsr sparea
	move.l (sp)+,d1
	bsr tcell
	moveq #0,d1
	move.b (a0),d1
	moveq #0,d0
	jmp setint

; TILEAT(x, y): the tile the layer shows at screen pixel x, y (allowing for the scroll and
; the window), or -1 if none does there (outside the window or the map, or no tile set)
fn_tileat:
	bsr sparg2
	move.l d1,-(sp)
	bsr sparea
	move.l (sp)+,d1
	bsr tmaddr
	tst.l d0
	beq .no
	move.l d0,a0
	moveq #0,d3
	move.b SH_LAY+1(a4),d3		; the tile size
	beq .no
	move.w SH_LAY+10(a4),d0		; in the window?
	ror.w #8,d0
	ext.l d0
	cmp.l d0,d2
	blt .no
	move.w SH_LAY+12(a4),d4
	ror.w #8,d4
	ext.l d4
	cmp.l d4,d2
	bge .no
	sub.l d0,d2			; the map's pixel
	move.w SH_LAY+8(a4),d0
	ror.w #8,d0
	ext.l d0
	add.l d0,d2
	bmi .no
	move.w SH_LAY+6(a4),d0
	ror.w #8,d0
	ext.l d0
	add.l d0,d1
	bmi .no
	moveq #-1,d4			; its cell: / the size
.lg:
	addq.w #1,d4
	lsr.w #1,d3
	bne .lg
	lsr.l d4,d1
	lsr.l d4,d2
	moveq #0,d0
	move.w SH_LAY+2(a4),d0
	ror.w #8,d0
	cmp.l d0,d1
	bcc .no
	moveq #0,d3
	move.w SH_LAY+4(a4),d3
	ror.w #8,d3
	cmp.l d3,d2
	bcc .no
	mulu d2,d0
	add.l d0,a0
	add.l d1,a0
	moveq #0,d1
	move.b (a0),d1
	moveq #0,d0
	jmp setint
.no:
	moveq #-1,d0
	moveq #-1,d1
	jmp setint

; ---------------------------------------------------------------- sound

; Sounds and voices (docs/basic-sound.md). A sound (0-255) is 8 bit signed samples in
; memory, as the sound hardware plays them (docs/audio.md): in the sprite area, or at an
; address the program gave. Their directory is NSND entries of SD_SIZE bytes (BASIC's own
; byte order), handed out in the sprite area the first time a sound is made (SH_SDIR; 0:
; not yet). A voice (0-31) is one of the hardware's: VOICE writes its registers from a
; sound, TRIGGER starts it, RELEASE lets a loop play out. ON SOUND GOSUB polls the end of
; sound strobe between statements (the voices' bits in IO_SND_INT_MASK, no CPU interrupt)

; the sound off and its voices' registers cleared; voices stopped (keeps all)
sndalloff:
	move.b #0,IO_SND_ALLOFF
	rts

; a program stopped (END, its end, an error): every voice stops, and an ON SOUND handler
; that was running is over
sndhalt:
	bsr sndalloff
	clr.b D_SNDIN(a6)
	clr.b D_MIN(a6)			; (and ON MOUSE's)
	rts

; RUN, NEW, CLEAR: every voice stops, ON SOUND off. Keeps all
sndclear:
	bsr sndhalt
	clr.b D_SNDF(a6)
	move.w #-1,D_SNDV(a6)
	; fall into sndmask0
; no end of sound events (the voices' mask bits clear, the waiting ones taken)
sndmask0:
	move.l d0,-(sp)
	moveq #0,d0
	bra sndmask
; every voice's end an event (keeps all)
sndmask1:
	move.l d0,-(sp)
	moveq #-1,d0
sndmask:
	move.b d0,IO_SND_IMASK
	move.b d0,IO_SND_IMASK+1
	move.b d0,IO_SND_IMASK+2
	move.b d0,IO_SND_IMASK+3
	moveq #40,d0			; (at most 32 waiting)
.t:
	tst.b IO_SND_STROBE
	bpl .r
	clr.b IO_SND_STROBE
	dbra d0,.t
.r:
	move.l (sp)+,d0
	rts

; between statements, with ON SOUND set: a voice ended by itself? Then GOSUB the handler
; (unless one is running), returning to this statement (A5). Only in a program
sndpoll:
	tst.b D_SNDIN(a6)
	bne .r
	move.l D_CURLIN(a6),a0
	cmp.l #DIRECT,LNUM(a0)
	beq .r
	tst.b IO_SND_STROBE
	bpl .r
	moveq #0,d0
	move.b IO_SND_SOURCE,d0
	clr.b IO_SND_STROBE		; (taken: the next waiting one shows)
	move.w d0,D_SNDV(a6)
	st D_SNDIN(a6)
	jsr gosubframe
	move.w #1,FR_KIND(a0)		; (RETURN goes back to newstmt, not after_stmt)
	move.l D_SNDLINE(a6),d0
	jmp goline
.r:
	rts

; ON SOUND GOSUB line (0: off). A5 is at SOUND's TK_EXT
st_onsound:
	addq.l #2,a5
	jsr peek
	cmp.b #TK_GOSUB,d0
	bne .sn
	addq.l #1,a5
	jsr jumpline
	tst.l d0
	beq .off
	move.l d0,D_SNDLINE(a6)
	st D_SNDF(a6)
	bra sndmask1
.off:
	clr.b D_SNDF(a6)
	bra sndmask0
.sn:
	ERROR E_SN

; ---- the mouse (docs/mouse.md): MOUSE ON / MOUSE OFF, MOUSESHAPE, ON MOUSE GOSUB, and the
; functions MOUSEX, MOUSEY, MOUSEB (the system ROM's MOUSE_STATE), MOUSEEVENT (the next
; event from the queue the ROM's callback fills, MRING) and EVENTX, EVENTY, EVENTB

; MOUSE ON / MOUSE OFF
st_mouse:
	jsr peek
	cmp.b #TK_ON,d0
	bne .of
	addq.l #1,a5
	bra mouseon
.of:
	cmp.b #'O',d0			; OFF (a word, not a keyword)
	bne .sn
	cmp.b #'F',1(a5)
	bne .sn
	cmp.b #'F',2(a5)
	bne .sn
	addq.l #3,a5
	bra mouseoff
.sn:
	ERROR E_SN

; the mouse on: the ROM's mouse API on, its callback ours (events into MRING), the cursor
; linked into the sprites (sprhw) and the text screen's purple cell on
mouseon:
	tst.b D_MON(a6)
	bne .r
	moveq #25,d0			; MOUSE_SPRITE: the cursor's sprite (no system ROM: an
	jsr SYSVEC			; Illegal function call)
	bcs .fc
	move.l a0,D_MCUR(a6)
	lea D_MTAB(a6),a0		; a table for SPRITES 0: a hidden sprite, then the cursor
	move.w #$0200,(a0)+		; (2 sprites)
	move.l #$10000100,(a0)+		; 16 x 16, hidden, copy
	clr.l (a0)+			; x, y
	move.l D_MCUR(a6),d0
	bsr lel
	move.l d0,(a0)+			; the next: the cursor
	clr.l (a0)+			; the key, the pixels (not drawn)
	clr.w (a0)
	clr.l MRING+MR_HEAD		; the queue empty (and MR_TAIL)
	clr.l MRING+MR_WHEEL		; no wheel notch (and MR_EVW)
	clr.w D_EVK(a6)
	st D_MON(a6)
	bsr sprhw			; (the sprites on before MOUSE_ON: it leaves the table to us)
	moveq #24,d0			; MOUSE_CALLBACK
	lea mcallback(pc),a0
	jsr SYSVEC
	moveq #16,d0			; MOUSE_ON
	jsr SYSVEC
	move.b #$80,IO_MCELL
.r:
	rts
.fc:
	ERROR E_FC

; the mouse off (MOUSE OFF): the ROM's mouse API off, no callback, the cursor unlinked
mouseoff:
	tst.b D_MON(a6)
	beq .r
	moveq #17,d0			; MOUSE_OFF
	jsr SYSVEC
	moveq #24,d0			; MOUSE_CALLBACK: none
	sub.l a0,a0
	jsr SYSVEC
	clr.b IO_MCELL
	clr.b D_MON(a6)
	bsr sprhw
.r:
	rts

; RUN, NEW, CLEAR, MONITOR: the mouse off and ON MOUSE off. Keeps all
mouseclear:
	movem.l d0-d3/a0,-(sp)
	bsr mouseoff
	clr.b D_MF(a6)
	clr.b D_MIN(a6)
	movem.l (sp)+,d0-d3/a0
	rts

; the ROM's mouse callback, at interrupt time: D0.W = the event (1 press, 2 release, 3
; move), D1.W = x, D2.W = y, D3.W = the button. Into MRING (dropped if it's full), and a
; press is ON MOUSE's if none is waiting. May change any register
mcallback:
	lea MRING,a0
	move.w MR_HEAD(a0),d4
	cmp.w #3,d0			; a move after a move still waiting: that one moves on (the
	bne .n				; queue doesn't fill with moves, MOUSEEVENT doesn't lag)
	cmp.w MR_TAIL(a0),d4
	beq .n
	move.w d4,d5
	subq.w #8,d5
	and.w #MR_EVSZ-1,d5
	lea MR_EV(a0,d5.w),a1
	cmp.w #3,(a1)
	bne .n
	move.w d1,4(a1)
	move.w d2,6(a1)
	rts
.n:
	move.w d4,d5
	addq.w #8,d5
	and.w #MR_EVSZ-1,d5
	cmp.w MR_TAIL(a0),d5
	beq .p				; (full)
	lea MR_EV(a0,d4.w),a1
	move.w d0,(a1)+			; kind, button, x, y
	move.w d3,(a1)+
	move.w d1,(a1)+
	move.w d2,(a1)
	move.w d5,MR_HEAD(a0)
.p:
	cmp.w #1,d0
	bne .r
	cmp.w #4,d3			; the wheel (4 up, 5 down, 6 and 7 sideways): kept for
	bcs .pp				; MOUSEB (the latest)
	move.w d3,MR_WHEEL(a0)
.pp:
.r:
	rts

; the hardware sprites as BASIC has them: SPRITES 1 shows BASIC's table, and while the
; mouse is on the cursor's sprite is linked after its 63 (the 64th); SPRITES 0 with the
; mouse on shows D_MTAB (just the cursor). Keeps all
sprhw:
	movem.l d0-d1/a0/a4,-(sp)
	bsr spaddr
	bsr spvalid
	bne .nt				; (no table yet: nothing to link)
	moveq #0,d0
	moveq #NSPR,d1
	tst.b D_MON(a6)
	beq .u
	move.l D_MCUR(a6),d0
	bsr lel
	moveq #NSPR+1,d1
.u:
	move.b d1,SH_TAB(a4)
	move.l d0,SH_REC+(NSPR-1)*SR_SIZE+8(a4)
	tst.b D_SPRF(a6)
	beq .nt
	lea SH_TAB(a4),a0
	bra .on
.nt:
	tst.b D_MON(a6)
	beq .off
	lea D_MTAB(a6),a0
.on:
	move.l a0,d0
	move.b d0,IO_SPRTAB
	lsr.l #8,d0
	move.b d0,IO_SPRTAB+1
	lsr.l #8,d0
	move.b d0,IO_SPRTAB+2
	clr.b IO_SPRTAB+3
	move.b #$80,IO_SPRON
	bra .r
.off:
	clr.b IO_SPRON
.r:
	movem.l (sp)+,d0-d1/a0/a4
	rts

; MOUSESHAPE n: the ROM's cursor n (0 arrow, 1 I-beam, 2 cross, 3 watch, 4 hand, 5 move)
st_mouseshape:
	jsr evalint
	tst.l d0
	bne .fc
	cmp.l #6,d1
	bcc .fc
	moveq #20,d0			; MOUSE_SHAPE (D1 = the cursor)
	jsr SYSVEC
	bcs .fc
	rts
.fc:
	ERROR E_FC

; ON MOUSE GOSUB line (0: off). A5 is at MOUSE's TK_EXT
st_onmouse:
	addq.l #2,a5
	jsr peek
	cmp.b #TK_GOSUB,d0
	bne .sn
	addq.l #1,a5
	jsr jumpline
	tst.l d0
	beq .off
	move.l d0,D_MLINE(a6)
	move.w MRING+MR_HEAD,MRING+MR_TAIL	; (events before now don't count)
	st D_MF(a6)
	rts
.off:
	clr.b D_MF(a6)
	rts
.sn:
	ERROR E_SN

; between statements, with ON MOUSE set: a press waiting? Then it's the event (EVENTX,
; EVENTY, EVENTB) and the handler is GOSUBbed (unless it's running), returning to this
; statement. Only in a program
mpoll:
	tst.b D_MIN(a6)
	bne .r
	move.l D_CURLIN(a6),a0
	cmp.l #DIRECT,LNUM(a0)
	beq .r
	bsr mtake			; the next event, in order
	tst.w d1
	beq .r
	st D_MIN(a6)
	jsr gosubframe
	move.w #2,FR_KIND(a0)		; (RETURN goes back to newstmt, not after_stmt)
	move.l D_MLINE(a6),d0
	jmp goline
.r:
	rts

; the functions, from TX_MOUSEX on
mfntab:
	dc.l fn_mousex,fn_mousey,fn_mouseb,fn_mouseevent,fn_eventx,fn_eventy,fn_eventb
	dc.l fn_scrw,fn_scrh

; an event was taken (D_EVK, D_EVB): MOUSEB's next answer is its button if it's a press
; or a release (a released button isn't held, a wheel notch never is), not the latest
; wheel notch, which the program sees as an event of its own
mtakew:
	moveq #0,d0
	cmp.w #3,D_EVK(a6)		; a press or a release: its button (a move: none)
	bcc .s
	move.w D_EVB(a6),d0
.s:
	move.w d0,MRING+MR_EVW
	clr.w MRING+MR_WHEEL
	rts

; MOUSEB: the button held, numbered as X does (1 left, 2 middle, 3 right; the lowest if
; more than one), or 0. First, once: the button of the event just taken (ON MOUSE's,
; MOUSEEVENT's) if it's a press or a release, else the latest wheel notch (4 up, 5
; down: never held)
fn_mouseb:
	moveq #0,d1
	move.w MRING+MR_EVW,d1
	beq .w
	clr.w MRING+MR_EVW
	bra .x
.w:
	move.w MRING+MR_WHEEL,d1
	beq .h
	clr.w MRING+MR_WHEEL
	bra .x
.h:
	moveq #22,d0			; MOUSE_STATE: D3 = the buttons held, bit n-1 for button n
	jsr SYSVEC
	bcs .x				; (no system ROM: 0)
	moveq #0,d1
.l:
	btst d1,d3
	bne .f
	addq.w #1,d1
	cmp.w #8,d1
	bcs .l
	moveq #0,d1			; none held
	bra .x
.f:
	addq.w #1,d1
.x:
	moveq #0,d0
	jmp setint

; MOUSEX, MOUSEY: where the mouse is (the ROM's MOUSE_STATE)
fn_mousex:
	moveq #1,d0
	bra mstate
fn_mousey:
	moveq #2,d0
mstate:
	move.w d0,-(sp)
	moveq #22,d0			; MOUSE_STATE: D1 = x, D2 = y, D3 = the buttons
	jsr SYSVEC
	bcc .ok
	moveq #0,d1			; (no system ROM: all 0)
	moveq #0,d2
	moveq #0,d3
.ok:
	move.w (sp)+,d0
	cmp.w #2,d0
	bcs .x
	beq .y
	move.l d3,d1
	bra .x
.y:
	move.l d2,d1
.x:
	and.l #$ffff,d1
	moveq #0,d0
	jmp setint

; MOUSEEVENT: take the next event from the queue: 1 press, 2 release, 3 move (EVENTX,
; EVENTY, EVENTB say where and which button), or 0 if there's none (they stay). In an
; ON MOUSE handler: the kind of the event it was called for (it takes none)
fn_mouseevent:
	moveq #0,d1
	move.w D_EVK(a6),d1
	tst.b D_MIN(a6)
	bne .r
	bsr mtake
.r:
	moveq #0,d0
	jmp setint

; SCRW, SCRH: the screen's size in the mode now in use, in the units the mouse and the
; drawing use: pixels in a graphics mode, characters in a text mode (0: no such mode)
fn_scrw:
	moveq #0,d0
	bra fn_scrsz
fn_scrh:
	moveq #2,d0
fn_scrsz:
	moveq #0,d1
	move.b IO_VIDMODE,d1
	cmp.w #11,d1
	bcc .z
	lsl.w #2,d1
	add.w d0,d1
	lea .t(pc),a0
	move.w (a0,d1.w),d1
	bra .x
.z:
	moveq #0,d1
.x:
	moveq #0,d0
	jmp setint
.t:
	dc.w 120,68, 240,136, 480,272, 960,544		; 0-3: 16 colors
	dc.w 120,68, 240,136, 480,272, 0,0		; 4-6: 4096 colors (7: none)
	dc.w 40,17, 80,34, 160,68			; 8-10: text

; take the next event from MRING into D_EVK, D_EVB, D_EVX, D_EVY: D1 = its kind, or 0 if
; there's none (they stay). Uses D0, A0
mtake:
	moveq #0,d1
	move.w MRING+MR_TAIL,d0
	cmp.w MRING+MR_HEAD,d0
	beq .r
	lea MRING+MR_EV,a0
	add.w d0,a0
	move.w (a0)+,d1
	move.w d1,D_EVK(a6)
	move.w (a0)+,D_EVB(a6)
	move.w (a0)+,D_EVX(a6)
	move.w (a0),D_EVY(a6)
	addq.w #8,d0
	and.w #MR_EVSZ-1,d0
	move.w d0,MRING+MR_TAIL
	bsr mtakew
.r:
	rts

fn_eventx:
	move.w D_EVX(a6),d1
	bra evret
fn_eventy:
	move.w D_EVY(a6),d1
	bra evret
fn_eventb:
	move.w D_EVB(a6),d1
evret:
	and.l #$ffff,d1
	moveq #0,d0
	jmp setint

; ---- the directory

; A3 = the sound directory, made (empty, in the area) if there isn't one. Changes D0/A0
snddir:
	move.l SH_SDIR(a4),d0
	bne .h
	move.l SH_FREE(a4),a3
	suba.w #NSND*SD_SIZE,a3
	cmpa.l SH_FLOOR(a4),a3
	bcs spom
	move.l a3,SH_FREE(a4)
	move.l a3,SH_SDIR(a4)
	move.l a3,a0
	move.w #NSND*SD_SIZE/4-1,d0
.c:
	clr.l (a0)+
	dbra d0,.c
	rts
.h:
	move.l d0,a3
	rts

; D1 = a sound number -> A1 = its entry (Illegal function call if not 0-255). Changes
; D0/A0/A3
sndent:
	cmp.l #NSND,d1
	bcc spfc
	bsr snddir
	move.l d1,d0
	mulu #SD_SIZE,d0
	lea (a3,d0.l),a1
	rts

; the same, and the sound must exist
sndneed:
	bsr sndent
	tst.l SD_ADDR(a1)
	beq spfc
	rts

; D1 = a sound number (0-255, else Illegal function call) -> A1 = its entry, Z set if
; there's no such sound. Changes D0
sndfind:
	cmp.l #NSND,d1
	bcc spfc
	move.l SH_SDIR(a4),d0
	beq .r
	move.l d0,a1
	move.l d1,d0
	mulu #SD_SIZE,d0
	add.l d0,a1
	tst.l SD_ADDR(a1)
.r:
	rts

; voices playing memory D0..D1-1 (their start register in it) stop. Keeps all
sndstopr:
	movem.l d0-d4,-(sp)
	move.l d0,d3
	move.l d1,d4
	moveq #31,d0
.v:
	moveq #0,d1
	bsr sndrd
	cmp.l d3,d2
	bcs .n
	cmp.l d4,d2
	bcc .n
	move.b d0,IO_SND_OFF
.n:
	dbra d0,.v
	movem.l (sp)+,d0-d4
	rts

; sound A1 is forgotten (its voices stopped). Keeps all
sndforget:
	movem.l d0-d1,-(sp)
	move.l SD_ADDR(a1),d0
	beq .r
	move.l d0,d1
	add.l SD_LEN(a1),d1
	bsr sndstopr
	clr.l SD_ADDR(a1)
.r:
	movem.l (sp)+,d0-d1
	rts

; room in the area for D4 bytes of sound D1 -> A0 (the old sound's memory if it was in the
; area and is big enough; its voices stop), A1 = its entry. Keeps D3-D7
sndarea:
	bsr sndent
	move.l SD_ADDR(a1),d0
	beq .new
	bsr sndforget
	tst.b SD_AREA(a1)
	beq .new
	cmp.l SD_LEN(a1),d4
	bhi .new
	move.l d0,a0
	rts
.new:
	moveq #-1,d0
	bra tplace

; SHAPECLEAR's part (the area is empty again): sounds in it are forgotten; sounds at an
; address are kept (and keep the floor above them), so the directory moves to the top of
; the empty area (or is dropped if none is left)
sndshclr:
	move.l SH_SDIR(a4),d0
	beq .r
	clr.l SH_SDIR(a4)
	move.l d0,a0
	move.l a0,a1
	moveq #0,d3			; (how many are kept)
	move.w #NSND-1,d2
.l:
	tst.l SD_ADDR(a1)
	beq .n
	tst.b SD_AREA(a1)
	beq .k
	bsr sndforget
	bra .n
.k:
	addq.l #1,d3
	move.l SD_ADDR(a1),d0
	move.l d0,d1
	add.l SD_LEN(a1),d1
	bsr spfloor
.n:
	lea SD_SIZE(a1),a1
	dbra d2,.l
	tst.l d3
	beq .r
	move.l SH_FREE(a4),a1		; the new place: at or above the old one, so the
	suba.w #NSND*SD_SIZE,a1		; entries are copied from the end down
	cmpa.l SH_FLOOR(a4),a1
	bcs .r				; (no room left: they're all forgotten)
	move.l a1,SH_FREE(a4)
	move.l a1,SH_SDIR(a4)
	lea NSND*SD_SIZE(a0),a0
	lea NSND*SD_SIZE(a1),a1
	move.w #NSND*SD_SIZE/4-1,d2
.c:
	move.l -(a0),-(a1)
	dbra d2,.c
.r:
	rts

; D0..D1-1 must not hold shapes' pixels (a table loaded at an address): ?Protected memory
; if it does. Keeps all
sndshp:
	movem.l d0-d4/a1,-(sp)
	move.l d0,d2
	move.l d1,d3
	lea SH_DIR(a4),a1
	move.w #255,d1
.l:
	tst.b (a1)
	beq .n
	moveq #0,d0
	move.b (a1),d0
	bsr pixbytes
	move.l 4(a1),d4
	add.l d4,d0			; its pixels: D4..D0-1
	cmp.l d0,d2
	bcc .n
	cmp.l d4,d3
	bls .n
	move.l d4,d3
	move.l d0,d4
	subq.l #1,d4
	lea pm_shp(pc),a0
	bra pmerr
.n:
	addq.l #8,a1
	dbra d1,.l
	movem.l (sp)+,d0-d4/a1
	rts

; sprotect's and spblock's part: D0..D1-1 must not hold a sound at an address (sounds in
; the area are the area's): ?Protected memory, naming it. Changes D3-D4/A0
sndovl:
	move.l SH_SDIR(a4),d3
	beq .r
	movem.l d5/a1,-(sp)
	move.l d3,a1
	move.w #NSND-1,d5
.l:
	move.l SD_ADDR(a1),d3
	beq .n
	tst.b SD_AREA(a1)
	bne .n
	move.l d3,d4
	add.l SD_LEN(a1),d4
	cmp.l d4,d0
	bcc .n
	cmp.l d3,d1
	bls .n
	move.w #NSND-1,d4		; its number
	sub.w d5,d4
	move.w d4,D_PMSND(a6)
	move.l d3,d4
	add.l SD_LEN(a1),d4
	subq.l #1,d4
	lea pm_snd(pc),a0
	bra pmerr
.n:
	lea SD_SIZE(a1),a1
	dbra d5,.l
	movem.l (sp)+,d5/a1
.r:
	rts
pm_snd:
	dc.b "sound",0
	even

; FRE(D1), D1 = 1-5 -> D0:D1: 1 the shapes' pixels, 2 the tile set and map, 3 the
; sounds (their samples and the directory), 4 the memory for them all (from just past
; HIMEM, or the area's start, to the area's end), 5 how much of it is still free
spfre:
	move.l d1,-(sp)
	bsr sparea
	move.l (sp)+,d2
	moveq #0,d1
	subq.w #1,d2
	beq .shp
	subq.w #1,d2
	beq .til
	subq.w #1,d2
	beq .snd
	subq.w #1,d2
	beq .tot
	move.l SH_FREE(a4),d1		; 5: free
	sub.l SH_FLOOR(a4),d1
	bcc .r
	moveq #0,d1
	bra .r
.tot:
	move.l SH_START(a4),d1
	add.l SH_LEN(a4),d1
	move.l D_HIMEM(a6),d0
	addq.l #2,d0
	and.b #$fe,d0
	cmp.l SH_START(a4),d0
	bls .t
	move.l SH_START(a4),d0
.t:
	sub.l d0,d1
	bra .r
.shp:
	lea SH_DIR(a4),a0
	move.w #255,d2
.sl:
	moveq #0,d0
	move.b (a0),d0
	beq .sn
	bsr pixbytes
	add.l d0,d1
.sn:
	addq.l #8,a0
	dbra d2,.sl
	bra .r
.til:
	bsr tsrange
	move.l d4,d1
	sub.l d3,d1
	bsr tmrange
	add.l d4,d1
	sub.l d3,d1
	bra .r
.snd:
	move.l SH_SDIR(a4),d0
	beq .r
	move.l d0,a0
	move.l #NSND*SD_SIZE,d1
	move.w #NSND-1,d2
.dl:
	tst.l SD_ADDR(a0)
	beq .dn
	add.l SD_LEN(a0),d1
.dn:
	lea SD_SIZE(a0),a0
	dbra d2,.dl
.r:
	moveq #0,d0
	rts

; ---- the hardware

; register D1 of voice D0 = D2 (keeps all)
sndreg:
	move.l d2,-(sp)
	move.b d2,IO_SND_REG
	lsr.l #8,d2
	move.b d2,IO_SND_REG+1
	lsr.l #8,d2
	move.b d2,IO_SND_REG+2
	lsr.l #8,d2
	move.b d2,IO_SND_REG+3
	move.b d1,IO_SND_REG_SELECT
	move.b d0,IO_SND_REG_WRITE
	move.l (sp)+,d2
	rts

; D2 = register D1 of voice D0 (keeps all else)
sndrd:
	move.b d1,IO_SND_REG_SELECT
	move.b d0,IO_SND_REG_READ
	moveq #0,d2
	move.b IO_SND_REG+3,d2
	lsl.l #8,d2
	move.b IO_SND_REG+2,d2
	lsl.l #8,d2
	move.b IO_SND_REG+1,d2
	lsl.l #8,d2
	move.b IO_SND_REG,d2
	rts

; the sound must be on (SOUNDS 1), else Illegal function call
sndon:
	tst.b IO_SND_ON
	bpl spfc
	rts

; D_GARG -> D0 = a voice (0-31, else Illegal function call)
sndvarg:
	move.l D_GARG(a6),d0
	cmp.l #32,d0
	bcc spfc
	rts

; D2 must be a rate: 1-28000
sndrate:
	tst.l d2
	ble spfc
	cmp.l #28001,d2
	bcc spfc
	rts
; D2 must be 0-65535
snd16:
	cmp.l #65536,d2
	bcc spfc
	rts
; D2 must be a pan, -32768 to 32767 -> D2 = it as 16 bits
sndpan:
	cmp.l #-32768,d2
	blt spfc
	cmp.l #32768,d2
	bge spfc
	and.l #$ffff,d2
	rts

; ---- the statements

; SOUNDS 1 / SOUNDS 0: the sound on (every voice's registers cleared) or off
st_sounds:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	move.l D_GARG(a6),d0
	cmp.l #2,d0
	bcc spfc
	tst.l d0
	beq .off
	move.b #$80,IO_SND_ON
	rts
.off:
	move.b #0,IO_SND_ON
	rts

; SOUNDVOL volume: the master volume (0-65535)
st_soundvol:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	move.l D_GARG(a6),d2
	bsr snd16
	move.b d2,IO_SND_MASTER
	lsr.w #8,d2
	move.b d2,IO_SND_MASTER+1
	rts

; SOUNDMIX n: the voices' sum / 2^n (0-5)
st_soundmix:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	move.l D_GARG(a6),d0
	cmp.l #6,d0
	bcc spfc
	move.b d0,IO_SND_MIX
	rts

; VOICE v, n [, rate [, volume [, pan [, filter]]]]: voice v set up to play sound n (not
; started). PLAY: the same, and started
st_voice:
	moveq #2,d0
	moveq #6,d1
	jsr gargs
	bsr sparea
	bra sndvoice
st_play:
	moveq #2,d0
	moveq #6,d1
	jsr gargs
	bsr sparea
	bsr sndvoice
	move.b d0,IO_SND_TRIGGER
	rts

; voice D_GARG's registers from sound D_GARG+4 and the rest of the arguments -> D0 = it
sndvoice:
	bsr sndon
	bsr sndvarg
	move.l d0,d7
	move.l D_GARG+4(a6),d1
	bsr sndneed
	moveq #0,d3			; the rate: the sound's own, if not given
	move.w SD_RATE(a1),d3
	cmp.w #3,D_GCNT(a6)
	bcs .v
	move.l D_GARG+8(a6),d2
	bsr sndrate
	move.l d2,d3
.v:
	move.l #65535,d4		; the volume: full
	cmp.w #4,D_GCNT(a6)
	bcs .p
	move.l D_GARG+12(a6),d2
	bsr snd16
	move.l d2,d4
.p:
	moveq #0,d5			; the pan: the middle
	cmp.w #5,D_GCNT(a6)
	bcs .f
	move.l D_GARG+16(a6),d2
	bsr sndpan
	move.l d2,d5
.f:
	moveq #0,d6			; the filter: none
	cmp.w #6,D_GCNT(a6)
	bcs .w
	move.l D_GARG+20(a6),d2
	bsr snd16
	move.l d2,d6
.w:
	move.l d7,d0
	moveq #0,d1			; 0 the start, 1 the end (its last sample)
	move.l SD_ADDR(a1),d2
	bsr sndreg
	moveq #1,d1
	add.l SD_LEN(a1),d2
	subq.l #1,d2
	bsr sndreg
	moveq #0,d2			; 2, 3 the loop (0: none)
	moveq #0,d7
	tst.l SD_LE(a1)
	beq .nl
	move.l SD_ADDR(a1),d2
	move.l d2,d7
	add.l SD_LS(a1),d2
	add.l SD_LE(a1),d7
	subq.l #1,d7
.nl:
	moveq #2,d1
	bsr sndreg
	move.l d7,d2
	moveq #3,d1
	bsr sndreg
	moveq #4,d1
	move.l d3,d2
	bsr sndreg
	moveq #5,d1
	move.l d4,d2
	bsr sndreg
	moveq #6,d1
	move.l d5,d2
	bsr sndreg
	moveq #7,d1
	move.l d6,d2
	bra sndreg

; TRIGGER v: start voice v. RELEASE v: let it play out past its loop
st_trigger:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	bsr sndon
	bsr sndvarg
	move.b d0,IO_SND_TRIGGER
	rts
st_release:
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	bsr sndon
	bsr sndvarg
	move.b d0,IO_SND_RELEASE
	rts

; VOICEOFF [v]: stop voice v at once, or every voice
st_voiceoff:
	jsr peek
	beq .all
	cmp.b #':',d0
	beq .all
	cmp.b #TK_ELSE,d0
	beq .all
	moveq #1,d0
	moveq #1,d1
	jsr gargs
	bsr sndvarg
	move.b d0,IO_SND_OFF
	rts
.all:
	bra sndalloff

; VOICERATE v, rate / VOICEVOL v, volume / VOICEPAN v, pan / VOICEFILTER v, filter
st_voicerate:
	moveq #4,d1
	bra sndset
st_voicevol:
	moveq #5,d1
	bra sndset
st_voicepan:
	moveq #6,d1
	bra sndset
st_voicefilter:
	moveq #7,d1
sndset:
	move.l d1,-(sp)
	moveq #2,d0
	moveq #2,d1
	jsr gargs
	move.l (sp)+,d1
	bsr sndon
	bsr sndvarg
	move.l D_GARG+4(a6),d2
	cmp.w #4,d1
	bne .v
	bsr sndrate
	bra sndreg
.v:
	cmp.w #6,d1
	bne .f
	bsr sndpan
	bra sndreg
.f:
	bsr snd16
	bra sndreg

; VOICEREG v, r, value: register r (0-7) of voice v, as it is
st_voicereg:
	moveq #3,d0
	moveq #3,d1
	jsr gargs
	bsr sndon
	bsr sndvarg
	move.l D_GARG+4(a6),d1
	cmp.l #8,d1
	bcc spfc
	move.l D_GARG+8(a6),d2
	cmp.w #4,d1
	bcc .w
	cmp.l #$1000000,d2		; 0-3: addresses, 24 bits
	bcc spfc
	bra sndreg
.w:
	cmp.l #-32768,d2		; 4-7: 16 bits (a pan may be negative)
	blt spfc
	cmp.l #65536,d2
	bge spfc
	and.l #$ffff,d2
	bra sndreg

; VOICEMUTE v, 1 / 0 and VOICESOLO v, 1 / 0
st_voicemute:
	pea IO_SND_MUTE
	bra sndbit
st_voicesolo:
	pea IO_SND_SOLO
sndbit:
	moveq #2,d0
	moveq #2,d1
	jsr gargs			; (changes A1)
	move.l (sp)+,a1
	bsr sndvarg
	move.l D_GARG+4(a6),d2
	cmp.l #2,d2
	bcc spfc
	move.l d0,d1
	lsr.w #3,d1
	add.w d1,a1
	and.w #7,d0
	move.b (a1),d1
	bclr d0,d1
	tst.l d2
	beq .w
	bset d0,d1
.w:
	move.b d1,(a1)
	rts

; LOADSOUND path$, n [, address]: an SND file (AIFF, or raw 8 bit unsigned) as sound n,
; in the sprite area, or at the (even) address
st_loadsound:
	lea -92(sp),sp			; 0: the parameter tables, 24: the path
	lea 24(sp),a1
	jsr getpath
	moveq #',',d0
	jsr expect
	jsr evalint
	tst.l d0
	bne spfc
	cmp.l #NSND,d1
	bcc spfc
	move.l d1,D_GARG(a6)		; n
	moveq #-1,d0
	move.l d0,D_GARG+4(a6)		; the address (-1: the area)
	jsr peek
	cmp.b #',',d0
	bne .go
	addq.l #1,a5
	jsr evaladdr
	tst.l d1
	beq .go
	btst #0,d1
	bne spfc
	move.l d1,D_GARG+4(a6)
.go:
	bsr sparea
	move.l D_GARG(a6),d1
	bsr sndent			; (the directory, before the memory is taken)
	move.b #$0a,(sp)		; GET_FILE_INFO: SND ($D8) or BIN
	jsr lspath
	move.l sp,a0
	move.b #$c4,d0
	jsr mli
	beq.s *+8
	jmp ferr
	cmp.b #$d8,5(sp)
	beq .ty
	cmp.b #$06,5(sp)
	bne .bm
.ty:
	jsr lsopen
	beq.s *+8
	jmp ferr
	move.b d5,D_LSREF(a6)		; (an error now closes it)
	move.b #2,(sp)			; GET_EOF: its length -> D4
	move.b d5,1(sp)
	move.l sp,a0
	move.b #$d1,d0
	jsr mli
	beq.s *+8
	jmp ferr
	moveq #0,d4
	move.b 4(sp),d4
	lsl.l #8,d4
	move.b 3(sp),d4
	lsl.l #8,d4
	move.b 2(sp),d4
	move.l D_GARG+4(a6),d0
	bmi .ar
	bsr sparea			; at the address: the whole file goes there first
	move.l D_GARG(a6),d1
	bsr sndent
	bsr sndforget			; (the old sound n may be there)
	move.l D_GARG+4(a6),d0
	move.l d0,d1
	add.l d4,d1
	moveq #0,d2
	bsr sprotect
	bsr sndshp
	move.l d0,a2
	bra .rd
.ar:
	jsr lsroom			; in the area: the file goes in the free memory first
	move.l D_STRTOP(a6),a2
.rd:
	clr.b D_LSREF(a6)		; (lsxfer closes it)
	move.b #$ca,d0			; READ
	jsr lsxfer
	beq.s *+8
	jmp ferr
	bsr sparea
	bsr sndconv			; -> samples from A2 on: D5, D6 the rate, D3-D7 the loop
	move.l D_GARG+4(a6),d0
	bmi .pl
	move.l d0,d1			; in place: the floor goes up past it
	add.l d5,d1
	bsr spfloor
	move.l D_GARG(a6),d1
	bsr sndent
	move.l D_GARG+4(a6),a0
	moveq #0,d2
	bra .set
.pl:
	move.l D_GARG(a6),d1
	move.l d5,d4
	bsr sndarea			; -> A0, A1
	move.l a0,-(sp)
	move.l d5,d0
.cp:
	move.b (a2)+,(a0)+
	subq.l #1,d0
	bne .cp
	move.l (sp)+,a0
	moveq #1,d2
.set:
	move.l a0,SD_ADDR(a1)
	move.l d5,SD_LEN(a1)
	move.l d3,SD_LS(a1)
	move.l d7,SD_LE(a1)
	move.w d6,SD_RATE(a1)
	move.b d2,SD_AREA(a1)
	clr.b SD_AREA+1(a1)
	lea 92(sp),sp
	rts
.bm:
	ERROR E_BM

; D0 = the big endian long at A0, A0 past it (keeps all else)
rbe32:
	moveq #0,d0
	move.b (a0)+,d0
	lsl.l #8,d0
	move.b (a0)+,d0
	lsl.l #8,d0
	move.b (a0)+,d0
	lsl.l #8,d0
	move.b (a0)+,d0
	rts
; D0 = the big endian word at A0, A0 past it
rbe16:
	moveq #0,d0
	move.b (a0)+,d0
	lsl.w #8,d0
	move.b (a0)+,d0
	rts

; the file at A2, D4 bytes long -> 8 bit signed samples from A2 on: D5 of them, D6 the
; rate, D3 / D7 the loop's start / end (D7 = 0: no loop). An AIFF file (FORM AIFF): COMM,
; SSND, and INST's sustain loop with its MARK markers; any channels (the first is taken)
; and sample size (the high byte is taken). Not FORM: raw 8 bit unsigned samples at 11025
; a second. Illegal function call if it's FORM but not a sound this can read.
; Uses D_GARG+8 on
sndconv:
	moveq #0,d3
	moveq #0,d7
	cmp.l #12,d4
	bcs .raw
	move.l a2,a0
	bsr rbe32
	cmp.l #'FORM',d0
	bne .raw
	lea 8(a2),a0
	bsr rbe32
	cmp.l #'AIFF',d0
	bne spfc
	move.l a2,d2			; D2: the file's end
	add.l d4,d2
	sub.l a1,a1			; A1: COMM's data, A3: SSND's, D5: INST's, D6: MARK's
	sub.l a3,a3
	moveq #0,d5
	moveq #0,d6
.ch:
	move.l d2,d1			; room for a chunk's header?
	sub.l a0,d1
	cmp.l #8,d1
	bcs .done
	bsr rbe32
	move.l d0,d1			; its name
	bsr rbe32			; its length
	cmp.l #'COMM',d1
	bne .c1
	move.l a0,a1
.c1:
	cmp.l #'SSND',d1
	bne .c2
	move.l a0,a3
.c2:
	cmp.l #'INST',d1
	bne .c3
	move.l a0,d5
.c3:
	cmp.l #'MARK',d1
	bne .c4
	move.l a0,d6
.c4:
	addq.l #1,d0			; (padded to even)
	bclr #0,d0
	move.l d2,d1
	sub.l a0,d1
	cmp.l d1,d0
	bhi .done
	add.l d0,a0
	bra .ch
.done:
	move.l a1,d0
	beq spfc
	move.l a3,d0
	beq spfc
	move.l a1,a0			; COMM: the channels, the frames, the sample size, the rate
	bsr rbe16
	tst.w d0
	beq spfc
	cmp.w #16,d0
	bhi spfc
	move.l d0,d1
	bsr rbe32
	tst.l d0
	beq spfc
	cmp.l #$1000000,d0
	bcc spfc
	move.l d0,D_GARG+12(a6)		; the frames
	bsr rbe16
	tst.w d0
	beq spfc
	cmp.w #32,d0
	bhi spfc
	addq.w #7,d0
	lsr.w #3,d0
	mulu d0,d1
	move.l d1,D_GARG+8(a6)		; bytes a frame
	bsr rbe16			; the rate: an 80 bit float, its exponent
	and.w #$7fff,d0
	sub.w #16383,d0
	move.w d0,d1
	bsr rbe32			; and the mantissa's top 32 bits
	tst.w d1
	bmi .r0
	cmp.w #31,d1
	bhi .rh
	neg.w d1
	add.w #31,d1
	lsr.l d1,d0
	bra .rt
.r0:
	moveq #0,d0
	bra .rt
.rh:
	move.l #28000,d0
.rt:
	cmp.l #1000,d0
	bcc .r1
	move.l #1000,d0
.r1:
	cmp.l #28000,d0
	bls .r2
	move.l #28000,d0
.r2:
	move.l d0,D_GARG+16(a6)
	move.l a3,a0			; SSND: the offset, the block size, the frames
	bsr rbe32
	addq.l #4,a0
	add.l d0,a0
	move.l a0,a3			; A3: the first frame
	move.l d2,d1			; they must all be in the file
	sub.l a3,d1
	bcs spfc
	move.l D_GARG+12(a6),d0
	move.l d1,-(sp)
	move.l D_GARG+8(a6),d1
	jsr mul32lo
	move.l (sp)+,d1
	cmp.l d1,d0
	bhi spfc
	moveq #-1,d3			; the loop: INST's sustain loop, if it has one
	moveq #-1,d7
	tst.l d5
	beq .nl
	tst.l d6
	beq .nl
	move.l d5,a0
	addq.l #8,a0
	bsr rbe16			; the play mode
	tst.w d0
	beq .nl
	bsr rbe16
	move.w d0,D_GARG+20(a6)		; the markers of its start and end
	bsr rbe16
	move.w d0,D_GARG+22(a6)
	move.l d6,a0			; MARK: the markers
	bsr rbe16
	move.w d0,d6
	bra .me
.m:
	move.l d2,d1
	sub.l a0,d1
	cmp.l #7,d1
	bcs .nl
	bsr rbe16			; its id
	move.w d0,d1
	bsr rbe32			; its position
	cmp.w D_GARG+20(a6),d1
	bne .m1
	move.l d0,d3
.m1:
	cmp.w D_GARG+22(a6),d1
	bne .m2
	move.l d0,d7
.m2:
	moveq #0,d0			; its name: a count, the bytes, padded to even
	move.b (a0)+,d0
	bset #0,d0			; (count | 1: the rest of it, with the pad)
	add.l d0,a0
.me:
	dbra d6,.m
.nl:
	move.l D_GARG+12(a6),d5		; D5: the frames
	cmp.l d5,d7			; a loop needs start < end <= the frames
	bhi .nol
	cmp.l d7,d3
	bcs .cv
.nol:
	moveq #0,d3
	moveq #0,d7
.cv:
	move.l D_GARG+8(a6),d1		; the first byte of each frame, packed down from A2
	move.l a2,a0
	move.l d5,d0
.cl:
	move.b (a3),(a0)+
	add.l d1,a3
	subq.l #1,d0
	bne .cl
	move.l D_GARG+16(a6),d6
	rts
.raw:
	tst.l d4
	beq spfc
	move.l d4,d5
	move.l a2,a0
	move.l d4,d0
.rx:
	eor.b #$80,(a0)+
	subq.l #1,d0
	bne .rx
	move.l #11025,d6
	rts

; MAKESOUND n, length [, rate [, address]]: sound n, length samples (1-16777215) of silence
; at the rate (11025 if not given), in the area or at the (even) address
st_makesound:
	moveq #2,d0
	moveq #4,d1
	jsr gargs
	bsr sparea
	move.l D_GARG+4(a6),d5
	tst.l d5
	ble spfc
	cmp.l #$1000000,d5
	bcc spfc
	move.l #11025,d6
	cmp.w #3,D_GCNT(a6)
	bcs .r
	move.l D_GARG+8(a6),d2
	bsr sndrate
	move.l d2,d6
.r:
	move.l D_GARG(a6),d1
	bsr sndent
	cmp.w #4,D_GCNT(a6)
	bcs .ar
	move.l D_GARG+12(a6),d0
	beq .ar
	btst #0,d0
	bne spfc
	bsr sndforget
	move.l d0,d1
	add.l d5,d1
	moveq #0,d2
	bsr sprotect
	bsr sndshp
	bsr spfloor
	move.l d0,a0
	moveq #0,d2
	bra .z
.ar:
	move.l d5,d4
	bsr sndarea
	moveq #1,d2
.z:
	move.l a0,a2
	move.l d5,d0
.c:
	clr.b (a2)+
	subq.l #1,d0
	bne .c
	move.l a0,SD_ADDR(a1)
	move.l d5,SD_LEN(a1)
	clr.l SD_LS(a1)
	clr.l SD_LE(a1)
	move.w d6,SD_RATE(a1)
	move.b d2,SD_AREA(a1)
	clr.b SD_AREA+1(a1)
	rts

; SOUNDLOOP n, start, end: sound n loops over samples start to end - 1 (0, 0: no loop)
st_soundloop:
	moveq #3,d0
	moveq #3,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d1
	bsr sndneed
	move.l D_GARG+4(a6),d3
	move.l D_GARG+8(a6),d7
	move.l d3,d0
	or.l d7,d0
	beq .set
	cmp.l SD_LEN(a1),d7		; 0 <= start < end <= the length
	bhi spfc
	cmp.l d7,d3
	bcc spfc
.set:
	move.l d3,SD_LS(a1)
	move.l d7,SD_LE(a1)
	rts

; SOUNDRATE n, rate: the rate sound n plays at when a voice isn't given one
st_soundrate:
	moveq #2,d0
	moveq #2,d1
	jsr gargs
	bsr sparea
	move.l D_GARG(a6),d1
	bsr sndneed
	move.l D_GARG+4(a6),d2
	bsr sndrate
	move.w d2,SD_RATE(a1)
	rts

; SOUNDCLEAR: every sound forgotten, every voice stopped (memory in the area is only given
; back by SHAPECLEAR)
st_soundclear:
	bsr sndalloff
	bsr sparea
	move.l SH_SDIR(a4),d0
	beq .r
	move.l d0,a0
	move.w #NSND*SD_SIZE/4-1,d0
.c:
	clr.l (a0)+
	dbra d0,.c
.r:
	rts

; D0 = the big endian long D0 at A3, A3 past it. And the word
wbe32:
	swap d0
	bsr wbe16
	swap d0
wbe16:
	ror.w #8,d0
	move.b d0,(a3)+
	ror.w #8,d0
	move.b d0,(a3)+
	rts

; SAVESOUND path$, n: sound n as an SND file ($D8, AIFF: COMM, SSND, 8 bit mono at its
; rate; its loop as INST's sustain loop and two MARK markers)
st_savesound:
	lea -160(sp),sp			; (SAVE's frame: the path at 92)
	lea 92(sp),a1
	jsr getpath
	moveq #',',d0
	jsr expect
	jsr evalint
	tst.l d0
	bne spfc
	move.l d1,-(sp)
	bsr sparea
	move.l (sp)+,d1
	bsr sndneed
	move.l SD_LEN(a1),d5
	moveq #12+26+16,d4		; FORM, COMM, SSND's header, the samples (even)
	add.l d5,d4
	btst #0,d5
	beq .e
	addq.l #1,d4
.e:
	tst.l SD_LE(a1)
	beq .nl
	add.l #28+26,d4			; INST, MARK
.nl:
	move.l a1,-(sp)
	jsr lsroom
	move.l (sp)+,a1
	move.l D_STRTOP(a6),a3
	move.l #'FORM',d0
	bsr wbe32
	move.l d4,d0
	subq.l #8,d0
	bsr wbe32
	move.l #'AIFF',d0
	bsr wbe32
	move.l #'COMM',d0
	bsr wbe32
	moveq #18,d0
	bsr wbe32
	moveq #1,d0			; one channel
	bsr wbe16
	move.l d5,d0			; the frames
	bsr wbe32
	moveq #8,d0			; 8 bits
	bsr wbe16
	moveq #0,d0			; the rate, as an 80 bit float
	move.w SD_RATE(a1),d0
	move.w #16383+31,d1
.nm:
	tst.l d0
	bmi .nd
	lsl.l #1,d0
	subq.w #1,d1
	bra .nm
.nd:
	exg d0,d1
	bsr wbe16
	move.l d1,d0
	bsr wbe32
	moveq #0,d0
	bsr wbe32
	tst.l SD_LE(a1)
	beq .ss
	move.l #'INST',d0
	bsr wbe32
	moveq #20,d0
	bsr wbe32
	move.l #$3c00007f,d0		; middle C, no detune, notes 0-127
	bsr wbe32
	move.l #$017f0000,d0		; velocities 1-127, no gain
	bsr wbe32
	moveq #1,d0			; the sustain loop: forwards, from marker 1 to 2
	bsr wbe16
	moveq #1,d0
	bsr wbe16
	moveq #2,d0
	bsr wbe16
	moveq #0,d0			; no release loop
	bsr wbe16
	bsr wbe32
	move.l #'MARK',d0
	bsr wbe32
	moveq #18,d0
	bsr wbe32
	moveq #2,d0
	bsr wbe16
	moveq #1,d0
	bsr wbe16
	move.l SD_LS(a1),d0
	bsr wbe32
	moveq #0,d0			; (no name)
	bsr wbe16
	moveq #2,d0
	bsr wbe16
	move.l SD_LE(a1),d0
	bsr wbe32
	moveq #0,d0
	bsr wbe16
.ss:
	move.l #'SSND',d0
	bsr wbe32
	moveq #8,d0
	add.l d5,d0
	bsr wbe32
	moveq #0,d0
	bsr wbe32
	bsr wbe32
	move.l SD_ADDR(a1),a0
	move.l d5,d0
.cp:
	move.b (a0)+,(a3)+
	subq.l #1,d0
	bne .cp
	btst #0,d5
	beq .sv
	clr.b (a3)+
.sv:
	move.l #$d8,d6			; SND
	jmp savecommon

; ---- the functions

; PLAYING(v): -1 if voice v is playing, else 0. PLAYING(-1): if any is
fn_playing:
	moveq #'(',d0
	jsr expect
	jsr evalint			; (sparg1 refuses -1)
	cmp.l #-1,d0
	bne .p
	cmp.l d0,d1
	beq .p1
.p:
	tst.l d0
	bne spfc
.p1:
	moveq #')',d0
	jsr expect
	moveq #0,d0			; the playing bits (little endian, at an odd address)
	move.b IO_SND_PLAYING+3,d0
	lsl.l #8,d0
	move.b IO_SND_PLAYING+2,d0
	lsl.l #8,d0
	move.b IO_SND_PLAYING+1,d0
	lsl.l #8,d0
	move.b IO_SND_PLAYING,d0
	cmp.l #-1,d1
	beq .any
	cmp.l #32,d1
	bcc spfc
	btst d1,d0
	bra .t
.any:
	tst.l d0
.t:
	beq .no
	moveq #-1,d0
	moveq #-1,d1
	jmp setint
.no:
	moveq #0,d0
	moveq #0,d1
	jmp setint

; VOICEPOS(v): where voice v is in its sound (the sample, from its start)
fn_voicepos:
	bsr sparg1
	cmp.l #32,d1
	bcc spfc
	move.l d1,d0
	moveq #8,d1
	bsr sndrd
	move.l d2,d3
	moveq #0,d1
	bsr sndrd
	move.l d3,d1
	sub.l d2,d1
	bcc .r
	moveq #0,d1
.r:
	moveq #0,d0
	jmp setint

; VOICEREG(v, r): register r (0-8) of voice v
fn_voicereg:
	bsr sparg2
	cmp.l #32,d1
	bcc spfc
	cmp.l #9,d2
	bcc spfc
	move.l d1,d0
	move.l d2,d1
	bsr sndrd
	move.l d2,d1
	moveq #0,d0
	jmp setint

; SOUNDLEN(n), SOUNDADDR(n), SOUNDRATE(n): sound n's length, address, rate (0: no sound n)
fn_soundlen:
	moveq #SD_LEN,d2
	bra sndfn
fn_soundaddr:
	moveq #SD_ADDR,d2
	bra sndfn
fn_soundrate:
	moveq #SD_RATE,d2
sndfn:
	move.w d2,-(sp)
	bsr sparg1
	move.l d1,-(sp)
	bsr sparea
	move.l (sp)+,d1
	move.w (sp)+,d2
	bsr sndfind
	beq .no
	cmp.w #SD_RATE,d2
	beq .w
	move.l (a1,d2.w),d1
	bra .r
.w:
	moveq #0,d1
	move.w (a1,d2.w),d1
	bra .r
.no:
	moveq #0,d1
.r:
	moveq #0,d0
	jmp setint

; SOUNDAVAIL: -1 if the console makes sound, else 0
fn_soundavail:
	bsr sndnoarg
	tst.b IO_SND_AVAIL
	bpl .no
	moveq #-1,d0
	moveq #-1,d1
	jmp setint
.no:
	moveq #0,d0
	moveq #0,d1
	jmp setint

; VOICEEND: the voice whose end called the ON SOUND handler (-1 before any)
fn_voiceend:
	bsr sndnoarg
	move.w D_SNDV(a6),d1
	ext.l d1
	smi d0
	ext.w d0
	ext.l d0
	jmp setint

; an optional () after a function with no arguments
sndnoarg:
	jsr peek
	cmp.b #'(',d0
	bne .r
	addq.l #1,a5
	moveq #')',d0
	jmp expect
.r:
	rts
