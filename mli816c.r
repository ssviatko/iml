
; ******** Source: mli816c.a
     1                          ; IML MLI for the 65816 (see docs/mli.md), part 2: the MLI itself, in bank $1D above the
     2                          ; BASIC code (CORE, from the Makefile), and at its end the ROM filer and CATALOG (with
     3                          ; their own conventions and RAM: see there). The MLI is a port of prodos.c, routine for routine: the same
     4                          ; routine names (fullpath, lookup, alloc, release, mapblock, loaddata, flushfcb ...), the
     5                          ; same logic, the same errors and the same blocks on the disk.
     6                          ;
     7                          ; Conventions inside the MLI: native mode, D = MLIDP ($1100), DB = $00 (so the work blocks,
     8                          ; the FCBs and the prefix are plain absolute addresses), A, X and Y 16 bits wide at every
     9                          ; JSR/RTS boundary. Constant tables in this bank are read with long addressing (CBL+label).
    10                          ;
    11                          ; Errors: the C routines return an error that every caller passes straight back; here a
    12                          ; routine that fails JMPs to throw with the error in A, which unwinds the stack to the
    13                          ; innermost catch: the call dispatcher (mli_done), or trycall where the C code carries on
    14                          ; after an error (CLOSE of every file) or has something left to do (READ/WRITE store the
    15                          ; transfer count). Routines that C lets return an error to be looked at (lookup, blkread)
    16                          ; return it in A, with Z set if it's 0.
    17                          ;
    18                          ; RAM (the MLI's; docs/mli.md): $1100-$11FF this direct page, $1300-$1BFF the buffers below. Nothing
    19                          ; else is touched but the caller's stack, its parameter table, buffers and I/O buffers.
    20                          
    21                          	!to "mli816c.bin", plain
    22                          	!cpu 65816
    23                          
    24                          CBL		= $1d0000		; this bank: CBL+label is a label's long address
    25                          MLIDP		= $1100			; the direct page
    26                          DPB		= MLIDP			; DPB+var: a direct page variable as an absolute address
    27                          
    28                          ; the work blocks and tables (bank 0)
    29                          BLK		= $1300			; g_blk: directory and general work block
    30                          BLK2		= $1500			; g_blk2: the bitmap, a master index
    31                          VBLK		= $1700			; g_vblk: the volume directory key block (volinfo)
    32                          FCBT		= $1900			; 8 FCBs of 32 bytes
    33                          PREFIX		= $1a00			; g_prefix: counted, "/VOL/DIR/" or empty (66 bytes)
    34                          PATH		= $1a44			; g_path: the full path being worked on (66)
    35                          OLD		= $1a88			; RENAME: the old full path (66)
    36                          ENT		= $1acc			; the entry lookup found (39 bytes, to $1af2)
    37                          
    38                          ; the block device and the clock (memio_driver.h)
    39                          IOB_READ	= $1bfc90
    40                          IOB_WRITE	= $1bfc91
    41                          IOB_DEVICE	= $1bfc92
    42                          IOB_BLOCK	= $1bfc93
    43                          IOB_ADDRESS	= $1bfc95
    44                          IOB_ERROR	= $1bfc99
    45                          IOC_HOUR	= $1bfcaa		; (and the minute after it)
    46                          IOC_MONTH	= $1bfcad		; 0-11
    47                          IOC_DOM		= $1bfcae
    48                          IOC_YEAR	= $1bfcaf		; 2 bytes
    49                          IOC_UPDATE	= $1bfcb2
    50                          
    51                          MAGIC		= $d5a7			; at mlimagic once the MLI has set itself up (the
    52                          					; monitor clears it at power on and reset)
    53                          
    54                          ; ---------------------------------------------------------------- direct page ($1100)
    55                          
    56                          savesp		= $00			; S for throw: the innermost catch frame
    57                          curfcb		= $02			; the FCB in f: its offset in FCBT ($FFFF = none)
    58                          errw		= $04			; the error being returned (a word)
    59                          callno		= $06
    60                          ret		= $08			; (3+1) the caller's return address -> the inline bytes
    61                          parm		= $0c			; (3+1) the parameter table
    62                          pp		= $10			; (3+1) a pathname
    63                          ubuf		= $14			; (3+1) a caller's buffer
    64                          io_dev		= $18			; the block I/O: device,
    65                          io_blk		= $1a			; block,
    66                          io_buf		= $1c			; (3+1) and buffer
    67                          tryvec		= $20			; trycall: the routine
    68                          ep		= $22			; an entry (bank 0): (ep),y
    69                          pos		= $24			; nextname: where it is in PATH
    70                          vb_bm		= $26			; volinfo: the bitmap's first block
    71                          vb_total	= $28			; and the volume's size
    72                          ; lookup's result (look_t)
    73                          r_dev		= $2a
    74                          r_isvol		= $2c
    75                          r_dirkey	= $2e
    76                          r_block		= $30
    77                          r_entno		= $32
    78                          ; low level scratch (block, bitmap and entry helpers)
    79                          t0		= $34
    80                          t1		= $36
    81                          t2		= $38
    82                          t3		= $3a
    83                          t4		= $3c
    84                          t5		= $3e
    85                          ; f: a copy of the FCB being worked on (fcb_t)
    86                          f		= $40
    87                          F_USED		= 0
    88                          F_DEV		= 1
    89                          F_STOR		= 2
    90                          F_ACC		= 3
    91                          F_NLM		= 4
    92                          F_NLC		= 5
    93                          F_DIRTY		= 6
    94                          F_ENTNO		= 7
    95                          F_KEY		= 8
    96                          F_BUSED		= 10
    97                          F_DIRBLK	= 12
    98                          F_EOF		= 14			; 4 bytes (24 bits used)
    99                          F_MARK		= 18			; 4 bytes
   100                          F_IOBUF		= 22			; 4 bytes
   101                          F_DATAFB	= 26			; the file block in the data buffer ($FFFF = none)
   102                          F_DATABLK	= 28
   103                          F_IDXBLK	= 30
   104                          f_used		= f+F_USED
   105                          f_dev		= f+F_DEV
   106                          f_stor		= f+F_STOR
   107                          f_acc		= f+F_ACC
   108                          f_nlm		= f+F_NLM
   109                          f_nlc		= f+F_NLC
   110                          f_dirty		= f+F_DIRTY
   111                          f_entno		= f+F_ENTNO
   112                          f_key		= f+F_KEY
   113                          f_bused		= f+F_BUSED
   114                          f_dirblk	= f+F_DIRBLK
   115                          f_eof		= f+F_EOF
   116                          f_mark		= f+F_MARK
   117                          f_iobuf		= f+F_IOBUF
   118                          f_datafb	= f+F_DATAFB
   119                          f_datablk	= f+F_DATABLK
   120                          f_idxblk	= f+F_IDXBLK
   121                          name		= $60			; (16) a counted name
   122                          rname		= $70			; (16) lookup: the last name in the path
   123                          newname		= $80			; (16) RENAME
   124                          info		= $90			; (16) GET_FILE_INFO's results, as in the table at +4
   125                          when		= $a0			; (4) a date and time
   126                          ; mid level scratch (lookup, freeslot, freefile, mapblock, loaddata, flushfcb)
   127                          w0		= $a4
   128                          w1		= $a6
   129                          w2		= $a8
   130                          w3		= $aa
   131                          w4		= $ac
   132                          w5		= $ae
   133                          w6		= $b0
   134                          fb		= $b2			; mapblock/loaddata: the file block,
   135                          alloc_f		= $b4			; allocate it?
   136                          mb		= $b6			; mapblock's result
   137                          ; the calls' own
   138                          v0		= $b8
   139                          v1		= $ba
   140                          v2		= $bc
   141                          v3		= $be
   142                          v4		= $c0
   143                          v5		= $c2
   144                          v6		= $c4
   145                          v7		= $c6
   146                          v8		= $c8
   147                          trans		= $ca
   148                          count		= $cc
   149                          ch		= $ce
   150                          dv0		= $d0			; div512
   151                          dv1		= $d2
   152                          s0		= $d4			; stamp
   153                          s1		= $d6
   154                          mlimagic	= $fe
   155                          
   156                          ; ---------------------------------------------------------------- width macros
   157                          
   158                          !macro A8 {
   159                          	sep #$20
   160                          	!as
   161                          }
   162                          !macro A16 {
   163                          	rep #$20
   164                          	!al
   165                          }
   166                          !macro AXY8 {
   167                          	sep #$30
   168                          	!as
   169                          	!rs
   170                          }
   171                          !macro AXY16 {
   172                          	rep #$30
   173                          	!al
   174                          	!rl
   175                          }
   176                          !macro THROWNZ {			; A nonzero (Z clear): throw it
   177                          	beq .ok
   178                          	jmp throw
   179                          .ok
   180                          }
   181                          
   182                          	* = CORE & $ffff
   183                          
   184                          ; ---------------------------------------------------------------- the entry
   185                          
   186                          	!zone core_mli
   187                          core_mli			; +0: the MLI. Entered by JML (from the header in bank $1C) with the
   188                          				; caller's JSL return address on the stack, in any mode
   189  ab00 08                 	php			; the caller's P
   190  ab01 18                 	clc
   191  ab02 fb                 	xce			; native; C = the caller's E
   192  ab03 08                 	php			; (P with C = E, and the caller's widths)
   193  ab04 c238               	rep #$38		; 16 bit A/X/Y, binary arithmetic (the caller's D flag comes
   194                          	!al			; back with its P)
   195                          	!rl
   196  ab06 da                 	phx
   197  ab07 5a                 	phy
   198  ab08 0b                 	phd
   199  ab09 8b                 	phb
   200                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   201  ab0a a90011             	lda #MLIDP
   202  ab0d 5b                 	tcd
   203  ab0e f40000             	pea $0000
   204  ab11 ab                 	plb
   205  ab12 ab                 	plb
   206  ab13 a5fe               	lda mlimagic
   207  ab15 c9a7d5             	cmp #MAGIC
   208  ab18 f003               	beq +
   209  ab1a 20adab             	jsr mliinit
   210  ab1d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   211  ab1f 8508               	sta ret
   212  ab21 a30c               	lda 12,s
   213  ab23 29ff00             	and #$00ff
   214  ab26 850a               	sta ret+2
   215  ab28 a30a               	lda 10,s
   216  ab2a 18                 	clc
   217  ab2b 690400             	adc #4			; return past them
   218  ab2e 830a               	sta 10,s
   219  ab30 a00100             	ldy #1
   220  ab33 b708               	lda [ret],y
   221  ab35 29ff00             	and #$00ff
   222  ab38 8506               	sta callno
   223  ab3a c8                 	iny
   224  ab3b b708               	lda [ret],y
   225  ab3d 850c               	sta parm
   226  ab3f a00400             	ldy #4
   227  ab42 b708               	lda [ret],y
   228  ab44 29ff00             	and #$00ff
   229  ab47 850e               	sta parm+2
   230  ab49 a9ffff             	lda #$ffff
   231  ab4c 8502               	sta curfcb
   232  ab4e a506               	lda callno
   233  ab50 38                 	sec
   234  ab51 e9c000             	sbc #$c0
   235  ab54 9021               	bcc .badcall
   236  ab56 c91400             	cmp #$14
   237  ab59 b01c               	bcs .badcall
   238  ab5b aa                 	tax
   239  ab5c e220               	+A8
   240  ab5e a70c               	lda [parm]		; the parameter count
   241  ab60 df54ac1d           	cmp+3 CBL+pcounts,x
   242  ab64 c220               	+A16
   243  ab66 d014               	bne .badcount
   244  ab68 8a                 	txa
   245  ab69 0a                 	asl
   246  ab6a aa                 	tax
   247  ab6b f47eab             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   248  ab6e 3b                 	tsc
   249  ab6f 8500               	sta savesp
   250  ab71 fc2cac             	jsr (calltab,x)		; A = the error
   251  ab74 7a                 	ply			; (the catch frame)
   252  ab75 8008               	bra mli_done
   253                          .badcall
   254  ab77 a90100             	lda #$01
   255  ab7a 8003               	bra mli_done
   256                          .badcount
   257  ab7c a90400             	lda #$04
   258                          
   259                          	!zone mli_done
   260                          mli_done			; A = the error
   261  ab7f c230               	+AXY16
   262  ab81 29ff00             	and #$00ff
   263  ab84 8504               	sta errw
   264  ab86 a602               	ldx curfcb		; an FCB that was being worked on goes back
   265  ab88 3003               	bmi +
   266  ab8a 2025ba             	jsr putfcb
   267  ab8d e220               +	+A8			; the caller's P: carry set and Z clear on an error, else
   268  ab8f a309               	lda 9,s			; carry clear and Z set; N clear
   269  ab91 297c               	and #$7c
   270  ab93 a604               	ldx errw
   271  ab95 d004               	bne +
   272  ab97 0902               	ora #$02
   273  ab99 8002               	bra ++
   274  ab9b 0901               +	ora #$01
   275  ab9d 8309               ++	sta 9,s
   276  ab9f c220               	+A16
   277  aba1 ab                 	plb
   278  aba2 2b                 	pld
   279  aba3 7a                 	ply
   280  aba4 fa                 	plx
   281  aba5 28                 	plp			; the caller's widths,
   282  aba6 fb                 	xce			; and mode
   283  aba7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   284  abab 28                 	plp
   285  abac 6b                 	rtl
   286                          
   287                          	!zone mliinit
   288                          mliinit				; the first call since power on or reset: nothing open, no prefix
   289  abad a2fe00             	ldx #254
   290  abb0 9e0019             -	stz FCBT,x
   291  abb3 ca                 	dex
   292  abb4 ca                 	dex
   293  abb5 10f9               	bpl -
   294  abb7 a9a7d5             	lda #MAGIC
   295  abba 85fe               	sta mlimagic
   296                          	; (falls into bootprefix)
   297                          
   298                          	!zone bootprefix
   299                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   300  abbc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   301  abbf 643c               	stz t4
   302  abc1 a53c               .d	lda t4
   303  abc3 8518               	sta io_dev
   304  abc5 a90200             	lda #2
   305  abc8 2010ae             	jsr rd_blk_nt
   306  abcb d008               	bne .next
   307  abcd a90013             	lda #BLK
   308  abd0 201caf             	jsr isvolhdr
   309  abd3 b00a               	bcs .found
   310  abd5 e63c               .next	inc t4
   311  abd7 a53c               	lda t4
   312  abd9 c91000             	cmp #16
   313  abdc d0e3               	bne .d
   314  abde 60                 	rts
   315  abdf e230               .found	+AXY8			; (ep: the header)
   316  abe1 b222               	lda (ep)
   317  abe3 290f               	and #$0f
   318  abe5 aa                 	tax
   319  abe6 e8                 	inx
   320  abe7 e8                 	inx
   321  abe8 8e001a             	stx PREFIX
   322  abeb a92f               	lda #'/'
   323  abed 8d011a             	sta PREFIX+1
   324  abf0 9d001a             	sta PREFIX,x
   325  abf3 a001               	ldy #1
   326  abf5 98                 -	tya
   327  abf6 1a                 	inc
   328  abf7 cd001a             	cmp PREFIX
   329  abfa f008               	beq +
   330  abfc b122               	lda (ep),y
   331  abfe 99011a             	sta PREFIX+1,y
   332  ac01 c8                 	iny
   333  ac02 80f1               	bra -
   334  ac04 c230               +	+AXY16
   335  ac06 60                 	rts
   336                          
   337                          	!zone throw
   338                          throw				; A = the error: back to the innermost catch (with A = the error)
   339  ac07 c230               	+AXY16
   340  ac09 29ff00             	and #$00ff
   341  ac0c a600               	ldx savesp
   342  ac0e 9a                 	txs
   343  ac0f 60                 	rts
   344                          
   345                          	!zone trycall
   346                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   347  ac10 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   348  ac12 48                 	pha
   349  ac13 f422ac             	pea .caught-1
   350  ac16 3b                 	tsc
   351  ac17 8500               	sta savesp
   352  ac19 2029ac             	jsr .go
   353  ac1c aa                 	tax
   354  ac1d 68                 	pla			; (the catch frame)
   355  ac1e 68                 	pla
   356  ac1f 8500               	sta savesp
   357  ac21 8a                 	txa
   358  ac22 60                 	rts
   359                          .caught
   360  ac23 aa                 	tax
   361  ac24 68                 	pla
   362  ac25 8500               	sta savesp
   363  ac27 8a                 	txa
   364  ac28 60                 	rts
   365                          .go
   366  ac29 6c2011             	jmp (DPB+tryvec)
   367                          
   368                          	!zone calltab
   369                          calltab
   370  ac2c 3ab32ab59cb508b8...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   371  ac3a c5b94bba44bb3dbe...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   372  ac4a 64c07ec071c044c1...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   373                          	!zone pcounts
   374                          pcounts
   375  ac54 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   376                          
   377                          ; ---------------------------------------------------------------- little helpers
   378                          
   379                          	!zone getptr
   380                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   381  ac68 b70c               	lda [parm],y		; the 3 byte pointer there into it
   382  ac6a 9500               	sta 0,x
   383  ac6c c8                 	iny
   384  ac6d c8                 	iny
   385  ac6e b70c               	lda [parm],y
   386  ac70 29ff00             	and #$00ff
   387  ac73 9502               	sta 2,x
   388  ac75 60                 	rts
   389                          
   390                          	!zone entoff
   391  ac76 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   392                          	!zone bitmask
   393  ac90 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   394                          
   395                          	!zone setep
   396                          setep				; ep = entry X (1-13) of the block at A (entry())
   397  ac98 853e               	sta t5
   398  ac9a 8a                 	txa
   399  ac9b 0a                 	asl
   400  ac9c aa                 	tax
   401  ac9d bf74ac1d           	lda CBL+entoff-2,x
   402  aca1 18                 	clc
   403  aca2 653e               	adc t5
   404  aca4 8522               	sta ep
   405  aca6 60                 	rts
   406                          
   407                          	!zone copyent
   408                          copyent				; ENT = the entry at ep
   409  aca7 e220               	+A8
   410  aca9 a00000             	ldy #0
   411  acac b122               -	lda (ep),y
   412  acae 99cc1a             	sta ENT,y
   413  acb1 c8                 	iny
   414  acb2 c02700             	cpy #39
   415  acb5 d0f5               	bne -
   416  acb7 c220               	+A16
   417  acb9 60                 	rts
   418                          
   419                          	!zone zent
   420                          zent				; zero the entry at ep
   421  acba e220               	+A8
   422  acbc a900               	lda #0
   423  acbe a02600             	ldy #38
   424  acc1 9122               -	sta (ep),y
   425  acc3 88                 	dey
   426  acc4 10fb               	bpl -
   427  acc6 c220               	+A16
   428  acc8 60                 	rts
   429                          
   430                          	!zone clrname
   431                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   432  acc9 e220               	+A8
   433  accb a900               	lda #0
   434  accd a00f00             	ldy #15
   435  acd0 9122               -	sta (ep),y
   436  acd2 88                 	dey
   437  acd3 d0fb               	bne -
   438  acd5 c220               	+A16
   439  acd7 60                 	rts
   440                          
   441                          	!zone putname
   442                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   443  acd8 e220               	+A8
   444  acda b500               	lda 0,x
   445  acdc f00f               	beq +
   446  acde 8534               	sta t0
   447  ace0 a00100             	ldy #1
   448  ace3 b501               -	lda 1,x
   449  ace5 9122               	sta (ep),y
   450  ace7 e8                 	inx
   451  ace8 c8                 	iny
   452  ace9 c634               	dec t0
   453  aceb d0f6               	bne -
   454  aced c220               +	+A16
   455  acef 60                 	rts
   456                          
   457                          	!zone putwhen
   458                          putwhen				; when (date, time) into the entry at ep, +Y
   459  acf0 a5a0               	lda when
   460  acf2 9122               	sta (ep),y
   461  acf4 c8                 	iny
   462  acf5 c8                 	iny
   463  acf6 a5a2               	lda when+2
   464  acf8 9122               	sta (ep),y
   465  acfa 60                 	rts
   466                          
   467                          	!zone zblk
   468                          zblk				; zero BLK / BLK2
   469  acfb a2fe01             	ldx #510
   470  acfe 9e0013             -	stz BLK,x
   471  ad01 ca                 	dex
   472  ad02 ca                 	dex
   473  ad03 10f9               	bpl -
   474  ad05 60                 	rts
   475                          	!zone zblk2
   476                          zblk2
   477  ad06 a2fe01             	ldx #510
   478  ad09 9e0015             -	stz BLK2,x
   479  ad0c ca                 	dex
   480  ad0d ca                 	dex
   481  ad0e 10f9               	bpl -
   482  ad10 60                 	rts
   483                          
   484                          	!zone dirtyor
   485                          dirtyor				; f_dirty |= A
   486  ad11 e220               	+A8
   487  ad13 0546               	ora f_dirty
   488  ad15 8546               	sta f_dirty
   489  ad17 c220               	+A16
   490  ad19 60                 	rts
   491                          	!zone dirtyand
   492                          dirtyand			; f_dirty &= A
   493  ad1a e220               	+A8
   494  ad1c 2546               	and f_dirty
   495  ad1e 8546               	sta f_dirty
   496  ad20 c220               	+A16
   497  ad22 60                 	rts
   498                          
   499                          	!zone div512
   500                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   501  ad23 a5d2               	lda dv1
   502  ad25 0a                 	asl
   503  ad26 0a                 	asl
   504  ad27 0a                 	asl
   505  ad28 0a                 	asl
   506  ad29 0a                 	asl
   507  ad2a 0a                 	asl
   508  ad2b 0a                 	asl
   509  ad2c 85d2               	sta dv1
   510  ad2e a5d0               	lda dv0
   511  ad30 eb                 	xba
   512  ad31 29ff00             	and #$00ff
   513  ad34 4a                 	lsr
   514  ad35 05d2               	ora dv1
   515  ad37 60                 	rts
   516                          
   517                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   518                          ; day, hour << 8 | minute)
   519                          	!zone stamp
   520                          stamp
   521  ad38 e220               	+A8
   522  ad3a 8fb2fc1b           	sta IOC_UPDATE
   523  ad3e c220               	+A16
   524  ad40 afaffc1b           	lda IOC_YEAR
   525  ad44 c96400             -	cmp #100
   526  ad47 9005               	bcc +
   527  ad49 e96400             	sbc #100
   528  ad4c 80f6               	bra -
   529  ad4e eb                 +	xba
   530  ad4f 2900ff             	and #$ff00
   531  ad52 0a                 	asl
   532  ad53 85d4               	sta s0
   533  ad55 afadfc1b           	lda IOC_MONTH
   534  ad59 29ff00             	and #$00ff
   535  ad5c 1a                 	inc
   536  ad5d 0a                 	asl
   537  ad5e 0a                 	asl
   538  ad5f 0a                 	asl
   539  ad60 0a                 	asl
   540  ad61 0a                 	asl
   541  ad62 05d4               	ora s0
   542  ad64 85d4               	sta s0
   543  ad66 afaefc1b           	lda IOC_DOM
   544  ad6a 29ff00             	and #$00ff
   545  ad6d 05d4               	ora s0
   546  ad6f 85a0               	sta when
   547  ad71 afaafc1b           	lda IOC_HOUR		; hour, then minute
   548  ad75 eb                 	xba
   549  ad76 85a2               	sta when+2
   550  ad78 60                 	rts
   551                          
   552                          ; ---------------------------------------------------------------- block I/O
   553                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   554                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27 ($27 and
   555                          ; $2B, write protected, stay)
   556                          
   557                          	!as
   558                          	!zone blkset
   559                          blkset				; (8 bit A)
   560  ad79 a518               	lda io_dev
   561  ad7b 8f92fc1b           	sta IOB_DEVICE
   562  ad7f a51a               	lda io_blk
   563  ad81 8f93fc1b           	sta IOB_BLOCK
   564  ad85 a51b               	lda io_blk+1
   565  ad87 8f94fc1b           	sta IOB_BLOCK+1
   566  ad8b a51c               	lda io_buf
   567  ad8d 8f95fc1b           	sta IOB_ADDRESS
   568  ad91 a51d               	lda io_buf+1
   569  ad93 8f96fc1b           	sta IOB_ADDRESS+1
   570  ad97 a51e               	lda io_buf+2
   571  ad99 8f97fc1b           	sta IOB_ADDRESS+2
   572  ad9d a900               	lda #0
   573  ad9f 8f98fc1b           	sta IOB_ADDRESS+3
   574  ada3 60                 	rts
   575                          	!zone blkread
   576                          blkread
   577  ada4 e220               	+A8
   578  ada6 2079ad             	jsr blkset
   579  ada9 8f90fc1b           	sta IOB_READ
   580  adad 8009               	bra blkerr
   581                          	!zone blkwrite
   582                          blkwrite
   583  adaf e220               	+A8
   584  adb1 2079ad             	jsr blkset
   585  adb4 8f91fc1b           	sta IOB_WRITE
   586                          	!zone blkerr
   587                          blkerr
   588  adb8 af99fc1b           	lda IOB_ERROR
   589  adbc f00e               	beq ++
   590  adbe c9e9               	cmp #$e9
   591  adc0 d004               	bne +
   592  adc2 a928               	lda #$28
   593  adc4 8006               	bra ++
   594  adc6 c9ea               +	cmp #$ea
   595  adc8 d002               	bne ++
   596  adca a927               	lda #$27
   597  adcc c220               ++	+A16
   598  adce 29ff00             	and #$00ff
   599  add1 60                 	rts
   600                          
   601                          	!zone rdb
   602  add2 20a4ad             rdb	jsr blkread
   603  add5 f0034c07ac         	+THROWNZ
   604  adda 60                 	rts
   605                          	!zone wrb
   606  addb 20afad             wrb	jsr blkwrite
   607  adde f0034c07ac         	+THROWNZ
   608  ade3 60                 	rts
   609                          
   610                          	!zone bufblk
   611                          bufblk				; io_blk = A, io_buf = BLK
   612  ade4 a20013             	ldx #BLK
   613                          	!zone bufx
   614  ade7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   615  ade9 861c               	stx io_buf
   616  adeb 641e               	stz io_buf+2
   617  aded 60                 	rts
   618                          
   619                          	!zone rd_blk
   620  adee 20e4ad             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   621  adf1 80df               	bra rdb
   622                          	!zone wr_blk
   623  adf3 20e4ad             wr_blk	jsr bufblk
   624  adf6 80e3               	bra wrb
   625                          	!zone rd_blk2
   626  adf8 a20015             rd_blk2	ldx #BLK2
   627  adfb 20e7ad             	jsr bufx
   628  adfe 80d2               	bra rdb
   629                          	!zone wr_blk2
   630  ae00 a20015             wr_blk2	ldx #BLK2
   631  ae03 20e7ad             	jsr bufx
   632  ae06 80d3               	bra wrb
   633                          	!zone rd_vblk
   634  ae08 a20017             rd_vblk	ldx #VBLK
   635  ae0b 20e7ad             	jsr bufx
   636  ae0e 80c2               	bra rdb
   637                          	!zone rd_blk_nt
   638                          rd_blk_nt			; (A = the error, not thrown)
   639  ae10 20e4ad             	jsr bufblk
   640  ae13 4ca4ad             	jmp blkread
   641                          
   642                          ; ---------------------------------------------------------------- paths
   643                          
   644                          	!zone goodname
   645                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   646                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   647                          	!rs
   648  ae16 a560               	lda name
   649  ae18 f029               	beq .no
   650  ae1a c910               	cmp #16
   651  ae1c b025               	bcs .no
   652  ae1e a201               	ldx #1
   653  ae20 b560               .l	lda name,x
   654  ae22 c941               	cmp #'A'
   655  ae24 9004               	bcc .nl
   656  ae26 c95b               	cmp #'Z'+1
   657  ae28 9010               	bcc .next
   658  ae2a e001               .nl	cpx #1
   659  ae2c f015               	beq .no
   660  ae2e c92e               	cmp #'.'
   661  ae30 f008               	beq .next
   662  ae32 c930               	cmp #'0'
   663  ae34 900d               	bcc .no
   664  ae36 c93a               	cmp #'9'+1
   665  ae38 b009               	bcs .no
   666  ae3a e460               .next	cpx name
   667  ae3c f003               	beq .yes
   668  ae3e e8                 	inx
   669  ae3f 80df               	bra .l
   670  ae41 38                 .yes	sec
   671  ae42 60                 	rts
   672  ae43 18                 .no	clc
   673  ae44 60                 	rts
   674                          	!al
   675                          	!rl
   676                          
   677                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   678                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   679                          	!zone fullpath
   680                          fullpath
   681  ae45 e230               	+AXY8
   682  ae47 a710               	lda [pp]
   683  ae49 f004               	beq .bad1
   684  ae4b c941               	cmp #65
   685  ae4d 9003               	bcc +
   686  ae4f 4ce1ae             .bad1	jmp .bad
   687  ae52 8534               +	sta t0			; n
   688  ae54 a200               	ldx #0			; len
   689  ae56 a001               	ldy #1
   690  ae58 b710               	lda [pp],y
   691  ae5a c92f               	cmp #'/'
   692  ae5c f014               	beq .copy
   693  ae5e ae001a             	ldx PREFIX
   694  ae61 f07e               	beq .bad
   695  ae63 a000               	ldy #0
   696  ae65 b9011a             -	lda PREFIX+1,y
   697  ae68 99451a             	sta PATH+1,y
   698  ae6b c8                 	iny
   699  ae6c ca                 	dex
   700  ae6d d0f6               	bne -
   701  ae6f ae001a             	ldx PREFIX
   702  ae72 8a                 .copy	txa
   703  ae73 18                 	clc
   704  ae74 6534               	adc t0
   705  ae76 c941               	cmp #65
   706  ae78 b067               	bcs .bad
   707  ae7a a001               	ldy #1
   708  ae7c b710               -	lda [pp],y
   709  ae7e 297f               	and #$7f
   710  ae80 c961               	cmp #'a'
   711  ae82 9006               	bcc +
   712  ae84 c97b               	cmp #'z'+1
   713  ae86 b002               	bcs +
   714  ae88 e91f               	sbc #$1f		; (carry clear: - $20)
   715  ae8a e8                 +	inx
   716  ae8b 9d441a             	sta PATH,x
   717  ae8e 98                 	tya
   718  ae8f c8                 	iny
   719  ae90 c534               	cmp t0
   720  ae92 d0e8               	bne -
   721  ae94 e002               	cpx #2			; a final / is allowed
   722  ae96 9008               	bcc +
   723  ae98 bd441a             	lda PATH,x
   724  ae9b c92f               	cmp #'/'
   725  ae9d d001               	bne +
   726  ae9f ca                 	dex
   727  aea0 8e441a             +	stx PATH
   728                          	; check the names: /NAME/NAME...
   729  aea3 a201               	ldx #1
   730  aea5 8a                 .name	txa
   731  aea6 cd441a             	cmp PATH
   732  aea9 f002               	beq +
   733  aeab b031               	bcs .ok
   734  aead bd441a             +	lda PATH,x
   735  aeb0 c92f               	cmp #'/'
   736  aeb2 d02d               	bne .bad
   737  aeb4 e8                 	inx
   738  aeb5 a000               	ldy #0
   739  aeb7 8a                 .ch	txa
   740  aeb8 cd441a             	cmp PATH
   741  aebb f002               	beq +
   742  aebd b012               	bcs .end
   743  aebf bd441a             +	lda PATH,x
   744  aec2 c92f               	cmp #'/'
   745  aec4 f00b               	beq .end
   746  aec6 c00f               	cpy #15
   747  aec8 f017               	beq .bad
   748  aeca c8                 	iny
   749  aecb 996011             	sta DPB+name,y
   750  aece e8                 	inx
   751  aecf 80e6               	bra .ch
   752  aed1 8460               .end	sty name
   753  aed3 8636               	stx t1
   754  aed5 2016ae             	jsr goodname
   755  aed8 9007               	bcc .bad
   756  aeda a636               	ldx t1
   757  aedc 80c7               	bra .name
   758  aede c230               .ok	+AXY16
   759  aee0 60                 	rts
   760  aee1 c230               .bad	+AXY16
   761  aee3 a94000             	lda #$40
   762  aee6 4c07ac             	jmp throw
   763                          
   764                          	!zone nextname
   765                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   766                          	!as			; clear at the end. 8 bit A, X, Y
   767                          	!rs
   768  aee9 a624               	ldx pos
   769  aeeb 8a                 	txa
   770  aeec cd441a             	cmp PATH
   771  aeef f002               	beq +
   772  aef1 b01f               	bcs .none
   773  aef3 e8                 +	inx
   774  aef4 a000               	ldy #0
   775  aef6 8a                 .l	txa
   776  aef7 cd441a             	cmp PATH
   777  aefa f002               	beq +
   778  aefc b00e               	bcs .end
   779  aefe bd441a             +	lda PATH,x
   780  af01 c92f               	cmp #'/'
   781  af03 f007               	beq .end
   782  af05 c8                 	iny
   783  af06 996011             	sta DPB+name,y
   784  af09 e8                 	inx
   785  af0a 80ea               	bra .l
   786  af0c 8460               .end	sty name
   787  af0e 8624               	stx pos
   788  af10 38                 	sec
   789  af11 60                 	rts
   790  af12 18                 .none	clc
   791  af13 60                 	rts
   792                          	!al
   793                          	!rl
   794                          
   795                          	!zone nextname16
   796                          nextname16			; nextname from 16 bit code (carry as it says)
   797  af14 e230               	+AXY8
   798  af16 20e9ae             	jsr nextname
   799  af19 c230               	+AXY16
   800  af1b 60                 	rts
   801                          
   802                          	!zone isvolhdr
   803                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   804  af1c 8522               	sta ep
   805  af1e b222               	lda (ep)		; no previous block
   806  af20 d02e               	bne .no
   807  af22 a522               	lda ep
   808  af24 18                 	clc
   809  af25 690400             	adc #4
   810  af28 8522               	sta ep
   811  af2a e220               	+A8
   812  af2c b222               	lda (ep)
   813  af2e 29f0               	and #$f0
   814  af30 c9f0               	cmp #$f0
   815  af32 d01a               	bne .no8
   816  af34 b222               	lda (ep)
   817  af36 290f               	and #$0f
   818  af38 f014               	beq .no8
   819  af3a a01f00             	ldy #$1f
   820  af3d b122               	lda (ep),y
   821  af3f c927               	cmp #$27
   822  af41 d00b               	bne .no8
   823  af43 c8                 	iny
   824  af44 b122               	lda (ep),y
   825  af46 c90d               	cmp #$0d
   826  af48 d004               	bne .no8
   827  af4a c220               	+A16
   828  af4c 38                 	sec
   829  af4d 60                 	rts
   830  af4e c220               .no8	+A16
   831  af50 18                 .no	clc
   832  af51 60                 	rts
   833                          
   834                          	!zone samename
   835                          samename			; Z set if the entry at ep has the counted name name
   836  af52 e230               	+AXY8
   837  af54 b222               	lda (ep)
   838  af56 290f               	and #$0f
   839  af58 c560               	cmp name
   840  af5a d010               	bne .out
   841  af5c aa                 	tax
   842  af5d f00d               	beq .out
   843  af5f a001               	ldy #1
   844  af61 b122               -	lda (ep),y
   845  af63 d96011             	cmp DPB+name,y
   846  af66 d004               	bne .out
   847  af68 c8                 	iny
   848  af69 ca                 	dex
   849  af6a d0f5               	bne -
   850  af6c c230               .out	+AXY16			; (Z kept)
   851  af6e 60                 	rts
   852                          
   853                          	!zone findvol
   854                          findvol				; the device with the volume called name: carry set, A = it
   855  af6f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   856  af71 a53c               -	lda t4
   857  af73 8518               	sta io_dev
   858  af75 a90200             	lda #2
   859  af78 2010ae             	jsr rd_blk_nt
   860  af7b d016               	bne .next
   861  af7d a90013             	lda #BLK
   862  af80 201caf             	jsr isvolhdr
   863  af83 900e               	bcc .next
   864  af85 a90013             	lda #BLK
   865  af88 a20100             	ldx #1
   866  af8b 2098ac             	jsr setep
   867  af8e 2052af             	jsr samename
   868  af91 f00b               	beq .found
   869  af93 e63c               .next	inc t4
   870  af95 a53c               	lda t4
   871  af97 c91000             	cmp #16
   872  af9a d0d5               	bne -
   873  af9c 18                 	clc
   874  af9d 60                 	rts
   875  af9e a53c               .found	lda t4
   876  afa0 38                 	sec
   877  afa1 60                 	rts
   878                          
   879                          	!zone name2rname
   880                          name2rname
   881  afa2 a20e00             	ldx #14
   882  afa5 b560               -	lda name,x
   883  afa7 9570               	sta rname,x
   884  afa9 ca                 	dex
   885  afaa ca                 	dex
   886  afab 10f8               	bpl -
   887  afad 60                 	rts
   888                          
   889                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   890                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   891                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   892                          ; E_VOLNF ($45). Block errors are thrown
   893                          	!zone dirok
   894                          dirok				; throws E_BADBLK ($5A) unless block A can be in a directory's
   895  afae c90200             	cmp #2			; chain: not a boot block, not past the end, not the bitmap
   896  afb1 9015               	bcc .bad		; (vb_bm, vb_total: volinfo). keeps A
   897  afb3 c528               	cmp vb_total
   898  afb5 b011               	bcs .bad
   899  afb7 48                 	pha
   900  afb8 201bb1             	jsr nbitmap
   901  afbb 853e               	sta t5
   902  afbd a301               	lda 1,s
   903  afbf 38                 	sec
   904  afc0 e526               	sbc vb_bm
   905  afc2 c53e               	cmp t5
   906  afc4 68                 	pla			; (the carry stays)
   907  afc5 9001               	bcc .bad
   908  afc7 60                 	rts
   909  afc8 a95a00             .bad	lda #$5a
   910  afcb 4c07ac             	jmp throw
   911                          
   912                          	!zone dirread
   913                          dirread				; read block A of a directory's chain, which comes after block X
   914  afce 863c               	stx t4			; (0: the key block), into BLK. Throws E_BADBLK ($5A) for a
   915  afd0 20aeaf             	jsr dirok		; damaged chain: a block that can't be a directory's, or one
   916  afd3 20eead             	jsr rd_blk		; whose previous pointer isn't X (so a loop is caught at once)
   917  afd6 ad0013             	lda BLK
   918  afd9 c53c               	cmp t4
   919  afdb d001               	bne .bad
   920  afdd 60                 	rts
   921  afde a95a00             .bad	lda #$5a
   922  afe1 4c07ac             	jmp throw
   923                          
   924                          	!zone lookup
   925                          lookup
   926  afe4 642a               	stz r_dev
   927  afe6 642c               	stz r_isvol
   928  afe8 642e               	stz r_dirkey
   929  afea 6430               	stz r_block
   930  afec 6432               	stz r_entno
   931  afee e230               	+AXY8
   932  aff0 a901               	lda #1
   933  aff2 8524               	sta pos
   934  aff4 20e9ae             	jsr nextname
   935  aff7 c230               	+AXY16
   936  aff9 206faf             	jsr findvol
   937  affc b004               	bcs +
   938  affe a94500             	lda #$45
   939  b001 60                 	rts
   940  b002 852a               +	sta r_dev
   941  b004 8518               	sta io_dev
   942  b006 20fcb0             	jsr volinfo		; (vb_bm, vb_total: for the directory chains)
   943  b009 a90200             	lda #2
   944  b00c 852e               	sta r_dirkey
   945  b00e 20a2af             	jsr name2rname
   946  b011 2014af             	jsr nextname16
   947  b014 b012               	bcs .loop
   948  b016 e62c               	inc r_isvol
   949  b018 a90013             	lda #BLK
   950  b01b a20100             	ldx #1
   951  b01e 2098ac             	jsr setep
   952  b021 20a7ac             	jsr copyent
   953  b024 a90000             	lda #0
   954  b027 60                 	rts
   955  b028 20a2af             .loop	jsr name2rname
   956  b02b 64ac               	stz w4			; the previous block
   957  b02d a52e               	lda r_dirkey		; search the directory r_dirkey for name
   958  b02f 85a4               	sta w0			; b
   959  b031 a90200             	lda #2
   960  b034 85a6               	sta w1			; e
   961  b036 64a8               	stz w2			; found
   962  b038 6430               	stz r_block
   963  b03a a5a4               .blk	lda w0
   964  b03c f051               	beq .after
   965  b03e a6ac               	ldx w4
   966  b040 20ceaf             	jsr dirread
   967  b043 a5a6               .ent	lda w1
   968  b045 c90e00             	cmp #14
   969  b048 b035               	bcs .nextblk
   970  b04a a90013             	lda #BLK
   971  b04d a6a6               	ldx w1
   972  b04f 2098ac             	jsr setep
   973  b052 b222               	lda (ep)
   974  b054 29f000             	and #$00f0
   975  b057 d00e               	bne .used
   976  b059 a530               	lda r_block		; a deleted entry: the first free slot
   977  b05b d01e               	bne .cont
   978  b05d a5a4               	lda w0
   979  b05f 8530               	sta r_block
   980  b061 a5a6               	lda w1
   981  b063 8532               	sta r_entno
   982  b065 8014               	bra .cont
   983  b067 2052af             .used	jsr samename
   984  b06a d00f               	bne .cont
   985  b06c a5a4               	lda w0
   986  b06e 8530               	sta r_block
   987  b070 a5a6               	lda w1
   988  b072 8532               	sta r_entno
   989  b074 20a7ac             	jsr copyent
   990  b077 e6a8               	inc w2
   991  b079 8014               	bra .after
   992  b07b e6a6               .cont	inc w1
   993  b07d 80c4               	bra .ent
   994                          .nextblk
   995  b07f a5a4               	lda w0
   996  b081 85ac               	sta w4
   997  b083 ad0213             	lda BLK+2
   998  b086 85a4               	sta w0
   999  b088 a90100             	lda #1
  1000  b08b 85a6               	sta w1
  1001  b08d 80ab               	bra .blk
  1002  b08f 2014af             .after	jsr nextname16
  1003  b092 a90000             	lda #0
  1004  b095 2a                 	rol
  1005  b096 85aa               	sta w3			; more
  1006  b098 a5a8               	lda w2
  1007  b09a d00c               	bne .found
  1008  b09c a5aa               	lda w3
  1009  b09e f004               	beq +
  1010  b0a0 a94400             	lda #$44
  1011  b0a3 60                 	rts
  1012  b0a4 a94600             +	lda #$46
  1013  b0a7 60                 	rts
  1014  b0a8 a5aa               .found	lda w3
  1015  b0aa d001               	bne +
  1016  b0ac 60                 	rts			; (A = 0)
  1017  b0ad adcc1a             +	lda ENT			; a file in the middle of the path?
  1018  b0b0 29f000             	and #$00f0
  1019  b0b3 c9d000             	cmp #$00d0
  1020  b0b6 f004               	beq +
  1021  b0b8 a94400             	lda #$44
  1022  b0bb 60                 	rts
  1023  b0bc addd1a             +	lda ENT+$11
  1024  b0bf 852e               	sta r_dirkey
  1025  b0c1 4c28b0             	jmp .loop
  1026                          
  1027                          	!zone isopen
  1028                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
  1029  b0c4 a20000             	ldx #0
  1030  b0c7 bd0019             .l	lda FCBT+F_USED,x
  1031  b0ca 29ff00             	and #$00ff
  1032  b0cd f021               	beq .next
  1033  b0cf bd0119             	lda FCBT+F_DEV,x
  1034  b0d2 29ff00             	and #$00ff
  1035  b0d5 c52a               	cmp r_dev
  1036  b0d7 d017               	bne .next
  1037  b0d9 bd0c19             	lda FCBT+F_DIRBLK,x
  1038  b0dc c530               	cmp r_block
  1039  b0de d010               	bne .next
  1040  b0e0 bd0719             	lda FCBT+F_ENTNO,x
  1041  b0e3 29ff00             	and #$00ff
  1042  b0e6 c532               	cmp r_entno
  1043  b0e8 d006               	bne .next
  1044  b0ea a95000             	lda #$50
  1045  b0ed 4c07ac             	jmp throw
  1046  b0f0 8a                 .next	txa
  1047  b0f1 18                 	clc
  1048  b0f2 692000             	adc #32
  1049  b0f5 aa                 	tax
  1050  b0f6 e00001             	cpx #256
  1051  b0f9 d0cc               	bne .l
  1052  b0fb 60                 	rts
  1053                          
  1054                          ; ---------------------------------------------------------------- the bitmap
  1055                          
  1056                          	!zone volinfo
  1057                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1058  b0fc a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1059  b0ff 2008ae             	jsr rd_vblk
  1060  b102 a90017             	lda #VBLK
  1061  b105 201caf             	jsr isvolhdr
  1062  b108 b006               	bcs +
  1063  b10a a95200             	lda #$52
  1064  b10d 4c07ac             	jmp throw
  1065  b110 ad2717             +	lda VBLK+4+$23
  1066  b113 8526               	sta vb_bm
  1067  b115 ad2917             	lda VBLK+4+$25
  1068  b118 8528               	sta vb_total
  1069  b11a 60                 	rts
  1070                          
  1071                          	!zone nbitmap
  1072                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1073  b11b a528               	lda vb_total
  1074  b11d 18                 	clc
  1075  b11e 69ff0f             	adc #$0fff
  1076  b121 6a                 	ror
  1077  b122 4a                 	lsr
  1078  b123 4a                 	lsr
  1079  b124 4a                 	lsr
  1080  b125 4a                 	lsr
  1081  b126 4a                 	lsr
  1082  b127 4a                 	lsr
  1083  b128 4a                 	lsr
  1084  b129 4a                 	lsr
  1085  b12a 4a                 	lsr
  1086  b12b 4a                 	lsr
  1087  b12c 4a                 	lsr
  1088  b12d 60                 	rts
  1089                          
  1090                          	!zone alloc
  1091                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1092  b12e 20fcb0             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1093  b131 201bb1             	jsr nbitmap
  1094  b134 853a               	sta t3
  1095  b136 643c               	stz t4			; k: the bitmap block
  1096  b138 a53c               .k	lda t4
  1097  b13a c53a               	cmp t3
  1098  b13c b074               	bcs .full
  1099  b13e 18                 	clc
  1100  b13f 6526               	adc vb_bm
  1101  b141 20f8ad             	jsr rd_blk2
  1102  b144 a00000             	ldy #0
  1103  b147 b90015             .i	lda BLK2,y
  1104  b14a 29ff00             	and #$00ff
  1105  b14d d00a               	bne .found
  1106  b14f c8                 	iny
  1107  b150 c00002             	cpy #512
  1108  b153 d0f2               	bne .i
  1109  b155 e63c               	inc t4
  1110  b157 80df               	bra .k
  1111  b159 a20000             .found	ldx #0			; the first free block in this byte
  1112  b15c e220               	+A8
  1113  b15e 0a                 -	asl
  1114  b15f b003               	bcs +
  1115  b161 e8                 	inx
  1116  b162 80fa               	bra -
  1117  b164 c220               +	+A16
  1118  b166 8636               	stx t1
  1119  b168 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1120  b16a eb                 	xba
  1121  b16b 2900ff             	and #$ff00
  1122  b16e 0a                 	asl
  1123  b16f 0a                 	asl
  1124  b170 0a                 	asl
  1125  b171 0a                 	asl
  1126  b172 8538               	sta t2
  1127  b174 98                 	tya
  1128  b175 0a                 	asl
  1129  b176 0a                 	asl
  1130  b177 0a                 	asl
  1131  b178 18                 	clc
  1132  b179 6538               	adc t2
  1133  b17b 6536               	adc t1
  1134  b17d 8538               	sta t2
  1135  b17f c528               	cmp vb_total
  1136  b181 b035               	bcs .bad		; a free bit past the end: a damaged bitmap
  1137  b183 c90600             	cmp #6			; (or for a boot, volume directory or bitmap block)
  1138  b186 9030               	bcc .bad
  1139  b188 38                 	sec
  1140  b189 e526               	sbc vb_bm
  1141  b18b c53a               	cmp t3
  1142  b18d 9029               	bcc .bad
  1143  b18f e220               	+A8
  1144  b191 bf90ac1d           	lda CBL+bitmask,x
  1145  b195 49ff               	eor #$ff
  1146  b197 390015             	and BLK2,y
  1147  b19a 990015             	sta BLK2,y
  1148  b19d c220               	+A16
  1149  b19f a53c               	lda t4
  1150  b1a1 18                 	clc
  1151  b1a2 6526               	adc vb_bm
  1152  b1a4 2000ae             	jsr wr_blk2
  1153  b1a7 2006ad             	jsr zblk2
  1154  b1aa a538               	lda t2
  1155  b1ac 2000ae             	jsr wr_blk2
  1156  b1af a538               	lda t2
  1157  b1b1 60                 	rts
  1158  b1b2 a94800             .full	lda #$48
  1159  b1b5 4c07ac             	jmp throw
  1160  b1b8 a95a00             .bad	lda #$5a
  1161  b1bb 4c07ac             	jmp throw
  1162                          
  1163                          	!zone release
  1164                          release				; free block A of io_dev (0 is ignored: a sparse pointer).
  1165  b1be c90000             	cmp #0			; E_BADBLK ($5A, a damaged volume) for a block past the end, a
  1166  b1c1 d001               	bne +			; boot or volume directory block (0-5) or a bitmap block
  1167  b1c3 60                 	rts
  1168  b1c4 8538               +	sta t2
  1169  b1c6 20fcb0             	jsr volinfo
  1170  b1c9 a538               	lda t2
  1171  b1cb c528               	cmp vb_total
  1172  b1cd b047               	bcs .bad
  1173  b1cf c90600             	cmp #6
  1174  b1d2 9042               	bcc .bad
  1175  b1d4 201bb1             	jsr nbitmap
  1176  b1d7 853a               	sta t3
  1177  b1d9 a538               	lda t2
  1178  b1db 38                 	sec
  1179  b1dc e526               	sbc vb_bm
  1180  b1de c53a               	cmp t3
  1181  b1e0 9034               	bcc .bad
  1182  b1e2 a538               	lda t2
  1183  b1e4 eb                 	xba
  1184  b1e5 29ff00             	and #$00ff
  1185  b1e8 4a                 	lsr
  1186  b1e9 4a                 	lsr
  1187  b1ea 4a                 	lsr
  1188  b1eb 4a                 	lsr
  1189  b1ec 18                 	clc
  1190  b1ed 6526               	adc vb_bm
  1191  b1ef 853a               	sta t3
  1192  b1f1 20f8ad             	jsr rd_blk2
  1193  b1f4 a538               	lda t2
  1194  b1f6 29ff0f             	and #$0fff
  1195  b1f9 4a                 	lsr
  1196  b1fa 4a                 	lsr
  1197  b1fb 4a                 	lsr
  1198  b1fc a8                 	tay
  1199  b1fd a538               	lda t2
  1200  b1ff 290700             	and #$0007
  1201  b202 aa                 	tax
  1202  b203 e220               	+A8
  1203  b205 bf90ac1d           	lda CBL+bitmask,x
  1204  b209 190015             	ora BLK2,y
  1205  b20c 990015             	sta BLK2,y
  1206  b20f c220               	+A16
  1207  b211 a53a               	lda t3
  1208  b213 4c00ae             	jmp wr_blk2
  1209  b216 a95a00             .bad	lda #$5a
  1210  b219 4c07ac             	jmp throw
  1211                          
  1212                          	!zone freecount
  1213                          freecount			; A = the number of free blocks on io_dev
  1214  b21c 20fcb0             	jsr volinfo
  1215  b21f 6436               	stz t1			; n
  1216  b221 a528               	lda vb_total
  1217  b223 853c               	sta t4			; the blocks left to look at
  1218  b225 f058               	beq .done
  1219  b227 643a               	stz t3			; k
  1220  b229 a53a               .k	lda t3
  1221  b22b 18                 	clc
  1222  b22c 6526               	adc vb_bm
  1223  b22e 20f8ad             	jsr rd_blk2
  1224  b231 a00000             	ldy #0
  1225  b234 b90015             .byte	lda BLK2,y
  1226  b237 29ff00             	and #$00ff
  1227  b23a 8538               	sta t2
  1228  b23c a53c               	lda t4			; a whole byte?
  1229  b23e c90800             	cmp #8
  1230  b241 901d               	bcc .bits
  1231  b243 a538               	lda t2
  1232  b245 f00d               	beq .none
  1233  b247 c9ff00             	cmp #$00ff
  1234  b24a d014               	bne .bits
  1235  b24c a536               	lda t1
  1236  b24e 18                 	clc
  1237  b24f 690800             	adc #8
  1238  b252 8536               	sta t1
  1239  b254 a53c               .none	lda t4
  1240  b256 38                 	sec
  1241  b257 e90800             	sbc #8
  1242  b25a 853c               	sta t4
  1243  b25c f021               	beq .done
  1244  b25e 8015               	bra .nextbyte
  1245  b260 a20800             .bits	ldx #8
  1246  b263 0638               .bit	asl t2
  1247  b265 a538               	lda t2
  1248  b267 890001             	bit #$0100
  1249  b26a f002               	beq +
  1250  b26c e636               	inc t1
  1251  b26e c63c               +	dec t4
  1252  b270 f00d               	beq .done
  1253  b272 ca                 	dex
  1254  b273 d0ee               	bne .bit
  1255                          .nextbyte
  1256  b275 c8                 	iny
  1257  b276 c00002             	cpy #512
  1258  b279 d0b9               	bne .byte
  1259  b27b e63a               	inc t3
  1260  b27d 80aa               	bra .k
  1261  b27f a536               .done	lda t1
  1262  b281 60                 	rts
  1263                          
  1264                          ; ---------------------------------------------------------------- directories
  1265                          
  1266                          	!zone dircount
  1267                          dircount			; the file count in the header of directory A (key block) += X
  1268  b282 85ae               	sta w5			; (reads the key block into BLK)
  1269  b284 86b0               	stx w6
  1270  b286 20eead             	jsr rd_blk
  1271  b289 ad2513             	lda BLK+4+$21
  1272  b28c 18                 	clc
  1273  b28d 65b0               	adc w6
  1274  b28f 8d2513             	sta BLK+4+$21
  1275  b292 a5ae               	lda w5
  1276  b294 4cf3ad             	jmp wr_blk
  1277                          
  1278                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1279                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1280                          	!zone freeslot
  1281                          freeslot
  1282  b297 a530               	lda r_block
  1283  b299 f001               	beq +
  1284  b29b 60                 	rts
  1285  b29c a52e               +	lda r_dirkey
  1286  b29e c90200             	cmp #2
  1287  b2a1 d006               	bne +
  1288  b2a3 a94900             	lda #$49
  1289  b2a6 4c07ac             	jmp throw
  1290  b2a9 85a4               +	sta w0			; its last block
  1291  b2ab 20fcb0             	jsr volinfo
  1292  b2ae 64ac               	stz w4			; (the previous one)
  1293  b2b0 a5a4               -	lda w0
  1294  b2b2 a6ac               	ldx w4
  1295  b2b4 20ceaf             	jsr dirread
  1296  b2b7 ad0213             	lda BLK+2
  1297  b2ba f008               	beq +
  1298  b2bc a6a4               	ldx w0
  1299  b2be 86ac               	stx w4
  1300  b2c0 85a4               	sta w0
  1301  b2c2 80ec               	bra -
  1302  b2c4 202eb1             +	jsr alloc
  1303  b2c7 85a6               	sta w1			; nb
  1304  b2c9 a5a4               	lda w0
  1305  b2cb 20eead             	jsr rd_blk
  1306  b2ce a5a6               	lda w1
  1307  b2d0 8d0213             	sta BLK+2
  1308  b2d3 a5a4               	lda w0
  1309  b2d5 20f3ad             	jsr wr_blk
  1310  b2d8 20fbac             	jsr zblk
  1311  b2db a5a4               	lda w0
  1312  b2dd 8d0013             	sta BLK
  1313  b2e0 a5a6               	lda w1
  1314  b2e2 20f3ad             	jsr wr_blk
  1315  b2e5 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1316  b2e7 20eead             	jsr rd_blk		; where)
  1317  b2ea ad2713             	lda BLK+4+$23
  1318  b2ed 85a8               	sta w2			; pblock
  1319  b2ef ad2913             	lda BLK+4+$25
  1320  b2f2 29ff00             	and #$00ff
  1321  b2f5 85aa               	sta w3			; pent
  1322  b2f7 a5a8               	lda w2			; (where the header says its entry is: damaged if that
  1323  b2f9 20aeaf             	jsr dirok		; can't be)
  1324  b2fc a5aa               	lda w3
  1325  b2fe f034               	beq .bad
  1326  b300 c90e00             	cmp #14
  1327  b303 b02f               	bcs .bad
  1328  b305 a5a8               	lda w2
  1329  b307 20eead             	jsr rd_blk
  1330  b30a a90013             	lda #BLK
  1331  b30d a6aa               	ldx w3
  1332  b30f 2098ac             	jsr setep
  1333  b312 a01300             	ldy #$13
  1334  b315 b122               	lda (ep),y
  1335  b317 1a                 	inc
  1336  b318 9122               	sta (ep),y
  1337  b31a a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1338  b31d b122               	lda (ep),y
  1339  b31f 18                 	clc
  1340  b320 690200             	adc #2
  1341  b323 9122               	sta (ep),y
  1342  b325 a5a8               	lda w2
  1343  b327 20f3ad             	jsr wr_blk
  1344  b32a a5a6               	lda w1
  1345  b32c 8530               	sta r_block
  1346  b32e a90100             	lda #1
  1347  b331 8532               	sta r_entno
  1348  b333 60                 	rts
  1349  b334 a95a00             .bad	lda #$5a
  1350  b337 4c07ac             	jmp throw
  1351                          
  1352                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1353                          
  1354                          	!zone c_create
  1355                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1356  b33a a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1357  b33d a21000             	ldx #pp
  1358  b340 2068ac             	jsr getptr
  1359  b343 2045ae             	jsr fullpath
  1360  b346 20e4af             	jsr lookup
  1361  b349 d004               	bne +
  1362  b34b a94700             	lda #$47		; (the volume itself too)
  1363  b34e 60                 	rts
  1364  b34f c94600             +	cmp #$46
  1365  b352 f001               	beq +
  1366  b354 60                 	rts
  1367  b355 a00800             +	ldy #8
  1368  b358 b70c               	lda [parm],y
  1369  b35a 29ff00             	and #$00ff
  1370  b35d 85b8               	sta v0			; storage type
  1371  b35f c90100             	cmp #$01
  1372  b362 f009               	beq +
  1373  b364 c90d00             	cmp #$0d
  1374  b367 f004               	beq +
  1375  b369 a94b00             	lda #$4b
  1376  b36c 60                 	rts
  1377  b36d 2097b2             +	jsr freeslot
  1378  b370 202eb1             	jsr alloc
  1379  b373 85ba               	sta v1			; key
  1380  b375 a00900             	ldy #9
  1381  b378 b70c               	lda [parm],y
  1382  b37a f00b               	beq .now
  1383  b37c 85a0               	sta when
  1384  b37e a00b00             	ldy #11
  1385  b381 b70c               	lda [parm],y
  1386  b383 85a2               	sta when+2
  1387  b385 8003               	bra +
  1388  b387 2038ad             .now	jsr stamp
  1389  b38a a5b8               +	lda v0
  1390  b38c c90d00             	cmp #$0d
  1391  b38f d052               	bne .entry
  1392  b391 20fbac             	jsr zblk		; the new directory's key block: its header
  1393  b394 a90013             	lda #BLK
  1394  b397 a20100             	ldx #1
  1395  b39a 2098ac             	jsr setep
  1396  b39d a01800             	ldy #$18
  1397  b3a0 20f0ac             	jsr putwhen
  1398  b3a3 a530               	lda r_block
  1399  b3a5 a02300             	ldy #$23
  1400  b3a8 9122               	sta (ep),y
  1401  b3aa e220               	+A8
  1402  b3ac a570               	lda rname
  1403  b3ae 09e0               	ora #$e0
  1404  b3b0 9222               	sta (ep)
  1405  b3b2 a01000             	ldy #$10
  1406  b3b5 a975               	lda #$75
  1407  b3b7 9122               	sta (ep),y
  1408  b3b9 a01e00             	ldy #$1e
  1409  b3bc a9c3               	lda #$c3
  1410  b3be 9122               	sta (ep),y
  1411  b3c0 c8                 	iny
  1412  b3c1 a927               	lda #$27
  1413  b3c3 9122               	sta (ep),y
  1414  b3c5 c8                 	iny
  1415  b3c6 a90d               	lda #$0d
  1416  b3c8 9122               	sta (ep),y
  1417  b3ca a02500             	ldy #$25
  1418  b3cd a532               	lda r_entno
  1419  b3cf 9122               	sta (ep),y
  1420  b3d1 c8                 	iny
  1421  b3d2 a927               	lda #$27
  1422  b3d4 9122               	sta (ep),y
  1423  b3d6 c220               	+A16
  1424  b3d8 a27000             	ldx #rname
  1425  b3db 20d8ac             	jsr putname
  1426  b3de a5ba               	lda v1
  1427  b3e0 20f3ad             	jsr wr_blk
  1428  b3e3 a530               .entry	lda r_block		; the entry
  1429  b3e5 20eead             	jsr rd_blk
  1430  b3e8 a90013             	lda #BLK
  1431  b3eb a632               	ldx r_entno
  1432  b3ed 2098ac             	jsr setep
  1433  b3f0 20baac             	jsr zent
  1434  b3f3 a27000             	ldx #rname
  1435  b3f6 20d8ac             	jsr putname
  1436  b3f9 e220               	+A8
  1437  b3fb a5b8               	lda v0
  1438  b3fd 0a                 	asl
  1439  b3fe 0a                 	asl
  1440  b3ff 0a                 	asl
  1441  b400 0a                 	asl
  1442  b401 0570               	ora rname
  1443  b403 9222               	sta (ep)
  1444  b405 a90f               	lda #$0f
  1445  b407 a6b8               	ldx v0
  1446  b409 e00d00             	cpx #$0d
  1447  b40c f005               	beq +
  1448  b40e a00500             	ldy #5
  1449  b411 b70c               	lda [parm],y
  1450  b413 a01000             +	ldy #$10
  1451  b416 9122               	sta (ep),y
  1452  b418 a00400             	ldy #4
  1453  b41b b70c               	lda [parm],y
  1454  b41d a01e00             	ldy #$1e
  1455  b420 9122               	sta (ep),y
  1456  b422 c220               	+A16
  1457  b424 a5ba               	lda v1
  1458  b426 a01100             	ldy #$11
  1459  b429 9122               	sta (ep),y
  1460  b42b a90100             	lda #1
  1461  b42e a01300             	ldy #$13
  1462  b431 9122               	sta (ep),y
  1463  b433 a90000             	lda #0
  1464  b436 a6b8               	ldx v0
  1465  b438 e00d00             	cpx #$0d
  1466  b43b d003               	bne +
  1467  b43d a90002             	lda #$0200
  1468  b440 a01500             +	ldy #$15
  1469  b443 9122               	sta (ep),y
  1470  b445 a01800             	ldy #$18
  1471  b448 20f0ac             	jsr putwhen
  1472  b44b a00600             	ldy #6
  1473  b44e b70c               	lda [parm],y
  1474  b450 a01f00             	ldy #$1f
  1475  b453 9122               	sta (ep),y
  1476  b455 a02100             	ldy #$21
  1477  b458 20f0ac             	jsr putwhen
  1478  b45b a52e               	lda r_dirkey
  1479  b45d a02500             	ldy #$25
  1480  b460 9122               	sta (ep),y
  1481  b462 a530               	lda r_block
  1482  b464 20f3ad             	jsr wr_blk
  1483  b467 a52e               	lda r_dirkey
  1484  b469 a20100             	ldx #1
  1485  b46c 2082b2             	jsr dircount
  1486  b46f a90000             	lda #0
  1487  b472 60                 	rts
  1488                          
  1489                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1490                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1491                          	!zone freefile
  1492                          freefile
  1493  b473 20fcb0             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  1494  b476 addd1a             	lda ENT+$11
  1495  b479 85a4               	sta w0			; key
  1496  b47b adcc1a             	lda ENT
  1497  b47e 29f000             	and #$00f0
  1498  b481 c9d000             	cmp #$00d0
  1499  b484 d01e               	bne .notdir
  1500  b486 64a8               	stz w2			; (the previous block)
  1501  b488 a5a4               .dir	lda w0
  1502  b48a d001               	bne +
  1503  b48c 60                 	rts
  1504  b48d a6a8               +	ldx w2
  1505  b48f 20ceaf             	jsr dirread
  1506  b492 ad0213             	lda BLK+2
  1507  b495 85a6               	sta w1
  1508  b497 a5a4               	lda w0
  1509  b499 85a8               	sta w2
  1510  b49b 20beb1             	jsr release
  1511  b49e a5a6               	lda w1
  1512  b4a0 85a4               	sta w0
  1513  b4a2 80e4               	bra .dir
  1514  b4a4 c91000             .notdir	cmp #$0010
  1515  b4a7 d005               	bne +
  1516  b4a9 a5a4               	lda w0
  1517  b4ab 4cbeb1             	jmp release
  1518  b4ae 85a8               +	sta w2			; storage type << 4
  1519  b4b0 a5a4               	lda w0
  1520  b4b2 c528               	cmp vb_total
  1521  b4b4 b06e               	bcs .bad
  1522  b4b6 64aa               	stz w3			; i
  1523  b4b8 a5a4               .i	lda w0
  1524  b4ba 85ac               	sta w4			; ib (a sapling: the key)
  1525  b4bc a5a8               	lda w2
  1526  b4be c93000             	cmp #$0030
  1527  b4c1 d020               	bne .have
  1528  b4c3 a5a4               	lda w0			; a tree: from the master index
  1529  b4c5 20eead             	jsr rd_blk
  1530  b4c8 a6aa               	ldx w3
  1531  b4ca bd0013             	lda BLK,x
  1532  b4cd 29ff00             	and #$00ff
  1533  b4d0 85ac               	sta w4
  1534  b4d2 bd0014             	lda BLK+256,x
  1535  b4d5 29ff00             	and #$00ff
  1536  b4d8 eb                 	xba
  1537  b4d9 05ac               	ora w4
  1538  b4db 85ac               	sta w4
  1539  b4dd f02f               	beq .nexti
  1540  b4df c528               	cmp vb_total
  1541  b4e1 b041               	bcs .bad
  1542  b4e3 a5ac               .have	lda w4
  1543  b4e5 20eead             	jsr rd_blk
  1544  b4e8 64ae               	stz w5			; j
  1545  b4ea a6ae               .j	ldx w5
  1546  b4ec bd0013             	lda BLK,x
  1547  b4ef 29ff00             	and #$00ff
  1548  b4f2 85b0               	sta w6
  1549  b4f4 bd0014             	lda BLK+256,x
  1550  b4f7 29ff00             	and #$00ff
  1551  b4fa eb                 	xba
  1552  b4fb 05b0               	ora w6
  1553  b4fd 20beb1             	jsr release
  1554  b500 e6ae               	inc w5
  1555  b502 a5ae               	lda w5
  1556  b504 c90001             	cmp #256
  1557  b507 d0e1               	bne .j
  1558  b509 a5ac               	lda w4
  1559  b50b 20beb1             	jsr release
  1560  b50e a5a8               .nexti	lda w2
  1561  b510 c93000             	cmp #$0030
  1562  b513 d00e               	bne .ret
  1563  b515 e6aa               	inc w3
  1564  b517 a5aa               	lda w3
  1565  b519 c98000             	cmp #128
  1566  b51c d09a               	bne .i
  1567  b51e a5a4               	lda w0
  1568  b520 4cbeb1             	jmp release
  1569  b523 60                 .ret	rts
  1570  b524 a95a00             .bad	lda #$5a
  1571  b527 4c07ac             	jmp throw
  1572                          
  1573                          	!zone c_destroy
  1574                          c_destroy			; $C1: +1 pathname
  1575  b52a a00100             	ldy #1
  1576  b52d a21000             	ldx #pp
  1577  b530 2068ac             	jsr getptr
  1578  b533 2045ae             	jsr fullpath
  1579  b536 20e4af             	jsr lookup
  1580  b539 f001               	beq +
  1581  b53b 60                 	rts
  1582  b53c a52c               +	lda r_isvol
  1583  b53e d021               	bne .acc
  1584  b540 adea1a             	lda ENT+$1e
  1585  b543 298000             	and #$0080
  1586  b546 f019               	beq .acc
  1587  b548 20c4b0             	jsr isopen
  1588  b54b adcc1a             	lda ENT
  1589  b54e 29f000             	and #$00f0
  1590  b551 c9d000             	cmp #$00d0
  1591  b554 d00f               	bne .file
  1592  b556 addd1a             	lda ENT+$11
  1593  b559 20eead             	jsr rd_blk
  1594  b55c ad2513             	lda BLK+4+$21
  1595  b55f f012               	beq .free
  1596  b561 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1597  b564 60                 	rts
  1598  b565 c91000             .file	cmp #$0010
  1599  b568 9005               	bcc .bst
  1600  b56a c94000             	cmp #$0040
  1601  b56d 9004               	bcc .free
  1602  b56f a94b00             .bst	lda #$4b
  1603  b572 60                 	rts
  1604  b573 2073b4             .free	jsr freefile
  1605  b576 a530               	lda r_block
  1606  b578 20eead             	jsr rd_blk
  1607  b57b a90013             	lda #BLK
  1608  b57e a632               	ldx r_entno
  1609  b580 2098ac             	jsr setep
  1610  b583 e220               	+A8
  1611  b585 a900               	lda #0
  1612  b587 9222               	sta (ep)
  1613  b589 c220               	+A16
  1614  b58b a530               	lda r_block
  1615  b58d 20f3ad             	jsr wr_blk
  1616  b590 a52e               	lda r_dirkey
  1617  b592 a2ffff             	ldx #$ffff
  1618  b595 2082b2             	jsr dircount
  1619  b598 a90000             	lda #0
  1620  b59b 60                 	rts
  1621                          
  1622                          	!zone c_rename
  1623                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1624  b59c a00100             	ldy #1
  1625  b59f a21000             	ldx #pp
  1626  b5a2 2068ac             	jsr getptr
  1627  b5a5 2045ae             	jsr fullpath
  1628  b5a8 a24000             	ldx #64			; OLD = PATH
  1629  b5ab bd441a             -	lda PATH,x
  1630  b5ae 9d881a             	sta OLD,x
  1631  b5b1 ca                 	dex
  1632  b5b2 ca                 	dex
  1633  b5b3 10f6               	bpl -
  1634  b5b5 a00400             	ldy #4
  1635  b5b8 a21000             	ldx #pp
  1636  b5bb 2068ac             	jsr getptr
  1637  b5be 2045ae             	jsr fullpath
  1638  b5c1 64b8               	stz v0
  1639  b5c3 64ba               	stz v1
  1640  b5c5 e230               	+AXY8			; the same directory: everything up to the last / must match
  1641  b5c7 ae881a             	ldx OLD
  1642  b5ca bd881a             -	lda OLD,x
  1643  b5cd c92f               	cmp #'/'
  1644  b5cf f003               	beq +
  1645  b5d1 ca                 	dex
  1646  b5d2 80f6               	bra -
  1647  b5d4 86b8               +	stx v0			; lo
  1648  b5d6 ae441a             	ldx PATH
  1649  b5d9 bd441a             -	lda PATH,x
  1650  b5dc c92f               	cmp #'/'
  1651  b5de f003               	beq +
  1652  b5e0 ca                 	dex
  1653  b5e1 80f6               	bra -
  1654  b5e3 86ba               +	stx v1			; ln
  1655  b5e5 e4b8               	cpx v0
  1656  b5e7 d028               	bne .bad8
  1657  b5e9 bd881a             -	lda OLD,x
  1658  b5ec dd441a             	cmp PATH,x
  1659  b5ef d020               	bne .bad8
  1660  b5f1 ca                 	dex
  1661  b5f2 d0f5               	bne -
  1662  b5f4 c230               	+AXY16
  1663  b5f6 20e4af             	jsr lookup
  1664  b5f9 d004               	bne +
  1665  b5fb a94700             	lda #$47
  1666  b5fe 60                 	rts
  1667  b5ff c94600             +	cmp #$46
  1668  b602 f013               	beq .ok
  1669  b604 c94500             	cmp #$45
  1670  b607 d007               	bne .ret
  1671  b609 a6b8               	ldx v0
  1672  b60b e00100             	cpx #1
  1673  b60e f007               	beq .ok
  1674  b610 60                 .ret	rts
  1675  b611 c230               .bad8	+AXY16
  1676  b613 a94000             	lda #$40
  1677  b616 60                 	rts
  1678  b617 e230               .ok	+AXY8			; newname = what's after the last /
  1679  b619 a6ba               	ldx v1
  1680  b61b a000               	ldy #0
  1681  b61d ec441a             -	cpx PATH
  1682  b620 f00a               	beq +
  1683  b622 e8                 	inx
  1684  b623 c8                 	iny
  1685  b624 bd441a             	lda PATH,x
  1686  b627 998011             	sta DPB+newname,y
  1687  b62a 80f1               	bra -
  1688  b62c 8480               +	sty newname
  1689  b62e c230               	+AXY16
  1690  b630 a24000             	ldx #64			; PATH = OLD
  1691  b633 bd881a             -	lda OLD,x
  1692  b636 9d441a             	sta PATH,x
  1693  b639 ca                 	dex
  1694  b63a ca                 	dex
  1695  b63b 10f6               	bpl -
  1696  b63d 20e4af             	jsr lookup
  1697  b640 f001               	beq +
  1698  b642 60                 	rts
  1699  b643 a52c               +	lda r_isvol
  1700  b645 d003               	bne +
  1701  b647 4c10b7             	jmp .file
  1702  b64a 64bc               +	stz v2			; the volume's name. If the prefix is on this volume, it gets
  1703  b64c ad881a             	lda OLD			; the new name ($40 if that would make it too long): v2 = its
  1704  b64f 29ff00             	and #$00ff		; new length (0: not on it)
  1705  b652 3a                 	dec
  1706  b653 85be               	sta v3			; on: the old name's length
  1707  b655 1a                 	inc
  1708  b656 1a                 	inc
  1709  b657 85c0               	sta v4
  1710  b659 ad001a             	lda PREFIX
  1711  b65c 29ff00             	and #$00ff
  1712  b65f c5c0               	cmp v4
  1713  b661 903a               	bcc .np			; shorter than "/NAME/"
  1714  b663 e230               	+AXY8
  1715  b665 a201               	ldx #1
  1716  b667 bd001a             -	lda PREFIX,x		; "/NAME"
  1717  b66a dd881a             	cmp OLD,x
  1718  b66d d02c               	bne .np8
  1719  b66f e8                 	inx
  1720  b670 e4c0               	cpx v4
  1721  b672 d0f3               	bne -
  1722  b674 bd001a             	lda PREFIX,x
  1723  b677 c92f               	cmp #'/'
  1724  b679 d020               	bne .np8
  1725  b67b c230               	+AXY16
  1726  b67d ad001a             	lda PREFIX
  1727  b680 29ff00             	and #$00ff
  1728  b683 38                 	sec
  1729  b684 e5be               	sbc v3
  1730  b686 85bc               	sta v2
  1731  b688 a580               	lda newname
  1732  b68a 29ff00             	and #$00ff
  1733  b68d 18                 	clc
  1734  b68e 65bc               	adc v2
  1735  b690 85bc               	sta v2
  1736  b692 c94100             	cmp #65
  1737  b695 9006               	bcc .np
  1738  b697 a94000             	lda #$40
  1739  b69a 60                 	rts
  1740  b69b c230               .np8	+AXY16
  1741  b69d a90200             .np	lda #2
  1742  b6a0 20eead             	jsr rd_blk
  1743  b6a3 a90013             	lda #BLK
  1744  b6a6 a20100             	ldx #1
  1745  b6a9 2098ac             	jsr setep
  1746  b6ac 20c9ac             	jsr clrname
  1747  b6af e220               	+A8
  1748  b6b1 a580               	lda newname
  1749  b6b3 09f0               	ora #$f0
  1750  b6b5 9222               	sta (ep)
  1751  b6b7 c220               	+A16
  1752  b6b9 a28000             	ldx #newname
  1753  b6bc 20d8ac             	jsr putname
  1754  b6bf a90200             	lda #2
  1755  b6c2 20f3ad             	jsr wr_blk
  1756  b6c5 a5bc               	lda v2
  1757  b6c7 f043               	beq .vx
  1758  b6c9 e230               	+AXY8			; the prefix: "/" new name, then what followed the old name
  1759  b6cb ad001a             	lda PREFIX		; (by way of BLK)
  1760  b6ce 38                 	sec
  1761  b6cf e5be               	sbc v3
  1762  b6d1 3a                 	dec
  1763  b6d2 85c0               	sta v4			; its length
  1764  b6d4 a6be               	ldx v3
  1765  b6d6 a000               	ldy #0
  1766  b6d8 c4c0               -	cpy v4
  1767  b6da f00a               	beq +
  1768  b6dc bd021a             	lda PREFIX+2,x
  1769  b6df 990013             	sta BLK,y
  1770  b6e2 e8                 	inx
  1771  b6e3 c8                 	iny
  1772  b6e4 80f2               	bra -
  1773  b6e6 a200               +	ldx #0
  1774  b6e8 e480               -	cpx newname
  1775  b6ea f009               	beq +
  1776  b6ec bd8111             	lda DPB+newname+1,x
  1777  b6ef 9d021a             	sta PREFIX+2,x
  1778  b6f2 e8                 	inx
  1779  b6f3 80f3               	bra -
  1780  b6f5 a000               +	ldy #0
  1781  b6f7 c4c0               -	cpy v4
  1782  b6f9 f00a               	beq +
  1783  b6fb b90013             	lda BLK,y
  1784  b6fe 9d021a             	sta PREFIX+2,x
  1785  b701 e8                 	inx
  1786  b702 c8                 	iny
  1787  b703 80f2               	bra -
  1788  b705 a5bc               +	lda v2
  1789  b707 8d001a             	sta PREFIX
  1790  b70a c230               	+AXY16
  1791  b70c a90000             .vx	lda #0
  1792  b70f 60                 	rts
  1793  b710 adea1a             .file	lda ENT+$1e
  1794  b713 294000             	and #$0040
  1795  b716 d004               	bne +
  1796  b718 a94e00             	lda #$4e
  1797  b71b 60                 	rts
  1798  b71c 20c4b0             +	jsr isopen
  1799  b71f a530               	lda r_block
  1800  b721 20eead             	jsr rd_blk
  1801  b724 a90013             	lda #BLK
  1802  b727 a632               	ldx r_entno
  1803  b729 2098ac             	jsr setep
  1804  b72c 20c9ac             	jsr clrname
  1805  b72f e220               	+A8
  1806  b731 b222               	lda (ep)
  1807  b733 29f0               	and #$f0
  1808  b735 0580               	ora newname
  1809  b737 9222               	sta (ep)
  1810  b739 c220               	+A16
  1811  b73b a28000             	ldx #newname
  1812  b73e 20d8ac             	jsr putname
  1813  b741 a530               	lda r_block
  1814  b743 20f3ad             	jsr wr_blk
  1815  b746 adcc1a             	lda ENT
  1816  b749 29f000             	and #$00f0
  1817  b74c c9d000             	cmp #$00d0
  1818  b74f d029               	bne .done
  1819  b751 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1820  b754 85bc               	sta v2
  1821  b756 20eead             	jsr rd_blk
  1822  b759 a90013             	lda #BLK
  1823  b75c a20100             	ldx #1
  1824  b75f 2098ac             	jsr setep
  1825  b762 20c9ac             	jsr clrname
  1826  b765 e220               	+A8
  1827  b767 a580               	lda newname
  1828  b769 09e0               	ora #$e0
  1829  b76b 9222               	sta (ep)
  1830  b76d c220               	+A16
  1831  b76f a28000             	ldx #newname
  1832  b772 20d8ac             	jsr putname
  1833  b775 a5bc               	lda v2
  1834  b777 20f3ad             	jsr wr_blk
  1835  b77a a90000             .done	lda #0
  1836  b77d 60                 	rts
  1837                          
  1838                          ; ---------------------------------------------------------------- file info
  1839                          
  1840                          	!zone c_getinfo
  1841                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1842  b77e a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1843  b781 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1844  b784 2068ac             	jsr getptr
  1845  b787 2045ae             	jsr fullpath
  1846  b78a 20e4af             	jsr lookup
  1847  b78d f001               	beq +
  1848  b78f 60                 	rts
  1849  b790 a20e00             +	ldx #14
  1850  b793 7490               -	stz info,x
  1851  b795 ca                 	dex
  1852  b796 ca                 	dex
  1853  b797 10fa               	bpl -
  1854  b799 e220               	+A8
  1855  b79b adea1a             	lda ENT+$1e
  1856  b79e 8590               	sta info+0
  1857  b7a0 adcc1a             	lda ENT
  1858  b7a3 4a                 	lsr
  1859  b7a4 4a                 	lsr
  1860  b7a5 4a                 	lsr
  1861  b7a6 4a                 	lsr
  1862  b7a7 8594               	sta info+4
  1863  b7a9 c220               	+A16
  1864  b7ab ade41a             	lda ENT+$18
  1865  b7ae 859b               	sta info+11
  1866  b7b0 ade61a             	lda ENT+$1a
  1867  b7b3 859d               	sta info+13
  1868  b7b5 a52c               	lda r_isvol
  1869  b7b7 f019               	beq .file
  1870  b7b9 201cb2             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1871  b7bc 85b8               	sta v0
  1872  b7be adf11a             	lda ENT+$25
  1873  b7c1 8592               	sta info+2
  1874  b7c3 38                 	sec
  1875  b7c4 e5b8               	sbc v0
  1876  b7c6 8595               	sta info+5
  1877  b7c8 e220               	+A8
  1878  b7ca a90f               	lda #$0f
  1879  b7cc 8591               	sta info+1
  1880  b7ce c220               	+A16
  1881  b7d0 801d               	bra .out
  1882  b7d2 e220               .file	+A8
  1883  b7d4 addc1a             	lda ENT+$10
  1884  b7d7 8591               	sta info+1
  1885  b7d9 c220               	+A16
  1886  b7db adeb1a             	lda ENT+$1f
  1887  b7de 8592               	sta info+2
  1888  b7e0 addf1a             	lda ENT+$13
  1889  b7e3 8595               	sta info+5
  1890  b7e5 aded1a             	lda ENT+$21
  1891  b7e8 8597               	sta info+7
  1892  b7ea adef1a             	lda ENT+$23
  1893  b7ed 8599               	sta info+9
  1894  b7ef e220               .out	+A8
  1895  b7f1 a20000             	ldx #0
  1896  b7f4 a00400             	ldy #4
  1897  b7f7 b590               -	lda info,x
  1898  b7f9 970c               	sta [parm],y
  1899  b7fb e8                 	inx
  1900  b7fc c8                 	iny
  1901  b7fd c01300             	cpy #19
  1902  b800 d0f5               	bne -
  1903  b802 c220               	+A16
  1904  b804 a90000             	lda #0
  1905  b807 60                 	rts
  1906                          
  1907                          	!zone c_setinfo
  1908                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1909  b808 a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1910  b80b a21000             	ldx #pp
  1911  b80e 2068ac             	jsr getptr
  1912  b811 2045ae             	jsr fullpath
  1913  b814 20e4af             	jsr lookup
  1914  b817 f001               	beq +
  1915  b819 60                 	rts
  1916  b81a a52c               +	lda r_isvol
  1917  b81c f01c               	beq .file
  1918  b81e a90200             	lda #2
  1919  b821 20eead             	jsr rd_blk
  1920  b824 e220               	+A8
  1921  b826 a00400             	ldy #4
  1922  b829 b70c               	lda [parm],y
  1923  b82b 8d2213             	sta BLK+4+$1e
  1924  b82e c220               	+A16
  1925  b830 a90200             	lda #2
  1926  b833 20f3ad             	jsr wr_blk
  1927  b836 a90000             	lda #0
  1928  b839 60                 	rts
  1929  b83a a530               .file	lda r_block
  1930  b83c 20eead             	jsr rd_blk
  1931  b83f a90013             	lda #BLK
  1932  b842 a632               	ldx r_entno
  1933  b844 2098ac             	jsr setep
  1934  b847 e220               	+A8
  1935  b849 a00400             	ldy #4
  1936  b84c b70c               	lda [parm],y
  1937  b84e a01e00             	ldy #$1e
  1938  b851 9122               	sta (ep),y
  1939  b853 a00500             	ldy #5
  1940  b856 b70c               	lda [parm],y
  1941  b858 a01000             	ldy #$10
  1942  b85b 9122               	sta (ep),y
  1943  b85d c220               	+A16
  1944  b85f a00600             	ldy #6
  1945  b862 b70c               	lda [parm],y
  1946  b864 a01f00             	ldy #$1f
  1947  b867 9122               	sta (ep),y
  1948  b869 a00b00             	ldy #11
  1949  b86c b70c               	lda [parm],y
  1950  b86e f00b               	beq .now
  1951  b870 85a0               	sta when
  1952  b872 a00d00             	ldy #13
  1953  b875 b70c               	lda [parm],y
  1954  b877 85a2               	sta when+2
  1955  b879 8003               	bra +
  1956  b87b 2038ad             .now	jsr stamp
  1957  b87e a02100             +	ldy #$21
  1958  b881 20f0ac             	jsr putwhen
  1959  b884 a530               	lda r_block
  1960  b886 20f3ad             	jsr wr_blk
  1961  b889 a90000             	lda #0
  1962  b88c 60                 	rts
  1963                          
  1964                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1965                          
  1966                          	!zone c_online
  1967                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1968  b88d a00200             	ldy #2
  1969  b890 a21400             	ldx #ubuf
  1970  b893 2068ac             	jsr getptr
  1971  b896 a00100             	ldy #1
  1972  b899 b70c               	lda [parm],y
  1973  b89b 29ff00             	and #$00ff
  1974  b89e 85b8               	sta v0			; unit
  1975  b8a0 c91100             	cmp #17
  1976  b8a3 9004               	bcc +
  1977  b8a5 a92800             	lda #$28
  1978  b8a8 60                 	rts
  1979  b8a9 64ba               +	stz v1			; first
  1980  b8ab a90f00             	lda #15
  1981  b8ae 85bc               	sta v2			; last
  1982  b8b0 a5b8               	lda v0
  1983  b8b2 f005               	beq +
  1984  b8b4 3a                 	dec
  1985  b8b5 85ba               	sta v1
  1986  b8b7 85bc               	sta v2
  1987  b8b9 64be               +	stz v3			; o
  1988  b8bb a5ba               .d	lda v1
  1989  b8bd 8518               	sta io_dev
  1990  b8bf a90200             	lda #2
  1991  b8c2 2010ae             	jsr rd_blk_nt
  1992  b8c5 85c0               	sta v4			; err
  1993  b8c7 e220               	+A8
  1994  b8c9 a4be               	ldy v3
  1995  b8cb a900               	lda #0
  1996  b8cd a21000             	ldx #16
  1997  b8d0 9714               -	sta [ubuf],y
  1998  b8d2 c8                 	iny
  1999  b8d3 ca                 	dex
  2000  b8d4 d0fa               	bne -
  2001  b8d6 a5ba               	lda v1
  2002  b8d8 0a                 	asl
  2003  b8d9 0a                 	asl
  2004  b8da 0a                 	asl
  2005  b8db 0a                 	asl
  2006  b8dc a4be               	ldy v3
  2007  b8de 9714               	sta [ubuf],y
  2008  b8e0 c220               	+A16
  2009  b8e2 a5c0               	lda v4
  2010  b8e4 d00d               	bne .err
  2011  b8e6 a90013             	lda #BLK
  2012  b8e9 201caf             	jsr isvolhdr
  2013  b8ec b01e               	bcs .good
  2014  b8ee a95200             	lda #$52
  2015  b8f1 85c0               	sta v4
  2016  b8f3 a5b8               .err	lda v0
  2017  b8f5 f003               	beq +
  2018  b8f7 a5c0               	lda v4			; one device: its error
  2019  b8f9 60                 	rts
  2020  b8fa a5c0               +	lda v4
  2021  b8fc c92800             	cmp #$28
  2022  b8ff f047               	beq .next		; no volume file: nothing to say
  2023  b901 e220               	+A8
  2024  b903 a4be               	ldy v3
  2025  b905 c8                 	iny
  2026  b906 9714               	sta [ubuf],y
  2027  b908 c220               	+A16
  2028  b90a 8034               	bra .adv
  2029  b90c a90013             .good	lda #BLK
  2030  b90f a20100             	ldx #1
  2031  b912 2098ac             	jsr setep
  2032  b915 a00e00             	ldy #14
  2033  b918 b122               -	lda (ep),y
  2034  b91a 996011             	sta DPB+name,y
  2035  b91d 88                 	dey
  2036  b91e 88                 	dey
  2037  b91f 10f7               	bpl -
  2038  b921 e220               	+A8
  2039  b923 a560               	lda name
  2040  b925 290f               	and #$0f
  2041  b927 8534               	sta t0
  2042  b929 a4be               	ldy v3
  2043  b92b 1714               	ora [ubuf],y
  2044  b92d 9714               	sta [ubuf],y
  2045  b92f c8                 	iny
  2046  b930 a20100             	ldx #1
  2047  b933 bd6011             -	lda DPB+name,x
  2048  b936 9714               	sta [ubuf],y
  2049  b938 e8                 	inx
  2050  b939 c8                 	iny
  2051  b93a c634               	dec t0
  2052  b93c d0f5               	bne -
  2053  b93e c220               	+A16
  2054  b940 a5be               .adv	lda v3
  2055  b942 18                 	clc
  2056  b943 691000             	adc #16
  2057  b946 85be               	sta v3
  2058  b948 a5ba               .next	lda v1
  2059  b94a c5bc               	cmp v2
  2060  b94c f005               	beq +
  2061  b94e e6ba               	inc v1
  2062  b950 4cbbb8             	jmp .d
  2063  b953 a5b8               +	lda v0
  2064  b955 d007               	bne +
  2065  b957 a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  2066  b959 a90000             	lda #0
  2067  b95c 9714               	sta [ubuf],y
  2068  b95e a90000             +	lda #0
  2069  b961 60                 	rts
  2070                          
  2071                          	!zone c_setprefix
  2072                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  2073  b962 a00100             	ldy #1
  2074  b965 a21000             	ldx #pp
  2075  b968 2068ac             	jsr getptr
  2076  b96b a710               	lda [pp]
  2077  b96d 29ff00             	and #$00ff
  2078  b970 d008               	bne +
  2079  b972 e220               	+A8
  2080  b974 9c001a             	stz PREFIX
  2081  b977 c220               	+A16
  2082  b979 60                 	rts			; (A = 0)
  2083  b97a 2045ae             +	jsr fullpath
  2084  b97d ad441a             	lda PATH		; with its final '/', at most 64
  2085  b980 29ff00             	and #$00ff
  2086  b983 c94000             	cmp #64
  2087  b986 9004               	bcc +
  2088  b988 a94000             	lda #$40
  2089  b98b 60                 	rts
  2090  b98c 20e4af             +	jsr lookup
  2091  b98f f001               	beq +
  2092  b991 60                 	rts
  2093  b992 a52c               +	lda r_isvol
  2094  b994 d00f               	bne .ok
  2095  b996 adcc1a             	lda ENT
  2096  b999 29f000             	and #$00f0
  2097  b99c c9d000             	cmp #$00d0
  2098  b99f f004               	beq .ok
  2099  b9a1 a94b00             	lda #$4b
  2100  b9a4 60                 	rts
  2101  b9a5 e230               .ok	+AXY8
  2102  b9a7 ae441a             	ldx PATH
  2103  b9aa bd441a             -	lda PATH,x
  2104  b9ad 9d001a             	sta PREFIX,x
  2105  b9b0 ca                 	dex
  2106  b9b1 10f7               	bpl -
  2107  b9b3 ae441a             	ldx PATH
  2108  b9b6 e8                 	inx
  2109  b9b7 a92f               	lda #'/'
  2110  b9b9 9d001a             	sta PREFIX,x
  2111  b9bc 8e001a             	stx PREFIX
  2112  b9bf c230               	+AXY16
  2113  b9c1 a90000             	lda #0
  2114  b9c4 60                 	rts
  2115                          
  2116                          	!zone c_getprefix
  2117                          c_getprefix			; $C7: +1 data_buffer
  2118  b9c5 a00100             	ldy #1
  2119  b9c8 a21400             	ldx #ubuf
  2120  b9cb 2068ac             	jsr getptr
  2121  b9ce ad001a             	lda PREFIX
  2122  b9d1 29ff00             	and #$00ff
  2123  b9d4 85b8               	sta v0
  2124  b9d6 e220               	+A8
  2125  b9d8 a00000             	ldy #0
  2126  b9db b9001a             -	lda PREFIX,y
  2127  b9de 9714               	sta [ubuf],y
  2128  b9e0 c4b8               	cpy v0
  2129  b9e2 f003               	beq +
  2130  b9e4 c8                 	iny
  2131  b9e5 80f4               	bra -
  2132  b9e7 c220               +	+A16
  2133  b9e9 a90000             	lda #0
  2134  b9ec 60                 	rts
  2135                          
  2136                          ; ---------------------------------------------------------------- open files
  2137                          
  2138                          	!zone getfcb
  2139                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  2140  b9ed 29ff00             	and #$00ff		; there's no such open file
  2141  b9f0 f031               	beq .no
  2142  b9f2 c90900             	cmp #9
  2143  b9f5 b02c               	bcs .no
  2144  b9f7 3a                 	dec
  2145  b9f8 0a                 	asl
  2146  b9f9 0a                 	asl
  2147  b9fa 0a                 	asl
  2148  b9fb 0a                 	asl
  2149  b9fc 0a                 	asl
  2150  b9fd aa                 	tax
  2151  b9fe bd0019             	lda FCBT,x
  2152  ba01 29ff00             	and #$00ff
  2153  ba04 f01d               	beq .no
  2154  ba06 8602               	stx curfcb
  2155  ba08 a00000             	ldy #0
  2156  ba0b bd0019             -	lda FCBT,x
  2157  ba0e 994011             	sta DPB+f,y
  2158  ba11 e8                 	inx
  2159  ba12 e8                 	inx
  2160  ba13 c8                 	iny
  2161  ba14 c8                 	iny
  2162  ba15 c02000             	cpy #32
  2163  ba18 d0f1               	bne -
  2164  ba1a a541               	lda f_dev
  2165  ba1c 29ff00             	and #$00ff
  2166  ba1f 8518               	sta io_dev
  2167  ba21 38                 	sec
  2168  ba22 60                 	rts
  2169  ba23 18                 .no	clc
  2170  ba24 60                 	rts
  2171                          
  2172                          	!zone putfcb
  2173                          putfcb				; f back into its slot (curfcb)
  2174  ba25 a602               	ldx curfcb
  2175  ba27 a00000             	ldy #0
  2176  ba2a b94011             -	lda DPB+f,y
  2177  ba2d 9d0019             	sta FCBT,x
  2178  ba30 e8                 	inx
  2179  ba31 e8                 	inx
  2180  ba32 c8                 	iny
  2181  ba33 c8                 	iny
  2182  ba34 c02000             	cpy #32
  2183  ba37 d0f1               	bne -
  2184  ba39 60                 	rts
  2185                          
  2186                          	!zone reffcb
  2187                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2188  ba3a a00100             	ldy #1
  2189  ba3d b70c               	lda [parm],y
  2190  ba3f 20edb9             	jsr getfcb
  2191  ba42 b006               	bcs +
  2192  ba44 a94300             	lda #$43
  2193  ba47 4c07ac             	jmp throw
  2194  ba4a 60                 +	rts
  2195                          
  2196                          	!zone c_open
  2197                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2198  ba4b a00100             	ldy #1
  2199  ba4e a21000             	ldx #pp
  2200  ba51 2068ac             	jsr getptr
  2201  ba54 a00400             	ldy #4
  2202  ba57 a21400             	ldx #ubuf
  2203  ba5a 2068ac             	jsr getptr
  2204  ba5d 2045ae             	jsr fullpath
  2205  ba60 20e4af             	jsr lookup
  2206  ba63 f001               	beq +
  2207  ba65 60                 	rts
  2208  ba66 adcc1a             +	lda ENT
  2209  ba69 29f000             	and #$00f0
  2210  ba6c 4a                 	lsr
  2211  ba6d 4a                 	lsr
  2212  ba6e 4a                 	lsr
  2213  ba6f 4a                 	lsr
  2214  ba70 85b8               	sta v0			; st
  2215  ba72 a52c               	lda r_isvol
  2216  ba74 f00b               	beq +
  2217  ba76 a90d00             	lda #$0d		; the volume directory: read like a directory
  2218  ba79 85b8               	sta v0
  2219  ba7b 6430               	stz r_block
  2220  ba7d 6432               	stz r_entno
  2221  ba7f 8015               	bra .chk
  2222  ba81 a5b8               +	lda v0
  2223  ba83 c90100             	cmp #$01
  2224  ba86 900a               	bcc .bst
  2225  ba88 c90400             	cmp #$04
  2226  ba8b 9009               	bcc .chk
  2227  ba8d c90d00             	cmp #$0d
  2228  ba90 f004               	beq .chk
  2229  ba92 a94b00             .bst	lda #$4b
  2230  ba95 60                 	rts
  2231  ba96 20c4b0             .chk	jsr isopen
  2232  ba99 a20000             	ldx #0
  2233  ba9c bd0019             -	lda FCBT,x
  2234  ba9f 29ff00             	and #$00ff
  2235  baa2 f00f               	beq .free
  2236  baa4 8a                 	txa
  2237  baa5 18                 	clc
  2238  baa6 692000             	adc #32
  2239  baa9 aa                 	tax
  2240  baaa e00001             	cpx #256
  2241  baad d0ed               	bne -
  2242  baaf a94200             	lda #$42
  2243  bab2 60                 	rts
  2244  bab3 86ba               .free	stx v1
  2245  bab5 a21e00             	ldx #30
  2246  bab8 7440               -	stz f,x
  2247  baba ca                 	dex
  2248  babb ca                 	dex
  2249  babc 10fa               	bpl -
  2250  babe e220               	+A8
  2251  bac0 a901               	lda #1
  2252  bac2 8540               	sta f_used
  2253  bac4 a52a               	lda r_dev
  2254  bac6 8541               	sta f_dev
  2255  bac8 a5b8               	lda v0
  2256  baca 8542               	sta f_stor
  2257  bacc adea1a             	lda ENT+$1e
  2258  bacf 8543               	sta f_acc
  2259  bad1 a532               	lda r_entno
  2260  bad3 8547               	sta f_entno
  2261  bad5 c220               	+A16
  2262  bad7 a530               	lda r_block
  2263  bad9 854c               	sta f_dirblk
  2264  badb a52c               	lda r_isvol
  2265  badd f014               	beq .file
  2266  badf a90200             	lda #2
  2267  bae2 8548               	sta f_key
  2268  bae4 a90008             	lda #4*512
  2269  bae7 854e               	sta f_eof
  2270  bae9 e220               	+A8
  2271  baeb a901               	lda #$01		; (read only)
  2272  baed 8543               	sta f_acc
  2273  baef c220               	+A16
  2274  baf1 8024               	bra .buf
  2275  baf3 addd1a             .file	lda ENT+$11
  2276  baf6 8548               	sta f_key
  2277  baf8 addf1a             	lda ENT+$13
  2278  bafb 854a               	sta f_bused
  2279  bafd ade11a             	lda ENT+$15
  2280  bb00 854e               	sta f_eof
  2281  bb02 ade31a             	lda ENT+$17
  2282  bb05 29ff00             	and #$00ff
  2283  bb08 8550               	sta f_eof+2
  2284  bb0a a5b8               	lda v0
  2285  bb0c c90d00             	cmp #$0d
  2286  bb0f d006               	bne .buf
  2287  bb11 a9fd00             	lda #$fd		; directories are read only
  2288  bb14 203bbb             	jsr dirtyand_acc
  2289  bb17 a514               .buf	lda ubuf
  2290  bb19 8556               	sta f_iobuf
  2291  bb1b a516               	lda ubuf+2
  2292  bb1d 8558               	sta f_iobuf+2
  2293  bb1f a9ffff             	lda #$ffff
  2294  bb22 855a               	sta f_datafb
  2295  bb24 a5ba               	lda v1
  2296  bb26 8502               	sta curfcb		; (the exit puts f in its slot)
  2297  bb28 4a                 	lsr
  2298  bb29 4a                 	lsr
  2299  bb2a 4a                 	lsr
  2300  bb2b 4a                 	lsr
  2301  bb2c 4a                 	lsr
  2302  bb2d 1a                 	inc
  2303  bb2e e220               	+A8
  2304  bb30 a00700             	ldy #7
  2305  bb33 970c               	sta [parm],y
  2306  bb35 c220               	+A16
  2307  bb37 a90000             	lda #0
  2308  bb3a 60                 	rts
  2309                          	!zone dirtyand_acc
  2310                          dirtyand_acc			; f_acc &= A
  2311  bb3b e220               	+A8
  2312  bb3d 2543               	and f_acc
  2313  bb3f 8543               	sta f_acc
  2314  bb41 c220               	+A16
  2315  bb43 60                 	rts
  2316                          
  2317                          	!zone c_newline
  2318                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2319  bb44 203aba             	jsr reffcb
  2320  bb47 a00200             	ldy #2
  2321  bb4a b70c               	lda [parm],y
  2322  bb4c 8544               	sta f_nlm		; (and f_nlc)
  2323  bb4e a90000             	lda #0
  2324  bb51 60                 	rts
  2325                          
  2326                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2327                          	!zone flushfcb
  2328                          flushfcb
  2329  bb52 a541               	lda f_dev
  2330  bb54 29ff00             	and #$00ff
  2331  bb57 8518               	sta io_dev
  2332  bb59 a546               	lda f_dirty
  2333  bb5b 290100             	and #$0001
  2334  bb5e f007               	beq +
  2335  bb60 a55c               	lda f_datablk
  2336  bb62 f003               	beq +
  2337  bb64 2001bc             	jsr wrdata
  2338  bb67 a9fe00             +	lda #$fe
  2339  bb6a 201aad             	jsr dirtyand
  2340  bb6d a546               	lda f_dirty
  2341  bb6f 290200             	and #$0002
  2342  bb72 f00a               	beq +
  2343  bb74 a55e               	lda f_idxblk
  2344  bb76 f006               	beq +
  2345  bb78 20efbb             	jsr fbuf_idx
  2346  bb7b 20dbad             	jsr wrb
  2347  bb7e a9fd00             +	lda #$fd
  2348  bb81 201aad             	jsr dirtyand
  2349  bb84 a546               	lda f_dirty
  2350  bb86 290400             	and #$0004
  2351  bb89 f04f               	beq .ret
  2352  bb8b a54c               	lda f_dirblk
  2353  bb8d 20eead             	jsr rd_blk
  2354  bb90 a547               	lda f_entno
  2355  bb92 29ff00             	and #$00ff
  2356  bb95 aa                 	tax
  2357  bb96 a90013             	lda #BLK
  2358  bb99 2098ac             	jsr setep
  2359  bb9c e220               	+A8
  2360  bb9e b222               	lda (ep)
  2361  bba0 290f               	and #$0f
  2362  bba2 85b0               	sta w6
  2363  bba4 a542               	lda f_stor
  2364  bba6 0a                 	asl
  2365  bba7 0a                 	asl
  2366  bba8 0a                 	asl
  2367  bba9 0a                 	asl
  2368  bbaa 05b0               	ora w6
  2369  bbac 9222               	sta (ep)
  2370  bbae a01700             	ldy #$17
  2371  bbb1 a550               	lda f_eof+2
  2372  bbb3 9122               	sta (ep),y
  2373  bbb5 c220               	+A16
  2374  bbb7 a548               	lda f_key
  2375  bbb9 a01100             	ldy #$11
  2376  bbbc 9122               	sta (ep),y
  2377  bbbe a54a               	lda f_bused
  2378  bbc0 a01300             	ldy #$13
  2379  bbc3 9122               	sta (ep),y
  2380  bbc5 a54e               	lda f_eof
  2381  bbc7 a01500             	ldy #$15
  2382  bbca 9122               	sta (ep),y
  2383  bbcc 2038ad             	jsr stamp
  2384  bbcf a02100             	ldy #$21
  2385  bbd2 20f0ac             	jsr putwhen
  2386  bbd5 a54c               	lda f_dirblk
  2387  bbd7 20f3ad             	jsr wr_blk
  2388  bbda a9fb00             .ret	lda #$fb
  2389  bbdd 201aad             	jsr dirtyand
  2390  bbe0 a90000             	lda #0
  2391  bbe3 60                 	rts
  2392                          
  2393                          	!zone fbuf_data
  2394                          fbuf_data			; io: block A of f's device, f's data buffer
  2395  bbe4 851a               	sta io_blk
  2396  bbe6 a556               	lda f_iobuf
  2397  bbe8 851c               	sta io_buf
  2398  bbea a558               	lda f_iobuf+2
  2399  bbec 851e               	sta io_buf+2
  2400  bbee 60                 	rts
  2401                          	!zone fbuf_idx
  2402                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2403  bbef 851a               	sta io_blk
  2404  bbf1 a556               	lda f_iobuf
  2405  bbf3 18                 	clc
  2406  bbf4 690002             	adc #512
  2407  bbf7 851c               	sta io_buf
  2408  bbf9 a558               	lda f_iobuf+2
  2409  bbfb 690000             	adc #0
  2410  bbfe 851e               	sta io_buf+2
  2411  bc00 60                 	rts
  2412                          	!zone wrdata
  2413                          wrdata				; write the data buffer to f_datablk
  2414  bc01 a55c               	lda f_datablk
  2415  bc03 20e4bb             	jsr fbuf_data
  2416  bc06 4cdbad             	jmp wrb
  2417                          
  2418                          	!zone loadidx
  2419                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2420  bc09 c55e               	cmp f_idxblk
  2421  bc0b d001               	bne +
  2422  bc0d 60                 	rts
  2423  bc0e 85b0               +	sta w6
  2424  bc10 a546               	lda f_dirty
  2425  bc12 290200             	and #$0002
  2426  bc15 f00a               	beq +
  2427  bc17 a55e               	lda f_idxblk
  2428  bc19 f006               	beq +
  2429  bc1b 20efbb             	jsr fbuf_idx
  2430  bc1e 20dbad             	jsr wrb
  2431  bc21 a9fd00             +	lda #$fd
  2432  bc24 201aad             	jsr dirtyand
  2433  bc27 a5b0               	lda w6
  2434  bc29 20efbb             	jsr fbuf_idx
  2435  bc2c 20d2ad             	jsr rdb
  2436  bc2f a5b0               	lda w6
  2437  bc31 855e               	sta f_idxblk
  2438  bc33 60                 	rts
  2439                          
  2440                          	!zone fileblock
  2441                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2442  bc34 202eb1             	jsr alloc
  2443  bc37 e64a               	inc f_bused
  2444  bc39 48                 	pha
  2445  bc3a a90400             	lda #$04
  2446  bc3d 2011ad             	jsr dirtyor
  2447  bc40 68                 	pla
  2448  bc41 60                 	rts
  2449                          
  2450                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2451                          ; any index blocks, growing the file's storage type) if it isn't there
  2452                          	!zone mapblock
  2453                          mapblock
  2454  bc42 64b6               	stz mb
  2455  bc44 20fcb0             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  2456  bc47 a548               	lda f_key
  2457  bc49 f041               	beq .bad
  2458  bc4b c528               	cmp vb_total
  2459  bc4d b03d               	bcs .bad
  2460  bc4f a542               	lda f_stor
  2461  bc51 29ff00             	and #$00ff
  2462  bc54 c90d00             	cmp #$0d
  2463  bc57 d039               	bne .nd
  2464  bc59 a548               	lda f_key		; a directory: follow the chain
  2465  bc5b 85a6               	sta w1
  2466  bc5d 20aeaf             	jsr dirok
  2467  bc60 64aa               	stz w3			; (the previous block)
  2468  bc62 a5b2               	lda fb
  2469  bc64 85a8               	sta w2
  2470  bc66 a5a8               -	lda w2
  2471  bc68 f01d               	beq +
  2472  bc6a a5a6               	lda w1
  2473  bc6c f019               	beq +
  2474  bc6e c6a8               	dec w2
  2475  bc70 a5a6               	lda w1
  2476  bc72 a6aa               	ldx w3
  2477  bc74 20ceaf             	jsr dirread
  2478  bc77 a5a6               	lda w1
  2479  bc79 85aa               	sta w3
  2480  bc7b ad0213             	lda BLK+2
  2481  bc7e 85a6               	sta w1
  2482  bc80 f0e4               	beq -
  2483  bc82 20aeaf             	jsr dirok
  2484  bc85 80df               	bra -
  2485  bc87 a5a6               +	lda w1
  2486  bc89 85b6               	sta mb
  2487  bc8b 60                 	rts
  2488  bc8c a95a00             .bad	lda #$5a
  2489  bc8f 4c07ac             	jmp throw
  2490  bc92 a5b2               .nd	lda fb
  2491  bc94 c90080             	cmp #128*256
  2492  bc97 9006               	bcc +
  2493  bc99 a94d00             	lda #$4d
  2494  bc9c 4c07ac             	jmp throw
  2495  bc9f a542               +	lda f_stor
  2496  bca1 29ff00             	and #$00ff
  2497  bca4 c90100             	cmp #$01
  2498  bca7 d036               	bne .notseed
  2499  bca9 a5b2               	lda fb
  2500  bcab d005               	bne +
  2501  bcad a548               	lda f_key
  2502  bcaf 85b6               	sta mb
  2503  bcb1 60                 	rts
  2504  bcb2 a5b4               +	lda alloc_f
  2505  bcb4 d001               	bne +
  2506  bcb6 60                 	rts
  2507  bcb7 2034bc             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2508  bcba 85aa               	sta w3
  2509  bcbc 2009bc             	jsr loadidx
  2510  bcbf e220               	+A8
  2511  bcc1 a00002             	ldy #512
  2512  bcc4 a548               	lda f_key
  2513  bcc6 9756               	sta [f_iobuf],y
  2514  bcc8 a00003             	ldy #768
  2515  bccb a549               	lda f_key+1
  2516  bccd 9756               	sta [f_iobuf],y
  2517  bccf a902               	lda #$02
  2518  bcd1 8542               	sta f_stor
  2519  bcd3 c220               	+A16
  2520  bcd5 a90200             	lda #$02
  2521  bcd8 2011ad             	jsr dirtyor
  2522  bcdb a5aa               	lda w3
  2523  bcdd 8548               	sta f_key
  2524                          .notseed
  2525  bcdf a548               	lda f_key
  2526  bce1 85ac               	sta w4			; ib
  2527  bce3 a542               	lda f_stor
  2528  bce5 29ff00             	and #$00ff
  2529  bce8 c90200             	cmp #$02
  2530  bceb d036               	bne .tree
  2531  bced a5b2               	lda fb
  2532  bcef c90001             	cmp #256
  2533  bcf2 b003               	bcs +
  2534  bcf4 4c81bd             	jmp .idx
  2535  bcf7 a5b4               +	lda alloc_f
  2536  bcf9 d001               	bne +
  2537  bcfb 60                 	rts
  2538  bcfc 2034bc             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2539  bcff 85aa               	sta w3
  2540  bd01 20f8ad             	jsr rd_blk2
  2541  bd04 e220               	+A8
  2542  bd06 a548               	lda f_key
  2543  bd08 8d0015             	sta BLK2
  2544  bd0b a549               	lda f_key+1
  2545  bd0d 8d0016             	sta BLK2+256
  2546  bd10 c220               	+A16
  2547  bd12 a5aa               	lda w3
  2548  bd14 2000ae             	jsr wr_blk2
  2549  bd17 a5aa               	lda w3
  2550  bd19 8548               	sta f_key
  2551  bd1b e220               	+A8
  2552  bd1d a903               	lda #$03
  2553  bd1f 8542               	sta f_stor
  2554  bd21 c220               	+A16
  2555  bd23 a542               .tree	lda f_stor
  2556  bd25 29ff00             	and #$00ff
  2557  bd28 c90300             	cmp #$03
  2558  bd2b d054               	bne .idx
  2559  bd2d a5b2               	lda fb
  2560  bd2f eb                 	xba
  2561  bd30 29ff00             	and #$00ff
  2562  bd33 85ae               	sta w5			; mi
  2563  bd35 a548               	lda f_key
  2564  bd37 20f8ad             	jsr rd_blk2
  2565  bd3a a6ae               	ldx w5
  2566  bd3c bd0015             	lda BLK2,x
  2567  bd3f 29ff00             	and #$00ff
  2568  bd42 85ac               	sta w4
  2569  bd44 bd0016             	lda BLK2+256,x
  2570  bd47 29ff00             	and #$00ff
  2571  bd4a eb                 	xba
  2572  bd4b 05ac               	ora w4
  2573  bd4d 85ac               	sta w4
  2574  bd4f c528               	cmp vb_total
  2575  bd51 b009               	bcs .bad3
  2576  bd53 a5ac               	lda w4
  2577  bd55 d02a               	bne .idx
  2578  bd57 a5b4               	lda alloc_f
  2579  bd59 d007               	bne +
  2580  bd5b 60                 	rts
  2581  bd5c a95a00             .bad3	lda #$5a
  2582  bd5f 4c07ac             	jmp throw
  2583  bd62 2034bc             +	jsr fileblock
  2584  bd65 85ac               	sta w4
  2585  bd67 a548               	lda f_key
  2586  bd69 20f8ad             	jsr rd_blk2
  2587  bd6c a6ae               	ldx w5
  2588  bd6e e220               	+A8
  2589  bd70 a5ac               	lda w4
  2590  bd72 9d0015             	sta BLK2,x
  2591  bd75 a5ad               	lda w4+1
  2592  bd77 9d0016             	sta BLK2+256,x
  2593  bd7a c220               	+A16
  2594  bd7c a548               	lda f_key
  2595  bd7e 2000ae             	jsr wr_blk2
  2596  bd81 a5ac               .idx	lda w4
  2597  bd83 2009bc             	jsr loadidx
  2598  bd86 a5b2               	lda fb
  2599  bd88 29ff00             	and #$00ff
  2600  bd8b 18                 	clc
  2601  bd8c 690002             	adc #512
  2602  bd8f a8                 	tay
  2603  bd90 b756               	lda [f_iobuf],y
  2604  bd92 29ff00             	and #$00ff
  2605  bd95 85b6               	sta mb
  2606  bd97 98                 	tya
  2607  bd98 18                 	clc
  2608  bd99 690001             	adc #256
  2609  bd9c a8                 	tay
  2610  bd9d b756               	lda [f_iobuf],y
  2611  bd9f 29ff00             	and #$00ff
  2612  bda2 eb                 	xba
  2613  bda3 05b6               	ora mb
  2614  bda5 85b6               	sta mb
  2615  bda7 c528               	cmp vb_total
  2616  bda9 b034               	bcs .bad2
  2617  bdab a5b6               	lda mb
  2618  bdad d02f               	bne .ret
  2619  bdaf a5b4               	lda alloc_f
  2620  bdb1 f02b               	beq .ret
  2621  bdb3 2034bc             	jsr fileblock
  2622  bdb6 85b6               	sta mb
  2623  bdb8 a5b2               	lda fb
  2624  bdba 29ff00             	and #$00ff
  2625  bdbd 18                 	clc
  2626  bdbe 690002             	adc #512
  2627  bdc1 a8                 	tay
  2628  bdc2 e220               	+A8
  2629  bdc4 a5b6               	lda mb
  2630  bdc6 9756               	sta [f_iobuf],y
  2631  bdc8 c220               	+A16
  2632  bdca 98                 	tya
  2633  bdcb 18                 	clc
  2634  bdcc 690001             	adc #256
  2635  bdcf a8                 	tay
  2636  bdd0 e220               	+A8
  2637  bdd2 a5b7               	lda mb+1
  2638  bdd4 9756               	sta [f_iobuf],y
  2639  bdd6 c220               	+A16
  2640  bdd8 a90200             	lda #$02
  2641  bddb 2011ad             	jsr dirtyor
  2642  bdde 60                 .ret	rts
  2643  bddf a95a00             .bad2	lda #$5a
  2644  bde2 4c07ac             	jmp throw
  2645                          
  2646                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2647                          	!zone loaddata
  2648                          loaddata
  2649  bde5 a55a               	lda f_datafb
  2650  bde7 c5b2               	cmp fb
  2651  bde9 d009               	bne .diff
  2652  bdeb a55c               	lda f_datablk
  2653  bded d004               	bne .ret
  2654  bdef a5b4               	lda alloc_f
  2655  bdf1 d015               	bne .map
  2656  bdf3 60                 .ret	rts
  2657  bdf4 a546               .diff	lda f_dirty
  2658  bdf6 290100             	and #$0001
  2659  bdf9 f007               	beq +
  2660  bdfb a55c               	lda f_datablk
  2661  bdfd f003               	beq +
  2662  bdff 2001bc             	jsr wrdata
  2663  be02 a9fe00             +	lda #$fe
  2664  be05 201aad             	jsr dirtyand
  2665  be08 2042bc             .map	jsr mapblock
  2666  be0b a55a               	lda f_datafb
  2667  be0d c5b2               	cmp fb
  2668  be0f f018               	beq .set
  2669  be11 a5b6               	lda mb
  2670  be13 f008               	beq .zero
  2671  be15 20e4bb             	jsr fbuf_data
  2672  be18 20d2ad             	jsr rdb
  2673  be1b 800c               	bra .set
  2674  be1d a0fe01             .zero	ldy #510
  2675  be20 a90000             	lda #0
  2676  be23 9756               -	sta [f_iobuf],y
  2677  be25 88                 	dey
  2678  be26 88                 	dey
  2679  be27 10fa               	bpl -
  2680  be29 a5b2               .set	lda fb
  2681  be2b 855a               	sta f_datafb
  2682  be2d a5b6               	lda mb
  2683  be2f 855c               	sta f_datablk
  2684  be31 60                 	rts
  2685                          
  2686                          	!zone markgeeof
  2687                          markgeeof			; carry set if f_mark >= f_eof
  2688  be32 a554               	lda f_mark+2
  2689  be34 c550               	cmp f_eof+2
  2690  be36 d004               	bne +
  2691  be38 a552               	lda f_mark
  2692  be3a c54e               	cmp f_eof
  2693  be3c 60                 +	rts
  2694                          
  2695                          	!zone c_read
  2696                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2697  be3d a90000             	lda #0			; +7 trans_count (r)
  2698  be40 a00700             	ldy #7
  2699  be43 970c               	sta [parm],y
  2700  be45 203aba             	jsr reffcb
  2701  be48 a00200             	ldy #2
  2702  be4b a21400             	ldx #ubuf
  2703  be4e 2068ac             	jsr getptr
  2704  be51 a00500             	ldy #5
  2705  be54 b70c               	lda [parm],y
  2706  be56 85cc               	sta count
  2707  be58 64ca               	stz trans
  2708  be5a a543               	lda f_acc
  2709  be5c 290100             	and #$0001
  2710  be5f d004               	bne +
  2711  be61 a94e00             	lda #$4e
  2712  be64 60                 	rts
  2713  be65 2032be             +	jsr markgeeof
  2714  be68 9008               	bcc +
  2715  be6a a5cc               	lda count
  2716  be6c f003               	beq ++
  2717  be6e a94c00             	lda #$4c
  2718  be71 60                 ++	rts
  2719  be72 a984be             +	lda #readloop
  2720  be75 8520               	sta tryvec
  2721  be77 2010ac             	jsr trycall
  2722                          	!zone transout
  2723                          transout			; (A = the error) the transfer count into the table
  2724  be7a 48                 	pha
  2725  be7b a5ca               	lda trans
  2726  be7d a00700             	ldy #7
  2727  be80 970c               	sta [parm],y
  2728  be82 68                 	pla
  2729  be83 60                 	rts
  2730                          	!zone readloop
  2731                          readloop
  2732  be84 a5ca               	lda trans
  2733  be86 c5cc               	cmp count
  2734  be88 b03c               	bcs .done
  2735  be8a 2032be             	jsr markgeeof
  2736  be8d b037               	bcs .done
  2737  be8f a553               	lda f_mark+1
  2738  be91 4a                 	lsr
  2739  be92 85b2               	sta fb
  2740  be94 64b4               	stz alloc_f
  2741  be96 20e5bd             	jsr loaddata
  2742  be99 a552               	lda f_mark
  2743  be9b 29ff01             	and #$01ff
  2744  be9e a8                 	tay
  2745  be9f e220               	+A8
  2746  bea1 b756               	lda [f_iobuf],y
  2747  bea3 a4ca               	ldy trans
  2748  bea5 9714               	sta [ubuf],y
  2749  bea7 85ce               	sta ch
  2750  bea9 c220               	+A16
  2751  beab e6ca               	inc trans
  2752  bead e652               	inc f_mark
  2753  beaf d002               	bne +
  2754  beb1 e654               	inc f_mark+2
  2755  beb3 a544               +	lda f_nlm
  2756  beb5 29ff00             	and #$00ff
  2757  beb8 f0ca               	beq readloop
  2758  beba e220               	+A8
  2759  bebc a5ce               	lda ch
  2760  bebe 2544               	and f_nlm
  2761  bec0 c545               	cmp f_nlc
  2762  bec2 c220               	+A16
  2763  bec4 d0be               	bne readloop
  2764  bec6 a90000             .done	lda #0
  2765  bec9 60                 	rts
  2766                          
  2767                          	!zone c_write
  2768                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2769  beca a90000             	lda #0			; +7 trans_count (r)
  2770  becd a00700             	ldy #7
  2771  bed0 970c               	sta [parm],y
  2772  bed2 203aba             	jsr reffcb
  2773  bed5 a00200             	ldy #2
  2774  bed8 a21400             	ldx #ubuf
  2775  bedb 2068ac             	jsr getptr
  2776  bede a00500             	ldy #5
  2777  bee1 b70c               	lda [parm],y
  2778  bee3 85cc               	sta count
  2779  bee5 64ca               	stz trans
  2780  bee7 a543               	lda f_acc
  2781  bee9 290200             	and #$0002
  2782  beec d004               	bne +
  2783  beee a94e00             	lda #$4e
  2784  bef1 60                 	rts
  2785  bef2 a9fdbe             +	lda #writeloop
  2786  bef5 8520               	sta tryvec
  2787  bef7 2010ac             	jsr trycall
  2788  befa 4c7abe             	jmp transout
  2789                          	!zone writeloop
  2790                          writeloop
  2791  befd a5ca               	lda trans
  2792  beff c5cc               	cmp count
  2793  bf01 b061               	bcs .done
  2794  bf03 a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2795  bf05 c9ff00             	cmp #$00ff
  2796  bf08 d00b               	bne +
  2797  bf0a a552               	lda f_mark
  2798  bf0c c9ffff             	cmp #$ffff
  2799  bf0f d004               	bne +
  2800  bf11 a94d00             	lda #$4d
  2801  bf14 60                 	rts
  2802  bf15 a553               +	lda f_mark+1
  2803  bf17 4a                 	lsr
  2804  bf18 85b2               	sta fb
  2805  bf1a a90100             	lda #1
  2806  bf1d 85b4               	sta alloc_f
  2807  bf1f 20e5bd             	jsr loaddata
  2808  bf22 a4ca               	ldy trans
  2809  bf24 e220               	+A8
  2810  bf26 b714               	lda [ubuf],y
  2811  bf28 85ce               	sta ch
  2812  bf2a c220               	+A16
  2813  bf2c a552               	lda f_mark
  2814  bf2e 29ff01             	and #$01ff
  2815  bf31 a8                 	tay
  2816  bf32 e220               	+A8
  2817  bf34 a5ce               	lda ch
  2818  bf36 9756               	sta [f_iobuf],y
  2819  bf38 c220               	+A16
  2820  bf3a a90100             	lda #$01
  2821  bf3d 2011ad             	jsr dirtyor
  2822  bf40 e6ca               	inc trans
  2823  bf42 e652               	inc f_mark
  2824  bf44 d002               	bne +
  2825  bf46 e654               	inc f_mark+2
  2826  bf48 a550               +	lda f_eof+2		; past the end: the end moves
  2827  bf4a c554               	cmp f_mark+2
  2828  bf4c d004               	bne +
  2829  bf4e a54e               	lda f_eof
  2830  bf50 c552               	cmp f_mark
  2831  bf52 b0a9               +	bcs writeloop
  2832  bf54 a552               	lda f_mark
  2833  bf56 854e               	sta f_eof
  2834  bf58 a554               	lda f_mark+2
  2835  bf5a 8550               	sta f_eof+2
  2836  bf5c a90400             	lda #$04
  2837  bf5f 2011ad             	jsr dirtyor
  2838  bf62 8099               	bra writeloop
  2839  bf64 a5cc               .done	lda count
  2840  bf66 f006               	beq +
  2841  bf68 a90400             	lda #$04		; (the modification date)
  2842  bf6b 2011ad             	jsr dirtyor
  2843  bf6e a90000             +	lda #0
  2844  bf71 60                 	rts
  2845                          
  2846                          	!zone c_flush
  2847                          c_flush				; $CD: +1 ref_num (0 = all)
  2848  bf72 a00100             	ldy #1
  2849  bf75 b70c               	lda [parm],y
  2850  bf77 29ff00             	and #$00ff
  2851  bf7a d032               	bne .one
  2852  bf7c a20000             	ldx #0
  2853  bf7f 86c2               .all	stx v5
  2854  bf81 bd0019             	lda FCBT,x
  2855  bf84 29ff00             	and #$00ff
  2856  bf87 f015               	beq .next
  2857  bf89 8a                 	txa
  2858  bf8a 4a                 	lsr
  2859  bf8b 4a                 	lsr
  2860  bf8c 4a                 	lsr
  2861  bf8d 4a                 	lsr
  2862  bf8e 4a                 	lsr
  2863  bf8f 1a                 	inc
  2864  bf90 20edb9             	jsr getfcb
  2865  bf93 2052bb             	jsr flushfcb
  2866  bf96 2025ba             	jsr putfcb
  2867  bf99 a9ffff             	lda #$ffff
  2868  bf9c 8502               	sta curfcb
  2869  bf9e a5c2               .next	lda v5
  2870  bfa0 18                 	clc
  2871  bfa1 692000             	adc #32
  2872  bfa4 aa                 	tax
  2873  bfa5 e00001             	cpx #256
  2874  bfa8 d0d5               	bne .all
  2875  bfaa a90000             	lda #0
  2876  bfad 60                 	rts
  2877  bfae 20edb9             .one	jsr getfcb
  2878  bfb1 b004               	bcs +
  2879  bfb3 a94300             	lda #$43
  2880  bfb6 60                 	rts
  2881  bfb7 4c52bb             +	jmp flushfcb
  2882                          
  2883                          	!zone c_close
  2884                          c_close				; $CC: +1 ref_num (0 = all)
  2885  bfba a00100             	ldy #1
  2886  bfbd b70c               	lda [parm],y
  2887  bfbf 29ff00             	and #$00ff
  2888  bfc2 d044               	bne .one
  2889  bfc4 64c4               	stz v6			; err
  2890  bfc6 a20000             	ldx #0
  2891  bfc9 86c2               .all	stx v5
  2892  bfcb bd0019             	lda FCBT,x
  2893  bfce 29ff00             	and #$00ff
  2894  bfd1 f026               	beq .next
  2895  bfd3 8a                 	txa
  2896  bfd4 4a                 	lsr
  2897  bfd5 4a                 	lsr
  2898  bfd6 4a                 	lsr
  2899  bfd7 4a                 	lsr
  2900  bfd8 4a                 	lsr
  2901  bfd9 1a                 	inc
  2902  bfda 20edb9             	jsr getfcb
  2903  bfdd a952bb             	lda #flushfcb
  2904  bfe0 8520               	sta tryvec
  2905  bfe2 2010ac             	jsr trycall
  2906  bfe5 a6c4               	ldx v6
  2907  bfe7 d002               	bne +
  2908  bfe9 85c4               	sta v6
  2909  bfeb e220               +	+A8
  2910  bfed 6440               	stz f_used
  2911  bfef c220               	+A16
  2912  bff1 2025ba             	jsr putfcb
  2913  bff4 a9ffff             	lda #$ffff
  2914  bff7 8502               	sta curfcb
  2915  bff9 a5c2               .next	lda v5
  2916  bffb 18                 	clc
  2917  bffc 692000             	adc #32
  2918  bfff aa                 	tax
  2919  c000 e00001             	cpx #256
  2920  c003 d0c4               	bne .all
  2921  c005 a5c4               	lda v6
  2922  c007 60                 	rts
  2923  c008 20edb9             .one	jsr getfcb
  2924  c00b b004               	bcs +
  2925  c00d a94300             	lda #$43
  2926  c010 60                 	rts
  2927  c011 e220               +	+A8
  2928  c013 6440               	stz f_used		; (closed even if the flush fails)
  2929  c015 c220               	+A16
  2930  c017 4c52bb             	jmp flushfcb
  2931                          
  2932                          	!zone c_setmark
  2933                          c_setmark			; $CE: +1 ref_num, +2 position
  2934  c01a 203aba             	jsr reffcb
  2935  c01d 203cc0             	jsr parm24
  2936  c020 a550               	lda f_eof+2
  2937  c022 c5c8               	cmp v8
  2938  c024 d004               	bne +
  2939  c026 a54e               	lda f_eof
  2940  c028 c5c6               	cmp v7
  2941  c02a b004               +	bcs +
  2942  c02c a94d00             	lda #$4d
  2943  c02f 60                 	rts
  2944  c030 a5c6               +	lda v7
  2945  c032 8552               	sta f_mark
  2946  c034 a5c8               	lda v8
  2947  c036 8554               	sta f_mark+2
  2948  c038 a90000             	lda #0
  2949  c03b 60                 	rts
  2950                          
  2951                          	!zone parm24
  2952                          parm24				; v8:v7 = the 3 byte value at +2
  2953  c03c a00200             	ldy #2
  2954  c03f b70c               	lda [parm],y
  2955  c041 85c6               	sta v7
  2956  c043 a00400             	ldy #4
  2957  c046 b70c               	lda [parm],y
  2958  c048 29ff00             	and #$00ff
  2959  c04b 85c8               	sta v8
  2960  c04d 60                 	rts
  2961                          
  2962                          	!zone out24
  2963                          out24				; the 3 byte value v8:v7 to +2
  2964  c04e a5c6               	lda v7
  2965  c050 a00200             	ldy #2
  2966  c053 970c               	sta [parm],y
  2967  c055 e220               	+A8
  2968  c057 a5c8               	lda v8
  2969  c059 a00400             	ldy #4
  2970  c05c 970c               	sta [parm],y
  2971  c05e c220               	+A16
  2972  c060 a90000             	lda #0
  2973  c063 60                 	rts
  2974                          
  2975                          	!zone c_getmark
  2976                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2977  c064 203aba             	jsr reffcb
  2978  c067 a552               	lda f_mark
  2979  c069 85c6               	sta v7
  2980  c06b a554               	lda f_mark+2
  2981  c06d 85c8               	sta v8
  2982  c06f 80dd               	bra out24
  2983                          
  2984                          	!zone c_geteof
  2985                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2986  c071 203aba             	jsr reffcb
  2987  c074 a54e               	lda f_eof
  2988  c076 85c6               	sta v7
  2989  c078 a550               	lda f_eof+2
  2990  c07a 85c8               	sta v8
  2991  c07c 80d0               	bra out24
  2992                          
  2993                          	!zone c_seteof
  2994                          c_seteof			; $D0: +1 ref_num, +2 eof
  2995  c07e 203aba             	jsr reffcb
  2996  c081 a543               	lda f_acc
  2997  c083 290200             	and #$0002
  2998  c086 d004               	bne +
  2999  c088 a94e00             	lda #$4e
  3000  c08b 60                 	rts
  3001  c08c 203cc0             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  3002  c08f a5c8               	lda v8
  3003  c091 c550               	cmp f_eof+2
  3004  c093 d004               	bne +
  3005  c095 a5c6               	lda v7
  3006  c097 c54e               	cmp f_eof
  3007  c099 9003               +	bcc +
  3008  c09b 4c1cc1             	jmp .set
  3009  c09e 2052bb             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  3010  c0a1 a5c6               	lda v7			; always stays)
  3011  c0a3 18                 	clc
  3012  c0a4 69ff01             	adc #511
  3013  c0a7 85d0               	sta dv0
  3014  c0a9 a5c8               	lda v8
  3015  c0ab 690000             	adc #0
  3016  c0ae 85d2               	sta dv1
  3017  c0b0 2023ad             	jsr div512
  3018  c0b3 d003               	bne +
  3019  c0b5 a90100             	lda #1
  3020  c0b8 85b8               +	sta v0			; keep
  3021  c0ba a54e               	lda f_eof
  3022  c0bc 18                 	clc
  3023  c0bd 69ff01             	adc #511
  3024  c0c0 85d0               	sta dv0
  3025  c0c2 a550               	lda f_eof+2
  3026  c0c4 690000             	adc #0
  3027  c0c7 85d2               	sta dv1
  3028  c0c9 2023ad             	jsr div512
  3029  c0cc 85ba               	sta v1			; have
  3030  c0ce a5b8               	lda v0
  3031  c0d0 85bc               	sta v2			; fb
  3032  c0d2 a5bc               .l	lda v2
  3033  c0d4 c5ba               	cmp v1
  3034  c0d6 b03a               	bcs .done
  3035  c0d8 85b2               	sta fb
  3036  c0da 64b4               	stz alloc_f
  3037  c0dc 2042bc             	jsr mapblock
  3038  c0df a5b6               	lda mb
  3039  c0e1 f02b               	beq .next
  3040  c0e3 20beb1             	jsr release
  3041  c0e6 a5bc               	lda v2
  3042  c0e8 29ff00             	and #$00ff
  3043  c0eb 18                 	clc
  3044  c0ec 690002             	adc #512
  3045  c0ef a8                 	tay
  3046  c0f0 e220               	+A8
  3047  c0f2 a900               	lda #0
  3048  c0f4 9756               	sta [f_iobuf],y
  3049  c0f6 c220               	+A16
  3050  c0f8 98                 	tya
  3051  c0f9 18                 	clc
  3052  c0fa 690001             	adc #256
  3053  c0fd a8                 	tay
  3054  c0fe e220               	+A8
  3055  c100 a900               	lda #0
  3056  c102 9756               	sta [f_iobuf],y
  3057  c104 c220               	+A16
  3058  c106 a90200             	lda #$02
  3059  c109 2011ad             	jsr dirtyor
  3060  c10c c64a               	dec f_bused
  3061  c10e e6bc               .next	inc v2
  3062  c110 80c0               	bra .l
  3063  c112 2052bb             .done	jsr flushfcb
  3064  c115 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  3065  c118 855a               	sta f_datafb
  3066  c11a 645c               	stz f_datablk
  3067  c11c a5c6               .set	lda v7
  3068  c11e 854e               	sta f_eof
  3069  c120 a5c8               	lda v8
  3070  c122 8550               	sta f_eof+2
  3071  c124 a554               	lda f_mark+2		; mark > eof: mark = eof
  3072  c126 c5c8               	cmp v8
  3073  c128 d004               	bne +
  3074  c12a a552               	lda f_mark
  3075  c12c c5c6               	cmp v7
  3076  c12e f00a               +	beq +
  3077  c130 9008               	bcc +
  3078  c132 a5c6               	lda v7
  3079  c134 8552               	sta f_mark
  3080  c136 a5c8               	lda v8
  3081  c138 8554               	sta f_mark+2
  3082  c13a a90400             +	lda #$04
  3083  c13d 2011ad             	jsr dirtyor
  3084  c140 a90000             	lda #0
  3085  c143 60                 	rts
  3086                          
  3087                          	!zone c_setbuf
  3088                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  3089  c144 203aba             	jsr reffcb
  3090  c147 a00200             	ldy #2
  3091  c14a a21400             	ldx #ubuf
  3092  c14d 2068ac             	jsr getptr
  3093  c150 a00000             	ldy #0
  3094  c153 b756               -	lda [f_iobuf],y
  3095  c155 9714               	sta [ubuf],y
  3096  c157 c8                 	iny
  3097  c158 c8                 	iny
  3098  c159 c00004             	cpy #1024
  3099  c15c d0f5               	bne -
  3100  c15e a514               	lda ubuf
  3101  c160 8556               	sta f_iobuf
  3102  c162 a516               	lda ubuf+2
  3103  c164 8558               	sta f_iobuf+2
  3104  c166 a90000             	lda #0
  3105  c169 60                 	rts
  3106                          
  3107                          	!zone c_getbuf
  3108                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  3109  c16a 203aba             	jsr reffcb
  3110  c16d a556               	lda f_iobuf
  3111  c16f 85c6               	sta v7
  3112  c171 a558               	lda f_iobuf+2
  3113  c173 85c8               	sta v8
  3114  c175 4c4ec0             	jmp out24
  3115                          
  3116                          ; ================================================================ the ROM filer and CATALOG
  3117                          ; (moved here from bank $1C, which BASIC's data fills: mli816.a there has only the header)
  3118                          ;
  3119                          ; The filer and CATALOG run in native mode with D = FIDP ($1200) and DB = $00, A, X and Y
  3120                          ; 16 bits wide at every JSR/RTS boundary, and call the MLI like any program (JSL core_mli
  3121                          ; with the inline call number and parameter table, FI_PARM but for GET_FILE_INFO's FI_INFO
  3122                          ; in CO, S, L and T). Their labels are named fi... RAM: $1200-$12FF (direct page),
  3123                          ; $1C00-$1FFF (below), the I/O buffer at $17A000-$17A3FF, and for CO a second one at
  3124                          ; $17A400-$17A7FF (BASIC's SAVE/LOAD one) and its data at $17A800-$17B7FF (TYPE and H
  3125                          ; read 512 bytes at a time there).
  3126                          
  3127                          FIDP		= $1200
  3128                          FI_LINE		= $1c00			; the command line (up to 70 characters, 0 ended)
  3129                          FI_PARM		= $1c50			; the MLI parameter table (32 bytes)
  3130                          FI_MLIPFX	= PREFIX			; the MLI's own prefix (66)
  3131                          FI_SAVEPFX	= $1c70			; the prefix, kept while CATALOG changes it (66)
  3132                          FI_FULL		= $1cb4			; the full path of the directory being catalogued (66)
  3133                          FI_ARG		= $1d00			; the command's argument, counted (up to 70: a line's 70
  3134                          					; characters, less the command)
  3135                          FI_VOLP		= $1d48			; "/VOL", counted (18)
  3136                          FI_ARG2		= $1d60			; R, CO: the second name; S, L, T: the path (counted, 70)
  3137                          FI_INFO		= $1db0			; CO, S, L, T: GET_FILE_INFO's table (19)
  3138                          FI_DIRBLK	= $1e00			; a directory block (512)
  3139                          FI_IOBUF	= $17a000		; the open directory's I/O buffer (1024); ON_LINE's buffer;
  3140                          					; the file's I/O buffer in CO (the source), S, L, TYPE and H
  3141                          FI_IOBUF2	= $17a400		; CO: the copy's I/O buffer (1024; BASIC's SAVE/LOAD one)
  3142                          FI_KBUF		= $17a800		; CO: the data, FIBUFSZ bytes at a time; TYPE, H: 512
  3143                          FIBUFSZ		= 4096
  3144                          
  3145                          FI_KEYQ_SIZE	= $1bfc00
  3146                          FI_KEYQ_WAITING	= $1bfc01
  3147                          FI_KEYQ_DEQUEUE	= $1bfc02
  3148                          FI_CHAROUT	= $1bfc12
  3149                          FI_REGISTER	= $1bfc13
  3150                          FI_VIDMODE	= $1bfc20
  3151                          
  3152                          ; direct page ($1200)
  3153                          fisp		= $00			; (3+1) puts: the string
  3154                          finum		= $04			; (4) putdec: the number
  3155                          fidigs		= $08			; (12) its digits
  3156                          fiwidth		= $14
  3157                          ficpath		= $16			; (3+1) CATALOG: the path (0: the prefix)
  3158                          fierr		= $1a
  3159                          fifirst		= $1c
  3160                          fient		= $1e			; an entry (bank 0)
  3161                          fie		= $20
  3162                          fiet		= $22
  3163                          fishort		= $24			; 40 column mode: the short catalog
  3164                          firef		= $26
  3165                          fit0		= $28
  3166                          fit1		= $2a
  3167                          fit2		= $2c
  3168                          fidate		= $2e
  3169                          fitime		= $30
  3170                          ficmd		= $32
  3171                          ficmd2		= $34			; the command's second letter AND $DF (CO = COPY, TY = TYPE)
  3172                          finct		= $36			; S, L, T: how many numbers there were
  3173                          fiaddr		= $38			; (4) S, L: the address (the first number)
  3174                          filen		= $3c			; (4) and the length (the second; L: the file's)
  3175                          fitype		= $40			; S, T: the file type (TYPE=xx; S: $06 if none)
  3176                          fihastype	= $42			; nonzero if there was a TYPE=
  3177                          fiv		= $44			; (4) the number being read
  3178                          fikref1		= $48			; CO, S, L: the ref_nums open (0: none): the source (L: the
  3179                          fikref2		= $4a			; file), and the copy (S: the file)
  3180                          fitop		= $4c			; (4) fiaddr + filen
  3181                          fiptr		= $50			; (4) READ/WRITE: where the next piece goes (comes from)
  3182                          firest		= $54			; (4) and how much is left
  3183                          fikerr		= $58			; ficlose: the first error
  3184                          fishex		= $5a			; TYPE, HEXDUMP: 1 = HEXDUMP
  3185                          firow		= $5c			; the rows since the last pause,
  3186                          ficol		= $5e			; the column (TYPE),
  3187                          firows		= $60			; the rows on a page (33 or 16),
  3188                          fiscrw		= $62			; the screen's width (80 or 40),
  3189                          filastcr	= $64			; TYPE: the last byte was a return,
  3190                          fihn		= $66			; HEXDUMP: the bytes in fihl so far,
  3191                          fioff		= $68			; (4) the offset of the line,
  3192                          fihl		= $6c			; (16) the line's bytes
  3193                          ficnt		= $7c			; the bytes READ,
  3194                          fiidx		= $7e			; and the next one
  3195                          
  3196                          !macro MLI .call {			; an MLI call with FI_PARM: carry set and A = the error
  3197                          	jsl CBL+core_mli
  3198                          	!byte .call
  3199                          	!24 FI_PARM
  3200                          }
  3201                          !macro PUTS .s {
  3202                          	lda #.s
  3203                          	jsr fiputs
  3204                          }
  3205                          
  3206                          ; ---------------------------------------------------------------- the ROM filer
  3207                          
  3208                          	!zone fifiler
  3209                          fifiler				; JSL here (native mode): the filer's command line, until Q
  3210  c178 08                 	php
  3211  c179 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  3212  c17b da                 	phx
  3213  c17c 5a                 	phy
  3214  c17d 0b                 	phd
  3215  c17e 8b                 	phb
  3216  c17f a90012             	lda #FIDP
  3217  c182 5b                 	tcd
  3218  c183 f40000             	pea $0000
  3219  c186 ab                 	plb
  3220  c187 ab                 	plb
  3221  c188 a9ecd12003d1       	+PUTS fibanner
  3222  c18e a903d22003d1       .cmd	+PUTS fiprompt
  3223  c194 209ed1             	jsr figetline
  3224  c197 e220               	+A8			; the command: its first letter, then the argument (anything
  3225  c199 a20000             	ldx #0			; after the first space)
  3226  c19c bd001c             -	lda FI_LINE,x
  3227  c19f c920               	cmp #' '
  3228  c1a1 d003               	bne +
  3229  c1a3 e8                 	inx
  3230  c1a4 80f6               	bra -
  3231  c1a6 c961               +	cmp #'a'
  3232  c1a8 9006               	bcc +
  3233  c1aa c97b               	cmp #'z'+1
  3234  c1ac b002               	bcs +
  3235  c1ae e91f               	sbc #$1f
  3236  c1b0 8532               +	sta ficmd
  3237  c1b2 6433               	stz ficmd+1
  3238  c1b4 48                 	pha
  3239  c1b5 bd011c             	lda FI_LINE+1,x		; the second letter: only O matters (o and O, and nothing
  3240  c1b8 29df               	and #$df		; else, AND $DF to O)
  3241  c1ba 8534               	sta ficmd2
  3242  c1bc 6435               	stz ficmd2+1
  3243  c1be 68                 	pla
  3244  c1bf c900               	cmp #0
  3245  c1c1 f016               	beq .arg
  3246  c1c3 bd001c             -	lda FI_LINE,x
  3247  c1c6 f011               	beq .arg
  3248  c1c8 c920               	cmp #' '
  3249  c1ca f003               	beq +
  3250  c1cc e8                 	inx
  3251  c1cd 80f4               	bra -
  3252                          +
  3253  c1cf bd001c             -	lda FI_LINE,x
  3254  c1d2 c920               	cmp #' '
  3255  c1d4 d003               	bne .arg
  3256  c1d6 e8                 	inx
  3257  c1d7 80f6               	bra -
  3258  c1d9 a00000             .arg	ldy #0
  3259  c1dc bd001c             -	lda FI_LINE,x
  3260  c1df f007               	beq +
  3261  c1e1 c8                 	iny
  3262  c1e2 99001d             	sta FI_ARG,y
  3263  c1e5 e8                 	inx
  3264  c1e6 80f4               	bra -
  3265                          +
  3266  c1e8 c00000             -	cpy #0			; (trailing spaces off)
  3267  c1eb f00a               	beq +
  3268  c1ed b9001d             	lda FI_ARG,y
  3269  c1f0 c920               	cmp #' '
  3270  c1f2 d003               	bne +
  3271  c1f4 88                 	dey
  3272  c1f5 80f1               	bra -
  3273  c1f7 98                 +	tya
  3274  c1f8 8d001d             	sta FI_ARG
  3275  c1fb c220               	+A16
  3276  c1fd a532               	lda ficmd
  3277  c1ff f08d               	beq .cmd
  3278  c201 c94f00             	cmp #'O'
  3279  c204 d006               	bne +
  3280  c206 20abc2             	jsr fionline
  3281  c209 4c8ec1             	jmp .cmd
  3282  c20c c95000             +	cmp #'P'
  3283  c20f d006               	bne +
  3284  c211 2054c3             	jsr fiprefix
  3285  c214 4c8ec1             	jmp .cmd
  3286  c217 c94300             +	cmp #'C'
  3287  c21a d013               	bne ++
  3288  c21c a634               	ldx ficmd2		; CO...: COPY; C, CA...: catalog
  3289  c21e e04f00             	cpx #'O'
  3290  c221 d006               	bne +
  3291  c223 207bc4             	jsr ficopycmd
  3292  c226 4c8ec1             	jmp .cmd
  3293  c229 20c0c3             +	jsr ficcmd
  3294  c22c 4c8ec1             	jmp .cmd
  3295  c22f c94400             ++	cmp #'D'
  3296  c232 d006               	bne +
  3297  c234 20f7c4             	jsr fidelete
  3298  c237 4c8ec1             	jmp .cmd
  3299  c23a c95200             +	cmp #'R'
  3300  c23d d006               	bne +
  3301  c23f 2054c4             	jsr firename
  3302  c242 4c8ec1             	jmp .cmd
  3303  c245 c95300             +	cmp #'S'
  3304  c248 d006               	bne +
  3305  c24a 2085c4             	jsr fisavecmd
  3306  c24d 4c8ec1             	jmp .cmd
  3307  c250 c94c00             +	cmp #'L'
  3308  c253 d006               	bne +
  3309  c255 20cbc4             	jsr filoadcmd
  3310  c258 4c8ec1             	jmp .cmd
  3311  c25b c95400             +	cmp #'T'
  3312  c25e d013               	bne ++
  3313  c260 a634               	ldx ficmd2		; TY...: TYPE (show a file); T: set its type
  3314  c262 e05900             	cpx #'Y'
  3315  c265 d006               	bne +
  3316  c267 200ecb             	jsr fityshow
  3317  c26a 4c8ec1             	jmp .cmd
  3318  c26d 20a3c4             +	jsr fitypecmd
  3319  c270 4c8ec1             	jmp .cmd
  3320  c273 c94800             ++	cmp #'H'
  3321  c276 d006               	bne +
  3322  c278 2013cb             	jsr fihexcmd
  3323  c27b 4c8ec1             	jmp .cmd
  3324  c27e c94d00             +	cmp #'M'
  3325  c281 d006               	bne +
  3326  c283 201ec4             	jsr fimkdir
  3327  c286 4c8ec1             	jmp .cmd
  3328  c289 c93f00             +	cmp #'?'
  3329  c28c d009               	bne +
  3330  c28e a90ad22003d1       	+PUTS fihelp
  3331  c294 4c8ec1             	jmp .cmd
  3332  c297 c95100             +	cmp #'Q'
  3333  c29a f009               	beq .quit
  3334  c29c a9fad42003d1       	+PUTS fiunknown
  3335  c2a2 4c8ec1             	jmp .cmd
  3336  c2a5 ab                 .quit	plb
  3337  c2a6 2b                 	pld
  3338  c2a7 7a                 	ply
  3339  c2a8 fa                 	plx
  3340  c2a9 28                 	plp
  3341  c2aa 6b                 	rtl
  3342                          
  3343                          	!zone fionline
  3344                          fionline			; O: the volumes online
  3345  c2ab a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
  3346  c2ae a90000             	lda #0			; device 0 with an error starts with one too)
  3347  c2b1 9f00a017           -	sta FI_IOBUF,x
  3348  c2b5 ca                 	dex
  3349  c2b6 ca                 	dex
  3350  c2b7 10f8               	bpl -
  3351  c2b9 e220               	+A8
  3352  c2bb a902               	lda #2
  3353  c2bd 8d501c             	sta FI_PARM
  3354  c2c0 9c511c             	stz FI_PARM+1
  3355  c2c3 c220               	+A16
  3356  c2c5 a900a0             	lda #FI_IOBUF & $ffff
  3357  c2c8 8d521c             	sta FI_PARM+2
  3358  c2cb a91700             	lda #FI_IOBUF >> 16
  3359  c2ce 8d541c             	sta FI_PARM+4
  3360  c2d1 2200ab1dc5501c00   	+MLI $c5
  3361  c2d9 9003               	bcc +
  3362  c2db 4cdac3             	jmp fierror
  3363  c2de a20000             +	ldx #0
  3364  c2e1 a91000             	lda #16
  3365  c2e4 852a               	sta fit1
  3366  c2e6 bf00a017           .rec	lda FI_IOBUF,x
  3367  c2ea 29ff00             	and #$00ff
  3368  c2ed d00a               	bne +
  3369  c2ef bf01a017           	lda FI_IOBUF+1,x
  3370  c2f3 29ff00             	and #$00ff
  3371  c2f6 d001               	bne +
  3372  c2f8 60                 	rts
  3373  c2f9 8628               +	stx fit0
  3374  c2fb bf00a017           	lda FI_IOBUF,x
  3375  c2ff 4a                 	lsr
  3376  c300 4a                 	lsr
  3377  c301 4a                 	lsr
  3378  c302 4a                 	lsr
  3379  c303 2024d1             	jsr fihexdig
  3380  c306 a92000             	lda #' '
  3381  c309 20e0d0             	jsr fiputc
  3382  c30c 20e0d0             	jsr fiputc
  3383  c30f a628               	ldx fit0
  3384  c311 bf00a017           	lda FI_IOBUF,x
  3385  c315 290f00             	and #$000f
  3386  c318 f016               	beq .err
  3387  c31a 852c               	sta fit2
  3388  c31c a92f00             	lda #'/'
  3389  c31f 20e0d0             	jsr fiputc
  3390  c322 e8                 -	inx
  3391  c323 bf00a017           	lda FI_IOBUF,x
  3392  c327 20e0d0             	jsr fiputc
  3393  c32a c62c               	dec fit2
  3394  c32c d0f4               	bne -
  3395  c32e 8015               	bra .nl
  3396  c330 a922d52003d1       .err	+PUTS fierrpar
  3397  c336 a628               	ldx fit0
  3398  c338 bf01a017           	lda FI_IOBUF+1,x
  3399  c33c 201bd1             	jsr fihex8
  3400  c33f a92900             	lda #')'
  3401  c342 20e0d0             	jsr fiputc
  3402  c345 20edd0             .nl	jsr ficr
  3403  c348 a528               	lda fit0
  3404  c34a 18                 	clc
  3405  c34b 691000             	adc #16
  3406  c34e aa                 	tax
  3407  c34f c62a               	dec fit1
  3408  c351 d093               	bne .rec
  3409  c353 60                 	rts
  3410                          
  3411                          	!zone fiprefix
  3412                          fiprefix			; P [path]: set the prefix, or show it
  3413  c354 ad001d             	lda FI_ARG
  3414  c357 29ff00             	and #$00ff
  3415  c35a d028               	bne .set
  3416  c35c a9b41c             	lda #FI_FULL
  3417  c35f 2090c3             	jsr figetpfx
  3418  c362 adb41c             	lda FI_FULL
  3419  c365 29ff00             	and #$00ff
  3420  c368 d007               	bne +
  3421  c36a a917d52003d1       	+PUTS finopfx
  3422  c370 60                 	rts
  3423  c371 8528               +	sta fit0
  3424  c373 a20000             	ldx #0
  3425  c376 bdb51c             -	lda FI_FULL+1,x
  3426  c379 20e0d0             	jsr fiputc
  3427  c37c e8                 	inx
  3428  c37d e428               	cpx fit0
  3429  c37f d0f5               	bne -
  3430  c381 4cedd0             	jmp ficr
  3431  c384 a9001d             .set	lda #FI_ARG
  3432  c387 20a8c3             	jsr fisetpfx
  3433  c38a 9003               	bcc +
  3434  c38c 4cdac3             	jmp fierror
  3435  c38f 60                 +	rts
  3436                          
  3437                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
  3438  c390 8d511c             	sta FI_PARM+1
  3439  c393 9c531c             	stz FI_PARM+3
  3440  c396 e220               	+A8
  3441  c398 a901               	lda #1
  3442  c39a 8d501c             	sta FI_PARM
  3443  c39d c220               	+A16
  3444  c39f 2200ab1dc7501c00   	+MLI $c7
  3445  c3a7 60                 	rts
  3446                          
  3447                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
  3448  c3a8 8d511c             	sta FI_PARM+1
  3449  c3ab 9c531c             	stz FI_PARM+3
  3450  c3ae e220               	+A8
  3451  c3b0 a901               	lda #1
  3452  c3b2 8d501c             	sta FI_PARM
  3453  c3b5 c220               	+A16
  3454  c3b7 2200ab1dc6501c00   	+MLI $c6
  3455  c3bf 60                 	rts
  3456                          
  3457                          	!zone ficcmd
  3458                          ficcmd				; C [path]: catalog
  3459  c3c0 6416               	stz ficpath
  3460  c3c2 6418               	stz ficpath+2
  3461  c3c4 ad001d             	lda FI_ARG
  3462  c3c7 29ff00             	and #$00ff
  3463  c3ca f005               	beq +
  3464  c3cc a9001d             	lda #FI_ARG
  3465  c3cf 8516               	sta ficpath
  3466  c3d1 203dcd             +	jsr fidocat
  3467  c3d4 f003               	beq +
  3468  c3d6 4cdac3             	jmp fierror
  3469  c3d9 60                 +	rts
  3470                          
  3471                          	!zone fierror
  3472                          fierror				; "Error $xx: the message"
  3473  c3da 29ff00             	and #$00ff
  3474  c3dd 8528               	sta fit0
  3475  c3df a92bd52003d1       	+PUTS fierrtxt
  3476  c3e5 a528               	lda fit0
  3477  c3e7 201bd1             	jsr fihex8
  3478  c3ea a93a00             	lda #':'
  3479  c3ed 20e0d0             	jsr fiputc
  3480  c3f0 a92000             	lda #' '
  3481  c3f3 20e0d0             	jsr fiputc
  3482  c3f6 a20000             	ldx #0
  3483  c3f9 bf64d61d           .l	lda+3 CBL+fierrtab,x	; (code, message, 0) ..., 0
  3484  c3fd 29ff00             	and #$00ff
  3485  c400 f011               	beq .found			; (the end: "error")
  3486  c402 c528               	cmp fit0
  3487  c404 f00d               	beq .found
  3488  c406 e8                 -	inx
  3489  c407 bf64d61d           	lda+3 CBL+fierrtab,x
  3490  c40b 29ff00             	and #$00ff
  3491  c40e d0f6               	bne -
  3492  c410 e8                 	inx
  3493  c411 80e6               	bra .l
  3494  c413 8a                 .found	txa
  3495  c414 18                 	clc
  3496  c415 6965d6             	adc #fierrtab+1
  3497  c418 2003d1             	jsr fiputs
  3498  c41b 4cedd0             	jmp ficr
  3499                          
  3500                          ; ---------------------------------------------------------------- D, R, CO, S, L, T
  3501                          
  3502                          fimkdir				; M path: make a directory
  3503  c41e ad001d             	lda FI_ARG
  3504  c421 29ff00             	and #$00ff
  3505  c424 f076               	beq fibad
  3506  c426 a90700             	lda #7				; CREATE
  3507  c429 8d501c             	sta FI_PARM
  3508  c42c a9001d             	lda #FI_ARG
  3509  c42f 8d511c             	sta FI_PARM+1
  3510  c432 9c531c             	stz FI_PARM+3			; (the path's bank: 0)
  3511  c435 a9c30f             	lda #$0fc3			; access $C3, file type $0F (DIR)
  3512  c438 8d541c             	sta FI_PARM+4
  3513  c43b 9c561c             	stz FI_PARM+6			; aux type
  3514  c43e a90d00             	lda #$000d			; storage type $0D, then the date and time: now
  3515  c441 8d581c             	sta FI_PARM+8
  3516  c444 9c5a1c             	stz FI_PARM+10
  3517  c447 9c5b1c             	stz FI_PARM+11
  3518  c44a 2200ab1dc0501c00   	+MLI $c0
  3519  c452 8042               	bra fidone
  3520                          
  3521                          firename			; R old new: rename (in the same directory)
  3522  c454 2055c5             	jsr fisplit
  3523  c457 b043               	bcs fibad
  3524  c459 a90200             	lda #2
  3525  c45c 8d501c             	sta FI_PARM
  3526  c45f a9001d             	lda #FI_ARG
  3527  c462 8d511c             	sta FI_PARM+1
  3528  c465 9c531c             	stz FI_PARM+3
  3529  c468 a9601d             	lda #FI_ARG2
  3530  c46b 8d541c             	sta FI_PARM+4
  3531  c46e 9c561c             	stz FI_PARM+6
  3532  c471 2200ab1dc2501c00   	+MLI $c2
  3533  c479 801b               	bra fidone
  3534                          
  3535                          ficopycmd			; CO from to: copy a file
  3536  c47b 2055c5             	jsr fisplit
  3537  c47e b01c               	bcs fibad
  3538  c480 20e8c8             	jsr ficopy
  3539  c483 8011               	bra fidone
  3540                          
  3541                          fisavecmd			; S path addr len [TYPE=xx]: save memory as a file (BIN)
  3542  c485 2029c6             	jsr fipathnums
  3543  c488 b012               	bcs fibad
  3544  c48a a536               	lda finct
  3545  c48c c90200             	cmp #2
  3546  c48f d00b               	bne fibad
  3547  c491 2093c7             	jsr fibsave
  3548  c494 8000               	bra fidone
  3549                          
  3550  c496 9003               fidone	bcc +			; carry set: print the error in A
  3551  c498 4cdac3             	jmp fierror
  3552  c49b 60                 +	rts
  3553                          
  3554  c49c a9aad42003d1       fibad	+PUTS fiq		; the wrong arguments
  3555  c4a2 60                 	rts
  3556                          
  3557                          fitypecmd			; T path type: set a file's type (type: xx or TYPE=xx)
  3558  c4a3 2029c6             	jsr fipathnums
  3559  c4a6 b0f4               	bcs fibad
  3560  c4a8 a542               	lda fihastype
  3561  c4aa f006               	beq +
  3562  c4ac a536               	lda finct		; TYPE=xx, and no number
  3563  c4ae d0ec               	bne fibad
  3564  c4b0 8014               	bra ++
  3565  c4b2 a536               +	lda finct		; one number, $00-$FF
  3566  c4b4 c90100             	cmp #1
  3567  c4b7 d0e3               	bne fibad
  3568  c4b9 a53a               	lda fiaddr+2
  3569  c4bb d0df               	bne fibad
  3570  c4bd a538               	lda fiaddr
  3571  c4bf c90001             	cmp #$0100
  3572  c4c2 b0d8               	bcs fibad
  3573  c4c4 8540               	sta fitype
  3574  c4c6 20cbc9             ++	jsr fisettype
  3575  c4c9 80cb               	bra fidone
  3576                          
  3577                          filoadcmd			; L path addr: load a file into memory
  3578  c4cb 2029c6             	jsr fipathnums
  3579  c4ce b0cc               	bcs fibad
  3580  c4d0 a536               	lda finct
  3581  c4d2 c90100             	cmp #1
  3582  c4d5 d0c5               	bne fibad
  3583  c4d7 203ac8             	jsr fibload
  3584  c4da b0ba               	bcs fidone
  3585  c4dc a9bed42003d1       	+PUTS filoaded		; "Loaded $LLLLLL bytes at $AAAAAA"
  3586  c4e2 a23c00             	ldx #filen
  3587  c4e5 2084c7             	jsr fihex24
  3588  c4e8 a9c7d42003d1       	+PUTS fibytesat
  3589  c4ee a23800             	ldx #fiaddr
  3590  c4f1 2084c7             	jsr fihex24
  3591  c4f4 4cedd0             	jmp ficr
  3592                          
  3593                          	!zone fidelete
  3594                          fidelete			; D path: delete a file or an empty directory, after asking
  3595  c4f7 ad001d             	lda FI_ARG
  3596  c4fa 29ff00             	and #$00ff
  3597  c4fd d003               	bne +
  3598  c4ff 4c9cc4             	jmp fibad
  3599  c502 852c               +	sta fit2
  3600  c504 a9add42003d1       	+PUTS fidelq
  3601  c50a a20000             	ldx #0
  3602  c50d bd011d             -	lda FI_ARG+1,x
  3603  c510 20e0d0             	jsr fiputc
  3604  c513 e8                 	inx
  3605  c514 e42c               	cpx fit2
  3606  c516 d0f5               	bne -
  3607  c518 a9b5d42003d1       	+PUTS fiynq
  3608  c51e 209ed1             	jsr figetline
  3609  c521 a20000             	ldx #0
  3610  c524 bd001c             -	lda FI_LINE,x
  3611  c527 29ff00             	and #$00ff
  3612  c52a c92000             	cmp #' '
  3613  c52d d003               	bne +
  3614  c52f e8                 	inx
  3615  c530 80f2               	bra -
  3616  c532 092000             +	ora #$20		; (Y and y, and nothing else, OR $20 to y)
  3617  c535 c97900             	cmp #'y'
  3618  c538 d01a               	bne +
  3619  c53a a90100             	lda #1			; DESTROY
  3620  c53d 8d501c             	sta FI_PARM
  3621  c540 a9001d             	lda #FI_ARG
  3622  c543 8d511c             	sta FI_PARM+1
  3623  c546 9c531c             	stz FI_PARM+3
  3624  c549 2200ab1dc1501c00   	+MLI $c1
  3625  c551 4c96c4             	jmp fidone
  3626  c554 60                 +	rts
  3627                          
  3628                          	!zone fisplit
  3629                          fisplit				; split FI_ARG at its first space(s): FI_ARG = what's before,
  3630  c555 ad001d             	lda FI_ARG		; FI_ARG2 = what's after. Carry set if there aren't two parts
  3631  c558 29ff00             	and #$00ff
  3632  c55b 8528               	sta fit0		; the length
  3633  c55d a20000             	ldx #0
  3634  c560 e428               .s	cpx fit0
  3635  c562 b03c               	bcs .no			; no space: there's no second part
  3636  c564 bd011d             	lda FI_ARG+1,x
  3637  c567 29ff00             	and #$00ff
  3638  c56a c92000             	cmp #' '
  3639  c56d f003               	beq +
  3640  c56f e8                 	inx
  3641  c570 80ee               	bra .s
  3642  c572 8a                 +	txa			; (the argument has no leading spaces: X isn't 0)
  3643  c573 e220               	+A8
  3644  c575 8d001d             	sta FI_ARG
  3645  c578 c220               	+A16
  3646  c57a e8                 -	inx			; (trailing spaces are gone: something follows)
  3647  c57b bd011d             	lda FI_ARG+1,x
  3648  c57e 29ff00             	and #$00ff
  3649  c581 c92000             	cmp #' '
  3650  c584 f0f4               	beq -
  3651  c586 a00100             	ldy #1
  3652  c589 e220               	+A8
  3653  c58b bd011d             -	lda FI_ARG+1,x
  3654  c58e 99601d             	sta FI_ARG2,y
  3655  c591 c8                 	iny
  3656  c592 e8                 	inx
  3657  c593 e428               	cpx fit0
  3658  c595 90f4               	bcc -
  3659  c597 88                 	dey
  3660  c598 98                 	tya
  3661  c599 8d601d             	sta FI_ARG2
  3662  c59c c220               	+A16
  3663  c59e 18                 	clc
  3664  c59f 60                 	rts
  3665  c5a0 38                 .no	sec
  3666  c5a1 60                 	rts
  3667                          
  3668                          	!zone finametype
  3669                          finametype			; a file type's name at FI_ARG+1,X: TXT, BIN, BAS, SYS ... (the
  3670  c5a2 9b                 	txy			; catalog's names, any case), a whole word -> A = the type, X
  3671  c5a3 98                 	tya			; past it, carry clear. Carry set (X kept) if it isn't one
  3672  c5a4 18                 	clc
  3673  c5a5 690300             	adc #3
  3674  c5a8 c528               	cmp fit0
  3675  c5aa f00d               	beq .w			; three characters left
  3676  c5ac b065               	bcs .no
  3677  c5ae b9041d             	lda FI_ARG+4,y		; a longer word?
  3678  c5b1 29ff00             	and #$00ff
  3679  c5b4 c92000             	cmp #' '
  3680  c5b7 d05a               	bne .no
  3681  c5b9 a20000             .w	ldx #0
  3682  c5bc e03800             .e	cpx #fitypesend - fitypes
  3683  c5bf f052               	beq .no
  3684  c5c1 bf2dd61d           	lda+3 CBL+fitypes+1,x
  3685  c5c5 29ff00             	and #$00ff
  3686  c5c8 8544               	sta fiv
  3687  c5ca b9011d             	lda FI_ARG+1,y
  3688  c5cd 2018c6             	jsr .up
  3689  c5d0 c544               	cmp fiv
  3690  c5d2 d039               	bne .nx
  3691  c5d4 bf2ed61d           	lda+3 CBL+fitypes+2,x
  3692  c5d8 29ff00             	and #$00ff
  3693  c5db 8544               	sta fiv
  3694  c5dd b9021d             	lda FI_ARG+2,y
  3695  c5e0 2018c6             	jsr .up
  3696  c5e3 c544               	cmp fiv
  3697  c5e5 d026               	bne .nx
  3698  c5e7 bf2fd61d           	lda+3 CBL+fitypes+3,x
  3699  c5eb 29ff00             	and #$00ff
  3700  c5ee 8544               	sta fiv
  3701  c5f0 b9031d             	lda FI_ARG+3,y
  3702  c5f3 2018c6             	jsr .up
  3703  c5f6 c544               	cmp fiv
  3704  c5f8 d013               	bne .nx
  3705  c5fa 6444               	stz fiv			; found
  3706  c5fc bf2cd61d           	lda+3 CBL+fitypes,x
  3707  c600 29ff00             	and #$00ff
  3708  c603 48                 	pha
  3709  c604 98                 	tya
  3710  c605 18                 	clc
  3711  c606 690300             	adc #3
  3712  c609 aa                 	tax
  3713  c60a 68                 	pla
  3714  c60b 18                 	clc
  3715  c60c 60                 	rts
  3716  c60d e8                 .nx	inx
  3717  c60e e8                 	inx
  3718  c60f e8                 	inx
  3719  c610 e8                 	inx
  3720  c611 80a9               	bra .e
  3721  c613 6444               .no	stz fiv
  3722  c615 bb                 	tyx
  3723  c616 38                 	sec
  3724  c617 60                 	rts
  3725  c618 29ff00             .up	and #$00ff		; A upper case
  3726  c61b c96100             	cmp #'a'
  3727  c61e 9008               	bcc +
  3728  c620 c97b00             	cmp #'z'+1
  3729  c623 b003               	bcs +
  3730  c625 e91f00             	sbc #$1f		; (carry clear: - $20)
  3731  c628 60                 +	rts
  3732                          
  3733                          	!zone fipathnums
  3734                          fipathnums			; FI_ARG as a path, then up to 2 hex numbers ($1234, 1234 or 1234h,
  3735  c629 ad001d             	lda FI_ARG		; up to $FFFFFF) and a TYPE=xx (00-FF, the same forms), separated
  3736  c62c 29ff00             	and #$00ff		; by spaces: the path -> FI_ARG2, the numbers -> fiaddr, filen,
  3737  c62f 8528               	sta fit0		; finct = how many; the type -> fitype ($06 if none: fihastype
  3738  c631 a90600             	lda #$06		; 0). Carry set if there's no path, a number isn't one, there
  3739  c634 8540               	sta fitype		; are more than 2, or more than one TYPE=
  3740  c636 6442               	stz fihastype
  3741  c638 a20000             	ldx #0
  3742  c63b e220               	+A8
  3743  c63d e428               -	cpx fit0
  3744  c63f b00d               	bcs +
  3745  c641 bd011d             	lda FI_ARG+1,x
  3746  c644 c920               	cmp #' '
  3747  c646 f006               	beq +
  3748  c648 9d611d             	sta FI_ARG2+1,x
  3749  c64b e8                 	inx
  3750  c64c 80ef               	bra -
  3751  c64e 8a                 +	txa
  3752  c64f 8d601d             	sta FI_ARG2
  3753  c652 c220               	+A16
  3754  c654 e00000             	cpx #0
  3755  c657 d002               	bne +
  3756  c659 38                 	sec			; no path
  3757  c65a 60                 	rts
  3758  c65b 6436               +	stz finct
  3759  c65d 8002               	bra .n
  3760  c65f 18                 .ok	clc
  3761  c660 60                 	rts
  3762  c661 e428               .n	cpx fit0		; spaces
  3763  c663 b0fa               	bcs .ok
  3764  c665 bd011d             	lda FI_ARG+1,x
  3765  c668 29ff00             	and #$00ff
  3766  c66b c92000             	cmp #' '
  3767  c66e d003               	bne .h
  3768  c670 e8                 	inx
  3769  c671 80ee               	bra .n
  3770  c673 20a2c5             .h	jsr finametype		; a type's name on its own: as TYPE=name
  3771  c676 b010               	bcs .h2
  3772  c678 a442               	ldy fihastype
  3773  c67a f002               	beq +
  3774  c67c 38                 	sec			; a second type
  3775  c67d 60                 	rts
  3776  c67e 8540               +	sta fitype
  3777  c680 a90100             	lda #1
  3778  c683 8542               	sta fihastype
  3779  c685 82d9ff             	brl .n
  3780  c688 642c               .h2	stz fit2		; fit2: 0 a number, 1 the type
  3781  c68a 6444               	stz fiv
  3782  c68c 6446               	stz fiv+2
  3783  c68e 642a               	stz fit1		; its digits
  3784  c690 8a                 	txa			; TYPE= (any case)?
  3785  c691 18                 	clc
  3786  c692 690500             	adc #5
  3787  c695 c528               	cmp fit0
  3788  c697 f002               	beq +
  3789  c699 b048               	bcs .num
  3790  c69b 862a               +	stx fit1		; (where the token starts)
  3791  c69d a9d3d4             	lda #fitypeeq
  3792  c6a0 8500               	sta fisp
  3793  c6a2 a91d00             	lda #CBL >> 16
  3794  c6a5 8502               	sta fisp+2
  3795  c6a7 a00000             	ldy #0
  3796  c6aa bd011d             -	lda FI_ARG+1,x
  3797  c6ad 29df00             	and #$00df
  3798  c6b0 8544               	sta fiv
  3799  c6b2 b700               	lda [fisp],y
  3800  c6b4 29df00             	and #$00df
  3801  c6b7 c544               	cmp fiv
  3802  c6b9 d022               	bne .notype
  3803  c6bb e8                 	inx
  3804  c6bc c8                 	iny
  3805  c6bd c00500             	cpy #5
  3806  c6c0 d0e8               	bne -
  3807  c6c2 6444               	stz fiv
  3808  c6c4 642a               	stz fit1
  3809  c6c6 a542               	lda fihastype
  3810  c6c8 d058               	bne .no			; a second TYPE=
  3811  c6ca e62c               	inc fit2
  3812  c6cc 20a2c5             	jsr finametype		; TYPE=name
  3813  c6cf b019               	bcs .dol
  3814  c6d1 8540               	sta fitype
  3815  c6d3 a90100             	lda #1
  3816  c6d6 8542               	sta fihastype
  3817  c6d8 642c               	stz fit2
  3818  c6da 8284ff             	brl .n
  3819  c6dd 6444               .notype	stz fiv			; (a number: back to the token's start)
  3820  c6df a62a               	ldx fit1
  3821  c6e1 642a               	stz fit1
  3822  c6e3 a536               .num	lda finct
  3823  c6e5 c90200             	cmp #2
  3824  c6e8 f038               	beq .no			; a third number
  3825  c6ea bd011d             .dol	lda FI_ARG+1,x
  3826  c6ed 29ff00             	and #$00ff
  3827  c6f0 c92400             	cmp #'$'
  3828  c6f3 d001               	bne .d
  3829  c6f5 e8                 	inx
  3830  c6f6 e428               .d	cpx fit0
  3831  c6f8 b05c               	bcs .de
  3832  c6fa bd011d             	lda FI_ARG+1,x
  3833  c6fd 29ff00             	and #$00ff
  3834  c700 c92000             	cmp #' '
  3835  c703 f051               	beq .de
  3836  c705 c96100             	cmp #'a'
  3837  c708 9003               	bcc +
  3838  c70a e92000             	sbc #$20
  3839  c70d c94800             +	cmp #'H'		; a final h
  3840  c710 d012               	bne .dg
  3841  c712 e8                 	inx
  3842  c713 e428               	cpx fit0
  3843  c715 b03f               	bcs .de
  3844  c717 bd011d             	lda FI_ARG+1,x
  3845  c71a 29ff00             	and #$00ff
  3846  c71d c92000             	cmp #' '
  3847  c720 f034               	beq .de
  3848  c722 38                 .no	sec
  3849  c723 60                 	rts
  3850  c724 38                 .dg	sec
  3851  c725 e93000             	sbc #'0'
  3852  c728 90f8               	bcc .no
  3853  c72a c90a00             	cmp #10
  3854  c72d 900d               	bcc .dv
  3855  c72f e90700             	sbc #'A'-'0'-10
  3856  c732 c90a00             	cmp #10
  3857  c735 90eb               	bcc .no
  3858  c737 c91000             	cmp #16
  3859  c73a b0e6               	bcs .no
  3860  c73c a00400             .dv	ldy #4
  3861  c73f 0644               -	asl fiv
  3862  c741 2646               	rol fiv+2
  3863  c743 88                 	dey
  3864  c744 d0f9               	bne -
  3865  c746 0544               	ora fiv
  3866  c748 8544               	sta fiv
  3867  c74a a546               	lda fiv+2
  3868  c74c c90001             	cmp #$0100
  3869  c74f b0d1               	bcs .no			; past $FFFFFF
  3870  c751 e62a               	inc fit1
  3871  c753 e8                 	inx
  3872  c754 80a0               	bra .d
  3873  c756 a52a               .de	lda fit1
  3874  c758 f0c8               	beq .no			; no digits
  3875  c75a a52c               	lda fit2
  3876  c75c f012               	beq .nm
  3877  c75e a546               	lda fiv+2		; the type: $00-$FF
  3878  c760 d0c0               	bne .no
  3879  c762 a544               	lda fiv
  3880  c764 c90001             	cmp #$0100
  3881  c767 b0b9               	bcs .no
  3882  c769 8540               	sta fitype
  3883  c76b e642               	inc fihastype
  3884  c76d 4c61c6             	jmp .n
  3885  c770 a536               .nm	lda finct
  3886  c772 0a                 	asl
  3887  c773 0a                 	asl
  3888  c774 a8                 	tay
  3889  c775 a544               	lda fiv
  3890  c777 993812             	sta+2 FIDP+fiaddr,y
  3891  c77a a546               	lda fiv+2
  3892  c77c 993a12             	sta+2 FIDP+fiaddr+2,y
  3893  c77f e636               	inc finct
  3894  c781 4c61c6             	jmp .n
  3895                          
  3896                          fihex24				; the 24 bit number at the direct page address X, in hex
  3897  c784 b502               	lda 2,x
  3898  c786 201bd1             	jsr fihex8
  3899  c789 b501               	lda 1,x
  3900  c78b 201bd1             	jsr fihex8
  3901  c78e b500               	lda 0,x
  3902  c790 4c1bd1             	jmp fihex8
  3903                          
  3904                          	!zone fibsave
  3905                          fibsave				; S: save filen bytes at fiaddr as the file FI_ARG2, of type
  3906  c793 6448               	stz fikref1		; fitype (aux type: the address' low 16 bits). A file of that
  3907  c795 644a               	stz fikref2		; name and type is replaced; a directory or another type: $4A.
  3908  c797 209eca             	jsr fiendchk		; Past $200000: $56
  3909  c79a a95600             	lda #$56
  3910  c79d 9001               	bcc +
  3911  c79f 60                 	rts
  3912  c7a0 a2601d             +	ldx #FI_ARG2		; is it there?
  3913  c7a3 2035ca             	jsr figetinfo
  3914  c7a6 9006               	bcc .there
  3915  c7a8 c94600             	cmp #$46
  3916  c7ab f023               	beq .make
  3917  c7ad 60                 	rts
  3918  c7ae adb81d             .there	lda FI_INFO+8
  3919  c7b1 29ff00             	and #$00ff
  3920  c7b4 c90d00             	cmp #$0d
  3921  c7b7 b00a               	bcs .e4a		; a directory or a volume
  3922  c7b9 adb51d             	lda FI_INFO+5
  3923  c7bc 29ff00             	and #$00ff
  3924  c7bf c540               	cmp fitype
  3925  c7c1 f005               	beq +
  3926  c7c3 a94a00             .e4a	lda #$4a
  3927  c7c6 38                 	sec
  3928  c7c7 60                 	rts
  3929  c7c8 a2601d             +	ldx #FI_ARG2		; DESTROY the old one
  3930  c7cb 2026ca             	jsr fidestroy
  3931  c7ce b05c               	bcs .x
  3932  c7d0 a90700             .make	lda #7			; CREATE it: aux type = the address, dated now
  3933  c7d3 a2601d             	ldx #FI_ARG2
  3934  c7d6 201cca             	jsr fiparm
  3935  c7d9 a540               	lda fitype
  3936  c7db eb                 	xba
  3937  c7dc 09c300             	ora #$00c3
  3938  c7df 8d541c             	sta FI_PARM+4
  3939  c7e2 a538               	lda fiaddr
  3940  c7e4 8d561c             	sta FI_PARM+6
  3941  c7e7 a90100             	lda #$0001
  3942  c7ea 8d581c             	sta FI_PARM+8
  3943  c7ed 9c591c             	stz FI_PARM+9
  3944  c7f0 9c5b1c             	stz FI_PARM+11
  3945  c7f3 2200ab1dc0501c00   	+MLI $c0
  3946  c7fb b02f               	bcs .x
  3947  c7fd a2601d             	ldx #FI_ARG2
  3948  c800 a900a0             	lda #FI_IOBUF & $ffff
  3949  c803 204aca             	jsr fiopen
  3950  c806 b025               	bcs fiundo
  3951  c808 854a               	sta fikref2
  3952  c80a 20b6ca             	jsr fistart		; WRITE it, 32K at a time
  3953  c80d a554               -	lda firest
  3954  c80f 0556               	ora firest+2
  3955  c811 f014               	beq +
  3956  c813 a64a               	ldx fikref2
  3957  c815 20c7ca             	jsr fipiece
  3958  c818 2200ab1dcb501c00   	+MLI $cb
  3959  c820 b00b               	bcs fiundo
  3960  c822 20ecca             	jsr fiadvance
  3961  c825 80e6               	bra -
  3962  c827 206cca             +	jsr ficlose
  3963  c82a b001               	bcs fiundo
  3964  c82c 60                 .x	rts
  3965                          
  3966                          fiundo				; (S, CO) close what's open and delete the file FI_ARG2
  3967  c82d 48                 	pha			; with carry set and A = the error (in A)
  3968  c82e 206cca             	jsr ficlose
  3969  c831 a2601d             	ldx #FI_ARG2
  3970  c834 2026ca             	jsr fidestroy
  3971  c837 68                 	pla
  3972  c838 38                 	sec
  3973  c839 60                 	rts
  3974                          
  3975                          	!zone fibload
  3976                          fibload				; L: load the file FI_ARG2 at fiaddr (all of it): filen = its
  3977  c83a 6448               	stz fikref1		; length. Past $200000, or (some of it) into the MLI's and
  3978  c83c 644a               	stz fikref2		; the filer's memory ($1000-$1FFF) or the I/O buffer: $56
  3979  c83e a2601d             	ldx #FI_ARG2
  3980  c841 2035ca             	jsr figetinfo
  3981  c844 9001               	bcc +
  3982  c846 60                 	rts
  3983  c847 adb81d             +	lda FI_INFO+8
  3984  c84a 29ff00             	and #$00ff
  3985  c84d c90d00             	cmp #$0d
  3986  c850 9004               	bcc +
  3987  c852 a94b00             	lda #$4b		; a directory or a volume
  3988  c855 60                 	rts
  3989  c856 a2601d             +	ldx #FI_ARG2
  3990  c859 a900a0             	lda #FI_IOBUF & $ffff
  3991  c85c 204aca             	jsr fiopen
  3992  c85f 9001               	bcc +
  3993  c861 60                 	rts
  3994  c862 8548               +	sta fikref1
  3995  c864 a90200             	lda #2			; GET_EOF -> filen
  3996  c867 8d501c             	sta FI_PARM
  3997  c86a a548               	lda fikref1
  3998  c86c 8d511c             	sta FI_PARM+1
  3999  c86f 2200ab1dd1501c00   	+MLI $d1
  4000  c877 b064               	bcs .c
  4001  c879 ad521c             	lda FI_PARM+2
  4002  c87c 853c               	sta filen
  4003  c87e ad541c             	lda FI_PARM+4
  4004  c881 29ff00             	and #$00ff
  4005  c884 853e               	sta filen+2
  4006  c886 209eca             	jsr fiendchk		; where it goes: in memory,
  4007  c889 a95600             	lda #$56
  4008  c88c b04f               	bcs .c
  4009  c88e a53c               	lda filen
  4010  c890 053e               	ora filen+2
  4011  c892 f029               	beq .rd
  4012  c894 a54c               	lda fitop		; and clear of what's in use: fitop = the last byte. As
  4013  c896 d002               	bne +			; all the limits are on $100 boundaries, the page numbers
  4014  c898 c64e               	dec fitop+2		; (fiaddr+1, fitop+1) are compared
  4015  c89a c64c               +	dec fitop
  4016  c89c a539               	lda fiaddr+1		; [$1000, $2000)
  4017  c89e c92000             	cmp #$0020
  4018  c8a1 b007               	bcs +
  4019  c8a3 a54d               	lda fitop+1
  4020  c8a5 c91000             	cmp #$0010
  4021  c8a8 b00e               	bcs .bad
  4022  c8aa a539               +	lda fiaddr+1		; [$17A000, $17A400)
  4023  c8ac c9a417             	cmp #(FI_IOBUF + 1024) >> 8
  4024  c8af b00c               	bcs .rd
  4025  c8b1 a54d               	lda fitop+1
  4026  c8b3 c9a017             	cmp #FI_IOBUF >> 8
  4027  c8b6 9005               	bcc .rd
  4028  c8b8 a95600             .bad	lda #$56
  4029  c8bb 8020               	bra .c
  4030  c8bd 20b6ca             .rd	jsr fistart		; READ it, 32K at a time
  4031  c8c0 a554               -	lda firest
  4032  c8c2 0556               	ora firest+2
  4033  c8c4 f01e               	beq .done
  4034  c8c6 a648               	ldx fikref1
  4035  c8c8 20c7ca             	jsr fipiece
  4036  c8cb 2200ab1dca501c00   	+MLI $ca
  4037  c8d3 b008               	bcs .c
  4038  c8d5 20ecca             	jsr fiadvance
  4039  c8d8 d0e6               	bne -
  4040  c8da a94c00             	lda #$4c		; (nothing came: it's shorter than it was)
  4041  c8dd 48                 .c	pha			; close it, keep the error
  4042  c8de 206cca             	jsr ficlose
  4043  c8e1 68                 	pla
  4044  c8e2 38                 	sec
  4045  c8e3 60                 .x	rts
  4046  c8e4 206cca             .done	jsr ficlose
  4047  c8e7 60                 	rts
  4048                          
  4049                          	!zone ficopy
  4050                          ficopy				; CO: copy the file FI_ARG to FI_ARG2 (which mustn't be there:
  4051  c8e8 6448               	stz fikref1		; $47) with the same contents, types, access and dates. A
  4052  c8ea 644a               	stz fikref2		; directory can't be copied ($4B). If anything goes wrong once
  4053  c8ec a2001d             	ldx #FI_ARG		; the copy exists, it's closed and deleted again
  4054  c8ef 2035ca             	jsr figetinfo
  4055  c8f2 9001               	bcc +
  4056  c8f4 60                 	rts
  4057  c8f5 adb81d             +	lda FI_INFO+8
  4058  c8f8 29ff00             	and #$00ff
  4059  c8fb c90d00             	cmp #$0d
  4060  c8fe 9004               	bcc +
  4061  c900 a94b00             	lda #$4b		; a directory or a volume
  4062  c903 60                 	rts
  4063  c904 a90700             +	lda #7			; CREATE the copy: unlocked, the source's types and
  4064  c907 a2601d             	ldx #FI_ARG2		; creation date
  4065  c90a 201cca             	jsr fiparm
  4066  c90d adb41d             	lda FI_INFO+4
  4067  c910 2900ff             	and #$ff00
  4068  c913 09c300             	ora #$00c3
  4069  c916 8d541c             	sta FI_PARM+4
  4070  c919 adb61d             	lda FI_INFO+6
  4071  c91c 8d561c             	sta FI_PARM+6
  4072  c91f a90100             	lda #$0001
  4073  c922 8d581c             	sta FI_PARM+8
  4074  c925 adbf1d             	lda FI_INFO+15
  4075  c928 8d591c             	sta FI_PARM+9
  4076  c92b adc11d             	lda FI_INFO+17
  4077  c92e 8d5b1c             	sta FI_PARM+11
  4078  c931 2200ab1dc0501c00   	+MLI $c0
  4079  c939 9001               	bcc +			; (nothing made yet: there's nothing to undo)
  4080  c93b 60                 	rts
  4081  c93c a2001d             +	ldx #FI_ARG		; OPEN both
  4082  c93f a900a0             	lda #FI_IOBUF & $ffff
  4083  c942 204aca             	jsr fiopen
  4084  c945 b04a               	bcs .undo
  4085  c947 8548               	sta fikref1
  4086  c949 a2601d             	ldx #FI_ARG2
  4087  c94c a900a4             	lda #FI_IOBUF2 & $ffff
  4088  c94f 204aca             	jsr fiopen
  4089  c952 b03d               	bcs .undo
  4090  c954 854a               	sta fikref2
  4091  c956 a900a8             	lda #FI_KBUF & $ffff
  4092  c959 8550               	sta fiptr
  4093  c95b a91700             	lda #FI_KBUF >> 16
  4094  c95e 8552               	sta fiptr+2
  4095  c960 6456               	stz firest+2
  4096  c962 a90010             .rd	lda #FIBUFSZ		; READ a piece of the source,
  4097  c965 8554               	sta firest
  4098  c967 a648               	ldx fikref1
  4099  c969 20c7ca             	jsr fipiece
  4100  c96c 2200ab1dca501c00   	+MLI $ca
  4101  c974 9007               	bcc +
  4102  c976 c94c00             	cmp #$4c
  4103  c979 f019               	beq .done
  4104  c97b 8014               	bra .undo
  4105  c97d ad571c             +	lda FI_PARM+7		; and WRITE what came
  4106  c980 8554               	sta firest
  4107  c982 a64a               	ldx fikref2
  4108  c984 20c7ca             	jsr fipiece
  4109  c987 2200ab1dcb501c00   	+MLI $cb
  4110  c98f 90d1               	bcc .rd
  4111  c991 4c2dc8             .undo	jmp fiundo
  4112  c994 206cca             .done	jsr ficlose
  4113  c997 b0f8               	bcs .undo
  4114  c999 a90700             	lda #7			; the source's access, types and modification date
  4115  c99c a2601d             	ldx #FI_ARG2
  4116  c99f 201cca             	jsr fiparm
  4117  c9a2 adb41d             	lda FI_INFO+4
  4118  c9a5 8d541c             	sta FI_PARM+4
  4119  c9a8 adb61d             	lda FI_INFO+6
  4120  c9ab 8d561c             	sta FI_PARM+6
  4121  c9ae 9c581c             	stz FI_PARM+8
  4122  c9b1 9c591c             	stz FI_PARM+9
  4123  c9b4 adbb1d             	lda FI_INFO+11
  4124  c9b7 8d5b1c             	sta FI_PARM+11
  4125  c9ba adbd1d             	lda FI_INFO+13
  4126  c9bd 8d5d1c             	sta FI_PARM+13
  4127  c9c0 2200ab1dc3501c00   	+MLI $c3
  4128  c9c8 b0c7               	bcs .undo
  4129  c9ca 60                 .x	rts
  4130                          
  4131                          	!zone fisettype
  4132                          fisettype			; T: the file FI_ARG2's type becomes fitype (its access, aux
  4133  c9cb a2601d             	ldx #FI_ARG2		; type and modification date kept). A directory or a volume:
  4134  c9ce 2035ca             	jsr figetinfo		; $4B
  4135  c9d1 b048               	bcs .x
  4136  c9d3 adb81d             	lda FI_INFO+8
  4137  c9d6 29ff00             	and #$00ff
  4138  c9d9 c90d00             	cmp #$0d
  4139  c9dc 9004               	bcc +
  4140  c9de a94b00             	lda #$4b
  4141  c9e1 60                 	rts
  4142  c9e2 a90700             +	lda #7
  4143  c9e5 a2601d             	ldx #FI_ARG2
  4144  c9e8 201cca             	jsr fiparm
  4145  c9eb adb41d             	lda FI_INFO+4		; the access, the new type
  4146  c9ee 29ff00             	and #$00ff
  4147  c9f1 8528               	sta fit0
  4148  c9f3 a540               	lda fitype
  4149  c9f5 eb                 	xba
  4150  c9f6 0528               	ora fit0
  4151  c9f8 8d541c             	sta FI_PARM+4
  4152  c9fb adb61d             	lda FI_INFO+6
  4153  c9fe 8d561c             	sta FI_PARM+6
  4154  ca01 9c581c             	stz FI_PARM+8
  4155  ca04 9c591c             	stz FI_PARM+9
  4156  ca07 adbb1d             	lda FI_INFO+11
  4157  ca0a 8d5b1c             	sta FI_PARM+11
  4158  ca0d adbd1d             	lda FI_INFO+13
  4159  ca10 8d5d1c             	sta FI_PARM+13
  4160  ca13 2200ab1dc3501c00   	+MLI $c3
  4161  ca1b 60                 .x	rts
  4162                          
  4163                          	!zone fihelpers
  4164                          fiparm				; FI_PARM: the parameter count A, the pathname X (bank 0)
  4165  ca1c 8d501c             	sta FI_PARM		; (+4 is cleared)
  4166  ca1f 8e511c             	stx FI_PARM+1
  4167  ca22 9c531c             	stz FI_PARM+3
  4168  ca25 60                 	rts
  4169                          
  4170                          fidestroy			; DESTROY the path X (bank 0): carry set, A = the error
  4171  ca26 a90100             	lda #1
  4172  ca29 201cca             	jsr fiparm
  4173  ca2c 2200ab1dc1501c00   	+MLI $c1
  4174  ca34 60                 	rts
  4175                          
  4176                          figetinfo			; GET_FILE_INFO of the path X (bank 0) into FI_INFO: carry set,
  4177  ca35 a90a00             	lda #$0a		; A = the error
  4178  ca38 8db01d             	sta FI_INFO
  4179  ca3b 8eb11d             	stx FI_INFO+1
  4180  ca3e 9cb31d             	stz FI_INFO+3
  4181  ca41 2200ab1d           	jsl CBL+core_mli
  4182  ca45 c4                 	!byte $c4
  4183  ca46 b01d00             	!24 FI_INFO
  4184  ca49 60                 	rts
  4185                          
  4186                          fiopen				; OPEN the path X (bank 0) with the I/O buffer $17:A -> A = the
  4187  ca4a 48                 	pha			; ref_num, or carry set and A = the error
  4188  ca4b a90300             	lda #3
  4189  ca4e 201cca             	jsr fiparm
  4190  ca51 68                 	pla
  4191  ca52 8d541c             	sta FI_PARM+4
  4192  ca55 a91700             	lda #FI_IOBUF >> 16
  4193  ca58 8d561c             	sta FI_PARM+6
  4194  ca5b 2200ab1dc8501c00   	+MLI $c8
  4195  ca63 b006               	bcs +
  4196  ca65 ad571c             	lda FI_PARM+7
  4197  ca68 29ff00             	and #$00ff
  4198  ca6b 60                 +	rts
  4199                          
  4200                          ficlose				; CLOSE the files fikref2 and fikref1 (those open): carry set and
  4201  ca6c 6458               	stz fikerr		; A = the first error
  4202  ca6e a64a               	ldx fikref2
  4203  ca70 644a               	stz fikref2
  4204  ca72 2082ca             	jsr .one
  4205  ca75 a648               	ldx fikref1
  4206  ca77 6448               	stz fikref1
  4207  ca79 2082ca             	jsr .one
  4208  ca7c a558               	lda fikerr
  4209  ca7e c90100             	cmp #1
  4210  ca81 60                 	rts
  4211  ca82 f019               .one	beq +			; (Z: X is 0)
  4212  ca84 a90100             	lda #1
  4213  ca87 8d501c             	sta FI_PARM
  4214  ca8a 8e511c             	stx FI_PARM+1
  4215  ca8d 2200ab1dcc501c00   	+MLI $cc
  4216  ca95 9006               	bcc +
  4217  ca97 a658               	ldx fikerr
  4218  ca99 d002               	bne +
  4219  ca9b 8558               	sta fikerr
  4220  ca9d 60                 +	rts
  4221                          
  4222                          fiendchk			; fitop = fiaddr + filen: carry set if it's past $200000
  4223  ca9e a538               	lda fiaddr
  4224  caa0 18                 	clc
  4225  caa1 653c               	adc filen
  4226  caa3 854c               	sta fitop
  4227  caa5 a53a               	lda fiaddr+2
  4228  caa7 653e               	adc filen+2
  4229  caa9 854e               	sta fitop+2
  4230  caab c92000             	cmp #$0020
  4231  caae d005               	bne +
  4232  cab0 a54c               	lda fitop
  4233  cab2 c90100             	cmp #1
  4234  cab5 60                 +	rts
  4235                          
  4236                          fistart				; fiptr = fiaddr, firest = filen
  4237  cab6 a538               	lda fiaddr
  4238  cab8 8550               	sta fiptr
  4239  caba a53a               	lda fiaddr+2
  4240  cabc 8552               	sta fiptr+2
  4241  cabe a53c               	lda filen
  4242  cac0 8554               	sta firest
  4243  cac2 a53e               	lda filen+2
  4244  cac4 8556               	sta firest+2
  4245  cac6 60                 	rts
  4246                          
  4247                          fipiece				; FI_PARM for a READ or WRITE of the ref_num X: the next piece
  4248  cac7 a90400             	lda #4			; (firest, up to 32K) at fiptr
  4249  caca 8d501c             	sta FI_PARM
  4250  cacd 8e511c             	stx FI_PARM+1
  4251  cad0 a550               	lda fiptr
  4252  cad2 8d521c             	sta FI_PARM+2
  4253  cad5 a552               	lda fiptr+2
  4254  cad7 8d541c             	sta FI_PARM+4
  4255  cada a556               	lda firest+2
  4256  cadc d007               	bne +
  4257  cade a554               	lda firest
  4258  cae0 c90180             	cmp #$8001
  4259  cae3 9003               	bcc ++
  4260  cae5 a90080             +	lda #$8000
  4261  cae8 8d551c             ++	sta FI_PARM+5
  4262  caeb 60                 	rts
  4263                          
  4264                          fiadvance			; past the piece moved: fiptr += the trans_count, firest -= it;
  4265  caec a550               	lda fiptr		; A = the trans_count (Z if it's 0)
  4266  caee 18                 	clc
  4267  caef 6d571c             	adc FI_PARM+7
  4268  caf2 8550               	sta fiptr
  4269  caf4 a552               	lda fiptr+2
  4270  caf6 690000             	adc #0
  4271  caf9 8552               	sta fiptr+2
  4272  cafb a554               	lda firest
  4273  cafd 38                 	sec
  4274  cafe ed571c             	sbc FI_PARM+7
  4275  cb01 8554               	sta firest
  4276  cb03 a556               	lda firest+2
  4277  cb05 e90000             	sbc #0
  4278  cb08 8556               	sta firest+2
  4279  cb0a ad571c             	lda FI_PARM+7
  4280  cb0d 60                 	rts
  4281                          
  4282                          ; ---------------------------------------------------------------- TYPE, HEXDUMP
  4283                          
  4284                          	!zone fishow
  4285                          fityshow			; TYPE path: show a file as text
  4286  cb0e a90000             	lda #0
  4287  cb11 8003               	bra +
  4288                          fihexcmd			; H path (HEXDUMP): show a file in hex
  4289  cb13 a90100             	lda #1
  4290  cb16 855a               +	sta fishex
  4291  cb18 ad001d             	lda FI_ARG
  4292  cb1b 29ff00             	and #$00ff
  4293  cb1e d003               	bne +
  4294  cb20 4c9cc4             	jmp fibad
  4295  cb23 2029cb             +	jsr fishowfile
  4296  cb26 4c96c4             	jmp fidone
  4297                          
  4298                          fishowfile			; TYPE (fishex 0) or HEXDUMP (fishex 1) the file FI_ARG, a screen
  4299  cb29 6448               	stz fikref1		; at a time ("-- press space to continue --": any other key
  4300  cb2b 644a               	stz fikref2		; stops). TYPE shows it as text (bit 7 ignored; a return or a
  4301  cb2d 645c               	stz firow		; line feed starts a new line, a return then a line feed is
  4302  cb2f 645e               	stz ficol		; one; other control characters are dots); HEXDUMP as an
  4303  cb31 6464               	stz filastcr		; offset, 16 bytes in hex and as text (8, no text, in 40
  4304  cb33 6466               	stz fihn		; columns). Carry set and A = the error
  4305  cb35 6468               	stz fioff
  4306  cb37 646a               	stz fioff+2
  4307  cb39 a95000             	lda #80
  4308  cb3c 8562               	sta fiscrw
  4309  cb3e a92100             	lda #33
  4310  cb41 8560               	sta firows
  4311  cb43 af20fc1b           	lda FI_VIDMODE
  4312  cb47 29ff00             	and #$00ff
  4313  cb4a c90800             	cmp #8
  4314  cb4d d00a               	bne +
  4315  cb4f a92800             	lda #40
  4316  cb52 8562               	sta fiscrw
  4317  cb54 a91000             	lda #16
  4318  cb57 8560               	sta firows
  4319  cb59 a2001d             +	ldx #FI_ARG
  4320  cb5c a900a0             	lda #FI_IOBUF & $ffff
  4321  cb5f 204aca             	jsr fiopen
  4322  cb62 9001               	bcc +
  4323  cb64 60                 	rts
  4324  cb65 8548               +	sta fikref1
  4325  cb67 a900a8             .rd	lda #FI_KBUF & $ffff	; READ 512 bytes
  4326  cb6a 8550               	sta fiptr
  4327  cb6c a91700             	lda #FI_KBUF >> 16
  4328  cb6f 8552               	sta fiptr+2
  4329  cb71 a90002             	lda #512
  4330  cb74 8554               	sta firest
  4331  cb76 6456               	stz firest+2
  4332  cb78 a648               	ldx fikref1
  4333  cb7a 20c7ca             	jsr fipiece
  4334  cb7d 2200ab1dca501c00   	+MLI $ca
  4335  cb85 901b               	bcc .got
  4336  cb87 c94c00             	cmp #$4c
  4337  cb8a d05c               	bne .c
  4338  cb8c a55a               	lda fishex		; the end: the last part line, or a new line
  4339  cb8e f009               	beq +
  4340  cb90 a566               	lda fihn
  4341  cb92 f051               	beq .ok
  4342  cb94 206ccc             	jsr fihexline
  4343  cb97 804c               	bra .ok
  4344  cb99 a55e               +	lda ficol
  4345  cb9b f048               	beq .ok
  4346  cb9d 2028cc             	jsr fipnl
  4347  cba0 8043               	bra .ok
  4348  cba2 ad571c             .got	lda FI_PARM+7
  4349  cba5 857c               	sta ficnt
  4350  cba7 647e               	stz fiidx
  4351  cba9 a57e               .b	lda fiidx
  4352  cbab c57c               	cmp ficnt
  4353  cbad f0b8               	beq .rd
  4354  cbaf aa                 	tax
  4355  cbb0 bf00a817           	lda+3 FI_KBUF,x
  4356  cbb4 29ff00             	and #$00ff
  4357  cbb7 e67e               	inc fiidx
  4358  cbb9 a65a               	ldx fishex
  4359  cbbb d007               	bne .hx
  4360  cbbd 20efcb             	jsr fitchar
  4361  cbc0 b023               	bcs .ok			; stopped
  4362  cbc2 80e5               	bra .b
  4363  cbc4 a666               .hx	ldx fihn
  4364  cbc6 e220               	+A8
  4365  cbc8 956c               	sta fihl,x
  4366  cbca c220               	+A16
  4367  cbcc e8                 	inx
  4368  cbcd 8666               	stx fihn
  4369  cbcf a91000             	lda #16
  4370  cbd2 a662               	ldx fiscrw
  4371  cbd4 e02800             	cpx #40
  4372  cbd7 d003               	bne +
  4373  cbd9 a90800             	lda #8
  4374  cbdc c566               +	cmp fihn
  4375  cbde d0c9               	bne .b
  4376  cbe0 206ccc             	jsr fihexline
  4377  cbe3 90c4               	bcc .b
  4378  cbe5 4c6cca             .ok	jmp ficlose		; (its error, if any)
  4379  cbe8 48                 .c	pha			; close it, keep the error
  4380  cbe9 206cca             	jsr ficlose
  4381  cbec 68                 	pla
  4382  cbed 38                 	sec
  4383  cbee 60                 	rts
  4384                          
  4385                          	!zone fitchar
  4386                          fitchar				; TYPE: show the byte A. Carry set if the reader stopped it
  4387  cbef 297f00             	and #$007f
  4388  cbf2 c90d00             	cmp #$0d
  4389  cbf5 d004               	bne +
  4390  cbf7 8564               	sta filastcr
  4391  cbf9 802d               	bra fipnl
  4392  cbfb c90a00             +	cmp #$0a
  4393  cbfe d008               	bne .c
  4394  cc00 a564               	lda filastcr
  4395  cc02 f024               	beq fipnl
  4396  cc04 6464               	stz filastcr		; (a return, then a line feed)
  4397  cc06 18                 	clc
  4398  cc07 60                 	rts
  4399  cc08 6464               .c	stz filastcr
  4400  cc0a c92000             	cmp #' '
  4401  cc0d 9005               	bcc .dot
  4402  cc0f c97f00             	cmp #$7f
  4403  cc12 d003               	bne +
  4404  cc14 a92e00             .dot	lda #'.'
  4405  cc17 20e0d0             +	jsr fiputc
  4406  cc1a e65e               	inc ficol
  4407  cc1c a55e               	lda ficol
  4408  cc1e c562               	cmp fiscrw
  4409  cc20 9004               	bcc .ok
  4410  cc22 645e               	stz ficol		; the screen wrapped the line
  4411  cc24 8007               	bra fiprow
  4412  cc26 18                 .ok	clc
  4413  cc27 60                 	rts
  4414                          
  4415                          	!zone fipnl
  4416                          fipnl				; a new line, counted (and a pause when the screen is full).
  4417  cc28 20edd0             	jsr ficr		; Carry set if the reader stops
  4418  cc2b 645e               	stz ficol
  4419                          fiprow				; one more row on the screen: at a full screen, "-- press space
  4420  cc2d e65c               	inc firow		; to continue --" and a key: space goes on (carry clear),
  4421  cc2f a55c               	lda firow		; anything else stops (carry set)
  4422  cc31 c560               	cmp firows
  4423  cc33 9035               	bcc .ok
  4424  cc35 645c               	stz firow
  4425  cc37 a9d8d42003d1       	+PUTS fimore
  4426  cc3d 20e6cc             	jsr figetkey
  4427  cc40 48                 	pha
  4428  cc41 a20000             	ldx #0			; rub the prompt out
  4429  cc44 bfd8d41d           -	lda+3 CBL+fimore,x
  4430  cc48 29ff00             	and #$00ff
  4431  cc4b f015               	beq +
  4432  cc4d a90800             	lda #$08
  4433  cc50 20e0d0             	jsr fiputc
  4434  cc53 a92000             	lda #' '
  4435  cc56 20e0d0             	jsr fiputc
  4436  cc59 a90800             	lda #$08
  4437  cc5c 20e0d0             	jsr fiputc
  4438  cc5f e8                 	inx
  4439  cc60 80e2               	bra -
  4440  cc62 68                 +	pla
  4441  cc63 c92000             	cmp #' '
  4442  cc66 f002               	beq .ok
  4443  cc68 38                 	sec
  4444  cc69 60                 	rts
  4445  cc6a 18                 .ok	clc
  4446  cc6b 60                 	rts
  4447                          
  4448                          	!zone fihexline
  4449                          fihexline			; HEXDUMP: the fihn bytes in fihl: "oooooo- hh hh ...  - text"
  4450  cc6c a26800             	ldx #fioff		; and a counted new line; the offset moves on. Carry set if
  4451  cc6f 2084c7             	jsr fihex24		; the reader stopped it
  4452  cc72 a9f7d42003d1       	+PUTS fidash+1
  4453  cc78 a91000             	lda #16			; the bytes on a line
  4454  cc7b a662               	ldx fiscrw
  4455  cc7d e02800             	cpx #40
  4456  cc80 d003               	bne +
  4457  cc82 a90800             	lda #8
  4458  cc85 852a               +	sta fit1
  4459  cc87 a20000             	ldx #0
  4460  cc8a e466               .l	cpx fihn
  4461  cc8c b007               	bcs .pad
  4462  cc8e b56c               	lda fihl,x
  4463  cc90 201bd1             	jsr fihex8
  4464  cc93 8009               	bra .sp
  4465  cc95 a92000             .pad	lda #' '		; (past the end of the file)
  4466  cc98 20e0d0             	jsr fiputc
  4467  cc9b 20e0d0             	jsr fiputc
  4468  cc9e a92000             .sp	lda #' '
  4469  cca1 20e0d0             	jsr fiputc
  4470  cca4 e8                 	inx
  4471  cca5 e42a               	cpx fit1
  4472  cca7 d0e1               	bne .l
  4473  cca9 e00800             	cpx #8			; 40 columns: no text
  4474  ccac f025               	beq .e
  4475  ccae a9f6d42003d1       	+PUTS fidash
  4476  ccb4 a20000             	ldx #0
  4477  ccb7 e466               .t	cpx fihn
  4478  ccb9 b018               	bcs .e
  4479  ccbb b56c               	lda fihl,x
  4480  ccbd 29ff00             	and #$00ff
  4481  ccc0 c92000             	cmp #' '
  4482  ccc3 9005               	bcc .dot
  4483  ccc5 c97f00             	cmp #$7f
  4484  ccc8 9003               	bcc +
  4485  ccca a92e00             .dot	lda #'.'
  4486  cccd 20e0d0             +	jsr fiputc
  4487  ccd0 e8                 	inx
  4488  ccd1 80e4               	bra .t
  4489  ccd3 a566               .e	lda fihn
  4490  ccd5 18                 	clc
  4491  ccd6 6568               	adc fioff
  4492  ccd8 8568               	sta fioff
  4493  ccda a56a               	lda fioff+2
  4494  ccdc 690000             	adc #0
  4495  ccdf 856a               	sta fioff+2
  4496  cce1 6466               	stz fihn
  4497  cce3 4c28cc             	jmp fipnl
  4498                          
  4499                          figetkey			; wait for a key -> A
  4500  cce6 e220               	+A8
  4501  cce8 af00fc1b           -	lda FI_KEYQ_SIZE
  4502  ccec f0fa               	beq -
  4503  ccee af01fc1b           	lda FI_KEYQ_WAITING
  4504  ccf2 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  4505  ccf6 c220               	+A16
  4506  ccf8 29ff00             	and #$00ff
  4507  ccfb 60                 	rts
  4508                          
  4509                          ; ---------------------------------------------------------------- CATALOG
  4510                          
  4511                          	!zone ficatalog
  4512                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
  4513  ccfc 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
  4514  ccfd 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
  4515  ccfe c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  4516  cd00 da                 	phx
  4517  cd01 5a                 	phy
  4518  cd02 0b                 	phd
  4519  cd03 8b                 	phb
  4520  cd04 a8                 	tay
  4521  cd05 a90012             	lda #FIDP
  4522  cd08 5b                 	tcd
  4523  cd09 f40000             	pea $0000
  4524  cd0c ab                 	plb
  4525  cd0d ab                 	plb
  4526  cd0e 8416               	sty ficpath
  4527  cd10 8a                 	txa
  4528  cd11 29ff00             	and #$00ff
  4529  cd14 8518               	sta ficpath+2
  4530  cd16 203dcd             	jsr fidocat
  4531  cd19 29ff00             	and #$00ff
  4532  cd1c 851a               	sta fierr
  4533  cd1e e220               	+A8			; 1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
  4534  cd20 a309               	lda 9,s
  4535  cd22 297c               	and #$7c
  4536  cd24 a61a               	ldx fierr
  4537  cd26 d004               	bne +
  4538  cd28 0902               	ora #$02
  4539  cd2a 8002               	bra ++
  4540  cd2c 0901               +	ora #$01
  4541  cd2e 8309               ++	sta 9,s
  4542  cd30 c220               	+A16
  4543  cd32 ab                 	plb
  4544  cd33 2b                 	pld
  4545  cd34 7a                 	ply
  4546  cd35 fa                 	plx
  4547  cd36 28                 	plp
  4548  cd37 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
  4549  cd3b 28                 	plp
  4550  cd3c 6b                 	rtl
  4551                          
  4552                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
  4553                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
  4554                          	!zone fidocat
  4555                          fidocat
  4556  cd3d 6424               	stz fishort
  4557  cd3f af20fc1b           	lda FI_VIDMODE
  4558  cd43 29ff00             	and #$00ff
  4559  cd46 c90800             	cmp #$0008
  4560  cd49 d002               	bne +
  4561  cd4b e624               	inc fishort
  4562  cd4d a9701c             +	lda #FI_SAVEPFX
  4563  cd50 2090c3             	jsr figetpfx
  4564  cd53 a516               	lda ficpath
  4565  cd55 0518               	ora ficpath+2
  4566  cd57 d019               	bne .path
  4567  cd59 a24000             	ldx #64			; the prefix
  4568  cd5c bd701c             -	lda FI_SAVEPFX,x
  4569  cd5f 9db41c             	sta FI_FULL,x
  4570  cd62 ca                 	dex
  4571  cd63 ca                 	dex
  4572  cd64 10f6               	bpl -
  4573  cd66 adb41c             	lda FI_FULL
  4574  cd69 29ff00             	and #$00ff
  4575  cd6c d035               	bne .go
  4576  cd6e a94000             	lda #$40		; (no prefix)
  4577  cd71 60                 	rts
  4578  cd72 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
  4579  cd74 8d511c             	sta FI_PARM+1		; the old one back
  4580  cd77 a518               	lda ficpath+2
  4581  cd79 8d531c             	sta FI_PARM+3
  4582  cd7c e220               	+A8
  4583  cd7e a901               	lda #1
  4584  cd80 8d501c             	sta FI_PARM
  4585  cd83 c220               	+A16
  4586  cd85 2200ab1dc6501c00   	+MLI $c6
  4587  cd8d 9001               	bcc +
  4588  cd8f 60                 	rts
  4589  cd90 a9b41c             +	lda #FI_FULL
  4590  cd93 2090c3             	jsr figetpfx
  4591  cd96 a24000             	ldx #64			; the prefix back as it was: copied straight into the
  4592  cd99 bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
  4593  cd9c 9d001a             	sta FI_MLIPFX,x
  4594  cd9f ca                 	dex
  4595  cda0 ca                 	dex
  4596  cda1 10f6               	bpl -
  4597  cda3 adb41c             .go	lda FI_FULL		; the path, without its final /
  4598  cda6 29ff00             	and #$00ff
  4599  cda9 3a                 	dec
  4600  cdaa 8528               	sta fit0
  4601  cdac a20000             	ldx #0
  4602  cdaf e428               -	cpx fit0
  4603  cdb1 f009               	beq +
  4604  cdb3 bdb51c             	lda FI_FULL+1,x
  4605  cdb6 20e0d0             	jsr fiputc
  4606  cdb9 e8                 	inx
  4607  cdba 80f3               	bra -
  4608  cdbc 20edd0             +	jsr ficr
  4609  cdbf 20edd0             	jsr ficr
  4610  cdc2 a933d5             	lda #fihdr80
  4611  cdc5 a624               	ldx fishort
  4612  cdc7 f003               	beq +
  4613  cdc9 a985d5             	lda #fihdr40
  4614  cdcc 2003d1             +	jsr fiputs
  4615  cdcf 20edd0             	jsr ficr
  4616  cdd2 a9b41c             	lda #FI_FULL		; OPEN
  4617  cdd5 8d511c             	sta FI_PARM+1
  4618  cdd8 9c531c             	stz FI_PARM+3
  4619  cddb a900a0             	lda #FI_IOBUF & $ffff
  4620  cdde 8d541c             	sta FI_PARM+4
  4621  cde1 a91700             	lda #FI_IOBUF >> 16
  4622  cde4 8d561c             	sta FI_PARM+6
  4623  cde7 e220               	+A8
  4624  cde9 a903               	lda #3
  4625  cdeb 8d501c             	sta FI_PARM
  4626  cdee c220               	+A16
  4627  cdf0 2200ab1dc8501c00   	+MLI $c8
  4628  cdf8 9001               	bcc +
  4629  cdfa 60                 	rts
  4630  cdfb ad571c             +	lda FI_PARM+7
  4631  cdfe 29ff00             	and #$00ff
  4632  ce01 8526               	sta firef
  4633  ce03 a90100             	lda #1
  4634  ce06 851c               	sta fifirst
  4635  ce08 a9001e             .rd	lda #FI_DIRBLK		; READ a block
  4636  ce0b 8d521c             	sta FI_PARM+2
  4637  ce0e 9c541c             	stz FI_PARM+4
  4638  ce11 a90002             	lda #512
  4639  ce14 8d551c             	sta FI_PARM+5
  4640  ce17 e220               	+A8
  4641  ce19 a904               	lda #4
  4642  ce1b 8d501c             	sta FI_PARM
  4643  ce1e a526               	lda firef
  4644  ce20 8d511c             	sta FI_PARM+1
  4645  ce23 c220               	+A16
  4646  ce25 2200ab1dca501c00   	+MLI $ca
  4647  ce2d 900b               	bcc +
  4648  ce2f c94c00             	cmp #$4c		; the end; any other error is returned
  4649  ce32 f042               	beq .end
  4650  ce34 48                 	pha
  4651  ce35 2016cf             	jsr .close
  4652  ce38 68                 	pla
  4653  ce39 60                 	rts
  4654  ce3a ad571c             +	lda FI_PARM+7
  4655  ce3d c90002             	cmp #512
  4656  ce40 d034               	bne .end
  4657  ce42 a90100             	lda #1
  4658  ce45 8520               	sta fie
  4659  ce47 a9041e             	lda #FI_DIRBLK+4
  4660  ce4a 851e               	sta fient
  4661  ce4c a51c               	lda fifirst
  4662  ce4e f007               	beq .e
  4663  ce50 e620               	inc fie
  4664  ce52 a92b1e             	lda #FI_DIRBLK+4+39
  4665  ce55 851e               	sta fient
  4666  ce57 b21e               .e	lda (fient)
  4667  ce59 29f000             	and #$00f0
  4668  ce5c f003               	beq +
  4669  ce5e 202dcf             	jsr ficatent
  4670  ce61 a51e               +	lda fient
  4671  ce63 18                 	clc
  4672  ce64 692700             	adc #39
  4673  ce67 851e               	sta fient
  4674  ce69 e620               	inc fie
  4675  ce6b a520               	lda fie
  4676  ce6d c90e00             	cmp #14
  4677  ce70 d0e5               	bne .e
  4678  ce72 641c               	stz fifirst
  4679  ce74 8092               	bra .rd
  4680  ce76 2016cf             .end	jsr .close
  4681  ce79 e220               	+A8			; the volume: "/" and the first name of the path
  4682  ce7b a20100             	ldx #1
  4683  ce7e bdb41c             -	lda FI_FULL,x
  4684  ce81 9d481d             	sta FI_VOLP,x
  4685  ce84 e8                 	inx
  4686  ce85 e01100             	cpx #17
  4687  ce88 f007               	beq +
  4688  ce8a bdb41c             	lda FI_FULL,x
  4689  ce8d c92f               	cmp #'/'
  4690  ce8f d0ed               	bne -
  4691  ce91 ca                 +	dex
  4692  ce92 8a                 	txa
  4693  ce93 8d481d             	sta FI_VOLP
  4694  ce96 c220               	+A16
  4695  ce98 a9481d             	lda #FI_VOLP		; GET_FILE_INFO
  4696  ce9b 8d511c             	sta FI_PARM+1
  4697  ce9e 9c531c             	stz FI_PARM+3
  4698  cea1 e220               	+A8
  4699  cea3 a90a               	lda #$0a
  4700  cea5 8d501c             	sta FI_PARM
  4701  cea8 c220               	+A16
  4702  ceaa 2200ab1dc4501c00   	+MLI $c4
  4703  ceb2 9001               	bcc +
  4704  ceb4 60                 	rts
  4705  ceb5 20edd0             +	jsr ficr
  4706  ceb8 a524               	lda fishort
  4707  ceba d01d               	bne .short
  4708  cebc a9acd52003d1       	+PUTS fifree80
  4709  cec2 20fbce             	jsr .free
  4710  cec5 a9b9d52003d1       	+PUTS fiused80
  4711  cecb 2004cf             	jsr .used
  4712  cece a9cbd52003d1       	+PUTS fitotal80
  4713  ced4 2009cf             	jsr .total
  4714  ced7 801b               	bra .done
  4715  ced9 a9ded52003d1       .short	+PUTS fifree40
  4716  cedf 20fbce             	jsr .free
  4717  cee2 a9e4d52003d1       	+PUTS fiused40
  4718  cee8 2004cf             	jsr .used
  4719  ceeb a9ebd52003d1       	+PUTS fitotal40
  4720  cef1 2009cf             	jsr .total
  4721  cef4 20edd0             .done	jsr ficr
  4722  cef7 a90000             	lda #0
  4723  cefa 60                 	rts
  4724  cefb ad561c             .free	lda FI_PARM+6		; total - used
  4725  cefe 38                 	sec
  4726  ceff ed591c             	sbc FI_PARM+9
  4727  cf02 8008               	bra .n5
  4728  cf04 ad591c             .used	lda FI_PARM+9
  4729  cf07 8003               	bra .n5
  4730  cf09 ad561c             .total	lda FI_PARM+6
  4731  cf0c 8504               .n5	sta finum
  4732  cf0e 6406               	stz finum+2
  4733  cf10 a90500             	lda #5
  4734  cf13 4c54d1             	jmp fiputdec
  4735  cf16 e220               .close	+A8			; CLOSE
  4736  cf18 a901               	lda #1
  4737  cf1a 8d501c             	sta FI_PARM
  4738  cf1d a526               	lda firef
  4739  cf1f 8d511c             	sta FI_PARM+1
  4740  cf22 c220               	+A16
  4741  cf24 2200ab1dcc501c00   	+MLI $cc
  4742  cf2c 60                 	rts
  4743                          
  4744                          	!zone ficatent
  4745                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
  4746  cf2d a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
  4747  cf30 b11e               	lda (fient),y
  4748  cf32 290200             	and #$0002
  4749  cf35 f003               	beq +
  4750  cf37 a9f6ff             	lda #' '-'*'
  4751  cf3a 18                 +	clc
  4752  cf3b 692a00             	adc #'*'
  4753  cf3e 20e0d0             	jsr fiputc
  4754  cf41 b21e               	lda (fient)		; the name
  4755  cf43 290f00             	and #$000f
  4756  cf46 8528               	sta fit0
  4757  cf48 a00100             	ldy #1
  4758  cf4b b11e               -	lda (fient),y
  4759  cf4d 20e0d0             	jsr fiputc
  4760  cf50 c428               	cpy fit0
  4761  cf52 c8                 	iny
  4762  cf53 90f6               	bcc -
  4763  cf55 a91000             	lda #16
  4764  cf58 38                 	sec
  4765  cf59 e528               	sbc fit0
  4766  cf5b aa                 	tax
  4767  cf5c 20f2d0             	jsr fispaces
  4768  cf5f a01000             	ldy #$10		; the type
  4769  cf62 b11e               	lda (fient),y
  4770  cf64 29ff00             	and #$00ff
  4771  cf67 8522               	sta fiet
  4772  cf69 2003d0             	jsr fitypename
  4773  cf6c a92000             	lda #' '
  4774  cf6f 20e0d0             	jsr fiputc
  4775  cf72 a01300             	ldy #$13		; blocks
  4776  cf75 b11e               	lda (fient),y
  4777  cf77 8504               	sta finum
  4778  cf79 6406               	stz finum+2
  4779  cf7b a90600             	lda #6
  4780  cf7e 2054d1             	jsr fiputdec
  4781  cf81 a524               	lda fishort
  4782  cf83 f00f               	beq +
  4783  cf85 a92000             	lda #' '
  4784  cf88 20e0d0             	jsr fiputc
  4785  cf8b a02100             	ldy #$21
  4786  cf8e 2037d0             	jsr fidatetext
  4787  cf91 4cedd0             	jmp ficr
  4788  cf94 a20200             +	ldx #2
  4789  cf97 20f2d0             	jsr fispaces
  4790  cf9a a02100             	ldy #$21		; modified
  4791  cf9d 2037d0             	jsr fidatetext
  4792  cfa0 a20200             	ldx #2
  4793  cfa3 20f2d0             	jsr fispaces
  4794  cfa6 a01800             	ldy #$18		; created
  4795  cfa9 2037d0             	jsr fidatetext
  4796  cfac a92000             	lda #' '
  4797  cfaf 20e0d0             	jsr fiputc
  4798  cfb2 a01500             	ldy #$15		; the end of file
  4799  cfb5 b11e               	lda (fient),y
  4800  cfb7 8504               	sta finum
  4801  cfb9 c8                 	iny
  4802  cfba c8                 	iny
  4803  cfbb b11e               	lda (fient),y
  4804  cfbd 29ff00             	and #$00ff
  4805  cfc0 8506               	sta finum+2
  4806  cfc2 a90800             	lda #8
  4807  cfc5 2054d1             	jsr fiputdec
  4808  cfc8 a01f00             	ldy #$1f
  4809  cfcb b11e               	lda (fient),y
  4810  cfcd 8528               	sta fit0
  4811  cfcf a522               	lda fiet
  4812  cfd1 c90400             	cmp #$04
  4813  cfd4 d014               	bne +
  4814  cfd6 a9f3d52003d1       	+PUTS fircol
  4815  cfdc a528               	lda fit0
  4816  cfde 8504               	sta finum
  4817  cfe0 6406               	stz finum+2
  4818  cfe2 a90500             	lda #5
  4819  cfe5 2054d1             	jsr fiputdec
  4820  cfe8 8016               	bra .nl
  4821  cfea c90600             +	cmp #$06
  4822  cfed d011               	bne .nl
  4823  cfef a9f8d52003d1       	+PUTS fiacol
  4824  cff5 a528               	lda fit0
  4825  cff7 eb                 	xba
  4826  cff8 201bd1             	jsr fihex8
  4827  cffb a528               	lda fit0
  4828  cffd 201bd1             	jsr fihex8
  4829  d000 4cedd0             .nl	jmp ficr
  4830                          
  4831                          	!zone fitypename
  4832                          fitypename			; the type fiet: its 3 letter name, or $hh
  4833  d003 a20000             	ldx #0
  4834  d006 bf2cd61d           .l	lda+3 CBL+fitypes,x
  4835  d00a 29ff00             	and #$00ff
  4836  d00d c522               	cmp fiet
  4837  d00f f014               	beq .found
  4838  d011 e8                 	inx
  4839  d012 e8                 	inx
  4840  d013 e8                 	inx
  4841  d014 e8                 	inx
  4842  d015 e03800             	cpx #14*4
  4843  d018 d0ec               	bne .l
  4844  d01a a92400             	lda #'$'
  4845  d01d 20e0d0             	jsr fiputc
  4846  d020 a522               	lda fiet
  4847  d022 4c1bd1             	jmp fihex8
  4848  d025 a90300             .found	lda #3
  4849  d028 852a               	sta fit1
  4850  d02a e8                 -	inx
  4851  d02b bf2cd61d           	lda+3 CBL+fitypes,x
  4852  d02f 20e0d0             	jsr fiputc
  4853  d032 c62a               	dec fit1
  4854  d034 d0f4               	bne -
  4855  d036 60                 	rts
  4856                          
  4857                          	!zone fidatetext
  4858                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
  4859  d037 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
  4860  d039 852e               	sta fidate
  4861  d03b c8                 	iny
  4862  d03c c8                 	iny
  4863  d03d b11e               	lda (fient),y
  4864  d03f 8530               	sta fitime
  4865  d041 a52e               	lda fidate
  4866  d043 d003               	bne +
  4867  d045 4ccfd0             .none0	jmp .none
  4868  d048 4a                 +	lsr
  4869  d049 4a                 	lsr
  4870  d04a 4a                 	lsr
  4871  d04b 4a                 	lsr
  4872  d04c 4a                 	lsr
  4873  d04d 290f00             	and #$000f
  4874  d050 f0f3               	beq .none0
  4875  d052 c90d00             	cmp #13
  4876  d055 b0ee               	bcs .none0
  4877  d057 852a               	sta fit1		; month
  4878  d059 a52e               	lda fidate
  4879  d05b 291f00             	and #$001f
  4880  d05e 2035d1             	jsr fidec2
  4881  d061 a92d00             	lda #'-'
  4882  d064 20e0d0             	jsr fiputc
  4883  d067 a52a               	lda fit1		; the month's name
  4884  d069 3a                 	dec
  4885  d06a 852c               	sta fit2
  4886  d06c 0a                 	asl
  4887  d06d 652c               	adc fit2
  4888  d06f aa                 	tax
  4889  d070 a90300             	lda #3
  4890  d073 852c               	sta fit2
  4891  d075 bf08d61d           -	lda+3 CBL+fimonths,x
  4892  d079 20e0d0             	jsr fiputc
  4893  d07c e8                 	inx
  4894  d07d c62c               	dec fit2
  4895  d07f d0f4               	bne -
  4896  d081 a92d00             	lda #'-'
  4897  d084 20e0d0             	jsr fiputc
  4898  d087 a52e               	lda fidate
  4899  d089 eb                 	xba
  4900  d08a 4a                 	lsr
  4901  d08b 297f00             	and #$007f
  4902  d08e c96400             	cmp #100
  4903  d091 9003               	bcc +
  4904  d093 e96400             	sbc #100
  4905  d096 2035d1             +	jsr fidec2
  4906  d099 a524               	lda fishort
  4907  d09b f001               	beq +
  4908  d09d 60                 	rts
  4909  d09e a92000             +	lda #' '
  4910  d0a1 20e0d0             	jsr fiputc
  4911  d0a4 a530               	lda fitime
  4912  d0a6 eb                 	xba
  4913  d0a7 29ff00             	and #$00ff
  4914  d0aa c91800             -	cmp #24
  4915  d0ad 9005               	bcc +
  4916  d0af e91800             	sbc #24
  4917  d0b2 80f6               	bra -
  4918  d0b4 2035d1             +	jsr fidec2
  4919  d0b7 a93a00             	lda #':'
  4920  d0ba 20e0d0             	jsr fiputc
  4921  d0bd a530               	lda fitime
  4922  d0bf 29ff00             	and #$00ff
  4923  d0c2 c93c00             -	cmp #60
  4924  d0c5 9005               	bcc +
  4925  d0c7 e93c00             	sbc #60
  4926  d0ca 80f6               	bra -
  4927  d0cc 4c35d1             +	jmp fidec2
  4928  d0cf a9fed52003d1       .none	+PUTS finodate
  4929  d0d5 a524               	lda fishort
  4930  d0d7 d006               	bne +
  4931  d0d9 a20600             	ldx #6
  4932  d0dc 4cf2d0             	jmp fispaces
  4933  d0df 60                 +	rts
  4934                          
  4935                          ; ---------------------------------------------------------------- output
  4936                          
  4937                          	!zone fiputc
  4938                          fiputc				; print A's low byte (A 8 or 16 bits)
  4939  d0e0 08                 	php
  4940  d0e1 e220               	+A8
  4941  d0e3 8f12fc1b           	sta FI_CHAROUT
  4942  d0e7 8f13fc1b           	sta FI_REGISTER
  4943  d0eb 28                 	plp
  4944  d0ec 60                 	rts
  4945                          	!al
  4946                          
  4947  d0ed a90d00             ficr	lda #$0d
  4948  d0f0 80ee               	bra fiputc
  4949                          
  4950                          fispaces			; X spaces (none if X is 0 or negative)
  4951  d0f2 e00000             	cpx #0
  4952  d0f5 f00b               	beq +
  4953  d0f7 3009               	bmi +
  4954  d0f9 a92000             	lda #' '
  4955  d0fc 20e0d0             	jsr fiputc
  4956  d0ff ca                 	dex
  4957  d100 80f0               	bra fispaces
  4958  d102 60                 +	rts
  4959                          
  4960                          fiputs				; print the string at A (this bank, 0 ended)
  4961  d103 8500               	sta fisp
  4962  d105 a91d00             	lda #CBL >> 16
  4963  d108 8502               	sta fisp+2
  4964  d10a a00000             	ldy #0
  4965  d10d b700               -	lda [fisp],y
  4966  d10f 29ff00             	and #$00ff
  4967  d112 f006               	beq +
  4968  d114 20e0d0             	jsr fiputc
  4969  d117 c8                 	iny
  4970  d118 80f3               	bra -
  4971  d11a 60                 +	rts
  4972                          
  4973                          fihex8				; A's low byte in hex
  4974  d11b 48                 	pha
  4975  d11c 4a                 	lsr
  4976  d11d 4a                 	lsr
  4977  d11e 4a                 	lsr
  4978  d11f 4a                 	lsr
  4979  d120 2024d1             	jsr fihexdig
  4980  d123 68                 	pla
  4981                          fihexdig			; the hex digit for A's low 4 bits
  4982  d124 290f00             	and #$000f
  4983  d127 c90a00             	cmp #10
  4984  d12a 9003               	bcc +
  4985  d12c 690600             	adc #6
  4986  d12f 693000             +	adc #'0'
  4987  d132 4ce0d0             	jmp fiputc
  4988                          
  4989                          fidec2				; A (0-99) as two digits
  4990  d135 a20000             	ldx #0
  4991  d138 c90a00             -	cmp #10
  4992  d13b 9006               	bcc +
  4993  d13d e90a00             	sbc #10
  4994  d140 e8                 	inx
  4995  d141 80f5               	bra -
  4996  d143 48                 +	pha
  4997  d144 8a                 	txa
  4998  d145 18                 	clc
  4999  d146 693000             	adc #'0'
  5000  d149 20e0d0             	jsr fiputc
  5001  d14c 68                 	pla
  5002  d14d 18                 	clc
  5003  d14e 693000             	adc #'0'
  5004  d151 4ce0d0             	jmp fiputc
  5005                          
  5006                          	!zone fiputdec
  5007                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
  5008  d154 8514               	sta fiwidth
  5009  d156 a20000             	ldx #0
  5010  d159 2085d1             -	jsr fidiv10
  5011  d15c 9508               	sta fidigs,x
  5012  d15e e8                 	inx
  5013  d15f a504               	lda finum
  5014  d161 0506               	ora finum+2
  5015  d163 d0f4               	bne -
  5016  d165 862c               	stx fit2
  5017  d167 a514               	lda fiwidth
  5018  d169 38                 	sec
  5019  d16a e52c               	sbc fit2
  5020  d16c aa                 	tax
  5021  d16d 20f2d0             	jsr fispaces
  5022  d170 a62c               	ldx fit2
  5023  d172 ca                 -	dex
  5024  d173 b508               	lda fidigs,x
  5025  d175 29ff00             	and #$00ff
  5026  d178 18                 	clc
  5027  d179 693000             	adc #'0'
  5028  d17c 20e0d0             	jsr fiputc
  5029  d17f e00000             	cpx #0
  5030  d182 d0ee               	bne -
  5031  d184 60                 	rts
  5032                          
  5033                          fidiv10				; finum /= 10, A = the remainder
  5034  d185 a90000             	lda #0
  5035  d188 a02000             	ldy #32
  5036  d18b 0604               -	asl finum
  5037  d18d 2606               	rol finum+2
  5038  d18f 2a                 	rol
  5039  d190 c90a00             	cmp #10
  5040  d193 9005               	bcc +
  5041  d195 e90a00             	sbc #10
  5042  d198 e604               	inc finum
  5043  d19a 88                 +	dey
  5044  d19b d0ee               	bne -
  5045  d19d 60                 	rts
  5046                          
  5047                          ; ---------------------------------------------------------------- input
  5048                          
  5049                          	!zone figetline
  5050                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
  5051  d19e a20000             	ldx #0
  5052  d1a1 e220               .l	+A8
  5053  d1a3 af00fc1b           	lda FI_KEYQ_SIZE
  5054  d1a7 f0f8               	beq .l
  5055  d1a9 af01fc1b           	lda FI_KEYQ_WAITING
  5056  d1ad 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  5057  d1b1 c90d               	cmp #$0d
  5058  d1b3 f02d               	beq .cr
  5059  d1b5 c908               	cmp #$08
  5060  d1b7 f012               	beq .bs
  5061  d1b9 c920               	cmp #$20
  5062  d1bb 90e4               	bcc .l
  5063  d1bd e04600             	cpx #70
  5064  d1c0 b0df               	bcs .l
  5065  d1c2 9d001c             	sta FI_LINE,x
  5066  d1c5 20e0d0             	jsr fiputc
  5067  d1c8 e8                 	inx
  5068  d1c9 80d6               	bra .l
  5069  d1cb e00000             .bs	cpx #0
  5070  d1ce f0d1               	beq .l
  5071  d1d0 a908               	lda #$08
  5072  d1d2 20e0d0             	jsr fiputc
  5073  d1d5 a920               	lda #' '
  5074  d1d7 20e0d0             	jsr fiputc
  5075  d1da a908               	lda #$08
  5076  d1dc 20e0d0             	jsr fiputc
  5077  d1df ca                 	dex
  5078  d1e0 80bf               	bra .l
  5079  d1e2 a900               .cr	lda #0
  5080  d1e4 9d001c             	sta FI_LINE,x
  5081  d1e7 c220               	+A16
  5082  d1e9 4cedd0             	jmp ficr
  5083                          
  5084                          ; ---------------------------------------------------------------- text
  5085                          
  5086  d1ec 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
  5087  d203 46494c45523e00     fiprompt	!tx "FILER>", 0
  5088  d20a 4f20202020202020...fihelp		!tx "O                volumes online", $0d
  5089  d22a 50205b706174685d...		!tx "P [path]         set the prefix (P alone shows it)", $0d
  5090  d25d 43205b706174685d...		!tx "C [path]         catalog (the prefix if no path)", $0d
  5091  d28e 4420706174682020...		!tx "D path           delete a file or an empty directory", $0d
  5092  d2c3 52206f6c64206e65...		!tx "R old new        rename (in the same directory)", $0d
  5093  d2f3 4d20706174682020...		!tx "M path           make a directory", $0d
  5094  d315 434f2066726f6d20...		!tx "CO from to       copy a file", $0d
  5095  d332 5320706174682061...		!tx "S path addr len [TYPE=xx]", $0d
  5096  d34c 2020202020202020...		!tx "                 save memory to a file (hex; BIN if no type)", $0d
  5097  d389 2020202020202020...		!tx "                 (types: hex, or TXT BIN BAS SYS DIR VAR REL ...)", $0d
  5098  d3cb 4c20706174682061...		!tx "L path addr      load a file into memory (hex)", $0d
  5099  d3fa 5420706174682074...		!tx "T path type      change a file's type", $0d
  5100  d420 5459207061746820...		!tx "TY path          show a file as text", $0d
  5101  d445 4820706174682020...		!tx "H path           show a file in hex (HEXDUMP)", $0d
  5102  d473 5120202020202020...		!tx "Q                quit", $0d
  5103  d489 3f20202020202020...		!tx "?                these commands", $0d, 0
  5104  d4aa 3f0d00             fiq		!tx "?", $0d, 0
  5105  d4ad 44656c6574652000   fidelq		!tx "Delete ", 0
  5106  d4b5 2028592f4e293f20...fiynq		!tx " (Y/N)? ", 0
  5107  d4be 4c6f616465642024...filoaded	!tx "Loaded $", 0
  5108  d4c7 2062797465732061...fibytesat	!tx " bytes at $", 0
  5109  d4d3 545950453d         fitypeeq	!tx "TYPE="
  5110  d4d8 2d2d207072657373...fimore		!tx "-- press space to continue --", 0
  5111  d4f6 202d2000           fidash		!tx " - ", 0
  5112  d4fa 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
  5113  d517 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
  5114  d522 286572726f722024...fierrpar	!tx "(error $", 0
  5115  d52b 4572726f72202400   fierrtxt	!tx "Error $", 0
  5116  d533 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
  5117  d585 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
  5118  d5ac 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
  5119  d5b9 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
  5120  d5cb 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
  5121  d5de 465245453a00       fifree40	!tx "FREE:", 0
  5122  d5e4 20555345443a00     fiused40	!tx " USED:", 0
  5123  d5eb 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
  5124  d5f3 2020523d00         fircol		!tx "  R=", 0
  5125  d5f8 2020413d2400       fiacol		!tx "  A=$", 0
  5126  d5fe 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
  5127  d608 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
  5128  d62c 04                 fitypes		!byte $04
  5129  d62d 545854             		!tx "TXT"
  5130  d630 06                 		!byte $06
  5131  d631 42494e             		!tx "BIN"
  5132  d634 0f                 		!byte $0f
  5133  d635 444952             		!tx "DIR"
  5134  d638 19                 		!byte $19
  5135  d639 414442             		!tx "ADB"
  5136  d63c 1a                 		!byte $1a
  5137  d63d 415750             		!tx "AWP"
  5138  d640 1b                 		!byte $1b
  5139  d641 415350             		!tx "ASP"
  5140  d644 ef                 		!byte $ef
  5141  d645 504153             		!tx "PAS"
  5142  d648 f0                 		!byte $f0
  5143  d649 434d44             		!tx "CMD"
  5144  d64c fa                 		!byte $fa
  5145  d64d 494e54             		!tx "INT"
  5146  d650 fb                 		!byte $fb
  5147  d651 495652             		!tx "IVR"
  5148  d654 fc                 		!byte $fc
  5149  d655 424153             		!tx "BAS"
  5150  d658 fd                 		!byte $fd
  5151  d659 564152             		!tx "VAR"
  5152  d65c fe                 		!byte $fe
  5153  d65d 52454c             		!tx "REL"
  5154  d660 ff                 		!byte $ff
  5155  d661 535953             		!tx "SYS"
  5156                          fitypesend
  5157  d664 27                 fierrtab	!byte $27
  5158  d665 492f4f206572726f...		!tx "I/O error", 0
  5159  d66f 28                 		!byte $28
  5160  d670 6e6f206465766963...		!tx "no device", 0
  5161  d67a 2b                 		!byte $2b
  5162  d67b 7772697465207072...		!tx "write protected", 0
  5163  d68b 40                 		!byte $40
  5164  d68c 696e76616c696420...		!tx "invalid pathname", 0
  5165  d69d 42                 		!byte $42
  5166  d69e 746f6f206d616e79...		!tx "too many files open", 0
  5167  d6b2 43                 		!byte $43
  5168  d6b3 696e76616c696420...		!tx "invalid reference number", 0
  5169  d6cc 44                 		!byte $44
  5170  d6cd 70617468206e6f74...		!tx "path not found", 0
  5171  d6dc 45                 		!byte $45
  5172  d6dd 766f6c756d65206e...		!tx "volume not found", 0
  5173  d6ee 46                 		!byte $46
  5174  d6ef 66696c65206e6f74...		!tx "file not found", 0
  5175  d6fe 47                 		!byte $47
  5176  d6ff 6475706c69636174...		!tx "duplicate file name", 0
  5177  d713 48                 		!byte $48
  5178  d714 6469736b2066756c...		!tx "disk full", 0
  5179  d71e 49                 		!byte $49
  5180  d71f 766f6c756d652064...		!tx "volume directory full", 0
  5181  d735 4a                 		!byte $4a
  5182  d736 66696c6520747970...		!tx "file type mismatch", 0
  5183  d749 4b                 		!byte $4b
  5184  d74a 756e737570706f72...		!tx "unsupported storage type", 0
  5185  d763 4c                 		!byte $4c
  5186  d764 656e64206f662066...		!tx "end of file", 0
  5187  d770 4d                 		!byte $4d
  5188  d771 706f736974696f6e...		!tx "position out of range", 0
  5189  d787 4e                 		!byte $4e
  5190  d788 6163636573732065...		!tx "access error", 0
  5191  d795 50                 		!byte $50
  5192  d796 66696c6520697320...		!tx "file is open", 0
  5193  d7a3 52                 		!byte $52
  5194  d7a4 6e6f742061205072...		!tx "not a ProDOS volume", 0
  5195  d7b8 56                 		!byte $56
  5196  d7b9 6261642062756666...		!tx "bad buffer address", 0
  5197  d7cc 5a                 		!byte $5a
  5198  d7cd 64616d6167656420...		!tx "damaged volume", 0
  5199  d7dc 00                 		!byte 0
  5200  d7dd 6572726f7200       		!tx "error", 0
  5201                          
  5202                          	!zone core_end
  5203                          core_end
