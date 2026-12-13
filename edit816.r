
; ******** Source: edit816.a
     1                          ; edit816.a - the IML screen editor for the 65816 (docs/editor.md): the same editor as the
     2                          ; 68000's (edit68.s), routine for routine: the same keys, the same screen, the same results.
     3                          ; It fills the start of bank $1E (EDBASE); 65816.c loads it there.
     4                          ;
     5                          ; Calling it (any mode, any register widths):
     6                          ;         JSL $001028           ; the EDIT vector, set by the monitor at reset
     7                          ;         !24 table             ; a 24 bit pointer to the table (execution goes on past it)
     8                          ;   table +0  the buffer (3 bytes, little endian): all of it is used while the editor
     9                          ;             runs (the gap buffer), so it mustn't overlap $17B000-$17CFFF or $000E00
    10                          ;         +3  its size (3 bytes): the most it can hold, the final zero included
    11                          ;         +6  (returned) the length of the text (3 bytes)
    12                          ; Or, to edit a file, JSL the editor's +3 (the ROM filer's E) with the table's +9 a pointer
    13                          ; to the file's name (counted): it's loaded (an empty text if it isn't there), it's the
    14                          ; name ^O S offers, and ^O X asks before changes that haven't been saved are lost.
    15                          ; The text is lines ending with a return ($0D), then a zero byte. A, X, Y, P, D, DB and the
    16                          ; emulation flag come back as they were. In emulation mode the stack must have room under
    17                          ; it (S at least $0180): the editor and the MLI it calls run on the caller's stack.
    18                          ;
    19                          ; Inside: native mode, A/X/Y 16 bits wide at every JSR/RTS, D = EDP (its direct page), DB =
    20                          ; this bank (constant tables are read with absolute addressing). Positions in the text are
    21                          ; 32 bit offsets from the buffer's start; the buffer is reached through long pointers. It's
    22                          ; a gap buffer while the editor runs, as the 68000's (edit68.s): the text before the gap
    23                          ; at the start, the text after it at the end; edits move the gap to where they are, reads
    24                          ; step over it, and at the end the text is joined up again with a zero after it.
    25                          ;
    26                          ; RAM: $000E00-$000EFF (the direct page), $17B000-$17CFFF (as the 68000's: the I/O buffer,
    27                          ; the saved screen, names, the status bar, the MLI table)
    28                          
    29                          	!to "edit816.bin", plain
    30                          	!cpu 65816
    31                          
    32                          EDBASE		= $1e0000
    33                          EDB		= $1e			; this bank
    34                          EDP		= $0e00			; the direct page
    35                          
    36                          IO_KEYQ_SIZE	= $1bfc00
    37                          IO_KEYQ_WAITING	= $1bfc01
    38                          IO_KEYQ_DEQUEUE	= $1bfc02
    39                          IO_MOUSEQ_INT	= $1bfc07		; the mouse (docs/mouse.md)
    40                          IO_MOUSE_EVENT_X = $1bfc08
    41                          IO_MOUSE_EVENT_Y = $1bfc0a
    42                          IO_MOUSE_BUTTON	= $1bfc0c
    43                          IO_MOUSE_STROBE	= $1bfc0d
    44                          IO_MOUSEQ_CLEAR	= $1bfc0f
    45                          IO_CON_COLOR	= $1bfc11
    46                          IO_CON_CURSORH	= $1bfc14
    47                          IO_CON_CURSORV	= $1bfc15
    48                          IO_CON_CURSOR	= $1bfc16
    49                          IO_VIDMODE	= $1bfc20
    50                          VID		= $180000
    51                          COLS		= 80
    52                          ROWS		= 33			; text rows (the status bar is row 33)
    53                          SCRBYTES	= 80*34*2
    54                          MPURPLE		= 3			; the mouse cursor's color (the background of its cell)
    55                          CHUNK		= $8000			; READ and WRITE this much at a time
    56                          
    57                          ; RAM (bank $17)
    58                          E_IOBUF		= $17b000		; OPEN's I/O buffer (1024)
    59                          E_SCR		= $17b400		; the screen as it was (5440)
    60                          E_FNAME		= $17ca00		; the file name (counted)
    61                          E_FIND		= $17ca48		; the text to find (counted)
    62                          E_INP		= $17ca90		; a prompt's input (counted)
    63                          E_SBUF		= $17cae0		; the status bar being built (80)
    64                          E_MBUF		= $17cb40		; a message being built (48)
    65                          E_PARM		= $17cb80		; an MLI parameter table (32)
    66                          E_FMODE		= $17cbd0		; 1: editing a file (started at +3)
    67                          
    68                          ; ---------------------------------------------------------------- direct page
    69                          ; 32 bit: positions and counts
    70                          size		= $00			; the buffer's size
    71                          len		= $04			; the text's length
    72                          cur		= $08			; the cursor
    73                          top		= $0c			; the start of the line at the top of the screen
    74                          topln		= $10			; its line number (0 = the first)
    75                          lcol		= $14			; the column at the left of the screen
    76                          goal		= $18			; the column up and down try to keep
    77                          bks		= $1c			; the block: its start,
    78                          bke		= $20			; and its end (shown if blk and bks < bke)
    79                          row		= $24			; the cursor's row on the screen (visible)
    80                          col		= $28			; its column in the line (visible)
    81                          tbl		= $2c			; the caller's table (long pointer)
    82                          msg		= $30			; a message for the status bar (long pointer, 0 = none)
    83                          ref		= $34			; a file's ref_num (0 = none open)
    84                          n		= $38			; READ/WRITE: the bytes to move,
    85                          got		= $3c			; and those moved so far
    86                          wpos		= $40			; WRITE: where from
    87                          buf		= $44			; the buffer (long pointer)
    88                          ptr		= $48			; long pointers
    89                          ptr2		= $4c
    90                          t0		= $50			; scratch: any JSR can change these
    91                          t1		= $54
    92                          t2		= $58
    93                          t3		= $5c
    94                          t4		= $60
    95                          t5		= $64
    96                          t6		= $68
    97                          ; 16 bit
    98                          ssave		= $6c			; S at the start (k_exit)
    99                          ecall		= $6e			; 1: the caller was in emulation mode
   100                          blk		= $70			; the block is shown
   101                          showcr		= $72			; returns are shown
   102                          ins		= $74			; insert (else overwrite)
   103                          vert		= $76			; the last command moved up or down (keeps goal)
   104                          pfx		= $78			; ^O or ^Q waiting for its letter ('O', 'Q'), else 0
   105                          norm		= $7a			; the text color,
   106                          inv		= $7c			; and inverted
   107                          mode		= $7e			; the screen as it was: the video mode,
   108                          color		= $80			; the color,
   109                          cursh		= $82			; the cursor
   110                          cursv		= $84
   111                          cflag		= $86
   112                          eot		= $88			; render: past the end of the text
   113                          key		= $8a			; the key
   114                          vx		= $8c			; render: the column; prompt: the cursor
   115                          vrow		= $8e			; render: the row
   116                          prmt		= $90			; prompt: its text (in this bank)
   117                          pin		= $94			; prompt: the counted string (long pointer)
   118                          ; 32 bit: the gap (the buffer is a gap buffer: see edit68.s)
   119                          gs		= $98			; where it is in the text,
   120                          gl		= $9c			; its length (size - 1 - len),
   121                          gsa		= $a0			; its address,
   122                          gea		= $a4			; and the address of the text after it
   123                          ; the mouse
   124                          mx		= $a8			; its column (-1: not seen yet),
   125                          my		= $aa			; its row
   126                          maddr		= $ac			; (long) the color byte of the cell the mouse cursor is on
   127                          manc		= $b0			; (32) a drag: where it started in the text
   128                          mcol		= $b4			; the cell's color before the mouse cursor,
   129                          mhc		= $b6			; and with it
   130                          mon		= $b8			; the mouse cursor is drawn
   131                          drag		= $ba			; the left button is held: a drag marks the block
   132                          mint		= $bc			; IO_MOUSEQ_INT as it was
   133                          ex		= $be			; mtake: the event's column,
   134                          ey		= $c0			; its row,
   135                          eb		= $c2			; its button,
   136                          ek		= $c4			; and what it is (1 press, 2 release, 3 move)
   137                          emod		= $c6			; the text has changed since it was loaded or saved
   138                          
   139                          ; ---------------------------------------------------------------- macros
   140                          
   141                          !macro A8 {
   142                          	sep #$20
   143                          	!as
   144                          }
   145                          !macro A16 {
   146                          	rep #$20
   147                          	!al
   148                          }
   149                          !macro CLR32 .r {			; r = 0
   150                          	stz .r
   151                          	stz .r+2
   152                          }
   153                          !macro LD32 .s, .r {			; r = s
   154                          	lda .s
   155                          	sta .r
   156                          	lda .s+2
   157                          	sta .r+2
   158                          }
   159                          !macro ADD32 .a, .b, .r {		; r = a + b
   160                          	clc
   161                          	lda .a
   162                          	adc .b
   163                          	sta .r
   164                          	lda .a+2
   165                          	adc .b+2
   166                          	sta .r+2
   167                          }
   168                          !macro SUB32 .a, .b, .r {		; r = a - b (carry clear if it borrowed)
   169                          	sec
   170                          	lda .a
   171                          	sbc .b
   172                          	sta .r
   173                          	lda .a+2
   174                          	sbc .b+2
   175                          	sta .r+2
   176                          }
   177                          !macro CMP32 .a, .b {			; a vs b, unsigned: carry set if a >= b, Z if equal
   178                          	lda .a+2
   179                          	cmp .b+2
   180                          	bne +
   181                          	lda .a
   182                          	cmp .b
   183                          +
   184                          }
   185                          !macro INC32 .r {
   186                          	inc .r
   187                          	bne +
   188                          	inc .r+2
   189                          +
   190                          }
   191                          !macro DEC32 .r {
   192                          	lda .r
   193                          	bne +
   194                          	dec .r+2
   195                          +	dec .r
   196                          }
   197                          !macro ZERO32 .r {			; Z set if r = 0
   198                          	lda .r
   199                          	ora .r+2
   200                          }
   201                          !macro PTRAT .o, .p {			; p = buf + o
   202                          	+ADD32 buf, .o, .p
   203                          }
   204                          !macro PHYS .o, .p {			; p = the address of the text's byte o (past the gap if
   205                          	+ADD32 buf, .o, .p		; it's after it)
   206                          	+CMP32 .o, gs
   207                          	bcc +
   208                          	+ADD32 .p, gl, .p
   209                          +
   210                          }
   211                          !macro NEXT .p {			; p on to the next byte of the text (over the gap)
   212                          	+INC32 .p
   213                          	+CMP32 .p, gsa
   214                          	bne +
   215                          	+LD32 gea, .p
   216                          +
   217                          }
   218                          !macro PREV .p {			; p back to the byte before (over the gap)
   219                          	+CMP32 .p, gea
   220                          	bne +
   221                          	+LD32 gsa, .p
   222                          +
   223                          	+DEC32 .p
   224                          }
   225                          !macro MSG .s {				; show message s (a label in this bank)
   226                          	lda #.s
   227                          	sta msg
   228                          	lda #EDB
   229                          	sta msg+2
   230                          }
   231                          !macro TXT .s, .p {			; long pointer p = label s in this bank
   232                          	lda #.s
   233                          	sta .p
   234                          	lda #EDB
   235                          	sta .p+2
   236                          }
   237                          !macro MLI .c {				; the MLI call c with the table at E_PARM -> A = the error,
   238                          	jsl $001010			; Z set if none
   239                          	!byte .c
   240                          	!24 E_PARM
   241                          	and #$00ff
   242                          }
   243                          !macro PUT24 .off, .s {			; the 24 bit s to E_PARM+off (A 16 bits)
   244                          	lda .s
   245                          	sta E_PARM+.off
   246                          	+A8
   247                          	lda .s+2
   248                          	sta E_PARM+.off+2
   249                          	+A16
   250                          }
   251                          !macro PUTB .off, .v {			; the byte v to E_PARM+off (A 16 bits)
   252                          	+A8
   253                          	lda #.v
   254                          	sta E_PARM+.off
   255                          	+A16
   256                          }
   257                          
   258                          ; ---------------------------------------------------------------- the header
   259                          
   260                          	* = $0000
   261                          	!al
   262                          	!rl
   263                          
   264  0000 4c1e00             	jmp editor			; +0 the editor
   265  0003 4c1600             	jmp editfile			; +3 the editor, on a file (the table's +9: its name)
   266  0006 0000               	!byte 0,0			; +6
   267  0008 494d4c4544495452   	!tx "IMLEDITR"			; +8
   268  0010 00001e00           	!32 EDBASE			; +16 where this was assembled for
   269  0014 0001               	!word $0100			; +20 version
   270                          
   271                          ; ---------------------------------------------------------------- start and end
   272                          
   273                          	!zone editor
   274                          editfile:
   275  0016 08                 	php
   276  0017 e220               	+A8
   277  0019 48                 	pha
   278  001a a901               	lda #1
   279  001c 8006               	bra edmode
   280                          editor:
   281  001e 08                 	php
   282  001f e220               	+A8
   283  0021 48                 	pha
   284  0022 a900               	lda #0
   285                          edmode:
   286  0024 8fd0cb17           	sta+3 E_FMODE
   287  0028 68                 	pla
   288  0029 28                 	plp
   289                          	!al
   290  002a 08                 	php				; the caller's P
   291  002b 18                 	clc
   292  002c fb                 	xce				; native (carry: the caller's E)
   293  002d c230               	rep #$30
   294                          	!al
   295                          	!rl
   296  002f 48                 	pha
   297  0030 da                 	phx
   298  0031 5a                 	phy
   299  0032 8b                 	phb
   300  0033 0b                 	phd
   301  0034 a9000e             	lda #EDP			; (C is kept)
   302  0037 5b                 	tcd
   303  0038 a90000             	lda #0
   304  003b 2a                 	rol
   305  003c 856e               	sta ecall
   306  003e 4b                 	phk
   307  003f ab                 	plb
   308                          	; the stack: 1 D, 3 B, 4 Y, 6 X, 8 A, 10 P, 11 the return address (3)
   309  0040 a30b               	lda 11,s			; the table: the 3 bytes after the JSL
   310  0042 8550               	sta t0
   311  0044 a30d               	lda 13,s
   312  0046 29ff00             	and #$00ff
   313  0049 8552               	sta t0+2
   314  004b a00100             	ldy #1
   315  004e b750               	lda [t0],y
   316  0050 852c               	sta tbl
   317  0052 a00300             	ldy #3
   318  0055 b750               	lda [t0],y
   319  0057 29ff00             	and #$00ff
   320  005a 852e               	sta tbl+2
   321  005c a30b               	lda 11,s			; return past them
   322  005e 18                 	clc
   323  005f 690300             	adc #3
   324  0062 830b               	sta 11,s
   325  0064 3b                 	tsc
   326  0065 856c               	sta ssave
   327  0067 a00000             	ldy #0				; the buffer
   328  006a b72c               	lda [tbl],y
   329  006c 8544               	sta buf
   330  006e a00200             	ldy #2
   331  0071 b72c               	lda [tbl],y
   332  0073 29ff00             	and #$00ff
   333  0076 8546               	sta buf+2
   334  0078 a00300             	ldy #3				; its size
   335  007b b72c               	lda [tbl],y
   336  007d 8500               	sta size
   337  007f a00500             	ldy #5
   338  0082 b72c               	lda [tbl],y
   339  0084 29ff00             	and #$00ff
   340  0087 8502               	sta size+2
   341  0089 a5000502           	+ZERO32 size
   342  008d d014               	bne .go
   343  008f a00600             	ldy #6				; no room at all: a length of 0
   344  0092 a90000             	lda #0
   345  0095 972c               	sta [tbl],y
   346  0097 e220               	+A8
   347  0099 a00800             	ldy #8
   348  009c 972c               	sta [tbl],y
   349  009e c220               	+A16
   350  00a0 4c1903             	jmp edret
   351                          .go:
   352  00a3 a5008554a5028556   	+LD32 size, t1			; the longest text
   353  00ab a554d002c656c654   	+DEC32 t1
   354  00b3 64506452           	+CLR32 t0
   355  00b7 a5448548a546854a   	+LD32 buf, ptr
   356                          .z:
   357  00bf a552c556d004a550...	+CMP32 t0, t1
   358  00c9 b015               	bcs .cut
   359  00cb a748               	lda [ptr]
   360  00cd 29ff00             	and #$00ff
   361  00d0 f016               	beq .len
   362  00d2 e648d002e64a       	+INC32 ptr
   363  00d8 e650d002e652       	+INC32 t0
   364  00de 80df               	bra .z
   365                          .cut:
   366  00e0 e220               	+A8				; (no zero: it ends where the buffer does)
   367  00e2 a900               	lda #0
   368  00e4 8748               	sta [ptr]
   369  00e6 c220               	+A16
   370                          .len:
   371  00e8 a5508504a5528506   	+LD32 t0, len
   372  00f0 a5048598a506859a   	+LD32 len, gs			; the gap: after the text
   373  00f8 38a500e504859ca5...	+SUB32 size, len, gl
   374  0105 a59cd002c69ec69c   	+DEC32 gl
   375  010d 20a517             	jsr setga
   376  0110 6408640a           	+CLR32 cur
   377  0114 640c640e           	+CLR32 top
   378  0118 64106412           	+CLR32 topln
   379  011c 64146416           	+CLR32 lcol
   380  0120 6418641a           	+CLR32 goal
   381  0124 641c641e           	+CLR32 bks
   382  0128 64206422           	+CLR32 bke
   383  012c 64306432           	+CLR32 msg
   384  0130 64346436           	+CLR32 ref
   385  0134 6470               	stz blk
   386  0136 a90100             	lda #1
   387  0139 8572               	sta showcr
   388  013b 8574               	sta ins
   389  013d 6478               	stz pfx
   390  013f e220               	+A8
   391  0141 a900               	lda #0
   392  0143 8f00ca17           	sta E_FNAME
   393  0147 8f48ca17           	sta E_FIND
   394                          	; keep the screen
   395  014b af20fc1b           	lda IO_VIDMODE
   396  014f 857e               	sta mode
   397  0151 af11fc1b           	lda IO_CON_COLOR
   398  0155 8580               	sta color
   399  0157 af14fc1b           	lda IO_CON_CURSORH
   400  015b 8582               	sta cursh
   401  015d af15fc1b           	lda IO_CON_CURSORV
   402  0161 8584               	sta cursv
   403  0163 af16fc1b           	lda IO_CON_CURSOR
   404  0167 8586               	sta cflag
   405  0169 647f               	stz mode+1
   406  016b 6481               	stz color+1
   407  016d 6483               	stz cursh+1
   408  016f 6485               	stz cursv+1
   409  0171 6487               	stz cflag+1
   410  0173 c220               	+A16
   411  0175 a20000             	ldx #0
   412                          .sv:
   413  0178 bf000018           	lda VID,x
   414  017c 9f00b417           	sta E_SCR,x
   415  0180 e8                 	inx
   416  0181 e8                 	inx
   417  0182 e04015             	cpx #SCRBYTES
   418  0185 90f1               	bcc .sv
   419  0187 a580               	lda color			; the text in the console's color (white on black if it
   420  0189 290f00             	and #$000f			; has the same color for both)
   421  018c 8550               	sta t0
   422  018e a580               	lda color
   423  0190 4a                 	lsr
   424  0191 4a                 	lsr
   425  0192 4a                 	lsr
   426  0193 4a                 	lsr
   427  0194 c550               	cmp t0
   428  0196 d005               	bne .c0
   429  0198 a90f00             	lda #$0f
   430  019b 8005               	bra .c
   431                          .c0:
   432  019d a580               	lda color
   433  019f 29ff00             	and #$00ff
   434                          .c:
   435  01a2 857a               	sta norm
   436  01a4 0a                 	asl				; the nibbles swapped
   437  01a5 0a                 	asl
   438  01a6 0a                 	asl
   439  01a7 0a                 	asl
   440  01a8 8550               	sta t0
   441  01aa a57a               	lda norm
   442  01ac 4a                 	lsr
   443  01ad 4a                 	lsr
   444  01ae 4a                 	lsr
   445  01af 4a                 	lsr
   446  01b0 0550               	ora t0
   447  01b2 29ff00             	and #$00ff
   448  01b5 857c               	sta inv
   449  01b7 e220               	+A8
   450  01b9 a909               	lda #9
   451  01bb 8f20fc1b           	sta IO_VIDMODE
   452  01bf a980               	lda #$80
   453  01c1 8f16fc1b           	sta IO_CON_CURSOR
   454  01c5 c220               	+A16
   455                          	; the mouse: polled, with interrupts masked (the caller's P comes back at the end) and
   456                          	; IO_MOUSEQ_INT $80 (so fconsole hides X's pointer over the window: the cursor is a
   457                          	; purple cell)
   458  01c7 78                 	sei
   459  01c8 a9ffff             	lda #$ffff
   460  01cb 85a8               	sta mx
   461  01cd 64b8               	stz mon
   462  01cf 64ba               	stz drag
   463  01d1 e220               	+A8
   464  01d3 af07fc1b           	lda IO_MOUSEQ_INT
   465  01d7 85bc               	sta mint
   466  01d9 a980               	lda #$80
   467  01db 8f07fc1b           	sta IO_MOUSEQ_INT
   468  01df 8f0ffc1b           	sta IO_MOUSEQ_CLEAR
   469  01e3 c220               	+A16
   470  01e5 a5bc               	lda mint
   471  01e7 29ff00             	and #$00ff
   472  01ea 85bc               	sta mint
   473  01ec 64c6               	stz emod
   474  01ee afd0cb17           	lda+3 E_FMODE			; a file to edit: loaded (its name at +9)
   475  01f2 29ff00             	and #$00ff
   476  01f5 f02f               	beq .main
   477  01f7 a00900             	ldy #9
   478  01fa b72c               	lda [tbl],y
   479  01fc 854c               	sta ptr2
   480  01fe a00b00             	ldy #11
   481  0201 b72c               	lda [tbl],y
   482  0203 29ff00             	and #$00ff
   483  0206 854e               	sta ptr2+2
   484  0208 a74c               	lda [ptr2]
   485  020a 29ff00             	and #$00ff
   486  020d 1a                 	inc
   487  020e 8550               	sta t0
   488  0210 a00000             	ldy #0
   489                          .cn:
   490  0213 b74c               	lda [ptr2],y
   491  0215 bb                 	tyx
   492  0216 e220               	+A8
   493  0218 9f90ca17           	sta E_INP,x
   494  021c c220               	+A16
   495  021e c8                 	iny
   496  021f c450               	cpy t0
   497  0221 90f0               	bcc .cn
   498  0223 205211             	jsr loadfile
   499                          
   500                          ; the main loop: show the text (unless more keys are waiting), then do a key
   501                          .main:
   502  0226 206919             	jsr visible
   503  0229 e220               	+A8
   504  022b af00fc1b           	lda IO_KEYQ_SIZE
   505  022f c220               	+A16
   506  0231 29ff00             	and #$00ff
   507  0234 d003               	bne .k
   508  0236 20661a             	jsr render
   509                          .k:
   510  0239 204c03             	jsr getev
   511  023c 64306432           	+CLR32 msg
   512  0240 6476               	stz vert
   513  0242 204a05             	jsr command
   514  0245 a576               	lda vert
   515  0247 d0dd               	bne .main
   516  0249 a5088550a50a8552   	+LD32 cur, t0			; anything but up and down: the column to keep
   517  0251 20f815             	jsr linestart
   518  0254 38a508e5508518a5...	+SUB32 cur, t0, goal
   519  0261 80c3               	bra .main
   520                          
   521                          ; ^O X: the end. Editing a file, with changes that haven't been saved: asks first
   522                          	!zone k_exit
   523                          k_exit:
   524  0263 afd0cb17           	lda+3 E_FMODE
   525  0267 29ff00             	and #$00ff
   526  026a f03a               	beq exit
   527  026c a5c6               	lda emod
   528  026e f036               	beq exit
   529  0270 a98b1e             	lda #s_xchg
   530  0273 20a611             	jsr ask
   531  0276 c94e00             	cmp #'N'
   532  0279 f02b               	beq exit
   533  027b c95900             	cmp #'Y'
   534  027e d025               	bne .r				; (anything else: go on editing)
   535  0280 a20000             	ldx #0
   536  0283 bf00ca17           -	lda E_FNAME,x
   537  0287 9f90ca17           	sta E_INP,x
   538  028b e8                 	inx
   539  028c e8                 	inx
   540  028d e04200             	cpx #66
   541  0290 90f1               	bcc -
   542  0292 64506452           	+CLR32 t0
   543  0296 a5048554a5068556   	+LD32 len, t1
   544  029e 205012             	jsr savefile
   545  02a1 a5c6               	lda emod
   546  02a3 f001               	beq exit			; (saved)
   547                          .r:
   548  02a5 60                 	rts
   549                          
   550                          ; the end. The screen as it was, the length in the table
   551                          exit:
   552  02a6 a56c               	lda ssave
   553  02a8 1b                 	tcs
   554  02a9 a20000             	ldx #0
   555                          .l:
   556  02ac bf00b417           	lda E_SCR,x
   557  02b0 9f000018           	sta VID,x
   558  02b4 e8                 	inx
   559  02b5 e8                 	inx
   560  02b6 e04015             	cpx #SCRBYTES
   561  02b9 90f1               	bcc .l
   562  02bb e220               	+A8
   563  02bd a57e               	lda mode
   564  02bf 8f20fc1b           	sta IO_VIDMODE
   565  02c3 a580               	lda color
   566  02c5 8f11fc1b           	sta IO_CON_COLOR
   567  02c9 a582               	lda cursh
   568  02cb 8f14fc1b           	sta IO_CON_CURSORH
   569  02cf a584               	lda cursv
   570  02d1 8f15fc1b           	sta IO_CON_CURSORV
   571  02d5 a586               	lda cflag
   572  02d7 8f16fc1b           	sta IO_CON_CURSOR
   573  02db c220               	+A16
   574  02dd a5048550a5068552   	+LD32 len, t0			; the text joined up again, and a zero after it
   575  02e5 20e716             	jsr gapto
   576  02e8 18a54465048548a5...	+PTRAT len, ptr
   577  02f5 e220               	+A8
   578  02f7 a900               	lda #0
   579  02f9 8748               	sta [ptr]
   580  02fb c220               	+A16
   581  02fd a00600             	ldy #6
   582  0300 a504               	lda len
   583  0302 972c               	sta [tbl],y
   584  0304 e220               	+A8
   585  0306 a00800             	ldy #8
   586  0309 a506               	lda len+2
   587  030b 972c               	sta [tbl],y
   588  030d 8f0ffc1b           	sta IO_MOUSEQ_CLEAR		; the mouse as it was
   589  0311 a5bc               	lda mint
   590  0313 8f07fc1b           	sta IO_MOUSEQ_INT
   591  0317 c220               	+A16
   592                          edret:
   593  0319 a56e               	lda ecall
   594  031b 4a                 	lsr				; C: back to emulation mode?
   595  031c 2b                 	pld
   596  031d ab                 	plb
   597  031e 7a                 	ply
   598  031f fa                 	plx
   599  0320 68                 	pla
   600  0321 fb                 	xce
   601  0322 28                 	plp
   602  0323 6b                 	rtl
   603                          
   604                          ; wait for a key -> key (and A). Meanwhile the mouse cursor follows the mouse (its other
   605                          ; events are dropped)
   606                          	!zone getkey
   607                          getkey:
   608  0324 e220               	+A8
   609  0326 af00fc1b           	lda IO_KEYQ_SIZE
   610  032a d010               	bne .k
   611  032c af0dfc1b           	lda IO_MOUSE_STROBE
   612  0330 c220               	+A16
   613  0332 29ff00             	and #$00ff
   614  0335 f0ed               	beq getkey
   615  0337 200f04             	jsr mtake
   616  033a 80e8               	bra getkey
   617                          .k:
   618                          	!as
   619  033c af01fc1b           	lda IO_KEYQ_WAITING
   620  0340 8f02fc1b           	sta IO_KEYQ_DEQUEUE
   621  0344 c220               	+A16
   622  0346 29ff00             	and #$00ff
   623  0349 858a               	sta key
   624  034b 60                 	rts
   625                          
   626                          ; (the main loop) wait for a key or the mouse -> key (and A): the key, or 0 when the mouse
   627                          ; has moved the cursor or the block. The wheel (buttons 4 and 5) is the up and down
   628                          ; arrows. A left click anywhere drops the block; in the text it puts the cursor there, and
   629                          ; a drag from there marks the block from where it started to where the mouse is
   630                          	!zone getev
   631                          getev:
   632  034c e220               	+A8
   633  034e af00fc1b           	lda IO_KEYQ_SIZE
   634  0352 c220               	+A16
   635  0354 29ff00             	and #$00ff
   636  0357 f003               	beq .m
   637  0359 4c2403             	jmp getkey
   638                          .m:
   639  035c e220               	+A8
   640  035e af0dfc1b           	lda IO_MOUSE_STROBE
   641  0362 c220               	+A16
   642  0364 29ff00             	and #$00ff
   643  0367 f0e3               	beq getev
   644  0369 200f04             	jsr mtake
   645  036c a5c4               	lda ek
   646  036e c90100             	cmp #1
   647  0371 f058               	beq .press
   648  0373 c90300             	cmp #3
   649  0376 d0d4               	bne getev
   650  0378 a5ba               	lda drag			; a move: with the left button held?
   651  037a f0d0               	beq getev
   652  037c 20cb04             	jsr mpos
   653  037f a5508508a552850a   	+LD32 t0, cur
   654  0387 a552c5b2d004a550...	+CMP32 t0, manc
   655  0391 b012               	bcs .o
   656  0393 a550851ca552851e   	+LD32 t0, bks
   657  039b a5b08520a5b28522   	+LD32 manc, bke
   658  03a3 8010               	bra .b
   659                          .o:
   660  03a5 a5b0851ca5b2851e   	+LD32 manc, bks
   661  03ad a5508520a5528522   	+LD32 t0, bke
   662                          .b:
   663  03b5 6470               	stz blk
   664  03b7 a51ec522d004a51c...	+CMP32 bks, bke
   665  03c1 f002               	beq .z
   666  03c3 e670               	inc blk
   667                          .z:
   668  03c5 a90000             	lda #0
   669  03c8 858a               	sta key
   670  03ca 60                 	rts
   671                          .press:
   672  03cb a90900             	lda #9
   673  03ce a6c2               	ldx eb
   674  03d0 e00400             	cpx #4				; the wheel
   675  03d3 f037               	beq .k
   676  03d5 a90a00             	lda #10
   677  03d8 e00500             	cpx #5
   678  03db f02f               	beq .k
   679  03dd e00100             	cpx #1
   680  03e0 f003               	beq .cl
   681  03e2 4c4c03             	jmp getev
   682                          .cl:
   683  03e5 6470               	stz blk				; a click: no block
   684  03e7 a90000             	lda #0
   685  03ea a6c0               	ldx ey
   686  03ec e02100             	cpx #ROWS
   687  03ef b01b               	bcs .k				; (on the status bar)
   688  03f1 20cb04             	jsr mpos
   689  03f4 a5508508a552850a   	+LD32 t0, cur
   690  03fc a55085b0a55285b2   	+LD32 t0, manc
   691  0404 a90100             	lda #1
   692  0407 85ba               	sta drag
   693  0409 a90000             	lda #0
   694                          .k:
   695  040c 858a               	sta key
   696  040e 60                 	rts
   697                          
   698                          ; take the mouse's event off the queue -> ex = its column, ey its row (both kept on the
   699                          ; screen), eb the button, ek the event (1 press, 2 release, 3 move). The mouse cursor
   700                          ; moves; a release of the left button ends a drag
   701                          	!zone mtake
   702                          mtake:
   703  040f e220               	+A8
   704  0411 af08fc1b           	lda IO_MOUSE_EVENT_X		; (mode 9: under 256)
   705  0415 85be               	sta ex
   706  0417 af0afc1b           	lda IO_MOUSE_EVENT_Y
   707  041b 85c0               	sta ey
   708  041d af0cfc1b           	lda IO_MOUSE_BUTTON
   709  0421 85c2               	sta eb
   710  0423 af0dfc1b           	lda IO_MOUSE_STROBE
   711  0427 85c4               	sta ek
   712  0429 8f0dfc1b           	sta IO_MOUSE_STROBE		; the next one
   713  042d 64bf               	stz ex+1
   714  042f 64c1               	stz ey+1
   715  0431 64c3               	stz eb+1
   716  0433 64c5               	stz ek+1
   717  0435 c220               	+A16
   718  0437 a5c4               	lda ek
   719  0439 c90200             	cmp #2
   720  043c d009               	bne .p
   721  043e a5c2               	lda eb
   722  0440 c90100             	cmp #1
   723  0443 d002               	bne .p
   724  0445 64ba               	stz drag
   725                          .p:
   726  0447 a5be               	lda ex
   727  0449 c95000             	cmp #COLS
   728  044c 9005               	bcc .x
   729  044e a94f00             	lda #COLS-1
   730  0451 85be               	sta ex
   731                          .x:
   732  0453 a5c0               	lda ey
   733  0455 c92200             	cmp #ROWS+1
   734  0458 9005               	bcc .y
   735  045a a92100             	lda #ROWS
   736  045d 85c0               	sta ey
   737                          .y:
   738  045f a5be               	lda ex
   739  0461 c5a8               	cmp mx
   740  0463 d006               	bne .mv
   741  0465 a5c0               	lda ey
   742  0467 c5aa               	cmp my
   743  0469 f00e               	beq .r
   744                          .mv:
   745  046b 207a04             	jsr mhide
   746  046e a5be               	lda ex
   747  0470 85a8               	sta mx
   748  0472 a5c0               	lda ey
   749  0474 85aa               	sta my
   750  0476 208f04             	jsr mshow
   751                          .r:
   752  0479 60                 	rts
   753                          
   754                          ; the mouse cursor off: its cell's color back (unless it has been drawn over)
   755                          	!zone mhide
   756                          mhide:
   757  047a a5b8               	lda mon
   758  047c f010               	beq .r
   759  047e 64b8               	stz mon
   760  0480 e220               	+A8
   761  0482 a7ac               	lda [maddr]
   762  0484 c5b6               	cmp mhc
   763  0486 d004               	bne .x
   764  0488 a5b4               	lda mcol
   765  048a 87ac               	sta [maddr]
   766                          .x:
   767  048c c220               	+A16
   768                          .r:
   769  048e 60                 	rts
   770                          
   771                          ; the mouse cursor on (once the mouse has been seen): its cell's background purple (the
   772                          ; text on it white if it was purple)
   773                          	!zone mshow
   774                          mshow:
   775  048f a5a8               	lda mx
   776  0491 3037               	bmi .r
   777  0493 a5aa               	lda my				; VID + my * 160 + mx * 2 + 1
   778  0495 0a                 	asl
   779  0496 0a                 	asl
   780  0497 0a                 	asl
   781  0498 0a                 	asl
   782  0499 0a                 	asl
   783  049a 85ac               	sta maddr
   784  049c 0a                 	asl
   785  049d 0a                 	asl
   786  049e 18                 	clc
   787  049f 65ac               	adc maddr
   788  04a1 65a8               	adc mx
   789  04a3 65a8               	adc mx
   790  04a5 690100             	adc #(VID & $ffff) + 1
   791  04a8 85ac               	sta maddr
   792  04aa a91800             	lda #VID >> 16
   793  04ad 85ae               	sta maddr+2
   794  04af e220               	+A8
   795  04b1 a7ac               	lda [maddr]
   796  04b3 85b4               	sta mcol
   797  04b5 290f               	and #$0f
   798  04b7 c903               	cmp #MPURPLE
   799  04b9 d002               	bne .f
   800  04bb a90f               	lda #$0f
   801                          .f:
   802  04bd 0930               	ora #MPURPLE << 4
   803  04bf 87ac               	sta [maddr]
   804  04c1 85b6               	sta mhc
   805  04c3 c220               	+A16
   806  04c5 a90100             	lda #1
   807  04c8 85b8               	sta mon
   808                          .r:
   809  04ca 60                 	rts
   810                          
   811                          ; the text's position at screen row ey, column ex: on the end of the line if it's shorter,
   812                          ; on the last line if the text ends above (a row below the text's rows is the last) -> t0
   813                          	!zone mpos
   814                          mpos:
   815  04cb a5c0               	lda ey
   816  04cd c92100             	cmp #ROWS
   817  04d0 9003               	bcc .a
   818  04d2 a92000             	lda #ROWS-1
   819                          .a:
   820  04d5 8554               	sta t1
   821  04d7 a50c8550a50e8552   	+LD32 top, t0
   822                          .l:
   823  04df a5508558a552855a   	+LD32 t0, t2			; the line's start
   824  04e7 205916             	jsr lineend
   825  04ea a554               	lda t1
   826  04ec f016               	beq .c
   827  04ee a552c506d004a550...	+CMP32 t0, len
   828  04f8 b00a               	bcs .c				; the last line
   829  04fa e650d002e652       	+INC32 t0
   830  0500 c654               	dec t1
   831  0502 80db               	bra .l
   832                          .c:
   833  0504 a5be               	lda ex
   834  0506 18                 	clc
   835  0507 6514               	adc lcol
   836  0509 855c               	sta t3
   837  050b a516               	lda lcol+2
   838  050d 690000             	adc #0
   839  0510 855e               	sta t3+2
   840  0512 18a55c6558855ca5...	+ADD32 t3, t2, t3
   841  051f a55ec552d004a55c...	+CMP32 t3, t0
   842  0529 b008               	bcs .e
   843  052b a55c8550a55e8552   	+LD32 t3, t0
   844                          .e:
   845  0533 60                 	rts
   846                          
   847                          ; ---------------------------------------------------------------- the keys
   848                          
   849                          ; is key in the table at X (in this bank)? carry set if so (X at its entry)
   850                          find:
   851  0534 bd0000             -	lda+2 $0000,x
   852  0537 c9ffff             	cmp #$ffff
   853  053a f00a               	beq +
   854  053c c58a               	cmp key
   855  053e f008               	beq ++
   856  0540 e8                 	inx
   857  0541 e8                 	inx
   858  0542 e8                 	inx
   859  0543 e8                 	inx
   860  0544 80ee               	bra -
   861  0546 18                 +	clc
   862  0547 60                 	rts
   863  0548 38                 ++	sec
   864  0549 60                 	rts
   865                          
   866                          ; do the key
   867                          	!zone command
   868                          command:
   869  054a a26005             	ldx #keytab
   870  054d 203405             	jsr find
   871  0550 9003               	bcc .ch
   872  0552 7c0200             	jmp ($0002,x)
   873                          .ch:
   874  0555 a58a               	lda key				; other control keys do nothing
   875  0557 c92000             	cmp #$20
   876  055a 9003               	bcc .r
   877  055c 4ce909             	jmp typechar
   878                          .r:
   879  055f 60                 	rts
   880                          
   881                          keytab:
   882  0560 09005a06           	!word $09, k_up			; up arrow (^I)
   883  0564 05005a06           	!word $05, k_up			; ^E
   884  0568 0a00c206           	!word $0a, k_down		; down arrow (^J)
   885  056c 1800c206           	!word $18, k_down		; ^X
   886  0570 08002607           	!word $08, k_left		; left arrow (^H)
   887  0574 13002607           	!word $13, k_left		; ^S
   888  0578 0b003507           	!word $0b, k_right		; right arrow (^K)
   889  057c 04003507           	!word $04, k_right		; ^D
   890  0580 0100f907           	!word $01, k_wleft		; ^A
   891  0584 06004807           	!word $06, k_wright		; ^F
   892  0588 1200c308           	!word $12, k_pgup		; ^R
   893  058c 0300f908           	!word $03, k_pgdn		; ^C
   894  0590 17004109           	!word $17, k_scrup		; ^W
   895  0594 1a007b09           	!word $1a, k_scrdn		; ^Z
   896  0598 0700a40a           	!word $07, k_delc		; ^G
   897  059c 7f00c30a           	!word $7f, k_bs			; Delete
   898  05a0 1400e40a           	!word $14, k_delw		; ^T
   899  05a4 1900bf0b           	!word $19, k_dell		; ^Y
   900  05a8 16002a0c           	!word $16, k_ins		; ^V
   901  05ac 0e00770a           	!word $0e, k_split		; ^N
   902  05b0 0d00700a           	!word $0d, k_enter		; Return
   903  05b4 0c00630c           	!word $0c, k_again		; ^L
   904  05b8 11000e06           	!word $11, k_quick		; ^Q
   905  05bc 0f001806           	!word $0f, k_block		; ^O
   906  05c0 ffff               	!word $ffff
   907                          qtab:
   908  05c2 5300b309           	!word 'S', k_home
   909  05c6 4400c709           	!word 'D', k_end
   910  05ca 5200db09           	!word 'R', k_top
   911  05ce 4300e009           	!word 'C', k_bot
   912  05d2 5900070c           	!word 'Y', k_dele
   913  05d6 46003a0c           	!word 'F', k_find
   914  05da ffff               	!word $ffff
   915                          otab:
   916  05dc 4200300d           	!word 'B', k_bb
   917  05e0 4b003e0d           	!word 'K', k_bk
   918  05e4 48004c0d           	!word 'H', k_bh
   919  05e8 43008b0d           	!word 'C', k_bc
   920  05ec 56003c0e           	!word 'V', k_bv
   921  05f0 59000d0f           	!word 'Y', k_by
   922  05f4 5200bd0f           	!word 'R', k_read
   923  05f8 4c002d11           	!word 'L', k_load
   924  05fc 5300df11           	!word 'S', k_save
   925  0600 57000c12           	!word 'W', k_write
   926  0604 4400320c           	!word 'D', k_crs
   927  0608 58006302           	!word 'X', k_exit
   928  060c ffff               	!word $ffff
   929                          
   930                          ; ^Q, ^O: the menu in the status bar, then the letter (or its control key)
   931                          	!zone prefix
   932                          k_quick:
   933  060e a95100             	lda #'Q'
   934  0611 8578               	sta pfx
   935  0613 a2c205             	ldx #qtab
   936  0616 8008               	bra prefix
   937                          k_block:
   938  0618 a94f00             	lda #'O'
   939  061b 8578               	sta pfx
   940  061d a2dc05             	ldx #otab
   941                          prefix:
   942  0620 da                 	phx
   943  0621 e220               	+A8
   944  0623 af00fc1b           	lda IO_KEYQ_SIZE
   945  0627 c220               	+A16
   946  0629 29ff00             	and #$00ff
   947  062c d003               	bne .k
   948  062e 20661a             	jsr render
   949                          .k:
   950  0631 202403             	jsr getkey
   951  0634 6478               	stz pfx
   952  0636 a58a               	lda key
   953  0638 c92000             	cmp #$20
   954  063b b003               	bcs .u
   955  063d 694000             	adc #$40			; (carry clear)
   956                          .u:
   957  0640 c96100             	cmp #'a'
   958  0643 9009               	bcc .l
   959  0645 c97b00             	cmp #'z'+1
   960  0648 b004               	bcs .l
   961  064a 38                 	sec
   962  064b e92000             	sbc #$20
   963                          .l:
   964  064e 858a               	sta key
   965  0650 fa                 	plx
   966  0651 203405             	jsr find
   967  0654 9003               	bcc .r
   968  0656 7c0200             	jmp ($0002,x)
   969                          .r:
   970  0659 60                 	rts
   971                          
   972                          ; ---------------------------------------------------------------- moving
   973                          
   974                          	!zone k_up
   975                          k_up:
   976  065a a90100             	lda #1
   977  065d 8576               	sta vert
   978  065f a5088550a50a8552   	+LD32 cur, t0
   979  0667 20f815             	jsr linestart
   980  066a a5500552           	+ZERO32 t0
   981  066e f051               	beq .r				; the first line
   982  0670 a5508558a552855a   	+LD32 t0, t2
   983  0678 a550d002c652c650   	+DEC32 t0
   984  0680 20f815             	jsr linestart			; the line above
   985  0683 38a558e5508554a5...	+SUB32 t2, t0, t1
   986  0690 a554d002c656c654   	+DEC32 t1			; its length
   987  0698 a518855ca51a855e   	+LD32 goal, t3
   988  06a0 a556c55ed004a554...	+CMP32 t1, t3
   989  06aa b008               	bcs .s
   990  06ac a554855ca556855e   	+LD32 t1, t3
   991                          .s:
   992  06b4 18a550655c8508a5...	+ADD32 t0, t3, cur
   993                          .r:
   994  06c1 60                 	rts
   995                          
   996                          	!zone k_down
   997                          k_down:
   998  06c2 a90100             	lda #1
   999  06c5 8576               	sta vert
  1000  06c7 a5088550a50a8552   	+LD32 cur, t0
  1001  06cf 205916             	jsr lineend
  1002  06d2 a552c506d004a550...	+CMP32 t0, len
  1003  06dc b047               	bcs .r				; the last line
  1004  06de e650d002e652       	+INC32 t0
  1005  06e4 a5508558a552855a   	+LD32 t0, t2			; the next line
  1006  06ec 205916             	jsr lineend
  1007  06ef 38a550e5588550a5...	+SUB32 t0, t2, t0		; its length
  1008  06fc a518855ca51a855e   	+LD32 goal, t3
  1009  0704 a552c55ed004a550...	+CMP32 t0, t3
  1010  070e b008               	bcs .s
  1011  0710 a550855ca552855e   	+LD32 t0, t3
  1012                          .s:
  1013  0718 18a558655c8508a5...	+ADD32 t2, t3, cur
  1014                          .r:
  1015  0725 60                 	rts
  1016                          
  1017                          	!zone k_left
  1018                          k_left:
  1019  0726 a508050a           	+ZERO32 cur
  1020  072a f008               	beq .r
  1021  072c a508d002c60ac608   	+DEC32 cur
  1022                          .r:
  1023  0734 60                 	rts
  1024                          
  1025                          	!zone k_right
  1026                          k_right:
  1027  0735 a50ac506d004a508...	+CMP32 cur, len
  1028  073f b006               	bcs .r
  1029  0741 e608d002e60a       	+INC32 cur
  1030                          .r:
  1031  0747 60                 	rts
  1032                          
  1033                          ; ^F: the start of the next word (words end at spaces and returns)
  1034                          	!zone k_wright
  1035                          k_wright:
  1036  0748 a5088554a50a8556   	+LD32 cur, t1
  1037  0750 18a54465548548a5...	+PHYS t1, ptr
  1038                          .a:
  1039  0776 a556c506d004a554...	+CMP32 t1, len
  1040  0780 b06e               	bcs .s
  1041  0782 a748               	lda [ptr]
  1042  0784 29ff00             	and #$00ff
  1043  0787 c92000             	cmp #' '
  1044  078a f027               	beq .b
  1045  078c c90d00             	cmp #13
  1046  078f f022               	beq .b
  1047  0791 e648d002e64aa54a...	+NEXT ptr
  1048  07ab e654d002e656       	+INC32 t1
  1049  07b1 80c3               	bra .a
  1050                          .b:
  1051  07b3 a556c506d004a554...	+CMP32 t1, len
  1052  07bd b031               	bcs .s
  1053  07bf a748               	lda [ptr]
  1054  07c1 29ff00             	and #$00ff
  1055  07c4 c92000             	cmp #' '
  1056  07c7 f005               	beq .n
  1057  07c9 c90d00             	cmp #13
  1058  07cc d022               	bne .s
  1059                          .n:
  1060  07ce e648d002e64aa54a...	+NEXT ptr
  1061  07e8 e654d002e656       	+INC32 t1
  1062  07ee 80c3               	bra .b
  1063                          .s:
  1064  07f0 a5548508a556850a   	+LD32 t1, cur
  1065  07f8 60                 	rts
  1066                          
  1067                          ; ^A: the start of this word, or of the one before
  1068                          	!zone k_wleft
  1069                          k_wleft:
  1070  07f9 a5088554a50a8556   	+LD32 cur, t1
  1071  0801 18a54465548548a5...	+PHYS t1, ptr
  1072                          .a:
  1073  0827 a5540556           	+ZERO32 t1
  1074  082b d003               	bne +
  1075  082d 4cba08             	jmp .s
  1076                          +
  1077  0830 a54ac5a6d004a548...	+PREV ptr
  1078  084c a748               	lda [ptr]
  1079  084e 29ff00             	and #$00ff
  1080  0851 c92000             	cmp #' '
  1081  0854 f005               	beq .n
  1082  0856 c90d00             	cmp #13
  1083  0859 d00a               	bne .b0
  1084                          .n:
  1085  085b a554d002c656c654   	+DEC32 t1
  1086  0863 80c2               	bra .a
  1087                          .b0:
  1088  0865 e648d002e64aa54a...	+NEXT ptr
  1089                          .b:
  1090  087f a5540556           	+ZERO32 t1
  1091  0883 f035               	beq .s
  1092  0885 a54ac5a6d004a548...	+PREV ptr
  1093  08a1 a748               	lda [ptr]
  1094  08a3 29ff00             	and #$00ff
  1095  08a6 c92000             	cmp #' '
  1096  08a9 f00f               	beq .s
  1097  08ab c90d00             	cmp #13
  1098  08ae f00a               	beq .s
  1099  08b0 a554d002c656c654   	+DEC32 t1
  1100  08b8 80c5               	bra .b
  1101                          .s:
  1102  08ba a5548508a556850a   	+LD32 t1, cur
  1103  08c2 60                 	rts
  1104                          
  1105                          ; ^R: a screen up (the text and the cursor move together)
  1106                          	!zone k_pgup
  1107                          k_pgup:
  1108  08c3 a92000             	lda #ROWS-1
  1109  08c6 8568               	sta t6
  1110                          .l:
  1111  08c8 a50c050e           	+ZERO32 top
  1112  08cc f023               	beq .c
  1113  08ce a50c8550a50e8552   	+LD32 top, t0
  1114  08d6 a550d002c652c650   	+DEC32 t0
  1115  08de 20f815             	jsr linestart
  1116  08e1 a550850ca552850e   	+LD32 t0, top
  1117  08e9 a510d002c612c610   	+DEC32 topln
  1118                          .c:
  1119  08f1 205a06             	jsr k_up
  1120  08f4 c668               	dec t6
  1121  08f6 d0d0               	bne .l
  1122  08f8 60                 	rts
  1123                          
  1124                          ; ^C: a screen down
  1125                          	!zone k_pgdn
  1126                          k_pgdn:
  1127  08f9 a90100             	lda #1
  1128  08fc 8576               	sta vert
  1129  08fe a92000             	lda #ROWS-1
  1130  0901 8568               	sta t6
  1131                          .l:
  1132  0903 a5088550a50a8552   	+LD32 cur, t0
  1133  090b 205916             	jsr lineend
  1134  090e a552c506d004a550...	+CMP32 t0, len
  1135  0918 b026               	bcs .r				; on the last line
  1136  091a 20c206             	jsr k_down
  1137  091d a50c8550a50e8552   	+LD32 top, t0
  1138  0925 205916             	jsr lineend
  1139  0928 e650d002e652       	+INC32 t0
  1140  092e a550850ca552850e   	+LD32 t0, top
  1141  0936 e610d002e612       	+INC32 topln
  1142  093c c668               	dec t6
  1143  093e d0c3               	bne .l
  1144                          .r:
  1145  0940 60                 	rts
  1146                          
  1147                          ; ^W: the text down a line (the cursor stays on the screen)
  1148                          	!zone k_scrup
  1149                          k_scrup:
  1150  0941 a90100             	lda #1
  1151  0944 8576               	sta vert
  1152  0946 a50c050e           	+ZERO32 top
  1153  094a f02e               	beq .r
  1154  094c a50c8550a50e8552   	+LD32 top, t0
  1155  0954 a550d002c652c650   	+DEC32 t0
  1156  095c 20f815             	jsr linestart
  1157  095f a550850ca552850e   	+LD32 t0, top
  1158  0967 a510d002c612c610   	+DEC32 topln
  1159  096f a524               	lda row
  1160  0971 1a                 	inc
  1161  0972 c92100             	cmp #ROWS
  1162  0975 9003               	bcc .r
  1163  0977 4c5a06             	jmp k_up			; it was on the bottom row
  1164                          .r:
  1165  097a 60                 	rts
  1166                          
  1167                          ; ^Z: the text up a line
  1168                          	!zone k_scrdn
  1169                          k_scrdn:
  1170  097b a90100             	lda #1
  1171  097e 8576               	sta vert
  1172  0980 a50c8550a50e8552   	+LD32 top, t0
  1173  0988 205916             	jsr lineend
  1174  098b a552c506d004a550...	+CMP32 t0, len
  1175  0995 b01b               	bcs .r				; the top line is the last
  1176  0997 e650d002e652       	+INC32 t0
  1177  099d a550850ca552850e   	+LD32 t0, top
  1178  09a5 e610d002e612       	+INC32 topln
  1179  09ab a524               	lda row
  1180  09ad d003               	bne .r
  1181  09af 4cc206             	jmp k_down			; it was on the top row
  1182                          .r:
  1183  09b2 60                 	rts
  1184                          
  1185                          ; ^Q S, ^Q D, ^Q R, ^Q C: the start or end of the line, of the text
  1186                          k_home:
  1187  09b3 a5088550a50a8552   	+LD32 cur, t0
  1188  09bb 20f815             	jsr linestart
  1189  09be a5508508a552850a   	+LD32 t0, cur
  1190  09c6 60                 	rts
  1191                          k_end:
  1192  09c7 a5088550a50a8552   	+LD32 cur, t0
  1193  09cf 205916             	jsr lineend
  1194  09d2 a5508508a552850a   	+LD32 t0, cur
  1195  09da 60                 	rts
  1196                          k_top:
  1197  09db 6408640a           	+CLR32 cur
  1198  09df 60                 	rts
  1199                          k_bot:
  1200  09e0 a5048508a506850a   	+LD32 len, cur
  1201  09e8 60                 	rts
  1202                          
  1203                          ; ---------------------------------------------------------------- typing and deleting
  1204                          
  1205                          ; a character: inserted, or (overwrite) in place of the one at the cursor (not a return)
  1206                          	!zone typechar
  1207                          typechar:
  1208  09e9 a574               	lda ins
  1209  09eb d050               	bne tcins
  1210  09ed a50ac506d004a508...	+CMP32 cur, len
  1211  09f7 b044               	bcs tcins
  1212  09f9 18a54465088548a5...	+PHYS cur, ptr
  1213  0a1f a748               	lda [ptr]
  1214  0a21 29ff00             	and #$00ff
  1215  0a24 c90d00             	cmp #13
  1216  0a27 f014               	beq tcins
  1217  0a29 a58a               	lda key
  1218  0a2b e220               	+A8
  1219  0a2d 8748               	sta [ptr]
  1220  0a2f c220               	+A16
  1221  0a31 a90100             	lda #1
  1222  0a34 85c6               	sta emod
  1223  0a36 e608d002e60a       	+INC32 cur
  1224  0a3c 60                 	rts
  1225                          tcins:
  1226  0a3d a90100             	lda #1
  1227  0a40 8554               	sta t1
  1228  0a42 6456               	stz t1+2
  1229  0a44 20b816             	jsr room
  1230  0a47 b026               	bcs .r
  1231  0a49 a5088550a50a8552   	+LD32 cur, t0
  1232  0a51 20c017             	jsr gap
  1233  0a54 18a54465088548a5...	+PTRAT cur, ptr
  1234  0a61 a58a               	lda key
  1235  0a63 e220               	+A8
  1236  0a65 8748               	sta [ptr]
  1237  0a67 c220               	+A16
  1238  0a69 e608d002e60a       	+INC32 cur
  1239                          .r:
  1240  0a6f 60                 	rts
  1241                          
  1242                          ; Return: a new line
  1243                          k_enter:
  1244  0a70 a90d00             	lda #13
  1245  0a73 858a               	sta key
  1246  0a75 80c6               	bra tcins
  1247                          
  1248                          ; ^N: a new line after the cursor
  1249                          	!zone k_split
  1250                          k_split:
  1251  0a77 a90100             	lda #1
  1252  0a7a 8554               	sta t1
  1253  0a7c 6456               	stz t1+2
  1254  0a7e 20b816             	jsr room
  1255  0a81 b020               	bcs .r
  1256  0a83 a5088550a50a8552   	+LD32 cur, t0
  1257  0a8b 20c017             	jsr gap
  1258  0a8e 18a54465088548a5...	+PTRAT cur, ptr
  1259  0a9b e220               	+A8
  1260  0a9d a90d               	lda #13
  1261  0a9f 8748               	sta [ptr]
  1262  0aa1 c220               	+A16
  1263                          .r:
  1264  0aa3 60                 	rts
  1265                          
  1266                          ; ^G: the character at the cursor goes
  1267                          	!zone k_delc
  1268                          k_delc:
  1269  0aa4 a50ac506d004a508...	+CMP32 cur, len
  1270  0aae b012               	bcs .r
  1271  0ab0 a5088550a50a8552   	+LD32 cur, t0
  1272  0ab8 a90100             	lda #1
  1273  0abb 8554               	sta t1
  1274  0abd 6456               	stz t1+2
  1275  0abf 4c2718             	jmp cut
  1276                          .r:
  1277  0ac2 60                 	rts
  1278                          
  1279                          ; Delete: the character before the cursor goes
  1280                          	!zone k_bs
  1281                          k_bs:
  1282  0ac3 a508050a           	+ZERO32 cur
  1283  0ac7 f01a               	beq .r
  1284  0ac9 a508d002c60ac608   	+DEC32 cur
  1285  0ad1 a5088550a50a8552   	+LD32 cur, t0
  1286  0ad9 a90100             	lda #1
  1287  0adc 8554               	sta t1
  1288  0ade 6456               	stz t1+2
  1289  0ae0 4c2718             	jmp cut
  1290                          .r:
  1291  0ae3 60                 	rts
  1292                          
  1293                          ; ^T: the word at the cursor goes, and the spaces after it (at a return: the return)
  1294                          	!zone k_delw
  1295                          k_delw:
  1296  0ae4 a5088550a50a8552   	+LD32 cur, t0
  1297  0aec a5088554a50a8556   	+LD32 cur, t1
  1298  0af4 a556c506d004a554...	+CMP32 t1, len
  1299  0afe 9001               	bcc +
  1300  0b00 60                 	rts
  1301                          +
  1302  0b01 18a54465548548a5...	+PHYS t1, ptr
  1303  0b27 a748               	lda [ptr]
  1304  0b29 29ff00             	and #$00ff
  1305  0b2c c90d00             	cmp #13
  1306  0b2f d008               	bne .w
  1307  0b31 e654d002e656       	+INC32 t1
  1308  0b37 8075               	bra .cut
  1309                          .w:
  1310  0b39 a556c506d004a554...	+CMP32 t1, len
  1311  0b43 b069               	bcs .cut
  1312  0b45 a748               	lda [ptr]
  1313  0b47 29ff00             	and #$00ff
  1314  0b4a c92000             	cmp #' '
  1315  0b4d f027               	beq .sp
  1316  0b4f c90d00             	cmp #13
  1317  0b52 f05a               	beq .cut
  1318  0b54 e648d002e64aa54a...	+NEXT ptr
  1319  0b6e e654d002e656       	+INC32 t1
  1320  0b74 80c3               	bra .w
  1321                          .sp:
  1322  0b76 a556c506d004a554...	+CMP32 t1, len
  1323  0b80 b02c               	bcs .cut
  1324  0b82 a748               	lda [ptr]
  1325  0b84 29ff00             	and #$00ff
  1326  0b87 c92000             	cmp #' '
  1327  0b8a d022               	bne .cut
  1328  0b8c e648d002e64aa54a...	+NEXT ptr
  1329  0ba6 e654d002e656       	+INC32 t1
  1330  0bac 80c8               	bra .sp
  1331                          .cut:
  1332  0bae 38a554e5508554a5...	+SUB32 t1, t0, t1
  1333  0bbb 4c2718             	jmp cut
  1334                          .r:
  1335  0bbe 60                 	rts
  1336                          
  1337                          ; ^Y: the line goes (with its return)
  1338                          	!zone k_dell
  1339                          k_dell:
  1340  0bbf a5088550a50a8552   	+LD32 cur, t0
  1341  0bc7 205916             	jsr lineend
  1342  0bca a552c506d004a550...	+CMP32 t0, len
  1343  0bd4 b006               	bcs .l
  1344  0bd6 e650d002e652       	+INC32 t0
  1345                          .l:
  1346  0bdc a550855ca552855e   	+LD32 t0, t3
  1347  0be4 a5088550a50a8552   	+LD32 cur, t0
  1348  0bec 20f815             	jsr linestart
  1349  0bef a5508508a552850a   	+LD32 t0, cur
  1350  0bf7 38a55ce5508554a5...	+SUB32 t3, t0, t1
  1351  0c04 4c2718             	jmp cut
  1352                          
  1353                          ; ^Q Y: the rest of the line goes
  1354                          k_dele:
  1355  0c07 a5088550a50a8552   	+LD32 cur, t0
  1356  0c0f 205916             	jsr lineend
  1357  0c12 38a550e5088554a5...	+SUB32 t0, cur, t1
  1358  0c1f a5088550a50a8552   	+LD32 cur, t0
  1359  0c27 4c2718             	jmp cut
  1360                          
  1361                          ; ^V: insert or overwrite
  1362                          k_ins:
  1363  0c2a a574               	lda ins
  1364  0c2c 490100             	eor #1
  1365  0c2f 8574               	sta ins
  1366  0c31 60                 	rts
  1367                          
  1368                          ; ^O D: returns shown or not
  1369                          k_crs:
  1370  0c32 a572               	lda showcr
  1371  0c34 490100             	eor #1
  1372  0c37 8572               	sta showcr
  1373  0c39 60                 	rts
  1374                          
  1375                          ; ---------------------------------------------------------------- finding
  1376                          
  1377                          ; ^Q F: find (from the cursor; upper and lower case are the same)
  1378                          	!zone k_find
  1379                          k_find:
  1380  0c3a a9201e             	lda #s_find
  1381  0c3d 8590               	sta prmt
  1382  0c3f a948ca             	lda #E_FIND & $ffff
  1383  0c42 8594               	sta pin
  1384  0c44 a91700             	lda #E_FIND >> 16
  1385  0c47 8596               	sta pin+2
  1386  0c49 20cd1f             	jsr prompt
  1387  0c4c b014               	bcs .r
  1388  0c4e af48ca17           	lda E_FIND
  1389  0c52 29ff00             	and #$00ff
  1390  0c55 f00b               	beq .r
  1391  0c57 a5088550a50a8552   	+LD32 cur, t0
  1392  0c5f 4c7e0c             	jmp search
  1393                          .r:
  1394  0c62 60                 	rts
  1395                          
  1396                          ; ^L: find it again (from after the cursor)
  1397                          	!zone k_again
  1398                          k_again:
  1399  0c63 af48ca17           	lda E_FIND
  1400  0c67 29ff00             	and #$00ff
  1401  0c6a f011               	beq .r
  1402  0c6c a5088550a50a8552   	+LD32 cur, t0
  1403  0c74 e650d002e652       	+INC32 t0
  1404  0c7a 4c7e0c             	jmp search
  1405                          .r:
  1406  0c7d 60                 	rts
  1407                          
  1408                          ; look for E_FIND from t0 on: the cursor goes there, or "Not found"
  1409                          	!zone search
  1410                          search:
  1411  0c7e af48ca17           	lda E_FIND
  1412  0c82 29ff00             	and #$00ff
  1413  0c85 8558               	sta t2				; its length
  1414  0c87 645a               	stz t2+2
  1415  0c89 38a504e5588560a5...	+SUB32 len, t2, t4		; the last place it can start
  1416  0c96 907f               	bcc .nf
  1417                          .l:
  1418  0c98 a552c562d004a550...	+CMP32 t0, t4
  1419  0ca2 f002               	beq .t
  1420  0ca4 b071               	bcs .nf
  1421                          .t:
  1422  0ca6 18a54465508548a5...	+PHYS t0, ptr
  1423  0ccc a20000             	ldx #0
  1424                          .c:
  1425  0ccf a748               	lda [ptr]
  1426  0cd1 29ff00             	and #$00ff
  1427  0cd4 20220d             	jsr fold
  1428  0cd7 8564               	sta t5
  1429  0cd9 bf49ca17           	lda E_FIND+1,x
  1430  0cdd 29ff00             	and #$00ff
  1431  0ce0 20220d             	jsr fold
  1432  0ce3 c564               	cmp t5
  1433  0ce5 d028               	bne .n
  1434  0ce7 e648d002e64aa54a...	+NEXT ptr
  1435  0d01 e8                 	inx
  1436  0d02 e458               	cpx t2
  1437  0d04 90c9               	bcc .c
  1438  0d06 a5508508a552850a   	+LD32 t0, cur
  1439  0d0e 60                 	rts
  1440                          .n:
  1441  0d0f e650d002e652       	+INC32 t0
  1442  0d15 8081               	bra .l
  1443                          .nf:
  1444  0d17 a9df1e8530a91e00...	+MSG m_nf
  1445  0d21 60                 	rts
  1446                          
  1447                          ; A in upper case
  1448                          	!zone fold
  1449                          fold:
  1450  0d22 c96100             	cmp #'a'
  1451  0d25 9008               	bcc .r
  1452  0d27 c97b00             	cmp #'z'+1
  1453  0d2a b003               	bcs .r
  1454  0d2c e91f00             	sbc #$1f			; (carry clear: - $20)
  1455                          .r:
  1456  0d2f 60                 	rts
  1457                          
  1458                          ; ---------------------------------------------------------------- blocks
  1459                          
  1460                          ; ^O B, ^O K: the block starts, ends at the cursor
  1461                          k_bb:
  1462  0d30 a508851ca50a851e   	+LD32 cur, bks
  1463  0d38 a90100             	lda #1
  1464  0d3b 8570               	sta blk
  1465  0d3d 60                 	rts
  1466                          k_bk:
  1467  0d3e a5088520a50a8522   	+LD32 cur, bke
  1468  0d46 a90100             	lda #1
  1469  0d49 8570               	sta blk
  1470  0d4b 60                 	rts
  1471                          
  1472                          ; ^O H: the block shown or hidden
  1473                          k_bh:
  1474  0d4c a570               	lda blk
  1475  0d4e 490100             	eor #1
  1476  0d51 8570               	sta blk
  1477  0d53 60                 	rts
  1478                          
  1479                          ; is there a block (shown, its start before its end)? -> t2 = the start, t3 = the end,
  1480                          ; t1 = its length, carry clear. Else "No block" and carry set
  1481                          	!zone chkblk
  1482                          chkblk:
  1483  0d54 a570               	lda blk
  1484  0d56 f027               	beq .no
  1485  0d58 a51c8558a51e855a   	+LD32 bks, t2
  1486  0d60 a520855ca522855e   	+LD32 bke, t3
  1487  0d68 38a55ce5588554a5...	+SUB32 t3, t2, t1
  1488  0d75 9008               	bcc .no
  1489  0d77 a5540556           	+ZERO32 t1
  1490  0d7b f002               	beq .no
  1491  0d7d 18                 	clc
  1492  0d7e 60                 	rts
  1493                          .no:
  1494  0d7f a9e91e8530a91e00...	+MSG m_noblk
  1495  0d89 38                 	sec
  1496  0d8a 60                 	rts
  1497                          
  1498                          ; ^O C: a copy of the block at the cursor (the copy becomes the block)
  1499                          	!zone k_bc
  1500                          k_bc:
  1501  0d8b 20540d             	jsr chkblk
  1502  0d8e 9001               	bcc +
  1503  0d90 60                 	rts
  1504                          +
  1505  0d91 a50ac55ad004a508...	+CMP32 cur, t2
  1506  0d9b f011               	beq .ok
  1507  0d9d 900f               	bcc .ok
  1508  0d9f a50ac55ed004a508...	+CMP32 cur, t3
  1509  0da9 b003               	bcs +
  1510  0dab 4c310e             	jmp inblk
  1511                          +
  1512                          .ok:
  1513  0dae 20b816             	jsr room
  1514  0db1 b07d               	bcs .r
  1515  0db3 a5088550a50a8552   	+LD32 cur, t0
  1516  0dbb 20c017             	jsr gap				; (the block moves up if it was after the cursor)
  1517  0dbe 18a544651c8548a5...	+PHYS bks, ptr
  1518  0de4 18a5446550854ca5...	+PTRAT t0, ptr2
  1519  0df1 a5548558a556855a   	+LD32 t1, t2
  1520                          .c:
  1521  0df9 e220               	+A8
  1522  0dfb a748               	lda [ptr]
  1523  0dfd 874c               	sta [ptr2]
  1524  0dff c220               	+A16
  1525  0e01 e648d002e64a       	+INC32 ptr
  1526  0e07 e64cd002e64e       	+INC32 ptr2
  1527  0e0d a558d002c65ac658   	+DEC32 t2
  1528  0e15 a558055a           	+ZERO32 t2
  1529  0e19 d0de               	bne .c
  1530  0e1b a550851ca552851e   	+LD32 t0, bks
  1531  0e23 18a55065548520a5...	+ADD32 t0, t1, bke
  1532                          .r:
  1533  0e30 60                 	rts
  1534                          inblk:
  1535  0e31 a9f21e8530a91e00...	+MSG m_inblk
  1536  0e3b 60                 	rts
  1537                          
  1538                          ; ^O V: the block moves to the cursor
  1539                          	!zone k_bv
  1540                          k_bv:
  1541  0e3c 20540d             	jsr chkblk
  1542  0e3f 9001               	bcc +
  1543  0e41 60                 	rts
  1544                          +
  1545  0e42 a50ac55ad004a508...	+CMP32 cur, t2
  1546  0e4c 906a               	bcc .bef
  1547  0e4e a50ac55ed004a508...	+CMP32 cur, t3
  1548  0e58 90d7               	bcc inblk
  1549  0e5a f0d5               	beq inblk
  1550  0e5c 20510f             	jsr joined
  1551                          	; after it: [start, end) [end, cursor) -> [end, cursor) [start, end)
  1552  0e5f a5588560a55a8562   	+LD32 t2, t4
  1553  0e67 a55c8564a55e8566   	+LD32 t3, t5
  1554  0e6f 20670f             	jsr reverse
  1555  0e72 a55c8560a55e8562   	+LD32 t3, t4
  1556  0e7a a5088564a50a8566   	+LD32 cur, t5
  1557  0e82 20670f             	jsr reverse
  1558  0e85 a5588560a55a8562   	+LD32 t2, t4
  1559  0e8d a5088564a50a8566   	+LD32 cur, t5
  1560  0e95 20670f             	jsr reverse
  1561  0e98 a5088520a50a8522   	+LD32 cur, bke
  1562  0ea0 38a508e554851ca5...	+SUB32 cur, t1, bks
  1563  0ead a51c8508a51e850a   	+LD32 bks, cur
  1564  0eb5 4cc718             	jmp fixtop
  1565                          .bef:
  1566  0eb8 20510f             	jsr joined
  1567                          	; before it: [cursor, start) [start, end) -> [start, end) [cursor, start)
  1568  0ebb a5088560a50a8562   	+LD32 cur, t4
  1569  0ec3 a5588564a55a8566   	+LD32 t2, t5
  1570  0ecb 20670f             	jsr reverse
  1571  0ece a5588560a55a8562   	+LD32 t2, t4
  1572  0ed6 a55c8564a55e8566   	+LD32 t3, t5
  1573  0ede 20670f             	jsr reverse
  1574  0ee1 a5088560a50a8562   	+LD32 cur, t4
  1575  0ee9 a55c8564a55e8566   	+LD32 t3, t5
  1576  0ef1 20670f             	jsr reverse
  1577  0ef4 a508851ca50a851e   	+LD32 cur, bks
  1578  0efc 18a50865548520a5...	+ADD32 cur, t1, bke
  1579  0f09 4cc718             	jmp fixtop
  1580                          .r:
  1581  0f0c 60                 	rts
  1582                          
  1583                          ; ^O Y: the block goes
  1584                          	!zone k_by
  1585                          k_by:
  1586  0f0d 20540d             	jsr chkblk
  1587  0f10 b03e               	bcs .r
  1588  0f12 a50ac55ed004a508...	+CMP32 cur, t3
  1589  0f1c 900f               	bcc .in
  1590  0f1e 38a508e5548508a5...	+SUB32 cur, t1, cur		; after it
  1591  0f2b 8016               	bra .s0
  1592                          .in:
  1593  0f2d a50ac55ad004a508...	+CMP32 cur, t2
  1594  0f37 f00a               	beq .s0
  1595  0f39 9008               	bcc .s0				; before it
  1596  0f3b a5588508a55a850a   	+LD32 t2, cur			; inside it
  1597                          .s0:
  1598  0f43 a5588550a55a8552   	+LD32 t2, t0
  1599  0f4b 202718             	jsr cut
  1600  0f4e 6470               	stz blk
  1601                          .r:
  1602  0f50 60                 	rts
  1603                          
  1604                          ; the gap after the text, so it's all in a row (buf + its offset). Keeps t0-t5
  1605                          joined:
  1606  0f51 d450               	pei (t0)
  1607  0f53 d452               	pei (t0+2)
  1608  0f55 a5048550a5068552   	+LD32 len, t0
  1609  0f5d 20e716             	jsr gapto
  1610  0f60 68                 	pla
  1611  0f61 8552               	sta t0+2
  1612  0f63 68                 	pla
  1613  0f64 8550               	sta t0
  1614  0f66 60                 	rts
  1615                          
  1616                          ; reverse the bytes from t4 up to t5 (the text joined). Keeps t0-t3
  1617                          	!zone reverse
  1618                          reverse:
  1619  0f67 a90100             	lda #1
  1620  0f6a 85c6               	sta emod
  1621  0f6c 18a54465608548a5...	+PTRAT t4, ptr
  1622  0f79 18a5446564854ca5...	+PTRAT t5, ptr2
  1623                          .l:
  1624  0f86 a54ac54ed004a548...	+CMP32 ptr, ptr2
  1625  0f90 b02a               	bcs .r
  1626  0f92 a54cd002c64ec64c   	+DEC32 ptr2
  1627  0f9a a54ac54ed004a548...	+CMP32 ptr, ptr2
  1628  0fa4 b016               	bcs .r
  1629  0fa6 e220               	+A8
  1630  0fa8 a74c               	lda [ptr2]
  1631  0faa 48                 	pha
  1632  0fab a748               	lda [ptr]
  1633  0fad 874c               	sta [ptr2]
  1634  0faf 68                 	pla
  1635  0fb0 8748               	sta [ptr]
  1636  0fb2 c220               	+A16
  1637  0fb4 e648d002e64a       	+INC32 ptr
  1638  0fba 80ca               	bra .l
  1639                          .r:
  1640  0fbc 60                 	rts
  1641                          
  1642                          ; ---------------------------------------------------------------- files
  1643                          
  1644                          ; ^O R: a file is read in at the cursor
  1645                          	!zone k_read
  1646                          k_read:
  1647  0fbd e220               	+A8
  1648  0fbf a900               	lda #0
  1649  0fc1 8f90ca17           	sta E_INP
  1650  0fc5 c220               	+A16
  1651  0fc7 a9271e             	lda #s_read
  1652  0fca 203212             	jsr askinp
  1653  0fcd 9001               	bcc readin
  1654  0fcf 60                 	rts
  1655                          ; read the file E_INP in at the cursor (it becomes the name if there isn't one)
  1656                          readin:
  1657  0fd0 20f213             	jsr fopen
  1658  0fd3 f003               	beq readopen
  1659  0fd5 4c5214             	jmp ferr
  1660                          ; (the file is open)
  1661                          readopen:
  1662  0fd8 e220a9028f80cb17...	+PUTB 0, 2			; GET_EOF
  1663  0fe2 e220               	+A8
  1664  0fe4 a534               	lda ref
  1665  0fe6 8f81cb17           	sta E_PARM+1
  1666  0fea c220               	+A16
  1667  0fec 22101000d180cb17...	+MLI $d1
  1668  0ff7 f003               	beq +
  1669  0ff9 4c5214             	jmp ferr
  1670  0ffc af82cb17           +	lda E_PARM+2
  1671  1000 8538               	sta n
  1672  1002 af84cb17           	lda E_PARM+4
  1673  1006 29ff00             	and #$00ff
  1674  1009 853a               	sta n+2
  1675  100b a5388554a53a8556   	+LD32 n, t1
  1676  1013 20b816             	jsr room
  1677  1016 9003               	bcc +
  1678  1018 4c5514             	jmp fclose			; (room said "Buffer full")
  1679  101b a5088550a50a8552   +	+LD32 cur, t0
  1680  1023 20c017             	jsr gap
  1681  1026 643c643e           	+CLR32 got
  1682                          .rd:
  1683  102a 38a538e53c8558a5...	+SUB32 n, got, t2
  1684  1037 a558055a           	+ZERO32 t2
  1685  103b d003               	bne +
  1686  103d 4cc310             	jmp .done
  1687                          +
  1688  1040 a55a               	lda t2+2
  1689  1042 d007               	bne .big
  1690  1044 a558               	lda t2
  1691  1046 c90180             	cmp #CHUNK+1
  1692  1049 9005               	bcc .rq
  1693                          .big:
  1694  104b a90080             	lda #CHUNK
  1695  104e 8558               	sta t2
  1696                          .rq:
  1697  1050 e220a9048f80cb17...	+PUTB 0, 4			; READ
  1698  105a e220               	+A8
  1699  105c a534               	lda ref
  1700  105e 8f81cb17           	sta E_PARM+1
  1701  1062 c220               	+A16
  1702  1064 18a54465088548a5...	+ADD32 buf, cur, ptr
  1703  1071 18a548653c8548a5...	+ADD32 ptr, got, ptr
  1704  107e a5488f82cb17e220...	+PUT24 2, ptr
  1705  108e a558               	lda t2
  1706  1090 8f85cb17           	sta E_PARM+5
  1707  1094 22101000ca80cb17...	+MLI $ca
  1708  109f f00d               	beq .got
  1709  10a1 c94c00             	cmp #$4c
  1710  10a4 f01d               	beq .done			; (the end, sooner than GET_EOF said)
  1711  10a6 48                 	pha
  1712  10a7 201011             	jsr .short
  1713  10aa 68                 	pla
  1714  10ab 4c5214             	jmp ferr
  1715                          .got:
  1716  10ae af87cb17           	lda E_PARM+7
  1717  10b2 f00f               	beq .done
  1718  10b4 18                 	clc
  1719  10b5 653c               	adc got
  1720  10b7 853c               	sta got
  1721  10b9 a53e               	lda got+2
  1722  10bb 690000             	adc #0
  1723  10be 853e               	sta got+2
  1724  10c0 4c2a10             	jmp .rd
  1725                          .done:
  1726  10c3 201011             	jsr .short
  1727  10c6 18a54465088548a5...	+PTRAT cur, ptr			; zero bytes would end the text: spaces
  1728  10d3 a53c8554a53e8556   	+LD32 got, t1
  1729                          .zl:
  1730  10db a5540556           	+ZERO32 t1
  1731  10df f01f               	beq .ze
  1732  10e1 a748               	lda [ptr]
  1733  10e3 29ff00             	and #$00ff
  1734  10e6 d008               	bne .zn
  1735  10e8 e220               	+A8
  1736  10ea a920               	lda #' '
  1737  10ec 8748               	sta [ptr]
  1738  10ee c220               	+A16
  1739                          .zn:
  1740  10f0 e648d002e64a       	+INC32 ptr
  1741  10f6 a554d002c656c654   	+DEC32 t1
  1742  10fe 80db               	bra .zl
  1743                          .ze:
  1744  1100 af00ca17           	lda E_FNAME			; the file's name for ^O S, if there isn't one yet
  1745  1104 29ff00             	and #$00ff
  1746  1107 d003               	bne +
  1747  1109 20e515             	jsr inpname
  1748  110c 4c5514             +	jmp fclose
  1749                          .r:
  1750  110f 60                 	rts
  1751                          .short:					; the room not read into goes again
  1752  1110 18a508653c8550a5...	+ADD32 cur, got, t0
  1753  111d 38a538e53c8554a5...	+SUB32 n, got, t1
  1754  112a 4c2718             	jmp cut
  1755                          
  1756                          ; ^O L: a file in place of the text (if the text has changes, after asking)
  1757                          	!zone k_load
  1758                          k_load:
  1759  112d a5c6               	lda emod
  1760  112f f00b               	beq .go
  1761  1131 a9491e             	lda #s_lchg
  1762  1134 20a611             	jsr ask
  1763  1137 c95900             	cmp #'Y'
  1764  113a d015               	bne .r
  1765                          .go:
  1766  113c e220               	+A8
  1767  113e a900               	lda #0
  1768  1140 8f90ca17           	sta E_INP
  1769  1144 c220               	+A16
  1770  1146 a93d1e             	lda #s_load
  1771  1149 203212             	jsr askinp
  1772  114c b003               	bcs .r
  1773  114e 4c5211             	jmp loadfile
  1774                          .r:
  1775  1151 60                 	rts
  1776                          
  1777                          ; the text becomes the file E_INP, which becomes the name. A file that isn't there: an
  1778                          ; empty text, "New file"
  1779                          	!zone loadfile
  1780                          loadfile:
  1781  1152 64506452           	+CLR32 t0
  1782  1156 a5048554a5068556   	+LD32 len, t1
  1783  115e 202718             	jsr cut
  1784  1161 6408640a           	+CLR32 cur
  1785  1165 640c640e           	+CLR32 top
  1786  1169 64106412           	+CLR32 topln
  1787  116d 64146416           	+CLR32 lcol
  1788  1171 641c641e           	+CLR32 bks
  1789  1175 64206422           	+CLR32 bke
  1790  1179 6470               	stz blk
  1791  117b 64ba               	stz drag
  1792  117d 20e515             	jsr inpname
  1793  1180 20f213             	jsr fopen
  1794  1183 f015               	beq .rd
  1795  1185 c94600             	cmp #$46			; (File not found: a new file)
  1796  1188 f003               	beq .nf
  1797  118a 4c5214             	jmp ferr
  1798                          .nf:
  1799  118d 64c6               	stz emod
  1800  118f a9b91e8530a91e00...	+MSG m_new
  1801  1199 60                 	rts
  1802                          .rd:
  1803  119a 20d80f             	jsr readopen
  1804  119d a5300532           	+ZERO32 msg
  1805  11a1 d002               	bne .r				; (an error: the text isn't the file's)
  1806  11a3 64c6               	stz emod
  1807                          .r:
  1808  11a5 60                 	rts
  1809                          
  1810                          ; ask the question A (in this bank) in the status bar -> A = the key (a letter in upper
  1811                          ; case)
  1812                          	!zone ask
  1813                          ask:
  1814  11a6 854c               	sta ptr2
  1815  11a8 a91e00             	lda #EDB
  1816  11ab 854e               	sta ptr2+2
  1817  11ad a20000             	ldx #0
  1818  11b0 201f1f             	jsr sstr
  1819  11b3 868c               	stx vx
  1820  11b5 a95000             	lda #COLS
  1821  11b8 20361f             	jsr spad
  1822  11bb 20231d             	jsr srow
  1823  11be e220               	+A8
  1824  11c0 a58c               	lda vx
  1825  11c2 8f14fc1b           	sta IO_CON_CURSORH
  1826  11c6 a921               	lda #ROWS
  1827  11c8 8f15fc1b           	sta IO_CON_CURSORV
  1828  11cc c220               	+A16
  1829  11ce 202403             	jsr getkey
  1830  11d1 c96100             	cmp #'a'
  1831  11d4 9008               	bcc .r
  1832  11d6 c97b00             	cmp #'z'+1
  1833  11d9 b003               	bcs .r
  1834  11db e91f00             	sbc #$1f			; (carry clear: - $20)
  1835                          .r:
  1836  11de 60                 	rts
  1837                          
  1838                          ; ^O S: the text is saved (the name asked for, the last one offered)
  1839                          	!zone k_save
  1840                          k_save:
  1841  11df a20000             	ldx #0
  1842  11e2 bf00ca17           -	lda E_FNAME,x
  1843  11e6 9f90ca17           	sta E_INP,x
  1844  11ea e8                 	inx
  1845  11eb e8                 	inx
  1846  11ec e04200             	cpx #66
  1847  11ef 90f1               	bcc -
  1848  11f1 a9331e             	lda #s_save
  1849  11f4 203212             	jsr askinp
  1850  11f7 b012               	bcs .r
  1851  11f9 20e515             	jsr inpname
  1852  11fc 64506452           	+CLR32 t0
  1853  1200 a5048554a5068556   	+LD32 len, t1
  1854  1208 4c5012             	jmp savefile
  1855                          .r:
  1856  120b 60                 	rts
  1857                          
  1858                          ; ^O W: the block is written to a file
  1859                          	!zone k_write
  1860                          k_write:
  1861  120c 20540d             	jsr chkblk
  1862  120f b020               	bcs .r
  1863  1211 e220               	+A8
  1864  1213 a900               	lda #0
  1865  1215 8f90ca17           	sta E_INP
  1866  1219 c220               	+A16
  1867  121b a9c21e             	lda #s_write
  1868  121e 203212             	jsr askinp
  1869  1221 b00e               	bcs .r
  1870  1223 20540d             	jsr chkblk
  1871  1226 a5588550a55a8552   	+LD32 t2, t0
  1872  122e 4c5012             	jmp savefile
  1873                          .r:
  1874  1231 60                 	rts
  1875                          
  1876                          ; ask for a file name (the prompt text A, in this bank) into E_INP -> carry set if none
  1877                          ; was given
  1878                          askinp:
  1879  1232 8590               	sta prmt
  1880  1234 a990ca             	lda #E_INP & $ffff
  1881  1237 8594               	sta pin
  1882  1239 a91700             	lda #E_INP >> 16
  1883  123c 8596               	sta pin+2
  1884  123e 20cd1f             	jsr prompt
  1885  1241 b00a               	bcs +
  1886  1243 af90ca17           	lda E_INP
  1887  1247 29ff00             	and #$00ff
  1888  124a d002               	bne ++
  1889  124c 38                 	sec
  1890  124d 60                 +	rts
  1891  124e 18                 ++	clc
  1892  124f 60                 	rts
  1893                          
  1894                          ; save t1 bytes from t0 as the file E_INP (a text file, made if it isn't there)
  1895                          	!zone savefile
  1896                          savefile:
  1897  1250 a5508540a5528542   	+LD32 t0, wpos
  1898  1258 a5548538a556853a   	+LD32 t1, n
  1899  1260 20510f             	jsr joined			; (WRITE takes it from the buffer, in a row)
  1900  1263 e220a9078f80cb17...	+PUTB 0, 7			; CREATE
  1901  126d e220a9908f81cb17...	+PUTB 1, <E_INP
  1902  1277 e220a9ca8f82cb17...	+PUTB 2, >E_INP
  1903  1281 e220a9178f83cb17...	+PUTB 3, ^E_INP
  1904  128b e220a9c38f84cb17...	+PUTB 4, $c3
  1905  1295 e220a9048f85cb17...	+PUTB 5, $04			; TXT
  1906  129f e220a9008f86cb17...	+PUTB 6, 0
  1907  12a9 e220a9008f87cb17...	+PUTB 7, 0
  1908  12b3 e220a9018f88cb17...	+PUTB 8, $01
  1909  12bd e220a9008f89cb17...	+PUTB 9, 0
  1910  12c7 e220a9008f8acb17...	+PUTB 10, 0
  1911  12d1 e220a9008f8bcb17...	+PUTB 11, 0
  1912  12db e220a9008f8ccb17...	+PUTB 12, 0
  1913  12e5 22101000c080cb17...	+MLI $c0
  1914  12f0 f008               	beq .o
  1915  12f2 c94700             	cmp #$47			; it's there already
  1916  12f5 f003               	beq .o
  1917  12f7 4c5214             	jmp ferr
  1918                          .o:
  1919  12fa 20f213             	jsr fopen
  1920  12fd f003               	beq +
  1921  12ff 4c5214             	jmp ferr
  1922  1302 e220a9028f80cb17...+	+PUTB 0, 2			; SET_EOF 0
  1923  130c e220               	+A8
  1924  130e a534               	lda ref
  1925  1310 8f81cb17           	sta E_PARM+1
  1926  1314 c220               	+A16
  1927  1316 e220a9008f82cb17...	+PUTB 2, 0
  1928  1320 e220a9008f83cb17...	+PUTB 3, 0
  1929  132a e220a9008f84cb17...	+PUTB 4, 0
  1930  1334 22101000d080cb17...	+MLI $d0
  1931  133f f003               	beq +
  1932  1341 4c5214             	jmp ferr
  1933  1344 643c643e           +	+CLR32 got
  1934                          .w:
  1935  1348 38a538e53c8558a5...	+SUB32 n, got, t2
  1936  1355 a558055a           	+ZERO32 t2
  1937  1359 f076               	beq .done
  1938  135b a55a               	lda t2+2
  1939  135d d007               	bne .big
  1940  135f a558               	lda t2
  1941  1361 c90180             	cmp #CHUNK+1
  1942  1364 9007               	bcc .rq
  1943                          .big:
  1944  1366 a90080             	lda #CHUNK
  1945  1369 8558               	sta t2
  1946  136b 645a               	stz t2+2
  1947                          .rq:
  1948  136d e220a9048f80cb17...	+PUTB 0, 4			; WRITE
  1949  1377 e220               	+A8
  1950  1379 a534               	lda ref
  1951  137b 8f81cb17           	sta E_PARM+1
  1952  137f c220               	+A16
  1953  1381 18a54465408548a5...	+ADD32 buf, wpos, ptr
  1954  138e 18a548653c8548a5...	+ADD32 ptr, got, ptr
  1955  139b a5488f82cb17e220...	+PUT24 2, ptr
  1956  13ab a558               	lda t2
  1957  13ad 8f85cb17           	sta E_PARM+5
  1958  13b1 22101000cb80cb17...	+MLI $cb
  1959  13bc f003               	beq +
  1960  13be 4c5214             	jmp ferr
  1961  13c1 18a53c6558853ca5...+	+ADD32 got, t2, got
  1962  13ce 4c4813             	jmp .w
  1963                          .done:
  1964  13d1 a5400542           	+ZERO32 wpos			; the whole text: it's as the file is now
  1965  13d5 d00e               	bne .sv
  1966  13d7 a53ac506d004a538...	+CMP32 n, len
  1967  13e1 d002               	bne .sv
  1968  13e3 64c6               	stz emod
  1969                          .sv:
  1970  13e5 a9191f8530a91e00...	+MSG m_saved
  1971  13ef 4c5514             	jmp fclose
  1972                          
  1973                          ; OPEN E_INP -> ref, A = the error (Z set if none)
  1974                          fopen:
  1975  13f2 e220a9038f80cb17...	+PUTB 0, 3
  1976  13fc e220a9908f81cb17...	+PUTB 1, <E_INP
  1977  1406 e220a9ca8f82cb17...	+PUTB 2, >E_INP
  1978  1410 e220a9178f83cb17...	+PUTB 3, ^E_INP
  1979  141a e220a9008f84cb17...	+PUTB 4, <E_IOBUF
  1980  1424 e220a9b08f85cb17...	+PUTB 5, >E_IOBUF
  1981  142e e220a9178f86cb17...	+PUTB 6, ^E_IOBUF
  1982  1438 22101000c880cb17...	+MLI $c8
  1983  1443 d00c               	bne +
  1984  1445 af87cb17           	lda E_PARM+7
  1985  1449 29ff00             	and #$00ff
  1986  144c 8534               	sta ref
  1987  144e a90000             	lda #0				; (Z set)
  1988  1451 60                 +	rts
  1989                          
  1990                          ; an MLI error (A): shown, and the file closed if one is open
  1991                          ferr:
  1992  1452 208814             	jsr mlierr
  1993                          ; close the file if one is open (keeps the message)
  1994                          	!zone fclose
  1995                          fclose:
  1996  1455 a534               	lda ref
  1997  1457 f02e               	beq .r
  1998  1459 e220a9018f80cb17...	+PUTB 0, 1
  1999  1463 e220               	+A8
  2000  1465 a534               	lda ref
  2001  1467 8f81cb17           	sta E_PARM+1
  2002  146b c220               	+A16
  2003  146d 6434               	stz ref
  2004  146f 22101000cc80cb17...	+MLI $cc
  2005  147a f00b               	beq .r
  2006  147c aa                 	tax
  2007  147d a5300532           	+ZERO32 msg			; (a first error is the one shown)
  2008  1481 d004               	bne .r
  2009  1483 8a                 	txa
  2010  1484 208814             	jsr mlierr
  2011                          .r:
  2012  1487 60                 	rts
  2013                          
  2014                          ; the message for the MLI error A: "Error $xx" and what it means
  2015                          	!zone mlierr
  2016                          mlierr:
  2017  1488 8568               	sta t6
  2018  148a a20000             	ldx #0
  2019  148d a00000             	ldy #0
  2020                          .e:
  2021  1490 b9d71e             	lda s_err,y
  2022  1493 29ff00             	and #$00ff
  2023  1496 f006               	beq .hx
  2024  1498 200015             	jsr .put
  2025  149b c8                 	iny
  2026  149c 80f2               	bra .e
  2027                          .hx:
  2028  149e a568               	lda t6
  2029  14a0 4a                 	lsr
  2030  14a1 4a                 	lsr
  2031  14a2 4a                 	lsr
  2032  14a3 4a                 	lsr
  2033  14a4 20f214             	jsr .hex
  2034  14a7 a568               	lda t6
  2035  14a9 20f214             	jsr .hex
  2036  14ac a00000             	ldy #0
  2037                          .l:
  2038  14af b90a15             	lda errtab,y			; the table: the error, its text, a zero
  2039  14b2 29ff00             	and #$00ff
  2040  14b5 f02a               	beq .x				; not in it
  2041  14b7 c8                 	iny
  2042  14b8 c568               	cmp t6
  2043  14ba f00b               	beq .f
  2044                          .s:
  2045  14bc b90a15             	lda errtab,y
  2046  14bf c8                 	iny
  2047  14c0 29ff00             	and #$00ff
  2048  14c3 d0f7               	bne .s
  2049  14c5 80e8               	bra .l
  2050                          .f:
  2051  14c7 a93a00             	lda #':'
  2052  14ca 200015             	jsr .put
  2053  14cd a92000             	lda #' '
  2054  14d0 200015             	jsr .put
  2055                          .c:
  2056  14d3 b90a15             	lda errtab,y
  2057  14d6 29ff00             	and #$00ff
  2058  14d9 f006               	beq .x
  2059  14db 200015             	jsr .put
  2060  14de c8                 	iny
  2061  14df 80f2               	bra .c
  2062                          .x:
  2063  14e1 a90000             	lda #0
  2064  14e4 200015             	jsr .put
  2065  14e7 a940cb             	lda #E_MBUF & $ffff
  2066  14ea 8530               	sta msg
  2067  14ec a91700             	lda #E_MBUF >> 16
  2068  14ef 8532               	sta msg+2
  2069  14f1 60                 	rts
  2070                          .hex:
  2071  14f2 290f00             	and #$000f
  2072  14f5 093000             	ora #'0'
  2073  14f8 c93a00             	cmp #'9'+1
  2074  14fb 9003               	bcc .put
  2075  14fd 690600             	adc #6				; (carry set: + 7)
  2076                          .put:
  2077  1500 e220               	+A8
  2078  1502 9f40cb17           	sta E_MBUF,x
  2079  1506 c220               	+A16
  2080  1508 e8                 	inx
  2081  1509 60                 	rts
  2082                          
  2083                          errtab:
  2084  150a 27                 	!byte $27
  2085  150b 492f4f206572726f...	!tx "I/O error",0
  2086  1515 28                 	!byte $28
  2087  1516 4e6f206465766963...	!tx "No device",0
  2088  1520 2b                 	!byte $2b
  2089  1521 5772697465207072...	!tx "Write protected",0
  2090  1531 40                 	!byte $40
  2091  1532 4261642070617468...	!tx "Bad path name",0
  2092  1540 42                 	!byte $42
  2093  1541 546f6f206d616e79...	!tx "Too many files open",0
  2094  1555 44                 	!byte $44
  2095  1556 50617468206e6f74...	!tx "Path not found",0
  2096  1565 45                 	!byte $45
  2097  1566 566f6c756d65206e...	!tx "Volume not found",0
  2098  1577 46                 	!byte $46
  2099  1578 46696c65206e6f74...	!tx "File not found",0
  2100  1587 47                 	!byte $47
  2101  1588 4475706c69636174...	!tx "Duplicate name",0
  2102  1597 48                 	!byte $48
  2103  1598 4469736b2066756c...	!tx "Disk full",0
  2104  15a2 49                 	!byte $49
  2105  15a3 4469726563746f72...	!tx "Directory full",0
  2106  15b2 4e                 	!byte $4e
  2107  15b3 4163636573732064...	!tx "Access denied",0
  2108  15c1 50                 	!byte $50
  2109  15c2 46696c6520697320...	!tx "File is open",0
  2110  15cf 52                 	!byte $52
  2111  15d0 4e6f742061205072...	!tx "Not a ProDOS volume",0
  2112  15e4 00                 	!byte 0
  2113                          
  2114                          ; E_INP becomes the file's name (E_FNAME)
  2115                          inpname:
  2116  15e5 a20000             	ldx #0
  2117  15e8 bf90ca17           -	lda E_INP,x
  2118  15ec 9f00ca17           	sta E_FNAME,x
  2119  15f0 e8                 	inx
  2120  15f1 e8                 	inx
  2121  15f2 e04200             	cpx #66
  2122  15f5 90f1               	bcc -
  2123  15f7 60                 	rts
  2124                          
  2125                          ; ---------------------------------------------------------------- the text
  2126                          
  2127                          ; the start of the line holding t0 -> t0. Changes ptr
  2128                          	!zone linestart
  2129                          linestart:
  2130  15f8 a5500552           	+ZERO32 t0
  2131  15fc f05a               	beq .r
  2132  15fe 18a54465508548a5...	+PHYS t0, ptr
  2133                          .l:
  2134  1624 a54ac5a6d004a548...	+PREV ptr
  2135  1640 a748               	lda [ptr]
  2136  1642 29ff00             	and #$00ff
  2137  1645 c90d00             	cmp #13
  2138  1648 f00e               	beq .r
  2139  164a a550d002c652c650   	+DEC32 t0
  2140  1652 a5500552           	+ZERO32 t0
  2141  1656 d0cc               	bne .l
  2142                          .r:
  2143  1658 60                 	rts
  2144                          
  2145                          ; the end of the line holding t0 (its return, or the end of the text) -> t0. Changes ptr
  2146                          	!zone lineend
  2147                          lineend:
  2148  1659 18a54465508548a5...	+PHYS t0, ptr
  2149                          .l:
  2150  167f a552c506d004a550...	+CMP32 t0, len
  2151  1689 b02c               	bcs .r
  2152  168b a748               	lda [ptr]
  2153  168d 29ff00             	and #$00ff
  2154  1690 c90d00             	cmp #13
  2155  1693 f022               	beq .r
  2156  1695 e648d002e64aa54a...	+NEXT ptr
  2157  16af e650d002e652       	+INC32 t0
  2158  16b5 80c8               	bra .l
  2159                          .r:
  2160  16b7 60                 	rts
  2161                          
  2162                          ; is there room for t1 more bytes? carry clear if so, else "Buffer full" and carry set.
  2163                          ; Changes t5 only
  2164                          	!zone room
  2165                          room:
  2166  16b8 38a500e5048564a5...	+SUB32 size, len, t5
  2167  16c5 a564d002c666c664   	+DEC32 t5
  2168  16cd a566c556d004a564...	+CMP32 t5, t1
  2169  16d7 9002               	bcc .no
  2170  16d9 18                 	clc
  2171  16da 60                 	rts
  2172                          .no:
  2173  16db a90d1f8530a91e00...	+MSG m_full
  2174  16e5 38                 	sec
  2175  16e6 60                 	rts
  2176                          
  2177                          ; the gap to t0 (moving the text between there and where it was). Keeps t0-t5
  2178                          	!zone gapto
  2179                          gapto:
  2180  16e7 a552c59ad004a550...	+CMP32 t0, gs
  2181  16f1 d001               	bne +
  2182  16f3 60                 	rts
  2183  16f4 9054               +	bcc .dn
  2184  16f6 a59c059e           	+ZERO32 gl			; later: the text after the gap comes down
  2185  16fa d003               	bne +
  2186  16fc 4c9d17             	jmp .s
  2187                          +
  2188  16ff 18a5446598854ca5...	+ADD32 buf, gs, ptr2
  2189  170c 18a54c659c8548a5...	+ADD32 ptr2, gl, ptr
  2190  1719 38a550e5988568a5...	+SUB32 t0, gs, t6
  2191                          .f:
  2192  1726 e220               	+A8
  2193  1728 a748               	lda [ptr]
  2194  172a 874c               	sta [ptr2]
  2195  172c c220               	+A16
  2196  172e e648d002e64a       	+INC32 ptr
  2197  1734 e64cd002e64e       	+INC32 ptr2
  2198  173a a568d002c66ac668   	+DEC32 t6
  2199  1742 a568056a           	+ZERO32 t6
  2200  1746 d0de               	bne .f
  2201  1748 8053               	bra .s
  2202                          .dn:
  2203  174a a59c059e           	+ZERO32 gl			; sooner: the text before the gap goes up
  2204  174e f04d               	beq .s
  2205  1750 18a54465988548a5...	+ADD32 buf, gs, ptr
  2206  175d 18a548659c854ca5...	+ADD32 ptr, gl, ptr2
  2207  176a 38a598e5508568a5...	+SUB32 gs, t0, t6
  2208                          .b:
  2209  1777 a548d002c64ac648   	+DEC32 ptr
  2210  177f a54cd002c64ec64c   	+DEC32 ptr2
  2211  1787 e220               	+A8
  2212  1789 a748               	lda [ptr]
  2213  178b 874c               	sta [ptr2]
  2214  178d c220               	+A16
  2215  178f a568d002c66ac668   	+DEC32 t6
  2216  1797 a568056a           	+ZERO32 t6
  2217  179b d0da               	bne .b
  2218                          .s:
  2219  179d a5508598a552859a   	+LD32 t0, gs
  2220                          ; gsa and gea from gs and gl
  2221                          setga:
  2222  17a5 18a544659885a0a5...	+ADD32 buf, gs, gsa
  2223  17b2 18a5a0659c85a4a5...	+ADD32 gsa, gl, gea
  2224  17bf 60                 	rts
  2225                          
  2226                          ; make room for t1 bytes at t0: the gap goes there and they come out of it, so they're at
  2227                          ; buf + t0 on (the block moves with the text after them). Keeps t0-t5
  2228                          	!zone gap
  2229                          gap:
  2230  17c0 a90100             	lda #1
  2231  17c3 85c6               	sta emod
  2232  17c5 20e716             	jsr gapto
  2233  17c8 18a59865548598a5...	+ADD32 gs, t1, gs
  2234  17d5 38a59ce554859ca5...	+SUB32 gl, t1, gl
  2235  17e2 18a50465548504a5...	+ADD32 len, t1, len
  2236  17ef 20a517             	jsr setga
  2237  17f2 a51ec552d004a51c...	+CMP32 bks, t0			; a block that starts here or later moves
  2238  17fc 900d               	bcc .g1
  2239  17fe 18a51c6554851ca5...	+ADD32 bks, t1, bks
  2240                          .g1:
  2241  180b a522c552d004a520...	+CMP32 bke, t0			; one that ends after here grows or moves
  2242  1815 f00f               	beq .g2
  2243  1817 900d               	bcc .g2
  2244  1819 18a52065548520a5...	+ADD32 bke, t1, bke
  2245                          .g2:
  2246  1826 60                 	rts
  2247                          
  2248                          ; t1 bytes at t0 go: the gap goes there and takes them in (the block and the top of the
  2249                          ; screen follow). Keeps t0, t1
  2250                          	!zone cut
  2251                          cut:
  2252  1827 a5540556           	+ZERO32 t1
  2253  182b d001               	bne .go
  2254  182d 60                 	rts
  2255                          .go:
  2256  182e a90100             	lda #1
  2257  1831 85c6               	sta emod
  2258  1833 20e716             	jsr gapto
  2259  1836 18a59c6554859ca5...	+ADD32 gl, t1, gl
  2260  1843 38a504e5548504a5...	+SUB32 len, t1, len
  2261  1850 20a517             	jsr setga
  2262  1853 18a55065548558a5...	+ADD32 t0, t1, t2		; the end of what went
  2263  1860 a21c00             	ldx #bks
  2264  1863 209618             	jsr .adj
  2265  1866 a22000             	ldx #bke
  2266  1869 209618             	jsr .adj
  2267  186c a552c50ed004a550...	+CMP32 t0, top
  2268  1876 b01d               	bcs .r
  2269  1878 a20c00             	ldx #top			; before the top of the screen
  2270  187b 209618             	jsr .adj
  2271  187e d450               	pei (t0)
  2272  1880 d452               	pei (t0+2)
  2273  1882 d454               	pei (t1)
  2274  1884 d456               	pei (t1+2)
  2275  1886 20c718             	jsr fixtop
  2276  1889 68                 	pla
  2277  188a 8556               	sta t1+2
  2278  188c 68                 	pla
  2279  188d 8554               	sta t1
  2280  188f 68                 	pla
  2281  1890 8552               	sta t0+2
  2282  1892 68                 	pla
  2283  1893 8550               	sta t0
  2284                          .r:
  2285  1895 60                 	rts
  2286                          .adj:					; a position at X: after the end moves down, inside goes
  2287  1896 b502               	lda 2,x				; to the start
  2288  1898 c55a               	cmp t2+2
  2289  189a d004               	bne +
  2290  189c b500               	lda 0,x
  2291  189e c558               	cmp t2
  2292  18a0 900e               +	bcc .a1
  2293  18a2 38                 	sec
  2294  18a3 b500               	lda 0,x
  2295  18a5 e554               	sbc t1
  2296  18a7 9500               	sta 0,x
  2297  18a9 b502               	lda 2,x
  2298  18ab e556               	sbc t1+2
  2299  18ad 9502               	sta 2,x
  2300  18af 60                 	rts
  2301                          .a1:
  2302  18b0 b502               	lda 2,x
  2303  18b2 c552               	cmp t0+2
  2304  18b4 d004               	bne +
  2305  18b6 b500               	lda 0,x
  2306  18b8 c550               	cmp t0
  2307  18ba f00a               +	beq .a2
  2308  18bc 9008               	bcc .a2
  2309  18be a550               	lda t0
  2310  18c0 9500               	sta 0,x
  2311  18c2 a552               	lda t0+2
  2312  18c4 9502               	sta 2,x
  2313                          .a2:
  2314  18c6 60                 	rts
  2315                          
  2316                          ; the top of the screen back on the start of a line, and its line number counted
  2317                          ; (after the text before it changed)
  2318                          	!zone fixtop
  2319                          fixtop:
  2320  18c7 a50ec506d004a50c...	+CMP32 top, len
  2321  18d1 f00a               	beq .a
  2322  18d3 9008               	bcc .a
  2323  18d5 a504850ca506850e   	+LD32 len, top
  2324                          .a:
  2325  18dd a50c8550a50e8552   	+LD32 top, t0
  2326  18e5 20f815             	jsr linestart
  2327  18e8 a550850ca552850e   	+LD32 t0, top
  2328  18f0 64546456           	+CLR32 t1
  2329  18f4 6458645a           	+CLR32 t2
  2330  18f8 18a54465588548a5...	+PHYS t2, ptr
  2331  191e a5508558a552855a   	+LD32 t0, t2
  2332                          .c:
  2333  1926 a558055a           	+ZERO32 t2
  2334  192a f034               	beq .e
  2335  192c a748               	lda [ptr]
  2336  192e 29ff00             	and #$00ff
  2337  1931 c90d00             	cmp #13
  2338  1934 d006               	bne .n
  2339  1936 e654d002e656       	+INC32 t1
  2340                          .n:
  2341  193c e648d002e64aa54a...	+NEXT ptr
  2342  1956 a558d002c65ac658   	+DEC32 t2
  2343  195e 80c6               	bra .c
  2344                          .e:
  2345  1960 a5548510a5568512   	+LD32 t1, topln
  2346  1968 60                 	rts
  2347                          
  2348                          ; ---------------------------------------------------------------- the screen
  2349                          
  2350                          ; move the top of the screen and the left column so the cursor is on the screen; work
  2351                          ; out row and col
  2352                          	!zone visible
  2353                          visible:
  2354  1969 a5088550a50a8552   	+LD32 cur, t0
  2355  1971 20f815             	jsr linestart
  2356  1974 a550855ca552855e   	+LD32 t0, t3			; the cursor's line
  2357                          .u:
  2358  197c a50ec55ed004a50c...	+CMP32 top, t3			; above the top: the top goes up a line at a time
  2359  1986 f027               	beq .d
  2360  1988 9025               	bcc .d
  2361  198a a50c8550a50e8552   	+LD32 top, t0
  2362  1992 a550d002c652c650   	+DEC32 t0
  2363  199a 20f815             	jsr linestart
  2364  199d a550850ca552850e   	+LD32 t0, top
  2365  19a5 a510d002c612c610   	+DEC32 topln
  2366  19ad 80cd               	bra .u
  2367                          .d:
  2368  19af 64606462           	+CLR32 t4			; the rows from the top to the cursor's line
  2369  19b3 a50c8550a50e8552   	+LD32 top, t0
  2370                          .c:
  2371  19bb a552c55ed004a550...	+CMP32 t0, t3
  2372  19c5 b011               	bcs .s
  2373  19c7 205916             	jsr lineend
  2374  19ca e650d002e652       	+INC32 t0
  2375  19d0 e660d002e662       	+INC32 t4
  2376  19d6 80e3               	bra .c
  2377                          .s:
  2378  19d8 a562               	lda t4+2			; below the bottom: the top comes down
  2379  19da d007               	bne .dn
  2380  19dc a560               	lda t4
  2381  19de c92100             	cmp #ROWS
  2382  19e1 9029               	bcc .h
  2383                          .dn:
  2384  19e3 a50c8550a50e8552   	+LD32 top, t0
  2385  19eb 205916             	jsr lineend
  2386  19ee e650d002e652       	+INC32 t0
  2387  19f4 a550850ca552850e   	+LD32 t0, top
  2388  19fc e610d002e612       	+INC32 topln
  2389  1a02 a560d002c662c660   	+DEC32 t4
  2390  1a0a 80cc               	bra .s
  2391                          .h:
  2392  1a0c a5608524a5628526   	+LD32 t4, row
  2393  1a14 38a508e55c8528a5...	+SUB32 cur, t3, col
  2394  1a21 a52ac516d004a528...	+CMP32 col, lcol		; the column: on the screen, or the screen moves
  2395  1a2b 901b               	bcc .x				; (to have the cursor 60 columns in)
  2396  1a2d 18                 	clc
  2397  1a2e a514               	lda lcol
  2398  1a30 695000             	adc #COLS
  2399  1a33 8564               	sta t5
  2400  1a35 a516               	lda lcol+2
  2401  1a37 690000             	adc #0
  2402  1a3a 8566               	sta t5+2
  2403  1a3c a52ac566d004a528...	+CMP32 col, t5
  2404  1a46 901d               	bcc .r
  2405                          .x:
  2406  1a48 38                 	sec
  2407  1a49 a528               	lda col
  2408  1a4b e93c00             	sbc #60
  2409  1a4e 8564               	sta t5
  2410  1a50 a52a               	lda col+2
  2411  1a52 e90000             	sbc #0
  2412  1a55 8566               	sta t5+2
  2413  1a57 b004               	bcs .y
  2414  1a59 64646466           	+CLR32 t5
  2415                          .y:
  2416  1a5d a5648514a5668516   	+LD32 t5, lcol
  2417                          .r:
  2418  1a65 60                 	rts
  2419                          
  2420                          ; draw the text, the status bar and the cursor
  2421                          	!zone render
  2422                          render:
  2423  1a66 64b8               	stz mon				; (all of the screen is drawn again)
  2424  1a68 18a544650c8548a5...	+PHYS top, ptr
  2425  1a8e a50c8554a50e8556   	+LD32 top, t1			; where the row starts in the text
  2426  1a96 6488               	stz eot				; past the end of the text
  2427  1a98 648e               	stz vrow			; the row
  2428  1a9a a20000             	ldx #0				; where it is in the video memory
  2429                          .row:
  2430  1a9d a58e               	lda vrow
  2431  1a9f c92100             	cmp #ROWS
  2432  1aa2 9003               	bcc +
  2433  1aa4 4c0b1c             	jmp .stat
  2434  1aa7 648c               +	stz vx				; the column on the screen
  2435  1aa9 a588               	lda eot
  2436  1aab f003               	beq +
  2437  1aad 4c7e1b             	jmp .fill
  2438  1ab0 a5148558a516855a   +	+LD32 lcol, t2			; the columns left of the screen
  2439                          .sk:
  2440  1ab8 a558055a           	+ZERO32 t2
  2441  1abc f040               	beq .ch
  2442  1abe a556c506d004a554...	+CMP32 t1, len
  2443  1ac8 b034               	bcs .ch
  2444  1aca a748               	lda [ptr]
  2445  1acc 29ff00             	and #$00ff
  2446  1acf c90d00             	cmp #13
  2447  1ad2 f02a               	beq .ch
  2448  1ad4 e648d002e64aa54a...	+NEXT ptr
  2449  1aee e654d002e656       	+INC32 t1
  2450  1af4 a558d002c65ac658   	+DEC32 t2
  2451  1afc 80ba               	bra .sk
  2452                          .ch:
  2453  1afe a58c               	lda vx
  2454  1b00 c95000             	cmp #COLS
  2455  1b03 9003               	bcc +
  2456  1b05 4c911b             	jmp .long
  2457  1b08 a556c506d004a554...+	+CMP32 t1, len
  2458  1b12 9003               	bcc +
  2459  1b14 4c791b             	jmp .eot
  2460  1b17 a57a               +	lda norm			; the block inverted
  2461  1b19 855c               	sta t3
  2462  1b1b a570               	lda blk
  2463  1b1d f01c               	beq .na
  2464  1b1f a556c51ed004a554...	+CMP32 t1, bks
  2465  1b29 9010               	bcc .na
  2466  1b2b a556c522d004a554...	+CMP32 t1, bke
  2467  1b35 b004               	bcs .na
  2468  1b37 a57c               	lda inv
  2469  1b39 855c               	sta t3
  2470                          .na:
  2471  1b3b a748               	lda [ptr]
  2472  1b3d 29ff00             	and #$00ff
  2473  1b40 8560               	sta t4
  2474  1b42 e648d002e64aa54a...	+NEXT ptr
  2475  1b5c e654d002e656       	+INC32 t1
  2476  1b62 a560               	lda t4
  2477  1b64 c90d00             	cmp #13
  2478  1b67 f005               	beq .cr
  2479  1b69 20f51b             	jsr .put
  2480  1b6c 8090               	bra .ch
  2481                          .cr:
  2482  1b6e a572               	lda showcr			; a return: its symbol (character $0D)
  2483  1b70 f00c               	beq .fill
  2484  1b72 a560               	lda t4
  2485  1b74 20f51b             	jsr .put
  2486  1b77 8005               	bra .fill
  2487                          .eot:
  2488  1b79 a90100             	lda #1
  2489  1b7c 8588               	sta eot
  2490                          .fill:
  2491  1b7e a57a               	lda norm
  2492  1b80 855c               	sta t3
  2493                          .f:
  2494  1b82 a58c               	lda vx
  2495  1b84 c95000             	cmp #COLS
  2496  1b87 b067               	bcs .next
  2497  1b89 a92000             	lda #' '
  2498  1b8c 20f51b             	jsr .put
  2499  1b8f 80f1               	bra .f
  2500                          .long:					; the rest of the line is right of the screen
  2501  1b91 a556c506d004a554...	+CMP32 t1, len
  2502  1b9b b04e               	bcs .le
  2503  1b9d a748               	lda [ptr]
  2504  1b9f 29ff00             	and #$00ff
  2505  1ba2 c90d00             	cmp #13
  2506  1ba5 f022               	beq .lc
  2507  1ba7 e648d002e64aa54a...	+NEXT ptr
  2508  1bc1 e654d002e656       	+INC32 t1
  2509  1bc7 80c8               	bra .long
  2510                          .lc:
  2511  1bc9 e648d002e64aa54a...	+NEXT ptr
  2512  1be3 e654d002e656       	+INC32 t1
  2513  1be9 8005               	bra .next
  2514                          .le:
  2515  1beb a90100             	lda #1
  2516  1bee 8588               	sta eot
  2517                          .next:
  2518  1bf0 e68e               	inc vrow
  2519  1bf2 4c9d1a             	jmp .row
  2520                          .put:					; the character A in the color t3, at X
  2521  1bf5 29ff00             	and #$00ff
  2522  1bf8 8564               	sta t5
  2523  1bfa a55c               	lda t3
  2524  1bfc eb                 	xba
  2525  1bfd 2900ff             	and #$ff00
  2526  1c00 0564               	ora t5
  2527  1c02 9f000018           	sta VID,x
  2528  1c06 e8                 	inx
  2529  1c07 e8                 	inx
  2530  1c08 e68c               	inc vx
  2531  1c0a 60                 	rts
  2532                          .stat:
  2533  1c0b 20241c             	jsr status
  2534  1c0e e220               	+A8
  2535  1c10 a528               	lda col
  2536  1c12 38                 	sec
  2537  1c13 e514               	sbc lcol
  2538  1c15 8f14fc1b           	sta IO_CON_CURSORH
  2539  1c19 a524               	lda row
  2540  1c1b 8f15fc1b           	sta IO_CON_CURSORV
  2541  1c1f c220               	+A16
  2542  1c21 4c8f04             	jmp mshow
  2543                          
  2544                          ; the status bar: a message, the ^O or ^Q menu, or where the cursor is
  2545                          	!zone status
  2546                          status:
  2547  1c24 a20000             	ldx #0				; X: where it is in E_SBUF
  2548  1c27 a5300532           	+ZERO32 msg
  2549  1c2b f00e               	beq .pf
  2550  1c2d a530854ca532854e   	+LD32 msg, ptr2
  2551  1c35 201f1f             	jsr sstr
  2552  1c38 4c1d1d             	jmp .pad
  2553                          .pf:
  2554  1c3b a578               	lda pfx
  2555  1c3d f021               	beq .n
  2556  1c3f a9881d854ca91e00...	+TXT omenu, ptr2
  2557  1c49 a578               	lda pfx
  2558  1c4b c94f00             	cmp #'O'
  2559  1c4e f00a               	beq .m
  2560  1c50 a9d91d854ca91e00...	+TXT qmenu, ptr2
  2561                          .m:
  2562  1c5a 201f1f             	jsr sstr
  2563  1c5d 4c1d1d             	jmp .pad
  2564                          .n:
  2565  1c60 a94f1d854ca91e00...	+TXT st_ln, ptr2
  2566  1c6a 201f1f             	jsr sstr
  2567  1c6d 18a51065248550a5...	+ADD32 topln, row, t0
  2568  1c7a e650d002e652       	+INC32 t0
  2569  1c80 204b1f             	jsr sdec
  2570  1c83 a9551d854ca91e00...	+TXT st_co, ptr2
  2571  1c8d 201f1f             	jsr sstr
  2572  1c90 a5288550a52a8552   	+LD32 col, t0
  2573  1c98 e650d002e652       	+INC32 t0
  2574  1c9e 204b1f             	jsr sdec
  2575  1ca1 a95c1d854ca91e00...	+TXT st_le, ptr2
  2576  1cab 201f1f             	jsr sstr
  2577  1cae a5048550a5068552   	+LD32 len, t0
  2578  1cb6 204b1f             	jsr sdec
  2579  1cb9 a9631d854ca91e00...	+TXT st_fr, ptr2
  2580  1cc3 201f1f             	jsr sstr
  2581  1cc6 38a500e5048550a5...	+SUB32 size, len, t0
  2582  1cd3 a550d002c652c650   	+DEC32 t0
  2583  1cdb 204b1f             	jsr sdec
  2584  1cde a96b1d854ca91e00...	+TXT st_in, ptr2
  2585  1ce8 a574               	lda ins
  2586  1cea d00a               	bne .i
  2587  1cec a9711d854ca91e00...	+TXT st_ov, ptr2
  2588                          .i:
  2589  1cf6 201f1f             	jsr sstr
  2590  1cf9 a572               	lda showcr
  2591  1cfb f00d               	beq .nc
  2592  1cfd a9771d854ca91e00...	+TXT st_cr, ptr2
  2593  1d07 201f1f             	jsr sstr
  2594                          .nc:
  2595  1d0a a94500             	lda #69
  2596  1d0d 20361f             	jsr spad
  2597  1d10 a97c1d854ca91e00...	+TXT st_mn, ptr2
  2598  1d1a 201f1f             	jsr sstr
  2599                          .pad:
  2600  1d1d a95000             	lda #COLS
  2601  1d20 20361f             	jsr spad
  2602                          ; put the 80 characters of E_SBUF on the status row
  2603                          srow:
  2604  1d23 a9e0ca             	lda #E_SBUF & $ffff
  2605  1d26 854c               	sta ptr2
  2606  1d28 a91700             	lda #E_SBUF >> 16
  2607  1d2b 854e               	sta ptr2+2
  2608  1d2d a57c               	lda inv
  2609  1d2f eb                 	xba
  2610  1d30 2900ff             	and #$ff00
  2611  1d33 8568               	sta t6
  2612  1d35 a00000             	ldy #0
  2613  1d38 a2a014             	ldx #ROWS*COLS*2
  2614  1d3b b74c               -	lda [ptr2],y
  2615  1d3d 29ff00             	and #$00ff
  2616  1d40 0568               	ora t6
  2617  1d42 9f000018           	sta VID,x
  2618  1d46 e8                 	inx
  2619  1d47 e8                 	inx
  2620  1d48 c8                 	iny
  2621  1d49 c05000             	cpy #COLS
  2622  1d4c 90ed               	bcc -
  2623  1d4e 60                 	rts
  2624                          
  2625                          st_ln:
  2626  1d4f 4c696e652000       	!tx "Line ",0
  2627                          st_co:
  2628  1d55 2020436f6c2000     	!tx "  Col ",0
  2629                          st_le:
  2630  1d5c 20204c656e2000     	!tx "  Len ",0
  2631                          st_fr:
  2632  1d63 2020467265652000   	!tx "  Free ",0
  2633                          st_in:
  2634  1d6b 2020496e7300       	!tx "  Ins",0
  2635                          st_ov:
  2636  1d71 20204f767200       	!tx "  Ovr",0
  2637                          st_cr:
  2638  1d77 2020435200         	!tx "  CR",0
  2639                          st_mn:
  2640  1d7c 5e4f205e51206d65...	!tx "^O ^Q menus",0
  2641                          omenu:
  2642  1d88 5e4f20422f4b2062...	!tx "^O B/K block H hide C copy V move Y del R read L load S save W write D CR X exit",0
  2643                          qmenu:
  2644  1dd9 5e51205320737461...	!tx "^Q S start of line D end of line R top C bottom Y delete to end F find",0
  2645                          s_find:
  2646  1e20 46696e643a2000     	!tx "Find: ",0
  2647                          s_read:
  2648  1e27 526561642066696c...	!tx "Read file: ",0
  2649                          s_save:
  2650  1e33 536176652061733a...	!tx "Save as: ",0
  2651                          s_load:
  2652  1e3d 4c6f61642066696c...	!tx "Load file: ",0
  2653                          s_lchg:
  2654  1e49 5468652074657874...	!tx "The text has changes that haven't been saved. Load anyway (Y/N)? ",0
  2655                          s_xchg:
  2656  1e8b 5361766520746865...	!tx "Save the changes (Y/N, Esc goes on editing)? ",0
  2657                          m_new:
  2658  1eb9 4e65772066696c65...	!tx "New file",0
  2659                          s_write:
  2660  1ec2 5772697465207468...	!tx "Write the block to: ",0
  2661                          s_err:
  2662  1ed7 4572726f72202400   	!tx "Error $",0
  2663                          m_nf:
  2664  1edf 4e6f7420666f756e...	!tx "Not found",0
  2665                          m_noblk:
  2666  1ee9 4e6f20626c6f636b...	!tx "No block",0
  2667                          m_inblk:
  2668  1ef2 5468652063757273...	!tx "The cursor is in the block",0
  2669                          m_full:
  2670  1f0d 4275666665722066...	!tx "Buffer full",0
  2671                          m_saved:
  2672  1f19 536176656400       	!tx "Saved",0
  2673                          
  2674                          ; the zero terminated string at ptr2 to E_SBUF at X (X moves on). Changes Y
  2675                          sstr:
  2676  1f1f a00000             	ldy #0
  2677  1f22 b74c               -	lda [ptr2],y
  2678  1f24 29ff00             	and #$00ff
  2679  1f27 f00c               	beq +
  2680  1f29 e220               	+A8
  2681  1f2b 9fe0ca17           	sta E_SBUF,x
  2682  1f2f c220               	+A16
  2683  1f31 e8                 	inx
  2684  1f32 c8                 	iny
  2685  1f33 80ed               	bra -
  2686  1f35 60                 +	rts
  2687                          
  2688                          ; spaces to E_SBUF up to column A (X moves on)
  2689                          spad:
  2690  1f36 8564               	sta t5
  2691  1f38 e464               -	cpx t5
  2692  1f3a b00e               	bcs +
  2693  1f3c a92000             	lda #' '
  2694  1f3f e220               	+A8
  2695  1f41 9fe0ca17           	sta E_SBUF,x
  2696  1f45 c220               	+A16
  2697  1f47 e8                 	inx
  2698  1f48 80ee               	bra -
  2699  1f4a 60                 +	rts
  2700                          
  2701                          ; t0 (unsigned) in decimal to E_SBUF at X (X moves on). Changes t0, t4, t5, Y
  2702                          	!zone sdec
  2703                          sdec:
  2704  1f4b 6464               	stz t5				; a digit was put
  2705  1f4d a00000             	ldy #0
  2706                          .l:
  2707  1f50 c02400             	cpy #36
  2708  1f53 f044               	beq .one
  2709  1f55 a93000             	lda #'0'
  2710  1f58 8560               	sta t4
  2711                          .s:
  2712  1f5a a552               	lda t0+2
  2713  1f5c d9ab1f             	cmp pow10+2,y
  2714  1f5f d005               	bne +
  2715  1f61 a550               	lda t0
  2716  1f63 d9a91f             	cmp pow10,y
  2717  1f66 9013               +	bcc .d
  2718  1f68 38                 	sec
  2719  1f69 a550               	lda t0
  2720  1f6b f9a91f             	sbc pow10,y
  2721  1f6e 8550               	sta t0
  2722  1f70 a552               	lda t0+2
  2723  1f72 f9ab1f             	sbc pow10+2,y
  2724  1f75 8552               	sta t0+2
  2725  1f77 e660               	inc t4
  2726  1f79 80df               	bra .s
  2727                          .d:
  2728  1f7b a560               	lda t4
  2729  1f7d c93000             	cmp #'0'
  2730  1f80 d004               	bne .p
  2731  1f82 a564               	lda t5
  2732  1f84 f00d               	beq .n
  2733                          .p:
  2734  1f86 e664               	inc t5
  2735  1f88 a560               	lda t4
  2736  1f8a e220               	+A8
  2737  1f8c 9fe0ca17           	sta E_SBUF,x
  2738  1f90 c220               	+A16
  2739  1f92 e8                 	inx
  2740                          .n:
  2741  1f93 c8                 	iny
  2742  1f94 c8                 	iny
  2743  1f95 c8                 	iny
  2744  1f96 c8                 	iny
  2745  1f97 80b7               	bra .l
  2746                          .one:
  2747  1f99 a550               	lda t0
  2748  1f9b 18                 	clc
  2749  1f9c 693000             	adc #'0'
  2750  1f9f e220               	+A8
  2751  1fa1 9fe0ca17           	sta E_SBUF,x
  2752  1fa5 c220               	+A16
  2753  1fa7 e8                 	inx
  2754  1fa8 60                 	rts
  2755                          pow10:
  2756  1fa9 00ca9a3b00e1f505...	!32 1000000000, 100000000, 10000000, 1000000, 100000, 10000, 1000, 100, 10
  2757                          
  2758                          ; ask for a line in the status bar: prmt = the prompt (in this bank), pin = the counted
  2759                          ; string to edit (up to 64 characters; it starts as it is). Return takes it (carry clear),
  2760                          ; Escape doesn't (carry set). Delete and the left arrow rub out
  2761                          	!zone prompt
  2762                          prompt:
  2763                          .draw:
  2764  1fcd a20000             	ldx #0
  2765  1fd0 a590               	lda prmt
  2766  1fd2 854c               	sta ptr2
  2767  1fd4 a91e00             	lda #EDB
  2768  1fd7 854e               	sta ptr2+2
  2769  1fd9 201f1f             	jsr sstr
  2770  1fdc a794               	lda [pin]
  2771  1fde 29ff00             	and #$00ff
  2772  1fe1 8564               	sta t5
  2773  1fe3 a00100             	ldy #1
  2774                          .cl:
  2775  1fe6 a564               	lda t5
  2776  1fe8 f010               	beq .ce
  2777  1fea b794               	lda [pin],y
  2778  1fec e220               	+A8
  2779  1fee 9fe0ca17           	sta E_SBUF,x
  2780  1ff2 c220               	+A16
  2781  1ff4 e8                 	inx
  2782  1ff5 c8                 	iny
  2783  1ff6 c664               	dec t5
  2784  1ff8 80ec               	bra .cl
  2785                          .ce:
  2786  1ffa 868c               	stx vx				; the cursor
  2787  1ffc a95000             	lda #COLS
  2788  1fff 20361f             	jsr spad
  2789  2002 20231d             	jsr srow
  2790  2005 e220               	+A8
  2791  2007 a58c               	lda vx
  2792  2009 8f14fc1b           	sta IO_CON_CURSORH
  2793  200d a921               	lda #ROWS
  2794  200f 8f15fc1b           	sta IO_CON_CURSORV
  2795  2013 c220               	+A16
  2796  2015 202403             	jsr getkey
  2797  2018 c90d00             	cmp #13
  2798  201b f042               	beq .ok
  2799  201d c91b00             	cmp #$1b
  2800  2020 f03f               	beq .can
  2801  2022 c90800             	cmp #8
  2802  2025 f024               	beq .bs
  2803  2027 c97f00             	cmp #$7f
  2804  202a f01f               	beq .bs
  2805  202c c92000             	cmp #$20
  2806  202f 909c               	bcc .draw
  2807  2031 a794               	lda [pin]
  2808  2033 29ff00             	and #$00ff
  2809  2036 c94000             	cmp #64
  2810  2039 b092               	bcs .draw
  2811  203b 1a                 	inc
  2812  203c a8                 	tay
  2813  203d e220               	+A8
  2814  203f a58a               	lda key
  2815  2041 9794               	sta [pin],y
  2816  2043 98                 	tya
  2817  2044 8794               	sta [pin]
  2818  2046 c220               	+A16
  2819  2048 4ccd1f             	jmp .draw
  2820                          .bs:
  2821  204b a794               	lda [pin]
  2822  204d 29ff00             	and #$00ff
  2823  2050 d003               	bne +
  2824  2052 4ccd1f             	jmp .draw
  2825  2055 3a                 +	dec
  2826  2056 e220               	+A8
  2827  2058 8794               	sta [pin]
  2828  205a c220               	+A16
  2829  205c 4ccd1f             	jmp .draw
  2830                          .ok:
  2831  205f 18                 	clc
  2832  2060 60                 	rts
  2833                          .can:
  2834  2061 38                 	sec
  2835  2062 60                 	rts
  2836                          
  2837                          edend
  2838                          !if edend > $10000 {
  2839                          	!error "the editor doesn't fit in bank $1E"
  2840                          }
