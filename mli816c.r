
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
   189  a100 08                 	php			; the caller's P
   190  a101 18                 	clc
   191  a102 fb                 	xce			; native; C = the caller's E
   192  a103 08                 	php			; (P with C = E, and the caller's widths)
   193  a104 c238               	rep #$38		; 16 bit A/X/Y, binary arithmetic (the caller's D flag comes
   194                          	!al			; back with its P)
   195                          	!rl
   196  a106 da                 	phx
   197  a107 5a                 	phy
   198  a108 0b                 	phd
   199  a109 8b                 	phb
   200                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   201  a10a a90011             	lda #MLIDP
   202  a10d 5b                 	tcd
   203  a10e f40000             	pea $0000
   204  a111 ab                 	plb
   205  a112 ab                 	plb
   206  a113 a5fe               	lda mlimagic
   207  a115 c9a7d5             	cmp #MAGIC
   208  a118 f003               	beq +
   209  a11a 20ada1             	jsr mliinit
   210  a11d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   211  a11f 8508               	sta ret
   212  a121 a30c               	lda 12,s
   213  a123 29ff00             	and #$00ff
   214  a126 850a               	sta ret+2
   215  a128 a30a               	lda 10,s
   216  a12a 18                 	clc
   217  a12b 690400             	adc #4			; return past them
   218  a12e 830a               	sta 10,s
   219  a130 a00100             	ldy #1
   220  a133 b708               	lda [ret],y
   221  a135 29ff00             	and #$00ff
   222  a138 8506               	sta callno
   223  a13a c8                 	iny
   224  a13b b708               	lda [ret],y
   225  a13d 850c               	sta parm
   226  a13f a00400             	ldy #4
   227  a142 b708               	lda [ret],y
   228  a144 29ff00             	and #$00ff
   229  a147 850e               	sta parm+2
   230  a149 a9ffff             	lda #$ffff
   231  a14c 8502               	sta curfcb
   232  a14e a506               	lda callno
   233  a150 38                 	sec
   234  a151 e9c000             	sbc #$c0
   235  a154 9021               	bcc .badcall
   236  a156 c91400             	cmp #$14
   237  a159 b01c               	bcs .badcall
   238  a15b aa                 	tax
   239  a15c e220               	+A8
   240  a15e a70c               	lda [parm]		; the parameter count
   241  a160 df54a21d           	cmp+3 CBL+pcounts,x
   242  a164 c220               	+A16
   243  a166 d014               	bne .badcount
   244  a168 8a                 	txa
   245  a169 0a                 	asl
   246  a16a aa                 	tax
   247  a16b f47ea1             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   248  a16e 3b                 	tsc
   249  a16f 8500               	sta savesp
   250  a171 fc2ca2             	jsr (calltab,x)		; A = the error
   251  a174 7a                 	ply			; (the catch frame)
   252  a175 8008               	bra mli_done
   253                          .badcall
   254  a177 a90100             	lda #$01
   255  a17a 8003               	bra mli_done
   256                          .badcount
   257  a17c a90400             	lda #$04
   258                          
   259                          	!zone mli_done
   260                          mli_done			; A = the error
   261  a17f c230               	+AXY16
   262  a181 29ff00             	and #$00ff
   263  a184 8504               	sta errw
   264  a186 a602               	ldx curfcb		; an FCB that was being worked on goes back
   265  a188 3003               	bmi +
   266  a18a 2025b0             	jsr putfcb
   267  a18d e220               +	+A8			; the caller's P: carry set and Z clear on an error, else
   268  a18f a309               	lda 9,s			; carry clear and Z set; N clear
   269  a191 297c               	and #$7c
   270  a193 a604               	ldx errw
   271  a195 d004               	bne +
   272  a197 0902               	ora #$02
   273  a199 8002               	bra ++
   274  a19b 0901               +	ora #$01
   275  a19d 8309               ++	sta 9,s
   276  a19f c220               	+A16
   277  a1a1 ab                 	plb
   278  a1a2 2b                 	pld
   279  a1a3 7a                 	ply
   280  a1a4 fa                 	plx
   281  a1a5 28                 	plp			; the caller's widths,
   282  a1a6 fb                 	xce			; and mode
   283  a1a7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   284  a1ab 28                 	plp
   285  a1ac 6b                 	rtl
   286                          
   287                          	!zone mliinit
   288                          mliinit				; the first call since power on or reset: nothing open, no prefix
   289  a1ad a2fe00             	ldx #254
   290  a1b0 9e0019             -	stz FCBT,x
   291  a1b3 ca                 	dex
   292  a1b4 ca                 	dex
   293  a1b5 10f9               	bpl -
   294  a1b7 a9a7d5             	lda #MAGIC
   295  a1ba 85fe               	sta mlimagic
   296                          	; (falls into bootprefix)
   297                          
   298                          	!zone bootprefix
   299                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   300  a1bc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   301  a1bf 643c               	stz t4
   302  a1c1 a53c               .d	lda t4
   303  a1c3 8518               	sta io_dev
   304  a1c5 a90200             	lda #2
   305  a1c8 2010a4             	jsr rd_blk_nt
   306  a1cb d008               	bne .next
   307  a1cd a90013             	lda #BLK
   308  a1d0 201ca5             	jsr isvolhdr
   309  a1d3 b00a               	bcs .found
   310  a1d5 e63c               .next	inc t4
   311  a1d7 a53c               	lda t4
   312  a1d9 c91000             	cmp #16
   313  a1dc d0e3               	bne .d
   314  a1de 60                 	rts
   315  a1df e230               .found	+AXY8			; (ep: the header)
   316  a1e1 b222               	lda (ep)
   317  a1e3 290f               	and #$0f
   318  a1e5 aa                 	tax
   319  a1e6 e8                 	inx
   320  a1e7 e8                 	inx
   321  a1e8 8e001a             	stx PREFIX
   322  a1eb a92f               	lda #'/'
   323  a1ed 8d011a             	sta PREFIX+1
   324  a1f0 9d001a             	sta PREFIX,x
   325  a1f3 a001               	ldy #1
   326  a1f5 98                 -	tya
   327  a1f6 1a                 	inc
   328  a1f7 cd001a             	cmp PREFIX
   329  a1fa f008               	beq +
   330  a1fc b122               	lda (ep),y
   331  a1fe 99011a             	sta PREFIX+1,y
   332  a201 c8                 	iny
   333  a202 80f1               	bra -
   334  a204 c230               +	+AXY16
   335  a206 60                 	rts
   336                          
   337                          	!zone throw
   338                          throw				; A = the error: back to the innermost catch (with A = the error)
   339  a207 c230               	+AXY16
   340  a209 29ff00             	and #$00ff
   341  a20c a600               	ldx savesp
   342  a20e 9a                 	txs
   343  a20f 60                 	rts
   344                          
   345                          	!zone trycall
   346                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   347  a210 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   348  a212 48                 	pha
   349  a213 f422a2             	pea .caught-1
   350  a216 3b                 	tsc
   351  a217 8500               	sta savesp
   352  a219 2029a2             	jsr .go
   353  a21c aa                 	tax
   354  a21d 68                 	pla			; (the catch frame)
   355  a21e 68                 	pla
   356  a21f 8500               	sta savesp
   357  a221 8a                 	txa
   358  a222 60                 	rts
   359                          .caught
   360  a223 aa                 	tax
   361  a224 68                 	pla
   362  a225 8500               	sta savesp
   363  a227 8a                 	txa
   364  a228 60                 	rts
   365                          .go
   366  a229 6c2011             	jmp (DPB+tryvec)
   367                          
   368                          	!zone calltab
   369                          calltab
   370  a22c 3aa92aab9cab08ae...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   371  a23a c5af4bb044b13db4...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   372  a24a 64b67eb671b644b7...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   373                          	!zone pcounts
   374                          pcounts
   375  a254 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   376                          
   377                          ; ---------------------------------------------------------------- little helpers
   378                          
   379                          	!zone getptr
   380                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   381  a268 b70c               	lda [parm],y		; the 3 byte pointer there into it
   382  a26a 9500               	sta 0,x
   383  a26c c8                 	iny
   384  a26d c8                 	iny
   385  a26e b70c               	lda [parm],y
   386  a270 29ff00             	and #$00ff
   387  a273 9502               	sta 2,x
   388  a275 60                 	rts
   389                          
   390                          	!zone entoff
   391  a276 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   392                          	!zone bitmask
   393  a290 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   394                          
   395                          	!zone setep
   396                          setep				; ep = entry X (1-13) of the block at A (entry())
   397  a298 853e               	sta t5
   398  a29a 8a                 	txa
   399  a29b 0a                 	asl
   400  a29c aa                 	tax
   401  a29d bf74a21d           	lda CBL+entoff-2,x
   402  a2a1 18                 	clc
   403  a2a2 653e               	adc t5
   404  a2a4 8522               	sta ep
   405  a2a6 60                 	rts
   406                          
   407                          	!zone copyent
   408                          copyent				; ENT = the entry at ep
   409  a2a7 e220               	+A8
   410  a2a9 a00000             	ldy #0
   411  a2ac b122               -	lda (ep),y
   412  a2ae 99cc1a             	sta ENT,y
   413  a2b1 c8                 	iny
   414  a2b2 c02700             	cpy #39
   415  a2b5 d0f5               	bne -
   416  a2b7 c220               	+A16
   417  a2b9 60                 	rts
   418                          
   419                          	!zone zent
   420                          zent				; zero the entry at ep
   421  a2ba e220               	+A8
   422  a2bc a900               	lda #0
   423  a2be a02600             	ldy #38
   424  a2c1 9122               -	sta (ep),y
   425  a2c3 88                 	dey
   426  a2c4 10fb               	bpl -
   427  a2c6 c220               	+A16
   428  a2c8 60                 	rts
   429                          
   430                          	!zone clrname
   431                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   432  a2c9 e220               	+A8
   433  a2cb a900               	lda #0
   434  a2cd a00f00             	ldy #15
   435  a2d0 9122               -	sta (ep),y
   436  a2d2 88                 	dey
   437  a2d3 d0fb               	bne -
   438  a2d5 c220               	+A16
   439  a2d7 60                 	rts
   440                          
   441                          	!zone putname
   442                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   443  a2d8 e220               	+A8
   444  a2da b500               	lda 0,x
   445  a2dc f00f               	beq +
   446  a2de 8534               	sta t0
   447  a2e0 a00100             	ldy #1
   448  a2e3 b501               -	lda 1,x
   449  a2e5 9122               	sta (ep),y
   450  a2e7 e8                 	inx
   451  a2e8 c8                 	iny
   452  a2e9 c634               	dec t0
   453  a2eb d0f6               	bne -
   454  a2ed c220               +	+A16
   455  a2ef 60                 	rts
   456                          
   457                          	!zone putwhen
   458                          putwhen				; when (date, time) into the entry at ep, +Y
   459  a2f0 a5a0               	lda when
   460  a2f2 9122               	sta (ep),y
   461  a2f4 c8                 	iny
   462  a2f5 c8                 	iny
   463  a2f6 a5a2               	lda when+2
   464  a2f8 9122               	sta (ep),y
   465  a2fa 60                 	rts
   466                          
   467                          	!zone zblk
   468                          zblk				; zero BLK / BLK2
   469  a2fb a2fe01             	ldx #510
   470  a2fe 9e0013             -	stz BLK,x
   471  a301 ca                 	dex
   472  a302 ca                 	dex
   473  a303 10f9               	bpl -
   474  a305 60                 	rts
   475                          	!zone zblk2
   476                          zblk2
   477  a306 a2fe01             	ldx #510
   478  a309 9e0015             -	stz BLK2,x
   479  a30c ca                 	dex
   480  a30d ca                 	dex
   481  a30e 10f9               	bpl -
   482  a310 60                 	rts
   483                          
   484                          	!zone dirtyor
   485                          dirtyor				; f_dirty |= A
   486  a311 e220               	+A8
   487  a313 0546               	ora f_dirty
   488  a315 8546               	sta f_dirty
   489  a317 c220               	+A16
   490  a319 60                 	rts
   491                          	!zone dirtyand
   492                          dirtyand			; f_dirty &= A
   493  a31a e220               	+A8
   494  a31c 2546               	and f_dirty
   495  a31e 8546               	sta f_dirty
   496  a320 c220               	+A16
   497  a322 60                 	rts
   498                          
   499                          	!zone div512
   500                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   501  a323 a5d2               	lda dv1
   502  a325 0a                 	asl
   503  a326 0a                 	asl
   504  a327 0a                 	asl
   505  a328 0a                 	asl
   506  a329 0a                 	asl
   507  a32a 0a                 	asl
   508  a32b 0a                 	asl
   509  a32c 85d2               	sta dv1
   510  a32e a5d0               	lda dv0
   511  a330 eb                 	xba
   512  a331 29ff00             	and #$00ff
   513  a334 4a                 	lsr
   514  a335 05d2               	ora dv1
   515  a337 60                 	rts
   516                          
   517                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   518                          ; day, hour << 8 | minute)
   519                          	!zone stamp
   520                          stamp
   521  a338 e220               	+A8
   522  a33a 8fb2fc1b           	sta IOC_UPDATE
   523  a33e c220               	+A16
   524  a340 afaffc1b           	lda IOC_YEAR
   525  a344 c96400             -	cmp #100
   526  a347 9005               	bcc +
   527  a349 e96400             	sbc #100
   528  a34c 80f6               	bra -
   529  a34e eb                 +	xba
   530  a34f 2900ff             	and #$ff00
   531  a352 0a                 	asl
   532  a353 85d4               	sta s0
   533  a355 afadfc1b           	lda IOC_MONTH
   534  a359 29ff00             	and #$00ff
   535  a35c 1a                 	inc
   536  a35d 0a                 	asl
   537  a35e 0a                 	asl
   538  a35f 0a                 	asl
   539  a360 0a                 	asl
   540  a361 0a                 	asl
   541  a362 05d4               	ora s0
   542  a364 85d4               	sta s0
   543  a366 afaefc1b           	lda IOC_DOM
   544  a36a 29ff00             	and #$00ff
   545  a36d 05d4               	ora s0
   546  a36f 85a0               	sta when
   547  a371 afaafc1b           	lda IOC_HOUR		; hour, then minute
   548  a375 eb                 	xba
   549  a376 85a2               	sta when+2
   550  a378 60                 	rts
   551                          
   552                          ; ---------------------------------------------------------------- block I/O
   553                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   554                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27 ($27 and
   555                          ; $2B, write protected, stay)
   556                          
   557                          	!as
   558                          	!zone blkset
   559                          blkset				; (8 bit A)
   560  a379 a518               	lda io_dev
   561  a37b 8f92fc1b           	sta IOB_DEVICE
   562  a37f a51a               	lda io_blk
   563  a381 8f93fc1b           	sta IOB_BLOCK
   564  a385 a51b               	lda io_blk+1
   565  a387 8f94fc1b           	sta IOB_BLOCK+1
   566  a38b a51c               	lda io_buf
   567  a38d 8f95fc1b           	sta IOB_ADDRESS
   568  a391 a51d               	lda io_buf+1
   569  a393 8f96fc1b           	sta IOB_ADDRESS+1
   570  a397 a51e               	lda io_buf+2
   571  a399 8f97fc1b           	sta IOB_ADDRESS+2
   572  a39d a900               	lda #0
   573  a39f 8f98fc1b           	sta IOB_ADDRESS+3
   574  a3a3 60                 	rts
   575                          	!zone blkread
   576                          blkread
   577  a3a4 e220               	+A8
   578  a3a6 2079a3             	jsr blkset
   579  a3a9 8f90fc1b           	sta IOB_READ
   580  a3ad 8009               	bra blkerr
   581                          	!zone blkwrite
   582                          blkwrite
   583  a3af e220               	+A8
   584  a3b1 2079a3             	jsr blkset
   585  a3b4 8f91fc1b           	sta IOB_WRITE
   586                          	!zone blkerr
   587                          blkerr
   588  a3b8 af99fc1b           	lda IOB_ERROR
   589  a3bc f00e               	beq ++
   590  a3be c9e9               	cmp #$e9
   591  a3c0 d004               	bne +
   592  a3c2 a928               	lda #$28
   593  a3c4 8006               	bra ++
   594  a3c6 c9ea               +	cmp #$ea
   595  a3c8 d002               	bne ++
   596  a3ca a927               	lda #$27
   597  a3cc c220               ++	+A16
   598  a3ce 29ff00             	and #$00ff
   599  a3d1 60                 	rts
   600                          
   601                          	!zone rdb
   602  a3d2 20a4a3             rdb	jsr blkread
   603  a3d5 f0034c07a2         	+THROWNZ
   604  a3da 60                 	rts
   605                          	!zone wrb
   606  a3db 20afa3             wrb	jsr blkwrite
   607  a3de f0034c07a2         	+THROWNZ
   608  a3e3 60                 	rts
   609                          
   610                          	!zone bufblk
   611                          bufblk				; io_blk = A, io_buf = BLK
   612  a3e4 a20013             	ldx #BLK
   613                          	!zone bufx
   614  a3e7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   615  a3e9 861c               	stx io_buf
   616  a3eb 641e               	stz io_buf+2
   617  a3ed 60                 	rts
   618                          
   619                          	!zone rd_blk
   620  a3ee 20e4a3             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   621  a3f1 80df               	bra rdb
   622                          	!zone wr_blk
   623  a3f3 20e4a3             wr_blk	jsr bufblk
   624  a3f6 80e3               	bra wrb
   625                          	!zone rd_blk2
   626  a3f8 a20015             rd_blk2	ldx #BLK2
   627  a3fb 20e7a3             	jsr bufx
   628  a3fe 80d2               	bra rdb
   629                          	!zone wr_blk2
   630  a400 a20015             wr_blk2	ldx #BLK2
   631  a403 20e7a3             	jsr bufx
   632  a406 80d3               	bra wrb
   633                          	!zone rd_vblk
   634  a408 a20017             rd_vblk	ldx #VBLK
   635  a40b 20e7a3             	jsr bufx
   636  a40e 80c2               	bra rdb
   637                          	!zone rd_blk_nt
   638                          rd_blk_nt			; (A = the error, not thrown)
   639  a410 20e4a3             	jsr bufblk
   640  a413 4ca4a3             	jmp blkread
   641                          
   642                          ; ---------------------------------------------------------------- paths
   643                          
   644                          	!zone goodname
   645                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   646                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   647                          	!rs
   648  a416 a560               	lda name
   649  a418 f029               	beq .no
   650  a41a c910               	cmp #16
   651  a41c b025               	bcs .no
   652  a41e a201               	ldx #1
   653  a420 b560               .l	lda name,x
   654  a422 c941               	cmp #'A'
   655  a424 9004               	bcc .nl
   656  a426 c95b               	cmp #'Z'+1
   657  a428 9010               	bcc .next
   658  a42a e001               .nl	cpx #1
   659  a42c f015               	beq .no
   660  a42e c92e               	cmp #'.'
   661  a430 f008               	beq .next
   662  a432 c930               	cmp #'0'
   663  a434 900d               	bcc .no
   664  a436 c93a               	cmp #'9'+1
   665  a438 b009               	bcs .no
   666  a43a e460               .next	cpx name
   667  a43c f003               	beq .yes
   668  a43e e8                 	inx
   669  a43f 80df               	bra .l
   670  a441 38                 .yes	sec
   671  a442 60                 	rts
   672  a443 18                 .no	clc
   673  a444 60                 	rts
   674                          	!al
   675                          	!rl
   676                          
   677                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   678                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   679                          	!zone fullpath
   680                          fullpath
   681  a445 e230               	+AXY8
   682  a447 a710               	lda [pp]
   683  a449 f004               	beq .bad1
   684  a44b c941               	cmp #65
   685  a44d 9003               	bcc +
   686  a44f 4ce1a4             .bad1	jmp .bad
   687  a452 8534               +	sta t0			; n
   688  a454 a200               	ldx #0			; len
   689  a456 a001               	ldy #1
   690  a458 b710               	lda [pp],y
   691  a45a c92f               	cmp #'/'
   692  a45c f014               	beq .copy
   693  a45e ae001a             	ldx PREFIX
   694  a461 f07e               	beq .bad
   695  a463 a000               	ldy #0
   696  a465 b9011a             -	lda PREFIX+1,y
   697  a468 99451a             	sta PATH+1,y
   698  a46b c8                 	iny
   699  a46c ca                 	dex
   700  a46d d0f6               	bne -
   701  a46f ae001a             	ldx PREFIX
   702  a472 8a                 .copy	txa
   703  a473 18                 	clc
   704  a474 6534               	adc t0
   705  a476 c941               	cmp #65
   706  a478 b067               	bcs .bad
   707  a47a a001               	ldy #1
   708  a47c b710               -	lda [pp],y
   709  a47e 297f               	and #$7f
   710  a480 c961               	cmp #'a'
   711  a482 9006               	bcc +
   712  a484 c97b               	cmp #'z'+1
   713  a486 b002               	bcs +
   714  a488 e91f               	sbc #$1f		; (carry clear: - $20)
   715  a48a e8                 +	inx
   716  a48b 9d441a             	sta PATH,x
   717  a48e 98                 	tya
   718  a48f c8                 	iny
   719  a490 c534               	cmp t0
   720  a492 d0e8               	bne -
   721  a494 e002               	cpx #2			; a final / is allowed
   722  a496 9008               	bcc +
   723  a498 bd441a             	lda PATH,x
   724  a49b c92f               	cmp #'/'
   725  a49d d001               	bne +
   726  a49f ca                 	dex
   727  a4a0 8e441a             +	stx PATH
   728                          	; check the names: /NAME/NAME...
   729  a4a3 a201               	ldx #1
   730  a4a5 8a                 .name	txa
   731  a4a6 cd441a             	cmp PATH
   732  a4a9 f002               	beq +
   733  a4ab b031               	bcs .ok
   734  a4ad bd441a             +	lda PATH,x
   735  a4b0 c92f               	cmp #'/'
   736  a4b2 d02d               	bne .bad
   737  a4b4 e8                 	inx
   738  a4b5 a000               	ldy #0
   739  a4b7 8a                 .ch	txa
   740  a4b8 cd441a             	cmp PATH
   741  a4bb f002               	beq +
   742  a4bd b012               	bcs .end
   743  a4bf bd441a             +	lda PATH,x
   744  a4c2 c92f               	cmp #'/'
   745  a4c4 f00b               	beq .end
   746  a4c6 c00f               	cpy #15
   747  a4c8 f017               	beq .bad
   748  a4ca c8                 	iny
   749  a4cb 996011             	sta DPB+name,y
   750  a4ce e8                 	inx
   751  a4cf 80e6               	bra .ch
   752  a4d1 8460               .end	sty name
   753  a4d3 8636               	stx t1
   754  a4d5 2016a4             	jsr goodname
   755  a4d8 9007               	bcc .bad
   756  a4da a636               	ldx t1
   757  a4dc 80c7               	bra .name
   758  a4de c230               .ok	+AXY16
   759  a4e0 60                 	rts
   760  a4e1 c230               .bad	+AXY16
   761  a4e3 a94000             	lda #$40
   762  a4e6 4c07a2             	jmp throw
   763                          
   764                          	!zone nextname
   765                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   766                          	!as			; clear at the end. 8 bit A, X, Y
   767                          	!rs
   768  a4e9 a624               	ldx pos
   769  a4eb 8a                 	txa
   770  a4ec cd441a             	cmp PATH
   771  a4ef f002               	beq +
   772  a4f1 b01f               	bcs .none
   773  a4f3 e8                 +	inx
   774  a4f4 a000               	ldy #0
   775  a4f6 8a                 .l	txa
   776  a4f7 cd441a             	cmp PATH
   777  a4fa f002               	beq +
   778  a4fc b00e               	bcs .end
   779  a4fe bd441a             +	lda PATH,x
   780  a501 c92f               	cmp #'/'
   781  a503 f007               	beq .end
   782  a505 c8                 	iny
   783  a506 996011             	sta DPB+name,y
   784  a509 e8                 	inx
   785  a50a 80ea               	bra .l
   786  a50c 8460               .end	sty name
   787  a50e 8624               	stx pos
   788  a510 38                 	sec
   789  a511 60                 	rts
   790  a512 18                 .none	clc
   791  a513 60                 	rts
   792                          	!al
   793                          	!rl
   794                          
   795                          	!zone nextname16
   796                          nextname16			; nextname from 16 bit code (carry as it says)
   797  a514 e230               	+AXY8
   798  a516 20e9a4             	jsr nextname
   799  a519 c230               	+AXY16
   800  a51b 60                 	rts
   801                          
   802                          	!zone isvolhdr
   803                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   804  a51c 8522               	sta ep
   805  a51e b222               	lda (ep)		; no previous block
   806  a520 d02e               	bne .no
   807  a522 a522               	lda ep
   808  a524 18                 	clc
   809  a525 690400             	adc #4
   810  a528 8522               	sta ep
   811  a52a e220               	+A8
   812  a52c b222               	lda (ep)
   813  a52e 29f0               	and #$f0
   814  a530 c9f0               	cmp #$f0
   815  a532 d01a               	bne .no8
   816  a534 b222               	lda (ep)
   817  a536 290f               	and #$0f
   818  a538 f014               	beq .no8
   819  a53a a01f00             	ldy #$1f
   820  a53d b122               	lda (ep),y
   821  a53f c927               	cmp #$27
   822  a541 d00b               	bne .no8
   823  a543 c8                 	iny
   824  a544 b122               	lda (ep),y
   825  a546 c90d               	cmp #$0d
   826  a548 d004               	bne .no8
   827  a54a c220               	+A16
   828  a54c 38                 	sec
   829  a54d 60                 	rts
   830  a54e c220               .no8	+A16
   831  a550 18                 .no	clc
   832  a551 60                 	rts
   833                          
   834                          	!zone samename
   835                          samename			; Z set if the entry at ep has the counted name name
   836  a552 e230               	+AXY8
   837  a554 b222               	lda (ep)
   838  a556 290f               	and #$0f
   839  a558 c560               	cmp name
   840  a55a d010               	bne .out
   841  a55c aa                 	tax
   842  a55d f00d               	beq .out
   843  a55f a001               	ldy #1
   844  a561 b122               -	lda (ep),y
   845  a563 d96011             	cmp DPB+name,y
   846  a566 d004               	bne .out
   847  a568 c8                 	iny
   848  a569 ca                 	dex
   849  a56a d0f5               	bne -
   850  a56c c230               .out	+AXY16			; (Z kept)
   851  a56e 60                 	rts
   852                          
   853                          	!zone findvol
   854                          findvol				; the device with the volume called name: carry set, A = it
   855  a56f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   856  a571 a53c               -	lda t4
   857  a573 8518               	sta io_dev
   858  a575 a90200             	lda #2
   859  a578 2010a4             	jsr rd_blk_nt
   860  a57b d016               	bne .next
   861  a57d a90013             	lda #BLK
   862  a580 201ca5             	jsr isvolhdr
   863  a583 900e               	bcc .next
   864  a585 a90013             	lda #BLK
   865  a588 a20100             	ldx #1
   866  a58b 2098a2             	jsr setep
   867  a58e 2052a5             	jsr samename
   868  a591 f00b               	beq .found
   869  a593 e63c               .next	inc t4
   870  a595 a53c               	lda t4
   871  a597 c91000             	cmp #16
   872  a59a d0d5               	bne -
   873  a59c 18                 	clc
   874  a59d 60                 	rts
   875  a59e a53c               .found	lda t4
   876  a5a0 38                 	sec
   877  a5a1 60                 	rts
   878                          
   879                          	!zone name2rname
   880                          name2rname
   881  a5a2 a20e00             	ldx #14
   882  a5a5 b560               -	lda name,x
   883  a5a7 9570               	sta rname,x
   884  a5a9 ca                 	dex
   885  a5aa ca                 	dex
   886  a5ab 10f8               	bpl -
   887  a5ad 60                 	rts
   888                          
   889                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   890                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   891                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   892                          ; E_VOLNF ($45). Block errors are thrown
   893                          	!zone dirok
   894                          dirok				; throws E_BADBLK ($5A) unless block A can be in a directory's
   895  a5ae c90200             	cmp #2			; chain: not a boot block, not past the end, not the bitmap
   896  a5b1 9015               	bcc .bad		; (vb_bm, vb_total: volinfo). keeps A
   897  a5b3 c528               	cmp vb_total
   898  a5b5 b011               	bcs .bad
   899  a5b7 48                 	pha
   900  a5b8 201ba7             	jsr nbitmap
   901  a5bb 853e               	sta t5
   902  a5bd a301               	lda 1,s
   903  a5bf 38                 	sec
   904  a5c0 e526               	sbc vb_bm
   905  a5c2 c53e               	cmp t5
   906  a5c4 68                 	pla			; (the carry stays)
   907  a5c5 9001               	bcc .bad
   908  a5c7 60                 	rts
   909  a5c8 a95a00             .bad	lda #$5a
   910  a5cb 4c07a2             	jmp throw
   911                          
   912                          	!zone dirread
   913                          dirread				; read block A of a directory's chain, which comes after block X
   914  a5ce 863c               	stx t4			; (0: the key block), into BLK. Throws E_BADBLK ($5A) for a
   915  a5d0 20aea5             	jsr dirok		; damaged chain: a block that can't be a directory's, or one
   916  a5d3 20eea3             	jsr rd_blk		; whose previous pointer isn't X (so a loop is caught at once)
   917  a5d6 ad0013             	lda BLK
   918  a5d9 c53c               	cmp t4
   919  a5db d001               	bne .bad
   920  a5dd 60                 	rts
   921  a5de a95a00             .bad	lda #$5a
   922  a5e1 4c07a2             	jmp throw
   923                          
   924                          	!zone lookup
   925                          lookup
   926  a5e4 642a               	stz r_dev
   927  a5e6 642c               	stz r_isvol
   928  a5e8 642e               	stz r_dirkey
   929  a5ea 6430               	stz r_block
   930  a5ec 6432               	stz r_entno
   931  a5ee e230               	+AXY8
   932  a5f0 a901               	lda #1
   933  a5f2 8524               	sta pos
   934  a5f4 20e9a4             	jsr nextname
   935  a5f7 c230               	+AXY16
   936  a5f9 206fa5             	jsr findvol
   937  a5fc b004               	bcs +
   938  a5fe a94500             	lda #$45
   939  a601 60                 	rts
   940  a602 852a               +	sta r_dev
   941  a604 8518               	sta io_dev
   942  a606 20fca6             	jsr volinfo		; (vb_bm, vb_total: for the directory chains)
   943  a609 a90200             	lda #2
   944  a60c 852e               	sta r_dirkey
   945  a60e 20a2a5             	jsr name2rname
   946  a611 2014a5             	jsr nextname16
   947  a614 b012               	bcs .loop
   948  a616 e62c               	inc r_isvol
   949  a618 a90013             	lda #BLK
   950  a61b a20100             	ldx #1
   951  a61e 2098a2             	jsr setep
   952  a621 20a7a2             	jsr copyent
   953  a624 a90000             	lda #0
   954  a627 60                 	rts
   955  a628 20a2a5             .loop	jsr name2rname
   956  a62b 64ac               	stz w4			; the previous block
   957  a62d a52e               	lda r_dirkey		; search the directory r_dirkey for name
   958  a62f 85a4               	sta w0			; b
   959  a631 a90200             	lda #2
   960  a634 85a6               	sta w1			; e
   961  a636 64a8               	stz w2			; found
   962  a638 6430               	stz r_block
   963  a63a a5a4               .blk	lda w0
   964  a63c f051               	beq .after
   965  a63e a6ac               	ldx w4
   966  a640 20cea5             	jsr dirread
   967  a643 a5a6               .ent	lda w1
   968  a645 c90e00             	cmp #14
   969  a648 b035               	bcs .nextblk
   970  a64a a90013             	lda #BLK
   971  a64d a6a6               	ldx w1
   972  a64f 2098a2             	jsr setep
   973  a652 b222               	lda (ep)
   974  a654 29f000             	and #$00f0
   975  a657 d00e               	bne .used
   976  a659 a530               	lda r_block		; a deleted entry: the first free slot
   977  a65b d01e               	bne .cont
   978  a65d a5a4               	lda w0
   979  a65f 8530               	sta r_block
   980  a661 a5a6               	lda w1
   981  a663 8532               	sta r_entno
   982  a665 8014               	bra .cont
   983  a667 2052a5             .used	jsr samename
   984  a66a d00f               	bne .cont
   985  a66c a5a4               	lda w0
   986  a66e 8530               	sta r_block
   987  a670 a5a6               	lda w1
   988  a672 8532               	sta r_entno
   989  a674 20a7a2             	jsr copyent
   990  a677 e6a8               	inc w2
   991  a679 8014               	bra .after
   992  a67b e6a6               .cont	inc w1
   993  a67d 80c4               	bra .ent
   994                          .nextblk
   995  a67f a5a4               	lda w0
   996  a681 85ac               	sta w4
   997  a683 ad0213             	lda BLK+2
   998  a686 85a4               	sta w0
   999  a688 a90100             	lda #1
  1000  a68b 85a6               	sta w1
  1001  a68d 80ab               	bra .blk
  1002  a68f 2014a5             .after	jsr nextname16
  1003  a692 a90000             	lda #0
  1004  a695 2a                 	rol
  1005  a696 85aa               	sta w3			; more
  1006  a698 a5a8               	lda w2
  1007  a69a d00c               	bne .found
  1008  a69c a5aa               	lda w3
  1009  a69e f004               	beq +
  1010  a6a0 a94400             	lda #$44
  1011  a6a3 60                 	rts
  1012  a6a4 a94600             +	lda #$46
  1013  a6a7 60                 	rts
  1014  a6a8 a5aa               .found	lda w3
  1015  a6aa d001               	bne +
  1016  a6ac 60                 	rts			; (A = 0)
  1017  a6ad adcc1a             +	lda ENT			; a file in the middle of the path?
  1018  a6b0 29f000             	and #$00f0
  1019  a6b3 c9d000             	cmp #$00d0
  1020  a6b6 f004               	beq +
  1021  a6b8 a94400             	lda #$44
  1022  a6bb 60                 	rts
  1023  a6bc addd1a             +	lda ENT+$11
  1024  a6bf 852e               	sta r_dirkey
  1025  a6c1 4c28a6             	jmp .loop
  1026                          
  1027                          	!zone isopen
  1028                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
  1029  a6c4 a20000             	ldx #0
  1030  a6c7 bd0019             .l	lda FCBT+F_USED,x
  1031  a6ca 29ff00             	and #$00ff
  1032  a6cd f021               	beq .next
  1033  a6cf bd0119             	lda FCBT+F_DEV,x
  1034  a6d2 29ff00             	and #$00ff
  1035  a6d5 c52a               	cmp r_dev
  1036  a6d7 d017               	bne .next
  1037  a6d9 bd0c19             	lda FCBT+F_DIRBLK,x
  1038  a6dc c530               	cmp r_block
  1039  a6de d010               	bne .next
  1040  a6e0 bd0719             	lda FCBT+F_ENTNO,x
  1041  a6e3 29ff00             	and #$00ff
  1042  a6e6 c532               	cmp r_entno
  1043  a6e8 d006               	bne .next
  1044  a6ea a95000             	lda #$50
  1045  a6ed 4c07a2             	jmp throw
  1046  a6f0 8a                 .next	txa
  1047  a6f1 18                 	clc
  1048  a6f2 692000             	adc #32
  1049  a6f5 aa                 	tax
  1050  a6f6 e00001             	cpx #256
  1051  a6f9 d0cc               	bne .l
  1052  a6fb 60                 	rts
  1053                          
  1054                          ; ---------------------------------------------------------------- the bitmap
  1055                          
  1056                          	!zone volinfo
  1057                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1058  a6fc a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1059  a6ff 2008a4             	jsr rd_vblk
  1060  a702 a90017             	lda #VBLK
  1061  a705 201ca5             	jsr isvolhdr
  1062  a708 b006               	bcs +
  1063  a70a a95200             	lda #$52
  1064  a70d 4c07a2             	jmp throw
  1065  a710 ad2717             +	lda VBLK+4+$23
  1066  a713 8526               	sta vb_bm
  1067  a715 ad2917             	lda VBLK+4+$25
  1068  a718 8528               	sta vb_total
  1069  a71a 60                 	rts
  1070                          
  1071                          	!zone nbitmap
  1072                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1073  a71b a528               	lda vb_total
  1074  a71d 18                 	clc
  1075  a71e 69ff0f             	adc #$0fff
  1076  a721 6a                 	ror
  1077  a722 4a                 	lsr
  1078  a723 4a                 	lsr
  1079  a724 4a                 	lsr
  1080  a725 4a                 	lsr
  1081  a726 4a                 	lsr
  1082  a727 4a                 	lsr
  1083  a728 4a                 	lsr
  1084  a729 4a                 	lsr
  1085  a72a 4a                 	lsr
  1086  a72b 4a                 	lsr
  1087  a72c 4a                 	lsr
  1088  a72d 60                 	rts
  1089                          
  1090                          	!zone alloc
  1091                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1092  a72e 20fca6             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1093  a731 201ba7             	jsr nbitmap
  1094  a734 853a               	sta t3
  1095  a736 643c               	stz t4			; k: the bitmap block
  1096  a738 a53c               .k	lda t4
  1097  a73a c53a               	cmp t3
  1098  a73c b074               	bcs .full
  1099  a73e 18                 	clc
  1100  a73f 6526               	adc vb_bm
  1101  a741 20f8a3             	jsr rd_blk2
  1102  a744 a00000             	ldy #0
  1103  a747 b90015             .i	lda BLK2,y
  1104  a74a 29ff00             	and #$00ff
  1105  a74d d00a               	bne .found
  1106  a74f c8                 	iny
  1107  a750 c00002             	cpy #512
  1108  a753 d0f2               	bne .i
  1109  a755 e63c               	inc t4
  1110  a757 80df               	bra .k
  1111  a759 a20000             .found	ldx #0			; the first free block in this byte
  1112  a75c e220               	+A8
  1113  a75e 0a                 -	asl
  1114  a75f b003               	bcs +
  1115  a761 e8                 	inx
  1116  a762 80fa               	bra -
  1117  a764 c220               +	+A16
  1118  a766 8636               	stx t1
  1119  a768 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1120  a76a eb                 	xba
  1121  a76b 2900ff             	and #$ff00
  1122  a76e 0a                 	asl
  1123  a76f 0a                 	asl
  1124  a770 0a                 	asl
  1125  a771 0a                 	asl
  1126  a772 8538               	sta t2
  1127  a774 98                 	tya
  1128  a775 0a                 	asl
  1129  a776 0a                 	asl
  1130  a777 0a                 	asl
  1131  a778 18                 	clc
  1132  a779 6538               	adc t2
  1133  a77b 6536               	adc t1
  1134  a77d 8538               	sta t2
  1135  a77f c528               	cmp vb_total
  1136  a781 b035               	bcs .bad		; a free bit past the end: a damaged bitmap
  1137  a783 c90600             	cmp #6			; (or for a boot, volume directory or bitmap block)
  1138  a786 9030               	bcc .bad
  1139  a788 38                 	sec
  1140  a789 e526               	sbc vb_bm
  1141  a78b c53a               	cmp t3
  1142  a78d 9029               	bcc .bad
  1143  a78f e220               	+A8
  1144  a791 bf90a21d           	lda CBL+bitmask,x
  1145  a795 49ff               	eor #$ff
  1146  a797 390015             	and BLK2,y
  1147  a79a 990015             	sta BLK2,y
  1148  a79d c220               	+A16
  1149  a79f a53c               	lda t4
  1150  a7a1 18                 	clc
  1151  a7a2 6526               	adc vb_bm
  1152  a7a4 2000a4             	jsr wr_blk2
  1153  a7a7 2006a3             	jsr zblk2
  1154  a7aa a538               	lda t2
  1155  a7ac 2000a4             	jsr wr_blk2
  1156  a7af a538               	lda t2
  1157  a7b1 60                 	rts
  1158  a7b2 a94800             .full	lda #$48
  1159  a7b5 4c07a2             	jmp throw
  1160  a7b8 a95a00             .bad	lda #$5a
  1161  a7bb 4c07a2             	jmp throw
  1162                          
  1163                          	!zone release
  1164                          release				; free block A of io_dev (0 is ignored: a sparse pointer).
  1165  a7be c90000             	cmp #0			; E_BADBLK ($5A, a damaged volume) for a block past the end, a
  1166  a7c1 d001               	bne +			; boot or volume directory block (0-5) or a bitmap block
  1167  a7c3 60                 	rts
  1168  a7c4 8538               +	sta t2
  1169  a7c6 20fca6             	jsr volinfo
  1170  a7c9 a538               	lda t2
  1171  a7cb c528               	cmp vb_total
  1172  a7cd b047               	bcs .bad
  1173  a7cf c90600             	cmp #6
  1174  a7d2 9042               	bcc .bad
  1175  a7d4 201ba7             	jsr nbitmap
  1176  a7d7 853a               	sta t3
  1177  a7d9 a538               	lda t2
  1178  a7db 38                 	sec
  1179  a7dc e526               	sbc vb_bm
  1180  a7de c53a               	cmp t3
  1181  a7e0 9034               	bcc .bad
  1182  a7e2 a538               	lda t2
  1183  a7e4 eb                 	xba
  1184  a7e5 29ff00             	and #$00ff
  1185  a7e8 4a                 	lsr
  1186  a7e9 4a                 	lsr
  1187  a7ea 4a                 	lsr
  1188  a7eb 4a                 	lsr
  1189  a7ec 18                 	clc
  1190  a7ed 6526               	adc vb_bm
  1191  a7ef 853a               	sta t3
  1192  a7f1 20f8a3             	jsr rd_blk2
  1193  a7f4 a538               	lda t2
  1194  a7f6 29ff0f             	and #$0fff
  1195  a7f9 4a                 	lsr
  1196  a7fa 4a                 	lsr
  1197  a7fb 4a                 	lsr
  1198  a7fc a8                 	tay
  1199  a7fd a538               	lda t2
  1200  a7ff 290700             	and #$0007
  1201  a802 aa                 	tax
  1202  a803 e220               	+A8
  1203  a805 bf90a21d           	lda CBL+bitmask,x
  1204  a809 190015             	ora BLK2,y
  1205  a80c 990015             	sta BLK2,y
  1206  a80f c220               	+A16
  1207  a811 a53a               	lda t3
  1208  a813 4c00a4             	jmp wr_blk2
  1209  a816 a95a00             .bad	lda #$5a
  1210  a819 4c07a2             	jmp throw
  1211                          
  1212                          	!zone freecount
  1213                          freecount			; A = the number of free blocks on io_dev
  1214  a81c 20fca6             	jsr volinfo
  1215  a81f 6436               	stz t1			; n
  1216  a821 a528               	lda vb_total
  1217  a823 853c               	sta t4			; the blocks left to look at
  1218  a825 f058               	beq .done
  1219  a827 643a               	stz t3			; k
  1220  a829 a53a               .k	lda t3
  1221  a82b 18                 	clc
  1222  a82c 6526               	adc vb_bm
  1223  a82e 20f8a3             	jsr rd_blk2
  1224  a831 a00000             	ldy #0
  1225  a834 b90015             .byte	lda BLK2,y
  1226  a837 29ff00             	and #$00ff
  1227  a83a 8538               	sta t2
  1228  a83c a53c               	lda t4			; a whole byte?
  1229  a83e c90800             	cmp #8
  1230  a841 901d               	bcc .bits
  1231  a843 a538               	lda t2
  1232  a845 f00d               	beq .none
  1233  a847 c9ff00             	cmp #$00ff
  1234  a84a d014               	bne .bits
  1235  a84c a536               	lda t1
  1236  a84e 18                 	clc
  1237  a84f 690800             	adc #8
  1238  a852 8536               	sta t1
  1239  a854 a53c               .none	lda t4
  1240  a856 38                 	sec
  1241  a857 e90800             	sbc #8
  1242  a85a 853c               	sta t4
  1243  a85c f021               	beq .done
  1244  a85e 8015               	bra .nextbyte
  1245  a860 a20800             .bits	ldx #8
  1246  a863 0638               .bit	asl t2
  1247  a865 a538               	lda t2
  1248  a867 890001             	bit #$0100
  1249  a86a f002               	beq +
  1250  a86c e636               	inc t1
  1251  a86e c63c               +	dec t4
  1252  a870 f00d               	beq .done
  1253  a872 ca                 	dex
  1254  a873 d0ee               	bne .bit
  1255                          .nextbyte
  1256  a875 c8                 	iny
  1257  a876 c00002             	cpy #512
  1258  a879 d0b9               	bne .byte
  1259  a87b e63a               	inc t3
  1260  a87d 80aa               	bra .k
  1261  a87f a536               .done	lda t1
  1262  a881 60                 	rts
  1263                          
  1264                          ; ---------------------------------------------------------------- directories
  1265                          
  1266                          	!zone dircount
  1267                          dircount			; the file count in the header of directory A (key block) += X
  1268  a882 85ae               	sta w5			; (reads the key block into BLK)
  1269  a884 86b0               	stx w6
  1270  a886 20eea3             	jsr rd_blk
  1271  a889 ad2513             	lda BLK+4+$21
  1272  a88c 18                 	clc
  1273  a88d 65b0               	adc w6
  1274  a88f 8d2513             	sta BLK+4+$21
  1275  a892 a5ae               	lda w5
  1276  a894 4cf3a3             	jmp wr_blk
  1277                          
  1278                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1279                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1280                          	!zone freeslot
  1281                          freeslot
  1282  a897 a530               	lda r_block
  1283  a899 f001               	beq +
  1284  a89b 60                 	rts
  1285  a89c a52e               +	lda r_dirkey
  1286  a89e c90200             	cmp #2
  1287  a8a1 d006               	bne +
  1288  a8a3 a94900             	lda #$49
  1289  a8a6 4c07a2             	jmp throw
  1290  a8a9 85a4               +	sta w0			; its last block
  1291  a8ab 20fca6             	jsr volinfo
  1292  a8ae 64ac               	stz w4			; (the previous one)
  1293  a8b0 a5a4               -	lda w0
  1294  a8b2 a6ac               	ldx w4
  1295  a8b4 20cea5             	jsr dirread
  1296  a8b7 ad0213             	lda BLK+2
  1297  a8ba f008               	beq +
  1298  a8bc a6a4               	ldx w0
  1299  a8be 86ac               	stx w4
  1300  a8c0 85a4               	sta w0
  1301  a8c2 80ec               	bra -
  1302  a8c4 202ea7             +	jsr alloc
  1303  a8c7 85a6               	sta w1			; nb
  1304  a8c9 a5a4               	lda w0
  1305  a8cb 20eea3             	jsr rd_blk
  1306  a8ce a5a6               	lda w1
  1307  a8d0 8d0213             	sta BLK+2
  1308  a8d3 a5a4               	lda w0
  1309  a8d5 20f3a3             	jsr wr_blk
  1310  a8d8 20fba2             	jsr zblk
  1311  a8db a5a4               	lda w0
  1312  a8dd 8d0013             	sta BLK
  1313  a8e0 a5a6               	lda w1
  1314  a8e2 20f3a3             	jsr wr_blk
  1315  a8e5 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1316  a8e7 20eea3             	jsr rd_blk		; where)
  1317  a8ea ad2713             	lda BLK+4+$23
  1318  a8ed 85a8               	sta w2			; pblock
  1319  a8ef ad2913             	lda BLK+4+$25
  1320  a8f2 29ff00             	and #$00ff
  1321  a8f5 85aa               	sta w3			; pent
  1322  a8f7 a5a8               	lda w2			; (where the header says its entry is: damaged if that
  1323  a8f9 20aea5             	jsr dirok		; can't be)
  1324  a8fc a5aa               	lda w3
  1325  a8fe f034               	beq .bad
  1326  a900 c90e00             	cmp #14
  1327  a903 b02f               	bcs .bad
  1328  a905 a5a8               	lda w2
  1329  a907 20eea3             	jsr rd_blk
  1330  a90a a90013             	lda #BLK
  1331  a90d a6aa               	ldx w3
  1332  a90f 2098a2             	jsr setep
  1333  a912 a01300             	ldy #$13
  1334  a915 b122               	lda (ep),y
  1335  a917 1a                 	inc
  1336  a918 9122               	sta (ep),y
  1337  a91a a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1338  a91d b122               	lda (ep),y
  1339  a91f 18                 	clc
  1340  a920 690200             	adc #2
  1341  a923 9122               	sta (ep),y
  1342  a925 a5a8               	lda w2
  1343  a927 20f3a3             	jsr wr_blk
  1344  a92a a5a6               	lda w1
  1345  a92c 8530               	sta r_block
  1346  a92e a90100             	lda #1
  1347  a931 8532               	sta r_entno
  1348  a933 60                 	rts
  1349  a934 a95a00             .bad	lda #$5a
  1350  a937 4c07a2             	jmp throw
  1351                          
  1352                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1353                          
  1354                          	!zone c_create
  1355                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1356  a93a a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1357  a93d a21000             	ldx #pp
  1358  a940 2068a2             	jsr getptr
  1359  a943 2045a4             	jsr fullpath
  1360  a946 20e4a5             	jsr lookup
  1361  a949 d004               	bne +
  1362  a94b a94700             	lda #$47		; (the volume itself too)
  1363  a94e 60                 	rts
  1364  a94f c94600             +	cmp #$46
  1365  a952 f001               	beq +
  1366  a954 60                 	rts
  1367  a955 a00800             +	ldy #8
  1368  a958 b70c               	lda [parm],y
  1369  a95a 29ff00             	and #$00ff
  1370  a95d 85b8               	sta v0			; storage type
  1371  a95f c90100             	cmp #$01
  1372  a962 f009               	beq +
  1373  a964 c90d00             	cmp #$0d
  1374  a967 f004               	beq +
  1375  a969 a94b00             	lda #$4b
  1376  a96c 60                 	rts
  1377  a96d 2097a8             +	jsr freeslot
  1378  a970 202ea7             	jsr alloc
  1379  a973 85ba               	sta v1			; key
  1380  a975 a00900             	ldy #9
  1381  a978 b70c               	lda [parm],y
  1382  a97a f00b               	beq .now
  1383  a97c 85a0               	sta when
  1384  a97e a00b00             	ldy #11
  1385  a981 b70c               	lda [parm],y
  1386  a983 85a2               	sta when+2
  1387  a985 8003               	bra +
  1388  a987 2038a3             .now	jsr stamp
  1389  a98a a5b8               +	lda v0
  1390  a98c c90d00             	cmp #$0d
  1391  a98f d052               	bne .entry
  1392  a991 20fba2             	jsr zblk		; the new directory's key block: its header
  1393  a994 a90013             	lda #BLK
  1394  a997 a20100             	ldx #1
  1395  a99a 2098a2             	jsr setep
  1396  a99d a01800             	ldy #$18
  1397  a9a0 20f0a2             	jsr putwhen
  1398  a9a3 a530               	lda r_block
  1399  a9a5 a02300             	ldy #$23
  1400  a9a8 9122               	sta (ep),y
  1401  a9aa e220               	+A8
  1402  a9ac a570               	lda rname
  1403  a9ae 09e0               	ora #$e0
  1404  a9b0 9222               	sta (ep)
  1405  a9b2 a01000             	ldy #$10
  1406  a9b5 a975               	lda #$75
  1407  a9b7 9122               	sta (ep),y
  1408  a9b9 a01e00             	ldy #$1e
  1409  a9bc a9c3               	lda #$c3
  1410  a9be 9122               	sta (ep),y
  1411  a9c0 c8                 	iny
  1412  a9c1 a927               	lda #$27
  1413  a9c3 9122               	sta (ep),y
  1414  a9c5 c8                 	iny
  1415  a9c6 a90d               	lda #$0d
  1416  a9c8 9122               	sta (ep),y
  1417  a9ca a02500             	ldy #$25
  1418  a9cd a532               	lda r_entno
  1419  a9cf 9122               	sta (ep),y
  1420  a9d1 c8                 	iny
  1421  a9d2 a927               	lda #$27
  1422  a9d4 9122               	sta (ep),y
  1423  a9d6 c220               	+A16
  1424  a9d8 a27000             	ldx #rname
  1425  a9db 20d8a2             	jsr putname
  1426  a9de a5ba               	lda v1
  1427  a9e0 20f3a3             	jsr wr_blk
  1428  a9e3 a530               .entry	lda r_block		; the entry
  1429  a9e5 20eea3             	jsr rd_blk
  1430  a9e8 a90013             	lda #BLK
  1431  a9eb a632               	ldx r_entno
  1432  a9ed 2098a2             	jsr setep
  1433  a9f0 20baa2             	jsr zent
  1434  a9f3 a27000             	ldx #rname
  1435  a9f6 20d8a2             	jsr putname
  1436  a9f9 e220               	+A8
  1437  a9fb a5b8               	lda v0
  1438  a9fd 0a                 	asl
  1439  a9fe 0a                 	asl
  1440  a9ff 0a                 	asl
  1441  aa00 0a                 	asl
  1442  aa01 0570               	ora rname
  1443  aa03 9222               	sta (ep)
  1444  aa05 a90f               	lda #$0f
  1445  aa07 a6b8               	ldx v0
  1446  aa09 e00d00             	cpx #$0d
  1447  aa0c f005               	beq +
  1448  aa0e a00500             	ldy #5
  1449  aa11 b70c               	lda [parm],y
  1450  aa13 a01000             +	ldy #$10
  1451  aa16 9122               	sta (ep),y
  1452  aa18 a00400             	ldy #4
  1453  aa1b b70c               	lda [parm],y
  1454  aa1d a01e00             	ldy #$1e
  1455  aa20 9122               	sta (ep),y
  1456  aa22 c220               	+A16
  1457  aa24 a5ba               	lda v1
  1458  aa26 a01100             	ldy #$11
  1459  aa29 9122               	sta (ep),y
  1460  aa2b a90100             	lda #1
  1461  aa2e a01300             	ldy #$13
  1462  aa31 9122               	sta (ep),y
  1463  aa33 a90000             	lda #0
  1464  aa36 a6b8               	ldx v0
  1465  aa38 e00d00             	cpx #$0d
  1466  aa3b d003               	bne +
  1467  aa3d a90002             	lda #$0200
  1468  aa40 a01500             +	ldy #$15
  1469  aa43 9122               	sta (ep),y
  1470  aa45 a01800             	ldy #$18
  1471  aa48 20f0a2             	jsr putwhen
  1472  aa4b a00600             	ldy #6
  1473  aa4e b70c               	lda [parm],y
  1474  aa50 a01f00             	ldy #$1f
  1475  aa53 9122               	sta (ep),y
  1476  aa55 a02100             	ldy #$21
  1477  aa58 20f0a2             	jsr putwhen
  1478  aa5b a52e               	lda r_dirkey
  1479  aa5d a02500             	ldy #$25
  1480  aa60 9122               	sta (ep),y
  1481  aa62 a530               	lda r_block
  1482  aa64 20f3a3             	jsr wr_blk
  1483  aa67 a52e               	lda r_dirkey
  1484  aa69 a20100             	ldx #1
  1485  aa6c 2082a8             	jsr dircount
  1486  aa6f a90000             	lda #0
  1487  aa72 60                 	rts
  1488                          
  1489                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1490                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1491                          	!zone freefile
  1492                          freefile
  1493  aa73 20fca6             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  1494  aa76 addd1a             	lda ENT+$11
  1495  aa79 85a4               	sta w0			; key
  1496  aa7b adcc1a             	lda ENT
  1497  aa7e 29f000             	and #$00f0
  1498  aa81 c9d000             	cmp #$00d0
  1499  aa84 d01e               	bne .notdir
  1500  aa86 64a8               	stz w2			; (the previous block)
  1501  aa88 a5a4               .dir	lda w0
  1502  aa8a d001               	bne +
  1503  aa8c 60                 	rts
  1504  aa8d a6a8               +	ldx w2
  1505  aa8f 20cea5             	jsr dirread
  1506  aa92 ad0213             	lda BLK+2
  1507  aa95 85a6               	sta w1
  1508  aa97 a5a4               	lda w0
  1509  aa99 85a8               	sta w2
  1510  aa9b 20bea7             	jsr release
  1511  aa9e a5a6               	lda w1
  1512  aaa0 85a4               	sta w0
  1513  aaa2 80e4               	bra .dir
  1514  aaa4 c91000             .notdir	cmp #$0010
  1515  aaa7 d005               	bne +
  1516  aaa9 a5a4               	lda w0
  1517  aaab 4cbea7             	jmp release
  1518  aaae 85a8               +	sta w2			; storage type << 4
  1519  aab0 a5a4               	lda w0
  1520  aab2 c528               	cmp vb_total
  1521  aab4 b06e               	bcs .bad
  1522  aab6 64aa               	stz w3			; i
  1523  aab8 a5a4               .i	lda w0
  1524  aaba 85ac               	sta w4			; ib (a sapling: the key)
  1525  aabc a5a8               	lda w2
  1526  aabe c93000             	cmp #$0030
  1527  aac1 d020               	bne .have
  1528  aac3 a5a4               	lda w0			; a tree: from the master index
  1529  aac5 20eea3             	jsr rd_blk
  1530  aac8 a6aa               	ldx w3
  1531  aaca bd0013             	lda BLK,x
  1532  aacd 29ff00             	and #$00ff
  1533  aad0 85ac               	sta w4
  1534  aad2 bd0014             	lda BLK+256,x
  1535  aad5 29ff00             	and #$00ff
  1536  aad8 eb                 	xba
  1537  aad9 05ac               	ora w4
  1538  aadb 85ac               	sta w4
  1539  aadd f02f               	beq .nexti
  1540  aadf c528               	cmp vb_total
  1541  aae1 b041               	bcs .bad
  1542  aae3 a5ac               .have	lda w4
  1543  aae5 20eea3             	jsr rd_blk
  1544  aae8 64ae               	stz w5			; j
  1545  aaea a6ae               .j	ldx w5
  1546  aaec bd0013             	lda BLK,x
  1547  aaef 29ff00             	and #$00ff
  1548  aaf2 85b0               	sta w6
  1549  aaf4 bd0014             	lda BLK+256,x
  1550  aaf7 29ff00             	and #$00ff
  1551  aafa eb                 	xba
  1552  aafb 05b0               	ora w6
  1553  aafd 20bea7             	jsr release
  1554  ab00 e6ae               	inc w5
  1555  ab02 a5ae               	lda w5
  1556  ab04 c90001             	cmp #256
  1557  ab07 d0e1               	bne .j
  1558  ab09 a5ac               	lda w4
  1559  ab0b 20bea7             	jsr release
  1560  ab0e a5a8               .nexti	lda w2
  1561  ab10 c93000             	cmp #$0030
  1562  ab13 d00e               	bne .ret
  1563  ab15 e6aa               	inc w3
  1564  ab17 a5aa               	lda w3
  1565  ab19 c98000             	cmp #128
  1566  ab1c d09a               	bne .i
  1567  ab1e a5a4               	lda w0
  1568  ab20 4cbea7             	jmp release
  1569  ab23 60                 .ret	rts
  1570  ab24 a95a00             .bad	lda #$5a
  1571  ab27 4c07a2             	jmp throw
  1572                          
  1573                          	!zone c_destroy
  1574                          c_destroy			; $C1: +1 pathname
  1575  ab2a a00100             	ldy #1
  1576  ab2d a21000             	ldx #pp
  1577  ab30 2068a2             	jsr getptr
  1578  ab33 2045a4             	jsr fullpath
  1579  ab36 20e4a5             	jsr lookup
  1580  ab39 f001               	beq +
  1581  ab3b 60                 	rts
  1582  ab3c a52c               +	lda r_isvol
  1583  ab3e d021               	bne .acc
  1584  ab40 adea1a             	lda ENT+$1e
  1585  ab43 298000             	and #$0080
  1586  ab46 f019               	beq .acc
  1587  ab48 20c4a6             	jsr isopen
  1588  ab4b adcc1a             	lda ENT
  1589  ab4e 29f000             	and #$00f0
  1590  ab51 c9d000             	cmp #$00d0
  1591  ab54 d00f               	bne .file
  1592  ab56 addd1a             	lda ENT+$11
  1593  ab59 20eea3             	jsr rd_blk
  1594  ab5c ad2513             	lda BLK+4+$21
  1595  ab5f f012               	beq .free
  1596  ab61 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1597  ab64 60                 	rts
  1598  ab65 c91000             .file	cmp #$0010
  1599  ab68 9005               	bcc .bst
  1600  ab6a c94000             	cmp #$0040
  1601  ab6d 9004               	bcc .free
  1602  ab6f a94b00             .bst	lda #$4b
  1603  ab72 60                 	rts
  1604  ab73 2073aa             .free	jsr freefile
  1605  ab76 a530               	lda r_block
  1606  ab78 20eea3             	jsr rd_blk
  1607  ab7b a90013             	lda #BLK
  1608  ab7e a632               	ldx r_entno
  1609  ab80 2098a2             	jsr setep
  1610  ab83 e220               	+A8
  1611  ab85 a900               	lda #0
  1612  ab87 9222               	sta (ep)
  1613  ab89 c220               	+A16
  1614  ab8b a530               	lda r_block
  1615  ab8d 20f3a3             	jsr wr_blk
  1616  ab90 a52e               	lda r_dirkey
  1617  ab92 a2ffff             	ldx #$ffff
  1618  ab95 2082a8             	jsr dircount
  1619  ab98 a90000             	lda #0
  1620  ab9b 60                 	rts
  1621                          
  1622                          	!zone c_rename
  1623                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1624  ab9c a00100             	ldy #1
  1625  ab9f a21000             	ldx #pp
  1626  aba2 2068a2             	jsr getptr
  1627  aba5 2045a4             	jsr fullpath
  1628  aba8 a24000             	ldx #64			; OLD = PATH
  1629  abab bd441a             -	lda PATH,x
  1630  abae 9d881a             	sta OLD,x
  1631  abb1 ca                 	dex
  1632  abb2 ca                 	dex
  1633  abb3 10f6               	bpl -
  1634  abb5 a00400             	ldy #4
  1635  abb8 a21000             	ldx #pp
  1636  abbb 2068a2             	jsr getptr
  1637  abbe 2045a4             	jsr fullpath
  1638  abc1 64b8               	stz v0
  1639  abc3 64ba               	stz v1
  1640  abc5 e230               	+AXY8			; the same directory: everything up to the last / must match
  1641  abc7 ae881a             	ldx OLD
  1642  abca bd881a             -	lda OLD,x
  1643  abcd c92f               	cmp #'/'
  1644  abcf f003               	beq +
  1645  abd1 ca                 	dex
  1646  abd2 80f6               	bra -
  1647  abd4 86b8               +	stx v0			; lo
  1648  abd6 ae441a             	ldx PATH
  1649  abd9 bd441a             -	lda PATH,x
  1650  abdc c92f               	cmp #'/'
  1651  abde f003               	beq +
  1652  abe0 ca                 	dex
  1653  abe1 80f6               	bra -
  1654  abe3 86ba               +	stx v1			; ln
  1655  abe5 e4b8               	cpx v0
  1656  abe7 d028               	bne .bad8
  1657  abe9 bd881a             -	lda OLD,x
  1658  abec dd441a             	cmp PATH,x
  1659  abef d020               	bne .bad8
  1660  abf1 ca                 	dex
  1661  abf2 d0f5               	bne -
  1662  abf4 c230               	+AXY16
  1663  abf6 20e4a5             	jsr lookup
  1664  abf9 d004               	bne +
  1665  abfb a94700             	lda #$47
  1666  abfe 60                 	rts
  1667  abff c94600             +	cmp #$46
  1668  ac02 f013               	beq .ok
  1669  ac04 c94500             	cmp #$45
  1670  ac07 d007               	bne .ret
  1671  ac09 a6b8               	ldx v0
  1672  ac0b e00100             	cpx #1
  1673  ac0e f007               	beq .ok
  1674  ac10 60                 .ret	rts
  1675  ac11 c230               .bad8	+AXY16
  1676  ac13 a94000             	lda #$40
  1677  ac16 60                 	rts
  1678  ac17 e230               .ok	+AXY8			; newname = what's after the last /
  1679  ac19 a6ba               	ldx v1
  1680  ac1b a000               	ldy #0
  1681  ac1d ec441a             -	cpx PATH
  1682  ac20 f00a               	beq +
  1683  ac22 e8                 	inx
  1684  ac23 c8                 	iny
  1685  ac24 bd441a             	lda PATH,x
  1686  ac27 998011             	sta DPB+newname,y
  1687  ac2a 80f1               	bra -
  1688  ac2c 8480               +	sty newname
  1689  ac2e c230               	+AXY16
  1690  ac30 a24000             	ldx #64			; PATH = OLD
  1691  ac33 bd881a             -	lda OLD,x
  1692  ac36 9d441a             	sta PATH,x
  1693  ac39 ca                 	dex
  1694  ac3a ca                 	dex
  1695  ac3b 10f6               	bpl -
  1696  ac3d 20e4a5             	jsr lookup
  1697  ac40 f001               	beq +
  1698  ac42 60                 	rts
  1699  ac43 a52c               +	lda r_isvol
  1700  ac45 d003               	bne +
  1701  ac47 4c10ad             	jmp .file
  1702  ac4a 64bc               +	stz v2			; the volume's name. If the prefix is on this volume, it gets
  1703  ac4c ad881a             	lda OLD			; the new name ($40 if that would make it too long): v2 = its
  1704  ac4f 29ff00             	and #$00ff		; new length (0: not on it)
  1705  ac52 3a                 	dec
  1706  ac53 85be               	sta v3			; on: the old name's length
  1707  ac55 1a                 	inc
  1708  ac56 1a                 	inc
  1709  ac57 85c0               	sta v4
  1710  ac59 ad001a             	lda PREFIX
  1711  ac5c 29ff00             	and #$00ff
  1712  ac5f c5c0               	cmp v4
  1713  ac61 903a               	bcc .np			; shorter than "/NAME/"
  1714  ac63 e230               	+AXY8
  1715  ac65 a201               	ldx #1
  1716  ac67 bd001a             -	lda PREFIX,x		; "/NAME"
  1717  ac6a dd881a             	cmp OLD,x
  1718  ac6d d02c               	bne .np8
  1719  ac6f e8                 	inx
  1720  ac70 e4c0               	cpx v4
  1721  ac72 d0f3               	bne -
  1722  ac74 bd001a             	lda PREFIX,x
  1723  ac77 c92f               	cmp #'/'
  1724  ac79 d020               	bne .np8
  1725  ac7b c230               	+AXY16
  1726  ac7d ad001a             	lda PREFIX
  1727  ac80 29ff00             	and #$00ff
  1728  ac83 38                 	sec
  1729  ac84 e5be               	sbc v3
  1730  ac86 85bc               	sta v2
  1731  ac88 a580               	lda newname
  1732  ac8a 29ff00             	and #$00ff
  1733  ac8d 18                 	clc
  1734  ac8e 65bc               	adc v2
  1735  ac90 85bc               	sta v2
  1736  ac92 c94100             	cmp #65
  1737  ac95 9006               	bcc .np
  1738  ac97 a94000             	lda #$40
  1739  ac9a 60                 	rts
  1740  ac9b c230               .np8	+AXY16
  1741  ac9d a90200             .np	lda #2
  1742  aca0 20eea3             	jsr rd_blk
  1743  aca3 a90013             	lda #BLK
  1744  aca6 a20100             	ldx #1
  1745  aca9 2098a2             	jsr setep
  1746  acac 20c9a2             	jsr clrname
  1747  acaf e220               	+A8
  1748  acb1 a580               	lda newname
  1749  acb3 09f0               	ora #$f0
  1750  acb5 9222               	sta (ep)
  1751  acb7 c220               	+A16
  1752  acb9 a28000             	ldx #newname
  1753  acbc 20d8a2             	jsr putname
  1754  acbf a90200             	lda #2
  1755  acc2 20f3a3             	jsr wr_blk
  1756  acc5 a5bc               	lda v2
  1757  acc7 f043               	beq .vx
  1758  acc9 e230               	+AXY8			; the prefix: "/" new name, then what followed the old name
  1759  accb ad001a             	lda PREFIX		; (by way of BLK)
  1760  acce 38                 	sec
  1761  accf e5be               	sbc v3
  1762  acd1 3a                 	dec
  1763  acd2 85c0               	sta v4			; its length
  1764  acd4 a6be               	ldx v3
  1765  acd6 a000               	ldy #0
  1766  acd8 c4c0               -	cpy v4
  1767  acda f00a               	beq +
  1768  acdc bd021a             	lda PREFIX+2,x
  1769  acdf 990013             	sta BLK,y
  1770  ace2 e8                 	inx
  1771  ace3 c8                 	iny
  1772  ace4 80f2               	bra -
  1773  ace6 a200               +	ldx #0
  1774  ace8 e480               -	cpx newname
  1775  acea f009               	beq +
  1776  acec bd8111             	lda DPB+newname+1,x
  1777  acef 9d021a             	sta PREFIX+2,x
  1778  acf2 e8                 	inx
  1779  acf3 80f3               	bra -
  1780  acf5 a000               +	ldy #0
  1781  acf7 c4c0               -	cpy v4
  1782  acf9 f00a               	beq +
  1783  acfb b90013             	lda BLK,y
  1784  acfe 9d021a             	sta PREFIX+2,x
  1785  ad01 e8                 	inx
  1786  ad02 c8                 	iny
  1787  ad03 80f2               	bra -
  1788  ad05 a5bc               +	lda v2
  1789  ad07 8d001a             	sta PREFIX
  1790  ad0a c230               	+AXY16
  1791  ad0c a90000             .vx	lda #0
  1792  ad0f 60                 	rts
  1793  ad10 adea1a             .file	lda ENT+$1e
  1794  ad13 294000             	and #$0040
  1795  ad16 d004               	bne +
  1796  ad18 a94e00             	lda #$4e
  1797  ad1b 60                 	rts
  1798  ad1c 20c4a6             +	jsr isopen
  1799  ad1f a530               	lda r_block
  1800  ad21 20eea3             	jsr rd_blk
  1801  ad24 a90013             	lda #BLK
  1802  ad27 a632               	ldx r_entno
  1803  ad29 2098a2             	jsr setep
  1804  ad2c 20c9a2             	jsr clrname
  1805  ad2f e220               	+A8
  1806  ad31 b222               	lda (ep)
  1807  ad33 29f0               	and #$f0
  1808  ad35 0580               	ora newname
  1809  ad37 9222               	sta (ep)
  1810  ad39 c220               	+A16
  1811  ad3b a28000             	ldx #newname
  1812  ad3e 20d8a2             	jsr putname
  1813  ad41 a530               	lda r_block
  1814  ad43 20f3a3             	jsr wr_blk
  1815  ad46 adcc1a             	lda ENT
  1816  ad49 29f000             	and #$00f0
  1817  ad4c c9d000             	cmp #$00d0
  1818  ad4f d029               	bne .done
  1819  ad51 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1820  ad54 85bc               	sta v2
  1821  ad56 20eea3             	jsr rd_blk
  1822  ad59 a90013             	lda #BLK
  1823  ad5c a20100             	ldx #1
  1824  ad5f 2098a2             	jsr setep
  1825  ad62 20c9a2             	jsr clrname
  1826  ad65 e220               	+A8
  1827  ad67 a580               	lda newname
  1828  ad69 09e0               	ora #$e0
  1829  ad6b 9222               	sta (ep)
  1830  ad6d c220               	+A16
  1831  ad6f a28000             	ldx #newname
  1832  ad72 20d8a2             	jsr putname
  1833  ad75 a5bc               	lda v2
  1834  ad77 20f3a3             	jsr wr_blk
  1835  ad7a a90000             .done	lda #0
  1836  ad7d 60                 	rts
  1837                          
  1838                          ; ---------------------------------------------------------------- file info
  1839                          
  1840                          	!zone c_getinfo
  1841                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1842  ad7e a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1843  ad81 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1844  ad84 2068a2             	jsr getptr
  1845  ad87 2045a4             	jsr fullpath
  1846  ad8a 20e4a5             	jsr lookup
  1847  ad8d f001               	beq +
  1848  ad8f 60                 	rts
  1849  ad90 a20e00             +	ldx #14
  1850  ad93 7490               -	stz info,x
  1851  ad95 ca                 	dex
  1852  ad96 ca                 	dex
  1853  ad97 10fa               	bpl -
  1854  ad99 e220               	+A8
  1855  ad9b adea1a             	lda ENT+$1e
  1856  ad9e 8590               	sta info+0
  1857  ada0 adcc1a             	lda ENT
  1858  ada3 4a                 	lsr
  1859  ada4 4a                 	lsr
  1860  ada5 4a                 	lsr
  1861  ada6 4a                 	lsr
  1862  ada7 8594               	sta info+4
  1863  ada9 c220               	+A16
  1864  adab ade41a             	lda ENT+$18
  1865  adae 859b               	sta info+11
  1866  adb0 ade61a             	lda ENT+$1a
  1867  adb3 859d               	sta info+13
  1868  adb5 a52c               	lda r_isvol
  1869  adb7 f019               	beq .file
  1870  adb9 201ca8             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1871  adbc 85b8               	sta v0
  1872  adbe adf11a             	lda ENT+$25
  1873  adc1 8592               	sta info+2
  1874  adc3 38                 	sec
  1875  adc4 e5b8               	sbc v0
  1876  adc6 8595               	sta info+5
  1877  adc8 e220               	+A8
  1878  adca a90f               	lda #$0f
  1879  adcc 8591               	sta info+1
  1880  adce c220               	+A16
  1881  add0 801d               	bra .out
  1882  add2 e220               .file	+A8
  1883  add4 addc1a             	lda ENT+$10
  1884  add7 8591               	sta info+1
  1885  add9 c220               	+A16
  1886  addb adeb1a             	lda ENT+$1f
  1887  adde 8592               	sta info+2
  1888  ade0 addf1a             	lda ENT+$13
  1889  ade3 8595               	sta info+5
  1890  ade5 aded1a             	lda ENT+$21
  1891  ade8 8597               	sta info+7
  1892  adea adef1a             	lda ENT+$23
  1893  aded 8599               	sta info+9
  1894  adef e220               .out	+A8
  1895  adf1 a20000             	ldx #0
  1896  adf4 a00400             	ldy #4
  1897  adf7 b590               -	lda info,x
  1898  adf9 970c               	sta [parm],y
  1899  adfb e8                 	inx
  1900  adfc c8                 	iny
  1901  adfd c01300             	cpy #19
  1902  ae00 d0f5               	bne -
  1903  ae02 c220               	+A16
  1904  ae04 a90000             	lda #0
  1905  ae07 60                 	rts
  1906                          
  1907                          	!zone c_setinfo
  1908                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1909  ae08 a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1910  ae0b a21000             	ldx #pp
  1911  ae0e 2068a2             	jsr getptr
  1912  ae11 2045a4             	jsr fullpath
  1913  ae14 20e4a5             	jsr lookup
  1914  ae17 f001               	beq +
  1915  ae19 60                 	rts
  1916  ae1a a52c               +	lda r_isvol
  1917  ae1c f01c               	beq .file
  1918  ae1e a90200             	lda #2
  1919  ae21 20eea3             	jsr rd_blk
  1920  ae24 e220               	+A8
  1921  ae26 a00400             	ldy #4
  1922  ae29 b70c               	lda [parm],y
  1923  ae2b 8d2213             	sta BLK+4+$1e
  1924  ae2e c220               	+A16
  1925  ae30 a90200             	lda #2
  1926  ae33 20f3a3             	jsr wr_blk
  1927  ae36 a90000             	lda #0
  1928  ae39 60                 	rts
  1929  ae3a a530               .file	lda r_block
  1930  ae3c 20eea3             	jsr rd_blk
  1931  ae3f a90013             	lda #BLK
  1932  ae42 a632               	ldx r_entno
  1933  ae44 2098a2             	jsr setep
  1934  ae47 e220               	+A8
  1935  ae49 a00400             	ldy #4
  1936  ae4c b70c               	lda [parm],y
  1937  ae4e a01e00             	ldy #$1e
  1938  ae51 9122               	sta (ep),y
  1939  ae53 a00500             	ldy #5
  1940  ae56 b70c               	lda [parm],y
  1941  ae58 a01000             	ldy #$10
  1942  ae5b 9122               	sta (ep),y
  1943  ae5d c220               	+A16
  1944  ae5f a00600             	ldy #6
  1945  ae62 b70c               	lda [parm],y
  1946  ae64 a01f00             	ldy #$1f
  1947  ae67 9122               	sta (ep),y
  1948  ae69 a00b00             	ldy #11
  1949  ae6c b70c               	lda [parm],y
  1950  ae6e f00b               	beq .now
  1951  ae70 85a0               	sta when
  1952  ae72 a00d00             	ldy #13
  1953  ae75 b70c               	lda [parm],y
  1954  ae77 85a2               	sta when+2
  1955  ae79 8003               	bra +
  1956  ae7b 2038a3             .now	jsr stamp
  1957  ae7e a02100             +	ldy #$21
  1958  ae81 20f0a2             	jsr putwhen
  1959  ae84 a530               	lda r_block
  1960  ae86 20f3a3             	jsr wr_blk
  1961  ae89 a90000             	lda #0
  1962  ae8c 60                 	rts
  1963                          
  1964                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1965                          
  1966                          	!zone c_online
  1967                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1968  ae8d a00200             	ldy #2
  1969  ae90 a21400             	ldx #ubuf
  1970  ae93 2068a2             	jsr getptr
  1971  ae96 a00100             	ldy #1
  1972  ae99 b70c               	lda [parm],y
  1973  ae9b 29ff00             	and #$00ff
  1974  ae9e 85b8               	sta v0			; unit
  1975  aea0 c91100             	cmp #17
  1976  aea3 9004               	bcc +
  1977  aea5 a92800             	lda #$28
  1978  aea8 60                 	rts
  1979  aea9 64ba               +	stz v1			; first
  1980  aeab a90f00             	lda #15
  1981  aeae 85bc               	sta v2			; last
  1982  aeb0 a5b8               	lda v0
  1983  aeb2 f005               	beq +
  1984  aeb4 3a                 	dec
  1985  aeb5 85ba               	sta v1
  1986  aeb7 85bc               	sta v2
  1987  aeb9 64be               +	stz v3			; o
  1988  aebb a5ba               .d	lda v1
  1989  aebd 8518               	sta io_dev
  1990  aebf a90200             	lda #2
  1991  aec2 2010a4             	jsr rd_blk_nt
  1992  aec5 85c0               	sta v4			; err
  1993  aec7 e220               	+A8
  1994  aec9 a4be               	ldy v3
  1995  aecb a900               	lda #0
  1996  aecd a21000             	ldx #16
  1997  aed0 9714               -	sta [ubuf],y
  1998  aed2 c8                 	iny
  1999  aed3 ca                 	dex
  2000  aed4 d0fa               	bne -
  2001  aed6 a5ba               	lda v1
  2002  aed8 0a                 	asl
  2003  aed9 0a                 	asl
  2004  aeda 0a                 	asl
  2005  aedb 0a                 	asl
  2006  aedc a4be               	ldy v3
  2007  aede 9714               	sta [ubuf],y
  2008  aee0 c220               	+A16
  2009  aee2 a5c0               	lda v4
  2010  aee4 d00d               	bne .err
  2011  aee6 a90013             	lda #BLK
  2012  aee9 201ca5             	jsr isvolhdr
  2013  aeec b01e               	bcs .good
  2014  aeee a95200             	lda #$52
  2015  aef1 85c0               	sta v4
  2016  aef3 a5b8               .err	lda v0
  2017  aef5 f003               	beq +
  2018  aef7 a5c0               	lda v4			; one device: its error
  2019  aef9 60                 	rts
  2020  aefa a5c0               +	lda v4
  2021  aefc c92800             	cmp #$28
  2022  aeff f047               	beq .next		; no volume file: nothing to say
  2023  af01 e220               	+A8
  2024  af03 a4be               	ldy v3
  2025  af05 c8                 	iny
  2026  af06 9714               	sta [ubuf],y
  2027  af08 c220               	+A16
  2028  af0a 8034               	bra .adv
  2029  af0c a90013             .good	lda #BLK
  2030  af0f a20100             	ldx #1
  2031  af12 2098a2             	jsr setep
  2032  af15 a00e00             	ldy #14
  2033  af18 b122               -	lda (ep),y
  2034  af1a 996011             	sta DPB+name,y
  2035  af1d 88                 	dey
  2036  af1e 88                 	dey
  2037  af1f 10f7               	bpl -
  2038  af21 e220               	+A8
  2039  af23 a560               	lda name
  2040  af25 290f               	and #$0f
  2041  af27 8534               	sta t0
  2042  af29 a4be               	ldy v3
  2043  af2b 1714               	ora [ubuf],y
  2044  af2d 9714               	sta [ubuf],y
  2045  af2f c8                 	iny
  2046  af30 a20100             	ldx #1
  2047  af33 bd6011             -	lda DPB+name,x
  2048  af36 9714               	sta [ubuf],y
  2049  af38 e8                 	inx
  2050  af39 c8                 	iny
  2051  af3a c634               	dec t0
  2052  af3c d0f5               	bne -
  2053  af3e c220               	+A16
  2054  af40 a5be               .adv	lda v3
  2055  af42 18                 	clc
  2056  af43 691000             	adc #16
  2057  af46 85be               	sta v3
  2058  af48 a5ba               .next	lda v1
  2059  af4a c5bc               	cmp v2
  2060  af4c f005               	beq +
  2061  af4e e6ba               	inc v1
  2062  af50 4cbbae             	jmp .d
  2063  af53 a5b8               +	lda v0
  2064  af55 d007               	bne +
  2065  af57 a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  2066  af59 a90000             	lda #0
  2067  af5c 9714               	sta [ubuf],y
  2068  af5e a90000             +	lda #0
  2069  af61 60                 	rts
  2070                          
  2071                          	!zone c_setprefix
  2072                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  2073  af62 a00100             	ldy #1
  2074  af65 a21000             	ldx #pp
  2075  af68 2068a2             	jsr getptr
  2076  af6b a710               	lda [pp]
  2077  af6d 29ff00             	and #$00ff
  2078  af70 d008               	bne +
  2079  af72 e220               	+A8
  2080  af74 9c001a             	stz PREFIX
  2081  af77 c220               	+A16
  2082  af79 60                 	rts			; (A = 0)
  2083  af7a 2045a4             +	jsr fullpath
  2084  af7d ad441a             	lda PATH		; with its final '/', at most 64
  2085  af80 29ff00             	and #$00ff
  2086  af83 c94000             	cmp #64
  2087  af86 9004               	bcc +
  2088  af88 a94000             	lda #$40
  2089  af8b 60                 	rts
  2090  af8c 20e4a5             +	jsr lookup
  2091  af8f f001               	beq +
  2092  af91 60                 	rts
  2093  af92 a52c               +	lda r_isvol
  2094  af94 d00f               	bne .ok
  2095  af96 adcc1a             	lda ENT
  2096  af99 29f000             	and #$00f0
  2097  af9c c9d000             	cmp #$00d0
  2098  af9f f004               	beq .ok
  2099  afa1 a94b00             	lda #$4b
  2100  afa4 60                 	rts
  2101  afa5 e230               .ok	+AXY8
  2102  afa7 ae441a             	ldx PATH
  2103  afaa bd441a             -	lda PATH,x
  2104  afad 9d001a             	sta PREFIX,x
  2105  afb0 ca                 	dex
  2106  afb1 10f7               	bpl -
  2107  afb3 ae441a             	ldx PATH
  2108  afb6 e8                 	inx
  2109  afb7 a92f               	lda #'/'
  2110  afb9 9d001a             	sta PREFIX,x
  2111  afbc 8e001a             	stx PREFIX
  2112  afbf c230               	+AXY16
  2113  afc1 a90000             	lda #0
  2114  afc4 60                 	rts
  2115                          
  2116                          	!zone c_getprefix
  2117                          c_getprefix			; $C7: +1 data_buffer
  2118  afc5 a00100             	ldy #1
  2119  afc8 a21400             	ldx #ubuf
  2120  afcb 2068a2             	jsr getptr
  2121  afce ad001a             	lda PREFIX
  2122  afd1 29ff00             	and #$00ff
  2123  afd4 85b8               	sta v0
  2124  afd6 e220               	+A8
  2125  afd8 a00000             	ldy #0
  2126  afdb b9001a             -	lda PREFIX,y
  2127  afde 9714               	sta [ubuf],y
  2128  afe0 c4b8               	cpy v0
  2129  afe2 f003               	beq +
  2130  afe4 c8                 	iny
  2131  afe5 80f4               	bra -
  2132  afe7 c220               +	+A16
  2133  afe9 a90000             	lda #0
  2134  afec 60                 	rts
  2135                          
  2136                          ; ---------------------------------------------------------------- open files
  2137                          
  2138                          	!zone getfcb
  2139                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  2140  afed 29ff00             	and #$00ff		; there's no such open file
  2141  aff0 f031               	beq .no
  2142  aff2 c90900             	cmp #9
  2143  aff5 b02c               	bcs .no
  2144  aff7 3a                 	dec
  2145  aff8 0a                 	asl
  2146  aff9 0a                 	asl
  2147  affa 0a                 	asl
  2148  affb 0a                 	asl
  2149  affc 0a                 	asl
  2150  affd aa                 	tax
  2151  affe bd0019             	lda FCBT,x
  2152  b001 29ff00             	and #$00ff
  2153  b004 f01d               	beq .no
  2154  b006 8602               	stx curfcb
  2155  b008 a00000             	ldy #0
  2156  b00b bd0019             -	lda FCBT,x
  2157  b00e 994011             	sta DPB+f,y
  2158  b011 e8                 	inx
  2159  b012 e8                 	inx
  2160  b013 c8                 	iny
  2161  b014 c8                 	iny
  2162  b015 c02000             	cpy #32
  2163  b018 d0f1               	bne -
  2164  b01a a541               	lda f_dev
  2165  b01c 29ff00             	and #$00ff
  2166  b01f 8518               	sta io_dev
  2167  b021 38                 	sec
  2168  b022 60                 	rts
  2169  b023 18                 .no	clc
  2170  b024 60                 	rts
  2171                          
  2172                          	!zone putfcb
  2173                          putfcb				; f back into its slot (curfcb)
  2174  b025 a602               	ldx curfcb
  2175  b027 a00000             	ldy #0
  2176  b02a b94011             -	lda DPB+f,y
  2177  b02d 9d0019             	sta FCBT,x
  2178  b030 e8                 	inx
  2179  b031 e8                 	inx
  2180  b032 c8                 	iny
  2181  b033 c8                 	iny
  2182  b034 c02000             	cpy #32
  2183  b037 d0f1               	bne -
  2184  b039 60                 	rts
  2185                          
  2186                          	!zone reffcb
  2187                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2188  b03a a00100             	ldy #1
  2189  b03d b70c               	lda [parm],y
  2190  b03f 20edaf             	jsr getfcb
  2191  b042 b006               	bcs +
  2192  b044 a94300             	lda #$43
  2193  b047 4c07a2             	jmp throw
  2194  b04a 60                 +	rts
  2195                          
  2196                          	!zone c_open
  2197                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2198  b04b a00100             	ldy #1
  2199  b04e a21000             	ldx #pp
  2200  b051 2068a2             	jsr getptr
  2201  b054 a00400             	ldy #4
  2202  b057 a21400             	ldx #ubuf
  2203  b05a 2068a2             	jsr getptr
  2204  b05d 2045a4             	jsr fullpath
  2205  b060 20e4a5             	jsr lookup
  2206  b063 f001               	beq +
  2207  b065 60                 	rts
  2208  b066 adcc1a             +	lda ENT
  2209  b069 29f000             	and #$00f0
  2210  b06c 4a                 	lsr
  2211  b06d 4a                 	lsr
  2212  b06e 4a                 	lsr
  2213  b06f 4a                 	lsr
  2214  b070 85b8               	sta v0			; st
  2215  b072 a52c               	lda r_isvol
  2216  b074 f00b               	beq +
  2217  b076 a90d00             	lda #$0d		; the volume directory: read like a directory
  2218  b079 85b8               	sta v0
  2219  b07b 6430               	stz r_block
  2220  b07d 6432               	stz r_entno
  2221  b07f 8015               	bra .chk
  2222  b081 a5b8               +	lda v0
  2223  b083 c90100             	cmp #$01
  2224  b086 900a               	bcc .bst
  2225  b088 c90400             	cmp #$04
  2226  b08b 9009               	bcc .chk
  2227  b08d c90d00             	cmp #$0d
  2228  b090 f004               	beq .chk
  2229  b092 a94b00             .bst	lda #$4b
  2230  b095 60                 	rts
  2231  b096 20c4a6             .chk	jsr isopen
  2232  b099 a20000             	ldx #0
  2233  b09c bd0019             -	lda FCBT,x
  2234  b09f 29ff00             	and #$00ff
  2235  b0a2 f00f               	beq .free
  2236  b0a4 8a                 	txa
  2237  b0a5 18                 	clc
  2238  b0a6 692000             	adc #32
  2239  b0a9 aa                 	tax
  2240  b0aa e00001             	cpx #256
  2241  b0ad d0ed               	bne -
  2242  b0af a94200             	lda #$42
  2243  b0b2 60                 	rts
  2244  b0b3 86ba               .free	stx v1
  2245  b0b5 a21e00             	ldx #30
  2246  b0b8 7440               -	stz f,x
  2247  b0ba ca                 	dex
  2248  b0bb ca                 	dex
  2249  b0bc 10fa               	bpl -
  2250  b0be e220               	+A8
  2251  b0c0 a901               	lda #1
  2252  b0c2 8540               	sta f_used
  2253  b0c4 a52a               	lda r_dev
  2254  b0c6 8541               	sta f_dev
  2255  b0c8 a5b8               	lda v0
  2256  b0ca 8542               	sta f_stor
  2257  b0cc adea1a             	lda ENT+$1e
  2258  b0cf 8543               	sta f_acc
  2259  b0d1 a532               	lda r_entno
  2260  b0d3 8547               	sta f_entno
  2261  b0d5 c220               	+A16
  2262  b0d7 a530               	lda r_block
  2263  b0d9 854c               	sta f_dirblk
  2264  b0db a52c               	lda r_isvol
  2265  b0dd f014               	beq .file
  2266  b0df a90200             	lda #2
  2267  b0e2 8548               	sta f_key
  2268  b0e4 a90008             	lda #4*512
  2269  b0e7 854e               	sta f_eof
  2270  b0e9 e220               	+A8
  2271  b0eb a901               	lda #$01		; (read only)
  2272  b0ed 8543               	sta f_acc
  2273  b0ef c220               	+A16
  2274  b0f1 8024               	bra .buf
  2275  b0f3 addd1a             .file	lda ENT+$11
  2276  b0f6 8548               	sta f_key
  2277  b0f8 addf1a             	lda ENT+$13
  2278  b0fb 854a               	sta f_bused
  2279  b0fd ade11a             	lda ENT+$15
  2280  b100 854e               	sta f_eof
  2281  b102 ade31a             	lda ENT+$17
  2282  b105 29ff00             	and #$00ff
  2283  b108 8550               	sta f_eof+2
  2284  b10a a5b8               	lda v0
  2285  b10c c90d00             	cmp #$0d
  2286  b10f d006               	bne .buf
  2287  b111 a9fd00             	lda #$fd		; directories are read only
  2288  b114 203bb1             	jsr dirtyand_acc
  2289  b117 a514               .buf	lda ubuf
  2290  b119 8556               	sta f_iobuf
  2291  b11b a516               	lda ubuf+2
  2292  b11d 8558               	sta f_iobuf+2
  2293  b11f a9ffff             	lda #$ffff
  2294  b122 855a               	sta f_datafb
  2295  b124 a5ba               	lda v1
  2296  b126 8502               	sta curfcb		; (the exit puts f in its slot)
  2297  b128 4a                 	lsr
  2298  b129 4a                 	lsr
  2299  b12a 4a                 	lsr
  2300  b12b 4a                 	lsr
  2301  b12c 4a                 	lsr
  2302  b12d 1a                 	inc
  2303  b12e e220               	+A8
  2304  b130 a00700             	ldy #7
  2305  b133 970c               	sta [parm],y
  2306  b135 c220               	+A16
  2307  b137 a90000             	lda #0
  2308  b13a 60                 	rts
  2309                          	!zone dirtyand_acc
  2310                          dirtyand_acc			; f_acc &= A
  2311  b13b e220               	+A8
  2312  b13d 2543               	and f_acc
  2313  b13f 8543               	sta f_acc
  2314  b141 c220               	+A16
  2315  b143 60                 	rts
  2316                          
  2317                          	!zone c_newline
  2318                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2319  b144 203ab0             	jsr reffcb
  2320  b147 a00200             	ldy #2
  2321  b14a b70c               	lda [parm],y
  2322  b14c 8544               	sta f_nlm		; (and f_nlc)
  2323  b14e a90000             	lda #0
  2324  b151 60                 	rts
  2325                          
  2326                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2327                          	!zone flushfcb
  2328                          flushfcb
  2329  b152 a541               	lda f_dev
  2330  b154 29ff00             	and #$00ff
  2331  b157 8518               	sta io_dev
  2332  b159 a546               	lda f_dirty
  2333  b15b 290100             	and #$0001
  2334  b15e f007               	beq +
  2335  b160 a55c               	lda f_datablk
  2336  b162 f003               	beq +
  2337  b164 2001b2             	jsr wrdata
  2338  b167 a9fe00             +	lda #$fe
  2339  b16a 201aa3             	jsr dirtyand
  2340  b16d a546               	lda f_dirty
  2341  b16f 290200             	and #$0002
  2342  b172 f00a               	beq +
  2343  b174 a55e               	lda f_idxblk
  2344  b176 f006               	beq +
  2345  b178 20efb1             	jsr fbuf_idx
  2346  b17b 20dba3             	jsr wrb
  2347  b17e a9fd00             +	lda #$fd
  2348  b181 201aa3             	jsr dirtyand
  2349  b184 a546               	lda f_dirty
  2350  b186 290400             	and #$0004
  2351  b189 f04f               	beq .ret
  2352  b18b a54c               	lda f_dirblk
  2353  b18d 20eea3             	jsr rd_blk
  2354  b190 a547               	lda f_entno
  2355  b192 29ff00             	and #$00ff
  2356  b195 aa                 	tax
  2357  b196 a90013             	lda #BLK
  2358  b199 2098a2             	jsr setep
  2359  b19c e220               	+A8
  2360  b19e b222               	lda (ep)
  2361  b1a0 290f               	and #$0f
  2362  b1a2 85b0               	sta w6
  2363  b1a4 a542               	lda f_stor
  2364  b1a6 0a                 	asl
  2365  b1a7 0a                 	asl
  2366  b1a8 0a                 	asl
  2367  b1a9 0a                 	asl
  2368  b1aa 05b0               	ora w6
  2369  b1ac 9222               	sta (ep)
  2370  b1ae a01700             	ldy #$17
  2371  b1b1 a550               	lda f_eof+2
  2372  b1b3 9122               	sta (ep),y
  2373  b1b5 c220               	+A16
  2374  b1b7 a548               	lda f_key
  2375  b1b9 a01100             	ldy #$11
  2376  b1bc 9122               	sta (ep),y
  2377  b1be a54a               	lda f_bused
  2378  b1c0 a01300             	ldy #$13
  2379  b1c3 9122               	sta (ep),y
  2380  b1c5 a54e               	lda f_eof
  2381  b1c7 a01500             	ldy #$15
  2382  b1ca 9122               	sta (ep),y
  2383  b1cc 2038a3             	jsr stamp
  2384  b1cf a02100             	ldy #$21
  2385  b1d2 20f0a2             	jsr putwhen
  2386  b1d5 a54c               	lda f_dirblk
  2387  b1d7 20f3a3             	jsr wr_blk
  2388  b1da a9fb00             .ret	lda #$fb
  2389  b1dd 201aa3             	jsr dirtyand
  2390  b1e0 a90000             	lda #0
  2391  b1e3 60                 	rts
  2392                          
  2393                          	!zone fbuf_data
  2394                          fbuf_data			; io: block A of f's device, f's data buffer
  2395  b1e4 851a               	sta io_blk
  2396  b1e6 a556               	lda f_iobuf
  2397  b1e8 851c               	sta io_buf
  2398  b1ea a558               	lda f_iobuf+2
  2399  b1ec 851e               	sta io_buf+2
  2400  b1ee 60                 	rts
  2401                          	!zone fbuf_idx
  2402                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2403  b1ef 851a               	sta io_blk
  2404  b1f1 a556               	lda f_iobuf
  2405  b1f3 18                 	clc
  2406  b1f4 690002             	adc #512
  2407  b1f7 851c               	sta io_buf
  2408  b1f9 a558               	lda f_iobuf+2
  2409  b1fb 690000             	adc #0
  2410  b1fe 851e               	sta io_buf+2
  2411  b200 60                 	rts
  2412                          	!zone wrdata
  2413                          wrdata				; write the data buffer to f_datablk
  2414  b201 a55c               	lda f_datablk
  2415  b203 20e4b1             	jsr fbuf_data
  2416  b206 4cdba3             	jmp wrb
  2417                          
  2418                          	!zone loadidx
  2419                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2420  b209 c55e               	cmp f_idxblk
  2421  b20b d001               	bne +
  2422  b20d 60                 	rts
  2423  b20e 85b0               +	sta w6
  2424  b210 a546               	lda f_dirty
  2425  b212 290200             	and #$0002
  2426  b215 f00a               	beq +
  2427  b217 a55e               	lda f_idxblk
  2428  b219 f006               	beq +
  2429  b21b 20efb1             	jsr fbuf_idx
  2430  b21e 20dba3             	jsr wrb
  2431  b221 a9fd00             +	lda #$fd
  2432  b224 201aa3             	jsr dirtyand
  2433  b227 a5b0               	lda w6
  2434  b229 20efb1             	jsr fbuf_idx
  2435  b22c 20d2a3             	jsr rdb
  2436  b22f a5b0               	lda w6
  2437  b231 855e               	sta f_idxblk
  2438  b233 60                 	rts
  2439                          
  2440                          	!zone fileblock
  2441                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2442  b234 202ea7             	jsr alloc
  2443  b237 e64a               	inc f_bused
  2444  b239 48                 	pha
  2445  b23a a90400             	lda #$04
  2446  b23d 2011a3             	jsr dirtyor
  2447  b240 68                 	pla
  2448  b241 60                 	rts
  2449                          
  2450                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2451                          ; any index blocks, growing the file's storage type) if it isn't there
  2452                          	!zone mapblock
  2453                          mapblock
  2454  b242 64b6               	stz mb
  2455  b244 20fca6             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  2456  b247 a548               	lda f_key
  2457  b249 f041               	beq .bad
  2458  b24b c528               	cmp vb_total
  2459  b24d b03d               	bcs .bad
  2460  b24f a542               	lda f_stor
  2461  b251 29ff00             	and #$00ff
  2462  b254 c90d00             	cmp #$0d
  2463  b257 d039               	bne .nd
  2464  b259 a548               	lda f_key		; a directory: follow the chain
  2465  b25b 85a6               	sta w1
  2466  b25d 20aea5             	jsr dirok
  2467  b260 64aa               	stz w3			; (the previous block)
  2468  b262 a5b2               	lda fb
  2469  b264 85a8               	sta w2
  2470  b266 a5a8               -	lda w2
  2471  b268 f01d               	beq +
  2472  b26a a5a6               	lda w1
  2473  b26c f019               	beq +
  2474  b26e c6a8               	dec w2
  2475  b270 a5a6               	lda w1
  2476  b272 a6aa               	ldx w3
  2477  b274 20cea5             	jsr dirread
  2478  b277 a5a6               	lda w1
  2479  b279 85aa               	sta w3
  2480  b27b ad0213             	lda BLK+2
  2481  b27e 85a6               	sta w1
  2482  b280 f0e4               	beq -
  2483  b282 20aea5             	jsr dirok
  2484  b285 80df               	bra -
  2485  b287 a5a6               +	lda w1
  2486  b289 85b6               	sta mb
  2487  b28b 60                 	rts
  2488  b28c a95a00             .bad	lda #$5a
  2489  b28f 4c07a2             	jmp throw
  2490  b292 a5b2               .nd	lda fb
  2491  b294 c90080             	cmp #128*256
  2492  b297 9006               	bcc +
  2493  b299 a94d00             	lda #$4d
  2494  b29c 4c07a2             	jmp throw
  2495  b29f a542               +	lda f_stor
  2496  b2a1 29ff00             	and #$00ff
  2497  b2a4 c90100             	cmp #$01
  2498  b2a7 d036               	bne .notseed
  2499  b2a9 a5b2               	lda fb
  2500  b2ab d005               	bne +
  2501  b2ad a548               	lda f_key
  2502  b2af 85b6               	sta mb
  2503  b2b1 60                 	rts
  2504  b2b2 a5b4               +	lda alloc_f
  2505  b2b4 d001               	bne +
  2506  b2b6 60                 	rts
  2507  b2b7 2034b2             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2508  b2ba 85aa               	sta w3
  2509  b2bc 2009b2             	jsr loadidx
  2510  b2bf e220               	+A8
  2511  b2c1 a00002             	ldy #512
  2512  b2c4 a548               	lda f_key
  2513  b2c6 9756               	sta [f_iobuf],y
  2514  b2c8 a00003             	ldy #768
  2515  b2cb a549               	lda f_key+1
  2516  b2cd 9756               	sta [f_iobuf],y
  2517  b2cf a902               	lda #$02
  2518  b2d1 8542               	sta f_stor
  2519  b2d3 c220               	+A16
  2520  b2d5 a90200             	lda #$02
  2521  b2d8 2011a3             	jsr dirtyor
  2522  b2db a5aa               	lda w3
  2523  b2dd 8548               	sta f_key
  2524                          .notseed
  2525  b2df a548               	lda f_key
  2526  b2e1 85ac               	sta w4			; ib
  2527  b2e3 a542               	lda f_stor
  2528  b2e5 29ff00             	and #$00ff
  2529  b2e8 c90200             	cmp #$02
  2530  b2eb d036               	bne .tree
  2531  b2ed a5b2               	lda fb
  2532  b2ef c90001             	cmp #256
  2533  b2f2 b003               	bcs +
  2534  b2f4 4c81b3             	jmp .idx
  2535  b2f7 a5b4               +	lda alloc_f
  2536  b2f9 d001               	bne +
  2537  b2fb 60                 	rts
  2538  b2fc 2034b2             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2539  b2ff 85aa               	sta w3
  2540  b301 20f8a3             	jsr rd_blk2
  2541  b304 e220               	+A8
  2542  b306 a548               	lda f_key
  2543  b308 8d0015             	sta BLK2
  2544  b30b a549               	lda f_key+1
  2545  b30d 8d0016             	sta BLK2+256
  2546  b310 c220               	+A16
  2547  b312 a5aa               	lda w3
  2548  b314 2000a4             	jsr wr_blk2
  2549  b317 a5aa               	lda w3
  2550  b319 8548               	sta f_key
  2551  b31b e220               	+A8
  2552  b31d a903               	lda #$03
  2553  b31f 8542               	sta f_stor
  2554  b321 c220               	+A16
  2555  b323 a542               .tree	lda f_stor
  2556  b325 29ff00             	and #$00ff
  2557  b328 c90300             	cmp #$03
  2558  b32b d054               	bne .idx
  2559  b32d a5b2               	lda fb
  2560  b32f eb                 	xba
  2561  b330 29ff00             	and #$00ff
  2562  b333 85ae               	sta w5			; mi
  2563  b335 a548               	lda f_key
  2564  b337 20f8a3             	jsr rd_blk2
  2565  b33a a6ae               	ldx w5
  2566  b33c bd0015             	lda BLK2,x
  2567  b33f 29ff00             	and #$00ff
  2568  b342 85ac               	sta w4
  2569  b344 bd0016             	lda BLK2+256,x
  2570  b347 29ff00             	and #$00ff
  2571  b34a eb                 	xba
  2572  b34b 05ac               	ora w4
  2573  b34d 85ac               	sta w4
  2574  b34f c528               	cmp vb_total
  2575  b351 b009               	bcs .bad3
  2576  b353 a5ac               	lda w4
  2577  b355 d02a               	bne .idx
  2578  b357 a5b4               	lda alloc_f
  2579  b359 d007               	bne +
  2580  b35b 60                 	rts
  2581  b35c a95a00             .bad3	lda #$5a
  2582  b35f 4c07a2             	jmp throw
  2583  b362 2034b2             +	jsr fileblock
  2584  b365 85ac               	sta w4
  2585  b367 a548               	lda f_key
  2586  b369 20f8a3             	jsr rd_blk2
  2587  b36c a6ae               	ldx w5
  2588  b36e e220               	+A8
  2589  b370 a5ac               	lda w4
  2590  b372 9d0015             	sta BLK2,x
  2591  b375 a5ad               	lda w4+1
  2592  b377 9d0016             	sta BLK2+256,x
  2593  b37a c220               	+A16
  2594  b37c a548               	lda f_key
  2595  b37e 2000a4             	jsr wr_blk2
  2596  b381 a5ac               .idx	lda w4
  2597  b383 2009b2             	jsr loadidx
  2598  b386 a5b2               	lda fb
  2599  b388 29ff00             	and #$00ff
  2600  b38b 18                 	clc
  2601  b38c 690002             	adc #512
  2602  b38f a8                 	tay
  2603  b390 b756               	lda [f_iobuf],y
  2604  b392 29ff00             	and #$00ff
  2605  b395 85b6               	sta mb
  2606  b397 98                 	tya
  2607  b398 18                 	clc
  2608  b399 690001             	adc #256
  2609  b39c a8                 	tay
  2610  b39d b756               	lda [f_iobuf],y
  2611  b39f 29ff00             	and #$00ff
  2612  b3a2 eb                 	xba
  2613  b3a3 05b6               	ora mb
  2614  b3a5 85b6               	sta mb
  2615  b3a7 c528               	cmp vb_total
  2616  b3a9 b034               	bcs .bad2
  2617  b3ab a5b6               	lda mb
  2618  b3ad d02f               	bne .ret
  2619  b3af a5b4               	lda alloc_f
  2620  b3b1 f02b               	beq .ret
  2621  b3b3 2034b2             	jsr fileblock
  2622  b3b6 85b6               	sta mb
  2623  b3b8 a5b2               	lda fb
  2624  b3ba 29ff00             	and #$00ff
  2625  b3bd 18                 	clc
  2626  b3be 690002             	adc #512
  2627  b3c1 a8                 	tay
  2628  b3c2 e220               	+A8
  2629  b3c4 a5b6               	lda mb
  2630  b3c6 9756               	sta [f_iobuf],y
  2631  b3c8 c220               	+A16
  2632  b3ca 98                 	tya
  2633  b3cb 18                 	clc
  2634  b3cc 690001             	adc #256
  2635  b3cf a8                 	tay
  2636  b3d0 e220               	+A8
  2637  b3d2 a5b7               	lda mb+1
  2638  b3d4 9756               	sta [f_iobuf],y
  2639  b3d6 c220               	+A16
  2640  b3d8 a90200             	lda #$02
  2641  b3db 2011a3             	jsr dirtyor
  2642  b3de 60                 .ret	rts
  2643  b3df a95a00             .bad2	lda #$5a
  2644  b3e2 4c07a2             	jmp throw
  2645                          
  2646                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2647                          	!zone loaddata
  2648                          loaddata
  2649  b3e5 a55a               	lda f_datafb
  2650  b3e7 c5b2               	cmp fb
  2651  b3e9 d009               	bne .diff
  2652  b3eb a55c               	lda f_datablk
  2653  b3ed d004               	bne .ret
  2654  b3ef a5b4               	lda alloc_f
  2655  b3f1 d015               	bne .map
  2656  b3f3 60                 .ret	rts
  2657  b3f4 a546               .diff	lda f_dirty
  2658  b3f6 290100             	and #$0001
  2659  b3f9 f007               	beq +
  2660  b3fb a55c               	lda f_datablk
  2661  b3fd f003               	beq +
  2662  b3ff 2001b2             	jsr wrdata
  2663  b402 a9fe00             +	lda #$fe
  2664  b405 201aa3             	jsr dirtyand
  2665  b408 2042b2             .map	jsr mapblock
  2666  b40b a55a               	lda f_datafb
  2667  b40d c5b2               	cmp fb
  2668  b40f f018               	beq .set
  2669  b411 a5b6               	lda mb
  2670  b413 f008               	beq .zero
  2671  b415 20e4b1             	jsr fbuf_data
  2672  b418 20d2a3             	jsr rdb
  2673  b41b 800c               	bra .set
  2674  b41d a0fe01             .zero	ldy #510
  2675  b420 a90000             	lda #0
  2676  b423 9756               -	sta [f_iobuf],y
  2677  b425 88                 	dey
  2678  b426 88                 	dey
  2679  b427 10fa               	bpl -
  2680  b429 a5b2               .set	lda fb
  2681  b42b 855a               	sta f_datafb
  2682  b42d a5b6               	lda mb
  2683  b42f 855c               	sta f_datablk
  2684  b431 60                 	rts
  2685                          
  2686                          	!zone markgeeof
  2687                          markgeeof			; carry set if f_mark >= f_eof
  2688  b432 a554               	lda f_mark+2
  2689  b434 c550               	cmp f_eof+2
  2690  b436 d004               	bne +
  2691  b438 a552               	lda f_mark
  2692  b43a c54e               	cmp f_eof
  2693  b43c 60                 +	rts
  2694                          
  2695                          	!zone c_read
  2696                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2697  b43d a90000             	lda #0			; +7 trans_count (r)
  2698  b440 a00700             	ldy #7
  2699  b443 970c               	sta [parm],y
  2700  b445 203ab0             	jsr reffcb
  2701  b448 a00200             	ldy #2
  2702  b44b a21400             	ldx #ubuf
  2703  b44e 2068a2             	jsr getptr
  2704  b451 a00500             	ldy #5
  2705  b454 b70c               	lda [parm],y
  2706  b456 85cc               	sta count
  2707  b458 64ca               	stz trans
  2708  b45a a543               	lda f_acc
  2709  b45c 290100             	and #$0001
  2710  b45f d004               	bne +
  2711  b461 a94e00             	lda #$4e
  2712  b464 60                 	rts
  2713  b465 2032b4             +	jsr markgeeof
  2714  b468 9008               	bcc +
  2715  b46a a5cc               	lda count
  2716  b46c f003               	beq ++
  2717  b46e a94c00             	lda #$4c
  2718  b471 60                 ++	rts
  2719  b472 a984b4             +	lda #readloop
  2720  b475 8520               	sta tryvec
  2721  b477 2010a2             	jsr trycall
  2722                          	!zone transout
  2723                          transout			; (A = the error) the transfer count into the table
  2724  b47a 48                 	pha
  2725  b47b a5ca               	lda trans
  2726  b47d a00700             	ldy #7
  2727  b480 970c               	sta [parm],y
  2728  b482 68                 	pla
  2729  b483 60                 	rts
  2730                          	!zone readloop
  2731                          readloop
  2732  b484 a5ca               	lda trans
  2733  b486 c5cc               	cmp count
  2734  b488 b03c               	bcs .done
  2735  b48a 2032b4             	jsr markgeeof
  2736  b48d b037               	bcs .done
  2737  b48f a553               	lda f_mark+1
  2738  b491 4a                 	lsr
  2739  b492 85b2               	sta fb
  2740  b494 64b4               	stz alloc_f
  2741  b496 20e5b3             	jsr loaddata
  2742  b499 a552               	lda f_mark
  2743  b49b 29ff01             	and #$01ff
  2744  b49e a8                 	tay
  2745  b49f e220               	+A8
  2746  b4a1 b756               	lda [f_iobuf],y
  2747  b4a3 a4ca               	ldy trans
  2748  b4a5 9714               	sta [ubuf],y
  2749  b4a7 85ce               	sta ch
  2750  b4a9 c220               	+A16
  2751  b4ab e6ca               	inc trans
  2752  b4ad e652               	inc f_mark
  2753  b4af d002               	bne +
  2754  b4b1 e654               	inc f_mark+2
  2755  b4b3 a544               +	lda f_nlm
  2756  b4b5 29ff00             	and #$00ff
  2757  b4b8 f0ca               	beq readloop
  2758  b4ba e220               	+A8
  2759  b4bc a5ce               	lda ch
  2760  b4be 2544               	and f_nlm
  2761  b4c0 c545               	cmp f_nlc
  2762  b4c2 c220               	+A16
  2763  b4c4 d0be               	bne readloop
  2764  b4c6 a90000             .done	lda #0
  2765  b4c9 60                 	rts
  2766                          
  2767                          	!zone c_write
  2768                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2769  b4ca a90000             	lda #0			; +7 trans_count (r)
  2770  b4cd a00700             	ldy #7
  2771  b4d0 970c               	sta [parm],y
  2772  b4d2 203ab0             	jsr reffcb
  2773  b4d5 a00200             	ldy #2
  2774  b4d8 a21400             	ldx #ubuf
  2775  b4db 2068a2             	jsr getptr
  2776  b4de a00500             	ldy #5
  2777  b4e1 b70c               	lda [parm],y
  2778  b4e3 85cc               	sta count
  2779  b4e5 64ca               	stz trans
  2780  b4e7 a543               	lda f_acc
  2781  b4e9 290200             	and #$0002
  2782  b4ec d004               	bne +
  2783  b4ee a94e00             	lda #$4e
  2784  b4f1 60                 	rts
  2785  b4f2 a9fdb4             +	lda #writeloop
  2786  b4f5 8520               	sta tryvec
  2787  b4f7 2010a2             	jsr trycall
  2788  b4fa 4c7ab4             	jmp transout
  2789                          	!zone writeloop
  2790                          writeloop
  2791  b4fd a5ca               	lda trans
  2792  b4ff c5cc               	cmp count
  2793  b501 b061               	bcs .done
  2794  b503 a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2795  b505 c9ff00             	cmp #$00ff
  2796  b508 d00b               	bne +
  2797  b50a a552               	lda f_mark
  2798  b50c c9ffff             	cmp #$ffff
  2799  b50f d004               	bne +
  2800  b511 a94d00             	lda #$4d
  2801  b514 60                 	rts
  2802  b515 a553               +	lda f_mark+1
  2803  b517 4a                 	lsr
  2804  b518 85b2               	sta fb
  2805  b51a a90100             	lda #1
  2806  b51d 85b4               	sta alloc_f
  2807  b51f 20e5b3             	jsr loaddata
  2808  b522 a4ca               	ldy trans
  2809  b524 e220               	+A8
  2810  b526 b714               	lda [ubuf],y
  2811  b528 85ce               	sta ch
  2812  b52a c220               	+A16
  2813  b52c a552               	lda f_mark
  2814  b52e 29ff01             	and #$01ff
  2815  b531 a8                 	tay
  2816  b532 e220               	+A8
  2817  b534 a5ce               	lda ch
  2818  b536 9756               	sta [f_iobuf],y
  2819  b538 c220               	+A16
  2820  b53a a90100             	lda #$01
  2821  b53d 2011a3             	jsr dirtyor
  2822  b540 e6ca               	inc trans
  2823  b542 e652               	inc f_mark
  2824  b544 d002               	bne +
  2825  b546 e654               	inc f_mark+2
  2826  b548 a550               +	lda f_eof+2		; past the end: the end moves
  2827  b54a c554               	cmp f_mark+2
  2828  b54c d004               	bne +
  2829  b54e a54e               	lda f_eof
  2830  b550 c552               	cmp f_mark
  2831  b552 b0a9               +	bcs writeloop
  2832  b554 a552               	lda f_mark
  2833  b556 854e               	sta f_eof
  2834  b558 a554               	lda f_mark+2
  2835  b55a 8550               	sta f_eof+2
  2836  b55c a90400             	lda #$04
  2837  b55f 2011a3             	jsr dirtyor
  2838  b562 8099               	bra writeloop
  2839  b564 a5cc               .done	lda count
  2840  b566 f006               	beq +
  2841  b568 a90400             	lda #$04		; (the modification date)
  2842  b56b 2011a3             	jsr dirtyor
  2843  b56e a90000             +	lda #0
  2844  b571 60                 	rts
  2845                          
  2846                          	!zone c_flush
  2847                          c_flush				; $CD: +1 ref_num (0 = all)
  2848  b572 a00100             	ldy #1
  2849  b575 b70c               	lda [parm],y
  2850  b577 29ff00             	and #$00ff
  2851  b57a d032               	bne .one
  2852  b57c a20000             	ldx #0
  2853  b57f 86c2               .all	stx v5
  2854  b581 bd0019             	lda FCBT,x
  2855  b584 29ff00             	and #$00ff
  2856  b587 f015               	beq .next
  2857  b589 8a                 	txa
  2858  b58a 4a                 	lsr
  2859  b58b 4a                 	lsr
  2860  b58c 4a                 	lsr
  2861  b58d 4a                 	lsr
  2862  b58e 4a                 	lsr
  2863  b58f 1a                 	inc
  2864  b590 20edaf             	jsr getfcb
  2865  b593 2052b1             	jsr flushfcb
  2866  b596 2025b0             	jsr putfcb
  2867  b599 a9ffff             	lda #$ffff
  2868  b59c 8502               	sta curfcb
  2869  b59e a5c2               .next	lda v5
  2870  b5a0 18                 	clc
  2871  b5a1 692000             	adc #32
  2872  b5a4 aa                 	tax
  2873  b5a5 e00001             	cpx #256
  2874  b5a8 d0d5               	bne .all
  2875  b5aa a90000             	lda #0
  2876  b5ad 60                 	rts
  2877  b5ae 20edaf             .one	jsr getfcb
  2878  b5b1 b004               	bcs +
  2879  b5b3 a94300             	lda #$43
  2880  b5b6 60                 	rts
  2881  b5b7 4c52b1             +	jmp flushfcb
  2882                          
  2883                          	!zone c_close
  2884                          c_close				; $CC: +1 ref_num (0 = all)
  2885  b5ba a00100             	ldy #1
  2886  b5bd b70c               	lda [parm],y
  2887  b5bf 29ff00             	and #$00ff
  2888  b5c2 d044               	bne .one
  2889  b5c4 64c4               	stz v6			; err
  2890  b5c6 a20000             	ldx #0
  2891  b5c9 86c2               .all	stx v5
  2892  b5cb bd0019             	lda FCBT,x
  2893  b5ce 29ff00             	and #$00ff
  2894  b5d1 f026               	beq .next
  2895  b5d3 8a                 	txa
  2896  b5d4 4a                 	lsr
  2897  b5d5 4a                 	lsr
  2898  b5d6 4a                 	lsr
  2899  b5d7 4a                 	lsr
  2900  b5d8 4a                 	lsr
  2901  b5d9 1a                 	inc
  2902  b5da 20edaf             	jsr getfcb
  2903  b5dd a952b1             	lda #flushfcb
  2904  b5e0 8520               	sta tryvec
  2905  b5e2 2010a2             	jsr trycall
  2906  b5e5 a6c4               	ldx v6
  2907  b5e7 d002               	bne +
  2908  b5e9 85c4               	sta v6
  2909  b5eb e220               +	+A8
  2910  b5ed 6440               	stz f_used
  2911  b5ef c220               	+A16
  2912  b5f1 2025b0             	jsr putfcb
  2913  b5f4 a9ffff             	lda #$ffff
  2914  b5f7 8502               	sta curfcb
  2915  b5f9 a5c2               .next	lda v5
  2916  b5fb 18                 	clc
  2917  b5fc 692000             	adc #32
  2918  b5ff aa                 	tax
  2919  b600 e00001             	cpx #256
  2920  b603 d0c4               	bne .all
  2921  b605 a5c4               	lda v6
  2922  b607 60                 	rts
  2923  b608 20edaf             .one	jsr getfcb
  2924  b60b b004               	bcs +
  2925  b60d a94300             	lda #$43
  2926  b610 60                 	rts
  2927  b611 e220               +	+A8
  2928  b613 6440               	stz f_used		; (closed even if the flush fails)
  2929  b615 c220               	+A16
  2930  b617 4c52b1             	jmp flushfcb
  2931                          
  2932                          	!zone c_setmark
  2933                          c_setmark			; $CE: +1 ref_num, +2 position
  2934  b61a 203ab0             	jsr reffcb
  2935  b61d 203cb6             	jsr parm24
  2936  b620 a550               	lda f_eof+2
  2937  b622 c5c8               	cmp v8
  2938  b624 d004               	bne +
  2939  b626 a54e               	lda f_eof
  2940  b628 c5c6               	cmp v7
  2941  b62a b004               +	bcs +
  2942  b62c a94d00             	lda #$4d
  2943  b62f 60                 	rts
  2944  b630 a5c6               +	lda v7
  2945  b632 8552               	sta f_mark
  2946  b634 a5c8               	lda v8
  2947  b636 8554               	sta f_mark+2
  2948  b638 a90000             	lda #0
  2949  b63b 60                 	rts
  2950                          
  2951                          	!zone parm24
  2952                          parm24				; v8:v7 = the 3 byte value at +2
  2953  b63c a00200             	ldy #2
  2954  b63f b70c               	lda [parm],y
  2955  b641 85c6               	sta v7
  2956  b643 a00400             	ldy #4
  2957  b646 b70c               	lda [parm],y
  2958  b648 29ff00             	and #$00ff
  2959  b64b 85c8               	sta v8
  2960  b64d 60                 	rts
  2961                          
  2962                          	!zone out24
  2963                          out24				; the 3 byte value v8:v7 to +2
  2964  b64e a5c6               	lda v7
  2965  b650 a00200             	ldy #2
  2966  b653 970c               	sta [parm],y
  2967  b655 e220               	+A8
  2968  b657 a5c8               	lda v8
  2969  b659 a00400             	ldy #4
  2970  b65c 970c               	sta [parm],y
  2971  b65e c220               	+A16
  2972  b660 a90000             	lda #0
  2973  b663 60                 	rts
  2974                          
  2975                          	!zone c_getmark
  2976                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2977  b664 203ab0             	jsr reffcb
  2978  b667 a552               	lda f_mark
  2979  b669 85c6               	sta v7
  2980  b66b a554               	lda f_mark+2
  2981  b66d 85c8               	sta v8
  2982  b66f 80dd               	bra out24
  2983                          
  2984                          	!zone c_geteof
  2985                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2986  b671 203ab0             	jsr reffcb
  2987  b674 a54e               	lda f_eof
  2988  b676 85c6               	sta v7
  2989  b678 a550               	lda f_eof+2
  2990  b67a 85c8               	sta v8
  2991  b67c 80d0               	bra out24
  2992                          
  2993                          	!zone c_seteof
  2994                          c_seteof			; $D0: +1 ref_num, +2 eof
  2995  b67e 203ab0             	jsr reffcb
  2996  b681 a543               	lda f_acc
  2997  b683 290200             	and #$0002
  2998  b686 d004               	bne +
  2999  b688 a94e00             	lda #$4e
  3000  b68b 60                 	rts
  3001  b68c 203cb6             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  3002  b68f a5c8               	lda v8
  3003  b691 c550               	cmp f_eof+2
  3004  b693 d004               	bne +
  3005  b695 a5c6               	lda v7
  3006  b697 c54e               	cmp f_eof
  3007  b699 9003               +	bcc +
  3008  b69b 4c1cb7             	jmp .set
  3009  b69e 2052b1             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  3010  b6a1 a5c6               	lda v7			; always stays)
  3011  b6a3 18                 	clc
  3012  b6a4 69ff01             	adc #511
  3013  b6a7 85d0               	sta dv0
  3014  b6a9 a5c8               	lda v8
  3015  b6ab 690000             	adc #0
  3016  b6ae 85d2               	sta dv1
  3017  b6b0 2023a3             	jsr div512
  3018  b6b3 d003               	bne +
  3019  b6b5 a90100             	lda #1
  3020  b6b8 85b8               +	sta v0			; keep
  3021  b6ba a54e               	lda f_eof
  3022  b6bc 18                 	clc
  3023  b6bd 69ff01             	adc #511
  3024  b6c0 85d0               	sta dv0
  3025  b6c2 a550               	lda f_eof+2
  3026  b6c4 690000             	adc #0
  3027  b6c7 85d2               	sta dv1
  3028  b6c9 2023a3             	jsr div512
  3029  b6cc 85ba               	sta v1			; have
  3030  b6ce a5b8               	lda v0
  3031  b6d0 85bc               	sta v2			; fb
  3032  b6d2 a5bc               .l	lda v2
  3033  b6d4 c5ba               	cmp v1
  3034  b6d6 b03a               	bcs .done
  3035  b6d8 85b2               	sta fb
  3036  b6da 64b4               	stz alloc_f
  3037  b6dc 2042b2             	jsr mapblock
  3038  b6df a5b6               	lda mb
  3039  b6e1 f02b               	beq .next
  3040  b6e3 20bea7             	jsr release
  3041  b6e6 a5bc               	lda v2
  3042  b6e8 29ff00             	and #$00ff
  3043  b6eb 18                 	clc
  3044  b6ec 690002             	adc #512
  3045  b6ef a8                 	tay
  3046  b6f0 e220               	+A8
  3047  b6f2 a900               	lda #0
  3048  b6f4 9756               	sta [f_iobuf],y
  3049  b6f6 c220               	+A16
  3050  b6f8 98                 	tya
  3051  b6f9 18                 	clc
  3052  b6fa 690001             	adc #256
  3053  b6fd a8                 	tay
  3054  b6fe e220               	+A8
  3055  b700 a900               	lda #0
  3056  b702 9756               	sta [f_iobuf],y
  3057  b704 c220               	+A16
  3058  b706 a90200             	lda #$02
  3059  b709 2011a3             	jsr dirtyor
  3060  b70c c64a               	dec f_bused
  3061  b70e e6bc               .next	inc v2
  3062  b710 80c0               	bra .l
  3063  b712 2052b1             .done	jsr flushfcb
  3064  b715 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  3065  b718 855a               	sta f_datafb
  3066  b71a 645c               	stz f_datablk
  3067  b71c a5c6               .set	lda v7
  3068  b71e 854e               	sta f_eof
  3069  b720 a5c8               	lda v8
  3070  b722 8550               	sta f_eof+2
  3071  b724 a554               	lda f_mark+2		; mark > eof: mark = eof
  3072  b726 c5c8               	cmp v8
  3073  b728 d004               	bne +
  3074  b72a a552               	lda f_mark
  3075  b72c c5c6               	cmp v7
  3076  b72e f00a               +	beq +
  3077  b730 9008               	bcc +
  3078  b732 a5c6               	lda v7
  3079  b734 8552               	sta f_mark
  3080  b736 a5c8               	lda v8
  3081  b738 8554               	sta f_mark+2
  3082  b73a a90400             +	lda #$04
  3083  b73d 2011a3             	jsr dirtyor
  3084  b740 a90000             	lda #0
  3085  b743 60                 	rts
  3086                          
  3087                          	!zone c_setbuf
  3088                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  3089  b744 203ab0             	jsr reffcb
  3090  b747 a00200             	ldy #2
  3091  b74a a21400             	ldx #ubuf
  3092  b74d 2068a2             	jsr getptr
  3093  b750 a00000             	ldy #0
  3094  b753 b756               -	lda [f_iobuf],y
  3095  b755 9714               	sta [ubuf],y
  3096  b757 c8                 	iny
  3097  b758 c8                 	iny
  3098  b759 c00004             	cpy #1024
  3099  b75c d0f5               	bne -
  3100  b75e a514               	lda ubuf
  3101  b760 8556               	sta f_iobuf
  3102  b762 a516               	lda ubuf+2
  3103  b764 8558               	sta f_iobuf+2
  3104  b766 a90000             	lda #0
  3105  b769 60                 	rts
  3106                          
  3107                          	!zone c_getbuf
  3108                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  3109  b76a 203ab0             	jsr reffcb
  3110  b76d a556               	lda f_iobuf
  3111  b76f 85c6               	sta v7
  3112  b771 a558               	lda f_iobuf+2
  3113  b773 85c8               	sta v8
  3114  b775 4c4eb6             	jmp out24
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
  3210  b778 08                 	php
  3211  b779 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  3212  b77b da                 	phx
  3213  b77c 5a                 	phy
  3214  b77d 0b                 	phd
  3215  b77e 8b                 	phb
  3216  b77f a90012             	lda #FIDP
  3217  b782 5b                 	tcd
  3218  b783 f40000             	pea $0000
  3219  b786 ab                 	plb
  3220  b787 ab                 	plb
  3221  b788 a9ecc72003c7       	+PUTS fibanner
  3222  b78e a903c82003c7       .cmd	+PUTS fiprompt
  3223  b794 209ec7             	jsr figetline
  3224  b797 e220               	+A8			; the command: its first letter, then the argument (anything
  3225  b799 a20000             	ldx #0			; after the first space)
  3226  b79c bd001c             -	lda FI_LINE,x
  3227  b79f c920               	cmp #' '
  3228  b7a1 d003               	bne +
  3229  b7a3 e8                 	inx
  3230  b7a4 80f6               	bra -
  3231  b7a6 c961               +	cmp #'a'
  3232  b7a8 9006               	bcc +
  3233  b7aa c97b               	cmp #'z'+1
  3234  b7ac b002               	bcs +
  3235  b7ae e91f               	sbc #$1f
  3236  b7b0 8532               +	sta ficmd
  3237  b7b2 6433               	stz ficmd+1
  3238  b7b4 48                 	pha
  3239  b7b5 bd011c             	lda FI_LINE+1,x		; the second letter: only O matters (o and O, and nothing
  3240  b7b8 29df               	and #$df		; else, AND $DF to O)
  3241  b7ba 8534               	sta ficmd2
  3242  b7bc 6435               	stz ficmd2+1
  3243  b7be 68                 	pla
  3244  b7bf c900               	cmp #0
  3245  b7c1 f016               	beq .arg
  3246  b7c3 bd001c             -	lda FI_LINE,x
  3247  b7c6 f011               	beq .arg
  3248  b7c8 c920               	cmp #' '
  3249  b7ca f003               	beq +
  3250  b7cc e8                 	inx
  3251  b7cd 80f4               	bra -
  3252                          +
  3253  b7cf bd001c             -	lda FI_LINE,x
  3254  b7d2 c920               	cmp #' '
  3255  b7d4 d003               	bne .arg
  3256  b7d6 e8                 	inx
  3257  b7d7 80f6               	bra -
  3258  b7d9 a00000             .arg	ldy #0
  3259  b7dc bd001c             -	lda FI_LINE,x
  3260  b7df f007               	beq +
  3261  b7e1 c8                 	iny
  3262  b7e2 99001d             	sta FI_ARG,y
  3263  b7e5 e8                 	inx
  3264  b7e6 80f4               	bra -
  3265                          +
  3266  b7e8 c00000             -	cpy #0			; (trailing spaces off)
  3267  b7eb f00a               	beq +
  3268  b7ed b9001d             	lda FI_ARG,y
  3269  b7f0 c920               	cmp #' '
  3270  b7f2 d003               	bne +
  3271  b7f4 88                 	dey
  3272  b7f5 80f1               	bra -
  3273  b7f7 98                 +	tya
  3274  b7f8 8d001d             	sta FI_ARG
  3275  b7fb c220               	+A16
  3276  b7fd a532               	lda ficmd
  3277  b7ff f08d               	beq .cmd
  3278  b801 c94f00             	cmp #'O'
  3279  b804 d006               	bne +
  3280  b806 20abb8             	jsr fionline
  3281  b809 4c8eb7             	jmp .cmd
  3282  b80c c95000             +	cmp #'P'
  3283  b80f d006               	bne +
  3284  b811 2054b9             	jsr fiprefix
  3285  b814 4c8eb7             	jmp .cmd
  3286  b817 c94300             +	cmp #'C'
  3287  b81a d013               	bne ++
  3288  b81c a634               	ldx ficmd2		; CO...: COPY; C, CA...: catalog
  3289  b81e e04f00             	cpx #'O'
  3290  b821 d006               	bne +
  3291  b823 207bba             	jsr ficopycmd
  3292  b826 4c8eb7             	jmp .cmd
  3293  b829 20c0b9             +	jsr ficcmd
  3294  b82c 4c8eb7             	jmp .cmd
  3295  b82f c94400             ++	cmp #'D'
  3296  b832 d006               	bne +
  3297  b834 20f7ba             	jsr fidelete
  3298  b837 4c8eb7             	jmp .cmd
  3299  b83a c95200             +	cmp #'R'
  3300  b83d d006               	bne +
  3301  b83f 2054ba             	jsr firename
  3302  b842 4c8eb7             	jmp .cmd
  3303  b845 c95300             +	cmp #'S'
  3304  b848 d006               	bne +
  3305  b84a 2085ba             	jsr fisavecmd
  3306  b84d 4c8eb7             	jmp .cmd
  3307  b850 c94c00             +	cmp #'L'
  3308  b853 d006               	bne +
  3309  b855 20cbba             	jsr filoadcmd
  3310  b858 4c8eb7             	jmp .cmd
  3311  b85b c95400             +	cmp #'T'
  3312  b85e d013               	bne ++
  3313  b860 a634               	ldx ficmd2		; TY...: TYPE (show a file); T: set its type
  3314  b862 e05900             	cpx #'Y'
  3315  b865 d006               	bne +
  3316  b867 200ec1             	jsr fityshow
  3317  b86a 4c8eb7             	jmp .cmd
  3318  b86d 20a3ba             +	jsr fitypecmd
  3319  b870 4c8eb7             	jmp .cmd
  3320  b873 c94800             ++	cmp #'H'
  3321  b876 d006               	bne +
  3322  b878 2013c1             	jsr fihexcmd
  3323  b87b 4c8eb7             	jmp .cmd
  3324  b87e c94d00             +	cmp #'M'
  3325  b881 d006               	bne +
  3326  b883 201eba             	jsr fimkdir
  3327  b886 4c8eb7             	jmp .cmd
  3328  b889 c93f00             +	cmp #'?'
  3329  b88c d009               	bne +
  3330  b88e a90ac82003c7       	+PUTS fihelp
  3331  b894 4c8eb7             	jmp .cmd
  3332  b897 c95100             +	cmp #'Q'
  3333  b89a f009               	beq .quit
  3334  b89c a9faca2003c7       	+PUTS fiunknown
  3335  b8a2 4c8eb7             	jmp .cmd
  3336  b8a5 ab                 .quit	plb
  3337  b8a6 2b                 	pld
  3338  b8a7 7a                 	ply
  3339  b8a8 fa                 	plx
  3340  b8a9 28                 	plp
  3341  b8aa 6b                 	rtl
  3342                          
  3343                          	!zone fionline
  3344                          fionline			; O: the volumes online
  3345  b8ab a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
  3346  b8ae a90000             	lda #0			; device 0 with an error starts with one too)
  3347  b8b1 9f00a017           -	sta FI_IOBUF,x
  3348  b8b5 ca                 	dex
  3349  b8b6 ca                 	dex
  3350  b8b7 10f8               	bpl -
  3351  b8b9 e220               	+A8
  3352  b8bb a902               	lda #2
  3353  b8bd 8d501c             	sta FI_PARM
  3354  b8c0 9c511c             	stz FI_PARM+1
  3355  b8c3 c220               	+A16
  3356  b8c5 a900a0             	lda #FI_IOBUF & $ffff
  3357  b8c8 8d521c             	sta FI_PARM+2
  3358  b8cb a91700             	lda #FI_IOBUF >> 16
  3359  b8ce 8d541c             	sta FI_PARM+4
  3360  b8d1 2200a11dc5501c00   	+MLI $c5
  3361  b8d9 9003               	bcc +
  3362  b8db 4cdab9             	jmp fierror
  3363  b8de a20000             +	ldx #0
  3364  b8e1 a91000             	lda #16
  3365  b8e4 852a               	sta fit1
  3366  b8e6 bf00a017           .rec	lda FI_IOBUF,x
  3367  b8ea 29ff00             	and #$00ff
  3368  b8ed d00a               	bne +
  3369  b8ef bf01a017           	lda FI_IOBUF+1,x
  3370  b8f3 29ff00             	and #$00ff
  3371  b8f6 d001               	bne +
  3372  b8f8 60                 	rts
  3373  b8f9 8628               +	stx fit0
  3374  b8fb bf00a017           	lda FI_IOBUF,x
  3375  b8ff 4a                 	lsr
  3376  b900 4a                 	lsr
  3377  b901 4a                 	lsr
  3378  b902 4a                 	lsr
  3379  b903 2024c7             	jsr fihexdig
  3380  b906 a92000             	lda #' '
  3381  b909 20e0c6             	jsr fiputc
  3382  b90c 20e0c6             	jsr fiputc
  3383  b90f a628               	ldx fit0
  3384  b911 bf00a017           	lda FI_IOBUF,x
  3385  b915 290f00             	and #$000f
  3386  b918 f016               	beq .err
  3387  b91a 852c               	sta fit2
  3388  b91c a92f00             	lda #'/'
  3389  b91f 20e0c6             	jsr fiputc
  3390  b922 e8                 -	inx
  3391  b923 bf00a017           	lda FI_IOBUF,x
  3392  b927 20e0c6             	jsr fiputc
  3393  b92a c62c               	dec fit2
  3394  b92c d0f4               	bne -
  3395  b92e 8015               	bra .nl
  3396  b930 a922cb2003c7       .err	+PUTS fierrpar
  3397  b936 a628               	ldx fit0
  3398  b938 bf01a017           	lda FI_IOBUF+1,x
  3399  b93c 201bc7             	jsr fihex8
  3400  b93f a92900             	lda #')'
  3401  b942 20e0c6             	jsr fiputc
  3402  b945 20edc6             .nl	jsr ficr
  3403  b948 a528               	lda fit0
  3404  b94a 18                 	clc
  3405  b94b 691000             	adc #16
  3406  b94e aa                 	tax
  3407  b94f c62a               	dec fit1
  3408  b951 d093               	bne .rec
  3409  b953 60                 	rts
  3410                          
  3411                          	!zone fiprefix
  3412                          fiprefix			; P [path]: set the prefix, or show it
  3413  b954 ad001d             	lda FI_ARG
  3414  b957 29ff00             	and #$00ff
  3415  b95a d028               	bne .set
  3416  b95c a9b41c             	lda #FI_FULL
  3417  b95f 2090b9             	jsr figetpfx
  3418  b962 adb41c             	lda FI_FULL
  3419  b965 29ff00             	and #$00ff
  3420  b968 d007               	bne +
  3421  b96a a917cb2003c7       	+PUTS finopfx
  3422  b970 60                 	rts
  3423  b971 8528               +	sta fit0
  3424  b973 a20000             	ldx #0
  3425  b976 bdb51c             -	lda FI_FULL+1,x
  3426  b979 20e0c6             	jsr fiputc
  3427  b97c e8                 	inx
  3428  b97d e428               	cpx fit0
  3429  b97f d0f5               	bne -
  3430  b981 4cedc6             	jmp ficr
  3431  b984 a9001d             .set	lda #FI_ARG
  3432  b987 20a8b9             	jsr fisetpfx
  3433  b98a 9003               	bcc +
  3434  b98c 4cdab9             	jmp fierror
  3435  b98f 60                 +	rts
  3436                          
  3437                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
  3438  b990 8d511c             	sta FI_PARM+1
  3439  b993 9c531c             	stz FI_PARM+3
  3440  b996 e220               	+A8
  3441  b998 a901               	lda #1
  3442  b99a 8d501c             	sta FI_PARM
  3443  b99d c220               	+A16
  3444  b99f 2200a11dc7501c00   	+MLI $c7
  3445  b9a7 60                 	rts
  3446                          
  3447                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
  3448  b9a8 8d511c             	sta FI_PARM+1
  3449  b9ab 9c531c             	stz FI_PARM+3
  3450  b9ae e220               	+A8
  3451  b9b0 a901               	lda #1
  3452  b9b2 8d501c             	sta FI_PARM
  3453  b9b5 c220               	+A16
  3454  b9b7 2200a11dc6501c00   	+MLI $c6
  3455  b9bf 60                 	rts
  3456                          
  3457                          	!zone ficcmd
  3458                          ficcmd				; C [path]: catalog
  3459  b9c0 6416               	stz ficpath
  3460  b9c2 6418               	stz ficpath+2
  3461  b9c4 ad001d             	lda FI_ARG
  3462  b9c7 29ff00             	and #$00ff
  3463  b9ca f005               	beq +
  3464  b9cc a9001d             	lda #FI_ARG
  3465  b9cf 8516               	sta ficpath
  3466  b9d1 203dc3             +	jsr fidocat
  3467  b9d4 f003               	beq +
  3468  b9d6 4cdab9             	jmp fierror
  3469  b9d9 60                 +	rts
  3470                          
  3471                          	!zone fierror
  3472                          fierror				; "Error $xx: the message"
  3473  b9da 29ff00             	and #$00ff
  3474  b9dd 8528               	sta fit0
  3475  b9df a92bcb2003c7       	+PUTS fierrtxt
  3476  b9e5 a528               	lda fit0
  3477  b9e7 201bc7             	jsr fihex8
  3478  b9ea a93a00             	lda #':'
  3479  b9ed 20e0c6             	jsr fiputc
  3480  b9f0 a92000             	lda #' '
  3481  b9f3 20e0c6             	jsr fiputc
  3482  b9f6 a20000             	ldx #0
  3483  b9f9 bf64cc1d           .l	lda+3 CBL+fierrtab,x	; (code, message, 0) ..., 0
  3484  b9fd 29ff00             	and #$00ff
  3485  ba00 f011               	beq .found			; (the end: "error")
  3486  ba02 c528               	cmp fit0
  3487  ba04 f00d               	beq .found
  3488  ba06 e8                 -	inx
  3489  ba07 bf64cc1d           	lda+3 CBL+fierrtab,x
  3490  ba0b 29ff00             	and #$00ff
  3491  ba0e d0f6               	bne -
  3492  ba10 e8                 	inx
  3493  ba11 80e6               	bra .l
  3494  ba13 8a                 .found	txa
  3495  ba14 18                 	clc
  3496  ba15 6965cc             	adc #fierrtab+1
  3497  ba18 2003c7             	jsr fiputs
  3498  ba1b 4cedc6             	jmp ficr
  3499                          
  3500                          ; ---------------------------------------------------------------- D, R, CO, S, L, T
  3501                          
  3502                          fimkdir				; M path: make a directory
  3503  ba1e ad001d             	lda FI_ARG
  3504  ba21 29ff00             	and #$00ff
  3505  ba24 f076               	beq fibad
  3506  ba26 a90700             	lda #7				; CREATE
  3507  ba29 8d501c             	sta FI_PARM
  3508  ba2c a9001d             	lda #FI_ARG
  3509  ba2f 8d511c             	sta FI_PARM+1
  3510  ba32 9c531c             	stz FI_PARM+3			; (the path's bank: 0)
  3511  ba35 a9c30f             	lda #$0fc3			; access $C3, file type $0F (DIR)
  3512  ba38 8d541c             	sta FI_PARM+4
  3513  ba3b 9c561c             	stz FI_PARM+6			; aux type
  3514  ba3e a90d00             	lda #$000d			; storage type $0D, then the date and time: now
  3515  ba41 8d581c             	sta FI_PARM+8
  3516  ba44 9c5a1c             	stz FI_PARM+10
  3517  ba47 9c5b1c             	stz FI_PARM+11
  3518  ba4a 2200a11dc0501c00   	+MLI $c0
  3519  ba52 8042               	bra fidone
  3520                          
  3521                          firename			; R old new: rename (in the same directory)
  3522  ba54 2055bb             	jsr fisplit
  3523  ba57 b043               	bcs fibad
  3524  ba59 a90200             	lda #2
  3525  ba5c 8d501c             	sta FI_PARM
  3526  ba5f a9001d             	lda #FI_ARG
  3527  ba62 8d511c             	sta FI_PARM+1
  3528  ba65 9c531c             	stz FI_PARM+3
  3529  ba68 a9601d             	lda #FI_ARG2
  3530  ba6b 8d541c             	sta FI_PARM+4
  3531  ba6e 9c561c             	stz FI_PARM+6
  3532  ba71 2200a11dc2501c00   	+MLI $c2
  3533  ba79 801b               	bra fidone
  3534                          
  3535                          ficopycmd			; CO from to: copy a file
  3536  ba7b 2055bb             	jsr fisplit
  3537  ba7e b01c               	bcs fibad
  3538  ba80 20e8be             	jsr ficopy
  3539  ba83 8011               	bra fidone
  3540                          
  3541                          fisavecmd			; S path addr len [TYPE=xx]: save memory as a file (BIN)
  3542  ba85 2029bc             	jsr fipathnums
  3543  ba88 b012               	bcs fibad
  3544  ba8a a536               	lda finct
  3545  ba8c c90200             	cmp #2
  3546  ba8f d00b               	bne fibad
  3547  ba91 2093bd             	jsr fibsave
  3548  ba94 8000               	bra fidone
  3549                          
  3550  ba96 9003               fidone	bcc +			; carry set: print the error in A
  3551  ba98 4cdab9             	jmp fierror
  3552  ba9b 60                 +	rts
  3553                          
  3554  ba9c a9aaca2003c7       fibad	+PUTS fiq		; the wrong arguments
  3555  baa2 60                 	rts
  3556                          
  3557                          fitypecmd			; T path type: set a file's type (type: xx or TYPE=xx)
  3558  baa3 2029bc             	jsr fipathnums
  3559  baa6 b0f4               	bcs fibad
  3560  baa8 a542               	lda fihastype
  3561  baaa f006               	beq +
  3562  baac a536               	lda finct		; TYPE=xx, and no number
  3563  baae d0ec               	bne fibad
  3564  bab0 8014               	bra ++
  3565  bab2 a536               +	lda finct		; one number, $00-$FF
  3566  bab4 c90100             	cmp #1
  3567  bab7 d0e3               	bne fibad
  3568  bab9 a53a               	lda fiaddr+2
  3569  babb d0df               	bne fibad
  3570  babd a538               	lda fiaddr
  3571  babf c90001             	cmp #$0100
  3572  bac2 b0d8               	bcs fibad
  3573  bac4 8540               	sta fitype
  3574  bac6 20cbbf             ++	jsr fisettype
  3575  bac9 80cb               	bra fidone
  3576                          
  3577                          filoadcmd			; L path addr: load a file into memory
  3578  bacb 2029bc             	jsr fipathnums
  3579  bace b0cc               	bcs fibad
  3580  bad0 a536               	lda finct
  3581  bad2 c90100             	cmp #1
  3582  bad5 d0c5               	bne fibad
  3583  bad7 203abe             	jsr fibload
  3584  bada b0ba               	bcs fidone
  3585  badc a9beca2003c7       	+PUTS filoaded		; "Loaded $LLLLLL bytes at $AAAAAA"
  3586  bae2 a23c00             	ldx #filen
  3587  bae5 2084bd             	jsr fihex24
  3588  bae8 a9c7ca2003c7       	+PUTS fibytesat
  3589  baee a23800             	ldx #fiaddr
  3590  baf1 2084bd             	jsr fihex24
  3591  baf4 4cedc6             	jmp ficr
  3592                          
  3593                          	!zone fidelete
  3594                          fidelete			; D path: delete a file or an empty directory, after asking
  3595  baf7 ad001d             	lda FI_ARG
  3596  bafa 29ff00             	and #$00ff
  3597  bafd d003               	bne +
  3598  baff 4c9cba             	jmp fibad
  3599  bb02 852c               +	sta fit2
  3600  bb04 a9adca2003c7       	+PUTS fidelq
  3601  bb0a a20000             	ldx #0
  3602  bb0d bd011d             -	lda FI_ARG+1,x
  3603  bb10 20e0c6             	jsr fiputc
  3604  bb13 e8                 	inx
  3605  bb14 e42c               	cpx fit2
  3606  bb16 d0f5               	bne -
  3607  bb18 a9b5ca2003c7       	+PUTS fiynq
  3608  bb1e 209ec7             	jsr figetline
  3609  bb21 a20000             	ldx #0
  3610  bb24 bd001c             -	lda FI_LINE,x
  3611  bb27 29ff00             	and #$00ff
  3612  bb2a c92000             	cmp #' '
  3613  bb2d d003               	bne +
  3614  bb2f e8                 	inx
  3615  bb30 80f2               	bra -
  3616  bb32 092000             +	ora #$20		; (Y and y, and nothing else, OR $20 to y)
  3617  bb35 c97900             	cmp #'y'
  3618  bb38 d01a               	bne +
  3619  bb3a a90100             	lda #1			; DESTROY
  3620  bb3d 8d501c             	sta FI_PARM
  3621  bb40 a9001d             	lda #FI_ARG
  3622  bb43 8d511c             	sta FI_PARM+1
  3623  bb46 9c531c             	stz FI_PARM+3
  3624  bb49 2200a11dc1501c00   	+MLI $c1
  3625  bb51 4c96ba             	jmp fidone
  3626  bb54 60                 +	rts
  3627                          
  3628                          	!zone fisplit
  3629                          fisplit				; split FI_ARG at its first space(s): FI_ARG = what's before,
  3630  bb55 ad001d             	lda FI_ARG		; FI_ARG2 = what's after. Carry set if there aren't two parts
  3631  bb58 29ff00             	and #$00ff
  3632  bb5b 8528               	sta fit0		; the length
  3633  bb5d a20000             	ldx #0
  3634  bb60 e428               .s	cpx fit0
  3635  bb62 b03c               	bcs .no			; no space: there's no second part
  3636  bb64 bd011d             	lda FI_ARG+1,x
  3637  bb67 29ff00             	and #$00ff
  3638  bb6a c92000             	cmp #' '
  3639  bb6d f003               	beq +
  3640  bb6f e8                 	inx
  3641  bb70 80ee               	bra .s
  3642  bb72 8a                 +	txa			; (the argument has no leading spaces: X isn't 0)
  3643  bb73 e220               	+A8
  3644  bb75 8d001d             	sta FI_ARG
  3645  bb78 c220               	+A16
  3646  bb7a e8                 -	inx			; (trailing spaces are gone: something follows)
  3647  bb7b bd011d             	lda FI_ARG+1,x
  3648  bb7e 29ff00             	and #$00ff
  3649  bb81 c92000             	cmp #' '
  3650  bb84 f0f4               	beq -
  3651  bb86 a00100             	ldy #1
  3652  bb89 e220               	+A8
  3653  bb8b bd011d             -	lda FI_ARG+1,x
  3654  bb8e 99601d             	sta FI_ARG2,y
  3655  bb91 c8                 	iny
  3656  bb92 e8                 	inx
  3657  bb93 e428               	cpx fit0
  3658  bb95 90f4               	bcc -
  3659  bb97 88                 	dey
  3660  bb98 98                 	tya
  3661  bb99 8d601d             	sta FI_ARG2
  3662  bb9c c220               	+A16
  3663  bb9e 18                 	clc
  3664  bb9f 60                 	rts
  3665  bba0 38                 .no	sec
  3666  bba1 60                 	rts
  3667                          
  3668                          	!zone finametype
  3669                          finametype			; a file type's name at FI_ARG+1,X: TXT, BIN, BAS, SYS ... (the
  3670  bba2 9b                 	txy			; catalog's names, any case), a whole word -> A = the type, X
  3671  bba3 98                 	tya			; past it, carry clear. Carry set (X kept) if it isn't one
  3672  bba4 18                 	clc
  3673  bba5 690300             	adc #3
  3674  bba8 c528               	cmp fit0
  3675  bbaa f00d               	beq .w			; three characters left
  3676  bbac b065               	bcs .no
  3677  bbae b9041d             	lda FI_ARG+4,y		; a longer word?
  3678  bbb1 29ff00             	and #$00ff
  3679  bbb4 c92000             	cmp #' '
  3680  bbb7 d05a               	bne .no
  3681  bbb9 a20000             .w	ldx #0
  3682  bbbc e03800             .e	cpx #fitypesend - fitypes
  3683  bbbf f052               	beq .no
  3684  bbc1 bf2dcc1d           	lda+3 CBL+fitypes+1,x
  3685  bbc5 29ff00             	and #$00ff
  3686  bbc8 8544               	sta fiv
  3687  bbca b9011d             	lda FI_ARG+1,y
  3688  bbcd 2018bc             	jsr .up
  3689  bbd0 c544               	cmp fiv
  3690  bbd2 d039               	bne .nx
  3691  bbd4 bf2ecc1d           	lda+3 CBL+fitypes+2,x
  3692  bbd8 29ff00             	and #$00ff
  3693  bbdb 8544               	sta fiv
  3694  bbdd b9021d             	lda FI_ARG+2,y
  3695  bbe0 2018bc             	jsr .up
  3696  bbe3 c544               	cmp fiv
  3697  bbe5 d026               	bne .nx
  3698  bbe7 bf2fcc1d           	lda+3 CBL+fitypes+3,x
  3699  bbeb 29ff00             	and #$00ff
  3700  bbee 8544               	sta fiv
  3701  bbf0 b9031d             	lda FI_ARG+3,y
  3702  bbf3 2018bc             	jsr .up
  3703  bbf6 c544               	cmp fiv
  3704  bbf8 d013               	bne .nx
  3705  bbfa 6444               	stz fiv			; found
  3706  bbfc bf2ccc1d           	lda+3 CBL+fitypes,x
  3707  bc00 29ff00             	and #$00ff
  3708  bc03 48                 	pha
  3709  bc04 98                 	tya
  3710  bc05 18                 	clc
  3711  bc06 690300             	adc #3
  3712  bc09 aa                 	tax
  3713  bc0a 68                 	pla
  3714  bc0b 18                 	clc
  3715  bc0c 60                 	rts
  3716  bc0d e8                 .nx	inx
  3717  bc0e e8                 	inx
  3718  bc0f e8                 	inx
  3719  bc10 e8                 	inx
  3720  bc11 80a9               	bra .e
  3721  bc13 6444               .no	stz fiv
  3722  bc15 bb                 	tyx
  3723  bc16 38                 	sec
  3724  bc17 60                 	rts
  3725  bc18 29ff00             .up	and #$00ff		; A upper case
  3726  bc1b c96100             	cmp #'a'
  3727  bc1e 9008               	bcc +
  3728  bc20 c97b00             	cmp #'z'+1
  3729  bc23 b003               	bcs +
  3730  bc25 e91f00             	sbc #$1f		; (carry clear: - $20)
  3731  bc28 60                 +	rts
  3732                          
  3733                          	!zone fipathnums
  3734                          fipathnums			; FI_ARG as a path, then up to 2 hex numbers ($1234, 1234 or 1234h,
  3735  bc29 ad001d             	lda FI_ARG		; up to $FFFFFF) and a TYPE=xx (00-FF, the same forms), separated
  3736  bc2c 29ff00             	and #$00ff		; by spaces: the path -> FI_ARG2, the numbers -> fiaddr, filen,
  3737  bc2f 8528               	sta fit0		; finct = how many; the type -> fitype ($06 if none: fihastype
  3738  bc31 a90600             	lda #$06		; 0). Carry set if there's no path, a number isn't one, there
  3739  bc34 8540               	sta fitype		; are more than 2, or more than one TYPE=
  3740  bc36 6442               	stz fihastype
  3741  bc38 a20000             	ldx #0
  3742  bc3b e220               	+A8
  3743  bc3d e428               -	cpx fit0
  3744  bc3f b00d               	bcs +
  3745  bc41 bd011d             	lda FI_ARG+1,x
  3746  bc44 c920               	cmp #' '
  3747  bc46 f006               	beq +
  3748  bc48 9d611d             	sta FI_ARG2+1,x
  3749  bc4b e8                 	inx
  3750  bc4c 80ef               	bra -
  3751  bc4e 8a                 +	txa
  3752  bc4f 8d601d             	sta FI_ARG2
  3753  bc52 c220               	+A16
  3754  bc54 e00000             	cpx #0
  3755  bc57 d002               	bne +
  3756  bc59 38                 	sec			; no path
  3757  bc5a 60                 	rts
  3758  bc5b 6436               +	stz finct
  3759  bc5d 8002               	bra .n
  3760  bc5f 18                 .ok	clc
  3761  bc60 60                 	rts
  3762  bc61 e428               .n	cpx fit0		; spaces
  3763  bc63 b0fa               	bcs .ok
  3764  bc65 bd011d             	lda FI_ARG+1,x
  3765  bc68 29ff00             	and #$00ff
  3766  bc6b c92000             	cmp #' '
  3767  bc6e d003               	bne .h
  3768  bc70 e8                 	inx
  3769  bc71 80ee               	bra .n
  3770  bc73 20a2bb             .h	jsr finametype		; a type's name on its own: as TYPE=name
  3771  bc76 b010               	bcs .h2
  3772  bc78 a442               	ldy fihastype
  3773  bc7a f002               	beq +
  3774  bc7c 38                 	sec			; a second type
  3775  bc7d 60                 	rts
  3776  bc7e 8540               +	sta fitype
  3777  bc80 a90100             	lda #1
  3778  bc83 8542               	sta fihastype
  3779  bc85 82d9ff             	brl .n
  3780  bc88 642c               .h2	stz fit2		; fit2: 0 a number, 1 the type
  3781  bc8a 6444               	stz fiv
  3782  bc8c 6446               	stz fiv+2
  3783  bc8e 642a               	stz fit1		; its digits
  3784  bc90 8a                 	txa			; TYPE= (any case)?
  3785  bc91 18                 	clc
  3786  bc92 690500             	adc #5
  3787  bc95 c528               	cmp fit0
  3788  bc97 f002               	beq +
  3789  bc99 b048               	bcs .num
  3790  bc9b 862a               +	stx fit1		; (where the token starts)
  3791  bc9d a9d3ca             	lda #fitypeeq
  3792  bca0 8500               	sta fisp
  3793  bca2 a91d00             	lda #CBL >> 16
  3794  bca5 8502               	sta fisp+2
  3795  bca7 a00000             	ldy #0
  3796  bcaa bd011d             -	lda FI_ARG+1,x
  3797  bcad 29df00             	and #$00df
  3798  bcb0 8544               	sta fiv
  3799  bcb2 b700               	lda [fisp],y
  3800  bcb4 29df00             	and #$00df
  3801  bcb7 c544               	cmp fiv
  3802  bcb9 d022               	bne .notype
  3803  bcbb e8                 	inx
  3804  bcbc c8                 	iny
  3805  bcbd c00500             	cpy #5
  3806  bcc0 d0e8               	bne -
  3807  bcc2 6444               	stz fiv
  3808  bcc4 642a               	stz fit1
  3809  bcc6 a542               	lda fihastype
  3810  bcc8 d058               	bne .no			; a second TYPE=
  3811  bcca e62c               	inc fit2
  3812  bccc 20a2bb             	jsr finametype		; TYPE=name
  3813  bccf b019               	bcs .dol
  3814  bcd1 8540               	sta fitype
  3815  bcd3 a90100             	lda #1
  3816  bcd6 8542               	sta fihastype
  3817  bcd8 642c               	stz fit2
  3818  bcda 8284ff             	brl .n
  3819  bcdd 6444               .notype	stz fiv			; (a number: back to the token's start)
  3820  bcdf a62a               	ldx fit1
  3821  bce1 642a               	stz fit1
  3822  bce3 a536               .num	lda finct
  3823  bce5 c90200             	cmp #2
  3824  bce8 f038               	beq .no			; a third number
  3825  bcea bd011d             .dol	lda FI_ARG+1,x
  3826  bced 29ff00             	and #$00ff
  3827  bcf0 c92400             	cmp #'$'
  3828  bcf3 d001               	bne .d
  3829  bcf5 e8                 	inx
  3830  bcf6 e428               .d	cpx fit0
  3831  bcf8 b05c               	bcs .de
  3832  bcfa bd011d             	lda FI_ARG+1,x
  3833  bcfd 29ff00             	and #$00ff
  3834  bd00 c92000             	cmp #' '
  3835  bd03 f051               	beq .de
  3836  bd05 c96100             	cmp #'a'
  3837  bd08 9003               	bcc +
  3838  bd0a e92000             	sbc #$20
  3839  bd0d c94800             +	cmp #'H'		; a final h
  3840  bd10 d012               	bne .dg
  3841  bd12 e8                 	inx
  3842  bd13 e428               	cpx fit0
  3843  bd15 b03f               	bcs .de
  3844  bd17 bd011d             	lda FI_ARG+1,x
  3845  bd1a 29ff00             	and #$00ff
  3846  bd1d c92000             	cmp #' '
  3847  bd20 f034               	beq .de
  3848  bd22 38                 .no	sec
  3849  bd23 60                 	rts
  3850  bd24 38                 .dg	sec
  3851  bd25 e93000             	sbc #'0'
  3852  bd28 90f8               	bcc .no
  3853  bd2a c90a00             	cmp #10
  3854  bd2d 900d               	bcc .dv
  3855  bd2f e90700             	sbc #'A'-'0'-10
  3856  bd32 c90a00             	cmp #10
  3857  bd35 90eb               	bcc .no
  3858  bd37 c91000             	cmp #16
  3859  bd3a b0e6               	bcs .no
  3860  bd3c a00400             .dv	ldy #4
  3861  bd3f 0644               -	asl fiv
  3862  bd41 2646               	rol fiv+2
  3863  bd43 88                 	dey
  3864  bd44 d0f9               	bne -
  3865  bd46 0544               	ora fiv
  3866  bd48 8544               	sta fiv
  3867  bd4a a546               	lda fiv+2
  3868  bd4c c90001             	cmp #$0100
  3869  bd4f b0d1               	bcs .no			; past $FFFFFF
  3870  bd51 e62a               	inc fit1
  3871  bd53 e8                 	inx
  3872  bd54 80a0               	bra .d
  3873  bd56 a52a               .de	lda fit1
  3874  bd58 f0c8               	beq .no			; no digits
  3875  bd5a a52c               	lda fit2
  3876  bd5c f012               	beq .nm
  3877  bd5e a546               	lda fiv+2		; the type: $00-$FF
  3878  bd60 d0c0               	bne .no
  3879  bd62 a544               	lda fiv
  3880  bd64 c90001             	cmp #$0100
  3881  bd67 b0b9               	bcs .no
  3882  bd69 8540               	sta fitype
  3883  bd6b e642               	inc fihastype
  3884  bd6d 4c61bc             	jmp .n
  3885  bd70 a536               .nm	lda finct
  3886  bd72 0a                 	asl
  3887  bd73 0a                 	asl
  3888  bd74 a8                 	tay
  3889  bd75 a544               	lda fiv
  3890  bd77 993812             	sta+2 FIDP+fiaddr,y
  3891  bd7a a546               	lda fiv+2
  3892  bd7c 993a12             	sta+2 FIDP+fiaddr+2,y
  3893  bd7f e636               	inc finct
  3894  bd81 4c61bc             	jmp .n
  3895                          
  3896                          fihex24				; the 24 bit number at the direct page address X, in hex
  3897  bd84 b502               	lda 2,x
  3898  bd86 201bc7             	jsr fihex8
  3899  bd89 b501               	lda 1,x
  3900  bd8b 201bc7             	jsr fihex8
  3901  bd8e b500               	lda 0,x
  3902  bd90 4c1bc7             	jmp fihex8
  3903                          
  3904                          	!zone fibsave
  3905                          fibsave				; S: save filen bytes at fiaddr as the file FI_ARG2, of type
  3906  bd93 6448               	stz fikref1		; fitype (aux type: the address' low 16 bits). A file of that
  3907  bd95 644a               	stz fikref2		; name and type is replaced; a directory or another type: $4A.
  3908  bd97 209ec0             	jsr fiendchk		; Past $200000: $56
  3909  bd9a a95600             	lda #$56
  3910  bd9d 9001               	bcc +
  3911  bd9f 60                 	rts
  3912  bda0 a2601d             +	ldx #FI_ARG2		; is it there?
  3913  bda3 2035c0             	jsr figetinfo
  3914  bda6 9006               	bcc .there
  3915  bda8 c94600             	cmp #$46
  3916  bdab f023               	beq .make
  3917  bdad 60                 	rts
  3918  bdae adb81d             .there	lda FI_INFO+8
  3919  bdb1 29ff00             	and #$00ff
  3920  bdb4 c90d00             	cmp #$0d
  3921  bdb7 b00a               	bcs .e4a		; a directory or a volume
  3922  bdb9 adb51d             	lda FI_INFO+5
  3923  bdbc 29ff00             	and #$00ff
  3924  bdbf c540               	cmp fitype
  3925  bdc1 f005               	beq +
  3926  bdc3 a94a00             .e4a	lda #$4a
  3927  bdc6 38                 	sec
  3928  bdc7 60                 	rts
  3929  bdc8 a2601d             +	ldx #FI_ARG2		; DESTROY the old one
  3930  bdcb 2026c0             	jsr fidestroy
  3931  bdce b05c               	bcs .x
  3932  bdd0 a90700             .make	lda #7			; CREATE it: aux type = the address, dated now
  3933  bdd3 a2601d             	ldx #FI_ARG2
  3934  bdd6 201cc0             	jsr fiparm
  3935  bdd9 a540               	lda fitype
  3936  bddb eb                 	xba
  3937  bddc 09c300             	ora #$00c3
  3938  bddf 8d541c             	sta FI_PARM+4
  3939  bde2 a538               	lda fiaddr
  3940  bde4 8d561c             	sta FI_PARM+6
  3941  bde7 a90100             	lda #$0001
  3942  bdea 8d581c             	sta FI_PARM+8
  3943  bded 9c591c             	stz FI_PARM+9
  3944  bdf0 9c5b1c             	stz FI_PARM+11
  3945  bdf3 2200a11dc0501c00   	+MLI $c0
  3946  bdfb b02f               	bcs .x
  3947  bdfd a2601d             	ldx #FI_ARG2
  3948  be00 a900a0             	lda #FI_IOBUF & $ffff
  3949  be03 204ac0             	jsr fiopen
  3950  be06 b025               	bcs fiundo
  3951  be08 854a               	sta fikref2
  3952  be0a 20b6c0             	jsr fistart		; WRITE it, 32K at a time
  3953  be0d a554               -	lda firest
  3954  be0f 0556               	ora firest+2
  3955  be11 f014               	beq +
  3956  be13 a64a               	ldx fikref2
  3957  be15 20c7c0             	jsr fipiece
  3958  be18 2200a11dcb501c00   	+MLI $cb
  3959  be20 b00b               	bcs fiundo
  3960  be22 20ecc0             	jsr fiadvance
  3961  be25 80e6               	bra -
  3962  be27 206cc0             +	jsr ficlose
  3963  be2a b001               	bcs fiundo
  3964  be2c 60                 .x	rts
  3965                          
  3966                          fiundo				; (S, CO) close what's open and delete the file FI_ARG2
  3967  be2d 48                 	pha			; with carry set and A = the error (in A)
  3968  be2e 206cc0             	jsr ficlose
  3969  be31 a2601d             	ldx #FI_ARG2
  3970  be34 2026c0             	jsr fidestroy
  3971  be37 68                 	pla
  3972  be38 38                 	sec
  3973  be39 60                 	rts
  3974                          
  3975                          	!zone fibload
  3976                          fibload				; L: load the file FI_ARG2 at fiaddr (all of it): filen = its
  3977  be3a 6448               	stz fikref1		; length. Past $200000, or (some of it) into the MLI's and
  3978  be3c 644a               	stz fikref2		; the filer's memory ($1000-$1FFF) or the I/O buffer: $56
  3979  be3e a2601d             	ldx #FI_ARG2
  3980  be41 2035c0             	jsr figetinfo
  3981  be44 9001               	bcc +
  3982  be46 60                 	rts
  3983  be47 adb81d             +	lda FI_INFO+8
  3984  be4a 29ff00             	and #$00ff
  3985  be4d c90d00             	cmp #$0d
  3986  be50 9004               	bcc +
  3987  be52 a94b00             	lda #$4b		; a directory or a volume
  3988  be55 60                 	rts
  3989  be56 a2601d             +	ldx #FI_ARG2
  3990  be59 a900a0             	lda #FI_IOBUF & $ffff
  3991  be5c 204ac0             	jsr fiopen
  3992  be5f 9001               	bcc +
  3993  be61 60                 	rts
  3994  be62 8548               +	sta fikref1
  3995  be64 a90200             	lda #2			; GET_EOF -> filen
  3996  be67 8d501c             	sta FI_PARM
  3997  be6a a548               	lda fikref1
  3998  be6c 8d511c             	sta FI_PARM+1
  3999  be6f 2200a11dd1501c00   	+MLI $d1
  4000  be77 b064               	bcs .c
  4001  be79 ad521c             	lda FI_PARM+2
  4002  be7c 853c               	sta filen
  4003  be7e ad541c             	lda FI_PARM+4
  4004  be81 29ff00             	and #$00ff
  4005  be84 853e               	sta filen+2
  4006  be86 209ec0             	jsr fiendchk		; where it goes: in memory,
  4007  be89 a95600             	lda #$56
  4008  be8c b04f               	bcs .c
  4009  be8e a53c               	lda filen
  4010  be90 053e               	ora filen+2
  4011  be92 f029               	beq .rd
  4012  be94 a54c               	lda fitop		; and clear of what's in use: fitop = the last byte. As
  4013  be96 d002               	bne +			; all the limits are on $100 boundaries, the page numbers
  4014  be98 c64e               	dec fitop+2		; (fiaddr+1, fitop+1) are compared
  4015  be9a c64c               +	dec fitop
  4016  be9c a539               	lda fiaddr+1		; [$1000, $2000)
  4017  be9e c92000             	cmp #$0020
  4018  bea1 b007               	bcs +
  4019  bea3 a54d               	lda fitop+1
  4020  bea5 c91000             	cmp #$0010
  4021  bea8 b00e               	bcs .bad
  4022  beaa a539               +	lda fiaddr+1		; [$17A000, $17A400)
  4023  beac c9a417             	cmp #(FI_IOBUF + 1024) >> 8
  4024  beaf b00c               	bcs .rd
  4025  beb1 a54d               	lda fitop+1
  4026  beb3 c9a017             	cmp #FI_IOBUF >> 8
  4027  beb6 9005               	bcc .rd
  4028  beb8 a95600             .bad	lda #$56
  4029  bebb 8020               	bra .c
  4030  bebd 20b6c0             .rd	jsr fistart		; READ it, 32K at a time
  4031  bec0 a554               -	lda firest
  4032  bec2 0556               	ora firest+2
  4033  bec4 f01e               	beq .done
  4034  bec6 a648               	ldx fikref1
  4035  bec8 20c7c0             	jsr fipiece
  4036  becb 2200a11dca501c00   	+MLI $ca
  4037  bed3 b008               	bcs .c
  4038  bed5 20ecc0             	jsr fiadvance
  4039  bed8 d0e6               	bne -
  4040  beda a94c00             	lda #$4c		; (nothing came: it's shorter than it was)
  4041  bedd 48                 .c	pha			; close it, keep the error
  4042  bede 206cc0             	jsr ficlose
  4043  bee1 68                 	pla
  4044  bee2 38                 	sec
  4045  bee3 60                 .x	rts
  4046  bee4 206cc0             .done	jsr ficlose
  4047  bee7 60                 	rts
  4048                          
  4049                          	!zone ficopy
  4050                          ficopy				; CO: copy the file FI_ARG to FI_ARG2 (which mustn't be there:
  4051  bee8 6448               	stz fikref1		; $47) with the same contents, types, access and dates. A
  4052  beea 644a               	stz fikref2		; directory can't be copied ($4B). If anything goes wrong once
  4053  beec a2001d             	ldx #FI_ARG		; the copy exists, it's closed and deleted again
  4054  beef 2035c0             	jsr figetinfo
  4055  bef2 9001               	bcc +
  4056  bef4 60                 	rts
  4057  bef5 adb81d             +	lda FI_INFO+8
  4058  bef8 29ff00             	and #$00ff
  4059  befb c90d00             	cmp #$0d
  4060  befe 9004               	bcc +
  4061  bf00 a94b00             	lda #$4b		; a directory or a volume
  4062  bf03 60                 	rts
  4063  bf04 a90700             +	lda #7			; CREATE the copy: unlocked, the source's types and
  4064  bf07 a2601d             	ldx #FI_ARG2		; creation date
  4065  bf0a 201cc0             	jsr fiparm
  4066  bf0d adb41d             	lda FI_INFO+4
  4067  bf10 2900ff             	and #$ff00
  4068  bf13 09c300             	ora #$00c3
  4069  bf16 8d541c             	sta FI_PARM+4
  4070  bf19 adb61d             	lda FI_INFO+6
  4071  bf1c 8d561c             	sta FI_PARM+6
  4072  bf1f a90100             	lda #$0001
  4073  bf22 8d581c             	sta FI_PARM+8
  4074  bf25 adbf1d             	lda FI_INFO+15
  4075  bf28 8d591c             	sta FI_PARM+9
  4076  bf2b adc11d             	lda FI_INFO+17
  4077  bf2e 8d5b1c             	sta FI_PARM+11
  4078  bf31 2200a11dc0501c00   	+MLI $c0
  4079  bf39 9001               	bcc +			; (nothing made yet: there's nothing to undo)
  4080  bf3b 60                 	rts
  4081  bf3c a2001d             +	ldx #FI_ARG		; OPEN both
  4082  bf3f a900a0             	lda #FI_IOBUF & $ffff
  4083  bf42 204ac0             	jsr fiopen
  4084  bf45 b04a               	bcs .undo
  4085  bf47 8548               	sta fikref1
  4086  bf49 a2601d             	ldx #FI_ARG2
  4087  bf4c a900a4             	lda #FI_IOBUF2 & $ffff
  4088  bf4f 204ac0             	jsr fiopen
  4089  bf52 b03d               	bcs .undo
  4090  bf54 854a               	sta fikref2
  4091  bf56 a900a8             	lda #FI_KBUF & $ffff
  4092  bf59 8550               	sta fiptr
  4093  bf5b a91700             	lda #FI_KBUF >> 16
  4094  bf5e 8552               	sta fiptr+2
  4095  bf60 6456               	stz firest+2
  4096  bf62 a90010             .rd	lda #FIBUFSZ		; READ a piece of the source,
  4097  bf65 8554               	sta firest
  4098  bf67 a648               	ldx fikref1
  4099  bf69 20c7c0             	jsr fipiece
  4100  bf6c 2200a11dca501c00   	+MLI $ca
  4101  bf74 9007               	bcc +
  4102  bf76 c94c00             	cmp #$4c
  4103  bf79 f019               	beq .done
  4104  bf7b 8014               	bra .undo
  4105  bf7d ad571c             +	lda FI_PARM+7		; and WRITE what came
  4106  bf80 8554               	sta firest
  4107  bf82 a64a               	ldx fikref2
  4108  bf84 20c7c0             	jsr fipiece
  4109  bf87 2200a11dcb501c00   	+MLI $cb
  4110  bf8f 90d1               	bcc .rd
  4111  bf91 4c2dbe             .undo	jmp fiundo
  4112  bf94 206cc0             .done	jsr ficlose
  4113  bf97 b0f8               	bcs .undo
  4114  bf99 a90700             	lda #7			; the source's access, types and modification date
  4115  bf9c a2601d             	ldx #FI_ARG2
  4116  bf9f 201cc0             	jsr fiparm
  4117  bfa2 adb41d             	lda FI_INFO+4
  4118  bfa5 8d541c             	sta FI_PARM+4
  4119  bfa8 adb61d             	lda FI_INFO+6
  4120  bfab 8d561c             	sta FI_PARM+6
  4121  bfae 9c581c             	stz FI_PARM+8
  4122  bfb1 9c591c             	stz FI_PARM+9
  4123  bfb4 adbb1d             	lda FI_INFO+11
  4124  bfb7 8d5b1c             	sta FI_PARM+11
  4125  bfba adbd1d             	lda FI_INFO+13
  4126  bfbd 8d5d1c             	sta FI_PARM+13
  4127  bfc0 2200a11dc3501c00   	+MLI $c3
  4128  bfc8 b0c7               	bcs .undo
  4129  bfca 60                 .x	rts
  4130                          
  4131                          	!zone fisettype
  4132                          fisettype			; T: the file FI_ARG2's type becomes fitype (its access, aux
  4133  bfcb a2601d             	ldx #FI_ARG2		; type and modification date kept). A directory or a volume:
  4134  bfce 2035c0             	jsr figetinfo		; $4B
  4135  bfd1 b048               	bcs .x
  4136  bfd3 adb81d             	lda FI_INFO+8
  4137  bfd6 29ff00             	and #$00ff
  4138  bfd9 c90d00             	cmp #$0d
  4139  bfdc 9004               	bcc +
  4140  bfde a94b00             	lda #$4b
  4141  bfe1 60                 	rts
  4142  bfe2 a90700             +	lda #7
  4143  bfe5 a2601d             	ldx #FI_ARG2
  4144  bfe8 201cc0             	jsr fiparm
  4145  bfeb adb41d             	lda FI_INFO+4		; the access, the new type
  4146  bfee 29ff00             	and #$00ff
  4147  bff1 8528               	sta fit0
  4148  bff3 a540               	lda fitype
  4149  bff5 eb                 	xba
  4150  bff6 0528               	ora fit0
  4151  bff8 8d541c             	sta FI_PARM+4
  4152  bffb adb61d             	lda FI_INFO+6
  4153  bffe 8d561c             	sta FI_PARM+6
  4154  c001 9c581c             	stz FI_PARM+8
  4155  c004 9c591c             	stz FI_PARM+9
  4156  c007 adbb1d             	lda FI_INFO+11
  4157  c00a 8d5b1c             	sta FI_PARM+11
  4158  c00d adbd1d             	lda FI_INFO+13
  4159  c010 8d5d1c             	sta FI_PARM+13
  4160  c013 2200a11dc3501c00   	+MLI $c3
  4161  c01b 60                 .x	rts
  4162                          
  4163                          	!zone fihelpers
  4164                          fiparm				; FI_PARM: the parameter count A, the pathname X (bank 0)
  4165  c01c 8d501c             	sta FI_PARM		; (+4 is cleared)
  4166  c01f 8e511c             	stx FI_PARM+1
  4167  c022 9c531c             	stz FI_PARM+3
  4168  c025 60                 	rts
  4169                          
  4170                          fidestroy			; DESTROY the path X (bank 0): carry set, A = the error
  4171  c026 a90100             	lda #1
  4172  c029 201cc0             	jsr fiparm
  4173  c02c 2200a11dc1501c00   	+MLI $c1
  4174  c034 60                 	rts
  4175                          
  4176                          figetinfo			; GET_FILE_INFO of the path X (bank 0) into FI_INFO: carry set,
  4177  c035 a90a00             	lda #$0a		; A = the error
  4178  c038 8db01d             	sta FI_INFO
  4179  c03b 8eb11d             	stx FI_INFO+1
  4180  c03e 9cb31d             	stz FI_INFO+3
  4181  c041 2200a11d           	jsl CBL+core_mli
  4182  c045 c4                 	!byte $c4
  4183  c046 b01d00             	!24 FI_INFO
  4184  c049 60                 	rts
  4185                          
  4186                          fiopen				; OPEN the path X (bank 0) with the I/O buffer $17:A -> A = the
  4187  c04a 48                 	pha			; ref_num, or carry set and A = the error
  4188  c04b a90300             	lda #3
  4189  c04e 201cc0             	jsr fiparm
  4190  c051 68                 	pla
  4191  c052 8d541c             	sta FI_PARM+4
  4192  c055 a91700             	lda #FI_IOBUF >> 16
  4193  c058 8d561c             	sta FI_PARM+6
  4194  c05b 2200a11dc8501c00   	+MLI $c8
  4195  c063 b006               	bcs +
  4196  c065 ad571c             	lda FI_PARM+7
  4197  c068 29ff00             	and #$00ff
  4198  c06b 60                 +	rts
  4199                          
  4200                          ficlose				; CLOSE the files fikref2 and fikref1 (those open): carry set and
  4201  c06c 6458               	stz fikerr		; A = the first error
  4202  c06e a64a               	ldx fikref2
  4203  c070 644a               	stz fikref2
  4204  c072 2082c0             	jsr .one
  4205  c075 a648               	ldx fikref1
  4206  c077 6448               	stz fikref1
  4207  c079 2082c0             	jsr .one
  4208  c07c a558               	lda fikerr
  4209  c07e c90100             	cmp #1
  4210  c081 60                 	rts
  4211  c082 f019               .one	beq +			; (Z: X is 0)
  4212  c084 a90100             	lda #1
  4213  c087 8d501c             	sta FI_PARM
  4214  c08a 8e511c             	stx FI_PARM+1
  4215  c08d 2200a11dcc501c00   	+MLI $cc
  4216  c095 9006               	bcc +
  4217  c097 a658               	ldx fikerr
  4218  c099 d002               	bne +
  4219  c09b 8558               	sta fikerr
  4220  c09d 60                 +	rts
  4221                          
  4222                          fiendchk			; fitop = fiaddr + filen: carry set if it's past $200000
  4223  c09e a538               	lda fiaddr
  4224  c0a0 18                 	clc
  4225  c0a1 653c               	adc filen
  4226  c0a3 854c               	sta fitop
  4227  c0a5 a53a               	lda fiaddr+2
  4228  c0a7 653e               	adc filen+2
  4229  c0a9 854e               	sta fitop+2
  4230  c0ab c92000             	cmp #$0020
  4231  c0ae d005               	bne +
  4232  c0b0 a54c               	lda fitop
  4233  c0b2 c90100             	cmp #1
  4234  c0b5 60                 +	rts
  4235                          
  4236                          fistart				; fiptr = fiaddr, firest = filen
  4237  c0b6 a538               	lda fiaddr
  4238  c0b8 8550               	sta fiptr
  4239  c0ba a53a               	lda fiaddr+2
  4240  c0bc 8552               	sta fiptr+2
  4241  c0be a53c               	lda filen
  4242  c0c0 8554               	sta firest
  4243  c0c2 a53e               	lda filen+2
  4244  c0c4 8556               	sta firest+2
  4245  c0c6 60                 	rts
  4246                          
  4247                          fipiece				; FI_PARM for a READ or WRITE of the ref_num X: the next piece
  4248  c0c7 a90400             	lda #4			; (firest, up to 32K) at fiptr
  4249  c0ca 8d501c             	sta FI_PARM
  4250  c0cd 8e511c             	stx FI_PARM+1
  4251  c0d0 a550               	lda fiptr
  4252  c0d2 8d521c             	sta FI_PARM+2
  4253  c0d5 a552               	lda fiptr+2
  4254  c0d7 8d541c             	sta FI_PARM+4
  4255  c0da a556               	lda firest+2
  4256  c0dc d007               	bne +
  4257  c0de a554               	lda firest
  4258  c0e0 c90180             	cmp #$8001
  4259  c0e3 9003               	bcc ++
  4260  c0e5 a90080             +	lda #$8000
  4261  c0e8 8d551c             ++	sta FI_PARM+5
  4262  c0eb 60                 	rts
  4263                          
  4264                          fiadvance			; past the piece moved: fiptr += the trans_count, firest -= it;
  4265  c0ec a550               	lda fiptr		; A = the trans_count (Z if it's 0)
  4266  c0ee 18                 	clc
  4267  c0ef 6d571c             	adc FI_PARM+7
  4268  c0f2 8550               	sta fiptr
  4269  c0f4 a552               	lda fiptr+2
  4270  c0f6 690000             	adc #0
  4271  c0f9 8552               	sta fiptr+2
  4272  c0fb a554               	lda firest
  4273  c0fd 38                 	sec
  4274  c0fe ed571c             	sbc FI_PARM+7
  4275  c101 8554               	sta firest
  4276  c103 a556               	lda firest+2
  4277  c105 e90000             	sbc #0
  4278  c108 8556               	sta firest+2
  4279  c10a ad571c             	lda FI_PARM+7
  4280  c10d 60                 	rts
  4281                          
  4282                          ; ---------------------------------------------------------------- TYPE, HEXDUMP
  4283                          
  4284                          	!zone fishow
  4285                          fityshow			; TYPE path: show a file as text
  4286  c10e a90000             	lda #0
  4287  c111 8003               	bra +
  4288                          fihexcmd			; H path (HEXDUMP): show a file in hex
  4289  c113 a90100             	lda #1
  4290  c116 855a               +	sta fishex
  4291  c118 ad001d             	lda FI_ARG
  4292  c11b 29ff00             	and #$00ff
  4293  c11e d003               	bne +
  4294  c120 4c9cba             	jmp fibad
  4295  c123 2029c1             +	jsr fishowfile
  4296  c126 4c96ba             	jmp fidone
  4297                          
  4298                          fishowfile			; TYPE (fishex 0) or HEXDUMP (fishex 1) the file FI_ARG, a screen
  4299  c129 6448               	stz fikref1		; at a time ("-- press space to continue --": any other key
  4300  c12b 644a               	stz fikref2		; stops). TYPE shows it as text (bit 7 ignored; a return or a
  4301  c12d 645c               	stz firow		; line feed starts a new line, a return then a line feed is
  4302  c12f 645e               	stz ficol		; one; other control characters are dots); HEXDUMP as an
  4303  c131 6464               	stz filastcr		; offset, 16 bytes in hex and as text (8, no text, in 40
  4304  c133 6466               	stz fihn		; columns). Carry set and A = the error
  4305  c135 6468               	stz fioff
  4306  c137 646a               	stz fioff+2
  4307  c139 a95000             	lda #80
  4308  c13c 8562               	sta fiscrw
  4309  c13e a92100             	lda #33
  4310  c141 8560               	sta firows
  4311  c143 af20fc1b           	lda FI_VIDMODE
  4312  c147 29ff00             	and #$00ff
  4313  c14a c90800             	cmp #8
  4314  c14d d00a               	bne +
  4315  c14f a92800             	lda #40
  4316  c152 8562               	sta fiscrw
  4317  c154 a91000             	lda #16
  4318  c157 8560               	sta firows
  4319  c159 a2001d             +	ldx #FI_ARG
  4320  c15c a900a0             	lda #FI_IOBUF & $ffff
  4321  c15f 204ac0             	jsr fiopen
  4322  c162 9001               	bcc +
  4323  c164 60                 	rts
  4324  c165 8548               +	sta fikref1
  4325  c167 a900a8             .rd	lda #FI_KBUF & $ffff	; READ 512 bytes
  4326  c16a 8550               	sta fiptr
  4327  c16c a91700             	lda #FI_KBUF >> 16
  4328  c16f 8552               	sta fiptr+2
  4329  c171 a90002             	lda #512
  4330  c174 8554               	sta firest
  4331  c176 6456               	stz firest+2
  4332  c178 a648               	ldx fikref1
  4333  c17a 20c7c0             	jsr fipiece
  4334  c17d 2200a11dca501c00   	+MLI $ca
  4335  c185 901b               	bcc .got
  4336  c187 c94c00             	cmp #$4c
  4337  c18a d05c               	bne .c
  4338  c18c a55a               	lda fishex		; the end: the last part line, or a new line
  4339  c18e f009               	beq +
  4340  c190 a566               	lda fihn
  4341  c192 f051               	beq .ok
  4342  c194 206cc2             	jsr fihexline
  4343  c197 804c               	bra .ok
  4344  c199 a55e               +	lda ficol
  4345  c19b f048               	beq .ok
  4346  c19d 2028c2             	jsr fipnl
  4347  c1a0 8043               	bra .ok
  4348  c1a2 ad571c             .got	lda FI_PARM+7
  4349  c1a5 857c               	sta ficnt
  4350  c1a7 647e               	stz fiidx
  4351  c1a9 a57e               .b	lda fiidx
  4352  c1ab c57c               	cmp ficnt
  4353  c1ad f0b8               	beq .rd
  4354  c1af aa                 	tax
  4355  c1b0 bf00a817           	lda+3 FI_KBUF,x
  4356  c1b4 29ff00             	and #$00ff
  4357  c1b7 e67e               	inc fiidx
  4358  c1b9 a65a               	ldx fishex
  4359  c1bb d007               	bne .hx
  4360  c1bd 20efc1             	jsr fitchar
  4361  c1c0 b023               	bcs .ok			; stopped
  4362  c1c2 80e5               	bra .b
  4363  c1c4 a666               .hx	ldx fihn
  4364  c1c6 e220               	+A8
  4365  c1c8 956c               	sta fihl,x
  4366  c1ca c220               	+A16
  4367  c1cc e8                 	inx
  4368  c1cd 8666               	stx fihn
  4369  c1cf a91000             	lda #16
  4370  c1d2 a662               	ldx fiscrw
  4371  c1d4 e02800             	cpx #40
  4372  c1d7 d003               	bne +
  4373  c1d9 a90800             	lda #8
  4374  c1dc c566               +	cmp fihn
  4375  c1de d0c9               	bne .b
  4376  c1e0 206cc2             	jsr fihexline
  4377  c1e3 90c4               	bcc .b
  4378  c1e5 4c6cc0             .ok	jmp ficlose		; (its error, if any)
  4379  c1e8 48                 .c	pha			; close it, keep the error
  4380  c1e9 206cc0             	jsr ficlose
  4381  c1ec 68                 	pla
  4382  c1ed 38                 	sec
  4383  c1ee 60                 	rts
  4384                          
  4385                          	!zone fitchar
  4386                          fitchar				; TYPE: show the byte A. Carry set if the reader stopped it
  4387  c1ef 297f00             	and #$007f
  4388  c1f2 c90d00             	cmp #$0d
  4389  c1f5 d004               	bne +
  4390  c1f7 8564               	sta filastcr
  4391  c1f9 802d               	bra fipnl
  4392  c1fb c90a00             +	cmp #$0a
  4393  c1fe d008               	bne .c
  4394  c200 a564               	lda filastcr
  4395  c202 f024               	beq fipnl
  4396  c204 6464               	stz filastcr		; (a return, then a line feed)
  4397  c206 18                 	clc
  4398  c207 60                 	rts
  4399  c208 6464               .c	stz filastcr
  4400  c20a c92000             	cmp #' '
  4401  c20d 9005               	bcc .dot
  4402  c20f c97f00             	cmp #$7f
  4403  c212 d003               	bne +
  4404  c214 a92e00             .dot	lda #'.'
  4405  c217 20e0c6             +	jsr fiputc
  4406  c21a e65e               	inc ficol
  4407  c21c a55e               	lda ficol
  4408  c21e c562               	cmp fiscrw
  4409  c220 9004               	bcc .ok
  4410  c222 645e               	stz ficol		; the screen wrapped the line
  4411  c224 8007               	bra fiprow
  4412  c226 18                 .ok	clc
  4413  c227 60                 	rts
  4414                          
  4415                          	!zone fipnl
  4416                          fipnl				; a new line, counted (and a pause when the screen is full).
  4417  c228 20edc6             	jsr ficr		; Carry set if the reader stops
  4418  c22b 645e               	stz ficol
  4419                          fiprow				; one more row on the screen: at a full screen, "-- press space
  4420  c22d e65c               	inc firow		; to continue --" and a key: space goes on (carry clear),
  4421  c22f a55c               	lda firow		; anything else stops (carry set)
  4422  c231 c560               	cmp firows
  4423  c233 9035               	bcc .ok
  4424  c235 645c               	stz firow
  4425  c237 a9d8ca2003c7       	+PUTS fimore
  4426  c23d 20e6c2             	jsr figetkey
  4427  c240 48                 	pha
  4428  c241 a20000             	ldx #0			; rub the prompt out
  4429  c244 bfd8ca1d           -	lda+3 CBL+fimore,x
  4430  c248 29ff00             	and #$00ff
  4431  c24b f015               	beq +
  4432  c24d a90800             	lda #$08
  4433  c250 20e0c6             	jsr fiputc
  4434  c253 a92000             	lda #' '
  4435  c256 20e0c6             	jsr fiputc
  4436  c259 a90800             	lda #$08
  4437  c25c 20e0c6             	jsr fiputc
  4438  c25f e8                 	inx
  4439  c260 80e2               	bra -
  4440  c262 68                 +	pla
  4441  c263 c92000             	cmp #' '
  4442  c266 f002               	beq .ok
  4443  c268 38                 	sec
  4444  c269 60                 	rts
  4445  c26a 18                 .ok	clc
  4446  c26b 60                 	rts
  4447                          
  4448                          	!zone fihexline
  4449                          fihexline			; HEXDUMP: the fihn bytes in fihl: "oooooo- hh hh ...  - text"
  4450  c26c a26800             	ldx #fioff		; and a counted new line; the offset moves on. Carry set if
  4451  c26f 2084bd             	jsr fihex24		; the reader stopped it
  4452  c272 a9f7ca2003c7       	+PUTS fidash+1
  4453  c278 a91000             	lda #16			; the bytes on a line
  4454  c27b a662               	ldx fiscrw
  4455  c27d e02800             	cpx #40
  4456  c280 d003               	bne +
  4457  c282 a90800             	lda #8
  4458  c285 852a               +	sta fit1
  4459  c287 a20000             	ldx #0
  4460  c28a e466               .l	cpx fihn
  4461  c28c b007               	bcs .pad
  4462  c28e b56c               	lda fihl,x
  4463  c290 201bc7             	jsr fihex8
  4464  c293 8009               	bra .sp
  4465  c295 a92000             .pad	lda #' '		; (past the end of the file)
  4466  c298 20e0c6             	jsr fiputc
  4467  c29b 20e0c6             	jsr fiputc
  4468  c29e a92000             .sp	lda #' '
  4469  c2a1 20e0c6             	jsr fiputc
  4470  c2a4 e8                 	inx
  4471  c2a5 e42a               	cpx fit1
  4472  c2a7 d0e1               	bne .l
  4473  c2a9 e00800             	cpx #8			; 40 columns: no text
  4474  c2ac f025               	beq .e
  4475  c2ae a9f6ca2003c7       	+PUTS fidash
  4476  c2b4 a20000             	ldx #0
  4477  c2b7 e466               .t	cpx fihn
  4478  c2b9 b018               	bcs .e
  4479  c2bb b56c               	lda fihl,x
  4480  c2bd 29ff00             	and #$00ff
  4481  c2c0 c92000             	cmp #' '
  4482  c2c3 9005               	bcc .dot
  4483  c2c5 c97f00             	cmp #$7f
  4484  c2c8 9003               	bcc +
  4485  c2ca a92e00             .dot	lda #'.'
  4486  c2cd 20e0c6             +	jsr fiputc
  4487  c2d0 e8                 	inx
  4488  c2d1 80e4               	bra .t
  4489  c2d3 a566               .e	lda fihn
  4490  c2d5 18                 	clc
  4491  c2d6 6568               	adc fioff
  4492  c2d8 8568               	sta fioff
  4493  c2da a56a               	lda fioff+2
  4494  c2dc 690000             	adc #0
  4495  c2df 856a               	sta fioff+2
  4496  c2e1 6466               	stz fihn
  4497  c2e3 4c28c2             	jmp fipnl
  4498                          
  4499                          figetkey			; wait for a key -> A
  4500  c2e6 e220               	+A8
  4501  c2e8 af00fc1b           -	lda FI_KEYQ_SIZE
  4502  c2ec f0fa               	beq -
  4503  c2ee af01fc1b           	lda FI_KEYQ_WAITING
  4504  c2f2 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  4505  c2f6 c220               	+A16
  4506  c2f8 29ff00             	and #$00ff
  4507  c2fb 60                 	rts
  4508                          
  4509                          ; ---------------------------------------------------------------- CATALOG
  4510                          
  4511                          	!zone ficatalog
  4512                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
  4513  c2fc 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
  4514  c2fd 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
  4515  c2fe c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  4516  c300 da                 	phx
  4517  c301 5a                 	phy
  4518  c302 0b                 	phd
  4519  c303 8b                 	phb
  4520  c304 a8                 	tay
  4521  c305 a90012             	lda #FIDP
  4522  c308 5b                 	tcd
  4523  c309 f40000             	pea $0000
  4524  c30c ab                 	plb
  4525  c30d ab                 	plb
  4526  c30e 8416               	sty ficpath
  4527  c310 8a                 	txa
  4528  c311 29ff00             	and #$00ff
  4529  c314 8518               	sta ficpath+2
  4530  c316 203dc3             	jsr fidocat
  4531  c319 29ff00             	and #$00ff
  4532  c31c 851a               	sta fierr
  4533  c31e e220               	+A8			; 1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
  4534  c320 a309               	lda 9,s
  4535  c322 297c               	and #$7c
  4536  c324 a61a               	ldx fierr
  4537  c326 d004               	bne +
  4538  c328 0902               	ora #$02
  4539  c32a 8002               	bra ++
  4540  c32c 0901               +	ora #$01
  4541  c32e 8309               ++	sta 9,s
  4542  c330 c220               	+A16
  4543  c332 ab                 	plb
  4544  c333 2b                 	pld
  4545  c334 7a                 	ply
  4546  c335 fa                 	plx
  4547  c336 28                 	plp
  4548  c337 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
  4549  c33b 28                 	plp
  4550  c33c 6b                 	rtl
  4551                          
  4552                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
  4553                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
  4554                          	!zone fidocat
  4555                          fidocat
  4556  c33d 6424               	stz fishort
  4557  c33f af20fc1b           	lda FI_VIDMODE
  4558  c343 29ff00             	and #$00ff
  4559  c346 c90800             	cmp #$0008
  4560  c349 d002               	bne +
  4561  c34b e624               	inc fishort
  4562  c34d a9701c             +	lda #FI_SAVEPFX
  4563  c350 2090b9             	jsr figetpfx
  4564  c353 a516               	lda ficpath
  4565  c355 0518               	ora ficpath+2
  4566  c357 d019               	bne .path
  4567  c359 a24000             	ldx #64			; the prefix
  4568  c35c bd701c             -	lda FI_SAVEPFX,x
  4569  c35f 9db41c             	sta FI_FULL,x
  4570  c362 ca                 	dex
  4571  c363 ca                 	dex
  4572  c364 10f6               	bpl -
  4573  c366 adb41c             	lda FI_FULL
  4574  c369 29ff00             	and #$00ff
  4575  c36c d035               	bne .go
  4576  c36e a94000             	lda #$40		; (no prefix)
  4577  c371 60                 	rts
  4578  c372 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
  4579  c374 8d511c             	sta FI_PARM+1		; the old one back
  4580  c377 a518               	lda ficpath+2
  4581  c379 8d531c             	sta FI_PARM+3
  4582  c37c e220               	+A8
  4583  c37e a901               	lda #1
  4584  c380 8d501c             	sta FI_PARM
  4585  c383 c220               	+A16
  4586  c385 2200a11dc6501c00   	+MLI $c6
  4587  c38d 9001               	bcc +
  4588  c38f 60                 	rts
  4589  c390 a9b41c             +	lda #FI_FULL
  4590  c393 2090b9             	jsr figetpfx
  4591  c396 a24000             	ldx #64			; the prefix back as it was: copied straight into the
  4592  c399 bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
  4593  c39c 9d001a             	sta FI_MLIPFX,x
  4594  c39f ca                 	dex
  4595  c3a0 ca                 	dex
  4596  c3a1 10f6               	bpl -
  4597  c3a3 adb41c             .go	lda FI_FULL		; the path, without its final /
  4598  c3a6 29ff00             	and #$00ff
  4599  c3a9 3a                 	dec
  4600  c3aa 8528               	sta fit0
  4601  c3ac a20000             	ldx #0
  4602  c3af e428               -	cpx fit0
  4603  c3b1 f009               	beq +
  4604  c3b3 bdb51c             	lda FI_FULL+1,x
  4605  c3b6 20e0c6             	jsr fiputc
  4606  c3b9 e8                 	inx
  4607  c3ba 80f3               	bra -
  4608  c3bc 20edc6             +	jsr ficr
  4609  c3bf 20edc6             	jsr ficr
  4610  c3c2 a933cb             	lda #fihdr80
  4611  c3c5 a624               	ldx fishort
  4612  c3c7 f003               	beq +
  4613  c3c9 a985cb             	lda #fihdr40
  4614  c3cc 2003c7             +	jsr fiputs
  4615  c3cf 20edc6             	jsr ficr
  4616  c3d2 a9b41c             	lda #FI_FULL		; OPEN
  4617  c3d5 8d511c             	sta FI_PARM+1
  4618  c3d8 9c531c             	stz FI_PARM+3
  4619  c3db a900a0             	lda #FI_IOBUF & $ffff
  4620  c3de 8d541c             	sta FI_PARM+4
  4621  c3e1 a91700             	lda #FI_IOBUF >> 16
  4622  c3e4 8d561c             	sta FI_PARM+6
  4623  c3e7 e220               	+A8
  4624  c3e9 a903               	lda #3
  4625  c3eb 8d501c             	sta FI_PARM
  4626  c3ee c220               	+A16
  4627  c3f0 2200a11dc8501c00   	+MLI $c8
  4628  c3f8 9001               	bcc +
  4629  c3fa 60                 	rts
  4630  c3fb ad571c             +	lda FI_PARM+7
  4631  c3fe 29ff00             	and #$00ff
  4632  c401 8526               	sta firef
  4633  c403 a90100             	lda #1
  4634  c406 851c               	sta fifirst
  4635  c408 a9001e             .rd	lda #FI_DIRBLK		; READ a block
  4636  c40b 8d521c             	sta FI_PARM+2
  4637  c40e 9c541c             	stz FI_PARM+4
  4638  c411 a90002             	lda #512
  4639  c414 8d551c             	sta FI_PARM+5
  4640  c417 e220               	+A8
  4641  c419 a904               	lda #4
  4642  c41b 8d501c             	sta FI_PARM
  4643  c41e a526               	lda firef
  4644  c420 8d511c             	sta FI_PARM+1
  4645  c423 c220               	+A16
  4646  c425 2200a11dca501c00   	+MLI $ca
  4647  c42d 900b               	bcc +
  4648  c42f c94c00             	cmp #$4c		; the end; any other error is returned
  4649  c432 f042               	beq .end
  4650  c434 48                 	pha
  4651  c435 2016c5             	jsr .close
  4652  c438 68                 	pla
  4653  c439 60                 	rts
  4654  c43a ad571c             +	lda FI_PARM+7
  4655  c43d c90002             	cmp #512
  4656  c440 d034               	bne .end
  4657  c442 a90100             	lda #1
  4658  c445 8520               	sta fie
  4659  c447 a9041e             	lda #FI_DIRBLK+4
  4660  c44a 851e               	sta fient
  4661  c44c a51c               	lda fifirst
  4662  c44e f007               	beq .e
  4663  c450 e620               	inc fie
  4664  c452 a92b1e             	lda #FI_DIRBLK+4+39
  4665  c455 851e               	sta fient
  4666  c457 b21e               .e	lda (fient)
  4667  c459 29f000             	and #$00f0
  4668  c45c f003               	beq +
  4669  c45e 202dc5             	jsr ficatent
  4670  c461 a51e               +	lda fient
  4671  c463 18                 	clc
  4672  c464 692700             	adc #39
  4673  c467 851e               	sta fient
  4674  c469 e620               	inc fie
  4675  c46b a520               	lda fie
  4676  c46d c90e00             	cmp #14
  4677  c470 d0e5               	bne .e
  4678  c472 641c               	stz fifirst
  4679  c474 8092               	bra .rd
  4680  c476 2016c5             .end	jsr .close
  4681  c479 e220               	+A8			; the volume: "/" and the first name of the path
  4682  c47b a20100             	ldx #1
  4683  c47e bdb41c             -	lda FI_FULL,x
  4684  c481 9d481d             	sta FI_VOLP,x
  4685  c484 e8                 	inx
  4686  c485 e01100             	cpx #17
  4687  c488 f007               	beq +
  4688  c48a bdb41c             	lda FI_FULL,x
  4689  c48d c92f               	cmp #'/'
  4690  c48f d0ed               	bne -
  4691  c491 ca                 +	dex
  4692  c492 8a                 	txa
  4693  c493 8d481d             	sta FI_VOLP
  4694  c496 c220               	+A16
  4695  c498 a9481d             	lda #FI_VOLP		; GET_FILE_INFO
  4696  c49b 8d511c             	sta FI_PARM+1
  4697  c49e 9c531c             	stz FI_PARM+3
  4698  c4a1 e220               	+A8
  4699  c4a3 a90a               	lda #$0a
  4700  c4a5 8d501c             	sta FI_PARM
  4701  c4a8 c220               	+A16
  4702  c4aa 2200a11dc4501c00   	+MLI $c4
  4703  c4b2 9001               	bcc +
  4704  c4b4 60                 	rts
  4705  c4b5 20edc6             +	jsr ficr
  4706  c4b8 a524               	lda fishort
  4707  c4ba d01d               	bne .short
  4708  c4bc a9accb2003c7       	+PUTS fifree80
  4709  c4c2 20fbc4             	jsr .free
  4710  c4c5 a9b9cb2003c7       	+PUTS fiused80
  4711  c4cb 2004c5             	jsr .used
  4712  c4ce a9cbcb2003c7       	+PUTS fitotal80
  4713  c4d4 2009c5             	jsr .total
  4714  c4d7 801b               	bra .done
  4715  c4d9 a9decb2003c7       .short	+PUTS fifree40
  4716  c4df 20fbc4             	jsr .free
  4717  c4e2 a9e4cb2003c7       	+PUTS fiused40
  4718  c4e8 2004c5             	jsr .used
  4719  c4eb a9ebcb2003c7       	+PUTS fitotal40
  4720  c4f1 2009c5             	jsr .total
  4721  c4f4 20edc6             .done	jsr ficr
  4722  c4f7 a90000             	lda #0
  4723  c4fa 60                 	rts
  4724  c4fb ad561c             .free	lda FI_PARM+6		; total - used
  4725  c4fe 38                 	sec
  4726  c4ff ed591c             	sbc FI_PARM+9
  4727  c502 8008               	bra .n5
  4728  c504 ad591c             .used	lda FI_PARM+9
  4729  c507 8003               	bra .n5
  4730  c509 ad561c             .total	lda FI_PARM+6
  4731  c50c 8504               .n5	sta finum
  4732  c50e 6406               	stz finum+2
  4733  c510 a90500             	lda #5
  4734  c513 4c54c7             	jmp fiputdec
  4735  c516 e220               .close	+A8			; CLOSE
  4736  c518 a901               	lda #1
  4737  c51a 8d501c             	sta FI_PARM
  4738  c51d a526               	lda firef
  4739  c51f 8d511c             	sta FI_PARM+1
  4740  c522 c220               	+A16
  4741  c524 2200a11dcc501c00   	+MLI $cc
  4742  c52c 60                 	rts
  4743                          
  4744                          	!zone ficatent
  4745                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
  4746  c52d a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
  4747  c530 b11e               	lda (fient),y
  4748  c532 290200             	and #$0002
  4749  c535 f003               	beq +
  4750  c537 a9f6ff             	lda #' '-'*'
  4751  c53a 18                 +	clc
  4752  c53b 692a00             	adc #'*'
  4753  c53e 20e0c6             	jsr fiputc
  4754  c541 b21e               	lda (fient)		; the name
  4755  c543 290f00             	and #$000f
  4756  c546 8528               	sta fit0
  4757  c548 a00100             	ldy #1
  4758  c54b b11e               -	lda (fient),y
  4759  c54d 20e0c6             	jsr fiputc
  4760  c550 c428               	cpy fit0
  4761  c552 c8                 	iny
  4762  c553 90f6               	bcc -
  4763  c555 a91000             	lda #16
  4764  c558 38                 	sec
  4765  c559 e528               	sbc fit0
  4766  c55b aa                 	tax
  4767  c55c 20f2c6             	jsr fispaces
  4768  c55f a01000             	ldy #$10		; the type
  4769  c562 b11e               	lda (fient),y
  4770  c564 29ff00             	and #$00ff
  4771  c567 8522               	sta fiet
  4772  c569 2003c6             	jsr fitypename
  4773  c56c a92000             	lda #' '
  4774  c56f 20e0c6             	jsr fiputc
  4775  c572 a01300             	ldy #$13		; blocks
  4776  c575 b11e               	lda (fient),y
  4777  c577 8504               	sta finum
  4778  c579 6406               	stz finum+2
  4779  c57b a90600             	lda #6
  4780  c57e 2054c7             	jsr fiputdec
  4781  c581 a524               	lda fishort
  4782  c583 f00f               	beq +
  4783  c585 a92000             	lda #' '
  4784  c588 20e0c6             	jsr fiputc
  4785  c58b a02100             	ldy #$21
  4786  c58e 2037c6             	jsr fidatetext
  4787  c591 4cedc6             	jmp ficr
  4788  c594 a20200             +	ldx #2
  4789  c597 20f2c6             	jsr fispaces
  4790  c59a a02100             	ldy #$21		; modified
  4791  c59d 2037c6             	jsr fidatetext
  4792  c5a0 a20200             	ldx #2
  4793  c5a3 20f2c6             	jsr fispaces
  4794  c5a6 a01800             	ldy #$18		; created
  4795  c5a9 2037c6             	jsr fidatetext
  4796  c5ac a92000             	lda #' '
  4797  c5af 20e0c6             	jsr fiputc
  4798  c5b2 a01500             	ldy #$15		; the end of file
  4799  c5b5 b11e               	lda (fient),y
  4800  c5b7 8504               	sta finum
  4801  c5b9 c8                 	iny
  4802  c5ba c8                 	iny
  4803  c5bb b11e               	lda (fient),y
  4804  c5bd 29ff00             	and #$00ff
  4805  c5c0 8506               	sta finum+2
  4806  c5c2 a90800             	lda #8
  4807  c5c5 2054c7             	jsr fiputdec
  4808  c5c8 a01f00             	ldy #$1f
  4809  c5cb b11e               	lda (fient),y
  4810  c5cd 8528               	sta fit0
  4811  c5cf a522               	lda fiet
  4812  c5d1 c90400             	cmp #$04
  4813  c5d4 d014               	bne +
  4814  c5d6 a9f3cb2003c7       	+PUTS fircol
  4815  c5dc a528               	lda fit0
  4816  c5de 8504               	sta finum
  4817  c5e0 6406               	stz finum+2
  4818  c5e2 a90500             	lda #5
  4819  c5e5 2054c7             	jsr fiputdec
  4820  c5e8 8016               	bra .nl
  4821  c5ea c90600             +	cmp #$06
  4822  c5ed d011               	bne .nl
  4823  c5ef a9f8cb2003c7       	+PUTS fiacol
  4824  c5f5 a528               	lda fit0
  4825  c5f7 eb                 	xba
  4826  c5f8 201bc7             	jsr fihex8
  4827  c5fb a528               	lda fit0
  4828  c5fd 201bc7             	jsr fihex8
  4829  c600 4cedc6             .nl	jmp ficr
  4830                          
  4831                          	!zone fitypename
  4832                          fitypename			; the type fiet: its 3 letter name, or $hh
  4833  c603 a20000             	ldx #0
  4834  c606 bf2ccc1d           .l	lda+3 CBL+fitypes,x
  4835  c60a 29ff00             	and #$00ff
  4836  c60d c522               	cmp fiet
  4837  c60f f014               	beq .found
  4838  c611 e8                 	inx
  4839  c612 e8                 	inx
  4840  c613 e8                 	inx
  4841  c614 e8                 	inx
  4842  c615 e03800             	cpx #14*4
  4843  c618 d0ec               	bne .l
  4844  c61a a92400             	lda #'$'
  4845  c61d 20e0c6             	jsr fiputc
  4846  c620 a522               	lda fiet
  4847  c622 4c1bc7             	jmp fihex8
  4848  c625 a90300             .found	lda #3
  4849  c628 852a               	sta fit1
  4850  c62a e8                 -	inx
  4851  c62b bf2ccc1d           	lda+3 CBL+fitypes,x
  4852  c62f 20e0c6             	jsr fiputc
  4853  c632 c62a               	dec fit1
  4854  c634 d0f4               	bne -
  4855  c636 60                 	rts
  4856                          
  4857                          	!zone fidatetext
  4858                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
  4859  c637 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
  4860  c639 852e               	sta fidate
  4861  c63b c8                 	iny
  4862  c63c c8                 	iny
  4863  c63d b11e               	lda (fient),y
  4864  c63f 8530               	sta fitime
  4865  c641 a52e               	lda fidate
  4866  c643 d003               	bne +
  4867  c645 4ccfc6             .none0	jmp .none
  4868  c648 4a                 +	lsr
  4869  c649 4a                 	lsr
  4870  c64a 4a                 	lsr
  4871  c64b 4a                 	lsr
  4872  c64c 4a                 	lsr
  4873  c64d 290f00             	and #$000f
  4874  c650 f0f3               	beq .none0
  4875  c652 c90d00             	cmp #13
  4876  c655 b0ee               	bcs .none0
  4877  c657 852a               	sta fit1		; month
  4878  c659 a52e               	lda fidate
  4879  c65b 291f00             	and #$001f
  4880  c65e 2035c7             	jsr fidec2
  4881  c661 a92d00             	lda #'-'
  4882  c664 20e0c6             	jsr fiputc
  4883  c667 a52a               	lda fit1		; the month's name
  4884  c669 3a                 	dec
  4885  c66a 852c               	sta fit2
  4886  c66c 0a                 	asl
  4887  c66d 652c               	adc fit2
  4888  c66f aa                 	tax
  4889  c670 a90300             	lda #3
  4890  c673 852c               	sta fit2
  4891  c675 bf08cc1d           -	lda+3 CBL+fimonths,x
  4892  c679 20e0c6             	jsr fiputc
  4893  c67c e8                 	inx
  4894  c67d c62c               	dec fit2
  4895  c67f d0f4               	bne -
  4896  c681 a92d00             	lda #'-'
  4897  c684 20e0c6             	jsr fiputc
  4898  c687 a52e               	lda fidate
  4899  c689 eb                 	xba
  4900  c68a 4a                 	lsr
  4901  c68b 297f00             	and #$007f
  4902  c68e c96400             	cmp #100
  4903  c691 9003               	bcc +
  4904  c693 e96400             	sbc #100
  4905  c696 2035c7             +	jsr fidec2
  4906  c699 a524               	lda fishort
  4907  c69b f001               	beq +
  4908  c69d 60                 	rts
  4909  c69e a92000             +	lda #' '
  4910  c6a1 20e0c6             	jsr fiputc
  4911  c6a4 a530               	lda fitime
  4912  c6a6 eb                 	xba
  4913  c6a7 29ff00             	and #$00ff
  4914  c6aa c91800             -	cmp #24
  4915  c6ad 9005               	bcc +
  4916  c6af e91800             	sbc #24
  4917  c6b2 80f6               	bra -
  4918  c6b4 2035c7             +	jsr fidec2
  4919  c6b7 a93a00             	lda #':'
  4920  c6ba 20e0c6             	jsr fiputc
  4921  c6bd a530               	lda fitime
  4922  c6bf 29ff00             	and #$00ff
  4923  c6c2 c93c00             -	cmp #60
  4924  c6c5 9005               	bcc +
  4925  c6c7 e93c00             	sbc #60
  4926  c6ca 80f6               	bra -
  4927  c6cc 4c35c7             +	jmp fidec2
  4928  c6cf a9fecb2003c7       .none	+PUTS finodate
  4929  c6d5 a524               	lda fishort
  4930  c6d7 d006               	bne +
  4931  c6d9 a20600             	ldx #6
  4932  c6dc 4cf2c6             	jmp fispaces
  4933  c6df 60                 +	rts
  4934                          
  4935                          ; ---------------------------------------------------------------- output
  4936                          
  4937                          	!zone fiputc
  4938                          fiputc				; print A's low byte (A 8 or 16 bits)
  4939  c6e0 08                 	php
  4940  c6e1 e220               	+A8
  4941  c6e3 8f12fc1b           	sta FI_CHAROUT
  4942  c6e7 8f13fc1b           	sta FI_REGISTER
  4943  c6eb 28                 	plp
  4944  c6ec 60                 	rts
  4945                          	!al
  4946                          
  4947  c6ed a90d00             ficr	lda #$0d
  4948  c6f0 80ee               	bra fiputc
  4949                          
  4950                          fispaces			; X spaces (none if X is 0 or negative)
  4951  c6f2 e00000             	cpx #0
  4952  c6f5 f00b               	beq +
  4953  c6f7 3009               	bmi +
  4954  c6f9 a92000             	lda #' '
  4955  c6fc 20e0c6             	jsr fiputc
  4956  c6ff ca                 	dex
  4957  c700 80f0               	bra fispaces
  4958  c702 60                 +	rts
  4959                          
  4960                          fiputs				; print the string at A (this bank, 0 ended)
  4961  c703 8500               	sta fisp
  4962  c705 a91d00             	lda #CBL >> 16
  4963  c708 8502               	sta fisp+2
  4964  c70a a00000             	ldy #0
  4965  c70d b700               -	lda [fisp],y
  4966  c70f 29ff00             	and #$00ff
  4967  c712 f006               	beq +
  4968  c714 20e0c6             	jsr fiputc
  4969  c717 c8                 	iny
  4970  c718 80f3               	bra -
  4971  c71a 60                 +	rts
  4972                          
  4973                          fihex8				; A's low byte in hex
  4974  c71b 48                 	pha
  4975  c71c 4a                 	lsr
  4976  c71d 4a                 	lsr
  4977  c71e 4a                 	lsr
  4978  c71f 4a                 	lsr
  4979  c720 2024c7             	jsr fihexdig
  4980  c723 68                 	pla
  4981                          fihexdig			; the hex digit for A's low 4 bits
  4982  c724 290f00             	and #$000f
  4983  c727 c90a00             	cmp #10
  4984  c72a 9003               	bcc +
  4985  c72c 690600             	adc #6
  4986  c72f 693000             +	adc #'0'
  4987  c732 4ce0c6             	jmp fiputc
  4988                          
  4989                          fidec2				; A (0-99) as two digits
  4990  c735 a20000             	ldx #0
  4991  c738 c90a00             -	cmp #10
  4992  c73b 9006               	bcc +
  4993  c73d e90a00             	sbc #10
  4994  c740 e8                 	inx
  4995  c741 80f5               	bra -
  4996  c743 48                 +	pha
  4997  c744 8a                 	txa
  4998  c745 18                 	clc
  4999  c746 693000             	adc #'0'
  5000  c749 20e0c6             	jsr fiputc
  5001  c74c 68                 	pla
  5002  c74d 18                 	clc
  5003  c74e 693000             	adc #'0'
  5004  c751 4ce0c6             	jmp fiputc
  5005                          
  5006                          	!zone fiputdec
  5007                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
  5008  c754 8514               	sta fiwidth
  5009  c756 a20000             	ldx #0
  5010  c759 2085c7             -	jsr fidiv10
  5011  c75c 9508               	sta fidigs,x
  5012  c75e e8                 	inx
  5013  c75f a504               	lda finum
  5014  c761 0506               	ora finum+2
  5015  c763 d0f4               	bne -
  5016  c765 862c               	stx fit2
  5017  c767 a514               	lda fiwidth
  5018  c769 38                 	sec
  5019  c76a e52c               	sbc fit2
  5020  c76c aa                 	tax
  5021  c76d 20f2c6             	jsr fispaces
  5022  c770 a62c               	ldx fit2
  5023  c772 ca                 -	dex
  5024  c773 b508               	lda fidigs,x
  5025  c775 29ff00             	and #$00ff
  5026  c778 18                 	clc
  5027  c779 693000             	adc #'0'
  5028  c77c 20e0c6             	jsr fiputc
  5029  c77f e00000             	cpx #0
  5030  c782 d0ee               	bne -
  5031  c784 60                 	rts
  5032                          
  5033                          fidiv10				; finum /= 10, A = the remainder
  5034  c785 a90000             	lda #0
  5035  c788 a02000             	ldy #32
  5036  c78b 0604               -	asl finum
  5037  c78d 2606               	rol finum+2
  5038  c78f 2a                 	rol
  5039  c790 c90a00             	cmp #10
  5040  c793 9005               	bcc +
  5041  c795 e90a00             	sbc #10
  5042  c798 e604               	inc finum
  5043  c79a 88                 +	dey
  5044  c79b d0ee               	bne -
  5045  c79d 60                 	rts
  5046                          
  5047                          ; ---------------------------------------------------------------- input
  5048                          
  5049                          	!zone figetline
  5050                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
  5051  c79e a20000             	ldx #0
  5052  c7a1 e220               .l	+A8
  5053  c7a3 af00fc1b           	lda FI_KEYQ_SIZE
  5054  c7a7 f0f8               	beq .l
  5055  c7a9 af01fc1b           	lda FI_KEYQ_WAITING
  5056  c7ad 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  5057  c7b1 c90d               	cmp #$0d
  5058  c7b3 f02d               	beq .cr
  5059  c7b5 c908               	cmp #$08
  5060  c7b7 f012               	beq .bs
  5061  c7b9 c920               	cmp #$20
  5062  c7bb 90e4               	bcc .l
  5063  c7bd e04600             	cpx #70
  5064  c7c0 b0df               	bcs .l
  5065  c7c2 9d001c             	sta FI_LINE,x
  5066  c7c5 20e0c6             	jsr fiputc
  5067  c7c8 e8                 	inx
  5068  c7c9 80d6               	bra .l
  5069  c7cb e00000             .bs	cpx #0
  5070  c7ce f0d1               	beq .l
  5071  c7d0 a908               	lda #$08
  5072  c7d2 20e0c6             	jsr fiputc
  5073  c7d5 a920               	lda #' '
  5074  c7d7 20e0c6             	jsr fiputc
  5075  c7da a908               	lda #$08
  5076  c7dc 20e0c6             	jsr fiputc
  5077  c7df ca                 	dex
  5078  c7e0 80bf               	bra .l
  5079  c7e2 a900               .cr	lda #0
  5080  c7e4 9d001c             	sta FI_LINE,x
  5081  c7e7 c220               	+A16
  5082  c7e9 4cedc6             	jmp ficr
  5083                          
  5084                          ; ---------------------------------------------------------------- text
  5085                          
  5086  c7ec 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
  5087  c803 46494c45523e00     fiprompt	!tx "FILER>", 0
  5088  c80a 4f20202020202020...fihelp		!tx "O                volumes online", $0d
  5089  c82a 50205b706174685d...		!tx "P [path]         set the prefix (P alone shows it)", $0d
  5090  c85d 43205b706174685d...		!tx "C [path]         catalog (the prefix if no path)", $0d
  5091  c88e 4420706174682020...		!tx "D path           delete a file or an empty directory", $0d
  5092  c8c3 52206f6c64206e65...		!tx "R old new        rename (in the same directory)", $0d
  5093  c8f3 4d20706174682020...		!tx "M path           make a directory", $0d
  5094  c915 434f2066726f6d20...		!tx "CO from to       copy a file", $0d
  5095  c932 5320706174682061...		!tx "S path addr len [TYPE=xx]", $0d
  5096  c94c 2020202020202020...		!tx "                 save memory to a file (hex; BIN if no type)", $0d
  5097  c989 2020202020202020...		!tx "                 (types: hex, or TXT BIN BAS SYS DIR VAR REL ...)", $0d
  5098  c9cb 4c20706174682061...		!tx "L path addr      load a file into memory (hex)", $0d
  5099  c9fa 5420706174682074...		!tx "T path type      change a file's type", $0d
  5100  ca20 5459504520706174...		!tx "TYPE path        show a file as text", $0d
  5101  ca45 4820706174682020...		!tx "H path           show a file in hex (HEXDUMP)", $0d
  5102  ca73 5120202020202020...		!tx "Q                quit", $0d
  5103  ca89 3f20202020202020...		!tx "?                these commands", $0d, 0
  5104  caaa 3f0d00             fiq		!tx "?", $0d, 0
  5105  caad 44656c6574652000   fidelq		!tx "Delete ", 0
  5106  cab5 2028592f4e293f20...fiynq		!tx " (Y/N)? ", 0
  5107  cabe 4c6f616465642024...filoaded	!tx "Loaded $", 0
  5108  cac7 2062797465732061...fibytesat	!tx " bytes at $", 0
  5109  cad3 545950453d         fitypeeq	!tx "TYPE="
  5110  cad8 2d2d207072657373...fimore		!tx "-- press space to continue --", 0
  5111  caf6 202d2000           fidash		!tx " - ", 0
  5112  cafa 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
  5113  cb17 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
  5114  cb22 286572726f722024...fierrpar	!tx "(error $", 0
  5115  cb2b 4572726f72202400   fierrtxt	!tx "Error $", 0
  5116  cb33 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
  5117  cb85 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
  5118  cbac 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
  5119  cbb9 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
  5120  cbcb 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
  5121  cbde 465245453a00       fifree40	!tx "FREE:", 0
  5122  cbe4 20555345443a00     fiused40	!tx " USED:", 0
  5123  cbeb 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
  5124  cbf3 2020523d00         fircol		!tx "  R=", 0
  5125  cbf8 2020413d2400       fiacol		!tx "  A=$", 0
  5126  cbfe 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
  5127  cc08 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
  5128  cc2c 04                 fitypes		!byte $04
  5129  cc2d 545854             		!tx "TXT"
  5130  cc30 06                 		!byte $06
  5131  cc31 42494e             		!tx "BIN"
  5132  cc34 0f                 		!byte $0f
  5133  cc35 444952             		!tx "DIR"
  5134  cc38 19                 		!byte $19
  5135  cc39 414442             		!tx "ADB"
  5136  cc3c 1a                 		!byte $1a
  5137  cc3d 415750             		!tx "AWP"
  5138  cc40 1b                 		!byte $1b
  5139  cc41 415350             		!tx "ASP"
  5140  cc44 ef                 		!byte $ef
  5141  cc45 504153             		!tx "PAS"
  5142  cc48 f0                 		!byte $f0
  5143  cc49 434d44             		!tx "CMD"
  5144  cc4c fa                 		!byte $fa
  5145  cc4d 494e54             		!tx "INT"
  5146  cc50 fb                 		!byte $fb
  5147  cc51 495652             		!tx "IVR"
  5148  cc54 fc                 		!byte $fc
  5149  cc55 424153             		!tx "BAS"
  5150  cc58 fd                 		!byte $fd
  5151  cc59 564152             		!tx "VAR"
  5152  cc5c fe                 		!byte $fe
  5153  cc5d 52454c             		!tx "REL"
  5154  cc60 ff                 		!byte $ff
  5155  cc61 535953             		!tx "SYS"
  5156                          fitypesend
  5157  cc64 27                 fierrtab	!byte $27
  5158  cc65 492f4f206572726f...		!tx "I/O error", 0
  5159  cc6f 28                 		!byte $28
  5160  cc70 6e6f206465766963...		!tx "no device", 0
  5161  cc7a 2b                 		!byte $2b
  5162  cc7b 7772697465207072...		!tx "write protected", 0
  5163  cc8b 40                 		!byte $40
  5164  cc8c 696e76616c696420...		!tx "invalid pathname", 0
  5165  cc9d 42                 		!byte $42
  5166  cc9e 746f6f206d616e79...		!tx "too many files open", 0
  5167  ccb2 43                 		!byte $43
  5168  ccb3 696e76616c696420...		!tx "invalid reference number", 0
  5169  cccc 44                 		!byte $44
  5170  cccd 70617468206e6f74...		!tx "path not found", 0
  5171  ccdc 45                 		!byte $45
  5172  ccdd 766f6c756d65206e...		!tx "volume not found", 0
  5173  ccee 46                 		!byte $46
  5174  ccef 66696c65206e6f74...		!tx "file not found", 0
  5175  ccfe 47                 		!byte $47
  5176  ccff 6475706c69636174...		!tx "duplicate file name", 0
  5177  cd13 48                 		!byte $48
  5178  cd14 6469736b2066756c...		!tx "disk full", 0
  5179  cd1e 49                 		!byte $49
  5180  cd1f 766f6c756d652064...		!tx "volume directory full", 0
  5181  cd35 4a                 		!byte $4a
  5182  cd36 66696c6520747970...		!tx "file type mismatch", 0
  5183  cd49 4b                 		!byte $4b
  5184  cd4a 756e737570706f72...		!tx "unsupported storage type", 0
  5185  cd63 4c                 		!byte $4c
  5186  cd64 656e64206f662066...		!tx "end of file", 0
  5187  cd70 4d                 		!byte $4d
  5188  cd71 706f736974696f6e...		!tx "position out of range", 0
  5189  cd87 4e                 		!byte $4e
  5190  cd88 6163636573732065...		!tx "access error", 0
  5191  cd95 50                 		!byte $50
  5192  cd96 66696c6520697320...		!tx "file is open", 0
  5193  cda3 52                 		!byte $52
  5194  cda4 6e6f742061205072...		!tx "not a ProDOS volume", 0
  5195  cdb8 56                 		!byte $56
  5196  cdb9 6261642062756666...		!tx "bad buffer address", 0
  5197  cdcc 5a                 		!byte $5a
  5198  cdcd 64616d6167656420...		!tx "damaged volume", 0
  5199  cddc 00                 		!byte 0
  5200  cddd 6572726f7200       		!tx "error", 0
  5201                          
  5202                          	!zone core_end
  5203                          core_end
