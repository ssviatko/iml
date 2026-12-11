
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
   189  ac00 08                 	php			; the caller's P
   190  ac01 18                 	clc
   191  ac02 fb                 	xce			; native; C = the caller's E
   192  ac03 08                 	php			; (P with C = E, and the caller's widths)
   193  ac04 c238               	rep #$38		; 16 bit A/X/Y, binary arithmetic (the caller's D flag comes
   194                          	!al			; back with its P)
   195                          	!rl
   196  ac06 da                 	phx
   197  ac07 5a                 	phy
   198  ac08 0b                 	phd
   199  ac09 8b                 	phb
   200                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   201  ac0a a90011             	lda #MLIDP
   202  ac0d 5b                 	tcd
   203  ac0e f40000             	pea $0000
   204  ac11 ab                 	plb
   205  ac12 ab                 	plb
   206  ac13 a5fe               	lda mlimagic
   207  ac15 c9a7d5             	cmp #MAGIC
   208  ac18 f003               	beq +
   209  ac1a 20adac             	jsr mliinit
   210  ac1d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   211  ac1f 8508               	sta ret
   212  ac21 a30c               	lda 12,s
   213  ac23 29ff00             	and #$00ff
   214  ac26 850a               	sta ret+2
   215  ac28 a30a               	lda 10,s
   216  ac2a 18                 	clc
   217  ac2b 690400             	adc #4			; return past them
   218  ac2e 830a               	sta 10,s
   219  ac30 a00100             	ldy #1
   220  ac33 b708               	lda [ret],y
   221  ac35 29ff00             	and #$00ff
   222  ac38 8506               	sta callno
   223  ac3a c8                 	iny
   224  ac3b b708               	lda [ret],y
   225  ac3d 850c               	sta parm
   226  ac3f a00400             	ldy #4
   227  ac42 b708               	lda [ret],y
   228  ac44 29ff00             	and #$00ff
   229  ac47 850e               	sta parm+2
   230  ac49 a9ffff             	lda #$ffff
   231  ac4c 8502               	sta curfcb
   232  ac4e a506               	lda callno
   233  ac50 38                 	sec
   234  ac51 e9c000             	sbc #$c0
   235  ac54 9021               	bcc .badcall
   236  ac56 c91400             	cmp #$14
   237  ac59 b01c               	bcs .badcall
   238  ac5b aa                 	tax
   239  ac5c e220               	+A8
   240  ac5e a70c               	lda [parm]		; the parameter count
   241  ac60 df54ad1d           	cmp+3 CBL+pcounts,x
   242  ac64 c220               	+A16
   243  ac66 d014               	bne .badcount
   244  ac68 8a                 	txa
   245  ac69 0a                 	asl
   246  ac6a aa                 	tax
   247  ac6b f47eac             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   248  ac6e 3b                 	tsc
   249  ac6f 8500               	sta savesp
   250  ac71 fc2cad             	jsr (calltab,x)		; A = the error
   251  ac74 7a                 	ply			; (the catch frame)
   252  ac75 8008               	bra mli_done
   253                          .badcall
   254  ac77 a90100             	lda #$01
   255  ac7a 8003               	bra mli_done
   256                          .badcount
   257  ac7c a90400             	lda #$04
   258                          
   259                          	!zone mli_done
   260                          mli_done			; A = the error
   261  ac7f c230               	+AXY16
   262  ac81 29ff00             	and #$00ff
   263  ac84 8504               	sta errw
   264  ac86 a602               	ldx curfcb		; an FCB that was being worked on goes back
   265  ac88 3003               	bmi +
   266  ac8a 2025bb             	jsr putfcb
   267  ac8d e220               +	+A8			; the caller's P: carry set and Z clear on an error, else
   268  ac8f a309               	lda 9,s			; carry clear and Z set; N clear
   269  ac91 297c               	and #$7c
   270  ac93 a604               	ldx errw
   271  ac95 d004               	bne +
   272  ac97 0902               	ora #$02
   273  ac99 8002               	bra ++
   274  ac9b 0901               +	ora #$01
   275  ac9d 8309               ++	sta 9,s
   276  ac9f c220               	+A16
   277  aca1 ab                 	plb
   278  aca2 2b                 	pld
   279  aca3 7a                 	ply
   280  aca4 fa                 	plx
   281  aca5 28                 	plp			; the caller's widths,
   282  aca6 fb                 	xce			; and mode
   283  aca7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   284  acab 28                 	plp
   285  acac 6b                 	rtl
   286                          
   287                          	!zone mliinit
   288                          mliinit				; the first call since power on or reset: nothing open, no prefix
   289  acad a2fe00             	ldx #254
   290  acb0 9e0019             -	stz FCBT,x
   291  acb3 ca                 	dex
   292  acb4 ca                 	dex
   293  acb5 10f9               	bpl -
   294  acb7 a9a7d5             	lda #MAGIC
   295  acba 85fe               	sta mlimagic
   296                          	; (falls into bootprefix)
   297                          
   298                          	!zone bootprefix
   299                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   300  acbc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   301  acbf 643c               	stz t4
   302  acc1 a53c               .d	lda t4
   303  acc3 8518               	sta io_dev
   304  acc5 a90200             	lda #2
   305  acc8 2010af             	jsr rd_blk_nt
   306  accb d008               	bne .next
   307  accd a90013             	lda #BLK
   308  acd0 201cb0             	jsr isvolhdr
   309  acd3 b00a               	bcs .found
   310  acd5 e63c               .next	inc t4
   311  acd7 a53c               	lda t4
   312  acd9 c91000             	cmp #16
   313  acdc d0e3               	bne .d
   314  acde 60                 	rts
   315  acdf e230               .found	+AXY8			; (ep: the header)
   316  ace1 b222               	lda (ep)
   317  ace3 290f               	and #$0f
   318  ace5 aa                 	tax
   319  ace6 e8                 	inx
   320  ace7 e8                 	inx
   321  ace8 8e001a             	stx PREFIX
   322  aceb a92f               	lda #'/'
   323  aced 8d011a             	sta PREFIX+1
   324  acf0 9d001a             	sta PREFIX,x
   325  acf3 a001               	ldy #1
   326  acf5 98                 -	tya
   327  acf6 1a                 	inc
   328  acf7 cd001a             	cmp PREFIX
   329  acfa f008               	beq +
   330  acfc b122               	lda (ep),y
   331  acfe 99011a             	sta PREFIX+1,y
   332  ad01 c8                 	iny
   333  ad02 80f1               	bra -
   334  ad04 c230               +	+AXY16
   335  ad06 60                 	rts
   336                          
   337                          	!zone throw
   338                          throw				; A = the error: back to the innermost catch (with A = the error)
   339  ad07 c230               	+AXY16
   340  ad09 29ff00             	and #$00ff
   341  ad0c a600               	ldx savesp
   342  ad0e 9a                 	txs
   343  ad0f 60                 	rts
   344                          
   345                          	!zone trycall
   346                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   347  ad10 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   348  ad12 48                 	pha
   349  ad13 f422ad             	pea .caught-1
   350  ad16 3b                 	tsc
   351  ad17 8500               	sta savesp
   352  ad19 2029ad             	jsr .go
   353  ad1c aa                 	tax
   354  ad1d 68                 	pla			; (the catch frame)
   355  ad1e 68                 	pla
   356  ad1f 8500               	sta savesp
   357  ad21 8a                 	txa
   358  ad22 60                 	rts
   359                          .caught
   360  ad23 aa                 	tax
   361  ad24 68                 	pla
   362  ad25 8500               	sta savesp
   363  ad27 8a                 	txa
   364  ad28 60                 	rts
   365                          .go
   366  ad29 6c2011             	jmp (DPB+tryvec)
   367                          
   368                          	!zone calltab
   369                          calltab
   370  ad2c 3ab42ab69cb608b9...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   371  ad3a c5ba4bbb44bc3dbf...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   372  ad4a 64c17ec171c144c2...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   373                          	!zone pcounts
   374                          pcounts
   375  ad54 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   376                          
   377                          ; ---------------------------------------------------------------- little helpers
   378                          
   379                          	!zone getptr
   380                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   381  ad68 b70c               	lda [parm],y		; the 3 byte pointer there into it
   382  ad6a 9500               	sta 0,x
   383  ad6c c8                 	iny
   384  ad6d c8                 	iny
   385  ad6e b70c               	lda [parm],y
   386  ad70 29ff00             	and #$00ff
   387  ad73 9502               	sta 2,x
   388  ad75 60                 	rts
   389                          
   390                          	!zone entoff
   391  ad76 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   392                          	!zone bitmask
   393  ad90 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   394                          
   395                          	!zone setep
   396                          setep				; ep = entry X (1-13) of the block at A (entry())
   397  ad98 853e               	sta t5
   398  ad9a 8a                 	txa
   399  ad9b 0a                 	asl
   400  ad9c aa                 	tax
   401  ad9d bf74ad1d           	lda CBL+entoff-2,x
   402  ada1 18                 	clc
   403  ada2 653e               	adc t5
   404  ada4 8522               	sta ep
   405  ada6 60                 	rts
   406                          
   407                          	!zone copyent
   408                          copyent				; ENT = the entry at ep
   409  ada7 e220               	+A8
   410  ada9 a00000             	ldy #0
   411  adac b122               -	lda (ep),y
   412  adae 99cc1a             	sta ENT,y
   413  adb1 c8                 	iny
   414  adb2 c02700             	cpy #39
   415  adb5 d0f5               	bne -
   416  adb7 c220               	+A16
   417  adb9 60                 	rts
   418                          
   419                          	!zone zent
   420                          zent				; zero the entry at ep
   421  adba e220               	+A8
   422  adbc a900               	lda #0
   423  adbe a02600             	ldy #38
   424  adc1 9122               -	sta (ep),y
   425  adc3 88                 	dey
   426  adc4 10fb               	bpl -
   427  adc6 c220               	+A16
   428  adc8 60                 	rts
   429                          
   430                          	!zone clrname
   431                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   432  adc9 e220               	+A8
   433  adcb a900               	lda #0
   434  adcd a00f00             	ldy #15
   435  add0 9122               -	sta (ep),y
   436  add2 88                 	dey
   437  add3 d0fb               	bne -
   438  add5 c220               	+A16
   439  add7 60                 	rts
   440                          
   441                          	!zone putname
   442                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   443  add8 e220               	+A8
   444  adda b500               	lda 0,x
   445  addc f00f               	beq +
   446  adde 8534               	sta t0
   447  ade0 a00100             	ldy #1
   448  ade3 b501               -	lda 1,x
   449  ade5 9122               	sta (ep),y
   450  ade7 e8                 	inx
   451  ade8 c8                 	iny
   452  ade9 c634               	dec t0
   453  adeb d0f6               	bne -
   454  aded c220               +	+A16
   455  adef 60                 	rts
   456                          
   457                          	!zone putwhen
   458                          putwhen				; when (date, time) into the entry at ep, +Y
   459  adf0 a5a0               	lda when
   460  adf2 9122               	sta (ep),y
   461  adf4 c8                 	iny
   462  adf5 c8                 	iny
   463  adf6 a5a2               	lda when+2
   464  adf8 9122               	sta (ep),y
   465  adfa 60                 	rts
   466                          
   467                          	!zone zblk
   468                          zblk				; zero BLK / BLK2
   469  adfb a2fe01             	ldx #510
   470  adfe 9e0013             -	stz BLK,x
   471  ae01 ca                 	dex
   472  ae02 ca                 	dex
   473  ae03 10f9               	bpl -
   474  ae05 60                 	rts
   475                          	!zone zblk2
   476                          zblk2
   477  ae06 a2fe01             	ldx #510
   478  ae09 9e0015             -	stz BLK2,x
   479  ae0c ca                 	dex
   480  ae0d ca                 	dex
   481  ae0e 10f9               	bpl -
   482  ae10 60                 	rts
   483                          
   484                          	!zone dirtyor
   485                          dirtyor				; f_dirty |= A
   486  ae11 e220               	+A8
   487  ae13 0546               	ora f_dirty
   488  ae15 8546               	sta f_dirty
   489  ae17 c220               	+A16
   490  ae19 60                 	rts
   491                          	!zone dirtyand
   492                          dirtyand			; f_dirty &= A
   493  ae1a e220               	+A8
   494  ae1c 2546               	and f_dirty
   495  ae1e 8546               	sta f_dirty
   496  ae20 c220               	+A16
   497  ae22 60                 	rts
   498                          
   499                          	!zone div512
   500                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   501  ae23 a5d2               	lda dv1
   502  ae25 0a                 	asl
   503  ae26 0a                 	asl
   504  ae27 0a                 	asl
   505  ae28 0a                 	asl
   506  ae29 0a                 	asl
   507  ae2a 0a                 	asl
   508  ae2b 0a                 	asl
   509  ae2c 85d2               	sta dv1
   510  ae2e a5d0               	lda dv0
   511  ae30 eb                 	xba
   512  ae31 29ff00             	and #$00ff
   513  ae34 4a                 	lsr
   514  ae35 05d2               	ora dv1
   515  ae37 60                 	rts
   516                          
   517                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   518                          ; day, hour << 8 | minute)
   519                          	!zone stamp
   520                          stamp
   521  ae38 e220               	+A8
   522  ae3a 8fb2fc1b           	sta IOC_UPDATE
   523  ae3e c220               	+A16
   524  ae40 afaffc1b           	lda IOC_YEAR
   525  ae44 c96400             -	cmp #100
   526  ae47 9005               	bcc +
   527  ae49 e96400             	sbc #100
   528  ae4c 80f6               	bra -
   529  ae4e eb                 +	xba
   530  ae4f 2900ff             	and #$ff00
   531  ae52 0a                 	asl
   532  ae53 85d4               	sta s0
   533  ae55 afadfc1b           	lda IOC_MONTH
   534  ae59 29ff00             	and #$00ff
   535  ae5c 1a                 	inc
   536  ae5d 0a                 	asl
   537  ae5e 0a                 	asl
   538  ae5f 0a                 	asl
   539  ae60 0a                 	asl
   540  ae61 0a                 	asl
   541  ae62 05d4               	ora s0
   542  ae64 85d4               	sta s0
   543  ae66 afaefc1b           	lda IOC_DOM
   544  ae6a 29ff00             	and #$00ff
   545  ae6d 05d4               	ora s0
   546  ae6f 85a0               	sta when
   547  ae71 afaafc1b           	lda IOC_HOUR		; hour, then minute
   548  ae75 eb                 	xba
   549  ae76 85a2               	sta when+2
   550  ae78 60                 	rts
   551                          
   552                          ; ---------------------------------------------------------------- block I/O
   553                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   554                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27 ($27 and
   555                          ; $2B, write protected, stay)
   556                          
   557                          	!as
   558                          	!zone blkset
   559                          blkset				; (8 bit A)
   560  ae79 a518               	lda io_dev
   561  ae7b 8f92fc1b           	sta IOB_DEVICE
   562  ae7f a51a               	lda io_blk
   563  ae81 8f93fc1b           	sta IOB_BLOCK
   564  ae85 a51b               	lda io_blk+1
   565  ae87 8f94fc1b           	sta IOB_BLOCK+1
   566  ae8b a51c               	lda io_buf
   567  ae8d 8f95fc1b           	sta IOB_ADDRESS
   568  ae91 a51d               	lda io_buf+1
   569  ae93 8f96fc1b           	sta IOB_ADDRESS+1
   570  ae97 a51e               	lda io_buf+2
   571  ae99 8f97fc1b           	sta IOB_ADDRESS+2
   572  ae9d a900               	lda #0
   573  ae9f 8f98fc1b           	sta IOB_ADDRESS+3
   574  aea3 60                 	rts
   575                          	!zone blkread
   576                          blkread
   577  aea4 e220               	+A8
   578  aea6 2079ae             	jsr blkset
   579  aea9 8f90fc1b           	sta IOB_READ
   580  aead 8009               	bra blkerr
   581                          	!zone blkwrite
   582                          blkwrite
   583  aeaf e220               	+A8
   584  aeb1 2079ae             	jsr blkset
   585  aeb4 8f91fc1b           	sta IOB_WRITE
   586                          	!zone blkerr
   587                          blkerr
   588  aeb8 af99fc1b           	lda IOB_ERROR
   589  aebc f00e               	beq ++
   590  aebe c9e9               	cmp #$e9
   591  aec0 d004               	bne +
   592  aec2 a928               	lda #$28
   593  aec4 8006               	bra ++
   594  aec6 c9ea               +	cmp #$ea
   595  aec8 d002               	bne ++
   596  aeca a927               	lda #$27
   597  aecc c220               ++	+A16
   598  aece 29ff00             	and #$00ff
   599  aed1 60                 	rts
   600                          
   601                          	!zone rdb
   602  aed2 20a4ae             rdb	jsr blkread
   603  aed5 f0034c07ad         	+THROWNZ
   604  aeda 60                 	rts
   605                          	!zone wrb
   606  aedb 20afae             wrb	jsr blkwrite
   607  aede f0034c07ad         	+THROWNZ
   608  aee3 60                 	rts
   609                          
   610                          	!zone bufblk
   611                          bufblk				; io_blk = A, io_buf = BLK
   612  aee4 a20013             	ldx #BLK
   613                          	!zone bufx
   614  aee7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   615  aee9 861c               	stx io_buf
   616  aeeb 641e               	stz io_buf+2
   617  aeed 60                 	rts
   618                          
   619                          	!zone rd_blk
   620  aeee 20e4ae             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   621  aef1 80df               	bra rdb
   622                          	!zone wr_blk
   623  aef3 20e4ae             wr_blk	jsr bufblk
   624  aef6 80e3               	bra wrb
   625                          	!zone rd_blk2
   626  aef8 a20015             rd_blk2	ldx #BLK2
   627  aefb 20e7ae             	jsr bufx
   628  aefe 80d2               	bra rdb
   629                          	!zone wr_blk2
   630  af00 a20015             wr_blk2	ldx #BLK2
   631  af03 20e7ae             	jsr bufx
   632  af06 80d3               	bra wrb
   633                          	!zone rd_vblk
   634  af08 a20017             rd_vblk	ldx #VBLK
   635  af0b 20e7ae             	jsr bufx
   636  af0e 80c2               	bra rdb
   637                          	!zone rd_blk_nt
   638                          rd_blk_nt			; (A = the error, not thrown)
   639  af10 20e4ae             	jsr bufblk
   640  af13 4ca4ae             	jmp blkread
   641                          
   642                          ; ---------------------------------------------------------------- paths
   643                          
   644                          	!zone goodname
   645                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   646                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   647                          	!rs
   648  af16 a560               	lda name
   649  af18 f029               	beq .no
   650  af1a c910               	cmp #16
   651  af1c b025               	bcs .no
   652  af1e a201               	ldx #1
   653  af20 b560               .l	lda name,x
   654  af22 c941               	cmp #'A'
   655  af24 9004               	bcc .nl
   656  af26 c95b               	cmp #'Z'+1
   657  af28 9010               	bcc .next
   658  af2a e001               .nl	cpx #1
   659  af2c f015               	beq .no
   660  af2e c92e               	cmp #'.'
   661  af30 f008               	beq .next
   662  af32 c930               	cmp #'0'
   663  af34 900d               	bcc .no
   664  af36 c93a               	cmp #'9'+1
   665  af38 b009               	bcs .no
   666  af3a e460               .next	cpx name
   667  af3c f003               	beq .yes
   668  af3e e8                 	inx
   669  af3f 80df               	bra .l
   670  af41 38                 .yes	sec
   671  af42 60                 	rts
   672  af43 18                 .no	clc
   673  af44 60                 	rts
   674                          	!al
   675                          	!rl
   676                          
   677                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   678                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   679                          	!zone fullpath
   680                          fullpath
   681  af45 e230               	+AXY8
   682  af47 a710               	lda [pp]
   683  af49 f004               	beq .bad1
   684  af4b c941               	cmp #65
   685  af4d 9003               	bcc +
   686  af4f 4ce1af             .bad1	jmp .bad
   687  af52 8534               +	sta t0			; n
   688  af54 a200               	ldx #0			; len
   689  af56 a001               	ldy #1
   690  af58 b710               	lda [pp],y
   691  af5a c92f               	cmp #'/'
   692  af5c f014               	beq .copy
   693  af5e ae001a             	ldx PREFIX
   694  af61 f07e               	beq .bad
   695  af63 a000               	ldy #0
   696  af65 b9011a             -	lda PREFIX+1,y
   697  af68 99451a             	sta PATH+1,y
   698  af6b c8                 	iny
   699  af6c ca                 	dex
   700  af6d d0f6               	bne -
   701  af6f ae001a             	ldx PREFIX
   702  af72 8a                 .copy	txa
   703  af73 18                 	clc
   704  af74 6534               	adc t0
   705  af76 c941               	cmp #65
   706  af78 b067               	bcs .bad
   707  af7a a001               	ldy #1
   708  af7c b710               -	lda [pp],y
   709  af7e 297f               	and #$7f
   710  af80 c961               	cmp #'a'
   711  af82 9006               	bcc +
   712  af84 c97b               	cmp #'z'+1
   713  af86 b002               	bcs +
   714  af88 e91f               	sbc #$1f		; (carry clear: - $20)
   715  af8a e8                 +	inx
   716  af8b 9d441a             	sta PATH,x
   717  af8e 98                 	tya
   718  af8f c8                 	iny
   719  af90 c534               	cmp t0
   720  af92 d0e8               	bne -
   721  af94 e002               	cpx #2			; a final / is allowed
   722  af96 9008               	bcc +
   723  af98 bd441a             	lda PATH,x
   724  af9b c92f               	cmp #'/'
   725  af9d d001               	bne +
   726  af9f ca                 	dex
   727  afa0 8e441a             +	stx PATH
   728                          	; check the names: /NAME/NAME...
   729  afa3 a201               	ldx #1
   730  afa5 8a                 .name	txa
   731  afa6 cd441a             	cmp PATH
   732  afa9 f002               	beq +
   733  afab b031               	bcs .ok
   734  afad bd441a             +	lda PATH,x
   735  afb0 c92f               	cmp #'/'
   736  afb2 d02d               	bne .bad
   737  afb4 e8                 	inx
   738  afb5 a000               	ldy #0
   739  afb7 8a                 .ch	txa
   740  afb8 cd441a             	cmp PATH
   741  afbb f002               	beq +
   742  afbd b012               	bcs .end
   743  afbf bd441a             +	lda PATH,x
   744  afc2 c92f               	cmp #'/'
   745  afc4 f00b               	beq .end
   746  afc6 c00f               	cpy #15
   747  afc8 f017               	beq .bad
   748  afca c8                 	iny
   749  afcb 996011             	sta DPB+name,y
   750  afce e8                 	inx
   751  afcf 80e6               	bra .ch
   752  afd1 8460               .end	sty name
   753  afd3 8636               	stx t1
   754  afd5 2016af             	jsr goodname
   755  afd8 9007               	bcc .bad
   756  afda a636               	ldx t1
   757  afdc 80c7               	bra .name
   758  afde c230               .ok	+AXY16
   759  afe0 60                 	rts
   760  afe1 c230               .bad	+AXY16
   761  afe3 a94000             	lda #$40
   762  afe6 4c07ad             	jmp throw
   763                          
   764                          	!zone nextname
   765                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   766                          	!as			; clear at the end. 8 bit A, X, Y
   767                          	!rs
   768  afe9 a624               	ldx pos
   769  afeb 8a                 	txa
   770  afec cd441a             	cmp PATH
   771  afef f002               	beq +
   772  aff1 b01f               	bcs .none
   773  aff3 e8                 +	inx
   774  aff4 a000               	ldy #0
   775  aff6 8a                 .l	txa
   776  aff7 cd441a             	cmp PATH
   777  affa f002               	beq +
   778  affc b00e               	bcs .end
   779  affe bd441a             +	lda PATH,x
   780  b001 c92f               	cmp #'/'
   781  b003 f007               	beq .end
   782  b005 c8                 	iny
   783  b006 996011             	sta DPB+name,y
   784  b009 e8                 	inx
   785  b00a 80ea               	bra .l
   786  b00c 8460               .end	sty name
   787  b00e 8624               	stx pos
   788  b010 38                 	sec
   789  b011 60                 	rts
   790  b012 18                 .none	clc
   791  b013 60                 	rts
   792                          	!al
   793                          	!rl
   794                          
   795                          	!zone nextname16
   796                          nextname16			; nextname from 16 bit code (carry as it says)
   797  b014 e230               	+AXY8
   798  b016 20e9af             	jsr nextname
   799  b019 c230               	+AXY16
   800  b01b 60                 	rts
   801                          
   802                          	!zone isvolhdr
   803                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   804  b01c 8522               	sta ep
   805  b01e b222               	lda (ep)		; no previous block
   806  b020 d02e               	bne .no
   807  b022 a522               	lda ep
   808  b024 18                 	clc
   809  b025 690400             	adc #4
   810  b028 8522               	sta ep
   811  b02a e220               	+A8
   812  b02c b222               	lda (ep)
   813  b02e 29f0               	and #$f0
   814  b030 c9f0               	cmp #$f0
   815  b032 d01a               	bne .no8
   816  b034 b222               	lda (ep)
   817  b036 290f               	and #$0f
   818  b038 f014               	beq .no8
   819  b03a a01f00             	ldy #$1f
   820  b03d b122               	lda (ep),y
   821  b03f c927               	cmp #$27
   822  b041 d00b               	bne .no8
   823  b043 c8                 	iny
   824  b044 b122               	lda (ep),y
   825  b046 c90d               	cmp #$0d
   826  b048 d004               	bne .no8
   827  b04a c220               	+A16
   828  b04c 38                 	sec
   829  b04d 60                 	rts
   830  b04e c220               .no8	+A16
   831  b050 18                 .no	clc
   832  b051 60                 	rts
   833                          
   834                          	!zone samename
   835                          samename			; Z set if the entry at ep has the counted name name
   836  b052 e230               	+AXY8
   837  b054 b222               	lda (ep)
   838  b056 290f               	and #$0f
   839  b058 c560               	cmp name
   840  b05a d010               	bne .out
   841  b05c aa                 	tax
   842  b05d f00d               	beq .out
   843  b05f a001               	ldy #1
   844  b061 b122               -	lda (ep),y
   845  b063 d96011             	cmp DPB+name,y
   846  b066 d004               	bne .out
   847  b068 c8                 	iny
   848  b069 ca                 	dex
   849  b06a d0f5               	bne -
   850  b06c c230               .out	+AXY16			; (Z kept)
   851  b06e 60                 	rts
   852                          
   853                          	!zone findvol
   854                          findvol				; the device with the volume called name: carry set, A = it
   855  b06f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   856  b071 a53c               -	lda t4
   857  b073 8518               	sta io_dev
   858  b075 a90200             	lda #2
   859  b078 2010af             	jsr rd_blk_nt
   860  b07b d016               	bne .next
   861  b07d a90013             	lda #BLK
   862  b080 201cb0             	jsr isvolhdr
   863  b083 900e               	bcc .next
   864  b085 a90013             	lda #BLK
   865  b088 a20100             	ldx #1
   866  b08b 2098ad             	jsr setep
   867  b08e 2052b0             	jsr samename
   868  b091 f00b               	beq .found
   869  b093 e63c               .next	inc t4
   870  b095 a53c               	lda t4
   871  b097 c91000             	cmp #16
   872  b09a d0d5               	bne -
   873  b09c 18                 	clc
   874  b09d 60                 	rts
   875  b09e a53c               .found	lda t4
   876  b0a0 38                 	sec
   877  b0a1 60                 	rts
   878                          
   879                          	!zone name2rname
   880                          name2rname
   881  b0a2 a20e00             	ldx #14
   882  b0a5 b560               -	lda name,x
   883  b0a7 9570               	sta rname,x
   884  b0a9 ca                 	dex
   885  b0aa ca                 	dex
   886  b0ab 10f8               	bpl -
   887  b0ad 60                 	rts
   888                          
   889                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   890                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   891                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   892                          ; E_VOLNF ($45). Block errors are thrown
   893                          	!zone dirok
   894                          dirok				; throws E_BADBLK ($5A) unless block A can be in a directory's
   895  b0ae c90200             	cmp #2			; chain: not a boot block, not past the end, not the bitmap
   896  b0b1 9015               	bcc .bad		; (vb_bm, vb_total: volinfo). keeps A
   897  b0b3 c528               	cmp vb_total
   898  b0b5 b011               	bcs .bad
   899  b0b7 48                 	pha
   900  b0b8 201bb2             	jsr nbitmap
   901  b0bb 853e               	sta t5
   902  b0bd a301               	lda 1,s
   903  b0bf 38                 	sec
   904  b0c0 e526               	sbc vb_bm
   905  b0c2 c53e               	cmp t5
   906  b0c4 68                 	pla			; (the carry stays)
   907  b0c5 9001               	bcc .bad
   908  b0c7 60                 	rts
   909  b0c8 a95a00             .bad	lda #$5a
   910  b0cb 4c07ad             	jmp throw
   911                          
   912                          	!zone dirread
   913                          dirread				; read block A of a directory's chain, which comes after block X
   914  b0ce 863c               	stx t4			; (0: the key block), into BLK. Throws E_BADBLK ($5A) for a
   915  b0d0 20aeb0             	jsr dirok		; damaged chain: a block that can't be a directory's, or one
   916  b0d3 20eeae             	jsr rd_blk		; whose previous pointer isn't X (so a loop is caught at once)
   917  b0d6 ad0013             	lda BLK
   918  b0d9 c53c               	cmp t4
   919  b0db d001               	bne .bad
   920  b0dd 60                 	rts
   921  b0de a95a00             .bad	lda #$5a
   922  b0e1 4c07ad             	jmp throw
   923                          
   924                          	!zone lookup
   925                          lookup
   926  b0e4 642a               	stz r_dev
   927  b0e6 642c               	stz r_isvol
   928  b0e8 642e               	stz r_dirkey
   929  b0ea 6430               	stz r_block
   930  b0ec 6432               	stz r_entno
   931  b0ee e230               	+AXY8
   932  b0f0 a901               	lda #1
   933  b0f2 8524               	sta pos
   934  b0f4 20e9af             	jsr nextname
   935  b0f7 c230               	+AXY16
   936  b0f9 206fb0             	jsr findvol
   937  b0fc b004               	bcs +
   938  b0fe a94500             	lda #$45
   939  b101 60                 	rts
   940  b102 852a               +	sta r_dev
   941  b104 8518               	sta io_dev
   942  b106 20fcb1             	jsr volinfo		; (vb_bm, vb_total: for the directory chains)
   943  b109 a90200             	lda #2
   944  b10c 852e               	sta r_dirkey
   945  b10e 20a2b0             	jsr name2rname
   946  b111 2014b0             	jsr nextname16
   947  b114 b012               	bcs .loop
   948  b116 e62c               	inc r_isvol
   949  b118 a90013             	lda #BLK
   950  b11b a20100             	ldx #1
   951  b11e 2098ad             	jsr setep
   952  b121 20a7ad             	jsr copyent
   953  b124 a90000             	lda #0
   954  b127 60                 	rts
   955  b128 20a2b0             .loop	jsr name2rname
   956  b12b 64ac               	stz w4			; the previous block
   957  b12d a52e               	lda r_dirkey		; search the directory r_dirkey for name
   958  b12f 85a4               	sta w0			; b
   959  b131 a90200             	lda #2
   960  b134 85a6               	sta w1			; e
   961  b136 64a8               	stz w2			; found
   962  b138 6430               	stz r_block
   963  b13a a5a4               .blk	lda w0
   964  b13c f051               	beq .after
   965  b13e a6ac               	ldx w4
   966  b140 20ceb0             	jsr dirread
   967  b143 a5a6               .ent	lda w1
   968  b145 c90e00             	cmp #14
   969  b148 b035               	bcs .nextblk
   970  b14a a90013             	lda #BLK
   971  b14d a6a6               	ldx w1
   972  b14f 2098ad             	jsr setep
   973  b152 b222               	lda (ep)
   974  b154 29f000             	and #$00f0
   975  b157 d00e               	bne .used
   976  b159 a530               	lda r_block		; a deleted entry: the first free slot
   977  b15b d01e               	bne .cont
   978  b15d a5a4               	lda w0
   979  b15f 8530               	sta r_block
   980  b161 a5a6               	lda w1
   981  b163 8532               	sta r_entno
   982  b165 8014               	bra .cont
   983  b167 2052b0             .used	jsr samename
   984  b16a d00f               	bne .cont
   985  b16c a5a4               	lda w0
   986  b16e 8530               	sta r_block
   987  b170 a5a6               	lda w1
   988  b172 8532               	sta r_entno
   989  b174 20a7ad             	jsr copyent
   990  b177 e6a8               	inc w2
   991  b179 8014               	bra .after
   992  b17b e6a6               .cont	inc w1
   993  b17d 80c4               	bra .ent
   994                          .nextblk
   995  b17f a5a4               	lda w0
   996  b181 85ac               	sta w4
   997  b183 ad0213             	lda BLK+2
   998  b186 85a4               	sta w0
   999  b188 a90100             	lda #1
  1000  b18b 85a6               	sta w1
  1001  b18d 80ab               	bra .blk
  1002  b18f 2014b0             .after	jsr nextname16
  1003  b192 a90000             	lda #0
  1004  b195 2a                 	rol
  1005  b196 85aa               	sta w3			; more
  1006  b198 a5a8               	lda w2
  1007  b19a d00c               	bne .found
  1008  b19c a5aa               	lda w3
  1009  b19e f004               	beq +
  1010  b1a0 a94400             	lda #$44
  1011  b1a3 60                 	rts
  1012  b1a4 a94600             +	lda #$46
  1013  b1a7 60                 	rts
  1014  b1a8 a5aa               .found	lda w3
  1015  b1aa d001               	bne +
  1016  b1ac 60                 	rts			; (A = 0)
  1017  b1ad adcc1a             +	lda ENT			; a file in the middle of the path?
  1018  b1b0 29f000             	and #$00f0
  1019  b1b3 c9d000             	cmp #$00d0
  1020  b1b6 f004               	beq +
  1021  b1b8 a94400             	lda #$44
  1022  b1bb 60                 	rts
  1023  b1bc addd1a             +	lda ENT+$11
  1024  b1bf 852e               	sta r_dirkey
  1025  b1c1 4c28b1             	jmp .loop
  1026                          
  1027                          	!zone isopen
  1028                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
  1029  b1c4 a20000             	ldx #0
  1030  b1c7 bd0019             .l	lda FCBT+F_USED,x
  1031  b1ca 29ff00             	and #$00ff
  1032  b1cd f021               	beq .next
  1033  b1cf bd0119             	lda FCBT+F_DEV,x
  1034  b1d2 29ff00             	and #$00ff
  1035  b1d5 c52a               	cmp r_dev
  1036  b1d7 d017               	bne .next
  1037  b1d9 bd0c19             	lda FCBT+F_DIRBLK,x
  1038  b1dc c530               	cmp r_block
  1039  b1de d010               	bne .next
  1040  b1e0 bd0719             	lda FCBT+F_ENTNO,x
  1041  b1e3 29ff00             	and #$00ff
  1042  b1e6 c532               	cmp r_entno
  1043  b1e8 d006               	bne .next
  1044  b1ea a95000             	lda #$50
  1045  b1ed 4c07ad             	jmp throw
  1046  b1f0 8a                 .next	txa
  1047  b1f1 18                 	clc
  1048  b1f2 692000             	adc #32
  1049  b1f5 aa                 	tax
  1050  b1f6 e00001             	cpx #256
  1051  b1f9 d0cc               	bne .l
  1052  b1fb 60                 	rts
  1053                          
  1054                          ; ---------------------------------------------------------------- the bitmap
  1055                          
  1056                          	!zone volinfo
  1057                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1058  b1fc a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1059  b1ff 2008af             	jsr rd_vblk
  1060  b202 a90017             	lda #VBLK
  1061  b205 201cb0             	jsr isvolhdr
  1062  b208 b006               	bcs +
  1063  b20a a95200             	lda #$52
  1064  b20d 4c07ad             	jmp throw
  1065  b210 ad2717             +	lda VBLK+4+$23
  1066  b213 8526               	sta vb_bm
  1067  b215 ad2917             	lda VBLK+4+$25
  1068  b218 8528               	sta vb_total
  1069  b21a 60                 	rts
  1070                          
  1071                          	!zone nbitmap
  1072                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1073  b21b a528               	lda vb_total
  1074  b21d 18                 	clc
  1075  b21e 69ff0f             	adc #$0fff
  1076  b221 6a                 	ror
  1077  b222 4a                 	lsr
  1078  b223 4a                 	lsr
  1079  b224 4a                 	lsr
  1080  b225 4a                 	lsr
  1081  b226 4a                 	lsr
  1082  b227 4a                 	lsr
  1083  b228 4a                 	lsr
  1084  b229 4a                 	lsr
  1085  b22a 4a                 	lsr
  1086  b22b 4a                 	lsr
  1087  b22c 4a                 	lsr
  1088  b22d 60                 	rts
  1089                          
  1090                          	!zone alloc
  1091                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1092  b22e 20fcb1             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1093  b231 201bb2             	jsr nbitmap
  1094  b234 853a               	sta t3
  1095  b236 643c               	stz t4			; k: the bitmap block
  1096  b238 a53c               .k	lda t4
  1097  b23a c53a               	cmp t3
  1098  b23c b074               	bcs .full
  1099  b23e 18                 	clc
  1100  b23f 6526               	adc vb_bm
  1101  b241 20f8ae             	jsr rd_blk2
  1102  b244 a00000             	ldy #0
  1103  b247 b90015             .i	lda BLK2,y
  1104  b24a 29ff00             	and #$00ff
  1105  b24d d00a               	bne .found
  1106  b24f c8                 	iny
  1107  b250 c00002             	cpy #512
  1108  b253 d0f2               	bne .i
  1109  b255 e63c               	inc t4
  1110  b257 80df               	bra .k
  1111  b259 a20000             .found	ldx #0			; the first free block in this byte
  1112  b25c e220               	+A8
  1113  b25e 0a                 -	asl
  1114  b25f b003               	bcs +
  1115  b261 e8                 	inx
  1116  b262 80fa               	bra -
  1117  b264 c220               +	+A16
  1118  b266 8636               	stx t1
  1119  b268 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1120  b26a eb                 	xba
  1121  b26b 2900ff             	and #$ff00
  1122  b26e 0a                 	asl
  1123  b26f 0a                 	asl
  1124  b270 0a                 	asl
  1125  b271 0a                 	asl
  1126  b272 8538               	sta t2
  1127  b274 98                 	tya
  1128  b275 0a                 	asl
  1129  b276 0a                 	asl
  1130  b277 0a                 	asl
  1131  b278 18                 	clc
  1132  b279 6538               	adc t2
  1133  b27b 6536               	adc t1
  1134  b27d 8538               	sta t2
  1135  b27f c528               	cmp vb_total
  1136  b281 b035               	bcs .bad		; a free bit past the end: a damaged bitmap
  1137  b283 c90600             	cmp #6			; (or for a boot, volume directory or bitmap block)
  1138  b286 9030               	bcc .bad
  1139  b288 38                 	sec
  1140  b289 e526               	sbc vb_bm
  1141  b28b c53a               	cmp t3
  1142  b28d 9029               	bcc .bad
  1143  b28f e220               	+A8
  1144  b291 bf90ad1d           	lda CBL+bitmask,x
  1145  b295 49ff               	eor #$ff
  1146  b297 390015             	and BLK2,y
  1147  b29a 990015             	sta BLK2,y
  1148  b29d c220               	+A16
  1149  b29f a53c               	lda t4
  1150  b2a1 18                 	clc
  1151  b2a2 6526               	adc vb_bm
  1152  b2a4 2000af             	jsr wr_blk2
  1153  b2a7 2006ae             	jsr zblk2
  1154  b2aa a538               	lda t2
  1155  b2ac 2000af             	jsr wr_blk2
  1156  b2af a538               	lda t2
  1157  b2b1 60                 	rts
  1158  b2b2 a94800             .full	lda #$48
  1159  b2b5 4c07ad             	jmp throw
  1160  b2b8 a95a00             .bad	lda #$5a
  1161  b2bb 4c07ad             	jmp throw
  1162                          
  1163                          	!zone release
  1164                          release				; free block A of io_dev (0 is ignored: a sparse pointer).
  1165  b2be c90000             	cmp #0			; E_BADBLK ($5A, a damaged volume) for a block past the end, a
  1166  b2c1 d001               	bne +			; boot or volume directory block (0-5) or a bitmap block
  1167  b2c3 60                 	rts
  1168  b2c4 8538               +	sta t2
  1169  b2c6 20fcb1             	jsr volinfo
  1170  b2c9 a538               	lda t2
  1171  b2cb c528               	cmp vb_total
  1172  b2cd b047               	bcs .bad
  1173  b2cf c90600             	cmp #6
  1174  b2d2 9042               	bcc .bad
  1175  b2d4 201bb2             	jsr nbitmap
  1176  b2d7 853a               	sta t3
  1177  b2d9 a538               	lda t2
  1178  b2db 38                 	sec
  1179  b2dc e526               	sbc vb_bm
  1180  b2de c53a               	cmp t3
  1181  b2e0 9034               	bcc .bad
  1182  b2e2 a538               	lda t2
  1183  b2e4 eb                 	xba
  1184  b2e5 29ff00             	and #$00ff
  1185  b2e8 4a                 	lsr
  1186  b2e9 4a                 	lsr
  1187  b2ea 4a                 	lsr
  1188  b2eb 4a                 	lsr
  1189  b2ec 18                 	clc
  1190  b2ed 6526               	adc vb_bm
  1191  b2ef 853a               	sta t3
  1192  b2f1 20f8ae             	jsr rd_blk2
  1193  b2f4 a538               	lda t2
  1194  b2f6 29ff0f             	and #$0fff
  1195  b2f9 4a                 	lsr
  1196  b2fa 4a                 	lsr
  1197  b2fb 4a                 	lsr
  1198  b2fc a8                 	tay
  1199  b2fd a538               	lda t2
  1200  b2ff 290700             	and #$0007
  1201  b302 aa                 	tax
  1202  b303 e220               	+A8
  1203  b305 bf90ad1d           	lda CBL+bitmask,x
  1204  b309 190015             	ora BLK2,y
  1205  b30c 990015             	sta BLK2,y
  1206  b30f c220               	+A16
  1207  b311 a53a               	lda t3
  1208  b313 4c00af             	jmp wr_blk2
  1209  b316 a95a00             .bad	lda #$5a
  1210  b319 4c07ad             	jmp throw
  1211                          
  1212                          	!zone freecount
  1213                          freecount			; A = the number of free blocks on io_dev
  1214  b31c 20fcb1             	jsr volinfo
  1215  b31f 6436               	stz t1			; n
  1216  b321 a528               	lda vb_total
  1217  b323 853c               	sta t4			; the blocks left to look at
  1218  b325 f058               	beq .done
  1219  b327 643a               	stz t3			; k
  1220  b329 a53a               .k	lda t3
  1221  b32b 18                 	clc
  1222  b32c 6526               	adc vb_bm
  1223  b32e 20f8ae             	jsr rd_blk2
  1224  b331 a00000             	ldy #0
  1225  b334 b90015             .byte	lda BLK2,y
  1226  b337 29ff00             	and #$00ff
  1227  b33a 8538               	sta t2
  1228  b33c a53c               	lda t4			; a whole byte?
  1229  b33e c90800             	cmp #8
  1230  b341 901d               	bcc .bits
  1231  b343 a538               	lda t2
  1232  b345 f00d               	beq .none
  1233  b347 c9ff00             	cmp #$00ff
  1234  b34a d014               	bne .bits
  1235  b34c a536               	lda t1
  1236  b34e 18                 	clc
  1237  b34f 690800             	adc #8
  1238  b352 8536               	sta t1
  1239  b354 a53c               .none	lda t4
  1240  b356 38                 	sec
  1241  b357 e90800             	sbc #8
  1242  b35a 853c               	sta t4
  1243  b35c f021               	beq .done
  1244  b35e 8015               	bra .nextbyte
  1245  b360 a20800             .bits	ldx #8
  1246  b363 0638               .bit	asl t2
  1247  b365 a538               	lda t2
  1248  b367 890001             	bit #$0100
  1249  b36a f002               	beq +
  1250  b36c e636               	inc t1
  1251  b36e c63c               +	dec t4
  1252  b370 f00d               	beq .done
  1253  b372 ca                 	dex
  1254  b373 d0ee               	bne .bit
  1255                          .nextbyte
  1256  b375 c8                 	iny
  1257  b376 c00002             	cpy #512
  1258  b379 d0b9               	bne .byte
  1259  b37b e63a               	inc t3
  1260  b37d 80aa               	bra .k
  1261  b37f a536               .done	lda t1
  1262  b381 60                 	rts
  1263                          
  1264                          ; ---------------------------------------------------------------- directories
  1265                          
  1266                          	!zone dircount
  1267                          dircount			; the file count in the header of directory A (key block) += X
  1268  b382 85ae               	sta w5			; (reads the key block into BLK)
  1269  b384 86b0               	stx w6
  1270  b386 20eeae             	jsr rd_blk
  1271  b389 ad2513             	lda BLK+4+$21
  1272  b38c 18                 	clc
  1273  b38d 65b0               	adc w6
  1274  b38f 8d2513             	sta BLK+4+$21
  1275  b392 a5ae               	lda w5
  1276  b394 4cf3ae             	jmp wr_blk
  1277                          
  1278                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1279                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1280                          	!zone freeslot
  1281                          freeslot
  1282  b397 a530               	lda r_block
  1283  b399 f001               	beq +
  1284  b39b 60                 	rts
  1285  b39c a52e               +	lda r_dirkey
  1286  b39e c90200             	cmp #2
  1287  b3a1 d006               	bne +
  1288  b3a3 a94900             	lda #$49
  1289  b3a6 4c07ad             	jmp throw
  1290  b3a9 85a4               +	sta w0			; its last block
  1291  b3ab 20fcb1             	jsr volinfo
  1292  b3ae 64ac               	stz w4			; (the previous one)
  1293  b3b0 a5a4               -	lda w0
  1294  b3b2 a6ac               	ldx w4
  1295  b3b4 20ceb0             	jsr dirread
  1296  b3b7 ad0213             	lda BLK+2
  1297  b3ba f008               	beq +
  1298  b3bc a6a4               	ldx w0
  1299  b3be 86ac               	stx w4
  1300  b3c0 85a4               	sta w0
  1301  b3c2 80ec               	bra -
  1302  b3c4 202eb2             +	jsr alloc
  1303  b3c7 85a6               	sta w1			; nb
  1304  b3c9 a5a4               	lda w0
  1305  b3cb 20eeae             	jsr rd_blk
  1306  b3ce a5a6               	lda w1
  1307  b3d0 8d0213             	sta BLK+2
  1308  b3d3 a5a4               	lda w0
  1309  b3d5 20f3ae             	jsr wr_blk
  1310  b3d8 20fbad             	jsr zblk
  1311  b3db a5a4               	lda w0
  1312  b3dd 8d0013             	sta BLK
  1313  b3e0 a5a6               	lda w1
  1314  b3e2 20f3ae             	jsr wr_blk
  1315  b3e5 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1316  b3e7 20eeae             	jsr rd_blk		; where)
  1317  b3ea ad2713             	lda BLK+4+$23
  1318  b3ed 85a8               	sta w2			; pblock
  1319  b3ef ad2913             	lda BLK+4+$25
  1320  b3f2 29ff00             	and #$00ff
  1321  b3f5 85aa               	sta w3			; pent
  1322  b3f7 a5a8               	lda w2			; (where the header says its entry is: damaged if that
  1323  b3f9 20aeb0             	jsr dirok		; can't be)
  1324  b3fc a5aa               	lda w3
  1325  b3fe f034               	beq .bad
  1326  b400 c90e00             	cmp #14
  1327  b403 b02f               	bcs .bad
  1328  b405 a5a8               	lda w2
  1329  b407 20eeae             	jsr rd_blk
  1330  b40a a90013             	lda #BLK
  1331  b40d a6aa               	ldx w3
  1332  b40f 2098ad             	jsr setep
  1333  b412 a01300             	ldy #$13
  1334  b415 b122               	lda (ep),y
  1335  b417 1a                 	inc
  1336  b418 9122               	sta (ep),y
  1337  b41a a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1338  b41d b122               	lda (ep),y
  1339  b41f 18                 	clc
  1340  b420 690200             	adc #2
  1341  b423 9122               	sta (ep),y
  1342  b425 a5a8               	lda w2
  1343  b427 20f3ae             	jsr wr_blk
  1344  b42a a5a6               	lda w1
  1345  b42c 8530               	sta r_block
  1346  b42e a90100             	lda #1
  1347  b431 8532               	sta r_entno
  1348  b433 60                 	rts
  1349  b434 a95a00             .bad	lda #$5a
  1350  b437 4c07ad             	jmp throw
  1351                          
  1352                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1353                          
  1354                          	!zone c_create
  1355                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1356  b43a a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1357  b43d a21000             	ldx #pp
  1358  b440 2068ad             	jsr getptr
  1359  b443 2045af             	jsr fullpath
  1360  b446 20e4b0             	jsr lookup
  1361  b449 d004               	bne +
  1362  b44b a94700             	lda #$47		; (the volume itself too)
  1363  b44e 60                 	rts
  1364  b44f c94600             +	cmp #$46
  1365  b452 f001               	beq +
  1366  b454 60                 	rts
  1367  b455 a00800             +	ldy #8
  1368  b458 b70c               	lda [parm],y
  1369  b45a 29ff00             	and #$00ff
  1370  b45d 85b8               	sta v0			; storage type
  1371  b45f c90100             	cmp #$01
  1372  b462 f009               	beq +
  1373  b464 c90d00             	cmp #$0d
  1374  b467 f004               	beq +
  1375  b469 a94b00             	lda #$4b
  1376  b46c 60                 	rts
  1377  b46d 2097b3             +	jsr freeslot
  1378  b470 202eb2             	jsr alloc
  1379  b473 85ba               	sta v1			; key
  1380  b475 a00900             	ldy #9
  1381  b478 b70c               	lda [parm],y
  1382  b47a f00b               	beq .now
  1383  b47c 85a0               	sta when
  1384  b47e a00b00             	ldy #11
  1385  b481 b70c               	lda [parm],y
  1386  b483 85a2               	sta when+2
  1387  b485 8003               	bra +
  1388  b487 2038ae             .now	jsr stamp
  1389  b48a a5b8               +	lda v0
  1390  b48c c90d00             	cmp #$0d
  1391  b48f d052               	bne .entry
  1392  b491 20fbad             	jsr zblk		; the new directory's key block: its header
  1393  b494 a90013             	lda #BLK
  1394  b497 a20100             	ldx #1
  1395  b49a 2098ad             	jsr setep
  1396  b49d a01800             	ldy #$18
  1397  b4a0 20f0ad             	jsr putwhen
  1398  b4a3 a530               	lda r_block
  1399  b4a5 a02300             	ldy #$23
  1400  b4a8 9122               	sta (ep),y
  1401  b4aa e220               	+A8
  1402  b4ac a570               	lda rname
  1403  b4ae 09e0               	ora #$e0
  1404  b4b0 9222               	sta (ep)
  1405  b4b2 a01000             	ldy #$10
  1406  b4b5 a975               	lda #$75
  1407  b4b7 9122               	sta (ep),y
  1408  b4b9 a01e00             	ldy #$1e
  1409  b4bc a9c3               	lda #$c3
  1410  b4be 9122               	sta (ep),y
  1411  b4c0 c8                 	iny
  1412  b4c1 a927               	lda #$27
  1413  b4c3 9122               	sta (ep),y
  1414  b4c5 c8                 	iny
  1415  b4c6 a90d               	lda #$0d
  1416  b4c8 9122               	sta (ep),y
  1417  b4ca a02500             	ldy #$25
  1418  b4cd a532               	lda r_entno
  1419  b4cf 9122               	sta (ep),y
  1420  b4d1 c8                 	iny
  1421  b4d2 a927               	lda #$27
  1422  b4d4 9122               	sta (ep),y
  1423  b4d6 c220               	+A16
  1424  b4d8 a27000             	ldx #rname
  1425  b4db 20d8ad             	jsr putname
  1426  b4de a5ba               	lda v1
  1427  b4e0 20f3ae             	jsr wr_blk
  1428  b4e3 a530               .entry	lda r_block		; the entry
  1429  b4e5 20eeae             	jsr rd_blk
  1430  b4e8 a90013             	lda #BLK
  1431  b4eb a632               	ldx r_entno
  1432  b4ed 2098ad             	jsr setep
  1433  b4f0 20baad             	jsr zent
  1434  b4f3 a27000             	ldx #rname
  1435  b4f6 20d8ad             	jsr putname
  1436  b4f9 e220               	+A8
  1437  b4fb a5b8               	lda v0
  1438  b4fd 0a                 	asl
  1439  b4fe 0a                 	asl
  1440  b4ff 0a                 	asl
  1441  b500 0a                 	asl
  1442  b501 0570               	ora rname
  1443  b503 9222               	sta (ep)
  1444  b505 a90f               	lda #$0f
  1445  b507 a6b8               	ldx v0
  1446  b509 e00d00             	cpx #$0d
  1447  b50c f005               	beq +
  1448  b50e a00500             	ldy #5
  1449  b511 b70c               	lda [parm],y
  1450  b513 a01000             +	ldy #$10
  1451  b516 9122               	sta (ep),y
  1452  b518 a00400             	ldy #4
  1453  b51b b70c               	lda [parm],y
  1454  b51d a01e00             	ldy #$1e
  1455  b520 9122               	sta (ep),y
  1456  b522 c220               	+A16
  1457  b524 a5ba               	lda v1
  1458  b526 a01100             	ldy #$11
  1459  b529 9122               	sta (ep),y
  1460  b52b a90100             	lda #1
  1461  b52e a01300             	ldy #$13
  1462  b531 9122               	sta (ep),y
  1463  b533 a90000             	lda #0
  1464  b536 a6b8               	ldx v0
  1465  b538 e00d00             	cpx #$0d
  1466  b53b d003               	bne +
  1467  b53d a90002             	lda #$0200
  1468  b540 a01500             +	ldy #$15
  1469  b543 9122               	sta (ep),y
  1470  b545 a01800             	ldy #$18
  1471  b548 20f0ad             	jsr putwhen
  1472  b54b a00600             	ldy #6
  1473  b54e b70c               	lda [parm],y
  1474  b550 a01f00             	ldy #$1f
  1475  b553 9122               	sta (ep),y
  1476  b555 a02100             	ldy #$21
  1477  b558 20f0ad             	jsr putwhen
  1478  b55b a52e               	lda r_dirkey
  1479  b55d a02500             	ldy #$25
  1480  b560 9122               	sta (ep),y
  1481  b562 a530               	lda r_block
  1482  b564 20f3ae             	jsr wr_blk
  1483  b567 a52e               	lda r_dirkey
  1484  b569 a20100             	ldx #1
  1485  b56c 2082b3             	jsr dircount
  1486  b56f a90000             	lda #0
  1487  b572 60                 	rts
  1488                          
  1489                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1490                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1491                          	!zone freefile
  1492                          freefile
  1493  b573 20fcb1             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  1494  b576 addd1a             	lda ENT+$11
  1495  b579 85a4               	sta w0			; key
  1496  b57b adcc1a             	lda ENT
  1497  b57e 29f000             	and #$00f0
  1498  b581 c9d000             	cmp #$00d0
  1499  b584 d01e               	bne .notdir
  1500  b586 64a8               	stz w2			; (the previous block)
  1501  b588 a5a4               .dir	lda w0
  1502  b58a d001               	bne +
  1503  b58c 60                 	rts
  1504  b58d a6a8               +	ldx w2
  1505  b58f 20ceb0             	jsr dirread
  1506  b592 ad0213             	lda BLK+2
  1507  b595 85a6               	sta w1
  1508  b597 a5a4               	lda w0
  1509  b599 85a8               	sta w2
  1510  b59b 20beb2             	jsr release
  1511  b59e a5a6               	lda w1
  1512  b5a0 85a4               	sta w0
  1513  b5a2 80e4               	bra .dir
  1514  b5a4 c91000             .notdir	cmp #$0010
  1515  b5a7 d005               	bne +
  1516  b5a9 a5a4               	lda w0
  1517  b5ab 4cbeb2             	jmp release
  1518  b5ae 85a8               +	sta w2			; storage type << 4
  1519  b5b0 a5a4               	lda w0
  1520  b5b2 c528               	cmp vb_total
  1521  b5b4 b06e               	bcs .bad
  1522  b5b6 64aa               	stz w3			; i
  1523  b5b8 a5a4               .i	lda w0
  1524  b5ba 85ac               	sta w4			; ib (a sapling: the key)
  1525  b5bc a5a8               	lda w2
  1526  b5be c93000             	cmp #$0030
  1527  b5c1 d020               	bne .have
  1528  b5c3 a5a4               	lda w0			; a tree: from the master index
  1529  b5c5 20eeae             	jsr rd_blk
  1530  b5c8 a6aa               	ldx w3
  1531  b5ca bd0013             	lda BLK,x
  1532  b5cd 29ff00             	and #$00ff
  1533  b5d0 85ac               	sta w4
  1534  b5d2 bd0014             	lda BLK+256,x
  1535  b5d5 29ff00             	and #$00ff
  1536  b5d8 eb                 	xba
  1537  b5d9 05ac               	ora w4
  1538  b5db 85ac               	sta w4
  1539  b5dd f02f               	beq .nexti
  1540  b5df c528               	cmp vb_total
  1541  b5e1 b041               	bcs .bad
  1542  b5e3 a5ac               .have	lda w4
  1543  b5e5 20eeae             	jsr rd_blk
  1544  b5e8 64ae               	stz w5			; j
  1545  b5ea a6ae               .j	ldx w5
  1546  b5ec bd0013             	lda BLK,x
  1547  b5ef 29ff00             	and #$00ff
  1548  b5f2 85b0               	sta w6
  1549  b5f4 bd0014             	lda BLK+256,x
  1550  b5f7 29ff00             	and #$00ff
  1551  b5fa eb                 	xba
  1552  b5fb 05b0               	ora w6
  1553  b5fd 20beb2             	jsr release
  1554  b600 e6ae               	inc w5
  1555  b602 a5ae               	lda w5
  1556  b604 c90001             	cmp #256
  1557  b607 d0e1               	bne .j
  1558  b609 a5ac               	lda w4
  1559  b60b 20beb2             	jsr release
  1560  b60e a5a8               .nexti	lda w2
  1561  b610 c93000             	cmp #$0030
  1562  b613 d00e               	bne .ret
  1563  b615 e6aa               	inc w3
  1564  b617 a5aa               	lda w3
  1565  b619 c98000             	cmp #128
  1566  b61c d09a               	bne .i
  1567  b61e a5a4               	lda w0
  1568  b620 4cbeb2             	jmp release
  1569  b623 60                 .ret	rts
  1570  b624 a95a00             .bad	lda #$5a
  1571  b627 4c07ad             	jmp throw
  1572                          
  1573                          	!zone c_destroy
  1574                          c_destroy			; $C1: +1 pathname
  1575  b62a a00100             	ldy #1
  1576  b62d a21000             	ldx #pp
  1577  b630 2068ad             	jsr getptr
  1578  b633 2045af             	jsr fullpath
  1579  b636 20e4b0             	jsr lookup
  1580  b639 f001               	beq +
  1581  b63b 60                 	rts
  1582  b63c a52c               +	lda r_isvol
  1583  b63e d021               	bne .acc
  1584  b640 adea1a             	lda ENT+$1e
  1585  b643 298000             	and #$0080
  1586  b646 f019               	beq .acc
  1587  b648 20c4b1             	jsr isopen
  1588  b64b adcc1a             	lda ENT
  1589  b64e 29f000             	and #$00f0
  1590  b651 c9d000             	cmp #$00d0
  1591  b654 d00f               	bne .file
  1592  b656 addd1a             	lda ENT+$11
  1593  b659 20eeae             	jsr rd_blk
  1594  b65c ad2513             	lda BLK+4+$21
  1595  b65f f012               	beq .free
  1596  b661 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1597  b664 60                 	rts
  1598  b665 c91000             .file	cmp #$0010
  1599  b668 9005               	bcc .bst
  1600  b66a c94000             	cmp #$0040
  1601  b66d 9004               	bcc .free
  1602  b66f a94b00             .bst	lda #$4b
  1603  b672 60                 	rts
  1604  b673 2073b5             .free	jsr freefile
  1605  b676 a530               	lda r_block
  1606  b678 20eeae             	jsr rd_blk
  1607  b67b a90013             	lda #BLK
  1608  b67e a632               	ldx r_entno
  1609  b680 2098ad             	jsr setep
  1610  b683 e220               	+A8
  1611  b685 a900               	lda #0
  1612  b687 9222               	sta (ep)
  1613  b689 c220               	+A16
  1614  b68b a530               	lda r_block
  1615  b68d 20f3ae             	jsr wr_blk
  1616  b690 a52e               	lda r_dirkey
  1617  b692 a2ffff             	ldx #$ffff
  1618  b695 2082b3             	jsr dircount
  1619  b698 a90000             	lda #0
  1620  b69b 60                 	rts
  1621                          
  1622                          	!zone c_rename
  1623                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1624  b69c a00100             	ldy #1
  1625  b69f a21000             	ldx #pp
  1626  b6a2 2068ad             	jsr getptr
  1627  b6a5 2045af             	jsr fullpath
  1628  b6a8 a24000             	ldx #64			; OLD = PATH
  1629  b6ab bd441a             -	lda PATH,x
  1630  b6ae 9d881a             	sta OLD,x
  1631  b6b1 ca                 	dex
  1632  b6b2 ca                 	dex
  1633  b6b3 10f6               	bpl -
  1634  b6b5 a00400             	ldy #4
  1635  b6b8 a21000             	ldx #pp
  1636  b6bb 2068ad             	jsr getptr
  1637  b6be 2045af             	jsr fullpath
  1638  b6c1 64b8               	stz v0
  1639  b6c3 64ba               	stz v1
  1640  b6c5 e230               	+AXY8			; the same directory: everything up to the last / must match
  1641  b6c7 ae881a             	ldx OLD
  1642  b6ca bd881a             -	lda OLD,x
  1643  b6cd c92f               	cmp #'/'
  1644  b6cf f003               	beq +
  1645  b6d1 ca                 	dex
  1646  b6d2 80f6               	bra -
  1647  b6d4 86b8               +	stx v0			; lo
  1648  b6d6 ae441a             	ldx PATH
  1649  b6d9 bd441a             -	lda PATH,x
  1650  b6dc c92f               	cmp #'/'
  1651  b6de f003               	beq +
  1652  b6e0 ca                 	dex
  1653  b6e1 80f6               	bra -
  1654  b6e3 86ba               +	stx v1			; ln
  1655  b6e5 e4b8               	cpx v0
  1656  b6e7 d028               	bne .bad8
  1657  b6e9 bd881a             -	lda OLD,x
  1658  b6ec dd441a             	cmp PATH,x
  1659  b6ef d020               	bne .bad8
  1660  b6f1 ca                 	dex
  1661  b6f2 d0f5               	bne -
  1662  b6f4 c230               	+AXY16
  1663  b6f6 20e4b0             	jsr lookup
  1664  b6f9 d004               	bne +
  1665  b6fb a94700             	lda #$47
  1666  b6fe 60                 	rts
  1667  b6ff c94600             +	cmp #$46
  1668  b702 f013               	beq .ok
  1669  b704 c94500             	cmp #$45
  1670  b707 d007               	bne .ret
  1671  b709 a6b8               	ldx v0
  1672  b70b e00100             	cpx #1
  1673  b70e f007               	beq .ok
  1674  b710 60                 .ret	rts
  1675  b711 c230               .bad8	+AXY16
  1676  b713 a94000             	lda #$40
  1677  b716 60                 	rts
  1678  b717 e230               .ok	+AXY8			; newname = what's after the last /
  1679  b719 a6ba               	ldx v1
  1680  b71b a000               	ldy #0
  1681  b71d ec441a             -	cpx PATH
  1682  b720 f00a               	beq +
  1683  b722 e8                 	inx
  1684  b723 c8                 	iny
  1685  b724 bd441a             	lda PATH,x
  1686  b727 998011             	sta DPB+newname,y
  1687  b72a 80f1               	bra -
  1688  b72c 8480               +	sty newname
  1689  b72e c230               	+AXY16
  1690  b730 a24000             	ldx #64			; PATH = OLD
  1691  b733 bd881a             -	lda OLD,x
  1692  b736 9d441a             	sta PATH,x
  1693  b739 ca                 	dex
  1694  b73a ca                 	dex
  1695  b73b 10f6               	bpl -
  1696  b73d 20e4b0             	jsr lookup
  1697  b740 f001               	beq +
  1698  b742 60                 	rts
  1699  b743 a52c               +	lda r_isvol
  1700  b745 d003               	bne +
  1701  b747 4c10b8             	jmp .file
  1702  b74a 64bc               +	stz v2			; the volume's name. If the prefix is on this volume, it gets
  1703  b74c ad881a             	lda OLD			; the new name ($40 if that would make it too long): v2 = its
  1704  b74f 29ff00             	and #$00ff		; new length (0: not on it)
  1705  b752 3a                 	dec
  1706  b753 85be               	sta v3			; on: the old name's length
  1707  b755 1a                 	inc
  1708  b756 1a                 	inc
  1709  b757 85c0               	sta v4
  1710  b759 ad001a             	lda PREFIX
  1711  b75c 29ff00             	and #$00ff
  1712  b75f c5c0               	cmp v4
  1713  b761 903a               	bcc .np			; shorter than "/NAME/"
  1714  b763 e230               	+AXY8
  1715  b765 a201               	ldx #1
  1716  b767 bd001a             -	lda PREFIX,x		; "/NAME"
  1717  b76a dd881a             	cmp OLD,x
  1718  b76d d02c               	bne .np8
  1719  b76f e8                 	inx
  1720  b770 e4c0               	cpx v4
  1721  b772 d0f3               	bne -
  1722  b774 bd001a             	lda PREFIX,x
  1723  b777 c92f               	cmp #'/'
  1724  b779 d020               	bne .np8
  1725  b77b c230               	+AXY16
  1726  b77d ad001a             	lda PREFIX
  1727  b780 29ff00             	and #$00ff
  1728  b783 38                 	sec
  1729  b784 e5be               	sbc v3
  1730  b786 85bc               	sta v2
  1731  b788 a580               	lda newname
  1732  b78a 29ff00             	and #$00ff
  1733  b78d 18                 	clc
  1734  b78e 65bc               	adc v2
  1735  b790 85bc               	sta v2
  1736  b792 c94100             	cmp #65
  1737  b795 9006               	bcc .np
  1738  b797 a94000             	lda #$40
  1739  b79a 60                 	rts
  1740  b79b c230               .np8	+AXY16
  1741  b79d a90200             .np	lda #2
  1742  b7a0 20eeae             	jsr rd_blk
  1743  b7a3 a90013             	lda #BLK
  1744  b7a6 a20100             	ldx #1
  1745  b7a9 2098ad             	jsr setep
  1746  b7ac 20c9ad             	jsr clrname
  1747  b7af e220               	+A8
  1748  b7b1 a580               	lda newname
  1749  b7b3 09f0               	ora #$f0
  1750  b7b5 9222               	sta (ep)
  1751  b7b7 c220               	+A16
  1752  b7b9 a28000             	ldx #newname
  1753  b7bc 20d8ad             	jsr putname
  1754  b7bf a90200             	lda #2
  1755  b7c2 20f3ae             	jsr wr_blk
  1756  b7c5 a5bc               	lda v2
  1757  b7c7 f043               	beq .vx
  1758  b7c9 e230               	+AXY8			; the prefix: "/" new name, then what followed the old name
  1759  b7cb ad001a             	lda PREFIX		; (by way of BLK)
  1760  b7ce 38                 	sec
  1761  b7cf e5be               	sbc v3
  1762  b7d1 3a                 	dec
  1763  b7d2 85c0               	sta v4			; its length
  1764  b7d4 a6be               	ldx v3
  1765  b7d6 a000               	ldy #0
  1766  b7d8 c4c0               -	cpy v4
  1767  b7da f00a               	beq +
  1768  b7dc bd021a             	lda PREFIX+2,x
  1769  b7df 990013             	sta BLK,y
  1770  b7e2 e8                 	inx
  1771  b7e3 c8                 	iny
  1772  b7e4 80f2               	bra -
  1773  b7e6 a200               +	ldx #0
  1774  b7e8 e480               -	cpx newname
  1775  b7ea f009               	beq +
  1776  b7ec bd8111             	lda DPB+newname+1,x
  1777  b7ef 9d021a             	sta PREFIX+2,x
  1778  b7f2 e8                 	inx
  1779  b7f3 80f3               	bra -
  1780  b7f5 a000               +	ldy #0
  1781  b7f7 c4c0               -	cpy v4
  1782  b7f9 f00a               	beq +
  1783  b7fb b90013             	lda BLK,y
  1784  b7fe 9d021a             	sta PREFIX+2,x
  1785  b801 e8                 	inx
  1786  b802 c8                 	iny
  1787  b803 80f2               	bra -
  1788  b805 a5bc               +	lda v2
  1789  b807 8d001a             	sta PREFIX
  1790  b80a c230               	+AXY16
  1791  b80c a90000             .vx	lda #0
  1792  b80f 60                 	rts
  1793  b810 adea1a             .file	lda ENT+$1e
  1794  b813 294000             	and #$0040
  1795  b816 d004               	bne +
  1796  b818 a94e00             	lda #$4e
  1797  b81b 60                 	rts
  1798  b81c 20c4b1             +	jsr isopen
  1799  b81f a530               	lda r_block
  1800  b821 20eeae             	jsr rd_blk
  1801  b824 a90013             	lda #BLK
  1802  b827 a632               	ldx r_entno
  1803  b829 2098ad             	jsr setep
  1804  b82c 20c9ad             	jsr clrname
  1805  b82f e220               	+A8
  1806  b831 b222               	lda (ep)
  1807  b833 29f0               	and #$f0
  1808  b835 0580               	ora newname
  1809  b837 9222               	sta (ep)
  1810  b839 c220               	+A16
  1811  b83b a28000             	ldx #newname
  1812  b83e 20d8ad             	jsr putname
  1813  b841 a530               	lda r_block
  1814  b843 20f3ae             	jsr wr_blk
  1815  b846 adcc1a             	lda ENT
  1816  b849 29f000             	and #$00f0
  1817  b84c c9d000             	cmp #$00d0
  1818  b84f d029               	bne .done
  1819  b851 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1820  b854 85bc               	sta v2
  1821  b856 20eeae             	jsr rd_blk
  1822  b859 a90013             	lda #BLK
  1823  b85c a20100             	ldx #1
  1824  b85f 2098ad             	jsr setep
  1825  b862 20c9ad             	jsr clrname
  1826  b865 e220               	+A8
  1827  b867 a580               	lda newname
  1828  b869 09e0               	ora #$e0
  1829  b86b 9222               	sta (ep)
  1830  b86d c220               	+A16
  1831  b86f a28000             	ldx #newname
  1832  b872 20d8ad             	jsr putname
  1833  b875 a5bc               	lda v2
  1834  b877 20f3ae             	jsr wr_blk
  1835  b87a a90000             .done	lda #0
  1836  b87d 60                 	rts
  1837                          
  1838                          ; ---------------------------------------------------------------- file info
  1839                          
  1840                          	!zone c_getinfo
  1841                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1842  b87e a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1843  b881 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1844  b884 2068ad             	jsr getptr
  1845  b887 2045af             	jsr fullpath
  1846  b88a 20e4b0             	jsr lookup
  1847  b88d f001               	beq +
  1848  b88f 60                 	rts
  1849  b890 a20e00             +	ldx #14
  1850  b893 7490               -	stz info,x
  1851  b895 ca                 	dex
  1852  b896 ca                 	dex
  1853  b897 10fa               	bpl -
  1854  b899 e220               	+A8
  1855  b89b adea1a             	lda ENT+$1e
  1856  b89e 8590               	sta info+0
  1857  b8a0 adcc1a             	lda ENT
  1858  b8a3 4a                 	lsr
  1859  b8a4 4a                 	lsr
  1860  b8a5 4a                 	lsr
  1861  b8a6 4a                 	lsr
  1862  b8a7 8594               	sta info+4
  1863  b8a9 c220               	+A16
  1864  b8ab ade41a             	lda ENT+$18
  1865  b8ae 859b               	sta info+11
  1866  b8b0 ade61a             	lda ENT+$1a
  1867  b8b3 859d               	sta info+13
  1868  b8b5 a52c               	lda r_isvol
  1869  b8b7 f019               	beq .file
  1870  b8b9 201cb3             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1871  b8bc 85b8               	sta v0
  1872  b8be adf11a             	lda ENT+$25
  1873  b8c1 8592               	sta info+2
  1874  b8c3 38                 	sec
  1875  b8c4 e5b8               	sbc v0
  1876  b8c6 8595               	sta info+5
  1877  b8c8 e220               	+A8
  1878  b8ca a90f               	lda #$0f
  1879  b8cc 8591               	sta info+1
  1880  b8ce c220               	+A16
  1881  b8d0 801d               	bra .out
  1882  b8d2 e220               .file	+A8
  1883  b8d4 addc1a             	lda ENT+$10
  1884  b8d7 8591               	sta info+1
  1885  b8d9 c220               	+A16
  1886  b8db adeb1a             	lda ENT+$1f
  1887  b8de 8592               	sta info+2
  1888  b8e0 addf1a             	lda ENT+$13
  1889  b8e3 8595               	sta info+5
  1890  b8e5 aded1a             	lda ENT+$21
  1891  b8e8 8597               	sta info+7
  1892  b8ea adef1a             	lda ENT+$23
  1893  b8ed 8599               	sta info+9
  1894  b8ef e220               .out	+A8
  1895  b8f1 a20000             	ldx #0
  1896  b8f4 a00400             	ldy #4
  1897  b8f7 b590               -	lda info,x
  1898  b8f9 970c               	sta [parm],y
  1899  b8fb e8                 	inx
  1900  b8fc c8                 	iny
  1901  b8fd c01300             	cpy #19
  1902  b900 d0f5               	bne -
  1903  b902 c220               	+A16
  1904  b904 a90000             	lda #0
  1905  b907 60                 	rts
  1906                          
  1907                          	!zone c_setinfo
  1908                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1909  b908 a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1910  b90b a21000             	ldx #pp
  1911  b90e 2068ad             	jsr getptr
  1912  b911 2045af             	jsr fullpath
  1913  b914 20e4b0             	jsr lookup
  1914  b917 f001               	beq +
  1915  b919 60                 	rts
  1916  b91a a52c               +	lda r_isvol
  1917  b91c f01c               	beq .file
  1918  b91e a90200             	lda #2
  1919  b921 20eeae             	jsr rd_blk
  1920  b924 e220               	+A8
  1921  b926 a00400             	ldy #4
  1922  b929 b70c               	lda [parm],y
  1923  b92b 8d2213             	sta BLK+4+$1e
  1924  b92e c220               	+A16
  1925  b930 a90200             	lda #2
  1926  b933 20f3ae             	jsr wr_blk
  1927  b936 a90000             	lda #0
  1928  b939 60                 	rts
  1929  b93a a530               .file	lda r_block
  1930  b93c 20eeae             	jsr rd_blk
  1931  b93f a90013             	lda #BLK
  1932  b942 a632               	ldx r_entno
  1933  b944 2098ad             	jsr setep
  1934  b947 e220               	+A8
  1935  b949 a00400             	ldy #4
  1936  b94c b70c               	lda [parm],y
  1937  b94e a01e00             	ldy #$1e
  1938  b951 9122               	sta (ep),y
  1939  b953 a00500             	ldy #5
  1940  b956 b70c               	lda [parm],y
  1941  b958 a01000             	ldy #$10
  1942  b95b 9122               	sta (ep),y
  1943  b95d c220               	+A16
  1944  b95f a00600             	ldy #6
  1945  b962 b70c               	lda [parm],y
  1946  b964 a01f00             	ldy #$1f
  1947  b967 9122               	sta (ep),y
  1948  b969 a00b00             	ldy #11
  1949  b96c b70c               	lda [parm],y
  1950  b96e f00b               	beq .now
  1951  b970 85a0               	sta when
  1952  b972 a00d00             	ldy #13
  1953  b975 b70c               	lda [parm],y
  1954  b977 85a2               	sta when+2
  1955  b979 8003               	bra +
  1956  b97b 2038ae             .now	jsr stamp
  1957  b97e a02100             +	ldy #$21
  1958  b981 20f0ad             	jsr putwhen
  1959  b984 a530               	lda r_block
  1960  b986 20f3ae             	jsr wr_blk
  1961  b989 a90000             	lda #0
  1962  b98c 60                 	rts
  1963                          
  1964                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1965                          
  1966                          	!zone c_online
  1967                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1968  b98d a00200             	ldy #2
  1969  b990 a21400             	ldx #ubuf
  1970  b993 2068ad             	jsr getptr
  1971  b996 a00100             	ldy #1
  1972  b999 b70c               	lda [parm],y
  1973  b99b 29ff00             	and #$00ff
  1974  b99e 85b8               	sta v0			; unit
  1975  b9a0 c91100             	cmp #17
  1976  b9a3 9004               	bcc +
  1977  b9a5 a92800             	lda #$28
  1978  b9a8 60                 	rts
  1979  b9a9 64ba               +	stz v1			; first
  1980  b9ab a90f00             	lda #15
  1981  b9ae 85bc               	sta v2			; last
  1982  b9b0 a5b8               	lda v0
  1983  b9b2 f005               	beq +
  1984  b9b4 3a                 	dec
  1985  b9b5 85ba               	sta v1
  1986  b9b7 85bc               	sta v2
  1987  b9b9 64be               +	stz v3			; o
  1988  b9bb a5ba               .d	lda v1
  1989  b9bd 8518               	sta io_dev
  1990  b9bf a90200             	lda #2
  1991  b9c2 2010af             	jsr rd_blk_nt
  1992  b9c5 85c0               	sta v4			; err
  1993  b9c7 e220               	+A8
  1994  b9c9 a4be               	ldy v3
  1995  b9cb a900               	lda #0
  1996  b9cd a21000             	ldx #16
  1997  b9d0 9714               -	sta [ubuf],y
  1998  b9d2 c8                 	iny
  1999  b9d3 ca                 	dex
  2000  b9d4 d0fa               	bne -
  2001  b9d6 a5ba               	lda v1
  2002  b9d8 0a                 	asl
  2003  b9d9 0a                 	asl
  2004  b9da 0a                 	asl
  2005  b9db 0a                 	asl
  2006  b9dc a4be               	ldy v3
  2007  b9de 9714               	sta [ubuf],y
  2008  b9e0 c220               	+A16
  2009  b9e2 a5c0               	lda v4
  2010  b9e4 d00d               	bne .err
  2011  b9e6 a90013             	lda #BLK
  2012  b9e9 201cb0             	jsr isvolhdr
  2013  b9ec b01e               	bcs .good
  2014  b9ee a95200             	lda #$52
  2015  b9f1 85c0               	sta v4
  2016  b9f3 a5b8               .err	lda v0
  2017  b9f5 f003               	beq +
  2018  b9f7 a5c0               	lda v4			; one device: its error
  2019  b9f9 60                 	rts
  2020  b9fa a5c0               +	lda v4
  2021  b9fc c92800             	cmp #$28
  2022  b9ff f047               	beq .next		; no volume file: nothing to say
  2023  ba01 e220               	+A8
  2024  ba03 a4be               	ldy v3
  2025  ba05 c8                 	iny
  2026  ba06 9714               	sta [ubuf],y
  2027  ba08 c220               	+A16
  2028  ba0a 8034               	bra .adv
  2029  ba0c a90013             .good	lda #BLK
  2030  ba0f a20100             	ldx #1
  2031  ba12 2098ad             	jsr setep
  2032  ba15 a00e00             	ldy #14
  2033  ba18 b122               -	lda (ep),y
  2034  ba1a 996011             	sta DPB+name,y
  2035  ba1d 88                 	dey
  2036  ba1e 88                 	dey
  2037  ba1f 10f7               	bpl -
  2038  ba21 e220               	+A8
  2039  ba23 a560               	lda name
  2040  ba25 290f               	and #$0f
  2041  ba27 8534               	sta t0
  2042  ba29 a4be               	ldy v3
  2043  ba2b 1714               	ora [ubuf],y
  2044  ba2d 9714               	sta [ubuf],y
  2045  ba2f c8                 	iny
  2046  ba30 a20100             	ldx #1
  2047  ba33 bd6011             -	lda DPB+name,x
  2048  ba36 9714               	sta [ubuf],y
  2049  ba38 e8                 	inx
  2050  ba39 c8                 	iny
  2051  ba3a c634               	dec t0
  2052  ba3c d0f5               	bne -
  2053  ba3e c220               	+A16
  2054  ba40 a5be               .adv	lda v3
  2055  ba42 18                 	clc
  2056  ba43 691000             	adc #16
  2057  ba46 85be               	sta v3
  2058  ba48 a5ba               .next	lda v1
  2059  ba4a c5bc               	cmp v2
  2060  ba4c f005               	beq +
  2061  ba4e e6ba               	inc v1
  2062  ba50 4cbbb9             	jmp .d
  2063  ba53 a5b8               +	lda v0
  2064  ba55 d007               	bne +
  2065  ba57 a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  2066  ba59 a90000             	lda #0
  2067  ba5c 9714               	sta [ubuf],y
  2068  ba5e a90000             +	lda #0
  2069  ba61 60                 	rts
  2070                          
  2071                          	!zone c_setprefix
  2072                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  2073  ba62 a00100             	ldy #1
  2074  ba65 a21000             	ldx #pp
  2075  ba68 2068ad             	jsr getptr
  2076  ba6b a710               	lda [pp]
  2077  ba6d 29ff00             	and #$00ff
  2078  ba70 d008               	bne +
  2079  ba72 e220               	+A8
  2080  ba74 9c001a             	stz PREFIX
  2081  ba77 c220               	+A16
  2082  ba79 60                 	rts			; (A = 0)
  2083  ba7a 2045af             +	jsr fullpath
  2084  ba7d ad441a             	lda PATH		; with its final '/', at most 64
  2085  ba80 29ff00             	and #$00ff
  2086  ba83 c94000             	cmp #64
  2087  ba86 9004               	bcc +
  2088  ba88 a94000             	lda #$40
  2089  ba8b 60                 	rts
  2090  ba8c 20e4b0             +	jsr lookup
  2091  ba8f f001               	beq +
  2092  ba91 60                 	rts
  2093  ba92 a52c               +	lda r_isvol
  2094  ba94 d00f               	bne .ok
  2095  ba96 adcc1a             	lda ENT
  2096  ba99 29f000             	and #$00f0
  2097  ba9c c9d000             	cmp #$00d0
  2098  ba9f f004               	beq .ok
  2099  baa1 a94b00             	lda #$4b
  2100  baa4 60                 	rts
  2101  baa5 e230               .ok	+AXY8
  2102  baa7 ae441a             	ldx PATH
  2103  baaa bd441a             -	lda PATH,x
  2104  baad 9d001a             	sta PREFIX,x
  2105  bab0 ca                 	dex
  2106  bab1 10f7               	bpl -
  2107  bab3 ae441a             	ldx PATH
  2108  bab6 e8                 	inx
  2109  bab7 a92f               	lda #'/'
  2110  bab9 9d001a             	sta PREFIX,x
  2111  babc 8e001a             	stx PREFIX
  2112  babf c230               	+AXY16
  2113  bac1 a90000             	lda #0
  2114  bac4 60                 	rts
  2115                          
  2116                          	!zone c_getprefix
  2117                          c_getprefix			; $C7: +1 data_buffer
  2118  bac5 a00100             	ldy #1
  2119  bac8 a21400             	ldx #ubuf
  2120  bacb 2068ad             	jsr getptr
  2121  bace ad001a             	lda PREFIX
  2122  bad1 29ff00             	and #$00ff
  2123  bad4 85b8               	sta v0
  2124  bad6 e220               	+A8
  2125  bad8 a00000             	ldy #0
  2126  badb b9001a             -	lda PREFIX,y
  2127  bade 9714               	sta [ubuf],y
  2128  bae0 c4b8               	cpy v0
  2129  bae2 f003               	beq +
  2130  bae4 c8                 	iny
  2131  bae5 80f4               	bra -
  2132  bae7 c220               +	+A16
  2133  bae9 a90000             	lda #0
  2134  baec 60                 	rts
  2135                          
  2136                          ; ---------------------------------------------------------------- open files
  2137                          
  2138                          	!zone getfcb
  2139                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  2140  baed 29ff00             	and #$00ff		; there's no such open file
  2141  baf0 f031               	beq .no
  2142  baf2 c90900             	cmp #9
  2143  baf5 b02c               	bcs .no
  2144  baf7 3a                 	dec
  2145  baf8 0a                 	asl
  2146  baf9 0a                 	asl
  2147  bafa 0a                 	asl
  2148  bafb 0a                 	asl
  2149  bafc 0a                 	asl
  2150  bafd aa                 	tax
  2151  bafe bd0019             	lda FCBT,x
  2152  bb01 29ff00             	and #$00ff
  2153  bb04 f01d               	beq .no
  2154  bb06 8602               	stx curfcb
  2155  bb08 a00000             	ldy #0
  2156  bb0b bd0019             -	lda FCBT,x
  2157  bb0e 994011             	sta DPB+f,y
  2158  bb11 e8                 	inx
  2159  bb12 e8                 	inx
  2160  bb13 c8                 	iny
  2161  bb14 c8                 	iny
  2162  bb15 c02000             	cpy #32
  2163  bb18 d0f1               	bne -
  2164  bb1a a541               	lda f_dev
  2165  bb1c 29ff00             	and #$00ff
  2166  bb1f 8518               	sta io_dev
  2167  bb21 38                 	sec
  2168  bb22 60                 	rts
  2169  bb23 18                 .no	clc
  2170  bb24 60                 	rts
  2171                          
  2172                          	!zone putfcb
  2173                          putfcb				; f back into its slot (curfcb)
  2174  bb25 a602               	ldx curfcb
  2175  bb27 a00000             	ldy #0
  2176  bb2a b94011             -	lda DPB+f,y
  2177  bb2d 9d0019             	sta FCBT,x
  2178  bb30 e8                 	inx
  2179  bb31 e8                 	inx
  2180  bb32 c8                 	iny
  2181  bb33 c8                 	iny
  2182  bb34 c02000             	cpy #32
  2183  bb37 d0f1               	bne -
  2184  bb39 60                 	rts
  2185                          
  2186                          	!zone reffcb
  2187                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2188  bb3a a00100             	ldy #1
  2189  bb3d b70c               	lda [parm],y
  2190  bb3f 20edba             	jsr getfcb
  2191  bb42 b006               	bcs +
  2192  bb44 a94300             	lda #$43
  2193  bb47 4c07ad             	jmp throw
  2194  bb4a 60                 +	rts
  2195                          
  2196                          	!zone c_open
  2197                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2198  bb4b a00100             	ldy #1
  2199  bb4e a21000             	ldx #pp
  2200  bb51 2068ad             	jsr getptr
  2201  bb54 a00400             	ldy #4
  2202  bb57 a21400             	ldx #ubuf
  2203  bb5a 2068ad             	jsr getptr
  2204  bb5d 2045af             	jsr fullpath
  2205  bb60 20e4b0             	jsr lookup
  2206  bb63 f001               	beq +
  2207  bb65 60                 	rts
  2208  bb66 adcc1a             +	lda ENT
  2209  bb69 29f000             	and #$00f0
  2210  bb6c 4a                 	lsr
  2211  bb6d 4a                 	lsr
  2212  bb6e 4a                 	lsr
  2213  bb6f 4a                 	lsr
  2214  bb70 85b8               	sta v0			; st
  2215  bb72 a52c               	lda r_isvol
  2216  bb74 f00b               	beq +
  2217  bb76 a90d00             	lda #$0d		; the volume directory: read like a directory
  2218  bb79 85b8               	sta v0
  2219  bb7b 6430               	stz r_block
  2220  bb7d 6432               	stz r_entno
  2221  bb7f 8015               	bra .chk
  2222  bb81 a5b8               +	lda v0
  2223  bb83 c90100             	cmp #$01
  2224  bb86 900a               	bcc .bst
  2225  bb88 c90400             	cmp #$04
  2226  bb8b 9009               	bcc .chk
  2227  bb8d c90d00             	cmp #$0d
  2228  bb90 f004               	beq .chk
  2229  bb92 a94b00             .bst	lda #$4b
  2230  bb95 60                 	rts
  2231  bb96 20c4b1             .chk	jsr isopen
  2232  bb99 a20000             	ldx #0
  2233  bb9c bd0019             -	lda FCBT,x
  2234  bb9f 29ff00             	and #$00ff
  2235  bba2 f00f               	beq .free
  2236  bba4 8a                 	txa
  2237  bba5 18                 	clc
  2238  bba6 692000             	adc #32
  2239  bba9 aa                 	tax
  2240  bbaa e00001             	cpx #256
  2241  bbad d0ed               	bne -
  2242  bbaf a94200             	lda #$42
  2243  bbb2 60                 	rts
  2244  bbb3 86ba               .free	stx v1
  2245  bbb5 a21e00             	ldx #30
  2246  bbb8 7440               -	stz f,x
  2247  bbba ca                 	dex
  2248  bbbb ca                 	dex
  2249  bbbc 10fa               	bpl -
  2250  bbbe e220               	+A8
  2251  bbc0 a901               	lda #1
  2252  bbc2 8540               	sta f_used
  2253  bbc4 a52a               	lda r_dev
  2254  bbc6 8541               	sta f_dev
  2255  bbc8 a5b8               	lda v0
  2256  bbca 8542               	sta f_stor
  2257  bbcc adea1a             	lda ENT+$1e
  2258  bbcf 8543               	sta f_acc
  2259  bbd1 a532               	lda r_entno
  2260  bbd3 8547               	sta f_entno
  2261  bbd5 c220               	+A16
  2262  bbd7 a530               	lda r_block
  2263  bbd9 854c               	sta f_dirblk
  2264  bbdb a52c               	lda r_isvol
  2265  bbdd f014               	beq .file
  2266  bbdf a90200             	lda #2
  2267  bbe2 8548               	sta f_key
  2268  bbe4 a90008             	lda #4*512
  2269  bbe7 854e               	sta f_eof
  2270  bbe9 e220               	+A8
  2271  bbeb a901               	lda #$01		; (read only)
  2272  bbed 8543               	sta f_acc
  2273  bbef c220               	+A16
  2274  bbf1 8024               	bra .buf
  2275  bbf3 addd1a             .file	lda ENT+$11
  2276  bbf6 8548               	sta f_key
  2277  bbf8 addf1a             	lda ENT+$13
  2278  bbfb 854a               	sta f_bused
  2279  bbfd ade11a             	lda ENT+$15
  2280  bc00 854e               	sta f_eof
  2281  bc02 ade31a             	lda ENT+$17
  2282  bc05 29ff00             	and #$00ff
  2283  bc08 8550               	sta f_eof+2
  2284  bc0a a5b8               	lda v0
  2285  bc0c c90d00             	cmp #$0d
  2286  bc0f d006               	bne .buf
  2287  bc11 a9fd00             	lda #$fd		; directories are read only
  2288  bc14 203bbc             	jsr dirtyand_acc
  2289  bc17 a514               .buf	lda ubuf
  2290  bc19 8556               	sta f_iobuf
  2291  bc1b a516               	lda ubuf+2
  2292  bc1d 8558               	sta f_iobuf+2
  2293  bc1f a9ffff             	lda #$ffff
  2294  bc22 855a               	sta f_datafb
  2295  bc24 a5ba               	lda v1
  2296  bc26 8502               	sta curfcb		; (the exit puts f in its slot)
  2297  bc28 4a                 	lsr
  2298  bc29 4a                 	lsr
  2299  bc2a 4a                 	lsr
  2300  bc2b 4a                 	lsr
  2301  bc2c 4a                 	lsr
  2302  bc2d 1a                 	inc
  2303  bc2e e220               	+A8
  2304  bc30 a00700             	ldy #7
  2305  bc33 970c               	sta [parm],y
  2306  bc35 c220               	+A16
  2307  bc37 a90000             	lda #0
  2308  bc3a 60                 	rts
  2309                          	!zone dirtyand_acc
  2310                          dirtyand_acc			; f_acc &= A
  2311  bc3b e220               	+A8
  2312  bc3d 2543               	and f_acc
  2313  bc3f 8543               	sta f_acc
  2314  bc41 c220               	+A16
  2315  bc43 60                 	rts
  2316                          
  2317                          	!zone c_newline
  2318                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2319  bc44 203abb             	jsr reffcb
  2320  bc47 a00200             	ldy #2
  2321  bc4a b70c               	lda [parm],y
  2322  bc4c 8544               	sta f_nlm		; (and f_nlc)
  2323  bc4e a90000             	lda #0
  2324  bc51 60                 	rts
  2325                          
  2326                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2327                          	!zone flushfcb
  2328                          flushfcb
  2329  bc52 a541               	lda f_dev
  2330  bc54 29ff00             	and #$00ff
  2331  bc57 8518               	sta io_dev
  2332  bc59 a546               	lda f_dirty
  2333  bc5b 290100             	and #$0001
  2334  bc5e f007               	beq +
  2335  bc60 a55c               	lda f_datablk
  2336  bc62 f003               	beq +
  2337  bc64 2001bd             	jsr wrdata
  2338  bc67 a9fe00             +	lda #$fe
  2339  bc6a 201aae             	jsr dirtyand
  2340  bc6d a546               	lda f_dirty
  2341  bc6f 290200             	and #$0002
  2342  bc72 f00a               	beq +
  2343  bc74 a55e               	lda f_idxblk
  2344  bc76 f006               	beq +
  2345  bc78 20efbc             	jsr fbuf_idx
  2346  bc7b 20dbae             	jsr wrb
  2347  bc7e a9fd00             +	lda #$fd
  2348  bc81 201aae             	jsr dirtyand
  2349  bc84 a546               	lda f_dirty
  2350  bc86 290400             	and #$0004
  2351  bc89 f04f               	beq .ret
  2352  bc8b a54c               	lda f_dirblk
  2353  bc8d 20eeae             	jsr rd_blk
  2354  bc90 a547               	lda f_entno
  2355  bc92 29ff00             	and #$00ff
  2356  bc95 aa                 	tax
  2357  bc96 a90013             	lda #BLK
  2358  bc99 2098ad             	jsr setep
  2359  bc9c e220               	+A8
  2360  bc9e b222               	lda (ep)
  2361  bca0 290f               	and #$0f
  2362  bca2 85b0               	sta w6
  2363  bca4 a542               	lda f_stor
  2364  bca6 0a                 	asl
  2365  bca7 0a                 	asl
  2366  bca8 0a                 	asl
  2367  bca9 0a                 	asl
  2368  bcaa 05b0               	ora w6
  2369  bcac 9222               	sta (ep)
  2370  bcae a01700             	ldy #$17
  2371  bcb1 a550               	lda f_eof+2
  2372  bcb3 9122               	sta (ep),y
  2373  bcb5 c220               	+A16
  2374  bcb7 a548               	lda f_key
  2375  bcb9 a01100             	ldy #$11
  2376  bcbc 9122               	sta (ep),y
  2377  bcbe a54a               	lda f_bused
  2378  bcc0 a01300             	ldy #$13
  2379  bcc3 9122               	sta (ep),y
  2380  bcc5 a54e               	lda f_eof
  2381  bcc7 a01500             	ldy #$15
  2382  bcca 9122               	sta (ep),y
  2383  bccc 2038ae             	jsr stamp
  2384  bccf a02100             	ldy #$21
  2385  bcd2 20f0ad             	jsr putwhen
  2386  bcd5 a54c               	lda f_dirblk
  2387  bcd7 20f3ae             	jsr wr_blk
  2388  bcda a9fb00             .ret	lda #$fb
  2389  bcdd 201aae             	jsr dirtyand
  2390  bce0 a90000             	lda #0
  2391  bce3 60                 	rts
  2392                          
  2393                          	!zone fbuf_data
  2394                          fbuf_data			; io: block A of f's device, f's data buffer
  2395  bce4 851a               	sta io_blk
  2396  bce6 a556               	lda f_iobuf
  2397  bce8 851c               	sta io_buf
  2398  bcea a558               	lda f_iobuf+2
  2399  bcec 851e               	sta io_buf+2
  2400  bcee 60                 	rts
  2401                          	!zone fbuf_idx
  2402                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2403  bcef 851a               	sta io_blk
  2404  bcf1 a556               	lda f_iobuf
  2405  bcf3 18                 	clc
  2406  bcf4 690002             	adc #512
  2407  bcf7 851c               	sta io_buf
  2408  bcf9 a558               	lda f_iobuf+2
  2409  bcfb 690000             	adc #0
  2410  bcfe 851e               	sta io_buf+2
  2411  bd00 60                 	rts
  2412                          	!zone wrdata
  2413                          wrdata				; write the data buffer to f_datablk
  2414  bd01 a55c               	lda f_datablk
  2415  bd03 20e4bc             	jsr fbuf_data
  2416  bd06 4cdbae             	jmp wrb
  2417                          
  2418                          	!zone loadidx
  2419                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2420  bd09 c55e               	cmp f_idxblk
  2421  bd0b d001               	bne +
  2422  bd0d 60                 	rts
  2423  bd0e 85b0               +	sta w6
  2424  bd10 a546               	lda f_dirty
  2425  bd12 290200             	and #$0002
  2426  bd15 f00a               	beq +
  2427  bd17 a55e               	lda f_idxblk
  2428  bd19 f006               	beq +
  2429  bd1b 20efbc             	jsr fbuf_idx
  2430  bd1e 20dbae             	jsr wrb
  2431  bd21 a9fd00             +	lda #$fd
  2432  bd24 201aae             	jsr dirtyand
  2433  bd27 a5b0               	lda w6
  2434  bd29 20efbc             	jsr fbuf_idx
  2435  bd2c 20d2ae             	jsr rdb
  2436  bd2f a5b0               	lda w6
  2437  bd31 855e               	sta f_idxblk
  2438  bd33 60                 	rts
  2439                          
  2440                          	!zone fileblock
  2441                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2442  bd34 202eb2             	jsr alloc
  2443  bd37 e64a               	inc f_bused
  2444  bd39 48                 	pha
  2445  bd3a a90400             	lda #$04
  2446  bd3d 2011ae             	jsr dirtyor
  2447  bd40 68                 	pla
  2448  bd41 60                 	rts
  2449                          
  2450                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2451                          ; any index blocks, growing the file's storage type) if it isn't there
  2452                          	!zone mapblock
  2453                          mapblock
  2454  bd42 64b6               	stz mb
  2455  bd44 20fcb1             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  2456  bd47 a548               	lda f_key
  2457  bd49 f041               	beq .bad
  2458  bd4b c528               	cmp vb_total
  2459  bd4d b03d               	bcs .bad
  2460  bd4f a542               	lda f_stor
  2461  bd51 29ff00             	and #$00ff
  2462  bd54 c90d00             	cmp #$0d
  2463  bd57 d039               	bne .nd
  2464  bd59 a548               	lda f_key		; a directory: follow the chain
  2465  bd5b 85a6               	sta w1
  2466  bd5d 20aeb0             	jsr dirok
  2467  bd60 64aa               	stz w3			; (the previous block)
  2468  bd62 a5b2               	lda fb
  2469  bd64 85a8               	sta w2
  2470  bd66 a5a8               -	lda w2
  2471  bd68 f01d               	beq +
  2472  bd6a a5a6               	lda w1
  2473  bd6c f019               	beq +
  2474  bd6e c6a8               	dec w2
  2475  bd70 a5a6               	lda w1
  2476  bd72 a6aa               	ldx w3
  2477  bd74 20ceb0             	jsr dirread
  2478  bd77 a5a6               	lda w1
  2479  bd79 85aa               	sta w3
  2480  bd7b ad0213             	lda BLK+2
  2481  bd7e 85a6               	sta w1
  2482  bd80 f0e4               	beq -
  2483  bd82 20aeb0             	jsr dirok
  2484  bd85 80df               	bra -
  2485  bd87 a5a6               +	lda w1
  2486  bd89 85b6               	sta mb
  2487  bd8b 60                 	rts
  2488  bd8c a95a00             .bad	lda #$5a
  2489  bd8f 4c07ad             	jmp throw
  2490  bd92 a5b2               .nd	lda fb
  2491  bd94 c90080             	cmp #128*256
  2492  bd97 9006               	bcc +
  2493  bd99 a94d00             	lda #$4d
  2494  bd9c 4c07ad             	jmp throw
  2495  bd9f a542               +	lda f_stor
  2496  bda1 29ff00             	and #$00ff
  2497  bda4 c90100             	cmp #$01
  2498  bda7 d036               	bne .notseed
  2499  bda9 a5b2               	lda fb
  2500  bdab d005               	bne +
  2501  bdad a548               	lda f_key
  2502  bdaf 85b6               	sta mb
  2503  bdb1 60                 	rts
  2504  bdb2 a5b4               +	lda alloc_f
  2505  bdb4 d001               	bne +
  2506  bdb6 60                 	rts
  2507  bdb7 2034bd             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2508  bdba 85aa               	sta w3
  2509  bdbc 2009bd             	jsr loadidx
  2510  bdbf e220               	+A8
  2511  bdc1 a00002             	ldy #512
  2512  bdc4 a548               	lda f_key
  2513  bdc6 9756               	sta [f_iobuf],y
  2514  bdc8 a00003             	ldy #768
  2515  bdcb a549               	lda f_key+1
  2516  bdcd 9756               	sta [f_iobuf],y
  2517  bdcf a902               	lda #$02
  2518  bdd1 8542               	sta f_stor
  2519  bdd3 c220               	+A16
  2520  bdd5 a90200             	lda #$02
  2521  bdd8 2011ae             	jsr dirtyor
  2522  bddb a5aa               	lda w3
  2523  bddd 8548               	sta f_key
  2524                          .notseed
  2525  bddf a548               	lda f_key
  2526  bde1 85ac               	sta w4			; ib
  2527  bde3 a542               	lda f_stor
  2528  bde5 29ff00             	and #$00ff
  2529  bde8 c90200             	cmp #$02
  2530  bdeb d036               	bne .tree
  2531  bded a5b2               	lda fb
  2532  bdef c90001             	cmp #256
  2533  bdf2 b003               	bcs +
  2534  bdf4 4c81be             	jmp .idx
  2535  bdf7 a5b4               +	lda alloc_f
  2536  bdf9 d001               	bne +
  2537  bdfb 60                 	rts
  2538  bdfc 2034bd             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2539  bdff 85aa               	sta w3
  2540  be01 20f8ae             	jsr rd_blk2
  2541  be04 e220               	+A8
  2542  be06 a548               	lda f_key
  2543  be08 8d0015             	sta BLK2
  2544  be0b a549               	lda f_key+1
  2545  be0d 8d0016             	sta BLK2+256
  2546  be10 c220               	+A16
  2547  be12 a5aa               	lda w3
  2548  be14 2000af             	jsr wr_blk2
  2549  be17 a5aa               	lda w3
  2550  be19 8548               	sta f_key
  2551  be1b e220               	+A8
  2552  be1d a903               	lda #$03
  2553  be1f 8542               	sta f_stor
  2554  be21 c220               	+A16
  2555  be23 a542               .tree	lda f_stor
  2556  be25 29ff00             	and #$00ff
  2557  be28 c90300             	cmp #$03
  2558  be2b d054               	bne .idx
  2559  be2d a5b2               	lda fb
  2560  be2f eb                 	xba
  2561  be30 29ff00             	and #$00ff
  2562  be33 85ae               	sta w5			; mi
  2563  be35 a548               	lda f_key
  2564  be37 20f8ae             	jsr rd_blk2
  2565  be3a a6ae               	ldx w5
  2566  be3c bd0015             	lda BLK2,x
  2567  be3f 29ff00             	and #$00ff
  2568  be42 85ac               	sta w4
  2569  be44 bd0016             	lda BLK2+256,x
  2570  be47 29ff00             	and #$00ff
  2571  be4a eb                 	xba
  2572  be4b 05ac               	ora w4
  2573  be4d 85ac               	sta w4
  2574  be4f c528               	cmp vb_total
  2575  be51 b009               	bcs .bad3
  2576  be53 a5ac               	lda w4
  2577  be55 d02a               	bne .idx
  2578  be57 a5b4               	lda alloc_f
  2579  be59 d007               	bne +
  2580  be5b 60                 	rts
  2581  be5c a95a00             .bad3	lda #$5a
  2582  be5f 4c07ad             	jmp throw
  2583  be62 2034bd             +	jsr fileblock
  2584  be65 85ac               	sta w4
  2585  be67 a548               	lda f_key
  2586  be69 20f8ae             	jsr rd_blk2
  2587  be6c a6ae               	ldx w5
  2588  be6e e220               	+A8
  2589  be70 a5ac               	lda w4
  2590  be72 9d0015             	sta BLK2,x
  2591  be75 a5ad               	lda w4+1
  2592  be77 9d0016             	sta BLK2+256,x
  2593  be7a c220               	+A16
  2594  be7c a548               	lda f_key
  2595  be7e 2000af             	jsr wr_blk2
  2596  be81 a5ac               .idx	lda w4
  2597  be83 2009bd             	jsr loadidx
  2598  be86 a5b2               	lda fb
  2599  be88 29ff00             	and #$00ff
  2600  be8b 18                 	clc
  2601  be8c 690002             	adc #512
  2602  be8f a8                 	tay
  2603  be90 b756               	lda [f_iobuf],y
  2604  be92 29ff00             	and #$00ff
  2605  be95 85b6               	sta mb
  2606  be97 98                 	tya
  2607  be98 18                 	clc
  2608  be99 690001             	adc #256
  2609  be9c a8                 	tay
  2610  be9d b756               	lda [f_iobuf],y
  2611  be9f 29ff00             	and #$00ff
  2612  bea2 eb                 	xba
  2613  bea3 05b6               	ora mb
  2614  bea5 85b6               	sta mb
  2615  bea7 c528               	cmp vb_total
  2616  bea9 b034               	bcs .bad2
  2617  beab a5b6               	lda mb
  2618  bead d02f               	bne .ret
  2619  beaf a5b4               	lda alloc_f
  2620  beb1 f02b               	beq .ret
  2621  beb3 2034bd             	jsr fileblock
  2622  beb6 85b6               	sta mb
  2623  beb8 a5b2               	lda fb
  2624  beba 29ff00             	and #$00ff
  2625  bebd 18                 	clc
  2626  bebe 690002             	adc #512
  2627  bec1 a8                 	tay
  2628  bec2 e220               	+A8
  2629  bec4 a5b6               	lda mb
  2630  bec6 9756               	sta [f_iobuf],y
  2631  bec8 c220               	+A16
  2632  beca 98                 	tya
  2633  becb 18                 	clc
  2634  becc 690001             	adc #256
  2635  becf a8                 	tay
  2636  bed0 e220               	+A8
  2637  bed2 a5b7               	lda mb+1
  2638  bed4 9756               	sta [f_iobuf],y
  2639  bed6 c220               	+A16
  2640  bed8 a90200             	lda #$02
  2641  bedb 2011ae             	jsr dirtyor
  2642  bede 60                 .ret	rts
  2643  bedf a95a00             .bad2	lda #$5a
  2644  bee2 4c07ad             	jmp throw
  2645                          
  2646                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2647                          	!zone loaddata
  2648                          loaddata
  2649  bee5 a55a               	lda f_datafb
  2650  bee7 c5b2               	cmp fb
  2651  bee9 d009               	bne .diff
  2652  beeb a55c               	lda f_datablk
  2653  beed d004               	bne .ret
  2654  beef a5b4               	lda alloc_f
  2655  bef1 d015               	bne .map
  2656  bef3 60                 .ret	rts
  2657  bef4 a546               .diff	lda f_dirty
  2658  bef6 290100             	and #$0001
  2659  bef9 f007               	beq +
  2660  befb a55c               	lda f_datablk
  2661  befd f003               	beq +
  2662  beff 2001bd             	jsr wrdata
  2663  bf02 a9fe00             +	lda #$fe
  2664  bf05 201aae             	jsr dirtyand
  2665  bf08 2042bd             .map	jsr mapblock
  2666  bf0b a55a               	lda f_datafb
  2667  bf0d c5b2               	cmp fb
  2668  bf0f f018               	beq .set
  2669  bf11 a5b6               	lda mb
  2670  bf13 f008               	beq .zero
  2671  bf15 20e4bc             	jsr fbuf_data
  2672  bf18 20d2ae             	jsr rdb
  2673  bf1b 800c               	bra .set
  2674  bf1d a0fe01             .zero	ldy #510
  2675  bf20 a90000             	lda #0
  2676  bf23 9756               -	sta [f_iobuf],y
  2677  bf25 88                 	dey
  2678  bf26 88                 	dey
  2679  bf27 10fa               	bpl -
  2680  bf29 a5b2               .set	lda fb
  2681  bf2b 855a               	sta f_datafb
  2682  bf2d a5b6               	lda mb
  2683  bf2f 855c               	sta f_datablk
  2684  bf31 60                 	rts
  2685                          
  2686                          	!zone markgeeof
  2687                          markgeeof			; carry set if f_mark >= f_eof
  2688  bf32 a554               	lda f_mark+2
  2689  bf34 c550               	cmp f_eof+2
  2690  bf36 d004               	bne +
  2691  bf38 a552               	lda f_mark
  2692  bf3a c54e               	cmp f_eof
  2693  bf3c 60                 +	rts
  2694                          
  2695                          	!zone c_read
  2696                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2697  bf3d a90000             	lda #0			; +7 trans_count (r)
  2698  bf40 a00700             	ldy #7
  2699  bf43 970c               	sta [parm],y
  2700  bf45 203abb             	jsr reffcb
  2701  bf48 a00200             	ldy #2
  2702  bf4b a21400             	ldx #ubuf
  2703  bf4e 2068ad             	jsr getptr
  2704  bf51 a00500             	ldy #5
  2705  bf54 b70c               	lda [parm],y
  2706  bf56 85cc               	sta count
  2707  bf58 64ca               	stz trans
  2708  bf5a a543               	lda f_acc
  2709  bf5c 290100             	and #$0001
  2710  bf5f d004               	bne +
  2711  bf61 a94e00             	lda #$4e
  2712  bf64 60                 	rts
  2713  bf65 2032bf             +	jsr markgeeof
  2714  bf68 9008               	bcc +
  2715  bf6a a5cc               	lda count
  2716  bf6c f003               	beq ++
  2717  bf6e a94c00             	lda #$4c
  2718  bf71 60                 ++	rts
  2719  bf72 a984bf             +	lda #readloop
  2720  bf75 8520               	sta tryvec
  2721  bf77 2010ad             	jsr trycall
  2722                          	!zone transout
  2723                          transout			; (A = the error) the transfer count into the table
  2724  bf7a 48                 	pha
  2725  bf7b a5ca               	lda trans
  2726  bf7d a00700             	ldy #7
  2727  bf80 970c               	sta [parm],y
  2728  bf82 68                 	pla
  2729  bf83 60                 	rts
  2730                          	!zone readloop
  2731                          readloop
  2732  bf84 a5ca               	lda trans
  2733  bf86 c5cc               	cmp count
  2734  bf88 b03c               	bcs .done
  2735  bf8a 2032bf             	jsr markgeeof
  2736  bf8d b037               	bcs .done
  2737  bf8f a553               	lda f_mark+1
  2738  bf91 4a                 	lsr
  2739  bf92 85b2               	sta fb
  2740  bf94 64b4               	stz alloc_f
  2741  bf96 20e5be             	jsr loaddata
  2742  bf99 a552               	lda f_mark
  2743  bf9b 29ff01             	and #$01ff
  2744  bf9e a8                 	tay
  2745  bf9f e220               	+A8
  2746  bfa1 b756               	lda [f_iobuf],y
  2747  bfa3 a4ca               	ldy trans
  2748  bfa5 9714               	sta [ubuf],y
  2749  bfa7 85ce               	sta ch
  2750  bfa9 c220               	+A16
  2751  bfab e6ca               	inc trans
  2752  bfad e652               	inc f_mark
  2753  bfaf d002               	bne +
  2754  bfb1 e654               	inc f_mark+2
  2755  bfb3 a544               +	lda f_nlm
  2756  bfb5 29ff00             	and #$00ff
  2757  bfb8 f0ca               	beq readloop
  2758  bfba e220               	+A8
  2759  bfbc a5ce               	lda ch
  2760  bfbe 2544               	and f_nlm
  2761  bfc0 c545               	cmp f_nlc
  2762  bfc2 c220               	+A16
  2763  bfc4 d0be               	bne readloop
  2764  bfc6 a90000             .done	lda #0
  2765  bfc9 60                 	rts
  2766                          
  2767                          	!zone c_write
  2768                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2769  bfca a90000             	lda #0			; +7 trans_count (r)
  2770  bfcd a00700             	ldy #7
  2771  bfd0 970c               	sta [parm],y
  2772  bfd2 203abb             	jsr reffcb
  2773  bfd5 a00200             	ldy #2
  2774  bfd8 a21400             	ldx #ubuf
  2775  bfdb 2068ad             	jsr getptr
  2776  bfde a00500             	ldy #5
  2777  bfe1 b70c               	lda [parm],y
  2778  bfe3 85cc               	sta count
  2779  bfe5 64ca               	stz trans
  2780  bfe7 a543               	lda f_acc
  2781  bfe9 290200             	and #$0002
  2782  bfec d004               	bne +
  2783  bfee a94e00             	lda #$4e
  2784  bff1 60                 	rts
  2785  bff2 a9fdbf             +	lda #writeloop
  2786  bff5 8520               	sta tryvec
  2787  bff7 2010ad             	jsr trycall
  2788  bffa 4c7abf             	jmp transout
  2789                          	!zone writeloop
  2790                          writeloop
  2791  bffd a5ca               	lda trans
  2792  bfff c5cc               	cmp count
  2793  c001 b061               	bcs .done
  2794  c003 a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2795  c005 c9ff00             	cmp #$00ff
  2796  c008 d00b               	bne +
  2797  c00a a552               	lda f_mark
  2798  c00c c9ffff             	cmp #$ffff
  2799  c00f d004               	bne +
  2800  c011 a94d00             	lda #$4d
  2801  c014 60                 	rts
  2802  c015 a553               +	lda f_mark+1
  2803  c017 4a                 	lsr
  2804  c018 85b2               	sta fb
  2805  c01a a90100             	lda #1
  2806  c01d 85b4               	sta alloc_f
  2807  c01f 20e5be             	jsr loaddata
  2808  c022 a4ca               	ldy trans
  2809  c024 e220               	+A8
  2810  c026 b714               	lda [ubuf],y
  2811  c028 85ce               	sta ch
  2812  c02a c220               	+A16
  2813  c02c a552               	lda f_mark
  2814  c02e 29ff01             	and #$01ff
  2815  c031 a8                 	tay
  2816  c032 e220               	+A8
  2817  c034 a5ce               	lda ch
  2818  c036 9756               	sta [f_iobuf],y
  2819  c038 c220               	+A16
  2820  c03a a90100             	lda #$01
  2821  c03d 2011ae             	jsr dirtyor
  2822  c040 e6ca               	inc trans
  2823  c042 e652               	inc f_mark
  2824  c044 d002               	bne +
  2825  c046 e654               	inc f_mark+2
  2826  c048 a550               +	lda f_eof+2		; past the end: the end moves
  2827  c04a c554               	cmp f_mark+2
  2828  c04c d004               	bne +
  2829  c04e a54e               	lda f_eof
  2830  c050 c552               	cmp f_mark
  2831  c052 b0a9               +	bcs writeloop
  2832  c054 a552               	lda f_mark
  2833  c056 854e               	sta f_eof
  2834  c058 a554               	lda f_mark+2
  2835  c05a 8550               	sta f_eof+2
  2836  c05c a90400             	lda #$04
  2837  c05f 2011ae             	jsr dirtyor
  2838  c062 8099               	bra writeloop
  2839  c064 a5cc               .done	lda count
  2840  c066 f006               	beq +
  2841  c068 a90400             	lda #$04		; (the modification date)
  2842  c06b 2011ae             	jsr dirtyor
  2843  c06e a90000             +	lda #0
  2844  c071 60                 	rts
  2845                          
  2846                          	!zone c_flush
  2847                          c_flush				; $CD: +1 ref_num (0 = all)
  2848  c072 a00100             	ldy #1
  2849  c075 b70c               	lda [parm],y
  2850  c077 29ff00             	and #$00ff
  2851  c07a d032               	bne .one
  2852  c07c a20000             	ldx #0
  2853  c07f 86c2               .all	stx v5
  2854  c081 bd0019             	lda FCBT,x
  2855  c084 29ff00             	and #$00ff
  2856  c087 f015               	beq .next
  2857  c089 8a                 	txa
  2858  c08a 4a                 	lsr
  2859  c08b 4a                 	lsr
  2860  c08c 4a                 	lsr
  2861  c08d 4a                 	lsr
  2862  c08e 4a                 	lsr
  2863  c08f 1a                 	inc
  2864  c090 20edba             	jsr getfcb
  2865  c093 2052bc             	jsr flushfcb
  2866  c096 2025bb             	jsr putfcb
  2867  c099 a9ffff             	lda #$ffff
  2868  c09c 8502               	sta curfcb
  2869  c09e a5c2               .next	lda v5
  2870  c0a0 18                 	clc
  2871  c0a1 692000             	adc #32
  2872  c0a4 aa                 	tax
  2873  c0a5 e00001             	cpx #256
  2874  c0a8 d0d5               	bne .all
  2875  c0aa a90000             	lda #0
  2876  c0ad 60                 	rts
  2877  c0ae 20edba             .one	jsr getfcb
  2878  c0b1 b004               	bcs +
  2879  c0b3 a94300             	lda #$43
  2880  c0b6 60                 	rts
  2881  c0b7 4c52bc             +	jmp flushfcb
  2882                          
  2883                          	!zone c_close
  2884                          c_close				; $CC: +1 ref_num (0 = all)
  2885  c0ba a00100             	ldy #1
  2886  c0bd b70c               	lda [parm],y
  2887  c0bf 29ff00             	and #$00ff
  2888  c0c2 d044               	bne .one
  2889  c0c4 64c4               	stz v6			; err
  2890  c0c6 a20000             	ldx #0
  2891  c0c9 86c2               .all	stx v5
  2892  c0cb bd0019             	lda FCBT,x
  2893  c0ce 29ff00             	and #$00ff
  2894  c0d1 f026               	beq .next
  2895  c0d3 8a                 	txa
  2896  c0d4 4a                 	lsr
  2897  c0d5 4a                 	lsr
  2898  c0d6 4a                 	lsr
  2899  c0d7 4a                 	lsr
  2900  c0d8 4a                 	lsr
  2901  c0d9 1a                 	inc
  2902  c0da 20edba             	jsr getfcb
  2903  c0dd a952bc             	lda #flushfcb
  2904  c0e0 8520               	sta tryvec
  2905  c0e2 2010ad             	jsr trycall
  2906  c0e5 a6c4               	ldx v6
  2907  c0e7 d002               	bne +
  2908  c0e9 85c4               	sta v6
  2909  c0eb e220               +	+A8
  2910  c0ed 6440               	stz f_used
  2911  c0ef c220               	+A16
  2912  c0f1 2025bb             	jsr putfcb
  2913  c0f4 a9ffff             	lda #$ffff
  2914  c0f7 8502               	sta curfcb
  2915  c0f9 a5c2               .next	lda v5
  2916  c0fb 18                 	clc
  2917  c0fc 692000             	adc #32
  2918  c0ff aa                 	tax
  2919  c100 e00001             	cpx #256
  2920  c103 d0c4               	bne .all
  2921  c105 a5c4               	lda v6
  2922  c107 60                 	rts
  2923  c108 20edba             .one	jsr getfcb
  2924  c10b b004               	bcs +
  2925  c10d a94300             	lda #$43
  2926  c110 60                 	rts
  2927  c111 e220               +	+A8
  2928  c113 6440               	stz f_used		; (closed even if the flush fails)
  2929  c115 c220               	+A16
  2930  c117 4c52bc             	jmp flushfcb
  2931                          
  2932                          	!zone c_setmark
  2933                          c_setmark			; $CE: +1 ref_num, +2 position
  2934  c11a 203abb             	jsr reffcb
  2935  c11d 203cc1             	jsr parm24
  2936  c120 a550               	lda f_eof+2
  2937  c122 c5c8               	cmp v8
  2938  c124 d004               	bne +
  2939  c126 a54e               	lda f_eof
  2940  c128 c5c6               	cmp v7
  2941  c12a b004               +	bcs +
  2942  c12c a94d00             	lda #$4d
  2943  c12f 60                 	rts
  2944  c130 a5c6               +	lda v7
  2945  c132 8552               	sta f_mark
  2946  c134 a5c8               	lda v8
  2947  c136 8554               	sta f_mark+2
  2948  c138 a90000             	lda #0
  2949  c13b 60                 	rts
  2950                          
  2951                          	!zone parm24
  2952                          parm24				; v8:v7 = the 3 byte value at +2
  2953  c13c a00200             	ldy #2
  2954  c13f b70c               	lda [parm],y
  2955  c141 85c6               	sta v7
  2956  c143 a00400             	ldy #4
  2957  c146 b70c               	lda [parm],y
  2958  c148 29ff00             	and #$00ff
  2959  c14b 85c8               	sta v8
  2960  c14d 60                 	rts
  2961                          
  2962                          	!zone out24
  2963                          out24				; the 3 byte value v8:v7 to +2
  2964  c14e a5c6               	lda v7
  2965  c150 a00200             	ldy #2
  2966  c153 970c               	sta [parm],y
  2967  c155 e220               	+A8
  2968  c157 a5c8               	lda v8
  2969  c159 a00400             	ldy #4
  2970  c15c 970c               	sta [parm],y
  2971  c15e c220               	+A16
  2972  c160 a90000             	lda #0
  2973  c163 60                 	rts
  2974                          
  2975                          	!zone c_getmark
  2976                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2977  c164 203abb             	jsr reffcb
  2978  c167 a552               	lda f_mark
  2979  c169 85c6               	sta v7
  2980  c16b a554               	lda f_mark+2
  2981  c16d 85c8               	sta v8
  2982  c16f 80dd               	bra out24
  2983                          
  2984                          	!zone c_geteof
  2985                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2986  c171 203abb             	jsr reffcb
  2987  c174 a54e               	lda f_eof
  2988  c176 85c6               	sta v7
  2989  c178 a550               	lda f_eof+2
  2990  c17a 85c8               	sta v8
  2991  c17c 80d0               	bra out24
  2992                          
  2993                          	!zone c_seteof
  2994                          c_seteof			; $D0: +1 ref_num, +2 eof
  2995  c17e 203abb             	jsr reffcb
  2996  c181 a543               	lda f_acc
  2997  c183 290200             	and #$0002
  2998  c186 d004               	bne +
  2999  c188 a94e00             	lda #$4e
  3000  c18b 60                 	rts
  3001  c18c 203cc1             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  3002  c18f a5c8               	lda v8
  3003  c191 c550               	cmp f_eof+2
  3004  c193 d004               	bne +
  3005  c195 a5c6               	lda v7
  3006  c197 c54e               	cmp f_eof
  3007  c199 9003               +	bcc +
  3008  c19b 4c1cc2             	jmp .set
  3009  c19e 2052bc             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  3010  c1a1 a5c6               	lda v7			; always stays)
  3011  c1a3 18                 	clc
  3012  c1a4 69ff01             	adc #511
  3013  c1a7 85d0               	sta dv0
  3014  c1a9 a5c8               	lda v8
  3015  c1ab 690000             	adc #0
  3016  c1ae 85d2               	sta dv1
  3017  c1b0 2023ae             	jsr div512
  3018  c1b3 d003               	bne +
  3019  c1b5 a90100             	lda #1
  3020  c1b8 85b8               +	sta v0			; keep
  3021  c1ba a54e               	lda f_eof
  3022  c1bc 18                 	clc
  3023  c1bd 69ff01             	adc #511
  3024  c1c0 85d0               	sta dv0
  3025  c1c2 a550               	lda f_eof+2
  3026  c1c4 690000             	adc #0
  3027  c1c7 85d2               	sta dv1
  3028  c1c9 2023ae             	jsr div512
  3029  c1cc 85ba               	sta v1			; have
  3030  c1ce a5b8               	lda v0
  3031  c1d0 85bc               	sta v2			; fb
  3032  c1d2 a5bc               .l	lda v2
  3033  c1d4 c5ba               	cmp v1
  3034  c1d6 b03a               	bcs .done
  3035  c1d8 85b2               	sta fb
  3036  c1da 64b4               	stz alloc_f
  3037  c1dc 2042bd             	jsr mapblock
  3038  c1df a5b6               	lda mb
  3039  c1e1 f02b               	beq .next
  3040  c1e3 20beb2             	jsr release
  3041  c1e6 a5bc               	lda v2
  3042  c1e8 29ff00             	and #$00ff
  3043  c1eb 18                 	clc
  3044  c1ec 690002             	adc #512
  3045  c1ef a8                 	tay
  3046  c1f0 e220               	+A8
  3047  c1f2 a900               	lda #0
  3048  c1f4 9756               	sta [f_iobuf],y
  3049  c1f6 c220               	+A16
  3050  c1f8 98                 	tya
  3051  c1f9 18                 	clc
  3052  c1fa 690001             	adc #256
  3053  c1fd a8                 	tay
  3054  c1fe e220               	+A8
  3055  c200 a900               	lda #0
  3056  c202 9756               	sta [f_iobuf],y
  3057  c204 c220               	+A16
  3058  c206 a90200             	lda #$02
  3059  c209 2011ae             	jsr dirtyor
  3060  c20c c64a               	dec f_bused
  3061  c20e e6bc               .next	inc v2
  3062  c210 80c0               	bra .l
  3063  c212 2052bc             .done	jsr flushfcb
  3064  c215 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  3065  c218 855a               	sta f_datafb
  3066  c21a 645c               	stz f_datablk
  3067  c21c a5c6               .set	lda v7
  3068  c21e 854e               	sta f_eof
  3069  c220 a5c8               	lda v8
  3070  c222 8550               	sta f_eof+2
  3071  c224 a554               	lda f_mark+2		; mark > eof: mark = eof
  3072  c226 c5c8               	cmp v8
  3073  c228 d004               	bne +
  3074  c22a a552               	lda f_mark
  3075  c22c c5c6               	cmp v7
  3076  c22e f00a               +	beq +
  3077  c230 9008               	bcc +
  3078  c232 a5c6               	lda v7
  3079  c234 8552               	sta f_mark
  3080  c236 a5c8               	lda v8
  3081  c238 8554               	sta f_mark+2
  3082  c23a a90400             +	lda #$04
  3083  c23d 2011ae             	jsr dirtyor
  3084  c240 a90000             	lda #0
  3085  c243 60                 	rts
  3086                          
  3087                          	!zone c_setbuf
  3088                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  3089  c244 203abb             	jsr reffcb
  3090  c247 a00200             	ldy #2
  3091  c24a a21400             	ldx #ubuf
  3092  c24d 2068ad             	jsr getptr
  3093  c250 a00000             	ldy #0
  3094  c253 b756               -	lda [f_iobuf],y
  3095  c255 9714               	sta [ubuf],y
  3096  c257 c8                 	iny
  3097  c258 c8                 	iny
  3098  c259 c00004             	cpy #1024
  3099  c25c d0f5               	bne -
  3100  c25e a514               	lda ubuf
  3101  c260 8556               	sta f_iobuf
  3102  c262 a516               	lda ubuf+2
  3103  c264 8558               	sta f_iobuf+2
  3104  c266 a90000             	lda #0
  3105  c269 60                 	rts
  3106                          
  3107                          	!zone c_getbuf
  3108                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  3109  c26a 203abb             	jsr reffcb
  3110  c26d a556               	lda f_iobuf
  3111  c26f 85c6               	sta v7
  3112  c271 a558               	lda f_iobuf+2
  3113  c273 85c8               	sta v8
  3114  c275 4c4ec1             	jmp out24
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
  3210  c278 08                 	php
  3211  c279 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  3212  c27b da                 	phx
  3213  c27c 5a                 	phy
  3214  c27d 0b                 	phd
  3215  c27e 8b                 	phb
  3216  c27f a90012             	lda #FIDP
  3217  c282 5b                 	tcd
  3218  c283 f40000             	pea $0000
  3219  c286 ab                 	plb
  3220  c287 ab                 	plb
  3221  c288 a9ecd22003d2       	+PUTS fibanner
  3222  c28e a903d32003d2       .cmd	+PUTS fiprompt
  3223  c294 209ed2             	jsr figetline
  3224  c297 e220               	+A8			; the command: its first letter, then the argument (anything
  3225  c299 a20000             	ldx #0			; after the first space)
  3226  c29c bd001c             -	lda FI_LINE,x
  3227  c29f c920               	cmp #' '
  3228  c2a1 d003               	bne +
  3229  c2a3 e8                 	inx
  3230  c2a4 80f6               	bra -
  3231  c2a6 c961               +	cmp #'a'
  3232  c2a8 9006               	bcc +
  3233  c2aa c97b               	cmp #'z'+1
  3234  c2ac b002               	bcs +
  3235  c2ae e91f               	sbc #$1f
  3236  c2b0 8532               +	sta ficmd
  3237  c2b2 6433               	stz ficmd+1
  3238  c2b4 48                 	pha
  3239  c2b5 bd011c             	lda FI_LINE+1,x		; the second letter: only O matters (o and O, and nothing
  3240  c2b8 29df               	and #$df		; else, AND $DF to O)
  3241  c2ba 8534               	sta ficmd2
  3242  c2bc 6435               	stz ficmd2+1
  3243  c2be 68                 	pla
  3244  c2bf c900               	cmp #0
  3245  c2c1 f016               	beq .arg
  3246  c2c3 bd001c             -	lda FI_LINE,x
  3247  c2c6 f011               	beq .arg
  3248  c2c8 c920               	cmp #' '
  3249  c2ca f003               	beq +
  3250  c2cc e8                 	inx
  3251  c2cd 80f4               	bra -
  3252                          +
  3253  c2cf bd001c             -	lda FI_LINE,x
  3254  c2d2 c920               	cmp #' '
  3255  c2d4 d003               	bne .arg
  3256  c2d6 e8                 	inx
  3257  c2d7 80f6               	bra -
  3258  c2d9 a00000             .arg	ldy #0
  3259  c2dc bd001c             -	lda FI_LINE,x
  3260  c2df f007               	beq +
  3261  c2e1 c8                 	iny
  3262  c2e2 99001d             	sta FI_ARG,y
  3263  c2e5 e8                 	inx
  3264  c2e6 80f4               	bra -
  3265                          +
  3266  c2e8 c00000             -	cpy #0			; (trailing spaces off)
  3267  c2eb f00a               	beq +
  3268  c2ed b9001d             	lda FI_ARG,y
  3269  c2f0 c920               	cmp #' '
  3270  c2f2 d003               	bne +
  3271  c2f4 88                 	dey
  3272  c2f5 80f1               	bra -
  3273  c2f7 98                 +	tya
  3274  c2f8 8d001d             	sta FI_ARG
  3275  c2fb c220               	+A16
  3276  c2fd a532               	lda ficmd
  3277  c2ff f08d               	beq .cmd
  3278  c301 c94f00             	cmp #'O'
  3279  c304 d006               	bne +
  3280  c306 20abc3             	jsr fionline
  3281  c309 4c8ec2             	jmp .cmd
  3282  c30c c95000             +	cmp #'P'
  3283  c30f d006               	bne +
  3284  c311 2054c4             	jsr fiprefix
  3285  c314 4c8ec2             	jmp .cmd
  3286  c317 c94300             +	cmp #'C'
  3287  c31a d013               	bne ++
  3288  c31c a634               	ldx ficmd2		; CO...: COPY; C, CA...: catalog
  3289  c31e e04f00             	cpx #'O'
  3290  c321 d006               	bne +
  3291  c323 207bc5             	jsr ficopycmd
  3292  c326 4c8ec2             	jmp .cmd
  3293  c329 20c0c4             +	jsr ficcmd
  3294  c32c 4c8ec2             	jmp .cmd
  3295  c32f c94400             ++	cmp #'D'
  3296  c332 d006               	bne +
  3297  c334 20f7c5             	jsr fidelete
  3298  c337 4c8ec2             	jmp .cmd
  3299  c33a c95200             +	cmp #'R'
  3300  c33d d006               	bne +
  3301  c33f 2054c5             	jsr firename
  3302  c342 4c8ec2             	jmp .cmd
  3303  c345 c95300             +	cmp #'S'
  3304  c348 d006               	bne +
  3305  c34a 2085c5             	jsr fisavecmd
  3306  c34d 4c8ec2             	jmp .cmd
  3307  c350 c94c00             +	cmp #'L'
  3308  c353 d006               	bne +
  3309  c355 20cbc5             	jsr filoadcmd
  3310  c358 4c8ec2             	jmp .cmd
  3311  c35b c95400             +	cmp #'T'
  3312  c35e d013               	bne ++
  3313  c360 a634               	ldx ficmd2		; TY...: TYPE (show a file); T: set its type
  3314  c362 e05900             	cpx #'Y'
  3315  c365 d006               	bne +
  3316  c367 200ecc             	jsr fityshow
  3317  c36a 4c8ec2             	jmp .cmd
  3318  c36d 20a3c5             +	jsr fitypecmd
  3319  c370 4c8ec2             	jmp .cmd
  3320  c373 c94800             ++	cmp #'H'
  3321  c376 d006               	bne +
  3322  c378 2013cc             	jsr fihexcmd
  3323  c37b 4c8ec2             	jmp .cmd
  3324  c37e c94d00             +	cmp #'M'
  3325  c381 d006               	bne +
  3326  c383 201ec5             	jsr fimkdir
  3327  c386 4c8ec2             	jmp .cmd
  3328  c389 c93f00             +	cmp #'?'
  3329  c38c d009               	bne +
  3330  c38e a90ad32003d2       	+PUTS fihelp
  3331  c394 4c8ec2             	jmp .cmd
  3332  c397 c95100             +	cmp #'Q'
  3333  c39a f009               	beq .quit
  3334  c39c a9fad52003d2       	+PUTS fiunknown
  3335  c3a2 4c8ec2             	jmp .cmd
  3336  c3a5 ab                 .quit	plb
  3337  c3a6 2b                 	pld
  3338  c3a7 7a                 	ply
  3339  c3a8 fa                 	plx
  3340  c3a9 28                 	plp
  3341  c3aa 6b                 	rtl
  3342                          
  3343                          	!zone fionline
  3344                          fionline			; O: the volumes online
  3345  c3ab a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
  3346  c3ae a90000             	lda #0			; device 0 with an error starts with one too)
  3347  c3b1 9f00a017           -	sta FI_IOBUF,x
  3348  c3b5 ca                 	dex
  3349  c3b6 ca                 	dex
  3350  c3b7 10f8               	bpl -
  3351  c3b9 e220               	+A8
  3352  c3bb a902               	lda #2
  3353  c3bd 8d501c             	sta FI_PARM
  3354  c3c0 9c511c             	stz FI_PARM+1
  3355  c3c3 c220               	+A16
  3356  c3c5 a900a0             	lda #FI_IOBUF & $ffff
  3357  c3c8 8d521c             	sta FI_PARM+2
  3358  c3cb a91700             	lda #FI_IOBUF >> 16
  3359  c3ce 8d541c             	sta FI_PARM+4
  3360  c3d1 2200ac1dc5501c00   	+MLI $c5
  3361  c3d9 9003               	bcc +
  3362  c3db 4cdac4             	jmp fierror
  3363  c3de a20000             +	ldx #0
  3364  c3e1 a91000             	lda #16
  3365  c3e4 852a               	sta fit1
  3366  c3e6 bf00a017           .rec	lda FI_IOBUF,x
  3367  c3ea 29ff00             	and #$00ff
  3368  c3ed d00a               	bne +
  3369  c3ef bf01a017           	lda FI_IOBUF+1,x
  3370  c3f3 29ff00             	and #$00ff
  3371  c3f6 d001               	bne +
  3372  c3f8 60                 	rts
  3373  c3f9 8628               +	stx fit0
  3374  c3fb bf00a017           	lda FI_IOBUF,x
  3375  c3ff 4a                 	lsr
  3376  c400 4a                 	lsr
  3377  c401 4a                 	lsr
  3378  c402 4a                 	lsr
  3379  c403 2024d2             	jsr fihexdig
  3380  c406 a92000             	lda #' '
  3381  c409 20e0d1             	jsr fiputc
  3382  c40c 20e0d1             	jsr fiputc
  3383  c40f a628               	ldx fit0
  3384  c411 bf00a017           	lda FI_IOBUF,x
  3385  c415 290f00             	and #$000f
  3386  c418 f016               	beq .err
  3387  c41a 852c               	sta fit2
  3388  c41c a92f00             	lda #'/'
  3389  c41f 20e0d1             	jsr fiputc
  3390  c422 e8                 -	inx
  3391  c423 bf00a017           	lda FI_IOBUF,x
  3392  c427 20e0d1             	jsr fiputc
  3393  c42a c62c               	dec fit2
  3394  c42c d0f4               	bne -
  3395  c42e 8015               	bra .nl
  3396  c430 a922d62003d2       .err	+PUTS fierrpar
  3397  c436 a628               	ldx fit0
  3398  c438 bf01a017           	lda FI_IOBUF+1,x
  3399  c43c 201bd2             	jsr fihex8
  3400  c43f a92900             	lda #')'
  3401  c442 20e0d1             	jsr fiputc
  3402  c445 20edd1             .nl	jsr ficr
  3403  c448 a528               	lda fit0
  3404  c44a 18                 	clc
  3405  c44b 691000             	adc #16
  3406  c44e aa                 	tax
  3407  c44f c62a               	dec fit1
  3408  c451 d093               	bne .rec
  3409  c453 60                 	rts
  3410                          
  3411                          	!zone fiprefix
  3412                          fiprefix			; P [path]: set the prefix, or show it
  3413  c454 ad001d             	lda FI_ARG
  3414  c457 29ff00             	and #$00ff
  3415  c45a d028               	bne .set
  3416  c45c a9b41c             	lda #FI_FULL
  3417  c45f 2090c4             	jsr figetpfx
  3418  c462 adb41c             	lda FI_FULL
  3419  c465 29ff00             	and #$00ff
  3420  c468 d007               	bne +
  3421  c46a a917d62003d2       	+PUTS finopfx
  3422  c470 60                 	rts
  3423  c471 8528               +	sta fit0
  3424  c473 a20000             	ldx #0
  3425  c476 bdb51c             -	lda FI_FULL+1,x
  3426  c479 20e0d1             	jsr fiputc
  3427  c47c e8                 	inx
  3428  c47d e428               	cpx fit0
  3429  c47f d0f5               	bne -
  3430  c481 4cedd1             	jmp ficr
  3431  c484 a9001d             .set	lda #FI_ARG
  3432  c487 20a8c4             	jsr fisetpfx
  3433  c48a 9003               	bcc +
  3434  c48c 4cdac4             	jmp fierror
  3435  c48f 60                 +	rts
  3436                          
  3437                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
  3438  c490 8d511c             	sta FI_PARM+1
  3439  c493 9c531c             	stz FI_PARM+3
  3440  c496 e220               	+A8
  3441  c498 a901               	lda #1
  3442  c49a 8d501c             	sta FI_PARM
  3443  c49d c220               	+A16
  3444  c49f 2200ac1dc7501c00   	+MLI $c7
  3445  c4a7 60                 	rts
  3446                          
  3447                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
  3448  c4a8 8d511c             	sta FI_PARM+1
  3449  c4ab 9c531c             	stz FI_PARM+3
  3450  c4ae e220               	+A8
  3451  c4b0 a901               	lda #1
  3452  c4b2 8d501c             	sta FI_PARM
  3453  c4b5 c220               	+A16
  3454  c4b7 2200ac1dc6501c00   	+MLI $c6
  3455  c4bf 60                 	rts
  3456                          
  3457                          	!zone ficcmd
  3458                          ficcmd				; C [path]: catalog
  3459  c4c0 6416               	stz ficpath
  3460  c4c2 6418               	stz ficpath+2
  3461  c4c4 ad001d             	lda FI_ARG
  3462  c4c7 29ff00             	and #$00ff
  3463  c4ca f005               	beq +
  3464  c4cc a9001d             	lda #FI_ARG
  3465  c4cf 8516               	sta ficpath
  3466  c4d1 203dce             +	jsr fidocat
  3467  c4d4 f003               	beq +
  3468  c4d6 4cdac4             	jmp fierror
  3469  c4d9 60                 +	rts
  3470                          
  3471                          	!zone fierror
  3472                          fierror				; "Error $xx: the message"
  3473  c4da 29ff00             	and #$00ff
  3474  c4dd 8528               	sta fit0
  3475  c4df a92bd62003d2       	+PUTS fierrtxt
  3476  c4e5 a528               	lda fit0
  3477  c4e7 201bd2             	jsr fihex8
  3478  c4ea a93a00             	lda #':'
  3479  c4ed 20e0d1             	jsr fiputc
  3480  c4f0 a92000             	lda #' '
  3481  c4f3 20e0d1             	jsr fiputc
  3482  c4f6 a20000             	ldx #0
  3483  c4f9 bf64d71d           .l	lda+3 CBL+fierrtab,x	; (code, message, 0) ..., 0
  3484  c4fd 29ff00             	and #$00ff
  3485  c500 f011               	beq .found			; (the end: "error")
  3486  c502 c528               	cmp fit0
  3487  c504 f00d               	beq .found
  3488  c506 e8                 -	inx
  3489  c507 bf64d71d           	lda+3 CBL+fierrtab,x
  3490  c50b 29ff00             	and #$00ff
  3491  c50e d0f6               	bne -
  3492  c510 e8                 	inx
  3493  c511 80e6               	bra .l
  3494  c513 8a                 .found	txa
  3495  c514 18                 	clc
  3496  c515 6965d7             	adc #fierrtab+1
  3497  c518 2003d2             	jsr fiputs
  3498  c51b 4cedd1             	jmp ficr
  3499                          
  3500                          ; ---------------------------------------------------------------- D, R, CO, S, L, T
  3501                          
  3502                          fimkdir				; M path: make a directory
  3503  c51e ad001d             	lda FI_ARG
  3504  c521 29ff00             	and #$00ff
  3505  c524 f076               	beq fibad
  3506  c526 a90700             	lda #7				; CREATE
  3507  c529 8d501c             	sta FI_PARM
  3508  c52c a9001d             	lda #FI_ARG
  3509  c52f 8d511c             	sta FI_PARM+1
  3510  c532 9c531c             	stz FI_PARM+3			; (the path's bank: 0)
  3511  c535 a9c30f             	lda #$0fc3			; access $C3, file type $0F (DIR)
  3512  c538 8d541c             	sta FI_PARM+4
  3513  c53b 9c561c             	stz FI_PARM+6			; aux type
  3514  c53e a90d00             	lda #$000d			; storage type $0D, then the date and time: now
  3515  c541 8d581c             	sta FI_PARM+8
  3516  c544 9c5a1c             	stz FI_PARM+10
  3517  c547 9c5b1c             	stz FI_PARM+11
  3518  c54a 2200ac1dc0501c00   	+MLI $c0
  3519  c552 8042               	bra fidone
  3520                          
  3521                          firename			; R old new: rename (in the same directory)
  3522  c554 2055c6             	jsr fisplit
  3523  c557 b043               	bcs fibad
  3524  c559 a90200             	lda #2
  3525  c55c 8d501c             	sta FI_PARM
  3526  c55f a9001d             	lda #FI_ARG
  3527  c562 8d511c             	sta FI_PARM+1
  3528  c565 9c531c             	stz FI_PARM+3
  3529  c568 a9601d             	lda #FI_ARG2
  3530  c56b 8d541c             	sta FI_PARM+4
  3531  c56e 9c561c             	stz FI_PARM+6
  3532  c571 2200ac1dc2501c00   	+MLI $c2
  3533  c579 801b               	bra fidone
  3534                          
  3535                          ficopycmd			; CO from to: copy a file
  3536  c57b 2055c6             	jsr fisplit
  3537  c57e b01c               	bcs fibad
  3538  c580 20e8c9             	jsr ficopy
  3539  c583 8011               	bra fidone
  3540                          
  3541                          fisavecmd			; S path addr len [TYPE=xx]: save memory as a file (BIN)
  3542  c585 2029c7             	jsr fipathnums
  3543  c588 b012               	bcs fibad
  3544  c58a a536               	lda finct
  3545  c58c c90200             	cmp #2
  3546  c58f d00b               	bne fibad
  3547  c591 2093c8             	jsr fibsave
  3548  c594 8000               	bra fidone
  3549                          
  3550  c596 9003               fidone	bcc +			; carry set: print the error in A
  3551  c598 4cdac4             	jmp fierror
  3552  c59b 60                 +	rts
  3553                          
  3554  c59c a9aad52003d2       fibad	+PUTS fiq		; the wrong arguments
  3555  c5a2 60                 	rts
  3556                          
  3557                          fitypecmd			; T path type: set a file's type (type: xx or TYPE=xx)
  3558  c5a3 2029c7             	jsr fipathnums
  3559  c5a6 b0f4               	bcs fibad
  3560  c5a8 a542               	lda fihastype
  3561  c5aa f006               	beq +
  3562  c5ac a536               	lda finct		; TYPE=xx, and no number
  3563  c5ae d0ec               	bne fibad
  3564  c5b0 8014               	bra ++
  3565  c5b2 a536               +	lda finct		; one number, $00-$FF
  3566  c5b4 c90100             	cmp #1
  3567  c5b7 d0e3               	bne fibad
  3568  c5b9 a53a               	lda fiaddr+2
  3569  c5bb d0df               	bne fibad
  3570  c5bd a538               	lda fiaddr
  3571  c5bf c90001             	cmp #$0100
  3572  c5c2 b0d8               	bcs fibad
  3573  c5c4 8540               	sta fitype
  3574  c5c6 20cbca             ++	jsr fisettype
  3575  c5c9 80cb               	bra fidone
  3576                          
  3577                          filoadcmd			; L path addr: load a file into memory
  3578  c5cb 2029c7             	jsr fipathnums
  3579  c5ce b0cc               	bcs fibad
  3580  c5d0 a536               	lda finct
  3581  c5d2 c90100             	cmp #1
  3582  c5d5 d0c5               	bne fibad
  3583  c5d7 203ac9             	jsr fibload
  3584  c5da b0ba               	bcs fidone
  3585  c5dc a9bed52003d2       	+PUTS filoaded		; "Loaded $LLLLLL bytes at $AAAAAA"
  3586  c5e2 a23c00             	ldx #filen
  3587  c5e5 2084c8             	jsr fihex24
  3588  c5e8 a9c7d52003d2       	+PUTS fibytesat
  3589  c5ee a23800             	ldx #fiaddr
  3590  c5f1 2084c8             	jsr fihex24
  3591  c5f4 4cedd1             	jmp ficr
  3592                          
  3593                          	!zone fidelete
  3594                          fidelete			; D path: delete a file or an empty directory, after asking
  3595  c5f7 ad001d             	lda FI_ARG
  3596  c5fa 29ff00             	and #$00ff
  3597  c5fd d003               	bne +
  3598  c5ff 4c9cc5             	jmp fibad
  3599  c602 852c               +	sta fit2
  3600  c604 a9add52003d2       	+PUTS fidelq
  3601  c60a a20000             	ldx #0
  3602  c60d bd011d             -	lda FI_ARG+1,x
  3603  c610 20e0d1             	jsr fiputc
  3604  c613 e8                 	inx
  3605  c614 e42c               	cpx fit2
  3606  c616 d0f5               	bne -
  3607  c618 a9b5d52003d2       	+PUTS fiynq
  3608  c61e 209ed2             	jsr figetline
  3609  c621 a20000             	ldx #0
  3610  c624 bd001c             -	lda FI_LINE,x
  3611  c627 29ff00             	and #$00ff
  3612  c62a c92000             	cmp #' '
  3613  c62d d003               	bne +
  3614  c62f e8                 	inx
  3615  c630 80f2               	bra -
  3616  c632 092000             +	ora #$20		; (Y and y, and nothing else, OR $20 to y)
  3617  c635 c97900             	cmp #'y'
  3618  c638 d01a               	bne +
  3619  c63a a90100             	lda #1			; DESTROY
  3620  c63d 8d501c             	sta FI_PARM
  3621  c640 a9001d             	lda #FI_ARG
  3622  c643 8d511c             	sta FI_PARM+1
  3623  c646 9c531c             	stz FI_PARM+3
  3624  c649 2200ac1dc1501c00   	+MLI $c1
  3625  c651 4c96c5             	jmp fidone
  3626  c654 60                 +	rts
  3627                          
  3628                          	!zone fisplit
  3629                          fisplit				; split FI_ARG at its first space(s): FI_ARG = what's before,
  3630  c655 ad001d             	lda FI_ARG		; FI_ARG2 = what's after. Carry set if there aren't two parts
  3631  c658 29ff00             	and #$00ff
  3632  c65b 8528               	sta fit0		; the length
  3633  c65d a20000             	ldx #0
  3634  c660 e428               .s	cpx fit0
  3635  c662 b03c               	bcs .no			; no space: there's no second part
  3636  c664 bd011d             	lda FI_ARG+1,x
  3637  c667 29ff00             	and #$00ff
  3638  c66a c92000             	cmp #' '
  3639  c66d f003               	beq +
  3640  c66f e8                 	inx
  3641  c670 80ee               	bra .s
  3642  c672 8a                 +	txa			; (the argument has no leading spaces: X isn't 0)
  3643  c673 e220               	+A8
  3644  c675 8d001d             	sta FI_ARG
  3645  c678 c220               	+A16
  3646  c67a e8                 -	inx			; (trailing spaces are gone: something follows)
  3647  c67b bd011d             	lda FI_ARG+1,x
  3648  c67e 29ff00             	and #$00ff
  3649  c681 c92000             	cmp #' '
  3650  c684 f0f4               	beq -
  3651  c686 a00100             	ldy #1
  3652  c689 e220               	+A8
  3653  c68b bd011d             -	lda FI_ARG+1,x
  3654  c68e 99601d             	sta FI_ARG2,y
  3655  c691 c8                 	iny
  3656  c692 e8                 	inx
  3657  c693 e428               	cpx fit0
  3658  c695 90f4               	bcc -
  3659  c697 88                 	dey
  3660  c698 98                 	tya
  3661  c699 8d601d             	sta FI_ARG2
  3662  c69c c220               	+A16
  3663  c69e 18                 	clc
  3664  c69f 60                 	rts
  3665  c6a0 38                 .no	sec
  3666  c6a1 60                 	rts
  3667                          
  3668                          	!zone finametype
  3669                          finametype			; a file type's name at FI_ARG+1,X: TXT, BIN, BAS, SYS ... (the
  3670  c6a2 9b                 	txy			; catalog's names, any case), a whole word -> A = the type, X
  3671  c6a3 98                 	tya			; past it, carry clear. Carry set (X kept) if it isn't one
  3672  c6a4 18                 	clc
  3673  c6a5 690300             	adc #3
  3674  c6a8 c528               	cmp fit0
  3675  c6aa f00d               	beq .w			; three characters left
  3676  c6ac b065               	bcs .no
  3677  c6ae b9041d             	lda FI_ARG+4,y		; a longer word?
  3678  c6b1 29ff00             	and #$00ff
  3679  c6b4 c92000             	cmp #' '
  3680  c6b7 d05a               	bne .no
  3681  c6b9 a20000             .w	ldx #0
  3682  c6bc e03800             .e	cpx #fitypesend - fitypes
  3683  c6bf f052               	beq .no
  3684  c6c1 bf2dd71d           	lda+3 CBL+fitypes+1,x
  3685  c6c5 29ff00             	and #$00ff
  3686  c6c8 8544               	sta fiv
  3687  c6ca b9011d             	lda FI_ARG+1,y
  3688  c6cd 2018c7             	jsr .up
  3689  c6d0 c544               	cmp fiv
  3690  c6d2 d039               	bne .nx
  3691  c6d4 bf2ed71d           	lda+3 CBL+fitypes+2,x
  3692  c6d8 29ff00             	and #$00ff
  3693  c6db 8544               	sta fiv
  3694  c6dd b9021d             	lda FI_ARG+2,y
  3695  c6e0 2018c7             	jsr .up
  3696  c6e3 c544               	cmp fiv
  3697  c6e5 d026               	bne .nx
  3698  c6e7 bf2fd71d           	lda+3 CBL+fitypes+3,x
  3699  c6eb 29ff00             	and #$00ff
  3700  c6ee 8544               	sta fiv
  3701  c6f0 b9031d             	lda FI_ARG+3,y
  3702  c6f3 2018c7             	jsr .up
  3703  c6f6 c544               	cmp fiv
  3704  c6f8 d013               	bne .nx
  3705  c6fa 6444               	stz fiv			; found
  3706  c6fc bf2cd71d           	lda+3 CBL+fitypes,x
  3707  c700 29ff00             	and #$00ff
  3708  c703 48                 	pha
  3709  c704 98                 	tya
  3710  c705 18                 	clc
  3711  c706 690300             	adc #3
  3712  c709 aa                 	tax
  3713  c70a 68                 	pla
  3714  c70b 18                 	clc
  3715  c70c 60                 	rts
  3716  c70d e8                 .nx	inx
  3717  c70e e8                 	inx
  3718  c70f e8                 	inx
  3719  c710 e8                 	inx
  3720  c711 80a9               	bra .e
  3721  c713 6444               .no	stz fiv
  3722  c715 bb                 	tyx
  3723  c716 38                 	sec
  3724  c717 60                 	rts
  3725  c718 29ff00             .up	and #$00ff		; A upper case
  3726  c71b c96100             	cmp #'a'
  3727  c71e 9008               	bcc +
  3728  c720 c97b00             	cmp #'z'+1
  3729  c723 b003               	bcs +
  3730  c725 e91f00             	sbc #$1f		; (carry clear: - $20)
  3731  c728 60                 +	rts
  3732                          
  3733                          	!zone fipathnums
  3734                          fipathnums			; FI_ARG as a path, then up to 2 hex numbers ($1234, 1234 or 1234h,
  3735  c729 ad001d             	lda FI_ARG		; up to $FFFFFF) and a TYPE=xx (00-FF, the same forms), separated
  3736  c72c 29ff00             	and #$00ff		; by spaces: the path -> FI_ARG2, the numbers -> fiaddr, filen,
  3737  c72f 8528               	sta fit0		; finct = how many; the type -> fitype ($06 if none: fihastype
  3738  c731 a90600             	lda #$06		; 0). Carry set if there's no path, a number isn't one, there
  3739  c734 8540               	sta fitype		; are more than 2, or more than one TYPE=
  3740  c736 6442               	stz fihastype
  3741  c738 a20000             	ldx #0
  3742  c73b e220               	+A8
  3743  c73d e428               -	cpx fit0
  3744  c73f b00d               	bcs +
  3745  c741 bd011d             	lda FI_ARG+1,x
  3746  c744 c920               	cmp #' '
  3747  c746 f006               	beq +
  3748  c748 9d611d             	sta FI_ARG2+1,x
  3749  c74b e8                 	inx
  3750  c74c 80ef               	bra -
  3751  c74e 8a                 +	txa
  3752  c74f 8d601d             	sta FI_ARG2
  3753  c752 c220               	+A16
  3754  c754 e00000             	cpx #0
  3755  c757 d002               	bne +
  3756  c759 38                 	sec			; no path
  3757  c75a 60                 	rts
  3758  c75b 6436               +	stz finct
  3759  c75d 8002               	bra .n
  3760  c75f 18                 .ok	clc
  3761  c760 60                 	rts
  3762  c761 e428               .n	cpx fit0		; spaces
  3763  c763 b0fa               	bcs .ok
  3764  c765 bd011d             	lda FI_ARG+1,x
  3765  c768 29ff00             	and #$00ff
  3766  c76b c92000             	cmp #' '
  3767  c76e d003               	bne .h
  3768  c770 e8                 	inx
  3769  c771 80ee               	bra .n
  3770  c773 20a2c6             .h	jsr finametype		; a type's name on its own: as TYPE=name
  3771  c776 b010               	bcs .h2
  3772  c778 a442               	ldy fihastype
  3773  c77a f002               	beq +
  3774  c77c 38                 	sec			; a second type
  3775  c77d 60                 	rts
  3776  c77e 8540               +	sta fitype
  3777  c780 a90100             	lda #1
  3778  c783 8542               	sta fihastype
  3779  c785 82d9ff             	brl .n
  3780  c788 642c               .h2	stz fit2		; fit2: 0 a number, 1 the type
  3781  c78a 6444               	stz fiv
  3782  c78c 6446               	stz fiv+2
  3783  c78e 642a               	stz fit1		; its digits
  3784  c790 8a                 	txa			; TYPE= (any case)?
  3785  c791 18                 	clc
  3786  c792 690500             	adc #5
  3787  c795 c528               	cmp fit0
  3788  c797 f002               	beq +
  3789  c799 b048               	bcs .num
  3790  c79b 862a               +	stx fit1		; (where the token starts)
  3791  c79d a9d3d5             	lda #fitypeeq
  3792  c7a0 8500               	sta fisp
  3793  c7a2 a91d00             	lda #CBL >> 16
  3794  c7a5 8502               	sta fisp+2
  3795  c7a7 a00000             	ldy #0
  3796  c7aa bd011d             -	lda FI_ARG+1,x
  3797  c7ad 29df00             	and #$00df
  3798  c7b0 8544               	sta fiv
  3799  c7b2 b700               	lda [fisp],y
  3800  c7b4 29df00             	and #$00df
  3801  c7b7 c544               	cmp fiv
  3802  c7b9 d022               	bne .notype
  3803  c7bb e8                 	inx
  3804  c7bc c8                 	iny
  3805  c7bd c00500             	cpy #5
  3806  c7c0 d0e8               	bne -
  3807  c7c2 6444               	stz fiv
  3808  c7c4 642a               	stz fit1
  3809  c7c6 a542               	lda fihastype
  3810  c7c8 d058               	bne .no			; a second TYPE=
  3811  c7ca e62c               	inc fit2
  3812  c7cc 20a2c6             	jsr finametype		; TYPE=name
  3813  c7cf b019               	bcs .dol
  3814  c7d1 8540               	sta fitype
  3815  c7d3 a90100             	lda #1
  3816  c7d6 8542               	sta fihastype
  3817  c7d8 642c               	stz fit2
  3818  c7da 8284ff             	brl .n
  3819  c7dd 6444               .notype	stz fiv			; (a number: back to the token's start)
  3820  c7df a62a               	ldx fit1
  3821  c7e1 642a               	stz fit1
  3822  c7e3 a536               .num	lda finct
  3823  c7e5 c90200             	cmp #2
  3824  c7e8 f038               	beq .no			; a third number
  3825  c7ea bd011d             .dol	lda FI_ARG+1,x
  3826  c7ed 29ff00             	and #$00ff
  3827  c7f0 c92400             	cmp #'$'
  3828  c7f3 d001               	bne .d
  3829  c7f5 e8                 	inx
  3830  c7f6 e428               .d	cpx fit0
  3831  c7f8 b05c               	bcs .de
  3832  c7fa bd011d             	lda FI_ARG+1,x
  3833  c7fd 29ff00             	and #$00ff
  3834  c800 c92000             	cmp #' '
  3835  c803 f051               	beq .de
  3836  c805 c96100             	cmp #'a'
  3837  c808 9003               	bcc +
  3838  c80a e92000             	sbc #$20
  3839  c80d c94800             +	cmp #'H'		; a final h
  3840  c810 d012               	bne .dg
  3841  c812 e8                 	inx
  3842  c813 e428               	cpx fit0
  3843  c815 b03f               	bcs .de
  3844  c817 bd011d             	lda FI_ARG+1,x
  3845  c81a 29ff00             	and #$00ff
  3846  c81d c92000             	cmp #' '
  3847  c820 f034               	beq .de
  3848  c822 38                 .no	sec
  3849  c823 60                 	rts
  3850  c824 38                 .dg	sec
  3851  c825 e93000             	sbc #'0'
  3852  c828 90f8               	bcc .no
  3853  c82a c90a00             	cmp #10
  3854  c82d 900d               	bcc .dv
  3855  c82f e90700             	sbc #'A'-'0'-10
  3856  c832 c90a00             	cmp #10
  3857  c835 90eb               	bcc .no
  3858  c837 c91000             	cmp #16
  3859  c83a b0e6               	bcs .no
  3860  c83c a00400             .dv	ldy #4
  3861  c83f 0644               -	asl fiv
  3862  c841 2646               	rol fiv+2
  3863  c843 88                 	dey
  3864  c844 d0f9               	bne -
  3865  c846 0544               	ora fiv
  3866  c848 8544               	sta fiv
  3867  c84a a546               	lda fiv+2
  3868  c84c c90001             	cmp #$0100
  3869  c84f b0d1               	bcs .no			; past $FFFFFF
  3870  c851 e62a               	inc fit1
  3871  c853 e8                 	inx
  3872  c854 80a0               	bra .d
  3873  c856 a52a               .de	lda fit1
  3874  c858 f0c8               	beq .no			; no digits
  3875  c85a a52c               	lda fit2
  3876  c85c f012               	beq .nm
  3877  c85e a546               	lda fiv+2		; the type: $00-$FF
  3878  c860 d0c0               	bne .no
  3879  c862 a544               	lda fiv
  3880  c864 c90001             	cmp #$0100
  3881  c867 b0b9               	bcs .no
  3882  c869 8540               	sta fitype
  3883  c86b e642               	inc fihastype
  3884  c86d 4c61c7             	jmp .n
  3885  c870 a536               .nm	lda finct
  3886  c872 0a                 	asl
  3887  c873 0a                 	asl
  3888  c874 a8                 	tay
  3889  c875 a544               	lda fiv
  3890  c877 993812             	sta+2 FIDP+fiaddr,y
  3891  c87a a546               	lda fiv+2
  3892  c87c 993a12             	sta+2 FIDP+fiaddr+2,y
  3893  c87f e636               	inc finct
  3894  c881 4c61c7             	jmp .n
  3895                          
  3896                          fihex24				; the 24 bit number at the direct page address X, in hex
  3897  c884 b502               	lda 2,x
  3898  c886 201bd2             	jsr fihex8
  3899  c889 b501               	lda 1,x
  3900  c88b 201bd2             	jsr fihex8
  3901  c88e b500               	lda 0,x
  3902  c890 4c1bd2             	jmp fihex8
  3903                          
  3904                          	!zone fibsave
  3905                          fibsave				; S: save filen bytes at fiaddr as the file FI_ARG2, of type
  3906  c893 6448               	stz fikref1		; fitype (aux type: the address' low 16 bits). A file of that
  3907  c895 644a               	stz fikref2		; name and type is replaced; a directory or another type: $4A.
  3908  c897 209ecb             	jsr fiendchk		; Past $200000: $56
  3909  c89a a95600             	lda #$56
  3910  c89d 9001               	bcc +
  3911  c89f 60                 	rts
  3912  c8a0 a2601d             +	ldx #FI_ARG2		; is it there?
  3913  c8a3 2035cb             	jsr figetinfo
  3914  c8a6 9006               	bcc .there
  3915  c8a8 c94600             	cmp #$46
  3916  c8ab f023               	beq .make
  3917  c8ad 60                 	rts
  3918  c8ae adb81d             .there	lda FI_INFO+8
  3919  c8b1 29ff00             	and #$00ff
  3920  c8b4 c90d00             	cmp #$0d
  3921  c8b7 b00a               	bcs .e4a		; a directory or a volume
  3922  c8b9 adb51d             	lda FI_INFO+5
  3923  c8bc 29ff00             	and #$00ff
  3924  c8bf c540               	cmp fitype
  3925  c8c1 f005               	beq +
  3926  c8c3 a94a00             .e4a	lda #$4a
  3927  c8c6 38                 	sec
  3928  c8c7 60                 	rts
  3929  c8c8 a2601d             +	ldx #FI_ARG2		; DESTROY the old one
  3930  c8cb 2026cb             	jsr fidestroy
  3931  c8ce b05c               	bcs .x
  3932  c8d0 a90700             .make	lda #7			; CREATE it: aux type = the address, dated now
  3933  c8d3 a2601d             	ldx #FI_ARG2
  3934  c8d6 201ccb             	jsr fiparm
  3935  c8d9 a540               	lda fitype
  3936  c8db eb                 	xba
  3937  c8dc 09c300             	ora #$00c3
  3938  c8df 8d541c             	sta FI_PARM+4
  3939  c8e2 a538               	lda fiaddr
  3940  c8e4 8d561c             	sta FI_PARM+6
  3941  c8e7 a90100             	lda #$0001
  3942  c8ea 8d581c             	sta FI_PARM+8
  3943  c8ed 9c591c             	stz FI_PARM+9
  3944  c8f0 9c5b1c             	stz FI_PARM+11
  3945  c8f3 2200ac1dc0501c00   	+MLI $c0
  3946  c8fb b02f               	bcs .x
  3947  c8fd a2601d             	ldx #FI_ARG2
  3948  c900 a900a0             	lda #FI_IOBUF & $ffff
  3949  c903 204acb             	jsr fiopen
  3950  c906 b025               	bcs fiundo
  3951  c908 854a               	sta fikref2
  3952  c90a 20b6cb             	jsr fistart		; WRITE it, 32K at a time
  3953  c90d a554               -	lda firest
  3954  c90f 0556               	ora firest+2
  3955  c911 f014               	beq +
  3956  c913 a64a               	ldx fikref2
  3957  c915 20c7cb             	jsr fipiece
  3958  c918 2200ac1dcb501c00   	+MLI $cb
  3959  c920 b00b               	bcs fiundo
  3960  c922 20eccb             	jsr fiadvance
  3961  c925 80e6               	bra -
  3962  c927 206ccb             +	jsr ficlose
  3963  c92a b001               	bcs fiundo
  3964  c92c 60                 .x	rts
  3965                          
  3966                          fiundo				; (S, CO) close what's open and delete the file FI_ARG2
  3967  c92d 48                 	pha			; with carry set and A = the error (in A)
  3968  c92e 206ccb             	jsr ficlose
  3969  c931 a2601d             	ldx #FI_ARG2
  3970  c934 2026cb             	jsr fidestroy
  3971  c937 68                 	pla
  3972  c938 38                 	sec
  3973  c939 60                 	rts
  3974                          
  3975                          	!zone fibload
  3976                          fibload				; L: load the file FI_ARG2 at fiaddr (all of it): filen = its
  3977  c93a 6448               	stz fikref1		; length. Past $200000, or (some of it) into the MLI's and
  3978  c93c 644a               	stz fikref2		; the filer's memory ($1000-$1FFF) or the I/O buffer: $56
  3979  c93e a2601d             	ldx #FI_ARG2
  3980  c941 2035cb             	jsr figetinfo
  3981  c944 9001               	bcc +
  3982  c946 60                 	rts
  3983  c947 adb81d             +	lda FI_INFO+8
  3984  c94a 29ff00             	and #$00ff
  3985  c94d c90d00             	cmp #$0d
  3986  c950 9004               	bcc +
  3987  c952 a94b00             	lda #$4b		; a directory or a volume
  3988  c955 60                 	rts
  3989  c956 a2601d             +	ldx #FI_ARG2
  3990  c959 a900a0             	lda #FI_IOBUF & $ffff
  3991  c95c 204acb             	jsr fiopen
  3992  c95f 9001               	bcc +
  3993  c961 60                 	rts
  3994  c962 8548               +	sta fikref1
  3995  c964 a90200             	lda #2			; GET_EOF -> filen
  3996  c967 8d501c             	sta FI_PARM
  3997  c96a a548               	lda fikref1
  3998  c96c 8d511c             	sta FI_PARM+1
  3999  c96f 2200ac1dd1501c00   	+MLI $d1
  4000  c977 b064               	bcs .c
  4001  c979 ad521c             	lda FI_PARM+2
  4002  c97c 853c               	sta filen
  4003  c97e ad541c             	lda FI_PARM+4
  4004  c981 29ff00             	and #$00ff
  4005  c984 853e               	sta filen+2
  4006  c986 209ecb             	jsr fiendchk		; where it goes: in memory,
  4007  c989 a95600             	lda #$56
  4008  c98c b04f               	bcs .c
  4009  c98e a53c               	lda filen
  4010  c990 053e               	ora filen+2
  4011  c992 f029               	beq .rd
  4012  c994 a54c               	lda fitop		; and clear of what's in use: fitop = the last byte. As
  4013  c996 d002               	bne +			; all the limits are on $100 boundaries, the page numbers
  4014  c998 c64e               	dec fitop+2		; (fiaddr+1, fitop+1) are compared
  4015  c99a c64c               +	dec fitop
  4016  c99c a539               	lda fiaddr+1		; [$1000, $2000)
  4017  c99e c92000             	cmp #$0020
  4018  c9a1 b007               	bcs +
  4019  c9a3 a54d               	lda fitop+1
  4020  c9a5 c91000             	cmp #$0010
  4021  c9a8 b00e               	bcs .bad
  4022  c9aa a539               +	lda fiaddr+1		; [$17A000, $17A400)
  4023  c9ac c9a417             	cmp #(FI_IOBUF + 1024) >> 8
  4024  c9af b00c               	bcs .rd
  4025  c9b1 a54d               	lda fitop+1
  4026  c9b3 c9a017             	cmp #FI_IOBUF >> 8
  4027  c9b6 9005               	bcc .rd
  4028  c9b8 a95600             .bad	lda #$56
  4029  c9bb 8020               	bra .c
  4030  c9bd 20b6cb             .rd	jsr fistart		; READ it, 32K at a time
  4031  c9c0 a554               -	lda firest
  4032  c9c2 0556               	ora firest+2
  4033  c9c4 f01e               	beq .done
  4034  c9c6 a648               	ldx fikref1
  4035  c9c8 20c7cb             	jsr fipiece
  4036  c9cb 2200ac1dca501c00   	+MLI $ca
  4037  c9d3 b008               	bcs .c
  4038  c9d5 20eccb             	jsr fiadvance
  4039  c9d8 d0e6               	bne -
  4040  c9da a94c00             	lda #$4c		; (nothing came: it's shorter than it was)
  4041  c9dd 48                 .c	pha			; close it, keep the error
  4042  c9de 206ccb             	jsr ficlose
  4043  c9e1 68                 	pla
  4044  c9e2 38                 	sec
  4045  c9e3 60                 .x	rts
  4046  c9e4 206ccb             .done	jsr ficlose
  4047  c9e7 60                 	rts
  4048                          
  4049                          	!zone ficopy
  4050                          ficopy				; CO: copy the file FI_ARG to FI_ARG2 (which mustn't be there:
  4051  c9e8 6448               	stz fikref1		; $47) with the same contents, types, access and dates. A
  4052  c9ea 644a               	stz fikref2		; directory can't be copied ($4B). If anything goes wrong once
  4053  c9ec a2001d             	ldx #FI_ARG		; the copy exists, it's closed and deleted again
  4054  c9ef 2035cb             	jsr figetinfo
  4055  c9f2 9001               	bcc +
  4056  c9f4 60                 	rts
  4057  c9f5 adb81d             +	lda FI_INFO+8
  4058  c9f8 29ff00             	and #$00ff
  4059  c9fb c90d00             	cmp #$0d
  4060  c9fe 9004               	bcc +
  4061  ca00 a94b00             	lda #$4b		; a directory or a volume
  4062  ca03 60                 	rts
  4063  ca04 a90700             +	lda #7			; CREATE the copy: unlocked, the source's types and
  4064  ca07 a2601d             	ldx #FI_ARG2		; creation date
  4065  ca0a 201ccb             	jsr fiparm
  4066  ca0d adb41d             	lda FI_INFO+4
  4067  ca10 2900ff             	and #$ff00
  4068  ca13 09c300             	ora #$00c3
  4069  ca16 8d541c             	sta FI_PARM+4
  4070  ca19 adb61d             	lda FI_INFO+6
  4071  ca1c 8d561c             	sta FI_PARM+6
  4072  ca1f a90100             	lda #$0001
  4073  ca22 8d581c             	sta FI_PARM+8
  4074  ca25 adbf1d             	lda FI_INFO+15
  4075  ca28 8d591c             	sta FI_PARM+9
  4076  ca2b adc11d             	lda FI_INFO+17
  4077  ca2e 8d5b1c             	sta FI_PARM+11
  4078  ca31 2200ac1dc0501c00   	+MLI $c0
  4079  ca39 9001               	bcc +			; (nothing made yet: there's nothing to undo)
  4080  ca3b 60                 	rts
  4081  ca3c a2001d             +	ldx #FI_ARG		; OPEN both
  4082  ca3f a900a0             	lda #FI_IOBUF & $ffff
  4083  ca42 204acb             	jsr fiopen
  4084  ca45 b04a               	bcs .undo
  4085  ca47 8548               	sta fikref1
  4086  ca49 a2601d             	ldx #FI_ARG2
  4087  ca4c a900a4             	lda #FI_IOBUF2 & $ffff
  4088  ca4f 204acb             	jsr fiopen
  4089  ca52 b03d               	bcs .undo
  4090  ca54 854a               	sta fikref2
  4091  ca56 a900a8             	lda #FI_KBUF & $ffff
  4092  ca59 8550               	sta fiptr
  4093  ca5b a91700             	lda #FI_KBUF >> 16
  4094  ca5e 8552               	sta fiptr+2
  4095  ca60 6456               	stz firest+2
  4096  ca62 a90010             .rd	lda #FIBUFSZ		; READ a piece of the source,
  4097  ca65 8554               	sta firest
  4098  ca67 a648               	ldx fikref1
  4099  ca69 20c7cb             	jsr fipiece
  4100  ca6c 2200ac1dca501c00   	+MLI $ca
  4101  ca74 9007               	bcc +
  4102  ca76 c94c00             	cmp #$4c
  4103  ca79 f019               	beq .done
  4104  ca7b 8014               	bra .undo
  4105  ca7d ad571c             +	lda FI_PARM+7		; and WRITE what came
  4106  ca80 8554               	sta firest
  4107  ca82 a64a               	ldx fikref2
  4108  ca84 20c7cb             	jsr fipiece
  4109  ca87 2200ac1dcb501c00   	+MLI $cb
  4110  ca8f 90d1               	bcc .rd
  4111  ca91 4c2dc9             .undo	jmp fiundo
  4112  ca94 206ccb             .done	jsr ficlose
  4113  ca97 b0f8               	bcs .undo
  4114  ca99 a90700             	lda #7			; the source's access, types and modification date
  4115  ca9c a2601d             	ldx #FI_ARG2
  4116  ca9f 201ccb             	jsr fiparm
  4117  caa2 adb41d             	lda FI_INFO+4
  4118  caa5 8d541c             	sta FI_PARM+4
  4119  caa8 adb61d             	lda FI_INFO+6
  4120  caab 8d561c             	sta FI_PARM+6
  4121  caae 9c581c             	stz FI_PARM+8
  4122  cab1 9c591c             	stz FI_PARM+9
  4123  cab4 adbb1d             	lda FI_INFO+11
  4124  cab7 8d5b1c             	sta FI_PARM+11
  4125  caba adbd1d             	lda FI_INFO+13
  4126  cabd 8d5d1c             	sta FI_PARM+13
  4127  cac0 2200ac1dc3501c00   	+MLI $c3
  4128  cac8 b0c7               	bcs .undo
  4129  caca 60                 .x	rts
  4130                          
  4131                          	!zone fisettype
  4132                          fisettype			; T: the file FI_ARG2's type becomes fitype (its access, aux
  4133  cacb a2601d             	ldx #FI_ARG2		; type and modification date kept). A directory or a volume:
  4134  cace 2035cb             	jsr figetinfo		; $4B
  4135  cad1 b048               	bcs .x
  4136  cad3 adb81d             	lda FI_INFO+8
  4137  cad6 29ff00             	and #$00ff
  4138  cad9 c90d00             	cmp #$0d
  4139  cadc 9004               	bcc +
  4140  cade a94b00             	lda #$4b
  4141  cae1 60                 	rts
  4142  cae2 a90700             +	lda #7
  4143  cae5 a2601d             	ldx #FI_ARG2
  4144  cae8 201ccb             	jsr fiparm
  4145  caeb adb41d             	lda FI_INFO+4		; the access, the new type
  4146  caee 29ff00             	and #$00ff
  4147  caf1 8528               	sta fit0
  4148  caf3 a540               	lda fitype
  4149  caf5 eb                 	xba
  4150  caf6 0528               	ora fit0
  4151  caf8 8d541c             	sta FI_PARM+4
  4152  cafb adb61d             	lda FI_INFO+6
  4153  cafe 8d561c             	sta FI_PARM+6
  4154  cb01 9c581c             	stz FI_PARM+8
  4155  cb04 9c591c             	stz FI_PARM+9
  4156  cb07 adbb1d             	lda FI_INFO+11
  4157  cb0a 8d5b1c             	sta FI_PARM+11
  4158  cb0d adbd1d             	lda FI_INFO+13
  4159  cb10 8d5d1c             	sta FI_PARM+13
  4160  cb13 2200ac1dc3501c00   	+MLI $c3
  4161  cb1b 60                 .x	rts
  4162                          
  4163                          	!zone fihelpers
  4164                          fiparm				; FI_PARM: the parameter count A, the pathname X (bank 0)
  4165  cb1c 8d501c             	sta FI_PARM		; (+4 is cleared)
  4166  cb1f 8e511c             	stx FI_PARM+1
  4167  cb22 9c531c             	stz FI_PARM+3
  4168  cb25 60                 	rts
  4169                          
  4170                          fidestroy			; DESTROY the path X (bank 0): carry set, A = the error
  4171  cb26 a90100             	lda #1
  4172  cb29 201ccb             	jsr fiparm
  4173  cb2c 2200ac1dc1501c00   	+MLI $c1
  4174  cb34 60                 	rts
  4175                          
  4176                          figetinfo			; GET_FILE_INFO of the path X (bank 0) into FI_INFO: carry set,
  4177  cb35 a90a00             	lda #$0a		; A = the error
  4178  cb38 8db01d             	sta FI_INFO
  4179  cb3b 8eb11d             	stx FI_INFO+1
  4180  cb3e 9cb31d             	stz FI_INFO+3
  4181  cb41 2200ac1d           	jsl CBL+core_mli
  4182  cb45 c4                 	!byte $c4
  4183  cb46 b01d00             	!24 FI_INFO
  4184  cb49 60                 	rts
  4185                          
  4186                          fiopen				; OPEN the path X (bank 0) with the I/O buffer $17:A -> A = the
  4187  cb4a 48                 	pha			; ref_num, or carry set and A = the error
  4188  cb4b a90300             	lda #3
  4189  cb4e 201ccb             	jsr fiparm
  4190  cb51 68                 	pla
  4191  cb52 8d541c             	sta FI_PARM+4
  4192  cb55 a91700             	lda #FI_IOBUF >> 16
  4193  cb58 8d561c             	sta FI_PARM+6
  4194  cb5b 2200ac1dc8501c00   	+MLI $c8
  4195  cb63 b006               	bcs +
  4196  cb65 ad571c             	lda FI_PARM+7
  4197  cb68 29ff00             	and #$00ff
  4198  cb6b 60                 +	rts
  4199                          
  4200                          ficlose				; CLOSE the files fikref2 and fikref1 (those open): carry set and
  4201  cb6c 6458               	stz fikerr		; A = the first error
  4202  cb6e a64a               	ldx fikref2
  4203  cb70 644a               	stz fikref2
  4204  cb72 2082cb             	jsr .one
  4205  cb75 a648               	ldx fikref1
  4206  cb77 6448               	stz fikref1
  4207  cb79 2082cb             	jsr .one
  4208  cb7c a558               	lda fikerr
  4209  cb7e c90100             	cmp #1
  4210  cb81 60                 	rts
  4211  cb82 f019               .one	beq +			; (Z: X is 0)
  4212  cb84 a90100             	lda #1
  4213  cb87 8d501c             	sta FI_PARM
  4214  cb8a 8e511c             	stx FI_PARM+1
  4215  cb8d 2200ac1dcc501c00   	+MLI $cc
  4216  cb95 9006               	bcc +
  4217  cb97 a658               	ldx fikerr
  4218  cb99 d002               	bne +
  4219  cb9b 8558               	sta fikerr
  4220  cb9d 60                 +	rts
  4221                          
  4222                          fiendchk			; fitop = fiaddr + filen: carry set if it's past $200000
  4223  cb9e a538               	lda fiaddr
  4224  cba0 18                 	clc
  4225  cba1 653c               	adc filen
  4226  cba3 854c               	sta fitop
  4227  cba5 a53a               	lda fiaddr+2
  4228  cba7 653e               	adc filen+2
  4229  cba9 854e               	sta fitop+2
  4230  cbab c92000             	cmp #$0020
  4231  cbae d005               	bne +
  4232  cbb0 a54c               	lda fitop
  4233  cbb2 c90100             	cmp #1
  4234  cbb5 60                 +	rts
  4235                          
  4236                          fistart				; fiptr = fiaddr, firest = filen
  4237  cbb6 a538               	lda fiaddr
  4238  cbb8 8550               	sta fiptr
  4239  cbba a53a               	lda fiaddr+2
  4240  cbbc 8552               	sta fiptr+2
  4241  cbbe a53c               	lda filen
  4242  cbc0 8554               	sta firest
  4243  cbc2 a53e               	lda filen+2
  4244  cbc4 8556               	sta firest+2
  4245  cbc6 60                 	rts
  4246                          
  4247                          fipiece				; FI_PARM for a READ or WRITE of the ref_num X: the next piece
  4248  cbc7 a90400             	lda #4			; (firest, up to 32K) at fiptr
  4249  cbca 8d501c             	sta FI_PARM
  4250  cbcd 8e511c             	stx FI_PARM+1
  4251  cbd0 a550               	lda fiptr
  4252  cbd2 8d521c             	sta FI_PARM+2
  4253  cbd5 a552               	lda fiptr+2
  4254  cbd7 8d541c             	sta FI_PARM+4
  4255  cbda a556               	lda firest+2
  4256  cbdc d007               	bne +
  4257  cbde a554               	lda firest
  4258  cbe0 c90180             	cmp #$8001
  4259  cbe3 9003               	bcc ++
  4260  cbe5 a90080             +	lda #$8000
  4261  cbe8 8d551c             ++	sta FI_PARM+5
  4262  cbeb 60                 	rts
  4263                          
  4264                          fiadvance			; past the piece moved: fiptr += the trans_count, firest -= it;
  4265  cbec a550               	lda fiptr		; A = the trans_count (Z if it's 0)
  4266  cbee 18                 	clc
  4267  cbef 6d571c             	adc FI_PARM+7
  4268  cbf2 8550               	sta fiptr
  4269  cbf4 a552               	lda fiptr+2
  4270  cbf6 690000             	adc #0
  4271  cbf9 8552               	sta fiptr+2
  4272  cbfb a554               	lda firest
  4273  cbfd 38                 	sec
  4274  cbfe ed571c             	sbc FI_PARM+7
  4275  cc01 8554               	sta firest
  4276  cc03 a556               	lda firest+2
  4277  cc05 e90000             	sbc #0
  4278  cc08 8556               	sta firest+2
  4279  cc0a ad571c             	lda FI_PARM+7
  4280  cc0d 60                 	rts
  4281                          
  4282                          ; ---------------------------------------------------------------- TYPE, HEXDUMP
  4283                          
  4284                          	!zone fishow
  4285                          fityshow			; TYPE path: show a file as text
  4286  cc0e a90000             	lda #0
  4287  cc11 8003               	bra +
  4288                          fihexcmd			; H path (HEXDUMP): show a file in hex
  4289  cc13 a90100             	lda #1
  4290  cc16 855a               +	sta fishex
  4291  cc18 ad001d             	lda FI_ARG
  4292  cc1b 29ff00             	and #$00ff
  4293  cc1e d003               	bne +
  4294  cc20 4c9cc5             	jmp fibad
  4295  cc23 2029cc             +	jsr fishowfile
  4296  cc26 4c96c5             	jmp fidone
  4297                          
  4298                          fishowfile			; TYPE (fishex 0) or HEXDUMP (fishex 1) the file FI_ARG, a screen
  4299  cc29 6448               	stz fikref1		; at a time ("-- press space to continue --": any other key
  4300  cc2b 644a               	stz fikref2		; stops). TYPE shows it as text (bit 7 ignored; a return or a
  4301  cc2d 645c               	stz firow		; line feed starts a new line, a return then a line feed is
  4302  cc2f 645e               	stz ficol		; one; other control characters are dots); HEXDUMP as an
  4303  cc31 6464               	stz filastcr		; offset, 16 bytes in hex and as text (8, no text, in 40
  4304  cc33 6466               	stz fihn		; columns). Carry set and A = the error
  4305  cc35 6468               	stz fioff
  4306  cc37 646a               	stz fioff+2
  4307  cc39 a95000             	lda #80
  4308  cc3c 8562               	sta fiscrw
  4309  cc3e a92100             	lda #33
  4310  cc41 8560               	sta firows
  4311  cc43 af20fc1b           	lda FI_VIDMODE
  4312  cc47 29ff00             	and #$00ff
  4313  cc4a c90800             	cmp #8
  4314  cc4d d00a               	bne +
  4315  cc4f a92800             	lda #40
  4316  cc52 8562               	sta fiscrw
  4317  cc54 a91000             	lda #16
  4318  cc57 8560               	sta firows
  4319  cc59 a2001d             +	ldx #FI_ARG
  4320  cc5c a900a0             	lda #FI_IOBUF & $ffff
  4321  cc5f 204acb             	jsr fiopen
  4322  cc62 9001               	bcc +
  4323  cc64 60                 	rts
  4324  cc65 8548               +	sta fikref1
  4325  cc67 a900a8             .rd	lda #FI_KBUF & $ffff	; READ 512 bytes
  4326  cc6a 8550               	sta fiptr
  4327  cc6c a91700             	lda #FI_KBUF >> 16
  4328  cc6f 8552               	sta fiptr+2
  4329  cc71 a90002             	lda #512
  4330  cc74 8554               	sta firest
  4331  cc76 6456               	stz firest+2
  4332  cc78 a648               	ldx fikref1
  4333  cc7a 20c7cb             	jsr fipiece
  4334  cc7d 2200ac1dca501c00   	+MLI $ca
  4335  cc85 901b               	bcc .got
  4336  cc87 c94c00             	cmp #$4c
  4337  cc8a d05c               	bne .c
  4338  cc8c a55a               	lda fishex		; the end: the last part line, or a new line
  4339  cc8e f009               	beq +
  4340  cc90 a566               	lda fihn
  4341  cc92 f051               	beq .ok
  4342  cc94 206ccd             	jsr fihexline
  4343  cc97 804c               	bra .ok
  4344  cc99 a55e               +	lda ficol
  4345  cc9b f048               	beq .ok
  4346  cc9d 2028cd             	jsr fipnl
  4347  cca0 8043               	bra .ok
  4348  cca2 ad571c             .got	lda FI_PARM+7
  4349  cca5 857c               	sta ficnt
  4350  cca7 647e               	stz fiidx
  4351  cca9 a57e               .b	lda fiidx
  4352  ccab c57c               	cmp ficnt
  4353  ccad f0b8               	beq .rd
  4354  ccaf aa                 	tax
  4355  ccb0 bf00a817           	lda+3 FI_KBUF,x
  4356  ccb4 29ff00             	and #$00ff
  4357  ccb7 e67e               	inc fiidx
  4358  ccb9 a65a               	ldx fishex
  4359  ccbb d007               	bne .hx
  4360  ccbd 20efcc             	jsr fitchar
  4361  ccc0 b023               	bcs .ok			; stopped
  4362  ccc2 80e5               	bra .b
  4363  ccc4 a666               .hx	ldx fihn
  4364  ccc6 e220               	+A8
  4365  ccc8 956c               	sta fihl,x
  4366  ccca c220               	+A16
  4367  cccc e8                 	inx
  4368  cccd 8666               	stx fihn
  4369  cccf a91000             	lda #16
  4370  ccd2 a662               	ldx fiscrw
  4371  ccd4 e02800             	cpx #40
  4372  ccd7 d003               	bne +
  4373  ccd9 a90800             	lda #8
  4374  ccdc c566               +	cmp fihn
  4375  ccde d0c9               	bne .b
  4376  cce0 206ccd             	jsr fihexline
  4377  cce3 90c4               	bcc .b
  4378  cce5 4c6ccb             .ok	jmp ficlose		; (its error, if any)
  4379  cce8 48                 .c	pha			; close it, keep the error
  4380  cce9 206ccb             	jsr ficlose
  4381  ccec 68                 	pla
  4382  cced 38                 	sec
  4383  ccee 60                 	rts
  4384                          
  4385                          	!zone fitchar
  4386                          fitchar				; TYPE: show the byte A. Carry set if the reader stopped it
  4387  ccef 297f00             	and #$007f
  4388  ccf2 c90d00             	cmp #$0d
  4389  ccf5 d004               	bne +
  4390  ccf7 8564               	sta filastcr
  4391  ccf9 802d               	bra fipnl
  4392  ccfb c90a00             +	cmp #$0a
  4393  ccfe d008               	bne .c
  4394  cd00 a564               	lda filastcr
  4395  cd02 f024               	beq fipnl
  4396  cd04 6464               	stz filastcr		; (a return, then a line feed)
  4397  cd06 18                 	clc
  4398  cd07 60                 	rts
  4399  cd08 6464               .c	stz filastcr
  4400  cd0a c92000             	cmp #' '
  4401  cd0d 9005               	bcc .dot
  4402  cd0f c97f00             	cmp #$7f
  4403  cd12 d003               	bne +
  4404  cd14 a92e00             .dot	lda #'.'
  4405  cd17 20e0d1             +	jsr fiputc
  4406  cd1a e65e               	inc ficol
  4407  cd1c a55e               	lda ficol
  4408  cd1e c562               	cmp fiscrw
  4409  cd20 9004               	bcc .ok
  4410  cd22 645e               	stz ficol		; the screen wrapped the line
  4411  cd24 8007               	bra fiprow
  4412  cd26 18                 .ok	clc
  4413  cd27 60                 	rts
  4414                          
  4415                          	!zone fipnl
  4416                          fipnl				; a new line, counted (and a pause when the screen is full).
  4417  cd28 20edd1             	jsr ficr		; Carry set if the reader stops
  4418  cd2b 645e               	stz ficol
  4419                          fiprow				; one more row on the screen: at a full screen, "-- press space
  4420  cd2d e65c               	inc firow		; to continue --" and a key: space goes on (carry clear),
  4421  cd2f a55c               	lda firow		; anything else stops (carry set)
  4422  cd31 c560               	cmp firows
  4423  cd33 9035               	bcc .ok
  4424  cd35 645c               	stz firow
  4425  cd37 a9d8d52003d2       	+PUTS fimore
  4426  cd3d 20e6cd             	jsr figetkey
  4427  cd40 48                 	pha
  4428  cd41 a20000             	ldx #0			; rub the prompt out
  4429  cd44 bfd8d51d           -	lda+3 CBL+fimore,x
  4430  cd48 29ff00             	and #$00ff
  4431  cd4b f015               	beq +
  4432  cd4d a90800             	lda #$08
  4433  cd50 20e0d1             	jsr fiputc
  4434  cd53 a92000             	lda #' '
  4435  cd56 20e0d1             	jsr fiputc
  4436  cd59 a90800             	lda #$08
  4437  cd5c 20e0d1             	jsr fiputc
  4438  cd5f e8                 	inx
  4439  cd60 80e2               	bra -
  4440  cd62 68                 +	pla
  4441  cd63 c92000             	cmp #' '
  4442  cd66 f002               	beq .ok
  4443  cd68 38                 	sec
  4444  cd69 60                 	rts
  4445  cd6a 18                 .ok	clc
  4446  cd6b 60                 	rts
  4447                          
  4448                          	!zone fihexline
  4449                          fihexline			; HEXDUMP: the fihn bytes in fihl: "oooooo- hh hh ...  - text"
  4450  cd6c a26800             	ldx #fioff		; and a counted new line; the offset moves on. Carry set if
  4451  cd6f 2084c8             	jsr fihex24		; the reader stopped it
  4452  cd72 a9f7d52003d2       	+PUTS fidash+1
  4453  cd78 a91000             	lda #16			; the bytes on a line
  4454  cd7b a662               	ldx fiscrw
  4455  cd7d e02800             	cpx #40
  4456  cd80 d003               	bne +
  4457  cd82 a90800             	lda #8
  4458  cd85 852a               +	sta fit1
  4459  cd87 a20000             	ldx #0
  4460  cd8a e466               .l	cpx fihn
  4461  cd8c b007               	bcs .pad
  4462  cd8e b56c               	lda fihl,x
  4463  cd90 201bd2             	jsr fihex8
  4464  cd93 8009               	bra .sp
  4465  cd95 a92000             .pad	lda #' '		; (past the end of the file)
  4466  cd98 20e0d1             	jsr fiputc
  4467  cd9b 20e0d1             	jsr fiputc
  4468  cd9e a92000             .sp	lda #' '
  4469  cda1 20e0d1             	jsr fiputc
  4470  cda4 e8                 	inx
  4471  cda5 e42a               	cpx fit1
  4472  cda7 d0e1               	bne .l
  4473  cda9 e00800             	cpx #8			; 40 columns: no text
  4474  cdac f025               	beq .e
  4475  cdae a9f6d52003d2       	+PUTS fidash
  4476  cdb4 a20000             	ldx #0
  4477  cdb7 e466               .t	cpx fihn
  4478  cdb9 b018               	bcs .e
  4479  cdbb b56c               	lda fihl,x
  4480  cdbd 29ff00             	and #$00ff
  4481  cdc0 c92000             	cmp #' '
  4482  cdc3 9005               	bcc .dot
  4483  cdc5 c97f00             	cmp #$7f
  4484  cdc8 9003               	bcc +
  4485  cdca a92e00             .dot	lda #'.'
  4486  cdcd 20e0d1             +	jsr fiputc
  4487  cdd0 e8                 	inx
  4488  cdd1 80e4               	bra .t
  4489  cdd3 a566               .e	lda fihn
  4490  cdd5 18                 	clc
  4491  cdd6 6568               	adc fioff
  4492  cdd8 8568               	sta fioff
  4493  cdda a56a               	lda fioff+2
  4494  cddc 690000             	adc #0
  4495  cddf 856a               	sta fioff+2
  4496  cde1 6466               	stz fihn
  4497  cde3 4c28cd             	jmp fipnl
  4498                          
  4499                          figetkey			; wait for a key -> A
  4500  cde6 e220               	+A8
  4501  cde8 af00fc1b           -	lda FI_KEYQ_SIZE
  4502  cdec f0fa               	beq -
  4503  cdee af01fc1b           	lda FI_KEYQ_WAITING
  4504  cdf2 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  4505  cdf6 c220               	+A16
  4506  cdf8 29ff00             	and #$00ff
  4507  cdfb 60                 	rts
  4508                          
  4509                          ; ---------------------------------------------------------------- CATALOG
  4510                          
  4511                          	!zone ficatalog
  4512                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
  4513  cdfc 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
  4514  cdfd 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
  4515  cdfe c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  4516  ce00 da                 	phx
  4517  ce01 5a                 	phy
  4518  ce02 0b                 	phd
  4519  ce03 8b                 	phb
  4520  ce04 a8                 	tay
  4521  ce05 a90012             	lda #FIDP
  4522  ce08 5b                 	tcd
  4523  ce09 f40000             	pea $0000
  4524  ce0c ab                 	plb
  4525  ce0d ab                 	plb
  4526  ce0e 8416               	sty ficpath
  4527  ce10 8a                 	txa
  4528  ce11 29ff00             	and #$00ff
  4529  ce14 8518               	sta ficpath+2
  4530  ce16 203dce             	jsr fidocat
  4531  ce19 29ff00             	and #$00ff
  4532  ce1c 851a               	sta fierr
  4533  ce1e e220               	+A8			; 1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
  4534  ce20 a309               	lda 9,s
  4535  ce22 297c               	and #$7c
  4536  ce24 a61a               	ldx fierr
  4537  ce26 d004               	bne +
  4538  ce28 0902               	ora #$02
  4539  ce2a 8002               	bra ++
  4540  ce2c 0901               +	ora #$01
  4541  ce2e 8309               ++	sta 9,s
  4542  ce30 c220               	+A16
  4543  ce32 ab                 	plb
  4544  ce33 2b                 	pld
  4545  ce34 7a                 	ply
  4546  ce35 fa                 	plx
  4547  ce36 28                 	plp
  4548  ce37 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
  4549  ce3b 28                 	plp
  4550  ce3c 6b                 	rtl
  4551                          
  4552                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
  4553                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
  4554                          	!zone fidocat
  4555                          fidocat
  4556  ce3d 6424               	stz fishort
  4557  ce3f af20fc1b           	lda FI_VIDMODE
  4558  ce43 29ff00             	and #$00ff
  4559  ce46 c90800             	cmp #$0008
  4560  ce49 d002               	bne +
  4561  ce4b e624               	inc fishort
  4562  ce4d a9701c             +	lda #FI_SAVEPFX
  4563  ce50 2090c4             	jsr figetpfx
  4564  ce53 a516               	lda ficpath
  4565  ce55 0518               	ora ficpath+2
  4566  ce57 d019               	bne .path
  4567  ce59 a24000             	ldx #64			; the prefix
  4568  ce5c bd701c             -	lda FI_SAVEPFX,x
  4569  ce5f 9db41c             	sta FI_FULL,x
  4570  ce62 ca                 	dex
  4571  ce63 ca                 	dex
  4572  ce64 10f6               	bpl -
  4573  ce66 adb41c             	lda FI_FULL
  4574  ce69 29ff00             	and #$00ff
  4575  ce6c d035               	bne .go
  4576  ce6e a94000             	lda #$40		; (no prefix)
  4577  ce71 60                 	rts
  4578  ce72 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
  4579  ce74 8d511c             	sta FI_PARM+1		; the old one back
  4580  ce77 a518               	lda ficpath+2
  4581  ce79 8d531c             	sta FI_PARM+3
  4582  ce7c e220               	+A8
  4583  ce7e a901               	lda #1
  4584  ce80 8d501c             	sta FI_PARM
  4585  ce83 c220               	+A16
  4586  ce85 2200ac1dc6501c00   	+MLI $c6
  4587  ce8d 9001               	bcc +
  4588  ce8f 60                 	rts
  4589  ce90 a9b41c             +	lda #FI_FULL
  4590  ce93 2090c4             	jsr figetpfx
  4591  ce96 a24000             	ldx #64			; the prefix back as it was: copied straight into the
  4592  ce99 bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
  4593  ce9c 9d001a             	sta FI_MLIPFX,x
  4594  ce9f ca                 	dex
  4595  cea0 ca                 	dex
  4596  cea1 10f6               	bpl -
  4597  cea3 adb41c             .go	lda FI_FULL		; the path, without its final /
  4598  cea6 29ff00             	and #$00ff
  4599  cea9 3a                 	dec
  4600  ceaa 8528               	sta fit0
  4601  ceac a20000             	ldx #0
  4602  ceaf e428               -	cpx fit0
  4603  ceb1 f009               	beq +
  4604  ceb3 bdb51c             	lda FI_FULL+1,x
  4605  ceb6 20e0d1             	jsr fiputc
  4606  ceb9 e8                 	inx
  4607  ceba 80f3               	bra -
  4608  cebc 20edd1             +	jsr ficr
  4609  cebf 20edd1             	jsr ficr
  4610  cec2 a933d6             	lda #fihdr80
  4611  cec5 a624               	ldx fishort
  4612  cec7 f003               	beq +
  4613  cec9 a985d6             	lda #fihdr40
  4614  cecc 2003d2             +	jsr fiputs
  4615  cecf 20edd1             	jsr ficr
  4616  ced2 a9b41c             	lda #FI_FULL		; OPEN
  4617  ced5 8d511c             	sta FI_PARM+1
  4618  ced8 9c531c             	stz FI_PARM+3
  4619  cedb a900a0             	lda #FI_IOBUF & $ffff
  4620  cede 8d541c             	sta FI_PARM+4
  4621  cee1 a91700             	lda #FI_IOBUF >> 16
  4622  cee4 8d561c             	sta FI_PARM+6
  4623  cee7 e220               	+A8
  4624  cee9 a903               	lda #3
  4625  ceeb 8d501c             	sta FI_PARM
  4626  ceee c220               	+A16
  4627  cef0 2200ac1dc8501c00   	+MLI $c8
  4628  cef8 9001               	bcc +
  4629  cefa 60                 	rts
  4630  cefb ad571c             +	lda FI_PARM+7
  4631  cefe 29ff00             	and #$00ff
  4632  cf01 8526               	sta firef
  4633  cf03 a90100             	lda #1
  4634  cf06 851c               	sta fifirst
  4635  cf08 a9001e             .rd	lda #FI_DIRBLK		; READ a block
  4636  cf0b 8d521c             	sta FI_PARM+2
  4637  cf0e 9c541c             	stz FI_PARM+4
  4638  cf11 a90002             	lda #512
  4639  cf14 8d551c             	sta FI_PARM+5
  4640  cf17 e220               	+A8
  4641  cf19 a904               	lda #4
  4642  cf1b 8d501c             	sta FI_PARM
  4643  cf1e a526               	lda firef
  4644  cf20 8d511c             	sta FI_PARM+1
  4645  cf23 c220               	+A16
  4646  cf25 2200ac1dca501c00   	+MLI $ca
  4647  cf2d 900b               	bcc +
  4648  cf2f c94c00             	cmp #$4c		; the end; any other error is returned
  4649  cf32 f042               	beq .end
  4650  cf34 48                 	pha
  4651  cf35 2016d0             	jsr .close
  4652  cf38 68                 	pla
  4653  cf39 60                 	rts
  4654  cf3a ad571c             +	lda FI_PARM+7
  4655  cf3d c90002             	cmp #512
  4656  cf40 d034               	bne .end
  4657  cf42 a90100             	lda #1
  4658  cf45 8520               	sta fie
  4659  cf47 a9041e             	lda #FI_DIRBLK+4
  4660  cf4a 851e               	sta fient
  4661  cf4c a51c               	lda fifirst
  4662  cf4e f007               	beq .e
  4663  cf50 e620               	inc fie
  4664  cf52 a92b1e             	lda #FI_DIRBLK+4+39
  4665  cf55 851e               	sta fient
  4666  cf57 b21e               .e	lda (fient)
  4667  cf59 29f000             	and #$00f0
  4668  cf5c f003               	beq +
  4669  cf5e 202dd0             	jsr ficatent
  4670  cf61 a51e               +	lda fient
  4671  cf63 18                 	clc
  4672  cf64 692700             	adc #39
  4673  cf67 851e               	sta fient
  4674  cf69 e620               	inc fie
  4675  cf6b a520               	lda fie
  4676  cf6d c90e00             	cmp #14
  4677  cf70 d0e5               	bne .e
  4678  cf72 641c               	stz fifirst
  4679  cf74 8092               	bra .rd
  4680  cf76 2016d0             .end	jsr .close
  4681  cf79 e220               	+A8			; the volume: "/" and the first name of the path
  4682  cf7b a20100             	ldx #1
  4683  cf7e bdb41c             -	lda FI_FULL,x
  4684  cf81 9d481d             	sta FI_VOLP,x
  4685  cf84 e8                 	inx
  4686  cf85 e01100             	cpx #17
  4687  cf88 f007               	beq +
  4688  cf8a bdb41c             	lda FI_FULL,x
  4689  cf8d c92f               	cmp #'/'
  4690  cf8f d0ed               	bne -
  4691  cf91 ca                 +	dex
  4692  cf92 8a                 	txa
  4693  cf93 8d481d             	sta FI_VOLP
  4694  cf96 c220               	+A16
  4695  cf98 a9481d             	lda #FI_VOLP		; GET_FILE_INFO
  4696  cf9b 8d511c             	sta FI_PARM+1
  4697  cf9e 9c531c             	stz FI_PARM+3
  4698  cfa1 e220               	+A8
  4699  cfa3 a90a               	lda #$0a
  4700  cfa5 8d501c             	sta FI_PARM
  4701  cfa8 c220               	+A16
  4702  cfaa 2200ac1dc4501c00   	+MLI $c4
  4703  cfb2 9001               	bcc +
  4704  cfb4 60                 	rts
  4705  cfb5 20edd1             +	jsr ficr
  4706  cfb8 a524               	lda fishort
  4707  cfba d01d               	bne .short
  4708  cfbc a9acd62003d2       	+PUTS fifree80
  4709  cfc2 20fbcf             	jsr .free
  4710  cfc5 a9b9d62003d2       	+PUTS fiused80
  4711  cfcb 2004d0             	jsr .used
  4712  cfce a9cbd62003d2       	+PUTS fitotal80
  4713  cfd4 2009d0             	jsr .total
  4714  cfd7 801b               	bra .done
  4715  cfd9 a9ded62003d2       .short	+PUTS fifree40
  4716  cfdf 20fbcf             	jsr .free
  4717  cfe2 a9e4d62003d2       	+PUTS fiused40
  4718  cfe8 2004d0             	jsr .used
  4719  cfeb a9ebd62003d2       	+PUTS fitotal40
  4720  cff1 2009d0             	jsr .total
  4721  cff4 20edd1             .done	jsr ficr
  4722  cff7 a90000             	lda #0
  4723  cffa 60                 	rts
  4724  cffb ad561c             .free	lda FI_PARM+6		; total - used
  4725  cffe 38                 	sec
  4726  cfff ed591c             	sbc FI_PARM+9
  4727  d002 8008               	bra .n5
  4728  d004 ad591c             .used	lda FI_PARM+9
  4729  d007 8003               	bra .n5
  4730  d009 ad561c             .total	lda FI_PARM+6
  4731  d00c 8504               .n5	sta finum
  4732  d00e 6406               	stz finum+2
  4733  d010 a90500             	lda #5
  4734  d013 4c54d2             	jmp fiputdec
  4735  d016 e220               .close	+A8			; CLOSE
  4736  d018 a901               	lda #1
  4737  d01a 8d501c             	sta FI_PARM
  4738  d01d a526               	lda firef
  4739  d01f 8d511c             	sta FI_PARM+1
  4740  d022 c220               	+A16
  4741  d024 2200ac1dcc501c00   	+MLI $cc
  4742  d02c 60                 	rts
  4743                          
  4744                          	!zone ficatent
  4745                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
  4746  d02d a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
  4747  d030 b11e               	lda (fient),y
  4748  d032 290200             	and #$0002
  4749  d035 f003               	beq +
  4750  d037 a9f6ff             	lda #' '-'*'
  4751  d03a 18                 +	clc
  4752  d03b 692a00             	adc #'*'
  4753  d03e 20e0d1             	jsr fiputc
  4754  d041 b21e               	lda (fient)		; the name
  4755  d043 290f00             	and #$000f
  4756  d046 8528               	sta fit0
  4757  d048 a00100             	ldy #1
  4758  d04b b11e               -	lda (fient),y
  4759  d04d 20e0d1             	jsr fiputc
  4760  d050 c428               	cpy fit0
  4761  d052 c8                 	iny
  4762  d053 90f6               	bcc -
  4763  d055 a91000             	lda #16
  4764  d058 38                 	sec
  4765  d059 e528               	sbc fit0
  4766  d05b aa                 	tax
  4767  d05c 20f2d1             	jsr fispaces
  4768  d05f a01000             	ldy #$10		; the type
  4769  d062 b11e               	lda (fient),y
  4770  d064 29ff00             	and #$00ff
  4771  d067 8522               	sta fiet
  4772  d069 2003d1             	jsr fitypename
  4773  d06c a92000             	lda #' '
  4774  d06f 20e0d1             	jsr fiputc
  4775  d072 a01300             	ldy #$13		; blocks
  4776  d075 b11e               	lda (fient),y
  4777  d077 8504               	sta finum
  4778  d079 6406               	stz finum+2
  4779  d07b a90600             	lda #6
  4780  d07e 2054d2             	jsr fiputdec
  4781  d081 a524               	lda fishort
  4782  d083 f00f               	beq +
  4783  d085 a92000             	lda #' '
  4784  d088 20e0d1             	jsr fiputc
  4785  d08b a02100             	ldy #$21
  4786  d08e 2037d1             	jsr fidatetext
  4787  d091 4cedd1             	jmp ficr
  4788  d094 a20200             +	ldx #2
  4789  d097 20f2d1             	jsr fispaces
  4790  d09a a02100             	ldy #$21		; modified
  4791  d09d 2037d1             	jsr fidatetext
  4792  d0a0 a20200             	ldx #2
  4793  d0a3 20f2d1             	jsr fispaces
  4794  d0a6 a01800             	ldy #$18		; created
  4795  d0a9 2037d1             	jsr fidatetext
  4796  d0ac a92000             	lda #' '
  4797  d0af 20e0d1             	jsr fiputc
  4798  d0b2 a01500             	ldy #$15		; the end of file
  4799  d0b5 b11e               	lda (fient),y
  4800  d0b7 8504               	sta finum
  4801  d0b9 c8                 	iny
  4802  d0ba c8                 	iny
  4803  d0bb b11e               	lda (fient),y
  4804  d0bd 29ff00             	and #$00ff
  4805  d0c0 8506               	sta finum+2
  4806  d0c2 a90800             	lda #8
  4807  d0c5 2054d2             	jsr fiputdec
  4808  d0c8 a01f00             	ldy #$1f
  4809  d0cb b11e               	lda (fient),y
  4810  d0cd 8528               	sta fit0
  4811  d0cf a522               	lda fiet
  4812  d0d1 c90400             	cmp #$04
  4813  d0d4 d014               	bne +
  4814  d0d6 a9f3d62003d2       	+PUTS fircol
  4815  d0dc a528               	lda fit0
  4816  d0de 8504               	sta finum
  4817  d0e0 6406               	stz finum+2
  4818  d0e2 a90500             	lda #5
  4819  d0e5 2054d2             	jsr fiputdec
  4820  d0e8 8016               	bra .nl
  4821  d0ea c90600             +	cmp #$06
  4822  d0ed d011               	bne .nl
  4823  d0ef a9f8d62003d2       	+PUTS fiacol
  4824  d0f5 a528               	lda fit0
  4825  d0f7 eb                 	xba
  4826  d0f8 201bd2             	jsr fihex8
  4827  d0fb a528               	lda fit0
  4828  d0fd 201bd2             	jsr fihex8
  4829  d100 4cedd1             .nl	jmp ficr
  4830                          
  4831                          	!zone fitypename
  4832                          fitypename			; the type fiet: its 3 letter name, or $hh
  4833  d103 a20000             	ldx #0
  4834  d106 bf2cd71d           .l	lda+3 CBL+fitypes,x
  4835  d10a 29ff00             	and #$00ff
  4836  d10d c522               	cmp fiet
  4837  d10f f014               	beq .found
  4838  d111 e8                 	inx
  4839  d112 e8                 	inx
  4840  d113 e8                 	inx
  4841  d114 e8                 	inx
  4842  d115 e03800             	cpx #14*4
  4843  d118 d0ec               	bne .l
  4844  d11a a92400             	lda #'$'
  4845  d11d 20e0d1             	jsr fiputc
  4846  d120 a522               	lda fiet
  4847  d122 4c1bd2             	jmp fihex8
  4848  d125 a90300             .found	lda #3
  4849  d128 852a               	sta fit1
  4850  d12a e8                 -	inx
  4851  d12b bf2cd71d           	lda+3 CBL+fitypes,x
  4852  d12f 20e0d1             	jsr fiputc
  4853  d132 c62a               	dec fit1
  4854  d134 d0f4               	bne -
  4855  d136 60                 	rts
  4856                          
  4857                          	!zone fidatetext
  4858                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
  4859  d137 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
  4860  d139 852e               	sta fidate
  4861  d13b c8                 	iny
  4862  d13c c8                 	iny
  4863  d13d b11e               	lda (fient),y
  4864  d13f 8530               	sta fitime
  4865  d141 a52e               	lda fidate
  4866  d143 d003               	bne +
  4867  d145 4ccfd1             .none0	jmp .none
  4868  d148 4a                 +	lsr
  4869  d149 4a                 	lsr
  4870  d14a 4a                 	lsr
  4871  d14b 4a                 	lsr
  4872  d14c 4a                 	lsr
  4873  d14d 290f00             	and #$000f
  4874  d150 f0f3               	beq .none0
  4875  d152 c90d00             	cmp #13
  4876  d155 b0ee               	bcs .none0
  4877  d157 852a               	sta fit1		; month
  4878  d159 a52e               	lda fidate
  4879  d15b 291f00             	and #$001f
  4880  d15e 2035d2             	jsr fidec2
  4881  d161 a92d00             	lda #'-'
  4882  d164 20e0d1             	jsr fiputc
  4883  d167 a52a               	lda fit1		; the month's name
  4884  d169 3a                 	dec
  4885  d16a 852c               	sta fit2
  4886  d16c 0a                 	asl
  4887  d16d 652c               	adc fit2
  4888  d16f aa                 	tax
  4889  d170 a90300             	lda #3
  4890  d173 852c               	sta fit2
  4891  d175 bf08d71d           -	lda+3 CBL+fimonths,x
  4892  d179 20e0d1             	jsr fiputc
  4893  d17c e8                 	inx
  4894  d17d c62c               	dec fit2
  4895  d17f d0f4               	bne -
  4896  d181 a92d00             	lda #'-'
  4897  d184 20e0d1             	jsr fiputc
  4898  d187 a52e               	lda fidate
  4899  d189 eb                 	xba
  4900  d18a 4a                 	lsr
  4901  d18b 297f00             	and #$007f
  4902  d18e c96400             	cmp #100
  4903  d191 9003               	bcc +
  4904  d193 e96400             	sbc #100
  4905  d196 2035d2             +	jsr fidec2
  4906  d199 a524               	lda fishort
  4907  d19b f001               	beq +
  4908  d19d 60                 	rts
  4909  d19e a92000             +	lda #' '
  4910  d1a1 20e0d1             	jsr fiputc
  4911  d1a4 a530               	lda fitime
  4912  d1a6 eb                 	xba
  4913  d1a7 29ff00             	and #$00ff
  4914  d1aa c91800             -	cmp #24
  4915  d1ad 9005               	bcc +
  4916  d1af e91800             	sbc #24
  4917  d1b2 80f6               	bra -
  4918  d1b4 2035d2             +	jsr fidec2
  4919  d1b7 a93a00             	lda #':'
  4920  d1ba 20e0d1             	jsr fiputc
  4921  d1bd a530               	lda fitime
  4922  d1bf 29ff00             	and #$00ff
  4923  d1c2 c93c00             -	cmp #60
  4924  d1c5 9005               	bcc +
  4925  d1c7 e93c00             	sbc #60
  4926  d1ca 80f6               	bra -
  4927  d1cc 4c35d2             +	jmp fidec2
  4928  d1cf a9fed62003d2       .none	+PUTS finodate
  4929  d1d5 a524               	lda fishort
  4930  d1d7 d006               	bne +
  4931  d1d9 a20600             	ldx #6
  4932  d1dc 4cf2d1             	jmp fispaces
  4933  d1df 60                 +	rts
  4934                          
  4935                          ; ---------------------------------------------------------------- output
  4936                          
  4937                          	!zone fiputc
  4938                          fiputc				; print A's low byte (A 8 or 16 bits)
  4939  d1e0 08                 	php
  4940  d1e1 e220               	+A8
  4941  d1e3 8f12fc1b           	sta FI_CHAROUT
  4942  d1e7 8f13fc1b           	sta FI_REGISTER
  4943  d1eb 28                 	plp
  4944  d1ec 60                 	rts
  4945                          	!al
  4946                          
  4947  d1ed a90d00             ficr	lda #$0d
  4948  d1f0 80ee               	bra fiputc
  4949                          
  4950                          fispaces			; X spaces (none if X is 0 or negative)
  4951  d1f2 e00000             	cpx #0
  4952  d1f5 f00b               	beq +
  4953  d1f7 3009               	bmi +
  4954  d1f9 a92000             	lda #' '
  4955  d1fc 20e0d1             	jsr fiputc
  4956  d1ff ca                 	dex
  4957  d200 80f0               	bra fispaces
  4958  d202 60                 +	rts
  4959                          
  4960                          fiputs				; print the string at A (this bank, 0 ended)
  4961  d203 8500               	sta fisp
  4962  d205 a91d00             	lda #CBL >> 16
  4963  d208 8502               	sta fisp+2
  4964  d20a a00000             	ldy #0
  4965  d20d b700               -	lda [fisp],y
  4966  d20f 29ff00             	and #$00ff
  4967  d212 f006               	beq +
  4968  d214 20e0d1             	jsr fiputc
  4969  d217 c8                 	iny
  4970  d218 80f3               	bra -
  4971  d21a 60                 +	rts
  4972                          
  4973                          fihex8				; A's low byte in hex
  4974  d21b 48                 	pha
  4975  d21c 4a                 	lsr
  4976  d21d 4a                 	lsr
  4977  d21e 4a                 	lsr
  4978  d21f 4a                 	lsr
  4979  d220 2024d2             	jsr fihexdig
  4980  d223 68                 	pla
  4981                          fihexdig			; the hex digit for A's low 4 bits
  4982  d224 290f00             	and #$000f
  4983  d227 c90a00             	cmp #10
  4984  d22a 9003               	bcc +
  4985  d22c 690600             	adc #6
  4986  d22f 693000             +	adc #'0'
  4987  d232 4ce0d1             	jmp fiputc
  4988                          
  4989                          fidec2				; A (0-99) as two digits
  4990  d235 a20000             	ldx #0
  4991  d238 c90a00             -	cmp #10
  4992  d23b 9006               	bcc +
  4993  d23d e90a00             	sbc #10
  4994  d240 e8                 	inx
  4995  d241 80f5               	bra -
  4996  d243 48                 +	pha
  4997  d244 8a                 	txa
  4998  d245 18                 	clc
  4999  d246 693000             	adc #'0'
  5000  d249 20e0d1             	jsr fiputc
  5001  d24c 68                 	pla
  5002  d24d 18                 	clc
  5003  d24e 693000             	adc #'0'
  5004  d251 4ce0d1             	jmp fiputc
  5005                          
  5006                          	!zone fiputdec
  5007                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
  5008  d254 8514               	sta fiwidth
  5009  d256 a20000             	ldx #0
  5010  d259 2085d2             -	jsr fidiv10
  5011  d25c 9508               	sta fidigs,x
  5012  d25e e8                 	inx
  5013  d25f a504               	lda finum
  5014  d261 0506               	ora finum+2
  5015  d263 d0f4               	bne -
  5016  d265 862c               	stx fit2
  5017  d267 a514               	lda fiwidth
  5018  d269 38                 	sec
  5019  d26a e52c               	sbc fit2
  5020  d26c aa                 	tax
  5021  d26d 20f2d1             	jsr fispaces
  5022  d270 a62c               	ldx fit2
  5023  d272 ca                 -	dex
  5024  d273 b508               	lda fidigs,x
  5025  d275 29ff00             	and #$00ff
  5026  d278 18                 	clc
  5027  d279 693000             	adc #'0'
  5028  d27c 20e0d1             	jsr fiputc
  5029  d27f e00000             	cpx #0
  5030  d282 d0ee               	bne -
  5031  d284 60                 	rts
  5032                          
  5033                          fidiv10				; finum /= 10, A = the remainder
  5034  d285 a90000             	lda #0
  5035  d288 a02000             	ldy #32
  5036  d28b 0604               -	asl finum
  5037  d28d 2606               	rol finum+2
  5038  d28f 2a                 	rol
  5039  d290 c90a00             	cmp #10
  5040  d293 9005               	bcc +
  5041  d295 e90a00             	sbc #10
  5042  d298 e604               	inc finum
  5043  d29a 88                 +	dey
  5044  d29b d0ee               	bne -
  5045  d29d 60                 	rts
  5046                          
  5047                          ; ---------------------------------------------------------------- input
  5048                          
  5049                          	!zone figetline
  5050                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
  5051  d29e a20000             	ldx #0
  5052  d2a1 e220               .l	+A8
  5053  d2a3 af00fc1b           	lda FI_KEYQ_SIZE
  5054  d2a7 f0f8               	beq .l
  5055  d2a9 af01fc1b           	lda FI_KEYQ_WAITING
  5056  d2ad 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  5057  d2b1 c90d               	cmp #$0d
  5058  d2b3 f02d               	beq .cr
  5059  d2b5 c908               	cmp #$08
  5060  d2b7 f012               	beq .bs
  5061  d2b9 c920               	cmp #$20
  5062  d2bb 90e4               	bcc .l
  5063  d2bd e04600             	cpx #70
  5064  d2c0 b0df               	bcs .l
  5065  d2c2 9d001c             	sta FI_LINE,x
  5066  d2c5 20e0d1             	jsr fiputc
  5067  d2c8 e8                 	inx
  5068  d2c9 80d6               	bra .l
  5069  d2cb e00000             .bs	cpx #0
  5070  d2ce f0d1               	beq .l
  5071  d2d0 a908               	lda #$08
  5072  d2d2 20e0d1             	jsr fiputc
  5073  d2d5 a920               	lda #' '
  5074  d2d7 20e0d1             	jsr fiputc
  5075  d2da a908               	lda #$08
  5076  d2dc 20e0d1             	jsr fiputc
  5077  d2df ca                 	dex
  5078  d2e0 80bf               	bra .l
  5079  d2e2 a900               .cr	lda #0
  5080  d2e4 9d001c             	sta FI_LINE,x
  5081  d2e7 c220               	+A16
  5082  d2e9 4cedd1             	jmp ficr
  5083                          
  5084                          ; ---------------------------------------------------------------- text
  5085                          
  5086  d2ec 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
  5087  d303 46494c45523e00     fiprompt	!tx "FILER>", 0
  5088  d30a 4f20202020202020...fihelp		!tx "O                volumes online", $0d
  5089  d32a 50205b706174685d...		!tx "P [path]         set the prefix (P alone shows it)", $0d
  5090  d35d 43205b706174685d...		!tx "C [path]         catalog (the prefix if no path)", $0d
  5091  d38e 4420706174682020...		!tx "D path           delete a file or an empty directory", $0d
  5092  d3c3 52206f6c64206e65...		!tx "R old new        rename (in the same directory)", $0d
  5093  d3f3 4d20706174682020...		!tx "M path           make a directory", $0d
  5094  d415 434f2066726f6d20...		!tx "CO from to       copy a file", $0d
  5095  d432 5320706174682061...		!tx "S path addr len [TYPE=xx]", $0d
  5096  d44c 2020202020202020...		!tx "                 save memory to a file (hex; BIN if no type)", $0d
  5097  d489 2020202020202020...		!tx "                 (types: hex, or TXT BIN BAS SYS DIR VAR REL ...)", $0d
  5098  d4cb 4c20706174682061...		!tx "L path addr      load a file into memory (hex)", $0d
  5099  d4fa 5420706174682074...		!tx "T path type      change a file's type", $0d
  5100  d520 5459207061746820...		!tx "TY path          show a file as text", $0d
  5101  d545 4820706174682020...		!tx "H path           show a file in hex (HEXDUMP)", $0d
  5102  d573 5120202020202020...		!tx "Q                quit", $0d
  5103  d589 3f20202020202020...		!tx "?                these commands", $0d, 0
  5104  d5aa 3f0d00             fiq		!tx "?", $0d, 0
  5105  d5ad 44656c6574652000   fidelq		!tx "Delete ", 0
  5106  d5b5 2028592f4e293f20...fiynq		!tx " (Y/N)? ", 0
  5107  d5be 4c6f616465642024...filoaded	!tx "Loaded $", 0
  5108  d5c7 2062797465732061...fibytesat	!tx " bytes at $", 0
  5109  d5d3 545950453d         fitypeeq	!tx "TYPE="
  5110  d5d8 2d2d207072657373...fimore		!tx "-- press space to continue --", 0
  5111  d5f6 202d2000           fidash		!tx " - ", 0
  5112  d5fa 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
  5113  d617 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
  5114  d622 286572726f722024...fierrpar	!tx "(error $", 0
  5115  d62b 4572726f72202400   fierrtxt	!tx "Error $", 0
  5116  d633 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
  5117  d685 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
  5118  d6ac 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
  5119  d6b9 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
  5120  d6cb 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
  5121  d6de 465245453a00       fifree40	!tx "FREE:", 0
  5122  d6e4 20555345443a00     fiused40	!tx " USED:", 0
  5123  d6eb 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
  5124  d6f3 2020523d00         fircol		!tx "  R=", 0
  5125  d6f8 2020413d2400       fiacol		!tx "  A=$", 0
  5126  d6fe 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
  5127  d708 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
  5128  d72c 04                 fitypes		!byte $04
  5129  d72d 545854             		!tx "TXT"
  5130  d730 06                 		!byte $06
  5131  d731 42494e             		!tx "BIN"
  5132  d734 0f                 		!byte $0f
  5133  d735 444952             		!tx "DIR"
  5134  d738 19                 		!byte $19
  5135  d739 414442             		!tx "ADB"
  5136  d73c 1a                 		!byte $1a
  5137  d73d 415750             		!tx "AWP"
  5138  d740 1b                 		!byte $1b
  5139  d741 415350             		!tx "ASP"
  5140  d744 ef                 		!byte $ef
  5141  d745 504153             		!tx "PAS"
  5142  d748 f0                 		!byte $f0
  5143  d749 434d44             		!tx "CMD"
  5144  d74c fa                 		!byte $fa
  5145  d74d 494e54             		!tx "INT"
  5146  d750 fb                 		!byte $fb
  5147  d751 495652             		!tx "IVR"
  5148  d754 fc                 		!byte $fc
  5149  d755 424153             		!tx "BAS"
  5150  d758 fd                 		!byte $fd
  5151  d759 564152             		!tx "VAR"
  5152  d75c fe                 		!byte $fe
  5153  d75d 52454c             		!tx "REL"
  5154  d760 ff                 		!byte $ff
  5155  d761 535953             		!tx "SYS"
  5156                          fitypesend
  5157  d764 27                 fierrtab	!byte $27
  5158  d765 492f4f206572726f...		!tx "I/O error", 0
  5159  d76f 28                 		!byte $28
  5160  d770 6e6f206465766963...		!tx "no device", 0
  5161  d77a 2b                 		!byte $2b
  5162  d77b 7772697465207072...		!tx "write protected", 0
  5163  d78b 40                 		!byte $40
  5164  d78c 696e76616c696420...		!tx "invalid pathname", 0
  5165  d79d 42                 		!byte $42
  5166  d79e 746f6f206d616e79...		!tx "too many files open", 0
  5167  d7b2 43                 		!byte $43
  5168  d7b3 696e76616c696420...		!tx "invalid reference number", 0
  5169  d7cc 44                 		!byte $44
  5170  d7cd 70617468206e6f74...		!tx "path not found", 0
  5171  d7dc 45                 		!byte $45
  5172  d7dd 766f6c756d65206e...		!tx "volume not found", 0
  5173  d7ee 46                 		!byte $46
  5174  d7ef 66696c65206e6f74...		!tx "file not found", 0
  5175  d7fe 47                 		!byte $47
  5176  d7ff 6475706c69636174...		!tx "duplicate file name", 0
  5177  d813 48                 		!byte $48
  5178  d814 6469736b2066756c...		!tx "disk full", 0
  5179  d81e 49                 		!byte $49
  5180  d81f 766f6c756d652064...		!tx "volume directory full", 0
  5181  d835 4a                 		!byte $4a
  5182  d836 66696c6520747970...		!tx "file type mismatch", 0
  5183  d849 4b                 		!byte $4b
  5184  d84a 756e737570706f72...		!tx "unsupported storage type", 0
  5185  d863 4c                 		!byte $4c
  5186  d864 656e64206f662066...		!tx "end of file", 0
  5187  d870 4d                 		!byte $4d
  5188  d871 706f736974696f6e...		!tx "position out of range", 0
  5189  d887 4e                 		!byte $4e
  5190  d888 6163636573732065...		!tx "access error", 0
  5191  d895 50                 		!byte $50
  5192  d896 66696c6520697320...		!tx "file is open", 0
  5193  d8a3 52                 		!byte $52
  5194  d8a4 6e6f742061205072...		!tx "not a ProDOS volume", 0
  5195  d8b8 56                 		!byte $56
  5196  d8b9 6261642062756666...		!tx "bad buffer address", 0
  5197  d8cc 5a                 		!byte $5a
  5198  d8cd 64616d6167656420...		!tx "damaged volume", 0
  5199  d8dc 00                 		!byte 0
  5200  d8dd 6572726f7200       		!tx "error", 0
  5201                          
  5202                          	!zone core_end
  5203                          core_end
