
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
   299                          	+ZERO32 size

; ******** macro from edit816.a
   171                          .r
   172  0075 a500                lda .r
   173  0077 0502                ora .r+2

; ******** Source: edit816.a
   300  0079 d014               	bne .go
   301  007b a00600             	ldy #6				; no room at all: a length of 0
   302  007e a90000             	lda #0
   303  0081 972c               	sta [tbl],y
   304                          	+A8

; ******** macro from edit816.a
   116  0083 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   305  0085 a00800             	ldy #8
   306  0088 972c               	sta [tbl],y
   307                          	+A16

; ******** macro from edit816.a
   120  008a c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   308  008c 4c5902             	jmp edret
   309                          .go:
   310                          	+LD32 size, t1			;

; ******** macro from edit816.a
   127                          .s,.r
   128  008f a500                lda .s
   129  0091 8554                sta .r
   130  0093 a502                lda .s+2
   131  0095 8556                sta .r+2

; ******** Source: edit816.a
   310                           the longest text
   311                          	+DEC32 t1

; ******** macro from edit816.a
   165                          .r
   166  0097 a554                lda .r
   167  0099 d002                bne +
   168  009b c656                dec .r+2
   169  009d c654               + dec .r

; ******** Source: edit816.a
   312                          	+CLR32 t0

; ******** macro from edit816.a
   123                          .r
   124  009f 6450                stz .r
   125  00a1 6452                stz .r+2

; ******** Source: edit816.a
   313                          	+LD32 buf, ptr

; ******** macro from edit816.a
   127                          .s,.r
   128  00a3 a544                lda .s
   129  00a5 8548                sta .r
   130  00a7 a546                lda .s+2
   131  00a9 854a                sta .r+2

; ******** Source: edit816.a
   314                          .z:
   315                          	+CMP32 t0, t1

; ******** macro from edit816.a
   151                          .a,.b
   152  00ab a552                lda .a+2
   153  00ad c556                cmp .b+2
   154  00af d004                bne +
   155  00b1 a550                lda .a
   156  00b3 c554                cmp .b
   157                          +

; ******** Source: edit816.a
   316  00b5 b015               	bcs .cut
   317  00b7 a748               	lda [ptr]
   318  00b9 29ff00             	and #$00ff
   319  00bc f016               	beq .len
   320                          	+INC32 ptr

; ******** macro from edit816.a
   159                          .r
   160  00be e648                inc .r
   161  00c0 d002                bne +
   162  00c2 e64a                inc .r+2
   163                          +

; ******** Source: edit816.a
   321                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  00c4 e650                inc .r
   161  00c6 d002                bne +
   162  00c8 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
   322  00ca 80df               	bra .z
   323                          .cut:
   324                          	+A8				;

; ******** macro from edit816.a
   116  00cc e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   324                           (no zero: it ends where the buffer does)
   325  00ce a900               	lda #0
   326  00d0 8748               	sta [ptr]
   327                          	+A16

; ******** macro from edit816.a
   120  00d2 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   328                          .len:
   329                          	+LD32 t0, len

; ******** macro from edit816.a
   127                          .s,.r
   128  00d4 a550                lda .s
   129  00d6 8504                sta .r
   130  00d8 a552                lda .s+2
   131  00da 8506                sta .r+2

; ******** Source: edit816.a
   330                          	+LD32 len, gs			;

; ******** macro from edit816.a
   127                          .s,.r
   128  00dc a504                lda .s
   129  00de 8598                sta .r
   130  00e0 a506                lda .s+2
   131  00e2 859a                sta .r+2

; ******** Source: edit816.a
   330                           the gap: after the text
   331                          	+SUB32 size, len, gl

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  00e4 38                  sec
   144  00e5 a500                lda .a
   145  00e7 e504                sbc .b
   146  00e9 859c                sta .r
   147  00eb a502                lda .a+2
   148  00ed e506                sbc .b+2
   149  00ef 859e                sta .r+2

; ******** Source: edit816.a
   332                          	+DEC32 gl

; ******** macro from edit816.a
   165                          .r
   166  00f1 a59c                lda .r
   167  00f3 d002                bne +
   168  00f5 c69e                dec .r+2
   169  00f7 c69c               + dec .r

; ******** Source: edit816.a
   333  00f9 201914             	jsr setga
   334                          	+CLR32 cur

; ******** macro from edit816.a
   123                          .r
   124  00fc 6408                stz .r
   125  00fe 640a                stz .r+2

; ******** Source: edit816.a
   335                          	+CLR32 top

; ******** macro from edit816.a
   123                          .r
   124  0100 640c                stz .r
   125  0102 640e                stz .r+2

; ******** Source: edit816.a
   336                          	+CLR32 topln

; ******** macro from edit816.a
   123                          .r
   124  0104 6410                stz .r
   125  0106 6412                stz .r+2

; ******** Source: edit816.a
   337                          	+CLR32 lcol

; ******** macro from edit816.a
   123                          .r
   124  0108 6414                stz .r
   125  010a 6416                stz .r+2

; ******** Source: edit816.a
   338                          	+CLR32 goal

; ******** macro from edit816.a
   123                          .r
   124  010c 6418                stz .r
   125  010e 641a                stz .r+2

; ******** Source: edit816.a
   339                          	+CLR32 bks

; ******** macro from edit816.a
   123                          .r
   124  0110 641c                stz .r
   125  0112 641e                stz .r+2

; ******** Source: edit816.a
   340                          	+CLR32 bke

; ******** macro from edit816.a
   123                          .r
   124  0114 6420                stz .r
   125  0116 6422                stz .r+2

; ******** Source: edit816.a
   341                          	+CLR32 msg

; ******** macro from edit816.a
   123                          .r
   124  0118 6430                stz .r
   125  011a 6432                stz .r+2

; ******** Source: edit816.a
   342                          	+CLR32 ref

; ******** macro from edit816.a
   123                          .r
   124  011c 6434                stz .r
   125  011e 6436                stz .r+2

; ******** Source: edit816.a
   343  0120 6470               	stz blk
   344  0122 a90100             	lda #1
   345  0125 8572               	sta showcr
   346  0127 8574               	sta ins
   347  0129 6478               	stz pfx
   348                          	+A8

; ******** macro from edit816.a
   116  012b e220                sep #$20
   117                           !as

; ******** Source: edit816.a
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
   368                          	+A16

; ******** macro from edit816.a
   120  015f c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
   407                          	+A8

; ******** macro from edit816.a
   116  01a3 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   408  01a5 a909               	lda #9
   409  01a7 8f20fc1b           	sta IO_VIDMODE
   410  01ab a980               	lda #$80
   411  01ad 8f16fc1b           	sta IO_CON_CURSOR
   412                          	+A16

; ******** macro from edit816.a
   120  01b1 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   414                          ; the main loop: show the text (unless more keys are waiting), then do a key
   415                          .main:
   416  01b3 20d315             	jsr visible
   417                          	+A8

; ******** macro from edit816.a
   116  01b6 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   418  01b8 af00fc1b           	lda IO_KEYQ_SIZE
   419                          	+A16

; ******** macro from edit816.a
   120  01bc c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   420  01be 29ff00             	and #$00ff
   421  01c1 d003               	bne .k
   422  01c3 20d016             	jsr render
   423                          .k:
   424  01c6 206402             	jsr getkey
   425                          	+CLR32 msg

; ******** macro from edit816.a
   123                          .r
   124  01c9 6430                stz .r
   125  01cb 6432                stz .r+2

; ******** Source: edit816.a
   426  01cd 6476               	stz vert
   427  01cf 209202             	jsr command
   428  01d2 a576               	lda vert
   429  01d4 d0dd               	bne .main
   430                          	+LD32 cur, t0			;

; ******** macro from edit816.a
   127                          .s,.r
   128  01d6 a508                lda .s
   129  01d8 8550                sta .r
   130  01da a50a                lda .s+2
   131  01dc 8552                sta .r+2

; ******** Source: edit816.a
   430                           anything but up and down: the column to keep
   431  01de 206c12             	jsr linestart
   432                          	+SUB32 cur, t0, goal

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  01e1 38                  sec
   144  01e2 a508                lda .a
   145  01e4 e550                sbc .b
   146  01e6 8518                sta .r
   147  01e8 a50a                lda .a+2
   148  01ea e552                sbc .b+2
   149  01ec 851a                sta .r+2

; ******** Source: edit816.a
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
   447                          	+A8

; ******** macro from edit816.a
   116  0205 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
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
   458                          	+A16

; ******** macro from edit816.a
   120  0225 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   459                          	+LD32 len, t0			;

; ******** macro from edit816.a
   127                          .s,.r
   128  0227 a504                lda .s
   129  0229 8550                sta .r
   130  022b a506                lda .s+2
   131  022d 8552                sta .r+2

; ******** Source: edit816.a
   459                           the text joined up again, and a zero after it
   460  022f 205b13             	jsr gapto
   461                          	+PTRAT len, ptr

; ******** macro from edit816.a
   175                          .o,.p
   176                           +ADD32 buf, .o, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0232 18                  clc
   135  0233 a544                lda .a
   136  0235 6504                adc .b
   137  0237 8548                sta .r
   138  0239 a546                lda .a+2
   139  023b 6506                adc .b+2
   140  023d 854a                sta .r+2

; ******** back

; ******** Source: edit816.a
   462                          	+A8

; ******** macro from edit816.a
   116  023f e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   463  0241 a900               	lda #0
   464  0243 8748               	sta [ptr]
   465                          	+A16

; ******** macro from edit816.a
   120  0245 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   466  0247 a00600             	ldy #6
   467  024a a504               	lda len
   468  024c 972c               	sta [tbl],y
   469                          	+A8

; ******** macro from edit816.a
   116  024e e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   470  0250 a00800             	ldy #8
   471  0253 a506               	lda len+2
   472  0255 972c               	sta [tbl],y
   473                          	+A16

; ******** macro from edit816.a
   120  0257 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
   488                          	+A8

; ******** macro from edit816.a
   116  0264 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   489  0266 af00fc1b           -	lda IO_KEYQ_SIZE
   490  026a f0fa               	beq -
   491  026c af01fc1b           	lda IO_KEYQ_WAITING
   492  0270 8f02fc1b           	sta IO_KEYQ_DEQUEUE
   493                          	+A16

; ******** macro from edit816.a
   120  0274 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
   593                          	+A8

; ******** macro from edit816.a
   116  0365 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   594  0367 af00fc1b           	lda IO_KEYQ_SIZE
   595                          	+A16

; ******** macro from edit816.a
   120  036b c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
   628                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  03a3 a508                lda .s
   129  03a5 8550                sta .r
   130  03a7 a50a                lda .s+2
   131  03a9 8552                sta .r+2

; ******** Source: edit816.a
   629  03ab 206c12             	jsr linestart
   630                          	+ZERO32 t0

; ******** macro from edit816.a
   171                          .r
   172  03ae a550                lda .r
   173  03b0 0552                ora .r+2

; ******** Source: edit816.a
   631  03b2 f051               	beq .r				; the first line
   632                          	+LD32 t0, t2

; ******** macro from edit816.a
   127                          .s,.r
   128  03b4 a550                lda .s
   129  03b6 8558                sta .r
   130  03b8 a552                lda .s+2
   131  03ba 855a                sta .r+2

; ******** Source: edit816.a
   633                          	+DEC32 t0

; ******** macro from edit816.a
   165                          .r
   166  03bc a550                lda .r
   167  03be d002                bne +
   168  03c0 c652                dec .r+2
   169  03c2 c650               + dec .r

; ******** Source: edit816.a
   634  03c4 206c12             	jsr linestart			; the line above
   635                          	+SUB32 t2, t0, t1

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  03c7 38                  sec
   144  03c8 a558                lda .a
   145  03ca e550                sbc .b
   146  03cc 8554                sta .r
   147  03ce a55a                lda .a+2
   148  03d0 e552                sbc .b+2
   149  03d2 8556                sta .r+2

; ******** Source: edit816.a
   636                          	+DEC32 t1			;

; ******** macro from edit816.a
   165                          .r
   166  03d4 a554                lda .r
   167  03d6 d002                bne +
   168  03d8 c656                dec .r+2
   169  03da c654               + dec .r

; ******** Source: edit816.a
   636                           its length
   637                          	+LD32 goal, t3

; ******** macro from edit816.a
   127                          .s,.r
   128  03dc a518                lda .s
   129  03de 855c                sta .r
   130  03e0 a51a                lda .s+2
   131  03e2 855e                sta .r+2

; ******** Source: edit816.a
   638                          	+CMP32 t1, t3

; ******** macro from edit816.a
   151                          .a,.b
   152  03e4 a556                lda .a+2
   153  03e6 c55e                cmp .b+2
   154  03e8 d004                bne +
   155  03ea a554                lda .a
   156  03ec c55c                cmp .b
   157                          +

; ******** Source: edit816.a
   639  03ee b008               	bcs .s
   640                          	+LD32 t1, t3

; ******** macro from edit816.a
   127                          .s,.r
   128  03f0 a554                lda .s
   129  03f2 855c                sta .r
   130  03f4 a556                lda .s+2
   131  03f6 855e                sta .r+2

; ******** Source: edit816.a
   641                          .s:
   642                          	+ADD32 t0, t3, cur

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  03f8 18                  clc
   135  03f9 a550                lda .a
   136  03fb 655c                adc .b
   137  03fd 8508                sta .r
   138  03ff a552                lda .a+2
   139  0401 655e                adc .b+2
   140  0403 850a                sta .r+2

; ******** Source: edit816.a
   643                          .r:
   644  0405 60                 	rts
   645                          
   646                          	!zone k_down
   647                          k_down:
   648  0406 a90100             	lda #1
   649  0409 8576               	sta vert
   650                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  040b a508                lda .s
   129  040d 8550                sta .r
   130  040f a50a                lda .s+2
   131  0411 8552                sta .r+2

; ******** Source: edit816.a
   651  0413 20cd12             	jsr lineend
   652                          	+CMP32 t0, len

; ******** macro from edit816.a
   151                          .a,.b
   152  0416 a552                lda .a+2
   153  0418 c506                cmp .b+2
   154  041a d004                bne +
   155  041c a550                lda .a
   156  041e c504                cmp .b
   157                          +

; ******** Source: edit816.a
   653  0420 b047               	bcs .r				; the last line
   654                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  0422 e650                inc .r
   161  0424 d002                bne +
   162  0426 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
   655                          	+LD32 t0, t2			;

; ******** macro from edit816.a
   127                          .s,.r
   128  0428 a550                lda .s
   129  042a 8558                sta .r
   130  042c a552                lda .s+2
   131  042e 855a                sta .r+2

; ******** Source: edit816.a
   655                           the next line
   656  0430 20cd12             	jsr lineend
   657                          	+SUB32 t0, t2, t0		;

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0433 38                  sec
   144  0434 a550                lda .a
   145  0436 e558                sbc .b
   146  0438 8550                sta .r
   147  043a a552                lda .a+2
   148  043c e55a                sbc .b+2
   149  043e 8552                sta .r+2

; ******** Source: edit816.a
   657                           its length
   658                          	+LD32 goal, t3

; ******** macro from edit816.a
   127                          .s,.r
   128  0440 a518                lda .s
   129  0442 855c                sta .r
   130  0444 a51a                lda .s+2
   131  0446 855e                sta .r+2

; ******** Source: edit816.a
   659                          	+CMP32 t0, t3

; ******** macro from edit816.a
   151                          .a,.b
   152  0448 a552                lda .a+2
   153  044a c55e                cmp .b+2
   154  044c d004                bne +
   155  044e a550                lda .a
   156  0450 c55c                cmp .b
   157                          +

; ******** Source: edit816.a
   660  0452 b008               	bcs .s
   661                          	+LD32 t0, t3

; ******** macro from edit816.a
   127                          .s,.r
   128  0454 a550                lda .s
   129  0456 855c                sta .r
   130  0458 a552                lda .s+2
   131  045a 855e                sta .r+2

; ******** Source: edit816.a
   662                          .s:
   663                          	+ADD32 t2, t3, cur

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  045c 18                  clc
   135  045d a558                lda .a
   136  045f 655c                adc .b
   137  0461 8508                sta .r
   138  0463 a55a                lda .a+2
   139  0465 655e                adc .b+2
   140  0467 850a                sta .r+2

; ******** Source: edit816.a
   664                          .r:
   665  0469 60                 	rts
   666                          
   667                          	!zone k_left
   668                          k_left:
   669                          	+ZERO32 cur

; ******** macro from edit816.a
   171                          .r
   172  046a a508                lda .r
   173  046c 050a                ora .r+2

; ******** Source: edit816.a
   670  046e f008               	beq .r
   671                          	+DEC32 cur

; ******** macro from edit816.a
   165                          .r
   166  0470 a508                lda .r
   167  0472 d002                bne +
   168  0474 c60a                dec .r+2
   169  0476 c608               + dec .r

; ******** Source: edit816.a
   672                          .r:
   673  0478 60                 	rts
   674                          
   675                          	!zone k_right
   676                          k_right:
   677                          	+CMP32 cur, len

; ******** macro from edit816.a
   151                          .a,.b
   152  0479 a50a                lda .a+2
   153  047b c506                cmp .b+2
   154  047d d004                bne +
   155  047f a508                lda .a
   156  0481 c504                cmp .b
   157                          +

; ******** Source: edit816.a
   678  0483 b006               	bcs .r
   679                          	+INC32 cur

; ******** macro from edit816.a
   159                          .r
   160  0485 e608                inc .r
   161  0487 d002                bne +
   162  0489 e60a                inc .r+2
   163                          +

; ******** Source: edit816.a
   680                          .r:
   681  048b 60                 	rts
   682                          
   683                          ; ^F: the start of the next word (words end at spaces and returns)
   684                          	!zone k_wright
   685                          k_wright:
   686                          	+LD32 cur, t1

; ******** macro from edit816.a
   127                          .s,.r
   128  048c a508                lda .s
   129  048e 8554                sta .r
   130  0490 a50a                lda .s+2
   131  0492 8556                sta .r+2

; ******** Source: edit816.a
   687                          	+PHYS t1, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0494 18                  clc
   135  0495 a544                lda .a
   136  0497 6554                adc .b
   137  0499 8548                sta .r
   138  049b a546                lda .a+2
   139  049d 6556                adc .b+2
   140  049f 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  04a1 a556                lda .a+2
   153  04a3 c59a                cmp .b+2
   154  04a5 d004                bne +
   155  04a7 a554                lda .a
   156  04a9 c598                cmp .b
   157                          +

; ******** back
   181  04ab 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  04ad 18                  clc
   135  04ae a548                lda .a
   136  04b0 659c                adc .b
   137  04b2 8548                sta .r
   138  04b4 a54a                lda .a+2
   139  04b6 659e                adc .b+2
   140  04b8 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
   688                          .a:
   689                          	+CMP32 t1, len

; ******** macro from edit816.a
   151                          .a,.b
   152  04ba a556                lda .a+2
   153  04bc c506                cmp .b+2
   154  04be d004                bne +
   155  04c0 a554                lda .a
   156  04c2 c504                cmp .b
   157                          +

; ******** Source: edit816.a
   690  04c4 b06e               	bcs .s
   691  04c6 a748               	lda [ptr]
   692  04c8 29ff00             	and #$00ff
   693  04cb c92000             	cmp #' '
   694  04ce f027               	beq .b
   695  04d0 c90d00             	cmp #13
   696  04d3 f022               	beq .b
   697                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  04d5 e648                inc .r
   161  04d7 d002                bne +
   162  04d9 e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  04db a54a                lda .a+2
   153  04dd c5a2                cmp .b+2
   154  04df d004                bne +
   155  04e1 a548                lda .a
   156  04e3 c5a0                cmp .b
   157                          +

; ******** back
   188  04e5 d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  04e7 a5a4                lda .s
   129  04e9 8548                sta .r
   130  04eb a5a6                lda .s+2
   131  04ed 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
   698                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  04ef e654                inc .r
   161  04f1 d002                bne +
   162  04f3 e656                inc .r+2
   163                          +

; ******** Source: edit816.a
   699  04f5 80c3               	bra .a
   700                          .b:
   701                          	+CMP32 t1, len

; ******** macro from edit816.a
   151                          .a,.b
   152  04f7 a556                lda .a+2
   153  04f9 c506                cmp .b+2
   154  04fb d004                bne +
   155  04fd a554                lda .a
   156  04ff c504                cmp .b
   157                          +

; ******** Source: edit816.a
   702  0501 b031               	bcs .s
   703  0503 a748               	lda [ptr]
   704  0505 29ff00             	and #$00ff
   705  0508 c92000             	cmp #' '
   706  050b f005               	beq .n
   707  050d c90d00             	cmp #13
   708  0510 d022               	bne .s
   709                          .n:
   710                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  0512 e648                inc .r
   161  0514 d002                bne +
   162  0516 e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  0518 a54a                lda .a+2
   153  051a c5a2                cmp .b+2
   154  051c d004                bne +
   155  051e a548                lda .a
   156  0520 c5a0                cmp .b
   157                          +

; ******** back
   188  0522 d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  0524 a5a4                lda .s
   129  0526 8548                sta .r
   130  0528 a5a6                lda .s+2
   131  052a 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
   711                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  052c e654                inc .r
   161  052e d002                bne +
   162  0530 e656                inc .r+2
   163                          +

; ******** Source: edit816.a
   712  0532 80c3               	bra .b
   713                          .s:
   714                          	+LD32 t1, cur

; ******** macro from edit816.a
   127                          .s,.r
   128  0534 a554                lda .s
   129  0536 8508                sta .r
   130  0538 a556                lda .s+2
   131  053a 850a                sta .r+2

; ******** Source: edit816.a
   715  053c 60                 	rts
   716                          
   717                          ; ^A: the start of this word, or of the one before
   718                          	!zone k_wleft
   719                          k_wleft:
   720                          	+LD32 cur, t1

; ******** macro from edit816.a
   127                          .s,.r
   128  053d a508                lda .s
   129  053f 8554                sta .r
   130  0541 a50a                lda .s+2
   131  0543 8556                sta .r+2

; ******** Source: edit816.a
   721                          	+PHYS t1, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0545 18                  clc
   135  0546 a544                lda .a
   136  0548 6554                adc .b
   137  054a 8548                sta .r
   138  054c a546                lda .a+2
   139  054e 6556                adc .b+2
   140  0550 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  0552 a556                lda .a+2
   153  0554 c59a                cmp .b+2
   154  0556 d004                bne +
   155  0558 a554                lda .a
   156  055a c598                cmp .b
   157                          +

; ******** back
   181  055c 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  055e 18                  clc
   135  055f a548                lda .a
   136  0561 659c                adc .b
   137  0563 8548                sta .r
   138  0565 a54a                lda .a+2
   139  0567 659e                adc .b+2
   140  0569 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
   722                          .a:
   723                          	+ZERO32 t1

; ******** macro from edit816.a
   171                          .r
   172  056b a554                lda .r
   173  056d 0556                ora .r+2

; ******** Source: edit816.a
   724  056f d003               	bne +
   725  0571 4cfe05             	jmp .s
   726                          +
   727                          	+PREV ptr

; ******** macro from edit816.a
   192                          .p
   193                           +CMP32 .p, gea

; ******** macro from edit816.a
   151                          .a,.b
   152  0574 a54a                lda .a+2
   153  0576 c5a6                cmp .b+2
   154  0578 d004                bne +
   155  057a a548                lda .a
   156  057c c5a4                cmp .b
   157                          +

; ******** back
   194  057e d008                bne +
   195                           +LD32 gsa, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  0580 a5a0                lda .s
   129  0582 8548                sta .r
   130  0584 a5a2                lda .s+2
   131  0586 854a                sta .r+2

; ******** back
   196                          +
   197                           +DEC32 .p

; ******** macro from edit816.a
   165                          .r
   166  0588 a548                lda .r
   167  058a d002                bne +
   168  058c c64a                dec .r+2
   169  058e c648               + dec .r

; ******** back

; ******** Source: edit816.a
   728  0590 a748               	lda [ptr]
   729  0592 29ff00             	and #$00ff
   730  0595 c92000             	cmp #' '
   731  0598 f005               	beq .n
   732  059a c90d00             	cmp #13
   733  059d d00a               	bne .b0
   734                          .n:
   735                          	+DEC32 t1

; ******** macro from edit816.a
   165                          .r
   166  059f a554                lda .r
   167  05a1 d002                bne +
   168  05a3 c656                dec .r+2
   169  05a5 c654               + dec .r

; ******** Source: edit816.a
   736  05a7 80c2               	bra .a
   737                          .b0:
   738                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  05a9 e648                inc .r
   161  05ab d002                bne +
   162  05ad e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  05af a54a                lda .a+2
   153  05b1 c5a2                cmp .b+2
   154  05b3 d004                bne +
   155  05b5 a548                lda .a
   156  05b7 c5a0                cmp .b
   157                          +

; ******** back
   188  05b9 d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  05bb a5a4                lda .s
   129  05bd 8548                sta .r
   130  05bf a5a6                lda .s+2
   131  05c1 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
   739                          .b:
   740                          	+ZERO32 t1

; ******** macro from edit816.a
   171                          .r
   172  05c3 a554                lda .r
   173  05c5 0556                ora .r+2

; ******** Source: edit816.a
   741  05c7 f035               	beq .s
   742                          	+PREV ptr

; ******** macro from edit816.a
   192                          .p
   193                           +CMP32 .p, gea

; ******** macro from edit816.a
   151                          .a,.b
   152  05c9 a54a                lda .a+2
   153  05cb c5a6                cmp .b+2
   154  05cd d004                bne +
   155  05cf a548                lda .a
   156  05d1 c5a4                cmp .b
   157                          +

; ******** back
   194  05d3 d008                bne +
   195                           +LD32 gsa, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  05d5 a5a0                lda .s
   129  05d7 8548                sta .r
   130  05d9 a5a2                lda .s+2
   131  05db 854a                sta .r+2

; ******** back
   196                          +
   197                           +DEC32 .p

; ******** macro from edit816.a
   165                          .r
   166  05dd a548                lda .r
   167  05df d002                bne +
   168  05e1 c64a                dec .r+2
   169  05e3 c648               + dec .r

; ******** back

; ******** Source: edit816.a
   743  05e5 a748               	lda [ptr]
   744  05e7 29ff00             	and #$00ff
   745  05ea c92000             	cmp #' '
   746  05ed f00f               	beq .s
   747  05ef c90d00             	cmp #13
   748  05f2 f00a               	beq .s
   749                          	+DEC32 t1

; ******** macro from edit816.a
   165                          .r
   166  05f4 a554                lda .r
   167  05f6 d002                bne +
   168  05f8 c656                dec .r+2
   169  05fa c654               + dec .r

; ******** Source: edit816.a
   750  05fc 80c5               	bra .b
   751                          .s:
   752                          	+LD32 t1, cur

; ******** macro from edit816.a
   127                          .s,.r
   128  05fe a554                lda .s
   129  0600 8508                sta .r
   130  0602 a556                lda .s+2
   131  0604 850a                sta .r+2

; ******** Source: edit816.a
   753  0606 60                 	rts
   754                          
   755                          ; ^R: a screen up (the text and the cursor move together)
   756                          	!zone k_pgup
   757                          k_pgup:
   758  0607 a92000             	lda #ROWS-1
   759  060a 8568               	sta t6
   760                          .l:
   761                          	+ZERO32 top

; ******** macro from edit816.a
   171                          .r
   172  060c a50c                lda .r
   173  060e 050e                ora .r+2

; ******** Source: edit816.a
   762  0610 f023               	beq .c
   763                          	+LD32 top, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0612 a50c                lda .s
   129  0614 8550                sta .r
   130  0616 a50e                lda .s+2
   131  0618 8552                sta .r+2

; ******** Source: edit816.a
   764                          	+DEC32 t0

; ******** macro from edit816.a
   165                          .r
   166  061a a550                lda .r
   167  061c d002                bne +
   168  061e c652                dec .r+2
   169  0620 c650               + dec .r

; ******** Source: edit816.a
   765  0622 206c12             	jsr linestart
   766                          	+LD32 t0, top

; ******** macro from edit816.a
   127                          .s,.r
   128  0625 a550                lda .s
   129  0627 850c                sta .r
   130  0629 a552                lda .s+2
   131  062b 850e                sta .r+2

; ******** Source: edit816.a
   767                          	+DEC32 topln

; ******** macro from edit816.a
   165                          .r
   166  062d a510                lda .r
   167  062f d002                bne +
   168  0631 c612                dec .r+2
   169  0633 c610               + dec .r

; ******** Source: edit816.a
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
   782                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0647 a508                lda .s
   129  0649 8550                sta .r
   130  064b a50a                lda .s+2
   131  064d 8552                sta .r+2

; ******** Source: edit816.a
   783  064f 20cd12             	jsr lineend
   784                          	+CMP32 t0, len

; ******** macro from edit816.a
   151                          .a,.b
   152  0652 a552                lda .a+2
   153  0654 c506                cmp .b+2
   154  0656 d004                bne +
   155  0658 a550                lda .a
   156  065a c504                cmp .b
   157                          +

; ******** Source: edit816.a
   785  065c b026               	bcs .r				; on the last line
   786  065e 200604             	jsr k_down
   787                          	+LD32 top, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0661 a50c                lda .s
   129  0663 8550                sta .r
   130  0665 a50e                lda .s+2
   131  0667 8552                sta .r+2

; ******** Source: edit816.a
   788  0669 20cd12             	jsr lineend
   789                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  066c e650                inc .r
   161  066e d002                bne +
   162  0670 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
   790                          	+LD32 t0, top

; ******** macro from edit816.a
   127                          .s,.r
   128  0672 a550                lda .s
   129  0674 850c                sta .r
   130  0676 a552                lda .s+2
   131  0678 850e                sta .r+2

; ******** Source: edit816.a
   791                          	+INC32 topln

; ******** macro from edit816.a
   159                          .r
   160  067a e610                inc .r
   161  067c d002                bne +
   162  067e e612                inc .r+2
   163                          +

; ******** Source: edit816.a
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
   802                          	+ZERO32 top

; ******** macro from edit816.a
   171                          .r
   172  068a a50c                lda .r
   173  068c 050e                ora .r+2

; ******** Source: edit816.a
   803  068e f02e               	beq .r
   804                          	+LD32 top, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0690 a50c                lda .s
   129  0692 8550                sta .r
   130  0694 a50e                lda .s+2
   131  0696 8552                sta .r+2

; ******** Source: edit816.a
   805                          	+DEC32 t0

; ******** macro from edit816.a
   165                          .r
   166  0698 a550                lda .r
   167  069a d002                bne +
   168  069c c652                dec .r+2
   169  069e c650               + dec .r

; ******** Source: edit816.a
   806  06a0 206c12             	jsr linestart
   807                          	+LD32 t0, top

; ******** macro from edit816.a
   127                          .s,.r
   128  06a3 a550                lda .s
   129  06a5 850c                sta .r
   130  06a7 a552                lda .s+2
   131  06a9 850e                sta .r+2

; ******** Source: edit816.a
   808                          	+DEC32 topln

; ******** macro from edit816.a
   165                          .r
   166  06ab a510                lda .r
   167  06ad d002                bne +
   168  06af c612                dec .r+2
   169  06b1 c610               + dec .r

; ******** Source: edit816.a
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
   822                          	+LD32 top, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  06c4 a50c                lda .s
   129  06c6 8550                sta .r
   130  06c8 a50e                lda .s+2
   131  06ca 8552                sta .r+2

; ******** Source: edit816.a
   823  06cc 20cd12             	jsr lineend
   824                          	+CMP32 t0, len

; ******** macro from edit816.a
   151                          .a,.b
   152  06cf a552                lda .a+2
   153  06d1 c506                cmp .b+2
   154  06d3 d004                bne +
   155  06d5 a550                lda .a
   156  06d7 c504                cmp .b
   157                          +

; ******** Source: edit816.a
   825  06d9 b01b               	bcs .r				; the top line is the last
   826                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  06db e650                inc .r
   161  06dd d002                bne +
   162  06df e652                inc .r+2
   163                          +

; ******** Source: edit816.a
   827                          	+LD32 t0, top

; ******** macro from edit816.a
   127                          .s,.r
   128  06e1 a550                lda .s
   129  06e3 850c                sta .r
   130  06e5 a552                lda .s+2
   131  06e7 850e                sta .r+2

; ******** Source: edit816.a
   828                          	+INC32 topln

; ******** macro from edit816.a
   159                          .r
   160  06e9 e610                inc .r
   161  06eb d002                bne +
   162  06ed e612                inc .r+2
   163                          +

; ******** Source: edit816.a
   829  06ef a524               	lda row
   830  06f1 d003               	bne .r
   831  06f3 4c0604             	jmp k_down			; it was on the top row
   832                          .r:
   833  06f6 60                 	rts
   834                          
   835                          ; ^Q S, ^Q D, ^Q R, ^Q C: the start or end of the line, of the text
   836                          k_home:
   837                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  06f7 a508                lda .s
   129  06f9 8550                sta .r
   130  06fb a50a                lda .s+2
   131  06fd 8552                sta .r+2

; ******** Source: edit816.a
   838  06ff 206c12             	jsr linestart
   839                          	+LD32 t0, cur

; ******** macro from edit816.a
   127                          .s,.r
   128  0702 a550                lda .s
   129  0704 8508                sta .r
   130  0706 a552                lda .s+2
   131  0708 850a                sta .r+2

; ******** Source: edit816.a
   840  070a 60                 	rts
   841                          k_end:
   842                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  070b a508                lda .s
   129  070d 8550                sta .r
   130  070f a50a                lda .s+2
   131  0711 8552                sta .r+2

; ******** Source: edit816.a
   843  0713 20cd12             	jsr lineend
   844                          	+LD32 t0, cur

; ******** macro from edit816.a
   127                          .s,.r
   128  0716 a550                lda .s
   129  0718 8508                sta .r
   130  071a a552                lda .s+2
   131  071c 850a                sta .r+2

; ******** Source: edit816.a
   845  071e 60                 	rts
   846                          k_top:
   847                          	+CLR32 cur

; ******** macro from edit816.a
   123                          .r
   124  071f 6408                stz .r
   125  0721 640a                stz .r+2

; ******** Source: edit816.a
   848  0723 60                 	rts
   849                          k_bot:
   850                          	+LD32 len, cur

; ******** macro from edit816.a
   127                          .s,.r
   128  0724 a504                lda .s
   129  0726 8508                sta .r
   130  0728 a506                lda .s+2
   131  072a 850a                sta .r+2

; ******** Source: edit816.a
   851  072c 60                 	rts
   852                          
   853                          ; ---------------------------------------------------------------- typing and deleting
   854                          
   855                          ; a character: inserted, or (overwrite) in place of the one at the cursor (not a return)
   856                          	!zone typechar
   857                          typechar:
   858  072d a574               	lda ins
   859  072f d04b               	bne tcins
   860                          	+CMP32 cur, len

; ******** macro from edit816.a
   151                          .a,.b
   152  0731 a50a                lda .a+2
   153  0733 c506                cmp .b+2
   154  0735 d004                bne +
   155  0737 a508                lda .a
   156  0739 c504                cmp .b
   157                          +

; ******** Source: edit816.a
   861  073b b03f               	bcs tcins
   862                          	+PHYS cur, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  073d 18                  clc
   135  073e a544                lda .a
   136  0740 6508                adc .b
   137  0742 8548                sta .r
   138  0744 a546                lda .a+2
   139  0746 650a                adc .b+2
   140  0748 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  074a a50a                lda .a+2
   153  074c c59a                cmp .b+2
   154  074e d004                bne +
   155  0750 a508                lda .a
   156  0752 c598                cmp .b
   157                          +

; ******** back
   181  0754 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0756 18                  clc
   135  0757 a548                lda .a
   136  0759 659c                adc .b
   137  075b 8548                sta .r
   138  075d a54a                lda .a+2
   139  075f 659e                adc .b+2
   140  0761 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
   863  0763 a748               	lda [ptr]
   864  0765 29ff00             	and #$00ff
   865  0768 c90d00             	cmp #13
   866  076b f00f               	beq tcins
   867  076d a58a               	lda key
   868                          	+A8

; ******** macro from edit816.a
   116  076f e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   869  0771 8748               	sta [ptr]
   870                          	+A16

; ******** macro from edit816.a
   120  0773 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   871                          	+INC32 cur

; ******** macro from edit816.a
   159                          .r
   160  0775 e608                inc .r
   161  0777 d002                bne +
   162  0779 e60a                inc .r+2
   163                          +

; ******** Source: edit816.a
   872  077b 60                 	rts
   873                          tcins:
   874  077c a90100             	lda #1
   875  077f 8554               	sta t1
   876  0781 6456               	stz t1+2
   877  0783 202c13             	jsr room
   878  0786 b026               	bcs .r
   879                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0788 a508                lda .s
   129  078a 8550                sta .r
   130  078c a50a                lda .s+2
   131  078e 8552                sta .r+2

; ******** Source: edit816.a
   880  0790 203414             	jsr gap
   881                          	+PTRAT cur, ptr

; ******** macro from edit816.a
   175                          .o,.p
   176                           +ADD32 buf, .o, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0793 18                  clc
   135  0794 a544                lda .a
   136  0796 6508                adc .b
   137  0798 8548                sta .r
   138  079a a546                lda .a+2
   139  079c 650a                adc .b+2
   140  079e 854a                sta .r+2

; ******** back

; ******** Source: edit816.a
   882  07a0 a58a               	lda key
   883                          	+A8

; ******** macro from edit816.a
   116  07a2 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   884  07a4 8748               	sta [ptr]
   885                          	+A16

; ******** macro from edit816.a
   120  07a6 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   886                          	+INC32 cur

; ******** macro from edit816.a
   159                          .r
   160  07a8 e608                inc .r
   161  07aa d002                bne +
   162  07ac e60a                inc .r+2
   163                          +

; ******** Source: edit816.a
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
   904                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  07c2 a508                lda .s
   129  07c4 8550                sta .r
   130  07c6 a50a                lda .s+2
   131  07c8 8552                sta .r+2

; ******** Source: edit816.a
   905  07ca 203414             	jsr gap
   906                          	+PTRAT cur, ptr

; ******** macro from edit816.a
   175                          .o,.p
   176                           +ADD32 buf, .o, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  07cd 18                  clc
   135  07ce a544                lda .a
   136  07d0 6508                adc .b
   137  07d2 8548                sta .r
   138  07d4 a546                lda .a+2
   139  07d6 650a                adc .b+2
   140  07d8 854a                sta .r+2

; ******** back

; ******** Source: edit816.a
   907                          	+A8

; ******** macro from edit816.a
   116  07da e220                sep #$20
   117                           !as

; ******** Source: edit816.a
   908  07dc a90d               	lda #13
   909  07de 8748               	sta [ptr]
   910                          	+A16

; ******** macro from edit816.a
   120  07e0 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
   911                          .r:
   912  07e2 60                 	rts
   913                          
   914                          ; ^G: the character at the cursor goes
   915                          	!zone k_delc
   916                          k_delc:
   917                          	+CMP32 cur, len

; ******** macro from edit816.a
   151                          .a,.b
   152  07e3 a50a                lda .a+2
   153  07e5 c506                cmp .b+2
   154  07e7 d004                bne +
   155  07e9 a508                lda .a
   156  07eb c504                cmp .b
   157                          +

; ******** Source: edit816.a
   918  07ed b012               	bcs .r
   919                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  07ef a508                lda .s
   129  07f1 8550                sta .r
   130  07f3 a50a                lda .s+2
   131  07f5 8552                sta .r+2

; ******** Source: edit816.a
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
   930                          	+ZERO32 cur

; ******** macro from edit816.a
   171                          .r
   172  0802 a508                lda .r
   173  0804 050a                ora .r+2

; ******** Source: edit816.a
   931  0806 f01a               	beq .r
   932                          	+DEC32 cur

; ******** macro from edit816.a
   165                          .r
   166  0808 a508                lda .r
   167  080a d002                bne +
   168  080c c60a                dec .r+2
   169  080e c608               + dec .r

; ******** Source: edit816.a
   933                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0810 a508                lda .s
   129  0812 8550                sta .r
   130  0814 a50a                lda .s+2
   131  0816 8552                sta .r+2

; ******** Source: edit816.a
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
   944                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0823 a508                lda .s
   129  0825 8550                sta .r
   130  0827 a50a                lda .s+2
   131  0829 8552                sta .r+2

; ******** Source: edit816.a
   945                          	+LD32 cur, t1

; ******** macro from edit816.a
   127                          .s,.r
   128  082b a508                lda .s
   129  082d 8554                sta .r
   130  082f a50a                lda .s+2
   131  0831 8556                sta .r+2

; ******** Source: edit816.a
   946                          	+CMP32 t1, len

; ******** macro from edit816.a
   151                          .a,.b
   152  0833 a556                lda .a+2
   153  0835 c506                cmp .b+2
   154  0837 d004                bne +
   155  0839 a554                lda .a
   156  083b c504                cmp .b
   157                          +

; ******** Source: edit816.a
   947  083d 9001               	bcc +
   948  083f 60                 	rts
   949                          +
   950                          	+PHYS t1, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0840 18                  clc
   135  0841 a544                lda .a
   136  0843 6554                adc .b
   137  0845 8548                sta .r
   138  0847 a546                lda .a+2
   139  0849 6556                adc .b+2
   140  084b 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  084d a556                lda .a+2
   153  084f c59a                cmp .b+2
   154  0851 d004                bne +
   155  0853 a554                lda .a
   156  0855 c598                cmp .b
   157                          +

; ******** back
   181  0857 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0859 18                  clc
   135  085a a548                lda .a
   136  085c 659c                adc .b
   137  085e 8548                sta .r
   138  0860 a54a                lda .a+2
   139  0862 659e                adc .b+2
   140  0864 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
   951  0866 a748               	lda [ptr]
   952  0868 29ff00             	and #$00ff
   953  086b c90d00             	cmp #13
   954  086e d008               	bne .w
   955                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  0870 e654                inc .r
   161  0872 d002                bne +
   162  0874 e656                inc .r+2
   163                          +

; ******** Source: edit816.a
   956  0876 8075               	bra .cut
   957                          .w:
   958                          	+CMP32 t1, len

; ******** macro from edit816.a
   151                          .a,.b
   152  0878 a556                lda .a+2
   153  087a c506                cmp .b+2
   154  087c d004                bne +
   155  087e a554                lda .a
   156  0880 c504                cmp .b
   157                          +

; ******** Source: edit816.a
   959  0882 b069               	bcs .cut
   960  0884 a748               	lda [ptr]
   961  0886 29ff00             	and #$00ff
   962  0889 c92000             	cmp #' '
   963  088c f027               	beq .sp
   964  088e c90d00             	cmp #13
   965  0891 f05a               	beq .cut
   966                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  0893 e648                inc .r
   161  0895 d002                bne +
   162  0897 e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  0899 a54a                lda .a+2
   153  089b c5a2                cmp .b+2
   154  089d d004                bne +
   155  089f a548                lda .a
   156  08a1 c5a0                cmp .b
   157                          +

; ******** back
   188  08a3 d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  08a5 a5a4                lda .s
   129  08a7 8548                sta .r
   130  08a9 a5a6                lda .s+2
   131  08ab 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
   967                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  08ad e654                inc .r
   161  08af d002                bne +
   162  08b1 e656                inc .r+2
   163                          +

; ******** Source: edit816.a
   968  08b3 80c3               	bra .w
   969                          .sp:
   970                          	+CMP32 t1, len

; ******** macro from edit816.a
   151                          .a,.b
   152  08b5 a556                lda .a+2
   153  08b7 c506                cmp .b+2
   154  08b9 d004                bne +
   155  08bb a554                lda .a
   156  08bd c504                cmp .b
   157                          +

; ******** Source: edit816.a
   971  08bf b02c               	bcs .cut
   972  08c1 a748               	lda [ptr]
   973  08c3 29ff00             	and #$00ff
   974  08c6 c92000             	cmp #' '
   975  08c9 d022               	bne .cut
   976                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  08cb e648                inc .r
   161  08cd d002                bne +
   162  08cf e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  08d1 a54a                lda .a+2
   153  08d3 c5a2                cmp .b+2
   154  08d5 d004                bne +
   155  08d7 a548                lda .a
   156  08d9 c5a0                cmp .b
   157                          +

; ******** back
   188  08db d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  08dd a5a4                lda .s
   129  08df 8548                sta .r
   130  08e1 a5a6                lda .s+2
   131  08e3 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
   977                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  08e5 e654                inc .r
   161  08e7 d002                bne +
   162  08e9 e656                inc .r+2
   163                          +

; ******** Source: edit816.a
   978  08eb 80c8               	bra .sp
   979                          .cut:
   980                          	+SUB32 t1, t0, t1

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  08ed 38                  sec
   144  08ee a554                lda .a
   145  08f0 e550                sbc .b
   146  08f2 8554                sta .r
   147  08f4 a556                lda .a+2
   148  08f6 e552                sbc .b+2
   149  08f8 8556                sta .r+2

; ******** Source: edit816.a
   981  08fa 4c9614             	jmp cut
   982                          .r:
   983  08fd 60                 	rts
   984                          
   985                          ; ^Y: the line goes (with its return)
   986                          	!zone k_dell
   987                          k_dell:
   988                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  08fe a508                lda .s
   129  0900 8550                sta .r
   130  0902 a50a                lda .s+2
   131  0904 8552                sta .r+2

; ******** Source: edit816.a
   989  0906 20cd12             	jsr lineend
   990                          	+CMP32 t0, len

; ******** macro from edit816.a
   151                          .a,.b
   152  0909 a552                lda .a+2
   153  090b c506                cmp .b+2
   154  090d d004                bne +
   155  090f a550                lda .a
   156  0911 c504                cmp .b
   157                          +

; ******** Source: edit816.a
   991  0913 b006               	bcs .l
   992                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  0915 e650                inc .r
   161  0917 d002                bne +
   162  0919 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
   993                          .l:
   994                          	+LD32 t0, t3

; ******** macro from edit816.a
   127                          .s,.r
   128  091b a550                lda .s
   129  091d 855c                sta .r
   130  091f a552                lda .s+2
   131  0921 855e                sta .r+2

; ******** Source: edit816.a
   995                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0923 a508                lda .s
   129  0925 8550                sta .r
   130  0927 a50a                lda .s+2
   131  0929 8552                sta .r+2

; ******** Source: edit816.a
   996  092b 206c12             	jsr linestart
   997                          	+LD32 t0, cur

; ******** macro from edit816.a
   127                          .s,.r
   128  092e a550                lda .s
   129  0930 8508                sta .r
   130  0932 a552                lda .s+2
   131  0934 850a                sta .r+2

; ******** Source: edit816.a
   998                          	+SUB32 t3, t0, t1

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0936 38                  sec
   144  0937 a55c                lda .a
   145  0939 e550                sbc .b
   146  093b 8554                sta .r
   147  093d a55e                lda .a+2
   148  093f e552                sbc .b+2
   149  0941 8556                sta .r+2

; ******** Source: edit816.a
   999  0943 4c9614             	jmp cut
  1000                          
  1001                          ; ^Q Y: the rest of the line goes
  1002                          k_dele:
  1003                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0946 a508                lda .s
   129  0948 8550                sta .r
   130  094a a50a                lda .s+2
   131  094c 8552                sta .r+2

; ******** Source: edit816.a
  1004  094e 20cd12             	jsr lineend
  1005                          	+SUB32 t0, cur, t1

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0951 38                  sec
   144  0952 a550                lda .a
   145  0954 e508                sbc .b
   146  0956 8554                sta .r
   147  0958 a552                lda .a+2
   148  095a e50a                sbc .b+2
   149  095c 8556                sta .r+2

; ******** Source: edit816.a
  1006                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  095e a508                lda .s
   129  0960 8550                sta .r
   130  0962 a50a                lda .s+2
   131  0964 8552                sta .r+2

; ******** Source: edit816.a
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
  1039                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0996 a508                lda .s
   129  0998 8550                sta .r
   130  099a a50a                lda .s+2
   131  099c 8552                sta .r+2

; ******** Source: edit816.a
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
  1050                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  09ab a508                lda .s
   129  09ad 8550                sta .r
   130  09af a50a                lda .s+2
   131  09b1 8552                sta .r+2

; ******** Source: edit816.a
  1051                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  09b3 e650                inc .r
   161  09b5 d002                bne +
   162  09b7 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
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
  1063                          	+SUB32 len, t2, t4		;

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  09c8 38                  sec
   144  09c9 a504                lda .a
   145  09cb e558                sbc .b
   146  09cd 8560                sta .r
   147  09cf a506                lda .a+2
   148  09d1 e55a                sbc .b+2
   149  09d3 8562                sta .r+2

; ******** Source: edit816.a
  1063                           the last place it can start
  1064  09d5 907f               	bcc .nf
  1065                          .l:
  1066                          	+CMP32 t0, t4

; ******** macro from edit816.a
   151                          .a,.b
   152  09d7 a552                lda .a+2
   153  09d9 c562                cmp .b+2
   154  09db d004                bne +
   155  09dd a550                lda .a
   156  09df c560                cmp .b
   157                          +

; ******** Source: edit816.a
  1067  09e1 f002               	beq .t
  1068  09e3 b071               	bcs .nf
  1069                          .t:
  1070                          	+PHYS t0, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  09e5 18                  clc
   135  09e6 a544                lda .a
   136  09e8 6550                adc .b
   137  09ea 8548                sta .r
   138  09ec a546                lda .a+2
   139  09ee 6552                adc .b+2
   140  09f0 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  09f2 a552                lda .a+2
   153  09f4 c59a                cmp .b+2
   154  09f6 d004                bne +
   155  09f8 a550                lda .a
   156  09fa c598                cmp .b
   157                          +

; ******** back
   181  09fc 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  09fe 18                  clc
   135  09ff a548                lda .a
   136  0a01 659c                adc .b
   137  0a03 8548                sta .r
   138  0a05 a54a                lda .a+2
   139  0a07 659e                adc .b+2
   140  0a09 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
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
  1082                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  0a26 e648                inc .r
   161  0a28 d002                bne +
   162  0a2a e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  0a2c a54a                lda .a+2
   153  0a2e c5a2                cmp .b+2
   154  0a30 d004                bne +
   155  0a32 a548                lda .a
   156  0a34 c5a0                cmp .b
   157                          +

; ******** back
   188  0a36 d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  0a38 a5a4                lda .s
   129  0a3a 8548                sta .r
   130  0a3c a5a6                lda .s+2
   131  0a3e 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
  1083  0a40 e8                 	inx
  1084  0a41 e458               	cpx t2
  1085  0a43 90c9               	bcc .c
  1086                          	+LD32 t0, cur

; ******** macro from edit816.a
   127                          .s,.r
   128  0a45 a550                lda .s
   129  0a47 8508                sta .r
   130  0a49 a552                lda .s+2
   131  0a4b 850a                sta .r+2

; ******** Source: edit816.a
  1087  0a4d 60                 	rts
  1088                          .n:
  1089                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  0a4e e650                inc .r
   161  0a50 d002                bne +
   162  0a52 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
  1090  0a54 8081               	bra .l
  1091                          .nf:
  1092                          	+MSG m_nf

; ******** macro from edit816.a
   199                          .s
   200  0a56 a9be1a              lda #.s
   201  0a59 8530                sta msg
   202  0a5b a91e00              lda #EDB
   203  0a5e 8532                sta msg+2

; ******** Source: edit816.a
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
  1110                          	+LD32 cur, bks

; ******** macro from edit816.a
   127                          .s,.r
   128  0a6f a508                lda .s
   129  0a71 851c                sta .r
   130  0a73 a50a                lda .s+2
   131  0a75 851e                sta .r+2

; ******** Source: edit816.a
  1111  0a77 a90100             	lda #1
  1112  0a7a 8570               	sta blk
  1113  0a7c 60                 	rts
  1114                          k_bk:
  1115                          	+LD32 cur, bke

; ******** macro from edit816.a
   127                          .s,.r
   128  0a7d a508                lda .s
   129  0a7f 8520                sta .r
   130  0a81 a50a                lda .s+2
   131  0a83 8522                sta .r+2

; ******** Source: edit816.a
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
  1133                          	+LD32 bks, t2

; ******** macro from edit816.a
   127                          .s,.r
   128  0a97 a51c                lda .s
   129  0a99 8558                sta .r
   130  0a9b a51e                lda .s+2
   131  0a9d 855a                sta .r+2

; ******** Source: edit816.a
  1134                          	+LD32 bke, t3

; ******** macro from edit816.a
   127                          .s,.r
   128  0a9f a520                lda .s
   129  0aa1 855c                sta .r
   130  0aa3 a522                lda .s+2
   131  0aa5 855e                sta .r+2

; ******** Source: edit816.a
  1135                          	+SUB32 t3, t2, t1

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0aa7 38                  sec
   144  0aa8 a55c                lda .a
   145  0aaa e558                sbc .b
   146  0aac 8554                sta .r
   147  0aae a55e                lda .a+2
   148  0ab0 e55a                sbc .b+2
   149  0ab2 8556                sta .r+2

; ******** Source: edit816.a
  1136  0ab4 9008               	bcc .no
  1137                          	+ZERO32 t1

; ******** macro from edit816.a
   171                          .r
   172  0ab6 a554                lda .r
   173  0ab8 0556                ora .r+2

; ******** Source: edit816.a
  1138  0aba f002               	beq .no
  1139  0abc 18                 	clc
  1140  0abd 60                 	rts
  1141                          .no:
  1142                          	+MSG m_noblk

; ******** macro from edit816.a
   199                          .s
   200  0abe a9c81a              lda #.s
   201  0ac1 8530                sta msg
   202  0ac3 a91e00              lda #EDB
   203  0ac6 8532                sta msg+2

; ******** Source: edit816.a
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
  1153                          	+CMP32 cur, t2

; ******** macro from edit816.a
   151                          .a,.b
   152  0ad0 a50a                lda .a+2
   153  0ad2 c55a                cmp .b+2
   154  0ad4 d004                bne +
   155  0ad6 a508                lda .a
   156  0ad8 c558                cmp .b
   157                          +

; ******** Source: edit816.a
  1154  0ada f011               	beq .ok
  1155  0adc 900f               	bcc .ok
  1156                          	+CMP32 cur, t3

; ******** macro from edit816.a
   151                          .a,.b
   152  0ade a50a                lda .a+2
   153  0ae0 c55e                cmp .b+2
   154  0ae2 d004                bne +
   155  0ae4 a508                lda .a
   156  0ae6 c55c                cmp .b
   157                          +

; ******** Source: edit816.a
  1157  0ae8 b003               	bcs +
  1158  0aea 4c700b             	jmp inblk
  1159                          +
  1160                          .ok:
  1161  0aed 202c13             	jsr room
  1162  0af0 b07d               	bcs .r
  1163                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0af2 a508                lda .s
   129  0af4 8550                sta .r
   130  0af6 a50a                lda .s+2
   131  0af8 8552                sta .r+2

; ******** Source: edit816.a
  1164  0afa 203414             	jsr gap				; (the block moves up if it was after the cursor)
  1165                          	+PHYS bks, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0afd 18                  clc
   135  0afe a544                lda .a
   136  0b00 651c                adc .b
   137  0b02 8548                sta .r
   138  0b04 a546                lda .a+2
   139  0b06 651e                adc .b+2
   140  0b08 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  0b0a a51e                lda .a+2
   153  0b0c c59a                cmp .b+2
   154  0b0e d004                bne +
   155  0b10 a51c                lda .a
   156  0b12 c598                cmp .b
   157                          +

; ******** back
   181  0b14 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0b16 18                  clc
   135  0b17 a548                lda .a
   136  0b19 659c                adc .b
   137  0b1b 8548                sta .r
   138  0b1d a54a                lda .a+2
   139  0b1f 659e                adc .b+2
   140  0b21 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
  1166                          	+PTRAT t0, ptr2

; ******** macro from edit816.a
   175                          .o,.p
   176                           +ADD32 buf, .o, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0b23 18                  clc
   135  0b24 a544                lda .a
   136  0b26 6550                adc .b
   137  0b28 854c                sta .r
   138  0b2a a546                lda .a+2
   139  0b2c 6552                adc .b+2
   140  0b2e 854e                sta .r+2

; ******** back

; ******** Source: edit816.a
  1167                          	+LD32 t1, t2

; ******** macro from edit816.a
   127                          .s,.r
   128  0b30 a554                lda .s
   129  0b32 8558                sta .r
   130  0b34 a556                lda .s+2
   131  0b36 855a                sta .r+2

; ******** Source: edit816.a
  1168                          .c:
  1169                          	+A8

; ******** macro from edit816.a
   116  0b38 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1170  0b3a a748               	lda [ptr]
  1171  0b3c 874c               	sta [ptr2]
  1172                          	+A16

; ******** macro from edit816.a
   120  0b3e c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1173                          	+INC32 ptr

; ******** macro from edit816.a
   159                          .r
   160  0b40 e648                inc .r
   161  0b42 d002                bne +
   162  0b44 e64a                inc .r+2
   163                          +

; ******** Source: edit816.a
  1174                          	+INC32 ptr2

; ******** macro from edit816.a
   159                          .r
   160  0b46 e64c                inc .r
   161  0b48 d002                bne +
   162  0b4a e64e                inc .r+2
   163                          +

; ******** Source: edit816.a
  1175                          	+DEC32 t2

; ******** macro from edit816.a
   165                          .r
   166  0b4c a558                lda .r
   167  0b4e d002                bne +
   168  0b50 c65a                dec .r+2
   169  0b52 c658               + dec .r

; ******** Source: edit816.a
  1176                          	+ZERO32 t2

; ******** macro from edit816.a
   171                          .r
   172  0b54 a558                lda .r
   173  0b56 055a                ora .r+2

; ******** Source: edit816.a
  1177  0b58 d0de               	bne .c
  1178                          	+LD32 t0, bks

; ******** macro from edit816.a
   127                          .s,.r
   128  0b5a a550                lda .s
   129  0b5c 851c                sta .r
   130  0b5e a552                lda .s+2
   131  0b60 851e                sta .r+2

; ******** Source: edit816.a
  1179                          	+ADD32 t0, t1, bke

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0b62 18                  clc
   135  0b63 a550                lda .a
   136  0b65 6554                adc .b
   137  0b67 8520                sta .r
   138  0b69 a552                lda .a+2
   139  0b6b 6556                adc .b+2
   140  0b6d 8522                sta .r+2

; ******** Source: edit816.a
  1180                          .r:
  1181  0b6f 60                 	rts
  1182                          inblk:
  1183                          	+MSG m_inblk

; ******** macro from edit816.a
   199                          .s
   200  0b70 a9d11a              lda #.s
   201  0b73 8530                sta msg
   202  0b75 a91e00              lda #EDB
   203  0b78 8532                sta msg+2

; ******** Source: edit816.a
  1184  0b7a 60                 	rts
  1185                          
  1186                          ; ^O V: the block moves to the cursor
  1187                          	!zone k_bv
  1188                          k_bv:
  1189  0b7b 20930a             	jsr chkblk
  1190  0b7e 9001               	bcc +
  1191  0b80 60                 	rts
  1192                          +
  1193                          	+CMP32 cur, t2

; ******** macro from edit816.a
   151                          .a,.b
   152  0b81 a50a                lda .a+2
   153  0b83 c55a                cmp .b+2
   154  0b85 d004                bne +
   155  0b87 a508                lda .a
   156  0b89 c558                cmp .b
   157                          +

; ******** Source: edit816.a
  1194  0b8b 906a               	bcc .bef
  1195                          	+CMP32 cur, t3

; ******** macro from edit816.a
   151                          .a,.b
   152  0b8d a50a                lda .a+2
   153  0b8f c55e                cmp .b+2
   154  0b91 d004                bne +
   155  0b93 a508                lda .a
   156  0b95 c55c                cmp .b
   157                          +

; ******** Source: edit816.a
  1196  0b97 90d7               	bcc inblk
  1197  0b99 f0d5               	beq inblk
  1198  0b9b 20900c             	jsr joined
  1199                          	; after it: [start, end) [end, cursor) -> [end, cursor) [start, end)
  1200                          	+LD32 t2, t4

; ******** macro from edit816.a
   127                          .s,.r
   128  0b9e a558                lda .s
   129  0ba0 8560                sta .r
   130  0ba2 a55a                lda .s+2
   131  0ba4 8562                sta .r+2

; ******** Source: edit816.a
  1201                          	+LD32 t3, t5

; ******** macro from edit816.a
   127                          .s,.r
   128  0ba6 a55c                lda .s
   129  0ba8 8564                sta .r
   130  0baa a55e                lda .s+2
   131  0bac 8566                sta .r+2

; ******** Source: edit816.a
  1202  0bae 20a60c             	jsr reverse
  1203                          	+LD32 t3, t4

; ******** macro from edit816.a
   127                          .s,.r
   128  0bb1 a55c                lda .s
   129  0bb3 8560                sta .r
   130  0bb5 a55e                lda .s+2
   131  0bb7 8562                sta .r+2

; ******** Source: edit816.a
  1204                          	+LD32 cur, t5

; ******** macro from edit816.a
   127                          .s,.r
   128  0bb9 a508                lda .s
   129  0bbb 8564                sta .r
   130  0bbd a50a                lda .s+2
   131  0bbf 8566                sta .r+2

; ******** Source: edit816.a
  1205  0bc1 20a60c             	jsr reverse
  1206                          	+LD32 t2, t4

; ******** macro from edit816.a
   127                          .s,.r
   128  0bc4 a558                lda .s
   129  0bc6 8560                sta .r
   130  0bc8 a55a                lda .s+2
   131  0bca 8562                sta .r+2

; ******** Source: edit816.a
  1207                          	+LD32 cur, t5

; ******** macro from edit816.a
   127                          .s,.r
   128  0bcc a508                lda .s
   129  0bce 8564                sta .r
   130  0bd0 a50a                lda .s+2
   131  0bd2 8566                sta .r+2

; ******** Source: edit816.a
  1208  0bd4 20a60c             	jsr reverse
  1209                          	+LD32 cur, bke

; ******** macro from edit816.a
   127                          .s,.r
   128  0bd7 a508                lda .s
   129  0bd9 8520                sta .r
   130  0bdb a50a                lda .s+2
   131  0bdd 8522                sta .r+2

; ******** Source: edit816.a
  1210                          	+SUB32 cur, t1, bks

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0bdf 38                  sec
   144  0be0 a508                lda .a
   145  0be2 e554                sbc .b
   146  0be4 851c                sta .r
   147  0be6 a50a                lda .a+2
   148  0be8 e556                sbc .b+2
   149  0bea 851e                sta .r+2

; ******** Source: edit816.a
  1211                          	+LD32 bks, cur

; ******** macro from edit816.a
   127                          .s,.r
   128  0bec a51c                lda .s
   129  0bee 8508                sta .r
   130  0bf0 a51e                lda .s+2
   131  0bf2 850a                sta .r+2

; ******** Source: edit816.a
  1212  0bf4 4c3115             	jmp fixtop
  1213                          .bef:
  1214  0bf7 20900c             	jsr joined
  1215                          	; before it: [cursor, start) [start, end) -> [start, end) [cursor, start)
  1216                          	+LD32 cur, t4

; ******** macro from edit816.a
   127                          .s,.r
   128  0bfa a508                lda .s
   129  0bfc 8560                sta .r
   130  0bfe a50a                lda .s+2
   131  0c00 8562                sta .r+2

; ******** Source: edit816.a
  1217                          	+LD32 t2, t5

; ******** macro from edit816.a
   127                          .s,.r
   128  0c02 a558                lda .s
   129  0c04 8564                sta .r
   130  0c06 a55a                lda .s+2
   131  0c08 8566                sta .r+2

; ******** Source: edit816.a
  1218  0c0a 20a60c             	jsr reverse
  1219                          	+LD32 t2, t4

; ******** macro from edit816.a
   127                          .s,.r
   128  0c0d a558                lda .s
   129  0c0f 8560                sta .r
   130  0c11 a55a                lda .s+2
   131  0c13 8562                sta .r+2

; ******** Source: edit816.a
  1220                          	+LD32 t3, t5

; ******** macro from edit816.a
   127                          .s,.r
   128  0c15 a55c                lda .s
   129  0c17 8564                sta .r
   130  0c19 a55e                lda .s+2
   131  0c1b 8566                sta .r+2

; ******** Source: edit816.a
  1221  0c1d 20a60c             	jsr reverse
  1222                          	+LD32 cur, t4

; ******** macro from edit816.a
   127                          .s,.r
   128  0c20 a508                lda .s
   129  0c22 8560                sta .r
   130  0c24 a50a                lda .s+2
   131  0c26 8562                sta .r+2

; ******** Source: edit816.a
  1223                          	+LD32 t3, t5

; ******** macro from edit816.a
   127                          .s,.r
   128  0c28 a55c                lda .s
   129  0c2a 8564                sta .r
   130  0c2c a55e                lda .s+2
   131  0c2e 8566                sta .r+2

; ******** Source: edit816.a
  1224  0c30 20a60c             	jsr reverse
  1225                          	+LD32 cur, bks

; ******** macro from edit816.a
   127                          .s,.r
   128  0c33 a508                lda .s
   129  0c35 851c                sta .r
   130  0c37 a50a                lda .s+2
   131  0c39 851e                sta .r+2

; ******** Source: edit816.a
  1226                          	+ADD32 cur, t1, bke

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0c3b 18                  clc
   135  0c3c a508                lda .a
   136  0c3e 6554                adc .b
   137  0c40 8520                sta .r
   138  0c42 a50a                lda .a+2
   139  0c44 6556                adc .b+2
   140  0c46 8522                sta .r+2

; ******** Source: edit816.a
  1227  0c48 4c3115             	jmp fixtop
  1228                          .r:
  1229  0c4b 60                 	rts
  1230                          
  1231                          ; ^O Y: the block goes
  1232                          	!zone k_by
  1233                          k_by:
  1234  0c4c 20930a             	jsr chkblk
  1235  0c4f b03e               	bcs .r
  1236                          	+CMP32 cur, t3

; ******** macro from edit816.a
   151                          .a,.b
   152  0c51 a50a                lda .a+2
   153  0c53 c55e                cmp .b+2
   154  0c55 d004                bne +
   155  0c57 a508                lda .a
   156  0c59 c55c                cmp .b
   157                          +

; ******** Source: edit816.a
  1237  0c5b 900f               	bcc .in
  1238                          	+SUB32 cur, t1, cur		;

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0c5d 38                  sec
   144  0c5e a508                lda .a
   145  0c60 e554                sbc .b
   146  0c62 8508                sta .r
   147  0c64 a50a                lda .a+2
   148  0c66 e556                sbc .b+2
   149  0c68 850a                sta .r+2

; ******** Source: edit816.a
  1238                           after it
  1239  0c6a 8016               	bra .s0
  1240                          .in:
  1241                          	+CMP32 cur, t2

; ******** macro from edit816.a
   151                          .a,.b
   152  0c6c a50a                lda .a+2
   153  0c6e c55a                cmp .b+2
   154  0c70 d004                bne +
   155  0c72 a508                lda .a
   156  0c74 c558                cmp .b
   157                          +

; ******** Source: edit816.a
  1242  0c76 f00a               	beq .s0
  1243  0c78 9008               	bcc .s0				; before it
  1244                          	+LD32 t2, cur			;

; ******** macro from edit816.a
   127                          .s,.r
   128  0c7a a558                lda .s
   129  0c7c 8508                sta .r
   130  0c7e a55a                lda .s+2
   131  0c80 850a                sta .r+2

; ******** Source: edit816.a
  1244                           inside it
  1245                          .s0:
  1246                          	+LD32 t2, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0c82 a558                lda .s
   129  0c84 8550                sta .r
   130  0c86 a55a                lda .s+2
   131  0c88 8552                sta .r+2

; ******** Source: edit816.a
  1247  0c8a 209614             	jsr cut
  1248  0c8d 6470               	stz blk
  1249                          .r:
  1250  0c8f 60                 	rts
  1251                          
  1252                          ; the gap after the text, so it's all in a row (buf + its offset). Keeps t0-t5
  1253                          joined:
  1254  0c90 d450               	pei (t0)
  1255  0c92 d452               	pei (t0+2)
  1256                          	+LD32 len, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0c94 a504                lda .s
   129  0c96 8550                sta .r
   130  0c98 a506                lda .s+2
   131  0c9a 8552                sta .r+2

; ******** Source: edit816.a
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
  1267                          	+PTRAT t4, ptr

; ******** macro from edit816.a
   175                          .o,.p
   176                           +ADD32 buf, .o, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0ca6 18                  clc
   135  0ca7 a544                lda .a
   136  0ca9 6560                adc .b
   137  0cab 8548                sta .r
   138  0cad a546                lda .a+2
   139  0caf 6562                adc .b+2
   140  0cb1 854a                sta .r+2

; ******** back

; ******** Source: edit816.a
  1268                          	+PTRAT t5, ptr2

; ******** macro from edit816.a
   175                          .o,.p
   176                           +ADD32 buf, .o, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0cb3 18                  clc
   135  0cb4 a544                lda .a
   136  0cb6 6564                adc .b
   137  0cb8 854c                sta .r
   138  0cba a546                lda .a+2
   139  0cbc 6566                adc .b+2
   140  0cbe 854e                sta .r+2

; ******** back

; ******** Source: edit816.a
  1269                          .l:
  1270                          	+CMP32 ptr, ptr2

; ******** macro from edit816.a
   151                          .a,.b
   152  0cc0 a54a                lda .a+2
   153  0cc2 c54e                cmp .b+2
   154  0cc4 d004                bne +
   155  0cc6 a548                lda .a
   156  0cc8 c54c                cmp .b
   157                          +

; ******** Source: edit816.a
  1271  0cca b02a               	bcs .r
  1272                          	+DEC32 ptr2

; ******** macro from edit816.a
   165                          .r
   166  0ccc a54c                lda .r
   167  0cce d002                bne +
   168  0cd0 c64e                dec .r+2
   169  0cd2 c64c               + dec .r

; ******** Source: edit816.a
  1273                          	+CMP32 ptr, ptr2

; ******** macro from edit816.a
   151                          .a,.b
   152  0cd4 a54a                lda .a+2
   153  0cd6 c54e                cmp .b+2
   154  0cd8 d004                bne +
   155  0cda a548                lda .a
   156  0cdc c54c                cmp .b
   157                          +

; ******** Source: edit816.a
  1274  0cde b016               	bcs .r
  1275                          	+A8

; ******** macro from edit816.a
   116  0ce0 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1276  0ce2 a74c               	lda [ptr2]
  1277  0ce4 48                 	pha
  1278  0ce5 a748               	lda [ptr]
  1279  0ce7 874c               	sta [ptr2]
  1280  0ce9 68                 	pla
  1281  0cea 8748               	sta [ptr]
  1282                          	+A16

; ******** macro from edit816.a
   120  0cec c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1283                          	+INC32 ptr

; ******** macro from edit816.a
   159                          .r
   160  0cee e648                inc .r
   161  0cf0 d002                bne +
   162  0cf2 e64a                inc .r+2
   163                          +

; ******** Source: edit816.a
  1284  0cf4 80ca               	bra .l
  1285                          .r:
  1286  0cf6 60                 	rts
  1287                          
  1288                          ; ---------------------------------------------------------------- files
  1289                          
  1290                          ; ^O R: a file is read in at the cursor
  1291                          	!zone k_read
  1292                          k_read:
  1293                          	+A8

; ******** macro from edit816.a
   116  0cf7 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1294  0cf9 a900               	lda #0
  1295  0cfb 8f90ca17           	sta E_INP
  1296                          	+A16

; ******** macro from edit816.a
   120  0cff c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1297  0d01 a98b1a             	lda #s_read
  1298  0d04 20ba0e             	jsr askinp
  1299  0d07 9001               	bcc +
  1300  0d09 60                 	rts
  1301                          +
  1302  0d0a 206610             	jsr fopen
  1303  0d0d f003               	beq +
  1304  0d0f 4cc610             	jmp ferr
  1305                          +	+PUTB 0, 2			;

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0d12 e220                sep #$20
   117                           !as

; ******** back
   227  0d14 a902                lda #.v
   228  0d16 8f80cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0d1a c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1305                           GET_EOF
  1306                          	+A8

; ******** macro from edit816.a
   116  0d1c e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1307  0d1e a534               	lda ref
  1308  0d20 8f81cb17           	sta E_PARM+1
  1309                          	+A16

; ******** macro from edit816.a
   120  0d24 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1310                          	+MLI $d1

; ******** macro from edit816.a
   211                          .c
   212  0d26 22101000            jsl $001010 
   213  0d2a d1                  !byte .c
   214  0d2b 80cb17              !24 E_PARM
   215  0d2e 29ff00              and #$00ff

; ******** Source: edit816.a
  1311  0d31 f003               	beq +
  1312  0d33 4cc610             	jmp ferr
  1313  0d36 af82cb17           +	lda E_PARM+2
  1314  0d3a 8538               	sta n
  1315  0d3c af84cb17           	lda E_PARM+4
  1316  0d40 29ff00             	and #$00ff
  1317  0d43 853a               	sta n+2
  1318                          	+LD32 n, t1

; ******** macro from edit816.a
   127                          .s,.r
   128  0d45 a538                lda .s
   129  0d47 8554                sta .r
   130  0d49 a53a                lda .s+2
   131  0d4b 8556                sta .r+2

; ******** Source: edit816.a
  1319  0d4d 202c13             	jsr room
  1320  0d50 9003               	bcc +
  1321  0d52 4cc910             	jmp fclose			; (room said "Buffer full")
  1322                          +	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0d55 a508                lda .s
   129  0d57 8550                sta .r
   130  0d59 a50a                lda .s+2
   131  0d5b 8552                sta .r+2

; ******** Source: edit816.a
  1323  0d5d 203414             	jsr gap
  1324                          	+CLR32 got

; ******** macro from edit816.a
   123                          .r
   124  0d60 643c                stz .r
   125  0d62 643e                stz .r+2

; ******** Source: edit816.a
  1325                          .rd:
  1326                          	+SUB32 n, got, t2

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0d64 38                  sec
   144  0d65 a538                lda .a
   145  0d67 e53c                sbc .b
   146  0d69 8558                sta .r
   147  0d6b a53a                lda .a+2
   148  0d6d e53e                sbc .b+2
   149  0d6f 855a                sta .r+2

; ******** Source: edit816.a
  1327                          	+ZERO32 t2

; ******** macro from edit816.a
   171                          .r
   172  0d71 a558                lda .r
   173  0d73 055a                ora .r+2

; ******** Source: edit816.a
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
  1340                          	+PUTB 0, 4			;

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0d8a e220                sep #$20
   117                           !as

; ******** back
   227  0d8c a904                lda #.v
   228  0d8e 8f80cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0d92 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1340                           READ
  1341                          	+A8

; ******** macro from edit816.a
   116  0d94 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1342  0d96 a534               	lda ref
  1343  0d98 8f81cb17           	sta E_PARM+1
  1344                          	+A16

; ******** macro from edit816.a
   120  0d9c c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1345                          	+ADD32 buf, cur, ptr

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0d9e 18                  clc
   135  0d9f a544                lda .a
   136  0da1 6508                adc .b
   137  0da3 8548                sta .r
   138  0da5 a546                lda .a+2
   139  0da7 650a                adc .b+2
   140  0da9 854a                sta .r+2

; ******** Source: edit816.a
  1346                          	+ADD32 ptr, got, ptr

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0dab 18                  clc
   135  0dac a548                lda .a
   136  0dae 653c                adc .b
   137  0db0 8548                sta .r
   138  0db2 a54a                lda .a+2
   139  0db4 653e                adc .b+2
   140  0db6 854a                sta .r+2

; ******** Source: edit816.a
  1347                          	+PUT24 2, ptr

; ******** macro from edit816.a
   217                          .off,.s
   218  0db8 a548                lda .s
   219  0dba 8f82cb17            sta E_PARM+.off
   220                           +A8

; ******** macro from edit816.a
   116  0dbe e220                sep #$20
   117                           !as

; ******** back
   221  0dc0 a54a                lda .s+2
   222  0dc2 8f84cb17            sta E_PARM+.off+2
   223                           +A16

; ******** macro from edit816.a
   120  0dc6 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1348  0dc8 a558               	lda t2
  1349  0dca 8f85cb17           	sta E_PARM+5
  1350                          	+MLI $ca

; ******** macro from edit816.a
   211                          .c
   212  0dce 22101000            jsl $001010 
   213  0dd2 ca                  !byte .c
   214  0dd3 80cb17              !24 E_PARM
   215  0dd6 29ff00              and #$00ff

; ******** Source: edit816.a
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
  1370                          	+PTRAT cur, ptr			;

; ******** macro from edit816.a
   175                          .o,.p
   176                           +ADD32 buf, .o, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0e00 18                  clc
   135  0e01 a544                lda .a
   136  0e03 6508                adc .b
   137  0e05 8548                sta .r
   138  0e07 a546                lda .a+2
   139  0e09 650a                adc .b+2
   140  0e0b 854a                sta .r+2

; ******** back

; ******** Source: edit816.a
  1370                           zero bytes would end the text: spaces
  1371                          	+LD32 got, t1

; ******** macro from edit816.a
   127                          .s,.r
   128  0e0d a53c                lda .s
   129  0e0f 8554                sta .r
   130  0e11 a53e                lda .s+2
   131  0e13 8556                sta .r+2

; ******** Source: edit816.a
  1372                          .zl:
  1373                          	+ZERO32 t1

; ******** macro from edit816.a
   171                          .r
   172  0e15 a554                lda .r
   173  0e17 0556                ora .r+2

; ******** Source: edit816.a
  1374  0e19 f01f               	beq .ze
  1375  0e1b a748               	lda [ptr]
  1376  0e1d 29ff00             	and #$00ff
  1377  0e20 d008               	bne .zn
  1378                          	+A8

; ******** macro from edit816.a
   116  0e22 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1379  0e24 a920               	lda #' '
  1380  0e26 8748               	sta [ptr]
  1381                          	+A16

; ******** macro from edit816.a
   120  0e28 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1382                          .zn:
  1383                          	+INC32 ptr

; ******** macro from edit816.a
   159                          .r
   160  0e2a e648                inc .r
   161  0e2c d002                bne +
   162  0e2e e64a                inc .r+2
   163                          +

; ******** Source: edit816.a
  1384                          	+DEC32 t1

; ******** macro from edit816.a
   165                          .r
   166  0e30 a554                lda .r
   167  0e32 d002                bne +
   168  0e34 c656                dec .r+2
   169  0e36 c654               + dec .r

; ******** Source: edit816.a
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
  1395                          	+ADD32 cur, got, t0

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  0e4a 18                  clc
   135  0e4b a508                lda .a
   136  0e4d 653c                adc .b
   137  0e4f 8550                sta .r
   138  0e51 a50a                lda .a+2
   139  0e53 653e                adc .b+2
   140  0e55 8552                sta .r+2

; ******** Source: edit816.a
  1396                          	+SUB32 n, got, t1

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0e57 38                  sec
   144  0e58 a538                lda .a
   145  0e5a e53c                sbc .b
   146  0e5c 8554                sta .r
   147  0e5e a53a                lda .a+2
   148  0e60 e53e                sbc .b+2
   149  0e62 8556                sta .r+2

; ******** Source: edit816.a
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
  1413                          	+CLR32 t0

; ******** macro from edit816.a
   123                          .r
   124  0e84 6450                stz .r
   125  0e86 6452                stz .r+2

; ******** Source: edit816.a
  1414                          	+LD32 len, t1

; ******** macro from edit816.a
   127                          .s,.r
   128  0e88 a504                lda .s
   129  0e8a 8554                sta .r
   130  0e8c a506                lda .s+2
   131  0e8e 8556                sta .r+2

; ******** Source: edit816.a
  1415  0e90 4cd80e             	jmp savefile
  1416                          .r:
  1417  0e93 60                 	rts
  1418                          
  1419                          ; ^O W: the block is written to a file
  1420                          	!zone k_write
  1421                          k_write:
  1422  0e94 20930a             	jsr chkblk
  1423  0e97 b020               	bcs .r
  1424                          	+A8

; ******** macro from edit816.a
   116  0e99 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1425  0e9b a900               	lda #0
  1426  0e9d 8f90ca17           	sta E_INP
  1427                          	+A16

; ******** macro from edit816.a
   120  0ea1 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1428  0ea3 a9a11a             	lda #s_write
  1429  0ea6 20ba0e             	jsr askinp
  1430  0ea9 b00e               	bcs .r
  1431  0eab 20930a             	jsr chkblk
  1432                          	+LD32 t2, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  0eae a558                lda .s
   129  0eb0 8550                sta .r
   130  0eb2 a55a                lda .s+2
   131  0eb4 8552                sta .r+2

; ******** Source: edit816.a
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
  1458                          	+LD32 t0, wpos

; ******** macro from edit816.a
   127                          .s,.r
   128  0ed8 a550                lda .s
   129  0eda 8540                sta .r
   130  0edc a552                lda .s+2
   131  0ede 8542                sta .r+2

; ******** Source: edit816.a
  1459                          	+LD32 t1, n

; ******** macro from edit816.a
   127                          .s,.r
   128  0ee0 a554                lda .s
   129  0ee2 8538                sta .r
   130  0ee4 a556                lda .s+2
   131  0ee6 853a                sta .r+2

; ******** Source: edit816.a
  1460  0ee8 20900c             	jsr joined			; (WRITE takes it from the buffer, in a row)
  1461                          	+PUTB 0, 7			;

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0eeb e220                sep #$20
   117                           !as

; ******** back
   227  0eed a907                lda #.v
   228  0eef 8f80cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0ef3 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1461                           CREATE
  1462                          	+PUTB 1, <E_INP

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0ef5 e220                sep #$20
   117                           !as

; ******** back
   227  0ef7 a990                lda #.v
   228  0ef9 8f81cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0efd c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1463                          	+PUTB 2, >E_INP

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0eff e220                sep #$20
   117                           !as

; ******** back
   227  0f01 a9ca                lda #.v
   228  0f03 8f82cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f07 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1464                          	+PUTB 3, ^E_INP

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f09 e220                sep #$20
   117                           !as

; ******** back
   227  0f0b a917                lda #.v
   228  0f0d 8f83cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f11 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1465                          	+PUTB 4, $c3

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f13 e220                sep #$20
   117                           !as

; ******** back
   227  0f15 a9c3                lda #.v
   228  0f17 8f84cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f1b c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1466                          	+PUTB 5, $04			;

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f1d e220                sep #$20
   117                           !as

; ******** back
   227  0f1f a904                lda #.v
   228  0f21 8f85cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f25 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1466                           TXT
  1467                          	+PUTB 6, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f27 e220                sep #$20
   117                           !as

; ******** back
   227  0f29 a900                lda #.v
   228  0f2b 8f86cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f2f c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1468                          	+PUTB 7, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f31 e220                sep #$20
   117                           !as

; ******** back
   227  0f33 a900                lda #.v
   228  0f35 8f87cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f39 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1469                          	+PUTB 8, $01

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f3b e220                sep #$20
   117                           !as

; ******** back
   227  0f3d a901                lda #.v
   228  0f3f 8f88cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f43 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1470                          	+PUTB 9, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f45 e220                sep #$20
   117                           !as

; ******** back
   227  0f47 a900                lda #.v
   228  0f49 8f89cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f4d c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1471                          	+PUTB 10, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f4f e220                sep #$20
   117                           !as

; ******** back
   227  0f51 a900                lda #.v
   228  0f53 8f8acb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f57 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1472                          	+PUTB 11, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f59 e220                sep #$20
   117                           !as

; ******** back
   227  0f5b a900                lda #.v
   228  0f5d 8f8bcb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f61 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1473                          	+PUTB 12, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f63 e220                sep #$20
   117                           !as

; ******** back
   227  0f65 a900                lda #.v
   228  0f67 8f8ccb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f6b c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1474                          	+MLI $c0

; ******** macro from edit816.a
   211                          .c
   212  0f6d 22101000            jsl $001010 
   213  0f71 c0                  !byte .c
   214  0f72 80cb17              !24 E_PARM
   215  0f75 29ff00              and #$00ff

; ******** Source: edit816.a
  1475  0f78 f008               	beq .o
  1476  0f7a c94700             	cmp #$47			; it's there already
  1477  0f7d f003               	beq .o
  1478  0f7f 4cc610             	jmp ferr
  1479                          .o:
  1480  0f82 206610             	jsr fopen
  1481  0f85 f003               	beq +
  1482  0f87 4cc610             	jmp ferr
  1483                          +	+PUTB 0, 2			;

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f8a e220                sep #$20
   117                           !as

; ******** back
   227  0f8c a902                lda #.v
   228  0f8e 8f80cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0f92 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1483                           SET_EOF 0
  1484                          	+A8

; ******** macro from edit816.a
   116  0f94 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1485  0f96 a534               	lda ref
  1486  0f98 8f81cb17           	sta E_PARM+1
  1487                          	+A16

; ******** macro from edit816.a
   120  0f9c c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1488                          	+PUTB 2, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0f9e e220                sep #$20
   117                           !as

; ******** back
   227  0fa0 a900                lda #.v
   228  0fa2 8f82cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0fa6 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1489                          	+PUTB 3, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0fa8 e220                sep #$20
   117                           !as

; ******** back
   227  0faa a900                lda #.v
   228  0fac 8f83cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0fb0 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1490                          	+PUTB 4, 0

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0fb2 e220                sep #$20
   117                           !as

; ******** back
   227  0fb4 a900                lda #.v
   228  0fb6 8f84cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0fba c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1491                          	+MLI $d0

; ******** macro from edit816.a
   211                          .c
   212  0fbc 22101000            jsl $001010 
   213  0fc0 d0                  !byte .c
   214  0fc1 80cb17              !24 E_PARM
   215  0fc4 29ff00              and #$00ff

; ******** Source: edit816.a
  1492  0fc7 f003               	beq +
  1493  0fc9 4cc610             	jmp ferr
  1494                          +	+CLR32 got

; ******** macro from edit816.a
   123                          .r
   124  0fcc 643c                stz .r
   125  0fce 643e                stz .r+2

; ******** Source: edit816.a
  1495                          .w:
  1496                          	+SUB32 n, got, t2

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  0fd0 38                  sec
   144  0fd1 a538                lda .a
   145  0fd3 e53c                sbc .b
   146  0fd5 8558                sta .r
   147  0fd7 a53a                lda .a+2
   148  0fd9 e53e                sbc .b+2
   149  0fdb 855a                sta .r+2

; ******** Source: edit816.a
  1497                          	+ZERO32 t2

; ******** macro from edit816.a
   171                          .r
   172  0fdd a558                lda .r
   173  0fdf 055a                ora .r+2

; ******** Source: edit816.a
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
  1509                          	+PUTB 0, 4			;

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  0ff5 e220                sep #$20
   117                           !as

; ******** back
   227  0ff7 a904                lda #.v
   228  0ff9 8f80cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  0ffd c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1509                           WRITE
  1510                          	+A8

; ******** macro from edit816.a
   116  0fff e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1511  1001 a534               	lda ref
  1512  1003 8f81cb17           	sta E_PARM+1
  1513                          	+A16

; ******** macro from edit816.a
   120  1007 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1514                          	+ADD32 buf, wpos, ptr

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1009 18                  clc
   135  100a a544                lda .a
   136  100c 6540                adc .b
   137  100e 8548                sta .r
   138  1010 a546                lda .a+2
   139  1012 6542                adc .b+2
   140  1014 854a                sta .r+2

; ******** Source: edit816.a
  1515                          	+ADD32 ptr, got, ptr

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1016 18                  clc
   135  1017 a548                lda .a
   136  1019 653c                adc .b
   137  101b 8548                sta .r
   138  101d a54a                lda .a+2
   139  101f 653e                adc .b+2
   140  1021 854a                sta .r+2

; ******** Source: edit816.a
  1516                          	+PUT24 2, ptr

; ******** macro from edit816.a
   217                          .off,.s
   218  1023 a548                lda .s
   219  1025 8f82cb17            sta E_PARM+.off
   220                           +A8

; ******** macro from edit816.a
   116  1029 e220                sep #$20
   117                           !as

; ******** back
   221  102b a54a                lda .s+2
   222  102d 8f84cb17            sta E_PARM+.off+2
   223                           +A16

; ******** macro from edit816.a
   120  1031 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1517  1033 a558               	lda t2
  1518  1035 8f85cb17           	sta E_PARM+5
  1519                          	+MLI $cb

; ******** macro from edit816.a
   211                          .c
   212  1039 22101000            jsl $001010 
   213  103d cb                  !byte .c
   214  103e 80cb17              !24 E_PARM
   215  1041 29ff00              and #$00ff

; ******** Source: edit816.a
  1520  1044 f003               	beq +
  1521  1046 4cc610             	jmp ferr
  1522                          +	+ADD32 got, t2, got

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1049 18                  clc
   135  104a a53c                lda .a
   136  104c 6558                adc .b
   137  104e 853c                sta .r
   138  1050 a53e                lda .a+2
   139  1052 655a                adc .b+2
   140  1054 853e                sta .r+2

; ******** Source: edit816.a
  1523  1056 4cd00f             	jmp .w
  1524                          .done:
  1525                          	+MSG m_saved

; ******** macro from edit816.a
   199                          .s
   200  1059 a9f81a              lda #.s
   201  105c 8530                sta msg
   202  105e a91e00              lda #EDB
   203  1061 8532                sta msg+2

; ******** Source: edit816.a
  1526  1063 4cc910             	jmp fclose
  1527                          
  1528                          ; OPEN E_INP -> ref, A = the error (Z set if none)
  1529                          fopen:
  1530                          	+PUTB 0, 3

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  1066 e220                sep #$20
   117                           !as

; ******** back
   227  1068 a903                lda #.v
   228  106a 8f80cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  106e c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1531                          	+PUTB 1, <E_INP

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  1070 e220                sep #$20
   117                           !as

; ******** back
   227  1072 a990                lda #.v
   228  1074 8f81cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  1078 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1532                          	+PUTB 2, >E_INP

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  107a e220                sep #$20
   117                           !as

; ******** back
   227  107c a9ca                lda #.v
   228  107e 8f82cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  1082 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1533                          	+PUTB 3, ^E_INP

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  1084 e220                sep #$20
   117                           !as

; ******** back
   227  1086 a917                lda #.v
   228  1088 8f83cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  108c c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1534                          	+PUTB 4, <E_IOBUF

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  108e e220                sep #$20
   117                           !as

; ******** back
   227  1090 a900                lda #.v
   228  1092 8f84cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  1096 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1535                          	+PUTB 5, >E_IOBUF

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  1098 e220                sep #$20
   117                           !as

; ******** back
   227  109a a9b0                lda #.v
   228  109c 8f85cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  10a0 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1536                          	+PUTB 6, ^E_IOBUF

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  10a2 e220                sep #$20
   117                           !as

; ******** back
   227  10a4 a917                lda #.v
   228  10a6 8f86cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  10aa c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1537                          	+MLI $c8

; ******** macro from edit816.a
   211                          .c
   212  10ac 22101000            jsl $001010 
   213  10b0 c8                  !byte .c
   214  10b1 80cb17              !24 E_PARM
   215  10b4 29ff00              and #$00ff

; ******** Source: edit816.a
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
  1553                          	+PUTB 0, 1

; ******** macro from edit816.a
   225                          .off,.v
   226                           +A8

; ******** macro from edit816.a
   116  10cd e220                sep #$20
   117                           !as

; ******** back
   227  10cf a901                lda #.v
   228  10d1 8f80cb17            sta E_PARM+.off
   229                           +A16

; ******** macro from edit816.a
   120  10d5 c220                rep #$20
   121                           !al

; ******** back

; ******** Source: edit816.a
  1554                          	+A8

; ******** macro from edit816.a
   116  10d7 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1555  10d9 a534               	lda ref
  1556  10db 8f81cb17           	sta E_PARM+1
  1557                          	+A16

; ******** macro from edit816.a
   120  10df c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1558  10e1 6434               	stz ref
  1559                          	+MLI $cc

; ******** macro from edit816.a
   211                          .c
   212  10e3 22101000            jsl $001010 
   213  10e7 cc                  !byte .c
   214  10e8 80cb17              !24 E_PARM
   215  10eb 29ff00              and #$00ff

; ******** Source: edit816.a
  1560  10ee f00b               	beq .r
  1561  10f0 aa                 	tax
  1562                          	+ZERO32 msg			;

; ******** macro from edit816.a
   171                          .r
   172  10f1 a530                lda .r
   173  10f3 0532                ora .r+2

; ******** Source: edit816.a
  1562                           (a first error is the one shown)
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
  1632                          	+A8

; ******** macro from edit816.a
   116  1174 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1633  1176 9f40cb17           	sta E_MBUF,x
  1634                          	+A16

; ******** macro from edit816.a
   120  117a c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
  1685                          	+ZERO32 t0

; ******** macro from edit816.a
   171                          .r
   172  126c a550                lda .r
   173  126e 0552                ora .r+2

; ******** Source: edit816.a
  1686  1270 f05a               	beq .r
  1687                          	+PHYS t0, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1272 18                  clc
   135  1273 a544                lda .a
   136  1275 6550                adc .b
   137  1277 8548                sta .r
   138  1279 a546                lda .a+2
   139  127b 6552                adc .b+2
   140  127d 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  127f a552                lda .a+2
   153  1281 c59a                cmp .b+2
   154  1283 d004                bne +
   155  1285 a550                lda .a
   156  1287 c598                cmp .b
   157                          +

; ******** back
   181  1289 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  128b 18                  clc
   135  128c a548                lda .a
   136  128e 659c                adc .b
   137  1290 8548                sta .r
   138  1292 a54a                lda .a+2
   139  1294 659e                adc .b+2
   140  1296 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
  1688                          .l:
  1689                          	+PREV ptr

; ******** macro from edit816.a
   192                          .p
   193                           +CMP32 .p, gea

; ******** macro from edit816.a
   151                          .a,.b
   152  1298 a54a                lda .a+2
   153  129a c5a6                cmp .b+2
   154  129c d004                bne +
   155  129e a548                lda .a
   156  12a0 c5a4                cmp .b
   157                          +

; ******** back
   194  12a2 d008                bne +
   195                           +LD32 gsa, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  12a4 a5a0                lda .s
   129  12a6 8548                sta .r
   130  12a8 a5a2                lda .s+2
   131  12aa 854a                sta .r+2

; ******** back
   196                          +
   197                           +DEC32 .p

; ******** macro from edit816.a
   165                          .r
   166  12ac a548                lda .r
   167  12ae d002                bne +
   168  12b0 c64a                dec .r+2
   169  12b2 c648               + dec .r

; ******** back

; ******** Source: edit816.a
  1690  12b4 a748               	lda [ptr]
  1691  12b6 29ff00             	and #$00ff
  1692  12b9 c90d00             	cmp #13
  1693  12bc f00e               	beq .r
  1694                          	+DEC32 t0

; ******** macro from edit816.a
   165                          .r
   166  12be a550                lda .r
   167  12c0 d002                bne +
   168  12c2 c652                dec .r+2
   169  12c4 c650               + dec .r

; ******** Source: edit816.a
  1695                          	+ZERO32 t0

; ******** macro from edit816.a
   171                          .r
   172  12c6 a550                lda .r
   173  12c8 0552                ora .r+2

; ******** Source: edit816.a
  1696  12ca d0cc               	bne .l
  1697                          .r:
  1698  12cc 60                 	rts
  1699                          
  1700                          ; the end of the line holding t0 (its return, or the end of the text) -> t0. Changes ptr
  1701                          	!zone lineend
  1702                          lineend:
  1703                          	+PHYS t0, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  12cd 18                  clc
   135  12ce a544                lda .a
   136  12d0 6550                adc .b
   137  12d2 8548                sta .r
   138  12d4 a546                lda .a+2
   139  12d6 6552                adc .b+2
   140  12d8 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  12da a552                lda .a+2
   153  12dc c59a                cmp .b+2
   154  12de d004                bne +
   155  12e0 a550                lda .a
   156  12e2 c598                cmp .b
   157                          +

; ******** back
   181  12e4 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  12e6 18                  clc
   135  12e7 a548                lda .a
   136  12e9 659c                adc .b
   137  12eb 8548                sta .r
   138  12ed a54a                lda .a+2
   139  12ef 659e                adc .b+2
   140  12f1 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
  1704                          .l:
  1705                          	+CMP32 t0, len

; ******** macro from edit816.a
   151                          .a,.b
   152  12f3 a552                lda .a+2
   153  12f5 c506                cmp .b+2
   154  12f7 d004                bne +
   155  12f9 a550                lda .a
   156  12fb c504                cmp .b
   157                          +

; ******** Source: edit816.a
  1706  12fd b02c               	bcs .r
  1707  12ff a748               	lda [ptr]
  1708  1301 29ff00             	and #$00ff
  1709  1304 c90d00             	cmp #13
  1710  1307 f022               	beq .r
  1711                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  1309 e648                inc .r
   161  130b d002                bne +
   162  130d e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  130f a54a                lda .a+2
   153  1311 c5a2                cmp .b+2
   154  1313 d004                bne +
   155  1315 a548                lda .a
   156  1317 c5a0                cmp .b
   157                          +

; ******** back
   188  1319 d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  131b a5a4                lda .s
   129  131d 8548                sta .r
   130  131f a5a6                lda .s+2
   131  1321 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
  1712                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  1323 e650                inc .r
   161  1325 d002                bne +
   162  1327 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
  1713  1329 80c8               	bra .l
  1714                          .r:
  1715  132b 60                 	rts
  1716                          
  1717                          ; is there room for t1 more bytes? carry clear if so, else "Buffer full" and carry set.
  1718                          ; Changes t5 only
  1719                          	!zone room
  1720                          room:
  1721                          	+SUB32 size, len, t5

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  132c 38                  sec
   144  132d a500                lda .a
   145  132f e504                sbc .b
   146  1331 8564                sta .r
   147  1333 a502                lda .a+2
   148  1335 e506                sbc .b+2
   149  1337 8566                sta .r+2

; ******** Source: edit816.a
  1722                          	+DEC32 t5

; ******** macro from edit816.a
   165                          .r
   166  1339 a564                lda .r
   167  133b d002                bne +
   168  133d c666                dec .r+2
   169  133f c664               + dec .r

; ******** Source: edit816.a
  1723                          	+CMP32 t5, t1

; ******** macro from edit816.a
   151                          .a,.b
   152  1341 a566                lda .a+2
   153  1343 c556                cmp .b+2
   154  1345 d004                bne +
   155  1347 a564                lda .a
   156  1349 c554                cmp .b
   157                          +

; ******** Source: edit816.a
  1724  134b 9002               	bcc .no
  1725  134d 18                 	clc
  1726  134e 60                 	rts
  1727                          .no:
  1728                          	+MSG m_full

; ******** macro from edit816.a
   199                          .s
   200  134f a9ec1a              lda #.s
   201  1352 8530                sta msg
   202  1354 a91e00              lda #EDB
   203  1357 8532                sta msg+2

; ******** Source: edit816.a
  1729  1359 38                 	sec
  1730  135a 60                 	rts
  1731                          
  1732                          ; the gap to t0 (moving the text between there and where it was). Keeps t0-t5
  1733                          	!zone gapto
  1734                          gapto:
  1735                          	+CMP32 t0, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  135b a552                lda .a+2
   153  135d c59a                cmp .b+2
   154  135f d004                bne +
   155  1361 a550                lda .a
   156  1363 c598                cmp .b
   157                          +

; ******** Source: edit816.a
  1736  1365 d001               	bne +
  1737  1367 60                 	rts
  1738  1368 9054               +	bcc .dn
  1739                          	+ZERO32 gl			;

; ******** macro from edit816.a
   171                          .r
   172  136a a59c                lda .r
   173  136c 059e                ora .r+2

; ******** Source: edit816.a
  1739                           later: the text after the gap comes down
  1740  136e d003               	bne +
  1741  1370 4c1114             	jmp .s
  1742                          +
  1743                          	+ADD32 buf, gs, ptr2

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1373 18                  clc
   135  1374 a544                lda .a
   136  1376 6598                adc .b
   137  1378 854c                sta .r
   138  137a a546                lda .a+2
   139  137c 659a                adc .b+2
   140  137e 854e                sta .r+2

; ******** Source: edit816.a
  1744                          	+ADD32 ptr2, gl, ptr

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1380 18                  clc
   135  1381 a54c                lda .a
   136  1383 659c                adc .b
   137  1385 8548                sta .r
   138  1387 a54e                lda .a+2
   139  1389 659e                adc .b+2
   140  138b 854a                sta .r+2

; ******** Source: edit816.a
  1745                          	+SUB32 t0, gs, t6

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  138d 38                  sec
   144  138e a550                lda .a
   145  1390 e598                sbc .b
   146  1392 8568                sta .r
   147  1394 a552                lda .a+2
   148  1396 e59a                sbc .b+2
   149  1398 856a                sta .r+2

; ******** Source: edit816.a
  1746                          .f:
  1747                          	+A8

; ******** macro from edit816.a
   116  139a e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1748  139c a748               	lda [ptr]
  1749  139e 874c               	sta [ptr2]
  1750                          	+A16

; ******** macro from edit816.a
   120  13a0 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1751                          	+INC32 ptr

; ******** macro from edit816.a
   159                          .r
   160  13a2 e648                inc .r
   161  13a4 d002                bne +
   162  13a6 e64a                inc .r+2
   163                          +

; ******** Source: edit816.a
  1752                          	+INC32 ptr2

; ******** macro from edit816.a
   159                          .r
   160  13a8 e64c                inc .r
   161  13aa d002                bne +
   162  13ac e64e                inc .r+2
   163                          +

; ******** Source: edit816.a
  1753                          	+DEC32 t6

; ******** macro from edit816.a
   165                          .r
   166  13ae a568                lda .r
   167  13b0 d002                bne +
   168  13b2 c66a                dec .r+2
   169  13b4 c668               + dec .r

; ******** Source: edit816.a
  1754                          	+ZERO32 t6

; ******** macro from edit816.a
   171                          .r
   172  13b6 a568                lda .r
   173  13b8 056a                ora .r+2

; ******** Source: edit816.a
  1755  13ba d0de               	bne .f
  1756  13bc 8053               	bra .s
  1757                          .dn:
  1758                          	+ZERO32 gl			;

; ******** macro from edit816.a
   171                          .r
   172  13be a59c                lda .r
   173  13c0 059e                ora .r+2

; ******** Source: edit816.a
  1758                           sooner: the text before the gap goes up
  1759  13c2 f04d               	beq .s
  1760                          	+ADD32 buf, gs, ptr

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  13c4 18                  clc
   135  13c5 a544                lda .a
   136  13c7 6598                adc .b
   137  13c9 8548                sta .r
   138  13cb a546                lda .a+2
   139  13cd 659a                adc .b+2
   140  13cf 854a                sta .r+2

; ******** Source: edit816.a
  1761                          	+ADD32 ptr, gl, ptr2

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  13d1 18                  clc
   135  13d2 a548                lda .a
   136  13d4 659c                adc .b
   137  13d6 854c                sta .r
   138  13d8 a54a                lda .a+2
   139  13da 659e                adc .b+2
   140  13dc 854e                sta .r+2

; ******** Source: edit816.a
  1762                          	+SUB32 gs, t0, t6

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  13de 38                  sec
   144  13df a598                lda .a
   145  13e1 e550                sbc .b
   146  13e3 8568                sta .r
   147  13e5 a59a                lda .a+2
   148  13e7 e552                sbc .b+2
   149  13e9 856a                sta .r+2

; ******** Source: edit816.a
  1763                          .b:
  1764                          	+DEC32 ptr

; ******** macro from edit816.a
   165                          .r
   166  13eb a548                lda .r
   167  13ed d002                bne +
   168  13ef c64a                dec .r+2
   169  13f1 c648               + dec .r

; ******** Source: edit816.a
  1765                          	+DEC32 ptr2

; ******** macro from edit816.a
   165                          .r
   166  13f3 a54c                lda .r
   167  13f5 d002                bne +
   168  13f7 c64e                dec .r+2
   169  13f9 c64c               + dec .r

; ******** Source: edit816.a
  1766                          	+A8

; ******** macro from edit816.a
   116  13fb e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  1767  13fd a748               	lda [ptr]
  1768  13ff 874c               	sta [ptr2]
  1769                          	+A16

; ******** macro from edit816.a
   120  1401 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  1770                          	+DEC32 t6

; ******** macro from edit816.a
   165                          .r
   166  1403 a568                lda .r
   167  1405 d002                bne +
   168  1407 c66a                dec .r+2
   169  1409 c668               + dec .r

; ******** Source: edit816.a
  1771                          	+ZERO32 t6

; ******** macro from edit816.a
   171                          .r
   172  140b a568                lda .r
   173  140d 056a                ora .r+2

; ******** Source: edit816.a
  1772  140f d0da               	bne .b
  1773                          .s:
  1774                          	+LD32 t0, gs

; ******** macro from edit816.a
   127                          .s,.r
   128  1411 a550                lda .s
   129  1413 8598                sta .r
   130  1415 a552                lda .s+2
   131  1417 859a                sta .r+2

; ******** Source: edit816.a
  1775                          ; gsa and gea from gs and gl
  1776                          setga:
  1777                          	+ADD32 buf, gs, gsa

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1419 18                  clc
   135  141a a544                lda .a
   136  141c 6598                adc .b
   137  141e 85a0                sta .r
   138  1420 a546                lda .a+2
   139  1422 659a                adc .b+2
   140  1424 85a2                sta .r+2

; ******** Source: edit816.a
  1778                          	+ADD32 gsa, gl, gea

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1426 18                  clc
   135  1427 a5a0                lda .a
   136  1429 659c                adc .b
   137  142b 85a4                sta .r
   138  142d a5a2                lda .a+2
   139  142f 659e                adc .b+2
   140  1431 85a6                sta .r+2

; ******** Source: edit816.a
  1779  1433 60                 	rts
  1780                          
  1781                          ; make room for t1 bytes at t0: the gap goes there and they come out of it, so they're at
  1782                          ; buf + t0 on (the block moves with the text after them). Keeps t0-t5
  1783                          	!zone gap
  1784                          gap:
  1785  1434 205b13             	jsr gapto
  1786                          	+ADD32 gs, t1, gs

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1437 18                  clc
   135  1438 a598                lda .a
   136  143a 6554                adc .b
   137  143c 8598                sta .r
   138  143e a59a                lda .a+2
   139  1440 6556                adc .b+2
   140  1442 859a                sta .r+2

; ******** Source: edit816.a
  1787                          	+SUB32 gl, t1, gl

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  1444 38                  sec
   144  1445 a59c                lda .a
   145  1447 e554                sbc .b
   146  1449 859c                sta .r
   147  144b a59e                lda .a+2
   148  144d e556                sbc .b+2
   149  144f 859e                sta .r+2

; ******** Source: edit816.a
  1788                          	+ADD32 len, t1, len

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1451 18                  clc
   135  1452 a504                lda .a
   136  1454 6554                adc .b
   137  1456 8504                sta .r
   138  1458 a506                lda .a+2
   139  145a 6556                adc .b+2
   140  145c 8506                sta .r+2

; ******** Source: edit816.a
  1789  145e 201914             	jsr setga
  1790                          	+CMP32 bks, t0			;

; ******** macro from edit816.a
   151                          .a,.b
   152  1461 a51e                lda .a+2
   153  1463 c552                cmp .b+2
   154  1465 d004                bne +
   155  1467 a51c                lda .a
   156  1469 c550                cmp .b
   157                          +

; ******** Source: edit816.a
  1790                           a block that starts here or later moves
  1791  146b 900d               	bcc .g1
  1792                          	+ADD32 bks, t1, bks

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  146d 18                  clc
   135  146e a51c                lda .a
   136  1470 6554                adc .b
   137  1472 851c                sta .r
   138  1474 a51e                lda .a+2
   139  1476 6556                adc .b+2
   140  1478 851e                sta .r+2

; ******** Source: edit816.a
  1793                          .g1:
  1794                          	+CMP32 bke, t0			;

; ******** macro from edit816.a
   151                          .a,.b
   152  147a a522                lda .a+2
   153  147c c552                cmp .b+2
   154  147e d004                bne +
   155  1480 a520                lda .a
   156  1482 c550                cmp .b
   157                          +

; ******** Source: edit816.a
  1794                           one that ends after here grows or moves
  1795  1484 f00f               	beq .g2
  1796  1486 900d               	bcc .g2
  1797                          	+ADD32 bke, t1, bke

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1488 18                  clc
   135  1489 a520                lda .a
   136  148b 6554                adc .b
   137  148d 8520                sta .r
   138  148f a522                lda .a+2
   139  1491 6556                adc .b+2
   140  1493 8522                sta .r+2

; ******** Source: edit816.a
  1798                          .g2:
  1799  1495 60                 	rts
  1800                          
  1801                          ; t1 bytes at t0 go: the gap goes there and takes them in (the block and the top of the
  1802                          ; screen follow). Keeps t0, t1
  1803                          	!zone cut
  1804                          cut:
  1805                          	+ZERO32 t1

; ******** macro from edit816.a
   171                          .r
   172  1496 a554                lda .r
   173  1498 0556                ora .r+2

; ******** Source: edit816.a
  1806  149a d001               	bne .go
  1807  149c 60                 	rts
  1808                          .go:
  1809  149d 205b13             	jsr gapto
  1810                          	+ADD32 gl, t1, gl

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  14a0 18                  clc
   135  14a1 a59c                lda .a
   136  14a3 6554                adc .b
   137  14a5 859c                sta .r
   138  14a7 a59e                lda .a+2
   139  14a9 6556                adc .b+2
   140  14ab 859e                sta .r+2

; ******** Source: edit816.a
  1811                          	+SUB32 len, t1, len

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  14ad 38                  sec
   144  14ae a504                lda .a
   145  14b0 e554                sbc .b
   146  14b2 8504                sta .r
   147  14b4 a506                lda .a+2
   148  14b6 e556                sbc .b+2
   149  14b8 8506                sta .r+2

; ******** Source: edit816.a
  1812  14ba 201914             	jsr setga
  1813                          	+ADD32 t0, t1, t2		;

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  14bd 18                  clc
   135  14be a550                lda .a
   136  14c0 6554                adc .b
   137  14c2 8558                sta .r
   138  14c4 a552                lda .a+2
   139  14c6 6556                adc .b+2
   140  14c8 855a                sta .r+2

; ******** Source: edit816.a
  1813                           the end of what went
  1814  14ca a21c00             	ldx #bks
  1815  14cd 200015             	jsr .adj
  1816  14d0 a22000             	ldx #bke
  1817  14d3 200015             	jsr .adj
  1818                          	+CMP32 t0, top

; ******** macro from edit816.a
   151                          .a,.b
   152  14d6 a552                lda .a+2
   153  14d8 c50e                cmp .b+2
   154  14da d004                bne +
   155  14dc a550                lda .a
   156  14de c50c                cmp .b
   157                          +

; ******** Source: edit816.a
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
  1871                          	+CMP32 top, len

; ******** macro from edit816.a
   151                          .a,.b
   152  1531 a50e                lda .a+2
   153  1533 c506                cmp .b+2
   154  1535 d004                bne +
   155  1537 a50c                lda .a
   156  1539 c504                cmp .b
   157                          +

; ******** Source: edit816.a
  1872  153b f00a               	beq .a
  1873  153d 9008               	bcc .a
  1874                          	+LD32 len, top

; ******** macro from edit816.a
   127                          .s,.r
   128  153f a504                lda .s
   129  1541 850c                sta .r
   130  1543 a506                lda .s+2
   131  1545 850e                sta .r+2

; ******** Source: edit816.a
  1875                          .a:
  1876                          	+LD32 top, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  1547 a50c                lda .s
   129  1549 8550                sta .r
   130  154b a50e                lda .s+2
   131  154d 8552                sta .r+2

; ******** Source: edit816.a
  1877  154f 206c12             	jsr linestart
  1878                          	+LD32 t0, top

; ******** macro from edit816.a
   127                          .s,.r
   128  1552 a550                lda .s
   129  1554 850c                sta .r
   130  1556 a552                lda .s+2
   131  1558 850e                sta .r+2

; ******** Source: edit816.a
  1879                          	+CLR32 t1

; ******** macro from edit816.a
   123                          .r
   124  155a 6454                stz .r
   125  155c 6456                stz .r+2

; ******** Source: edit816.a
  1880                          	+CLR32 t2

; ******** macro from edit816.a
   123                          .r
   124  155e 6458                stz .r
   125  1560 645a                stz .r+2

; ******** Source: edit816.a
  1881                          	+PHYS t2, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  1562 18                  clc
   135  1563 a544                lda .a
   136  1565 6558                adc .b
   137  1567 8548                sta .r
   138  1569 a546                lda .a+2
   139  156b 655a                adc .b+2
   140  156d 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  156f a55a                lda .a+2
   153  1571 c59a                cmp .b+2
   154  1573 d004                bne +
   155  1575 a558                lda .a
   156  1577 c598                cmp .b
   157                          +

; ******** back
   181  1579 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  157b 18                  clc
   135  157c a548                lda .a
   136  157e 659c                adc .b
   137  1580 8548                sta .r
   138  1582 a54a                lda .a+2
   139  1584 659e                adc .b+2
   140  1586 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
  1882                          	+LD32 t0, t2

; ******** macro from edit816.a
   127                          .s,.r
   128  1588 a550                lda .s
   129  158a 8558                sta .r
   130  158c a552                lda .s+2
   131  158e 855a                sta .r+2

; ******** Source: edit816.a
  1883                          .c:
  1884                          	+ZERO32 t2

; ******** macro from edit816.a
   171                          .r
   172  1590 a558                lda .r
   173  1592 055a                ora .r+2

; ******** Source: edit816.a
  1885  1594 f034               	beq .e
  1886  1596 a748               	lda [ptr]
  1887  1598 29ff00             	and #$00ff
  1888  159b c90d00             	cmp #13
  1889  159e d006               	bne .n
  1890                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  15a0 e654                inc .r
   161  15a2 d002                bne +
   162  15a4 e656                inc .r+2
   163                          +

; ******** Source: edit816.a
  1891                          .n:
  1892                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  15a6 e648                inc .r
   161  15a8 d002                bne +
   162  15aa e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  15ac a54a                lda .a+2
   153  15ae c5a2                cmp .b+2
   154  15b0 d004                bne +
   155  15b2 a548                lda .a
   156  15b4 c5a0                cmp .b
   157                          +

; ******** back
   188  15b6 d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  15b8 a5a4                lda .s
   129  15ba 8548                sta .r
   130  15bc a5a6                lda .s+2
   131  15be 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
  1893                          	+DEC32 t2

; ******** macro from edit816.a
   165                          .r
   166  15c0 a558                lda .r
   167  15c2 d002                bne +
   168  15c4 c65a                dec .r+2
   169  15c6 c658               + dec .r

; ******** Source: edit816.a
  1894  15c8 80c6               	bra .c
  1895                          .e:
  1896                          	+LD32 t1, topln

; ******** macro from edit816.a
   127                          .s,.r
   128  15ca a554                lda .s
   129  15cc 8510                sta .r
   130  15ce a556                lda .s+2
   131  15d0 8512                sta .r+2

; ******** Source: edit816.a
  1897  15d2 60                 	rts
  1898                          
  1899                          ; ---------------------------------------------------------------- the screen
  1900                          
  1901                          ; move the top of the screen and the left column so the cursor is on the screen; work
  1902                          ; out row and col
  1903                          	!zone visible
  1904                          visible:
  1905                          	+LD32 cur, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  15d3 a508                lda .s
   129  15d5 8550                sta .r
   130  15d7 a50a                lda .s+2
   131  15d9 8552                sta .r+2

; ******** Source: edit816.a
  1906  15db 206c12             	jsr linestart
  1907                          	+LD32 t0, t3			;

; ******** macro from edit816.a
   127                          .s,.r
   128  15de a550                lda .s
   129  15e0 855c                sta .r
   130  15e2 a552                lda .s+2
   131  15e4 855e                sta .r+2

; ******** Source: edit816.a
  1907                           the cursor's line
  1908                          .u:
  1909                          	+CMP32 top, t3			;

; ******** macro from edit816.a
   151                          .a,.b
   152  15e6 a50e                lda .a+2
   153  15e8 c55e                cmp .b+2
   154  15ea d004                bne +
   155  15ec a50c                lda .a
   156  15ee c55c                cmp .b
   157                          +

; ******** Source: edit816.a
  1909                           above the top: the top goes up a line at a time
  1910  15f0 f027               	beq .d
  1911  15f2 9025               	bcc .d
  1912                          	+LD32 top, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  15f4 a50c                lda .s
   129  15f6 8550                sta .r
   130  15f8 a50e                lda .s+2
   131  15fa 8552                sta .r+2

; ******** Source: edit816.a
  1913                          	+DEC32 t0

; ******** macro from edit816.a
   165                          .r
   166  15fc a550                lda .r
   167  15fe d002                bne +
   168  1600 c652                dec .r+2
   169  1602 c650               + dec .r

; ******** Source: edit816.a
  1914  1604 206c12             	jsr linestart
  1915                          	+LD32 t0, top

; ******** macro from edit816.a
   127                          .s,.r
   128  1607 a550                lda .s
   129  1609 850c                sta .r
   130  160b a552                lda .s+2
   131  160d 850e                sta .r+2

; ******** Source: edit816.a
  1916                          	+DEC32 topln

; ******** macro from edit816.a
   165                          .r
   166  160f a510                lda .r
   167  1611 d002                bne +
   168  1613 c612                dec .r+2
   169  1615 c610               + dec .r

; ******** Source: edit816.a
  1917  1617 80cd               	bra .u
  1918                          .d:
  1919                          	+CLR32 t4			;

; ******** macro from edit816.a
   123                          .r
   124  1619 6460                stz .r
   125  161b 6462                stz .r+2

; ******** Source: edit816.a
  1919                           the rows from the top to the cursor's line
  1920                          	+LD32 top, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  161d a50c                lda .s
   129  161f 8550                sta .r
   130  1621 a50e                lda .s+2
   131  1623 8552                sta .r+2

; ******** Source: edit816.a
  1921                          .c:
  1922                          	+CMP32 t0, t3

; ******** macro from edit816.a
   151                          .a,.b
   152  1625 a552                lda .a+2
   153  1627 c55e                cmp .b+2
   154  1629 d004                bne +
   155  162b a550                lda .a
   156  162d c55c                cmp .b
   157                          +

; ******** Source: edit816.a
  1923  162f b011               	bcs .s
  1924  1631 20cd12             	jsr lineend
  1925                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  1634 e650                inc .r
   161  1636 d002                bne +
   162  1638 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
  1926                          	+INC32 t4

; ******** macro from edit816.a
   159                          .r
   160  163a e660                inc .r
   161  163c d002                bne +
   162  163e e662                inc .r+2
   163                          +

; ******** Source: edit816.a
  1927  1640 80e3               	bra .c
  1928                          .s:
  1929  1642 a562               	lda t4+2			; below the bottom: the top comes down
  1930  1644 d007               	bne .dn
  1931  1646 a560               	lda t4
  1932  1648 c92100             	cmp #ROWS
  1933  164b 9029               	bcc .h
  1934                          .dn:
  1935                          	+LD32 top, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  164d a50c                lda .s
   129  164f 8550                sta .r
   130  1651 a50e                lda .s+2
   131  1653 8552                sta .r+2

; ******** Source: edit816.a
  1936  1655 20cd12             	jsr lineend
  1937                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  1658 e650                inc .r
   161  165a d002                bne +
   162  165c e652                inc .r+2
   163                          +

; ******** Source: edit816.a
  1938                          	+LD32 t0, top

; ******** macro from edit816.a
   127                          .s,.r
   128  165e a550                lda .s
   129  1660 850c                sta .r
   130  1662 a552                lda .s+2
   131  1664 850e                sta .r+2

; ******** Source: edit816.a
  1939                          	+INC32 topln

; ******** macro from edit816.a
   159                          .r
   160  1666 e610                inc .r
   161  1668 d002                bne +
   162  166a e612                inc .r+2
   163                          +

; ******** Source: edit816.a
  1940                          	+DEC32 t4

; ******** macro from edit816.a
   165                          .r
   166  166c a560                lda .r
   167  166e d002                bne +
   168  1670 c662                dec .r+2
   169  1672 c660               + dec .r

; ******** Source: edit816.a
  1941  1674 80cc               	bra .s
  1942                          .h:
  1943                          	+LD32 t4, row

; ******** macro from edit816.a
   127                          .s,.r
   128  1676 a560                lda .s
   129  1678 8524                sta .r
   130  167a a562                lda .s+2
   131  167c 8526                sta .r+2

; ******** Source: edit816.a
  1944                          	+SUB32 cur, t3, col

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  167e 38                  sec
   144  167f a508                lda .a
   145  1681 e55c                sbc .b
   146  1683 8528                sta .r
   147  1685 a50a                lda .a+2
   148  1687 e55e                sbc .b+2
   149  1689 852a                sta .r+2

; ******** Source: edit816.a
  1945                          	+CMP32 col, lcol		;

; ******** macro from edit816.a
   151                          .a,.b
   152  168b a52a                lda .a+2
   153  168d c516                cmp .b+2
   154  168f d004                bne +
   155  1691 a528                lda .a
   156  1693 c514                cmp .b
   157                          +

; ******** Source: edit816.a
  1945                           the column: on the screen, or the screen moves
  1946  1695 901b               	bcc .x				; (to have the cursor 60 columns in)
  1947  1697 18                 	clc
  1948  1698 a514               	lda lcol
  1949  169a 695000             	adc #COLS
  1950  169d 8564               	sta t5
  1951  169f a516               	lda lcol+2
  1952  16a1 690000             	adc #0
  1953  16a4 8566               	sta t5+2
  1954                          	+CMP32 col, t5

; ******** macro from edit816.a
   151                          .a,.b
   152  16a6 a52a                lda .a+2
   153  16a8 c566                cmp .b+2
   154  16aa d004                bne +
   155  16ac a528                lda .a
   156  16ae c564                cmp .b
   157                          +

; ******** Source: edit816.a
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
  1965                          	+CLR32 t5

; ******** macro from edit816.a
   123                          .r
   124  16c3 6464                stz .r
   125  16c5 6466                stz .r+2

; ******** Source: edit816.a
  1966                          .y:
  1967                          	+LD32 t5, lcol

; ******** macro from edit816.a
   127                          .s,.r
   128  16c7 a564                lda .s
   129  16c9 8514                sta .r
   130  16cb a566                lda .s+2
   131  16cd 8516                sta .r+2

; ******** Source: edit816.a
  1968                          .r:
  1969  16cf 60                 	rts
  1970                          
  1971                          ; draw the text, the status bar and the cursor
  1972                          	!zone render
  1973                          render:
  1974                          	+PHYS top, ptr

; ******** macro from edit816.a
   178                          .o,.p
   179                           +ADD32 buf, .o, .p 

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  16d0 18                  clc
   135  16d1 a544                lda .a
   136  16d3 650c                adc .b
   137  16d5 8548                sta .r
   138  16d7 a546                lda .a+2
   139  16d9 650e                adc .b+2
   140  16db 854a                sta .r+2

; ******** back
   180                           +CMP32 .o, gs

; ******** macro from edit816.a
   151                          .a,.b
   152  16dd a50e                lda .a+2
   153  16df c59a                cmp .b+2
   154  16e1 d004                bne +
   155  16e3 a50c                lda .a
   156  16e5 c598                cmp .b
   157                          +

; ******** back
   181  16e7 900d                bcc +
   182                           +ADD32 .p, gl, .p

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  16e9 18                  clc
   135  16ea a548                lda .a
   136  16ec 659c                adc .b
   137  16ee 8548                sta .r
   138  16f0 a54a                lda .a+2
   139  16f2 659e                adc .b+2
   140  16f4 854a                sta .r+2

; ******** back
   183                          +

; ******** Source: edit816.a
  1975                          	+LD32 top, t1			;

; ******** macro from edit816.a
   127                          .s,.r
   128  16f6 a50c                lda .s
   129  16f8 8554                sta .r
   130  16fa a50e                lda .s+2
   131  16fc 8556                sta .r+2

; ******** Source: edit816.a
  1975                           where the row starts in the text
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
  1988                          +	+LD32 lcol, t2			;

; ******** macro from edit816.a
   127                          .s,.r
   128  1718 a514                lda .s
   129  171a 8558                sta .r
   130  171c a516                lda .s+2
   131  171e 855a                sta .r+2

; ******** Source: edit816.a
  1988                           the columns left of the screen
  1989                          .sk:
  1990                          	+ZERO32 t2

; ******** macro from edit816.a
   171                          .r
   172  1720 a558                lda .r
   173  1722 055a                ora .r+2

; ******** Source: edit816.a
  1991  1724 f040               	beq .ch
  1992                          	+CMP32 t1, len

; ******** macro from edit816.a
   151                          .a,.b
   152  1726 a556                lda .a+2
   153  1728 c506                cmp .b+2
   154  172a d004                bne +
   155  172c a554                lda .a
   156  172e c504                cmp .b
   157                          +

; ******** Source: edit816.a
  1993  1730 b034               	bcs .ch
  1994  1732 a748               	lda [ptr]
  1995  1734 29ff00             	and #$00ff
  1996  1737 c90d00             	cmp #13
  1997  173a f02a               	beq .ch
  1998                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  173c e648                inc .r
   161  173e d002                bne +
   162  1740 e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  1742 a54a                lda .a+2
   153  1744 c5a2                cmp .b+2
   154  1746 d004                bne +
   155  1748 a548                lda .a
   156  174a c5a0                cmp .b
   157                          +

; ******** back
   188  174c d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  174e a5a4                lda .s
   129  1750 8548                sta .r
   130  1752 a5a6                lda .s+2
   131  1754 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
  1999                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  1756 e654                inc .r
   161  1758 d002                bne +
   162  175a e656                inc .r+2
   163                          +

; ******** Source: edit816.a
  2000                          	+DEC32 t2

; ******** macro from edit816.a
   165                          .r
   166  175c a558                lda .r
   167  175e d002                bne +
   168  1760 c65a                dec .r+2
   169  1762 c658               + dec .r

; ******** Source: edit816.a
  2001  1764 80ba               	bra .sk
  2002                          .ch:
  2003  1766 a58c               	lda vx
  2004  1768 c95000             	cmp #COLS
  2005  176b 9003               	bcc +
  2006  176d 4cf917             	jmp .long
  2007                          +	+CMP32 t1, len

; ******** macro from edit816.a
   151                          .a,.b
   152  1770 a556                lda .a+2
   153  1772 c506                cmp .b+2
   154  1774 d004                bne +
   155  1776 a554                lda .a
   156  1778 c504                cmp .b
   157                          +

; ******** Source: edit816.a
  2008  177a 9003               	bcc +
  2009  177c 4ce117             	jmp .eot
  2010  177f a57a               +	lda norm			; the block inverted
  2011  1781 855c               	sta t3
  2012  1783 a570               	lda blk
  2013  1785 f01c               	beq .na
  2014                          	+CMP32 t1, bks

; ******** macro from edit816.a
   151                          .a,.b
   152  1787 a556                lda .a+2
   153  1789 c51e                cmp .b+2
   154  178b d004                bne +
   155  178d a554                lda .a
   156  178f c51c                cmp .b
   157                          +

; ******** Source: edit816.a
  2015  1791 9010               	bcc .na
  2016                          	+CMP32 t1, bke

; ******** macro from edit816.a
   151                          .a,.b
   152  1793 a556                lda .a+2
   153  1795 c522                cmp .b+2
   154  1797 d004                bne +
   155  1799 a554                lda .a
   156  179b c520                cmp .b
   157                          +

; ******** Source: edit816.a
  2017  179d b004               	bcs .na
  2018  179f a57c               	lda inv
  2019  17a1 855c               	sta t3
  2020                          .na:
  2021  17a3 a748               	lda [ptr]
  2022  17a5 29ff00             	and #$00ff
  2023  17a8 8560               	sta t4
  2024                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  17aa e648                inc .r
   161  17ac d002                bne +
   162  17ae e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  17b0 a54a                lda .a+2
   153  17b2 c5a2                cmp .b+2
   154  17b4 d004                bne +
   155  17b6 a548                lda .a
   156  17b8 c5a0                cmp .b
   157                          +

; ******** back
   188  17ba d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  17bc a5a4                lda .s
   129  17be 8548                sta .r
   130  17c0 a5a6                lda .s+2
   131  17c2 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
  2025                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  17c4 e654                inc .r
   161  17c6 d002                bne +
   162  17c8 e656                inc .r+2
   163                          +

; ******** Source: edit816.a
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
  2051                          	+CMP32 t1, len

; ******** macro from edit816.a
   151                          .a,.b
   152  17f9 a556                lda .a+2
   153  17fb c506                cmp .b+2
   154  17fd d004                bne +
   155  17ff a554                lda .a
   156  1801 c504                cmp .b
   157                          +

; ******** Source: edit816.a
  2052  1803 b04e               	bcs .le
  2053  1805 a748               	lda [ptr]
  2054  1807 29ff00             	and #$00ff
  2055  180a c90d00             	cmp #13
  2056  180d f022               	beq .lc
  2057                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  180f e648                inc .r
   161  1811 d002                bne +
   162  1813 e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  1815 a54a                lda .a+2
   153  1817 c5a2                cmp .b+2
   154  1819 d004                bne +
   155  181b a548                lda .a
   156  181d c5a0                cmp .b
   157                          +

; ******** back
   188  181f d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  1821 a5a4                lda .s
   129  1823 8548                sta .r
   130  1825 a5a6                lda .s+2
   131  1827 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
  2058                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  1829 e654                inc .r
   161  182b d002                bne +
   162  182d e656                inc .r+2
   163                          +

; ******** Source: edit816.a
  2059  182f 80c8               	bra .long
  2060                          .lc:
  2061                          	+NEXT ptr

; ******** macro from edit816.a
   185                          .p
   186                           +INC32 .p

; ******** macro from edit816.a
   159                          .r
   160  1831 e648                inc .r
   161  1833 d002                bne +
   162  1835 e64a                inc .r+2
   163                          +

; ******** back
   187                           +CMP32 .p, gsa

; ******** macro from edit816.a
   151                          .a,.b
   152  1837 a54a                lda .a+2
   153  1839 c5a2                cmp .b+2
   154  183b d004                bne +
   155  183d a548                lda .a
   156  183f c5a0                cmp .b
   157                          +

; ******** back
   188  1841 d008                bne +
   189                           +LD32 gea, .p

; ******** macro from edit816.a
   127                          .s,.r
   128  1843 a5a4                lda .s
   129  1845 8548                sta .r
   130  1847 a5a6                lda .s+2
   131  1849 854a                sta .r+2

; ******** back
   190                          +

; ******** Source: edit816.a
  2062                          	+INC32 t1

; ******** macro from edit816.a
   159                          .r
   160  184b e654                inc .r
   161  184d d002                bne +
   162  184f e656                inc .r+2
   163                          +

; ******** Source: edit816.a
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
  2084                          	+A8

; ******** macro from edit816.a
   116  1876 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2085  1878 a528               	lda col
  2086  187a 38                 	sec
  2087  187b e514               	sbc lcol
  2088  187d 8f14fc1b           	sta IO_CON_CURSORH
  2089  1881 a524               	lda row
  2090  1883 8f15fc1b           	sta IO_CON_CURSORV
  2091                          	+A16

; ******** macro from edit816.a
   120  1887 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  2092  1889 60                 	rts
  2093                          
  2094                          ; the status bar: a message, the ^O or ^Q menu, or where the cursor is
  2095                          	!zone status
  2096                          status:
  2097  188a a20000             	ldx #0				; X: where it is in E_SBUF
  2098                          	+ZERO32 msg

; ******** macro from edit816.a
   171                          .r
   172  188d a530                lda .r
   173  188f 0532                ora .r+2

; ******** Source: edit816.a
  2099  1891 f00e               	beq .pf
  2100                          	+LD32 msg, ptr2

; ******** macro from edit816.a
   127                          .s,.r
   128  1893 a530                lda .s
   129  1895 854c                sta .r
   130  1897 a532                lda .s+2
   131  1899 854e                sta .r+2

; ******** Source: edit816.a
  2101  189b 20fe1a             	jsr sstr
  2102  189e 4c8319             	jmp .pad
  2103                          .pf:
  2104  18a1 a578               	lda pfx
  2105  18a3 f021               	beq .n
  2106                          	+TXT omenu, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  18a5 a9ee19              lda #.s
   207  18a8 854c                sta .p
   208  18aa a91e00              lda #EDB
   209  18ad 854e                sta .p+2

; ******** Source: edit816.a
  2107  18af a578               	lda pfx
  2108  18b1 c94f00             	cmp #'O'
  2109  18b4 f00a               	beq .m
  2110                          	+TXT qmenu, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  18b6 a93d1a              lda #.s
   207  18b9 854c                sta .p
   208  18bb a91e00              lda #EDB
   209  18be 854e                sta .p+2

; ******** Source: edit816.a
  2111                          .m:
  2112  18c0 20fe1a             	jsr sstr
  2113  18c3 4c8319             	jmp .pad
  2114                          .n:
  2115                          	+TXT st_ln, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  18c6 a9b519              lda #.s
   207  18c9 854c                sta .p
   208  18cb a91e00              lda #EDB
   209  18ce 854e                sta .p+2

; ******** Source: edit816.a
  2116  18d0 20fe1a             	jsr sstr
  2117                          	+ADD32 topln, row, t0

; ******** macro from edit816.a
   133                          .a,.b,.r
   134  18d3 18                  clc
   135  18d4 a510                lda .a
   136  18d6 6524                adc .b
   137  18d8 8550                sta .r
   138  18da a512                lda .a+2
   139  18dc 6526                adc .b+2
   140  18de 8552                sta .r+2

; ******** Source: edit816.a
  2118                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  18e0 e650                inc .r
   161  18e2 d002                bne +
   162  18e4 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
  2119  18e6 202a1b             	jsr sdec
  2120                          	+TXT st_co, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  18e9 a9bb19              lda #.s
   207  18ec 854c                sta .p
   208  18ee a91e00              lda #EDB
   209  18f1 854e                sta .p+2

; ******** Source: edit816.a
  2121  18f3 20fe1a             	jsr sstr
  2122                          	+LD32 col, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  18f6 a528                lda .s
   129  18f8 8550                sta .r
   130  18fa a52a                lda .s+2
   131  18fc 8552                sta .r+2

; ******** Source: edit816.a
  2123                          	+INC32 t0

; ******** macro from edit816.a
   159                          .r
   160  18fe e650                inc .r
   161  1900 d002                bne +
   162  1902 e652                inc .r+2
   163                          +

; ******** Source: edit816.a
  2124  1904 202a1b             	jsr sdec
  2125                          	+TXT st_le, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  1907 a9c219              lda #.s
   207  190a 854c                sta .p
   208  190c a91e00              lda #EDB
   209  190f 854e                sta .p+2

; ******** Source: edit816.a
  2126  1911 20fe1a             	jsr sstr
  2127                          	+LD32 len, t0

; ******** macro from edit816.a
   127                          .s,.r
   128  1914 a504                lda .s
   129  1916 8550                sta .r
   130  1918 a506                lda .s+2
   131  191a 8552                sta .r+2

; ******** Source: edit816.a
  2128  191c 202a1b             	jsr sdec
  2129                          	+TXT st_fr, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  191f a9c919              lda #.s
   207  1922 854c                sta .p
   208  1924 a91e00              lda #EDB
   209  1927 854e                sta .p+2

; ******** Source: edit816.a
  2130  1929 20fe1a             	jsr sstr
  2131                          	+SUB32 size, len, t0

; ******** macro from edit816.a
   142                          .a,.b,.r
   143  192c 38                  sec
   144  192d a500                lda .a
   145  192f e504                sbc .b
   146  1931 8550                sta .r
   147  1933 a502                lda .a+2
   148  1935 e506                sbc .b+2
   149  1937 8552                sta .r+2

; ******** Source: edit816.a
  2132                          	+DEC32 t0

; ******** macro from edit816.a
   165                          .r
   166  1939 a550                lda .r
   167  193b d002                bne +
   168  193d c652                dec .r+2
   169  193f c650               + dec .r

; ******** Source: edit816.a
  2133  1941 202a1b             	jsr sdec
  2134                          	+TXT st_in, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  1944 a9d119              lda #.s
   207  1947 854c                sta .p
   208  1949 a91e00              lda #EDB
   209  194c 854e                sta .p+2

; ******** Source: edit816.a
  2135  194e a574               	lda ins
  2136  1950 d00a               	bne .i
  2137                          	+TXT st_ov, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  1952 a9d719              lda #.s
   207  1955 854c                sta .p
   208  1957 a91e00              lda #EDB
   209  195a 854e                sta .p+2

; ******** Source: edit816.a
  2138                          .i:
  2139  195c 20fe1a             	jsr sstr
  2140  195f a572               	lda showcr
  2141  1961 f00d               	beq .nc
  2142                          	+TXT st_cr, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  1963 a9dd19              lda #.s
   207  1966 854c                sta .p
   208  1968 a91e00              lda #EDB
   209  196b 854e                sta .p+2

; ******** Source: edit816.a
  2143  196d 20fe1a             	jsr sstr
  2144                          .nc:
  2145  1970 a94500             	lda #69
  2146  1973 20151b             	jsr spad
  2147                          	+TXT st_mn, ptr2

; ******** macro from edit816.a
   205                          .s,.p
   206  1976 a9e219              lda #.s
   207  1979 854c                sta .p
   208  197b a91e00              lda #EDB
   209  197e 854e                sta .p+2

; ******** Source: edit816.a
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
  2222                          	+A8

; ******** macro from edit816.a
   116  1b08 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2223  1b0a 9fe0ca17           	sta E_SBUF,x
  2224                          	+A16

; ******** macro from edit816.a
   120  1b0e c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
  2236                          	+A8

; ******** macro from edit816.a
   116  1b1e e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2237  1b20 9fe0ca17           	sta E_SBUF,x
  2238                          	+A16

; ******** macro from edit816.a
   120  1b24 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
  2278                          	+A8

; ******** macro from edit816.a
   116  1b69 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2279  1b6b 9fe0ca17           	sta E_SBUF,x
  2280                          	+A16

; ******** macro from edit816.a
   120  1b6f c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
  2292                          	+A8

; ******** macro from edit816.a
   116  1b7e e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2293  1b80 9fe0ca17           	sta E_SBUF,x
  2294                          	+A16

; ******** macro from edit816.a
   120  1b84 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
  2320                          	+A8

; ******** macro from edit816.a
   116  1bcb e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2321  1bcd 9fe0ca17           	sta E_SBUF,x
  2322                          	+A16

; ******** macro from edit816.a
   120  1bd1 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  2323  1bd3 e8                 	inx
  2324  1bd4 c8                 	iny
  2325  1bd5 c664               	dec t5
  2326  1bd7 80ec               	bra .cl
  2327                          .ce:
  2328  1bd9 868c               	stx vx				; the cursor
  2329  1bdb a95000             	lda #COLS
  2330  1bde 20151b             	jsr spad
  2331  1be1 208919             	jsr srow
  2332                          	+A8

; ******** macro from edit816.a
   116  1be4 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2333  1be6 a58c               	lda vx
  2334  1be8 8f14fc1b           	sta IO_CON_CURSORH
  2335  1bec a921               	lda #ROWS
  2336  1bee 8f15fc1b           	sta IO_CON_CURSORV
  2337                          	+A16

; ******** macro from edit816.a
   120  1bf2 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
  2355                          	+A8

; ******** macro from edit816.a
   116  1c1c e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2356  1c1e a58a               	lda key
  2357  1c20 9794               	sta [pin],y
  2358  1c22 98                 	tya
  2359  1c23 8794               	sta [pin]
  2360                          	+A16

; ******** macro from edit816.a
   120  1c25 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
  2361  1c27 4cac1b             	jmp .draw
  2362                          .bs:
  2363  1c2a a794               	lda [pin]
  2364  1c2c 29ff00             	and #$00ff
  2365  1c2f d003               	bne +
  2366  1c31 4cac1b             	jmp .draw
  2367  1c34 3a                 +	dec
  2368                          	+A8

; ******** macro from edit816.a
   116  1c35 e220                sep #$20
   117                           !as

; ******** Source: edit816.a
  2369  1c37 8794               	sta [pin]
  2370                          	+A16

; ******** macro from edit816.a
   120  1c39 c220                rep #$20
   121                           !al

; ******** Source: edit816.a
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
  2383                          

; ******** done
