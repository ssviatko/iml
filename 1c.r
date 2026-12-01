
; ******** Source: 1c.a
     1                          	!to "1c.o",plain
     2                          	!cpu 65816
     3                          
     4                          	*= $0000
     5                          
     6                          IO_KEYQ_SIZE = $1bfc00
     7                          IO_KEYQ_WAITING = $1bfc01
     8                          IO_KEYQ_DEQUEUE = $1bfc02
     9                          IO_KEYQ_CLEAR = $1bfc03
    10                          
    11                          IO_CON_CLS = $1bfc10
    12                          IO_CON_COLOR = $1bfc11
    13                          IO_CON_CHAROUT = $1bfc12
    14                          IO_CON_REGISTER = $1bfc13
    15                          IO_CON_CURSORH = $1bfc14;
    16                          IO_CON_CURSORV = $1bfc15;
    17                          IO_CON_CURSOR = $1bfc16;
    18                          IO_CON_CR = $1bfc17
    19                          
    20                          IO_VIDMODE = $1bfc20
    21                          
    22                          IO_FP_INIT_CONSTANT = $1bfc40
    23                          IO_FP_TO_ASCII = $1bfc41
    24                          IO_FP_MULTIPLY = $1bfc42
    25                          IO_FP_DIVIDE = $1bfc43
    26                          IO_FP_ADD = $1bfc44
    27                          IO_FP_SUBTRACT = $1bfc45
    28                          IO_FP_LN = $1bfc46
    29                          IO_FP_EXP = $1bfc49
    30                          IO_FP_ILOAD = $1bfc47
    31                          IO_FP_ISAVE = $1bfc48
    32                          
    33                          FPCOND = $1bfcbf
    34                          FPASCII = $1bfcc0
    35                          FPASCII_LO16 = $fcc0
    36                          FPINT = $1bfcd8
    37                          FPACCUMULATOR = $1bfce0
    38                          FPARGUMENT = $1bfcf0
    39                          
    40                          promptchar = '*'
    41                          
    42                          l_getline = $1c0000 + getline
    43                          l_prinbuff = $1c0000 + prinbuff
    44                          l_prcdpla = $1c0000 + prcdpla
    45                          l_prcoldpla = $1c0000 + prcoldpla
    46                          l_ucline = $1c0000 + ucline
    47                          
    48                          gosave_s = $06			;G: the monitor's stack pointer
    49                          gosave_a = $08			;G: the registers when the program returned
    50                          gosave_x = $0a
    51                          gosave_y = $0c
    52                          gosave_p = $0e
    53                          asmval = $10			;assembler: operand value (24 bits)
    54                          asmdig = $13			;its number of hex digits
    55                          asmmnem = $14			;mnemonic number
    56                          asmshape = $15			;operand shape (see shapetab)
    57                          asmop = $16			;opcode found
    58                          asmmode = $17			;addressing mode being tried
    59                          asmcand = $18			;(16 bits) where it is in the candidate list
    60                          asmch = $1a			;the mnemonic's 3 letters
    61                          asmval2 = $1d			;MVN/MVP source bank
    62                          asmlen = $1e			;instruction length
    63                          asmcnt = $1f
    64                          asmrel = $20			;(16 bits) branch offset
    65                          asmsave = $22			;(16 bits) saved parseptr
    66                          fpregspec = $28
    67                          fpmask = $29
    68                          scratch2 = $2a
    69                          scratch2_m = $2b
    70                          scratch2_h = $2c
    71                          alarge = $2d
    72                          xlarge = $2e
    73                          scratch1 = $2f
    74                          enterbytes = $30
    75                          enterbytes_m = $31
    76                          enterbytes_h = $32
    77                          rangehigh = $33
    78                          monrange = $35
    79                          monlast = $36
    80                          parseptr = $37
    81                          parseptr_m = $38
    82                          parseptr_h = $39
    83                          mondump = $3a
    84                          mondump_m = $3b
    85                          mondump_h = $3c
    86                          dpla = $3d
    87                          dpla_m = $3e
    88                          dpla_h = $3f
    89                          
    90                          inbuff = $170400
    91                          EDTBL = $17cbe0			;X: the editor's table (docs/editor.md)
    92                          
    93  0000 4c0600             	jmp+2 x1crominit		;$1C0000: power on (from the E4 ROM)
    94  0003 4c8910             	jmp+2 monreenter		;$1C0003: back to the monitor (JML here from BASIC, any mode)
    95                          
    96                          x1crominit
    97  0006 4b                 	phk
    98  0007 ab                 	plb
    99  0008 c210               	rep #$10
   100                          	!rl
   101  000a e220               	sep #$20
   102                          	!as
   103  000c a900               	lda #$00			;power on/reset: the MLI starts over (nothing open, no prefix)
   104  000e 8ffe1100           	sta+3 $0011fe			;(its "set up" mark, see mli816c.a)
   105  0012 8fff1100           	sta+3 $0011ff
   106  0016 20ea10             	jsr mliinstall
   107  0019 a27d16             	ldx #initbanner
   108  001c 863d               	stx dpla
   109  001e a91c               	lda #$1c
   110  0020 853f               	sta dpla_h
   111  0022 2251161c           	jsl l_prcoldpla
   112  0026 a2b216             	ldx #initstring
   113  0029 863d               	stx dpla
   114  002b 2211161c           	jsl l_prcdpla
   115  002f 4c1c04             	jmp+2 monstart
   116                          
   117                          parse_setup
   118  0032 a20004             	ldx #$0400
   119  0035 8637               	stx parseptr
   120  0037 a917               	lda #$17
   121  0039 8539               	sta parseptr_h
   122  003b 60                 	rts
   123                          	
   124                          	!zone parse_getchar
   125                          parse_getchar			;get char from inbuff, assumes 8 bit A, 16 bit X
   126  003c a737               	lda [parseptr]
   127  003e 48                 	pha
   128  003f e637               	inc parseptr
   129  0041 d006               	bne .local2
   130  0043 e638               	inc parseptr_m
   131  0045 d002               	bne .local2
   132  0047 e639               	inc parseptr_h
   133                          .local2
   134  0049 68                 	pla
   135  004a 60                 	rts
   136                          	
   137                          	!zone parse_addr
   138                          parse_addr				;see if user specified an address on line.
   139  004b a900               	lda #$00
   140  004d 48                 	pha
   141  004e 48                 	pha					;make space for working value on the stack
   142  004f 8535               	sta monrange		;clear range flag
   143                          .throwaway
   144  0051 203c00             	jsr+2 parse_getchar
   145  0054 c920               	cmp #' '
   146  0056 f0f9               	beq .throwaway		;throw away leading spaces
   147  0058 20b400             	jsr+2 parse_getnib2	;get first nibble. call 2nd entry point since we already have character
   148  005b 9051               	bcc .no				;didn't even get one hex character, so return false
   149  005d 8301               	sta 1,s				;save it on the stack for now
   150  005f 20b100             	jsr+2 parse_getnib	;get second nibble
   151  0062 9047               	bcc .yes			;if not hex then bail
   152  0064 48                 	pha
   153  0065 a302               	lda 2,s
   154  0067 0a                 	asl
   155  0068 0a                 	asl
   156  0069 0a                 	asl
   157  006a 0a                 	asl
   158  006b 0301               	ora 1,s
   159  006d 8302               	sta 2,s
   160  006f 68                 	pla					;add to stack
   161  0070 20b100             	jsr+2 parse_getnib	;get possible third nibble
   162  0073 9036               	bcc .yes
   163  0075 c230               	rep #$30			;we're dealing with a 16 bit value now
   164                          	!al
   165  0077 290f00             	and #$000f
   166  007a 48                 	pha
   167  007b a303               	lda 3,s
   168  007d 0a                 	asl
   169  007e 0a                 	asl
   170  007f 0a                 	asl
   171  0080 0a                 	asl
   172  0081 0301               	ora 1,s
   173  0083 8303               	sta 3,s
   174  0085 68                 	pla
   175  0086 e220               	sep #$20
   176                          	!as
   177  0088 20b100             	jsr+2 parse_getnib
   178  008b 901e               	bcc .yes
   179  008d c230               	rep #$30
   180                          	!al
   181  008f 290f00             	and #$000f
   182  0092 48                 	pha
   183  0093 a303               	lda 3,s
   184  0095 0a                 	asl
   185  0096 0a                 	asl
   186  0097 0a                 	asl
   187  0098 0a                 	asl
   188  0099 0301               	ora 1,s
   189  009b 8303               	sta 3,s
   190  009d 68                 	pla
   191  009e e220               	sep #$20			;fall thru to yes on 4th nibble
   192                          	!as
   193  00a0 203c00             	jsr parse_getchar	;check to see if next char is a . so we can specify ranges
   194  00a3 c92e               	cmp #'.'
   195  00a5 d004               	bne .yes
   196  00a7 a980               	lda #$80
   197  00a9 8535               	sta monrange
   198                          .yes
   199  00ab 7a                 	ply					;get 16 bit work address off of stack
   200  00ac 38                 	sec					;got address, return
   201  00ad 60                 	rts
   202                          .no
   203  00ae 7a                 	ply					;clear stack
   204  00af 18                 	clc					;no address found, return
   205  00b0 60                 	rts
   206                          parse_getnib
   207  00b1 203c00             	jsr parse_getchar
   208                          parse_getnib2			;enter here after we've thrown away leading spaces
   209  00b4 c920               	cmp #' '
   210  00b6 f021               	beq .outrng			;space = end of value
   211  00b8 c92e               	cmp #'.'
   212  00ba d006               	bne .notrange
   213  00bc a980               	lda #$80
   214  00be 8535               	sta monrange		;this is the start of a range specification
   215  00c0 18                 	clc
   216  00c1 60                 	rts
   217                          .notrange
   218  00c2 c941               	cmp #$41
   219  00c4 900b               	bcc .outrnga
   220  00c6 c947               	cmp #$47
   221  00c8 b007               	bcs .outrnga
   222  00ca 38                 	sec
   223  00cb e907               	sbc #$07			;in range of A-F
   224                          .success
   225  00cd 290f               	and #$0f
   226  00cf 38                 	sec
   227  00d0 60                 	rts
   228                          .outrnga				;test if 0-9
   229  00d1 c930               	cmp #$30
   230  00d3 9004               	bcc .outrng
   231  00d5 c93a               	cmp #$3a
   232  00d7 90f4               	bcc .success		;less than 3a, but >= 30, else fall thru to outrng
   233                          .outrng
   234  00d9 18                 	clc
   235  00da 60                 	rts
   236                          	
   237                          prdumpaddr
   238  00db a53c               	lda mondump_h			;print long address
   239  00dd 20c506             	jsr+2 prhex
   240  00e0 a92f               	lda #'/'
   241  00e2 8f12fc1b           	sta IO_CON_CHAROUT
   242  00e6 8f13fc1b           	sta IO_CON_REGISTER
   243  00ea a63a               	ldx mondump
   244  00ec 20bb06             	jsr+2 prhex16
   245  00ef a92d               	lda #'-'
   246  00f1 8f12fc1b           	sta IO_CON_CHAROUT
   247  00f5 8f13fc1b           	sta IO_CON_REGISTER
   248  00f9 a920               	lda #' '
   249  00fb 8f12fc1b           	sta IO_CON_CHAROUT
   250  00ff 8f13fc1b           	sta IO_CON_REGISTER
   251  0103 60                 	rts
   252                          	
   253                          adjdumpaddr					;add 8 to dump address
   254  0104 c230               	rep #$30
   255                          	!al
   256  0106 a53a               	lda mondump
   257  0108 18                 	clc
   258  0109 690800             	adc #$0008
   259  010c 853a               	sta mondump
   260  010e e220               	sep #$20
   261                          	!as
   262  0110 08                 	php						;save carry state.. did we carry to the bank?
   263  0111 a53c               	lda mondump_h
   264  0113 6900               	adc #$00
   265  0115 853c               	sta mondump_h
   266  0117 28                 	plp
   267  0118 60                 	rts
   268                          
   269                          	!zone fpcmd
   270                          fphelp
   271  0119 a23419             	ldx #fphelpmsg
   272  011c 863d               	stx dpla
   273  011e a91c               	lda #$1c
   274  0120 853f               	sta dpla_h
   275  0122 2211161c           	jsl l_prcdpla
   276  0126 4c3304             	jmp moncmd
   277                          fpcmd
   278  0129 203c00             	jsr parse_getchar
   279  012c c93f               	cmp #'?'
   280  012e f0e9               	beq fphelp
   281  0130 c944               	cmp #'D'
   282  0132 d003               	bne .fpcmd1
   283  0134 4cac02             	jmp fpdisp
   284                          .fpcmd1
   285  0137 c943               	cmp #'C'
   286  0139 d003               	bne .fpcmd2
   287  013b 4c8702             	jmp fploadconst
   288                          .fpcmd2
   289  013e c92a               	cmp #'*'
   290  0140 d003               	bne .fpcmd6
   291  0142 4c1b02             	jmp fpmultiply
   292                          .fpcmd6
   293  0145 c92f               	cmp #'/'
   294  0147 d003               	bne .fpcmd5
   295  0149 4c3602             	jmp fpdivide
   296                          .fpcmd5
   297  014c c92b               	cmp #'+'
   298  014e d003               	bne .fpcmd4
   299  0150 4c5102             	jmp fpadd
   300                          .fpcmd4
   301  0153 c92d               	cmp #'-'
   302  0155 d003               	bne .fpcmd3
   303  0157 4c6c02             	jmp fpsubtract
   304                          .fpcmd3
   305  015a c94e               	cmp #'N'
   306  015c d003               	bne .fpcmdln
   307  015e 4ce501             	jmp fpln
   308                          .fpcmdln
   309  0161 c945               	cmp #'E'
   310  0163 d003               	bne .fpcmdexp
   311  0165 4c0002             	jmp fpexp
   312                          .fpcmdexp
   313  0168 c949               	cmp #'I'
   314  016a f043               	beq fpiload
   315  016c c956               	cmp #'V'
   316  016e f05a               	beq fpisave
   317  0170 4cc703             	jmp monerror			;unrecognized FP command so fall thru to syntax error
   318                          
   319                          fpgetmask					;construct mask from size specifier, carry set if unregognized
   320  0173 203c00             	jsr parse_getchar
   321  0176 c946               	cmp #'F'
   322  0178 d006               	bne .local1
   323  017a a900               	lda #$00
   324  017c 8529               	sta fpmask				;set bits 5/7 of fp mask to 0
   325  017e 8016               	bra .local4
   326                          .local1
   327  0180 c944               	cmp #'D'
   328  0182 d006               	bne .local2
   329  0184 a980               	lda #$80				;bit 7=1, bit 5=0
   330  0186 8529               	sta fpmask
   331  0188 800c               	bra .local4
   332                          .local2
   333  018a c945               	cmp #'E'
   334  018c d006               	bne .local3
   335  018e a920               	lda #$20				;bit 7=0, bit 5=1
   336  0190 8529               	sta fpmask
   337  0192 8002               	bra .local4
   338                          .local3
   339  0194 38                 	sec						;unknown size
   340  0195 60                 	rts
   341                          .local4
   342  0196 18                 	clc
   343  0197 60                 	rts
   344                          	
   345                          fpgetregspec
   346  0198 203c00             	jsr parse_getchar		;set fpregspec to 00 or 40 depending on register specified
   347  019b c941               	cmp #'A'
   348  019d d004               	bne .localgrs1
   349  019f 6428               	stz fpregspec
   350  01a1 8008               	bra .localgrs3
   351                          .localgrs1
   352  01a3 c942               	cmp #'B'
   353  01a5 d006               	bne .localgrs4
   354  01a7 a940               	lda #$40
   355  01a9 8528               	sta fpregspec
   356                          .localgrs3
   357  01ab 18                 	clc
   358  01ac 60                 	rts
   359                          .localgrs4
   360  01ad 38                 	sec
   361  01ae 60                 	rts
   362                          
   363                          fpiload
   364  01af 207301             	jsr fpgetmask
   365  01b2 9003               	bcc .fpil1
   366  01b4 4cc703             	jmp monerror
   367                          .fpil1
   368  01b7 209801             	jsr fpgetregspec
   369  01ba 9003               	bcc .fpil2
   370  01bc 4cc703             	jmp monerror
   371                          .fpil2
   372  01bf a529               	lda fpmask
   373  01c1 0528               	ora fpregspec
   374  01c3 8f47fc1b           	sta IO_FP_ILOAD
   375  01c7 4c3304             	jmp moncmd
   376                          
   377                          fpisave
   378  01ca 207301             	jsr fpgetmask
   379  01cd 9003               	bcc .fpis1
   380  01cf 4cc703             	jmp monerror
   381                          .fpis1
   382  01d2 209801             	jsr fpgetregspec
   383  01d5 9003               	bcc .fpis2
   384  01d7 4cc703             	jmp monerror
   385                          .fpis2
   386  01da a529               	lda fpmask
   387  01dc 0528               	ora fpregspec
   388  01de 8f48fc1b           	sta IO_FP_ISAVE
   389  01e2 4c3304             	jmp moncmd
   390                          
   391                          fpln
   392  01e5 207301             	jsr fpgetmask
   393  01e8 9003               	bcc .fpln1
   394  01ea 4cc703             	jmp monerror
   395                          .fpln1
   396  01ed 209801             	jsr fpgetregspec
   397  01f0 9003               	bcc .fpln2
   398  01f2 4cc703             	jmp monerror
   399                          .fpln2
   400  01f5 a529               	lda fpmask
   401  01f7 0528               	ora fpregspec
   402  01f9 8f46fc1b           	sta IO_FP_LN
   403  01fd 4c3304             	jmp moncmd
   404                          
   405                          fpexp
   406  0200 207301             	jsr fpgetmask
   407  0203 9003               	bcc .fpexp1
   408  0205 4cc703             	jmp monerror
   409                          .fpexp1
   410  0208 209801             	jsr fpgetregspec
   411  020b 9003               	bcc .fpexp2
   412  020d 4cc703             	jmp monerror
   413                          .fpexp2
   414  0210 a529               	lda fpmask
   415  0212 0528               	ora fpregspec
   416  0214 8f49fc1b           	sta IO_FP_EXP
   417  0218 4c3304             	jmp moncmd
   418                          
   419                          fpmultiply
   420  021b 207301             	jsr fpgetmask
   421  021e 9003               	bcc .fpmultiply1
   422  0220 4cc703             	jmp monerror
   423                          .fpmultiply1
   424  0223 209801             	jsr fpgetregspec
   425  0226 9003               	bcc .fpmultiply2
   426  0228 4cc703             	jmp monerror
   427                          .fpmultiply2
   428  022b a529               	lda fpmask
   429  022d 0528               	ora fpregspec
   430  022f 8f42fc1b           	sta IO_FP_MULTIPLY
   431  0233 4c3304             	jmp moncmd
   432                          	
   433                          fpdivide
   434  0236 207301             	jsr fpgetmask
   435  0239 9003               	bcc .fpdivide1
   436  023b 4cc703             	jmp monerror
   437                          .fpdivide1
   438  023e 209801             	jsr fpgetregspec
   439  0241 9003               	bcc .fpdivide2
   440  0243 4cc703             	jmp monerror
   441                          .fpdivide2
   442  0246 a529               	lda fpmask
   443  0248 0528               	ora fpregspec
   444  024a 8f43fc1b           	sta IO_FP_DIVIDE
   445  024e 4c3304             	jmp moncmd
   446                          	
   447                          fpadd
   448  0251 207301             	jsr fpgetmask
   449  0254 9003               	bcc .fpadd1
   450  0256 4cc703             	jmp monerror
   451                          .fpadd1
   452  0259 209801             	jsr fpgetregspec
   453  025c 9003               	bcc .fpadd2
   454  025e 4cc703             	jmp monerror
   455                          .fpadd2
   456  0261 a529               	lda fpmask
   457  0263 0528               	ora fpregspec
   458  0265 8f44fc1b           	sta IO_FP_ADD
   459  0269 4c3304             	jmp moncmd
   460                          	
   461                          fpsubtract
   462  026c 207301             	jsr fpgetmask
   463  026f 9003               	bcc .fpsubtract1
   464  0271 4cc703             	jmp monerror
   465                          .fpsubtract1
   466  0274 209801             	jsr fpgetregspec
   467  0277 9003               	bcc .fpsubtract2
   468  0279 4cc703             	jmp monerror
   469                          .fpsubtract2
   470  027c a529               	lda fpmask
   471  027e 0528               	ora fpregspec
   472  0280 8f45fc1b           	sta IO_FP_SUBTRACT
   473  0284 4c3304             	jmp moncmd
   474                          	
   475                          fploadconst
   476  0287 207301             	jsr fpgetmask
   477  028a 9003               	bcc .fploadconst1
   478  028c 4cc703             	jmp monerror
   479                          .fploadconst1
   480  028f 209801             	jsr fpgetregspec
   481  0292 9003               	bcc .fploadconst2
   482  0294 4cc703             	jmp monerror
   483                          .fploadconst2
   484  0297 204b00             	jsr parse_addr			;get const specifier
   485  029a c230               	rep #$30
   486  029c 98                 	tya
   487  029d e220               	sep #$20
   488  029f 291f               	and #$1f				;we're only interested in values 0-31
   489  02a1 0529               	ora fpmask
   490  02a3 0528               	ora fpregspec
   491  02a5 8f40fc1b           	sta IO_FP_INIT_CONSTANT
   492  02a9 4c3304             	jmp moncmd
   493                          
   494                          fpdisp
   495  02ac 207301             	jsr fpgetmask
   496  02af 9022               	bcc fpdisp2
   497  02b1 4cc703             	jmp monerror
   498                          fpfacctxt
   499  02b4 464143433a20       	!tx "FACC: "
   500  02ba 00                 	!byte $00
   501                          fpfargtxt
   502  02bb 464152473a20       	!tx "FARG: "
   503  02c1 00                 	!byte $00
   504                          fpcondtxt
   505  02c2 4650434f4e443a20   	!tx "FPCOND: "
   506  02ca 00                 	!byte $00
   507                          fpinttxt
   508  02cb 4650494e543a20     	!tx "FPINT: "
   509  02d2 00                 	!byte $00
   510                          fpdisp2
   511  02d3 a2b402             	ldx #fpfacctxt			;print FACC: tag
   512  02d6 863d               	stx dpla
   513  02d8 a91c               	lda #$1c
   514  02da 853f               	sta dpla_h
   515  02dc 2211161c           	jsl l_prcdpla
   516  02e0 a20900             	ldx #9
   517  02e3 a529               	lda fpmask
   518  02e5 2920               	and #$20
   519  02e7 d00c               	bne .facchex			;bit 5 set, so fall through and print 10 bytes
   520  02e9 a20700             	ldx #7
   521  02ec a529               	lda fpmask
   522  02ee 2980               	and #$80
   523  02f0 d003               	bne .facchex			;bit 5 clear, but bit 7 set, print 8 bytes
   524  02f2 a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   525                          .facchex					;print X number of hex bytes in reverse order
   526  02f5 bfe0fc1b           	lda FPACCUMULATOR,x
   527  02f9 20c506             	jsr+2 prhex
   528  02fc ca                 	dex
   529  02fd 10f6               	bpl .facchex
   530  02ff a529               	lda fpmask
   531  0301 8f41fc1b           	sta IO_FP_TO_ASCII
   532  0305 a92f               	lda #'/'
   533  0307 8f12fc1b           	sta IO_CON_CHAROUT
   534  030b 8f13fc1b           	sta IO_CON_REGISTER
   535  030f a2c0fc             	ldx #FPASCII_LO16
   536  0312 863d               	stx dpla
   537  0314 a91b               	lda #$1b
   538  0316 853f               	sta dpla_h
   539  0318 2211161c           	jsl l_prcdpla
   540  031c 8f17fc1b           	sta IO_CON_CR
   541                          	
   542  0320 a2bb02             	ldx #fpfargtxt			;print FARG: tag
   543  0323 863d               	stx dpla
   544  0325 a91c               	lda #$1c
   545  0327 853f               	sta dpla_h
   546  0329 2211161c           	jsl l_prcdpla
   547  032d a20900             	ldx #9
   548  0330 a529               	lda fpmask
   549  0332 2920               	and #$20
   550  0334 d00c               	bne .farghex			;bit 5 set, so fall through and print 10 bytes
   551  0336 a20700             	ldx #7
   552  0339 a529               	lda fpmask
   553  033b 2980               	and #$80
   554  033d d003               	bne .farghex			;bit 5 clear, but bit 7 set, print 8 bytes
   555  033f a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   556                          .farghex					;print X number of hex bytes in reverse order
   557  0342 bff0fc1b           	lda FPARGUMENT,x
   558  0346 20c506             	jsr+2 prhex
   559  0349 ca                 	dex
   560  034a 10f6               	bpl .farghex
   561  034c a529               	lda fpmask
   562  034e 0940               	ora #$40				;select FARG this time
   563  0350 8f41fc1b           	sta IO_FP_TO_ASCII
   564  0354 a92f               	lda #'/'
   565  0356 8f12fc1b           	sta IO_CON_CHAROUT
   566  035a 8f13fc1b           	sta IO_CON_REGISTER
   567  035e a2c0fc             	ldx #FPASCII_LO16
   568  0361 863d               	stx dpla
   569  0363 a91b               	lda #$1b
   570  0365 853f               	sta dpla_h
   571  0367 2211161c           	jsl l_prcdpla
   572  036b 8f17fc1b           	sta IO_CON_CR
   573                          	
   574  036f a2c202             	ldx #fpcondtxt			;print FPCOND: tag
   575  0372 863d               	stx dpla
   576  0374 a91c               	lda #$1c
   577  0376 853f               	sta dpla_h
   578  0378 2211161c           	jsl l_prcdpla
   579  037c a920               	lda #' '
   580  037e 8f12fc1b           	sta IO_CON_CHAROUT
   581  0382 8f13fc1b           	sta IO_CON_REGISTER
   582  0386 afbffc1b           	lda FPCOND
   583  038a 20c506             	jsr+2 prhex
   584  038d 8f17fc1b           	sta IO_CON_CR
   585                          	
   586  0391 a2cb02             	ldx #fpinttxt			;print FPINT tab
   587  0394 863d               	stx dpla
   588  0396 a91c               	lda #$1c
   589  0398 853f               	sta dpla_h
   590  039a 2211161c           	jsl l_prcdpla
   591  039e a920               	lda #' '
   592  03a0 8f12fc1b           	sta IO_CON_CHAROUT
   593  03a4 8f13fc1b           	sta IO_CON_REGISTER
   594  03a8 a20700             	ldx #7
   595                          .fpdisp3
   596  03ab bfd8fc1b           	lda FPINT,x
   597  03af 20c506             	jsr+2 prhex
   598  03b2 ca                 	dex
   599  03b3 10f6               	bpl .fpdisp3
   600  03b5 8f17fc1b           	sta IO_CON_CR
   601                          	
   602  03b9 4c3304             	jmp moncmd
   603                          	
   604                          bankcmd
   605  03bc 204b00             	jsr parse_addr
   606  03bf 9006               	bcc monerror
   607  03c1 98                 	tya
   608  03c2 853c               	sta mondump_h
   609  03c4 4c3304             	jmp moncmd
   610                          monerror
   611  03c7 a2d703             	ldx #monsynerr
   612  03ca 863d               	stx dpla
   613  03cc a91c               	lda #$1c
   614  03ce 853f               	sta dpla_h
   615  03d0 2211161c           	jsl l_prcdpla
   616  03d4 4c3304             	jmp moncmd
   617                          monsynerr
   618  03d7 53796e7461782065...	!tx "Syntax error!"
   619  03e4 0d00               	!byte $0d, $00
   620                          
   621                          colorcmd
   622  03e6 204b00             	jsr parse_addr
   623  03e9 90dc               	bcc monerror
   624  03eb 98                 	tya
   625  03ec 8f11fc1b           	sta IO_CON_COLOR
   626  03f0 4c3304             	jmp moncmd
   627                          	
   628                          modecmd
   629  03f3 204b00             	jsr parse_addr
   630  03f6 90cf               	bcc monerror
   631  03f8 98                 	tya
   632  03f9 c908               	cmp #$08
   633  03fb 90ca               	bcc monerror
   634  03fd c90a               	cmp #$0a
   635  03ff b0c6               	bcs monerror
   636  0401 8f20fc1b           	sta IO_VIDMODE
   637  0405 a900               	lda #$00
   638  0407 8f14fc1b           	sta IO_CON_CURSORH
   639  040b 8f15fc1b           	sta IO_CON_CURSORV
   640  040f a920               	lda #$20
   641  0411 8f12fc1b           	sta IO_CON_CHAROUT
   642  0415 8f10fc1b           	sta IO_CON_CLS
   643  0419 4c3304             	jmp moncmd
   644                          	
   645                          monstart				;main entry point for system monitor
   646  041c 4b                 	phk
   647  041d ab                 	plb
   648  041e c210               	rep #$10
   649                          	!rl
   650  0420 e220               	sep #$20
   651                          	!as
   652  0422 a20000             	ldx #$0000
   653  0425 863a               	stx mondump
   654  0427 a91c               	lda #$1c
   655  0429 853c               	sta mondump_h
   656  042b a944               	lda #'D'
   657  042d 8536               	sta monlast
   658  042f 642d               	stz alarge			;disassemble/assemble immediates as 8 bit until REP says otherwise
   659  0431 642e               	stz xlarge
   660                          	
   661                          	!zone moncmd
   662                          moncmd
   663  0433 a92a               	lda #promptchar
   664  0435 8f12fc1b           	sta IO_CON_CHAROUT
   665  0439 8f13fc1b           	sta IO_CON_REGISTER
   666  043d 228f151c           	jsl l_getline
   667  0441 226d151c           	jsl l_ucline
   668  0445 203200             	jsr parse_setup
   669  0448 203c00             	jsr parse_getchar
   670                          .local3
   671  044b c951               	cmp #'Q'
   672  044d d003               	bne .localq
   673  044f 4cda04             	jmp haltcmd
   674                          .localq
   675  0452 c944               	cmp #'D'
   676  0454 d003               	bne .local4
   677  0456 4c0a06             	jmp+2 dumpcmd
   678                          .local4
   679  0459 c90d               	cmp #$0d
   680  045b d008               	bne .local2
   681  045d a536               	lda monlast			;recall previously executed command
   682  045f c920               	cmp #$20			;make sure it isn't a control character
   683  0461 b0e8               	bcs .local3			;and retry it
   684  0463 80ce               	bra moncmd			;else recycle and try a new command
   685                          .local2
   686  0465 c941               	cmp #'A'
   687  0467 d003               	bne .localb
   688  0469 4c7405             	jmp asciidumpcmd
   689                          .localb
   690  046c c942               	cmp #'B'
   691  046e d003               	bne .local5
   692  0470 4cbc03             	jmp+2 bankcmd
   693                          .local5
   694  0473 c943               	cmp #'C'
   695  0475 d003               	bne .local6
   696  0477 4ce603             	jmp+2 colorcmd
   697                          .local6
   698  047a c94d               	cmp #'M'
   699  047c d003               	bne .local7
   700  047e 4cf303             	jmp+2 modecmd
   701                          .local7
   702  0481 c945               	cmp #'E'
   703  0483 d003               	bne .local8
   704  0485 4ce506             	jmp+2 entercmd
   705                          .local8
   706  0488 c94c               	cmp #'L'
   707  048a d003               	bne .local9
   708  048c 4c1307             	jmp+2 listcmd
   709                          .local9
   710  048f c93f               	cmp #'?'
   711  0491 f037               	beq helpcmd
   712  0493 c946               	cmp #'F'
   713  0495 f02d               	beq .localfp
   714  0497 c947               	cmp #'G'
   715  0499 d003               	bne .local10
   716  049b 4c0b10             	jmp gocmd
   717                          .local10
   718  049e c921               	cmp #'!'
   719  04a0 d003               	bne .local11
   720  04a2 4cb812             	jmp asmcmd
   721                          .local11
   722  04a5 c957               	cmp #'W'
   723  04a7 d003               	bne .local12
   724  04a9 4c5012             	jmp widthcmd
   725                          .local12
   726  04ac c95a               	cmp #'Z'
   727  04ae d003               	bne .local13
   728  04b0 4c9f10             	jmp basiccmd
   729                          .local13
   730  04b3 c950               	cmp #'P'
   731  04b5 d003               	bne .local15
   732  04b7 4c0005             	jmp filercmd
   733                          .local15
   734  04ba c958               	cmp #'X'
   735  04bc d003               	bne .local14
   736  04be 4c0705             	jmp editcmd
   737                          .local14
   738  04c1 4c3304             	jmp moncmd
   739                          .localfp
   740  04c4 202901             	jsr fpcmd
   741  04c7 4c3304             	jmp moncmd
   742                          	
   743                          helpcmd
   744  04ca a2c516             	ldx #helpmsg
   745  04cd 863d               	stx dpla
   746  04cf a91c               	lda #$1c
   747  04d1 853f               	sta dpla_h
   748  04d3 2211161c           	jsl l_prcdpla
   749  04d7 4c3304             	jmp moncmd
   750                          	
   751                          haltcmd
   752  04da a2e804             	ldx #haltmsg
   753  04dd 863d               	stx dpla
   754  04df a91c               	lda #$1c
   755  04e1 853f               	sta dpla_h
   756  04e3 2211161c           	jsl l_prcdpla
   757  04e7 db                 	stp
   758                          haltmsg
   759  04e8 48616c74696e6720...	!tx "Halting 65816 engine.."
   760  04fe 0d00               	!byte $0d,$00
   761                          	
   762                          filercmd
   763  0500 22181000           	jsl $001018			;P: the ROM filer (through its vector)
   764  0504 4c3304             	jmp moncmd
   765                          
   766                          	!zone editcmd
   767                          editcmd					;X addr size: the screen editor (docs/editor.md) on the text at
   768  0507 20ae0f             	jsr gethex24			;addr (6 digits: any bank), in a buffer of size bytes (the zero
   769  050a 905c               	bcc .bad			;that ends the text included). Then the text's length
   770  050c a510               	lda asmval
   771  050e 8fe0cb17           	sta+3 EDTBL
   772  0512 a511               	lda asmval+1
   773  0514 8fe1cb17           	sta+3 EDTBL+1
   774  0518 a512               	lda asmval+2
   775  051a 8fe2cb17           	sta+3 EDTBL+2
   776  051e 20ae0f             	jsr gethex24
   777  0521 9045               	bcc .bad
   778  0523 a510               	lda asmval
   779  0525 8fe3cb17           	sta+3 EDTBL+3
   780  0529 a511               	lda asmval+1
   781  052b 8fe4cb17           	sta+3 EDTBL+4
   782  052f a512               	lda asmval+2
   783  0531 8fe5cb17           	sta+3 EDTBL+5
   784  0535 22281000           	jsl $001028			;(through the EDIT vector)
   785  0539 e0cb17             	!24 EDTBL
   786  053c a26b05             	ldx #.lenmsg
   787  053f 863d               	stx dpla
   788  0541 a91c               	lda #$1c
   789  0543 853f               	sta dpla_h
   790  0545 2211161c           	jsl l_prcdpla
   791  0549 afe8cb17           	lda+3 EDTBL+8
   792  054d 20c506             	jsr+2 prhex
   793  0550 afe7cb17           	lda+3 EDTBL+7
   794  0554 20c506             	jsr+2 prhex
   795  0557 afe6cb17           	lda+3 EDTBL+6
   796  055b 20c506             	jsr+2 prhex
   797  055e a90d               	lda #$0d
   798  0560 8f12fc1b           	sta IO_CON_CHAROUT
   799  0564 8f13fc1b           	sta IO_CON_REGISTER
   800                          .bad
   801  0568 4c3304             	jmp moncmd
   802                          .lenmsg
   803  056b 4c656e6774682024...	!tx "Length $",0
   804                          
   805                          	!zone asciidumpcmd
   806                          asciidumpcmd
   807  0574 8536               	sta monlast
   808  0576 204b00             	jsr parse_addr
   809  0579 9021               	bcc .local3
   810  057b 843a               	sty mondump
   811  057d 8433               	sty rangehigh
   812  057f 2435               	bit monrange			;user asking for a range?
   813  0581 1019               	bpl .local3
   814  0583 204b00             	jsr parse_addr			;get the remaining half of the range
   815  0586 8433               	sty rangehigh
   816  0588 a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   817  058a 8535               	sta monrange
   818  058c a433               	ldy rangehigh
   819  058e d003               	bne .local6
   820  0590 4cc703             	jmp+2 monerror			;top of range can't be zero
   821                          .local6
   822  0593 a43a               	ldy mondump
   823  0595 c433               	cpy rangehigh
   824  0597 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   825  0599 4cc703             	jmp+2 monerror
   826                          .local3
   827  059c 20db00             	jsr prdumpaddr
   828  059f a00000             	ldy #$0000
   829                          .local2
   830  05a2 b73a               	lda [mondump],y
   831  05a4 c920               	cmp #$20
   832  05a6 b002               	bcs .local4
   833  05a8 a92e               	lda #'.'				;substitute control character with a period
   834                          .local4
   835  05aa 8f12fc1b           	sta IO_CON_CHAROUT
   836  05ae 8f13fc1b           	sta IO_CON_REGISTER
   837  05b2 c8                 	iny
   838  05b3 af20fc1b           	lda IO_VIDMODE
   839  05b7 c909               	cmp #$09
   840  05b9 d007               	bne .lores1
   841  05bb c04000             	cpy #$0040
   842  05be d0e2               	bne .local2
   843  05c0 8005               	bra .lores2
   844                          .lores1
   845  05c2 c01000             	cpy #$0010
   846  05c5 d0db               	bne .local2
   847                          .lores2
   848  05c7 8f17fc1b           	sta IO_CON_CR
   849  05cb 200401             	jsr adjdumpaddr
   850  05ce b035               	bcs .local5				;carry to bank, exit even if we're processing a range
   851  05d0 200401             	jsr adjdumpaddr
   852  05d3 b030               	bcs .local5	
   853  05d5 af20fc1b           	lda IO_VIDMODE
   854  05d9 c909               	cmp #$09
   855  05db d01e               	bne .lores3
   856  05dd 200401             	jsr adjdumpaddr
   857  05e0 b023               	bcs .local5	
   858  05e2 200401             	jsr adjdumpaddr
   859  05e5 b01e               	bcs .local5	
   860  05e7 200401             	jsr adjdumpaddr
   861  05ea b019               	bcs .local5	
   862  05ec 200401             	jsr adjdumpaddr
   863  05ef b014               	bcs .local5	
   864  05f1 200401             	jsr adjdumpaddr
   865  05f4 b00f               	bcs .local5	
   866  05f6 200401             	jsr adjdumpaddr
   867  05f9 b00a               	bcs .local5	
   868                          .lores3
   869  05fb 2435               	bit monrange			;ranges on?
   870  05fd 1006               	bpl .local5
   871  05ff a433               	ldy rangehigh
   872  0601 c43a               	cpy mondump
   873  0603 b097               	bcs .local3
   874                          .local5
   875  0605 6435               	stz monrange
   876  0607 4c3304             	jmp moncmd
   877                          	
   878                          	!zone dumpcmd
   879                          dumpcmd
   880  060a 8536               	sta monlast
   881  060c 204b00             	jsr parse_addr
   882  060f 9021               	bcc .local3
   883  0611 843a               	sty mondump				;if address was specified, store 16 bit y at low 16 bits of mondump address
   884  0613 8433               	sty rangehigh
   885  0615 2435               	bit monrange			;user asking for a range?
   886  0617 1019               	bpl .local3
   887  0619 204b00             	jsr parse_addr			;get the remaining half of the range
   888  061c 8433               	sty rangehigh
   889  061e a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   890  0620 8535               	sta monrange
   891  0622 a433               	ldy rangehigh
   892  0624 d003               	bne .local6
   893  0626 4cc703             	jmp+2 monerror			;top of range can't be zero
   894                          .local6
   895  0629 a43a               	ldy mondump
   896  062b c433               	cpy rangehigh
   897  062d 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   898  062f 4cc703             	jmp+2 monerror
   899                          .local3
   900  0632 20db00             	jsr prdumpaddr
   901  0635 a00000             	ldy #$0000
   902                          .local2
   903  0638 b73a               	lda [mondump],y
   904  063a 20c506             	jsr+2 prhex
   905  063d a920               	lda #' '
   906  063f 8f12fc1b           	sta IO_CON_CHAROUT
   907  0643 8f13fc1b           	sta IO_CON_REGISTER
   908  0647 c8                 	iny
   909  0648 af20fc1b           	lda IO_VIDMODE
   910  064c c909               	cmp #$09
   911  064e d03e               	bne .lores1
   912  0650 c01000             	cpy #$0010
   913  0653 d0e3               	bne .local2
   914  0655 a920               	lda #' '
   915  0657 8f12fc1b           	sta IO_CON_CHAROUT
   916  065b 8f13fc1b           	sta IO_CON_REGISTER
   917  065f a92d               	lda #'-'
   918  0661 8f12fc1b           	sta IO_CON_CHAROUT
   919  0665 8f13fc1b           	sta IO_CON_REGISTER
   920  0669 a920               	lda #' '
   921  066b 8f12fc1b           	sta IO_CON_CHAROUT
   922  066f 8f13fc1b           	sta IO_CON_REGISTER
   923  0673 a00000             	ldy #$0000				;print 16 bytes as ASCII... bonus when in mode 9!
   924                          .asc2
   925  0676 b73a               	lda [mondump],y
   926  0678 c920               	cmp #$20
   927  067a b002               	bcs .asc4
   928  067c a92e               	lda #'.'				;substitute control character with a period
   929                          .asc4
   930  067e 8f12fc1b           	sta IO_CON_CHAROUT
   931  0682 8f13fc1b           	sta IO_CON_REGISTER
   932  0686 c8                 	iny
   933  0687 c01000             	cpy #$0010
   934  068a d0ea               	bne .asc2
   935  068c 8005               	bra .lores2
   936                          .lores1
   937  068e c00800             	cpy #$0008
   938  0691 d0a5               	bne .local2
   939                          .lores2
   940  0693 8f17fc1b           	sta IO_CON_CR
   941  0697 200401             	jsr adjdumpaddr
   942  069a b01a               	bcs .local5				;carry to bank, exit even if we're processing a range
   943  069c af20fc1b           	lda IO_VIDMODE
   944  06a0 c909               	cmp #$09
   945  06a2 d005               	bne .lores3
   946  06a4 200401             	jsr adjdumpaddr
   947  06a7 b00d               	bcs .local5
   948                          .lores3
   949  06a9 2435               	bit monrange			;ranges on?
   950  06ab 1009               	bpl .local5
   951  06ad a433               	ldy rangehigh
   952  06af c43a               	cpy mondump
   953  06b1 9003               	bcc .local5
   954  06b3 4c3206             	jmp+2 .local3
   955                          .local5
   956  06b6 6435               	stz monrange
   957  06b8 4c3304             	jmp moncmd
   958                          	
   959                          prhex16
   960  06bb c230               	rep #$30
   961  06bd 8a                 	txa
   962  06be e220               	sep #$20
   963  06c0 eb                 	xba
   964  06c1 20c506             	jsr+2 prhex
   965  06c4 eb                 	xba
   966                          prhex
   967  06c5 48                 	pha
   968  06c6 4a                 	lsr
   969  06c7 4a                 	lsr
   970  06c8 4a                 	lsr
   971  06c9 4a                 	lsr
   972  06ca 20d006             	jsr+2 prhexnib
   973  06cd 68                 	pla
   974  06ce 290f               	and #$0f
   975                          prhexnib
   976  06d0 0930               	ora #$30
   977  06d2 c93a               	cmp #$3a
   978  06d4 9003               	bcc prhexnofix
   979  06d6 18                 	clc
   980  06d7 6907               	adc #$07
   981                          prhexnofix
   982  06d9 8f12fc1b           	sta IO_CON_CHAROUT
   983  06dd 8f13fc1b           	sta IO_CON_REGISTER
   984  06e1 60                 	rts
   985                          
   986                          	!zone entercmd
   987                          .local1
   988  06e2 4cc703             	jmp monerror
   989                          entercmd
   990  06e5 204b00             	jsr parse_addr
   991  06e8 90f8               	bcc .local1			;address is mandatory
   992  06ea 2435               	bit monrange
   993  06ec 30f4               	bmi .local1			;ranges not allowed
   994  06ee 8430               	sty enterbytes
   995  06f0 a53c               	lda mondump_h
   996  06f2 8532               	sta enterbytes_h	;retrieve bank from mondump
   997                          .local2
   998  06f4 204b00             	jsr parse_addr		;start grabbing bytes
   999  06f7 9017               	bcc .enterdone
  1000  06f9 2435               	bit monrange
  1001  06fb 30e5               	bmi .local1			;stop that happening here too
  1002  06fd c230               	rep #$30
  1003  06ff 98                 	tya
  1004  0700 e220               	sep #$20			;get low byte of parsed address into A
  1005  0702 8730               	sta [enterbytes]
  1006  0704 e630               	inc enterbytes
  1007  0706 d006               	bne .local3
  1008  0708 e631               	inc enterbytes_m
  1009  070a d002               	bne .local3
  1010  070c e632               	inc enterbytes_h
  1011                          .local3
  1012  070e 80e4               	bra .local2
  1013                          .enterdone
  1014  0710 4c3304             	jmp moncmd
  1015                          	
  1016                          	!zone listcmd
  1017                          listcmd
  1018  0713 20ae0f             	jsr gethex24
  1019  0716 9003               	bcc .listmany				;address is optional (6 digits sets the bank too)
  1020  0718 20fc0f             	jsr setaddr
  1021                          .listmany
  1022  071b af20fc1b           	lda IO_VIDMODE
  1023  071f c909               	cmp #$09
  1024  0721 d005               	bne .listmany1
  1025  0723 a22000             	ldx #32
  1026  0726 8003               	bra .listmany2
  1027                          .listmany1
  1028  0728 a20f00             	ldx #15
  1029                          .listmany2
  1030  072b da                 	phx
  1031  072c 203607             	jsr+2 .listsingle
  1032  072f fa                 	plx
  1033  0730 ca                 	dex
  1034  0731 d0f8               	bne .listmany2
  1035  0733 4c3304             	jmp moncmd
  1036                          listone					;(the assembler lists through here too)
  1037                          .listsingle
  1038  0736 a00000             	ldy #$0000
  1039  0739 20db00             	jsr prdumpaddr
  1040  073c a73a               	lda [mondump]			;follow REP/SEP so immediates have the right size
  1041  073e c9c2               	cmp #$c2
  1042  0740 f017               	beq .trrep
  1043  0742 c9e2               	cmp #$e2
  1044  0744 d02a               	bne .trdone
  1045  0746 a00100             	ldy #$0001
  1046  0749 b73a               	lda [mondump],y
  1047  074b 8920               	bit #$20
  1048  074d f002               	beq .trs1
  1049  074f 642d               	stz alarge
  1050                          .trs1
  1051  0751 8910               	bit #$10
  1052  0753 f01b               	beq .trdone
  1053  0755 642e               	stz xlarge
  1054  0757 8017               	bra .trdone
  1055                          .trrep
  1056  0759 a00100             	ldy #$0001
  1057  075c b73a               	lda [mondump],y
  1058  075e aa                 	tax
  1059  075f 2920               	and #$20
  1060  0761 f004               	beq .trr1
  1061  0763 a980               	lda #$80
  1062  0765 852d               	sta alarge
  1063                          .trr1
  1064  0767 8a                 	txa
  1065  0768 2910               	and #$10
  1066  076a f004               	beq .trdone
  1067  076c a980               	lda #$80
  1068  076e 852e               	sta xlarge
  1069                          .trdone
  1070  0770 a900               	lda #$00
  1071  0772 eb                 	xba					;clear B
  1072  0773 a73a               	lda [mondump]				;get opcode
  1073  0775 48                 	pha					;save opcode
  1074  0776 aa                 	tax
  1075  0777 bd200c             	lda mnemlenmode,x
  1076  077a 4a                 	lsr
  1077  077b 4a                 	lsr
  1078  077c 4a                 	lsr
  1079  077d 4a                 	lsr
  1080  077e 4a                 	lsr					;isolage opcode len
  1081  077f 852f               	sta scratch1
  1082  0781 a73a               	lda [mondump]
  1083  0783 20c10b             	jsr+2 is816
  1084  0786 a52f               	lda scratch1
  1085  0788 aa                 	tax
  1086  0789 a00000             	ldy #$0000
  1087                          .nextbyte
  1088  078c b73a               	lda [mondump],y
  1089  078e 20c506             	jsr prhex			;print hex
  1090  0791 a920               	lda #' '
  1091  0793 8f12fc1b           	sta IO_CON_CHAROUT
  1092  0797 8f13fc1b           	sta IO_CON_REGISTER	;print space
  1093  079b c8                 	iny
  1094  079c ca                 	dex
  1095  079d d0ed               	bne .nextbyte
  1096  079f a920               	lda #' '
  1097  07a1 20790f             	jsr prch			;(a gap where the cursor can't be moved)
  1098  07a4 a916               	lda #$16
  1099  07a6 8f14fc1b           	sta IO_CON_CURSORH	;tab over
  1100  07aa 68                 	pla					;get opcode back
  1101  07ab aa                 	tax
  1102  07ac bd200d             	lda mnemlist,x
  1103  07af 8530               	sta enterbytes
  1104  07b1 6431               	stz enterbytes_m	;save for 16 bit add
  1105  07b3 da                 	phx					;stash our opcode
  1106  07b4 c230               	rep #$30
  1107                          	!al
  1108  07b6 29ff00             	and #$00ff			;switch to 16 bits, clear top
  1109  07b9 0a                 	asl
  1110  07ba 18                 	clc
  1111  07bb 6530               	adc enterbytes		;multiply by 3
  1112  07bd aa                 	tax
  1113  07be e220               	sep #$20
  1114                          	!as
  1115  07c0 bd200e             	lda mnems, x
  1116  07c3 8f12fc1b           	sta IO_CON_CHAROUT
  1117  07c7 8f13fc1b           	sta IO_CON_REGISTER
  1118  07cb e8                 	inx
  1119  07cc bd200e             	lda mnems, x
  1120  07cf 8f12fc1b           	sta IO_CON_CHAROUT
  1121  07d3 8f13fc1b           	sta IO_CON_REGISTER
  1122  07d7 e8                 	inx
  1123  07d8 bd200e             	lda mnems, x
  1124  07db 8f12fc1b           	sta IO_CON_CHAROUT
  1125  07df 8f13fc1b           	sta IO_CON_REGISTER
  1126  07e3 a920               	lda #' '
  1127  07e5 8f12fc1b           	sta IO_CON_CHAROUT
  1128  07e9 8f13fc1b           	sta IO_CON_REGISTER
  1129  07ed fa                 	plx					;get our opcode back in index
  1130  07ee a900               	lda #$00
  1131  07f0 eb                 	xba					;clear top byte of A if it's dirty
  1132  07f1 bd200c             	lda mnemlenmode,x
  1133  07f4 291f               	and #$1f			;isolate the addressing mode
  1134  07f6 0a                 	asl					;multiply by two
  1135  07f7 aa                 	tax
  1136  07f8 fcf20b             	jsr (listamod,x)
  1137  07fb af20fc1b           	lda IO_VIDMODE
  1138  07ff c909               	cmp #$09
  1139  0801 d02b               	bne .fixup1
  1140  0803 a920               	lda #' '
  1141  0805 20790f             	jsr prch
  1142  0808 20790f             	jsr prch			;(a gap where the cursor can't be moved, like tconsole)
  1143  080b a925               	lda #$25
  1144  080d 8f14fc1b           	sta IO_CON_CURSORH		;tab over and print our bytes as ASCII in 80 column mode
  1145  0811 e230               	sep #$30				;8 bit indexes here
  1146                          	!rs
  1147  0813 a000               	ldy #$00				;print disassembly bytes as ASCII... bonus when in mode 9!
  1148                          .asc2
  1149  0815 b73a               	lda [mondump],y
  1150  0817 c920               	cmp #$20
  1151  0819 9004               	bcc .asc3
  1152  081b c97f               	cmp #$7f
  1153  081d 9002               	bcc .asc4
  1154                          .asc3
  1155  081f a92e               	lda #'.'				;substitute control and high characters with a period
  1156                          .asc4
  1157  0821 8f12fc1b           	sta IO_CON_CHAROUT
  1158  0825 8f13fc1b           	sta IO_CON_REGISTER
  1159  0829 c8                 	iny
  1160  082a c42f               	cpy scratch1
  1161  082c d0e7               	bne .asc2
  1162                          .fixup1
  1163  082e c210               	rep #$10
  1164                          	!rl
  1165  0830 8f17fc1b           	sta IO_CON_CR
  1166                          .fixup
  1167  0834 a52f               	lda scratch1		;get our fixup
  1168  0836 18                 	clc
  1169  0837 653a               	adc mondump
  1170  0839 853a               	sta mondump
  1171  083b a53b               	lda mondump_m
  1172  083d 6900               	adc #$00
  1173  083f 853b               	sta mondump_m
  1174  0841 a53c               	lda mondump_h
  1175  0843 6900               	adc #$00
  1176  0845 853c               	sta mondump_h
  1177                          .goback
  1178  0847 60                 	rts
  1179                          
  1180                          amod0
  1181  0848 a924               	lda #'$'
  1182  084a 8f12fc1b           	sta IO_CON_CHAROUT
  1183  084e 8f13fc1b           	sta IO_CON_REGISTER
  1184  0852 a00100             	ldy #$0001
  1185  0855 b73a               	lda [mondump],y
  1186  0857 20c506             	jsr prhex
  1187  085a 60                 	rts
  1188                          amod1
  1189  085b a928               	lda #'('
  1190  085d 8f12fc1b           	sta IO_CON_CHAROUT
  1191  0861 8f13fc1b           	sta IO_CON_REGISTER
  1192  0865 a924               	lda #'$'
  1193  0867 8f12fc1b           	sta IO_CON_CHAROUT
  1194  086b 8f13fc1b           	sta IO_CON_REGISTER
  1195  086f a00100             	ldy #$0001
  1196  0872 b73a               	lda [mondump],y
  1197  0874 20c506             	jsr prhex
  1198  0877 a92c               	lda #','
  1199  0879 8f12fc1b           	sta IO_CON_CHAROUT
  1200  087d 8f13fc1b           	sta IO_CON_REGISTER
  1201  0881 a958               	lda #'X'
  1202  0883 8f12fc1b           	sta IO_CON_CHAROUT
  1203  0887 8f13fc1b           	sta IO_CON_REGISTER
  1204  088b a929               	lda #')'
  1205  088d 8f12fc1b           	sta IO_CON_CHAROUT
  1206  0891 8f13fc1b           	sta IO_CON_REGISTER
  1207  0895 60                 	rts
  1208                          amod2
  1209  0896 a00100             	ldy #$0001
  1210  0899 b73a               	lda [mondump],y
  1211  089b 20c506             	jsr prhex
  1212  089e a92c               	lda #','
  1213  08a0 8f12fc1b           	sta IO_CON_CHAROUT
  1214  08a4 8f13fc1b           	sta IO_CON_REGISTER
  1215  08a8 a953               	lda #'S'
  1216  08aa 8f12fc1b           	sta IO_CON_CHAROUT
  1217  08ae 8f13fc1b           	sta IO_CON_REGISTER
  1218  08b2 60                 	rts
  1219                          amod3
  1220  08b3 a95b               	lda #'['
  1221  08b5 8f12fc1b           	sta IO_CON_CHAROUT
  1222  08b9 8f13fc1b           	sta IO_CON_REGISTER
  1223  08bd a924               	lda #'$'
  1224  08bf 8f12fc1b           	sta IO_CON_CHAROUT
  1225  08c3 8f13fc1b           	sta IO_CON_REGISTER
  1226  08c7 a00100             	ldy #$0001
  1227  08ca b73a               	lda [mondump],y
  1228  08cc 20c506             	jsr prhex
  1229  08cf a95d               	lda #']'
  1230  08d1 8f12fc1b           	sta IO_CON_CHAROUT
  1231  08d5 8f13fc1b           	sta IO_CON_REGISTER
  1232                          amod4
  1233  08d9 60                 	rts
  1234                          	!zone amod5
  1235                          amod5
  1236  08da a923               	lda #'#'
  1237  08dc 8f12fc1b           	sta IO_CON_CHAROUT
  1238  08e0 8f13fc1b           	sta IO_CON_REGISTER
  1239  08e4 a924               	lda #'$'
  1240  08e6 8f12fc1b           	sta IO_CON_CHAROUT
  1241  08ea 8f13fc1b           	sta IO_CON_REGISTER
  1242  08ee a52f               	lda scratch1
  1243  08f0 c902               	cmp #$02
  1244  08f2 f008               	beq .amod508
  1245                          .amod516
  1246  08f4 a00200             	ldy #$0002
  1247  08f7 b73a               	lda [mondump],y
  1248  08f9 20c506             	jsr prhex
  1249                          .amod508
  1250  08fc a00100             	ldy #$0001
  1251  08ff b73a               	lda [mondump],y
  1252  0901 20c506             	jsr prhex
  1253  0904 60                 	rts
  1254                          amod6
  1255  0905 a924               	lda #'$'
  1256  0907 8f12fc1b           	sta IO_CON_CHAROUT
  1257  090b 8f13fc1b           	sta IO_CON_REGISTER
  1258  090f a00200             	ldy #$0002
  1259  0912 b73a               	lda [mondump],y
  1260  0914 20c506             	jsr prhex
  1261  0917 88                 	dey
  1262  0918 b73a               	lda [mondump],y
  1263  091a 4cc506             	jmp prhex
  1264                          amod7
  1265  091d a924               	lda #'$'
  1266  091f 8f12fc1b           	sta IO_CON_CHAROUT
  1267  0923 8f13fc1b           	sta IO_CON_REGISTER
  1268  0927 a00300             	ldy #$0003
  1269  092a b73a               	lda [mondump],y
  1270  092c 20c506             	jsr prhex
  1271  092f 88                 	dey
  1272  0930 b73a               	lda [mondump],y
  1273  0932 20c506             	jsr prhex
  1274  0935 88                 	dey
  1275  0936 b73a               	lda [mondump],y
  1276  0938 4cc506             	jmp prhex
  1277                          amod11
  1278  093b a00300             	ldy #$0003
  1279  093e 842a               	sty scratch2			;number of bytes to bump offset
  1280  0940 a00200             	ldy #$0002
  1281  0943 b73a               	lda [mondump],y
  1282  0945 eb                 	xba
  1283  0946 88                 	dey
  1284  0947 b73a               	lda [mondump],y
  1285  0949 8014               	bra amod8nosign
  1286                          amod8
  1287  094b a00200             	ldy #$0002
  1288  094e 842a               	sty scratch2
  1289  0950 a900               	lda #$00
  1290  0952 eb                 	xba						;clear high byte of A
  1291                          amod8a
  1292  0953 a00100             	ldy #$0001
  1293  0956 b73a               	lda [mondump],y			;get rel byte
  1294  0958 1005               	bpl amod8nosign
  1295  095a 48                 	pha
  1296  095b a9ff               	lda #$ff
  1297  095d eb                 	xba						;sign extend if negative
  1298  095e 68                 	pla
  1299                          amod8nosign
  1300  095f c230               	rep #$30
  1301                          	!al
  1302  0961 18                 	clc
  1303  0962 653a               	adc mondump				;add to our current disassembly address
  1304  0964 18                 	clc
  1305  0965 652a               	adc scratch2			;add offset for instruction size
  1306  0967 aa                 	tax
  1307  0968 e220               	sep #$20
  1308                          	!as
  1309  096a a924               	lda #'$'
  1310  096c 8f12fc1b           	sta IO_CON_CHAROUT
  1311  0970 8f13fc1b           	sta IO_CON_REGISTER
  1312  0974 20bb06             	jsr prhex16
  1313  0977 60                 	rts
  1314                          amod9
  1315  0978 a928               	lda #'('
  1316  097a 8f12fc1b           	sta IO_CON_CHAROUT
  1317  097e 8f13fc1b           	sta IO_CON_REGISTER
  1318  0982 a924               	lda #'$'
  1319  0984 8f12fc1b           	sta IO_CON_CHAROUT
  1320  0988 8f13fc1b           	sta IO_CON_REGISTER
  1321  098c a00100             	ldy #$0001
  1322  098f b73a               	lda [mondump],y
  1323  0991 20c506             	jsr prhex
  1324  0994 a929               	lda #')'
  1325  0996 8f12fc1b           	sta IO_CON_CHAROUT
  1326  099a 8f13fc1b           	sta IO_CON_REGISTER
  1327  099e a92c               	lda #','
  1328  09a0 8f12fc1b           	sta IO_CON_CHAROUT
  1329  09a4 8f13fc1b           	sta IO_CON_REGISTER
  1330  09a8 a959               	lda #'Y'
  1331  09aa 8f12fc1b           	sta IO_CON_CHAROUT
  1332  09ae 8f13fc1b           	sta IO_CON_REGISTER
  1333  09b2 60                 	rts
  1334                          amoda
  1335  09b3 a928               	lda #'('
  1336  09b5 8f12fc1b           	sta IO_CON_CHAROUT
  1337  09b9 8f13fc1b           	sta IO_CON_REGISTER
  1338  09bd a924               	lda #'$'
  1339  09bf 8f12fc1b           	sta IO_CON_CHAROUT
  1340  09c3 8f13fc1b           	sta IO_CON_REGISTER
  1341  09c7 a00100             	ldy #$0001
  1342  09ca b73a               	lda [mondump],y
  1343  09cc 20c506             	jsr prhex
  1344  09cf a929               	lda #')'
  1345  09d1 8f12fc1b           	sta IO_CON_CHAROUT
  1346  09d5 8f13fc1b           	sta IO_CON_REGISTER
  1347  09d9 60                 	rts
  1348                          amodb
  1349  09da a928               	lda #'('
  1350  09dc 8f12fc1b           	sta IO_CON_CHAROUT
  1351  09e0 8f13fc1b           	sta IO_CON_REGISTER
  1352  09e4 a924               	lda #'$'
  1353  09e6 8f12fc1b           	sta IO_CON_CHAROUT
  1354  09ea 8f13fc1b           	sta IO_CON_REGISTER
  1355  09ee a00100             	ldy #$0001
  1356  09f1 b73a               	lda [mondump],y
  1357  09f3 20c506             	jsr prhex
  1358  09f6 a92c               	lda #','
  1359  09f8 8f12fc1b           	sta IO_CON_CHAROUT
  1360  09fc 8f13fc1b           	sta IO_CON_REGISTER
  1361  0a00 a953               	lda #'S'
  1362  0a02 8f12fc1b           	sta IO_CON_CHAROUT
  1363  0a06 8f13fc1b           	sta IO_CON_REGISTER
  1364  0a0a a929               	lda #')'
  1365  0a0c 8f12fc1b           	sta IO_CON_CHAROUT
  1366  0a10 8f13fc1b           	sta IO_CON_REGISTER
  1367  0a14 a92c               	lda #','
  1368  0a16 8f12fc1b           	sta IO_CON_CHAROUT
  1369  0a1a 8f13fc1b           	sta IO_CON_REGISTER
  1370  0a1e a959               	lda #'Y'
  1371  0a20 8f12fc1b           	sta IO_CON_CHAROUT
  1372  0a24 8f13fc1b           	sta IO_CON_REGISTER
  1373  0a28 60                 	rts
  1374                          amodc
  1375  0a29 a924               	lda #'$'
  1376  0a2b 8f12fc1b           	sta IO_CON_CHAROUT
  1377  0a2f 8f13fc1b           	sta IO_CON_REGISTER
  1378  0a33 a00100             	ldy #$0001
  1379  0a36 b73a               	lda [mondump],y
  1380  0a38 20c506             	jsr prhex
  1381  0a3b a92c               	lda #','
  1382  0a3d 8f12fc1b           	sta IO_CON_CHAROUT
  1383  0a41 8f13fc1b           	sta IO_CON_REGISTER
  1384  0a45 a958               	lda #'X'
  1385  0a47 8f12fc1b           	sta IO_CON_CHAROUT
  1386  0a4b 8f13fc1b           	sta IO_CON_REGISTER
  1387  0a4f 60                 	rts
  1388                          amodd
  1389  0a50 a95b               	lda #'['
  1390  0a52 8f12fc1b           	sta IO_CON_CHAROUT
  1391  0a56 8f13fc1b           	sta IO_CON_REGISTER
  1392  0a5a a924               	lda #'$'
  1393  0a5c 8f12fc1b           	sta IO_CON_CHAROUT
  1394  0a60 8f13fc1b           	sta IO_CON_REGISTER
  1395  0a64 a00100             	ldy #$0001
  1396  0a67 b73a               	lda [mondump],y
  1397  0a69 20c506             	jsr prhex
  1398  0a6c a95d               	lda #']'
  1399  0a6e 8f12fc1b           	sta IO_CON_CHAROUT
  1400  0a72 8f13fc1b           	sta IO_CON_REGISTER
  1401  0a76 a92c               	lda #','
  1402  0a78 8f12fc1b           	sta IO_CON_CHAROUT
  1403  0a7c 8f13fc1b           	sta IO_CON_REGISTER
  1404  0a80 a959               	lda #'Y'
  1405  0a82 8f12fc1b           	sta IO_CON_CHAROUT
  1406  0a86 8f13fc1b           	sta IO_CON_REGISTER
  1407  0a8a 60                 	rts
  1408                          amode
  1409  0a8b a924               	lda #'$'
  1410  0a8d 8f12fc1b           	sta IO_CON_CHAROUT
  1411  0a91 8f13fc1b           	sta IO_CON_REGISTER
  1412  0a95 a00200             	ldy #$0002
  1413  0a98 b73a               	lda [mondump],y
  1414  0a9a 20c506             	jsr prhex
  1415  0a9d 88                 	dey
  1416  0a9e b73a               	lda [mondump],y
  1417  0aa0 20c506             	jsr prhex
  1418  0aa3 a92c               	lda #','
  1419  0aa5 8f12fc1b           	sta IO_CON_CHAROUT
  1420  0aa9 8f13fc1b           	sta IO_CON_REGISTER
  1421  0aad a958               	lda #'X'
  1422  0aaf 8f12fc1b           	sta IO_CON_CHAROUT
  1423  0ab3 8f13fc1b           	sta IO_CON_REGISTER
  1424  0ab7 60                 	rts
  1425                          amodf
  1426  0ab8 a924               	lda #'$'
  1427  0aba 8f12fc1b           	sta IO_CON_CHAROUT
  1428  0abe 8f13fc1b           	sta IO_CON_REGISTER
  1429  0ac2 a00200             	ldy #$0002
  1430  0ac5 b73a               	lda [mondump],y
  1431  0ac7 20c506             	jsr prhex
  1432  0aca 88                 	dey
  1433  0acb b73a               	lda [mondump],y
  1434  0acd 20c506             	jsr prhex
  1435  0ad0 a92c               	lda #','
  1436  0ad2 8f12fc1b           	sta IO_CON_CHAROUT
  1437  0ad6 8f13fc1b           	sta IO_CON_REGISTER
  1438  0ada a959               	lda #'Y'
  1439  0adc 8f12fc1b           	sta IO_CON_CHAROUT
  1440  0ae0 8f13fc1b           	sta IO_CON_REGISTER
  1441  0ae4 60                 	rts
  1442                          amod10
  1443  0ae5 a924               	lda #'$'
  1444  0ae7 8f12fc1b           	sta IO_CON_CHAROUT
  1445  0aeb 8f13fc1b           	sta IO_CON_REGISTER
  1446  0aef a00300             	ldy #$0003
  1447  0af2 b73a               	lda [mondump],y
  1448  0af4 20c506             	jsr prhex
  1449  0af7 88                 	dey
  1450  0af8 b73a               	lda [mondump],y
  1451  0afa 20c506             	jsr prhex
  1452  0afd 88                 	dey
  1453  0afe b73a               	lda [mondump],y
  1454  0b00 20c506             	jsr prhex
  1455  0b03 a92c               	lda #','
  1456  0b05 8f12fc1b           	sta IO_CON_CHAROUT
  1457  0b09 8f13fc1b           	sta IO_CON_REGISTER
  1458  0b0d a958               	lda #'X'
  1459  0b0f 8f12fc1b           	sta IO_CON_CHAROUT
  1460  0b13 8f13fc1b           	sta IO_CON_REGISTER
  1461  0b17 60                 	rts
  1462                          amod12
  1463  0b18 a928               	lda #'('
  1464  0b1a 8f12fc1b           	sta IO_CON_CHAROUT
  1465  0b1e 8f13fc1b           	sta IO_CON_REGISTER
  1466  0b22 a924               	lda #'$'
  1467  0b24 8f12fc1b           	sta IO_CON_CHAROUT
  1468  0b28 8f13fc1b           	sta IO_CON_REGISTER
  1469  0b2c a00200             	ldy #$0002
  1470  0b2f b73a               	lda [mondump],y
  1471  0b31 20c506             	jsr prhex
  1472  0b34 88                 	dey
  1473  0b35 b73a               	lda [mondump],y
  1474  0b37 20c506             	jsr prhex
  1475  0b3a a929               	lda #')'
  1476  0b3c 8f12fc1b           	sta IO_CON_CHAROUT
  1477  0b40 8f13fc1b           	sta IO_CON_REGISTER
  1478  0b44 60                 	rts
  1479                          amod13
  1480  0b45 a928               	lda #'('
  1481  0b47 8f12fc1b           	sta IO_CON_CHAROUT
  1482  0b4b 8f13fc1b           	sta IO_CON_REGISTER
  1483  0b4f a924               	lda #'$'
  1484  0b51 8f12fc1b           	sta IO_CON_CHAROUT
  1485  0b55 8f13fc1b           	sta IO_CON_REGISTER
  1486  0b59 a00200             	ldy #$0002
  1487  0b5c b73a               	lda [mondump],y
  1488  0b5e 20c506             	jsr prhex
  1489  0b61 88                 	dey
  1490  0b62 b73a               	lda [mondump],y
  1491  0b64 20c506             	jsr prhex
  1492  0b67 a92c               	lda #','
  1493  0b69 8f12fc1b           	sta IO_CON_CHAROUT
  1494  0b6d 8f13fc1b           	sta IO_CON_REGISTER
  1495  0b71 a958               	lda #'X'
  1496  0b73 8f12fc1b           	sta IO_CON_CHAROUT
  1497  0b77 8f13fc1b           	sta IO_CON_REGISTER
  1498  0b7b a929               	lda #')'
  1499  0b7d 8f12fc1b           	sta IO_CON_CHAROUT
  1500  0b81 8f13fc1b           	sta IO_CON_REGISTER
  1501  0b85 60                 	rts
  1502                          amod14
  1503  0b86 a924               	lda #'$'
  1504  0b88 8f12fc1b           	sta IO_CON_CHAROUT
  1505  0b8c 8f13fc1b           	sta IO_CON_REGISTER
  1506  0b90 a00100             	ldy #$0001
  1507  0b93 b73a               	lda [mondump],y
  1508  0b95 20c506             	jsr prhex
  1509  0b98 a92c               	lda #','
  1510  0b9a 8f12fc1b           	sta IO_CON_CHAROUT
  1511  0b9e 8f13fc1b           	sta IO_CON_REGISTER
  1512  0ba2 a959               	lda #'Y'
  1513  0ba4 8f12fc1b           	sta IO_CON_CHAROUT
  1514  0ba8 8f13fc1b           	sta IO_CON_REGISTER
  1515  0bac 60                 	rts
  1516                          	
  1517                          						;test branches for disassembly purposes..
  1518  0bad 70d7               	bvs amod14
  1519  0baf 7010               	bvs is816
  1520  0bb1 7092               	bvs amod13
  1521  0bb3 703d               	bvs listamod
  1522  0bb5 6260ff             	per amod12
  1523  0bb8 620600             	per is816
  1524  0bbb 6227ff             	per amod10
  1525  0bbe 623100             	per listamod
  1526                          	
  1527                          	!zone is816
  1528                          is816
  1529  0bc1 48                 	pha
  1530  0bc2 291f               	and #$1f
  1531  0bc4 c909               	cmp #$09				;09, 29, 49, etc?
  1532  0bc6 d006               	bne .testx
  1533  0bc8 242d               	bit alarge				;16 bit?
  1534  0bca 3020               	bmi .is16
  1535  0bcc 1018               	bpl .is8
  1536                          .testx
  1537  0bce 68                 	pla
  1538  0bcf 48                 	pha
  1539  0bd0 c9a0               	cmp #$a0
  1540  0bd2 f00e               	beq .isx
  1541  0bd4 c9a2               	cmp #$a2
  1542  0bd6 f00a               	beq .isx
  1543  0bd8 c9c0               	cmp #$c0
  1544  0bda f006               	beq .isx
  1545  0bdc c9e0               	cmp #$e0
  1546  0bde f002               	beq .isx
  1547  0be0 68                 	pla						;made it here, not an accumulator or index instruction
  1548  0be1 60                 	rts
  1549                          .isx
  1550  0be2 242e               	bit xlarge
  1551  0be4 3006               	bmi .is16				;or else fall thru
  1552                          .is8
  1553  0be6 a902               	lda #$2
  1554  0be8 852f               	sta scratch1
  1555  0bea 68                 	pla
  1556  0beb 60                 	rts
  1557                          .is16
  1558  0bec a903               	lda #$3
  1559  0bee 852f               	sta scratch1
  1560  0bf0 68                 	pla
  1561  0bf1 60                 	rts
  1562                          	
  1563                          listamod
  1564  0bf2 4808               	!16 amod0			;$xx
  1565  0bf4 5b08               	!16 amod1			;($xx,X)
  1566  0bf6 9608               	!16 amod2			;x,S
  1567  0bf8 b308               	!16 amod3			;[$xx]
  1568  0bfa d908               	!16 amod4			;implied
  1569  0bfc da08               	!16 amod5			;#$xx (or #$yyxx)
  1570  0bfe 0509               	!16 amod6			;$yyxx
  1571  0c00 1d09               	!16 amod7			;$zzyyxx
  1572  0c02 4b09               	!16 amod8			;rel8
  1573  0c04 7809               	!16 amod9			;($xx),Y
  1574  0c06 b309               	!16 amoda			;($xx)
  1575  0c08 da09               	!16 amodb			;(xx,S),Y
  1576  0c0a 290a               	!16 amodc			;$xx,X
  1577  0c0c 500a               	!16 amodd			;[$xx],Y
  1578  0c0e 8b0a               	!16 amode			;$yyxx,X
  1579  0c10 b80a               	!16 amodf			;$yyxx,Y
  1580  0c12 e50a               	!16 amod10			;$zzyyxx,X
  1581  0c14 3b09               	!16 amod11			;rel16
  1582  0c16 180b               	!16 amod12			;($yyxx)
  1583  0c18 450b               	!16 amod13			;($yyxx,X)
  1584  0c1a 860b               	!16 amod14			;$xx,Y
  1585  0c1c 3a0f               	!16 amod15			;[$yyxx]
  1586  0c1e 570f               	!16 amod16			;$ss,$dd (MVN/MVP: source bank, destination bank)
  1587                          	
  1588                          mnemlenmode
  1589  0c20 40                 	!byte %01000000		;00 brk 2/$xx
  1590  0c21 41                 	!byte %01000001		;01 ora 2/($xx,x)
  1591  0c22 40                 	!byte %01000000		;02 cop 2/$xx
  1592  0c23 42                 	!byte %01000010		;03 ora 2/x,s
  1593  0c24 40                 	!byte %01000000		;04 tsb 2/$xx
  1594  0c25 40                 	!byte %01000000		;05 ora 2/$xx
  1595  0c26 40                 	!byte %01000000		;06 asl 2/$xx
  1596  0c27 43                 	!byte %01000011		;07 ora 2/[$xx]
  1597  0c28 24                 	!byte %00100100		;08 php 1
  1598  0c29 45                 	!byte %01000101		;09 ora 2/#imm
  1599  0c2a 24                 	!byte %00100100		;0a asl 1
  1600  0c2b 24                 	!byte %00100100		;0b phd 1
  1601  0c2c 66                 	!byte %01100110		;0c tsb 3/$yyxx
  1602  0c2d 66                 	!byte %01100110		;0d ora 3/$yyxx
  1603  0c2e 66                 	!byte %01100110		;0e asl 3/$yyxx
  1604  0c2f 87                 	!byte %10000111		;0f ora 4/$zzyyxx
  1605  0c30 48                 	!byte %01001000		;10 bpl 2/rel8
  1606  0c31 49                 	!byte %01001001		;11 ora 2/($xx),Y
  1607  0c32 4a                 	!byte %01001010		;12 ora 2/($xx)
  1608  0c33 4b                 	!byte %01001011		;13 ora 2/(x,s),Y
  1609  0c34 40                 	!byte %01000000		;14 trb 2/$xx
  1610  0c35 4c                 	!byte %01001100		;15 ora 2/$xx,X
  1611  0c36 4c                 	!byte %01001100		;16 asl 2/$xx,X
  1612  0c37 4d                 	!byte %01001101		;17 ora 2/[$xx],Y
  1613  0c38 24                 	!byte %00100100		;18 clc 1
  1614  0c39 6f                 	!byte %01101111		;19 ora 3/$yyxx,Y
  1615  0c3a 24                 	!byte %00100100		;1a inc 1
  1616  0c3b 24                 	!byte %00100100		;1b tcs 1
  1617  0c3c 66                 	!byte %01100110		;1c trb 3/$yyxx
  1618  0c3d 6e                 	!byte %01101110		;1d ora 3/$yyxx,X
  1619  0c3e 6e                 	!byte %01101110		;1e asl 3/$yyxx,X
  1620  0c3f 90                 	!byte %10010000		;1f ora 4/$zzyyxx,X
  1621  0c40 66                 	!byte %01100110		;20 jsr 3/$yyxx
  1622  0c41 41                 	!byte %01000001		;21 and 2/($xx,x)
  1623  0c42 87                 	!byte %10000111		;22 jsl 4/$zzyyxx
  1624  0c43 42                 	!byte %01000010		;23 and 2/x,s
  1625  0c44 40                 	!byte %01000000		;24 bit 2/$xx
  1626  0c45 40                 	!byte %01000000		;25 and 2/$xx
  1627  0c46 40                 	!byte %01000000		;26 rol 2/$xx
  1628  0c47 43                 	!byte %01000011		;27 and 2/[$xx]
  1629  0c48 24                 	!byte %00100100		;28 plp 1
  1630  0c49 45                 	!byte %01000101		;29 and 2/#imm
  1631  0c4a 24                 	!byte %00100100		;2a rol 1
  1632  0c4b 24                 	!byte %00100100		;2b pld 1
  1633  0c4c 66                 	!byte %01100110		;2c bit 3/$yyxx
  1634  0c4d 66                 	!byte %01100110		;2d and 3/$yyxx
  1635  0c4e 66                 	!byte %01100110		;2e rol 3/$yyxx
  1636  0c4f 87                 	!byte %10000111		;2f and 4/$zzyyxx
  1637  0c50 48                 	!byte %01001000		;30 bmi 2/rel8
  1638  0c51 49                 	!byte %01001001		;31 and 2/($xx),Y
  1639  0c52 4a                 	!byte %01001010		;32 and 2/($xx)
  1640  0c53 4b                 	!byte %01001011		;33 and 2/(x,s),Y
  1641  0c54 4c                 	!byte %01001100		;34 bit 2/$xx,X
  1642  0c55 4c                 	!byte %01001100		;35 and 2/$xx,X
  1643  0c56 4c                 	!byte %01001100		;36 rol 2/$xx,X
  1644  0c57 4d                 	!byte %01001101		;37 and 2/[$xx],Y
  1645  0c58 24                 	!byte %00100100		;38 sec 1
  1646  0c59 6f                 	!byte %01101111		;39 and 3/$yyxx,Y
  1647  0c5a 24                 	!byte %00100100		;3a dec 1
  1648  0c5b 24                 	!byte %00100100		;3b tsc 1
  1649  0c5c 6e                 	!byte %01101110		;3c bit 3/$yyxx,X
  1650  0c5d 6e                 	!byte %01101110		;3d and 3/$yyxx,X
  1651  0c5e 6e                 	!byte %01101110		;3e rol 3/$yyxx,X
  1652  0c5f 90                 	!byte %10010000		;3f and 4/$zzyyxx,X
  1653  0c60 24                 	!byte %00100100		;40 rti 1
  1654  0c61 41                 	!byte %01000001		;41 eor 2/($xx,x)
  1655  0c62 40                 	!byte %01000000		;42 wdm 2/$00
  1656  0c63 42                 	!byte %01000010		;43 eor 2/x,s
  1657  0c64 76                 	!byte %01110110		;44 mvp 3/$ss,$dd
  1658  0c65 40                 	!byte %01000000		;45 eor 2/$xx
  1659  0c66 40                 	!byte %01000000		;46 lsr 2/$xx
  1660  0c67 43                 	!byte %01000011		;47 eor 2/[$xx]
  1661  0c68 24                 	!byte %00100100		;48 pha 1
  1662  0c69 45                 	!byte %01000101		;49 eor 2/#imm
  1663  0c6a 24                 	!byte %00100100		;4a lsr 1
  1664  0c6b 24                 	!byte %00100100		;4b phk 1
  1665  0c6c 66                 	!byte %01100110		;4c jmp 3/$yyxx
  1666  0c6d 66                 	!byte %01100110		;4d eor 3/$yyxx
  1667  0c6e 66                 	!byte %01100110		;4e lsr 3/$yyxx
  1668  0c6f 87                 	!byte %10000111		;4f eor 4/$zzyyxx
  1669  0c70 48                 	!byte %01001000		;50 bvc 2/rel8
  1670  0c71 49                 	!byte %01001001		;51 eor 2/($xx),Y
  1671  0c72 4a                 	!byte %01001010		;52 eor 2/($xx)
  1672  0c73 4b                 	!byte %01001011		;53 eor 2/(x,s),Y
  1673  0c74 76                 	!byte %01110110		;54 mvn 3/$ss,$dd
  1674  0c75 4c                 	!byte %01001100		;55 eor 2/$xx,X
  1675  0c76 4c                 	!byte %01001100		;56 lsr 2/$xx,X
  1676  0c77 4d                 	!byte %01001101		;57 eor 2/[$xx],Y
  1677  0c78 24                 	!byte %00100100		;58 cli 1
  1678  0c79 6f                 	!byte %01101111		;59 eor 3/$yyxx,Y
  1679  0c7a 24                 	!byte %00100100		;5a phy 1
  1680  0c7b 24                 	!byte %00100100		;5b tcd 1
  1681  0c7c 87                 	!byte %10000111		;5c jml 4/$zzyyxx
  1682  0c7d 6e                 	!byte %01101110		;5d eor 3/$yyxx,X
  1683  0c7e 6e                 	!byte %01101110		;5e lsr 3/$yyxx,X
  1684  0c7f 90                 	!byte %10010000		;5f eor 4/$zzyyxx,X
  1685  0c80 24                 	!byte %00100100		;60 rts
  1686  0c81 41                 	!byte %01000001		;61 adc 2/($xx,x)
  1687  0c82 71                 	!byte %01110001		;62 per 3/rel16
  1688  0c83 42                 	!byte %01000010		;63 adc 2/x,s
  1689  0c84 40                 	!byte %01000000		;64 stz 2/$xx
  1690  0c85 40                 	!byte %01000000		;65 adc 2/$xx
  1691  0c86 40                 	!byte %01000000		;66 ror 2/$xx
  1692  0c87 43                 	!byte %01000011		;67 adc 2/[$xx]
  1693  0c88 24                 	!byte %00100100		;68 pla 1
  1694  0c89 45                 	!byte %01000101		;69 adc 2/#imm
  1695  0c8a 24                 	!byte %00100100		;6a ror 1
  1696  0c8b 24                 	!byte %00100100		;6b rtl 1
  1697  0c8c 72                 	!byte %01110010		;6c jmp 3/($yyxx)
  1698  0c8d 66                 	!byte %01100110		;6d adc 3/$yyxx
  1699  0c8e 66                 	!byte %01100110		;6e ror 3/$yyxx
  1700  0c8f 87                 	!byte %10000111		;6f adc 4/$zzyyxx
  1701  0c90 48                 	!byte %01001000		;70 bvs 2/rel8
  1702  0c91 49                 	!byte %01001001		;71 adc 2/($xx),Y
  1703  0c92 4a                 	!byte %01001010		;72 adc 2/($xx)
  1704  0c93 4b                 	!byte %01001011		;73 adc 2/(x,s),Y
  1705  0c94 4c                 	!byte %01001100		;74 stz 2/$xx,X
  1706  0c95 4c                 	!byte %01001100		;75 adc 2/$xx,X
  1707  0c96 4c                 	!byte %01001100		;76 ror 2/$xx,X
  1708  0c97 4d                 	!byte %01001101		;77 adc 2/[$xx],Y
  1709  0c98 24                 	!byte %00100100		;78 sei 1
  1710  0c99 6f                 	!byte %01101111		;79 adc 3/$yyxx,Y
  1711  0c9a 24                 	!byte %00100100		;7a ply 1
  1712  0c9b 24                 	!byte %00100100		;7b tdc 1
  1713  0c9c 73                 	!byte %01110011		;7c jmp 3/($yyxx,X)
  1714  0c9d 6e                 	!byte %01101110		;7d adc 3/$yyxx,X
  1715  0c9e 6e                 	!byte %01101110		;7e lsr 3/$yyxx,X
  1716  0c9f 90                 	!byte %10010000		;7f adc 4/$zzyyxx,X
  1717  0ca0 48                 	!byte %01001000		;80 bra 2/rel8
  1718  0ca1 41                 	!byte %01000001		;81 sta 2/($xx,x)
  1719  0ca2 71                 	!byte %01110001		;82 brl 3/rel16
  1720  0ca3 42                 	!byte %01000010		;83 sta 2/x,s
  1721  0ca4 40                 	!byte %01000000		;84 sty 2/$xx
  1722  0ca5 40                 	!byte %01000000		;85 sta 2/$xx
  1723  0ca6 40                 	!byte %01000000		;86 stx 2/$xx
  1724  0ca7 43                 	!byte %01000011		;87 sta 2/[$xx]
  1725  0ca8 24                 	!byte %00100100		;88 dey 1
  1726  0ca9 45                 	!byte %01000101		;89 bit 2/#imm
  1727  0caa 24                 	!byte %00100100		;8a txa 1
  1728  0cab 24                 	!byte %00100100		;8b phb 1
  1729  0cac 66                 	!byte %01100110		;8c sty 3/$yyxx
  1730  0cad 66                 	!byte %01100110		;8d sta 3/$yyxx
  1731  0cae 66                 	!byte %01100110		;8e stx 3/$yyxx
  1732  0caf 87                 	!byte %10000111		;8f sta 4/$zzyyxx
  1733  0cb0 48                 	!byte %01001000		;90 bcc 2/rel8
  1734  0cb1 49                 	!byte %01001001		;91 sta 2/($xx),Y
  1735  0cb2 4a                 	!byte %01001010		;92 sta 2/($xx)
  1736  0cb3 4b                 	!byte %01001011		;93 sta 2/(x,s),Y
  1737  0cb4 4c                 	!byte %01001100		;94 sty 2/$xx,X
  1738  0cb5 4c                 	!byte %01001100		;95 sta 2/$xx,X
  1739  0cb6 54                 	!byte %01010100		;96 stx 2/$xx,Y
  1740  0cb7 4d                 	!byte %01001101		;97 sta 2/[$xx],Y
  1741  0cb8 24                 	!byte %00100100		;98 txa 1
  1742  0cb9 6f                 	!byte %01101111		;99 sta 3/$yyxx,Y
  1743  0cba 24                 	!byte %00100100		;9a txs 1
  1744  0cbb 24                 	!byte %00100100		;9b txy 1
  1745  0cbc 66                 	!byte %01100110		;9c stz 3/$yyxx
  1746  0cbd 6e                 	!byte %01101110		;9d sta 3/$yyxx,X
  1747  0cbe 6e                 	!byte %01101110		;9e stz 3/$yyxx,X
  1748  0cbf 90                 	!byte %10010000		;9f sta 4/$zzyyxx,X
  1749  0cc0 45                 	!byte %01000101		;a0 ldy 2/#imm
  1750  0cc1 41                 	!byte %01000001		;a1 lda 2/($xx,x)
  1751  0cc2 45                 	!byte %01000101		;a2 ldx 2/#imm
  1752  0cc3 42                 	!byte %01000010		;a3 lda 2/x,s
  1753  0cc4 40                 	!byte %01000000		;a4 ldy 2/$xx
  1754  0cc5 40                 	!byte %01000000		;a5 sta 2/$xx
  1755  0cc6 40                 	!byte %01000000		;a6 ldx 2/$xx
  1756  0cc7 43                 	!byte %01000011		;a7 lda 2/[$xx]
  1757  0cc8 24                 	!byte %00100100		;a8 tay 1
  1758  0cc9 45                 	!byte %01000101		;a9 lda 2/#imm
  1759  0cca 24                 	!byte %00100100		;aa tax 1
  1760  0ccb 24                 	!byte %00100100		;ab plb 1
  1761  0ccc 66                 	!byte %01100110		;ac ldy 3/$yyxx
  1762  0ccd 66                 	!byte %01100110		;ad lda 3/$yyxx
  1763  0cce 66                 	!byte %01100110		;ae ldx 3/$yyxx
  1764  0ccf 87                 	!byte %10000111		;af lda 4/$zzyyxx
  1765  0cd0 48                 	!byte %01001000		;b0 bcs 2/rel8
  1766  0cd1 49                 	!byte %01001001		;b1 lda 2/($xx),Y
  1767  0cd2 4a                 	!byte %01001010		;b2 lda 2/($xx)
  1768  0cd3 4b                 	!byte %01001011		;b3 lda 2/(x,s),Y
  1769  0cd4 4c                 	!byte %01001100		;b4 ldy 2/$xx,X
  1770  0cd5 4c                 	!byte %01001100		;b5 lda 2/$xx,X
  1771  0cd6 54                 	!byte %01010100		;b6 ldx 2/$xx,Y
  1772  0cd7 4d                 	!byte %01001101		;b7 lda 2/[$xx],Y
  1773  0cd8 24                 	!byte %00100100		;b8 clv 1
  1774  0cd9 6f                 	!byte %01101111		;b9 lda 3/$yyxx,Y
  1775  0cda 24                 	!byte %00100100		;ba tsx 1
  1776  0cdb 24                 	!byte %00100100		;bb tyx 1
  1777  0cdc 6e                 	!byte %01101110		;bc ldy 3/$yyxx,X
  1778  0cdd 6e                 	!byte %01101110		;bd lda 3/$yyxx,X
  1779  0cde 6f                 	!byte %01101111		;be ldx 3/$yyxx,Y
  1780  0cdf 90                 	!byte %10010000		;bf lda 4/$zzyyxx,X
  1781  0ce0 45                 	!byte %01000101		;c0 cpy 2/#imm
  1782  0ce1 41                 	!byte %01000001		;c1 cmp 2/($xx,x)
  1783  0ce2 45                 	!byte %01000101		;c2 rep 2/#imm
  1784  0ce3 42                 	!byte %01000010		;c3 cmp 2/x,s
  1785  0ce4 40                 	!byte %01000000		;c4 cpx 2/$xx
  1786  0ce5 40                 	!byte %01000000		;c5 cmp 2/$xx
  1787  0ce6 40                 	!byte %01000000		;c6 dec 2/$xx
  1788  0ce7 43                 	!byte %01000011		;c7 cmp 2/[$xx]
  1789  0ce8 24                 	!byte %00100100		;c8 iny 1
  1790  0ce9 45                 	!byte %01000101		;c9 cmp 2/#imm
  1791  0cea 24                 	!byte %00100100		;ca dex 1
  1792  0ceb 24                 	!byte %00100100		;cb wai 1
  1793  0cec 66                 	!byte %01100110		;cc cpy 3/$yyxx
  1794  0ced 66                 	!byte %01100110		;cd cmp 3/$yyxx
  1795  0cee 66                 	!byte %01100110		;ce dec 3/$yyxx
  1796  0cef 87                 	!byte %10000111		;cf cmp 4/$zzyyxx
  1797  0cf0 48                 	!byte %01001000		;d0 bne 2/rel8
  1798  0cf1 49                 	!byte %01001001		;d1 cmp 2/($xx),Y
  1799  0cf2 4a                 	!byte %01001010		;d2 cmp 2/($xx)
  1800  0cf3 4b                 	!byte %01001011		;d3 cmp 2/(x,s),Y
  1801  0cf4 4a                 	!byte %01001010		;d4 pei 2/($xx)
  1802  0cf5 4c                 	!byte %01001100		;d5 cmp 2/$xx,X
  1803  0cf6 4c                 	!byte %01001100		;d6 dec 2/$xx,X
  1804  0cf7 4d                 	!byte %01001101		;d7 cmp 2/[$xx],Y
  1805  0cf8 24                 	!byte %00100100		;d8 cld 1
  1806  0cf9 6f                 	!byte %01101111		;d9 cmp 3/$yyxx,Y
  1807  0cfa 24                 	!byte %00100100		;da phx 1
  1808  0cfb 24                 	!byte %00100100		;db stp 1
  1809  0cfc 75                 	!byte %01110101		;dc jml 3/[$yyxx]
  1810  0cfd 6e                 	!byte %01101110		;dd cmp 3/$yyxx,X
  1811  0cfe 6e                 	!byte %01101110		;de dec 3/$yyxx,X
  1812  0cff 90                 	!byte %10010000		;df cmp 4/$zzyyxx,X
  1813  0d00 45                 	!byte %01000101		;e0 cpx 2/#imm
  1814  0d01 41                 	!byte %01000001		;e1 sbc 2/($xx,x)
  1815  0d02 45                 	!byte %01000101		;e2 sep 2/#imm
  1816  0d03 42                 	!byte %01000010		;e3 sbc 2/x,s
  1817  0d04 40                 	!byte %01000000		;e4 cpx 2/$xx
  1818  0d05 40                 	!byte %01000000		;e5 sbc 2/$xx
  1819  0d06 40                 	!byte %01000000		;e6 inc 2/$xx
  1820  0d07 43                 	!byte %01000011		;e7 sbc 2/[$xx]
  1821  0d08 24                 	!byte %00100100		;e8 inx 1
  1822  0d09 45                 	!byte %01000101		;e9 sbc 2/#imm
  1823  0d0a 24                 	!byte %00100100		;ea nop 1
  1824  0d0b 24                 	!byte %00100100		;eb xba 1
  1825  0d0c 66                 	!byte %01100110		;ec cpx 3/$yyxx
  1826  0d0d 66                 	!byte %01100110		;ed sbc 3/$yyxx
  1827  0d0e 66                 	!byte %01100110		;ee inc 3/$yyxx
  1828  0d0f 87                 	!byte %10000111		;ef sbc 4/$zzyyxx
  1829  0d10 48                 	!byte %01001000		;f0 beq 2/rel8
  1830  0d11 49                 	!byte %01001001		;f1 sbc 2/($xx),Y
  1831  0d12 4a                 	!byte %01001010		;f2 sbc 2/($xx)
  1832  0d13 4b                 	!byte %01001011		;f3 sbc 2/(x,s),Y
  1833  0d14 66                 	!byte %01100110		;f4 pea 3/$yyxx
  1834  0d15 4c                 	!byte %01001100		;f5 sbc 2/$xx,X
  1835  0d16 4c                 	!byte %01001100		;f6 inc 2/$xx,X
  1836  0d17 4d                 	!byte %01001101		;f7 sbc 2/[$xx],Y
  1837  0d18 24                 	!byte %00100100		;f8 sed 1
  1838  0d19 6f                 	!byte %01101111		;f9 sbc 3/$yyxx,Y
  1839  0d1a 24                 	!byte %00100100		;fa plx 1
  1840  0d1b 24                 	!byte %00100100		;fb xce 1
  1841  0d1c 73                 	!byte %01110011		;fc jsr 3/($yyxx)
  1842  0d1d 6e                 	!byte %01101110		;fd sbc 3/$yyxx,X
  1843  0d1e 6e                 	!byte %01101110		;fe inc 3/$yyxx,X
  1844  0d1f 90                 	!byte %10010000		;ff sbc 4/$zzyyxx,X
  1845                          mnemlist
  1846  0d20 00                 	!byte $00			;00 brk
  1847  0d21 02                 	!byte $02			;01 ora
  1848  0d22 01                 	!byte $01			;02 cop
  1849  0d23 02                 	!byte $02			;03 ora
  1850  0d24 03                 	!byte $03			;04 tsb
  1851  0d25 02                 	!byte $02			;05 ora
  1852  0d26 04                 	!byte $04			;06 asl
  1853  0d27 02                 	!byte $02			;07 ora
  1854  0d28 05                 	!byte $05			;08 php
  1855  0d29 02                 	!byte $02			;09 ora
  1856  0d2a 04                 	!byte $04			;0a asl
  1857  0d2b 06                 	!byte $06			;0b phd
  1858  0d2c 03                 	!byte $03			;0c tsb
  1859  0d2d 02                 	!byte $02			;0d ora
  1860  0d2e 04                 	!byte $04			;0e asl
  1861  0d2f 02                 	!byte $02			;0f ora
  1862  0d30 07                 	!byte $07			;10 bpl
  1863  0d31 02                 	!byte $02			;11 ora
  1864  0d32 02                 	!byte $02			;12 ora
  1865  0d33 02                 	!byte $02			;13 ora
  1866  0d34 08                 	!byte $08			;14 trb
  1867  0d35 02                 	!byte $02			;15 ora
  1868  0d36 04                 	!byte $04			;16 asl
  1869  0d37 02                 	!byte $02			;17 ora
  1870  0d38 09                 	!byte $09			;18 clc
  1871  0d39 02                 	!byte $02			;19 ora
  1872  0d3a 0a                 	!byte $0a			;1a inc
  1873  0d3b 0b                 	!byte $0b			;1b tcs
  1874  0d3c 08                 	!byte $08			;1c trb
  1875  0d3d 02                 	!byte $02			;1d ora
  1876  0d3e 04                 	!byte $04			;1e asl
  1877  0d3f 02                 	!byte $02			;1f ora
  1878  0d40 0d                 	!byte $0d			;20 jsr
  1879  0d41 0c                 	!byte $0c			;21 and
  1880  0d42 0e                 	!byte $0e			;22 jsl
  1881  0d43 0c                 	!byte $0c			;23 and
  1882  0d44 10                 	!byte $10			;24 bit
  1883  0d45 0c                 	!byte $0c			;25 and
  1884  0d46 11                 	!byte $11			;26 rol
  1885  0d47 0c                 	!byte $0c			;27 and
  1886  0d48 12                 	!byte $12			;28 plp
  1887  0d49 0c                 	!byte $0c			;29 and
  1888  0d4a 11                 	!byte $11			;2a rol
  1889  0d4b 13                 	!byte $13			;2b pld
  1890  0d4c 10                 	!byte $10			;2c bit
  1891  0d4d 0c                 	!byte $0c			;2d and
  1892  0d4e 11                 	!byte $11			;2e rol
  1893  0d4f 0c                 	!byte $0c			;2f and
  1894  0d50 14                 	!byte $14			;30 bmi
  1895  0d51 0c                 	!byte $0c			;31 and
  1896  0d52 0c                 	!byte $0c			;32 and
  1897  0d53 0c                 	!byte $0c			;33 and
  1898  0d54 10                 	!byte $10			;34 bit
  1899  0d55 0c                 	!byte $0c			;35 and
  1900  0d56 11                 	!byte $11			;36 rol
  1901  0d57 0c                 	!byte $0c			;37 and
  1902  0d58 15                 	!byte $15			;38 sec
  1903  0d59 0c                 	!byte $0c			;39 and
  1904  0d5a 0f                 	!byte $0f			;3a dec
  1905  0d5b 16                 	!byte $16			;3b tsc
  1906  0d5c 10                 	!byte $10			;3c bit
  1907  0d5d 0c                 	!byte $0c			;3d and
  1908  0d5e 11                 	!byte $11			;3e rol
  1909  0d5f 0c                 	!byte $0c			;3f and
  1910  0d60 17                 	!byte $17			;40 rti
  1911  0d61 18                 	!byte $18			;41 eor
  1912  0d62 19                 	!byte $19			;42 wdm
  1913  0d63 18                 	!byte $18			;43 eor
  1914  0d64 5c                 	!byte $5c			;44 mvp
  1915  0d65 18                 	!byte $18			;45 eor
  1916  0d66 1a                 	!byte $1a			;46 lsr
  1917  0d67 18                 	!byte $18			;47 eor
  1918  0d68 1b                 	!byte $1b			;48 pha
  1919  0d69 18                 	!byte $18			;49 eor
  1920  0d6a 1a                 	!byte $1a			;4a lsr
  1921  0d6b 1c                 	!byte $1c			;4b phk
  1922  0d6c 1d                 	!byte $1d			;4c jmp
  1923  0d6d 18                 	!byte $18			;4d eor
  1924  0d6e 1a                 	!byte $1a			;4e lsr
  1925  0d6f 18                 	!byte $18			;4f eor
  1926  0d70 1e                 	!byte $1e			;50 bvc
  1927  0d71 18                 	!byte $18			;51 eor
  1928  0d72 18                 	!byte $18			;52 eor
  1929  0d73 18                 	!byte $18			;53 eor
  1930  0d74 5d                 	!byte $5d			;54 mvn
  1931  0d75 18                 	!byte $18			;55 eor
  1932  0d76 1a                 	!byte $1a			;56 lsr
  1933  0d77 18                 	!byte $18			;57 eor
  1934  0d78 1f                 	!byte $1f			;58 cli
  1935  0d79 18                 	!byte $18			;59 eor
  1936  0d7a 20                 	!byte $20			;5a phy
  1937  0d7b 21                 	!byte $21			;5b tcd
  1938  0d7c 22                 	!byte $22			;5c jml
  1939  0d7d 18                 	!byte $18			;5d eor
  1940  0d7e 1a                 	!byte $1a			;5e lsr
  1941  0d7f 18                 	!byte $18			;5f eor
  1942  0d80 23                 	!byte $23			;60 rts
  1943  0d81 24                 	!byte $24			;61 adc
  1944  0d82 25                 	!byte $25			;62 per
  1945  0d83 24                 	!byte $24			;63 adc
  1946  0d84 26                 	!byte $26			;64 stz
  1947  0d85 24                 	!byte $24			;65 adc
  1948  0d86 27                 	!byte $27			;66 ror
  1949  0d87 24                 	!byte $24			;67 adc
  1950  0d88 28                 	!byte $28			;68 pla
  1951  0d89 24                 	!byte $24			;69 adc
  1952  0d8a 27                 	!byte $27			;6a ror
  1953  0d8b 29                 	!byte $29			;6b rtl
  1954  0d8c 1d                 	!byte $1d			;6c jmp
  1955  0d8d 24                 	!byte $24			;6d adc
  1956  0d8e 27                 	!byte $27			;6e ror
  1957  0d8f 24                 	!byte $24			;6f adc
  1958  0d90 2a                 	!byte $2a			;70 bvs
  1959  0d91 24                 	!byte $24			;71 adc
  1960  0d92 24                 	!byte $24			;72 adc
  1961  0d93 24                 	!byte $24			;73 adc
  1962  0d94 26                 	!byte $26			;74 stz
  1963  0d95 24                 	!byte $24			;75 adc
  1964  0d96 27                 	!byte $27			;76 ror
  1965  0d97 24                 	!byte $24			;77 adc
  1966  0d98 2b                 	!byte $2b			;78 sei
  1967  0d99 24                 	!byte $24			;79 adc
  1968  0d9a 2c                 	!byte $2c			;7a ply
  1969  0d9b 2d                 	!byte $2d			;7b tdc
  1970  0d9c 1d                 	!byte $1d			;7c jmp
  1971  0d9d 24                 	!byte $24			;7d adc
  1972  0d9e 27                 	!byte $27			;7e ror
  1973  0d9f 24                 	!byte $24			;7f adc
  1974  0da0 2e                 	!byte $2e			;80 bra
  1975  0da1 2f                 	!byte $2f			;81 sta
  1976  0da2 30                 	!byte $30			;82 brl
  1977  0da3 2f                 	!byte $2f			;83 sta
  1978  0da4 31                 	!byte $31			;84 sty
  1979  0da5 2f                 	!byte $2f			;85 sta
  1980  0da6 32                 	!byte $32			;86 stx
  1981  0da7 2f                 	!byte $2f			;87 sta
  1982  0da8 33                 	!byte $33			;88 dey
  1983  0da9 10                 	!byte $10			;89 bit
  1984  0daa 34                 	!byte $34			;8a txa
  1985  0dab 35                 	!byte $35			;8b phb
  1986  0dac 31                 	!byte $31			;8c sty
  1987  0dad 2f                 	!byte $2f			;8d sta
  1988  0dae 32                 	!byte $32			;8e stx
  1989  0daf 2f                 	!byte $2f			;8f sta
  1990  0db0 36                 	!byte $36			;90 bcc
  1991  0db1 2f                 	!byte $2f			;91 sta
  1992  0db2 2f                 	!byte $2f			;92 sta
  1993  0db3 2f                 	!byte $2f			;93 sta
  1994  0db4 31                 	!byte $31			;94 sty
  1995  0db5 2f                 	!byte $2f			;95 sta
  1996  0db6 32                 	!byte $32			;96 stx
  1997  0db7 2f                 	!byte $2f			;97 sta
  1998  0db8 37                 	!byte $37			;98 tya
  1999  0db9 2f                 	!byte $2f			;99 sta
  2000  0dba 38                 	!byte $38			;9a txs
  2001  0dbb 39                 	!byte $39			;9b txy
  2002  0dbc 26                 	!byte $26			;9c stz
  2003  0dbd 2f                 	!byte $2f			;9d sta
  2004  0dbe 26                 	!byte $26			;9e stz
  2005  0dbf 2f                 	!byte $2f			;9f sta
  2006  0dc0 3c                 	!byte $3c			;a0 ldy
  2007  0dc1 3a                 	!byte $3a			;a1 lda
  2008  0dc2 3b                 	!byte $3b			;a2 ldx
  2009  0dc3 3a                 	!byte $3a			;a3 lda
  2010  0dc4 3c                 	!byte $3c			;a4 ldy
  2011  0dc5 3a                 	!byte $3a			;a5 lda
  2012  0dc6 3b                 	!byte $3b			;a6 ldx
  2013  0dc7 3a                 	!byte $3a			;a7 lda
  2014  0dc8 3d                 	!byte $3d			;a8 tay
  2015  0dc9 3a                 	!byte $3a			;a9 lda
  2016  0dca 3e                 	!byte $3e			;aa tax
  2017  0dcb 3f                 	!byte $3f			;ab plb
  2018  0dcc 3c                 	!byte $3c			;ac ldy
  2019  0dcd 3a                 	!byte $3a			;ad lda
  2020  0dce 3b                 	!byte $3b			;ae ldx
  2021  0dcf 3a                 	!byte $3a			;af lda
  2022  0dd0 40                 	!byte $40			;b0 bcs
  2023  0dd1 3a                 	!byte $3a			;b1 lda
  2024  0dd2 3a                 	!byte $3a			;b2 lda
  2025  0dd3 3a                 	!byte $3a			;b3 lda
  2026  0dd4 3c                 	!byte $3c			;b4 ldy
  2027  0dd5 3a                 	!byte $3a			;b5 lda
  2028  0dd6 3b                 	!byte $3b			;b6 ldx
  2029  0dd7 3a                 	!byte $3a			;b7 lda
  2030  0dd8 41                 	!byte $41			;b8 clv
  2031  0dd9 3a                 	!byte $3a			;b9 lda
  2032  0dda 42                 	!byte $42			;ba tsx
  2033  0ddb 43                 	!byte $43			;bb tyx
  2034  0ddc 3c                 	!byte $3c			;bc ldy
  2035  0ddd 3a                 	!byte $3a			;bd lda
  2036  0dde 3b                 	!byte $3b			;be ldx
  2037  0ddf 3a                 	!byte $3a			;bf lda
  2038  0de0 46                 	!byte $46			;c0 cpy
  2039  0de1 44                 	!byte $44			;c1 cmp
  2040  0de2 47                 	!byte $47			;c2 rep
  2041  0de3 44                 	!byte $44			;c3 cmp
  2042  0de4 46                 	!byte $46			;c4 cpy
  2043  0de5 44                 	!byte $44			;c5 cmp
  2044  0de6 48                 	!byte $48			;c6 dec
  2045  0de7 44                 	!byte $44			;c7 cmp
  2046  0de8 49                 	!byte $49			;c8 iny
  2047  0de9 44                 	!byte $44			;c9 cmp
  2048  0dea 4a                 	!byte $4a			;ca dex
  2049  0deb 4b                 	!byte $4b			;cb wai
  2050  0dec 46                 	!byte $46			;cc cpy
  2051  0ded 44                 	!byte $44			;cd cmp
  2052  0dee 48                 	!byte $48			;ce dec
  2053  0def 44                 	!byte $44			;cf cmp
  2054  0df0 4c                 	!byte $4c			;d0 bne
  2055  0df1 44                 	!byte $44			;d1 cmp
  2056  0df2 44                 	!byte $44			;d2 cmp
  2057  0df3 44                 	!byte $44			;d3 cmp
  2058  0df4 4d                 	!byte $4d			;d4 pei
  2059  0df5 44                 	!byte $44			;d5 cmp
  2060  0df6 48                 	!byte $48			;d6 dec
  2061  0df7 44                 	!byte $44			;d7 cmp
  2062  0df8 4e                 	!byte $4e			;d8 cld
  2063  0df9 44                 	!byte $44			;d9 cmp
  2064  0dfa 4f                 	!byte $4f			;da phx
  2065  0dfb 50                 	!byte $50			;db stp
  2066  0dfc 22                 	!byte $22			;dc jml
  2067  0dfd 44                 	!byte $44			;dd cmp
  2068  0dfe 48                 	!byte $48			;de dec
  2069  0dff 44                 	!byte $44			;df cmp
  2070  0e00 51                 	!byte $51			;e0 cpx
  2071  0e01 45                 	!byte $45			;e1 sbc
  2072  0e02 52                 	!byte $52			;e2 sep
  2073  0e03 45                 	!byte $45			;e3 sbc
  2074  0e04 51                 	!byte $51			;e4 cpx
  2075  0e05 45                 	!byte $45			;e5 sbc
  2076  0e06 53                 	!byte $53			;e6 inc
  2077  0e07 45                 	!byte $45			;e7 sbc
  2078  0e08 54                 	!byte $54			;e8 inx
  2079  0e09 45                 	!byte $45			;e9 sbc
  2080  0e0a 55                 	!byte $55			;ea nop
  2081  0e0b 56                 	!byte $56			;eb xba
  2082  0e0c 51                 	!byte $51			;ec cpx
  2083  0e0d 45                 	!byte $45			;ed sbc
  2084  0e0e 53                 	!byte $53			;ee inc
  2085  0e0f 45                 	!byte $45			;ef sbc
  2086  0e10 57                 	!byte $57			;f0 beq
  2087  0e11 45                 	!byte $45			;f1 sbc
  2088  0e12 45                 	!byte $45			;f2 sbc
  2089  0e13 45                 	!byte $45			;f3 sbc
  2090  0e14 58                 	!byte $58			;f4 pea
  2091  0e15 45                 	!byte $45			;f5 sbc
  2092  0e16 53                 	!byte $53			;f6 inc
  2093  0e17 45                 	!byte $45			;f7 sbc
  2094  0e18 59                 	!byte $59			;f8 sed
  2095  0e19 45                 	!byte $45			;f9 sbc
  2096  0e1a 5a                 	!byte $5a			;fa plx
  2097  0e1b 5b                 	!byte $5b			;fb xce
  2098  0e1c 0d                 	!byte $0d			;fc jsr
  2099  0e1d 45                 	!byte $45			;fd sbc
  2100  0e1e 53                 	!byte $53			;fe inc
  2101  0e1f 45                 	!byte $45			;ff sbc
  2102                          mnems
  2103  0e20 42524b             	!tx "BRK"			;0
  2104  0e23 434f50             	!tx "COP"			;1
  2105  0e26 4f5241             	!tx "ORA"			;2
  2106  0e29 545342             	!tx "TSB"			;3
  2107  0e2c 41534c             	!tx "ASL"			;4
  2108  0e2f 504850             	!tx "PHP"			;5
  2109  0e32 504844             	!tx "PHD"			;6
  2110  0e35 42504c             	!tx "BPL"			;7
  2111  0e38 545242             	!tx "TRB"			;8
  2112  0e3b 434c43             	!tx "CLC"			;9
  2113  0e3e 494e43             	!tx "INC"			;a
  2114  0e41 544353             	!tx "TCS"			;b
  2115  0e44 414e44             	!tx "AND"			;c
  2116  0e47 4a5352             	!tx "JSR"			;d
  2117  0e4a 4a534c             	!tx "JSL"			;e
  2118  0e4d 444543             	!tx "DEC"			;f
  2119  0e50 424954             	!tx "BIT"			;10
  2120  0e53 524f4c             	!tx "ROL"			;11
  2121  0e56 504c50             	!tx "PLP"			;12
  2122  0e59 504c44             	!tx "PLD"			;13
  2123  0e5c 424d49             	!tx "BMI"			;14
  2124  0e5f 534543             	!tx "SEC"			;15
  2125  0e62 545343             	!tx "TSC"			;16
  2126  0e65 525449             	!tx "RTI"			;17
  2127  0e68 454f52             	!tx "EOR"			;18
  2128  0e6b 57444d             	!tx "WDM"			;19
  2129  0e6e 4c5352             	!tx "LSR"			;1a
  2130  0e71 504841             	!tx "PHA"			;1b
  2131  0e74 50484b             	!tx "PHK"			;1c
  2132  0e77 4a4d50             	!tx "JMP"			;1d
  2133  0e7a 425643             	!tx "BVC"			;1e
  2134  0e7d 434c49             	!tx "CLI"			;1f
  2135  0e80 504859             	!tx "PHY"			;20
  2136  0e83 544344             	!tx "TCD"			;21
  2137  0e86 4a4d4c             	!tx "JML"			;22
  2138  0e89 525453             	!tx "RTS"			;23
  2139  0e8c 414443             	!tx "ADC"			;24
  2140  0e8f 504552             	!tx "PER"			;25
  2141  0e92 53545a             	!tx "STZ"			;26
  2142  0e95 524f52             	!tx "ROR"			;27
  2143  0e98 504c41             	!tx "PLA"			;28
  2144  0e9b 52544c             	!tx "RTL"			;29
  2145  0e9e 425653             	!tx "BVS"			;2a
  2146  0ea1 534549             	!tx "SEI"			;2b
  2147  0ea4 504c59             	!tx "PLY"			;2c
  2148  0ea7 544443             	!tx "TDC"			;2d
  2149  0eaa 425241             	!tx "BRA"			;2e
  2150  0ead 535441             	!tx "STA"			;2f
  2151  0eb0 42524c             	!tx "BRL"			;30
  2152  0eb3 535459             	!tx "STY"			;31
  2153  0eb6 535458             	!tx "STX"			;32
  2154  0eb9 444559             	!tx "DEY"			;33
  2155  0ebc 545841             	!tx "TXA"			;34
  2156  0ebf 504842             	!tx "PHB"			;35
  2157  0ec2 424343             	!tx "BCC"			;36
  2158  0ec5 545941             	!tx "TYA"			;37
  2159  0ec8 545853             	!tx "TXS"			;38
  2160  0ecb 545859             	!tx "TXY"			;39
  2161  0ece 4c4441             	!tx "LDA"			;3a
  2162  0ed1 4c4458             	!tx "LDX"			;3b
  2163  0ed4 4c4459             	!tx "LDY"			;3c
  2164  0ed7 544159             	!tx "TAY"			;3d
  2165  0eda 544158             	!tx "TAX"			;3e
  2166  0edd 504c42             	!tx "PLB"			;3f
  2167  0ee0 424353             	!tx "BCS"			;40
  2168  0ee3 434c56             	!tx "CLV"			;41
  2169  0ee6 545358             	!tx "TSX"			;42
  2170  0ee9 545958             	!tx "TYX"			;43
  2171  0eec 434d50             	!tx "CMP"			;44
  2172  0eef 534243             	!tx "SBC"			;45
  2173  0ef2 435059             	!tx "CPY"			;46
  2174  0ef5 524550             	!tx "REP"			;47
  2175  0ef8 444543             	!tx "DEC"			;48
  2176  0efb 494e59             	!tx "INY"			;49
  2177  0efe 444558             	!tx "DEX"			;4a
  2178  0f01 574149             	!tx "WAI"			;4b
  2179  0f04 424e45             	!tx "BNE"			;4c
  2180  0f07 504549             	!tx "PEI"			;4d
  2181  0f0a 434c44             	!tx "CLD"			;4e
  2182  0f0d 504858             	!tx "PHX"			;4f
  2183  0f10 535450             	!tx "STP"			;50
  2184  0f13 435058             	!tx "CPX"			;51
  2185  0f16 534550             	!tx "SEP"			;52
  2186  0f19 494e43             	!tx "INC"			;53
  2187  0f1c 494e58             	!tx "INX"			;54
  2188  0f1f 4e4f50             	!tx "NOP"			;55
  2189  0f22 584241             	!tx "XBA"			;56
  2190  0f25 424551             	!tx "BEQ"			;57
  2191  0f28 504541             	!tx "PEA"			;58
  2192  0f2b 534544             	!tx "SED"			;59
  2193  0f2e 504c58             	!tx "PLX"			;5a
  2194  0f31 584345             	!tx "XCE"			;5b
  2195  0f34 4d5650             	!tx "MVP"			;5c
  2196  0f37 4d564e             	!tx "MVN"			;5d
  2197                          mnemsend
  2198                          
  2199                          amod15
  2200  0f3a a95b               	lda #'['
  2201  0f3c 20790f             	jsr prch
  2202  0f3f a924               	lda #'$'
  2203  0f41 20790f             	jsr prch
  2204  0f44 a00200             	ldy #$0002
  2205  0f47 b73a               	lda [mondump],y
  2206  0f49 20c506             	jsr prhex
  2207  0f4c 88                 	dey
  2208  0f4d b73a               	lda [mondump],y
  2209  0f4f 20c506             	jsr prhex
  2210  0f52 a95d               	lda #']'
  2211  0f54 4c790f             	jmp prch
  2212                          amod16
  2213  0f57 a924               	lda #'$'
  2214  0f59 20790f             	jsr prch
  2215  0f5c a00200             	ldy #$0002			;the source bank is the second operand byte
  2216  0f5f b73a               	lda [mondump],y
  2217  0f61 20c506             	jsr prhex
  2218  0f64 a92c               	lda #','
  2219  0f66 20790f             	jsr prch
  2220  0f69 a924               	lda #'$'
  2221  0f6b 20790f             	jsr prch
  2222  0f6e 88                 	dey
  2223  0f6f b73a               	lda [mondump],y
  2224  0f71 4cc506             	jmp prhex
  2225                          
  2226                          	!zone prch
  2227                          preq					;print the letter in A, then '='
  2228  0f74 20790f             	jsr prch
  2229  0f77 a93d               	lda #'='
  2230                          prch					;print the character in A
  2231  0f79 8f12fc1b           	sta IO_CON_CHAROUT
  2232  0f7d 8f13fc1b           	sta IO_CON_REGISTER
  2233  0f81 60                 	rts
  2234                          
  2235                          	!zone gethex24
  2236                          skipsp					;step over spaces in the line
  2237  0f82 a737               	lda [parseptr]
  2238  0f84 c920               	cmp #' '
  2239  0f86 d005               	bne .x
  2240  0f88 203c00             	jsr parse_getchar
  2241  0f8b 80f5               	bra skipsp
  2242                          .x
  2243  0f8d 60                 	rts
  2244                          
  2245                          expect					;is the character in A next (after spaces)? carry set and taken if so
  2246  0f8e 48                 	pha
  2247  0f8f 20820f             	jsr skipsp
  2248  0f92 68                 	pla
  2249  0f93 c737               	cmp [parseptr]
  2250  0f95 d005               	bne .no
  2251  0f97 203c00             	jsr parse_getchar
  2252  0f9a 38                 	sec
  2253  0f9b 60                 	rts
  2254                          .no
  2255  0f9c 18                 	clc
  2256  0f9d 60                 	rts
  2257                          
  2258                          need					;like expect, but if it isn't there, asmline fails
  2259  0f9e 208e0f             	jsr expect
  2260  0fa1 9007               	bcc fail
  2261  0fa3 60                 	rts
  2262                          needhex					;like gethex24, but if there's no number, asmline fails
  2263  0fa4 20ae0f             	jsr gethex24
  2264  0fa7 9001               	bcc fail
  2265  0fa9 60                 	rts
  2266                          fail					;return from asmline (via the caller's caller) with carry clear
  2267  0faa 68                 	pla
  2268  0fab 68                 	pla
  2269  0fac 18                 	clc
  2270  0fad 60                 	rts
  2271                          
  2272                          gethex24				;a hex number, optionally after a '$', up to 6 digits, into asmval
  2273  0fae 6410               	stz asmval			;with its digit count in asmdig. carry set if there was one
  2274  0fb0 6411               	stz asmval+1
  2275  0fb2 6412               	stz asmval+2
  2276  0fb4 6413               	stz asmdig
  2277  0fb6 20820f             	jsr skipsp
  2278  0fb9 a737               	lda [parseptr]
  2279  0fbb c924               	cmp #'$'
  2280  0fbd d003               	bne .l
  2281  0fbf 203c00             	jsr parse_getchar
  2282                          .l
  2283  0fc2 a513               	lda asmdig
  2284  0fc4 c906               	cmp #$06
  2285  0fc6 f02f               	beq .done
  2286  0fc8 a737               	lda [parseptr]
  2287  0fca c930               	cmp #'0'
  2288  0fcc 9029               	bcc .done
  2289  0fce c93a               	cmp #'9'+1
  2290  0fd0 900c               	bcc .dig
  2291  0fd2 c941               	cmp #'A'
  2292  0fd4 9021               	bcc .done
  2293  0fd6 c947               	cmp #'F'+1
  2294  0fd8 b01d               	bcs .done
  2295  0fda e936               	sbc #'A'-10-1			;(carry is clear)
  2296  0fdc 8002               	bra .add
  2297                          .dig
  2298  0fde e92f               	sbc #'0'-1			;(carry is clear)
  2299                          .add
  2300  0fe0 a20400             	ldx #$0004
  2301                          .sh
  2302  0fe3 0610               	asl asmval
  2303  0fe5 2611               	rol asmval+1
  2304  0fe7 2612               	rol asmval+2
  2305  0fe9 ca                 	dex
  2306  0fea d0f7               	bne .sh
  2307  0fec 0510               	ora asmval
  2308  0fee 8510               	sta asmval
  2309  0ff0 e613               	inc asmdig
  2310  0ff2 203c00             	jsr parse_getchar
  2311  0ff5 80cb               	bra .l
  2312                          .done
  2313  0ff7 a513               	lda asmdig
  2314  0ff9 c901               	cmp #$01			;carry set if we got a digit
  2315  0ffb 60                 	rts
  2316                          
  2317                          setaddr					;mondump = asmval; the bank too if it has more than 4 digits
  2318  0ffc a610               	ldx asmval
  2319  0ffe 863a               	stx mondump
  2320  1000 a513               	lda asmdig
  2321  1002 c905               	cmp #$05
  2322  1004 9004               	bcc .sx
  2323  1006 a512               	lda asmval+2
  2324  1008 853c               	sta mondump_h
  2325                          .sx
  2326  100a 60                 	rts
  2327                          
  2328                          	!zone gocmd
  2329                          gocmd					;G addr: JSL to addr (in the B bank unless it has 6 digits)
  2330  100b 20ae0f             	jsr gethex24
  2331  100e b003               	bcs .g1
  2332  1010 4cc703             	jmp monerror
  2333                          .g1
  2334  1013 a513               	lda asmdig
  2335  1015 c905               	cmp #$05
  2336  1017 b004               	bcs .g2
  2337  1019 a53c               	lda mondump_h
  2338  101b 8512               	sta asmval+2
  2339                          .g2
  2340  101d ba                 	tsx					;the program gets a stack in page 1, so it can switch
  2341  101e 8606               	stx gosave_s			;to emulation mode (which puts S there) and still return
  2342  1020 a2ff01             	ldx #$01ff
  2343  1023 9a                 	txs
  2344  1024 a512               	lda asmval+2			;the program starts with its own bank as the data bank,
  2345  1026 48                 	pha					;native mode, 8 bit A, 16 bit X/Y, direct page 0
  2346  1027 ab                 	plb
  2347  1028 2286101c           	jsl $1c0000 + .tramp
  2348  102c 08                 	php					;back from the program (by RTL), in whatever mode it left
  2349  102d 18                 	clc
  2350  102e fb                 	xce					;native again
  2351  102f c230               	rep #$30
  2352                          	!al
  2353                          	!rl
  2354  1031 48                 	pha
  2355  1032 f40000             	pea $0000
  2356  1035 2b                 	pld
  2357  1036 68                 	pla
  2358  1037 8508               	sta gosave_a
  2359  1039 860a               	stx gosave_x
  2360  103b 840c               	sty gosave_y
  2361  103d e220               	sep #$20
  2362                          	!as
  2363  103f 68                 	pla
  2364  1040 850e               	sta gosave_p
  2365  1042 a606               	ldx gosave_s			;the monitor's stack back
  2366  1044 9a                 	txs
  2367  1045 d8                 	cld
  2368  1046 4b                 	phk
  2369  1047 ab                 	plb
  2370  1048 a941               	lda #'A'
  2371  104a 20740f             	jsr preq
  2372  104d a608               	ldx gosave_a
  2373  104f 20bb06             	jsr prhex16
  2374  1052 a920               	lda #' '
  2375  1054 20790f             	jsr prch
  2376  1057 a958               	lda #'X'
  2377  1059 20740f             	jsr preq
  2378  105c a60a               	ldx gosave_x
  2379  105e 20bb06             	jsr prhex16
  2380  1061 a920               	lda #' '
  2381  1063 20790f             	jsr prch
  2382  1066 a959               	lda #'Y'
  2383  1068 20740f             	jsr preq
  2384  106b a60c               	ldx gosave_y
  2385  106d 20bb06             	jsr prhex16
  2386  1070 a920               	lda #' '
  2387  1072 20790f             	jsr prch
  2388  1075 a950               	lda #'P'
  2389  1077 20740f             	jsr preq
  2390  107a a50e               	lda gosave_p
  2391  107c 20c506             	jsr prhex
  2392  107f 8f17fc1b           	sta IO_CON_CR
  2393  1083 4c3304             	jmp moncmd
  2394                          .tramp
  2395  1086 dc                 	!byte $dc			;jml [asmval]
  2396  1087 1000               	!word asmval
  2397                          
  2398                          	!zone basiccmd
  2399                          monreenter				;back from BASIC: native, D = 0, the monitor's stack and banks
  2400  1089 18                 	clc
  2401  108a fb                 	xce
  2402  108b c230               	rep #$30
  2403                          	!al
  2404                          	!rl
  2405  108d a90000             	lda #$0000
  2406  1090 5b                 	tcd
  2407  1091 a2ffdf             	ldx #$dfff
  2408  1094 9a                 	txs
  2409  1095 e220               	sep #$20
  2410                          	!as
  2411  1097 4b                 	phk
  2412  1098 ab                 	plb
  2413  1099 20ea10             	jsr mliinstall
  2414  109c 4c3304             	jmp moncmd
  2415                          
  2416                          basiccmd				;Z: BASIC cold start, ZW: warm start (keeps the program)
  2417  109f a20000             	ldx #$0000
  2418                          .sig
  2419  10a2 bd081b             	lda basicbase+8,x		;is it there? "IMLBASIC" at +8
  2420  10a5 ddd110             	cmp .sigtxt,x
  2421  10a8 d017               	bne .none
  2422  10aa e8                 	inx
  2423  10ab e00800             	cpx #$0008
  2424  10ae d0f2               	bne .sig
  2425  10b0 20820f             	jsr skipsp
  2426  10b3 a737               	lda [parseptr]
  2427  10b5 c957               	cmp #'W'
  2428  10b7 f004               	beq .warm
  2429  10b9 5c001b1c           	jml $1c0000 + basicbase
  2430                          .warm
  2431  10bd 5c041b1c           	jml $1c0000 + basicbase + 4
  2432                          .none
  2433  10c1 a2d910             	ldx #.nobasic
  2434  10c4 863d               	stx dpla
  2435  10c6 a91c               	lda #$1c
  2436  10c8 853f               	sta dpla_h
  2437  10ca 2211161c           	jsl l_prcdpla
  2438  10ce 4c3304             	jmp moncmd
  2439                          .sigtxt
  2440  10d1 494d4c4241534943   	!tx "IMLBASIC"
  2441                          .nobasic
  2442  10d9 4e6f204241534943...	!tx "No BASIC loaded"
  2443  10e8 0d00               	!byte $0d, $00
  2444                          
  2445                          	!zone mliinstall
  2446                          mliinstall				;point the MLI, FILER and CATALOG vectors ($001010, $001018, $001020)
  2447  10ea 08                 	php
  2448  10eb 207f11             	jsr edinstall				;at the MLI: its header has "IMLPRDOS" at +8, on a $100 boundary
  2449  10ee c210               	rep #$10			;between BASIC and the end of bank $1C; they're JML header+0, +4
  2450  10f0 e220               	sep #$20			;and +22. No MLI: they go to nomli/nofiler. DB = $1C, D = 0
  2451                          	!as
  2452                          	!rl
  2453  10f2 642a               	stz scratch2
  2454  10f4 a91b               	lda #>basicbase
  2455  10f6 852b               	sta scratch2_m
  2456  10f8 a91c               	lda #$1c
  2457  10fa 852c               	sta scratch2_h
  2458                          .look
  2459  10fc a00800             	ldy #$0008
  2460                          .sig
  2461  10ff b72a               	lda [scratch2],y
  2462  1101 d96f11             	cmp .sigtxt-8,y
  2463  1104 d03b               	bne .next
  2464  1106 c8                 	iny
  2465  1107 c01000             	cpy #$0010
  2466  110a d0f3               	bne .sig
  2467  110c a95c               	lda #$5c			;found: JML header, header+4, header+22
  2468  110e 8f101000           	sta+3 $001010
  2469  1112 8f181000           	sta+3 $001018
  2470  1116 8f201000           	sta+3 $001020
  2471  111a a91c               	lda #$1c
  2472  111c 8f131000           	sta+3 $001013
  2473  1120 8f1b1000           	sta+3 $00101b
  2474  1124 8f231000           	sta+3 $001023
  2475  1128 c220               	rep #$20
  2476                          	!al
  2477  112a a52a               	lda scratch2
  2478  112c 8f111000           	sta+3 $001011
  2479  1130 18                 	clc
  2480  1131 690400             	adc #4
  2481  1134 8f191000           	sta+3 $001019
  2482  1138 691200             	adc #18
  2483  113b 8f211000           	sta+3 $001021
  2484  113f 28                 	plp
  2485  1140 60                 	rts
  2486                          	!as
  2487                          .next
  2488  1141 e62b               	inc scratch2_m
  2489  1143 d0b7               	bne .look
  2490  1145 a95c               	lda #$5c			;not there
  2491  1147 8f101000           	sta+3 $001010
  2492  114b 8f181000           	sta+3 $001018
  2493  114f 8f201000           	sta+3 $001020
  2494  1153 a91c               	lda #$1c
  2495  1155 8f131000           	sta+3 $001013
  2496  1159 8f1b1000           	sta+3 $00101b
  2497  115d 8f231000           	sta+3 $001023
  2498  1161 c220               	rep #$20
  2499                          	!al
  2500  1163 a90912             	lda #nomli
  2501  1166 8f111000           	sta+3 $001011
  2502  116a a92412             	lda #nofiler
  2503  116d 8f191000           	sta+3 $001019
  2504  1171 8f211000           	sta+3 $001021
  2505  1175 28                 	plp
  2506  1176 60                 	rts
  2507                          	!as
  2508                          .sigtxt
  2509  1177 494d4c5052444f53   	!tx "IMLPRDOS"
  2510                          
  2511                          	!zone edinstall
  2512                          edinstall				;the EDIT vector ($001028): JML $1E0000 if the editor is there
  2513  117f 08                 	php				;("IMLEDITR" at $1E0008), else JML noedit
  2514  1180 c210               	rep #$10
  2515  1182 e220               	sep #$20
  2516                          	!as
  2517                          	!rl
  2518  1184 a20000             	ldx #$0000
  2519                          .c
  2520  1187 bf08001e           	lda+3 $1e0008,x
  2521  118b ddc811             	cmp .sig,x
  2522  118e d01f               	bne .no
  2523  1190 e8                 	inx
  2524  1191 e00800             	cpx #$0008
  2525  1194 d0f1               	bne .c
  2526  1196 a95c               	lda #$5c
  2527  1198 8f281000           	sta+3 $001028
  2528  119c c220               	rep #$20
  2529                          	!al
  2530  119e a90000             	lda #$0000
  2531  11a1 8f291000           	sta+3 $001029
  2532  11a5 e220               	sep #$20
  2533                          	!as
  2534  11a7 a91e               	lda #$1e
  2535  11a9 8f2b1000           	sta+3 $00102b
  2536  11ad 28                 	plp
  2537  11ae 60                 	rts
  2538                          .no
  2539  11af a95c               	lda #$5c
  2540  11b1 8f281000           	sta+3 $001028
  2541  11b5 c220               	rep #$20
  2542                          	!al
  2543  11b7 a9d011             	lda #noedit
  2544  11ba 8f291000           	sta+3 $001029
  2545  11be e220               	sep #$20
  2546                          	!as
  2547  11c0 a91c               	lda #$1c
  2548  11c2 8f2b1000           	sta+3 $00102b
  2549  11c6 28                 	plp
  2550  11c7 60                 	rts
  2551                          .sig
  2552  11c8 494d4c4544495452   	!tx "IMLEDITR"
  2553                          
  2554                          noedit					;the EDIT vector without an editor (native mode, any widths; the
  2555  11d0 08                 	php				;registers are kept): skip the 3 inline bytes, say so
  2556  11d1 c230               	rep #$30
  2557                          	!al
  2558                          	!rl
  2559  11d3 48                 	pha
  2560  11d4 da                 	phx
  2561  11d5 5a                 	phy
  2562  11d6 8b                 	phb
  2563  11d7 0b                 	phd
  2564  11d8 a30b               	lda 11,s			;(1 D, 3 B, 4 Y, 6 X, 8 A, 10 P, 11 the return address)
  2565  11da 18                 	clc
  2566  11db 690300             	adc #3
  2567  11de 830b               	sta 11,s
  2568  11e0 f40000             	pea $0000
  2569  11e3 2b                 	pld
  2570  11e4 4b                 	phk
  2571  11e5 ab                 	plb
  2572  11e6 a2fe11             	ldx #.nemsg
  2573  11e9 863d               	stx dpla
  2574  11eb e220               	sep #$20
  2575                          	!as
  2576  11ed a91c               	lda #$1c
  2577  11ef 853f               	sta dpla_h
  2578  11f1 2211161c           	jsl l_prcdpla
  2579  11f5 c230               	rep #$30
  2580                          	!al
  2581  11f7 2b                 	pld
  2582  11f8 ab                 	plb
  2583  11f9 7a                 	ply
  2584  11fa fa                 	plx
  2585  11fb 68                 	pla
  2586  11fc 28                 	plp
  2587  11fd 6b                 	rtl
  2588                          	!as
  2589                          .nemsg
  2590  11fe 4e6f20656469746f...	!tx "No editor",$0d,0
  2591                          
  2592                          nomli					;the MLI vector without an MLI (any mode): skip the 4 inline bytes,
  2593  1209 08                 	php				;A = 1 (as wide as A is), carry set
  2594  120a c208               	rep #$08			;(binary arithmetic: PLP gives the caller's D flag back)
  2595  120c e220               	sep #$20
  2596  120e a302               	lda 2,s
  2597  1210 18                 	clc
  2598  1211 6904               	adc #4
  2599  1213 8302               	sta 2,s
  2600  1215 a303               	lda 3,s
  2601  1217 6900               	adc #0
  2602  1219 8303               	sta 3,s
  2603  121b 28                 	plp
  2604  121c af22121c           	lda+3 $1c0000 + .one
  2605  1220 38                 	sec
  2606  1221 6b                 	rtl
  2607                          .one
  2608  1222 0100               	!word $0001
  2609                          
  2610                          nofiler					;the FILER/CATALOG vectors without an MLI (native mode): "No MLI",
  2611  1224 08                 	php				;A = 1, carry set
  2612  1225 c238               	rep #$38
  2613                          	!al
  2614                          	!rl
  2615  1227 da                 	phx
  2616  1228 e220               	sep #$20
  2617                          	!as
  2618  122a a20000             	ldx #$0000
  2619                          .pr
  2620  122d bf48121c           	lda+3 $1c0000 + .msg,x
  2621  1231 f00b               	beq .done
  2622  1233 8f12fc1b           	sta IO_CON_CHAROUT
  2623  1237 8f13fc1b           	sta IO_CON_REGISTER
  2624  123b e8                 	inx
  2625  123c 80ef               	bra .pr
  2626                          .done
  2627  123e c230               	rep #$30
  2628                          	!al
  2629  1240 fa                 	plx
  2630  1241 28                 	plp
  2631  1242 af22121c           	lda+3 $1c0000 + .one
  2632  1246 38                 	sec
  2633  1247 6b                 	rtl
  2634                          	!as
  2635                          	!rl
  2636                          .msg
  2637  1248 4e6f204d4c49       	!tx "No MLI"
  2638  124e 0d00               	!byte $0d, $00
  2639                          
  2640                          	!zone widthcmd
  2641                          widthcmd				;W shows the A and X/Y widths the disassembler and assembler use,
  2642  1250 20820f             	jsr skipsp			;WA 0/1 and WX 0/1 set them (0 = 8 bit, 1 = 16 bit)
  2643  1253 203c00             	jsr parse_getchar
  2644  1256 c90d               	cmp #$0d
  2645  1258 f02d               	beq .show
  2646  125a a22d00             	ldx #alarge
  2647  125d c941               	cmp #'A'
  2648  125f f00a               	beq .val
  2649  1261 a22e00             	ldx #xlarge
  2650  1264 c958               	cmp #'X'
  2651  1266 f003               	beq .val
  2652                          .err
  2653  1268 4cc703             	jmp monerror
  2654                          .val
  2655  126b da                 	phx
  2656  126c 20ae0f             	jsr gethex24
  2657  126f fa                 	plx
  2658  1270 90f6               	bcc .err
  2659  1272 20820f             	jsr skipsp
  2660  1275 a737               	lda [parseptr]
  2661  1277 c90d               	cmp #$0d
  2662  1279 d0ed               	bne .err
  2663  127b a510               	lda asmval
  2664  127d f006               	beq .set			;0: 8 bit
  2665  127f c901               	cmp #$01
  2666  1281 d0e5               	bne .err
  2667  1283 a980               	lda #$80			;1: 16 bit
  2668                          .set
  2669  1285 9500               	sta $00,x
  2670                          .show
  2671  1287 a941               	lda #'A'
  2672  1289 20740f             	jsr preq
  2673  128c a52d               	lda alarge
  2674  128e 20a712             	jsr .bits
  2675  1291 a920               	lda #' '
  2676  1293 20790f             	jsr prch
  2677  1296 a958               	lda #'X'
  2678  1298 20740f             	jsr preq
  2679  129b a52e               	lda xlarge
  2680  129d 20a712             	jsr .bits
  2681  12a0 8f17fc1b           	sta IO_CON_CR
  2682  12a4 4c3304             	jmp moncmd
  2683                          .bits					;"8" or "16" for the flag in A
  2684  12a7 3005               	bmi .b16
  2685  12a9 a938               	lda #'8'
  2686  12ab 4c790f             	jmp prch
  2687                          .b16
  2688  12ae a931               	lda #'1'
  2689  12b0 20790f             	jsr prch
  2690  12b3 a936               	lda #'6'
  2691  12b5 4c790f             	jmp prch
  2692                          
  2693                          	!zone asmcmd
  2694                          asmcmd					;! [addr]: assemble a line at a time, an empty line ends
  2695  12b8 20ae0f             	jsr gethex24
  2696  12bb 9003               	bcc .line
  2697  12bd 20fc0f             	jsr setaddr
  2698                          .line
  2699  12c0 20db00             	jsr prdumpaddr
  2700  12c3 228f151c           	jsl l_getline
  2701  12c7 226d151c           	jsl l_ucline
  2702  12cb 203200             	jsr parse_setup
  2703  12ce 20820f             	jsr skipsp
  2704  12d1 a737               	lda [parseptr]
  2705  12d3 c90d               	cmp #$0d
  2706  12d5 d003               	bne .notempty
  2707  12d7 4c3304             	jmp moncmd
  2708                          .notempty
  2709  12da a637               	ldx parseptr			;"addr:" moves to addr
  2710  12dc 8622               	stx asmsave
  2711  12de 20ae0f             	jsr gethex24
  2712  12e1 9015               	bcc .mnem
  2713  12e3 a93a               	lda #':'
  2714  12e5 208e0f             	jsr expect
  2715  12e8 900e               	bcc .mnem
  2716  12ea 20fc0f             	jsr setaddr
  2717  12ed 20820f             	jsr skipsp
  2718  12f0 a737               	lda [parseptr]
  2719  12f2 c90d               	cmp #$0d
  2720  12f4 f0ca               	beq .line
  2721  12f6 8004               	bra .asm
  2722                          .mnem
  2723  12f8 a622               	ldx asmsave
  2724  12fa 8637               	stx parseptr
  2725                          .asm
  2726  12fc 201013             	jsr asmline
  2727  12ff b0bf               	bcs .line
  2728  1301 a2d703             	ldx #monsynerr
  2729  1304 863d               	stx dpla
  2730  1306 a91c               	lda #$1c
  2731  1308 853f               	sta dpla_h
  2732  130a 2211161c           	jsl l_prcdpla
  2733  130e 80b0               	bra .line
  2734                          
  2735                          asmline					;assemble the line at parseptr to mondump, list it, and move on.
  2736  1310 a20000             	ldx #$0000			;carry clear if it can't be done
  2737                          .mc					;the mnemonic
  2738  1313 a737               	lda [parseptr]
  2739  1315 c941               	cmp #'A'
  2740  1317 903e               	bcc .bad
  2741  1319 c95b               	cmp #'Z'+1
  2742  131b b03a               	bcs .bad
  2743  131d 951a               	sta asmch,x
  2744  131f 203c00             	jsr parse_getchar
  2745  1322 e8                 	inx
  2746  1323 e00300             	cpx #$0003
  2747  1326 d0eb               	bne .mc
  2748  1328 a737               	lda [parseptr]
  2749  132a c920               	cmp #' '
  2750  132c f004               	beq .mok
  2751  132e c90d               	cmp #$0d
  2752  1330 d025               	bne .bad
  2753                          .mok
  2754  1332 a20000             	ldx #$0000
  2755  1335 6414               	stz asmmnem
  2756                          .ml
  2757  1337 bd200e             	lda mnems,x
  2758  133a c51a               	cmp asmch
  2759  133c d00e               	bne .mn
  2760  133e bd210e             	lda mnems+1,x
  2761  1341 c51b               	cmp asmch+1
  2762  1343 d007               	bne .mn
  2763  1345 bd220e             	lda mnems+2,x
  2764  1348 c51c               	cmp asmch+2
  2765  134a f00d               	beq .operand
  2766                          .mn
  2767  134c e8                 	inx
  2768  134d e8                 	inx
  2769  134e e8                 	inx
  2770  134f e614               	inc asmmnem
  2771  1351 a514               	lda asmmnem
  2772  1353 c95e               	cmp #(mnemsend - mnems) / 3
  2773  1355 d0e0               	bne .ml
  2774                          .bad
  2775  1357 18                 	clc
  2776  1358 60                 	rts
  2777                          .operand				;the operand: work out its shape
  2778  1359 6410               	stz asmval
  2779  135b 6411               	stz asmval+1
  2780  135d 6412               	stz asmval+2
  2781  135f 6413               	stz asmdig
  2782  1361 20820f             	jsr skipsp
  2783  1364 a737               	lda [parseptr]
  2784  1366 c90d               	cmp #$0d
  2785  1368 f027               	beq .s0				;none
  2786  136a c941               	cmp #'A'			;"A" on its own is the accumulator
  2787  136c d014               	bne .o2
  2788  136e a637               	ldx parseptr
  2789  1370 8622               	stx asmsave
  2790  1372 203c00             	jsr parse_getchar
  2791  1375 20820f             	jsr skipsp
  2792  1378 a737               	lda [parseptr]
  2793  137a c90d               	cmp #$0d
  2794  137c f013               	beq .s0
  2795  137e a622               	ldx asmsave
  2796  1380 8637               	stx parseptr
  2797                          .o2
  2798  1382 a923               	lda #'#'
  2799  1384 208e0f             	jsr expect
  2800  1387 900d               	bcc .o3
  2801  1389 20a40f             	jsr needhex
  2802  138c a902               	lda #2				;#imm
  2803  138e 82b600             	brl .shape
  2804                          .s0
  2805  1391 a900               	lda #0
  2806  1393 82b100             	brl .shape
  2807                          .o3
  2808  1396 a928               	lda #'('
  2809  1398 208e0f             	jsr expect
  2810  139b 904c               	bcc .o4
  2811  139d 20a40f             	jsr needhex
  2812  13a0 a92c               	lda #','
  2813  13a2 208e0f             	jsr expect
  2814  13a5 902a               	bcc .o3b
  2815  13a7 a958               	lda #'X'
  2816  13a9 208e0f             	jsr expect
  2817  13ac 900a               	bcc .o3s
  2818  13ae a929               	lda #')'
  2819  13b0 209e0f             	jsr need
  2820  13b3 a906               	lda #6				;(v,X)
  2821  13b5 828f00             	brl .shape
  2822                          .o3s
  2823  13b8 a953               	lda #'S'
  2824  13ba 209e0f             	jsr need
  2825  13bd a929               	lda #')'
  2826  13bf 209e0f             	jsr need
  2827  13c2 a92c               	lda #','
  2828  13c4 209e0f             	jsr need
  2829  13c7 a959               	lda #'Y'
  2830  13c9 209e0f             	jsr need
  2831  13cc a90b               	lda #11				;(v,S),Y
  2832  13ce 827600             	brl .shape
  2833                          .o3b
  2834  13d1 a929               	lda #')'
  2835  13d3 209e0f             	jsr need
  2836  13d6 a92c               	lda #','
  2837  13d8 208e0f             	jsr expect
  2838  13db a905               	lda #5				;(v)
  2839  13dd 9068               	bcc .shape
  2840  13df a959               	lda #'Y'
  2841  13e1 209e0f             	jsr need
  2842  13e4 a907               	lda #7				;(v),Y
  2843  13e6 825e00             	brl .shape
  2844                          .o4
  2845  13e9 a95b               	lda #'['
  2846  13eb 208e0f             	jsr expect
  2847  13ee 901b               	bcc .o5
  2848  13f0 20a40f             	jsr needhex
  2849  13f3 a95d               	lda #']'
  2850  13f5 209e0f             	jsr need
  2851  13f8 a92c               	lda #','
  2852  13fa 208e0f             	jsr expect
  2853  13fd a908               	lda #8				;[v]
  2854  13ff 9046               	bcc .shape
  2855  1401 a959               	lda #'Y'
  2856  1403 209e0f             	jsr need
  2857  1406 a909               	lda #9				;[v],Y
  2858  1408 823c00             	brl .shape
  2859                          .o5
  2860  140b 20a40f             	jsr needhex
  2861  140e a92c               	lda #','
  2862  1410 208e0f             	jsr expect
  2863  1413 a901               	lda #1				;v
  2864  1415 9030               	bcc .shape
  2865  1417 a958               	lda #'X'
  2866  1419 208e0f             	jsr expect
  2867  141c a903               	lda #3				;v,X
  2868  141e b027               	bcs .shape
  2869  1420 a959               	lda #'Y'
  2870  1422 208e0f             	jsr expect
  2871  1425 a904               	lda #4				;v,Y
  2872  1427 b01e               	bcs .shape
  2873  1429 a953               	lda #'S'
  2874  142b 208e0f             	jsr expect
  2875  142e a90a               	lda #10				;v,S
  2876  1430 b015               	bcs .shape
  2877  1432 a513               	lda asmdig			;v,v (MVN/MVP source bank, destination bank)
  2878  1434 c903               	cmp #$03
  2879  1436 b01a               	bcs .bad2
  2880  1438 a510               	lda asmval
  2881  143a 851d               	sta asmval2
  2882  143c 20a40f             	jsr needhex
  2883  143f a513               	lda asmdig
  2884  1441 c903               	cmp #$03
  2885  1443 b00d               	bcs .bad2
  2886  1445 a90c               	lda #12
  2887                          .shape
  2888  1447 8515               	sta asmshape
  2889  1449 20820f             	jsr skipsp			;nothing else on the line
  2890  144c a737               	lda [parseptr]
  2891  144e c90d               	cmp #$0d
  2892  1450 f002               	beq .shok
  2893                          .bad2
  2894  1452 18                 	clc
  2895  1453 60                 	rts
  2896                          .shok
  2897  1454 c230               	rep #$30			;try the shape's addressing modes, smallest first
  2898                          	!al
  2899  1456 a515               	lda asmshape
  2900  1458 29ff00             	and #$00ff
  2901  145b aa                 	tax
  2902  145c e220               	sep #$20
  2903                          	!as
  2904  145e bd3c15             	lda shapetab,x
  2905  1461 c220               	rep #$20
  2906                          	!al
  2907  1463 29ff00             	and #$00ff
  2908  1466 aa                 	tax
  2909  1467 e220               	sep #$20
  2910                          	!as
  2911                          .cand
  2912  1469 bd4915             	lda candlists,x
  2913  146c c9ff               	cmp #$ff
  2914  146e d002               	bne .try
  2915  1470 18                 	clc
  2916  1471 60                 	rts
  2917                          .try
  2918  1472 8517               	sta asmmode
  2919  1474 8618               	stx asmcand
  2920  1476 20bd14             	jsr findop
  2921  1479 9005               	bcc .next
  2922  147b 20dd14             	jsr fits
  2923  147e b005               	bcs .emit
  2924                          .next
  2925  1480 a618               	ldx asmcand
  2926  1482 e8                 	inx
  2927  1483 80e4               	bra .cand
  2928                          .emit
  2929  1485 a516               	lda asmop
  2930  1487 873a               	sta [mondump]
  2931  1489 a517               	lda asmmode
  2932  148b c908               	cmp #$08
  2933  148d f00e               	beq .rel
  2934  148f c911               	cmp #$11
  2935  1491 f00a               	beq .rel
  2936  1493 c916               	cmp #$16
  2937  1495 d00a               	bne .bytes
  2938  1497 a51d               	lda asmval2			;MVN/MVP: destination bank, then source bank
  2939  1499 8511               	sta asmval+1
  2940  149b 8004               	bra .bytes
  2941                          .rel
  2942  149d a620               	ldx asmrel
  2943  149f 8610               	stx asmval
  2944                          .bytes
  2945  14a1 a51e               	lda asmlen
  2946  14a3 3a                 	dec
  2947  14a4 f012               	beq .listit
  2948  14a6 851f               	sta asmcnt
  2949  14a8 a20000             	ldx #$0000
  2950  14ab a00100             	ldy #$0001
  2951                          .eb
  2952  14ae b510               	lda asmval,x
  2953  14b0 973a               	sta [mondump],y
  2954  14b2 e8                 	inx
  2955  14b3 c8                 	iny
  2956  14b4 c61f               	dec asmcnt
  2957  14b6 d0f6               	bne .eb
  2958                          .listit
  2959  14b8 203607             	jsr listone			;show it (this moves mondump past it)
  2960  14bb 38                 	sec
  2961  14bc 60                 	rts
  2962                          
  2963                          findop					;the opcode for asmmnem in asmmode: carry set and asmop if there is one
  2964  14bd a20000             	ldx #$0000
  2965                          .fl
  2966  14c0 bd200d             	lda mnemlist,x
  2967  14c3 c514               	cmp asmmnem
  2968  14c5 d009               	bne .fn
  2969  14c7 bd200c             	lda mnemlenmode,x
  2970  14ca 291f               	and #$1f
  2971  14cc c517               	cmp asmmode
  2972  14ce f008               	beq .fy
  2973                          .fn
  2974  14d0 e8                 	inx
  2975  14d1 e00001             	cpx #$0100
  2976  14d4 d0ea               	bne .fl
  2977  14d6 18                 	clc
  2978  14d7 60                 	rts
  2979                          .fy
  2980  14d8 8a                 	txa
  2981  14d9 8516               	sta asmop
  2982  14db 38                 	sec
  2983  14dc 60                 	rts
  2984                          
  2985                          fits					;does the operand fit asmop? carry set if so, and asmlen (and asmrel)
  2986  14dd c220               	rep #$20
  2987                          	!al
  2988  14df a516               	lda asmop
  2989  14e1 29ff00             	and #$00ff
  2990  14e4 aa                 	tax
  2991  14e5 e220               	sep #$20
  2992                          	!as
  2993  14e7 bd200c             	lda mnemlenmode,x
  2994  14ea 4a                 	lsr
  2995  14eb 4a                 	lsr
  2996  14ec 4a                 	lsr
  2997  14ed 4a                 	lsr
  2998  14ee 4a                 	lsr
  2999  14ef 852f               	sta scratch1
  3000  14f1 a516               	lda asmop
  3001  14f3 20c10b             	jsr is816			;immediates follow the M and X flags
  3002  14f6 a52f               	lda scratch1
  3003  14f8 851e               	sta asmlen
  3004  14fa a517               	lda asmmode
  3005  14fc c916               	cmp #$16
  3006  14fe f029               	beq .ok				;(MVN/MVP: checked already)
  3007  1500 c908               	cmp #$08
  3008  1502 f010               	beq .rel8
  3009  1504 c911               	cmp #$11
  3010  1506 f025               	beq .rel16
  3011  1508 a513               	lda asmdig			;bytes the number needs
  3012  150a 1a                 	inc
  3013  150b 4a                 	lsr
  3014  150c 851f               	sta asmcnt
  3015  150e a51e               	lda asmlen
  3016  1510 3a                 	dec
  3017  1511 c51f               	cmp asmcnt			;carry set if there's room
  3018  1513 60                 	rts
  3019                          .rel8
  3020  1514 c220               	rep #$20
  3021                          	!al
  3022  1516 a510               	lda asmval			;the offset from the next instruction (in this bank)
  3023  1518 18                 	clc
  3024  1519 e53a               	sbc mondump			;(minus one more)
  3025  151b 3a                 	dec
  3026  151c 8520               	sta asmrel
  3027  151e 18                 	clc
  3028  151f 698000             	adc #$0080
  3029  1522 c90001             	cmp #$0100			;in -128..127?
  3030  1525 e220               	sep #$20
  3031                          	!as
  3032  1527 b002               	bcs .no
  3033                          .ok
  3034  1529 38                 	sec
  3035  152a 60                 	rts
  3036                          .no
  3037  152b 18                 	clc
  3038  152c 60                 	rts
  3039                          .rel16
  3040  152d c220               	rep #$20
  3041                          	!al
  3042  152f a510               	lda asmval
  3043  1531 18                 	clc
  3044  1532 e53a               	sbc mondump
  3045  1534 3a                 	dec
  3046  1535 3a                 	dec
  3047  1536 8520               	sta asmrel
  3048  1538 e220               	sep #$20
  3049                          	!as
  3050  153a 38                 	sec
  3051  153b 60                 	rts
  3052                          
  3053                          shapetab				;where each operand shape's addressing modes start in candlists
  3054  153c 0002080a           	!byte .c0 - candlists, .c1 - candlists, .c2 - candlists, .c3 - candlists
  3055  1540 0e111417           	!byte .c4 - candlists, .c5 - candlists, .c6 - candlists, .c7 - candlists
  3056  1544 191c1e20           	!byte .c8 - candlists, .c9 - candlists, .c10 - candlists, .c11 - candlists
  3057  1548 22                 	!byte .c12 - candlists
  3058                          candlists
  3059  1549 04ff               .c0	!byte $04, $ff			;none: implied
  3060  154b 0811000607ff       .c1	!byte $08, $11, $00, $06, $07, $ff	;v: rel8, rel16, $xx, $yyxx, $zzyyxx
  3061  1551 05ff               .c2	!byte $05, $ff			;#v
  3062  1553 0c0e10ff           .c3	!byte $0c, $0e, $10, $ff	;v,X
  3063  1557 140fff             .c4	!byte $14, $0f, $ff		;v,Y
  3064  155a 0a12ff             .c5	!byte $0a, $12, $ff		;(v)
  3065  155d 0113ff             .c6	!byte $01, $13, $ff		;(v,X)
  3066  1560 09ff               .c7	!byte $09, $ff			;(v),Y
  3067  1562 0315ff             .c8	!byte $03, $15, $ff		;[v]
  3068  1565 0dff               .c9	!byte $0d, $ff			;[v],Y
  3069  1567 02ff               .c10	!byte $02, $ff			;v,S
  3070  1569 0bff               .c11	!byte $0b, $ff			;(v,S),Y
  3071  156b 16ff               .c12	!byte $16, $ff			;v,v
  3072                          	
  3073                          	!zone ucline
  3074                          ucline					;convert inbuff at $170400 to upper case
  3075  156d 08                 	php
  3076  156e c210               	rep #$10
  3077  1570 e220               	sep #$20
  3078                          	!as
  3079                          	!rl
  3080  1572 a20000             	ldx #$0000
  3081                          .local2
  3082  1575 bf000417           	lda inbuff,x
  3083  1579 f012               	beq .local4			;hit the zero, so bail
  3084  157b c961               	cmp #'a'
  3085  157d 900b               	bcc .local3			;less then lowercase a, so ignore
  3086  157f c97b               	cmp #'z' + 1		;less than next character after lowercase z?
  3087  1581 b007               	bcs .local3			;greater than or equal, so ignore
  3088  1583 38                 	sec
  3089  1584 e920               	sbc #('z' - 'Z')	;make upper case
  3090  1586 9f000417           	sta inbuff,x
  3091                          .local3
  3092  158a e8                 	inx
  3093  158b 80e8               	bra .local2
  3094                          .local4
  3095  158d 28                 	plp
  3096  158e 6b                 	rtl
  3097                          	
  3098                          	!zone getline
  3099                          getline
  3100  158f 08                 	php
  3101  1590 c210               	rep #$10
  3102  1592 e220               	sep #$20
  3103                          	!as
  3104                          	!rl
  3105  1594 a20000             	ldx #$0000
  3106                          .local2
  3107  1597 af00fc1b           	lda IO_KEYQ_SIZE
  3108  159b f0fa               	beq .local2
  3109  159d af01fc1b           	lda IO_KEYQ_WAITING
  3110  15a1 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  3111  15a5 c90d               	cmp #$0d			;carriage return yet?
  3112  15a7 f01c               	beq .local3
  3113  15a9 c908               	cmp #$08			;backspace/back arrow?
  3114  15ab f029               	beq .local4
  3115  15ad c920               	cmp #$20 			;generally any control character besides what we're specifically looking for?
  3116  15af 90e6               	bcc .local2		 		;yes, so ignore it
  3117  15b1 9f000417           	sta inbuff,x 		;any other character, so register it and store it
  3118  15b5 8f12fc1b           	sta IO_CON_CHAROUT
  3119  15b9 8f13fc1b           	sta IO_CON_REGISTER
  3120  15bd e8                 	inx
  3121  15be a90d               	lda #$0d			;tee up a CR just in case we have to fall thru below
  3122  15c0 e0fe03             	cpx #$3fe			;overrun end of buffer yet?
  3123  15c3 d0d2               	bne .local2			;no, so get another char.. otherwise fall thru
  3124                          .local3
  3125  15c5 9f000417           	sta inbuff,x		;store CR
  3126  15c9 8f17fc1b           	sta IO_CON_CR
  3127  15cd e8                 	inx
  3128  15ce a900               	lda #$00			;store zero to end it all
  3129  15d0 9f000417           	sta inbuff,x
  3130  15d4 28                 	plp
  3131  15d5 6b                 	rtl
  3132                          .local4
  3133  15d6 e00000             	cpx #$0000
  3134  15d9 f0bc               	beq .local2			;no data in buffer yet, so nothing to backspace over
  3135  15db a908               	lda #$08
  3136  15dd 8f12fc1b           	sta IO_CON_CHAROUT
  3137  15e1 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char, which backs up the cursor
  3138  15e5 a920               	lda #$20
  3139  15e7 8f12fc1b           	sta IO_CON_CHAROUT
  3140  15eb 8f13fc1b           	sta IO_CON_REGISTER	;blot out the character with a space
  3141  15ef a908               	lda #$08
  3142  15f1 8f12fc1b           	sta IO_CON_CHAROUT
  3143  15f5 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char again since we advanced the cursor
  3144  15f9 ca                 	dex
  3145  15fa 809b               	bra .local2
  3146                          	
  3147                          prinbuff				;feed location of input buffer into dpla and then print
  3148  15fc 08                 	php
  3149  15fd c210               	rep #$10
  3150  15ff e220               	sep #$20
  3151                          	!as
  3152                          	!rl
  3153  1601 a917               	lda #$17
  3154  1603 853f               	sta dpla_h
  3155  1605 a904               	lda #$04
  3156  1607 853e               	sta dpla_m
  3157  1609 643d               	stz dpla
  3158  160b 2211161c           	jsl l_prcdpla
  3159  160f 28                 	plp
  3160  1610 6b                 	rtl
  3161                          	
  3162                          	!zone prcdpla
  3163                          prcdpla					; print C string pointed to by dp locations $3d-$3f
  3164  1611 08                 	php					; modified for color coding (0x01/color byte to change colors)
  3165  1612 c210               	rep #$10			;  0x02 = return to default color
  3166  1614 e220               	sep #$20
  3167                          	!as
  3168                          	!rl
  3169  1616 af11fc1b           	lda IO_CON_COLOR
  3170  161a 852f               	sta scratch1
  3171  161c a00000             	ldy #$0000
  3172                          .local2
  3173  161f b73d               	lda [dpla],y
  3174  1621 f013               	beq .local3
  3175  1623 c901               	cmp #$01
  3176  1625 f017               	beq .local4
  3177  1627 c902               	cmp #$02
  3178  1629 f01d               	beq .local5
  3179  162b 8f12fc1b           	sta IO_CON_CHAROUT
  3180  162f 8f13fc1b           	sta IO_CON_REGISTER
  3181  1633 c8                 	iny
  3182  1634 80e9               	bra .local2
  3183                          .local3
  3184  1636 a52f               	lda scratch1
  3185  1638 8f11fc1b           	sta IO_CON_COLOR
  3186  163c 28                 	plp
  3187  163d 6b                 	rtl
  3188                          .local4
  3189  163e c8                 	iny
  3190  163f b73d               	lda [dpla],y
  3191  1641 8f11fc1b           	sta IO_CON_COLOR
  3192  1645 c8                 	iny
  3193  1646 80d7               	bra .local2
  3194                          .local5
  3195  1648 a52f               	lda scratch1
  3196  164a 8f11fc1b           	sta IO_CON_COLOR
  3197  164e c8                 	iny
  3198  164f 80ce               	bra .local2
  3199                          	
  3200                          	!zone prcoldpla
  3201                          prcoldpla				;print colored C string (color byte/character byte pairs) pointed to by dpla
  3202  1651 08                 	php
  3203  1652 c210               	rep #$10
  3204  1654 e220               	sep #$20
  3205                          	!as
  3206                          	!rl
  3207  1656 af11fc1b           	lda IO_CON_COLOR
  3208  165a 852f               	sta scratch1
  3209  165c a00000             	ldy #$0000
  3210                          .local2
  3211  165f b73d               	lda [dpla],y
  3212  1661 f012               	beq .local3
  3213  1663 8f11fc1b           	sta IO_CON_COLOR
  3214  1667 c8                 	iny
  3215  1668 b73d               	lda [dpla],y
  3216  166a 8f12fc1b           	sta IO_CON_CHAROUT
  3217  166e 8f13fc1b           	sta IO_CON_REGISTER
  3218  1672 c8                 	iny
  3219  1673 80ea               	bra .local2
  3220                          .local3
  3221  1675 a52f               	lda scratch1
  3222  1677 8f11fc1b           	sta IO_CON_COLOR
  3223  167b 28                 	plp
  3224  167c 6b                 	rtl
  3225                          
  3226                          initbanner
  3227  167d 0b49014d094c0120   	!byte 0x0b, 'I', 0x01, 'M', 0x09, 'L', 0x01, ' '
  3228  1685 0336033503380331...	!byte 0x03, '6', 0x03, '5', 0x03, '8', 0x03, '1', 0x03, '6', 0x03, ' '
  3229  1691 0c310c430c20       	!byte 0x0c, '1', 0x0c, 'C', 0x0c, ' '
  3230  1697 064606690672066d...	!byte 0x06, 'F', 0x06, 'i', 0x06, 'r', 0x06, 'm', 0x06, 'w', 0x06, 'a', 0x06, 'r', 0x06, 'e', 0x06, ' '
  3231  16a9 0d760d300d30       	!byte 0x0d, 'v', 0x0d, '0', 0x0d, '0'
  3232  16af 010d               	!byte 0x01, 0x0d
  3233  16b1 00                 	!byte 0x00
  3234                          
  3235                          initstring
  3236  16b2 0101               	!byte 0x01, 0x01
  3237  16b4 53797374656d204d...	!tx "System Monitor"
  3238  16c2 0d                 	!byte 0x0d
  3239  16c3 0d                 	!byte 0x0d
  3240  16c4 00                 	!byte 0
  3241                          
  3242                          helpmsg
  3243  16c5 010e               	!byte 0x01, 0x0e
  3244  16c7 494d4c2036353831...	!tx "IML 65816 Monitor Commands"
  3245  16e1 02                 	!byte 0x02
  3246  16e2 0d                 	!byte $0d
  3247  16e3 41203c616464723e...	!tx "A <addr>  Dump ASCII"
  3248  16f7 0d                 	!byte $0d
  3249  16f8 42203c62616e6b3e...	!tx "B <bank>  Change bank"
  3250  170d 0d                 	!byte $0d
  3251  170e 43203c636f6c6f72...	!tx "C <color> Change terminal colors"
  3252  172e 0d                 	!byte $0d
  3253  172f 44203c616464723e...	!tx "D <addr>  Dump hex"
  3254  1741 0d                 	!byte $0d
  3255  1742 45203c616464723e...	!tx "E <addr> <byte> <byte>...  Enter bytes"
  3256  1768 0d                 	!byte $0d
  3257  1769 463f202020202020...	!tx "F?        Floating Point Support Help"
  3258  178e 0d                 	!byte $0d
  3259  178f 47203c616464723e...	!tx "G <addr>  Run code (JSL; RTL returns)"
  3260  17b4 0d                 	!byte $0d
  3261  17b5 4c203c616464723e...	!tx "L <addr>  Disassemble 65816 Inst."
  3262  17d6 0d                 	!byte $0d
  3263  17d7 4d203c6d6f64653e...	!tx "M <mode>  Change video mode, 8/9"
  3264  17f7 0d                 	!byte $0d
  3265  17f8 5020202020202020...	!tx "P         ROM filer (volumes, catalog)"
  3266  181e 0d                 	!byte $0d
  3267  181f 58203c616464723e...	!tx "X <addr> <size>  Screen editor (docs/editor.md)"
  3268  184e 0d                 	!byte $0d
  3269  184f 5120202020202020...	!tx "Q         Halt the processor"
  3270  186b 0d                 	!byte $0d
  3271  186c 575b417c5820307c...	!tx "W[A|X 0|1] A, X/Y width: 0=8 1=16 bit"
  3272  1891 0d                 	!byte $0d
  3273  1892 5a5b575d20202020...	!tx "Z[W]      BASIC (ZW: warm start)"
  3274  18b2 0d                 	!byte $0d
  3275  18b3 21203c616464723e...	!tx "! <addr>  Assemble (empty line ends)"
  3276  18d7 0d                 	!byte $0d
  3277  18d8 3f20202020202020...	!tx "?         This menu"
  3278  18eb 0d                 	!byte $0d
  3279  18ec 3c656e7465723e20...	!tx "<enter>   Repeat last dump command"
  3280  190e 0d                 	!byte $0d
  3281  190f 546f207370656369...	!tx "To specify range, use <addr1.addr2>"
  3282  1932 0d00               	!byte $0d, 00
  3283                          
  3284                          fphelpmsg
  3285  1934 010e               	!byte 0x01, 0x0e
  3286  1936 494d4c20466c6f61...	!tx "IML Floating Point Support"
  3287  1950 02                 	!byte 0x02
  3288  1951 0d                 	!byte $0d
  3289  1952 466f726d61743a20...	!tx "Format: F<cmd><sz><reg>"
  3290  1969 0d                 	!byte $0d
  3291  196a 53697a65733a2046...	!tx "Sizes: F=float D=double E=extended"
  3292  198c 0d                 	!byte $0d
  3293  198d 5265676973746572...	!tx "Registers: A=FACC B=FARG"
  3294  19a5 0d                 	!byte $0d
  3295  19a6 46443c737a3e2020...	!tx "FD<sz>    Display FACC/FARG"
  3296  19c1 0d                 	!byte $0d
  3297  19c2 46433c737a3e3c72...	!tx "FC<sz><reg> <constID> Load Constant"
  3298  19e5 0d                 	!byte $0d
  3299  19e6 46493c737a3e3c72...	!tx "FI<sz><reg> Load Integer from FPINT"
  3300  1a09 0d                 	!byte $0d
  3301  1a0a 46563c737a3e3c72...	!tx "FV<sz><reg> Save int(reg) to FPINT"
  3302  1a2c 0d                 	!byte $0d
  3303  1a2d 463c6f703e3c737a...	!tx "F<op><sz><reg> Bin Op, result in <reg>"
  3304  1a53 0d                 	!byte $0d
  3305  1a54 42696e617279204f...	!tx "Binary Ops: *, /, +, -"
  3306  1a6a 0d                 	!tx $0d
  3307  1a6b 464e3c737a3e3c72...	!tx "FN<sz><reg> Natural Log of <reg>"
  3308  1a8b 0d                 	!tx $0d
  3309  1a8c 46453c737a3e3c72...	!tx "FE<sz><reg> Exponential of <reg>"
  3310  1aac 0d                 	!tx $0d
  3311  1aad 00                 	!byte $00
  3312                          	
  3313                          monend					;BASIC goes at the next $100 boundary (65816.c loads it there)
  3314                          basicbase = (monend + $ff) & $ff00
  3315                          
