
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
   189  a500 08                 	php			; the caller's P
   190  a501 18                 	clc
   191  a502 fb                 	xce			; native; C = the caller's E
   192  a503 08                 	php			; (P with C = E, and the caller's widths)
   193  a504 c238               	rep #$38		; 16 bit A/X/Y, binary arithmetic (the caller's D flag comes
   194                          	!al			; back with its P)
   195                          	!rl
   196  a506 da                 	phx
   197  a507 5a                 	phy
   198  a508 0b                 	phd
   199  a509 8b                 	phb
   200                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   201  a50a a90011             	lda #MLIDP
   202  a50d 5b                 	tcd
   203  a50e f40000             	pea $0000
   204  a511 ab                 	plb
   205  a512 ab                 	plb
   206  a513 a5fe               	lda mlimagic
   207  a515 c9a7d5             	cmp #MAGIC
   208  a518 f003               	beq +
   209  a51a 20ada5             	jsr mliinit
   210  a51d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   211  a51f 8508               	sta ret
   212  a521 a30c               	lda 12,s
   213  a523 29ff00             	and #$00ff
   214  a526 850a               	sta ret+2
   215  a528 a30a               	lda 10,s
   216  a52a 18                 	clc
   217  a52b 690400             	adc #4			; return past them
   218  a52e 830a               	sta 10,s
   219  a530 a00100             	ldy #1
   220  a533 b708               	lda [ret],y
   221  a535 29ff00             	and #$00ff
   222  a538 8506               	sta callno
   223  a53a c8                 	iny
   224  a53b b708               	lda [ret],y
   225  a53d 850c               	sta parm
   226  a53f a00400             	ldy #4
   227  a542 b708               	lda [ret],y
   228  a544 29ff00             	and #$00ff
   229  a547 850e               	sta parm+2
   230  a549 a9ffff             	lda #$ffff
   231  a54c 8502               	sta curfcb
   232  a54e a506               	lda callno
   233  a550 38                 	sec
   234  a551 e9c000             	sbc #$c0
   235  a554 9021               	bcc .badcall
   236  a556 c91400             	cmp #$14
   237  a559 b01c               	bcs .badcall
   238  a55b aa                 	tax
   239                          	+A8

; ******** macro from mli816c.a
   159  a55c e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   240  a55e a70c               	lda [parm]		; the parameter count
   241  a560 df54a61d           	cmp+3 CBL+pcounts,x
   242                          	+A16

; ******** macro from mli816c.a
   163  a564 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   243  a566 d014               	bne .badcount
   244  a568 8a                 	txa
   245  a569 0a                 	asl
   246  a56a aa                 	tax
   247  a56b f47ea5             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   248  a56e 3b                 	tsc
   249  a56f 8500               	sta savesp
   250  a571 fc2ca6             	jsr (calltab,x)		; A = the error
   251  a574 7a                 	ply			; (the catch frame)
   252  a575 8008               	bra mli_done
   253                          .badcall
   254  a577 a90100             	lda #$01
   255  a57a 8003               	bra mli_done
   256                          .badcount
   257  a57c a90400             	lda #$04
   258                          
   259                          	!zone mli_done
   260                          mli_done			; A = the error
   261                          	+AXY16

; ******** macro from mli816c.a
   172  a57f c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   262  a581 29ff00             	and #$00ff
   263  a584 8504               	sta errw
   264  a586 a602               	ldx curfcb		; an FCB that was being worked on goes back
   265  a588 3003               	bmi +
   266  a58a 2025b4             	jsr putfcb
   267                          +	+A8			;

; ******** macro from mli816c.a
   159  a58d e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   267                           the caller's P: carry set and Z clear on an error, else
   268  a58f a309               	lda 9,s			; carry clear and Z set; N clear
   269  a591 297c               	and #$7c
   270  a593 a604               	ldx errw
   271  a595 d004               	bne +
   272  a597 0902               	ora #$02
   273  a599 8002               	bra ++
   274  a59b 0901               +	ora #$01
   275  a59d 8309               ++	sta 9,s
   276                          	+A16

; ******** macro from mli816c.a
   163  a59f c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   277  a5a1 ab                 	plb
   278  a5a2 2b                 	pld
   279  a5a3 7a                 	ply
   280  a5a4 fa                 	plx
   281  a5a5 28                 	plp			; the caller's widths,
   282  a5a6 fb                 	xce			; and mode
   283  a5a7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   284  a5ab 28                 	plp
   285  a5ac 6b                 	rtl
   286                          
   287                          	!zone mliinit
   288                          mliinit				; the first call since power on or reset: nothing open, no prefix
   289  a5ad a2fe00             	ldx #254
   290  a5b0 9e0019             -	stz FCBT,x
   291  a5b3 ca                 	dex
   292  a5b4 ca                 	dex
   293  a5b5 10f9               	bpl -
   294  a5b7 a9a7d5             	lda #MAGIC
   295  a5ba 85fe               	sta mlimagic
   296                          	; (falls into bootprefix)
   297                          
   298                          	!zone bootprefix
   299                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   300  a5bc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   301  a5bf 643c               	stz t4
   302  a5c1 a53c               .d	lda t4
   303  a5c3 8518               	sta io_dev
   304  a5c5 a90200             	lda #2
   305  a5c8 2010a8             	jsr rd_blk_nt
   306  a5cb d008               	bne .next
   307  a5cd a90013             	lda #BLK
   308  a5d0 201ca9             	jsr isvolhdr
   309  a5d3 b00a               	bcs .found
   310  a5d5 e63c               .next	inc t4
   311  a5d7 a53c               	lda t4
   312  a5d9 c91000             	cmp #16
   313  a5dc d0e3               	bne .d
   314  a5de 60                 	rts
   315                          .found	+AXY8			;

; ******** macro from mli816c.a
   167  a5df e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   315                           (ep: the header)
   316  a5e1 b222               	lda (ep)
   317  a5e3 290f               	and #$0f
   318  a5e5 aa                 	tax
   319  a5e6 e8                 	inx
   320  a5e7 e8                 	inx
   321  a5e8 8e001a             	stx PREFIX
   322  a5eb a92f               	lda #'/'
   323  a5ed 8d011a             	sta PREFIX+1
   324  a5f0 9d001a             	sta PREFIX,x
   325  a5f3 a001               	ldy #1
   326  a5f5 98                 -	tya
   327  a5f6 1a                 	inc
   328  a5f7 cd001a             	cmp PREFIX
   329  a5fa f008               	beq +
   330  a5fc b122               	lda (ep),y
   331  a5fe 99011a             	sta PREFIX+1,y
   332  a601 c8                 	iny
   333  a602 80f1               	bra -
   334                          +	+AXY16

; ******** macro from mli816c.a
   172  a604 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   335  a606 60                 	rts
   336                          
   337                          	!zone throw
   338                          throw				; A = the error: back to the innermost catch (with A = the error)
   339                          	+AXY16

; ******** macro from mli816c.a
   172  a607 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   340  a609 29ff00             	and #$00ff
   341  a60c a600               	ldx savesp
   342  a60e 9a                 	txs
   343  a60f 60                 	rts
   344                          
   345                          	!zone trycall
   346                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   347  a610 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   348  a612 48                 	pha
   349  a613 f422a6             	pea .caught-1
   350  a616 3b                 	tsc
   351  a617 8500               	sta savesp
   352  a619 2029a6             	jsr .go
   353  a61c aa                 	tax
   354  a61d 68                 	pla			; (the catch frame)
   355  a61e 68                 	pla
   356  a61f 8500               	sta savesp
   357  a621 8a                 	txa
   358  a622 60                 	rts
   359                          .caught
   360  a623 aa                 	tax
   361  a624 68                 	pla
   362  a625 8500               	sta savesp
   363  a627 8a                 	txa
   364  a628 60                 	rts
   365                          .go
   366  a629 6c2011             	jmp (DPB+tryvec)
   367                          
   368                          	!zone calltab
   369                          calltab
   370  a62c 3aad2aaf9caf08b2...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   371  a63a c5b34bb444b53db8...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   372  a64a 64ba7eba71ba44bb...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   373                          	!zone pcounts
   374                          pcounts
   375  a654 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   376                          
   377                          ; ---------------------------------------------------------------- little helpers
   378                          
   379                          	!zone getptr
   380                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   381  a668 b70c               	lda [parm],y		; the 3 byte pointer there into it
   382  a66a 9500               	sta 0,x
   383  a66c c8                 	iny
   384  a66d c8                 	iny
   385  a66e b70c               	lda [parm],y
   386  a670 29ff00             	and #$00ff
   387  a673 9502               	sta 2,x
   388  a675 60                 	rts
   389                          
   390                          	!zone entoff
   391  a676 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   392                          	!zone bitmask
   393  a690 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   394                          
   395                          	!zone setep
   396                          setep				; ep = entry X (1-13) of the block at A (entry())
   397  a698 853e               	sta t5
   398  a69a 8a                 	txa
   399  a69b 0a                 	asl
   400  a69c aa                 	tax
   401  a69d bf74a61d           	lda CBL+entoff-2,x
   402  a6a1 18                 	clc
   403  a6a2 653e               	adc t5
   404  a6a4 8522               	sta ep
   405  a6a6 60                 	rts
   406                          
   407                          	!zone copyent
   408                          copyent				; ENT = the entry at ep
   409                          	+A8

; ******** macro from mli816c.a
   159  a6a7 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   410  a6a9 a00000             	ldy #0
   411  a6ac b122               -	lda (ep),y
   412  a6ae 99cc1a             	sta ENT,y
   413  a6b1 c8                 	iny
   414  a6b2 c02700             	cpy #39
   415  a6b5 d0f5               	bne -
   416                          	+A16

; ******** macro from mli816c.a
   163  a6b7 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   417  a6b9 60                 	rts
   418                          
   419                          	!zone zent
   420                          zent				; zero the entry at ep
   421                          	+A8

; ******** macro from mli816c.a
   159  a6ba e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   422  a6bc a900               	lda #0
   423  a6be a02600             	ldy #38
   424  a6c1 9122               -	sta (ep),y
   425  a6c3 88                 	dey
   426  a6c4 10fb               	bpl -
   427                          	+A16

; ******** macro from mli816c.a
   163  a6c6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   428  a6c8 60                 	rts
   429                          
   430                          	!zone clrname
   431                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   432                          	+A8

; ******** macro from mli816c.a
   159  a6c9 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   433  a6cb a900               	lda #0
   434  a6cd a00f00             	ldy #15
   435  a6d0 9122               -	sta (ep),y
   436  a6d2 88                 	dey
   437  a6d3 d0fb               	bne -
   438                          	+A16

; ******** macro from mli816c.a
   163  a6d5 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   439  a6d7 60                 	rts
   440                          
   441                          	!zone putname
   442                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   443                          	+A8

; ******** macro from mli816c.a
   159  a6d8 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   444  a6da b500               	lda 0,x
   445  a6dc f00f               	beq +
   446  a6de 8534               	sta t0
   447  a6e0 a00100             	ldy #1
   448  a6e3 b501               -	lda 1,x
   449  a6e5 9122               	sta (ep),y
   450  a6e7 e8                 	inx
   451  a6e8 c8                 	iny
   452  a6e9 c634               	dec t0
   453  a6eb d0f6               	bne -
   454                          +	+A16

; ******** macro from mli816c.a
   163  a6ed c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   455  a6ef 60                 	rts
   456                          
   457                          	!zone putwhen
   458                          putwhen				; when (date, time) into the entry at ep, +Y
   459  a6f0 a5a0               	lda when
   460  a6f2 9122               	sta (ep),y
   461  a6f4 c8                 	iny
   462  a6f5 c8                 	iny
   463  a6f6 a5a2               	lda when+2
   464  a6f8 9122               	sta (ep),y
   465  a6fa 60                 	rts
   466                          
   467                          	!zone zblk
   468                          zblk				; zero BLK / BLK2
   469  a6fb a2fe01             	ldx #510
   470  a6fe 9e0013             -	stz BLK,x
   471  a701 ca                 	dex
   472  a702 ca                 	dex
   473  a703 10f9               	bpl -
   474  a705 60                 	rts
   475                          	!zone zblk2
   476                          zblk2
   477  a706 a2fe01             	ldx #510
   478  a709 9e0015             -	stz BLK2,x
   479  a70c ca                 	dex
   480  a70d ca                 	dex
   481  a70e 10f9               	bpl -
   482  a710 60                 	rts
   483                          
   484                          	!zone dirtyor
   485                          dirtyor				; f_dirty |= A
   486                          	+A8

; ******** macro from mli816c.a
   159  a711 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   487  a713 0546               	ora f_dirty
   488  a715 8546               	sta f_dirty
   489                          	+A16

; ******** macro from mli816c.a
   163  a717 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   490  a719 60                 	rts
   491                          	!zone dirtyand
   492                          dirtyand			; f_dirty &= A
   493                          	+A8

; ******** macro from mli816c.a
   159  a71a e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   494  a71c 2546               	and f_dirty
   495  a71e 8546               	sta f_dirty
   496                          	+A16

; ******** macro from mli816c.a
   163  a720 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   497  a722 60                 	rts
   498                          
   499                          	!zone div512
   500                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   501  a723 a5d2               	lda dv1
   502  a725 0a                 	asl
   503  a726 0a                 	asl
   504  a727 0a                 	asl
   505  a728 0a                 	asl
   506  a729 0a                 	asl
   507  a72a 0a                 	asl
   508  a72b 0a                 	asl
   509  a72c 85d2               	sta dv1
   510  a72e a5d0               	lda dv0
   511  a730 eb                 	xba
   512  a731 29ff00             	and #$00ff
   513  a734 4a                 	lsr
   514  a735 05d2               	ora dv1
   515  a737 60                 	rts
   516                          
   517                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   518                          ; day, hour << 8 | minute)
   519                          	!zone stamp
   520                          stamp
   521                          	+A8

; ******** macro from mli816c.a
   159  a738 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   522  a73a 8fb2fc1b           	sta IOC_UPDATE
   523                          	+A16

; ******** macro from mli816c.a
   163  a73e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   524  a740 afaffc1b           	lda IOC_YEAR
   525  a744 c96400             -	cmp #100
   526  a747 9005               	bcc +
   527  a749 e96400             	sbc #100
   528  a74c 80f6               	bra -
   529  a74e eb                 +	xba
   530  a74f 2900ff             	and #$ff00
   531  a752 0a                 	asl
   532  a753 85d4               	sta s0
   533  a755 afadfc1b           	lda IOC_MONTH
   534  a759 29ff00             	and #$00ff
   535  a75c 1a                 	inc
   536  a75d 0a                 	asl
   537  a75e 0a                 	asl
   538  a75f 0a                 	asl
   539  a760 0a                 	asl
   540  a761 0a                 	asl
   541  a762 05d4               	ora s0
   542  a764 85d4               	sta s0
   543  a766 afaefc1b           	lda IOC_DOM
   544  a76a 29ff00             	and #$00ff
   545  a76d 05d4               	ora s0
   546  a76f 85a0               	sta when
   547  a771 afaafc1b           	lda IOC_HOUR		; hour, then minute
   548  a775 eb                 	xba
   549  a776 85a2               	sta when+2
   550  a778 60                 	rts
   551                          
   552                          ; ---------------------------------------------------------------- block I/O
   553                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   554                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27 ($27 and
   555                          ; $2B, write protected, stay)
   556                          
   557                          	!as
   558                          	!zone blkset
   559                          blkset				; (8 bit A)
   560  a779 a518               	lda io_dev
   561  a77b 8f92fc1b           	sta IOB_DEVICE
   562  a77f a51a               	lda io_blk
   563  a781 8f93fc1b           	sta IOB_BLOCK
   564  a785 a51b               	lda io_blk+1
   565  a787 8f94fc1b           	sta IOB_BLOCK+1
   566  a78b a51c               	lda io_buf
   567  a78d 8f95fc1b           	sta IOB_ADDRESS
   568  a791 a51d               	lda io_buf+1
   569  a793 8f96fc1b           	sta IOB_ADDRESS+1
   570  a797 a51e               	lda io_buf+2
   571  a799 8f97fc1b           	sta IOB_ADDRESS+2
   572  a79d a900               	lda #0
   573  a79f 8f98fc1b           	sta IOB_ADDRESS+3
   574  a7a3 60                 	rts
   575                          	!zone blkread
   576                          blkread
   577                          	+A8

; ******** macro from mli816c.a
   159  a7a4 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   578  a7a6 2079a7             	jsr blkset
   579  a7a9 8f90fc1b           	sta IOB_READ
   580  a7ad 8009               	bra blkerr
   581                          	!zone blkwrite
   582                          blkwrite
   583                          	+A8

; ******** macro from mli816c.a
   159  a7af e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   584  a7b1 2079a7             	jsr blkset
   585  a7b4 8f91fc1b           	sta IOB_WRITE
   586                          	!zone blkerr
   587                          blkerr
   588  a7b8 af99fc1b           	lda IOB_ERROR
   589  a7bc f00e               	beq ++
   590  a7be c9e9               	cmp #$e9
   591  a7c0 d004               	bne +
   592  a7c2 a928               	lda #$28
   593  a7c4 8006               	bra ++
   594  a7c6 c9ea               +	cmp #$ea
   595  a7c8 d002               	bne ++
   596  a7ca a927               	lda #$27
   597                          ++	+A16

; ******** macro from mli816c.a
   163  a7cc c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   598  a7ce 29ff00             	and #$00ff
   599  a7d1 60                 	rts
   600                          
   601                          	!zone rdb
   602  a7d2 20a4a7             rdb	jsr blkread
   603                          	+THROWNZ

; ******** macro from mli816c.a
   177  a7d5 f003                beq .ok
   178  a7d7 4c07a6              jmp throw
   179                          .ok

; ******** Source: mli816c.a
   604  a7da 60                 	rts
   605                          	!zone wrb
   606  a7db 20afa7             wrb	jsr blkwrite
   607                          	+THROWNZ

; ******** macro from mli816c.a
   177  a7de f003                beq .ok
   178  a7e0 4c07a6              jmp throw
   179                          .ok

; ******** Source: mli816c.a
   608  a7e3 60                 	rts
   609                          
   610                          	!zone bufblk
   611                          bufblk				; io_blk = A, io_buf = BLK
   612  a7e4 a20013             	ldx #BLK
   613                          	!zone bufx
   614  a7e7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   615  a7e9 861c               	stx io_buf
   616  a7eb 641e               	stz io_buf+2
   617  a7ed 60                 	rts
   618                          
   619                          	!zone rd_blk
   620  a7ee 20e4a7             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   621  a7f1 80df               	bra rdb
   622                          	!zone wr_blk
   623  a7f3 20e4a7             wr_blk	jsr bufblk
   624  a7f6 80e3               	bra wrb
   625                          	!zone rd_blk2
   626  a7f8 a20015             rd_blk2	ldx #BLK2
   627  a7fb 20e7a7             	jsr bufx
   628  a7fe 80d2               	bra rdb
   629                          	!zone wr_blk2
   630  a800 a20015             wr_blk2	ldx #BLK2
   631  a803 20e7a7             	jsr bufx
   632  a806 80d3               	bra wrb
   633                          	!zone rd_vblk
   634  a808 a20017             rd_vblk	ldx #VBLK
   635  a80b 20e7a7             	jsr bufx
   636  a80e 80c2               	bra rdb
   637                          	!zone rd_blk_nt
   638                          rd_blk_nt			; (A = the error, not thrown)
   639  a810 20e4a7             	jsr bufblk
   640  a813 4ca4a7             	jmp blkread
   641                          
   642                          ; ---------------------------------------------------------------- paths
   643                          
   644                          	!zone goodname
   645                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   646                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   647                          	!rs
   648  a816 a560               	lda name
   649  a818 f029               	beq .no
   650  a81a c910               	cmp #16
   651  a81c b025               	bcs .no
   652  a81e a201               	ldx #1
   653  a820 b560               .l	lda name,x
   654  a822 c941               	cmp #'A'
   655  a824 9004               	bcc .nl
   656  a826 c95b               	cmp #'Z'+1
   657  a828 9010               	bcc .next
   658  a82a e001               .nl	cpx #1
   659  a82c f015               	beq .no
   660  a82e c92e               	cmp #'.'
   661  a830 f008               	beq .next
   662  a832 c930               	cmp #'0'
   663  a834 900d               	bcc .no
   664  a836 c93a               	cmp #'9'+1
   665  a838 b009               	bcs .no
   666  a83a e460               .next	cpx name
   667  a83c f003               	beq .yes
   668  a83e e8                 	inx
   669  a83f 80df               	bra .l
   670  a841 38                 .yes	sec
   671  a842 60                 	rts
   672  a843 18                 .no	clc
   673  a844 60                 	rts
   674                          	!al
   675                          	!rl
   676                          
   677                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   678                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   679                          	!zone fullpath
   680                          fullpath
   681                          	+AXY8

; ******** macro from mli816c.a
   167  a845 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   682  a847 a710               	lda [pp]
   683  a849 f004               	beq .bad1
   684  a84b c941               	cmp #65
   685  a84d 9003               	bcc +
   686  a84f 4ce1a8             .bad1	jmp .bad
   687  a852 8534               +	sta t0			; n
   688  a854 a200               	ldx #0			; len
   689  a856 a001               	ldy #1
   690  a858 b710               	lda [pp],y
   691  a85a c92f               	cmp #'/'
   692  a85c f014               	beq .copy
   693  a85e ae001a             	ldx PREFIX
   694  a861 f07e               	beq .bad
   695  a863 a000               	ldy #0
   696  a865 b9011a             -	lda PREFIX+1,y
   697  a868 99451a             	sta PATH+1,y
   698  a86b c8                 	iny
   699  a86c ca                 	dex
   700  a86d d0f6               	bne -
   701  a86f ae001a             	ldx PREFIX
   702  a872 8a                 .copy	txa
   703  a873 18                 	clc
   704  a874 6534               	adc t0
   705  a876 c941               	cmp #65
   706  a878 b067               	bcs .bad
   707  a87a a001               	ldy #1
   708  a87c b710               -	lda [pp],y
   709  a87e 297f               	and #$7f
   710  a880 c961               	cmp #'a'
   711  a882 9006               	bcc +
   712  a884 c97b               	cmp #'z'+1
   713  a886 b002               	bcs +
   714  a888 e91f               	sbc #$1f		; (carry clear: - $20)
   715  a88a e8                 +	inx
   716  a88b 9d441a             	sta PATH,x
   717  a88e 98                 	tya
   718  a88f c8                 	iny
   719  a890 c534               	cmp t0
   720  a892 d0e8               	bne -
   721  a894 e002               	cpx #2			; a final / is allowed
   722  a896 9008               	bcc +
   723  a898 bd441a             	lda PATH,x
   724  a89b c92f               	cmp #'/'
   725  a89d d001               	bne +
   726  a89f ca                 	dex
   727  a8a0 8e441a             +	stx PATH
   728                          	; check the names: /NAME/NAME...
   729  a8a3 a201               	ldx #1
   730  a8a5 8a                 .name	txa
   731  a8a6 cd441a             	cmp PATH
   732  a8a9 f002               	beq +
   733  a8ab b031               	bcs .ok
   734  a8ad bd441a             +	lda PATH,x
   735  a8b0 c92f               	cmp #'/'
   736  a8b2 d02d               	bne .bad
   737  a8b4 e8                 	inx
   738  a8b5 a000               	ldy #0
   739  a8b7 8a                 .ch	txa
   740  a8b8 cd441a             	cmp PATH
   741  a8bb f002               	beq +
   742  a8bd b012               	bcs .end
   743  a8bf bd441a             +	lda PATH,x
   744  a8c2 c92f               	cmp #'/'
   745  a8c4 f00b               	beq .end
   746  a8c6 c00f               	cpy #15
   747  a8c8 f017               	beq .bad
   748  a8ca c8                 	iny
   749  a8cb 996011             	sta DPB+name,y
   750  a8ce e8                 	inx
   751  a8cf 80e6               	bra .ch
   752  a8d1 8460               .end	sty name
   753  a8d3 8636               	stx t1
   754  a8d5 2016a8             	jsr goodname
   755  a8d8 9007               	bcc .bad
   756  a8da a636               	ldx t1
   757  a8dc 80c7               	bra .name
   758                          .ok	+AXY16

; ******** macro from mli816c.a
   172  a8de c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   759  a8e0 60                 	rts
   760                          .bad	+AXY16

; ******** macro from mli816c.a
   172  a8e1 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   761  a8e3 a94000             	lda #$40
   762  a8e6 4c07a6             	jmp throw
   763                          
   764                          	!zone nextname
   765                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   766                          	!as			; clear at the end. 8 bit A, X, Y
   767                          	!rs
   768  a8e9 a624               	ldx pos
   769  a8eb 8a                 	txa
   770  a8ec cd441a             	cmp PATH
   771  a8ef f002               	beq +
   772  a8f1 b01f               	bcs .none
   773  a8f3 e8                 +	inx
   774  a8f4 a000               	ldy #0
   775  a8f6 8a                 .l	txa
   776  a8f7 cd441a             	cmp PATH
   777  a8fa f002               	beq +
   778  a8fc b00e               	bcs .end
   779  a8fe bd441a             +	lda PATH,x
   780  a901 c92f               	cmp #'/'
   781  a903 f007               	beq .end
   782  a905 c8                 	iny
   783  a906 996011             	sta DPB+name,y
   784  a909 e8                 	inx
   785  a90a 80ea               	bra .l
   786  a90c 8460               .end	sty name
   787  a90e 8624               	stx pos
   788  a910 38                 	sec
   789  a911 60                 	rts
   790  a912 18                 .none	clc
   791  a913 60                 	rts
   792                          	!al
   793                          	!rl
   794                          
   795                          	!zone nextname16
   796                          nextname16			; nextname from 16 bit code (carry as it says)
   797                          	+AXY8

; ******** macro from mli816c.a
   167  a914 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   798  a916 20e9a8             	jsr nextname
   799                          	+AXY16

; ******** macro from mli816c.a
   172  a919 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   800  a91b 60                 	rts
   801                          
   802                          	!zone isvolhdr
   803                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   804  a91c 8522               	sta ep
   805  a91e b222               	lda (ep)		; no previous block
   806  a920 d02e               	bne .no
   807  a922 a522               	lda ep
   808  a924 18                 	clc
   809  a925 690400             	adc #4
   810  a928 8522               	sta ep
   811                          	+A8

; ******** macro from mli816c.a
   159  a92a e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   812  a92c b222               	lda (ep)
   813  a92e 29f0               	and #$f0
   814  a930 c9f0               	cmp #$f0
   815  a932 d01a               	bne .no8
   816  a934 b222               	lda (ep)
   817  a936 290f               	and #$0f
   818  a938 f014               	beq .no8
   819  a93a a01f00             	ldy #$1f
   820  a93d b122               	lda (ep),y
   821  a93f c927               	cmp #$27
   822  a941 d00b               	bne .no8
   823  a943 c8                 	iny
   824  a944 b122               	lda (ep),y
   825  a946 c90d               	cmp #$0d
   826  a948 d004               	bne .no8
   827                          	+A16

; ******** macro from mli816c.a
   163  a94a c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   828  a94c 38                 	sec
   829  a94d 60                 	rts
   830                          .no8	+A16

; ******** macro from mli816c.a
   163  a94e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   831  a950 18                 .no	clc
   832  a951 60                 	rts
   833                          
   834                          	!zone samename
   835                          samename			; Z set if the entry at ep has the counted name name
   836                          	+AXY8

; ******** macro from mli816c.a
   167  a952 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   837  a954 b222               	lda (ep)
   838  a956 290f               	and #$0f
   839  a958 c560               	cmp name
   840  a95a d010               	bne .out
   841  a95c aa                 	tax
   842  a95d f00d               	beq .out
   843  a95f a001               	ldy #1
   844  a961 b122               -	lda (ep),y
   845  a963 d96011             	cmp DPB+name,y
   846  a966 d004               	bne .out
   847  a968 c8                 	iny
   848  a969 ca                 	dex
   849  a96a d0f5               	bne -
   850                          .out	+AXY16			;

; ******** macro from mli816c.a
   172  a96c c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   850                           (Z kept)
   851  a96e 60                 	rts
   852                          
   853                          	!zone findvol
   854                          findvol				; the device with the volume called name: carry set, A = it
   855  a96f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   856  a971 a53c               -	lda t4
   857  a973 8518               	sta io_dev
   858  a975 a90200             	lda #2
   859  a978 2010a8             	jsr rd_blk_nt
   860  a97b d016               	bne .next
   861  a97d a90013             	lda #BLK
   862  a980 201ca9             	jsr isvolhdr
   863  a983 900e               	bcc .next
   864  a985 a90013             	lda #BLK
   865  a988 a20100             	ldx #1
   866  a98b 2098a6             	jsr setep
   867  a98e 2052a9             	jsr samename
   868  a991 f00b               	beq .found
   869  a993 e63c               .next	inc t4
   870  a995 a53c               	lda t4
   871  a997 c91000             	cmp #16
   872  a99a d0d5               	bne -
   873  a99c 18                 	clc
   874  a99d 60                 	rts
   875  a99e a53c               .found	lda t4
   876  a9a0 38                 	sec
   877  a9a1 60                 	rts
   878                          
   879                          	!zone name2rname
   880                          name2rname
   881  a9a2 a20e00             	ldx #14
   882  a9a5 b560               -	lda name,x
   883  a9a7 9570               	sta rname,x
   884  a9a9 ca                 	dex
   885  a9aa ca                 	dex
   886  a9ab 10f8               	bpl -
   887  a9ad 60                 	rts
   888                          
   889                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   890                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   891                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   892                          ; E_VOLNF ($45). Block errors are thrown
   893                          	!zone dirok
   894                          dirok				; throws E_BADBLK ($5A) unless block A can be in a directory's
   895  a9ae c90200             	cmp #2			; chain: not a boot block, not past the end, not the bitmap
   896  a9b1 9015               	bcc .bad		; (vb_bm, vb_total: volinfo). keeps A
   897  a9b3 c528               	cmp vb_total
   898  a9b5 b011               	bcs .bad
   899  a9b7 48                 	pha
   900  a9b8 201bab             	jsr nbitmap
   901  a9bb 853e               	sta t5
   902  a9bd a301               	lda 1,s
   903  a9bf 38                 	sec
   904  a9c0 e526               	sbc vb_bm
   905  a9c2 c53e               	cmp t5
   906  a9c4 68                 	pla			; (the carry stays)
   907  a9c5 9001               	bcc .bad
   908  a9c7 60                 	rts
   909  a9c8 a95a00             .bad	lda #$5a
   910  a9cb 4c07a6             	jmp throw
   911                          
   912                          	!zone dirread
   913                          dirread				; read block A of a directory's chain, which comes after block X
   914  a9ce 863c               	stx t4			; (0: the key block), into BLK. Throws E_BADBLK ($5A) for a
   915  a9d0 20aea9             	jsr dirok		; damaged chain: a block that can't be a directory's, or one
   916  a9d3 20eea7             	jsr rd_blk		; whose previous pointer isn't X (so a loop is caught at once)
   917  a9d6 ad0013             	lda BLK
   918  a9d9 c53c               	cmp t4
   919  a9db d001               	bne .bad
   920  a9dd 60                 	rts
   921  a9de a95a00             .bad	lda #$5a
   922  a9e1 4c07a6             	jmp throw
   923                          
   924                          	!zone lookup
   925                          lookup
   926  a9e4 642a               	stz r_dev
   927  a9e6 642c               	stz r_isvol
   928  a9e8 642e               	stz r_dirkey
   929  a9ea 6430               	stz r_block
   930  a9ec 6432               	stz r_entno
   931                          	+AXY8

; ******** macro from mli816c.a
   167  a9ee e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   932  a9f0 a901               	lda #1
   933  a9f2 8524               	sta pos
   934  a9f4 20e9a8             	jsr nextname
   935                          	+AXY16

; ******** macro from mli816c.a
   172  a9f7 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   936  a9f9 206fa9             	jsr findvol
   937  a9fc b004               	bcs +
   938  a9fe a94500             	lda #$45
   939  aa01 60                 	rts
   940  aa02 852a               +	sta r_dev
   941  aa04 8518               	sta io_dev
   942  aa06 20fcaa             	jsr volinfo		; (vb_bm, vb_total: for the directory chains)
   943  aa09 a90200             	lda #2
   944  aa0c 852e               	sta r_dirkey
   945  aa0e 20a2a9             	jsr name2rname
   946  aa11 2014a9             	jsr nextname16
   947  aa14 b012               	bcs .loop
   948  aa16 e62c               	inc r_isvol
   949  aa18 a90013             	lda #BLK
   950  aa1b a20100             	ldx #1
   951  aa1e 2098a6             	jsr setep
   952  aa21 20a7a6             	jsr copyent
   953  aa24 a90000             	lda #0
   954  aa27 60                 	rts
   955  aa28 20a2a9             .loop	jsr name2rname
   956  aa2b 64ac               	stz w4			; the previous block
   957  aa2d a52e               	lda r_dirkey		; search the directory r_dirkey for name
   958  aa2f 85a4               	sta w0			; b
   959  aa31 a90200             	lda #2
   960  aa34 85a6               	sta w1			; e
   961  aa36 64a8               	stz w2			; found
   962  aa38 6430               	stz r_block
   963  aa3a a5a4               .blk	lda w0
   964  aa3c f051               	beq .after
   965  aa3e a6ac               	ldx w4
   966  aa40 20cea9             	jsr dirread
   967  aa43 a5a6               .ent	lda w1
   968  aa45 c90e00             	cmp #14
   969  aa48 b035               	bcs .nextblk
   970  aa4a a90013             	lda #BLK
   971  aa4d a6a6               	ldx w1
   972  aa4f 2098a6             	jsr setep
   973  aa52 b222               	lda (ep)
   974  aa54 29f000             	and #$00f0
   975  aa57 d00e               	bne .used
   976  aa59 a530               	lda r_block		; a deleted entry: the first free slot
   977  aa5b d01e               	bne .cont
   978  aa5d a5a4               	lda w0
   979  aa5f 8530               	sta r_block
   980  aa61 a5a6               	lda w1
   981  aa63 8532               	sta r_entno
   982  aa65 8014               	bra .cont
   983  aa67 2052a9             .used	jsr samename
   984  aa6a d00f               	bne .cont
   985  aa6c a5a4               	lda w0
   986  aa6e 8530               	sta r_block
   987  aa70 a5a6               	lda w1
   988  aa72 8532               	sta r_entno
   989  aa74 20a7a6             	jsr copyent
   990  aa77 e6a8               	inc w2
   991  aa79 8014               	bra .after
   992  aa7b e6a6               .cont	inc w1
   993  aa7d 80c4               	bra .ent
   994                          .nextblk
   995  aa7f a5a4               	lda w0
   996  aa81 85ac               	sta w4
   997  aa83 ad0213             	lda BLK+2
   998  aa86 85a4               	sta w0
   999  aa88 a90100             	lda #1
  1000  aa8b 85a6               	sta w1
  1001  aa8d 80ab               	bra .blk
  1002  aa8f 2014a9             .after	jsr nextname16
  1003  aa92 a90000             	lda #0
  1004  aa95 2a                 	rol
  1005  aa96 85aa               	sta w3			; more
  1006  aa98 a5a8               	lda w2
  1007  aa9a d00c               	bne .found
  1008  aa9c a5aa               	lda w3
  1009  aa9e f004               	beq +
  1010  aaa0 a94400             	lda #$44
  1011  aaa3 60                 	rts
  1012  aaa4 a94600             +	lda #$46
  1013  aaa7 60                 	rts
  1014  aaa8 a5aa               .found	lda w3
  1015  aaaa d001               	bne +
  1016  aaac 60                 	rts			; (A = 0)
  1017  aaad adcc1a             +	lda ENT			; a file in the middle of the path?
  1018  aab0 29f000             	and #$00f0
  1019  aab3 c9d000             	cmp #$00d0
  1020  aab6 f004               	beq +
  1021  aab8 a94400             	lda #$44
  1022  aabb 60                 	rts
  1023  aabc addd1a             +	lda ENT+$11
  1024  aabf 852e               	sta r_dirkey
  1025  aac1 4c28aa             	jmp .loop
  1026                          
  1027                          	!zone isopen
  1028                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
  1029  aac4 a20000             	ldx #0
  1030  aac7 bd0019             .l	lda FCBT+F_USED,x
  1031  aaca 29ff00             	and #$00ff
  1032  aacd f021               	beq .next
  1033  aacf bd0119             	lda FCBT+F_DEV,x
  1034  aad2 29ff00             	and #$00ff
  1035  aad5 c52a               	cmp r_dev
  1036  aad7 d017               	bne .next
  1037  aad9 bd0c19             	lda FCBT+F_DIRBLK,x
  1038  aadc c530               	cmp r_block
  1039  aade d010               	bne .next
  1040  aae0 bd0719             	lda FCBT+F_ENTNO,x
  1041  aae3 29ff00             	and #$00ff
  1042  aae6 c532               	cmp r_entno
  1043  aae8 d006               	bne .next
  1044  aaea a95000             	lda #$50
  1045  aaed 4c07a6             	jmp throw
  1046  aaf0 8a                 .next	txa
  1047  aaf1 18                 	clc
  1048  aaf2 692000             	adc #32
  1049  aaf5 aa                 	tax
  1050  aaf6 e00001             	cpx #256
  1051  aaf9 d0cc               	bne .l
  1052  aafb 60                 	rts
  1053                          
  1054                          ; ---------------------------------------------------------------- the bitmap
  1055                          
  1056                          	!zone volinfo
  1057                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1058  aafc a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1059  aaff 2008a8             	jsr rd_vblk
  1060  ab02 a90017             	lda #VBLK
  1061  ab05 201ca9             	jsr isvolhdr
  1062  ab08 b006               	bcs +
  1063  ab0a a95200             	lda #$52
  1064  ab0d 4c07a6             	jmp throw
  1065  ab10 ad2717             +	lda VBLK+4+$23
  1066  ab13 8526               	sta vb_bm
  1067  ab15 ad2917             	lda VBLK+4+$25
  1068  ab18 8528               	sta vb_total
  1069  ab1a 60                 	rts
  1070                          
  1071                          	!zone nbitmap
  1072                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1073  ab1b a528               	lda vb_total
  1074  ab1d 18                 	clc
  1075  ab1e 69ff0f             	adc #$0fff
  1076  ab21 6a                 	ror
  1077  ab22 4a                 	lsr
  1078  ab23 4a                 	lsr
  1079  ab24 4a                 	lsr
  1080  ab25 4a                 	lsr
  1081  ab26 4a                 	lsr
  1082  ab27 4a                 	lsr
  1083  ab28 4a                 	lsr
  1084  ab29 4a                 	lsr
  1085  ab2a 4a                 	lsr
  1086  ab2b 4a                 	lsr
  1087  ab2c 4a                 	lsr
  1088  ab2d 60                 	rts
  1089                          
  1090                          	!zone alloc
  1091                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1092  ab2e 20fcaa             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1093  ab31 201bab             	jsr nbitmap
  1094  ab34 853a               	sta t3
  1095  ab36 643c               	stz t4			; k: the bitmap block
  1096  ab38 a53c               .k	lda t4
  1097  ab3a c53a               	cmp t3
  1098  ab3c b074               	bcs .full
  1099  ab3e 18                 	clc
  1100  ab3f 6526               	adc vb_bm
  1101  ab41 20f8a7             	jsr rd_blk2
  1102  ab44 a00000             	ldy #0
  1103  ab47 b90015             .i	lda BLK2,y
  1104  ab4a 29ff00             	and #$00ff
  1105  ab4d d00a               	bne .found
  1106  ab4f c8                 	iny
  1107  ab50 c00002             	cpy #512
  1108  ab53 d0f2               	bne .i
  1109  ab55 e63c               	inc t4
  1110  ab57 80df               	bra .k
  1111  ab59 a20000             .found	ldx #0			; the first free block in this byte
  1112                          	+A8

; ******** macro from mli816c.a
   159  ab5c e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1113  ab5e 0a                 -	asl
  1114  ab5f b003               	bcs +
  1115  ab61 e8                 	inx
  1116  ab62 80fa               	bra -
  1117                          +	+A16

; ******** macro from mli816c.a
   163  ab64 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1118  ab66 8636               	stx t1
  1119  ab68 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1120  ab6a eb                 	xba
  1121  ab6b 2900ff             	and #$ff00
  1122  ab6e 0a                 	asl
  1123  ab6f 0a                 	asl
  1124  ab70 0a                 	asl
  1125  ab71 0a                 	asl
  1126  ab72 8538               	sta t2
  1127  ab74 98                 	tya
  1128  ab75 0a                 	asl
  1129  ab76 0a                 	asl
  1130  ab77 0a                 	asl
  1131  ab78 18                 	clc
  1132  ab79 6538               	adc t2
  1133  ab7b 6536               	adc t1
  1134  ab7d 8538               	sta t2
  1135  ab7f c528               	cmp vb_total
  1136  ab81 b035               	bcs .bad		; a free bit past the end: a damaged bitmap
  1137  ab83 c90600             	cmp #6			; (or for a boot, volume directory or bitmap block)
  1138  ab86 9030               	bcc .bad
  1139  ab88 38                 	sec
  1140  ab89 e526               	sbc vb_bm
  1141  ab8b c53a               	cmp t3
  1142  ab8d 9029               	bcc .bad
  1143                          	+A8

; ******** macro from mli816c.a
   159  ab8f e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1144  ab91 bf90a61d           	lda CBL+bitmask,x
  1145  ab95 49ff               	eor #$ff
  1146  ab97 390015             	and BLK2,y
  1147  ab9a 990015             	sta BLK2,y
  1148                          	+A16

; ******** macro from mli816c.a
   163  ab9d c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1149  ab9f a53c               	lda t4
  1150  aba1 18                 	clc
  1151  aba2 6526               	adc vb_bm
  1152  aba4 2000a8             	jsr wr_blk2
  1153  aba7 2006a7             	jsr zblk2
  1154  abaa a538               	lda t2
  1155  abac 2000a8             	jsr wr_blk2
  1156  abaf a538               	lda t2
  1157  abb1 60                 	rts
  1158  abb2 a94800             .full	lda #$48
  1159  abb5 4c07a6             	jmp throw
  1160  abb8 a95a00             .bad	lda #$5a
  1161  abbb 4c07a6             	jmp throw
  1162                          
  1163                          	!zone release
  1164                          release				; free block A of io_dev (0 is ignored: a sparse pointer).
  1165  abbe c90000             	cmp #0			; E_BADBLK ($5A, a damaged volume) for a block past the end, a
  1166  abc1 d001               	bne +			; boot or volume directory block (0-5) or a bitmap block
  1167  abc3 60                 	rts
  1168  abc4 8538               +	sta t2
  1169  abc6 20fcaa             	jsr volinfo
  1170  abc9 a538               	lda t2
  1171  abcb c528               	cmp vb_total
  1172  abcd b047               	bcs .bad
  1173  abcf c90600             	cmp #6
  1174  abd2 9042               	bcc .bad
  1175  abd4 201bab             	jsr nbitmap
  1176  abd7 853a               	sta t3
  1177  abd9 a538               	lda t2
  1178  abdb 38                 	sec
  1179  abdc e526               	sbc vb_bm
  1180  abde c53a               	cmp t3
  1181  abe0 9034               	bcc .bad
  1182  abe2 a538               	lda t2
  1183  abe4 eb                 	xba
  1184  abe5 29ff00             	and #$00ff
  1185  abe8 4a                 	lsr
  1186  abe9 4a                 	lsr
  1187  abea 4a                 	lsr
  1188  abeb 4a                 	lsr
  1189  abec 18                 	clc
  1190  abed 6526               	adc vb_bm
  1191  abef 853a               	sta t3
  1192  abf1 20f8a7             	jsr rd_blk2
  1193  abf4 a538               	lda t2
  1194  abf6 29ff0f             	and #$0fff
  1195  abf9 4a                 	lsr
  1196  abfa 4a                 	lsr
  1197  abfb 4a                 	lsr
  1198  abfc a8                 	tay
  1199  abfd a538               	lda t2
  1200  abff 290700             	and #$0007
  1201  ac02 aa                 	tax
  1202                          	+A8

; ******** macro from mli816c.a
   159  ac03 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1203  ac05 bf90a61d           	lda CBL+bitmask,x
  1204  ac09 190015             	ora BLK2,y
  1205  ac0c 990015             	sta BLK2,y
  1206                          	+A16

; ******** macro from mli816c.a
   163  ac0f c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1207  ac11 a53a               	lda t3
  1208  ac13 4c00a8             	jmp wr_blk2
  1209  ac16 a95a00             .bad	lda #$5a
  1210  ac19 4c07a6             	jmp throw
  1211                          
  1212                          	!zone freecount
  1213                          freecount			; A = the number of free blocks on io_dev
  1214  ac1c 20fcaa             	jsr volinfo
  1215  ac1f 6436               	stz t1			; n
  1216  ac21 a528               	lda vb_total
  1217  ac23 853c               	sta t4			; the blocks left to look at
  1218  ac25 f058               	beq .done
  1219  ac27 643a               	stz t3			; k
  1220  ac29 a53a               .k	lda t3
  1221  ac2b 18                 	clc
  1222  ac2c 6526               	adc vb_bm
  1223  ac2e 20f8a7             	jsr rd_blk2
  1224  ac31 a00000             	ldy #0
  1225  ac34 b90015             .byte	lda BLK2,y
  1226  ac37 29ff00             	and #$00ff
  1227  ac3a 8538               	sta t2
  1228  ac3c a53c               	lda t4			; a whole byte?
  1229  ac3e c90800             	cmp #8
  1230  ac41 901d               	bcc .bits
  1231  ac43 a538               	lda t2
  1232  ac45 f00d               	beq .none
  1233  ac47 c9ff00             	cmp #$00ff
  1234  ac4a d014               	bne .bits
  1235  ac4c a536               	lda t1
  1236  ac4e 18                 	clc
  1237  ac4f 690800             	adc #8
  1238  ac52 8536               	sta t1
  1239  ac54 a53c               .none	lda t4
  1240  ac56 38                 	sec
  1241  ac57 e90800             	sbc #8
  1242  ac5a 853c               	sta t4
  1243  ac5c f021               	beq .done
  1244  ac5e 8015               	bra .nextbyte
  1245  ac60 a20800             .bits	ldx #8
  1246  ac63 0638               .bit	asl t2
  1247  ac65 a538               	lda t2
  1248  ac67 890001             	bit #$0100
  1249  ac6a f002               	beq +
  1250  ac6c e636               	inc t1
  1251  ac6e c63c               +	dec t4
  1252  ac70 f00d               	beq .done
  1253  ac72 ca                 	dex
  1254  ac73 d0ee               	bne .bit
  1255                          .nextbyte
  1256  ac75 c8                 	iny
  1257  ac76 c00002             	cpy #512
  1258  ac79 d0b9               	bne .byte
  1259  ac7b e63a               	inc t3
  1260  ac7d 80aa               	bra .k
  1261  ac7f a536               .done	lda t1
  1262  ac81 60                 	rts
  1263                          
  1264                          ; ---------------------------------------------------------------- directories
  1265                          
  1266                          	!zone dircount
  1267                          dircount			; the file count in the header of directory A (key block) += X
  1268  ac82 85ae               	sta w5			; (reads the key block into BLK)
  1269  ac84 86b0               	stx w6
  1270  ac86 20eea7             	jsr rd_blk
  1271  ac89 ad2513             	lda BLK+4+$21
  1272  ac8c 18                 	clc
  1273  ac8d 65b0               	adc w6
  1274  ac8f 8d2513             	sta BLK+4+$21
  1275  ac92 a5ae               	lda w5
  1276  ac94 4cf3a7             	jmp wr_blk
  1277                          
  1278                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1279                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1280                          	!zone freeslot
  1281                          freeslot
  1282  ac97 a530               	lda r_block
  1283  ac99 f001               	beq +
  1284  ac9b 60                 	rts
  1285  ac9c a52e               +	lda r_dirkey
  1286  ac9e c90200             	cmp #2
  1287  aca1 d006               	bne +
  1288  aca3 a94900             	lda #$49
  1289  aca6 4c07a6             	jmp throw
  1290  aca9 85a4               +	sta w0			; its last block
  1291  acab 20fcaa             	jsr volinfo
  1292  acae 64ac               	stz w4			; (the previous one)
  1293  acb0 a5a4               -	lda w0
  1294  acb2 a6ac               	ldx w4
  1295  acb4 20cea9             	jsr dirread
  1296  acb7 ad0213             	lda BLK+2
  1297  acba f008               	beq +
  1298  acbc a6a4               	ldx w0
  1299  acbe 86ac               	stx w4
  1300  acc0 85a4               	sta w0
  1301  acc2 80ec               	bra -
  1302  acc4 202eab             +	jsr alloc
  1303  acc7 85a6               	sta w1			; nb
  1304  acc9 a5a4               	lda w0
  1305  accb 20eea7             	jsr rd_blk
  1306  acce a5a6               	lda w1
  1307  acd0 8d0213             	sta BLK+2
  1308  acd3 a5a4               	lda w0
  1309  acd5 20f3a7             	jsr wr_blk
  1310  acd8 20fba6             	jsr zblk
  1311  acdb a5a4               	lda w0
  1312  acdd 8d0013             	sta BLK
  1313  ace0 a5a6               	lda w1
  1314  ace2 20f3a7             	jsr wr_blk
  1315  ace5 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1316  ace7 20eea7             	jsr rd_blk		; where)
  1317  acea ad2713             	lda BLK+4+$23
  1318  aced 85a8               	sta w2			; pblock
  1319  acef ad2913             	lda BLK+4+$25
  1320  acf2 29ff00             	and #$00ff
  1321  acf5 85aa               	sta w3			; pent
  1322  acf7 a5a8               	lda w2			; (where the header says its entry is: damaged if that
  1323  acf9 20aea9             	jsr dirok		; can't be)
  1324  acfc a5aa               	lda w3
  1325  acfe f034               	beq .bad
  1326  ad00 c90e00             	cmp #14
  1327  ad03 b02f               	bcs .bad
  1328  ad05 a5a8               	lda w2
  1329  ad07 20eea7             	jsr rd_blk
  1330  ad0a a90013             	lda #BLK
  1331  ad0d a6aa               	ldx w3
  1332  ad0f 2098a6             	jsr setep
  1333  ad12 a01300             	ldy #$13
  1334  ad15 b122               	lda (ep),y
  1335  ad17 1a                 	inc
  1336  ad18 9122               	sta (ep),y
  1337  ad1a a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1338  ad1d b122               	lda (ep),y
  1339  ad1f 18                 	clc
  1340  ad20 690200             	adc #2
  1341  ad23 9122               	sta (ep),y
  1342  ad25 a5a8               	lda w2
  1343  ad27 20f3a7             	jsr wr_blk
  1344  ad2a a5a6               	lda w1
  1345  ad2c 8530               	sta r_block
  1346  ad2e a90100             	lda #1
  1347  ad31 8532               	sta r_entno
  1348  ad33 60                 	rts
  1349  ad34 a95a00             .bad	lda #$5a
  1350  ad37 4c07a6             	jmp throw
  1351                          
  1352                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1353                          
  1354                          	!zone c_create
  1355                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1356  ad3a a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1357  ad3d a21000             	ldx #pp
  1358  ad40 2068a6             	jsr getptr
  1359  ad43 2045a8             	jsr fullpath
  1360  ad46 20e4a9             	jsr lookup
  1361  ad49 d004               	bne +
  1362  ad4b a94700             	lda #$47		; (the volume itself too)
  1363  ad4e 60                 	rts
  1364  ad4f c94600             +	cmp #$46
  1365  ad52 f001               	beq +
  1366  ad54 60                 	rts
  1367  ad55 a00800             +	ldy #8
  1368  ad58 b70c               	lda [parm],y
  1369  ad5a 29ff00             	and #$00ff
  1370  ad5d 85b8               	sta v0			; storage type
  1371  ad5f c90100             	cmp #$01
  1372  ad62 f009               	beq +
  1373  ad64 c90d00             	cmp #$0d
  1374  ad67 f004               	beq +
  1375  ad69 a94b00             	lda #$4b
  1376  ad6c 60                 	rts
  1377  ad6d 2097ac             +	jsr freeslot
  1378  ad70 202eab             	jsr alloc
  1379  ad73 85ba               	sta v1			; key
  1380  ad75 a00900             	ldy #9
  1381  ad78 b70c               	lda [parm],y
  1382  ad7a f00b               	beq .now
  1383  ad7c 85a0               	sta when
  1384  ad7e a00b00             	ldy #11
  1385  ad81 b70c               	lda [parm],y
  1386  ad83 85a2               	sta when+2
  1387  ad85 8003               	bra +
  1388  ad87 2038a7             .now	jsr stamp
  1389  ad8a a5b8               +	lda v0
  1390  ad8c c90d00             	cmp #$0d
  1391  ad8f d052               	bne .entry
  1392  ad91 20fba6             	jsr zblk		; the new directory's key block: its header
  1393  ad94 a90013             	lda #BLK
  1394  ad97 a20100             	ldx #1
  1395  ad9a 2098a6             	jsr setep
  1396  ad9d a01800             	ldy #$18
  1397  ada0 20f0a6             	jsr putwhen
  1398  ada3 a530               	lda r_block
  1399  ada5 a02300             	ldy #$23
  1400  ada8 9122               	sta (ep),y
  1401                          	+A8

; ******** macro from mli816c.a
   159  adaa e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1402  adac a570               	lda rname
  1403  adae 09e0               	ora #$e0
  1404  adb0 9222               	sta (ep)
  1405  adb2 a01000             	ldy #$10
  1406  adb5 a975               	lda #$75
  1407  adb7 9122               	sta (ep),y
  1408  adb9 a01e00             	ldy #$1e
  1409  adbc a9c3               	lda #$c3
  1410  adbe 9122               	sta (ep),y
  1411  adc0 c8                 	iny
  1412  adc1 a927               	lda #$27
  1413  adc3 9122               	sta (ep),y
  1414  adc5 c8                 	iny
  1415  adc6 a90d               	lda #$0d
  1416  adc8 9122               	sta (ep),y
  1417  adca a02500             	ldy #$25
  1418  adcd a532               	lda r_entno
  1419  adcf 9122               	sta (ep),y
  1420  add1 c8                 	iny
  1421  add2 a927               	lda #$27
  1422  add4 9122               	sta (ep),y
  1423                          	+A16

; ******** macro from mli816c.a
   163  add6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1424  add8 a27000             	ldx #rname
  1425  addb 20d8a6             	jsr putname
  1426  adde a5ba               	lda v1
  1427  ade0 20f3a7             	jsr wr_blk
  1428  ade3 a530               .entry	lda r_block		; the entry
  1429  ade5 20eea7             	jsr rd_blk
  1430  ade8 a90013             	lda #BLK
  1431  adeb a632               	ldx r_entno
  1432  aded 2098a6             	jsr setep
  1433  adf0 20baa6             	jsr zent
  1434  adf3 a27000             	ldx #rname
  1435  adf6 20d8a6             	jsr putname
  1436                          	+A8

; ******** macro from mli816c.a
   159  adf9 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1437  adfb a5b8               	lda v0
  1438  adfd 0a                 	asl
  1439  adfe 0a                 	asl
  1440  adff 0a                 	asl
  1441  ae00 0a                 	asl
  1442  ae01 0570               	ora rname
  1443  ae03 9222               	sta (ep)
  1444  ae05 a90f               	lda #$0f
  1445  ae07 a6b8               	ldx v0
  1446  ae09 e00d00             	cpx #$0d
  1447  ae0c f005               	beq +
  1448  ae0e a00500             	ldy #5
  1449  ae11 b70c               	lda [parm],y
  1450  ae13 a01000             +	ldy #$10
  1451  ae16 9122               	sta (ep),y
  1452  ae18 a00400             	ldy #4
  1453  ae1b b70c               	lda [parm],y
  1454  ae1d a01e00             	ldy #$1e
  1455  ae20 9122               	sta (ep),y
  1456                          	+A16

; ******** macro from mli816c.a
   163  ae22 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1457  ae24 a5ba               	lda v1
  1458  ae26 a01100             	ldy #$11
  1459  ae29 9122               	sta (ep),y
  1460  ae2b a90100             	lda #1
  1461  ae2e a01300             	ldy #$13
  1462  ae31 9122               	sta (ep),y
  1463  ae33 a90000             	lda #0
  1464  ae36 a6b8               	ldx v0
  1465  ae38 e00d00             	cpx #$0d
  1466  ae3b d003               	bne +
  1467  ae3d a90002             	lda #$0200
  1468  ae40 a01500             +	ldy #$15
  1469  ae43 9122               	sta (ep),y
  1470  ae45 a01800             	ldy #$18
  1471  ae48 20f0a6             	jsr putwhen
  1472  ae4b a00600             	ldy #6
  1473  ae4e b70c               	lda [parm],y
  1474  ae50 a01f00             	ldy #$1f
  1475  ae53 9122               	sta (ep),y
  1476  ae55 a02100             	ldy #$21
  1477  ae58 20f0a6             	jsr putwhen
  1478  ae5b a52e               	lda r_dirkey
  1479  ae5d a02500             	ldy #$25
  1480  ae60 9122               	sta (ep),y
  1481  ae62 a530               	lda r_block
  1482  ae64 20f3a7             	jsr wr_blk
  1483  ae67 a52e               	lda r_dirkey
  1484  ae69 a20100             	ldx #1
  1485  ae6c 2082ac             	jsr dircount
  1486  ae6f a90000             	lda #0
  1487  ae72 60                 	rts
  1488                          
  1489                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1490                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1491                          	!zone freefile
  1492                          freefile
  1493  ae73 20fcaa             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  1494  ae76 addd1a             	lda ENT+$11
  1495  ae79 85a4               	sta w0			; key
  1496  ae7b adcc1a             	lda ENT
  1497  ae7e 29f000             	and #$00f0
  1498  ae81 c9d000             	cmp #$00d0
  1499  ae84 d01e               	bne .notdir
  1500  ae86 64a8               	stz w2			; (the previous block)
  1501  ae88 a5a4               .dir	lda w0
  1502  ae8a d001               	bne +
  1503  ae8c 60                 	rts
  1504  ae8d a6a8               +	ldx w2
  1505  ae8f 20cea9             	jsr dirread
  1506  ae92 ad0213             	lda BLK+2
  1507  ae95 85a6               	sta w1
  1508  ae97 a5a4               	lda w0
  1509  ae99 85a8               	sta w2
  1510  ae9b 20beab             	jsr release
  1511  ae9e a5a6               	lda w1
  1512  aea0 85a4               	sta w0
  1513  aea2 80e4               	bra .dir
  1514  aea4 c91000             .notdir	cmp #$0010
  1515  aea7 d005               	bne +
  1516  aea9 a5a4               	lda w0
  1517  aeab 4cbeab             	jmp release
  1518  aeae 85a8               +	sta w2			; storage type << 4
  1519  aeb0 a5a4               	lda w0
  1520  aeb2 c528               	cmp vb_total
  1521  aeb4 b06e               	bcs .bad
  1522  aeb6 64aa               	stz w3			; i
  1523  aeb8 a5a4               .i	lda w0
  1524  aeba 85ac               	sta w4			; ib (a sapling: the key)
  1525  aebc a5a8               	lda w2
  1526  aebe c93000             	cmp #$0030
  1527  aec1 d020               	bne .have
  1528  aec3 a5a4               	lda w0			; a tree: from the master index
  1529  aec5 20eea7             	jsr rd_blk
  1530  aec8 a6aa               	ldx w3
  1531  aeca bd0013             	lda BLK,x
  1532  aecd 29ff00             	and #$00ff
  1533  aed0 85ac               	sta w4
  1534  aed2 bd0014             	lda BLK+256,x
  1535  aed5 29ff00             	and #$00ff
  1536  aed8 eb                 	xba
  1537  aed9 05ac               	ora w4
  1538  aedb 85ac               	sta w4
  1539  aedd f02f               	beq .nexti
  1540  aedf c528               	cmp vb_total
  1541  aee1 b041               	bcs .bad
  1542  aee3 a5ac               .have	lda w4
  1543  aee5 20eea7             	jsr rd_blk
  1544  aee8 64ae               	stz w5			; j
  1545  aeea a6ae               .j	ldx w5
  1546  aeec bd0013             	lda BLK,x
  1547  aeef 29ff00             	and #$00ff
  1548  aef2 85b0               	sta w6
  1549  aef4 bd0014             	lda BLK+256,x
  1550  aef7 29ff00             	and #$00ff
  1551  aefa eb                 	xba
  1552  aefb 05b0               	ora w6
  1553  aefd 20beab             	jsr release
  1554  af00 e6ae               	inc w5
  1555  af02 a5ae               	lda w5
  1556  af04 c90001             	cmp #256
  1557  af07 d0e1               	bne .j
  1558  af09 a5ac               	lda w4
  1559  af0b 20beab             	jsr release
  1560  af0e a5a8               .nexti	lda w2
  1561  af10 c93000             	cmp #$0030
  1562  af13 d00e               	bne .ret
  1563  af15 e6aa               	inc w3
  1564  af17 a5aa               	lda w3
  1565  af19 c98000             	cmp #128
  1566  af1c d09a               	bne .i
  1567  af1e a5a4               	lda w0
  1568  af20 4cbeab             	jmp release
  1569  af23 60                 .ret	rts
  1570  af24 a95a00             .bad	lda #$5a
  1571  af27 4c07a6             	jmp throw
  1572                          
  1573                          	!zone c_destroy
  1574                          c_destroy			; $C1: +1 pathname
  1575  af2a a00100             	ldy #1
  1576  af2d a21000             	ldx #pp
  1577  af30 2068a6             	jsr getptr
  1578  af33 2045a8             	jsr fullpath
  1579  af36 20e4a9             	jsr lookup
  1580  af39 f001               	beq +
  1581  af3b 60                 	rts
  1582  af3c a52c               +	lda r_isvol
  1583  af3e d021               	bne .acc
  1584  af40 adea1a             	lda ENT+$1e
  1585  af43 298000             	and #$0080
  1586  af46 f019               	beq .acc
  1587  af48 20c4aa             	jsr isopen
  1588  af4b adcc1a             	lda ENT
  1589  af4e 29f000             	and #$00f0
  1590  af51 c9d000             	cmp #$00d0
  1591  af54 d00f               	bne .file
  1592  af56 addd1a             	lda ENT+$11
  1593  af59 20eea7             	jsr rd_blk
  1594  af5c ad2513             	lda BLK+4+$21
  1595  af5f f012               	beq .free
  1596  af61 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1597  af64 60                 	rts
  1598  af65 c91000             .file	cmp #$0010
  1599  af68 9005               	bcc .bst
  1600  af6a c94000             	cmp #$0040
  1601  af6d 9004               	bcc .free
  1602  af6f a94b00             .bst	lda #$4b
  1603  af72 60                 	rts
  1604  af73 2073ae             .free	jsr freefile
  1605  af76 a530               	lda r_block
  1606  af78 20eea7             	jsr rd_blk
  1607  af7b a90013             	lda #BLK
  1608  af7e a632               	ldx r_entno
  1609  af80 2098a6             	jsr setep
  1610                          	+A8

; ******** macro from mli816c.a
   159  af83 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1611  af85 a900               	lda #0
  1612  af87 9222               	sta (ep)
  1613                          	+A16

; ******** macro from mli816c.a
   163  af89 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1614  af8b a530               	lda r_block
  1615  af8d 20f3a7             	jsr wr_blk
  1616  af90 a52e               	lda r_dirkey
  1617  af92 a2ffff             	ldx #$ffff
  1618  af95 2082ac             	jsr dircount
  1619  af98 a90000             	lda #0
  1620  af9b 60                 	rts
  1621                          
  1622                          	!zone c_rename
  1623                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1624  af9c a00100             	ldy #1
  1625  af9f a21000             	ldx #pp
  1626  afa2 2068a6             	jsr getptr
  1627  afa5 2045a8             	jsr fullpath
  1628  afa8 a24000             	ldx #64			; OLD = PATH
  1629  afab bd441a             -	lda PATH,x
  1630  afae 9d881a             	sta OLD,x
  1631  afb1 ca                 	dex
  1632  afb2 ca                 	dex
  1633  afb3 10f6               	bpl -
  1634  afb5 a00400             	ldy #4
  1635  afb8 a21000             	ldx #pp
  1636  afbb 2068a6             	jsr getptr
  1637  afbe 2045a8             	jsr fullpath
  1638  afc1 64b8               	stz v0
  1639  afc3 64ba               	stz v1
  1640                          	+AXY8			;

; ******** macro from mli816c.a
   167  afc5 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  1640                           the same directory: everything up to the last / must match
  1641  afc7 ae881a             	ldx OLD
  1642  afca bd881a             -	lda OLD,x
  1643  afcd c92f               	cmp #'/'
  1644  afcf f003               	beq +
  1645  afd1 ca                 	dex
  1646  afd2 80f6               	bra -
  1647  afd4 86b8               +	stx v0			; lo
  1648  afd6 ae441a             	ldx PATH
  1649  afd9 bd441a             -	lda PATH,x
  1650  afdc c92f               	cmp #'/'
  1651  afde f003               	beq +
  1652  afe0 ca                 	dex
  1653  afe1 80f6               	bra -
  1654  afe3 86ba               +	stx v1			; ln
  1655  afe5 e4b8               	cpx v0
  1656  afe7 d028               	bne .bad8
  1657  afe9 bd881a             -	lda OLD,x
  1658  afec dd441a             	cmp PATH,x
  1659  afef d020               	bne .bad8
  1660  aff1 ca                 	dex
  1661  aff2 d0f5               	bne -
  1662                          	+AXY16

; ******** macro from mli816c.a
   172  aff4 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1663  aff6 20e4a9             	jsr lookup
  1664  aff9 d004               	bne +
  1665  affb a94700             	lda #$47
  1666  affe 60                 	rts
  1667  afff c94600             +	cmp #$46
  1668  b002 f013               	beq .ok
  1669  b004 c94500             	cmp #$45
  1670  b007 d007               	bne .ret
  1671  b009 a6b8               	ldx v0
  1672  b00b e00100             	cpx #1
  1673  b00e f007               	beq .ok
  1674  b010 60                 .ret	rts
  1675                          .bad8	+AXY16

; ******** macro from mli816c.a
   172  b011 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1676  b013 a94000             	lda #$40
  1677  b016 60                 	rts
  1678                          .ok	+AXY8			;

; ******** macro from mli816c.a
   167  b017 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  1678                           newname = what's after the last /
  1679  b019 a6ba               	ldx v1
  1680  b01b a000               	ldy #0
  1681  b01d ec441a             -	cpx PATH
  1682  b020 f00a               	beq +
  1683  b022 e8                 	inx
  1684  b023 c8                 	iny
  1685  b024 bd441a             	lda PATH,x
  1686  b027 998011             	sta DPB+newname,y
  1687  b02a 80f1               	bra -
  1688  b02c 8480               +	sty newname
  1689                          	+AXY16

; ******** macro from mli816c.a
   172  b02e c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1690  b030 a24000             	ldx #64			; PATH = OLD
  1691  b033 bd881a             -	lda OLD,x
  1692  b036 9d441a             	sta PATH,x
  1693  b039 ca                 	dex
  1694  b03a ca                 	dex
  1695  b03b 10f6               	bpl -
  1696  b03d 20e4a9             	jsr lookup
  1697  b040 f001               	beq +
  1698  b042 60                 	rts
  1699  b043 a52c               +	lda r_isvol
  1700  b045 d003               	bne +
  1701  b047 4c10b1             	jmp .file
  1702  b04a 64bc               +	stz v2			; the volume's name. If the prefix is on this volume, it gets
  1703  b04c ad881a             	lda OLD			; the new name ($40 if that would make it too long): v2 = its
  1704  b04f 29ff00             	and #$00ff		; new length (0: not on it)
  1705  b052 3a                 	dec
  1706  b053 85be               	sta v3			; on: the old name's length
  1707  b055 1a                 	inc
  1708  b056 1a                 	inc
  1709  b057 85c0               	sta v4
  1710  b059 ad001a             	lda PREFIX
  1711  b05c 29ff00             	and #$00ff
  1712  b05f c5c0               	cmp v4
  1713  b061 903a               	bcc .np			; shorter than "/NAME/"
  1714                          	+AXY8

; ******** macro from mli816c.a
   167  b063 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  1715  b065 a201               	ldx #1
  1716  b067 bd001a             -	lda PREFIX,x		; "/NAME"
  1717  b06a dd881a             	cmp OLD,x
  1718  b06d d02c               	bne .np8
  1719  b06f e8                 	inx
  1720  b070 e4c0               	cpx v4
  1721  b072 d0f3               	bne -
  1722  b074 bd001a             	lda PREFIX,x
  1723  b077 c92f               	cmp #'/'
  1724  b079 d020               	bne .np8
  1725                          	+AXY16

; ******** macro from mli816c.a
   172  b07b c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1726  b07d ad001a             	lda PREFIX
  1727  b080 29ff00             	and #$00ff
  1728  b083 38                 	sec
  1729  b084 e5be               	sbc v3
  1730  b086 85bc               	sta v2
  1731  b088 a580               	lda newname
  1732  b08a 29ff00             	and #$00ff
  1733  b08d 18                 	clc
  1734  b08e 65bc               	adc v2
  1735  b090 85bc               	sta v2
  1736  b092 c94100             	cmp #65
  1737  b095 9006               	bcc .np
  1738  b097 a94000             	lda #$40
  1739  b09a 60                 	rts
  1740                          .np8	+AXY16

; ******** macro from mli816c.a
   172  b09b c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1741  b09d a90200             .np	lda #2
  1742  b0a0 20eea7             	jsr rd_blk
  1743  b0a3 a90013             	lda #BLK
  1744  b0a6 a20100             	ldx #1
  1745  b0a9 2098a6             	jsr setep
  1746  b0ac 20c9a6             	jsr clrname
  1747                          	+A8

; ******** macro from mli816c.a
   159  b0af e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1748  b0b1 a580               	lda newname
  1749  b0b3 09f0               	ora #$f0
  1750  b0b5 9222               	sta (ep)
  1751                          	+A16

; ******** macro from mli816c.a
   163  b0b7 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1752  b0b9 a28000             	ldx #newname
  1753  b0bc 20d8a6             	jsr putname
  1754  b0bf a90200             	lda #2
  1755  b0c2 20f3a7             	jsr wr_blk
  1756  b0c5 a5bc               	lda v2
  1757  b0c7 f043               	beq .vx
  1758                          	+AXY8			;

; ******** macro from mli816c.a
   167  b0c9 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  1758                           the prefix: "/" new name, then what followed the old name
  1759  b0cb ad001a             	lda PREFIX		; (by way of BLK)
  1760  b0ce 38                 	sec
  1761  b0cf e5be               	sbc v3
  1762  b0d1 3a                 	dec
  1763  b0d2 85c0               	sta v4			; its length
  1764  b0d4 a6be               	ldx v3
  1765  b0d6 a000               	ldy #0
  1766  b0d8 c4c0               -	cpy v4
  1767  b0da f00a               	beq +
  1768  b0dc bd021a             	lda PREFIX+2,x
  1769  b0df 990013             	sta BLK,y
  1770  b0e2 e8                 	inx
  1771  b0e3 c8                 	iny
  1772  b0e4 80f2               	bra -
  1773  b0e6 a200               +	ldx #0
  1774  b0e8 e480               -	cpx newname
  1775  b0ea f009               	beq +
  1776  b0ec bd8111             	lda DPB+newname+1,x
  1777  b0ef 9d021a             	sta PREFIX+2,x
  1778  b0f2 e8                 	inx
  1779  b0f3 80f3               	bra -
  1780  b0f5 a000               +	ldy #0
  1781  b0f7 c4c0               -	cpy v4
  1782  b0f9 f00a               	beq +
  1783  b0fb b90013             	lda BLK,y
  1784  b0fe 9d021a             	sta PREFIX+2,x
  1785  b101 e8                 	inx
  1786  b102 c8                 	iny
  1787  b103 80f2               	bra -
  1788  b105 a5bc               +	lda v2
  1789  b107 8d001a             	sta PREFIX
  1790                          	+AXY16

; ******** macro from mli816c.a
   172  b10a c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1791  b10c a90000             .vx	lda #0
  1792  b10f 60                 	rts
  1793  b110 adea1a             .file	lda ENT+$1e
  1794  b113 294000             	and #$0040
  1795  b116 d004               	bne +
  1796  b118 a94e00             	lda #$4e
  1797  b11b 60                 	rts
  1798  b11c 20c4aa             +	jsr isopen
  1799  b11f a530               	lda r_block
  1800  b121 20eea7             	jsr rd_blk
  1801  b124 a90013             	lda #BLK
  1802  b127 a632               	ldx r_entno
  1803  b129 2098a6             	jsr setep
  1804  b12c 20c9a6             	jsr clrname
  1805                          	+A8

; ******** macro from mli816c.a
   159  b12f e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1806  b131 b222               	lda (ep)
  1807  b133 29f0               	and #$f0
  1808  b135 0580               	ora newname
  1809  b137 9222               	sta (ep)
  1810                          	+A16

; ******** macro from mli816c.a
   163  b139 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1811  b13b a28000             	ldx #newname
  1812  b13e 20d8a6             	jsr putname
  1813  b141 a530               	lda r_block
  1814  b143 20f3a7             	jsr wr_blk
  1815  b146 adcc1a             	lda ENT
  1816  b149 29f000             	and #$00f0
  1817  b14c c9d000             	cmp #$00d0
  1818  b14f d029               	bne .done
  1819  b151 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1820  b154 85bc               	sta v2
  1821  b156 20eea7             	jsr rd_blk
  1822  b159 a90013             	lda #BLK
  1823  b15c a20100             	ldx #1
  1824  b15f 2098a6             	jsr setep
  1825  b162 20c9a6             	jsr clrname
  1826                          	+A8

; ******** macro from mli816c.a
   159  b165 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1827  b167 a580               	lda newname
  1828  b169 09e0               	ora #$e0
  1829  b16b 9222               	sta (ep)
  1830                          	+A16

; ******** macro from mli816c.a
   163  b16d c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1831  b16f a28000             	ldx #newname
  1832  b172 20d8a6             	jsr putname
  1833  b175 a5bc               	lda v2
  1834  b177 20f3a7             	jsr wr_blk
  1835  b17a a90000             .done	lda #0
  1836  b17d 60                 	rts
  1837                          
  1838                          ; ---------------------------------------------------------------- file info
  1839                          
  1840                          	!zone c_getinfo
  1841                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1842  b17e a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1843  b181 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1844  b184 2068a6             	jsr getptr
  1845  b187 2045a8             	jsr fullpath
  1846  b18a 20e4a9             	jsr lookup
  1847  b18d f001               	beq +
  1848  b18f 60                 	rts
  1849  b190 a20e00             +	ldx #14
  1850  b193 7490               -	stz info,x
  1851  b195 ca                 	dex
  1852  b196 ca                 	dex
  1853  b197 10fa               	bpl -
  1854                          	+A8

; ******** macro from mli816c.a
   159  b199 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1855  b19b adea1a             	lda ENT+$1e
  1856  b19e 8590               	sta info+0
  1857  b1a0 adcc1a             	lda ENT
  1858  b1a3 4a                 	lsr
  1859  b1a4 4a                 	lsr
  1860  b1a5 4a                 	lsr
  1861  b1a6 4a                 	lsr
  1862  b1a7 8594               	sta info+4
  1863                          	+A16

; ******** macro from mli816c.a
   163  b1a9 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1864  b1ab ade41a             	lda ENT+$18
  1865  b1ae 859b               	sta info+11
  1866  b1b0 ade61a             	lda ENT+$1a
  1867  b1b3 859d               	sta info+13
  1868  b1b5 a52c               	lda r_isvol
  1869  b1b7 f019               	beq .file
  1870  b1b9 201cac             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1871  b1bc 85b8               	sta v0
  1872  b1be adf11a             	lda ENT+$25
  1873  b1c1 8592               	sta info+2
  1874  b1c3 38                 	sec
  1875  b1c4 e5b8               	sbc v0
  1876  b1c6 8595               	sta info+5
  1877                          	+A8

; ******** macro from mli816c.a
   159  b1c8 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1878  b1ca a90f               	lda #$0f
  1879  b1cc 8591               	sta info+1
  1880                          	+A16

; ******** macro from mli816c.a
   163  b1ce c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1881  b1d0 801d               	bra .out
  1882                          .file	+A8

; ******** macro from mli816c.a
   159  b1d2 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1883  b1d4 addc1a             	lda ENT+$10
  1884  b1d7 8591               	sta info+1
  1885                          	+A16

; ******** macro from mli816c.a
   163  b1d9 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1886  b1db adeb1a             	lda ENT+$1f
  1887  b1de 8592               	sta info+2
  1888  b1e0 addf1a             	lda ENT+$13
  1889  b1e3 8595               	sta info+5
  1890  b1e5 aded1a             	lda ENT+$21
  1891  b1e8 8597               	sta info+7
  1892  b1ea adef1a             	lda ENT+$23
  1893  b1ed 8599               	sta info+9
  1894                          .out	+A8

; ******** macro from mli816c.a
   159  b1ef e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1895  b1f1 a20000             	ldx #0
  1896  b1f4 a00400             	ldy #4
  1897  b1f7 b590               -	lda info,x
  1898  b1f9 970c               	sta [parm],y
  1899  b1fb e8                 	inx
  1900  b1fc c8                 	iny
  1901  b1fd c01300             	cpy #19
  1902  b200 d0f5               	bne -
  1903                          	+A16

; ******** macro from mli816c.a
   163  b202 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1904  b204 a90000             	lda #0
  1905  b207 60                 	rts
  1906                          
  1907                          	!zone c_setinfo
  1908                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1909  b208 a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1910  b20b a21000             	ldx #pp
  1911  b20e 2068a6             	jsr getptr
  1912  b211 2045a8             	jsr fullpath
  1913  b214 20e4a9             	jsr lookup
  1914  b217 f001               	beq +
  1915  b219 60                 	rts
  1916  b21a a52c               +	lda r_isvol
  1917  b21c f01c               	beq .file
  1918  b21e a90200             	lda #2
  1919  b221 20eea7             	jsr rd_blk
  1920                          	+A8

; ******** macro from mli816c.a
   159  b224 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1921  b226 a00400             	ldy #4
  1922  b229 b70c               	lda [parm],y
  1923  b22b 8d2213             	sta BLK+4+$1e
  1924                          	+A16

; ******** macro from mli816c.a
   163  b22e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1925  b230 a90200             	lda #2
  1926  b233 20f3a7             	jsr wr_blk
  1927  b236 a90000             	lda #0
  1928  b239 60                 	rts
  1929  b23a a530               .file	lda r_block
  1930  b23c 20eea7             	jsr rd_blk
  1931  b23f a90013             	lda #BLK
  1932  b242 a632               	ldx r_entno
  1933  b244 2098a6             	jsr setep
  1934                          	+A8

; ******** macro from mli816c.a
   159  b247 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1935  b249 a00400             	ldy #4
  1936  b24c b70c               	lda [parm],y
  1937  b24e a01e00             	ldy #$1e
  1938  b251 9122               	sta (ep),y
  1939  b253 a00500             	ldy #5
  1940  b256 b70c               	lda [parm],y
  1941  b258 a01000             	ldy #$10
  1942  b25b 9122               	sta (ep),y
  1943                          	+A16

; ******** macro from mli816c.a
   163  b25d c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1944  b25f a00600             	ldy #6
  1945  b262 b70c               	lda [parm],y
  1946  b264 a01f00             	ldy #$1f
  1947  b267 9122               	sta (ep),y
  1948  b269 a00b00             	ldy #11
  1949  b26c b70c               	lda [parm],y
  1950  b26e f00b               	beq .now
  1951  b270 85a0               	sta when
  1952  b272 a00d00             	ldy #13
  1953  b275 b70c               	lda [parm],y
  1954  b277 85a2               	sta when+2
  1955  b279 8003               	bra +
  1956  b27b 2038a7             .now	jsr stamp
  1957  b27e a02100             +	ldy #$21
  1958  b281 20f0a6             	jsr putwhen
  1959  b284 a530               	lda r_block
  1960  b286 20f3a7             	jsr wr_blk
  1961  b289 a90000             	lda #0
  1962  b28c 60                 	rts
  1963                          
  1964                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1965                          
  1966                          	!zone c_online
  1967                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1968  b28d a00200             	ldy #2
  1969  b290 a21400             	ldx #ubuf
  1970  b293 2068a6             	jsr getptr
  1971  b296 a00100             	ldy #1
  1972  b299 b70c               	lda [parm],y
  1973  b29b 29ff00             	and #$00ff
  1974  b29e 85b8               	sta v0			; unit
  1975  b2a0 c91100             	cmp #17
  1976  b2a3 9004               	bcc +
  1977  b2a5 a92800             	lda #$28
  1978  b2a8 60                 	rts
  1979  b2a9 64ba               +	stz v1			; first
  1980  b2ab a90f00             	lda #15
  1981  b2ae 85bc               	sta v2			; last
  1982  b2b0 a5b8               	lda v0
  1983  b2b2 f005               	beq +
  1984  b2b4 3a                 	dec
  1985  b2b5 85ba               	sta v1
  1986  b2b7 85bc               	sta v2
  1987  b2b9 64be               +	stz v3			; o
  1988  b2bb a5ba               .d	lda v1
  1989  b2bd 8518               	sta io_dev
  1990  b2bf a90200             	lda #2
  1991  b2c2 2010a8             	jsr rd_blk_nt
  1992  b2c5 85c0               	sta v4			; err
  1993                          	+A8

; ******** macro from mli816c.a
   159  b2c7 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1994  b2c9 a4be               	ldy v3
  1995  b2cb a900               	lda #0
  1996  b2cd a21000             	ldx #16
  1997  b2d0 9714               -	sta [ubuf],y
  1998  b2d2 c8                 	iny
  1999  b2d3 ca                 	dex
  2000  b2d4 d0fa               	bne -
  2001  b2d6 a5ba               	lda v1
  2002  b2d8 0a                 	asl
  2003  b2d9 0a                 	asl
  2004  b2da 0a                 	asl
  2005  b2db 0a                 	asl
  2006  b2dc a4be               	ldy v3
  2007  b2de 9714               	sta [ubuf],y
  2008                          	+A16

; ******** macro from mli816c.a
   163  b2e0 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2009  b2e2 a5c0               	lda v4
  2010  b2e4 d00d               	bne .err
  2011  b2e6 a90013             	lda #BLK
  2012  b2e9 201ca9             	jsr isvolhdr
  2013  b2ec b01e               	bcs .good
  2014  b2ee a95200             	lda #$52
  2015  b2f1 85c0               	sta v4
  2016  b2f3 a5b8               .err	lda v0
  2017  b2f5 f003               	beq +
  2018  b2f7 a5c0               	lda v4			; one device: its error
  2019  b2f9 60                 	rts
  2020  b2fa a5c0               +	lda v4
  2021  b2fc c92800             	cmp #$28
  2022  b2ff f047               	beq .next		; no volume file: nothing to say
  2023                          	+A8

; ******** macro from mli816c.a
   159  b301 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2024  b303 a4be               	ldy v3
  2025  b305 c8                 	iny
  2026  b306 9714               	sta [ubuf],y
  2027                          	+A16

; ******** macro from mli816c.a
   163  b308 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2028  b30a 8034               	bra .adv
  2029  b30c a90013             .good	lda #BLK
  2030  b30f a20100             	ldx #1
  2031  b312 2098a6             	jsr setep
  2032  b315 a00e00             	ldy #14
  2033  b318 b122               -	lda (ep),y
  2034  b31a 996011             	sta DPB+name,y
  2035  b31d 88                 	dey
  2036  b31e 88                 	dey
  2037  b31f 10f7               	bpl -
  2038                          	+A8

; ******** macro from mli816c.a
   159  b321 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2039  b323 a560               	lda name
  2040  b325 290f               	and #$0f
  2041  b327 8534               	sta t0
  2042  b329 a4be               	ldy v3
  2043  b32b 1714               	ora [ubuf],y
  2044  b32d 9714               	sta [ubuf],y
  2045  b32f c8                 	iny
  2046  b330 a20100             	ldx #1
  2047  b333 bd6011             -	lda DPB+name,x
  2048  b336 9714               	sta [ubuf],y
  2049  b338 e8                 	inx
  2050  b339 c8                 	iny
  2051  b33a c634               	dec t0
  2052  b33c d0f5               	bne -
  2053                          	+A16

; ******** macro from mli816c.a
   163  b33e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2054  b340 a5be               .adv	lda v3
  2055  b342 18                 	clc
  2056  b343 691000             	adc #16
  2057  b346 85be               	sta v3
  2058  b348 a5ba               .next	lda v1
  2059  b34a c5bc               	cmp v2
  2060  b34c f005               	beq +
  2061  b34e e6ba               	inc v1
  2062  b350 4cbbb2             	jmp .d
  2063  b353 a5b8               +	lda v0
  2064  b355 d007               	bne +
  2065  b357 a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  2066  b359 a90000             	lda #0
  2067  b35c 9714               	sta [ubuf],y
  2068  b35e a90000             +	lda #0
  2069  b361 60                 	rts
  2070                          
  2071                          	!zone c_setprefix
  2072                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  2073  b362 a00100             	ldy #1
  2074  b365 a21000             	ldx #pp
  2075  b368 2068a6             	jsr getptr
  2076  b36b a710               	lda [pp]
  2077  b36d 29ff00             	and #$00ff
  2078  b370 d008               	bne +
  2079                          	+A8

; ******** macro from mli816c.a
   159  b372 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2080  b374 9c001a             	stz PREFIX
  2081                          	+A16

; ******** macro from mli816c.a
   163  b377 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2082  b379 60                 	rts			; (A = 0)
  2083  b37a 2045a8             +	jsr fullpath
  2084  b37d ad441a             	lda PATH		; with its final '/', at most 64
  2085  b380 29ff00             	and #$00ff
  2086  b383 c94000             	cmp #64
  2087  b386 9004               	bcc +
  2088  b388 a94000             	lda #$40
  2089  b38b 60                 	rts
  2090  b38c 20e4a9             +	jsr lookup
  2091  b38f f001               	beq +
  2092  b391 60                 	rts
  2093  b392 a52c               +	lda r_isvol
  2094  b394 d00f               	bne .ok
  2095  b396 adcc1a             	lda ENT
  2096  b399 29f000             	and #$00f0
  2097  b39c c9d000             	cmp #$00d0
  2098  b39f f004               	beq .ok
  2099  b3a1 a94b00             	lda #$4b
  2100  b3a4 60                 	rts
  2101                          .ok	+AXY8

; ******** macro from mli816c.a
   167  b3a5 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  2102  b3a7 ae441a             	ldx PATH
  2103  b3aa bd441a             -	lda PATH,x
  2104  b3ad 9d001a             	sta PREFIX,x
  2105  b3b0 ca                 	dex
  2106  b3b1 10f7               	bpl -
  2107  b3b3 ae441a             	ldx PATH
  2108  b3b6 e8                 	inx
  2109  b3b7 a92f               	lda #'/'
  2110  b3b9 9d001a             	sta PREFIX,x
  2111  b3bc 8e001a             	stx PREFIX
  2112                          	+AXY16

; ******** macro from mli816c.a
   172  b3bf c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  2113  b3c1 a90000             	lda #0
  2114  b3c4 60                 	rts
  2115                          
  2116                          	!zone c_getprefix
  2117                          c_getprefix			; $C7: +1 data_buffer
  2118  b3c5 a00100             	ldy #1
  2119  b3c8 a21400             	ldx #ubuf
  2120  b3cb 2068a6             	jsr getptr
  2121  b3ce ad001a             	lda PREFIX
  2122  b3d1 29ff00             	and #$00ff
  2123  b3d4 85b8               	sta v0
  2124                          	+A8

; ******** macro from mli816c.a
   159  b3d6 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2125  b3d8 a00000             	ldy #0
  2126  b3db b9001a             -	lda PREFIX,y
  2127  b3de 9714               	sta [ubuf],y
  2128  b3e0 c4b8               	cpy v0
  2129  b3e2 f003               	beq +
  2130  b3e4 c8                 	iny
  2131  b3e5 80f4               	bra -
  2132                          +	+A16

; ******** macro from mli816c.a
   163  b3e7 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2133  b3e9 a90000             	lda #0
  2134  b3ec 60                 	rts
  2135                          
  2136                          ; ---------------------------------------------------------------- open files
  2137                          
  2138                          	!zone getfcb
  2139                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  2140  b3ed 29ff00             	and #$00ff		; there's no such open file
  2141  b3f0 f031               	beq .no
  2142  b3f2 c90900             	cmp #9
  2143  b3f5 b02c               	bcs .no
  2144  b3f7 3a                 	dec
  2145  b3f8 0a                 	asl
  2146  b3f9 0a                 	asl
  2147  b3fa 0a                 	asl
  2148  b3fb 0a                 	asl
  2149  b3fc 0a                 	asl
  2150  b3fd aa                 	tax
  2151  b3fe bd0019             	lda FCBT,x
  2152  b401 29ff00             	and #$00ff
  2153  b404 f01d               	beq .no
  2154  b406 8602               	stx curfcb
  2155  b408 a00000             	ldy #0
  2156  b40b bd0019             -	lda FCBT,x
  2157  b40e 994011             	sta DPB+f,y
  2158  b411 e8                 	inx
  2159  b412 e8                 	inx
  2160  b413 c8                 	iny
  2161  b414 c8                 	iny
  2162  b415 c02000             	cpy #32
  2163  b418 d0f1               	bne -
  2164  b41a a541               	lda f_dev
  2165  b41c 29ff00             	and #$00ff
  2166  b41f 8518               	sta io_dev
  2167  b421 38                 	sec
  2168  b422 60                 	rts
  2169  b423 18                 .no	clc
  2170  b424 60                 	rts
  2171                          
  2172                          	!zone putfcb
  2173                          putfcb				; f back into its slot (curfcb)
  2174  b425 a602               	ldx curfcb
  2175  b427 a00000             	ldy #0
  2176  b42a b94011             -	lda DPB+f,y
  2177  b42d 9d0019             	sta FCBT,x
  2178  b430 e8                 	inx
  2179  b431 e8                 	inx
  2180  b432 c8                 	iny
  2181  b433 c8                 	iny
  2182  b434 c02000             	cpy #32
  2183  b437 d0f1               	bne -
  2184  b439 60                 	rts
  2185                          
  2186                          	!zone reffcb
  2187                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2188  b43a a00100             	ldy #1
  2189  b43d b70c               	lda [parm],y
  2190  b43f 20edb3             	jsr getfcb
  2191  b442 b006               	bcs +
  2192  b444 a94300             	lda #$43
  2193  b447 4c07a6             	jmp throw
  2194  b44a 60                 +	rts
  2195                          
  2196                          	!zone c_open
  2197                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2198  b44b a00100             	ldy #1
  2199  b44e a21000             	ldx #pp
  2200  b451 2068a6             	jsr getptr
  2201  b454 a00400             	ldy #4
  2202  b457 a21400             	ldx #ubuf
  2203  b45a 2068a6             	jsr getptr
  2204  b45d 2045a8             	jsr fullpath
  2205  b460 20e4a9             	jsr lookup
  2206  b463 f001               	beq +
  2207  b465 60                 	rts
  2208  b466 adcc1a             +	lda ENT
  2209  b469 29f000             	and #$00f0
  2210  b46c 4a                 	lsr
  2211  b46d 4a                 	lsr
  2212  b46e 4a                 	lsr
  2213  b46f 4a                 	lsr
  2214  b470 85b8               	sta v0			; st
  2215  b472 a52c               	lda r_isvol
  2216  b474 f00b               	beq +
  2217  b476 a90d00             	lda #$0d		; the volume directory: read like a directory
  2218  b479 85b8               	sta v0
  2219  b47b 6430               	stz r_block
  2220  b47d 6432               	stz r_entno
  2221  b47f 8015               	bra .chk
  2222  b481 a5b8               +	lda v0
  2223  b483 c90100             	cmp #$01
  2224  b486 900a               	bcc .bst
  2225  b488 c90400             	cmp #$04
  2226  b48b 9009               	bcc .chk
  2227  b48d c90d00             	cmp #$0d
  2228  b490 f004               	beq .chk
  2229  b492 a94b00             .bst	lda #$4b
  2230  b495 60                 	rts
  2231  b496 20c4aa             .chk	jsr isopen
  2232  b499 a20000             	ldx #0
  2233  b49c bd0019             -	lda FCBT,x
  2234  b49f 29ff00             	and #$00ff
  2235  b4a2 f00f               	beq .free
  2236  b4a4 8a                 	txa
  2237  b4a5 18                 	clc
  2238  b4a6 692000             	adc #32
  2239  b4a9 aa                 	tax
  2240  b4aa e00001             	cpx #256
  2241  b4ad d0ed               	bne -
  2242  b4af a94200             	lda #$42
  2243  b4b2 60                 	rts
  2244  b4b3 86ba               .free	stx v1
  2245  b4b5 a21e00             	ldx #30
  2246  b4b8 7440               -	stz f,x
  2247  b4ba ca                 	dex
  2248  b4bb ca                 	dex
  2249  b4bc 10fa               	bpl -
  2250                          	+A8

; ******** macro from mli816c.a
   159  b4be e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2251  b4c0 a901               	lda #1
  2252  b4c2 8540               	sta f_used
  2253  b4c4 a52a               	lda r_dev
  2254  b4c6 8541               	sta f_dev
  2255  b4c8 a5b8               	lda v0
  2256  b4ca 8542               	sta f_stor
  2257  b4cc adea1a             	lda ENT+$1e
  2258  b4cf 8543               	sta f_acc
  2259  b4d1 a532               	lda r_entno
  2260  b4d3 8547               	sta f_entno
  2261                          	+A16

; ******** macro from mli816c.a
   163  b4d5 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2262  b4d7 a530               	lda r_block
  2263  b4d9 854c               	sta f_dirblk
  2264  b4db a52c               	lda r_isvol
  2265  b4dd f014               	beq .file
  2266  b4df a90200             	lda #2
  2267  b4e2 8548               	sta f_key
  2268  b4e4 a90008             	lda #4*512
  2269  b4e7 854e               	sta f_eof
  2270                          	+A8

; ******** macro from mli816c.a
   159  b4e9 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2271  b4eb a901               	lda #$01		; (read only)
  2272  b4ed 8543               	sta f_acc
  2273                          	+A16

; ******** macro from mli816c.a
   163  b4ef c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2274  b4f1 8024               	bra .buf
  2275  b4f3 addd1a             .file	lda ENT+$11
  2276  b4f6 8548               	sta f_key
  2277  b4f8 addf1a             	lda ENT+$13
  2278  b4fb 854a               	sta f_bused
  2279  b4fd ade11a             	lda ENT+$15
  2280  b500 854e               	sta f_eof
  2281  b502 ade31a             	lda ENT+$17
  2282  b505 29ff00             	and #$00ff
  2283  b508 8550               	sta f_eof+2
  2284  b50a a5b8               	lda v0
  2285  b50c c90d00             	cmp #$0d
  2286  b50f d006               	bne .buf
  2287  b511 a9fd00             	lda #$fd		; directories are read only
  2288  b514 203bb5             	jsr dirtyand_acc
  2289  b517 a514               .buf	lda ubuf
  2290  b519 8556               	sta f_iobuf
  2291  b51b a516               	lda ubuf+2
  2292  b51d 8558               	sta f_iobuf+2
  2293  b51f a9ffff             	lda #$ffff
  2294  b522 855a               	sta f_datafb
  2295  b524 a5ba               	lda v1
  2296  b526 8502               	sta curfcb		; (the exit puts f in its slot)
  2297  b528 4a                 	lsr
  2298  b529 4a                 	lsr
  2299  b52a 4a                 	lsr
  2300  b52b 4a                 	lsr
  2301  b52c 4a                 	lsr
  2302  b52d 1a                 	inc
  2303                          	+A8

; ******** macro from mli816c.a
   159  b52e e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2304  b530 a00700             	ldy #7
  2305  b533 970c               	sta [parm],y
  2306                          	+A16

; ******** macro from mli816c.a
   163  b535 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2307  b537 a90000             	lda #0
  2308  b53a 60                 	rts
  2309                          	!zone dirtyand_acc
  2310                          dirtyand_acc			; f_acc &= A
  2311                          	+A8

; ******** macro from mli816c.a
   159  b53b e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2312  b53d 2543               	and f_acc
  2313  b53f 8543               	sta f_acc
  2314                          	+A16

; ******** macro from mli816c.a
   163  b541 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2315  b543 60                 	rts
  2316                          
  2317                          	!zone c_newline
  2318                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2319  b544 203ab4             	jsr reffcb
  2320  b547 a00200             	ldy #2
  2321  b54a b70c               	lda [parm],y
  2322  b54c 8544               	sta f_nlm		; (and f_nlc)
  2323  b54e a90000             	lda #0
  2324  b551 60                 	rts
  2325                          
  2326                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2327                          	!zone flushfcb
  2328                          flushfcb
  2329  b552 a541               	lda f_dev
  2330  b554 29ff00             	and #$00ff
  2331  b557 8518               	sta io_dev
  2332  b559 a546               	lda f_dirty
  2333  b55b 290100             	and #$0001
  2334  b55e f007               	beq +
  2335  b560 a55c               	lda f_datablk
  2336  b562 f003               	beq +
  2337  b564 2001b6             	jsr wrdata
  2338  b567 a9fe00             +	lda #$fe
  2339  b56a 201aa7             	jsr dirtyand
  2340  b56d a546               	lda f_dirty
  2341  b56f 290200             	and #$0002
  2342  b572 f00a               	beq +
  2343  b574 a55e               	lda f_idxblk
  2344  b576 f006               	beq +
  2345  b578 20efb5             	jsr fbuf_idx
  2346  b57b 20dba7             	jsr wrb
  2347  b57e a9fd00             +	lda #$fd
  2348  b581 201aa7             	jsr dirtyand
  2349  b584 a546               	lda f_dirty
  2350  b586 290400             	and #$0004
  2351  b589 f04f               	beq .ret
  2352  b58b a54c               	lda f_dirblk
  2353  b58d 20eea7             	jsr rd_blk
  2354  b590 a547               	lda f_entno
  2355  b592 29ff00             	and #$00ff
  2356  b595 aa                 	tax
  2357  b596 a90013             	lda #BLK
  2358  b599 2098a6             	jsr setep
  2359                          	+A8

; ******** macro from mli816c.a
   159  b59c e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2360  b59e b222               	lda (ep)
  2361  b5a0 290f               	and #$0f
  2362  b5a2 85b0               	sta w6
  2363  b5a4 a542               	lda f_stor
  2364  b5a6 0a                 	asl
  2365  b5a7 0a                 	asl
  2366  b5a8 0a                 	asl
  2367  b5a9 0a                 	asl
  2368  b5aa 05b0               	ora w6
  2369  b5ac 9222               	sta (ep)
  2370  b5ae a01700             	ldy #$17
  2371  b5b1 a550               	lda f_eof+2
  2372  b5b3 9122               	sta (ep),y
  2373                          	+A16

; ******** macro from mli816c.a
   163  b5b5 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2374  b5b7 a548               	lda f_key
  2375  b5b9 a01100             	ldy #$11
  2376  b5bc 9122               	sta (ep),y
  2377  b5be a54a               	lda f_bused
  2378  b5c0 a01300             	ldy #$13
  2379  b5c3 9122               	sta (ep),y
  2380  b5c5 a54e               	lda f_eof
  2381  b5c7 a01500             	ldy #$15
  2382  b5ca 9122               	sta (ep),y
  2383  b5cc 2038a7             	jsr stamp
  2384  b5cf a02100             	ldy #$21
  2385  b5d2 20f0a6             	jsr putwhen
  2386  b5d5 a54c               	lda f_dirblk
  2387  b5d7 20f3a7             	jsr wr_blk
  2388  b5da a9fb00             .ret	lda #$fb
  2389  b5dd 201aa7             	jsr dirtyand
  2390  b5e0 a90000             	lda #0
  2391  b5e3 60                 	rts
  2392                          
  2393                          	!zone fbuf_data
  2394                          fbuf_data			; io: block A of f's device, f's data buffer
  2395  b5e4 851a               	sta io_blk
  2396  b5e6 a556               	lda f_iobuf
  2397  b5e8 851c               	sta io_buf
  2398  b5ea a558               	lda f_iobuf+2
  2399  b5ec 851e               	sta io_buf+2
  2400  b5ee 60                 	rts
  2401                          	!zone fbuf_idx
  2402                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2403  b5ef 851a               	sta io_blk
  2404  b5f1 a556               	lda f_iobuf
  2405  b5f3 18                 	clc
  2406  b5f4 690002             	adc #512
  2407  b5f7 851c               	sta io_buf
  2408  b5f9 a558               	lda f_iobuf+2
  2409  b5fb 690000             	adc #0
  2410  b5fe 851e               	sta io_buf+2
  2411  b600 60                 	rts
  2412                          	!zone wrdata
  2413                          wrdata				; write the data buffer to f_datablk
  2414  b601 a55c               	lda f_datablk
  2415  b603 20e4b5             	jsr fbuf_data
  2416  b606 4cdba7             	jmp wrb
  2417                          
  2418                          	!zone loadidx
  2419                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2420  b609 c55e               	cmp f_idxblk
  2421  b60b d001               	bne +
  2422  b60d 60                 	rts
  2423  b60e 85b0               +	sta w6
  2424  b610 a546               	lda f_dirty
  2425  b612 290200             	and #$0002
  2426  b615 f00a               	beq +
  2427  b617 a55e               	lda f_idxblk
  2428  b619 f006               	beq +
  2429  b61b 20efb5             	jsr fbuf_idx
  2430  b61e 20dba7             	jsr wrb
  2431  b621 a9fd00             +	lda #$fd
  2432  b624 201aa7             	jsr dirtyand
  2433  b627 a5b0               	lda w6
  2434  b629 20efb5             	jsr fbuf_idx
  2435  b62c 20d2a7             	jsr rdb
  2436  b62f a5b0               	lda w6
  2437  b631 855e               	sta f_idxblk
  2438  b633 60                 	rts
  2439                          
  2440                          	!zone fileblock
  2441                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2442  b634 202eab             	jsr alloc
  2443  b637 e64a               	inc f_bused
  2444  b639 48                 	pha
  2445  b63a a90400             	lda #$04
  2446  b63d 2011a7             	jsr dirtyor
  2447  b640 68                 	pla
  2448  b641 60                 	rts
  2449                          
  2450                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2451                          ; any index blocks, growing the file's storage type) if it isn't there
  2452                          	!zone mapblock
  2453                          mapblock
  2454  b642 64b6               	stz mb
  2455  b644 20fcaa             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  2456  b647 a548               	lda f_key
  2457  b649 f041               	beq .bad
  2458  b64b c528               	cmp vb_total
  2459  b64d b03d               	bcs .bad
  2460  b64f a542               	lda f_stor
  2461  b651 29ff00             	and #$00ff
  2462  b654 c90d00             	cmp #$0d
  2463  b657 d039               	bne .nd
  2464  b659 a548               	lda f_key		; a directory: follow the chain
  2465  b65b 85a6               	sta w1
  2466  b65d 20aea9             	jsr dirok
  2467  b660 64aa               	stz w3			; (the previous block)
  2468  b662 a5b2               	lda fb
  2469  b664 85a8               	sta w2
  2470  b666 a5a8               -	lda w2
  2471  b668 f01d               	beq +
  2472  b66a a5a6               	lda w1
  2473  b66c f019               	beq +
  2474  b66e c6a8               	dec w2
  2475  b670 a5a6               	lda w1
  2476  b672 a6aa               	ldx w3
  2477  b674 20cea9             	jsr dirread
  2478  b677 a5a6               	lda w1
  2479  b679 85aa               	sta w3
  2480  b67b ad0213             	lda BLK+2
  2481  b67e 85a6               	sta w1
  2482  b680 f0e4               	beq -
  2483  b682 20aea9             	jsr dirok
  2484  b685 80df               	bra -
  2485  b687 a5a6               +	lda w1
  2486  b689 85b6               	sta mb
  2487  b68b 60                 	rts
  2488  b68c a95a00             .bad	lda #$5a
  2489  b68f 4c07a6             	jmp throw
  2490  b692 a5b2               .nd	lda fb
  2491  b694 c90080             	cmp #128*256
  2492  b697 9006               	bcc +
  2493  b699 a94d00             	lda #$4d
  2494  b69c 4c07a6             	jmp throw
  2495  b69f a542               +	lda f_stor
  2496  b6a1 29ff00             	and #$00ff
  2497  b6a4 c90100             	cmp #$01
  2498  b6a7 d036               	bne .notseed
  2499  b6a9 a5b2               	lda fb
  2500  b6ab d005               	bne +
  2501  b6ad a548               	lda f_key
  2502  b6af 85b6               	sta mb
  2503  b6b1 60                 	rts
  2504  b6b2 a5b4               +	lda alloc_f
  2505  b6b4 d001               	bne +
  2506  b6b6 60                 	rts
  2507  b6b7 2034b6             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2508  b6ba 85aa               	sta w3
  2509  b6bc 2009b6             	jsr loadidx
  2510                          	+A8

; ******** macro from mli816c.a
   159  b6bf e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2511  b6c1 a00002             	ldy #512
  2512  b6c4 a548               	lda f_key
  2513  b6c6 9756               	sta [f_iobuf],y
  2514  b6c8 a00003             	ldy #768
  2515  b6cb a549               	lda f_key+1
  2516  b6cd 9756               	sta [f_iobuf],y
  2517  b6cf a902               	lda #$02
  2518  b6d1 8542               	sta f_stor
  2519                          	+A16

; ******** macro from mli816c.a
   163  b6d3 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2520  b6d5 a90200             	lda #$02
  2521  b6d8 2011a7             	jsr dirtyor
  2522  b6db a5aa               	lda w3
  2523  b6dd 8548               	sta f_key
  2524                          .notseed
  2525  b6df a548               	lda f_key
  2526  b6e1 85ac               	sta w4			; ib
  2527  b6e3 a542               	lda f_stor
  2528  b6e5 29ff00             	and #$00ff
  2529  b6e8 c90200             	cmp #$02
  2530  b6eb d036               	bne .tree
  2531  b6ed a5b2               	lda fb
  2532  b6ef c90001             	cmp #256
  2533  b6f2 b003               	bcs +
  2534  b6f4 4c81b7             	jmp .idx
  2535  b6f7 a5b4               +	lda alloc_f
  2536  b6f9 d001               	bne +
  2537  b6fb 60                 	rts
  2538  b6fc 2034b6             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2539  b6ff 85aa               	sta w3
  2540  b701 20f8a7             	jsr rd_blk2
  2541                          	+A8

; ******** macro from mli816c.a
   159  b704 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2542  b706 a548               	lda f_key
  2543  b708 8d0015             	sta BLK2
  2544  b70b a549               	lda f_key+1
  2545  b70d 8d0016             	sta BLK2+256
  2546                          	+A16

; ******** macro from mli816c.a
   163  b710 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2547  b712 a5aa               	lda w3
  2548  b714 2000a8             	jsr wr_blk2
  2549  b717 a5aa               	lda w3
  2550  b719 8548               	sta f_key
  2551                          	+A8

; ******** macro from mli816c.a
   159  b71b e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2552  b71d a903               	lda #$03
  2553  b71f 8542               	sta f_stor
  2554                          	+A16

; ******** macro from mli816c.a
   163  b721 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2555  b723 a542               .tree	lda f_stor
  2556  b725 29ff00             	and #$00ff
  2557  b728 c90300             	cmp #$03
  2558  b72b d054               	bne .idx
  2559  b72d a5b2               	lda fb
  2560  b72f eb                 	xba
  2561  b730 29ff00             	and #$00ff
  2562  b733 85ae               	sta w5			; mi
  2563  b735 a548               	lda f_key
  2564  b737 20f8a7             	jsr rd_blk2
  2565  b73a a6ae               	ldx w5
  2566  b73c bd0015             	lda BLK2,x
  2567  b73f 29ff00             	and #$00ff
  2568  b742 85ac               	sta w4
  2569  b744 bd0016             	lda BLK2+256,x
  2570  b747 29ff00             	and #$00ff
  2571  b74a eb                 	xba
  2572  b74b 05ac               	ora w4
  2573  b74d 85ac               	sta w4
  2574  b74f c528               	cmp vb_total
  2575  b751 b009               	bcs .bad3
  2576  b753 a5ac               	lda w4
  2577  b755 d02a               	bne .idx
  2578  b757 a5b4               	lda alloc_f
  2579  b759 d007               	bne +
  2580  b75b 60                 	rts
  2581  b75c a95a00             .bad3	lda #$5a
  2582  b75f 4c07a6             	jmp throw
  2583  b762 2034b6             +	jsr fileblock
  2584  b765 85ac               	sta w4
  2585  b767 a548               	lda f_key
  2586  b769 20f8a7             	jsr rd_blk2
  2587  b76c a6ae               	ldx w5
  2588                          	+A8

; ******** macro from mli816c.a
   159  b76e e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2589  b770 a5ac               	lda w4
  2590  b772 9d0015             	sta BLK2,x
  2591  b775 a5ad               	lda w4+1
  2592  b777 9d0016             	sta BLK2+256,x
  2593                          	+A16

; ******** macro from mli816c.a
   163  b77a c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2594  b77c a548               	lda f_key
  2595  b77e 2000a8             	jsr wr_blk2
  2596  b781 a5ac               .idx	lda w4
  2597  b783 2009b6             	jsr loadidx
  2598  b786 a5b2               	lda fb
  2599  b788 29ff00             	and #$00ff
  2600  b78b 18                 	clc
  2601  b78c 690002             	adc #512
  2602  b78f a8                 	tay
  2603  b790 b756               	lda [f_iobuf],y
  2604  b792 29ff00             	and #$00ff
  2605  b795 85b6               	sta mb
  2606  b797 98                 	tya
  2607  b798 18                 	clc
  2608  b799 690001             	adc #256
  2609  b79c a8                 	tay
  2610  b79d b756               	lda [f_iobuf],y
  2611  b79f 29ff00             	and #$00ff
  2612  b7a2 eb                 	xba
  2613  b7a3 05b6               	ora mb
  2614  b7a5 85b6               	sta mb
  2615  b7a7 c528               	cmp vb_total
  2616  b7a9 b034               	bcs .bad2
  2617  b7ab a5b6               	lda mb
  2618  b7ad d02f               	bne .ret
  2619  b7af a5b4               	lda alloc_f
  2620  b7b1 f02b               	beq .ret
  2621  b7b3 2034b6             	jsr fileblock
  2622  b7b6 85b6               	sta mb
  2623  b7b8 a5b2               	lda fb
  2624  b7ba 29ff00             	and #$00ff
  2625  b7bd 18                 	clc
  2626  b7be 690002             	adc #512
  2627  b7c1 a8                 	tay
  2628                          	+A8

; ******** macro from mli816c.a
   159  b7c2 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2629  b7c4 a5b6               	lda mb
  2630  b7c6 9756               	sta [f_iobuf],y
  2631                          	+A16

; ******** macro from mli816c.a
   163  b7c8 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2632  b7ca 98                 	tya
  2633  b7cb 18                 	clc
  2634  b7cc 690001             	adc #256
  2635  b7cf a8                 	tay
  2636                          	+A8

; ******** macro from mli816c.a
   159  b7d0 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2637  b7d2 a5b7               	lda mb+1
  2638  b7d4 9756               	sta [f_iobuf],y
  2639                          	+A16

; ******** macro from mli816c.a
   163  b7d6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2640  b7d8 a90200             	lda #$02
  2641  b7db 2011a7             	jsr dirtyor
  2642  b7de 60                 .ret	rts
  2643  b7df a95a00             .bad2	lda #$5a
  2644  b7e2 4c07a6             	jmp throw
  2645                          
  2646                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2647                          	!zone loaddata
  2648                          loaddata
  2649  b7e5 a55a               	lda f_datafb
  2650  b7e7 c5b2               	cmp fb
  2651  b7e9 d009               	bne .diff
  2652  b7eb a55c               	lda f_datablk
  2653  b7ed d004               	bne .ret
  2654  b7ef a5b4               	lda alloc_f
  2655  b7f1 d015               	bne .map
  2656  b7f3 60                 .ret	rts
  2657  b7f4 a546               .diff	lda f_dirty
  2658  b7f6 290100             	and #$0001
  2659  b7f9 f007               	beq +
  2660  b7fb a55c               	lda f_datablk
  2661  b7fd f003               	beq +
  2662  b7ff 2001b6             	jsr wrdata
  2663  b802 a9fe00             +	lda #$fe
  2664  b805 201aa7             	jsr dirtyand
  2665  b808 2042b6             .map	jsr mapblock
  2666  b80b a55a               	lda f_datafb
  2667  b80d c5b2               	cmp fb
  2668  b80f f018               	beq .set
  2669  b811 a5b6               	lda mb
  2670  b813 f008               	beq .zero
  2671  b815 20e4b5             	jsr fbuf_data
  2672  b818 20d2a7             	jsr rdb
  2673  b81b 800c               	bra .set
  2674  b81d a0fe01             .zero	ldy #510
  2675  b820 a90000             	lda #0
  2676  b823 9756               -	sta [f_iobuf],y
  2677  b825 88                 	dey
  2678  b826 88                 	dey
  2679  b827 10fa               	bpl -
  2680  b829 a5b2               .set	lda fb
  2681  b82b 855a               	sta f_datafb
  2682  b82d a5b6               	lda mb
  2683  b82f 855c               	sta f_datablk
  2684  b831 60                 	rts
  2685                          
  2686                          	!zone markgeeof
  2687                          markgeeof			; carry set if f_mark >= f_eof
  2688  b832 a554               	lda f_mark+2
  2689  b834 c550               	cmp f_eof+2
  2690  b836 d004               	bne +
  2691  b838 a552               	lda f_mark
  2692  b83a c54e               	cmp f_eof
  2693  b83c 60                 +	rts
  2694                          
  2695                          	!zone c_read
  2696                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2697  b83d a90000             	lda #0			; +7 trans_count (r)
  2698  b840 a00700             	ldy #7
  2699  b843 970c               	sta [parm],y
  2700  b845 203ab4             	jsr reffcb
  2701  b848 a00200             	ldy #2
  2702  b84b a21400             	ldx #ubuf
  2703  b84e 2068a6             	jsr getptr
  2704  b851 a00500             	ldy #5
  2705  b854 b70c               	lda [parm],y
  2706  b856 85cc               	sta count
  2707  b858 64ca               	stz trans
  2708  b85a a543               	lda f_acc
  2709  b85c 290100             	and #$0001
  2710  b85f d004               	bne +
  2711  b861 a94e00             	lda #$4e
  2712  b864 60                 	rts
  2713  b865 2032b8             +	jsr markgeeof
  2714  b868 9008               	bcc +
  2715  b86a a5cc               	lda count
  2716  b86c f003               	beq ++
  2717  b86e a94c00             	lda #$4c
  2718  b871 60                 ++	rts
  2719  b872 a984b8             +	lda #readloop
  2720  b875 8520               	sta tryvec
  2721  b877 2010a6             	jsr trycall
  2722                          	!zone transout
  2723                          transout			; (A = the error) the transfer count into the table
  2724  b87a 48                 	pha
  2725  b87b a5ca               	lda trans
  2726  b87d a00700             	ldy #7
  2727  b880 970c               	sta [parm],y
  2728  b882 68                 	pla
  2729  b883 60                 	rts
  2730                          	!zone readloop
  2731                          readloop
  2732  b884 a5ca               	lda trans
  2733  b886 c5cc               	cmp count
  2734  b888 b03c               	bcs .done
  2735  b88a 2032b8             	jsr markgeeof
  2736  b88d b037               	bcs .done
  2737  b88f a553               	lda f_mark+1
  2738  b891 4a                 	lsr
  2739  b892 85b2               	sta fb
  2740  b894 64b4               	stz alloc_f
  2741  b896 20e5b7             	jsr loaddata
  2742  b899 a552               	lda f_mark
  2743  b89b 29ff01             	and #$01ff
  2744  b89e a8                 	tay
  2745                          	+A8

; ******** macro from mli816c.a
   159  b89f e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2746  b8a1 b756               	lda [f_iobuf],y
  2747  b8a3 a4ca               	ldy trans
  2748  b8a5 9714               	sta [ubuf],y
  2749  b8a7 85ce               	sta ch
  2750                          	+A16

; ******** macro from mli816c.a
   163  b8a9 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2751  b8ab e6ca               	inc trans
  2752  b8ad e652               	inc f_mark
  2753  b8af d002               	bne +
  2754  b8b1 e654               	inc f_mark+2
  2755  b8b3 a544               +	lda f_nlm
  2756  b8b5 29ff00             	and #$00ff
  2757  b8b8 f0ca               	beq readloop
  2758                          	+A8

; ******** macro from mli816c.a
   159  b8ba e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2759  b8bc a5ce               	lda ch
  2760  b8be 2544               	and f_nlm
  2761  b8c0 c545               	cmp f_nlc
  2762                          	+A16

; ******** macro from mli816c.a
   163  b8c2 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2763  b8c4 d0be               	bne readloop
  2764  b8c6 a90000             .done	lda #0
  2765  b8c9 60                 	rts
  2766                          
  2767                          	!zone c_write
  2768                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2769  b8ca a90000             	lda #0			; +7 trans_count (r)
  2770  b8cd a00700             	ldy #7
  2771  b8d0 970c               	sta [parm],y
  2772  b8d2 203ab4             	jsr reffcb
  2773  b8d5 a00200             	ldy #2
  2774  b8d8 a21400             	ldx #ubuf
  2775  b8db 2068a6             	jsr getptr
  2776  b8de a00500             	ldy #5
  2777  b8e1 b70c               	lda [parm],y
  2778  b8e3 85cc               	sta count
  2779  b8e5 64ca               	stz trans
  2780  b8e7 a543               	lda f_acc
  2781  b8e9 290200             	and #$0002
  2782  b8ec d004               	bne +
  2783  b8ee a94e00             	lda #$4e
  2784  b8f1 60                 	rts
  2785  b8f2 a9fdb8             +	lda #writeloop
  2786  b8f5 8520               	sta tryvec
  2787  b8f7 2010a6             	jsr trycall
  2788  b8fa 4c7ab8             	jmp transout
  2789                          	!zone writeloop
  2790                          writeloop
  2791  b8fd a5ca               	lda trans
  2792  b8ff c5cc               	cmp count
  2793  b901 b061               	bcs .done
  2794  b903 a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2795  b905 c9ff00             	cmp #$00ff
  2796  b908 d00b               	bne +
  2797  b90a a552               	lda f_mark
  2798  b90c c9ffff             	cmp #$ffff
  2799  b90f d004               	bne +
  2800  b911 a94d00             	lda #$4d
  2801  b914 60                 	rts
  2802  b915 a553               +	lda f_mark+1
  2803  b917 4a                 	lsr
  2804  b918 85b2               	sta fb
  2805  b91a a90100             	lda #1
  2806  b91d 85b4               	sta alloc_f
  2807  b91f 20e5b7             	jsr loaddata
  2808  b922 a4ca               	ldy trans
  2809                          	+A8

; ******** macro from mli816c.a
   159  b924 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2810  b926 b714               	lda [ubuf],y
  2811  b928 85ce               	sta ch
  2812                          	+A16

; ******** macro from mli816c.a
   163  b92a c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2813  b92c a552               	lda f_mark
  2814  b92e 29ff01             	and #$01ff
  2815  b931 a8                 	tay
  2816                          	+A8

; ******** macro from mli816c.a
   159  b932 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2817  b934 a5ce               	lda ch
  2818  b936 9756               	sta [f_iobuf],y
  2819                          	+A16

; ******** macro from mli816c.a
   163  b938 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2820  b93a a90100             	lda #$01
  2821  b93d 2011a7             	jsr dirtyor
  2822  b940 e6ca               	inc trans
  2823  b942 e652               	inc f_mark
  2824  b944 d002               	bne +
  2825  b946 e654               	inc f_mark+2
  2826  b948 a550               +	lda f_eof+2		; past the end: the end moves
  2827  b94a c554               	cmp f_mark+2
  2828  b94c d004               	bne +
  2829  b94e a54e               	lda f_eof
  2830  b950 c552               	cmp f_mark
  2831  b952 b0a9               +	bcs writeloop
  2832  b954 a552               	lda f_mark
  2833  b956 854e               	sta f_eof
  2834  b958 a554               	lda f_mark+2
  2835  b95a 8550               	sta f_eof+2
  2836  b95c a90400             	lda #$04
  2837  b95f 2011a7             	jsr dirtyor
  2838  b962 8099               	bra writeloop
  2839  b964 a5cc               .done	lda count
  2840  b966 f006               	beq +
  2841  b968 a90400             	lda #$04		; (the modification date)
  2842  b96b 2011a7             	jsr dirtyor
  2843  b96e a90000             +	lda #0
  2844  b971 60                 	rts
  2845                          
  2846                          	!zone c_flush
  2847                          c_flush				; $CD: +1 ref_num (0 = all)
  2848  b972 a00100             	ldy #1
  2849  b975 b70c               	lda [parm],y
  2850  b977 29ff00             	and #$00ff
  2851  b97a d032               	bne .one
  2852  b97c a20000             	ldx #0
  2853  b97f 86c2               .all	stx v5
  2854  b981 bd0019             	lda FCBT,x
  2855  b984 29ff00             	and #$00ff
  2856  b987 f015               	beq .next
  2857  b989 8a                 	txa
  2858  b98a 4a                 	lsr
  2859  b98b 4a                 	lsr
  2860  b98c 4a                 	lsr
  2861  b98d 4a                 	lsr
  2862  b98e 4a                 	lsr
  2863  b98f 1a                 	inc
  2864  b990 20edb3             	jsr getfcb
  2865  b993 2052b5             	jsr flushfcb
  2866  b996 2025b4             	jsr putfcb
  2867  b999 a9ffff             	lda #$ffff
  2868  b99c 8502               	sta curfcb
  2869  b99e a5c2               .next	lda v5
  2870  b9a0 18                 	clc
  2871  b9a1 692000             	adc #32
  2872  b9a4 aa                 	tax
  2873  b9a5 e00001             	cpx #256
  2874  b9a8 d0d5               	bne .all
  2875  b9aa a90000             	lda #0
  2876  b9ad 60                 	rts
  2877  b9ae 20edb3             .one	jsr getfcb
  2878  b9b1 b004               	bcs +
  2879  b9b3 a94300             	lda #$43
  2880  b9b6 60                 	rts
  2881  b9b7 4c52b5             +	jmp flushfcb
  2882                          
  2883                          	!zone c_close
  2884                          c_close				; $CC: +1 ref_num (0 = all)
  2885  b9ba a00100             	ldy #1
  2886  b9bd b70c               	lda [parm],y
  2887  b9bf 29ff00             	and #$00ff
  2888  b9c2 d044               	bne .one
  2889  b9c4 64c4               	stz v6			; err
  2890  b9c6 a20000             	ldx #0
  2891  b9c9 86c2               .all	stx v5
  2892  b9cb bd0019             	lda FCBT,x
  2893  b9ce 29ff00             	and #$00ff
  2894  b9d1 f026               	beq .next
  2895  b9d3 8a                 	txa
  2896  b9d4 4a                 	lsr
  2897  b9d5 4a                 	lsr
  2898  b9d6 4a                 	lsr
  2899  b9d7 4a                 	lsr
  2900  b9d8 4a                 	lsr
  2901  b9d9 1a                 	inc
  2902  b9da 20edb3             	jsr getfcb
  2903  b9dd a952b5             	lda #flushfcb
  2904  b9e0 8520               	sta tryvec
  2905  b9e2 2010a6             	jsr trycall
  2906  b9e5 a6c4               	ldx v6
  2907  b9e7 d002               	bne +
  2908  b9e9 85c4               	sta v6
  2909                          +	+A8

; ******** macro from mli816c.a
   159  b9eb e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2910  b9ed 6440               	stz f_used
  2911                          	+A16

; ******** macro from mli816c.a
   163  b9ef c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2912  b9f1 2025b4             	jsr putfcb
  2913  b9f4 a9ffff             	lda #$ffff
  2914  b9f7 8502               	sta curfcb
  2915  b9f9 a5c2               .next	lda v5
  2916  b9fb 18                 	clc
  2917  b9fc 692000             	adc #32
  2918  b9ff aa                 	tax
  2919  ba00 e00001             	cpx #256
  2920  ba03 d0c4               	bne .all
  2921  ba05 a5c4               	lda v6
  2922  ba07 60                 	rts
  2923  ba08 20edb3             .one	jsr getfcb
  2924  ba0b b004               	bcs +
  2925  ba0d a94300             	lda #$43
  2926  ba10 60                 	rts
  2927                          +	+A8

; ******** macro from mli816c.a
   159  ba11 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2928  ba13 6440               	stz f_used		; (closed even if the flush fails)
  2929                          	+A16

; ******** macro from mli816c.a
   163  ba15 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2930  ba17 4c52b5             	jmp flushfcb
  2931                          
  2932                          	!zone c_setmark
  2933                          c_setmark			; $CE: +1 ref_num, +2 position
  2934  ba1a 203ab4             	jsr reffcb
  2935  ba1d 203cba             	jsr parm24
  2936  ba20 a550               	lda f_eof+2
  2937  ba22 c5c8               	cmp v8
  2938  ba24 d004               	bne +
  2939  ba26 a54e               	lda f_eof
  2940  ba28 c5c6               	cmp v7
  2941  ba2a b004               +	bcs +
  2942  ba2c a94d00             	lda #$4d
  2943  ba2f 60                 	rts
  2944  ba30 a5c6               +	lda v7
  2945  ba32 8552               	sta f_mark
  2946  ba34 a5c8               	lda v8
  2947  ba36 8554               	sta f_mark+2
  2948  ba38 a90000             	lda #0
  2949  ba3b 60                 	rts
  2950                          
  2951                          	!zone parm24
  2952                          parm24				; v8:v7 = the 3 byte value at +2
  2953  ba3c a00200             	ldy #2
  2954  ba3f b70c               	lda [parm],y
  2955  ba41 85c6               	sta v7
  2956  ba43 a00400             	ldy #4
  2957  ba46 b70c               	lda [parm],y
  2958  ba48 29ff00             	and #$00ff
  2959  ba4b 85c8               	sta v8
  2960  ba4d 60                 	rts
  2961                          
  2962                          	!zone out24
  2963                          out24				; the 3 byte value v8:v7 to +2
  2964  ba4e a5c6               	lda v7
  2965  ba50 a00200             	ldy #2
  2966  ba53 970c               	sta [parm],y
  2967                          	+A8

; ******** macro from mli816c.a
   159  ba55 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2968  ba57 a5c8               	lda v8
  2969  ba59 a00400             	ldy #4
  2970  ba5c 970c               	sta [parm],y
  2971                          	+A16

; ******** macro from mli816c.a
   163  ba5e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2972  ba60 a90000             	lda #0
  2973  ba63 60                 	rts
  2974                          
  2975                          	!zone c_getmark
  2976                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2977  ba64 203ab4             	jsr reffcb
  2978  ba67 a552               	lda f_mark
  2979  ba69 85c6               	sta v7
  2980  ba6b a554               	lda f_mark+2
  2981  ba6d 85c8               	sta v8
  2982  ba6f 80dd               	bra out24
  2983                          
  2984                          	!zone c_geteof
  2985                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2986  ba71 203ab4             	jsr reffcb
  2987  ba74 a54e               	lda f_eof
  2988  ba76 85c6               	sta v7
  2989  ba78 a550               	lda f_eof+2
  2990  ba7a 85c8               	sta v8
  2991  ba7c 80d0               	bra out24
  2992                          
  2993                          	!zone c_seteof
  2994                          c_seteof			; $D0: +1 ref_num, +2 eof
  2995  ba7e 203ab4             	jsr reffcb
  2996  ba81 a543               	lda f_acc
  2997  ba83 290200             	and #$0002
  2998  ba86 d004               	bne +
  2999  ba88 a94e00             	lda #$4e
  3000  ba8b 60                 	rts
  3001  ba8c 203cba             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  3002  ba8f a5c8               	lda v8
  3003  ba91 c550               	cmp f_eof+2
  3004  ba93 d004               	bne +
  3005  ba95 a5c6               	lda v7
  3006  ba97 c54e               	cmp f_eof
  3007  ba99 9003               +	bcc +
  3008  ba9b 4c1cbb             	jmp .set
  3009  ba9e 2052b5             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  3010  baa1 a5c6               	lda v7			; always stays)
  3011  baa3 18                 	clc
  3012  baa4 69ff01             	adc #511
  3013  baa7 85d0               	sta dv0
  3014  baa9 a5c8               	lda v8
  3015  baab 690000             	adc #0
  3016  baae 85d2               	sta dv1
  3017  bab0 2023a7             	jsr div512
  3018  bab3 d003               	bne +
  3019  bab5 a90100             	lda #1
  3020  bab8 85b8               +	sta v0			; keep
  3021  baba a54e               	lda f_eof
  3022  babc 18                 	clc
  3023  babd 69ff01             	adc #511
  3024  bac0 85d0               	sta dv0
  3025  bac2 a550               	lda f_eof+2
  3026  bac4 690000             	adc #0
  3027  bac7 85d2               	sta dv1
  3028  bac9 2023a7             	jsr div512
  3029  bacc 85ba               	sta v1			; have
  3030  bace a5b8               	lda v0
  3031  bad0 85bc               	sta v2			; fb
  3032  bad2 a5bc               .l	lda v2
  3033  bad4 c5ba               	cmp v1
  3034  bad6 b03a               	bcs .done
  3035  bad8 85b2               	sta fb
  3036  bada 64b4               	stz alloc_f
  3037  badc 2042b6             	jsr mapblock
  3038  badf a5b6               	lda mb
  3039  bae1 f02b               	beq .next
  3040  bae3 20beab             	jsr release
  3041  bae6 a5bc               	lda v2
  3042  bae8 29ff00             	and #$00ff
  3043  baeb 18                 	clc
  3044  baec 690002             	adc #512
  3045  baef a8                 	tay
  3046                          	+A8

; ******** macro from mli816c.a
   159  baf0 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3047  baf2 a900               	lda #0
  3048  baf4 9756               	sta [f_iobuf],y
  3049                          	+A16

; ******** macro from mli816c.a
   163  baf6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3050  baf8 98                 	tya
  3051  baf9 18                 	clc
  3052  bafa 690001             	adc #256
  3053  bafd a8                 	tay
  3054                          	+A8

; ******** macro from mli816c.a
   159  bafe e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3055  bb00 a900               	lda #0
  3056  bb02 9756               	sta [f_iobuf],y
  3057                          	+A16

; ******** macro from mli816c.a
   163  bb04 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3058  bb06 a90200             	lda #$02
  3059  bb09 2011a7             	jsr dirtyor
  3060  bb0c c64a               	dec f_bused
  3061  bb0e e6bc               .next	inc v2
  3062  bb10 80c0               	bra .l
  3063  bb12 2052b5             .done	jsr flushfcb
  3064  bb15 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  3065  bb18 855a               	sta f_datafb
  3066  bb1a 645c               	stz f_datablk
  3067  bb1c a5c6               .set	lda v7
  3068  bb1e 854e               	sta f_eof
  3069  bb20 a5c8               	lda v8
  3070  bb22 8550               	sta f_eof+2
  3071  bb24 a554               	lda f_mark+2		; mark > eof: mark = eof
  3072  bb26 c5c8               	cmp v8
  3073  bb28 d004               	bne +
  3074  bb2a a552               	lda f_mark
  3075  bb2c c5c6               	cmp v7
  3076  bb2e f00a               +	beq +
  3077  bb30 9008               	bcc +
  3078  bb32 a5c6               	lda v7
  3079  bb34 8552               	sta f_mark
  3080  bb36 a5c8               	lda v8
  3081  bb38 8554               	sta f_mark+2
  3082  bb3a a90400             +	lda #$04
  3083  bb3d 2011a7             	jsr dirtyor
  3084  bb40 a90000             	lda #0
  3085  bb43 60                 	rts
  3086                          
  3087                          	!zone c_setbuf
  3088                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  3089  bb44 203ab4             	jsr reffcb
  3090  bb47 a00200             	ldy #2
  3091  bb4a a21400             	ldx #ubuf
  3092  bb4d 2068a6             	jsr getptr
  3093  bb50 a00000             	ldy #0
  3094  bb53 b756               -	lda [f_iobuf],y
  3095  bb55 9714               	sta [ubuf],y
  3096  bb57 c8                 	iny
  3097  bb58 c8                 	iny
  3098  bb59 c00004             	cpy #1024
  3099  bb5c d0f5               	bne -
  3100  bb5e a514               	lda ubuf
  3101  bb60 8556               	sta f_iobuf
  3102  bb62 a516               	lda ubuf+2
  3103  bb64 8558               	sta f_iobuf+2
  3104  bb66 a90000             	lda #0
  3105  bb69 60                 	rts
  3106                          
  3107                          	!zone c_getbuf
  3108                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  3109  bb6a 203ab4             	jsr reffcb
  3110  bb6d a556               	lda f_iobuf
  3111  bb6f 85c6               	sta v7
  3112  bb71 a558               	lda f_iobuf+2
  3113  bb73 85c8               	sta v8
  3114  bb75 4c4eba             	jmp out24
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
  3210  bb78 08                 	php
  3211  bb79 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  3212  bb7b da                 	phx
  3213  bb7c 5a                 	phy
  3214  bb7d 0b                 	phd
  3215  bb7e 8b                 	phb
  3216  bb7f a90012             	lda #FIDP
  3217  bb82 5b                 	tcd
  3218  bb83 f40000             	pea $0000
  3219  bb86 ab                 	plb
  3220  bb87 ab                 	plb
  3221                          	+PUTS fibanner

; ******** macro from mli816c.a
  3201                          .s
  3202  bb88 a9eccb              lda #.s
  3203  bb8b 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3222                          .cmd	+PUTS fiprompt

; ******** macro from mli816c.a
  3201                          .s
  3202  bb8e a903cc              lda #.s
  3203  bb91 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3223  bb94 209ecb             	jsr figetline
  3224                          	+A8			;

; ******** macro from mli816c.a
   159  bb97 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3224                           the command: its first letter, then the argument (anything
  3225  bb99 a20000             	ldx #0			; after the first space)
  3226  bb9c bd001c             -	lda FI_LINE,x
  3227  bb9f c920               	cmp #' '
  3228  bba1 d003               	bne +
  3229  bba3 e8                 	inx
  3230  bba4 80f6               	bra -
  3231  bba6 c961               +	cmp #'a'
  3232  bba8 9006               	bcc +
  3233  bbaa c97b               	cmp #'z'+1
  3234  bbac b002               	bcs +
  3235  bbae e91f               	sbc #$1f
  3236  bbb0 8532               +	sta ficmd
  3237  bbb2 6433               	stz ficmd+1
  3238  bbb4 48                 	pha
  3239  bbb5 bd011c             	lda FI_LINE+1,x		; the second letter: only O matters (o and O, and nothing
  3240  bbb8 29df               	and #$df		; else, AND $DF to O)
  3241  bbba 8534               	sta ficmd2
  3242  bbbc 6435               	stz ficmd2+1
  3243  bbbe 68                 	pla
  3244  bbbf c900               	cmp #0
  3245  bbc1 f016               	beq .arg
  3246  bbc3 bd001c             -	lda FI_LINE,x
  3247  bbc6 f011               	beq .arg
  3248  bbc8 c920               	cmp #' '
  3249  bbca f003               	beq +
  3250  bbcc e8                 	inx
  3251  bbcd 80f4               	bra -
  3252                          +
  3253  bbcf bd001c             -	lda FI_LINE,x
  3254  bbd2 c920               	cmp #' '
  3255  bbd4 d003               	bne .arg
  3256  bbd6 e8                 	inx
  3257  bbd7 80f6               	bra -
  3258  bbd9 a00000             .arg	ldy #0
  3259  bbdc bd001c             -	lda FI_LINE,x
  3260  bbdf f007               	beq +
  3261  bbe1 c8                 	iny
  3262  bbe2 99001d             	sta FI_ARG,y
  3263  bbe5 e8                 	inx
  3264  bbe6 80f4               	bra -
  3265                          +
  3266  bbe8 c00000             -	cpy #0			; (trailing spaces off)
  3267  bbeb f00a               	beq +
  3268  bbed b9001d             	lda FI_ARG,y
  3269  bbf0 c920               	cmp #' '
  3270  bbf2 d003               	bne +
  3271  bbf4 88                 	dey
  3272  bbf5 80f1               	bra -
  3273  bbf7 98                 +	tya
  3274  bbf8 8d001d             	sta FI_ARG
  3275                          	+A16

; ******** macro from mli816c.a
   163  bbfb c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3276  bbfd a532               	lda ficmd
  3277  bbff f08d               	beq .cmd
  3278  bc01 c94f00             	cmp #'O'
  3279  bc04 d006               	bne +
  3280  bc06 20abbc             	jsr fionline
  3281  bc09 4c8ebb             	jmp .cmd
  3282  bc0c c95000             +	cmp #'P'
  3283  bc0f d006               	bne +
  3284  bc11 2054bd             	jsr fiprefix
  3285  bc14 4c8ebb             	jmp .cmd
  3286  bc17 c94300             +	cmp #'C'
  3287  bc1a d013               	bne ++
  3288  bc1c a634               	ldx ficmd2		; CO...: COPY; C, CA...: catalog
  3289  bc1e e04f00             	cpx #'O'
  3290  bc21 d006               	bne +
  3291  bc23 207bbe             	jsr ficopycmd
  3292  bc26 4c8ebb             	jmp .cmd
  3293  bc29 20c0bd             +	jsr ficcmd
  3294  bc2c 4c8ebb             	jmp .cmd
  3295  bc2f c94400             ++	cmp #'D'
  3296  bc32 d006               	bne +
  3297  bc34 20f7be             	jsr fidelete
  3298  bc37 4c8ebb             	jmp .cmd
  3299  bc3a c95200             +	cmp #'R'
  3300  bc3d d006               	bne +
  3301  bc3f 2054be             	jsr firename
  3302  bc42 4c8ebb             	jmp .cmd
  3303  bc45 c95300             +	cmp #'S'
  3304  bc48 d006               	bne +
  3305  bc4a 2085be             	jsr fisavecmd
  3306  bc4d 4c8ebb             	jmp .cmd
  3307  bc50 c94c00             +	cmp #'L'
  3308  bc53 d006               	bne +
  3309  bc55 20cbbe             	jsr filoadcmd
  3310  bc58 4c8ebb             	jmp .cmd
  3311  bc5b c95400             +	cmp #'T'
  3312  bc5e d013               	bne ++
  3313  bc60 a634               	ldx ficmd2		; TY...: TYPE (show a file); T: set its type
  3314  bc62 e05900             	cpx #'Y'
  3315  bc65 d006               	bne +
  3316  bc67 200ec5             	jsr fityshow
  3317  bc6a 4c8ebb             	jmp .cmd
  3318  bc6d 20a3be             +	jsr fitypecmd
  3319  bc70 4c8ebb             	jmp .cmd
  3320  bc73 c94800             ++	cmp #'H'
  3321  bc76 d006               	bne +
  3322  bc78 2013c5             	jsr fihexcmd
  3323  bc7b 4c8ebb             	jmp .cmd
  3324  bc7e c94d00             +	cmp #'M'
  3325  bc81 d006               	bne +
  3326  bc83 201ebe             	jsr fimkdir
  3327  bc86 4c8ebb             	jmp .cmd
  3328  bc89 c93f00             +	cmp #'?'
  3329  bc8c d009               	bne +
  3330                          	+PUTS fihelp

; ******** macro from mli816c.a
  3201                          .s
  3202  bc8e a90acc              lda #.s
  3203  bc91 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3331  bc94 4c8ebb             	jmp .cmd
  3332  bc97 c95100             +	cmp #'Q'
  3333  bc9a f009               	beq .quit
  3334                          	+PUTS fiunknown

; ******** macro from mli816c.a
  3201                          .s
  3202  bc9c a9face              lda #.s
  3203  bc9f 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3335  bca2 4c8ebb             	jmp .cmd
  3336  bca5 ab                 .quit	plb
  3337  bca6 2b                 	pld
  3338  bca7 7a                 	ply
  3339  bca8 fa                 	plx
  3340  bca9 28                 	plp
  3341  bcaa 6b                 	rtl
  3342                          
  3343                          	!zone fionline
  3344                          fionline			; O: the volumes online
  3345  bcab a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
  3346  bcae a90000             	lda #0			; device 0 with an error starts with one too)
  3347  bcb1 9f00a017           -	sta FI_IOBUF,x
  3348  bcb5 ca                 	dex
  3349  bcb6 ca                 	dex
  3350  bcb7 10f8               	bpl -
  3351                          	+A8

; ******** macro from mli816c.a
   159  bcb9 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3352  bcbb a902               	lda #2
  3353  bcbd 8d501c             	sta FI_PARM
  3354  bcc0 9c511c             	stz FI_PARM+1
  3355                          	+A16

; ******** macro from mli816c.a
   163  bcc3 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3356  bcc5 a900a0             	lda #FI_IOBUF & $ffff
  3357  bcc8 8d521c             	sta FI_PARM+2
  3358  bccb a91700             	lda #FI_IOBUF >> 16
  3359  bcce 8d541c             	sta FI_PARM+4
  3360                          	+MLI $c5

; ******** macro from mli816c.a
  3196                          .call
  3197  bcd1 2200a51d            jsl CBL+core_mli
  3198  bcd5 c5                  !byte .call
  3199  bcd6 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3361  bcd9 9003               	bcc +
  3362  bcdb 4cdabd             	jmp fierror
  3363  bcde a20000             +	ldx #0
  3364  bce1 a91000             	lda #16
  3365  bce4 852a               	sta fit1
  3366  bce6 bf00a017           .rec	lda FI_IOBUF,x
  3367  bcea 29ff00             	and #$00ff
  3368  bced d00a               	bne +
  3369  bcef bf01a017           	lda FI_IOBUF+1,x
  3370  bcf3 29ff00             	and #$00ff
  3371  bcf6 d001               	bne +
  3372  bcf8 60                 	rts
  3373  bcf9 8628               +	stx fit0
  3374  bcfb bf00a017           	lda FI_IOBUF,x
  3375  bcff 4a                 	lsr
  3376  bd00 4a                 	lsr
  3377  bd01 4a                 	lsr
  3378  bd02 4a                 	lsr
  3379  bd03 2024cb             	jsr fihexdig
  3380  bd06 a92000             	lda #' '
  3381  bd09 20e0ca             	jsr fiputc
  3382  bd0c 20e0ca             	jsr fiputc
  3383  bd0f a628               	ldx fit0
  3384  bd11 bf00a017           	lda FI_IOBUF,x
  3385  bd15 290f00             	and #$000f
  3386  bd18 f016               	beq .err
  3387  bd1a 852c               	sta fit2
  3388  bd1c a92f00             	lda #'/'
  3389  bd1f 20e0ca             	jsr fiputc
  3390  bd22 e8                 -	inx
  3391  bd23 bf00a017           	lda FI_IOBUF,x
  3392  bd27 20e0ca             	jsr fiputc
  3393  bd2a c62c               	dec fit2
  3394  bd2c d0f4               	bne -
  3395  bd2e 8015               	bra .nl
  3396                          .err	+PUTS fierrpar

; ******** macro from mli816c.a
  3201                          .s
  3202  bd30 a922cf              lda #.s
  3203  bd33 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3397  bd36 a628               	ldx fit0
  3398  bd38 bf01a017           	lda FI_IOBUF+1,x
  3399  bd3c 201bcb             	jsr fihex8
  3400  bd3f a92900             	lda #')'
  3401  bd42 20e0ca             	jsr fiputc
  3402  bd45 20edca             .nl	jsr ficr
  3403  bd48 a528               	lda fit0
  3404  bd4a 18                 	clc
  3405  bd4b 691000             	adc #16
  3406  bd4e aa                 	tax
  3407  bd4f c62a               	dec fit1
  3408  bd51 d093               	bne .rec
  3409  bd53 60                 	rts
  3410                          
  3411                          	!zone fiprefix
  3412                          fiprefix			; P [path]: set the prefix, or show it
  3413  bd54 ad001d             	lda FI_ARG
  3414  bd57 29ff00             	and #$00ff
  3415  bd5a d028               	bne .set
  3416  bd5c a9b41c             	lda #FI_FULL
  3417  bd5f 2090bd             	jsr figetpfx
  3418  bd62 adb41c             	lda FI_FULL
  3419  bd65 29ff00             	and #$00ff
  3420  bd68 d007               	bne +
  3421                          	+PUTS finopfx

; ******** macro from mli816c.a
  3201                          .s
  3202  bd6a a917cf              lda #.s
  3203  bd6d 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3422  bd70 60                 	rts
  3423  bd71 8528               +	sta fit0
  3424  bd73 a20000             	ldx #0
  3425  bd76 bdb51c             -	lda FI_FULL+1,x
  3426  bd79 20e0ca             	jsr fiputc
  3427  bd7c e8                 	inx
  3428  bd7d e428               	cpx fit0
  3429  bd7f d0f5               	bne -
  3430  bd81 4cedca             	jmp ficr
  3431  bd84 a9001d             .set	lda #FI_ARG
  3432  bd87 20a8bd             	jsr fisetpfx
  3433  bd8a 9003               	bcc +
  3434  bd8c 4cdabd             	jmp fierror
  3435  bd8f 60                 +	rts
  3436                          
  3437                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
  3438  bd90 8d511c             	sta FI_PARM+1
  3439  bd93 9c531c             	stz FI_PARM+3
  3440                          	+A8

; ******** macro from mli816c.a
   159  bd96 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3441  bd98 a901               	lda #1
  3442  bd9a 8d501c             	sta FI_PARM
  3443                          	+A16

; ******** macro from mli816c.a
   163  bd9d c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3444                          	+MLI $c7

; ******** macro from mli816c.a
  3196                          .call
  3197  bd9f 2200a51d            jsl CBL+core_mli
  3198  bda3 c7                  !byte .call
  3199  bda4 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3445  bda7 60                 	rts
  3446                          
  3447                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
  3448  bda8 8d511c             	sta FI_PARM+1
  3449  bdab 9c531c             	stz FI_PARM+3
  3450                          	+A8

; ******** macro from mli816c.a
   159  bdae e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3451  bdb0 a901               	lda #1
  3452  bdb2 8d501c             	sta FI_PARM
  3453                          	+A16

; ******** macro from mli816c.a
   163  bdb5 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3454                          	+MLI $c6

; ******** macro from mli816c.a
  3196                          .call
  3197  bdb7 2200a51d            jsl CBL+core_mli
  3198  bdbb c6                  !byte .call
  3199  bdbc 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3455  bdbf 60                 	rts
  3456                          
  3457                          	!zone ficcmd
  3458                          ficcmd				; C [path]: catalog
  3459  bdc0 6416               	stz ficpath
  3460  bdc2 6418               	stz ficpath+2
  3461  bdc4 ad001d             	lda FI_ARG
  3462  bdc7 29ff00             	and #$00ff
  3463  bdca f005               	beq +
  3464  bdcc a9001d             	lda #FI_ARG
  3465  bdcf 8516               	sta ficpath
  3466  bdd1 203dc7             +	jsr fidocat
  3467  bdd4 f003               	beq +
  3468  bdd6 4cdabd             	jmp fierror
  3469  bdd9 60                 +	rts
  3470                          
  3471                          	!zone fierror
  3472                          fierror				; "Error $xx: the message"
  3473  bdda 29ff00             	and #$00ff
  3474  bddd 8528               	sta fit0
  3475                          	+PUTS fierrtxt

; ******** macro from mli816c.a
  3201                          .s
  3202  bddf a92bcf              lda #.s
  3203  bde2 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3476  bde5 a528               	lda fit0
  3477  bde7 201bcb             	jsr fihex8
  3478  bdea a93a00             	lda #':'
  3479  bded 20e0ca             	jsr fiputc
  3480  bdf0 a92000             	lda #' '
  3481  bdf3 20e0ca             	jsr fiputc
  3482  bdf6 a20000             	ldx #0
  3483  bdf9 bf64d01d           .l	lda+3 CBL+fierrtab,x	; (code, message, 0) ..., 0
  3484  bdfd 29ff00             	and #$00ff
  3485  be00 f011               	beq .found			; (the end: "error")
  3486  be02 c528               	cmp fit0
  3487  be04 f00d               	beq .found
  3488  be06 e8                 -	inx
  3489  be07 bf64d01d           	lda+3 CBL+fierrtab,x
  3490  be0b 29ff00             	and #$00ff
  3491  be0e d0f6               	bne -
  3492  be10 e8                 	inx
  3493  be11 80e6               	bra .l
  3494  be13 8a                 .found	txa
  3495  be14 18                 	clc
  3496  be15 6965d0             	adc #fierrtab+1
  3497  be18 2003cb             	jsr fiputs
  3498  be1b 4cedca             	jmp ficr
  3499                          
  3500                          ; ---------------------------------------------------------------- D, R, CO, S, L, T
  3501                          
  3502                          fimkdir				; M path: make a directory
  3503  be1e ad001d             	lda FI_ARG
  3504  be21 29ff00             	and #$00ff
  3505  be24 f076               	beq fibad
  3506  be26 a90700             	lda #7				; CREATE
  3507  be29 8d501c             	sta FI_PARM
  3508  be2c a9001d             	lda #FI_ARG
  3509  be2f 8d511c             	sta FI_PARM+1
  3510  be32 9c531c             	stz FI_PARM+3			; (the path's bank: 0)
  3511  be35 a9c30f             	lda #$0fc3			; access $C3, file type $0F (DIR)
  3512  be38 8d541c             	sta FI_PARM+4
  3513  be3b 9c561c             	stz FI_PARM+6			; aux type
  3514  be3e a90d00             	lda #$000d			; storage type $0D, then the date and time: now
  3515  be41 8d581c             	sta FI_PARM+8
  3516  be44 9c5a1c             	stz FI_PARM+10
  3517  be47 9c5b1c             	stz FI_PARM+11
  3518                          	+MLI $c0

; ******** macro from mli816c.a
  3196                          .call
  3197  be4a 2200a51d            jsl CBL+core_mli
  3198  be4e c0                  !byte .call
  3199  be4f 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3519  be52 8042               	bra fidone
  3520                          
  3521                          firename			; R old new: rename (in the same directory)
  3522  be54 2055bf             	jsr fisplit
  3523  be57 b043               	bcs fibad
  3524  be59 a90200             	lda #2
  3525  be5c 8d501c             	sta FI_PARM
  3526  be5f a9001d             	lda #FI_ARG
  3527  be62 8d511c             	sta FI_PARM+1
  3528  be65 9c531c             	stz FI_PARM+3
  3529  be68 a9601d             	lda #FI_ARG2
  3530  be6b 8d541c             	sta FI_PARM+4
  3531  be6e 9c561c             	stz FI_PARM+6
  3532                          	+MLI $c2

; ******** macro from mli816c.a
  3196                          .call
  3197  be71 2200a51d            jsl CBL+core_mli
  3198  be75 c2                  !byte .call
  3199  be76 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3533  be79 801b               	bra fidone
  3534                          
  3535                          ficopycmd			; CO from to: copy a file
  3536  be7b 2055bf             	jsr fisplit
  3537  be7e b01c               	bcs fibad
  3538  be80 20e8c2             	jsr ficopy
  3539  be83 8011               	bra fidone
  3540                          
  3541                          fisavecmd			; S path addr len [TYPE=xx]: save memory as a file (BIN)
  3542  be85 2029c0             	jsr fipathnums
  3543  be88 b012               	bcs fibad
  3544  be8a a536               	lda finct
  3545  be8c c90200             	cmp #2
  3546  be8f d00b               	bne fibad
  3547  be91 2093c1             	jsr fibsave
  3548  be94 8000               	bra fidone
  3549                          
  3550  be96 9003               fidone	bcc +			; carry set: print the error in A
  3551  be98 4cdabd             	jmp fierror
  3552  be9b 60                 +	rts
  3553                          
  3554                          fibad	+PUTS fiq		;

; ******** macro from mli816c.a
  3201                          .s
  3202  be9c a9aace              lda #.s
  3203  be9f 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3554                           the wrong arguments
  3555  bea2 60                 	rts
  3556                          
  3557                          fitypecmd			; T path type: set a file's type (type: xx or TYPE=xx)
  3558  bea3 2029c0             	jsr fipathnums
  3559  bea6 b0f4               	bcs fibad
  3560  bea8 a542               	lda fihastype
  3561  beaa f006               	beq +
  3562  beac a536               	lda finct		; TYPE=xx, and no number
  3563  beae d0ec               	bne fibad
  3564  beb0 8014               	bra ++
  3565  beb2 a536               +	lda finct		; one number, $00-$FF
  3566  beb4 c90100             	cmp #1
  3567  beb7 d0e3               	bne fibad
  3568  beb9 a53a               	lda fiaddr+2
  3569  bebb d0df               	bne fibad
  3570  bebd a538               	lda fiaddr
  3571  bebf c90001             	cmp #$0100
  3572  bec2 b0d8               	bcs fibad
  3573  bec4 8540               	sta fitype
  3574  bec6 20cbc3             ++	jsr fisettype
  3575  bec9 80cb               	bra fidone
  3576                          
  3577                          filoadcmd			; L path addr: load a file into memory
  3578  becb 2029c0             	jsr fipathnums
  3579  bece b0cc               	bcs fibad
  3580  bed0 a536               	lda finct
  3581  bed2 c90100             	cmp #1
  3582  bed5 d0c5               	bne fibad
  3583  bed7 203ac2             	jsr fibload
  3584  beda b0ba               	bcs fidone
  3585                          	+PUTS filoaded		;

; ******** macro from mli816c.a
  3201                          .s
  3202  bedc a9bece              lda #.s
  3203  bedf 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3585                           "Loaded $LLLLLL bytes at $AAAAAA"
  3586  bee2 a23c00             	ldx #filen
  3587  bee5 2084c1             	jsr fihex24
  3588                          	+PUTS fibytesat

; ******** macro from mli816c.a
  3201                          .s
  3202  bee8 a9c7ce              lda #.s
  3203  beeb 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3589  beee a23800             	ldx #fiaddr
  3590  bef1 2084c1             	jsr fihex24
  3591  bef4 4cedca             	jmp ficr
  3592                          
  3593                          	!zone fidelete
  3594                          fidelete			; D path: delete a file or an empty directory, after asking
  3595  bef7 ad001d             	lda FI_ARG
  3596  befa 29ff00             	and #$00ff
  3597  befd d003               	bne +
  3598  beff 4c9cbe             	jmp fibad
  3599  bf02 852c               +	sta fit2
  3600                          	+PUTS fidelq

; ******** macro from mli816c.a
  3201                          .s
  3202  bf04 a9adce              lda #.s
  3203  bf07 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3601  bf0a a20000             	ldx #0
  3602  bf0d bd011d             -	lda FI_ARG+1,x
  3603  bf10 20e0ca             	jsr fiputc
  3604  bf13 e8                 	inx
  3605  bf14 e42c               	cpx fit2
  3606  bf16 d0f5               	bne -
  3607                          	+PUTS fiynq

; ******** macro from mli816c.a
  3201                          .s
  3202  bf18 a9b5ce              lda #.s
  3203  bf1b 2003cb              jsr fiputs

; ******** Source: mli816c.a
  3608  bf1e 209ecb             	jsr figetline
  3609  bf21 a20000             	ldx #0
  3610  bf24 bd001c             -	lda FI_LINE,x
  3611  bf27 29ff00             	and #$00ff
  3612  bf2a c92000             	cmp #' '
  3613  bf2d d003               	bne +
  3614  bf2f e8                 	inx
  3615  bf30 80f2               	bra -
  3616  bf32 092000             +	ora #$20		; (Y and y, and nothing else, OR $20 to y)
  3617  bf35 c97900             	cmp #'y'
  3618  bf38 d01a               	bne +
  3619  bf3a a90100             	lda #1			; DESTROY
  3620  bf3d 8d501c             	sta FI_PARM
  3621  bf40 a9001d             	lda #FI_ARG
  3622  bf43 8d511c             	sta FI_PARM+1
  3623  bf46 9c531c             	stz FI_PARM+3
  3624                          	+MLI $c1

; ******** macro from mli816c.a
  3196                          .call
  3197  bf49 2200a51d            jsl CBL+core_mli
  3198  bf4d c1                  !byte .call
  3199  bf4e 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3625  bf51 4c96be             	jmp fidone
  3626  bf54 60                 +	rts
  3627                          
  3628                          	!zone fisplit
  3629                          fisplit				; split FI_ARG at its first space(s): FI_ARG = what's before,
  3630  bf55 ad001d             	lda FI_ARG		; FI_ARG2 = what's after. Carry set if there aren't two parts
  3631  bf58 29ff00             	and #$00ff
  3632  bf5b 8528               	sta fit0		; the length
  3633  bf5d a20000             	ldx #0
  3634  bf60 e428               .s	cpx fit0
  3635  bf62 b03c               	bcs .no			; no space: there's no second part
  3636  bf64 bd011d             	lda FI_ARG+1,x
  3637  bf67 29ff00             	and #$00ff
  3638  bf6a c92000             	cmp #' '
  3639  bf6d f003               	beq +
  3640  bf6f e8                 	inx
  3641  bf70 80ee               	bra .s
  3642  bf72 8a                 +	txa			; (the argument has no leading spaces: X isn't 0)
  3643                          	+A8

; ******** macro from mli816c.a
   159  bf73 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3644  bf75 8d001d             	sta FI_ARG
  3645                          	+A16

; ******** macro from mli816c.a
   163  bf78 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3646  bf7a e8                 -	inx			; (trailing spaces are gone: something follows)
  3647  bf7b bd011d             	lda FI_ARG+1,x
  3648  bf7e 29ff00             	and #$00ff
  3649  bf81 c92000             	cmp #' '
  3650  bf84 f0f4               	beq -
  3651  bf86 a00100             	ldy #1
  3652                          	+A8

; ******** macro from mli816c.a
   159  bf89 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3653  bf8b bd011d             -	lda FI_ARG+1,x
  3654  bf8e 99601d             	sta FI_ARG2,y
  3655  bf91 c8                 	iny
  3656  bf92 e8                 	inx
  3657  bf93 e428               	cpx fit0
  3658  bf95 90f4               	bcc -
  3659  bf97 88                 	dey
  3660  bf98 98                 	tya
  3661  bf99 8d601d             	sta FI_ARG2
  3662                          	+A16

; ******** macro from mli816c.a
   163  bf9c c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3663  bf9e 18                 	clc
  3664  bf9f 60                 	rts
  3665  bfa0 38                 .no	sec
  3666  bfa1 60                 	rts
  3667                          
  3668                          	!zone finametype
  3669                          finametype			; a file type's name at FI_ARG+1,X: TXT, BIN, BAS, SYS ... (the
  3670  bfa2 9b                 	txy			; catalog's names, any case), a whole word -> A = the type, X
  3671  bfa3 98                 	tya			; past it, carry clear. Carry set (X kept) if it isn't one
  3672  bfa4 18                 	clc
  3673  bfa5 690300             	adc #3
  3674  bfa8 c528               	cmp fit0
  3675  bfaa f00d               	beq .w			; three characters left
  3676  bfac b065               	bcs .no
  3677  bfae b9041d             	lda FI_ARG+4,y		; a longer word?
  3678  bfb1 29ff00             	and #$00ff
  3679  bfb4 c92000             	cmp #' '
  3680  bfb7 d05a               	bne .no
  3681  bfb9 a20000             .w	ldx #0
  3682  bfbc e03800             .e	cpx #fitypesend - fitypes
  3683  bfbf f052               	beq .no
  3684  bfc1 bf2dd01d           	lda+3 CBL+fitypes+1,x
  3685  bfc5 29ff00             	and #$00ff
  3686  bfc8 8544               	sta fiv
  3687  bfca b9011d             	lda FI_ARG+1,y
  3688  bfcd 2018c0             	jsr .up
  3689  bfd0 c544               	cmp fiv
  3690  bfd2 d039               	bne .nx
  3691  bfd4 bf2ed01d           	lda+3 CBL+fitypes+2,x
  3692  bfd8 29ff00             	and #$00ff
  3693  bfdb 8544               	sta fiv
  3694  bfdd b9021d             	lda FI_ARG+2,y
  3695  bfe0 2018c0             	jsr .up
  3696  bfe3 c544               	cmp fiv
  3697  bfe5 d026               	bne .nx
  3698  bfe7 bf2fd01d           	lda+3 CBL+fitypes+3,x
  3699  bfeb 29ff00             	and #$00ff
  3700  bfee 8544               	sta fiv
  3701  bff0 b9031d             	lda FI_ARG+3,y
  3702  bff3 2018c0             	jsr .up
  3703  bff6 c544               	cmp fiv
  3704  bff8 d013               	bne .nx
  3705  bffa 6444               	stz fiv			; found
  3706  bffc bf2cd01d           	lda+3 CBL+fitypes,x
  3707  c000 29ff00             	and #$00ff
  3708  c003 48                 	pha
  3709  c004 98                 	tya
  3710  c005 18                 	clc
  3711  c006 690300             	adc #3
  3712  c009 aa                 	tax
  3713  c00a 68                 	pla
  3714  c00b 18                 	clc
  3715  c00c 60                 	rts
  3716  c00d e8                 .nx	inx
  3717  c00e e8                 	inx
  3718  c00f e8                 	inx
  3719  c010 e8                 	inx
  3720  c011 80a9               	bra .e
  3721  c013 6444               .no	stz fiv
  3722  c015 bb                 	tyx
  3723  c016 38                 	sec
  3724  c017 60                 	rts
  3725  c018 29ff00             .up	and #$00ff		; A upper case
  3726  c01b c96100             	cmp #'a'
  3727  c01e 9008               	bcc +
  3728  c020 c97b00             	cmp #'z'+1
  3729  c023 b003               	bcs +
  3730  c025 e91f00             	sbc #$1f		; (carry clear: - $20)
  3731  c028 60                 +	rts
  3732                          
  3733                          	!zone fipathnums
  3734                          fipathnums			; FI_ARG as a path, then up to 2 hex numbers ($1234, 1234 or 1234h,
  3735  c029 ad001d             	lda FI_ARG		; up to $FFFFFF) and a TYPE=xx (00-FF, the same forms), separated
  3736  c02c 29ff00             	and #$00ff		; by spaces: the path -> FI_ARG2, the numbers -> fiaddr, filen,
  3737  c02f 8528               	sta fit0		; finct = how many; the type -> fitype ($06 if none: fihastype
  3738  c031 a90600             	lda #$06		; 0). Carry set if there's no path, a number isn't one, there
  3739  c034 8540               	sta fitype		; are more than 2, or more than one TYPE=
  3740  c036 6442               	stz fihastype
  3741  c038 a20000             	ldx #0
  3742                          	+A8

; ******** macro from mli816c.a
   159  c03b e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3743  c03d e428               -	cpx fit0
  3744  c03f b00d               	bcs +
  3745  c041 bd011d             	lda FI_ARG+1,x
  3746  c044 c920               	cmp #' '
  3747  c046 f006               	beq +
  3748  c048 9d611d             	sta FI_ARG2+1,x
  3749  c04b e8                 	inx
  3750  c04c 80ef               	bra -
  3751  c04e 8a                 +	txa
  3752  c04f 8d601d             	sta FI_ARG2
  3753                          	+A16

; ******** macro from mli816c.a
   163  c052 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3754  c054 e00000             	cpx #0
  3755  c057 d002               	bne +
  3756  c059 38                 	sec			; no path
  3757  c05a 60                 	rts
  3758  c05b 6436               +	stz finct
  3759  c05d 8002               	bra .n
  3760  c05f 18                 .ok	clc
  3761  c060 60                 	rts
  3762  c061 e428               .n	cpx fit0		; spaces
  3763  c063 b0fa               	bcs .ok
  3764  c065 bd011d             	lda FI_ARG+1,x
  3765  c068 29ff00             	and #$00ff
  3766  c06b c92000             	cmp #' '
  3767  c06e d003               	bne .h
  3768  c070 e8                 	inx
  3769  c071 80ee               	bra .n
  3770  c073 20a2bf             .h	jsr finametype		; a type's name on its own: as TYPE=name
  3771  c076 b010               	bcs .h2
  3772  c078 a442               	ldy fihastype
  3773  c07a f002               	beq +
  3774  c07c 38                 	sec			; a second type
  3775  c07d 60                 	rts
  3776  c07e 8540               +	sta fitype
  3777  c080 a90100             	lda #1
  3778  c083 8542               	sta fihastype
  3779  c085 82d9ff             	brl .n
  3780  c088 642c               .h2	stz fit2		; fit2: 0 a number, 1 the type
  3781  c08a 6444               	stz fiv
  3782  c08c 6446               	stz fiv+2
  3783  c08e 642a               	stz fit1		; its digits
  3784  c090 8a                 	txa			; TYPE= (any case)?
  3785  c091 18                 	clc
  3786  c092 690500             	adc #5
  3787  c095 c528               	cmp fit0
  3788  c097 f002               	beq +
  3789  c099 b048               	bcs .num
  3790  c09b 862a               +	stx fit1		; (where the token starts)
  3791  c09d a9d3ce             	lda #fitypeeq
  3792  c0a0 8500               	sta fisp
  3793  c0a2 a91d00             	lda #CBL >> 16
  3794  c0a5 8502               	sta fisp+2
  3795  c0a7 a00000             	ldy #0
  3796  c0aa bd011d             -	lda FI_ARG+1,x
  3797  c0ad 29df00             	and #$00df
  3798  c0b0 8544               	sta fiv
  3799  c0b2 b700               	lda [fisp],y
  3800  c0b4 29df00             	and #$00df
  3801  c0b7 c544               	cmp fiv
  3802  c0b9 d022               	bne .notype
  3803  c0bb e8                 	inx
  3804  c0bc c8                 	iny
  3805  c0bd c00500             	cpy #5
  3806  c0c0 d0e8               	bne -
  3807  c0c2 6444               	stz fiv
  3808  c0c4 642a               	stz fit1
  3809  c0c6 a542               	lda fihastype
  3810  c0c8 d058               	bne .no			; a second TYPE=
  3811  c0ca e62c               	inc fit2
  3812  c0cc 20a2bf             	jsr finametype		; TYPE=name
  3813  c0cf b019               	bcs .dol
  3814  c0d1 8540               	sta fitype
  3815  c0d3 a90100             	lda #1
  3816  c0d6 8542               	sta fihastype
  3817  c0d8 642c               	stz fit2
  3818  c0da 8284ff             	brl .n
  3819  c0dd 6444               .notype	stz fiv			; (a number: back to the token's start)
  3820  c0df a62a               	ldx fit1
  3821  c0e1 642a               	stz fit1
  3822  c0e3 a536               .num	lda finct
  3823  c0e5 c90200             	cmp #2
  3824  c0e8 f038               	beq .no			; a third number
  3825  c0ea bd011d             .dol	lda FI_ARG+1,x
  3826  c0ed 29ff00             	and #$00ff
  3827  c0f0 c92400             	cmp #'$'
  3828  c0f3 d001               	bne .d
  3829  c0f5 e8                 	inx
  3830  c0f6 e428               .d	cpx fit0
  3831  c0f8 b05c               	bcs .de
  3832  c0fa bd011d             	lda FI_ARG+1,x
  3833  c0fd 29ff00             	and #$00ff
  3834  c100 c92000             	cmp #' '
  3835  c103 f051               	beq .de
  3836  c105 c96100             	cmp #'a'
  3837  c108 9003               	bcc +
  3838  c10a e92000             	sbc #$20
  3839  c10d c94800             +	cmp #'H'		; a final h
  3840  c110 d012               	bne .dg
  3841  c112 e8                 	inx
  3842  c113 e428               	cpx fit0
  3843  c115 b03f               	bcs .de
  3844  c117 bd011d             	lda FI_ARG+1,x
  3845  c11a 29ff00             	and #$00ff
  3846  c11d c92000             	cmp #' '
  3847  c120 f034               	beq .de
  3848  c122 38                 .no	sec
  3849  c123 60                 	rts
  3850  c124 38                 .dg	sec
  3851  c125 e93000             	sbc #'0'
  3852  c128 90f8               	bcc .no
  3853  c12a c90a00             	cmp #10
  3854  c12d 900d               	bcc .dv
  3855  c12f e90700             	sbc #'A'-'0'-10
  3856  c132 c90a00             	cmp #10
  3857  c135 90eb               	bcc .no
  3858  c137 c91000             	cmp #16
  3859  c13a b0e6               	bcs .no
  3860  c13c a00400             .dv	ldy #4
  3861  c13f 0644               -	asl fiv
  3862  c141 2646               	rol fiv+2
  3863  c143 88                 	dey
  3864  c144 d0f9               	bne -
  3865  c146 0544               	ora fiv
  3866  c148 8544               	sta fiv
  3867  c14a a546               	lda fiv+2
  3868  c14c c90001             	cmp #$0100
  3869  c14f b0d1               	bcs .no			; past $FFFFFF
  3870  c151 e62a               	inc fit1
  3871  c153 e8                 	inx
  3872  c154 80a0               	bra .d
  3873  c156 a52a               .de	lda fit1
  3874  c158 f0c8               	beq .no			; no digits
  3875  c15a a52c               	lda fit2
  3876  c15c f012               	beq .nm
  3877  c15e a546               	lda fiv+2		; the type: $00-$FF
  3878  c160 d0c0               	bne .no
  3879  c162 a544               	lda fiv
  3880  c164 c90001             	cmp #$0100
  3881  c167 b0b9               	bcs .no
  3882  c169 8540               	sta fitype
  3883  c16b e642               	inc fihastype
  3884  c16d 4c61c0             	jmp .n
  3885  c170 a536               .nm	lda finct
  3886  c172 0a                 	asl
  3887  c173 0a                 	asl
  3888  c174 a8                 	tay
  3889  c175 a544               	lda fiv
  3890  c177 993812             	sta+2 FIDP+fiaddr,y
  3891  c17a a546               	lda fiv+2
  3892  c17c 993a12             	sta+2 FIDP+fiaddr+2,y
  3893  c17f e636               	inc finct
  3894  c181 4c61c0             	jmp .n
  3895                          
  3896                          fihex24				; the 24 bit number at the direct page address X, in hex
  3897  c184 b502               	lda 2,x
  3898  c186 201bcb             	jsr fihex8
  3899  c189 b501               	lda 1,x
  3900  c18b 201bcb             	jsr fihex8
  3901  c18e b500               	lda 0,x
  3902  c190 4c1bcb             	jmp fihex8
  3903                          
  3904                          	!zone fibsave
  3905                          fibsave				; S: save filen bytes at fiaddr as the file FI_ARG2, of type
  3906  c193 6448               	stz fikref1		; fitype (aux type: the address' low 16 bits). A file of that
  3907  c195 644a               	stz fikref2		; name and type is replaced; a directory or another type: $4A.
  3908  c197 209ec4             	jsr fiendchk		; Past $200000: $56
  3909  c19a a95600             	lda #$56
  3910  c19d 9001               	bcc +
  3911  c19f 60                 	rts
  3912  c1a0 a2601d             +	ldx #FI_ARG2		; is it there?
  3913  c1a3 2035c4             	jsr figetinfo
  3914  c1a6 9006               	bcc .there
  3915  c1a8 c94600             	cmp #$46
  3916  c1ab f023               	beq .make
  3917  c1ad 60                 	rts
  3918  c1ae adb81d             .there	lda FI_INFO+8
  3919  c1b1 29ff00             	and #$00ff
  3920  c1b4 c90d00             	cmp #$0d
  3921  c1b7 b00a               	bcs .e4a		; a directory or a volume
  3922  c1b9 adb51d             	lda FI_INFO+5
  3923  c1bc 29ff00             	and #$00ff
  3924  c1bf c540               	cmp fitype
  3925  c1c1 f005               	beq +
  3926  c1c3 a94a00             .e4a	lda #$4a
  3927  c1c6 38                 	sec
  3928  c1c7 60                 	rts
  3929  c1c8 a2601d             +	ldx #FI_ARG2		; DESTROY the old one
  3930  c1cb 2026c4             	jsr fidestroy
  3931  c1ce b05c               	bcs .x
  3932  c1d0 a90700             .make	lda #7			; CREATE it: aux type = the address, dated now
  3933  c1d3 a2601d             	ldx #FI_ARG2
  3934  c1d6 201cc4             	jsr fiparm
  3935  c1d9 a540               	lda fitype
  3936  c1db eb                 	xba
  3937  c1dc 09c300             	ora #$00c3
  3938  c1df 8d541c             	sta FI_PARM+4
  3939  c1e2 a538               	lda fiaddr
  3940  c1e4 8d561c             	sta FI_PARM+6
  3941  c1e7 a90100             	lda #$0001
  3942  c1ea 8d581c             	sta FI_PARM+8
  3943  c1ed 9c591c             	stz FI_PARM+9
  3944  c1f0 9c5b1c             	stz FI_PARM+11
  3945                          	+MLI $c0

; ******** macro from mli816c.a
  3196                          .call
  3197  c1f3 2200a51d            jsl CBL+core_mli
  3198  c1f7 c0                  !byte .call
  3199  c1f8 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3946  c1fb b02f               	bcs .x
  3947  c1fd a2601d             	ldx #FI_ARG2
  3948  c200 a900a0             	lda #FI_IOBUF & $ffff
  3949  c203 204ac4             	jsr fiopen
  3950  c206 b025               	bcs fiundo
  3951  c208 854a               	sta fikref2
  3952  c20a 20b6c4             	jsr fistart		; WRITE it, 32K at a time
  3953  c20d a554               -	lda firest
  3954  c20f 0556               	ora firest+2
  3955  c211 f014               	beq +
  3956  c213 a64a               	ldx fikref2
  3957  c215 20c7c4             	jsr fipiece
  3958                          	+MLI $cb

; ******** macro from mli816c.a
  3196                          .call
  3197  c218 2200a51d            jsl CBL+core_mli
  3198  c21c cb                  !byte .call
  3199  c21d 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3959  c220 b00b               	bcs fiundo
  3960  c222 20ecc4             	jsr fiadvance
  3961  c225 80e6               	bra -
  3962  c227 206cc4             +	jsr ficlose
  3963  c22a b001               	bcs fiundo
  3964  c22c 60                 .x	rts
  3965                          
  3966                          fiundo				; (S, CO) close what's open and delete the file FI_ARG2
  3967  c22d 48                 	pha			; with carry set and A = the error (in A)
  3968  c22e 206cc4             	jsr ficlose
  3969  c231 a2601d             	ldx #FI_ARG2
  3970  c234 2026c4             	jsr fidestroy
  3971  c237 68                 	pla
  3972  c238 38                 	sec
  3973  c239 60                 	rts
  3974                          
  3975                          	!zone fibload
  3976                          fibload				; L: load the file FI_ARG2 at fiaddr (all of it): filen = its
  3977  c23a 6448               	stz fikref1		; length. Past $200000, or (some of it) into the MLI's and
  3978  c23c 644a               	stz fikref2		; the filer's memory ($1000-$1FFF) or the I/O buffer: $56
  3979  c23e a2601d             	ldx #FI_ARG2
  3980  c241 2035c4             	jsr figetinfo
  3981  c244 9001               	bcc +
  3982  c246 60                 	rts
  3983  c247 adb81d             +	lda FI_INFO+8
  3984  c24a 29ff00             	and #$00ff
  3985  c24d c90d00             	cmp #$0d
  3986  c250 9004               	bcc +
  3987  c252 a94b00             	lda #$4b		; a directory or a volume
  3988  c255 60                 	rts
  3989  c256 a2601d             +	ldx #FI_ARG2
  3990  c259 a900a0             	lda #FI_IOBUF & $ffff
  3991  c25c 204ac4             	jsr fiopen
  3992  c25f 9001               	bcc +
  3993  c261 60                 	rts
  3994  c262 8548               +	sta fikref1
  3995  c264 a90200             	lda #2			; GET_EOF -> filen
  3996  c267 8d501c             	sta FI_PARM
  3997  c26a a548               	lda fikref1
  3998  c26c 8d511c             	sta FI_PARM+1
  3999                          	+MLI $d1

; ******** macro from mli816c.a
  3196                          .call
  3197  c26f 2200a51d            jsl CBL+core_mli
  3198  c273 d1                  !byte .call
  3199  c274 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4000  c277 b064               	bcs .c
  4001  c279 ad521c             	lda FI_PARM+2
  4002  c27c 853c               	sta filen
  4003  c27e ad541c             	lda FI_PARM+4
  4004  c281 29ff00             	and #$00ff
  4005  c284 853e               	sta filen+2
  4006  c286 209ec4             	jsr fiendchk		; where it goes: in memory,
  4007  c289 a95600             	lda #$56
  4008  c28c b04f               	bcs .c
  4009  c28e a53c               	lda filen
  4010  c290 053e               	ora filen+2
  4011  c292 f029               	beq .rd
  4012  c294 a54c               	lda fitop		; and clear of what's in use: fitop = the last byte. As
  4013  c296 d002               	bne +			; all the limits are on $100 boundaries, the page numbers
  4014  c298 c64e               	dec fitop+2		; (fiaddr+1, fitop+1) are compared
  4015  c29a c64c               +	dec fitop
  4016  c29c a539               	lda fiaddr+1		; [$1000, $2000)
  4017  c29e c92000             	cmp #$0020
  4018  c2a1 b007               	bcs +
  4019  c2a3 a54d               	lda fitop+1
  4020  c2a5 c91000             	cmp #$0010
  4021  c2a8 b00e               	bcs .bad
  4022  c2aa a539               +	lda fiaddr+1		; [$17A000, $17A400)
  4023  c2ac c9a417             	cmp #(FI_IOBUF + 1024) >> 8
  4024  c2af b00c               	bcs .rd
  4025  c2b1 a54d               	lda fitop+1
  4026  c2b3 c9a017             	cmp #FI_IOBUF >> 8
  4027  c2b6 9005               	bcc .rd
  4028  c2b8 a95600             .bad	lda #$56
  4029  c2bb 8020               	bra .c
  4030  c2bd 20b6c4             .rd	jsr fistart		; READ it, 32K at a time
  4031  c2c0 a554               -	lda firest
  4032  c2c2 0556               	ora firest+2
  4033  c2c4 f01e               	beq .done
  4034  c2c6 a648               	ldx fikref1
  4035  c2c8 20c7c4             	jsr fipiece
  4036                          	+MLI $ca

; ******** macro from mli816c.a
  3196                          .call
  3197  c2cb 2200a51d            jsl CBL+core_mli
  3198  c2cf ca                  !byte .call
  3199  c2d0 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4037  c2d3 b008               	bcs .c
  4038  c2d5 20ecc4             	jsr fiadvance
  4039  c2d8 d0e6               	bne -
  4040  c2da a94c00             	lda #$4c		; (nothing came: it's shorter than it was)
  4041  c2dd 48                 .c	pha			; close it, keep the error
  4042  c2de 206cc4             	jsr ficlose
  4043  c2e1 68                 	pla
  4044  c2e2 38                 	sec
  4045  c2e3 60                 .x	rts
  4046  c2e4 206cc4             .done	jsr ficlose
  4047  c2e7 60                 	rts
  4048                          
  4049                          	!zone ficopy
  4050                          ficopy				; CO: copy the file FI_ARG to FI_ARG2 (which mustn't be there:
  4051  c2e8 6448               	stz fikref1		; $47) with the same contents, types, access and dates. A
  4052  c2ea 644a               	stz fikref2		; directory can't be copied ($4B). If anything goes wrong once
  4053  c2ec a2001d             	ldx #FI_ARG		; the copy exists, it's closed and deleted again
  4054  c2ef 2035c4             	jsr figetinfo
  4055  c2f2 9001               	bcc +
  4056  c2f4 60                 	rts
  4057  c2f5 adb81d             +	lda FI_INFO+8
  4058  c2f8 29ff00             	and #$00ff
  4059  c2fb c90d00             	cmp #$0d
  4060  c2fe 9004               	bcc +
  4061  c300 a94b00             	lda #$4b		; a directory or a volume
  4062  c303 60                 	rts
  4063  c304 a90700             +	lda #7			; CREATE the copy: unlocked, the source's types and
  4064  c307 a2601d             	ldx #FI_ARG2		; creation date
  4065  c30a 201cc4             	jsr fiparm
  4066  c30d adb41d             	lda FI_INFO+4
  4067  c310 2900ff             	and #$ff00
  4068  c313 09c300             	ora #$00c3
  4069  c316 8d541c             	sta FI_PARM+4
  4070  c319 adb61d             	lda FI_INFO+6
  4071  c31c 8d561c             	sta FI_PARM+6
  4072  c31f a90100             	lda #$0001
  4073  c322 8d581c             	sta FI_PARM+8
  4074  c325 adbf1d             	lda FI_INFO+15
  4075  c328 8d591c             	sta FI_PARM+9
  4076  c32b adc11d             	lda FI_INFO+17
  4077  c32e 8d5b1c             	sta FI_PARM+11
  4078                          	+MLI $c0

; ******** macro from mli816c.a
  3196                          .call
  3197  c331 2200a51d            jsl CBL+core_mli
  3198  c335 c0                  !byte .call
  3199  c336 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4079  c339 9001               	bcc +			; (nothing made yet: there's nothing to undo)
  4080  c33b 60                 	rts
  4081  c33c a2001d             +	ldx #FI_ARG		; OPEN both
  4082  c33f a900a0             	lda #FI_IOBUF & $ffff
  4083  c342 204ac4             	jsr fiopen
  4084  c345 b04a               	bcs .undo
  4085  c347 8548               	sta fikref1
  4086  c349 a2601d             	ldx #FI_ARG2
  4087  c34c a900a4             	lda #FI_IOBUF2 & $ffff
  4088  c34f 204ac4             	jsr fiopen
  4089  c352 b03d               	bcs .undo
  4090  c354 854a               	sta fikref2
  4091  c356 a900a8             	lda #FI_KBUF & $ffff
  4092  c359 8550               	sta fiptr
  4093  c35b a91700             	lda #FI_KBUF >> 16
  4094  c35e 8552               	sta fiptr+2
  4095  c360 6456               	stz firest+2
  4096  c362 a90010             .rd	lda #FIBUFSZ		; READ a piece of the source,
  4097  c365 8554               	sta firest
  4098  c367 a648               	ldx fikref1
  4099  c369 20c7c4             	jsr fipiece
  4100                          	+MLI $ca

; ******** macro from mli816c.a
  3196                          .call
  3197  c36c 2200a51d            jsl CBL+core_mli
  3198  c370 ca                  !byte .call
  3199  c371 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4101  c374 9007               	bcc +
  4102  c376 c94c00             	cmp #$4c
  4103  c379 f019               	beq .done
  4104  c37b 8014               	bra .undo
  4105  c37d ad571c             +	lda FI_PARM+7		; and WRITE what came
  4106  c380 8554               	sta firest
  4107  c382 a64a               	ldx fikref2
  4108  c384 20c7c4             	jsr fipiece
  4109                          	+MLI $cb

; ******** macro from mli816c.a
  3196                          .call
  3197  c387 2200a51d            jsl CBL+core_mli
  3198  c38b cb                  !byte .call
  3199  c38c 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4110  c38f 90d1               	bcc .rd
  4111  c391 4c2dc2             .undo	jmp fiundo
  4112  c394 206cc4             .done	jsr ficlose
  4113  c397 b0f8               	bcs .undo
  4114  c399 a90700             	lda #7			; the source's access, types and modification date
  4115  c39c a2601d             	ldx #FI_ARG2
  4116  c39f 201cc4             	jsr fiparm
  4117  c3a2 adb41d             	lda FI_INFO+4
  4118  c3a5 8d541c             	sta FI_PARM+4
  4119  c3a8 adb61d             	lda FI_INFO+6
  4120  c3ab 8d561c             	sta FI_PARM+6
  4121  c3ae 9c581c             	stz FI_PARM+8
  4122  c3b1 9c591c             	stz FI_PARM+9
  4123  c3b4 adbb1d             	lda FI_INFO+11
  4124  c3b7 8d5b1c             	sta FI_PARM+11
  4125  c3ba adbd1d             	lda FI_INFO+13
  4126  c3bd 8d5d1c             	sta FI_PARM+13
  4127                          	+MLI $c3

; ******** macro from mli816c.a
  3196                          .call
  3197  c3c0 2200a51d            jsl CBL+core_mli
  3198  c3c4 c3                  !byte .call
  3199  c3c5 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4128  c3c8 b0c7               	bcs .undo
  4129  c3ca 60                 .x	rts
  4130                          
  4131                          	!zone fisettype
  4132                          fisettype			; T: the file FI_ARG2's type becomes fitype (its access, aux
  4133  c3cb a2601d             	ldx #FI_ARG2		; type and modification date kept). A directory or a volume:
  4134  c3ce 2035c4             	jsr figetinfo		; $4B
  4135  c3d1 b048               	bcs .x
  4136  c3d3 adb81d             	lda FI_INFO+8
  4137  c3d6 29ff00             	and #$00ff
  4138  c3d9 c90d00             	cmp #$0d
  4139  c3dc 9004               	bcc +
  4140  c3de a94b00             	lda #$4b
  4141  c3e1 60                 	rts
  4142  c3e2 a90700             +	lda #7
  4143  c3e5 a2601d             	ldx #FI_ARG2
  4144  c3e8 201cc4             	jsr fiparm
  4145  c3eb adb41d             	lda FI_INFO+4		; the access, the new type
  4146  c3ee 29ff00             	and #$00ff
  4147  c3f1 8528               	sta fit0
  4148  c3f3 a540               	lda fitype
  4149  c3f5 eb                 	xba
  4150  c3f6 0528               	ora fit0
  4151  c3f8 8d541c             	sta FI_PARM+4
  4152  c3fb adb61d             	lda FI_INFO+6
  4153  c3fe 8d561c             	sta FI_PARM+6
  4154  c401 9c581c             	stz FI_PARM+8
  4155  c404 9c591c             	stz FI_PARM+9
  4156  c407 adbb1d             	lda FI_INFO+11
  4157  c40a 8d5b1c             	sta FI_PARM+11
  4158  c40d adbd1d             	lda FI_INFO+13
  4159  c410 8d5d1c             	sta FI_PARM+13
  4160                          	+MLI $c3

; ******** macro from mli816c.a
  3196                          .call
  3197  c413 2200a51d            jsl CBL+core_mli
  3198  c417 c3                  !byte .call
  3199  c418 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4161  c41b 60                 .x	rts
  4162                          
  4163                          	!zone fihelpers
  4164                          fiparm				; FI_PARM: the parameter count A, the pathname X (bank 0)
  4165  c41c 8d501c             	sta FI_PARM		; (+4 is cleared)
  4166  c41f 8e511c             	stx FI_PARM+1
  4167  c422 9c531c             	stz FI_PARM+3
  4168  c425 60                 	rts
  4169                          
  4170                          fidestroy			; DESTROY the path X (bank 0): carry set, A = the error
  4171  c426 a90100             	lda #1
  4172  c429 201cc4             	jsr fiparm
  4173                          	+MLI $c1

; ******** macro from mli816c.a
  3196                          .call
  3197  c42c 2200a51d            jsl CBL+core_mli
  3198  c430 c1                  !byte .call
  3199  c431 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4174  c434 60                 	rts
  4175                          
  4176                          figetinfo			; GET_FILE_INFO of the path X (bank 0) into FI_INFO: carry set,
  4177  c435 a90a00             	lda #$0a		; A = the error
  4178  c438 8db01d             	sta FI_INFO
  4179  c43b 8eb11d             	stx FI_INFO+1
  4180  c43e 9cb31d             	stz FI_INFO+3
  4181  c441 2200a51d           	jsl CBL+core_mli
  4182  c445 c4                 	!byte $c4
  4183  c446 b01d00             	!24 FI_INFO
  4184  c449 60                 	rts
  4185                          
  4186                          fiopen				; OPEN the path X (bank 0) with the I/O buffer $17:A -> A = the
  4187  c44a 48                 	pha			; ref_num, or carry set and A = the error
  4188  c44b a90300             	lda #3
  4189  c44e 201cc4             	jsr fiparm
  4190  c451 68                 	pla
  4191  c452 8d541c             	sta FI_PARM+4
  4192  c455 a91700             	lda #FI_IOBUF >> 16
  4193  c458 8d561c             	sta FI_PARM+6
  4194                          	+MLI $c8

; ******** macro from mli816c.a
  3196                          .call
  3197  c45b 2200a51d            jsl CBL+core_mli
  3198  c45f c8                  !byte .call
  3199  c460 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4195  c463 b006               	bcs +
  4196  c465 ad571c             	lda FI_PARM+7
  4197  c468 29ff00             	and #$00ff
  4198  c46b 60                 +	rts
  4199                          
  4200                          ficlose				; CLOSE the files fikref2 and fikref1 (those open): carry set and
  4201  c46c 6458               	stz fikerr		; A = the first error
  4202  c46e a64a               	ldx fikref2
  4203  c470 644a               	stz fikref2
  4204  c472 2082c4             	jsr .one
  4205  c475 a648               	ldx fikref1
  4206  c477 6448               	stz fikref1
  4207  c479 2082c4             	jsr .one
  4208  c47c a558               	lda fikerr
  4209  c47e c90100             	cmp #1
  4210  c481 60                 	rts
  4211  c482 f019               .one	beq +			; (Z: X is 0)
  4212  c484 a90100             	lda #1
  4213  c487 8d501c             	sta FI_PARM
  4214  c48a 8e511c             	stx FI_PARM+1
  4215                          	+MLI $cc

; ******** macro from mli816c.a
  3196                          .call
  3197  c48d 2200a51d            jsl CBL+core_mli
  3198  c491 cc                  !byte .call
  3199  c492 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4216  c495 9006               	bcc +
  4217  c497 a658               	ldx fikerr
  4218  c499 d002               	bne +
  4219  c49b 8558               	sta fikerr
  4220  c49d 60                 +	rts
  4221                          
  4222                          fiendchk			; fitop = fiaddr + filen: carry set if it's past $200000
  4223  c49e a538               	lda fiaddr
  4224  c4a0 18                 	clc
  4225  c4a1 653c               	adc filen
  4226  c4a3 854c               	sta fitop
  4227  c4a5 a53a               	lda fiaddr+2
  4228  c4a7 653e               	adc filen+2
  4229  c4a9 854e               	sta fitop+2
  4230  c4ab c92000             	cmp #$0020
  4231  c4ae d005               	bne +
  4232  c4b0 a54c               	lda fitop
  4233  c4b2 c90100             	cmp #1
  4234  c4b5 60                 +	rts
  4235                          
  4236                          fistart				; fiptr = fiaddr, firest = filen
  4237  c4b6 a538               	lda fiaddr
  4238  c4b8 8550               	sta fiptr
  4239  c4ba a53a               	lda fiaddr+2
  4240  c4bc 8552               	sta fiptr+2
  4241  c4be a53c               	lda filen
  4242  c4c0 8554               	sta firest
  4243  c4c2 a53e               	lda filen+2
  4244  c4c4 8556               	sta firest+2
  4245  c4c6 60                 	rts
  4246                          
  4247                          fipiece				; FI_PARM for a READ or WRITE of the ref_num X: the next piece
  4248  c4c7 a90400             	lda #4			; (firest, up to 32K) at fiptr
  4249  c4ca 8d501c             	sta FI_PARM
  4250  c4cd 8e511c             	stx FI_PARM+1
  4251  c4d0 a550               	lda fiptr
  4252  c4d2 8d521c             	sta FI_PARM+2
  4253  c4d5 a552               	lda fiptr+2
  4254  c4d7 8d541c             	sta FI_PARM+4
  4255  c4da a556               	lda firest+2
  4256  c4dc d007               	bne +
  4257  c4de a554               	lda firest
  4258  c4e0 c90180             	cmp #$8001
  4259  c4e3 9003               	bcc ++
  4260  c4e5 a90080             +	lda #$8000
  4261  c4e8 8d551c             ++	sta FI_PARM+5
  4262  c4eb 60                 	rts
  4263                          
  4264                          fiadvance			; past the piece moved: fiptr += the trans_count, firest -= it;
  4265  c4ec a550               	lda fiptr		; A = the trans_count (Z if it's 0)
  4266  c4ee 18                 	clc
  4267  c4ef 6d571c             	adc FI_PARM+7
  4268  c4f2 8550               	sta fiptr
  4269  c4f4 a552               	lda fiptr+2
  4270  c4f6 690000             	adc #0
  4271  c4f9 8552               	sta fiptr+2
  4272  c4fb a554               	lda firest
  4273  c4fd 38                 	sec
  4274  c4fe ed571c             	sbc FI_PARM+7
  4275  c501 8554               	sta firest
  4276  c503 a556               	lda firest+2
  4277  c505 e90000             	sbc #0
  4278  c508 8556               	sta firest+2
  4279  c50a ad571c             	lda FI_PARM+7
  4280  c50d 60                 	rts
  4281                          
  4282                          ; ---------------------------------------------------------------- TYPE, HEXDUMP
  4283                          
  4284                          	!zone fishow
  4285                          fityshow			; TYPE path: show a file as text
  4286  c50e a90000             	lda #0
  4287  c511 8003               	bra +
  4288                          fihexcmd			; H path (HEXDUMP): show a file in hex
  4289  c513 a90100             	lda #1
  4290  c516 855a               +	sta fishex
  4291  c518 ad001d             	lda FI_ARG
  4292  c51b 29ff00             	and #$00ff
  4293  c51e d003               	bne +
  4294  c520 4c9cbe             	jmp fibad
  4295  c523 2029c5             +	jsr fishowfile
  4296  c526 4c96be             	jmp fidone
  4297                          
  4298                          fishowfile			; TYPE (fishex 0) or HEXDUMP (fishex 1) the file FI_ARG, a screen
  4299  c529 6448               	stz fikref1		; at a time ("-- press space to continue --": any other key
  4300  c52b 644a               	stz fikref2		; stops). TYPE shows it as text (bit 7 ignored; a return or a
  4301  c52d 645c               	stz firow		; line feed starts a new line, a return then a line feed is
  4302  c52f 645e               	stz ficol		; one; other control characters are dots); HEXDUMP as an
  4303  c531 6464               	stz filastcr		; offset, 16 bytes in hex and as text (8, no text, in 40
  4304  c533 6466               	stz fihn		; columns). Carry set and A = the error
  4305  c535 6468               	stz fioff
  4306  c537 646a               	stz fioff+2
  4307  c539 a95000             	lda #80
  4308  c53c 8562               	sta fiscrw
  4309  c53e a92100             	lda #33
  4310  c541 8560               	sta firows
  4311  c543 af20fc1b           	lda FI_VIDMODE
  4312  c547 29ff00             	and #$00ff
  4313  c54a c90800             	cmp #8
  4314  c54d d00a               	bne +
  4315  c54f a92800             	lda #40
  4316  c552 8562               	sta fiscrw
  4317  c554 a91000             	lda #16
  4318  c557 8560               	sta firows
  4319  c559 a2001d             +	ldx #FI_ARG
  4320  c55c a900a0             	lda #FI_IOBUF & $ffff
  4321  c55f 204ac4             	jsr fiopen
  4322  c562 9001               	bcc +
  4323  c564 60                 	rts
  4324  c565 8548               +	sta fikref1
  4325  c567 a900a8             .rd	lda #FI_KBUF & $ffff	; READ 512 bytes
  4326  c56a 8550               	sta fiptr
  4327  c56c a91700             	lda #FI_KBUF >> 16
  4328  c56f 8552               	sta fiptr+2
  4329  c571 a90002             	lda #512
  4330  c574 8554               	sta firest
  4331  c576 6456               	stz firest+2
  4332  c578 a648               	ldx fikref1
  4333  c57a 20c7c4             	jsr fipiece
  4334                          	+MLI $ca

; ******** macro from mli816c.a
  3196                          .call
  3197  c57d 2200a51d            jsl CBL+core_mli
  3198  c581 ca                  !byte .call
  3199  c582 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4335  c585 901b               	bcc .got
  4336  c587 c94c00             	cmp #$4c
  4337  c58a d05c               	bne .c
  4338  c58c a55a               	lda fishex		; the end: the last part line, or a new line
  4339  c58e f009               	beq +
  4340  c590 a566               	lda fihn
  4341  c592 f051               	beq .ok
  4342  c594 206cc6             	jsr fihexline
  4343  c597 804c               	bra .ok
  4344  c599 a55e               +	lda ficol
  4345  c59b f048               	beq .ok
  4346  c59d 2028c6             	jsr fipnl
  4347  c5a0 8043               	bra .ok
  4348  c5a2 ad571c             .got	lda FI_PARM+7
  4349  c5a5 857c               	sta ficnt
  4350  c5a7 647e               	stz fiidx
  4351  c5a9 a57e               .b	lda fiidx
  4352  c5ab c57c               	cmp ficnt
  4353  c5ad f0b8               	beq .rd
  4354  c5af aa                 	tax
  4355  c5b0 bf00a817           	lda+3 FI_KBUF,x
  4356  c5b4 29ff00             	and #$00ff
  4357  c5b7 e67e               	inc fiidx
  4358  c5b9 a65a               	ldx fishex
  4359  c5bb d007               	bne .hx
  4360  c5bd 20efc5             	jsr fitchar
  4361  c5c0 b023               	bcs .ok			; stopped
  4362  c5c2 80e5               	bra .b
  4363  c5c4 a666               .hx	ldx fihn
  4364                          	+A8

; ******** macro from mli816c.a
   159  c5c6 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4365  c5c8 956c               	sta fihl,x
  4366                          	+A16

; ******** macro from mli816c.a
   163  c5ca c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4367  c5cc e8                 	inx
  4368  c5cd 8666               	stx fihn
  4369  c5cf a91000             	lda #16
  4370  c5d2 a662               	ldx fiscrw
  4371  c5d4 e02800             	cpx #40
  4372  c5d7 d003               	bne +
  4373  c5d9 a90800             	lda #8
  4374  c5dc c566               +	cmp fihn
  4375  c5de d0c9               	bne .b
  4376  c5e0 206cc6             	jsr fihexline
  4377  c5e3 90c4               	bcc .b
  4378  c5e5 4c6cc4             .ok	jmp ficlose		; (its error, if any)
  4379  c5e8 48                 .c	pha			; close it, keep the error
  4380  c5e9 206cc4             	jsr ficlose
  4381  c5ec 68                 	pla
  4382  c5ed 38                 	sec
  4383  c5ee 60                 	rts
  4384                          
  4385                          	!zone fitchar
  4386                          fitchar				; TYPE: show the byte A. Carry set if the reader stopped it
  4387  c5ef 297f00             	and #$007f
  4388  c5f2 c90d00             	cmp #$0d
  4389  c5f5 d004               	bne +
  4390  c5f7 8564               	sta filastcr
  4391  c5f9 802d               	bra fipnl
  4392  c5fb c90a00             +	cmp #$0a
  4393  c5fe d008               	bne .c
  4394  c600 a564               	lda filastcr
  4395  c602 f024               	beq fipnl
  4396  c604 6464               	stz filastcr		; (a return, then a line feed)
  4397  c606 18                 	clc
  4398  c607 60                 	rts
  4399  c608 6464               .c	stz filastcr
  4400  c60a c92000             	cmp #' '
  4401  c60d 9005               	bcc .dot
  4402  c60f c97f00             	cmp #$7f
  4403  c612 d003               	bne +
  4404  c614 a92e00             .dot	lda #'.'
  4405  c617 20e0ca             +	jsr fiputc
  4406  c61a e65e               	inc ficol
  4407  c61c a55e               	lda ficol
  4408  c61e c562               	cmp fiscrw
  4409  c620 9004               	bcc .ok
  4410  c622 645e               	stz ficol		; the screen wrapped the line
  4411  c624 8007               	bra fiprow
  4412  c626 18                 .ok	clc
  4413  c627 60                 	rts
  4414                          
  4415                          	!zone fipnl
  4416                          fipnl				; a new line, counted (and a pause when the screen is full).
  4417  c628 20edca             	jsr ficr		; Carry set if the reader stops
  4418  c62b 645e               	stz ficol
  4419                          fiprow				; one more row on the screen: at a full screen, "-- press space
  4420  c62d e65c               	inc firow		; to continue --" and a key: space goes on (carry clear),
  4421  c62f a55c               	lda firow		; anything else stops (carry set)
  4422  c631 c560               	cmp firows
  4423  c633 9035               	bcc .ok
  4424  c635 645c               	stz firow
  4425                          	+PUTS fimore

; ******** macro from mli816c.a
  3201                          .s
  3202  c637 a9d8ce              lda #.s
  3203  c63a 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4426  c63d 20e6c6             	jsr figetkey
  4427  c640 48                 	pha
  4428  c641 a20000             	ldx #0			; rub the prompt out
  4429  c644 bfd8ce1d           -	lda+3 CBL+fimore,x
  4430  c648 29ff00             	and #$00ff
  4431  c64b f015               	beq +
  4432  c64d a90800             	lda #$08
  4433  c650 20e0ca             	jsr fiputc
  4434  c653 a92000             	lda #' '
  4435  c656 20e0ca             	jsr fiputc
  4436  c659 a90800             	lda #$08
  4437  c65c 20e0ca             	jsr fiputc
  4438  c65f e8                 	inx
  4439  c660 80e2               	bra -
  4440  c662 68                 +	pla
  4441  c663 c92000             	cmp #' '
  4442  c666 f002               	beq .ok
  4443  c668 38                 	sec
  4444  c669 60                 	rts
  4445  c66a 18                 .ok	clc
  4446  c66b 60                 	rts
  4447                          
  4448                          	!zone fihexline
  4449                          fihexline			; HEXDUMP: the fihn bytes in fihl: "oooooo- hh hh ...  - text"
  4450  c66c a26800             	ldx #fioff		; and a counted new line; the offset moves on. Carry set if
  4451  c66f 2084c1             	jsr fihex24		; the reader stopped it
  4452                          	+PUTS fidash+1

; ******** macro from mli816c.a
  3201                          .s
  3202  c672 a9f7ce              lda #.s
  3203  c675 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4453  c678 a91000             	lda #16			; the bytes on a line
  4454  c67b a662               	ldx fiscrw
  4455  c67d e02800             	cpx #40
  4456  c680 d003               	bne +
  4457  c682 a90800             	lda #8
  4458  c685 852a               +	sta fit1
  4459  c687 a20000             	ldx #0
  4460  c68a e466               .l	cpx fihn
  4461  c68c b007               	bcs .pad
  4462  c68e b56c               	lda fihl,x
  4463  c690 201bcb             	jsr fihex8
  4464  c693 8009               	bra .sp
  4465  c695 a92000             .pad	lda #' '		; (past the end of the file)
  4466  c698 20e0ca             	jsr fiputc
  4467  c69b 20e0ca             	jsr fiputc
  4468  c69e a92000             .sp	lda #' '
  4469  c6a1 20e0ca             	jsr fiputc
  4470  c6a4 e8                 	inx
  4471  c6a5 e42a               	cpx fit1
  4472  c6a7 d0e1               	bne .l
  4473  c6a9 e00800             	cpx #8			; 40 columns: no text
  4474  c6ac f025               	beq .e
  4475                          	+PUTS fidash

; ******** macro from mli816c.a
  3201                          .s
  3202  c6ae a9f6ce              lda #.s
  3203  c6b1 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4476  c6b4 a20000             	ldx #0
  4477  c6b7 e466               .t	cpx fihn
  4478  c6b9 b018               	bcs .e
  4479  c6bb b56c               	lda fihl,x
  4480  c6bd 29ff00             	and #$00ff
  4481  c6c0 c92000             	cmp #' '
  4482  c6c3 9005               	bcc .dot
  4483  c6c5 c97f00             	cmp #$7f
  4484  c6c8 9003               	bcc +
  4485  c6ca a92e00             .dot	lda #'.'
  4486  c6cd 20e0ca             +	jsr fiputc
  4487  c6d0 e8                 	inx
  4488  c6d1 80e4               	bra .t
  4489  c6d3 a566               .e	lda fihn
  4490  c6d5 18                 	clc
  4491  c6d6 6568               	adc fioff
  4492  c6d8 8568               	sta fioff
  4493  c6da a56a               	lda fioff+2
  4494  c6dc 690000             	adc #0
  4495  c6df 856a               	sta fioff+2
  4496  c6e1 6466               	stz fihn
  4497  c6e3 4c28c6             	jmp fipnl
  4498                          
  4499                          figetkey			; wait for a key -> A
  4500                          	+A8

; ******** macro from mli816c.a
   159  c6e6 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4501  c6e8 af00fc1b           -	lda FI_KEYQ_SIZE
  4502  c6ec f0fa               	beq -
  4503  c6ee af01fc1b           	lda FI_KEYQ_WAITING
  4504  c6f2 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  4505                          	+A16

; ******** macro from mli816c.a
   163  c6f6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4506  c6f8 29ff00             	and #$00ff
  4507  c6fb 60                 	rts
  4508                          
  4509                          ; ---------------------------------------------------------------- CATALOG
  4510                          
  4511                          	!zone ficatalog
  4512                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
  4513  c6fc 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
  4514  c6fd 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
  4515  c6fe c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  4516  c700 da                 	phx
  4517  c701 5a                 	phy
  4518  c702 0b                 	phd
  4519  c703 8b                 	phb
  4520  c704 a8                 	tay
  4521  c705 a90012             	lda #FIDP
  4522  c708 5b                 	tcd
  4523  c709 f40000             	pea $0000
  4524  c70c ab                 	plb
  4525  c70d ab                 	plb
  4526  c70e 8416               	sty ficpath
  4527  c710 8a                 	txa
  4528  c711 29ff00             	and #$00ff
  4529  c714 8518               	sta ficpath+2
  4530  c716 203dc7             	jsr fidocat
  4531  c719 29ff00             	and #$00ff
  4532  c71c 851a               	sta fierr
  4533                          	+A8			;

; ******** macro from mli816c.a
   159  c71e e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4533                           1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
  4534  c720 a309               	lda 9,s
  4535  c722 297c               	and #$7c
  4536  c724 a61a               	ldx fierr
  4537  c726 d004               	bne +
  4538  c728 0902               	ora #$02
  4539  c72a 8002               	bra ++
  4540  c72c 0901               +	ora #$01
  4541  c72e 8309               ++	sta 9,s
  4542                          	+A16

; ******** macro from mli816c.a
   163  c730 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4543  c732 ab                 	plb
  4544  c733 2b                 	pld
  4545  c734 7a                 	ply
  4546  c735 fa                 	plx
  4547  c736 28                 	plp
  4548  c737 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
  4549  c73b 28                 	plp
  4550  c73c 6b                 	rtl
  4551                          
  4552                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
  4553                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
  4554                          	!zone fidocat
  4555                          fidocat
  4556  c73d 6424               	stz fishort
  4557  c73f af20fc1b           	lda FI_VIDMODE
  4558  c743 29ff00             	and #$00ff
  4559  c746 c90800             	cmp #$0008
  4560  c749 d002               	bne +
  4561  c74b e624               	inc fishort
  4562  c74d a9701c             +	lda #FI_SAVEPFX
  4563  c750 2090bd             	jsr figetpfx
  4564  c753 a516               	lda ficpath
  4565  c755 0518               	ora ficpath+2
  4566  c757 d019               	bne .path
  4567  c759 a24000             	ldx #64			; the prefix
  4568  c75c bd701c             -	lda FI_SAVEPFX,x
  4569  c75f 9db41c             	sta FI_FULL,x
  4570  c762 ca                 	dex
  4571  c763 ca                 	dex
  4572  c764 10f6               	bpl -
  4573  c766 adb41c             	lda FI_FULL
  4574  c769 29ff00             	and #$00ff
  4575  c76c d035               	bne .go
  4576  c76e a94000             	lda #$40		; (no prefix)
  4577  c771 60                 	rts
  4578  c772 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
  4579  c774 8d511c             	sta FI_PARM+1		; the old one back
  4580  c777 a518               	lda ficpath+2
  4581  c779 8d531c             	sta FI_PARM+3
  4582                          	+A8

; ******** macro from mli816c.a
   159  c77c e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4583  c77e a901               	lda #1
  4584  c780 8d501c             	sta FI_PARM
  4585                          	+A16

; ******** macro from mli816c.a
   163  c783 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4586                          	+MLI $c6

; ******** macro from mli816c.a
  3196                          .call
  3197  c785 2200a51d            jsl CBL+core_mli
  3198  c789 c6                  !byte .call
  3199  c78a 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4587  c78d 9001               	bcc +
  4588  c78f 60                 	rts
  4589  c790 a9b41c             +	lda #FI_FULL
  4590  c793 2090bd             	jsr figetpfx
  4591  c796 a24000             	ldx #64			; the prefix back as it was: copied straight into the
  4592  c799 bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
  4593  c79c 9d001a             	sta FI_MLIPFX,x
  4594  c79f ca                 	dex
  4595  c7a0 ca                 	dex
  4596  c7a1 10f6               	bpl -
  4597  c7a3 adb41c             .go	lda FI_FULL		; the path, without its final /
  4598  c7a6 29ff00             	and #$00ff
  4599  c7a9 3a                 	dec
  4600  c7aa 8528               	sta fit0
  4601  c7ac a20000             	ldx #0
  4602  c7af e428               -	cpx fit0
  4603  c7b1 f009               	beq +
  4604  c7b3 bdb51c             	lda FI_FULL+1,x
  4605  c7b6 20e0ca             	jsr fiputc
  4606  c7b9 e8                 	inx
  4607  c7ba 80f3               	bra -
  4608  c7bc 20edca             +	jsr ficr
  4609  c7bf 20edca             	jsr ficr
  4610  c7c2 a933cf             	lda #fihdr80
  4611  c7c5 a624               	ldx fishort
  4612  c7c7 f003               	beq +
  4613  c7c9 a985cf             	lda #fihdr40
  4614  c7cc 2003cb             +	jsr fiputs
  4615  c7cf 20edca             	jsr ficr
  4616  c7d2 a9b41c             	lda #FI_FULL		; OPEN
  4617  c7d5 8d511c             	sta FI_PARM+1
  4618  c7d8 9c531c             	stz FI_PARM+3
  4619  c7db a900a0             	lda #FI_IOBUF & $ffff
  4620  c7de 8d541c             	sta FI_PARM+4
  4621  c7e1 a91700             	lda #FI_IOBUF >> 16
  4622  c7e4 8d561c             	sta FI_PARM+6
  4623                          	+A8

; ******** macro from mli816c.a
   159  c7e7 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4624  c7e9 a903               	lda #3
  4625  c7eb 8d501c             	sta FI_PARM
  4626                          	+A16

; ******** macro from mli816c.a
   163  c7ee c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4627                          	+MLI $c8

; ******** macro from mli816c.a
  3196                          .call
  3197  c7f0 2200a51d            jsl CBL+core_mli
  3198  c7f4 c8                  !byte .call
  3199  c7f5 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4628  c7f8 9001               	bcc +
  4629  c7fa 60                 	rts
  4630  c7fb ad571c             +	lda FI_PARM+7
  4631  c7fe 29ff00             	and #$00ff
  4632  c801 8526               	sta firef
  4633  c803 a90100             	lda #1
  4634  c806 851c               	sta fifirst
  4635  c808 a9001e             .rd	lda #FI_DIRBLK		; READ a block
  4636  c80b 8d521c             	sta FI_PARM+2
  4637  c80e 9c541c             	stz FI_PARM+4
  4638  c811 a90002             	lda #512
  4639  c814 8d551c             	sta FI_PARM+5
  4640                          	+A8

; ******** macro from mli816c.a
   159  c817 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4641  c819 a904               	lda #4
  4642  c81b 8d501c             	sta FI_PARM
  4643  c81e a526               	lda firef
  4644  c820 8d511c             	sta FI_PARM+1
  4645                          	+A16

; ******** macro from mli816c.a
   163  c823 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4646                          	+MLI $ca

; ******** macro from mli816c.a
  3196                          .call
  3197  c825 2200a51d            jsl CBL+core_mli
  3198  c829 ca                  !byte .call
  3199  c82a 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4647  c82d 900b               	bcc +
  4648  c82f c94c00             	cmp #$4c		; the end; any other error is returned
  4649  c832 f042               	beq .end
  4650  c834 48                 	pha
  4651  c835 2016c9             	jsr .close
  4652  c838 68                 	pla
  4653  c839 60                 	rts
  4654  c83a ad571c             +	lda FI_PARM+7
  4655  c83d c90002             	cmp #512
  4656  c840 d034               	bne .end
  4657  c842 a90100             	lda #1
  4658  c845 8520               	sta fie
  4659  c847 a9041e             	lda #FI_DIRBLK+4
  4660  c84a 851e               	sta fient
  4661  c84c a51c               	lda fifirst
  4662  c84e f007               	beq .e
  4663  c850 e620               	inc fie
  4664  c852 a92b1e             	lda #FI_DIRBLK+4+39
  4665  c855 851e               	sta fient
  4666  c857 b21e               .e	lda (fient)
  4667  c859 29f000             	and #$00f0
  4668  c85c f003               	beq +
  4669  c85e 202dc9             	jsr ficatent
  4670  c861 a51e               +	lda fient
  4671  c863 18                 	clc
  4672  c864 692700             	adc #39
  4673  c867 851e               	sta fient
  4674  c869 e620               	inc fie
  4675  c86b a520               	lda fie
  4676  c86d c90e00             	cmp #14
  4677  c870 d0e5               	bne .e
  4678  c872 641c               	stz fifirst
  4679  c874 8092               	bra .rd
  4680  c876 2016c9             .end	jsr .close
  4681                          	+A8			;

; ******** macro from mli816c.a
   159  c879 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4681                           the volume: "/" and the first name of the path
  4682  c87b a20100             	ldx #1
  4683  c87e bdb41c             -	lda FI_FULL,x
  4684  c881 9d481d             	sta FI_VOLP,x
  4685  c884 e8                 	inx
  4686  c885 e01100             	cpx #17
  4687  c888 f007               	beq +
  4688  c88a bdb41c             	lda FI_FULL,x
  4689  c88d c92f               	cmp #'/'
  4690  c88f d0ed               	bne -
  4691  c891 ca                 +	dex
  4692  c892 8a                 	txa
  4693  c893 8d481d             	sta FI_VOLP
  4694                          	+A16

; ******** macro from mli816c.a
   163  c896 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4695  c898 a9481d             	lda #FI_VOLP		; GET_FILE_INFO
  4696  c89b 8d511c             	sta FI_PARM+1
  4697  c89e 9c531c             	stz FI_PARM+3
  4698                          	+A8

; ******** macro from mli816c.a
   159  c8a1 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4699  c8a3 a90a               	lda #$0a
  4700  c8a5 8d501c             	sta FI_PARM
  4701                          	+A16

; ******** macro from mli816c.a
   163  c8a8 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4702                          	+MLI $c4

; ******** macro from mli816c.a
  3196                          .call
  3197  c8aa 2200a51d            jsl CBL+core_mli
  3198  c8ae c4                  !byte .call
  3199  c8af 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4703  c8b2 9001               	bcc +
  4704  c8b4 60                 	rts
  4705  c8b5 20edca             +	jsr ficr
  4706  c8b8 a524               	lda fishort
  4707  c8ba d01d               	bne .short
  4708                          	+PUTS fifree80

; ******** macro from mli816c.a
  3201                          .s
  3202  c8bc a9accf              lda #.s
  3203  c8bf 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4709  c8c2 20fbc8             	jsr .free
  4710                          	+PUTS fiused80

; ******** macro from mli816c.a
  3201                          .s
  3202  c8c5 a9b9cf              lda #.s
  3203  c8c8 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4711  c8cb 2004c9             	jsr .used
  4712                          	+PUTS fitotal80

; ******** macro from mli816c.a
  3201                          .s
  3202  c8ce a9cbcf              lda #.s
  3203  c8d1 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4713  c8d4 2009c9             	jsr .total
  4714  c8d7 801b               	bra .done
  4715                          .short	+PUTS fifree40

; ******** macro from mli816c.a
  3201                          .s
  3202  c8d9 a9decf              lda #.s
  3203  c8dc 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4716  c8df 20fbc8             	jsr .free
  4717                          	+PUTS fiused40

; ******** macro from mli816c.a
  3201                          .s
  3202  c8e2 a9e4cf              lda #.s
  3203  c8e5 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4718  c8e8 2004c9             	jsr .used
  4719                          	+PUTS fitotal40

; ******** macro from mli816c.a
  3201                          .s
  3202  c8eb a9ebcf              lda #.s
  3203  c8ee 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4720  c8f1 2009c9             	jsr .total
  4721  c8f4 20edca             .done	jsr ficr
  4722  c8f7 a90000             	lda #0
  4723  c8fa 60                 	rts
  4724  c8fb ad561c             .free	lda FI_PARM+6		; total - used
  4725  c8fe 38                 	sec
  4726  c8ff ed591c             	sbc FI_PARM+9
  4727  c902 8008               	bra .n5
  4728  c904 ad591c             .used	lda FI_PARM+9
  4729  c907 8003               	bra .n5
  4730  c909 ad561c             .total	lda FI_PARM+6
  4731  c90c 8504               .n5	sta finum
  4732  c90e 6406               	stz finum+2
  4733  c910 a90500             	lda #5
  4734  c913 4c54cb             	jmp fiputdec
  4735                          .close	+A8			;

; ******** macro from mli816c.a
   159  c916 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4735                           CLOSE
  4736  c918 a901               	lda #1
  4737  c91a 8d501c             	sta FI_PARM
  4738  c91d a526               	lda firef
  4739  c91f 8d511c             	sta FI_PARM+1
  4740                          	+A16

; ******** macro from mli816c.a
   163  c922 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4741                          	+MLI $cc

; ******** macro from mli816c.a
  3196                          .call
  3197  c924 2200a51d            jsl CBL+core_mli
  3198  c928 cc                  !byte .call
  3199  c929 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4742  c92c 60                 	rts
  4743                          
  4744                          	!zone ficatent
  4745                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
  4746  c92d a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
  4747  c930 b11e               	lda (fient),y
  4748  c932 290200             	and #$0002
  4749  c935 f003               	beq +
  4750  c937 a9f6ff             	lda #' '-'*'
  4751  c93a 18                 +	clc
  4752  c93b 692a00             	adc #'*'
  4753  c93e 20e0ca             	jsr fiputc
  4754  c941 b21e               	lda (fient)		; the name
  4755  c943 290f00             	and #$000f
  4756  c946 8528               	sta fit0
  4757  c948 a00100             	ldy #1
  4758  c94b b11e               -	lda (fient),y
  4759  c94d 20e0ca             	jsr fiputc
  4760  c950 c428               	cpy fit0
  4761  c952 c8                 	iny
  4762  c953 90f6               	bcc -
  4763  c955 a91000             	lda #16
  4764  c958 38                 	sec
  4765  c959 e528               	sbc fit0
  4766  c95b aa                 	tax
  4767  c95c 20f2ca             	jsr fispaces
  4768  c95f a01000             	ldy #$10		; the type
  4769  c962 b11e               	lda (fient),y
  4770  c964 29ff00             	and #$00ff
  4771  c967 8522               	sta fiet
  4772  c969 2003ca             	jsr fitypename
  4773  c96c a92000             	lda #' '
  4774  c96f 20e0ca             	jsr fiputc
  4775  c972 a01300             	ldy #$13		; blocks
  4776  c975 b11e               	lda (fient),y
  4777  c977 8504               	sta finum
  4778  c979 6406               	stz finum+2
  4779  c97b a90600             	lda #6
  4780  c97e 2054cb             	jsr fiputdec
  4781  c981 a524               	lda fishort
  4782  c983 f00f               	beq +
  4783  c985 a92000             	lda #' '
  4784  c988 20e0ca             	jsr fiputc
  4785  c98b a02100             	ldy #$21
  4786  c98e 2037ca             	jsr fidatetext
  4787  c991 4cedca             	jmp ficr
  4788  c994 a20200             +	ldx #2
  4789  c997 20f2ca             	jsr fispaces
  4790  c99a a02100             	ldy #$21		; modified
  4791  c99d 2037ca             	jsr fidatetext
  4792  c9a0 a20200             	ldx #2
  4793  c9a3 20f2ca             	jsr fispaces
  4794  c9a6 a01800             	ldy #$18		; created
  4795  c9a9 2037ca             	jsr fidatetext
  4796  c9ac a92000             	lda #' '
  4797  c9af 20e0ca             	jsr fiputc
  4798  c9b2 a01500             	ldy #$15		; the end of file
  4799  c9b5 b11e               	lda (fient),y
  4800  c9b7 8504               	sta finum
  4801  c9b9 c8                 	iny
  4802  c9ba c8                 	iny
  4803  c9bb b11e               	lda (fient),y
  4804  c9bd 29ff00             	and #$00ff
  4805  c9c0 8506               	sta finum+2
  4806  c9c2 a90800             	lda #8
  4807  c9c5 2054cb             	jsr fiputdec
  4808  c9c8 a01f00             	ldy #$1f
  4809  c9cb b11e               	lda (fient),y
  4810  c9cd 8528               	sta fit0
  4811  c9cf a522               	lda fiet
  4812  c9d1 c90400             	cmp #$04
  4813  c9d4 d014               	bne +
  4814                          	+PUTS fircol

; ******** macro from mli816c.a
  3201                          .s
  3202  c9d6 a9f3cf              lda #.s
  3203  c9d9 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4815  c9dc a528               	lda fit0
  4816  c9de 8504               	sta finum
  4817  c9e0 6406               	stz finum+2
  4818  c9e2 a90500             	lda #5
  4819  c9e5 2054cb             	jsr fiputdec
  4820  c9e8 8016               	bra .nl
  4821  c9ea c90600             +	cmp #$06
  4822  c9ed d011               	bne .nl
  4823                          	+PUTS fiacol

; ******** macro from mli816c.a
  3201                          .s
  3202  c9ef a9f8cf              lda #.s
  3203  c9f2 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4824  c9f5 a528               	lda fit0
  4825  c9f7 eb                 	xba
  4826  c9f8 201bcb             	jsr fihex8
  4827  c9fb a528               	lda fit0
  4828  c9fd 201bcb             	jsr fihex8
  4829  ca00 4cedca             .nl	jmp ficr
  4830                          
  4831                          	!zone fitypename
  4832                          fitypename			; the type fiet: its 3 letter name, or $hh
  4833  ca03 a20000             	ldx #0
  4834  ca06 bf2cd01d           .l	lda+3 CBL+fitypes,x
  4835  ca0a 29ff00             	and #$00ff
  4836  ca0d c522               	cmp fiet
  4837  ca0f f014               	beq .found
  4838  ca11 e8                 	inx
  4839  ca12 e8                 	inx
  4840  ca13 e8                 	inx
  4841  ca14 e8                 	inx
  4842  ca15 e03800             	cpx #14*4
  4843  ca18 d0ec               	bne .l
  4844  ca1a a92400             	lda #'$'
  4845  ca1d 20e0ca             	jsr fiputc
  4846  ca20 a522               	lda fiet
  4847  ca22 4c1bcb             	jmp fihex8
  4848  ca25 a90300             .found	lda #3
  4849  ca28 852a               	sta fit1
  4850  ca2a e8                 -	inx
  4851  ca2b bf2cd01d           	lda+3 CBL+fitypes,x
  4852  ca2f 20e0ca             	jsr fiputc
  4853  ca32 c62a               	dec fit1
  4854  ca34 d0f4               	bne -
  4855  ca36 60                 	rts
  4856                          
  4857                          	!zone fidatetext
  4858                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
  4859  ca37 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
  4860  ca39 852e               	sta fidate
  4861  ca3b c8                 	iny
  4862  ca3c c8                 	iny
  4863  ca3d b11e               	lda (fient),y
  4864  ca3f 8530               	sta fitime
  4865  ca41 a52e               	lda fidate
  4866  ca43 d003               	bne +
  4867  ca45 4ccfca             .none0	jmp .none
  4868  ca48 4a                 +	lsr
  4869  ca49 4a                 	lsr
  4870  ca4a 4a                 	lsr
  4871  ca4b 4a                 	lsr
  4872  ca4c 4a                 	lsr
  4873  ca4d 290f00             	and #$000f
  4874  ca50 f0f3               	beq .none0
  4875  ca52 c90d00             	cmp #13
  4876  ca55 b0ee               	bcs .none0
  4877  ca57 852a               	sta fit1		; month
  4878  ca59 a52e               	lda fidate
  4879  ca5b 291f00             	and #$001f
  4880  ca5e 2035cb             	jsr fidec2
  4881  ca61 a92d00             	lda #'-'
  4882  ca64 20e0ca             	jsr fiputc
  4883  ca67 a52a               	lda fit1		; the month's name
  4884  ca69 3a                 	dec
  4885  ca6a 852c               	sta fit2
  4886  ca6c 0a                 	asl
  4887  ca6d 652c               	adc fit2
  4888  ca6f aa                 	tax
  4889  ca70 a90300             	lda #3
  4890  ca73 852c               	sta fit2
  4891  ca75 bf08d01d           -	lda+3 CBL+fimonths,x
  4892  ca79 20e0ca             	jsr fiputc
  4893  ca7c e8                 	inx
  4894  ca7d c62c               	dec fit2
  4895  ca7f d0f4               	bne -
  4896  ca81 a92d00             	lda #'-'
  4897  ca84 20e0ca             	jsr fiputc
  4898  ca87 a52e               	lda fidate
  4899  ca89 eb                 	xba
  4900  ca8a 4a                 	lsr
  4901  ca8b 297f00             	and #$007f
  4902  ca8e c96400             	cmp #100
  4903  ca91 9003               	bcc +
  4904  ca93 e96400             	sbc #100
  4905  ca96 2035cb             +	jsr fidec2
  4906  ca99 a524               	lda fishort
  4907  ca9b f001               	beq +
  4908  ca9d 60                 	rts
  4909  ca9e a92000             +	lda #' '
  4910  caa1 20e0ca             	jsr fiputc
  4911  caa4 a530               	lda fitime
  4912  caa6 eb                 	xba
  4913  caa7 29ff00             	and #$00ff
  4914  caaa c91800             -	cmp #24
  4915  caad 9005               	bcc +
  4916  caaf e91800             	sbc #24
  4917  cab2 80f6               	bra -
  4918  cab4 2035cb             +	jsr fidec2
  4919  cab7 a93a00             	lda #':'
  4920  caba 20e0ca             	jsr fiputc
  4921  cabd a530               	lda fitime
  4922  cabf 29ff00             	and #$00ff
  4923  cac2 c93c00             -	cmp #60
  4924  cac5 9005               	bcc +
  4925  cac7 e93c00             	sbc #60
  4926  caca 80f6               	bra -
  4927  cacc 4c35cb             +	jmp fidec2
  4928                          .none	+PUTS finodate

; ******** macro from mli816c.a
  3201                          .s
  3202  cacf a9fecf              lda #.s
  3203  cad2 2003cb              jsr fiputs

; ******** Source: mli816c.a
  4929  cad5 a524               	lda fishort
  4930  cad7 d006               	bne +
  4931  cad9 a20600             	ldx #6
  4932  cadc 4cf2ca             	jmp fispaces
  4933  cadf 60                 +	rts
  4934                          
  4935                          ; ---------------------------------------------------------------- output
  4936                          
  4937                          	!zone fiputc
  4938                          fiputc				; print A's low byte (A 8 or 16 bits)
  4939  cae0 08                 	php
  4940                          	+A8

; ******** macro from mli816c.a
   159  cae1 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4941  cae3 8f12fc1b           	sta FI_CHAROUT
  4942  cae7 8f13fc1b           	sta FI_REGISTER
  4943  caeb 28                 	plp
  4944  caec 60                 	rts
  4945                          	!al
  4946                          
  4947  caed a90d00             ficr	lda #$0d
  4948  caf0 80ee               	bra fiputc
  4949                          
  4950                          fispaces			; X spaces (none if X is 0 or negative)
  4951  caf2 e00000             	cpx #0
  4952  caf5 f00b               	beq +
  4953  caf7 3009               	bmi +
  4954  caf9 a92000             	lda #' '
  4955  cafc 20e0ca             	jsr fiputc
  4956  caff ca                 	dex
  4957  cb00 80f0               	bra fispaces
  4958  cb02 60                 +	rts
  4959                          
  4960                          fiputs				; print the string at A (this bank, 0 ended)
  4961  cb03 8500               	sta fisp
  4962  cb05 a91d00             	lda #CBL >> 16
  4963  cb08 8502               	sta fisp+2
  4964  cb0a a00000             	ldy #0
  4965  cb0d b700               -	lda [fisp],y
  4966  cb0f 29ff00             	and #$00ff
  4967  cb12 f006               	beq +
  4968  cb14 20e0ca             	jsr fiputc
  4969  cb17 c8                 	iny
  4970  cb18 80f3               	bra -
  4971  cb1a 60                 +	rts
  4972                          
  4973                          fihex8				; A's low byte in hex
  4974  cb1b 48                 	pha
  4975  cb1c 4a                 	lsr
  4976  cb1d 4a                 	lsr
  4977  cb1e 4a                 	lsr
  4978  cb1f 4a                 	lsr
  4979  cb20 2024cb             	jsr fihexdig
  4980  cb23 68                 	pla
  4981                          fihexdig			; the hex digit for A's low 4 bits
  4982  cb24 290f00             	and #$000f
  4983  cb27 c90a00             	cmp #10
  4984  cb2a 9003               	bcc +
  4985  cb2c 690600             	adc #6
  4986  cb2f 693000             +	adc #'0'
  4987  cb32 4ce0ca             	jmp fiputc
  4988                          
  4989                          fidec2				; A (0-99) as two digits
  4990  cb35 a20000             	ldx #0
  4991  cb38 c90a00             -	cmp #10
  4992  cb3b 9006               	bcc +
  4993  cb3d e90a00             	sbc #10
  4994  cb40 e8                 	inx
  4995  cb41 80f5               	bra -
  4996  cb43 48                 +	pha
  4997  cb44 8a                 	txa
  4998  cb45 18                 	clc
  4999  cb46 693000             	adc #'0'
  5000  cb49 20e0ca             	jsr fiputc
  5001  cb4c 68                 	pla
  5002  cb4d 18                 	clc
  5003  cb4e 693000             	adc #'0'
  5004  cb51 4ce0ca             	jmp fiputc
  5005                          
  5006                          	!zone fiputdec
  5007                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
  5008  cb54 8514               	sta fiwidth
  5009  cb56 a20000             	ldx #0
  5010  cb59 2085cb             -	jsr fidiv10
  5011  cb5c 9508               	sta fidigs,x
  5012  cb5e e8                 	inx
  5013  cb5f a504               	lda finum
  5014  cb61 0506               	ora finum+2
  5015  cb63 d0f4               	bne -
  5016  cb65 862c               	stx fit2
  5017  cb67 a514               	lda fiwidth
  5018  cb69 38                 	sec
  5019  cb6a e52c               	sbc fit2
  5020  cb6c aa                 	tax
  5021  cb6d 20f2ca             	jsr fispaces
  5022  cb70 a62c               	ldx fit2
  5023  cb72 ca                 -	dex
  5024  cb73 b508               	lda fidigs,x
  5025  cb75 29ff00             	and #$00ff
  5026  cb78 18                 	clc
  5027  cb79 693000             	adc #'0'
  5028  cb7c 20e0ca             	jsr fiputc
  5029  cb7f e00000             	cpx #0
  5030  cb82 d0ee               	bne -
  5031  cb84 60                 	rts
  5032                          
  5033                          fidiv10				; finum /= 10, A = the remainder
  5034  cb85 a90000             	lda #0
  5035  cb88 a02000             	ldy #32
  5036  cb8b 0604               -	asl finum
  5037  cb8d 2606               	rol finum+2
  5038  cb8f 2a                 	rol
  5039  cb90 c90a00             	cmp #10
  5040  cb93 9005               	bcc +
  5041  cb95 e90a00             	sbc #10
  5042  cb98 e604               	inc finum
  5043  cb9a 88                 +	dey
  5044  cb9b d0ee               	bne -
  5045  cb9d 60                 	rts
  5046                          
  5047                          ; ---------------------------------------------------------------- input
  5048                          
  5049                          	!zone figetline
  5050                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
  5051  cb9e a20000             	ldx #0
  5052                          .l	+A8

; ******** macro from mli816c.a
   159  cba1 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  5053  cba3 af00fc1b           	lda FI_KEYQ_SIZE
  5054  cba7 f0f8               	beq .l
  5055  cba9 af01fc1b           	lda FI_KEYQ_WAITING
  5056  cbad 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  5057  cbb1 c90d               	cmp #$0d
  5058  cbb3 f02d               	beq .cr
  5059  cbb5 c908               	cmp #$08
  5060  cbb7 f012               	beq .bs
  5061  cbb9 c920               	cmp #$20
  5062  cbbb 90e4               	bcc .l
  5063  cbbd e04600             	cpx #70
  5064  cbc0 b0df               	bcs .l
  5065  cbc2 9d001c             	sta FI_LINE,x
  5066  cbc5 20e0ca             	jsr fiputc
  5067  cbc8 e8                 	inx
  5068  cbc9 80d6               	bra .l
  5069  cbcb e00000             .bs	cpx #0
  5070  cbce f0d1               	beq .l
  5071  cbd0 a908               	lda #$08
  5072  cbd2 20e0ca             	jsr fiputc
  5073  cbd5 a920               	lda #' '
  5074  cbd7 20e0ca             	jsr fiputc
  5075  cbda a908               	lda #$08
  5076  cbdc 20e0ca             	jsr fiputc
  5077  cbdf ca                 	dex
  5078  cbe0 80bf               	bra .l
  5079  cbe2 a900               .cr	lda #0
  5080  cbe4 9d001c             	sta FI_LINE,x
  5081                          	+A16

; ******** macro from mli816c.a
   163  cbe7 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  5082  cbe9 4cedca             	jmp ficr
  5083                          
  5084                          ; ---------------------------------------------------------------- text
  5085                          
  5086  cbec 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
  5087  cc03 46494c45523e00     fiprompt	!tx "FILER>", 0
  5088  cc0a 4f20202020202020...fihelp		!tx "O                volumes online", $0d
  5089  cc2a 50205b706174685d...		!tx "P [path]         set the prefix (P alone shows it)", $0d
  5090  cc5d 43205b706174685d...		!tx "C [path]         catalog (the prefix if no path)", $0d
  5091  cc8e 4420706174682020...		!tx "D path           delete a file or an empty directory", $0d
  5092  ccc3 52206f6c64206e65...		!tx "R old new        rename (in the same directory)", $0d
  5093  ccf3 4d20706174682020...		!tx "M path           make a directory", $0d
  5094  cd15 434f2066726f6d20...		!tx "CO from to       copy a file", $0d
  5095  cd32 5320706174682061...		!tx "S path addr len [TYPE=xx]", $0d
  5096  cd4c 2020202020202020...		!tx "                 save memory to a file (hex; BIN if no type)", $0d
  5097  cd89 2020202020202020...		!tx "                 (types: hex, or TXT BIN BAS SYS DIR VAR REL ...)", $0d
  5098  cdcb 4c20706174682061...		!tx "L path addr      load a file into memory (hex)", $0d
  5099  cdfa 5420706174682074...		!tx "T path type      change a file's type", $0d
  5100  ce20 5459207061746820...		!tx "TY path          show a file as text", $0d
  5101  ce45 4820706174682020...		!tx "H path           show a file in hex (HEXDUMP)", $0d
  5102  ce73 5120202020202020...		!tx "Q                quit", $0d
  5103  ce89 3f20202020202020...		!tx "?                these commands", $0d, 0
  5104  ceaa 3f0d00             fiq		!tx "?", $0d, 0
  5105  cead 44656c6574652000   fidelq		!tx "Delete ", 0
  5106  ceb5 2028592f4e293f20...fiynq		!tx " (Y/N)? ", 0
  5107  cebe 4c6f616465642024...filoaded	!tx "Loaded $", 0
  5108  cec7 2062797465732061...fibytesat	!tx " bytes at $", 0
  5109  ced3 545950453d         fitypeeq	!tx "TYPE="
  5110  ced8 2d2d207072657373...fimore		!tx "-- press space to continue --", 0
  5111  cef6 202d2000           fidash		!tx " - ", 0
  5112  cefa 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
  5113  cf17 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
  5114  cf22 286572726f722024...fierrpar	!tx "(error $", 0
  5115  cf2b 4572726f72202400   fierrtxt	!tx "Error $", 0
  5116  cf33 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
  5117  cf85 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
  5118  cfac 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
  5119  cfb9 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
  5120  cfcb 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
  5121  cfde 465245453a00       fifree40	!tx "FREE:", 0
  5122  cfe4 20555345443a00     fiused40	!tx " USED:", 0
  5123  cfeb 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
  5124  cff3 2020523d00         fircol		!tx "  R=", 0
  5125  cff8 2020413d2400       fiacol		!tx "  A=$", 0
  5126  cffe 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
  5127  d008 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
  5128  d02c 04                 fitypes		!byte $04
  5129  d02d 545854             		!tx "TXT"
  5130  d030 06                 		!byte $06
  5131  d031 42494e             		!tx "BIN"
  5132  d034 0f                 		!byte $0f
  5133  d035 444952             		!tx "DIR"
  5134  d038 19                 		!byte $19
  5135  d039 414442             		!tx "ADB"
  5136  d03c 1a                 		!byte $1a
  5137  d03d 415750             		!tx "AWP"
  5138  d040 1b                 		!byte $1b
  5139  d041 415350             		!tx "ASP"
  5140  d044 ef                 		!byte $ef
  5141  d045 504153             		!tx "PAS"
  5142  d048 f0                 		!byte $f0
  5143  d049 434d44             		!tx "CMD"
  5144  d04c fa                 		!byte $fa
  5145  d04d 494e54             		!tx "INT"
  5146  d050 fb                 		!byte $fb
  5147  d051 495652             		!tx "IVR"
  5148  d054 fc                 		!byte $fc
  5149  d055 424153             		!tx "BAS"
  5150  d058 fd                 		!byte $fd
  5151  d059 564152             		!tx "VAR"
  5152  d05c fe                 		!byte $fe
  5153  d05d 52454c             		!tx "REL"
  5154  d060 ff                 		!byte $ff
  5155  d061 535953             		!tx "SYS"
  5156                          fitypesend
  5157  d064 27                 fierrtab	!byte $27
  5158  d065 492f4f206572726f...		!tx "I/O error", 0
  5159  d06f 28                 		!byte $28
  5160  d070 6e6f206465766963...		!tx "no device", 0
  5161  d07a 2b                 		!byte $2b
  5162  d07b 7772697465207072...		!tx "write protected", 0
  5163  d08b 40                 		!byte $40
  5164  d08c 696e76616c696420...		!tx "invalid pathname", 0
  5165  d09d 42                 		!byte $42
  5166  d09e 746f6f206d616e79...		!tx "too many files open", 0
  5167  d0b2 43                 		!byte $43
  5168  d0b3 696e76616c696420...		!tx "invalid reference number", 0
  5169  d0cc 44                 		!byte $44
  5170  d0cd 70617468206e6f74...		!tx "path not found", 0
  5171  d0dc 45                 		!byte $45
  5172  d0dd 766f6c756d65206e...		!tx "volume not found", 0
  5173  d0ee 46                 		!byte $46
  5174  d0ef 66696c65206e6f74...		!tx "file not found", 0
  5175  d0fe 47                 		!byte $47
  5176  d0ff 6475706c69636174...		!tx "duplicate file name", 0
  5177  d113 48                 		!byte $48
  5178  d114 6469736b2066756c...		!tx "disk full", 0
  5179  d11e 49                 		!byte $49
  5180  d11f 766f6c756d652064...		!tx "volume directory full", 0
  5181  d135 4a                 		!byte $4a
  5182  d136 66696c6520747970...		!tx "file type mismatch", 0
  5183  d149 4b                 		!byte $4b
  5184  d14a 756e737570706f72...		!tx "unsupported storage type", 0
  5185  d163 4c                 		!byte $4c
  5186  d164 656e64206f662066...		!tx "end of file", 0
  5187  d170 4d                 		!byte $4d
  5188  d171 706f736974696f6e...		!tx "position out of range", 0
  5189  d187 4e                 		!byte $4e
  5190  d188 6163636573732065...		!tx "access error", 0
  5191  d195 50                 		!byte $50
  5192  d196 66696c6520697320...		!tx "file is open", 0
  5193  d1a3 52                 		!byte $52
  5194  d1a4 6e6f742061205072...		!tx "not a ProDOS volume", 0
  5195  d1b8 56                 		!byte $56
  5196  d1b9 6261642062756666...		!tx "bad buffer address", 0
  5197  d1cc 5a                 		!byte $5a
  5198  d1cd 64616d6167656420...		!tx "damaged volume", 0
  5199  d1dc 00                 		!byte 0
  5200  d1dd 6572726f7200       		!tx "error", 0
  5201                          
  5202                          	!zone core_end
  5203                          core_end
  5204                          

; ******** done
