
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
   188  9f00 08                 	php			; the caller's P
   189  9f01 18                 	clc
   190  9f02 fb                 	xce			; native; C = the caller's E
   191  9f03 08                 	php			; (P with C = E, and the caller's widths)
   192  9f04 c238               	rep #$38		; 16 bit A/X/Y, binary arithmetic (the caller's D flag comes
   193                          	!al			; back with its P)
   194                          	!rl
   195  9f06 da                 	phx
   196  9f07 5a                 	phy
   197  9f08 0b                 	phd
   198  9f09 8b                 	phb
   199                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   200  9f0a a90011             	lda #MLIDP
   201  9f0d 5b                 	tcd
   202  9f0e f40000             	pea $0000
   203  9f11 ab                 	plb
   204  9f12 ab                 	plb
   205  9f13 a5fe               	lda mlimagic
   206  9f15 c9a7d5             	cmp #MAGIC
   207  9f18 f003               	beq +
   208  9f1a 20ad9f             	jsr mliinit
   209  9f1d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   210  9f1f 8508               	sta ret
   211  9f21 a30c               	lda 12,s
   212  9f23 29ff00             	and #$00ff
   213  9f26 850a               	sta ret+2
   214  9f28 a30a               	lda 10,s
   215  9f2a 18                 	clc
   216  9f2b 690400             	adc #4			; return past them
   217  9f2e 830a               	sta 10,s
   218  9f30 a00100             	ldy #1
   219  9f33 b708               	lda [ret],y
   220  9f35 29ff00             	and #$00ff
   221  9f38 8506               	sta callno
   222  9f3a c8                 	iny
   223  9f3b b708               	lda [ret],y
   224  9f3d 850c               	sta parm
   225  9f3f a00400             	ldy #4
   226  9f42 b708               	lda [ret],y
   227  9f44 29ff00             	and #$00ff
   228  9f47 850e               	sta parm+2
   229  9f49 a9ffff             	lda #$ffff
   230  9f4c 8502               	sta curfcb
   231  9f4e a506               	lda callno
   232  9f50 38                 	sec
   233  9f51 e9c000             	sbc #$c0
   234  9f54 9021               	bcc .badcall
   235  9f56 c91400             	cmp #$14
   236  9f59 b01c               	bcs .badcall
   237  9f5b aa                 	tax
   238  9f5c e220               	+A8
   239  9f5e a70c               	lda [parm]		; the parameter count
   240  9f60 df54a01d           	cmp+3 CBL+pcounts,x
   241  9f64 c220               	+A16
   242  9f66 d014               	bne .badcount
   243  9f68 8a                 	txa
   244  9f69 0a                 	asl
   245  9f6a aa                 	tax
   246  9f6b f47e9f             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   247  9f6e 3b                 	tsc
   248  9f6f 8500               	sta savesp
   249  9f71 fc2ca0             	jsr (calltab,x)		; A = the error
   250  9f74 7a                 	ply			; (the catch frame)
   251  9f75 8008               	bra mli_done
   252                          .badcall
   253  9f77 a90100             	lda #$01
   254  9f7a 8003               	bra mli_done
   255                          .badcount
   256  9f7c a90400             	lda #$04
   257                          
   258                          	!zone mli_done
   259                          mli_done			; A = the error
   260  9f7f c230               	+AXY16
   261  9f81 29ff00             	and #$00ff
   262  9f84 8504               	sta errw
   263  9f86 a602               	ldx curfcb		; an FCB that was being worked on goes back
   264  9f88 3003               	bmi +
   265  9f8a 2025ae             	jsr putfcb
   266  9f8d e220               +	+A8			; the caller's P: carry set and Z clear on an error, else
   267  9f8f a309               	lda 9,s			; carry clear and Z set; N clear
   268  9f91 297c               	and #$7c
   269  9f93 a604               	ldx errw
   270  9f95 d004               	bne +
   271  9f97 0902               	ora #$02
   272  9f99 8002               	bra ++
   273  9f9b 0901               +	ora #$01
   274  9f9d 8309               ++	sta 9,s
   275  9f9f c220               	+A16
   276  9fa1 ab                 	plb
   277  9fa2 2b                 	pld
   278  9fa3 7a                 	ply
   279  9fa4 fa                 	plx
   280  9fa5 28                 	plp			; the caller's widths,
   281  9fa6 fb                 	xce			; and mode
   282  9fa7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   283  9fab 28                 	plp
   284  9fac 6b                 	rtl
   285                          
   286                          	!zone mliinit
   287                          mliinit				; the first call since power on or reset: nothing open, no prefix
   288  9fad a2fe00             	ldx #254
   289  9fb0 9e0019             -	stz FCBT,x
   290  9fb3 ca                 	dex
   291  9fb4 ca                 	dex
   292  9fb5 10f9               	bpl -
   293  9fb7 a9a7d5             	lda #MAGIC
   294  9fba 85fe               	sta mlimagic
   295                          	; (falls into bootprefix)
   296                          
   297                          	!zone bootprefix
   298                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   299  9fbc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   300  9fbf 643c               	stz t4
   301  9fc1 a53c               .d	lda t4
   302  9fc3 8518               	sta io_dev
   303  9fc5 a90200             	lda #2
   304  9fc8 2010a2             	jsr rd_blk_nt
   305  9fcb d008               	bne .next
   306  9fcd a90013             	lda #BLK
   307  9fd0 201ca3             	jsr isvolhdr
   308  9fd3 b00a               	bcs .found
   309  9fd5 e63c               .next	inc t4
   310  9fd7 a53c               	lda t4
   311  9fd9 c91000             	cmp #16
   312  9fdc d0e3               	bne .d
   313  9fde 60                 	rts
   314  9fdf e230               .found	+AXY8			; (ep: the header)
   315  9fe1 b222               	lda (ep)
   316  9fe3 290f               	and #$0f
   317  9fe5 aa                 	tax
   318  9fe6 e8                 	inx
   319  9fe7 e8                 	inx
   320  9fe8 8e001a             	stx PREFIX
   321  9feb a92f               	lda #'/'
   322  9fed 8d011a             	sta PREFIX+1
   323  9ff0 9d001a             	sta PREFIX,x
   324  9ff3 a001               	ldy #1
   325  9ff5 98                 -	tya
   326  9ff6 1a                 	inc
   327  9ff7 cd001a             	cmp PREFIX
   328  9ffa f008               	beq +
   329  9ffc b122               	lda (ep),y
   330  9ffe 99011a             	sta PREFIX+1,y
   331  a001 c8                 	iny
   332  a002 80f1               	bra -
   333  a004 c230               +	+AXY16
   334  a006 60                 	rts
   335                          
   336                          	!zone throw
   337                          throw				; A = the error: back to the innermost catch (with A = the error)
   338  a007 c230               	+AXY16
   339  a009 29ff00             	and #$00ff
   340  a00c a600               	ldx savesp
   341  a00e 9a                 	txs
   342  a00f 60                 	rts
   343                          
   344                          	!zone trycall
   345                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   346  a010 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   347  a012 48                 	pha
   348  a013 f422a0             	pea .caught-1
   349  a016 3b                 	tsc
   350  a017 8500               	sta savesp
   351  a019 2029a0             	jsr .go
   352  a01c aa                 	tax
   353  a01d 68                 	pla			; (the catch frame)
   354  a01e 68                 	pla
   355  a01f 8500               	sta savesp
   356  a021 8a                 	txa
   357  a022 60                 	rts
   358                          .caught
   359  a023 aa                 	tax
   360  a024 68                 	pla
   361  a025 8500               	sta savesp
   362  a027 8a                 	txa
   363  a028 60                 	rts
   364                          .go
   365  a029 6c2011             	jmp (DPB+tryvec)
   366                          
   367                          	!zone calltab
   368                          calltab
   369  a02c 3aa72aa99ca908ac...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   370  a03a c5ad4bae44af3db2...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   371  a04a 64b47eb471b444b5...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   372                          	!zone pcounts
   373                          pcounts
   374  a054 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   375                          
   376                          ; ---------------------------------------------------------------- little helpers
   377                          
   378                          	!zone getptr
   379                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   380  a068 b70c               	lda [parm],y		; the 3 byte pointer there into it
   381  a06a 9500               	sta 0,x
   382  a06c c8                 	iny
   383  a06d c8                 	iny
   384  a06e b70c               	lda [parm],y
   385  a070 29ff00             	and #$00ff
   386  a073 9502               	sta 2,x
   387  a075 60                 	rts
   388                          
   389                          	!zone entoff
   390  a076 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   391                          	!zone bitmask
   392  a090 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   393                          
   394                          	!zone setep
   395                          setep				; ep = entry X (1-13) of the block at A (entry())
   396  a098 853e               	sta t5
   397  a09a 8a                 	txa
   398  a09b 0a                 	asl
   399  a09c aa                 	tax
   400  a09d bf74a01d           	lda CBL+entoff-2,x
   401  a0a1 18                 	clc
   402  a0a2 653e               	adc t5
   403  a0a4 8522               	sta ep
   404  a0a6 60                 	rts
   405                          
   406                          	!zone copyent
   407                          copyent				; ENT = the entry at ep
   408  a0a7 e220               	+A8
   409  a0a9 a00000             	ldy #0
   410  a0ac b122               -	lda (ep),y
   411  a0ae 99cc1a             	sta ENT,y
   412  a0b1 c8                 	iny
   413  a0b2 c02700             	cpy #39
   414  a0b5 d0f5               	bne -
   415  a0b7 c220               	+A16
   416  a0b9 60                 	rts
   417                          
   418                          	!zone zent
   419                          zent				; zero the entry at ep
   420  a0ba e220               	+A8
   421  a0bc a900               	lda #0
   422  a0be a02600             	ldy #38
   423  a0c1 9122               -	sta (ep),y
   424  a0c3 88                 	dey
   425  a0c4 10fb               	bpl -
   426  a0c6 c220               	+A16
   427  a0c8 60                 	rts
   428                          
   429                          	!zone clrname
   430                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   431  a0c9 e220               	+A8
   432  a0cb a900               	lda #0
   433  a0cd a00f00             	ldy #15
   434  a0d0 9122               -	sta (ep),y
   435  a0d2 88                 	dey
   436  a0d3 d0fb               	bne -
   437  a0d5 c220               	+A16
   438  a0d7 60                 	rts
   439                          
   440                          	!zone putname
   441                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   442  a0d8 e220               	+A8
   443  a0da b500               	lda 0,x
   444  a0dc f00f               	beq +
   445  a0de 8534               	sta t0
   446  a0e0 a00100             	ldy #1
   447  a0e3 b501               -	lda 1,x
   448  a0e5 9122               	sta (ep),y
   449  a0e7 e8                 	inx
   450  a0e8 c8                 	iny
   451  a0e9 c634               	dec t0
   452  a0eb d0f6               	bne -
   453  a0ed c220               +	+A16
   454  a0ef 60                 	rts
   455                          
   456                          	!zone putwhen
   457                          putwhen				; when (date, time) into the entry at ep, +Y
   458  a0f0 a5a0               	lda when
   459  a0f2 9122               	sta (ep),y
   460  a0f4 c8                 	iny
   461  a0f5 c8                 	iny
   462  a0f6 a5a2               	lda when+2
   463  a0f8 9122               	sta (ep),y
   464  a0fa 60                 	rts
   465                          
   466                          	!zone zblk
   467                          zblk				; zero BLK / BLK2
   468  a0fb a2fe01             	ldx #510
   469  a0fe 9e0013             -	stz BLK,x
   470  a101 ca                 	dex
   471  a102 ca                 	dex
   472  a103 10f9               	bpl -
   473  a105 60                 	rts
   474                          	!zone zblk2
   475                          zblk2
   476  a106 a2fe01             	ldx #510
   477  a109 9e0015             -	stz BLK2,x
   478  a10c ca                 	dex
   479  a10d ca                 	dex
   480  a10e 10f9               	bpl -
   481  a110 60                 	rts
   482                          
   483                          	!zone dirtyor
   484                          dirtyor				; f_dirty |= A
   485  a111 e220               	+A8
   486  a113 0546               	ora f_dirty
   487  a115 8546               	sta f_dirty
   488  a117 c220               	+A16
   489  a119 60                 	rts
   490                          	!zone dirtyand
   491                          dirtyand			; f_dirty &= A
   492  a11a e220               	+A8
   493  a11c 2546               	and f_dirty
   494  a11e 8546               	sta f_dirty
   495  a120 c220               	+A16
   496  a122 60                 	rts
   497                          
   498                          	!zone div512
   499                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   500  a123 a5d2               	lda dv1
   501  a125 0a                 	asl
   502  a126 0a                 	asl
   503  a127 0a                 	asl
   504  a128 0a                 	asl
   505  a129 0a                 	asl
   506  a12a 0a                 	asl
   507  a12b 0a                 	asl
   508  a12c 85d2               	sta dv1
   509  a12e a5d0               	lda dv0
   510  a130 eb                 	xba
   511  a131 29ff00             	and #$00ff
   512  a134 4a                 	lsr
   513  a135 05d2               	ora dv1
   514  a137 60                 	rts
   515                          
   516                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   517                          ; day, hour << 8 | minute)
   518                          	!zone stamp
   519                          stamp
   520  a138 e220               	+A8
   521  a13a 8fb2fc1b           	sta IOC_UPDATE
   522  a13e c220               	+A16
   523  a140 afaffc1b           	lda IOC_YEAR
   524  a144 c96400             -	cmp #100
   525  a147 9005               	bcc +
   526  a149 e96400             	sbc #100
   527  a14c 80f6               	bra -
   528  a14e eb                 +	xba
   529  a14f 2900ff             	and #$ff00
   530  a152 0a                 	asl
   531  a153 85d4               	sta s0
   532  a155 afadfc1b           	lda IOC_MONTH
   533  a159 29ff00             	and #$00ff
   534  a15c 1a                 	inc
   535  a15d 0a                 	asl
   536  a15e 0a                 	asl
   537  a15f 0a                 	asl
   538  a160 0a                 	asl
   539  a161 0a                 	asl
   540  a162 05d4               	ora s0
   541  a164 85d4               	sta s0
   542  a166 afaefc1b           	lda IOC_DOM
   543  a16a 29ff00             	and #$00ff
   544  a16d 05d4               	ora s0
   545  a16f 85a0               	sta when
   546  a171 afaafc1b           	lda IOC_HOUR		; hour, then minute
   547  a175 eb                 	xba
   548  a176 85a2               	sta when+2
   549  a178 60                 	rts
   550                          
   551                          ; ---------------------------------------------------------------- block I/O
   552                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   553                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27 ($27 and
   554                          ; $2B, write protected, stay)
   555                          
   556                          	!as
   557                          	!zone blkset
   558                          blkset				; (8 bit A)
   559  a179 a518               	lda io_dev
   560  a17b 8f92fc1b           	sta IOB_DEVICE
   561  a17f a51a               	lda io_blk
   562  a181 8f93fc1b           	sta IOB_BLOCK
   563  a185 a51b               	lda io_blk+1
   564  a187 8f94fc1b           	sta IOB_BLOCK+1
   565  a18b a51c               	lda io_buf
   566  a18d 8f95fc1b           	sta IOB_ADDRESS
   567  a191 a51d               	lda io_buf+1
   568  a193 8f96fc1b           	sta IOB_ADDRESS+1
   569  a197 a51e               	lda io_buf+2
   570  a199 8f97fc1b           	sta IOB_ADDRESS+2
   571  a19d a900               	lda #0
   572  a19f 8f98fc1b           	sta IOB_ADDRESS+3
   573  a1a3 60                 	rts
   574                          	!zone blkread
   575                          blkread
   576  a1a4 e220               	+A8
   577  a1a6 2079a1             	jsr blkset
   578  a1a9 8f90fc1b           	sta IOB_READ
   579  a1ad 8009               	bra blkerr
   580                          	!zone blkwrite
   581                          blkwrite
   582  a1af e220               	+A8
   583  a1b1 2079a1             	jsr blkset
   584  a1b4 8f91fc1b           	sta IOB_WRITE
   585                          	!zone blkerr
   586                          blkerr
   587  a1b8 af99fc1b           	lda IOB_ERROR
   588  a1bc f00e               	beq ++
   589  a1be c9e9               	cmp #$e9
   590  a1c0 d004               	bne +
   591  a1c2 a928               	lda #$28
   592  a1c4 8006               	bra ++
   593  a1c6 c9ea               +	cmp #$ea
   594  a1c8 d002               	bne ++
   595  a1ca a927               	lda #$27
   596  a1cc c220               ++	+A16
   597  a1ce 29ff00             	and #$00ff
   598  a1d1 60                 	rts
   599                          
   600                          	!zone rdb
   601  a1d2 20a4a1             rdb	jsr blkread
   602  a1d5 f0034c07a0         	+THROWNZ
   603  a1da 60                 	rts
   604                          	!zone wrb
   605  a1db 20afa1             wrb	jsr blkwrite
   606  a1de f0034c07a0         	+THROWNZ
   607  a1e3 60                 	rts
   608                          
   609                          	!zone bufblk
   610                          bufblk				; io_blk = A, io_buf = BLK
   611  a1e4 a20013             	ldx #BLK
   612                          	!zone bufx
   613  a1e7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   614  a1e9 861c               	stx io_buf
   615  a1eb 641e               	stz io_buf+2
   616  a1ed 60                 	rts
   617                          
   618                          	!zone rd_blk
   619  a1ee 20e4a1             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   620  a1f1 80df               	bra rdb
   621                          	!zone wr_blk
   622  a1f3 20e4a1             wr_blk	jsr bufblk
   623  a1f6 80e3               	bra wrb
   624                          	!zone rd_blk2
   625  a1f8 a20015             rd_blk2	ldx #BLK2
   626  a1fb 20e7a1             	jsr bufx
   627  a1fe 80d2               	bra rdb
   628                          	!zone wr_blk2
   629  a200 a20015             wr_blk2	ldx #BLK2
   630  a203 20e7a1             	jsr bufx
   631  a206 80d3               	bra wrb
   632                          	!zone rd_vblk
   633  a208 a20017             rd_vblk	ldx #VBLK
   634  a20b 20e7a1             	jsr bufx
   635  a20e 80c2               	bra rdb
   636                          	!zone rd_blk_nt
   637                          rd_blk_nt			; (A = the error, not thrown)
   638  a210 20e4a1             	jsr bufblk
   639  a213 4ca4a1             	jmp blkread
   640                          
   641                          ; ---------------------------------------------------------------- paths
   642                          
   643                          	!zone goodname
   644                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   645                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   646                          	!rs
   647  a216 a560               	lda name
   648  a218 f029               	beq .no
   649  a21a c910               	cmp #16
   650  a21c b025               	bcs .no
   651  a21e a201               	ldx #1
   652  a220 b560               .l	lda name,x
   653  a222 c941               	cmp #'A'
   654  a224 9004               	bcc .nl
   655  a226 c95b               	cmp #'Z'+1
   656  a228 9010               	bcc .next
   657  a22a e001               .nl	cpx #1
   658  a22c f015               	beq .no
   659  a22e c92e               	cmp #'.'
   660  a230 f008               	beq .next
   661  a232 c930               	cmp #'0'
   662  a234 900d               	bcc .no
   663  a236 c93a               	cmp #'9'+1
   664  a238 b009               	bcs .no
   665  a23a e460               .next	cpx name
   666  a23c f003               	beq .yes
   667  a23e e8                 	inx
   668  a23f 80df               	bra .l
   669  a241 38                 .yes	sec
   670  a242 60                 	rts
   671  a243 18                 .no	clc
   672  a244 60                 	rts
   673                          	!al
   674                          	!rl
   675                          
   676                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   677                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   678                          	!zone fullpath
   679                          fullpath
   680  a245 e230               	+AXY8
   681  a247 a710               	lda [pp]
   682  a249 f004               	beq .bad1
   683  a24b c941               	cmp #65
   684  a24d 9003               	bcc +
   685  a24f 4ce1a2             .bad1	jmp .bad
   686  a252 8534               +	sta t0			; n
   687  a254 a200               	ldx #0			; len
   688  a256 a001               	ldy #1
   689  a258 b710               	lda [pp],y
   690  a25a c92f               	cmp #'/'
   691  a25c f014               	beq .copy
   692  a25e ae001a             	ldx PREFIX
   693  a261 f07e               	beq .bad
   694  a263 a000               	ldy #0
   695  a265 b9011a             -	lda PREFIX+1,y
   696  a268 99451a             	sta PATH+1,y
   697  a26b c8                 	iny
   698  a26c ca                 	dex
   699  a26d d0f6               	bne -
   700  a26f ae001a             	ldx PREFIX
   701  a272 8a                 .copy	txa
   702  a273 18                 	clc
   703  a274 6534               	adc t0
   704  a276 c941               	cmp #65
   705  a278 b067               	bcs .bad
   706  a27a a001               	ldy #1
   707  a27c b710               -	lda [pp],y
   708  a27e 297f               	and #$7f
   709  a280 c961               	cmp #'a'
   710  a282 9006               	bcc +
   711  a284 c97b               	cmp #'z'+1
   712  a286 b002               	bcs +
   713  a288 e91f               	sbc #$1f		; (carry clear: - $20)
   714  a28a e8                 +	inx
   715  a28b 9d441a             	sta PATH,x
   716  a28e 98                 	tya
   717  a28f c8                 	iny
   718  a290 c534               	cmp t0
   719  a292 d0e8               	bne -
   720  a294 e002               	cpx #2			; a final / is allowed
   721  a296 9008               	bcc +
   722  a298 bd441a             	lda PATH,x
   723  a29b c92f               	cmp #'/'
   724  a29d d001               	bne +
   725  a29f ca                 	dex
   726  a2a0 8e441a             +	stx PATH
   727                          	; check the names: /NAME/NAME...
   728  a2a3 a201               	ldx #1
   729  a2a5 8a                 .name	txa
   730  a2a6 cd441a             	cmp PATH
   731  a2a9 f002               	beq +
   732  a2ab b031               	bcs .ok
   733  a2ad bd441a             +	lda PATH,x
   734  a2b0 c92f               	cmp #'/'
   735  a2b2 d02d               	bne .bad
   736  a2b4 e8                 	inx
   737  a2b5 a000               	ldy #0
   738  a2b7 8a                 .ch	txa
   739  a2b8 cd441a             	cmp PATH
   740  a2bb f002               	beq +
   741  a2bd b012               	bcs .end
   742  a2bf bd441a             +	lda PATH,x
   743  a2c2 c92f               	cmp #'/'
   744  a2c4 f00b               	beq .end
   745  a2c6 c00f               	cpy #15
   746  a2c8 f017               	beq .bad
   747  a2ca c8                 	iny
   748  a2cb 996011             	sta DPB+name,y
   749  a2ce e8                 	inx
   750  a2cf 80e6               	bra .ch
   751  a2d1 8460               .end	sty name
   752  a2d3 8636               	stx t1
   753  a2d5 2016a2             	jsr goodname
   754  a2d8 9007               	bcc .bad
   755  a2da a636               	ldx t1
   756  a2dc 80c7               	bra .name
   757  a2de c230               .ok	+AXY16
   758  a2e0 60                 	rts
   759  a2e1 c230               .bad	+AXY16
   760  a2e3 a94000             	lda #$40
   761  a2e6 4c07a0             	jmp throw
   762                          
   763                          	!zone nextname
   764                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   765                          	!as			; clear at the end. 8 bit A, X, Y
   766                          	!rs
   767  a2e9 a624               	ldx pos
   768  a2eb 8a                 	txa
   769  a2ec cd441a             	cmp PATH
   770  a2ef f002               	beq +
   771  a2f1 b01f               	bcs .none
   772  a2f3 e8                 +	inx
   773  a2f4 a000               	ldy #0
   774  a2f6 8a                 .l	txa
   775  a2f7 cd441a             	cmp PATH
   776  a2fa f002               	beq +
   777  a2fc b00e               	bcs .end
   778  a2fe bd441a             +	lda PATH,x
   779  a301 c92f               	cmp #'/'
   780  a303 f007               	beq .end
   781  a305 c8                 	iny
   782  a306 996011             	sta DPB+name,y
   783  a309 e8                 	inx
   784  a30a 80ea               	bra .l
   785  a30c 8460               .end	sty name
   786  a30e 8624               	stx pos
   787  a310 38                 	sec
   788  a311 60                 	rts
   789  a312 18                 .none	clc
   790  a313 60                 	rts
   791                          	!al
   792                          	!rl
   793                          
   794                          	!zone nextname16
   795                          nextname16			; nextname from 16 bit code (carry as it says)
   796  a314 e230               	+AXY8
   797  a316 20e9a2             	jsr nextname
   798  a319 c230               	+AXY16
   799  a31b 60                 	rts
   800                          
   801                          	!zone isvolhdr
   802                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   803  a31c 8522               	sta ep
   804  a31e b222               	lda (ep)		; no previous block
   805  a320 d02e               	bne .no
   806  a322 a522               	lda ep
   807  a324 18                 	clc
   808  a325 690400             	adc #4
   809  a328 8522               	sta ep
   810  a32a e220               	+A8
   811  a32c b222               	lda (ep)
   812  a32e 29f0               	and #$f0
   813  a330 c9f0               	cmp #$f0
   814  a332 d01a               	bne .no8
   815  a334 b222               	lda (ep)
   816  a336 290f               	and #$0f
   817  a338 f014               	beq .no8
   818  a33a a01f00             	ldy #$1f
   819  a33d b122               	lda (ep),y
   820  a33f c927               	cmp #$27
   821  a341 d00b               	bne .no8
   822  a343 c8                 	iny
   823  a344 b122               	lda (ep),y
   824  a346 c90d               	cmp #$0d
   825  a348 d004               	bne .no8
   826  a34a c220               	+A16
   827  a34c 38                 	sec
   828  a34d 60                 	rts
   829  a34e c220               .no8	+A16
   830  a350 18                 .no	clc
   831  a351 60                 	rts
   832                          
   833                          	!zone samename
   834                          samename			; Z set if the entry at ep has the counted name name
   835  a352 e230               	+AXY8
   836  a354 b222               	lda (ep)
   837  a356 290f               	and #$0f
   838  a358 c560               	cmp name
   839  a35a d010               	bne .out
   840  a35c aa                 	tax
   841  a35d f00d               	beq .out
   842  a35f a001               	ldy #1
   843  a361 b122               -	lda (ep),y
   844  a363 d96011             	cmp DPB+name,y
   845  a366 d004               	bne .out
   846  a368 c8                 	iny
   847  a369 ca                 	dex
   848  a36a d0f5               	bne -
   849  a36c c230               .out	+AXY16			; (Z kept)
   850  a36e 60                 	rts
   851                          
   852                          	!zone findvol
   853                          findvol				; the device with the volume called name: carry set, A = it
   854  a36f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   855  a371 a53c               -	lda t4
   856  a373 8518               	sta io_dev
   857  a375 a90200             	lda #2
   858  a378 2010a2             	jsr rd_blk_nt
   859  a37b d016               	bne .next
   860  a37d a90013             	lda #BLK
   861  a380 201ca3             	jsr isvolhdr
   862  a383 900e               	bcc .next
   863  a385 a90013             	lda #BLK
   864  a388 a20100             	ldx #1
   865  a38b 2098a0             	jsr setep
   866  a38e 2052a3             	jsr samename
   867  a391 f00b               	beq .found
   868  a393 e63c               .next	inc t4
   869  a395 a53c               	lda t4
   870  a397 c91000             	cmp #16
   871  a39a d0d5               	bne -
   872  a39c 18                 	clc
   873  a39d 60                 	rts
   874  a39e a53c               .found	lda t4
   875  a3a0 38                 	sec
   876  a3a1 60                 	rts
   877                          
   878                          	!zone name2rname
   879                          name2rname
   880  a3a2 a20e00             	ldx #14
   881  a3a5 b560               -	lda name,x
   882  a3a7 9570               	sta rname,x
   883  a3a9 ca                 	dex
   884  a3aa ca                 	dex
   885  a3ab 10f8               	bpl -
   886  a3ad 60                 	rts
   887                          
   888                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   889                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   890                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   891                          ; E_VOLNF ($45). Block errors are thrown
   892                          	!zone dirok
   893                          dirok				; throws E_BADBLK ($5A) unless block A can be in a directory's
   894  a3ae c90200             	cmp #2			; chain: not a boot block, not past the end, not the bitmap
   895  a3b1 9015               	bcc .bad		; (vb_bm, vb_total: volinfo). keeps A
   896  a3b3 c528               	cmp vb_total
   897  a3b5 b011               	bcs .bad
   898  a3b7 48                 	pha
   899  a3b8 201ba5             	jsr nbitmap
   900  a3bb 853e               	sta t5
   901  a3bd a301               	lda 1,s
   902  a3bf 38                 	sec
   903  a3c0 e526               	sbc vb_bm
   904  a3c2 c53e               	cmp t5
   905  a3c4 68                 	pla			; (the carry stays)
   906  a3c5 9001               	bcc .bad
   907  a3c7 60                 	rts
   908  a3c8 a95a00             .bad	lda #$5a
   909  a3cb 4c07a0             	jmp throw
   910                          
   911                          	!zone dirread
   912                          dirread				; read block A of a directory's chain, which comes after block X
   913  a3ce 863c               	stx t4			; (0: the key block), into BLK. Throws E_BADBLK ($5A) for a
   914  a3d0 20aea3             	jsr dirok		; damaged chain: a block that can't be a directory's, or one
   915  a3d3 20eea1             	jsr rd_blk		; whose previous pointer isn't X (so a loop is caught at once)
   916  a3d6 ad0013             	lda BLK
   917  a3d9 c53c               	cmp t4
   918  a3db d001               	bne .bad
   919  a3dd 60                 	rts
   920  a3de a95a00             .bad	lda #$5a
   921  a3e1 4c07a0             	jmp throw
   922                          
   923                          	!zone lookup
   924                          lookup
   925  a3e4 642a               	stz r_dev
   926  a3e6 642c               	stz r_isvol
   927  a3e8 642e               	stz r_dirkey
   928  a3ea 6430               	stz r_block
   929  a3ec 6432               	stz r_entno
   930  a3ee e230               	+AXY8
   931  a3f0 a901               	lda #1
   932  a3f2 8524               	sta pos
   933  a3f4 20e9a2             	jsr nextname
   934  a3f7 c230               	+AXY16
   935  a3f9 206fa3             	jsr findvol
   936  a3fc b004               	bcs +
   937  a3fe a94500             	lda #$45
   938  a401 60                 	rts
   939  a402 852a               +	sta r_dev
   940  a404 8518               	sta io_dev
   941  a406 20fca4             	jsr volinfo		; (vb_bm, vb_total: for the directory chains)
   942  a409 a90200             	lda #2
   943  a40c 852e               	sta r_dirkey
   944  a40e 20a2a3             	jsr name2rname
   945  a411 2014a3             	jsr nextname16
   946  a414 b012               	bcs .loop
   947  a416 e62c               	inc r_isvol
   948  a418 a90013             	lda #BLK
   949  a41b a20100             	ldx #1
   950  a41e 2098a0             	jsr setep
   951  a421 20a7a0             	jsr copyent
   952  a424 a90000             	lda #0
   953  a427 60                 	rts
   954  a428 20a2a3             .loop	jsr name2rname
   955  a42b 64ac               	stz w4			; the previous block
   956  a42d a52e               	lda r_dirkey		; search the directory r_dirkey for name
   957  a42f 85a4               	sta w0			; b
   958  a431 a90200             	lda #2
   959  a434 85a6               	sta w1			; e
   960  a436 64a8               	stz w2			; found
   961  a438 6430               	stz r_block
   962  a43a a5a4               .blk	lda w0
   963  a43c f051               	beq .after
   964  a43e a6ac               	ldx w4
   965  a440 20cea3             	jsr dirread
   966  a443 a5a6               .ent	lda w1
   967  a445 c90e00             	cmp #14
   968  a448 b035               	bcs .nextblk
   969  a44a a90013             	lda #BLK
   970  a44d a6a6               	ldx w1
   971  a44f 2098a0             	jsr setep
   972  a452 b222               	lda (ep)
   973  a454 29f000             	and #$00f0
   974  a457 d00e               	bne .used
   975  a459 a530               	lda r_block		; a deleted entry: the first free slot
   976  a45b d01e               	bne .cont
   977  a45d a5a4               	lda w0
   978  a45f 8530               	sta r_block
   979  a461 a5a6               	lda w1
   980  a463 8532               	sta r_entno
   981  a465 8014               	bra .cont
   982  a467 2052a3             .used	jsr samename
   983  a46a d00f               	bne .cont
   984  a46c a5a4               	lda w0
   985  a46e 8530               	sta r_block
   986  a470 a5a6               	lda w1
   987  a472 8532               	sta r_entno
   988  a474 20a7a0             	jsr copyent
   989  a477 e6a8               	inc w2
   990  a479 8014               	bra .after
   991  a47b e6a6               .cont	inc w1
   992  a47d 80c4               	bra .ent
   993                          .nextblk
   994  a47f a5a4               	lda w0
   995  a481 85ac               	sta w4
   996  a483 ad0213             	lda BLK+2
   997  a486 85a4               	sta w0
   998  a488 a90100             	lda #1
   999  a48b 85a6               	sta w1
  1000  a48d 80ab               	bra .blk
  1001  a48f 2014a3             .after	jsr nextname16
  1002  a492 a90000             	lda #0
  1003  a495 2a                 	rol
  1004  a496 85aa               	sta w3			; more
  1005  a498 a5a8               	lda w2
  1006  a49a d00c               	bne .found
  1007  a49c a5aa               	lda w3
  1008  a49e f004               	beq +
  1009  a4a0 a94400             	lda #$44
  1010  a4a3 60                 	rts
  1011  a4a4 a94600             +	lda #$46
  1012  a4a7 60                 	rts
  1013  a4a8 a5aa               .found	lda w3
  1014  a4aa d001               	bne +
  1015  a4ac 60                 	rts			; (A = 0)
  1016  a4ad adcc1a             +	lda ENT			; a file in the middle of the path?
  1017  a4b0 29f000             	and #$00f0
  1018  a4b3 c9d000             	cmp #$00d0
  1019  a4b6 f004               	beq +
  1020  a4b8 a94400             	lda #$44
  1021  a4bb 60                 	rts
  1022  a4bc addd1a             +	lda ENT+$11
  1023  a4bf 852e               	sta r_dirkey
  1024  a4c1 4c28a4             	jmp .loop
  1025                          
  1026                          	!zone isopen
  1027                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
  1028  a4c4 a20000             	ldx #0
  1029  a4c7 bd0019             .l	lda FCBT+F_USED,x
  1030  a4ca 29ff00             	and #$00ff
  1031  a4cd f021               	beq .next
  1032  a4cf bd0119             	lda FCBT+F_DEV,x
  1033  a4d2 29ff00             	and #$00ff
  1034  a4d5 c52a               	cmp r_dev
  1035  a4d7 d017               	bne .next
  1036  a4d9 bd0c19             	lda FCBT+F_DIRBLK,x
  1037  a4dc c530               	cmp r_block
  1038  a4de d010               	bne .next
  1039  a4e0 bd0719             	lda FCBT+F_ENTNO,x
  1040  a4e3 29ff00             	and #$00ff
  1041  a4e6 c532               	cmp r_entno
  1042  a4e8 d006               	bne .next
  1043  a4ea a95000             	lda #$50
  1044  a4ed 4c07a0             	jmp throw
  1045  a4f0 8a                 .next	txa
  1046  a4f1 18                 	clc
  1047  a4f2 692000             	adc #32
  1048  a4f5 aa                 	tax
  1049  a4f6 e00001             	cpx #256
  1050  a4f9 d0cc               	bne .l
  1051  a4fb 60                 	rts
  1052                          
  1053                          ; ---------------------------------------------------------------- the bitmap
  1054                          
  1055                          	!zone volinfo
  1056                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1057  a4fc a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1058  a4ff 2008a2             	jsr rd_vblk
  1059  a502 a90017             	lda #VBLK
  1060  a505 201ca3             	jsr isvolhdr
  1061  a508 b006               	bcs +
  1062  a50a a95200             	lda #$52
  1063  a50d 4c07a0             	jmp throw
  1064  a510 ad2717             +	lda VBLK+4+$23
  1065  a513 8526               	sta vb_bm
  1066  a515 ad2917             	lda VBLK+4+$25
  1067  a518 8528               	sta vb_total
  1068  a51a 60                 	rts
  1069                          
  1070                          	!zone nbitmap
  1071                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1072  a51b a528               	lda vb_total
  1073  a51d 18                 	clc
  1074  a51e 69ff0f             	adc #$0fff
  1075  a521 6a                 	ror
  1076  a522 4a                 	lsr
  1077  a523 4a                 	lsr
  1078  a524 4a                 	lsr
  1079  a525 4a                 	lsr
  1080  a526 4a                 	lsr
  1081  a527 4a                 	lsr
  1082  a528 4a                 	lsr
  1083  a529 4a                 	lsr
  1084  a52a 4a                 	lsr
  1085  a52b 4a                 	lsr
  1086  a52c 4a                 	lsr
  1087  a52d 60                 	rts
  1088                          
  1089                          	!zone alloc
  1090                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1091  a52e 20fca4             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1092  a531 201ba5             	jsr nbitmap
  1093  a534 853a               	sta t3
  1094  a536 643c               	stz t4			; k: the bitmap block
  1095  a538 a53c               .k	lda t4
  1096  a53a c53a               	cmp t3
  1097  a53c b074               	bcs .full
  1098  a53e 18                 	clc
  1099  a53f 6526               	adc vb_bm
  1100  a541 20f8a1             	jsr rd_blk2
  1101  a544 a00000             	ldy #0
  1102  a547 b90015             .i	lda BLK2,y
  1103  a54a 29ff00             	and #$00ff
  1104  a54d d00a               	bne .found
  1105  a54f c8                 	iny
  1106  a550 c00002             	cpy #512
  1107  a553 d0f2               	bne .i
  1108  a555 e63c               	inc t4
  1109  a557 80df               	bra .k
  1110  a559 a20000             .found	ldx #0			; the first free block in this byte
  1111  a55c e220               	+A8
  1112  a55e 0a                 -	asl
  1113  a55f b003               	bcs +
  1114  a561 e8                 	inx
  1115  a562 80fa               	bra -
  1116  a564 c220               +	+A16
  1117  a566 8636               	stx t1
  1118  a568 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1119  a56a eb                 	xba
  1120  a56b 2900ff             	and #$ff00
  1121  a56e 0a                 	asl
  1122  a56f 0a                 	asl
  1123  a570 0a                 	asl
  1124  a571 0a                 	asl
  1125  a572 8538               	sta t2
  1126  a574 98                 	tya
  1127  a575 0a                 	asl
  1128  a576 0a                 	asl
  1129  a577 0a                 	asl
  1130  a578 18                 	clc
  1131  a579 6538               	adc t2
  1132  a57b 6536               	adc t1
  1133  a57d 8538               	sta t2
  1134  a57f c528               	cmp vb_total
  1135  a581 b035               	bcs .bad		; a free bit past the end: a damaged bitmap
  1136  a583 c90600             	cmp #6			; (or for a boot, volume directory or bitmap block)
  1137  a586 9030               	bcc .bad
  1138  a588 38                 	sec
  1139  a589 e526               	sbc vb_bm
  1140  a58b c53a               	cmp t3
  1141  a58d 9029               	bcc .bad
  1142  a58f e220               	+A8
  1143  a591 bf90a01d           	lda CBL+bitmask,x
  1144  a595 49ff               	eor #$ff
  1145  a597 390015             	and BLK2,y
  1146  a59a 990015             	sta BLK2,y
  1147  a59d c220               	+A16
  1148  a59f a53c               	lda t4
  1149  a5a1 18                 	clc
  1150  a5a2 6526               	adc vb_bm
  1151  a5a4 2000a2             	jsr wr_blk2
  1152  a5a7 2006a1             	jsr zblk2
  1153  a5aa a538               	lda t2
  1154  a5ac 2000a2             	jsr wr_blk2
  1155  a5af a538               	lda t2
  1156  a5b1 60                 	rts
  1157  a5b2 a94800             .full	lda #$48
  1158  a5b5 4c07a0             	jmp throw
  1159  a5b8 a95a00             .bad	lda #$5a
  1160  a5bb 4c07a0             	jmp throw
  1161                          
  1162                          	!zone release
  1163                          release				; free block A of io_dev (0 is ignored: a sparse pointer).
  1164  a5be c90000             	cmp #0			; E_BADBLK ($5A, a damaged volume) for a block past the end, a
  1165  a5c1 d001               	bne +			; boot or volume directory block (0-5) or a bitmap block
  1166  a5c3 60                 	rts
  1167  a5c4 8538               +	sta t2
  1168  a5c6 20fca4             	jsr volinfo
  1169  a5c9 a538               	lda t2
  1170  a5cb c528               	cmp vb_total
  1171  a5cd b047               	bcs .bad
  1172  a5cf c90600             	cmp #6
  1173  a5d2 9042               	bcc .bad
  1174  a5d4 201ba5             	jsr nbitmap
  1175  a5d7 853a               	sta t3
  1176  a5d9 a538               	lda t2
  1177  a5db 38                 	sec
  1178  a5dc e526               	sbc vb_bm
  1179  a5de c53a               	cmp t3
  1180  a5e0 9034               	bcc .bad
  1181  a5e2 a538               	lda t2
  1182  a5e4 eb                 	xba
  1183  a5e5 29ff00             	and #$00ff
  1184  a5e8 4a                 	lsr
  1185  a5e9 4a                 	lsr
  1186  a5ea 4a                 	lsr
  1187  a5eb 4a                 	lsr
  1188  a5ec 18                 	clc
  1189  a5ed 6526               	adc vb_bm
  1190  a5ef 853a               	sta t3
  1191  a5f1 20f8a1             	jsr rd_blk2
  1192  a5f4 a538               	lda t2
  1193  a5f6 29ff0f             	and #$0fff
  1194  a5f9 4a                 	lsr
  1195  a5fa 4a                 	lsr
  1196  a5fb 4a                 	lsr
  1197  a5fc a8                 	tay
  1198  a5fd a538               	lda t2
  1199  a5ff 290700             	and #$0007
  1200  a602 aa                 	tax
  1201  a603 e220               	+A8
  1202  a605 bf90a01d           	lda CBL+bitmask,x
  1203  a609 190015             	ora BLK2,y
  1204  a60c 990015             	sta BLK2,y
  1205  a60f c220               	+A16
  1206  a611 a53a               	lda t3
  1207  a613 4c00a2             	jmp wr_blk2
  1208  a616 a95a00             .bad	lda #$5a
  1209  a619 4c07a0             	jmp throw
  1210                          
  1211                          	!zone freecount
  1212                          freecount			; A = the number of free blocks on io_dev
  1213  a61c 20fca4             	jsr volinfo
  1214  a61f 6436               	stz t1			; n
  1215  a621 a528               	lda vb_total
  1216  a623 853c               	sta t4			; the blocks left to look at
  1217  a625 f058               	beq .done
  1218  a627 643a               	stz t3			; k
  1219  a629 a53a               .k	lda t3
  1220  a62b 18                 	clc
  1221  a62c 6526               	adc vb_bm
  1222  a62e 20f8a1             	jsr rd_blk2
  1223  a631 a00000             	ldy #0
  1224  a634 b90015             .byte	lda BLK2,y
  1225  a637 29ff00             	and #$00ff
  1226  a63a 8538               	sta t2
  1227  a63c a53c               	lda t4			; a whole byte?
  1228  a63e c90800             	cmp #8
  1229  a641 901d               	bcc .bits
  1230  a643 a538               	lda t2
  1231  a645 f00d               	beq .none
  1232  a647 c9ff00             	cmp #$00ff
  1233  a64a d014               	bne .bits
  1234  a64c a536               	lda t1
  1235  a64e 18                 	clc
  1236  a64f 690800             	adc #8
  1237  a652 8536               	sta t1
  1238  a654 a53c               .none	lda t4
  1239  a656 38                 	sec
  1240  a657 e90800             	sbc #8
  1241  a65a 853c               	sta t4
  1242  a65c f021               	beq .done
  1243  a65e 8015               	bra .nextbyte
  1244  a660 a20800             .bits	ldx #8
  1245  a663 0638               .bit	asl t2
  1246  a665 a538               	lda t2
  1247  a667 890001             	bit #$0100
  1248  a66a f002               	beq +
  1249  a66c e636               	inc t1
  1250  a66e c63c               +	dec t4
  1251  a670 f00d               	beq .done
  1252  a672 ca                 	dex
  1253  a673 d0ee               	bne .bit
  1254                          .nextbyte
  1255  a675 c8                 	iny
  1256  a676 c00002             	cpy #512
  1257  a679 d0b9               	bne .byte
  1258  a67b e63a               	inc t3
  1259  a67d 80aa               	bra .k
  1260  a67f a536               .done	lda t1
  1261  a681 60                 	rts
  1262                          
  1263                          ; ---------------------------------------------------------------- directories
  1264                          
  1265                          	!zone dircount
  1266                          dircount			; the file count in the header of directory A (key block) += X
  1267  a682 85ae               	sta w5			; (reads the key block into BLK)
  1268  a684 86b0               	stx w6
  1269  a686 20eea1             	jsr rd_blk
  1270  a689 ad2513             	lda BLK+4+$21
  1271  a68c 18                 	clc
  1272  a68d 65b0               	adc w6
  1273  a68f 8d2513             	sta BLK+4+$21
  1274  a692 a5ae               	lda w5
  1275  a694 4cf3a1             	jmp wr_blk
  1276                          
  1277                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1278                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1279                          	!zone freeslot
  1280                          freeslot
  1281  a697 a530               	lda r_block
  1282  a699 f001               	beq +
  1283  a69b 60                 	rts
  1284  a69c a52e               +	lda r_dirkey
  1285  a69e c90200             	cmp #2
  1286  a6a1 d006               	bne +
  1287  a6a3 a94900             	lda #$49
  1288  a6a6 4c07a0             	jmp throw
  1289  a6a9 85a4               +	sta w0			; its last block
  1290  a6ab 20fca4             	jsr volinfo
  1291  a6ae 64ac               	stz w4			; (the previous one)
  1292  a6b0 a5a4               -	lda w0
  1293  a6b2 a6ac               	ldx w4
  1294  a6b4 20cea3             	jsr dirread
  1295  a6b7 ad0213             	lda BLK+2
  1296  a6ba f008               	beq +
  1297  a6bc a6a4               	ldx w0
  1298  a6be 86ac               	stx w4
  1299  a6c0 85a4               	sta w0
  1300  a6c2 80ec               	bra -
  1301  a6c4 202ea5             +	jsr alloc
  1302  a6c7 85a6               	sta w1			; nb
  1303  a6c9 a5a4               	lda w0
  1304  a6cb 20eea1             	jsr rd_blk
  1305  a6ce a5a6               	lda w1
  1306  a6d0 8d0213             	sta BLK+2
  1307  a6d3 a5a4               	lda w0
  1308  a6d5 20f3a1             	jsr wr_blk
  1309  a6d8 20fba0             	jsr zblk
  1310  a6db a5a4               	lda w0
  1311  a6dd 8d0013             	sta BLK
  1312  a6e0 a5a6               	lda w1
  1313  a6e2 20f3a1             	jsr wr_blk
  1314  a6e5 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1315  a6e7 20eea1             	jsr rd_blk		; where)
  1316  a6ea ad2713             	lda BLK+4+$23
  1317  a6ed 85a8               	sta w2			; pblock
  1318  a6ef ad2913             	lda BLK+4+$25
  1319  a6f2 29ff00             	and #$00ff
  1320  a6f5 85aa               	sta w3			; pent
  1321  a6f7 a5a8               	lda w2			; (where the header says its entry is: damaged if that
  1322  a6f9 20aea3             	jsr dirok		; can't be)
  1323  a6fc a5aa               	lda w3
  1324  a6fe f034               	beq .bad
  1325  a700 c90e00             	cmp #14
  1326  a703 b02f               	bcs .bad
  1327  a705 a5a8               	lda w2
  1328  a707 20eea1             	jsr rd_blk
  1329  a70a a90013             	lda #BLK
  1330  a70d a6aa               	ldx w3
  1331  a70f 2098a0             	jsr setep
  1332  a712 a01300             	ldy #$13
  1333  a715 b122               	lda (ep),y
  1334  a717 1a                 	inc
  1335  a718 9122               	sta (ep),y
  1336  a71a a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1337  a71d b122               	lda (ep),y
  1338  a71f 18                 	clc
  1339  a720 690200             	adc #2
  1340  a723 9122               	sta (ep),y
  1341  a725 a5a8               	lda w2
  1342  a727 20f3a1             	jsr wr_blk
  1343  a72a a5a6               	lda w1
  1344  a72c 8530               	sta r_block
  1345  a72e a90100             	lda #1
  1346  a731 8532               	sta r_entno
  1347  a733 60                 	rts
  1348  a734 a95a00             .bad	lda #$5a
  1349  a737 4c07a0             	jmp throw
  1350                          
  1351                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1352                          
  1353                          	!zone c_create
  1354                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1355  a73a a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1356  a73d a21000             	ldx #pp
  1357  a740 2068a0             	jsr getptr
  1358  a743 2045a2             	jsr fullpath
  1359  a746 20e4a3             	jsr lookup
  1360  a749 d004               	bne +
  1361  a74b a94700             	lda #$47		; (the volume itself too)
  1362  a74e 60                 	rts
  1363  a74f c94600             +	cmp #$46
  1364  a752 f001               	beq +
  1365  a754 60                 	rts
  1366  a755 a00800             +	ldy #8
  1367  a758 b70c               	lda [parm],y
  1368  a75a 29ff00             	and #$00ff
  1369  a75d 85b8               	sta v0			; storage type
  1370  a75f c90100             	cmp #$01
  1371  a762 f009               	beq +
  1372  a764 c90d00             	cmp #$0d
  1373  a767 f004               	beq +
  1374  a769 a94b00             	lda #$4b
  1375  a76c 60                 	rts
  1376  a76d 2097a6             +	jsr freeslot
  1377  a770 202ea5             	jsr alloc
  1378  a773 85ba               	sta v1			; key
  1379  a775 a00900             	ldy #9
  1380  a778 b70c               	lda [parm],y
  1381  a77a f00b               	beq .now
  1382  a77c 85a0               	sta when
  1383  a77e a00b00             	ldy #11
  1384  a781 b70c               	lda [parm],y
  1385  a783 85a2               	sta when+2
  1386  a785 8003               	bra +
  1387  a787 2038a1             .now	jsr stamp
  1388  a78a a5b8               +	lda v0
  1389  a78c c90d00             	cmp #$0d
  1390  a78f d052               	bne .entry
  1391  a791 20fba0             	jsr zblk		; the new directory's key block: its header
  1392  a794 a90013             	lda #BLK
  1393  a797 a20100             	ldx #1
  1394  a79a 2098a0             	jsr setep
  1395  a79d a01800             	ldy #$18
  1396  a7a0 20f0a0             	jsr putwhen
  1397  a7a3 a530               	lda r_block
  1398  a7a5 a02300             	ldy #$23
  1399  a7a8 9122               	sta (ep),y
  1400  a7aa e220               	+A8
  1401  a7ac a570               	lda rname
  1402  a7ae 09e0               	ora #$e0
  1403  a7b0 9222               	sta (ep)
  1404  a7b2 a01000             	ldy #$10
  1405  a7b5 a975               	lda #$75
  1406  a7b7 9122               	sta (ep),y
  1407  a7b9 a01e00             	ldy #$1e
  1408  a7bc a9c3               	lda #$c3
  1409  a7be 9122               	sta (ep),y
  1410  a7c0 c8                 	iny
  1411  a7c1 a927               	lda #$27
  1412  a7c3 9122               	sta (ep),y
  1413  a7c5 c8                 	iny
  1414  a7c6 a90d               	lda #$0d
  1415  a7c8 9122               	sta (ep),y
  1416  a7ca a02500             	ldy #$25
  1417  a7cd a532               	lda r_entno
  1418  a7cf 9122               	sta (ep),y
  1419  a7d1 c8                 	iny
  1420  a7d2 a927               	lda #$27
  1421  a7d4 9122               	sta (ep),y
  1422  a7d6 c220               	+A16
  1423  a7d8 a27000             	ldx #rname
  1424  a7db 20d8a0             	jsr putname
  1425  a7de a5ba               	lda v1
  1426  a7e0 20f3a1             	jsr wr_blk
  1427  a7e3 a530               .entry	lda r_block		; the entry
  1428  a7e5 20eea1             	jsr rd_blk
  1429  a7e8 a90013             	lda #BLK
  1430  a7eb a632               	ldx r_entno
  1431  a7ed 2098a0             	jsr setep
  1432  a7f0 20baa0             	jsr zent
  1433  a7f3 a27000             	ldx #rname
  1434  a7f6 20d8a0             	jsr putname
  1435  a7f9 e220               	+A8
  1436  a7fb a5b8               	lda v0
  1437  a7fd 0a                 	asl
  1438  a7fe 0a                 	asl
  1439  a7ff 0a                 	asl
  1440  a800 0a                 	asl
  1441  a801 0570               	ora rname
  1442  a803 9222               	sta (ep)
  1443  a805 a90f               	lda #$0f
  1444  a807 a6b8               	ldx v0
  1445  a809 e00d00             	cpx #$0d
  1446  a80c f005               	beq +
  1447  a80e a00500             	ldy #5
  1448  a811 b70c               	lda [parm],y
  1449  a813 a01000             +	ldy #$10
  1450  a816 9122               	sta (ep),y
  1451  a818 a00400             	ldy #4
  1452  a81b b70c               	lda [parm],y
  1453  a81d a01e00             	ldy #$1e
  1454  a820 9122               	sta (ep),y
  1455  a822 c220               	+A16
  1456  a824 a5ba               	lda v1
  1457  a826 a01100             	ldy #$11
  1458  a829 9122               	sta (ep),y
  1459  a82b a90100             	lda #1
  1460  a82e a01300             	ldy #$13
  1461  a831 9122               	sta (ep),y
  1462  a833 a90000             	lda #0
  1463  a836 a6b8               	ldx v0
  1464  a838 e00d00             	cpx #$0d
  1465  a83b d003               	bne +
  1466  a83d a90002             	lda #$0200
  1467  a840 a01500             +	ldy #$15
  1468  a843 9122               	sta (ep),y
  1469  a845 a01800             	ldy #$18
  1470  a848 20f0a0             	jsr putwhen
  1471  a84b a00600             	ldy #6
  1472  a84e b70c               	lda [parm],y
  1473  a850 a01f00             	ldy #$1f
  1474  a853 9122               	sta (ep),y
  1475  a855 a02100             	ldy #$21
  1476  a858 20f0a0             	jsr putwhen
  1477  a85b a52e               	lda r_dirkey
  1478  a85d a02500             	ldy #$25
  1479  a860 9122               	sta (ep),y
  1480  a862 a530               	lda r_block
  1481  a864 20f3a1             	jsr wr_blk
  1482  a867 a52e               	lda r_dirkey
  1483  a869 a20100             	ldx #1
  1484  a86c 2082a6             	jsr dircount
  1485  a86f a90000             	lda #0
  1486  a872 60                 	rts
  1487                          
  1488                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1489                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1490                          	!zone freefile
  1491                          freefile
  1492  a873 20fca4             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  1493  a876 addd1a             	lda ENT+$11
  1494  a879 85a4               	sta w0			; key
  1495  a87b adcc1a             	lda ENT
  1496  a87e 29f000             	and #$00f0
  1497  a881 c9d000             	cmp #$00d0
  1498  a884 d01e               	bne .notdir
  1499  a886 64a8               	stz w2			; (the previous block)
  1500  a888 a5a4               .dir	lda w0
  1501  a88a d001               	bne +
  1502  a88c 60                 	rts
  1503  a88d a6a8               +	ldx w2
  1504  a88f 20cea3             	jsr dirread
  1505  a892 ad0213             	lda BLK+2
  1506  a895 85a6               	sta w1
  1507  a897 a5a4               	lda w0
  1508  a899 85a8               	sta w2
  1509  a89b 20bea5             	jsr release
  1510  a89e a5a6               	lda w1
  1511  a8a0 85a4               	sta w0
  1512  a8a2 80e4               	bra .dir
  1513  a8a4 c91000             .notdir	cmp #$0010
  1514  a8a7 d005               	bne +
  1515  a8a9 a5a4               	lda w0
  1516  a8ab 4cbea5             	jmp release
  1517  a8ae 85a8               +	sta w2			; storage type << 4
  1518  a8b0 a5a4               	lda w0
  1519  a8b2 c528               	cmp vb_total
  1520  a8b4 b06e               	bcs .bad
  1521  a8b6 64aa               	stz w3			; i
  1522  a8b8 a5a4               .i	lda w0
  1523  a8ba 85ac               	sta w4			; ib (a sapling: the key)
  1524  a8bc a5a8               	lda w2
  1525  a8be c93000             	cmp #$0030
  1526  a8c1 d020               	bne .have
  1527  a8c3 a5a4               	lda w0			; a tree: from the master index
  1528  a8c5 20eea1             	jsr rd_blk
  1529  a8c8 a6aa               	ldx w3
  1530  a8ca bd0013             	lda BLK,x
  1531  a8cd 29ff00             	and #$00ff
  1532  a8d0 85ac               	sta w4
  1533  a8d2 bd0014             	lda BLK+256,x
  1534  a8d5 29ff00             	and #$00ff
  1535  a8d8 eb                 	xba
  1536  a8d9 05ac               	ora w4
  1537  a8db 85ac               	sta w4
  1538  a8dd f02f               	beq .nexti
  1539  a8df c528               	cmp vb_total
  1540  a8e1 b041               	bcs .bad
  1541  a8e3 a5ac               .have	lda w4
  1542  a8e5 20eea1             	jsr rd_blk
  1543  a8e8 64ae               	stz w5			; j
  1544  a8ea a6ae               .j	ldx w5
  1545  a8ec bd0013             	lda BLK,x
  1546  a8ef 29ff00             	and #$00ff
  1547  a8f2 85b0               	sta w6
  1548  a8f4 bd0014             	lda BLK+256,x
  1549  a8f7 29ff00             	and #$00ff
  1550  a8fa eb                 	xba
  1551  a8fb 05b0               	ora w6
  1552  a8fd 20bea5             	jsr release
  1553  a900 e6ae               	inc w5
  1554  a902 a5ae               	lda w5
  1555  a904 c90001             	cmp #256
  1556  a907 d0e1               	bne .j
  1557  a909 a5ac               	lda w4
  1558  a90b 20bea5             	jsr release
  1559  a90e a5a8               .nexti	lda w2
  1560  a910 c93000             	cmp #$0030
  1561  a913 d00e               	bne .ret
  1562  a915 e6aa               	inc w3
  1563  a917 a5aa               	lda w3
  1564  a919 c98000             	cmp #128
  1565  a91c d09a               	bne .i
  1566  a91e a5a4               	lda w0
  1567  a920 4cbea5             	jmp release
  1568  a923 60                 .ret	rts
  1569  a924 a95a00             .bad	lda #$5a
  1570  a927 4c07a0             	jmp throw
  1571                          
  1572                          	!zone c_destroy
  1573                          c_destroy			; $C1: +1 pathname
  1574  a92a a00100             	ldy #1
  1575  a92d a21000             	ldx #pp
  1576  a930 2068a0             	jsr getptr
  1577  a933 2045a2             	jsr fullpath
  1578  a936 20e4a3             	jsr lookup
  1579  a939 f001               	beq +
  1580  a93b 60                 	rts
  1581  a93c a52c               +	lda r_isvol
  1582  a93e d021               	bne .acc
  1583  a940 adea1a             	lda ENT+$1e
  1584  a943 298000             	and #$0080
  1585  a946 f019               	beq .acc
  1586  a948 20c4a4             	jsr isopen
  1587  a94b adcc1a             	lda ENT
  1588  a94e 29f000             	and #$00f0
  1589  a951 c9d000             	cmp #$00d0
  1590  a954 d00f               	bne .file
  1591  a956 addd1a             	lda ENT+$11
  1592  a959 20eea1             	jsr rd_blk
  1593  a95c ad2513             	lda BLK+4+$21
  1594  a95f f012               	beq .free
  1595  a961 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1596  a964 60                 	rts
  1597  a965 c91000             .file	cmp #$0010
  1598  a968 9005               	bcc .bst
  1599  a96a c94000             	cmp #$0040
  1600  a96d 9004               	bcc .free
  1601  a96f a94b00             .bst	lda #$4b
  1602  a972 60                 	rts
  1603  a973 2073a8             .free	jsr freefile
  1604  a976 a530               	lda r_block
  1605  a978 20eea1             	jsr rd_blk
  1606  a97b a90013             	lda #BLK
  1607  a97e a632               	ldx r_entno
  1608  a980 2098a0             	jsr setep
  1609  a983 e220               	+A8
  1610  a985 a900               	lda #0
  1611  a987 9222               	sta (ep)
  1612  a989 c220               	+A16
  1613  a98b a530               	lda r_block
  1614  a98d 20f3a1             	jsr wr_blk
  1615  a990 a52e               	lda r_dirkey
  1616  a992 a2ffff             	ldx #$ffff
  1617  a995 2082a6             	jsr dircount
  1618  a998 a90000             	lda #0
  1619  a99b 60                 	rts
  1620                          
  1621                          	!zone c_rename
  1622                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1623  a99c a00100             	ldy #1
  1624  a99f a21000             	ldx #pp
  1625  a9a2 2068a0             	jsr getptr
  1626  a9a5 2045a2             	jsr fullpath
  1627  a9a8 a24000             	ldx #64			; OLD = PATH
  1628  a9ab bd441a             -	lda PATH,x
  1629  a9ae 9d881a             	sta OLD,x
  1630  a9b1 ca                 	dex
  1631  a9b2 ca                 	dex
  1632  a9b3 10f6               	bpl -
  1633  a9b5 a00400             	ldy #4
  1634  a9b8 a21000             	ldx #pp
  1635  a9bb 2068a0             	jsr getptr
  1636  a9be 2045a2             	jsr fullpath
  1637  a9c1 64b8               	stz v0
  1638  a9c3 64ba               	stz v1
  1639  a9c5 e230               	+AXY8			; the same directory: everything up to the last / must match
  1640  a9c7 ae881a             	ldx OLD
  1641  a9ca bd881a             -	lda OLD,x
  1642  a9cd c92f               	cmp #'/'
  1643  a9cf f003               	beq +
  1644  a9d1 ca                 	dex
  1645  a9d2 80f6               	bra -
  1646  a9d4 86b8               +	stx v0			; lo
  1647  a9d6 ae441a             	ldx PATH
  1648  a9d9 bd441a             -	lda PATH,x
  1649  a9dc c92f               	cmp #'/'
  1650  a9de f003               	beq +
  1651  a9e0 ca                 	dex
  1652  a9e1 80f6               	bra -
  1653  a9e3 86ba               +	stx v1			; ln
  1654  a9e5 e4b8               	cpx v0
  1655  a9e7 d028               	bne .bad8
  1656  a9e9 bd881a             -	lda OLD,x
  1657  a9ec dd441a             	cmp PATH,x
  1658  a9ef d020               	bne .bad8
  1659  a9f1 ca                 	dex
  1660  a9f2 d0f5               	bne -
  1661  a9f4 c230               	+AXY16
  1662  a9f6 20e4a3             	jsr lookup
  1663  a9f9 d004               	bne +
  1664  a9fb a94700             	lda #$47
  1665  a9fe 60                 	rts
  1666  a9ff c94600             +	cmp #$46
  1667  aa02 f013               	beq .ok
  1668  aa04 c94500             	cmp #$45
  1669  aa07 d007               	bne .ret
  1670  aa09 a6b8               	ldx v0
  1671  aa0b e00100             	cpx #1
  1672  aa0e f007               	beq .ok
  1673  aa10 60                 .ret	rts
  1674  aa11 c230               .bad8	+AXY16
  1675  aa13 a94000             	lda #$40
  1676  aa16 60                 	rts
  1677  aa17 e230               .ok	+AXY8			; newname = what's after the last /
  1678  aa19 a6ba               	ldx v1
  1679  aa1b a000               	ldy #0
  1680  aa1d ec441a             -	cpx PATH
  1681  aa20 f00a               	beq +
  1682  aa22 e8                 	inx
  1683  aa23 c8                 	iny
  1684  aa24 bd441a             	lda PATH,x
  1685  aa27 998011             	sta DPB+newname,y
  1686  aa2a 80f1               	bra -
  1687  aa2c 8480               +	sty newname
  1688  aa2e c230               	+AXY16
  1689  aa30 a24000             	ldx #64			; PATH = OLD
  1690  aa33 bd881a             -	lda OLD,x
  1691  aa36 9d441a             	sta PATH,x
  1692  aa39 ca                 	dex
  1693  aa3a ca                 	dex
  1694  aa3b 10f6               	bpl -
  1695  aa3d 20e4a3             	jsr lookup
  1696  aa40 f001               	beq +
  1697  aa42 60                 	rts
  1698  aa43 a52c               +	lda r_isvol
  1699  aa45 d003               	bne +
  1700  aa47 4c10ab             	jmp .file
  1701  aa4a 64bc               +	stz v2			; the volume's name. If the prefix is on this volume, it gets
  1702  aa4c ad881a             	lda OLD			; the new name ($40 if that would make it too long): v2 = its
  1703  aa4f 29ff00             	and #$00ff		; new length (0: not on it)
  1704  aa52 3a                 	dec
  1705  aa53 85be               	sta v3			; on: the old name's length
  1706  aa55 1a                 	inc
  1707  aa56 1a                 	inc
  1708  aa57 85c0               	sta v4
  1709  aa59 ad001a             	lda PREFIX
  1710  aa5c 29ff00             	and #$00ff
  1711  aa5f c5c0               	cmp v4
  1712  aa61 903a               	bcc .np			; shorter than "/NAME/"
  1713  aa63 e230               	+AXY8
  1714  aa65 a201               	ldx #1
  1715  aa67 bd001a             -	lda PREFIX,x		; "/NAME"
  1716  aa6a dd881a             	cmp OLD,x
  1717  aa6d d02c               	bne .np8
  1718  aa6f e8                 	inx
  1719  aa70 e4c0               	cpx v4
  1720  aa72 d0f3               	bne -
  1721  aa74 bd001a             	lda PREFIX,x
  1722  aa77 c92f               	cmp #'/'
  1723  aa79 d020               	bne .np8
  1724  aa7b c230               	+AXY16
  1725  aa7d ad001a             	lda PREFIX
  1726  aa80 29ff00             	and #$00ff
  1727  aa83 38                 	sec
  1728  aa84 e5be               	sbc v3
  1729  aa86 85bc               	sta v2
  1730  aa88 a580               	lda newname
  1731  aa8a 29ff00             	and #$00ff
  1732  aa8d 18                 	clc
  1733  aa8e 65bc               	adc v2
  1734  aa90 85bc               	sta v2
  1735  aa92 c94100             	cmp #65
  1736  aa95 9006               	bcc .np
  1737  aa97 a94000             	lda #$40
  1738  aa9a 60                 	rts
  1739  aa9b c230               .np8	+AXY16
  1740  aa9d a90200             .np	lda #2
  1741  aaa0 20eea1             	jsr rd_blk
  1742  aaa3 a90013             	lda #BLK
  1743  aaa6 a20100             	ldx #1
  1744  aaa9 2098a0             	jsr setep
  1745  aaac 20c9a0             	jsr clrname
  1746  aaaf e220               	+A8
  1747  aab1 a580               	lda newname
  1748  aab3 09f0               	ora #$f0
  1749  aab5 9222               	sta (ep)
  1750  aab7 c220               	+A16
  1751  aab9 a28000             	ldx #newname
  1752  aabc 20d8a0             	jsr putname
  1753  aabf a90200             	lda #2
  1754  aac2 20f3a1             	jsr wr_blk
  1755  aac5 a5bc               	lda v2
  1756  aac7 f043               	beq .vx
  1757  aac9 e230               	+AXY8			; the prefix: "/" new name, then what followed the old name
  1758  aacb ad001a             	lda PREFIX		; (by way of BLK)
  1759  aace 38                 	sec
  1760  aacf e5be               	sbc v3
  1761  aad1 3a                 	dec
  1762  aad2 85c0               	sta v4			; its length
  1763  aad4 a6be               	ldx v3
  1764  aad6 a000               	ldy #0
  1765  aad8 c4c0               -	cpy v4
  1766  aada f00a               	beq +
  1767  aadc bd021a             	lda PREFIX+2,x
  1768  aadf 990013             	sta BLK,y
  1769  aae2 e8                 	inx
  1770  aae3 c8                 	iny
  1771  aae4 80f2               	bra -
  1772  aae6 a200               +	ldx #0
  1773  aae8 e480               -	cpx newname
  1774  aaea f009               	beq +
  1775  aaec bd8111             	lda DPB+newname+1,x
  1776  aaef 9d021a             	sta PREFIX+2,x
  1777  aaf2 e8                 	inx
  1778  aaf3 80f3               	bra -
  1779  aaf5 a000               +	ldy #0
  1780  aaf7 c4c0               -	cpy v4
  1781  aaf9 f00a               	beq +
  1782  aafb b90013             	lda BLK,y
  1783  aafe 9d021a             	sta PREFIX+2,x
  1784  ab01 e8                 	inx
  1785  ab02 c8                 	iny
  1786  ab03 80f2               	bra -
  1787  ab05 a5bc               +	lda v2
  1788  ab07 8d001a             	sta PREFIX
  1789  ab0a c230               	+AXY16
  1790  ab0c a90000             .vx	lda #0
  1791  ab0f 60                 	rts
  1792  ab10 adea1a             .file	lda ENT+$1e
  1793  ab13 294000             	and #$0040
  1794  ab16 d004               	bne +
  1795  ab18 a94e00             	lda #$4e
  1796  ab1b 60                 	rts
  1797  ab1c 20c4a4             +	jsr isopen
  1798  ab1f a530               	lda r_block
  1799  ab21 20eea1             	jsr rd_blk
  1800  ab24 a90013             	lda #BLK
  1801  ab27 a632               	ldx r_entno
  1802  ab29 2098a0             	jsr setep
  1803  ab2c 20c9a0             	jsr clrname
  1804  ab2f e220               	+A8
  1805  ab31 b222               	lda (ep)
  1806  ab33 29f0               	and #$f0
  1807  ab35 0580               	ora newname
  1808  ab37 9222               	sta (ep)
  1809  ab39 c220               	+A16
  1810  ab3b a28000             	ldx #newname
  1811  ab3e 20d8a0             	jsr putname
  1812  ab41 a530               	lda r_block
  1813  ab43 20f3a1             	jsr wr_blk
  1814  ab46 adcc1a             	lda ENT
  1815  ab49 29f000             	and #$00f0
  1816  ab4c c9d000             	cmp #$00d0
  1817  ab4f d029               	bne .done
  1818  ab51 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1819  ab54 85bc               	sta v2
  1820  ab56 20eea1             	jsr rd_blk
  1821  ab59 a90013             	lda #BLK
  1822  ab5c a20100             	ldx #1
  1823  ab5f 2098a0             	jsr setep
  1824  ab62 20c9a0             	jsr clrname
  1825  ab65 e220               	+A8
  1826  ab67 a580               	lda newname
  1827  ab69 09e0               	ora #$e0
  1828  ab6b 9222               	sta (ep)
  1829  ab6d c220               	+A16
  1830  ab6f a28000             	ldx #newname
  1831  ab72 20d8a0             	jsr putname
  1832  ab75 a5bc               	lda v2
  1833  ab77 20f3a1             	jsr wr_blk
  1834  ab7a a90000             .done	lda #0
  1835  ab7d 60                 	rts
  1836                          
  1837                          ; ---------------------------------------------------------------- file info
  1838                          
  1839                          	!zone c_getinfo
  1840                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1841  ab7e a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1842  ab81 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1843  ab84 2068a0             	jsr getptr
  1844  ab87 2045a2             	jsr fullpath
  1845  ab8a 20e4a3             	jsr lookup
  1846  ab8d f001               	beq +
  1847  ab8f 60                 	rts
  1848  ab90 a20e00             +	ldx #14
  1849  ab93 7490               -	stz info,x
  1850  ab95 ca                 	dex
  1851  ab96 ca                 	dex
  1852  ab97 10fa               	bpl -
  1853  ab99 e220               	+A8
  1854  ab9b adea1a             	lda ENT+$1e
  1855  ab9e 8590               	sta info+0
  1856  aba0 adcc1a             	lda ENT
  1857  aba3 4a                 	lsr
  1858  aba4 4a                 	lsr
  1859  aba5 4a                 	lsr
  1860  aba6 4a                 	lsr
  1861  aba7 8594               	sta info+4
  1862  aba9 c220               	+A16
  1863  abab ade41a             	lda ENT+$18
  1864  abae 859b               	sta info+11
  1865  abb0 ade61a             	lda ENT+$1a
  1866  abb3 859d               	sta info+13
  1867  abb5 a52c               	lda r_isvol
  1868  abb7 f019               	beq .file
  1869  abb9 201ca6             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1870  abbc 85b8               	sta v0
  1871  abbe adf11a             	lda ENT+$25
  1872  abc1 8592               	sta info+2
  1873  abc3 38                 	sec
  1874  abc4 e5b8               	sbc v0
  1875  abc6 8595               	sta info+5
  1876  abc8 e220               	+A8
  1877  abca a90f               	lda #$0f
  1878  abcc 8591               	sta info+1
  1879  abce c220               	+A16
  1880  abd0 801d               	bra .out
  1881  abd2 e220               .file	+A8
  1882  abd4 addc1a             	lda ENT+$10
  1883  abd7 8591               	sta info+1
  1884  abd9 c220               	+A16
  1885  abdb adeb1a             	lda ENT+$1f
  1886  abde 8592               	sta info+2
  1887  abe0 addf1a             	lda ENT+$13
  1888  abe3 8595               	sta info+5
  1889  abe5 aded1a             	lda ENT+$21
  1890  abe8 8597               	sta info+7
  1891  abea adef1a             	lda ENT+$23
  1892  abed 8599               	sta info+9
  1893  abef e220               .out	+A8
  1894  abf1 a20000             	ldx #0
  1895  abf4 a00400             	ldy #4
  1896  abf7 b590               -	lda info,x
  1897  abf9 970c               	sta [parm],y
  1898  abfb e8                 	inx
  1899  abfc c8                 	iny
  1900  abfd c01300             	cpy #19
  1901  ac00 d0f5               	bne -
  1902  ac02 c220               	+A16
  1903  ac04 a90000             	lda #0
  1904  ac07 60                 	rts
  1905                          
  1906                          	!zone c_setinfo
  1907                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1908  ac08 a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1909  ac0b a21000             	ldx #pp
  1910  ac0e 2068a0             	jsr getptr
  1911  ac11 2045a2             	jsr fullpath
  1912  ac14 20e4a3             	jsr lookup
  1913  ac17 f001               	beq +
  1914  ac19 60                 	rts
  1915  ac1a a52c               +	lda r_isvol
  1916  ac1c f01c               	beq .file
  1917  ac1e a90200             	lda #2
  1918  ac21 20eea1             	jsr rd_blk
  1919  ac24 e220               	+A8
  1920  ac26 a00400             	ldy #4
  1921  ac29 b70c               	lda [parm],y
  1922  ac2b 8d2213             	sta BLK+4+$1e
  1923  ac2e c220               	+A16
  1924  ac30 a90200             	lda #2
  1925  ac33 20f3a1             	jsr wr_blk
  1926  ac36 a90000             	lda #0
  1927  ac39 60                 	rts
  1928  ac3a a530               .file	lda r_block
  1929  ac3c 20eea1             	jsr rd_blk
  1930  ac3f a90013             	lda #BLK
  1931  ac42 a632               	ldx r_entno
  1932  ac44 2098a0             	jsr setep
  1933  ac47 e220               	+A8
  1934  ac49 a00400             	ldy #4
  1935  ac4c b70c               	lda [parm],y
  1936  ac4e a01e00             	ldy #$1e
  1937  ac51 9122               	sta (ep),y
  1938  ac53 a00500             	ldy #5
  1939  ac56 b70c               	lda [parm],y
  1940  ac58 a01000             	ldy #$10
  1941  ac5b 9122               	sta (ep),y
  1942  ac5d c220               	+A16
  1943  ac5f a00600             	ldy #6
  1944  ac62 b70c               	lda [parm],y
  1945  ac64 a01f00             	ldy #$1f
  1946  ac67 9122               	sta (ep),y
  1947  ac69 a00b00             	ldy #11
  1948  ac6c b70c               	lda [parm],y
  1949  ac6e f00b               	beq .now
  1950  ac70 85a0               	sta when
  1951  ac72 a00d00             	ldy #13
  1952  ac75 b70c               	lda [parm],y
  1953  ac77 85a2               	sta when+2
  1954  ac79 8003               	bra +
  1955  ac7b 2038a1             .now	jsr stamp
  1956  ac7e a02100             +	ldy #$21
  1957  ac81 20f0a0             	jsr putwhen
  1958  ac84 a530               	lda r_block
  1959  ac86 20f3a1             	jsr wr_blk
  1960  ac89 a90000             	lda #0
  1961  ac8c 60                 	rts
  1962                          
  1963                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1964                          
  1965                          	!zone c_online
  1966                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1967  ac8d a00200             	ldy #2
  1968  ac90 a21400             	ldx #ubuf
  1969  ac93 2068a0             	jsr getptr
  1970  ac96 a00100             	ldy #1
  1971  ac99 b70c               	lda [parm],y
  1972  ac9b 29ff00             	and #$00ff
  1973  ac9e 85b8               	sta v0			; unit
  1974  aca0 c91100             	cmp #17
  1975  aca3 9004               	bcc +
  1976  aca5 a92800             	lda #$28
  1977  aca8 60                 	rts
  1978  aca9 64ba               +	stz v1			; first
  1979  acab a90f00             	lda #15
  1980  acae 85bc               	sta v2			; last
  1981  acb0 a5b8               	lda v0
  1982  acb2 f005               	beq +
  1983  acb4 3a                 	dec
  1984  acb5 85ba               	sta v1
  1985  acb7 85bc               	sta v2
  1986  acb9 64be               +	stz v3			; o
  1987  acbb a5ba               .d	lda v1
  1988  acbd 8518               	sta io_dev
  1989  acbf a90200             	lda #2
  1990  acc2 2010a2             	jsr rd_blk_nt
  1991  acc5 85c0               	sta v4			; err
  1992  acc7 e220               	+A8
  1993  acc9 a4be               	ldy v3
  1994  accb a900               	lda #0
  1995  accd a21000             	ldx #16
  1996  acd0 9714               -	sta [ubuf],y
  1997  acd2 c8                 	iny
  1998  acd3 ca                 	dex
  1999  acd4 d0fa               	bne -
  2000  acd6 a5ba               	lda v1
  2001  acd8 0a                 	asl
  2002  acd9 0a                 	asl
  2003  acda 0a                 	asl
  2004  acdb 0a                 	asl
  2005  acdc a4be               	ldy v3
  2006  acde 9714               	sta [ubuf],y
  2007  ace0 c220               	+A16
  2008  ace2 a5c0               	lda v4
  2009  ace4 d00d               	bne .err
  2010  ace6 a90013             	lda #BLK
  2011  ace9 201ca3             	jsr isvolhdr
  2012  acec b01e               	bcs .good
  2013  acee a95200             	lda #$52
  2014  acf1 85c0               	sta v4
  2015  acf3 a5b8               .err	lda v0
  2016  acf5 f003               	beq +
  2017  acf7 a5c0               	lda v4			; one device: its error
  2018  acf9 60                 	rts
  2019  acfa a5c0               +	lda v4
  2020  acfc c92800             	cmp #$28
  2021  acff f047               	beq .next		; no volume file: nothing to say
  2022  ad01 e220               	+A8
  2023  ad03 a4be               	ldy v3
  2024  ad05 c8                 	iny
  2025  ad06 9714               	sta [ubuf],y
  2026  ad08 c220               	+A16
  2027  ad0a 8034               	bra .adv
  2028  ad0c a90013             .good	lda #BLK
  2029  ad0f a20100             	ldx #1
  2030  ad12 2098a0             	jsr setep
  2031  ad15 a00e00             	ldy #14
  2032  ad18 b122               -	lda (ep),y
  2033  ad1a 996011             	sta DPB+name,y
  2034  ad1d 88                 	dey
  2035  ad1e 88                 	dey
  2036  ad1f 10f7               	bpl -
  2037  ad21 e220               	+A8
  2038  ad23 a560               	lda name
  2039  ad25 290f               	and #$0f
  2040  ad27 8534               	sta t0
  2041  ad29 a4be               	ldy v3
  2042  ad2b 1714               	ora [ubuf],y
  2043  ad2d 9714               	sta [ubuf],y
  2044  ad2f c8                 	iny
  2045  ad30 a20100             	ldx #1
  2046  ad33 bd6011             -	lda DPB+name,x
  2047  ad36 9714               	sta [ubuf],y
  2048  ad38 e8                 	inx
  2049  ad39 c8                 	iny
  2050  ad3a c634               	dec t0
  2051  ad3c d0f5               	bne -
  2052  ad3e c220               	+A16
  2053  ad40 a5be               .adv	lda v3
  2054  ad42 18                 	clc
  2055  ad43 691000             	adc #16
  2056  ad46 85be               	sta v3
  2057  ad48 a5ba               .next	lda v1
  2058  ad4a c5bc               	cmp v2
  2059  ad4c f005               	beq +
  2060  ad4e e6ba               	inc v1
  2061  ad50 4cbbac             	jmp .d
  2062  ad53 a5b8               +	lda v0
  2063  ad55 d007               	bne +
  2064  ad57 a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  2065  ad59 a90000             	lda #0
  2066  ad5c 9714               	sta [ubuf],y
  2067  ad5e a90000             +	lda #0
  2068  ad61 60                 	rts
  2069                          
  2070                          	!zone c_setprefix
  2071                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  2072  ad62 a00100             	ldy #1
  2073  ad65 a21000             	ldx #pp
  2074  ad68 2068a0             	jsr getptr
  2075  ad6b a710               	lda [pp]
  2076  ad6d 29ff00             	and #$00ff
  2077  ad70 d008               	bne +
  2078  ad72 e220               	+A8
  2079  ad74 9c001a             	stz PREFIX
  2080  ad77 c220               	+A16
  2081  ad79 60                 	rts			; (A = 0)
  2082  ad7a 2045a2             +	jsr fullpath
  2083  ad7d ad441a             	lda PATH		; with its final '/', at most 64
  2084  ad80 29ff00             	and #$00ff
  2085  ad83 c94000             	cmp #64
  2086  ad86 9004               	bcc +
  2087  ad88 a94000             	lda #$40
  2088  ad8b 60                 	rts
  2089  ad8c 20e4a3             +	jsr lookup
  2090  ad8f f001               	beq +
  2091  ad91 60                 	rts
  2092  ad92 a52c               +	lda r_isvol
  2093  ad94 d00f               	bne .ok
  2094  ad96 adcc1a             	lda ENT
  2095  ad99 29f000             	and #$00f0
  2096  ad9c c9d000             	cmp #$00d0
  2097  ad9f f004               	beq .ok
  2098  ada1 a94b00             	lda #$4b
  2099  ada4 60                 	rts
  2100  ada5 e230               .ok	+AXY8
  2101  ada7 ae441a             	ldx PATH
  2102  adaa bd441a             -	lda PATH,x
  2103  adad 9d001a             	sta PREFIX,x
  2104  adb0 ca                 	dex
  2105  adb1 10f7               	bpl -
  2106  adb3 ae441a             	ldx PATH
  2107  adb6 e8                 	inx
  2108  adb7 a92f               	lda #'/'
  2109  adb9 9d001a             	sta PREFIX,x
  2110  adbc 8e001a             	stx PREFIX
  2111  adbf c230               	+AXY16
  2112  adc1 a90000             	lda #0
  2113  adc4 60                 	rts
  2114                          
  2115                          	!zone c_getprefix
  2116                          c_getprefix			; $C7: +1 data_buffer
  2117  adc5 a00100             	ldy #1
  2118  adc8 a21400             	ldx #ubuf
  2119  adcb 2068a0             	jsr getptr
  2120  adce ad001a             	lda PREFIX
  2121  add1 29ff00             	and #$00ff
  2122  add4 85b8               	sta v0
  2123  add6 e220               	+A8
  2124  add8 a00000             	ldy #0
  2125  addb b9001a             -	lda PREFIX,y
  2126  adde 9714               	sta [ubuf],y
  2127  ade0 c4b8               	cpy v0
  2128  ade2 f003               	beq +
  2129  ade4 c8                 	iny
  2130  ade5 80f4               	bra -
  2131  ade7 c220               +	+A16
  2132  ade9 a90000             	lda #0
  2133  adec 60                 	rts
  2134                          
  2135                          ; ---------------------------------------------------------------- open files
  2136                          
  2137                          	!zone getfcb
  2138                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  2139  aded 29ff00             	and #$00ff		; there's no such open file
  2140  adf0 f031               	beq .no
  2141  adf2 c90900             	cmp #9
  2142  adf5 b02c               	bcs .no
  2143  adf7 3a                 	dec
  2144  adf8 0a                 	asl
  2145  adf9 0a                 	asl
  2146  adfa 0a                 	asl
  2147  adfb 0a                 	asl
  2148  adfc 0a                 	asl
  2149  adfd aa                 	tax
  2150  adfe bd0019             	lda FCBT,x
  2151  ae01 29ff00             	and #$00ff
  2152  ae04 f01d               	beq .no
  2153  ae06 8602               	stx curfcb
  2154  ae08 a00000             	ldy #0
  2155  ae0b bd0019             -	lda FCBT,x
  2156  ae0e 994011             	sta DPB+f,y
  2157  ae11 e8                 	inx
  2158  ae12 e8                 	inx
  2159  ae13 c8                 	iny
  2160  ae14 c8                 	iny
  2161  ae15 c02000             	cpy #32
  2162  ae18 d0f1               	bne -
  2163  ae1a a541               	lda f_dev
  2164  ae1c 29ff00             	and #$00ff
  2165  ae1f 8518               	sta io_dev
  2166  ae21 38                 	sec
  2167  ae22 60                 	rts
  2168  ae23 18                 .no	clc
  2169  ae24 60                 	rts
  2170                          
  2171                          	!zone putfcb
  2172                          putfcb				; f back into its slot (curfcb)
  2173  ae25 a602               	ldx curfcb
  2174  ae27 a00000             	ldy #0
  2175  ae2a b94011             -	lda DPB+f,y
  2176  ae2d 9d0019             	sta FCBT,x
  2177  ae30 e8                 	inx
  2178  ae31 e8                 	inx
  2179  ae32 c8                 	iny
  2180  ae33 c8                 	iny
  2181  ae34 c02000             	cpy #32
  2182  ae37 d0f1               	bne -
  2183  ae39 60                 	rts
  2184                          
  2185                          	!zone reffcb
  2186                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2187  ae3a a00100             	ldy #1
  2188  ae3d b70c               	lda [parm],y
  2189  ae3f 20edad             	jsr getfcb
  2190  ae42 b006               	bcs +
  2191  ae44 a94300             	lda #$43
  2192  ae47 4c07a0             	jmp throw
  2193  ae4a 60                 +	rts
  2194                          
  2195                          	!zone c_open
  2196                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2197  ae4b a00100             	ldy #1
  2198  ae4e a21000             	ldx #pp
  2199  ae51 2068a0             	jsr getptr
  2200  ae54 a00400             	ldy #4
  2201  ae57 a21400             	ldx #ubuf
  2202  ae5a 2068a0             	jsr getptr
  2203  ae5d 2045a2             	jsr fullpath
  2204  ae60 20e4a3             	jsr lookup
  2205  ae63 f001               	beq +
  2206  ae65 60                 	rts
  2207  ae66 adcc1a             +	lda ENT
  2208  ae69 29f000             	and #$00f0
  2209  ae6c 4a                 	lsr
  2210  ae6d 4a                 	lsr
  2211  ae6e 4a                 	lsr
  2212  ae6f 4a                 	lsr
  2213  ae70 85b8               	sta v0			; st
  2214  ae72 a52c               	lda r_isvol
  2215  ae74 f00b               	beq +
  2216  ae76 a90d00             	lda #$0d		; the volume directory: read like a directory
  2217  ae79 85b8               	sta v0
  2218  ae7b 6430               	stz r_block
  2219  ae7d 6432               	stz r_entno
  2220  ae7f 8015               	bra .chk
  2221  ae81 a5b8               +	lda v0
  2222  ae83 c90100             	cmp #$01
  2223  ae86 900a               	bcc .bst
  2224  ae88 c90400             	cmp #$04
  2225  ae8b 9009               	bcc .chk
  2226  ae8d c90d00             	cmp #$0d
  2227  ae90 f004               	beq .chk
  2228  ae92 a94b00             .bst	lda #$4b
  2229  ae95 60                 	rts
  2230  ae96 20c4a4             .chk	jsr isopen
  2231  ae99 a20000             	ldx #0
  2232  ae9c bd0019             -	lda FCBT,x
  2233  ae9f 29ff00             	and #$00ff
  2234  aea2 f00f               	beq .free
  2235  aea4 8a                 	txa
  2236  aea5 18                 	clc
  2237  aea6 692000             	adc #32
  2238  aea9 aa                 	tax
  2239  aeaa e00001             	cpx #256
  2240  aead d0ed               	bne -
  2241  aeaf a94200             	lda #$42
  2242  aeb2 60                 	rts
  2243  aeb3 86ba               .free	stx v1
  2244  aeb5 a21e00             	ldx #30
  2245  aeb8 7440               -	stz f,x
  2246  aeba ca                 	dex
  2247  aebb ca                 	dex
  2248  aebc 10fa               	bpl -
  2249  aebe e220               	+A8
  2250  aec0 a901               	lda #1
  2251  aec2 8540               	sta f_used
  2252  aec4 a52a               	lda r_dev
  2253  aec6 8541               	sta f_dev
  2254  aec8 a5b8               	lda v0
  2255  aeca 8542               	sta f_stor
  2256  aecc adea1a             	lda ENT+$1e
  2257  aecf 8543               	sta f_acc
  2258  aed1 a532               	lda r_entno
  2259  aed3 8547               	sta f_entno
  2260  aed5 c220               	+A16
  2261  aed7 a530               	lda r_block
  2262  aed9 854c               	sta f_dirblk
  2263  aedb a52c               	lda r_isvol
  2264  aedd f014               	beq .file
  2265  aedf a90200             	lda #2
  2266  aee2 8548               	sta f_key
  2267  aee4 a90008             	lda #4*512
  2268  aee7 854e               	sta f_eof
  2269  aee9 e220               	+A8
  2270  aeeb a901               	lda #$01		; (read only)
  2271  aeed 8543               	sta f_acc
  2272  aeef c220               	+A16
  2273  aef1 8024               	bra .buf
  2274  aef3 addd1a             .file	lda ENT+$11
  2275  aef6 8548               	sta f_key
  2276  aef8 addf1a             	lda ENT+$13
  2277  aefb 854a               	sta f_bused
  2278  aefd ade11a             	lda ENT+$15
  2279  af00 854e               	sta f_eof
  2280  af02 ade31a             	lda ENT+$17
  2281  af05 29ff00             	and #$00ff
  2282  af08 8550               	sta f_eof+2
  2283  af0a a5b8               	lda v0
  2284  af0c c90d00             	cmp #$0d
  2285  af0f d006               	bne .buf
  2286  af11 a9fd00             	lda #$fd		; directories are read only
  2287  af14 203baf             	jsr dirtyand_acc
  2288  af17 a514               .buf	lda ubuf
  2289  af19 8556               	sta f_iobuf
  2290  af1b a516               	lda ubuf+2
  2291  af1d 8558               	sta f_iobuf+2
  2292  af1f a9ffff             	lda #$ffff
  2293  af22 855a               	sta f_datafb
  2294  af24 a5ba               	lda v1
  2295  af26 8502               	sta curfcb		; (the exit puts f in its slot)
  2296  af28 4a                 	lsr
  2297  af29 4a                 	lsr
  2298  af2a 4a                 	lsr
  2299  af2b 4a                 	lsr
  2300  af2c 4a                 	lsr
  2301  af2d 1a                 	inc
  2302  af2e e220               	+A8
  2303  af30 a00700             	ldy #7
  2304  af33 970c               	sta [parm],y
  2305  af35 c220               	+A16
  2306  af37 a90000             	lda #0
  2307  af3a 60                 	rts
  2308                          	!zone dirtyand_acc
  2309                          dirtyand_acc			; f_acc &= A
  2310  af3b e220               	+A8
  2311  af3d 2543               	and f_acc
  2312  af3f 8543               	sta f_acc
  2313  af41 c220               	+A16
  2314  af43 60                 	rts
  2315                          
  2316                          	!zone c_newline
  2317                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2318  af44 203aae             	jsr reffcb
  2319  af47 a00200             	ldy #2
  2320  af4a b70c               	lda [parm],y
  2321  af4c 8544               	sta f_nlm		; (and f_nlc)
  2322  af4e a90000             	lda #0
  2323  af51 60                 	rts
  2324                          
  2325                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2326                          	!zone flushfcb
  2327                          flushfcb
  2328  af52 a541               	lda f_dev
  2329  af54 29ff00             	and #$00ff
  2330  af57 8518               	sta io_dev
  2331  af59 a546               	lda f_dirty
  2332  af5b 290100             	and #$0001
  2333  af5e f007               	beq +
  2334  af60 a55c               	lda f_datablk
  2335  af62 f003               	beq +
  2336  af64 2001b0             	jsr wrdata
  2337  af67 a9fe00             +	lda #$fe
  2338  af6a 201aa1             	jsr dirtyand
  2339  af6d a546               	lda f_dirty
  2340  af6f 290200             	and #$0002
  2341  af72 f00a               	beq +
  2342  af74 a55e               	lda f_idxblk
  2343  af76 f006               	beq +
  2344  af78 20efaf             	jsr fbuf_idx
  2345  af7b 20dba1             	jsr wrb
  2346  af7e a9fd00             +	lda #$fd
  2347  af81 201aa1             	jsr dirtyand
  2348  af84 a546               	lda f_dirty
  2349  af86 290400             	and #$0004
  2350  af89 f04f               	beq .ret
  2351  af8b a54c               	lda f_dirblk
  2352  af8d 20eea1             	jsr rd_blk
  2353  af90 a547               	lda f_entno
  2354  af92 29ff00             	and #$00ff
  2355  af95 aa                 	tax
  2356  af96 a90013             	lda #BLK
  2357  af99 2098a0             	jsr setep
  2358  af9c e220               	+A8
  2359  af9e b222               	lda (ep)
  2360  afa0 290f               	and #$0f
  2361  afa2 85b0               	sta w6
  2362  afa4 a542               	lda f_stor
  2363  afa6 0a                 	asl
  2364  afa7 0a                 	asl
  2365  afa8 0a                 	asl
  2366  afa9 0a                 	asl
  2367  afaa 05b0               	ora w6
  2368  afac 9222               	sta (ep)
  2369  afae a01700             	ldy #$17
  2370  afb1 a550               	lda f_eof+2
  2371  afb3 9122               	sta (ep),y
  2372  afb5 c220               	+A16
  2373  afb7 a548               	lda f_key
  2374  afb9 a01100             	ldy #$11
  2375  afbc 9122               	sta (ep),y
  2376  afbe a54a               	lda f_bused
  2377  afc0 a01300             	ldy #$13
  2378  afc3 9122               	sta (ep),y
  2379  afc5 a54e               	lda f_eof
  2380  afc7 a01500             	ldy #$15
  2381  afca 9122               	sta (ep),y
  2382  afcc 2038a1             	jsr stamp
  2383  afcf a02100             	ldy #$21
  2384  afd2 20f0a0             	jsr putwhen
  2385  afd5 a54c               	lda f_dirblk
  2386  afd7 20f3a1             	jsr wr_blk
  2387  afda a9fb00             .ret	lda #$fb
  2388  afdd 201aa1             	jsr dirtyand
  2389  afe0 a90000             	lda #0
  2390  afe3 60                 	rts
  2391                          
  2392                          	!zone fbuf_data
  2393                          fbuf_data			; io: block A of f's device, f's data buffer
  2394  afe4 851a               	sta io_blk
  2395  afe6 a556               	lda f_iobuf
  2396  afe8 851c               	sta io_buf
  2397  afea a558               	lda f_iobuf+2
  2398  afec 851e               	sta io_buf+2
  2399  afee 60                 	rts
  2400                          	!zone fbuf_idx
  2401                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2402  afef 851a               	sta io_blk
  2403  aff1 a556               	lda f_iobuf
  2404  aff3 18                 	clc
  2405  aff4 690002             	adc #512
  2406  aff7 851c               	sta io_buf
  2407  aff9 a558               	lda f_iobuf+2
  2408  affb 690000             	adc #0
  2409  affe 851e               	sta io_buf+2
  2410  b000 60                 	rts
  2411                          	!zone wrdata
  2412                          wrdata				; write the data buffer to f_datablk
  2413  b001 a55c               	lda f_datablk
  2414  b003 20e4af             	jsr fbuf_data
  2415  b006 4cdba1             	jmp wrb
  2416                          
  2417                          	!zone loadidx
  2418                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2419  b009 c55e               	cmp f_idxblk
  2420  b00b d001               	bne +
  2421  b00d 60                 	rts
  2422  b00e 85b0               +	sta w6
  2423  b010 a546               	lda f_dirty
  2424  b012 290200             	and #$0002
  2425  b015 f00a               	beq +
  2426  b017 a55e               	lda f_idxblk
  2427  b019 f006               	beq +
  2428  b01b 20efaf             	jsr fbuf_idx
  2429  b01e 20dba1             	jsr wrb
  2430  b021 a9fd00             +	lda #$fd
  2431  b024 201aa1             	jsr dirtyand
  2432  b027 a5b0               	lda w6
  2433  b029 20efaf             	jsr fbuf_idx
  2434  b02c 20d2a1             	jsr rdb
  2435  b02f a5b0               	lda w6
  2436  b031 855e               	sta f_idxblk
  2437  b033 60                 	rts
  2438                          
  2439                          	!zone fileblock
  2440                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2441  b034 202ea5             	jsr alloc
  2442  b037 e64a               	inc f_bused
  2443  b039 48                 	pha
  2444  b03a a90400             	lda #$04
  2445  b03d 2011a1             	jsr dirtyor
  2446  b040 68                 	pla
  2447  b041 60                 	rts
  2448                          
  2449                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2450                          ; any index blocks, growing the file's storage type) if it isn't there
  2451                          	!zone mapblock
  2452                          mapblock
  2453  b042 64b6               	stz mb
  2454  b044 20fca4             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  2455  b047 a548               	lda f_key
  2456  b049 f041               	beq .bad
  2457  b04b c528               	cmp vb_total
  2458  b04d b03d               	bcs .bad
  2459  b04f a542               	lda f_stor
  2460  b051 29ff00             	and #$00ff
  2461  b054 c90d00             	cmp #$0d
  2462  b057 d039               	bne .nd
  2463  b059 a548               	lda f_key		; a directory: follow the chain
  2464  b05b 85a6               	sta w1
  2465  b05d 20aea3             	jsr dirok
  2466  b060 64aa               	stz w3			; (the previous block)
  2467  b062 a5b2               	lda fb
  2468  b064 85a8               	sta w2
  2469  b066 a5a8               -	lda w2
  2470  b068 f01d               	beq +
  2471  b06a a5a6               	lda w1
  2472  b06c f019               	beq +
  2473  b06e c6a8               	dec w2
  2474  b070 a5a6               	lda w1
  2475  b072 a6aa               	ldx w3
  2476  b074 20cea3             	jsr dirread
  2477  b077 a5a6               	lda w1
  2478  b079 85aa               	sta w3
  2479  b07b ad0213             	lda BLK+2
  2480  b07e 85a6               	sta w1
  2481  b080 f0e4               	beq -
  2482  b082 20aea3             	jsr dirok
  2483  b085 80df               	bra -
  2484  b087 a5a6               +	lda w1
  2485  b089 85b6               	sta mb
  2486  b08b 60                 	rts
  2487  b08c a95a00             .bad	lda #$5a
  2488  b08f 4c07a0             	jmp throw
  2489  b092 a5b2               .nd	lda fb
  2490  b094 c90080             	cmp #128*256
  2491  b097 9006               	bcc +
  2492  b099 a94d00             	lda #$4d
  2493  b09c 4c07a0             	jmp throw
  2494  b09f a542               +	lda f_stor
  2495  b0a1 29ff00             	and #$00ff
  2496  b0a4 c90100             	cmp #$01
  2497  b0a7 d036               	bne .notseed
  2498  b0a9 a5b2               	lda fb
  2499  b0ab d005               	bne +
  2500  b0ad a548               	lda f_key
  2501  b0af 85b6               	sta mb
  2502  b0b1 60                 	rts
  2503  b0b2 a5b4               +	lda alloc_f
  2504  b0b4 d001               	bne +
  2505  b0b6 60                 	rts
  2506  b0b7 2034b0             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2507  b0ba 85aa               	sta w3
  2508  b0bc 2009b0             	jsr loadidx
  2509  b0bf e220               	+A8
  2510  b0c1 a00002             	ldy #512
  2511  b0c4 a548               	lda f_key
  2512  b0c6 9756               	sta [f_iobuf],y
  2513  b0c8 a00003             	ldy #768
  2514  b0cb a549               	lda f_key+1
  2515  b0cd 9756               	sta [f_iobuf],y
  2516  b0cf a902               	lda #$02
  2517  b0d1 8542               	sta f_stor
  2518  b0d3 c220               	+A16
  2519  b0d5 a90200             	lda #$02
  2520  b0d8 2011a1             	jsr dirtyor
  2521  b0db a5aa               	lda w3
  2522  b0dd 8548               	sta f_key
  2523                          .notseed
  2524  b0df a548               	lda f_key
  2525  b0e1 85ac               	sta w4			; ib
  2526  b0e3 a542               	lda f_stor
  2527  b0e5 29ff00             	and #$00ff
  2528  b0e8 c90200             	cmp #$02
  2529  b0eb d036               	bne .tree
  2530  b0ed a5b2               	lda fb
  2531  b0ef c90001             	cmp #256
  2532  b0f2 b003               	bcs +
  2533  b0f4 4c81b1             	jmp .idx
  2534  b0f7 a5b4               +	lda alloc_f
  2535  b0f9 d001               	bne +
  2536  b0fb 60                 	rts
  2537  b0fc 2034b0             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2538  b0ff 85aa               	sta w3
  2539  b101 20f8a1             	jsr rd_blk2
  2540  b104 e220               	+A8
  2541  b106 a548               	lda f_key
  2542  b108 8d0015             	sta BLK2
  2543  b10b a549               	lda f_key+1
  2544  b10d 8d0016             	sta BLK2+256
  2545  b110 c220               	+A16
  2546  b112 a5aa               	lda w3
  2547  b114 2000a2             	jsr wr_blk2
  2548  b117 a5aa               	lda w3
  2549  b119 8548               	sta f_key
  2550  b11b e220               	+A8
  2551  b11d a903               	lda #$03
  2552  b11f 8542               	sta f_stor
  2553  b121 c220               	+A16
  2554  b123 a542               .tree	lda f_stor
  2555  b125 29ff00             	and #$00ff
  2556  b128 c90300             	cmp #$03
  2557  b12b d054               	bne .idx
  2558  b12d a5b2               	lda fb
  2559  b12f eb                 	xba
  2560  b130 29ff00             	and #$00ff
  2561  b133 85ae               	sta w5			; mi
  2562  b135 a548               	lda f_key
  2563  b137 20f8a1             	jsr rd_blk2
  2564  b13a a6ae               	ldx w5
  2565  b13c bd0015             	lda BLK2,x
  2566  b13f 29ff00             	and #$00ff
  2567  b142 85ac               	sta w4
  2568  b144 bd0016             	lda BLK2+256,x
  2569  b147 29ff00             	and #$00ff
  2570  b14a eb                 	xba
  2571  b14b 05ac               	ora w4
  2572  b14d 85ac               	sta w4
  2573  b14f c528               	cmp vb_total
  2574  b151 b009               	bcs .bad3
  2575  b153 a5ac               	lda w4
  2576  b155 d02a               	bne .idx
  2577  b157 a5b4               	lda alloc_f
  2578  b159 d007               	bne +
  2579  b15b 60                 	rts
  2580  b15c a95a00             .bad3	lda #$5a
  2581  b15f 4c07a0             	jmp throw
  2582  b162 2034b0             +	jsr fileblock
  2583  b165 85ac               	sta w4
  2584  b167 a548               	lda f_key
  2585  b169 20f8a1             	jsr rd_blk2
  2586  b16c a6ae               	ldx w5
  2587  b16e e220               	+A8
  2588  b170 a5ac               	lda w4
  2589  b172 9d0015             	sta BLK2,x
  2590  b175 a5ad               	lda w4+1
  2591  b177 9d0016             	sta BLK2+256,x
  2592  b17a c220               	+A16
  2593  b17c a548               	lda f_key
  2594  b17e 2000a2             	jsr wr_blk2
  2595  b181 a5ac               .idx	lda w4
  2596  b183 2009b0             	jsr loadidx
  2597  b186 a5b2               	lda fb
  2598  b188 29ff00             	and #$00ff
  2599  b18b 18                 	clc
  2600  b18c 690002             	adc #512
  2601  b18f a8                 	tay
  2602  b190 b756               	lda [f_iobuf],y
  2603  b192 29ff00             	and #$00ff
  2604  b195 85b6               	sta mb
  2605  b197 98                 	tya
  2606  b198 18                 	clc
  2607  b199 690001             	adc #256
  2608  b19c a8                 	tay
  2609  b19d b756               	lda [f_iobuf],y
  2610  b19f 29ff00             	and #$00ff
  2611  b1a2 eb                 	xba
  2612  b1a3 05b6               	ora mb
  2613  b1a5 85b6               	sta mb
  2614  b1a7 c528               	cmp vb_total
  2615  b1a9 b034               	bcs .bad2
  2616  b1ab a5b6               	lda mb
  2617  b1ad d02f               	bne .ret
  2618  b1af a5b4               	lda alloc_f
  2619  b1b1 f02b               	beq .ret
  2620  b1b3 2034b0             	jsr fileblock
  2621  b1b6 85b6               	sta mb
  2622  b1b8 a5b2               	lda fb
  2623  b1ba 29ff00             	and #$00ff
  2624  b1bd 18                 	clc
  2625  b1be 690002             	adc #512
  2626  b1c1 a8                 	tay
  2627  b1c2 e220               	+A8
  2628  b1c4 a5b6               	lda mb
  2629  b1c6 9756               	sta [f_iobuf],y
  2630  b1c8 c220               	+A16
  2631  b1ca 98                 	tya
  2632  b1cb 18                 	clc
  2633  b1cc 690001             	adc #256
  2634  b1cf a8                 	tay
  2635  b1d0 e220               	+A8
  2636  b1d2 a5b7               	lda mb+1
  2637  b1d4 9756               	sta [f_iobuf],y
  2638  b1d6 c220               	+A16
  2639  b1d8 a90200             	lda #$02
  2640  b1db 2011a1             	jsr dirtyor
  2641  b1de 60                 .ret	rts
  2642  b1df a95a00             .bad2	lda #$5a
  2643  b1e2 4c07a0             	jmp throw
  2644                          
  2645                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2646                          	!zone loaddata
  2647                          loaddata
  2648  b1e5 a55a               	lda f_datafb
  2649  b1e7 c5b2               	cmp fb
  2650  b1e9 d009               	bne .diff
  2651  b1eb a55c               	lda f_datablk
  2652  b1ed d004               	bne .ret
  2653  b1ef a5b4               	lda alloc_f
  2654  b1f1 d015               	bne .map
  2655  b1f3 60                 .ret	rts
  2656  b1f4 a546               .diff	lda f_dirty
  2657  b1f6 290100             	and #$0001
  2658  b1f9 f007               	beq +
  2659  b1fb a55c               	lda f_datablk
  2660  b1fd f003               	beq +
  2661  b1ff 2001b0             	jsr wrdata
  2662  b202 a9fe00             +	lda #$fe
  2663  b205 201aa1             	jsr dirtyand
  2664  b208 2042b0             .map	jsr mapblock
  2665  b20b a55a               	lda f_datafb
  2666  b20d c5b2               	cmp fb
  2667  b20f f018               	beq .set
  2668  b211 a5b6               	lda mb
  2669  b213 f008               	beq .zero
  2670  b215 20e4af             	jsr fbuf_data
  2671  b218 20d2a1             	jsr rdb
  2672  b21b 800c               	bra .set
  2673  b21d a0fe01             .zero	ldy #510
  2674  b220 a90000             	lda #0
  2675  b223 9756               -	sta [f_iobuf],y
  2676  b225 88                 	dey
  2677  b226 88                 	dey
  2678  b227 10fa               	bpl -
  2679  b229 a5b2               .set	lda fb
  2680  b22b 855a               	sta f_datafb
  2681  b22d a5b6               	lda mb
  2682  b22f 855c               	sta f_datablk
  2683  b231 60                 	rts
  2684                          
  2685                          	!zone markgeeof
  2686                          markgeeof			; carry set if f_mark >= f_eof
  2687  b232 a554               	lda f_mark+2
  2688  b234 c550               	cmp f_eof+2
  2689  b236 d004               	bne +
  2690  b238 a552               	lda f_mark
  2691  b23a c54e               	cmp f_eof
  2692  b23c 60                 +	rts
  2693                          
  2694                          	!zone c_read
  2695                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2696  b23d a90000             	lda #0			; +7 trans_count (r)
  2697  b240 a00700             	ldy #7
  2698  b243 970c               	sta [parm],y
  2699  b245 203aae             	jsr reffcb
  2700  b248 a00200             	ldy #2
  2701  b24b a21400             	ldx #ubuf
  2702  b24e 2068a0             	jsr getptr
  2703  b251 a00500             	ldy #5
  2704  b254 b70c               	lda [parm],y
  2705  b256 85cc               	sta count
  2706  b258 64ca               	stz trans
  2707  b25a a543               	lda f_acc
  2708  b25c 290100             	and #$0001
  2709  b25f d004               	bne +
  2710  b261 a94e00             	lda #$4e
  2711  b264 60                 	rts
  2712  b265 2032b2             +	jsr markgeeof
  2713  b268 9008               	bcc +
  2714  b26a a5cc               	lda count
  2715  b26c f003               	beq ++
  2716  b26e a94c00             	lda #$4c
  2717  b271 60                 ++	rts
  2718  b272 a984b2             +	lda #readloop
  2719  b275 8520               	sta tryvec
  2720  b277 2010a0             	jsr trycall
  2721                          	!zone transout
  2722                          transout			; (A = the error) the transfer count into the table
  2723  b27a 48                 	pha
  2724  b27b a5ca               	lda trans
  2725  b27d a00700             	ldy #7
  2726  b280 970c               	sta [parm],y
  2727  b282 68                 	pla
  2728  b283 60                 	rts
  2729                          	!zone readloop
  2730                          readloop
  2731  b284 a5ca               	lda trans
  2732  b286 c5cc               	cmp count
  2733  b288 b03c               	bcs .done
  2734  b28a 2032b2             	jsr markgeeof
  2735  b28d b037               	bcs .done
  2736  b28f a553               	lda f_mark+1
  2737  b291 4a                 	lsr
  2738  b292 85b2               	sta fb
  2739  b294 64b4               	stz alloc_f
  2740  b296 20e5b1             	jsr loaddata
  2741  b299 a552               	lda f_mark
  2742  b29b 29ff01             	and #$01ff
  2743  b29e a8                 	tay
  2744  b29f e220               	+A8
  2745  b2a1 b756               	lda [f_iobuf],y
  2746  b2a3 a4ca               	ldy trans
  2747  b2a5 9714               	sta [ubuf],y
  2748  b2a7 85ce               	sta ch
  2749  b2a9 c220               	+A16
  2750  b2ab e6ca               	inc trans
  2751  b2ad e652               	inc f_mark
  2752  b2af d002               	bne +
  2753  b2b1 e654               	inc f_mark+2
  2754  b2b3 a544               +	lda f_nlm
  2755  b2b5 29ff00             	and #$00ff
  2756  b2b8 f0ca               	beq readloop
  2757  b2ba e220               	+A8
  2758  b2bc a5ce               	lda ch
  2759  b2be 2544               	and f_nlm
  2760  b2c0 c545               	cmp f_nlc
  2761  b2c2 c220               	+A16
  2762  b2c4 d0be               	bne readloop
  2763  b2c6 a90000             .done	lda #0
  2764  b2c9 60                 	rts
  2765                          
  2766                          	!zone c_write
  2767                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2768  b2ca a90000             	lda #0			; +7 trans_count (r)
  2769  b2cd a00700             	ldy #7
  2770  b2d0 970c               	sta [parm],y
  2771  b2d2 203aae             	jsr reffcb
  2772  b2d5 a00200             	ldy #2
  2773  b2d8 a21400             	ldx #ubuf
  2774  b2db 2068a0             	jsr getptr
  2775  b2de a00500             	ldy #5
  2776  b2e1 b70c               	lda [parm],y
  2777  b2e3 85cc               	sta count
  2778  b2e5 64ca               	stz trans
  2779  b2e7 a543               	lda f_acc
  2780  b2e9 290200             	and #$0002
  2781  b2ec d004               	bne +
  2782  b2ee a94e00             	lda #$4e
  2783  b2f1 60                 	rts
  2784  b2f2 a9fdb2             +	lda #writeloop
  2785  b2f5 8520               	sta tryvec
  2786  b2f7 2010a0             	jsr trycall
  2787  b2fa 4c7ab2             	jmp transout
  2788                          	!zone writeloop
  2789                          writeloop
  2790  b2fd a5ca               	lda trans
  2791  b2ff c5cc               	cmp count
  2792  b301 b061               	bcs .done
  2793  b303 a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2794  b305 c9ff00             	cmp #$00ff
  2795  b308 d00b               	bne +
  2796  b30a a552               	lda f_mark
  2797  b30c c9ffff             	cmp #$ffff
  2798  b30f d004               	bne +
  2799  b311 a94d00             	lda #$4d
  2800  b314 60                 	rts
  2801  b315 a553               +	lda f_mark+1
  2802  b317 4a                 	lsr
  2803  b318 85b2               	sta fb
  2804  b31a a90100             	lda #1
  2805  b31d 85b4               	sta alloc_f
  2806  b31f 20e5b1             	jsr loaddata
  2807  b322 a4ca               	ldy trans
  2808  b324 e220               	+A8
  2809  b326 b714               	lda [ubuf],y
  2810  b328 85ce               	sta ch
  2811  b32a c220               	+A16
  2812  b32c a552               	lda f_mark
  2813  b32e 29ff01             	and #$01ff
  2814  b331 a8                 	tay
  2815  b332 e220               	+A8
  2816  b334 a5ce               	lda ch
  2817  b336 9756               	sta [f_iobuf],y
  2818  b338 c220               	+A16
  2819  b33a a90100             	lda #$01
  2820  b33d 2011a1             	jsr dirtyor
  2821  b340 e6ca               	inc trans
  2822  b342 e652               	inc f_mark
  2823  b344 d002               	bne +
  2824  b346 e654               	inc f_mark+2
  2825  b348 a550               +	lda f_eof+2		; past the end: the end moves
  2826  b34a c554               	cmp f_mark+2
  2827  b34c d004               	bne +
  2828  b34e a54e               	lda f_eof
  2829  b350 c552               	cmp f_mark
  2830  b352 b0a9               +	bcs writeloop
  2831  b354 a552               	lda f_mark
  2832  b356 854e               	sta f_eof
  2833  b358 a554               	lda f_mark+2
  2834  b35a 8550               	sta f_eof+2
  2835  b35c a90400             	lda #$04
  2836  b35f 2011a1             	jsr dirtyor
  2837  b362 8099               	bra writeloop
  2838  b364 a5cc               .done	lda count
  2839  b366 f006               	beq +
  2840  b368 a90400             	lda #$04		; (the modification date)
  2841  b36b 2011a1             	jsr dirtyor
  2842  b36e a90000             +	lda #0
  2843  b371 60                 	rts
  2844                          
  2845                          	!zone c_flush
  2846                          c_flush				; $CD: +1 ref_num (0 = all)
  2847  b372 a00100             	ldy #1
  2848  b375 b70c               	lda [parm],y
  2849  b377 29ff00             	and #$00ff
  2850  b37a d032               	bne .one
  2851  b37c a20000             	ldx #0
  2852  b37f 86c2               .all	stx v5
  2853  b381 bd0019             	lda FCBT,x
  2854  b384 29ff00             	and #$00ff
  2855  b387 f015               	beq .next
  2856  b389 8a                 	txa
  2857  b38a 4a                 	lsr
  2858  b38b 4a                 	lsr
  2859  b38c 4a                 	lsr
  2860  b38d 4a                 	lsr
  2861  b38e 4a                 	lsr
  2862  b38f 1a                 	inc
  2863  b390 20edad             	jsr getfcb
  2864  b393 2052af             	jsr flushfcb
  2865  b396 2025ae             	jsr putfcb
  2866  b399 a9ffff             	lda #$ffff
  2867  b39c 8502               	sta curfcb
  2868  b39e a5c2               .next	lda v5
  2869  b3a0 18                 	clc
  2870  b3a1 692000             	adc #32
  2871  b3a4 aa                 	tax
  2872  b3a5 e00001             	cpx #256
  2873  b3a8 d0d5               	bne .all
  2874  b3aa a90000             	lda #0
  2875  b3ad 60                 	rts
  2876  b3ae 20edad             .one	jsr getfcb
  2877  b3b1 b004               	bcs +
  2878  b3b3 a94300             	lda #$43
  2879  b3b6 60                 	rts
  2880  b3b7 4c52af             +	jmp flushfcb
  2881                          
  2882                          	!zone c_close
  2883                          c_close				; $CC: +1 ref_num (0 = all)
  2884  b3ba a00100             	ldy #1
  2885  b3bd b70c               	lda [parm],y
  2886  b3bf 29ff00             	and #$00ff
  2887  b3c2 d044               	bne .one
  2888  b3c4 64c4               	stz v6			; err
  2889  b3c6 a20000             	ldx #0
  2890  b3c9 86c2               .all	stx v5
  2891  b3cb bd0019             	lda FCBT,x
  2892  b3ce 29ff00             	and #$00ff
  2893  b3d1 f026               	beq .next
  2894  b3d3 8a                 	txa
  2895  b3d4 4a                 	lsr
  2896  b3d5 4a                 	lsr
  2897  b3d6 4a                 	lsr
  2898  b3d7 4a                 	lsr
  2899  b3d8 4a                 	lsr
  2900  b3d9 1a                 	inc
  2901  b3da 20edad             	jsr getfcb
  2902  b3dd a952af             	lda #flushfcb
  2903  b3e0 8520               	sta tryvec
  2904  b3e2 2010a0             	jsr trycall
  2905  b3e5 a6c4               	ldx v6
  2906  b3e7 d002               	bne +
  2907  b3e9 85c4               	sta v6
  2908  b3eb e220               +	+A8
  2909  b3ed 6440               	stz f_used
  2910  b3ef c220               	+A16
  2911  b3f1 2025ae             	jsr putfcb
  2912  b3f4 a9ffff             	lda #$ffff
  2913  b3f7 8502               	sta curfcb
  2914  b3f9 a5c2               .next	lda v5
  2915  b3fb 18                 	clc
  2916  b3fc 692000             	adc #32
  2917  b3ff aa                 	tax
  2918  b400 e00001             	cpx #256
  2919  b403 d0c4               	bne .all
  2920  b405 a5c4               	lda v6
  2921  b407 60                 	rts
  2922  b408 20edad             .one	jsr getfcb
  2923  b40b b004               	bcs +
  2924  b40d a94300             	lda #$43
  2925  b410 60                 	rts
  2926  b411 e220               +	+A8
  2927  b413 6440               	stz f_used		; (closed even if the flush fails)
  2928  b415 c220               	+A16
  2929  b417 4c52af             	jmp flushfcb
  2930                          
  2931                          	!zone c_setmark
  2932                          c_setmark			; $CE: +1 ref_num, +2 position
  2933  b41a 203aae             	jsr reffcb
  2934  b41d 203cb4             	jsr parm24
  2935  b420 a550               	lda f_eof+2
  2936  b422 c5c8               	cmp v8
  2937  b424 d004               	bne +
  2938  b426 a54e               	lda f_eof
  2939  b428 c5c6               	cmp v7
  2940  b42a b004               +	bcs +
  2941  b42c a94d00             	lda #$4d
  2942  b42f 60                 	rts
  2943  b430 a5c6               +	lda v7
  2944  b432 8552               	sta f_mark
  2945  b434 a5c8               	lda v8
  2946  b436 8554               	sta f_mark+2
  2947  b438 a90000             	lda #0
  2948  b43b 60                 	rts
  2949                          
  2950                          	!zone parm24
  2951                          parm24				; v8:v7 = the 3 byte value at +2
  2952  b43c a00200             	ldy #2
  2953  b43f b70c               	lda [parm],y
  2954  b441 85c6               	sta v7
  2955  b443 a00400             	ldy #4
  2956  b446 b70c               	lda [parm],y
  2957  b448 29ff00             	and #$00ff
  2958  b44b 85c8               	sta v8
  2959  b44d 60                 	rts
  2960                          
  2961                          	!zone out24
  2962                          out24				; the 3 byte value v8:v7 to +2
  2963  b44e a5c6               	lda v7
  2964  b450 a00200             	ldy #2
  2965  b453 970c               	sta [parm],y
  2966  b455 e220               	+A8
  2967  b457 a5c8               	lda v8
  2968  b459 a00400             	ldy #4
  2969  b45c 970c               	sta [parm],y
  2970  b45e c220               	+A16
  2971  b460 a90000             	lda #0
  2972  b463 60                 	rts
  2973                          
  2974                          	!zone c_getmark
  2975                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2976  b464 203aae             	jsr reffcb
  2977  b467 a552               	lda f_mark
  2978  b469 85c6               	sta v7
  2979  b46b a554               	lda f_mark+2
  2980  b46d 85c8               	sta v8
  2981  b46f 80dd               	bra out24
  2982                          
  2983                          	!zone c_geteof
  2984                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2985  b471 203aae             	jsr reffcb
  2986  b474 a54e               	lda f_eof
  2987  b476 85c6               	sta v7
  2988  b478 a550               	lda f_eof+2
  2989  b47a 85c8               	sta v8
  2990  b47c 80d0               	bra out24
  2991                          
  2992                          	!zone c_seteof
  2993                          c_seteof			; $D0: +1 ref_num, +2 eof
  2994  b47e 203aae             	jsr reffcb
  2995  b481 a543               	lda f_acc
  2996  b483 290200             	and #$0002
  2997  b486 d004               	bne +
  2998  b488 a94e00             	lda #$4e
  2999  b48b 60                 	rts
  3000  b48c 203cb4             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  3001  b48f a5c8               	lda v8
  3002  b491 c550               	cmp f_eof+2
  3003  b493 d004               	bne +
  3004  b495 a5c6               	lda v7
  3005  b497 c54e               	cmp f_eof
  3006  b499 9003               +	bcc +
  3007  b49b 4c1cb5             	jmp .set
  3008  b49e 2052af             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  3009  b4a1 a5c6               	lda v7			; always stays)
  3010  b4a3 18                 	clc
  3011  b4a4 69ff01             	adc #511
  3012  b4a7 85d0               	sta dv0
  3013  b4a9 a5c8               	lda v8
  3014  b4ab 690000             	adc #0
  3015  b4ae 85d2               	sta dv1
  3016  b4b0 2023a1             	jsr div512
  3017  b4b3 d003               	bne +
  3018  b4b5 a90100             	lda #1
  3019  b4b8 85b8               +	sta v0			; keep
  3020  b4ba a54e               	lda f_eof
  3021  b4bc 18                 	clc
  3022  b4bd 69ff01             	adc #511
  3023  b4c0 85d0               	sta dv0
  3024  b4c2 a550               	lda f_eof+2
  3025  b4c4 690000             	adc #0
  3026  b4c7 85d2               	sta dv1
  3027  b4c9 2023a1             	jsr div512
  3028  b4cc 85ba               	sta v1			; have
  3029  b4ce a5b8               	lda v0
  3030  b4d0 85bc               	sta v2			; fb
  3031  b4d2 a5bc               .l	lda v2
  3032  b4d4 c5ba               	cmp v1
  3033  b4d6 b03a               	bcs .done
  3034  b4d8 85b2               	sta fb
  3035  b4da 64b4               	stz alloc_f
  3036  b4dc 2042b0             	jsr mapblock
  3037  b4df a5b6               	lda mb
  3038  b4e1 f02b               	beq .next
  3039  b4e3 20bea5             	jsr release
  3040  b4e6 a5bc               	lda v2
  3041  b4e8 29ff00             	and #$00ff
  3042  b4eb 18                 	clc
  3043  b4ec 690002             	adc #512
  3044  b4ef a8                 	tay
  3045  b4f0 e220               	+A8
  3046  b4f2 a900               	lda #0
  3047  b4f4 9756               	sta [f_iobuf],y
  3048  b4f6 c220               	+A16
  3049  b4f8 98                 	tya
  3050  b4f9 18                 	clc
  3051  b4fa 690001             	adc #256
  3052  b4fd a8                 	tay
  3053  b4fe e220               	+A8
  3054  b500 a900               	lda #0
  3055  b502 9756               	sta [f_iobuf],y
  3056  b504 c220               	+A16
  3057  b506 a90200             	lda #$02
  3058  b509 2011a1             	jsr dirtyor
  3059  b50c c64a               	dec f_bused
  3060  b50e e6bc               .next	inc v2
  3061  b510 80c0               	bra .l
  3062  b512 2052af             .done	jsr flushfcb
  3063  b515 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  3064  b518 855a               	sta f_datafb
  3065  b51a 645c               	stz f_datablk
  3066  b51c a5c6               .set	lda v7
  3067  b51e 854e               	sta f_eof
  3068  b520 a5c8               	lda v8
  3069  b522 8550               	sta f_eof+2
  3070  b524 a554               	lda f_mark+2		; mark > eof: mark = eof
  3071  b526 c5c8               	cmp v8
  3072  b528 d004               	bne +
  3073  b52a a552               	lda f_mark
  3074  b52c c5c6               	cmp v7
  3075  b52e f00a               +	beq +
  3076  b530 9008               	bcc +
  3077  b532 a5c6               	lda v7
  3078  b534 8552               	sta f_mark
  3079  b536 a5c8               	lda v8
  3080  b538 8554               	sta f_mark+2
  3081  b53a a90400             +	lda #$04
  3082  b53d 2011a1             	jsr dirtyor
  3083  b540 a90000             	lda #0
  3084  b543 60                 	rts
  3085                          
  3086                          	!zone c_setbuf
  3087                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  3088  b544 203aae             	jsr reffcb
  3089  b547 a00200             	ldy #2
  3090  b54a a21400             	ldx #ubuf
  3091  b54d 2068a0             	jsr getptr
  3092  b550 a00000             	ldy #0
  3093  b553 b756               -	lda [f_iobuf],y
  3094  b555 9714               	sta [ubuf],y
  3095  b557 c8                 	iny
  3096  b558 c8                 	iny
  3097  b559 c00004             	cpy #1024
  3098  b55c d0f5               	bne -
  3099  b55e a514               	lda ubuf
  3100  b560 8556               	sta f_iobuf
  3101  b562 a516               	lda ubuf+2
  3102  b564 8558               	sta f_iobuf+2
  3103  b566 a90000             	lda #0
  3104  b569 60                 	rts
  3105                          
  3106                          	!zone c_getbuf
  3107                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  3108  b56a 203aae             	jsr reffcb
  3109  b56d a556               	lda f_iobuf
  3110  b56f 85c6               	sta v7
  3111  b571 a558               	lda f_iobuf+2
  3112  b573 85c8               	sta v8
  3113  b575 4c4eb4             	jmp out24
  3114                          
  3115                          	!zone core_end
  3116                          core_end
