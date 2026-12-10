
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
    12                          ; The text is lines ending with a return ($0D), then a zero byte. A, X, Y, P, D, DB and the
    13                          ; emulation flag come back as they were. In emulation mode the stack must have room under
    14                          ; it (S at least $0180): the editor and the MLI it calls run on the caller's stack.
    15                          ;
    16                          ; Inside: native mode, A/X/Y 16 bits wide at every JSR/RTS, D = EDP (its direct page), DB =
    17                          ; this bank (constant tables are read with absolute addressing). Positions in the text are
    18                          ; 32 bit offsets from the buffer's start; the buffer is reached through long pointers. It's
    19                          ; a gap buffer while the editor runs, as the 68000's (edit68.s): the text before the gap
    20                          ; at the start, the text after it at the end; edits move the gap to where they are, reads
    21                          ; step over it, and at the end the text is joined up again with a zero after it.
    22                          ;
    23                          ; RAM: $000E00-$000EFF (the direct page), $17B000-$17CFFF (as the 68000's: the I/O buffer,
    24                          ; the saved screen, names, the status bar, the MLI table)
    25                          
    26                          	!to "edit816.bin", plain
    27                          	!cpu 65816
    28                          
    29                          EDBASE		= $1e0000
    30                          EDB		= $1e			; this bank
    31                          EDP		= $0e00			; the direct page
    32                          
    33                          IO_KEYQ_SIZE	= $1bfc00
    34                          IO_KEYQ_WAITING	= $1bfc01
    35                          IO_KEYQ_DEQUEUE	= $1bfc02
    36                          IO_CON_COLOR	= $1bfc11
    37                          IO_CON_CURSORH	= $1bfc14
    38                          IO_CON_CURSORV	= $1bfc15
    39                          IO_CON_CURSOR	= $1bfc16
    40                          IO_VIDMODE	= $1bfc20
    41                          VID		= $180000
    42                          COLS		= 80
    43                          ROWS		= 33			; text rows (the status bar is row 33)
    44                          SCRBYTES	= 80*34*2
    45                          CHUNK		= $8000			; READ and WRITE this much at a time
    46                          
    47                          ; RAM (bank $17)
    48                          E_IOBUF		= $17b000		; OPEN's I/O buffer (1024)
    49                          E_SCR		= $17b400		; the screen as it was (5440)
    50                          E_FNAME		= $17ca00		; the file name (counted)
    51                          E_FIND		= $17ca48		; the text to find (counted)
    52                          E_INP		= $17ca90		; a prompt's input (counted)
    53                          E_SBUF		= $17cae0		; the status bar being built (80)
    54                          E_MBUF		= $17cb40		; a message being built (48)
    55                          E_PARM		= $17cb80		; an MLI parameter table (32)
    56                          
    57                          ; ---------------------------------------------------------------- direct page
    58                          ; 32 bit: positions and counts
    59                          size		= $00			; the buffer's size
    60                          len		= $04			; the text's length
    61                          cur		= $08			; the cursor
    62                          top		= $0c			; the start of the line at the top of the screen
    63                          topln		= $10			; its line number (0 = the first)
    64                          lcol		= $14			; the column at the left of the screen
    65                          goal		= $18			; the column up and down try to keep
    66                          bks		= $1c			; the block: its start,
    67                          bke		= $20			; and its end (shown if blk and bks < bke)
    68                          row		= $24			; the cursor's row on the screen (visible)
    69                          col		= $28			; its column in the line (visible)
    70                          tbl		= $2c			; the caller's table (long pointer)
    71                          msg		= $30			; a message for the status bar (long pointer, 0 = none)
    72                          ref		= $34			; a file's ref_num (0 = none open)
    73                          n		= $38			; READ/WRITE: the bytes to move,
    74                          got		= $3c			; and those moved so far
    75                          wpos		= $40			; WRITE: where from
    76                          buf		= $44			; the buffer (long pointer)
    77                          ptr		= $48			; long pointers
    78                          ptr2		= $4c
    79                          t0		= $50			; scratch: any JSR can change these
    80                          t1		= $54
    81                          t2		= $58
    82                          t3		= $5c
    83                          t4		= $60
    84                          t5		= $64
    85                          t6		= $68
    86                          ; 16 bit
    87                          ssave		= $6c			; S at the start (k_exit)
    88                          ecall		= $6e			; 1: the caller was in emulation mode
    89                          blk		= $70			; the block is shown
    90                          showcr		= $72			; returns are shown
    91                          ins		= $74			; insert (else overwrite)
    92                          vert		= $76			; the last command moved up or down (keeps goal)
    93                          pfx		= $78			; ^O or ^Q waiting for its letter ('O', 'Q'), else 0
    94                          norm		= $7a			; the text color,
    95                          inv		= $7c			; and inverted
    96                          mode		= $7e			; the screen as it was: the video mode,
    97                          color		= $80			; the color,
    98                          cursh		= $82			; the cursor
    99                          cursv		= $84
   100                          cflag		= $86
   101                          eot		= $88			; render: past the end of the text
   102                          key		= $8a			; the key
   103                          vx		= $8c			; render: the column; prompt: the cursor
   104                          vrow		= $8e			; render: the row
   105                          prmt		= $90			; prompt: its text (in this bank)
   106                          pin		= $94			; prompt: the counted string (long pointer)
   107                          ; 32 bit: the gap (the buffer is a gap buffer: see edit68.s)
   108                          gs		= $98			; where it is in the text,
   109                          gl		= $9c			; its length (size - 1 - len),
   110                          gsa		= $a0			; its address,
   111                          gea		= $a4			; and the address of the text after it
   112                          
   113                          ; ---------------------------------------------------------------- macros
   114                          
   115                          !macro A8 {
   116                          	sep #$20
   117                          	!as
   118                          }
   119                          !macro A16 {
   120                          	rep #$20
   121                          	!al
   122                          }
   123                          !macro CLR32 .r {			; r = 0
   124                          	stz .r
   125                          	stz .r+2
   126                          }
   127                          !macro LD32 .s, .r {			; r = s
   128                          	lda .s
   129                          	sta .r
   130                          	lda .s+2
   131                          	sta .r+2
   132                          }
   133                          !macro ADD32 .a, .b, .r {		; r = a + b
   134                          	clc
   135                          	lda .a
   136                          	adc .b
   137                          	sta .r
   138                          	lda .a+2
   139                          	adc .b+2
   140                          	sta .r+2
   141                          }
   142                          !macro SUB32 .a, .b, .r {		; r = a - b (carry clear if it borrowed)
   143                          	sec
   144                          	lda .a
   145                          	sbc .b
   146                          	sta .r
   147                          	lda .a+2
   148                          	sbc .b+2
   149                          	sta .r+2
   150                          }
   151                          !macro CMP32 .a, .b {			; a vs b, unsigned: carry set if a >= b, Z if equal
   152                          	lda .a+2
   153                          	cmp .b+2
   154                          	bne +
   155                          	lda .a
   156                          	cmp .b
   157                          +
   158                          }
   159                          !macro INC32 .r {
   160                          	inc .r
   161                          	bne +
   162                          	inc .r+2
   163                          +
   164                          }
   165                          !macro DEC32 .r {
   166                          	lda .r
   167                          	bne +
   168                          	dec .r+2
   169                          +	dec .r
   170                          }
   171                          !macro ZERO32 .r {			; Z set if r = 0
   172                          	lda .r
   173                          	ora .r+2
   174                          }
   175                          !macro PTRAT .o, .p {			; p = buf + o
   176                          	+ADD32 buf, .o, .p
   177                          }
   178                          !macro PHYS .o, .p {			; p = the address of the text's byte o (past the gap if
   179                          	+ADD32 buf, .o, .p		; it's after it)
   180                          	+CMP32 .o, gs
   181                          	bcc +
   182                          	+ADD32 .p, gl, .p
   183                          +
   184                          }
   185                          !macro NEXT .p {			; p on to the next byte of the text (over the gap)
   186                          	+INC32 .p
   187                          	+CMP32 .p, gsa
   188                          	bne +
   189                          	+LD32 gea, .p
   190                          +
   191                          }
   192                          !macro PREV .p {			; p back to the byte before (over the gap)
   193                          	+CMP32 .p, gea
   194                          	bne +
   195                          	+LD32 gsa, .p
   196                          +
   197                          	+DEC32 .p
   198                          }
   199                          !macro MSG .s {				; show message s (a label in this bank)
   200                          	lda #.s
   201                          	sta msg
   202                          	lda #EDB
   203                          	sta msg+2
   204                          }
   205                          !macro TXT .s, .p {			; long pointer p = label s in this bank
   206                          	lda #.s
   207                          	sta .p
   208                          	lda #EDB
   209                          	sta .p+2
   210                          }
   211                          !macro MLI .c {				; the MLI call c with the table at E_PARM -> A = the error,
   212                          	jsl $001010			; Z set if none
   213                          	!byte .c
   214                          	!24 E_PARM
   215                          	and #$00ff
   216                          }
   217                          !macro PUT24 .off, .s {			; the 24 bit s to E_PARM+off (A 16 bits)
   218                          	lda .s
   219                          	sta E_PARM+.off
   220                          	+A8
   221                          	lda .s+2
   222                          	sta E_PARM+.off+2
   223                          	+A16
   224                          }
   225                          !macro PUTB .off, .v {			; the byte v to E_PARM+off (A 16 bits)
   226                          	+A8
   227                          	lda #.v
   228                          	sta E_PARM+.off
   229                          	+A16
   230                          }
   231                          
   232                          ; ---------------------------------------------------------------- the header
   233                          
   234                          	* = $0000
   235                          	!al
   236                          	!rl
   237                          
   238  0000 4c1600             	jmp editor			; +0 the editor
   239  0003 0000000000         	!byte 0,0,0,0,0			; +3
   240  0008 494d4c4544495452   	!tx "IMLEDITR"			; +8
   241  0010 00001e00           	!32 EDBASE			; +16 where this was assembled for
   242  0014 0001               	!word $0100			; +20 version
   243                          
   244                          ; ---------------------------------------------------------------- start and end
   245                          
   246                          	!zone editor
   247                          editor:
   248  0016 08                 	php				; the caller's P
   249  0017 18                 	clc
   250  0018 fb                 	xce				; native (carry: the caller's E)
   251  0019 c230               	rep #$30
   252                          	!al
   253                          	!rl
   254  001b 48                 	pha
   255  001c da                 	phx
   256  001d 5a                 	phy
   257  001e 8b                 	phb
   258  001f 0b                 	phd
   259  0020 a9000e             	lda #EDP			; (C is kept)
   260  0023 5b                 	tcd
   261  0024 a90000             	lda #0
   262  0027 2a                 	rol
   263  0028 856e               	sta ecall
   264  002a 4b                 	phk
   265  002b ab                 	plb
   266                          	; the stack: 1 D, 3 B, 4 Y, 6 X, 8 A, 10 P, 11 the return address (3)
   267  002c a30b               	lda 11,s			; the table: the 3 bytes after the JSL
   268  002e 8550               	sta t0
   269  0030 a30d               	lda 13,s
   270  0032 29ff00             	and #$00ff
   271  0035 8552               	sta t0+2
   272  0037 a00100             	ldy #1
   273  003a b750               	lda [t0],y
   274  003c 852c               	sta tbl
   275  003e a00300             	ldy #3
   276  0041 b750               	lda [t0],y
   277  0043 29ff00             	and #$00ff
   278  0046 852e               	sta tbl+2
   279  0048 a30b               	lda 11,s			; return past them
   280  004a 18                 	clc
   281  004b 690300             	adc #3
   282  004e 830b               	sta 11,s
   283  0050 3b                 	tsc
   284  0051 856c               	sta ssave
   285  0053 a00000             	ldy #0				; the buffer
   286  0056 b72c               	lda [tbl],y
   287  0058 8544               	sta buf
   288  005a a00200             	ldy #2
   289  005d b72c               	lda [tbl],y
   290  005f 29ff00             	and #$00ff
   291  0062 8546               	sta buf+2
   292  0064 a00300             	ldy #3				; its size
   293  0067 b72c               	lda [tbl],y
   294  0069 8500               	sta size
   295  006b a00500             	ldy #5
   296  006e b72c               	lda [tbl],y
   297  0070 29ff00             	and #$00ff
   298  0073 8502               	sta size+2
   299  0075 a5000502           	+ZERO32 size
   300  0079 d014               	bne .go
   301  007b a00600             	ldy #6				; no room at all: a length of 0
   302  007e a90000             	lda #0
   303  0081 972c               	sta [tbl],y
   304  0083 e220               	+A8
   305  0085 a00800             	ldy #8
   306  0088 972c               	sta [tbl],y
   307  008a c220               	+A16
   308  008c 4c5902             	jmp edret
   309                          .go:
   310  008f a5008554a5028556   	+LD32 size, t1			; the longest text
   311  0097 a554d002c656c654   	+DEC32 t1
   312  009f 64506452           	+CLR32 t0
   313  00a3 a5448548a546854a   	+LD32 buf, ptr
   314                          .z:
   315  00ab a552c556d004a550...	+CMP32 t0, t1
   316  00b5 b015               	bcs .cut
   317  00b7 a748               	lda [ptr]
   318  00b9 29ff00             	and #$00ff
   319  00bc f016               	beq .len
   320  00be e648d002e64a       	+INC32 ptr
   321  00c4 e650d002e652       	+INC32 t0
   322  00ca 80df               	bra .z
   323                          .cut:
   324  00cc e220               	+A8				; (no zero: it ends where the buffer does)
   325  00ce a900               	lda #0
   326  00d0 8748               	sta [ptr]
   327  00d2 c220               	+A16
   328                          .len:
   329  00d4 a5508504a5528506   	+LD32 t0, len
   330  00dc a5048598a506859a   	+LD32 len, gs			; the gap: after the text
   331  00e4 38a500e504859ca5...	+SUB32 size, len, gl
   332  00f1 a59cd002c69ec69c   	+DEC32 gl
   333  00f9 201914             	jsr setga
   334  00fc 6408640a           	+CLR32 cur
   335  0100 640c640e           	+CLR32 top
   336  0104 64106412           	+CLR32 topln
   337  0108 64146416           	+CLR32 lcol
   338  010c 6418641a           	+CLR32 goal
   339  0110 641c641e           	+CLR32 bks
   340  0114 64206422           	+CLR32 bke
   341  0118 64306432           	+CLR32 msg
   342  011c 64346436           	+CLR32 ref
   343  0120 6470               	stz blk
   344  0122 a90100             	lda #1
   345  0125 8572               	sta showcr
   346  0127 8574               	sta ins
   347  0129 6478               	stz pfx
   348  012b e220               	+A8
   349  012d a900               	lda #0
   350  012f 8f00ca17           	sta E_FNAME
   351  0133 8f48ca17           	sta E_FIND
   352                          	; keep the screen
   353  0137 af20fc1b           	lda IO_VIDMODE
   354  013b 857e               	sta mode
   355  013d af11fc1b           	lda IO_CON_COLOR
   356  0141 8580               	sta color
   357  0143 af14fc1b           	lda IO_CON_CURSORH
   358  0147 8582               	sta cursh
   359  0149 af15fc1b           	lda IO_CON_CURSORV
   360  014d 8584               	sta cursv
   361  014f af16fc1b           	lda IO_CON_CURSOR
   362  0153 8586               	sta cflag
   363  0155 647f               	stz mode+1
   364  0157 6481               	stz color+1
   365  0159 6483               	stz cursh+1
   366  015b 6485               	stz cursv+1
   367  015d 6487               	stz cflag+1
   368  015f c220               	+A16
   369  0161 a20000             	ldx #0
   370                          .sv:
   371  0164 bf000018           	lda VID,x
   372  0168 9f00b417           	sta E_SCR,x
   373  016c e8                 	inx
   374  016d e8                 	inx
   375  016e e04015             	cpx #SCRBYTES
   376  0171 90f1               	bcc .sv
   377  0173 a580               	lda color			; the text in the console's color (white on black if it
   378  0175 290f00             	and #$000f			; has the same color for both)
   379  0178 8550               	sta t0
   380  017a a580               	lda color
   381  017c 4a                 	lsr
   382  017d 4a                 	lsr
   383  017e 4a                 	lsr
   384  017f 4a                 	lsr
   385  0180 c550               	cmp t0
   386  0182 d005               	bne .c0
   387  0184 a90f00             	lda #$0f
   388  0187 8005               	bra .c
   389                          .c0:
   390  0189 a580               	lda color
   391  018b 29ff00             	and #$00ff
   392                          .c:
   393  018e 857a               	sta norm
   394  0190 0a                 	asl				; the nibbles swapped
   395  0191 0a                 	asl
   396  0192 0a                 	asl
   397  0193 0a                 	asl
   398  0194 8550               	sta t0
   399  0196 a57a               	lda norm
   400  0198 4a                 	lsr
   401  0199 4a                 	lsr
   402  019a 4a                 	lsr
   403  019b 4a                 	lsr
   404  019c 0550               	ora t0
   405  019e 29ff00             	and #$00ff
   406  01a1 857c               	sta inv
   407  01a3 e220               	+A8
   408  01a5 a909               	lda #9
   409  01a7 8f20fc1b           	sta IO_VIDMODE
   410  01ab a980               	lda #$80
   411  01ad 8f16fc1b           	sta IO_CON_CURSOR
   412  01b1 c220               	+A16
   413                          
   414                          ; the main loop: show the text (unless more keys are waiting), then do a key
   415                          .main:
   416  01b3 20d315             	jsr visible
   417  01b6 e220               	+A8
   418  01b8 af00fc1b           	lda IO_KEYQ_SIZE
   419  01bc c220               	+A16
   420  01be 29ff00             	and #$00ff
   421  01c1 d003               	bne .k
   422  01c3 20d016             	jsr render
   423                          .k:
   424  01c6 206402             	jsr getkey
   425  01c9 64306432           	+CLR32 msg
   426  01cd 6476               	stz vert
   427  01cf 209202             	jsr command
   428  01d2 a576               	lda vert
   429  01d4 d0dd               	bne .main
   430  01d6 a5088550a50a8552   	+LD32 cur, t0			; anything but up and down: the column to keep
   431  01de 206c12             	jsr linestart
   432  01e1 38a508e5508518a5...	+SUB32 cur, t0, goal
   433  01ee 80c3               	bra .main
   434                          
   435                          ; ^O X: the end. The screen as it was, the length in the table
   436                          k_exit:
   437  01f0 a56c               	lda ssave
   438  01f2 1b                 	tcs
   439  01f3 a20000             	ldx #0
   440                          .l:
   441  01f6 bf00b417           	lda E_SCR,x
   442  01fa 9f000018           	sta VID,x
   443  01fe e8                 	inx
   444  01ff e8                 	inx
   445  0200 e04015             	cpx #SCRBYTES
   446  0203 90f1               	bcc .l
   447  0205 e220               	+A8
   448  0207 a57e               	lda mode
   449  0209 8f20fc1b           	sta IO_VIDMODE
   450  020d a580               	lda color
   451  020f 8f11fc1b           	sta IO_CON_COLOR
   452  0213 a582               	lda cursh
   453  0215 8f14fc1b           	sta IO_CON_CURSORH
   454  0219 a584               	lda cursv
   455  021b 8f15fc1b           	sta IO_CON_CURSORV
   456  021f a586               	lda cflag
   457  0221 8f16fc1b           	sta IO_CON_CURSOR
   458  0225 c220               	+A16
   459  0227 a5048550a5068552   	+LD32 len, t0			; the text joined up again, and a zero after it
   460  022f 205b13             	jsr gapto
   461  0232 18a54465048548a5...	+PTRAT len, ptr
   462  023f e220               	+A8
   463  0241 a900               	lda #0
   464  0243 8748               	sta [ptr]
   465  0245 c220               	+A16
   466  0247 a00600             	ldy #6
   467  024a a504               	lda len
   468  024c 972c               	sta [tbl],y
   469  024e e220               	+A8
   470  0250 a00800             	ldy #8
   471  0253 a506               	lda len+2
   472  0255 972c               	sta [tbl],y
   473  0257 c220               	+A16
   474                          edret:
   475  0259 a56e               	lda ecall
   476  025b 4a                 	lsr				; C: back to emulation mode?
   477  025c 2b                 	pld
   478  025d ab                 	plb
   479  025e 7a                 	ply
   480  025f fa                 	plx
   481  0260 68                 	pla
   482  0261 fb                 	xce
   483  0262 28                 	plp
   484  0263 6b                 	rtl
   485                          
   486                          ; wait for a key -> key (and A)
   487                          getkey:
   488  0264 e220               	+A8
   489  0266 af00fc1b           -	lda IO_KEYQ_SIZE
   490  026a f0fa               	beq -
   491  026c af01fc1b           	lda IO_KEYQ_WAITING
   492  0270 8f02fc1b           	sta IO_KEYQ_DEQUEUE
   493  0274 c220               	+A16
   494  0276 29ff00             	and #$00ff
   495  0279 858a               	sta key
   496  027b 60                 	rts
   497                          
   498                          ; ---------------------------------------------------------------- the keys
   499                          
   500                          ; is key in the table at X (in this bank)? carry set if so (X at its entry)
   501                          find:
   502  027c bd0000             -	lda+2 $0000,x
   503  027f c9ffff             	cmp #$ffff
   504  0282 f00a               	beq +
   505  0284 c58a               	cmp key
   506  0286 f008               	beq ++
   507  0288 e8                 	inx
   508  0289 e8                 	inx
   509  028a e8                 	inx
   510  028b e8                 	inx
   511  028c 80ee               	bra -
   512  028e 18                 +	clc
   513  028f 60                 	rts
   514  0290 38                 ++	sec
   515  0291 60                 	rts
   516                          
   517                          ; do the key
   518                          	!zone command
   519                          command:
   520  0292 a2a802             	ldx #keytab
   521  0295 207c02             	jsr find
   522  0298 9003               	bcc .ch
   523  029a 7c0200             	jmp ($0002,x)
   524                          .ch:
   525  029d a58a               	lda key				; other control keys do nothing
   526  029f c92000             	cmp #$20
   527  02a2 9003               	bcc .r
   528  02a4 4c2d07             	jmp typechar
   529                          .r:
   530  02a7 60                 	rts
   531                          
   532                          keytab:
   533  02a8 09009e03           	!word $09, k_up			; up arrow (^I)
   534  02ac 05009e03           	!word $05, k_up			; ^E
   535  02b0 0a000604           	!word $0a, k_down		; down arrow (^J)
   536  02b4 18000604           	!word $18, k_down		; ^X
   537  02b8 08006a04           	!word $08, k_left		; left arrow (^H)
   538  02bc 13006a04           	!word $13, k_left		; ^S
   539  02c0 0b007904           	!word $0b, k_right		; right arrow (^K)
   540  02c4 04007904           	!word $04, k_right		; ^D
   541  02c8 01003d05           	!word $01, k_wleft		; ^A
   542  02cc 06008c04           	!word $06, k_wright		; ^F
   543  02d0 12000706           	!word $12, k_pgup		; ^R
   544  02d4 03003d06           	!word $03, k_pgdn		; ^C
   545  02d8 17008506           	!word $17, k_scrup		; ^W
   546  02dc 1a00bf06           	!word $1a, k_scrdn		; ^Z
   547  02e0 0700e307           	!word $07, k_delc		; ^G
   548  02e4 7f000208           	!word $7f, k_bs			; Delete
   549  02e8 14002308           	!word $14, k_delw		; ^T
   550  02ec 1900fe08           	!word $19, k_dell		; ^Y
   551  02f0 16006909           	!word $16, k_ins		; ^V
   552  02f4 0e00b607           	!word $0e, k_split		; ^N
   553  02f8 0d00af07           	!word $0d, k_enter		; Return
   554  02fc 0c00a209           	!word $0c, k_again		; ^L
   555  0300 11005203           	!word $11, k_quick		; ^Q
   556  0304 0f005c03           	!word $0f, k_block		; ^O
   557  0308 ffff               	!word $ffff
   558                          qtab:
   559  030a 5300f706           	!word 'S', k_home
   560  030e 44000b07           	!word 'D', k_end
   561  0312 52001f07           	!word 'R', k_top
   562  0316 43002407           	!word 'C', k_bot
   563  031a 59004609           	!word 'Y', k_dele
   564  031e 46007909           	!word 'F', k_find
   565  0322 ffff               	!word $ffff
   566                          otab:
   567  0324 42006f0a           	!word 'B', k_bb
   568  0328 4b007d0a           	!word 'K', k_bk
   569  032c 48008b0a           	!word 'H', k_bh
   570  0330 4300ca0a           	!word 'C', k_bc
   571  0334 56007b0b           	!word 'V', k_bv
   572  0338 59004c0c           	!word 'Y', k_by
   573  033c 5200f70c           	!word 'R', k_read
   574  0340 5300670e           	!word 'S', k_save
   575  0344 5700940e           	!word 'W', k_write
   576  0348 44007109           	!word 'D', k_crs
   577  034c 5800f001           	!word 'X', k_exit
   578  0350 ffff               	!word $ffff
   579                          
   580                          ; ^Q, ^O: the menu in the status bar, then the letter (or its control key)
   581                          	!zone prefix
   582                          k_quick:
   583  0352 a95100             	lda #'Q'
   584  0355 8578               	sta pfx
   585  0357 a20a03             	ldx #qtab
   586  035a 8008               	bra prefix
   587                          k_block:
   588  035c a94f00             	lda #'O'
   589  035f 8578               	sta pfx
   590  0361 a22403             	ldx #otab
   591                          prefix:
   592  0364 da                 	phx
   593  0365 e220               	+A8
   594  0367 af00fc1b           	lda IO_KEYQ_SIZE
   595  036b c220               	+A16
   596  036d 29ff00             	and #$00ff
   597  0370 d003               	bne .k
   598  0372 20d016             	jsr render
   599                          .k:
   600  0375 206402             	jsr getkey
   601  0378 6478               	stz pfx
   602  037a a58a               	lda key
   603  037c c92000             	cmp #$20
   604  037f b003               	bcs .u
   605  0381 694000             	adc #$40			; (carry clear)
   606                          .u:
   607  0384 c96100             	cmp #'a'
   608  0387 9009               	bcc .l
   609  0389 c97b00             	cmp #'z'+1
   610  038c b004               	bcs .l
   611  038e 38                 	sec
   612  038f e92000             	sbc #$20
   613                          .l:
   614  0392 858a               	sta key
   615  0394 fa                 	plx
   616  0395 207c02             	jsr find
   617  0398 9003               	bcc .r
   618  039a 7c0200             	jmp ($0002,x)
   619                          .r:
   620  039d 60                 	rts
   621                          
   622                          ; ---------------------------------------------------------------- moving
   623                          
   624                          	!zone k_up
   625                          k_up:
   626  039e a90100             	lda #1
   627  03a1 8576               	sta vert
   628  03a3 a5088550a50a8552   	+LD32 cur, t0
   629  03ab 206c12             	jsr linestart
   630  03ae a5500552           	+ZERO32 t0
   631  03b2 f051               	beq .r				; the first line
   632  03b4 a5508558a552855a   	+LD32 t0, t2
   633  03bc a550d002c652c650   	+DEC32 t0
   634  03c4 206c12             	jsr linestart			; the line above
   635  03c7 38a558e5508554a5...	+SUB32 t2, t0, t1
   636  03d4 a554d002c656c654   	+DEC32 t1			; its length
   637  03dc a518855ca51a855e   	+LD32 goal, t3
   638  03e4 a556c55ed004a554...	+CMP32 t1, t3
   639  03ee b008               	bcs .s
   640  03f0 a554855ca556855e   	+LD32 t1, t3
   641                          .s:
   642  03f8 18a550655c8508a5...	+ADD32 t0, t3, cur
   643                          .r:
   644  0405 60                 	rts
   645                          
   646                          	!zone k_down
   647                          k_down:
   648  0406 a90100             	lda #1
   649  0409 8576               	sta vert
   650  040b a5088550a50a8552   	+LD32 cur, t0
   651  0413 20cd12             	jsr lineend
   652  0416 a552c506d004a550...	+CMP32 t0, len
   653  0420 b047               	bcs .r				; the last line
   654  0422 e650d002e652       	+INC32 t0
   655  0428 a5508558a552855a   	+LD32 t0, t2			; the next line
   656  0430 20cd12             	jsr lineend
   657  0433 38a550e5588550a5...	+SUB32 t0, t2, t0		; its length
   658  0440 a518855ca51a855e   	+LD32 goal, t3
   659  0448 a552c55ed004a550...	+CMP32 t0, t3
   660  0452 b008               	bcs .s
   661  0454 a550855ca552855e   	+LD32 t0, t3
   662                          .s:
   663  045c 18a558655c8508a5...	+ADD32 t2, t3, cur
   664                          .r:
   665  0469 60                 	rts
   666                          
   667                          	!zone k_left
   668                          k_left:
   669  046a a508050a           	+ZERO32 cur
   670  046e f008               	beq .r
   671  0470 a508d002c60ac608   	+DEC32 cur
   672                          .r:
   673  0478 60                 	rts
   674                          
   675                          	!zone k_right
   676                          k_right:
   677  0479 a50ac506d004a508...	+CMP32 cur, len
   678  0483 b006               	bcs .r
   679  0485 e608d002e60a       	+INC32 cur
   680                          .r:
   681  048b 60                 	rts
   682                          
   683                          ; ^F: the start of the next word (words end at spaces and returns)
   684                          	!zone k_wright
   685                          k_wright:
   686  048c a5088554a50a8556   	+LD32 cur, t1
   687  0494 18a54465548548a5...	+PHYS t1, ptr
   688                          .a:
   689  04ba a556c506d004a554...	+CMP32 t1, len
   690  04c4 b06e               	bcs .s
   691  04c6 a748               	lda [ptr]
   692  04c8 29ff00             	and #$00ff
   693  04cb c92000             	cmp #' '
   694  04ce f027               	beq .b
   695  04d0 c90d00             	cmp #13
   696  04d3 f022               	beq .b
   697  04d5 e648d002e64aa54a...	+NEXT ptr
   698  04ef e654d002e656       	+INC32 t1
   699  04f5 80c3               	bra .a
   700                          .b:
   701  04f7 a556c506d004a554...	+CMP32 t1, len
   702  0501 b031               	bcs .s
   703  0503 a748               	lda [ptr]
   704  0505 29ff00             	and #$00ff
   705  0508 c92000             	cmp #' '
   706  050b f005               	beq .n
   707  050d c90d00             	cmp #13
   708  0510 d022               	bne .s
   709                          .n:
   710  0512 e648d002e64aa54a...	+NEXT ptr
   711  052c e654d002e656       	+INC32 t1
   712  0532 80c3               	bra .b
   713                          .s:
   714  0534 a5548508a556850a   	+LD32 t1, cur
   715  053c 60                 	rts
   716                          
   717                          ; ^A: the start of this word, or of the one before
   718                          	!zone k_wleft
   719                          k_wleft:
   720  053d a5088554a50a8556   	+LD32 cur, t1
   721  0545 18a54465548548a5...	+PHYS t1, ptr
   722                          .a:
   723  056b a5540556           	+ZERO32 t1
   724  056f d003               	bne +
   725  0571 4cfe05             	jmp .s
   726                          +
   727  0574 a54ac5a6d004a548...	+PREV ptr
   728  0590 a748               	lda [ptr]
   729  0592 29ff00             	and #$00ff
   730  0595 c92000             	cmp #' '
   731  0598 f005               	beq .n
   732  059a c90d00             	cmp #13
   733  059d d00a               	bne .b0
   734                          .n:
   735  059f a554d002c656c654   	+DEC32 t1
   736  05a7 80c2               	bra .a
   737                          .b0:
   738  05a9 e648d002e64aa54a...	+NEXT ptr
   739                          .b:
   740  05c3 a5540556           	+ZERO32 t1
   741  05c7 f035               	beq .s
   742  05c9 a54ac5a6d004a548...	+PREV ptr
   743  05e5 a748               	lda [ptr]
   744  05e7 29ff00             	and #$00ff
   745  05ea c92000             	cmp #' '
   746  05ed f00f               	beq .s
   747  05ef c90d00             	cmp #13
   748  05f2 f00a               	beq .s
   749  05f4 a554d002c656c654   	+DEC32 t1
   750  05fc 80c5               	bra .b
   751                          .s:
   752  05fe a5548508a556850a   	+LD32 t1, cur
   753  0606 60                 	rts
   754                          
   755                          ; ^R: a screen up (the text and the cursor move together)
   756                          	!zone k_pgup
   757                          k_pgup:
   758  0607 a92000             	lda #ROWS-1
   759  060a 8568               	sta t6
   760                          .l:
   761  060c a50c050e           	+ZERO32 top
   762  0610 f023               	beq .c
   763  0612 a50c8550a50e8552   	+LD32 top, t0
   764  061a a550d002c652c650   	+DEC32 t0
   765  0622 206c12             	jsr linestart
   766  0625 a550850ca552850e   	+LD32 t0, top
   767  062d a510d002c612c610   	+DEC32 topln
   768                          .c:
   769  0635 209e03             	jsr k_up
   770  0638 c668               	dec t6
   771  063a d0d0               	bne .l
   772  063c 60                 	rts
   773                          
   774                          ; ^C: a screen down
   775                          	!zone k_pgdn
   776                          k_pgdn:
   777  063d a90100             	lda #1
   778  0640 8576               	sta vert
   779  0642 a92000             	lda #ROWS-1
   780  0645 8568               	sta t6
   781                          .l:
   782  0647 a5088550a50a8552   	+LD32 cur, t0
   783  064f 20cd12             	jsr lineend
   784  0652 a552c506d004a550...	+CMP32 t0, len
   785  065c b026               	bcs .r				; on the last line
   786  065e 200604             	jsr k_down
   787  0661 a50c8550a50e8552   	+LD32 top, t0
   788  0669 20cd12             	jsr lineend
   789  066c e650d002e652       	+INC32 t0
   790  0672 a550850ca552850e   	+LD32 t0, top
   791  067a e610d002e612       	+INC32 topln
   792  0680 c668               	dec t6
   793  0682 d0c3               	bne .l
   794                          .r:
   795  0684 60                 	rts
   796                          
   797                          ; ^W: the text down a line (the cursor stays on the screen)
   798                          	!zone k_scrup
   799                          k_scrup:
   800  0685 a90100             	lda #1
   801  0688 8576               	sta vert
   802  068a a50c050e           	+ZERO32 top
   803  068e f02e               	beq .r
   804  0690 a50c8550a50e8552   	+LD32 top, t0
   805  0698 a550d002c652c650   	+DEC32 t0
   806  06a0 206c12             	jsr linestart
   807  06a3 a550850ca552850e   	+LD32 t0, top
   808  06ab a510d002c612c610   	+DEC32 topln
   809  06b3 a524               	lda row
   810  06b5 1a                 	inc
   811  06b6 c92100             	cmp #ROWS
   812  06b9 9003               	bcc .r
   813  06bb 4c9e03             	jmp k_up			; it was on the bottom row
   814                          .r:
   815  06be 60                 	rts
   816                          
   817                          ; ^Z: the text up a line
   818                          	!zone k_scrdn
   819                          k_scrdn:
   820  06bf a90100             	lda #1
   821  06c2 8576               	sta vert
   822  06c4 a50c8550a50e8552   	+LD32 top, t0
   823  06cc 20cd12             	jsr lineend
   824  06cf a552c506d004a550...	+CMP32 t0, len
   825  06d9 b01b               	bcs .r				; the top line is the last
   826  06db e650d002e652       	+INC32 t0
   827  06e1 a550850ca552850e   	+LD32 t0, top
   828  06e9 e610d002e612       	+INC32 topln
   829  06ef a524               	lda row
   830  06f1 d003               	bne .r
   831  06f3 4c0604             	jmp k_down			; it was on the top row
   832                          .r:
   833  06f6 60                 	rts
   834                          
   835                          ; ^Q S, ^Q D, ^Q R, ^Q C: the start or end of the line, of the text
   836                          k_home:
   837  06f7 a5088550a50a8552   	+LD32 cur, t0
   838  06ff 206c12             	jsr linestart
   839  0702 a5508508a552850a   	+LD32 t0, cur
   840  070a 60                 	rts
   841                          k_end:
   842  070b a5088550a50a8552   	+LD32 cur, t0
   843  0713 20cd12             	jsr lineend
   844  0716 a5508508a552850a   	+LD32 t0, cur
   845  071e 60                 	rts
   846                          k_top:
   847  071f 6408640a           	+CLR32 cur
   848  0723 60                 	rts
   849                          k_bot:
   850  0724 a5048508a506850a   	+LD32 len, cur
   851  072c 60                 	rts
   852                          
   853                          ; ---------------------------------------------------------------- typing and deleting
   854                          
   855                          ; a character: inserted, or (overwrite) in place of the one at the cursor (not a return)
   856                          	!zone typechar
   857                          typechar:
   858  072d a574               	lda ins
   859  072f d04b               	bne tcins
   860  0731 a50ac506d004a508...	+CMP32 cur, len
   861  073b b03f               	bcs tcins
   862  073d 18a54465088548a5...	+PHYS cur, ptr
   863  0763 a748               	lda [ptr]
   864  0765 29ff00             	and #$00ff
   865  0768 c90d00             	cmp #13
   866  076b f00f               	beq tcins
   867  076d a58a               	lda key
   868  076f e220               	+A8
   869  0771 8748               	sta [ptr]
   870  0773 c220               	+A16
   871  0775 e608d002e60a       	+INC32 cur
   872  077b 60                 	rts
   873                          tcins:
   874  077c a90100             	lda #1
   875  077f 8554               	sta t1
   876  0781 6456               	stz t1+2
   877  0783 202c13             	jsr room
   878  0786 b026               	bcs .r
   879  0788 a5088550a50a8552   	+LD32 cur, t0
   880  0790 203414             	jsr gap
   881  0793 18a54465088548a5...	+PTRAT cur, ptr
   882  07a0 a58a               	lda key
   883  07a2 e220               	+A8
   884  07a4 8748               	sta [ptr]
   885  07a6 c220               	+A16
   886  07a8 e608d002e60a       	+INC32 cur
   887                          .r:
   888  07ae 60                 	rts
   889                          
   890                          ; Return: a new line
   891                          k_enter:
   892  07af a90d00             	lda #13
   893  07b2 858a               	sta key
   894  07b4 80c6               	bra tcins
   895                          
   896                          ; ^N: a new line after the cursor
   897                          	!zone k_split
   898                          k_split:
   899  07b6 a90100             	lda #1
   900  07b9 8554               	sta t1
   901  07bb 6456               	stz t1+2
   902  07bd 202c13             	jsr room
   903  07c0 b020               	bcs .r
   904  07c2 a5088550a50a8552   	+LD32 cur, t0
   905  07ca 203414             	jsr gap
   906  07cd 18a54465088548a5...	+PTRAT cur, ptr
   907  07da e220               	+A8
   908  07dc a90d               	lda #13
   909  07de 8748               	sta [ptr]
   910  07e0 c220               	+A16
   911                          .r:
   912  07e2 60                 	rts
   913                          
   914                          ; ^G: the character at the cursor goes
   915                          	!zone k_delc
   916                          k_delc:
   917  07e3 a50ac506d004a508...	+CMP32 cur, len
   918  07ed b012               	bcs .r
   919  07ef a5088550a50a8552   	+LD32 cur, t0
   920  07f7 a90100             	lda #1
   921  07fa 8554               	sta t1
   922  07fc 6456               	stz t1+2
   923  07fe 4c9614             	jmp cut
   924                          .r:
   925  0801 60                 	rts
   926                          
   927                          ; Delete: the character before the cursor goes
   928                          	!zone k_bs
   929                          k_bs:
   930  0802 a508050a           	+ZERO32 cur
   931  0806 f01a               	beq .r
   932  0808 a508d002c60ac608   	+DEC32 cur
   933  0810 a5088550a50a8552   	+LD32 cur, t0
   934  0818 a90100             	lda #1
   935  081b 8554               	sta t1
   936  081d 6456               	stz t1+2
   937  081f 4c9614             	jmp cut
   938                          .r:
   939  0822 60                 	rts
   940                          
   941                          ; ^T: the word at the cursor goes, and the spaces after it (at a return: the return)
   942                          	!zone k_delw
   943                          k_delw:
   944  0823 a5088550a50a8552   	+LD32 cur, t0
   945  082b a5088554a50a8556   	+LD32 cur, t1
   946  0833 a556c506d004a554...	+CMP32 t1, len
   947  083d 9001               	bcc +
   948  083f 60                 	rts
   949                          +
   950  0840 18a54465548548a5...	+PHYS t1, ptr
   951  0866 a748               	lda [ptr]
   952  0868 29ff00             	and #$00ff
   953  086b c90d00             	cmp #13
   954  086e d008               	bne .w
   955  0870 e654d002e656       	+INC32 t1
   956  0876 8075               	bra .cut
   957                          .w:
   958  0878 a556c506d004a554...	+CMP32 t1, len
   959  0882 b069               	bcs .cut
   960  0884 a748               	lda [ptr]
   961  0886 29ff00             	and #$00ff
   962  0889 c92000             	cmp #' '
   963  088c f027               	beq .sp
   964  088e c90d00             	cmp #13
   965  0891 f05a               	beq .cut
   966  0893 e648d002e64aa54a...	+NEXT ptr
   967  08ad e654d002e656       	+INC32 t1
   968  08b3 80c3               	bra .w
   969                          .sp:
   970  08b5 a556c506d004a554...	+CMP32 t1, len
   971  08bf b02c               	bcs .cut
   972  08c1 a748               	lda [ptr]
   973  08c3 29ff00             	and #$00ff
   974  08c6 c92000             	cmp #' '
   975  08c9 d022               	bne .cut
   976  08cb e648d002e64aa54a...	+NEXT ptr
   977  08e5 e654d002e656       	+INC32 t1
   978  08eb 80c8               	bra .sp
   979                          .cut:
   980  08ed 38a554e5508554a5...	+SUB32 t1, t0, t1
   981  08fa 4c9614             	jmp cut
   982                          .r:
   983  08fd 60                 	rts
   984                          
   985                          ; ^Y: the line goes (with its return)
   986                          	!zone k_dell
   987                          k_dell:
   988  08fe a5088550a50a8552   	+LD32 cur, t0
   989  0906 20cd12             	jsr lineend
   990  0909 a552c506d004a550...	+CMP32 t0, len
   991  0913 b006               	bcs .l
   992  0915 e650d002e652       	+INC32 t0
   993                          .l:
   994  091b a550855ca552855e   	+LD32 t0, t3
   995  0923 a5088550a50a8552   	+LD32 cur, t0
   996  092b 206c12             	jsr linestart
   997  092e a5508508a552850a   	+LD32 t0, cur
   998  0936 38a55ce5508554a5...	+SUB32 t3, t0, t1
   999  0943 4c9614             	jmp cut
  1000                          
  1001                          ; ^Q Y: the rest of the line goes
  1002                          k_dele:
  1003  0946 a5088550a50a8552   	+LD32 cur, t0
  1004  094e 20cd12             	jsr lineend
  1005  0951 38a550e5088554a5...	+SUB32 t0, cur, t1
  1006  095e a5088550a50a8552   	+LD32 cur, t0
  1007  0966 4c9614             	jmp cut
  1008                          
  1009                          ; ^V: insert or overwrite
  1010                          k_ins:
  1011  0969 a574               	lda ins
  1012  096b 490100             	eor #1
  1013  096e 8574               	sta ins
  1014  0970 60                 	rts
  1015                          
  1016                          ; ^O D: returns shown or not
  1017                          k_crs:
  1018  0971 a572               	lda showcr
  1019  0973 490100             	eor #1
  1020  0976 8572               	sta showcr
  1021  0978 60                 	rts
  1022                          
  1023                          ; ---------------------------------------------------------------- finding
  1024                          
  1025                          ; ^Q F: find (from the cursor; upper and lower case are the same)
  1026                          	!zone k_find
  1027                          k_find:
  1028  0979 a9841a             	lda #s_find
  1029  097c 8590               	sta prmt
  1030  097e a948ca             	lda #E_FIND & $ffff
  1031  0981 8594               	sta pin
  1032  0983 a91700             	lda #E_FIND >> 16
  1033  0986 8596               	sta pin+2
  1034  0988 20ac1b             	jsr prompt
  1035  098b b014               	bcs .r
  1036  098d af48ca17           	lda E_FIND
  1037  0991 29ff00             	and #$00ff
  1038  0994 f00b               	beq .r
  1039  0996 a5088550a50a8552   	+LD32 cur, t0
  1040  099e 4cbd09             	jmp search
  1041                          .r:
  1042  09a1 60                 	rts
  1043                          
  1044                          ; ^L: find it again (from after the cursor)
  1045                          	!zone k_again
  1046                          k_again:
  1047  09a2 af48ca17           	lda E_FIND
  1048  09a6 29ff00             	and #$00ff
  1049  09a9 f011               	beq .r
  1050  09ab a5088550a50a8552   	+LD32 cur, t0
  1051  09b3 e650d002e652       	+INC32 t0
  1052  09b9 4cbd09             	jmp search
  1053                          .r:
  1054  09bc 60                 	rts
  1055                          
  1056                          ; look for E_FIND from t0 on: the cursor goes there, or "Not found"
  1057                          	!zone search
  1058                          search:
  1059  09bd af48ca17           	lda E_FIND
  1060  09c1 29ff00             	and #$00ff
  1061  09c4 8558               	sta t2				; its length
  1062  09c6 645a               	stz t2+2
  1063  09c8 38a504e5588560a5...	+SUB32 len, t2, t4		; the last place it can start
  1064  09d5 907f               	bcc .nf
  1065                          .l:
  1066  09d7 a552c562d004a550...	+CMP32 t0, t4
  1067  09e1 f002               	beq .t
  1068  09e3 b071               	bcs .nf
  1069                          .t:
  1070  09e5 18a54465508548a5...	+PHYS t0, ptr
  1071  0a0b a20000             	ldx #0
  1072                          .c:
  1073  0a0e a748               	lda [ptr]
  1074  0a10 29ff00             	and #$00ff
  1075  0a13 20610a             	jsr fold
  1076  0a16 8564               	sta t5
  1077  0a18 bf49ca17           	lda E_FIND+1,x
  1078  0a1c 29ff00             	and #$00ff
  1079  0a1f 20610a             	jsr fold
  1080  0a22 c564               	cmp t5
  1081  0a24 d028               	bne .n
  1082  0a26 e648d002e64aa54a...	+NEXT ptr
  1083  0a40 e8                 	inx
  1084  0a41 e458               	cpx t2
  1085  0a43 90c9               	bcc .c
  1086  0a45 a5508508a552850a   	+LD32 t0, cur
  1087  0a4d 60                 	rts
  1088                          .n:
  1089  0a4e e650d002e652       	+INC32 t0
  1090  0a54 8081               	bra .l
  1091                          .nf:
  1092  0a56 a9be1a8530a91e00...	+MSG m_nf
  1093  0a60 60                 	rts
  1094                          
  1095                          ; A in upper case
  1096                          	!zone fold
  1097                          fold:
  1098  0a61 c96100             	cmp #'a'
  1099  0a64 9008               	bcc .r
  1100  0a66 c97b00             	cmp #'z'+1
  1101  0a69 b003               	bcs .r
  1102  0a6b e91f00             	sbc #$1f			; (carry clear: - $20)
  1103                          .r:
  1104  0a6e 60                 	rts
  1105                          
  1106                          ; ---------------------------------------------------------------- blocks
  1107                          
  1108                          ; ^O B, ^O K: the block starts, ends at the cursor
  1109                          k_bb:
  1110  0a6f a508851ca50a851e   	+LD32 cur, bks
  1111  0a77 a90100             	lda #1
  1112  0a7a 8570               	sta blk
  1113  0a7c 60                 	rts
  1114                          k_bk:
  1115  0a7d a5088520a50a8522   	+LD32 cur, bke
  1116  0a85 a90100             	lda #1
  1117  0a88 8570               	sta blk
  1118  0a8a 60                 	rts
  1119                          
  1120                          ; ^O H: the block shown or hidden
  1121                          k_bh:
  1122  0a8b a570               	lda blk
  1123  0a8d 490100             	eor #1
  1124  0a90 8570               	sta blk
  1125  0a92 60                 	rts
  1126                          
  1127                          ; is there a block (shown, its start before its end)? -> t2 = the start, t3 = the end,
  1128                          ; t1 = its length, carry clear. Else "No block" and carry set
  1129                          	!zone chkblk
  1130                          chkblk:
  1131  0a93 a570               	lda blk
  1132  0a95 f027               	beq .no
  1133  0a97 a51c8558a51e855a   	+LD32 bks, t2
  1134  0a9f a520855ca522855e   	+LD32 bke, t3
  1135  0aa7 38a55ce5588554a5...	+SUB32 t3, t2, t1
  1136  0ab4 9008               	bcc .no
  1137  0ab6 a5540556           	+ZERO32 t1
  1138  0aba f002               	beq .no
  1139  0abc 18                 	clc
  1140  0abd 60                 	rts
  1141                          .no:
  1142  0abe a9c81a8530a91e00...	+MSG m_noblk
  1143  0ac8 38                 	sec
  1144  0ac9 60                 	rts
  1145                          
  1146                          ; ^O C: a copy of the block at the cursor (the copy becomes the block)
  1147                          	!zone k_bc
  1148                          k_bc:
  1149  0aca 20930a             	jsr chkblk
  1150  0acd 9001               	bcc +
  1151  0acf 60                 	rts
  1152                          +
  1153  0ad0 a50ac55ad004a508...	+CMP32 cur, t2
  1154  0ada f011               	beq .ok
  1155  0adc 900f               	bcc .ok
  1156  0ade a50ac55ed004a508...	+CMP32 cur, t3
  1157  0ae8 b003               	bcs +
  1158  0aea 4c700b             	jmp inblk
  1159                          +
  1160                          .ok:
  1161  0aed 202c13             	jsr room
  1162  0af0 b07d               	bcs .r
  1163  0af2 a5088550a50a8552   	+LD32 cur, t0
  1164  0afa 203414             	jsr gap				; (the block moves up if it was after the cursor)
  1165  0afd 18a544651c8548a5...	+PHYS bks, ptr
  1166  0b23 18a5446550854ca5...	+PTRAT t0, ptr2
  1167  0b30 a5548558a556855a   	+LD32 t1, t2
  1168                          .c:
  1169  0b38 e220               	+A8
  1170  0b3a a748               	lda [ptr]
  1171  0b3c 874c               	sta [ptr2]
  1172  0b3e c220               	+A16
  1173  0b40 e648d002e64a       	+INC32 ptr
  1174  0b46 e64cd002e64e       	+INC32 ptr2
  1175  0b4c a558d002c65ac658   	+DEC32 t2
  1176  0b54 a558055a           	+ZERO32 t2
  1177  0b58 d0de               	bne .c
  1178  0b5a a550851ca552851e   	+LD32 t0, bks
  1179  0b62 18a55065548520a5...	+ADD32 t0, t1, bke
  1180                          .r:
  1181  0b6f 60                 	rts
  1182                          inblk:
  1183  0b70 a9d11a8530a91e00...	+MSG m_inblk
  1184  0b7a 60                 	rts
  1185                          
  1186                          ; ^O V: the block moves to the cursor
  1187                          	!zone k_bv
  1188                          k_bv:
  1189  0b7b 20930a             	jsr chkblk
  1190  0b7e 9001               	bcc +
  1191  0b80 60                 	rts
  1192                          +
  1193  0b81 a50ac55ad004a508...	+CMP32 cur, t2
  1194  0b8b 906a               	bcc .bef
  1195  0b8d a50ac55ed004a508...	+CMP32 cur, t3
  1196  0b97 90d7               	bcc inblk
  1197  0b99 f0d5               	beq inblk
  1198  0b9b 20900c             	jsr joined
  1199                          	; after it: [start, end) [end, cursor) -> [end, cursor) [start, end)
  1200  0b9e a5588560a55a8562   	+LD32 t2, t4
  1201  0ba6 a55c8564a55e8566   	+LD32 t3, t5
  1202  0bae 20a60c             	jsr reverse
  1203  0bb1 a55c8560a55e8562   	+LD32 t3, t4
  1204  0bb9 a5088564a50a8566   	+LD32 cur, t5
  1205  0bc1 20a60c             	jsr reverse
  1206  0bc4 a5588560a55a8562   	+LD32 t2, t4
  1207  0bcc a5088564a50a8566   	+LD32 cur, t5
  1208  0bd4 20a60c             	jsr reverse
  1209  0bd7 a5088520a50a8522   	+LD32 cur, bke
  1210  0bdf 38a508e554851ca5...	+SUB32 cur, t1, bks
  1211  0bec a51c8508a51e850a   	+LD32 bks, cur
  1212  0bf4 4c3115             	jmp fixtop
  1213                          .bef:
  1214  0bf7 20900c             	jsr joined
  1215                          	; before it: [cursor, start) [start, end) -> [start, end) [cursor, start)
  1216  0bfa a5088560a50a8562   	+LD32 cur, t4
  1217  0c02 a5588564a55a8566   	+LD32 t2, t5
  1218  0c0a 20a60c             	jsr reverse
  1219  0c0d a5588560a55a8562   	+LD32 t2, t4
  1220  0c15 a55c8564a55e8566   	+LD32 t3, t5
  1221  0c1d 20a60c             	jsr reverse
  1222  0c20 a5088560a50a8562   	+LD32 cur, t4
  1223  0c28 a55c8564a55e8566   	+LD32 t3, t5
  1224  0c30 20a60c             	jsr reverse
  1225  0c33 a508851ca50a851e   	+LD32 cur, bks
  1226  0c3b 18a50865548520a5...	+ADD32 cur, t1, bke
  1227  0c48 4c3115             	jmp fixtop
  1228                          .r:
  1229  0c4b 60                 	rts
  1230                          
  1231                          ; ^O Y: the block goes
  1232                          	!zone k_by
  1233                          k_by:
  1234  0c4c 20930a             	jsr chkblk
  1235  0c4f b03e               	bcs .r
  1236  0c51 a50ac55ed004a508...	+CMP32 cur, t3
  1237  0c5b 900f               	bcc .in
  1238  0c5d 38a508e5548508a5...	+SUB32 cur, t1, cur		; after it
  1239  0c6a 8016               	bra .s0
  1240                          .in:
  1241  0c6c a50ac55ad004a508...	+CMP32 cur, t2
  1242  0c76 f00a               	beq .s0
  1243  0c78 9008               	bcc .s0				; before it
  1244  0c7a a5588508a55a850a   	+LD32 t2, cur			; inside it
  1245                          .s0:
  1246  0c82 a5588550a55a8552   	+LD32 t2, t0
  1247  0c8a 209614             	jsr cut
  1248  0c8d 6470               	stz blk
  1249                          .r:
  1250  0c8f 60                 	rts
  1251                          
  1252                          ; the gap after the text, so it's all in a row (buf + its offset). Keeps t0-t5
  1253                          joined:
  1254  0c90 d450               	pei (t0)
  1255  0c92 d452               	pei (t0+2)
  1256  0c94 a5048550a5068552   	+LD32 len, t0
  1257  0c9c 205b13             	jsr gapto
  1258  0c9f 68                 	pla
  1259  0ca0 8552               	sta t0+2
  1260  0ca2 68                 	pla
  1261  0ca3 8550               	sta t0
  1262  0ca5 60                 	rts
  1263                          
  1264                          ; reverse the bytes from t4 up to t5 (the text joined). Keeps t0-t3
  1265                          	!zone reverse
  1266                          reverse:
  1267  0ca6 18a54465608548a5...	+PTRAT t4, ptr
  1268  0cb3 18a5446564854ca5...	+PTRAT t5, ptr2
  1269                          .l:
  1270  0cc0 a54ac54ed004a548...	+CMP32 ptr, ptr2
  1271  0cca b02a               	bcs .r
  1272  0ccc a54cd002c64ec64c   	+DEC32 ptr2
  1273  0cd4 a54ac54ed004a548...	+CMP32 ptr, ptr2
  1274  0cde b016               	bcs .r
  1275  0ce0 e220               	+A8
  1276  0ce2 a74c               	lda [ptr2]
  1277  0ce4 48                 	pha
  1278  0ce5 a748               	lda [ptr]
  1279  0ce7 874c               	sta [ptr2]
  1280  0ce9 68                 	pla
  1281  0cea 8748               	sta [ptr]
  1282  0cec c220               	+A16
  1283  0cee e648d002e64a       	+INC32 ptr
  1284  0cf4 80ca               	bra .l
  1285                          .r:
  1286  0cf6 60                 	rts
  1287                          
  1288                          ; ---------------------------------------------------------------- files
  1289                          
  1290                          ; ^O R: a file is read in at the cursor
  1291                          	!zone k_read
  1292                          k_read:
  1293  0cf7 e220               	+A8
  1294  0cf9 a900               	lda #0
  1295  0cfb 8f90ca17           	sta E_INP
  1296  0cff c220               	+A16
  1297  0d01 a98b1a             	lda #s_read
  1298  0d04 20ba0e             	jsr askinp
  1299  0d07 9001               	bcc +
  1300  0d09 60                 	rts
  1301                          +
  1302  0d0a 206610             	jsr fopen
  1303  0d0d f003               	beq +
  1304  0d0f 4cc610             	jmp ferr
  1305  0d12 e220a9028f80cb17...+	+PUTB 0, 2			; GET_EOF
  1306  0d1c e220               	+A8
  1307  0d1e a534               	lda ref
  1308  0d20 8f81cb17           	sta E_PARM+1
  1309  0d24 c220               	+A16
  1310  0d26 22101000d180cb17...	+MLI $d1
  1311  0d31 f003               	beq +
  1312  0d33 4cc610             	jmp ferr
  1313  0d36 af82cb17           +	lda E_PARM+2
  1314  0d3a 8538               	sta n
  1315  0d3c af84cb17           	lda E_PARM+4
  1316  0d40 29ff00             	and #$00ff
  1317  0d43 853a               	sta n+2
  1318  0d45 a5388554a53a8556   	+LD32 n, t1
  1319  0d4d 202c13             	jsr room
  1320  0d50 9003               	bcc +
  1321  0d52 4cc910             	jmp fclose			; (room said "Buffer full")
  1322  0d55 a5088550a50a8552   +	+LD32 cur, t0
  1323  0d5d 203414             	jsr gap
  1324  0d60 643c643e           	+CLR32 got
  1325                          .rd:
  1326  0d64 38a538e53c8558a5...	+SUB32 n, got, t2
  1327  0d71 a558055a           	+ZERO32 t2
  1328  0d75 d003               	bne +
  1329  0d77 4cfd0d             	jmp .done
  1330                          +
  1331  0d7a a55a               	lda t2+2
  1332  0d7c d007               	bne .big
  1333  0d7e a558               	lda t2
  1334  0d80 c90180             	cmp #CHUNK+1
  1335  0d83 9005               	bcc .rq
  1336                          .big:
  1337  0d85 a90080             	lda #CHUNK
  1338  0d88 8558               	sta t2
  1339                          .rq:
  1340  0d8a e220a9048f80cb17...	+PUTB 0, 4			; READ
  1341  0d94 e220               	+A8
  1342  0d96 a534               	lda ref
  1343  0d98 8f81cb17           	sta E_PARM+1
  1344  0d9c c220               	+A16
  1345  0d9e 18a54465088548a5...	+ADD32 buf, cur, ptr
  1346  0dab 18a548653c8548a5...	+ADD32 ptr, got, ptr
  1347  0db8 a5488f82cb17e220...	+PUT24 2, ptr
  1348  0dc8 a558               	lda t2
  1349  0dca 8f85cb17           	sta E_PARM+5
  1350  0dce 22101000ca80cb17...	+MLI $ca
  1351  0dd9 f00d               	beq .got
  1352  0ddb c94c00             	cmp #$4c
  1353  0dde f01d               	beq .done			; (the end, sooner than GET_EOF said)
  1354  0de0 48                 	pha
  1355  0de1 204a0e             	jsr .short
  1356  0de4 68                 	pla
  1357  0de5 4cc610             	jmp ferr
  1358                          .got:
  1359  0de8 af87cb17           	lda E_PARM+7
  1360  0dec f00f               	beq .done
  1361  0dee 18                 	clc
  1362  0def 653c               	adc got
  1363  0df1 853c               	sta got
  1364  0df3 a53e               	lda got+2
  1365  0df5 690000             	adc #0
  1366  0df8 853e               	sta got+2
  1367  0dfa 4c640d             	jmp .rd
  1368                          .done:
  1369  0dfd 204a0e             	jsr .short
  1370  0e00 18a54465088548a5...	+PTRAT cur, ptr			; zero bytes would end the text: spaces
  1371  0e0d a53c8554a53e8556   	+LD32 got, t1
  1372                          .zl:
  1373  0e15 a5540556           	+ZERO32 t1
  1374  0e19 f01f               	beq .ze
  1375  0e1b a748               	lda [ptr]
  1376  0e1d 29ff00             	and #$00ff
  1377  0e20 d008               	bne .zn
  1378  0e22 e220               	+A8
  1379  0e24 a920               	lda #' '
  1380  0e26 8748               	sta [ptr]
  1381  0e28 c220               	+A16
  1382                          .zn:
  1383  0e2a e648d002e64a       	+INC32 ptr
  1384  0e30 a554d002c656c654   	+DEC32 t1
  1385  0e38 80db               	bra .zl
  1386                          .ze:
  1387  0e3a af00ca17           	lda E_FNAME			; the file's name for ^O S, if there isn't one yet
  1388  0e3e 29ff00             	and #$00ff
  1389  0e41 d003               	bne +
  1390  0e43 205912             	jsr inpname
  1391  0e46 4cc910             +	jmp fclose
  1392                          .r:
  1393  0e49 60                 	rts
  1394                          .short:					; the room not read into goes again
  1395  0e4a 18a508653c8550a5...	+ADD32 cur, got, t0
  1396  0e57 38a538e53c8554a5...	+SUB32 n, got, t1
  1397  0e64 4c9614             	jmp cut
  1398                          
  1399                          ; ^O S: the text is saved (the name asked for, the last one offered)
  1400                          	!zone k_save
  1401                          k_save:
  1402  0e67 a20000             	ldx #0
  1403  0e6a bf00ca17           -	lda E_FNAME,x
  1404  0e6e 9f90ca17           	sta E_INP,x
  1405  0e72 e8                 	inx
  1406  0e73 e8                 	inx
  1407  0e74 e04200             	cpx #66
  1408  0e77 90f1               	bcc -
  1409  0e79 a9971a             	lda #s_save
  1410  0e7c 20ba0e             	jsr askinp
  1411  0e7f b012               	bcs .r
  1412  0e81 205912             	jsr inpname
  1413  0e84 64506452           	+CLR32 t0
  1414  0e88 a5048554a5068556   	+LD32 len, t1
  1415  0e90 4cd80e             	jmp savefile
  1416                          .r:
  1417  0e93 60                 	rts
  1418                          
  1419                          ; ^O W: the block is written to a file
  1420                          	!zone k_write
  1421                          k_write:
  1422  0e94 20930a             	jsr chkblk
  1423  0e97 b020               	bcs .r
  1424  0e99 e220               	+A8
  1425  0e9b a900               	lda #0
  1426  0e9d 8f90ca17           	sta E_INP
  1427  0ea1 c220               	+A16
  1428  0ea3 a9a11a             	lda #s_write
  1429  0ea6 20ba0e             	jsr askinp
  1430  0ea9 b00e               	bcs .r
  1431  0eab 20930a             	jsr chkblk
  1432  0eae a5588550a55a8552   	+LD32 t2, t0
  1433  0eb6 4cd80e             	jmp savefile
  1434                          .r:
  1435  0eb9 60                 	rts
  1436                          
  1437                          ; ask for a file name (the prompt text A, in this bank) into E_INP -> carry set if none
  1438                          ; was given
  1439                          askinp:
  1440  0eba 8590               	sta prmt
  1441  0ebc a990ca             	lda #E_INP & $ffff
  1442  0ebf 8594               	sta pin
  1443  0ec1 a91700             	lda #E_INP >> 16
  1444  0ec4 8596               	sta pin+2
  1445  0ec6 20ac1b             	jsr prompt
  1446  0ec9 b00a               	bcs +
  1447  0ecb af90ca17           	lda E_INP
  1448  0ecf 29ff00             	and #$00ff
  1449  0ed2 d002               	bne ++
  1450  0ed4 38                 	sec
  1451  0ed5 60                 +	rts
  1452  0ed6 18                 ++	clc
  1453  0ed7 60                 	rts
  1454                          
  1455                          ; save t1 bytes from t0 as the file E_INP (a text file, made if it isn't there)
  1456                          	!zone savefile
  1457                          savefile:
  1458  0ed8 a5508540a5528542   	+LD32 t0, wpos
  1459  0ee0 a5548538a556853a   	+LD32 t1, n
  1460  0ee8 20900c             	jsr joined			; (WRITE takes it from the buffer, in a row)
  1461  0eeb e220a9078f80cb17...	+PUTB 0, 7			; CREATE
  1462  0ef5 e220a9908f81cb17...	+PUTB 1, <E_INP
  1463  0eff e220a9ca8f82cb17...	+PUTB 2, >E_INP
  1464  0f09 e220a9178f83cb17...	+PUTB 3, ^E_INP
  1465  0f13 e220a9c38f84cb17...	+PUTB 4, $c3
  1466  0f1d e220a9048f85cb17...	+PUTB 5, $04			; TXT
  1467  0f27 e220a9008f86cb17...	+PUTB 6, 0
  1468  0f31 e220a9008f87cb17...	+PUTB 7, 0
  1469  0f3b e220a9018f88cb17...	+PUTB 8, $01
  1470  0f45 e220a9008f89cb17...	+PUTB 9, 0
  1471  0f4f e220a9008f8acb17...	+PUTB 10, 0
  1472  0f59 e220a9008f8bcb17...	+PUTB 11, 0
  1473  0f63 e220a9008f8ccb17...	+PUTB 12, 0
  1474  0f6d 22101000c080cb17...	+MLI $c0
  1475  0f78 f008               	beq .o
  1476  0f7a c94700             	cmp #$47			; it's there already
  1477  0f7d f003               	beq .o
  1478  0f7f 4cc610             	jmp ferr
  1479                          .o:
  1480  0f82 206610             	jsr fopen
  1481  0f85 f003               	beq +
  1482  0f87 4cc610             	jmp ferr
  1483  0f8a e220a9028f80cb17...+	+PUTB 0, 2			; SET_EOF 0
  1484  0f94 e220               	+A8
  1485  0f96 a534               	lda ref
  1486  0f98 8f81cb17           	sta E_PARM+1
  1487  0f9c c220               	+A16
  1488  0f9e e220a9008f82cb17...	+PUTB 2, 0
  1489  0fa8 e220a9008f83cb17...	+PUTB 3, 0
  1490  0fb2 e220a9008f84cb17...	+PUTB 4, 0
  1491  0fbc 22101000d080cb17...	+MLI $d0
  1492  0fc7 f003               	beq +
  1493  0fc9 4cc610             	jmp ferr
  1494  0fcc 643c643e           +	+CLR32 got
  1495                          .w:
  1496  0fd0 38a538e53c8558a5...	+SUB32 n, got, t2
  1497  0fdd a558055a           	+ZERO32 t2
  1498  0fe1 f076               	beq .done
  1499  0fe3 a55a               	lda t2+2
  1500  0fe5 d007               	bne .big
  1501  0fe7 a558               	lda t2
  1502  0fe9 c90180             	cmp #CHUNK+1
  1503  0fec 9007               	bcc .rq
  1504                          .big:
  1505  0fee a90080             	lda #CHUNK
  1506  0ff1 8558               	sta t2
  1507  0ff3 645a               	stz t2+2
  1508                          .rq:
  1509  0ff5 e220a9048f80cb17...	+PUTB 0, 4			; WRITE
  1510  0fff e220               	+A8
  1511  1001 a534               	lda ref
  1512  1003 8f81cb17           	sta E_PARM+1
  1513  1007 c220               	+A16
  1514  1009 18a54465408548a5...	+ADD32 buf, wpos, ptr
  1515  1016 18a548653c8548a5...	+ADD32 ptr, got, ptr
  1516  1023 a5488f82cb17e220...	+PUT24 2, ptr
  1517  1033 a558               	lda t2
  1518  1035 8f85cb17           	sta E_PARM+5
  1519  1039 22101000cb80cb17...	+MLI $cb
  1520  1044 f003               	beq +
  1521  1046 4cc610             	jmp ferr
  1522  1049 18a53c6558853ca5...+	+ADD32 got, t2, got
  1523  1056 4cd00f             	jmp .w
  1524                          .done:
  1525  1059 a9f81a8530a91e00...	+MSG m_saved
  1526  1063 4cc910             	jmp fclose
  1527                          
  1528                          ; OPEN E_INP -> ref, A = the error (Z set if none)
  1529                          fopen:
  1530  1066 e220a9038f80cb17...	+PUTB 0, 3
  1531  1070 e220a9908f81cb17...	+PUTB 1, <E_INP
  1532  107a e220a9ca8f82cb17...	+PUTB 2, >E_INP
  1533  1084 e220a9178f83cb17...	+PUTB 3, ^E_INP
  1534  108e e220a9008f84cb17...	+PUTB 4, <E_IOBUF
  1535  1098 e220a9b08f85cb17...	+PUTB 5, >E_IOBUF
  1536  10a2 e220a9178f86cb17...	+PUTB 6, ^E_IOBUF
  1537  10ac 22101000c880cb17...	+MLI $c8
  1538  10b7 d00c               	bne +
  1539  10b9 af87cb17           	lda E_PARM+7
  1540  10bd 29ff00             	and #$00ff
  1541  10c0 8534               	sta ref
  1542  10c2 a90000             	lda #0				; (Z set)
  1543  10c5 60                 +	rts
  1544                          
  1545                          ; an MLI error (A): shown, and the file closed if one is open
  1546                          ferr:
  1547  10c6 20fc10             	jsr mlierr
  1548                          ; close the file if one is open (keeps the message)
  1549                          	!zone fclose
  1550                          fclose:
  1551  10c9 a534               	lda ref
  1552  10cb f02e               	beq .r
  1553  10cd e220a9018f80cb17...	+PUTB 0, 1
  1554  10d7 e220               	+A8
  1555  10d9 a534               	lda ref
  1556  10db 8f81cb17           	sta E_PARM+1
  1557  10df c220               	+A16
  1558  10e1 6434               	stz ref
  1559  10e3 22101000cc80cb17...	+MLI $cc
  1560  10ee f00b               	beq .r
  1561  10f0 aa                 	tax
  1562  10f1 a5300532           	+ZERO32 msg			; (a first error is the one shown)
  1563  10f5 d004               	bne .r
  1564  10f7 8a                 	txa
  1565  10f8 20fc10             	jsr mlierr
  1566                          .r:
  1567  10fb 60                 	rts
  1568                          
  1569                          ; the message for the MLI error A: "Error $xx" and what it means
  1570                          	!zone mlierr
  1571                          mlierr:
  1572  10fc 8568               	sta t6
  1573  10fe a20000             	ldx #0
  1574  1101 a00000             	ldy #0
  1575                          .e:
  1576  1104 b9b61a             	lda s_err,y
  1577  1107 29ff00             	and #$00ff
  1578  110a f006               	beq .hx
  1579  110c 207411             	jsr .put
  1580  110f c8                 	iny
  1581  1110 80f2               	bra .e
  1582                          .hx:
  1583  1112 a568               	lda t6
  1584  1114 4a                 	lsr
  1585  1115 4a                 	lsr
  1586  1116 4a                 	lsr
  1587  1117 4a                 	lsr
  1588  1118 206611             	jsr .hex
  1589  111b a568               	lda t6
  1590  111d 206611             	jsr .hex
  1591  1120 a00000             	ldy #0
  1592                          .l:
  1593  1123 b97e11             	lda errtab,y			; the table: the error, its text, a zero
  1594  1126 29ff00             	and #$00ff
  1595  1129 f02a               	beq .x				; not in it
  1596  112b c8                 	iny
  1597  112c c568               	cmp t6
  1598  112e f00b               	beq .f
  1599                          .s:
  1600  1130 b97e11             	lda errtab,y
  1601  1133 c8                 	iny
  1602  1134 29ff00             	and #$00ff
  1603  1137 d0f7               	bne .s
  1604  1139 80e8               	bra .l
  1605                          .f:
  1606  113b a93a00             	lda #':'
  1607  113e 207411             	jsr .put
  1608  1141 a92000             	lda #' '
  1609  1144 207411             	jsr .put
  1610                          .c:
  1611  1147 b97e11             	lda errtab,y
  1612  114a 29ff00             	and #$00ff
  1613  114d f006               	beq .x
  1614  114f 207411             	jsr .put
  1615  1152 c8                 	iny
  1616  1153 80f2               	bra .c
  1617                          .x:
  1618  1155 a90000             	lda #0
  1619  1158 207411             	jsr .put
  1620  115b a940cb             	lda #E_MBUF & $ffff
  1621  115e 8530               	sta msg
  1622  1160 a91700             	lda #E_MBUF >> 16
  1623  1163 8532               	sta msg+2
  1624  1165 60                 	rts
  1625                          .hex:
  1626  1166 290f00             	and #$000f
  1627  1169 093000             	ora #'0'
  1628  116c c93a00             	cmp #'9'+1
  1629  116f 9003               	bcc .put
  1630  1171 690600             	adc #6				; (carry set: + 7)
  1631                          .put:
  1632  1174 e220               	+A8
  1633  1176 9f40cb17           	sta E_MBUF,x
  1634  117a c220               	+A16
  1635  117c e8                 	inx
  1636  117d 60                 	rts
  1637                          
  1638                          errtab:
  1639  117e 27                 	!byte $27
  1640  117f 492f4f206572726f...	!tx "I/O error",0
  1641  1189 28                 	!byte $28
  1642  118a 4e6f206465766963...	!tx "No device",0
  1643  1194 2b                 	!byte $2b
  1644  1195 5772697465207072...	!tx "Write protected",0
  1645  11a5 40                 	!byte $40
  1646  11a6 4261642070617468...	!tx "Bad path name",0
  1647  11b4 42                 	!byte $42
  1648  11b5 546f6f206d616e79...	!tx "Too many files open",0
  1649  11c9 44                 	!byte $44
  1650  11ca 50617468206e6f74...	!tx "Path not found",0
  1651  11d9 45                 	!byte $45
  1652  11da 566f6c756d65206e...	!tx "Volume not found",0
  1653  11eb 46                 	!byte $46
  1654  11ec 46696c65206e6f74...	!tx "File not found",0
  1655  11fb 47                 	!byte $47
  1656  11fc 4475706c69636174...	!tx "Duplicate name",0
  1657  120b 48                 	!byte $48
  1658  120c 4469736b2066756c...	!tx "Disk full",0
  1659  1216 49                 	!byte $49
  1660  1217 4469726563746f72...	!tx "Directory full",0
  1661  1226 4e                 	!byte $4e
  1662  1227 4163636573732064...	!tx "Access denied",0
  1663  1235 50                 	!byte $50
  1664  1236 46696c6520697320...	!tx "File is open",0
  1665  1243 52                 	!byte $52
  1666  1244 4e6f742061205072...	!tx "Not a ProDOS volume",0
  1667  1258 00                 	!byte 0
  1668                          
  1669                          ; E_INP becomes the file's name (E_FNAME)
  1670                          inpname:
  1671  1259 a20000             	ldx #0
  1672  125c bf90ca17           -	lda E_INP,x
  1673  1260 9f00ca17           	sta E_FNAME,x
  1674  1264 e8                 	inx
  1675  1265 e8                 	inx
  1676  1266 e04200             	cpx #66
  1677  1269 90f1               	bcc -
  1678  126b 60                 	rts
  1679                          
  1680                          ; ---------------------------------------------------------------- the text
  1681                          
  1682                          ; the start of the line holding t0 -> t0. Changes ptr
  1683                          	!zone linestart
  1684                          linestart:
  1685  126c a5500552           	+ZERO32 t0
  1686  1270 f05a               	beq .r
  1687  1272 18a54465508548a5...	+PHYS t0, ptr
  1688                          .l:
  1689  1298 a54ac5a6d004a548...	+PREV ptr
  1690  12b4 a748               	lda [ptr]
  1691  12b6 29ff00             	and #$00ff
  1692  12b9 c90d00             	cmp #13
  1693  12bc f00e               	beq .r
  1694  12be a550d002c652c650   	+DEC32 t0
  1695  12c6 a5500552           	+ZERO32 t0
  1696  12ca d0cc               	bne .l
  1697                          .r:
  1698  12cc 60                 	rts
  1699                          
  1700                          ; the end of the line holding t0 (its return, or the end of the text) -> t0. Changes ptr
  1701                          	!zone lineend
  1702                          lineend:
  1703  12cd 18a54465508548a5...	+PHYS t0, ptr
  1704                          .l:
  1705  12f3 a552c506d004a550...	+CMP32 t0, len
  1706  12fd b02c               	bcs .r
  1707  12ff a748               	lda [ptr]
  1708  1301 29ff00             	and #$00ff
  1709  1304 c90d00             	cmp #13
  1710  1307 f022               	beq .r
  1711  1309 e648d002e64aa54a...	+NEXT ptr
  1712  1323 e650d002e652       	+INC32 t0
  1713  1329 80c8               	bra .l
  1714                          .r:
  1715  132b 60                 	rts
  1716                          
  1717                          ; is there room for t1 more bytes? carry clear if so, else "Buffer full" and carry set.
  1718                          ; Changes t5 only
  1719                          	!zone room
  1720                          room:
  1721  132c 38a500e5048564a5...	+SUB32 size, len, t5
  1722  1339 a564d002c666c664   	+DEC32 t5
  1723  1341 a566c556d004a564...	+CMP32 t5, t1
  1724  134b 9002               	bcc .no
  1725  134d 18                 	clc
  1726  134e 60                 	rts
  1727                          .no:
  1728  134f a9ec1a8530a91e00...	+MSG m_full
  1729  1359 38                 	sec
  1730  135a 60                 	rts
  1731                          
  1732                          ; the gap to t0 (moving the text between there and where it was). Keeps t0-t5
  1733                          	!zone gapto
  1734                          gapto:
  1735  135b a552c59ad004a550...	+CMP32 t0, gs
  1736  1365 d001               	bne +
  1737  1367 60                 	rts
  1738  1368 9054               +	bcc .dn
  1739  136a a59c059e           	+ZERO32 gl			; later: the text after the gap comes down
  1740  136e d003               	bne +
  1741  1370 4c1114             	jmp .s
  1742                          +
  1743  1373 18a5446598854ca5...	+ADD32 buf, gs, ptr2
  1744  1380 18a54c659c8548a5...	+ADD32 ptr2, gl, ptr
  1745  138d 38a550e5988568a5...	+SUB32 t0, gs, t6
  1746                          .f:
  1747  139a e220               	+A8
  1748  139c a748               	lda [ptr]
  1749  139e 874c               	sta [ptr2]
  1750  13a0 c220               	+A16
  1751  13a2 e648d002e64a       	+INC32 ptr
  1752  13a8 e64cd002e64e       	+INC32 ptr2
  1753  13ae a568d002c66ac668   	+DEC32 t6
  1754  13b6 a568056a           	+ZERO32 t6
  1755  13ba d0de               	bne .f
  1756  13bc 8053               	bra .s
  1757                          .dn:
  1758  13be a59c059e           	+ZERO32 gl			; sooner: the text before the gap goes up
  1759  13c2 f04d               	beq .s
  1760  13c4 18a54465988548a5...	+ADD32 buf, gs, ptr
  1761  13d1 18a548659c854ca5...	+ADD32 ptr, gl, ptr2
  1762  13de 38a598e5508568a5...	+SUB32 gs, t0, t6
  1763                          .b:
  1764  13eb a548d002c64ac648   	+DEC32 ptr
  1765  13f3 a54cd002c64ec64c   	+DEC32 ptr2
  1766  13fb e220               	+A8
  1767  13fd a748               	lda [ptr]
  1768  13ff 874c               	sta [ptr2]
  1769  1401 c220               	+A16
  1770  1403 a568d002c66ac668   	+DEC32 t6
  1771  140b a568056a           	+ZERO32 t6
  1772  140f d0da               	bne .b
  1773                          .s:
  1774  1411 a5508598a552859a   	+LD32 t0, gs
  1775                          ; gsa and gea from gs and gl
  1776                          setga:
  1777  1419 18a544659885a0a5...	+ADD32 buf, gs, gsa
  1778  1426 18a5a0659c85a4a5...	+ADD32 gsa, gl, gea
  1779  1433 60                 	rts
  1780                          
  1781                          ; make room for t1 bytes at t0: the gap goes there and they come out of it, so they're at
  1782                          ; buf + t0 on (the block moves with the text after them). Keeps t0-t5
  1783                          	!zone gap
  1784                          gap:
  1785  1434 205b13             	jsr gapto
  1786  1437 18a59865548598a5...	+ADD32 gs, t1, gs
  1787  1444 38a59ce554859ca5...	+SUB32 gl, t1, gl
  1788  1451 18a50465548504a5...	+ADD32 len, t1, len
  1789  145e 201914             	jsr setga
  1790  1461 a51ec552d004a51c...	+CMP32 bks, t0			; a block that starts here or later moves
  1791  146b 900d               	bcc .g1
  1792  146d 18a51c6554851ca5...	+ADD32 bks, t1, bks
  1793                          .g1:
  1794  147a a522c552d004a520...	+CMP32 bke, t0			; one that ends after here grows or moves
  1795  1484 f00f               	beq .g2
  1796  1486 900d               	bcc .g2
  1797  1488 18a52065548520a5...	+ADD32 bke, t1, bke
  1798                          .g2:
  1799  1495 60                 	rts
  1800                          
  1801                          ; t1 bytes at t0 go: the gap goes there and takes them in (the block and the top of the
  1802                          ; screen follow). Keeps t0, t1
  1803                          	!zone cut
  1804                          cut:
  1805  1496 a5540556           	+ZERO32 t1
  1806  149a d001               	bne .go
  1807  149c 60                 	rts
  1808                          .go:
  1809  149d 205b13             	jsr gapto
  1810  14a0 18a59c6554859ca5...	+ADD32 gl, t1, gl
  1811  14ad 38a504e5548504a5...	+SUB32 len, t1, len
  1812  14ba 201914             	jsr setga
  1813  14bd 18a55065548558a5...	+ADD32 t0, t1, t2		; the end of what went
  1814  14ca a21c00             	ldx #bks
  1815  14cd 200015             	jsr .adj
  1816  14d0 a22000             	ldx #bke
  1817  14d3 200015             	jsr .adj
  1818  14d6 a552c50ed004a550...	+CMP32 t0, top
  1819  14e0 b01d               	bcs .r
  1820  14e2 a20c00             	ldx #top			; before the top of the screen
  1821  14e5 200015             	jsr .adj
  1822  14e8 d450               	pei (t0)
  1823  14ea d452               	pei (t0+2)
  1824  14ec d454               	pei (t1)
  1825  14ee d456               	pei (t1+2)
  1826  14f0 203115             	jsr fixtop
  1827  14f3 68                 	pla
  1828  14f4 8556               	sta t1+2
  1829  14f6 68                 	pla
  1830  14f7 8554               	sta t1
  1831  14f9 68                 	pla
  1832  14fa 8552               	sta t0+2
  1833  14fc 68                 	pla
  1834  14fd 8550               	sta t0
  1835                          .r:
  1836  14ff 60                 	rts
  1837                          .adj:					; a position at X: after the end moves down, inside goes
  1838  1500 b502               	lda 2,x				; to the start
  1839  1502 c55a               	cmp t2+2
  1840  1504 d004               	bne +
  1841  1506 b500               	lda 0,x
  1842  1508 c558               	cmp t2
  1843  150a 900e               +	bcc .a1
  1844  150c 38                 	sec
  1845  150d b500               	lda 0,x
  1846  150f e554               	sbc t1
  1847  1511 9500               	sta 0,x
  1848  1513 b502               	lda 2,x
  1849  1515 e556               	sbc t1+2
  1850  1517 9502               	sta 2,x
  1851  1519 60                 	rts
  1852                          .a1:
  1853  151a b502               	lda 2,x
  1854  151c c552               	cmp t0+2
  1855  151e d004               	bne +
  1856  1520 b500               	lda 0,x
  1857  1522 c550               	cmp t0
  1858  1524 f00a               +	beq .a2
  1859  1526 9008               	bcc .a2
  1860  1528 a550               	lda t0
  1861  152a 9500               	sta 0,x
  1862  152c a552               	lda t0+2
  1863  152e 9502               	sta 2,x
  1864                          .a2:
  1865  1530 60                 	rts
  1866                          
  1867                          ; the top of the screen back on the start of a line, and its line number counted
  1868                          ; (after the text before it changed)
  1869                          	!zone fixtop
  1870                          fixtop:
  1871  1531 a50ec506d004a50c...	+CMP32 top, len
  1872  153b f00a               	beq .a
  1873  153d 9008               	bcc .a
  1874  153f a504850ca506850e   	+LD32 len, top
  1875                          .a:
  1876  1547 a50c8550a50e8552   	+LD32 top, t0
  1877  154f 206c12             	jsr linestart
  1878  1552 a550850ca552850e   	+LD32 t0, top
  1879  155a 64546456           	+CLR32 t1
  1880  155e 6458645a           	+CLR32 t2
  1881  1562 18a54465588548a5...	+PHYS t2, ptr
  1882  1588 a5508558a552855a   	+LD32 t0, t2
  1883                          .c:
  1884  1590 a558055a           	+ZERO32 t2
  1885  1594 f034               	beq .e
  1886  1596 a748               	lda [ptr]
  1887  1598 29ff00             	and #$00ff
  1888  159b c90d00             	cmp #13
  1889  159e d006               	bne .n
  1890  15a0 e654d002e656       	+INC32 t1
  1891                          .n:
  1892  15a6 e648d002e64aa54a...	+NEXT ptr
  1893  15c0 a558d002c65ac658   	+DEC32 t2
  1894  15c8 80c6               	bra .c
  1895                          .e:
  1896  15ca a5548510a5568512   	+LD32 t1, topln
  1897  15d2 60                 	rts
  1898                          
  1899                          ; ---------------------------------------------------------------- the screen
  1900                          
  1901                          ; move the top of the screen and the left column so the cursor is on the screen; work
  1902                          ; out row and col
  1903                          	!zone visible
  1904                          visible:
  1905  15d3 a5088550a50a8552   	+LD32 cur, t0
  1906  15db 206c12             	jsr linestart
  1907  15de a550855ca552855e   	+LD32 t0, t3			; the cursor's line
  1908                          .u:
  1909  15e6 a50ec55ed004a50c...	+CMP32 top, t3			; above the top: the top goes up a line at a time
  1910  15f0 f027               	beq .d
  1911  15f2 9025               	bcc .d
  1912  15f4 a50c8550a50e8552   	+LD32 top, t0
  1913  15fc a550d002c652c650   	+DEC32 t0
  1914  1604 206c12             	jsr linestart
  1915  1607 a550850ca552850e   	+LD32 t0, top
  1916  160f a510d002c612c610   	+DEC32 topln
  1917  1617 80cd               	bra .u
  1918                          .d:
  1919  1619 64606462           	+CLR32 t4			; the rows from the top to the cursor's line
  1920  161d a50c8550a50e8552   	+LD32 top, t0
  1921                          .c:
  1922  1625 a552c55ed004a550...	+CMP32 t0, t3
  1923  162f b011               	bcs .s
  1924  1631 20cd12             	jsr lineend
  1925  1634 e650d002e652       	+INC32 t0
  1926  163a e660d002e662       	+INC32 t4
  1927  1640 80e3               	bra .c
  1928                          .s:
  1929  1642 a562               	lda t4+2			; below the bottom: the top comes down
  1930  1644 d007               	bne .dn
  1931  1646 a560               	lda t4
  1932  1648 c92100             	cmp #ROWS
  1933  164b 9029               	bcc .h
  1934                          .dn:
  1935  164d a50c8550a50e8552   	+LD32 top, t0
  1936  1655 20cd12             	jsr lineend
  1937  1658 e650d002e652       	+INC32 t0
  1938  165e a550850ca552850e   	+LD32 t0, top
  1939  1666 e610d002e612       	+INC32 topln
  1940  166c a560d002c662c660   	+DEC32 t4
  1941  1674 80cc               	bra .s
  1942                          .h:
  1943  1676 a5608524a5628526   	+LD32 t4, row
  1944  167e 38a508e55c8528a5...	+SUB32 cur, t3, col
  1945  168b a52ac516d004a528...	+CMP32 col, lcol		; the column: on the screen, or the screen moves
  1946  1695 901b               	bcc .x				; (to have the cursor 60 columns in)
  1947  1697 18                 	clc
  1948  1698 a514               	lda lcol
  1949  169a 695000             	adc #COLS
  1950  169d 8564               	sta t5
  1951  169f a516               	lda lcol+2
  1952  16a1 690000             	adc #0
  1953  16a4 8566               	sta t5+2
  1954  16a6 a52ac566d004a528...	+CMP32 col, t5
  1955  16b0 901d               	bcc .r
  1956                          .x:
  1957  16b2 38                 	sec
  1958  16b3 a528               	lda col
  1959  16b5 e93c00             	sbc #60
  1960  16b8 8564               	sta t5
  1961  16ba a52a               	lda col+2
  1962  16bc e90000             	sbc #0
  1963  16bf 8566               	sta t5+2
  1964  16c1 b004               	bcs .y
  1965  16c3 64646466           	+CLR32 t5
  1966                          .y:
  1967  16c7 a5648514a5668516   	+LD32 t5, lcol
  1968                          .r:
  1969  16cf 60                 	rts
  1970                          
  1971                          ; draw the text, the status bar and the cursor
  1972                          	!zone render
  1973                          render:
  1974  16d0 18a544650c8548a5...	+PHYS top, ptr
  1975  16f6 a50c8554a50e8556   	+LD32 top, t1			; where the row starts in the text
  1976  16fe 6488               	stz eot				; past the end of the text
  1977  1700 648e               	stz vrow			; the row
  1978  1702 a20000             	ldx #0				; where it is in the video memory
  1979                          .row:
  1980  1705 a58e               	lda vrow
  1981  1707 c92100             	cmp #ROWS
  1982  170a 9003               	bcc +
  1983  170c 4c7318             	jmp .stat
  1984  170f 648c               +	stz vx				; the column on the screen
  1985  1711 a588               	lda eot
  1986  1713 f003               	beq +
  1987  1715 4ce617             	jmp .fill
  1988  1718 a5148558a516855a   +	+LD32 lcol, t2			; the columns left of the screen
  1989                          .sk:
  1990  1720 a558055a           	+ZERO32 t2
  1991  1724 f040               	beq .ch
  1992  1726 a556c506d004a554...	+CMP32 t1, len
  1993  1730 b034               	bcs .ch
  1994  1732 a748               	lda [ptr]
  1995  1734 29ff00             	and #$00ff
  1996  1737 c90d00             	cmp #13
  1997  173a f02a               	beq .ch
  1998  173c e648d002e64aa54a...	+NEXT ptr
  1999  1756 e654d002e656       	+INC32 t1
  2000  175c a558d002c65ac658   	+DEC32 t2
  2001  1764 80ba               	bra .sk
  2002                          .ch:
  2003  1766 a58c               	lda vx
  2004  1768 c95000             	cmp #COLS
  2005  176b 9003               	bcc +
  2006  176d 4cf917             	jmp .long
  2007  1770 a556c506d004a554...+	+CMP32 t1, len
  2008  177a 9003               	bcc +
  2009  177c 4ce117             	jmp .eot
  2010  177f a57a               +	lda norm			; the block inverted
  2011  1781 855c               	sta t3
  2012  1783 a570               	lda blk
  2013  1785 f01c               	beq .na
  2014  1787 a556c51ed004a554...	+CMP32 t1, bks
  2015  1791 9010               	bcc .na
  2016  1793 a556c522d004a554...	+CMP32 t1, bke
  2017  179d b004               	bcs .na
  2018  179f a57c               	lda inv
  2019  17a1 855c               	sta t3
  2020                          .na:
  2021  17a3 a748               	lda [ptr]
  2022  17a5 29ff00             	and #$00ff
  2023  17a8 8560               	sta t4
  2024  17aa e648d002e64aa54a...	+NEXT ptr
  2025  17c4 e654d002e656       	+INC32 t1
  2026  17ca a560               	lda t4
  2027  17cc c90d00             	cmp #13
  2028  17cf f005               	beq .cr
  2029  17d1 205d18             	jsr .put
  2030  17d4 8090               	bra .ch
  2031                          .cr:
  2032  17d6 a572               	lda showcr			; a return: its symbol (character $0D)
  2033  17d8 f00c               	beq .fill
  2034  17da a560               	lda t4
  2035  17dc 205d18             	jsr .put
  2036  17df 8005               	bra .fill
  2037                          .eot:
  2038  17e1 a90100             	lda #1
  2039  17e4 8588               	sta eot
  2040                          .fill:
  2041  17e6 a57a               	lda norm
  2042  17e8 855c               	sta t3
  2043                          .f:
  2044  17ea a58c               	lda vx
  2045  17ec c95000             	cmp #COLS
  2046  17ef b067               	bcs .next
  2047  17f1 a92000             	lda #' '
  2048  17f4 205d18             	jsr .put
  2049  17f7 80f1               	bra .f
  2050                          .long:					; the rest of the line is right of the screen
  2051  17f9 a556c506d004a554...	+CMP32 t1, len
  2052  1803 b04e               	bcs .le
  2053  1805 a748               	lda [ptr]
  2054  1807 29ff00             	and #$00ff
  2055  180a c90d00             	cmp #13
  2056  180d f022               	beq .lc
  2057  180f e648d002e64aa54a...	+NEXT ptr
  2058  1829 e654d002e656       	+INC32 t1
  2059  182f 80c8               	bra .long
  2060                          .lc:
  2061  1831 e648d002e64aa54a...	+NEXT ptr
  2062  184b e654d002e656       	+INC32 t1
  2063  1851 8005               	bra .next
  2064                          .le:
  2065  1853 a90100             	lda #1
  2066  1856 8588               	sta eot
  2067                          .next:
  2068  1858 e68e               	inc vrow
  2069  185a 4c0517             	jmp .row
  2070                          .put:					; the character A in the color t3, at X
  2071  185d 29ff00             	and #$00ff
  2072  1860 8564               	sta t5
  2073  1862 a55c               	lda t3
  2074  1864 eb                 	xba
  2075  1865 2900ff             	and #$ff00
  2076  1868 0564               	ora t5
  2077  186a 9f000018           	sta VID,x
  2078  186e e8                 	inx
  2079  186f e8                 	inx
  2080  1870 e68c               	inc vx
  2081  1872 60                 	rts
  2082                          .stat:
  2083  1873 208a18             	jsr status
  2084  1876 e220               	+A8
  2085  1878 a528               	lda col
  2086  187a 38                 	sec
  2087  187b e514               	sbc lcol
  2088  187d 8f14fc1b           	sta IO_CON_CURSORH
  2089  1881 a524               	lda row
  2090  1883 8f15fc1b           	sta IO_CON_CURSORV
  2091  1887 c220               	+A16
  2092  1889 60                 	rts
  2093                          
  2094                          ; the status bar: a message, the ^O or ^Q menu, or where the cursor is
  2095                          	!zone status
  2096                          status:
  2097  188a a20000             	ldx #0				; X: where it is in E_SBUF
  2098  188d a5300532           	+ZERO32 msg
  2099  1891 f00e               	beq .pf
  2100  1893 a530854ca532854e   	+LD32 msg, ptr2
  2101  189b 20fe1a             	jsr sstr
  2102  189e 4c8319             	jmp .pad
  2103                          .pf:
  2104  18a1 a578               	lda pfx
  2105  18a3 f021               	beq .n
  2106  18a5 a9ee19854ca91e00...	+TXT omenu, ptr2
  2107  18af a578               	lda pfx
  2108  18b1 c94f00             	cmp #'O'
  2109  18b4 f00a               	beq .m
  2110  18b6 a93d1a854ca91e00...	+TXT qmenu, ptr2
  2111                          .m:
  2112  18c0 20fe1a             	jsr sstr
  2113  18c3 4c8319             	jmp .pad
  2114                          .n:
  2115  18c6 a9b519854ca91e00...	+TXT st_ln, ptr2
  2116  18d0 20fe1a             	jsr sstr
  2117  18d3 18a51065248550a5...	+ADD32 topln, row, t0
  2118  18e0 e650d002e652       	+INC32 t0
  2119  18e6 202a1b             	jsr sdec
  2120  18e9 a9bb19854ca91e00...	+TXT st_co, ptr2
  2121  18f3 20fe1a             	jsr sstr
  2122  18f6 a5288550a52a8552   	+LD32 col, t0
  2123  18fe e650d002e652       	+INC32 t0
  2124  1904 202a1b             	jsr sdec
  2125  1907 a9c219854ca91e00...	+TXT st_le, ptr2
  2126  1911 20fe1a             	jsr sstr
  2127  1914 a5048550a5068552   	+LD32 len, t0
  2128  191c 202a1b             	jsr sdec
  2129  191f a9c919854ca91e00...	+TXT st_fr, ptr2
  2130  1929 20fe1a             	jsr sstr
  2131  192c 38a500e5048550a5...	+SUB32 size, len, t0
  2132  1939 a550d002c652c650   	+DEC32 t0
  2133  1941 202a1b             	jsr sdec
  2134  1944 a9d119854ca91e00...	+TXT st_in, ptr2
  2135  194e a574               	lda ins
  2136  1950 d00a               	bne .i
  2137  1952 a9d719854ca91e00...	+TXT st_ov, ptr2
  2138                          .i:
  2139  195c 20fe1a             	jsr sstr
  2140  195f a572               	lda showcr
  2141  1961 f00d               	beq .nc
  2142  1963 a9dd19854ca91e00...	+TXT st_cr, ptr2
  2143  196d 20fe1a             	jsr sstr
  2144                          .nc:
  2145  1970 a94500             	lda #69
  2146  1973 20151b             	jsr spad
  2147  1976 a9e219854ca91e00...	+TXT st_mn, ptr2
  2148  1980 20fe1a             	jsr sstr
  2149                          .pad:
  2150  1983 a95000             	lda #COLS
  2151  1986 20151b             	jsr spad
  2152                          ; put the 80 characters of E_SBUF on the status row
  2153                          srow:
  2154  1989 a9e0ca             	lda #E_SBUF & $ffff
  2155  198c 854c               	sta ptr2
  2156  198e a91700             	lda #E_SBUF >> 16
  2157  1991 854e               	sta ptr2+2
  2158  1993 a57c               	lda inv
  2159  1995 eb                 	xba
  2160  1996 2900ff             	and #$ff00
  2161  1999 8568               	sta t6
  2162  199b a00000             	ldy #0
  2163  199e a2a014             	ldx #ROWS*COLS*2
  2164  19a1 b74c               -	lda [ptr2],y
  2165  19a3 29ff00             	and #$00ff
  2166  19a6 0568               	ora t6
  2167  19a8 9f000018           	sta VID,x
  2168  19ac e8                 	inx
  2169  19ad e8                 	inx
  2170  19ae c8                 	iny
  2171  19af c05000             	cpy #COLS
  2172  19b2 90ed               	bcc -
  2173  19b4 60                 	rts
  2174                          
  2175                          st_ln:
  2176  19b5 4c696e652000       	!tx "Line ",0
  2177                          st_co:
  2178  19bb 2020436f6c2000     	!tx "  Col ",0
  2179                          st_le:
  2180  19c2 20204c656e2000     	!tx "  Len ",0
  2181                          st_fr:
  2182  19c9 2020467265652000   	!tx "  Free ",0
  2183                          st_in:
  2184  19d1 2020496e7300       	!tx "  Ins",0
  2185                          st_ov:
  2186  19d7 20204f767200       	!tx "  Ovr",0
  2187                          st_cr:
  2188  19dd 2020435200         	!tx "  CR",0
  2189                          st_mn:
  2190  19e2 5e4f205e51206d65...	!tx "^O ^Q menus",0
  2191                          omenu:
  2192  19ee 5e4f204220626567...	!tx "^O B begin K end H hide C copy V move Y del R read S save W write D CRs X exit",0
  2193                          qmenu:
  2194  1a3d 5e51205320737461...	!tx "^Q S start of line D end of line R top C bottom Y delete to end F find",0
  2195                          s_find:
  2196  1a84 46696e643a2000     	!tx "Find: ",0
  2197                          s_read:
  2198  1a8b 526561642066696c...	!tx "Read file: ",0
  2199                          s_save:
  2200  1a97 536176652061733a...	!tx "Save as: ",0
  2201                          s_write:
  2202  1aa1 5772697465207468...	!tx "Write the block to: ",0
  2203                          s_err:
  2204  1ab6 4572726f72202400   	!tx "Error $",0
  2205                          m_nf:
  2206  1abe 4e6f7420666f756e...	!tx "Not found",0
  2207                          m_noblk:
  2208  1ac8 4e6f20626c6f636b...	!tx "No block",0
  2209                          m_inblk:
  2210  1ad1 5468652063757273...	!tx "The cursor is in the block",0
  2211                          m_full:
  2212  1aec 4275666665722066...	!tx "Buffer full",0
  2213                          m_saved:
  2214  1af8 536176656400       	!tx "Saved",0
  2215                          
  2216                          ; the zero terminated string at ptr2 to E_SBUF at X (X moves on). Changes Y
  2217                          sstr:
  2218  1afe a00000             	ldy #0
  2219  1b01 b74c               -	lda [ptr2],y
  2220  1b03 29ff00             	and #$00ff
  2221  1b06 f00c               	beq +
  2222  1b08 e220               	+A8
  2223  1b0a 9fe0ca17           	sta E_SBUF,x
  2224  1b0e c220               	+A16
  2225  1b10 e8                 	inx
  2226  1b11 c8                 	iny
  2227  1b12 80ed               	bra -
  2228  1b14 60                 +	rts
  2229                          
  2230                          ; spaces to E_SBUF up to column A (X moves on)
  2231                          spad:
  2232  1b15 8564               	sta t5
  2233  1b17 e464               -	cpx t5
  2234  1b19 b00e               	bcs +
  2235  1b1b a92000             	lda #' '
  2236  1b1e e220               	+A8
  2237  1b20 9fe0ca17           	sta E_SBUF,x
  2238  1b24 c220               	+A16
  2239  1b26 e8                 	inx
  2240  1b27 80ee               	bra -
  2241  1b29 60                 +	rts
  2242                          
  2243                          ; t0 (unsigned) in decimal to E_SBUF at X (X moves on). Changes t0, t4, t5, Y
  2244                          	!zone sdec
  2245                          sdec:
  2246  1b2a 6464               	stz t5				; a digit was put
  2247  1b2c a00000             	ldy #0
  2248                          .l:
  2249  1b2f c02400             	cpy #36
  2250  1b32 f044               	beq .one
  2251  1b34 a93000             	lda #'0'
  2252  1b37 8560               	sta t4
  2253                          .s:
  2254  1b39 a552               	lda t0+2
  2255  1b3b d98a1b             	cmp pow10+2,y
  2256  1b3e d005               	bne +
  2257  1b40 a550               	lda t0
  2258  1b42 d9881b             	cmp pow10,y
  2259  1b45 9013               +	bcc .d
  2260  1b47 38                 	sec
  2261  1b48 a550               	lda t0
  2262  1b4a f9881b             	sbc pow10,y
  2263  1b4d 8550               	sta t0
  2264  1b4f a552               	lda t0+2
  2265  1b51 f98a1b             	sbc pow10+2,y
  2266  1b54 8552               	sta t0+2
  2267  1b56 e660               	inc t4
  2268  1b58 80df               	bra .s
  2269                          .d:
  2270  1b5a a560               	lda t4
  2271  1b5c c93000             	cmp #'0'
  2272  1b5f d004               	bne .p
  2273  1b61 a564               	lda t5
  2274  1b63 f00d               	beq .n
  2275                          .p:
  2276  1b65 e664               	inc t5
  2277  1b67 a560               	lda t4
  2278  1b69 e220               	+A8
  2279  1b6b 9fe0ca17           	sta E_SBUF,x
  2280  1b6f c220               	+A16
  2281  1b71 e8                 	inx
  2282                          .n:
  2283  1b72 c8                 	iny
  2284  1b73 c8                 	iny
  2285  1b74 c8                 	iny
  2286  1b75 c8                 	iny
  2287  1b76 80b7               	bra .l
  2288                          .one:
  2289  1b78 a550               	lda t0
  2290  1b7a 18                 	clc
  2291  1b7b 693000             	adc #'0'
  2292  1b7e e220               	+A8
  2293  1b80 9fe0ca17           	sta E_SBUF,x
  2294  1b84 c220               	+A16
  2295  1b86 e8                 	inx
  2296  1b87 60                 	rts
  2297                          pow10:
  2298  1b88 00ca9a3b00e1f505...	!32 1000000000, 100000000, 10000000, 1000000, 100000, 10000, 1000, 100, 10
  2299                          
  2300                          ; ask for a line in the status bar: prmt = the prompt (in this bank), pin = the counted
  2301                          ; string to edit (up to 64 characters; it starts as it is). Return takes it (carry clear),
  2302                          ; Escape doesn't (carry set). Delete and the left arrow rub out
  2303                          	!zone prompt
  2304                          prompt:
  2305                          .draw:
  2306  1bac a20000             	ldx #0
  2307  1baf a590               	lda prmt
  2308  1bb1 854c               	sta ptr2
  2309  1bb3 a91e00             	lda #EDB
  2310  1bb6 854e               	sta ptr2+2
  2311  1bb8 20fe1a             	jsr sstr
  2312  1bbb a794               	lda [pin]
  2313  1bbd 29ff00             	and #$00ff
  2314  1bc0 8564               	sta t5
  2315  1bc2 a00100             	ldy #1
  2316                          .cl:
  2317  1bc5 a564               	lda t5
  2318  1bc7 f010               	beq .ce
  2319  1bc9 b794               	lda [pin],y
  2320  1bcb e220               	+A8
  2321  1bcd 9fe0ca17           	sta E_SBUF,x
  2322  1bd1 c220               	+A16
  2323  1bd3 e8                 	inx
  2324  1bd4 c8                 	iny
  2325  1bd5 c664               	dec t5
  2326  1bd7 80ec               	bra .cl
  2327                          .ce:
  2328  1bd9 868c               	stx vx				; the cursor
  2329  1bdb a95000             	lda #COLS
  2330  1bde 20151b             	jsr spad
  2331  1be1 208919             	jsr srow
  2332  1be4 e220               	+A8
  2333  1be6 a58c               	lda vx
  2334  1be8 8f14fc1b           	sta IO_CON_CURSORH
  2335  1bec a921               	lda #ROWS
  2336  1bee 8f15fc1b           	sta IO_CON_CURSORV
  2337  1bf2 c220               	+A16
  2338  1bf4 206402             	jsr getkey
  2339  1bf7 c90d00             	cmp #13
  2340  1bfa f042               	beq .ok
  2341  1bfc c91b00             	cmp #$1b
  2342  1bff f03f               	beq .can
  2343  1c01 c90800             	cmp #8
  2344  1c04 f024               	beq .bs
  2345  1c06 c97f00             	cmp #$7f
  2346  1c09 f01f               	beq .bs
  2347  1c0b c92000             	cmp #$20
  2348  1c0e 909c               	bcc .draw
  2349  1c10 a794               	lda [pin]
  2350  1c12 29ff00             	and #$00ff
  2351  1c15 c94000             	cmp #64
  2352  1c18 b092               	bcs .draw
  2353  1c1a 1a                 	inc
  2354  1c1b a8                 	tay
  2355  1c1c e220               	+A8
  2356  1c1e a58a               	lda key
  2357  1c20 9794               	sta [pin],y
  2358  1c22 98                 	tya
  2359  1c23 8794               	sta [pin]
  2360  1c25 c220               	+A16
  2361  1c27 4cac1b             	jmp .draw
  2362                          .bs:
  2363  1c2a a794               	lda [pin]
  2364  1c2c 29ff00             	and #$00ff
  2365  1c2f d003               	bne +
  2366  1c31 4cac1b             	jmp .draw
  2367  1c34 3a                 +	dec
  2368  1c35 e220               	+A8
  2369  1c37 8794               	sta [pin]
  2370  1c39 c220               	+A16
  2371  1c3b 4cac1b             	jmp .draw
  2372                          .ok:
  2373  1c3e 18                 	clc
  2374  1c3f 60                 	rts
  2375                          .can:
  2376  1c40 38                 	sec
  2377  1c41 60                 	rts
  2378                          
  2379                          edend
  2380                          !if edend > $10000 {
  2381                          	!error "the editor doesn't fit in bank $1E"
  2382                          }
