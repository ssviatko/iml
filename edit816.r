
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
    67                          E_ROWS		= $17cd00		; (32 x ROWS+1) where each row started in the text (render)
    68                          
    69                          ; ---------------------------------------------------------------- direct page
    70                          ; 32 bit: positions and counts
    71                          size		= $00			; the buffer's size
    72                          len		= $04			; the text's length
    73                          cur		= $08			; the cursor
    74                          top		= $0c			; the start of the line at the top of the screen
    75                          topln		= $10			; its line number (0 = the first)
    76                          lcol		= $14			; the column at the left of the screen
    77                          goal		= $18			; the column up and down try to keep
    78                          bks		= $1c			; the block: its start,
    79                          bke		= $20			; and its end (shown if blk and bks < bke)
    80                          row		= $24			; the cursor's row on the screen (visible)
    81                          col		= $28			; its column in the line (visible)
    82                          tbl		= $2c			; the caller's table (long pointer)
    83                          msg		= $30			; a message for the status bar (long pointer, 0 = none)
    84                          ref		= $34			; a file's ref_num (0 = none open)
    85                          n		= $38			; READ/WRITE: the bytes to move,
    86                          got		= $3c			; and those moved so far
    87                          wpos		= $40			; WRITE: where from
    88                          buf		= $44			; the buffer (long pointer)
    89                          ptr		= $48			; long pointers
    90                          ptr2		= $4c
    91                          t0		= $50			; scratch: any JSR can change these
    92                          t1		= $54
    93                          t2		= $58
    94                          t3		= $5c
    95                          t4		= $60
    96                          t5		= $64
    97                          t6		= $68
    98                          ; 16 bit
    99                          ssave		= $6c			; S at the start (k_exit)
   100                          ecall		= $6e			; 1: the caller was in emulation mode
   101                          blk		= $70			; the block is shown
   102                          showcr		= $72			; returns are shown
   103                          ins		= $74			; insert (else overwrite)
   104                          vert		= $76			; the last command moved up or down (keeps goal)
   105                          pfx		= $78			; ^O or ^Q waiting for its letter ('O', 'Q'), else 0
   106                          norm		= $7a			; the text color,
   107                          inv		= $7c			; and inverted
   108                          mode		= $7e			; the screen as it was: the video mode,
   109                          color		= $80			; the color,
   110                          cursh		= $82			; the cursor
   111                          cursv		= $84
   112                          cflag		= $86
   113                          eot		= $88			; render: past the end of the text
   114                          key		= $8a			; the key
   115                          vx		= $8c			; render: the column; prompt: the cursor
   116                          vrow		= $8e			; render: the row
   117                          prmt		= $90			; prompt: its text (in this bank)
   118                          pin		= $94			; prompt: the counted string (long pointer)
   119                          ; 32 bit: the gap (the buffer is a gap buffer: see edit68.s)
   120                          gs		= $98			; where it is in the text,
   121                          gl		= $9c			; its length (size - 1 - len),
   122                          gsa		= $a0			; its address,
   123                          gea		= $a4			; and the address of the text after it
   124                          ; the mouse
   125                          mx		= $a8			; its column (-1: not seen yet),
   126                          my		= $aa			; its row
   127                          maddr		= $ac			; (long) the color byte of the cell the mouse cursor is on
   128                          manc		= $b0			; (32) a drag: where it started in the text
   129                          mcol		= $b4			; the cell's color before the mouse cursor,
   130                          mhc		= $b6			; and with it
   131                          mon		= $b8			; the mouse cursor is drawn
   132                          drag		= $ba			; the left button is held: a drag marks the block
   133                          mint		= $bc			; IO_MOUSEQ_INT as it was
   134                          ex		= $be			; mtake: the event's column,
   135                          ey		= $c0			; its row,
   136                          eb		= $c2			; its button,
   137                          ek		= $c4			; and what it is (1 press, 2 release, 3 move)
   138                          emod		= $c6			; the text has changed since it was loaded or saved
   139                          part		= $c8			; a drag changed only the block: redraw plo-phi's rows
   140                          rowp		= $ca			; render, prender: the row's offset in E_ROWS
   141                          rtop		= $cc			; (32) top when E_ROWS was made ($FFFFFFFF: the screen is stale)
   142                          rlcol		= $d0			; (32) lcol then
   143                          plo		= $d4			; (32) a drag: the text that may have changed color, from
   144                          phi		= $d8			; (32) here to here
   145                          
   146                          ; ---------------------------------------------------------------- macros
   147                          
   148                          !macro A8 {
   149                          	sep #$20
   150                          	!as
   151                          }
   152                          !macro A16 {
   153                          	rep #$20
   154                          	!al
   155                          }
   156                          !macro CLR32 .r {			; r = 0
   157                          	stz .r
   158                          	stz .r+2
   159                          }
   160                          !macro LD32 .s, .r {			; r = s
   161                          	lda .s
   162                          	sta .r
   163                          	lda .s+2
   164                          	sta .r+2
   165                          }
   166                          !macro ADD32 .a, .b, .r {		; r = a + b
   167                          	clc
   168                          	lda .a
   169                          	adc .b
   170                          	sta .r
   171                          	lda .a+2
   172                          	adc .b+2
   173                          	sta .r+2
   174                          }
   175                          !macro SUB32 .a, .b, .r {		; r = a - b (carry clear if it borrowed)
   176                          	sec
   177                          	lda .a
   178                          	sbc .b
   179                          	sta .r
   180                          	lda .a+2
   181                          	sbc .b+2
   182                          	sta .r+2
   183                          }
   184                          !macro CMP32 .a, .b {			; a vs b, unsigned: carry set if a >= b, Z if equal
   185                          	lda .a+2
   186                          	cmp .b+2
   187                          	bne +
   188                          	lda .a
   189                          	cmp .b
   190                          +
   191                          }
   192                          !macro INC32 .r {
   193                          	inc .r
   194                          	bne +
   195                          	inc .r+2
   196                          +
   197                          }
   198                          !macro DEC32 .r {
   199                          	lda .r
   200                          	bne +
   201                          	dec .r+2
   202                          +	dec .r
   203                          }
   204                          !macro ZERO32 .r {			; Z set if r = 0
   205                          	lda .r
   206                          	ora .r+2
   207                          }
   208                          !macro PTRAT .o, .p {			; p = buf + o
   209                          	+ADD32 buf, .o, .p
   210                          }
   211                          !macro PHYS .o, .p {			; p = the address of the text's byte o (past the gap if
   212                          	+ADD32 buf, .o, .p		; it's after it)
   213                          	+CMP32 .o, gs
   214                          	bcc +
   215                          	+ADD32 .p, gl, .p
   216                          +
   217                          }
   218                          !macro NEXT .p {			; p on to the next byte of the text (over the gap)
   219                          	+INC32 .p
   220                          	+CMP32 .p, gsa
   221                          	bne +
   222                          	+LD32 gea, .p
   223                          +
   224                          }
   225                          !macro PREV .p {			; p back to the byte before (over the gap)
   226                          	+CMP32 .p, gea
   227                          	bne +
   228                          	+LD32 gsa, .p
   229                          +
   230                          	+DEC32 .p
   231                          }
   232                          !macro MSG .s {				; show message s (a label in this bank)
   233                          	lda #.s
   234                          	sta msg
   235                          	lda #EDB
   236                          	sta msg+2
   237                          }
   238                          !macro TXT .s, .p {			; long pointer p = label s in this bank
   239                          	lda #.s
   240                          	sta .p
   241                          	lda #EDB
   242                          	sta .p+2
   243                          }
   244                          !macro MLI .c {				; the MLI call c with the table at E_PARM -> A = the error,
   245                          	jsl $001010			; Z set if none
   246                          	!byte .c
   247                          	!24 E_PARM
   248                          	and #$00ff
   249                          }
   250                          !macro PUT24 .off, .s {			; the 24 bit s to E_PARM+off (A 16 bits)
   251                          	lda .s
   252                          	sta E_PARM+.off
   253                          	+A8
   254                          	lda .s+2
   255                          	sta E_PARM+.off+2
   256                          	+A16
   257                          }
   258                          !macro PUTB .off, .v {			; the byte v to E_PARM+off (A 16 bits)
   259                          	+A8
   260                          	lda #.v
   261                          	sta E_PARM+.off
   262                          	+A16
   263                          }
   264                          
   265                          ; ---------------------------------------------------------------- the header
   266                          
   267                          	* = $0000
   268                          	!al
   269                          	!rl
   270                          
   271  0000 4c1e00             	jmp editor			; +0 the editor
   272  0003 4c1600             	jmp editfile			; +3 the editor, on a file (the table's +9: its name)
   273  0006 0000               	!byte 0,0			; +6
   274  0008 494d4c4544495452   	!tx "IMLEDITR"			; +8
   275  0010 00001e00           	!32 EDBASE			; +16 where this was assembled for
   276  0014 0001               	!word $0100			; +20 version
   277                          
   278                          ; ---------------------------------------------------------------- start and end
   279                          
   280                          	!zone editor
   281                          editfile:
   282  0016 08                 	php
   283  0017 e220               	+A8
   284  0019 48                 	pha
   285  001a a901               	lda #1
   286  001c 8006               	bra edmode
   287                          editor:
   288  001e 08                 	php
   289  001f e220               	+A8
   290  0021 48                 	pha
   291  0022 a900               	lda #0
   292                          edmode:
   293  0024 8fd0cb17           	sta+3 E_FMODE
   294  0028 68                 	pla
   295  0029 28                 	plp
   296                          	!al
   297  002a 08                 	php				; the caller's P
   298  002b 18                 	clc
   299  002c fb                 	xce				; native (carry: the caller's E)
   300  002d c230               	rep #$30
   301                          	!al
   302                          	!rl
   303  002f 48                 	pha
   304  0030 da                 	phx
   305  0031 5a                 	phy
   306  0032 8b                 	phb
   307  0033 0b                 	phd
   308  0034 a9000e             	lda #EDP			; (C is kept)
   309  0037 5b                 	tcd
   310  0038 a90000             	lda #0
   311  003b 2a                 	rol
   312  003c 856e               	sta ecall
   313  003e 4b                 	phk
   314  003f ab                 	plb
   315                          	; the stack: 1 D, 3 B, 4 Y, 6 X, 8 A, 10 P, 11 the return address (3)
   316  0040 a30b               	lda 11,s			; the table: the 3 bytes after the JSL
   317  0042 8550               	sta t0
   318  0044 a30d               	lda 13,s
   319  0046 29ff00             	and #$00ff
   320  0049 8552               	sta t0+2
   321  004b a00100             	ldy #1
   322  004e b750               	lda [t0],y
   323  0050 852c               	sta tbl
   324  0052 a00300             	ldy #3
   325  0055 b750               	lda [t0],y
   326  0057 29ff00             	and #$00ff
   327  005a 852e               	sta tbl+2
   328  005c a30b               	lda 11,s			; return past them
   329  005e 18                 	clc
   330  005f 690300             	adc #3
   331  0062 830b               	sta 11,s
   332  0064 3b                 	tsc
   333  0065 856c               	sta ssave
   334  0067 a00000             	ldy #0				; the buffer
   335  006a b72c               	lda [tbl],y
   336  006c 8544               	sta buf
   337  006e a00200             	ldy #2
   338  0071 b72c               	lda [tbl],y
   339  0073 29ff00             	and #$00ff
   340  0076 8546               	sta buf+2
   341  0078 a00300             	ldy #3				; its size
   342  007b b72c               	lda [tbl],y
   343  007d 8500               	sta size
   344  007f a00500             	ldy #5
   345  0082 b72c               	lda [tbl],y
   346  0084 29ff00             	and #$00ff
   347  0087 8502               	sta size+2
   348  0089 a5000502           	+ZERO32 size
   349  008d d014               	bne .go
   350  008f a00600             	ldy #6				; no room at all: a length of 0
   351  0092 a90000             	lda #0
   352  0095 972c               	sta [tbl],y
   353  0097 e220               	+A8
   354  0099 a00800             	ldy #8
   355  009c 972c               	sta [tbl],y
   356  009e c220               	+A16
   357  00a0 4c3603             	jmp edret
   358                          .go:
   359  00a3 a5008554a5028556   	+LD32 size, t1			; the longest text
   360  00ab a554d002c656c654   	+DEC32 t1
   361  00b3 64506452           	+CLR32 t0
   362  00b7 a5448548a546854a   	+LD32 buf, ptr
   363                          .z:
   364  00bf a552c556d004a550...	+CMP32 t0, t1
   365  00c9 b015               	bcs .cut
   366  00cb a748               	lda [ptr]
   367  00cd 29ff00             	and #$00ff
   368  00d0 f016               	beq .len
   369  00d2 e648d002e64a       	+INC32 ptr
   370  00d8 e650d002e652       	+INC32 t0
   371  00de 80df               	bra .z
   372                          .cut:
   373  00e0 e220               	+A8				; (no zero: it ends where the buffer does)
   374  00e2 a900               	lda #0
   375  00e4 8748               	sta [ptr]
   376  00e6 c220               	+A16
   377                          .len:
   378  00e8 a5508504a5528506   	+LD32 t0, len
   379  00f0 a5048598a506859a   	+LD32 len, gs			; the gap: after the text
   380  00f8 38a500e504859ca5...	+SUB32 size, len, gl
   381  0105 a59cd002c69ec69c   	+DEC32 gl
   382  010d 200d18             	jsr setga
   383  0110 6408640a           	+CLR32 cur
   384  0114 640c640e           	+CLR32 top
   385  0118 64106412           	+CLR32 topln
   386  011c 64146416           	+CLR32 lcol
   387  0120 6418641a           	+CLR32 goal
   388  0124 641c641e           	+CLR32 bks
   389  0128 64206422           	+CLR32 bke
   390  012c 64306432           	+CLR32 msg
   391  0130 64346436           	+CLR32 ref
   392  0134 6470               	stz blk
   393  0136 a90100             	lda #1
   394  0139 8572               	sta showcr
   395  013b 8574               	sta ins
   396  013d 6478               	stz pfx
   397  013f e220               	+A8
   398  0141 a900               	lda #0
   399  0143 8f00ca17           	sta E_FNAME
   400  0147 8f48ca17           	sta E_FIND
   401                          	; keep the screen
   402  014b af20fc1b           	lda IO_VIDMODE
   403  014f 857e               	sta mode
   404  0151 af11fc1b           	lda IO_CON_COLOR
   405  0155 8580               	sta color
   406  0157 af14fc1b           	lda IO_CON_CURSORH
   407  015b 8582               	sta cursh
   408  015d af15fc1b           	lda IO_CON_CURSORV
   409  0161 8584               	sta cursv
   410  0163 af16fc1b           	lda IO_CON_CURSOR
   411  0167 8586               	sta cflag
   412  0169 647f               	stz mode+1
   413  016b 6481               	stz color+1
   414  016d 6483               	stz cursh+1
   415  016f 6485               	stz cursv+1
   416  0171 6487               	stz cflag+1
   417  0173 c220               	+A16
   418  0175 a20000             	ldx #0
   419                          .sv:
   420  0178 bf000018           	lda VID,x
   421  017c 9f00b417           	sta E_SCR,x
   422  0180 e8                 	inx
   423  0181 e8                 	inx
   424  0182 e04015             	cpx #SCRBYTES
   425  0185 90f1               	bcc .sv
   426  0187 a580               	lda color			; the text in the console's color (white on black if it
   427  0189 290f00             	and #$000f			; has the same color for both)
   428  018c 8550               	sta t0
   429  018e a580               	lda color
   430  0190 4a                 	lsr
   431  0191 4a                 	lsr
   432  0192 4a                 	lsr
   433  0193 4a                 	lsr
   434  0194 c550               	cmp t0
   435  0196 d005               	bne .c0
   436  0198 a90f00             	lda #$0f
   437  019b 8005               	bra .c
   438                          .c0:
   439  019d a580               	lda color
   440  019f 29ff00             	and #$00ff
   441                          .c:
   442  01a2 857a               	sta norm
   443  01a4 0a                 	asl				; the nibbles swapped
   444  01a5 0a                 	asl
   445  01a6 0a                 	asl
   446  01a7 0a                 	asl
   447  01a8 8550               	sta t0
   448  01aa a57a               	lda norm
   449  01ac 4a                 	lsr
   450  01ad 4a                 	lsr
   451  01ae 4a                 	lsr
   452  01af 4a                 	lsr
   453  01b0 0550               	ora t0
   454  01b2 29ff00             	and #$00ff
   455  01b5 857c               	sta inv
   456  01b7 e220               	+A8
   457  01b9 a909               	lda #9
   458  01bb 8f20fc1b           	sta IO_VIDMODE
   459  01bf a980               	lda #$80
   460  01c1 8f16fc1b           	sta IO_CON_CURSOR
   461  01c5 c220               	+A16
   462                          	; the mouse: polled, with interrupts masked (the caller's P comes back at the end) and
   463                          	; IO_MOUSEQ_INT $80 (so fconsole hides X's pointer over the window: the cursor is a
   464                          	; purple cell)
   465  01c7 78                 	sei
   466  01c8 a9ffff             	lda #$ffff
   467  01cb 85a8               	sta mx
   468  01cd 64b8               	stz mon
   469  01cf 64ba               	stz drag
   470  01d1 e220               	+A8
   471  01d3 af07fc1b           	lda IO_MOUSEQ_INT
   472  01d7 85bc               	sta mint
   473  01d9 a980               	lda #$80
   474  01db 8f07fc1b           	sta IO_MOUSEQ_INT
   475  01df 8f0ffc1b           	sta IO_MOUSEQ_CLEAR
   476  01e3 c220               	+A16
   477  01e5 a5bc               	lda mint
   478  01e7 29ff00             	and #$00ff
   479  01ea 85bc               	sta mint
   480  01ec 64c6               	stz emod
   481  01ee 64c8               	stz part
   482  01f0 a9ffff             	lda #$ffff
   483  01f3 85cc               	sta rtop
   484  01f5 85ce               	sta rtop+2
   485  01f7 afd0cb17           	lda+3 E_FMODE			; a file to edit: loaded (its name at +9)
   486  01fb 29ff00             	and #$00ff
   487  01fe f02f               	beq .main
   488  0200 a00900             	ldy #9
   489  0203 b72c               	lda [tbl],y
   490  0205 854c               	sta ptr2
   491  0207 a00b00             	ldy #11
   492  020a b72c               	lda [tbl],y
   493  020c 29ff00             	and #$00ff
   494  020f 854e               	sta ptr2+2
   495  0211 a74c               	lda [ptr2]
   496  0213 29ff00             	and #$00ff
   497  0216 1a                 	inc
   498  0217 8550               	sta t0
   499  0219 a00000             	ldy #0
   500                          .cn:
   501  021c b74c               	lda [ptr2],y
   502  021e bb                 	tyx
   503  021f e220               	+A8
   504  0221 9f90ca17           	sta E_INP,x
   505  0225 c220               	+A16
   506  0227 c8                 	iny
   507  0228 c450               	cpy t0
   508  022a 90f0               	bcc .cn
   509  022c 20ba11             	jsr loadfile
   510                          
   511                          ; the main loop: show the text (unless more keys are waiting), then do a key. After a
   512                          ; drag only the rows whose colors changed are drawn again (prender)
   513                          .main:
   514  022f 20d119             	jsr visible
   515  0232 e220               	+A8
   516  0234 af00fc1b           	lda IO_KEYQ_SIZE
   517  0238 c220               	+A16
   518  023a 29ff00             	and #$00ff
   519  023d d00e               	bne .sk
   520  023f a5c8               	lda part
   521  0241 f005               	beq .fr
   522  0243 203e1b             	jsr prender
   523  0246 800c               	bra .k
   524                          .fr:
   525  0248 20ce1a             	jsr render
   526  024b 8007               	bra .k
   527                          .sk:
   528  024d a9ffff             	lda #$ffff			; (not drawn: the next time all of it)
   529  0250 85cc               	sta rtop
   530  0252 85ce               	sta rtop+2
   531                          .k:
   532  0254 64c8               	stz part
   533  0256 206903             	jsr getev
   534  0259 64306432           	+CLR32 msg
   535  025d 6476               	stz vert
   536  025f 20b205             	jsr command
   537  0262 a576               	lda vert
   538  0264 d0c9               	bne .main
   539  0266 a5088550a50a8552   	+LD32 cur, t0			; anything but up and down: the column to keep
   540  026e 206016             	jsr linestart
   541  0271 38a508e5508518a5...	+SUB32 cur, t0, goal
   542  027e 80af               	bra .main
   543                          
   544                          ; ^O X: the end. Editing a file, with changes that haven't been saved: asks first
   545                          	!zone k_exit
   546                          k_exit:
   547  0280 afd0cb17           	lda+3 E_FMODE
   548  0284 29ff00             	and #$00ff
   549  0287 f03a               	beq exit
   550  0289 a5c6               	lda emod
   551  028b f036               	beq exit
   552  028d a9c71f             	lda #s_xchg
   553  0290 200e12             	jsr ask
   554  0293 c94e00             	cmp #'N'
   555  0296 f02b               	beq exit
   556  0298 c95900             	cmp #'Y'
   557  029b d025               	bne .r				; (anything else: go on editing)
   558  029d a20000             	ldx #0
   559  02a0 bf00ca17           -	lda E_FNAME,x
   560  02a4 9f90ca17           	sta E_INP,x
   561  02a8 e8                 	inx
   562  02a9 e8                 	inx
   563  02aa e04200             	cpx #66
   564  02ad 90f1               	bcc -
   565  02af 64506452           	+CLR32 t0
   566  02b3 a5048554a5068556   	+LD32 len, t1
   567  02bb 20b812             	jsr savefile
   568  02be a5c6               	lda emod
   569  02c0 f001               	beq exit			; (saved)
   570                          .r:
   571  02c2 60                 	rts
   572                          
   573                          ; the end. The screen as it was, the length in the table
   574                          exit:
   575  02c3 a56c               	lda ssave
   576  02c5 1b                 	tcs
   577  02c6 a20000             	ldx #0
   578                          .l:
   579  02c9 bf00b417           	lda E_SCR,x
   580  02cd 9f000018           	sta VID,x
   581  02d1 e8                 	inx
   582  02d2 e8                 	inx
   583  02d3 e04015             	cpx #SCRBYTES
   584  02d6 90f1               	bcc .l
   585  02d8 e220               	+A8
   586  02da a57e               	lda mode
   587  02dc 8f20fc1b           	sta IO_VIDMODE
   588  02e0 a580               	lda color
   589  02e2 8f11fc1b           	sta IO_CON_COLOR
   590  02e6 a582               	lda cursh
   591  02e8 8f14fc1b           	sta IO_CON_CURSORH
   592  02ec a584               	lda cursv
   593  02ee 8f15fc1b           	sta IO_CON_CURSORV
   594  02f2 a586               	lda cflag
   595  02f4 8f16fc1b           	sta IO_CON_CURSOR
   596  02f8 c220               	+A16
   597  02fa a5048550a5068552   	+LD32 len, t0			; the text joined up again, and a zero after it
   598  0302 204f17             	jsr gapto
   599  0305 18a54465048548a5...	+PTRAT len, ptr
   600  0312 e220               	+A8
   601  0314 a900               	lda #0
   602  0316 8748               	sta [ptr]
   603  0318 c220               	+A16
   604  031a a00600             	ldy #6
   605  031d a504               	lda len
   606  031f 972c               	sta [tbl],y
   607  0321 e220               	+A8
   608  0323 a00800             	ldy #8
   609  0326 a506               	lda len+2
   610  0328 972c               	sta [tbl],y
   611  032a 8f0ffc1b           	sta IO_MOUSEQ_CLEAR		; the mouse as it was
   612  032e a5bc               	lda mint
   613  0330 8f07fc1b           	sta IO_MOUSEQ_INT
   614  0334 c220               	+A16
   615                          edret:
   616  0336 a56e               	lda ecall
   617  0338 4a                 	lsr				; C: back to emulation mode?
   618  0339 2b                 	pld
   619  033a ab                 	plb
   620  033b 7a                 	ply
   621  033c fa                 	plx
   622  033d 68                 	pla
   623  033e fb                 	xce
   624  033f 28                 	plp
   625  0340 6b                 	rtl
   626                          
   627                          ; wait for a key -> key (and A). Meanwhile the mouse cursor follows the mouse (its other
   628                          ; events are dropped)
   629                          	!zone getkey
   630                          getkey:
   631  0341 e220               	+A8
   632  0343 af00fc1b           	lda IO_KEYQ_SIZE
   633  0347 d010               	bne .k
   634  0349 af0dfc1b           	lda IO_MOUSE_STROBE
   635  034d c220               	+A16
   636  034f 29ff00             	and #$00ff
   637  0352 f0ed               	beq getkey
   638  0354 207704             	jsr mtake
   639  0357 80e8               	bra getkey
   640                          .k:
   641                          	!as
   642  0359 af01fc1b           	lda IO_KEYQ_WAITING
   643  035d 8f02fc1b           	sta IO_KEYQ_DEQUEUE
   644  0361 c220               	+A16
   645  0363 29ff00             	and #$00ff
   646  0366 858a               	sta key
   647  0368 60                 	rts
   648                          
   649                          ; (the main loop) wait for a key or the mouse -> key (and A): the key, or 0 when the mouse
   650                          ; has moved the cursor or the block. The wheel (buttons 4 and 5) is the up and down
   651                          ; arrows. A left click anywhere drops the block; in the text it puts the cursor there, and
   652                          ; a drag from there marks the block from where it started to where the mouse is
   653                          	!zone getev
   654                          getev:
   655  0369 e220               	+A8
   656  036b af00fc1b           	lda IO_KEYQ_SIZE
   657  036f c220               	+A16
   658  0371 29ff00             	and #$00ff
   659  0374 f003               	beq .m
   660  0376 4c4103             	jmp getkey
   661                          .m:
   662  0379 e220               	+A8
   663  037b af0dfc1b           	lda IO_MOUSE_STROBE
   664  037f c220               	+A16
   665  0381 29ff00             	and #$00ff
   666  0384 f0e3               	beq getev
   667  0386 207704             	jsr mtake
   668  0389 a5c4               	lda ek
   669  038b c90100             	cmp #1
   670  038e d003               	bne +
   671  0390 4c3304             	jmp .press
   672  0393 c90300             +	cmp #3
   673  0396 d0d1               	bne getev
   674  0398 a5ba               	lda drag			; a move: with the left button held?
   675  039a f0cd               	beq getev
   676  039c a50885d4a50a85d6   	+LD32 cur, plo			; (where the cursor was)
   677                          .dm:
   678  03a4 203305             	jsr mpos
   679  03a7 a5508508a552850a   	+LD32 t0, cur
   680  03af e220               	+A8
   681  03b1 af0dfc1b           	lda IO_MOUSE_STROBE		; more moves waiting: only the last counts (a slow
   682  03b5 c220               	+A16				; CPU doesn't fall behind the mouse)
   683  03b7 29ff00             	and #$00ff
   684  03ba c90300             	cmp #3
   685  03bd d005               	bne .dd
   686  03bf 207704             	jsr mtake
   687  03c2 80e0               	bra .dm
   688                          .dd:
   689  03c4 a552c5d6d004a550...	+CMP32 t0, plo			; the colors change between the old and the new
   690  03ce b012               	bcs .dh				; cursor: those rows are drawn again
   691  03d0 a5d485d8a5d685da   	+LD32 plo, phi
   692  03d8 a55085d4a55285d6   	+LD32 t0, plo
   693  03e0 8008               	bra .dp
   694                          .dh:
   695  03e2 a55085d8a55285da   	+LD32 t0, phi
   696                          .dp:
   697  03ea a90100             	lda #1
   698  03ed 85c8               	sta part
   699  03ef a552c5b2d004a550...	+CMP32 t0, manc
   700  03f9 b012               	bcs .o
   701  03fb a550851ca552851e   	+LD32 t0, bks
   702  0403 a5b08520a5b28522   	+LD32 manc, bke
   703  040b 8010               	bra .b
   704                          .o:
   705  040d a5b0851ca5b2851e   	+LD32 manc, bks
   706  0415 a5508520a5528522   	+LD32 t0, bke
   707                          .b:
   708  041d 6470               	stz blk
   709  041f a51ec522d004a51c...	+CMP32 bks, bke
   710  0429 f002               	beq .z
   711  042b e670               	inc blk
   712                          .z:
   713  042d a90000             	lda #0
   714  0430 858a               	sta key
   715  0432 60                 	rts
   716                          .press:
   717  0433 a90900             	lda #9
   718  0436 a6c2               	ldx eb
   719  0438 e00400             	cpx #4				; the wheel
   720  043b f037               	beq .k
   721  043d a90a00             	lda #10
   722  0440 e00500             	cpx #5
   723  0443 f02f               	beq .k
   724  0445 e00100             	cpx #1
   725  0448 f003               	beq .cl
   726  044a 4c6903             	jmp getev
   727                          .cl:
   728  044d 6470               	stz blk				; a click: no block
   729  044f a90000             	lda #0
   730  0452 a6c0               	ldx ey
   731  0454 e02100             	cpx #ROWS
   732  0457 b01b               	bcs .k				; (on the status bar)
   733  0459 203305             	jsr mpos
   734  045c a5508508a552850a   	+LD32 t0, cur
   735  0464 a55085b0a55285b2   	+LD32 t0, manc
   736  046c a90100             	lda #1
   737  046f 85ba               	sta drag
   738  0471 a90000             	lda #0
   739                          .k:
   740  0474 858a               	sta key
   741  0476 60                 	rts
   742                          
   743                          ; take the mouse's event off the queue -> ex = its column, ey its row (both kept on the
   744                          ; screen), eb the button, ek the event (1 press, 2 release, 3 move). The mouse cursor
   745                          ; moves; a release of the left button ends a drag
   746                          	!zone mtake
   747                          mtake:
   748  0477 e220               	+A8
   749  0479 af08fc1b           	lda IO_MOUSE_EVENT_X		; (mode 9: under 256)
   750  047d 85be               	sta ex
   751  047f af0afc1b           	lda IO_MOUSE_EVENT_Y
   752  0483 85c0               	sta ey
   753  0485 af0cfc1b           	lda IO_MOUSE_BUTTON
   754  0489 85c2               	sta eb
   755  048b af0dfc1b           	lda IO_MOUSE_STROBE
   756  048f 85c4               	sta ek
   757  0491 8f0dfc1b           	sta IO_MOUSE_STROBE		; the next one
   758  0495 64bf               	stz ex+1
   759  0497 64c1               	stz ey+1
   760  0499 64c3               	stz eb+1
   761  049b 64c5               	stz ek+1
   762  049d c220               	+A16
   763  049f a5c4               	lda ek
   764  04a1 c90200             	cmp #2
   765  04a4 d009               	bne .p
   766  04a6 a5c2               	lda eb
   767  04a8 c90100             	cmp #1
   768  04ab d002               	bne .p
   769  04ad 64ba               	stz drag
   770                          .p:
   771  04af a5be               	lda ex
   772  04b1 c95000             	cmp #COLS
   773  04b4 9005               	bcc .x
   774  04b6 a94f00             	lda #COLS-1
   775  04b9 85be               	sta ex
   776                          .x:
   777  04bb a5c0               	lda ey
   778  04bd c92200             	cmp #ROWS+1
   779  04c0 9005               	bcc .y
   780  04c2 a92100             	lda #ROWS
   781  04c5 85c0               	sta ey
   782                          .y:
   783  04c7 a5be               	lda ex
   784  04c9 c5a8               	cmp mx
   785  04cb d006               	bne .mv
   786  04cd a5c0               	lda ey
   787  04cf c5aa               	cmp my
   788  04d1 f00e               	beq .r
   789                          .mv:
   790  04d3 20e204             	jsr mhide
   791  04d6 a5be               	lda ex
   792  04d8 85a8               	sta mx
   793  04da a5c0               	lda ey
   794  04dc 85aa               	sta my
   795  04de 20f704             	jsr mshow
   796                          .r:
   797  04e1 60                 	rts
   798                          
   799                          ; the mouse cursor off: its cell's color back (unless it has been drawn over)
   800                          	!zone mhide
   801                          mhide:
   802  04e2 a5b8               	lda mon
   803  04e4 f010               	beq .r
   804  04e6 64b8               	stz mon
   805  04e8 e220               	+A8
   806  04ea a7ac               	lda [maddr]
   807  04ec c5b6               	cmp mhc
   808  04ee d004               	bne .x
   809  04f0 a5b4               	lda mcol
   810  04f2 87ac               	sta [maddr]
   811                          .x:
   812  04f4 c220               	+A16
   813                          .r:
   814  04f6 60                 	rts
   815                          
   816                          ; the mouse cursor on (once the mouse has been seen): its cell's background purple (the
   817                          ; text on it white if it was purple)
   818                          	!zone mshow
   819                          mshow:
   820  04f7 a5a8               	lda mx
   821  04f9 3037               	bmi .r
   822  04fb a5aa               	lda my				; VID + my * 160 + mx * 2 + 1
   823  04fd 0a                 	asl
   824  04fe 0a                 	asl
   825  04ff 0a                 	asl
   826  0500 0a                 	asl
   827  0501 0a                 	asl
   828  0502 85ac               	sta maddr
   829  0504 0a                 	asl
   830  0505 0a                 	asl
   831  0506 18                 	clc
   832  0507 65ac               	adc maddr
   833  0509 65a8               	adc mx
   834  050b 65a8               	adc mx
   835  050d 690100             	adc #(VID & $ffff) + 1
   836  0510 85ac               	sta maddr
   837  0512 a91800             	lda #VID >> 16
   838  0515 85ae               	sta maddr+2
   839  0517 e220               	+A8
   840  0519 a7ac               	lda [maddr]
   841  051b 85b4               	sta mcol
   842  051d 290f               	and #$0f
   843  051f c903               	cmp #MPURPLE
   844  0521 d002               	bne .f
   845  0523 a90f               	lda #$0f
   846                          .f:
   847  0525 0930               	ora #MPURPLE << 4
   848  0527 87ac               	sta [maddr]
   849  0529 85b6               	sta mhc
   850  052b c220               	+A16
   851  052d a90100             	lda #1
   852  0530 85b8               	sta mon
   853                          .r:
   854  0532 60                 	rts
   855                          
   856                          ; the text's position at screen row ey, column ex: on the end of the line if it's shorter,
   857                          ; on the last line if the text ends above (a row below the text's rows is the last) -> t0
   858                          	!zone mpos
   859                          mpos:
   860  0533 a5c0               	lda ey
   861  0535 c92100             	cmp #ROWS
   862  0538 9003               	bcc .a
   863  053a a92000             	lda #ROWS-1
   864                          .a:
   865  053d 8554               	sta t1
   866  053f a50c8550a50e8552   	+LD32 top, t0
   867                          .l:
   868  0547 a5508558a552855a   	+LD32 t0, t2			; the line's start
   869  054f 20c116             	jsr lineend
   870  0552 a554               	lda t1
   871  0554 f016               	beq .c
   872  0556 a552c506d004a550...	+CMP32 t0, len
   873  0560 b00a               	bcs .c				; the last line
   874  0562 e650d002e652       	+INC32 t0
   875  0568 c654               	dec t1
   876  056a 80db               	bra .l
   877                          .c:
   878  056c a5be               	lda ex
   879  056e 18                 	clc
   880  056f 6514               	adc lcol
   881  0571 855c               	sta t3
   882  0573 a516               	lda lcol+2
   883  0575 690000             	adc #0
   884  0578 855e               	sta t3+2
   885  057a 18a55c6558855ca5...	+ADD32 t3, t2, t3
   886  0587 a55ec552d004a55c...	+CMP32 t3, t0
   887  0591 b008               	bcs .e
   888  0593 a55c8550a55e8552   	+LD32 t3, t0
   889                          .e:
   890  059b 60                 	rts
   891                          
   892                          ; ---------------------------------------------------------------- the keys
   893                          
   894                          ; is key in the table at X (in this bank)? carry set if so (X at its entry)
   895                          find:
   896  059c bd0000             -	lda+2 $0000,x
   897  059f c9ffff             	cmp #$ffff
   898  05a2 f00a               	beq +
   899  05a4 c58a               	cmp key
   900  05a6 f008               	beq ++
   901  05a8 e8                 	inx
   902  05a9 e8                 	inx
   903  05aa e8                 	inx
   904  05ab e8                 	inx
   905  05ac 80ee               	bra -
   906  05ae 18                 +	clc
   907  05af 60                 	rts
   908  05b0 38                 ++	sec
   909  05b1 60                 	rts
   910                          
   911                          ; do the key
   912                          	!zone command
   913                          command:
   914  05b2 a2c805             	ldx #keytab
   915  05b5 209c05             	jsr find
   916  05b8 9003               	bcc .ch
   917  05ba 7c0200             	jmp ($0002,x)
   918                          .ch:
   919  05bd a58a               	lda key				; other control keys do nothing
   920  05bf c92000             	cmp #$20
   921  05c2 9003               	bcc .r
   922  05c4 4c510a             	jmp typechar
   923                          .r:
   924  05c7 60                 	rts
   925                          
   926                          keytab:
   927  05c8 0900c206           	!word $09, k_up			; up arrow (^I)
   928  05cc 0500c206           	!word $05, k_up			; ^E
   929  05d0 0a002a07           	!word $0a, k_down		; down arrow (^J)
   930  05d4 18002a07           	!word $18, k_down		; ^X
   931  05d8 08008e07           	!word $08, k_left		; left arrow (^H)
   932  05dc 13008e07           	!word $13, k_left		; ^S
   933  05e0 0b009d07           	!word $0b, k_right		; right arrow (^K)
   934  05e4 04009d07           	!word $04, k_right		; ^D
   935  05e8 01006108           	!word $01, k_wleft		; ^A
   936  05ec 0600b007           	!word $06, k_wright		; ^F
   937  05f0 12002b09           	!word $12, k_pgup		; ^R
   938  05f4 03006109           	!word $03, k_pgdn		; ^C
   939  05f8 1700a909           	!word $17, k_scrup		; ^W
   940  05fc 1a00e309           	!word $1a, k_scrdn		; ^Z
   941  0600 07000c0b           	!word $07, k_delc		; ^G
   942  0604 7f002b0b           	!word $7f, k_bs			; Delete
   943  0608 14004c0b           	!word $14, k_delw		; ^T
   944  060c 1900270c           	!word $19, k_dell		; ^Y
   945  0610 1600920c           	!word $16, k_ins		; ^V
   946  0614 0e00df0a           	!word $0e, k_split		; ^N
   947  0618 0d00d80a           	!word $0d, k_enter		; Return
   948  061c 0c00cb0c           	!word $0c, k_again		; ^L
   949  0620 11007606           	!word $11, k_quick		; ^Q
   950  0624 0f008006           	!word $0f, k_block		; ^O
   951  0628 ffff               	!word $ffff
   952                          qtab:
   953  062a 53001b0a           	!word 'S', k_home
   954  062e 44002f0a           	!word 'D', k_end
   955  0632 5200430a           	!word 'R', k_top
   956  0636 4300480a           	!word 'C', k_bot
   957  063a 59006f0c           	!word 'Y', k_dele
   958  063e 4600a20c           	!word 'F', k_find
   959  0642 ffff               	!word $ffff
   960                          otab:
   961  0644 4200980d           	!word 'B', k_bb
   962  0648 4b00a60d           	!word 'K', k_bk
   963  064c 4800b40d           	!word 'H', k_bh
   964  0650 4300f30d           	!word 'C', k_bc
   965  0654 5600a40e           	!word 'V', k_bv
   966  0658 5900750f           	!word 'Y', k_by
   967  065c 52002510           	!word 'R', k_read
   968  0660 4c009511           	!word 'L', k_load
   969  0664 53004712           	!word 'S', k_save
   970  0668 57007412           	!word 'W', k_write
   971  066c 44009a0c           	!word 'D', k_crs
   972  0670 58008002           	!word 'X', k_exit
   973  0674 ffff               	!word $ffff
   974                          
   975                          ; ^Q, ^O: the menu in the status bar, then the letter (or its control key)
   976                          	!zone prefix
   977                          k_quick:
   978  0676 a95100             	lda #'Q'
   979  0679 8578               	sta pfx
   980  067b a22a06             	ldx #qtab
   981  067e 8008               	bra prefix
   982                          k_block:
   983  0680 a94f00             	lda #'O'
   984  0683 8578               	sta pfx
   985  0685 a24406             	ldx #otab
   986                          prefix:
   987  0688 da                 	phx
   988  0689 e220               	+A8
   989  068b af00fc1b           	lda IO_KEYQ_SIZE
   990  068f c220               	+A16
   991  0691 29ff00             	and #$00ff
   992  0694 d003               	bne .k
   993  0696 20ce1a             	jsr render
   994                          .k:
   995  0699 204103             	jsr getkey
   996  069c 6478               	stz pfx
   997  069e a58a               	lda key
   998  06a0 c92000             	cmp #$20
   999  06a3 b003               	bcs .u
  1000  06a5 694000             	adc #$40			; (carry clear)
  1001                          .u:
  1002  06a8 c96100             	cmp #'a'
  1003  06ab 9009               	bcc .l
  1004  06ad c97b00             	cmp #'z'+1
  1005  06b0 b004               	bcs .l
  1006  06b2 38                 	sec
  1007  06b3 e92000             	sbc #$20
  1008                          .l:
  1009  06b6 858a               	sta key
  1010  06b8 fa                 	plx
  1011  06b9 209c05             	jsr find
  1012  06bc 9003               	bcc .r
  1013  06be 7c0200             	jmp ($0002,x)
  1014                          .r:
  1015  06c1 60                 	rts
  1016                          
  1017                          ; ---------------------------------------------------------------- moving
  1018                          
  1019                          	!zone k_up
  1020                          k_up:
  1021  06c2 a90100             	lda #1
  1022  06c5 8576               	sta vert
  1023  06c7 a5088550a50a8552   	+LD32 cur, t0
  1024  06cf 206016             	jsr linestart
  1025  06d2 a5500552           	+ZERO32 t0
  1026  06d6 f051               	beq .r				; the first line
  1027  06d8 a5508558a552855a   	+LD32 t0, t2
  1028  06e0 a550d002c652c650   	+DEC32 t0
  1029  06e8 206016             	jsr linestart			; the line above
  1030  06eb 38a558e5508554a5...	+SUB32 t2, t0, t1
  1031  06f8 a554d002c656c654   	+DEC32 t1			; its length
  1032  0700 a518855ca51a855e   	+LD32 goal, t3
  1033  0708 a556c55ed004a554...	+CMP32 t1, t3
  1034  0712 b008               	bcs .s
  1035  0714 a554855ca556855e   	+LD32 t1, t3
  1036                          .s:
  1037  071c 18a550655c8508a5...	+ADD32 t0, t3, cur
  1038                          .r:
  1039  0729 60                 	rts
  1040                          
  1041                          	!zone k_down
  1042                          k_down:
  1043  072a a90100             	lda #1
  1044  072d 8576               	sta vert
  1045  072f a5088550a50a8552   	+LD32 cur, t0
  1046  0737 20c116             	jsr lineend
  1047  073a a552c506d004a550...	+CMP32 t0, len
  1048  0744 b047               	bcs .r				; the last line
  1049  0746 e650d002e652       	+INC32 t0
  1050  074c a5508558a552855a   	+LD32 t0, t2			; the next line
  1051  0754 20c116             	jsr lineend
  1052  0757 38a550e5588550a5...	+SUB32 t0, t2, t0		; its length
  1053  0764 a518855ca51a855e   	+LD32 goal, t3
  1054  076c a552c55ed004a550...	+CMP32 t0, t3
  1055  0776 b008               	bcs .s
  1056  0778 a550855ca552855e   	+LD32 t0, t3
  1057                          .s:
  1058  0780 18a558655c8508a5...	+ADD32 t2, t3, cur
  1059                          .r:
  1060  078d 60                 	rts
  1061                          
  1062                          	!zone k_left
  1063                          k_left:
  1064  078e a508050a           	+ZERO32 cur
  1065  0792 f008               	beq .r
  1066  0794 a508d002c60ac608   	+DEC32 cur
  1067                          .r:
  1068  079c 60                 	rts
  1069                          
  1070                          	!zone k_right
  1071                          k_right:
  1072  079d a50ac506d004a508...	+CMP32 cur, len
  1073  07a7 b006               	bcs .r
  1074  07a9 e608d002e60a       	+INC32 cur
  1075                          .r:
  1076  07af 60                 	rts
  1077                          
  1078                          ; ^F: the start of the next word (words end at spaces and returns)
  1079                          	!zone k_wright
  1080                          k_wright:
  1081  07b0 a5088554a50a8556   	+LD32 cur, t1
  1082  07b8 18a54465548548a5...	+PHYS t1, ptr
  1083                          .a:
  1084  07de a556c506d004a554...	+CMP32 t1, len
  1085  07e8 b06e               	bcs .s
  1086  07ea a748               	lda [ptr]
  1087  07ec 29ff00             	and #$00ff
  1088  07ef c92000             	cmp #' '
  1089  07f2 f027               	beq .b
  1090  07f4 c90d00             	cmp #13
  1091  07f7 f022               	beq .b
  1092  07f9 e648d002e64aa54a...	+NEXT ptr
  1093  0813 e654d002e656       	+INC32 t1
  1094  0819 80c3               	bra .a
  1095                          .b:
  1096  081b a556c506d004a554...	+CMP32 t1, len
  1097  0825 b031               	bcs .s
  1098  0827 a748               	lda [ptr]
  1099  0829 29ff00             	and #$00ff
  1100  082c c92000             	cmp #' '
  1101  082f f005               	beq .n
  1102  0831 c90d00             	cmp #13
  1103  0834 d022               	bne .s
  1104                          .n:
  1105  0836 e648d002e64aa54a...	+NEXT ptr
  1106  0850 e654d002e656       	+INC32 t1
  1107  0856 80c3               	bra .b
  1108                          .s:
  1109  0858 a5548508a556850a   	+LD32 t1, cur
  1110  0860 60                 	rts
  1111                          
  1112                          ; ^A: the start of this word, or of the one before
  1113                          	!zone k_wleft
  1114                          k_wleft:
  1115  0861 a5088554a50a8556   	+LD32 cur, t1
  1116  0869 18a54465548548a5...	+PHYS t1, ptr
  1117                          .a:
  1118  088f a5540556           	+ZERO32 t1
  1119  0893 d003               	bne +
  1120  0895 4c2209             	jmp .s
  1121                          +
  1122  0898 a54ac5a6d004a548...	+PREV ptr
  1123  08b4 a748               	lda [ptr]
  1124  08b6 29ff00             	and #$00ff
  1125  08b9 c92000             	cmp #' '
  1126  08bc f005               	beq .n
  1127  08be c90d00             	cmp #13
  1128  08c1 d00a               	bne .b0
  1129                          .n:
  1130  08c3 a554d002c656c654   	+DEC32 t1
  1131  08cb 80c2               	bra .a
  1132                          .b0:
  1133  08cd e648d002e64aa54a...	+NEXT ptr
  1134                          .b:
  1135  08e7 a5540556           	+ZERO32 t1
  1136  08eb f035               	beq .s
  1137  08ed a54ac5a6d004a548...	+PREV ptr
  1138  0909 a748               	lda [ptr]
  1139  090b 29ff00             	and #$00ff
  1140  090e c92000             	cmp #' '
  1141  0911 f00f               	beq .s
  1142  0913 c90d00             	cmp #13
  1143  0916 f00a               	beq .s
  1144  0918 a554d002c656c654   	+DEC32 t1
  1145  0920 80c5               	bra .b
  1146                          .s:
  1147  0922 a5548508a556850a   	+LD32 t1, cur
  1148  092a 60                 	rts
  1149                          
  1150                          ; ^R: a screen up (the text and the cursor move together)
  1151                          	!zone k_pgup
  1152                          k_pgup:
  1153  092b a92000             	lda #ROWS-1
  1154  092e 8568               	sta t6
  1155                          .l:
  1156  0930 a50c050e           	+ZERO32 top
  1157  0934 f023               	beq .c
  1158  0936 a50c8550a50e8552   	+LD32 top, t0
  1159  093e a550d002c652c650   	+DEC32 t0
  1160  0946 206016             	jsr linestart
  1161  0949 a550850ca552850e   	+LD32 t0, top
  1162  0951 a510d002c612c610   	+DEC32 topln
  1163                          .c:
  1164  0959 20c206             	jsr k_up
  1165  095c c668               	dec t6
  1166  095e d0d0               	bne .l
  1167  0960 60                 	rts
  1168                          
  1169                          ; ^C: a screen down
  1170                          	!zone k_pgdn
  1171                          k_pgdn:
  1172  0961 a90100             	lda #1
  1173  0964 8576               	sta vert
  1174  0966 a92000             	lda #ROWS-1
  1175  0969 8568               	sta t6
  1176                          .l:
  1177  096b a5088550a50a8552   	+LD32 cur, t0
  1178  0973 20c116             	jsr lineend
  1179  0976 a552c506d004a550...	+CMP32 t0, len
  1180  0980 b026               	bcs .r				; on the last line
  1181  0982 202a07             	jsr k_down
  1182  0985 a50c8550a50e8552   	+LD32 top, t0
  1183  098d 20c116             	jsr lineend
  1184  0990 e650d002e652       	+INC32 t0
  1185  0996 a550850ca552850e   	+LD32 t0, top
  1186  099e e610d002e612       	+INC32 topln
  1187  09a4 c668               	dec t6
  1188  09a6 d0c3               	bne .l
  1189                          .r:
  1190  09a8 60                 	rts
  1191                          
  1192                          ; ^W: the text down a line (the cursor stays on the screen)
  1193                          	!zone k_scrup
  1194                          k_scrup:
  1195  09a9 a90100             	lda #1
  1196  09ac 8576               	sta vert
  1197  09ae a50c050e           	+ZERO32 top
  1198  09b2 f02e               	beq .r
  1199  09b4 a50c8550a50e8552   	+LD32 top, t0
  1200  09bc a550d002c652c650   	+DEC32 t0
  1201  09c4 206016             	jsr linestart
  1202  09c7 a550850ca552850e   	+LD32 t0, top
  1203  09cf a510d002c612c610   	+DEC32 topln
  1204  09d7 a524               	lda row
  1205  09d9 1a                 	inc
  1206  09da c92100             	cmp #ROWS
  1207  09dd 9003               	bcc .r
  1208  09df 4cc206             	jmp k_up			; it was on the bottom row
  1209                          .r:
  1210  09e2 60                 	rts
  1211                          
  1212                          ; ^Z: the text up a line
  1213                          	!zone k_scrdn
  1214                          k_scrdn:
  1215  09e3 a90100             	lda #1
  1216  09e6 8576               	sta vert
  1217  09e8 a50c8550a50e8552   	+LD32 top, t0
  1218  09f0 20c116             	jsr lineend
  1219  09f3 a552c506d004a550...	+CMP32 t0, len
  1220  09fd b01b               	bcs .r				; the top line is the last
  1221  09ff e650d002e652       	+INC32 t0
  1222  0a05 a550850ca552850e   	+LD32 t0, top
  1223  0a0d e610d002e612       	+INC32 topln
  1224  0a13 a524               	lda row
  1225  0a15 d003               	bne .r
  1226  0a17 4c2a07             	jmp k_down			; it was on the top row
  1227                          .r:
  1228  0a1a 60                 	rts
  1229                          
  1230                          ; ^Q S, ^Q D, ^Q R, ^Q C: the start or end of the line, of the text
  1231                          k_home:
  1232  0a1b a5088550a50a8552   	+LD32 cur, t0
  1233  0a23 206016             	jsr linestart
  1234  0a26 a5508508a552850a   	+LD32 t0, cur
  1235  0a2e 60                 	rts
  1236                          k_end:
  1237  0a2f a5088550a50a8552   	+LD32 cur, t0
  1238  0a37 20c116             	jsr lineend
  1239  0a3a a5508508a552850a   	+LD32 t0, cur
  1240  0a42 60                 	rts
  1241                          k_top:
  1242  0a43 6408640a           	+CLR32 cur
  1243  0a47 60                 	rts
  1244                          k_bot:
  1245  0a48 a5048508a506850a   	+LD32 len, cur
  1246  0a50 60                 	rts
  1247                          
  1248                          ; ---------------------------------------------------------------- typing and deleting
  1249                          
  1250                          ; a character: inserted, or (overwrite) in place of the one at the cursor (not a return)
  1251                          	!zone typechar
  1252                          typechar:
  1253  0a51 a574               	lda ins
  1254  0a53 d050               	bne tcins
  1255  0a55 a50ac506d004a508...	+CMP32 cur, len
  1256  0a5f b044               	bcs tcins
  1257  0a61 18a54465088548a5...	+PHYS cur, ptr
  1258  0a87 a748               	lda [ptr]
  1259  0a89 29ff00             	and #$00ff
  1260  0a8c c90d00             	cmp #13
  1261  0a8f f014               	beq tcins
  1262  0a91 a58a               	lda key
  1263  0a93 e220               	+A8
  1264  0a95 8748               	sta [ptr]
  1265  0a97 c220               	+A16
  1266  0a99 a90100             	lda #1
  1267  0a9c 85c6               	sta emod
  1268  0a9e e608d002e60a       	+INC32 cur
  1269  0aa4 60                 	rts
  1270                          tcins:
  1271  0aa5 a90100             	lda #1
  1272  0aa8 8554               	sta t1
  1273  0aaa 6456               	stz t1+2
  1274  0aac 202017             	jsr room
  1275  0aaf b026               	bcs .r
  1276  0ab1 a5088550a50a8552   	+LD32 cur, t0
  1277  0ab9 202818             	jsr gap
  1278  0abc 18a54465088548a5...	+PTRAT cur, ptr
  1279  0ac9 a58a               	lda key
  1280  0acb e220               	+A8
  1281  0acd 8748               	sta [ptr]
  1282  0acf c220               	+A16
  1283  0ad1 e608d002e60a       	+INC32 cur
  1284                          .r:
  1285  0ad7 60                 	rts
  1286                          
  1287                          ; Return: a new line
  1288                          k_enter:
  1289  0ad8 a90d00             	lda #13
  1290  0adb 858a               	sta key
  1291  0add 80c6               	bra tcins
  1292                          
  1293                          ; ^N: a new line after the cursor
  1294                          	!zone k_split
  1295                          k_split:
  1296  0adf a90100             	lda #1
  1297  0ae2 8554               	sta t1
  1298  0ae4 6456               	stz t1+2
  1299  0ae6 202017             	jsr room
  1300  0ae9 b020               	bcs .r
  1301  0aeb a5088550a50a8552   	+LD32 cur, t0
  1302  0af3 202818             	jsr gap
  1303  0af6 18a54465088548a5...	+PTRAT cur, ptr
  1304  0b03 e220               	+A8
  1305  0b05 a90d               	lda #13
  1306  0b07 8748               	sta [ptr]
  1307  0b09 c220               	+A16
  1308                          .r:
  1309  0b0b 60                 	rts
  1310                          
  1311                          ; ^G: the character at the cursor goes
  1312                          	!zone k_delc
  1313                          k_delc:
  1314  0b0c a50ac506d004a508...	+CMP32 cur, len
  1315  0b16 b012               	bcs .r
  1316  0b18 a5088550a50a8552   	+LD32 cur, t0
  1317  0b20 a90100             	lda #1
  1318  0b23 8554               	sta t1
  1319  0b25 6456               	stz t1+2
  1320  0b27 4c8f18             	jmp cut
  1321                          .r:
  1322  0b2a 60                 	rts
  1323                          
  1324                          ; Delete: the character before the cursor goes
  1325                          	!zone k_bs
  1326                          k_bs:
  1327  0b2b a508050a           	+ZERO32 cur
  1328  0b2f f01a               	beq .r
  1329  0b31 a508d002c60ac608   	+DEC32 cur
  1330  0b39 a5088550a50a8552   	+LD32 cur, t0
  1331  0b41 a90100             	lda #1
  1332  0b44 8554               	sta t1
  1333  0b46 6456               	stz t1+2
  1334  0b48 4c8f18             	jmp cut
  1335                          .r:
  1336  0b4b 60                 	rts
  1337                          
  1338                          ; ^T: the word at the cursor goes, and the spaces after it (at a return: the return)
  1339                          	!zone k_delw
  1340                          k_delw:
  1341  0b4c a5088550a50a8552   	+LD32 cur, t0
  1342  0b54 a5088554a50a8556   	+LD32 cur, t1
  1343  0b5c a556c506d004a554...	+CMP32 t1, len
  1344  0b66 9001               	bcc +
  1345  0b68 60                 	rts
  1346                          +
  1347  0b69 18a54465548548a5...	+PHYS t1, ptr
  1348  0b8f a748               	lda [ptr]
  1349  0b91 29ff00             	and #$00ff
  1350  0b94 c90d00             	cmp #13
  1351  0b97 d008               	bne .w
  1352  0b99 e654d002e656       	+INC32 t1
  1353  0b9f 8075               	bra .cut
  1354                          .w:
  1355  0ba1 a556c506d004a554...	+CMP32 t1, len
  1356  0bab b069               	bcs .cut
  1357  0bad a748               	lda [ptr]
  1358  0baf 29ff00             	and #$00ff
  1359  0bb2 c92000             	cmp #' '
  1360  0bb5 f027               	beq .sp
  1361  0bb7 c90d00             	cmp #13
  1362  0bba f05a               	beq .cut
  1363  0bbc e648d002e64aa54a...	+NEXT ptr
  1364  0bd6 e654d002e656       	+INC32 t1
  1365  0bdc 80c3               	bra .w
  1366                          .sp:
  1367  0bde a556c506d004a554...	+CMP32 t1, len
  1368  0be8 b02c               	bcs .cut
  1369  0bea a748               	lda [ptr]
  1370  0bec 29ff00             	and #$00ff
  1371  0bef c92000             	cmp #' '
  1372  0bf2 d022               	bne .cut
  1373  0bf4 e648d002e64aa54a...	+NEXT ptr
  1374  0c0e e654d002e656       	+INC32 t1
  1375  0c14 80c8               	bra .sp
  1376                          .cut:
  1377  0c16 38a554e5508554a5...	+SUB32 t1, t0, t1
  1378  0c23 4c8f18             	jmp cut
  1379                          .r:
  1380  0c26 60                 	rts
  1381                          
  1382                          ; ^Y: the line goes (with its return)
  1383                          	!zone k_dell
  1384                          k_dell:
  1385  0c27 a5088550a50a8552   	+LD32 cur, t0
  1386  0c2f 20c116             	jsr lineend
  1387  0c32 a552c506d004a550...	+CMP32 t0, len
  1388  0c3c b006               	bcs .l
  1389  0c3e e650d002e652       	+INC32 t0
  1390                          .l:
  1391  0c44 a550855ca552855e   	+LD32 t0, t3
  1392  0c4c a5088550a50a8552   	+LD32 cur, t0
  1393  0c54 206016             	jsr linestart
  1394  0c57 a5508508a552850a   	+LD32 t0, cur
  1395  0c5f 38a55ce5508554a5...	+SUB32 t3, t0, t1
  1396  0c6c 4c8f18             	jmp cut
  1397                          
  1398                          ; ^Q Y: the rest of the line goes
  1399                          k_dele:
  1400  0c6f a5088550a50a8552   	+LD32 cur, t0
  1401  0c77 20c116             	jsr lineend
  1402  0c7a 38a550e5088554a5...	+SUB32 t0, cur, t1
  1403  0c87 a5088550a50a8552   	+LD32 cur, t0
  1404  0c8f 4c8f18             	jmp cut
  1405                          
  1406                          ; ^V: insert or overwrite
  1407                          k_ins:
  1408  0c92 a574               	lda ins
  1409  0c94 490100             	eor #1
  1410  0c97 8574               	sta ins
  1411  0c99 60                 	rts
  1412                          
  1413                          ; ^O D: returns shown or not
  1414                          k_crs:
  1415  0c9a a572               	lda showcr
  1416  0c9c 490100             	eor #1
  1417  0c9f 8572               	sta showcr
  1418  0ca1 60                 	rts
  1419                          
  1420                          ; ---------------------------------------------------------------- finding
  1421                          
  1422                          ; ^Q F: find (from the cursor; upper and lower case are the same)
  1423                          	!zone k_find
  1424                          k_find:
  1425  0ca2 a95c1f             	lda #s_find
  1426  0ca5 8590               	sta prmt
  1427  0ca7 a948ca             	lda #E_FIND & $ffff
  1428  0caa 8594               	sta pin
  1429  0cac a91700             	lda #E_FIND >> 16
  1430  0caf 8596               	sta pin+2
  1431  0cb1 200921             	jsr prompt
  1432  0cb4 b014               	bcs .r
  1433  0cb6 af48ca17           	lda E_FIND
  1434  0cba 29ff00             	and #$00ff
  1435  0cbd f00b               	beq .r
  1436  0cbf a5088550a50a8552   	+LD32 cur, t0
  1437  0cc7 4ce60c             	jmp search
  1438                          .r:
  1439  0cca 60                 	rts
  1440                          
  1441                          ; ^L: find it again (from after the cursor)
  1442                          	!zone k_again
  1443                          k_again:
  1444  0ccb af48ca17           	lda E_FIND
  1445  0ccf 29ff00             	and #$00ff
  1446  0cd2 f011               	beq .r
  1447  0cd4 a5088550a50a8552   	+LD32 cur, t0
  1448  0cdc e650d002e652       	+INC32 t0
  1449  0ce2 4ce60c             	jmp search
  1450                          .r:
  1451  0ce5 60                 	rts
  1452                          
  1453                          ; look for E_FIND from t0 on: the cursor goes there, or "Not found"
  1454                          	!zone search
  1455                          search:
  1456  0ce6 af48ca17           	lda E_FIND
  1457  0cea 29ff00             	and #$00ff
  1458  0ced 8558               	sta t2				; its length
  1459  0cef 645a               	stz t2+2
  1460  0cf1 38a504e5588560a5...	+SUB32 len, t2, t4		; the last place it can start
  1461  0cfe 907f               	bcc .nf
  1462                          .l:
  1463  0d00 a552c562d004a550...	+CMP32 t0, t4
  1464  0d0a f002               	beq .t
  1465  0d0c b071               	bcs .nf
  1466                          .t:
  1467  0d0e 18a54465508548a5...	+PHYS t0, ptr
  1468  0d34 a20000             	ldx #0
  1469                          .c:
  1470  0d37 a748               	lda [ptr]
  1471  0d39 29ff00             	and #$00ff
  1472  0d3c 208a0d             	jsr fold
  1473  0d3f 8564               	sta t5
  1474  0d41 bf49ca17           	lda E_FIND+1,x
  1475  0d45 29ff00             	and #$00ff
  1476  0d48 208a0d             	jsr fold
  1477  0d4b c564               	cmp t5
  1478  0d4d d028               	bne .n
  1479  0d4f e648d002e64aa54a...	+NEXT ptr
  1480  0d69 e8                 	inx
  1481  0d6a e458               	cpx t2
  1482  0d6c 90c9               	bcc .c
  1483  0d6e a5508508a552850a   	+LD32 t0, cur
  1484  0d76 60                 	rts
  1485                          .n:
  1486  0d77 e650d002e652       	+INC32 t0
  1487  0d7d 8081               	bra .l
  1488                          .nf:
  1489  0d7f a91b208530a91e00...	+MSG m_nf
  1490  0d89 60                 	rts
  1491                          
  1492                          ; A in upper case
  1493                          	!zone fold
  1494                          fold:
  1495  0d8a c96100             	cmp #'a'
  1496  0d8d 9008               	bcc .r
  1497  0d8f c97b00             	cmp #'z'+1
  1498  0d92 b003               	bcs .r
  1499  0d94 e91f00             	sbc #$1f			; (carry clear: - $20)
  1500                          .r:
  1501  0d97 60                 	rts
  1502                          
  1503                          ; ---------------------------------------------------------------- blocks
  1504                          
  1505                          ; ^O B, ^O K: the block starts, ends at the cursor
  1506                          k_bb:
  1507  0d98 a508851ca50a851e   	+LD32 cur, bks
  1508  0da0 a90100             	lda #1
  1509  0da3 8570               	sta blk
  1510  0da5 60                 	rts
  1511                          k_bk:
  1512  0da6 a5088520a50a8522   	+LD32 cur, bke
  1513  0dae a90100             	lda #1
  1514  0db1 8570               	sta blk
  1515  0db3 60                 	rts
  1516                          
  1517                          ; ^O H: the block shown or hidden
  1518                          k_bh:
  1519  0db4 a570               	lda blk
  1520  0db6 490100             	eor #1
  1521  0db9 8570               	sta blk
  1522  0dbb 60                 	rts
  1523                          
  1524                          ; is there a block (shown, its start before its end)? -> t2 = the start, t3 = the end,
  1525                          ; t1 = its length, carry clear. Else "No block" and carry set
  1526                          	!zone chkblk
  1527                          chkblk:
  1528  0dbc a570               	lda blk
  1529  0dbe f027               	beq .no
  1530  0dc0 a51c8558a51e855a   	+LD32 bks, t2
  1531  0dc8 a520855ca522855e   	+LD32 bke, t3
  1532  0dd0 38a55ce5588554a5...	+SUB32 t3, t2, t1
  1533  0ddd 9008               	bcc .no
  1534  0ddf a5540556           	+ZERO32 t1
  1535  0de3 f002               	beq .no
  1536  0de5 18                 	clc
  1537  0de6 60                 	rts
  1538                          .no:
  1539  0de7 a925208530a91e00...	+MSG m_noblk
  1540  0df1 38                 	sec
  1541  0df2 60                 	rts
  1542                          
  1543                          ; ^O C: a copy of the block at the cursor (the copy becomes the block)
  1544                          	!zone k_bc
  1545                          k_bc:
  1546  0df3 20bc0d             	jsr chkblk
  1547  0df6 9001               	bcc +
  1548  0df8 60                 	rts
  1549                          +
  1550  0df9 a50ac55ad004a508...	+CMP32 cur, t2
  1551  0e03 f011               	beq .ok
  1552  0e05 900f               	bcc .ok
  1553  0e07 a50ac55ed004a508...	+CMP32 cur, t3
  1554  0e11 b003               	bcs +
  1555  0e13 4c990e             	jmp inblk
  1556                          +
  1557                          .ok:
  1558  0e16 202017             	jsr room
  1559  0e19 b07d               	bcs .r
  1560  0e1b a5088550a50a8552   	+LD32 cur, t0
  1561  0e23 202818             	jsr gap				; (the block moves up if it was after the cursor)
  1562  0e26 18a544651c8548a5...	+PHYS bks, ptr
  1563  0e4c 18a5446550854ca5...	+PTRAT t0, ptr2
  1564  0e59 a5548558a556855a   	+LD32 t1, t2
  1565                          .c:
  1566  0e61 e220               	+A8
  1567  0e63 a748               	lda [ptr]
  1568  0e65 874c               	sta [ptr2]
  1569  0e67 c220               	+A16
  1570  0e69 e648d002e64a       	+INC32 ptr
  1571  0e6f e64cd002e64e       	+INC32 ptr2
  1572  0e75 a558d002c65ac658   	+DEC32 t2
  1573  0e7d a558055a           	+ZERO32 t2
  1574  0e81 d0de               	bne .c
  1575  0e83 a550851ca552851e   	+LD32 t0, bks
  1576  0e8b 18a55065548520a5...	+ADD32 t0, t1, bke
  1577                          .r:
  1578  0e98 60                 	rts
  1579                          inblk:
  1580  0e99 a92e208530a91e00...	+MSG m_inblk
  1581  0ea3 60                 	rts
  1582                          
  1583                          ; ^O V: the block moves to the cursor
  1584                          	!zone k_bv
  1585                          k_bv:
  1586  0ea4 20bc0d             	jsr chkblk
  1587  0ea7 9001               	bcc +
  1588  0ea9 60                 	rts
  1589                          +
  1590  0eaa a50ac55ad004a508...	+CMP32 cur, t2
  1591  0eb4 906a               	bcc .bef
  1592  0eb6 a50ac55ed004a508...	+CMP32 cur, t3
  1593  0ec0 90d7               	bcc inblk
  1594  0ec2 f0d5               	beq inblk
  1595  0ec4 20b90f             	jsr joined
  1596                          	; after it: [start, end) [end, cursor) -> [end, cursor) [start, end)
  1597  0ec7 a5588560a55a8562   	+LD32 t2, t4
  1598  0ecf a55c8564a55e8566   	+LD32 t3, t5
  1599  0ed7 20cf0f             	jsr reverse
  1600  0eda a55c8560a55e8562   	+LD32 t3, t4
  1601  0ee2 a5088564a50a8566   	+LD32 cur, t5
  1602  0eea 20cf0f             	jsr reverse
  1603  0eed a5588560a55a8562   	+LD32 t2, t4
  1604  0ef5 a5088564a50a8566   	+LD32 cur, t5
  1605  0efd 20cf0f             	jsr reverse
  1606  0f00 a5088520a50a8522   	+LD32 cur, bke
  1607  0f08 38a508e554851ca5...	+SUB32 cur, t1, bks
  1608  0f15 a51c8508a51e850a   	+LD32 bks, cur
  1609  0f1d 4c2f19             	jmp fixtop
  1610                          .bef:
  1611  0f20 20b90f             	jsr joined
  1612                          	; before it: [cursor, start) [start, end) -> [start, end) [cursor, start)
  1613  0f23 a5088560a50a8562   	+LD32 cur, t4
  1614  0f2b a5588564a55a8566   	+LD32 t2, t5
  1615  0f33 20cf0f             	jsr reverse
  1616  0f36 a5588560a55a8562   	+LD32 t2, t4
  1617  0f3e a55c8564a55e8566   	+LD32 t3, t5
  1618  0f46 20cf0f             	jsr reverse
  1619  0f49 a5088560a50a8562   	+LD32 cur, t4
  1620  0f51 a55c8564a55e8566   	+LD32 t3, t5
  1621  0f59 20cf0f             	jsr reverse
  1622  0f5c a508851ca50a851e   	+LD32 cur, bks
  1623  0f64 18a50865548520a5...	+ADD32 cur, t1, bke
  1624  0f71 4c2f19             	jmp fixtop
  1625                          .r:
  1626  0f74 60                 	rts
  1627                          
  1628                          ; ^O Y: the block goes
  1629                          	!zone k_by
  1630                          k_by:
  1631  0f75 20bc0d             	jsr chkblk
  1632  0f78 b03e               	bcs .r
  1633  0f7a a50ac55ed004a508...	+CMP32 cur, t3
  1634  0f84 900f               	bcc .in
  1635  0f86 38a508e5548508a5...	+SUB32 cur, t1, cur		; after it
  1636  0f93 8016               	bra .s0
  1637                          .in:
  1638  0f95 a50ac55ad004a508...	+CMP32 cur, t2
  1639  0f9f f00a               	beq .s0
  1640  0fa1 9008               	bcc .s0				; before it
  1641  0fa3 a5588508a55a850a   	+LD32 t2, cur			; inside it
  1642                          .s0:
  1643  0fab a5588550a55a8552   	+LD32 t2, t0
  1644  0fb3 208f18             	jsr cut
  1645  0fb6 6470               	stz blk
  1646                          .r:
  1647  0fb8 60                 	rts
  1648                          
  1649                          ; the gap after the text, so it's all in a row (buf + its offset). Keeps t0-t5
  1650                          joined:
  1651  0fb9 d450               	pei (t0)
  1652  0fbb d452               	pei (t0+2)
  1653  0fbd a5048550a5068552   	+LD32 len, t0
  1654  0fc5 204f17             	jsr gapto
  1655  0fc8 68                 	pla
  1656  0fc9 8552               	sta t0+2
  1657  0fcb 68                 	pla
  1658  0fcc 8550               	sta t0
  1659  0fce 60                 	rts
  1660                          
  1661                          ; reverse the bytes from t4 up to t5 (the text joined). Keeps t0-t3
  1662                          	!zone reverse
  1663                          reverse:
  1664  0fcf a90100             	lda #1
  1665  0fd2 85c6               	sta emod
  1666  0fd4 18a54465608548a5...	+PTRAT t4, ptr
  1667  0fe1 18a5446564854ca5...	+PTRAT t5, ptr2
  1668                          .l:
  1669  0fee a54ac54ed004a548...	+CMP32 ptr, ptr2
  1670  0ff8 b02a               	bcs .r
  1671  0ffa a54cd002c64ec64c   	+DEC32 ptr2
  1672  1002 a54ac54ed004a548...	+CMP32 ptr, ptr2
  1673  100c b016               	bcs .r
  1674  100e e220               	+A8
  1675  1010 a74c               	lda [ptr2]
  1676  1012 48                 	pha
  1677  1013 a748               	lda [ptr]
  1678  1015 874c               	sta [ptr2]
  1679  1017 68                 	pla
  1680  1018 8748               	sta [ptr]
  1681  101a c220               	+A16
  1682  101c e648d002e64a       	+INC32 ptr
  1683  1022 80ca               	bra .l
  1684                          .r:
  1685  1024 60                 	rts
  1686                          
  1687                          ; ---------------------------------------------------------------- files
  1688                          
  1689                          ; ^O R: a file is read in at the cursor
  1690                          	!zone k_read
  1691                          k_read:
  1692  1025 e220               	+A8
  1693  1027 a900               	lda #0
  1694  1029 8f90ca17           	sta E_INP
  1695  102d c220               	+A16
  1696  102f a9631f             	lda #s_read
  1697  1032 209a12             	jsr askinp
  1698  1035 9001               	bcc readin
  1699  1037 60                 	rts
  1700                          ; read the file E_INP in at the cursor (it becomes the name if there isn't one)
  1701                          readin:
  1702  1038 205a14             	jsr fopen
  1703  103b f003               	beq readopen
  1704  103d 4cba14             	jmp ferr
  1705                          ; (the file is open)
  1706                          readopen:
  1707  1040 e220a9028f80cb17...	+PUTB 0, 2			; GET_EOF
  1708  104a e220               	+A8
  1709  104c a534               	lda ref
  1710  104e 8f81cb17           	sta E_PARM+1
  1711  1052 c220               	+A16
  1712  1054 22101000d180cb17...	+MLI $d1
  1713  105f f003               	beq +
  1714  1061 4cba14             	jmp ferr
  1715  1064 af82cb17           +	lda E_PARM+2
  1716  1068 8538               	sta n
  1717  106a af84cb17           	lda E_PARM+4
  1718  106e 29ff00             	and #$00ff
  1719  1071 853a               	sta n+2
  1720  1073 a5388554a53a8556   	+LD32 n, t1
  1721  107b 202017             	jsr room
  1722  107e 9003               	bcc +
  1723  1080 4cbd14             	jmp fclose			; (room said "Buffer full")
  1724  1083 a5088550a50a8552   +	+LD32 cur, t0
  1725  108b 202818             	jsr gap
  1726  108e 643c643e           	+CLR32 got
  1727                          .rd:
  1728  1092 38a538e53c8558a5...	+SUB32 n, got, t2
  1729  109f a558055a           	+ZERO32 t2
  1730  10a3 d003               	bne +
  1731  10a5 4c2b11             	jmp .done
  1732                          +
  1733  10a8 a55a               	lda t2+2
  1734  10aa d007               	bne .big
  1735  10ac a558               	lda t2
  1736  10ae c90180             	cmp #CHUNK+1
  1737  10b1 9005               	bcc .rq
  1738                          .big:
  1739  10b3 a90080             	lda #CHUNK
  1740  10b6 8558               	sta t2
  1741                          .rq:
  1742  10b8 e220a9048f80cb17...	+PUTB 0, 4			; READ
  1743  10c2 e220               	+A8
  1744  10c4 a534               	lda ref
  1745  10c6 8f81cb17           	sta E_PARM+1
  1746  10ca c220               	+A16
  1747  10cc 18a54465088548a5...	+ADD32 buf, cur, ptr
  1748  10d9 18a548653c8548a5...	+ADD32 ptr, got, ptr
  1749  10e6 a5488f82cb17e220...	+PUT24 2, ptr
  1750  10f6 a558               	lda t2
  1751  10f8 8f85cb17           	sta E_PARM+5
  1752  10fc 22101000ca80cb17...	+MLI $ca
  1753  1107 f00d               	beq .got
  1754  1109 c94c00             	cmp #$4c
  1755  110c f01d               	beq .done			; (the end, sooner than GET_EOF said)
  1756  110e 48                 	pha
  1757  110f 207811             	jsr .short
  1758  1112 68                 	pla
  1759  1113 4cba14             	jmp ferr
  1760                          .got:
  1761  1116 af87cb17           	lda E_PARM+7
  1762  111a f00f               	beq .done
  1763  111c 18                 	clc
  1764  111d 653c               	adc got
  1765  111f 853c               	sta got
  1766  1121 a53e               	lda got+2
  1767  1123 690000             	adc #0
  1768  1126 853e               	sta got+2
  1769  1128 4c9210             	jmp .rd
  1770                          .done:
  1771  112b 207811             	jsr .short
  1772  112e 18a54465088548a5...	+PTRAT cur, ptr			; zero bytes would end the text: spaces
  1773  113b a53c8554a53e8556   	+LD32 got, t1
  1774                          .zl:
  1775  1143 a5540556           	+ZERO32 t1
  1776  1147 f01f               	beq .ze
  1777  1149 a748               	lda [ptr]
  1778  114b 29ff00             	and #$00ff
  1779  114e d008               	bne .zn
  1780  1150 e220               	+A8
  1781  1152 a920               	lda #' '
  1782  1154 8748               	sta [ptr]
  1783  1156 c220               	+A16
  1784                          .zn:
  1785  1158 e648d002e64a       	+INC32 ptr
  1786  115e a554d002c656c654   	+DEC32 t1
  1787  1166 80db               	bra .zl
  1788                          .ze:
  1789  1168 af00ca17           	lda E_FNAME			; the file's name for ^O S, if there isn't one yet
  1790  116c 29ff00             	and #$00ff
  1791  116f d003               	bne +
  1792  1171 204d16             	jsr inpname
  1793  1174 4cbd14             +	jmp fclose
  1794                          .r:
  1795  1177 60                 	rts
  1796                          .short:					; the room not read into goes again
  1797  1178 18a508653c8550a5...	+ADD32 cur, got, t0
  1798  1185 38a538e53c8554a5...	+SUB32 n, got, t1
  1799  1192 4c8f18             	jmp cut
  1800                          
  1801                          ; ^O L: a file in place of the text (if the text has changes, after asking)
  1802                          	!zone k_load
  1803                          k_load:
  1804  1195 a5c6               	lda emod
  1805  1197 f00b               	beq .go
  1806  1199 a9851f             	lda #s_lchg
  1807  119c 200e12             	jsr ask
  1808  119f c95900             	cmp #'Y'
  1809  11a2 d015               	bne .r
  1810                          .go:
  1811  11a4 e220               	+A8
  1812  11a6 a900               	lda #0
  1813  11a8 8f90ca17           	sta E_INP
  1814  11ac c220               	+A16
  1815  11ae a9791f             	lda #s_load
  1816  11b1 209a12             	jsr askinp
  1817  11b4 b003               	bcs .r
  1818  11b6 4cba11             	jmp loadfile
  1819                          .r:
  1820  11b9 60                 	rts
  1821                          
  1822                          ; the text becomes the file E_INP, which becomes the name. A file that isn't there: an
  1823                          ; empty text, "New file"
  1824                          	!zone loadfile
  1825                          loadfile:
  1826  11ba 64506452           	+CLR32 t0
  1827  11be a5048554a5068556   	+LD32 len, t1
  1828  11c6 208f18             	jsr cut
  1829  11c9 6408640a           	+CLR32 cur
  1830  11cd 640c640e           	+CLR32 top
  1831  11d1 64106412           	+CLR32 topln
  1832  11d5 64146416           	+CLR32 lcol
  1833  11d9 641c641e           	+CLR32 bks
  1834  11dd 64206422           	+CLR32 bke
  1835  11e1 6470               	stz blk
  1836  11e3 64ba               	stz drag
  1837  11e5 204d16             	jsr inpname
  1838  11e8 205a14             	jsr fopen
  1839  11eb f015               	beq .rd
  1840  11ed c94600             	cmp #$46			; (File not found: a new file)
  1841  11f0 f003               	beq .nf
  1842  11f2 4cba14             	jmp ferr
  1843                          .nf:
  1844  11f5 64c6               	stz emod
  1845  11f7 a9f51f8530a91e00...	+MSG m_new
  1846  1201 60                 	rts
  1847                          .rd:
  1848  1202 204010             	jsr readopen
  1849  1205 a5300532           	+ZERO32 msg
  1850  1209 d002               	bne .r				; (an error: the text isn't the file's)
  1851  120b 64c6               	stz emod
  1852                          .r:
  1853  120d 60                 	rts
  1854                          
  1855                          ; ask the question A (in this bank) in the status bar -> A = the key (a letter in upper
  1856                          ; case)
  1857                          	!zone ask
  1858                          ask:
  1859  120e 854c               	sta ptr2
  1860  1210 a91e00             	lda #EDB
  1861  1213 854e               	sta ptr2+2
  1862  1215 a20000             	ldx #0
  1863  1218 205b20             	jsr sstr
  1864  121b 868c               	stx vx
  1865  121d a95000             	lda #COLS
  1866  1220 207220             	jsr spad
  1867  1223 205f1e             	jsr srow
  1868  1226 e220               	+A8
  1869  1228 a58c               	lda vx
  1870  122a 8f14fc1b           	sta IO_CON_CURSORH
  1871  122e a921               	lda #ROWS
  1872  1230 8f15fc1b           	sta IO_CON_CURSORV
  1873  1234 c220               	+A16
  1874  1236 204103             	jsr getkey
  1875  1239 c96100             	cmp #'a'
  1876  123c 9008               	bcc .r
  1877  123e c97b00             	cmp #'z'+1
  1878  1241 b003               	bcs .r
  1879  1243 e91f00             	sbc #$1f			; (carry clear: - $20)
  1880                          .r:
  1881  1246 60                 	rts
  1882                          
  1883                          ; ^O S: the text is saved (the name asked for, the last one offered)
  1884                          	!zone k_save
  1885                          k_save:
  1886  1247 a20000             	ldx #0
  1887  124a bf00ca17           -	lda E_FNAME,x
  1888  124e 9f90ca17           	sta E_INP,x
  1889  1252 e8                 	inx
  1890  1253 e8                 	inx
  1891  1254 e04200             	cpx #66
  1892  1257 90f1               	bcc -
  1893  1259 a96f1f             	lda #s_save
  1894  125c 209a12             	jsr askinp
  1895  125f b012               	bcs .r
  1896  1261 204d16             	jsr inpname
  1897  1264 64506452           	+CLR32 t0
  1898  1268 a5048554a5068556   	+LD32 len, t1
  1899  1270 4cb812             	jmp savefile
  1900                          .r:
  1901  1273 60                 	rts
  1902                          
  1903                          ; ^O W: the block is written to a file
  1904                          	!zone k_write
  1905                          k_write:
  1906  1274 20bc0d             	jsr chkblk
  1907  1277 b020               	bcs .r
  1908  1279 e220               	+A8
  1909  127b a900               	lda #0
  1910  127d 8f90ca17           	sta E_INP
  1911  1281 c220               	+A16
  1912  1283 a9fe1f             	lda #s_write
  1913  1286 209a12             	jsr askinp
  1914  1289 b00e               	bcs .r
  1915  128b 20bc0d             	jsr chkblk
  1916  128e a5588550a55a8552   	+LD32 t2, t0
  1917  1296 4cb812             	jmp savefile
  1918                          .r:
  1919  1299 60                 	rts
  1920                          
  1921                          ; ask for a file name (the prompt text A, in this bank) into E_INP -> carry set if none
  1922                          ; was given
  1923                          askinp:
  1924  129a 8590               	sta prmt
  1925  129c a990ca             	lda #E_INP & $ffff
  1926  129f 8594               	sta pin
  1927  12a1 a91700             	lda #E_INP >> 16
  1928  12a4 8596               	sta pin+2
  1929  12a6 200921             	jsr prompt
  1930  12a9 b00a               	bcs +
  1931  12ab af90ca17           	lda E_INP
  1932  12af 29ff00             	and #$00ff
  1933  12b2 d002               	bne ++
  1934  12b4 38                 	sec
  1935  12b5 60                 +	rts
  1936  12b6 18                 ++	clc
  1937  12b7 60                 	rts
  1938                          
  1939                          ; save t1 bytes from t0 as the file E_INP (a text file, made if it isn't there)
  1940                          	!zone savefile
  1941                          savefile:
  1942  12b8 a5508540a5528542   	+LD32 t0, wpos
  1943  12c0 a5548538a556853a   	+LD32 t1, n
  1944  12c8 20b90f             	jsr joined			; (WRITE takes it from the buffer, in a row)
  1945  12cb e220a9078f80cb17...	+PUTB 0, 7			; CREATE
  1946  12d5 e220a9908f81cb17...	+PUTB 1, <E_INP
  1947  12df e220a9ca8f82cb17...	+PUTB 2, >E_INP
  1948  12e9 e220a9178f83cb17...	+PUTB 3, ^E_INP
  1949  12f3 e220a9c38f84cb17...	+PUTB 4, $c3
  1950  12fd e220a9048f85cb17...	+PUTB 5, $04			; TXT
  1951  1307 e220a9008f86cb17...	+PUTB 6, 0
  1952  1311 e220a9008f87cb17...	+PUTB 7, 0
  1953  131b e220a9018f88cb17...	+PUTB 8, $01
  1954  1325 e220a9008f89cb17...	+PUTB 9, 0
  1955  132f e220a9008f8acb17...	+PUTB 10, 0
  1956  1339 e220a9008f8bcb17...	+PUTB 11, 0
  1957  1343 e220a9008f8ccb17...	+PUTB 12, 0
  1958  134d 22101000c080cb17...	+MLI $c0
  1959  1358 f008               	beq .o
  1960  135a c94700             	cmp #$47			; it's there already
  1961  135d f003               	beq .o
  1962  135f 4cba14             	jmp ferr
  1963                          .o:
  1964  1362 205a14             	jsr fopen
  1965  1365 f003               	beq +
  1966  1367 4cba14             	jmp ferr
  1967  136a e220a9028f80cb17...+	+PUTB 0, 2			; SET_EOF 0
  1968  1374 e220               	+A8
  1969  1376 a534               	lda ref
  1970  1378 8f81cb17           	sta E_PARM+1
  1971  137c c220               	+A16
  1972  137e e220a9008f82cb17...	+PUTB 2, 0
  1973  1388 e220a9008f83cb17...	+PUTB 3, 0
  1974  1392 e220a9008f84cb17...	+PUTB 4, 0
  1975  139c 22101000d080cb17...	+MLI $d0
  1976  13a7 f003               	beq +
  1977  13a9 4cba14             	jmp ferr
  1978  13ac 643c643e           +	+CLR32 got
  1979                          .w:
  1980  13b0 38a538e53c8558a5...	+SUB32 n, got, t2
  1981  13bd a558055a           	+ZERO32 t2
  1982  13c1 f076               	beq .done
  1983  13c3 a55a               	lda t2+2
  1984  13c5 d007               	bne .big
  1985  13c7 a558               	lda t2
  1986  13c9 c90180             	cmp #CHUNK+1
  1987  13cc 9007               	bcc .rq
  1988                          .big:
  1989  13ce a90080             	lda #CHUNK
  1990  13d1 8558               	sta t2
  1991  13d3 645a               	stz t2+2
  1992                          .rq:
  1993  13d5 e220a9048f80cb17...	+PUTB 0, 4			; WRITE
  1994  13df e220               	+A8
  1995  13e1 a534               	lda ref
  1996  13e3 8f81cb17           	sta E_PARM+1
  1997  13e7 c220               	+A16
  1998  13e9 18a54465408548a5...	+ADD32 buf, wpos, ptr
  1999  13f6 18a548653c8548a5...	+ADD32 ptr, got, ptr
  2000  1403 a5488f82cb17e220...	+PUT24 2, ptr
  2001  1413 a558               	lda t2
  2002  1415 8f85cb17           	sta E_PARM+5
  2003  1419 22101000cb80cb17...	+MLI $cb
  2004  1424 f003               	beq +
  2005  1426 4cba14             	jmp ferr
  2006  1429 18a53c6558853ca5...+	+ADD32 got, t2, got
  2007  1436 4cb013             	jmp .w
  2008                          .done:
  2009  1439 a5400542           	+ZERO32 wpos			; the whole text: it's as the file is now
  2010  143d d00e               	bne .sv
  2011  143f a53ac506d004a538...	+CMP32 n, len
  2012  1449 d002               	bne .sv
  2013  144b 64c6               	stz emod
  2014                          .sv:
  2015  144d a955208530a91e00...	+MSG m_saved
  2016  1457 4cbd14             	jmp fclose
  2017                          
  2018                          ; OPEN E_INP -> ref, A = the error (Z set if none)
  2019                          fopen:
  2020  145a e220a9038f80cb17...	+PUTB 0, 3
  2021  1464 e220a9908f81cb17...	+PUTB 1, <E_INP
  2022  146e e220a9ca8f82cb17...	+PUTB 2, >E_INP
  2023  1478 e220a9178f83cb17...	+PUTB 3, ^E_INP
  2024  1482 e220a9008f84cb17...	+PUTB 4, <E_IOBUF
  2025  148c e220a9b08f85cb17...	+PUTB 5, >E_IOBUF
  2026  1496 e220a9178f86cb17...	+PUTB 6, ^E_IOBUF
  2027  14a0 22101000c880cb17...	+MLI $c8
  2028  14ab d00c               	bne +
  2029  14ad af87cb17           	lda E_PARM+7
  2030  14b1 29ff00             	and #$00ff
  2031  14b4 8534               	sta ref
  2032  14b6 a90000             	lda #0				; (Z set)
  2033  14b9 60                 +	rts
  2034                          
  2035                          ; an MLI error (A): shown, and the file closed if one is open
  2036                          ferr:
  2037  14ba 20f014             	jsr mlierr
  2038                          ; close the file if one is open (keeps the message)
  2039                          	!zone fclose
  2040                          fclose:
  2041  14bd a534               	lda ref
  2042  14bf f02e               	beq .r
  2043  14c1 e220a9018f80cb17...	+PUTB 0, 1
  2044  14cb e220               	+A8
  2045  14cd a534               	lda ref
  2046  14cf 8f81cb17           	sta E_PARM+1
  2047  14d3 c220               	+A16
  2048  14d5 6434               	stz ref
  2049  14d7 22101000cc80cb17...	+MLI $cc
  2050  14e2 f00b               	beq .r
  2051  14e4 aa                 	tax
  2052  14e5 a5300532           	+ZERO32 msg			; (a first error is the one shown)
  2053  14e9 d004               	bne .r
  2054  14eb 8a                 	txa
  2055  14ec 20f014             	jsr mlierr
  2056                          .r:
  2057  14ef 60                 	rts
  2058                          
  2059                          ; the message for the MLI error A: "Error $xx" and what it means
  2060                          	!zone mlierr
  2061                          mlierr:
  2062  14f0 8568               	sta t6
  2063  14f2 a20000             	ldx #0
  2064  14f5 a00000             	ldy #0
  2065                          .e:
  2066  14f8 b91320             	lda s_err,y
  2067  14fb 29ff00             	and #$00ff
  2068  14fe f006               	beq .hx
  2069  1500 206815             	jsr .put
  2070  1503 c8                 	iny
  2071  1504 80f2               	bra .e
  2072                          .hx:
  2073  1506 a568               	lda t6
  2074  1508 4a                 	lsr
  2075  1509 4a                 	lsr
  2076  150a 4a                 	lsr
  2077  150b 4a                 	lsr
  2078  150c 205a15             	jsr .hex
  2079  150f a568               	lda t6
  2080  1511 205a15             	jsr .hex
  2081  1514 a00000             	ldy #0
  2082                          .l:
  2083  1517 b97215             	lda errtab,y			; the table: the error, its text, a zero
  2084  151a 29ff00             	and #$00ff
  2085  151d f02a               	beq .x				; not in it
  2086  151f c8                 	iny
  2087  1520 c568               	cmp t6
  2088  1522 f00b               	beq .f
  2089                          .s:
  2090  1524 b97215             	lda errtab,y
  2091  1527 c8                 	iny
  2092  1528 29ff00             	and #$00ff
  2093  152b d0f7               	bne .s
  2094  152d 80e8               	bra .l
  2095                          .f:
  2096  152f a93a00             	lda #':'
  2097  1532 206815             	jsr .put
  2098  1535 a92000             	lda #' '
  2099  1538 206815             	jsr .put
  2100                          .c:
  2101  153b b97215             	lda errtab,y
  2102  153e 29ff00             	and #$00ff
  2103  1541 f006               	beq .x
  2104  1543 206815             	jsr .put
  2105  1546 c8                 	iny
  2106  1547 80f2               	bra .c
  2107                          .x:
  2108  1549 a90000             	lda #0
  2109  154c 206815             	jsr .put
  2110  154f a940cb             	lda #E_MBUF & $ffff
  2111  1552 8530               	sta msg
  2112  1554 a91700             	lda #E_MBUF >> 16
  2113  1557 8532               	sta msg+2
  2114  1559 60                 	rts
  2115                          .hex:
  2116  155a 290f00             	and #$000f
  2117  155d 093000             	ora #'0'
  2118  1560 c93a00             	cmp #'9'+1
  2119  1563 9003               	bcc .put
  2120  1565 690600             	adc #6				; (carry set: + 7)
  2121                          .put:
  2122  1568 e220               	+A8
  2123  156a 9f40cb17           	sta E_MBUF,x
  2124  156e c220               	+A16
  2125  1570 e8                 	inx
  2126  1571 60                 	rts
  2127                          
  2128                          errtab:
  2129  1572 27                 	!byte $27
  2130  1573 492f4f206572726f...	!tx "I/O error",0
  2131  157d 28                 	!byte $28
  2132  157e 4e6f206465766963...	!tx "No device",0
  2133  1588 2b                 	!byte $2b
  2134  1589 5772697465207072...	!tx "Write protected",0
  2135  1599 40                 	!byte $40
  2136  159a 4261642070617468...	!tx "Bad path name",0
  2137  15a8 42                 	!byte $42
  2138  15a9 546f6f206d616e79...	!tx "Too many files open",0
  2139  15bd 44                 	!byte $44
  2140  15be 50617468206e6f74...	!tx "Path not found",0
  2141  15cd 45                 	!byte $45
  2142  15ce 566f6c756d65206e...	!tx "Volume not found",0
  2143  15df 46                 	!byte $46
  2144  15e0 46696c65206e6f74...	!tx "File not found",0
  2145  15ef 47                 	!byte $47
  2146  15f0 4475706c69636174...	!tx "Duplicate name",0
  2147  15ff 48                 	!byte $48
  2148  1600 4469736b2066756c...	!tx "Disk full",0
  2149  160a 49                 	!byte $49
  2150  160b 4469726563746f72...	!tx "Directory full",0
  2151  161a 4e                 	!byte $4e
  2152  161b 4163636573732064...	!tx "Access denied",0
  2153  1629 50                 	!byte $50
  2154  162a 46696c6520697320...	!tx "File is open",0
  2155  1637 52                 	!byte $52
  2156  1638 4e6f742061205072...	!tx "Not a ProDOS volume",0
  2157  164c 00                 	!byte 0
  2158                          
  2159                          ; E_INP becomes the file's name (E_FNAME)
  2160                          inpname:
  2161  164d a20000             	ldx #0
  2162  1650 bf90ca17           -	lda E_INP,x
  2163  1654 9f00ca17           	sta E_FNAME,x
  2164  1658 e8                 	inx
  2165  1659 e8                 	inx
  2166  165a e04200             	cpx #66
  2167  165d 90f1               	bcc -
  2168  165f 60                 	rts
  2169                          
  2170                          ; ---------------------------------------------------------------- the text
  2171                          
  2172                          ; the start of the line holding t0 -> t0. Changes ptr
  2173                          	!zone linestart
  2174                          linestart:
  2175  1660 a5500552           	+ZERO32 t0
  2176  1664 f05a               	beq .r
  2177  1666 18a54465508548a5...	+PHYS t0, ptr
  2178                          .l:
  2179  168c a54ac5a6d004a548...	+PREV ptr
  2180  16a8 a748               	lda [ptr]
  2181  16aa 29ff00             	and #$00ff
  2182  16ad c90d00             	cmp #13
  2183  16b0 f00e               	beq .r
  2184  16b2 a550d002c652c650   	+DEC32 t0
  2185  16ba a5500552           	+ZERO32 t0
  2186  16be d0cc               	bne .l
  2187                          .r:
  2188  16c0 60                 	rts
  2189                          
  2190                          ; the end of the line holding t0 (its return, or the end of the text) -> t0. Changes ptr
  2191                          	!zone lineend
  2192                          lineend:
  2193  16c1 18a54465508548a5...	+PHYS t0, ptr
  2194                          .l:
  2195  16e7 a552c506d004a550...	+CMP32 t0, len
  2196  16f1 b02c               	bcs .r
  2197  16f3 a748               	lda [ptr]
  2198  16f5 29ff00             	and #$00ff
  2199  16f8 c90d00             	cmp #13
  2200  16fb f022               	beq .r
  2201  16fd e648d002e64aa54a...	+NEXT ptr
  2202  1717 e650d002e652       	+INC32 t0
  2203  171d 80c8               	bra .l
  2204                          .r:
  2205  171f 60                 	rts
  2206                          
  2207                          ; is there room for t1 more bytes? carry clear if so, else "Buffer full" and carry set.
  2208                          ; Changes t5 only
  2209                          	!zone room
  2210                          room:
  2211  1720 38a500e5048564a5...	+SUB32 size, len, t5
  2212  172d a564d002c666c664   	+DEC32 t5
  2213  1735 a566c556d004a564...	+CMP32 t5, t1
  2214  173f 9002               	bcc .no
  2215  1741 18                 	clc
  2216  1742 60                 	rts
  2217                          .no:
  2218  1743 a949208530a91e00...	+MSG m_full
  2219  174d 38                 	sec
  2220  174e 60                 	rts
  2221                          
  2222                          ; the gap to t0 (moving the text between there and where it was). Keeps t0-t5
  2223                          	!zone gapto
  2224                          gapto:
  2225  174f a552c59ad004a550...	+CMP32 t0, gs
  2226  1759 d001               	bne +
  2227  175b 60                 	rts
  2228  175c 9054               +	bcc .dn
  2229  175e a59c059e           	+ZERO32 gl			; later: the text after the gap comes down
  2230  1762 d003               	bne +
  2231  1764 4c0518             	jmp .s
  2232                          +
  2233  1767 18a5446598854ca5...	+ADD32 buf, gs, ptr2
  2234  1774 18a54c659c8548a5...	+ADD32 ptr2, gl, ptr
  2235  1781 38a550e5988568a5...	+SUB32 t0, gs, t6
  2236                          .f:
  2237  178e e220               	+A8
  2238  1790 a748               	lda [ptr]
  2239  1792 874c               	sta [ptr2]
  2240  1794 c220               	+A16
  2241  1796 e648d002e64a       	+INC32 ptr
  2242  179c e64cd002e64e       	+INC32 ptr2
  2243  17a2 a568d002c66ac668   	+DEC32 t6
  2244  17aa a568056a           	+ZERO32 t6
  2245  17ae d0de               	bne .f
  2246  17b0 8053               	bra .s
  2247                          .dn:
  2248  17b2 a59c059e           	+ZERO32 gl			; sooner: the text before the gap goes up
  2249  17b6 f04d               	beq .s
  2250  17b8 18a54465988548a5...	+ADD32 buf, gs, ptr
  2251  17c5 18a548659c854ca5...	+ADD32 ptr, gl, ptr2
  2252  17d2 38a598e5508568a5...	+SUB32 gs, t0, t6
  2253                          .b:
  2254  17df a548d002c64ac648   	+DEC32 ptr
  2255  17e7 a54cd002c64ec64c   	+DEC32 ptr2
  2256  17ef e220               	+A8
  2257  17f1 a748               	lda [ptr]
  2258  17f3 874c               	sta [ptr2]
  2259  17f5 c220               	+A16
  2260  17f7 a568d002c66ac668   	+DEC32 t6
  2261  17ff a568056a           	+ZERO32 t6
  2262  1803 d0da               	bne .b
  2263                          .s:
  2264  1805 a5508598a552859a   	+LD32 t0, gs
  2265                          ; gsa and gea from gs and gl
  2266                          setga:
  2267  180d 18a544659885a0a5...	+ADD32 buf, gs, gsa
  2268  181a 18a5a0659c85a4a5...	+ADD32 gsa, gl, gea
  2269  1827 60                 	rts
  2270                          
  2271                          ; make room for t1 bytes at t0: the gap goes there and they come out of it, so they're at
  2272                          ; buf + t0 on (the block moves with the text after them). Keeps t0-t5
  2273                          	!zone gap
  2274                          gap:
  2275  1828 a90100             	lda #1
  2276  182b 85c6               	sta emod
  2277  182d 204f17             	jsr gapto
  2278  1830 18a59865548598a5...	+ADD32 gs, t1, gs
  2279  183d 38a59ce554859ca5...	+SUB32 gl, t1, gl
  2280  184a 18a50465548504a5...	+ADD32 len, t1, len
  2281  1857 200d18             	jsr setga
  2282  185a a51ec552d004a51c...	+CMP32 bks, t0			; a block that starts here or later moves
  2283  1864 900d               	bcc .g1
  2284  1866 18a51c6554851ca5...	+ADD32 bks, t1, bks
  2285                          .g1:
  2286  1873 a522c552d004a520...	+CMP32 bke, t0			; one that ends after here grows or moves
  2287  187d f00f               	beq .g2
  2288  187f 900d               	bcc .g2
  2289  1881 18a52065548520a5...	+ADD32 bke, t1, bke
  2290                          .g2:
  2291  188e 60                 	rts
  2292                          
  2293                          ; t1 bytes at t0 go: the gap goes there and takes them in (the block and the top of the
  2294                          ; screen follow). Keeps t0, t1
  2295                          	!zone cut
  2296                          cut:
  2297  188f a5540556           	+ZERO32 t1
  2298  1893 d001               	bne .go
  2299  1895 60                 	rts
  2300                          .go:
  2301  1896 a90100             	lda #1
  2302  1899 85c6               	sta emod
  2303  189b 204f17             	jsr gapto
  2304  189e 18a59c6554859ca5...	+ADD32 gl, t1, gl
  2305  18ab 38a504e5548504a5...	+SUB32 len, t1, len
  2306  18b8 200d18             	jsr setga
  2307  18bb 18a55065548558a5...	+ADD32 t0, t1, t2		; the end of what went
  2308  18c8 a21c00             	ldx #bks
  2309  18cb 20fe18             	jsr .adj
  2310  18ce a22000             	ldx #bke
  2311  18d1 20fe18             	jsr .adj
  2312  18d4 a552c50ed004a550...	+CMP32 t0, top
  2313  18de b01d               	bcs .r
  2314  18e0 a20c00             	ldx #top			; before the top of the screen
  2315  18e3 20fe18             	jsr .adj
  2316  18e6 d450               	pei (t0)
  2317  18e8 d452               	pei (t0+2)
  2318  18ea d454               	pei (t1)
  2319  18ec d456               	pei (t1+2)
  2320  18ee 202f19             	jsr fixtop
  2321  18f1 68                 	pla
  2322  18f2 8556               	sta t1+2
  2323  18f4 68                 	pla
  2324  18f5 8554               	sta t1
  2325  18f7 68                 	pla
  2326  18f8 8552               	sta t0+2
  2327  18fa 68                 	pla
  2328  18fb 8550               	sta t0
  2329                          .r:
  2330  18fd 60                 	rts
  2331                          .adj:					; a position at X: after the end moves down, inside goes
  2332  18fe b502               	lda 2,x				; to the start
  2333  1900 c55a               	cmp t2+2
  2334  1902 d004               	bne +
  2335  1904 b500               	lda 0,x
  2336  1906 c558               	cmp t2
  2337  1908 900e               +	bcc .a1
  2338  190a 38                 	sec
  2339  190b b500               	lda 0,x
  2340  190d e554               	sbc t1
  2341  190f 9500               	sta 0,x
  2342  1911 b502               	lda 2,x
  2343  1913 e556               	sbc t1+2
  2344  1915 9502               	sta 2,x
  2345  1917 60                 	rts
  2346                          .a1:
  2347  1918 b502               	lda 2,x
  2348  191a c552               	cmp t0+2
  2349  191c d004               	bne +
  2350  191e b500               	lda 0,x
  2351  1920 c550               	cmp t0
  2352  1922 f00a               +	beq .a2
  2353  1924 9008               	bcc .a2
  2354  1926 a550               	lda t0
  2355  1928 9500               	sta 0,x
  2356  192a a552               	lda t0+2
  2357  192c 9502               	sta 2,x
  2358                          .a2:
  2359  192e 60                 	rts
  2360                          
  2361                          ; the top of the screen back on the start of a line, and its line number counted
  2362                          ; (after the text before it changed)
  2363                          	!zone fixtop
  2364                          fixtop:
  2365  192f a50ec506d004a50c...	+CMP32 top, len
  2366  1939 f00a               	beq .a
  2367  193b 9008               	bcc .a
  2368  193d a504850ca506850e   	+LD32 len, top
  2369                          .a:
  2370  1945 a50c8550a50e8552   	+LD32 top, t0
  2371  194d 206016             	jsr linestart
  2372  1950 a550850ca552850e   	+LD32 t0, top
  2373  1958 64546456           	+CLR32 t1
  2374  195c 6458645a           	+CLR32 t2
  2375  1960 18a54465588548a5...	+PHYS t2, ptr
  2376  1986 a5508558a552855a   	+LD32 t0, t2
  2377                          .c:
  2378  198e a558055a           	+ZERO32 t2
  2379  1992 f034               	beq .e
  2380  1994 a748               	lda [ptr]
  2381  1996 29ff00             	and #$00ff
  2382  1999 c90d00             	cmp #13
  2383  199c d006               	bne .n
  2384  199e e654d002e656       	+INC32 t1
  2385                          .n:
  2386  19a4 e648d002e64aa54a...	+NEXT ptr
  2387  19be a558d002c65ac658   	+DEC32 t2
  2388  19c6 80c6               	bra .c
  2389                          .e:
  2390  19c8 a5548510a5568512   	+LD32 t1, topln
  2391  19d0 60                 	rts
  2392                          
  2393                          ; ---------------------------------------------------------------- the screen
  2394                          
  2395                          ; move the top of the screen and the left column so the cursor is on the screen; work
  2396                          ; out row and col
  2397                          	!zone visible
  2398                          visible:
  2399  19d1 a5088550a50a8552   	+LD32 cur, t0
  2400  19d9 206016             	jsr linestart
  2401  19dc a550855ca552855e   	+LD32 t0, t3			; the cursor's line
  2402                          .u:
  2403  19e4 a50ec55ed004a50c...	+CMP32 top, t3			; above the top: the top goes up a line at a time
  2404  19ee f027               	beq .d
  2405  19f0 9025               	bcc .d
  2406  19f2 a50c8550a50e8552   	+LD32 top, t0
  2407  19fa a550d002c652c650   	+DEC32 t0
  2408  1a02 206016             	jsr linestart
  2409  1a05 a550850ca552850e   	+LD32 t0, top
  2410  1a0d a510d002c612c610   	+DEC32 topln
  2411  1a15 80cd               	bra .u
  2412                          .d:
  2413  1a17 64606462           	+CLR32 t4			; the rows from the top to the cursor's line
  2414  1a1b a50c8550a50e8552   	+LD32 top, t0
  2415                          .c:
  2416  1a23 a552c55ed004a550...	+CMP32 t0, t3
  2417  1a2d b011               	bcs .s
  2418  1a2f 20c116             	jsr lineend
  2419  1a32 e650d002e652       	+INC32 t0
  2420  1a38 e660d002e662       	+INC32 t4
  2421  1a3e 80e3               	bra .c
  2422                          .s:
  2423  1a40 a562               	lda t4+2			; below the bottom: the top comes down
  2424  1a42 d007               	bne .dn
  2425  1a44 a560               	lda t4
  2426  1a46 c92100             	cmp #ROWS
  2427  1a49 9029               	bcc .h
  2428                          .dn:
  2429  1a4b a50c8550a50e8552   	+LD32 top, t0
  2430  1a53 20c116             	jsr lineend
  2431  1a56 e650d002e652       	+INC32 t0
  2432  1a5c a550850ca552850e   	+LD32 t0, top
  2433  1a64 e610d002e612       	+INC32 topln
  2434  1a6a a560d002c662c660   	+DEC32 t4
  2435  1a72 80cc               	bra .s
  2436                          .h:
  2437  1a74 a5608524a5628526   	+LD32 t4, row
  2438  1a7c 38a508e55c8528a5...	+SUB32 cur, t3, col
  2439  1a89 a52ac516d004a528...	+CMP32 col, lcol		; the column: on the screen, or the screen moves
  2440  1a93 901b               	bcc .x				; (to have the cursor 60 columns in)
  2441  1a95 18                 	clc
  2442  1a96 a514               	lda lcol
  2443  1a98 695000             	adc #COLS
  2444  1a9b 8564               	sta t5
  2445  1a9d a516               	lda lcol+2
  2446  1a9f 690000             	adc #0
  2447  1aa2 8566               	sta t5+2
  2448  1aa4 a52ac566d004a528...	+CMP32 col, t5
  2449  1aae 901d               	bcc .r
  2450                          .x:
  2451  1ab0 38                 	sec
  2452  1ab1 a528               	lda col
  2453  1ab3 e93c00             	sbc #60
  2454  1ab6 8564               	sta t5
  2455  1ab8 a52a               	lda col+2
  2456  1aba e90000             	sbc #0
  2457  1abd 8566               	sta t5+2
  2458  1abf b004               	bcs .y
  2459  1ac1 64646466           	+CLR32 t5
  2460                          .y:
  2461  1ac5 a5648514a5668516   	+LD32 t5, lcol
  2462                          .r:
  2463  1acd 60                 	rts
  2464                          
  2465                          ; draw the text, the status bar and the cursor. Where each row starts in the text goes
  2466                          ; in E_ROWS, for prender
  2467                          	!zone render
  2468                          render:
  2469  1ace 64b8               	stz mon				; (all of the screen is drawn again)
  2470  1ad0 18a544650c8548a5...	+PHYS top, ptr
  2471  1af6 a50c8554a50e8556   	+LD32 top, t1			; where the row starts in the text
  2472  1afe 6488               	stz eot				; past the end of the text
  2473  1b00 648e               	stz vrow			; the row
  2474  1b02 64ca               	stz rowp
  2475  1b04 a20000             	ldx #0				; where it is in the video memory
  2476                          .row:
  2477  1b07 da                 	phx				; (its start in E_ROWS)
  2478  1b08 a6ca               	ldx rowp
  2479  1b0a a554               	lda t1
  2480  1b0c 9f00cd17           	sta E_ROWS,x
  2481  1b10 a556               	lda t1+2
  2482  1b12 9f02cd17           	sta E_ROWS+2,x
  2483  1b16 e8                 	inx
  2484  1b17 e8                 	inx
  2485  1b18 e8                 	inx
  2486  1b19 e8                 	inx
  2487  1b1a 86ca               	stx rowp
  2488  1b1c fa                 	plx
  2489  1b1d a58e               	lda vrow
  2490  1b1f c92100             	cmp #ROWS
  2491  1b22 b007               	bcs .stat
  2492  1b24 20001c             	jsr drow
  2493  1b27 e68e               	inc vrow
  2494  1b29 80dc               	bra .row
  2495                          .stat:
  2496  1b2b a50c85cca50e85ce   	+LD32 top, rtop
  2497  1b33 a51485d0a51685d2   	+LD32 lcol, rlcol
  2498  1b3b 4ce71b             	jmp rfin
  2499                          
  2500                          ; after a drag: only the rows with text from plo to phi drawn again (all of the screen
  2501                          ; when it has moved since render, or wasn't drawn)
  2502                          	!zone prender
  2503                          prender:
  2504  1b3e a50ec5ced004a50c...	+CMP32 top, rtop
  2505  1b48 f003               	beq +
  2506  1b4a 4cce1a             	jmp render
  2507  1b4d a516c5d2d004a514...+	+CMP32 lcol, rlcol
  2508  1b57 f003               	beq +
  2509  1b59 4cce1a             	jmp render
  2510  1b5c 20e204             +	jsr mhide			; (its cell may be drawn again)
  2511  1b5f 648e               	stz vrow
  2512  1b61 64ca               	stz rowp
  2513  1b63 a20000             	ldx #0
  2514                          .r:
  2515  1b66 a58e               	lda vrow
  2516  1b68 c92100             	cmp #ROWS
  2517  1b6b 9003               	bcc +
  2518  1b6d 4ce71b             	jmp rfin
  2519  1b70 da                 +	phx
  2520  1b71 a6ca               	ldx rowp
  2521  1b73 bf00cd17           	lda E_ROWS,x			; the row's start,
  2522  1b77 8554               	sta t1
  2523  1b79 bf02cd17           	lda E_ROWS+2,x
  2524  1b7d 8556               	sta t1+2
  2525  1b7f bf04cd17           	lda E_ROWS+4,x			; and the next row's
  2526  1b83 8568               	sta t6
  2527  1b85 bf06cd17           	lda E_ROWS+6,x
  2528  1b89 856a               	sta t6+2
  2529  1b8b e8                 	inx
  2530  1b8c e8                 	inx
  2531  1b8d e8                 	inx
  2532  1b8e e8                 	inx
  2533  1b8f 86ca               	stx rowp
  2534  1b91 fa                 	plx
  2535  1b92 a5dac556d004a5d8...	+CMP32 phi, t1
  2536  1b9c b003               	bcs +
  2537  1b9e 4ce71b             	jmp rfin			; (this row and the rest are after it)
  2538  1ba1 a56ac5d6d004a568...+	+CMP32 t6, plo
  2539  1bab 902f               	bcc .s
  2540  1bad f02d               	beq .s
  2541  1baf 18a54465548548a5...	+PHYS t1, ptr
  2542  1bd5 6488               	stz eot
  2543  1bd7 20001c             	jsr drow
  2544  1bda 8006               	bra .n
  2545                          .s:
  2546  1bdc 8a                 	txa
  2547  1bdd 18                 	clc
  2548  1bde 69a000             	adc #COLS*2
  2549  1be1 aa                 	tax
  2550                          .n:
  2551  1be2 e68e               	inc vrow
  2552  1be4 4c661b             	jmp .r
  2553                          
  2554                          ; the status bar, the cursor and the mouse cursor (render, prender)
  2555                          	!zone rfin
  2556                          rfin:
  2557  1be7 20601d             	jsr status
  2558  1bea e220               	+A8
  2559  1bec a528               	lda col
  2560  1bee 38                 	sec
  2561  1bef e514               	sbc lcol
  2562  1bf1 8f14fc1b           	sta IO_CON_CURSORH
  2563  1bf5 a524               	lda row
  2564  1bf7 8f15fc1b           	sta IO_CON_CURSORV
  2565  1bfb c220               	+A16
  2566  1bfd 4cf704             	jmp mshow
  2567                          
  2568                          ; draw a row at X in the video memory (moved on to the next row): its text from t1 (ptr
  2569                          ; its address; both moved on to the next row's start). eot set: the text has ended
  2570                          	!zone drow
  2571                          drow:
  2572  1c00 648c               	stz vx				; the column on the screen
  2573  1c02 a588               	lda eot
  2574  1c04 f003               	beq +
  2575  1c06 4cd71c             	jmp .fill
  2576  1c09 a5148558a516855a   +	+LD32 lcol, t2			; the columns left of the screen
  2577                          .sk:
  2578  1c11 a558055a           	+ZERO32 t2
  2579  1c15 f040               	beq .ch
  2580  1c17 a556c506d004a554...	+CMP32 t1, len
  2581  1c21 b034               	bcs .ch
  2582  1c23 a748               	lda [ptr]
  2583  1c25 29ff00             	and #$00ff
  2584  1c28 c90d00             	cmp #13
  2585  1c2b f02a               	beq .ch
  2586  1c2d e648d002e64aa54a...	+NEXT ptr
  2587  1c47 e654d002e656       	+INC32 t1
  2588  1c4d a558d002c65ac658   	+DEC32 t2
  2589  1c55 80ba               	bra .sk
  2590                          .ch:
  2591  1c57 a58c               	lda vx
  2592  1c59 c95000             	cmp #COLS
  2593  1c5c 9003               	bcc +
  2594  1c5e 4cea1c             	jmp .long
  2595  1c61 a556c506d004a554...+	+CMP32 t1, len
  2596  1c6b 9003               	bcc +
  2597  1c6d 4cd21c             	jmp .eot
  2598  1c70 a57a               +	lda norm			; the block inverted
  2599  1c72 855c               	sta t3
  2600  1c74 a570               	lda blk
  2601  1c76 f01c               	beq .na
  2602  1c78 a556c51ed004a554...	+CMP32 t1, bks
  2603  1c82 9010               	bcc .na
  2604  1c84 a556c522d004a554...	+CMP32 t1, bke
  2605  1c8e b004               	bcs .na
  2606  1c90 a57c               	lda inv
  2607  1c92 855c               	sta t3
  2608                          .na:
  2609  1c94 a748               	lda [ptr]
  2610  1c96 29ff00             	and #$00ff
  2611  1c99 8560               	sta t4
  2612  1c9b e648d002e64aa54a...	+NEXT ptr
  2613  1cb5 e654d002e656       	+INC32 t1
  2614  1cbb a560               	lda t4
  2615  1cbd c90d00             	cmp #13
  2616  1cc0 f005               	beq .cr
  2617  1cc2 204a1d             	jsr .put
  2618  1cc5 8090               	bra .ch
  2619                          .cr:
  2620  1cc7 a572               	lda showcr			; a return: its symbol (character $0D)
  2621  1cc9 f00c               	beq .fill
  2622  1ccb a560               	lda t4
  2623  1ccd 204a1d             	jsr .put
  2624  1cd0 8005               	bra .fill
  2625                          .eot:
  2626  1cd2 a90100             	lda #1
  2627  1cd5 8588               	sta eot
  2628                          .fill:
  2629  1cd7 a57a               	lda norm
  2630  1cd9 855c               	sta t3
  2631                          .f:
  2632  1cdb a58c               	lda vx
  2633  1cdd c95000             	cmp #COLS
  2634  1ce0 b067               	bcs .next
  2635  1ce2 a92000             	lda #' '
  2636  1ce5 204a1d             	jsr .put
  2637  1ce8 80f1               	bra .f
  2638                          .long:					; the rest of the line is right of the screen
  2639  1cea a556c506d004a554...	+CMP32 t1, len
  2640  1cf4 b04e               	bcs .le
  2641  1cf6 a748               	lda [ptr]
  2642  1cf8 29ff00             	and #$00ff
  2643  1cfb c90d00             	cmp #13
  2644  1cfe f022               	beq .lc
  2645  1d00 e648d002e64aa54a...	+NEXT ptr
  2646  1d1a e654d002e656       	+INC32 t1
  2647  1d20 80c8               	bra .long
  2648                          .lc:
  2649  1d22 e648d002e64aa54a...	+NEXT ptr
  2650  1d3c e654d002e656       	+INC32 t1
  2651  1d42 8005               	bra .next
  2652                          .le:
  2653  1d44 a90100             	lda #1
  2654  1d47 8588               	sta eot
  2655                          .next:
  2656  1d49 60                 	rts
  2657                          .put:					; the character A in the color t3, at X
  2658  1d4a 29ff00             	and #$00ff
  2659  1d4d 8564               	sta t5
  2660  1d4f a55c               	lda t3
  2661  1d51 eb                 	xba
  2662  1d52 2900ff             	and #$ff00
  2663  1d55 0564               	ora t5
  2664  1d57 9f000018           	sta VID,x
  2665  1d5b e8                 	inx
  2666  1d5c e8                 	inx
  2667  1d5d e68c               	inc vx
  2668  1d5f 60                 	rts
  2669                          
  2670                          ; the status bar: a message, the ^O or ^Q menu, or where the cursor is
  2671                          	!zone status
  2672                          status:
  2673  1d60 a20000             	ldx #0				; X: where it is in E_SBUF
  2674  1d63 a5300532           	+ZERO32 msg
  2675  1d67 f00e               	beq .pf
  2676  1d69 a530854ca532854e   	+LD32 msg, ptr2
  2677  1d71 205b20             	jsr sstr
  2678  1d74 4c591e             	jmp .pad
  2679                          .pf:
  2680  1d77 a578               	lda pfx
  2681  1d79 f021               	beq .n
  2682  1d7b a9c41e854ca91e00...	+TXT omenu, ptr2
  2683  1d85 a578               	lda pfx
  2684  1d87 c94f00             	cmp #'O'
  2685  1d8a f00a               	beq .m
  2686  1d8c a9151f854ca91e00...	+TXT qmenu, ptr2
  2687                          .m:
  2688  1d96 205b20             	jsr sstr
  2689  1d99 4c591e             	jmp .pad
  2690                          .n:
  2691  1d9c a98b1e854ca91e00...	+TXT st_ln, ptr2
  2692  1da6 205b20             	jsr sstr
  2693  1da9 18a51065248550a5...	+ADD32 topln, row, t0
  2694  1db6 e650d002e652       	+INC32 t0
  2695  1dbc 208720             	jsr sdec
  2696  1dbf a9911e854ca91e00...	+TXT st_co, ptr2
  2697  1dc9 205b20             	jsr sstr
  2698  1dcc a5288550a52a8552   	+LD32 col, t0
  2699  1dd4 e650d002e652       	+INC32 t0
  2700  1dda 208720             	jsr sdec
  2701  1ddd a9981e854ca91e00...	+TXT st_le, ptr2
  2702  1de7 205b20             	jsr sstr
  2703  1dea a5048550a5068552   	+LD32 len, t0
  2704  1df2 208720             	jsr sdec
  2705  1df5 a99f1e854ca91e00...	+TXT st_fr, ptr2
  2706  1dff 205b20             	jsr sstr
  2707  1e02 38a500e5048550a5...	+SUB32 size, len, t0
  2708  1e0f a550d002c652c650   	+DEC32 t0
  2709  1e17 208720             	jsr sdec
  2710  1e1a a9a71e854ca91e00...	+TXT st_in, ptr2
  2711  1e24 a574               	lda ins
  2712  1e26 d00a               	bne .i
  2713  1e28 a9ad1e854ca91e00...	+TXT st_ov, ptr2
  2714                          .i:
  2715  1e32 205b20             	jsr sstr
  2716  1e35 a572               	lda showcr
  2717  1e37 f00d               	beq .nc
  2718  1e39 a9b31e854ca91e00...	+TXT st_cr, ptr2
  2719  1e43 205b20             	jsr sstr
  2720                          .nc:
  2721  1e46 a94500             	lda #69
  2722  1e49 207220             	jsr spad
  2723  1e4c a9b81e854ca91e00...	+TXT st_mn, ptr2
  2724  1e56 205b20             	jsr sstr
  2725                          .pad:
  2726  1e59 a95000             	lda #COLS
  2727  1e5c 207220             	jsr spad
  2728                          ; put the 80 characters of E_SBUF on the status row
  2729                          srow:
  2730  1e5f a9e0ca             	lda #E_SBUF & $ffff
  2731  1e62 854c               	sta ptr2
  2732  1e64 a91700             	lda #E_SBUF >> 16
  2733  1e67 854e               	sta ptr2+2
  2734  1e69 a57c               	lda inv
  2735  1e6b eb                 	xba
  2736  1e6c 2900ff             	and #$ff00
  2737  1e6f 8568               	sta t6
  2738  1e71 a00000             	ldy #0
  2739  1e74 a2a014             	ldx #ROWS*COLS*2
  2740  1e77 b74c               -	lda [ptr2],y
  2741  1e79 29ff00             	and #$00ff
  2742  1e7c 0568               	ora t6
  2743  1e7e 9f000018           	sta VID,x
  2744  1e82 e8                 	inx
  2745  1e83 e8                 	inx
  2746  1e84 c8                 	iny
  2747  1e85 c05000             	cpy #COLS
  2748  1e88 90ed               	bcc -
  2749  1e8a 60                 	rts
  2750                          
  2751                          st_ln:
  2752  1e8b 4c696e652000       	!tx "Line ",0
  2753                          st_co:
  2754  1e91 2020436f6c2000     	!tx "  Col ",0
  2755                          st_le:
  2756  1e98 20204c656e2000     	!tx "  Len ",0
  2757                          st_fr:
  2758  1e9f 2020467265652000   	!tx "  Free ",0
  2759                          st_in:
  2760  1ea7 2020496e7300       	!tx "  Ins",0
  2761                          st_ov:
  2762  1ead 20204f767200       	!tx "  Ovr",0
  2763                          st_cr:
  2764  1eb3 2020435200         	!tx "  CR",0
  2765                          st_mn:
  2766  1eb8 5e4f205e51206d65...	!tx "^O ^Q menus",0
  2767                          omenu:
  2768  1ec4 5e4f20422f4b2062...	!tx "^O B/K block H hide C copy V move Y del R read L load S save W write D CR X exit",0
  2769                          qmenu:
  2770  1f15 5e51205320737461...	!tx "^Q S start of line D end of line R top C bottom Y delete to end F find",0
  2771                          s_find:
  2772  1f5c 46696e643a2000     	!tx "Find: ",0
  2773                          s_read:
  2774  1f63 526561642066696c...	!tx "Read file: ",0
  2775                          s_save:
  2776  1f6f 536176652061733a...	!tx "Save as: ",0
  2777                          s_load:
  2778  1f79 4c6f61642066696c...	!tx "Load file: ",0
  2779                          s_lchg:
  2780  1f85 5468652074657874...	!tx "The text has changes that haven't been saved. Load anyway (Y/N)? ",0
  2781                          s_xchg:
  2782  1fc7 5361766520746865...	!tx "Save the changes (Y/N, Esc goes on editing)? ",0
  2783                          m_new:
  2784  1ff5 4e65772066696c65...	!tx "New file",0
  2785                          s_write:
  2786  1ffe 5772697465207468...	!tx "Write the block to: ",0
  2787                          s_err:
  2788  2013 4572726f72202400   	!tx "Error $",0
  2789                          m_nf:
  2790  201b 4e6f7420666f756e...	!tx "Not found",0
  2791                          m_noblk:
  2792  2025 4e6f20626c6f636b...	!tx "No block",0
  2793                          m_inblk:
  2794  202e 5468652063757273...	!tx "The cursor is in the block",0
  2795                          m_full:
  2796  2049 4275666665722066...	!tx "Buffer full",0
  2797                          m_saved:
  2798  2055 536176656400       	!tx "Saved",0
  2799                          
  2800                          ; the zero terminated string at ptr2 to E_SBUF at X (X moves on). Changes Y
  2801                          sstr:
  2802  205b a00000             	ldy #0
  2803  205e b74c               -	lda [ptr2],y
  2804  2060 29ff00             	and #$00ff
  2805  2063 f00c               	beq +
  2806  2065 e220               	+A8
  2807  2067 9fe0ca17           	sta E_SBUF,x
  2808  206b c220               	+A16
  2809  206d e8                 	inx
  2810  206e c8                 	iny
  2811  206f 80ed               	bra -
  2812  2071 60                 +	rts
  2813                          
  2814                          ; spaces to E_SBUF up to column A (X moves on)
  2815                          spad:
  2816  2072 8564               	sta t5
  2817  2074 e464               -	cpx t5
  2818  2076 b00e               	bcs +
  2819  2078 a92000             	lda #' '
  2820  207b e220               	+A8
  2821  207d 9fe0ca17           	sta E_SBUF,x
  2822  2081 c220               	+A16
  2823  2083 e8                 	inx
  2824  2084 80ee               	bra -
  2825  2086 60                 +	rts
  2826                          
  2827                          ; t0 (unsigned) in decimal to E_SBUF at X (X moves on). Changes t0, t4, t5, Y
  2828                          	!zone sdec
  2829                          sdec:
  2830  2087 6464               	stz t5				; a digit was put
  2831  2089 a00000             	ldy #0
  2832                          .l:
  2833  208c c02400             	cpy #36
  2834  208f f044               	beq .one
  2835  2091 a93000             	lda #'0'
  2836  2094 8560               	sta t4
  2837                          .s:
  2838  2096 a552               	lda t0+2
  2839  2098 d9e720             	cmp pow10+2,y
  2840  209b d005               	bne +
  2841  209d a550               	lda t0
  2842  209f d9e520             	cmp pow10,y
  2843  20a2 9013               +	bcc .d
  2844  20a4 38                 	sec
  2845  20a5 a550               	lda t0
  2846  20a7 f9e520             	sbc pow10,y
  2847  20aa 8550               	sta t0
  2848  20ac a552               	lda t0+2
  2849  20ae f9e720             	sbc pow10+2,y
  2850  20b1 8552               	sta t0+2
  2851  20b3 e660               	inc t4
  2852  20b5 80df               	bra .s
  2853                          .d:
  2854  20b7 a560               	lda t4
  2855  20b9 c93000             	cmp #'0'
  2856  20bc d004               	bne .p
  2857  20be a564               	lda t5
  2858  20c0 f00d               	beq .n
  2859                          .p:
  2860  20c2 e664               	inc t5
  2861  20c4 a560               	lda t4
  2862  20c6 e220               	+A8
  2863  20c8 9fe0ca17           	sta E_SBUF,x
  2864  20cc c220               	+A16
  2865  20ce e8                 	inx
  2866                          .n:
  2867  20cf c8                 	iny
  2868  20d0 c8                 	iny
  2869  20d1 c8                 	iny
  2870  20d2 c8                 	iny
  2871  20d3 80b7               	bra .l
  2872                          .one:
  2873  20d5 a550               	lda t0
  2874  20d7 18                 	clc
  2875  20d8 693000             	adc #'0'
  2876  20db e220               	+A8
  2877  20dd 9fe0ca17           	sta E_SBUF,x
  2878  20e1 c220               	+A16
  2879  20e3 e8                 	inx
  2880  20e4 60                 	rts
  2881                          pow10:
  2882  20e5 00ca9a3b00e1f505...	!32 1000000000, 100000000, 10000000, 1000000, 100000, 10000, 1000, 100, 10
  2883                          
  2884                          ; ask for a line in the status bar: prmt = the prompt (in this bank), pin = the counted
  2885                          ; string to edit (up to 64 characters; it starts as it is). Return takes it (carry clear),
  2886                          ; Escape doesn't (carry set). Delete and the left arrow rub out
  2887                          	!zone prompt
  2888                          prompt:
  2889                          .draw:
  2890  2109 a20000             	ldx #0
  2891  210c a590               	lda prmt
  2892  210e 854c               	sta ptr2
  2893  2110 a91e00             	lda #EDB
  2894  2113 854e               	sta ptr2+2
  2895  2115 205b20             	jsr sstr
  2896  2118 a794               	lda [pin]
  2897  211a 29ff00             	and #$00ff
  2898  211d 8564               	sta t5
  2899  211f a00100             	ldy #1
  2900                          .cl:
  2901  2122 a564               	lda t5
  2902  2124 f010               	beq .ce
  2903  2126 b794               	lda [pin],y
  2904  2128 e220               	+A8
  2905  212a 9fe0ca17           	sta E_SBUF,x
  2906  212e c220               	+A16
  2907  2130 e8                 	inx
  2908  2131 c8                 	iny
  2909  2132 c664               	dec t5
  2910  2134 80ec               	bra .cl
  2911                          .ce:
  2912  2136 868c               	stx vx				; the cursor
  2913  2138 a95000             	lda #COLS
  2914  213b 207220             	jsr spad
  2915  213e 205f1e             	jsr srow
  2916  2141 e220               	+A8
  2917  2143 a58c               	lda vx
  2918  2145 8f14fc1b           	sta IO_CON_CURSORH
  2919  2149 a921               	lda #ROWS
  2920  214b 8f15fc1b           	sta IO_CON_CURSORV
  2921  214f c220               	+A16
  2922  2151 204103             	jsr getkey
  2923  2154 c90d00             	cmp #13
  2924  2157 f042               	beq .ok
  2925  2159 c91b00             	cmp #$1b
  2926  215c f03f               	beq .can
  2927  215e c90800             	cmp #8
  2928  2161 f024               	beq .bs
  2929  2163 c97f00             	cmp #$7f
  2930  2166 f01f               	beq .bs
  2931  2168 c92000             	cmp #$20
  2932  216b 909c               	bcc .draw
  2933  216d a794               	lda [pin]
  2934  216f 29ff00             	and #$00ff
  2935  2172 c94000             	cmp #64
  2936  2175 b092               	bcs .draw
  2937  2177 1a                 	inc
  2938  2178 a8                 	tay
  2939  2179 e220               	+A8
  2940  217b a58a               	lda key
  2941  217d 9794               	sta [pin],y
  2942  217f 98                 	tya
  2943  2180 8794               	sta [pin]
  2944  2182 c220               	+A16
  2945  2184 4c0921             	jmp .draw
  2946                          .bs:
  2947  2187 a794               	lda [pin]
  2948  2189 29ff00             	and #$00ff
  2949  218c d003               	bne +
  2950  218e 4c0921             	jmp .draw
  2951  2191 3a                 +	dec
  2952  2192 e220               	+A8
  2953  2194 8794               	sta [pin]
  2954  2196 c220               	+A16
  2955  2198 4c0921             	jmp .draw
  2956                          .ok:
  2957  219b 18                 	clc
  2958  219c 60                 	rts
  2959                          .can:
  2960  219d 38                 	sec
  2961  219e 60                 	rts
  2962                          
  2963                          edend
  2964                          !if edend > $10000 {
  2965                          	!error "the editor doesn't fit in bank $1E"
  2966                          }
