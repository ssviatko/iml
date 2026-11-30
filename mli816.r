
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
     2                          calltab = $1d0000 + $9e2c
     3                          F_ENTNO = $1d0000 + $7
     4                          f_datafb = $1d0000 + $5a
     5                          v8 = $1d0000 + $c8
     6                          f_eof = $1d0000 + $4e
     7                          putwhen = $1d0000 + $9ef0
     8                          f_acc = $1d0000 + $43
     9                          IOC_UPDATE = $1bfcb2
    10                          t2 = $1d0000 + $38
    11                          v3 = $1d0000 + $be
    12                          goodname = $1d0000 + $a016
    13                          t3 = $1d0000 + $3a
    14                          F_IDXBLK = $1d0000 + $1e
    15                          v2 = $1d0000 + $bc
    16                          t0 = $1d0000 + $34
    17                          v1 = $1d0000 + $ba
    18                          t1 = $1d0000 + $36
    19                          v0 = $1d0000 + $b8
    20                          v7 = $1d0000 + $c6
    21                          bootprefix = $1d0000 + $9dbc
    22                          release = $1d0000 + $a369
    23                          v6 = $1d0000 + $c4
    24                          t4 = $1d0000 + $3c
    25                          v5 = $1d0000 + $c2
    26                          t5 = $1d0000 + $3e
    27                          v4 = $1d0000 + $c0
    28                          putfcb = $1d0000 + $aacd
    29                          c_flush = $1d0000 + $afde
    30                          r_dev = $1d0000 + $2a
    31                          io_buf = $1d0000 + $1c
    32                          dv0 = $1d0000 + $d0
    33                          blkwrite = $1d0000 + $9faf
    34                          dv1 = $1d0000 + $d2
    35                          wrdata = $1d0000 + $aca9
    36                          rd_vblk = $1d0000 + $a008
    37                          trans = $1d0000 + $ca
    38                          throw = $1d0000 + $9e07
    39                          IOB_DEVICE = $1bfc92
    40                          samename = $1d0000 + $a152
    41                          c_getbuf = $1d0000 + $b1d6
    42                          ENT = $1d0000 + $1acc
    43                          IOB_WRITE = $1bfc91
    44                          stamp = $1d0000 + $9f38
    45                          when = $1d0000 + $a0
    46                          nbitmap = $1d0000 + $a2d8
    47                          c_create = $1d0000 + $a4a7
    48                          c_read = $1d0000 + $aea9
    49                          mliinit = $1d0000 + $9dad
    50                          VBLK = $1d0000 + $1700
    51                          PATH = $1d0000 + $1a44
    52                          c_rename = $1d0000 + $a6f0
    53                          dircount = $1d0000 + $a40e
    54                          F_ACC = $1d0000 + $3
    55                          fbuf_data = $1d0000 + $ac8c
    56                          F_EOF = $1d0000 + $e
    57                          loadidx = $1d0000 + $acb1
    58                          c_setprefix = $1d0000 + $aa19
    59                          f_nlc = $1d0000 + $45
    60                          reffcb = $1d0000 + $aae2
    61                          setep = $1d0000 + $9e98
    62                          name = $1d0000 + $60
    63                          curfcb = $1d0000 + $2
    64                          pp = $1d0000 + $10
    65                          c_write = $1d0000 + $af36
    66                          nextname16 = $1d0000 + $a114
    67                          F_STOR = $1d0000 + $2
    68                          f_nlm = $1d0000 + $44
    69                          bufblk = $1d0000 + $9fe4
    70                          f_dev = $1d0000 + $41
    71                          pcounts = $1d0000 + $9e54
    72                          fb = $1d0000 + $b2
    73                          core_mli = $1d0000 + $9d00
    74                          isopen = $1d0000 + $a281
    75                          writeloop = $1d0000 + $af69
    76                          alloc = $1d0000 + $a2eb
    77                          zent = $1d0000 + $9eba
    78                          c_getprefix = $1d0000 + $aa6d
    79                          ret = $1d0000 + $8
    80                          bufx = $1d0000 + $9fe7
    81                          IOB_ERROR = $1bfc99
    82                          F_MARK = $1d0000 + $12
    83                          f_iobuf = $1d0000 + $56
    84                          F_USED = $1d0000 + $0
    85                          F_BUSED = $1d0000 + $a
    86                          core_end = $1d0000 + $b1e4
    87                          f_mark = $1d0000 + $52
    88                          rname = $1d0000 + $70
    89                          PREFIX = $1d0000 + $1a00
    90                          IOC_HOUR = $1bfcaa
    91                          f_used = $1d0000 + $40
    92                          f = $1d0000 + $40
    93                          lookup = $1d0000 + $a1ae
    94                          out24 = $1d0000 + $b0ba
    95                          F_DIRTY = $1d0000 + $6
    96                          F_DEV = $1d0000 + $1
    97                          putname = $1d0000 + $9ed8
    98                          wr_blk2 = $1d0000 + $a000
    99                          FCBT = $1d0000 + $1900
   100                          markgeeof = $1d0000 + $ae9e
   101                          f_stor = $1d0000 + $42
   102                          c_seteof = $1d0000 + $b0ea
   103                          r_dirkey = $1d0000 + $2e
   104                          F_DATABLK = $1d0000 + $1c
   105                          fbuf_idx = $1d0000 + $ac97
   106                          f_idxblk = $1d0000 + $5e
   107                          mapblock = $1d0000 + $acea
   108                          F_NLM = $1d0000 + $4
   109                          zblk2 = $1d0000 + $9f06
   110                          F_NLC = $1d0000 + $5
   111                          DPB = $1d0000 + $1100
   112                          IOC_DOM = $1bfcae
   113                          F_DATAFB = $1d0000 + $1a
   114                          MLIDP = $1d0000 + $1100
   115                          errw = $1d0000 + $4
   116                          fileblock = $1d0000 + $acdc
   117                          wrb = $1d0000 + $9fdb
   118                          w3 = $1d0000 + $aa
   119                          s1 = $1d0000 + $d6
   120                          w2 = $1d0000 + $a8
   121                          s0 = $1d0000 + $d4
   122                          w1 = $1d0000 + $a6
   123                          zblk = $1d0000 + $9efb
   124                          IOB_ADDRESS = $1bfc95
   125                          io_dev = $1d0000 + $18
   126                          w0 = $1d0000 + $a4
   127                          c_getmark = $1d0000 + $b0d0
   128                          nextname = $1d0000 + $a0e9
   129                          c_destroy = $1d0000 + $a67e
   130                          r_isvol = $1d0000 + $2c
   131                          isvolhdr = $1d0000 + $a11c
   132                          w6 = $1d0000 + $b0
   133                          w5 = $1d0000 + $ae
   134                          volinfo = $1d0000 + $a2b9
   135                          f_dirblk = $1d0000 + $4c
   136                          w4 = $1d0000 + $ac
   137                          clrname = $1d0000 + $9ec9
   138                          io_blk = $1d0000 + $1a
   139                          c_setinfo = $1d0000 + $a8bf
   140                          r_block = $1d0000 + $30
   141                          f_key = $1d0000 + $48
   142                          div512 = $1d0000 + $9f23
   143                          dirtyand = $1d0000 + $9f1a
   144                          blkread = $1d0000 + $9fa4
   145                          vb_bm = $1d0000 + $26
   146                          bitmask = $1d0000 + $9e90
   147                          blkset = $1d0000 + $9f79
   148                          newname = $1d0000 + $80
   149                          c_online = $1d0000 + $a944
   150                          F_KEY = $1d0000 + $8
   151                          flushfcb = $1d0000 + $abfa
   152                          loaddata = $1d0000 + $ae51
   153                          getfcb = $1d0000 + $aa95
   154                          blkerr = $1d0000 + $9fb8
   155                          readloop = $1d0000 + $aef0
   156                          parm24 = $1d0000 + $b0a8
   157                          IOB_BLOCK = $1bfc93
   158                          OLD = $1d0000 + $1a88
   159                          wr_blk = $1d0000 + $9ff3
   160                          IOB_READ = $1bfc90
   161                          getptr = $1d0000 + $9e68
   162                          transout = $1d0000 + $aee6
   163                          fullpath = $1d0000 + $a045
   164                          dirtyand_acc = $1d0000 + $abe3
   165                          trycall = $1d0000 + $9e10
   166                          c_setbuf = $1d0000 + $b1b0
   167                          CBL = $1d0000
   168                          f_entno = $1d0000 + $47
   169                          c_newline = $1d0000 + $abec
   170                          freefile = $1d0000 + $a5e0
   171                          ep = $1d0000 + $22
   172                          callno = $1d0000 + $6
   173                          c_open = $1d0000 + $aaf3
   174                          copyent = $1d0000 + $9ea7
   175                          count = $1d0000 + $cc
   176                          c_getinfo = $1d0000 + $a835
   177                          IOC_YEAR = $1bfcaf
   178                          MAGIC = $1d0000 + $d5a7
   179                          c_close = $1d0000 + $b026
   180                          BLK2 = $1d0000 + $1500
   181                          rdb = $1d0000 + $9fd2
   182                          entoff = $1d0000 + $9e76
   183                          freeslot = $1d0000 + $a423
   184                          rd_blk2 = $1d0000 + $9ff8
   185                          mli_done = $1d0000 + $9d7f
   186                          c_geteof = $1d0000 + $b0dd
   187                          savesp = $1d0000 + $0
   188                          mb = $1d0000 + $b6
   189                          mlimagic = $1d0000 + $fe
   190                          f_dirty = $1d0000 + $46
   191                          pos = $1d0000 + $24
   192                          ch = $1d0000 + $ce
   193                          c_setmark = $1d0000 + $b086
   194                          alloc_f = $1d0000 + $b4
   195                          f_bused = $1d0000 + $4a
   196                          F_IOBUF = $1d0000 + $16
   197                          tryvec = $1d0000 + $20
   198                          dirtyor = $1d0000 + $9f11
   199                          name2rname = $1d0000 + $a1a2
   200                          ubuf = $1d0000 + $14
   201                          info = $1d0000 + $90
   202                          rd_blk_nt = $1d0000 + $a010
   203                          IOC_MONTH = $1bfcad
   204                          f_datablk = $1d0000 + $5c
   205                          r_entno = $1d0000 + $32
   206                          F_DIRBLK = $1d0000 + $c
   207                          vb_total = $1d0000 + $28
   208                          freecount = $1d0000 + $a3a8
   209                          rd_blk = $1d0000 + $9fee
   210                          BLK = $1d0000 + $1300
   211                          findvol = $1d0000 + $a16f

; ******** Source: mli816.a
    14                          
    15                          FIDP		= $1200
    16                          FI_LINE		= $1c00			; the command line (up to 70 characters, 0 ended)
    17                          FI_PARM		= $1c50			; the MLI parameter table (32 bytes)
    18                          FI_SAVEPFX	= $1c70			; the prefix, kept while CATALOG changes it (66)
    19                          FI_FULL		= $1cb4			; the full path of the directory being catalogued (66)
    20                          FI_ARG		= $1d00			; the command's argument, counted (66)
    21                          FI_VOLP		= $1d44			; "/VOL", counted (18)
    22                          FI_DIRBLK	= $1e00			; a directory block (512)
    23                          FI_IOBUF	= $17a000		; the open directory's I/O buffer (1024); ON_LINE's buffer
    24                          
    25                          FI_KEYQ_SIZE	= $1bfc00
    26                          FI_KEYQ_WAITING	= $1bfc01
    27                          FI_KEYQ_DEQUEUE	= $1bfc02
    28                          FI_CHAROUT	= $1bfc12
    29                          FI_REGISTER	= $1bfc13
    30                          FI_VIDMODE	= $1bfc20
    31                          
    32                          ; direct page ($1200)
    33                          fisp		= $00			; (3+1) puts: the string
    34                          finum		= $04			; (4) putdec: the number
    35                          fidigs		= $08			; (12) its digits
    36                          fiwidth		= $14
    37                          ficpath		= $16			; (3+1) CATALOG: the path (0: the prefix)
    38                          fierr		= $1a
    39                          fifirst		= $1c
    40                          fient		= $1e			; an entry (bank 0)
    41                          fie		= $20
    42                          fiet		= $22
    43                          fishort		= $24			; 40 column mode: the short catalog
    44                          firef		= $26
    45                          fit0		= $28
    46                          fit1		= $2a
    47                          fit2		= $2c
    48                          fidate		= $2e
    49                          fitime		= $30
    50                          ficmd		= $32
    51                          
    52                          !macro A8 {
    53                          	sep #$20
    54                          	!as
    55                          }
    56                          !macro A16 {
    57                          	rep #$20
    58                          	!al
    59                          }
    60                          !macro AXY16 {
    61                          	rep #$30
    62                          	!al
    63                          	!rl
    64                          }
    65                          !macro MLI .call {			; an MLI call with FI_PARM: carry set and A = the error
    66                          	jsl core_mli
    67                          	!byte .call
    68                          	!24 FI_PARM
    69                          }
    70                          !macro PUTS .s {
    71                          	lda #.s
    72                          	jsr fiputs
    73                          }
    74                          
    75                          	* = MLIBASE & $ffff
    76                          	!al
    77                          	!rl
    78                          
    79  ea00 5c009d1d           	jml core_mli			; +0 the MLI
    80  ea04 5c1aea1c           	jml $1c0000 + fifiler		; +4 the ROM filer
    81  ea08 494d4c5052444f53   	!tx "IMLPRDOS"			; +8
    82  ea10 00ea1c00           	!32 MLIBASE			; +16 where this was assembled for
    83  ea14 0001               	!16 $0100			; +20 version
    84  ea16 5c4eec1c           	jml $1c0000 + ficatalog		; +22 CATALOG
    85                          
    86                          ; ---------------------------------------------------------------- the ROM filer
    87                          
    88                          	!zone fifiler
    89                          fifiler				; JSL here (native mode): the filer's command line, until Q
    90  ea1a 08                 	php
    91  ea1b c230               	rep #$30
    92  ea1d da                 	phx
    93  ea1e 5a                 	phy
    94  ea1f 0b                 	phd
    95  ea20 8b                 	phb
    96  ea21 a90012             	lda #FIDP
    97  ea24 5b                 	tcd
    98  ea25 f40000             	pea $0000
    99  ea28 ab                 	plb
   100  ea29 ab                 	plb
   101  ea2a a928f1203ff0       	+PUTS fibanner
   102  ea30 a93ff1203ff0       .cmd	+PUTS fiprompt
   103  ea36 20daf0             	jsr figetline
   104  ea39 e220               	+A8			; the command: its first letter, then the argument (anything
   105  ea3b a20000             	ldx #0			; after the first space)
   106  ea3e bd001c             -	lda FI_LINE,x
   107  ea41 c920               	cmp #' '
   108  ea43 d003               	bne +
   109  ea45 e8                 	inx
   110  ea46 80f6               	bra -
   111  ea48 c961               +	cmp #'a'
   112  ea4a 9006               	bcc +
   113  ea4c c97b               	cmp #'z'+1
   114  ea4e b002               	bcs +
   115  ea50 e91f               	sbc #$1f
   116  ea52 8532               +	sta ficmd
   117  ea54 6433               	stz ficmd+1
   118  ea56 c900               	cmp #0
   119  ea58 f016               	beq .arg
   120  ea5a bd001c             -	lda FI_LINE,x
   121  ea5d f011               	beq .arg
   122  ea5f c920               	cmp #' '
   123  ea61 f003               	beq +
   124  ea63 e8                 	inx
   125  ea64 80f4               	bra -
   126                          +
   127  ea66 bd001c             -	lda FI_LINE,x
   128  ea69 c920               	cmp #' '
   129  ea6b d003               	bne .arg
   130  ea6d e8                 	inx
   131  ea6e 80f6               	bra -
   132  ea70 a00000             .arg	ldy #0
   133  ea73 bd001c             -	lda FI_LINE,x
   134  ea76 f007               	beq +
   135  ea78 c8                 	iny
   136  ea79 99001d             	sta FI_ARG,y
   137  ea7c e8                 	inx
   138  ea7d 80f4               	bra -
   139                          +
   140  ea7f c00000             -	cpy #0			; (trailing spaces off)
   141  ea82 f00a               	beq +
   142  ea84 b9001d             	lda FI_ARG,y
   143  ea87 c920               	cmp #' '
   144  ea89 d003               	bne +
   145  ea8b 88                 	dey
   146  ea8c 80f1               	bra -
   147  ea8e 98                 +	tya
   148  ea8f 8d001d             	sta FI_ARG
   149  ea92 c220               	+A16
   150  ea94 a532               	lda ficmd
   151  ea96 f098               	beq .cmd
   152  ea98 c94f00             	cmp #'O'
   153  ea9b d006               	bne +
   154  ea9d 20dbea             	jsr fionline
   155  eaa0 4c30ea             	jmp .cmd
   156  eaa3 c95000             +	cmp #'P'
   157  eaa6 d006               	bne +
   158  eaa8 2084eb             	jsr fiprefix
   159  eaab 4c30ea             	jmp .cmd
   160  eaae c94300             +	cmp #'C'
   161  eab1 d006               	bne +
   162  eab3 20f0eb             	jsr ficcmd
   163  eab6 4c30ea             	jmp .cmd
   164  eab9 c93f00             +	cmp #'?'
   165  eabc d009               	bne +
   166  eabe a946f1203ff0       	+PUTS fihelp
   167  eac4 4c30ea             	jmp .cmd
   168  eac7 c95100             +	cmp #'Q'
   169  eaca f009               	beq .quit
   170  eacc a9e3f1203ff0       	+PUTS fiunknown
   171  ead2 4c30ea             	jmp .cmd
   172  ead5 ab                 .quit	plb
   173  ead6 2b                 	pld
   174  ead7 7a                 	ply
   175  ead8 fa                 	plx
   176  ead9 28                 	plp
   177  eada 6b                 	rtl
   178                          
   179                          	!zone fionline
   180                          fionline			; O: the volumes online
   181  eadb a20e01             	ldx #270		; (cleared: the list ends with a 0 byte, and a record for
   182  eade a90000             	lda #0			; device 0 with an error starts with one too)
   183  eae1 9f00a017           -	sta FI_IOBUF,x
   184  eae5 ca                 	dex
   185  eae6 ca                 	dex
   186  eae7 10f8               	bpl -
   187  eae9 e220               	+A8
   188  eaeb a902               	lda #2
   189  eaed 8d501c             	sta FI_PARM
   190  eaf0 9c511c             	stz FI_PARM+1
   191  eaf3 c220               	+A16
   192  eaf5 a900a0             	lda #FI_IOBUF & $ffff
   193  eaf8 8d521c             	sta FI_PARM+2
   194  eafb a91700             	lda #FI_IOBUF >> 16
   195  eafe 8d541c             	sta FI_PARM+4
   196  eb01 22009d1dc5501c00   	+MLI $c5
   197  eb09 9003               	bcc +
   198  eb0b 4c0aec             	jmp fierror
   199  eb0e a20000             +	ldx #0
   200  eb11 a91000             	lda #16
   201  eb14 852a               	sta fit1
   202  eb16 bf00a017           .rec	lda FI_IOBUF,x
   203  eb1a 29ff00             	and #$00ff
   204  eb1d d00a               	bne +
   205  eb1f bf01a017           	lda FI_IOBUF+1,x
   206  eb23 29ff00             	and #$00ff
   207  eb26 d001               	bne +
   208  eb28 60                 	rts
   209  eb29 8628               +	stx fit0
   210  eb2b bf00a017           	lda FI_IOBUF,x
   211  eb2f 4a                 	lsr
   212  eb30 4a                 	lsr
   213  eb31 4a                 	lsr
   214  eb32 4a                 	lsr
   215  eb33 2060f0             	jsr fihexdig
   216  eb36 a92000             	lda #' '
   217  eb39 201cf0             	jsr fiputc
   218  eb3c 201cf0             	jsr fiputc
   219  eb3f a628               	ldx fit0
   220  eb41 bf00a017           	lda FI_IOBUF,x
   221  eb45 290f00             	and #$000f
   222  eb48 f016               	beq .err
   223  eb4a 852c               	sta fit2
   224  eb4c a92f00             	lda #'/'
   225  eb4f 201cf0             	jsr fiputc
   226  eb52 e8                 -	inx
   227  eb53 bf00a017           	lda FI_IOBUF,x
   228  eb57 201cf0             	jsr fiputc
   229  eb5a c62c               	dec fit2
   230  eb5c d0f4               	bne -
   231  eb5e 8015               	bra .nl
   232  eb60 a90bf2203ff0       .err	+PUTS fierrpar
   233  eb66 a628               	ldx fit0
   234  eb68 bf01a017           	lda FI_IOBUF+1,x
   235  eb6c 2057f0             	jsr fihex8
   236  eb6f a92900             	lda #')'
   237  eb72 201cf0             	jsr fiputc
   238  eb75 2029f0             .nl	jsr ficr
   239  eb78 a528               	lda fit0
   240  eb7a 18                 	clc
   241  eb7b 691000             	adc #16
   242  eb7e aa                 	tax
   243  eb7f c62a               	dec fit1
   244  eb81 d093               	bne .rec
   245  eb83 60                 	rts
   246                          
   247                          	!zone fiprefix
   248                          fiprefix			; P [path]: set the prefix, or show it
   249  eb84 ad001d             	lda FI_ARG
   250  eb87 29ff00             	and #$00ff
   251  eb8a d028               	bne .set
   252  eb8c a9b41c             	lda #FI_FULL
   253  eb8f 20c0eb             	jsr figetpfx
   254  eb92 adb41c             	lda FI_FULL
   255  eb95 29ff00             	and #$00ff
   256  eb98 d007               	bne +
   257  eb9a a900f2203ff0       	+PUTS finopfx
   258  eba0 60                 	rts
   259  eba1 8528               +	sta fit0
   260  eba3 a20000             	ldx #0
   261  eba6 bdb51c             -	lda FI_FULL+1,x
   262  eba9 201cf0             	jsr fiputc
   263  ebac e8                 	inx
   264  ebad e428               	cpx fit0
   265  ebaf d0f5               	bne -
   266  ebb1 4c29f0             	jmp ficr
   267  ebb4 a9001d             .set	lda #FI_ARG
   268  ebb7 20d8eb             	jsr fisetpfx
   269  ebba 9003               	bcc +
   270  ebbc 4c0aec             	jmp fierror
   271  ebbf 60                 +	rts
   272                          
   273                          figetpfx			; GET_PREFIX into the buffer at A (bank 0)
   274  ebc0 8d511c             	sta FI_PARM+1
   275  ebc3 9c531c             	stz FI_PARM+3
   276  ebc6 e220               	+A8
   277  ebc8 a901               	lda #1
   278  ebca 8d501c             	sta FI_PARM
   279  ebcd c220               	+A16
   280  ebcf 22009d1dc7501c00   	+MLI $c7
   281  ebd7 60                 	rts
   282                          
   283                          fisetpfx			; SET_PREFIX to the path at A (bank 0): carry set, A = the error
   284  ebd8 8d511c             	sta FI_PARM+1
   285  ebdb 9c531c             	stz FI_PARM+3
   286  ebde e220               	+A8
   287  ebe0 a901               	lda #1
   288  ebe2 8d501c             	sta FI_PARM
   289  ebe5 c220               	+A16
   290  ebe7 22009d1dc6501c00   	+MLI $c6
   291  ebef 60                 	rts
   292                          
   293                          	!zone ficcmd
   294                          ficcmd				; C [path]: catalog
   295  ebf0 6416               	stz ficpath
   296  ebf2 6418               	stz ficpath+2
   297  ebf4 ad001d             	lda FI_ARG
   298  ebf7 29ff00             	and #$00ff
   299  ebfa f005               	beq +
   300  ebfc a9001d             	lda #FI_ARG
   301  ebff 8516               	sta ficpath
   302  ec01 208fec             +	jsr fidocat
   303  ec04 f003               	beq +
   304  ec06 4c0aec             	jmp fierror
   305  ec09 60                 +	rts
   306                          
   307                          	!zone fierror
   308                          fierror				; "Error $xx: the message"
   309  ec0a 29ff00             	and #$00ff
   310  ec0d 8528               	sta fit0
   311  ec0f a914f2203ff0       	+PUTS fierrtxt
   312  ec15 a528               	lda fit0
   313  ec17 2057f0             	jsr fihex8
   314  ec1a a93a00             	lda #':'
   315  ec1d 201cf0             	jsr fiputc
   316  ec20 a92000             	lda #' '
   317  ec23 201cf0             	jsr fiputc
   318  ec26 a20000             	ldx #0
   319  ec29 bf4df31c           .l	lda+3 $1c0000 + fierrtab,x	; (code, message, 0) ..., 0
   320  ec2d 29ff00             	and #$00ff
   321  ec30 f011               	beq .found			; (the end: "error")
   322  ec32 c528               	cmp fit0
   323  ec34 f00d               	beq .found
   324  ec36 e8                 -	inx
   325  ec37 bf4df31c           	lda+3 $1c0000 + fierrtab,x
   326  ec3b 29ff00             	and #$00ff
   327  ec3e d0f6               	bne -
   328  ec40 e8                 	inx
   329  ec41 80e6               	bra .l
   330  ec43 8a                 .found	txa
   331  ec44 18                 	clc
   332  ec45 694ef3             	adc #fierrtab+1
   333  ec48 203ff0             	jsr fiputs
   334  ec4b 4c29f0             	jmp ficr
   335                          
   336                          ; ---------------------------------------------------------------- CATALOG
   337                          
   338                          	!zone ficatalog
   339                          ficatalog			; the CATALOG vector: A (16 bits) = the pathname's low 16 bits, X its
   340  ec4e 08                 	php			; bank (0 and 0: the prefix). Returns like the MLI (A = the error,
   341  ec4f 08                 	php			; carry and Z), X, Y, D, DB and the widths kept
   342  ec50 c230               	rep #$30
   343  ec52 da                 	phx
   344  ec53 5a                 	phy
   345  ec54 0b                 	phd
   346  ec55 8b                 	phb
   347  ec56 a8                 	tay
   348  ec57 a90012             	lda #FIDP
   349  ec5a 5b                 	tcd
   350  ec5b f40000             	pea $0000
   351  ec5e ab                 	plb
   352  ec5f ab                 	plb
   353  ec60 8416               	sty ficpath
   354  ec62 8a                 	txa
   355  ec63 29ff00             	and #$00ff
   356  ec66 8518               	sta ficpath+2
   357  ec68 208fec             	jsr fidocat
   358  ec6b 29ff00             	and #$00ff
   359  ec6e 851a               	sta fierr
   360  ec70 e220               	+A8			; 1,s DB  2,s D  4,s Y  6,s X  8,s P  9,s P
   361  ec72 a309               	lda 9,s
   362  ec74 297c               	and #$7c
   363  ec76 a61a               	ldx fierr
   364  ec78 d004               	bne +
   365  ec7a 0902               	ora #$02
   366  ec7c 8002               	bra ++
   367  ec7e 0901               +	ora #$01
   368  ec80 8309               ++	sta 9,s
   369  ec82 c220               	+A16
   370  ec84 ab                 	plb
   371  ec85 2b                 	pld
   372  ec86 7a                 	ply
   373  ec87 fa                 	plx
   374  ec88 28                 	plp
   375  ec89 af1a1200           	lda+3 FIDP+fierr	; (as wide as A is)
   376  ec8d 28                 	plp
   377  ec8e 6b                 	rtl
   378                          
   379                          ; fidocat: catalog the directory ficpath (0: the prefix): A = the error (Z set if none). The
   380                          ; format is filer.c's catalog() (docs/mli.md); 40 column mode prints the short form
   381                          	!zone fidocat
   382                          fidocat
   383  ec8f 6424               	stz fishort
   384  ec91 af20fc1b           	lda FI_VIDMODE
   385  ec95 29ff00             	and #$00ff
   386  ec98 c90800             	cmp #$0008
   387  ec9b d002               	bne +
   388  ec9d e624               	inc fishort
   389  ec9f a9701c             +	lda #FI_SAVEPFX
   390  eca2 20c0eb             	jsr figetpfx
   391  eca5 a516               	lda ficpath
   392  eca7 0518               	ora ficpath+2
   393  eca9 d019               	bne .path
   394  ecab a24000             	ldx #64			; the prefix
   395  ecae bd701c             -	lda FI_SAVEPFX,x
   396  ecb1 9db41c             	sta FI_FULL,x
   397  ecb4 ca                 	dex
   398  ecb5 ca                 	dex
   399  ecb6 10f6               	bpl -
   400  ecb8 adb41c             	lda FI_FULL
   401  ecbb 29ff00             	and #$00ff
   402  ecbe d02e               	bne .go
   403  ecc0 a94000             	lda #$40		; (no prefix)
   404  ecc3 60                 	rts
   405  ecc4 a516               .path	lda ficpath		; the full path: set the prefix to it, read it back, and put
   406  ecc6 8d511c             	sta FI_PARM+1		; the old one back
   407  ecc9 a518               	lda ficpath+2
   408  eccb 8d531c             	sta FI_PARM+3
   409  ecce e220               	+A8
   410  ecd0 a901               	lda #1
   411  ecd2 8d501c             	sta FI_PARM
   412  ecd5 c220               	+A16
   413  ecd7 22009d1dc6501c00   	+MLI $c6
   414  ecdf 9001               	bcc +
   415  ece1 60                 	rts
   416  ece2 a9b41c             +	lda #FI_FULL
   417  ece5 20c0eb             	jsr figetpfx
   418  ece8 a9701c             	lda #FI_SAVEPFX
   419  eceb 20d8eb             	jsr fisetpfx
   420  ecee adb41c             .go	lda FI_FULL		; the path, without its final /
   421  ecf1 29ff00             	and #$00ff
   422  ecf4 3a                 	dec
   423  ecf5 8528               	sta fit0
   424  ecf7 a20000             	ldx #0
   425  ecfa e428               -	cpx fit0
   426  ecfc f009               	beq +
   427  ecfe bdb51c             	lda FI_FULL+1,x
   428  ed01 201cf0             	jsr fiputc
   429  ed04 e8                 	inx
   430  ed05 80f3               	bra -
   431  ed07 2029f0             +	jsr ficr
   432  ed0a 2029f0             	jsr ficr
   433  ed0d a91cf2             	lda #fihdr80
   434  ed10 a624               	ldx fishort
   435  ed12 f003               	beq +
   436  ed14 a96ef2             	lda #fihdr40
   437  ed17 203ff0             +	jsr fiputs
   438  ed1a 2029f0             	jsr ficr
   439  ed1d a9b41c             	lda #FI_FULL		; OPEN
   440  ed20 8d511c             	sta FI_PARM+1
   441  ed23 9c531c             	stz FI_PARM+3
   442  ed26 a900a0             	lda #FI_IOBUF & $ffff
   443  ed29 8d541c             	sta FI_PARM+4
   444  ed2c a91700             	lda #FI_IOBUF >> 16
   445  ed2f 8d561c             	sta FI_PARM+6
   446  ed32 e220               	+A8
   447  ed34 a903               	lda #3
   448  ed36 8d501c             	sta FI_PARM
   449  ed39 c220               	+A16
   450  ed3b 22009d1dc8501c00   	+MLI $c8
   451  ed43 9001               	bcc +
   452  ed45 60                 	rts
   453  ed46 ad571c             +	lda FI_PARM+7
   454  ed49 29ff00             	and #$00ff
   455  ed4c 8526               	sta firef
   456  ed4e a90100             	lda #1
   457  ed51 851c               	sta fifirst
   458  ed53 a9001e             .rd	lda #FI_DIRBLK		; READ a block
   459  ed56 8d521c             	sta FI_PARM+2
   460  ed59 9c541c             	stz FI_PARM+4
   461  ed5c a90002             	lda #512
   462  ed5f 8d551c             	sta FI_PARM+5
   463  ed62 e220               	+A8
   464  ed64 a904               	lda #4
   465  ed66 8d501c             	sta FI_PARM
   466  ed69 a526               	lda firef
   467  ed6b 8d511c             	sta FI_PARM+1
   468  ed6e c220               	+A16
   469  ed70 22009d1dca501c00   	+MLI $ca
   470  ed78 b03c               	bcs .end
   471  ed7a ad571c             	lda FI_PARM+7
   472  ed7d c90002             	cmp #512
   473  ed80 d034               	bne .end
   474  ed82 a90100             	lda #1
   475  ed85 8520               	sta fie
   476  ed87 a9041e             	lda #FI_DIRBLK+4
   477  ed8a 851e               	sta fient
   478  ed8c a51c               	lda fifirst
   479  ed8e f007               	beq .e
   480  ed90 e620               	inc fie
   481  ed92 a92b1e             	lda #FI_DIRBLK+4+39
   482  ed95 851e               	sta fient
   483  ed97 b21e               .e	lda (fient)
   484  ed99 29f000             	and #$00f0
   485  ed9c f003               	beq +
   486  ed9e 2069ee             	jsr ficatent
   487  eda1 a51e               +	lda fient
   488  eda3 18                 	clc
   489  eda4 692700             	adc #39
   490  eda7 851e               	sta fient
   491  eda9 e620               	inc fie
   492  edab a520               	lda fie
   493  edad c90e00             	cmp #14
   494  edb0 d0e5               	bne .e
   495  edb2 641c               	stz fifirst
   496  edb4 809d               	bra .rd
   497  edb6 e220               .end	+A8			; CLOSE
   498  edb8 a901               	lda #1
   499  edba 8d501c             	sta FI_PARM
   500  edbd a526               	lda firef
   501  edbf 8d511c             	sta FI_PARM+1
   502  edc2 c220               	+A16
   503  edc4 22009d1dcc501c00   	+MLI $cc
   504  edcc e220               	+A8			; the volume: "/" and the first name of the path
   505  edce a20100             	ldx #1
   506  edd1 bdb41c             -	lda FI_FULL,x
   507  edd4 9d441d             	sta FI_VOLP,x
   508  edd7 e8                 	inx
   509  edd8 e01100             	cpx #17
   510  eddb f007               	beq +
   511  eddd bdb41c             	lda FI_FULL,x
   512  ede0 c92f               	cmp #'/'
   513  ede2 d0ed               	bne -
   514  ede4 ca                 +	dex
   515  ede5 8a                 	txa
   516  ede6 8d441d             	sta FI_VOLP
   517  ede9 c220               	+A16
   518  edeb a9441d             	lda #FI_VOLP		; GET_FILE_INFO
   519  edee 8d511c             	sta FI_PARM+1
   520  edf1 9c531c             	stz FI_PARM+3
   521  edf4 e220               	+A8
   522  edf6 a90a               	lda #$0a
   523  edf8 8d501c             	sta FI_PARM
   524  edfb c220               	+A16
   525  edfd 22009d1dc4501c00   	+MLI $c4
   526  ee05 9001               	bcc +
   527  ee07 60                 	rts
   528  ee08 2029f0             +	jsr ficr
   529  ee0b a524               	lda fishort
   530  ee0d d01d               	bne .short
   531  ee0f a995f2203ff0       	+PUTS fifree80
   532  ee15 204eee             	jsr .free
   533  ee18 a9a2f2203ff0       	+PUTS fiused80
   534  ee1e 2057ee             	jsr .used
   535  ee21 a9b4f2203ff0       	+PUTS fitotal80
   536  ee27 205cee             	jsr .total
   537  ee2a 801b               	bra .done
   538  ee2c a9c7f2203ff0       .short	+PUTS fifree40
   539  ee32 204eee             	jsr .free
   540  ee35 a9cdf2203ff0       	+PUTS fiused40
   541  ee3b 2057ee             	jsr .used
   542  ee3e a9d4f2203ff0       	+PUTS fitotal40
   543  ee44 205cee             	jsr .total
   544  ee47 2029f0             .done	jsr ficr
   545  ee4a a90000             	lda #0
   546  ee4d 60                 	rts
   547  ee4e ad561c             .free	lda FI_PARM+6		; total - used
   548  ee51 38                 	sec
   549  ee52 ed591c             	sbc FI_PARM+9
   550  ee55 8008               	bra .n5
   551  ee57 ad591c             .used	lda FI_PARM+9
   552  ee5a 8003               	bra .n5
   553  ee5c ad561c             .total	lda FI_PARM+6
   554  ee5f 8504               .n5	sta finum
   555  ee61 6406               	stz finum+2
   556  ee63 a90500             	lda #5
   557  ee66 4c90f0             	jmp fiputdec
   558                          
   559                          	!zone ficatent
   560                          ficatent			; one entry (at fient): "%c%-15s %-4s%6u  %-15s  %-15s %8u" and
   561  ee69 a01e00             	ldy #$1e		; R= / A=, or the short form "%c%-15s %-4s%6u %-9s"
   562  ee6c b11e               	lda (fient),y
   563  ee6e 290200             	and #$0002
   564  ee71 f003               	beq +
   565  ee73 a9f6ff             	lda #' '-'*'
   566  ee76 18                 +	clc
   567  ee77 692a00             	adc #'*'
   568  ee7a 201cf0             	jsr fiputc
   569  ee7d b21e               	lda (fient)		; the name
   570  ee7f 290f00             	and #$000f
   571  ee82 8528               	sta fit0
   572  ee84 a00100             	ldy #1
   573  ee87 b11e               -	lda (fient),y
   574  ee89 201cf0             	jsr fiputc
   575  ee8c c428               	cpy fit0
   576  ee8e c8                 	iny
   577  ee8f 90f6               	bcc -
   578  ee91 a91000             	lda #16
   579  ee94 38                 	sec
   580  ee95 e528               	sbc fit0
   581  ee97 aa                 	tax
   582  ee98 202ef0             	jsr fispaces
   583  ee9b a01000             	ldy #$10		; the type
   584  ee9e b11e               	lda (fient),y
   585  eea0 29ff00             	and #$00ff
   586  eea3 8522               	sta fiet
   587  eea5 203fef             	jsr fitypename
   588  eea8 a92000             	lda #' '
   589  eeab 201cf0             	jsr fiputc
   590  eeae a01300             	ldy #$13		; blocks
   591  eeb1 b11e               	lda (fient),y
   592  eeb3 8504               	sta finum
   593  eeb5 6406               	stz finum+2
   594  eeb7 a90600             	lda #6
   595  eeba 2090f0             	jsr fiputdec
   596  eebd a524               	lda fishort
   597  eebf f00f               	beq +
   598  eec1 a92000             	lda #' '
   599  eec4 201cf0             	jsr fiputc
   600  eec7 a02100             	ldy #$21
   601  eeca 2073ef             	jsr fidatetext
   602  eecd 4c29f0             	jmp ficr
   603  eed0 a20200             +	ldx #2
   604  eed3 202ef0             	jsr fispaces
   605  eed6 a02100             	ldy #$21		; modified
   606  eed9 2073ef             	jsr fidatetext
   607  eedc a20200             	ldx #2
   608  eedf 202ef0             	jsr fispaces
   609  eee2 a01800             	ldy #$18		; created
   610  eee5 2073ef             	jsr fidatetext
   611  eee8 a92000             	lda #' '
   612  eeeb 201cf0             	jsr fiputc
   613  eeee a01500             	ldy #$15		; the end of file
   614  eef1 b11e               	lda (fient),y
   615  eef3 8504               	sta finum
   616  eef5 c8                 	iny
   617  eef6 c8                 	iny
   618  eef7 b11e               	lda (fient),y
   619  eef9 29ff00             	and #$00ff
   620  eefc 8506               	sta finum+2
   621  eefe a90800             	lda #8
   622  ef01 2090f0             	jsr fiputdec
   623  ef04 a01f00             	ldy #$1f
   624  ef07 b11e               	lda (fient),y
   625  ef09 8528               	sta fit0
   626  ef0b a522               	lda fiet
   627  ef0d c90400             	cmp #$04
   628  ef10 d014               	bne +
   629  ef12 a9dcf2203ff0       	+PUTS fircol
   630  ef18 a528               	lda fit0
   631  ef1a 8504               	sta finum
   632  ef1c 6406               	stz finum+2
   633  ef1e a90500             	lda #5
   634  ef21 2090f0             	jsr fiputdec
   635  ef24 8016               	bra .nl
   636  ef26 c90600             +	cmp #$06
   637  ef29 d011               	bne .nl
   638  ef2b a9e1f2203ff0       	+PUTS fiacol
   639  ef31 a528               	lda fit0
   640  ef33 eb                 	xba
   641  ef34 2057f0             	jsr fihex8
   642  ef37 a528               	lda fit0
   643  ef39 2057f0             	jsr fihex8
   644  ef3c 4c29f0             .nl	jmp ficr
   645                          
   646                          	!zone fitypename
   647                          fitypename			; the type fiet: its 3 letter name, or $hh
   648  ef3f a20000             	ldx #0
   649  ef42 bf15f31c           .l	lda+3 $1c0000 + fitypes,x
   650  ef46 29ff00             	and #$00ff
   651  ef49 c522               	cmp fiet
   652  ef4b f014               	beq .found
   653  ef4d e8                 	inx
   654  ef4e e8                 	inx
   655  ef4f e8                 	inx
   656  ef50 e8                 	inx
   657  ef51 e03800             	cpx #14*4
   658  ef54 d0ec               	bne .l
   659  ef56 a92400             	lda #'$'
   660  ef59 201cf0             	jsr fiputc
   661  ef5c a522               	lda fiet
   662  ef5e 4c57f0             	jmp fihex8
   663  ef61 a90300             .found	lda #3
   664  ef64 852a               	sta fit1
   665  ef66 e8                 -	inx
   666  ef67 bf15f31c           	lda+3 $1c0000 + fitypes,x
   667  ef6b 201cf0             	jsr fiputc
   668  ef6e c62a               	dec fit1
   669  ef70 d0f4               	bne -
   670  ef72 60                 	rts
   671                          
   672                          	!zone fidatetext
   673                          fidatetext			; the date and time at fient+Y: "DD-MON-YY HH:MM" or "<NO DATE>"
   674  ef73 b11e               	lda (fient),y		; padded to 15 (the short form: the date only, 9)
   675  ef75 852e               	sta fidate
   676  ef77 c8                 	iny
   677  ef78 c8                 	iny
   678  ef79 b11e               	lda (fient),y
   679  ef7b 8530               	sta fitime
   680  ef7d a52e               	lda fidate
   681  ef7f d003               	bne +
   682  ef81 4c0bf0             .none0	jmp .none
   683  ef84 4a                 +	lsr
   684  ef85 4a                 	lsr
   685  ef86 4a                 	lsr
   686  ef87 4a                 	lsr
   687  ef88 4a                 	lsr
   688  ef89 290f00             	and #$000f
   689  ef8c f0f3               	beq .none0
   690  ef8e c90d00             	cmp #13
   691  ef91 b0ee               	bcs .none0
   692  ef93 852a               	sta fit1		; month
   693  ef95 a52e               	lda fidate
   694  ef97 291f00             	and #$001f
   695  ef9a 2071f0             	jsr fidec2
   696  ef9d a92d00             	lda #'-'
   697  efa0 201cf0             	jsr fiputc
   698  efa3 a52a               	lda fit1		; the month's name
   699  efa5 3a                 	dec
   700  efa6 852c               	sta fit2
   701  efa8 0a                 	asl
   702  efa9 652c               	adc fit2
   703  efab aa                 	tax
   704  efac a90300             	lda #3
   705  efaf 852c               	sta fit2
   706  efb1 bff1f21c           -	lda+3 $1c0000 + fimonths,x
   707  efb5 201cf0             	jsr fiputc
   708  efb8 e8                 	inx
   709  efb9 c62c               	dec fit2
   710  efbb d0f4               	bne -
   711  efbd a92d00             	lda #'-'
   712  efc0 201cf0             	jsr fiputc
   713  efc3 a52e               	lda fidate
   714  efc5 eb                 	xba
   715  efc6 4a                 	lsr
   716  efc7 297f00             	and #$007f
   717  efca c96400             	cmp #100
   718  efcd 9003               	bcc +
   719  efcf e96400             	sbc #100
   720  efd2 2071f0             +	jsr fidec2
   721  efd5 a524               	lda fishort
   722  efd7 f001               	beq +
   723  efd9 60                 	rts
   724  efda a92000             +	lda #' '
   725  efdd 201cf0             	jsr fiputc
   726  efe0 a530               	lda fitime
   727  efe2 eb                 	xba
   728  efe3 29ff00             	and #$00ff
   729  efe6 c91800             -	cmp #24
   730  efe9 9005               	bcc +
   731  efeb e91800             	sbc #24
   732  efee 80f6               	bra -
   733  eff0 2071f0             +	jsr fidec2
   734  eff3 a93a00             	lda #':'
   735  eff6 201cf0             	jsr fiputc
   736  eff9 a530               	lda fitime
   737  effb 29ff00             	and #$00ff
   738  effe c93c00             -	cmp #60
   739  f001 9005               	bcc +
   740  f003 e93c00             	sbc #60
   741  f006 80f6               	bra -
   742  f008 4c71f0             +	jmp fidec2
   743  f00b a9e7f2203ff0       .none	+PUTS finodate
   744  f011 a524               	lda fishort
   745  f013 d006               	bne +
   746  f015 a20600             	ldx #6
   747  f018 4c2ef0             	jmp fispaces
   748  f01b 60                 +	rts
   749                          
   750                          ; ---------------------------------------------------------------- output
   751                          
   752                          	!zone fiputc
   753                          fiputc				; print A's low byte (A 8 or 16 bits)
   754  f01c 08                 	php
   755  f01d e220               	+A8
   756  f01f 8f12fc1b           	sta FI_CHAROUT
   757  f023 8f13fc1b           	sta FI_REGISTER
   758  f027 28                 	plp
   759  f028 60                 	rts
   760                          	!al
   761                          
   762  f029 a90d00             ficr	lda #$0d
   763  f02c 80ee               	bra fiputc
   764                          
   765                          fispaces			; X spaces (none if X is 0 or negative)
   766  f02e e00000             	cpx #0
   767  f031 f00b               	beq +
   768  f033 3009               	bmi +
   769  f035 a92000             	lda #' '
   770  f038 201cf0             	jsr fiputc
   771  f03b ca                 	dex
   772  f03c 80f0               	bra fispaces
   773  f03e 60                 +	rts
   774                          
   775                          fiputs				; print the string at A (bank $1C, 0 ended)
   776  f03f 8500               	sta fisp
   777  f041 a91c00             	lda #$001c
   778  f044 8502               	sta fisp+2
   779  f046 a00000             	ldy #0
   780  f049 b700               -	lda [fisp],y
   781  f04b 29ff00             	and #$00ff
   782  f04e f006               	beq +
   783  f050 201cf0             	jsr fiputc
   784  f053 c8                 	iny
   785  f054 80f3               	bra -
   786  f056 60                 +	rts
   787                          
   788                          fihex8				; A's low byte in hex
   789  f057 48                 	pha
   790  f058 4a                 	lsr
   791  f059 4a                 	lsr
   792  f05a 4a                 	lsr
   793  f05b 4a                 	lsr
   794  f05c 2060f0             	jsr fihexdig
   795  f05f 68                 	pla
   796                          fihexdig			; the hex digit for A's low 4 bits
   797  f060 290f00             	and #$000f
   798  f063 c90a00             	cmp #10
   799  f066 9003               	bcc +
   800  f068 690600             	adc #6
   801  f06b 693000             +	adc #'0'
   802  f06e 4c1cf0             	jmp fiputc
   803                          
   804                          fidec2				; A (0-99) as two digits
   805  f071 a20000             	ldx #0
   806  f074 c90a00             -	cmp #10
   807  f077 9006               	bcc +
   808  f079 e90a00             	sbc #10
   809  f07c e8                 	inx
   810  f07d 80f5               	bra -
   811  f07f 48                 +	pha
   812  f080 8a                 	txa
   813  f081 18                 	clc
   814  f082 693000             	adc #'0'
   815  f085 201cf0             	jsr fiputc
   816  f088 68                 	pla
   817  f089 18                 	clc
   818  f08a 693000             	adc #'0'
   819  f08d 4c1cf0             	jmp fiputc
   820                          
   821                          	!zone fiputdec
   822                          fiputdec			; finum (32 bits) in decimal, right aligned to A characters
   823  f090 8514               	sta fiwidth
   824  f092 a20000             	ldx #0
   825  f095 20c1f0             -	jsr fidiv10
   826  f098 9508               	sta fidigs,x
   827  f09a e8                 	inx
   828  f09b a504               	lda finum
   829  f09d 0506               	ora finum+2
   830  f09f d0f4               	bne -
   831  f0a1 862c               	stx fit2
   832  f0a3 a514               	lda fiwidth
   833  f0a5 38                 	sec
   834  f0a6 e52c               	sbc fit2
   835  f0a8 aa                 	tax
   836  f0a9 202ef0             	jsr fispaces
   837  f0ac a62c               	ldx fit2
   838  f0ae ca                 -	dex
   839  f0af b508               	lda fidigs,x
   840  f0b1 29ff00             	and #$00ff
   841  f0b4 18                 	clc
   842  f0b5 693000             	adc #'0'
   843  f0b8 201cf0             	jsr fiputc
   844  f0bb e00000             	cpx #0
   845  f0be d0ee               	bne -
   846  f0c0 60                 	rts
   847                          
   848                          fidiv10				; finum /= 10, A = the remainder
   849  f0c1 a90000             	lda #0
   850  f0c4 a02000             	ldy #32
   851  f0c7 0604               -	asl finum
   852  f0c9 2606               	rol finum+2
   853  f0cb 2a                 	rol
   854  f0cc c90a00             	cmp #10
   855  f0cf 9005               	bcc +
   856  f0d1 e90a00             	sbc #10
   857  f0d4 e604               	inc finum
   858  f0d6 88                 +	dey
   859  f0d7 d0ee               	bne -
   860  f0d9 60                 	rts
   861                          
   862                          ; ---------------------------------------------------------------- input
   863                          
   864                          	!zone figetline
   865                          figetline			; a line into FI_LINE (0 ended), echoed; Return ends it
   866  f0da a20000             	ldx #0
   867  f0dd e220               .l	+A8
   868  f0df af00fc1b           	lda FI_KEYQ_SIZE
   869  f0e3 f0f8               	beq .l
   870  f0e5 af01fc1b           	lda FI_KEYQ_WAITING
   871  f0e9 8f02fc1b           	sta FI_KEYQ_DEQUEUE
   872  f0ed c90d               	cmp #$0d
   873  f0ef f02d               	beq .cr
   874  f0f1 c908               	cmp #$08
   875  f0f3 f012               	beq .bs
   876  f0f5 c920               	cmp #$20
   877  f0f7 90e4               	bcc .l
   878  f0f9 e04600             	cpx #70
   879  f0fc b0df               	bcs .l
   880  f0fe 9d001c             	sta FI_LINE,x
   881  f101 201cf0             	jsr fiputc
   882  f104 e8                 	inx
   883  f105 80d6               	bra .l
   884  f107 e00000             .bs	cpx #0
   885  f10a f0d1               	beq .l
   886  f10c a908               	lda #$08
   887  f10e 201cf0             	jsr fiputc
   888  f111 a920               	lda #' '
   889  f113 201cf0             	jsr fiputc
   890  f116 a908               	lda #$08
   891  f118 201cf0             	jsr fiputc
   892  f11b ca                 	dex
   893  f11c 80bf               	bra .l
   894  f11e a900               .cr	lda #0
   895  f120 9d001c             	sta FI_LINE,x
   896  f123 c220               	+A16
   897  f125 4c29f0             	jmp ficr
   898                          
   899                          ; ---------------------------------------------------------------- text
   900                          
   901  f128 494d4c2046696c65...fibanner	!tx "IML Filer, ? for help", $0d, 0
   902  f13f 46494c45523e00     fiprompt	!tx "FILER>", 0
   903  f146 4f20202020202020...fihelp		!tx "O         The volumes online", $0d
   904  f163 50205b706174685d...		!tx "P [path]  Set the prefix (P: show it)", $0d
   905  f189 43205b706174685d...		!tx "C [path]  Catalog (the prefix if none)", $0d
   906  f1b0 5120202020202020...		!tx "Q         Quit the filer", $0d
   907  f1c9 3f20202020202020...		!tx "?         These commands", $0d, 0
   908  f1e3 556e6b6e6f776e20...fiunknown	!tx "Unknown command, ? for help", $0d, 0
   909  f200 4e6f207072656669...finopfx		!tx "No prefix", $0d, 0
   910  f20b 286572726f722024...fierrpar	!tx "(error $", 0
   911  f214 4572726f72202400   fierrtxt	!tx "Error $", 0
   912  f21c 204e414d45202020...fihdr80		!tx " NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE", $0d, 0
   913  f26e 204e414d45202020...fihdr40		!tx " NAME            TYPE BLOCKS MODIFIED", $0d, 0
   914  f295 424c4f434b532046...fifree80	!tx "BLOCKS FREE:", 0
   915  f2a2 2020202020424c4f...fiused80	!tx "     BLOCKS USED:", 0
   916  f2b4 2020202020544f54...fitotal80	!tx "     TOTAL BLOCKS:", 0
   917  f2c7 465245453a00       fifree40	!tx "FREE:", 0
   918  f2cd 20555345443a00     fiused40	!tx " USED:", 0
   919  f2d4 20544f54414c3a00   fitotal40	!tx " TOTAL:", 0
   920  f2dc 2020523d00         fircol		!tx "  R=", 0
   921  f2e1 2020413d2400       fiacol		!tx "  A=$", 0
   922  f2e7 3c4e4f2044415445...finodate	!tx "<NO DATE>", 0
   923  f2f1 4a414e4645424d41...fimonths	!tx "JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC"
   924  f315 04                 fitypes		!byte $04
   925  f316 545854             		!tx "TXT"
   926  f319 06                 		!byte $06
   927  f31a 42494e             		!tx "BIN"
   928  f31d 0f                 		!byte $0f
   929  f31e 444952             		!tx "DIR"
   930  f321 19                 		!byte $19
   931  f322 414442             		!tx "ADB"
   932  f325 1a                 		!byte $1a
   933  f326 415750             		!tx "AWP"
   934  f329 1b                 		!byte $1b
   935  f32a 415350             		!tx "ASP"
   936  f32d ef                 		!byte $ef
   937  f32e 504153             		!tx "PAS"
   938  f331 f0                 		!byte $f0
   939  f332 434d44             		!tx "CMD"
   940  f335 fa                 		!byte $fa
   941  f336 494e54             		!tx "INT"
   942  f339 fb                 		!byte $fb
   943  f33a 495652             		!tx "IVR"
   944  f33d fc                 		!byte $fc
   945  f33e 424153             		!tx "BAS"
   946  f341 fd                 		!byte $fd
   947  f342 564152             		!tx "VAR"
   948  f345 fe                 		!byte $fe
   949  f346 52454c             		!tx "REL"
   950  f349 ff                 		!byte $ff
   951  f34a 535953             		!tx "SYS"
   952  f34d 27                 fierrtab	!byte $27
   953  f34e 492f4f206572726f...		!tx "I/O error", 0
   954  f358 28                 		!byte $28
   955  f359 6e6f206465766963...		!tx "no device", 0
   956  f363 2b                 		!byte $2b
   957  f364 7772697465207072...		!tx "write protected", 0
   958  f374 40                 		!byte $40
   959  f375 696e76616c696420...		!tx "invalid pathname", 0
   960  f386 42                 		!byte $42
   961  f387 746f6f206d616e79...		!tx "too many files open", 0
   962  f39b 43                 		!byte $43
   963  f39c 696e76616c696420...		!tx "invalid reference number", 0
   964  f3b5 44                 		!byte $44
   965  f3b6 70617468206e6f74...		!tx "path not found", 0
   966  f3c5 45                 		!byte $45
   967  f3c6 766f6c756d65206e...		!tx "volume not found", 0
   968  f3d7 46                 		!byte $46
   969  f3d8 66696c65206e6f74...		!tx "file not found", 0
   970  f3e7 47                 		!byte $47
   971  f3e8 6475706c69636174...		!tx "duplicate file name", 0
   972  f3fc 48                 		!byte $48
   973  f3fd 6469736b2066756c...		!tx "disk full", 0
   974  f407 49                 		!byte $49
   975  f408 766f6c756d652064...		!tx "volume directory full", 0
   976  f41e 4b                 		!byte $4b
   977  f41f 756e737570706f72...		!tx "unsupported storage type", 0
   978  f438 4c                 		!byte $4c
   979  f439 656e64206f662066...		!tx "end of file", 0
   980  f445 4d                 		!byte $4d
   981  f446 706f736974696f6e...		!tx "position out of range", 0
   982  f45c 4e                 		!byte $4e
   983  f45d 6163636573732065...		!tx "access error", 0
   984  f46a 50                 		!byte $50
   985  f46b 66696c6520697320...		!tx "file is open", 0
   986  f478 52                 		!byte $52
   987  f479 6e6f742061205072...		!tx "not a ProDOS volume", 0
   988  f48d 00                 		!byte 0
   989  f48e 6572726f7200       		!tx "error", 0
   990                          fiend
