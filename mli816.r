
; ******** Source: mli816.a
     1                          ; IML MLI for the 65816 (see docs/mli.md), part 1: bank $1C above the BASIC data
     2                          ; (MLIBASE, from the Makefile). The header, the ROM filer and CATALOG; the MLI itself is
     3                          ; mli816c.a in bank $1D (its labels come from mli816c.sym: everything here is named fi...
     4                          ; so the two never clash).
     5                          ;
     6                          ; The filer and CATALOG run in native mode with D = FIDP ($1200) and DB = $00, A, X and Y
     7                          ; 16 bits wide at every JSR/RTS boundary, and call the MLI like any program (JSL core_mli
     8                          ; with the inline call number and parameter table, here always FI_PARM). RAM: $1200-$12FF
     9                          ; (direct page), $1C00-$1FFF (below) and the I/O buffer at $17A000-$17A3FF.
    10                          
    11                          	!to "mli816.bin", plain
    12                          	!cpu 65816

; ******** Source: mli816c.sym
     1                          parm = $1d0000 + $c
     2                          calltab = $1d0000 + $a02c
     3                          F_ENTNO = $1d0000 + $7
     4                          f_datafb = $1d0000 + $5a
     5                          v8 = $1d0000 + $c8
     6                          f_eof = $1d0000 + $4e
     7                          putwhen = $1d0000 + $a0f0
     8                          f_acc = $1d0000 + $43
     9                          IOC_UPDATE = $1bfcb2
    10                          t2 = $1d0000 + $38
    11                          v3 = $1d0000 + $be
    12                          goodname = $1d0000 + $a216
    13                          t3 = $1d0000 + $3a
    14                          F_IDXBLK = $1d0000 + $1e
    15                          v2 = $1d0000 + $bc
    16                          t0 = $1d0000 + $34
    17                          v1 = $1d0000 + $ba
    18                          t1 = $1d0000 + $36
    19                          v0 = $1d0000 + $b8
    20                          v7 = $1d0000 + $c6
    21                          bootprefix = $1d0000 + $9fbc
    22                          release = $1d0000 + $a5be
    23                          v6 = $1d0000 + $c4
    24                          t4 = $1d0000 + $3c
    25                          v5 = $1d0000 + $c2
    26                          t5 = $1d0000 + $3e
    27                          v4 = $1d0000 + $c0
    28                          putfcb = $1d0000 + $ae25
    29                          c_flush = $1d0000 + $b372
    30                          r_dev = $1d0000 + $2a
    31                          io_buf = $1d0000 + $1c
    32                          dv0 = $1d0000 + $d0
    33                          blkwrite = $1d0000 + $a1af
    34                          dv1 = $1d0000 + $d2
    35                          wrdata = $1d0000 + $b001
    36                          rd_vblk = $1d0000 + $a208
    37                          trans = $1d0000 + $ca
    38                          throw = $1d0000 + $a007
    39                          IOB_DEVICE = $1bfc92
    40                          samename = $1d0000 + $a352
    41                          c_getbuf = $1d0000 + $b56a
    42                          ENT = $1d0000 + $1acc
    43                          IOB_WRITE = $1bfc91
    44                          stamp = $1d0000 + $a138
    45                          when = $1d0000 + $a0
    46                          nbitmap = $1d0000 + $a51b
    47                          dirok = $1d0000 + $a3ae
    48                          c_create = $1d0000 + $a73a
    49                          c_read = $1d0000 + $b23d
    50                          mliinit = $1d0000 + $9fad
    51                          VBLK = $1d0000 + $1700
    52                          PATH = $1d0000 + $1a44
    53                          c_rename = $1d0000 + $a99c
    54                          dircount = $1d0000 + $a682
    55                          F_ACC = $1d0000 + $3
    56                          dirread = $1d0000 + $a3ce
    57                          fbuf_data = $1d0000 + $afe4
    58                          F_EOF = $1d0000 + $e
    59                          loadidx = $1d0000 + $b009
    60                          c_setprefix = $1d0000 + $ad62
    61                          f_nlc = $1d0000 + $45
    62                          reffcb = $1d0000 + $ae3a
    63                          setep = $1d0000 + $a098
    64                          name = $1d0000 + $60
    65                          curfcb = $1d0000 + $2
    66                          pp = $1d0000 + $10
    67                          c_write = $1d0000 + $b2ca
    68                          nextname16 = $1d0000 + $a314
    69                          F_STOR = $1d0000 + $2
    70                          f_nlm = $1d0000 + $44
    71                          bufblk = $1d0000 + $a1e4
    72                          f_dev = $1d0000 + $41
    73                          pcounts = $1d0000 + $a054
    74                          fb = $1d0000 + $b2
    75                          core_mli = $1d0000 + $9f00
    76                          isopen = $1d0000 + $a4c4
    77                          writeloop = $1d0000 + $b2fd
    78                          alloc = $1d0000 + $a52e
    79                          zent = $1d0000 + $a0ba
    80                          c_getprefix = $1d0000 + $adc5
    81                          ret = $1d0000 + $8
    82                          bufx = $1d0000 + $a1e7
    83                          IOB_ERROR = $1bfc99
    84                          F_MARK = $1d0000 + $12
    85                          f_iobuf = $1d0000 + $56
    86                          F_USED = $1d0000 + $0
    87                          F_BUSED = $1d0000 + $a
    88                          core_end = $1d0000 + $b578
    89                          f_mark = $1d0000 + $52
    90                          rname = $1d0000 + $70
    91                          PREFIX = $1d0000 + $1a00
    92                          IOC_HOUR = $1bfcaa
    93                          f_used = $1d0000 + $40
    94                          f = $1d0000 + $40
    95                          lookup = $1d0000 + $a3e4
    96                          out24 = $1d0000 + $b44e
    97                          F_DIRTY = $1d0000 + $6
    98                          F_DEV = $1d0000 + $1
    99                          putname = $1d0000 + $a0d8
   100                          wr_blk2 = $1d0000 + $a200
   101                          FCBT = $1d0000 + $1900
   102                          markgeeof = $1d0000 + $b232
   103                          f_stor = $1d0000 + $42
   104                          c_seteof = $1d0000 + $b47e
   105                          r_dirkey = $1d0000 + $2e
   106                          F_DATABLK = $1d0000 + $1c
   107                          fbuf_idx = $1d0000 + $afef
   108                          f_idxblk = $1d0000 + $5e
   109                          mapblock = $1d0000 + $b042
   110                          F_NLM = $1d0000 + $4
   111                          zblk2 = $1d0000 + $a106
   112                          F_NLC = $1d0000 + $5
   113                          DPB = $1d0000 + $1100
   114                          IOC_DOM = $1bfcae
   115                          F_DATAFB = $1d0000 + $1a
   116                          MLIDP = $1d0000 + $1100
   117                          errw = $1d0000 + $4
   118                          fileblock = $1d0000 + $b034
   119                          wrb = $1d0000 + $a1db
   120                          w3 = $1d0000 + $aa
   121                          s1 = $1d0000 + $d6
   122                          w2 = $1d0000 + $a8
   123                          s0 = $1d0000 + $d4
   124                          w1 = $1d0000 + $a6
   125                          zblk = $1d0000 + $a0fb
   126                          IOB_ADDRESS = $1bfc95
   127                          io_dev = $1d0000 + $18
   128                          w0 = $1d0000 + $a4
   129                          c_getmark = $1d0000 + $b464
   130                          nextname = $1d0000 + $a2e9
   131                          c_destroy = $1d0000 + $a92a
   132                          r_isvol = $1d0000 + $2c
   133                          isvolhdr = $1d0000 + $a31c
   134                          w6 = $1d0000 + $b0
   135                          w5 = $1d0000 + $ae
   136                          volinfo = $1d0000 + $a4fc
   137                          f_dirblk = $1d0000 + $4c
   138                          w4 = $1d0000 + $ac
   139                          clrname = $1d0000 + $a0c9
   140                          io_blk = $1d0000 + $1a
   141                          c_setinfo = $1d0000 + $ac08
   142                          r_block = $1d0000 + $30
   143                          f_key = $1d0000 + $48
   144                          div512 = $1d0000 + $a123
   145                          dirtyand = $1d0000 + $a11a
   146                          blkread = $1d0000 + $a1a4
   147                          vb_bm = $1d0000 + $26
   148                          bitmask = $1d0000 + $a090
   149                          blkset = $1d0000 + $a179
   150                          newname = $1d0000 + $80
   151                          c_online = $1d0000 + $ac8d
   152                          F_KEY = $1d0000 + $8
   153                          flushfcb = $1d0000 + $af52
   154                          loaddata = $1d0000 + $b1e5
   155                          getfcb = $1d0000 + $aded
   156                          blkerr = $1d0000 + $a1b8
   157                          readloop = $1d0000 + $b284
   158                          parm24 = $1d0000 + $b43c
   159                          IOB_BLOCK = $1bfc93
   160                          OLD = $1d0000 + $1a88
   161                          wr_blk = $1d0000 + $a1f3
   162                          IOB_READ = $1bfc90
   163                          getptr = $1d0000 + $a068
   164                          transout = $1d0000 + $b27a
   165                          fullpath = $1d0000 + $a245
   166                          dirtyand_acc = $1d0000 + $af3b
   167                          trycall = $1d0000 + $a010
   168                          c_setbuf = $1d0000 + $b544
   169                          CBL = $1d0000
   170                          f_entno = $1d0000 + $47
   171                          c_newline = $1d0000 + $af44
   172                          freefile = $1d0000 + $a873
   173                          ep = $1d0000 + $22
   174                          callno = $1d0000 + $6
   175                          c_open = $1d0000 + $ae4b
   176                          copyent = $1d0000 + $a0a7
   177                          count = $1d0000 + $cc
   178                          c_getinfo = $1d0000 + $ab7e
   179                          IOC_YEAR = $1bfcaf
   180                          MAGIC = $1d0000 + $d5a7
   181                          c_close = $1d0000 + $b3ba
   182                          BLK2 = $1d0000 + $1500
   183                          rdb = $1d0000 + $a1d2
   184                          entoff = $1d0000 + $a076
   185                          freeslot = $1d0000 + $a697
   186                          rd_blk2 = $1d0000 + $a1f8
   187                          mli_done = $1d0000 + $9f7f
   188                          c_geteof = $1d0000 + $b471
   189                          savesp = $1d0000 + $0
   190                          mb = $1d0000 + $b6
   191                          mlimagic = $1d0000 + $fe
   192                          f_dirty = $1d0000 + $46
   193                          pos = $1d0000 + $24
   194                          ch = $1d0000 + $ce
   195                          c_setmark = $1d0000 + $b41a
   196                          alloc_f = $1d0000 + $b4
   197                          f_bused = $1d0000 + $4a
   198                          F_IOBUF = $1d0000 + $16
   199                          tryvec = $1d0000 + $20
   200                          dirtyor = $1d0000 + $a111
   201                          name2rname = $1d0000 + $a3a2
   202                          ubuf = $1d0000 + $14
   203                          info = $1d0000 + $90
   204                          rd_blk_nt = $1d0000 + $a210
   205                          IOC_MONTH = $1bfcad
   206                          f_datablk = $1d0000 + $5c
   207                          r_entno = $1d0000 + $32
   208                          F_DIRBLK = $1d0000 + $c
   209                          vb_total = $1d0000 + $28
   210                          freecount = $1d0000 + $a61c
   211                          rd_blk = $1d0000 + $a1ee
   212                          BLK = $1d0000 + $1300
   213                          findvol = $1d0000 + $a36f

; ******** Source: mli816.a
    14                          
    15                          FIDP		= $1200
    16                          FI_LINE		= $1c00			; the command line (up to 70 characters, 0 ended)
    17                          FI_PARM		= $1c50			; the MLI parameter table (32 bytes)
    18                          FI_MLIPFX	= $1a00			; the MLI's own prefix (mli816c.a PREFIX, 66)
    19                          FI_SAVEPFX	= $1c70			; the prefix, kept while CATALOG changes it (66)
    20                          FI_FULL		= $1cb4			; the full path of the directory being catalogued (66)
    21                          FI_ARG		= $1d00			; the command's argument, counted (66)
    22                          FI_VOLP		= $1d44			; "/VOL", counted (18)
    23                          FI_DIRBLK	= $1e00			; a directory block (512)
    24                          FI_IOBUF	= $17a000		; the open directory's I/O buffer (1024); ON_LINE's buffer
    25                          
    26                          FI_KEYQ_SIZE	= $1bfc00
    27                          FI_KEYQ_WAITING	= $1bfc01
    28                          FI_KEYQ_DEQUEUE	= $1bfc02
    29                          FI_CHAROUT	= $1bfc12
    30                          FI_REGISTER	= $1bfc13
    31                          FI_VIDMODE	= $1bfc20
    32                          
    33                          ; direct page ($1200)
    34                          fisp		= $00			; (3+1) puts: the string
    35                          finum		= $04			; (4) putdec: the number
    36                          fidigs		= $08			; (12) its digits
    37                          fiwidth		= $14
    38                          ficpath		= $16			; (3+1) CATALOG: the path (0: the prefix)
    39                          fierr		= $1a
    40                          fifirst		= $1c
    41                          fient		= $1e			; an entry (bank 0)
    42                          fie		= $20
    43                          fiet		= $22
    44                          fishort		= $24			; 40 column mode: the short catalog
    45                          firef		= $26
    46                          fit0		= $28
    47                          fit1		= $2a
    48                          fit2		= $2c
    49                          fidate		= $2e
    50                          fitime		= $30
    51                          ficmd		= $32
    52                          
    53                          !macro A8 {
    54                          	sep #$20
    55                          	!as
    56                          }
    57                          !macro A16 {
    58                          	rep #$20
    59                          	!al
    60                          }
    61                          !macro AXY16 {
    62                          	rep #$30
    63                          	!al
    64                          	!rl
    65                          }
    66                          !macro MLI .call {			; an MLI call with FI_PARM: carry set and A = the error
    67                          	jsl core_mli
    68                          	!byte .call
    69                          	!24 FI_PARM
    70                          }
    71                          !macro PUTS .s {
    72                          	lda #.s
    73                          	jsr fiputs
    74                          }
    75                          
    76                          	* = MLIBASE & $ffff
    77                          	!al
    78                          	!rl
    79                          
    80  ee00 5c009f1d           	jml core_mli			; +0 the MLI
    81  ee04 5c1aee1c           	jml $1c0000 + fifiler		; +4 the ROM filer
    82  ee08 494d4c5052444f53   	!tx "IMLPRDOS"			; +8
    83  ee10 00ee1c00           	!32 MLIBASE			; +16 where this was assembled for
    84  ee14 0001               	!16 $0100			; +20 version
    85  ee16 5c4ef01c           	jml $1c0000 + ficatalog		; +22 CATALOG
    86                          
    87                          ; ---------------------------------------------------------------- the ROM filer
    88                          
    89                          	!zone fifiler
    90                          fifiler				; JSL here (native mode): the filer's command line, until Q
    91  ee1a 08                 	php
    92  ee1b c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
    93  ee1d da                 	phx
    94  ee1e 5a                 	phy
    95  ee1f 0b                 	phd
    96  ee20 8b                 	phb
    97  ee21 a90012             	lda #FIDP
    98  ee24 5b                 	tcd
    99  ee25 f40000             	pea $0000
   100  ee28 ab                 	plb
   101  ee29 ab                 	plb
   102  ee2a a93ef52055f4       	+PUTS fibanner
   103  ee30 a955f52055f4       .cmd	+PUTS fiprompt
   104  ee36 20f0f4             	jsr figetline
   105  ee39 e220               	+A8			; the command: its first letter, then the argument (anything
   106  ee3b a20000             	ldx #0			; after the first space)
   107  ee3e bd001c             -	lda FI_LINE,x
   108  ee41 c920               	cmp #' '
   109  ee43 d003               	bne +
   110  ee45 e8                 	inx
   111  ee46 80f6               	bra -
   112  ee48 c961               +	cmp #'a'
   113  ee4a 9006               	bcc +
   114  ee4c c97b               	cmp #'z'+1
   115  ee4e b002               	bcs +
   116  ee50 e91f               	sbc #$1f
   117  ee52 8532               +	sta ficmd
   118  ee54 6433               	stz ficmd+1
   119  ee56 c900               	cmp #0
   120  ee58 f016               	beq .arg
   121  ee5a bd001c             -	lda FI_LINE,x
   122  ee5d f011               	beq .arg
   123  ee5f c920               	cmp #' '
   124  ee61 f003               	beq +
   125  ee63 e8                 	inx
   126  ee64 80f4               	bra -
   127                          +
   128  ee66 bd001c             -	lda FI_LINE,x
   129  ee69 c920               	cmp #' '
   130  ee6b d003               	bne .arg
   131  ee6d e8                 	inx
   132  ee6e 80f6               	bra -
   133  ee70 a00000             .arg	ldy #0
   134  ee73 bd001c             -	lda FI_LINE,x
   135  ee76 f007               	beq +
   136  ee78 c8                 	iny
   137  ee79 99001d             	sta FI_ARG,y
   138  ee7c e8                 	inx
   139  ee7d 80f4               	bra -
   140                          +
   141  ee7f c00000             -	cpy #0			; (trailing spaces off)
   142  ee82 f00a               	beq +
   143  ee84 b9001d             	lda FI_ARG,y
   144  ee87 c920               	cmp #' '
   145  ee89 d003               	bne +
   146  ee8b 88                 	dey
   147  ee8c 80f1               	bra -
   148  ee8e 98                 +	tya
   149  ee8f 8d001d             	sta FI_ARG
   150  ee92 c220               	+A16
   151  ee94 a532               	lda ficmd
   152  ee96 f098               	beq .cmd
   153  ee98 c94f00             	cmp #'O'
   154  ee9b d006               	bne +
   155  ee9d 20dbee             	jsr fionline
   156  eea0 4c30ee             	jmp .cmd
   157  eea3 c95000             +	cmp #'P'
   158  eea6 d006               	bne +
   159  eea8 2084ef             	jsr fiprefix
   160  eeab 4c30ee             	jmp .cmd
   161  eeae c94300             +	cmp #'C'
   162  eeb1 d006               	bne +
   163  eeb3 20f0ef             	jsr ficcmd
   164  eeb6 4c30ee             	jmp .cmd
   165  eeb9 c93f00             +	cmp #'?'
   166  eebc d009               	bne +
   167  eebe a95cf52055f4       	+PUTS fihelp
   168  eec4 4c30ee             	jmp .cmd
   169  eec7 c95100             +	cmp #'Q'
   170  eeca f009               	beq .quit
   171  eecc a9f9f52055f4       	+PUTS fiunknown
   172  eed2 4c30ee             	jmp .cmd
   173  eed5 ab                 .quit	plb
   174  eed6 2b                 	pld
   175  eed7 7a                 	ply
   176  eed8 fa                 	plx
   177  eed9 28                 	plp
   178  eeda 6b                 	rtl
   179                          
   180                          	!zone fionline
   181                          fionline			; O: the volumes online
   182  eedb a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
   183  eede a90000             	lda #0			; device 0 with an error starts with one too)
   184  eee1 9f00a017           -	sta FI_IOBUF,x
   185  eee5 ca                 	dex
   186  eee6 ca                 	dex
   187  eee7 10f8               	bpl -
   188  eee9 e220               	+A8
   189  eeeb a902               	lda #2
   190  eeed 8d501c             	sta FI_PARM
   191  eef0 9c511c             	stz FI_PARM+1
   192  eef3 c220               	+A16
   193  eef5 a900a0             	lda #FI_IOBUF & $ffff
   194  eef8 8d521c             	sta FI_PARM+2
   195  eefb a91700             	lda #FI_IOBUF >> 16
   196  eefe 8d541c             	sta FI_PARM+4
   197  ef01 22009f1dc5501c00   	+MLI $c5
   198  ef09 9003               	bcc +
   199  ef0b 4c0af0             	jmp fierror
   200  ef0e a20000             +	ldx #0
   201  ef11 a91000             	lda #16
   202  ef14 852a               	sta fit1
   203  ef16 bf00a017           .rec	lda FI_IOBUF,x
   204  ef1a 29ff00             	and #$00ff
   205  ef1d d00a               	bne +
   206  ef1f bf01a017           	lda FI_IOBUF+1,x
   207  ef23 29ff00             	and #$00ff
   208  ef26 d001               	bne +
   209  ef28 60                 	rts
   210  ef29 8628               +	stx fit0
   211  ef2b bf00a017           	lda FI_IOBUF,x
   212  ef2f 4a                 	lsr
   213  ef30 4a                 	lsr
   214  ef31 4a                 	lsr
   215  ef32 4a                 	lsr
   216  ef33 2076f4             	jsr fihexdig
   217  ef36 a92000             	lda #' '
   218  ef39 2032f4             	jsr fiputc
   219  ef3c 2032f4             	jsr fiputc
   220  ef3f a628               	ldx fit0
   221  ef41 bf00a017           	lda FI_IOBUF,x
   222  ef45 290f00             	and #$000f
   223  ef48 f016               	beq .err
   224  ef4a 852c               	sta fit2
   225  ef4c a92f00             	lda #'/'
   226  ef4f 2032f4             	jsr fiputc
   227  ef52 e8                 -	inx
   228  ef53 bf00a017           	lda FI_IOBUF,x
   229  ef57 2032f4             	jsr fiputc
   230  ef5a c62c               	dec fit2
   231  ef5c d0f4               	bne -
   232  ef5e 8015               	bra .nl
   233  ef60 a921f62055f4       .err	+PUTS fierrpar
   234  ef66 a628               	ldx fit0
   235  ef68 bf01a017           	lda FI_IOBUF+1,x
   236  ef6c 206df4             	jsr fihex8
   237  ef6f a92900             	lda #')'
   238  ef72 2032f4             	jsr fiputc
   239  ef75 203ff4             .nl	jsr ficr
   240  ef78 a528               	lda fit0
   241  ef7a 18                 	clc
   242  ef7b 691000             	adc #16
   243  ef7e aa                 	tax
   244  ef7f c62a               	dec fit1
   245  ef81 d093               	bne .rec
   246  ef83 60                 	rts
   247                          
   248                          	!zone fiprefix
   249                          fiprefix			; P [path]: set the prefix, or show it
   250  ef84 ad001d             	lda FI_ARG
   251  ef87 29ff00             	and #$00ff
   252  ef8a d028               	bne .set
   253  ef8c a9b41c             	lda #FI_FULL
   254  ef8f 20c0ef             	jsr figetpfx
   255  ef92 adb41c             	lda FI_FULL
   256  ef95 29ff00             	and #$00ff
   257  ef98 d007               	bne +
   258  ef9a a916f62055f4       	+PUTS finopfx
   259  efa0 60                 	rts
   260  efa1 8528               +	sta fit0
   261  efa3 a20000             	ldx #0
   262  efa6 bdb51c             -	lda FI_FULL+1,x
   263  efa9 2032f4             	jsr fiputc
   264  efac e8                 	inx
   265  efad e428               	cpx fit0
   266  efaf d0f5               	bne -
   267  efb1 4c3ff4             	jmp ficr
   268  efb4 a9001d             .set	lda #FI_ARG
   269  efb7 20d8ef             	jsr fisetpfx
   270  efba 9003               	bcc +
   271  efbc 4c0af0             	jmp fierror
   272  efbf 60                 +	rts
   273                          
   274                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
   275  efc0 8d511c             	sta FI_PARM+1
   276  efc3 9c531c             	stz FI_PARM+3
   277  efc6 e220               	+A8
   278  efc8 a901               	lda #1
   279  efca 8d501c             	sta FI_PARM
   280  efcd c220               	+A16
   281  efcf 22009f1dc7501c00   	+MLI $c7
   282  efd7 60                 	rts
   283                          
   284                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
   285  efd8 8d511c             	sta FI_PARM+1
   286  efdb 9c531c             	stz FI_PARM+3
   287  efde e220               	+A8
   288  efe0 a901               	lda #1
   289  efe2 8d501c             	sta FI_PARM
   290  efe5 c220               	+A16
   291  efe7 22009f1dc6501c00   	+MLI $c6
   292  efef 60                 	rts
   293                          
   294                          	!zone ficcmd
   295                          ficcmd				; C [path]: catalog
   296  eff0 6416               	stz ficpath
   297  eff2 6418               	stz ficpath+2
   298  eff4 ad001d             	lda FI_ARG
   299  eff7 29ff00             	and #$00ff
   300  effa f005               	beq +
   301  effc a9001d             	lda #FI_ARG
   302  efff 8516               	sta ficpath
   303  f001 208ff0             +	jsr fidocat
   304  f004 f003               	beq +
   305  f006 4c0af0             	jmp fierror
   306  f009 60                 +	rts
   307                          
   308                          	!zone fierror
   309                          fierror				; "Error $xx: the message"
   310  f00a 29ff00             	and #$00ff
   311  f00d 8528               	sta fit0
   312  f00f a92af62055f4       	+PUTS fierrtxt
   313  f015 a528               	lda fit0
   314  f017 206df4             	jsr fihex8
   315  f01a a93a00             	lda #':'
   316  f01d 2032f4             	jsr fiputc
   317  f020 a92000             	lda #' '
   318  f023 2032f4             	jsr fiputc
   319  f026 a20000             	ldx #0
   320  f029 bf63f71c           .l	lda+3 $1c0000 + fierrtab,x	; (code, message, 0) ..., 0
   321  f02d 29ff00             	and #$00ff
   322  f030 f011               	beq .found			; (the end: "error")
   323  f032 c528               	cmp fit0
   324  f034 f00d               	beq .found
   325  f036 e8                 -	inx
   326  f037 bf63f71c           	lda+3 $1c0000 + fierrtab,x
   327  f03b 29ff00             	and #$00ff
   328  f03e d0f6               	bne -
   329  f040 e8                 	inx
   330  f041 80e6               	bra .l
   331  f043 8a                 .found	txa
   332  f044 18                 	clc
   333  f045 6964f7             	adc #fierrtab+1
   334  f048 2055f4             	jsr fiputs
   335  f04b 4c3ff4             	jmp ficr
   336                          
   337                          ; ---------------------------------------------------------------- CATALOG
   338                          
   339                          	!zone ficatalog
   340                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
   341  f04e 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
   342  f04f 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
   343  f050 c238               	rep #$38		; (16 bits, binary: the caller's D flag comes back with its P)
   344  f052 da                 	phx
   345  f053 5a                 	phy
   346  f054 0b                 	phd
   347  f055 8b                 	phb
   348  f056 a8                 	tay
   349  f057 a90012             	lda #FIDP
   350  f05a 5b                 	tcd
   351  f05b f40000             	pea $0000
   352  f05e ab                 	plb
   353  f05f ab                 	plb
   354  f060 8416               	sty ficpath
   355  f062 8a                 	txa
   356  f063 29ff00             	and #$00ff
   357  f066 8518               	sta ficpath+2
   358  f068 208ff0             	jsr fidocat
   359  f06b 29ff00             	and #$00ff
   360  f06e 851a               	sta fierr
   361  f070 e220               	+A8			; 1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
   362  f072 a309               	lda 9,s
   363  f074 297c               	and #$7c
   364  f076 a61a               	ldx fierr
   365  f078 d004               	bne +
   366  f07a 0902               	ora #$02
   367  f07c 8002               	bra ++
   368  f07e 0901               +	ora #$01
   369  f080 8309               ++	sta 9,s
   370  f082 c220               	+A16
   371  f084 ab                 	plb
   372  f085 2b                 	pld
   373  f086 7a                 	ply
   374  f087 fa                 	plx
   375  f088 28                 	plp
   376  f089 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
   377  f08d 28                 	plp
   378  f08e 6b                 	rtl
   379                          
   380                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
   381                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
   382                          	!zone fidocat
   383                          fidocat
   384  f08f 6424               	stz fishort
   385  f091 af20fc1b           	lda FI_VIDMODE
   386  f095 29ff00             	and #$00ff
   387  f098 c90800             	cmp #$0008
   388  f09b d002               	bne +
   389  f09d e624               	inc fishort
   390  f09f a9701c             +	lda #FI_SAVEPFX
   391  f0a2 20c0ef             	jsr figetpfx
   392  f0a5 a516               	lda ficpath
   393  f0a7 0518               	ora ficpath+2
   394  f0a9 d019               	bne .path
   395  f0ab a24000             	ldx #64			; the prefix
   396  f0ae bd701c             -	lda FI_SAVEPFX,x
   397  f0b1 9db41c             	sta FI_FULL,x
   398  f0b4 ca                 	dex
   399  f0b5 ca                 	dex
   400  f0b6 10f6               	bpl -
   401  f0b8 adb41c             	lda FI_FULL
   402  f0bb 29ff00             	and #$00ff
   403  f0be d035               	bne .go
   404  f0c0 a94000             	lda #$40		; (no prefix)
   405  f0c3 60                 	rts
   406  f0c4 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
   407  f0c6 8d511c             	sta FI_PARM+1		; the old one back
   408  f0c9 a518               	lda ficpath+2
   409  f0cb 8d531c             	sta FI_PARM+3
   410  f0ce e220               	+A8
   411  f0d0 a901               	lda #1
   412  f0d2 8d501c             	sta FI_PARM
   413  f0d5 c220               	+A16
   414  f0d7 22009f1dc6501c00   	+MLI $c6
   415  f0df 9001               	bcc +
   416  f0e1 60                 	rts
   417  f0e2 a9b41c             +	lda #FI_FULL
   418  f0e5 20c0ef             	jsr figetpfx
   419  f0e8 a24000             	ldx #64			; the prefix back as it was: copied straight into the
   420  f0eb bd701c             -	lda FI_SAVEPFX,x	; MLI's (SET_PREFIX might refuse it)
   421  f0ee 9d001a             	sta FI_MLIPFX,x
   422  f0f1 ca                 	dex
   423  f0f2 ca                 	dex
   424  f0f3 10f6               	bpl -
   425  f0f5 adb41c             .go	lda FI_FULL		; the path, without its final /
   426  f0f8 29ff00             	and #$00ff
   427  f0fb 3a                 	dec
   428  f0fc 8528               	sta fit0
   429  f0fe a20000             	ldx #0
   430  f101 e428               -	cpx fit0
   431  f103 f009               	beq +
   432  f105 bdb51c             	lda FI_FULL+1,x
   433  f108 2032f4             	jsr fiputc
   434  f10b e8                 	inx
   435  f10c 80f3               	bra -
   436  f10e 203ff4             +	jsr ficr
   437  f111 203ff4             	jsr ficr
   438  f114 a932f6             	lda #fihdr80
   439  f117 a624               	ldx fishort
   440  f119 f003               	beq +
   441  f11b a984f6             	lda #fihdr40
   442  f11e 2055f4             +	jsr fiputs
   443  f121 203ff4             	jsr ficr
   444  f124 a9b41c             	lda #FI_FULL		; OPEN
   445  f127 8d511c             	sta FI_PARM+1
   446  f12a 9c531c             	stz FI_PARM+3
   447  f12d a900a0             	lda #FI_IOBUF & $ffff
   448  f130 8d541c             	sta FI_PARM+4
   449  f133 a91700             	lda #FI_IOBUF >> 16
   450  f136 8d561c             	sta FI_PARM+6
   451  f139 e220               	+A8
   452  f13b a903               	lda #3
   453  f13d 8d501c             	sta FI_PARM
   454  f140 c220               	+A16
   455  f142 22009f1dc8501c00   	+MLI $c8
   456  f14a 9001               	bcc +
   457  f14c 60                 	rts
   458  f14d ad571c             +	lda FI_PARM+7
   459  f150 29ff00             	and #$00ff
   460  f153 8526               	sta firef
   461  f155 a90100             	lda #1
   462  f158 851c               	sta fifirst
   463  f15a a9001e             .rd	lda #FI_DIRBLK		; READ a block
   464  f15d 8d521c             	sta FI_PARM+2
   465  f160 9c541c             	stz FI_PARM+4
   466  f163 a90002             	lda #512
   467  f166 8d551c             	sta FI_PARM+5
   468  f169 e220               	+A8
   469  f16b a904               	lda #4
   470  f16d 8d501c             	sta FI_PARM
   471  f170 a526               	lda firef
   472  f172 8d511c             	sta FI_PARM+1
   473  f175 c220               	+A16
   474  f177 22009f1dca501c00   	+MLI $ca
   475  f17f 900b               	bcc +
   476  f181 c94c00             	cmp #$4c		; the end; any other error is returned
   477  f184 f042               	beq .end
   478  f186 48                 	pha
   479  f187 2068f2             	jsr .close
   480  f18a 68                 	pla
   481  f18b 60                 	rts
   482  f18c ad571c             +	lda FI_PARM+7
   483  f18f c90002             	cmp #512
   484  f192 d034               	bne .end
   485  f194 a90100             	lda #1
   486  f197 8520               	sta fie
   487  f199 a9041e             	lda #FI_DIRBLK+4
   488  f19c 851e               	sta fient
   489  f19e a51c               	lda fifirst
   490  f1a0 f007               	beq .e
   491  f1a2 e620               	inc fie
   492  f1a4 a92b1e             	lda #FI_DIRBLK+4+39
   493  f1a7 851e               	sta fient
   494  f1a9 b21e               .e	lda (fient)
   495  f1ab 29f000             	and #$00f0
   496  f1ae f003               	beq +
   497  f1b0 207ff2             	jsr ficatent
   498  f1b3 a51e               +	lda fient
   499  f1b5 18                 	clc
   500  f1b6 692700             	adc #39
   501  f1b9 851e               	sta fient
   502  f1bb e620               	inc fie
   503  f1bd a520               	lda fie
   504  f1bf c90e00             	cmp #14
   505  f1c2 d0e5               	bne .e
   506  f1c4 641c               	stz fifirst
   507  f1c6 8092               	bra .rd
   508  f1c8 2068f2             .end	jsr .close
   509  f1cb e220               	+A8			; the volume: "/" and the first name of the path
   510  f1cd a20100             	ldx #1
   511  f1d0 bdb41c             -	lda FI_FULL,x
   512  f1d3 9d441d             	sta FI_VOLP,x
   513  f1d6 e8                 	inx
   514  f1d7 e01100             	cpx #17
   515  f1da f007               	beq +
   516  f1dc bdb41c             	lda FI_FULL,x
   517  f1df c92f               	cmp #'/'
   518  f1e1 d0ed               	bne -
   519  f1e3 ca                 +	dex
   520  f1e4 8a                 	txa
   521  f1e5 8d441d             	sta FI_VOLP
   522  f1e8 c220               	+A16
   523  f1ea a9441d             	lda #FI_VOLP		; GET_FILE_INFO
   524  f1ed 8d511c             	sta FI_PARM+1
   525  f1f0 9c531c             	stz FI_PARM+3
   526  f1f3 e220               	+A8
   527  f1f5 a90a               	lda #$0a
   528  f1f7 8d501c             	sta FI_PARM
   529  f1fa c220               	+A16
   530  f1fc 22009f1dc4501c00   	+MLI $c4
   531  f204 9001               	bcc +
   532  f206 60                 	rts
   533  f207 203ff4             +	jsr ficr
   534  f20a a524               	lda fishort
   535  f20c d01d               	bne .short
   536  f20e a9abf62055f4       	+PUTS fifree80
   537  f214 204df2             	jsr .free
   538  f217 a9b8f62055f4       	+PUTS fiused80
   539  f21d 2056f2             	jsr .used
   540  f220 a9caf62055f4       	+PUTS fitotal80
   541  f226 205bf2             	jsr .total
   542  f229 801b               	bra .done
   543  f22b a9ddf62055f4       .short	+PUTS fifree40
   544  f231 204df2             	jsr .free
   545  f234 a9e3f62055f4       	+PUTS fiused40
   546  f23a 2056f2             	jsr .used
   547  f23d a9eaf62055f4       	+PUTS fitotal40
   548  f243 205bf2             	jsr .total
   549  f246 203ff4             .done	jsr ficr
   550  f249 a90000             	lda #0
   551  f24c 60                 	rts
   552  f24d ad561c             .free	lda FI_PARM+6		; total - used
   553  f250 38                 	sec
   554  f251 ed591c             	sbc FI_PARM+9
   555  f254 8008               	bra .n5
   556  f256 ad591c             .used	lda FI_PARM+9
   557  f259 8003               	bra .n5
   558  f25b ad561c             .total	lda FI_PARM+6
   559  f25e 8504               .n5	sta finum
   560  f260 6406               	stz finum+2
   561  f262 a90500             	lda #5
   562  f265 4ca6f4             	jmp fiputdec
   563  f268 e220               .close	+A8			; CLOSE
   564  f26a a901               	lda #1
   565  f26c 8d501c             	sta FI_PARM
   566  f26f a526               	lda firef
   567  f271 8d511c             	sta FI_PARM+1
   568  f274 c220               	+A16
   569  f276 22009f1dcc501c00   	+MLI $cc
   570  f27e 60                 	rts
   571                          
   572                          	!zone ficatent
   573                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
   574  f27f a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
   575  f282 b11e               	lda (fient),y
   576  f284 290200             	and #$0002
   577  f287 f003               	beq +
   578  f289 a9f6ff             	lda #' '-'*'
   579  f28c 18                 +	clc
   580  f28d 692a00             	adc #'*'
   581  f290 2032f4             	jsr fiputc
   582  f293 b21e               	lda (fient)		; the name
   583  f295 290f00             	and #$000f
   584  f298 8528               	sta fit0
   585  f29a a00100             	ldy #1
   586  f29d b11e               -	lda (fient),y
   587  f29f 2032f4             	jsr fiputc
   588  f2a2 c428               	cpy fit0
   589  f2a4 c8                 	iny
   590  f2a5 90f6               	bcc -
   591  f2a7 a91000             	lda #16
   592  f2aa 38                 	sec
   593  f2ab e528               	sbc fit0
   594  f2ad aa                 	tax
   595  f2ae 2044f4             	jsr fispaces
   596  f2b1 a01000             	ldy #$10		; the type
   597  f2b4 b11e               	lda (fient),y
   598  f2b6 29ff00             	and #$00ff
   599  f2b9 8522               	sta fiet
   600  f2bb 2055f3             	jsr fitypename
   601  f2be a92000             	lda #' '
   602  f2c1 2032f4             	jsr fiputc
   603  f2c4 a01300             	ldy #$13		; blocks
   604  f2c7 b11e               	lda (fient),y
   605  f2c9 8504               	sta finum
   606  f2cb 6406               	stz finum+2
   607  f2cd a90600             	lda #6
   608  f2d0 20a6f4             	jsr fiputdec
   609  f2d3 a524               	lda fishort
   610  f2d5 f00f               	beq +
   611  f2d7 a92000             	lda #' '
   612  f2da 2032f4             	jsr fiputc
   613  f2dd a02100             	ldy #$21
   614  f2e0 2089f3             	jsr fidatetext
   615  f2e3 4c3ff4             	jmp ficr
   616  f2e6 a20200             +	ldx #2
   617  f2e9 2044f4             	jsr fispaces
   618  f2ec a02100             	ldy #$21		; modified
   619  f2ef 2089f3             	jsr fidatetext
   620  f2f2 a20200             	ldx #2
   621  f2f5 2044f4             	jsr fispaces
   622  f2f8 a01800             	ldy #$18		; created
   623  f2fb 2089f3             	jsr fidatetext
   624  f2fe a92000             	lda #' '
   625  f301 2032f4             	jsr fiputc
   626  f304 a01500             	ldy #$15		; the end of file
   627  f307 b11e               	lda (fient),y
   628  f309 8504               	sta finum
   629  f30b c8                 	iny
   630  f30c c8                 	iny
   631  f30d b11e               	lda (fient),y
   632  f30f 29ff00             	and #$00ff
   633  f312 8506               	sta finum+2
   634  f314 a90800             	lda #8
   635  f317 20a6f4             	jsr fiputdec
   636  f31a a01f00             	ldy #$1f
   637  f31d b11e               	lda (fient),y
   638  f31f 8528               	sta fit0
   639  f321 a522               	lda fiet
   640  f323 c90400             	cmp #$04
   641  f326 d014               	bne +
   642  f328 a9f2f62055f4       	+PUTS fircol
   643  f32e a528               	lda fit0
   644  f330 8504               	sta finum
   645  f332 6406               	stz finum+2
   646  f334 a90500             	lda #5
   647  f337 20a6f4             	jsr fiputdec
   648  f33a 8016               	bra .nl
   649  f33c c90600             +	cmp #$06
   650  f33f d011               	bne .nl
   651  f341 a9f7f62055f4       	+PUTS fiacol
   652  f347 a528               	lda fit0
   653  f349 eb                 	xba
   654  f34a 206df4             	jsr fihex8
   655  f34d a528               	lda fit0
   656  f34f 206df4             	jsr fihex8
   657  f352 4c3ff4             .nl	jmp ficr
   658                          
   659                          	!zone fitypename
   660                          fitypename			; the type fiet: its 3 letter name, or $hh
   661  f355 a20000             	ldx #0
   662  f358 bf2bf71c           .l	lda+3 $1c0000 + fitypes,x
   663  f35c 29ff00             	and #$00ff
   664  f35f c522               	cmp fiet
   665  f361 f014               	beq .found
   666  f363 e8                 	inx
   667  f364 e8                 	inx
   668  f365 e8                 	inx
   669  f366 e8                 	inx
   670  f367 e03800             	cpx #14*4
   671  f36a d0ec               	bne .l
   672  f36c a92400             	lda #'$'
   673  f36f 2032f4             	jsr fiputc
   674  f372 a522               	lda fiet
   675  f374 4c6df4             	jmp fihex8
   676  f377 a90300             .found	lda #3
   677  f37a 852a               	sta fit1
   678  f37c e8                 -	inx
   679  f37d bf2bf71c           	lda+3 $1c0000 + fitypes,x
   680  f381 2032f4             	jsr fiputc
   681  f384 c62a               	dec fit1
   682  f386 d0f4               	bne -
   683  f388 60                 	rts
   684                          
   685                          	!zone fidatetext
   686                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
   687  f389 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
   688  f38b 852e               	sta fidate
   689  f38d c8                 	iny
   690  f38e c8                 	iny
   691  f38f b11e               	lda (fient),y
   692  f391 8530               	sta fitime
   693  f393 a52e               	lda fidate
   694  f395 d003               	bne +
   695  f397 4c21f4             .none0	jmp .none
   696  f39a 4a                 +	lsr
   697  f39b 4a                 	lsr
   698  f39c 4a                 	lsr
   699  f39d 4a                 	lsr
   700  f39e 4a                 	lsr
   701  f39f 290f00             	and #$000f
   702  f3a2 f0f3               	beq .none0
   703  f3a4 c90d00             	cmp #13
   704  f3a7 b0ee               	bcs .none0
   705  f3a9 852a               	sta fit1		; month
   706  f3ab a52e               	lda fidate
   707  f3ad 291f00             	and #$001f
   708  f3b0 2087f4             	jsr fidec2
   709  f3b3 a92d00             	lda #'-'
   710  f3b6 2032f4             	jsr fiputc
   711  f3b9 a52a               	lda fit1		; the month's name
   712  f3bb 3a                 	dec
   713  f3bc 852c               	sta fit2
   714  f3be 0a                 	asl
   715  f3bf 652c               	adc fit2
   716  f3c1 aa                 	tax
   717  f3c2 a90300             	lda #3
   718  f3c5 852c               	sta fit2
   719  f3c7 bf07f71c           -	lda+3 $1c0000 + fimonths,x
   720  f3cb 2032f4             	jsr fiputc
   721  f3ce e8                 	inx
   722  f3cf c62c               	dec fit2
   723  f3d1 d0f4               	bne -
   724  f3d3 a92d00             	lda #'-'
   725  f3d6 2032f4             	jsr fiputc
   726  f3d9 a52e               	lda fidate
   727  f3db eb                 	xba
   728  f3dc 4a                 	lsr
   729  f3dd 297f00             	and #$007f
   730  f3e0 c96400             	cmp #100
   731  f3e3 9003               	bcc +
   732  f3e5 e96400             	sbc #100
   733  f3e8 2087f4             +	jsr fidec2
   734  f3eb a524               	lda fishort
   735  f3ed f001               	beq +
   736  f3ef 60                 	rts
   737  f3f0 a92000             +	lda #' '
   738  f3f3 2032f4             	jsr fiputc
   739  f3f6 a530               	lda fitime
   740  f3f8 eb                 	xba
   741  f3f9 29ff00             	and #$00ff
   742  f3fc c91800             -	cmp #24
   743  f3ff 9005               	bcc +
   744  f401 e91800             	sbc #24
   745  f404 80f6               	bra -
   746  f406 2087f4             +	jsr fidec2
   747  f409 a93a00             	lda #':'
   748  f40c 2032f4             	jsr fiputc
   749  f40f a530               	lda fitime
   750  f411 29ff00             	and #$00ff
   751  f414 c93c00             -	cmp #60
   752  f417 9005               	bcc +
   753  f419 e93c00             	sbc #60
   754  f41c 80f6               	bra -
   755  f41e 4c87f4             +	jmp fidec2
   756  f421 a9fdf62055f4       .none	+PUTS finodate
   757  f427 a524               	lda fishort
   758  f429 d006               	bne +
   759  f42b a20600             	ldx #6
   760  f42e 4c44f4             	jmp fispaces
   761  f431 60                 +	rts
   762                          
   763                          ; ---------------------------------------------------------------- output
   764                          
   765                          	!zone fiputc
   766                          fiputc				; print A's low byte (A 8 or 16 bits)
   767  f432 08                 	php
   768  f433 e220               	+A8
   769  f435 8f12fc1b           	sta FI_CHAROUT
   770  f439 8f13fc1b           	sta FI_REGISTER
   771  f43d 28                 	plp
   772  f43e 60                 	rts
   773                          	!al
   774                          
   775  f43f a90d00             ficr	lda #$0d
   776  f442 80ee               	bra fiputc
   777                          
   778                          fispaces			; X spaces (none if X is 0 or negative)
   779  f444 e00000             	cpx #0
   780  f447 f00b               	beq +
   781  f449 3009               	bmi +
   782  f44b a92000             	lda #' '
   783  f44e 2032f4             	jsr fiputc
   784  f451 ca                 	dex
   785  f452 80f0               	bra fispaces
   786  f454 60                 +	rts
   787                          
   788                          fiputs				; print the string at A (bank $1C, 0 ended)
   789  f455 8500               	sta fisp
   790  f457 a91c00             	lda #$001c
   791  f45a 8502               	sta fisp+2
   792  f45c a00000             	ldy #0
   793  f45f b700               -	lda [fisp],y
   794  f461 29ff00             	and #$00ff
   795  f464 f006               	beq +
   796  f466 2032f4             	jsr fiputc
   797  f469 c8                 	iny
   798  f46a 80f3               	bra -
   799  f46c 60                 +	rts
   800                          
   801                          fihex8				; A's low byte in hex
   802  f46d 48                 	pha
   803  f46e 4a                 	lsr
   804  f46f 4a                 	lsr
   805  f470 4a                 	lsr
   806  f471 4a                 	lsr
   807  f472 2076f4             	jsr fihexdig
   808  f475 68                 	pla
   809                          fihexdig			; the hex digit for A's low 4 bits
   810  f476 290f00             	and #$000f
   811  f479 c90a00             	cmp #10
   812  f47c 9003               	bcc +
   813  f47e 690600             	adc #6
   814  f481 693000             +	adc #'0'
   815  f484 4c32f4             	jmp fiputc
   816                          
   817                          fidec2				; A (0-99) as two digits
   818  f487 a20000             	ldx #0
   819  f48a c90a00             -	cmp #10
   820  f48d 9006               	bcc +
   821  f48f e90a00             	sbc #10
   822  f492 e8                 	inx
   823  f493 80f5               	bra -
   824  f495 48                 +	pha
   825  f496 8a                 	txa
   826  f497 18                 	clc
   827  f498 693000             	adc #'0'
   828  f49b 2032f4             	jsr fiputc
   829  f49e 68                 	pla
   830  f49f 18                 	clc
   831  f4a0 693000             	adc #'0'
   832  f4a3 4c32f4             	jmp fiputc
   833                          
   834                          	!zone fiputdec
   835                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
   836  f4a6 8514               	sta fiwidth
   837  f4a8 a20000             	ldx #0
   838  f4ab 20d7f4             -	jsr fidiv10
   839  f4ae 9508               	sta fidigs,x
   840  f4b0 e8                 	inx
   841  f4b1 a504               	lda finum
   842  f4b3 0506               	ora finum+2
   843  f4b5 d0f4               	bne -
   844  f4b7 862c               	stx fit2
   845  f4b9 a514               	lda fiwidth
   846  f4bb 38                 	sec
   847  f4bc e52c               	sbc fit2
   848  f4be aa                 	tax
   849  f4bf 2044f4             	jsr fispaces
   850  f4c2 a62c               	ldx fit2
   851  f4c4 ca                 -	dex
   852  f4c5 b508               	lda fidigs,x
   853  f4c7 29ff00             	and #$00ff
   854  f4ca 18                 	clc
   855  f4cb 693000             	adc #'0'
   856  f4ce 2032f4             	jsr fiputc
   857  f4d1 e00000             	cpx #0
   858  f4d4 d0ee               	bne -
   859  f4d6 60                 	rts
   860                          
   861                          fidiv10				; finum /= 10, A = the remainder
   862  f4d7 a90000             	lda #0
   863  f4da a02000             	ldy #32
   864  f4dd 0604               -	asl finum
   865  f4df 2606               	rol finum+2
   866  f4e1 2a                 	rol
   867  f4e2 c90a00             	cmp #10
   868  f4e5 9005               	bcc +
   869  f4e7 e90a00             	sbc #10
   870  f4ea e604               	inc finum
   871  f4ec 88                 +	dey
   872  f4ed d0ee               	bne -
   873  f4ef 60                 	rts
   874                          
   875                          ; ---------------------------------------------------------------- input
   876                          
   877                          	!zone figetline
   878                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
   879  f4f0 a20000             	ldx #0
   880  f4f3 e220               .l	+A8
   881  f4f5 af00fc1b           	lda FI_KEYQ_SIZE
   882  f4f9 f0f8               	beq .l
   883  f4fb af01fc1b           	lda FI_KEYQ_WAITING
   884  f4ff 8f02fc1b           	sta FI_KEYQ_DEQUEUE
   885  f503 c90d               	cmp #$0d
   886  f505 f02d               	beq .cr
   887  f507 c908               	cmp #$08
   888  f509 f012               	beq .bs
   889  f50b c920               	cmp #$20
   890  f50d 90e4               	bcc .l
   891  f50f e04600             	cpx #70
   892  f512 b0df               	bcs .l
   893  f514 9d001c             	sta FI_LINE,x
   894  f517 2032f4             	jsr fiputc
   895  f51a e8                 	inx
   896  f51b 80d6               	bra .l
   897  f51d e00000             .bs	cpx #0
   898  f520 f0d1               	beq .l
   899  f522 a908               	lda #$08
   900  f524 2032f4             	jsr fiputc
   901  f527 a920               	lda #' '
   902  f529 2032f4             	jsr fiputc
   903  f52c a908               	lda #$08
   904  f52e 2032f4             	jsr fiputc
   905  f531 ca                 	dex
   906  f532 80bf               	bra .l
   907  f534 a900               .cr	lda #0
   908  f536 9d001c             	sta FI_LINE,x
   909  f539 c220               	+A16
   910  f53b 4c3ff4             	jmp ficr
   911                          
   912                          ; ---------------------------------------------------------------- text
   913                          
   914  f53e 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
   915  f555 46494c45523e00     fiprompt	!tx "FILER>", 0
   916  f55c 4f20202020202020...fihelp		!tx "O         The volumes online", $0d
   917  f579 50205b706174685d...		!tx "P [path]  Set the prefix (P: show it)", $0d
   918  f59f 43205b706174685d...		!tx "C [path]  Catalog (the prefix if none)", $0d
   919  f5c6 5120202020202020...		!tx "Q         Quit the filer", $0d
   920  f5df 3f20202020202020...		!tx "?         These commands", $0d, 0
   921  f5f9 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
   922  f616 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
   923  f621 286572726f722024...fierrpar	!tx "(error $", 0
   924  f62a 4572726f72202400   fierrtxt	!tx "Error $", 0
   925  f632 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
   926  f684 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
   927  f6ab 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
   928  f6b8 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
   929  f6ca 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
   930  f6dd 465245453a00       fifree40	!tx "FREE:", 0
   931  f6e3 20555345443a00     fiused40	!tx " USED:", 0
   932  f6ea 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
   933  f6f2 2020523d00         fircol		!tx "  R=", 0
   934  f6f7 2020413d2400       fiacol		!tx "  A=$", 0
   935  f6fd 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
   936  f707 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
   937  f72b 04                 fitypes		!byte $04
   938  f72c 545854             		!tx "TXT"
   939  f72f 06                 		!byte $06
   940  f730 42494e             		!tx "BIN"
   941  f733 0f                 		!byte $0f
   942  f734 444952             		!tx "DIR"
   943  f737 19                 		!byte $19
   944  f738 414442             		!tx "ADB"
   945  f73b 1a                 		!byte $1a
   946  f73c 415750             		!tx "AWP"
   947  f73f 1b                 		!byte $1b
   948  f740 415350             		!tx "ASP"
   949  f743 ef                 		!byte $ef
   950  f744 504153             		!tx "PAS"
   951  f747 f0                 		!byte $f0
   952  f748 434d44             		!tx "CMD"
   953  f74b fa                 		!byte $fa
   954  f74c 494e54             		!tx "INT"
   955  f74f fb                 		!byte $fb
   956  f750 495652             		!tx "IVR"
   957  f753 fc                 		!byte $fc
   958  f754 424153             		!tx "BAS"
   959  f757 fd                 		!byte $fd
   960  f758 564152             		!tx "VAR"
   961  f75b fe                 		!byte $fe
   962  f75c 52454c             		!tx "REL"
   963  f75f ff                 		!byte $ff
   964  f760 535953             		!tx "SYS"
   965  f763 27                 fierrtab	!byte $27
   966  f764 492f4f206572726f...		!tx "I/O error", 0
   967  f76e 28                 		!byte $28
   968  f76f 6e6f206465766963...		!tx "no device", 0
   969  f779 2b                 		!byte $2b
   970  f77a 7772697465207072...		!tx "write protected", 0
   971  f78a 40                 		!byte $40
   972  f78b 696e76616c696420...		!tx "invalid pathname", 0
   973  f79c 42                 		!byte $42
   974  f79d 746f6f206d616e79...		!tx "too many files open", 0
   975  f7b1 43                 		!byte $43
   976  f7b2 696e76616c696420...		!tx "invalid reference number", 0
   977  f7cb 44                 		!byte $44
   978  f7cc 70617468206e6f74...		!tx "path not found", 0
   979  f7db 45                 		!byte $45
   980  f7dc 766f6c756d65206e...		!tx "volume not found", 0
   981  f7ed 46                 		!byte $46
   982  f7ee 66696c65206e6f74...		!tx "file not found", 0
   983  f7fd 47                 		!byte $47
   984  f7fe 6475706c69636174...		!tx "duplicate file name", 0
   985  f812 48                 		!byte $48
   986  f813 6469736b2066756c...		!tx "disk full", 0
   987  f81d 49                 		!byte $49
   988  f81e 766f6c756d652064...		!tx "volume directory full", 0
   989  f834 4b                 		!byte $4b
   990  f835 756e737570706f72...		!tx "unsupported storage type", 0
   991  f84e 4c                 		!byte $4c
   992  f84f 656e64206f662066...		!tx "end of file", 0
   993  f85b 4d                 		!byte $4d
   994  f85c 706f736974696f6e...		!tx "position out of range", 0
   995  f872 4e                 		!byte $4e
   996  f873 6163636573732065...		!tx "access error", 0
   997  f880 50                 		!byte $50
   998  f881 66696c6520697320...		!tx "file is open", 0
   999  f88e 52                 		!byte $52
  1000  f88f 6e6f742061205072...		!tx "not a ProDOS volume", 0
  1001  f8a3 5a                 		!byte $5a
  1002  f8a4 64616d6167656420...		!tx "damaged volume", 0
  1003  f8b3 00                 		!byte 0
  1004  f8b4 6572726f7200       		!tx "error", 0
  1005                          fiend
