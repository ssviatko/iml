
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
    91                          
    92  0000 4c0600             	jmp+2 x1crominit		;$1C0000: power on (from the E4 ROM)
    93  0003 4c1510             	jmp+2 monreenter		;$1C0003: back to the monitor (JML here from BASIC, any mode)
    94                          
    95                          x1crominit
    96  0006 4b                 	phk
    97  0007 ab                 	plb
    98  0008 c210               	rep #$10
    99                          	!rl
   100  000a e220               	sep #$20
   101                          	!as
   102  000c a900               	lda #$00			;power on/reset: the MLI starts over (nothing open, no prefix)
   103  000e 8ffe1100           	sta+3 $0011fe			;(its "set up" mark, see mli816c.a)
   104  0012 8fff1100           	sta+3 $0011ff
   105  0016 207610             	jsr mliinstall
   106  0019 a27c15             	ldx #initbanner
   107  001c 863d               	stx dpla
   108  001e a91c               	lda #$1c
   109  0020 853f               	sta dpla_h
   110  0022 2250151c           	jsl l_prcoldpla
   111  0026 a2b115             	ldx #initstring
   112  0029 863d               	stx dpla
   113  002b 2210151c           	jsl l_prcdpla
   114  002f 4c1c04             	jmp+2 monstart
   115                          
   116                          parse_setup
   117  0032 a20004             	ldx #$0400
   118  0035 8637               	stx parseptr
   119  0037 a917               	lda #$17
   120  0039 8539               	sta parseptr_h
   121  003b 60                 	rts
   122                          	
   123                          	!zone parse_getchar
   124                          parse_getchar			;get char from inbuff, assumes 8 bit A, 16 bit X
   125  003c a737               	lda [parseptr]
   126  003e 48                 	pha
   127  003f e637               	inc parseptr
   128  0041 d006               	bne .local2
   129  0043 e638               	inc parseptr_m
   130  0045 d002               	bne .local2
   131  0047 e639               	inc parseptr_h
   132                          .local2
   133  0049 68                 	pla
   134  004a 60                 	rts
   135                          	
   136                          	!zone parse_addr
   137                          parse_addr				;see if user specified an address on line.
   138  004b a900               	lda #$00
   139  004d 48                 	pha
   140  004e 48                 	pha					;make space for working value on the stack
   141  004f 8535               	sta monrange		;clear range flag
   142                          .throwaway
   143  0051 203c00             	jsr+2 parse_getchar
   144  0054 c920               	cmp #' '
   145  0056 f0f9               	beq .throwaway		;throw away leading spaces
   146  0058 20b400             	jsr+2 parse_getnib2	;get first nibble. call 2nd entry point since we already have character
   147  005b 9051               	bcc .no				;didn't even get one hex character, so return false
   148  005d 8301               	sta 1,s				;save it on the stack for now
   149  005f 20b100             	jsr+2 parse_getnib	;get second nibble
   150  0062 9047               	bcc .yes			;if not hex then bail
   151  0064 48                 	pha
   152  0065 a302               	lda 2,s
   153  0067 0a                 	asl
   154  0068 0a                 	asl
   155  0069 0a                 	asl
   156  006a 0a                 	asl
   157  006b 0301               	ora 1,s
   158  006d 8302               	sta 2,s
   159  006f 68                 	pla					;add to stack
   160  0070 20b100             	jsr+2 parse_getnib	;get possible third nibble
   161  0073 9036               	bcc .yes
   162  0075 c230               	rep #$30			;we're dealing with a 16 bit value now
   163                          	!al
   164  0077 290f00             	and #$000f
   165  007a 48                 	pha
   166  007b a303               	lda 3,s
   167  007d 0a                 	asl
   168  007e 0a                 	asl
   169  007f 0a                 	asl
   170  0080 0a                 	asl
   171  0081 0301               	ora 1,s
   172  0083 8303               	sta 3,s
   173  0085 68                 	pla
   174  0086 e220               	sep #$20
   175                          	!as
   176  0088 20b100             	jsr+2 parse_getnib
   177  008b 901e               	bcc .yes
   178  008d c230               	rep #$30
   179                          	!al
   180  008f 290f00             	and #$000f
   181  0092 48                 	pha
   182  0093 a303               	lda 3,s
   183  0095 0a                 	asl
   184  0096 0a                 	asl
   185  0097 0a                 	asl
   186  0098 0a                 	asl
   187  0099 0301               	ora 1,s
   188  009b 8303               	sta 3,s
   189  009d 68                 	pla
   190  009e e220               	sep #$20			;fall thru to yes on 4th nibble
   191                          	!as
   192  00a0 203c00             	jsr parse_getchar	;check to see if next char is a . so we can specify ranges
   193  00a3 c92e               	cmp #'.'
   194  00a5 d004               	bne .yes
   195  00a7 a980               	lda #$80
   196  00a9 8535               	sta monrange
   197                          .yes
   198  00ab 7a                 	ply					;get 16 bit work address off of stack
   199  00ac 38                 	sec					;got address, return
   200  00ad 60                 	rts
   201                          .no
   202  00ae 7a                 	ply					;clear stack
   203  00af 18                 	clc					;no address found, return
   204  00b0 60                 	rts
   205                          parse_getnib
   206  00b1 203c00             	jsr parse_getchar
   207                          parse_getnib2			;enter here after we've thrown away leading spaces
   208  00b4 c920               	cmp #' '
   209  00b6 f021               	beq .outrng			;space = end of value
   210  00b8 c92e               	cmp #'.'
   211  00ba d006               	bne .notrange
   212  00bc a980               	lda #$80
   213  00be 8535               	sta monrange		;this is the start of a range specification
   214  00c0 18                 	clc
   215  00c1 60                 	rts
   216                          .notrange
   217  00c2 c941               	cmp #$41
   218  00c4 900b               	bcc .outrnga
   219  00c6 c947               	cmp #$47
   220  00c8 b007               	bcs .outrnga
   221  00ca 38                 	sec
   222  00cb e907               	sbc #$07			;in range of A-F
   223                          .success
   224  00cd 290f               	and #$0f
   225  00cf 38                 	sec
   226  00d0 60                 	rts
   227                          .outrnga				;test if 0-9
   228  00d1 c930               	cmp #$30
   229  00d3 9004               	bcc .outrng
   230  00d5 c93a               	cmp #$3a
   231  00d7 90f4               	bcc .success		;less than 3a, but >= 30, else fall thru to outrng
   232                          .outrng
   233  00d9 18                 	clc
   234  00da 60                 	rts
   235                          	
   236                          prdumpaddr
   237  00db a53c               	lda mondump_h			;print long address
   238  00dd 205106             	jsr+2 prhex
   239  00e0 a92f               	lda #'/'
   240  00e2 8f12fc1b           	sta IO_CON_CHAROUT
   241  00e6 8f13fc1b           	sta IO_CON_REGISTER
   242  00ea a63a               	ldx mondump
   243  00ec 204706             	jsr+2 prhex16
   244  00ef a92d               	lda #'-'
   245  00f1 8f12fc1b           	sta IO_CON_CHAROUT
   246  00f5 8f13fc1b           	sta IO_CON_REGISTER
   247  00f9 a920               	lda #' '
   248  00fb 8f12fc1b           	sta IO_CON_CHAROUT
   249  00ff 8f13fc1b           	sta IO_CON_REGISTER
   250  0103 60                 	rts
   251                          	
   252                          adjdumpaddr					;add 8 to dump address
   253  0104 c230               	rep #$30
   254                          	!al
   255  0106 a53a               	lda mondump
   256  0108 18                 	clc
   257  0109 690800             	adc #$0008
   258  010c 853a               	sta mondump
   259  010e e220               	sep #$20
   260                          	!as
   261  0110 08                 	php						;save carry state.. did we carry to the bank?
   262  0111 a53c               	lda mondump_h
   263  0113 6900               	adc #$00
   264  0115 853c               	sta mondump_h
   265  0117 28                 	plp
   266  0118 60                 	rts
   267                          
   268                          	!zone fpcmd
   269                          fphelp
   270  0119 a20318             	ldx #fphelpmsg
   271  011c 863d               	stx dpla
   272  011e a91c               	lda #$1c
   273  0120 853f               	sta dpla_h
   274  0122 2210151c           	jsl l_prcdpla
   275  0126 4c3304             	jmp moncmd
   276                          fpcmd
   277  0129 203c00             	jsr parse_getchar
   278  012c c93f               	cmp #'?'
   279  012e f0e9               	beq fphelp
   280  0130 c944               	cmp #'D'
   281  0132 d003               	bne .fpcmd1
   282  0134 4cac02             	jmp fpdisp
   283                          .fpcmd1
   284  0137 c943               	cmp #'C'
   285  0139 d003               	bne .fpcmd2
   286  013b 4c8702             	jmp fploadconst
   287                          .fpcmd2
   288  013e c92a               	cmp #'*'
   289  0140 d003               	bne .fpcmd6
   290  0142 4c1b02             	jmp fpmultiply
   291                          .fpcmd6
   292  0145 c92f               	cmp #'/'
   293  0147 d003               	bne .fpcmd5
   294  0149 4c3602             	jmp fpdivide
   295                          .fpcmd5
   296  014c c92b               	cmp #'+'
   297  014e d003               	bne .fpcmd4
   298  0150 4c5102             	jmp fpadd
   299                          .fpcmd4
   300  0153 c92d               	cmp #'-'
   301  0155 d003               	bne .fpcmd3
   302  0157 4c6c02             	jmp fpsubtract
   303                          .fpcmd3
   304  015a c94e               	cmp #'N'
   305  015c d003               	bne .fpcmdln
   306  015e 4ce501             	jmp fpln
   307                          .fpcmdln
   308  0161 c945               	cmp #'E'
   309  0163 d003               	bne .fpcmdexp
   310  0165 4c0002             	jmp fpexp
   311                          .fpcmdexp
   312  0168 c949               	cmp #'I'
   313  016a f043               	beq fpiload
   314  016c c956               	cmp #'V'
   315  016e f05a               	beq fpisave
   316  0170 4cc703             	jmp monerror			;unrecognized FP command so fall thru to syntax error
   317                          
   318                          fpgetmask					;construct mask from size specifier, carry set if unregognized
   319  0173 203c00             	jsr parse_getchar
   320  0176 c946               	cmp #'F'
   321  0178 d006               	bne .local1
   322  017a a900               	lda #$00
   323  017c 8529               	sta fpmask				;set bits 5/7 of fp mask to 0
   324  017e 8016               	bra .local4
   325                          .local1
   326  0180 c944               	cmp #'D'
   327  0182 d006               	bne .local2
   328  0184 a980               	lda #$80				;bit 7=1, bit 5=0
   329  0186 8529               	sta fpmask
   330  0188 800c               	bra .local4
   331                          .local2
   332  018a c945               	cmp #'E'
   333  018c d006               	bne .local3
   334  018e a920               	lda #$20				;bit 7=0, bit 5=1
   335  0190 8529               	sta fpmask
   336  0192 8002               	bra .local4
   337                          .local3
   338  0194 38                 	sec						;unknown size
   339  0195 60                 	rts
   340                          .local4
   341  0196 18                 	clc
   342  0197 60                 	rts
   343                          	
   344                          fpgetregspec
   345  0198 203c00             	jsr parse_getchar		;set fpregspec to 00 or 40 depending on register specified
   346  019b c941               	cmp #'A'
   347  019d d004               	bne .localgrs1
   348  019f 6428               	stz fpregspec
   349  01a1 8008               	bra .localgrs3
   350                          .localgrs1
   351  01a3 c942               	cmp #'B'
   352  01a5 d006               	bne .localgrs4
   353  01a7 a940               	lda #$40
   354  01a9 8528               	sta fpregspec
   355                          .localgrs3
   356  01ab 18                 	clc
   357  01ac 60                 	rts
   358                          .localgrs4
   359  01ad 38                 	sec
   360  01ae 60                 	rts
   361                          
   362                          fpiload
   363  01af 207301             	jsr fpgetmask
   364  01b2 9003               	bcc .fpil1
   365  01b4 4cc703             	jmp monerror
   366                          .fpil1
   367  01b7 209801             	jsr fpgetregspec
   368  01ba 9003               	bcc .fpil2
   369  01bc 4cc703             	jmp monerror
   370                          .fpil2
   371  01bf a529               	lda fpmask
   372  01c1 0528               	ora fpregspec
   373  01c3 8f47fc1b           	sta IO_FP_ILOAD
   374  01c7 4c3304             	jmp moncmd
   375                          
   376                          fpisave
   377  01ca 207301             	jsr fpgetmask
   378  01cd 9003               	bcc .fpis1
   379  01cf 4cc703             	jmp monerror
   380                          .fpis1
   381  01d2 209801             	jsr fpgetregspec
   382  01d5 9003               	bcc .fpis2
   383  01d7 4cc703             	jmp monerror
   384                          .fpis2
   385  01da a529               	lda fpmask
   386  01dc 0528               	ora fpregspec
   387  01de 8f48fc1b           	sta IO_FP_ISAVE
   388  01e2 4c3304             	jmp moncmd
   389                          
   390                          fpln
   391  01e5 207301             	jsr fpgetmask
   392  01e8 9003               	bcc .fpln1
   393  01ea 4cc703             	jmp monerror
   394                          .fpln1
   395  01ed 209801             	jsr fpgetregspec
   396  01f0 9003               	bcc .fpln2
   397  01f2 4cc703             	jmp monerror
   398                          .fpln2
   399  01f5 a529               	lda fpmask
   400  01f7 0528               	ora fpregspec
   401  01f9 8f46fc1b           	sta IO_FP_LN
   402  01fd 4c3304             	jmp moncmd
   403                          
   404                          fpexp
   405  0200 207301             	jsr fpgetmask
   406  0203 9003               	bcc .fpexp1
   407  0205 4cc703             	jmp monerror
   408                          .fpexp1
   409  0208 209801             	jsr fpgetregspec
   410  020b 9003               	bcc .fpexp2
   411  020d 4cc703             	jmp monerror
   412                          .fpexp2
   413  0210 a529               	lda fpmask
   414  0212 0528               	ora fpregspec
   415  0214 8f49fc1b           	sta IO_FP_EXP
   416  0218 4c3304             	jmp moncmd
   417                          
   418                          fpmultiply
   419  021b 207301             	jsr fpgetmask
   420  021e 9003               	bcc .fpmultiply1
   421  0220 4cc703             	jmp monerror
   422                          .fpmultiply1
   423  0223 209801             	jsr fpgetregspec
   424  0226 9003               	bcc .fpmultiply2
   425  0228 4cc703             	jmp monerror
   426                          .fpmultiply2
   427  022b a529               	lda fpmask
   428  022d 0528               	ora fpregspec
   429  022f 8f42fc1b           	sta IO_FP_MULTIPLY
   430  0233 4c3304             	jmp moncmd
   431                          	
   432                          fpdivide
   433  0236 207301             	jsr fpgetmask
   434  0239 9003               	bcc .fpdivide1
   435  023b 4cc703             	jmp monerror
   436                          .fpdivide1
   437  023e 209801             	jsr fpgetregspec
   438  0241 9003               	bcc .fpdivide2
   439  0243 4cc703             	jmp monerror
   440                          .fpdivide2
   441  0246 a529               	lda fpmask
   442  0248 0528               	ora fpregspec
   443  024a 8f43fc1b           	sta IO_FP_DIVIDE
   444  024e 4c3304             	jmp moncmd
   445                          	
   446                          fpadd
   447  0251 207301             	jsr fpgetmask
   448  0254 9003               	bcc .fpadd1
   449  0256 4cc703             	jmp monerror
   450                          .fpadd1
   451  0259 209801             	jsr fpgetregspec
   452  025c 9003               	bcc .fpadd2
   453  025e 4cc703             	jmp monerror
   454                          .fpadd2
   455  0261 a529               	lda fpmask
   456  0263 0528               	ora fpregspec
   457  0265 8f44fc1b           	sta IO_FP_ADD
   458  0269 4c3304             	jmp moncmd
   459                          	
   460                          fpsubtract
   461  026c 207301             	jsr fpgetmask
   462  026f 9003               	bcc .fpsubtract1
   463  0271 4cc703             	jmp monerror
   464                          .fpsubtract1
   465  0274 209801             	jsr fpgetregspec
   466  0277 9003               	bcc .fpsubtract2
   467  0279 4cc703             	jmp monerror
   468                          .fpsubtract2
   469  027c a529               	lda fpmask
   470  027e 0528               	ora fpregspec
   471  0280 8f45fc1b           	sta IO_FP_SUBTRACT
   472  0284 4c3304             	jmp moncmd
   473                          	
   474                          fploadconst
   475  0287 207301             	jsr fpgetmask
   476  028a 9003               	bcc .fploadconst1
   477  028c 4cc703             	jmp monerror
   478                          .fploadconst1
   479  028f 209801             	jsr fpgetregspec
   480  0292 9003               	bcc .fploadconst2
   481  0294 4cc703             	jmp monerror
   482                          .fploadconst2
   483  0297 204b00             	jsr parse_addr			;get const specifier
   484  029a c230               	rep #$30
   485  029c 98                 	tya
   486  029d e220               	sep #$20
   487  029f 291f               	and #$1f				;we're only interested in values 0-31
   488  02a1 0529               	ora fpmask
   489  02a3 0528               	ora fpregspec
   490  02a5 8f40fc1b           	sta IO_FP_INIT_CONSTANT
   491  02a9 4c3304             	jmp moncmd
   492                          
   493                          fpdisp
   494  02ac 207301             	jsr fpgetmask
   495  02af 9022               	bcc fpdisp2
   496  02b1 4cc703             	jmp monerror
   497                          fpfacctxt
   498  02b4 464143433a20       	!tx "FACC: "
   499  02ba 00                 	!byte $00
   500                          fpfargtxt
   501  02bb 464152473a20       	!tx "FARG: "
   502  02c1 00                 	!byte $00
   503                          fpcondtxt
   504  02c2 4650434f4e443a20   	!tx "FPCOND: "
   505  02ca 00                 	!byte $00
   506                          fpinttxt
   507  02cb 4650494e543a20     	!tx "FPINT: "
   508  02d2 00                 	!byte $00
   509                          fpdisp2
   510  02d3 a2b402             	ldx #fpfacctxt			;print FACC: tag
   511  02d6 863d               	stx dpla
   512  02d8 a91c               	lda #$1c
   513  02da 853f               	sta dpla_h
   514  02dc 2210151c           	jsl l_prcdpla
   515  02e0 a20900             	ldx #9
   516  02e3 a529               	lda fpmask
   517  02e5 2920               	and #$20
   518  02e7 d00c               	bne .facchex			;bit 5 set, so fall through and print 10 bytes
   519  02e9 a20700             	ldx #7
   520  02ec a529               	lda fpmask
   521  02ee 2980               	and #$80
   522  02f0 d003               	bne .facchex			;bit 5 clear, but bit 7 set, print 8 bytes
   523  02f2 a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   524                          .facchex					;print X number of hex bytes in reverse order
   525  02f5 bfe0fc1b           	lda FPACCUMULATOR,x
   526  02f9 205106             	jsr+2 prhex
   527  02fc ca                 	dex
   528  02fd 10f6               	bpl .facchex
   529  02ff a529               	lda fpmask
   530  0301 8f41fc1b           	sta IO_FP_TO_ASCII
   531  0305 a92f               	lda #'/'
   532  0307 8f12fc1b           	sta IO_CON_CHAROUT
   533  030b 8f13fc1b           	sta IO_CON_REGISTER
   534  030f a2c0fc             	ldx #FPASCII_LO16
   535  0312 863d               	stx dpla
   536  0314 a91b               	lda #$1b
   537  0316 853f               	sta dpla_h
   538  0318 2210151c           	jsl l_prcdpla
   539  031c 8f17fc1b           	sta IO_CON_CR
   540                          	
   541  0320 a2bb02             	ldx #fpfargtxt			;print FARG: tag
   542  0323 863d               	stx dpla
   543  0325 a91c               	lda #$1c
   544  0327 853f               	sta dpla_h
   545  0329 2210151c           	jsl l_prcdpla
   546  032d a20900             	ldx #9
   547  0330 a529               	lda fpmask
   548  0332 2920               	and #$20
   549  0334 d00c               	bne .farghex			;bit 5 set, so fall through and print 10 bytes
   550  0336 a20700             	ldx #7
   551  0339 a529               	lda fpmask
   552  033b 2980               	and #$80
   553  033d d003               	bne .farghex			;bit 5 clear, but bit 7 set, print 8 bytes
   554  033f a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   555                          .farghex					;print X number of hex bytes in reverse order
   556  0342 bff0fc1b           	lda FPARGUMENT,x
   557  0346 205106             	jsr+2 prhex
   558  0349 ca                 	dex
   559  034a 10f6               	bpl .farghex
   560  034c a529               	lda fpmask
   561  034e 0940               	ora #$40				;select FARG this time
   562  0350 8f41fc1b           	sta IO_FP_TO_ASCII
   563  0354 a92f               	lda #'/'
   564  0356 8f12fc1b           	sta IO_CON_CHAROUT
   565  035a 8f13fc1b           	sta IO_CON_REGISTER
   566  035e a2c0fc             	ldx #FPASCII_LO16
   567  0361 863d               	stx dpla
   568  0363 a91b               	lda #$1b
   569  0365 853f               	sta dpla_h
   570  0367 2210151c           	jsl l_prcdpla
   571  036b 8f17fc1b           	sta IO_CON_CR
   572                          	
   573  036f a2c202             	ldx #fpcondtxt			;print FPCOND: tag
   574  0372 863d               	stx dpla
   575  0374 a91c               	lda #$1c
   576  0376 853f               	sta dpla_h
   577  0378 2210151c           	jsl l_prcdpla
   578  037c a920               	lda #' '
   579  037e 8f12fc1b           	sta IO_CON_CHAROUT
   580  0382 8f13fc1b           	sta IO_CON_REGISTER
   581  0386 afbffc1b           	lda FPCOND
   582  038a 205106             	jsr+2 prhex
   583  038d 8f17fc1b           	sta IO_CON_CR
   584                          	
   585  0391 a2cb02             	ldx #fpinttxt			;print FPINT tab
   586  0394 863d               	stx dpla
   587  0396 a91c               	lda #$1c
   588  0398 853f               	sta dpla_h
   589  039a 2210151c           	jsl l_prcdpla
   590  039e a920               	lda #' '
   591  03a0 8f12fc1b           	sta IO_CON_CHAROUT
   592  03a4 8f13fc1b           	sta IO_CON_REGISTER
   593  03a8 a20700             	ldx #7
   594                          .fpdisp3
   595  03ab bfd8fc1b           	lda FPINT,x
   596  03af 205106             	jsr+2 prhex
   597  03b2 ca                 	dex
   598  03b3 10f6               	bpl .fpdisp3
   599  03b5 8f17fc1b           	sta IO_CON_CR
   600                          	
   601  03b9 4c3304             	jmp moncmd
   602                          	
   603                          bankcmd
   604  03bc 204b00             	jsr parse_addr
   605  03bf 9006               	bcc monerror
   606  03c1 98                 	tya
   607  03c2 853c               	sta mondump_h
   608  03c4 4c3304             	jmp moncmd
   609                          monerror
   610  03c7 a2d703             	ldx #monsynerr
   611  03ca 863d               	stx dpla
   612  03cc a91c               	lda #$1c
   613  03ce 853f               	sta dpla_h
   614  03d0 2210151c           	jsl l_prcdpla
   615  03d4 4c3304             	jmp moncmd
   616                          monsynerr
   617  03d7 53796e7461782065...	!tx "Syntax error!"
   618  03e4 0d00               	!byte $0d, $00
   619                          
   620                          colorcmd
   621  03e6 204b00             	jsr parse_addr
   622  03e9 90dc               	bcc monerror
   623  03eb 98                 	tya
   624  03ec 8f11fc1b           	sta IO_CON_COLOR
   625  03f0 4c3304             	jmp moncmd
   626                          	
   627                          modecmd
   628  03f3 204b00             	jsr parse_addr
   629  03f6 90cf               	bcc monerror
   630  03f8 98                 	tya
   631  03f9 c908               	cmp #$08
   632  03fb 90ca               	bcc monerror
   633  03fd c90a               	cmp #$0a
   634  03ff b0c6               	bcs monerror
   635  0401 8f20fc1b           	sta IO_VIDMODE
   636  0405 a900               	lda #$00
   637  0407 8f14fc1b           	sta IO_CON_CURSORH
   638  040b 8f15fc1b           	sta IO_CON_CURSORV
   639  040f a920               	lda #$20
   640  0411 8f12fc1b           	sta IO_CON_CHAROUT
   641  0415 8f10fc1b           	sta IO_CON_CLS
   642  0419 4c3304             	jmp moncmd
   643                          	
   644                          monstart				;main entry point for system monitor
   645  041c 4b                 	phk
   646  041d ab                 	plb
   647  041e c210               	rep #$10
   648                          	!rl
   649  0420 e220               	sep #$20
   650                          	!as
   651  0422 a20000             	ldx #$0000
   652  0425 863a               	stx mondump
   653  0427 a91c               	lda #$1c
   654  0429 853c               	sta mondump_h
   655  042b a944               	lda #'D'
   656  042d 8536               	sta monlast
   657  042f 642d               	stz alarge			;disassemble/assemble immediates as 8 bit until REP says otherwise
   658  0431 642e               	stz xlarge
   659                          	
   660                          	!zone moncmd
   661                          moncmd
   662  0433 a92a               	lda #promptchar
   663  0435 8f12fc1b           	sta IO_CON_CHAROUT
   664  0439 8f13fc1b           	sta IO_CON_REGISTER
   665  043d 228e141c           	jsl l_getline
   666  0441 226c141c           	jsl l_ucline
   667  0445 203200             	jsr parse_setup
   668  0448 203c00             	jsr parse_getchar
   669                          .local3
   670  044b c951               	cmp #'Q'
   671  044d d003               	bne .localq
   672  044f 4cd304             	jmp haltcmd
   673                          .localq
   674  0452 c944               	cmp #'D'
   675  0454 d003               	bne .local4
   676  0456 4c9605             	jmp+2 dumpcmd
   677                          .local4
   678  0459 c90d               	cmp #$0d
   679  045b d008               	bne .local2
   680  045d a536               	lda monlast			;recall previously executed command
   681  045f c920               	cmp #$20			;make sure it isn't a control character
   682  0461 b0e8               	bcs .local3			;and retry it
   683  0463 80ce               	bra moncmd			;else recycle and try a new command
   684                          .local2
   685  0465 c941               	cmp #'A'
   686  0467 d003               	bne .localb
   687  0469 4c0005             	jmp asciidumpcmd
   688                          .localb
   689  046c c942               	cmp #'B'
   690  046e d003               	bne .local5
   691  0470 4cbc03             	jmp+2 bankcmd
   692                          .local5
   693  0473 c943               	cmp #'C'
   694  0475 d003               	bne .local6
   695  0477 4ce603             	jmp+2 colorcmd
   696                          .local6
   697  047a c94d               	cmp #'M'
   698  047c d003               	bne .local7
   699  047e 4cf303             	jmp+2 modecmd
   700                          .local7
   701  0481 c945               	cmp #'E'
   702  0483 d003               	bne .local8
   703  0485 4c7106             	jmp+2 entercmd
   704                          .local8
   705  0488 c94c               	cmp #'L'
   706  048a d003               	bne .local9
   707  048c 4c9f06             	jmp+2 listcmd
   708                          .local9
   709  048f c93f               	cmp #'?'
   710  0491 f030               	beq helpcmd
   711  0493 c946               	cmp #'F'
   712  0495 f026               	beq .localfp
   713  0497 c947               	cmp #'G'
   714  0499 d003               	bne .local10
   715  049b 4c970f             	jmp gocmd
   716                          .local10
   717  049e c921               	cmp #'!'
   718  04a0 d003               	bne .local11
   719  04a2 4cb711             	jmp asmcmd
   720                          .local11
   721  04a5 c957               	cmp #'W'
   722  04a7 d003               	bne .local12
   723  04a9 4c4f11             	jmp widthcmd
   724                          .local12
   725  04ac c95a               	cmp #'Z'
   726  04ae d003               	bne .local13
   727  04b0 4c2b10             	jmp basiccmd
   728                          .local13
   729  04b3 c950               	cmp #'P'
   730  04b5 d003               	bne .local14
   731  04b7 4cf904             	jmp filercmd
   732                          .local14
   733  04ba 4c3304             	jmp moncmd
   734                          .localfp
   735  04bd 202901             	jsr fpcmd
   736  04c0 4c3304             	jmp moncmd
   737                          	
   738                          helpcmd
   739  04c3 a2c415             	ldx #helpmsg
   740  04c6 863d               	stx dpla
   741  04c8 a91c               	lda #$1c
   742  04ca 853f               	sta dpla_h
   743  04cc 2210151c           	jsl l_prcdpla
   744  04d0 4c3304             	jmp moncmd
   745                          	
   746                          haltcmd
   747  04d3 a2e104             	ldx #haltmsg
   748  04d6 863d               	stx dpla
   749  04d8 a91c               	lda #$1c
   750  04da 853f               	sta dpla_h
   751  04dc 2210151c           	jsl l_prcdpla
   752  04e0 db                 	stp
   753                          haltmsg
   754  04e1 48616c74696e6720...	!tx "Halting 65816 engine.."
   755  04f7 0d00               	!byte $0d,$00
   756                          	
   757                          filercmd
   758  04f9 22181000           	jsl $001018			;P: the ROM filer (through its vector)
   759  04fd 4c3304             	jmp moncmd
   760                          
   761                          	!zone asciidumpcmd
   762                          asciidumpcmd
   763  0500 8536               	sta monlast
   764  0502 204b00             	jsr parse_addr
   765  0505 9021               	bcc .local3
   766  0507 843a               	sty mondump
   767  0509 8433               	sty rangehigh
   768  050b 2435               	bit monrange			;user asking for a range?
   769  050d 1019               	bpl .local3
   770  050f 204b00             	jsr parse_addr			;get the remaining half of the range
   771  0512 8433               	sty rangehigh
   772  0514 a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   773  0516 8535               	sta monrange
   774  0518 a433               	ldy rangehigh
   775  051a d003               	bne .local6
   776  051c 4cc703             	jmp+2 monerror			;top of range can't be zero
   777                          .local6
   778  051f a43a               	ldy mondump
   779  0521 c433               	cpy rangehigh
   780  0523 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   781  0525 4cc703             	jmp+2 monerror
   782                          .local3
   783  0528 20db00             	jsr prdumpaddr
   784  052b a00000             	ldy #$0000
   785                          .local2
   786  052e b73a               	lda [mondump],y
   787  0530 c920               	cmp #$20
   788  0532 b002               	bcs .local4
   789  0534 a92e               	lda #'.'				;substitute control character with a period
   790                          .local4
   791  0536 8f12fc1b           	sta IO_CON_CHAROUT
   792  053a 8f13fc1b           	sta IO_CON_REGISTER
   793  053e c8                 	iny
   794  053f af20fc1b           	lda IO_VIDMODE
   795  0543 c909               	cmp #$09
   796  0545 d007               	bne .lores1
   797  0547 c04000             	cpy #$0040
   798  054a d0e2               	bne .local2
   799  054c 8005               	bra .lores2
   800                          .lores1
   801  054e c01000             	cpy #$0010
   802  0551 d0db               	bne .local2
   803                          .lores2
   804  0553 8f17fc1b           	sta IO_CON_CR
   805  0557 200401             	jsr adjdumpaddr
   806  055a b035               	bcs .local5				;carry to bank, exit even if we're processing a range
   807  055c 200401             	jsr adjdumpaddr
   808  055f b030               	bcs .local5	
   809  0561 af20fc1b           	lda IO_VIDMODE
   810  0565 c909               	cmp #$09
   811  0567 d01e               	bne .lores3
   812  0569 200401             	jsr adjdumpaddr
   813  056c b023               	bcs .local5	
   814  056e 200401             	jsr adjdumpaddr
   815  0571 b01e               	bcs .local5	
   816  0573 200401             	jsr adjdumpaddr
   817  0576 b019               	bcs .local5	
   818  0578 200401             	jsr adjdumpaddr
   819  057b b014               	bcs .local5	
   820  057d 200401             	jsr adjdumpaddr
   821  0580 b00f               	bcs .local5	
   822  0582 200401             	jsr adjdumpaddr
   823  0585 b00a               	bcs .local5	
   824                          .lores3
   825  0587 2435               	bit monrange			;ranges on?
   826  0589 1006               	bpl .local5
   827  058b a433               	ldy rangehigh
   828  058d c43a               	cpy mondump
   829  058f b097               	bcs .local3
   830                          .local5
   831  0591 6435               	stz monrange
   832  0593 4c3304             	jmp moncmd
   833                          	
   834                          	!zone dumpcmd
   835                          dumpcmd
   836  0596 8536               	sta monlast
   837  0598 204b00             	jsr parse_addr
   838  059b 9021               	bcc .local3
   839  059d 843a               	sty mondump				;if address was specified, store 16 bit y at low 16 bits of mondump address
   840  059f 8433               	sty rangehigh
   841  05a1 2435               	bit monrange			;user asking for a range?
   842  05a3 1019               	bpl .local3
   843  05a5 204b00             	jsr parse_addr			;get the remaining half of the range
   844  05a8 8433               	sty rangehigh
   845  05aa a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   846  05ac 8535               	sta monrange
   847  05ae a433               	ldy rangehigh
   848  05b0 d003               	bne .local6
   849  05b2 4cc703             	jmp+2 monerror			;top of range can't be zero
   850                          .local6
   851  05b5 a43a               	ldy mondump
   852  05b7 c433               	cpy rangehigh
   853  05b9 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   854  05bb 4cc703             	jmp+2 monerror
   855                          .local3
   856  05be 20db00             	jsr prdumpaddr
   857  05c1 a00000             	ldy #$0000
   858                          .local2
   859  05c4 b73a               	lda [mondump],y
   860  05c6 205106             	jsr+2 prhex
   861  05c9 a920               	lda #' '
   862  05cb 8f12fc1b           	sta IO_CON_CHAROUT
   863  05cf 8f13fc1b           	sta IO_CON_REGISTER
   864  05d3 c8                 	iny
   865  05d4 af20fc1b           	lda IO_VIDMODE
   866  05d8 c909               	cmp #$09
   867  05da d03e               	bne .lores1
   868  05dc c01000             	cpy #$0010
   869  05df d0e3               	bne .local2
   870  05e1 a920               	lda #' '
   871  05e3 8f12fc1b           	sta IO_CON_CHAROUT
   872  05e7 8f13fc1b           	sta IO_CON_REGISTER
   873  05eb a92d               	lda #'-'
   874  05ed 8f12fc1b           	sta IO_CON_CHAROUT
   875  05f1 8f13fc1b           	sta IO_CON_REGISTER
   876  05f5 a920               	lda #' '
   877  05f7 8f12fc1b           	sta IO_CON_CHAROUT
   878  05fb 8f13fc1b           	sta IO_CON_REGISTER
   879  05ff a00000             	ldy #$0000				;print 16 bytes as ASCII... bonus when in mode 9!
   880                          .asc2
   881  0602 b73a               	lda [mondump],y
   882  0604 c920               	cmp #$20
   883  0606 b002               	bcs .asc4
   884  0608 a92e               	lda #'.'				;substitute control character with a period
   885                          .asc4
   886  060a 8f12fc1b           	sta IO_CON_CHAROUT
   887  060e 8f13fc1b           	sta IO_CON_REGISTER
   888  0612 c8                 	iny
   889  0613 c01000             	cpy #$0010
   890  0616 d0ea               	bne .asc2
   891  0618 8005               	bra .lores2
   892                          .lores1
   893  061a c00800             	cpy #$0008
   894  061d d0a5               	bne .local2
   895                          .lores2
   896  061f 8f17fc1b           	sta IO_CON_CR
   897  0623 200401             	jsr adjdumpaddr
   898  0626 b01a               	bcs .local5				;carry to bank, exit even if we're processing a range
   899  0628 af20fc1b           	lda IO_VIDMODE
   900  062c c909               	cmp #$09
   901  062e d005               	bne .lores3
   902  0630 200401             	jsr adjdumpaddr
   903  0633 b00d               	bcs .local5
   904                          .lores3
   905  0635 2435               	bit monrange			;ranges on?
   906  0637 1009               	bpl .local5
   907  0639 a433               	ldy rangehigh
   908  063b c43a               	cpy mondump
   909  063d 9003               	bcc .local5
   910  063f 4cbe05             	jmp+2 .local3
   911                          .local5
   912  0642 6435               	stz monrange
   913  0644 4c3304             	jmp moncmd
   914                          	
   915                          prhex16
   916  0647 c230               	rep #$30
   917  0649 8a                 	txa
   918  064a e220               	sep #$20
   919  064c eb                 	xba
   920  064d 205106             	jsr+2 prhex
   921  0650 eb                 	xba
   922                          prhex
   923  0651 48                 	pha
   924  0652 4a                 	lsr
   925  0653 4a                 	lsr
   926  0654 4a                 	lsr
   927  0655 4a                 	lsr
   928  0656 205c06             	jsr+2 prhexnib
   929  0659 68                 	pla
   930  065a 290f               	and #$0f
   931                          prhexnib
   932  065c 0930               	ora #$30
   933  065e c93a               	cmp #$3a
   934  0660 9003               	bcc prhexnofix
   935  0662 18                 	clc
   936  0663 6907               	adc #$07
   937                          prhexnofix
   938  0665 8f12fc1b           	sta IO_CON_CHAROUT
   939  0669 8f13fc1b           	sta IO_CON_REGISTER
   940  066d 60                 	rts
   941                          
   942                          	!zone entercmd
   943                          .local1
   944  066e 4cc703             	jmp monerror
   945                          entercmd
   946  0671 204b00             	jsr parse_addr
   947  0674 90f8               	bcc .local1			;address is mandatory
   948  0676 2435               	bit monrange
   949  0678 30f4               	bmi .local1			;ranges not allowed
   950  067a 8430               	sty enterbytes
   951  067c a53c               	lda mondump_h
   952  067e 8532               	sta enterbytes_h	;retrieve bank from mondump
   953                          .local2
   954  0680 204b00             	jsr parse_addr		;start grabbing bytes
   955  0683 9017               	bcc .enterdone
   956  0685 2435               	bit monrange
   957  0687 30e5               	bmi .local1			;stop that happening here too
   958  0689 c230               	rep #$30
   959  068b 98                 	tya
   960  068c e220               	sep #$20			;get low byte of parsed address into A
   961  068e 8730               	sta [enterbytes]
   962  0690 e630               	inc enterbytes
   963  0692 d006               	bne .local3
   964  0694 e631               	inc enterbytes_m
   965  0696 d002               	bne .local3
   966  0698 e632               	inc enterbytes_h
   967                          .local3
   968  069a 80e4               	bra .local2
   969                          .enterdone
   970  069c 4c3304             	jmp moncmd
   971                          	
   972                          	!zone listcmd
   973                          listcmd
   974  069f 203a0f             	jsr gethex24
   975  06a2 9003               	bcc .listmany				;address is optional (6 digits sets the bank too)
   976  06a4 20880f             	jsr setaddr
   977                          .listmany
   978  06a7 af20fc1b           	lda IO_VIDMODE
   979  06ab c909               	cmp #$09
   980  06ad d005               	bne .listmany1
   981  06af a22000             	ldx #32
   982  06b2 8003               	bra .listmany2
   983                          .listmany1
   984  06b4 a20f00             	ldx #15
   985                          .listmany2
   986  06b7 da                 	phx
   987  06b8 20c206             	jsr+2 .listsingle
   988  06bb fa                 	plx
   989  06bc ca                 	dex
   990  06bd d0f8               	bne .listmany2
   991  06bf 4c3304             	jmp moncmd
   992                          listone					;(the assembler lists through here too)
   993                          .listsingle
   994  06c2 a00000             	ldy #$0000
   995  06c5 20db00             	jsr prdumpaddr
   996  06c8 a73a               	lda [mondump]			;follow REP/SEP so immediates have the right size
   997  06ca c9c2               	cmp #$c2
   998  06cc f017               	beq .trrep
   999  06ce c9e2               	cmp #$e2
  1000  06d0 d02a               	bne .trdone
  1001  06d2 a00100             	ldy #$0001
  1002  06d5 b73a               	lda [mondump],y
  1003  06d7 8920               	bit #$20
  1004  06d9 f002               	beq .trs1
  1005  06db 642d               	stz alarge
  1006                          .trs1
  1007  06dd 8910               	bit #$10
  1008  06df f01b               	beq .trdone
  1009  06e1 642e               	stz xlarge
  1010  06e3 8017               	bra .trdone
  1011                          .trrep
  1012  06e5 a00100             	ldy #$0001
  1013  06e8 b73a               	lda [mondump],y
  1014  06ea aa                 	tax
  1015  06eb 2920               	and #$20
  1016  06ed f004               	beq .trr1
  1017  06ef a980               	lda #$80
  1018  06f1 852d               	sta alarge
  1019                          .trr1
  1020  06f3 8a                 	txa
  1021  06f4 2910               	and #$10
  1022  06f6 f004               	beq .trdone
  1023  06f8 a980               	lda #$80
  1024  06fa 852e               	sta xlarge
  1025                          .trdone
  1026  06fc a900               	lda #$00
  1027  06fe eb                 	xba					;clear B
  1028  06ff a73a               	lda [mondump]				;get opcode
  1029  0701 48                 	pha					;save opcode
  1030  0702 aa                 	tax
  1031  0703 bdac0b             	lda mnemlenmode,x
  1032  0706 4a                 	lsr
  1033  0707 4a                 	lsr
  1034  0708 4a                 	lsr
  1035  0709 4a                 	lsr
  1036  070a 4a                 	lsr					;isolage opcode len
  1037  070b 852f               	sta scratch1
  1038  070d a73a               	lda [mondump]
  1039  070f 204d0b             	jsr+2 is816
  1040  0712 a52f               	lda scratch1
  1041  0714 aa                 	tax
  1042  0715 a00000             	ldy #$0000
  1043                          .nextbyte
  1044  0718 b73a               	lda [mondump],y
  1045  071a 205106             	jsr prhex			;print hex
  1046  071d a920               	lda #' '
  1047  071f 8f12fc1b           	sta IO_CON_CHAROUT
  1048  0723 8f13fc1b           	sta IO_CON_REGISTER	;print space
  1049  0727 c8                 	iny
  1050  0728 ca                 	dex
  1051  0729 d0ed               	bne .nextbyte
  1052  072b a920               	lda #' '
  1053  072d 20050f             	jsr prch			;(a gap where the cursor can't be moved)
  1054  0730 a916               	lda #$16
  1055  0732 8f14fc1b           	sta IO_CON_CURSORH	;tab over
  1056  0736 68                 	pla					;get opcode back
  1057  0737 aa                 	tax
  1058  0738 bdac0c             	lda mnemlist,x
  1059  073b 8530               	sta enterbytes
  1060  073d 6431               	stz enterbytes_m	;save for 16 bit add
  1061  073f da                 	phx					;stash our opcode
  1062  0740 c230               	rep #$30
  1063                          	!al
  1064  0742 29ff00             	and #$00ff			;switch to 16 bits, clear top
  1065  0745 0a                 	asl
  1066  0746 18                 	clc
  1067  0747 6530               	adc enterbytes		;multiply by 3
  1068  0749 aa                 	tax
  1069  074a e220               	sep #$20
  1070                          	!as
  1071  074c bdac0d             	lda mnems, x
  1072  074f 8f12fc1b           	sta IO_CON_CHAROUT
  1073  0753 8f13fc1b           	sta IO_CON_REGISTER
  1074  0757 e8                 	inx
  1075  0758 bdac0d             	lda mnems, x
  1076  075b 8f12fc1b           	sta IO_CON_CHAROUT
  1077  075f 8f13fc1b           	sta IO_CON_REGISTER
  1078  0763 e8                 	inx
  1079  0764 bdac0d             	lda mnems, x
  1080  0767 8f12fc1b           	sta IO_CON_CHAROUT
  1081  076b 8f13fc1b           	sta IO_CON_REGISTER
  1082  076f a920               	lda #' '
  1083  0771 8f12fc1b           	sta IO_CON_CHAROUT
  1084  0775 8f13fc1b           	sta IO_CON_REGISTER
  1085  0779 fa                 	plx					;get our opcode back in index
  1086  077a a900               	lda #$00
  1087  077c eb                 	xba					;clear top byte of A if it's dirty
  1088  077d bdac0b             	lda mnemlenmode,x
  1089  0780 291f               	and #$1f			;isolate the addressing mode
  1090  0782 0a                 	asl					;multiply by two
  1091  0783 aa                 	tax
  1092  0784 fc7e0b             	jsr (listamod,x)
  1093  0787 af20fc1b           	lda IO_VIDMODE
  1094  078b c909               	cmp #$09
  1095  078d d02b               	bne .fixup1
  1096  078f a920               	lda #' '
  1097  0791 20050f             	jsr prch
  1098  0794 20050f             	jsr prch			;(a gap where the cursor can't be moved, like tconsole)
  1099  0797 a925               	lda #$25
  1100  0799 8f14fc1b           	sta IO_CON_CURSORH		;tab over and print our bytes as ASCII in 80 column mode
  1101  079d e230               	sep #$30				;8 bit indexes here
  1102                          	!rs
  1103  079f a000               	ldy #$00				;print disassembly bytes as ASCII... bonus when in mode 9!
  1104                          .asc2
  1105  07a1 b73a               	lda [mondump],y
  1106  07a3 c920               	cmp #$20
  1107  07a5 9004               	bcc .asc3
  1108  07a7 c97f               	cmp #$7f
  1109  07a9 9002               	bcc .asc4
  1110                          .asc3
  1111  07ab a92e               	lda #'.'				;substitute control and high characters with a period
  1112                          .asc4
  1113  07ad 8f12fc1b           	sta IO_CON_CHAROUT
  1114  07b1 8f13fc1b           	sta IO_CON_REGISTER
  1115  07b5 c8                 	iny
  1116  07b6 c42f               	cpy scratch1
  1117  07b8 d0e7               	bne .asc2
  1118                          .fixup1
  1119  07ba c210               	rep #$10
  1120                          	!rl
  1121  07bc 8f17fc1b           	sta IO_CON_CR
  1122                          .fixup
  1123  07c0 a52f               	lda scratch1		;get our fixup
  1124  07c2 18                 	clc
  1125  07c3 653a               	adc mondump
  1126  07c5 853a               	sta mondump
  1127  07c7 a53b               	lda mondump_m
  1128  07c9 6900               	adc #$00
  1129  07cb 853b               	sta mondump_m
  1130  07cd a53c               	lda mondump_h
  1131  07cf 6900               	adc #$00
  1132  07d1 853c               	sta mondump_h
  1133                          .goback
  1134  07d3 60                 	rts
  1135                          
  1136                          amod0
  1137  07d4 a924               	lda #'$'
  1138  07d6 8f12fc1b           	sta IO_CON_CHAROUT
  1139  07da 8f13fc1b           	sta IO_CON_REGISTER
  1140  07de a00100             	ldy #$0001
  1141  07e1 b73a               	lda [mondump],y
  1142  07e3 205106             	jsr prhex
  1143  07e6 60                 	rts
  1144                          amod1
  1145  07e7 a928               	lda #'('
  1146  07e9 8f12fc1b           	sta IO_CON_CHAROUT
  1147  07ed 8f13fc1b           	sta IO_CON_REGISTER
  1148  07f1 a924               	lda #'$'
  1149  07f3 8f12fc1b           	sta IO_CON_CHAROUT
  1150  07f7 8f13fc1b           	sta IO_CON_REGISTER
  1151  07fb a00100             	ldy #$0001
  1152  07fe b73a               	lda [mondump],y
  1153  0800 205106             	jsr prhex
  1154  0803 a92c               	lda #','
  1155  0805 8f12fc1b           	sta IO_CON_CHAROUT
  1156  0809 8f13fc1b           	sta IO_CON_REGISTER
  1157  080d a958               	lda #'X'
  1158  080f 8f12fc1b           	sta IO_CON_CHAROUT
  1159  0813 8f13fc1b           	sta IO_CON_REGISTER
  1160  0817 a929               	lda #')'
  1161  0819 8f12fc1b           	sta IO_CON_CHAROUT
  1162  081d 8f13fc1b           	sta IO_CON_REGISTER
  1163  0821 60                 	rts
  1164                          amod2
  1165  0822 a00100             	ldy #$0001
  1166  0825 b73a               	lda [mondump],y
  1167  0827 205106             	jsr prhex
  1168  082a a92c               	lda #','
  1169  082c 8f12fc1b           	sta IO_CON_CHAROUT
  1170  0830 8f13fc1b           	sta IO_CON_REGISTER
  1171  0834 a953               	lda #'S'
  1172  0836 8f12fc1b           	sta IO_CON_CHAROUT
  1173  083a 8f13fc1b           	sta IO_CON_REGISTER
  1174  083e 60                 	rts
  1175                          amod3
  1176  083f a95b               	lda #'['
  1177  0841 8f12fc1b           	sta IO_CON_CHAROUT
  1178  0845 8f13fc1b           	sta IO_CON_REGISTER
  1179  0849 a924               	lda #'$'
  1180  084b 8f12fc1b           	sta IO_CON_CHAROUT
  1181  084f 8f13fc1b           	sta IO_CON_REGISTER
  1182  0853 a00100             	ldy #$0001
  1183  0856 b73a               	lda [mondump],y
  1184  0858 205106             	jsr prhex
  1185  085b a95d               	lda #']'
  1186  085d 8f12fc1b           	sta IO_CON_CHAROUT
  1187  0861 8f13fc1b           	sta IO_CON_REGISTER
  1188                          amod4
  1189  0865 60                 	rts
  1190                          	!zone amod5
  1191                          amod5
  1192  0866 a923               	lda #'#'
  1193  0868 8f12fc1b           	sta IO_CON_CHAROUT
  1194  086c 8f13fc1b           	sta IO_CON_REGISTER
  1195  0870 a924               	lda #'$'
  1196  0872 8f12fc1b           	sta IO_CON_CHAROUT
  1197  0876 8f13fc1b           	sta IO_CON_REGISTER
  1198  087a a52f               	lda scratch1
  1199  087c c902               	cmp #$02
  1200  087e f008               	beq .amod508
  1201                          .amod516
  1202  0880 a00200             	ldy #$0002
  1203  0883 b73a               	lda [mondump],y
  1204  0885 205106             	jsr prhex
  1205                          .amod508
  1206  0888 a00100             	ldy #$0001
  1207  088b b73a               	lda [mondump],y
  1208  088d 205106             	jsr prhex
  1209  0890 60                 	rts
  1210                          amod6
  1211  0891 a924               	lda #'$'
  1212  0893 8f12fc1b           	sta IO_CON_CHAROUT
  1213  0897 8f13fc1b           	sta IO_CON_REGISTER
  1214  089b a00200             	ldy #$0002
  1215  089e b73a               	lda [mondump],y
  1216  08a0 205106             	jsr prhex
  1217  08a3 88                 	dey
  1218  08a4 b73a               	lda [mondump],y
  1219  08a6 4c5106             	jmp prhex
  1220                          amod7
  1221  08a9 a924               	lda #'$'
  1222  08ab 8f12fc1b           	sta IO_CON_CHAROUT
  1223  08af 8f13fc1b           	sta IO_CON_REGISTER
  1224  08b3 a00300             	ldy #$0003
  1225  08b6 b73a               	lda [mondump],y
  1226  08b8 205106             	jsr prhex
  1227  08bb 88                 	dey
  1228  08bc b73a               	lda [mondump],y
  1229  08be 205106             	jsr prhex
  1230  08c1 88                 	dey
  1231  08c2 b73a               	lda [mondump],y
  1232  08c4 4c5106             	jmp prhex
  1233                          amod11
  1234  08c7 a00300             	ldy #$0003
  1235  08ca 842a               	sty scratch2			;number of bytes to bump offset
  1236  08cc a00200             	ldy #$0002
  1237  08cf b73a               	lda [mondump],y
  1238  08d1 eb                 	xba
  1239  08d2 88                 	dey
  1240  08d3 b73a               	lda [mondump],y
  1241  08d5 8014               	bra amod8nosign
  1242                          amod8
  1243  08d7 a00200             	ldy #$0002
  1244  08da 842a               	sty scratch2
  1245  08dc a900               	lda #$00
  1246  08de eb                 	xba						;clear high byte of A
  1247                          amod8a
  1248  08df a00100             	ldy #$0001
  1249  08e2 b73a               	lda [mondump],y			;get rel byte
  1250  08e4 1005               	bpl amod8nosign
  1251  08e6 48                 	pha
  1252  08e7 a9ff               	lda #$ff
  1253  08e9 eb                 	xba						;sign extend if negative
  1254  08ea 68                 	pla
  1255                          amod8nosign
  1256  08eb c230               	rep #$30
  1257                          	!al
  1258  08ed 18                 	clc
  1259  08ee 653a               	adc mondump				;add to our current disassembly address
  1260  08f0 18                 	clc
  1261  08f1 652a               	adc scratch2			;add offset for instruction size
  1262  08f3 aa                 	tax
  1263  08f4 e220               	sep #$20
  1264                          	!as
  1265  08f6 a924               	lda #'$'
  1266  08f8 8f12fc1b           	sta IO_CON_CHAROUT
  1267  08fc 8f13fc1b           	sta IO_CON_REGISTER
  1268  0900 204706             	jsr prhex16
  1269  0903 60                 	rts
  1270                          amod9
  1271  0904 a928               	lda #'('
  1272  0906 8f12fc1b           	sta IO_CON_CHAROUT
  1273  090a 8f13fc1b           	sta IO_CON_REGISTER
  1274  090e a924               	lda #'$'
  1275  0910 8f12fc1b           	sta IO_CON_CHAROUT
  1276  0914 8f13fc1b           	sta IO_CON_REGISTER
  1277  0918 a00100             	ldy #$0001
  1278  091b b73a               	lda [mondump],y
  1279  091d 205106             	jsr prhex
  1280  0920 a929               	lda #')'
  1281  0922 8f12fc1b           	sta IO_CON_CHAROUT
  1282  0926 8f13fc1b           	sta IO_CON_REGISTER
  1283  092a a92c               	lda #','
  1284  092c 8f12fc1b           	sta IO_CON_CHAROUT
  1285  0930 8f13fc1b           	sta IO_CON_REGISTER
  1286  0934 a959               	lda #'Y'
  1287  0936 8f12fc1b           	sta IO_CON_CHAROUT
  1288  093a 8f13fc1b           	sta IO_CON_REGISTER
  1289  093e 60                 	rts
  1290                          amoda
  1291  093f a928               	lda #'('
  1292  0941 8f12fc1b           	sta IO_CON_CHAROUT
  1293  0945 8f13fc1b           	sta IO_CON_REGISTER
  1294  0949 a924               	lda #'$'
  1295  094b 8f12fc1b           	sta IO_CON_CHAROUT
  1296  094f 8f13fc1b           	sta IO_CON_REGISTER
  1297  0953 a00100             	ldy #$0001
  1298  0956 b73a               	lda [mondump],y
  1299  0958 205106             	jsr prhex
  1300  095b a929               	lda #')'
  1301  095d 8f12fc1b           	sta IO_CON_CHAROUT
  1302  0961 8f13fc1b           	sta IO_CON_REGISTER
  1303  0965 60                 	rts
  1304                          amodb
  1305  0966 a928               	lda #'('
  1306  0968 8f12fc1b           	sta IO_CON_CHAROUT
  1307  096c 8f13fc1b           	sta IO_CON_REGISTER
  1308  0970 a924               	lda #'$'
  1309  0972 8f12fc1b           	sta IO_CON_CHAROUT
  1310  0976 8f13fc1b           	sta IO_CON_REGISTER
  1311  097a a00100             	ldy #$0001
  1312  097d b73a               	lda [mondump],y
  1313  097f 205106             	jsr prhex
  1314  0982 a92c               	lda #','
  1315  0984 8f12fc1b           	sta IO_CON_CHAROUT
  1316  0988 8f13fc1b           	sta IO_CON_REGISTER
  1317  098c a953               	lda #'S'
  1318  098e 8f12fc1b           	sta IO_CON_CHAROUT
  1319  0992 8f13fc1b           	sta IO_CON_REGISTER
  1320  0996 a929               	lda #')'
  1321  0998 8f12fc1b           	sta IO_CON_CHAROUT
  1322  099c 8f13fc1b           	sta IO_CON_REGISTER
  1323  09a0 a92c               	lda #','
  1324  09a2 8f12fc1b           	sta IO_CON_CHAROUT
  1325  09a6 8f13fc1b           	sta IO_CON_REGISTER
  1326  09aa a959               	lda #'Y'
  1327  09ac 8f12fc1b           	sta IO_CON_CHAROUT
  1328  09b0 8f13fc1b           	sta IO_CON_REGISTER
  1329  09b4 60                 	rts
  1330                          amodc
  1331  09b5 a924               	lda #'$'
  1332  09b7 8f12fc1b           	sta IO_CON_CHAROUT
  1333  09bb 8f13fc1b           	sta IO_CON_REGISTER
  1334  09bf a00100             	ldy #$0001
  1335  09c2 b73a               	lda [mondump],y
  1336  09c4 205106             	jsr prhex
  1337  09c7 a92c               	lda #','
  1338  09c9 8f12fc1b           	sta IO_CON_CHAROUT
  1339  09cd 8f13fc1b           	sta IO_CON_REGISTER
  1340  09d1 a958               	lda #'X'
  1341  09d3 8f12fc1b           	sta IO_CON_CHAROUT
  1342  09d7 8f13fc1b           	sta IO_CON_REGISTER
  1343  09db 60                 	rts
  1344                          amodd
  1345  09dc a95b               	lda #'['
  1346  09de 8f12fc1b           	sta IO_CON_CHAROUT
  1347  09e2 8f13fc1b           	sta IO_CON_REGISTER
  1348  09e6 a924               	lda #'$'
  1349  09e8 8f12fc1b           	sta IO_CON_CHAROUT
  1350  09ec 8f13fc1b           	sta IO_CON_REGISTER
  1351  09f0 a00100             	ldy #$0001
  1352  09f3 b73a               	lda [mondump],y
  1353  09f5 205106             	jsr prhex
  1354  09f8 a95d               	lda #']'
  1355  09fa 8f12fc1b           	sta IO_CON_CHAROUT
  1356  09fe 8f13fc1b           	sta IO_CON_REGISTER
  1357  0a02 a92c               	lda #','
  1358  0a04 8f12fc1b           	sta IO_CON_CHAROUT
  1359  0a08 8f13fc1b           	sta IO_CON_REGISTER
  1360  0a0c a959               	lda #'Y'
  1361  0a0e 8f12fc1b           	sta IO_CON_CHAROUT
  1362  0a12 8f13fc1b           	sta IO_CON_REGISTER
  1363  0a16 60                 	rts
  1364                          amode
  1365  0a17 a924               	lda #'$'
  1366  0a19 8f12fc1b           	sta IO_CON_CHAROUT
  1367  0a1d 8f13fc1b           	sta IO_CON_REGISTER
  1368  0a21 a00200             	ldy #$0002
  1369  0a24 b73a               	lda [mondump],y
  1370  0a26 205106             	jsr prhex
  1371  0a29 88                 	dey
  1372  0a2a b73a               	lda [mondump],y
  1373  0a2c 205106             	jsr prhex
  1374  0a2f a92c               	lda #','
  1375  0a31 8f12fc1b           	sta IO_CON_CHAROUT
  1376  0a35 8f13fc1b           	sta IO_CON_REGISTER
  1377  0a39 a958               	lda #'X'
  1378  0a3b 8f12fc1b           	sta IO_CON_CHAROUT
  1379  0a3f 8f13fc1b           	sta IO_CON_REGISTER
  1380  0a43 60                 	rts
  1381                          amodf
  1382  0a44 a924               	lda #'$'
  1383  0a46 8f12fc1b           	sta IO_CON_CHAROUT
  1384  0a4a 8f13fc1b           	sta IO_CON_REGISTER
  1385  0a4e a00200             	ldy #$0002
  1386  0a51 b73a               	lda [mondump],y
  1387  0a53 205106             	jsr prhex
  1388  0a56 88                 	dey
  1389  0a57 b73a               	lda [mondump],y
  1390  0a59 205106             	jsr prhex
  1391  0a5c a92c               	lda #','
  1392  0a5e 8f12fc1b           	sta IO_CON_CHAROUT
  1393  0a62 8f13fc1b           	sta IO_CON_REGISTER
  1394  0a66 a959               	lda #'Y'
  1395  0a68 8f12fc1b           	sta IO_CON_CHAROUT
  1396  0a6c 8f13fc1b           	sta IO_CON_REGISTER
  1397  0a70 60                 	rts
  1398                          amod10
  1399  0a71 a924               	lda #'$'
  1400  0a73 8f12fc1b           	sta IO_CON_CHAROUT
  1401  0a77 8f13fc1b           	sta IO_CON_REGISTER
  1402  0a7b a00300             	ldy #$0003
  1403  0a7e b73a               	lda [mondump],y
  1404  0a80 205106             	jsr prhex
  1405  0a83 88                 	dey
  1406  0a84 b73a               	lda [mondump],y
  1407  0a86 205106             	jsr prhex
  1408  0a89 88                 	dey
  1409  0a8a b73a               	lda [mondump],y
  1410  0a8c 205106             	jsr prhex
  1411  0a8f a92c               	lda #','
  1412  0a91 8f12fc1b           	sta IO_CON_CHAROUT
  1413  0a95 8f13fc1b           	sta IO_CON_REGISTER
  1414  0a99 a958               	lda #'X'
  1415  0a9b 8f12fc1b           	sta IO_CON_CHAROUT
  1416  0a9f 8f13fc1b           	sta IO_CON_REGISTER
  1417  0aa3 60                 	rts
  1418                          amod12
  1419  0aa4 a928               	lda #'('
  1420  0aa6 8f12fc1b           	sta IO_CON_CHAROUT
  1421  0aaa 8f13fc1b           	sta IO_CON_REGISTER
  1422  0aae a924               	lda #'$'
  1423  0ab0 8f12fc1b           	sta IO_CON_CHAROUT
  1424  0ab4 8f13fc1b           	sta IO_CON_REGISTER
  1425  0ab8 a00200             	ldy #$0002
  1426  0abb b73a               	lda [mondump],y
  1427  0abd 205106             	jsr prhex
  1428  0ac0 88                 	dey
  1429  0ac1 b73a               	lda [mondump],y
  1430  0ac3 205106             	jsr prhex
  1431  0ac6 a929               	lda #')'
  1432  0ac8 8f12fc1b           	sta IO_CON_CHAROUT
  1433  0acc 8f13fc1b           	sta IO_CON_REGISTER
  1434  0ad0 60                 	rts
  1435                          amod13
  1436  0ad1 a928               	lda #'('
  1437  0ad3 8f12fc1b           	sta IO_CON_CHAROUT
  1438  0ad7 8f13fc1b           	sta IO_CON_REGISTER
  1439  0adb a924               	lda #'$'
  1440  0add 8f12fc1b           	sta IO_CON_CHAROUT
  1441  0ae1 8f13fc1b           	sta IO_CON_REGISTER
  1442  0ae5 a00200             	ldy #$0002
  1443  0ae8 b73a               	lda [mondump],y
  1444  0aea 205106             	jsr prhex
  1445  0aed 88                 	dey
  1446  0aee b73a               	lda [mondump],y
  1447  0af0 205106             	jsr prhex
  1448  0af3 a92c               	lda #','
  1449  0af5 8f12fc1b           	sta IO_CON_CHAROUT
  1450  0af9 8f13fc1b           	sta IO_CON_REGISTER
  1451  0afd a958               	lda #'X'
  1452  0aff 8f12fc1b           	sta IO_CON_CHAROUT
  1453  0b03 8f13fc1b           	sta IO_CON_REGISTER
  1454  0b07 a929               	lda #')'
  1455  0b09 8f12fc1b           	sta IO_CON_CHAROUT
  1456  0b0d 8f13fc1b           	sta IO_CON_REGISTER
  1457  0b11 60                 	rts
  1458                          amod14
  1459  0b12 a924               	lda #'$'
  1460  0b14 8f12fc1b           	sta IO_CON_CHAROUT
  1461  0b18 8f13fc1b           	sta IO_CON_REGISTER
  1462  0b1c a00100             	ldy #$0001
  1463  0b1f b73a               	lda [mondump],y
  1464  0b21 205106             	jsr prhex
  1465  0b24 a92c               	lda #','
  1466  0b26 8f12fc1b           	sta IO_CON_CHAROUT
  1467  0b2a 8f13fc1b           	sta IO_CON_REGISTER
  1468  0b2e a959               	lda #'Y'
  1469  0b30 8f12fc1b           	sta IO_CON_CHAROUT
  1470  0b34 8f13fc1b           	sta IO_CON_REGISTER
  1471  0b38 60                 	rts
  1472                          	
  1473                          						;test branches for disassembly purposes..
  1474  0b39 70d7               	bvs amod14
  1475  0b3b 7010               	bvs is816
  1476  0b3d 7092               	bvs amod13
  1477  0b3f 703d               	bvs listamod
  1478  0b41 6260ff             	per amod12
  1479  0b44 620600             	per is816
  1480  0b47 6227ff             	per amod10
  1481  0b4a 623100             	per listamod
  1482                          	
  1483                          	!zone is816
  1484                          is816
  1485  0b4d 48                 	pha
  1486  0b4e 291f               	and #$1f
  1487  0b50 c909               	cmp #$09				;09, 29, 49, etc?
  1488  0b52 d006               	bne .testx
  1489  0b54 242d               	bit alarge				;16 bit?
  1490  0b56 3020               	bmi .is16
  1491  0b58 1018               	bpl .is8
  1492                          .testx
  1493  0b5a 68                 	pla
  1494  0b5b 48                 	pha
  1495  0b5c c9a0               	cmp #$a0
  1496  0b5e f00e               	beq .isx
  1497  0b60 c9a2               	cmp #$a2
  1498  0b62 f00a               	beq .isx
  1499  0b64 c9c0               	cmp #$c0
  1500  0b66 f006               	beq .isx
  1501  0b68 c9e0               	cmp #$e0
  1502  0b6a f002               	beq .isx
  1503  0b6c 68                 	pla						;made it here, not an accumulator or index instruction
  1504  0b6d 60                 	rts
  1505                          .isx
  1506  0b6e 242e               	bit xlarge
  1507  0b70 3006               	bmi .is16				;or else fall thru
  1508                          .is8
  1509  0b72 a902               	lda #$2
  1510  0b74 852f               	sta scratch1
  1511  0b76 68                 	pla
  1512  0b77 60                 	rts
  1513                          .is16
  1514  0b78 a903               	lda #$3
  1515  0b7a 852f               	sta scratch1
  1516  0b7c 68                 	pla
  1517  0b7d 60                 	rts
  1518                          	
  1519                          listamod
  1520  0b7e d407               	!16 amod0			;$xx
  1521  0b80 e707               	!16 amod1			;($xx,X)
  1522  0b82 2208               	!16 amod2			;x,S
  1523  0b84 3f08               	!16 amod3			;[$xx]
  1524  0b86 6508               	!16 amod4			;implied
  1525  0b88 6608               	!16 amod5			;#$xx (or #$yyxx)
  1526  0b8a 9108               	!16 amod6			;$yyxx
  1527  0b8c a908               	!16 amod7			;$zzyyxx
  1528  0b8e d708               	!16 amod8			;rel8
  1529  0b90 0409               	!16 amod9			;($xx),Y
  1530  0b92 3f09               	!16 amoda			;($xx)
  1531  0b94 6609               	!16 amodb			;(xx,S),Y
  1532  0b96 b509               	!16 amodc			;$xx,X
  1533  0b98 dc09               	!16 amodd			;[$xx],Y
  1534  0b9a 170a               	!16 amode			;$yyxx,X
  1535  0b9c 440a               	!16 amodf			;$yyxx,Y
  1536  0b9e 710a               	!16 amod10			;$zzyyxx,X
  1537  0ba0 c708               	!16 amod11			;rel16
  1538  0ba2 a40a               	!16 amod12			;($yyxx)
  1539  0ba4 d10a               	!16 amod13			;($yyxx,X)
  1540  0ba6 120b               	!16 amod14			;$xx,Y
  1541  0ba8 c60e               	!16 amod15			;[$yyxx]
  1542  0baa e30e               	!16 amod16			;$ss,$dd (MVN/MVP: source bank, destination bank)
  1543                          	
  1544                          mnemlenmode
  1545  0bac 40                 	!byte %01000000		;00 brk 2/$xx
  1546  0bad 41                 	!byte %01000001		;01 ora 2/($xx,x)
  1547  0bae 40                 	!byte %01000000		;02 cop 2/$xx
  1548  0baf 42                 	!byte %01000010		;03 ora 2/x,s
  1549  0bb0 40                 	!byte %01000000		;04 tsb 2/$xx
  1550  0bb1 40                 	!byte %01000000		;05 ora 2/$xx
  1551  0bb2 40                 	!byte %01000000		;06 asl 2/$xx
  1552  0bb3 43                 	!byte %01000011		;07 ora 2/[$xx]
  1553  0bb4 24                 	!byte %00100100		;08 php 1
  1554  0bb5 45                 	!byte %01000101		;09 ora 2/#imm
  1555  0bb6 24                 	!byte %00100100		;0a asl 1
  1556  0bb7 24                 	!byte %00100100		;0b phd 1
  1557  0bb8 66                 	!byte %01100110		;0c tsb 3/$yyxx
  1558  0bb9 66                 	!byte %01100110		;0d ora 3/$yyxx
  1559  0bba 66                 	!byte %01100110		;0e asl 3/$yyxx
  1560  0bbb 87                 	!byte %10000111		;0f ora 4/$zzyyxx
  1561  0bbc 48                 	!byte %01001000		;10 bpl 2/rel8
  1562  0bbd 49                 	!byte %01001001		;11 ora 2/($xx),Y
  1563  0bbe 4a                 	!byte %01001010		;12 ora 2/($xx)
  1564  0bbf 4b                 	!byte %01001011		;13 ora 2/(x,s),Y
  1565  0bc0 40                 	!byte %01000000		;14 trb 2/$xx
  1566  0bc1 4c                 	!byte %01001100		;15 ora 2/$xx,X
  1567  0bc2 4c                 	!byte %01001100		;16 asl 2/$xx,X
  1568  0bc3 4d                 	!byte %01001101		;17 ora 2/[$xx],Y
  1569  0bc4 24                 	!byte %00100100		;18 clc 1
  1570  0bc5 6f                 	!byte %01101111		;19 ora 3/$yyxx,Y
  1571  0bc6 24                 	!byte %00100100		;1a inc 1
  1572  0bc7 24                 	!byte %00100100		;1b tcs 1
  1573  0bc8 66                 	!byte %01100110		;1c trb 3/$yyxx
  1574  0bc9 6e                 	!byte %01101110		;1d ora 3/$yyxx,X
  1575  0bca 6e                 	!byte %01101110		;1e asl 3/$yyxx,X
  1576  0bcb 90                 	!byte %10010000		;1f ora 4/$zzyyxx,X
  1577  0bcc 66                 	!byte %01100110		;20 jsr 3/$yyxx
  1578  0bcd 41                 	!byte %01000001		;21 and 2/($xx,x)
  1579  0bce 87                 	!byte %10000111		;22 jsl 4/$zzyyxx
  1580  0bcf 42                 	!byte %01000010		;23 and 2/x,s
  1581  0bd0 40                 	!byte %01000000		;24 bit 2/$xx
  1582  0bd1 40                 	!byte %01000000		;25 and 2/$xx
  1583  0bd2 40                 	!byte %01000000		;26 rol 2/$xx
  1584  0bd3 43                 	!byte %01000011		;27 and 2/[$xx]
  1585  0bd4 24                 	!byte %00100100		;28 plp 1
  1586  0bd5 45                 	!byte %01000101		;29 and 2/#imm
  1587  0bd6 24                 	!byte %00100100		;2a rol 1
  1588  0bd7 24                 	!byte %00100100		;2b pld 1
  1589  0bd8 66                 	!byte %01100110		;2c bit 3/$yyxx
  1590  0bd9 66                 	!byte %01100110		;2d and 3/$yyxx
  1591  0bda 66                 	!byte %01100110		;2e rol 3/$yyxx
  1592  0bdb 87                 	!byte %10000111		;2f and 4/$zzyyxx
  1593  0bdc 48                 	!byte %01001000		;30 bmi 2/rel8
  1594  0bdd 49                 	!byte %01001001		;31 and 2/($xx),Y
  1595  0bde 4a                 	!byte %01001010		;32 and 2/($xx)
  1596  0bdf 4b                 	!byte %01001011		;33 and 2/(x,s),Y
  1597  0be0 4c                 	!byte %01001100		;34 bit 2/$xx,X
  1598  0be1 4c                 	!byte %01001100		;35 and 2/$xx,X
  1599  0be2 4c                 	!byte %01001100		;36 rol 2/$xx,X
  1600  0be3 4d                 	!byte %01001101		;37 and 2/[$xx],Y
  1601  0be4 24                 	!byte %00100100		;38 sec 1
  1602  0be5 6f                 	!byte %01101111		;39 and 3/$yyxx,Y
  1603  0be6 24                 	!byte %00100100		;3a dec 1
  1604  0be7 24                 	!byte %00100100		;3b tsc 1
  1605  0be8 6e                 	!byte %01101110		;3c bit 3/$yyxx,X
  1606  0be9 6e                 	!byte %01101110		;3d and 3/$yyxx,X
  1607  0bea 6e                 	!byte %01101110		;3e rol 3/$yyxx,X
  1608  0beb 90                 	!byte %10010000		;3f and 4/$zzyyxx,X
  1609  0bec 24                 	!byte %00100100		;40 rti 1
  1610  0bed 41                 	!byte %01000001		;41 eor 2/($xx,x)
  1611  0bee 40                 	!byte %01000000		;42 wdm 2/$00
  1612  0bef 42                 	!byte %01000010		;43 eor 2/x,s
  1613  0bf0 76                 	!byte %01110110		;44 mvp 3/$ss,$dd
  1614  0bf1 40                 	!byte %01000000		;45 eor 2/$xx
  1615  0bf2 40                 	!byte %01000000		;46 lsr 2/$xx
  1616  0bf3 43                 	!byte %01000011		;47 eor 2/[$xx]
  1617  0bf4 24                 	!byte %00100100		;48 pha 1
  1618  0bf5 45                 	!byte %01000101		;49 eor 2/#imm
  1619  0bf6 24                 	!byte %00100100		;4a lsr 1
  1620  0bf7 24                 	!byte %00100100		;4b phk 1
  1621  0bf8 66                 	!byte %01100110		;4c jmp 3/$yyxx
  1622  0bf9 66                 	!byte %01100110		;4d eor 3/$yyxx
  1623  0bfa 66                 	!byte %01100110		;4e lsr 3/$yyxx
  1624  0bfb 87                 	!byte %10000111		;4f eor 4/$zzyyxx
  1625  0bfc 48                 	!byte %01001000		;50 bvc 2/rel8
  1626  0bfd 49                 	!byte %01001001		;51 eor 2/($xx),Y
  1627  0bfe 4a                 	!byte %01001010		;52 eor 2/($xx)
  1628  0bff 4b                 	!byte %01001011		;53 eor 2/(x,s),Y
  1629  0c00 76                 	!byte %01110110		;54 mvn 3/$ss,$dd
  1630  0c01 4c                 	!byte %01001100		;55 eor 2/$xx,X
  1631  0c02 4c                 	!byte %01001100		;56 lsr 2/$xx,X
  1632  0c03 4d                 	!byte %01001101		;57 eor 2/[$xx],Y
  1633  0c04 24                 	!byte %00100100		;58 cli 1
  1634  0c05 6f                 	!byte %01101111		;59 eor 3/$yyxx,Y
  1635  0c06 24                 	!byte %00100100		;5a phy 1
  1636  0c07 24                 	!byte %00100100		;5b tcd 1
  1637  0c08 87                 	!byte %10000111		;5c jml 4/$zzyyxx
  1638  0c09 6e                 	!byte %01101110		;5d eor 3/$yyxx,X
  1639  0c0a 6e                 	!byte %01101110		;5e lsr 3/$yyxx,X
  1640  0c0b 90                 	!byte %10010000		;5f eor 4/$zzyyxx,X
  1641  0c0c 24                 	!byte %00100100		;60 rts
  1642  0c0d 41                 	!byte %01000001		;61 adc 2/($xx,x)
  1643  0c0e 71                 	!byte %01110001		;62 per 3/rel16
  1644  0c0f 42                 	!byte %01000010		;63 adc 2/x,s
  1645  0c10 40                 	!byte %01000000		;64 stz 2/$xx
  1646  0c11 40                 	!byte %01000000		;65 adc 2/$xx
  1647  0c12 40                 	!byte %01000000		;66 ror 2/$xx
  1648  0c13 43                 	!byte %01000011		;67 adc 2/[$xx]
  1649  0c14 24                 	!byte %00100100		;68 pla 1
  1650  0c15 45                 	!byte %01000101		;69 adc 2/#imm
  1651  0c16 24                 	!byte %00100100		;6a ror 1
  1652  0c17 24                 	!byte %00100100		;6b rtl 1
  1653  0c18 72                 	!byte %01110010		;6c jmp 3/($yyxx)
  1654  0c19 66                 	!byte %01100110		;6d adc 3/$yyxx
  1655  0c1a 66                 	!byte %01100110		;6e ror 3/$yyxx
  1656  0c1b 87                 	!byte %10000111		;6f adc 4/$zzyyxx
  1657  0c1c 48                 	!byte %01001000		;70 bvs 2/rel8
  1658  0c1d 49                 	!byte %01001001		;71 adc 2/($xx),Y
  1659  0c1e 4a                 	!byte %01001010		;72 adc 2/($xx)
  1660  0c1f 4b                 	!byte %01001011		;73 adc 2/(x,s),Y
  1661  0c20 4c                 	!byte %01001100		;74 stz 2/$xx,X
  1662  0c21 4c                 	!byte %01001100		;75 adc 2/$xx,X
  1663  0c22 4c                 	!byte %01001100		;76 ror 2/$xx,X
  1664  0c23 4d                 	!byte %01001101		;77 adc 2/[$xx],Y
  1665  0c24 24                 	!byte %00100100		;78 sei 1
  1666  0c25 6f                 	!byte %01101111		;79 adc 3/$yyxx,Y
  1667  0c26 24                 	!byte %00100100		;7a ply 1
  1668  0c27 24                 	!byte %00100100		;7b tdc 1
  1669  0c28 73                 	!byte %01110011		;7c jmp 3/($yyxx,X)
  1670  0c29 6e                 	!byte %01101110		;7d adc 3/$yyxx,X
  1671  0c2a 6e                 	!byte %01101110		;7e lsr 3/$yyxx,X
  1672  0c2b 90                 	!byte %10010000		;7f adc 4/$zzyyxx,X
  1673  0c2c 48                 	!byte %01001000		;80 bra 2/rel8
  1674  0c2d 41                 	!byte %01000001		;81 sta 2/($xx,x)
  1675  0c2e 71                 	!byte %01110001		;82 brl 3/rel16
  1676  0c2f 42                 	!byte %01000010		;83 sta 2/x,s
  1677  0c30 40                 	!byte %01000000		;84 sty 2/$xx
  1678  0c31 40                 	!byte %01000000		;85 sta 2/$xx
  1679  0c32 40                 	!byte %01000000		;86 stx 2/$xx
  1680  0c33 43                 	!byte %01000011		;87 sta 2/[$xx]
  1681  0c34 24                 	!byte %00100100		;88 dey 1
  1682  0c35 45                 	!byte %01000101		;89 bit 2/#imm
  1683  0c36 24                 	!byte %00100100		;8a txa 1
  1684  0c37 24                 	!byte %00100100		;8b phb 1
  1685  0c38 66                 	!byte %01100110		;8c sty 3/$yyxx
  1686  0c39 66                 	!byte %01100110		;8d sta 3/$yyxx
  1687  0c3a 66                 	!byte %01100110		;8e stx 3/$yyxx
  1688  0c3b 87                 	!byte %10000111		;8f sta 4/$zzyyxx
  1689  0c3c 48                 	!byte %01001000		;90 bcc 2/rel8
  1690  0c3d 49                 	!byte %01001001		;91 sta 2/($xx),Y
  1691  0c3e 4a                 	!byte %01001010		;92 sta 2/($xx)
  1692  0c3f 4b                 	!byte %01001011		;93 sta 2/(x,s),Y
  1693  0c40 4c                 	!byte %01001100		;94 sty 2/$xx,X
  1694  0c41 4c                 	!byte %01001100		;95 sta 2/$xx,X
  1695  0c42 54                 	!byte %01010100		;96 stx 2/$xx,Y
  1696  0c43 4d                 	!byte %01001101		;97 sta 2/[$xx],Y
  1697  0c44 24                 	!byte %00100100		;98 txa 1
  1698  0c45 6f                 	!byte %01101111		;99 sta 3/$yyxx,Y
  1699  0c46 24                 	!byte %00100100		;9a txs 1
  1700  0c47 24                 	!byte %00100100		;9b txy 1
  1701  0c48 66                 	!byte %01100110		;9c stz 3/$yyxx
  1702  0c49 6e                 	!byte %01101110		;9d sta 3/$yyxx,X
  1703  0c4a 6e                 	!byte %01101110		;9e stz 3/$yyxx,X
  1704  0c4b 90                 	!byte %10010000		;9f sta 4/$zzyyxx,X
  1705  0c4c 45                 	!byte %01000101		;a0 ldy 2/#imm
  1706  0c4d 41                 	!byte %01000001		;a1 lda 2/($xx,x)
  1707  0c4e 45                 	!byte %01000101		;a2 ldx 2/#imm
  1708  0c4f 42                 	!byte %01000010		;a3 lda 2/x,s
  1709  0c50 40                 	!byte %01000000		;a4 ldy 2/$xx
  1710  0c51 40                 	!byte %01000000		;a5 sta 2/$xx
  1711  0c52 40                 	!byte %01000000		;a6 ldx 2/$xx
  1712  0c53 43                 	!byte %01000011		;a7 lda 2/[$xx]
  1713  0c54 24                 	!byte %00100100		;a8 tay 1
  1714  0c55 45                 	!byte %01000101		;a9 lda 2/#imm
  1715  0c56 24                 	!byte %00100100		;aa tax 1
  1716  0c57 24                 	!byte %00100100		;ab plb 1
  1717  0c58 66                 	!byte %01100110		;ac ldy 3/$yyxx
  1718  0c59 66                 	!byte %01100110		;ad lda 3/$yyxx
  1719  0c5a 66                 	!byte %01100110		;ae ldx 3/$yyxx
  1720  0c5b 87                 	!byte %10000111		;af lda 4/$zzyyxx
  1721  0c5c 48                 	!byte %01001000		;b0 bcs 2/rel8
  1722  0c5d 49                 	!byte %01001001		;b1 lda 2/($xx),Y
  1723  0c5e 4a                 	!byte %01001010		;b2 lda 2/($xx)
  1724  0c5f 4b                 	!byte %01001011		;b3 lda 2/(x,s),Y
  1725  0c60 4c                 	!byte %01001100		;b4 ldy 2/$xx,X
  1726  0c61 4c                 	!byte %01001100		;b5 lda 2/$xx,X
  1727  0c62 54                 	!byte %01010100		;b6 ldx 2/$xx,Y
  1728  0c63 4d                 	!byte %01001101		;b7 lda 2/[$xx],Y
  1729  0c64 24                 	!byte %00100100		;b8 clv 1
  1730  0c65 6f                 	!byte %01101111		;b9 lda 3/$yyxx,Y
  1731  0c66 24                 	!byte %00100100		;ba tsx 1
  1732  0c67 24                 	!byte %00100100		;bb tyx 1
  1733  0c68 6e                 	!byte %01101110		;bc ldy 3/$yyxx,X
  1734  0c69 6e                 	!byte %01101110		;bd lda 3/$yyxx,X
  1735  0c6a 6f                 	!byte %01101111		;be ldx 3/$yyxx,Y
  1736  0c6b 90                 	!byte %10010000		;bf lda 4/$zzyyxx,X
  1737  0c6c 45                 	!byte %01000101		;c0 cpy 2/#imm
  1738  0c6d 41                 	!byte %01000001		;c1 cmp 2/($xx,x)
  1739  0c6e 45                 	!byte %01000101		;c2 rep 2/#imm
  1740  0c6f 42                 	!byte %01000010		;c3 cmp 2/x,s
  1741  0c70 40                 	!byte %01000000		;c4 cpx 2/$xx
  1742  0c71 40                 	!byte %01000000		;c5 cmp 2/$xx
  1743  0c72 40                 	!byte %01000000		;c6 dec 2/$xx
  1744  0c73 43                 	!byte %01000011		;c7 cmp 2/[$xx]
  1745  0c74 24                 	!byte %00100100		;c8 iny 1
  1746  0c75 45                 	!byte %01000101		;c9 cmp 2/#imm
  1747  0c76 24                 	!byte %00100100		;ca dex 1
  1748  0c77 24                 	!byte %00100100		;cb wai 1
  1749  0c78 66                 	!byte %01100110		;cc cpy 3/$yyxx
  1750  0c79 66                 	!byte %01100110		;cd cmp 3/$yyxx
  1751  0c7a 66                 	!byte %01100110		;ce dec 3/$yyxx
  1752  0c7b 87                 	!byte %10000111		;cf cmp 4/$zzyyxx
  1753  0c7c 48                 	!byte %01001000		;d0 bne 2/rel8
  1754  0c7d 49                 	!byte %01001001		;d1 cmp 2/($xx),Y
  1755  0c7e 4a                 	!byte %01001010		;d2 cmp 2/($xx)
  1756  0c7f 4b                 	!byte %01001011		;d3 cmp 2/(x,s),Y
  1757  0c80 4a                 	!byte %01001010		;d4 pei 2/($xx)
  1758  0c81 4c                 	!byte %01001100		;d5 cmp 2/$xx,X
  1759  0c82 4c                 	!byte %01001100		;d6 dec 2/$xx,X
  1760  0c83 4d                 	!byte %01001101		;d7 cmp 2/[$xx],Y
  1761  0c84 24                 	!byte %00100100		;d8 cld 1
  1762  0c85 6f                 	!byte %01101111		;d9 cmp 3/$yyxx,Y
  1763  0c86 24                 	!byte %00100100		;da phx 1
  1764  0c87 24                 	!byte %00100100		;db stp 1
  1765  0c88 75                 	!byte %01110101		;dc jml 3/[$yyxx]
  1766  0c89 6e                 	!byte %01101110		;dd cmp 3/$yyxx,X
  1767  0c8a 6e                 	!byte %01101110		;de dec 3/$yyxx,X
  1768  0c8b 90                 	!byte %10010000		;df cmp 4/$zzyyxx,X
  1769  0c8c 45                 	!byte %01000101		;e0 cpx 2/#imm
  1770  0c8d 41                 	!byte %01000001		;e1 sbc 2/($xx,x)
  1771  0c8e 45                 	!byte %01000101		;e2 sep 2/#imm
  1772  0c8f 42                 	!byte %01000010		;e3 sbc 2/x,s
  1773  0c90 40                 	!byte %01000000		;e4 cpx 2/$xx
  1774  0c91 40                 	!byte %01000000		;e5 sbc 2/$xx
  1775  0c92 40                 	!byte %01000000		;e6 inc 2/$xx
  1776  0c93 43                 	!byte %01000011		;e7 sbc 2/[$xx]
  1777  0c94 24                 	!byte %00100100		;e8 inx 1
  1778  0c95 45                 	!byte %01000101		;e9 sbc 2/#imm
  1779  0c96 24                 	!byte %00100100		;ea nop 1
  1780  0c97 24                 	!byte %00100100		;eb xba 1
  1781  0c98 66                 	!byte %01100110		;ec cpx 3/$yyxx
  1782  0c99 66                 	!byte %01100110		;ed sbc 3/$yyxx
  1783  0c9a 66                 	!byte %01100110		;ee inc 3/$yyxx
  1784  0c9b 87                 	!byte %10000111		;ef sbc 4/$zzyyxx
  1785  0c9c 48                 	!byte %01001000		;f0 beq 2/rel8
  1786  0c9d 49                 	!byte %01001001		;f1 sbc 2/($xx),Y
  1787  0c9e 4a                 	!byte %01001010		;f2 sbc 2/($xx)
  1788  0c9f 4b                 	!byte %01001011		;f3 sbc 2/(x,s),Y
  1789  0ca0 66                 	!byte %01100110		;f4 pea 3/$yyxx
  1790  0ca1 4c                 	!byte %01001100		;f5 sbc 2/$xx,X
  1791  0ca2 4c                 	!byte %01001100		;f6 inc 2/$xx,X
  1792  0ca3 4d                 	!byte %01001101		;f7 sbc 2/[$xx],Y
  1793  0ca4 24                 	!byte %00100100		;f8 sed 1
  1794  0ca5 6f                 	!byte %01101111		;f9 sbc 3/$yyxx,Y
  1795  0ca6 24                 	!byte %00100100		;fa plx 1
  1796  0ca7 24                 	!byte %00100100		;fb xce 1
  1797  0ca8 73                 	!byte %01110011		;fc jsr 3/($yyxx)
  1798  0ca9 6e                 	!byte %01101110		;fd sbc 3/$yyxx,X
  1799  0caa 6e                 	!byte %01101110		;fe inc 3/$yyxx,X
  1800  0cab 90                 	!byte %10010000		;ff sbc 4/$zzyyxx,X
  1801                          mnemlist
  1802  0cac 00                 	!byte $00			;00 brk
  1803  0cad 02                 	!byte $02			;01 ora
  1804  0cae 01                 	!byte $01			;02 cop
  1805  0caf 02                 	!byte $02			;03 ora
  1806  0cb0 03                 	!byte $03			;04 tsb
  1807  0cb1 02                 	!byte $02			;05 ora
  1808  0cb2 04                 	!byte $04			;06 asl
  1809  0cb3 02                 	!byte $02			;07 ora
  1810  0cb4 05                 	!byte $05			;08 php
  1811  0cb5 02                 	!byte $02			;09 ora
  1812  0cb6 04                 	!byte $04			;0a asl
  1813  0cb7 06                 	!byte $06			;0b phd
  1814  0cb8 03                 	!byte $03			;0c tsb
  1815  0cb9 02                 	!byte $02			;0d ora
  1816  0cba 04                 	!byte $04			;0e asl
  1817  0cbb 02                 	!byte $02			;0f ora
  1818  0cbc 07                 	!byte $07			;10 bpl
  1819  0cbd 02                 	!byte $02			;11 ora
  1820  0cbe 02                 	!byte $02			;12 ora
  1821  0cbf 02                 	!byte $02			;13 ora
  1822  0cc0 08                 	!byte $08			;14 trb
  1823  0cc1 02                 	!byte $02			;15 ora
  1824  0cc2 04                 	!byte $04			;16 asl
  1825  0cc3 02                 	!byte $02			;17 ora
  1826  0cc4 09                 	!byte $09			;18 clc
  1827  0cc5 02                 	!byte $02			;19 ora
  1828  0cc6 0a                 	!byte $0a			;1a inc
  1829  0cc7 0b                 	!byte $0b			;1b tcs
  1830  0cc8 08                 	!byte $08			;1c trb
  1831  0cc9 02                 	!byte $02			;1d ora
  1832  0cca 04                 	!byte $04			;1e asl
  1833  0ccb 02                 	!byte $02			;1f ora
  1834  0ccc 0d                 	!byte $0d			;20 jsr
  1835  0ccd 0c                 	!byte $0c			;21 and
  1836  0cce 0e                 	!byte $0e			;22 jsl
  1837  0ccf 0c                 	!byte $0c			;23 and
  1838  0cd0 10                 	!byte $10			;24 bit
  1839  0cd1 0c                 	!byte $0c			;25 and
  1840  0cd2 11                 	!byte $11			;26 rol
  1841  0cd3 0c                 	!byte $0c			;27 and
  1842  0cd4 12                 	!byte $12			;28 plp
  1843  0cd5 0c                 	!byte $0c			;29 and
  1844  0cd6 11                 	!byte $11			;2a rol
  1845  0cd7 13                 	!byte $13			;2b pld
  1846  0cd8 10                 	!byte $10			;2c bit
  1847  0cd9 0c                 	!byte $0c			;2d and
  1848  0cda 11                 	!byte $11			;2e rol
  1849  0cdb 0c                 	!byte $0c			;2f and
  1850  0cdc 14                 	!byte $14			;30 bmi
  1851  0cdd 0c                 	!byte $0c			;31 and
  1852  0cde 0c                 	!byte $0c			;32 and
  1853  0cdf 0c                 	!byte $0c			;33 and
  1854  0ce0 10                 	!byte $10			;34 bit
  1855  0ce1 0c                 	!byte $0c			;35 and
  1856  0ce2 11                 	!byte $11			;36 rol
  1857  0ce3 0c                 	!byte $0c			;37 and
  1858  0ce4 15                 	!byte $15			;38 sec
  1859  0ce5 0c                 	!byte $0c			;39 and
  1860  0ce6 0f                 	!byte $0f			;3a dec
  1861  0ce7 16                 	!byte $16			;3b tsc
  1862  0ce8 10                 	!byte $10			;3c bit
  1863  0ce9 0c                 	!byte $0c			;3d and
  1864  0cea 11                 	!byte $11			;3e rol
  1865  0ceb 0c                 	!byte $0c			;3f and
  1866  0cec 17                 	!byte $17			;40 rti
  1867  0ced 18                 	!byte $18			;41 eor
  1868  0cee 19                 	!byte $19			;42 wdm
  1869  0cef 18                 	!byte $18			;43 eor
  1870  0cf0 5c                 	!byte $5c			;44 mvp
  1871  0cf1 18                 	!byte $18			;45 eor
  1872  0cf2 1a                 	!byte $1a			;46 lsr
  1873  0cf3 18                 	!byte $18			;47 eor
  1874  0cf4 1b                 	!byte $1b			;48 pha
  1875  0cf5 18                 	!byte $18			;49 eor
  1876  0cf6 1a                 	!byte $1a			;4a lsr
  1877  0cf7 1c                 	!byte $1c			;4b phk
  1878  0cf8 1d                 	!byte $1d			;4c jmp
  1879  0cf9 18                 	!byte $18			;4d eor
  1880  0cfa 1a                 	!byte $1a			;4e lsr
  1881  0cfb 18                 	!byte $18			;4f eor
  1882  0cfc 1e                 	!byte $1e			;50 bvc
  1883  0cfd 18                 	!byte $18			;51 eor
  1884  0cfe 18                 	!byte $18			;52 eor
  1885  0cff 18                 	!byte $18			;53 eor
  1886  0d00 5d                 	!byte $5d			;54 mvn
  1887  0d01 18                 	!byte $18			;55 eor
  1888  0d02 1a                 	!byte $1a			;56 lsr
  1889  0d03 18                 	!byte $18			;57 eor
  1890  0d04 1f                 	!byte $1f			;58 cli
  1891  0d05 18                 	!byte $18			;59 eor
  1892  0d06 20                 	!byte $20			;5a phy
  1893  0d07 21                 	!byte $21			;5b tcd
  1894  0d08 22                 	!byte $22			;5c jml
  1895  0d09 18                 	!byte $18			;5d eor
  1896  0d0a 1a                 	!byte $1a			;5e lsr
  1897  0d0b 18                 	!byte $18			;5f eor
  1898  0d0c 23                 	!byte $23			;60 rts
  1899  0d0d 24                 	!byte $24			;61 adc
  1900  0d0e 25                 	!byte $25			;62 per
  1901  0d0f 24                 	!byte $24			;63 adc
  1902  0d10 26                 	!byte $26			;64 stz
  1903  0d11 24                 	!byte $24			;65 adc
  1904  0d12 27                 	!byte $27			;66 ror
  1905  0d13 24                 	!byte $24			;67 adc
  1906  0d14 28                 	!byte $28			;68 pla
  1907  0d15 24                 	!byte $24			;69 adc
  1908  0d16 27                 	!byte $27			;6a ror
  1909  0d17 29                 	!byte $29			;6b rtl
  1910  0d18 1d                 	!byte $1d			;6c jmp
  1911  0d19 24                 	!byte $24			;6d adc
  1912  0d1a 27                 	!byte $27			;6e ror
  1913  0d1b 24                 	!byte $24			;6f adc
  1914  0d1c 2a                 	!byte $2a			;70 bvs
  1915  0d1d 24                 	!byte $24			;71 adc
  1916  0d1e 24                 	!byte $24			;72 adc
  1917  0d1f 24                 	!byte $24			;73 adc
  1918  0d20 26                 	!byte $26			;74 stz
  1919  0d21 24                 	!byte $24			;75 adc
  1920  0d22 27                 	!byte $27			;76 ror
  1921  0d23 24                 	!byte $24			;77 adc
  1922  0d24 2b                 	!byte $2b			;78 sei
  1923  0d25 24                 	!byte $24			;79 adc
  1924  0d26 2c                 	!byte $2c			;7a ply
  1925  0d27 2d                 	!byte $2d			;7b tdc
  1926  0d28 1d                 	!byte $1d			;7c jmp
  1927  0d29 24                 	!byte $24			;7d adc
  1928  0d2a 27                 	!byte $27			;7e ror
  1929  0d2b 24                 	!byte $24			;7f adc
  1930  0d2c 2e                 	!byte $2e			;80 bra
  1931  0d2d 2f                 	!byte $2f			;81 sta
  1932  0d2e 30                 	!byte $30			;82 brl
  1933  0d2f 2f                 	!byte $2f			;83 sta
  1934  0d30 31                 	!byte $31			;84 sty
  1935  0d31 2f                 	!byte $2f			;85 sta
  1936  0d32 32                 	!byte $32			;86 stx
  1937  0d33 2f                 	!byte $2f			;87 sta
  1938  0d34 33                 	!byte $33			;88 dey
  1939  0d35 10                 	!byte $10			;89 bit
  1940  0d36 34                 	!byte $34			;8a txa
  1941  0d37 35                 	!byte $35			;8b phb
  1942  0d38 31                 	!byte $31			;8c sty
  1943  0d39 2f                 	!byte $2f			;8d sta
  1944  0d3a 32                 	!byte $32			;8e stx
  1945  0d3b 2f                 	!byte $2f			;8f sta
  1946  0d3c 36                 	!byte $36			;90 bcc
  1947  0d3d 2f                 	!byte $2f			;91 sta
  1948  0d3e 2f                 	!byte $2f			;92 sta
  1949  0d3f 2f                 	!byte $2f			;93 sta
  1950  0d40 31                 	!byte $31			;94 sty
  1951  0d41 2f                 	!byte $2f			;95 sta
  1952  0d42 32                 	!byte $32			;96 stx
  1953  0d43 2f                 	!byte $2f			;97 sta
  1954  0d44 37                 	!byte $37			;98 tya
  1955  0d45 2f                 	!byte $2f			;99 sta
  1956  0d46 38                 	!byte $38			;9a txs
  1957  0d47 39                 	!byte $39			;9b txy
  1958  0d48 26                 	!byte $26			;9c stz
  1959  0d49 2f                 	!byte $2f			;9d sta
  1960  0d4a 26                 	!byte $26			;9e stz
  1961  0d4b 2f                 	!byte $2f			;9f sta
  1962  0d4c 3c                 	!byte $3c			;a0 ldy
  1963  0d4d 3a                 	!byte $3a			;a1 lda
  1964  0d4e 3b                 	!byte $3b			;a2 ldx
  1965  0d4f 3a                 	!byte $3a			;a3 lda
  1966  0d50 3c                 	!byte $3c			;a4 ldy
  1967  0d51 3a                 	!byte $3a			;a5 lda
  1968  0d52 3b                 	!byte $3b			;a6 ldx
  1969  0d53 3a                 	!byte $3a			;a7 lda
  1970  0d54 3d                 	!byte $3d			;a8 tay
  1971  0d55 3a                 	!byte $3a			;a9 lda
  1972  0d56 3e                 	!byte $3e			;aa tax
  1973  0d57 3f                 	!byte $3f			;ab plb
  1974  0d58 3c                 	!byte $3c			;ac ldy
  1975  0d59 3a                 	!byte $3a			;ad lda
  1976  0d5a 3b                 	!byte $3b			;ae ldx
  1977  0d5b 3a                 	!byte $3a			;af lda
  1978  0d5c 40                 	!byte $40			;b0 bcs
  1979  0d5d 3a                 	!byte $3a			;b1 lda
  1980  0d5e 3a                 	!byte $3a			;b2 lda
  1981  0d5f 3a                 	!byte $3a			;b3 lda
  1982  0d60 3c                 	!byte $3c			;b4 ldy
  1983  0d61 3a                 	!byte $3a			;b5 lda
  1984  0d62 3b                 	!byte $3b			;b6 ldx
  1985  0d63 3a                 	!byte $3a			;b7 lda
  1986  0d64 41                 	!byte $41			;b8 clv
  1987  0d65 3a                 	!byte $3a			;b9 lda
  1988  0d66 42                 	!byte $42			;ba tsx
  1989  0d67 43                 	!byte $43			;bb tyx
  1990  0d68 3c                 	!byte $3c			;bc ldy
  1991  0d69 3a                 	!byte $3a			;bd lda
  1992  0d6a 3b                 	!byte $3b			;be ldx
  1993  0d6b 3a                 	!byte $3a			;bf lda
  1994  0d6c 46                 	!byte $46			;c0 cpy
  1995  0d6d 44                 	!byte $44			;c1 cmp
  1996  0d6e 47                 	!byte $47			;c2 rep
  1997  0d6f 44                 	!byte $44			;c3 cmp
  1998  0d70 46                 	!byte $46			;c4 cpy
  1999  0d71 44                 	!byte $44			;c5 cmp
  2000  0d72 48                 	!byte $48			;c6 dec
  2001  0d73 44                 	!byte $44			;c7 cmp
  2002  0d74 49                 	!byte $49			;c8 iny
  2003  0d75 44                 	!byte $44			;c9 cmp
  2004  0d76 4a                 	!byte $4a			;ca dex
  2005  0d77 4b                 	!byte $4b			;cb wai
  2006  0d78 46                 	!byte $46			;cc cpy
  2007  0d79 44                 	!byte $44			;cd cmp
  2008  0d7a 48                 	!byte $48			;ce dec
  2009  0d7b 44                 	!byte $44			;cf cmp
  2010  0d7c 4c                 	!byte $4c			;d0 bne
  2011  0d7d 44                 	!byte $44			;d1 cmp
  2012  0d7e 44                 	!byte $44			;d2 cmp
  2013  0d7f 44                 	!byte $44			;d3 cmp
  2014  0d80 4d                 	!byte $4d			;d4 pei
  2015  0d81 44                 	!byte $44			;d5 cmp
  2016  0d82 48                 	!byte $48			;d6 dec
  2017  0d83 44                 	!byte $44			;d7 cmp
  2018  0d84 4e                 	!byte $4e			;d8 cld
  2019  0d85 44                 	!byte $44			;d9 cmp
  2020  0d86 4f                 	!byte $4f			;da phx
  2021  0d87 50                 	!byte $50			;db stp
  2022  0d88 22                 	!byte $22			;dc jml
  2023  0d89 44                 	!byte $44			;dd cmp
  2024  0d8a 48                 	!byte $48			;de dec
  2025  0d8b 44                 	!byte $44			;df cmp
  2026  0d8c 51                 	!byte $51			;e0 cpx
  2027  0d8d 45                 	!byte $45			;e1 sbc
  2028  0d8e 52                 	!byte $52			;e2 sep
  2029  0d8f 45                 	!byte $45			;e3 sbc
  2030  0d90 51                 	!byte $51			;e4 cpx
  2031  0d91 45                 	!byte $45			;e5 sbc
  2032  0d92 53                 	!byte $53			;e6 inc
  2033  0d93 45                 	!byte $45			;e7 sbc
  2034  0d94 54                 	!byte $54			;e8 inx
  2035  0d95 45                 	!byte $45			;e9 sbc
  2036  0d96 55                 	!byte $55			;ea nop
  2037  0d97 56                 	!byte $56			;eb xba
  2038  0d98 51                 	!byte $51			;ec cpx
  2039  0d99 45                 	!byte $45			;ed sbc
  2040  0d9a 53                 	!byte $53			;ee inc
  2041  0d9b 45                 	!byte $45			;ef sbc
  2042  0d9c 57                 	!byte $57			;f0 beq
  2043  0d9d 45                 	!byte $45			;f1 sbc
  2044  0d9e 45                 	!byte $45			;f2 sbc
  2045  0d9f 45                 	!byte $45			;f3 sbc
  2046  0da0 58                 	!byte $58			;f4 pea
  2047  0da1 45                 	!byte $45			;f5 sbc
  2048  0da2 53                 	!byte $53			;f6 inc
  2049  0da3 45                 	!byte $45			;f7 sbc
  2050  0da4 59                 	!byte $59			;f8 sed
  2051  0da5 45                 	!byte $45			;f9 sbc
  2052  0da6 5a                 	!byte $5a			;fa plx
  2053  0da7 5b                 	!byte $5b			;fb xce
  2054  0da8 0d                 	!byte $0d			;fc jsr
  2055  0da9 45                 	!byte $45			;fd sbc
  2056  0daa 53                 	!byte $53			;fe inc
  2057  0dab 45                 	!byte $45			;ff sbc
  2058                          mnems
  2059  0dac 42524b             	!tx "BRK"			;0
  2060  0daf 434f50             	!tx "COP"			;1
  2061  0db2 4f5241             	!tx "ORA"			;2
  2062  0db5 545342             	!tx "TSB"			;3
  2063  0db8 41534c             	!tx "ASL"			;4
  2064  0dbb 504850             	!tx "PHP"			;5
  2065  0dbe 504844             	!tx "PHD"			;6
  2066  0dc1 42504c             	!tx "BPL"			;7
  2067  0dc4 545242             	!tx "TRB"			;8
  2068  0dc7 434c43             	!tx "CLC"			;9
  2069  0dca 494e43             	!tx "INC"			;a
  2070  0dcd 544353             	!tx "TCS"			;b
  2071  0dd0 414e44             	!tx "AND"			;c
  2072  0dd3 4a5352             	!tx "JSR"			;d
  2073  0dd6 4a534c             	!tx "JSL"			;e
  2074  0dd9 444543             	!tx "DEC"			;f
  2075  0ddc 424954             	!tx "BIT"			;10
  2076  0ddf 524f4c             	!tx "ROL"			;11
  2077  0de2 504c50             	!tx "PLP"			;12
  2078  0de5 504c44             	!tx "PLD"			;13
  2079  0de8 424d49             	!tx "BMI"			;14
  2080  0deb 534543             	!tx "SEC"			;15
  2081  0dee 545343             	!tx "TSC"			;16
  2082  0df1 525449             	!tx "RTI"			;17
  2083  0df4 454f52             	!tx "EOR"			;18
  2084  0df7 57444d             	!tx "WDM"			;19
  2085  0dfa 4c5352             	!tx "LSR"			;1a
  2086  0dfd 504841             	!tx "PHA"			;1b
  2087  0e00 50484b             	!tx "PHK"			;1c
  2088  0e03 4a4d50             	!tx "JMP"			;1d
  2089  0e06 425643             	!tx "BVC"			;1e
  2090  0e09 434c49             	!tx "CLI"			;1f
  2091  0e0c 504859             	!tx "PHY"			;20
  2092  0e0f 544344             	!tx "TCD"			;21
  2093  0e12 4a4d4c             	!tx "JML"			;22
  2094  0e15 525453             	!tx "RTS"			;23
  2095  0e18 414443             	!tx "ADC"			;24
  2096  0e1b 504552             	!tx "PER"			;25
  2097  0e1e 53545a             	!tx "STZ"			;26
  2098  0e21 524f52             	!tx "ROR"			;27
  2099  0e24 504c41             	!tx "PLA"			;28
  2100  0e27 52544c             	!tx "RTL"			;29
  2101  0e2a 425653             	!tx "BVS"			;2a
  2102  0e2d 534549             	!tx "SEI"			;2b
  2103  0e30 504c59             	!tx "PLY"			;2c
  2104  0e33 544443             	!tx "TDC"			;2d
  2105  0e36 425241             	!tx "BRA"			;2e
  2106  0e39 535441             	!tx "STA"			;2f
  2107  0e3c 42524c             	!tx "BRL"			;30
  2108  0e3f 535459             	!tx "STY"			;31
  2109  0e42 535458             	!tx "STX"			;32
  2110  0e45 444559             	!tx "DEY"			;33
  2111  0e48 545841             	!tx "TXA"			;34
  2112  0e4b 504842             	!tx "PHB"			;35
  2113  0e4e 424343             	!tx "BCC"			;36
  2114  0e51 545941             	!tx "TYA"			;37
  2115  0e54 545853             	!tx "TXS"			;38
  2116  0e57 545859             	!tx "TXY"			;39
  2117  0e5a 4c4441             	!tx "LDA"			;3a
  2118  0e5d 4c4458             	!tx "LDX"			;3b
  2119  0e60 4c4459             	!tx "LDY"			;3c
  2120  0e63 544159             	!tx "TAY"			;3d
  2121  0e66 544158             	!tx "TAX"			;3e
  2122  0e69 504c42             	!tx "PLB"			;3f
  2123  0e6c 424353             	!tx "BCS"			;40
  2124  0e6f 434c56             	!tx "CLV"			;41
  2125  0e72 545358             	!tx "TSX"			;42
  2126  0e75 545958             	!tx "TYX"			;43
  2127  0e78 434d50             	!tx "CMP"			;44
  2128  0e7b 534243             	!tx "SBC"			;45
  2129  0e7e 435059             	!tx "CPY"			;46
  2130  0e81 524550             	!tx "REP"			;47
  2131  0e84 444543             	!tx "DEC"			;48
  2132  0e87 494e59             	!tx "INY"			;49
  2133  0e8a 444558             	!tx "DEX"			;4a
  2134  0e8d 574149             	!tx "WAI"			;4b
  2135  0e90 424e45             	!tx "BNE"			;4c
  2136  0e93 504549             	!tx "PEI"			;4d
  2137  0e96 434c44             	!tx "CLD"			;4e
  2138  0e99 504858             	!tx "PHX"			;4f
  2139  0e9c 535450             	!tx "STP"			;50
  2140  0e9f 435058             	!tx "CPX"			;51
  2141  0ea2 534550             	!tx "SEP"			;52
  2142  0ea5 494e43             	!tx "INC"			;53
  2143  0ea8 494e58             	!tx "INX"			;54
  2144  0eab 4e4f50             	!tx "NOP"			;55
  2145  0eae 584241             	!tx "XBA"			;56
  2146  0eb1 424551             	!tx "BEQ"			;57
  2147  0eb4 504541             	!tx "PEA"			;58
  2148  0eb7 534544             	!tx "SED"			;59
  2149  0eba 504c58             	!tx "PLX"			;5a
  2150  0ebd 584345             	!tx "XCE"			;5b
  2151  0ec0 4d5650             	!tx "MVP"			;5c
  2152  0ec3 4d564e             	!tx "MVN"			;5d
  2153                          mnemsend
  2154                          
  2155                          amod15
  2156  0ec6 a95b               	lda #'['
  2157  0ec8 20050f             	jsr prch
  2158  0ecb a924               	lda #'$'
  2159  0ecd 20050f             	jsr prch
  2160  0ed0 a00200             	ldy #$0002
  2161  0ed3 b73a               	lda [mondump],y
  2162  0ed5 205106             	jsr prhex
  2163  0ed8 88                 	dey
  2164  0ed9 b73a               	lda [mondump],y
  2165  0edb 205106             	jsr prhex
  2166  0ede a95d               	lda #']'
  2167  0ee0 4c050f             	jmp prch
  2168                          amod16
  2169  0ee3 a924               	lda #'$'
  2170  0ee5 20050f             	jsr prch
  2171  0ee8 a00200             	ldy #$0002			;the source bank is the second operand byte
  2172  0eeb b73a               	lda [mondump],y
  2173  0eed 205106             	jsr prhex
  2174  0ef0 a92c               	lda #','
  2175  0ef2 20050f             	jsr prch
  2176  0ef5 a924               	lda #'$'
  2177  0ef7 20050f             	jsr prch
  2178  0efa 88                 	dey
  2179  0efb b73a               	lda [mondump],y
  2180  0efd 4c5106             	jmp prhex
  2181                          
  2182                          	!zone prch
  2183                          preq					;print the letter in A, then '='
  2184  0f00 20050f             	jsr prch
  2185  0f03 a93d               	lda #'='
  2186                          prch					;print the character in A
  2187  0f05 8f12fc1b           	sta IO_CON_CHAROUT
  2188  0f09 8f13fc1b           	sta IO_CON_REGISTER
  2189  0f0d 60                 	rts
  2190                          
  2191                          	!zone gethex24
  2192                          skipsp					;step over spaces in the line
  2193  0f0e a737               	lda [parseptr]
  2194  0f10 c920               	cmp #' '
  2195  0f12 d005               	bne .x
  2196  0f14 203c00             	jsr parse_getchar
  2197  0f17 80f5               	bra skipsp
  2198                          .x
  2199  0f19 60                 	rts
  2200                          
  2201                          expect					;is the character in A next (after spaces)? carry set and taken if so
  2202  0f1a 48                 	pha
  2203  0f1b 200e0f             	jsr skipsp
  2204  0f1e 68                 	pla
  2205  0f1f c737               	cmp [parseptr]
  2206  0f21 d005               	bne .no
  2207  0f23 203c00             	jsr parse_getchar
  2208  0f26 38                 	sec
  2209  0f27 60                 	rts
  2210                          .no
  2211  0f28 18                 	clc
  2212  0f29 60                 	rts
  2213                          
  2214                          need					;like expect, but if it isn't there, asmline fails
  2215  0f2a 201a0f             	jsr expect
  2216  0f2d 9007               	bcc fail
  2217  0f2f 60                 	rts
  2218                          needhex					;like gethex24, but if there's no number, asmline fails
  2219  0f30 203a0f             	jsr gethex24
  2220  0f33 9001               	bcc fail
  2221  0f35 60                 	rts
  2222                          fail					;return from asmline (via the caller's caller) with carry clear
  2223  0f36 68                 	pla
  2224  0f37 68                 	pla
  2225  0f38 18                 	clc
  2226  0f39 60                 	rts
  2227                          
  2228                          gethex24				;a hex number, optionally after a '$', up to 6 digits, into asmval
  2229  0f3a 6410               	stz asmval			;with its digit count in asmdig. carry set if there was one
  2230  0f3c 6411               	stz asmval+1
  2231  0f3e 6412               	stz asmval+2
  2232  0f40 6413               	stz asmdig
  2233  0f42 200e0f             	jsr skipsp
  2234  0f45 a737               	lda [parseptr]
  2235  0f47 c924               	cmp #'$'
  2236  0f49 d003               	bne .l
  2237  0f4b 203c00             	jsr parse_getchar
  2238                          .l
  2239  0f4e a513               	lda asmdig
  2240  0f50 c906               	cmp #$06
  2241  0f52 f02f               	beq .done
  2242  0f54 a737               	lda [parseptr]
  2243  0f56 c930               	cmp #'0'
  2244  0f58 9029               	bcc .done
  2245  0f5a c93a               	cmp #'9'+1
  2246  0f5c 900c               	bcc .dig
  2247  0f5e c941               	cmp #'A'
  2248  0f60 9021               	bcc .done
  2249  0f62 c947               	cmp #'F'+1
  2250  0f64 b01d               	bcs .done
  2251  0f66 e936               	sbc #'A'-10-1			;(carry is clear)
  2252  0f68 8002               	bra .add
  2253                          .dig
  2254  0f6a e92f               	sbc #'0'-1			;(carry is clear)
  2255                          .add
  2256  0f6c a20400             	ldx #$0004
  2257                          .sh
  2258  0f6f 0610               	asl asmval
  2259  0f71 2611               	rol asmval+1
  2260  0f73 2612               	rol asmval+2
  2261  0f75 ca                 	dex
  2262  0f76 d0f7               	bne .sh
  2263  0f78 0510               	ora asmval
  2264  0f7a 8510               	sta asmval
  2265  0f7c e613               	inc asmdig
  2266  0f7e 203c00             	jsr parse_getchar
  2267  0f81 80cb               	bra .l
  2268                          .done
  2269  0f83 a513               	lda asmdig
  2270  0f85 c901               	cmp #$01			;carry set if we got a digit
  2271  0f87 60                 	rts
  2272                          
  2273                          setaddr					;mondump = asmval; the bank too if it has more than 4 digits
  2274  0f88 a610               	ldx asmval
  2275  0f8a 863a               	stx mondump
  2276  0f8c a513               	lda asmdig
  2277  0f8e c905               	cmp #$05
  2278  0f90 9004               	bcc .sx
  2279  0f92 a512               	lda asmval+2
  2280  0f94 853c               	sta mondump_h
  2281                          .sx
  2282  0f96 60                 	rts
  2283                          
  2284                          	!zone gocmd
  2285                          gocmd					;G addr: JSL to addr (in the B bank unless it has 6 digits)
  2286  0f97 203a0f             	jsr gethex24
  2287  0f9a b003               	bcs .g1
  2288  0f9c 4cc703             	jmp monerror
  2289                          .g1
  2290  0f9f a513               	lda asmdig
  2291  0fa1 c905               	cmp #$05
  2292  0fa3 b004               	bcs .g2
  2293  0fa5 a53c               	lda mondump_h
  2294  0fa7 8512               	sta asmval+2
  2295                          .g2
  2296  0fa9 ba                 	tsx					;the program gets a stack in page 1, so it can switch
  2297  0faa 8606               	stx gosave_s			;to emulation mode (which puts S there) and still return
  2298  0fac a2ff01             	ldx #$01ff
  2299  0faf 9a                 	txs
  2300  0fb0 a512               	lda asmval+2			;the program starts with its own bank as the data bank,
  2301  0fb2 48                 	pha					;native mode, 8 bit A, 16 bit X/Y, direct page 0
  2302  0fb3 ab                 	plb
  2303  0fb4 2212101c           	jsl $1c0000 + .tramp
  2304  0fb8 08                 	php					;back from the program (by RTL), in whatever mode it left
  2305  0fb9 18                 	clc
  2306  0fba fb                 	xce					;native again
  2307  0fbb c230               	rep #$30
  2308                          	!al
  2309                          	!rl
  2310  0fbd 48                 	pha
  2311  0fbe f40000             	pea $0000
  2312  0fc1 2b                 	pld
  2313  0fc2 68                 	pla
  2314  0fc3 8508               	sta gosave_a
  2315  0fc5 860a               	stx gosave_x
  2316  0fc7 840c               	sty gosave_y
  2317  0fc9 e220               	sep #$20
  2318                          	!as
  2319  0fcb 68                 	pla
  2320  0fcc 850e               	sta gosave_p
  2321  0fce a606               	ldx gosave_s			;the monitor's stack back
  2322  0fd0 9a                 	txs
  2323  0fd1 d8                 	cld
  2324  0fd2 4b                 	phk
  2325  0fd3 ab                 	plb
  2326  0fd4 a941               	lda #'A'
  2327  0fd6 20000f             	jsr preq
  2328  0fd9 a608               	ldx gosave_a
  2329  0fdb 204706             	jsr prhex16
  2330  0fde a920               	lda #' '
  2331  0fe0 20050f             	jsr prch
  2332  0fe3 a958               	lda #'X'
  2333  0fe5 20000f             	jsr preq
  2334  0fe8 a60a               	ldx gosave_x
  2335  0fea 204706             	jsr prhex16
  2336  0fed a920               	lda #' '
  2337  0fef 20050f             	jsr prch
  2338  0ff2 a959               	lda #'Y'
  2339  0ff4 20000f             	jsr preq
  2340  0ff7 a60c               	ldx gosave_y
  2341  0ff9 204706             	jsr prhex16
  2342  0ffc a920               	lda #' '
  2343  0ffe 20050f             	jsr prch
  2344  1001 a950               	lda #'P'
  2345  1003 20000f             	jsr preq
  2346  1006 a50e               	lda gosave_p
  2347  1008 205106             	jsr prhex
  2348  100b 8f17fc1b           	sta IO_CON_CR
  2349  100f 4c3304             	jmp moncmd
  2350                          .tramp
  2351  1012 dc                 	!byte $dc			;jml [asmval]
  2352  1013 1000               	!word asmval
  2353                          
  2354                          	!zone basiccmd
  2355                          monreenter				;back from BASIC: native, D = 0, the monitor's stack and banks
  2356  1015 18                 	clc
  2357  1016 fb                 	xce
  2358  1017 c230               	rep #$30
  2359                          	!al
  2360                          	!rl
  2361  1019 a90000             	lda #$0000
  2362  101c 5b                 	tcd
  2363  101d a2ffdf             	ldx #$dfff
  2364  1020 9a                 	txs
  2365  1021 e220               	sep #$20
  2366                          	!as
  2367  1023 4b                 	phk
  2368  1024 ab                 	plb
  2369  1025 207610             	jsr mliinstall
  2370  1028 4c3304             	jmp moncmd
  2371                          
  2372                          basiccmd				;Z: BASIC cold start, ZW: warm start (keeps the program)
  2373  102b a20000             	ldx #$0000
  2374                          .sig
  2375  102e bd081a             	lda basicbase+8,x		;is it there? "IMLBASIC" at +8
  2376  1031 dd5d10             	cmp .sigtxt,x
  2377  1034 d017               	bne .none
  2378  1036 e8                 	inx
  2379  1037 e00800             	cpx #$0008
  2380  103a d0f2               	bne .sig
  2381  103c 200e0f             	jsr skipsp
  2382  103f a737               	lda [parseptr]
  2383  1041 c957               	cmp #'W'
  2384  1043 f004               	beq .warm
  2385  1045 5c001a1c           	jml $1c0000 + basicbase
  2386                          .warm
  2387  1049 5c041a1c           	jml $1c0000 + basicbase + 4
  2388                          .none
  2389  104d a26510             	ldx #.nobasic
  2390  1050 863d               	stx dpla
  2391  1052 a91c               	lda #$1c
  2392  1054 853f               	sta dpla_h
  2393  1056 2210151c           	jsl l_prcdpla
  2394  105a 4c3304             	jmp moncmd
  2395                          .sigtxt
  2396  105d 494d4c4241534943   	!tx "IMLBASIC"
  2397                          .nobasic
  2398  1065 4e6f204241534943...	!tx "No BASIC loaded"
  2399  1074 0d00               	!byte $0d, $00
  2400                          
  2401                          	!zone mliinstall
  2402                          mliinstall				;point the MLI, FILER and CATALOG vectors ($001010, $001018, $001020)
  2403  1076 08                 	php				;at the MLI: its header has "IMLPRDOS" at +8, on a $100 boundary
  2404  1077 c210               	rep #$10			;between BASIC and the end of bank $1C; they're JML header+0, +4
  2405  1079 e220               	sep #$20			;and +22. No MLI: they go to nomli/nofiler. DB = $1C, D = 0
  2406                          	!as
  2407                          	!rl
  2408  107b 642a               	stz scratch2
  2409  107d a91a               	lda #>basicbase
  2410  107f 852b               	sta scratch2_m
  2411  1081 a91c               	lda #$1c
  2412  1083 852c               	sta scratch2_h
  2413                          .look
  2414  1085 a00800             	ldy #$0008
  2415                          .sig
  2416  1088 b72a               	lda [scratch2],y
  2417  108a d9f810             	cmp .sigtxt-8,y
  2418  108d d03b               	bne .next
  2419  108f c8                 	iny
  2420  1090 c01000             	cpy #$0010
  2421  1093 d0f3               	bne .sig
  2422  1095 a95c               	lda #$5c			;found: JML header, header+4, header+22
  2423  1097 8f101000           	sta+3 $001010
  2424  109b 8f181000           	sta+3 $001018
  2425  109f 8f201000           	sta+3 $001020
  2426  10a3 a91c               	lda #$1c
  2427  10a5 8f131000           	sta+3 $001013
  2428  10a9 8f1b1000           	sta+3 $00101b
  2429  10ad 8f231000           	sta+3 $001023
  2430  10b1 c220               	rep #$20
  2431                          	!al
  2432  10b3 a52a               	lda scratch2
  2433  10b5 8f111000           	sta+3 $001011
  2434  10b9 18                 	clc
  2435  10ba 690400             	adc #4
  2436  10bd 8f191000           	sta+3 $001019
  2437  10c1 691200             	adc #18
  2438  10c4 8f211000           	sta+3 $001021
  2439  10c8 28                 	plp
  2440  10c9 60                 	rts
  2441                          	!as
  2442                          .next
  2443  10ca e62b               	inc scratch2_m
  2444  10cc d0b7               	bne .look
  2445  10ce a95c               	lda #$5c			;not there
  2446  10d0 8f101000           	sta+3 $001010
  2447  10d4 8f181000           	sta+3 $001018
  2448  10d8 8f201000           	sta+3 $001020
  2449  10dc a91c               	lda #$1c
  2450  10de 8f131000           	sta+3 $001013
  2451  10e2 8f1b1000           	sta+3 $00101b
  2452  10e6 8f231000           	sta+3 $001023
  2453  10ea c220               	rep #$20
  2454                          	!al
  2455  10ec a90811             	lda #nomli
  2456  10ef 8f111000           	sta+3 $001011
  2457  10f3 a92311             	lda #nofiler
  2458  10f6 8f191000           	sta+3 $001019
  2459  10fa 8f211000           	sta+3 $001021
  2460  10fe 28                 	plp
  2461  10ff 60                 	rts
  2462                          	!as
  2463                          .sigtxt
  2464  1100 494d4c5052444f53   	!tx "IMLPRDOS"
  2465                          
  2466                          nomli					;the MLI vector without an MLI (any mode): skip the 4 inline bytes,
  2467  1108 08                 	php				;A = 1 (as wide as A is), carry set
  2468  1109 c208               	rep #$08			;(binary arithmetic: PLP gives the caller's D flag back)
  2469  110b e220               	sep #$20
  2470  110d a302               	lda 2,s
  2471  110f 18                 	clc
  2472  1110 6904               	adc #4
  2473  1112 8302               	sta 2,s
  2474  1114 a303               	lda 3,s
  2475  1116 6900               	adc #0
  2476  1118 8303               	sta 3,s
  2477  111a 28                 	plp
  2478  111b af21111c           	lda+3 $1c0000 + .one
  2479  111f 38                 	sec
  2480  1120 6b                 	rtl
  2481                          .one
  2482  1121 0100               	!word $0001
  2483                          
  2484                          nofiler					;the FILER/CATALOG vectors without an MLI (native mode): "No MLI",
  2485  1123 08                 	php				;A = 1, carry set
  2486  1124 c238               	rep #$38
  2487                          	!al
  2488                          	!rl
  2489  1126 da                 	phx
  2490  1127 e220               	sep #$20
  2491                          	!as
  2492  1129 a20000             	ldx #$0000
  2493                          .pr
  2494  112c bf47111c           	lda+3 $1c0000 + .msg,x
  2495  1130 f00b               	beq .done
  2496  1132 8f12fc1b           	sta IO_CON_CHAROUT
  2497  1136 8f13fc1b           	sta IO_CON_REGISTER
  2498  113a e8                 	inx
  2499  113b 80ef               	bra .pr
  2500                          .done
  2501  113d c230               	rep #$30
  2502                          	!al
  2503  113f fa                 	plx
  2504  1140 28                 	plp
  2505  1141 af21111c           	lda+3 $1c0000 + .one
  2506  1145 38                 	sec
  2507  1146 6b                 	rtl
  2508                          	!as
  2509                          	!rl
  2510                          .msg
  2511  1147 4e6f204d4c49       	!tx "No MLI"
  2512  114d 0d00               	!byte $0d, $00
  2513                          
  2514                          	!zone widthcmd
  2515                          widthcmd				;W shows the A and X/Y widths the disassembler and assembler use,
  2516  114f 200e0f             	jsr skipsp			;WA 0/1 and WX 0/1 set them (0 = 8 bit, 1 = 16 bit)
  2517  1152 203c00             	jsr parse_getchar
  2518  1155 c90d               	cmp #$0d
  2519  1157 f02d               	beq .show
  2520  1159 a22d00             	ldx #alarge
  2521  115c c941               	cmp #'A'
  2522  115e f00a               	beq .val
  2523  1160 a22e00             	ldx #xlarge
  2524  1163 c958               	cmp #'X'
  2525  1165 f003               	beq .val
  2526                          .err
  2527  1167 4cc703             	jmp monerror
  2528                          .val
  2529  116a da                 	phx
  2530  116b 203a0f             	jsr gethex24
  2531  116e fa                 	plx
  2532  116f 90f6               	bcc .err
  2533  1171 200e0f             	jsr skipsp
  2534  1174 a737               	lda [parseptr]
  2535  1176 c90d               	cmp #$0d
  2536  1178 d0ed               	bne .err
  2537  117a a510               	lda asmval
  2538  117c f006               	beq .set			;0: 8 bit
  2539  117e c901               	cmp #$01
  2540  1180 d0e5               	bne .err
  2541  1182 a980               	lda #$80			;1: 16 bit
  2542                          .set
  2543  1184 9500               	sta $00,x
  2544                          .show
  2545  1186 a941               	lda #'A'
  2546  1188 20000f             	jsr preq
  2547  118b a52d               	lda alarge
  2548  118d 20a611             	jsr .bits
  2549  1190 a920               	lda #' '
  2550  1192 20050f             	jsr prch
  2551  1195 a958               	lda #'X'
  2552  1197 20000f             	jsr preq
  2553  119a a52e               	lda xlarge
  2554  119c 20a611             	jsr .bits
  2555  119f 8f17fc1b           	sta IO_CON_CR
  2556  11a3 4c3304             	jmp moncmd
  2557                          .bits					;"8" or "16" for the flag in A
  2558  11a6 3005               	bmi .b16
  2559  11a8 a938               	lda #'8'
  2560  11aa 4c050f             	jmp prch
  2561                          .b16
  2562  11ad a931               	lda #'1'
  2563  11af 20050f             	jsr prch
  2564  11b2 a936               	lda #'6'
  2565  11b4 4c050f             	jmp prch
  2566                          
  2567                          	!zone asmcmd
  2568                          asmcmd					;! [addr]: assemble a line at a time, an empty line ends
  2569  11b7 203a0f             	jsr gethex24
  2570  11ba 9003               	bcc .line
  2571  11bc 20880f             	jsr setaddr
  2572                          .line
  2573  11bf 20db00             	jsr prdumpaddr
  2574  11c2 228e141c           	jsl l_getline
  2575  11c6 226c141c           	jsl l_ucline
  2576  11ca 203200             	jsr parse_setup
  2577  11cd 200e0f             	jsr skipsp
  2578  11d0 a737               	lda [parseptr]
  2579  11d2 c90d               	cmp #$0d
  2580  11d4 d003               	bne .notempty
  2581  11d6 4c3304             	jmp moncmd
  2582                          .notempty
  2583  11d9 a637               	ldx parseptr			;"addr:" moves to addr
  2584  11db 8622               	stx asmsave
  2585  11dd 203a0f             	jsr gethex24
  2586  11e0 9015               	bcc .mnem
  2587  11e2 a93a               	lda #':'
  2588  11e4 201a0f             	jsr expect
  2589  11e7 900e               	bcc .mnem
  2590  11e9 20880f             	jsr setaddr
  2591  11ec 200e0f             	jsr skipsp
  2592  11ef a737               	lda [parseptr]
  2593  11f1 c90d               	cmp #$0d
  2594  11f3 f0ca               	beq .line
  2595  11f5 8004               	bra .asm
  2596                          .mnem
  2597  11f7 a622               	ldx asmsave
  2598  11f9 8637               	stx parseptr
  2599                          .asm
  2600  11fb 200f12             	jsr asmline
  2601  11fe b0bf               	bcs .line
  2602  1200 a2d703             	ldx #monsynerr
  2603  1203 863d               	stx dpla
  2604  1205 a91c               	lda #$1c
  2605  1207 853f               	sta dpla_h
  2606  1209 2210151c           	jsl l_prcdpla
  2607  120d 80b0               	bra .line
  2608                          
  2609                          asmline					;assemble the line at parseptr to mondump, list it, and move on.
  2610  120f a20000             	ldx #$0000			;carry clear if it can't be done
  2611                          .mc					;the mnemonic
  2612  1212 a737               	lda [parseptr]
  2613  1214 c941               	cmp #'A'
  2614  1216 903e               	bcc .bad
  2615  1218 c95b               	cmp #'Z'+1
  2616  121a b03a               	bcs .bad
  2617  121c 951a               	sta asmch,x
  2618  121e 203c00             	jsr parse_getchar
  2619  1221 e8                 	inx
  2620  1222 e00300             	cpx #$0003
  2621  1225 d0eb               	bne .mc
  2622  1227 a737               	lda [parseptr]
  2623  1229 c920               	cmp #' '
  2624  122b f004               	beq .mok
  2625  122d c90d               	cmp #$0d
  2626  122f d025               	bne .bad
  2627                          .mok
  2628  1231 a20000             	ldx #$0000
  2629  1234 6414               	stz asmmnem
  2630                          .ml
  2631  1236 bdac0d             	lda mnems,x
  2632  1239 c51a               	cmp asmch
  2633  123b d00e               	bne .mn
  2634  123d bdad0d             	lda mnems+1,x
  2635  1240 c51b               	cmp asmch+1
  2636  1242 d007               	bne .mn
  2637  1244 bdae0d             	lda mnems+2,x
  2638  1247 c51c               	cmp asmch+2
  2639  1249 f00d               	beq .operand
  2640                          .mn
  2641  124b e8                 	inx
  2642  124c e8                 	inx
  2643  124d e8                 	inx
  2644  124e e614               	inc asmmnem
  2645  1250 a514               	lda asmmnem
  2646  1252 c95e               	cmp #(mnemsend - mnems) / 3
  2647  1254 d0e0               	bne .ml
  2648                          .bad
  2649  1256 18                 	clc
  2650  1257 60                 	rts
  2651                          .operand				;the operand: work out its shape
  2652  1258 6410               	stz asmval
  2653  125a 6411               	stz asmval+1
  2654  125c 6412               	stz asmval+2
  2655  125e 6413               	stz asmdig
  2656  1260 200e0f             	jsr skipsp
  2657  1263 a737               	lda [parseptr]
  2658  1265 c90d               	cmp #$0d
  2659  1267 f027               	beq .s0				;none
  2660  1269 c941               	cmp #'A'			;"A" on its own is the accumulator
  2661  126b d014               	bne .o2
  2662  126d a637               	ldx parseptr
  2663  126f 8622               	stx asmsave
  2664  1271 203c00             	jsr parse_getchar
  2665  1274 200e0f             	jsr skipsp
  2666  1277 a737               	lda [parseptr]
  2667  1279 c90d               	cmp #$0d
  2668  127b f013               	beq .s0
  2669  127d a622               	ldx asmsave
  2670  127f 8637               	stx parseptr
  2671                          .o2
  2672  1281 a923               	lda #'#'
  2673  1283 201a0f             	jsr expect
  2674  1286 900d               	bcc .o3
  2675  1288 20300f             	jsr needhex
  2676  128b a902               	lda #2				;#imm
  2677  128d 82b600             	brl .shape
  2678                          .s0
  2679  1290 a900               	lda #0
  2680  1292 82b100             	brl .shape
  2681                          .o3
  2682  1295 a928               	lda #'('
  2683  1297 201a0f             	jsr expect
  2684  129a 904c               	bcc .o4
  2685  129c 20300f             	jsr needhex
  2686  129f a92c               	lda #','
  2687  12a1 201a0f             	jsr expect
  2688  12a4 902a               	bcc .o3b
  2689  12a6 a958               	lda #'X'
  2690  12a8 201a0f             	jsr expect
  2691  12ab 900a               	bcc .o3s
  2692  12ad a929               	lda #')'
  2693  12af 202a0f             	jsr need
  2694  12b2 a906               	lda #6				;(v,X)
  2695  12b4 828f00             	brl .shape
  2696                          .o3s
  2697  12b7 a953               	lda #'S'
  2698  12b9 202a0f             	jsr need
  2699  12bc a929               	lda #')'
  2700  12be 202a0f             	jsr need
  2701  12c1 a92c               	lda #','
  2702  12c3 202a0f             	jsr need
  2703  12c6 a959               	lda #'Y'
  2704  12c8 202a0f             	jsr need
  2705  12cb a90b               	lda #11				;(v,S),Y
  2706  12cd 827600             	brl .shape
  2707                          .o3b
  2708  12d0 a929               	lda #')'
  2709  12d2 202a0f             	jsr need
  2710  12d5 a92c               	lda #','
  2711  12d7 201a0f             	jsr expect
  2712  12da a905               	lda #5				;(v)
  2713  12dc 9068               	bcc .shape
  2714  12de a959               	lda #'Y'
  2715  12e0 202a0f             	jsr need
  2716  12e3 a907               	lda #7				;(v),Y
  2717  12e5 825e00             	brl .shape
  2718                          .o4
  2719  12e8 a95b               	lda #'['
  2720  12ea 201a0f             	jsr expect
  2721  12ed 901b               	bcc .o5
  2722  12ef 20300f             	jsr needhex
  2723  12f2 a95d               	lda #']'
  2724  12f4 202a0f             	jsr need
  2725  12f7 a92c               	lda #','
  2726  12f9 201a0f             	jsr expect
  2727  12fc a908               	lda #8				;[v]
  2728  12fe 9046               	bcc .shape
  2729  1300 a959               	lda #'Y'
  2730  1302 202a0f             	jsr need
  2731  1305 a909               	lda #9				;[v],Y
  2732  1307 823c00             	brl .shape
  2733                          .o5
  2734  130a 20300f             	jsr needhex
  2735  130d a92c               	lda #','
  2736  130f 201a0f             	jsr expect
  2737  1312 a901               	lda #1				;v
  2738  1314 9030               	bcc .shape
  2739  1316 a958               	lda #'X'
  2740  1318 201a0f             	jsr expect
  2741  131b a903               	lda #3				;v,X
  2742  131d b027               	bcs .shape
  2743  131f a959               	lda #'Y'
  2744  1321 201a0f             	jsr expect
  2745  1324 a904               	lda #4				;v,Y
  2746  1326 b01e               	bcs .shape
  2747  1328 a953               	lda #'S'
  2748  132a 201a0f             	jsr expect
  2749  132d a90a               	lda #10				;v,S
  2750  132f b015               	bcs .shape
  2751  1331 a513               	lda asmdig			;v,v (MVN/MVP source bank, destination bank)
  2752  1333 c903               	cmp #$03
  2753  1335 b01a               	bcs .bad2
  2754  1337 a510               	lda asmval
  2755  1339 851d               	sta asmval2
  2756  133b 20300f             	jsr needhex
  2757  133e a513               	lda asmdig
  2758  1340 c903               	cmp #$03
  2759  1342 b00d               	bcs .bad2
  2760  1344 a90c               	lda #12
  2761                          .shape
  2762  1346 8515               	sta asmshape
  2763  1348 200e0f             	jsr skipsp			;nothing else on the line
  2764  134b a737               	lda [parseptr]
  2765  134d c90d               	cmp #$0d
  2766  134f f002               	beq .shok
  2767                          .bad2
  2768  1351 18                 	clc
  2769  1352 60                 	rts
  2770                          .shok
  2771  1353 c230               	rep #$30			;try the shape's addressing modes, smallest first
  2772                          	!al
  2773  1355 a515               	lda asmshape
  2774  1357 29ff00             	and #$00ff
  2775  135a aa                 	tax
  2776  135b e220               	sep #$20
  2777                          	!as
  2778  135d bd3b14             	lda shapetab,x
  2779  1360 c220               	rep #$20
  2780                          	!al
  2781  1362 29ff00             	and #$00ff
  2782  1365 aa                 	tax
  2783  1366 e220               	sep #$20
  2784                          	!as
  2785                          .cand
  2786  1368 bd4814             	lda candlists,x
  2787  136b c9ff               	cmp #$ff
  2788  136d d002               	bne .try
  2789  136f 18                 	clc
  2790  1370 60                 	rts
  2791                          .try
  2792  1371 8517               	sta asmmode
  2793  1373 8618               	stx asmcand
  2794  1375 20bc13             	jsr findop
  2795  1378 9005               	bcc .next
  2796  137a 20dc13             	jsr fits
  2797  137d b005               	bcs .emit
  2798                          .next
  2799  137f a618               	ldx asmcand
  2800  1381 e8                 	inx
  2801  1382 80e4               	bra .cand
  2802                          .emit
  2803  1384 a516               	lda asmop
  2804  1386 873a               	sta [mondump]
  2805  1388 a517               	lda asmmode
  2806  138a c908               	cmp #$08
  2807  138c f00e               	beq .rel
  2808  138e c911               	cmp #$11
  2809  1390 f00a               	beq .rel
  2810  1392 c916               	cmp #$16
  2811  1394 d00a               	bne .bytes
  2812  1396 a51d               	lda asmval2			;MVN/MVP: destination bank, then source bank
  2813  1398 8511               	sta asmval+1
  2814  139a 8004               	bra .bytes
  2815                          .rel
  2816  139c a620               	ldx asmrel
  2817  139e 8610               	stx asmval
  2818                          .bytes
  2819  13a0 a51e               	lda asmlen
  2820  13a2 3a                 	dec
  2821  13a3 f012               	beq .listit
  2822  13a5 851f               	sta asmcnt
  2823  13a7 a20000             	ldx #$0000
  2824  13aa a00100             	ldy #$0001
  2825                          .eb
  2826  13ad b510               	lda asmval,x
  2827  13af 973a               	sta [mondump],y
  2828  13b1 e8                 	inx
  2829  13b2 c8                 	iny
  2830  13b3 c61f               	dec asmcnt
  2831  13b5 d0f6               	bne .eb
  2832                          .listit
  2833  13b7 20c206             	jsr listone			;show it (this moves mondump past it)
  2834  13ba 38                 	sec
  2835  13bb 60                 	rts
  2836                          
  2837                          findop					;the opcode for asmmnem in asmmode: carry set and asmop if there is one
  2838  13bc a20000             	ldx #$0000
  2839                          .fl
  2840  13bf bdac0c             	lda mnemlist,x
  2841  13c2 c514               	cmp asmmnem
  2842  13c4 d009               	bne .fn
  2843  13c6 bdac0b             	lda mnemlenmode,x
  2844  13c9 291f               	and #$1f
  2845  13cb c517               	cmp asmmode
  2846  13cd f008               	beq .fy
  2847                          .fn
  2848  13cf e8                 	inx
  2849  13d0 e00001             	cpx #$0100
  2850  13d3 d0ea               	bne .fl
  2851  13d5 18                 	clc
  2852  13d6 60                 	rts
  2853                          .fy
  2854  13d7 8a                 	txa
  2855  13d8 8516               	sta asmop
  2856  13da 38                 	sec
  2857  13db 60                 	rts
  2858                          
  2859                          fits					;does the operand fit asmop? carry set if so, and asmlen (and asmrel)
  2860  13dc c220               	rep #$20
  2861                          	!al
  2862  13de a516               	lda asmop
  2863  13e0 29ff00             	and #$00ff
  2864  13e3 aa                 	tax
  2865  13e4 e220               	sep #$20
  2866                          	!as
  2867  13e6 bdac0b             	lda mnemlenmode,x
  2868  13e9 4a                 	lsr
  2869  13ea 4a                 	lsr
  2870  13eb 4a                 	lsr
  2871  13ec 4a                 	lsr
  2872  13ed 4a                 	lsr
  2873  13ee 852f               	sta scratch1
  2874  13f0 a516               	lda asmop
  2875  13f2 204d0b             	jsr is816			;immediates follow the M and X flags
  2876  13f5 a52f               	lda scratch1
  2877  13f7 851e               	sta asmlen
  2878  13f9 a517               	lda asmmode
  2879  13fb c916               	cmp #$16
  2880  13fd f029               	beq .ok				;(MVN/MVP: checked already)
  2881  13ff c908               	cmp #$08
  2882  1401 f010               	beq .rel8
  2883  1403 c911               	cmp #$11
  2884  1405 f025               	beq .rel16
  2885  1407 a513               	lda asmdig			;bytes the number needs
  2886  1409 1a                 	inc
  2887  140a 4a                 	lsr
  2888  140b 851f               	sta asmcnt
  2889  140d a51e               	lda asmlen
  2890  140f 3a                 	dec
  2891  1410 c51f               	cmp asmcnt			;carry set if there's room
  2892  1412 60                 	rts
  2893                          .rel8
  2894  1413 c220               	rep #$20
  2895                          	!al
  2896  1415 a510               	lda asmval			;the offset from the next instruction (in this bank)
  2897  1417 18                 	clc
  2898  1418 e53a               	sbc mondump			;(minus one more)
  2899  141a 3a                 	dec
  2900  141b 8520               	sta asmrel
  2901  141d 18                 	clc
  2902  141e 698000             	adc #$0080
  2903  1421 c90001             	cmp #$0100			;in -128..127?
  2904  1424 e220               	sep #$20
  2905                          	!as
  2906  1426 b002               	bcs .no
  2907                          .ok
  2908  1428 38                 	sec
  2909  1429 60                 	rts
  2910                          .no
  2911  142a 18                 	clc
  2912  142b 60                 	rts
  2913                          .rel16
  2914  142c c220               	rep #$20
  2915                          	!al
  2916  142e a510               	lda asmval
  2917  1430 18                 	clc
  2918  1431 e53a               	sbc mondump
  2919  1433 3a                 	dec
  2920  1434 3a                 	dec
  2921  1435 8520               	sta asmrel
  2922  1437 e220               	sep #$20
  2923                          	!as
  2924  1439 38                 	sec
  2925  143a 60                 	rts
  2926                          
  2927                          shapetab				;where each operand shape's addressing modes start in candlists
  2928  143b 0002080a           	!byte .c0 - candlists, .c1 - candlists, .c2 - candlists, .c3 - candlists
  2929  143f 0e111417           	!byte .c4 - candlists, .c5 - candlists, .c6 - candlists, .c7 - candlists
  2930  1443 191c1e20           	!byte .c8 - candlists, .c9 - candlists, .c10 - candlists, .c11 - candlists
  2931  1447 22                 	!byte .c12 - candlists
  2932                          candlists
  2933  1448 04ff               .c0	!byte $04, $ff			;none: implied
  2934  144a 0811000607ff       .c1	!byte $08, $11, $00, $06, $07, $ff	;v: rel8, rel16, $xx, $yyxx, $zzyyxx
  2935  1450 05ff               .c2	!byte $05, $ff			;#v
  2936  1452 0c0e10ff           .c3	!byte $0c, $0e, $10, $ff	;v,X
  2937  1456 140fff             .c4	!byte $14, $0f, $ff		;v,Y
  2938  1459 0a12ff             .c5	!byte $0a, $12, $ff		;(v)
  2939  145c 0113ff             .c6	!byte $01, $13, $ff		;(v,X)
  2940  145f 09ff               .c7	!byte $09, $ff			;(v),Y
  2941  1461 0315ff             .c8	!byte $03, $15, $ff		;[v]
  2942  1464 0dff               .c9	!byte $0d, $ff			;[v],Y
  2943  1466 02ff               .c10	!byte $02, $ff			;v,S
  2944  1468 0bff               .c11	!byte $0b, $ff			;(v,S),Y
  2945  146a 16ff               .c12	!byte $16, $ff			;v,v
  2946                          	
  2947                          	!zone ucline
  2948                          ucline					;convert inbuff at $170400 to upper case
  2949  146c 08                 	php
  2950  146d c210               	rep #$10
  2951  146f e220               	sep #$20
  2952                          	!as
  2953                          	!rl
  2954  1471 a20000             	ldx #$0000
  2955                          .local2
  2956  1474 bf000417           	lda inbuff,x
  2957  1478 f012               	beq .local4			;hit the zero, so bail
  2958  147a c961               	cmp #'a'
  2959  147c 900b               	bcc .local3			;less then lowercase a, so ignore
  2960  147e c97b               	cmp #'z' + 1		;less than next character after lowercase z?
  2961  1480 b007               	bcs .local3			;greater than or equal, so ignore
  2962  1482 38                 	sec
  2963  1483 e920               	sbc #('z' - 'Z')	;make upper case
  2964  1485 9f000417           	sta inbuff,x
  2965                          .local3
  2966  1489 e8                 	inx
  2967  148a 80e8               	bra .local2
  2968                          .local4
  2969  148c 28                 	plp
  2970  148d 6b                 	rtl
  2971                          	
  2972                          	!zone getline
  2973                          getline
  2974  148e 08                 	php
  2975  148f c210               	rep #$10
  2976  1491 e220               	sep #$20
  2977                          	!as
  2978                          	!rl
  2979  1493 a20000             	ldx #$0000
  2980                          .local2
  2981  1496 af00fc1b           	lda IO_KEYQ_SIZE
  2982  149a f0fa               	beq .local2
  2983  149c af01fc1b           	lda IO_KEYQ_WAITING
  2984  14a0 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  2985  14a4 c90d               	cmp #$0d			;carriage return yet?
  2986  14a6 f01c               	beq .local3
  2987  14a8 c908               	cmp #$08			;backspace/back arrow?
  2988  14aa f029               	beq .local4
  2989  14ac c920               	cmp #$20 			;generally any control character besides what we're specifically looking for?
  2990  14ae 90e6               	bcc .local2		 		;yes, so ignore it
  2991  14b0 9f000417           	sta inbuff,x 		;any other character, so register it and store it
  2992  14b4 8f12fc1b           	sta IO_CON_CHAROUT
  2993  14b8 8f13fc1b           	sta IO_CON_REGISTER
  2994  14bc e8                 	inx
  2995  14bd a90d               	lda #$0d			;tee up a CR just in case we have to fall thru below
  2996  14bf e0fe03             	cpx #$3fe			;overrun end of buffer yet?
  2997  14c2 d0d2               	bne .local2			;no, so get another char.. otherwise fall thru
  2998                          .local3
  2999  14c4 9f000417           	sta inbuff,x		;store CR
  3000  14c8 8f17fc1b           	sta IO_CON_CR
  3001  14cc e8                 	inx
  3002  14cd a900               	lda #$00			;store zero to end it all
  3003  14cf 9f000417           	sta inbuff,x
  3004  14d3 28                 	plp
  3005  14d4 6b                 	rtl
  3006                          .local4
  3007  14d5 e00000             	cpx #$0000
  3008  14d8 f0bc               	beq .local2			;no data in buffer yet, so nothing to backspace over
  3009  14da a908               	lda #$08
  3010  14dc 8f12fc1b           	sta IO_CON_CHAROUT
  3011  14e0 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char, which backs up the cursor
  3012  14e4 a920               	lda #$20
  3013  14e6 8f12fc1b           	sta IO_CON_CHAROUT
  3014  14ea 8f13fc1b           	sta IO_CON_REGISTER	;blot out the character with a space
  3015  14ee a908               	lda #$08
  3016  14f0 8f12fc1b           	sta IO_CON_CHAROUT
  3017  14f4 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char again since we advanced the cursor
  3018  14f8 ca                 	dex
  3019  14f9 809b               	bra .local2
  3020                          	
  3021                          prinbuff				;feed location of input buffer into dpla and then print
  3022  14fb 08                 	php
  3023  14fc c210               	rep #$10
  3024  14fe e220               	sep #$20
  3025                          	!as
  3026                          	!rl
  3027  1500 a917               	lda #$17
  3028  1502 853f               	sta dpla_h
  3029  1504 a904               	lda #$04
  3030  1506 853e               	sta dpla_m
  3031  1508 643d               	stz dpla
  3032  150a 2210151c           	jsl l_prcdpla
  3033  150e 28                 	plp
  3034  150f 6b                 	rtl
  3035                          	
  3036                          	!zone prcdpla
  3037                          prcdpla					; print C string pointed to by dp locations $3d-$3f
  3038  1510 08                 	php					; modified for color coding (0x01/color byte to change colors)
  3039  1511 c210               	rep #$10			;  0x02 = return to default color
  3040  1513 e220               	sep #$20
  3041                          	!as
  3042                          	!rl
  3043  1515 af11fc1b           	lda IO_CON_COLOR
  3044  1519 852f               	sta scratch1
  3045  151b a00000             	ldy #$0000
  3046                          .local2
  3047  151e b73d               	lda [dpla],y
  3048  1520 f013               	beq .local3
  3049  1522 c901               	cmp #$01
  3050  1524 f017               	beq .local4
  3051  1526 c902               	cmp #$02
  3052  1528 f01d               	beq .local5
  3053  152a 8f12fc1b           	sta IO_CON_CHAROUT
  3054  152e 8f13fc1b           	sta IO_CON_REGISTER
  3055  1532 c8                 	iny
  3056  1533 80e9               	bra .local2
  3057                          .local3
  3058  1535 a52f               	lda scratch1
  3059  1537 8f11fc1b           	sta IO_CON_COLOR
  3060  153b 28                 	plp
  3061  153c 6b                 	rtl
  3062                          .local4
  3063  153d c8                 	iny
  3064  153e b73d               	lda [dpla],y
  3065  1540 8f11fc1b           	sta IO_CON_COLOR
  3066  1544 c8                 	iny
  3067  1545 80d7               	bra .local2
  3068                          .local5
  3069  1547 a52f               	lda scratch1
  3070  1549 8f11fc1b           	sta IO_CON_COLOR
  3071  154d c8                 	iny
  3072  154e 80ce               	bra .local2
  3073                          	
  3074                          	!zone prcoldpla
  3075                          prcoldpla				;print colored C string (color byte/character byte pairs) pointed to by dpla
  3076  1550 08                 	php
  3077  1551 c210               	rep #$10
  3078  1553 e220               	sep #$20
  3079                          	!as
  3080                          	!rl
  3081  1555 af11fc1b           	lda IO_CON_COLOR
  3082  1559 852f               	sta scratch1
  3083  155b a00000             	ldy #$0000
  3084                          .local2
  3085  155e b73d               	lda [dpla],y
  3086  1560 f012               	beq .local3
  3087  1562 8f11fc1b           	sta IO_CON_COLOR
  3088  1566 c8                 	iny
  3089  1567 b73d               	lda [dpla],y
  3090  1569 8f12fc1b           	sta IO_CON_CHAROUT
  3091  156d 8f13fc1b           	sta IO_CON_REGISTER
  3092  1571 c8                 	iny
  3093  1572 80ea               	bra .local2
  3094                          .local3
  3095  1574 a52f               	lda scratch1
  3096  1576 8f11fc1b           	sta IO_CON_COLOR
  3097  157a 28                 	plp
  3098  157b 6b                 	rtl
  3099                          
  3100                          initbanner
  3101  157c 0b49014d094c0120   	!byte 0x0b, 'I', 0x01, 'M', 0x09, 'L', 0x01, ' '
  3102  1584 0336033503380331...	!byte 0x03, '6', 0x03, '5', 0x03, '8', 0x03, '1', 0x03, '6', 0x03, ' '
  3103  1590 0c310c430c20       	!byte 0x0c, '1', 0x0c, 'C', 0x0c, ' '
  3104  1596 064606690672066d...	!byte 0x06, 'F', 0x06, 'i', 0x06, 'r', 0x06, 'm', 0x06, 'w', 0x06, 'a', 0x06, 'r', 0x06, 'e', 0x06, ' '
  3105  15a8 0d760d300d30       	!byte 0x0d, 'v', 0x0d, '0', 0x0d, '0'
  3106  15ae 010d               	!byte 0x01, 0x0d
  3107  15b0 00                 	!byte 0x00
  3108                          
  3109                          initstring
  3110  15b1 0101               	!byte 0x01, 0x01
  3111  15b3 53797374656d204d...	!tx "System Monitor"
  3112  15c1 0d                 	!byte 0x0d
  3113  15c2 0d                 	!byte 0x0d
  3114  15c3 00                 	!byte 0
  3115                          
  3116                          helpmsg
  3117  15c4 010e               	!byte 0x01, 0x0e
  3118  15c6 494d4c2036353831...	!tx "IML 65816 Monitor Commands"
  3119  15e0 02                 	!byte 0x02
  3120  15e1 0d                 	!byte $0d
  3121  15e2 41203c616464723e...	!tx "A <addr>  Dump ASCII"
  3122  15f6 0d                 	!byte $0d
  3123  15f7 42203c62616e6b3e...	!tx "B <bank>  Change bank"
  3124  160c 0d                 	!byte $0d
  3125  160d 43203c636f6c6f72...	!tx "C <color> Change terminal colors"
  3126  162d 0d                 	!byte $0d
  3127  162e 44203c616464723e...	!tx "D <addr>  Dump hex"
  3128  1640 0d                 	!byte $0d
  3129  1641 45203c616464723e...	!tx "E <addr> <byte> <byte>...  Enter bytes"
  3130  1667 0d                 	!byte $0d
  3131  1668 463f202020202020...	!tx "F?        Floating Point Support Help"
  3132  168d 0d                 	!byte $0d
  3133  168e 47203c616464723e...	!tx "G <addr>  Run code (JSL; RTL returns)"
  3134  16b3 0d                 	!byte $0d
  3135  16b4 4c203c616464723e...	!tx "L <addr>  Disassemble 65816 Inst."
  3136  16d5 0d                 	!byte $0d
  3137  16d6 4d203c6d6f64653e...	!tx "M <mode>  Change video mode, 8/9"
  3138  16f6 0d                 	!byte $0d
  3139  16f7 5020202020202020...	!tx "P         ROM filer (volumes, catalog)"
  3140  171d 0d                 	!byte $0d
  3141  171e 5120202020202020...	!tx "Q         Halt the processor"
  3142  173a 0d                 	!byte $0d
  3143  173b 575b417c5820307c...	!tx "W[A|X 0|1] A, X/Y width: 0=8 1=16 bit"
  3144  1760 0d                 	!byte $0d
  3145  1761 5a5b575d20202020...	!tx "Z[W]      BASIC (ZW: warm start)"
  3146  1781 0d                 	!byte $0d
  3147  1782 21203c616464723e...	!tx "! <addr>  Assemble (empty line ends)"
  3148  17a6 0d                 	!byte $0d
  3149  17a7 3f20202020202020...	!tx "?         This menu"
  3150  17ba 0d                 	!byte $0d
  3151  17bb 3c656e7465723e20...	!tx "<enter>   Repeat last dump command"
  3152  17dd 0d                 	!byte $0d
  3153  17de 546f207370656369...	!tx "To specify range, use <addr1.addr2>"
  3154  1801 0d00               	!byte $0d, 00
  3155                          
  3156                          fphelpmsg
  3157  1803 010e               	!byte 0x01, 0x0e
  3158  1805 494d4c20466c6f61...	!tx "IML Floating Point Support"
  3159  181f 02                 	!byte 0x02
  3160  1820 0d                 	!byte $0d
  3161  1821 466f726d61743a20...	!tx "Format: F<cmd><sz><reg>"
  3162  1838 0d                 	!byte $0d
  3163  1839 53697a65733a2046...	!tx "Sizes: F=float D=double E=extended"
  3164  185b 0d                 	!byte $0d
  3165  185c 5265676973746572...	!tx "Registers: A=FACC B=FARG"
  3166  1874 0d                 	!byte $0d
  3167  1875 46443c737a3e2020...	!tx "FD<sz>    Display FACC/FARG"
  3168  1890 0d                 	!byte $0d
  3169  1891 46433c737a3e3c72...	!tx "FC<sz><reg> <constID> Load Constant"
  3170  18b4 0d                 	!byte $0d
  3171  18b5 46493c737a3e3c72...	!tx "FI<sz><reg> Load Integer from FPINT"
  3172  18d8 0d                 	!byte $0d
  3173  18d9 46563c737a3e3c72...	!tx "FV<sz><reg> Save int(reg) to FPINT"
  3174  18fb 0d                 	!byte $0d
  3175  18fc 463c6f703e3c737a...	!tx "F<op><sz><reg> Bin Op, result in <reg>"
  3176  1922 0d                 	!byte $0d
  3177  1923 42696e617279204f...	!tx "Binary Ops: *, /, +, -"
  3178  1939 0d                 	!tx $0d
  3179  193a 464e3c737a3e3c72...	!tx "FN<sz><reg> Natural Log of <reg>"
  3180  195a 0d                 	!tx $0d
  3181  195b 46453c737a3e3c72...	!tx "FE<sz><reg> Exponential of <reg>"
  3182  197b 0d                 	!tx $0d
  3183  197c 00                 	!byte $00
  3184                          	
  3185                          monend					;BASIC goes at the next $100 boundary (65816.c loads it there)
  3186                          basicbase = (monend + $ff) & $ff00
  3187                          
