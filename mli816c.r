
; ******** Source: mli816c.a
     1                          ; IML MLI for the 65816 (see docs/mli.md), part 2: the MLI itself, in bank $1D above the
     2                          ; BASIC code (CORE, from the Makefile). A port of prodos.c, routine for routine: the same
     3                          ; routine names (fullpath, lookup, alloc, release, mapblock, loaddata, flushfcb ...), the
     4                          ; same logic, the same errors and the same blocks on the disk.
     5                          ;
     6                          ; Conventions inside the MLI: native mode, D = MLIDP ($1100), DB = $00 (so the work blocks,
     7                          ; the FCBs and the prefix are plain absolute addresses), A, X and Y 16 bits wide at every
     8                          ; JSR/RTS boundary. Constant tables in this bank are read with long addressing (CBL+label).
     9                          ;
    10                          ; Errors: the C routines return an error that every caller passes straight back; here a
    11                          ; routine that fails JMPs to throw with the error in A, which unwinds the stack to the
    12                          ; innermost catch: the call dispatcher (mli_done), or trycall where the C code carries on
    13                          ; after an error (CLOSE of every file) or has something left to do (READ/WRITE store the
    14                          ; transfer count). Routines that C lets return an error to be looked at (lookup, blkread)
    15                          ; return it in A, with Z set if it's 0.
    16                          ;
    17                          ; RAM (docs/mli.md): $1100-$11FF this direct page, $1300-$1BFF the buffers below. Nothing
    18                          ; else is touched but the caller's stack, its parameter table, buffers and I/O buffers.
    19                          
    20                          	!to "mli816c.bin", plain
    21                          	!cpu 65816
    22                          
    23                          CBL		= $1d0000		; this bank: CBL+label is a label's long address
    24                          MLIDP		= $1100			; the direct page
    25                          DPB		= MLIDP			; DPB+var: a direct page variable as an absolute address
    26                          
    27                          ; the work blocks and tables (bank 0)
    28                          BLK		= $1300			; g_blk: directory and general work block
    29                          BLK2		= $1500			; g_blk2: the bitmap, a master index
    30                          VBLK		= $1700			; g_vblk: the volume directory key block (volinfo)
    31                          FCBT		= $1900			; 8 FCBs of 32 bytes
    32                          PREFIX		= $1a00			; g_prefix: counted, "/VOL/DIR/" or empty (66 bytes)
    33                          PATH		= $1a44			; g_path: the full path being worked on (66)
    34                          OLD		= $1a88			; RENAME: the old full path (66)
    35                          ENT		= $1acc			; the entry lookup found (39 bytes, to $1af2)
    36                          
    37                          ; the block device and the clock (memio_driver.h)
    38                          IOB_READ	= $1bfc90
    39                          IOB_WRITE	= $1bfc91
    40                          IOB_DEVICE	= $1bfc92
    41                          IOB_BLOCK	= $1bfc93
    42                          IOB_ADDRESS	= $1bfc95
    43                          IOB_ERROR	= $1bfc99
    44                          IOC_HOUR	= $1bfcaa		; (and the minute after it)
    45                          IOC_MONTH	= $1bfcad		; 0-11
    46                          IOC_DOM		= $1bfcae
    47                          IOC_YEAR	= $1bfcaf		; 2 bytes
    48                          IOC_UPDATE	= $1bfcb2
    49                          
    50                          MAGIC		= $d5a7			; at mlimagic once the MLI has set itself up (the
    51                          					; monitor clears it at power on and reset)
    52                          
    53                          ; ---------------------------------------------------------------- direct page ($1100)
    54                          
    55                          savesp		= $00			; S for throw: the innermost catch frame
    56                          curfcb		= $02			; the FCB in f: its offset in FCBT ($FFFF = none)
    57                          errw		= $04			; the error being returned (a word)
    58                          callno		= $06
    59                          ret		= $08			; (3+1) the caller's return address -> the inline bytes
    60                          parm		= $0c			; (3+1) the parameter table
    61                          pp		= $10			; (3+1) a pathname
    62                          ubuf		= $14			; (3+1) a caller's buffer
    63                          io_dev		= $18			; the block I/O: device,
    64                          io_blk		= $1a			; block,
    65                          io_buf		= $1c			; (3+1) and buffer
    66                          tryvec		= $20			; trycall: the routine
    67                          ep		= $22			; an entry (bank 0): (ep),y
    68                          pos		= $24			; nextname: where it is in PATH
    69                          vb_bm		= $26			; volinfo: the bitmap's first block
    70                          vb_total	= $28			; and the volume's size
    71                          ; lookup's result (look_t)
    72                          r_dev		= $2a
    73                          r_isvol		= $2c
    74                          r_dirkey	= $2e
    75                          r_block		= $30
    76                          r_entno		= $32
    77                          ; low level scratch (block, bitmap and entry helpers)
    78                          t0		= $34
    79                          t1		= $36
    80                          t2		= $38
    81                          t3		= $3a
    82                          t4		= $3c
    83                          t5		= $3e
    84                          ; f: a copy of the FCB being worked on (fcb_t)
    85                          f		= $40
    86                          F_USED		= 0
    87                          F_DEV		= 1
    88                          F_STOR		= 2
    89                          F_ACC		= 3
    90                          F_NLM		= 4
    91                          F_NLC		= 5
    92                          F_DIRTY		= 6
    93                          F_ENTNO		= 7
    94                          F_KEY		= 8
    95                          F_BUSED		= 10
    96                          F_DIRBLK	= 12
    97                          F_EOF		= 14			; 4 bytes (24 bits used)
    98                          F_MARK		= 18			; 4 bytes
    99                          F_IOBUF		= 22			; 4 bytes
   100                          F_DATAFB	= 26			; the file block in the data buffer ($FFFF = none)
   101                          F_DATABLK	= 28
   102                          F_IDXBLK	= 30
   103                          f_used		= f+F_USED
   104                          f_dev		= f+F_DEV
   105                          f_stor		= f+F_STOR
   106                          f_acc		= f+F_ACC
   107                          f_nlm		= f+F_NLM
   108                          f_nlc		= f+F_NLC
   109                          f_dirty		= f+F_DIRTY
   110                          f_entno		= f+F_ENTNO
   111                          f_key		= f+F_KEY
   112                          f_bused		= f+F_BUSED
   113                          f_dirblk	= f+F_DIRBLK
   114                          f_eof		= f+F_EOF
   115                          f_mark		= f+F_MARK
   116                          f_iobuf		= f+F_IOBUF
   117                          f_datafb	= f+F_DATAFB
   118                          f_datablk	= f+F_DATABLK
   119                          f_idxblk	= f+F_IDXBLK
   120                          name		= $60			; (16) a counted name
   121                          rname		= $70			; (16) lookup: the last name in the path
   122                          newname		= $80			; (16) RENAME
   123                          info		= $90			; (16) GET_FILE_INFO's results, as in the table at +4
   124                          when		= $a0			; (4) a date and time
   125                          ; mid level scratch (lookup, freeslot, freefile, mapblock, loaddata, flushfcb)
   126                          w0		= $a4
   127                          w1		= $a6
   128                          w2		= $a8
   129                          w3		= $aa
   130                          w4		= $ac
   131                          w5		= $ae
   132                          w6		= $b0
   133                          fb		= $b2			; mapblock/loaddata: the file block,
   134                          alloc_f		= $b4			; allocate it?
   135                          mb		= $b6			; mapblock's result
   136                          ; the calls' own
   137                          v0		= $b8
   138                          v1		= $ba
   139                          v2		= $bc
   140                          v3		= $be
   141                          v4		= $c0
   142                          v5		= $c2
   143                          v6		= $c4
   144                          v7		= $c6
   145                          v8		= $c8
   146                          trans		= $ca
   147                          count		= $cc
   148                          ch		= $ce
   149                          dv0		= $d0			; div512
   150                          dv1		= $d2
   151                          s0		= $d4			; stamp
   152                          s1		= $d6
   153                          mlimagic	= $fe
   154                          
   155                          ; ---------------------------------------------------------------- width macros
   156                          
   157                          !macro A8 {
   158                          	sep #$20
   159                          	!as
   160                          }
   161                          !macro A16 {
   162                          	rep #$20
   163                          	!al
   164                          }
   165                          !macro AXY8 {
   166                          	sep #$30
   167                          	!as
   168                          	!rs
   169                          }
   170                          !macro AXY16 {
   171                          	rep #$30
   172                          	!al
   173                          	!rl
   174                          }
   175                          !macro THROWNZ {			; A nonzero (Z clear): throw it
   176                          	beq .ok
   177                          	jmp throw
   178                          .ok
   179                          }
   180                          
   181                          	* = CORE & $ffff
   182                          
   183                          ; ---------------------------------------------------------------- the entry
   184                          
   185                          	!zone core_mli
   186                          core_mli			; +0: the MLI. Entered by JML (from the header in bank $1C) with the
   187                          				; caller's JSL return address on the stack, in any mode
   188  9d00 08                 	php			; the caller's P
   189  9d01 18                 	clc
   190  9d02 fb                 	xce			; native; C = the caller's E
   191  9d03 08                 	php			; (P with C = E, and the caller's widths)
   192  9d04 c230               	+AXY16
   193  9d06 da                 	phx
   194  9d07 5a                 	phy
   195  9d08 0b                 	phd
   196  9d09 8b                 	phb
   197                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   198  9d0a a90011             	lda #MLIDP
   199  9d0d 5b                 	tcd
   200  9d0e f40000             	pea $0000
   201  9d11 ab                 	plb
   202  9d12 ab                 	plb
   203  9d13 a5fe               	lda mlimagic
   204  9d15 c9a7d5             	cmp #MAGIC
   205  9d18 f003               	beq +
   206  9d1a 20ad9d             	jsr mliinit
   207  9d1d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   208  9d1f 8508               	sta ret
   209  9d21 a30c               	lda 12,s
   210  9d23 29ff00             	and #$00ff
   211  9d26 850a               	sta ret+2
   212  9d28 a30a               	lda 10,s
   213  9d2a 18                 	clc
   214  9d2b 690400             	adc #4			; return past them
   215  9d2e 830a               	sta 10,s
   216  9d30 a00100             	ldy #1
   217  9d33 b708               	lda [ret],y
   218  9d35 29ff00             	and #$00ff
   219  9d38 8506               	sta callno
   220  9d3a c8                 	iny
   221  9d3b b708               	lda [ret],y
   222  9d3d 850c               	sta parm
   223  9d3f a00400             	ldy #4
   224  9d42 b708               	lda [ret],y
   225  9d44 29ff00             	and #$00ff
   226  9d47 850e               	sta parm+2
   227  9d49 a9ffff             	lda #$ffff
   228  9d4c 8502               	sta curfcb
   229  9d4e a506               	lda callno
   230  9d50 38                 	sec
   231  9d51 e9c000             	sbc #$c0
   232  9d54 9021               	bcc .badcall
   233  9d56 c91400             	cmp #$14
   234  9d59 b01c               	bcs .badcall
   235  9d5b aa                 	tax
   236  9d5c e220               	+A8
   237  9d5e a70c               	lda [parm]		; the parameter count
   238  9d60 df549e1d           	cmp+3 CBL+pcounts,x
   239  9d64 c220               	+A16
   240  9d66 d014               	bne .badcount
   241  9d68 8a                 	txa
   242  9d69 0a                 	asl
   243  9d6a aa                 	tax
   244  9d6b f47e9d             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   245  9d6e 3b                 	tsc
   246  9d6f 8500               	sta savesp
   247  9d71 fc2c9e             	jsr (calltab,x)		; A = the error
   248  9d74 7a                 	ply			; (the catch frame)
   249  9d75 8008               	bra mli_done
   250                          .badcall
   251  9d77 a90100             	lda #$01
   252  9d7a 8003               	bra mli_done
   253                          .badcount
   254  9d7c a90400             	lda #$04
   255                          
   256                          	!zone mli_done
   257                          mli_done			; A = the error
   258  9d7f c230               	+AXY16
   259  9d81 29ff00             	and #$00ff
   260  9d84 8504               	sta errw
   261  9d86 a602               	ldx curfcb		; an FCB that was being worked on goes back
   262  9d88 3003               	bmi +
   263  9d8a 20cdaa             	jsr putfcb
   264  9d8d e220               +	+A8			; the caller's P: carry set and Z clear on an error, else
   265  9d8f a309               	lda 9,s			; carry clear and Z set; N clear
   266  9d91 297c               	and #$7c
   267  9d93 a604               	ldx errw
   268  9d95 d004               	bne +
   269  9d97 0902               	ora #$02
   270  9d99 8002               	bra ++
   271  9d9b 0901               +	ora #$01
   272  9d9d 8309               ++	sta 9,s
   273  9d9f c220               	+A16
   274  9da1 ab                 	plb
   275  9da2 2b                 	pld
   276  9da3 7a                 	ply
   277  9da4 fa                 	plx
   278  9da5 28                 	plp			; the caller's widths,
   279  9da6 fb                 	xce			; and mode
   280  9da7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   281  9dab 28                 	plp
   282  9dac 6b                 	rtl
   283                          
   284                          	!zone mliinit
   285                          mliinit				; the first call since power on or reset: nothing open, no prefix
   286  9dad a2fe00             	ldx #254
   287  9db0 9e0019             -	stz FCBT,x
   288  9db3 ca                 	dex
   289  9db4 ca                 	dex
   290  9db5 10f9               	bpl -
   291  9db7 a9a7d5             	lda #MAGIC
   292  9dba 85fe               	sta mlimagic
   293                          	; (falls into bootprefix)
   294                          
   295                          	!zone bootprefix
   296                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   297  9dbc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   298  9dbf 643c               	stz t4
   299  9dc1 a53c               .d	lda t4
   300  9dc3 8518               	sta io_dev
   301  9dc5 a90200             	lda #2
   302  9dc8 2010a0             	jsr rd_blk_nt
   303  9dcb d008               	bne .next
   304  9dcd a90013             	lda #BLK
   305  9dd0 201ca1             	jsr isvolhdr
   306  9dd3 b00a               	bcs .found
   307  9dd5 e63c               .next	inc t4
   308  9dd7 a53c               	lda t4
   309  9dd9 c91000             	cmp #16
   310  9ddc d0e3               	bne .d
   311  9dde 60                 	rts
   312  9ddf e230               .found	+AXY8			; (ep: the header)
   313  9de1 b222               	lda (ep)
   314  9de3 290f               	and #$0f
   315  9de5 aa                 	tax
   316  9de6 e8                 	inx
   317  9de7 e8                 	inx
   318  9de8 8e001a             	stx PREFIX
   319  9deb a92f               	lda #'/'
   320  9ded 8d011a             	sta PREFIX+1
   321  9df0 9d001a             	sta PREFIX,x
   322  9df3 a001               	ldy #1
   323  9df5 98                 -	tya
   324  9df6 1a                 	inc
   325  9df7 cd001a             	cmp PREFIX
   326  9dfa f008               	beq +
   327  9dfc b122               	lda (ep),y
   328  9dfe 99011a             	sta PREFIX+1,y
   329  9e01 c8                 	iny
   330  9e02 80f1               	bra -
   331  9e04 c230               +	+AXY16
   332  9e06 60                 	rts
   333                          
   334                          	!zone throw
   335                          throw				; A = the error: back to the innermost catch (with A = the error)
   336  9e07 c230               	+AXY16
   337  9e09 29ff00             	and #$00ff
   338  9e0c a600               	ldx savesp
   339  9e0e 9a                 	txs
   340  9e0f 60                 	rts
   341                          
   342                          	!zone trycall
   343                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   344  9e10 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   345  9e12 48                 	pha
   346  9e13 f4229e             	pea .caught-1
   347  9e16 3b                 	tsc
   348  9e17 8500               	sta savesp
   349  9e19 20299e             	jsr .go
   350  9e1c aa                 	tax
   351  9e1d 68                 	pla			; (the catch frame)
   352  9e1e 68                 	pla
   353  9e1f 8500               	sta savesp
   354  9e21 8a                 	txa
   355  9e22 60                 	rts
   356                          .caught
   357  9e23 aa                 	tax
   358  9e24 68                 	pla
   359  9e25 8500               	sta savesp
   360  9e27 8a                 	txa
   361  9e28 60                 	rts
   362                          .go
   363  9e29 6c2011             	jmp (DPB+tryvec)
   364                          
   365                          	!zone calltab
   366                          calltab
   367  9e2c a7a47ea6f0a6bfa8...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   368  9e3a 6daaf3aaecaba9ae...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   369  9e4a d0b0eab0ddb0b0b1...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   370                          	!zone pcounts
   371                          pcounts
   372  9e54 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   373                          
   374                          ; ---------------------------------------------------------------- little helpers
   375                          
   376                          	!zone getptr
   377                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   378  9e68 b70c               	lda [parm],y		; the 3 byte pointer there into it
   379  9e6a 9500               	sta 0,x
   380  9e6c c8                 	iny
   381  9e6d c8                 	iny
   382  9e6e b70c               	lda [parm],y
   383  9e70 29ff00             	and #$00ff
   384  9e73 9502               	sta 2,x
   385  9e75 60                 	rts
   386                          
   387                          	!zone entoff
   388  9e76 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   389                          	!zone bitmask
   390  9e90 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   391                          
   392                          	!zone setep
   393                          setep				; ep = entry X (1-13) of the block at A (entry())
   394  9e98 853e               	sta t5
   395  9e9a 8a                 	txa
   396  9e9b 0a                 	asl
   397  9e9c aa                 	tax
   398  9e9d bf749e1d           	lda CBL+entoff-2,x
   399  9ea1 18                 	clc
   400  9ea2 653e               	adc t5
   401  9ea4 8522               	sta ep
   402  9ea6 60                 	rts
   403                          
   404                          	!zone copyent
   405                          copyent				; ENT = the entry at ep
   406  9ea7 e220               	+A8
   407  9ea9 a00000             	ldy #0
   408  9eac b122               -	lda (ep),y
   409  9eae 99cc1a             	sta ENT,y
   410  9eb1 c8                 	iny
   411  9eb2 c02700             	cpy #39
   412  9eb5 d0f5               	bne -
   413  9eb7 c220               	+A16
   414  9eb9 60                 	rts
   415                          
   416                          	!zone zent
   417                          zent				; zero the entry at ep
   418  9eba e220               	+A8
   419  9ebc a900               	lda #0
   420  9ebe a02600             	ldy #38
   421  9ec1 9122               -	sta (ep),y
   422  9ec3 88                 	dey
   423  9ec4 10fb               	bpl -
   424  9ec6 c220               	+A16
   425  9ec8 60                 	rts
   426                          
   427                          	!zone clrname
   428                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   429  9ec9 e220               	+A8
   430  9ecb a900               	lda #0
   431  9ecd a00f00             	ldy #15
   432  9ed0 9122               -	sta (ep),y
   433  9ed2 88                 	dey
   434  9ed3 d0fb               	bne -
   435  9ed5 c220               	+A16
   436  9ed7 60                 	rts
   437                          
   438                          	!zone putname
   439                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   440  9ed8 e220               	+A8
   441  9eda b500               	lda 0,x
   442  9edc f00f               	beq +
   443  9ede 8534               	sta t0
   444  9ee0 a00100             	ldy #1
   445  9ee3 b501               -	lda 1,x
   446  9ee5 9122               	sta (ep),y
   447  9ee7 e8                 	inx
   448  9ee8 c8                 	iny
   449  9ee9 c634               	dec t0
   450  9eeb d0f6               	bne -
   451  9eed c220               +	+A16
   452  9eef 60                 	rts
   453                          
   454                          	!zone putwhen
   455                          putwhen				; when (date, time) into the entry at ep, +Y
   456  9ef0 a5a0               	lda when
   457  9ef2 9122               	sta (ep),y
   458  9ef4 c8                 	iny
   459  9ef5 c8                 	iny
   460  9ef6 a5a2               	lda when+2
   461  9ef8 9122               	sta (ep),y
   462  9efa 60                 	rts
   463                          
   464                          	!zone zblk
   465                          zblk				; zero BLK / BLK2
   466  9efb a2fe01             	ldx #510
   467  9efe 9e0013             -	stz BLK,x
   468  9f01 ca                 	dex
   469  9f02 ca                 	dex
   470  9f03 10f9               	bpl -
   471  9f05 60                 	rts
   472                          	!zone zblk2
   473                          zblk2
   474  9f06 a2fe01             	ldx #510
   475  9f09 9e0015             -	stz BLK2,x
   476  9f0c ca                 	dex
   477  9f0d ca                 	dex
   478  9f0e 10f9               	bpl -
   479  9f10 60                 	rts
   480                          
   481                          	!zone dirtyor
   482                          dirtyor				; f_dirty |= A
   483  9f11 e220               	+A8
   484  9f13 0546               	ora f_dirty
   485  9f15 8546               	sta f_dirty
   486  9f17 c220               	+A16
   487  9f19 60                 	rts
   488                          	!zone dirtyand
   489                          dirtyand			; f_dirty &= A
   490  9f1a e220               	+A8
   491  9f1c 2546               	and f_dirty
   492  9f1e 8546               	sta f_dirty
   493  9f20 c220               	+A16
   494  9f22 60                 	rts
   495                          
   496                          	!zone div512
   497                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   498  9f23 a5d2               	lda dv1
   499  9f25 0a                 	asl
   500  9f26 0a                 	asl
   501  9f27 0a                 	asl
   502  9f28 0a                 	asl
   503  9f29 0a                 	asl
   504  9f2a 0a                 	asl
   505  9f2b 0a                 	asl
   506  9f2c 85d2               	sta dv1
   507  9f2e a5d0               	lda dv0
   508  9f30 eb                 	xba
   509  9f31 29ff00             	and #$00ff
   510  9f34 4a                 	lsr
   511  9f35 05d2               	ora dv1
   512  9f37 60                 	rts
   513                          
   514                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   515                          ; day, hour << 8 | minute)
   516                          	!zone stamp
   517                          stamp
   518  9f38 e220               	+A8
   519  9f3a 8fb2fc1b           	sta IOC_UPDATE
   520  9f3e c220               	+A16
   521  9f40 afaffc1b           	lda IOC_YEAR
   522  9f44 c96400             -	cmp #100
   523  9f47 9005               	bcc +
   524  9f49 e96400             	sbc #100
   525  9f4c 80f6               	bra -
   526  9f4e eb                 +	xba
   527  9f4f 2900ff             	and #$ff00
   528  9f52 0a                 	asl
   529  9f53 85d4               	sta s0
   530  9f55 afadfc1b           	lda IOC_MONTH
   531  9f59 29ff00             	and #$00ff
   532  9f5c 1a                 	inc
   533  9f5d 0a                 	asl
   534  9f5e 0a                 	asl
   535  9f5f 0a                 	asl
   536  9f60 0a                 	asl
   537  9f61 0a                 	asl
   538  9f62 05d4               	ora s0
   539  9f64 85d4               	sta s0
   540  9f66 afaefc1b           	lda IOC_DOM
   541  9f6a 29ff00             	and #$00ff
   542  9f6d 05d4               	ora s0
   543  9f6f 85a0               	sta when
   544  9f71 afaafc1b           	lda IOC_HOUR		; hour, then minute
   545  9f75 eb                 	xba
   546  9f76 85a2               	sta when+2
   547  9f78 60                 	rts
   548                          
   549                          ; ---------------------------------------------------------------- block I/O
   550                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   551                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27
   552                          
   553                          	!as
   554                          	!zone blkset
   555                          blkset				; (8 bit A)
   556  9f79 a518               	lda io_dev
   557  9f7b 8f92fc1b           	sta IOB_DEVICE
   558  9f7f a51a               	lda io_blk
   559  9f81 8f93fc1b           	sta IOB_BLOCK
   560  9f85 a51b               	lda io_blk+1
   561  9f87 8f94fc1b           	sta IOB_BLOCK+1
   562  9f8b a51c               	lda io_buf
   563  9f8d 8f95fc1b           	sta IOB_ADDRESS
   564  9f91 a51d               	lda io_buf+1
   565  9f93 8f96fc1b           	sta IOB_ADDRESS+1
   566  9f97 a51e               	lda io_buf+2
   567  9f99 8f97fc1b           	sta IOB_ADDRESS+2
   568  9f9d a900               	lda #0
   569  9f9f 8f98fc1b           	sta IOB_ADDRESS+3
   570  9fa3 60                 	rts
   571                          	!zone blkread
   572                          blkread
   573  9fa4 e220               	+A8
   574  9fa6 20799f             	jsr blkset
   575  9fa9 8f90fc1b           	sta IOB_READ
   576  9fad 8009               	bra blkerr
   577                          	!zone blkwrite
   578                          blkwrite
   579  9faf e220               	+A8
   580  9fb1 20799f             	jsr blkset
   581  9fb4 8f91fc1b           	sta IOB_WRITE
   582                          	!zone blkerr
   583                          blkerr
   584  9fb8 af99fc1b           	lda IOB_ERROR
   585  9fbc f00e               	beq ++
   586  9fbe c9e9               	cmp #$e9
   587  9fc0 d004               	bne +
   588  9fc2 a928               	lda #$28
   589  9fc4 8006               	bra ++
   590  9fc6 c9ea               +	cmp #$ea
   591  9fc8 d002               	bne ++
   592  9fca a927               	lda #$27
   593  9fcc c220               ++	+A16
   594  9fce 29ff00             	and #$00ff
   595  9fd1 60                 	rts
   596                          
   597                          	!zone rdb
   598  9fd2 20a49f             rdb	jsr blkread
   599  9fd5 f0034c079e         	+THROWNZ
   600  9fda 60                 	rts
   601                          	!zone wrb
   602  9fdb 20af9f             wrb	jsr blkwrite
   603  9fde f0034c079e         	+THROWNZ
   604  9fe3 60                 	rts
   605                          
   606                          	!zone bufblk
   607                          bufblk				; io_blk = A, io_buf = BLK
   608  9fe4 a20013             	ldx #BLK
   609                          	!zone bufx
   610  9fe7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   611  9fe9 861c               	stx io_buf
   612  9feb 641e               	stz io_buf+2
   613  9fed 60                 	rts
   614                          
   615                          	!zone rd_blk
   616  9fee 20e49f             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   617  9ff1 80df               	bra rdb
   618                          	!zone wr_blk
   619  9ff3 20e49f             wr_blk	jsr bufblk
   620  9ff6 80e3               	bra wrb
   621                          	!zone rd_blk2
   622  9ff8 a20015             rd_blk2	ldx #BLK2
   623  9ffb 20e79f             	jsr bufx
   624  9ffe 80d2               	bra rdb
   625                          	!zone wr_blk2
   626  a000 a20015             wr_blk2	ldx #BLK2
   627  a003 20e79f             	jsr bufx
   628  a006 80d3               	bra wrb
   629                          	!zone rd_vblk
   630  a008 a20017             rd_vblk	ldx #VBLK
   631  a00b 20e79f             	jsr bufx
   632  a00e 80c2               	bra rdb
   633                          	!zone rd_blk_nt
   634                          rd_blk_nt			; (A = the error, not thrown)
   635  a010 20e49f             	jsr bufblk
   636  a013 4ca49f             	jmp blkread
   637                          
   638                          ; ---------------------------------------------------------------- paths
   639                          
   640                          	!zone goodname
   641                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   642                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   643                          	!rs
   644  a016 a560               	lda name
   645  a018 f029               	beq .no
   646  a01a c910               	cmp #16
   647  a01c b025               	bcs .no
   648  a01e a201               	ldx #1
   649  a020 b560               .l	lda name,x
   650  a022 c941               	cmp #'A'
   651  a024 9004               	bcc .nl
   652  a026 c95b               	cmp #'Z'+1
   653  a028 9010               	bcc .next
   654  a02a e001               .nl	cpx #1
   655  a02c f015               	beq .no
   656  a02e c92e               	cmp #'.'
   657  a030 f008               	beq .next
   658  a032 c930               	cmp #'0'
   659  a034 900d               	bcc .no
   660  a036 c93a               	cmp #'9'+1
   661  a038 b009               	bcs .no
   662  a03a e460               .next	cpx name
   663  a03c f003               	beq .yes
   664  a03e e8                 	inx
   665  a03f 80df               	bra .l
   666  a041 38                 .yes	sec
   667  a042 60                 	rts
   668  a043 18                 .no	clc
   669  a044 60                 	rts
   670                          	!al
   671                          	!rl
   672                          
   673                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   674                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   675                          	!zone fullpath
   676                          fullpath
   677  a045 e230               	+AXY8
   678  a047 a710               	lda [pp]
   679  a049 f004               	beq .bad1
   680  a04b c941               	cmp #65
   681  a04d 9003               	bcc +
   682  a04f 4ce1a0             .bad1	jmp .bad
   683  a052 8534               +	sta t0			; n
   684  a054 a200               	ldx #0			; len
   685  a056 a001               	ldy #1
   686  a058 b710               	lda [pp],y
   687  a05a c92f               	cmp #'/'
   688  a05c f014               	beq .copy
   689  a05e ae001a             	ldx PREFIX
   690  a061 f07e               	beq .bad
   691  a063 a000               	ldy #0
   692  a065 b9011a             -	lda PREFIX+1,y
   693  a068 99451a             	sta PATH+1,y
   694  a06b c8                 	iny
   695  a06c ca                 	dex
   696  a06d d0f6               	bne -
   697  a06f ae001a             	ldx PREFIX
   698  a072 8a                 .copy	txa
   699  a073 18                 	clc
   700  a074 6534               	adc t0
   701  a076 c941               	cmp #65
   702  a078 b067               	bcs .bad
   703  a07a a001               	ldy #1
   704  a07c b710               -	lda [pp],y
   705  a07e 297f               	and #$7f
   706  a080 c961               	cmp #'a'
   707  a082 9006               	bcc +
   708  a084 c97b               	cmp #'z'+1
   709  a086 b002               	bcs +
   710  a088 e91f               	sbc #$1f		; (carry clear: - $20)
   711  a08a e8                 +	inx
   712  a08b 9d441a             	sta PATH,x
   713  a08e 98                 	tya
   714  a08f c8                 	iny
   715  a090 c534               	cmp t0
   716  a092 d0e8               	bne -
   717  a094 e002               	cpx #2			; a final / is allowed
   718  a096 9008               	bcc +
   719  a098 bd441a             	lda PATH,x
   720  a09b c92f               	cmp #'/'
   721  a09d d001               	bne +
   722  a09f ca                 	dex
   723  a0a0 8e441a             +	stx PATH
   724                          	; check the names: /NAME/NAME...
   725  a0a3 a201               	ldx #1
   726  a0a5 8a                 .name	txa
   727  a0a6 cd441a             	cmp PATH
   728  a0a9 f002               	beq +
   729  a0ab b031               	bcs .ok
   730  a0ad bd441a             +	lda PATH,x
   731  a0b0 c92f               	cmp #'/'
   732  a0b2 d02d               	bne .bad
   733  a0b4 e8                 	inx
   734  a0b5 a000               	ldy #0
   735  a0b7 8a                 .ch	txa
   736  a0b8 cd441a             	cmp PATH
   737  a0bb f002               	beq +
   738  a0bd b012               	bcs .end
   739  a0bf bd441a             +	lda PATH,x
   740  a0c2 c92f               	cmp #'/'
   741  a0c4 f00b               	beq .end
   742  a0c6 c00f               	cpy #15
   743  a0c8 f017               	beq .bad
   744  a0ca c8                 	iny
   745  a0cb 996011             	sta DPB+name,y
   746  a0ce e8                 	inx
   747  a0cf 80e6               	bra .ch
   748  a0d1 8460               .end	sty name
   749  a0d3 8636               	stx t1
   750  a0d5 2016a0             	jsr goodname
   751  a0d8 9007               	bcc .bad
   752  a0da a636               	ldx t1
   753  a0dc 80c7               	bra .name
   754  a0de c230               .ok	+AXY16
   755  a0e0 60                 	rts
   756  a0e1 c230               .bad	+AXY16
   757  a0e3 a94000             	lda #$40
   758  a0e6 4c079e             	jmp throw
   759                          
   760                          	!zone nextname
   761                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   762                          	!as			; clear at the end. 8 bit A, X, Y
   763                          	!rs
   764  a0e9 a624               	ldx pos
   765  a0eb 8a                 	txa
   766  a0ec cd441a             	cmp PATH
   767  a0ef f002               	beq +
   768  a0f1 b01f               	bcs .none
   769  a0f3 e8                 +	inx
   770  a0f4 a000               	ldy #0
   771  a0f6 8a                 .l	txa
   772  a0f7 cd441a             	cmp PATH
   773  a0fa f002               	beq +
   774  a0fc b00e               	bcs .end
   775  a0fe bd441a             +	lda PATH,x
   776  a101 c92f               	cmp #'/'
   777  a103 f007               	beq .end
   778  a105 c8                 	iny
   779  a106 996011             	sta DPB+name,y
   780  a109 e8                 	inx
   781  a10a 80ea               	bra .l
   782  a10c 8460               .end	sty name
   783  a10e 8624               	stx pos
   784  a110 38                 	sec
   785  a111 60                 	rts
   786  a112 18                 .none	clc
   787  a113 60                 	rts
   788                          	!al
   789                          	!rl
   790                          
   791                          	!zone nextname16
   792                          nextname16			; nextname from 16 bit code (carry as it says)
   793  a114 e230               	+AXY8
   794  a116 20e9a0             	jsr nextname
   795  a119 c230               	+AXY16
   796  a11b 60                 	rts
   797                          
   798                          	!zone isvolhdr
   799                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   800  a11c 8522               	sta ep
   801  a11e b222               	lda (ep)		; no previous block
   802  a120 d02e               	bne .no
   803  a122 a522               	lda ep
   804  a124 18                 	clc
   805  a125 690400             	adc #4
   806  a128 8522               	sta ep
   807  a12a e220               	+A8
   808  a12c b222               	lda (ep)
   809  a12e 29f0               	and #$f0
   810  a130 c9f0               	cmp #$f0
   811  a132 d01a               	bne .no8
   812  a134 b222               	lda (ep)
   813  a136 290f               	and #$0f
   814  a138 f014               	beq .no8
   815  a13a a01f00             	ldy #$1f
   816  a13d b122               	lda (ep),y
   817  a13f c927               	cmp #$27
   818  a141 d00b               	bne .no8
   819  a143 c8                 	iny
   820  a144 b122               	lda (ep),y
   821  a146 c90d               	cmp #$0d
   822  a148 d004               	bne .no8
   823  a14a c220               	+A16
   824  a14c 38                 	sec
   825  a14d 60                 	rts
   826  a14e c220               .no8	+A16
   827  a150 18                 .no	clc
   828  a151 60                 	rts
   829                          
   830                          	!zone samename
   831                          samename			; Z set if the entry at ep has the counted name name
   832  a152 e230               	+AXY8
   833  a154 b222               	lda (ep)
   834  a156 290f               	and #$0f
   835  a158 c560               	cmp name
   836  a15a d010               	bne .out
   837  a15c aa                 	tax
   838  a15d f00d               	beq .out
   839  a15f a001               	ldy #1
   840  a161 b122               -	lda (ep),y
   841  a163 d96011             	cmp DPB+name,y
   842  a166 d004               	bne .out
   843  a168 c8                 	iny
   844  a169 ca                 	dex
   845  a16a d0f5               	bne -
   846  a16c c230               .out	+AXY16			; (Z kept)
   847  a16e 60                 	rts
   848                          
   849                          	!zone findvol
   850                          findvol				; the device with the volume called name: carry set, A = it
   851  a16f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   852  a171 a53c               -	lda t4
   853  a173 8518               	sta io_dev
   854  a175 a90200             	lda #2
   855  a178 2010a0             	jsr rd_blk_nt
   856  a17b d016               	bne .next
   857  a17d a90013             	lda #BLK
   858  a180 201ca1             	jsr isvolhdr
   859  a183 900e               	bcc .next
   860  a185 a90013             	lda #BLK
   861  a188 a20100             	ldx #1
   862  a18b 20989e             	jsr setep
   863  a18e 2052a1             	jsr samename
   864  a191 f00b               	beq .found
   865  a193 e63c               .next	inc t4
   866  a195 a53c               	lda t4
   867  a197 c91000             	cmp #16
   868  a19a d0d5               	bne -
   869  a19c 18                 	clc
   870  a19d 60                 	rts
   871  a19e a53c               .found	lda t4
   872  a1a0 38                 	sec
   873  a1a1 60                 	rts
   874                          
   875                          	!zone name2rname
   876                          name2rname
   877  a1a2 a20e00             	ldx #14
   878  a1a5 b560               -	lda name,x
   879  a1a7 9570               	sta rname,x
   880  a1a9 ca                 	dex
   881  a1aa ca                 	dex
   882  a1ab 10f8               	bpl -
   883  a1ad 60                 	rts
   884                          
   885                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   886                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   887                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   888                          ; E_VOLNF ($45). Block errors are thrown
   889                          	!zone lookup
   890                          lookup
   891  a1ae 642a               	stz r_dev
   892  a1b0 642c               	stz r_isvol
   893  a1b2 642e               	stz r_dirkey
   894  a1b4 6430               	stz r_block
   895  a1b6 6432               	stz r_entno
   896  a1b8 e230               	+AXY8
   897  a1ba a901               	lda #1
   898  a1bc 8524               	sta pos
   899  a1be 20e9a0             	jsr nextname
   900  a1c1 c230               	+AXY16
   901  a1c3 206fa1             	jsr findvol
   902  a1c6 b004               	bcs +
   903  a1c8 a94500             	lda #$45
   904  a1cb 60                 	rts
   905  a1cc 852a               +	sta r_dev
   906  a1ce a90200             	lda #2
   907  a1d1 852e               	sta r_dirkey
   908  a1d3 20a2a1             	jsr name2rname
   909  a1d6 2014a1             	jsr nextname16
   910  a1d9 b012               	bcs .loop
   911  a1db e62c               	inc r_isvol
   912  a1dd a90013             	lda #BLK
   913  a1e0 a20100             	ldx #1
   914  a1e3 20989e             	jsr setep
   915  a1e6 20a79e             	jsr copyent
   916  a1e9 a90000             	lda #0
   917  a1ec 60                 	rts
   918  a1ed 20a2a1             .loop	jsr name2rname
   919  a1f0 a52e               	lda r_dirkey		; search the directory r_dirkey for name
   920  a1f2 85a4               	sta w0			; b
   921  a1f4 a90200             	lda #2
   922  a1f7 85a6               	sta w1			; e
   923  a1f9 64a8               	stz w2			; found
   924  a1fb 6430               	stz r_block
   925  a1fd a5a4               .blk	lda w0
   926  a1ff f04b               	beq .after
   927  a201 20ee9f             	jsr rd_blk
   928  a204 a5a6               .ent	lda w1
   929  a206 c90e00             	cmp #14
   930  a209 b035               	bcs .nextblk
   931  a20b a90013             	lda #BLK
   932  a20e a6a6               	ldx w1
   933  a210 20989e             	jsr setep
   934  a213 b222               	lda (ep)
   935  a215 29f000             	and #$00f0
   936  a218 d00e               	bne .used
   937  a21a a530               	lda r_block		; a deleted entry: the first free slot
   938  a21c d01e               	bne .cont
   939  a21e a5a4               	lda w0
   940  a220 8530               	sta r_block
   941  a222 a5a6               	lda w1
   942  a224 8532               	sta r_entno
   943  a226 8014               	bra .cont
   944  a228 2052a1             .used	jsr samename
   945  a22b d00f               	bne .cont
   946  a22d a5a4               	lda w0
   947  a22f 8530               	sta r_block
   948  a231 a5a6               	lda w1
   949  a233 8532               	sta r_entno
   950  a235 20a79e             	jsr copyent
   951  a238 e6a8               	inc w2
   952  a23a 8010               	bra .after
   953  a23c e6a6               .cont	inc w1
   954  a23e 80c4               	bra .ent
   955                          .nextblk
   956  a240 ad0213             	lda BLK+2
   957  a243 85a4               	sta w0
   958  a245 a90100             	lda #1
   959  a248 85a6               	sta w1
   960  a24a 80b1               	bra .blk
   961  a24c 2014a1             .after	jsr nextname16
   962  a24f a90000             	lda #0
   963  a252 2a                 	rol
   964  a253 85aa               	sta w3			; more
   965  a255 a5a8               	lda w2
   966  a257 d00c               	bne .found
   967  a259 a5aa               	lda w3
   968  a25b f004               	beq +
   969  a25d a94400             	lda #$44
   970  a260 60                 	rts
   971  a261 a94600             +	lda #$46
   972  a264 60                 	rts
   973  a265 a5aa               .found	lda w3
   974  a267 d001               	bne +
   975  a269 60                 	rts			; (A = 0)
   976  a26a adcc1a             +	lda ENT			; a file in the middle of the path?
   977  a26d 29f000             	and #$00f0
   978  a270 c9d000             	cmp #$00d0
   979  a273 f004               	beq +
   980  a275 a94400             	lda #$44
   981  a278 60                 	rts
   982  a279 addd1a             +	lda ENT+$11
   983  a27c 852e               	sta r_dirkey
   984  a27e 4ceda1             	jmp .loop
   985                          
   986                          	!zone isopen
   987                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
   988  a281 a20000             	ldx #0
   989  a284 bd0019             .l	lda FCBT+F_USED,x
   990  a287 29ff00             	and #$00ff
   991  a28a f021               	beq .next
   992  a28c bd0119             	lda FCBT+F_DEV,x
   993  a28f 29ff00             	and #$00ff
   994  a292 c52a               	cmp r_dev
   995  a294 d017               	bne .next
   996  a296 bd0c19             	lda FCBT+F_DIRBLK,x
   997  a299 c530               	cmp r_block
   998  a29b d010               	bne .next
   999  a29d bd0719             	lda FCBT+F_ENTNO,x
  1000  a2a0 29ff00             	and #$00ff
  1001  a2a3 c532               	cmp r_entno
  1002  a2a5 d006               	bne .next
  1003  a2a7 a95000             	lda #$50
  1004  a2aa 4c079e             	jmp throw
  1005  a2ad 8a                 .next	txa
  1006  a2ae 18                 	clc
  1007  a2af 692000             	adc #32
  1008  a2b2 aa                 	tax
  1009  a2b3 e00001             	cpx #256
  1010  a2b6 d0cc               	bne .l
  1011  a2b8 60                 	rts
  1012                          
  1013                          ; ---------------------------------------------------------------- the bitmap
  1014                          
  1015                          	!zone volinfo
  1016                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1017  a2b9 a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1018  a2bc 2008a0             	jsr rd_vblk
  1019  a2bf a90017             	lda #VBLK
  1020  a2c2 201ca1             	jsr isvolhdr
  1021  a2c5 b006               	bcs +
  1022  a2c7 a95200             	lda #$52
  1023  a2ca 4c079e             	jmp throw
  1024  a2cd ad2717             +	lda VBLK+4+$23
  1025  a2d0 8526               	sta vb_bm
  1026  a2d2 ad2917             	lda VBLK+4+$25
  1027  a2d5 8528               	sta vb_total
  1028  a2d7 60                 	rts
  1029                          
  1030                          	!zone nbitmap
  1031                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1032  a2d8 a528               	lda vb_total
  1033  a2da 18                 	clc
  1034  a2db 69ff0f             	adc #$0fff
  1035  a2de 6a                 	ror
  1036  a2df 4a                 	lsr
  1037  a2e0 4a                 	lsr
  1038  a2e1 4a                 	lsr
  1039  a2e2 4a                 	lsr
  1040  a2e3 4a                 	lsr
  1041  a2e4 4a                 	lsr
  1042  a2e5 4a                 	lsr
  1043  a2e6 4a                 	lsr
  1044  a2e7 4a                 	lsr
  1045  a2e8 4a                 	lsr
  1046  a2e9 4a                 	lsr
  1047  a2ea 60                 	rts
  1048                          
  1049                          	!zone alloc
  1050                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1051  a2eb 20b9a2             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1052  a2ee 20d8a2             	jsr nbitmap
  1053  a2f1 853a               	sta t3
  1054  a2f3 643c               	stz t4			; k: the bitmap block
  1055  a2f5 a53c               .k	lda t4
  1056  a2f7 c53a               	cmp t3
  1057  a2f9 b068               	bcs .full
  1058  a2fb 18                 	clc
  1059  a2fc 6526               	adc vb_bm
  1060  a2fe 20f89f             	jsr rd_blk2
  1061  a301 a00000             	ldy #0
  1062  a304 b90015             .i	lda BLK2,y
  1063  a307 29ff00             	and #$00ff
  1064  a30a d00a               	bne .found
  1065  a30c c8                 	iny
  1066  a30d c00002             	cpy #512
  1067  a310 d0f2               	bne .i
  1068  a312 e63c               	inc t4
  1069  a314 80df               	bra .k
  1070  a316 a20000             .found	ldx #0			; the first free block in this byte
  1071  a319 e220               	+A8
  1072  a31b 0a                 -	asl
  1073  a31c b003               	bcs +
  1074  a31e e8                 	inx
  1075  a31f 80fa               	bra -
  1076  a321 c220               +	+A16
  1077  a323 8636               	stx t1
  1078  a325 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1079  a327 eb                 	xba
  1080  a328 2900ff             	and #$ff00
  1081  a32b 0a                 	asl
  1082  a32c 0a                 	asl
  1083  a32d 0a                 	asl
  1084  a32e 0a                 	asl
  1085  a32f 8538               	sta t2
  1086  a331 98                 	tya
  1087  a332 0a                 	asl
  1088  a333 0a                 	asl
  1089  a334 0a                 	asl
  1090  a335 18                 	clc
  1091  a336 6538               	adc t2
  1092  a338 6536               	adc t1
  1093  a33a 8538               	sta t2
  1094  a33c c528               	cmp vb_total
  1095  a33e b023               	bcs .full
  1096  a340 e220               	+A8
  1097  a342 bf909e1d           	lda CBL+bitmask,x
  1098  a346 49ff               	eor #$ff
  1099  a348 390015             	and BLK2,y
  1100  a34b 990015             	sta BLK2,y
  1101  a34e c220               	+A16
  1102  a350 a53c               	lda t4
  1103  a352 18                 	clc
  1104  a353 6526               	adc vb_bm
  1105  a355 2000a0             	jsr wr_blk2
  1106  a358 20069f             	jsr zblk2
  1107  a35b a538               	lda t2
  1108  a35d 2000a0             	jsr wr_blk2
  1109  a360 a538               	lda t2
  1110  a362 60                 	rts
  1111  a363 a94800             .full	lda #$48
  1112  a366 4c079e             	jmp throw
  1113                          
  1114                          	!zone release
  1115                          release				; free block A of io_dev (0 is ignored: a sparse pointer)
  1116  a369 c90000             	cmp #0
  1117  a36c d001               	bne +
  1118  a36e 60                 	rts
  1119  a36f 8538               +	sta t2
  1120  a371 20b9a2             	jsr volinfo
  1121  a374 a538               	lda t2
  1122  a376 eb                 	xba
  1123  a377 29ff00             	and #$00ff
  1124  a37a 4a                 	lsr
  1125  a37b 4a                 	lsr
  1126  a37c 4a                 	lsr
  1127  a37d 4a                 	lsr
  1128  a37e 18                 	clc
  1129  a37f 6526               	adc vb_bm
  1130  a381 853a               	sta t3
  1131  a383 20f89f             	jsr rd_blk2
  1132  a386 a538               	lda t2
  1133  a388 29ff0f             	and #$0fff
  1134  a38b 4a                 	lsr
  1135  a38c 4a                 	lsr
  1136  a38d 4a                 	lsr
  1137  a38e a8                 	tay
  1138  a38f a538               	lda t2
  1139  a391 290700             	and #$0007
  1140  a394 aa                 	tax
  1141  a395 e220               	+A8
  1142  a397 bf909e1d           	lda CBL+bitmask,x
  1143  a39b 190015             	ora BLK2,y
  1144  a39e 990015             	sta BLK2,y
  1145  a3a1 c220               	+A16
  1146  a3a3 a53a               	lda t3
  1147  a3a5 4c00a0             	jmp wr_blk2
  1148                          
  1149                          	!zone freecount
  1150                          freecount			; A = the number of free blocks on io_dev
  1151  a3a8 20b9a2             	jsr volinfo
  1152  a3ab 6436               	stz t1			; n
  1153  a3ad a528               	lda vb_total
  1154  a3af 853c               	sta t4			; the blocks left to look at
  1155  a3b1 f058               	beq .done
  1156  a3b3 643a               	stz t3			; k
  1157  a3b5 a53a               .k	lda t3
  1158  a3b7 18                 	clc
  1159  a3b8 6526               	adc vb_bm
  1160  a3ba 20f89f             	jsr rd_blk2
  1161  a3bd a00000             	ldy #0
  1162  a3c0 b90015             .byte	lda BLK2,y
  1163  a3c3 29ff00             	and #$00ff
  1164  a3c6 8538               	sta t2
  1165  a3c8 a53c               	lda t4			; a whole byte?
  1166  a3ca c90800             	cmp #8
  1167  a3cd 901d               	bcc .bits
  1168  a3cf a538               	lda t2
  1169  a3d1 f00d               	beq .none
  1170  a3d3 c9ff00             	cmp #$00ff
  1171  a3d6 d014               	bne .bits
  1172  a3d8 a536               	lda t1
  1173  a3da 18                 	clc
  1174  a3db 690800             	adc #8
  1175  a3de 8536               	sta t1
  1176  a3e0 a53c               .none	lda t4
  1177  a3e2 38                 	sec
  1178  a3e3 e90800             	sbc #8
  1179  a3e6 853c               	sta t4
  1180  a3e8 f021               	beq .done
  1181  a3ea 8015               	bra .nextbyte
  1182  a3ec a20800             .bits	ldx #8
  1183  a3ef 0638               .bit	asl t2
  1184  a3f1 a538               	lda t2
  1185  a3f3 890001             	bit #$0100
  1186  a3f6 f002               	beq +
  1187  a3f8 e636               	inc t1
  1188  a3fa c63c               +	dec t4
  1189  a3fc f00d               	beq .done
  1190  a3fe ca                 	dex
  1191  a3ff d0ee               	bne .bit
  1192                          .nextbyte
  1193  a401 c8                 	iny
  1194  a402 c00002             	cpy #512
  1195  a405 d0b9               	bne .byte
  1196  a407 e63a               	inc t3
  1197  a409 80aa               	bra .k
  1198  a40b a536               .done	lda t1
  1199  a40d 60                 	rts
  1200                          
  1201                          ; ---------------------------------------------------------------- directories
  1202                          
  1203                          	!zone dircount
  1204                          dircount			; the file count in the header of directory A (key block) += X
  1205  a40e 85ae               	sta w5			; (reads the key block into BLK)
  1206  a410 86b0               	stx w6
  1207  a412 20ee9f             	jsr rd_blk
  1208  a415 ad2513             	lda BLK+4+$21
  1209  a418 18                 	clc
  1210  a419 65b0               	adc w6
  1211  a41b 8d2513             	sta BLK+4+$21
  1212  a41e a5ae               	lda w5
  1213  a420 4cf39f             	jmp wr_blk
  1214                          
  1215                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1216                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1217                          	!zone freeslot
  1218                          freeslot
  1219  a423 a530               	lda r_block
  1220  a425 f001               	beq +
  1221  a427 60                 	rts
  1222  a428 a52e               +	lda r_dirkey
  1223  a42a c90200             	cmp #2
  1224  a42d d006               	bne +
  1225  a42f a94900             	lda #$49
  1226  a432 4c079e             	jmp throw
  1227  a435 85a4               +	sta w0			; its last block
  1228  a437 a5a4               -	lda w0
  1229  a439 20ee9f             	jsr rd_blk
  1230  a43c ad0213             	lda BLK+2
  1231  a43f f004               	beq +
  1232  a441 85a4               	sta w0
  1233  a443 80f2               	bra -
  1234  a445 20eba2             +	jsr alloc
  1235  a448 85a6               	sta w1			; nb
  1236  a44a a5a4               	lda w0
  1237  a44c 20ee9f             	jsr rd_blk
  1238  a44f a5a6               	lda w1
  1239  a451 8d0213             	sta BLK+2
  1240  a454 a5a4               	lda w0
  1241  a456 20f39f             	jsr wr_blk
  1242  a459 20fb9e             	jsr zblk
  1243  a45c a5a4               	lda w0
  1244  a45e 8d0013             	sta BLK
  1245  a461 a5a6               	lda w1
  1246  a463 20f39f             	jsr wr_blk
  1247  a466 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1248  a468 20ee9f             	jsr rd_blk		; where)
  1249  a46b ad2713             	lda BLK+4+$23
  1250  a46e 85a8               	sta w2			; pblock
  1251  a470 ad2913             	lda BLK+4+$25
  1252  a473 29ff00             	and #$00ff
  1253  a476 85aa               	sta w3			; pent
  1254  a478 a5a8               	lda w2
  1255  a47a 20ee9f             	jsr rd_blk
  1256  a47d a90013             	lda #BLK
  1257  a480 a6aa               	ldx w3
  1258  a482 20989e             	jsr setep
  1259  a485 a01300             	ldy #$13
  1260  a488 b122               	lda (ep),y
  1261  a48a 1a                 	inc
  1262  a48b 9122               	sta (ep),y
  1263  a48d a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1264  a490 b122               	lda (ep),y
  1265  a492 18                 	clc
  1266  a493 690200             	adc #2
  1267  a496 9122               	sta (ep),y
  1268  a498 a5a8               	lda w2
  1269  a49a 20f39f             	jsr wr_blk
  1270  a49d a5a6               	lda w1
  1271  a49f 8530               	sta r_block
  1272  a4a1 a90100             	lda #1
  1273  a4a4 8532               	sta r_entno
  1274  a4a6 60                 	rts
  1275                          
  1276                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1277                          
  1278                          	!zone c_create
  1279                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1280  a4a7 a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1281  a4aa a21000             	ldx #pp
  1282  a4ad 20689e             	jsr getptr
  1283  a4b0 2045a0             	jsr fullpath
  1284  a4b3 20aea1             	jsr lookup
  1285  a4b6 d004               	bne +
  1286  a4b8 a94700             	lda #$47		; (the volume itself too)
  1287  a4bb 60                 	rts
  1288  a4bc c94600             +	cmp #$46
  1289  a4bf f001               	beq +
  1290  a4c1 60                 	rts
  1291  a4c2 a00800             +	ldy #8
  1292  a4c5 b70c               	lda [parm],y
  1293  a4c7 29ff00             	and #$00ff
  1294  a4ca 85b8               	sta v0			; storage type
  1295  a4cc c90100             	cmp #$01
  1296  a4cf f009               	beq +
  1297  a4d1 c90d00             	cmp #$0d
  1298  a4d4 f004               	beq +
  1299  a4d6 a94b00             	lda #$4b
  1300  a4d9 60                 	rts
  1301  a4da 2023a4             +	jsr freeslot
  1302  a4dd 20eba2             	jsr alloc
  1303  a4e0 85ba               	sta v1			; key
  1304  a4e2 a00900             	ldy #9
  1305  a4e5 b70c               	lda [parm],y
  1306  a4e7 f00b               	beq .now
  1307  a4e9 85a0               	sta when
  1308  a4eb a00b00             	ldy #11
  1309  a4ee b70c               	lda [parm],y
  1310  a4f0 85a2               	sta when+2
  1311  a4f2 8003               	bra +
  1312  a4f4 20389f             .now	jsr stamp
  1313  a4f7 a5b8               +	lda v0
  1314  a4f9 c90d00             	cmp #$0d
  1315  a4fc d052               	bne .entry
  1316  a4fe 20fb9e             	jsr zblk		; the new directory's key block: its header
  1317  a501 a90013             	lda #BLK
  1318  a504 a20100             	ldx #1
  1319  a507 20989e             	jsr setep
  1320  a50a a01800             	ldy #$18
  1321  a50d 20f09e             	jsr putwhen
  1322  a510 a530               	lda r_block
  1323  a512 a02300             	ldy #$23
  1324  a515 9122               	sta (ep),y
  1325  a517 e220               	+A8
  1326  a519 a570               	lda rname
  1327  a51b 09e0               	ora #$e0
  1328  a51d 9222               	sta (ep)
  1329  a51f a01000             	ldy #$10
  1330  a522 a975               	lda #$75
  1331  a524 9122               	sta (ep),y
  1332  a526 a01e00             	ldy #$1e
  1333  a529 a9c3               	lda #$c3
  1334  a52b 9122               	sta (ep),y
  1335  a52d c8                 	iny
  1336  a52e a927               	lda #$27
  1337  a530 9122               	sta (ep),y
  1338  a532 c8                 	iny
  1339  a533 a90d               	lda #$0d
  1340  a535 9122               	sta (ep),y
  1341  a537 a02500             	ldy #$25
  1342  a53a a532               	lda r_entno
  1343  a53c 9122               	sta (ep),y
  1344  a53e c8                 	iny
  1345  a53f a927               	lda #$27
  1346  a541 9122               	sta (ep),y
  1347  a543 c220               	+A16
  1348  a545 a27000             	ldx #rname
  1349  a548 20d89e             	jsr putname
  1350  a54b a5ba               	lda v1
  1351  a54d 20f39f             	jsr wr_blk
  1352  a550 a530               .entry	lda r_block		; the entry
  1353  a552 20ee9f             	jsr rd_blk
  1354  a555 a90013             	lda #BLK
  1355  a558 a632               	ldx r_entno
  1356  a55a 20989e             	jsr setep
  1357  a55d 20ba9e             	jsr zent
  1358  a560 a27000             	ldx #rname
  1359  a563 20d89e             	jsr putname
  1360  a566 e220               	+A8
  1361  a568 a5b8               	lda v0
  1362  a56a 0a                 	asl
  1363  a56b 0a                 	asl
  1364  a56c 0a                 	asl
  1365  a56d 0a                 	asl
  1366  a56e 0570               	ora rname
  1367  a570 9222               	sta (ep)
  1368  a572 a90f               	lda #$0f
  1369  a574 a6b8               	ldx v0
  1370  a576 e00d00             	cpx #$0d
  1371  a579 f005               	beq +
  1372  a57b a00500             	ldy #5
  1373  a57e b70c               	lda [parm],y
  1374  a580 a01000             +	ldy #$10
  1375  a583 9122               	sta (ep),y
  1376  a585 a00400             	ldy #4
  1377  a588 b70c               	lda [parm],y
  1378  a58a a01e00             	ldy #$1e
  1379  a58d 9122               	sta (ep),y
  1380  a58f c220               	+A16
  1381  a591 a5ba               	lda v1
  1382  a593 a01100             	ldy #$11
  1383  a596 9122               	sta (ep),y
  1384  a598 a90100             	lda #1
  1385  a59b a01300             	ldy #$13
  1386  a59e 9122               	sta (ep),y
  1387  a5a0 a90000             	lda #0
  1388  a5a3 a6b8               	ldx v0
  1389  a5a5 e00d00             	cpx #$0d
  1390  a5a8 d003               	bne +
  1391  a5aa a90002             	lda #$0200
  1392  a5ad a01500             +	ldy #$15
  1393  a5b0 9122               	sta (ep),y
  1394  a5b2 a01800             	ldy #$18
  1395  a5b5 20f09e             	jsr putwhen
  1396  a5b8 a00600             	ldy #6
  1397  a5bb b70c               	lda [parm],y
  1398  a5bd a01f00             	ldy #$1f
  1399  a5c0 9122               	sta (ep),y
  1400  a5c2 a02100             	ldy #$21
  1401  a5c5 20f09e             	jsr putwhen
  1402  a5c8 a52e               	lda r_dirkey
  1403  a5ca a02500             	ldy #$25
  1404  a5cd 9122               	sta (ep),y
  1405  a5cf a530               	lda r_block
  1406  a5d1 20f39f             	jsr wr_blk
  1407  a5d4 a52e               	lda r_dirkey
  1408  a5d6 a20100             	ldx #1
  1409  a5d9 200ea4             	jsr dircount
  1410  a5dc a90000             	lda #0
  1411  a5df 60                 	rts
  1412                          
  1413                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1414                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1415                          	!zone freefile
  1416                          freefile
  1417  a5e0 addd1a             	lda ENT+$11
  1418  a5e3 85a4               	sta w0			; key
  1419  a5e5 adcc1a             	lda ENT
  1420  a5e8 29f000             	and #$00f0
  1421  a5eb c9d000             	cmp #$00d0
  1422  a5ee d018               	bne .notdir
  1423  a5f0 a5a4               .dir	lda w0
  1424  a5f2 d001               	bne +
  1425  a5f4 60                 	rts
  1426  a5f5 20ee9f             +	jsr rd_blk
  1427  a5f8 ad0213             	lda BLK+2
  1428  a5fb 85a6               	sta w1
  1429  a5fd a5a4               	lda w0
  1430  a5ff 2069a3             	jsr release
  1431  a602 a5a6               	lda w1
  1432  a604 85a4               	sta w0
  1433  a606 80e8               	bra .dir
  1434  a608 c91000             .notdir	cmp #$0010
  1435  a60b d005               	bne +
  1436  a60d a5a4               	lda w0
  1437  a60f 4c69a3             	jmp release
  1438  a612 85a8               +	sta w2			; storage type << 4
  1439  a614 64aa               	stz w3			; i
  1440  a616 a5a4               .i	lda w0
  1441  a618 85ac               	sta w4			; ib (a sapling: the key)
  1442  a61a a5a8               	lda w2
  1443  a61c c93000             	cmp #$0030
  1444  a61f d01c               	bne .have
  1445  a621 a5a4               	lda w0			; a tree: from the master index
  1446  a623 20ee9f             	jsr rd_blk
  1447  a626 a6aa               	ldx w3
  1448  a628 bd0013             	lda BLK,x
  1449  a62b 29ff00             	and #$00ff
  1450  a62e 85ac               	sta w4
  1451  a630 bd0014             	lda BLK+256,x
  1452  a633 29ff00             	and #$00ff
  1453  a636 eb                 	xba
  1454  a637 05ac               	ora w4
  1455  a639 85ac               	sta w4
  1456  a63b f02b               	beq .nexti
  1457  a63d a5ac               .have	lda w4
  1458  a63f 20ee9f             	jsr rd_blk
  1459  a642 64ae               	stz w5			; j
  1460  a644 a6ae               .j	ldx w5
  1461  a646 bd0013             	lda BLK,x
  1462  a649 29ff00             	and #$00ff
  1463  a64c 85b0               	sta w6
  1464  a64e bd0014             	lda BLK+256,x
  1465  a651 29ff00             	and #$00ff
  1466  a654 eb                 	xba
  1467  a655 05b0               	ora w6
  1468  a657 2069a3             	jsr release
  1469  a65a e6ae               	inc w5
  1470  a65c a5ae               	lda w5
  1471  a65e c90001             	cmp #256
  1472  a661 d0e1               	bne .j
  1473  a663 a5ac               	lda w4
  1474  a665 2069a3             	jsr release
  1475  a668 a5a8               .nexti	lda w2
  1476  a66a c93000             	cmp #$0030
  1477  a66d d00e               	bne .ret
  1478  a66f e6aa               	inc w3
  1479  a671 a5aa               	lda w3
  1480  a673 c98000             	cmp #128
  1481  a676 d09e               	bne .i
  1482  a678 a5a4               	lda w0
  1483  a67a 4c69a3             	jmp release
  1484  a67d 60                 .ret	rts
  1485                          
  1486                          	!zone c_destroy
  1487                          c_destroy			; $C1: +1 pathname
  1488  a67e a00100             	ldy #1
  1489  a681 a21000             	ldx #pp
  1490  a684 20689e             	jsr getptr
  1491  a687 2045a0             	jsr fullpath
  1492  a68a 20aea1             	jsr lookup
  1493  a68d f001               	beq +
  1494  a68f 60                 	rts
  1495  a690 a52c               +	lda r_isvol
  1496  a692 d021               	bne .acc
  1497  a694 adea1a             	lda ENT+$1e
  1498  a697 298000             	and #$0080
  1499  a69a f019               	beq .acc
  1500  a69c 2081a2             	jsr isopen
  1501  a69f adcc1a             	lda ENT
  1502  a6a2 29f000             	and #$00f0
  1503  a6a5 c9d000             	cmp #$00d0
  1504  a6a8 d00f               	bne .file
  1505  a6aa addd1a             	lda ENT+$11
  1506  a6ad 20ee9f             	jsr rd_blk
  1507  a6b0 ad2513             	lda BLK+4+$21
  1508  a6b3 f012               	beq .free
  1509  a6b5 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1510  a6b8 60                 	rts
  1511  a6b9 c91000             .file	cmp #$0010
  1512  a6bc 9005               	bcc .bst
  1513  a6be c94000             	cmp #$0040
  1514  a6c1 9004               	bcc .free
  1515  a6c3 a94b00             .bst	lda #$4b
  1516  a6c6 60                 	rts
  1517  a6c7 20e0a5             .free	jsr freefile
  1518  a6ca a530               	lda r_block
  1519  a6cc 20ee9f             	jsr rd_blk
  1520  a6cf a90013             	lda #BLK
  1521  a6d2 a632               	ldx r_entno
  1522  a6d4 20989e             	jsr setep
  1523  a6d7 e220               	+A8
  1524  a6d9 a900               	lda #0
  1525  a6db 9222               	sta (ep)
  1526  a6dd c220               	+A16
  1527  a6df a530               	lda r_block
  1528  a6e1 20f39f             	jsr wr_blk
  1529  a6e4 a52e               	lda r_dirkey
  1530  a6e6 a2ffff             	ldx #$ffff
  1531  a6e9 200ea4             	jsr dircount
  1532  a6ec a90000             	lda #0
  1533  a6ef 60                 	rts
  1534                          
  1535                          	!zone c_rename
  1536                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1537  a6f0 a00100             	ldy #1
  1538  a6f3 a21000             	ldx #pp
  1539  a6f6 20689e             	jsr getptr
  1540  a6f9 2045a0             	jsr fullpath
  1541  a6fc a24000             	ldx #64			; OLD = PATH
  1542  a6ff bd441a             -	lda PATH,x
  1543  a702 9d881a             	sta OLD,x
  1544  a705 ca                 	dex
  1545  a706 ca                 	dex
  1546  a707 10f6               	bpl -
  1547  a709 a00400             	ldy #4
  1548  a70c a21000             	ldx #pp
  1549  a70f 20689e             	jsr getptr
  1550  a712 2045a0             	jsr fullpath
  1551  a715 64b8               	stz v0
  1552  a717 64ba               	stz v1
  1553  a719 e230               	+AXY8			; the same directory: everything up to the last / must match
  1554  a71b ae881a             	ldx OLD
  1555  a71e bd881a             -	lda OLD,x
  1556  a721 c92f               	cmp #'/'
  1557  a723 f003               	beq +
  1558  a725 ca                 	dex
  1559  a726 80f6               	bra -
  1560  a728 86b8               +	stx v0			; lo
  1561  a72a ae441a             	ldx PATH
  1562  a72d bd441a             -	lda PATH,x
  1563  a730 c92f               	cmp #'/'
  1564  a732 f003               	beq +
  1565  a734 ca                 	dex
  1566  a735 80f6               	bra -
  1567  a737 86ba               +	stx v1			; ln
  1568  a739 e4b8               	cpx v0
  1569  a73b d028               	bne .bad8
  1570  a73d bd881a             -	lda OLD,x
  1571  a740 dd441a             	cmp PATH,x
  1572  a743 d020               	bne .bad8
  1573  a745 ca                 	dex
  1574  a746 d0f5               	bne -
  1575  a748 c230               	+AXY16
  1576  a74a 20aea1             	jsr lookup
  1577  a74d d004               	bne +
  1578  a74f a94700             	lda #$47
  1579  a752 60                 	rts
  1580  a753 c94600             +	cmp #$46
  1581  a756 f013               	beq .ok
  1582  a758 c94500             	cmp #$45
  1583  a75b d007               	bne .ret
  1584  a75d a6b8               	ldx v0
  1585  a75f e00100             	cpx #1
  1586  a762 f007               	beq .ok
  1587  a764 60                 .ret	rts
  1588  a765 c230               .bad8	+AXY16
  1589  a767 a94000             	lda #$40
  1590  a76a 60                 	rts
  1591  a76b e230               .ok	+AXY8			; newname = what's after the last /
  1592  a76d a6ba               	ldx v1
  1593  a76f a000               	ldy #0
  1594  a771 ec441a             -	cpx PATH
  1595  a774 f00a               	beq +
  1596  a776 e8                 	inx
  1597  a777 c8                 	iny
  1598  a778 bd441a             	lda PATH,x
  1599  a77b 998011             	sta DPB+newname,y
  1600  a77e 80f1               	bra -
  1601  a780 8480               +	sty newname
  1602  a782 c230               	+AXY16
  1603  a784 a24000             	ldx #64			; PATH = OLD
  1604  a787 bd881a             -	lda OLD,x
  1605  a78a 9d441a             	sta PATH,x
  1606  a78d ca                 	dex
  1607  a78e ca                 	dex
  1608  a78f 10f6               	bpl -
  1609  a791 20aea1             	jsr lookup
  1610  a794 f001               	beq +
  1611  a796 60                 	rts
  1612  a797 a52c               +	lda r_isvol
  1613  a799 f02c               	beq .file
  1614  a79b a90200             	lda #2			; the volume's name
  1615  a79e 20ee9f             	jsr rd_blk
  1616  a7a1 a90013             	lda #BLK
  1617  a7a4 a20100             	ldx #1
  1618  a7a7 20989e             	jsr setep
  1619  a7aa 20c99e             	jsr clrname
  1620  a7ad e220               	+A8
  1621  a7af a580               	lda newname
  1622  a7b1 09f0               	ora #$f0
  1623  a7b3 9222               	sta (ep)
  1624  a7b5 c220               	+A16
  1625  a7b7 a28000             	ldx #newname
  1626  a7ba 20d89e             	jsr putname
  1627  a7bd a90200             	lda #2
  1628  a7c0 20f39f             	jsr wr_blk
  1629  a7c3 a90000             	lda #0
  1630  a7c6 60                 	rts
  1631  a7c7 adea1a             .file	lda ENT+$1e
  1632  a7ca 294000             	and #$0040
  1633  a7cd d004               	bne +
  1634  a7cf a94e00             	lda #$4e
  1635  a7d2 60                 	rts
  1636  a7d3 2081a2             +	jsr isopen
  1637  a7d6 a530               	lda r_block
  1638  a7d8 20ee9f             	jsr rd_blk
  1639  a7db a90013             	lda #BLK
  1640  a7de a632               	ldx r_entno
  1641  a7e0 20989e             	jsr setep
  1642  a7e3 20c99e             	jsr clrname
  1643  a7e6 e220               	+A8
  1644  a7e8 b222               	lda (ep)
  1645  a7ea 29f0               	and #$f0
  1646  a7ec 0580               	ora newname
  1647  a7ee 9222               	sta (ep)
  1648  a7f0 c220               	+A16
  1649  a7f2 a28000             	ldx #newname
  1650  a7f5 20d89e             	jsr putname
  1651  a7f8 a530               	lda r_block
  1652  a7fa 20f39f             	jsr wr_blk
  1653  a7fd adcc1a             	lda ENT
  1654  a800 29f000             	and #$00f0
  1655  a803 c9d000             	cmp #$00d0
  1656  a806 d029               	bne .done
  1657  a808 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1658  a80b 85bc               	sta v2
  1659  a80d 20ee9f             	jsr rd_blk
  1660  a810 a90013             	lda #BLK
  1661  a813 a20100             	ldx #1
  1662  a816 20989e             	jsr setep
  1663  a819 20c99e             	jsr clrname
  1664  a81c e220               	+A8
  1665  a81e a580               	lda newname
  1666  a820 09e0               	ora #$e0
  1667  a822 9222               	sta (ep)
  1668  a824 c220               	+A16
  1669  a826 a28000             	ldx #newname
  1670  a829 20d89e             	jsr putname
  1671  a82c a5bc               	lda v2
  1672  a82e 20f39f             	jsr wr_blk
  1673  a831 a90000             .done	lda #0
  1674  a834 60                 	rts
  1675                          
  1676                          ; ---------------------------------------------------------------- file info
  1677                          
  1678                          	!zone c_getinfo
  1679                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1680  a835 a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1681  a838 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1682  a83b 20689e             	jsr getptr
  1683  a83e 2045a0             	jsr fullpath
  1684  a841 20aea1             	jsr lookup
  1685  a844 f001               	beq +
  1686  a846 60                 	rts
  1687  a847 a20e00             +	ldx #14
  1688  a84a 7490               -	stz info,x
  1689  a84c ca                 	dex
  1690  a84d ca                 	dex
  1691  a84e 10fa               	bpl -
  1692  a850 e220               	+A8
  1693  a852 adea1a             	lda ENT+$1e
  1694  a855 8590               	sta info+0
  1695  a857 adcc1a             	lda ENT
  1696  a85a 4a                 	lsr
  1697  a85b 4a                 	lsr
  1698  a85c 4a                 	lsr
  1699  a85d 4a                 	lsr
  1700  a85e 8594               	sta info+4
  1701  a860 c220               	+A16
  1702  a862 ade41a             	lda ENT+$18
  1703  a865 859b               	sta info+11
  1704  a867 ade61a             	lda ENT+$1a
  1705  a86a 859d               	sta info+13
  1706  a86c a52c               	lda r_isvol
  1707  a86e f019               	beq .file
  1708  a870 20a8a3             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1709  a873 85b8               	sta v0
  1710  a875 adf11a             	lda ENT+$25
  1711  a878 8592               	sta info+2
  1712  a87a 38                 	sec
  1713  a87b e5b8               	sbc v0
  1714  a87d 8595               	sta info+5
  1715  a87f e220               	+A8
  1716  a881 a90f               	lda #$0f
  1717  a883 8591               	sta info+1
  1718  a885 c220               	+A16
  1719  a887 801d               	bra .out
  1720  a889 e220               .file	+A8
  1721  a88b addc1a             	lda ENT+$10
  1722  a88e 8591               	sta info+1
  1723  a890 c220               	+A16
  1724  a892 adeb1a             	lda ENT+$1f
  1725  a895 8592               	sta info+2
  1726  a897 addf1a             	lda ENT+$13
  1727  a89a 8595               	sta info+5
  1728  a89c aded1a             	lda ENT+$21
  1729  a89f 8597               	sta info+7
  1730  a8a1 adef1a             	lda ENT+$23
  1731  a8a4 8599               	sta info+9
  1732  a8a6 e220               .out	+A8
  1733  a8a8 a20000             	ldx #0
  1734  a8ab a00400             	ldy #4
  1735  a8ae b590               -	lda info,x
  1736  a8b0 970c               	sta [parm],y
  1737  a8b2 e8                 	inx
  1738  a8b3 c8                 	iny
  1739  a8b4 c01300             	cpy #19
  1740  a8b7 d0f5               	bne -
  1741  a8b9 c220               	+A16
  1742  a8bb a90000             	lda #0
  1743  a8be 60                 	rts
  1744                          
  1745                          	!zone c_setinfo
  1746                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1747  a8bf a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1748  a8c2 a21000             	ldx #pp
  1749  a8c5 20689e             	jsr getptr
  1750  a8c8 2045a0             	jsr fullpath
  1751  a8cb 20aea1             	jsr lookup
  1752  a8ce f001               	beq +
  1753  a8d0 60                 	rts
  1754  a8d1 a52c               +	lda r_isvol
  1755  a8d3 f01c               	beq .file
  1756  a8d5 a90200             	lda #2
  1757  a8d8 20ee9f             	jsr rd_blk
  1758  a8db e220               	+A8
  1759  a8dd a00400             	ldy #4
  1760  a8e0 b70c               	lda [parm],y
  1761  a8e2 8d2213             	sta BLK+4+$1e
  1762  a8e5 c220               	+A16
  1763  a8e7 a90200             	lda #2
  1764  a8ea 20f39f             	jsr wr_blk
  1765  a8ed a90000             	lda #0
  1766  a8f0 60                 	rts
  1767  a8f1 a530               .file	lda r_block
  1768  a8f3 20ee9f             	jsr rd_blk
  1769  a8f6 a90013             	lda #BLK
  1770  a8f9 a632               	ldx r_entno
  1771  a8fb 20989e             	jsr setep
  1772  a8fe e220               	+A8
  1773  a900 a00400             	ldy #4
  1774  a903 b70c               	lda [parm],y
  1775  a905 a01e00             	ldy #$1e
  1776  a908 9122               	sta (ep),y
  1777  a90a a00500             	ldy #5
  1778  a90d b70c               	lda [parm],y
  1779  a90f a01000             	ldy #$10
  1780  a912 9122               	sta (ep),y
  1781  a914 c220               	+A16
  1782  a916 a00600             	ldy #6
  1783  a919 b70c               	lda [parm],y
  1784  a91b a01f00             	ldy #$1f
  1785  a91e 9122               	sta (ep),y
  1786  a920 a00b00             	ldy #11
  1787  a923 b70c               	lda [parm],y
  1788  a925 f00b               	beq .now
  1789  a927 85a0               	sta when
  1790  a929 a00d00             	ldy #13
  1791  a92c b70c               	lda [parm],y
  1792  a92e 85a2               	sta when+2
  1793  a930 8003               	bra +
  1794  a932 20389f             .now	jsr stamp
  1795  a935 a02100             +	ldy #$21
  1796  a938 20f09e             	jsr putwhen
  1797  a93b a530               	lda r_block
  1798  a93d 20f39f             	jsr wr_blk
  1799  a940 a90000             	lda #0
  1800  a943 60                 	rts
  1801                          
  1802                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1803                          
  1804                          	!zone c_online
  1805                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1806  a944 a00200             	ldy #2
  1807  a947 a21400             	ldx #ubuf
  1808  a94a 20689e             	jsr getptr
  1809  a94d a00100             	ldy #1
  1810  a950 b70c               	lda [parm],y
  1811  a952 29ff00             	and #$00ff
  1812  a955 85b8               	sta v0			; unit
  1813  a957 c91100             	cmp #17
  1814  a95a 9004               	bcc +
  1815  a95c a92800             	lda #$28
  1816  a95f 60                 	rts
  1817  a960 64ba               +	stz v1			; first
  1818  a962 a90f00             	lda #15
  1819  a965 85bc               	sta v2			; last
  1820  a967 a5b8               	lda v0
  1821  a969 f005               	beq +
  1822  a96b 3a                 	dec
  1823  a96c 85ba               	sta v1
  1824  a96e 85bc               	sta v2
  1825  a970 64be               +	stz v3			; o
  1826  a972 a5ba               .d	lda v1
  1827  a974 8518               	sta io_dev
  1828  a976 a90200             	lda #2
  1829  a979 2010a0             	jsr rd_blk_nt
  1830  a97c 85c0               	sta v4			; err
  1831  a97e e220               	+A8
  1832  a980 a4be               	ldy v3
  1833  a982 a900               	lda #0
  1834  a984 a21000             	ldx #16
  1835  a987 9714               -	sta [ubuf],y
  1836  a989 c8                 	iny
  1837  a98a ca                 	dex
  1838  a98b d0fa               	bne -
  1839  a98d a5ba               	lda v1
  1840  a98f 0a                 	asl
  1841  a990 0a                 	asl
  1842  a991 0a                 	asl
  1843  a992 0a                 	asl
  1844  a993 a4be               	ldy v3
  1845  a995 9714               	sta [ubuf],y
  1846  a997 c220               	+A16
  1847  a999 a5c0               	lda v4
  1848  a99b d00d               	bne .err
  1849  a99d a90013             	lda #BLK
  1850  a9a0 201ca1             	jsr isvolhdr
  1851  a9a3 b01e               	bcs .good
  1852  a9a5 a95200             	lda #$52
  1853  a9a8 85c0               	sta v4
  1854  a9aa a5b8               .err	lda v0
  1855  a9ac f003               	beq +
  1856  a9ae a5c0               	lda v4			; one device: its error
  1857  a9b0 60                 	rts
  1858  a9b1 a5c0               +	lda v4
  1859  a9b3 c92800             	cmp #$28
  1860  a9b6 f047               	beq .next		; no volume file: nothing to say
  1861  a9b8 e220               	+A8
  1862  a9ba a4be               	ldy v3
  1863  a9bc c8                 	iny
  1864  a9bd 9714               	sta [ubuf],y
  1865  a9bf c220               	+A16
  1866  a9c1 8034               	bra .adv
  1867  a9c3 a90013             .good	lda #BLK
  1868  a9c6 a20100             	ldx #1
  1869  a9c9 20989e             	jsr setep
  1870  a9cc a00e00             	ldy #14
  1871  a9cf b122               -	lda (ep),y
  1872  a9d1 996011             	sta DPB+name,y
  1873  a9d4 88                 	dey
  1874  a9d5 88                 	dey
  1875  a9d6 10f7               	bpl -
  1876  a9d8 e220               	+A8
  1877  a9da a560               	lda name
  1878  a9dc 290f               	and #$0f
  1879  a9de 8534               	sta t0
  1880  a9e0 a4be               	ldy v3
  1881  a9e2 1714               	ora [ubuf],y
  1882  a9e4 9714               	sta [ubuf],y
  1883  a9e6 c8                 	iny
  1884  a9e7 a20100             	ldx #1
  1885  a9ea bd6011             -	lda DPB+name,x
  1886  a9ed 9714               	sta [ubuf],y
  1887  a9ef e8                 	inx
  1888  a9f0 c8                 	iny
  1889  a9f1 c634               	dec t0
  1890  a9f3 d0f5               	bne -
  1891  a9f5 c220               	+A16
  1892  a9f7 a5be               .adv	lda v3
  1893  a9f9 18                 	clc
  1894  a9fa 691000             	adc #16
  1895  a9fd 85be               	sta v3
  1896  a9ff a5ba               .next	lda v1
  1897  aa01 c5bc               	cmp v2
  1898  aa03 f005               	beq +
  1899  aa05 e6ba               	inc v1
  1900  aa07 4c72a9             	jmp .d
  1901  aa0a a5b8               +	lda v0
  1902  aa0c d007               	bne +
  1903  aa0e a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  1904  aa10 a90000             	lda #0
  1905  aa13 9714               	sta [ubuf],y
  1906  aa15 a90000             +	lda #0
  1907  aa18 60                 	rts
  1908                          
  1909                          	!zone c_setprefix
  1910                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  1911  aa19 a00100             	ldy #1
  1912  aa1c a21000             	ldx #pp
  1913  aa1f 20689e             	jsr getptr
  1914  aa22 a710               	lda [pp]
  1915  aa24 29ff00             	and #$00ff
  1916  aa27 d008               	bne +
  1917  aa29 e220               	+A8
  1918  aa2b 9c001a             	stz PREFIX
  1919  aa2e c220               	+A16
  1920  aa30 60                 	rts			; (A = 0)
  1921  aa31 2045a0             +	jsr fullpath
  1922  aa34 20aea1             	jsr lookup
  1923  aa37 f001               	beq +
  1924  aa39 60                 	rts
  1925  aa3a a52c               +	lda r_isvol
  1926  aa3c d00f               	bne .ok
  1927  aa3e adcc1a             	lda ENT
  1928  aa41 29f000             	and #$00f0
  1929  aa44 c9d000             	cmp #$00d0
  1930  aa47 f004               	beq .ok
  1931  aa49 a94b00             	lda #$4b
  1932  aa4c 60                 	rts
  1933  aa4d e230               .ok	+AXY8
  1934  aa4f ae441a             	ldx PATH
  1935  aa52 bd441a             -	lda PATH,x
  1936  aa55 9d001a             	sta PREFIX,x
  1937  aa58 ca                 	dex
  1938  aa59 10f7               	bpl -
  1939  aa5b ae441a             	ldx PATH
  1940  aa5e e8                 	inx
  1941  aa5f a92f               	lda #'/'
  1942  aa61 9d001a             	sta PREFIX,x
  1943  aa64 8e001a             	stx PREFIX
  1944  aa67 c230               	+AXY16
  1945  aa69 a90000             	lda #0
  1946  aa6c 60                 	rts
  1947                          
  1948                          	!zone c_getprefix
  1949                          c_getprefix			; $C7: +1 data_buffer
  1950  aa6d a00100             	ldy #1
  1951  aa70 a21400             	ldx #ubuf
  1952  aa73 20689e             	jsr getptr
  1953  aa76 ad001a             	lda PREFIX
  1954  aa79 29ff00             	and #$00ff
  1955  aa7c 85b8               	sta v0
  1956  aa7e e220               	+A8
  1957  aa80 a00000             	ldy #0
  1958  aa83 b9001a             -	lda PREFIX,y
  1959  aa86 9714               	sta [ubuf],y
  1960  aa88 c4b8               	cpy v0
  1961  aa8a f003               	beq +
  1962  aa8c c8                 	iny
  1963  aa8d 80f4               	bra -
  1964  aa8f c220               +	+A16
  1965  aa91 a90000             	lda #0
  1966  aa94 60                 	rts
  1967                          
  1968                          ; ---------------------------------------------------------------- open files
  1969                          
  1970                          	!zone getfcb
  1971                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  1972  aa95 29ff00             	and #$00ff		; there's no such open file
  1973  aa98 f031               	beq .no
  1974  aa9a c90900             	cmp #9
  1975  aa9d b02c               	bcs .no
  1976  aa9f 3a                 	dec
  1977  aaa0 0a                 	asl
  1978  aaa1 0a                 	asl
  1979  aaa2 0a                 	asl
  1980  aaa3 0a                 	asl
  1981  aaa4 0a                 	asl
  1982  aaa5 aa                 	tax
  1983  aaa6 bd0019             	lda FCBT,x
  1984  aaa9 29ff00             	and #$00ff
  1985  aaac f01d               	beq .no
  1986  aaae 8602               	stx curfcb
  1987  aab0 a00000             	ldy #0
  1988  aab3 bd0019             -	lda FCBT,x
  1989  aab6 994011             	sta DPB+f,y
  1990  aab9 e8                 	inx
  1991  aaba e8                 	inx
  1992  aabb c8                 	iny
  1993  aabc c8                 	iny
  1994  aabd c02000             	cpy #32
  1995  aac0 d0f1               	bne -
  1996  aac2 a541               	lda f_dev
  1997  aac4 29ff00             	and #$00ff
  1998  aac7 8518               	sta io_dev
  1999  aac9 38                 	sec
  2000  aaca 60                 	rts
  2001  aacb 18                 .no	clc
  2002  aacc 60                 	rts
  2003                          
  2004                          	!zone putfcb
  2005                          putfcb				; f back into its slot (curfcb)
  2006  aacd a602               	ldx curfcb
  2007  aacf a00000             	ldy #0
  2008  aad2 b94011             -	lda DPB+f,y
  2009  aad5 9d0019             	sta FCBT,x
  2010  aad8 e8                 	inx
  2011  aad9 e8                 	inx
  2012  aada c8                 	iny
  2013  aadb c8                 	iny
  2014  aadc c02000             	cpy #32
  2015  aadf d0f1               	bne -
  2016  aae1 60                 	rts
  2017                          
  2018                          	!zone reffcb
  2019                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2020  aae2 a00100             	ldy #1
  2021  aae5 b70c               	lda [parm],y
  2022  aae7 2095aa             	jsr getfcb
  2023  aaea b006               	bcs +
  2024  aaec a94300             	lda #$43
  2025  aaef 4c079e             	jmp throw
  2026  aaf2 60                 +	rts
  2027                          
  2028                          	!zone c_open
  2029                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2030  aaf3 a00100             	ldy #1
  2031  aaf6 a21000             	ldx #pp
  2032  aaf9 20689e             	jsr getptr
  2033  aafc a00400             	ldy #4
  2034  aaff a21400             	ldx #ubuf
  2035  ab02 20689e             	jsr getptr
  2036  ab05 2045a0             	jsr fullpath
  2037  ab08 20aea1             	jsr lookup
  2038  ab0b f001               	beq +
  2039  ab0d 60                 	rts
  2040  ab0e adcc1a             +	lda ENT
  2041  ab11 29f000             	and #$00f0
  2042  ab14 4a                 	lsr
  2043  ab15 4a                 	lsr
  2044  ab16 4a                 	lsr
  2045  ab17 4a                 	lsr
  2046  ab18 85b8               	sta v0			; st
  2047  ab1a a52c               	lda r_isvol
  2048  ab1c f00b               	beq +
  2049  ab1e a90d00             	lda #$0d		; the volume directory: read like a directory
  2050  ab21 85b8               	sta v0
  2051  ab23 6430               	stz r_block
  2052  ab25 6432               	stz r_entno
  2053  ab27 8015               	bra .chk
  2054  ab29 a5b8               +	lda v0
  2055  ab2b c90100             	cmp #$01
  2056  ab2e 900a               	bcc .bst
  2057  ab30 c90400             	cmp #$04
  2058  ab33 9009               	bcc .chk
  2059  ab35 c90d00             	cmp #$0d
  2060  ab38 f004               	beq .chk
  2061  ab3a a94b00             .bst	lda #$4b
  2062  ab3d 60                 	rts
  2063  ab3e 2081a2             .chk	jsr isopen
  2064  ab41 a20000             	ldx #0
  2065  ab44 bd0019             -	lda FCBT,x
  2066  ab47 29ff00             	and #$00ff
  2067  ab4a f00f               	beq .free
  2068  ab4c 8a                 	txa
  2069  ab4d 18                 	clc
  2070  ab4e 692000             	adc #32
  2071  ab51 aa                 	tax
  2072  ab52 e00001             	cpx #256
  2073  ab55 d0ed               	bne -
  2074  ab57 a94200             	lda #$42
  2075  ab5a 60                 	rts
  2076  ab5b 86ba               .free	stx v1
  2077  ab5d a21e00             	ldx #30
  2078  ab60 7440               -	stz f,x
  2079  ab62 ca                 	dex
  2080  ab63 ca                 	dex
  2081  ab64 10fa               	bpl -
  2082  ab66 e220               	+A8
  2083  ab68 a901               	lda #1
  2084  ab6a 8540               	sta f_used
  2085  ab6c a52a               	lda r_dev
  2086  ab6e 8541               	sta f_dev
  2087  ab70 a5b8               	lda v0
  2088  ab72 8542               	sta f_stor
  2089  ab74 adea1a             	lda ENT+$1e
  2090  ab77 8543               	sta f_acc
  2091  ab79 a532               	lda r_entno
  2092  ab7b 8547               	sta f_entno
  2093  ab7d c220               	+A16
  2094  ab7f a530               	lda r_block
  2095  ab81 854c               	sta f_dirblk
  2096  ab83 a52c               	lda r_isvol
  2097  ab85 f014               	beq .file
  2098  ab87 a90200             	lda #2
  2099  ab8a 8548               	sta f_key
  2100  ab8c a90008             	lda #4*512
  2101  ab8f 854e               	sta f_eof
  2102  ab91 e220               	+A8
  2103  ab93 a901               	lda #$01		; (read only)
  2104  ab95 8543               	sta f_acc
  2105  ab97 c220               	+A16
  2106  ab99 8024               	bra .buf
  2107  ab9b addd1a             .file	lda ENT+$11
  2108  ab9e 8548               	sta f_key
  2109  aba0 addf1a             	lda ENT+$13
  2110  aba3 854a               	sta f_bused
  2111  aba5 ade11a             	lda ENT+$15
  2112  aba8 854e               	sta f_eof
  2113  abaa ade31a             	lda ENT+$17
  2114  abad 29ff00             	and #$00ff
  2115  abb0 8550               	sta f_eof+2
  2116  abb2 a5b8               	lda v0
  2117  abb4 c90d00             	cmp #$0d
  2118  abb7 d006               	bne .buf
  2119  abb9 a9fd00             	lda #$fd		; directories are read only
  2120  abbc 20e3ab             	jsr dirtyand_acc
  2121  abbf a514               .buf	lda ubuf
  2122  abc1 8556               	sta f_iobuf
  2123  abc3 a516               	lda ubuf+2
  2124  abc5 8558               	sta f_iobuf+2
  2125  abc7 a9ffff             	lda #$ffff
  2126  abca 855a               	sta f_datafb
  2127  abcc a5ba               	lda v1
  2128  abce 8502               	sta curfcb		; (the exit puts f in its slot)
  2129  abd0 4a                 	lsr
  2130  abd1 4a                 	lsr
  2131  abd2 4a                 	lsr
  2132  abd3 4a                 	lsr
  2133  abd4 4a                 	lsr
  2134  abd5 1a                 	inc
  2135  abd6 e220               	+A8
  2136  abd8 a00700             	ldy #7
  2137  abdb 970c               	sta [parm],y
  2138  abdd c220               	+A16
  2139  abdf a90000             	lda #0
  2140  abe2 60                 	rts
  2141                          	!zone dirtyand_acc
  2142                          dirtyand_acc			; f_acc &= A
  2143  abe3 e220               	+A8
  2144  abe5 2543               	and f_acc
  2145  abe7 8543               	sta f_acc
  2146  abe9 c220               	+A16
  2147  abeb 60                 	rts
  2148                          
  2149                          	!zone c_newline
  2150                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2151  abec 20e2aa             	jsr reffcb
  2152  abef a00200             	ldy #2
  2153  abf2 b70c               	lda [parm],y
  2154  abf4 8544               	sta f_nlm		; (and f_nlc)
  2155  abf6 a90000             	lda #0
  2156  abf9 60                 	rts
  2157                          
  2158                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2159                          	!zone flushfcb
  2160                          flushfcb
  2161  abfa a541               	lda f_dev
  2162  abfc 29ff00             	and #$00ff
  2163  abff 8518               	sta io_dev
  2164  ac01 a546               	lda f_dirty
  2165  ac03 290100             	and #$0001
  2166  ac06 f007               	beq +
  2167  ac08 a55c               	lda f_datablk
  2168  ac0a f003               	beq +
  2169  ac0c 20a9ac             	jsr wrdata
  2170  ac0f a9fe00             +	lda #$fe
  2171  ac12 201a9f             	jsr dirtyand
  2172  ac15 a546               	lda f_dirty
  2173  ac17 290200             	and #$0002
  2174  ac1a f00a               	beq +
  2175  ac1c a55e               	lda f_idxblk
  2176  ac1e f006               	beq +
  2177  ac20 2097ac             	jsr fbuf_idx
  2178  ac23 20db9f             	jsr wrb
  2179  ac26 a9fd00             +	lda #$fd
  2180  ac29 201a9f             	jsr dirtyand
  2181  ac2c a546               	lda f_dirty
  2182  ac2e 290400             	and #$0004
  2183  ac31 f04f               	beq .ret
  2184  ac33 a54c               	lda f_dirblk
  2185  ac35 20ee9f             	jsr rd_blk
  2186  ac38 a547               	lda f_entno
  2187  ac3a 29ff00             	and #$00ff
  2188  ac3d aa                 	tax
  2189  ac3e a90013             	lda #BLK
  2190  ac41 20989e             	jsr setep
  2191  ac44 e220               	+A8
  2192  ac46 b222               	lda (ep)
  2193  ac48 290f               	and #$0f
  2194  ac4a 85b0               	sta w6
  2195  ac4c a542               	lda f_stor
  2196  ac4e 0a                 	asl
  2197  ac4f 0a                 	asl
  2198  ac50 0a                 	asl
  2199  ac51 0a                 	asl
  2200  ac52 05b0               	ora w6
  2201  ac54 9222               	sta (ep)
  2202  ac56 a01700             	ldy #$17
  2203  ac59 a550               	lda f_eof+2
  2204  ac5b 9122               	sta (ep),y
  2205  ac5d c220               	+A16
  2206  ac5f a548               	lda f_key
  2207  ac61 a01100             	ldy #$11
  2208  ac64 9122               	sta (ep),y
  2209  ac66 a54a               	lda f_bused
  2210  ac68 a01300             	ldy #$13
  2211  ac6b 9122               	sta (ep),y
  2212  ac6d a54e               	lda f_eof
  2213  ac6f a01500             	ldy #$15
  2214  ac72 9122               	sta (ep),y
  2215  ac74 20389f             	jsr stamp
  2216  ac77 a02100             	ldy #$21
  2217  ac7a 20f09e             	jsr putwhen
  2218  ac7d a54c               	lda f_dirblk
  2219  ac7f 20f39f             	jsr wr_blk
  2220  ac82 a9fb00             .ret	lda #$fb
  2221  ac85 201a9f             	jsr dirtyand
  2222  ac88 a90000             	lda #0
  2223  ac8b 60                 	rts
  2224                          
  2225                          	!zone fbuf_data
  2226                          fbuf_data			; io: block A of f's device, f's data buffer
  2227  ac8c 851a               	sta io_blk
  2228  ac8e a556               	lda f_iobuf
  2229  ac90 851c               	sta io_buf
  2230  ac92 a558               	lda f_iobuf+2
  2231  ac94 851e               	sta io_buf+2
  2232  ac96 60                 	rts
  2233                          	!zone fbuf_idx
  2234                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2235  ac97 851a               	sta io_blk
  2236  ac99 a556               	lda f_iobuf
  2237  ac9b 18                 	clc
  2238  ac9c 690002             	adc #512
  2239  ac9f 851c               	sta io_buf
  2240  aca1 a558               	lda f_iobuf+2
  2241  aca3 690000             	adc #0
  2242  aca6 851e               	sta io_buf+2
  2243  aca8 60                 	rts
  2244                          	!zone wrdata
  2245                          wrdata				; write the data buffer to f_datablk
  2246  aca9 a55c               	lda f_datablk
  2247  acab 208cac             	jsr fbuf_data
  2248  acae 4cdb9f             	jmp wrb
  2249                          
  2250                          	!zone loadidx
  2251                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2252  acb1 c55e               	cmp f_idxblk
  2253  acb3 d001               	bne +
  2254  acb5 60                 	rts
  2255  acb6 85b0               +	sta w6
  2256  acb8 a546               	lda f_dirty
  2257  acba 290200             	and #$0002
  2258  acbd f00a               	beq +
  2259  acbf a55e               	lda f_idxblk
  2260  acc1 f006               	beq +
  2261  acc3 2097ac             	jsr fbuf_idx
  2262  acc6 20db9f             	jsr wrb
  2263  acc9 a9fd00             +	lda #$fd
  2264  accc 201a9f             	jsr dirtyand
  2265  accf a5b0               	lda w6
  2266  acd1 2097ac             	jsr fbuf_idx
  2267  acd4 20d29f             	jsr rdb
  2268  acd7 a5b0               	lda w6
  2269  acd9 855e               	sta f_idxblk
  2270  acdb 60                 	rts
  2271                          
  2272                          	!zone fileblock
  2273                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2274  acdc 20eba2             	jsr alloc
  2275  acdf e64a               	inc f_bused
  2276  ace1 48                 	pha
  2277  ace2 a90400             	lda #$04
  2278  ace5 20119f             	jsr dirtyor
  2279  ace8 68                 	pla
  2280  ace9 60                 	rts
  2281                          
  2282                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2283                          ; any index blocks, growing the file's storage type) if it isn't there
  2284                          	!zone mapblock
  2285                          mapblock
  2286  acea 64b6               	stz mb
  2287  acec a542               	lda f_stor
  2288  acee 29ff00             	and #$00ff
  2289  acf1 c90d00             	cmp #$0d
  2290  acf4 d023               	bne .nd
  2291  acf6 a548               	lda f_key		; a directory: follow the chain
  2292  acf8 85a6               	sta w1
  2293  acfa a5b2               	lda fb
  2294  acfc 85a8               	sta w2
  2295  acfe a5a8               -	lda w2
  2296  ad00 f012               	beq +
  2297  ad02 a5a6               	lda w1
  2298  ad04 f00e               	beq +
  2299  ad06 c6a8               	dec w2
  2300  ad08 a5a6               	lda w1
  2301  ad0a 20ee9f             	jsr rd_blk
  2302  ad0d ad0213             	lda BLK+2
  2303  ad10 85a6               	sta w1
  2304  ad12 80ea               	bra -
  2305  ad14 a5a6               +	lda w1
  2306  ad16 85b6               	sta mb
  2307  ad18 60                 	rts
  2308  ad19 a5b2               .nd	lda fb
  2309  ad1b c90080             	cmp #128*256
  2310  ad1e 9006               	bcc +
  2311  ad20 a94d00             	lda #$4d
  2312  ad23 4c079e             	jmp throw
  2313  ad26 a542               +	lda f_stor
  2314  ad28 29ff00             	and #$00ff
  2315  ad2b c90100             	cmp #$01
  2316  ad2e d036               	bne .notseed
  2317  ad30 a5b2               	lda fb
  2318  ad32 d005               	bne +
  2319  ad34 a548               	lda f_key
  2320  ad36 85b6               	sta mb
  2321  ad38 60                 	rts
  2322  ad39 a5b4               +	lda alloc_f
  2323  ad3b d001               	bne +
  2324  ad3d 60                 	rts
  2325  ad3e 20dcac             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2326  ad41 85aa               	sta w3
  2327  ad43 20b1ac             	jsr loadidx
  2328  ad46 e220               	+A8
  2329  ad48 a00002             	ldy #512
  2330  ad4b a548               	lda f_key
  2331  ad4d 9756               	sta [f_iobuf],y
  2332  ad4f a00003             	ldy #768
  2333  ad52 a549               	lda f_key+1
  2334  ad54 9756               	sta [f_iobuf],y
  2335  ad56 a902               	lda #$02
  2336  ad58 8542               	sta f_stor
  2337  ad5a c220               	+A16
  2338  ad5c a90200             	lda #$02
  2339  ad5f 20119f             	jsr dirtyor
  2340  ad62 a5aa               	lda w3
  2341  ad64 8548               	sta f_key
  2342                          .notseed
  2343  ad66 a548               	lda f_key
  2344  ad68 85ac               	sta w4			; ib
  2345  ad6a a542               	lda f_stor
  2346  ad6c 29ff00             	and #$00ff
  2347  ad6f c90200             	cmp #$02
  2348  ad72 d033               	bne .tree
  2349  ad74 a5b2               	lda fb
  2350  ad76 c90001             	cmp #256
  2351  ad79 907e               	bcc .idx
  2352  ad7b a5b4               	lda alloc_f
  2353  ad7d d001               	bne +
  2354  ad7f 60                 	rts
  2355  ad80 20dcac             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2356  ad83 85aa               	sta w3
  2357  ad85 20f89f             	jsr rd_blk2
  2358  ad88 e220               	+A8
  2359  ad8a a548               	lda f_key
  2360  ad8c 8d0015             	sta BLK2
  2361  ad8f a549               	lda f_key+1
  2362  ad91 8d0016             	sta BLK2+256
  2363  ad94 c220               	+A16
  2364  ad96 a5aa               	lda w3
  2365  ad98 2000a0             	jsr wr_blk2
  2366  ad9b a5aa               	lda w3
  2367  ad9d 8548               	sta f_key
  2368  ad9f e220               	+A8
  2369  ada1 a903               	lda #$03
  2370  ada3 8542               	sta f_stor
  2371  ada5 c220               	+A16
  2372  ada7 a542               .tree	lda f_stor
  2373  ada9 29ff00             	and #$00ff
  2374  adac c90300             	cmp #$03
  2375  adaf d048               	bne .idx
  2376  adb1 a5b2               	lda fb
  2377  adb3 eb                 	xba
  2378  adb4 29ff00             	and #$00ff
  2379  adb7 85ae               	sta w5			; mi
  2380  adb9 a548               	lda f_key
  2381  adbb 20f89f             	jsr rd_blk2
  2382  adbe a6ae               	ldx w5
  2383  adc0 bd0015             	lda BLK2,x
  2384  adc3 29ff00             	and #$00ff
  2385  adc6 85ac               	sta w4
  2386  adc8 bd0016             	lda BLK2+256,x
  2387  adcb 29ff00             	and #$00ff
  2388  adce eb                 	xba
  2389  adcf 05ac               	ora w4
  2390  add1 85ac               	sta w4
  2391  add3 d024               	bne .idx
  2392  add5 a5b4               	lda alloc_f
  2393  add7 d001               	bne +
  2394  add9 60                 	rts
  2395  adda 20dcac             +	jsr fileblock
  2396  addd 85ac               	sta w4
  2397  addf a548               	lda f_key
  2398  ade1 20f89f             	jsr rd_blk2
  2399  ade4 a6ae               	ldx w5
  2400  ade6 e220               	+A8
  2401  ade8 a5ac               	lda w4
  2402  adea 9d0015             	sta BLK2,x
  2403  aded a5ad               	lda w4+1
  2404  adef 9d0016             	sta BLK2+256,x
  2405  adf2 c220               	+A16
  2406  adf4 a548               	lda f_key
  2407  adf6 2000a0             	jsr wr_blk2
  2408  adf9 a5ac               .idx	lda w4
  2409  adfb 20b1ac             	jsr loadidx
  2410  adfe a5b2               	lda fb
  2411  ae00 29ff00             	and #$00ff
  2412  ae03 18                 	clc
  2413  ae04 690002             	adc #512
  2414  ae07 a8                 	tay
  2415  ae08 b756               	lda [f_iobuf],y
  2416  ae0a 29ff00             	and #$00ff
  2417  ae0d 85b6               	sta mb
  2418  ae0f 98                 	tya
  2419  ae10 18                 	clc
  2420  ae11 690001             	adc #256
  2421  ae14 a8                 	tay
  2422  ae15 b756               	lda [f_iobuf],y
  2423  ae17 29ff00             	and #$00ff
  2424  ae1a eb                 	xba
  2425  ae1b 05b6               	ora mb
  2426  ae1d 85b6               	sta mb
  2427  ae1f d02f               	bne .ret
  2428  ae21 a5b4               	lda alloc_f
  2429  ae23 f02b               	beq .ret
  2430  ae25 20dcac             	jsr fileblock
  2431  ae28 85b6               	sta mb
  2432  ae2a a5b2               	lda fb
  2433  ae2c 29ff00             	and #$00ff
  2434  ae2f 18                 	clc
  2435  ae30 690002             	adc #512
  2436  ae33 a8                 	tay
  2437  ae34 e220               	+A8
  2438  ae36 a5b6               	lda mb
  2439  ae38 9756               	sta [f_iobuf],y
  2440  ae3a c220               	+A16
  2441  ae3c 98                 	tya
  2442  ae3d 18                 	clc
  2443  ae3e 690001             	adc #256
  2444  ae41 a8                 	tay
  2445  ae42 e220               	+A8
  2446  ae44 a5b7               	lda mb+1
  2447  ae46 9756               	sta [f_iobuf],y
  2448  ae48 c220               	+A16
  2449  ae4a a90200             	lda #$02
  2450  ae4d 20119f             	jsr dirtyor
  2451  ae50 60                 .ret	rts
  2452                          
  2453                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2454                          	!zone loaddata
  2455                          loaddata
  2456  ae51 a55a               	lda f_datafb
  2457  ae53 c5b2               	cmp fb
  2458  ae55 d009               	bne .diff
  2459  ae57 a55c               	lda f_datablk
  2460  ae59 d004               	bne .ret
  2461  ae5b a5b4               	lda alloc_f
  2462  ae5d d015               	bne .map
  2463  ae5f 60                 .ret	rts
  2464  ae60 a546               .diff	lda f_dirty
  2465  ae62 290100             	and #$0001
  2466  ae65 f007               	beq +
  2467  ae67 a55c               	lda f_datablk
  2468  ae69 f003               	beq +
  2469  ae6b 20a9ac             	jsr wrdata
  2470  ae6e a9fe00             +	lda #$fe
  2471  ae71 201a9f             	jsr dirtyand
  2472  ae74 20eaac             .map	jsr mapblock
  2473  ae77 a55a               	lda f_datafb
  2474  ae79 c5b2               	cmp fb
  2475  ae7b f018               	beq .set
  2476  ae7d a5b6               	lda mb
  2477  ae7f f008               	beq .zero
  2478  ae81 208cac             	jsr fbuf_data
  2479  ae84 20d29f             	jsr rdb
  2480  ae87 800c               	bra .set
  2481  ae89 a0fe01             .zero	ldy #510
  2482  ae8c a90000             	lda #0
  2483  ae8f 9756               -	sta [f_iobuf],y
  2484  ae91 88                 	dey
  2485  ae92 88                 	dey
  2486  ae93 10fa               	bpl -
  2487  ae95 a5b2               .set	lda fb
  2488  ae97 855a               	sta f_datafb
  2489  ae99 a5b6               	lda mb
  2490  ae9b 855c               	sta f_datablk
  2491  ae9d 60                 	rts
  2492                          
  2493                          	!zone markgeeof
  2494                          markgeeof			; carry set if f_mark >= f_eof
  2495  ae9e a554               	lda f_mark+2
  2496  aea0 c550               	cmp f_eof+2
  2497  aea2 d004               	bne +
  2498  aea4 a552               	lda f_mark
  2499  aea6 c54e               	cmp f_eof
  2500  aea8 60                 +	rts
  2501                          
  2502                          	!zone c_read
  2503                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2504  aea9 a90000             	lda #0			; +7 trans_count (r)
  2505  aeac a00700             	ldy #7
  2506  aeaf 970c               	sta [parm],y
  2507  aeb1 20e2aa             	jsr reffcb
  2508  aeb4 a00200             	ldy #2
  2509  aeb7 a21400             	ldx #ubuf
  2510  aeba 20689e             	jsr getptr
  2511  aebd a00500             	ldy #5
  2512  aec0 b70c               	lda [parm],y
  2513  aec2 85cc               	sta count
  2514  aec4 64ca               	stz trans
  2515  aec6 a543               	lda f_acc
  2516  aec8 290100             	and #$0001
  2517  aecb d004               	bne +
  2518  aecd a94e00             	lda #$4e
  2519  aed0 60                 	rts
  2520  aed1 209eae             +	jsr markgeeof
  2521  aed4 9008               	bcc +
  2522  aed6 a5cc               	lda count
  2523  aed8 f003               	beq ++
  2524  aeda a94c00             	lda #$4c
  2525  aedd 60                 ++	rts
  2526  aede a9f0ae             +	lda #readloop
  2527  aee1 8520               	sta tryvec
  2528  aee3 20109e             	jsr trycall
  2529                          	!zone transout
  2530                          transout			; (A = the error) the transfer count into the table
  2531  aee6 48                 	pha
  2532  aee7 a5ca               	lda trans
  2533  aee9 a00700             	ldy #7
  2534  aeec 970c               	sta [parm],y
  2535  aeee 68                 	pla
  2536  aeef 60                 	rts
  2537                          	!zone readloop
  2538                          readloop
  2539  aef0 a5ca               	lda trans
  2540  aef2 c5cc               	cmp count
  2541  aef4 b03c               	bcs .done
  2542  aef6 209eae             	jsr markgeeof
  2543  aef9 b037               	bcs .done
  2544  aefb a553               	lda f_mark+1
  2545  aefd 4a                 	lsr
  2546  aefe 85b2               	sta fb
  2547  af00 64b4               	stz alloc_f
  2548  af02 2051ae             	jsr loaddata
  2549  af05 a552               	lda f_mark
  2550  af07 29ff01             	and #$01ff
  2551  af0a a8                 	tay
  2552  af0b e220               	+A8
  2553  af0d b756               	lda [f_iobuf],y
  2554  af0f a4ca               	ldy trans
  2555  af11 9714               	sta [ubuf],y
  2556  af13 85ce               	sta ch
  2557  af15 c220               	+A16
  2558  af17 e6ca               	inc trans
  2559  af19 e652               	inc f_mark
  2560  af1b d002               	bne +
  2561  af1d e654               	inc f_mark+2
  2562  af1f a544               +	lda f_nlm
  2563  af21 29ff00             	and #$00ff
  2564  af24 f0ca               	beq readloop
  2565  af26 e220               	+A8
  2566  af28 a5ce               	lda ch
  2567  af2a 2544               	and f_nlm
  2568  af2c c545               	cmp f_nlc
  2569  af2e c220               	+A16
  2570  af30 d0be               	bne readloop
  2571  af32 a90000             .done	lda #0
  2572  af35 60                 	rts
  2573                          
  2574                          	!zone c_write
  2575                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2576  af36 a90000             	lda #0			; +7 trans_count (r)
  2577  af39 a00700             	ldy #7
  2578  af3c 970c               	sta [parm],y
  2579  af3e 20e2aa             	jsr reffcb
  2580  af41 a00200             	ldy #2
  2581  af44 a21400             	ldx #ubuf
  2582  af47 20689e             	jsr getptr
  2583  af4a a00500             	ldy #5
  2584  af4d b70c               	lda [parm],y
  2585  af4f 85cc               	sta count
  2586  af51 64ca               	stz trans
  2587  af53 a543               	lda f_acc
  2588  af55 290200             	and #$0002
  2589  af58 d004               	bne +
  2590  af5a a94e00             	lda #$4e
  2591  af5d 60                 	rts
  2592  af5e a969af             +	lda #writeloop
  2593  af61 8520               	sta tryvec
  2594  af63 20109e             	jsr trycall
  2595  af66 4ce6ae             	jmp transout
  2596                          	!zone writeloop
  2597                          writeloop
  2598  af69 a5ca               	lda trans
  2599  af6b c5cc               	cmp count
  2600  af6d b061               	bcs .done
  2601  af6f a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2602  af71 c9ff00             	cmp #$00ff
  2603  af74 d00b               	bne +
  2604  af76 a552               	lda f_mark
  2605  af78 c9ffff             	cmp #$ffff
  2606  af7b d004               	bne +
  2607  af7d a94d00             	lda #$4d
  2608  af80 60                 	rts
  2609  af81 a553               +	lda f_mark+1
  2610  af83 4a                 	lsr
  2611  af84 85b2               	sta fb
  2612  af86 a90100             	lda #1
  2613  af89 85b4               	sta alloc_f
  2614  af8b 2051ae             	jsr loaddata
  2615  af8e a4ca               	ldy trans
  2616  af90 e220               	+A8
  2617  af92 b714               	lda [ubuf],y
  2618  af94 85ce               	sta ch
  2619  af96 c220               	+A16
  2620  af98 a552               	lda f_mark
  2621  af9a 29ff01             	and #$01ff
  2622  af9d a8                 	tay
  2623  af9e e220               	+A8
  2624  afa0 a5ce               	lda ch
  2625  afa2 9756               	sta [f_iobuf],y
  2626  afa4 c220               	+A16
  2627  afa6 a90100             	lda #$01
  2628  afa9 20119f             	jsr dirtyor
  2629  afac e6ca               	inc trans
  2630  afae e652               	inc f_mark
  2631  afb0 d002               	bne +
  2632  afb2 e654               	inc f_mark+2
  2633  afb4 a550               +	lda f_eof+2		; past the end: the end moves
  2634  afb6 c554               	cmp f_mark+2
  2635  afb8 d004               	bne +
  2636  afba a54e               	lda f_eof
  2637  afbc c552               	cmp f_mark
  2638  afbe b0a9               +	bcs writeloop
  2639  afc0 a552               	lda f_mark
  2640  afc2 854e               	sta f_eof
  2641  afc4 a554               	lda f_mark+2
  2642  afc6 8550               	sta f_eof+2
  2643  afc8 a90400             	lda #$04
  2644  afcb 20119f             	jsr dirtyor
  2645  afce 8099               	bra writeloop
  2646  afd0 a5cc               .done	lda count
  2647  afd2 f006               	beq +
  2648  afd4 a90400             	lda #$04		; (the modification date)
  2649  afd7 20119f             	jsr dirtyor
  2650  afda a90000             +	lda #0
  2651  afdd 60                 	rts
  2652                          
  2653                          	!zone c_flush
  2654                          c_flush				; $CD: +1 ref_num (0 = all)
  2655  afde a00100             	ldy #1
  2656  afe1 b70c               	lda [parm],y
  2657  afe3 29ff00             	and #$00ff
  2658  afe6 d032               	bne .one
  2659  afe8 a20000             	ldx #0
  2660  afeb 86c2               .all	stx v5
  2661  afed bd0019             	lda FCBT,x
  2662  aff0 29ff00             	and #$00ff
  2663  aff3 f015               	beq .next
  2664  aff5 8a                 	txa
  2665  aff6 4a                 	lsr
  2666  aff7 4a                 	lsr
  2667  aff8 4a                 	lsr
  2668  aff9 4a                 	lsr
  2669  affa 4a                 	lsr
  2670  affb 1a                 	inc
  2671  affc 2095aa             	jsr getfcb
  2672  afff 20faab             	jsr flushfcb
  2673  b002 20cdaa             	jsr putfcb
  2674  b005 a9ffff             	lda #$ffff
  2675  b008 8502               	sta curfcb
  2676  b00a a5c2               .next	lda v5
  2677  b00c 18                 	clc
  2678  b00d 692000             	adc #32
  2679  b010 aa                 	tax
  2680  b011 e00001             	cpx #256
  2681  b014 d0d5               	bne .all
  2682  b016 a90000             	lda #0
  2683  b019 60                 	rts
  2684  b01a 2095aa             .one	jsr getfcb
  2685  b01d b004               	bcs +
  2686  b01f a94300             	lda #$43
  2687  b022 60                 	rts
  2688  b023 4cfaab             +	jmp flushfcb
  2689                          
  2690                          	!zone c_close
  2691                          c_close				; $CC: +1 ref_num (0 = all)
  2692  b026 a00100             	ldy #1
  2693  b029 b70c               	lda [parm],y
  2694  b02b 29ff00             	and #$00ff
  2695  b02e d044               	bne .one
  2696  b030 64c4               	stz v6			; err
  2697  b032 a20000             	ldx #0
  2698  b035 86c2               .all	stx v5
  2699  b037 bd0019             	lda FCBT,x
  2700  b03a 29ff00             	and #$00ff
  2701  b03d f026               	beq .next
  2702  b03f 8a                 	txa
  2703  b040 4a                 	lsr
  2704  b041 4a                 	lsr
  2705  b042 4a                 	lsr
  2706  b043 4a                 	lsr
  2707  b044 4a                 	lsr
  2708  b045 1a                 	inc
  2709  b046 2095aa             	jsr getfcb
  2710  b049 a9faab             	lda #flushfcb
  2711  b04c 8520               	sta tryvec
  2712  b04e 20109e             	jsr trycall
  2713  b051 a6c4               	ldx v6
  2714  b053 d002               	bne +
  2715  b055 85c4               	sta v6
  2716  b057 e220               +	+A8
  2717  b059 6440               	stz f_used
  2718  b05b c220               	+A16
  2719  b05d 20cdaa             	jsr putfcb
  2720  b060 a9ffff             	lda #$ffff
  2721  b063 8502               	sta curfcb
  2722  b065 a5c2               .next	lda v5
  2723  b067 18                 	clc
  2724  b068 692000             	adc #32
  2725  b06b aa                 	tax
  2726  b06c e00001             	cpx #256
  2727  b06f d0c4               	bne .all
  2728  b071 a5c4               	lda v6
  2729  b073 60                 	rts
  2730  b074 2095aa             .one	jsr getfcb
  2731  b077 b004               	bcs +
  2732  b079 a94300             	lda #$43
  2733  b07c 60                 	rts
  2734  b07d e220               +	+A8
  2735  b07f 6440               	stz f_used		; (closed even if the flush fails)
  2736  b081 c220               	+A16
  2737  b083 4cfaab             	jmp flushfcb
  2738                          
  2739                          	!zone c_setmark
  2740                          c_setmark			; $CE: +1 ref_num, +2 position
  2741  b086 20e2aa             	jsr reffcb
  2742  b089 20a8b0             	jsr parm24
  2743  b08c a550               	lda f_eof+2
  2744  b08e c5c8               	cmp v8
  2745  b090 d004               	bne +
  2746  b092 a54e               	lda f_eof
  2747  b094 c5c6               	cmp v7
  2748  b096 b004               +	bcs +
  2749  b098 a94d00             	lda #$4d
  2750  b09b 60                 	rts
  2751  b09c a5c6               +	lda v7
  2752  b09e 8552               	sta f_mark
  2753  b0a0 a5c8               	lda v8
  2754  b0a2 8554               	sta f_mark+2
  2755  b0a4 a90000             	lda #0
  2756  b0a7 60                 	rts
  2757                          
  2758                          	!zone parm24
  2759                          parm24				; v8:v7 = the 3 byte value at +2
  2760  b0a8 a00200             	ldy #2
  2761  b0ab b70c               	lda [parm],y
  2762  b0ad 85c6               	sta v7
  2763  b0af a00400             	ldy #4
  2764  b0b2 b70c               	lda [parm],y
  2765  b0b4 29ff00             	and #$00ff
  2766  b0b7 85c8               	sta v8
  2767  b0b9 60                 	rts
  2768                          
  2769                          	!zone out24
  2770                          out24				; the 3 byte value v8:v7 to +2
  2771  b0ba a5c6               	lda v7
  2772  b0bc a00200             	ldy #2
  2773  b0bf 970c               	sta [parm],y
  2774  b0c1 e220               	+A8
  2775  b0c3 a5c8               	lda v8
  2776  b0c5 a00400             	ldy #4
  2777  b0c8 970c               	sta [parm],y
  2778  b0ca c220               	+A16
  2779  b0cc a90000             	lda #0
  2780  b0cf 60                 	rts
  2781                          
  2782                          	!zone c_getmark
  2783                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2784  b0d0 20e2aa             	jsr reffcb
  2785  b0d3 a552               	lda f_mark
  2786  b0d5 85c6               	sta v7
  2787  b0d7 a554               	lda f_mark+2
  2788  b0d9 85c8               	sta v8
  2789  b0db 80dd               	bra out24
  2790                          
  2791                          	!zone c_geteof
  2792                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2793  b0dd 20e2aa             	jsr reffcb
  2794  b0e0 a54e               	lda f_eof
  2795  b0e2 85c6               	sta v7
  2796  b0e4 a550               	lda f_eof+2
  2797  b0e6 85c8               	sta v8
  2798  b0e8 80d0               	bra out24
  2799                          
  2800                          	!zone c_seteof
  2801                          c_seteof			; $D0: +1 ref_num, +2 eof
  2802  b0ea 20e2aa             	jsr reffcb
  2803  b0ed a543               	lda f_acc
  2804  b0ef 290200             	and #$0002
  2805  b0f2 d004               	bne +
  2806  b0f4 a94e00             	lda #$4e
  2807  b0f7 60                 	rts
  2808  b0f8 20a8b0             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  2809  b0fb a5c8               	lda v8
  2810  b0fd c550               	cmp f_eof+2
  2811  b0ff d004               	bne +
  2812  b101 a5c6               	lda v7
  2813  b103 c54e               	cmp f_eof
  2814  b105 9003               +	bcc +
  2815  b107 4c88b1             	jmp .set
  2816  b10a 20faab             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  2817  b10d a5c6               	lda v7			; always stays)
  2818  b10f 18                 	clc
  2819  b110 69ff01             	adc #511
  2820  b113 85d0               	sta dv0
  2821  b115 a5c8               	lda v8
  2822  b117 690000             	adc #0
  2823  b11a 85d2               	sta dv1
  2824  b11c 20239f             	jsr div512
  2825  b11f d003               	bne +
  2826  b121 a90100             	lda #1
  2827  b124 85b8               +	sta v0			; keep
  2828  b126 a54e               	lda f_eof
  2829  b128 18                 	clc
  2830  b129 69ff01             	adc #511
  2831  b12c 85d0               	sta dv0
  2832  b12e a550               	lda f_eof+2
  2833  b130 690000             	adc #0
  2834  b133 85d2               	sta dv1
  2835  b135 20239f             	jsr div512
  2836  b138 85ba               	sta v1			; have
  2837  b13a a5b8               	lda v0
  2838  b13c 85bc               	sta v2			; fb
  2839  b13e a5bc               .l	lda v2
  2840  b140 c5ba               	cmp v1
  2841  b142 b03a               	bcs .done
  2842  b144 85b2               	sta fb
  2843  b146 64b4               	stz alloc_f
  2844  b148 20eaac             	jsr mapblock
  2845  b14b a5b6               	lda mb
  2846  b14d f02b               	beq .next
  2847  b14f 2069a3             	jsr release
  2848  b152 a5bc               	lda v2
  2849  b154 29ff00             	and #$00ff
  2850  b157 18                 	clc
  2851  b158 690002             	adc #512
  2852  b15b a8                 	tay
  2853  b15c e220               	+A8
  2854  b15e a900               	lda #0
  2855  b160 9756               	sta [f_iobuf],y
  2856  b162 c220               	+A16
  2857  b164 98                 	tya
  2858  b165 18                 	clc
  2859  b166 690001             	adc #256
  2860  b169 a8                 	tay
  2861  b16a e220               	+A8
  2862  b16c a900               	lda #0
  2863  b16e 9756               	sta [f_iobuf],y
  2864  b170 c220               	+A16
  2865  b172 a90200             	lda #$02
  2866  b175 20119f             	jsr dirtyor
  2867  b178 c64a               	dec f_bused
  2868  b17a e6bc               .next	inc v2
  2869  b17c 80c0               	bra .l
  2870  b17e 20faab             .done	jsr flushfcb
  2871  b181 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  2872  b184 855a               	sta f_datafb
  2873  b186 645c               	stz f_datablk
  2874  b188 a5c6               .set	lda v7
  2875  b18a 854e               	sta f_eof
  2876  b18c a5c8               	lda v8
  2877  b18e 8550               	sta f_eof+2
  2878  b190 a554               	lda f_mark+2		; mark > eof: mark = eof
  2879  b192 c5c8               	cmp v8
  2880  b194 d004               	bne +
  2881  b196 a552               	lda f_mark
  2882  b198 c5c6               	cmp v7
  2883  b19a f00a               +	beq +
  2884  b19c 9008               	bcc +
  2885  b19e a5c6               	lda v7
  2886  b1a0 8552               	sta f_mark
  2887  b1a2 a5c8               	lda v8
  2888  b1a4 8554               	sta f_mark+2
  2889  b1a6 a90400             +	lda #$04
  2890  b1a9 20119f             	jsr dirtyor
  2891  b1ac a90000             	lda #0
  2892  b1af 60                 	rts
  2893                          
  2894                          	!zone c_setbuf
  2895                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  2896  b1b0 20e2aa             	jsr reffcb
  2897  b1b3 a00200             	ldy #2
  2898  b1b6 a21400             	ldx #ubuf
  2899  b1b9 20689e             	jsr getptr
  2900  b1bc a00000             	ldy #0
  2901  b1bf b756               -	lda [f_iobuf],y
  2902  b1c1 9714               	sta [ubuf],y
  2903  b1c3 c8                 	iny
  2904  b1c4 c8                 	iny
  2905  b1c5 c00004             	cpy #1024
  2906  b1c8 d0f5               	bne -
  2907  b1ca a514               	lda ubuf
  2908  b1cc 8556               	sta f_iobuf
  2909  b1ce a516               	lda ubuf+2
  2910  b1d0 8558               	sta f_iobuf+2
  2911  b1d2 a90000             	lda #0
  2912  b1d5 60                 	rts
  2913                          
  2914                          	!zone c_getbuf
  2915                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  2916  b1d6 20e2aa             	jsr reffcb
  2917  b1d9 a556               	lda f_iobuf
  2918  b1db 85c6               	sta v7
  2919  b1dd a558               	lda f_iobuf+2
  2920  b1df 85c8               	sta v8
  2921  b1e1 4cbab0             	jmp out24
  2922                          
  2923                          	!zone core_end
  2924                          core_end
