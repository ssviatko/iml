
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
   189  b000 08                 	php			; the caller's P
   190  b001 18                 	clc
   191  b002 fb                 	xce			; native; C = the caller's E
   192  b003 08                 	php			; (P with C = E, and the caller's widths)
   193  b004 c238               	rep #$38		; 16 bit A/X/Y, binary arithmetic (the caller's D flag comes
   194                          	!al			; back with its P)
   195                          	!rl
   196  b006 da                 	phx
   197  b007 5a                 	phy
   198  b008 0b                 	phd
   199  b009 8b                 	phb
   200                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   201  b00a a90011             	lda #MLIDP
   202  b00d 5b                 	tcd
   203  b00e f40000             	pea $0000
   204  b011 ab                 	plb
   205  b012 ab                 	plb
   206  b013 a5fe               	lda mlimagic
   207  b015 c9a7d5             	cmp #MAGIC
   208  b018 f003               	beq +
   209  b01a 20adb0             	jsr mliinit
   210  b01d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   211  b01f 8508               	sta ret
   212  b021 a30c               	lda 12,s
   213  b023 29ff00             	and #$00ff
   214  b026 850a               	sta ret+2
   215  b028 a30a               	lda 10,s
   216  b02a 18                 	clc
   217  b02b 690400             	adc #4			; return past them
   218  b02e 830a               	sta 10,s
   219  b030 a00100             	ldy #1
   220  b033 b708               	lda [ret],y
   221  b035 29ff00             	and #$00ff
   222  b038 8506               	sta callno
   223  b03a c8                 	iny
   224  b03b b708               	lda [ret],y
   225  b03d 850c               	sta parm
   226  b03f a00400             	ldy #4
   227  b042 b708               	lda [ret],y
   228  b044 29ff00             	and #$00ff
   229  b047 850e               	sta parm+2
   230  b049 a9ffff             	lda #$ffff
   231  b04c 8502               	sta curfcb
   232  b04e a506               	lda callno
   233  b050 38                 	sec
   234  b051 e9c000             	sbc #$c0
   235  b054 9021               	bcc .badcall
   236  b056 c91400             	cmp #$14
   237  b059 b01c               	bcs .badcall
   238  b05b aa                 	tax
   239  b05c e220               	+A8
   240  b05e a70c               	lda [parm]		; the parameter count
   241  b060 df54b11d           	cmp+3 CBL+pcounts,x
   242  b064 c220               	+A16
   243  b066 d014               	bne .badcount
   244  b068 8a                 	txa
   245  b069 0a                 	asl
   246  b06a aa                 	tax
   247  b06b f47eb0             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   248  b06e 3b                 	tsc
   249  b06f 8500               	sta savesp
   250  b071 fc2cb1             	jsr (calltab,x)		; A = the error
   251  b074 7a                 	ply			; (the catch frame)
   252  b075 8008               	bra mli_done
   253                          .badcall
   254  b077 a90100             	lda #$01
   255  b07a 8003               	bra mli_done
   256                          .badcount
   257  b07c a90400             	lda #$04
   258                          
   259                          	!zone mli_done
   260                          mli_done			; A = the error
   261  b07f c230               	+AXY16
   262  b081 29ff00             	and #$00ff
   263  b084 8504               	sta errw
   264  b086 a602               	ldx curfcb		; an FCB that was being worked on goes back
   265  b088 3003               	bmi +
   266  b08a 2025bf             	jsr putfcb
   267  b08d e220               +	+A8			; the caller's P: carry set and Z clear on an error, else
   268  b08f a309               	lda 9,s			; carry clear and Z set; N clear
   269  b091 297c               	and #$7c
   270  b093 a604               	ldx errw
   271  b095 d004               	bne +
   272  b097 0902               	ora #$02
   273  b099 8002               	bra ++
   274  b09b 0901               +	ora #$01
   275  b09d 8309               ++	sta 9,s
   276  b09f c220               	+A16
   277  b0a1 ab                 	plb
   278  b0a2 2b                 	pld
   279  b0a3 7a                 	ply
   280  b0a4 fa                 	plx
   281  b0a5 28                 	plp			; the caller's widths,
   282  b0a6 fb                 	xce			; and mode
   283  b0a7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   284  b0ab 28                 	plp
   285  b0ac 6b                 	rtl
   286                          
   287                          	!zone mliinit
   288                          mliinit				; the first call since power on or reset: nothing open, no prefix
   289  b0ad a2fe00             	ldx #254
   290  b0b0 9e0019             -	stz FCBT,x
   291  b0b3 ca                 	dex
   292  b0b4 ca                 	dex
   293  b0b5 10f9               	bpl -
   294  b0b7 a9a7d5             	lda #MAGIC
   295  b0ba 85fe               	sta mlimagic
   296                          	; (falls into bootprefix)
   297                          
   298                          	!zone bootprefix
   299                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   300  b0bc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   301  b0bf 643c               	stz t4
   302  b0c1 a53c               .d	lda t4
   303  b0c3 8518               	sta io_dev
   304  b0c5 a90200             	lda #2
   305  b0c8 2010b3             	jsr rd_blk_nt
   306  b0cb d008               	bne .next
   307  b0cd a90013             	lda #BLK
   308  b0d0 201cb4             	jsr isvolhdr
   309  b0d3 b00a               	bcs .found
   310  b0d5 e63c               .next	inc t4
   311  b0d7 a53c               	lda t4
   312  b0d9 c91000             	cmp #16
   313  b0dc d0e3               	bne .d
   314  b0de 60                 	rts
   315  b0df e230               .found	+AXY8			; (ep: the header)
   316  b0e1 b222               	lda (ep)
   317  b0e3 290f               	and #$0f
   318  b0e5 aa                 	tax
   319  b0e6 e8                 	inx
   320  b0e7 e8                 	inx
   321  b0e8 8e001a             	stx PREFIX
   322  b0eb a92f               	lda #'/'
   323  b0ed 8d011a             	sta PREFIX+1
   324  b0f0 9d001a             	sta PREFIX,x
   325  b0f3 a001               	ldy #1
   326  b0f5 98                 -	tya
   327  b0f6 1a                 	inc
   328  b0f7 cd001a             	cmp PREFIX
   329  b0fa f008               	beq +
   330  b0fc b122               	lda (ep),y
   331  b0fe 99011a             	sta PREFIX+1,y
   332  b101 c8                 	iny
   333  b102 80f1               	bra -
   334  b104 c230               +	+AXY16
   335  b106 60                 	rts
   336                          
   337                          	!zone throw
   338                          throw				; A = the error: back to the innermost catch (with A = the error)
   339  b107 c230               	+AXY16
   340  b109 29ff00             	and #$00ff
   341  b10c a600               	ldx savesp
   342  b10e 9a                 	txs
   343  b10f 60                 	rts
   344                          
   345                          	!zone trycall
   346                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   347  b110 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   348  b112 48                 	pha
   349  b113 f422b1             	pea .caught-1
   350  b116 3b                 	tsc
   351  b117 8500               	sta savesp
   352  b119 2029b1             	jsr .go
   353  b11c aa                 	tax
   354  b11d 68                 	pla			; (the catch frame)
   355  b11e 68                 	pla
   356  b11f 8500               	sta savesp
   357  b121 8a                 	txa
   358  b122 60                 	rts
   359                          .caught
   360  b123 aa                 	tax
   361  b124 68                 	pla
   362  b125 8500               	sta savesp
   363  b127 8a                 	txa
   364  b128 60                 	rts
   365                          .go
   366  b129 6c2011             	jmp (DPB+tryvec)
   367                          
   368                          	!zone calltab
   369                          calltab
   370  b12c 3ab82aba9cba08bd...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   371  b13a c5be4bbf44c03dc3...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   372  b14a 64c57ec571c544c6...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   373                          	!zone pcounts
   374                          pcounts
   375  b154 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   376                          
   377                          ; ---------------------------------------------------------------- little helpers
   378                          
   379                          	!zone getptr
   380                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   381  b168 b70c               	lda [parm],y		; the 3 byte pointer there into it
   382  b16a 9500               	sta 0,x
   383  b16c c8                 	iny
   384  b16d c8                 	iny
   385  b16e b70c               	lda [parm],y
   386  b170 29ff00             	and #$00ff
   387  b173 9502               	sta 2,x
   388  b175 60                 	rts
   389                          
   390                          	!zone entoff
   391  b176 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   392                          	!zone bitmask
   393  b190 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   394                          
   395                          	!zone setep
   396                          setep				; ep = entry X (1-13) of the block at A (entry())
   397  b198 853e               	sta t5
   398  b19a 8a                 	txa
   399  b19b 0a                 	asl
   400  b19c aa                 	tax
   401  b19d bf74b11d           	lda CBL+entoff-2,x
   402  b1a1 18                 	clc
   403  b1a2 653e               	adc t5
   404  b1a4 8522               	sta ep
   405  b1a6 60                 	rts
   406                          
   407                          	!zone copyent
   408                          copyent				; ENT = the entry at ep
   409  b1a7 e220               	+A8
   410  b1a9 a00000             	ldy #0
   411  b1ac b122               -	lda (ep),y
   412  b1ae 99cc1a             	sta ENT,y
   413  b1b1 c8                 	iny
   414  b1b2 c02700             	cpy #39
   415  b1b5 d0f5               	bne -
   416  b1b7 c220               	+A16
   417  b1b9 60                 	rts
   418                          
   419                          	!zone zent
   420                          zent				; zero the entry at ep
   421  b1ba e220               	+A8
   422  b1bc a900               	lda #0
   423  b1be a02600             	ldy #38
   424  b1c1 9122               -	sta (ep),y
   425  b1c3 88                 	dey
   426  b1c4 10fb               	bpl -
   427  b1c6 c220               	+A16
   428  b1c8 60                 	rts
   429                          
   430                          	!zone clrname
   431                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   432  b1c9 e220               	+A8
   433  b1cb a900               	lda #0
   434  b1cd a00f00             	ldy #15
   435  b1d0 9122               -	sta (ep),y
   436  b1d2 88                 	dey
   437  b1d3 d0fb               	bne -
   438  b1d5 c220               	+A16
   439  b1d7 60                 	rts
   440                          
   441                          	!zone putname
   442                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   443  b1d8 e220               	+A8
   444  b1da b500               	lda 0,x
   445  b1dc f00f               	beq +
   446  b1de 8534               	sta t0
   447  b1e0 a00100             	ldy #1
   448  b1e3 b501               -	lda 1,x
   449  b1e5 9122               	sta (ep),y
   450  b1e7 e8                 	inx
   451  b1e8 c8                 	iny
   452  b1e9 c634               	dec t0
   453  b1eb d0f6               	bne -
   454  b1ed c220               +	+A16
   455  b1ef 60                 	rts
   456                          
   457                          	!zone putwhen
   458                          putwhen				; when (date, time) into the entry at ep, +Y
   459  b1f0 a5a0               	lda when
   460  b1f2 9122               	sta (ep),y
   461  b1f4 c8                 	iny
   462  b1f5 c8                 	iny
   463  b1f6 a5a2               	lda when+2
   464  b1f8 9122               	sta (ep),y
   465  b1fa 60                 	rts
   466                          
   467                          	!zone zblk
   468                          zblk				; zero BLK / BLK2
   469  b1fb a2fe01             	ldx #510
   470  b1fe 9e0013             -	stz BLK,x
   471  b201 ca                 	dex
   472  b202 ca                 	dex
   473  b203 10f9               	bpl -
   474  b205 60                 	rts
   475                          	!zone zblk2
   476                          zblk2
   477  b206 a2fe01             	ldx #510
   478  b209 9e0015             -	stz BLK2,x
   479  b20c ca                 	dex
   480  b20d ca                 	dex
   481  b20e 10f9               	bpl -
   482  b210 60                 	rts
   483                          
   484                          	!zone dirtyor
   485                          dirtyor				; f_dirty |= A
   486  b211 e220               	+A8
   487  b213 0546               	ora f_dirty
   488  b215 8546               	sta f_dirty
   489  b217 c220               	+A16
   490  b219 60                 	rts
   491                          	!zone dirtyand
   492                          dirtyand			; f_dirty &= A
   493  b21a e220               	+A8
   494  b21c 2546               	and f_dirty
   495  b21e 8546               	sta f_dirty
   496  b220 c220               	+A16
   497  b222 60                 	rts
   498                          
   499                          	!zone div512
   500                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   501  b223 a5d2               	lda dv1
   502  b225 0a                 	asl
   503  b226 0a                 	asl
   504  b227 0a                 	asl
   505  b228 0a                 	asl
   506  b229 0a                 	asl
   507  b22a 0a                 	asl
   508  b22b 0a                 	asl
   509  b22c 85d2               	sta dv1
   510  b22e a5d0               	lda dv0
   511  b230 eb                 	xba
   512  b231 29ff00             	and #$00ff
   513  b234 4a                 	lsr
   514  b235 05d2               	ora dv1
   515  b237 60                 	rts
   516                          
   517                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   518                          ; day, hour << 8 | minute)
   519                          	!zone stamp
   520                          stamp
   521  b238 e220               	+A8
   522  b23a 8fb2fc1b           	sta IOC_UPDATE
   523  b23e c220               	+A16
   524  b240 afaffc1b           	lda IOC_YEAR
   525  b244 c96400             -	cmp #100
   526  b247 9005               	bcc +
   527  b249 e96400             	sbc #100
   528  b24c 80f6               	bra -
   529  b24e eb                 +	xba
   530  b24f 2900ff             	and #$ff00
   531  b252 0a                 	asl
   532  b253 85d4               	sta s0
   533  b255 afadfc1b           	lda IOC_MONTH
   534  b259 29ff00             	and #$00ff
   535  b25c 1a                 	inc
   536  b25d 0a                 	asl
   537  b25e 0a                 	asl
   538  b25f 0a                 	asl
   539  b260 0a                 	asl
   540  b261 0a                 	asl
   541  b262 05d4               	ora s0
   542  b264 85d4               	sta s0
   543  b266 afaefc1b           	lda IOC_DOM
   544  b26a 29ff00             	and #$00ff
   545  b26d 05d4               	ora s0
   546  b26f 85a0               	sta when
   547  b271 afaafc1b           	lda IOC_HOUR		; hour, then minute
   548  b275 eb                 	xba
   549  b276 85a2               	sta when+2
   550  b278 60                 	rts
   551                          
   552                          ; ---------------------------------------------------------------- block I/O
   553                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   554                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27 ($27 and
   555                          ; $2B, write protected, stay)
   556                          
   557                          	!as
   558                          	!zone blkset
   559                          blkset				; (8 bit A)
   560  b279 a518               	lda io_dev
   561  b27b 8f92fc1b           	sta IOB_DEVICE
   562  b27f a51a               	lda io_blk
   563  b281 8f93fc1b           	sta IOB_BLOCK
   564  b285 a51b               	lda io_blk+1
   565  b287 8f94fc1b           	sta IOB_BLOCK+1
   566  b28b a51c               	lda io_buf
   567  b28d 8f95fc1b           	sta IOB_ADDRESS
   568  b291 a51d               	lda io_buf+1
   569  b293 8f96fc1b           	sta IOB_ADDRESS+1
   570  b297 a51e               	lda io_buf+2
   571  b299 8f97fc1b           	sta IOB_ADDRESS+2
   572  b29d a900               	lda #0
   573  b29f 8f98fc1b           	sta IOB_ADDRESS+3
   574  b2a3 60                 	rts
   575                          	!zone blkread
   576                          blkread
   577  b2a4 e220               	+A8
   578  b2a6 2079b2             	jsr blkset
   579  b2a9 8f90fc1b           	sta IOB_READ
   580  b2ad 8009               	bra blkerr
   581                          	!zone blkwrite
   582                          blkwrite
   583  b2af e220               	+A8
   584  b2b1 2079b2             	jsr blkset
   585  b2b4 8f91fc1b           	sta IOB_WRITE
   586                          	!zone blkerr
   587                          blkerr
   588  b2b8 af99fc1b           	lda IOB_ERROR
   589  b2bc f00e               	beq ++
   590  b2be c9e9               	cmp #$e9
   591  b2c0 d004               	bne +
   592  b2c2 a928               	lda #$28
   593  b2c4 8006               	bra ++
   594  b2c6 c9ea               +	cmp #$ea
   595  b2c8 d002               	bne ++
   596  b2ca a927               	lda #$27
   597  b2cc c220               ++	+A16
   598  b2ce 29ff00             	and #$00ff
   599  b2d1 60                 	rts
   600                          
   601                          	!zone rdb
   602  b2d2 20a4b2             rdb	jsr blkread
   603  b2d5 f0034c07b1         	+THROWNZ
   604  b2da 60                 	rts
   605                          	!zone wrb
   606  b2db 20afb2             wrb	jsr blkwrite
   607  b2de f0034c07b1         	+THROWNZ
   608  b2e3 60                 	rts
   609                          
   610                          	!zone bufblk
   611                          bufblk				; io_blk = A, io_buf = BLK
   612  b2e4 a20013             	ldx #BLK
   613                          	!zone bufx
   614  b2e7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   615  b2e9 861c               	stx io_buf
   616  b2eb 641e               	stz io_buf+2
   617  b2ed 60                 	rts
   618                          
   619                          	!zone rd_blk
   620  b2ee 20e4b2             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   621  b2f1 80df               	bra rdb
   622                          	!zone wr_blk
   623  b2f3 20e4b2             wr_blk	jsr bufblk
   624  b2f6 80e3               	bra wrb
   625                          	!zone rd_blk2
   626  b2f8 a20015             rd_blk2	ldx #BLK2
   627  b2fb 20e7b2             	jsr bufx
   628  b2fe 80d2               	bra rdb
   629                          	!zone wr_blk2
   630  b300 a20015             wr_blk2	ldx #BLK2
   631  b303 20e7b2             	jsr bufx
   632  b306 80d3               	bra wrb
   633                          	!zone rd_vblk
   634  b308 a20017             rd_vblk	ldx #VBLK
   635  b30b 20e7b2             	jsr bufx
   636  b30e 80c2               	bra rdb
   637                          	!zone rd_blk_nt
   638                          rd_blk_nt			; (A = the error, not thrown)
   639  b310 20e4b2             	jsr bufblk
   640  b313 4ca4b2             	jmp blkread
   641                          
   642                          ; ---------------------------------------------------------------- paths
   643                          
   644                          	!zone goodname
   645                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   646                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   647                          	!rs
   648  b316 a560               	lda name
   649  b318 f029               	beq .no
   650  b31a c910               	cmp #16
   651  b31c b025               	bcs .no
   652  b31e a201               	ldx #1
   653  b320 b560               .l	lda name,x
   654  b322 c941               	cmp #'A'
   655  b324 9004               	bcc .nl
   656  b326 c95b               	cmp #'Z'+1
   657  b328 9010               	bcc .next
   658  b32a e001               .nl	cpx #1
   659  b32c f015               	beq .no
   660  b32e c92e               	cmp #'.'
   661  b330 f008               	beq .next
   662  b332 c930               	cmp #'0'
   663  b334 900d               	bcc .no
   664  b336 c93a               	cmp #'9'+1
   665  b338 b009               	bcs .no
   666  b33a e460               .next	cpx name
   667  b33c f003               	beq .yes
   668  b33e e8                 	inx
   669  b33f 80df               	bra .l
   670  b341 38                 .yes	sec
   671  b342 60                 	rts
   672  b343 18                 .no	clc
   673  b344 60                 	rts
   674                          	!al
   675                          	!rl
   676                          
   677                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   678                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   679                          	!zone fullpath
   680                          fullpath
   681  b345 e230               	+AXY8
   682  b347 a710               	lda [pp]
   683  b349 f004               	beq .bad1
   684  b34b c941               	cmp #65
   685  b34d 9003               	bcc +
   686  b34f 4ce1b3             .bad1	jmp .bad
   687  b352 8534               +	sta t0			; n
   688  b354 a200               	ldx #0			; len
   689  b356 a001               	ldy #1
   690  b358 b710               	lda [pp],y
   691  b35a c92f               	cmp #'/'
   692  b35c f014               	beq .copy
   693  b35e ae001a             	ldx PREFIX
   694  b361 f07e               	beq .bad
   695  b363 a000               	ldy #0
   696  b365 b9011a             -	lda PREFIX+1,y
   697  b368 99451a             	sta PATH+1,y
   698  b36b c8                 	iny
   699  b36c ca                 	dex
   700  b36d d0f6               	bne -
   701  b36f ae001a             	ldx PREFIX
   702  b372 8a                 .copy	txa
   703  b373 18                 	clc
   704  b374 6534               	adc t0
   705  b376 c941               	cmp #65
   706  b378 b067               	bcs .bad
   707  b37a a001               	ldy #1
   708  b37c b710               -	lda [pp],y
   709  b37e 297f               	and #$7f
   710  b380 c961               	cmp #'a'
   711  b382 9006               	bcc +
   712  b384 c97b               	cmp #'z'+1
   713  b386 b002               	bcs +
   714  b388 e91f               	sbc #$1f		; (carry clear: - $20)
   715  b38a e8                 +	inx
   716  b38b 9d441a             	sta PATH,x
   717  b38e 98                 	tya
   718  b38f c8                 	iny
   719  b390 c534               	cmp t0
   720  b392 d0e8               	bne -
   721  b394 e002               	cpx #2			; a final / is allowed
   722  b396 9008               	bcc +
   723  b398 bd441a             	lda PATH,x
   724  b39b c92f               	cmp #'/'
   725  b39d d001               	bne +
   726  b39f ca                 	dex
   727  b3a0 8e441a             +	stx PATH
   728                          	; check the names: /NAME/NAME...
   729  b3a3 a201               	ldx #1
   730  b3a5 8a                 .name	txa
   731  b3a6 cd441a             	cmp PATH
   732  b3a9 f002               	beq +
   733  b3ab b031               	bcs .ok
   734  b3ad bd441a             +	lda PATH,x
   735  b3b0 c92f               	cmp #'/'
   736  b3b2 d02d               	bne .bad
   737  b3b4 e8                 	inx
   738  b3b5 a000               	ldy #0
   739  b3b7 8a                 .ch	txa
   740  b3b8 cd441a             	cmp PATH
   741  b3bb f002               	beq +
   742  b3bd b012               	bcs .end
   743  b3bf bd441a             +	lda PATH,x
   744  b3c2 c92f               	cmp #'/'
   745  b3c4 f00b               	beq .end
   746  b3c6 c00f               	cpy #15
   747  b3c8 f017               	beq .bad
   748  b3ca c8                 	iny
   749  b3cb 996011             	sta DPB+name,y
   750  b3ce e8                 	inx
   751  b3cf 80e6               	bra .ch
   752  b3d1 8460               .end	sty name
   753  b3d3 8636               	stx t1
   754  b3d5 2016b3             	jsr goodname
   755  b3d8 9007               	bcc .bad
   756  b3da a636               	ldx t1
   757  b3dc 80c7               	bra .name
   758  b3de c230               .ok	+AXY16
   759  b3e0 60                 	rts
   760  b3e1 c230               .bad	+AXY16
   761  b3e3 a94000             	lda #$40
   762  b3e6 4c07b1             	jmp throw
   763                          
   764                          	!zone nextname
   765                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   766                          	!as			; clear at the end. 8 bit A, X, Y
   767                          	!rs
   768  b3e9 a624               	ldx pos
   769  b3eb 8a                 	txa
   770  b3ec cd441a             	cmp PATH
   771  b3ef f002               	beq +
   772  b3f1 b01f               	bcs .none
   773  b3f3 e8                 +	inx
   774  b3f4 a000               	ldy #0
   775  b3f6 8a                 .l	txa
   776  b3f7 cd441a             	cmp PATH
   777  b3fa f002               	beq +
   778  b3fc b00e               	bcs .end
   779  b3fe bd441a             +	lda PATH,x
   780  b401 c92f               	cmp #'/'
   781  b403 f007               	beq .end
   782  b405 c8                 	iny
   783  b406 996011             	sta DPB+name,y
   784  b409 e8                 	inx
   785  b40a 80ea               	bra .l
   786  b40c 8460               .end	sty name
   787  b40e 8624               	stx pos
   788  b410 38                 	sec
   789  b411 60                 	rts
   790  b412 18                 .none	clc
   791  b413 60                 	rts
   792                          	!al
   793                          	!rl
   794                          
   795                          	!zone nextname16
   796                          nextname16			; nextname from 16 bit code (carry as it says)
   797  b414 e230               	+AXY8
   798  b416 20e9b3             	jsr nextname
   799  b419 c230               	+AXY16
   800  b41b 60                 	rts
   801                          
   802                          	!zone isvolhdr
   803                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   804  b41c 8522               	sta ep
   805  b41e b222               	lda (ep)		; no previous block
   806  b420 d02e               	bne .no
   807  b422 a522               	lda ep
   808  b424 18                 	clc
   809  b425 690400             	adc #4
   810  b428 8522               	sta ep
   811  b42a e220               	+A8
   812  b42c b222               	lda (ep)
   813  b42e 29f0               	and #$f0
   814  b430 c9f0               	cmp #$f0
   815  b432 d01a               	bne .no8
   816  b434 b222               	lda (ep)
   817  b436 290f               	and #$0f
   818  b438 f014               	beq .no8
   819  b43a a01f00             	ldy #$1f
   820  b43d b122               	lda (ep),y
   821  b43f c927               	cmp #$27
   822  b441 d00b               	bne .no8
   823  b443 c8                 	iny
   824  b444 b122               	lda (ep),y
   825  b446 c90d               	cmp #$0d
   826  b448 d004               	bne .no8
   827  b44a c220               	+A16
   828  b44c 38                 	sec
   829  b44d 60                 	rts
   830  b44e c220               .no8	+A16
   831  b450 18                 .no	clc
   832  b451 60                 	rts
   833                          
   834                          	!zone samename
   835                          samename			; Z set if the entry at ep has the counted name name
   836  b452 e230               	+AXY8
   837  b454 b222               	lda (ep)
   838  b456 290f               	and #$0f
   839  b458 c560               	cmp name
   840  b45a d010               	bne .out
   841  b45c aa                 	tax
   842  b45d f00d               	beq .out
   843  b45f a001               	ldy #1
   844  b461 b122               -	lda (ep),y
   845  b463 d96011             	cmp DPB+name,y
   846  b466 d004               	bne .out
   847  b468 c8                 	iny
   848  b469 ca                 	dex
   849  b46a d0f5               	bne -
   850  b46c c230               .out	+AXY16			; (Z kept)
   851  b46e 60                 	rts
   852                          
   853                          	!zone findvol
   854                          findvol				; the device with the volume called name: carry set, A = it
   855  b46f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   856  b471 a53c               -	lda t4
   857  b473 8518               	sta io_dev
   858  b475 a90200             	lda #2
   859  b478 2010b3             	jsr rd_blk_nt
   860  b47b d016               	bne .next
   861  b47d a90013             	lda #BLK
   862  b480 201cb4             	jsr isvolhdr
   863  b483 900e               	bcc .next
   864  b485 a90013             	lda #BLK
   865  b488 a20100             	ldx #1
   866  b48b 2098b1             	jsr setep
   867  b48e 2052b4             	jsr samename
   868  b491 f00b               	beq .found
   869  b493 e63c               .next	inc t4
   870  b495 a53c               	lda t4
   871  b497 c91000             	cmp #16
   872  b49a d0d5               	bne -
   873  b49c 18                 	clc
   874  b49d 60                 	rts
   875  b49e a53c               .found	lda t4
   876  b4a0 38                 	sec
   877  b4a1 60                 	rts
   878                          
   879                          	!zone name2rname
   880                          name2rname
   881  b4a2 a20e00             	ldx #14
   882  b4a5 b560               -	lda name,x
   883  b4a7 9570               	sta rname,x
   884  b4a9 ca                 	dex
   885  b4aa ca                 	dex
   886  b4ab 10f8               	bpl -
   887  b4ad 60                 	rts
   888                          
   889                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   890                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   891                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   892                          ; E_VOLNF ($45). Block errors are thrown
   893                          	!zone dirok
   894                          dirok				; throws E_BADBLK ($5A) unless block A can be in a directory's
   895  b4ae c90200             	cmp #2			; chain: not a boot block, not past the end, not the bitmap
   896  b4b1 9015               	bcc .bad		; (vb_bm, vb_total: volinfo). keeps A
   897  b4b3 c528               	cmp vb_total
   898  b4b5 b011               	bcs .bad
   899  b4b7 48                 	pha
   900  b4b8 201bb6             	jsr nbitmap
   901  b4bb 853e               	sta t5
   902  b4bd a301               	lda 1,s
   903  b4bf 38                 	sec
   904  b4c0 e526               	sbc vb_bm
   905  b4c2 c53e               	cmp t5
   906  b4c4 68                 	pla			; (the carry stays)
   907  b4c5 9001               	bcc .bad
   908  b4c7 60                 	rts
   909  b4c8 a95a00             .bad	lda #$5a
   910  b4cb 4c07b1             	jmp throw
   911                          
   912                          	!zone dirread
   913                          dirread				; read block A of a directory's chain, which comes after block X
   914  b4ce 863c               	stx t4			; (0: the key block), into BLK. Throws E_BADBLK ($5A) for a
   915  b4d0 20aeb4             	jsr dirok		; damaged chain: a block that can't be a directory's, or one
   916  b4d3 20eeb2             	jsr rd_blk		; whose previous pointer isn't X (so a loop is caught at once)
   917  b4d6 ad0013             	lda BLK
   918  b4d9 c53c               	cmp t4
   919  b4db d001               	bne .bad
   920  b4dd 60                 	rts
   921  b4de a95a00             .bad	lda #$5a
   922  b4e1 4c07b1             	jmp throw
   923                          
   924                          	!zone lookup
   925                          lookup
   926  b4e4 642a               	stz r_dev
   927  b4e6 642c               	stz r_isvol
   928  b4e8 642e               	stz r_dirkey
   929  b4ea 6430               	stz r_block
   930  b4ec 6432               	stz r_entno
   931  b4ee e230               	+AXY8
   932  b4f0 a901               	lda #1
   933  b4f2 8524               	sta pos
   934  b4f4 20e9b3             	jsr nextname
   935  b4f7 c230               	+AXY16
   936  b4f9 206fb4             	jsr findvol
   937  b4fc b004               	bcs +
   938  b4fe a94500             	lda #$45
   939  b501 60                 	rts
   940  b502 852a               +	sta r_dev
   941  b504 8518               	sta io_dev
   942  b506 20fcb5             	jsr volinfo		; (vb_bm, vb_total: for the directory chains)
   943  b509 a90200             	lda #2
   944  b50c 852e               	sta r_dirkey
   945  b50e 20a2b4             	jsr name2rname
   946  b511 2014b4             	jsr nextname16
   947  b514 b012               	bcs .loop
   948  b516 e62c               	inc r_isvol
   949  b518 a90013             	lda #BLK
   950  b51b a20100             	ldx #1
   951  b51e 2098b1             	jsr setep
   952  b521 20a7b1             	jsr copyent
   953  b524 a90000             	lda #0
   954  b527 60                 	rts
   955  b528 20a2b4             .loop	jsr name2rname
   956  b52b 64ac               	stz w4			; the previous block
   957  b52d a52e               	lda r_dirkey		; search the directory r_dirkey for name
   958  b52f 85a4               	sta w0			; b
   959  b531 a90200             	lda #2
   960  b534 85a6               	sta w1			; e
   961  b536 64a8               	stz w2			; found
   962  b538 6430               	stz r_block
   963  b53a a5a4               .blk	lda w0
   964  b53c f051               	beq .after
   965  b53e a6ac               	ldx w4
   966  b540 20ceb4             	jsr dirread
   967  b543 a5a6               .ent	lda w1
   968  b545 c90e00             	cmp #14
   969  b548 b035               	bcs .nextblk
   970  b54a a90013             	lda #BLK
   971  b54d a6a6               	ldx w1
   972  b54f 2098b1             	jsr setep
   973  b552 b222               	lda (ep)
   974  b554 29f000             	and #$00f0
   975  b557 d00e               	bne .used
   976  b559 a530               	lda r_block		; a deleted entry: the first free slot
   977  b55b d01e               	bne .cont
   978  b55d a5a4               	lda w0
   979  b55f 8530               	sta r_block
   980  b561 a5a6               	lda w1
   981  b563 8532               	sta r_entno
   982  b565 8014               	bra .cont
   983  b567 2052b4             .used	jsr samename
   984  b56a d00f               	bne .cont
   985  b56c a5a4               	lda w0
   986  b56e 8530               	sta r_block
   987  b570 a5a6               	lda w1
   988  b572 8532               	sta r_entno
   989  b574 20a7b1             	jsr copyent
   990  b577 e6a8               	inc w2
   991  b579 8014               	bra .after
   992  b57b e6a6               .cont	inc w1
   993  b57d 80c4               	bra .ent
   994                          .nextblk
   995  b57f a5a4               	lda w0
   996  b581 85ac               	sta w4
   997  b583 ad0213             	lda BLK+2
   998  b586 85a4               	sta w0
   999  b588 a90100             	lda #1
  1000  b58b 85a6               	sta w1
  1001  b58d 80ab               	bra .blk
  1002  b58f 2014b4             .after	jsr nextname16
  1003  b592 a90000             	lda #0
  1004  b595 2a                 	rol
  1005  b596 85aa               	sta w3			; more
  1006  b598 a5a8               	lda w2
  1007  b59a d00c               	bne .found
  1008  b59c a5aa               	lda w3
  1009  b59e f004               	beq +
  1010  b5a0 a94400             	lda #$44
  1011  b5a3 60                 	rts
  1012  b5a4 a94600             +	lda #$46
  1013  b5a7 60                 	rts
  1014  b5a8 a5aa               .found	lda w3
  1015  b5aa d001               	bne +
  1016  b5ac 60                 	rts			; (A = 0)
  1017  b5ad adcc1a             +	lda ENT			; a file in the middle of the path?
  1018  b5b0 29f000             	and #$00f0
  1019  b5b3 c9d000             	cmp #$00d0
  1020  b5b6 f004               	beq +
  1021  b5b8 a94400             	lda #$44
  1022  b5bb 60                 	rts
  1023  b5bc addd1a             +	lda ENT+$11
  1024  b5bf 852e               	sta r_dirkey
  1025  b5c1 4c28b5             	jmp .loop
  1026                          
  1027                          	!zone isopen
  1028                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
  1029  b5c4 a20000             	ldx #0
  1030  b5c7 bd0019             .l	lda FCBT+F_USED,x
  1031  b5ca 29ff00             	and #$00ff
  1032  b5cd f021               	beq .next
  1033  b5cf bd0119             	lda FCBT+F_DEV,x
  1034  b5d2 29ff00             	and #$00ff
  1035  b5d5 c52a               	cmp r_dev
  1036  b5d7 d017               	bne .next
  1037  b5d9 bd0c19             	lda FCBT+F_DIRBLK,x
  1038  b5dc c530               	cmp r_block
  1039  b5de d010               	bne .next
  1040  b5e0 bd0719             	lda FCBT+F_ENTNO,x
  1041  b5e3 29ff00             	and #$00ff
  1042  b5e6 c532               	cmp r_entno
  1043  b5e8 d006               	bne .next
  1044  b5ea a95000             	lda #$50
  1045  b5ed 4c07b1             	jmp throw
  1046  b5f0 8a                 .next	txa
  1047  b5f1 18                 	clc
  1048  b5f2 692000             	adc #32
  1049  b5f5 aa                 	tax
  1050  b5f6 e00001             	cpx #256
  1051  b5f9 d0cc               	bne .l
  1052  b5fb 60                 	rts
  1053                          
  1054                          ; ---------------------------------------------------------------- the bitmap
  1055                          
  1056                          	!zone volinfo
  1057                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1058  b5fc a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1059  b5ff 2008b3             	jsr rd_vblk
  1060  b602 a90017             	lda #VBLK
  1061  b605 201cb4             	jsr isvolhdr
  1062  b608 b006               	bcs +
  1063  b60a a95200             	lda #$52
  1064  b60d 4c07b1             	jmp throw
  1065  b610 ad2717             +	lda VBLK+4+$23
  1066  b613 8526               	sta vb_bm
  1067  b615 ad2917             	lda VBLK+4+$25
  1068  b618 8528               	sta vb_total
  1069  b61a 60                 	rts
  1070                          
  1071                          	!zone nbitmap
  1072                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1073  b61b a528               	lda vb_total
  1074  b61d 18                 	clc
  1075  b61e 69ff0f             	adc #$0fff
  1076  b621 6a                 	ror
  1077  b622 4a                 	lsr
  1078  b623 4a                 	lsr
  1079  b624 4a                 	lsr
  1080  b625 4a                 	lsr
  1081  b626 4a                 	lsr
  1082  b627 4a                 	lsr
  1083  b628 4a                 	lsr
  1084  b629 4a                 	lsr
  1085  b62a 4a                 	lsr
  1086  b62b 4a                 	lsr
  1087  b62c 4a                 	lsr
  1088  b62d 60                 	rts
  1089                          
  1090                          	!zone alloc
  1091                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1092  b62e 20fcb5             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1093  b631 201bb6             	jsr nbitmap
  1094  b634 853a               	sta t3
  1095  b636 643c               	stz t4			; k: the bitmap block
  1096  b638 a53c               .k	lda t4
  1097  b63a c53a               	cmp t3
  1098  b63c b074               	bcs .full
  1099  b63e 18                 	clc
  1100  b63f 6526               	adc vb_bm
  1101  b641 20f8b2             	jsr rd_blk2
  1102  b644 a00000             	ldy #0
  1103  b647 b90015             .i	lda BLK2,y
  1104  b64a 29ff00             	and #$00ff
  1105  b64d d00a               	bne .found
  1106  b64f c8                 	iny
  1107  b650 c00002             	cpy #512
  1108  b653 d0f2               	bne .i
  1109  b655 e63c               	inc t4
  1110  b657 80df               	bra .k
  1111  b659 a20000             .found	ldx #0			; the first free block in this byte
  1112  b65c e220               	+A8
  1113  b65e 0a                 -	asl
  1114  b65f b003               	bcs +
  1115  b661 e8                 	inx
  1116  b662 80fa               	bra -
  1117  b664 c220               +	+A16
  1118  b666 8636               	stx t1
  1119  b668 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1120  b66a eb                 	xba
  1121  b66b 2900ff             	and #$ff00
  1122  b66e 0a                 	asl
  1123  b66f 0a                 	asl
  1124  b670 0a                 	asl
  1125  b671 0a                 	asl
  1126  b672 8538               	sta t2
  1127  b674 98                 	tya
  1128  b675 0a                 	asl
  1129  b676 0a                 	asl
  1130  b677 0a                 	asl
  1131  b678 18                 	clc
  1132  b679 6538               	adc t2
  1133  b67b 6536               	adc t1
  1134  b67d 8538               	sta t2
  1135  b67f c528               	cmp vb_total
  1136  b681 b035               	bcs .bad		; a free bit past the end: a damaged bitmap
  1137  b683 c90600             	cmp #6			; (or for a boot, volume directory or bitmap block)
  1138  b686 9030               	bcc .bad
  1139  b688 38                 	sec
  1140  b689 e526               	sbc vb_bm
  1141  b68b c53a               	cmp t3
  1142  b68d 9029               	bcc .bad
  1143  b68f e220               	+A8
  1144  b691 bf90b11d           	lda CBL+bitmask,x
  1145  b695 49ff               	eor #$ff
  1146  b697 390015             	and BLK2,y
  1147  b69a 990015             	sta BLK2,y
  1148  b69d c220               	+A16
  1149  b69f a53c               	lda t4
  1150  b6a1 18                 	clc
  1151  b6a2 6526               	adc vb_bm
  1152  b6a4 2000b3             	jsr wr_blk2
  1153  b6a7 2006b2             	jsr zblk2
  1154  b6aa a538               	lda t2
  1155  b6ac 2000b3             	jsr wr_blk2
  1156  b6af a538               	lda t2
  1157  b6b1 60                 	rts
  1158  b6b2 a94800             .full	lda #$48
  1159  b6b5 4c07b1             	jmp throw
  1160  b6b8 a95a00             .bad	lda #$5a
  1161  b6bb 4c07b1             	jmp throw
  1162                          
  1163                          	!zone release
  1164                          release				; free block A of io_dev (0 is ignored: a sparse pointer).
  1165  b6be c90000             	cmp #0			; E_BADBLK ($5A, a damaged volume) for a block past the end, a
  1166  b6c1 d001               	bne +			; boot or volume directory block (0-5) or a bitmap block
  1167  b6c3 60                 	rts
  1168  b6c4 8538               +	sta t2
  1169  b6c6 20fcb5             	jsr volinfo
  1170  b6c9 a538               	lda t2
  1171  b6cb c528               	cmp vb_total
  1172  b6cd b047               	bcs .bad
  1173  b6cf c90600             	cmp #6
  1174  b6d2 9042               	bcc .bad
  1175  b6d4 201bb6             	jsr nbitmap
  1176  b6d7 853a               	sta t3
  1177  b6d9 a538               	lda t2
  1178  b6db 38                 	sec
  1179  b6dc e526               	sbc vb_bm
  1180  b6de c53a               	cmp t3
  1181  b6e0 9034               	bcc .bad
  1182  b6e2 a538               	lda t2
  1183  b6e4 eb                 	xba
  1184  b6e5 29ff00             	and #$00ff
  1185  b6e8 4a                 	lsr
  1186  b6e9 4a                 	lsr
  1187  b6ea 4a                 	lsr
  1188  b6eb 4a                 	lsr
  1189  b6ec 18                 	clc
  1190  b6ed 6526               	adc vb_bm
  1191  b6ef 853a               	sta t3
  1192  b6f1 20f8b2             	jsr rd_blk2
  1193  b6f4 a538               	lda t2
  1194  b6f6 29ff0f             	and #$0fff
  1195  b6f9 4a                 	lsr
  1196  b6fa 4a                 	lsr
  1197  b6fb 4a                 	lsr
  1198  b6fc a8                 	tay
  1199  b6fd a538               	lda t2
  1200  b6ff 290700             	and #$0007
  1201  b702 aa                 	tax
  1202  b703 e220               	+A8
  1203  b705 bf90b11d           	lda CBL+bitmask,x
  1204  b709 190015             	ora BLK2,y
  1205  b70c 990015             	sta BLK2,y
  1206  b70f c220               	+A16
  1207  b711 a53a               	lda t3
  1208  b713 4c00b3             	jmp wr_blk2
  1209  b716 a95a00             .bad	lda #$5a
  1210  b719 4c07b1             	jmp throw
  1211                          
  1212                          	!zone freecount
  1213                          freecount			; A = the number of free blocks on io_dev
  1214  b71c 20fcb5             	jsr volinfo
  1215  b71f 6436               	stz t1			; n
  1216  b721 a528               	lda vb_total
  1217  b723 853c               	sta t4			; the blocks left to look at
  1218  b725 f058               	beq .done
  1219  b727 643a               	stz t3			; k
  1220  b729 a53a               .k	lda t3
  1221  b72b 18                 	clc
  1222  b72c 6526               	adc vb_bm
  1223  b72e 20f8b2             	jsr rd_blk2
  1224  b731 a00000             	ldy #0
  1225  b734 b90015             .byte	lda BLK2,y
  1226  b737 29ff00             	and #$00ff
  1227  b73a 8538               	sta t2
  1228  b73c a53c               	lda t4			; a whole byte?
  1229  b73e c90800             	cmp #8
  1230  b741 901d               	bcc .bits
  1231  b743 a538               	lda t2
  1232  b745 f00d               	beq .none
  1233  b747 c9ff00             	cmp #$00ff
  1234  b74a d014               	bne .bits
  1235  b74c a536               	lda t1
  1236  b74e 18                 	clc
  1237  b74f 690800             	adc #8
  1238  b752 8536               	sta t1
  1239  b754 a53c               .none	lda t4
  1240  b756 38                 	sec
  1241  b757 e90800             	sbc #8
  1242  b75a 853c               	sta t4
  1243  b75c f021               	beq .done
  1244  b75e 8015               	bra .nextbyte
  1245  b760 a20800             .bits	ldx #8
  1246  b763 0638               .bit	asl t2
  1247  b765 a538               	lda t2
  1248  b767 890001             	bit #$0100
  1249  b76a f002               	beq +
  1250  b76c e636               	inc t1
  1251  b76e c63c               +	dec t4
  1252  b770 f00d               	beq .done
  1253  b772 ca                 	dex
  1254  b773 d0ee               	bne .bit
  1255                          .nextbyte
  1256  b775 c8                 	iny
  1257  b776 c00002             	cpy #512
  1258  b779 d0b9               	bne .byte
  1259  b77b e63a               	inc t3
  1260  b77d 80aa               	bra .k
  1261  b77f a536               .done	lda t1
  1262  b781 60                 	rts
  1263                          
  1264                          ; ---------------------------------------------------------------- directories
  1265                          
  1266                          	!zone dircount
  1267                          dircount			; the file count in the header of directory A (key block) += X
  1268  b782 85ae               	sta w5			; (reads the key block into BLK)
  1269  b784 86b0               	stx w6
  1270  b786 20eeb2             	jsr rd_blk
  1271  b789 ad2513             	lda BLK+4+$21
  1272  b78c 18                 	clc
  1273  b78d 65b0               	adc w6
  1274  b78f 8d2513             	sta BLK+4+$21
  1275  b792 a5ae               	lda w5
  1276  b794 4cf3b2             	jmp wr_blk
  1277                          
  1278                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1279                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1280                          	!zone freeslot
  1281                          freeslot
  1282  b797 a530               	lda r_block
  1283  b799 f001               	beq +
  1284  b79b 60                 	rts
  1285  b79c a52e               +	lda r_dirkey
  1286  b79e c90200             	cmp #2
  1287  b7a1 d006               	bne +
  1288  b7a3 a94900             	lda #$49
  1289  b7a6 4c07b1             	jmp throw
  1290  b7a9 85a4               +	sta w0			; its last block
  1291  b7ab 20fcb5             	jsr volinfo
  1292  b7ae 64ac               	stz w4			; (the previous one)
  1293  b7b0 a5a4               -	lda w0
  1294  b7b2 a6ac               	ldx w4
  1295  b7b4 20ceb4             	jsr dirread
  1296  b7b7 ad0213             	lda BLK+2
  1297  b7ba f008               	beq +
  1298  b7bc a6a4               	ldx w0
  1299  b7be 86ac               	stx w4
  1300  b7c0 85a4               	sta w0
  1301  b7c2 80ec               	bra -
  1302  b7c4 202eb6             +	jsr alloc
  1303  b7c7 85a6               	sta w1			; nb
  1304  b7c9 a5a4               	lda w0
  1305  b7cb 20eeb2             	jsr rd_blk
  1306  b7ce a5a6               	lda w1
  1307  b7d0 8d0213             	sta BLK+2
  1308  b7d3 a5a4               	lda w0
  1309  b7d5 20f3b2             	jsr wr_blk
  1310  b7d8 20fbb1             	jsr zblk
  1311  b7db a5a4               	lda w0
  1312  b7dd 8d0013             	sta BLK
  1313  b7e0 a5a6               	lda w1
  1314  b7e2 20f3b2             	jsr wr_blk
  1315  b7e5 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1316  b7e7 20eeb2             	jsr rd_blk		; where)
  1317  b7ea ad2713             	lda BLK+4+$23
  1318  b7ed 85a8               	sta w2			; pblock
  1319  b7ef ad2913             	lda BLK+4+$25
  1320  b7f2 29ff00             	and #$00ff
  1321  b7f5 85aa               	sta w3			; pent
  1322  b7f7 a5a8               	lda w2			; (where the header says its entry is: damaged if that
  1323  b7f9 20aeb4             	jsr dirok		; can't be)
  1324  b7fc a5aa               	lda w3
  1325  b7fe f034               	beq .bad
  1326  b800 c90e00             	cmp #14
  1327  b803 b02f               	bcs .bad
  1328  b805 a5a8               	lda w2
  1329  b807 20eeb2             	jsr rd_blk
  1330  b80a a90013             	lda #BLK
  1331  b80d a6aa               	ldx w3
  1332  b80f 2098b1             	jsr setep
  1333  b812 a01300             	ldy #$13
  1334  b815 b122               	lda (ep),y
  1335  b817 1a                 	inc
  1336  b818 9122               	sta (ep),y
  1337  b81a a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1338  b81d b122               	lda (ep),y
  1339  b81f 18                 	clc
  1340  b820 690200             	adc #2
  1341  b823 9122               	sta (ep),y
  1342  b825 a5a8               	lda w2
  1343  b827 20f3b2             	jsr wr_blk
  1344  b82a a5a6               	lda w1
  1345  b82c 8530               	sta r_block
  1346  b82e a90100             	lda #1
  1347  b831 8532               	sta r_entno
  1348  b833 60                 	rts
  1349  b834 a95a00             .bad	lda #$5a
  1350  b837 4c07b1             	jmp throw
  1351                          
  1352                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1353                          
  1354                          	!zone c_create
  1355                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1356  b83a a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1357  b83d a21000             	ldx #pp
  1358  b840 2068b1             	jsr getptr
  1359  b843 2045b3             	jsr fullpath
  1360  b846 20e4b4             	jsr lookup
  1361  b849 d004               	bne +
  1362  b84b a94700             	lda #$47		; (the volume itself too)
  1363  b84e 60                 	rts
  1364  b84f c94600             +	cmp #$46
  1365  b852 f001               	beq +
  1366  b854 60                 	rts
  1367  b855 a00800             +	ldy #8
  1368  b858 b70c               	lda [parm],y
  1369  b85a 29ff00             	and #$00ff
  1370  b85d 85b8               	sta v0			; storage type
  1371  b85f c90100             	cmp #$01
  1372  b862 f009               	beq +
  1373  b864 c90d00             	cmp #$0d
  1374  b867 f004               	beq +
  1375  b869 a94b00             	lda #$4b
  1376  b86c 60                 	rts
  1377  b86d 2097b7             +	jsr freeslot
  1378  b870 202eb6             	jsr alloc
  1379  b873 85ba               	sta v1			; key
  1380  b875 a00900             	ldy #9
  1381  b878 b70c               	lda [parm],y
  1382  b87a f00b               	beq .now
  1383  b87c 85a0               	sta when
  1384  b87e a00b00             	ldy #11
  1385  b881 b70c               	lda [parm],y
  1386  b883 85a2               	sta when+2
  1387  b885 8003               	bra +
  1388  b887 2038b2             .now	jsr stamp
  1389  b88a a5b8               +	lda v0
  1390  b88c c90d00             	cmp #$0d
  1391  b88f d052               	bne .entry
  1392  b891 20fbb1             	jsr zblk		; the new directory's key block: its header
  1393  b894 a90013             	lda #BLK
  1394  b897 a20100             	ldx #1
  1395  b89a 2098b1             	jsr setep
  1396  b89d a01800             	ldy #$18
  1397  b8a0 20f0b1             	jsr putwhen
  1398  b8a3 a530               	lda r_block
  1399  b8a5 a02300             	ldy #$23
  1400  b8a8 9122               	sta (ep),y
  1401  b8aa e220               	+A8
  1402  b8ac a570               	lda rname
  1403  b8ae 09e0               	ora #$e0
  1404  b8b0 9222               	sta (ep)
  1405  b8b2 a01000             	ldy #$10
  1406  b8b5 a975               	lda #$75
  1407  b8b7 9122               	sta (ep),y
  1408  b8b9 a01e00             	ldy #$1e
  1409  b8bc a9c3               	lda #$c3
  1410  b8be 9122               	sta (ep),y
  1411  b8c0 c8                 	iny
  1412  b8c1 a927               	lda #$27
  1413  b8c3 9122               	sta (ep),y
  1414  b8c5 c8                 	iny
  1415  b8c6 a90d               	lda #$0d
  1416  b8c8 9122               	sta (ep),y
  1417  b8ca a02500             	ldy #$25
  1418  b8cd a532               	lda r_entno
  1419  b8cf 9122               	sta (ep),y
  1420  b8d1 c8                 	iny
  1421  b8d2 a927               	lda #$27
  1422  b8d4 9122               	sta (ep),y
  1423  b8d6 c220               	+A16
  1424  b8d8 a27000             	ldx #rname
  1425  b8db 20d8b1             	jsr putname
  1426  b8de a5ba               	lda v1
  1427  b8e0 20f3b2             	jsr wr_blk
  1428  b8e3 a530               .entry	lda r_block		; the entry
  1429  b8e5 20eeb2             	jsr rd_blk
  1430  b8e8 a90013             	lda #BLK
  1431  b8eb a632               	ldx r_entno
  1432  b8ed 2098b1             	jsr setep
  1433  b8f0 20bab1             	jsr zent
  1434  b8f3 a27000             	ldx #rname
  1435  b8f6 20d8b1             	jsr putname
  1436  b8f9 e220               	+A8
  1437  b8fb a5b8               	lda v0
  1438  b8fd 0a                 	asl
  1439  b8fe 0a                 	asl
  1440  b8ff 0a                 	asl
  1441  b900 0a                 	asl
  1442  b901 0570               	ora rname
  1443  b903 9222               	sta (ep)
  1444  b905 a90f               	lda #$0f
  1445  b907 a6b8               	ldx v0
  1446  b909 e00d00             	cpx #$0d
  1447  b90c f005               	beq +
  1448  b90e a00500             	ldy #5
  1449  b911 b70c               	lda [parm],y
  1450  b913 a01000             +	ldy #$10
  1451  b916 9122               	sta (ep),y
  1452  b918 a00400             	ldy #4
  1453  b91b b70c               	lda [parm],y
  1454  b91d a01e00             	ldy #$1e
  1455  b920 9122               	sta (ep),y
  1456  b922 c220               	+A16
  1457  b924 a5ba               	lda v1
  1458  b926 a01100             	ldy #$11
  1459  b929 9122               	sta (ep),y
  1460  b92b a90100             	lda #1
  1461  b92e a01300             	ldy #$13
  1462  b931 9122               	sta (ep),y
  1463  b933 a90000             	lda #0
  1464  b936 a6b8               	ldx v0
  1465  b938 e00d00             	cpx #$0d
  1466  b93b d003               	bne +
  1467  b93d a90002             	lda #$0200
  1468  b940 a01500             +	ldy #$15
  1469  b943 9122               	sta (ep),y
  1470  b945 a01800             	ldy #$18
  1471  b948 20f0b1             	jsr putwhen
  1472  b94b a00600             	ldy #6
  1473  b94e b70c               	lda [parm],y
  1474  b950 a01f00             	ldy #$1f
  1475  b953 9122               	sta (ep),y
  1476  b955 a02100             	ldy #$21
  1477  b958 20f0b1             	jsr putwhen
  1478  b95b a52e               	lda r_dirkey
  1479  b95d a02500             	ldy #$25
  1480  b960 9122               	sta (ep),y
  1481  b962 a530               	lda r_block
  1482  b964 20f3b2             	jsr wr_blk
  1483  b967 a52e               	lda r_dirkey
  1484  b969 a20100             	ldx #1
  1485  b96c 2082b7             	jsr dircount
  1486  b96f a90000             	lda #0
  1487  b972 60                 	rts
  1488                          
  1489                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1490                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1491                          	!zone freefile
  1492                          freefile
  1493  b973 20fcb5             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  1494  b976 addd1a             	lda ENT+$11
  1495  b979 85a4               	sta w0			; key
  1496  b97b adcc1a             	lda ENT
  1497  b97e 29f000             	and #$00f0
  1498  b981 c9d000             	cmp #$00d0
  1499  b984 d01e               	bne .notdir
  1500  b986 64a8               	stz w2			; (the previous block)
  1501  b988 a5a4               .dir	lda w0
  1502  b98a d001               	bne +
  1503  b98c 60                 	rts
  1504  b98d a6a8               +	ldx w2
  1505  b98f 20ceb4             	jsr dirread
  1506  b992 ad0213             	lda BLK+2
  1507  b995 85a6               	sta w1
  1508  b997 a5a4               	lda w0
  1509  b999 85a8               	sta w2
  1510  b99b 20beb6             	jsr release
  1511  b99e a5a6               	lda w1
  1512  b9a0 85a4               	sta w0
  1513  b9a2 80e4               	bra .dir
  1514  b9a4 c91000             .notdir	cmp #$0010
  1515  b9a7 d005               	bne +
  1516  b9a9 a5a4               	lda w0
  1517  b9ab 4cbeb6             	jmp release
  1518  b9ae 85a8               +	sta w2			; storage type << 4
  1519  b9b0 a5a4               	lda w0
  1520  b9b2 c528               	cmp vb_total
  1521  b9b4 b06e               	bcs .bad
  1522  b9b6 64aa               	stz w3			; i
  1523  b9b8 a5a4               .i	lda w0
  1524  b9ba 85ac               	sta w4			; ib (a sapling: the key)
  1525  b9bc a5a8               	lda w2
  1526  b9be c93000             	cmp #$0030
  1527  b9c1 d020               	bne .have
  1528  b9c3 a5a4               	lda w0			; a tree: from the master index
  1529  b9c5 20eeb2             	jsr rd_blk
  1530  b9c8 a6aa               	ldx w3
  1531  b9ca bd0013             	lda BLK,x
  1532  b9cd 29ff00             	and #$00ff
  1533  b9d0 85ac               	sta w4
  1534  b9d2 bd0014             	lda BLK+256,x
  1535  b9d5 29ff00             	and #$00ff
  1536  b9d8 eb                 	xba
  1537  b9d9 05ac               	ora w4
  1538  b9db 85ac               	sta w4
  1539  b9dd f02f               	beq .nexti
  1540  b9df c528               	cmp vb_total
  1541  b9e1 b041               	bcs .bad
  1542  b9e3 a5ac               .have	lda w4
  1543  b9e5 20eeb2             	jsr rd_blk
  1544  b9e8 64ae               	stz w5			; j
  1545  b9ea a6ae               .j	ldx w5
  1546  b9ec bd0013             	lda BLK,x
  1547  b9ef 29ff00             	and #$00ff
  1548  b9f2 85b0               	sta w6
  1549  b9f4 bd0014             	lda BLK+256,x
  1550  b9f7 29ff00             	and #$00ff
  1551  b9fa eb                 	xba
  1552  b9fb 05b0               	ora w6
  1553  b9fd 20beb6             	jsr release
  1554  ba00 e6ae               	inc w5
  1555  ba02 a5ae               	lda w5
  1556  ba04 c90001             	cmp #256
  1557  ba07 d0e1               	bne .j
  1558  ba09 a5ac               	lda w4
  1559  ba0b 20beb6             	jsr release
  1560  ba0e a5a8               .nexti	lda w2
  1561  ba10 c93000             	cmp #$0030
  1562  ba13 d00e               	bne .ret
  1563  ba15 e6aa               	inc w3
  1564  ba17 a5aa               	lda w3
  1565  ba19 c98000             	cmp #128
  1566  ba1c d09a               	bne .i
  1567  ba1e a5a4               	lda w0
  1568  ba20 4cbeb6             	jmp release
  1569  ba23 60                 .ret	rts
  1570  ba24 a95a00             .bad	lda #$5a
  1571  ba27 4c07b1             	jmp throw
  1572                          
  1573                          	!zone c_destroy
  1574                          c_destroy			; $C1: +1 pathname
  1575  ba2a a00100             	ldy #1
  1576  ba2d a21000             	ldx #pp
  1577  ba30 2068b1             	jsr getptr
  1578  ba33 2045b3             	jsr fullpath
  1579  ba36 20e4b4             	jsr lookup
  1580  ba39 f001               	beq +
  1581  ba3b 60                 	rts
  1582  ba3c a52c               +	lda r_isvol
  1583  ba3e d021               	bne .acc
  1584  ba40 adea1a             	lda ENT+$1e
  1585  ba43 298000             	and #$0080
  1586  ba46 f019               	beq .acc
  1587  ba48 20c4b5             	jsr isopen
  1588  ba4b adcc1a             	lda ENT
  1589  ba4e 29f000             	and #$00f0
  1590  ba51 c9d000             	cmp #$00d0
  1591  ba54 d00f               	bne .file
  1592  ba56 addd1a             	lda ENT+$11
  1593  ba59 20eeb2             	jsr rd_blk
  1594  ba5c ad2513             	lda BLK+4+$21
  1595  ba5f f012               	beq .free
  1596  ba61 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1597  ba64 60                 	rts
  1598  ba65 c91000             .file	cmp #$0010
  1599  ba68 9005               	bcc .bst
  1600  ba6a c94000             	cmp #$0040
  1601  ba6d 9004               	bcc .free
  1602  ba6f a94b00             .bst	lda #$4b
  1603  ba72 60                 	rts
  1604  ba73 2073b9             .free	jsr freefile
  1605  ba76 a530               	lda r_block
  1606  ba78 20eeb2             	jsr rd_blk
  1607  ba7b a90013             	lda #BLK
  1608  ba7e a632               	ldx r_entno
  1609  ba80 2098b1             	jsr setep
  1610  ba83 e220               	+A8
  1611  ba85 a900               	lda #0
  1612  ba87 9222               	sta (ep)
  1613  ba89 c220               	+A16
  1614  ba8b a530               	lda r_block
  1615  ba8d 20f3b2             	jsr wr_blk
  1616  ba90 a52e               	lda r_dirkey
  1617  ba92 a2ffff             	ldx #$ffff
  1618  ba95 2082b7             	jsr dircount
  1619  ba98 a90000             	lda #0
  1620  ba9b 60                 	rts
  1621                          
  1622                          	!zone c_rename
  1623                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1624  ba9c a00100             	ldy #1
  1625  ba9f a21000             	ldx #pp
  1626  baa2 2068b1             	jsr getptr
  1627  baa5 2045b3             	jsr fullpath
  1628  baa8 a24000             	ldx #64			; OLD = PATH
  1629  baab bd441a             -	lda PATH,x
  1630  baae 9d881a             	sta OLD,x
  1631  bab1 ca                 	dex
  1632  bab2 ca                 	dex
  1633  bab3 10f6               	bpl -
  1634  bab5 a00400             	ldy #4
  1635  bab8 a21000             	ldx #pp
  1636  babb 2068b1             	jsr getptr
  1637  babe 2045b3             	jsr fullpath
  1638  bac1 64b8               	stz v0
  1639  bac3 64ba               	stz v1
  1640  bac5 e230               	+AXY8			; the same directory: everything up to the last / must match
  1641  bac7 ae881a             	ldx OLD
  1642  baca bd881a             -	lda OLD,x
  1643  bacd c92f               	cmp #'/'
  1644  bacf f003               	beq +
  1645  bad1 ca                 	dex
  1646  bad2 80f6               	bra -
  1647  bad4 86b8               +	stx v0			; lo
  1648  bad6 ae441a             	ldx PATH
  1649  bad9 bd441a             -	lda PATH,x
  1650  badc c92f               	cmp #'/'
  1651  bade f003               	beq +
  1652  bae0 ca                 	dex
  1653  bae1 80f6               	bra -
  1654  bae3 86ba               +	stx v1			; ln
  1655  bae5 e4b8               	cpx v0
  1656  bae7 d028               	bne .bad8
  1657  bae9 bd881a             -	lda OLD,x
  1658  baec dd441a             	cmp PATH,x
  1659  baef d020               	bne .bad8
  1660  baf1 ca                 	dex
  1661  baf2 d0f5               	bne -
  1662  baf4 c230               	+AXY16
  1663  baf6 20e4b4             	jsr lookup
  1664  baf9 d004               	bne +
  1665  bafb a94700             	lda #$47
  1666  bafe 60                 	rts
  1667  baff c94600             +	cmp #$46
  1668  bb02 f013               	beq .ok
  1669  bb04 c94500             	cmp #$45
  1670  bb07 d007               	bne .ret
  1671  bb09 a6b8               	ldx v0
  1672  bb0b e00100             	cpx #1
  1673  bb0e f007               	beq .ok
  1674  bb10 60                 .ret	rts
  1675  bb11 c230               .bad8	+AXY16
  1676  bb13 a94000             	lda #$40
  1677  bb16 60                 	rts
  1678  bb17 e230               .ok	+AXY8			; newname = what's after the last /
  1679  bb19 a6ba               	ldx v1
  1680  bb1b a000               	ldy #0
  1681  bb1d ec441a             -	cpx PATH
  1682  bb20 f00a               	beq +
  1683  bb22 e8                 	inx
  1684  bb23 c8                 	iny
  1685  bb24 bd441a             	lda PATH,x
  1686  bb27 998011             	sta DPB+newname,y
  1687  bb2a 80f1               	bra -
  1688  bb2c 8480               +	sty newname
  1689  bb2e c230               	+AXY16
  1690  bb30 a24000             	ldx #64			; PATH = OLD
  1691  bb33 bd881a             -	lda OLD,x
  1692  bb36 9d441a             	sta PATH,x
  1693  bb39 ca                 	dex
  1694  bb3a ca                 	dex
  1695  bb3b 10f6               	bpl -
  1696  bb3d 20e4b4             	jsr lookup
  1697  bb40 f001               	beq +
  1698  bb42 60                 	rts
  1699  bb43 a52c               +	lda r_isvol
  1700  bb45 d003               	bne +
  1701  bb47 4c10bc             	jmp .file
  1702  bb4a 64bc               +	stz v2			; the volume's name. If the prefix is on this volume, it gets
  1703  bb4c ad881a             	lda OLD			; the new name ($40 if that would make it too long): v2 = its
  1704  bb4f 29ff00             	and #$00ff		; new length (0: not on it)
  1705  bb52 3a                 	dec
  1706  bb53 85be               	sta v3			; on: the old name's length
  1707  bb55 1a                 	inc
  1708  bb56 1a                 	inc
  1709  bb57 85c0               	sta v4
  1710  bb59 ad001a             	lda PREFIX
  1711  bb5c 29ff00             	and #$00ff
  1712  bb5f c5c0               	cmp v4
  1713  bb61 903a               	bcc .np			; shorter than "/NAME/"
  1714  bb63 e230               	+AXY8
  1715  bb65 a201               	ldx #1
  1716  bb67 bd001a             -	lda PREFIX,x		; "/NAME"
  1717  bb6a dd881a             	cmp OLD,x
  1718  bb6d d02c               	bne .np8
  1719  bb6f e8                 	inx
  1720  bb70 e4c0               	cpx v4
  1721  bb72 d0f3               	bne -
  1722  bb74 bd001a             	lda PREFIX,x
  1723  bb77 c92f               	cmp #'/'
  1724  bb79 d020               	bne .np8
  1725  bb7b c230               	+AXY16
  1726  bb7d ad001a             	lda PREFIX
  1727  bb80 29ff00             	and #$00ff
  1728  bb83 38                 	sec
  1729  bb84 e5be               	sbc v3
  1730  bb86 85bc               	sta v2
  1731  bb88 a580               	lda newname
  1732  bb8a 29ff00             	and #$00ff
  1733  bb8d 18                 	clc
  1734  bb8e 65bc               	adc v2
  1735  bb90 85bc               	sta v2
  1736  bb92 c94100             	cmp #65
  1737  bb95 9006               	bcc .np
  1738  bb97 a94000             	lda #$40
  1739  bb9a 60                 	rts
  1740  bb9b c230               .np8	+AXY16
  1741  bb9d a90200             .np	lda #2
  1742  bba0 20eeb2             	jsr rd_blk
  1743  bba3 a90013             	lda #BLK
  1744  bba6 a20100             	ldx #1
  1745  bba9 2098b1             	jsr setep
  1746  bbac 20c9b1             	jsr clrname
  1747  bbaf e220               	+A8
  1748  bbb1 a580               	lda newname
  1749  bbb3 09f0               	ora #$f0
  1750  bbb5 9222               	sta (ep)
  1751  bbb7 c220               	+A16
  1752  bbb9 a28000             	ldx #newname
  1753  bbbc 20d8b1             	jsr putname
  1754  bbbf a90200             	lda #2
  1755  bbc2 20f3b2             	jsr wr_blk
  1756  bbc5 a5bc               	lda v2
  1757  bbc7 f043               	beq .vx
  1758  bbc9 e230               	+AXY8			; the prefix: "/" new name, then what followed the old name
  1759  bbcb ad001a             	lda PREFIX		; (by way of BLK)
  1760  bbce 38                 	sec
  1761  bbcf e5be               	sbc v3
  1762  bbd1 3a                 	dec
  1763  bbd2 85c0               	sta v4			; its length
  1764  bbd4 a6be               	ldx v3
  1765  bbd6 a000               	ldy #0
  1766  bbd8 c4c0               -	cpy v4
  1767  bbda f00a               	beq +
  1768  bbdc bd021a             	lda PREFIX+2,x
  1769  bbdf 990013             	sta BLK,y
  1770  bbe2 e8                 	inx
  1771  bbe3 c8                 	iny
  1772  bbe4 80f2               	bra -
  1773  bbe6 a200               +	ldx #0
  1774  bbe8 e480               -	cpx newname
  1775  bbea f009               	beq +
  1776  bbec bd8111             	lda DPB+newname+1,x
  1777  bbef 9d021a             	sta PREFIX+2,x
  1778  bbf2 e8                 	inx
  1779  bbf3 80f3               	bra -
  1780  bbf5 a000               +	ldy #0
  1781  bbf7 c4c0               -	cpy v4
  1782  bbf9 f00a               	beq +
  1783  bbfb b90013             	lda BLK,y
  1784  bbfe 9d021a             	sta PREFIX+2,x
  1785  bc01 e8                 	inx
  1786  bc02 c8                 	iny
  1787  bc03 80f2               	bra -
  1788  bc05 a5bc               +	lda v2
  1789  bc07 8d001a             	sta PREFIX
  1790  bc0a c230               	+AXY16
  1791  bc0c a90000             .vx	lda #0
  1792  bc0f 60                 	rts
  1793  bc10 adea1a             .file	lda ENT+$1e
  1794  bc13 294000             	and #$0040
  1795  bc16 d004               	bne +
  1796  bc18 a94e00             	lda #$4e
  1797  bc1b 60                 	rts
  1798  bc1c 20c4b5             +	jsr isopen
  1799  bc1f a530               	lda r_block
  1800  bc21 20eeb2             	jsr rd_blk
  1801  bc24 a90013             	lda #BLK
  1802  bc27 a632               	ldx r_entno
  1803  bc29 2098b1             	jsr setep
  1804  bc2c 20c9b1             	jsr clrname
  1805  bc2f e220               	+A8
  1806  bc31 b222               	lda (ep)
  1807  bc33 29f0               	and #$f0
  1808  bc35 0580               	ora newname
  1809  bc37 9222               	sta (ep)
  1810  bc39 c220               	+A16
  1811  bc3b a28000             	ldx #newname
  1812  bc3e 20d8b1             	jsr putname
  1813  bc41 a530               	lda r_block
  1814  bc43 20f3b2             	jsr wr_blk
  1815  bc46 adcc1a             	lda ENT
  1816  bc49 29f000             	and #$00f0
  1817  bc4c c9d000             	cmp #$00d0
  1818  bc4f d029               	bne .done
  1819  bc51 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1820  bc54 85bc               	sta v2
  1821  bc56 20eeb2             	jsr rd_blk
  1822  bc59 a90013             	lda #BLK
  1823  bc5c a20100             	ldx #1
  1824  bc5f 2098b1             	jsr setep
  1825  bc62 20c9b1             	jsr clrname
  1826  bc65 e220               	+A8
  1827  bc67 a580               	lda newname
  1828  bc69 09e0               	ora #$e0
  1829  bc6b 9222               	sta (ep)
  1830  bc6d c220               	+A16
  1831  bc6f a28000             	ldx #newname
  1832  bc72 20d8b1             	jsr putname
  1833  bc75 a5bc               	lda v2
  1834  bc77 20f3b2             	jsr wr_blk
  1835  bc7a a90000             .done	lda #0
  1836  bc7d 60                 	rts
  1837                          
  1838                          ; ---------------------------------------------------------------- file info
  1839                          
  1840                          	!zone c_getinfo
  1841                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1842  bc7e a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1843  bc81 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1844  bc84 2068b1             	jsr getptr
  1845  bc87 2045b3             	jsr fullpath
  1846  bc8a 20e4b4             	jsr lookup
  1847  bc8d f001               	beq +
  1848  bc8f 60                 	rts
  1849  bc90 a20e00             +	ldx #14
  1850  bc93 7490               -	stz info,x
  1851  bc95 ca                 	dex
  1852  bc96 ca                 	dex
  1853  bc97 10fa               	bpl -
  1854  bc99 e220               	+A8
  1855  bc9b adea1a             	lda ENT+$1e
  1856  bc9e 8590               	sta info+0
  1857  bca0 adcc1a             	lda ENT
  1858  bca3 4a                 	lsr
  1859  bca4 4a                 	lsr
  1860  bca5 4a                 	lsr
  1861  bca6 4a                 	lsr
  1862  bca7 8594               	sta info+4
  1863  bca9 c220               	+A16
  1864  bcab ade41a             	lda ENT+$18
  1865  bcae 859b               	sta info+11
  1866  bcb0 ade61a             	lda ENT+$1a
  1867  bcb3 859d               	sta info+13
  1868  bcb5 a52c               	lda r_isvol
  1869  bcb7 f019               	beq .file
  1870  bcb9 201cb7             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1871  bcbc 85b8               	sta v0
  1872  bcbe adf11a             	lda ENT+$25
  1873  bcc1 8592               	sta info+2
  1874  bcc3 38                 	sec
  1875  bcc4 e5b8               	sbc v0
  1876  bcc6 8595               	sta info+5
  1877  bcc8 e220               	+A8
  1878  bcca a90f               	lda #$0f
  1879  bccc 8591               	sta info+1
  1880  bcce c220               	+A16
  1881  bcd0 801d               	bra .out
  1882  bcd2 e220               .file	+A8
  1883  bcd4 addc1a             	lda ENT+$10
  1884  bcd7 8591               	sta info+1
  1885  bcd9 c220               	+A16
  1886  bcdb adeb1a             	lda ENT+$1f
  1887  bcde 8592               	sta info+2
  1888  bce0 addf1a             	lda ENT+$13
  1889  bce3 8595               	sta info+5
  1890  bce5 aded1a             	lda ENT+$21
  1891  bce8 8597               	sta info+7
  1892  bcea adef1a             	lda ENT+$23
  1893  bced 8599               	sta info+9
  1894  bcef e220               .out	+A8
  1895  bcf1 a20000             	ldx #0
  1896  bcf4 a00400             	ldy #4
  1897  bcf7 b590               -	lda info,x
  1898  bcf9 970c               	sta [parm],y
  1899  bcfb e8                 	inx
  1900  bcfc c8                 	iny
  1901  bcfd c01300             	cpy #19
  1902  bd00 d0f5               	bne -
  1903  bd02 c220               	+A16
  1904  bd04 a90000             	lda #0
  1905  bd07 60                 	rts
  1906                          
  1907                          	!zone c_setinfo
  1908                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1909  bd08 a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1910  bd0b a21000             	ldx #pp
  1911  bd0e 2068b1             	jsr getptr
  1912  bd11 2045b3             	jsr fullpath
  1913  bd14 20e4b4             	jsr lookup
  1914  bd17 f001               	beq +
  1915  bd19 60                 	rts
  1916  bd1a a52c               +	lda r_isvol
  1917  bd1c f01c               	beq .file
  1918  bd1e a90200             	lda #2
  1919  bd21 20eeb2             	jsr rd_blk
  1920  bd24 e220               	+A8
  1921  bd26 a00400             	ldy #4
  1922  bd29 b70c               	lda [parm],y
  1923  bd2b 8d2213             	sta BLK+4+$1e
  1924  bd2e c220               	+A16
  1925  bd30 a90200             	lda #2
  1926  bd33 20f3b2             	jsr wr_blk
  1927  bd36 a90000             	lda #0
  1928  bd39 60                 	rts
  1929  bd3a a530               .file	lda r_block
  1930  bd3c 20eeb2             	jsr rd_blk
  1931  bd3f a90013             	lda #BLK
  1932  bd42 a632               	ldx r_entno
  1933  bd44 2098b1             	jsr setep
  1934  bd47 e220               	+A8
  1935  bd49 a00400             	ldy #4
  1936  bd4c b70c               	lda [parm],y
  1937  bd4e a01e00             	ldy #$1e
  1938  bd51 9122               	sta (ep),y
  1939  bd53 a00500             	ldy #5
  1940  bd56 b70c               	lda [parm],y
  1941  bd58 a01000             	ldy #$10
  1942  bd5b 9122               	sta (ep),y
  1943  bd5d c220               	+A16
  1944  bd5f a00600             	ldy #6
  1945  bd62 b70c               	lda [parm],y
  1946  bd64 a01f00             	ldy #$1f
  1947  bd67 9122               	sta (ep),y
  1948  bd69 a00b00             	ldy #11
  1949  bd6c b70c               	lda [parm],y
  1950  bd6e f00b               	beq .now
  1951  bd70 85a0               	sta when
  1952  bd72 a00d00             	ldy #13
  1953  bd75 b70c               	lda [parm],y
  1954  bd77 85a2               	sta when+2
  1955  bd79 8003               	bra +
  1956  bd7b 2038b2             .now	jsr stamp
  1957  bd7e a02100             +	ldy #$21
  1958  bd81 20f0b1             	jsr putwhen
  1959  bd84 a530               	lda r_block
  1960  bd86 20f3b2             	jsr wr_blk
  1961  bd89 a90000             	lda #0
  1962  bd8c 60                 	rts
  1963                          
  1964                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1965                          
  1966                          	!zone c_online
  1967                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1968  bd8d a00200             	ldy #2
  1969  bd90 a21400             	ldx #ubuf
  1970  bd93 2068b1             	jsr getptr
  1971  bd96 a00100             	ldy #1
  1972  bd99 b70c               	lda [parm],y
  1973  bd9b 29ff00             	and #$00ff
  1974  bd9e 85b8               	sta v0			; unit
  1975  bda0 c91100             	cmp #17
  1976  bda3 9004               	bcc +
  1977  bda5 a92800             	lda #$28
  1978  bda8 60                 	rts
  1979  bda9 64ba               +	stz v1			; first
  1980  bdab a90f00             	lda #15
  1981  bdae 85bc               	sta v2			; last
  1982  bdb0 a5b8               	lda v0
  1983  bdb2 f005               	beq +
  1984  bdb4 3a                 	dec
  1985  bdb5 85ba               	sta v1
  1986  bdb7 85bc               	sta v2
  1987  bdb9 64be               +	stz v3			; o
  1988  bdbb a5ba               .d	lda v1
  1989  bdbd 8518               	sta io_dev
  1990  bdbf a90200             	lda #2
  1991  bdc2 2010b3             	jsr rd_blk_nt
  1992  bdc5 85c0               	sta v4			; err
  1993  bdc7 e220               	+A8
  1994  bdc9 a4be               	ldy v3
  1995  bdcb a900               	lda #0
  1996  bdcd a21000             	ldx #16
  1997  bdd0 9714               -	sta [ubuf],y
  1998  bdd2 c8                 	iny
  1999  bdd3 ca                 	dex
  2000  bdd4 d0fa               	bne -
  2001  bdd6 a5ba               	lda v1
  2002  bdd8 0a                 	asl
  2003  bdd9 0a                 	asl
  2004  bdda 0a                 	asl
  2005  bddb 0a                 	asl
  2006  bddc a4be               	ldy v3
  2007  bdde 9714               	sta [ubuf],y
  2008  bde0 c220               	+A16
  2009  bde2 a5c0               	lda v4
  2010  bde4 d00d               	bne .err
  2011  bde6 a90013             	lda #BLK
  2012  bde9 201cb4             	jsr isvolhdr
  2013  bdec b01e               	bcs .good
  2014  bdee a95200             	lda #$52
  2015  bdf1 85c0               	sta v4
  2016  bdf3 a5b8               .err	lda v0
  2017  bdf5 f003               	beq +
  2018  bdf7 a5c0               	lda v4			; one device: its error
  2019  bdf9 60                 	rts
  2020  bdfa a5c0               +	lda v4
  2021  bdfc c92800             	cmp #$28
  2022  bdff f047               	beq .next		; no volume file: nothing to say
  2023  be01 e220               	+A8
  2024  be03 a4be               	ldy v3
  2025  be05 c8                 	iny
  2026  be06 9714               	sta [ubuf],y
  2027  be08 c220               	+A16
  2028  be0a 8034               	bra .adv
  2029  be0c a90013             .good	lda #BLK
  2030  be0f a20100             	ldx #1
  2031  be12 2098b1             	jsr setep
  2032  be15 a00e00             	ldy #14
  2033  be18 b122               -	lda (ep),y
  2034  be1a 996011             	sta DPB+name,y
  2035  be1d 88                 	dey
  2036  be1e 88                 	dey
  2037  be1f 10f7               	bpl -
  2038  be21 e220               	+A8
  2039  be23 a560               	lda name
  2040  be25 290f               	and #$0f
  2041  be27 8534               	sta t0
  2042  be29 a4be               	ldy v3
  2043  be2b 1714               	ora [ubuf],y
  2044  be2d 9714               	sta [ubuf],y
  2045  be2f c8                 	iny
  2046  be30 a20100             	ldx #1
  2047  be33 bd6011             -	lda DPB+name,x
  2048  be36 9714               	sta [ubuf],y
  2049  be38 e8                 	inx
  2050  be39 c8                 	iny
  2051  be3a c634               	dec t0
  2052  be3c d0f5               	bne -
  2053  be3e c220               	+A16
  2054  be40 a5be               .adv	lda v3
  2055  be42 18                 	clc
  2056  be43 691000             	adc #16
  2057  be46 85be               	sta v3
  2058  be48 a5ba               .next	lda v1
  2059  be4a c5bc               	cmp v2
  2060  be4c f005               	beq +
  2061  be4e e6ba               	inc v1
  2062  be50 4cbbbd             	jmp .d
  2063  be53 a5b8               +	lda v0
  2064  be55 d007               	bne +
  2065  be57 a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  2066  be59 a90000             	lda #0
  2067  be5c 9714               	sta [ubuf],y
  2068  be5e a90000             +	lda #0
  2069  be61 60                 	rts
  2070                          
  2071                          	!zone c_setprefix
  2072                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  2073  be62 a00100             	ldy #1
  2074  be65 a21000             	ldx #pp
  2075  be68 2068b1             	jsr getptr
  2076  be6b a710               	lda [pp]
  2077  be6d 29ff00             	and #$00ff
  2078  be70 d008               	bne +
  2079  be72 e220               	+A8
  2080  be74 9c001a             	stz PREFIX
  2081  be77 c220               	+A16
  2082  be79 60                 	rts			; (A = 0)
  2083  be7a 2045b3             +	jsr fullpath
  2084  be7d ad441a             	lda PATH		; with its final '/', at most 64
  2085  be80 29ff00             	and #$00ff
  2086  be83 c94000             	cmp #64
  2087  be86 9004               	bcc +
  2088  be88 a94000             	lda #$40
  2089  be8b 60                 	rts
  2090  be8c 20e4b4             +	jsr lookup
  2091  be8f f001               	beq +
  2092  be91 60                 	rts
  2093  be92 a52c               +	lda r_isvol
  2094  be94 d00f               	bne .ok
  2095  be96 adcc1a             	lda ENT
  2096  be99 29f000             	and #$00f0
  2097  be9c c9d000             	cmp #$00d0
  2098  be9f f004               	beq .ok
  2099  bea1 a94b00             	lda #$4b
  2100  bea4 60                 	rts
  2101  bea5 e230               .ok	+AXY8
  2102  bea7 ae441a             	ldx PATH
  2103  beaa bd441a             -	lda PATH,x
  2104  bead 9d001a             	sta PREFIX,x
  2105  beb0 ca                 	dex
  2106  beb1 10f7               	bpl -
  2107  beb3 ae441a             	ldx PATH
  2108  beb6 e8                 	inx
  2109  beb7 a92f               	lda #'/'
  2110  beb9 9d001a             	sta PREFIX,x
  2111  bebc 8e001a             	stx PREFIX
  2112  bebf c230               	+AXY16
  2113  bec1 a90000             	lda #0
  2114  bec4 60                 	rts
  2115                          
  2116                          	!zone c_getprefix
  2117                          c_getprefix			; $C7: +1 data_buffer
  2118  bec5 a00100             	ldy #1
  2119  bec8 a21400             	ldx #ubuf
  2120  becb 2068b1             	jsr getptr
  2121  bece ad001a             	lda PREFIX
  2122  bed1 29ff00             	and #$00ff
  2123  bed4 85b8               	sta v0
  2124  bed6 e220               	+A8
  2125  bed8 a00000             	ldy #0
  2126  bedb b9001a             -	lda PREFIX,y
  2127  bede 9714               	sta [ubuf],y
  2128  bee0 c4b8               	cpy v0
  2129  bee2 f003               	beq +
  2130  bee4 c8                 	iny
  2131  bee5 80f4               	bra -
  2132  bee7 c220               +	+A16
  2133  bee9 a90000             	lda #0
  2134  beec 60                 	rts
  2135                          
  2136                          ; ---------------------------------------------------------------- open files
  2137                          
  2138                          	!zone getfcb
  2139                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  2140  beed 29ff00             	and #$00ff		; there's no such open file
  2141  bef0 f031               	beq .no
  2142  bef2 c90900             	cmp #9
  2143  bef5 b02c               	bcs .no
  2144  bef7 3a                 	dec
  2145  bef8 0a                 	asl
  2146  bef9 0a                 	asl
  2147  befa 0a                 	asl
  2148  befb 0a                 	asl
  2149  befc 0a                 	asl
  2150  befd aa                 	tax
  2151  befe bd0019             	lda FCBT,x
  2152  bf01 29ff00             	and #$00ff
  2153  bf04 f01d               	beq .no
  2154  bf06 8602               	stx curfcb
  2155  bf08 a00000             	ldy #0
  2156  bf0b bd0019             -	lda FCBT,x
  2157  bf0e 994011             	sta DPB+f,y
  2158  bf11 e8                 	inx
  2159  bf12 e8                 	inx
  2160  bf13 c8                 	iny
  2161  bf14 c8                 	iny
  2162  bf15 c02000             	cpy #32
  2163  bf18 d0f1               	bne -
  2164  bf1a a541               	lda f_dev
  2165  bf1c 29ff00             	and #$00ff
  2166  bf1f 8518               	sta io_dev
  2167  bf21 38                 	sec
  2168  bf22 60                 	rts
  2169  bf23 18                 .no	clc
  2170  bf24 60                 	rts
  2171                          
  2172                          	!zone putfcb
  2173                          putfcb				; f back into its slot (curfcb)
  2174  bf25 a602               	ldx curfcb
  2175  bf27 a00000             	ldy #0
  2176  bf2a b94011             -	lda DPB+f,y
  2177  bf2d 9d0019             	sta FCBT,x
  2178  bf30 e8                 	inx
  2179  bf31 e8                 	inx
  2180  bf32 c8                 	iny
  2181  bf33 c8                 	iny
  2182  bf34 c02000             	cpy #32
  2183  bf37 d0f1               	bne -
  2184  bf39 60                 	rts
  2185                          
  2186                          	!zone reffcb
  2187                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2188  bf3a a00100             	ldy #1
  2189  bf3d b70c               	lda [parm],y
  2190  bf3f 20edbe             	jsr getfcb
  2191  bf42 b006               	bcs +
  2192  bf44 a94300             	lda #$43
  2193  bf47 4c07b1             	jmp throw
  2194  bf4a 60                 +	rts
  2195                          
  2196                          	!zone c_open
  2197                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2198  bf4b a00100             	ldy #1
  2199  bf4e a21000             	ldx #pp
  2200  bf51 2068b1             	jsr getptr
  2201  bf54 a00400             	ldy #4
  2202  bf57 a21400             	ldx #ubuf
  2203  bf5a 2068b1             	jsr getptr
  2204  bf5d 2045b3             	jsr fullpath
  2205  bf60 20e4b4             	jsr lookup
  2206  bf63 f001               	beq +
  2207  bf65 60                 	rts
  2208  bf66 adcc1a             +	lda ENT
  2209  bf69 29f000             	and #$00f0
  2210  bf6c 4a                 	lsr
  2211  bf6d 4a                 	lsr
  2212  bf6e 4a                 	lsr
  2213  bf6f 4a                 	lsr
  2214  bf70 85b8               	sta v0			; st
  2215  bf72 a52c               	lda r_isvol
  2216  bf74 f00b               	beq +
  2217  bf76 a90d00             	lda #$0d		; the volume directory: read like a directory
  2218  bf79 85b8               	sta v0
  2219  bf7b 6430               	stz r_block
  2220  bf7d 6432               	stz r_entno
  2221  bf7f 8015               	bra .chk
  2222  bf81 a5b8               +	lda v0
  2223  bf83 c90100             	cmp #$01
  2224  bf86 900a               	bcc .bst
  2225  bf88 c90400             	cmp #$04
  2226  bf8b 9009               	bcc .chk
  2227  bf8d c90d00             	cmp #$0d
  2228  bf90 f004               	beq .chk
  2229  bf92 a94b00             .bst	lda #$4b
  2230  bf95 60                 	rts
  2231  bf96 20c4b5             .chk	jsr isopen
  2232  bf99 a20000             	ldx #0
  2233  bf9c bd0019             -	lda FCBT,x
  2234  bf9f 29ff00             	and #$00ff
  2235  bfa2 f00f               	beq .free
  2236  bfa4 8a                 	txa
  2237  bfa5 18                 	clc
  2238  bfa6 692000             	adc #32
  2239  bfa9 aa                 	tax
  2240  bfaa e00001             	cpx #256
  2241  bfad d0ed               	bne -
  2242  bfaf a94200             	lda #$42
  2243  bfb2 60                 	rts
  2244  bfb3 86ba               .free	stx v1
  2245  bfb5 a21e00             	ldx #30
  2246  bfb8 7440               -	stz f,x
  2247  bfba ca                 	dex
  2248  bfbb ca                 	dex
  2249  bfbc 10fa               	bpl -
  2250  bfbe e220               	+A8
  2251  bfc0 a901               	lda #1
  2252  bfc2 8540               	sta f_used
  2253  bfc4 a52a               	lda r_dev
  2254  bfc6 8541               	sta f_dev
  2255  bfc8 a5b8               	lda v0
  2256  bfca 8542               	sta f_stor
  2257  bfcc adea1a             	lda ENT+$1e
  2258  bfcf 8543               	sta f_acc
  2259  bfd1 a532               	lda r_entno
  2260  bfd3 8547               	sta f_entno
  2261  bfd5 c220               	+A16
  2262  bfd7 a530               	lda r_block
  2263  bfd9 854c               	sta f_dirblk
  2264  bfdb a52c               	lda r_isvol
  2265  bfdd f014               	beq .file
  2266  bfdf a90200             	lda #2
  2267  bfe2 8548               	sta f_key
  2268  bfe4 a90008             	lda #4*512
  2269  bfe7 854e               	sta f_eof
  2270  bfe9 e220               	+A8
  2271  bfeb a901               	lda #$01		; (read only)
  2272  bfed 8543               	sta f_acc
  2273  bfef c220               	+A16
  2274  bff1 8024               	bra .buf
  2275  bff3 addd1a             .file	lda ENT+$11
  2276  bff6 8548               	sta f_key
  2277  bff8 addf1a             	lda ENT+$13
  2278  bffb 854a               	sta f_bused
  2279  bffd ade11a             	lda ENT+$15
  2280  c000 854e               	sta f_eof
  2281  c002 ade31a             	lda ENT+$17
  2282  c005 29ff00             	and #$00ff
  2283  c008 8550               	sta f_eof+2
  2284  c00a a5b8               	lda v0
  2285  c00c c90d00             	cmp #$0d
  2286  c00f d006               	bne .buf
  2287  c011 a9fd00             	lda #$fd		; directories are read only
  2288  c014 203bc0             	jsr dirtyand_acc
  2289  c017 a514               .buf	lda ubuf
  2290  c019 8556               	sta f_iobuf
  2291  c01b a516               	lda ubuf+2
  2292  c01d 8558               	sta f_iobuf+2
  2293  c01f a9ffff             	lda #$ffff
  2294  c022 855a               	sta f_datafb
  2295  c024 a5ba               	lda v1
  2296  c026 8502               	sta curfcb		; (the exit puts f in its slot)
  2297  c028 4a                 	lsr
  2298  c029 4a                 	lsr
  2299  c02a 4a                 	lsr
  2300  c02b 4a                 	lsr
  2301  c02c 4a                 	lsr
  2302  c02d 1a                 	inc
  2303  c02e e220               	+A8
  2304  c030 a00700             	ldy #7
  2305  c033 970c               	sta [parm],y
  2306  c035 c220               	+A16
  2307  c037 a90000             	lda #0
  2308  c03a 60                 	rts
  2309                          	!zone dirtyand_acc
  2310                          dirtyand_acc			; f_acc &= A
  2311  c03b e220               	+A8
  2312  c03d 2543               	and f_acc
  2313  c03f 8543               	sta f_acc
  2314  c041 c220               	+A16
  2315  c043 60                 	rts
  2316                          
  2317                          	!zone c_newline
  2318                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2319  c044 203abf             	jsr reffcb
  2320  c047 a00200             	ldy #2
  2321  c04a b70c               	lda [parm],y
  2322  c04c 8544               	sta f_nlm		; (and f_nlc)
  2323  c04e a90000             	lda #0
  2324  c051 60                 	rts
  2325                          
  2326                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2327                          	!zone flushfcb
  2328                          flushfcb
  2329  c052 a541               	lda f_dev
  2330  c054 29ff00             	and #$00ff
  2331  c057 8518               	sta io_dev
  2332  c059 a546               	lda f_dirty
  2333  c05b 290100             	and #$0001
  2334  c05e f007               	beq +
  2335  c060 a55c               	lda f_datablk
  2336  c062 f003               	beq +
  2337  c064 2001c1             	jsr wrdata
  2338  c067 a9fe00             +	lda #$fe
  2339  c06a 201ab2             	jsr dirtyand
  2340  c06d a546               	lda f_dirty
  2341  c06f 290200             	and #$0002
  2342  c072 f00a               	beq +
  2343  c074 a55e               	lda f_idxblk
  2344  c076 f006               	beq +
  2345  c078 20efc0             	jsr fbuf_idx
  2346  c07b 20dbb2             	jsr wrb
  2347  c07e a9fd00             +	lda #$fd
  2348  c081 201ab2             	jsr dirtyand
  2349  c084 a546               	lda f_dirty
  2350  c086 290400             	and #$0004
  2351  c089 f04f               	beq .ret
  2352  c08b a54c               	lda f_dirblk
  2353  c08d 20eeb2             	jsr rd_blk
  2354  c090 a547               	lda f_entno
  2355  c092 29ff00             	and #$00ff
  2356  c095 aa                 	tax
  2357  c096 a90013             	lda #BLK
  2358  c099 2098b1             	jsr setep
  2359  c09c e220               	+A8
  2360  c09e b222               	lda (ep)
  2361  c0a0 290f               	and #$0f
  2362  c0a2 85b0               	sta w6
  2363  c0a4 a542               	lda f_stor
  2364  c0a6 0a                 	asl
  2365  c0a7 0a                 	asl
  2366  c0a8 0a                 	asl
  2367  c0a9 0a                 	asl
  2368  c0aa 05b0               	ora w6
  2369  c0ac 9222               	sta (ep)
  2370  c0ae a01700             	ldy #$17
  2371  c0b1 a550               	lda f_eof+2
  2372  c0b3 9122               	sta (ep),y
  2373  c0b5 c220               	+A16
  2374  c0b7 a548               	lda f_key
  2375  c0b9 a01100             	ldy #$11
  2376  c0bc 9122               	sta (ep),y
  2377  c0be a54a               	lda f_bused
  2378  c0c0 a01300             	ldy #$13
  2379  c0c3 9122               	sta (ep),y
  2380  c0c5 a54e               	lda f_eof
  2381  c0c7 a01500             	ldy #$15
  2382  c0ca 9122               	sta (ep),y
  2383  c0cc 2038b2             	jsr stamp
  2384  c0cf a02100             	ldy #$21
  2385  c0d2 20f0b1             	jsr putwhen
  2386  c0d5 a54c               	lda f_dirblk
  2387  c0d7 20f3b2             	jsr wr_blk
  2388  c0da a9fb00             .ret	lda #$fb
  2389  c0dd 201ab2             	jsr dirtyand
  2390  c0e0 a90000             	lda #0
  2391  c0e3 60                 	rts
  2392                          
  2393                          	!zone fbuf_data
  2394                          fbuf_data			; io: block A of f's device, f's data buffer
  2395  c0e4 851a               	sta io_blk
  2396  c0e6 a556               	lda f_iobuf
  2397  c0e8 851c               	sta io_buf
  2398  c0ea a558               	lda f_iobuf+2
  2399  c0ec 851e               	sta io_buf+2
  2400  c0ee 60                 	rts
  2401                          	!zone fbuf_idx
  2402                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2403  c0ef 851a               	sta io_blk
  2404  c0f1 a556               	lda f_iobuf
  2405  c0f3 18                 	clc
  2406  c0f4 690002             	adc #512
  2407  c0f7 851c               	sta io_buf
  2408  c0f9 a558               	lda f_iobuf+2
  2409  c0fb 690000             	adc #0
  2410  c0fe 851e               	sta io_buf+2
  2411  c100 60                 	rts
  2412                          	!zone wrdata
  2413                          wrdata				; write the data buffer to f_datablk
  2414  c101 a55c               	lda f_datablk
  2415  c103 20e4c0             	jsr fbuf_data
  2416  c106 4cdbb2             	jmp wrb
  2417                          
  2418                          	!zone loadidx
  2419                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2420  c109 c55e               	cmp f_idxblk
  2421  c10b d001               	bne +
  2422  c10d 60                 	rts
  2423  c10e 85b0               +	sta w6
  2424  c110 a546               	lda f_dirty
  2425  c112 290200             	and #$0002
  2426  c115 f00a               	beq +
  2427  c117 a55e               	lda f_idxblk
  2428  c119 f006               	beq +
  2429  c11b 20efc0             	jsr fbuf_idx
  2430  c11e 20dbb2             	jsr wrb
  2431  c121 a9fd00             +	lda #$fd
  2432  c124 201ab2             	jsr dirtyand
  2433  c127 a5b0               	lda w6
  2434  c129 20efc0             	jsr fbuf_idx
  2435  c12c 20d2b2             	jsr rdb
  2436  c12f a5b0               	lda w6
  2437  c131 855e               	sta f_idxblk
  2438  c133 60                 	rts
  2439                          
  2440                          	!zone fileblock
  2441                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2442  c134 202eb6             	jsr alloc
  2443  c137 e64a               	inc f_bused
  2444  c139 48                 	pha
  2445  c13a a90400             	lda #$04
  2446  c13d 2011b2             	jsr dirtyor
  2447  c140 68                 	pla
  2448  c141 60                 	rts
  2449                          
  2450                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2451                          ; any index blocks, growing the file's storage type) if it isn't there
  2452                          	!zone mapblock
  2453                          mapblock
  2454  c142 64b6               	stz mb
  2455  c144 20fcb5             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  2456  c147 a548               	lda f_key
  2457  c149 f041               	beq .bad
  2458  c14b c528               	cmp vb_total
  2459  c14d b03d               	bcs .bad
  2460  c14f a542               	lda f_stor
  2461  c151 29ff00             	and #$00ff
  2462  c154 c90d00             	cmp #$0d
  2463  c157 d039               	bne .nd
  2464  c159 a548               	lda f_key		; a directory: follow the chain
  2465  c15b 85a6               	sta w1
  2466  c15d 20aeb4             	jsr dirok
  2467  c160 64aa               	stz w3			; (the previous block)
  2468  c162 a5b2               	lda fb
  2469  c164 85a8               	sta w2
  2470  c166 a5a8               -	lda w2
  2471  c168 f01d               	beq +
  2472  c16a a5a6               	lda w1
  2473  c16c f019               	beq +
  2474  c16e c6a8               	dec w2
  2475  c170 a5a6               	lda w1
  2476  c172 a6aa               	ldx w3
  2477  c174 20ceb4             	jsr dirread
  2478  c177 a5a6               	lda w1
  2479  c179 85aa               	sta w3
  2480  c17b ad0213             	lda BLK+2
  2481  c17e 85a6               	sta w1
  2482  c180 f0e4               	beq -
  2483  c182 20aeb4             	jsr dirok
  2484  c185 80df               	bra -
  2485  c187 a5a6               +	lda w1
  2486  c189 85b6               	sta mb
  2487  c18b 60                 	rts
  2488  c18c a95a00             .bad	lda #$5a
  2489  c18f 4c07b1             	jmp throw
  2490  c192 a5b2               .nd	lda fb
  2491  c194 c90080             	cmp #128*256
  2492  c197 9006               	bcc +
  2493  c199 a94d00             	lda #$4d
  2494  c19c 4c07b1             	jmp throw
  2495  c19f a542               +	lda f_stor
  2496  c1a1 29ff00             	and #$00ff
  2497  c1a4 c90100             	cmp #$01
  2498  c1a7 d036               	bne .notseed
  2499  c1a9 a5b2               	lda fb
  2500  c1ab d005               	bne +
  2501  c1ad a548               	lda f_key
  2502  c1af 85b6               	sta mb
  2503  c1b1 60                 	rts
  2504  c1b2 a5b4               +	lda alloc_f
  2505  c1b4 d001               	bne +
  2506  c1b6 60                 	rts
  2507  c1b7 2034c1             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2508  c1ba 85aa               	sta w3
  2509  c1bc 2009c1             	jsr loadidx
  2510  c1bf e220               	+A8
  2511  c1c1 a00002             	ldy #512
  2512  c1c4 a548               	lda f_key
  2513  c1c6 9756               	sta [f_iobuf],y
  2514  c1c8 a00003             	ldy #768
  2515  c1cb a549               	lda f_key+1
  2516  c1cd 9756               	sta [f_iobuf],y
  2517  c1cf a902               	lda #$02
  2518  c1d1 8542               	sta f_stor
  2519  c1d3 c220               	+A16
  2520  c1d5 a90200             	lda #$02
  2521  c1d8 2011b2             	jsr dirtyor
  2522  c1db a5aa               	lda w3
  2523  c1dd 8548               	sta f_key
  2524                          .notseed
  2525  c1df a548               	lda f_key
  2526  c1e1 85ac               	sta w4			; ib
  2527  c1e3 a542               	lda f_stor
  2528  c1e5 29ff00             	and #$00ff
  2529  c1e8 c90200             	cmp #$02
  2530  c1eb d036               	bne .tree
  2531  c1ed a5b2               	lda fb
  2532  c1ef c90001             	cmp #256
  2533  c1f2 b003               	bcs +
  2534  c1f4 4c81c2             	jmp .idx
  2535  c1f7 a5b4               +	lda alloc_f
  2536  c1f9 d001               	bne +
  2537  c1fb 60                 	rts
  2538  c1fc 2034c1             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2539  c1ff 85aa               	sta w3
  2540  c201 20f8b2             	jsr rd_blk2
  2541  c204 e220               	+A8
  2542  c206 a548               	lda f_key
  2543  c208 8d0015             	sta BLK2
  2544  c20b a549               	lda f_key+1
  2545  c20d 8d0016             	sta BLK2+256
  2546  c210 c220               	+A16
  2547  c212 a5aa               	lda w3
  2548  c214 2000b3             	jsr wr_blk2
  2549  c217 a5aa               	lda w3
  2550  c219 8548               	sta f_key
  2551  c21b e220               	+A8
  2552  c21d a903               	lda #$03
  2553  c21f 8542               	sta f_stor
  2554  c221 c220               	+A16
  2555  c223 a542               .tree	lda f_stor
  2556  c225 29ff00             	and #$00ff
  2557  c228 c90300             	cmp #$03
  2558  c22b d054               	bne .idx
  2559  c22d a5b2               	lda fb
  2560  c22f eb                 	xba
  2561  c230 29ff00             	and #$00ff
  2562  c233 85ae               	sta w5			; mi
  2563  c235 a548               	lda f_key
  2564  c237 20f8b2             	jsr rd_blk2
  2565  c23a a6ae               	ldx w5
  2566  c23c bd0015             	lda BLK2,x
  2567  c23f 29ff00             	and #$00ff
  2568  c242 85ac               	sta w4
  2569  c244 bd0016             	lda BLK2+256,x
  2570  c247 29ff00             	and #$00ff
  2571  c24a eb                 	xba
  2572  c24b 05ac               	ora w4
  2573  c24d 85ac               	sta w4
  2574  c24f c528               	cmp vb_total
  2575  c251 b009               	bcs .bad3
  2576  c253 a5ac               	lda w4
  2577  c255 d02a               	bne .idx
  2578  c257 a5b4               	lda alloc_f
  2579  c259 d007               	bne +
  2580  c25b 60                 	rts
  2581  c25c a95a00             .bad3	lda #$5a
  2582  c25f 4c07b1             	jmp throw
  2583  c262 2034c1             +	jsr fileblock
  2584  c265 85ac               	sta w4
  2585  c267 a548               	lda f_key
  2586  c269 20f8b2             	jsr rd_blk2
  2587  c26c a6ae               	ldx w5
  2588  c26e e220               	+A8
  2589  c270 a5ac               	lda w4
  2590  c272 9d0015             	sta BLK2,x
  2591  c275 a5ad               	lda w4+1
  2592  c277 9d0016             	sta BLK2+256,x
  2593  c27a c220               	+A16
  2594  c27c a548               	lda f_key
  2595  c27e 2000b3             	jsr wr_blk2
  2596  c281 a5ac               .idx	lda w4
  2597  c283 2009c1             	jsr loadidx
  2598  c286 a5b2               	lda fb
  2599  c288 29ff00             	and #$00ff
  2600  c28b 18                 	clc
  2601  c28c 690002             	adc #512
  2602  c28f a8                 	tay
  2603  c290 b756               	lda [f_iobuf],y
  2604  c292 29ff00             	and #$00ff
  2605  c295 85b6               	sta mb
  2606  c297 98                 	tya
  2607  c298 18                 	clc
  2608  c299 690001             	adc #256
  2609  c29c a8                 	tay
  2610  c29d b756               	lda [f_iobuf],y
  2611  c29f 29ff00             	and #$00ff
  2612  c2a2 eb                 	xba
  2613  c2a3 05b6               	ora mb
  2614  c2a5 85b6               	sta mb
  2615  c2a7 c528               	cmp vb_total
  2616  c2a9 b034               	bcs .bad2
  2617  c2ab a5b6               	lda mb
  2618  c2ad d02f               	bne .ret
  2619  c2af a5b4               	lda alloc_f
  2620  c2b1 f02b               	beq .ret
  2621  c2b3 2034c1             	jsr fileblock
  2622  c2b6 85b6               	sta mb
  2623  c2b8 a5b2               	lda fb
  2624  c2ba 29ff00             	and #$00ff
  2625  c2bd 18                 	clc
  2626  c2be 690002             	adc #512
  2627  c2c1 a8                 	tay
  2628  c2c2 e220               	+A8
  2629  c2c4 a5b6               	lda mb
  2630  c2c6 9756               	sta [f_iobuf],y
  2631  c2c8 c220               	+A16
  2632  c2ca 98                 	tya
  2633  c2cb 18                 	clc
  2634  c2cc 690001             	adc #256
  2635  c2cf a8                 	tay
  2636  c2d0 e220               	+A8
  2637  c2d2 a5b7               	lda mb+1
  2638  c2d4 9756               	sta [f_iobuf],y
  2639  c2d6 c220               	+A16
  2640  c2d8 a90200             	lda #$02
  2641  c2db 2011b2             	jsr dirtyor
  2642  c2de 60                 .ret	rts
  2643  c2df a95a00             .bad2	lda #$5a
  2644  c2e2 4c07b1             	jmp throw
  2645                          
  2646                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2647                          	!zone loaddata
  2648                          loaddata
  2649  c2e5 a55a               	lda f_datafb
  2650  c2e7 c5b2               	cmp fb
  2651  c2e9 d009               	bne .diff
  2652  c2eb a55c               	lda f_datablk
  2653  c2ed d004               	bne .ret
  2654  c2ef a5b4               	lda alloc_f
  2655  c2f1 d015               	bne .map
  2656  c2f3 60                 .ret	rts
  2657  c2f4 a546               .diff	lda f_dirty
  2658  c2f6 290100             	and #$0001
  2659  c2f9 f007               	beq +
  2660  c2fb a55c               	lda f_datablk
  2661  c2fd f003               	beq +
  2662  c2ff 2001c1             	jsr wrdata
  2663  c302 a9fe00             +	lda #$fe
  2664  c305 201ab2             	jsr dirtyand
  2665  c308 2042c1             .map	jsr mapblock
  2666  c30b a55a               	lda f_datafb
  2667  c30d c5b2               	cmp fb
  2668  c30f f018               	beq .set
  2669  c311 a5b6               	lda mb
  2670  c313 f008               	beq .zero
  2671  c315 20e4c0             	jsr fbuf_data
  2672  c318 20d2b2             	jsr rdb
  2673  c31b 800c               	bra .set
  2674  c31d a0fe01             .zero	ldy #510
  2675  c320 a90000             	lda #0
  2676  c323 9756               -	sta [f_iobuf],y
  2677  c325 88                 	dey
  2678  c326 88                 	dey
  2679  c327 10fa               	bpl -
  2680  c329 a5b2               .set	lda fb
  2681  c32b 855a               	sta f_datafb
  2682  c32d a5b6               	lda mb
  2683  c32f 855c               	sta f_datablk
  2684  c331 60                 	rts
  2685                          
  2686                          	!zone markgeeof
  2687                          markgeeof			; carry set if f_mark >= f_eof
  2688  c332 a554               	lda f_mark+2
  2689  c334 c550               	cmp f_eof+2
  2690  c336 d004               	bne +
  2691  c338 a552               	lda f_mark
  2692  c33a c54e               	cmp f_eof
  2693  c33c 60                 +	rts
  2694                          
  2695                          	!zone c_read
  2696                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2697  c33d a90000             	lda #0			; +7 trans_count (r)
  2698  c340 a00700             	ldy #7
  2699  c343 970c               	sta [parm],y
  2700  c345 203abf             	jsr reffcb
  2701  c348 a00200             	ldy #2
  2702  c34b a21400             	ldx #ubuf
  2703  c34e 2068b1             	jsr getptr
  2704  c351 a00500             	ldy #5
  2705  c354 b70c               	lda [parm],y
  2706  c356 85cc               	sta count
  2707  c358 64ca               	stz trans
  2708  c35a a543               	lda f_acc
  2709  c35c 290100             	and #$0001
  2710  c35f d004               	bne +
  2711  c361 a94e00             	lda #$4e
  2712  c364 60                 	rts
  2713  c365 2032c3             +	jsr markgeeof
  2714  c368 9008               	bcc +
  2715  c36a a5cc               	lda count
  2716  c36c f003               	beq ++
  2717  c36e a94c00             	lda #$4c
  2718  c371 60                 ++	rts
  2719  c372 a984c3             +	lda #readloop
  2720  c375 8520               	sta tryvec
  2721  c377 2010b1             	jsr trycall
  2722                          	!zone transout
  2723                          transout			; (A = the error) the transfer count into the table
  2724  c37a 48                 	pha
  2725  c37b a5ca               	lda trans
  2726  c37d a00700             	ldy #7
  2727  c380 970c               	sta [parm],y
  2728  c382 68                 	pla
  2729  c383 60                 	rts
  2730                          	!zone readloop
  2731                          readloop
  2732  c384 a5ca               	lda trans
  2733  c386 c5cc               	cmp count
  2734  c388 b03c               	bcs .done
  2735  c38a 2032c3             	jsr markgeeof
  2736  c38d b037               	bcs .done
  2737  c38f a553               	lda f_mark+1
  2738  c391 4a                 	lsr
  2739  c392 85b2               	sta fb
  2740  c394 64b4               	stz alloc_f
  2741  c396 20e5c2             	jsr loaddata
  2742  c399 a552               	lda f_mark
  2743  c39b 29ff01             	and #$01ff
  2744  c39e a8                 	tay
  2745  c39f e220               	+A8
  2746  c3a1 b756               	lda [f_iobuf],y
  2747  c3a3 a4ca               	ldy trans
  2748  c3a5 9714               	sta [ubuf],y
  2749  c3a7 85ce               	sta ch
  2750  c3a9 c220               	+A16
  2751  c3ab e6ca               	inc trans
  2752  c3ad e652               	inc f_mark
  2753  c3af d002               	bne +
  2754  c3b1 e654               	inc f_mark+2
  2755  c3b3 a544               +	lda f_nlm
  2756  c3b5 29ff00             	and #$00ff
  2757  c3b8 f0ca               	beq readloop
  2758  c3ba e220               	+A8
  2759  c3bc a5ce               	lda ch
  2760  c3be 2544               	and f_nlm
  2761  c3c0 c545               	cmp f_nlc
  2762  c3c2 c220               	+A16
  2763  c3c4 d0be               	bne readloop
  2764  c3c6 a90000             .done	lda #0
  2765  c3c9 60                 	rts
  2766                          
  2767                          	!zone c_write
  2768                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2769  c3ca a90000             	lda #0			; +7 trans_count (r)
  2770  c3cd a00700             	ldy #7
  2771  c3d0 970c               	sta [parm],y
  2772  c3d2 203abf             	jsr reffcb
  2773  c3d5 a00200             	ldy #2
  2774  c3d8 a21400             	ldx #ubuf
  2775  c3db 2068b1             	jsr getptr
  2776  c3de a00500             	ldy #5
  2777  c3e1 b70c               	lda [parm],y
  2778  c3e3 85cc               	sta count
  2779  c3e5 64ca               	stz trans
  2780  c3e7 a543               	lda f_acc
  2781  c3e9 290200             	and #$0002
  2782  c3ec d004               	bne +
  2783  c3ee a94e00             	lda #$4e
  2784  c3f1 60                 	rts
  2785  c3f2 a9fdc3             +	lda #writeloop
  2786  c3f5 8520               	sta tryvec
  2787  c3f7 2010b1             	jsr trycall
  2788  c3fa 4c7ac3             	jmp transout
  2789                          	!zone writeloop
  2790                          writeloop
  2791  c3fd a5ca               	lda trans
  2792  c3ff c5cc               	cmp count
  2793  c401 b061               	bcs .done
  2794  c403 a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2795  c405 c9ff00             	cmp #$00ff
  2796  c408 d00b               	bne +
  2797  c40a a552               	lda f_mark
  2798  c40c c9ffff             	cmp #$ffff
  2799  c40f d004               	bne +
  2800  c411 a94d00             	lda #$4d
  2801  c414 60                 	rts
  2802  c415 a553               +	lda f_mark+1
  2803  c417 4a                 	lsr
  2804  c418 85b2               	sta fb
  2805  c41a a90100             	lda #1
  2806  c41d 85b4               	sta alloc_f
  2807  c41f 20e5c2             	jsr loaddata
  2808  c422 a4ca               	ldy trans
  2809  c424 e220               	+A8
  2810  c426 b714               	lda [ubuf],y
  2811  c428 85ce               	sta ch
  2812  c42a c220               	+A16
  2813  c42c a552               	lda f_mark
  2814  c42e 29ff01             	and #$01ff
  2815  c431 a8                 	tay
  2816  c432 e220               	+A8
  2817  c434 a5ce               	lda ch
  2818  c436 9756               	sta [f_iobuf],y
  2819  c438 c220               	+A16
  2820  c43a a90100             	lda #$01
  2821  c43d 2011b2             	jsr dirtyor
  2822  c440 e6ca               	inc trans
  2823  c442 e652               	inc f_mark
  2824  c444 d002               	bne +
  2825  c446 e654               	inc f_mark+2
  2826  c448 a550               +	lda f_eof+2		; past the end: the end moves
  2827  c44a c554               	cmp f_mark+2
  2828  c44c d004               	bne +
  2829  c44e a54e               	lda f_eof
  2830  c450 c552               	cmp f_mark
  2831  c452 b0a9               +	bcs writeloop
  2832  c454 a552               	lda f_mark
  2833  c456 854e               	sta f_eof
  2834  c458 a554               	lda f_mark+2
  2835  c45a 8550               	sta f_eof+2
  2836  c45c a90400             	lda #$04
  2837  c45f 2011b2             	jsr dirtyor
  2838  c462 8099               	bra writeloop
  2839  c464 a5cc               .done	lda count
  2840  c466 f006               	beq +
  2841  c468 a90400             	lda #$04		; (the modification date)
  2842  c46b 2011b2             	jsr dirtyor
  2843  c46e a90000             +	lda #0
  2844  c471 60                 	rts
  2845                          
  2846                          	!zone c_flush
  2847                          c_flush				; $CD: +1 ref_num (0 = all)
  2848  c472 a00100             	ldy #1
  2849  c475 b70c               	lda [parm],y
  2850  c477 29ff00             	and #$00ff
  2851  c47a d032               	bne .one
  2852  c47c a20000             	ldx #0
  2853  c47f 86c2               .all	stx v5
  2854  c481 bd0019             	lda FCBT,x
  2855  c484 29ff00             	and #$00ff
  2856  c487 f015               	beq .next
  2857  c489 8a                 	txa
  2858  c48a 4a                 	lsr
  2859  c48b 4a                 	lsr
  2860  c48c 4a                 	lsr
  2861  c48d 4a                 	lsr
  2862  c48e 4a                 	lsr
  2863  c48f 1a                 	inc
  2864  c490 20edbe             	jsr getfcb
  2865  c493 2052c0             	jsr flushfcb
  2866  c496 2025bf             	jsr putfcb
  2867  c499 a9ffff             	lda #$ffff
  2868  c49c 8502               	sta curfcb
  2869  c49e a5c2               .next	lda v5
  2870  c4a0 18                 	clc
  2871  c4a1 692000             	adc #32
  2872  c4a4 aa                 	tax
  2873  c4a5 e00001             	cpx #256
  2874  c4a8 d0d5               	bne .all
  2875  c4aa a90000             	lda #0
  2876  c4ad 60                 	rts
  2877  c4ae 20edbe             .one	jsr getfcb
  2878  c4b1 b004               	bcs +
  2879  c4b3 a94300             	lda #$43
  2880  c4b6 60                 	rts
  2881  c4b7 4c52c0             +	jmp flushfcb
  2882                          
  2883                          	!zone c_close
  2884                          c_close				; $CC: +1 ref_num (0 = all)
  2885  c4ba a00100             	ldy #1
  2886  c4bd b70c               	lda [parm],y
  2887  c4bf 29ff00             	and #$00ff
  2888  c4c2 d044               	bne .one
  2889  c4c4 64c4               	stz v6			; err
  2890  c4c6 a20000             	ldx #0
  2891  c4c9 86c2               .all	stx v5
  2892  c4cb bd0019             	lda FCBT,x
  2893  c4ce 29ff00             	and #$00ff
  2894  c4d1 f026               	beq .next
  2895  c4d3 8a                 	txa
  2896  c4d4 4a                 	lsr
  2897  c4d5 4a                 	lsr
  2898  c4d6 4a                 	lsr
  2899  c4d7 4a                 	lsr
  2900  c4d8 4a                 	lsr
  2901  c4d9 1a                 	inc
  2902  c4da 20edbe             	jsr getfcb
  2903  c4dd a952c0             	lda #flushfcb
  2904  c4e0 8520               	sta tryvec
  2905  c4e2 2010b1             	jsr trycall
  2906  c4e5 a6c4               	ldx v6
  2907  c4e7 d002               	bne +
  2908  c4e9 85c4               	sta v6
  2909  c4eb e220               +	+A8
  2910  c4ed 6440               	stz f_used
  2911  c4ef c220               	+A16
  2912  c4f1 2025bf             	jsr putfcb
  2913  c4f4 a9ffff             	lda #$ffff
  2914  c4f7 8502               	sta curfcb
  2915  c4f9 a5c2               .next	lda v5
  2916  c4fb 18                 	clc
  2917  c4fc 692000             	adc #32
  2918  c4ff aa                 	tax
  2919  c500 e00001             	cpx #256
  2920  c503 d0c4               	bne .all
  2921  c505 a5c4               	lda v6
  2922  c507 60                 	rts
  2923  c508 20edbe             .one	jsr getfcb
  2924  c50b b004               	bcs +
  2925  c50d a94300             	lda #$43
  2926  c510 60                 	rts
  2927  c511 e220               +	+A8
  2928  c513 6440               	stz f_used		; (closed even if the flush fails)
  2929  c515 c220               	+A16
  2930  c517 4c52c0             	jmp flushfcb
  2931                          
  2932                          	!zone c_setmark
  2933                          c_setmark			; $CE: +1 ref_num, +2 position
  2934  c51a 203abf             	jsr reffcb
  2935  c51d 203cc5             	jsr parm24
  2936  c520 a550               	lda f_eof+2
  2937  c522 c5c8               	cmp v8
  2938  c524 d004               	bne +
  2939  c526 a54e               	lda f_eof
  2940  c528 c5c6               	cmp v7
  2941  c52a b004               +	bcs +
  2942  c52c a94d00             	lda #$4d
  2943  c52f 60                 	rts
  2944  c530 a5c6               +	lda v7
  2945  c532 8552               	sta f_mark
  2946  c534 a5c8               	lda v8
  2947  c536 8554               	sta f_mark+2
  2948  c538 a90000             	lda #0
  2949  c53b 60                 	rts
  2950                          
  2951                          	!zone parm24
  2952                          parm24				; v8:v7 = the 3 byte value at +2
  2953  c53c a00200             	ldy #2
  2954  c53f b70c               	lda [parm],y
  2955  c541 85c6               	sta v7
  2956  c543 a00400             	ldy #4
  2957  c546 b70c               	lda [parm],y
  2958  c548 29ff00             	and #$00ff
  2959  c54b 85c8               	sta v8
  2960  c54d 60                 	rts
  2961                          
  2962                          	!zone out24
  2963                          out24				; the 3 byte value v8:v7 to +2
  2964  c54e a5c6               	lda v7
  2965  c550 a00200             	ldy #2
  2966  c553 970c               	sta [parm],y
  2967  c555 e220               	+A8
  2968  c557 a5c8               	lda v8
  2969  c559 a00400             	ldy #4
  2970  c55c 970c               	sta [parm],y
  2971  c55e c220               	+A16
  2972  c560 a90000             	lda #0
  2973  c563 60                 	rts
  2974                          
  2975                          	!zone c_getmark
  2976                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2977  c564 203abf             	jsr reffcb
  2978  c567 a552               	lda f_mark
  2979  c569 85c6               	sta v7
  2980  c56b a554               	lda f_mark+2
  2981  c56d 85c8               	sta v8
  2982  c56f 80dd               	bra out24
  2983                          
  2984                          	!zone c_geteof
  2985                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2986  c571 203abf             	jsr reffcb
  2987  c574 a54e               	lda f_eof
  2988  c576 85c6               	sta v7
  2989  c578 a550               	lda f_eof+2
  2990  c57a 85c8               	sta v8
  2991  c57c 80d0               	bra out24
  2992                          
  2993                          	!zone c_seteof
  2994                          c_seteof			; $D0: +1 ref_num, +2 eof
  2995  c57e 203abf             	jsr reffcb
  2996  c581 a543               	lda f_acc
  2997  c583 290200             	and #$0002
  2998  c586 d004               	bne +
  2999  c588 a94e00             	lda #$4e
  3000  c58b 60                 	rts
  3001  c58c 203cc5             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  3002  c58f a5c8               	lda v8
  3003  c591 c550               	cmp f_eof+2
  3004  c593 d004               	bne +
  3005  c595 a5c6               	lda v7
  3006  c597 c54e               	cmp f_eof
  3007  c599 9003               +	bcc +
  3008  c59b 4c1cc6             	jmp .set
  3009  c59e 2052c0             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  3010  c5a1 a5c6               	lda v7			; always stays)
  3011  c5a3 18                 	clc
  3012  c5a4 69ff01             	adc #511
  3013  c5a7 85d0               	sta dv0
  3014  c5a9 a5c8               	lda v8
  3015  c5ab 690000             	adc #0
  3016  c5ae 85d2               	sta dv1
  3017  c5b0 2023b2             	jsr div512
  3018  c5b3 d003               	bne +
  3019  c5b5 a90100             	lda #1
  3020  c5b8 85b8               +	sta v0			; keep
  3021  c5ba a54e               	lda f_eof
  3022  c5bc 18                 	clc
  3023  c5bd 69ff01             	adc #511
  3024  c5c0 85d0               	sta dv0
  3025  c5c2 a550               	lda f_eof+2
  3026  c5c4 690000             	adc #0
  3027  c5c7 85d2               	sta dv1
  3028  c5c9 2023b2             	jsr div512
  3029  c5cc 85ba               	sta v1			; have
  3030  c5ce a5b8               	lda v0
  3031  c5d0 85bc               	sta v2			; fb
  3032  c5d2 a5bc               .l	lda v2
  3033  c5d4 c5ba               	cmp v1
  3034  c5d6 b03a               	bcs .done
  3035  c5d8 85b2               	sta fb
  3036  c5da 64b4               	stz alloc_f
  3037  c5dc 2042c1             	jsr mapblock
  3038  c5df a5b6               	lda mb
  3039  c5e1 f02b               	beq .next
  3040  c5e3 20beb6             	jsr release
  3041  c5e6 a5bc               	lda v2
  3042  c5e8 29ff00             	and #$00ff
  3043  c5eb 18                 	clc
  3044  c5ec 690002             	adc #512
  3045  c5ef a8                 	tay
  3046  c5f0 e220               	+A8
  3047  c5f2 a900               	lda #0
  3048  c5f4 9756               	sta [f_iobuf],y
  3049  c5f6 c220               	+A16
  3050  c5f8 98                 	tya
  3051  c5f9 18                 	clc
  3052  c5fa 690001             	adc #256
  3053  c5fd a8                 	tay
  3054  c5fe e220               	+A8
  3055  c600 a900               	lda #0
  3056  c602 9756               	sta [f_iobuf],y
  3057  c604 c220               	+A16
  3058  c606 a90200             	lda #$02
  3059  c609 2011b2             	jsr dirtyor
  3060  c60c c64a               	dec f_bused
  3061  c60e e6bc               .next	inc v2
  3062  c610 80c0               	bra .l
  3063  c612 2052c0             .done	jsr flushfcb
  3064  c615 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  3065  c618 855a               	sta f_datafb
  3066  c61a 645c               	stz f_datablk
  3067  c61c a5c6               .set	lda v7
  3068  c61e 854e               	sta f_eof
  3069  c620 a5c8               	lda v8
  3070  c622 8550               	sta f_eof+2
  3071  c624 a554               	lda f_mark+2		; mark > eof: mark = eof
  3072  c626 c5c8               	cmp v8
  3073  c628 d004               	bne +
  3074  c62a a552               	lda f_mark
  3075  c62c c5c6               	cmp v7
  3076  c62e f00a               +	beq +
  3077  c630 9008               	bcc +
  3078  c632 a5c6               	lda v7
  3079  c634 8552               	sta f_mark
  3080  c636 a5c8               	lda v8
  3081  c638 8554               	sta f_mark+2
  3082  c63a a90400             +	lda #$04
  3083  c63d 2011b2             	jsr dirtyor
  3084  c640 a90000             	lda #0
  3085  c643 60                 	rts
  3086                          
  3087                          	!zone c_setbuf
  3088                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  3089  c644 203abf             	jsr reffcb
  3090  c647 a00200             	ldy #2
  3091  c64a a21400             	ldx #ubuf
  3092  c64d 2068b1             	jsr getptr
  3093  c650 a00000             	ldy #0
  3094  c653 b756               -	lda [f_iobuf],y
  3095  c655 9714               	sta [ubuf],y
  3096  c657 c8                 	iny
  3097  c658 c8                 	iny
  3098  c659 c00004             	cpy #1024
  3099  c65c d0f5               	bne -
  3100  c65e a514               	lda ubuf
  3101  c660 8556               	sta f_iobuf
  3102  c662 a516               	lda ubuf+2
  3103  c664 8558               	sta f_iobuf+2
  3104  c666 a90000             	lda #0
  3105  c669 60                 	rts
  3106                          
  3107                          	!zone c_getbuf
  3108                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  3109  c66a 203abf             	jsr reffcb
  3110  c66d a556               	lda f_iobuf
  3111  c66f 85c6               	sta v7
  3112  c671 a558               	lda f_iobuf+2
  3113  c673 85c8               	sta v8
  3114  c675 4c4ec5             	jmp out24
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
  3210  c678 08                 	php
  3211  c679 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  3212  c67b da                 	phx
  3213  c67c 5a                 	phy
  3214  c67d 0b                 	phd
  3215  c67e 8b                 	phb
  3216  c67f a90012             	lda #FIDP
  3217  c682 5b                 	tcd
  3218  c683 f40000             	pea $0000
  3219  c686 ab                 	plb
  3220  c687 ab                 	plb
  3221  c688 a9ecd62003d6       	+PUTS fibanner
  3222  c68e a903d72003d6       .cmd	+PUTS fiprompt
  3223  c694 209ed6             	jsr figetline
  3224  c697 e220               	+A8			; the command: its first letter, then the argument (anything
  3225  c699 a20000             	ldx #0			; after the first space)
  3226  c69c bd001c             -	lda FI_LINE,x
  3227  c69f c920               	cmp #' '
  3228  c6a1 d003               	bne +
  3229  c6a3 e8                 	inx
  3230  c6a4 80f6               	bra -
  3231  c6a6 c961               +	cmp #'a'
  3232  c6a8 9006               	bcc +
  3233  c6aa c97b               	cmp #'z'+1
  3234  c6ac b002               	bcs +
  3235  c6ae e91f               	sbc #$1f
  3236  c6b0 8532               +	sta ficmd
  3237  c6b2 6433               	stz ficmd+1
  3238  c6b4 48                 	pha
  3239  c6b5 bd011c             	lda FI_LINE+1,x		; the second letter: only O matters (o and O, and nothing
  3240  c6b8 29df               	and #$df		; else, AND $DF to O)
  3241  c6ba 8534               	sta ficmd2
  3242  c6bc 6435               	stz ficmd2+1
  3243  c6be 68                 	pla
  3244  c6bf c900               	cmp #0
  3245  c6c1 f016               	beq .arg
  3246  c6c3 bd001c             -	lda FI_LINE,x
  3247  c6c6 f011               	beq .arg
  3248  c6c8 c920               	cmp #' '
  3249  c6ca f003               	beq +
  3250  c6cc e8                 	inx
  3251  c6cd 80f4               	bra -
  3252                          +
  3253  c6cf bd001c             -	lda FI_LINE,x
  3254  c6d2 c920               	cmp #' '
  3255  c6d4 d003               	bne .arg
  3256  c6d6 e8                 	inx
  3257  c6d7 80f6               	bra -
  3258  c6d9 a00000             .arg	ldy #0
  3259  c6dc bd001c             -	lda FI_LINE,x
  3260  c6df f007               	beq +
  3261  c6e1 c8                 	iny
  3262  c6e2 99001d             	sta FI_ARG,y
  3263  c6e5 e8                 	inx
  3264  c6e6 80f4               	bra -
  3265                          +
  3266  c6e8 c00000             -	cpy #0			; (trailing spaces off)
  3267  c6eb f00a               	beq +
  3268  c6ed b9001d             	lda FI_ARG,y
  3269  c6f0 c920               	cmp #' '
  3270  c6f2 d003               	bne +
  3271  c6f4 88                 	dey
  3272  c6f5 80f1               	bra -
  3273  c6f7 98                 +	tya
  3274  c6f8 8d001d             	sta FI_ARG
  3275  c6fb c220               	+A16
  3276  c6fd a532               	lda ficmd
  3277  c6ff f08d               	beq .cmd
  3278  c701 c94f00             	cmp #'O'
  3279  c704 d006               	bne +
  3280  c706 20abc7             	jsr fionline
  3281  c709 4c8ec6             	jmp .cmd
  3282  c70c c95000             +	cmp #'P'
  3283  c70f d006               	bne +
  3284  c711 2054c8             	jsr fiprefix
  3285  c714 4c8ec6             	jmp .cmd
  3286  c717 c94300             +	cmp #'C'
  3287  c71a d013               	bne ++
  3288  c71c a634               	ldx ficmd2		; CO...: COPY; C, CA...: catalog
  3289  c71e e04f00             	cpx #'O'
  3290  c721 d006               	bne +
  3291  c723 207bc9             	jsr ficopycmd
  3292  c726 4c8ec6             	jmp .cmd
  3293  c729 20c0c8             +	jsr ficcmd
  3294  c72c 4c8ec6             	jmp .cmd
  3295  c72f c94400             ++	cmp #'D'
  3296  c732 d006               	bne +
  3297  c734 20f7c9             	jsr fidelete
  3298  c737 4c8ec6             	jmp .cmd
  3299  c73a c95200             +	cmp #'R'
  3300  c73d d006               	bne +
  3301  c73f 2054c9             	jsr firename
  3302  c742 4c8ec6             	jmp .cmd
  3303  c745 c95300             +	cmp #'S'
  3304  c748 d006               	bne +
  3305  c74a 2085c9             	jsr fisavecmd
  3306  c74d 4c8ec6             	jmp .cmd
  3307  c750 c94c00             +	cmp #'L'
  3308  c753 d006               	bne +
  3309  c755 20cbc9             	jsr filoadcmd
  3310  c758 4c8ec6             	jmp .cmd
  3311  c75b c95400             +	cmp #'T'
  3312  c75e d013               	bne ++
  3313  c760 a634               	ldx ficmd2		; TY...: TYPE (show a file); T: set its type
  3314  c762 e05900             	cpx #'Y'
  3315  c765 d006               	bne +
  3316  c767 200ed0             	jsr fityshow
  3317  c76a 4c8ec6             	jmp .cmd
  3318  c76d 20a3c9             +	jsr fitypecmd
  3319  c770 4c8ec6             	jmp .cmd
  3320  c773 c94800             ++	cmp #'H'
  3321  c776 d006               	bne +
  3322  c778 2013d0             	jsr fihexcmd
  3323  c77b 4c8ec6             	jmp .cmd
  3324  c77e c94d00             +	cmp #'M'
  3325  c781 d006               	bne +
  3326  c783 201ec9             	jsr fimkdir
  3327  c786 4c8ec6             	jmp .cmd
  3328  c789 c93f00             +	cmp #'?'
  3329  c78c d009               	bne +
  3330  c78e a90ad72003d6       	+PUTS fihelp
  3331  c794 4c8ec6             	jmp .cmd
  3332  c797 c95100             +	cmp #'Q'
  3333  c79a f009               	beq .quit
  3334  c79c a9fad92003d6       	+PUTS fiunknown
  3335  c7a2 4c8ec6             	jmp .cmd
  3336  c7a5 ab                 .quit	plb
  3337  c7a6 2b                 	pld
  3338  c7a7 7a                 	ply
  3339  c7a8 fa                 	plx
  3340  c7a9 28                 	plp
  3341  c7aa 6b                 	rtl
  3342                          
  3343                          	!zone fionline
  3344                          fionline			; O: the volumes online
  3345  c7ab a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
  3346  c7ae a90000             	lda #0			; device 0 with an error starts with one too)
  3347  c7b1 9f00a017           -	sta FI_IOBUF,x
  3348  c7b5 ca                 	dex
  3349  c7b6 ca                 	dex
  3350  c7b7 10f8               	bpl -
  3351  c7b9 e220               	+A8
  3352  c7bb a902               	lda #2
  3353  c7bd 8d501c             	sta FI_PARM
  3354  c7c0 9c511c             	stz FI_PARM+1
  3355  c7c3 c220               	+A16
  3356  c7c5 a900a0             	lda #FI_IOBUF & $ffff
  3357  c7c8 8d521c             	sta FI_PARM+2
  3358  c7cb a91700             	lda #FI_IOBUF >> 16
  3359  c7ce 8d541c             	sta FI_PARM+4
  3360  c7d1 2200b01dc5501c00   	+MLI $c5
  3361  c7d9 9003               	bcc +
  3362  c7db 4cdac8             	jmp fierror
  3363  c7de a20000             +	ldx #0
  3364  c7e1 a91000             	lda #16
  3365  c7e4 852a               	sta fit1
  3366  c7e6 bf00a017           .rec	lda FI_IOBUF,x
  3367  c7ea 29ff00             	and #$00ff
  3368  c7ed d00a               	bne +
  3369  c7ef bf01a017           	lda FI_IOBUF+1,x
  3370  c7f3 29ff00             	and #$00ff
  3371  c7f6 d001               	bne +
  3372  c7f8 60                 	rts
  3373  c7f9 8628               +	stx fit0
  3374  c7fb bf00a017           	lda FI_IOBUF,x
  3375  c7ff 4a                 	lsr
  3376  c800 4a                 	lsr
  3377  c801 4a                 	lsr
  3378  c802 4a                 	lsr
  3379  c803 2024d6             	jsr fihexdig
  3380  c806 a92000             	lda #' '
  3381  c809 20e0d5             	jsr fiputc
  3382  c80c 20e0d5             	jsr fiputc
  3383  c80f a628               	ldx fit0
  3384  c811 bf00a017           	lda FI_IOBUF,x
  3385  c815 290f00             	and #$000f
  3386  c818 f016               	beq .err
  3387  c81a 852c               	sta fit2
  3388  c81c a92f00             	lda #'/'
  3389  c81f 20e0d5             	jsr fiputc
  3390  c822 e8                 -	inx
  3391  c823 bf00a017           	lda FI_IOBUF,x
  3392  c827 20e0d5             	jsr fiputc
  3393  c82a c62c               	dec fit2
  3394  c82c d0f4               	bne -
  3395  c82e 8015               	bra .nl
  3396  c830 a922da2003d6       .err	+PUTS fierrpar
  3397  c836 a628               	ldx fit0
  3398  c838 bf01a017           	lda FI_IOBUF+1,x
  3399  c83c 201bd6             	jsr fihex8
  3400  c83f a92900             	lda #')'
  3401  c842 20e0d5             	jsr fiputc
  3402  c845 20edd5             .nl	jsr ficr
  3403  c848 a528               	lda fit0
  3404  c84a 18                 	clc
  3405  c84b 691000             	adc #16
  3406  c84e aa                 	tax
  3407  c84f c62a               	dec fit1
  3408  c851 d093               	bne .rec
  3409  c853 60                 	rts
  3410                          
  3411                          	!zone fiprefix
  3412                          fiprefix			; P [path]: set the prefix, or show it
  3413  c854 ad001d             	lda FI_ARG
  3414  c857 29ff00             	and #$00ff
  3415  c85a d028               	bne .set
  3416  c85c a9b41c             	lda #FI_FULL
  3417  c85f 2090c8             	jsr figetpfx
  3418  c862 adb41c             	lda FI_FULL
  3419  c865 29ff00             	and #$00ff
  3420  c868 d007               	bne +
  3421  c86a a917da2003d6       	+PUTS finopfx
  3422  c870 60                 	rts
  3423  c871 8528               +	sta fit0
  3424  c873 a20000             	ldx #0
  3425  c876 bdb51c             -	lda FI_FULL+1,x
  3426  c879 20e0d5             	jsr fiputc
  3427  c87c e8                 	inx
  3428  c87d e428               	cpx fit0
  3429  c87f d0f5               	bne -
  3430  c881 4cedd5             	jmp ficr
  3431  c884 a9001d             .set	lda #FI_ARG
  3432  c887 20a8c8             	jsr fisetpfx
  3433  c88a 9003               	bcc +
  3434  c88c 4cdac8             	jmp fierror
  3435  c88f 60                 +	rts
  3436                          
  3437                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
  3438  c890 8d511c             	sta FI_PARM+1
  3439  c893 9c531c             	stz FI_PARM+3
  3440  c896 e220               	+A8
  3441  c898 a901               	lda #1
  3442  c89a 8d501c             	sta FI_PARM
  3443  c89d c220               	+A16
  3444  c89f 2200b01dc7501c00   	+MLI $c7
  3445  c8a7 60                 	rts
  3446                          
  3447                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
  3448  c8a8 8d511c             	sta FI_PARM+1
  3449  c8ab 9c531c             	stz FI_PARM+3
  3450  c8ae e220               	+A8
  3451  c8b0 a901               	lda #1
  3452  c8b2 8d501c             	sta FI_PARM
  3453  c8b5 c220               	+A16
  3454  c8b7 2200b01dc6501c00   	+MLI $c6
  3455  c8bf 60                 	rts
  3456                          
  3457                          	!zone ficcmd
  3458                          ficcmd				; C [path]: catalog
  3459  c8c0 6416               	stz ficpath
  3460  c8c2 6418               	stz ficpath+2
  3461  c8c4 ad001d             	lda FI_ARG
  3462  c8c7 29ff00             	and #$00ff
  3463  c8ca f005               	beq +
  3464  c8cc a9001d             	lda #FI_ARG
  3465  c8cf 8516               	sta ficpath
  3466  c8d1 203dd2             +	jsr fidocat
  3467  c8d4 f003               	beq +
  3468  c8d6 4cdac8             	jmp fierror
  3469  c8d9 60                 +	rts
  3470                          
  3471                          	!zone fierror
  3472                          fierror				; "Error $xx: the message"
  3473  c8da 29ff00             	and #$00ff
  3474  c8dd 8528               	sta fit0
  3475  c8df a92bda2003d6       	+PUTS fierrtxt
  3476  c8e5 a528               	lda fit0
  3477  c8e7 201bd6             	jsr fihex8
  3478  c8ea a93a00             	lda #':'
  3479  c8ed 20e0d5             	jsr fiputc
  3480  c8f0 a92000             	lda #' '
  3481  c8f3 20e0d5             	jsr fiputc
  3482  c8f6 a20000             	ldx #0
  3483  c8f9 bf64db1d           .l	lda+3 CBL+fierrtab,x	; (code, message, 0) ..., 0
  3484  c8fd 29ff00             	and #$00ff
  3485  c900 f011               	beq .found			; (the end: "error")
  3486  c902 c528               	cmp fit0
  3487  c904 f00d               	beq .found
  3488  c906 e8                 -	inx
  3489  c907 bf64db1d           	lda+3 CBL+fierrtab,x
  3490  c90b 29ff00             	and #$00ff
  3491  c90e d0f6               	bne -
  3492  c910 e8                 	inx
  3493  c911 80e6               	bra .l
  3494  c913 8a                 .found	txa
  3495  c914 18                 	clc
  3496  c915 6965db             	adc #fierrtab+1
  3497  c918 2003d6             	jsr fiputs
  3498  c91b 4cedd5             	jmp ficr
  3499                          
  3500                          ; ---------------------------------------------------------------- D, R, CO, S, L, T
  3501                          
  3502                          fimkdir				; M path: make a directory
  3503  c91e ad001d             	lda FI_ARG
  3504  c921 29ff00             	and #$00ff
  3505  c924 f076               	beq fibad
  3506  c926 a90700             	lda #7				; CREATE
  3507  c929 8d501c             	sta FI_PARM
  3508  c92c a9001d             	lda #FI_ARG
  3509  c92f 8d511c             	sta FI_PARM+1
  3510  c932 9c531c             	stz FI_PARM+3			; (the path's bank: 0)
  3511  c935 a9c30f             	lda #$0fc3			; access $C3, file type $0F (DIR)
  3512  c938 8d541c             	sta FI_PARM+4
  3513  c93b 9c561c             	stz FI_PARM+6			; aux type
  3514  c93e a90d00             	lda #$000d			; storage type $0D, then the date and time: now
  3515  c941 8d581c             	sta FI_PARM+8
  3516  c944 9c5a1c             	stz FI_PARM+10
  3517  c947 9c5b1c             	stz FI_PARM+11
  3518  c94a 2200b01dc0501c00   	+MLI $c0
  3519  c952 8042               	bra fidone
  3520                          
  3521                          firename			; R old new: rename (in the same directory)
  3522  c954 2055ca             	jsr fisplit
  3523  c957 b043               	bcs fibad
  3524  c959 a90200             	lda #2
  3525  c95c 8d501c             	sta FI_PARM
  3526  c95f a9001d             	lda #FI_ARG
  3527  c962 8d511c             	sta FI_PARM+1
  3528  c965 9c531c             	stz FI_PARM+3
  3529  c968 a9601d             	lda #FI_ARG2
  3530  c96b 8d541c             	sta FI_PARM+4
  3531  c96e 9c561c             	stz FI_PARM+6
  3532  c971 2200b01dc2501c00   	+MLI $c2
  3533  c979 801b               	bra fidone
  3534                          
  3535                          ficopycmd			; CO from to: copy a file
  3536  c97b 2055ca             	jsr fisplit
  3537  c97e b01c               	bcs fibad
  3538  c980 20e8cd             	jsr ficopy
  3539  c983 8011               	bra fidone
  3540                          
  3541                          fisavecmd			; S path addr len [TYPE=xx]: save memory as a file (BIN)
  3542  c985 2029cb             	jsr fipathnums
  3543  c988 b012               	bcs fibad
  3544  c98a a536               	lda finct
  3545  c98c c90200             	cmp #2
  3546  c98f d00b               	bne fibad
  3547  c991 2093cc             	jsr fibsave
  3548  c994 8000               	bra fidone
  3549                          
  3550  c996 9003               fidone	bcc +			; carry set: print the error in A
  3551  c998 4cdac8             	jmp fierror
  3552  c99b 60                 +	rts
  3553                          
  3554  c99c a9aad92003d6       fibad	+PUTS fiq		; the wrong arguments
  3555  c9a2 60                 	rts
  3556                          
  3557                          fitypecmd			; T path type: set a file's type (type: xx or TYPE=xx)
  3558  c9a3 2029cb             	jsr fipathnums
  3559  c9a6 b0f4               	bcs fibad
  3560  c9a8 a542               	lda fihastype
  3561  c9aa f006               	beq +
  3562  c9ac a536               	lda finct		; TYPE=xx, and no number
  3563  c9ae d0ec               	bne fibad
  3564  c9b0 8014               	bra ++
  3565  c9b2 a536               +	lda finct		; one number, $00-$FF
  3566  c9b4 c90100             	cmp #1
  3567  c9b7 d0e3               	bne fibad
  3568  c9b9 a53a               	lda fiaddr+2
  3569  c9bb d0df               	bne fibad
  3570  c9bd a538               	lda fiaddr
  3571  c9bf c90001             	cmp #$0100
  3572  c9c2 b0d8               	bcs fibad
  3573  c9c4 8540               	sta fitype
  3574  c9c6 20cbce             ++	jsr fisettype
  3575  c9c9 80cb               	bra fidone
  3576                          
  3577                          filoadcmd			; L path addr: load a file into memory
  3578  c9cb 2029cb             	jsr fipathnums
  3579  c9ce b0cc               	bcs fibad
  3580  c9d0 a536               	lda finct
  3581  c9d2 c90100             	cmp #1
  3582  c9d5 d0c5               	bne fibad
  3583  c9d7 203acd             	jsr fibload
  3584  c9da b0ba               	bcs fidone
  3585  c9dc a9bed92003d6       	+PUTS filoaded		; "Loaded $LLLLLL bytes at $AAAAAA"
  3586  c9e2 a23c00             	ldx #filen
  3587  c9e5 2084cc             	jsr fihex24
  3588  c9e8 a9c7d92003d6       	+PUTS fibytesat
  3589  c9ee a23800             	ldx #fiaddr
  3590  c9f1 2084cc             	jsr fihex24
  3591  c9f4 4cedd5             	jmp ficr
  3592                          
  3593                          	!zone fidelete
  3594                          fidelete			; D path: delete a file or an empty directory, after asking
  3595  c9f7 ad001d             	lda FI_ARG
  3596  c9fa 29ff00             	and #$00ff
  3597  c9fd d003               	bne +
  3598  c9ff 4c9cc9             	jmp fibad
  3599  ca02 852c               +	sta fit2
  3600  ca04 a9add92003d6       	+PUTS fidelq
  3601  ca0a a20000             	ldx #0
  3602  ca0d bd011d             -	lda FI_ARG+1,x
  3603  ca10 20e0d5             	jsr fiputc
  3604  ca13 e8                 	inx
  3605  ca14 e42c               	cpx fit2
  3606  ca16 d0f5               	bne -
  3607  ca18 a9b5d92003d6       	+PUTS fiynq
  3608  ca1e 209ed6             	jsr figetline
  3609  ca21 a20000             	ldx #0
  3610  ca24 bd001c             -	lda FI_LINE,x
  3611  ca27 29ff00             	and #$00ff
  3612  ca2a c92000             	cmp #' '
  3613  ca2d d003               	bne +
  3614  ca2f e8                 	inx
  3615  ca30 80f2               	bra -
  3616  ca32 092000             +	ora #$20		; (Y and y, and nothing else, OR $20 to y)
  3617  ca35 c97900             	cmp #'y'
  3618  ca38 d01a               	bne +
  3619  ca3a a90100             	lda #1			; DESTROY
  3620  ca3d 8d501c             	sta FI_PARM
  3621  ca40 a9001d             	lda #FI_ARG
  3622  ca43 8d511c             	sta FI_PARM+1
  3623  ca46 9c531c             	stz FI_PARM+3
  3624  ca49 2200b01dc1501c00   	+MLI $c1
  3625  ca51 4c96c9             	jmp fidone
  3626  ca54 60                 +	rts
  3627                          
  3628                          	!zone fisplit
  3629                          fisplit				; split FI_ARG at its first space(s): FI_ARG = what's before,
  3630  ca55 ad001d             	lda FI_ARG		; FI_ARG2 = what's after. Carry set if there aren't two parts
  3631  ca58 29ff00             	and #$00ff
  3632  ca5b 8528               	sta fit0		; the length
  3633  ca5d a20000             	ldx #0
  3634  ca60 e428               .s	cpx fit0
  3635  ca62 b03c               	bcs .no			; no space: there's no second part
  3636  ca64 bd011d             	lda FI_ARG+1,x
  3637  ca67 29ff00             	and #$00ff
  3638  ca6a c92000             	cmp #' '
  3639  ca6d f003               	beq +
  3640  ca6f e8                 	inx
  3641  ca70 80ee               	bra .s
  3642  ca72 8a                 +	txa			; (the argument has no leading spaces: X isn't 0)
  3643  ca73 e220               	+A8
  3644  ca75 8d001d             	sta FI_ARG
  3645  ca78 c220               	+A16
  3646  ca7a e8                 -	inx			; (trailing spaces are gone: something follows)
  3647  ca7b bd011d             	lda FI_ARG+1,x
  3648  ca7e 29ff00             	and #$00ff
  3649  ca81 c92000             	cmp #' '
  3650  ca84 f0f4               	beq -
  3651  ca86 a00100             	ldy #1
  3652  ca89 e220               	+A8
  3653  ca8b bd011d             -	lda FI_ARG+1,x
  3654  ca8e 99601d             	sta FI_ARG2,y
  3655  ca91 c8                 	iny
  3656  ca92 e8                 	inx
  3657  ca93 e428               	cpx fit0
  3658  ca95 90f4               	bcc -
  3659  ca97 88                 	dey
  3660  ca98 98                 	tya
  3661  ca99 8d601d             	sta FI_ARG2
  3662  ca9c c220               	+A16
  3663  ca9e 18                 	clc
  3664  ca9f 60                 	rts
  3665  caa0 38                 .no	sec
  3666  caa1 60                 	rts
  3667                          
  3668                          	!zone finametype
  3669                          finametype			; a file type's name at FI_ARG+1,X: TXT, BIN, BAS, SYS ... (the
  3670  caa2 9b                 	txy			; catalog's names, any case), a whole word -> A = the type, X
  3671  caa3 98                 	tya			; past it, carry clear. Carry set (X kept) if it isn't one
  3672  caa4 18                 	clc
  3673  caa5 690300             	adc #3
  3674  caa8 c528               	cmp fit0
  3675  caaa f00d               	beq .w			; three characters left
  3676  caac b065               	bcs .no
  3677  caae b9041d             	lda FI_ARG+4,y		; a longer word?
  3678  cab1 29ff00             	and #$00ff
  3679  cab4 c92000             	cmp #' '
  3680  cab7 d05a               	bne .no
  3681  cab9 a20000             .w	ldx #0
  3682  cabc e03800             .e	cpx #fitypesend - fitypes
  3683  cabf f052               	beq .no
  3684  cac1 bf2ddb1d           	lda+3 CBL+fitypes+1,x
  3685  cac5 29ff00             	and #$00ff
  3686  cac8 8544               	sta fiv
  3687  caca b9011d             	lda FI_ARG+1,y
  3688  cacd 2018cb             	jsr .up
  3689  cad0 c544               	cmp fiv
  3690  cad2 d039               	bne .nx
  3691  cad4 bf2edb1d           	lda+3 CBL+fitypes+2,x
  3692  cad8 29ff00             	and #$00ff
  3693  cadb 8544               	sta fiv
  3694  cadd b9021d             	lda FI_ARG+2,y
  3695  cae0 2018cb             	jsr .up
  3696  cae3 c544               	cmp fiv
  3697  cae5 d026               	bne .nx
  3698  cae7 bf2fdb1d           	lda+3 CBL+fitypes+3,x
  3699  caeb 29ff00             	and #$00ff
  3700  caee 8544               	sta fiv
  3701  caf0 b9031d             	lda FI_ARG+3,y
  3702  caf3 2018cb             	jsr .up
  3703  caf6 c544               	cmp fiv
  3704  caf8 d013               	bne .nx
  3705  cafa 6444               	stz fiv			; found
  3706  cafc bf2cdb1d           	lda+3 CBL+fitypes,x
  3707  cb00 29ff00             	and #$00ff
  3708  cb03 48                 	pha
  3709  cb04 98                 	tya
  3710  cb05 18                 	clc
  3711  cb06 690300             	adc #3
  3712  cb09 aa                 	tax
  3713  cb0a 68                 	pla
  3714  cb0b 18                 	clc
  3715  cb0c 60                 	rts
  3716  cb0d e8                 .nx	inx
  3717  cb0e e8                 	inx
  3718  cb0f e8                 	inx
  3719  cb10 e8                 	inx
  3720  cb11 80a9               	bra .e
  3721  cb13 6444               .no	stz fiv
  3722  cb15 bb                 	tyx
  3723  cb16 38                 	sec
  3724  cb17 60                 	rts
  3725  cb18 29ff00             .up	and #$00ff		; A upper case
  3726  cb1b c96100             	cmp #'a'
  3727  cb1e 9008               	bcc +
  3728  cb20 c97b00             	cmp #'z'+1
  3729  cb23 b003               	bcs +
  3730  cb25 e91f00             	sbc #$1f		; (carry clear: - $20)
  3731  cb28 60                 +	rts
  3732                          
  3733                          	!zone fipathnums
  3734                          fipathnums			; FI_ARG as a path, then up to 2 hex numbers ($1234, 1234 or 1234h,
  3735  cb29 ad001d             	lda FI_ARG		; up to $FFFFFF) and a TYPE=xx (00-FF, the same forms), separated
  3736  cb2c 29ff00             	and #$00ff		; by spaces: the path -> FI_ARG2, the numbers -> fiaddr, filen,
  3737  cb2f 8528               	sta fit0		; finct = how many; the type -> fitype ($06 if none: fihastype
  3738  cb31 a90600             	lda #$06		; 0). Carry set if there's no path, a number isn't one, there
  3739  cb34 8540               	sta fitype		; are more than 2, or more than one TYPE=
  3740  cb36 6442               	stz fihastype
  3741  cb38 a20000             	ldx #0
  3742  cb3b e220               	+A8
  3743  cb3d e428               -	cpx fit0
  3744  cb3f b00d               	bcs +
  3745  cb41 bd011d             	lda FI_ARG+1,x
  3746  cb44 c920               	cmp #' '
  3747  cb46 f006               	beq +
  3748  cb48 9d611d             	sta FI_ARG2+1,x
  3749  cb4b e8                 	inx
  3750  cb4c 80ef               	bra -
  3751  cb4e 8a                 +	txa
  3752  cb4f 8d601d             	sta FI_ARG2
  3753  cb52 c220               	+A16
  3754  cb54 e00000             	cpx #0
  3755  cb57 d002               	bne +
  3756  cb59 38                 	sec			; no path
  3757  cb5a 60                 	rts
  3758  cb5b 6436               +	stz finct
  3759  cb5d 8002               	bra .n
  3760  cb5f 18                 .ok	clc
  3761  cb60 60                 	rts
  3762  cb61 e428               .n	cpx fit0		; spaces
  3763  cb63 b0fa               	bcs .ok
  3764  cb65 bd011d             	lda FI_ARG+1,x
  3765  cb68 29ff00             	and #$00ff
  3766  cb6b c92000             	cmp #' '
  3767  cb6e d003               	bne .h
  3768  cb70 e8                 	inx
  3769  cb71 80ee               	bra .n
  3770  cb73 20a2ca             .h	jsr finametype		; a type's name on its own: as TYPE=name
  3771  cb76 b010               	bcs .h2
  3772  cb78 a442               	ldy fihastype
  3773  cb7a f002               	beq +
  3774  cb7c 38                 	sec			; a second type
  3775  cb7d 60                 	rts
  3776  cb7e 8540               +	sta fitype
  3777  cb80 a90100             	lda #1
  3778  cb83 8542               	sta fihastype
  3779  cb85 82d9ff             	brl .n
  3780  cb88 642c               .h2	stz fit2		; fit2: 0 a number, 1 the type
  3781  cb8a 6444               	stz fiv
  3782  cb8c 6446               	stz fiv+2
  3783  cb8e 642a               	stz fit1		; its digits
  3784  cb90 8a                 	txa			; TYPE= (any case)?
  3785  cb91 18                 	clc
  3786  cb92 690500             	adc #5
  3787  cb95 c528               	cmp fit0
  3788  cb97 f002               	beq +
  3789  cb99 b048               	bcs .num
  3790  cb9b 862a               +	stx fit1		; (where the token starts)
  3791  cb9d a9d3d9             	lda #fitypeeq
  3792  cba0 8500               	sta fisp
  3793  cba2 a91d00             	lda #CBL >> 16
  3794  cba5 8502               	sta fisp+2
  3795  cba7 a00000             	ldy #0
  3796  cbaa bd011d             -	lda FI_ARG+1,x
  3797  cbad 29df00             	and #$00df
  3798  cbb0 8544               	sta fiv
  3799  cbb2 b700               	lda [fisp],y
  3800  cbb4 29df00             	and #$00df
  3801  cbb7 c544               	cmp fiv
  3802  cbb9 d022               	bne .notype
  3803  cbbb e8                 	inx
  3804  cbbc c8                 	iny
  3805  cbbd c00500             	cpy #5
  3806  cbc0 d0e8               	bne -
  3807  cbc2 6444               	stz fiv
  3808  cbc4 642a               	stz fit1
  3809  cbc6 a542               	lda fihastype
  3810  cbc8 d058               	bne .no			; a second TYPE=
  3811  cbca e62c               	inc fit2
  3812  cbcc 20a2ca             	jsr finametype		; TYPE=name
  3813  cbcf b019               	bcs .dol
  3814  cbd1 8540               	sta fitype
  3815  cbd3 a90100             	lda #1
  3816  cbd6 8542               	sta fihastype
  3817  cbd8 642c               	stz fit2
  3818  cbda 8284ff             	brl .n
  3819  cbdd 6444               .notype	stz fiv			; (a number: back to the token's start)
  3820  cbdf a62a               	ldx fit1
  3821  cbe1 642a               	stz fit1
  3822  cbe3 a536               .num	lda finct
  3823  cbe5 c90200             	cmp #2
  3824  cbe8 f038               	beq .no			; a third number
  3825  cbea bd011d             .dol	lda FI_ARG+1,x
  3826  cbed 29ff00             	and #$00ff
  3827  cbf0 c92400             	cmp #'$'
  3828  cbf3 d001               	bne .d
  3829  cbf5 e8                 	inx
  3830  cbf6 e428               .d	cpx fit0
  3831  cbf8 b05c               	bcs .de
  3832  cbfa bd011d             	lda FI_ARG+1,x
  3833  cbfd 29ff00             	and #$00ff
  3834  cc00 c92000             	cmp #' '
  3835  cc03 f051               	beq .de
  3836  cc05 c96100             	cmp #'a'
  3837  cc08 9003               	bcc +
  3838  cc0a e92000             	sbc #$20
  3839  cc0d c94800             +	cmp #'H'		; a final h
  3840  cc10 d012               	bne .dg
  3841  cc12 e8                 	inx
  3842  cc13 e428               	cpx fit0
  3843  cc15 b03f               	bcs .de
  3844  cc17 bd011d             	lda FI_ARG+1,x
  3845  cc1a 29ff00             	and #$00ff
  3846  cc1d c92000             	cmp #' '
  3847  cc20 f034               	beq .de
  3848  cc22 38                 .no	sec
  3849  cc23 60                 	rts
  3850  cc24 38                 .dg	sec
  3851  cc25 e93000             	sbc #'0'
  3852  cc28 90f8               	bcc .no
  3853  cc2a c90a00             	cmp #10
  3854  cc2d 900d               	bcc .dv
  3855  cc2f e90700             	sbc #'A'-'0'-10
  3856  cc32 c90a00             	cmp #10
  3857  cc35 90eb               	bcc .no
  3858  cc37 c91000             	cmp #16
  3859  cc3a b0e6               	bcs .no
  3860  cc3c a00400             .dv	ldy #4
  3861  cc3f 0644               -	asl fiv
  3862  cc41 2646               	rol fiv+2
  3863  cc43 88                 	dey
  3864  cc44 d0f9               	bne -
  3865  cc46 0544               	ora fiv
  3866  cc48 8544               	sta fiv
  3867  cc4a a546               	lda fiv+2
  3868  cc4c c90001             	cmp #$0100
  3869  cc4f b0d1               	bcs .no			; past $FFFFFF
  3870  cc51 e62a               	inc fit1
  3871  cc53 e8                 	inx
  3872  cc54 80a0               	bra .d
  3873  cc56 a52a               .de	lda fit1
  3874  cc58 f0c8               	beq .no			; no digits
  3875  cc5a a52c               	lda fit2
  3876  cc5c f012               	beq .nm
  3877  cc5e a546               	lda fiv+2		; the type: $00-$FF
  3878  cc60 d0c0               	bne .no
  3879  cc62 a544               	lda fiv
  3880  cc64 c90001             	cmp #$0100
  3881  cc67 b0b9               	bcs .no
  3882  cc69 8540               	sta fitype
  3883  cc6b e642               	inc fihastype
  3884  cc6d 4c61cb             	jmp .n
  3885  cc70 a536               .nm	lda finct
  3886  cc72 0a                 	asl
  3887  cc73 0a                 	asl
  3888  cc74 a8                 	tay
  3889  cc75 a544               	lda fiv
  3890  cc77 993812             	sta+2 FIDP+fiaddr,y
  3891  cc7a a546               	lda fiv+2
  3892  cc7c 993a12             	sta+2 FIDP+fiaddr+2,y
  3893  cc7f e636               	inc finct
  3894  cc81 4c61cb             	jmp .n
  3895                          
  3896                          fihex24				; the 24 bit number at the direct page address X, in hex
  3897  cc84 b502               	lda 2,x
  3898  cc86 201bd6             	jsr fihex8
  3899  cc89 b501               	lda 1,x
  3900  cc8b 201bd6             	jsr fihex8
  3901  cc8e b500               	lda 0,x
  3902  cc90 4c1bd6             	jmp fihex8
  3903                          
  3904                          	!zone fibsave
  3905                          fibsave				; S: save filen bytes at fiaddr as the file FI_ARG2, of type
  3906  cc93 6448               	stz fikref1		; fitype (aux type: the address' low 16 bits). A file of that
  3907  cc95 644a               	stz fikref2		; name and type is replaced; a directory or another type: $4A.
  3908  cc97 209ecf             	jsr fiendchk		; Past $200000: $56
  3909  cc9a a95600             	lda #$56
  3910  cc9d 9001               	bcc +
  3911  cc9f 60                 	rts
  3912  cca0 a2601d             +	ldx #FI_ARG2		; is it there?
  3913  cca3 2035cf             	jsr figetinfo
  3914  cca6 9006               	bcc .there
  3915  cca8 c94600             	cmp #$46
  3916  ccab f023               	beq .make
  3917  ccad 60                 	rts
  3918  ccae adb81d             .there	lda FI_INFO+8
  3919  ccb1 29ff00             	and #$00ff
  3920  ccb4 c90d00             	cmp #$0d
  3921  ccb7 b00a               	bcs .e4a		; a directory or a volume
  3922  ccb9 adb51d             	lda FI_INFO+5
  3923  ccbc 29ff00             	and #$00ff
  3924  ccbf c540               	cmp fitype
  3925  ccc1 f005               	beq +
  3926  ccc3 a94a00             .e4a	lda #$4a
  3927  ccc6 38                 	sec
  3928  ccc7 60                 	rts
  3929  ccc8 a2601d             +	ldx #FI_ARG2		; DESTROY the old one
  3930  cccb 2026cf             	jsr fidestroy
  3931  ccce b05c               	bcs .x
  3932  ccd0 a90700             .make	lda #7			; CREATE it: aux type = the address, dated now
  3933  ccd3 a2601d             	ldx #FI_ARG2
  3934  ccd6 201ccf             	jsr fiparm
  3935  ccd9 a540               	lda fitype
  3936  ccdb eb                 	xba
  3937  ccdc 09c300             	ora #$00c3
  3938  ccdf 8d541c             	sta FI_PARM+4
  3939  cce2 a538               	lda fiaddr
  3940  cce4 8d561c             	sta FI_PARM+6
  3941  cce7 a90100             	lda #$0001
  3942  ccea 8d581c             	sta FI_PARM+8
  3943  cced 9c591c             	stz FI_PARM+9
  3944  ccf0 9c5b1c             	stz FI_PARM+11
  3945  ccf3 2200b01dc0501c00   	+MLI $c0
  3946  ccfb b02f               	bcs .x
  3947  ccfd a2601d             	ldx #FI_ARG2
  3948  cd00 a900a0             	lda #FI_IOBUF & $ffff
  3949  cd03 204acf             	jsr fiopen
  3950  cd06 b025               	bcs fiundo
  3951  cd08 854a               	sta fikref2
  3952  cd0a 20b6cf             	jsr fistart		; WRITE it, 32K at a time
  3953  cd0d a554               -	lda firest
  3954  cd0f 0556               	ora firest+2
  3955  cd11 f014               	beq +
  3956  cd13 a64a               	ldx fikref2
  3957  cd15 20c7cf             	jsr fipiece
  3958  cd18 2200b01dcb501c00   	+MLI $cb
  3959  cd20 b00b               	bcs fiundo
  3960  cd22 20eccf             	jsr fiadvance
  3961  cd25 80e6               	bra -
  3962  cd27 206ccf             +	jsr ficlose
  3963  cd2a b001               	bcs fiundo
  3964  cd2c 60                 .x	rts
  3965                          
  3966                          fiundo				; (S, CO) close what's open and delete the file FI_ARG2
  3967  cd2d 48                 	pha			; with carry set and A = the error (in A)
  3968  cd2e 206ccf             	jsr ficlose
  3969  cd31 a2601d             	ldx #FI_ARG2
  3970  cd34 2026cf             	jsr fidestroy
  3971  cd37 68                 	pla
  3972  cd38 38                 	sec
  3973  cd39 60                 	rts
  3974                          
  3975                          	!zone fibload
  3976                          fibload				; L: load the file FI_ARG2 at fiaddr (all of it): filen = its
  3977  cd3a 6448               	stz fikref1		; length. Past $200000, or (some of it) into the MLI's and
  3978  cd3c 644a               	stz fikref2		; the filer's memory ($1000-$1FFF) or the I/O buffer: $56
  3979  cd3e a2601d             	ldx #FI_ARG2
  3980  cd41 2035cf             	jsr figetinfo
  3981  cd44 9001               	bcc +
  3982  cd46 60                 	rts
  3983  cd47 adb81d             +	lda FI_INFO+8
  3984  cd4a 29ff00             	and #$00ff
  3985  cd4d c90d00             	cmp #$0d
  3986  cd50 9004               	bcc +
  3987  cd52 a94b00             	lda #$4b		; a directory or a volume
  3988  cd55 60                 	rts
  3989  cd56 a2601d             +	ldx #FI_ARG2
  3990  cd59 a900a0             	lda #FI_IOBUF & $ffff
  3991  cd5c 204acf             	jsr fiopen
  3992  cd5f 9001               	bcc +
  3993  cd61 60                 	rts
  3994  cd62 8548               +	sta fikref1
  3995  cd64 a90200             	lda #2			; GET_EOF -> filen
  3996  cd67 8d501c             	sta FI_PARM
  3997  cd6a a548               	lda fikref1
  3998  cd6c 8d511c             	sta FI_PARM+1
  3999  cd6f 2200b01dd1501c00   	+MLI $d1
  4000  cd77 b064               	bcs .c
  4001  cd79 ad521c             	lda FI_PARM+2
  4002  cd7c 853c               	sta filen
  4003  cd7e ad541c             	lda FI_PARM+4
  4004  cd81 29ff00             	and #$00ff
  4005  cd84 853e               	sta filen+2
  4006  cd86 209ecf             	jsr fiendchk		; where it goes: in memory,
  4007  cd89 a95600             	lda #$56
  4008  cd8c b04f               	bcs .c
  4009  cd8e a53c               	lda filen
  4010  cd90 053e               	ora filen+2
  4011  cd92 f029               	beq .rd
  4012  cd94 a54c               	lda fitop		; and clear of what's in use: fitop = the last byte. As
  4013  cd96 d002               	bne +			; all the limits are on $100 boundaries, the page numbers
  4014  cd98 c64e               	dec fitop+2		; (fiaddr+1, fitop+1) are compared
  4015  cd9a c64c               +	dec fitop
  4016  cd9c a539               	lda fiaddr+1		; [$1000, $2000)
  4017  cd9e c92000             	cmp #$0020
  4018  cda1 b007               	bcs +
  4019  cda3 a54d               	lda fitop+1
  4020  cda5 c91000             	cmp #$0010
  4021  cda8 b00e               	bcs .bad
  4022  cdaa a539               +	lda fiaddr+1		; [$17A000, $17A400)
  4023  cdac c9a417             	cmp #(FI_IOBUF + 1024) >> 8
  4024  cdaf b00c               	bcs .rd
  4025  cdb1 a54d               	lda fitop+1
  4026  cdb3 c9a017             	cmp #FI_IOBUF >> 8
  4027  cdb6 9005               	bcc .rd
  4028  cdb8 a95600             .bad	lda #$56
  4029  cdbb 8020               	bra .c
  4030  cdbd 20b6cf             .rd	jsr fistart		; READ it, 32K at a time
  4031  cdc0 a554               -	lda firest
  4032  cdc2 0556               	ora firest+2
  4033  cdc4 f01e               	beq .done
  4034  cdc6 a648               	ldx fikref1
  4035  cdc8 20c7cf             	jsr fipiece
  4036  cdcb 2200b01dca501c00   	+MLI $ca
  4037  cdd3 b008               	bcs .c
  4038  cdd5 20eccf             	jsr fiadvance
  4039  cdd8 d0e6               	bne -
  4040  cdda a94c00             	lda #$4c		; (nothing came: it's shorter than it was)
  4041  cddd 48                 .c	pha			; close it, keep the error
  4042  cdde 206ccf             	jsr ficlose
  4043  cde1 68                 	pla
  4044  cde2 38                 	sec
  4045  cde3 60                 .x	rts
  4046  cde4 206ccf             .done	jsr ficlose
  4047  cde7 60                 	rts
  4048                          
  4049                          	!zone ficopy
  4050                          ficopy				; CO: copy the file FI_ARG to FI_ARG2 (which mustn't be there:
  4051  cde8 6448               	stz fikref1		; $47) with the same contents, types, access and dates. A
  4052  cdea 644a               	stz fikref2		; directory can't be copied ($4B). If anything goes wrong once
  4053  cdec a2001d             	ldx #FI_ARG		; the copy exists, it's closed and deleted again
  4054  cdef 2035cf             	jsr figetinfo
  4055  cdf2 9001               	bcc +
  4056  cdf4 60                 	rts
  4057  cdf5 adb81d             +	lda FI_INFO+8
  4058  cdf8 29ff00             	and #$00ff
  4059  cdfb c90d00             	cmp #$0d
  4060  cdfe 9004               	bcc +
  4061  ce00 a94b00             	lda #$4b		; a directory or a volume
  4062  ce03 60                 	rts
  4063  ce04 a90700             +	lda #7			; CREATE the copy: unlocked, the source's types and
  4064  ce07 a2601d             	ldx #FI_ARG2		; creation date
  4065  ce0a 201ccf             	jsr fiparm
  4066  ce0d adb41d             	lda FI_INFO+4
  4067  ce10 2900ff             	and #$ff00
  4068  ce13 09c300             	ora #$00c3
  4069  ce16 8d541c             	sta FI_PARM+4
  4070  ce19 adb61d             	lda FI_INFO+6
  4071  ce1c 8d561c             	sta FI_PARM+6
  4072  ce1f a90100             	lda #$0001
  4073  ce22 8d581c             	sta FI_PARM+8
  4074  ce25 adbf1d             	lda FI_INFO+15
  4075  ce28 8d591c             	sta FI_PARM+9
  4076  ce2b adc11d             	lda FI_INFO+17
  4077  ce2e 8d5b1c             	sta FI_PARM+11
  4078  ce31 2200b01dc0501c00   	+MLI $c0
  4079  ce39 9001               	bcc +			; (nothing made yet: there's nothing to undo)
  4080  ce3b 60                 	rts
  4081  ce3c a2001d             +	ldx #FI_ARG		; OPEN both
  4082  ce3f a900a0             	lda #FI_IOBUF & $ffff
  4083  ce42 204acf             	jsr fiopen
  4084  ce45 b04a               	bcs .undo
  4085  ce47 8548               	sta fikref1
  4086  ce49 a2601d             	ldx #FI_ARG2
  4087  ce4c a900a4             	lda #FI_IOBUF2 & $ffff
  4088  ce4f 204acf             	jsr fiopen
  4089  ce52 b03d               	bcs .undo
  4090  ce54 854a               	sta fikref2
  4091  ce56 a900a8             	lda #FI_KBUF & $ffff
  4092  ce59 8550               	sta fiptr
  4093  ce5b a91700             	lda #FI_KBUF >> 16
  4094  ce5e 8552               	sta fiptr+2
  4095  ce60 6456               	stz firest+2
  4096  ce62 a90010             .rd	lda #FIBUFSZ		; READ a piece of the source,
  4097  ce65 8554               	sta firest
  4098  ce67 a648               	ldx fikref1
  4099  ce69 20c7cf             	jsr fipiece
  4100  ce6c 2200b01dca501c00   	+MLI $ca
  4101  ce74 9007               	bcc +
  4102  ce76 c94c00             	cmp #$4c
  4103  ce79 f019               	beq .done
  4104  ce7b 8014               	bra .undo
  4105  ce7d ad571c             +	lda FI_PARM+7		; and WRITE what came
  4106  ce80 8554               	sta firest
  4107  ce82 a64a               	ldx fikref2
  4108  ce84 20c7cf             	jsr fipiece
  4109  ce87 2200b01dcb501c00   	+MLI $cb
  4110  ce8f 90d1               	bcc .rd
  4111  ce91 4c2dcd             .undo	jmp fiundo
  4112  ce94 206ccf             .done	jsr ficlose
  4113  ce97 b0f8               	bcs .undo
  4114  ce99 a90700             	lda #7			; the source's access, types and modification date
  4115  ce9c a2601d             	ldx #FI_ARG2
  4116  ce9f 201ccf             	jsr fiparm
  4117  cea2 adb41d             	lda FI_INFO+4
  4118  cea5 8d541c             	sta FI_PARM+4
  4119  cea8 adb61d             	lda FI_INFO+6
  4120  ceab 8d561c             	sta FI_PARM+6
  4121  ceae 9c581c             	stz FI_PARM+8
  4122  ceb1 9c591c             	stz FI_PARM+9
  4123  ceb4 adbb1d             	lda FI_INFO+11
  4124  ceb7 8d5b1c             	sta FI_PARM+11
  4125  ceba adbd1d             	lda FI_INFO+13
  4126  cebd 8d5d1c             	sta FI_PARM+13
  4127  cec0 2200b01dc3501c00   	+MLI $c3
  4128  cec8 b0c7               	bcs .undo
  4129  ceca 60                 .x	rts
  4130                          
  4131                          	!zone fisettype
  4132                          fisettype			; T: the file FI_ARG2's type becomes fitype (its access, aux
  4133  cecb a2601d             	ldx #FI_ARG2		; type and modification date kept). A directory or a volume:
  4134  cece 2035cf             	jsr figetinfo		; $4B
  4135  ced1 b048               	bcs .x
  4136  ced3 adb81d             	lda FI_INFO+8
  4137  ced6 29ff00             	and #$00ff
  4138  ced9 c90d00             	cmp #$0d
  4139  cedc 9004               	bcc +
  4140  cede a94b00             	lda #$4b
  4141  cee1 60                 	rts
  4142  cee2 a90700             +	lda #7
  4143  cee5 a2601d             	ldx #FI_ARG2
  4144  cee8 201ccf             	jsr fiparm
  4145  ceeb adb41d             	lda FI_INFO+4		; the access, the new type
  4146  ceee 29ff00             	and #$00ff
  4147  cef1 8528               	sta fit0
  4148  cef3 a540               	lda fitype
  4149  cef5 eb                 	xba
  4150  cef6 0528               	ora fit0
  4151  cef8 8d541c             	sta FI_PARM+4
  4152  cefb adb61d             	lda FI_INFO+6
  4153  cefe 8d561c             	sta FI_PARM+6
  4154  cf01 9c581c             	stz FI_PARM+8
  4155  cf04 9c591c             	stz FI_PARM+9
  4156  cf07 adbb1d             	lda FI_INFO+11
  4157  cf0a 8d5b1c             	sta FI_PARM+11
  4158  cf0d adbd1d             	lda FI_INFO+13
  4159  cf10 8d5d1c             	sta FI_PARM+13
  4160  cf13 2200b01dc3501c00   	+MLI $c3
  4161  cf1b 60                 .x	rts
  4162                          
  4163                          	!zone fihelpers
  4164                          fiparm				; FI_PARM: the parameter count A, the pathname X (bank 0)
  4165  cf1c 8d501c             	sta FI_PARM		; (+4 is cleared)
  4166  cf1f 8e511c             	stx FI_PARM+1
  4167  cf22 9c531c             	stz FI_PARM+3
  4168  cf25 60                 	rts
  4169                          
  4170                          fidestroy			; DESTROY the path X (bank 0): carry set, A = the error
  4171  cf26 a90100             	lda #1
  4172  cf29 201ccf             	jsr fiparm
  4173  cf2c 2200b01dc1501c00   	+MLI $c1
  4174  cf34 60                 	rts
  4175                          
  4176                          figetinfo			; GET_FILE_INFO of the path X (bank 0) into FI_INFO: carry set,
  4177  cf35 a90a00             	lda #$0a		; A = the error
  4178  cf38 8db01d             	sta FI_INFO
  4179  cf3b 8eb11d             	stx FI_INFO+1
  4180  cf3e 9cb31d             	stz FI_INFO+3
  4181  cf41 2200b01d           	jsl CBL+core_mli
  4182  cf45 c4                 	!byte $c4
  4183  cf46 b01d00             	!24 FI_INFO
  4184  cf49 60                 	rts
  4185                          
  4186                          fiopen				; OPEN the path X (bank 0) with the I/O buffer $17:A -> A = the
  4187  cf4a 48                 	pha			; ref_num, or carry set and A = the error
  4188  cf4b a90300             	lda #3
  4189  cf4e 201ccf             	jsr fiparm
  4190  cf51 68                 	pla
  4191  cf52 8d541c             	sta FI_PARM+4
  4192  cf55 a91700             	lda #FI_IOBUF >> 16
  4193  cf58 8d561c             	sta FI_PARM+6
  4194  cf5b 2200b01dc8501c00   	+MLI $c8
  4195  cf63 b006               	bcs +
  4196  cf65 ad571c             	lda FI_PARM+7
  4197  cf68 29ff00             	and #$00ff
  4198  cf6b 60                 +	rts
  4199                          
  4200                          ficlose				; CLOSE the files fikref2 and fikref1 (those open): carry set and
  4201  cf6c 6458               	stz fikerr		; A = the first error
  4202  cf6e a64a               	ldx fikref2
  4203  cf70 644a               	stz fikref2
  4204  cf72 2082cf             	jsr .one
  4205  cf75 a648               	ldx fikref1
  4206  cf77 6448               	stz fikref1
  4207  cf79 2082cf             	jsr .one
  4208  cf7c a558               	lda fikerr
  4209  cf7e c90100             	cmp #1
  4210  cf81 60                 	rts
  4211  cf82 f019               .one	beq +			; (Z: X is 0)
  4212  cf84 a90100             	lda #1
  4213  cf87 8d501c             	sta FI_PARM
  4214  cf8a 8e511c             	stx FI_PARM+1
  4215  cf8d 2200b01dcc501c00   	+MLI $cc
  4216  cf95 9006               	bcc +
  4217  cf97 a658               	ldx fikerr
  4218  cf99 d002               	bne +
  4219  cf9b 8558               	sta fikerr
  4220  cf9d 60                 +	rts
  4221                          
  4222                          fiendchk			; fitop = fiaddr + filen: carry set if it's past $200000
  4223  cf9e a538               	lda fiaddr
  4224  cfa0 18                 	clc
  4225  cfa1 653c               	adc filen
  4226  cfa3 854c               	sta fitop
  4227  cfa5 a53a               	lda fiaddr+2
  4228  cfa7 653e               	adc filen+2
  4229  cfa9 854e               	sta fitop+2
  4230  cfab c92000             	cmp #$0020
  4231  cfae d005               	bne +
  4232  cfb0 a54c               	lda fitop
  4233  cfb2 c90100             	cmp #1
  4234  cfb5 60                 +	rts
  4235                          
  4236                          fistart				; fiptr = fiaddr, firest = filen
  4237  cfb6 a538               	lda fiaddr
  4238  cfb8 8550               	sta fiptr
  4239  cfba a53a               	lda fiaddr+2
  4240  cfbc 8552               	sta fiptr+2
  4241  cfbe a53c               	lda filen
  4242  cfc0 8554               	sta firest
  4243  cfc2 a53e               	lda filen+2
  4244  cfc4 8556               	sta firest+2
  4245  cfc6 60                 	rts
  4246                          
  4247                          fipiece				; FI_PARM for a READ or WRITE of the ref_num X: the next piece
  4248  cfc7 a90400             	lda #4			; (firest, up to 32K) at fiptr
  4249  cfca 8d501c             	sta FI_PARM
  4250  cfcd 8e511c             	stx FI_PARM+1
  4251  cfd0 a550               	lda fiptr
  4252  cfd2 8d521c             	sta FI_PARM+2
  4253  cfd5 a552               	lda fiptr+2
  4254  cfd7 8d541c             	sta FI_PARM+4
  4255  cfda a556               	lda firest+2
  4256  cfdc d007               	bne +
  4257  cfde a554               	lda firest
  4258  cfe0 c90180             	cmp #$8001
  4259  cfe3 9003               	bcc ++
  4260  cfe5 a90080             +	lda #$8000
  4261  cfe8 8d551c             ++	sta FI_PARM+5
  4262  cfeb 60                 	rts
  4263                          
  4264                          fiadvance			; past the piece moved: fiptr += the trans_count, firest -= it;
  4265  cfec a550               	lda fiptr		; A = the trans_count (Z if it's 0)
  4266  cfee 18                 	clc
  4267  cfef 6d571c             	adc FI_PARM+7
  4268  cff2 8550               	sta fiptr
  4269  cff4 a552               	lda fiptr+2
  4270  cff6 690000             	adc #0
  4271  cff9 8552               	sta fiptr+2
  4272  cffb a554               	lda firest
  4273  cffd 38                 	sec
  4274  cffe ed571c             	sbc FI_PARM+7
  4275  d001 8554               	sta firest
  4276  d003 a556               	lda firest+2
  4277  d005 e90000             	sbc #0
  4278  d008 8556               	sta firest+2
  4279  d00a ad571c             	lda FI_PARM+7
  4280  d00d 60                 	rts
  4281                          
  4282                          ; ---------------------------------------------------------------- TYPE, HEXDUMP
  4283                          
  4284                          	!zone fishow
  4285                          fityshow			; TYPE path: show a file as text
  4286  d00e a90000             	lda #0
  4287  d011 8003               	bra +
  4288                          fihexcmd			; H path (HEXDUMP): show a file in hex
  4289  d013 a90100             	lda #1
  4290  d016 855a               +	sta fishex
  4291  d018 ad001d             	lda FI_ARG
  4292  d01b 29ff00             	and #$00ff
  4293  d01e d003               	bne +
  4294  d020 4c9cc9             	jmp fibad
  4295  d023 2029d0             +	jsr fishowfile
  4296  d026 4c96c9             	jmp fidone
  4297                          
  4298                          fishowfile			; TYPE (fishex 0) or HEXDUMP (fishex 1) the file FI_ARG, a screen
  4299  d029 6448               	stz fikref1		; at a time ("-- press space to continue --": any other key
  4300  d02b 644a               	stz fikref2		; stops). TYPE shows it as text (bit 7 ignored; a return or a
  4301  d02d 645c               	stz firow		; line feed starts a new line, a return then a line feed is
  4302  d02f 645e               	stz ficol		; one; other control characters are dots); HEXDUMP as an
  4303  d031 6464               	stz filastcr		; offset, 16 bytes in hex and as text (8, no text, in 40
  4304  d033 6466               	stz fihn		; columns). Carry set and A = the error
  4305  d035 6468               	stz fioff
  4306  d037 646a               	stz fioff+2
  4307  d039 a95000             	lda #80
  4308  d03c 8562               	sta fiscrw
  4309  d03e a92100             	lda #33
  4310  d041 8560               	sta firows
  4311  d043 af20fc1b           	lda FI_VIDMODE
  4312  d047 29ff00             	and #$00ff
  4313  d04a c90800             	cmp #8
  4314  d04d d00a               	bne +
  4315  d04f a92800             	lda #40
  4316  d052 8562               	sta fiscrw
  4317  d054 a91000             	lda #16
  4318  d057 8560               	sta firows
  4319  d059 a2001d             +	ldx #FI_ARG
  4320  d05c a900a0             	lda #FI_IOBUF & $ffff
  4321  d05f 204acf             	jsr fiopen
  4322  d062 9001               	bcc +
  4323  d064 60                 	rts
  4324  d065 8548               +	sta fikref1
  4325  d067 a900a8             .rd	lda #FI_KBUF & $ffff	; READ 512 bytes
  4326  d06a 8550               	sta fiptr
  4327  d06c a91700             	lda #FI_KBUF >> 16
  4328  d06f 8552               	sta fiptr+2
  4329  d071 a90002             	lda #512
  4330  d074 8554               	sta firest
  4331  d076 6456               	stz firest+2
  4332  d078 a648               	ldx fikref1
  4333  d07a 20c7cf             	jsr fipiece
  4334  d07d 2200b01dca501c00   	+MLI $ca
  4335  d085 901b               	bcc .got
  4336  d087 c94c00             	cmp #$4c
  4337  d08a d05c               	bne .c
  4338  d08c a55a               	lda fishex		; the end: the last part line, or a new line
  4339  d08e f009               	beq +
  4340  d090 a566               	lda fihn
  4341  d092 f051               	beq .ok
  4342  d094 206cd1             	jsr fihexline
  4343  d097 804c               	bra .ok
  4344  d099 a55e               +	lda ficol
  4345  d09b f048               	beq .ok
  4346  d09d 2028d1             	jsr fipnl
  4347  d0a0 8043               	bra .ok
  4348  d0a2 ad571c             .got	lda FI_PARM+7
  4349  d0a5 857c               	sta ficnt
  4350  d0a7 647e               	stz fiidx
  4351  d0a9 a57e               .b	lda fiidx
  4352  d0ab c57c               	cmp ficnt
  4353  d0ad f0b8               	beq .rd
  4354  d0af aa                 	tax
  4355  d0b0 bf00a817           	lda+3 FI_KBUF,x
  4356  d0b4 29ff00             	and #$00ff
  4357  d0b7 e67e               	inc fiidx
  4358  d0b9 a65a               	ldx fishex
  4359  d0bb d007               	bne .hx
  4360  d0bd 20efd0             	jsr fitchar
  4361  d0c0 b023               	bcs .ok			; stopped
  4362  d0c2 80e5               	bra .b
  4363  d0c4 a666               .hx	ldx fihn
  4364  d0c6 e220               	+A8
  4365  d0c8 956c               	sta fihl,x
  4366  d0ca c220               	+A16
  4367  d0cc e8                 	inx
  4368  d0cd 8666               	stx fihn
  4369  d0cf a91000             	lda #16
  4370  d0d2 a662               	ldx fiscrw
  4371  d0d4 e02800             	cpx #40
  4372  d0d7 d003               	bne +
  4373  d0d9 a90800             	lda #8
  4374  d0dc c566               +	cmp fihn
  4375  d0de d0c9               	bne .b
  4376  d0e0 206cd1             	jsr fihexline
  4377  d0e3 90c4               	bcc .b
  4378  d0e5 4c6ccf             .ok	jmp ficlose		; (its error, if any)
  4379  d0e8 48                 .c	pha			; close it, keep the error
  4380  d0e9 206ccf             	jsr ficlose
  4381  d0ec 68                 	pla
  4382  d0ed 38                 	sec
  4383  d0ee 60                 	rts
  4384                          
  4385                          	!zone fitchar
  4386                          fitchar				; TYPE: show the byte A. Carry set if the reader stopped it
  4387  d0ef 297f00             	and #$007f
  4388  d0f2 c90d00             	cmp #$0d
  4389  d0f5 d004               	bne +
  4390  d0f7 8564               	sta filastcr
  4391  d0f9 802d               	bra fipnl
  4392  d0fb c90a00             +	cmp #$0a
  4393  d0fe d008               	bne .c
  4394  d100 a564               	lda filastcr
  4395  d102 f024               	beq fipnl
  4396  d104 6464               	stz filastcr		; (a return, then a line feed)
  4397  d106 18                 	clc
  4398  d107 60                 	rts
  4399  d108 6464               .c	stz filastcr
  4400  d10a c92000             	cmp #' '
  4401  d10d 9005               	bcc .dot
  4402  d10f c97f00             	cmp #$7f
  4403  d112 d003               	bne +
  4404  d114 a92e00             .dot	lda #'.'
  4405  d117 20e0d5             +	jsr fiputc
  4406  d11a e65e               	inc ficol
  4407  d11c a55e               	lda ficol
  4408  d11e c562               	cmp fiscrw
  4409  d120 9004               	bcc .ok
  4410  d122 645e               	stz ficol		; the screen wrapped the line
  4411  d124 8007               	bra fiprow
  4412  d126 18                 .ok	clc
  4413  d127 60                 	rts
  4414                          
  4415                          	!zone fipnl
  4416                          fipnl				; a new line, counted (and a pause when the screen is full).
  4417  d128 20edd5             	jsr ficr		; Carry set if the reader stops
  4418  d12b 645e               	stz ficol
  4419                          fiprow				; one more row on the screen: at a full screen, "-- press space
  4420  d12d e65c               	inc firow		; to continue --" and a key: space goes on (carry clear),
  4421  d12f a55c               	lda firow		; anything else stops (carry set)
  4422  d131 c560               	cmp firows
  4423  d133 9035               	bcc .ok
  4424  d135 645c               	stz firow
  4425  d137 a9d8d92003d6       	+PUTS fimore
  4426  d13d 20e6d1             	jsr figetkey
  4427  d140 48                 	pha
  4428  d141 a20000             	ldx #0			; rub the prompt out
  4429  d144 bfd8d91d           -	lda+3 CBL+fimore,x
  4430  d148 29ff00             	and #$00ff
  4431  d14b f015               	beq +
  4432  d14d a90800             	lda #$08
  4433  d150 20e0d5             	jsr fiputc
  4434  d153 a92000             	lda #' '
  4435  d156 20e0d5             	jsr fiputc
  4436  d159 a90800             	lda #$08
  4437  d15c 20e0d5             	jsr fiputc
  4438  d15f e8                 	inx
  4439  d160 80e2               	bra -
  4440  d162 68                 +	pla
  4441  d163 c92000             	cmp #' '
  4442  d166 f002               	beq .ok
  4443  d168 38                 	sec
  4444  d169 60                 	rts
  4445  d16a 18                 .ok	clc
  4446  d16b 60                 	rts
  4447                          
  4448                          	!zone fihexline
  4449                          fihexline			; HEXDUMP: the fihn bytes in fihl: "oooooo- hh hh ...  - text"
  4450  d16c a26800             	ldx #fioff		; and a counted new line; the offset moves on. Carry set if
  4451  d16f 2084cc             	jsr fihex24		; the reader stopped it
  4452  d172 a9f7d92003d6       	+PUTS fidash+1
  4453  d178 a91000             	lda #16			; the bytes on a line
  4454  d17b a662               	ldx fiscrw
  4455  d17d e02800             	cpx #40
  4456  d180 d003               	bne +
  4457  d182 a90800             	lda #8
  4458  d185 852a               +	sta fit1
  4459  d187 a20000             	ldx #0
  4460  d18a e466               .l	cpx fihn
  4461  d18c b007               	bcs .pad
  4462  d18e b56c               	lda fihl,x
  4463  d190 201bd6             	jsr fihex8
  4464  d193 8009               	bra .sp
  4465  d195 a92000             .pad	lda #' '		; (past the end of the file)
  4466  d198 20e0d5             	jsr fiputc
  4467  d19b 20e0d5             	jsr fiputc
  4468  d19e a92000             .sp	lda #' '
  4469  d1a1 20e0d5             	jsr fiputc
  4470  d1a4 e8                 	inx
  4471  d1a5 e42a               	cpx fit1
  4472  d1a7 d0e1               	bne .l
  4473  d1a9 e00800             	cpx #8			; 40 columns: no text
  4474  d1ac f025               	beq .e
  4475  d1ae a9f6d92003d6       	+PUTS fidash
  4476  d1b4 a20000             	ldx #0
  4477  d1b7 e466               .t	cpx fihn
  4478  d1b9 b018               	bcs .e
  4479  d1bb b56c               	lda fihl,x
  4480  d1bd 29ff00             	and #$00ff
  4481  d1c0 c92000             	cmp #' '
  4482  d1c3 9005               	bcc .dot
  4483  d1c5 c97f00             	cmp #$7f
  4484  d1c8 9003               	bcc +
  4485  d1ca a92e00             .dot	lda #'.'
  4486  d1cd 20e0d5             +	jsr fiputc
  4487  d1d0 e8                 	inx
  4488  d1d1 80e4               	bra .t
  4489  d1d3 a566               .e	lda fihn
  4490  d1d5 18                 	clc
  4491  d1d6 6568               	adc fioff
  4492  d1d8 8568               	sta fioff
  4493  d1da a56a               	lda fioff+2
  4494  d1dc 690000             	adc #0
  4495  d1df 856a               	sta fioff+2
  4496  d1e1 6466               	stz fihn
  4497  d1e3 4c28d1             	jmp fipnl
  4498                          
  4499                          figetkey			; wait for a key -> A
  4500  d1e6 e220               	+A8
  4501  d1e8 af00fc1b           -	lda FI_KEYQ_SIZE
  4502  d1ec f0fa               	beq -
  4503  d1ee af01fc1b           	lda FI_KEYQ_WAITING
  4504  d1f2 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  4505  d1f6 c220               	+A16
  4506  d1f8 29ff00             	and #$00ff
  4507  d1fb 60                 	rts
  4508                          
  4509                          ; ---------------------------------------------------------------- CATALOG
  4510                          
  4511                          	!zone ficatalog
  4512                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
  4513  d1fc 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
  4514  d1fd 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
  4515  d1fe c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  4516  d200 da                 	phx
  4517  d201 5a                 	phy
  4518  d202 0b                 	phd
  4519  d203 8b                 	phb
  4520  d204 a8                 	tay
  4521  d205 a90012             	lda #FIDP
  4522  d208 5b                 	tcd
  4523  d209 f40000             	pea $0000
  4524  d20c ab                 	plb
  4525  d20d ab                 	plb
  4526  d20e 8416               	sty ficpath
  4527  d210 8a                 	txa
  4528  d211 29ff00             	and #$00ff
  4529  d214 8518               	sta ficpath+2
  4530  d216 203dd2             	jsr fidocat
  4531  d219 29ff00             	and #$00ff
  4532  d21c 851a               	sta fierr
  4533  d21e e220               	+A8			; 1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
  4534  d220 a309               	lda 9,s
  4535  d222 297c               	and #$7c
  4536  d224 a61a               	ldx fierr
  4537  d226 d004               	bne +
  4538  d228 0902               	ora #$02
  4539  d22a 8002               	bra ++
  4540  d22c 0901               +	ora #$01
  4541  d22e 8309               ++	sta 9,s
  4542  d230 c220               	+A16
  4543  d232 ab                 	plb
  4544  d233 2b                 	pld
  4545  d234 7a                 	ply
  4546  d235 fa                 	plx
  4547  d236 28                 	plp
  4548  d237 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
  4549  d23b 28                 	plp
  4550  d23c 6b                 	rtl
  4551                          
  4552                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
  4553                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
  4554                          	!zone fidocat
  4555                          fidocat
  4556  d23d 6424               	stz fishort
  4557  d23f af20fc1b           	lda FI_VIDMODE
  4558  d243 29ff00             	and #$00ff
  4559  d246 c90800             	cmp #$0008
  4560  d249 d002               	bne +
  4561  d24b e624               	inc fishort
  4562  d24d a9701c             +	lda #FI_SAVEPFX
  4563  d250 2090c8             	jsr figetpfx
  4564  d253 a516               	lda ficpath
  4565  d255 0518               	ora ficpath+2
  4566  d257 d019               	bne .path
  4567  d259 a24000             	ldx #64			; the prefix
  4568  d25c bd701c             -	lda FI_SAVEPFX,x
  4569  d25f 9db41c             	sta FI_FULL,x
  4570  d262 ca                 	dex
  4571  d263 ca                 	dex
  4572  d264 10f6               	bpl -
  4573  d266 adb41c             	lda FI_FULL
  4574  d269 29ff00             	and #$00ff
  4575  d26c d035               	bne .go
  4576  d26e a94000             	lda #$40		; (no prefix)
  4577  d271 60                 	rts
  4578  d272 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
  4579  d274 8d511c             	sta FI_PARM+1		; the old one back
  4580  d277 a518               	lda ficpath+2
  4581  d279 8d531c             	sta FI_PARM+3
  4582  d27c e220               	+A8
  4583  d27e a901               	lda #1
  4584  d280 8d501c             	sta FI_PARM
  4585  d283 c220               	+A16
  4586  d285 2200b01dc6501c00   	+MLI $c6
  4587  d28d 9001               	bcc +
  4588  d28f 60                 	rts
  4589  d290 a9b41c             +	lda #FI_FULL
  4590  d293 2090c8             	jsr figetpfx
  4591  d296 a24000             	ldx #64			; the prefix back as it was: copied straight into the
  4592  d299 bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
  4593  d29c 9d001a             	sta FI_MLIPFX,x
  4594  d29f ca                 	dex
  4595  d2a0 ca                 	dex
  4596  d2a1 10f6               	bpl -
  4597  d2a3 adb41c             .go	lda FI_FULL		; the path, without its final /
  4598  d2a6 29ff00             	and #$00ff
  4599  d2a9 3a                 	dec
  4600  d2aa 8528               	sta fit0
  4601  d2ac a20000             	ldx #0
  4602  d2af e428               -	cpx fit0
  4603  d2b1 f009               	beq +
  4604  d2b3 bdb51c             	lda FI_FULL+1,x
  4605  d2b6 20e0d5             	jsr fiputc
  4606  d2b9 e8                 	inx
  4607  d2ba 80f3               	bra -
  4608  d2bc 20edd5             +	jsr ficr
  4609  d2bf 20edd5             	jsr ficr
  4610  d2c2 a933da             	lda #fihdr80
  4611  d2c5 a624               	ldx fishort
  4612  d2c7 f003               	beq +
  4613  d2c9 a985da             	lda #fihdr40
  4614  d2cc 2003d6             +	jsr fiputs
  4615  d2cf 20edd5             	jsr ficr
  4616  d2d2 a9b41c             	lda #FI_FULL		; OPEN
  4617  d2d5 8d511c             	sta FI_PARM+1
  4618  d2d8 9c531c             	stz FI_PARM+3
  4619  d2db a900a0             	lda #FI_IOBUF & $ffff
  4620  d2de 8d541c             	sta FI_PARM+4
  4621  d2e1 a91700             	lda #FI_IOBUF >> 16
  4622  d2e4 8d561c             	sta FI_PARM+6
  4623  d2e7 e220               	+A8
  4624  d2e9 a903               	lda #3
  4625  d2eb 8d501c             	sta FI_PARM
  4626  d2ee c220               	+A16
  4627  d2f0 2200b01dc8501c00   	+MLI $c8
  4628  d2f8 9001               	bcc +
  4629  d2fa 60                 	rts
  4630  d2fb ad571c             +	lda FI_PARM+7
  4631  d2fe 29ff00             	and #$00ff
  4632  d301 8526               	sta firef
  4633  d303 a90100             	lda #1
  4634  d306 851c               	sta fifirst
  4635  d308 a9001e             .rd	lda #FI_DIRBLK		; READ a block
  4636  d30b 8d521c             	sta FI_PARM+2
  4637  d30e 9c541c             	stz FI_PARM+4
  4638  d311 a90002             	lda #512
  4639  d314 8d551c             	sta FI_PARM+5
  4640  d317 e220               	+A8
  4641  d319 a904               	lda #4
  4642  d31b 8d501c             	sta FI_PARM
  4643  d31e a526               	lda firef
  4644  d320 8d511c             	sta FI_PARM+1
  4645  d323 c220               	+A16
  4646  d325 2200b01dca501c00   	+MLI $ca
  4647  d32d 900b               	bcc +
  4648  d32f c94c00             	cmp #$4c		; the end; any other error is returned
  4649  d332 f042               	beq .end
  4650  d334 48                 	pha
  4651  d335 2016d4             	jsr .close
  4652  d338 68                 	pla
  4653  d339 60                 	rts
  4654  d33a ad571c             +	lda FI_PARM+7
  4655  d33d c90002             	cmp #512
  4656  d340 d034               	bne .end
  4657  d342 a90100             	lda #1
  4658  d345 8520               	sta fie
  4659  d347 a9041e             	lda #FI_DIRBLK+4
  4660  d34a 851e               	sta fient
  4661  d34c a51c               	lda fifirst
  4662  d34e f007               	beq .e
  4663  d350 e620               	inc fie
  4664  d352 a92b1e             	lda #FI_DIRBLK+4+39
  4665  d355 851e               	sta fient
  4666  d357 b21e               .e	lda (fient)
  4667  d359 29f000             	and #$00f0
  4668  d35c f003               	beq +
  4669  d35e 202dd4             	jsr ficatent
  4670  d361 a51e               +	lda fient
  4671  d363 18                 	clc
  4672  d364 692700             	adc #39
  4673  d367 851e               	sta fient
  4674  d369 e620               	inc fie
  4675  d36b a520               	lda fie
  4676  d36d c90e00             	cmp #14
  4677  d370 d0e5               	bne .e
  4678  d372 641c               	stz fifirst
  4679  d374 8092               	bra .rd
  4680  d376 2016d4             .end	jsr .close
  4681  d379 e220               	+A8			; the volume: "/" and the first name of the path
  4682  d37b a20100             	ldx #1
  4683  d37e bdb41c             -	lda FI_FULL,x
  4684  d381 9d481d             	sta FI_VOLP,x
  4685  d384 e8                 	inx
  4686  d385 e01100             	cpx #17
  4687  d388 f007               	beq +
  4688  d38a bdb41c             	lda FI_FULL,x
  4689  d38d c92f               	cmp #'/'
  4690  d38f d0ed               	bne -
  4691  d391 ca                 +	dex
  4692  d392 8a                 	txa
  4693  d393 8d481d             	sta FI_VOLP
  4694  d396 c220               	+A16
  4695  d398 a9481d             	lda #FI_VOLP		; GET_FILE_INFO
  4696  d39b 8d511c             	sta FI_PARM+1
  4697  d39e 9c531c             	stz FI_PARM+3
  4698  d3a1 e220               	+A8
  4699  d3a3 a90a               	lda #$0a
  4700  d3a5 8d501c             	sta FI_PARM
  4701  d3a8 c220               	+A16
  4702  d3aa 2200b01dc4501c00   	+MLI $c4
  4703  d3b2 9001               	bcc +
  4704  d3b4 60                 	rts
  4705  d3b5 20edd5             +	jsr ficr
  4706  d3b8 a524               	lda fishort
  4707  d3ba d01d               	bne .short
  4708  d3bc a9acda2003d6       	+PUTS fifree80
  4709  d3c2 20fbd3             	jsr .free
  4710  d3c5 a9b9da2003d6       	+PUTS fiused80
  4711  d3cb 2004d4             	jsr .used
  4712  d3ce a9cbda2003d6       	+PUTS fitotal80
  4713  d3d4 2009d4             	jsr .total
  4714  d3d7 801b               	bra .done
  4715  d3d9 a9deda2003d6       .short	+PUTS fifree40
  4716  d3df 20fbd3             	jsr .free
  4717  d3e2 a9e4da2003d6       	+PUTS fiused40
  4718  d3e8 2004d4             	jsr .used
  4719  d3eb a9ebda2003d6       	+PUTS fitotal40
  4720  d3f1 2009d4             	jsr .total
  4721  d3f4 20edd5             .done	jsr ficr
  4722  d3f7 a90000             	lda #0
  4723  d3fa 60                 	rts
  4724  d3fb ad561c             .free	lda FI_PARM+6		; total - used
  4725  d3fe 38                 	sec
  4726  d3ff ed591c             	sbc FI_PARM+9
  4727  d402 8008               	bra .n5
  4728  d404 ad591c             .used	lda FI_PARM+9
  4729  d407 8003               	bra .n5
  4730  d409 ad561c             .total	lda FI_PARM+6
  4731  d40c 8504               .n5	sta finum
  4732  d40e 6406               	stz finum+2
  4733  d410 a90500             	lda #5
  4734  d413 4c54d6             	jmp fiputdec
  4735  d416 e220               .close	+A8			; CLOSE
  4736  d418 a901               	lda #1
  4737  d41a 8d501c             	sta FI_PARM
  4738  d41d a526               	lda firef
  4739  d41f 8d511c             	sta FI_PARM+1
  4740  d422 c220               	+A16
  4741  d424 2200b01dcc501c00   	+MLI $cc
  4742  d42c 60                 	rts
  4743                          
  4744                          	!zone ficatent
  4745                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
  4746  d42d a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
  4747  d430 b11e               	lda (fient),y
  4748  d432 290200             	and #$0002
  4749  d435 f003               	beq +
  4750  d437 a9f6ff             	lda #' '-'*'
  4751  d43a 18                 +	clc
  4752  d43b 692a00             	adc #'*'
  4753  d43e 20e0d5             	jsr fiputc
  4754  d441 b21e               	lda (fient)		; the name
  4755  d443 290f00             	and #$000f
  4756  d446 8528               	sta fit0
  4757  d448 a00100             	ldy #1
  4758  d44b b11e               -	lda (fient),y
  4759  d44d 20e0d5             	jsr fiputc
  4760  d450 c428               	cpy fit0
  4761  d452 c8                 	iny
  4762  d453 90f6               	bcc -
  4763  d455 a91000             	lda #16
  4764  d458 38                 	sec
  4765  d459 e528               	sbc fit0
  4766  d45b aa                 	tax
  4767  d45c 20f2d5             	jsr fispaces
  4768  d45f a01000             	ldy #$10		; the type
  4769  d462 b11e               	lda (fient),y
  4770  d464 29ff00             	and #$00ff
  4771  d467 8522               	sta fiet
  4772  d469 2003d5             	jsr fitypename
  4773  d46c a92000             	lda #' '
  4774  d46f 20e0d5             	jsr fiputc
  4775  d472 a01300             	ldy #$13		; blocks
  4776  d475 b11e               	lda (fient),y
  4777  d477 8504               	sta finum
  4778  d479 6406               	stz finum+2
  4779  d47b a90600             	lda #6
  4780  d47e 2054d6             	jsr fiputdec
  4781  d481 a524               	lda fishort
  4782  d483 f00f               	beq +
  4783  d485 a92000             	lda #' '
  4784  d488 20e0d5             	jsr fiputc
  4785  d48b a02100             	ldy #$21
  4786  d48e 2037d5             	jsr fidatetext
  4787  d491 4cedd5             	jmp ficr
  4788  d494 a20200             +	ldx #2
  4789  d497 20f2d5             	jsr fispaces
  4790  d49a a02100             	ldy #$21		; modified
  4791  d49d 2037d5             	jsr fidatetext
  4792  d4a0 a20200             	ldx #2
  4793  d4a3 20f2d5             	jsr fispaces
  4794  d4a6 a01800             	ldy #$18		; created
  4795  d4a9 2037d5             	jsr fidatetext
  4796  d4ac a92000             	lda #' '
  4797  d4af 20e0d5             	jsr fiputc
  4798  d4b2 a01500             	ldy #$15		; the end of file
  4799  d4b5 b11e               	lda (fient),y
  4800  d4b7 8504               	sta finum
  4801  d4b9 c8                 	iny
  4802  d4ba c8                 	iny
  4803  d4bb b11e               	lda (fient),y
  4804  d4bd 29ff00             	and #$00ff
  4805  d4c0 8506               	sta finum+2
  4806  d4c2 a90800             	lda #8
  4807  d4c5 2054d6             	jsr fiputdec
  4808  d4c8 a01f00             	ldy #$1f
  4809  d4cb b11e               	lda (fient),y
  4810  d4cd 8528               	sta fit0
  4811  d4cf a522               	lda fiet
  4812  d4d1 c90400             	cmp #$04
  4813  d4d4 d014               	bne +
  4814  d4d6 a9f3da2003d6       	+PUTS fircol
  4815  d4dc a528               	lda fit0
  4816  d4de 8504               	sta finum
  4817  d4e0 6406               	stz finum+2
  4818  d4e2 a90500             	lda #5
  4819  d4e5 2054d6             	jsr fiputdec
  4820  d4e8 8016               	bra .nl
  4821  d4ea c90600             +	cmp #$06
  4822  d4ed d011               	bne .nl
  4823  d4ef a9f8da2003d6       	+PUTS fiacol
  4824  d4f5 a528               	lda fit0
  4825  d4f7 eb                 	xba
  4826  d4f8 201bd6             	jsr fihex8
  4827  d4fb a528               	lda fit0
  4828  d4fd 201bd6             	jsr fihex8
  4829  d500 4cedd5             .nl	jmp ficr
  4830                          
  4831                          	!zone fitypename
  4832                          fitypename			; the type fiet: its 3 letter name, or $hh
  4833  d503 a20000             	ldx #0
  4834  d506 bf2cdb1d           .l	lda+3 CBL+fitypes,x
  4835  d50a 29ff00             	and #$00ff
  4836  d50d c522               	cmp fiet
  4837  d50f f014               	beq .found
  4838  d511 e8                 	inx
  4839  d512 e8                 	inx
  4840  d513 e8                 	inx
  4841  d514 e8                 	inx
  4842  d515 e03800             	cpx #14*4
  4843  d518 d0ec               	bne .l
  4844  d51a a92400             	lda #'$'
  4845  d51d 20e0d5             	jsr fiputc
  4846  d520 a522               	lda fiet
  4847  d522 4c1bd6             	jmp fihex8
  4848  d525 a90300             .found	lda #3
  4849  d528 852a               	sta fit1
  4850  d52a e8                 -	inx
  4851  d52b bf2cdb1d           	lda+3 CBL+fitypes,x
  4852  d52f 20e0d5             	jsr fiputc
  4853  d532 c62a               	dec fit1
  4854  d534 d0f4               	bne -
  4855  d536 60                 	rts
  4856                          
  4857                          	!zone fidatetext
  4858                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
  4859  d537 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
  4860  d539 852e               	sta fidate
  4861  d53b c8                 	iny
  4862  d53c c8                 	iny
  4863  d53d b11e               	lda (fient),y
  4864  d53f 8530               	sta fitime
  4865  d541 a52e               	lda fidate
  4866  d543 d003               	bne +
  4867  d545 4ccfd5             .none0	jmp .none
  4868  d548 4a                 +	lsr
  4869  d549 4a                 	lsr
  4870  d54a 4a                 	lsr
  4871  d54b 4a                 	lsr
  4872  d54c 4a                 	lsr
  4873  d54d 290f00             	and #$000f
  4874  d550 f0f3               	beq .none0
  4875  d552 c90d00             	cmp #13
  4876  d555 b0ee               	bcs .none0
  4877  d557 852a               	sta fit1		; month
  4878  d559 a52e               	lda fidate
  4879  d55b 291f00             	and #$001f
  4880  d55e 2035d6             	jsr fidec2
  4881  d561 a92d00             	lda #'-'
  4882  d564 20e0d5             	jsr fiputc
  4883  d567 a52a               	lda fit1		; the month's name
  4884  d569 3a                 	dec
  4885  d56a 852c               	sta fit2
  4886  d56c 0a                 	asl
  4887  d56d 652c               	adc fit2
  4888  d56f aa                 	tax
  4889  d570 a90300             	lda #3
  4890  d573 852c               	sta fit2
  4891  d575 bf08db1d           -	lda+3 CBL+fimonths,x
  4892  d579 20e0d5             	jsr fiputc
  4893  d57c e8                 	inx
  4894  d57d c62c               	dec fit2
  4895  d57f d0f4               	bne -
  4896  d581 a92d00             	lda #'-'
  4897  d584 20e0d5             	jsr fiputc
  4898  d587 a52e               	lda fidate
  4899  d589 eb                 	xba
  4900  d58a 4a                 	lsr
  4901  d58b 297f00             	and #$007f
  4902  d58e c96400             	cmp #100
  4903  d591 9003               	bcc +
  4904  d593 e96400             	sbc #100
  4905  d596 2035d6             +	jsr fidec2
  4906  d599 a524               	lda fishort
  4907  d59b f001               	beq +
  4908  d59d 60                 	rts
  4909  d59e a92000             +	lda #' '
  4910  d5a1 20e0d5             	jsr fiputc
  4911  d5a4 a530               	lda fitime
  4912  d5a6 eb                 	xba
  4913  d5a7 29ff00             	and #$00ff
  4914  d5aa c91800             -	cmp #24
  4915  d5ad 9005               	bcc +
  4916  d5af e91800             	sbc #24
  4917  d5b2 80f6               	bra -
  4918  d5b4 2035d6             +	jsr fidec2
  4919  d5b7 a93a00             	lda #':'
  4920  d5ba 20e0d5             	jsr fiputc
  4921  d5bd a530               	lda fitime
  4922  d5bf 29ff00             	and #$00ff
  4923  d5c2 c93c00             -	cmp #60
  4924  d5c5 9005               	bcc +
  4925  d5c7 e93c00             	sbc #60
  4926  d5ca 80f6               	bra -
  4927  d5cc 4c35d6             +	jmp fidec2
  4928  d5cf a9feda2003d6       .none	+PUTS finodate
  4929  d5d5 a524               	lda fishort
  4930  d5d7 d006               	bne +
  4931  d5d9 a20600             	ldx #6
  4932  d5dc 4cf2d5             	jmp fispaces
  4933  d5df 60                 +	rts
  4934                          
  4935                          ; ---------------------------------------------------------------- output
  4936                          
  4937                          	!zone fiputc
  4938                          fiputc				; print A's low byte (A 8 or 16 bits)
  4939  d5e0 08                 	php
  4940  d5e1 e220               	+A8
  4941  d5e3 8f12fc1b           	sta FI_CHAROUT
  4942  d5e7 8f13fc1b           	sta FI_REGISTER
  4943  d5eb 28                 	plp
  4944  d5ec 60                 	rts
  4945                          	!al
  4946                          
  4947  d5ed a90d00             ficr	lda #$0d
  4948  d5f0 80ee               	bra fiputc
  4949                          
  4950                          fispaces			; X spaces (none if X is 0 or negative)
  4951  d5f2 e00000             	cpx #0
  4952  d5f5 f00b               	beq +
  4953  d5f7 3009               	bmi +
  4954  d5f9 a92000             	lda #' '
  4955  d5fc 20e0d5             	jsr fiputc
  4956  d5ff ca                 	dex
  4957  d600 80f0               	bra fispaces
  4958  d602 60                 +	rts
  4959                          
  4960                          fiputs				; print the string at A (this bank, 0 ended)
  4961  d603 8500               	sta fisp
  4962  d605 a91d00             	lda #CBL >> 16
  4963  d608 8502               	sta fisp+2
  4964  d60a a00000             	ldy #0
  4965  d60d b700               -	lda [fisp],y
  4966  d60f 29ff00             	and #$00ff
  4967  d612 f006               	beq +
  4968  d614 20e0d5             	jsr fiputc
  4969  d617 c8                 	iny
  4970  d618 80f3               	bra -
  4971  d61a 60                 +	rts
  4972                          
  4973                          fihex8				; A's low byte in hex
  4974  d61b 48                 	pha
  4975  d61c 4a                 	lsr
  4976  d61d 4a                 	lsr
  4977  d61e 4a                 	lsr
  4978  d61f 4a                 	lsr
  4979  d620 2024d6             	jsr fihexdig
  4980  d623 68                 	pla
  4981                          fihexdig			; the hex digit for A's low 4 bits
  4982  d624 290f00             	and #$000f
  4983  d627 c90a00             	cmp #10
  4984  d62a 9003               	bcc +
  4985  d62c 690600             	adc #6
  4986  d62f 693000             +	adc #'0'
  4987  d632 4ce0d5             	jmp fiputc
  4988                          
  4989                          fidec2				; A (0-99) as two digits
  4990  d635 a20000             	ldx #0
  4991  d638 c90a00             -	cmp #10
  4992  d63b 9006               	bcc +
  4993  d63d e90a00             	sbc #10
  4994  d640 e8                 	inx
  4995  d641 80f5               	bra -
  4996  d643 48                 +	pha
  4997  d644 8a                 	txa
  4998  d645 18                 	clc
  4999  d646 693000             	adc #'0'
  5000  d649 20e0d5             	jsr fiputc
  5001  d64c 68                 	pla
  5002  d64d 18                 	clc
  5003  d64e 693000             	adc #'0'
  5004  d651 4ce0d5             	jmp fiputc
  5005                          
  5006                          	!zone fiputdec
  5007                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
  5008  d654 8514               	sta fiwidth
  5009  d656 a20000             	ldx #0
  5010  d659 2085d6             -	jsr fidiv10
  5011  d65c 9508               	sta fidigs,x
  5012  d65e e8                 	inx
  5013  d65f a504               	lda finum
  5014  d661 0506               	ora finum+2
  5015  d663 d0f4               	bne -
  5016  d665 862c               	stx fit2
  5017  d667 a514               	lda fiwidth
  5018  d669 38                 	sec
  5019  d66a e52c               	sbc fit2
  5020  d66c aa                 	tax
  5021  d66d 20f2d5             	jsr fispaces
  5022  d670 a62c               	ldx fit2
  5023  d672 ca                 -	dex
  5024  d673 b508               	lda fidigs,x
  5025  d675 29ff00             	and #$00ff
  5026  d678 18                 	clc
  5027  d679 693000             	adc #'0'
  5028  d67c 20e0d5             	jsr fiputc
  5029  d67f e00000             	cpx #0
  5030  d682 d0ee               	bne -
  5031  d684 60                 	rts
  5032                          
  5033                          fidiv10				; finum /= 10, A = the remainder
  5034  d685 a90000             	lda #0
  5035  d688 a02000             	ldy #32
  5036  d68b 0604               -	asl finum
  5037  d68d 2606               	rol finum+2
  5038  d68f 2a                 	rol
  5039  d690 c90a00             	cmp #10
  5040  d693 9005               	bcc +
  5041  d695 e90a00             	sbc #10
  5042  d698 e604               	inc finum
  5043  d69a 88                 +	dey
  5044  d69b d0ee               	bne -
  5045  d69d 60                 	rts
  5046                          
  5047                          ; ---------------------------------------------------------------- input
  5048                          
  5049                          	!zone figetline
  5050                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
  5051  d69e a20000             	ldx #0
  5052  d6a1 e220               .l	+A8
  5053  d6a3 af00fc1b           	lda FI_KEYQ_SIZE
  5054  d6a7 f0f8               	beq .l
  5055  d6a9 af01fc1b           	lda FI_KEYQ_WAITING
  5056  d6ad 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  5057  d6b1 c90d               	cmp #$0d
  5058  d6b3 f02d               	beq .cr
  5059  d6b5 c908               	cmp #$08
  5060  d6b7 f012               	beq .bs
  5061  d6b9 c920               	cmp #$20
  5062  d6bb 90e4               	bcc .l
  5063  d6bd e04600             	cpx #70
  5064  d6c0 b0df               	bcs .l
  5065  d6c2 9d001c             	sta FI_LINE,x
  5066  d6c5 20e0d5             	jsr fiputc
  5067  d6c8 e8                 	inx
  5068  d6c9 80d6               	bra .l
  5069  d6cb e00000             .bs	cpx #0
  5070  d6ce f0d1               	beq .l
  5071  d6d0 a908               	lda #$08
  5072  d6d2 20e0d5             	jsr fiputc
  5073  d6d5 a920               	lda #' '
  5074  d6d7 20e0d5             	jsr fiputc
  5075  d6da a908               	lda #$08
  5076  d6dc 20e0d5             	jsr fiputc
  5077  d6df ca                 	dex
  5078  d6e0 80bf               	bra .l
  5079  d6e2 a900               .cr	lda #0
  5080  d6e4 9d001c             	sta FI_LINE,x
  5081  d6e7 c220               	+A16
  5082  d6e9 4cedd5             	jmp ficr
  5083                          
  5084                          ; ---------------------------------------------------------------- text
  5085                          
  5086  d6ec 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
  5087  d703 46494c45523e00     fiprompt	!tx "FILER>", 0
  5088  d70a 4f20202020202020...fihelp		!tx "O                volumes online", $0d
  5089  d72a 50205b706174685d...		!tx "P [path]         set the prefix (P alone shows it)", $0d
  5090  d75d 43205b706174685d...		!tx "C [path]         catalog (the prefix if no path)", $0d
  5091  d78e 4420706174682020...		!tx "D path           delete a file or an empty directory", $0d
  5092  d7c3 52206f6c64206e65...		!tx "R old new        rename (in the same directory)", $0d
  5093  d7f3 4d20706174682020...		!tx "M path           make a directory", $0d
  5094  d815 434f2066726f6d20...		!tx "CO from to       copy a file", $0d
  5095  d832 5320706174682061...		!tx "S path addr len [TYPE=xx]", $0d
  5096  d84c 2020202020202020...		!tx "                 save memory to a file (hex; BIN if no type)", $0d
  5097  d889 2020202020202020...		!tx "                 (types: hex, or TXT BIN BAS SYS DIR VAR REL ...)", $0d
  5098  d8cb 4c20706174682061...		!tx "L path addr      load a file into memory (hex)", $0d
  5099  d8fa 5420706174682074...		!tx "T path type      change a file's type", $0d
  5100  d920 5459207061746820...		!tx "TY path          show a file as text", $0d
  5101  d945 4820706174682020...		!tx "H path           show a file in hex (HEXDUMP)", $0d
  5102  d973 5120202020202020...		!tx "Q                quit", $0d
  5103  d989 3f20202020202020...		!tx "?                these commands", $0d, 0
  5104  d9aa 3f0d00             fiq		!tx "?", $0d, 0
  5105  d9ad 44656c6574652000   fidelq		!tx "Delete ", 0
  5106  d9b5 2028592f4e293f20...fiynq		!tx " (Y/N)? ", 0
  5107  d9be 4c6f616465642024...filoaded	!tx "Loaded $", 0
  5108  d9c7 2062797465732061...fibytesat	!tx " bytes at $", 0
  5109  d9d3 545950453d         fitypeeq	!tx "TYPE="
  5110  d9d8 2d2d207072657373...fimore		!tx "-- press space to continue --", 0
  5111  d9f6 202d2000           fidash		!tx " - ", 0
  5112  d9fa 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
  5113  da17 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
  5114  da22 286572726f722024...fierrpar	!tx "(error $", 0
  5115  da2b 4572726f72202400   fierrtxt	!tx "Error $", 0
  5116  da33 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
  5117  da85 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
  5118  daac 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
  5119  dab9 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
  5120  dacb 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
  5121  dade 465245453a00       fifree40	!tx "FREE:", 0
  5122  dae4 20555345443a00     fiused40	!tx " USED:", 0
  5123  daeb 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
  5124  daf3 2020523d00         fircol		!tx "  R=", 0
  5125  daf8 2020413d2400       fiacol		!tx "  A=$", 0
  5126  dafe 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
  5127  db08 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
  5128  db2c 04                 fitypes		!byte $04
  5129  db2d 545854             		!tx "TXT"
  5130  db30 06                 		!byte $06
  5131  db31 42494e             		!tx "BIN"
  5132  db34 0f                 		!byte $0f
  5133  db35 444952             		!tx "DIR"
  5134  db38 19                 		!byte $19
  5135  db39 414442             		!tx "ADB"
  5136  db3c 1a                 		!byte $1a
  5137  db3d 415750             		!tx "AWP"
  5138  db40 1b                 		!byte $1b
  5139  db41 415350             		!tx "ASP"
  5140  db44 ef                 		!byte $ef
  5141  db45 504153             		!tx "PAS"
  5142  db48 f0                 		!byte $f0
  5143  db49 434d44             		!tx "CMD"
  5144  db4c fa                 		!byte $fa
  5145  db4d 494e54             		!tx "INT"
  5146  db50 fb                 		!byte $fb
  5147  db51 495652             		!tx "IVR"
  5148  db54 fc                 		!byte $fc
  5149  db55 424153             		!tx "BAS"
  5150  db58 fd                 		!byte $fd
  5151  db59 564152             		!tx "VAR"
  5152  db5c fe                 		!byte $fe
  5153  db5d 52454c             		!tx "REL"
  5154  db60 ff                 		!byte $ff
  5155  db61 535953             		!tx "SYS"
  5156                          fitypesend
  5157  db64 27                 fierrtab	!byte $27
  5158  db65 492f4f206572726f...		!tx "I/O error", 0
  5159  db6f 28                 		!byte $28
  5160  db70 6e6f206465766963...		!tx "no device", 0
  5161  db7a 2b                 		!byte $2b
  5162  db7b 7772697465207072...		!tx "write protected", 0
  5163  db8b 40                 		!byte $40
  5164  db8c 696e76616c696420...		!tx "invalid pathname", 0
  5165  db9d 42                 		!byte $42
  5166  db9e 746f6f206d616e79...		!tx "too many files open", 0
  5167  dbb2 43                 		!byte $43
  5168  dbb3 696e76616c696420...		!tx "invalid reference number", 0
  5169  dbcc 44                 		!byte $44
  5170  dbcd 70617468206e6f74...		!tx "path not found", 0
  5171  dbdc 45                 		!byte $45
  5172  dbdd 766f6c756d65206e...		!tx "volume not found", 0
  5173  dbee 46                 		!byte $46
  5174  dbef 66696c65206e6f74...		!tx "file not found", 0
  5175  dbfe 47                 		!byte $47
  5176  dbff 6475706c69636174...		!tx "duplicate file name", 0
  5177  dc13 48                 		!byte $48
  5178  dc14 6469736b2066756c...		!tx "disk full", 0
  5179  dc1e 49                 		!byte $49
  5180  dc1f 766f6c756d652064...		!tx "volume directory full", 0
  5181  dc35 4a                 		!byte $4a
  5182  dc36 66696c6520747970...		!tx "file type mismatch", 0
  5183  dc49 4b                 		!byte $4b
  5184  dc4a 756e737570706f72...		!tx "unsupported storage type", 0
  5185  dc63 4c                 		!byte $4c
  5186  dc64 656e64206f662066...		!tx "end of file", 0
  5187  dc70 4d                 		!byte $4d
  5188  dc71 706f736974696f6e...		!tx "position out of range", 0
  5189  dc87 4e                 		!byte $4e
  5190  dc88 6163636573732065...		!tx "access error", 0
  5191  dc95 50                 		!byte $50
  5192  dc96 66696c6520697320...		!tx "file is open", 0
  5193  dca3 52                 		!byte $52
  5194  dca4 6e6f742061205072...		!tx "not a ProDOS volume", 0
  5195  dcb8 56                 		!byte $56
  5196  dcb9 6261642062756666...		!tx "bad buffer address", 0
  5197  dccc 5a                 		!byte $5a
  5198  dccd 64616d6167656420...		!tx "damaged volume", 0
  5199  dcdc 00                 		!byte 0
  5200  dcdd 6572726f7200       		!tx "error", 0
  5201                          
  5202                          	!zone core_end
  5203                          core_end
