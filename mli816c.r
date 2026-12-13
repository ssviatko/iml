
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
   189  b200 08                 	php			; the caller's P
   190  b201 18                 	clc
   191  b202 fb                 	xce			; native; C = the caller's E
   192  b203 08                 	php			; (P with C = E, and the caller's widths)
   193  b204 c238               	rep #$38		; 16 bit A/X/Y, binary arithmetic (the caller's D flag comes
   194                          	!al			; back with its P)
   195                          	!rl
   196  b206 da                 	phx
   197  b207 5a                 	phy
   198  b208 0b                 	phd
   199  b209 8b                 	phb
   200                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   201  b20a a90011             	lda #MLIDP
   202  b20d 5b                 	tcd
   203  b20e f40000             	pea $0000
   204  b211 ab                 	plb
   205  b212 ab                 	plb
   206  b213 a5fe               	lda mlimagic
   207  b215 c9a7d5             	cmp #MAGIC
   208  b218 f003               	beq +
   209  b21a 20adb2             	jsr mliinit
   210  b21d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   211  b21f 8508               	sta ret
   212  b221 a30c               	lda 12,s
   213  b223 29ff00             	and #$00ff
   214  b226 850a               	sta ret+2
   215  b228 a30a               	lda 10,s
   216  b22a 18                 	clc
   217  b22b 690400             	adc #4			; return past them
   218  b22e 830a               	sta 10,s
   219  b230 a00100             	ldy #1
   220  b233 b708               	lda [ret],y
   221  b235 29ff00             	and #$00ff
   222  b238 8506               	sta callno
   223  b23a c8                 	iny
   224  b23b b708               	lda [ret],y
   225  b23d 850c               	sta parm
   226  b23f a00400             	ldy #4
   227  b242 b708               	lda [ret],y
   228  b244 29ff00             	and #$00ff
   229  b247 850e               	sta parm+2
   230  b249 a9ffff             	lda #$ffff
   231  b24c 8502               	sta curfcb
   232  b24e a506               	lda callno
   233  b250 38                 	sec
   234  b251 e9c000             	sbc #$c0
   235  b254 9021               	bcc .badcall
   236  b256 c91400             	cmp #$14
   237  b259 b01c               	bcs .badcall
   238  b25b aa                 	tax
   239  b25c e220               	+A8
   240  b25e a70c               	lda [parm]		; the parameter count
   241  b260 df54b31d           	cmp+3 CBL+pcounts,x
   242  b264 c220               	+A16
   243  b266 d014               	bne .badcount
   244  b268 8a                 	txa
   245  b269 0a                 	asl
   246  b26a aa                 	tax
   247  b26b f47eb2             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   248  b26e 3b                 	tsc
   249  b26f 8500               	sta savesp
   250  b271 fc2cb3             	jsr (calltab,x)		; A = the error
   251  b274 7a                 	ply			; (the catch frame)
   252  b275 8008               	bra mli_done
   253                          .badcall
   254  b277 a90100             	lda #$01
   255  b27a 8003               	bra mli_done
   256                          .badcount
   257  b27c a90400             	lda #$04
   258                          
   259                          	!zone mli_done
   260                          mli_done			; A = the error
   261  b27f c230               	+AXY16
   262  b281 29ff00             	and #$00ff
   263  b284 8504               	sta errw
   264  b286 a602               	ldx curfcb		; an FCB that was being worked on goes back
   265  b288 3003               	bmi +
   266  b28a 2025c1             	jsr putfcb
   267  b28d e220               +	+A8			; the caller's P: carry set and Z clear on an error, else
   268  b28f a309               	lda 9,s			; carry clear and Z set; N clear
   269  b291 297c               	and #$7c
   270  b293 a604               	ldx errw
   271  b295 d004               	bne +
   272  b297 0902               	ora #$02
   273  b299 8002               	bra ++
   274  b29b 0901               +	ora #$01
   275  b29d 8309               ++	sta 9,s
   276  b29f c220               	+A16
   277  b2a1 ab                 	plb
   278  b2a2 2b                 	pld
   279  b2a3 7a                 	ply
   280  b2a4 fa                 	plx
   281  b2a5 28                 	plp			; the caller's widths,
   282  b2a6 fb                 	xce			; and mode
   283  b2a7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   284  b2ab 28                 	plp
   285  b2ac 6b                 	rtl
   286                          
   287                          	!zone mliinit
   288                          mliinit				; the first call since power on or reset: nothing open, no prefix
   289  b2ad a2fe00             	ldx #254
   290  b2b0 9e0019             -	stz FCBT,x
   291  b2b3 ca                 	dex
   292  b2b4 ca                 	dex
   293  b2b5 10f9               	bpl -
   294  b2b7 a9a7d5             	lda #MAGIC
   295  b2ba 85fe               	sta mlimagic
   296                          	; (falls into bootprefix)
   297                          
   298                          	!zone bootprefix
   299                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   300  b2bc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   301  b2bf 643c               	stz t4
   302  b2c1 a53c               .d	lda t4
   303  b2c3 8518               	sta io_dev
   304  b2c5 a90200             	lda #2
   305  b2c8 2010b5             	jsr rd_blk_nt
   306  b2cb d008               	bne .next
   307  b2cd a90013             	lda #BLK
   308  b2d0 201cb6             	jsr isvolhdr
   309  b2d3 b00a               	bcs .found
   310  b2d5 e63c               .next	inc t4
   311  b2d7 a53c               	lda t4
   312  b2d9 c91000             	cmp #16
   313  b2dc d0e3               	bne .d
   314  b2de 60                 	rts
   315  b2df e230               .found	+AXY8			; (ep: the header)
   316  b2e1 b222               	lda (ep)
   317  b2e3 290f               	and #$0f
   318  b2e5 aa                 	tax
   319  b2e6 e8                 	inx
   320  b2e7 e8                 	inx
   321  b2e8 8e001a             	stx PREFIX
   322  b2eb a92f               	lda #'/'
   323  b2ed 8d011a             	sta PREFIX+1
   324  b2f0 9d001a             	sta PREFIX,x
   325  b2f3 a001               	ldy #1
   326  b2f5 98                 -	tya
   327  b2f6 1a                 	inc
   328  b2f7 cd001a             	cmp PREFIX
   329  b2fa f008               	beq +
   330  b2fc b122               	lda (ep),y
   331  b2fe 99011a             	sta PREFIX+1,y
   332  b301 c8                 	iny
   333  b302 80f1               	bra -
   334  b304 c230               +	+AXY16
   335  b306 60                 	rts
   336                          
   337                          	!zone throw
   338                          throw				; A = the error: back to the innermost catch (with A = the error)
   339  b307 c230               	+AXY16
   340  b309 29ff00             	and #$00ff
   341  b30c a600               	ldx savesp
   342  b30e 9a                 	txs
   343  b30f 60                 	rts
   344                          
   345                          	!zone trycall
   346                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   347  b310 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   348  b312 48                 	pha
   349  b313 f422b3             	pea .caught-1
   350  b316 3b                 	tsc
   351  b317 8500               	sta savesp
   352  b319 2029b3             	jsr .go
   353  b31c aa                 	tax
   354  b31d 68                 	pla			; (the catch frame)
   355  b31e 68                 	pla
   356  b31f 8500               	sta savesp
   357  b321 8a                 	txa
   358  b322 60                 	rts
   359                          .caught
   360  b323 aa                 	tax
   361  b324 68                 	pla
   362  b325 8500               	sta savesp
   363  b327 8a                 	txa
   364  b328 60                 	rts
   365                          .go
   366  b329 6c2011             	jmp (DPB+tryvec)
   367                          
   368                          	!zone calltab
   369                          calltab
   370  b32c 3aba2abc9cbc08bf...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   371  b33a c5c04bc144c23dc5...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   372  b34a 64c77ec771c744c8...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   373                          	!zone pcounts
   374                          pcounts
   375  b354 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   376                          
   377                          ; ---------------------------------------------------------------- little helpers
   378                          
   379                          	!zone getptr
   380                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   381  b368 b70c               	lda [parm],y		; the 3 byte pointer there into it
   382  b36a 9500               	sta 0,x
   383  b36c c8                 	iny
   384  b36d c8                 	iny
   385  b36e b70c               	lda [parm],y
   386  b370 29ff00             	and #$00ff
   387  b373 9502               	sta 2,x
   388  b375 60                 	rts
   389                          
   390                          	!zone entoff
   391  b376 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   392                          	!zone bitmask
   393  b390 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   394                          
   395                          	!zone setep
   396                          setep				; ep = entry X (1-13) of the block at A (entry())
   397  b398 853e               	sta t5
   398  b39a 8a                 	txa
   399  b39b 0a                 	asl
   400  b39c aa                 	tax
   401  b39d bf74b31d           	lda CBL+entoff-2,x
   402  b3a1 18                 	clc
   403  b3a2 653e               	adc t5
   404  b3a4 8522               	sta ep
   405  b3a6 60                 	rts
   406                          
   407                          	!zone copyent
   408                          copyent				; ENT = the entry at ep
   409  b3a7 e220               	+A8
   410  b3a9 a00000             	ldy #0
   411  b3ac b122               -	lda (ep),y
   412  b3ae 99cc1a             	sta ENT,y
   413  b3b1 c8                 	iny
   414  b3b2 c02700             	cpy #39
   415  b3b5 d0f5               	bne -
   416  b3b7 c220               	+A16
   417  b3b9 60                 	rts
   418                          
   419                          	!zone zent
   420                          zent				; zero the entry at ep
   421  b3ba e220               	+A8
   422  b3bc a900               	lda #0
   423  b3be a02600             	ldy #38
   424  b3c1 9122               -	sta (ep),y
   425  b3c3 88                 	dey
   426  b3c4 10fb               	bpl -
   427  b3c6 c220               	+A16
   428  b3c8 60                 	rts
   429                          
   430                          	!zone clrname
   431                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   432  b3c9 e220               	+A8
   433  b3cb a900               	lda #0
   434  b3cd a00f00             	ldy #15
   435  b3d0 9122               -	sta (ep),y
   436  b3d2 88                 	dey
   437  b3d3 d0fb               	bne -
   438  b3d5 c220               	+A16
   439  b3d7 60                 	rts
   440                          
   441                          	!zone putname
   442                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   443  b3d8 e220               	+A8
   444  b3da b500               	lda 0,x
   445  b3dc f00f               	beq +
   446  b3de 8534               	sta t0
   447  b3e0 a00100             	ldy #1
   448  b3e3 b501               -	lda 1,x
   449  b3e5 9122               	sta (ep),y
   450  b3e7 e8                 	inx
   451  b3e8 c8                 	iny
   452  b3e9 c634               	dec t0
   453  b3eb d0f6               	bne -
   454  b3ed c220               +	+A16
   455  b3ef 60                 	rts
   456                          
   457                          	!zone putwhen
   458                          putwhen				; when (date, time) into the entry at ep, +Y
   459  b3f0 a5a0               	lda when
   460  b3f2 9122               	sta (ep),y
   461  b3f4 c8                 	iny
   462  b3f5 c8                 	iny
   463  b3f6 a5a2               	lda when+2
   464  b3f8 9122               	sta (ep),y
   465  b3fa 60                 	rts
   466                          
   467                          	!zone zblk
   468                          zblk				; zero BLK / BLK2
   469  b3fb a2fe01             	ldx #510
   470  b3fe 9e0013             -	stz BLK,x
   471  b401 ca                 	dex
   472  b402 ca                 	dex
   473  b403 10f9               	bpl -
   474  b405 60                 	rts
   475                          	!zone zblk2
   476                          zblk2
   477  b406 a2fe01             	ldx #510
   478  b409 9e0015             -	stz BLK2,x
   479  b40c ca                 	dex
   480  b40d ca                 	dex
   481  b40e 10f9               	bpl -
   482  b410 60                 	rts
   483                          
   484                          	!zone dirtyor
   485                          dirtyor				; f_dirty |= A
   486  b411 e220               	+A8
   487  b413 0546               	ora f_dirty
   488  b415 8546               	sta f_dirty
   489  b417 c220               	+A16
   490  b419 60                 	rts
   491                          	!zone dirtyand
   492                          dirtyand			; f_dirty &= A
   493  b41a e220               	+A8
   494  b41c 2546               	and f_dirty
   495  b41e 8546               	sta f_dirty
   496  b420 c220               	+A16
   497  b422 60                 	rts
   498                          
   499                          	!zone div512
   500                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   501  b423 a5d2               	lda dv1
   502  b425 0a                 	asl
   503  b426 0a                 	asl
   504  b427 0a                 	asl
   505  b428 0a                 	asl
   506  b429 0a                 	asl
   507  b42a 0a                 	asl
   508  b42b 0a                 	asl
   509  b42c 85d2               	sta dv1
   510  b42e a5d0               	lda dv0
   511  b430 eb                 	xba
   512  b431 29ff00             	and #$00ff
   513  b434 4a                 	lsr
   514  b435 05d2               	ora dv1
   515  b437 60                 	rts
   516                          
   517                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   518                          ; day, hour << 8 | minute)
   519                          	!zone stamp
   520                          stamp
   521  b438 e220               	+A8
   522  b43a 8fb2fc1b           	sta IOC_UPDATE
   523  b43e c220               	+A16
   524  b440 afaffc1b           	lda IOC_YEAR
   525  b444 c96400             -	cmp #100
   526  b447 9005               	bcc +
   527  b449 e96400             	sbc #100
   528  b44c 80f6               	bra -
   529  b44e eb                 +	xba
   530  b44f 2900ff             	and #$ff00
   531  b452 0a                 	asl
   532  b453 85d4               	sta s0
   533  b455 afadfc1b           	lda IOC_MONTH
   534  b459 29ff00             	and #$00ff
   535  b45c 1a                 	inc
   536  b45d 0a                 	asl
   537  b45e 0a                 	asl
   538  b45f 0a                 	asl
   539  b460 0a                 	asl
   540  b461 0a                 	asl
   541  b462 05d4               	ora s0
   542  b464 85d4               	sta s0
   543  b466 afaefc1b           	lda IOC_DOM
   544  b46a 29ff00             	and #$00ff
   545  b46d 05d4               	ora s0
   546  b46f 85a0               	sta when
   547  b471 afaafc1b           	lda IOC_HOUR		; hour, then minute
   548  b475 eb                 	xba
   549  b476 85a2               	sta when+2
   550  b478 60                 	rts
   551                          
   552                          ; ---------------------------------------------------------------- block I/O
   553                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   554                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27 ($27 and
   555                          ; $2B, write protected, stay)
   556                          
   557                          	!as
   558                          	!zone blkset
   559                          blkset				; (8 bit A)
   560  b479 a518               	lda io_dev
   561  b47b 8f92fc1b           	sta IOB_DEVICE
   562  b47f a51a               	lda io_blk
   563  b481 8f93fc1b           	sta IOB_BLOCK
   564  b485 a51b               	lda io_blk+1
   565  b487 8f94fc1b           	sta IOB_BLOCK+1
   566  b48b a51c               	lda io_buf
   567  b48d 8f95fc1b           	sta IOB_ADDRESS
   568  b491 a51d               	lda io_buf+1
   569  b493 8f96fc1b           	sta IOB_ADDRESS+1
   570  b497 a51e               	lda io_buf+2
   571  b499 8f97fc1b           	sta IOB_ADDRESS+2
   572  b49d a900               	lda #0
   573  b49f 8f98fc1b           	sta IOB_ADDRESS+3
   574  b4a3 60                 	rts
   575                          	!zone blkread
   576                          blkread
   577  b4a4 e220               	+A8
   578  b4a6 2079b4             	jsr blkset
   579  b4a9 8f90fc1b           	sta IOB_READ
   580  b4ad 8009               	bra blkerr
   581                          	!zone blkwrite
   582                          blkwrite
   583  b4af e220               	+A8
   584  b4b1 2079b4             	jsr blkset
   585  b4b4 8f91fc1b           	sta IOB_WRITE
   586                          	!zone blkerr
   587                          blkerr
   588  b4b8 af99fc1b           	lda IOB_ERROR
   589  b4bc f00e               	beq ++
   590  b4be c9e9               	cmp #$e9
   591  b4c0 d004               	bne +
   592  b4c2 a928               	lda #$28
   593  b4c4 8006               	bra ++
   594  b4c6 c9ea               +	cmp #$ea
   595  b4c8 d002               	bne ++
   596  b4ca a927               	lda #$27
   597  b4cc c220               ++	+A16
   598  b4ce 29ff00             	and #$00ff
   599  b4d1 60                 	rts
   600                          
   601                          	!zone rdb
   602  b4d2 20a4b4             rdb	jsr blkread
   603  b4d5 f0034c07b3         	+THROWNZ
   604  b4da 60                 	rts
   605                          	!zone wrb
   606  b4db 20afb4             wrb	jsr blkwrite
   607  b4de f0034c07b3         	+THROWNZ
   608  b4e3 60                 	rts
   609                          
   610                          	!zone bufblk
   611                          bufblk				; io_blk = A, io_buf = BLK
   612  b4e4 a20013             	ldx #BLK
   613                          	!zone bufx
   614  b4e7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   615  b4e9 861c               	stx io_buf
   616  b4eb 641e               	stz io_buf+2
   617  b4ed 60                 	rts
   618                          
   619                          	!zone rd_blk
   620  b4ee 20e4b4             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   621  b4f1 80df               	bra rdb
   622                          	!zone wr_blk
   623  b4f3 20e4b4             wr_blk	jsr bufblk
   624  b4f6 80e3               	bra wrb
   625                          	!zone rd_blk2
   626  b4f8 a20015             rd_blk2	ldx #BLK2
   627  b4fb 20e7b4             	jsr bufx
   628  b4fe 80d2               	bra rdb
   629                          	!zone wr_blk2
   630  b500 a20015             wr_blk2	ldx #BLK2
   631  b503 20e7b4             	jsr bufx
   632  b506 80d3               	bra wrb
   633                          	!zone rd_vblk
   634  b508 a20017             rd_vblk	ldx #VBLK
   635  b50b 20e7b4             	jsr bufx
   636  b50e 80c2               	bra rdb
   637                          	!zone rd_blk_nt
   638                          rd_blk_nt			; (A = the error, not thrown)
   639  b510 20e4b4             	jsr bufblk
   640  b513 4ca4b4             	jmp blkread
   641                          
   642                          ; ---------------------------------------------------------------- paths
   643                          
   644                          	!zone goodname
   645                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   646                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   647                          	!rs
   648  b516 a560               	lda name
   649  b518 f029               	beq .no
   650  b51a c910               	cmp #16
   651  b51c b025               	bcs .no
   652  b51e a201               	ldx #1
   653  b520 b560               .l	lda name,x
   654  b522 c941               	cmp #'A'
   655  b524 9004               	bcc .nl
   656  b526 c95b               	cmp #'Z'+1
   657  b528 9010               	bcc .next
   658  b52a e001               .nl	cpx #1
   659  b52c f015               	beq .no
   660  b52e c92e               	cmp #'.'
   661  b530 f008               	beq .next
   662  b532 c930               	cmp #'0'
   663  b534 900d               	bcc .no
   664  b536 c93a               	cmp #'9'+1
   665  b538 b009               	bcs .no
   666  b53a e460               .next	cpx name
   667  b53c f003               	beq .yes
   668  b53e e8                 	inx
   669  b53f 80df               	bra .l
   670  b541 38                 .yes	sec
   671  b542 60                 	rts
   672  b543 18                 .no	clc
   673  b544 60                 	rts
   674                          	!al
   675                          	!rl
   676                          
   677                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   678                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   679                          	!zone fullpath
   680                          fullpath
   681  b545 e230               	+AXY8
   682  b547 a710               	lda [pp]
   683  b549 f004               	beq .bad1
   684  b54b c941               	cmp #65
   685  b54d 9003               	bcc +
   686  b54f 4ce1b5             .bad1	jmp .bad
   687  b552 8534               +	sta t0			; n
   688  b554 a200               	ldx #0			; len
   689  b556 a001               	ldy #1
   690  b558 b710               	lda [pp],y
   691  b55a c92f               	cmp #'/'
   692  b55c f014               	beq .copy
   693  b55e ae001a             	ldx PREFIX
   694  b561 f07e               	beq .bad
   695  b563 a000               	ldy #0
   696  b565 b9011a             -	lda PREFIX+1,y
   697  b568 99451a             	sta PATH+1,y
   698  b56b c8                 	iny
   699  b56c ca                 	dex
   700  b56d d0f6               	bne -
   701  b56f ae001a             	ldx PREFIX
   702  b572 8a                 .copy	txa
   703  b573 18                 	clc
   704  b574 6534               	adc t0
   705  b576 c941               	cmp #65
   706  b578 b067               	bcs .bad
   707  b57a a001               	ldy #1
   708  b57c b710               -	lda [pp],y
   709  b57e 297f               	and #$7f
   710  b580 c961               	cmp #'a'
   711  b582 9006               	bcc +
   712  b584 c97b               	cmp #'z'+1
   713  b586 b002               	bcs +
   714  b588 e91f               	sbc #$1f		; (carry clear: - $20)
   715  b58a e8                 +	inx
   716  b58b 9d441a             	sta PATH,x
   717  b58e 98                 	tya
   718  b58f c8                 	iny
   719  b590 c534               	cmp t0
   720  b592 d0e8               	bne -
   721  b594 e002               	cpx #2			; a final / is allowed
   722  b596 9008               	bcc +
   723  b598 bd441a             	lda PATH,x
   724  b59b c92f               	cmp #'/'
   725  b59d d001               	bne +
   726  b59f ca                 	dex
   727  b5a0 8e441a             +	stx PATH
   728                          	; check the names: /NAME/NAME...
   729  b5a3 a201               	ldx #1
   730  b5a5 8a                 .name	txa
   731  b5a6 cd441a             	cmp PATH
   732  b5a9 f002               	beq +
   733  b5ab b031               	bcs .ok
   734  b5ad bd441a             +	lda PATH,x
   735  b5b0 c92f               	cmp #'/'
   736  b5b2 d02d               	bne .bad
   737  b5b4 e8                 	inx
   738  b5b5 a000               	ldy #0
   739  b5b7 8a                 .ch	txa
   740  b5b8 cd441a             	cmp PATH
   741  b5bb f002               	beq +
   742  b5bd b012               	bcs .end
   743  b5bf bd441a             +	lda PATH,x
   744  b5c2 c92f               	cmp #'/'
   745  b5c4 f00b               	beq .end
   746  b5c6 c00f               	cpy #15
   747  b5c8 f017               	beq .bad
   748  b5ca c8                 	iny
   749  b5cb 996011             	sta DPB+name,y
   750  b5ce e8                 	inx
   751  b5cf 80e6               	bra .ch
   752  b5d1 8460               .end	sty name
   753  b5d3 8636               	stx t1
   754  b5d5 2016b5             	jsr goodname
   755  b5d8 9007               	bcc .bad
   756  b5da a636               	ldx t1
   757  b5dc 80c7               	bra .name
   758  b5de c230               .ok	+AXY16
   759  b5e0 60                 	rts
   760  b5e1 c230               .bad	+AXY16
   761  b5e3 a94000             	lda #$40
   762  b5e6 4c07b3             	jmp throw
   763                          
   764                          	!zone nextname
   765                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   766                          	!as			; clear at the end. 8 bit A, X, Y
   767                          	!rs
   768  b5e9 a624               	ldx pos
   769  b5eb 8a                 	txa
   770  b5ec cd441a             	cmp PATH
   771  b5ef f002               	beq +
   772  b5f1 b01f               	bcs .none
   773  b5f3 e8                 +	inx
   774  b5f4 a000               	ldy #0
   775  b5f6 8a                 .l	txa
   776  b5f7 cd441a             	cmp PATH
   777  b5fa f002               	beq +
   778  b5fc b00e               	bcs .end
   779  b5fe bd441a             +	lda PATH,x
   780  b601 c92f               	cmp #'/'
   781  b603 f007               	beq .end
   782  b605 c8                 	iny
   783  b606 996011             	sta DPB+name,y
   784  b609 e8                 	inx
   785  b60a 80ea               	bra .l
   786  b60c 8460               .end	sty name
   787  b60e 8624               	stx pos
   788  b610 38                 	sec
   789  b611 60                 	rts
   790  b612 18                 .none	clc
   791  b613 60                 	rts
   792                          	!al
   793                          	!rl
   794                          
   795                          	!zone nextname16
   796                          nextname16			; nextname from 16 bit code (carry as it says)
   797  b614 e230               	+AXY8
   798  b616 20e9b5             	jsr nextname
   799  b619 c230               	+AXY16
   800  b61b 60                 	rts
   801                          
   802                          	!zone isvolhdr
   803                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   804  b61c 8522               	sta ep
   805  b61e b222               	lda (ep)		; no previous block
   806  b620 d02e               	bne .no
   807  b622 a522               	lda ep
   808  b624 18                 	clc
   809  b625 690400             	adc #4
   810  b628 8522               	sta ep
   811  b62a e220               	+A8
   812  b62c b222               	lda (ep)
   813  b62e 29f0               	and #$f0
   814  b630 c9f0               	cmp #$f0
   815  b632 d01a               	bne .no8
   816  b634 b222               	lda (ep)
   817  b636 290f               	and #$0f
   818  b638 f014               	beq .no8
   819  b63a a01f00             	ldy #$1f
   820  b63d b122               	lda (ep),y
   821  b63f c927               	cmp #$27
   822  b641 d00b               	bne .no8
   823  b643 c8                 	iny
   824  b644 b122               	lda (ep),y
   825  b646 c90d               	cmp #$0d
   826  b648 d004               	bne .no8
   827  b64a c220               	+A16
   828  b64c 38                 	sec
   829  b64d 60                 	rts
   830  b64e c220               .no8	+A16
   831  b650 18                 .no	clc
   832  b651 60                 	rts
   833                          
   834                          	!zone samename
   835                          samename			; Z set if the entry at ep has the counted name name
   836  b652 e230               	+AXY8
   837  b654 b222               	lda (ep)
   838  b656 290f               	and #$0f
   839  b658 c560               	cmp name
   840  b65a d010               	bne .out
   841  b65c aa                 	tax
   842  b65d f00d               	beq .out
   843  b65f a001               	ldy #1
   844  b661 b122               -	lda (ep),y
   845  b663 d96011             	cmp DPB+name,y
   846  b666 d004               	bne .out
   847  b668 c8                 	iny
   848  b669 ca                 	dex
   849  b66a d0f5               	bne -
   850  b66c c230               .out	+AXY16			; (Z kept)
   851  b66e 60                 	rts
   852                          
   853                          	!zone findvol
   854                          findvol				; the device with the volume called name: carry set, A = it
   855  b66f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   856  b671 a53c               -	lda t4
   857  b673 8518               	sta io_dev
   858  b675 a90200             	lda #2
   859  b678 2010b5             	jsr rd_blk_nt
   860  b67b d016               	bne .next
   861  b67d a90013             	lda #BLK
   862  b680 201cb6             	jsr isvolhdr
   863  b683 900e               	bcc .next
   864  b685 a90013             	lda #BLK
   865  b688 a20100             	ldx #1
   866  b68b 2098b3             	jsr setep
   867  b68e 2052b6             	jsr samename
   868  b691 f00b               	beq .found
   869  b693 e63c               .next	inc t4
   870  b695 a53c               	lda t4
   871  b697 c91000             	cmp #16
   872  b69a d0d5               	bne -
   873  b69c 18                 	clc
   874  b69d 60                 	rts
   875  b69e a53c               .found	lda t4
   876  b6a0 38                 	sec
   877  b6a1 60                 	rts
   878                          
   879                          	!zone name2rname
   880                          name2rname
   881  b6a2 a20e00             	ldx #14
   882  b6a5 b560               -	lda name,x
   883  b6a7 9570               	sta rname,x
   884  b6a9 ca                 	dex
   885  b6aa ca                 	dex
   886  b6ab 10f8               	bpl -
   887  b6ad 60                 	rts
   888                          
   889                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   890                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   891                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   892                          ; E_VOLNF ($45). Block errors are thrown
   893                          	!zone dirok
   894                          dirok				; throws E_BADBLK ($5A) unless block A can be in a directory's
   895  b6ae c90200             	cmp #2			; chain: not a boot block, not past the end, not the bitmap
   896  b6b1 9015               	bcc .bad		; (vb_bm, vb_total: volinfo). keeps A
   897  b6b3 c528               	cmp vb_total
   898  b6b5 b011               	bcs .bad
   899  b6b7 48                 	pha
   900  b6b8 201bb8             	jsr nbitmap
   901  b6bb 853e               	sta t5
   902  b6bd a301               	lda 1,s
   903  b6bf 38                 	sec
   904  b6c0 e526               	sbc vb_bm
   905  b6c2 c53e               	cmp t5
   906  b6c4 68                 	pla			; (the carry stays)
   907  b6c5 9001               	bcc .bad
   908  b6c7 60                 	rts
   909  b6c8 a95a00             .bad	lda #$5a
   910  b6cb 4c07b3             	jmp throw
   911                          
   912                          	!zone dirread
   913                          dirread				; read block A of a directory's chain, which comes after block X
   914  b6ce 863c               	stx t4			; (0: the key block), into BLK. Throws E_BADBLK ($5A) for a
   915  b6d0 20aeb6             	jsr dirok		; damaged chain: a block that can't be a directory's, or one
   916  b6d3 20eeb4             	jsr rd_blk		; whose previous pointer isn't X (so a loop is caught at once)
   917  b6d6 ad0013             	lda BLK
   918  b6d9 c53c               	cmp t4
   919  b6db d001               	bne .bad
   920  b6dd 60                 	rts
   921  b6de a95a00             .bad	lda #$5a
   922  b6e1 4c07b3             	jmp throw
   923                          
   924                          	!zone lookup
   925                          lookup
   926  b6e4 642a               	stz r_dev
   927  b6e6 642c               	stz r_isvol
   928  b6e8 642e               	stz r_dirkey
   929  b6ea 6430               	stz r_block
   930  b6ec 6432               	stz r_entno
   931  b6ee e230               	+AXY8
   932  b6f0 a901               	lda #1
   933  b6f2 8524               	sta pos
   934  b6f4 20e9b5             	jsr nextname
   935  b6f7 c230               	+AXY16
   936  b6f9 206fb6             	jsr findvol
   937  b6fc b004               	bcs +
   938  b6fe a94500             	lda #$45
   939  b701 60                 	rts
   940  b702 852a               +	sta r_dev
   941  b704 8518               	sta io_dev
   942  b706 20fcb7             	jsr volinfo		; (vb_bm, vb_total: for the directory chains)
   943  b709 a90200             	lda #2
   944  b70c 852e               	sta r_dirkey
   945  b70e 20a2b6             	jsr name2rname
   946  b711 2014b6             	jsr nextname16
   947  b714 b012               	bcs .loop
   948  b716 e62c               	inc r_isvol
   949  b718 a90013             	lda #BLK
   950  b71b a20100             	ldx #1
   951  b71e 2098b3             	jsr setep
   952  b721 20a7b3             	jsr copyent
   953  b724 a90000             	lda #0
   954  b727 60                 	rts
   955  b728 20a2b6             .loop	jsr name2rname
   956  b72b 64ac               	stz w4			; the previous block
   957  b72d a52e               	lda r_dirkey		; search the directory r_dirkey for name
   958  b72f 85a4               	sta w0			; b
   959  b731 a90200             	lda #2
   960  b734 85a6               	sta w1			; e
   961  b736 64a8               	stz w2			; found
   962  b738 6430               	stz r_block
   963  b73a a5a4               .blk	lda w0
   964  b73c f051               	beq .after
   965  b73e a6ac               	ldx w4
   966  b740 20ceb6             	jsr dirread
   967  b743 a5a6               .ent	lda w1
   968  b745 c90e00             	cmp #14
   969  b748 b035               	bcs .nextblk
   970  b74a a90013             	lda #BLK
   971  b74d a6a6               	ldx w1
   972  b74f 2098b3             	jsr setep
   973  b752 b222               	lda (ep)
   974  b754 29f000             	and #$00f0
   975  b757 d00e               	bne .used
   976  b759 a530               	lda r_block		; a deleted entry: the first free slot
   977  b75b d01e               	bne .cont
   978  b75d a5a4               	lda w0
   979  b75f 8530               	sta r_block
   980  b761 a5a6               	lda w1
   981  b763 8532               	sta r_entno
   982  b765 8014               	bra .cont
   983  b767 2052b6             .used	jsr samename
   984  b76a d00f               	bne .cont
   985  b76c a5a4               	lda w0
   986  b76e 8530               	sta r_block
   987  b770 a5a6               	lda w1
   988  b772 8532               	sta r_entno
   989  b774 20a7b3             	jsr copyent
   990  b777 e6a8               	inc w2
   991  b779 8014               	bra .after
   992  b77b e6a6               .cont	inc w1
   993  b77d 80c4               	bra .ent
   994                          .nextblk
   995  b77f a5a4               	lda w0
   996  b781 85ac               	sta w4
   997  b783 ad0213             	lda BLK+2
   998  b786 85a4               	sta w0
   999  b788 a90100             	lda #1
  1000  b78b 85a6               	sta w1
  1001  b78d 80ab               	bra .blk
  1002  b78f 2014b6             .after	jsr nextname16
  1003  b792 a90000             	lda #0
  1004  b795 2a                 	rol
  1005  b796 85aa               	sta w3			; more
  1006  b798 a5a8               	lda w2
  1007  b79a d00c               	bne .found
  1008  b79c a5aa               	lda w3
  1009  b79e f004               	beq +
  1010  b7a0 a94400             	lda #$44
  1011  b7a3 60                 	rts
  1012  b7a4 a94600             +	lda #$46
  1013  b7a7 60                 	rts
  1014  b7a8 a5aa               .found	lda w3
  1015  b7aa d001               	bne +
  1016  b7ac 60                 	rts			; (A = 0)
  1017  b7ad adcc1a             +	lda ENT			; a file in the middle of the path?
  1018  b7b0 29f000             	and #$00f0
  1019  b7b3 c9d000             	cmp #$00d0
  1020  b7b6 f004               	beq +
  1021  b7b8 a94400             	lda #$44
  1022  b7bb 60                 	rts
  1023  b7bc addd1a             +	lda ENT+$11
  1024  b7bf 852e               	sta r_dirkey
  1025  b7c1 4c28b7             	jmp .loop
  1026                          
  1027                          	!zone isopen
  1028                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
  1029  b7c4 a20000             	ldx #0
  1030  b7c7 bd0019             .l	lda FCBT+F_USED,x
  1031  b7ca 29ff00             	and #$00ff
  1032  b7cd f021               	beq .next
  1033  b7cf bd0119             	lda FCBT+F_DEV,x
  1034  b7d2 29ff00             	and #$00ff
  1035  b7d5 c52a               	cmp r_dev
  1036  b7d7 d017               	bne .next
  1037  b7d9 bd0c19             	lda FCBT+F_DIRBLK,x
  1038  b7dc c530               	cmp r_block
  1039  b7de d010               	bne .next
  1040  b7e0 bd0719             	lda FCBT+F_ENTNO,x
  1041  b7e3 29ff00             	and #$00ff
  1042  b7e6 c532               	cmp r_entno
  1043  b7e8 d006               	bne .next
  1044  b7ea a95000             	lda #$50
  1045  b7ed 4c07b3             	jmp throw
  1046  b7f0 8a                 .next	txa
  1047  b7f1 18                 	clc
  1048  b7f2 692000             	adc #32
  1049  b7f5 aa                 	tax
  1050  b7f6 e00001             	cpx #256
  1051  b7f9 d0cc               	bne .l
  1052  b7fb 60                 	rts
  1053                          
  1054                          ; ---------------------------------------------------------------- the bitmap
  1055                          
  1056                          	!zone volinfo
  1057                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1058  b7fc a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1059  b7ff 2008b5             	jsr rd_vblk
  1060  b802 a90017             	lda #VBLK
  1061  b805 201cb6             	jsr isvolhdr
  1062  b808 b006               	bcs +
  1063  b80a a95200             	lda #$52
  1064  b80d 4c07b3             	jmp throw
  1065  b810 ad2717             +	lda VBLK+4+$23
  1066  b813 8526               	sta vb_bm
  1067  b815 ad2917             	lda VBLK+4+$25
  1068  b818 8528               	sta vb_total
  1069  b81a 60                 	rts
  1070                          
  1071                          	!zone nbitmap
  1072                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1073  b81b a528               	lda vb_total
  1074  b81d 18                 	clc
  1075  b81e 69ff0f             	adc #$0fff
  1076  b821 6a                 	ror
  1077  b822 4a                 	lsr
  1078  b823 4a                 	lsr
  1079  b824 4a                 	lsr
  1080  b825 4a                 	lsr
  1081  b826 4a                 	lsr
  1082  b827 4a                 	lsr
  1083  b828 4a                 	lsr
  1084  b829 4a                 	lsr
  1085  b82a 4a                 	lsr
  1086  b82b 4a                 	lsr
  1087  b82c 4a                 	lsr
  1088  b82d 60                 	rts
  1089                          
  1090                          	!zone alloc
  1091                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1092  b82e 20fcb7             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1093  b831 201bb8             	jsr nbitmap
  1094  b834 853a               	sta t3
  1095  b836 643c               	stz t4			; k: the bitmap block
  1096  b838 a53c               .k	lda t4
  1097  b83a c53a               	cmp t3
  1098  b83c b074               	bcs .full
  1099  b83e 18                 	clc
  1100  b83f 6526               	adc vb_bm
  1101  b841 20f8b4             	jsr rd_blk2
  1102  b844 a00000             	ldy #0
  1103  b847 b90015             .i	lda BLK2,y
  1104  b84a 29ff00             	and #$00ff
  1105  b84d d00a               	bne .found
  1106  b84f c8                 	iny
  1107  b850 c00002             	cpy #512
  1108  b853 d0f2               	bne .i
  1109  b855 e63c               	inc t4
  1110  b857 80df               	bra .k
  1111  b859 a20000             .found	ldx #0			; the first free block in this byte
  1112  b85c e220               	+A8
  1113  b85e 0a                 -	asl
  1114  b85f b003               	bcs +
  1115  b861 e8                 	inx
  1116  b862 80fa               	bra -
  1117  b864 c220               +	+A16
  1118  b866 8636               	stx t1
  1119  b868 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1120  b86a eb                 	xba
  1121  b86b 2900ff             	and #$ff00
  1122  b86e 0a                 	asl
  1123  b86f 0a                 	asl
  1124  b870 0a                 	asl
  1125  b871 0a                 	asl
  1126  b872 8538               	sta t2
  1127  b874 98                 	tya
  1128  b875 0a                 	asl
  1129  b876 0a                 	asl
  1130  b877 0a                 	asl
  1131  b878 18                 	clc
  1132  b879 6538               	adc t2
  1133  b87b 6536               	adc t1
  1134  b87d 8538               	sta t2
  1135  b87f c528               	cmp vb_total
  1136  b881 b035               	bcs .bad		; a free bit past the end: a damaged bitmap
  1137  b883 c90600             	cmp #6			; (or for a boot, volume directory or bitmap block)
  1138  b886 9030               	bcc .bad
  1139  b888 38                 	sec
  1140  b889 e526               	sbc vb_bm
  1141  b88b c53a               	cmp t3
  1142  b88d 9029               	bcc .bad
  1143  b88f e220               	+A8
  1144  b891 bf90b31d           	lda CBL+bitmask,x
  1145  b895 49ff               	eor #$ff
  1146  b897 390015             	and BLK2,y
  1147  b89a 990015             	sta BLK2,y
  1148  b89d c220               	+A16
  1149  b89f a53c               	lda t4
  1150  b8a1 18                 	clc
  1151  b8a2 6526               	adc vb_bm
  1152  b8a4 2000b5             	jsr wr_blk2
  1153  b8a7 2006b4             	jsr zblk2
  1154  b8aa a538               	lda t2
  1155  b8ac 2000b5             	jsr wr_blk2
  1156  b8af a538               	lda t2
  1157  b8b1 60                 	rts
  1158  b8b2 a94800             .full	lda #$48
  1159  b8b5 4c07b3             	jmp throw
  1160  b8b8 a95a00             .bad	lda #$5a
  1161  b8bb 4c07b3             	jmp throw
  1162                          
  1163                          	!zone release
  1164                          release				; free block A of io_dev (0 is ignored: a sparse pointer).
  1165  b8be c90000             	cmp #0			; E_BADBLK ($5A, a damaged volume) for a block past the end, a
  1166  b8c1 d001               	bne +			; boot or volume directory block (0-5) or a bitmap block
  1167  b8c3 60                 	rts
  1168  b8c4 8538               +	sta t2
  1169  b8c6 20fcb7             	jsr volinfo
  1170  b8c9 a538               	lda t2
  1171  b8cb c528               	cmp vb_total
  1172  b8cd b047               	bcs .bad
  1173  b8cf c90600             	cmp #6
  1174  b8d2 9042               	bcc .bad
  1175  b8d4 201bb8             	jsr nbitmap
  1176  b8d7 853a               	sta t3
  1177  b8d9 a538               	lda t2
  1178  b8db 38                 	sec
  1179  b8dc e526               	sbc vb_bm
  1180  b8de c53a               	cmp t3
  1181  b8e0 9034               	bcc .bad
  1182  b8e2 a538               	lda t2
  1183  b8e4 eb                 	xba
  1184  b8e5 29ff00             	and #$00ff
  1185  b8e8 4a                 	lsr
  1186  b8e9 4a                 	lsr
  1187  b8ea 4a                 	lsr
  1188  b8eb 4a                 	lsr
  1189  b8ec 18                 	clc
  1190  b8ed 6526               	adc vb_bm
  1191  b8ef 853a               	sta t3
  1192  b8f1 20f8b4             	jsr rd_blk2
  1193  b8f4 a538               	lda t2
  1194  b8f6 29ff0f             	and #$0fff
  1195  b8f9 4a                 	lsr
  1196  b8fa 4a                 	lsr
  1197  b8fb 4a                 	lsr
  1198  b8fc a8                 	tay
  1199  b8fd a538               	lda t2
  1200  b8ff 290700             	and #$0007
  1201  b902 aa                 	tax
  1202  b903 e220               	+A8
  1203  b905 bf90b31d           	lda CBL+bitmask,x
  1204  b909 190015             	ora BLK2,y
  1205  b90c 990015             	sta BLK2,y
  1206  b90f c220               	+A16
  1207  b911 a53a               	lda t3
  1208  b913 4c00b5             	jmp wr_blk2
  1209  b916 a95a00             .bad	lda #$5a
  1210  b919 4c07b3             	jmp throw
  1211                          
  1212                          	!zone freecount
  1213                          freecount			; A = the number of free blocks on io_dev
  1214  b91c 20fcb7             	jsr volinfo
  1215  b91f 6436               	stz t1			; n
  1216  b921 a528               	lda vb_total
  1217  b923 853c               	sta t4			; the blocks left to look at
  1218  b925 f058               	beq .done
  1219  b927 643a               	stz t3			; k
  1220  b929 a53a               .k	lda t3
  1221  b92b 18                 	clc
  1222  b92c 6526               	adc vb_bm
  1223  b92e 20f8b4             	jsr rd_blk2
  1224  b931 a00000             	ldy #0
  1225  b934 b90015             .byte	lda BLK2,y
  1226  b937 29ff00             	and #$00ff
  1227  b93a 8538               	sta t2
  1228  b93c a53c               	lda t4			; a whole byte?
  1229  b93e c90800             	cmp #8
  1230  b941 901d               	bcc .bits
  1231  b943 a538               	lda t2
  1232  b945 f00d               	beq .none
  1233  b947 c9ff00             	cmp #$00ff
  1234  b94a d014               	bne .bits
  1235  b94c a536               	lda t1
  1236  b94e 18                 	clc
  1237  b94f 690800             	adc #8
  1238  b952 8536               	sta t1
  1239  b954 a53c               .none	lda t4
  1240  b956 38                 	sec
  1241  b957 e90800             	sbc #8
  1242  b95a 853c               	sta t4
  1243  b95c f021               	beq .done
  1244  b95e 8015               	bra .nextbyte
  1245  b960 a20800             .bits	ldx #8
  1246  b963 0638               .bit	asl t2
  1247  b965 a538               	lda t2
  1248  b967 890001             	bit #$0100
  1249  b96a f002               	beq +
  1250  b96c e636               	inc t1
  1251  b96e c63c               +	dec t4
  1252  b970 f00d               	beq .done
  1253  b972 ca                 	dex
  1254  b973 d0ee               	bne .bit
  1255                          .nextbyte
  1256  b975 c8                 	iny
  1257  b976 c00002             	cpy #512
  1258  b979 d0b9               	bne .byte
  1259  b97b e63a               	inc t3
  1260  b97d 80aa               	bra .k
  1261  b97f a536               .done	lda t1
  1262  b981 60                 	rts
  1263                          
  1264                          ; ---------------------------------------------------------------- directories
  1265                          
  1266                          	!zone dircount
  1267                          dircount			; the file count in the header of directory A (key block) += X
  1268  b982 85ae               	sta w5			; (reads the key block into BLK)
  1269  b984 86b0               	stx w6
  1270  b986 20eeb4             	jsr rd_blk
  1271  b989 ad2513             	lda BLK+4+$21
  1272  b98c 18                 	clc
  1273  b98d 65b0               	adc w6
  1274  b98f 8d2513             	sta BLK+4+$21
  1275  b992 a5ae               	lda w5
  1276  b994 4cf3b4             	jmp wr_blk
  1277                          
  1278                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1279                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1280                          	!zone freeslot
  1281                          freeslot
  1282  b997 a530               	lda r_block
  1283  b999 f001               	beq +
  1284  b99b 60                 	rts
  1285  b99c a52e               +	lda r_dirkey
  1286  b99e c90200             	cmp #2
  1287  b9a1 d006               	bne +
  1288  b9a3 a94900             	lda #$49
  1289  b9a6 4c07b3             	jmp throw
  1290  b9a9 85a4               +	sta w0			; its last block
  1291  b9ab 20fcb7             	jsr volinfo
  1292  b9ae 64ac               	stz w4			; (the previous one)
  1293  b9b0 a5a4               -	lda w0
  1294  b9b2 a6ac               	ldx w4
  1295  b9b4 20ceb6             	jsr dirread
  1296  b9b7 ad0213             	lda BLK+2
  1297  b9ba f008               	beq +
  1298  b9bc a6a4               	ldx w0
  1299  b9be 86ac               	stx w4
  1300  b9c0 85a4               	sta w0
  1301  b9c2 80ec               	bra -
  1302  b9c4 202eb8             +	jsr alloc
  1303  b9c7 85a6               	sta w1			; nb
  1304  b9c9 a5a4               	lda w0
  1305  b9cb 20eeb4             	jsr rd_blk
  1306  b9ce a5a6               	lda w1
  1307  b9d0 8d0213             	sta BLK+2
  1308  b9d3 a5a4               	lda w0
  1309  b9d5 20f3b4             	jsr wr_blk
  1310  b9d8 20fbb3             	jsr zblk
  1311  b9db a5a4               	lda w0
  1312  b9dd 8d0013             	sta BLK
  1313  b9e0 a5a6               	lda w1
  1314  b9e2 20f3b4             	jsr wr_blk
  1315  b9e5 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1316  b9e7 20eeb4             	jsr rd_blk		; where)
  1317  b9ea ad2713             	lda BLK+4+$23
  1318  b9ed 85a8               	sta w2			; pblock
  1319  b9ef ad2913             	lda BLK+4+$25
  1320  b9f2 29ff00             	and #$00ff
  1321  b9f5 85aa               	sta w3			; pent
  1322  b9f7 a5a8               	lda w2			; (where the header says its entry is: damaged if that
  1323  b9f9 20aeb6             	jsr dirok		; can't be)
  1324  b9fc a5aa               	lda w3
  1325  b9fe f034               	beq .bad
  1326  ba00 c90e00             	cmp #14
  1327  ba03 b02f               	bcs .bad
  1328  ba05 a5a8               	lda w2
  1329  ba07 20eeb4             	jsr rd_blk
  1330  ba0a a90013             	lda #BLK
  1331  ba0d a6aa               	ldx w3
  1332  ba0f 2098b3             	jsr setep
  1333  ba12 a01300             	ldy #$13
  1334  ba15 b122               	lda (ep),y
  1335  ba17 1a                 	inc
  1336  ba18 9122               	sta (ep),y
  1337  ba1a a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1338  ba1d b122               	lda (ep),y
  1339  ba1f 18                 	clc
  1340  ba20 690200             	adc #2
  1341  ba23 9122               	sta (ep),y
  1342  ba25 a5a8               	lda w2
  1343  ba27 20f3b4             	jsr wr_blk
  1344  ba2a a5a6               	lda w1
  1345  ba2c 8530               	sta r_block
  1346  ba2e a90100             	lda #1
  1347  ba31 8532               	sta r_entno
  1348  ba33 60                 	rts
  1349  ba34 a95a00             .bad	lda #$5a
  1350  ba37 4c07b3             	jmp throw
  1351                          
  1352                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1353                          
  1354                          	!zone c_create
  1355                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1356  ba3a a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1357  ba3d a21000             	ldx #pp
  1358  ba40 2068b3             	jsr getptr
  1359  ba43 2045b5             	jsr fullpath
  1360  ba46 20e4b6             	jsr lookup
  1361  ba49 d004               	bne +
  1362  ba4b a94700             	lda #$47		; (the volume itself too)
  1363  ba4e 60                 	rts
  1364  ba4f c94600             +	cmp #$46
  1365  ba52 f001               	beq +
  1366  ba54 60                 	rts
  1367  ba55 a00800             +	ldy #8
  1368  ba58 b70c               	lda [parm],y
  1369  ba5a 29ff00             	and #$00ff
  1370  ba5d 85b8               	sta v0			; storage type
  1371  ba5f c90100             	cmp #$01
  1372  ba62 f009               	beq +
  1373  ba64 c90d00             	cmp #$0d
  1374  ba67 f004               	beq +
  1375  ba69 a94b00             	lda #$4b
  1376  ba6c 60                 	rts
  1377  ba6d 2097b9             +	jsr freeslot
  1378  ba70 202eb8             	jsr alloc
  1379  ba73 85ba               	sta v1			; key
  1380  ba75 a00900             	ldy #9
  1381  ba78 b70c               	lda [parm],y
  1382  ba7a f00b               	beq .now
  1383  ba7c 85a0               	sta when
  1384  ba7e a00b00             	ldy #11
  1385  ba81 b70c               	lda [parm],y
  1386  ba83 85a2               	sta when+2
  1387  ba85 8003               	bra +
  1388  ba87 2038b4             .now	jsr stamp
  1389  ba8a a5b8               +	lda v0
  1390  ba8c c90d00             	cmp #$0d
  1391  ba8f d052               	bne .entry
  1392  ba91 20fbb3             	jsr zblk		; the new directory's key block: its header
  1393  ba94 a90013             	lda #BLK
  1394  ba97 a20100             	ldx #1
  1395  ba9a 2098b3             	jsr setep
  1396  ba9d a01800             	ldy #$18
  1397  baa0 20f0b3             	jsr putwhen
  1398  baa3 a530               	lda r_block
  1399  baa5 a02300             	ldy #$23
  1400  baa8 9122               	sta (ep),y
  1401  baaa e220               	+A8
  1402  baac a570               	lda rname
  1403  baae 09e0               	ora #$e0
  1404  bab0 9222               	sta (ep)
  1405  bab2 a01000             	ldy #$10
  1406  bab5 a975               	lda #$75
  1407  bab7 9122               	sta (ep),y
  1408  bab9 a01e00             	ldy #$1e
  1409  babc a9c3               	lda #$c3
  1410  babe 9122               	sta (ep),y
  1411  bac0 c8                 	iny
  1412  bac1 a927               	lda #$27
  1413  bac3 9122               	sta (ep),y
  1414  bac5 c8                 	iny
  1415  bac6 a90d               	lda #$0d
  1416  bac8 9122               	sta (ep),y
  1417  baca a02500             	ldy #$25
  1418  bacd a532               	lda r_entno
  1419  bacf 9122               	sta (ep),y
  1420  bad1 c8                 	iny
  1421  bad2 a927               	lda #$27
  1422  bad4 9122               	sta (ep),y
  1423  bad6 c220               	+A16
  1424  bad8 a27000             	ldx #rname
  1425  badb 20d8b3             	jsr putname
  1426  bade a5ba               	lda v1
  1427  bae0 20f3b4             	jsr wr_blk
  1428  bae3 a530               .entry	lda r_block		; the entry
  1429  bae5 20eeb4             	jsr rd_blk
  1430  bae8 a90013             	lda #BLK
  1431  baeb a632               	ldx r_entno
  1432  baed 2098b3             	jsr setep
  1433  baf0 20bab3             	jsr zent
  1434  baf3 a27000             	ldx #rname
  1435  baf6 20d8b3             	jsr putname
  1436  baf9 e220               	+A8
  1437  bafb a5b8               	lda v0
  1438  bafd 0a                 	asl
  1439  bafe 0a                 	asl
  1440  baff 0a                 	asl
  1441  bb00 0a                 	asl
  1442  bb01 0570               	ora rname
  1443  bb03 9222               	sta (ep)
  1444  bb05 a90f               	lda #$0f
  1445  bb07 a6b8               	ldx v0
  1446  bb09 e00d00             	cpx #$0d
  1447  bb0c f005               	beq +
  1448  bb0e a00500             	ldy #5
  1449  bb11 b70c               	lda [parm],y
  1450  bb13 a01000             +	ldy #$10
  1451  bb16 9122               	sta (ep),y
  1452  bb18 a00400             	ldy #4
  1453  bb1b b70c               	lda [parm],y
  1454  bb1d a01e00             	ldy #$1e
  1455  bb20 9122               	sta (ep),y
  1456  bb22 c220               	+A16
  1457  bb24 a5ba               	lda v1
  1458  bb26 a01100             	ldy #$11
  1459  bb29 9122               	sta (ep),y
  1460  bb2b a90100             	lda #1
  1461  bb2e a01300             	ldy #$13
  1462  bb31 9122               	sta (ep),y
  1463  bb33 a90000             	lda #0
  1464  bb36 a6b8               	ldx v0
  1465  bb38 e00d00             	cpx #$0d
  1466  bb3b d003               	bne +
  1467  bb3d a90002             	lda #$0200
  1468  bb40 a01500             +	ldy #$15
  1469  bb43 9122               	sta (ep),y
  1470  bb45 a01800             	ldy #$18
  1471  bb48 20f0b3             	jsr putwhen
  1472  bb4b a00600             	ldy #6
  1473  bb4e b70c               	lda [parm],y
  1474  bb50 a01f00             	ldy #$1f
  1475  bb53 9122               	sta (ep),y
  1476  bb55 a02100             	ldy #$21
  1477  bb58 20f0b3             	jsr putwhen
  1478  bb5b a52e               	lda r_dirkey
  1479  bb5d a02500             	ldy #$25
  1480  bb60 9122               	sta (ep),y
  1481  bb62 a530               	lda r_block
  1482  bb64 20f3b4             	jsr wr_blk
  1483  bb67 a52e               	lda r_dirkey
  1484  bb69 a20100             	ldx #1
  1485  bb6c 2082b9             	jsr dircount
  1486  bb6f a90000             	lda #0
  1487  bb72 60                 	rts
  1488                          
  1489                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1490                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1491                          	!zone freefile
  1492                          freefile
  1493  bb73 20fcb7             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  1494  bb76 addd1a             	lda ENT+$11
  1495  bb79 85a4               	sta w0			; key
  1496  bb7b adcc1a             	lda ENT
  1497  bb7e 29f000             	and #$00f0
  1498  bb81 c9d000             	cmp #$00d0
  1499  bb84 d01e               	bne .notdir
  1500  bb86 64a8               	stz w2			; (the previous block)
  1501  bb88 a5a4               .dir	lda w0
  1502  bb8a d001               	bne +
  1503  bb8c 60                 	rts
  1504  bb8d a6a8               +	ldx w2
  1505  bb8f 20ceb6             	jsr dirread
  1506  bb92 ad0213             	lda BLK+2
  1507  bb95 85a6               	sta w1
  1508  bb97 a5a4               	lda w0
  1509  bb99 85a8               	sta w2
  1510  bb9b 20beb8             	jsr release
  1511  bb9e a5a6               	lda w1
  1512  bba0 85a4               	sta w0
  1513  bba2 80e4               	bra .dir
  1514  bba4 c91000             .notdir	cmp #$0010
  1515  bba7 d005               	bne +
  1516  bba9 a5a4               	lda w0
  1517  bbab 4cbeb8             	jmp release
  1518  bbae 85a8               +	sta w2			; storage type << 4
  1519  bbb0 a5a4               	lda w0
  1520  bbb2 c528               	cmp vb_total
  1521  bbb4 b06e               	bcs .bad
  1522  bbb6 64aa               	stz w3			; i
  1523  bbb8 a5a4               .i	lda w0
  1524  bbba 85ac               	sta w4			; ib (a sapling: the key)
  1525  bbbc a5a8               	lda w2
  1526  bbbe c93000             	cmp #$0030
  1527  bbc1 d020               	bne .have
  1528  bbc3 a5a4               	lda w0			; a tree: from the master index
  1529  bbc5 20eeb4             	jsr rd_blk
  1530  bbc8 a6aa               	ldx w3
  1531  bbca bd0013             	lda BLK,x
  1532  bbcd 29ff00             	and #$00ff
  1533  bbd0 85ac               	sta w4
  1534  bbd2 bd0014             	lda BLK+256,x
  1535  bbd5 29ff00             	and #$00ff
  1536  bbd8 eb                 	xba
  1537  bbd9 05ac               	ora w4
  1538  bbdb 85ac               	sta w4
  1539  bbdd f02f               	beq .nexti
  1540  bbdf c528               	cmp vb_total
  1541  bbe1 b041               	bcs .bad
  1542  bbe3 a5ac               .have	lda w4
  1543  bbe5 20eeb4             	jsr rd_blk
  1544  bbe8 64ae               	stz w5			; j
  1545  bbea a6ae               .j	ldx w5
  1546  bbec bd0013             	lda BLK,x
  1547  bbef 29ff00             	and #$00ff
  1548  bbf2 85b0               	sta w6
  1549  bbf4 bd0014             	lda BLK+256,x
  1550  bbf7 29ff00             	and #$00ff
  1551  bbfa eb                 	xba
  1552  bbfb 05b0               	ora w6
  1553  bbfd 20beb8             	jsr release
  1554  bc00 e6ae               	inc w5
  1555  bc02 a5ae               	lda w5
  1556  bc04 c90001             	cmp #256
  1557  bc07 d0e1               	bne .j
  1558  bc09 a5ac               	lda w4
  1559  bc0b 20beb8             	jsr release
  1560  bc0e a5a8               .nexti	lda w2
  1561  bc10 c93000             	cmp #$0030
  1562  bc13 d00e               	bne .ret
  1563  bc15 e6aa               	inc w3
  1564  bc17 a5aa               	lda w3
  1565  bc19 c98000             	cmp #128
  1566  bc1c d09a               	bne .i
  1567  bc1e a5a4               	lda w0
  1568  bc20 4cbeb8             	jmp release
  1569  bc23 60                 .ret	rts
  1570  bc24 a95a00             .bad	lda #$5a
  1571  bc27 4c07b3             	jmp throw
  1572                          
  1573                          	!zone c_destroy
  1574                          c_destroy			; $C1: +1 pathname
  1575  bc2a a00100             	ldy #1
  1576  bc2d a21000             	ldx #pp
  1577  bc30 2068b3             	jsr getptr
  1578  bc33 2045b5             	jsr fullpath
  1579  bc36 20e4b6             	jsr lookup
  1580  bc39 f001               	beq +
  1581  bc3b 60                 	rts
  1582  bc3c a52c               +	lda r_isvol
  1583  bc3e d021               	bne .acc
  1584  bc40 adea1a             	lda ENT+$1e
  1585  bc43 298000             	and #$0080
  1586  bc46 f019               	beq .acc
  1587  bc48 20c4b7             	jsr isopen
  1588  bc4b adcc1a             	lda ENT
  1589  bc4e 29f000             	and #$00f0
  1590  bc51 c9d000             	cmp #$00d0
  1591  bc54 d00f               	bne .file
  1592  bc56 addd1a             	lda ENT+$11
  1593  bc59 20eeb4             	jsr rd_blk
  1594  bc5c ad2513             	lda BLK+4+$21
  1595  bc5f f012               	beq .free
  1596  bc61 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1597  bc64 60                 	rts
  1598  bc65 c91000             .file	cmp #$0010
  1599  bc68 9005               	bcc .bst
  1600  bc6a c94000             	cmp #$0040
  1601  bc6d 9004               	bcc .free
  1602  bc6f a94b00             .bst	lda #$4b
  1603  bc72 60                 	rts
  1604  bc73 2073bb             .free	jsr freefile
  1605  bc76 a530               	lda r_block
  1606  bc78 20eeb4             	jsr rd_blk
  1607  bc7b a90013             	lda #BLK
  1608  bc7e a632               	ldx r_entno
  1609  bc80 2098b3             	jsr setep
  1610  bc83 e220               	+A8
  1611  bc85 a900               	lda #0
  1612  bc87 9222               	sta (ep)
  1613  bc89 c220               	+A16
  1614  bc8b a530               	lda r_block
  1615  bc8d 20f3b4             	jsr wr_blk
  1616  bc90 a52e               	lda r_dirkey
  1617  bc92 a2ffff             	ldx #$ffff
  1618  bc95 2082b9             	jsr dircount
  1619  bc98 a90000             	lda #0
  1620  bc9b 60                 	rts
  1621                          
  1622                          	!zone c_rename
  1623                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1624  bc9c a00100             	ldy #1
  1625  bc9f a21000             	ldx #pp
  1626  bca2 2068b3             	jsr getptr
  1627  bca5 2045b5             	jsr fullpath
  1628  bca8 a24000             	ldx #64			; OLD = PATH
  1629  bcab bd441a             -	lda PATH,x
  1630  bcae 9d881a             	sta OLD,x
  1631  bcb1 ca                 	dex
  1632  bcb2 ca                 	dex
  1633  bcb3 10f6               	bpl -
  1634  bcb5 a00400             	ldy #4
  1635  bcb8 a21000             	ldx #pp
  1636  bcbb 2068b3             	jsr getptr
  1637  bcbe 2045b5             	jsr fullpath
  1638  bcc1 64b8               	stz v0
  1639  bcc3 64ba               	stz v1
  1640  bcc5 e230               	+AXY8			; the same directory: everything up to the last / must match
  1641  bcc7 ae881a             	ldx OLD
  1642  bcca bd881a             -	lda OLD,x
  1643  bccd c92f               	cmp #'/'
  1644  bccf f003               	beq +
  1645  bcd1 ca                 	dex
  1646  bcd2 80f6               	bra -
  1647  bcd4 86b8               +	stx v0			; lo
  1648  bcd6 ae441a             	ldx PATH
  1649  bcd9 bd441a             -	lda PATH,x
  1650  bcdc c92f               	cmp #'/'
  1651  bcde f003               	beq +
  1652  bce0 ca                 	dex
  1653  bce1 80f6               	bra -
  1654  bce3 86ba               +	stx v1			; ln
  1655  bce5 e4b8               	cpx v0
  1656  bce7 d028               	bne .bad8
  1657  bce9 bd881a             -	lda OLD,x
  1658  bcec dd441a             	cmp PATH,x
  1659  bcef d020               	bne .bad8
  1660  bcf1 ca                 	dex
  1661  bcf2 d0f5               	bne -
  1662  bcf4 c230               	+AXY16
  1663  bcf6 20e4b6             	jsr lookup
  1664  bcf9 d004               	bne +
  1665  bcfb a94700             	lda #$47
  1666  bcfe 60                 	rts
  1667  bcff c94600             +	cmp #$46
  1668  bd02 f013               	beq .ok
  1669  bd04 c94500             	cmp #$45
  1670  bd07 d007               	bne .ret
  1671  bd09 a6b8               	ldx v0
  1672  bd0b e00100             	cpx #1
  1673  bd0e f007               	beq .ok
  1674  bd10 60                 .ret	rts
  1675  bd11 c230               .bad8	+AXY16
  1676  bd13 a94000             	lda #$40
  1677  bd16 60                 	rts
  1678  bd17 e230               .ok	+AXY8			; newname = what's after the last /
  1679  bd19 a6ba               	ldx v1
  1680  bd1b a000               	ldy #0
  1681  bd1d ec441a             -	cpx PATH
  1682  bd20 f00a               	beq +
  1683  bd22 e8                 	inx
  1684  bd23 c8                 	iny
  1685  bd24 bd441a             	lda PATH,x
  1686  bd27 998011             	sta DPB+newname,y
  1687  bd2a 80f1               	bra -
  1688  bd2c 8480               +	sty newname
  1689  bd2e c230               	+AXY16
  1690  bd30 a24000             	ldx #64			; PATH = OLD
  1691  bd33 bd881a             -	lda OLD,x
  1692  bd36 9d441a             	sta PATH,x
  1693  bd39 ca                 	dex
  1694  bd3a ca                 	dex
  1695  bd3b 10f6               	bpl -
  1696  bd3d 20e4b6             	jsr lookup
  1697  bd40 f001               	beq +
  1698  bd42 60                 	rts
  1699  bd43 a52c               +	lda r_isvol
  1700  bd45 d003               	bne +
  1701  bd47 4c10be             	jmp .file
  1702  bd4a 64bc               +	stz v2			; the volume's name. If the prefix is on this volume, it gets
  1703  bd4c ad881a             	lda OLD			; the new name ($40 if that would make it too long): v2 = its
  1704  bd4f 29ff00             	and #$00ff		; new length (0: not on it)
  1705  bd52 3a                 	dec
  1706  bd53 85be               	sta v3			; on: the old name's length
  1707  bd55 1a                 	inc
  1708  bd56 1a                 	inc
  1709  bd57 85c0               	sta v4
  1710  bd59 ad001a             	lda PREFIX
  1711  bd5c 29ff00             	and #$00ff
  1712  bd5f c5c0               	cmp v4
  1713  bd61 903a               	bcc .np			; shorter than "/NAME/"
  1714  bd63 e230               	+AXY8
  1715  bd65 a201               	ldx #1
  1716  bd67 bd001a             -	lda PREFIX,x		; "/NAME"
  1717  bd6a dd881a             	cmp OLD,x
  1718  bd6d d02c               	bne .np8
  1719  bd6f e8                 	inx
  1720  bd70 e4c0               	cpx v4
  1721  bd72 d0f3               	bne -
  1722  bd74 bd001a             	lda PREFIX,x
  1723  bd77 c92f               	cmp #'/'
  1724  bd79 d020               	bne .np8
  1725  bd7b c230               	+AXY16
  1726  bd7d ad001a             	lda PREFIX
  1727  bd80 29ff00             	and #$00ff
  1728  bd83 38                 	sec
  1729  bd84 e5be               	sbc v3
  1730  bd86 85bc               	sta v2
  1731  bd88 a580               	lda newname
  1732  bd8a 29ff00             	and #$00ff
  1733  bd8d 18                 	clc
  1734  bd8e 65bc               	adc v2
  1735  bd90 85bc               	sta v2
  1736  bd92 c94100             	cmp #65
  1737  bd95 9006               	bcc .np
  1738  bd97 a94000             	lda #$40
  1739  bd9a 60                 	rts
  1740  bd9b c230               .np8	+AXY16
  1741  bd9d a90200             .np	lda #2
  1742  bda0 20eeb4             	jsr rd_blk
  1743  bda3 a90013             	lda #BLK
  1744  bda6 a20100             	ldx #1
  1745  bda9 2098b3             	jsr setep
  1746  bdac 20c9b3             	jsr clrname
  1747  bdaf e220               	+A8
  1748  bdb1 a580               	lda newname
  1749  bdb3 09f0               	ora #$f0
  1750  bdb5 9222               	sta (ep)
  1751  bdb7 c220               	+A16
  1752  bdb9 a28000             	ldx #newname
  1753  bdbc 20d8b3             	jsr putname
  1754  bdbf a90200             	lda #2
  1755  bdc2 20f3b4             	jsr wr_blk
  1756  bdc5 a5bc               	lda v2
  1757  bdc7 f043               	beq .vx
  1758  bdc9 e230               	+AXY8			; the prefix: "/" new name, then what followed the old name
  1759  bdcb ad001a             	lda PREFIX		; (by way of BLK)
  1760  bdce 38                 	sec
  1761  bdcf e5be               	sbc v3
  1762  bdd1 3a                 	dec
  1763  bdd2 85c0               	sta v4			; its length
  1764  bdd4 a6be               	ldx v3
  1765  bdd6 a000               	ldy #0
  1766  bdd8 c4c0               -	cpy v4
  1767  bdda f00a               	beq +
  1768  bddc bd021a             	lda PREFIX+2,x
  1769  bddf 990013             	sta BLK,y
  1770  bde2 e8                 	inx
  1771  bde3 c8                 	iny
  1772  bde4 80f2               	bra -
  1773  bde6 a200               +	ldx #0
  1774  bde8 e480               -	cpx newname
  1775  bdea f009               	beq +
  1776  bdec bd8111             	lda DPB+newname+1,x
  1777  bdef 9d021a             	sta PREFIX+2,x
  1778  bdf2 e8                 	inx
  1779  bdf3 80f3               	bra -
  1780  bdf5 a000               +	ldy #0
  1781  bdf7 c4c0               -	cpy v4
  1782  bdf9 f00a               	beq +
  1783  bdfb b90013             	lda BLK,y
  1784  bdfe 9d021a             	sta PREFIX+2,x
  1785  be01 e8                 	inx
  1786  be02 c8                 	iny
  1787  be03 80f2               	bra -
  1788  be05 a5bc               +	lda v2
  1789  be07 8d001a             	sta PREFIX
  1790  be0a c230               	+AXY16
  1791  be0c a90000             .vx	lda #0
  1792  be0f 60                 	rts
  1793  be10 adea1a             .file	lda ENT+$1e
  1794  be13 294000             	and #$0040
  1795  be16 d004               	bne +
  1796  be18 a94e00             	lda #$4e
  1797  be1b 60                 	rts
  1798  be1c 20c4b7             +	jsr isopen
  1799  be1f a530               	lda r_block
  1800  be21 20eeb4             	jsr rd_blk
  1801  be24 a90013             	lda #BLK
  1802  be27 a632               	ldx r_entno
  1803  be29 2098b3             	jsr setep
  1804  be2c 20c9b3             	jsr clrname
  1805  be2f e220               	+A8
  1806  be31 b222               	lda (ep)
  1807  be33 29f0               	and #$f0
  1808  be35 0580               	ora newname
  1809  be37 9222               	sta (ep)
  1810  be39 c220               	+A16
  1811  be3b a28000             	ldx #newname
  1812  be3e 20d8b3             	jsr putname
  1813  be41 a530               	lda r_block
  1814  be43 20f3b4             	jsr wr_blk
  1815  be46 adcc1a             	lda ENT
  1816  be49 29f000             	and #$00f0
  1817  be4c c9d000             	cmp #$00d0
  1818  be4f d029               	bne .done
  1819  be51 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1820  be54 85bc               	sta v2
  1821  be56 20eeb4             	jsr rd_blk
  1822  be59 a90013             	lda #BLK
  1823  be5c a20100             	ldx #1
  1824  be5f 2098b3             	jsr setep
  1825  be62 20c9b3             	jsr clrname
  1826  be65 e220               	+A8
  1827  be67 a580               	lda newname
  1828  be69 09e0               	ora #$e0
  1829  be6b 9222               	sta (ep)
  1830  be6d c220               	+A16
  1831  be6f a28000             	ldx #newname
  1832  be72 20d8b3             	jsr putname
  1833  be75 a5bc               	lda v2
  1834  be77 20f3b4             	jsr wr_blk
  1835  be7a a90000             .done	lda #0
  1836  be7d 60                 	rts
  1837                          
  1838                          ; ---------------------------------------------------------------- file info
  1839                          
  1840                          	!zone c_getinfo
  1841                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1842  be7e a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1843  be81 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1844  be84 2068b3             	jsr getptr
  1845  be87 2045b5             	jsr fullpath
  1846  be8a 20e4b6             	jsr lookup
  1847  be8d f001               	beq +
  1848  be8f 60                 	rts
  1849  be90 a20e00             +	ldx #14
  1850  be93 7490               -	stz info,x
  1851  be95 ca                 	dex
  1852  be96 ca                 	dex
  1853  be97 10fa               	bpl -
  1854  be99 e220               	+A8
  1855  be9b adea1a             	lda ENT+$1e
  1856  be9e 8590               	sta info+0
  1857  bea0 adcc1a             	lda ENT
  1858  bea3 4a                 	lsr
  1859  bea4 4a                 	lsr
  1860  bea5 4a                 	lsr
  1861  bea6 4a                 	lsr
  1862  bea7 8594               	sta info+4
  1863  bea9 c220               	+A16
  1864  beab ade41a             	lda ENT+$18
  1865  beae 859b               	sta info+11
  1866  beb0 ade61a             	lda ENT+$1a
  1867  beb3 859d               	sta info+13
  1868  beb5 a52c               	lda r_isvol
  1869  beb7 f019               	beq .file
  1870  beb9 201cb9             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1871  bebc 85b8               	sta v0
  1872  bebe adf11a             	lda ENT+$25
  1873  bec1 8592               	sta info+2
  1874  bec3 38                 	sec
  1875  bec4 e5b8               	sbc v0
  1876  bec6 8595               	sta info+5
  1877  bec8 e220               	+A8
  1878  beca a90f               	lda #$0f
  1879  becc 8591               	sta info+1
  1880  bece c220               	+A16
  1881  bed0 801d               	bra .out
  1882  bed2 e220               .file	+A8
  1883  bed4 addc1a             	lda ENT+$10
  1884  bed7 8591               	sta info+1
  1885  bed9 c220               	+A16
  1886  bedb adeb1a             	lda ENT+$1f
  1887  bede 8592               	sta info+2
  1888  bee0 addf1a             	lda ENT+$13
  1889  bee3 8595               	sta info+5
  1890  bee5 aded1a             	lda ENT+$21
  1891  bee8 8597               	sta info+7
  1892  beea adef1a             	lda ENT+$23
  1893  beed 8599               	sta info+9
  1894  beef e220               .out	+A8
  1895  bef1 a20000             	ldx #0
  1896  bef4 a00400             	ldy #4
  1897  bef7 b590               -	lda info,x
  1898  bef9 970c               	sta [parm],y
  1899  befb e8                 	inx
  1900  befc c8                 	iny
  1901  befd c01300             	cpy #19
  1902  bf00 d0f5               	bne -
  1903  bf02 c220               	+A16
  1904  bf04 a90000             	lda #0
  1905  bf07 60                 	rts
  1906                          
  1907                          	!zone c_setinfo
  1908                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1909  bf08 a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1910  bf0b a21000             	ldx #pp
  1911  bf0e 2068b3             	jsr getptr
  1912  bf11 2045b5             	jsr fullpath
  1913  bf14 20e4b6             	jsr lookup
  1914  bf17 f001               	beq +
  1915  bf19 60                 	rts
  1916  bf1a a52c               +	lda r_isvol
  1917  bf1c f01c               	beq .file
  1918  bf1e a90200             	lda #2
  1919  bf21 20eeb4             	jsr rd_blk
  1920  bf24 e220               	+A8
  1921  bf26 a00400             	ldy #4
  1922  bf29 b70c               	lda [parm],y
  1923  bf2b 8d2213             	sta BLK+4+$1e
  1924  bf2e c220               	+A16
  1925  bf30 a90200             	lda #2
  1926  bf33 20f3b4             	jsr wr_blk
  1927  bf36 a90000             	lda #0
  1928  bf39 60                 	rts
  1929  bf3a a530               .file	lda r_block
  1930  bf3c 20eeb4             	jsr rd_blk
  1931  bf3f a90013             	lda #BLK
  1932  bf42 a632               	ldx r_entno
  1933  bf44 2098b3             	jsr setep
  1934  bf47 e220               	+A8
  1935  bf49 a00400             	ldy #4
  1936  bf4c b70c               	lda [parm],y
  1937  bf4e a01e00             	ldy #$1e
  1938  bf51 9122               	sta (ep),y
  1939  bf53 a00500             	ldy #5
  1940  bf56 b70c               	lda [parm],y
  1941  bf58 a01000             	ldy #$10
  1942  bf5b 9122               	sta (ep),y
  1943  bf5d c220               	+A16
  1944  bf5f a00600             	ldy #6
  1945  bf62 b70c               	lda [parm],y
  1946  bf64 a01f00             	ldy #$1f
  1947  bf67 9122               	sta (ep),y
  1948  bf69 a00b00             	ldy #11
  1949  bf6c b70c               	lda [parm],y
  1950  bf6e f00b               	beq .now
  1951  bf70 85a0               	sta when
  1952  bf72 a00d00             	ldy #13
  1953  bf75 b70c               	lda [parm],y
  1954  bf77 85a2               	sta when+2
  1955  bf79 8003               	bra +
  1956  bf7b 2038b4             .now	jsr stamp
  1957  bf7e a02100             +	ldy #$21
  1958  bf81 20f0b3             	jsr putwhen
  1959  bf84 a530               	lda r_block
  1960  bf86 20f3b4             	jsr wr_blk
  1961  bf89 a90000             	lda #0
  1962  bf8c 60                 	rts
  1963                          
  1964                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1965                          
  1966                          	!zone c_online
  1967                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1968  bf8d a00200             	ldy #2
  1969  bf90 a21400             	ldx #ubuf
  1970  bf93 2068b3             	jsr getptr
  1971  bf96 a00100             	ldy #1
  1972  bf99 b70c               	lda [parm],y
  1973  bf9b 29ff00             	and #$00ff
  1974  bf9e 85b8               	sta v0			; unit
  1975  bfa0 c91100             	cmp #17
  1976  bfa3 9004               	bcc +
  1977  bfa5 a92800             	lda #$28
  1978  bfa8 60                 	rts
  1979  bfa9 64ba               +	stz v1			; first
  1980  bfab a90f00             	lda #15
  1981  bfae 85bc               	sta v2			; last
  1982  bfb0 a5b8               	lda v0
  1983  bfb2 f005               	beq +
  1984  bfb4 3a                 	dec
  1985  bfb5 85ba               	sta v1
  1986  bfb7 85bc               	sta v2
  1987  bfb9 64be               +	stz v3			; o
  1988  bfbb a5ba               .d	lda v1
  1989  bfbd 8518               	sta io_dev
  1990  bfbf a90200             	lda #2
  1991  bfc2 2010b5             	jsr rd_blk_nt
  1992  bfc5 85c0               	sta v4			; err
  1993  bfc7 e220               	+A8
  1994  bfc9 a4be               	ldy v3
  1995  bfcb a900               	lda #0
  1996  bfcd a21000             	ldx #16
  1997  bfd0 9714               -	sta [ubuf],y
  1998  bfd2 c8                 	iny
  1999  bfd3 ca                 	dex
  2000  bfd4 d0fa               	bne -
  2001  bfd6 a5ba               	lda v1
  2002  bfd8 0a                 	asl
  2003  bfd9 0a                 	asl
  2004  bfda 0a                 	asl
  2005  bfdb 0a                 	asl
  2006  bfdc a4be               	ldy v3
  2007  bfde 9714               	sta [ubuf],y
  2008  bfe0 c220               	+A16
  2009  bfe2 a5c0               	lda v4
  2010  bfe4 d00d               	bne .err
  2011  bfe6 a90013             	lda #BLK
  2012  bfe9 201cb6             	jsr isvolhdr
  2013  bfec b01e               	bcs .good
  2014  bfee a95200             	lda #$52
  2015  bff1 85c0               	sta v4
  2016  bff3 a5b8               .err	lda v0
  2017  bff5 f003               	beq +
  2018  bff7 a5c0               	lda v4			; one device: its error
  2019  bff9 60                 	rts
  2020  bffa a5c0               +	lda v4
  2021  bffc c92800             	cmp #$28
  2022  bfff f047               	beq .next		; no volume file: nothing to say
  2023  c001 e220               	+A8
  2024  c003 a4be               	ldy v3
  2025  c005 c8                 	iny
  2026  c006 9714               	sta [ubuf],y
  2027  c008 c220               	+A16
  2028  c00a 8034               	bra .adv
  2029  c00c a90013             .good	lda #BLK
  2030  c00f a20100             	ldx #1
  2031  c012 2098b3             	jsr setep
  2032  c015 a00e00             	ldy #14
  2033  c018 b122               -	lda (ep),y
  2034  c01a 996011             	sta DPB+name,y
  2035  c01d 88                 	dey
  2036  c01e 88                 	dey
  2037  c01f 10f7               	bpl -
  2038  c021 e220               	+A8
  2039  c023 a560               	lda name
  2040  c025 290f               	and #$0f
  2041  c027 8534               	sta t0
  2042  c029 a4be               	ldy v3
  2043  c02b 1714               	ora [ubuf],y
  2044  c02d 9714               	sta [ubuf],y
  2045  c02f c8                 	iny
  2046  c030 a20100             	ldx #1
  2047  c033 bd6011             -	lda DPB+name,x
  2048  c036 9714               	sta [ubuf],y
  2049  c038 e8                 	inx
  2050  c039 c8                 	iny
  2051  c03a c634               	dec t0
  2052  c03c d0f5               	bne -
  2053  c03e c220               	+A16
  2054  c040 a5be               .adv	lda v3
  2055  c042 18                 	clc
  2056  c043 691000             	adc #16
  2057  c046 85be               	sta v3
  2058  c048 a5ba               .next	lda v1
  2059  c04a c5bc               	cmp v2
  2060  c04c f005               	beq +
  2061  c04e e6ba               	inc v1
  2062  c050 4cbbbf             	jmp .d
  2063  c053 a5b8               +	lda v0
  2064  c055 d007               	bne +
  2065  c057 a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  2066  c059 a90000             	lda #0
  2067  c05c 9714               	sta [ubuf],y
  2068  c05e a90000             +	lda #0
  2069  c061 60                 	rts
  2070                          
  2071                          	!zone c_setprefix
  2072                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  2073  c062 a00100             	ldy #1
  2074  c065 a21000             	ldx #pp
  2075  c068 2068b3             	jsr getptr
  2076  c06b a710               	lda [pp]
  2077  c06d 29ff00             	and #$00ff
  2078  c070 d008               	bne +
  2079  c072 e220               	+A8
  2080  c074 9c001a             	stz PREFIX
  2081  c077 c220               	+A16
  2082  c079 60                 	rts			; (A = 0)
  2083  c07a 2045b5             +	jsr fullpath
  2084  c07d ad441a             	lda PATH		; with its final '/', at most 64
  2085  c080 29ff00             	and #$00ff
  2086  c083 c94000             	cmp #64
  2087  c086 9004               	bcc +
  2088  c088 a94000             	lda #$40
  2089  c08b 60                 	rts
  2090  c08c 20e4b6             +	jsr lookup
  2091  c08f f001               	beq +
  2092  c091 60                 	rts
  2093  c092 a52c               +	lda r_isvol
  2094  c094 d00f               	bne .ok
  2095  c096 adcc1a             	lda ENT
  2096  c099 29f000             	and #$00f0
  2097  c09c c9d000             	cmp #$00d0
  2098  c09f f004               	beq .ok
  2099  c0a1 a94b00             	lda #$4b
  2100  c0a4 60                 	rts
  2101  c0a5 e230               .ok	+AXY8
  2102  c0a7 ae441a             	ldx PATH
  2103  c0aa bd441a             -	lda PATH,x
  2104  c0ad 9d001a             	sta PREFIX,x
  2105  c0b0 ca                 	dex
  2106  c0b1 10f7               	bpl -
  2107  c0b3 ae441a             	ldx PATH
  2108  c0b6 e8                 	inx
  2109  c0b7 a92f               	lda #'/'
  2110  c0b9 9d001a             	sta PREFIX,x
  2111  c0bc 8e001a             	stx PREFIX
  2112  c0bf c230               	+AXY16
  2113  c0c1 a90000             	lda #0
  2114  c0c4 60                 	rts
  2115                          
  2116                          	!zone c_getprefix
  2117                          c_getprefix			; $C7: +1 data_buffer
  2118  c0c5 a00100             	ldy #1
  2119  c0c8 a21400             	ldx #ubuf
  2120  c0cb 2068b3             	jsr getptr
  2121  c0ce ad001a             	lda PREFIX
  2122  c0d1 29ff00             	and #$00ff
  2123  c0d4 85b8               	sta v0
  2124  c0d6 e220               	+A8
  2125  c0d8 a00000             	ldy #0
  2126  c0db b9001a             -	lda PREFIX,y
  2127  c0de 9714               	sta [ubuf],y
  2128  c0e0 c4b8               	cpy v0
  2129  c0e2 f003               	beq +
  2130  c0e4 c8                 	iny
  2131  c0e5 80f4               	bra -
  2132  c0e7 c220               +	+A16
  2133  c0e9 a90000             	lda #0
  2134  c0ec 60                 	rts
  2135                          
  2136                          ; ---------------------------------------------------------------- open files
  2137                          
  2138                          	!zone getfcb
  2139                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  2140  c0ed 29ff00             	and #$00ff		; there's no such open file
  2141  c0f0 f031               	beq .no
  2142  c0f2 c90900             	cmp #9
  2143  c0f5 b02c               	bcs .no
  2144  c0f7 3a                 	dec
  2145  c0f8 0a                 	asl
  2146  c0f9 0a                 	asl
  2147  c0fa 0a                 	asl
  2148  c0fb 0a                 	asl
  2149  c0fc 0a                 	asl
  2150  c0fd aa                 	tax
  2151  c0fe bd0019             	lda FCBT,x
  2152  c101 29ff00             	and #$00ff
  2153  c104 f01d               	beq .no
  2154  c106 8602               	stx curfcb
  2155  c108 a00000             	ldy #0
  2156  c10b bd0019             -	lda FCBT,x
  2157  c10e 994011             	sta DPB+f,y
  2158  c111 e8                 	inx
  2159  c112 e8                 	inx
  2160  c113 c8                 	iny
  2161  c114 c8                 	iny
  2162  c115 c02000             	cpy #32
  2163  c118 d0f1               	bne -
  2164  c11a a541               	lda f_dev
  2165  c11c 29ff00             	and #$00ff
  2166  c11f 8518               	sta io_dev
  2167  c121 38                 	sec
  2168  c122 60                 	rts
  2169  c123 18                 .no	clc
  2170  c124 60                 	rts
  2171                          
  2172                          	!zone putfcb
  2173                          putfcb				; f back into its slot (curfcb)
  2174  c125 a602               	ldx curfcb
  2175  c127 a00000             	ldy #0
  2176  c12a b94011             -	lda DPB+f,y
  2177  c12d 9d0019             	sta FCBT,x
  2178  c130 e8                 	inx
  2179  c131 e8                 	inx
  2180  c132 c8                 	iny
  2181  c133 c8                 	iny
  2182  c134 c02000             	cpy #32
  2183  c137 d0f1               	bne -
  2184  c139 60                 	rts
  2185                          
  2186                          	!zone reffcb
  2187                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2188  c13a a00100             	ldy #1
  2189  c13d b70c               	lda [parm],y
  2190  c13f 20edc0             	jsr getfcb
  2191  c142 b006               	bcs +
  2192  c144 a94300             	lda #$43
  2193  c147 4c07b3             	jmp throw
  2194  c14a 60                 +	rts
  2195                          
  2196                          	!zone c_open
  2197                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2198  c14b a00100             	ldy #1
  2199  c14e a21000             	ldx #pp
  2200  c151 2068b3             	jsr getptr
  2201  c154 a00400             	ldy #4
  2202  c157 a21400             	ldx #ubuf
  2203  c15a 2068b3             	jsr getptr
  2204  c15d 2045b5             	jsr fullpath
  2205  c160 20e4b6             	jsr lookup
  2206  c163 f001               	beq +
  2207  c165 60                 	rts
  2208  c166 adcc1a             +	lda ENT
  2209  c169 29f000             	and #$00f0
  2210  c16c 4a                 	lsr
  2211  c16d 4a                 	lsr
  2212  c16e 4a                 	lsr
  2213  c16f 4a                 	lsr
  2214  c170 85b8               	sta v0			; st
  2215  c172 a52c               	lda r_isvol
  2216  c174 f00b               	beq +
  2217  c176 a90d00             	lda #$0d		; the volume directory: read like a directory
  2218  c179 85b8               	sta v0
  2219  c17b 6430               	stz r_block
  2220  c17d 6432               	stz r_entno
  2221  c17f 8015               	bra .chk
  2222  c181 a5b8               +	lda v0
  2223  c183 c90100             	cmp #$01
  2224  c186 900a               	bcc .bst
  2225  c188 c90400             	cmp #$04
  2226  c18b 9009               	bcc .chk
  2227  c18d c90d00             	cmp #$0d
  2228  c190 f004               	beq .chk
  2229  c192 a94b00             .bst	lda #$4b
  2230  c195 60                 	rts
  2231  c196 20c4b7             .chk	jsr isopen
  2232  c199 a20000             	ldx #0
  2233  c19c bd0019             -	lda FCBT,x
  2234  c19f 29ff00             	and #$00ff
  2235  c1a2 f00f               	beq .free
  2236  c1a4 8a                 	txa
  2237  c1a5 18                 	clc
  2238  c1a6 692000             	adc #32
  2239  c1a9 aa                 	tax
  2240  c1aa e00001             	cpx #256
  2241  c1ad d0ed               	bne -
  2242  c1af a94200             	lda #$42
  2243  c1b2 60                 	rts
  2244  c1b3 86ba               .free	stx v1
  2245  c1b5 a21e00             	ldx #30
  2246  c1b8 7440               -	stz f,x
  2247  c1ba ca                 	dex
  2248  c1bb ca                 	dex
  2249  c1bc 10fa               	bpl -
  2250  c1be e220               	+A8
  2251  c1c0 a901               	lda #1
  2252  c1c2 8540               	sta f_used
  2253  c1c4 a52a               	lda r_dev
  2254  c1c6 8541               	sta f_dev
  2255  c1c8 a5b8               	lda v0
  2256  c1ca 8542               	sta f_stor
  2257  c1cc adea1a             	lda ENT+$1e
  2258  c1cf 8543               	sta f_acc
  2259  c1d1 a532               	lda r_entno
  2260  c1d3 8547               	sta f_entno
  2261  c1d5 c220               	+A16
  2262  c1d7 a530               	lda r_block
  2263  c1d9 854c               	sta f_dirblk
  2264  c1db a52c               	lda r_isvol
  2265  c1dd f014               	beq .file
  2266  c1df a90200             	lda #2
  2267  c1e2 8548               	sta f_key
  2268  c1e4 a90008             	lda #4*512
  2269  c1e7 854e               	sta f_eof
  2270  c1e9 e220               	+A8
  2271  c1eb a901               	lda #$01		; (read only)
  2272  c1ed 8543               	sta f_acc
  2273  c1ef c220               	+A16
  2274  c1f1 8024               	bra .buf
  2275  c1f3 addd1a             .file	lda ENT+$11
  2276  c1f6 8548               	sta f_key
  2277  c1f8 addf1a             	lda ENT+$13
  2278  c1fb 854a               	sta f_bused
  2279  c1fd ade11a             	lda ENT+$15
  2280  c200 854e               	sta f_eof
  2281  c202 ade31a             	lda ENT+$17
  2282  c205 29ff00             	and #$00ff
  2283  c208 8550               	sta f_eof+2
  2284  c20a a5b8               	lda v0
  2285  c20c c90d00             	cmp #$0d
  2286  c20f d006               	bne .buf
  2287  c211 a9fd00             	lda #$fd		; directories are read only
  2288  c214 203bc2             	jsr dirtyand_acc
  2289  c217 a514               .buf	lda ubuf
  2290  c219 8556               	sta f_iobuf
  2291  c21b a516               	lda ubuf+2
  2292  c21d 8558               	sta f_iobuf+2
  2293  c21f a9ffff             	lda #$ffff
  2294  c222 855a               	sta f_datafb
  2295  c224 a5ba               	lda v1
  2296  c226 8502               	sta curfcb		; (the exit puts f in its slot)
  2297  c228 4a                 	lsr
  2298  c229 4a                 	lsr
  2299  c22a 4a                 	lsr
  2300  c22b 4a                 	lsr
  2301  c22c 4a                 	lsr
  2302  c22d 1a                 	inc
  2303  c22e e220               	+A8
  2304  c230 a00700             	ldy #7
  2305  c233 970c               	sta [parm],y
  2306  c235 c220               	+A16
  2307  c237 a90000             	lda #0
  2308  c23a 60                 	rts
  2309                          	!zone dirtyand_acc
  2310                          dirtyand_acc			; f_acc &= A
  2311  c23b e220               	+A8
  2312  c23d 2543               	and f_acc
  2313  c23f 8543               	sta f_acc
  2314  c241 c220               	+A16
  2315  c243 60                 	rts
  2316                          
  2317                          	!zone c_newline
  2318                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2319  c244 203ac1             	jsr reffcb
  2320  c247 a00200             	ldy #2
  2321  c24a b70c               	lda [parm],y
  2322  c24c 8544               	sta f_nlm		; (and f_nlc)
  2323  c24e a90000             	lda #0
  2324  c251 60                 	rts
  2325                          
  2326                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2327                          	!zone flushfcb
  2328                          flushfcb
  2329  c252 a541               	lda f_dev
  2330  c254 29ff00             	and #$00ff
  2331  c257 8518               	sta io_dev
  2332  c259 a546               	lda f_dirty
  2333  c25b 290100             	and #$0001
  2334  c25e f007               	beq +
  2335  c260 a55c               	lda f_datablk
  2336  c262 f003               	beq +
  2337  c264 2001c3             	jsr wrdata
  2338  c267 a9fe00             +	lda #$fe
  2339  c26a 201ab4             	jsr dirtyand
  2340  c26d a546               	lda f_dirty
  2341  c26f 290200             	and #$0002
  2342  c272 f00a               	beq +
  2343  c274 a55e               	lda f_idxblk
  2344  c276 f006               	beq +
  2345  c278 20efc2             	jsr fbuf_idx
  2346  c27b 20dbb4             	jsr wrb
  2347  c27e a9fd00             +	lda #$fd
  2348  c281 201ab4             	jsr dirtyand
  2349  c284 a546               	lda f_dirty
  2350  c286 290400             	and #$0004
  2351  c289 f04f               	beq .ret
  2352  c28b a54c               	lda f_dirblk
  2353  c28d 20eeb4             	jsr rd_blk
  2354  c290 a547               	lda f_entno
  2355  c292 29ff00             	and #$00ff
  2356  c295 aa                 	tax
  2357  c296 a90013             	lda #BLK
  2358  c299 2098b3             	jsr setep
  2359  c29c e220               	+A8
  2360  c29e b222               	lda (ep)
  2361  c2a0 290f               	and #$0f
  2362  c2a2 85b0               	sta w6
  2363  c2a4 a542               	lda f_stor
  2364  c2a6 0a                 	asl
  2365  c2a7 0a                 	asl
  2366  c2a8 0a                 	asl
  2367  c2a9 0a                 	asl
  2368  c2aa 05b0               	ora w6
  2369  c2ac 9222               	sta (ep)
  2370  c2ae a01700             	ldy #$17
  2371  c2b1 a550               	lda f_eof+2
  2372  c2b3 9122               	sta (ep),y
  2373  c2b5 c220               	+A16
  2374  c2b7 a548               	lda f_key
  2375  c2b9 a01100             	ldy #$11
  2376  c2bc 9122               	sta (ep),y
  2377  c2be a54a               	lda f_bused
  2378  c2c0 a01300             	ldy #$13
  2379  c2c3 9122               	sta (ep),y
  2380  c2c5 a54e               	lda f_eof
  2381  c2c7 a01500             	ldy #$15
  2382  c2ca 9122               	sta (ep),y
  2383  c2cc 2038b4             	jsr stamp
  2384  c2cf a02100             	ldy #$21
  2385  c2d2 20f0b3             	jsr putwhen
  2386  c2d5 a54c               	lda f_dirblk
  2387  c2d7 20f3b4             	jsr wr_blk
  2388  c2da a9fb00             .ret	lda #$fb
  2389  c2dd 201ab4             	jsr dirtyand
  2390  c2e0 a90000             	lda #0
  2391  c2e3 60                 	rts
  2392                          
  2393                          	!zone fbuf_data
  2394                          fbuf_data			; io: block A of f's device, f's data buffer
  2395  c2e4 851a               	sta io_blk
  2396  c2e6 a556               	lda f_iobuf
  2397  c2e8 851c               	sta io_buf
  2398  c2ea a558               	lda f_iobuf+2
  2399  c2ec 851e               	sta io_buf+2
  2400  c2ee 60                 	rts
  2401                          	!zone fbuf_idx
  2402                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2403  c2ef 851a               	sta io_blk
  2404  c2f1 a556               	lda f_iobuf
  2405  c2f3 18                 	clc
  2406  c2f4 690002             	adc #512
  2407  c2f7 851c               	sta io_buf
  2408  c2f9 a558               	lda f_iobuf+2
  2409  c2fb 690000             	adc #0
  2410  c2fe 851e               	sta io_buf+2
  2411  c300 60                 	rts
  2412                          	!zone wrdata
  2413                          wrdata				; write the data buffer to f_datablk
  2414  c301 a55c               	lda f_datablk
  2415  c303 20e4c2             	jsr fbuf_data
  2416  c306 4cdbb4             	jmp wrb
  2417                          
  2418                          	!zone loadidx
  2419                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2420  c309 c55e               	cmp f_idxblk
  2421  c30b d001               	bne +
  2422  c30d 60                 	rts
  2423  c30e 85b0               +	sta w6
  2424  c310 a546               	lda f_dirty
  2425  c312 290200             	and #$0002
  2426  c315 f00a               	beq +
  2427  c317 a55e               	lda f_idxblk
  2428  c319 f006               	beq +
  2429  c31b 20efc2             	jsr fbuf_idx
  2430  c31e 20dbb4             	jsr wrb
  2431  c321 a9fd00             +	lda #$fd
  2432  c324 201ab4             	jsr dirtyand
  2433  c327 a5b0               	lda w6
  2434  c329 20efc2             	jsr fbuf_idx
  2435  c32c 20d2b4             	jsr rdb
  2436  c32f a5b0               	lda w6
  2437  c331 855e               	sta f_idxblk
  2438  c333 60                 	rts
  2439                          
  2440                          	!zone fileblock
  2441                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2442  c334 202eb8             	jsr alloc
  2443  c337 e64a               	inc f_bused
  2444  c339 48                 	pha
  2445  c33a a90400             	lda #$04
  2446  c33d 2011b4             	jsr dirtyor
  2447  c340 68                 	pla
  2448  c341 60                 	rts
  2449                          
  2450                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2451                          ; any index blocks, growing the file's storage type) if it isn't there
  2452                          	!zone mapblock
  2453                          mapblock
  2454  c342 64b6               	stz mb
  2455  c344 20fcb7             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  2456  c347 a548               	lda f_key
  2457  c349 f041               	beq .bad
  2458  c34b c528               	cmp vb_total
  2459  c34d b03d               	bcs .bad
  2460  c34f a542               	lda f_stor
  2461  c351 29ff00             	and #$00ff
  2462  c354 c90d00             	cmp #$0d
  2463  c357 d039               	bne .nd
  2464  c359 a548               	lda f_key		; a directory: follow the chain
  2465  c35b 85a6               	sta w1
  2466  c35d 20aeb6             	jsr dirok
  2467  c360 64aa               	stz w3			; (the previous block)
  2468  c362 a5b2               	lda fb
  2469  c364 85a8               	sta w2
  2470  c366 a5a8               -	lda w2
  2471  c368 f01d               	beq +
  2472  c36a a5a6               	lda w1
  2473  c36c f019               	beq +
  2474  c36e c6a8               	dec w2
  2475  c370 a5a6               	lda w1
  2476  c372 a6aa               	ldx w3
  2477  c374 20ceb6             	jsr dirread
  2478  c377 a5a6               	lda w1
  2479  c379 85aa               	sta w3
  2480  c37b ad0213             	lda BLK+2
  2481  c37e 85a6               	sta w1
  2482  c380 f0e4               	beq -
  2483  c382 20aeb6             	jsr dirok
  2484  c385 80df               	bra -
  2485  c387 a5a6               +	lda w1
  2486  c389 85b6               	sta mb
  2487  c38b 60                 	rts
  2488  c38c a95a00             .bad	lda #$5a
  2489  c38f 4c07b3             	jmp throw
  2490  c392 a5b2               .nd	lda fb
  2491  c394 c90080             	cmp #128*256
  2492  c397 9006               	bcc +
  2493  c399 a94d00             	lda #$4d
  2494  c39c 4c07b3             	jmp throw
  2495  c39f a542               +	lda f_stor
  2496  c3a1 29ff00             	and #$00ff
  2497  c3a4 c90100             	cmp #$01
  2498  c3a7 d036               	bne .notseed
  2499  c3a9 a5b2               	lda fb
  2500  c3ab d005               	bne +
  2501  c3ad a548               	lda f_key
  2502  c3af 85b6               	sta mb
  2503  c3b1 60                 	rts
  2504  c3b2 a5b4               +	lda alloc_f
  2505  c3b4 d001               	bne +
  2506  c3b6 60                 	rts
  2507  c3b7 2034c3             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2508  c3ba 85aa               	sta w3
  2509  c3bc 2009c3             	jsr loadidx
  2510  c3bf e220               	+A8
  2511  c3c1 a00002             	ldy #512
  2512  c3c4 a548               	lda f_key
  2513  c3c6 9756               	sta [f_iobuf],y
  2514  c3c8 a00003             	ldy #768
  2515  c3cb a549               	lda f_key+1
  2516  c3cd 9756               	sta [f_iobuf],y
  2517  c3cf a902               	lda #$02
  2518  c3d1 8542               	sta f_stor
  2519  c3d3 c220               	+A16
  2520  c3d5 a90200             	lda #$02
  2521  c3d8 2011b4             	jsr dirtyor
  2522  c3db a5aa               	lda w3
  2523  c3dd 8548               	sta f_key
  2524                          .notseed
  2525  c3df a548               	lda f_key
  2526  c3e1 85ac               	sta w4			; ib
  2527  c3e3 a542               	lda f_stor
  2528  c3e5 29ff00             	and #$00ff
  2529  c3e8 c90200             	cmp #$02
  2530  c3eb d036               	bne .tree
  2531  c3ed a5b2               	lda fb
  2532  c3ef c90001             	cmp #256
  2533  c3f2 b003               	bcs +
  2534  c3f4 4c81c4             	jmp .idx
  2535  c3f7 a5b4               +	lda alloc_f
  2536  c3f9 d001               	bne +
  2537  c3fb 60                 	rts
  2538  c3fc 2034c3             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2539  c3ff 85aa               	sta w3
  2540  c401 20f8b4             	jsr rd_blk2
  2541  c404 e220               	+A8
  2542  c406 a548               	lda f_key
  2543  c408 8d0015             	sta BLK2
  2544  c40b a549               	lda f_key+1
  2545  c40d 8d0016             	sta BLK2+256
  2546  c410 c220               	+A16
  2547  c412 a5aa               	lda w3
  2548  c414 2000b5             	jsr wr_blk2
  2549  c417 a5aa               	lda w3
  2550  c419 8548               	sta f_key
  2551  c41b e220               	+A8
  2552  c41d a903               	lda #$03
  2553  c41f 8542               	sta f_stor
  2554  c421 c220               	+A16
  2555  c423 a542               .tree	lda f_stor
  2556  c425 29ff00             	and #$00ff
  2557  c428 c90300             	cmp #$03
  2558  c42b d054               	bne .idx
  2559  c42d a5b2               	lda fb
  2560  c42f eb                 	xba
  2561  c430 29ff00             	and #$00ff
  2562  c433 85ae               	sta w5			; mi
  2563  c435 a548               	lda f_key
  2564  c437 20f8b4             	jsr rd_blk2
  2565  c43a a6ae               	ldx w5
  2566  c43c bd0015             	lda BLK2,x
  2567  c43f 29ff00             	and #$00ff
  2568  c442 85ac               	sta w4
  2569  c444 bd0016             	lda BLK2+256,x
  2570  c447 29ff00             	and #$00ff
  2571  c44a eb                 	xba
  2572  c44b 05ac               	ora w4
  2573  c44d 85ac               	sta w4
  2574  c44f c528               	cmp vb_total
  2575  c451 b009               	bcs .bad3
  2576  c453 a5ac               	lda w4
  2577  c455 d02a               	bne .idx
  2578  c457 a5b4               	lda alloc_f
  2579  c459 d007               	bne +
  2580  c45b 60                 	rts
  2581  c45c a95a00             .bad3	lda #$5a
  2582  c45f 4c07b3             	jmp throw
  2583  c462 2034c3             +	jsr fileblock
  2584  c465 85ac               	sta w4
  2585  c467 a548               	lda f_key
  2586  c469 20f8b4             	jsr rd_blk2
  2587  c46c a6ae               	ldx w5
  2588  c46e e220               	+A8
  2589  c470 a5ac               	lda w4
  2590  c472 9d0015             	sta BLK2,x
  2591  c475 a5ad               	lda w4+1
  2592  c477 9d0016             	sta BLK2+256,x
  2593  c47a c220               	+A16
  2594  c47c a548               	lda f_key
  2595  c47e 2000b5             	jsr wr_blk2
  2596  c481 a5ac               .idx	lda w4
  2597  c483 2009c3             	jsr loadidx
  2598  c486 a5b2               	lda fb
  2599  c488 29ff00             	and #$00ff
  2600  c48b 18                 	clc
  2601  c48c 690002             	adc #512
  2602  c48f a8                 	tay
  2603  c490 b756               	lda [f_iobuf],y
  2604  c492 29ff00             	and #$00ff
  2605  c495 85b6               	sta mb
  2606  c497 98                 	tya
  2607  c498 18                 	clc
  2608  c499 690001             	adc #256
  2609  c49c a8                 	tay
  2610  c49d b756               	lda [f_iobuf],y
  2611  c49f 29ff00             	and #$00ff
  2612  c4a2 eb                 	xba
  2613  c4a3 05b6               	ora mb
  2614  c4a5 85b6               	sta mb
  2615  c4a7 c528               	cmp vb_total
  2616  c4a9 b034               	bcs .bad2
  2617  c4ab a5b6               	lda mb
  2618  c4ad d02f               	bne .ret
  2619  c4af a5b4               	lda alloc_f
  2620  c4b1 f02b               	beq .ret
  2621  c4b3 2034c3             	jsr fileblock
  2622  c4b6 85b6               	sta mb
  2623  c4b8 a5b2               	lda fb
  2624  c4ba 29ff00             	and #$00ff
  2625  c4bd 18                 	clc
  2626  c4be 690002             	adc #512
  2627  c4c1 a8                 	tay
  2628  c4c2 e220               	+A8
  2629  c4c4 a5b6               	lda mb
  2630  c4c6 9756               	sta [f_iobuf],y
  2631  c4c8 c220               	+A16
  2632  c4ca 98                 	tya
  2633  c4cb 18                 	clc
  2634  c4cc 690001             	adc #256
  2635  c4cf a8                 	tay
  2636  c4d0 e220               	+A8
  2637  c4d2 a5b7               	lda mb+1
  2638  c4d4 9756               	sta [f_iobuf],y
  2639  c4d6 c220               	+A16
  2640  c4d8 a90200             	lda #$02
  2641  c4db 2011b4             	jsr dirtyor
  2642  c4de 60                 .ret	rts
  2643  c4df a95a00             .bad2	lda #$5a
  2644  c4e2 4c07b3             	jmp throw
  2645                          
  2646                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2647                          	!zone loaddata
  2648                          loaddata
  2649  c4e5 a55a               	lda f_datafb
  2650  c4e7 c5b2               	cmp fb
  2651  c4e9 d009               	bne .diff
  2652  c4eb a55c               	lda f_datablk
  2653  c4ed d004               	bne .ret
  2654  c4ef a5b4               	lda alloc_f
  2655  c4f1 d015               	bne .map
  2656  c4f3 60                 .ret	rts
  2657  c4f4 a546               .diff	lda f_dirty
  2658  c4f6 290100             	and #$0001
  2659  c4f9 f007               	beq +
  2660  c4fb a55c               	lda f_datablk
  2661  c4fd f003               	beq +
  2662  c4ff 2001c3             	jsr wrdata
  2663  c502 a9fe00             +	lda #$fe
  2664  c505 201ab4             	jsr dirtyand
  2665  c508 2042c3             .map	jsr mapblock
  2666  c50b a55a               	lda f_datafb
  2667  c50d c5b2               	cmp fb
  2668  c50f f018               	beq .set
  2669  c511 a5b6               	lda mb
  2670  c513 f008               	beq .zero
  2671  c515 20e4c2             	jsr fbuf_data
  2672  c518 20d2b4             	jsr rdb
  2673  c51b 800c               	bra .set
  2674  c51d a0fe01             .zero	ldy #510
  2675  c520 a90000             	lda #0
  2676  c523 9756               -	sta [f_iobuf],y
  2677  c525 88                 	dey
  2678  c526 88                 	dey
  2679  c527 10fa               	bpl -
  2680  c529 a5b2               .set	lda fb
  2681  c52b 855a               	sta f_datafb
  2682  c52d a5b6               	lda mb
  2683  c52f 855c               	sta f_datablk
  2684  c531 60                 	rts
  2685                          
  2686                          	!zone markgeeof
  2687                          markgeeof			; carry set if f_mark >= f_eof
  2688  c532 a554               	lda f_mark+2
  2689  c534 c550               	cmp f_eof+2
  2690  c536 d004               	bne +
  2691  c538 a552               	lda f_mark
  2692  c53a c54e               	cmp f_eof
  2693  c53c 60                 +	rts
  2694                          
  2695                          	!zone c_read
  2696                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2697  c53d a90000             	lda #0			; +7 trans_count (r)
  2698  c540 a00700             	ldy #7
  2699  c543 970c               	sta [parm],y
  2700  c545 203ac1             	jsr reffcb
  2701  c548 a00200             	ldy #2
  2702  c54b a21400             	ldx #ubuf
  2703  c54e 2068b3             	jsr getptr
  2704  c551 a00500             	ldy #5
  2705  c554 b70c               	lda [parm],y
  2706  c556 85cc               	sta count
  2707  c558 64ca               	stz trans
  2708  c55a a543               	lda f_acc
  2709  c55c 290100             	and #$0001
  2710  c55f d004               	bne +
  2711  c561 a94e00             	lda #$4e
  2712  c564 60                 	rts
  2713  c565 2032c5             +	jsr markgeeof
  2714  c568 9008               	bcc +
  2715  c56a a5cc               	lda count
  2716  c56c f003               	beq ++
  2717  c56e a94c00             	lda #$4c
  2718  c571 60                 ++	rts
  2719  c572 a984c5             +	lda #readloop
  2720  c575 8520               	sta tryvec
  2721  c577 2010b3             	jsr trycall
  2722                          	!zone transout
  2723                          transout			; (A = the error) the transfer count into the table
  2724  c57a 48                 	pha
  2725  c57b a5ca               	lda trans
  2726  c57d a00700             	ldy #7
  2727  c580 970c               	sta [parm],y
  2728  c582 68                 	pla
  2729  c583 60                 	rts
  2730                          	!zone readloop
  2731                          readloop
  2732  c584 a5ca               	lda trans
  2733  c586 c5cc               	cmp count
  2734  c588 b03c               	bcs .done
  2735  c58a 2032c5             	jsr markgeeof
  2736  c58d b037               	bcs .done
  2737  c58f a553               	lda f_mark+1
  2738  c591 4a                 	lsr
  2739  c592 85b2               	sta fb
  2740  c594 64b4               	stz alloc_f
  2741  c596 20e5c4             	jsr loaddata
  2742  c599 a552               	lda f_mark
  2743  c59b 29ff01             	and #$01ff
  2744  c59e a8                 	tay
  2745  c59f e220               	+A8
  2746  c5a1 b756               	lda [f_iobuf],y
  2747  c5a3 a4ca               	ldy trans
  2748  c5a5 9714               	sta [ubuf],y
  2749  c5a7 85ce               	sta ch
  2750  c5a9 c220               	+A16
  2751  c5ab e6ca               	inc trans
  2752  c5ad e652               	inc f_mark
  2753  c5af d002               	bne +
  2754  c5b1 e654               	inc f_mark+2
  2755  c5b3 a544               +	lda f_nlm
  2756  c5b5 29ff00             	and #$00ff
  2757  c5b8 f0ca               	beq readloop
  2758  c5ba e220               	+A8
  2759  c5bc a5ce               	lda ch
  2760  c5be 2544               	and f_nlm
  2761  c5c0 c545               	cmp f_nlc
  2762  c5c2 c220               	+A16
  2763  c5c4 d0be               	bne readloop
  2764  c5c6 a90000             .done	lda #0
  2765  c5c9 60                 	rts
  2766                          
  2767                          	!zone c_write
  2768                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2769  c5ca a90000             	lda #0			; +7 trans_count (r)
  2770  c5cd a00700             	ldy #7
  2771  c5d0 970c               	sta [parm],y
  2772  c5d2 203ac1             	jsr reffcb
  2773  c5d5 a00200             	ldy #2
  2774  c5d8 a21400             	ldx #ubuf
  2775  c5db 2068b3             	jsr getptr
  2776  c5de a00500             	ldy #5
  2777  c5e1 b70c               	lda [parm],y
  2778  c5e3 85cc               	sta count
  2779  c5e5 64ca               	stz trans
  2780  c5e7 a543               	lda f_acc
  2781  c5e9 290200             	and #$0002
  2782  c5ec d004               	bne +
  2783  c5ee a94e00             	lda #$4e
  2784  c5f1 60                 	rts
  2785  c5f2 a9fdc5             +	lda #writeloop
  2786  c5f5 8520               	sta tryvec
  2787  c5f7 2010b3             	jsr trycall
  2788  c5fa 4c7ac5             	jmp transout
  2789                          	!zone writeloop
  2790                          writeloop
  2791  c5fd a5ca               	lda trans
  2792  c5ff c5cc               	cmp count
  2793  c601 b061               	bcs .done
  2794  c603 a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2795  c605 c9ff00             	cmp #$00ff
  2796  c608 d00b               	bne +
  2797  c60a a552               	lda f_mark
  2798  c60c c9ffff             	cmp #$ffff
  2799  c60f d004               	bne +
  2800  c611 a94d00             	lda #$4d
  2801  c614 60                 	rts
  2802  c615 a553               +	lda f_mark+1
  2803  c617 4a                 	lsr
  2804  c618 85b2               	sta fb
  2805  c61a a90100             	lda #1
  2806  c61d 85b4               	sta alloc_f
  2807  c61f 20e5c4             	jsr loaddata
  2808  c622 a4ca               	ldy trans
  2809  c624 e220               	+A8
  2810  c626 b714               	lda [ubuf],y
  2811  c628 85ce               	sta ch
  2812  c62a c220               	+A16
  2813  c62c a552               	lda f_mark
  2814  c62e 29ff01             	and #$01ff
  2815  c631 a8                 	tay
  2816  c632 e220               	+A8
  2817  c634 a5ce               	lda ch
  2818  c636 9756               	sta [f_iobuf],y
  2819  c638 c220               	+A16
  2820  c63a a90100             	lda #$01
  2821  c63d 2011b4             	jsr dirtyor
  2822  c640 e6ca               	inc trans
  2823  c642 e652               	inc f_mark
  2824  c644 d002               	bne +
  2825  c646 e654               	inc f_mark+2
  2826  c648 a550               +	lda f_eof+2		; past the end: the end moves
  2827  c64a c554               	cmp f_mark+2
  2828  c64c d004               	bne +
  2829  c64e a54e               	lda f_eof
  2830  c650 c552               	cmp f_mark
  2831  c652 b0a9               +	bcs writeloop
  2832  c654 a552               	lda f_mark
  2833  c656 854e               	sta f_eof
  2834  c658 a554               	lda f_mark+2
  2835  c65a 8550               	sta f_eof+2
  2836  c65c a90400             	lda #$04
  2837  c65f 2011b4             	jsr dirtyor
  2838  c662 8099               	bra writeloop
  2839  c664 a5cc               .done	lda count
  2840  c666 f006               	beq +
  2841  c668 a90400             	lda #$04		; (the modification date)
  2842  c66b 2011b4             	jsr dirtyor
  2843  c66e a90000             +	lda #0
  2844  c671 60                 	rts
  2845                          
  2846                          	!zone c_flush
  2847                          c_flush				; $CD: +1 ref_num (0 = all)
  2848  c672 a00100             	ldy #1
  2849  c675 b70c               	lda [parm],y
  2850  c677 29ff00             	and #$00ff
  2851  c67a d032               	bne .one
  2852  c67c a20000             	ldx #0
  2853  c67f 86c2               .all	stx v5
  2854  c681 bd0019             	lda FCBT,x
  2855  c684 29ff00             	and #$00ff
  2856  c687 f015               	beq .next
  2857  c689 8a                 	txa
  2858  c68a 4a                 	lsr
  2859  c68b 4a                 	lsr
  2860  c68c 4a                 	lsr
  2861  c68d 4a                 	lsr
  2862  c68e 4a                 	lsr
  2863  c68f 1a                 	inc
  2864  c690 20edc0             	jsr getfcb
  2865  c693 2052c2             	jsr flushfcb
  2866  c696 2025c1             	jsr putfcb
  2867  c699 a9ffff             	lda #$ffff
  2868  c69c 8502               	sta curfcb
  2869  c69e a5c2               .next	lda v5
  2870  c6a0 18                 	clc
  2871  c6a1 692000             	adc #32
  2872  c6a4 aa                 	tax
  2873  c6a5 e00001             	cpx #256
  2874  c6a8 d0d5               	bne .all
  2875  c6aa a90000             	lda #0
  2876  c6ad 60                 	rts
  2877  c6ae 20edc0             .one	jsr getfcb
  2878  c6b1 b004               	bcs +
  2879  c6b3 a94300             	lda #$43
  2880  c6b6 60                 	rts
  2881  c6b7 4c52c2             +	jmp flushfcb
  2882                          
  2883                          	!zone c_close
  2884                          c_close				; $CC: +1 ref_num (0 = all)
  2885  c6ba a00100             	ldy #1
  2886  c6bd b70c               	lda [parm],y
  2887  c6bf 29ff00             	and #$00ff
  2888  c6c2 d044               	bne .one
  2889  c6c4 64c4               	stz v6			; err
  2890  c6c6 a20000             	ldx #0
  2891  c6c9 86c2               .all	stx v5
  2892  c6cb bd0019             	lda FCBT,x
  2893  c6ce 29ff00             	and #$00ff
  2894  c6d1 f026               	beq .next
  2895  c6d3 8a                 	txa
  2896  c6d4 4a                 	lsr
  2897  c6d5 4a                 	lsr
  2898  c6d6 4a                 	lsr
  2899  c6d7 4a                 	lsr
  2900  c6d8 4a                 	lsr
  2901  c6d9 1a                 	inc
  2902  c6da 20edc0             	jsr getfcb
  2903  c6dd a952c2             	lda #flushfcb
  2904  c6e0 8520               	sta tryvec
  2905  c6e2 2010b3             	jsr trycall
  2906  c6e5 a6c4               	ldx v6
  2907  c6e7 d002               	bne +
  2908  c6e9 85c4               	sta v6
  2909  c6eb e220               +	+A8
  2910  c6ed 6440               	stz f_used
  2911  c6ef c220               	+A16
  2912  c6f1 2025c1             	jsr putfcb
  2913  c6f4 a9ffff             	lda #$ffff
  2914  c6f7 8502               	sta curfcb
  2915  c6f9 a5c2               .next	lda v5
  2916  c6fb 18                 	clc
  2917  c6fc 692000             	adc #32
  2918  c6ff aa                 	tax
  2919  c700 e00001             	cpx #256
  2920  c703 d0c4               	bne .all
  2921  c705 a5c4               	lda v6
  2922  c707 60                 	rts
  2923  c708 20edc0             .one	jsr getfcb
  2924  c70b b004               	bcs +
  2925  c70d a94300             	lda #$43
  2926  c710 60                 	rts
  2927  c711 e220               +	+A8
  2928  c713 6440               	stz f_used		; (closed even if the flush fails)
  2929  c715 c220               	+A16
  2930  c717 4c52c2             	jmp flushfcb
  2931                          
  2932                          	!zone c_setmark
  2933                          c_setmark			; $CE: +1 ref_num, +2 position
  2934  c71a 203ac1             	jsr reffcb
  2935  c71d 203cc7             	jsr parm24
  2936  c720 a550               	lda f_eof+2
  2937  c722 c5c8               	cmp v8
  2938  c724 d004               	bne +
  2939  c726 a54e               	lda f_eof
  2940  c728 c5c6               	cmp v7
  2941  c72a b004               +	bcs +
  2942  c72c a94d00             	lda #$4d
  2943  c72f 60                 	rts
  2944  c730 a5c6               +	lda v7
  2945  c732 8552               	sta f_mark
  2946  c734 a5c8               	lda v8
  2947  c736 8554               	sta f_mark+2
  2948  c738 a90000             	lda #0
  2949  c73b 60                 	rts
  2950                          
  2951                          	!zone parm24
  2952                          parm24				; v8:v7 = the 3 byte value at +2
  2953  c73c a00200             	ldy #2
  2954  c73f b70c               	lda [parm],y
  2955  c741 85c6               	sta v7
  2956  c743 a00400             	ldy #4
  2957  c746 b70c               	lda [parm],y
  2958  c748 29ff00             	and #$00ff
  2959  c74b 85c8               	sta v8
  2960  c74d 60                 	rts
  2961                          
  2962                          	!zone out24
  2963                          out24				; the 3 byte value v8:v7 to +2
  2964  c74e a5c6               	lda v7
  2965  c750 a00200             	ldy #2
  2966  c753 970c               	sta [parm],y
  2967  c755 e220               	+A8
  2968  c757 a5c8               	lda v8
  2969  c759 a00400             	ldy #4
  2970  c75c 970c               	sta [parm],y
  2971  c75e c220               	+A16
  2972  c760 a90000             	lda #0
  2973  c763 60                 	rts
  2974                          
  2975                          	!zone c_getmark
  2976                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2977  c764 203ac1             	jsr reffcb
  2978  c767 a552               	lda f_mark
  2979  c769 85c6               	sta v7
  2980  c76b a554               	lda f_mark+2
  2981  c76d 85c8               	sta v8
  2982  c76f 80dd               	bra out24
  2983                          
  2984                          	!zone c_geteof
  2985                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2986  c771 203ac1             	jsr reffcb
  2987  c774 a54e               	lda f_eof
  2988  c776 85c6               	sta v7
  2989  c778 a550               	lda f_eof+2
  2990  c77a 85c8               	sta v8
  2991  c77c 80d0               	bra out24
  2992                          
  2993                          	!zone c_seteof
  2994                          c_seteof			; $D0: +1 ref_num, +2 eof
  2995  c77e 203ac1             	jsr reffcb
  2996  c781 a543               	lda f_acc
  2997  c783 290200             	and #$0002
  2998  c786 d004               	bne +
  2999  c788 a94e00             	lda #$4e
  3000  c78b 60                 	rts
  3001  c78c 203cc7             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  3002  c78f a5c8               	lda v8
  3003  c791 c550               	cmp f_eof+2
  3004  c793 d004               	bne +
  3005  c795 a5c6               	lda v7
  3006  c797 c54e               	cmp f_eof
  3007  c799 9003               +	bcc +
  3008  c79b 4c1cc8             	jmp .set
  3009  c79e 2052c2             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  3010  c7a1 a5c6               	lda v7			; always stays)
  3011  c7a3 18                 	clc
  3012  c7a4 69ff01             	adc #511
  3013  c7a7 85d0               	sta dv0
  3014  c7a9 a5c8               	lda v8
  3015  c7ab 690000             	adc #0
  3016  c7ae 85d2               	sta dv1
  3017  c7b0 2023b4             	jsr div512
  3018  c7b3 d003               	bne +
  3019  c7b5 a90100             	lda #1
  3020  c7b8 85b8               +	sta v0			; keep
  3021  c7ba a54e               	lda f_eof
  3022  c7bc 18                 	clc
  3023  c7bd 69ff01             	adc #511
  3024  c7c0 85d0               	sta dv0
  3025  c7c2 a550               	lda f_eof+2
  3026  c7c4 690000             	adc #0
  3027  c7c7 85d2               	sta dv1
  3028  c7c9 2023b4             	jsr div512
  3029  c7cc 85ba               	sta v1			; have
  3030  c7ce a5b8               	lda v0
  3031  c7d0 85bc               	sta v2			; fb
  3032  c7d2 a5bc               .l	lda v2
  3033  c7d4 c5ba               	cmp v1
  3034  c7d6 b03a               	bcs .done
  3035  c7d8 85b2               	sta fb
  3036  c7da 64b4               	stz alloc_f
  3037  c7dc 2042c3             	jsr mapblock
  3038  c7df a5b6               	lda mb
  3039  c7e1 f02b               	beq .next
  3040  c7e3 20beb8             	jsr release
  3041  c7e6 a5bc               	lda v2
  3042  c7e8 29ff00             	and #$00ff
  3043  c7eb 18                 	clc
  3044  c7ec 690002             	adc #512
  3045  c7ef a8                 	tay
  3046  c7f0 e220               	+A8
  3047  c7f2 a900               	lda #0
  3048  c7f4 9756               	sta [f_iobuf],y
  3049  c7f6 c220               	+A16
  3050  c7f8 98                 	tya
  3051  c7f9 18                 	clc
  3052  c7fa 690001             	adc #256
  3053  c7fd a8                 	tay
  3054  c7fe e220               	+A8
  3055  c800 a900               	lda #0
  3056  c802 9756               	sta [f_iobuf],y
  3057  c804 c220               	+A16
  3058  c806 a90200             	lda #$02
  3059  c809 2011b4             	jsr dirtyor
  3060  c80c c64a               	dec f_bused
  3061  c80e e6bc               .next	inc v2
  3062  c810 80c0               	bra .l
  3063  c812 2052c2             .done	jsr flushfcb
  3064  c815 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  3065  c818 855a               	sta f_datafb
  3066  c81a 645c               	stz f_datablk
  3067  c81c a5c6               .set	lda v7
  3068  c81e 854e               	sta f_eof
  3069  c820 a5c8               	lda v8
  3070  c822 8550               	sta f_eof+2
  3071  c824 a554               	lda f_mark+2		; mark > eof: mark = eof
  3072  c826 c5c8               	cmp v8
  3073  c828 d004               	bne +
  3074  c82a a552               	lda f_mark
  3075  c82c c5c6               	cmp v7
  3076  c82e f00a               +	beq +
  3077  c830 9008               	bcc +
  3078  c832 a5c6               	lda v7
  3079  c834 8552               	sta f_mark
  3080  c836 a5c8               	lda v8
  3081  c838 8554               	sta f_mark+2
  3082  c83a a90400             +	lda #$04
  3083  c83d 2011b4             	jsr dirtyor
  3084  c840 a90000             	lda #0
  3085  c843 60                 	rts
  3086                          
  3087                          	!zone c_setbuf
  3088                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  3089  c844 203ac1             	jsr reffcb
  3090  c847 a00200             	ldy #2
  3091  c84a a21400             	ldx #ubuf
  3092  c84d 2068b3             	jsr getptr
  3093  c850 a00000             	ldy #0
  3094  c853 b756               -	lda [f_iobuf],y
  3095  c855 9714               	sta [ubuf],y
  3096  c857 c8                 	iny
  3097  c858 c8                 	iny
  3098  c859 c00004             	cpy #1024
  3099  c85c d0f5               	bne -
  3100  c85e a514               	lda ubuf
  3101  c860 8556               	sta f_iobuf
  3102  c862 a516               	lda ubuf+2
  3103  c864 8558               	sta f_iobuf+2
  3104  c866 a90000             	lda #0
  3105  c869 60                 	rts
  3106                          
  3107                          	!zone c_getbuf
  3108                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  3109  c86a 203ac1             	jsr reffcb
  3110  c86d a556               	lda f_iobuf
  3111  c86f 85c6               	sta v7
  3112  c871 a558               	lda f_iobuf+2
  3113  c873 85c8               	sta v8
  3114  c875 4c4ec7             	jmp out24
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
  3210  c878 08                 	php
  3211  c879 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  3212  c87b da                 	phx
  3213  c87c 5a                 	phy
  3214  c87d 0b                 	phd
  3215  c87e 8b                 	phb
  3216  c87f a90012             	lda #FIDP
  3217  c882 5b                 	tcd
  3218  c883 f40000             	pea $0000
  3219  c886 ab                 	plb
  3220  c887 ab                 	plb
  3221  c888 a9ead92001d9       	+PUTS fibanner
  3222  c88e a901da2001d9       .cmd	+PUTS fiprompt
  3223  c894 209cd9             	jsr figetline
  3224  c897 e220               	+A8			; the command: its first letter, then the argument (anything
  3225  c899 a20000             	ldx #0			; after the first space)
  3226  c89c bd001c             -	lda FI_LINE,x
  3227  c89f c920               	cmp #' '
  3228  c8a1 d003               	bne +
  3229  c8a3 e8                 	inx
  3230  c8a4 80f6               	bra -
  3231  c8a6 c961               +	cmp #'a'
  3232  c8a8 9006               	bcc +
  3233  c8aa c97b               	cmp #'z'+1
  3234  c8ac b002               	bcs +
  3235  c8ae e91f               	sbc #$1f
  3236  c8b0 8532               +	sta ficmd
  3237  c8b2 6433               	stz ficmd+1
  3238  c8b4 48                 	pha
  3239  c8b5 bd011c             	lda FI_LINE+1,x		; the second letter: only O matters (o and O, and nothing
  3240  c8b8 29df               	and #$df		; else, AND $DF to O)
  3241  c8ba 8534               	sta ficmd2
  3242  c8bc 6435               	stz ficmd2+1
  3243  c8be 68                 	pla
  3244  c8bf c900               	cmp #0
  3245  c8c1 f016               	beq .arg
  3246  c8c3 bd001c             -	lda FI_LINE,x
  3247  c8c6 f011               	beq .arg
  3248  c8c8 c920               	cmp #' '
  3249  c8ca f003               	beq +
  3250  c8cc e8                 	inx
  3251  c8cd 80f4               	bra -
  3252                          +
  3253  c8cf bd001c             -	lda FI_LINE,x
  3254  c8d2 c920               	cmp #' '
  3255  c8d4 d003               	bne .arg
  3256  c8d6 e8                 	inx
  3257  c8d7 80f6               	bra -
  3258  c8d9 a00000             .arg	ldy #0
  3259  c8dc bd001c             -	lda FI_LINE,x
  3260  c8df f007               	beq +
  3261  c8e1 c8                 	iny
  3262  c8e2 99001d             	sta FI_ARG,y
  3263  c8e5 e8                 	inx
  3264  c8e6 80f4               	bra -
  3265                          +
  3266  c8e8 c00000             -	cpy #0			; (trailing spaces off)
  3267  c8eb f00a               	beq +
  3268  c8ed b9001d             	lda FI_ARG,y
  3269  c8f0 c920               	cmp #' '
  3270  c8f2 d003               	bne +
  3271  c8f4 88                 	dey
  3272  c8f5 80f1               	bra -
  3273  c8f7 98                 +	tya
  3274  c8f8 8d001d             	sta FI_ARG
  3275  c8fb c220               	+A16
  3276  c8fd a532               	lda ficmd
  3277  c8ff f08d               	beq .cmd
  3278  c901 c94f00             	cmp #'O'
  3279  c904 d006               	bne +
  3280  c906 20b6c9             	jsr fionline
  3281  c909 4c8ec8             	jmp .cmd
  3282  c90c c95000             +	cmp #'P'
  3283  c90f d006               	bne +
  3284  c911 205fca             	jsr fiprefix
  3285  c914 4c8ec8             	jmp .cmd
  3286  c917 c94300             +	cmp #'C'
  3287  c91a d013               	bne ++
  3288  c91c a634               	ldx ficmd2		; CO...: COPY; C, CA...: catalog
  3289  c91e e04f00             	cpx #'O'
  3290  c921 d006               	bne +
  3291  c923 2086cb             	jsr ficopycmd
  3292  c926 4c8ec8             	jmp .cmd
  3293  c929 20cbca             +	jsr ficcmd
  3294  c92c 4c8ec8             	jmp .cmd
  3295  c92f c94400             ++	cmp #'D'
  3296  c932 d006               	bne +
  3297  c934 20f5cc             	jsr fidelete
  3298  c937 4c8ec8             	jmp .cmd
  3299  c93a c95200             +	cmp #'R'
  3300  c93d d006               	bne +
  3301  c93f 205fcb             	jsr firename
  3302  c942 4c8ec8             	jmp .cmd
  3303  c945 c95300             +	cmp #'S'
  3304  c948 d006               	bne +
  3305  c94a 2090cb             	jsr fisavecmd
  3306  c94d 4c8ec8             	jmp .cmd
  3307  c950 c94c00             +	cmp #'L'
  3308  c953 d006               	bne +
  3309  c955 20d6cb             	jsr filoadcmd
  3310  c958 4c8ec8             	jmp .cmd
  3311  c95b c95400             +	cmp #'T'
  3312  c95e d013               	bne ++
  3313  c960 a634               	ldx ficmd2		; TY...: TYPE (show a file); T: set its type
  3314  c962 e05900             	cpx #'Y'
  3315  c965 d006               	bne +
  3316  c967 200cd3             	jsr fityshow
  3317  c96a 4c8ec8             	jmp .cmd
  3318  c96d 20aecb             +	jsr fitypecmd
  3319  c970 4c8ec8             	jmp .cmd
  3320  c973 c94800             ++	cmp #'H'
  3321  c976 d006               	bne +
  3322  c978 2011d3             	jsr fihexcmd
  3323  c97b 4c8ec8             	jmp .cmd
  3324  c97e c94d00             +	cmp #'M'
  3325  c981 d006               	bne +
  3326  c983 2029cb             	jsr fimkdir
  3327  c986 4c8ec8             	jmp .cmd
  3328  c989 c94500             +	cmp #'E'
  3329  c98c d006               	bne +
  3330  c98e 2002cc             	jsr fiedit
  3331  c991 4c8ec8             	jmp .cmd
  3332  c994 c93f00             +	cmp #'?'
  3333  c997 d009               	bne +
  3334  c999 a908da2001d9       	+PUTS fihelp
  3335  c99f 4c8ec8             	jmp .cmd
  3336  c9a2 c95100             +	cmp #'Q'
  3337  c9a5 f009               	beq .quit
  3338  c9a7 a940dd2001d9       	+PUTS fiunknown
  3339  c9ad 4c8ec8             	jmp .cmd
  3340  c9b0 ab                 .quit	plb
  3341  c9b1 2b                 	pld
  3342  c9b2 7a                 	ply
  3343  c9b3 fa                 	plx
  3344  c9b4 28                 	plp
  3345  c9b5 6b                 	rtl
  3346                          
  3347                          	!zone fionline
  3348                          fionline			; O: the volumes online
  3349  c9b6 a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
  3350  c9b9 a90000             	lda #0			; device 0 with an error starts with one too)
  3351  c9bc 9f00a017           -	sta FI_IOBUF,x
  3352  c9c0 ca                 	dex
  3353  c9c1 ca                 	dex
  3354  c9c2 10f8               	bpl -
  3355  c9c4 e220               	+A8
  3356  c9c6 a902               	lda #2
  3357  c9c8 8d501c             	sta FI_PARM
  3358  c9cb 9c511c             	stz FI_PARM+1
  3359  c9ce c220               	+A16
  3360  c9d0 a900a0             	lda #FI_IOBUF & $ffff
  3361  c9d3 8d521c             	sta FI_PARM+2
  3362  c9d6 a91700             	lda #FI_IOBUF >> 16
  3363  c9d9 8d541c             	sta FI_PARM+4
  3364  c9dc 2200b21dc5501c00   	+MLI $c5
  3365  c9e4 9003               	bcc +
  3366  c9e6 4ce5ca             	jmp fierror
  3367  c9e9 a20000             +	ldx #0
  3368  c9ec a91000             	lda #16
  3369  c9ef 852a               	sta fit1
  3370  c9f1 bf00a017           .rec	lda FI_IOBUF,x
  3371  c9f5 29ff00             	and #$00ff
  3372  c9f8 d00a               	bne +
  3373  c9fa bf01a017           	lda FI_IOBUF+1,x
  3374  c9fe 29ff00             	and #$00ff
  3375  ca01 d001               	bne +
  3376  ca03 60                 	rts
  3377  ca04 8628               +	stx fit0
  3378  ca06 bf00a017           	lda FI_IOBUF,x
  3379  ca0a 4a                 	lsr
  3380  ca0b 4a                 	lsr
  3381  ca0c 4a                 	lsr
  3382  ca0d 4a                 	lsr
  3383  ca0e 2022d9             	jsr fihexdig
  3384  ca11 a92000             	lda #' '
  3385  ca14 20ded8             	jsr fiputc
  3386  ca17 20ded8             	jsr fiputc
  3387  ca1a a628               	ldx fit0
  3388  ca1c bf00a017           	lda FI_IOBUF,x
  3389  ca20 290f00             	and #$000f
  3390  ca23 f016               	beq .err
  3391  ca25 852c               	sta fit2
  3392  ca27 a92f00             	lda #'/'
  3393  ca2a 20ded8             	jsr fiputc
  3394  ca2d e8                 -	inx
  3395  ca2e bf00a017           	lda FI_IOBUF,x
  3396  ca32 20ded8             	jsr fiputc
  3397  ca35 c62c               	dec fit2
  3398  ca37 d0f4               	bne -
  3399  ca39 8015               	bra .nl
  3400  ca3b a973dd2001d9       .err	+PUTS fierrpar
  3401  ca41 a628               	ldx fit0
  3402  ca43 bf01a017           	lda FI_IOBUF+1,x
  3403  ca47 2019d9             	jsr fihex8
  3404  ca4a a92900             	lda #')'
  3405  ca4d 20ded8             	jsr fiputc
  3406  ca50 20ebd8             .nl	jsr ficr
  3407  ca53 a528               	lda fit0
  3408  ca55 18                 	clc
  3409  ca56 691000             	adc #16
  3410  ca59 aa                 	tax
  3411  ca5a c62a               	dec fit1
  3412  ca5c d093               	bne .rec
  3413  ca5e 60                 	rts
  3414                          
  3415                          	!zone fiprefix
  3416                          fiprefix			; P [path]: set the prefix, or show it
  3417  ca5f ad001d             	lda FI_ARG
  3418  ca62 29ff00             	and #$00ff
  3419  ca65 d028               	bne .set
  3420  ca67 a9b41c             	lda #FI_FULL
  3421  ca6a 209bca             	jsr figetpfx
  3422  ca6d adb41c             	lda FI_FULL
  3423  ca70 29ff00             	and #$00ff
  3424  ca73 d007               	bne +
  3425  ca75 a968dd2001d9       	+PUTS finopfx
  3426  ca7b 60                 	rts
  3427  ca7c 8528               +	sta fit0
  3428  ca7e a20000             	ldx #0
  3429  ca81 bdb51c             -	lda FI_FULL+1,x
  3430  ca84 20ded8             	jsr fiputc
  3431  ca87 e8                 	inx
  3432  ca88 e428               	cpx fit0
  3433  ca8a d0f5               	bne -
  3434  ca8c 4cebd8             	jmp ficr
  3435  ca8f a9001d             .set	lda #FI_ARG
  3436  ca92 20b3ca             	jsr fisetpfx
  3437  ca95 9003               	bcc +
  3438  ca97 4ce5ca             	jmp fierror
  3439  ca9a 60                 +	rts
  3440                          
  3441                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
  3442  ca9b 8d511c             	sta FI_PARM+1
  3443  ca9e 9c531c             	stz FI_PARM+3
  3444  caa1 e220               	+A8
  3445  caa3 a901               	lda #1
  3446  caa5 8d501c             	sta FI_PARM
  3447  caa8 c220               	+A16
  3448  caaa 2200b21dc7501c00   	+MLI $c7
  3449  cab2 60                 	rts
  3450                          
  3451                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
  3452  cab3 8d511c             	sta FI_PARM+1
  3453  cab6 9c531c             	stz FI_PARM+3
  3454  cab9 e220               	+A8
  3455  cabb a901               	lda #1
  3456  cabd 8d501c             	sta FI_PARM
  3457  cac0 c220               	+A16
  3458  cac2 2200b21dc6501c00   	+MLI $c6
  3459  caca 60                 	rts
  3460                          
  3461                          	!zone ficcmd
  3462                          ficcmd				; C [path]: catalog
  3463  cacb 6416               	stz ficpath
  3464  cacd 6418               	stz ficpath+2
  3465  cacf ad001d             	lda FI_ARG
  3466  cad2 29ff00             	and #$00ff
  3467  cad5 f005               	beq +
  3468  cad7 a9001d             	lda #FI_ARG
  3469  cada 8516               	sta ficpath
  3470  cadc 203bd5             +	jsr fidocat
  3471  cadf f003               	beq +
  3472  cae1 4ce5ca             	jmp fierror
  3473  cae4 60                 +	rts
  3474                          
  3475                          	!zone fierror
  3476                          fierror				; "Error $xx: the message"
  3477  cae5 29ff00             	and #$00ff
  3478  cae8 8528               	sta fit0
  3479  caea a97cdd2001d9       	+PUTS fierrtxt
  3480  caf0 a528               	lda fit0
  3481  caf2 2019d9             	jsr fihex8
  3482  caf5 a93a00             	lda #':'
  3483  caf8 20ded8             	jsr fiputc
  3484  cafb a92000             	lda #' '
  3485  cafe 20ded8             	jsr fiputc
  3486  cb01 a20000             	ldx #0
  3487  cb04 bfb5de1d           .l	lda+3 CBL+fierrtab,x	; (code, message, 0) ..., 0
  3488  cb08 29ff00             	and #$00ff
  3489  cb0b f011               	beq .found			; (the end: "error")
  3490  cb0d c528               	cmp fit0
  3491  cb0f f00d               	beq .found
  3492  cb11 e8                 -	inx
  3493  cb12 bfb5de1d           	lda+3 CBL+fierrtab,x
  3494  cb16 29ff00             	and #$00ff
  3495  cb19 d0f6               	bne -
  3496  cb1b e8                 	inx
  3497  cb1c 80e6               	bra .l
  3498  cb1e 8a                 .found	txa
  3499  cb1f 18                 	clc
  3500  cb20 69b6de             	adc #fierrtab+1
  3501  cb23 2001d9             	jsr fiputs
  3502  cb26 4cebd8             	jmp ficr
  3503                          
  3504                          ; ---------------------------------------------------------------- D, R, CO, S, L, T
  3505                          
  3506                          fimkdir				; M path: make a directory
  3507  cb29 ad001d             	lda FI_ARG
  3508  cb2c 29ff00             	and #$00ff
  3509  cb2f f076               	beq fibad
  3510  cb31 a90700             	lda #7				; CREATE
  3511  cb34 8d501c             	sta FI_PARM
  3512  cb37 a9001d             	lda #FI_ARG
  3513  cb3a 8d511c             	sta FI_PARM+1
  3514  cb3d 9c531c             	stz FI_PARM+3			; (the path's bank: 0)
  3515  cb40 a9c30f             	lda #$0fc3			; access $C3, file type $0F (DIR)
  3516  cb43 8d541c             	sta FI_PARM+4
  3517  cb46 9c561c             	stz FI_PARM+6			; aux type
  3518  cb49 a90d00             	lda #$000d			; storage type $0D, then the date and time: now
  3519  cb4c 8d581c             	sta FI_PARM+8
  3520  cb4f 9c5a1c             	stz FI_PARM+10
  3521  cb52 9c5b1c             	stz FI_PARM+11
  3522  cb55 2200b21dc0501c00   	+MLI $c0
  3523  cb5d 8042               	bra fidone
  3524                          
  3525                          firename			; R old new: rename (in the same directory)
  3526  cb5f 2053cd             	jsr fisplit
  3527  cb62 b043               	bcs fibad
  3528  cb64 a90200             	lda #2
  3529  cb67 8d501c             	sta FI_PARM
  3530  cb6a a9001d             	lda #FI_ARG
  3531  cb6d 8d511c             	sta FI_PARM+1
  3532  cb70 9c531c             	stz FI_PARM+3
  3533  cb73 a9601d             	lda #FI_ARG2
  3534  cb76 8d541c             	sta FI_PARM+4
  3535  cb79 9c561c             	stz FI_PARM+6
  3536  cb7c 2200b21dc2501c00   	+MLI $c2
  3537  cb84 801b               	bra fidone
  3538                          
  3539                          ficopycmd			; CO from to: copy a file
  3540  cb86 2053cd             	jsr fisplit
  3541  cb89 b01c               	bcs fibad
  3542  cb8b 20e6d0             	jsr ficopy
  3543  cb8e 8011               	bra fidone
  3544                          
  3545                          fisavecmd			; S path addr len [TYPE=xx]: save memory as a file (BIN)
  3546  cb90 2027ce             	jsr fipathnums
  3547  cb93 b012               	bcs fibad
  3548  cb95 a536               	lda finct
  3549  cb97 c90200             	cmp #2
  3550  cb9a d00b               	bne fibad
  3551  cb9c 2091cf             	jsr fibsave
  3552  cb9f 8000               	bra fidone
  3553                          
  3554  cba1 9003               fidone	bcc +			; carry set: print the error in A
  3555  cba3 4ce5ca             	jmp fierror
  3556  cba6 60                 +	rts
  3557                          
  3558  cba7 a9f0dc2001d9       fibad	+PUTS fiq		; the wrong arguments
  3559  cbad 60                 	rts
  3560                          
  3561                          fitypecmd			; T path type: set a file's type (type: xx or TYPE=xx)
  3562  cbae 2027ce             	jsr fipathnums
  3563  cbb1 b0f4               	bcs fibad
  3564  cbb3 a542               	lda fihastype
  3565  cbb5 f006               	beq +
  3566  cbb7 a536               	lda finct		; TYPE=xx, and no number
  3567  cbb9 d0ec               	bne fibad
  3568  cbbb 8014               	bra ++
  3569  cbbd a536               +	lda finct		; one number, $00-$FF
  3570  cbbf c90100             	cmp #1
  3571  cbc2 d0e3               	bne fibad
  3572  cbc4 a53a               	lda fiaddr+2
  3573  cbc6 d0df               	bne fibad
  3574  cbc8 a538               	lda fiaddr
  3575  cbca c90001             	cmp #$0100
  3576  cbcd b0d8               	bcs fibad
  3577  cbcf 8540               	sta fitype
  3578  cbd1 20c9d1             ++	jsr fisettype
  3579  cbd4 80cb               	bra fidone
  3580                          
  3581                          filoadcmd			; L path addr: load a file into memory
  3582  cbd6 2027ce             	jsr fipathnums
  3583  cbd9 b0cc               	bcs fibad
  3584  cbdb a536               	lda finct
  3585  cbdd c90100             	cmp #1
  3586  cbe0 d0c5               	bne fibad
  3587  cbe2 2038d0             	jsr fibload
  3588  cbe5 b0ba               	bcs fidone
  3589  cbe7 a904dd2001d9       	+PUTS filoaded		; "Loaded $LLLLLL bytes at $AAAAAA"
  3590  cbed a23c00             	ldx #filen
  3591  cbf0 2082cf             	jsr fihex24
  3592  cbf3 a90ddd2001d9       	+PUTS fibytesat
  3593  cbf9 a23800             	ldx #fiaddr
  3594  cbfc 2082cf             	jsr fihex24
  3595  cbff 4cebd8             	jmp ficr
  3596                          
  3597                          ; E path [addr len]: edit a text file in the screen editor (docs/editor.md), with the
  3598                          ; memory given as its buffer, or else BASIC's free memory (FILER in BASIC: "EDBF" at
  3599                          ; FI_EMAGIC, then the address and the length), or else $100000-$17AFFF. The editor's
  3600                          ; entry +3 is called through a JSL in FI_ETRAMP (it takes its table inline)
  3601                          FI_EMAGIC	= $1284			; (above the direct page's variables)
  3602                          FI_EBUF		= $1288
  3603                          FI_ESIZE	= $128c
  3604                          FI_ETAB		= $1290			; the editor's parameter table (12)
  3605                          FI_ETRAMP	= $12a0			; JSL the editor's +3, its table, RTL (8)
  3606                          	!zone fiedit
  3607                          fiedit
  3608  cc02 2027ce             	jsr fipathnums
  3609  cc05 b04e               	bcs .bad
  3610  cc07 a542               	lda fihastype
  3611  cc09 d04a               	bne .bad
  3612  cc0b a536               	lda finct
  3613  cc0d c90200             	cmp #2
  3614  cc10 f046               	beq .go
  3615  cc12 c90000             	cmp #0
  3616  cc15 d03e               	bne .bad
  3617  cc17 6438               	stz fiaddr
  3618  cc19 a91000             	lda #$10
  3619  cc1c 853a               	sta fiaddr+2
  3620  cc1e a900b0             	lda #$b000
  3621  cc21 853c               	sta filen
  3622  cc23 a90700             	lda #$07
  3623  cc26 853e               	sta filen+2
  3624  cc28 ad8412             	lda FI_EMAGIC
  3625  cc2b c94544             	cmp #$4445
  3626  cc2e d028               	bne .go
  3627  cc30 ad8612             	lda FI_EMAGIC+2
  3628  cc33 c94246             	cmp #$4642
  3629  cc36 d020               	bne .go
  3630  cc38 ad8812             	lda FI_EBUF
  3631  cc3b 8538               	sta fiaddr
  3632  cc3d ad8a12             	lda FI_EBUF+2
  3633  cc40 853a               	sta fiaddr+2
  3634  cc42 ad8c12             	lda FI_ESIZE
  3635  cc45 853c               	sta filen
  3636  cc47 ad8e12             	lda FI_ESIZE+2
  3637  cc4a 853e               	sta filen+2
  3638  cc4c 800a               	bra .go
  3639  cc4e a95ddd2001d9       .ne	+PUTS finoed
  3640  cc54 60                 	rts
  3641  cc55 4ca7cb             .bad	jmp fibad
  3642  cc58 e220               .go	+A8			; the editor: JML at $1028 to "IMLEDITR" at +8
  3643  cc5a ad2810             	lda $1028
  3644  cc5d c95c               	cmp #$5c
  3645  cc5f c220               	+A16
  3646  cc61 d0eb               	bne .ne
  3647  cc63 ad2910             	lda $1029
  3648  cc66 8544               	sta fiv
  3649  cc68 ad2b10             	lda $102b
  3650  cc6b 29ff00             	and #$00ff
  3651  cc6e 8546               	sta fiv+2
  3652  cc70 a00800             	ldy #8
  3653  cc73 b744               	lda [fiv],y
  3654  cc75 c9494d             	cmp #$4d49
  3655  cc78 d0d4               	bne .ne
  3656  cc7a a00a00             	ldy #10
  3657  cc7d b744               	lda [fiv],y
  3658  cc7f c94c45             	cmp #$454c
  3659  cc82 d0ca               	bne .ne
  3660  cc84 a00c00             	ldy #12
  3661  cc87 b744               	lda [fiv],y
  3662  cc89 c94449             	cmp #$4944
  3663  cc8c d0c0               	bne .ne
  3664  cc8e a00e00             	ldy #14
  3665  cc91 b744               	lda [fiv],y
  3666  cc93 c95452             	cmp #$5254
  3667  cc96 d0b6               	bne .ne
  3668  cc98 a53c               	lda filen
  3669  cc9a 053e               	ora filen+2
  3670  cc9c f056               	beq .r
  3671  cc9e e220               	+A8			; an empty text: the file is loaded into it
  3672  cca0 a900               	lda #0
  3673  cca2 8738               	sta [fiaddr]
  3674  cca4 c220               	+A16
  3675  cca6 a538               	lda fiaddr		; the table: +0 the buffer, +3 its size, +9 the name
  3676  cca8 8d9012             	sta FI_ETAB
  3677  ccab a539               	lda fiaddr+1
  3678  ccad 8d9112             	sta FI_ETAB+1
  3679  ccb0 a53c               	lda filen
  3680  ccb2 8d9312             	sta FI_ETAB+3
  3681  ccb5 a53d               	lda filen+1
  3682  ccb7 8d9412             	sta FI_ETAB+4
  3683  ccba a9601d             	lda #FI_ARG2
  3684  ccbd 8d9912             	sta FI_ETAB+9
  3685  ccc0 a90000             	lda #0
  3686  ccc3 8d9b12             	sta FI_ETAB+11
  3687  ccc6 e220               	+A8
  3688  ccc8 a922               	lda #$22		; JSL
  3689  ccca 8da012             	sta FI_ETRAMP
  3690  cccd c220               	+A16
  3691  cccf a544               	lda fiv
  3692  ccd1 18                 	clc
  3693  ccd2 690300             	adc #3
  3694  ccd5 8da112             	sta FI_ETRAMP+1
  3695  ccd8 a546               	lda fiv+2
  3696  ccda 690000             	adc #0
  3697  ccdd e220               	+A8
  3698  ccdf 8da312             	sta FI_ETRAMP+3
  3699  cce2 c220               	+A16
  3700  cce4 a99012             	lda #FI_ETAB
  3701  cce7 8da412             	sta FI_ETRAMP+4
  3702  ccea a9006b             	lda #$6b00		; (bank 0), RTL
  3703  cced 8da612             	sta FI_ETRAMP+6
  3704  ccf0 22a01200           	jsl FI_ETRAMP
  3705  ccf4 60                 .r	rts
  3706                          
  3707                          	!zone fidelete
  3708                          fidelete			; D path: delete a file or an empty directory, after asking
  3709  ccf5 ad001d             	lda FI_ARG
  3710  ccf8 29ff00             	and #$00ff
  3711  ccfb d003               	bne +
  3712  ccfd 4ca7cb             	jmp fibad
  3713  cd00 852c               +	sta fit2
  3714  cd02 a9f3dc2001d9       	+PUTS fidelq
  3715  cd08 a20000             	ldx #0
  3716  cd0b bd011d             -	lda FI_ARG+1,x
  3717  cd0e 20ded8             	jsr fiputc
  3718  cd11 e8                 	inx
  3719  cd12 e42c               	cpx fit2
  3720  cd14 d0f5               	bne -
  3721  cd16 a9fbdc2001d9       	+PUTS fiynq
  3722  cd1c 209cd9             	jsr figetline
  3723  cd1f a20000             	ldx #0
  3724  cd22 bd001c             -	lda FI_LINE,x
  3725  cd25 29ff00             	and #$00ff
  3726  cd28 c92000             	cmp #' '
  3727  cd2b d003               	bne +
  3728  cd2d e8                 	inx
  3729  cd2e 80f2               	bra -
  3730  cd30 092000             +	ora #$20		; (Y and y, and nothing else, OR $20 to y)
  3731  cd33 c97900             	cmp #'y'
  3732  cd36 d01a               	bne +
  3733  cd38 a90100             	lda #1			; DESTROY
  3734  cd3b 8d501c             	sta FI_PARM
  3735  cd3e a9001d             	lda #FI_ARG
  3736  cd41 8d511c             	sta FI_PARM+1
  3737  cd44 9c531c             	stz FI_PARM+3
  3738  cd47 2200b21dc1501c00   	+MLI $c1
  3739  cd4f 4ca1cb             	jmp fidone
  3740  cd52 60                 +	rts
  3741                          
  3742                          	!zone fisplit
  3743                          fisplit				; split FI_ARG at its first space(s): FI_ARG = what's before,
  3744  cd53 ad001d             	lda FI_ARG		; FI_ARG2 = what's after. Carry set if there aren't two parts
  3745  cd56 29ff00             	and #$00ff
  3746  cd59 8528               	sta fit0		; the length
  3747  cd5b a20000             	ldx #0
  3748  cd5e e428               .s	cpx fit0
  3749  cd60 b03c               	bcs .no			; no space: there's no second part
  3750  cd62 bd011d             	lda FI_ARG+1,x
  3751  cd65 29ff00             	and #$00ff
  3752  cd68 c92000             	cmp #' '
  3753  cd6b f003               	beq +
  3754  cd6d e8                 	inx
  3755  cd6e 80ee               	bra .s
  3756  cd70 8a                 +	txa			; (the argument has no leading spaces: X isn't 0)
  3757  cd71 e220               	+A8
  3758  cd73 8d001d             	sta FI_ARG
  3759  cd76 c220               	+A16
  3760  cd78 e8                 -	inx			; (trailing spaces are gone: something follows)
  3761  cd79 bd011d             	lda FI_ARG+1,x
  3762  cd7c 29ff00             	and #$00ff
  3763  cd7f c92000             	cmp #' '
  3764  cd82 f0f4               	beq -
  3765  cd84 a00100             	ldy #1
  3766  cd87 e220               	+A8
  3767  cd89 bd011d             -	lda FI_ARG+1,x
  3768  cd8c 99601d             	sta FI_ARG2,y
  3769  cd8f c8                 	iny
  3770  cd90 e8                 	inx
  3771  cd91 e428               	cpx fit0
  3772  cd93 90f4               	bcc -
  3773  cd95 88                 	dey
  3774  cd96 98                 	tya
  3775  cd97 8d601d             	sta FI_ARG2
  3776  cd9a c220               	+A16
  3777  cd9c 18                 	clc
  3778  cd9d 60                 	rts
  3779  cd9e 38                 .no	sec
  3780  cd9f 60                 	rts
  3781                          
  3782                          	!zone finametype
  3783                          finametype			; a file type's name at FI_ARG+1,X: TXT, BIN, BAS, SYS ... (the
  3784  cda0 9b                 	txy			; catalog's names, any case), a whole word -> A = the type, X
  3785  cda1 98                 	tya			; past it, carry clear. Carry set (X kept) if it isn't one
  3786  cda2 18                 	clc
  3787  cda3 690300             	adc #3
  3788  cda6 c528               	cmp fit0
  3789  cda8 f00d               	beq .w			; three characters left
  3790  cdaa b065               	bcs .no
  3791  cdac b9041d             	lda FI_ARG+4,y		; a longer word?
  3792  cdaf 29ff00             	and #$00ff
  3793  cdb2 c92000             	cmp #' '
  3794  cdb5 d05a               	bne .no
  3795  cdb7 a20000             .w	ldx #0
  3796  cdba e03800             .e	cpx #fitypesend - fitypes
  3797  cdbd f052               	beq .no
  3798  cdbf bf7ede1d           	lda+3 CBL+fitypes+1,x
  3799  cdc3 29ff00             	and #$00ff
  3800  cdc6 8544               	sta fiv
  3801  cdc8 b9011d             	lda FI_ARG+1,y
  3802  cdcb 2016ce             	jsr .up
  3803  cdce c544               	cmp fiv
  3804  cdd0 d039               	bne .nx
  3805  cdd2 bf7fde1d           	lda+3 CBL+fitypes+2,x
  3806  cdd6 29ff00             	and #$00ff
  3807  cdd9 8544               	sta fiv
  3808  cddb b9021d             	lda FI_ARG+2,y
  3809  cdde 2016ce             	jsr .up
  3810  cde1 c544               	cmp fiv
  3811  cde3 d026               	bne .nx
  3812  cde5 bf80de1d           	lda+3 CBL+fitypes+3,x
  3813  cde9 29ff00             	and #$00ff
  3814  cdec 8544               	sta fiv
  3815  cdee b9031d             	lda FI_ARG+3,y
  3816  cdf1 2016ce             	jsr .up
  3817  cdf4 c544               	cmp fiv
  3818  cdf6 d013               	bne .nx
  3819  cdf8 6444               	stz fiv			; found
  3820  cdfa bf7dde1d           	lda+3 CBL+fitypes,x
  3821  cdfe 29ff00             	and #$00ff
  3822  ce01 48                 	pha
  3823  ce02 98                 	tya
  3824  ce03 18                 	clc
  3825  ce04 690300             	adc #3
  3826  ce07 aa                 	tax
  3827  ce08 68                 	pla
  3828  ce09 18                 	clc
  3829  ce0a 60                 	rts
  3830  ce0b e8                 .nx	inx
  3831  ce0c e8                 	inx
  3832  ce0d e8                 	inx
  3833  ce0e e8                 	inx
  3834  ce0f 80a9               	bra .e
  3835  ce11 6444               .no	stz fiv
  3836  ce13 bb                 	tyx
  3837  ce14 38                 	sec
  3838  ce15 60                 	rts
  3839  ce16 29ff00             .up	and #$00ff		; A upper case
  3840  ce19 c96100             	cmp #'a'
  3841  ce1c 9008               	bcc +
  3842  ce1e c97b00             	cmp #'z'+1
  3843  ce21 b003               	bcs +
  3844  ce23 e91f00             	sbc #$1f		; (carry clear: - $20)
  3845  ce26 60                 +	rts
  3846                          
  3847                          	!zone fipathnums
  3848                          fipathnums			; FI_ARG as a path, then up to 2 hex numbers ($1234, 1234 or 1234h,
  3849  ce27 ad001d             	lda FI_ARG		; up to $FFFFFF) and a TYPE=xx (00-FF, the same forms), separated
  3850  ce2a 29ff00             	and #$00ff		; by spaces: the path -> FI_ARG2, the numbers -> fiaddr, filen,
  3851  ce2d 8528               	sta fit0		; finct = how many; the type -> fitype ($06 if none: fihastype
  3852  ce2f a90600             	lda #$06		; 0). Carry set if there's no path, a number isn't one, there
  3853  ce32 8540               	sta fitype		; are more than 2, or more than one TYPE=
  3854  ce34 6442               	stz fihastype
  3855  ce36 a20000             	ldx #0
  3856  ce39 e220               	+A8
  3857  ce3b e428               -	cpx fit0
  3858  ce3d b00d               	bcs +
  3859  ce3f bd011d             	lda FI_ARG+1,x
  3860  ce42 c920               	cmp #' '
  3861  ce44 f006               	beq +
  3862  ce46 9d611d             	sta FI_ARG2+1,x
  3863  ce49 e8                 	inx
  3864  ce4a 80ef               	bra -
  3865  ce4c 8a                 +	txa
  3866  ce4d 8d601d             	sta FI_ARG2
  3867  ce50 c220               	+A16
  3868  ce52 e00000             	cpx #0
  3869  ce55 d002               	bne +
  3870  ce57 38                 	sec			; no path
  3871  ce58 60                 	rts
  3872  ce59 6436               +	stz finct
  3873  ce5b 8002               	bra .n
  3874  ce5d 18                 .ok	clc
  3875  ce5e 60                 	rts
  3876  ce5f e428               .n	cpx fit0		; spaces
  3877  ce61 b0fa               	bcs .ok
  3878  ce63 bd011d             	lda FI_ARG+1,x
  3879  ce66 29ff00             	and #$00ff
  3880  ce69 c92000             	cmp #' '
  3881  ce6c d003               	bne .h
  3882  ce6e e8                 	inx
  3883  ce6f 80ee               	bra .n
  3884  ce71 20a0cd             .h	jsr finametype		; a type's name on its own: as TYPE=name
  3885  ce74 b010               	bcs .h2
  3886  ce76 a442               	ldy fihastype
  3887  ce78 f002               	beq +
  3888  ce7a 38                 	sec			; a second type
  3889  ce7b 60                 	rts
  3890  ce7c 8540               +	sta fitype
  3891  ce7e a90100             	lda #1
  3892  ce81 8542               	sta fihastype
  3893  ce83 82d9ff             	brl .n
  3894  ce86 642c               .h2	stz fit2		; fit2: 0 a number, 1 the type
  3895  ce88 6444               	stz fiv
  3896  ce8a 6446               	stz fiv+2
  3897  ce8c 642a               	stz fit1		; its digits
  3898  ce8e 8a                 	txa			; TYPE= (any case)?
  3899  ce8f 18                 	clc
  3900  ce90 690500             	adc #5
  3901  ce93 c528               	cmp fit0
  3902  ce95 f002               	beq +
  3903  ce97 b048               	bcs .num
  3904  ce99 862a               +	stx fit1		; (where the token starts)
  3905  ce9b a919dd             	lda #fitypeeq
  3906  ce9e 8500               	sta fisp
  3907  cea0 a91d00             	lda #CBL >> 16
  3908  cea3 8502               	sta fisp+2
  3909  cea5 a00000             	ldy #0
  3910  cea8 bd011d             -	lda FI_ARG+1,x
  3911  ceab 29df00             	and #$00df
  3912  ceae 8544               	sta fiv
  3913  ceb0 b700               	lda [fisp],y
  3914  ceb2 29df00             	and #$00df
  3915  ceb5 c544               	cmp fiv
  3916  ceb7 d022               	bne .notype
  3917  ceb9 e8                 	inx
  3918  ceba c8                 	iny
  3919  cebb c00500             	cpy #5
  3920  cebe d0e8               	bne -
  3921  cec0 6444               	stz fiv
  3922  cec2 642a               	stz fit1
  3923  cec4 a542               	lda fihastype
  3924  cec6 d058               	bne .no			; a second TYPE=
  3925  cec8 e62c               	inc fit2
  3926  ceca 20a0cd             	jsr finametype		; TYPE=name
  3927  cecd b019               	bcs .dol
  3928  cecf 8540               	sta fitype
  3929  ced1 a90100             	lda #1
  3930  ced4 8542               	sta fihastype
  3931  ced6 642c               	stz fit2
  3932  ced8 8284ff             	brl .n
  3933  cedb 6444               .notype	stz fiv			; (a number: back to the token's start)
  3934  cedd a62a               	ldx fit1
  3935  cedf 642a               	stz fit1
  3936  cee1 a536               .num	lda finct
  3937  cee3 c90200             	cmp #2
  3938  cee6 f038               	beq .no			; a third number
  3939  cee8 bd011d             .dol	lda FI_ARG+1,x
  3940  ceeb 29ff00             	and #$00ff
  3941  ceee c92400             	cmp #'$'
  3942  cef1 d001               	bne .d
  3943  cef3 e8                 	inx
  3944  cef4 e428               .d	cpx fit0
  3945  cef6 b05c               	bcs .de
  3946  cef8 bd011d             	lda FI_ARG+1,x
  3947  cefb 29ff00             	and #$00ff
  3948  cefe c92000             	cmp #' '
  3949  cf01 f051               	beq .de
  3950  cf03 c96100             	cmp #'a'
  3951  cf06 9003               	bcc +
  3952  cf08 e92000             	sbc #$20
  3953  cf0b c94800             +	cmp #'H'		; a final h
  3954  cf0e d012               	bne .dg
  3955  cf10 e8                 	inx
  3956  cf11 e428               	cpx fit0
  3957  cf13 b03f               	bcs .de
  3958  cf15 bd011d             	lda FI_ARG+1,x
  3959  cf18 29ff00             	and #$00ff
  3960  cf1b c92000             	cmp #' '
  3961  cf1e f034               	beq .de
  3962  cf20 38                 .no	sec
  3963  cf21 60                 	rts
  3964  cf22 38                 .dg	sec
  3965  cf23 e93000             	sbc #'0'
  3966  cf26 90f8               	bcc .no
  3967  cf28 c90a00             	cmp #10
  3968  cf2b 900d               	bcc .dv
  3969  cf2d e90700             	sbc #'A'-'0'-10
  3970  cf30 c90a00             	cmp #10
  3971  cf33 90eb               	bcc .no
  3972  cf35 c91000             	cmp #16
  3973  cf38 b0e6               	bcs .no
  3974  cf3a a00400             .dv	ldy #4
  3975  cf3d 0644               -	asl fiv
  3976  cf3f 2646               	rol fiv+2
  3977  cf41 88                 	dey
  3978  cf42 d0f9               	bne -
  3979  cf44 0544               	ora fiv
  3980  cf46 8544               	sta fiv
  3981  cf48 a546               	lda fiv+2
  3982  cf4a c90001             	cmp #$0100
  3983  cf4d b0d1               	bcs .no			; past $FFFFFF
  3984  cf4f e62a               	inc fit1
  3985  cf51 e8                 	inx
  3986  cf52 80a0               	bra .d
  3987  cf54 a52a               .de	lda fit1
  3988  cf56 f0c8               	beq .no			; no digits
  3989  cf58 a52c               	lda fit2
  3990  cf5a f012               	beq .nm
  3991  cf5c a546               	lda fiv+2		; the type: $00-$FF
  3992  cf5e d0c0               	bne .no
  3993  cf60 a544               	lda fiv
  3994  cf62 c90001             	cmp #$0100
  3995  cf65 b0b9               	bcs .no
  3996  cf67 8540               	sta fitype
  3997  cf69 e642               	inc fihastype
  3998  cf6b 4c5fce             	jmp .n
  3999  cf6e a536               .nm	lda finct
  4000  cf70 0a                 	asl
  4001  cf71 0a                 	asl
  4002  cf72 a8                 	tay
  4003  cf73 a544               	lda fiv
  4004  cf75 993812             	sta+2 FIDP+fiaddr,y
  4005  cf78 a546               	lda fiv+2
  4006  cf7a 993a12             	sta+2 FIDP+fiaddr+2,y
  4007  cf7d e636               	inc finct
  4008  cf7f 4c5fce             	jmp .n
  4009                          
  4010                          fihex24				; the 24 bit number at the direct page address X, in hex
  4011  cf82 b502               	lda 2,x
  4012  cf84 2019d9             	jsr fihex8
  4013  cf87 b501               	lda 1,x
  4014  cf89 2019d9             	jsr fihex8
  4015  cf8c b500               	lda 0,x
  4016  cf8e 4c19d9             	jmp fihex8
  4017                          
  4018                          	!zone fibsave
  4019                          fibsave				; S: save filen bytes at fiaddr as the file FI_ARG2, of type
  4020  cf91 6448               	stz fikref1		; fitype (aux type: the address' low 16 bits). A file of that
  4021  cf93 644a               	stz fikref2		; name and type is replaced; a directory or another type: $4A.
  4022  cf95 209cd2             	jsr fiendchk		; Past $200000: $56
  4023  cf98 a95600             	lda #$56
  4024  cf9b 9001               	bcc +
  4025  cf9d 60                 	rts
  4026  cf9e a2601d             +	ldx #FI_ARG2		; is it there?
  4027  cfa1 2033d2             	jsr figetinfo
  4028  cfa4 9006               	bcc .there
  4029  cfa6 c94600             	cmp #$46
  4030  cfa9 f023               	beq .make
  4031  cfab 60                 	rts
  4032  cfac adb81d             .there	lda FI_INFO+8
  4033  cfaf 29ff00             	and #$00ff
  4034  cfb2 c90d00             	cmp #$0d
  4035  cfb5 b00a               	bcs .e4a		; a directory or a volume
  4036  cfb7 adb51d             	lda FI_INFO+5
  4037  cfba 29ff00             	and #$00ff
  4038  cfbd c540               	cmp fitype
  4039  cfbf f005               	beq +
  4040  cfc1 a94a00             .e4a	lda #$4a
  4041  cfc4 38                 	sec
  4042  cfc5 60                 	rts
  4043  cfc6 a2601d             +	ldx #FI_ARG2		; DESTROY the old one
  4044  cfc9 2024d2             	jsr fidestroy
  4045  cfcc b05c               	bcs .x
  4046  cfce a90700             .make	lda #7			; CREATE it: aux type = the address, dated now
  4047  cfd1 a2601d             	ldx #FI_ARG2
  4048  cfd4 201ad2             	jsr fiparm
  4049  cfd7 a540               	lda fitype
  4050  cfd9 eb                 	xba
  4051  cfda 09c300             	ora #$00c3
  4052  cfdd 8d541c             	sta FI_PARM+4
  4053  cfe0 a538               	lda fiaddr
  4054  cfe2 8d561c             	sta FI_PARM+6
  4055  cfe5 a90100             	lda #$0001
  4056  cfe8 8d581c             	sta FI_PARM+8
  4057  cfeb 9c591c             	stz FI_PARM+9
  4058  cfee 9c5b1c             	stz FI_PARM+11
  4059  cff1 2200b21dc0501c00   	+MLI $c0
  4060  cff9 b02f               	bcs .x
  4061  cffb a2601d             	ldx #FI_ARG2
  4062  cffe a900a0             	lda #FI_IOBUF & $ffff
  4063  d001 2048d2             	jsr fiopen
  4064  d004 b025               	bcs fiundo
  4065  d006 854a               	sta fikref2
  4066  d008 20b4d2             	jsr fistart		; WRITE it, 32K at a time
  4067  d00b a554               -	lda firest
  4068  d00d 0556               	ora firest+2
  4069  d00f f014               	beq +
  4070  d011 a64a               	ldx fikref2
  4071  d013 20c5d2             	jsr fipiece
  4072  d016 2200b21dcb501c00   	+MLI $cb
  4073  d01e b00b               	bcs fiundo
  4074  d020 20ead2             	jsr fiadvance
  4075  d023 80e6               	bra -
  4076  d025 206ad2             +	jsr ficlose
  4077  d028 b001               	bcs fiundo
  4078  d02a 60                 .x	rts
  4079                          
  4080                          fiundo				; (S, CO) close what's open and delete the file FI_ARG2
  4081  d02b 48                 	pha			; with carry set and A = the error (in A)
  4082  d02c 206ad2             	jsr ficlose
  4083  d02f a2601d             	ldx #FI_ARG2
  4084  d032 2024d2             	jsr fidestroy
  4085  d035 68                 	pla
  4086  d036 38                 	sec
  4087  d037 60                 	rts
  4088                          
  4089                          	!zone fibload
  4090                          fibload				; L: load the file FI_ARG2 at fiaddr (all of it): filen = its
  4091  d038 6448               	stz fikref1		; length. Past $200000, or (some of it) into the MLI's and
  4092  d03a 644a               	stz fikref2		; the filer's memory ($1000-$1FFF) or the I/O buffer: $56
  4093  d03c a2601d             	ldx #FI_ARG2
  4094  d03f 2033d2             	jsr figetinfo
  4095  d042 9001               	bcc +
  4096  d044 60                 	rts
  4097  d045 adb81d             +	lda FI_INFO+8
  4098  d048 29ff00             	and #$00ff
  4099  d04b c90d00             	cmp #$0d
  4100  d04e 9004               	bcc +
  4101  d050 a94b00             	lda #$4b		; a directory or a volume
  4102  d053 60                 	rts
  4103  d054 a2601d             +	ldx #FI_ARG2
  4104  d057 a900a0             	lda #FI_IOBUF & $ffff
  4105  d05a 2048d2             	jsr fiopen
  4106  d05d 9001               	bcc +
  4107  d05f 60                 	rts
  4108  d060 8548               +	sta fikref1
  4109  d062 a90200             	lda #2			; GET_EOF -> filen
  4110  d065 8d501c             	sta FI_PARM
  4111  d068 a548               	lda fikref1
  4112  d06a 8d511c             	sta FI_PARM+1
  4113  d06d 2200b21dd1501c00   	+MLI $d1
  4114  d075 b064               	bcs .c
  4115  d077 ad521c             	lda FI_PARM+2
  4116  d07a 853c               	sta filen
  4117  d07c ad541c             	lda FI_PARM+4
  4118  d07f 29ff00             	and #$00ff
  4119  d082 853e               	sta filen+2
  4120  d084 209cd2             	jsr fiendchk		; where it goes: in memory,
  4121  d087 a95600             	lda #$56
  4122  d08a b04f               	bcs .c
  4123  d08c a53c               	lda filen
  4124  d08e 053e               	ora filen+2
  4125  d090 f029               	beq .rd
  4126  d092 a54c               	lda fitop		; and clear of what's in use: fitop = the last byte. As
  4127  d094 d002               	bne +			; all the limits are on $100 boundaries, the page numbers
  4128  d096 c64e               	dec fitop+2		; (fiaddr+1, fitop+1) are compared
  4129  d098 c64c               +	dec fitop
  4130  d09a a539               	lda fiaddr+1		; [$1000, $2000)
  4131  d09c c92000             	cmp #$0020
  4132  d09f b007               	bcs +
  4133  d0a1 a54d               	lda fitop+1
  4134  d0a3 c91000             	cmp #$0010
  4135  d0a6 b00e               	bcs .bad
  4136  d0a8 a539               +	lda fiaddr+1		; [$17A000, $17A400)
  4137  d0aa c9a417             	cmp #(FI_IOBUF + 1024) >> 8
  4138  d0ad b00c               	bcs .rd
  4139  d0af a54d               	lda fitop+1
  4140  d0b1 c9a017             	cmp #FI_IOBUF >> 8
  4141  d0b4 9005               	bcc .rd
  4142  d0b6 a95600             .bad	lda #$56
  4143  d0b9 8020               	bra .c
  4144  d0bb 20b4d2             .rd	jsr fistart		; READ it, 32K at a time
  4145  d0be a554               -	lda firest
  4146  d0c0 0556               	ora firest+2
  4147  d0c2 f01e               	beq .done
  4148  d0c4 a648               	ldx fikref1
  4149  d0c6 20c5d2             	jsr fipiece
  4150  d0c9 2200b21dca501c00   	+MLI $ca
  4151  d0d1 b008               	bcs .c
  4152  d0d3 20ead2             	jsr fiadvance
  4153  d0d6 d0e6               	bne -
  4154  d0d8 a94c00             	lda #$4c		; (nothing came: it's shorter than it was)
  4155  d0db 48                 .c	pha			; close it, keep the error
  4156  d0dc 206ad2             	jsr ficlose
  4157  d0df 68                 	pla
  4158  d0e0 38                 	sec
  4159  d0e1 60                 .x	rts
  4160  d0e2 206ad2             .done	jsr ficlose
  4161  d0e5 60                 	rts
  4162                          
  4163                          	!zone ficopy
  4164                          ficopy				; CO: copy the file FI_ARG to FI_ARG2 (which mustn't be there:
  4165  d0e6 6448               	stz fikref1		; $47) with the same contents, types, access and dates. A
  4166  d0e8 644a               	stz fikref2		; directory can't be copied ($4B). If anything goes wrong once
  4167  d0ea a2001d             	ldx #FI_ARG		; the copy exists, it's closed and deleted again
  4168  d0ed 2033d2             	jsr figetinfo
  4169  d0f0 9001               	bcc +
  4170  d0f2 60                 	rts
  4171  d0f3 adb81d             +	lda FI_INFO+8
  4172  d0f6 29ff00             	and #$00ff
  4173  d0f9 c90d00             	cmp #$0d
  4174  d0fc 9004               	bcc +
  4175  d0fe a94b00             	lda #$4b		; a directory or a volume
  4176  d101 60                 	rts
  4177  d102 a90700             +	lda #7			; CREATE the copy: unlocked, the source's types and
  4178  d105 a2601d             	ldx #FI_ARG2		; creation date
  4179  d108 201ad2             	jsr fiparm
  4180  d10b adb41d             	lda FI_INFO+4
  4181  d10e 2900ff             	and #$ff00
  4182  d111 09c300             	ora #$00c3
  4183  d114 8d541c             	sta FI_PARM+4
  4184  d117 adb61d             	lda FI_INFO+6
  4185  d11a 8d561c             	sta FI_PARM+6
  4186  d11d a90100             	lda #$0001
  4187  d120 8d581c             	sta FI_PARM+8
  4188  d123 adbf1d             	lda FI_INFO+15
  4189  d126 8d591c             	sta FI_PARM+9
  4190  d129 adc11d             	lda FI_INFO+17
  4191  d12c 8d5b1c             	sta FI_PARM+11
  4192  d12f 2200b21dc0501c00   	+MLI $c0
  4193  d137 9001               	bcc +			; (nothing made yet: there's nothing to undo)
  4194  d139 60                 	rts
  4195  d13a a2001d             +	ldx #FI_ARG		; OPEN both
  4196  d13d a900a0             	lda #FI_IOBUF & $ffff
  4197  d140 2048d2             	jsr fiopen
  4198  d143 b04a               	bcs .undo
  4199  d145 8548               	sta fikref1
  4200  d147 a2601d             	ldx #FI_ARG2
  4201  d14a a900a4             	lda #FI_IOBUF2 & $ffff
  4202  d14d 2048d2             	jsr fiopen
  4203  d150 b03d               	bcs .undo
  4204  d152 854a               	sta fikref2
  4205  d154 a900a8             	lda #FI_KBUF & $ffff
  4206  d157 8550               	sta fiptr
  4207  d159 a91700             	lda #FI_KBUF >> 16
  4208  d15c 8552               	sta fiptr+2
  4209  d15e 6456               	stz firest+2
  4210  d160 a90010             .rd	lda #FIBUFSZ		; READ a piece of the source,
  4211  d163 8554               	sta firest
  4212  d165 a648               	ldx fikref1
  4213  d167 20c5d2             	jsr fipiece
  4214  d16a 2200b21dca501c00   	+MLI $ca
  4215  d172 9007               	bcc +
  4216  d174 c94c00             	cmp #$4c
  4217  d177 f019               	beq .done
  4218  d179 8014               	bra .undo
  4219  d17b ad571c             +	lda FI_PARM+7		; and WRITE what came
  4220  d17e 8554               	sta firest
  4221  d180 a64a               	ldx fikref2
  4222  d182 20c5d2             	jsr fipiece
  4223  d185 2200b21dcb501c00   	+MLI $cb
  4224  d18d 90d1               	bcc .rd
  4225  d18f 4c2bd0             .undo	jmp fiundo
  4226  d192 206ad2             .done	jsr ficlose
  4227  d195 b0f8               	bcs .undo
  4228  d197 a90700             	lda #7			; the source's access, types and modification date
  4229  d19a a2601d             	ldx #FI_ARG2
  4230  d19d 201ad2             	jsr fiparm
  4231  d1a0 adb41d             	lda FI_INFO+4
  4232  d1a3 8d541c             	sta FI_PARM+4
  4233  d1a6 adb61d             	lda FI_INFO+6
  4234  d1a9 8d561c             	sta FI_PARM+6
  4235  d1ac 9c581c             	stz FI_PARM+8
  4236  d1af 9c591c             	stz FI_PARM+9
  4237  d1b2 adbb1d             	lda FI_INFO+11
  4238  d1b5 8d5b1c             	sta FI_PARM+11
  4239  d1b8 adbd1d             	lda FI_INFO+13
  4240  d1bb 8d5d1c             	sta FI_PARM+13
  4241  d1be 2200b21dc3501c00   	+MLI $c3
  4242  d1c6 b0c7               	bcs .undo
  4243  d1c8 60                 .x	rts
  4244                          
  4245                          	!zone fisettype
  4246                          fisettype			; T: the file FI_ARG2's type becomes fitype (its access, aux
  4247  d1c9 a2601d             	ldx #FI_ARG2		; type and modification date kept). A directory or a volume:
  4248  d1cc 2033d2             	jsr figetinfo		; $4B
  4249  d1cf b048               	bcs .x
  4250  d1d1 adb81d             	lda FI_INFO+8
  4251  d1d4 29ff00             	and #$00ff
  4252  d1d7 c90d00             	cmp #$0d
  4253  d1da 9004               	bcc +
  4254  d1dc a94b00             	lda #$4b
  4255  d1df 60                 	rts
  4256  d1e0 a90700             +	lda #7
  4257  d1e3 a2601d             	ldx #FI_ARG2
  4258  d1e6 201ad2             	jsr fiparm
  4259  d1e9 adb41d             	lda FI_INFO+4		; the access, the new type
  4260  d1ec 29ff00             	and #$00ff
  4261  d1ef 8528               	sta fit0
  4262  d1f1 a540               	lda fitype
  4263  d1f3 eb                 	xba
  4264  d1f4 0528               	ora fit0
  4265  d1f6 8d541c             	sta FI_PARM+4
  4266  d1f9 adb61d             	lda FI_INFO+6
  4267  d1fc 8d561c             	sta FI_PARM+6
  4268  d1ff 9c581c             	stz FI_PARM+8
  4269  d202 9c591c             	stz FI_PARM+9
  4270  d205 adbb1d             	lda FI_INFO+11
  4271  d208 8d5b1c             	sta FI_PARM+11
  4272  d20b adbd1d             	lda FI_INFO+13
  4273  d20e 8d5d1c             	sta FI_PARM+13
  4274  d211 2200b21dc3501c00   	+MLI $c3
  4275  d219 60                 .x	rts
  4276                          
  4277                          	!zone fihelpers
  4278                          fiparm				; FI_PARM: the parameter count A, the pathname X (bank 0)
  4279  d21a 8d501c             	sta FI_PARM		; (+4 is cleared)
  4280  d21d 8e511c             	stx FI_PARM+1
  4281  d220 9c531c             	stz FI_PARM+3
  4282  d223 60                 	rts
  4283                          
  4284                          fidestroy			; DESTROY the path X (bank 0): carry set, A = the error
  4285  d224 a90100             	lda #1
  4286  d227 201ad2             	jsr fiparm
  4287  d22a 2200b21dc1501c00   	+MLI $c1
  4288  d232 60                 	rts
  4289                          
  4290                          figetinfo			; GET_FILE_INFO of the path X (bank 0) into FI_INFO: carry set,
  4291  d233 a90a00             	lda #$0a		; A = the error
  4292  d236 8db01d             	sta FI_INFO
  4293  d239 8eb11d             	stx FI_INFO+1
  4294  d23c 9cb31d             	stz FI_INFO+3
  4295  d23f 2200b21d           	jsl CBL+core_mli
  4296  d243 c4                 	!byte $c4
  4297  d244 b01d00             	!24 FI_INFO
  4298  d247 60                 	rts
  4299                          
  4300                          fiopen				; OPEN the path X (bank 0) with the I/O buffer $17:A -> A = the
  4301  d248 48                 	pha			; ref_num, or carry set and A = the error
  4302  d249 a90300             	lda #3
  4303  d24c 201ad2             	jsr fiparm
  4304  d24f 68                 	pla
  4305  d250 8d541c             	sta FI_PARM+4
  4306  d253 a91700             	lda #FI_IOBUF >> 16
  4307  d256 8d561c             	sta FI_PARM+6
  4308  d259 2200b21dc8501c00   	+MLI $c8
  4309  d261 b006               	bcs +
  4310  d263 ad571c             	lda FI_PARM+7
  4311  d266 29ff00             	and #$00ff
  4312  d269 60                 +	rts
  4313                          
  4314                          ficlose				; CLOSE the files fikref2 and fikref1 (those open): carry set and
  4315  d26a 6458               	stz fikerr		; A = the first error
  4316  d26c a64a               	ldx fikref2
  4317  d26e 644a               	stz fikref2
  4318  d270 2080d2             	jsr .one
  4319  d273 a648               	ldx fikref1
  4320  d275 6448               	stz fikref1
  4321  d277 2080d2             	jsr .one
  4322  d27a a558               	lda fikerr
  4323  d27c c90100             	cmp #1
  4324  d27f 60                 	rts
  4325  d280 f019               .one	beq +			; (Z: X is 0)
  4326  d282 a90100             	lda #1
  4327  d285 8d501c             	sta FI_PARM
  4328  d288 8e511c             	stx FI_PARM+1
  4329  d28b 2200b21dcc501c00   	+MLI $cc
  4330  d293 9006               	bcc +
  4331  d295 a658               	ldx fikerr
  4332  d297 d002               	bne +
  4333  d299 8558               	sta fikerr
  4334  d29b 60                 +	rts
  4335                          
  4336                          fiendchk			; fitop = fiaddr + filen: carry set if it's past $200000
  4337  d29c a538               	lda fiaddr
  4338  d29e 18                 	clc
  4339  d29f 653c               	adc filen
  4340  d2a1 854c               	sta fitop
  4341  d2a3 a53a               	lda fiaddr+2
  4342  d2a5 653e               	adc filen+2
  4343  d2a7 854e               	sta fitop+2
  4344  d2a9 c92000             	cmp #$0020
  4345  d2ac d005               	bne +
  4346  d2ae a54c               	lda fitop
  4347  d2b0 c90100             	cmp #1
  4348  d2b3 60                 +	rts
  4349                          
  4350                          fistart				; fiptr = fiaddr, firest = filen
  4351  d2b4 a538               	lda fiaddr
  4352  d2b6 8550               	sta fiptr
  4353  d2b8 a53a               	lda fiaddr+2
  4354  d2ba 8552               	sta fiptr+2
  4355  d2bc a53c               	lda filen
  4356  d2be 8554               	sta firest
  4357  d2c0 a53e               	lda filen+2
  4358  d2c2 8556               	sta firest+2
  4359  d2c4 60                 	rts
  4360                          
  4361                          fipiece				; FI_PARM for a READ or WRITE of the ref_num X: the next piece
  4362  d2c5 a90400             	lda #4			; (firest, up to 32K) at fiptr
  4363  d2c8 8d501c             	sta FI_PARM
  4364  d2cb 8e511c             	stx FI_PARM+1
  4365  d2ce a550               	lda fiptr
  4366  d2d0 8d521c             	sta FI_PARM+2
  4367  d2d3 a552               	lda fiptr+2
  4368  d2d5 8d541c             	sta FI_PARM+4
  4369  d2d8 a556               	lda firest+2
  4370  d2da d007               	bne +
  4371  d2dc a554               	lda firest
  4372  d2de c90180             	cmp #$8001
  4373  d2e1 9003               	bcc ++
  4374  d2e3 a90080             +	lda #$8000
  4375  d2e6 8d551c             ++	sta FI_PARM+5
  4376  d2e9 60                 	rts
  4377                          
  4378                          fiadvance			; past the piece moved: fiptr += the trans_count, firest -= it;
  4379  d2ea a550               	lda fiptr		; A = the trans_count (Z if it's 0)
  4380  d2ec 18                 	clc
  4381  d2ed 6d571c             	adc FI_PARM+7
  4382  d2f0 8550               	sta fiptr
  4383  d2f2 a552               	lda fiptr+2
  4384  d2f4 690000             	adc #0
  4385  d2f7 8552               	sta fiptr+2
  4386  d2f9 a554               	lda firest
  4387  d2fb 38                 	sec
  4388  d2fc ed571c             	sbc FI_PARM+7
  4389  d2ff 8554               	sta firest
  4390  d301 a556               	lda firest+2
  4391  d303 e90000             	sbc #0
  4392  d306 8556               	sta firest+2
  4393  d308 ad571c             	lda FI_PARM+7
  4394  d30b 60                 	rts
  4395                          
  4396                          ; ---------------------------------------------------------------- TYPE, HEXDUMP
  4397                          
  4398                          	!zone fishow
  4399                          fityshow			; TYPE path: show a file as text
  4400  d30c a90000             	lda #0
  4401  d30f 8003               	bra +
  4402                          fihexcmd			; H path (HEXDUMP): show a file in hex
  4403  d311 a90100             	lda #1
  4404  d314 855a               +	sta fishex
  4405  d316 ad001d             	lda FI_ARG
  4406  d319 29ff00             	and #$00ff
  4407  d31c d003               	bne +
  4408  d31e 4ca7cb             	jmp fibad
  4409  d321 2027d3             +	jsr fishowfile
  4410  d324 4ca1cb             	jmp fidone
  4411                          
  4412                          fishowfile			; TYPE (fishex 0) or HEXDUMP (fishex 1) the file FI_ARG, a screen
  4413  d327 6448               	stz fikref1		; at a time ("-- press space to continue --": any other key
  4414  d329 644a               	stz fikref2		; stops). TYPE shows it as text (bit 7 ignored; a return or a
  4415  d32b 645c               	stz firow		; line feed starts a new line, a return then a line feed is
  4416  d32d 645e               	stz ficol		; one; other control characters are dots); HEXDUMP as an
  4417  d32f 6464               	stz filastcr		; offset, 16 bytes in hex and as text (8, no text, in 40
  4418  d331 6466               	stz fihn		; columns). Carry set and A = the error
  4419  d333 6468               	stz fioff
  4420  d335 646a               	stz fioff+2
  4421  d337 a95000             	lda #80
  4422  d33a 8562               	sta fiscrw
  4423  d33c a92100             	lda #33
  4424  d33f 8560               	sta firows
  4425  d341 af20fc1b           	lda FI_VIDMODE
  4426  d345 29ff00             	and #$00ff
  4427  d348 c90800             	cmp #8
  4428  d34b d00a               	bne +
  4429  d34d a92800             	lda #40
  4430  d350 8562               	sta fiscrw
  4431  d352 a91000             	lda #16
  4432  d355 8560               	sta firows
  4433  d357 a2001d             +	ldx #FI_ARG
  4434  d35a a900a0             	lda #FI_IOBUF & $ffff
  4435  d35d 2048d2             	jsr fiopen
  4436  d360 9001               	bcc +
  4437  d362 60                 	rts
  4438  d363 8548               +	sta fikref1
  4439  d365 a900a8             .rd	lda #FI_KBUF & $ffff	; READ 512 bytes
  4440  d368 8550               	sta fiptr
  4441  d36a a91700             	lda #FI_KBUF >> 16
  4442  d36d 8552               	sta fiptr+2
  4443  d36f a90002             	lda #512
  4444  d372 8554               	sta firest
  4445  d374 6456               	stz firest+2
  4446  d376 a648               	ldx fikref1
  4447  d378 20c5d2             	jsr fipiece
  4448  d37b 2200b21dca501c00   	+MLI $ca
  4449  d383 901b               	bcc .got
  4450  d385 c94c00             	cmp #$4c
  4451  d388 d05c               	bne .c
  4452  d38a a55a               	lda fishex		; the end: the last part line, or a new line
  4453  d38c f009               	beq +
  4454  d38e a566               	lda fihn
  4455  d390 f051               	beq .ok
  4456  d392 206ad4             	jsr fihexline
  4457  d395 804c               	bra .ok
  4458  d397 a55e               +	lda ficol
  4459  d399 f048               	beq .ok
  4460  d39b 2026d4             	jsr fipnl
  4461  d39e 8043               	bra .ok
  4462  d3a0 ad571c             .got	lda FI_PARM+7
  4463  d3a3 857c               	sta ficnt
  4464  d3a5 647e               	stz fiidx
  4465  d3a7 a57e               .b	lda fiidx
  4466  d3a9 c57c               	cmp ficnt
  4467  d3ab f0b8               	beq .rd
  4468  d3ad aa                 	tax
  4469  d3ae bf00a817           	lda+3 FI_KBUF,x
  4470  d3b2 29ff00             	and #$00ff
  4471  d3b5 e67e               	inc fiidx
  4472  d3b7 a65a               	ldx fishex
  4473  d3b9 d007               	bne .hx
  4474  d3bb 20edd3             	jsr fitchar
  4475  d3be b023               	bcs .ok			; stopped
  4476  d3c0 80e5               	bra .b
  4477  d3c2 a666               .hx	ldx fihn
  4478  d3c4 e220               	+A8
  4479  d3c6 956c               	sta fihl,x
  4480  d3c8 c220               	+A16
  4481  d3ca e8                 	inx
  4482  d3cb 8666               	stx fihn
  4483  d3cd a91000             	lda #16
  4484  d3d0 a662               	ldx fiscrw
  4485  d3d2 e02800             	cpx #40
  4486  d3d5 d003               	bne +
  4487  d3d7 a90800             	lda #8
  4488  d3da c566               +	cmp fihn
  4489  d3dc d0c9               	bne .b
  4490  d3de 206ad4             	jsr fihexline
  4491  d3e1 90c4               	bcc .b
  4492  d3e3 4c6ad2             .ok	jmp ficlose		; (its error, if any)
  4493  d3e6 48                 .c	pha			; close it, keep the error
  4494  d3e7 206ad2             	jsr ficlose
  4495  d3ea 68                 	pla
  4496  d3eb 38                 	sec
  4497  d3ec 60                 	rts
  4498                          
  4499                          	!zone fitchar
  4500                          fitchar				; TYPE: show the byte A. Carry set if the reader stopped it
  4501  d3ed 297f00             	and #$007f
  4502  d3f0 c90d00             	cmp #$0d
  4503  d3f3 d004               	bne +
  4504  d3f5 8564               	sta filastcr
  4505  d3f7 802d               	bra fipnl
  4506  d3f9 c90a00             +	cmp #$0a
  4507  d3fc d008               	bne .c
  4508  d3fe a564               	lda filastcr
  4509  d400 f024               	beq fipnl
  4510  d402 6464               	stz filastcr		; (a return, then a line feed)
  4511  d404 18                 	clc
  4512  d405 60                 	rts
  4513  d406 6464               .c	stz filastcr
  4514  d408 c92000             	cmp #' '
  4515  d40b 9005               	bcc .dot
  4516  d40d c97f00             	cmp #$7f
  4517  d410 d003               	bne +
  4518  d412 a92e00             .dot	lda #'.'
  4519  d415 20ded8             +	jsr fiputc
  4520  d418 e65e               	inc ficol
  4521  d41a a55e               	lda ficol
  4522  d41c c562               	cmp fiscrw
  4523  d41e 9004               	bcc .ok
  4524  d420 645e               	stz ficol		; the screen wrapped the line
  4525  d422 8007               	bra fiprow
  4526  d424 18                 .ok	clc
  4527  d425 60                 	rts
  4528                          
  4529                          	!zone fipnl
  4530                          fipnl				; a new line, counted (and a pause when the screen is full).
  4531  d426 20ebd8             	jsr ficr		; Carry set if the reader stops
  4532  d429 645e               	stz ficol
  4533                          fiprow				; one more row on the screen: at a full screen, "-- press space
  4534  d42b e65c               	inc firow		; to continue --" and a key: space goes on (carry clear),
  4535  d42d a55c               	lda firow		; anything else stops (carry set)
  4536  d42f c560               	cmp firows
  4537  d431 9035               	bcc .ok
  4538  d433 645c               	stz firow
  4539  d435 a91edd2001d9       	+PUTS fimore
  4540  d43b 20e4d4             	jsr figetkey
  4541  d43e 48                 	pha
  4542  d43f a20000             	ldx #0			; rub the prompt out
  4543  d442 bf1edd1d           -	lda+3 CBL+fimore,x
  4544  d446 29ff00             	and #$00ff
  4545  d449 f015               	beq +
  4546  d44b a90800             	lda #$08
  4547  d44e 20ded8             	jsr fiputc
  4548  d451 a92000             	lda #' '
  4549  d454 20ded8             	jsr fiputc
  4550  d457 a90800             	lda #$08
  4551  d45a 20ded8             	jsr fiputc
  4552  d45d e8                 	inx
  4553  d45e 80e2               	bra -
  4554  d460 68                 +	pla
  4555  d461 c92000             	cmp #' '
  4556  d464 f002               	beq .ok
  4557  d466 38                 	sec
  4558  d467 60                 	rts
  4559  d468 18                 .ok	clc
  4560  d469 60                 	rts
  4561                          
  4562                          	!zone fihexline
  4563                          fihexline			; HEXDUMP: the fihn bytes in fihl: "oooooo- hh hh ...  - text"
  4564  d46a a26800             	ldx #fioff		; and a counted new line; the offset moves on. Carry set if
  4565  d46d 2082cf             	jsr fihex24		; the reader stopped it
  4566  d470 a93ddd2001d9       	+PUTS fidash+1
  4567  d476 a91000             	lda #16			; the bytes on a line
  4568  d479 a662               	ldx fiscrw
  4569  d47b e02800             	cpx #40
  4570  d47e d003               	bne +
  4571  d480 a90800             	lda #8
  4572  d483 852a               +	sta fit1
  4573  d485 a20000             	ldx #0
  4574  d488 e466               .l	cpx fihn
  4575  d48a b007               	bcs .pad
  4576  d48c b56c               	lda fihl,x
  4577  d48e 2019d9             	jsr fihex8
  4578  d491 8009               	bra .sp
  4579  d493 a92000             .pad	lda #' '		; (past the end of the file)
  4580  d496 20ded8             	jsr fiputc
  4581  d499 20ded8             	jsr fiputc
  4582  d49c a92000             .sp	lda #' '
  4583  d49f 20ded8             	jsr fiputc
  4584  d4a2 e8                 	inx
  4585  d4a3 e42a               	cpx fit1
  4586  d4a5 d0e1               	bne .l
  4587  d4a7 e00800             	cpx #8			; 40 columns: no text
  4588  d4aa f025               	beq .e
  4589  d4ac a93cdd2001d9       	+PUTS fidash
  4590  d4b2 a20000             	ldx #0
  4591  d4b5 e466               .t	cpx fihn
  4592  d4b7 b018               	bcs .e
  4593  d4b9 b56c               	lda fihl,x
  4594  d4bb 29ff00             	and #$00ff
  4595  d4be c92000             	cmp #' '
  4596  d4c1 9005               	bcc .dot
  4597  d4c3 c97f00             	cmp #$7f
  4598  d4c6 9003               	bcc +
  4599  d4c8 a92e00             .dot	lda #'.'
  4600  d4cb 20ded8             +	jsr fiputc
  4601  d4ce e8                 	inx
  4602  d4cf 80e4               	bra .t
  4603  d4d1 a566               .e	lda fihn
  4604  d4d3 18                 	clc
  4605  d4d4 6568               	adc fioff
  4606  d4d6 8568               	sta fioff
  4607  d4d8 a56a               	lda fioff+2
  4608  d4da 690000             	adc #0
  4609  d4dd 856a               	sta fioff+2
  4610  d4df 6466               	stz fihn
  4611  d4e1 4c26d4             	jmp fipnl
  4612                          
  4613                          figetkey			; wait for a key -> A
  4614  d4e4 e220               	+A8
  4615  d4e6 af00fc1b           -	lda FI_KEYQ_SIZE
  4616  d4ea f0fa               	beq -
  4617  d4ec af01fc1b           	lda FI_KEYQ_WAITING
  4618  d4f0 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  4619  d4f4 c220               	+A16
  4620  d4f6 29ff00             	and #$00ff
  4621  d4f9 60                 	rts
  4622                          
  4623                          ; ---------------------------------------------------------------- CATALOG
  4624                          
  4625                          	!zone ficatalog
  4626                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
  4627  d4fa 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
  4628  d4fb 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
  4629  d4fc c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  4630  d4fe da                 	phx
  4631  d4ff 5a                 	phy
  4632  d500 0b                 	phd
  4633  d501 8b                 	phb
  4634  d502 a8                 	tay
  4635  d503 a90012             	lda #FIDP
  4636  d506 5b                 	tcd
  4637  d507 f40000             	pea $0000
  4638  d50a ab                 	plb
  4639  d50b ab                 	plb
  4640  d50c 8416               	sty ficpath
  4641  d50e 8a                 	txa
  4642  d50f 29ff00             	and #$00ff
  4643  d512 8518               	sta ficpath+2
  4644  d514 203bd5             	jsr fidocat
  4645  d517 29ff00             	and #$00ff
  4646  d51a 851a               	sta fierr
  4647  d51c e220               	+A8			; 1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
  4648  d51e a309               	lda 9,s
  4649  d520 297c               	and #$7c
  4650  d522 a61a               	ldx fierr
  4651  d524 d004               	bne +
  4652  d526 0902               	ora #$02
  4653  d528 8002               	bra ++
  4654  d52a 0901               +	ora #$01
  4655  d52c 8309               ++	sta 9,s
  4656  d52e c220               	+A16
  4657  d530 ab                 	plb
  4658  d531 2b                 	pld
  4659  d532 7a                 	ply
  4660  d533 fa                 	plx
  4661  d534 28                 	plp
  4662  d535 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
  4663  d539 28                 	plp
  4664  d53a 6b                 	rtl
  4665                          
  4666                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
  4667                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
  4668                          	!zone fidocat
  4669                          fidocat
  4670  d53b 6424               	stz fishort
  4671  d53d af20fc1b           	lda FI_VIDMODE
  4672  d541 29ff00             	and #$00ff
  4673  d544 c90800             	cmp #$0008
  4674  d547 d002               	bne +
  4675  d549 e624               	inc fishort
  4676  d54b a9701c             +	lda #FI_SAVEPFX
  4677  d54e 209bca             	jsr figetpfx
  4678  d551 a516               	lda ficpath
  4679  d553 0518               	ora ficpath+2
  4680  d555 d019               	bne .path
  4681  d557 a24000             	ldx #64			; the prefix
  4682  d55a bd701c             -	lda FI_SAVEPFX,x
  4683  d55d 9db41c             	sta FI_FULL,x
  4684  d560 ca                 	dex
  4685  d561 ca                 	dex
  4686  d562 10f6               	bpl -
  4687  d564 adb41c             	lda FI_FULL
  4688  d567 29ff00             	and #$00ff
  4689  d56a d035               	bne .go
  4690  d56c a94000             	lda #$40		; (no prefix)
  4691  d56f 60                 	rts
  4692  d570 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
  4693  d572 8d511c             	sta FI_PARM+1		; the old one back
  4694  d575 a518               	lda ficpath+2
  4695  d577 8d531c             	sta FI_PARM+3
  4696  d57a e220               	+A8
  4697  d57c a901               	lda #1
  4698  d57e 8d501c             	sta FI_PARM
  4699  d581 c220               	+A16
  4700  d583 2200b21dc6501c00   	+MLI $c6
  4701  d58b 9001               	bcc +
  4702  d58d 60                 	rts
  4703  d58e a9b41c             +	lda #FI_FULL
  4704  d591 209bca             	jsr figetpfx
  4705  d594 a24000             	ldx #64			; the prefix back as it was: copied straight into the
  4706  d597 bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
  4707  d59a 9d001a             	sta FI_MLIPFX,x
  4708  d59d ca                 	dex
  4709  d59e ca                 	dex
  4710  d59f 10f6               	bpl -
  4711  d5a1 adb41c             .go	lda FI_FULL		; the path, without its final /
  4712  d5a4 29ff00             	and #$00ff
  4713  d5a7 3a                 	dec
  4714  d5a8 8528               	sta fit0
  4715  d5aa a20000             	ldx #0
  4716  d5ad e428               -	cpx fit0
  4717  d5af f009               	beq +
  4718  d5b1 bdb51c             	lda FI_FULL+1,x
  4719  d5b4 20ded8             	jsr fiputc
  4720  d5b7 e8                 	inx
  4721  d5b8 80f3               	bra -
  4722  d5ba 20ebd8             +	jsr ficr
  4723  d5bd 20ebd8             	jsr ficr
  4724  d5c0 a984dd             	lda #fihdr80
  4725  d5c3 a624               	ldx fishort
  4726  d5c5 f003               	beq +
  4727  d5c7 a9d6dd             	lda #fihdr40
  4728  d5ca 2001d9             +	jsr fiputs
  4729  d5cd 20ebd8             	jsr ficr
  4730  d5d0 a9b41c             	lda #FI_FULL		; OPEN
  4731  d5d3 8d511c             	sta FI_PARM+1
  4732  d5d6 9c531c             	stz FI_PARM+3
  4733  d5d9 a900a0             	lda #FI_IOBUF & $ffff
  4734  d5dc 8d541c             	sta FI_PARM+4
  4735  d5df a91700             	lda #FI_IOBUF >> 16
  4736  d5e2 8d561c             	sta FI_PARM+6
  4737  d5e5 e220               	+A8
  4738  d5e7 a903               	lda #3
  4739  d5e9 8d501c             	sta FI_PARM
  4740  d5ec c220               	+A16
  4741  d5ee 2200b21dc8501c00   	+MLI $c8
  4742  d5f6 9001               	bcc +
  4743  d5f8 60                 	rts
  4744  d5f9 ad571c             +	lda FI_PARM+7
  4745  d5fc 29ff00             	and #$00ff
  4746  d5ff 8526               	sta firef
  4747  d601 a90100             	lda #1
  4748  d604 851c               	sta fifirst
  4749  d606 a9001e             .rd	lda #FI_DIRBLK		; READ a block
  4750  d609 8d521c             	sta FI_PARM+2
  4751  d60c 9c541c             	stz FI_PARM+4
  4752  d60f a90002             	lda #512
  4753  d612 8d551c             	sta FI_PARM+5
  4754  d615 e220               	+A8
  4755  d617 a904               	lda #4
  4756  d619 8d501c             	sta FI_PARM
  4757  d61c a526               	lda firef
  4758  d61e 8d511c             	sta FI_PARM+1
  4759  d621 c220               	+A16
  4760  d623 2200b21dca501c00   	+MLI $ca
  4761  d62b 900b               	bcc +
  4762  d62d c94c00             	cmp #$4c		; the end; any other error is returned
  4763  d630 f042               	beq .end
  4764  d632 48                 	pha
  4765  d633 2014d7             	jsr .close
  4766  d636 68                 	pla
  4767  d637 60                 	rts
  4768  d638 ad571c             +	lda FI_PARM+7
  4769  d63b c90002             	cmp #512
  4770  d63e d034               	bne .end
  4771  d640 a90100             	lda #1
  4772  d643 8520               	sta fie
  4773  d645 a9041e             	lda #FI_DIRBLK+4
  4774  d648 851e               	sta fient
  4775  d64a a51c               	lda fifirst
  4776  d64c f007               	beq .e
  4777  d64e e620               	inc fie
  4778  d650 a92b1e             	lda #FI_DIRBLK+4+39
  4779  d653 851e               	sta fient
  4780  d655 b21e               .e	lda (fient)
  4781  d657 29f000             	and #$00f0
  4782  d65a f003               	beq +
  4783  d65c 202bd7             	jsr ficatent
  4784  d65f a51e               +	lda fient
  4785  d661 18                 	clc
  4786  d662 692700             	adc #39
  4787  d665 851e               	sta fient
  4788  d667 e620               	inc fie
  4789  d669 a520               	lda fie
  4790  d66b c90e00             	cmp #14
  4791  d66e d0e5               	bne .e
  4792  d670 641c               	stz fifirst
  4793  d672 8092               	bra .rd
  4794  d674 2014d7             .end	jsr .close
  4795  d677 e220               	+A8			; the volume: "/" and the first name of the path
  4796  d679 a20100             	ldx #1
  4797  d67c bdb41c             -	lda FI_FULL,x
  4798  d67f 9d481d             	sta FI_VOLP,x
  4799  d682 e8                 	inx
  4800  d683 e01100             	cpx #17
  4801  d686 f007               	beq +
  4802  d688 bdb41c             	lda FI_FULL,x
  4803  d68b c92f               	cmp #'/'
  4804  d68d d0ed               	bne -
  4805  d68f ca                 +	dex
  4806  d690 8a                 	txa
  4807  d691 8d481d             	sta FI_VOLP
  4808  d694 c220               	+A16
  4809  d696 a9481d             	lda #FI_VOLP		; GET_FILE_INFO
  4810  d699 8d511c             	sta FI_PARM+1
  4811  d69c 9c531c             	stz FI_PARM+3
  4812  d69f e220               	+A8
  4813  d6a1 a90a               	lda #$0a
  4814  d6a3 8d501c             	sta FI_PARM
  4815  d6a6 c220               	+A16
  4816  d6a8 2200b21dc4501c00   	+MLI $c4
  4817  d6b0 9001               	bcc +
  4818  d6b2 60                 	rts
  4819  d6b3 20ebd8             +	jsr ficr
  4820  d6b6 a524               	lda fishort
  4821  d6b8 d01d               	bne .short
  4822  d6ba a9fddd2001d9       	+PUTS fifree80
  4823  d6c0 20f9d6             	jsr .free
  4824  d6c3 a90ade2001d9       	+PUTS fiused80
  4825  d6c9 2002d7             	jsr .used
  4826  d6cc a91cde2001d9       	+PUTS fitotal80
  4827  d6d2 2007d7             	jsr .total
  4828  d6d5 801b               	bra .done
  4829  d6d7 a92fde2001d9       .short	+PUTS fifree40
  4830  d6dd 20f9d6             	jsr .free
  4831  d6e0 a935de2001d9       	+PUTS fiused40
  4832  d6e6 2002d7             	jsr .used
  4833  d6e9 a93cde2001d9       	+PUTS fitotal40
  4834  d6ef 2007d7             	jsr .total
  4835  d6f2 20ebd8             .done	jsr ficr
  4836  d6f5 a90000             	lda #0
  4837  d6f8 60                 	rts
  4838  d6f9 ad561c             .free	lda FI_PARM+6		; total - used
  4839  d6fc 38                 	sec
  4840  d6fd ed591c             	sbc FI_PARM+9
  4841  d700 8008               	bra .n5
  4842  d702 ad591c             .used	lda FI_PARM+9
  4843  d705 8003               	bra .n5
  4844  d707 ad561c             .total	lda FI_PARM+6
  4845  d70a 8504               .n5	sta finum
  4846  d70c 6406               	stz finum+2
  4847  d70e a90500             	lda #5
  4848  d711 4c52d9             	jmp fiputdec
  4849  d714 e220               .close	+A8			; CLOSE
  4850  d716 a901               	lda #1
  4851  d718 8d501c             	sta FI_PARM
  4852  d71b a526               	lda firef
  4853  d71d 8d511c             	sta FI_PARM+1
  4854  d720 c220               	+A16
  4855  d722 2200b21dcc501c00   	+MLI $cc
  4856  d72a 60                 	rts
  4857                          
  4858                          	!zone ficatent
  4859                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
  4860  d72b a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
  4861  d72e b11e               	lda (fient),y
  4862  d730 290200             	and #$0002
  4863  d733 f003               	beq +
  4864  d735 a9f6ff             	lda #' '-'*'
  4865  d738 18                 +	clc
  4866  d739 692a00             	adc #'*'
  4867  d73c 20ded8             	jsr fiputc
  4868  d73f b21e               	lda (fient)		; the name
  4869  d741 290f00             	and #$000f
  4870  d744 8528               	sta fit0
  4871  d746 a00100             	ldy #1
  4872  d749 b11e               -	lda (fient),y
  4873  d74b 20ded8             	jsr fiputc
  4874  d74e c428               	cpy fit0
  4875  d750 c8                 	iny
  4876  d751 90f6               	bcc -
  4877  d753 a91000             	lda #16
  4878  d756 38                 	sec
  4879  d757 e528               	sbc fit0
  4880  d759 aa                 	tax
  4881  d75a 20f0d8             	jsr fispaces
  4882  d75d a01000             	ldy #$10		; the type
  4883  d760 b11e               	lda (fient),y
  4884  d762 29ff00             	and #$00ff
  4885  d765 8522               	sta fiet
  4886  d767 2001d8             	jsr fitypename
  4887  d76a a92000             	lda #' '
  4888  d76d 20ded8             	jsr fiputc
  4889  d770 a01300             	ldy #$13		; blocks
  4890  d773 b11e               	lda (fient),y
  4891  d775 8504               	sta finum
  4892  d777 6406               	stz finum+2
  4893  d779 a90600             	lda #6
  4894  d77c 2052d9             	jsr fiputdec
  4895  d77f a524               	lda fishort
  4896  d781 f00f               	beq +
  4897  d783 a92000             	lda #' '
  4898  d786 20ded8             	jsr fiputc
  4899  d789 a02100             	ldy #$21
  4900  d78c 2035d8             	jsr fidatetext
  4901  d78f 4cebd8             	jmp ficr
  4902  d792 a20200             +	ldx #2
  4903  d795 20f0d8             	jsr fispaces
  4904  d798 a02100             	ldy #$21		; modified
  4905  d79b 2035d8             	jsr fidatetext
  4906  d79e a20200             	ldx #2
  4907  d7a1 20f0d8             	jsr fispaces
  4908  d7a4 a01800             	ldy #$18		; created
  4909  d7a7 2035d8             	jsr fidatetext
  4910  d7aa a92000             	lda #' '
  4911  d7ad 20ded8             	jsr fiputc
  4912  d7b0 a01500             	ldy #$15		; the end of file
  4913  d7b3 b11e               	lda (fient),y
  4914  d7b5 8504               	sta finum
  4915  d7b7 c8                 	iny
  4916  d7b8 c8                 	iny
  4917  d7b9 b11e               	lda (fient),y
  4918  d7bb 29ff00             	and #$00ff
  4919  d7be 8506               	sta finum+2
  4920  d7c0 a90800             	lda #8
  4921  d7c3 2052d9             	jsr fiputdec
  4922  d7c6 a01f00             	ldy #$1f
  4923  d7c9 b11e               	lda (fient),y
  4924  d7cb 8528               	sta fit0
  4925  d7cd a522               	lda fiet
  4926  d7cf c90400             	cmp #$04
  4927  d7d2 d014               	bne +
  4928  d7d4 a944de2001d9       	+PUTS fircol
  4929  d7da a528               	lda fit0
  4930  d7dc 8504               	sta finum
  4931  d7de 6406               	stz finum+2
  4932  d7e0 a90500             	lda #5
  4933  d7e3 2052d9             	jsr fiputdec
  4934  d7e6 8016               	bra .nl
  4935  d7e8 c90600             +	cmp #$06
  4936  d7eb d011               	bne .nl
  4937  d7ed a949de2001d9       	+PUTS fiacol
  4938  d7f3 a528               	lda fit0
  4939  d7f5 eb                 	xba
  4940  d7f6 2019d9             	jsr fihex8
  4941  d7f9 a528               	lda fit0
  4942  d7fb 2019d9             	jsr fihex8
  4943  d7fe 4cebd8             .nl	jmp ficr
  4944                          
  4945                          	!zone fitypename
  4946                          fitypename			; the type fiet: its 3 letter name, or $hh
  4947  d801 a20000             	ldx #0
  4948  d804 bf7dde1d           .l	lda+3 CBL+fitypes,x
  4949  d808 29ff00             	and #$00ff
  4950  d80b c522               	cmp fiet
  4951  d80d f014               	beq .found
  4952  d80f e8                 	inx
  4953  d810 e8                 	inx
  4954  d811 e8                 	inx
  4955  d812 e8                 	inx
  4956  d813 e03800             	cpx #14*4
  4957  d816 d0ec               	bne .l
  4958  d818 a92400             	lda #'$'
  4959  d81b 20ded8             	jsr fiputc
  4960  d81e a522               	lda fiet
  4961  d820 4c19d9             	jmp fihex8
  4962  d823 a90300             .found	lda #3
  4963  d826 852a               	sta fit1
  4964  d828 e8                 -	inx
  4965  d829 bf7dde1d           	lda+3 CBL+fitypes,x
  4966  d82d 20ded8             	jsr fiputc
  4967  d830 c62a               	dec fit1
  4968  d832 d0f4               	bne -
  4969  d834 60                 	rts
  4970                          
  4971                          	!zone fidatetext
  4972                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
  4973  d835 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
  4974  d837 852e               	sta fidate
  4975  d839 c8                 	iny
  4976  d83a c8                 	iny
  4977  d83b b11e               	lda (fient),y
  4978  d83d 8530               	sta fitime
  4979  d83f a52e               	lda fidate
  4980  d841 d003               	bne +
  4981  d843 4ccdd8             .none0	jmp .none
  4982  d846 4a                 +	lsr
  4983  d847 4a                 	lsr
  4984  d848 4a                 	lsr
  4985  d849 4a                 	lsr
  4986  d84a 4a                 	lsr
  4987  d84b 290f00             	and #$000f
  4988  d84e f0f3               	beq .none0
  4989  d850 c90d00             	cmp #13
  4990  d853 b0ee               	bcs .none0
  4991  d855 852a               	sta fit1		; month
  4992  d857 a52e               	lda fidate
  4993  d859 291f00             	and #$001f
  4994  d85c 2033d9             	jsr fidec2
  4995  d85f a92d00             	lda #'-'
  4996  d862 20ded8             	jsr fiputc
  4997  d865 a52a               	lda fit1		; the month's name
  4998  d867 3a                 	dec
  4999  d868 852c               	sta fit2
  5000  d86a 0a                 	asl
  5001  d86b 652c               	adc fit2
  5002  d86d aa                 	tax
  5003  d86e a90300             	lda #3
  5004  d871 852c               	sta fit2
  5005  d873 bf59de1d           -	lda+3 CBL+fimonths,x
  5006  d877 20ded8             	jsr fiputc
  5007  d87a e8                 	inx
  5008  d87b c62c               	dec fit2
  5009  d87d d0f4               	bne -
  5010  d87f a92d00             	lda #'-'
  5011  d882 20ded8             	jsr fiputc
  5012  d885 a52e               	lda fidate
  5013  d887 eb                 	xba
  5014  d888 4a                 	lsr
  5015  d889 297f00             	and #$007f
  5016  d88c c96400             	cmp #100
  5017  d88f 9003               	bcc +
  5018  d891 e96400             	sbc #100
  5019  d894 2033d9             +	jsr fidec2
  5020  d897 a524               	lda fishort
  5021  d899 f001               	beq +
  5022  d89b 60                 	rts
  5023  d89c a92000             +	lda #' '
  5024  d89f 20ded8             	jsr fiputc
  5025  d8a2 a530               	lda fitime
  5026  d8a4 eb                 	xba
  5027  d8a5 29ff00             	and #$00ff
  5028  d8a8 c91800             -	cmp #24
  5029  d8ab 9005               	bcc +
  5030  d8ad e91800             	sbc #24
  5031  d8b0 80f6               	bra -
  5032  d8b2 2033d9             +	jsr fidec2
  5033  d8b5 a93a00             	lda #':'
  5034  d8b8 20ded8             	jsr fiputc
  5035  d8bb a530               	lda fitime
  5036  d8bd 29ff00             	and #$00ff
  5037  d8c0 c93c00             -	cmp #60
  5038  d8c3 9005               	bcc +
  5039  d8c5 e93c00             	sbc #60
  5040  d8c8 80f6               	bra -
  5041  d8ca 4c33d9             +	jmp fidec2
  5042  d8cd a94fde2001d9       .none	+PUTS finodate
  5043  d8d3 a524               	lda fishort
  5044  d8d5 d006               	bne +
  5045  d8d7 a20600             	ldx #6
  5046  d8da 4cf0d8             	jmp fispaces
  5047  d8dd 60                 +	rts
  5048                          
  5049                          ; ---------------------------------------------------------------- output
  5050                          
  5051                          	!zone fiputc
  5052                          fiputc				; print A's low byte (A 8 or 16 bits)
  5053  d8de 08                 	php
  5054  d8df e220               	+A8
  5055  d8e1 8f12fc1b           	sta FI_CHAROUT
  5056  d8e5 8f13fc1b           	sta FI_REGISTER
  5057  d8e9 28                 	plp
  5058  d8ea 60                 	rts
  5059                          	!al
  5060                          
  5061  d8eb a90d00             ficr	lda #$0d
  5062  d8ee 80ee               	bra fiputc
  5063                          
  5064                          fispaces			; X spaces (none if X is 0 or negative)
  5065  d8f0 e00000             	cpx #0
  5066  d8f3 f00b               	beq +
  5067  d8f5 3009               	bmi +
  5068  d8f7 a92000             	lda #' '
  5069  d8fa 20ded8             	jsr fiputc
  5070  d8fd ca                 	dex
  5071  d8fe 80f0               	bra fispaces
  5072  d900 60                 +	rts
  5073                          
  5074                          fiputs				; print the string at A (this bank, 0 ended)
  5075  d901 8500               	sta fisp
  5076  d903 a91d00             	lda #CBL >> 16
  5077  d906 8502               	sta fisp+2
  5078  d908 a00000             	ldy #0
  5079  d90b b700               -	lda [fisp],y
  5080  d90d 29ff00             	and #$00ff
  5081  d910 f006               	beq +
  5082  d912 20ded8             	jsr fiputc
  5083  d915 c8                 	iny
  5084  d916 80f3               	bra -
  5085  d918 60                 +	rts
  5086                          
  5087                          fihex8				; A's low byte in hex
  5088  d919 48                 	pha
  5089  d91a 4a                 	lsr
  5090  d91b 4a                 	lsr
  5091  d91c 4a                 	lsr
  5092  d91d 4a                 	lsr
  5093  d91e 2022d9             	jsr fihexdig
  5094  d921 68                 	pla
  5095                          fihexdig			; the hex digit for A's low 4 bits
  5096  d922 290f00             	and #$000f
  5097  d925 c90a00             	cmp #10
  5098  d928 9003               	bcc +
  5099  d92a 690600             	adc #6
  5100  d92d 693000             +	adc #'0'
  5101  d930 4cded8             	jmp fiputc
  5102                          
  5103                          fidec2				; A (0-99) as two digits
  5104  d933 a20000             	ldx #0
  5105  d936 c90a00             -	cmp #10
  5106  d939 9006               	bcc +
  5107  d93b e90a00             	sbc #10
  5108  d93e e8                 	inx
  5109  d93f 80f5               	bra -
  5110  d941 48                 +	pha
  5111  d942 8a                 	txa
  5112  d943 18                 	clc
  5113  d944 693000             	adc #'0'
  5114  d947 20ded8             	jsr fiputc
  5115  d94a 68                 	pla
  5116  d94b 18                 	clc
  5117  d94c 693000             	adc #'0'
  5118  d94f 4cded8             	jmp fiputc
  5119                          
  5120                          	!zone fiputdec
  5121                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
  5122  d952 8514               	sta fiwidth
  5123  d954 a20000             	ldx #0
  5124  d957 2083d9             -	jsr fidiv10
  5125  d95a 9508               	sta fidigs,x
  5126  d95c e8                 	inx
  5127  d95d a504               	lda finum
  5128  d95f 0506               	ora finum+2
  5129  d961 d0f4               	bne -
  5130  d963 862c               	stx fit2
  5131  d965 a514               	lda fiwidth
  5132  d967 38                 	sec
  5133  d968 e52c               	sbc fit2
  5134  d96a aa                 	tax
  5135  d96b 20f0d8             	jsr fispaces
  5136  d96e a62c               	ldx fit2
  5137  d970 ca                 -	dex
  5138  d971 b508               	lda fidigs,x
  5139  d973 29ff00             	and #$00ff
  5140  d976 18                 	clc
  5141  d977 693000             	adc #'0'
  5142  d97a 20ded8             	jsr fiputc
  5143  d97d e00000             	cpx #0
  5144  d980 d0ee               	bne -
  5145  d982 60                 	rts
  5146                          
  5147                          fidiv10				; finum /= 10, A = the remainder
  5148  d983 a90000             	lda #0
  5149  d986 a02000             	ldy #32
  5150  d989 0604               -	asl finum
  5151  d98b 2606               	rol finum+2
  5152  d98d 2a                 	rol
  5153  d98e c90a00             	cmp #10
  5154  d991 9005               	bcc +
  5155  d993 e90a00             	sbc #10
  5156  d996 e604               	inc finum
  5157  d998 88                 +	dey
  5158  d999 d0ee               	bne -
  5159  d99b 60                 	rts
  5160                          
  5161                          ; ---------------------------------------------------------------- input
  5162                          
  5163                          	!zone figetline
  5164                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
  5165  d99c a20000             	ldx #0
  5166  d99f e220               .l	+A8
  5167  d9a1 af00fc1b           	lda FI_KEYQ_SIZE
  5168  d9a5 f0f8               	beq .l
  5169  d9a7 af01fc1b           	lda FI_KEYQ_WAITING
  5170  d9ab 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  5171  d9af c90d               	cmp #$0d
  5172  d9b1 f02d               	beq .cr
  5173  d9b3 c908               	cmp #$08
  5174  d9b5 f012               	beq .bs
  5175  d9b7 c920               	cmp #$20
  5176  d9b9 90e4               	bcc .l
  5177  d9bb e04600             	cpx #70
  5178  d9be b0df               	bcs .l
  5179  d9c0 9d001c             	sta FI_LINE,x
  5180  d9c3 20ded8             	jsr fiputc
  5181  d9c6 e8                 	inx
  5182  d9c7 80d6               	bra .l
  5183  d9c9 e00000             .bs	cpx #0
  5184  d9cc f0d1               	beq .l
  5185  d9ce a908               	lda #$08
  5186  d9d0 20ded8             	jsr fiputc
  5187  d9d3 a920               	lda #' '
  5188  d9d5 20ded8             	jsr fiputc
  5189  d9d8 a908               	lda #$08
  5190  d9da 20ded8             	jsr fiputc
  5191  d9dd ca                 	dex
  5192  d9de 80bf               	bra .l
  5193  d9e0 a900               .cr	lda #0
  5194  d9e2 9d001c             	sta FI_LINE,x
  5195  d9e5 c220               	+A16
  5196  d9e7 4cebd8             	jmp ficr
  5197                          
  5198                          ; ---------------------------------------------------------------- text
  5199                          
  5200  d9ea 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
  5201  da01 46494c45523e00     fiprompt	!tx "FILER>", 0
  5202  da08 4f20202020202020...fihelp		!tx "O                volumes online", $0d
  5203  da28 50205b706174685d...		!tx "P [path]         set the prefix (P alone shows it)", $0d
  5204  da5b 43205b706174685d...		!tx "C [path]         catalog (the prefix if no path)", $0d
  5205  da8c 4420706174682020...		!tx "D path           delete a file or an empty directory", $0d
  5206  dac1 52206f6c64206e65...		!tx "R old new        rename (in the same directory)", $0d
  5207  daf1 4d20706174682020...		!tx "M path           make a directory", $0d
  5208  db13 434f2066726f6d20...		!tx "CO from to       copy a file", $0d
  5209  db30 5320706174682061...		!tx "S path addr len [TYPE=xx]", $0d
  5210  db4a 2020202020202020...		!tx "                 save memory to a file (hex; BIN if no type)", $0d
  5211  db87 2020202020202020...		!tx "                 (types: hex, or TXT BIN BAS SYS DIR VAR REL ...)", $0d
  5212  dbc9 4c20706174682061...		!tx "L path addr      load a file into memory (hex)", $0d
  5213  dbf8 5420706174682074...		!tx "T path type      change a file's type", $0d
  5214  dc1e 5459207061746820...		!tx "TY path          show a file as text", $0d
  5215  dc43 4820706174682020...		!tx "H path           show a file in hex (HEXDUMP)", $0d
  5216  dc71 452070617468205b...		!tx "E path [addr len] edit a text file (the screen editor; hex: its buffer)", $0d
  5217  dcb9 5120202020202020...		!tx "Q                quit", $0d
  5218  dccf 3f20202020202020...		!tx "?                these commands", $0d, 0
  5219  dcf0 3f0d00             fiq		!tx "?", $0d, 0
  5220  dcf3 44656c6574652000   fidelq		!tx "Delete ", 0
  5221  dcfb 2028592f4e293f20...fiynq		!tx " (Y/N)? ", 0
  5222  dd04 4c6f616465642024...filoaded	!tx "Loaded $", 0
  5223  dd0d 2062797465732061...fibytesat	!tx " bytes at $", 0
  5224  dd19 545950453d         fitypeeq	!tx "TYPE="
  5225  dd1e 2d2d207072657373...fimore		!tx "-- press space to continue --", 0
  5226  dd3c 202d2000           fidash		!tx " - ", 0
  5227  dd40 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
  5228  dd5d 4e6f20656469746f...finoed		!tx "No editor", $0d, 0
  5229  dd68 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
  5230  dd73 286572726f722024...fierrpar	!tx "(error $", 0
  5231  dd7c 4572726f72202400   fierrtxt	!tx "Error $", 0
  5232  dd84 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
  5233  ddd6 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
  5234  ddfd 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
  5235  de0a 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
  5236  de1c 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
  5237  de2f 465245453a00       fifree40	!tx "FREE:", 0
  5238  de35 20555345443a00     fiused40	!tx " USED:", 0
  5239  de3c 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
  5240  de44 2020523d00         fircol		!tx "  R=", 0
  5241  de49 2020413d2400       fiacol		!tx "  A=$", 0
  5242  de4f 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
  5243  de59 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
  5244  de7d 04                 fitypes		!byte $04
  5245  de7e 545854             		!tx "TXT"
  5246  de81 06                 		!byte $06
  5247  de82 42494e             		!tx "BIN"
  5248  de85 0f                 		!byte $0f
  5249  de86 444952             		!tx "DIR"
  5250  de89 19                 		!byte $19
  5251  de8a 414442             		!tx "ADB"
  5252  de8d 1a                 		!byte $1a
  5253  de8e 415750             		!tx "AWP"
  5254  de91 1b                 		!byte $1b
  5255  de92 415350             		!tx "ASP"
  5256  de95 ef                 		!byte $ef
  5257  de96 504153             		!tx "PAS"
  5258  de99 f0                 		!byte $f0
  5259  de9a 434d44             		!tx "CMD"
  5260  de9d fa                 		!byte $fa
  5261  de9e 494e54             		!tx "INT"
  5262  dea1 fb                 		!byte $fb
  5263  dea2 495652             		!tx "IVR"
  5264  dea5 fc                 		!byte $fc
  5265  dea6 424153             		!tx "BAS"
  5266  dea9 fd                 		!byte $fd
  5267  deaa 564152             		!tx "VAR"
  5268  dead fe                 		!byte $fe
  5269  deae 52454c             		!tx "REL"
  5270  deb1 ff                 		!byte $ff
  5271  deb2 535953             		!tx "SYS"
  5272                          fitypesend
  5273  deb5 27                 fierrtab	!byte $27
  5274  deb6 492f4f206572726f...		!tx "I/O error", 0
  5275  dec0 28                 		!byte $28
  5276  dec1 6e6f206465766963...		!tx "no device", 0
  5277  decb 2b                 		!byte $2b
  5278  decc 7772697465207072...		!tx "write protected", 0
  5279  dedc 40                 		!byte $40
  5280  dedd 696e76616c696420...		!tx "invalid pathname", 0
  5281  deee 42                 		!byte $42
  5282  deef 746f6f206d616e79...		!tx "too many files open", 0
  5283  df03 43                 		!byte $43
  5284  df04 696e76616c696420...		!tx "invalid reference number", 0
  5285  df1d 44                 		!byte $44
  5286  df1e 70617468206e6f74...		!tx "path not found", 0
  5287  df2d 45                 		!byte $45
  5288  df2e 766f6c756d65206e...		!tx "volume not found", 0
  5289  df3f 46                 		!byte $46
  5290  df40 66696c65206e6f74...		!tx "file not found", 0
  5291  df4f 47                 		!byte $47
  5292  df50 6475706c69636174...		!tx "duplicate file name", 0
  5293  df64 48                 		!byte $48
  5294  df65 6469736b2066756c...		!tx "disk full", 0
  5295  df6f 49                 		!byte $49
  5296  df70 766f6c756d652064...		!tx "volume directory full", 0
  5297  df86 4a                 		!byte $4a
  5298  df87 66696c6520747970...		!tx "file type mismatch", 0
  5299  df9a 4b                 		!byte $4b
  5300  df9b 756e737570706f72...		!tx "unsupported storage type", 0
  5301  dfb4 4c                 		!byte $4c
  5302  dfb5 656e64206f662066...		!tx "end of file", 0
  5303  dfc1 4d                 		!byte $4d
  5304  dfc2 706f736974696f6e...		!tx "position out of range", 0
  5305  dfd8 4e                 		!byte $4e
  5306  dfd9 6163636573732065...		!tx "access error", 0
  5307  dfe6 50                 		!byte $50
  5308  dfe7 66696c6520697320...		!tx "file is open", 0
  5309  dff4 52                 		!byte $52
  5310  dff5 6e6f742061205072...		!tx "not a ProDOS volume", 0
  5311  e009 56                 		!byte $56
  5312  e00a 6261642062756666...		!tx "bad buffer address", 0
  5313  e01d 5a                 		!byte $5a
  5314  e01e 64616d6167656420...		!tx "damaged volume", 0
  5315  e02d 00                 		!byte 0
  5316  e02e 6572726f7200       		!tx "error", 0
  5317                          
  5318                          	!zone core_end
  5319                          core_end
