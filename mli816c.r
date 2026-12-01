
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
  3124                          ; $17A400-$17A7FF (BASIC's SAVE/LOAD one) and its data at $17A800-$17B7FF.
  3125                          
  3126                          FIDP		= $1200
  3127                          FI_LINE		= $1c00			; the command line (up to 70 characters, 0 ended)
  3128                          FI_PARM		= $1c50			; the MLI parameter table (32 bytes)
  3129                          FI_MLIPFX	= PREFIX			; the MLI's own prefix (66)
  3130                          FI_SAVEPFX	= $1c70			; the prefix, kept while CATALOG changes it (66)
  3131                          FI_FULL		= $1cb4			; the full path of the directory being catalogued (66)
  3132                          FI_ARG		= $1d00			; the command's argument, counted (up to 70: a line's 70
  3133                          					; characters, less the command)
  3134                          FI_VOLP		= $1d48			; "/VOL", counted (18)
  3135                          FI_ARG2		= $1d60			; R, CO: the second name; S, L, T: the path (counted, 70)
  3136                          FI_INFO		= $1db0			; CO, S, L, T: GET_FILE_INFO's table (19)
  3137                          FI_DIRBLK	= $1e00			; a directory block (512)
  3138                          FI_IOBUF	= $17a000		; the open directory's I/O buffer (1024); ON_LINE's buffer;
  3139                          					; the file's I/O buffer in CO (the source), S and L
  3140                          FI_IOBUF2	= $17a400		; CO: the copy's I/O buffer (1024; BASIC's SAVE/LOAD one)
  3141                          FI_KBUF		= $17a800		; CO: the data, FIBUFSZ bytes at a time
  3142                          FIBUFSZ		= 4096
  3143                          
  3144                          FI_KEYQ_SIZE	= $1bfc00
  3145                          FI_KEYQ_WAITING	= $1bfc01
  3146                          FI_KEYQ_DEQUEUE	= $1bfc02
  3147                          FI_CHAROUT	= $1bfc12
  3148                          FI_REGISTER	= $1bfc13
  3149                          FI_VIDMODE	= $1bfc20
  3150                          
  3151                          ; direct page ($1200)
  3152                          fisp		= $00			; (3+1) puts: the string
  3153                          finum		= $04			; (4) putdec: the number
  3154                          fidigs		= $08			; (12) its digits
  3155                          fiwidth		= $14
  3156                          ficpath		= $16			; (3+1) CATALOG: the path (0: the prefix)
  3157                          fierr		= $1a
  3158                          fifirst		= $1c
  3159                          fient		= $1e			; an entry (bank 0)
  3160                          fie		= $20
  3161                          fiet		= $22
  3162                          fishort		= $24			; 40 column mode: the short catalog
  3163                          firef		= $26
  3164                          fit0		= $28
  3165                          fit1		= $2a
  3166                          fit2		= $2c
  3167                          fidate		= $2e
  3168                          fitime		= $30
  3169                          ficmd		= $32
  3170                          ficmd2		= $34			; the command's second letter (only O matters: CO = COPY)
  3171                          finct		= $36			; S, L, T: how many numbers there were
  3172                          fiaddr		= $38			; (4) S, L: the address (the first number)
  3173                          filen		= $3c			; (4) and the length (the second; L: the file's)
  3174                          fitype		= $40			; S, T: the file type (TYPE=xx; S: $06 if none)
  3175                          fihastype	= $42			; nonzero if there was a TYPE=
  3176                          fiv		= $44			; (4) the number being read
  3177                          fikref1		= $48			; CO, S, L: the ref_nums open (0: none): the source (L: the
  3178                          fikref2		= $4a			; file), and the copy (S: the file)
  3179                          fitop		= $4c			; (4) fiaddr + filen
  3180                          fiptr		= $50			; (4) READ/WRITE: where the next piece goes (comes from)
  3181                          firest		= $54			; (4) and how much is left
  3182                          fikerr		= $58			; ficlose: the first error
  3183                          
  3184                          !macro MLI .call {			; an MLI call with FI_PARM: carry set and A = the error
  3185                          	jsl CBL+core_mli
  3186                          	!byte .call
  3187                          	!24 FI_PARM
  3188                          }
  3189                          !macro PUTS .s {
  3190                          	lda #.s
  3191                          	jsr fiputs
  3192                          }
  3193                          
  3194                          ; ---------------------------------------------------------------- the ROM filer
  3195                          
  3196                          	!zone fifiler
  3197                          fifiler				; JSL here (native mode): the filer's command line, until Q
  3198  b778 08                 	php
  3199  b779 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  3200  b77b da                 	phx
  3201  b77c 5a                 	phy
  3202  b77d 0b                 	phd
  3203  b77e 8b                 	phb
  3204  b77f a90012             	lda #FIDP
  3205  b782 5b                 	tcd
  3206  b783 f40000             	pea $0000
  3207  b786 ab                 	plb
  3208  b787 ab                 	plb
  3209  b788 a9fac42011c4       	+PUTS fibanner
  3210  b78e a911c52011c4       .cmd	+PUTS fiprompt
  3211  b794 20acc4             	jsr figetline
  3212  b797 e220               	+A8			; the command: its first letter, then the argument (anything
  3213  b799 a20000             	ldx #0			; after the first space)
  3214  b79c bd001c             -	lda FI_LINE,x
  3215  b79f c920               	cmp #' '
  3216  b7a1 d003               	bne +
  3217  b7a3 e8                 	inx
  3218  b7a4 80f6               	bra -
  3219  b7a6 c961               +	cmp #'a'
  3220  b7a8 9006               	bcc +
  3221  b7aa c97b               	cmp #'z'+1
  3222  b7ac b002               	bcs +
  3223  b7ae e91f               	sbc #$1f
  3224  b7b0 8532               +	sta ficmd
  3225  b7b2 6433               	stz ficmd+1
  3226  b7b4 48                 	pha
  3227  b7b5 bd011c             	lda FI_LINE+1,x		; the second letter: only O matters (o and O, and nothing
  3228  b7b8 29df               	and #$df		; else, AND $DF to O)
  3229  b7ba 8534               	sta ficmd2
  3230  b7bc 6435               	stz ficmd2+1
  3231  b7be 68                 	pla
  3232  b7bf c900               	cmp #0
  3233  b7c1 f016               	beq .arg
  3234  b7c3 bd001c             -	lda FI_LINE,x
  3235  b7c6 f011               	beq .arg
  3236  b7c8 c920               	cmp #' '
  3237  b7ca f003               	beq +
  3238  b7cc e8                 	inx
  3239  b7cd 80f4               	bra -
  3240                          +
  3241  b7cf bd001c             -	lda FI_LINE,x
  3242  b7d2 c920               	cmp #' '
  3243  b7d4 d003               	bne .arg
  3244  b7d6 e8                 	inx
  3245  b7d7 80f6               	bra -
  3246  b7d9 a00000             .arg	ldy #0
  3247  b7dc bd001c             -	lda FI_LINE,x
  3248  b7df f007               	beq +
  3249  b7e1 c8                 	iny
  3250  b7e2 99001d             	sta FI_ARG,y
  3251  b7e5 e8                 	inx
  3252  b7e6 80f4               	bra -
  3253                          +
  3254  b7e8 c00000             -	cpy #0			; (trailing spaces off)
  3255  b7eb f00a               	beq +
  3256  b7ed b9001d             	lda FI_ARG,y
  3257  b7f0 c920               	cmp #' '
  3258  b7f2 d003               	bne +
  3259  b7f4 88                 	dey
  3260  b7f5 80f1               	bra -
  3261  b7f7 98                 +	tya
  3262  b7f8 8d001d             	sta FI_ARG
  3263  b7fb c220               	+A16
  3264  b7fd a532               	lda ficmd
  3265  b7ff f08d               	beq .cmd
  3266  b801 c94f00             	cmp #'O'
  3267  b804 d006               	bne +
  3268  b806 2088b8             	jsr fionline
  3269  b809 4c8eb7             	jmp .cmd
  3270  b80c c95000             +	cmp #'P'
  3271  b80f d006               	bne +
  3272  b811 2031b9             	jsr fiprefix
  3273  b814 4c8eb7             	jmp .cmd
  3274  b817 c94300             +	cmp #'C'
  3275  b81a d013               	bne ++
  3276  b81c a634               	ldx ficmd2		; CO...: COPY; C, CA...: catalog
  3277  b81e e04f00             	cpx #'O'
  3278  b821 d006               	bne +
  3279  b823 2022ba             	jsr ficopycmd
  3280  b826 4c8eb7             	jmp .cmd
  3281  b829 209db9             +	jsr ficcmd
  3282  b82c 4c8eb7             	jmp .cmd
  3283  b82f c94400             ++	cmp #'D'
  3284  b832 d006               	bne +
  3285  b834 209eba             	jsr fidelete
  3286  b837 4c8eb7             	jmp .cmd
  3287  b83a c95200             +	cmp #'R'
  3288  b83d d006               	bne +
  3289  b83f 20fbb9             	jsr firename
  3290  b842 4c8eb7             	jmp .cmd
  3291  b845 c95300             +	cmp #'S'
  3292  b848 d006               	bne +
  3293  b84a 202cba             	jsr fisavecmd
  3294  b84d 4c8eb7             	jmp .cmd
  3295  b850 c94c00             +	cmp #'L'
  3296  b853 d006               	bne +
  3297  b855 2072ba             	jsr filoadcmd
  3298  b858 4c8eb7             	jmp .cmd
  3299  b85b c95400             +	cmp #'T'
  3300  b85e d006               	bne +
  3301  b860 204aba             	jsr fitypecmd
  3302  b863 4c8eb7             	jmp .cmd
  3303  b866 c93f00             +	cmp #'?'
  3304  b869 d009               	bne +
  3305  b86b a918c52011c4       	+PUTS fihelp
  3306  b871 4c8eb7             	jmp .cmd
  3307  b874 c95100             +	cmp #'Q'
  3308  b877 f009               	beq .quit
  3309  b879 a935c72011c4       	+PUTS fiunknown
  3310  b87f 4c8eb7             	jmp .cmd
  3311  b882 ab                 .quit	plb
  3312  b883 2b                 	pld
  3313  b884 7a                 	ply
  3314  b885 fa                 	plx
  3315  b886 28                 	plp
  3316  b887 6b                 	rtl
  3317                          
  3318                          	!zone fionline
  3319                          fionline			; O: the volumes online
  3320  b888 a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
  3321  b88b a90000             	lda #0			; device 0 with an error starts with one too)
  3322  b88e 9f00a017           -	sta FI_IOBUF,x
  3323  b892 ca                 	dex
  3324  b893 ca                 	dex
  3325  b894 10f8               	bpl -
  3326  b896 e220               	+A8
  3327  b898 a902               	lda #2
  3328  b89a 8d501c             	sta FI_PARM
  3329  b89d 9c511c             	stz FI_PARM+1
  3330  b8a0 c220               	+A16
  3331  b8a2 a900a0             	lda #FI_IOBUF & $ffff
  3332  b8a5 8d521c             	sta FI_PARM+2
  3333  b8a8 a91700             	lda #FI_IOBUF >> 16
  3334  b8ab 8d541c             	sta FI_PARM+4
  3335  b8ae 2200a11dc5501c00   	+MLI $c5
  3336  b8b6 9003               	bcc +
  3337  b8b8 4cb7b9             	jmp fierror
  3338  b8bb a20000             +	ldx #0
  3339  b8be a91000             	lda #16
  3340  b8c1 852a               	sta fit1
  3341  b8c3 bf00a017           .rec	lda FI_IOBUF,x
  3342  b8c7 29ff00             	and #$00ff
  3343  b8ca d00a               	bne +
  3344  b8cc bf01a017           	lda FI_IOBUF+1,x
  3345  b8d0 29ff00             	and #$00ff
  3346  b8d3 d001               	bne +
  3347  b8d5 60                 	rts
  3348  b8d6 8628               +	stx fit0
  3349  b8d8 bf00a017           	lda FI_IOBUF,x
  3350  b8dc 4a                 	lsr
  3351  b8dd 4a                 	lsr
  3352  b8de 4a                 	lsr
  3353  b8df 4a                 	lsr
  3354  b8e0 2032c4             	jsr fihexdig
  3355  b8e3 a92000             	lda #' '
  3356  b8e6 20eec3             	jsr fiputc
  3357  b8e9 20eec3             	jsr fiputc
  3358  b8ec a628               	ldx fit0
  3359  b8ee bf00a017           	lda FI_IOBUF,x
  3360  b8f2 290f00             	and #$000f
  3361  b8f5 f016               	beq .err
  3362  b8f7 852c               	sta fit2
  3363  b8f9 a92f00             	lda #'/'
  3364  b8fc 20eec3             	jsr fiputc
  3365  b8ff e8                 -	inx
  3366  b900 bf00a017           	lda FI_IOBUF,x
  3367  b904 20eec3             	jsr fiputc
  3368  b907 c62c               	dec fit2
  3369  b909 d0f4               	bne -
  3370  b90b 8015               	bra .nl
  3371  b90d a95dc72011c4       .err	+PUTS fierrpar
  3372  b913 a628               	ldx fit0
  3373  b915 bf01a017           	lda FI_IOBUF+1,x
  3374  b919 2029c4             	jsr fihex8
  3375  b91c a92900             	lda #')'
  3376  b91f 20eec3             	jsr fiputc
  3377  b922 20fbc3             .nl	jsr ficr
  3378  b925 a528               	lda fit0
  3379  b927 18                 	clc
  3380  b928 691000             	adc #16
  3381  b92b aa                 	tax
  3382  b92c c62a               	dec fit1
  3383  b92e d093               	bne .rec
  3384  b930 60                 	rts
  3385                          
  3386                          	!zone fiprefix
  3387                          fiprefix			; P [path]: set the prefix, or show it
  3388  b931 ad001d             	lda FI_ARG
  3389  b934 29ff00             	and #$00ff
  3390  b937 d028               	bne .set
  3391  b939 a9b41c             	lda #FI_FULL
  3392  b93c 206db9             	jsr figetpfx
  3393  b93f adb41c             	lda FI_FULL
  3394  b942 29ff00             	and #$00ff
  3395  b945 d007               	bne +
  3396  b947 a952c72011c4       	+PUTS finopfx
  3397  b94d 60                 	rts
  3398  b94e 8528               +	sta fit0
  3399  b950 a20000             	ldx #0
  3400  b953 bdb51c             -	lda FI_FULL+1,x
  3401  b956 20eec3             	jsr fiputc
  3402  b959 e8                 	inx
  3403  b95a e428               	cpx fit0
  3404  b95c d0f5               	bne -
  3405  b95e 4cfbc3             	jmp ficr
  3406  b961 a9001d             .set	lda #FI_ARG
  3407  b964 2085b9             	jsr fisetpfx
  3408  b967 9003               	bcc +
  3409  b969 4cb7b9             	jmp fierror
  3410  b96c 60                 +	rts
  3411                          
  3412                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
  3413  b96d 8d511c             	sta FI_PARM+1
  3414  b970 9c531c             	stz FI_PARM+3
  3415  b973 e220               	+A8
  3416  b975 a901               	lda #1
  3417  b977 8d501c             	sta FI_PARM
  3418  b97a c220               	+A16
  3419  b97c 2200a11dc7501c00   	+MLI $c7
  3420  b984 60                 	rts
  3421                          
  3422                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
  3423  b985 8d511c             	sta FI_PARM+1
  3424  b988 9c531c             	stz FI_PARM+3
  3425  b98b e220               	+A8
  3426  b98d a901               	lda #1
  3427  b98f 8d501c             	sta FI_PARM
  3428  b992 c220               	+A16
  3429  b994 2200a11dc6501c00   	+MLI $c6
  3430  b99c 60                 	rts
  3431                          
  3432                          	!zone ficcmd
  3433                          ficcmd				; C [path]: catalog
  3434  b99d 6416               	stz ficpath
  3435  b99f 6418               	stz ficpath+2
  3436  b9a1 ad001d             	lda FI_ARG
  3437  b9a4 29ff00             	and #$00ff
  3438  b9a7 f005               	beq +
  3439  b9a9 a9001d             	lda #FI_ARG
  3440  b9ac 8516               	sta ficpath
  3441  b9ae 204bc0             +	jsr fidocat
  3442  b9b1 f003               	beq +
  3443  b9b3 4cb7b9             	jmp fierror
  3444  b9b6 60                 +	rts
  3445                          
  3446                          	!zone fierror
  3447                          fierror				; "Error $xx: the message"
  3448  b9b7 29ff00             	and #$00ff
  3449  b9ba 8528               	sta fit0
  3450  b9bc a966c72011c4       	+PUTS fierrtxt
  3451  b9c2 a528               	lda fit0
  3452  b9c4 2029c4             	jsr fihex8
  3453  b9c7 a93a00             	lda #':'
  3454  b9ca 20eec3             	jsr fiputc
  3455  b9cd a92000             	lda #' '
  3456  b9d0 20eec3             	jsr fiputc
  3457  b9d3 a20000             	ldx #0
  3458  b9d6 bf9fc81d           .l	lda+3 CBL+fierrtab,x	; (code, message, 0) ..., 0
  3459  b9da 29ff00             	and #$00ff
  3460  b9dd f011               	beq .found			; (the end: "error")
  3461  b9df c528               	cmp fit0
  3462  b9e1 f00d               	beq .found
  3463  b9e3 e8                 -	inx
  3464  b9e4 bf9fc81d           	lda+3 CBL+fierrtab,x
  3465  b9e8 29ff00             	and #$00ff
  3466  b9eb d0f6               	bne -
  3467  b9ed e8                 	inx
  3468  b9ee 80e6               	bra .l
  3469  b9f0 8a                 .found	txa
  3470  b9f1 18                 	clc
  3471  b9f2 69a0c8             	adc #fierrtab+1
  3472  b9f5 2011c4             	jsr fiputs
  3473  b9f8 4cfbc3             	jmp ficr
  3474                          
  3475                          ; ---------------------------------------------------------------- D, R, CO, S, L, T
  3476                          
  3477                          firename			; R old new: rename (in the same directory)
  3478  b9fb 20fcba             	jsr fisplit
  3479  b9fe b043               	bcs fibad
  3480  ba00 a90200             	lda #2
  3481  ba03 8d501c             	sta FI_PARM
  3482  ba06 a9001d             	lda #FI_ARG
  3483  ba09 8d511c             	sta FI_PARM+1
  3484  ba0c 9c531c             	stz FI_PARM+3
  3485  ba0f a9601d             	lda #FI_ARG2
  3486  ba12 8d541c             	sta FI_PARM+4
  3487  ba15 9c561c             	stz FI_PARM+6
  3488  ba18 2200a11dc2501c00   	+MLI $c2
  3489  ba20 801b               	bra fidone
  3490                          
  3491                          ficopycmd			; CO from to: copy a file
  3492  ba22 20fcba             	jsr fisplit
  3493  ba25 b01c               	bcs fibad
  3494  ba27 20e4bd             	jsr ficopy
  3495  ba2a 8011               	bra fidone
  3496                          
  3497                          fisavecmd			; S path addr len [TYPE=xx]: save memory as a file (BIN)
  3498  ba2c 2049bb             	jsr fipathnums
  3499  ba2f b012               	bcs fibad
  3500  ba31 a536               	lda finct
  3501  ba33 c90200             	cmp #2
  3502  ba36 d00b               	bne fibad
  3503  ba38 208fbc             	jsr fibsave
  3504  ba3b 8000               	bra fidone
  3505                          
  3506  ba3d 9003               fidone	bcc +			; carry set: print the error in A
  3507  ba3f 4cb7b9             	jmp fierror
  3508  ba42 60                 +	rts
  3509                          
  3510  ba43 a907c72011c4       fibad	+PUTS fiq		; the wrong arguments
  3511  ba49 60                 	rts
  3512                          
  3513                          fitypecmd			; T path type: set a file's type (type: xx or TYPE=xx)
  3514  ba4a 2049bb             	jsr fipathnums
  3515  ba4d b0f4               	bcs fibad
  3516  ba4f a542               	lda fihastype
  3517  ba51 f006               	beq +
  3518  ba53 a536               	lda finct		; TYPE=xx, and no number
  3519  ba55 d0ec               	bne fibad
  3520  ba57 8014               	bra ++
  3521  ba59 a536               +	lda finct		; one number, $00-$FF
  3522  ba5b c90100             	cmp #1
  3523  ba5e d0e3               	bne fibad
  3524  ba60 a53a               	lda fiaddr+2
  3525  ba62 d0df               	bne fibad
  3526  ba64 a538               	lda fiaddr
  3527  ba66 c90001             	cmp #$0100
  3528  ba69 b0d8               	bcs fibad
  3529  ba6b 8540               	sta fitype
  3530  ba6d 20c7be             ++	jsr fisettype
  3531  ba70 80cb               	bra fidone
  3532                          
  3533                          filoadcmd			; L path addr: load a file into memory
  3534  ba72 2049bb             	jsr fipathnums
  3535  ba75 b0cc               	bcs fibad
  3536  ba77 a536               	lda finct
  3537  ba79 c90100             	cmp #1
  3538  ba7c d0c5               	bne fibad
  3539  ba7e 2036bd             	jsr fibload
  3540  ba81 b0ba               	bcs fidone
  3541  ba83 a91bc72011c4       	+PUTS filoaded		; "Loaded $LLLLLL bytes at $AAAAAA"
  3542  ba89 a23c00             	ldx #filen
  3543  ba8c 2080bc             	jsr fihex24
  3544  ba8f a924c72011c4       	+PUTS fibytesat
  3545  ba95 a23800             	ldx #fiaddr
  3546  ba98 2080bc             	jsr fihex24
  3547  ba9b 4cfbc3             	jmp ficr
  3548                          
  3549                          	!zone fidelete
  3550                          fidelete			; D path: delete a file or an empty directory, after asking
  3551  ba9e ad001d             	lda FI_ARG
  3552  baa1 29ff00             	and #$00ff
  3553  baa4 d003               	bne +
  3554  baa6 4c43ba             	jmp fibad
  3555  baa9 852c               +	sta fit2
  3556  baab a90ac72011c4       	+PUTS fidelq
  3557  bab1 a20000             	ldx #0
  3558  bab4 bd011d             -	lda FI_ARG+1,x
  3559  bab7 20eec3             	jsr fiputc
  3560  baba e8                 	inx
  3561  babb e42c               	cpx fit2
  3562  babd d0f5               	bne -
  3563  babf a912c72011c4       	+PUTS fiynq
  3564  bac5 20acc4             	jsr figetline
  3565  bac8 a20000             	ldx #0
  3566  bacb bd001c             -	lda FI_LINE,x
  3567  bace 29ff00             	and #$00ff
  3568  bad1 c92000             	cmp #' '
  3569  bad4 d003               	bne +
  3570  bad6 e8                 	inx
  3571  bad7 80f2               	bra -
  3572  bad9 092000             +	ora #$20		; (Y and y, and nothing else, OR $20 to y)
  3573  badc c97900             	cmp #'y'
  3574  badf d01a               	bne +
  3575  bae1 a90100             	lda #1			; DESTROY
  3576  bae4 8d501c             	sta FI_PARM
  3577  bae7 a9001d             	lda #FI_ARG
  3578  baea 8d511c             	sta FI_PARM+1
  3579  baed 9c531c             	stz FI_PARM+3
  3580  baf0 2200a11dc1501c00   	+MLI $c1
  3581  baf8 4c3dba             	jmp fidone
  3582  bafb 60                 +	rts
  3583                          
  3584                          	!zone fisplit
  3585                          fisplit				; split FI_ARG at its first space(s): FI_ARG = what's before,
  3586  bafc ad001d             	lda FI_ARG		; FI_ARG2 = what's after. Carry set if there aren't two parts
  3587  baff 29ff00             	and #$00ff
  3588  bb02 8528               	sta fit0		; the length
  3589  bb04 a20000             	ldx #0
  3590  bb07 e428               .s	cpx fit0
  3591  bb09 b03c               	bcs .no			; no space: there's no second part
  3592  bb0b bd011d             	lda FI_ARG+1,x
  3593  bb0e 29ff00             	and #$00ff
  3594  bb11 c92000             	cmp #' '
  3595  bb14 f003               	beq +
  3596  bb16 e8                 	inx
  3597  bb17 80ee               	bra .s
  3598  bb19 8a                 +	txa			; (the argument has no leading spaces: X isn't 0)
  3599  bb1a e220               	+A8
  3600  bb1c 8d001d             	sta FI_ARG
  3601  bb1f c220               	+A16
  3602  bb21 e8                 -	inx			; (trailing spaces are gone: something follows)
  3603  bb22 bd011d             	lda FI_ARG+1,x
  3604  bb25 29ff00             	and #$00ff
  3605  bb28 c92000             	cmp #' '
  3606  bb2b f0f4               	beq -
  3607  bb2d a00100             	ldy #1
  3608  bb30 e220               	+A8
  3609  bb32 bd011d             -	lda FI_ARG+1,x
  3610  bb35 99601d             	sta FI_ARG2,y
  3611  bb38 c8                 	iny
  3612  bb39 e8                 	inx
  3613  bb3a e428               	cpx fit0
  3614  bb3c 90f4               	bcc -
  3615  bb3e 88                 	dey
  3616  bb3f 98                 	tya
  3617  bb40 8d601d             	sta FI_ARG2
  3618  bb43 c220               	+A16
  3619  bb45 18                 	clc
  3620  bb46 60                 	rts
  3621  bb47 38                 .no	sec
  3622  bb48 60                 	rts
  3623                          
  3624                          	!zone fipathnums
  3625                          fipathnums			; FI_ARG as a path, then up to 2 hex numbers ($1234, 1234 or 1234h,
  3626  bb49 ad001d             	lda FI_ARG		; up to $FFFFFF) and a TYPE=xx (00-FF, the same forms), separated
  3627  bb4c 29ff00             	and #$00ff		; by spaces: the path -> FI_ARG2, the numbers -> fiaddr, filen,
  3628  bb4f 8528               	sta fit0		; finct = how many; the type -> fitype ($06 if none: fihastype
  3629  bb51 a90600             	lda #$06		; 0). Carry set if there's no path, a number isn't one, there
  3630  bb54 8540               	sta fitype		; are more than 2, or more than one TYPE=
  3631  bb56 6442               	stz fihastype
  3632  bb58 a20000             	ldx #0
  3633  bb5b e220               	+A8
  3634  bb5d e428               -	cpx fit0
  3635  bb5f b00d               	bcs +
  3636  bb61 bd011d             	lda FI_ARG+1,x
  3637  bb64 c920               	cmp #' '
  3638  bb66 f006               	beq +
  3639  bb68 9d611d             	sta FI_ARG2+1,x
  3640  bb6b e8                 	inx
  3641  bb6c 80ef               	bra -
  3642  bb6e 8a                 +	txa
  3643  bb6f 8d601d             	sta FI_ARG2
  3644  bb72 c220               	+A16
  3645  bb74 e00000             	cpx #0
  3646  bb77 d002               	bne +
  3647  bb79 38                 	sec			; no path
  3648  bb7a 60                 	rts
  3649  bb7b 6436               +	stz finct
  3650  bb7d 8002               	bra .n
  3651  bb7f 18                 .ok	clc
  3652  bb80 60                 	rts
  3653  bb81 e428               .n	cpx fit0		; spaces
  3654  bb83 b0fa               	bcs .ok
  3655  bb85 bd011d             	lda FI_ARG+1,x
  3656  bb88 29ff00             	and #$00ff
  3657  bb8b c92000             	cmp #' '
  3658  bb8e d003               	bne .h
  3659  bb90 e8                 	inx
  3660  bb91 80ee               	bra .n
  3661  bb93 642c               .h	stz fit2		; fit2: 0 a number, 1 the type
  3662  bb95 6444               	stz fiv
  3663  bb97 6446               	stz fiv+2
  3664  bb99 642a               	stz fit1		; its digits
  3665  bb9b 8a                 	txa			; TYPE= (any case)?
  3666  bb9c 18                 	clc
  3667  bb9d 690500             	adc #5
  3668  bba0 c528               	cmp fit0
  3669  bba2 f002               	beq +
  3670  bba4 b039               	bcs .num
  3671  bba6 862a               +	stx fit1		; (where the token starts)
  3672  bba8 a930c7             	lda #fitypeeq
  3673  bbab 8500               	sta fisp
  3674  bbad a91d00             	lda #CBL >> 16
  3675  bbb0 8502               	sta fisp+2
  3676  bbb2 a00000             	ldy #0
  3677  bbb5 bd011d             -	lda FI_ARG+1,x
  3678  bbb8 29df00             	and #$00df
  3679  bbbb 8544               	sta fiv
  3680  bbbd b700               	lda [fisp],y
  3681  bbbf 29df00             	and #$00df
  3682  bbc2 c544               	cmp fiv
  3683  bbc4 d013               	bne .notype
  3684  bbc6 e8                 	inx
  3685  bbc7 c8                 	iny
  3686  bbc8 c00500             	cpy #5
  3687  bbcb d0e8               	bne -
  3688  bbcd 6444               	stz fiv
  3689  bbcf 642a               	stz fit1
  3690  bbd1 a542               	lda fihastype
  3691  bbd3 d049               	bne .no			; a second TYPE=
  3692  bbd5 e62c               	inc fit2
  3693  bbd7 800d               	bra .dol
  3694  bbd9 6444               .notype	stz fiv			; (a number: back to the token's start)
  3695  bbdb a62a               	ldx fit1
  3696  bbdd 642a               	stz fit1
  3697  bbdf a536               .num	lda finct
  3698  bbe1 c90200             	cmp #2
  3699  bbe4 f038               	beq .no			; a third number
  3700  bbe6 bd011d             .dol	lda FI_ARG+1,x
  3701  bbe9 29ff00             	and #$00ff
  3702  bbec c92400             	cmp #'$'
  3703  bbef d001               	bne .d
  3704  bbf1 e8                 	inx
  3705  bbf2 e428               .d	cpx fit0
  3706  bbf4 b05c               	bcs .de
  3707  bbf6 bd011d             	lda FI_ARG+1,x
  3708  bbf9 29ff00             	and #$00ff
  3709  bbfc c92000             	cmp #' '
  3710  bbff f051               	beq .de
  3711  bc01 c96100             	cmp #'a'
  3712  bc04 9003               	bcc +
  3713  bc06 e92000             	sbc #$20
  3714  bc09 c94800             +	cmp #'H'		; a final h
  3715  bc0c d012               	bne .dg
  3716  bc0e e8                 	inx
  3717  bc0f e428               	cpx fit0
  3718  bc11 b03f               	bcs .de
  3719  bc13 bd011d             	lda FI_ARG+1,x
  3720  bc16 29ff00             	and #$00ff
  3721  bc19 c92000             	cmp #' '
  3722  bc1c f034               	beq .de
  3723  bc1e 38                 .no	sec
  3724  bc1f 60                 	rts
  3725  bc20 38                 .dg	sec
  3726  bc21 e93000             	sbc #'0'
  3727  bc24 90f8               	bcc .no
  3728  bc26 c90a00             	cmp #10
  3729  bc29 900d               	bcc .dv
  3730  bc2b e90700             	sbc #'A'-'0'-10
  3731  bc2e c90a00             	cmp #10
  3732  bc31 90eb               	bcc .no
  3733  bc33 c91000             	cmp #16
  3734  bc36 b0e6               	bcs .no
  3735  bc38 a00400             .dv	ldy #4
  3736  bc3b 0644               -	asl fiv
  3737  bc3d 2646               	rol fiv+2
  3738  bc3f 88                 	dey
  3739  bc40 d0f9               	bne -
  3740  bc42 0544               	ora fiv
  3741  bc44 8544               	sta fiv
  3742  bc46 a546               	lda fiv+2
  3743  bc48 c90001             	cmp #$0100
  3744  bc4b b0d1               	bcs .no			; past $FFFFFF
  3745  bc4d e62a               	inc fit1
  3746  bc4f e8                 	inx
  3747  bc50 80a0               	bra .d
  3748  bc52 a52a               .de	lda fit1
  3749  bc54 f0c8               	beq .no			; no digits
  3750  bc56 a52c               	lda fit2
  3751  bc58 f012               	beq .nm
  3752  bc5a a546               	lda fiv+2		; the type: $00-$FF
  3753  bc5c d0c0               	bne .no
  3754  bc5e a544               	lda fiv
  3755  bc60 c90001             	cmp #$0100
  3756  bc63 b0b9               	bcs .no
  3757  bc65 8540               	sta fitype
  3758  bc67 e642               	inc fihastype
  3759  bc69 4c81bb             	jmp .n
  3760  bc6c a536               .nm	lda finct
  3761  bc6e 0a                 	asl
  3762  bc6f 0a                 	asl
  3763  bc70 a8                 	tay
  3764  bc71 a544               	lda fiv
  3765  bc73 993812             	sta+2 FIDP+fiaddr,y
  3766  bc76 a546               	lda fiv+2
  3767  bc78 993a12             	sta+2 FIDP+fiaddr+2,y
  3768  bc7b e636               	inc finct
  3769  bc7d 4c81bb             	jmp .n
  3770                          
  3771                          fihex24				; the 24 bit number at the direct page address X, in hex
  3772  bc80 b502               	lda 2,x
  3773  bc82 2029c4             	jsr fihex8
  3774  bc85 b501               	lda 1,x
  3775  bc87 2029c4             	jsr fihex8
  3776  bc8a b500               	lda 0,x
  3777  bc8c 4c29c4             	jmp fihex8
  3778                          
  3779                          	!zone fibsave
  3780                          fibsave				; S: save filen bytes at fiaddr as the file FI_ARG2, of type
  3781  bc8f 6448               	stz fikref1		; fitype (aux type: the address' low 16 bits). A file of that
  3782  bc91 644a               	stz fikref2		; name and type is replaced; a directory or another type: $4A.
  3783  bc93 209abf             	jsr fiendchk		; Past $200000: $56
  3784  bc96 a95600             	lda #$56
  3785  bc99 9001               	bcc +
  3786  bc9b 60                 	rts
  3787  bc9c a2601d             +	ldx #FI_ARG2		; is it there?
  3788  bc9f 2031bf             	jsr figetinfo
  3789  bca2 9006               	bcc .there
  3790  bca4 c94600             	cmp #$46
  3791  bca7 f023               	beq .make
  3792  bca9 60                 	rts
  3793  bcaa adb81d             .there	lda FI_INFO+8
  3794  bcad 29ff00             	and #$00ff
  3795  bcb0 c90d00             	cmp #$0d
  3796  bcb3 b00a               	bcs .e4a		; a directory or a volume
  3797  bcb5 adb51d             	lda FI_INFO+5
  3798  bcb8 29ff00             	and #$00ff
  3799  bcbb c540               	cmp fitype
  3800  bcbd f005               	beq +
  3801  bcbf a94a00             .e4a	lda #$4a
  3802  bcc2 38                 	sec
  3803  bcc3 60                 	rts
  3804  bcc4 a2601d             +	ldx #FI_ARG2		; DESTROY the old one
  3805  bcc7 2022bf             	jsr fidestroy
  3806  bcca b05c               	bcs .x
  3807  bccc a90700             .make	lda #7			; CREATE it: aux type = the address, dated now
  3808  bccf a2601d             	ldx #FI_ARG2
  3809  bcd2 2018bf             	jsr fiparm
  3810  bcd5 a540               	lda fitype
  3811  bcd7 eb                 	xba
  3812  bcd8 09c300             	ora #$00c3
  3813  bcdb 8d541c             	sta FI_PARM+4
  3814  bcde a538               	lda fiaddr
  3815  bce0 8d561c             	sta FI_PARM+6
  3816  bce3 a90100             	lda #$0001
  3817  bce6 8d581c             	sta FI_PARM+8
  3818  bce9 9c591c             	stz FI_PARM+9
  3819  bcec 9c5b1c             	stz FI_PARM+11
  3820  bcef 2200a11dc0501c00   	+MLI $c0
  3821  bcf7 b02f               	bcs .x
  3822  bcf9 a2601d             	ldx #FI_ARG2
  3823  bcfc a900a0             	lda #FI_IOBUF & $ffff
  3824  bcff 2046bf             	jsr fiopen
  3825  bd02 b025               	bcs fiundo
  3826  bd04 854a               	sta fikref2
  3827  bd06 20b2bf             	jsr fistart		; WRITE it, 32K at a time
  3828  bd09 a554               -	lda firest
  3829  bd0b 0556               	ora firest+2
  3830  bd0d f014               	beq +
  3831  bd0f a64a               	ldx fikref2
  3832  bd11 20c3bf             	jsr fipiece
  3833  bd14 2200a11dcb501c00   	+MLI $cb
  3834  bd1c b00b               	bcs fiundo
  3835  bd1e 20e8bf             	jsr fiadvance
  3836  bd21 80e6               	bra -
  3837  bd23 2068bf             +	jsr ficlose
  3838  bd26 b001               	bcs fiundo
  3839  bd28 60                 .x	rts
  3840                          
  3841                          fiundo				; (S, CO) close what's open and delete the file FI_ARG2
  3842  bd29 48                 	pha			; with carry set and A = the error (in A)
  3843  bd2a 2068bf             	jsr ficlose
  3844  bd2d a2601d             	ldx #FI_ARG2
  3845  bd30 2022bf             	jsr fidestroy
  3846  bd33 68                 	pla
  3847  bd34 38                 	sec
  3848  bd35 60                 	rts
  3849                          
  3850                          	!zone fibload
  3851                          fibload				; L: load the file FI_ARG2 at fiaddr (all of it): filen = its
  3852  bd36 6448               	stz fikref1		; length. Past $200000, or (some of it) into the MLI's and
  3853  bd38 644a               	stz fikref2		; the filer's memory ($1000-$1FFF) or the I/O buffer: $56
  3854  bd3a a2601d             	ldx #FI_ARG2
  3855  bd3d 2031bf             	jsr figetinfo
  3856  bd40 9001               	bcc +
  3857  bd42 60                 	rts
  3858  bd43 adb81d             +	lda FI_INFO+8
  3859  bd46 29ff00             	and #$00ff
  3860  bd49 c90d00             	cmp #$0d
  3861  bd4c 9004               	bcc +
  3862  bd4e a94b00             	lda #$4b		; a directory or a volume
  3863  bd51 60                 	rts
  3864  bd52 a2601d             +	ldx #FI_ARG2
  3865  bd55 a900a0             	lda #FI_IOBUF & $ffff
  3866  bd58 2046bf             	jsr fiopen
  3867  bd5b 9001               	bcc +
  3868  bd5d 60                 	rts
  3869  bd5e 8548               +	sta fikref1
  3870  bd60 a90200             	lda #2			; GET_EOF -> filen
  3871  bd63 8d501c             	sta FI_PARM
  3872  bd66 a548               	lda fikref1
  3873  bd68 8d511c             	sta FI_PARM+1
  3874  bd6b 2200a11dd1501c00   	+MLI $d1
  3875  bd73 b064               	bcs .c
  3876  bd75 ad521c             	lda FI_PARM+2
  3877  bd78 853c               	sta filen
  3878  bd7a ad541c             	lda FI_PARM+4
  3879  bd7d 29ff00             	and #$00ff
  3880  bd80 853e               	sta filen+2
  3881  bd82 209abf             	jsr fiendchk		; where it goes: in memory,
  3882  bd85 a95600             	lda #$56
  3883  bd88 b04f               	bcs .c
  3884  bd8a a53c               	lda filen
  3885  bd8c 053e               	ora filen+2
  3886  bd8e f029               	beq .rd
  3887  bd90 a54c               	lda fitop		; and clear of what's in use: fitop = the last byte. As
  3888  bd92 d002               	bne +			; all the limits are on $100 boundaries, the page numbers
  3889  bd94 c64e               	dec fitop+2		; (fiaddr+1, fitop+1) are compared
  3890  bd96 c64c               +	dec fitop
  3891  bd98 a539               	lda fiaddr+1		; [$1000, $2000)
  3892  bd9a c92000             	cmp #$0020
  3893  bd9d b007               	bcs +
  3894  bd9f a54d               	lda fitop+1
  3895  bda1 c91000             	cmp #$0010
  3896  bda4 b00e               	bcs .bad
  3897  bda6 a539               +	lda fiaddr+1		; [$17A000, $17A400)
  3898  bda8 c9a417             	cmp #(FI_IOBUF + 1024) >> 8
  3899  bdab b00c               	bcs .rd
  3900  bdad a54d               	lda fitop+1
  3901  bdaf c9a017             	cmp #FI_IOBUF >> 8
  3902  bdb2 9005               	bcc .rd
  3903  bdb4 a95600             .bad	lda #$56
  3904  bdb7 8020               	bra .c
  3905  bdb9 20b2bf             .rd	jsr fistart		; READ it, 32K at a time
  3906  bdbc a554               -	lda firest
  3907  bdbe 0556               	ora firest+2
  3908  bdc0 f01e               	beq .done
  3909  bdc2 a648               	ldx fikref1
  3910  bdc4 20c3bf             	jsr fipiece
  3911  bdc7 2200a11dca501c00   	+MLI $ca
  3912  bdcf b008               	bcs .c
  3913  bdd1 20e8bf             	jsr fiadvance
  3914  bdd4 d0e6               	bne -
  3915  bdd6 a94c00             	lda #$4c		; (nothing came: it's shorter than it was)
  3916  bdd9 48                 .c	pha			; close it, keep the error
  3917  bdda 2068bf             	jsr ficlose
  3918  bddd 68                 	pla
  3919  bdde 38                 	sec
  3920  bddf 60                 .x	rts
  3921  bde0 2068bf             .done	jsr ficlose
  3922  bde3 60                 	rts
  3923                          
  3924                          	!zone ficopy
  3925                          ficopy				; CO: copy the file FI_ARG to FI_ARG2 (which mustn't be there:
  3926  bde4 6448               	stz fikref1		; $47) with the same contents, types, access and dates. A
  3927  bde6 644a               	stz fikref2		; directory can't be copied ($4B). If anything goes wrong once
  3928  bde8 a2001d             	ldx #FI_ARG		; the copy exists, it's closed and deleted again
  3929  bdeb 2031bf             	jsr figetinfo
  3930  bdee 9001               	bcc +
  3931  bdf0 60                 	rts
  3932  bdf1 adb81d             +	lda FI_INFO+8
  3933  bdf4 29ff00             	and #$00ff
  3934  bdf7 c90d00             	cmp #$0d
  3935  bdfa 9004               	bcc +
  3936  bdfc a94b00             	lda #$4b		; a directory or a volume
  3937  bdff 60                 	rts
  3938  be00 a90700             +	lda #7			; CREATE the copy: unlocked, the source's types and
  3939  be03 a2601d             	ldx #FI_ARG2		; creation date
  3940  be06 2018bf             	jsr fiparm
  3941  be09 adb41d             	lda FI_INFO+4
  3942  be0c 2900ff             	and #$ff00
  3943  be0f 09c300             	ora #$00c3
  3944  be12 8d541c             	sta FI_PARM+4
  3945  be15 adb61d             	lda FI_INFO+6
  3946  be18 8d561c             	sta FI_PARM+6
  3947  be1b a90100             	lda #$0001
  3948  be1e 8d581c             	sta FI_PARM+8
  3949  be21 adbf1d             	lda FI_INFO+15
  3950  be24 8d591c             	sta FI_PARM+9
  3951  be27 adc11d             	lda FI_INFO+17
  3952  be2a 8d5b1c             	sta FI_PARM+11
  3953  be2d 2200a11dc0501c00   	+MLI $c0
  3954  be35 9001               	bcc +			; (nothing made yet: there's nothing to undo)
  3955  be37 60                 	rts
  3956  be38 a2001d             +	ldx #FI_ARG		; OPEN both
  3957  be3b a900a0             	lda #FI_IOBUF & $ffff
  3958  be3e 2046bf             	jsr fiopen
  3959  be41 b04a               	bcs .undo
  3960  be43 8548               	sta fikref1
  3961  be45 a2601d             	ldx #FI_ARG2
  3962  be48 a900a4             	lda #FI_IOBUF2 & $ffff
  3963  be4b 2046bf             	jsr fiopen
  3964  be4e b03d               	bcs .undo
  3965  be50 854a               	sta fikref2
  3966  be52 a900a8             	lda #FI_KBUF & $ffff
  3967  be55 8550               	sta fiptr
  3968  be57 a91700             	lda #FI_KBUF >> 16
  3969  be5a 8552               	sta fiptr+2
  3970  be5c 6456               	stz firest+2
  3971  be5e a90010             .rd	lda #FIBUFSZ		; READ a piece of the source,
  3972  be61 8554               	sta firest
  3973  be63 a648               	ldx fikref1
  3974  be65 20c3bf             	jsr fipiece
  3975  be68 2200a11dca501c00   	+MLI $ca
  3976  be70 9007               	bcc +
  3977  be72 c94c00             	cmp #$4c
  3978  be75 f019               	beq .done
  3979  be77 8014               	bra .undo
  3980  be79 ad571c             +	lda FI_PARM+7		; and WRITE what came
  3981  be7c 8554               	sta firest
  3982  be7e a64a               	ldx fikref2
  3983  be80 20c3bf             	jsr fipiece
  3984  be83 2200a11dcb501c00   	+MLI $cb
  3985  be8b 90d1               	bcc .rd
  3986  be8d 4c29bd             .undo	jmp fiundo
  3987  be90 2068bf             .done	jsr ficlose
  3988  be93 b0f8               	bcs .undo
  3989  be95 a90700             	lda #7			; the source's access, types and modification date
  3990  be98 a2601d             	ldx #FI_ARG2
  3991  be9b 2018bf             	jsr fiparm
  3992  be9e adb41d             	lda FI_INFO+4
  3993  bea1 8d541c             	sta FI_PARM+4
  3994  bea4 adb61d             	lda FI_INFO+6
  3995  bea7 8d561c             	sta FI_PARM+6
  3996  beaa 9c581c             	stz FI_PARM+8
  3997  bead 9c591c             	stz FI_PARM+9
  3998  beb0 adbb1d             	lda FI_INFO+11
  3999  beb3 8d5b1c             	sta FI_PARM+11
  4000  beb6 adbd1d             	lda FI_INFO+13
  4001  beb9 8d5d1c             	sta FI_PARM+13
  4002  bebc 2200a11dc3501c00   	+MLI $c3
  4003  bec4 b0c7               	bcs .undo
  4004  bec6 60                 .x	rts
  4005                          
  4006                          	!zone fisettype
  4007                          fisettype			; T: the file FI_ARG2's type becomes fitype (its access, aux
  4008  bec7 a2601d             	ldx #FI_ARG2		; type and modification date kept). A directory or a volume:
  4009  beca 2031bf             	jsr figetinfo		; $4B
  4010  becd b048               	bcs .x
  4011  becf adb81d             	lda FI_INFO+8
  4012  bed2 29ff00             	and #$00ff
  4013  bed5 c90d00             	cmp #$0d
  4014  bed8 9004               	bcc +
  4015  beda a94b00             	lda #$4b
  4016  bedd 60                 	rts
  4017  bede a90700             +	lda #7
  4018  bee1 a2601d             	ldx #FI_ARG2
  4019  bee4 2018bf             	jsr fiparm
  4020  bee7 adb41d             	lda FI_INFO+4		; the access, the new type
  4021  beea 29ff00             	and #$00ff
  4022  beed 8528               	sta fit0
  4023  beef a540               	lda fitype
  4024  bef1 eb                 	xba
  4025  bef2 0528               	ora fit0
  4026  bef4 8d541c             	sta FI_PARM+4
  4027  bef7 adb61d             	lda FI_INFO+6
  4028  befa 8d561c             	sta FI_PARM+6
  4029  befd 9c581c             	stz FI_PARM+8
  4030  bf00 9c591c             	stz FI_PARM+9
  4031  bf03 adbb1d             	lda FI_INFO+11
  4032  bf06 8d5b1c             	sta FI_PARM+11
  4033  bf09 adbd1d             	lda FI_INFO+13
  4034  bf0c 8d5d1c             	sta FI_PARM+13
  4035  bf0f 2200a11dc3501c00   	+MLI $c3
  4036  bf17 60                 .x	rts
  4037                          
  4038                          	!zone fihelpers
  4039                          fiparm				; FI_PARM: the parameter count A, the pathname X (bank 0)
  4040  bf18 8d501c             	sta FI_PARM		; (+4 is cleared)
  4041  bf1b 8e511c             	stx FI_PARM+1
  4042  bf1e 9c531c             	stz FI_PARM+3
  4043  bf21 60                 	rts
  4044                          
  4045                          fidestroy			; DESTROY the path X (bank 0): carry set, A = the error
  4046  bf22 a90100             	lda #1
  4047  bf25 2018bf             	jsr fiparm
  4048  bf28 2200a11dc1501c00   	+MLI $c1
  4049  bf30 60                 	rts
  4050                          
  4051                          figetinfo			; GET_FILE_INFO of the path X (bank 0) into FI_INFO: carry set,
  4052  bf31 a90a00             	lda #$0a		; A = the error
  4053  bf34 8db01d             	sta FI_INFO
  4054  bf37 8eb11d             	stx FI_INFO+1
  4055  bf3a 9cb31d             	stz FI_INFO+3
  4056  bf3d 2200a11d           	jsl CBL+core_mli
  4057  bf41 c4                 	!byte $c4
  4058  bf42 b01d00             	!24 FI_INFO
  4059  bf45 60                 	rts
  4060                          
  4061                          fiopen				; OPEN the path X (bank 0) with the I/O buffer $17:A -> A = the
  4062  bf46 48                 	pha			; ref_num, or carry set and A = the error
  4063  bf47 a90300             	lda #3
  4064  bf4a 2018bf             	jsr fiparm
  4065  bf4d 68                 	pla
  4066  bf4e 8d541c             	sta FI_PARM+4
  4067  bf51 a91700             	lda #FI_IOBUF >> 16
  4068  bf54 8d561c             	sta FI_PARM+6
  4069  bf57 2200a11dc8501c00   	+MLI $c8
  4070  bf5f b006               	bcs +
  4071  bf61 ad571c             	lda FI_PARM+7
  4072  bf64 29ff00             	and #$00ff
  4073  bf67 60                 +	rts
  4074                          
  4075                          ficlose				; CLOSE the files fikref2 and fikref1 (those open): carry set and
  4076  bf68 6458               	stz fikerr		; A = the first error
  4077  bf6a a64a               	ldx fikref2
  4078  bf6c 644a               	stz fikref2
  4079  bf6e 207ebf             	jsr .one
  4080  bf71 a648               	ldx fikref1
  4081  bf73 6448               	stz fikref1
  4082  bf75 207ebf             	jsr .one
  4083  bf78 a558               	lda fikerr
  4084  bf7a c90100             	cmp #1
  4085  bf7d 60                 	rts
  4086  bf7e f019               .one	beq +			; (Z: X is 0)
  4087  bf80 a90100             	lda #1
  4088  bf83 8d501c             	sta FI_PARM
  4089  bf86 8e511c             	stx FI_PARM+1
  4090  bf89 2200a11dcc501c00   	+MLI $cc
  4091  bf91 9006               	bcc +
  4092  bf93 a658               	ldx fikerr
  4093  bf95 d002               	bne +
  4094  bf97 8558               	sta fikerr
  4095  bf99 60                 +	rts
  4096                          
  4097                          fiendchk			; fitop = fiaddr + filen: carry set if it's past $200000
  4098  bf9a a538               	lda fiaddr
  4099  bf9c 18                 	clc
  4100  bf9d 653c               	adc filen
  4101  bf9f 854c               	sta fitop
  4102  bfa1 a53a               	lda fiaddr+2
  4103  bfa3 653e               	adc filen+2
  4104  bfa5 854e               	sta fitop+2
  4105  bfa7 c92000             	cmp #$0020
  4106  bfaa d005               	bne +
  4107  bfac a54c               	lda fitop
  4108  bfae c90100             	cmp #1
  4109  bfb1 60                 +	rts
  4110                          
  4111                          fistart				; fiptr = fiaddr, firest = filen
  4112  bfb2 a538               	lda fiaddr
  4113  bfb4 8550               	sta fiptr
  4114  bfb6 a53a               	lda fiaddr+2
  4115  bfb8 8552               	sta fiptr+2
  4116  bfba a53c               	lda filen
  4117  bfbc 8554               	sta firest
  4118  bfbe a53e               	lda filen+2
  4119  bfc0 8556               	sta firest+2
  4120  bfc2 60                 	rts
  4121                          
  4122                          fipiece				; FI_PARM for a READ or WRITE of the ref_num X: the next piece
  4123  bfc3 a90400             	lda #4			; (firest, up to 32K) at fiptr
  4124  bfc6 8d501c             	sta FI_PARM
  4125  bfc9 8e511c             	stx FI_PARM+1
  4126  bfcc a550               	lda fiptr
  4127  bfce 8d521c             	sta FI_PARM+2
  4128  bfd1 a552               	lda fiptr+2
  4129  bfd3 8d541c             	sta FI_PARM+4
  4130  bfd6 a556               	lda firest+2
  4131  bfd8 d007               	bne +
  4132  bfda a554               	lda firest
  4133  bfdc c90180             	cmp #$8001
  4134  bfdf 9003               	bcc ++
  4135  bfe1 a90080             +	lda #$8000
  4136  bfe4 8d551c             ++	sta FI_PARM+5
  4137  bfe7 60                 	rts
  4138                          
  4139                          fiadvance			; past the piece moved: fiptr += the trans_count, firest -= it;
  4140  bfe8 a550               	lda fiptr		; A = the trans_count (Z if it's 0)
  4141  bfea 18                 	clc
  4142  bfeb 6d571c             	adc FI_PARM+7
  4143  bfee 8550               	sta fiptr
  4144  bff0 a552               	lda fiptr+2
  4145  bff2 690000             	adc #0
  4146  bff5 8552               	sta fiptr+2
  4147  bff7 a554               	lda firest
  4148  bff9 38                 	sec
  4149  bffa ed571c             	sbc FI_PARM+7
  4150  bffd 8554               	sta firest
  4151  bfff a556               	lda firest+2
  4152  c001 e90000             	sbc #0
  4153  c004 8556               	sta firest+2
  4154  c006 ad571c             	lda FI_PARM+7
  4155  c009 60                 	rts
  4156                          
  4157                          ; ---------------------------------------------------------------- CATALOG
  4158                          
  4159                          	!zone ficatalog
  4160                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
  4161  c00a 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
  4162  c00b 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
  4163  c00c c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  4164  c00e da                 	phx
  4165  c00f 5a                 	phy
  4166  c010 0b                 	phd
  4167  c011 8b                 	phb
  4168  c012 a8                 	tay
  4169  c013 a90012             	lda #FIDP
  4170  c016 5b                 	tcd
  4171  c017 f40000             	pea $0000
  4172  c01a ab                 	plb
  4173  c01b ab                 	plb
  4174  c01c 8416               	sty ficpath
  4175  c01e 8a                 	txa
  4176  c01f 29ff00             	and #$00ff
  4177  c022 8518               	sta ficpath+2
  4178  c024 204bc0             	jsr fidocat
  4179  c027 29ff00             	and #$00ff
  4180  c02a 851a               	sta fierr
  4181  c02c e220               	+A8			; 1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
  4182  c02e a309               	lda 9,s
  4183  c030 297c               	and #$7c
  4184  c032 a61a               	ldx fierr
  4185  c034 d004               	bne +
  4186  c036 0902               	ora #$02
  4187  c038 8002               	bra ++
  4188  c03a 0901               +	ora #$01
  4189  c03c 8309               ++	sta 9,s
  4190  c03e c220               	+A16
  4191  c040 ab                 	plb
  4192  c041 2b                 	pld
  4193  c042 7a                 	ply
  4194  c043 fa                 	plx
  4195  c044 28                 	plp
  4196  c045 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
  4197  c049 28                 	plp
  4198  c04a 6b                 	rtl
  4199                          
  4200                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
  4201                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
  4202                          	!zone fidocat
  4203                          fidocat
  4204  c04b 6424               	stz fishort
  4205  c04d af20fc1b           	lda FI_VIDMODE
  4206  c051 29ff00             	and #$00ff
  4207  c054 c90800             	cmp #$0008
  4208  c057 d002               	bne +
  4209  c059 e624               	inc fishort
  4210  c05b a9701c             +	lda #FI_SAVEPFX
  4211  c05e 206db9             	jsr figetpfx
  4212  c061 a516               	lda ficpath
  4213  c063 0518               	ora ficpath+2
  4214  c065 d019               	bne .path
  4215  c067 a24000             	ldx #64			; the prefix
  4216  c06a bd701c             -	lda FI_SAVEPFX,x
  4217  c06d 9db41c             	sta FI_FULL,x
  4218  c070 ca                 	dex
  4219  c071 ca                 	dex
  4220  c072 10f6               	bpl -
  4221  c074 adb41c             	lda FI_FULL
  4222  c077 29ff00             	and #$00ff
  4223  c07a d035               	bne .go
  4224  c07c a94000             	lda #$40		; (no prefix)
  4225  c07f 60                 	rts
  4226  c080 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
  4227  c082 8d511c             	sta FI_PARM+1		; the old one back
  4228  c085 a518               	lda ficpath+2
  4229  c087 8d531c             	sta FI_PARM+3
  4230  c08a e220               	+A8
  4231  c08c a901               	lda #1
  4232  c08e 8d501c             	sta FI_PARM
  4233  c091 c220               	+A16
  4234  c093 2200a11dc6501c00   	+MLI $c6
  4235  c09b 9001               	bcc +
  4236  c09d 60                 	rts
  4237  c09e a9b41c             +	lda #FI_FULL
  4238  c0a1 206db9             	jsr figetpfx
  4239  c0a4 a24000             	ldx #64			; the prefix back as it was: copied straight into the
  4240  c0a7 bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
  4241  c0aa 9d001a             	sta FI_MLIPFX,x
  4242  c0ad ca                 	dex
  4243  c0ae ca                 	dex
  4244  c0af 10f6               	bpl -
  4245  c0b1 adb41c             .go	lda FI_FULL		; the path, without its final /
  4246  c0b4 29ff00             	and #$00ff
  4247  c0b7 3a                 	dec
  4248  c0b8 8528               	sta fit0
  4249  c0ba a20000             	ldx #0
  4250  c0bd e428               -	cpx fit0
  4251  c0bf f009               	beq +
  4252  c0c1 bdb51c             	lda FI_FULL+1,x
  4253  c0c4 20eec3             	jsr fiputc
  4254  c0c7 e8                 	inx
  4255  c0c8 80f3               	bra -
  4256  c0ca 20fbc3             +	jsr ficr
  4257  c0cd 20fbc3             	jsr ficr
  4258  c0d0 a96ec7             	lda #fihdr80
  4259  c0d3 a624               	ldx fishort
  4260  c0d5 f003               	beq +
  4261  c0d7 a9c0c7             	lda #fihdr40
  4262  c0da 2011c4             +	jsr fiputs
  4263  c0dd 20fbc3             	jsr ficr
  4264  c0e0 a9b41c             	lda #FI_FULL		; OPEN
  4265  c0e3 8d511c             	sta FI_PARM+1
  4266  c0e6 9c531c             	stz FI_PARM+3
  4267  c0e9 a900a0             	lda #FI_IOBUF & $ffff
  4268  c0ec 8d541c             	sta FI_PARM+4
  4269  c0ef a91700             	lda #FI_IOBUF >> 16
  4270  c0f2 8d561c             	sta FI_PARM+6
  4271  c0f5 e220               	+A8
  4272  c0f7 a903               	lda #3
  4273  c0f9 8d501c             	sta FI_PARM
  4274  c0fc c220               	+A16
  4275  c0fe 2200a11dc8501c00   	+MLI $c8
  4276  c106 9001               	bcc +
  4277  c108 60                 	rts
  4278  c109 ad571c             +	lda FI_PARM+7
  4279  c10c 29ff00             	and #$00ff
  4280  c10f 8526               	sta firef
  4281  c111 a90100             	lda #1
  4282  c114 851c               	sta fifirst
  4283  c116 a9001e             .rd	lda #FI_DIRBLK		; READ a block
  4284  c119 8d521c             	sta FI_PARM+2
  4285  c11c 9c541c             	stz FI_PARM+4
  4286  c11f a90002             	lda #512
  4287  c122 8d551c             	sta FI_PARM+5
  4288  c125 e220               	+A8
  4289  c127 a904               	lda #4
  4290  c129 8d501c             	sta FI_PARM
  4291  c12c a526               	lda firef
  4292  c12e 8d511c             	sta FI_PARM+1
  4293  c131 c220               	+A16
  4294  c133 2200a11dca501c00   	+MLI $ca
  4295  c13b 900b               	bcc +
  4296  c13d c94c00             	cmp #$4c		; the end; any other error is returned
  4297  c140 f042               	beq .end
  4298  c142 48                 	pha
  4299  c143 2024c2             	jsr .close
  4300  c146 68                 	pla
  4301  c147 60                 	rts
  4302  c148 ad571c             +	lda FI_PARM+7
  4303  c14b c90002             	cmp #512
  4304  c14e d034               	bne .end
  4305  c150 a90100             	lda #1
  4306  c153 8520               	sta fie
  4307  c155 a9041e             	lda #FI_DIRBLK+4
  4308  c158 851e               	sta fient
  4309  c15a a51c               	lda fifirst
  4310  c15c f007               	beq .e
  4311  c15e e620               	inc fie
  4312  c160 a92b1e             	lda #FI_DIRBLK+4+39
  4313  c163 851e               	sta fient
  4314  c165 b21e               .e	lda (fient)
  4315  c167 29f000             	and #$00f0
  4316  c16a f003               	beq +
  4317  c16c 203bc2             	jsr ficatent
  4318  c16f a51e               +	lda fient
  4319  c171 18                 	clc
  4320  c172 692700             	adc #39
  4321  c175 851e               	sta fient
  4322  c177 e620               	inc fie
  4323  c179 a520               	lda fie
  4324  c17b c90e00             	cmp #14
  4325  c17e d0e5               	bne .e
  4326  c180 641c               	stz fifirst
  4327  c182 8092               	bra .rd
  4328  c184 2024c2             .end	jsr .close
  4329  c187 e220               	+A8			; the volume: "/" and the first name of the path
  4330  c189 a20100             	ldx #1
  4331  c18c bdb41c             -	lda FI_FULL,x
  4332  c18f 9d481d             	sta FI_VOLP,x
  4333  c192 e8                 	inx
  4334  c193 e01100             	cpx #17
  4335  c196 f007               	beq +
  4336  c198 bdb41c             	lda FI_FULL,x
  4337  c19b c92f               	cmp #'/'
  4338  c19d d0ed               	bne -
  4339  c19f ca                 +	dex
  4340  c1a0 8a                 	txa
  4341  c1a1 8d481d             	sta FI_VOLP
  4342  c1a4 c220               	+A16
  4343  c1a6 a9481d             	lda #FI_VOLP		; GET_FILE_INFO
  4344  c1a9 8d511c             	sta FI_PARM+1
  4345  c1ac 9c531c             	stz FI_PARM+3
  4346  c1af e220               	+A8
  4347  c1b1 a90a               	lda #$0a
  4348  c1b3 8d501c             	sta FI_PARM
  4349  c1b6 c220               	+A16
  4350  c1b8 2200a11dc4501c00   	+MLI $c4
  4351  c1c0 9001               	bcc +
  4352  c1c2 60                 	rts
  4353  c1c3 20fbc3             +	jsr ficr
  4354  c1c6 a524               	lda fishort
  4355  c1c8 d01d               	bne .short
  4356  c1ca a9e7c72011c4       	+PUTS fifree80
  4357  c1d0 2009c2             	jsr .free
  4358  c1d3 a9f4c72011c4       	+PUTS fiused80
  4359  c1d9 2012c2             	jsr .used
  4360  c1dc a906c82011c4       	+PUTS fitotal80
  4361  c1e2 2017c2             	jsr .total
  4362  c1e5 801b               	bra .done
  4363  c1e7 a919c82011c4       .short	+PUTS fifree40
  4364  c1ed 2009c2             	jsr .free
  4365  c1f0 a91fc82011c4       	+PUTS fiused40
  4366  c1f6 2012c2             	jsr .used
  4367  c1f9 a926c82011c4       	+PUTS fitotal40
  4368  c1ff 2017c2             	jsr .total
  4369  c202 20fbc3             .done	jsr ficr
  4370  c205 a90000             	lda #0
  4371  c208 60                 	rts
  4372  c209 ad561c             .free	lda FI_PARM+6		; total - used
  4373  c20c 38                 	sec
  4374  c20d ed591c             	sbc FI_PARM+9
  4375  c210 8008               	bra .n5
  4376  c212 ad591c             .used	lda FI_PARM+9
  4377  c215 8003               	bra .n5
  4378  c217 ad561c             .total	lda FI_PARM+6
  4379  c21a 8504               .n5	sta finum
  4380  c21c 6406               	stz finum+2
  4381  c21e a90500             	lda #5
  4382  c221 4c62c4             	jmp fiputdec
  4383  c224 e220               .close	+A8			; CLOSE
  4384  c226 a901               	lda #1
  4385  c228 8d501c             	sta FI_PARM
  4386  c22b a526               	lda firef
  4387  c22d 8d511c             	sta FI_PARM+1
  4388  c230 c220               	+A16
  4389  c232 2200a11dcc501c00   	+MLI $cc
  4390  c23a 60                 	rts
  4391                          
  4392                          	!zone ficatent
  4393                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
  4394  c23b a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
  4395  c23e b11e               	lda (fient),y
  4396  c240 290200             	and #$0002
  4397  c243 f003               	beq +
  4398  c245 a9f6ff             	lda #' '-'*'
  4399  c248 18                 +	clc
  4400  c249 692a00             	adc #'*'
  4401  c24c 20eec3             	jsr fiputc
  4402  c24f b21e               	lda (fient)		; the name
  4403  c251 290f00             	and #$000f
  4404  c254 8528               	sta fit0
  4405  c256 a00100             	ldy #1
  4406  c259 b11e               -	lda (fient),y
  4407  c25b 20eec3             	jsr fiputc
  4408  c25e c428               	cpy fit0
  4409  c260 c8                 	iny
  4410  c261 90f6               	bcc -
  4411  c263 a91000             	lda #16
  4412  c266 38                 	sec
  4413  c267 e528               	sbc fit0
  4414  c269 aa                 	tax
  4415  c26a 2000c4             	jsr fispaces
  4416  c26d a01000             	ldy #$10		; the type
  4417  c270 b11e               	lda (fient),y
  4418  c272 29ff00             	and #$00ff
  4419  c275 8522               	sta fiet
  4420  c277 2011c3             	jsr fitypename
  4421  c27a a92000             	lda #' '
  4422  c27d 20eec3             	jsr fiputc
  4423  c280 a01300             	ldy #$13		; blocks
  4424  c283 b11e               	lda (fient),y
  4425  c285 8504               	sta finum
  4426  c287 6406               	stz finum+2
  4427  c289 a90600             	lda #6
  4428  c28c 2062c4             	jsr fiputdec
  4429  c28f a524               	lda fishort
  4430  c291 f00f               	beq +
  4431  c293 a92000             	lda #' '
  4432  c296 20eec3             	jsr fiputc
  4433  c299 a02100             	ldy #$21
  4434  c29c 2045c3             	jsr fidatetext
  4435  c29f 4cfbc3             	jmp ficr
  4436  c2a2 a20200             +	ldx #2
  4437  c2a5 2000c4             	jsr fispaces
  4438  c2a8 a02100             	ldy #$21		; modified
  4439  c2ab 2045c3             	jsr fidatetext
  4440  c2ae a20200             	ldx #2
  4441  c2b1 2000c4             	jsr fispaces
  4442  c2b4 a01800             	ldy #$18		; created
  4443  c2b7 2045c3             	jsr fidatetext
  4444  c2ba a92000             	lda #' '
  4445  c2bd 20eec3             	jsr fiputc
  4446  c2c0 a01500             	ldy #$15		; the end of file
  4447  c2c3 b11e               	lda (fient),y
  4448  c2c5 8504               	sta finum
  4449  c2c7 c8                 	iny
  4450  c2c8 c8                 	iny
  4451  c2c9 b11e               	lda (fient),y
  4452  c2cb 29ff00             	and #$00ff
  4453  c2ce 8506               	sta finum+2
  4454  c2d0 a90800             	lda #8
  4455  c2d3 2062c4             	jsr fiputdec
  4456  c2d6 a01f00             	ldy #$1f
  4457  c2d9 b11e               	lda (fient),y
  4458  c2db 8528               	sta fit0
  4459  c2dd a522               	lda fiet
  4460  c2df c90400             	cmp #$04
  4461  c2e2 d014               	bne +
  4462  c2e4 a92ec82011c4       	+PUTS fircol
  4463  c2ea a528               	lda fit0
  4464  c2ec 8504               	sta finum
  4465  c2ee 6406               	stz finum+2
  4466  c2f0 a90500             	lda #5
  4467  c2f3 2062c4             	jsr fiputdec
  4468  c2f6 8016               	bra .nl
  4469  c2f8 c90600             +	cmp #$06
  4470  c2fb d011               	bne .nl
  4471  c2fd a933c82011c4       	+PUTS fiacol
  4472  c303 a528               	lda fit0
  4473  c305 eb                 	xba
  4474  c306 2029c4             	jsr fihex8
  4475  c309 a528               	lda fit0
  4476  c30b 2029c4             	jsr fihex8
  4477  c30e 4cfbc3             .nl	jmp ficr
  4478                          
  4479                          	!zone fitypename
  4480                          fitypename			; the type fiet: its 3 letter name, or $hh
  4481  c311 a20000             	ldx #0
  4482  c314 bf67c81d           .l	lda+3 CBL+fitypes,x
  4483  c318 29ff00             	and #$00ff
  4484  c31b c522               	cmp fiet
  4485  c31d f014               	beq .found
  4486  c31f e8                 	inx
  4487  c320 e8                 	inx
  4488  c321 e8                 	inx
  4489  c322 e8                 	inx
  4490  c323 e03800             	cpx #14*4
  4491  c326 d0ec               	bne .l
  4492  c328 a92400             	lda #'$'
  4493  c32b 20eec3             	jsr fiputc
  4494  c32e a522               	lda fiet
  4495  c330 4c29c4             	jmp fihex8
  4496  c333 a90300             .found	lda #3
  4497  c336 852a               	sta fit1
  4498  c338 e8                 -	inx
  4499  c339 bf67c81d           	lda+3 CBL+fitypes,x
  4500  c33d 20eec3             	jsr fiputc
  4501  c340 c62a               	dec fit1
  4502  c342 d0f4               	bne -
  4503  c344 60                 	rts
  4504                          
  4505                          	!zone fidatetext
  4506                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
  4507  c345 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
  4508  c347 852e               	sta fidate
  4509  c349 c8                 	iny
  4510  c34a c8                 	iny
  4511  c34b b11e               	lda (fient),y
  4512  c34d 8530               	sta fitime
  4513  c34f a52e               	lda fidate
  4514  c351 d003               	bne +
  4515  c353 4cddc3             .none0	jmp .none
  4516  c356 4a                 +	lsr
  4517  c357 4a                 	lsr
  4518  c358 4a                 	lsr
  4519  c359 4a                 	lsr
  4520  c35a 4a                 	lsr
  4521  c35b 290f00             	and #$000f
  4522  c35e f0f3               	beq .none0
  4523  c360 c90d00             	cmp #13
  4524  c363 b0ee               	bcs .none0
  4525  c365 852a               	sta fit1		; month
  4526  c367 a52e               	lda fidate
  4527  c369 291f00             	and #$001f
  4528  c36c 2043c4             	jsr fidec2
  4529  c36f a92d00             	lda #'-'
  4530  c372 20eec3             	jsr fiputc
  4531  c375 a52a               	lda fit1		; the month's name
  4532  c377 3a                 	dec
  4533  c378 852c               	sta fit2
  4534  c37a 0a                 	asl
  4535  c37b 652c               	adc fit2
  4536  c37d aa                 	tax
  4537  c37e a90300             	lda #3
  4538  c381 852c               	sta fit2
  4539  c383 bf43c81d           -	lda+3 CBL+fimonths,x
  4540  c387 20eec3             	jsr fiputc
  4541  c38a e8                 	inx
  4542  c38b c62c               	dec fit2
  4543  c38d d0f4               	bne -
  4544  c38f a92d00             	lda #'-'
  4545  c392 20eec3             	jsr fiputc
  4546  c395 a52e               	lda fidate
  4547  c397 eb                 	xba
  4548  c398 4a                 	lsr
  4549  c399 297f00             	and #$007f
  4550  c39c c96400             	cmp #100
  4551  c39f 9003               	bcc +
  4552  c3a1 e96400             	sbc #100
  4553  c3a4 2043c4             +	jsr fidec2
  4554  c3a7 a524               	lda fishort
  4555  c3a9 f001               	beq +
  4556  c3ab 60                 	rts
  4557  c3ac a92000             +	lda #' '
  4558  c3af 20eec3             	jsr fiputc
  4559  c3b2 a530               	lda fitime
  4560  c3b4 eb                 	xba
  4561  c3b5 29ff00             	and #$00ff
  4562  c3b8 c91800             -	cmp #24
  4563  c3bb 9005               	bcc +
  4564  c3bd e91800             	sbc #24
  4565  c3c0 80f6               	bra -
  4566  c3c2 2043c4             +	jsr fidec2
  4567  c3c5 a93a00             	lda #':'
  4568  c3c8 20eec3             	jsr fiputc
  4569  c3cb a530               	lda fitime
  4570  c3cd 29ff00             	and #$00ff
  4571  c3d0 c93c00             -	cmp #60
  4572  c3d3 9005               	bcc +
  4573  c3d5 e93c00             	sbc #60
  4574  c3d8 80f6               	bra -
  4575  c3da 4c43c4             +	jmp fidec2
  4576  c3dd a939c82011c4       .none	+PUTS finodate
  4577  c3e3 a524               	lda fishort
  4578  c3e5 d006               	bne +
  4579  c3e7 a20600             	ldx #6
  4580  c3ea 4c00c4             	jmp fispaces
  4581  c3ed 60                 +	rts
  4582                          
  4583                          ; ---------------------------------------------------------------- output
  4584                          
  4585                          	!zone fiputc
  4586                          fiputc				; print A's low byte (A 8 or 16 bits)
  4587  c3ee 08                 	php
  4588  c3ef e220               	+A8
  4589  c3f1 8f12fc1b           	sta FI_CHAROUT
  4590  c3f5 8f13fc1b           	sta FI_REGISTER
  4591  c3f9 28                 	plp
  4592  c3fa 60                 	rts
  4593                          	!al
  4594                          
  4595  c3fb a90d00             ficr	lda #$0d
  4596  c3fe 80ee               	bra fiputc
  4597                          
  4598                          fispaces			; X spaces (none if X is 0 or negative)
  4599  c400 e00000             	cpx #0
  4600  c403 f00b               	beq +
  4601  c405 3009               	bmi +
  4602  c407 a92000             	lda #' '
  4603  c40a 20eec3             	jsr fiputc
  4604  c40d ca                 	dex
  4605  c40e 80f0               	bra fispaces
  4606  c410 60                 +	rts
  4607                          
  4608                          fiputs				; print the string at A (this bank, 0 ended)
  4609  c411 8500               	sta fisp
  4610  c413 a91d00             	lda #CBL >> 16
  4611  c416 8502               	sta fisp+2
  4612  c418 a00000             	ldy #0
  4613  c41b b700               -	lda [fisp],y
  4614  c41d 29ff00             	and #$00ff
  4615  c420 f006               	beq +
  4616  c422 20eec3             	jsr fiputc
  4617  c425 c8                 	iny
  4618  c426 80f3               	bra -
  4619  c428 60                 +	rts
  4620                          
  4621                          fihex8				; A's low byte in hex
  4622  c429 48                 	pha
  4623  c42a 4a                 	lsr
  4624  c42b 4a                 	lsr
  4625  c42c 4a                 	lsr
  4626  c42d 4a                 	lsr
  4627  c42e 2032c4             	jsr fihexdig
  4628  c431 68                 	pla
  4629                          fihexdig			; the hex digit for A's low 4 bits
  4630  c432 290f00             	and #$000f
  4631  c435 c90a00             	cmp #10
  4632  c438 9003               	bcc +
  4633  c43a 690600             	adc #6
  4634  c43d 693000             +	adc #'0'
  4635  c440 4ceec3             	jmp fiputc
  4636                          
  4637                          fidec2				; A (0-99) as two digits
  4638  c443 a20000             	ldx #0
  4639  c446 c90a00             -	cmp #10
  4640  c449 9006               	bcc +
  4641  c44b e90a00             	sbc #10
  4642  c44e e8                 	inx
  4643  c44f 80f5               	bra -
  4644  c451 48                 +	pha
  4645  c452 8a                 	txa
  4646  c453 18                 	clc
  4647  c454 693000             	adc #'0'
  4648  c457 20eec3             	jsr fiputc
  4649  c45a 68                 	pla
  4650  c45b 18                 	clc
  4651  c45c 693000             	adc #'0'
  4652  c45f 4ceec3             	jmp fiputc
  4653                          
  4654                          	!zone fiputdec
  4655                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
  4656  c462 8514               	sta fiwidth
  4657  c464 a20000             	ldx #0
  4658  c467 2093c4             -	jsr fidiv10
  4659  c46a 9508               	sta fidigs,x
  4660  c46c e8                 	inx
  4661  c46d a504               	lda finum
  4662  c46f 0506               	ora finum+2
  4663  c471 d0f4               	bne -
  4664  c473 862c               	stx fit2
  4665  c475 a514               	lda fiwidth
  4666  c477 38                 	sec
  4667  c478 e52c               	sbc fit2
  4668  c47a aa                 	tax
  4669  c47b 2000c4             	jsr fispaces
  4670  c47e a62c               	ldx fit2
  4671  c480 ca                 -	dex
  4672  c481 b508               	lda fidigs,x
  4673  c483 29ff00             	and #$00ff
  4674  c486 18                 	clc
  4675  c487 693000             	adc #'0'
  4676  c48a 20eec3             	jsr fiputc
  4677  c48d e00000             	cpx #0
  4678  c490 d0ee               	bne -
  4679  c492 60                 	rts
  4680                          
  4681                          fidiv10				; finum /= 10, A = the remainder
  4682  c493 a90000             	lda #0
  4683  c496 a02000             	ldy #32
  4684  c499 0604               -	asl finum
  4685  c49b 2606               	rol finum+2
  4686  c49d 2a                 	rol
  4687  c49e c90a00             	cmp #10
  4688  c4a1 9005               	bcc +
  4689  c4a3 e90a00             	sbc #10
  4690  c4a6 e604               	inc finum
  4691  c4a8 88                 +	dey
  4692  c4a9 d0ee               	bne -
  4693  c4ab 60                 	rts
  4694                          
  4695                          ; ---------------------------------------------------------------- input
  4696                          
  4697                          	!zone figetline
  4698                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
  4699  c4ac a20000             	ldx #0
  4700  c4af e220               .l	+A8
  4701  c4b1 af00fc1b           	lda FI_KEYQ_SIZE
  4702  c4b5 f0f8               	beq .l
  4703  c4b7 af01fc1b           	lda FI_KEYQ_WAITING
  4704  c4bb 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  4705  c4bf c90d               	cmp #$0d
  4706  c4c1 f02d               	beq .cr
  4707  c4c3 c908               	cmp #$08
  4708  c4c5 f012               	beq .bs
  4709  c4c7 c920               	cmp #$20
  4710  c4c9 90e4               	bcc .l
  4711  c4cb e04600             	cpx #70
  4712  c4ce b0df               	bcs .l
  4713  c4d0 9d001c             	sta FI_LINE,x
  4714  c4d3 20eec3             	jsr fiputc
  4715  c4d6 e8                 	inx
  4716  c4d7 80d6               	bra .l
  4717  c4d9 e00000             .bs	cpx #0
  4718  c4dc f0d1               	beq .l
  4719  c4de a908               	lda #$08
  4720  c4e0 20eec3             	jsr fiputc
  4721  c4e3 a920               	lda #' '
  4722  c4e5 20eec3             	jsr fiputc
  4723  c4e8 a908               	lda #$08
  4724  c4ea 20eec3             	jsr fiputc
  4725  c4ed ca                 	dex
  4726  c4ee 80bf               	bra .l
  4727  c4f0 a900               .cr	lda #0
  4728  c4f2 9d001c             	sta FI_LINE,x
  4729  c4f5 c220               	+A16
  4730  c4f7 4cfbc3             	jmp ficr
  4731                          
  4732                          ; ---------------------------------------------------------------- text
  4733                          
  4734  c4fa 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
  4735  c511 46494c45523e00     fiprompt	!tx "FILER>", 0
  4736  c518 4f20202020202020...fihelp		!tx "O                volumes online", $0d
  4737  c538 50205b706174685d...		!tx "P [path]         set the prefix (P alone shows it)", $0d
  4738  c56b 43205b706174685d...		!tx "C [path]         catalog (the prefix if no path)", $0d
  4739  c59c 4420706174682020...		!tx "D path           delete a file or an empty directory", $0d
  4740  c5d1 52206f6c64206e65...		!tx "R old new        rename (in the same directory)", $0d
  4741  c601 434f2066726f6d20...		!tx "CO from to       copy a file", $0d
  4742  c61e 5320706174682061...		!tx "S path addr len [TYPE=xx]", $0d
  4743  c638 2020202020202020...		!tx "                 save memory to a file (hex; BIN if no TYPE)", $0d
  4744  c675 4c20706174682061...		!tx "L path addr      load a file into memory (hex)", $0d
  4745  c6a4 5420706174682074...		!tx "T path type      change a file's type (hex)", $0d
  4746  c6d0 5120202020202020...		!tx "Q                quit", $0d
  4747  c6e6 3f20202020202020...		!tx "?                these commands", $0d, 0
  4748  c707 3f0d00             fiq		!tx "?", $0d, 0
  4749  c70a 44656c6574652000   fidelq		!tx "Delete ", 0
  4750  c712 2028592f4e293f20...fiynq		!tx " (Y/N)? ", 0
  4751  c71b 4c6f616465642024...filoaded	!tx "Loaded $", 0
  4752  c724 2062797465732061...fibytesat	!tx " bytes at $", 0
  4753  c730 545950453d         fitypeeq	!tx "TYPE="
  4754  c735 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
  4755  c752 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
  4756  c75d 286572726f722024...fierrpar	!tx "(error $", 0
  4757  c766 4572726f72202400   fierrtxt	!tx "Error $", 0
  4758  c76e 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
  4759  c7c0 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
  4760  c7e7 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
  4761  c7f4 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
  4762  c806 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
  4763  c819 465245453a00       fifree40	!tx "FREE:", 0
  4764  c81f 20555345443a00     fiused40	!tx " USED:", 0
  4765  c826 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
  4766  c82e 2020523d00         fircol		!tx "  R=", 0
  4767  c833 2020413d2400       fiacol		!tx "  A=$", 0
  4768  c839 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
  4769  c843 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
  4770  c867 04                 fitypes		!byte $04
  4771  c868 545854             		!tx "TXT"
  4772  c86b 06                 		!byte $06
  4773  c86c 42494e             		!tx "BIN"
  4774  c86f 0f                 		!byte $0f
  4775  c870 444952             		!tx "DIR"
  4776  c873 19                 		!byte $19
  4777  c874 414442             		!tx "ADB"
  4778  c877 1a                 		!byte $1a
  4779  c878 415750             		!tx "AWP"
  4780  c87b 1b                 		!byte $1b
  4781  c87c 415350             		!tx "ASP"
  4782  c87f ef                 		!byte $ef
  4783  c880 504153             		!tx "PAS"
  4784  c883 f0                 		!byte $f0
  4785  c884 434d44             		!tx "CMD"
  4786  c887 fa                 		!byte $fa
  4787  c888 494e54             		!tx "INT"
  4788  c88b fb                 		!byte $fb
  4789  c88c 495652             		!tx "IVR"
  4790  c88f fc                 		!byte $fc
  4791  c890 424153             		!tx "BAS"
  4792  c893 fd                 		!byte $fd
  4793  c894 564152             		!tx "VAR"
  4794  c897 fe                 		!byte $fe
  4795  c898 52454c             		!tx "REL"
  4796  c89b ff                 		!byte $ff
  4797  c89c 535953             		!tx "SYS"
  4798  c89f 27                 fierrtab	!byte $27
  4799  c8a0 492f4f206572726f...		!tx "I/O error", 0
  4800  c8aa 28                 		!byte $28
  4801  c8ab 6e6f206465766963...		!tx "no device", 0
  4802  c8b5 2b                 		!byte $2b
  4803  c8b6 7772697465207072...		!tx "write protected", 0
  4804  c8c6 40                 		!byte $40
  4805  c8c7 696e76616c696420...		!tx "invalid pathname", 0
  4806  c8d8 42                 		!byte $42
  4807  c8d9 746f6f206d616e79...		!tx "too many files open", 0
  4808  c8ed 43                 		!byte $43
  4809  c8ee 696e76616c696420...		!tx "invalid reference number", 0
  4810  c907 44                 		!byte $44
  4811  c908 70617468206e6f74...		!tx "path not found", 0
  4812  c917 45                 		!byte $45
  4813  c918 766f6c756d65206e...		!tx "volume not found", 0
  4814  c929 46                 		!byte $46
  4815  c92a 66696c65206e6f74...		!tx "file not found", 0
  4816  c939 47                 		!byte $47
  4817  c93a 6475706c69636174...		!tx "duplicate file name", 0
  4818  c94e 48                 		!byte $48
  4819  c94f 6469736b2066756c...		!tx "disk full", 0
  4820  c959 49                 		!byte $49
  4821  c95a 766f6c756d652064...		!tx "volume directory full", 0
  4822  c970 4a                 		!byte $4a
  4823  c971 66696c6520747970...		!tx "file type mismatch", 0
  4824  c984 4b                 		!byte $4b
  4825  c985 756e737570706f72...		!tx "unsupported storage type", 0
  4826  c99e 4c                 		!byte $4c
  4827  c99f 656e64206f662066...		!tx "end of file", 0
  4828  c9ab 4d                 		!byte $4d
  4829  c9ac 706f736974696f6e...		!tx "position out of range", 0
  4830  c9c2 4e                 		!byte $4e
  4831  c9c3 6163636573732065...		!tx "access error", 0
  4832  c9d0 50                 		!byte $50
  4833  c9d1 66696c6520697320...		!tx "file is open", 0
  4834  c9de 52                 		!byte $52
  4835  c9df 6e6f742061205072...		!tx "not a ProDOS volume", 0
  4836  c9f3 56                 		!byte $56
  4837  c9f4 6261642062756666...		!tx "bad buffer address", 0
  4838  ca07 5a                 		!byte $5a
  4839  ca08 64616d6167656420...		!tx "damaged volume", 0
  4840  ca17 00                 		!byte 0
  4841  ca18 6572726f7200       		!tx "error", 0
  4842                          
  4843                          	!zone core_end
  4844                          core_end
