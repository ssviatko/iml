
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
   189  a700 08                 	php			; the caller's P
   190  a701 18                 	clc
   191  a702 fb                 	xce			; native; C = the caller's E
   192  a703 08                 	php			; (P with C = E, and the caller's widths)
   193  a704 c238               	rep #$38		; 16 bit A/X/Y, binary arithmetic (the caller's D flag comes
   194                          	!al			; back with its P)
   195                          	!rl
   196  a706 da                 	phx
   197  a707 5a                 	phy
   198  a708 0b                 	phd
   199  a709 8b                 	phb
   200                          	; 1,s DB  2,s D  4,s Y  6,s X  8,s P(E)  9,s P  10,s the return address (3)
   201  a70a a90011             	lda #MLIDP
   202  a70d 5b                 	tcd
   203  a70e f40000             	pea $0000
   204  a711 ab                 	plb
   205  a712 ab                 	plb
   206  a713 a5fe               	lda mlimagic
   207  a715 c9a7d5             	cmp #MAGIC
   208  a718 f003               	beq +
   209  a71a 20ada7             	jsr mliinit
   210  a71d a30a               +	lda 10,s		; the inline bytes: the call number, then the parameter table
   211  a71f 8508               	sta ret
   212  a721 a30c               	lda 12,s
   213  a723 29ff00             	and #$00ff
   214  a726 850a               	sta ret+2
   215  a728 a30a               	lda 10,s
   216  a72a 18                 	clc
   217  a72b 690400             	adc #4			; return past them
   218  a72e 830a               	sta 10,s
   219  a730 a00100             	ldy #1
   220  a733 b708               	lda [ret],y
   221  a735 29ff00             	and #$00ff
   222  a738 8506               	sta callno
   223  a73a c8                 	iny
   224  a73b b708               	lda [ret],y
   225  a73d 850c               	sta parm
   226  a73f a00400             	ldy #4
   227  a742 b708               	lda [ret],y
   228  a744 29ff00             	and #$00ff
   229  a747 850e               	sta parm+2
   230  a749 a9ffff             	lda #$ffff
   231  a74c 8502               	sta curfcb
   232  a74e a506               	lda callno
   233  a750 38                 	sec
   234  a751 e9c000             	sbc #$c0
   235  a754 9021               	bcc .badcall
   236  a756 c91400             	cmp #$14
   237  a759 b01c               	bcs .badcall
   238  a75b aa                 	tax
   239                          	+A8

; ******** macro from mli816c.a
   159  a75c e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   240  a75e a70c               	lda [parm]		; the parameter count
   241  a760 df54a81d           	cmp+3 CBL+pcounts,x
   242                          	+A16

; ******** macro from mli816c.a
   163  a764 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   243  a766 d014               	bne .badcount
   244  a768 8a                 	txa
   245  a769 0a                 	asl
   246  a76a aa                 	tax
   247  a76b f47ea7             	pea mli_done-1		; the catch frame: a throw returns to mli_done
   248  a76e 3b                 	tsc
   249  a76f 8500               	sta savesp
   250  a771 fc2ca8             	jsr (calltab,x)		; A = the error
   251  a774 7a                 	ply			; (the catch frame)
   252  a775 8008               	bra mli_done
   253                          .badcall
   254  a777 a90100             	lda #$01
   255  a77a 8003               	bra mli_done
   256                          .badcount
   257  a77c a90400             	lda #$04
   258                          
   259                          	!zone mli_done
   260                          mli_done			; A = the error
   261                          	+AXY16

; ******** macro from mli816c.a
   172  a77f c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   262  a781 29ff00             	and #$00ff
   263  a784 8504               	sta errw
   264  a786 a602               	ldx curfcb		; an FCB that was being worked on goes back
   265  a788 3003               	bmi +
   266  a78a 2025b6             	jsr putfcb
   267                          +	+A8			;

; ******** macro from mli816c.a
   159  a78d e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   267                           the caller's P: carry set and Z clear on an error, else
   268  a78f a309               	lda 9,s			; carry clear and Z set; N clear
   269  a791 297c               	and #$7c
   270  a793 a604               	ldx errw
   271  a795 d004               	bne +
   272  a797 0902               	ora #$02
   273  a799 8002               	bra ++
   274  a79b 0901               +	ora #$01
   275  a79d 8309               ++	sta 9,s
   276                          	+A16

; ******** macro from mli816c.a
   163  a79f c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   277  a7a1 ab                 	plb
   278  a7a2 2b                 	pld
   279  a7a3 7a                 	ply
   280  a7a4 fa                 	plx
   281  a7a5 28                 	plp			; the caller's widths,
   282  a7a6 fb                 	xce			; and mode
   283  a7a7 af041100           	lda+3 DPB+errw		; A = the error, as wide as A is
   284  a7ab 28                 	plp
   285  a7ac 6b                 	rtl
   286                          
   287                          	!zone mliinit
   288                          mliinit				; the first call since power on or reset: nothing open, no prefix
   289  a7ad a2fe00             	ldx #254
   290  a7b0 9e0019             -	stz FCBT,x
   291  a7b3 ca                 	dex
   292  a7b4 ca                 	dex
   293  a7b5 10f9               	bpl -
   294  a7b7 a9a7d5             	lda #MAGIC
   295  a7ba 85fe               	sta mlimagic
   296                          	; (falls into bootprefix)
   297                          
   298                          	!zone bootprefix
   299                          bootprefix			; the prefix: the volume on the lowest numbered device that has a
   300  a7bc 9c001a             	stz PREFIX		; ProDOS volume, "/NAME/" (none if there's none: pd_boot_prefix)
   301  a7bf 643c               	stz t4
   302  a7c1 a53c               .d	lda t4
   303  a7c3 8518               	sta io_dev
   304  a7c5 a90200             	lda #2
   305  a7c8 2010aa             	jsr rd_blk_nt
   306  a7cb d008               	bne .next
   307  a7cd a90013             	lda #BLK
   308  a7d0 201cab             	jsr isvolhdr
   309  a7d3 b00a               	bcs .found
   310  a7d5 e63c               .next	inc t4
   311  a7d7 a53c               	lda t4
   312  a7d9 c91000             	cmp #16
   313  a7dc d0e3               	bne .d
   314  a7de 60                 	rts
   315                          .found	+AXY8			;

; ******** macro from mli816c.a
   167  a7df e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   315                           (ep: the header)
   316  a7e1 b222               	lda (ep)
   317  a7e3 290f               	and #$0f
   318  a7e5 aa                 	tax
   319  a7e6 e8                 	inx
   320  a7e7 e8                 	inx
   321  a7e8 8e001a             	stx PREFIX
   322  a7eb a92f               	lda #'/'
   323  a7ed 8d011a             	sta PREFIX+1
   324  a7f0 9d001a             	sta PREFIX,x
   325  a7f3 a001               	ldy #1
   326  a7f5 98                 -	tya
   327  a7f6 1a                 	inc
   328  a7f7 cd001a             	cmp PREFIX
   329  a7fa f008               	beq +
   330  a7fc b122               	lda (ep),y
   331  a7fe 99011a             	sta PREFIX+1,y
   332  a801 c8                 	iny
   333  a802 80f1               	bra -
   334                          +	+AXY16

; ******** macro from mli816c.a
   172  a804 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   335  a806 60                 	rts
   336                          
   337                          	!zone throw
   338                          throw				; A = the error: back to the innermost catch (with A = the error)
   339                          	+AXY16

; ******** macro from mli816c.a
   172  a807 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   340  a809 29ff00             	and #$00ff
   341  a80c a600               	ldx savesp
   342  a80e 9a                 	txs
   343  a80f 60                 	rts
   344                          
   345                          	!zone trycall
   346                          trycall				; run the routine at tryvec, catching what it throws: A = its error
   347  a810 a500               	lda savesp		; (the routine returns A = 0 or an error itself)
   348  a812 48                 	pha
   349  a813 f422a8             	pea .caught-1
   350  a816 3b                 	tsc
   351  a817 8500               	sta savesp
   352  a819 2029a8             	jsr .go
   353  a81c aa                 	tax
   354  a81d 68                 	pla			; (the catch frame)
   355  a81e 68                 	pla
   356  a81f 8500               	sta savesp
   357  a821 8a                 	txa
   358  a822 60                 	rts
   359                          .caught
   360  a823 aa                 	tax
   361  a824 68                 	pla
   362  a825 8500               	sta savesp
   363  a827 8a                 	txa
   364  a828 60                 	rts
   365                          .go
   366  a829 6c2011             	jmp (DPB+tryvec)
   367                          
   368                          	!zone calltab
   369                          calltab
   370  a82c 3aaf2ab19cb108b4...	!word c_create, c_destroy, c_rename, c_setinfo, c_getinfo, c_online, c_setprefix
   371  a83a c5b54bb644b73dba...	!word c_getprefix, c_open, c_newline, c_read, c_write, c_close, c_flush, c_setmark
   372  a84a 64bc7ebc71bc44bd...	!word c_getmark, c_seteof, c_geteof, c_setbuf, c_getbuf
   373                          	!zone pcounts
   374                          pcounts
   375  a854 070102070a020101...	!byte 7, 1, 2, 7, $0a, 2, 1, 1, 3, 3, 4, 4, 1, 1, 2, 2, 2, 2, 2, 2
   376                          
   377                          ; ---------------------------------------------------------------- little helpers
   378                          
   379                          	!zone getptr
   380                          getptr				; Y = an offset in the parameter table, X = a direct page pointer:
   381  a868 b70c               	lda [parm],y		; the 3 byte pointer there into it
   382  a86a 9500               	sta 0,x
   383  a86c c8                 	iny
   384  a86d c8                 	iny
   385  a86e b70c               	lda [parm],y
   386  a870 29ff00             	and #$00ff
   387  a873 9502               	sta 2,x
   388  a875 60                 	rts
   389                          
   390                          	!zone entoff
   391  a876 04002b0052007900...entoff	!word 4, 43, 82, 121, 160, 199, 238, 277, 316, 355, 394, 433, 472
   392                          	!zone bitmask
   393  a890 8040201008040201   bitmask	!byte $80, $40, $20, $10, $08, $04, $02, $01
   394                          
   395                          	!zone setep
   396                          setep				; ep = entry X (1-13) of the block at A (entry())
   397  a898 853e               	sta t5
   398  a89a 8a                 	txa
   399  a89b 0a                 	asl
   400  a89c aa                 	tax
   401  a89d bf74a81d           	lda CBL+entoff-2,x
   402  a8a1 18                 	clc
   403  a8a2 653e               	adc t5
   404  a8a4 8522               	sta ep
   405  a8a6 60                 	rts
   406                          
   407                          	!zone copyent
   408                          copyent				; ENT = the entry at ep
   409                          	+A8

; ******** macro from mli816c.a
   159  a8a7 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   410  a8a9 a00000             	ldy #0
   411  a8ac b122               -	lda (ep),y
   412  a8ae 99cc1a             	sta ENT,y
   413  a8b1 c8                 	iny
   414  a8b2 c02700             	cpy #39
   415  a8b5 d0f5               	bne -
   416                          	+A16

; ******** macro from mli816c.a
   163  a8b7 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   417  a8b9 60                 	rts
   418                          
   419                          	!zone zent
   420                          zent				; zero the entry at ep
   421                          	+A8

; ******** macro from mli816c.a
   159  a8ba e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   422  a8bc a900               	lda #0
   423  a8be a02600             	ldy #38
   424  a8c1 9122               -	sta (ep),y
   425  a8c3 88                 	dey
   426  a8c4 10fb               	bpl -
   427                          	+A16

; ******** macro from mli816c.a
   163  a8c6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   428  a8c8 60                 	rts
   429                          
   430                          	!zone clrname
   431                          clrname				; zero the name bytes (+1 to +15) of the entry at ep
   432                          	+A8

; ******** macro from mli816c.a
   159  a8c9 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   433  a8cb a900               	lda #0
   434  a8cd a00f00             	ldy #15
   435  a8d0 9122               -	sta (ep),y
   436  a8d2 88                 	dey
   437  a8d3 d0fb               	bne -
   438                          	+A16

; ******** macro from mli816c.a
   163  a8d5 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   439  a8d7 60                 	rts
   440                          
   441                          	!zone putname
   442                          putname				; the counted name at direct page X into the entry at ep (+1 ...)
   443                          	+A8

; ******** macro from mli816c.a
   159  a8d8 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   444  a8da b500               	lda 0,x
   445  a8dc f00f               	beq +
   446  a8de 8534               	sta t0
   447  a8e0 a00100             	ldy #1
   448  a8e3 b501               -	lda 1,x
   449  a8e5 9122               	sta (ep),y
   450  a8e7 e8                 	inx
   451  a8e8 c8                 	iny
   452  a8e9 c634               	dec t0
   453  a8eb d0f6               	bne -
   454                          +	+A16

; ******** macro from mli816c.a
   163  a8ed c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   455  a8ef 60                 	rts
   456                          
   457                          	!zone putwhen
   458                          putwhen				; when (date, time) into the entry at ep, +Y
   459  a8f0 a5a0               	lda when
   460  a8f2 9122               	sta (ep),y
   461  a8f4 c8                 	iny
   462  a8f5 c8                 	iny
   463  a8f6 a5a2               	lda when+2
   464  a8f8 9122               	sta (ep),y
   465  a8fa 60                 	rts
   466                          
   467                          	!zone zblk
   468                          zblk				; zero BLK / BLK2
   469  a8fb a2fe01             	ldx #510
   470  a8fe 9e0013             -	stz BLK,x
   471  a901 ca                 	dex
   472  a902 ca                 	dex
   473  a903 10f9               	bpl -
   474  a905 60                 	rts
   475                          	!zone zblk2
   476                          zblk2
   477  a906 a2fe01             	ldx #510
   478  a909 9e0015             -	stz BLK2,x
   479  a90c ca                 	dex
   480  a90d ca                 	dex
   481  a90e 10f9               	bpl -
   482  a910 60                 	rts
   483                          
   484                          	!zone dirtyor
   485                          dirtyor				; f_dirty |= A
   486                          	+A8

; ******** macro from mli816c.a
   159  a911 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   487  a913 0546               	ora f_dirty
   488  a915 8546               	sta f_dirty
   489                          	+A16

; ******** macro from mli816c.a
   163  a917 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   490  a919 60                 	rts
   491                          	!zone dirtyand
   492                          dirtyand			; f_dirty &= A
   493                          	+A8

; ******** macro from mli816c.a
   159  a91a e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   494  a91c 2546               	and f_dirty
   495  a91e 8546               	sta f_dirty
   496                          	+A16

; ******** macro from mli816c.a
   163  a920 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   497  a922 60                 	rts
   498                          
   499                          	!zone div512
   500                          div512				; A = (dv1:dv0) >> 9 (dv1 < $80)
   501  a923 a5d2               	lda dv1
   502  a925 0a                 	asl
   503  a926 0a                 	asl
   504  a927 0a                 	asl
   505  a928 0a                 	asl
   506  a929 0a                 	asl
   507  a92a 0a                 	asl
   508  a92b 0a                 	asl
   509  a92c 85d2               	sta dv1
   510  a92e a5d0               	lda dv0
   511  a930 eb                 	xba
   512  a931 29ff00             	and #$00ff
   513  a934 4a                 	lsr
   514  a935 05d2               	ora dv1
   515  a937 60                 	rts
   516                          
   517                          ; stamp: when = the date and time words for now (ProDOS: (year % 100) << 9 | month << 5 |
   518                          ; day, hour << 8 | minute)
   519                          	!zone stamp
   520                          stamp
   521                          	+A8

; ******** macro from mli816c.a
   159  a938 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   522  a93a 8fb2fc1b           	sta IOC_UPDATE
   523                          	+A16

; ******** macro from mli816c.a
   163  a93e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   524  a940 afaffc1b           	lda IOC_YEAR
   525  a944 c96400             -	cmp #100
   526  a947 9005               	bcc +
   527  a949 e96400             	sbc #100
   528  a94c 80f6               	bra -
   529  a94e eb                 +	xba
   530  a94f 2900ff             	and #$ff00
   531  a952 0a                 	asl
   532  a953 85d4               	sta s0
   533  a955 afadfc1b           	lda IOC_MONTH
   534  a959 29ff00             	and #$00ff
   535  a95c 1a                 	inc
   536  a95d 0a                 	asl
   537  a95e 0a                 	asl
   538  a95f 0a                 	asl
   539  a960 0a                 	asl
   540  a961 0a                 	asl
   541  a962 05d4               	ora s0
   542  a964 85d4               	sta s0
   543  a966 afaefc1b           	lda IOC_DOM
   544  a96a 29ff00             	and #$00ff
   545  a96d 05d4               	ora s0
   546  a96f 85a0               	sta when
   547  a971 afaafc1b           	lda IOC_HOUR		; hour, then minute
   548  a975 eb                 	xba
   549  a976 85a2               	sta when+2
   550  a978 60                 	rts
   551                          
   552                          ; ---------------------------------------------------------------- block I/O
   553                          ; io_dev, io_blk, io_buf: blkread/blkwrite return A = the ProDOS error (Z set if none);
   554                          ; rdb/wrb throw it. The soft switch errors: $E9 (no volume file) is $28, $EA is $27 ($27 and
   555                          ; $2B, write protected, stay)
   556                          
   557                          	!as
   558                          	!zone blkset
   559                          blkset				; (8 bit A)
   560  a979 a518               	lda io_dev
   561  a97b 8f92fc1b           	sta IOB_DEVICE
   562  a97f a51a               	lda io_blk
   563  a981 8f93fc1b           	sta IOB_BLOCK
   564  a985 a51b               	lda io_blk+1
   565  a987 8f94fc1b           	sta IOB_BLOCK+1
   566  a98b a51c               	lda io_buf
   567  a98d 8f95fc1b           	sta IOB_ADDRESS
   568  a991 a51d               	lda io_buf+1
   569  a993 8f96fc1b           	sta IOB_ADDRESS+1
   570  a997 a51e               	lda io_buf+2
   571  a999 8f97fc1b           	sta IOB_ADDRESS+2
   572  a99d a900               	lda #0
   573  a99f 8f98fc1b           	sta IOB_ADDRESS+3
   574  a9a3 60                 	rts
   575                          	!zone blkread
   576                          blkread
   577                          	+A8

; ******** macro from mli816c.a
   159  a9a4 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   578  a9a6 2079a9             	jsr blkset
   579  a9a9 8f90fc1b           	sta IOB_READ
   580  a9ad 8009               	bra blkerr
   581                          	!zone blkwrite
   582                          blkwrite
   583                          	+A8

; ******** macro from mli816c.a
   159  a9af e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   584  a9b1 2079a9             	jsr blkset
   585  a9b4 8f91fc1b           	sta IOB_WRITE
   586                          	!zone blkerr
   587                          blkerr
   588  a9b8 af99fc1b           	lda IOB_ERROR
   589  a9bc f00e               	beq ++
   590  a9be c9e9               	cmp #$e9
   591  a9c0 d004               	bne +
   592  a9c2 a928               	lda #$28
   593  a9c4 8006               	bra ++
   594  a9c6 c9ea               +	cmp #$ea
   595  a9c8 d002               	bne ++
   596  a9ca a927               	lda #$27
   597                          ++	+A16

; ******** macro from mli816c.a
   163  a9cc c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   598  a9ce 29ff00             	and #$00ff
   599  a9d1 60                 	rts
   600                          
   601                          	!zone rdb
   602  a9d2 20a4a9             rdb	jsr blkread
   603                          	+THROWNZ

; ******** macro from mli816c.a
   177  a9d5 f003                beq .ok
   178  a9d7 4c07a8              jmp throw
   179                          .ok

; ******** Source: mli816c.a
   604  a9da 60                 	rts
   605                          	!zone wrb
   606  a9db 20afa9             wrb	jsr blkwrite
   607                          	+THROWNZ

; ******** macro from mli816c.a
   177  a9de f003                beq .ok
   178  a9e0 4c07a8              jmp throw
   179                          .ok

; ******** Source: mli816c.a
   608  a9e3 60                 	rts
   609                          
   610                          	!zone bufblk
   611                          bufblk				; io_blk = A, io_buf = BLK
   612  a9e4 a20013             	ldx #BLK
   613                          	!zone bufx
   614  a9e7 851a               bufx	sta io_blk		; io_blk = A, io_buf = X (bank 0)
   615  a9e9 861c               	stx io_buf
   616  a9eb 641e               	stz io_buf+2
   617  a9ed 60                 	rts
   618                          
   619                          	!zone rd_blk
   620  a9ee 20e4a9             rd_blk	jsr bufblk		; read block A of io_dev into BLK
   621  a9f1 80df               	bra rdb
   622                          	!zone wr_blk
   623  a9f3 20e4a9             wr_blk	jsr bufblk
   624  a9f6 80e3               	bra wrb
   625                          	!zone rd_blk2
   626  a9f8 a20015             rd_blk2	ldx #BLK2
   627  a9fb 20e7a9             	jsr bufx
   628  a9fe 80d2               	bra rdb
   629                          	!zone wr_blk2
   630  aa00 a20015             wr_blk2	ldx #BLK2
   631  aa03 20e7a9             	jsr bufx
   632  aa06 80d3               	bra wrb
   633                          	!zone rd_vblk
   634  aa08 a20017             rd_vblk	ldx #VBLK
   635  aa0b 20e7a9             	jsr bufx
   636  aa0e 80c2               	bra rdb
   637                          	!zone rd_blk_nt
   638                          rd_blk_nt			; (A = the error, not thrown)
   639  aa10 20e4a9             	jsr bufblk
   640  aa13 4ca4a9             	jmp blkread
   641                          
   642                          ; ---------------------------------------------------------------- paths
   643                          
   644                          	!zone goodname
   645                          goodname			; carry set if name is a valid name (1-15 characters, a letter,
   646                          	!as			; then letters, digits and dots). 8 bit A, X, Y
   647                          	!rs
   648  aa16 a560               	lda name
   649  aa18 f029               	beq .no
   650  aa1a c910               	cmp #16
   651  aa1c b025               	bcs .no
   652  aa1e a201               	ldx #1
   653  aa20 b560               .l	lda name,x
   654  aa22 c941               	cmp #'A'
   655  aa24 9004               	bcc .nl
   656  aa26 c95b               	cmp #'Z'+1
   657  aa28 9010               	bcc .next
   658  aa2a e001               .nl	cpx #1
   659  aa2c f015               	beq .no
   660  aa2e c92e               	cmp #'.'
   661  aa30 f008               	beq .next
   662  aa32 c930               	cmp #'0'
   663  aa34 900d               	bcc .no
   664  aa36 c93a               	cmp #'9'+1
   665  aa38 b009               	bcs .no
   666  aa3a e460               .next	cpx name
   667  aa3c f003               	beq .yes
   668  aa3e e8                 	inx
   669  aa3f 80df               	bra .l
   670  aa41 38                 .yes	sec
   671  aa42 60                 	rts
   672  aa43 18                 .no	clc
   673  aa44 60                 	rts
   674                          	!al
   675                          	!rl
   676                          
   677                          ; fullpath: PATH = the full path for the pathname at pp: the prefix in front of a partial
   678                          ; path, upper case, a final / dropped. Every name checked: throws E_BADPATH ($40)
   679                          	!zone fullpath
   680                          fullpath
   681                          	+AXY8

; ******** macro from mli816c.a
   167  aa45 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   682  aa47 a710               	lda [pp]
   683  aa49 f004               	beq .bad1
   684  aa4b c941               	cmp #65
   685  aa4d 9003               	bcc +
   686  aa4f 4ce1aa             .bad1	jmp .bad
   687  aa52 8534               +	sta t0			; n
   688  aa54 a200               	ldx #0			; len
   689  aa56 a001               	ldy #1
   690  aa58 b710               	lda [pp],y
   691  aa5a c92f               	cmp #'/'
   692  aa5c f014               	beq .copy
   693  aa5e ae001a             	ldx PREFIX
   694  aa61 f07e               	beq .bad
   695  aa63 a000               	ldy #0
   696  aa65 b9011a             -	lda PREFIX+1,y
   697  aa68 99451a             	sta PATH+1,y
   698  aa6b c8                 	iny
   699  aa6c ca                 	dex
   700  aa6d d0f6               	bne -
   701  aa6f ae001a             	ldx PREFIX
   702  aa72 8a                 .copy	txa
   703  aa73 18                 	clc
   704  aa74 6534               	adc t0
   705  aa76 c941               	cmp #65
   706  aa78 b067               	bcs .bad
   707  aa7a a001               	ldy #1
   708  aa7c b710               -	lda [pp],y
   709  aa7e 297f               	and #$7f
   710  aa80 c961               	cmp #'a'
   711  aa82 9006               	bcc +
   712  aa84 c97b               	cmp #'z'+1
   713  aa86 b002               	bcs +
   714  aa88 e91f               	sbc #$1f		; (carry clear: - $20)
   715  aa8a e8                 +	inx
   716  aa8b 9d441a             	sta PATH,x
   717  aa8e 98                 	tya
   718  aa8f c8                 	iny
   719  aa90 c534               	cmp t0
   720  aa92 d0e8               	bne -
   721  aa94 e002               	cpx #2			; a final / is allowed
   722  aa96 9008               	bcc +
   723  aa98 bd441a             	lda PATH,x
   724  aa9b c92f               	cmp #'/'
   725  aa9d d001               	bne +
   726  aa9f ca                 	dex
   727  aaa0 8e441a             +	stx PATH
   728                          	; check the names: /NAME/NAME...
   729  aaa3 a201               	ldx #1
   730  aaa5 8a                 .name	txa
   731  aaa6 cd441a             	cmp PATH
   732  aaa9 f002               	beq +
   733  aaab b031               	bcs .ok
   734  aaad bd441a             +	lda PATH,x
   735  aab0 c92f               	cmp #'/'
   736  aab2 d02d               	bne .bad
   737  aab4 e8                 	inx
   738  aab5 a000               	ldy #0
   739  aab7 8a                 .ch	txa
   740  aab8 cd441a             	cmp PATH
   741  aabb f002               	beq +
   742  aabd b012               	bcs .end
   743  aabf bd441a             +	lda PATH,x
   744  aac2 c92f               	cmp #'/'
   745  aac4 f00b               	beq .end
   746  aac6 c00f               	cpy #15
   747  aac8 f017               	beq .bad
   748  aaca c8                 	iny
   749  aacb 996011             	sta DPB+name,y
   750  aace e8                 	inx
   751  aacf 80e6               	bra .ch
   752  aad1 8460               .end	sty name
   753  aad3 8636               	stx t1
   754  aad5 2016aa             	jsr goodname
   755  aad8 9007               	bcc .bad
   756  aada a636               	ldx t1
   757  aadc 80c7               	bra .name
   758                          .ok	+AXY16

; ******** macro from mli816c.a
   172  aade c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   759  aae0 60                 	rts
   760                          .bad	+AXY16

; ******** macro from mli816c.a
   172  aae1 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   761  aae3 a94000             	lda #$40
   762  aae6 4c07a8             	jmp throw
   763                          
   764                          	!zone nextname
   765                          nextname			; the next name of PATH from pos (at a '/') into name. Carry
   766                          	!as			; clear at the end. 8 bit A, X, Y
   767                          	!rs
   768  aae9 a624               	ldx pos
   769  aaeb 8a                 	txa
   770  aaec cd441a             	cmp PATH
   771  aaef f002               	beq +
   772  aaf1 b01f               	bcs .none
   773  aaf3 e8                 +	inx
   774  aaf4 a000               	ldy #0
   775  aaf6 8a                 .l	txa
   776  aaf7 cd441a             	cmp PATH
   777  aafa f002               	beq +
   778  aafc b00e               	bcs .end
   779  aafe bd441a             +	lda PATH,x
   780  ab01 c92f               	cmp #'/'
   781  ab03 f007               	beq .end
   782  ab05 c8                 	iny
   783  ab06 996011             	sta DPB+name,y
   784  ab09 e8                 	inx
   785  ab0a 80ea               	bra .l
   786  ab0c 8460               .end	sty name
   787  ab0e 8624               	stx pos
   788  ab10 38                 	sec
   789  ab11 60                 	rts
   790  ab12 18                 .none	clc
   791  ab13 60                 	rts
   792                          	!al
   793                          	!rl
   794                          
   795                          	!zone nextname16
   796                          nextname16			; nextname from 16 bit code (carry as it says)
   797                          	+AXY8

; ******** macro from mli816c.a
   167  ab14 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   798  ab16 20e9aa             	jsr nextname
   799                          	+AXY16

; ******** macro from mli816c.a
   172  ab19 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   800  ab1b 60                 	rts
   801                          
   802                          	!zone isvolhdr
   803                          isvolhdr			; carry set if the block at A is a ProDOS volume directory key block
   804  ab1c 8522               	sta ep
   805  ab1e b222               	lda (ep)		; no previous block
   806  ab20 d02e               	bne .no
   807  ab22 a522               	lda ep
   808  ab24 18                 	clc
   809  ab25 690400             	adc #4
   810  ab28 8522               	sta ep
   811                          	+A8

; ******** macro from mli816c.a
   159  ab2a e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
   812  ab2c b222               	lda (ep)
   813  ab2e 29f0               	and #$f0
   814  ab30 c9f0               	cmp #$f0
   815  ab32 d01a               	bne .no8
   816  ab34 b222               	lda (ep)
   817  ab36 290f               	and #$0f
   818  ab38 f014               	beq .no8
   819  ab3a a01f00             	ldy #$1f
   820  ab3d b122               	lda (ep),y
   821  ab3f c927               	cmp #$27
   822  ab41 d00b               	bne .no8
   823  ab43 c8                 	iny
   824  ab44 b122               	lda (ep),y
   825  ab46 c90d               	cmp #$0d
   826  ab48 d004               	bne .no8
   827                          	+A16

; ******** macro from mli816c.a
   163  ab4a c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   828  ab4c 38                 	sec
   829  ab4d 60                 	rts
   830                          .no8	+A16

; ******** macro from mli816c.a
   163  ab4e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
   831  ab50 18                 .no	clc
   832  ab51 60                 	rts
   833                          
   834                          	!zone samename
   835                          samename			; Z set if the entry at ep has the counted name name
   836                          	+AXY8

; ******** macro from mli816c.a
   167  ab52 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   837  ab54 b222               	lda (ep)
   838  ab56 290f               	and #$0f
   839  ab58 c560               	cmp name
   840  ab5a d010               	bne .out
   841  ab5c aa                 	tax
   842  ab5d f00d               	beq .out
   843  ab5f a001               	ldy #1
   844  ab61 b122               -	lda (ep),y
   845  ab63 d96011             	cmp DPB+name,y
   846  ab66 d004               	bne .out
   847  ab68 c8                 	iny
   848  ab69 ca                 	dex
   849  ab6a d0f5               	bne -
   850                          .out	+AXY16			;

; ******** macro from mli816c.a
   172  ab6c c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   850                           (Z kept)
   851  ab6e 60                 	rts
   852                          
   853                          	!zone findvol
   854                          findvol				; the device with the volume called name: carry set, A = it
   855  ab6f 643c               	stz t4			; (and io_dev). Reads block 2 into BLK
   856  ab71 a53c               -	lda t4
   857  ab73 8518               	sta io_dev
   858  ab75 a90200             	lda #2
   859  ab78 2010aa             	jsr rd_blk_nt
   860  ab7b d016               	bne .next
   861  ab7d a90013             	lda #BLK
   862  ab80 201cab             	jsr isvolhdr
   863  ab83 900e               	bcc .next
   864  ab85 a90013             	lda #BLK
   865  ab88 a20100             	ldx #1
   866  ab8b 2098a8             	jsr setep
   867  ab8e 2052ab             	jsr samename
   868  ab91 f00b               	beq .found
   869  ab93 e63c               .next	inc t4
   870  ab95 a53c               	lda t4
   871  ab97 c91000             	cmp #16
   872  ab9a d0d5               	bne -
   873  ab9c 18                 	clc
   874  ab9d 60                 	rts
   875  ab9e a53c               .found	lda t4
   876  aba0 38                 	sec
   877  aba1 60                 	rts
   878                          
   879                          	!zone name2rname
   880                          name2rname
   881  aba2 a20e00             	ldx #14
   882  aba5 b560               -	lda name,x
   883  aba7 9570               	sta rname,x
   884  aba9 ca                 	dex
   885  abaa ca                 	dex
   886  abab 10f8               	bpl -
   887  abad 60                 	rts
   888                          
   889                          ; lookup: look PATH up. A = E_NONE ($00): found (ENT, r_block/r_entno), or the path is the
   890                          ; volume (r_isvol). E_FILENF ($46): the last name isn't there but its directory is: r_dirkey,
   891                          ; rname, and r_block/r_entno the first free slot (r_block 0 if none). Else E_PATHNF ($44) or
   892                          ; E_VOLNF ($45). Block errors are thrown
   893                          	!zone dirok
   894                          dirok				; throws E_BADBLK ($5A) unless block A can be in a directory's
   895  abae c90200             	cmp #2			; chain: not a boot block, not past the end, not the bitmap
   896  abb1 9015               	bcc .bad		; (vb_bm, vb_total: volinfo). keeps A
   897  abb3 c528               	cmp vb_total
   898  abb5 b011               	bcs .bad
   899  abb7 48                 	pha
   900  abb8 201bad             	jsr nbitmap
   901  abbb 853e               	sta t5
   902  abbd a301               	lda 1,s
   903  abbf 38                 	sec
   904  abc0 e526               	sbc vb_bm
   905  abc2 c53e               	cmp t5
   906  abc4 68                 	pla			; (the carry stays)
   907  abc5 9001               	bcc .bad
   908  abc7 60                 	rts
   909  abc8 a95a00             .bad	lda #$5a
   910  abcb 4c07a8             	jmp throw
   911                          
   912                          	!zone dirread
   913                          dirread				; read block A of a directory's chain, which comes after block X
   914  abce 863c               	stx t4			; (0: the key block), into BLK. Throws E_BADBLK ($5A) for a
   915  abd0 20aeab             	jsr dirok		; damaged chain: a block that can't be a directory's, or one
   916  abd3 20eea9             	jsr rd_blk		; whose previous pointer isn't X (so a loop is caught at once)
   917  abd6 ad0013             	lda BLK
   918  abd9 c53c               	cmp t4
   919  abdb d001               	bne .bad
   920  abdd 60                 	rts
   921  abde a95a00             .bad	lda #$5a
   922  abe1 4c07a8             	jmp throw
   923                          
   924                          	!zone lookup
   925                          lookup
   926  abe4 642a               	stz r_dev
   927  abe6 642c               	stz r_isvol
   928  abe8 642e               	stz r_dirkey
   929  abea 6430               	stz r_block
   930  abec 6432               	stz r_entno
   931                          	+AXY8

; ******** macro from mli816c.a
   167  abee e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
   932  abf0 a901               	lda #1
   933  abf2 8524               	sta pos
   934  abf4 20e9aa             	jsr nextname
   935                          	+AXY16

; ******** macro from mli816c.a
   172  abf7 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
   936  abf9 206fab             	jsr findvol
   937  abfc b004               	bcs +
   938  abfe a94500             	lda #$45
   939  ac01 60                 	rts
   940  ac02 852a               +	sta r_dev
   941  ac04 8518               	sta io_dev
   942  ac06 20fcac             	jsr volinfo		; (vb_bm, vb_total: for the directory chains)
   943  ac09 a90200             	lda #2
   944  ac0c 852e               	sta r_dirkey
   945  ac0e 20a2ab             	jsr name2rname
   946  ac11 2014ab             	jsr nextname16
   947  ac14 b012               	bcs .loop
   948  ac16 e62c               	inc r_isvol
   949  ac18 a90013             	lda #BLK
   950  ac1b a20100             	ldx #1
   951  ac1e 2098a8             	jsr setep
   952  ac21 20a7a8             	jsr copyent
   953  ac24 a90000             	lda #0
   954  ac27 60                 	rts
   955  ac28 20a2ab             .loop	jsr name2rname
   956  ac2b 64ac               	stz w4			; the previous block
   957  ac2d a52e               	lda r_dirkey		; search the directory r_dirkey for name
   958  ac2f 85a4               	sta w0			; b
   959  ac31 a90200             	lda #2
   960  ac34 85a6               	sta w1			; e
   961  ac36 64a8               	stz w2			; found
   962  ac38 6430               	stz r_block
   963  ac3a a5a4               .blk	lda w0
   964  ac3c f051               	beq .after
   965  ac3e a6ac               	ldx w4
   966  ac40 20ceab             	jsr dirread
   967  ac43 a5a6               .ent	lda w1
   968  ac45 c90e00             	cmp #14
   969  ac48 b035               	bcs .nextblk
   970  ac4a a90013             	lda #BLK
   971  ac4d a6a6               	ldx w1
   972  ac4f 2098a8             	jsr setep
   973  ac52 b222               	lda (ep)
   974  ac54 29f000             	and #$00f0
   975  ac57 d00e               	bne .used
   976  ac59 a530               	lda r_block		; a deleted entry: the first free slot
   977  ac5b d01e               	bne .cont
   978  ac5d a5a4               	lda w0
   979  ac5f 8530               	sta r_block
   980  ac61 a5a6               	lda w1
   981  ac63 8532               	sta r_entno
   982  ac65 8014               	bra .cont
   983  ac67 2052ab             .used	jsr samename
   984  ac6a d00f               	bne .cont
   985  ac6c a5a4               	lda w0
   986  ac6e 8530               	sta r_block
   987  ac70 a5a6               	lda w1
   988  ac72 8532               	sta r_entno
   989  ac74 20a7a8             	jsr copyent
   990  ac77 e6a8               	inc w2
   991  ac79 8014               	bra .after
   992  ac7b e6a6               .cont	inc w1
   993  ac7d 80c4               	bra .ent
   994                          .nextblk
   995  ac7f a5a4               	lda w0
   996  ac81 85ac               	sta w4
   997  ac83 ad0213             	lda BLK+2
   998  ac86 85a4               	sta w0
   999  ac88 a90100             	lda #1
  1000  ac8b 85a6               	sta w1
  1001  ac8d 80ab               	bra .blk
  1002  ac8f 2014ab             .after	jsr nextname16
  1003  ac92 a90000             	lda #0
  1004  ac95 2a                 	rol
  1005  ac96 85aa               	sta w3			; more
  1006  ac98 a5a8               	lda w2
  1007  ac9a d00c               	bne .found
  1008  ac9c a5aa               	lda w3
  1009  ac9e f004               	beq +
  1010  aca0 a94400             	lda #$44
  1011  aca3 60                 	rts
  1012  aca4 a94600             +	lda #$46
  1013  aca7 60                 	rts
  1014  aca8 a5aa               .found	lda w3
  1015  acaa d001               	bne +
  1016  acac 60                 	rts			; (A = 0)
  1017  acad adcc1a             +	lda ENT			; a file in the middle of the path?
  1018  acb0 29f000             	and #$00f0
  1019  acb3 c9d000             	cmp #$00d0
  1020  acb6 f004               	beq +
  1021  acb8 a94400             	lda #$44
  1022  acbb 60                 	rts
  1023  acbc addd1a             +	lda ENT+$11
  1024  acbf 852e               	sta r_dirkey
  1025  acc1 4c28ac             	jmp .loop
  1026                          
  1027                          	!zone isopen
  1028                          isopen				; is the entry r_dev/r_block/r_entno open? throws E_OPEN ($50)
  1029  acc4 a20000             	ldx #0
  1030  acc7 bd0019             .l	lda FCBT+F_USED,x
  1031  acca 29ff00             	and #$00ff
  1032  accd f021               	beq .next
  1033  accf bd0119             	lda FCBT+F_DEV,x
  1034  acd2 29ff00             	and #$00ff
  1035  acd5 c52a               	cmp r_dev
  1036  acd7 d017               	bne .next
  1037  acd9 bd0c19             	lda FCBT+F_DIRBLK,x
  1038  acdc c530               	cmp r_block
  1039  acde d010               	bne .next
  1040  ace0 bd0719             	lda FCBT+F_ENTNO,x
  1041  ace3 29ff00             	and #$00ff
  1042  ace6 c532               	cmp r_entno
  1043  ace8 d006               	bne .next
  1044  acea a95000             	lda #$50
  1045  aced 4c07a8             	jmp throw
  1046  acf0 8a                 .next	txa
  1047  acf1 18                 	clc
  1048  acf2 692000             	adc #32
  1049  acf5 aa                 	tax
  1050  acf6 e00001             	cpx #256
  1051  acf9 d0cc               	bne .l
  1052  acfb 60                 	rts
  1053                          
  1054                          ; ---------------------------------------------------------------- the bitmap
  1055                          
  1056                          	!zone volinfo
  1057                          volinfo				; io_dev's bitmap block and size -> vb_bm, vb_total. Block 2 into
  1058  acfc a90200             	lda #2			; VBLK; E_NOTPRODOS ($52) if it isn't a ProDOS volume
  1059  acff 2008aa             	jsr rd_vblk
  1060  ad02 a90017             	lda #VBLK
  1061  ad05 201cab             	jsr isvolhdr
  1062  ad08 b006               	bcs +
  1063  ad0a a95200             	lda #$52
  1064  ad0d 4c07a8             	jmp throw
  1065  ad10 ad2717             +	lda VBLK+4+$23
  1066  ad13 8526               	sta vb_bm
  1067  ad15 ad2917             	lda VBLK+4+$25
  1068  ad18 8528               	sta vb_total
  1069  ad1a 60                 	rts
  1070                          
  1071                          	!zone nbitmap
  1072                          nbitmap				; A = the number of bitmap blocks: (vb_total + 4095) / 4096
  1073  ad1b a528               	lda vb_total
  1074  ad1d 18                 	clc
  1075  ad1e 69ff0f             	adc #$0fff
  1076  ad21 6a                 	ror
  1077  ad22 4a                 	lsr
  1078  ad23 4a                 	lsr
  1079  ad24 4a                 	lsr
  1080  ad25 4a                 	lsr
  1081  ad26 4a                 	lsr
  1082  ad27 4a                 	lsr
  1083  ad28 4a                 	lsr
  1084  ad29 4a                 	lsr
  1085  ad2a 4a                 	lsr
  1086  ad2b 4a                 	lsr
  1087  ad2c 4a                 	lsr
  1088  ad2d 60                 	rts
  1089                          
  1090                          	!zone alloc
  1091                          alloc				; allocate a block of io_dev (zeroed on the disk): A = it.
  1092  ad2e 20fcac             	jsr volinfo		; E_DISKFULL ($48) if there's none
  1093  ad31 201bad             	jsr nbitmap
  1094  ad34 853a               	sta t3
  1095  ad36 643c               	stz t4			; k: the bitmap block
  1096  ad38 a53c               .k	lda t4
  1097  ad3a c53a               	cmp t3
  1098  ad3c b074               	bcs .full
  1099  ad3e 18                 	clc
  1100  ad3f 6526               	adc vb_bm
  1101  ad41 20f8a9             	jsr rd_blk2
  1102  ad44 a00000             	ldy #0
  1103  ad47 b90015             .i	lda BLK2,y
  1104  ad4a 29ff00             	and #$00ff
  1105  ad4d d00a               	bne .found
  1106  ad4f c8                 	iny
  1107  ad50 c00002             	cpy #512
  1108  ad53 d0f2               	bne .i
  1109  ad55 e63c               	inc t4
  1110  ad57 80df               	bra .k
  1111  ad59 a20000             .found	ldx #0			; the first free block in this byte
  1112                          	+A8

; ******** macro from mli816c.a
   159  ad5c e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1113  ad5e 0a                 -	asl
  1114  ad5f b003               	bcs +
  1115  ad61 e8                 	inx
  1116  ad62 80fa               	bra -
  1117                          +	+A16

; ******** macro from mli816c.a
   163  ad64 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1118  ad66 8636               	stx t1
  1119  ad68 a53c               	lda t4			; b = k * 4096 + i * 8 + bit
  1120  ad6a eb                 	xba
  1121  ad6b 2900ff             	and #$ff00
  1122  ad6e 0a                 	asl
  1123  ad6f 0a                 	asl
  1124  ad70 0a                 	asl
  1125  ad71 0a                 	asl
  1126  ad72 8538               	sta t2
  1127  ad74 98                 	tya
  1128  ad75 0a                 	asl
  1129  ad76 0a                 	asl
  1130  ad77 0a                 	asl
  1131  ad78 18                 	clc
  1132  ad79 6538               	adc t2
  1133  ad7b 6536               	adc t1
  1134  ad7d 8538               	sta t2
  1135  ad7f c528               	cmp vb_total
  1136  ad81 b035               	bcs .bad		; a free bit past the end: a damaged bitmap
  1137  ad83 c90600             	cmp #6			; (or for a boot, volume directory or bitmap block)
  1138  ad86 9030               	bcc .bad
  1139  ad88 38                 	sec
  1140  ad89 e526               	sbc vb_bm
  1141  ad8b c53a               	cmp t3
  1142  ad8d 9029               	bcc .bad
  1143                          	+A8

; ******** macro from mli816c.a
   159  ad8f e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1144  ad91 bf90a81d           	lda CBL+bitmask,x
  1145  ad95 49ff               	eor #$ff
  1146  ad97 390015             	and BLK2,y
  1147  ad9a 990015             	sta BLK2,y
  1148                          	+A16

; ******** macro from mli816c.a
   163  ad9d c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1149  ad9f a53c               	lda t4
  1150  ada1 18                 	clc
  1151  ada2 6526               	adc vb_bm
  1152  ada4 2000aa             	jsr wr_blk2
  1153  ada7 2006a9             	jsr zblk2
  1154  adaa a538               	lda t2
  1155  adac 2000aa             	jsr wr_blk2
  1156  adaf a538               	lda t2
  1157  adb1 60                 	rts
  1158  adb2 a94800             .full	lda #$48
  1159  adb5 4c07a8             	jmp throw
  1160  adb8 a95a00             .bad	lda #$5a
  1161  adbb 4c07a8             	jmp throw
  1162                          
  1163                          	!zone release
  1164                          release				; free block A of io_dev (0 is ignored: a sparse pointer).
  1165  adbe c90000             	cmp #0			; E_BADBLK ($5A, a damaged volume) for a block past the end, a
  1166  adc1 d001               	bne +			; boot or volume directory block (0-5) or a bitmap block
  1167  adc3 60                 	rts
  1168  adc4 8538               +	sta t2
  1169  adc6 20fcac             	jsr volinfo
  1170  adc9 a538               	lda t2
  1171  adcb c528               	cmp vb_total
  1172  adcd b047               	bcs .bad
  1173  adcf c90600             	cmp #6
  1174  add2 9042               	bcc .bad
  1175  add4 201bad             	jsr nbitmap
  1176  add7 853a               	sta t3
  1177  add9 a538               	lda t2
  1178  addb 38                 	sec
  1179  addc e526               	sbc vb_bm
  1180  adde c53a               	cmp t3
  1181  ade0 9034               	bcc .bad
  1182  ade2 a538               	lda t2
  1183  ade4 eb                 	xba
  1184  ade5 29ff00             	and #$00ff
  1185  ade8 4a                 	lsr
  1186  ade9 4a                 	lsr
  1187  adea 4a                 	lsr
  1188  adeb 4a                 	lsr
  1189  adec 18                 	clc
  1190  aded 6526               	adc vb_bm
  1191  adef 853a               	sta t3
  1192  adf1 20f8a9             	jsr rd_blk2
  1193  adf4 a538               	lda t2
  1194  adf6 29ff0f             	and #$0fff
  1195  adf9 4a                 	lsr
  1196  adfa 4a                 	lsr
  1197  adfb 4a                 	lsr
  1198  adfc a8                 	tay
  1199  adfd a538               	lda t2
  1200  adff 290700             	and #$0007
  1201  ae02 aa                 	tax
  1202                          	+A8

; ******** macro from mli816c.a
   159  ae03 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1203  ae05 bf90a81d           	lda CBL+bitmask,x
  1204  ae09 190015             	ora BLK2,y
  1205  ae0c 990015             	sta BLK2,y
  1206                          	+A16

; ******** macro from mli816c.a
   163  ae0f c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1207  ae11 a53a               	lda t3
  1208  ae13 4c00aa             	jmp wr_blk2
  1209  ae16 a95a00             .bad	lda #$5a
  1210  ae19 4c07a8             	jmp throw
  1211                          
  1212                          	!zone freecount
  1213                          freecount			; A = the number of free blocks on io_dev
  1214  ae1c 20fcac             	jsr volinfo
  1215  ae1f 6436               	stz t1			; n
  1216  ae21 a528               	lda vb_total
  1217  ae23 853c               	sta t4			; the blocks left to look at
  1218  ae25 f058               	beq .done
  1219  ae27 643a               	stz t3			; k
  1220  ae29 a53a               .k	lda t3
  1221  ae2b 18                 	clc
  1222  ae2c 6526               	adc vb_bm
  1223  ae2e 20f8a9             	jsr rd_blk2
  1224  ae31 a00000             	ldy #0
  1225  ae34 b90015             .byte	lda BLK2,y
  1226  ae37 29ff00             	and #$00ff
  1227  ae3a 8538               	sta t2
  1228  ae3c a53c               	lda t4			; a whole byte?
  1229  ae3e c90800             	cmp #8
  1230  ae41 901d               	bcc .bits
  1231  ae43 a538               	lda t2
  1232  ae45 f00d               	beq .none
  1233  ae47 c9ff00             	cmp #$00ff
  1234  ae4a d014               	bne .bits
  1235  ae4c a536               	lda t1
  1236  ae4e 18                 	clc
  1237  ae4f 690800             	adc #8
  1238  ae52 8536               	sta t1
  1239  ae54 a53c               .none	lda t4
  1240  ae56 38                 	sec
  1241  ae57 e90800             	sbc #8
  1242  ae5a 853c               	sta t4
  1243  ae5c f021               	beq .done
  1244  ae5e 8015               	bra .nextbyte
  1245  ae60 a20800             .bits	ldx #8
  1246  ae63 0638               .bit	asl t2
  1247  ae65 a538               	lda t2
  1248  ae67 890001             	bit #$0100
  1249  ae6a f002               	beq +
  1250  ae6c e636               	inc t1
  1251  ae6e c63c               +	dec t4
  1252  ae70 f00d               	beq .done
  1253  ae72 ca                 	dex
  1254  ae73 d0ee               	bne .bit
  1255                          .nextbyte
  1256  ae75 c8                 	iny
  1257  ae76 c00002             	cpy #512
  1258  ae79 d0b9               	bne .byte
  1259  ae7b e63a               	inc t3
  1260  ae7d 80aa               	bra .k
  1261  ae7f a536               .done	lda t1
  1262  ae81 60                 	rts
  1263                          
  1264                          ; ---------------------------------------------------------------- directories
  1265                          
  1266                          	!zone dircount
  1267                          dircount			; the file count in the header of directory A (key block) += X
  1268  ae82 85ae               	sta w5			; (reads the key block into BLK)
  1269  ae84 86b0               	stx w6
  1270  ae86 20eea9             	jsr rd_blk
  1271  ae89 ad2513             	lda BLK+4+$21
  1272  ae8c 18                 	clc
  1273  ae8d 65b0               	adc w6
  1274  ae8f 8d2513             	sta BLK+4+$21
  1275  ae92 a5ae               	lda w5
  1276  ae94 4cf3a9             	jmp wr_blk
  1277                          
  1278                          ; freeslot: a free entry slot in directory r_dirkey, adding a block to it if it's full (not
  1279                          ; the volume directory: E_VOLFULL $49) -> r_block/r_entno
  1280                          	!zone freeslot
  1281                          freeslot
  1282  ae97 a530               	lda r_block
  1283  ae99 f001               	beq +
  1284  ae9b 60                 	rts
  1285  ae9c a52e               +	lda r_dirkey
  1286  ae9e c90200             	cmp #2
  1287  aea1 d006               	bne +
  1288  aea3 a94900             	lda #$49
  1289  aea6 4c07a8             	jmp throw
  1290  aea9 85a4               +	sta w0			; its last block
  1291  aeab 20fcac             	jsr volinfo
  1292  aeae 64ac               	stz w4			; (the previous one)
  1293  aeb0 a5a4               -	lda w0
  1294  aeb2 a6ac               	ldx w4
  1295  aeb4 20ceab             	jsr dirread
  1296  aeb7 ad0213             	lda BLK+2
  1297  aeba f008               	beq +
  1298  aebc a6a4               	ldx w0
  1299  aebe 86ac               	stx w4
  1300  aec0 85a4               	sta w0
  1301  aec2 80ec               	bra -
  1302  aec4 202ead             +	jsr alloc
  1303  aec7 85a6               	sta w1			; nb
  1304  aec9 a5a4               	lda w0
  1305  aecb 20eea9             	jsr rd_blk
  1306  aece a5a6               	lda w1
  1307  aed0 8d0213             	sta BLK+2
  1308  aed3 a5a4               	lda w0
  1309  aed5 20f3a9             	jsr wr_blk
  1310  aed8 20fba8             	jsr zblk
  1311  aedb a5a4               	lda w0
  1312  aedd 8d0013             	sta BLK
  1313  aee0 a5a6               	lda w1
  1314  aee2 20f3a9             	jsr wr_blk
  1315  aee5 a52e               	lda r_dirkey		; the directory grew: its entry in its parent (the header says
  1316  aee7 20eea9             	jsr rd_blk		; where)
  1317  aeea ad2713             	lda BLK+4+$23
  1318  aeed 85a8               	sta w2			; pblock
  1319  aeef ad2913             	lda BLK+4+$25
  1320  aef2 29ff00             	and #$00ff
  1321  aef5 85aa               	sta w3			; pent
  1322  aef7 a5a8               	lda w2			; (where the header says its entry is: damaged if that
  1323  aef9 20aeab             	jsr dirok		; can't be)
  1324  aefc a5aa               	lda w3
  1325  aefe f034               	beq .bad
  1326  af00 c90e00             	cmp #14
  1327  af03 b02f               	bcs .bad
  1328  af05 a5a8               	lda w2
  1329  af07 20eea9             	jsr rd_blk
  1330  af0a a90013             	lda #BLK
  1331  af0d a6aa               	ldx w3
  1332  af0f 2098a8             	jsr setep
  1333  af12 a01300             	ldy #$13
  1334  af15 b122               	lda (ep),y
  1335  af17 1a                 	inc
  1336  af18 9122               	sta (ep),y
  1337  af1a a01600             	ldy #$16		; the EOF (3 bytes at $15) + 512
  1338  af1d b122               	lda (ep),y
  1339  af1f 18                 	clc
  1340  af20 690200             	adc #2
  1341  af23 9122               	sta (ep),y
  1342  af25 a5a8               	lda w2
  1343  af27 20f3a9             	jsr wr_blk
  1344  af2a a5a6               	lda w1
  1345  af2c 8530               	sta r_block
  1346  af2e a90100             	lda #1
  1347  af31 8532               	sta r_entno
  1348  af33 60                 	rts
  1349  af34 a95a00             .bad	lda #$5a
  1350  af37 4c07a8             	jmp throw
  1351                          
  1352                          ; ---------------------------------------------------------------- CREATE, DESTROY, RENAME
  1353                          
  1354                          	!zone c_create
  1355                          c_create			; $C0: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1356  af3a a00100             	ldy #1			; +8 storage_type, +9 create_date, +11 create_time
  1357  af3d a21000             	ldx #pp
  1358  af40 2068a8             	jsr getptr
  1359  af43 2045aa             	jsr fullpath
  1360  af46 20e4ab             	jsr lookup
  1361  af49 d004               	bne +
  1362  af4b a94700             	lda #$47		; (the volume itself too)
  1363  af4e 60                 	rts
  1364  af4f c94600             +	cmp #$46
  1365  af52 f001               	beq +
  1366  af54 60                 	rts
  1367  af55 a00800             +	ldy #8
  1368  af58 b70c               	lda [parm],y
  1369  af5a 29ff00             	and #$00ff
  1370  af5d 85b8               	sta v0			; storage type
  1371  af5f c90100             	cmp #$01
  1372  af62 f009               	beq +
  1373  af64 c90d00             	cmp #$0d
  1374  af67 f004               	beq +
  1375  af69 a94b00             	lda #$4b
  1376  af6c 60                 	rts
  1377  af6d 2097ae             +	jsr freeslot
  1378  af70 202ead             	jsr alloc
  1379  af73 85ba               	sta v1			; key
  1380  af75 a00900             	ldy #9
  1381  af78 b70c               	lda [parm],y
  1382  af7a f00b               	beq .now
  1383  af7c 85a0               	sta when
  1384  af7e a00b00             	ldy #11
  1385  af81 b70c               	lda [parm],y
  1386  af83 85a2               	sta when+2
  1387  af85 8003               	bra +
  1388  af87 2038a9             .now	jsr stamp
  1389  af8a a5b8               +	lda v0
  1390  af8c c90d00             	cmp #$0d
  1391  af8f d052               	bne .entry
  1392  af91 20fba8             	jsr zblk		; the new directory's key block: its header
  1393  af94 a90013             	lda #BLK
  1394  af97 a20100             	ldx #1
  1395  af9a 2098a8             	jsr setep
  1396  af9d a01800             	ldy #$18
  1397  afa0 20f0a8             	jsr putwhen
  1398  afa3 a530               	lda r_block
  1399  afa5 a02300             	ldy #$23
  1400  afa8 9122               	sta (ep),y
  1401                          	+A8

; ******** macro from mli816c.a
   159  afaa e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1402  afac a570               	lda rname
  1403  afae 09e0               	ora #$e0
  1404  afb0 9222               	sta (ep)
  1405  afb2 a01000             	ldy #$10
  1406  afb5 a975               	lda #$75
  1407  afb7 9122               	sta (ep),y
  1408  afb9 a01e00             	ldy #$1e
  1409  afbc a9c3               	lda #$c3
  1410  afbe 9122               	sta (ep),y
  1411  afc0 c8                 	iny
  1412  afc1 a927               	lda #$27
  1413  afc3 9122               	sta (ep),y
  1414  afc5 c8                 	iny
  1415  afc6 a90d               	lda #$0d
  1416  afc8 9122               	sta (ep),y
  1417  afca a02500             	ldy #$25
  1418  afcd a532               	lda r_entno
  1419  afcf 9122               	sta (ep),y
  1420  afd1 c8                 	iny
  1421  afd2 a927               	lda #$27
  1422  afd4 9122               	sta (ep),y
  1423                          	+A16

; ******** macro from mli816c.a
   163  afd6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1424  afd8 a27000             	ldx #rname
  1425  afdb 20d8a8             	jsr putname
  1426  afde a5ba               	lda v1
  1427  afe0 20f3a9             	jsr wr_blk
  1428  afe3 a530               .entry	lda r_block		; the entry
  1429  afe5 20eea9             	jsr rd_blk
  1430  afe8 a90013             	lda #BLK
  1431  afeb a632               	ldx r_entno
  1432  afed 2098a8             	jsr setep
  1433  aff0 20baa8             	jsr zent
  1434  aff3 a27000             	ldx #rname
  1435  aff6 20d8a8             	jsr putname
  1436                          	+A8

; ******** macro from mli816c.a
   159  aff9 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1437  affb a5b8               	lda v0
  1438  affd 0a                 	asl
  1439  affe 0a                 	asl
  1440  afff 0a                 	asl
  1441  b000 0a                 	asl
  1442  b001 0570               	ora rname
  1443  b003 9222               	sta (ep)
  1444  b005 a90f               	lda #$0f
  1445  b007 a6b8               	ldx v0
  1446  b009 e00d00             	cpx #$0d
  1447  b00c f005               	beq +
  1448  b00e a00500             	ldy #5
  1449  b011 b70c               	lda [parm],y
  1450  b013 a01000             +	ldy #$10
  1451  b016 9122               	sta (ep),y
  1452  b018 a00400             	ldy #4
  1453  b01b b70c               	lda [parm],y
  1454  b01d a01e00             	ldy #$1e
  1455  b020 9122               	sta (ep),y
  1456                          	+A16

; ******** macro from mli816c.a
   163  b022 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1457  b024 a5ba               	lda v1
  1458  b026 a01100             	ldy #$11
  1459  b029 9122               	sta (ep),y
  1460  b02b a90100             	lda #1
  1461  b02e a01300             	ldy #$13
  1462  b031 9122               	sta (ep),y
  1463  b033 a90000             	lda #0
  1464  b036 a6b8               	ldx v0
  1465  b038 e00d00             	cpx #$0d
  1466  b03b d003               	bne +
  1467  b03d a90002             	lda #$0200
  1468  b040 a01500             +	ldy #$15
  1469  b043 9122               	sta (ep),y
  1470  b045 a01800             	ldy #$18
  1471  b048 20f0a8             	jsr putwhen
  1472  b04b a00600             	ldy #6
  1473  b04e b70c               	lda [parm],y
  1474  b050 a01f00             	ldy #$1f
  1475  b053 9122               	sta (ep),y
  1476  b055 a02100             	ldy #$21
  1477  b058 20f0a8             	jsr putwhen
  1478  b05b a52e               	lda r_dirkey
  1479  b05d a02500             	ldy #$25
  1480  b060 9122               	sta (ep),y
  1481  b062 a530               	lda r_block
  1482  b064 20f3a9             	jsr wr_blk
  1483  b067 a52e               	lda r_dirkey
  1484  b069 a20100             	ldx #1
  1485  b06c 2082ae             	jsr dircount
  1486  b06f a90000             	lda #0
  1487  b072 60                 	rts
  1488                          
  1489                          ; freefile: free every block of the file (or directory) whose entry is ENT. (prodos.c keeps
  1490                          ; a tree's master index in a block of its own; here it's read again for each index block)
  1491                          	!zone freefile
  1492                          freefile
  1493  b073 20fcac             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  1494  b076 addd1a             	lda ENT+$11
  1495  b079 85a4               	sta w0			; key
  1496  b07b adcc1a             	lda ENT
  1497  b07e 29f000             	and #$00f0
  1498  b081 c9d000             	cmp #$00d0
  1499  b084 d01e               	bne .notdir
  1500  b086 64a8               	stz w2			; (the previous block)
  1501  b088 a5a4               .dir	lda w0
  1502  b08a d001               	bne +
  1503  b08c 60                 	rts
  1504  b08d a6a8               +	ldx w2
  1505  b08f 20ceab             	jsr dirread
  1506  b092 ad0213             	lda BLK+2
  1507  b095 85a6               	sta w1
  1508  b097 a5a4               	lda w0
  1509  b099 85a8               	sta w2
  1510  b09b 20bead             	jsr release
  1511  b09e a5a6               	lda w1
  1512  b0a0 85a4               	sta w0
  1513  b0a2 80e4               	bra .dir
  1514  b0a4 c91000             .notdir	cmp #$0010
  1515  b0a7 d005               	bne +
  1516  b0a9 a5a4               	lda w0
  1517  b0ab 4cbead             	jmp release
  1518  b0ae 85a8               +	sta w2			; storage type << 4
  1519  b0b0 a5a4               	lda w0
  1520  b0b2 c528               	cmp vb_total
  1521  b0b4 b06e               	bcs .bad
  1522  b0b6 64aa               	stz w3			; i
  1523  b0b8 a5a4               .i	lda w0
  1524  b0ba 85ac               	sta w4			; ib (a sapling: the key)
  1525  b0bc a5a8               	lda w2
  1526  b0be c93000             	cmp #$0030
  1527  b0c1 d020               	bne .have
  1528  b0c3 a5a4               	lda w0			; a tree: from the master index
  1529  b0c5 20eea9             	jsr rd_blk
  1530  b0c8 a6aa               	ldx w3
  1531  b0ca bd0013             	lda BLK,x
  1532  b0cd 29ff00             	and #$00ff
  1533  b0d0 85ac               	sta w4
  1534  b0d2 bd0014             	lda BLK+256,x
  1535  b0d5 29ff00             	and #$00ff
  1536  b0d8 eb                 	xba
  1537  b0d9 05ac               	ora w4
  1538  b0db 85ac               	sta w4
  1539  b0dd f02f               	beq .nexti
  1540  b0df c528               	cmp vb_total
  1541  b0e1 b041               	bcs .bad
  1542  b0e3 a5ac               .have	lda w4
  1543  b0e5 20eea9             	jsr rd_blk
  1544  b0e8 64ae               	stz w5			; j
  1545  b0ea a6ae               .j	ldx w5
  1546  b0ec bd0013             	lda BLK,x
  1547  b0ef 29ff00             	and #$00ff
  1548  b0f2 85b0               	sta w6
  1549  b0f4 bd0014             	lda BLK+256,x
  1550  b0f7 29ff00             	and #$00ff
  1551  b0fa eb                 	xba
  1552  b0fb 05b0               	ora w6
  1553  b0fd 20bead             	jsr release
  1554  b100 e6ae               	inc w5
  1555  b102 a5ae               	lda w5
  1556  b104 c90001             	cmp #256
  1557  b107 d0e1               	bne .j
  1558  b109 a5ac               	lda w4
  1559  b10b 20bead             	jsr release
  1560  b10e a5a8               .nexti	lda w2
  1561  b110 c93000             	cmp #$0030
  1562  b113 d00e               	bne .ret
  1563  b115 e6aa               	inc w3
  1564  b117 a5aa               	lda w3
  1565  b119 c98000             	cmp #128
  1566  b11c d09a               	bne .i
  1567  b11e a5a4               	lda w0
  1568  b120 4cbead             	jmp release
  1569  b123 60                 .ret	rts
  1570  b124 a95a00             .bad	lda #$5a
  1571  b127 4c07a8             	jmp throw
  1572                          
  1573                          	!zone c_destroy
  1574                          c_destroy			; $C1: +1 pathname
  1575  b12a a00100             	ldy #1
  1576  b12d a21000             	ldx #pp
  1577  b130 2068a8             	jsr getptr
  1578  b133 2045aa             	jsr fullpath
  1579  b136 20e4ab             	jsr lookup
  1580  b139 f001               	beq +
  1581  b13b 60                 	rts
  1582  b13c a52c               +	lda r_isvol
  1583  b13e d021               	bne .acc
  1584  b140 adea1a             	lda ENT+$1e
  1585  b143 298000             	and #$0080
  1586  b146 f019               	beq .acc
  1587  b148 20c4ac             	jsr isopen
  1588  b14b adcc1a             	lda ENT
  1589  b14e 29f000             	and #$00f0
  1590  b151 c9d000             	cmp #$00d0
  1591  b154 d00f               	bne .file
  1592  b156 addd1a             	lda ENT+$11
  1593  b159 20eea9             	jsr rd_blk
  1594  b15c ad2513             	lda BLK+4+$21
  1595  b15f f012               	beq .free
  1596  b161 a94e00             .acc	lda #$4e		; (a directory that isn't empty too)
  1597  b164 60                 	rts
  1598  b165 c91000             .file	cmp #$0010
  1599  b168 9005               	bcc .bst
  1600  b16a c94000             	cmp #$0040
  1601  b16d 9004               	bcc .free
  1602  b16f a94b00             .bst	lda #$4b
  1603  b172 60                 	rts
  1604  b173 2073b0             .free	jsr freefile
  1605  b176 a530               	lda r_block
  1606  b178 20eea9             	jsr rd_blk
  1607  b17b a90013             	lda #BLK
  1608  b17e a632               	ldx r_entno
  1609  b180 2098a8             	jsr setep
  1610                          	+A8

; ******** macro from mli816c.a
   159  b183 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1611  b185 a900               	lda #0
  1612  b187 9222               	sta (ep)
  1613                          	+A16

; ******** macro from mli816c.a
   163  b189 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1614  b18b a530               	lda r_block
  1615  b18d 20f3a9             	jsr wr_blk
  1616  b190 a52e               	lda r_dirkey
  1617  b192 a2ffff             	ldx #$ffff
  1618  b195 2082ae             	jsr dircount
  1619  b198 a90000             	lda #0
  1620  b19b 60                 	rts
  1621                          
  1622                          	!zone c_rename
  1623                          c_rename			; $C2: +1 pathname, +4 new_pathname
  1624  b19c a00100             	ldy #1
  1625  b19f a21000             	ldx #pp
  1626  b1a2 2068a8             	jsr getptr
  1627  b1a5 2045aa             	jsr fullpath
  1628  b1a8 a24000             	ldx #64			; OLD = PATH
  1629  b1ab bd441a             -	lda PATH,x
  1630  b1ae 9d881a             	sta OLD,x
  1631  b1b1 ca                 	dex
  1632  b1b2 ca                 	dex
  1633  b1b3 10f6               	bpl -
  1634  b1b5 a00400             	ldy #4
  1635  b1b8 a21000             	ldx #pp
  1636  b1bb 2068a8             	jsr getptr
  1637  b1be 2045aa             	jsr fullpath
  1638  b1c1 64b8               	stz v0
  1639  b1c3 64ba               	stz v1
  1640                          	+AXY8			;

; ******** macro from mli816c.a
   167  b1c5 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  1640                           the same directory: everything up to the last / must match
  1641  b1c7 ae881a             	ldx OLD
  1642  b1ca bd881a             -	lda OLD,x
  1643  b1cd c92f               	cmp #'/'
  1644  b1cf f003               	beq +
  1645  b1d1 ca                 	dex
  1646  b1d2 80f6               	bra -
  1647  b1d4 86b8               +	stx v0			; lo
  1648  b1d6 ae441a             	ldx PATH
  1649  b1d9 bd441a             -	lda PATH,x
  1650  b1dc c92f               	cmp #'/'
  1651  b1de f003               	beq +
  1652  b1e0 ca                 	dex
  1653  b1e1 80f6               	bra -
  1654  b1e3 86ba               +	stx v1			; ln
  1655  b1e5 e4b8               	cpx v0
  1656  b1e7 d028               	bne .bad8
  1657  b1e9 bd881a             -	lda OLD,x
  1658  b1ec dd441a             	cmp PATH,x
  1659  b1ef d020               	bne .bad8
  1660  b1f1 ca                 	dex
  1661  b1f2 d0f5               	bne -
  1662                          	+AXY16

; ******** macro from mli816c.a
   172  b1f4 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1663  b1f6 20e4ab             	jsr lookup
  1664  b1f9 d004               	bne +
  1665  b1fb a94700             	lda #$47
  1666  b1fe 60                 	rts
  1667  b1ff c94600             +	cmp #$46
  1668  b202 f013               	beq .ok
  1669  b204 c94500             	cmp #$45
  1670  b207 d007               	bne .ret
  1671  b209 a6b8               	ldx v0
  1672  b20b e00100             	cpx #1
  1673  b20e f007               	beq .ok
  1674  b210 60                 .ret	rts
  1675                          .bad8	+AXY16

; ******** macro from mli816c.a
   172  b211 c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1676  b213 a94000             	lda #$40
  1677  b216 60                 	rts
  1678                          .ok	+AXY8			;

; ******** macro from mli816c.a
   167  b217 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  1678                           newname = what's after the last /
  1679  b219 a6ba               	ldx v1
  1680  b21b a000               	ldy #0
  1681  b21d ec441a             -	cpx PATH
  1682  b220 f00a               	beq +
  1683  b222 e8                 	inx
  1684  b223 c8                 	iny
  1685  b224 bd441a             	lda PATH,x
  1686  b227 998011             	sta DPB+newname,y
  1687  b22a 80f1               	bra -
  1688  b22c 8480               +	sty newname
  1689                          	+AXY16

; ******** macro from mli816c.a
   172  b22e c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1690  b230 a24000             	ldx #64			; PATH = OLD
  1691  b233 bd881a             -	lda OLD,x
  1692  b236 9d441a             	sta PATH,x
  1693  b239 ca                 	dex
  1694  b23a ca                 	dex
  1695  b23b 10f6               	bpl -
  1696  b23d 20e4ab             	jsr lookup
  1697  b240 f001               	beq +
  1698  b242 60                 	rts
  1699  b243 a52c               +	lda r_isvol
  1700  b245 d003               	bne +
  1701  b247 4c10b3             	jmp .file
  1702  b24a 64bc               +	stz v2			; the volume's name. If the prefix is on this volume, it gets
  1703  b24c ad881a             	lda OLD			; the new name ($40 if that would make it too long): v2 = its
  1704  b24f 29ff00             	and #$00ff		; new length (0: not on it)
  1705  b252 3a                 	dec
  1706  b253 85be               	sta v3			; on: the old name's length
  1707  b255 1a                 	inc
  1708  b256 1a                 	inc
  1709  b257 85c0               	sta v4
  1710  b259 ad001a             	lda PREFIX
  1711  b25c 29ff00             	and #$00ff
  1712  b25f c5c0               	cmp v4
  1713  b261 903a               	bcc .np			; shorter than "/NAME/"
  1714                          	+AXY8

; ******** macro from mli816c.a
   167  b263 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  1715  b265 a201               	ldx #1
  1716  b267 bd001a             -	lda PREFIX,x		; "/NAME"
  1717  b26a dd881a             	cmp OLD,x
  1718  b26d d02c               	bne .np8
  1719  b26f e8                 	inx
  1720  b270 e4c0               	cpx v4
  1721  b272 d0f3               	bne -
  1722  b274 bd001a             	lda PREFIX,x
  1723  b277 c92f               	cmp #'/'
  1724  b279 d020               	bne .np8
  1725                          	+AXY16

; ******** macro from mli816c.a
   172  b27b c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1726  b27d ad001a             	lda PREFIX
  1727  b280 29ff00             	and #$00ff
  1728  b283 38                 	sec
  1729  b284 e5be               	sbc v3
  1730  b286 85bc               	sta v2
  1731  b288 a580               	lda newname
  1732  b28a 29ff00             	and #$00ff
  1733  b28d 18                 	clc
  1734  b28e 65bc               	adc v2
  1735  b290 85bc               	sta v2
  1736  b292 c94100             	cmp #65
  1737  b295 9006               	bcc .np
  1738  b297 a94000             	lda #$40
  1739  b29a 60                 	rts
  1740                          .np8	+AXY16

; ******** macro from mli816c.a
   172  b29b c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1741  b29d a90200             .np	lda #2
  1742  b2a0 20eea9             	jsr rd_blk
  1743  b2a3 a90013             	lda #BLK
  1744  b2a6 a20100             	ldx #1
  1745  b2a9 2098a8             	jsr setep
  1746  b2ac 20c9a8             	jsr clrname
  1747                          	+A8

; ******** macro from mli816c.a
   159  b2af e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1748  b2b1 a580               	lda newname
  1749  b2b3 09f0               	ora #$f0
  1750  b2b5 9222               	sta (ep)
  1751                          	+A16

; ******** macro from mli816c.a
   163  b2b7 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1752  b2b9 a28000             	ldx #newname
  1753  b2bc 20d8a8             	jsr putname
  1754  b2bf a90200             	lda #2
  1755  b2c2 20f3a9             	jsr wr_blk
  1756  b2c5 a5bc               	lda v2
  1757  b2c7 f043               	beq .vx
  1758                          	+AXY8			;

; ******** macro from mli816c.a
   167  b2c9 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  1758                           the prefix: "/" new name, then what followed the old name
  1759  b2cb ad001a             	lda PREFIX		; (by way of BLK)
  1760  b2ce 38                 	sec
  1761  b2cf e5be               	sbc v3
  1762  b2d1 3a                 	dec
  1763  b2d2 85c0               	sta v4			; its length
  1764  b2d4 a6be               	ldx v3
  1765  b2d6 a000               	ldy #0
  1766  b2d8 c4c0               -	cpy v4
  1767  b2da f00a               	beq +
  1768  b2dc bd021a             	lda PREFIX+2,x
  1769  b2df 990013             	sta BLK,y
  1770  b2e2 e8                 	inx
  1771  b2e3 c8                 	iny
  1772  b2e4 80f2               	bra -
  1773  b2e6 a200               +	ldx #0
  1774  b2e8 e480               -	cpx newname
  1775  b2ea f009               	beq +
  1776  b2ec bd8111             	lda DPB+newname+1,x
  1777  b2ef 9d021a             	sta PREFIX+2,x
  1778  b2f2 e8                 	inx
  1779  b2f3 80f3               	bra -
  1780  b2f5 a000               +	ldy #0
  1781  b2f7 c4c0               -	cpy v4
  1782  b2f9 f00a               	beq +
  1783  b2fb b90013             	lda BLK,y
  1784  b2fe 9d021a             	sta PREFIX+2,x
  1785  b301 e8                 	inx
  1786  b302 c8                 	iny
  1787  b303 80f2               	bra -
  1788  b305 a5bc               +	lda v2
  1789  b307 8d001a             	sta PREFIX
  1790                          	+AXY16

; ******** macro from mli816c.a
   172  b30a c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  1791  b30c a90000             .vx	lda #0
  1792  b30f 60                 	rts
  1793  b310 adea1a             .file	lda ENT+$1e
  1794  b313 294000             	and #$0040
  1795  b316 d004               	bne +
  1796  b318 a94e00             	lda #$4e
  1797  b31b 60                 	rts
  1798  b31c 20c4ac             +	jsr isopen
  1799  b31f a530               	lda r_block
  1800  b321 20eea9             	jsr rd_blk
  1801  b324 a90013             	lda #BLK
  1802  b327 a632               	ldx r_entno
  1803  b329 2098a8             	jsr setep
  1804  b32c 20c9a8             	jsr clrname
  1805                          	+A8

; ******** macro from mli816c.a
   159  b32f e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1806  b331 b222               	lda (ep)
  1807  b333 29f0               	and #$f0
  1808  b335 0580               	ora newname
  1809  b337 9222               	sta (ep)
  1810                          	+A16

; ******** macro from mli816c.a
   163  b339 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1811  b33b a28000             	ldx #newname
  1812  b33e 20d8a8             	jsr putname
  1813  b341 a530               	lda r_block
  1814  b343 20f3a9             	jsr wr_blk
  1815  b346 adcc1a             	lda ENT
  1816  b349 29f000             	and #$00f0
  1817  b34c c9d000             	cmp #$00d0
  1818  b34f d029               	bne .done
  1819  b351 addd1a             	lda ENT+$11		; a directory's header carries its name too
  1820  b354 85bc               	sta v2
  1821  b356 20eea9             	jsr rd_blk
  1822  b359 a90013             	lda #BLK
  1823  b35c a20100             	ldx #1
  1824  b35f 2098a8             	jsr setep
  1825  b362 20c9a8             	jsr clrname
  1826                          	+A8

; ******** macro from mli816c.a
   159  b365 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1827  b367 a580               	lda newname
  1828  b369 09e0               	ora #$e0
  1829  b36b 9222               	sta (ep)
  1830                          	+A16

; ******** macro from mli816c.a
   163  b36d c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1831  b36f a28000             	ldx #newname
  1832  b372 20d8a8             	jsr putname
  1833  b375 a5bc               	lda v2
  1834  b377 20f3a9             	jsr wr_blk
  1835  b37a a90000             .done	lda #0
  1836  b37d 60                 	rts
  1837                          
  1838                          ; ---------------------------------------------------------------- file info
  1839                          
  1840                          	!zone c_getinfo
  1841                          c_getinfo			; $C4: +1 pathname, then (r) +4 access, +5 file_type, +6 aux_type,
  1842  b37e a00100             	ldy #1			; +8 storage_type, +9 blocks_used, +11 mod_date, +13 mod_time,
  1843  b381 a21000             	ldx #pp			; +15 create_date, +17 create_time
  1844  b384 2068a8             	jsr getptr
  1845  b387 2045aa             	jsr fullpath
  1846  b38a 20e4ab             	jsr lookup
  1847  b38d f001               	beq +
  1848  b38f 60                 	rts
  1849  b390 a20e00             +	ldx #14
  1850  b393 7490               -	stz info,x
  1851  b395 ca                 	dex
  1852  b396 ca                 	dex
  1853  b397 10fa               	bpl -
  1854                          	+A8

; ******** macro from mli816c.a
   159  b399 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1855  b39b adea1a             	lda ENT+$1e
  1856  b39e 8590               	sta info+0
  1857  b3a0 adcc1a             	lda ENT
  1858  b3a3 4a                 	lsr
  1859  b3a4 4a                 	lsr
  1860  b3a5 4a                 	lsr
  1861  b3a6 4a                 	lsr
  1862  b3a7 8594               	sta info+4
  1863                          	+A16

; ******** macro from mli816c.a
   163  b3a9 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1864  b3ab ade41a             	lda ENT+$18
  1865  b3ae 859b               	sta info+11
  1866  b3b0 ade61a             	lda ENT+$1a
  1867  b3b3 859d               	sta info+13
  1868  b3b5 a52c               	lda r_isvol
  1869  b3b7 f019               	beq .file
  1870  b3b9 201cae             	jsr freecount		; the volume: aux = its size, blocks used = what's in use
  1871  b3bc 85b8               	sta v0
  1872  b3be adf11a             	lda ENT+$25
  1873  b3c1 8592               	sta info+2
  1874  b3c3 38                 	sec
  1875  b3c4 e5b8               	sbc v0
  1876  b3c6 8595               	sta info+5
  1877                          	+A8

; ******** macro from mli816c.a
   159  b3c8 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1878  b3ca a90f               	lda #$0f
  1879  b3cc 8591               	sta info+1
  1880                          	+A16

; ******** macro from mli816c.a
   163  b3ce c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1881  b3d0 801d               	bra .out
  1882                          .file	+A8

; ******** macro from mli816c.a
   159  b3d2 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1883  b3d4 addc1a             	lda ENT+$10
  1884  b3d7 8591               	sta info+1
  1885                          	+A16

; ******** macro from mli816c.a
   163  b3d9 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1886  b3db adeb1a             	lda ENT+$1f
  1887  b3de 8592               	sta info+2
  1888  b3e0 addf1a             	lda ENT+$13
  1889  b3e3 8595               	sta info+5
  1890  b3e5 aded1a             	lda ENT+$21
  1891  b3e8 8597               	sta info+7
  1892  b3ea adef1a             	lda ENT+$23
  1893  b3ed 8599               	sta info+9
  1894                          .out	+A8

; ******** macro from mli816c.a
   159  b3ef e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1895  b3f1 a20000             	ldx #0
  1896  b3f4 a00400             	ldy #4
  1897  b3f7 b590               -	lda info,x
  1898  b3f9 970c               	sta [parm],y
  1899  b3fb e8                 	inx
  1900  b3fc c8                 	iny
  1901  b3fd c01300             	cpy #19
  1902  b400 d0f5               	bne -
  1903                          	+A16

; ******** macro from mli816c.a
   163  b402 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1904  b404 a90000             	lda #0
  1905  b407 60                 	rts
  1906                          
  1907                          	!zone c_setinfo
  1908                          c_setinfo			; $C3: +1 pathname, +4 access, +5 file_type, +6 aux_type,
  1909  b408 a00100             	ldy #1			; +8 null_field, +11 mod_date, +13 mod_time
  1910  b40b a21000             	ldx #pp
  1911  b40e 2068a8             	jsr getptr
  1912  b411 2045aa             	jsr fullpath
  1913  b414 20e4ab             	jsr lookup
  1914  b417 f001               	beq +
  1915  b419 60                 	rts
  1916  b41a a52c               +	lda r_isvol
  1917  b41c f01c               	beq .file
  1918  b41e a90200             	lda #2
  1919  b421 20eea9             	jsr rd_blk
  1920                          	+A8

; ******** macro from mli816c.a
   159  b424 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1921  b426 a00400             	ldy #4
  1922  b429 b70c               	lda [parm],y
  1923  b42b 8d2213             	sta BLK+4+$1e
  1924                          	+A16

; ******** macro from mli816c.a
   163  b42e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1925  b430 a90200             	lda #2
  1926  b433 20f3a9             	jsr wr_blk
  1927  b436 a90000             	lda #0
  1928  b439 60                 	rts
  1929  b43a a530               .file	lda r_block
  1930  b43c 20eea9             	jsr rd_blk
  1931  b43f a90013             	lda #BLK
  1932  b442 a632               	ldx r_entno
  1933  b444 2098a8             	jsr setep
  1934                          	+A8

; ******** macro from mli816c.a
   159  b447 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1935  b449 a00400             	ldy #4
  1936  b44c b70c               	lda [parm],y
  1937  b44e a01e00             	ldy #$1e
  1938  b451 9122               	sta (ep),y
  1939  b453 a00500             	ldy #5
  1940  b456 b70c               	lda [parm],y
  1941  b458 a01000             	ldy #$10
  1942  b45b 9122               	sta (ep),y
  1943                          	+A16

; ******** macro from mli816c.a
   163  b45d c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  1944  b45f a00600             	ldy #6
  1945  b462 b70c               	lda [parm],y
  1946  b464 a01f00             	ldy #$1f
  1947  b467 9122               	sta (ep),y
  1948  b469 a00b00             	ldy #11
  1949  b46c b70c               	lda [parm],y
  1950  b46e f00b               	beq .now
  1951  b470 85a0               	sta when
  1952  b472 a00d00             	ldy #13
  1953  b475 b70c               	lda [parm],y
  1954  b477 85a2               	sta when+2
  1955  b479 8003               	bra +
  1956  b47b 2038a9             .now	jsr stamp
  1957  b47e a02100             +	ldy #$21
  1958  b481 20f0a8             	jsr putwhen
  1959  b484 a530               	lda r_block
  1960  b486 20f3a9             	jsr wr_blk
  1961  b489 a90000             	lda #0
  1962  b48c 60                 	rts
  1963                          
  1964                          ; ---------------------------------------------------------------- ON_LINE, prefix
  1965                          
  1966                          	!zone c_online
  1967                          c_online			; $C5: +1 unit_num, +2 data_buffer
  1968  b48d a00200             	ldy #2
  1969  b490 a21400             	ldx #ubuf
  1970  b493 2068a8             	jsr getptr
  1971  b496 a00100             	ldy #1
  1972  b499 b70c               	lda [parm],y
  1973  b49b 29ff00             	and #$00ff
  1974  b49e 85b8               	sta v0			; unit
  1975  b4a0 c91100             	cmp #17
  1976  b4a3 9004               	bcc +
  1977  b4a5 a92800             	lda #$28
  1978  b4a8 60                 	rts
  1979  b4a9 64ba               +	stz v1			; first
  1980  b4ab a90f00             	lda #15
  1981  b4ae 85bc               	sta v2			; last
  1982  b4b0 a5b8               	lda v0
  1983  b4b2 f005               	beq +
  1984  b4b4 3a                 	dec
  1985  b4b5 85ba               	sta v1
  1986  b4b7 85bc               	sta v2
  1987  b4b9 64be               +	stz v3			; o
  1988  b4bb a5ba               .d	lda v1
  1989  b4bd 8518               	sta io_dev
  1990  b4bf a90200             	lda #2
  1991  b4c2 2010aa             	jsr rd_blk_nt
  1992  b4c5 85c0               	sta v4			; err
  1993                          	+A8

; ******** macro from mli816c.a
   159  b4c7 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  1994  b4c9 a4be               	ldy v3
  1995  b4cb a900               	lda #0
  1996  b4cd a21000             	ldx #16
  1997  b4d0 9714               -	sta [ubuf],y
  1998  b4d2 c8                 	iny
  1999  b4d3 ca                 	dex
  2000  b4d4 d0fa               	bne -
  2001  b4d6 a5ba               	lda v1
  2002  b4d8 0a                 	asl
  2003  b4d9 0a                 	asl
  2004  b4da 0a                 	asl
  2005  b4db 0a                 	asl
  2006  b4dc a4be               	ldy v3
  2007  b4de 9714               	sta [ubuf],y
  2008                          	+A16

; ******** macro from mli816c.a
   163  b4e0 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2009  b4e2 a5c0               	lda v4
  2010  b4e4 d00d               	bne .err
  2011  b4e6 a90013             	lda #BLK
  2012  b4e9 201cab             	jsr isvolhdr
  2013  b4ec b01e               	bcs .good
  2014  b4ee a95200             	lda #$52
  2015  b4f1 85c0               	sta v4
  2016  b4f3 a5b8               .err	lda v0
  2017  b4f5 f003               	beq +
  2018  b4f7 a5c0               	lda v4			; one device: its error
  2019  b4f9 60                 	rts
  2020  b4fa a5c0               +	lda v4
  2021  b4fc c92800             	cmp #$28
  2022  b4ff f047               	beq .next		; no volume file: nothing to say
  2023                          	+A8

; ******** macro from mli816c.a
   159  b501 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2024  b503 a4be               	ldy v3
  2025  b505 c8                 	iny
  2026  b506 9714               	sta [ubuf],y
  2027                          	+A16

; ******** macro from mli816c.a
   163  b508 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2028  b50a 8034               	bra .adv
  2029  b50c a90013             .good	lda #BLK
  2030  b50f a20100             	ldx #1
  2031  b512 2098a8             	jsr setep
  2032  b515 a00e00             	ldy #14
  2033  b518 b122               -	lda (ep),y
  2034  b51a 996011             	sta DPB+name,y
  2035  b51d 88                 	dey
  2036  b51e 88                 	dey
  2037  b51f 10f7               	bpl -
  2038                          	+A8

; ******** macro from mli816c.a
   159  b521 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2039  b523 a560               	lda name
  2040  b525 290f               	and #$0f
  2041  b527 8534               	sta t0
  2042  b529 a4be               	ldy v3
  2043  b52b 1714               	ora [ubuf],y
  2044  b52d 9714               	sta [ubuf],y
  2045  b52f c8                 	iny
  2046  b530 a20100             	ldx #1
  2047  b533 bd6011             -	lda DPB+name,x
  2048  b536 9714               	sta [ubuf],y
  2049  b538 e8                 	inx
  2050  b539 c8                 	iny
  2051  b53a c634               	dec t0
  2052  b53c d0f5               	bne -
  2053                          	+A16

; ******** macro from mli816c.a
   163  b53e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2054  b540 a5be               .adv	lda v3
  2055  b542 18                 	clc
  2056  b543 691000             	adc #16
  2057  b546 85be               	sta v3
  2058  b548 a5ba               .next	lda v1
  2059  b54a c5bc               	cmp v2
  2060  b54c f005               	beq +
  2061  b54e e6ba               	inc v1
  2062  b550 4cbbb4             	jmp .d
  2063  b553 a5b8               +	lda v0
  2064  b555 d007               	bne +
  2065  b557 a4be               	ldy v3			; the end: a record with bytes 0 and 1 both 0
  2066  b559 a90000             	lda #0
  2067  b55c 9714               	sta [ubuf],y
  2068  b55e a90000             +	lda #0
  2069  b561 60                 	rts
  2070                          
  2071                          	!zone c_setprefix
  2072                          c_setprefix			; $C6: +1 pathname (length 0: no prefix)
  2073  b562 a00100             	ldy #1
  2074  b565 a21000             	ldx #pp
  2075  b568 2068a8             	jsr getptr
  2076  b56b a710               	lda [pp]
  2077  b56d 29ff00             	and #$00ff
  2078  b570 d008               	bne +
  2079                          	+A8

; ******** macro from mli816c.a
   159  b572 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2080  b574 9c001a             	stz PREFIX
  2081                          	+A16

; ******** macro from mli816c.a
   163  b577 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2082  b579 60                 	rts			; (A = 0)
  2083  b57a 2045aa             +	jsr fullpath
  2084  b57d ad441a             	lda PATH		; with its final '/', at most 64
  2085  b580 29ff00             	and #$00ff
  2086  b583 c94000             	cmp #64
  2087  b586 9004               	bcc +
  2088  b588 a94000             	lda #$40
  2089  b58b 60                 	rts
  2090  b58c 20e4ab             +	jsr lookup
  2091  b58f f001               	beq +
  2092  b591 60                 	rts
  2093  b592 a52c               +	lda r_isvol
  2094  b594 d00f               	bne .ok
  2095  b596 adcc1a             	lda ENT
  2096  b599 29f000             	and #$00f0
  2097  b59c c9d000             	cmp #$00d0
  2098  b59f f004               	beq .ok
  2099  b5a1 a94b00             	lda #$4b
  2100  b5a4 60                 	rts
  2101                          .ok	+AXY8

; ******** macro from mli816c.a
   167  b5a5 e230                sep #$30
   168                           !as
   169                           !rs

; ******** Source: mli816c.a
  2102  b5a7 ae441a             	ldx PATH
  2103  b5aa bd441a             -	lda PATH,x
  2104  b5ad 9d001a             	sta PREFIX,x
  2105  b5b0 ca                 	dex
  2106  b5b1 10f7               	bpl -
  2107  b5b3 ae441a             	ldx PATH
  2108  b5b6 e8                 	inx
  2109  b5b7 a92f               	lda #'/'
  2110  b5b9 9d001a             	sta PREFIX,x
  2111  b5bc 8e001a             	stx PREFIX
  2112                          	+AXY16

; ******** macro from mli816c.a
   172  b5bf c230                rep #$30
   173                           !al
   174                           !rl

; ******** Source: mli816c.a
  2113  b5c1 a90000             	lda #0
  2114  b5c4 60                 	rts
  2115                          
  2116                          	!zone c_getprefix
  2117                          c_getprefix			; $C7: +1 data_buffer
  2118  b5c5 a00100             	ldy #1
  2119  b5c8 a21400             	ldx #ubuf
  2120  b5cb 2068a8             	jsr getptr
  2121  b5ce ad001a             	lda PREFIX
  2122  b5d1 29ff00             	and #$00ff
  2123  b5d4 85b8               	sta v0
  2124                          	+A8

; ******** macro from mli816c.a
   159  b5d6 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2125  b5d8 a00000             	ldy #0
  2126  b5db b9001a             -	lda PREFIX,y
  2127  b5de 9714               	sta [ubuf],y
  2128  b5e0 c4b8               	cpy v0
  2129  b5e2 f003               	beq +
  2130  b5e4 c8                 	iny
  2131  b5e5 80f4               	bra -
  2132                          +	+A16

; ******** macro from mli816c.a
   163  b5e7 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2133  b5e9 a90000             	lda #0
  2134  b5ec 60                 	rts
  2135                          
  2136                          ; ---------------------------------------------------------------- open files
  2137                          
  2138                          	!zone getfcb
  2139                          getfcb				; A = a ref_num: its FCB into f (curfcb, io_dev). Carry clear if
  2140  b5ed 29ff00             	and #$00ff		; there's no such open file
  2141  b5f0 f031               	beq .no
  2142  b5f2 c90900             	cmp #9
  2143  b5f5 b02c               	bcs .no
  2144  b5f7 3a                 	dec
  2145  b5f8 0a                 	asl
  2146  b5f9 0a                 	asl
  2147  b5fa 0a                 	asl
  2148  b5fb 0a                 	asl
  2149  b5fc 0a                 	asl
  2150  b5fd aa                 	tax
  2151  b5fe bd0019             	lda FCBT,x
  2152  b601 29ff00             	and #$00ff
  2153  b604 f01d               	beq .no
  2154  b606 8602               	stx curfcb
  2155  b608 a00000             	ldy #0
  2156  b60b bd0019             -	lda FCBT,x
  2157  b60e 994011             	sta DPB+f,y
  2158  b611 e8                 	inx
  2159  b612 e8                 	inx
  2160  b613 c8                 	iny
  2161  b614 c8                 	iny
  2162  b615 c02000             	cpy #32
  2163  b618 d0f1               	bne -
  2164  b61a a541               	lda f_dev
  2165  b61c 29ff00             	and #$00ff
  2166  b61f 8518               	sta io_dev
  2167  b621 38                 	sec
  2168  b622 60                 	rts
  2169  b623 18                 .no	clc
  2170  b624 60                 	rts
  2171                          
  2172                          	!zone putfcb
  2173                          putfcb				; f back into its slot (curfcb)
  2174  b625 a602               	ldx curfcb
  2175  b627 a00000             	ldy #0
  2176  b62a b94011             -	lda DPB+f,y
  2177  b62d 9d0019             	sta FCBT,x
  2178  b630 e8                 	inx
  2179  b631 e8                 	inx
  2180  b632 c8                 	iny
  2181  b633 c8                 	iny
  2182  b634 c02000             	cpy #32
  2183  b637 d0f1               	bne -
  2184  b639 60                 	rts
  2185                          
  2186                          	!zone reffcb
  2187                          reffcb				; the FCB of the ref_num at +1: E_BADREF ($43) if it isn't open
  2188  b63a a00100             	ldy #1
  2189  b63d b70c               	lda [parm],y
  2190  b63f 20edb5             	jsr getfcb
  2191  b642 b006               	bcs +
  2192  b644 a94300             	lda #$43
  2193  b647 4c07a8             	jmp throw
  2194  b64a 60                 +	rts
  2195                          
  2196                          	!zone c_open
  2197                          c_open				; $C8: +1 pathname, +4 io_buffer, +7 ref_num (r)
  2198  b64b a00100             	ldy #1
  2199  b64e a21000             	ldx #pp
  2200  b651 2068a8             	jsr getptr
  2201  b654 a00400             	ldy #4
  2202  b657 a21400             	ldx #ubuf
  2203  b65a 2068a8             	jsr getptr
  2204  b65d 2045aa             	jsr fullpath
  2205  b660 20e4ab             	jsr lookup
  2206  b663 f001               	beq +
  2207  b665 60                 	rts
  2208  b666 adcc1a             +	lda ENT
  2209  b669 29f000             	and #$00f0
  2210  b66c 4a                 	lsr
  2211  b66d 4a                 	lsr
  2212  b66e 4a                 	lsr
  2213  b66f 4a                 	lsr
  2214  b670 85b8               	sta v0			; st
  2215  b672 a52c               	lda r_isvol
  2216  b674 f00b               	beq +
  2217  b676 a90d00             	lda #$0d		; the volume directory: read like a directory
  2218  b679 85b8               	sta v0
  2219  b67b 6430               	stz r_block
  2220  b67d 6432               	stz r_entno
  2221  b67f 8015               	bra .chk
  2222  b681 a5b8               +	lda v0
  2223  b683 c90100             	cmp #$01
  2224  b686 900a               	bcc .bst
  2225  b688 c90400             	cmp #$04
  2226  b68b 9009               	bcc .chk
  2227  b68d c90d00             	cmp #$0d
  2228  b690 f004               	beq .chk
  2229  b692 a94b00             .bst	lda #$4b
  2230  b695 60                 	rts
  2231  b696 20c4ac             .chk	jsr isopen
  2232  b699 a20000             	ldx #0
  2233  b69c bd0019             -	lda FCBT,x
  2234  b69f 29ff00             	and #$00ff
  2235  b6a2 f00f               	beq .free
  2236  b6a4 8a                 	txa
  2237  b6a5 18                 	clc
  2238  b6a6 692000             	adc #32
  2239  b6a9 aa                 	tax
  2240  b6aa e00001             	cpx #256
  2241  b6ad d0ed               	bne -
  2242  b6af a94200             	lda #$42
  2243  b6b2 60                 	rts
  2244  b6b3 86ba               .free	stx v1
  2245  b6b5 a21e00             	ldx #30
  2246  b6b8 7440               -	stz f,x
  2247  b6ba ca                 	dex
  2248  b6bb ca                 	dex
  2249  b6bc 10fa               	bpl -
  2250                          	+A8

; ******** macro from mli816c.a
   159  b6be e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2251  b6c0 a901               	lda #1
  2252  b6c2 8540               	sta f_used
  2253  b6c4 a52a               	lda r_dev
  2254  b6c6 8541               	sta f_dev
  2255  b6c8 a5b8               	lda v0
  2256  b6ca 8542               	sta f_stor
  2257  b6cc adea1a             	lda ENT+$1e
  2258  b6cf 8543               	sta f_acc
  2259  b6d1 a532               	lda r_entno
  2260  b6d3 8547               	sta f_entno
  2261                          	+A16

; ******** macro from mli816c.a
   163  b6d5 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2262  b6d7 a530               	lda r_block
  2263  b6d9 854c               	sta f_dirblk
  2264  b6db a52c               	lda r_isvol
  2265  b6dd f014               	beq .file
  2266  b6df a90200             	lda #2
  2267  b6e2 8548               	sta f_key
  2268  b6e4 a90008             	lda #4*512
  2269  b6e7 854e               	sta f_eof
  2270                          	+A8

; ******** macro from mli816c.a
   159  b6e9 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2271  b6eb a901               	lda #$01		; (read only)
  2272  b6ed 8543               	sta f_acc
  2273                          	+A16

; ******** macro from mli816c.a
   163  b6ef c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2274  b6f1 8024               	bra .buf
  2275  b6f3 addd1a             .file	lda ENT+$11
  2276  b6f6 8548               	sta f_key
  2277  b6f8 addf1a             	lda ENT+$13
  2278  b6fb 854a               	sta f_bused
  2279  b6fd ade11a             	lda ENT+$15
  2280  b700 854e               	sta f_eof
  2281  b702 ade31a             	lda ENT+$17
  2282  b705 29ff00             	and #$00ff
  2283  b708 8550               	sta f_eof+2
  2284  b70a a5b8               	lda v0
  2285  b70c c90d00             	cmp #$0d
  2286  b70f d006               	bne .buf
  2287  b711 a9fd00             	lda #$fd		; directories are read only
  2288  b714 203bb7             	jsr dirtyand_acc
  2289  b717 a514               .buf	lda ubuf
  2290  b719 8556               	sta f_iobuf
  2291  b71b a516               	lda ubuf+2
  2292  b71d 8558               	sta f_iobuf+2
  2293  b71f a9ffff             	lda #$ffff
  2294  b722 855a               	sta f_datafb
  2295  b724 a5ba               	lda v1
  2296  b726 8502               	sta curfcb		; (the exit puts f in its slot)
  2297  b728 4a                 	lsr
  2298  b729 4a                 	lsr
  2299  b72a 4a                 	lsr
  2300  b72b 4a                 	lsr
  2301  b72c 4a                 	lsr
  2302  b72d 1a                 	inc
  2303                          	+A8

; ******** macro from mli816c.a
   159  b72e e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2304  b730 a00700             	ldy #7
  2305  b733 970c               	sta [parm],y
  2306                          	+A16

; ******** macro from mli816c.a
   163  b735 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2307  b737 a90000             	lda #0
  2308  b73a 60                 	rts
  2309                          	!zone dirtyand_acc
  2310                          dirtyand_acc			; f_acc &= A
  2311                          	+A8

; ******** macro from mli816c.a
   159  b73b e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2312  b73d 2543               	and f_acc
  2313  b73f 8543               	sta f_acc
  2314                          	+A16

; ******** macro from mli816c.a
   163  b741 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2315  b743 60                 	rts
  2316                          
  2317                          	!zone c_newline
  2318                          c_newline			; $C9: +1 ref_num, +2 enable_mask, +3 newline_char
  2319  b744 203ab6             	jsr reffcb
  2320  b747 a00200             	ldy #2
  2321  b74a b70c               	lda [parm],y
  2322  b74c 8544               	sta f_nlm		; (and f_nlc)
  2323  b74e a90000             	lda #0
  2324  b751 60                 	rts
  2325                          
  2326                          ; flushfcb: write f's buffers and its directory entry back if they've changed. Returns A = 0
  2327                          	!zone flushfcb
  2328                          flushfcb
  2329  b752 a541               	lda f_dev
  2330  b754 29ff00             	and #$00ff
  2331  b757 8518               	sta io_dev
  2332  b759 a546               	lda f_dirty
  2333  b75b 290100             	and #$0001
  2334  b75e f007               	beq +
  2335  b760 a55c               	lda f_datablk
  2336  b762 f003               	beq +
  2337  b764 2001b8             	jsr wrdata
  2338  b767 a9fe00             +	lda #$fe
  2339  b76a 201aa9             	jsr dirtyand
  2340  b76d a546               	lda f_dirty
  2341  b76f 290200             	and #$0002
  2342  b772 f00a               	beq +
  2343  b774 a55e               	lda f_idxblk
  2344  b776 f006               	beq +
  2345  b778 20efb7             	jsr fbuf_idx
  2346  b77b 20dba9             	jsr wrb
  2347  b77e a9fd00             +	lda #$fd
  2348  b781 201aa9             	jsr dirtyand
  2349  b784 a546               	lda f_dirty
  2350  b786 290400             	and #$0004
  2351  b789 f04f               	beq .ret
  2352  b78b a54c               	lda f_dirblk
  2353  b78d 20eea9             	jsr rd_blk
  2354  b790 a547               	lda f_entno
  2355  b792 29ff00             	and #$00ff
  2356  b795 aa                 	tax
  2357  b796 a90013             	lda #BLK
  2358  b799 2098a8             	jsr setep
  2359                          	+A8

; ******** macro from mli816c.a
   159  b79c e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2360  b79e b222               	lda (ep)
  2361  b7a0 290f               	and #$0f
  2362  b7a2 85b0               	sta w6
  2363  b7a4 a542               	lda f_stor
  2364  b7a6 0a                 	asl
  2365  b7a7 0a                 	asl
  2366  b7a8 0a                 	asl
  2367  b7a9 0a                 	asl
  2368  b7aa 05b0               	ora w6
  2369  b7ac 9222               	sta (ep)
  2370  b7ae a01700             	ldy #$17
  2371  b7b1 a550               	lda f_eof+2
  2372  b7b3 9122               	sta (ep),y
  2373                          	+A16

; ******** macro from mli816c.a
   163  b7b5 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2374  b7b7 a548               	lda f_key
  2375  b7b9 a01100             	ldy #$11
  2376  b7bc 9122               	sta (ep),y
  2377  b7be a54a               	lda f_bused
  2378  b7c0 a01300             	ldy #$13
  2379  b7c3 9122               	sta (ep),y
  2380  b7c5 a54e               	lda f_eof
  2381  b7c7 a01500             	ldy #$15
  2382  b7ca 9122               	sta (ep),y
  2383  b7cc 2038a9             	jsr stamp
  2384  b7cf a02100             	ldy #$21
  2385  b7d2 20f0a8             	jsr putwhen
  2386  b7d5 a54c               	lda f_dirblk
  2387  b7d7 20f3a9             	jsr wr_blk
  2388  b7da a9fb00             .ret	lda #$fb
  2389  b7dd 201aa9             	jsr dirtyand
  2390  b7e0 a90000             	lda #0
  2391  b7e3 60                 	rts
  2392                          
  2393                          	!zone fbuf_data
  2394                          fbuf_data			; io: block A of f's device, f's data buffer
  2395  b7e4 851a               	sta io_blk
  2396  b7e6 a556               	lda f_iobuf
  2397  b7e8 851c               	sta io_buf
  2398  b7ea a558               	lda f_iobuf+2
  2399  b7ec 851e               	sta io_buf+2
  2400  b7ee 60                 	rts
  2401                          	!zone fbuf_idx
  2402                          fbuf_idx			; io: block A of f's device, f's index buffer (data buffer + 512)
  2403  b7ef 851a               	sta io_blk
  2404  b7f1 a556               	lda f_iobuf
  2405  b7f3 18                 	clc
  2406  b7f4 690002             	adc #512
  2407  b7f7 851c               	sta io_buf
  2408  b7f9 a558               	lda f_iobuf+2
  2409  b7fb 690000             	adc #0
  2410  b7fe 851e               	sta io_buf+2
  2411  b800 60                 	rts
  2412                          	!zone wrdata
  2413                          wrdata				; write the data buffer to f_datablk
  2414  b801 a55c               	lda f_datablk
  2415  b803 20e4b7             	jsr fbuf_data
  2416  b806 4cdba9             	jmp wrb
  2417                          
  2418                          	!zone loadidx
  2419                          loadidx				; index block A into f's index buffer (writing the old one back first)
  2420  b809 c55e               	cmp f_idxblk
  2421  b80b d001               	bne +
  2422  b80d 60                 	rts
  2423  b80e 85b0               +	sta w6
  2424  b810 a546               	lda f_dirty
  2425  b812 290200             	and #$0002
  2426  b815 f00a               	beq +
  2427  b817 a55e               	lda f_idxblk
  2428  b819 f006               	beq +
  2429  b81b 20efb7             	jsr fbuf_idx
  2430  b81e 20dba9             	jsr wrb
  2431  b821 a9fd00             +	lda #$fd
  2432  b824 201aa9             	jsr dirtyand
  2433  b827 a5b0               	lda w6
  2434  b829 20efb7             	jsr fbuf_idx
  2435  b82c 20d2a9             	jsr rdb
  2436  b82f a5b0               	lda w6
  2437  b831 855e               	sta f_idxblk
  2438  b833 60                 	rts
  2439                          
  2440                          	!zone fileblock
  2441                          fileblock			; A = a new zeroed block for f (counted in its blocks used)
  2442  b834 202ead             	jsr alloc
  2443  b837 e64a               	inc f_bused
  2444  b839 48                 	pha
  2445  b83a a90400             	lda #$04
  2446  b83d 2011a9             	jsr dirtyor
  2447  b840 68                 	pla
  2448  b841 60                 	rts
  2449                          
  2450                          ; mapblock: mb = the disk block of file block fb (0 = sparse). alloc_f: allocate it (and
  2451                          ; any index blocks, growing the file's storage type) if it isn't there
  2452                          	!zone mapblock
  2453                          mapblock
  2454  b842 64b6               	stz mb
  2455  b844 20fcac             	jsr volinfo		; (vb_total: block numbers past it are a damaged volume)
  2456  b847 a548               	lda f_key
  2457  b849 f041               	beq .bad
  2458  b84b c528               	cmp vb_total
  2459  b84d b03d               	bcs .bad
  2460  b84f a542               	lda f_stor
  2461  b851 29ff00             	and #$00ff
  2462  b854 c90d00             	cmp #$0d
  2463  b857 d039               	bne .nd
  2464  b859 a548               	lda f_key		; a directory: follow the chain
  2465  b85b 85a6               	sta w1
  2466  b85d 20aeab             	jsr dirok
  2467  b860 64aa               	stz w3			; (the previous block)
  2468  b862 a5b2               	lda fb
  2469  b864 85a8               	sta w2
  2470  b866 a5a8               -	lda w2
  2471  b868 f01d               	beq +
  2472  b86a a5a6               	lda w1
  2473  b86c f019               	beq +
  2474  b86e c6a8               	dec w2
  2475  b870 a5a6               	lda w1
  2476  b872 a6aa               	ldx w3
  2477  b874 20ceab             	jsr dirread
  2478  b877 a5a6               	lda w1
  2479  b879 85aa               	sta w3
  2480  b87b ad0213             	lda BLK+2
  2481  b87e 85a6               	sta w1
  2482  b880 f0e4               	beq -
  2483  b882 20aeab             	jsr dirok
  2484  b885 80df               	bra -
  2485  b887 a5a6               +	lda w1
  2486  b889 85b6               	sta mb
  2487  b88b 60                 	rts
  2488  b88c a95a00             .bad	lda #$5a
  2489  b88f 4c07a8             	jmp throw
  2490  b892 a5b2               .nd	lda fb
  2491  b894 c90080             	cmp #128*256
  2492  b897 9006               	bcc +
  2493  b899 a94d00             	lda #$4d
  2494  b89c 4c07a8             	jmp throw
  2495  b89f a542               +	lda f_stor
  2496  b8a1 29ff00             	and #$00ff
  2497  b8a4 c90100             	cmp #$01
  2498  b8a7 d036               	bne .notseed
  2499  b8a9 a5b2               	lda fb
  2500  b8ab d005               	bne +
  2501  b8ad a548               	lda f_key
  2502  b8af 85b6               	sta mb
  2503  b8b1 60                 	rts
  2504  b8b2 a5b4               +	lda alloc_f
  2505  b8b4 d001               	bne +
  2506  b8b6 60                 	rts
  2507  b8b7 2034b8             +	jsr fileblock		; becomes a sapling: an index block with the old block first
  2508  b8ba 85aa               	sta w3
  2509  b8bc 2009b8             	jsr loadidx
  2510                          	+A8

; ******** macro from mli816c.a
   159  b8bf e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2511  b8c1 a00002             	ldy #512
  2512  b8c4 a548               	lda f_key
  2513  b8c6 9756               	sta [f_iobuf],y
  2514  b8c8 a00003             	ldy #768
  2515  b8cb a549               	lda f_key+1
  2516  b8cd 9756               	sta [f_iobuf],y
  2517  b8cf a902               	lda #$02
  2518  b8d1 8542               	sta f_stor
  2519                          	+A16

; ******** macro from mli816c.a
   163  b8d3 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2520  b8d5 a90200             	lda #$02
  2521  b8d8 2011a9             	jsr dirtyor
  2522  b8db a5aa               	lda w3
  2523  b8dd 8548               	sta f_key
  2524                          .notseed
  2525  b8df a548               	lda f_key
  2526  b8e1 85ac               	sta w4			; ib
  2527  b8e3 a542               	lda f_stor
  2528  b8e5 29ff00             	and #$00ff
  2529  b8e8 c90200             	cmp #$02
  2530  b8eb d036               	bne .tree
  2531  b8ed a5b2               	lda fb
  2532  b8ef c90001             	cmp #256
  2533  b8f2 b003               	bcs +
  2534  b8f4 4c81b9             	jmp .idx
  2535  b8f7 a5b4               +	lda alloc_f
  2536  b8f9 d001               	bne +
  2537  b8fb 60                 	rts
  2538  b8fc 2034b8             +	jsr fileblock		; becomes a tree: a master index with the old index block first
  2539  b8ff 85aa               	sta w3
  2540  b901 20f8a9             	jsr rd_blk2
  2541                          	+A8

; ******** macro from mli816c.a
   159  b904 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2542  b906 a548               	lda f_key
  2543  b908 8d0015             	sta BLK2
  2544  b90b a549               	lda f_key+1
  2545  b90d 8d0016             	sta BLK2+256
  2546                          	+A16

; ******** macro from mli816c.a
   163  b910 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2547  b912 a5aa               	lda w3
  2548  b914 2000aa             	jsr wr_blk2
  2549  b917 a5aa               	lda w3
  2550  b919 8548               	sta f_key
  2551                          	+A8

; ******** macro from mli816c.a
   159  b91b e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2552  b91d a903               	lda #$03
  2553  b91f 8542               	sta f_stor
  2554                          	+A16

; ******** macro from mli816c.a
   163  b921 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2555  b923 a542               .tree	lda f_stor
  2556  b925 29ff00             	and #$00ff
  2557  b928 c90300             	cmp #$03
  2558  b92b d054               	bne .idx
  2559  b92d a5b2               	lda fb
  2560  b92f eb                 	xba
  2561  b930 29ff00             	and #$00ff
  2562  b933 85ae               	sta w5			; mi
  2563  b935 a548               	lda f_key
  2564  b937 20f8a9             	jsr rd_blk2
  2565  b93a a6ae               	ldx w5
  2566  b93c bd0015             	lda BLK2,x
  2567  b93f 29ff00             	and #$00ff
  2568  b942 85ac               	sta w4
  2569  b944 bd0016             	lda BLK2+256,x
  2570  b947 29ff00             	and #$00ff
  2571  b94a eb                 	xba
  2572  b94b 05ac               	ora w4
  2573  b94d 85ac               	sta w4
  2574  b94f c528               	cmp vb_total
  2575  b951 b009               	bcs .bad3
  2576  b953 a5ac               	lda w4
  2577  b955 d02a               	bne .idx
  2578  b957 a5b4               	lda alloc_f
  2579  b959 d007               	bne +
  2580  b95b 60                 	rts
  2581  b95c a95a00             .bad3	lda #$5a
  2582  b95f 4c07a8             	jmp throw
  2583  b962 2034b8             +	jsr fileblock
  2584  b965 85ac               	sta w4
  2585  b967 a548               	lda f_key
  2586  b969 20f8a9             	jsr rd_blk2
  2587  b96c a6ae               	ldx w5
  2588                          	+A8

; ******** macro from mli816c.a
   159  b96e e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2589  b970 a5ac               	lda w4
  2590  b972 9d0015             	sta BLK2,x
  2591  b975 a5ad               	lda w4+1
  2592  b977 9d0016             	sta BLK2+256,x
  2593                          	+A16

; ******** macro from mli816c.a
   163  b97a c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2594  b97c a548               	lda f_key
  2595  b97e 2000aa             	jsr wr_blk2
  2596  b981 a5ac               .idx	lda w4
  2597  b983 2009b8             	jsr loadidx
  2598  b986 a5b2               	lda fb
  2599  b988 29ff00             	and #$00ff
  2600  b98b 18                 	clc
  2601  b98c 690002             	adc #512
  2602  b98f a8                 	tay
  2603  b990 b756               	lda [f_iobuf],y
  2604  b992 29ff00             	and #$00ff
  2605  b995 85b6               	sta mb
  2606  b997 98                 	tya
  2607  b998 18                 	clc
  2608  b999 690001             	adc #256
  2609  b99c a8                 	tay
  2610  b99d b756               	lda [f_iobuf],y
  2611  b99f 29ff00             	and #$00ff
  2612  b9a2 eb                 	xba
  2613  b9a3 05b6               	ora mb
  2614  b9a5 85b6               	sta mb
  2615  b9a7 c528               	cmp vb_total
  2616  b9a9 b034               	bcs .bad2
  2617  b9ab a5b6               	lda mb
  2618  b9ad d02f               	bne .ret
  2619  b9af a5b4               	lda alloc_f
  2620  b9b1 f02b               	beq .ret
  2621  b9b3 2034b8             	jsr fileblock
  2622  b9b6 85b6               	sta mb
  2623  b9b8 a5b2               	lda fb
  2624  b9ba 29ff00             	and #$00ff
  2625  b9bd 18                 	clc
  2626  b9be 690002             	adc #512
  2627  b9c1 a8                 	tay
  2628                          	+A8

; ******** macro from mli816c.a
   159  b9c2 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2629  b9c4 a5b6               	lda mb
  2630  b9c6 9756               	sta [f_iobuf],y
  2631                          	+A16

; ******** macro from mli816c.a
   163  b9c8 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2632  b9ca 98                 	tya
  2633  b9cb 18                 	clc
  2634  b9cc 690001             	adc #256
  2635  b9cf a8                 	tay
  2636                          	+A8

; ******** macro from mli816c.a
   159  b9d0 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2637  b9d2 a5b7               	lda mb+1
  2638  b9d4 9756               	sta [f_iobuf],y
  2639                          	+A16

; ******** macro from mli816c.a
   163  b9d6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2640  b9d8 a90200             	lda #$02
  2641  b9db 2011a9             	jsr dirtyor
  2642  b9de 60                 .ret	rts
  2643  b9df a95a00             .bad2	lda #$5a
  2644  b9e2 4c07a8             	jmp throw
  2645                          
  2646                          ; loaddata: file block fb into the data buffer (alloc_f: allocated, for writing)
  2647                          	!zone loaddata
  2648                          loaddata
  2649  b9e5 a55a               	lda f_datafb
  2650  b9e7 c5b2               	cmp fb
  2651  b9e9 d009               	bne .diff
  2652  b9eb a55c               	lda f_datablk
  2653  b9ed d004               	bne .ret
  2654  b9ef a5b4               	lda alloc_f
  2655  b9f1 d015               	bne .map
  2656  b9f3 60                 .ret	rts
  2657  b9f4 a546               .diff	lda f_dirty
  2658  b9f6 290100             	and #$0001
  2659  b9f9 f007               	beq +
  2660  b9fb a55c               	lda f_datablk
  2661  b9fd f003               	beq +
  2662  b9ff 2001b8             	jsr wrdata
  2663  ba02 a9fe00             +	lda #$fe
  2664  ba05 201aa9             	jsr dirtyand
  2665  ba08 2042b8             .map	jsr mapblock
  2666  ba0b a55a               	lda f_datafb
  2667  ba0d c5b2               	cmp fb
  2668  ba0f f018               	beq .set
  2669  ba11 a5b6               	lda mb
  2670  ba13 f008               	beq .zero
  2671  ba15 20e4b7             	jsr fbuf_data
  2672  ba18 20d2a9             	jsr rdb
  2673  ba1b 800c               	bra .set
  2674  ba1d a0fe01             .zero	ldy #510
  2675  ba20 a90000             	lda #0
  2676  ba23 9756               -	sta [f_iobuf],y
  2677  ba25 88                 	dey
  2678  ba26 88                 	dey
  2679  ba27 10fa               	bpl -
  2680  ba29 a5b2               .set	lda fb
  2681  ba2b 855a               	sta f_datafb
  2682  ba2d a5b6               	lda mb
  2683  ba2f 855c               	sta f_datablk
  2684  ba31 60                 	rts
  2685                          
  2686                          	!zone markgeeof
  2687                          markgeeof			; carry set if f_mark >= f_eof
  2688  ba32 a554               	lda f_mark+2
  2689  ba34 c550               	cmp f_eof+2
  2690  ba36 d004               	bne +
  2691  ba38 a552               	lda f_mark
  2692  ba3a c54e               	cmp f_eof
  2693  ba3c 60                 +	rts
  2694                          
  2695                          	!zone c_read
  2696                          c_read				; $CA: +1 ref_num, +2 data_buffer, +5 request_count,
  2697  ba3d a90000             	lda #0			; +7 trans_count (r)
  2698  ba40 a00700             	ldy #7
  2699  ba43 970c               	sta [parm],y
  2700  ba45 203ab6             	jsr reffcb
  2701  ba48 a00200             	ldy #2
  2702  ba4b a21400             	ldx #ubuf
  2703  ba4e 2068a8             	jsr getptr
  2704  ba51 a00500             	ldy #5
  2705  ba54 b70c               	lda [parm],y
  2706  ba56 85cc               	sta count
  2707  ba58 64ca               	stz trans
  2708  ba5a a543               	lda f_acc
  2709  ba5c 290100             	and #$0001
  2710  ba5f d004               	bne +
  2711  ba61 a94e00             	lda #$4e
  2712  ba64 60                 	rts
  2713  ba65 2032ba             +	jsr markgeeof
  2714  ba68 9008               	bcc +
  2715  ba6a a5cc               	lda count
  2716  ba6c f003               	beq ++
  2717  ba6e a94c00             	lda #$4c
  2718  ba71 60                 ++	rts
  2719  ba72 a984ba             +	lda #readloop
  2720  ba75 8520               	sta tryvec
  2721  ba77 2010a8             	jsr trycall
  2722                          	!zone transout
  2723                          transout			; (A = the error) the transfer count into the table
  2724  ba7a 48                 	pha
  2725  ba7b a5ca               	lda trans
  2726  ba7d a00700             	ldy #7
  2727  ba80 970c               	sta [parm],y
  2728  ba82 68                 	pla
  2729  ba83 60                 	rts
  2730                          	!zone readloop
  2731                          readloop
  2732  ba84 a5ca               	lda trans
  2733  ba86 c5cc               	cmp count
  2734  ba88 b03c               	bcs .done
  2735  ba8a 2032ba             	jsr markgeeof
  2736  ba8d b037               	bcs .done
  2737  ba8f a553               	lda f_mark+1
  2738  ba91 4a                 	lsr
  2739  ba92 85b2               	sta fb
  2740  ba94 64b4               	stz alloc_f
  2741  ba96 20e5b9             	jsr loaddata
  2742  ba99 a552               	lda f_mark
  2743  ba9b 29ff01             	and #$01ff
  2744  ba9e a8                 	tay
  2745                          	+A8

; ******** macro from mli816c.a
   159  ba9f e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2746  baa1 b756               	lda [f_iobuf],y
  2747  baa3 a4ca               	ldy trans
  2748  baa5 9714               	sta [ubuf],y
  2749  baa7 85ce               	sta ch
  2750                          	+A16

; ******** macro from mli816c.a
   163  baa9 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2751  baab e6ca               	inc trans
  2752  baad e652               	inc f_mark
  2753  baaf d002               	bne +
  2754  bab1 e654               	inc f_mark+2
  2755  bab3 a544               +	lda f_nlm
  2756  bab5 29ff00             	and #$00ff
  2757  bab8 f0ca               	beq readloop
  2758                          	+A8

; ******** macro from mli816c.a
   159  baba e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2759  babc a5ce               	lda ch
  2760  babe 2544               	and f_nlm
  2761  bac0 c545               	cmp f_nlc
  2762                          	+A16

; ******** macro from mli816c.a
   163  bac2 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2763  bac4 d0be               	bne readloop
  2764  bac6 a90000             .done	lda #0
  2765  bac9 60                 	rts
  2766                          
  2767                          	!zone c_write
  2768                          c_write				; $CB: +1 ref_num, +2 data_buffer, +5 request_count,
  2769  baca a90000             	lda #0			; +7 trans_count (r)
  2770  bacd a00700             	ldy #7
  2771  bad0 970c               	sta [parm],y
  2772  bad2 203ab6             	jsr reffcb
  2773  bad5 a00200             	ldy #2
  2774  bad8 a21400             	ldx #ubuf
  2775  badb 2068a8             	jsr getptr
  2776  bade a00500             	ldy #5
  2777  bae1 b70c               	lda [parm],y
  2778  bae3 85cc               	sta count
  2779  bae5 64ca               	stz trans
  2780  bae7 a543               	lda f_acc
  2781  bae9 290200             	and #$0002
  2782  baec d004               	bne +
  2783  baee a94e00             	lda #$4e
  2784  baf1 60                 	rts
  2785  baf2 a9fdba             +	lda #writeloop
  2786  baf5 8520               	sta tryvec
  2787  baf7 2010a8             	jsr trycall
  2788  bafa 4c7aba             	jmp transout
  2789                          	!zone writeloop
  2790                          writeloop
  2791  bafd a5ca               	lda trans
  2792  baff c5cc               	cmp count
  2793  bb01 b061               	bcs .done
  2794  bb03 a554               	lda f_mark+2		; mark = $FFFFFF: no further
  2795  bb05 c9ff00             	cmp #$00ff
  2796  bb08 d00b               	bne +
  2797  bb0a a552               	lda f_mark
  2798  bb0c c9ffff             	cmp #$ffff
  2799  bb0f d004               	bne +
  2800  bb11 a94d00             	lda #$4d
  2801  bb14 60                 	rts
  2802  bb15 a553               +	lda f_mark+1
  2803  bb17 4a                 	lsr
  2804  bb18 85b2               	sta fb
  2805  bb1a a90100             	lda #1
  2806  bb1d 85b4               	sta alloc_f
  2807  bb1f 20e5b9             	jsr loaddata
  2808  bb22 a4ca               	ldy trans
  2809                          	+A8

; ******** macro from mli816c.a
   159  bb24 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2810  bb26 b714               	lda [ubuf],y
  2811  bb28 85ce               	sta ch
  2812                          	+A16

; ******** macro from mli816c.a
   163  bb2a c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2813  bb2c a552               	lda f_mark
  2814  bb2e 29ff01             	and #$01ff
  2815  bb31 a8                 	tay
  2816                          	+A8

; ******** macro from mli816c.a
   159  bb32 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2817  bb34 a5ce               	lda ch
  2818  bb36 9756               	sta [f_iobuf],y
  2819                          	+A16

; ******** macro from mli816c.a
   163  bb38 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2820  bb3a a90100             	lda #$01
  2821  bb3d 2011a9             	jsr dirtyor
  2822  bb40 e6ca               	inc trans
  2823  bb42 e652               	inc f_mark
  2824  bb44 d002               	bne +
  2825  bb46 e654               	inc f_mark+2
  2826  bb48 a550               +	lda f_eof+2		; past the end: the end moves
  2827  bb4a c554               	cmp f_mark+2
  2828  bb4c d004               	bne +
  2829  bb4e a54e               	lda f_eof
  2830  bb50 c552               	cmp f_mark
  2831  bb52 b0a9               +	bcs writeloop
  2832  bb54 a552               	lda f_mark
  2833  bb56 854e               	sta f_eof
  2834  bb58 a554               	lda f_mark+2
  2835  bb5a 8550               	sta f_eof+2
  2836  bb5c a90400             	lda #$04
  2837  bb5f 2011a9             	jsr dirtyor
  2838  bb62 8099               	bra writeloop
  2839  bb64 a5cc               .done	lda count
  2840  bb66 f006               	beq +
  2841  bb68 a90400             	lda #$04		; (the modification date)
  2842  bb6b 2011a9             	jsr dirtyor
  2843  bb6e a90000             +	lda #0
  2844  bb71 60                 	rts
  2845                          
  2846                          	!zone c_flush
  2847                          c_flush				; $CD: +1 ref_num (0 = all)
  2848  bb72 a00100             	ldy #1
  2849  bb75 b70c               	lda [parm],y
  2850  bb77 29ff00             	and #$00ff
  2851  bb7a d032               	bne .one
  2852  bb7c a20000             	ldx #0
  2853  bb7f 86c2               .all	stx v5
  2854  bb81 bd0019             	lda FCBT,x
  2855  bb84 29ff00             	and #$00ff
  2856  bb87 f015               	beq .next
  2857  bb89 8a                 	txa
  2858  bb8a 4a                 	lsr
  2859  bb8b 4a                 	lsr
  2860  bb8c 4a                 	lsr
  2861  bb8d 4a                 	lsr
  2862  bb8e 4a                 	lsr
  2863  bb8f 1a                 	inc
  2864  bb90 20edb5             	jsr getfcb
  2865  bb93 2052b7             	jsr flushfcb
  2866  bb96 2025b6             	jsr putfcb
  2867  bb99 a9ffff             	lda #$ffff
  2868  bb9c 8502               	sta curfcb
  2869  bb9e a5c2               .next	lda v5
  2870  bba0 18                 	clc
  2871  bba1 692000             	adc #32
  2872  bba4 aa                 	tax
  2873  bba5 e00001             	cpx #256
  2874  bba8 d0d5               	bne .all
  2875  bbaa a90000             	lda #0
  2876  bbad 60                 	rts
  2877  bbae 20edb5             .one	jsr getfcb
  2878  bbb1 b004               	bcs +
  2879  bbb3 a94300             	lda #$43
  2880  bbb6 60                 	rts
  2881  bbb7 4c52b7             +	jmp flushfcb
  2882                          
  2883                          	!zone c_close
  2884                          c_close				; $CC: +1 ref_num (0 = all)
  2885  bbba a00100             	ldy #1
  2886  bbbd b70c               	lda [parm],y
  2887  bbbf 29ff00             	and #$00ff
  2888  bbc2 d044               	bne .one
  2889  bbc4 64c4               	stz v6			; err
  2890  bbc6 a20000             	ldx #0
  2891  bbc9 86c2               .all	stx v5
  2892  bbcb bd0019             	lda FCBT,x
  2893  bbce 29ff00             	and #$00ff
  2894  bbd1 f026               	beq .next
  2895  bbd3 8a                 	txa
  2896  bbd4 4a                 	lsr
  2897  bbd5 4a                 	lsr
  2898  bbd6 4a                 	lsr
  2899  bbd7 4a                 	lsr
  2900  bbd8 4a                 	lsr
  2901  bbd9 1a                 	inc
  2902  bbda 20edb5             	jsr getfcb
  2903  bbdd a952b7             	lda #flushfcb
  2904  bbe0 8520               	sta tryvec
  2905  bbe2 2010a8             	jsr trycall
  2906  bbe5 a6c4               	ldx v6
  2907  bbe7 d002               	bne +
  2908  bbe9 85c4               	sta v6
  2909                          +	+A8

; ******** macro from mli816c.a
   159  bbeb e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2910  bbed 6440               	stz f_used
  2911                          	+A16

; ******** macro from mli816c.a
   163  bbef c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2912  bbf1 2025b6             	jsr putfcb
  2913  bbf4 a9ffff             	lda #$ffff
  2914  bbf7 8502               	sta curfcb
  2915  bbf9 a5c2               .next	lda v5
  2916  bbfb 18                 	clc
  2917  bbfc 692000             	adc #32
  2918  bbff aa                 	tax
  2919  bc00 e00001             	cpx #256
  2920  bc03 d0c4               	bne .all
  2921  bc05 a5c4               	lda v6
  2922  bc07 60                 	rts
  2923  bc08 20edb5             .one	jsr getfcb
  2924  bc0b b004               	bcs +
  2925  bc0d a94300             	lda #$43
  2926  bc10 60                 	rts
  2927                          +	+A8

; ******** macro from mli816c.a
   159  bc11 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2928  bc13 6440               	stz f_used		; (closed even if the flush fails)
  2929                          	+A16

; ******** macro from mli816c.a
   163  bc15 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2930  bc17 4c52b7             	jmp flushfcb
  2931                          
  2932                          	!zone c_setmark
  2933                          c_setmark			; $CE: +1 ref_num, +2 position
  2934  bc1a 203ab6             	jsr reffcb
  2935  bc1d 203cbc             	jsr parm24
  2936  bc20 a550               	lda f_eof+2
  2937  bc22 c5c8               	cmp v8
  2938  bc24 d004               	bne +
  2939  bc26 a54e               	lda f_eof
  2940  bc28 c5c6               	cmp v7
  2941  bc2a b004               +	bcs +
  2942  bc2c a94d00             	lda #$4d
  2943  bc2f 60                 	rts
  2944  bc30 a5c6               +	lda v7
  2945  bc32 8552               	sta f_mark
  2946  bc34 a5c8               	lda v8
  2947  bc36 8554               	sta f_mark+2
  2948  bc38 a90000             	lda #0
  2949  bc3b 60                 	rts
  2950                          
  2951                          	!zone parm24
  2952                          parm24				; v8:v7 = the 3 byte value at +2
  2953  bc3c a00200             	ldy #2
  2954  bc3f b70c               	lda [parm],y
  2955  bc41 85c6               	sta v7
  2956  bc43 a00400             	ldy #4
  2957  bc46 b70c               	lda [parm],y
  2958  bc48 29ff00             	and #$00ff
  2959  bc4b 85c8               	sta v8
  2960  bc4d 60                 	rts
  2961                          
  2962                          	!zone out24
  2963                          out24				; the 3 byte value v8:v7 to +2
  2964  bc4e a5c6               	lda v7
  2965  bc50 a00200             	ldy #2
  2966  bc53 970c               	sta [parm],y
  2967                          	+A8

; ******** macro from mli816c.a
   159  bc55 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  2968  bc57 a5c8               	lda v8
  2969  bc59 a00400             	ldy #4
  2970  bc5c 970c               	sta [parm],y
  2971                          	+A16

; ******** macro from mli816c.a
   163  bc5e c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  2972  bc60 a90000             	lda #0
  2973  bc63 60                 	rts
  2974                          
  2975                          	!zone c_getmark
  2976                          c_getmark			; $CF: +1 ref_num, +2 position (r)
  2977  bc64 203ab6             	jsr reffcb
  2978  bc67 a552               	lda f_mark
  2979  bc69 85c6               	sta v7
  2980  bc6b a554               	lda f_mark+2
  2981  bc6d 85c8               	sta v8
  2982  bc6f 80dd               	bra out24
  2983                          
  2984                          	!zone c_geteof
  2985                          c_geteof			; $D1: +1 ref_num, +2 eof (r)
  2986  bc71 203ab6             	jsr reffcb
  2987  bc74 a54e               	lda f_eof
  2988  bc76 85c6               	sta v7
  2989  bc78 a550               	lda f_eof+2
  2990  bc7a 85c8               	sta v8
  2991  bc7c 80d0               	bra out24
  2992                          
  2993                          	!zone c_seteof
  2994                          c_seteof			; $D0: +1 ref_num, +2 eof
  2995  bc7e 203ab6             	jsr reffcb
  2996  bc81 a543               	lda f_acc
  2997  bc83 290200             	and #$0002
  2998  bc86 d004               	bne +
  2999  bc88 a94e00             	lda #$4e
  3000  bc8b 60                 	rts
  3001  bc8c 203cbc             +	jsr parm24		; (24 bits: never more than $FFFFFF)
  3002  bc8f a5c8               	lda v8
  3003  bc91 c550               	cmp f_eof+2
  3004  bc93 d004               	bne +
  3005  bc95 a5c6               	lda v7
  3006  bc97 c54e               	cmp f_eof
  3007  bc99 9003               +	bcc +
  3008  bc9b 4c1cbd             	jmp .set
  3009  bc9e 2052b7             +	jsr flushfcb		; shorter: free the data blocks wholly past the new end (block 0
  3010  bca1 a5c6               	lda v7			; always stays)
  3011  bca3 18                 	clc
  3012  bca4 69ff01             	adc #511
  3013  bca7 85d0               	sta dv0
  3014  bca9 a5c8               	lda v8
  3015  bcab 690000             	adc #0
  3016  bcae 85d2               	sta dv1
  3017  bcb0 2023a9             	jsr div512
  3018  bcb3 d003               	bne +
  3019  bcb5 a90100             	lda #1
  3020  bcb8 85b8               +	sta v0			; keep
  3021  bcba a54e               	lda f_eof
  3022  bcbc 18                 	clc
  3023  bcbd 69ff01             	adc #511
  3024  bcc0 85d0               	sta dv0
  3025  bcc2 a550               	lda f_eof+2
  3026  bcc4 690000             	adc #0
  3027  bcc7 85d2               	sta dv1
  3028  bcc9 2023a9             	jsr div512
  3029  bccc 85ba               	sta v1			; have
  3030  bcce a5b8               	lda v0
  3031  bcd0 85bc               	sta v2			; fb
  3032  bcd2 a5bc               .l	lda v2
  3033  bcd4 c5ba               	cmp v1
  3034  bcd6 b03a               	bcs .done
  3035  bcd8 85b2               	sta fb
  3036  bcda 64b4               	stz alloc_f
  3037  bcdc 2042b8             	jsr mapblock
  3038  bcdf a5b6               	lda mb
  3039  bce1 f02b               	beq .next
  3040  bce3 20bead             	jsr release
  3041  bce6 a5bc               	lda v2
  3042  bce8 29ff00             	and #$00ff
  3043  bceb 18                 	clc
  3044  bcec 690002             	adc #512
  3045  bcef a8                 	tay
  3046                          	+A8

; ******** macro from mli816c.a
   159  bcf0 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3047  bcf2 a900               	lda #0
  3048  bcf4 9756               	sta [f_iobuf],y
  3049                          	+A16

; ******** macro from mli816c.a
   163  bcf6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3050  bcf8 98                 	tya
  3051  bcf9 18                 	clc
  3052  bcfa 690001             	adc #256
  3053  bcfd a8                 	tay
  3054                          	+A8

; ******** macro from mli816c.a
   159  bcfe e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3055  bd00 a900               	lda #0
  3056  bd02 9756               	sta [f_iobuf],y
  3057                          	+A16

; ******** macro from mli816c.a
   163  bd04 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3058  bd06 a90200             	lda #$02
  3059  bd09 2011a9             	jsr dirtyor
  3060  bd0c c64a               	dec f_bused
  3061  bd0e e6bc               .next	inc v2
  3062  bd10 80c0               	bra .l
  3063  bd12 2052b7             .done	jsr flushfcb
  3064  bd15 a9ffff             	lda #$ffff		; (the data buffer may hold a freed block)
  3065  bd18 855a               	sta f_datafb
  3066  bd1a 645c               	stz f_datablk
  3067  bd1c a5c6               .set	lda v7
  3068  bd1e 854e               	sta f_eof
  3069  bd20 a5c8               	lda v8
  3070  bd22 8550               	sta f_eof+2
  3071  bd24 a554               	lda f_mark+2		; mark > eof: mark = eof
  3072  bd26 c5c8               	cmp v8
  3073  bd28 d004               	bne +
  3074  bd2a a552               	lda f_mark
  3075  bd2c c5c6               	cmp v7
  3076  bd2e f00a               +	beq +
  3077  bd30 9008               	bcc +
  3078  bd32 a5c6               	lda v7
  3079  bd34 8552               	sta f_mark
  3080  bd36 a5c8               	lda v8
  3081  bd38 8554               	sta f_mark+2
  3082  bd3a a90400             +	lda #$04
  3083  bd3d 2011a9             	jsr dirtyor
  3084  bd40 a90000             	lda #0
  3085  bd43 60                 	rts
  3086                          
  3087                          	!zone c_setbuf
  3088                          c_setbuf			; $D2: +1 ref_num, +2 io_buffer
  3089  bd44 203ab6             	jsr reffcb
  3090  bd47 a00200             	ldy #2
  3091  bd4a a21400             	ldx #ubuf
  3092  bd4d 2068a8             	jsr getptr
  3093  bd50 a00000             	ldy #0
  3094  bd53 b756               -	lda [f_iobuf],y
  3095  bd55 9714               	sta [ubuf],y
  3096  bd57 c8                 	iny
  3097  bd58 c8                 	iny
  3098  bd59 c00004             	cpy #1024
  3099  bd5c d0f5               	bne -
  3100  bd5e a514               	lda ubuf
  3101  bd60 8556               	sta f_iobuf
  3102  bd62 a516               	lda ubuf+2
  3103  bd64 8558               	sta f_iobuf+2
  3104  bd66 a90000             	lda #0
  3105  bd69 60                 	rts
  3106                          
  3107                          	!zone c_getbuf
  3108                          c_getbuf			; $D3: +1 ref_num, +2 io_buffer (r)
  3109  bd6a 203ab6             	jsr reffcb
  3110  bd6d a556               	lda f_iobuf
  3111  bd6f 85c6               	sta v7
  3112  bd71 a558               	lda f_iobuf+2
  3113  bd73 85c8               	sta v8
  3114  bd75 4c4ebc             	jmp out24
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
  3210  bd78 08                 	php
  3211  bd79 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  3212  bd7b da                 	phx
  3213  bd7c 5a                 	phy
  3214  bd7d 0b                 	phd
  3215  bd7e 8b                 	phb
  3216  bd7f a90012             	lda #FIDP
  3217  bd82 5b                 	tcd
  3218  bd83 f40000             	pea $0000
  3219  bd86 ab                 	plb
  3220  bd87 ab                 	plb
  3221                          	+PUTS fibanner

; ******** macro from mli816c.a
  3201                          .s
  3202  bd88 a9eccd              lda #.s
  3203  bd8b 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3222                          .cmd	+PUTS fiprompt

; ******** macro from mli816c.a
  3201                          .s
  3202  bd8e a903ce              lda #.s
  3203  bd91 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3223  bd94 209ecd             	jsr figetline
  3224                          	+A8			;

; ******** macro from mli816c.a
   159  bd97 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3224                           the command: its first letter, then the argument (anything
  3225  bd99 a20000             	ldx #0			; after the first space)
  3226  bd9c bd001c             -	lda FI_LINE,x
  3227  bd9f c920               	cmp #' '
  3228  bda1 d003               	bne +
  3229  bda3 e8                 	inx
  3230  bda4 80f6               	bra -
  3231  bda6 c961               +	cmp #'a'
  3232  bda8 9006               	bcc +
  3233  bdaa c97b               	cmp #'z'+1
  3234  bdac b002               	bcs +
  3235  bdae e91f               	sbc #$1f
  3236  bdb0 8532               +	sta ficmd
  3237  bdb2 6433               	stz ficmd+1
  3238  bdb4 48                 	pha
  3239  bdb5 bd011c             	lda FI_LINE+1,x		; the second letter: only O matters (o and O, and nothing
  3240  bdb8 29df               	and #$df		; else, AND $DF to O)
  3241  bdba 8534               	sta ficmd2
  3242  bdbc 6435               	stz ficmd2+1
  3243  bdbe 68                 	pla
  3244  bdbf c900               	cmp #0
  3245  bdc1 f016               	beq .arg
  3246  bdc3 bd001c             -	lda FI_LINE,x
  3247  bdc6 f011               	beq .arg
  3248  bdc8 c920               	cmp #' '
  3249  bdca f003               	beq +
  3250  bdcc e8                 	inx
  3251  bdcd 80f4               	bra -
  3252                          +
  3253  bdcf bd001c             -	lda FI_LINE,x
  3254  bdd2 c920               	cmp #' '
  3255  bdd4 d003               	bne .arg
  3256  bdd6 e8                 	inx
  3257  bdd7 80f6               	bra -
  3258  bdd9 a00000             .arg	ldy #0
  3259  bddc bd001c             -	lda FI_LINE,x
  3260  bddf f007               	beq +
  3261  bde1 c8                 	iny
  3262  bde2 99001d             	sta FI_ARG,y
  3263  bde5 e8                 	inx
  3264  bde6 80f4               	bra -
  3265                          +
  3266  bde8 c00000             -	cpy #0			; (trailing spaces off)
  3267  bdeb f00a               	beq +
  3268  bded b9001d             	lda FI_ARG,y
  3269  bdf0 c920               	cmp #' '
  3270  bdf2 d003               	bne +
  3271  bdf4 88                 	dey
  3272  bdf5 80f1               	bra -
  3273  bdf7 98                 +	tya
  3274  bdf8 8d001d             	sta FI_ARG
  3275                          	+A16

; ******** macro from mli816c.a
   163  bdfb c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3276  bdfd a532               	lda ficmd
  3277  bdff f08d               	beq .cmd
  3278  be01 c94f00             	cmp #'O'
  3279  be04 d006               	bne +
  3280  be06 20abbe             	jsr fionline
  3281  be09 4c8ebd             	jmp .cmd
  3282  be0c c95000             +	cmp #'P'
  3283  be0f d006               	bne +
  3284  be11 2054bf             	jsr fiprefix
  3285  be14 4c8ebd             	jmp .cmd
  3286  be17 c94300             +	cmp #'C'
  3287  be1a d013               	bne ++
  3288  be1c a634               	ldx ficmd2		; CO...: COPY; C, CA...: catalog
  3289  be1e e04f00             	cpx #'O'
  3290  be21 d006               	bne +
  3291  be23 207bc0             	jsr ficopycmd
  3292  be26 4c8ebd             	jmp .cmd
  3293  be29 20c0bf             +	jsr ficcmd
  3294  be2c 4c8ebd             	jmp .cmd
  3295  be2f c94400             ++	cmp #'D'
  3296  be32 d006               	bne +
  3297  be34 20f7c0             	jsr fidelete
  3298  be37 4c8ebd             	jmp .cmd
  3299  be3a c95200             +	cmp #'R'
  3300  be3d d006               	bne +
  3301  be3f 2054c0             	jsr firename
  3302  be42 4c8ebd             	jmp .cmd
  3303  be45 c95300             +	cmp #'S'
  3304  be48 d006               	bne +
  3305  be4a 2085c0             	jsr fisavecmd
  3306  be4d 4c8ebd             	jmp .cmd
  3307  be50 c94c00             +	cmp #'L'
  3308  be53 d006               	bne +
  3309  be55 20cbc0             	jsr filoadcmd
  3310  be58 4c8ebd             	jmp .cmd
  3311  be5b c95400             +	cmp #'T'
  3312  be5e d013               	bne ++
  3313  be60 a634               	ldx ficmd2		; TY...: TYPE (show a file); T: set its type
  3314  be62 e05900             	cpx #'Y'
  3315  be65 d006               	bne +
  3316  be67 200ec7             	jsr fityshow
  3317  be6a 4c8ebd             	jmp .cmd
  3318  be6d 20a3c0             +	jsr fitypecmd
  3319  be70 4c8ebd             	jmp .cmd
  3320  be73 c94800             ++	cmp #'H'
  3321  be76 d006               	bne +
  3322  be78 2013c7             	jsr fihexcmd
  3323  be7b 4c8ebd             	jmp .cmd
  3324  be7e c94d00             +	cmp #'M'
  3325  be81 d006               	bne +
  3326  be83 201ec0             	jsr fimkdir
  3327  be86 4c8ebd             	jmp .cmd
  3328  be89 c93f00             +	cmp #'?'
  3329  be8c d009               	bne +
  3330                          	+PUTS fihelp

; ******** macro from mli816c.a
  3201                          .s
  3202  be8e a90ace              lda #.s
  3203  be91 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3331  be94 4c8ebd             	jmp .cmd
  3332  be97 c95100             +	cmp #'Q'
  3333  be9a f009               	beq .quit
  3334                          	+PUTS fiunknown

; ******** macro from mli816c.a
  3201                          .s
  3202  be9c a9fad0              lda #.s
  3203  be9f 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3335  bea2 4c8ebd             	jmp .cmd
  3336  bea5 ab                 .quit	plb
  3337  bea6 2b                 	pld
  3338  bea7 7a                 	ply
  3339  bea8 fa                 	plx
  3340  bea9 28                 	plp
  3341  beaa 6b                 	rtl
  3342                          
  3343                          	!zone fionline
  3344                          fionline			; O: the volumes online
  3345  beab a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
  3346  beae a90000             	lda #0			; device 0 with an error starts with one too)
  3347  beb1 9f00a017           -	sta FI_IOBUF,x
  3348  beb5 ca                 	dex
  3349  beb6 ca                 	dex
  3350  beb7 10f8               	bpl -
  3351                          	+A8

; ******** macro from mli816c.a
   159  beb9 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3352  bebb a902               	lda #2
  3353  bebd 8d501c             	sta FI_PARM
  3354  bec0 9c511c             	stz FI_PARM+1
  3355                          	+A16

; ******** macro from mli816c.a
   163  bec3 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3356  bec5 a900a0             	lda #FI_IOBUF & $ffff
  3357  bec8 8d521c             	sta FI_PARM+2
  3358  becb a91700             	lda #FI_IOBUF >> 16
  3359  bece 8d541c             	sta FI_PARM+4
  3360                          	+MLI $c5

; ******** macro from mli816c.a
  3196                          .call
  3197  bed1 2200a71d            jsl CBL+core_mli
  3198  bed5 c5                  !byte .call
  3199  bed6 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3361  bed9 9003               	bcc +
  3362  bedb 4cdabf             	jmp fierror
  3363  bede a20000             +	ldx #0
  3364  bee1 a91000             	lda #16
  3365  bee4 852a               	sta fit1
  3366  bee6 bf00a017           .rec	lda FI_IOBUF,x
  3367  beea 29ff00             	and #$00ff
  3368  beed d00a               	bne +
  3369  beef bf01a017           	lda FI_IOBUF+1,x
  3370  bef3 29ff00             	and #$00ff
  3371  bef6 d001               	bne +
  3372  bef8 60                 	rts
  3373  bef9 8628               +	stx fit0
  3374  befb bf00a017           	lda FI_IOBUF,x
  3375  beff 4a                 	lsr
  3376  bf00 4a                 	lsr
  3377  bf01 4a                 	lsr
  3378  bf02 4a                 	lsr
  3379  bf03 2024cd             	jsr fihexdig
  3380  bf06 a92000             	lda #' '
  3381  bf09 20e0cc             	jsr fiputc
  3382  bf0c 20e0cc             	jsr fiputc
  3383  bf0f a628               	ldx fit0
  3384  bf11 bf00a017           	lda FI_IOBUF,x
  3385  bf15 290f00             	and #$000f
  3386  bf18 f016               	beq .err
  3387  bf1a 852c               	sta fit2
  3388  bf1c a92f00             	lda #'/'
  3389  bf1f 20e0cc             	jsr fiputc
  3390  bf22 e8                 -	inx
  3391  bf23 bf00a017           	lda FI_IOBUF,x
  3392  bf27 20e0cc             	jsr fiputc
  3393  bf2a c62c               	dec fit2
  3394  bf2c d0f4               	bne -
  3395  bf2e 8015               	bra .nl
  3396                          .err	+PUTS fierrpar

; ******** macro from mli816c.a
  3201                          .s
  3202  bf30 a922d1              lda #.s
  3203  bf33 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3397  bf36 a628               	ldx fit0
  3398  bf38 bf01a017           	lda FI_IOBUF+1,x
  3399  bf3c 201bcd             	jsr fihex8
  3400  bf3f a92900             	lda #')'
  3401  bf42 20e0cc             	jsr fiputc
  3402  bf45 20edcc             .nl	jsr ficr
  3403  bf48 a528               	lda fit0
  3404  bf4a 18                 	clc
  3405  bf4b 691000             	adc #16
  3406  bf4e aa                 	tax
  3407  bf4f c62a               	dec fit1
  3408  bf51 d093               	bne .rec
  3409  bf53 60                 	rts
  3410                          
  3411                          	!zone fiprefix
  3412                          fiprefix			; P [path]: set the prefix, or show it
  3413  bf54 ad001d             	lda FI_ARG
  3414  bf57 29ff00             	and #$00ff
  3415  bf5a d028               	bne .set
  3416  bf5c a9b41c             	lda #FI_FULL
  3417  bf5f 2090bf             	jsr figetpfx
  3418  bf62 adb41c             	lda FI_FULL
  3419  bf65 29ff00             	and #$00ff
  3420  bf68 d007               	bne +
  3421                          	+PUTS finopfx

; ******** macro from mli816c.a
  3201                          .s
  3202  bf6a a917d1              lda #.s
  3203  bf6d 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3422  bf70 60                 	rts
  3423  bf71 8528               +	sta fit0
  3424  bf73 a20000             	ldx #0
  3425  bf76 bdb51c             -	lda FI_FULL+1,x
  3426  bf79 20e0cc             	jsr fiputc
  3427  bf7c e8                 	inx
  3428  bf7d e428               	cpx fit0
  3429  bf7f d0f5               	bne -
  3430  bf81 4cedcc             	jmp ficr
  3431  bf84 a9001d             .set	lda #FI_ARG
  3432  bf87 20a8bf             	jsr fisetpfx
  3433  bf8a 9003               	bcc +
  3434  bf8c 4cdabf             	jmp fierror
  3435  bf8f 60                 +	rts
  3436                          
  3437                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
  3438  bf90 8d511c             	sta FI_PARM+1
  3439  bf93 9c531c             	stz FI_PARM+3
  3440                          	+A8

; ******** macro from mli816c.a
   159  bf96 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3441  bf98 a901               	lda #1
  3442  bf9a 8d501c             	sta FI_PARM
  3443                          	+A16

; ******** macro from mli816c.a
   163  bf9d c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3444                          	+MLI $c7

; ******** macro from mli816c.a
  3196                          .call
  3197  bf9f 2200a71d            jsl CBL+core_mli
  3198  bfa3 c7                  !byte .call
  3199  bfa4 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3445  bfa7 60                 	rts
  3446                          
  3447                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
  3448  bfa8 8d511c             	sta FI_PARM+1
  3449  bfab 9c531c             	stz FI_PARM+3
  3450                          	+A8

; ******** macro from mli816c.a
   159  bfae e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3451  bfb0 a901               	lda #1
  3452  bfb2 8d501c             	sta FI_PARM
  3453                          	+A16

; ******** macro from mli816c.a
   163  bfb5 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3454                          	+MLI $c6

; ******** macro from mli816c.a
  3196                          .call
  3197  bfb7 2200a71d            jsl CBL+core_mli
  3198  bfbb c6                  !byte .call
  3199  bfbc 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3455  bfbf 60                 	rts
  3456                          
  3457                          	!zone ficcmd
  3458                          ficcmd				; C [path]: catalog
  3459  bfc0 6416               	stz ficpath
  3460  bfc2 6418               	stz ficpath+2
  3461  bfc4 ad001d             	lda FI_ARG
  3462  bfc7 29ff00             	and #$00ff
  3463  bfca f005               	beq +
  3464  bfcc a9001d             	lda #FI_ARG
  3465  bfcf 8516               	sta ficpath
  3466  bfd1 203dc9             +	jsr fidocat
  3467  bfd4 f003               	beq +
  3468  bfd6 4cdabf             	jmp fierror
  3469  bfd9 60                 +	rts
  3470                          
  3471                          	!zone fierror
  3472                          fierror				; "Error $xx: the message"
  3473  bfda 29ff00             	and #$00ff
  3474  bfdd 8528               	sta fit0
  3475                          	+PUTS fierrtxt

; ******** macro from mli816c.a
  3201                          .s
  3202  bfdf a92bd1              lda #.s
  3203  bfe2 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3476  bfe5 a528               	lda fit0
  3477  bfe7 201bcd             	jsr fihex8
  3478  bfea a93a00             	lda #':'
  3479  bfed 20e0cc             	jsr fiputc
  3480  bff0 a92000             	lda #' '
  3481  bff3 20e0cc             	jsr fiputc
  3482  bff6 a20000             	ldx #0
  3483  bff9 bf64d21d           .l	lda+3 CBL+fierrtab,x	; (code, message, 0) ..., 0
  3484  bffd 29ff00             	and #$00ff
  3485  c000 f011               	beq .found			; (the end: "error")
  3486  c002 c528               	cmp fit0
  3487  c004 f00d               	beq .found
  3488  c006 e8                 -	inx
  3489  c007 bf64d21d           	lda+3 CBL+fierrtab,x
  3490  c00b 29ff00             	and #$00ff
  3491  c00e d0f6               	bne -
  3492  c010 e8                 	inx
  3493  c011 80e6               	bra .l
  3494  c013 8a                 .found	txa
  3495  c014 18                 	clc
  3496  c015 6965d2             	adc #fierrtab+1
  3497  c018 2003cd             	jsr fiputs
  3498  c01b 4cedcc             	jmp ficr
  3499                          
  3500                          ; ---------------------------------------------------------------- D, R, CO, S, L, T
  3501                          
  3502                          fimkdir				; M path: make a directory
  3503  c01e ad001d             	lda FI_ARG
  3504  c021 29ff00             	and #$00ff
  3505  c024 f076               	beq fibad
  3506  c026 a90700             	lda #7				; CREATE
  3507  c029 8d501c             	sta FI_PARM
  3508  c02c a9001d             	lda #FI_ARG
  3509  c02f 8d511c             	sta FI_PARM+1
  3510  c032 9c531c             	stz FI_PARM+3			; (the path's bank: 0)
  3511  c035 a9c30f             	lda #$0fc3			; access $C3, file type $0F (DIR)
  3512  c038 8d541c             	sta FI_PARM+4
  3513  c03b 9c561c             	stz FI_PARM+6			; aux type
  3514  c03e a90d00             	lda #$000d			; storage type $0D, then the date and time: now
  3515  c041 8d581c             	sta FI_PARM+8
  3516  c044 9c5a1c             	stz FI_PARM+10
  3517  c047 9c5b1c             	stz FI_PARM+11
  3518                          	+MLI $c0

; ******** macro from mli816c.a
  3196                          .call
  3197  c04a 2200a71d            jsl CBL+core_mli
  3198  c04e c0                  !byte .call
  3199  c04f 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3519  c052 8042               	bra fidone
  3520                          
  3521                          firename			; R old new: rename (in the same directory)
  3522  c054 2055c1             	jsr fisplit
  3523  c057 b043               	bcs fibad
  3524  c059 a90200             	lda #2
  3525  c05c 8d501c             	sta FI_PARM
  3526  c05f a9001d             	lda #FI_ARG
  3527  c062 8d511c             	sta FI_PARM+1
  3528  c065 9c531c             	stz FI_PARM+3
  3529  c068 a9601d             	lda #FI_ARG2
  3530  c06b 8d541c             	sta FI_PARM+4
  3531  c06e 9c561c             	stz FI_PARM+6
  3532                          	+MLI $c2

; ******** macro from mli816c.a
  3196                          .call
  3197  c071 2200a71d            jsl CBL+core_mli
  3198  c075 c2                  !byte .call
  3199  c076 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3533  c079 801b               	bra fidone
  3534                          
  3535                          ficopycmd			; CO from to: copy a file
  3536  c07b 2055c1             	jsr fisplit
  3537  c07e b01c               	bcs fibad
  3538  c080 20e8c4             	jsr ficopy
  3539  c083 8011               	bra fidone
  3540                          
  3541                          fisavecmd			; S path addr len [TYPE=xx]: save memory as a file (BIN)
  3542  c085 2029c2             	jsr fipathnums
  3543  c088 b012               	bcs fibad
  3544  c08a a536               	lda finct
  3545  c08c c90200             	cmp #2
  3546  c08f d00b               	bne fibad
  3547  c091 2093c3             	jsr fibsave
  3548  c094 8000               	bra fidone
  3549                          
  3550  c096 9003               fidone	bcc +			; carry set: print the error in A
  3551  c098 4cdabf             	jmp fierror
  3552  c09b 60                 +	rts
  3553                          
  3554                          fibad	+PUTS fiq		;

; ******** macro from mli816c.a
  3201                          .s
  3202  c09c a9aad0              lda #.s
  3203  c09f 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3554                           the wrong arguments
  3555  c0a2 60                 	rts
  3556                          
  3557                          fitypecmd			; T path type: set a file's type (type: xx or TYPE=xx)
  3558  c0a3 2029c2             	jsr fipathnums
  3559  c0a6 b0f4               	bcs fibad
  3560  c0a8 a542               	lda fihastype
  3561  c0aa f006               	beq +
  3562  c0ac a536               	lda finct		; TYPE=xx, and no number
  3563  c0ae d0ec               	bne fibad
  3564  c0b0 8014               	bra ++
  3565  c0b2 a536               +	lda finct		; one number, $00-$FF
  3566  c0b4 c90100             	cmp #1
  3567  c0b7 d0e3               	bne fibad
  3568  c0b9 a53a               	lda fiaddr+2
  3569  c0bb d0df               	bne fibad
  3570  c0bd a538               	lda fiaddr
  3571  c0bf c90001             	cmp #$0100
  3572  c0c2 b0d8               	bcs fibad
  3573  c0c4 8540               	sta fitype
  3574  c0c6 20cbc5             ++	jsr fisettype
  3575  c0c9 80cb               	bra fidone
  3576                          
  3577                          filoadcmd			; L path addr: load a file into memory
  3578  c0cb 2029c2             	jsr fipathnums
  3579  c0ce b0cc               	bcs fibad
  3580  c0d0 a536               	lda finct
  3581  c0d2 c90100             	cmp #1
  3582  c0d5 d0c5               	bne fibad
  3583  c0d7 203ac4             	jsr fibload
  3584  c0da b0ba               	bcs fidone
  3585                          	+PUTS filoaded		;

; ******** macro from mli816c.a
  3201                          .s
  3202  c0dc a9bed0              lda #.s
  3203  c0df 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3585                           "Loaded $LLLLLL bytes at $AAAAAA"
  3586  c0e2 a23c00             	ldx #filen
  3587  c0e5 2084c3             	jsr fihex24
  3588                          	+PUTS fibytesat

; ******** macro from mli816c.a
  3201                          .s
  3202  c0e8 a9c7d0              lda #.s
  3203  c0eb 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3589  c0ee a23800             	ldx #fiaddr
  3590  c0f1 2084c3             	jsr fihex24
  3591  c0f4 4cedcc             	jmp ficr
  3592                          
  3593                          	!zone fidelete
  3594                          fidelete			; D path: delete a file or an empty directory, after asking
  3595  c0f7 ad001d             	lda FI_ARG
  3596  c0fa 29ff00             	and #$00ff
  3597  c0fd d003               	bne +
  3598  c0ff 4c9cc0             	jmp fibad
  3599  c102 852c               +	sta fit2
  3600                          	+PUTS fidelq

; ******** macro from mli816c.a
  3201                          .s
  3202  c104 a9add0              lda #.s
  3203  c107 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3601  c10a a20000             	ldx #0
  3602  c10d bd011d             -	lda FI_ARG+1,x
  3603  c110 20e0cc             	jsr fiputc
  3604  c113 e8                 	inx
  3605  c114 e42c               	cpx fit2
  3606  c116 d0f5               	bne -
  3607                          	+PUTS fiynq

; ******** macro from mli816c.a
  3201                          .s
  3202  c118 a9b5d0              lda #.s
  3203  c11b 2003cd              jsr fiputs

; ******** Source: mli816c.a
  3608  c11e 209ecd             	jsr figetline
  3609  c121 a20000             	ldx #0
  3610  c124 bd001c             -	lda FI_LINE,x
  3611  c127 29ff00             	and #$00ff
  3612  c12a c92000             	cmp #' '
  3613  c12d d003               	bne +
  3614  c12f e8                 	inx
  3615  c130 80f2               	bra -
  3616  c132 092000             +	ora #$20		; (Y and y, and nothing else, OR $20 to y)
  3617  c135 c97900             	cmp #'y'
  3618  c138 d01a               	bne +
  3619  c13a a90100             	lda #1			; DESTROY
  3620  c13d 8d501c             	sta FI_PARM
  3621  c140 a9001d             	lda #FI_ARG
  3622  c143 8d511c             	sta FI_PARM+1
  3623  c146 9c531c             	stz FI_PARM+3
  3624                          	+MLI $c1

; ******** macro from mli816c.a
  3196                          .call
  3197  c149 2200a71d            jsl CBL+core_mli
  3198  c14d c1                  !byte .call
  3199  c14e 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3625  c151 4c96c0             	jmp fidone
  3626  c154 60                 +	rts
  3627                          
  3628                          	!zone fisplit
  3629                          fisplit				; split FI_ARG at its first space(s): FI_ARG = what's before,
  3630  c155 ad001d             	lda FI_ARG		; FI_ARG2 = what's after. Carry set if there aren't two parts
  3631  c158 29ff00             	and #$00ff
  3632  c15b 8528               	sta fit0		; the length
  3633  c15d a20000             	ldx #0
  3634  c160 e428               .s	cpx fit0
  3635  c162 b03c               	bcs .no			; no space: there's no second part
  3636  c164 bd011d             	lda FI_ARG+1,x
  3637  c167 29ff00             	and #$00ff
  3638  c16a c92000             	cmp #' '
  3639  c16d f003               	beq +
  3640  c16f e8                 	inx
  3641  c170 80ee               	bra .s
  3642  c172 8a                 +	txa			; (the argument has no leading spaces: X isn't 0)
  3643                          	+A8

; ******** macro from mli816c.a
   159  c173 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3644  c175 8d001d             	sta FI_ARG
  3645                          	+A16

; ******** macro from mli816c.a
   163  c178 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3646  c17a e8                 -	inx			; (trailing spaces are gone: something follows)
  3647  c17b bd011d             	lda FI_ARG+1,x
  3648  c17e 29ff00             	and #$00ff
  3649  c181 c92000             	cmp #' '
  3650  c184 f0f4               	beq -
  3651  c186 a00100             	ldy #1
  3652                          	+A8

; ******** macro from mli816c.a
   159  c189 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3653  c18b bd011d             -	lda FI_ARG+1,x
  3654  c18e 99601d             	sta FI_ARG2,y
  3655  c191 c8                 	iny
  3656  c192 e8                 	inx
  3657  c193 e428               	cpx fit0
  3658  c195 90f4               	bcc -
  3659  c197 88                 	dey
  3660  c198 98                 	tya
  3661  c199 8d601d             	sta FI_ARG2
  3662                          	+A16

; ******** macro from mli816c.a
   163  c19c c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3663  c19e 18                 	clc
  3664  c19f 60                 	rts
  3665  c1a0 38                 .no	sec
  3666  c1a1 60                 	rts
  3667                          
  3668                          	!zone finametype
  3669                          finametype			; a file type's name at FI_ARG+1,X: TXT, BIN, BAS, SYS ... (the
  3670  c1a2 9b                 	txy			; catalog's names, any case), a whole word -> A = the type, X
  3671  c1a3 98                 	tya			; past it, carry clear. Carry set (X kept) if it isn't one
  3672  c1a4 18                 	clc
  3673  c1a5 690300             	adc #3
  3674  c1a8 c528               	cmp fit0
  3675  c1aa f00d               	beq .w			; three characters left
  3676  c1ac b065               	bcs .no
  3677  c1ae b9041d             	lda FI_ARG+4,y		; a longer word?
  3678  c1b1 29ff00             	and #$00ff
  3679  c1b4 c92000             	cmp #' '
  3680  c1b7 d05a               	bne .no
  3681  c1b9 a20000             .w	ldx #0
  3682  c1bc e03800             .e	cpx #fitypesend - fitypes
  3683  c1bf f052               	beq .no
  3684  c1c1 bf2dd21d           	lda+3 CBL+fitypes+1,x
  3685  c1c5 29ff00             	and #$00ff
  3686  c1c8 8544               	sta fiv
  3687  c1ca b9011d             	lda FI_ARG+1,y
  3688  c1cd 2018c2             	jsr .up
  3689  c1d0 c544               	cmp fiv
  3690  c1d2 d039               	bne .nx
  3691  c1d4 bf2ed21d           	lda+3 CBL+fitypes+2,x
  3692  c1d8 29ff00             	and #$00ff
  3693  c1db 8544               	sta fiv
  3694  c1dd b9021d             	lda FI_ARG+2,y
  3695  c1e0 2018c2             	jsr .up
  3696  c1e3 c544               	cmp fiv
  3697  c1e5 d026               	bne .nx
  3698  c1e7 bf2fd21d           	lda+3 CBL+fitypes+3,x
  3699  c1eb 29ff00             	and #$00ff
  3700  c1ee 8544               	sta fiv
  3701  c1f0 b9031d             	lda FI_ARG+3,y
  3702  c1f3 2018c2             	jsr .up
  3703  c1f6 c544               	cmp fiv
  3704  c1f8 d013               	bne .nx
  3705  c1fa 6444               	stz fiv			; found
  3706  c1fc bf2cd21d           	lda+3 CBL+fitypes,x
  3707  c200 29ff00             	and #$00ff
  3708  c203 48                 	pha
  3709  c204 98                 	tya
  3710  c205 18                 	clc
  3711  c206 690300             	adc #3
  3712  c209 aa                 	tax
  3713  c20a 68                 	pla
  3714  c20b 18                 	clc
  3715  c20c 60                 	rts
  3716  c20d e8                 .nx	inx
  3717  c20e e8                 	inx
  3718  c20f e8                 	inx
  3719  c210 e8                 	inx
  3720  c211 80a9               	bra .e
  3721  c213 6444               .no	stz fiv
  3722  c215 bb                 	tyx
  3723  c216 38                 	sec
  3724  c217 60                 	rts
  3725  c218 29ff00             .up	and #$00ff		; A upper case
  3726  c21b c96100             	cmp #'a'
  3727  c21e 9008               	bcc +
  3728  c220 c97b00             	cmp #'z'+1
  3729  c223 b003               	bcs +
  3730  c225 e91f00             	sbc #$1f		; (carry clear: - $20)
  3731  c228 60                 +	rts
  3732                          
  3733                          	!zone fipathnums
  3734                          fipathnums			; FI_ARG as a path, then up to 2 hex numbers ($1234, 1234 or 1234h,
  3735  c229 ad001d             	lda FI_ARG		; up to $FFFFFF) and a TYPE=xx (00-FF, the same forms), separated
  3736  c22c 29ff00             	and #$00ff		; by spaces: the path -> FI_ARG2, the numbers -> fiaddr, filen,
  3737  c22f 8528               	sta fit0		; finct = how many; the type -> fitype ($06 if none: fihastype
  3738  c231 a90600             	lda #$06		; 0). Carry set if there's no path, a number isn't one, there
  3739  c234 8540               	sta fitype		; are more than 2, or more than one TYPE=
  3740  c236 6442               	stz fihastype
  3741  c238 a20000             	ldx #0
  3742                          	+A8

; ******** macro from mli816c.a
   159  c23b e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  3743  c23d e428               -	cpx fit0
  3744  c23f b00d               	bcs +
  3745  c241 bd011d             	lda FI_ARG+1,x
  3746  c244 c920               	cmp #' '
  3747  c246 f006               	beq +
  3748  c248 9d611d             	sta FI_ARG2+1,x
  3749  c24b e8                 	inx
  3750  c24c 80ef               	bra -
  3751  c24e 8a                 +	txa
  3752  c24f 8d601d             	sta FI_ARG2
  3753                          	+A16

; ******** macro from mli816c.a
   163  c252 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  3754  c254 e00000             	cpx #0
  3755  c257 d002               	bne +
  3756  c259 38                 	sec			; no path
  3757  c25a 60                 	rts
  3758  c25b 6436               +	stz finct
  3759  c25d 8002               	bra .n
  3760  c25f 18                 .ok	clc
  3761  c260 60                 	rts
  3762  c261 e428               .n	cpx fit0		; spaces
  3763  c263 b0fa               	bcs .ok
  3764  c265 bd011d             	lda FI_ARG+1,x
  3765  c268 29ff00             	and #$00ff
  3766  c26b c92000             	cmp #' '
  3767  c26e d003               	bne .h
  3768  c270 e8                 	inx
  3769  c271 80ee               	bra .n
  3770  c273 20a2c1             .h	jsr finametype		; a type's name on its own: as TYPE=name
  3771  c276 b010               	bcs .h2
  3772  c278 a442               	ldy fihastype
  3773  c27a f002               	beq +
  3774  c27c 38                 	sec			; a second type
  3775  c27d 60                 	rts
  3776  c27e 8540               +	sta fitype
  3777  c280 a90100             	lda #1
  3778  c283 8542               	sta fihastype
  3779  c285 82d9ff             	brl .n
  3780  c288 642c               .h2	stz fit2		; fit2: 0 a number, 1 the type
  3781  c28a 6444               	stz fiv
  3782  c28c 6446               	stz fiv+2
  3783  c28e 642a               	stz fit1		; its digits
  3784  c290 8a                 	txa			; TYPE= (any case)?
  3785  c291 18                 	clc
  3786  c292 690500             	adc #5
  3787  c295 c528               	cmp fit0
  3788  c297 f002               	beq +
  3789  c299 b048               	bcs .num
  3790  c29b 862a               +	stx fit1		; (where the token starts)
  3791  c29d a9d3d0             	lda #fitypeeq
  3792  c2a0 8500               	sta fisp
  3793  c2a2 a91d00             	lda #CBL >> 16
  3794  c2a5 8502               	sta fisp+2
  3795  c2a7 a00000             	ldy #0
  3796  c2aa bd011d             -	lda FI_ARG+1,x
  3797  c2ad 29df00             	and #$00df
  3798  c2b0 8544               	sta fiv
  3799  c2b2 b700               	lda [fisp],y
  3800  c2b4 29df00             	and #$00df
  3801  c2b7 c544               	cmp fiv
  3802  c2b9 d022               	bne .notype
  3803  c2bb e8                 	inx
  3804  c2bc c8                 	iny
  3805  c2bd c00500             	cpy #5
  3806  c2c0 d0e8               	bne -
  3807  c2c2 6444               	stz fiv
  3808  c2c4 642a               	stz fit1
  3809  c2c6 a542               	lda fihastype
  3810  c2c8 d058               	bne .no			; a second TYPE=
  3811  c2ca e62c               	inc fit2
  3812  c2cc 20a2c1             	jsr finametype		; TYPE=name
  3813  c2cf b019               	bcs .dol
  3814  c2d1 8540               	sta fitype
  3815  c2d3 a90100             	lda #1
  3816  c2d6 8542               	sta fihastype
  3817  c2d8 642c               	stz fit2
  3818  c2da 8284ff             	brl .n
  3819  c2dd 6444               .notype	stz fiv			; (a number: back to the token's start)
  3820  c2df a62a               	ldx fit1
  3821  c2e1 642a               	stz fit1
  3822  c2e3 a536               .num	lda finct
  3823  c2e5 c90200             	cmp #2
  3824  c2e8 f038               	beq .no			; a third number
  3825  c2ea bd011d             .dol	lda FI_ARG+1,x
  3826  c2ed 29ff00             	and #$00ff
  3827  c2f0 c92400             	cmp #'$'
  3828  c2f3 d001               	bne .d
  3829  c2f5 e8                 	inx
  3830  c2f6 e428               .d	cpx fit0
  3831  c2f8 b05c               	bcs .de
  3832  c2fa bd011d             	lda FI_ARG+1,x
  3833  c2fd 29ff00             	and #$00ff
  3834  c300 c92000             	cmp #' '
  3835  c303 f051               	beq .de
  3836  c305 c96100             	cmp #'a'
  3837  c308 9003               	bcc +
  3838  c30a e92000             	sbc #$20
  3839  c30d c94800             +	cmp #'H'		; a final h
  3840  c310 d012               	bne .dg
  3841  c312 e8                 	inx
  3842  c313 e428               	cpx fit0
  3843  c315 b03f               	bcs .de
  3844  c317 bd011d             	lda FI_ARG+1,x
  3845  c31a 29ff00             	and #$00ff
  3846  c31d c92000             	cmp #' '
  3847  c320 f034               	beq .de
  3848  c322 38                 .no	sec
  3849  c323 60                 	rts
  3850  c324 38                 .dg	sec
  3851  c325 e93000             	sbc #'0'
  3852  c328 90f8               	bcc .no
  3853  c32a c90a00             	cmp #10
  3854  c32d 900d               	bcc .dv
  3855  c32f e90700             	sbc #'A'-'0'-10
  3856  c332 c90a00             	cmp #10
  3857  c335 90eb               	bcc .no
  3858  c337 c91000             	cmp #16
  3859  c33a b0e6               	bcs .no
  3860  c33c a00400             .dv	ldy #4
  3861  c33f 0644               -	asl fiv
  3862  c341 2646               	rol fiv+2
  3863  c343 88                 	dey
  3864  c344 d0f9               	bne -
  3865  c346 0544               	ora fiv
  3866  c348 8544               	sta fiv
  3867  c34a a546               	lda fiv+2
  3868  c34c c90001             	cmp #$0100
  3869  c34f b0d1               	bcs .no			; past $FFFFFF
  3870  c351 e62a               	inc fit1
  3871  c353 e8                 	inx
  3872  c354 80a0               	bra .d
  3873  c356 a52a               .de	lda fit1
  3874  c358 f0c8               	beq .no			; no digits
  3875  c35a a52c               	lda fit2
  3876  c35c f012               	beq .nm
  3877  c35e a546               	lda fiv+2		; the type: $00-$FF
  3878  c360 d0c0               	bne .no
  3879  c362 a544               	lda fiv
  3880  c364 c90001             	cmp #$0100
  3881  c367 b0b9               	bcs .no
  3882  c369 8540               	sta fitype
  3883  c36b e642               	inc fihastype
  3884  c36d 4c61c2             	jmp .n
  3885  c370 a536               .nm	lda finct
  3886  c372 0a                 	asl
  3887  c373 0a                 	asl
  3888  c374 a8                 	tay
  3889  c375 a544               	lda fiv
  3890  c377 993812             	sta+2 FIDP+fiaddr,y
  3891  c37a a546               	lda fiv+2
  3892  c37c 993a12             	sta+2 FIDP+fiaddr+2,y
  3893  c37f e636               	inc finct
  3894  c381 4c61c2             	jmp .n
  3895                          
  3896                          fihex24				; the 24 bit number at the direct page address X, in hex
  3897  c384 b502               	lda 2,x
  3898  c386 201bcd             	jsr fihex8
  3899  c389 b501               	lda 1,x
  3900  c38b 201bcd             	jsr fihex8
  3901  c38e b500               	lda 0,x
  3902  c390 4c1bcd             	jmp fihex8
  3903                          
  3904                          	!zone fibsave
  3905                          fibsave				; S: save filen bytes at fiaddr as the file FI_ARG2, of type
  3906  c393 6448               	stz fikref1		; fitype (aux type: the address' low 16 bits). A file of that
  3907  c395 644a               	stz fikref2		; name and type is replaced; a directory or another type: $4A.
  3908  c397 209ec6             	jsr fiendchk		; Past $200000: $56
  3909  c39a a95600             	lda #$56
  3910  c39d 9001               	bcc +
  3911  c39f 60                 	rts
  3912  c3a0 a2601d             +	ldx #FI_ARG2		; is it there?
  3913  c3a3 2035c6             	jsr figetinfo
  3914  c3a6 9006               	bcc .there
  3915  c3a8 c94600             	cmp #$46
  3916  c3ab f023               	beq .make
  3917  c3ad 60                 	rts
  3918  c3ae adb81d             .there	lda FI_INFO+8
  3919  c3b1 29ff00             	and #$00ff
  3920  c3b4 c90d00             	cmp #$0d
  3921  c3b7 b00a               	bcs .e4a		; a directory or a volume
  3922  c3b9 adb51d             	lda FI_INFO+5
  3923  c3bc 29ff00             	and #$00ff
  3924  c3bf c540               	cmp fitype
  3925  c3c1 f005               	beq +
  3926  c3c3 a94a00             .e4a	lda #$4a
  3927  c3c6 38                 	sec
  3928  c3c7 60                 	rts
  3929  c3c8 a2601d             +	ldx #FI_ARG2		; DESTROY the old one
  3930  c3cb 2026c6             	jsr fidestroy
  3931  c3ce b05c               	bcs .x
  3932  c3d0 a90700             .make	lda #7			; CREATE it: aux type = the address, dated now
  3933  c3d3 a2601d             	ldx #FI_ARG2
  3934  c3d6 201cc6             	jsr fiparm
  3935  c3d9 a540               	lda fitype
  3936  c3db eb                 	xba
  3937  c3dc 09c300             	ora #$00c3
  3938  c3df 8d541c             	sta FI_PARM+4
  3939  c3e2 a538               	lda fiaddr
  3940  c3e4 8d561c             	sta FI_PARM+6
  3941  c3e7 a90100             	lda #$0001
  3942  c3ea 8d581c             	sta FI_PARM+8
  3943  c3ed 9c591c             	stz FI_PARM+9
  3944  c3f0 9c5b1c             	stz FI_PARM+11
  3945                          	+MLI $c0

; ******** macro from mli816c.a
  3196                          .call
  3197  c3f3 2200a71d            jsl CBL+core_mli
  3198  c3f7 c0                  !byte .call
  3199  c3f8 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3946  c3fb b02f               	bcs .x
  3947  c3fd a2601d             	ldx #FI_ARG2
  3948  c400 a900a0             	lda #FI_IOBUF & $ffff
  3949  c403 204ac6             	jsr fiopen
  3950  c406 b025               	bcs fiundo
  3951  c408 854a               	sta fikref2
  3952  c40a 20b6c6             	jsr fistart		; WRITE it, 32K at a time
  3953  c40d a554               -	lda firest
  3954  c40f 0556               	ora firest+2
  3955  c411 f014               	beq +
  3956  c413 a64a               	ldx fikref2
  3957  c415 20c7c6             	jsr fipiece
  3958                          	+MLI $cb

; ******** macro from mli816c.a
  3196                          .call
  3197  c418 2200a71d            jsl CBL+core_mli
  3198  c41c cb                  !byte .call
  3199  c41d 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  3959  c420 b00b               	bcs fiundo
  3960  c422 20ecc6             	jsr fiadvance
  3961  c425 80e6               	bra -
  3962  c427 206cc6             +	jsr ficlose
  3963  c42a b001               	bcs fiundo
  3964  c42c 60                 .x	rts
  3965                          
  3966                          fiundo				; (S, CO) close what's open and delete the file FI_ARG2
  3967  c42d 48                 	pha			; with carry set and A = the error (in A)
  3968  c42e 206cc6             	jsr ficlose
  3969  c431 a2601d             	ldx #FI_ARG2
  3970  c434 2026c6             	jsr fidestroy
  3971  c437 68                 	pla
  3972  c438 38                 	sec
  3973  c439 60                 	rts
  3974                          
  3975                          	!zone fibload
  3976                          fibload				; L: load the file FI_ARG2 at fiaddr (all of it): filen = its
  3977  c43a 6448               	stz fikref1		; length. Past $200000, or (some of it) into the MLI's and
  3978  c43c 644a               	stz fikref2		; the filer's memory ($1000-$1FFF) or the I/O buffer: $56
  3979  c43e a2601d             	ldx #FI_ARG2
  3980  c441 2035c6             	jsr figetinfo
  3981  c444 9001               	bcc +
  3982  c446 60                 	rts
  3983  c447 adb81d             +	lda FI_INFO+8
  3984  c44a 29ff00             	and #$00ff
  3985  c44d c90d00             	cmp #$0d
  3986  c450 9004               	bcc +
  3987  c452 a94b00             	lda #$4b		; a directory or a volume
  3988  c455 60                 	rts
  3989  c456 a2601d             +	ldx #FI_ARG2
  3990  c459 a900a0             	lda #FI_IOBUF & $ffff
  3991  c45c 204ac6             	jsr fiopen
  3992  c45f 9001               	bcc +
  3993  c461 60                 	rts
  3994  c462 8548               +	sta fikref1
  3995  c464 a90200             	lda #2			; GET_EOF -> filen
  3996  c467 8d501c             	sta FI_PARM
  3997  c46a a548               	lda fikref1
  3998  c46c 8d511c             	sta FI_PARM+1
  3999                          	+MLI $d1

; ******** macro from mli816c.a
  3196                          .call
  3197  c46f 2200a71d            jsl CBL+core_mli
  3198  c473 d1                  !byte .call
  3199  c474 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4000  c477 b064               	bcs .c
  4001  c479 ad521c             	lda FI_PARM+2
  4002  c47c 853c               	sta filen
  4003  c47e ad541c             	lda FI_PARM+4
  4004  c481 29ff00             	and #$00ff
  4005  c484 853e               	sta filen+2
  4006  c486 209ec6             	jsr fiendchk		; where it goes: in memory,
  4007  c489 a95600             	lda #$56
  4008  c48c b04f               	bcs .c
  4009  c48e a53c               	lda filen
  4010  c490 053e               	ora filen+2
  4011  c492 f029               	beq .rd
  4012  c494 a54c               	lda fitop		; and clear of what's in use: fitop = the last byte. As
  4013  c496 d002               	bne +			; all the limits are on $100 boundaries, the page numbers
  4014  c498 c64e               	dec fitop+2		; (fiaddr+1, fitop+1) are compared
  4015  c49a c64c               +	dec fitop
  4016  c49c a539               	lda fiaddr+1		; [$1000, $2000)
  4017  c49e c92000             	cmp #$0020
  4018  c4a1 b007               	bcs +
  4019  c4a3 a54d               	lda fitop+1
  4020  c4a5 c91000             	cmp #$0010
  4021  c4a8 b00e               	bcs .bad
  4022  c4aa a539               +	lda fiaddr+1		; [$17A000, $17A400)
  4023  c4ac c9a417             	cmp #(FI_IOBUF + 1024) >> 8
  4024  c4af b00c               	bcs .rd
  4025  c4b1 a54d               	lda fitop+1
  4026  c4b3 c9a017             	cmp #FI_IOBUF >> 8
  4027  c4b6 9005               	bcc .rd
  4028  c4b8 a95600             .bad	lda #$56
  4029  c4bb 8020               	bra .c
  4030  c4bd 20b6c6             .rd	jsr fistart		; READ it, 32K at a time
  4031  c4c0 a554               -	lda firest
  4032  c4c2 0556               	ora firest+2
  4033  c4c4 f01e               	beq .done
  4034  c4c6 a648               	ldx fikref1
  4035  c4c8 20c7c6             	jsr fipiece
  4036                          	+MLI $ca

; ******** macro from mli816c.a
  3196                          .call
  3197  c4cb 2200a71d            jsl CBL+core_mli
  3198  c4cf ca                  !byte .call
  3199  c4d0 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4037  c4d3 b008               	bcs .c
  4038  c4d5 20ecc6             	jsr fiadvance
  4039  c4d8 d0e6               	bne -
  4040  c4da a94c00             	lda #$4c		; (nothing came: it's shorter than it was)
  4041  c4dd 48                 .c	pha			; close it, keep the error
  4042  c4de 206cc6             	jsr ficlose
  4043  c4e1 68                 	pla
  4044  c4e2 38                 	sec
  4045  c4e3 60                 .x	rts
  4046  c4e4 206cc6             .done	jsr ficlose
  4047  c4e7 60                 	rts
  4048                          
  4049                          	!zone ficopy
  4050                          ficopy				; CO: copy the file FI_ARG to FI_ARG2 (which mustn't be there:
  4051  c4e8 6448               	stz fikref1		; $47) with the same contents, types, access and dates. A
  4052  c4ea 644a               	stz fikref2		; directory can't be copied ($4B). If anything goes wrong once
  4053  c4ec a2001d             	ldx #FI_ARG		; the copy exists, it's closed and deleted again
  4054  c4ef 2035c6             	jsr figetinfo
  4055  c4f2 9001               	bcc +
  4056  c4f4 60                 	rts
  4057  c4f5 adb81d             +	lda FI_INFO+8
  4058  c4f8 29ff00             	and #$00ff
  4059  c4fb c90d00             	cmp #$0d
  4060  c4fe 9004               	bcc +
  4061  c500 a94b00             	lda #$4b		; a directory or a volume
  4062  c503 60                 	rts
  4063  c504 a90700             +	lda #7			; CREATE the copy: unlocked, the source's types and
  4064  c507 a2601d             	ldx #FI_ARG2		; creation date
  4065  c50a 201cc6             	jsr fiparm
  4066  c50d adb41d             	lda FI_INFO+4
  4067  c510 2900ff             	and #$ff00
  4068  c513 09c300             	ora #$00c3
  4069  c516 8d541c             	sta FI_PARM+4
  4070  c519 adb61d             	lda FI_INFO+6
  4071  c51c 8d561c             	sta FI_PARM+6
  4072  c51f a90100             	lda #$0001
  4073  c522 8d581c             	sta FI_PARM+8
  4074  c525 adbf1d             	lda FI_INFO+15
  4075  c528 8d591c             	sta FI_PARM+9
  4076  c52b adc11d             	lda FI_INFO+17
  4077  c52e 8d5b1c             	sta FI_PARM+11
  4078                          	+MLI $c0

; ******** macro from mli816c.a
  3196                          .call
  3197  c531 2200a71d            jsl CBL+core_mli
  3198  c535 c0                  !byte .call
  3199  c536 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4079  c539 9001               	bcc +			; (nothing made yet: there's nothing to undo)
  4080  c53b 60                 	rts
  4081  c53c a2001d             +	ldx #FI_ARG		; OPEN both
  4082  c53f a900a0             	lda #FI_IOBUF & $ffff
  4083  c542 204ac6             	jsr fiopen
  4084  c545 b04a               	bcs .undo
  4085  c547 8548               	sta fikref1
  4086  c549 a2601d             	ldx #FI_ARG2
  4087  c54c a900a4             	lda #FI_IOBUF2 & $ffff
  4088  c54f 204ac6             	jsr fiopen
  4089  c552 b03d               	bcs .undo
  4090  c554 854a               	sta fikref2
  4091  c556 a900a8             	lda #FI_KBUF & $ffff
  4092  c559 8550               	sta fiptr
  4093  c55b a91700             	lda #FI_KBUF >> 16
  4094  c55e 8552               	sta fiptr+2
  4095  c560 6456               	stz firest+2
  4096  c562 a90010             .rd	lda #FIBUFSZ		; READ a piece of the source,
  4097  c565 8554               	sta firest
  4098  c567 a648               	ldx fikref1
  4099  c569 20c7c6             	jsr fipiece
  4100                          	+MLI $ca

; ******** macro from mli816c.a
  3196                          .call
  3197  c56c 2200a71d            jsl CBL+core_mli
  3198  c570 ca                  !byte .call
  3199  c571 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4101  c574 9007               	bcc +
  4102  c576 c94c00             	cmp #$4c
  4103  c579 f019               	beq .done
  4104  c57b 8014               	bra .undo
  4105  c57d ad571c             +	lda FI_PARM+7		; and WRITE what came
  4106  c580 8554               	sta firest
  4107  c582 a64a               	ldx fikref2
  4108  c584 20c7c6             	jsr fipiece
  4109                          	+MLI $cb

; ******** macro from mli816c.a
  3196                          .call
  3197  c587 2200a71d            jsl CBL+core_mli
  3198  c58b cb                  !byte .call
  3199  c58c 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4110  c58f 90d1               	bcc .rd
  4111  c591 4c2dc4             .undo	jmp fiundo
  4112  c594 206cc6             .done	jsr ficlose
  4113  c597 b0f8               	bcs .undo
  4114  c599 a90700             	lda #7			; the source's access, types and modification date
  4115  c59c a2601d             	ldx #FI_ARG2
  4116  c59f 201cc6             	jsr fiparm
  4117  c5a2 adb41d             	lda FI_INFO+4
  4118  c5a5 8d541c             	sta FI_PARM+4
  4119  c5a8 adb61d             	lda FI_INFO+6
  4120  c5ab 8d561c             	sta FI_PARM+6
  4121  c5ae 9c581c             	stz FI_PARM+8
  4122  c5b1 9c591c             	stz FI_PARM+9
  4123  c5b4 adbb1d             	lda FI_INFO+11
  4124  c5b7 8d5b1c             	sta FI_PARM+11
  4125  c5ba adbd1d             	lda FI_INFO+13
  4126  c5bd 8d5d1c             	sta FI_PARM+13
  4127                          	+MLI $c3

; ******** macro from mli816c.a
  3196                          .call
  3197  c5c0 2200a71d            jsl CBL+core_mli
  3198  c5c4 c3                  !byte .call
  3199  c5c5 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4128  c5c8 b0c7               	bcs .undo
  4129  c5ca 60                 .x	rts
  4130                          
  4131                          	!zone fisettype
  4132                          fisettype			; T: the file FI_ARG2's type becomes fitype (its access, aux
  4133  c5cb a2601d             	ldx #FI_ARG2		; type and modification date kept). A directory or a volume:
  4134  c5ce 2035c6             	jsr figetinfo		; $4B
  4135  c5d1 b048               	bcs .x
  4136  c5d3 adb81d             	lda FI_INFO+8
  4137  c5d6 29ff00             	and #$00ff
  4138  c5d9 c90d00             	cmp #$0d
  4139  c5dc 9004               	bcc +
  4140  c5de a94b00             	lda #$4b
  4141  c5e1 60                 	rts
  4142  c5e2 a90700             +	lda #7
  4143  c5e5 a2601d             	ldx #FI_ARG2
  4144  c5e8 201cc6             	jsr fiparm
  4145  c5eb adb41d             	lda FI_INFO+4		; the access, the new type
  4146  c5ee 29ff00             	and #$00ff
  4147  c5f1 8528               	sta fit0
  4148  c5f3 a540               	lda fitype
  4149  c5f5 eb                 	xba
  4150  c5f6 0528               	ora fit0
  4151  c5f8 8d541c             	sta FI_PARM+4
  4152  c5fb adb61d             	lda FI_INFO+6
  4153  c5fe 8d561c             	sta FI_PARM+6
  4154  c601 9c581c             	stz FI_PARM+8
  4155  c604 9c591c             	stz FI_PARM+9
  4156  c607 adbb1d             	lda FI_INFO+11
  4157  c60a 8d5b1c             	sta FI_PARM+11
  4158  c60d adbd1d             	lda FI_INFO+13
  4159  c610 8d5d1c             	sta FI_PARM+13
  4160                          	+MLI $c3

; ******** macro from mli816c.a
  3196                          .call
  3197  c613 2200a71d            jsl CBL+core_mli
  3198  c617 c3                  !byte .call
  3199  c618 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4161  c61b 60                 .x	rts
  4162                          
  4163                          	!zone fihelpers
  4164                          fiparm				; FI_PARM: the parameter count A, the pathname X (bank 0)
  4165  c61c 8d501c             	sta FI_PARM		; (+4 is cleared)
  4166  c61f 8e511c             	stx FI_PARM+1
  4167  c622 9c531c             	stz FI_PARM+3
  4168  c625 60                 	rts
  4169                          
  4170                          fidestroy			; DESTROY the path X (bank 0): carry set, A = the error
  4171  c626 a90100             	lda #1
  4172  c629 201cc6             	jsr fiparm
  4173                          	+MLI $c1

; ******** macro from mli816c.a
  3196                          .call
  3197  c62c 2200a71d            jsl CBL+core_mli
  3198  c630 c1                  !byte .call
  3199  c631 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4174  c634 60                 	rts
  4175                          
  4176                          figetinfo			; GET_FILE_INFO of the path X (bank 0) into FI_INFO: carry set,
  4177  c635 a90a00             	lda #$0a		; A = the error
  4178  c638 8db01d             	sta FI_INFO
  4179  c63b 8eb11d             	stx FI_INFO+1
  4180  c63e 9cb31d             	stz FI_INFO+3
  4181  c641 2200a71d           	jsl CBL+core_mli
  4182  c645 c4                 	!byte $c4
  4183  c646 b01d00             	!24 FI_INFO
  4184  c649 60                 	rts
  4185                          
  4186                          fiopen				; OPEN the path X (bank 0) with the I/O buffer $17:A -> A = the
  4187  c64a 48                 	pha			; ref_num, or carry set and A = the error
  4188  c64b a90300             	lda #3
  4189  c64e 201cc6             	jsr fiparm
  4190  c651 68                 	pla
  4191  c652 8d541c             	sta FI_PARM+4
  4192  c655 a91700             	lda #FI_IOBUF >> 16
  4193  c658 8d561c             	sta FI_PARM+6
  4194                          	+MLI $c8

; ******** macro from mli816c.a
  3196                          .call
  3197  c65b 2200a71d            jsl CBL+core_mli
  3198  c65f c8                  !byte .call
  3199  c660 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4195  c663 b006               	bcs +
  4196  c665 ad571c             	lda FI_PARM+7
  4197  c668 29ff00             	and #$00ff
  4198  c66b 60                 +	rts
  4199                          
  4200                          ficlose				; CLOSE the files fikref2 and fikref1 (those open): carry set and
  4201  c66c 6458               	stz fikerr		; A = the first error
  4202  c66e a64a               	ldx fikref2
  4203  c670 644a               	stz fikref2
  4204  c672 2082c6             	jsr .one
  4205  c675 a648               	ldx fikref1
  4206  c677 6448               	stz fikref1
  4207  c679 2082c6             	jsr .one
  4208  c67c a558               	lda fikerr
  4209  c67e c90100             	cmp #1
  4210  c681 60                 	rts
  4211  c682 f019               .one	beq +			; (Z: X is 0)
  4212  c684 a90100             	lda #1
  4213  c687 8d501c             	sta FI_PARM
  4214  c68a 8e511c             	stx FI_PARM+1
  4215                          	+MLI $cc

; ******** macro from mli816c.a
  3196                          .call
  3197  c68d 2200a71d            jsl CBL+core_mli
  3198  c691 cc                  !byte .call
  3199  c692 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4216  c695 9006               	bcc +
  4217  c697 a658               	ldx fikerr
  4218  c699 d002               	bne +
  4219  c69b 8558               	sta fikerr
  4220  c69d 60                 +	rts
  4221                          
  4222                          fiendchk			; fitop = fiaddr + filen: carry set if it's past $200000
  4223  c69e a538               	lda fiaddr
  4224  c6a0 18                 	clc
  4225  c6a1 653c               	adc filen
  4226  c6a3 854c               	sta fitop
  4227  c6a5 a53a               	lda fiaddr+2
  4228  c6a7 653e               	adc filen+2
  4229  c6a9 854e               	sta fitop+2
  4230  c6ab c92000             	cmp #$0020
  4231  c6ae d005               	bne +
  4232  c6b0 a54c               	lda fitop
  4233  c6b2 c90100             	cmp #1
  4234  c6b5 60                 +	rts
  4235                          
  4236                          fistart				; fiptr = fiaddr, firest = filen
  4237  c6b6 a538               	lda fiaddr
  4238  c6b8 8550               	sta fiptr
  4239  c6ba a53a               	lda fiaddr+2
  4240  c6bc 8552               	sta fiptr+2
  4241  c6be a53c               	lda filen
  4242  c6c0 8554               	sta firest
  4243  c6c2 a53e               	lda filen+2
  4244  c6c4 8556               	sta firest+2
  4245  c6c6 60                 	rts
  4246                          
  4247                          fipiece				; FI_PARM for a READ or WRITE of the ref_num X: the next piece
  4248  c6c7 a90400             	lda #4			; (firest, up to 32K) at fiptr
  4249  c6ca 8d501c             	sta FI_PARM
  4250  c6cd 8e511c             	stx FI_PARM+1
  4251  c6d0 a550               	lda fiptr
  4252  c6d2 8d521c             	sta FI_PARM+2
  4253  c6d5 a552               	lda fiptr+2
  4254  c6d7 8d541c             	sta FI_PARM+4
  4255  c6da a556               	lda firest+2
  4256  c6dc d007               	bne +
  4257  c6de a554               	lda firest
  4258  c6e0 c90180             	cmp #$8001
  4259  c6e3 9003               	bcc ++
  4260  c6e5 a90080             +	lda #$8000
  4261  c6e8 8d551c             ++	sta FI_PARM+5
  4262  c6eb 60                 	rts
  4263                          
  4264                          fiadvance			; past the piece moved: fiptr += the trans_count, firest -= it;
  4265  c6ec a550               	lda fiptr		; A = the trans_count (Z if it's 0)
  4266  c6ee 18                 	clc
  4267  c6ef 6d571c             	adc FI_PARM+7
  4268  c6f2 8550               	sta fiptr
  4269  c6f4 a552               	lda fiptr+2
  4270  c6f6 690000             	adc #0
  4271  c6f9 8552               	sta fiptr+2
  4272  c6fb a554               	lda firest
  4273  c6fd 38                 	sec
  4274  c6fe ed571c             	sbc FI_PARM+7
  4275  c701 8554               	sta firest
  4276  c703 a556               	lda firest+2
  4277  c705 e90000             	sbc #0
  4278  c708 8556               	sta firest+2
  4279  c70a ad571c             	lda FI_PARM+7
  4280  c70d 60                 	rts
  4281                          
  4282                          ; ---------------------------------------------------------------- TYPE, HEXDUMP
  4283                          
  4284                          	!zone fishow
  4285                          fityshow			; TYPE path: show a file as text
  4286  c70e a90000             	lda #0
  4287  c711 8003               	bra +
  4288                          fihexcmd			; H path (HEXDUMP): show a file in hex
  4289  c713 a90100             	lda #1
  4290  c716 855a               +	sta fishex
  4291  c718 ad001d             	lda FI_ARG
  4292  c71b 29ff00             	and #$00ff
  4293  c71e d003               	bne +
  4294  c720 4c9cc0             	jmp fibad
  4295  c723 2029c7             +	jsr fishowfile
  4296  c726 4c96c0             	jmp fidone
  4297                          
  4298                          fishowfile			; TYPE (fishex 0) or HEXDUMP (fishex 1) the file FI_ARG, a screen
  4299  c729 6448               	stz fikref1		; at a time ("-- press space to continue --": any other key
  4300  c72b 644a               	stz fikref2		; stops). TYPE shows it as text (bit 7 ignored; a return or a
  4301  c72d 645c               	stz firow		; line feed starts a new line, a return then a line feed is
  4302  c72f 645e               	stz ficol		; one; other control characters are dots); HEXDUMP as an
  4303  c731 6464               	stz filastcr		; offset, 16 bytes in hex and as text (8, no text, in 40
  4304  c733 6466               	stz fihn		; columns). Carry set and A = the error
  4305  c735 6468               	stz fioff
  4306  c737 646a               	stz fioff+2
  4307  c739 a95000             	lda #80
  4308  c73c 8562               	sta fiscrw
  4309  c73e a92100             	lda #33
  4310  c741 8560               	sta firows
  4311  c743 af20fc1b           	lda FI_VIDMODE
  4312  c747 29ff00             	and #$00ff
  4313  c74a c90800             	cmp #8
  4314  c74d d00a               	bne +
  4315  c74f a92800             	lda #40
  4316  c752 8562               	sta fiscrw
  4317  c754 a91000             	lda #16
  4318  c757 8560               	sta firows
  4319  c759 a2001d             +	ldx #FI_ARG
  4320  c75c a900a0             	lda #FI_IOBUF & $ffff
  4321  c75f 204ac6             	jsr fiopen
  4322  c762 9001               	bcc +
  4323  c764 60                 	rts
  4324  c765 8548               +	sta fikref1
  4325  c767 a900a8             .rd	lda #FI_KBUF & $ffff	; READ 512 bytes
  4326  c76a 8550               	sta fiptr
  4327  c76c a91700             	lda #FI_KBUF >> 16
  4328  c76f 8552               	sta fiptr+2
  4329  c771 a90002             	lda #512
  4330  c774 8554               	sta firest
  4331  c776 6456               	stz firest+2
  4332  c778 a648               	ldx fikref1
  4333  c77a 20c7c6             	jsr fipiece
  4334                          	+MLI $ca

; ******** macro from mli816c.a
  3196                          .call
  3197  c77d 2200a71d            jsl CBL+core_mli
  3198  c781 ca                  !byte .call
  3199  c782 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4335  c785 901b               	bcc .got
  4336  c787 c94c00             	cmp #$4c
  4337  c78a d05c               	bne .c
  4338  c78c a55a               	lda fishex		; the end: the last part line, or a new line
  4339  c78e f009               	beq +
  4340  c790 a566               	lda fihn
  4341  c792 f051               	beq .ok
  4342  c794 206cc8             	jsr fihexline
  4343  c797 804c               	bra .ok
  4344  c799 a55e               +	lda ficol
  4345  c79b f048               	beq .ok
  4346  c79d 2028c8             	jsr fipnl
  4347  c7a0 8043               	bra .ok
  4348  c7a2 ad571c             .got	lda FI_PARM+7
  4349  c7a5 857c               	sta ficnt
  4350  c7a7 647e               	stz fiidx
  4351  c7a9 a57e               .b	lda fiidx
  4352  c7ab c57c               	cmp ficnt
  4353  c7ad f0b8               	beq .rd
  4354  c7af aa                 	tax
  4355  c7b0 bf00a817           	lda+3 FI_KBUF,x
  4356  c7b4 29ff00             	and #$00ff
  4357  c7b7 e67e               	inc fiidx
  4358  c7b9 a65a               	ldx fishex
  4359  c7bb d007               	bne .hx
  4360  c7bd 20efc7             	jsr fitchar
  4361  c7c0 b023               	bcs .ok			; stopped
  4362  c7c2 80e5               	bra .b
  4363  c7c4 a666               .hx	ldx fihn
  4364                          	+A8

; ******** macro from mli816c.a
   159  c7c6 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4365  c7c8 956c               	sta fihl,x
  4366                          	+A16

; ******** macro from mli816c.a
   163  c7ca c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4367  c7cc e8                 	inx
  4368  c7cd 8666               	stx fihn
  4369  c7cf a91000             	lda #16
  4370  c7d2 a662               	ldx fiscrw
  4371  c7d4 e02800             	cpx #40
  4372  c7d7 d003               	bne +
  4373  c7d9 a90800             	lda #8
  4374  c7dc c566               +	cmp fihn
  4375  c7de d0c9               	bne .b
  4376  c7e0 206cc8             	jsr fihexline
  4377  c7e3 90c4               	bcc .b
  4378  c7e5 4c6cc6             .ok	jmp ficlose		; (its error, if any)
  4379  c7e8 48                 .c	pha			; close it, keep the error
  4380  c7e9 206cc6             	jsr ficlose
  4381  c7ec 68                 	pla
  4382  c7ed 38                 	sec
  4383  c7ee 60                 	rts
  4384                          
  4385                          	!zone fitchar
  4386                          fitchar				; TYPE: show the byte A. Carry set if the reader stopped it
  4387  c7ef 297f00             	and #$007f
  4388  c7f2 c90d00             	cmp #$0d
  4389  c7f5 d004               	bne +
  4390  c7f7 8564               	sta filastcr
  4391  c7f9 802d               	bra fipnl
  4392  c7fb c90a00             +	cmp #$0a
  4393  c7fe d008               	bne .c
  4394  c800 a564               	lda filastcr
  4395  c802 f024               	beq fipnl
  4396  c804 6464               	stz filastcr		; (a return, then a line feed)
  4397  c806 18                 	clc
  4398  c807 60                 	rts
  4399  c808 6464               .c	stz filastcr
  4400  c80a c92000             	cmp #' '
  4401  c80d 9005               	bcc .dot
  4402  c80f c97f00             	cmp #$7f
  4403  c812 d003               	bne +
  4404  c814 a92e00             .dot	lda #'.'
  4405  c817 20e0cc             +	jsr fiputc
  4406  c81a e65e               	inc ficol
  4407  c81c a55e               	lda ficol
  4408  c81e c562               	cmp fiscrw
  4409  c820 9004               	bcc .ok
  4410  c822 645e               	stz ficol		; the screen wrapped the line
  4411  c824 8007               	bra fiprow
  4412  c826 18                 .ok	clc
  4413  c827 60                 	rts
  4414                          
  4415                          	!zone fipnl
  4416                          fipnl				; a new line, counted (and a pause when the screen is full).
  4417  c828 20edcc             	jsr ficr		; Carry set if the reader stops
  4418  c82b 645e               	stz ficol
  4419                          fiprow				; one more row on the screen: at a full screen, "-- press space
  4420  c82d e65c               	inc firow		; to continue --" and a key: space goes on (carry clear),
  4421  c82f a55c               	lda firow		; anything else stops (carry set)
  4422  c831 c560               	cmp firows
  4423  c833 9035               	bcc .ok
  4424  c835 645c               	stz firow
  4425                          	+PUTS fimore

; ******** macro from mli816c.a
  3201                          .s
  3202  c837 a9d8d0              lda #.s
  3203  c83a 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4426  c83d 20e6c8             	jsr figetkey
  4427  c840 48                 	pha
  4428  c841 a20000             	ldx #0			; rub the prompt out
  4429  c844 bfd8d01d           -	lda+3 CBL+fimore,x
  4430  c848 29ff00             	and #$00ff
  4431  c84b f015               	beq +
  4432  c84d a90800             	lda #$08
  4433  c850 20e0cc             	jsr fiputc
  4434  c853 a92000             	lda #' '
  4435  c856 20e0cc             	jsr fiputc
  4436  c859 a90800             	lda #$08
  4437  c85c 20e0cc             	jsr fiputc
  4438  c85f e8                 	inx
  4439  c860 80e2               	bra -
  4440  c862 68                 +	pla
  4441  c863 c92000             	cmp #' '
  4442  c866 f002               	beq .ok
  4443  c868 38                 	sec
  4444  c869 60                 	rts
  4445  c86a 18                 .ok	clc
  4446  c86b 60                 	rts
  4447                          
  4448                          	!zone fihexline
  4449                          fihexline			; HEXDUMP: the fihn bytes in fihl: "oooooo- hh hh ...  - text"
  4450  c86c a26800             	ldx #fioff		; and a counted new line; the offset moves on. Carry set if
  4451  c86f 2084c3             	jsr fihex24		; the reader stopped it
  4452                          	+PUTS fidash+1

; ******** macro from mli816c.a
  3201                          .s
  3202  c872 a9f7d0              lda #.s
  3203  c875 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4453  c878 a91000             	lda #16			; the bytes on a line
  4454  c87b a662               	ldx fiscrw
  4455  c87d e02800             	cpx #40
  4456  c880 d003               	bne +
  4457  c882 a90800             	lda #8
  4458  c885 852a               +	sta fit1
  4459  c887 a20000             	ldx #0
  4460  c88a e466               .l	cpx fihn
  4461  c88c b007               	bcs .pad
  4462  c88e b56c               	lda fihl,x
  4463  c890 201bcd             	jsr fihex8
  4464  c893 8009               	bra .sp
  4465  c895 a92000             .pad	lda #' '		; (past the end of the file)
  4466  c898 20e0cc             	jsr fiputc
  4467  c89b 20e0cc             	jsr fiputc
  4468  c89e a92000             .sp	lda #' '
  4469  c8a1 20e0cc             	jsr fiputc
  4470  c8a4 e8                 	inx
  4471  c8a5 e42a               	cpx fit1
  4472  c8a7 d0e1               	bne .l
  4473  c8a9 e00800             	cpx #8			; 40 columns: no text
  4474  c8ac f025               	beq .e
  4475                          	+PUTS fidash

; ******** macro from mli816c.a
  3201                          .s
  3202  c8ae a9f6d0              lda #.s
  3203  c8b1 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4476  c8b4 a20000             	ldx #0
  4477  c8b7 e466               .t	cpx fihn
  4478  c8b9 b018               	bcs .e
  4479  c8bb b56c               	lda fihl,x
  4480  c8bd 29ff00             	and #$00ff
  4481  c8c0 c92000             	cmp #' '
  4482  c8c3 9005               	bcc .dot
  4483  c8c5 c97f00             	cmp #$7f
  4484  c8c8 9003               	bcc +
  4485  c8ca a92e00             .dot	lda #'.'
  4486  c8cd 20e0cc             +	jsr fiputc
  4487  c8d0 e8                 	inx
  4488  c8d1 80e4               	bra .t
  4489  c8d3 a566               .e	lda fihn
  4490  c8d5 18                 	clc
  4491  c8d6 6568               	adc fioff
  4492  c8d8 8568               	sta fioff
  4493  c8da a56a               	lda fioff+2
  4494  c8dc 690000             	adc #0
  4495  c8df 856a               	sta fioff+2
  4496  c8e1 6466               	stz fihn
  4497  c8e3 4c28c8             	jmp fipnl
  4498                          
  4499                          figetkey			; wait for a key -> A
  4500                          	+A8

; ******** macro from mli816c.a
   159  c8e6 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4501  c8e8 af00fc1b           -	lda FI_KEYQ_SIZE
  4502  c8ec f0fa               	beq -
  4503  c8ee af01fc1b           	lda FI_KEYQ_WAITING
  4504  c8f2 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  4505                          	+A16

; ******** macro from mli816c.a
   163  c8f6 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4506  c8f8 29ff00             	and #$00ff
  4507  c8fb 60                 	rts
  4508                          
  4509                          ; ---------------------------------------------------------------- CATALOG
  4510                          
  4511                          	!zone ficatalog
  4512                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
  4513  c8fc 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
  4514  c8fd 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
  4515  c8fe c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
  4516  c900 da                 	phx
  4517  c901 5a                 	phy
  4518  c902 0b                 	phd
  4519  c903 8b                 	phb
  4520  c904 a8                 	tay
  4521  c905 a90012             	lda #FIDP
  4522  c908 5b                 	tcd
  4523  c909 f40000             	pea $0000
  4524  c90c ab                 	plb
  4525  c90d ab                 	plb
  4526  c90e 8416               	sty ficpath
  4527  c910 8a                 	txa
  4528  c911 29ff00             	and #$00ff
  4529  c914 8518               	sta ficpath+2
  4530  c916 203dc9             	jsr fidocat
  4531  c919 29ff00             	and #$00ff
  4532  c91c 851a               	sta fierr
  4533                          	+A8			;

; ******** macro from mli816c.a
   159  c91e e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4533                           1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
  4534  c920 a309               	lda 9,s
  4535  c922 297c               	and #$7c
  4536  c924 a61a               	ldx fierr
  4537  c926 d004               	bne +
  4538  c928 0902               	ora #$02
  4539  c92a 8002               	bra ++
  4540  c92c 0901               +	ora #$01
  4541  c92e 8309               ++	sta 9,s
  4542                          	+A16

; ******** macro from mli816c.a
   163  c930 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4543  c932 ab                 	plb
  4544  c933 2b                 	pld
  4545  c934 7a                 	ply
  4546  c935 fa                 	plx
  4547  c936 28                 	plp
  4548  c937 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
  4549  c93b 28                 	plp
  4550  c93c 6b                 	rtl
  4551                          
  4552                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
  4553                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
  4554                          	!zone fidocat
  4555                          fidocat
  4556  c93d 6424               	stz fishort
  4557  c93f af20fc1b           	lda FI_VIDMODE
  4558  c943 29ff00             	and #$00ff
  4559  c946 c90800             	cmp #$0008
  4560  c949 d002               	bne +
  4561  c94b e624               	inc fishort
  4562  c94d a9701c             +	lda #FI_SAVEPFX
  4563  c950 2090bf             	jsr figetpfx
  4564  c953 a516               	lda ficpath
  4565  c955 0518               	ora ficpath+2
  4566  c957 d019               	bne .path
  4567  c959 a24000             	ldx #64			; the prefix
  4568  c95c bd701c             -	lda FI_SAVEPFX,x
  4569  c95f 9db41c             	sta FI_FULL,x
  4570  c962 ca                 	dex
  4571  c963 ca                 	dex
  4572  c964 10f6               	bpl -
  4573  c966 adb41c             	lda FI_FULL
  4574  c969 29ff00             	and #$00ff
  4575  c96c d035               	bne .go
  4576  c96e a94000             	lda #$40		; (no prefix)
  4577  c971 60                 	rts
  4578  c972 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
  4579  c974 8d511c             	sta FI_PARM+1		; the old one back
  4580  c977 a518               	lda ficpath+2
  4581  c979 8d531c             	sta FI_PARM+3
  4582                          	+A8

; ******** macro from mli816c.a
   159  c97c e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4583  c97e a901               	lda #1
  4584  c980 8d501c             	sta FI_PARM
  4585                          	+A16

; ******** macro from mli816c.a
   163  c983 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4586                          	+MLI $c6

; ******** macro from mli816c.a
  3196                          .call
  3197  c985 2200a71d            jsl CBL+core_mli
  3198  c989 c6                  !byte .call
  3199  c98a 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4587  c98d 9001               	bcc +
  4588  c98f 60                 	rts
  4589  c990 a9b41c             +	lda #FI_FULL
  4590  c993 2090bf             	jsr figetpfx
  4591  c996 a24000             	ldx #64			; the prefix back as it was: copied straight into the
  4592  c999 bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
  4593  c99c 9d001a             	sta FI_MLIPFX,x
  4594  c99f ca                 	dex
  4595  c9a0 ca                 	dex
  4596  c9a1 10f6               	bpl -
  4597  c9a3 adb41c             .go	lda FI_FULL		; the path, without its final /
  4598  c9a6 29ff00             	and #$00ff
  4599  c9a9 3a                 	dec
  4600  c9aa 8528               	sta fit0
  4601  c9ac a20000             	ldx #0
  4602  c9af e428               -	cpx fit0
  4603  c9b1 f009               	beq +
  4604  c9b3 bdb51c             	lda FI_FULL+1,x
  4605  c9b6 20e0cc             	jsr fiputc
  4606  c9b9 e8                 	inx
  4607  c9ba 80f3               	bra -
  4608  c9bc 20edcc             +	jsr ficr
  4609  c9bf 20edcc             	jsr ficr
  4610  c9c2 a933d1             	lda #fihdr80
  4611  c9c5 a624               	ldx fishort
  4612  c9c7 f003               	beq +
  4613  c9c9 a985d1             	lda #fihdr40
  4614  c9cc 2003cd             +	jsr fiputs
  4615  c9cf 20edcc             	jsr ficr
  4616  c9d2 a9b41c             	lda #FI_FULL		; OPEN
  4617  c9d5 8d511c             	sta FI_PARM+1
  4618  c9d8 9c531c             	stz FI_PARM+3
  4619  c9db a900a0             	lda #FI_IOBUF & $ffff
  4620  c9de 8d541c             	sta FI_PARM+4
  4621  c9e1 a91700             	lda #FI_IOBUF >> 16
  4622  c9e4 8d561c             	sta FI_PARM+6
  4623                          	+A8

; ******** macro from mli816c.a
   159  c9e7 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4624  c9e9 a903               	lda #3
  4625  c9eb 8d501c             	sta FI_PARM
  4626                          	+A16

; ******** macro from mli816c.a
   163  c9ee c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4627                          	+MLI $c8

; ******** macro from mli816c.a
  3196                          .call
  3197  c9f0 2200a71d            jsl CBL+core_mli
  3198  c9f4 c8                  !byte .call
  3199  c9f5 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4628  c9f8 9001               	bcc +
  4629  c9fa 60                 	rts
  4630  c9fb ad571c             +	lda FI_PARM+7
  4631  c9fe 29ff00             	and #$00ff
  4632  ca01 8526               	sta firef
  4633  ca03 a90100             	lda #1
  4634  ca06 851c               	sta fifirst
  4635  ca08 a9001e             .rd	lda #FI_DIRBLK		; READ a block
  4636  ca0b 8d521c             	sta FI_PARM+2
  4637  ca0e 9c541c             	stz FI_PARM+4
  4638  ca11 a90002             	lda #512
  4639  ca14 8d551c             	sta FI_PARM+5
  4640                          	+A8

; ******** macro from mli816c.a
   159  ca17 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4641  ca19 a904               	lda #4
  4642  ca1b 8d501c             	sta FI_PARM
  4643  ca1e a526               	lda firef
  4644  ca20 8d511c             	sta FI_PARM+1
  4645                          	+A16

; ******** macro from mli816c.a
   163  ca23 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4646                          	+MLI $ca

; ******** macro from mli816c.a
  3196                          .call
  3197  ca25 2200a71d            jsl CBL+core_mli
  3198  ca29 ca                  !byte .call
  3199  ca2a 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4647  ca2d 900b               	bcc +
  4648  ca2f c94c00             	cmp #$4c		; the end; any other error is returned
  4649  ca32 f042               	beq .end
  4650  ca34 48                 	pha
  4651  ca35 2016cb             	jsr .close
  4652  ca38 68                 	pla
  4653  ca39 60                 	rts
  4654  ca3a ad571c             +	lda FI_PARM+7
  4655  ca3d c90002             	cmp #512
  4656  ca40 d034               	bne .end
  4657  ca42 a90100             	lda #1
  4658  ca45 8520               	sta fie
  4659  ca47 a9041e             	lda #FI_DIRBLK+4
  4660  ca4a 851e               	sta fient
  4661  ca4c a51c               	lda fifirst
  4662  ca4e f007               	beq .e
  4663  ca50 e620               	inc fie
  4664  ca52 a92b1e             	lda #FI_DIRBLK+4+39
  4665  ca55 851e               	sta fient
  4666  ca57 b21e               .e	lda (fient)
  4667  ca59 29f000             	and #$00f0
  4668  ca5c f003               	beq +
  4669  ca5e 202dcb             	jsr ficatent
  4670  ca61 a51e               +	lda fient
  4671  ca63 18                 	clc
  4672  ca64 692700             	adc #39
  4673  ca67 851e               	sta fient
  4674  ca69 e620               	inc fie
  4675  ca6b a520               	lda fie
  4676  ca6d c90e00             	cmp #14
  4677  ca70 d0e5               	bne .e
  4678  ca72 641c               	stz fifirst
  4679  ca74 8092               	bra .rd
  4680  ca76 2016cb             .end	jsr .close
  4681                          	+A8			;

; ******** macro from mli816c.a
   159  ca79 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4681                           the volume: "/" and the first name of the path
  4682  ca7b a20100             	ldx #1
  4683  ca7e bdb41c             -	lda FI_FULL,x
  4684  ca81 9d481d             	sta FI_VOLP,x
  4685  ca84 e8                 	inx
  4686  ca85 e01100             	cpx #17
  4687  ca88 f007               	beq +
  4688  ca8a bdb41c             	lda FI_FULL,x
  4689  ca8d c92f               	cmp #'/'
  4690  ca8f d0ed               	bne -
  4691  ca91 ca                 +	dex
  4692  ca92 8a                 	txa
  4693  ca93 8d481d             	sta FI_VOLP
  4694                          	+A16

; ******** macro from mli816c.a
   163  ca96 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4695  ca98 a9481d             	lda #FI_VOLP		; GET_FILE_INFO
  4696  ca9b 8d511c             	sta FI_PARM+1
  4697  ca9e 9c531c             	stz FI_PARM+3
  4698                          	+A8

; ******** macro from mli816c.a
   159  caa1 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4699  caa3 a90a               	lda #$0a
  4700  caa5 8d501c             	sta FI_PARM
  4701                          	+A16

; ******** macro from mli816c.a
   163  caa8 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4702                          	+MLI $c4

; ******** macro from mli816c.a
  3196                          .call
  3197  caaa 2200a71d            jsl CBL+core_mli
  3198  caae c4                  !byte .call
  3199  caaf 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4703  cab2 9001               	bcc +
  4704  cab4 60                 	rts
  4705  cab5 20edcc             +	jsr ficr
  4706  cab8 a524               	lda fishort
  4707  caba d01d               	bne .short
  4708                          	+PUTS fifree80

; ******** macro from mli816c.a
  3201                          .s
  3202  cabc a9acd1              lda #.s
  3203  cabf 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4709  cac2 20fbca             	jsr .free
  4710                          	+PUTS fiused80

; ******** macro from mli816c.a
  3201                          .s
  3202  cac5 a9b9d1              lda #.s
  3203  cac8 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4711  cacb 2004cb             	jsr .used
  4712                          	+PUTS fitotal80

; ******** macro from mli816c.a
  3201                          .s
  3202  cace a9cbd1              lda #.s
  3203  cad1 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4713  cad4 2009cb             	jsr .total
  4714  cad7 801b               	bra .done
  4715                          .short	+PUTS fifree40

; ******** macro from mli816c.a
  3201                          .s
  3202  cad9 a9ded1              lda #.s
  3203  cadc 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4716  cadf 20fbca             	jsr .free
  4717                          	+PUTS fiused40

; ******** macro from mli816c.a
  3201                          .s
  3202  cae2 a9e4d1              lda #.s
  3203  cae5 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4718  cae8 2004cb             	jsr .used
  4719                          	+PUTS fitotal40

; ******** macro from mli816c.a
  3201                          .s
  3202  caeb a9ebd1              lda #.s
  3203  caee 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4720  caf1 2009cb             	jsr .total
  4721  caf4 20edcc             .done	jsr ficr
  4722  caf7 a90000             	lda #0
  4723  cafa 60                 	rts
  4724  cafb ad561c             .free	lda FI_PARM+6		; total - used
  4725  cafe 38                 	sec
  4726  caff ed591c             	sbc FI_PARM+9
  4727  cb02 8008               	bra .n5
  4728  cb04 ad591c             .used	lda FI_PARM+9
  4729  cb07 8003               	bra .n5
  4730  cb09 ad561c             .total	lda FI_PARM+6
  4731  cb0c 8504               .n5	sta finum
  4732  cb0e 6406               	stz finum+2
  4733  cb10 a90500             	lda #5
  4734  cb13 4c54cd             	jmp fiputdec
  4735                          .close	+A8			;

; ******** macro from mli816c.a
   159  cb16 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4735                           CLOSE
  4736  cb18 a901               	lda #1
  4737  cb1a 8d501c             	sta FI_PARM
  4738  cb1d a526               	lda firef
  4739  cb1f 8d511c             	sta FI_PARM+1
  4740                          	+A16

; ******** macro from mli816c.a
   163  cb22 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  4741                          	+MLI $cc

; ******** macro from mli816c.a
  3196                          .call
  3197  cb24 2200a71d            jsl CBL+core_mli
  3198  cb28 cc                  !byte .call
  3199  cb29 501c00              !24 FI_PARM

; ******** Source: mli816c.a
  4742  cb2c 60                 	rts
  4743                          
  4744                          	!zone ficatent
  4745                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
  4746  cb2d a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
  4747  cb30 b11e               	lda (fient),y
  4748  cb32 290200             	and #$0002
  4749  cb35 f003               	beq +
  4750  cb37 a9f6ff             	lda #' '-'*'
  4751  cb3a 18                 +	clc
  4752  cb3b 692a00             	adc #'*'
  4753  cb3e 20e0cc             	jsr fiputc
  4754  cb41 b21e               	lda (fient)		; the name
  4755  cb43 290f00             	and #$000f
  4756  cb46 8528               	sta fit0
  4757  cb48 a00100             	ldy #1
  4758  cb4b b11e               -	lda (fient),y
  4759  cb4d 20e0cc             	jsr fiputc
  4760  cb50 c428               	cpy fit0
  4761  cb52 c8                 	iny
  4762  cb53 90f6               	bcc -
  4763  cb55 a91000             	lda #16
  4764  cb58 38                 	sec
  4765  cb59 e528               	sbc fit0
  4766  cb5b aa                 	tax
  4767  cb5c 20f2cc             	jsr fispaces
  4768  cb5f a01000             	ldy #$10		; the type
  4769  cb62 b11e               	lda (fient),y
  4770  cb64 29ff00             	and #$00ff
  4771  cb67 8522               	sta fiet
  4772  cb69 2003cc             	jsr fitypename
  4773  cb6c a92000             	lda #' '
  4774  cb6f 20e0cc             	jsr fiputc
  4775  cb72 a01300             	ldy #$13		; blocks
  4776  cb75 b11e               	lda (fient),y
  4777  cb77 8504               	sta finum
  4778  cb79 6406               	stz finum+2
  4779  cb7b a90600             	lda #6
  4780  cb7e 2054cd             	jsr fiputdec
  4781  cb81 a524               	lda fishort
  4782  cb83 f00f               	beq +
  4783  cb85 a92000             	lda #' '
  4784  cb88 20e0cc             	jsr fiputc
  4785  cb8b a02100             	ldy #$21
  4786  cb8e 2037cc             	jsr fidatetext
  4787  cb91 4cedcc             	jmp ficr
  4788  cb94 a20200             +	ldx #2
  4789  cb97 20f2cc             	jsr fispaces
  4790  cb9a a02100             	ldy #$21		; modified
  4791  cb9d 2037cc             	jsr fidatetext
  4792  cba0 a20200             	ldx #2
  4793  cba3 20f2cc             	jsr fispaces
  4794  cba6 a01800             	ldy #$18		; created
  4795  cba9 2037cc             	jsr fidatetext
  4796  cbac a92000             	lda #' '
  4797  cbaf 20e0cc             	jsr fiputc
  4798  cbb2 a01500             	ldy #$15		; the end of file
  4799  cbb5 b11e               	lda (fient),y
  4800  cbb7 8504               	sta finum
  4801  cbb9 c8                 	iny
  4802  cbba c8                 	iny
  4803  cbbb b11e               	lda (fient),y
  4804  cbbd 29ff00             	and #$00ff
  4805  cbc0 8506               	sta finum+2
  4806  cbc2 a90800             	lda #8
  4807  cbc5 2054cd             	jsr fiputdec
  4808  cbc8 a01f00             	ldy #$1f
  4809  cbcb b11e               	lda (fient),y
  4810  cbcd 8528               	sta fit0
  4811  cbcf a522               	lda fiet
  4812  cbd1 c90400             	cmp #$04
  4813  cbd4 d014               	bne +
  4814                          	+PUTS fircol

; ******** macro from mli816c.a
  3201                          .s
  3202  cbd6 a9f3d1              lda #.s
  3203  cbd9 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4815  cbdc a528               	lda fit0
  4816  cbde 8504               	sta finum
  4817  cbe0 6406               	stz finum+2
  4818  cbe2 a90500             	lda #5
  4819  cbe5 2054cd             	jsr fiputdec
  4820  cbe8 8016               	bra .nl
  4821  cbea c90600             +	cmp #$06
  4822  cbed d011               	bne .nl
  4823                          	+PUTS fiacol

; ******** macro from mli816c.a
  3201                          .s
  3202  cbef a9f8d1              lda #.s
  3203  cbf2 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4824  cbf5 a528               	lda fit0
  4825  cbf7 eb                 	xba
  4826  cbf8 201bcd             	jsr fihex8
  4827  cbfb a528               	lda fit0
  4828  cbfd 201bcd             	jsr fihex8
  4829  cc00 4cedcc             .nl	jmp ficr
  4830                          
  4831                          	!zone fitypename
  4832                          fitypename			; the type fiet: its 3 letter name, or $hh
  4833  cc03 a20000             	ldx #0
  4834  cc06 bf2cd21d           .l	lda+3 CBL+fitypes,x
  4835  cc0a 29ff00             	and #$00ff
  4836  cc0d c522               	cmp fiet
  4837  cc0f f014               	beq .found
  4838  cc11 e8                 	inx
  4839  cc12 e8                 	inx
  4840  cc13 e8                 	inx
  4841  cc14 e8                 	inx
  4842  cc15 e03800             	cpx #14*4
  4843  cc18 d0ec               	bne .l
  4844  cc1a a92400             	lda #'$'
  4845  cc1d 20e0cc             	jsr fiputc
  4846  cc20 a522               	lda fiet
  4847  cc22 4c1bcd             	jmp fihex8
  4848  cc25 a90300             .found	lda #3
  4849  cc28 852a               	sta fit1
  4850  cc2a e8                 -	inx
  4851  cc2b bf2cd21d           	lda+3 CBL+fitypes,x
  4852  cc2f 20e0cc             	jsr fiputc
  4853  cc32 c62a               	dec fit1
  4854  cc34 d0f4               	bne -
  4855  cc36 60                 	rts
  4856                          
  4857                          	!zone fidatetext
  4858                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
  4859  cc37 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
  4860  cc39 852e               	sta fidate
  4861  cc3b c8                 	iny
  4862  cc3c c8                 	iny
  4863  cc3d b11e               	lda (fient),y
  4864  cc3f 8530               	sta fitime
  4865  cc41 a52e               	lda fidate
  4866  cc43 d003               	bne +
  4867  cc45 4ccfcc             .none0	jmp .none
  4868  cc48 4a                 +	lsr
  4869  cc49 4a                 	lsr
  4870  cc4a 4a                 	lsr
  4871  cc4b 4a                 	lsr
  4872  cc4c 4a                 	lsr
  4873  cc4d 290f00             	and #$000f
  4874  cc50 f0f3               	beq .none0
  4875  cc52 c90d00             	cmp #13
  4876  cc55 b0ee               	bcs .none0
  4877  cc57 852a               	sta fit1		; month
  4878  cc59 a52e               	lda fidate
  4879  cc5b 291f00             	and #$001f
  4880  cc5e 2035cd             	jsr fidec2
  4881  cc61 a92d00             	lda #'-'
  4882  cc64 20e0cc             	jsr fiputc
  4883  cc67 a52a               	lda fit1		; the month's name
  4884  cc69 3a                 	dec
  4885  cc6a 852c               	sta fit2
  4886  cc6c 0a                 	asl
  4887  cc6d 652c               	adc fit2
  4888  cc6f aa                 	tax
  4889  cc70 a90300             	lda #3
  4890  cc73 852c               	sta fit2
  4891  cc75 bf08d21d           -	lda+3 CBL+fimonths,x
  4892  cc79 20e0cc             	jsr fiputc
  4893  cc7c e8                 	inx
  4894  cc7d c62c               	dec fit2
  4895  cc7f d0f4               	bne -
  4896  cc81 a92d00             	lda #'-'
  4897  cc84 20e0cc             	jsr fiputc
  4898  cc87 a52e               	lda fidate
  4899  cc89 eb                 	xba
  4900  cc8a 4a                 	lsr
  4901  cc8b 297f00             	and #$007f
  4902  cc8e c96400             	cmp #100
  4903  cc91 9003               	bcc +
  4904  cc93 e96400             	sbc #100
  4905  cc96 2035cd             +	jsr fidec2
  4906  cc99 a524               	lda fishort
  4907  cc9b f001               	beq +
  4908  cc9d 60                 	rts
  4909  cc9e a92000             +	lda #' '
  4910  cca1 20e0cc             	jsr fiputc
  4911  cca4 a530               	lda fitime
  4912  cca6 eb                 	xba
  4913  cca7 29ff00             	and #$00ff
  4914  ccaa c91800             -	cmp #24
  4915  ccad 9005               	bcc +
  4916  ccaf e91800             	sbc #24
  4917  ccb2 80f6               	bra -
  4918  ccb4 2035cd             +	jsr fidec2
  4919  ccb7 a93a00             	lda #':'
  4920  ccba 20e0cc             	jsr fiputc
  4921  ccbd a530               	lda fitime
  4922  ccbf 29ff00             	and #$00ff
  4923  ccc2 c93c00             -	cmp #60
  4924  ccc5 9005               	bcc +
  4925  ccc7 e93c00             	sbc #60
  4926  ccca 80f6               	bra -
  4927  cccc 4c35cd             +	jmp fidec2
  4928                          .none	+PUTS finodate

; ******** macro from mli816c.a
  3201                          .s
  3202  cccf a9fed1              lda #.s
  3203  ccd2 2003cd              jsr fiputs

; ******** Source: mli816c.a
  4929  ccd5 a524               	lda fishort
  4930  ccd7 d006               	bne +
  4931  ccd9 a20600             	ldx #6
  4932  ccdc 4cf2cc             	jmp fispaces
  4933  ccdf 60                 +	rts
  4934                          
  4935                          ; ---------------------------------------------------------------- output
  4936                          
  4937                          	!zone fiputc
  4938                          fiputc				; print A's low byte (A 8 or 16 bits)
  4939  cce0 08                 	php
  4940                          	+A8

; ******** macro from mli816c.a
   159  cce1 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  4941  cce3 8f12fc1b           	sta FI_CHAROUT
  4942  cce7 8f13fc1b           	sta FI_REGISTER
  4943  cceb 28                 	plp
  4944  ccec 60                 	rts
  4945                          	!al
  4946                          
  4947  cced a90d00             ficr	lda #$0d
  4948  ccf0 80ee               	bra fiputc
  4949                          
  4950                          fispaces			; X spaces (none if X is 0 or negative)
  4951  ccf2 e00000             	cpx #0
  4952  ccf5 f00b               	beq +
  4953  ccf7 3009               	bmi +
  4954  ccf9 a92000             	lda #' '
  4955  ccfc 20e0cc             	jsr fiputc
  4956  ccff ca                 	dex
  4957  cd00 80f0               	bra fispaces
  4958  cd02 60                 +	rts
  4959                          
  4960                          fiputs				; print the string at A (this bank, 0 ended)
  4961  cd03 8500               	sta fisp
  4962  cd05 a91d00             	lda #CBL >> 16
  4963  cd08 8502               	sta fisp+2
  4964  cd0a a00000             	ldy #0
  4965  cd0d b700               -	lda [fisp],y
  4966  cd0f 29ff00             	and #$00ff
  4967  cd12 f006               	beq +
  4968  cd14 20e0cc             	jsr fiputc
  4969  cd17 c8                 	iny
  4970  cd18 80f3               	bra -
  4971  cd1a 60                 +	rts
  4972                          
  4973                          fihex8				; A's low byte in hex
  4974  cd1b 48                 	pha
  4975  cd1c 4a                 	lsr
  4976  cd1d 4a                 	lsr
  4977  cd1e 4a                 	lsr
  4978  cd1f 4a                 	lsr
  4979  cd20 2024cd             	jsr fihexdig
  4980  cd23 68                 	pla
  4981                          fihexdig			; the hex digit for A's low 4 bits
  4982  cd24 290f00             	and #$000f
  4983  cd27 c90a00             	cmp #10
  4984  cd2a 9003               	bcc +
  4985  cd2c 690600             	adc #6
  4986  cd2f 693000             +	adc #'0'
  4987  cd32 4ce0cc             	jmp fiputc
  4988                          
  4989                          fidec2				; A (0-99) as two digits
  4990  cd35 a20000             	ldx #0
  4991  cd38 c90a00             -	cmp #10
  4992  cd3b 9006               	bcc +
  4993  cd3d e90a00             	sbc #10
  4994  cd40 e8                 	inx
  4995  cd41 80f5               	bra -
  4996  cd43 48                 +	pha
  4997  cd44 8a                 	txa
  4998  cd45 18                 	clc
  4999  cd46 693000             	adc #'0'
  5000  cd49 20e0cc             	jsr fiputc
  5001  cd4c 68                 	pla
  5002  cd4d 18                 	clc
  5003  cd4e 693000             	adc #'0'
  5004  cd51 4ce0cc             	jmp fiputc
  5005                          
  5006                          	!zone fiputdec
  5007                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
  5008  cd54 8514               	sta fiwidth
  5009  cd56 a20000             	ldx #0
  5010  cd59 2085cd             -	jsr fidiv10
  5011  cd5c 9508               	sta fidigs,x
  5012  cd5e e8                 	inx
  5013  cd5f a504               	lda finum
  5014  cd61 0506               	ora finum+2
  5015  cd63 d0f4               	bne -
  5016  cd65 862c               	stx fit2
  5017  cd67 a514               	lda fiwidth
  5018  cd69 38                 	sec
  5019  cd6a e52c               	sbc fit2
  5020  cd6c aa                 	tax
  5021  cd6d 20f2cc             	jsr fispaces
  5022  cd70 a62c               	ldx fit2
  5023  cd72 ca                 -	dex
  5024  cd73 b508               	lda fidigs,x
  5025  cd75 29ff00             	and #$00ff
  5026  cd78 18                 	clc
  5027  cd79 693000             	adc #'0'
  5028  cd7c 20e0cc             	jsr fiputc
  5029  cd7f e00000             	cpx #0
  5030  cd82 d0ee               	bne -
  5031  cd84 60                 	rts
  5032                          
  5033                          fidiv10				; finum /= 10, A = the remainder
  5034  cd85 a90000             	lda #0
  5035  cd88 a02000             	ldy #32
  5036  cd8b 0604               -	asl finum
  5037  cd8d 2606               	rol finum+2
  5038  cd8f 2a                 	rol
  5039  cd90 c90a00             	cmp #10
  5040  cd93 9005               	bcc +
  5041  cd95 e90a00             	sbc #10
  5042  cd98 e604               	inc finum
  5043  cd9a 88                 +	dey
  5044  cd9b d0ee               	bne -
  5045  cd9d 60                 	rts
  5046                          
  5047                          ; ---------------------------------------------------------------- input
  5048                          
  5049                          	!zone figetline
  5050                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
  5051  cd9e a20000             	ldx #0
  5052                          .l	+A8

; ******** macro from mli816c.a
   159  cda1 e220                sep #$20
   160                           !as

; ******** Source: mli816c.a
  5053  cda3 af00fc1b           	lda FI_KEYQ_SIZE
  5054  cda7 f0f8               	beq .l
  5055  cda9 af01fc1b           	lda FI_KEYQ_WAITING
  5056  cdad 8f02fc1b           	sta FI_KEYQ_DEQUEUE
  5057  cdb1 c90d               	cmp #$0d
  5058  cdb3 f02d               	beq .cr
  5059  cdb5 c908               	cmp #$08
  5060  cdb7 f012               	beq .bs
  5061  cdb9 c920               	cmp #$20
  5062  cdbb 90e4               	bcc .l
  5063  cdbd e04600             	cpx #70
  5064  cdc0 b0df               	bcs .l
  5065  cdc2 9d001c             	sta FI_LINE,x
  5066  cdc5 20e0cc             	jsr fiputc
  5067  cdc8 e8                 	inx
  5068  cdc9 80d6               	bra .l
  5069  cdcb e00000             .bs	cpx #0
  5070  cdce f0d1               	beq .l
  5071  cdd0 a908               	lda #$08
  5072  cdd2 20e0cc             	jsr fiputc
  5073  cdd5 a920               	lda #' '
  5074  cdd7 20e0cc             	jsr fiputc
  5075  cdda a908               	lda #$08
  5076  cddc 20e0cc             	jsr fiputc
  5077  cddf ca                 	dex
  5078  cde0 80bf               	bra .l
  5079  cde2 a900               .cr	lda #0
  5080  cde4 9d001c             	sta FI_LINE,x
  5081                          	+A16

; ******** macro from mli816c.a
   163  cde7 c220                rep #$20
   164                           !al

; ******** Source: mli816c.a
  5082  cde9 4cedcc             	jmp ficr
  5083                          
  5084                          ; ---------------------------------------------------------------- text
  5085                          
  5086  cdec 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
  5087  ce03 46494c45523e00     fiprompt	!tx "FILER>", 0
  5088  ce0a 4f20202020202020...fihelp		!tx "O                volumes online", $0d
  5089  ce2a 50205b706174685d...		!tx "P [path]         set the prefix (P alone shows it)", $0d
  5090  ce5d 43205b706174685d...		!tx "C [path]         catalog (the prefix if no path)", $0d
  5091  ce8e 4420706174682020...		!tx "D path           delete a file or an empty directory", $0d
  5092  cec3 52206f6c64206e65...		!tx "R old new        rename (in the same directory)", $0d
  5093  cef3 4d20706174682020...		!tx "M path           make a directory", $0d
  5094  cf15 434f2066726f6d20...		!tx "CO from to       copy a file", $0d
  5095  cf32 5320706174682061...		!tx "S path addr len [TYPE=xx]", $0d
  5096  cf4c 2020202020202020...		!tx "                 save memory to a file (hex; BIN if no type)", $0d
  5097  cf89 2020202020202020...		!tx "                 (types: hex, or TXT BIN BAS SYS DIR VAR REL ...)", $0d
  5098  cfcb 4c20706174682061...		!tx "L path addr      load a file into memory (hex)", $0d
  5099  cffa 5420706174682074...		!tx "T path type      change a file's type", $0d
  5100  d020 5459207061746820...		!tx "TY path          show a file as text", $0d
  5101  d045 4820706174682020...		!tx "H path           show a file in hex (HEXDUMP)", $0d
  5102  d073 5120202020202020...		!tx "Q                quit", $0d
  5103  d089 3f20202020202020...		!tx "?                these commands", $0d, 0
  5104  d0aa 3f0d00             fiq		!tx "?", $0d, 0
  5105  d0ad 44656c6574652000   fidelq		!tx "Delete ", 0
  5106  d0b5 2028592f4e293f20...fiynq		!tx " (Y/N)? ", 0
  5107  d0be 4c6f616465642024...filoaded	!tx "Loaded $", 0
  5108  d0c7 2062797465732061...fibytesat	!tx " bytes at $", 0
  5109  d0d3 545950453d         fitypeeq	!tx "TYPE="
  5110  d0d8 2d2d207072657373...fimore		!tx "-- press space to continue --", 0
  5111  d0f6 202d2000           fidash		!tx " - ", 0
  5112  d0fa 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
  5113  d117 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
  5114  d122 286572726f722024...fierrpar	!tx "(error $", 0
  5115  d12b 4572726f72202400   fierrtxt	!tx "Error $", 0
  5116  d133 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
  5117  d185 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
  5118  d1ac 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
  5119  d1b9 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
  5120  d1cb 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
  5121  d1de 465245453a00       fifree40	!tx "FREE:", 0
  5122  d1e4 20555345443a00     fiused40	!tx " USED:", 0
  5123  d1eb 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
  5124  d1f3 2020523d00         fircol		!tx "  R=", 0
  5125  d1f8 2020413d2400       fiacol		!tx "  A=$", 0
  5126  d1fe 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
  5127  d208 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
  5128  d22c 04                 fitypes		!byte $04
  5129  d22d 545854             		!tx "TXT"
  5130  d230 06                 		!byte $06
  5131  d231 42494e             		!tx "BIN"
  5132  d234 0f                 		!byte $0f
  5133  d235 444952             		!tx "DIR"
  5134  d238 19                 		!byte $19
  5135  d239 414442             		!tx "ADB"
  5136  d23c 1a                 		!byte $1a
  5137  d23d 415750             		!tx "AWP"
  5138  d240 1b                 		!byte $1b
  5139  d241 415350             		!tx "ASP"
  5140  d244 ef                 		!byte $ef
  5141  d245 504153             		!tx "PAS"
  5142  d248 f0                 		!byte $f0
  5143  d249 434d44             		!tx "CMD"
  5144  d24c fa                 		!byte $fa
  5145  d24d 494e54             		!tx "INT"
  5146  d250 fb                 		!byte $fb
  5147  d251 495652             		!tx "IVR"
  5148  d254 fc                 		!byte $fc
  5149  d255 424153             		!tx "BAS"
  5150  d258 fd                 		!byte $fd
  5151  d259 564152             		!tx "VAR"
  5152  d25c fe                 		!byte $fe
  5153  d25d 52454c             		!tx "REL"
  5154  d260 ff                 		!byte $ff
  5155  d261 535953             		!tx "SYS"
  5156                          fitypesend
  5157  d264 27                 fierrtab	!byte $27
  5158  d265 492f4f206572726f...		!tx "I/O error", 0
  5159  d26f 28                 		!byte $28
  5160  d270 6e6f206465766963...		!tx "no device", 0
  5161  d27a 2b                 		!byte $2b
  5162  d27b 7772697465207072...		!tx "write protected", 0
  5163  d28b 40                 		!byte $40
  5164  d28c 696e76616c696420...		!tx "invalid pathname", 0
  5165  d29d 42                 		!byte $42
  5166  d29e 746f6f206d616e79...		!tx "too many files open", 0
  5167  d2b2 43                 		!byte $43
  5168  d2b3 696e76616c696420...		!tx "invalid reference number", 0
  5169  d2cc 44                 		!byte $44
  5170  d2cd 70617468206e6f74...		!tx "path not found", 0
  5171  d2dc 45                 		!byte $45
  5172  d2dd 766f6c756d65206e...		!tx "volume not found", 0
  5173  d2ee 46                 		!byte $46
  5174  d2ef 66696c65206e6f74...		!tx "file not found", 0
  5175  d2fe 47                 		!byte $47
  5176  d2ff 6475706c69636174...		!tx "duplicate file name", 0
  5177  d313 48                 		!byte $48
  5178  d314 6469736b2066756c...		!tx "disk full", 0
  5179  d31e 49                 		!byte $49
  5180  d31f 766f6c756d652064...		!tx "volume directory full", 0
  5181  d335 4a                 		!byte $4a
  5182  d336 66696c6520747970...		!tx "file type mismatch", 0
  5183  d349 4b                 		!byte $4b
  5184  d34a 756e737570706f72...		!tx "unsupported storage type", 0
  5185  d363 4c                 		!byte $4c
  5186  d364 656e64206f662066...		!tx "end of file", 0
  5187  d370 4d                 		!byte $4d
  5188  d371 706f736974696f6e...		!tx "position out of range", 0
  5189  d387 4e                 		!byte $4e
  5190  d388 6163636573732065...		!tx "access error", 0
  5191  d395 50                 		!byte $50
  5192  d396 66696c6520697320...		!tx "file is open", 0
  5193  d3a3 52                 		!byte $52
  5194  d3a4 6e6f742061205072...		!tx "not a ProDOS volume", 0
  5195  d3b8 56                 		!byte $56
  5196  d3b9 6261642062756666...		!tx "bad buffer address", 0
  5197  d3cc 5a                 		!byte $5a
  5198  d3cd 64616d6167656420...		!tx "damaged volume", 0
  5199  d3dc 00                 		!byte 0
  5200  d3dd 6572726f7200       		!tx "error", 0
  5201                          
  5202                          	!zone core_end
  5203                          core_end
  5204                          

; ******** done
