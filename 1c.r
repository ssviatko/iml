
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
    93  0003 4cf70f             	jmp+2 monreenter		;$1C0003: back to the monitor (JML here from BASIC, any mode)
    94                          
    95                          x1crominit
    96  0006 4b                 	phk
    97  0007 ab                 	plb
    98  0008 c210               	rep #$10
    99                          	!rl
   100  000a e220               	sep #$20
   101                          	!as
   102  000c a28214             	ldx #initbanner
   103  000f 863d               	stx dpla
   104  0011 a91c               	lda #$1c
   105  0013 853f               	sta dpla_h
   106  0015 2256141c           	jsl l_prcoldpla
   107  0019 a2b714             	ldx #initstring
   108  001c 863d               	stx dpla
   109  001e 2216141c           	jsl l_prcdpla
   110  0022 4c0f04             	jmp+2 monstart
   111                          
   112                          parse_setup
   113  0025 a20004             	ldx #$0400
   114  0028 8637               	stx parseptr
   115  002a a917               	lda #$17
   116  002c 8539               	sta parseptr_h
   117  002e 60                 	rts
   118                          	
   119                          	!zone parse_getchar
   120                          parse_getchar			;get char from inbuff, assumes 8 bit A, 16 bit X
   121  002f a737               	lda [parseptr]
   122  0031 48                 	pha
   123  0032 e637               	inc parseptr
   124  0034 d006               	bne .local2
   125  0036 e638               	inc parseptr_m
   126  0038 d002               	bne .local2
   127  003a e639               	inc parseptr_h
   128                          .local2
   129  003c 68                 	pla
   130  003d 60                 	rts
   131                          	
   132                          	!zone parse_addr
   133                          parse_addr				;see if user specified an address on line.
   134  003e a900               	lda #$00
   135  0040 48                 	pha
   136  0041 48                 	pha					;make space for working value on the stack
   137  0042 8535               	sta monrange		;clear range flag
   138                          .throwaway
   139  0044 202f00             	jsr+2 parse_getchar
   140  0047 c920               	cmp #' '
   141  0049 f0f9               	beq .throwaway		;throw away leading spaces
   142  004b 20a700             	jsr+2 parse_getnib2	;get first nibble. call 2nd entry point since we already have character
   143  004e 9051               	bcc .no				;didn't even get one hex character, so return false
   144  0050 8301               	sta 1,s				;save it on the stack for now
   145  0052 20a400             	jsr+2 parse_getnib	;get second nibble
   146  0055 9047               	bcc .yes			;if not hex then bail
   147  0057 48                 	pha
   148  0058 a302               	lda 2,s
   149  005a 0a                 	asl
   150  005b 0a                 	asl
   151  005c 0a                 	asl
   152  005d 0a                 	asl
   153  005e 0301               	ora 1,s
   154  0060 8302               	sta 2,s
   155  0062 68                 	pla					;add to stack
   156  0063 20a400             	jsr+2 parse_getnib	;get possible third nibble
   157  0066 9036               	bcc .yes
   158  0068 c230               	rep #$30			;we're dealing with a 16 bit value now
   159                          	!al
   160  006a 290f00             	and #$000f
   161  006d 48                 	pha
   162  006e a303               	lda 3,s
   163  0070 0a                 	asl
   164  0071 0a                 	asl
   165  0072 0a                 	asl
   166  0073 0a                 	asl
   167  0074 0301               	ora 1,s
   168  0076 8303               	sta 3,s
   169  0078 68                 	pla
   170  0079 e220               	sep #$20
   171                          	!as
   172  007b 20a400             	jsr+2 parse_getnib
   173  007e 901e               	bcc .yes
   174  0080 c230               	rep #$30
   175                          	!al
   176  0082 290f00             	and #$000f
   177  0085 48                 	pha
   178  0086 a303               	lda 3,s
   179  0088 0a                 	asl
   180  0089 0a                 	asl
   181  008a 0a                 	asl
   182  008b 0a                 	asl
   183  008c 0301               	ora 1,s
   184  008e 8303               	sta 3,s
   185  0090 68                 	pla
   186  0091 e220               	sep #$20			;fall thru to yes on 4th nibble
   187                          	!as
   188  0093 202f00             	jsr parse_getchar	;check to see if next char is a . so we can specify ranges
   189  0096 c92e               	cmp #'.'
   190  0098 d004               	bne .yes
   191  009a a980               	lda #$80
   192  009c 8535               	sta monrange
   193                          .yes
   194  009e 7a                 	ply					;get 16 bit work address off of stack
   195  009f 38                 	sec					;got address, return
   196  00a0 60                 	rts
   197                          .no
   198  00a1 7a                 	ply					;clear stack
   199  00a2 18                 	clc					;no address found, return
   200  00a3 60                 	rts
   201                          parse_getnib
   202  00a4 202f00             	jsr parse_getchar
   203                          parse_getnib2			;enter here after we've thrown away leading spaces
   204  00a7 c920               	cmp #' '
   205  00a9 f021               	beq .outrng			;space = end of value
   206  00ab c92e               	cmp #'.'
   207  00ad d006               	bne .notrange
   208  00af a980               	lda #$80
   209  00b1 8535               	sta monrange		;this is the start of a range specification
   210  00b3 18                 	clc
   211  00b4 60                 	rts
   212                          .notrange
   213  00b5 c941               	cmp #$41
   214  00b7 900b               	bcc .outrnga
   215  00b9 c947               	cmp #$47
   216  00bb b007               	bcs .outrnga
   217  00bd 38                 	sec
   218  00be e907               	sbc #$07			;in range of A-F
   219                          .success
   220  00c0 290f               	and #$0f
   221  00c2 38                 	sec
   222  00c3 60                 	rts
   223                          .outrnga				;test if 0-9
   224  00c4 c930               	cmp #$30
   225  00c6 9004               	bcc .outrng
   226  00c8 c93a               	cmp #$3a
   227  00ca 90f4               	bcc .success		;less than 3a, but >= 30, else fall thru to outrng
   228                          .outrng
   229  00cc 18                 	clc
   230  00cd 60                 	rts
   231                          	
   232                          prdumpaddr
   233  00ce a53c               	lda mondump_h			;print long address
   234  00d0 203306             	jsr+2 prhex
   235  00d3 a92f               	lda #'/'
   236  00d5 8f12fc1b           	sta IO_CON_CHAROUT
   237  00d9 8f13fc1b           	sta IO_CON_REGISTER
   238  00dd a63a               	ldx mondump
   239  00df 202906             	jsr+2 prhex16
   240  00e2 a92d               	lda #'-'
   241  00e4 8f12fc1b           	sta IO_CON_CHAROUT
   242  00e8 8f13fc1b           	sta IO_CON_REGISTER
   243  00ec a920               	lda #' '
   244  00ee 8f12fc1b           	sta IO_CON_CHAROUT
   245  00f2 8f13fc1b           	sta IO_CON_REGISTER
   246  00f6 60                 	rts
   247                          	
   248                          adjdumpaddr					;add 8 to dump address
   249  00f7 c230               	rep #$30
   250                          	!al
   251  00f9 a53a               	lda mondump
   252  00fb 18                 	clc
   253  00fc 690800             	adc #$0008
   254  00ff 853a               	sta mondump
   255  0101 e220               	sep #$20
   256                          	!as
   257  0103 08                 	php						;save carry state.. did we carry to the bank?
   258  0104 a53c               	lda mondump_h
   259  0106 6900               	adc #$00
   260  0108 853c               	sta mondump_h
   261  010a 28                 	plp
   262  010b 60                 	rts
   263                          
   264                          	!zone fpcmd
   265                          fphelp
   266  010c a2e216             	ldx #fphelpmsg
   267  010f 863d               	stx dpla
   268  0111 a91c               	lda #$1c
   269  0113 853f               	sta dpla_h
   270  0115 2216141c           	jsl l_prcdpla
   271  0119 4c2604             	jmp moncmd
   272                          fpcmd
   273  011c 202f00             	jsr parse_getchar
   274  011f c93f               	cmp #'?'
   275  0121 f0e9               	beq fphelp
   276  0123 c944               	cmp #'D'
   277  0125 d003               	bne .fpcmd1
   278  0127 4c9f02             	jmp fpdisp
   279                          .fpcmd1
   280  012a c943               	cmp #'C'
   281  012c d003               	bne .fpcmd2
   282  012e 4c7a02             	jmp fploadconst
   283                          .fpcmd2
   284  0131 c92a               	cmp #'*'
   285  0133 d003               	bne .fpcmd6
   286  0135 4c0e02             	jmp fpmultiply
   287                          .fpcmd6
   288  0138 c92f               	cmp #'/'
   289  013a d003               	bne .fpcmd5
   290  013c 4c2902             	jmp fpdivide
   291                          .fpcmd5
   292  013f c92b               	cmp #'+'
   293  0141 d003               	bne .fpcmd4
   294  0143 4c4402             	jmp fpadd
   295                          .fpcmd4
   296  0146 c92d               	cmp #'-'
   297  0148 d003               	bne .fpcmd3
   298  014a 4c5f02             	jmp fpsubtract
   299                          .fpcmd3
   300  014d c94e               	cmp #'N'
   301  014f d003               	bne .fpcmdln
   302  0151 4cd801             	jmp fpln
   303                          .fpcmdln
   304  0154 c945               	cmp #'E'
   305  0156 d003               	bne .fpcmdexp
   306  0158 4cf301             	jmp fpexp
   307                          .fpcmdexp
   308  015b c949               	cmp #'I'
   309  015d f043               	beq fpiload
   310  015f c956               	cmp #'V'
   311  0161 f05a               	beq fpisave
   312  0163 4cba03             	jmp monerror			;unrecognized FP command so fall thru to syntax error
   313                          
   314                          fpgetmask					;construct mask from size specifier, carry set if unregognized
   315  0166 202f00             	jsr parse_getchar
   316  0169 c946               	cmp #'F'
   317  016b d006               	bne .local1
   318  016d a900               	lda #$00
   319  016f 8529               	sta fpmask				;set bits 5/7 of fp mask to 0
   320  0171 8016               	bra .local4
   321                          .local1
   322  0173 c944               	cmp #'D'
   323  0175 d006               	bne .local2
   324  0177 a980               	lda #$80				;bit 7=1, bit 5=0
   325  0179 8529               	sta fpmask
   326  017b 800c               	bra .local4
   327                          .local2
   328  017d c945               	cmp #'E'
   329  017f d006               	bne .local3
   330  0181 a920               	lda #$20				;bit 7=0, bit 5=1
   331  0183 8529               	sta fpmask
   332  0185 8002               	bra .local4
   333                          .local3
   334  0187 38                 	sec						;unknown size
   335  0188 60                 	rts
   336                          .local4
   337  0189 18                 	clc
   338  018a 60                 	rts
   339                          	
   340                          fpgetregspec
   341  018b 202f00             	jsr parse_getchar		;set fpregspec to 00 or 40 depending on register specified
   342  018e c941               	cmp #'A'
   343  0190 d004               	bne .localgrs1
   344  0192 6428               	stz fpregspec
   345  0194 8008               	bra .localgrs3
   346                          .localgrs1
   347  0196 c942               	cmp #'B'
   348  0198 d006               	bne .localgrs4
   349  019a a940               	lda #$40
   350  019c 8528               	sta fpregspec
   351                          .localgrs3
   352  019e 18                 	clc
   353  019f 60                 	rts
   354                          .localgrs4
   355  01a0 38                 	sec
   356  01a1 60                 	rts
   357                          
   358                          fpiload
   359  01a2 206601             	jsr fpgetmask
   360  01a5 9003               	bcc .fpil1
   361  01a7 4cba03             	jmp monerror
   362                          .fpil1
   363  01aa 208b01             	jsr fpgetregspec
   364  01ad 9003               	bcc .fpil2
   365  01af 4cba03             	jmp monerror
   366                          .fpil2
   367  01b2 a529               	lda fpmask
   368  01b4 0528               	ora fpregspec
   369  01b6 8f47fc1b           	sta IO_FP_ILOAD
   370  01ba 4c2604             	jmp moncmd
   371                          
   372                          fpisave
   373  01bd 206601             	jsr fpgetmask
   374  01c0 9003               	bcc .fpis1
   375  01c2 4cba03             	jmp monerror
   376                          .fpis1
   377  01c5 208b01             	jsr fpgetregspec
   378  01c8 9003               	bcc .fpis2
   379  01ca 4cba03             	jmp monerror
   380                          .fpis2
   381  01cd a529               	lda fpmask
   382  01cf 0528               	ora fpregspec
   383  01d1 8f48fc1b           	sta IO_FP_ISAVE
   384  01d5 4c2604             	jmp moncmd
   385                          
   386                          fpln
   387  01d8 206601             	jsr fpgetmask
   388  01db 9003               	bcc .fpln1
   389  01dd 4cba03             	jmp monerror
   390                          .fpln1
   391  01e0 208b01             	jsr fpgetregspec
   392  01e3 9003               	bcc .fpln2
   393  01e5 4cba03             	jmp monerror
   394                          .fpln2
   395  01e8 a529               	lda fpmask
   396  01ea 0528               	ora fpregspec
   397  01ec 8f46fc1b           	sta IO_FP_LN
   398  01f0 4c2604             	jmp moncmd
   399                          
   400                          fpexp
   401  01f3 206601             	jsr fpgetmask
   402  01f6 9003               	bcc .fpexp1
   403  01f8 4cba03             	jmp monerror
   404                          .fpexp1
   405  01fb 208b01             	jsr fpgetregspec
   406  01fe 9003               	bcc .fpexp2
   407  0200 4cba03             	jmp monerror
   408                          .fpexp2
   409  0203 a529               	lda fpmask
   410  0205 0528               	ora fpregspec
   411  0207 8f49fc1b           	sta IO_FP_EXP
   412  020b 4c2604             	jmp moncmd
   413                          
   414                          fpmultiply
   415  020e 206601             	jsr fpgetmask
   416  0211 9003               	bcc .fpmultiply1
   417  0213 4cba03             	jmp monerror
   418                          .fpmultiply1
   419  0216 208b01             	jsr fpgetregspec
   420  0219 9003               	bcc .fpmultiply2
   421  021b 4cba03             	jmp monerror
   422                          .fpmultiply2
   423  021e a529               	lda fpmask
   424  0220 0528               	ora fpregspec
   425  0222 8f42fc1b           	sta IO_FP_MULTIPLY
   426  0226 4c2604             	jmp moncmd
   427                          	
   428                          fpdivide
   429  0229 206601             	jsr fpgetmask
   430  022c 9003               	bcc .fpdivide1
   431  022e 4cba03             	jmp monerror
   432                          .fpdivide1
   433  0231 208b01             	jsr fpgetregspec
   434  0234 9003               	bcc .fpdivide2
   435  0236 4cba03             	jmp monerror
   436                          .fpdivide2
   437  0239 a529               	lda fpmask
   438  023b 0528               	ora fpregspec
   439  023d 8f43fc1b           	sta IO_FP_DIVIDE
   440  0241 4c2604             	jmp moncmd
   441                          	
   442                          fpadd
   443  0244 206601             	jsr fpgetmask
   444  0247 9003               	bcc .fpadd1
   445  0249 4cba03             	jmp monerror
   446                          .fpadd1
   447  024c 208b01             	jsr fpgetregspec
   448  024f 9003               	bcc .fpadd2
   449  0251 4cba03             	jmp monerror
   450                          .fpadd2
   451  0254 a529               	lda fpmask
   452  0256 0528               	ora fpregspec
   453  0258 8f44fc1b           	sta IO_FP_ADD
   454  025c 4c2604             	jmp moncmd
   455                          	
   456                          fpsubtract
   457  025f 206601             	jsr fpgetmask
   458  0262 9003               	bcc .fpsubtract1
   459  0264 4cba03             	jmp monerror
   460                          .fpsubtract1
   461  0267 208b01             	jsr fpgetregspec
   462  026a 9003               	bcc .fpsubtract2
   463  026c 4cba03             	jmp monerror
   464                          .fpsubtract2
   465  026f a529               	lda fpmask
   466  0271 0528               	ora fpregspec
   467  0273 8f45fc1b           	sta IO_FP_SUBTRACT
   468  0277 4c2604             	jmp moncmd
   469                          	
   470                          fploadconst
   471  027a 206601             	jsr fpgetmask
   472  027d 9003               	bcc .fploadconst1
   473  027f 4cba03             	jmp monerror
   474                          .fploadconst1
   475  0282 208b01             	jsr fpgetregspec
   476  0285 9003               	bcc .fploadconst2
   477  0287 4cba03             	jmp monerror
   478                          .fploadconst2
   479  028a 203e00             	jsr parse_addr			;get const specifier
   480  028d c230               	rep #$30
   481  028f 98                 	tya
   482  0290 e220               	sep #$20
   483  0292 291f               	and #$1f				;we're only interested in values 0-31
   484  0294 0529               	ora fpmask
   485  0296 0528               	ora fpregspec
   486  0298 8f40fc1b           	sta IO_FP_INIT_CONSTANT
   487  029c 4c2604             	jmp moncmd
   488                          
   489                          fpdisp
   490  029f 206601             	jsr fpgetmask
   491  02a2 9022               	bcc fpdisp2
   492  02a4 4cba03             	jmp monerror
   493                          fpfacctxt
   494  02a7 464143433a20       	!tx "FACC: "
   495  02ad 00                 	!byte $00
   496                          fpfargtxt
   497  02ae 464152473a20       	!tx "FARG: "
   498  02b4 00                 	!byte $00
   499                          fpcondtxt
   500  02b5 4650434f4e443a20   	!tx "FPCOND: "
   501  02bd 00                 	!byte $00
   502                          fpinttxt
   503  02be 4650494e543a20     	!tx "FPINT: "
   504  02c5 00                 	!byte $00
   505                          fpdisp2
   506  02c6 a2a702             	ldx #fpfacctxt			;print FACC: tag
   507  02c9 863d               	stx dpla
   508  02cb a91c               	lda #$1c
   509  02cd 853f               	sta dpla_h
   510  02cf 2216141c           	jsl l_prcdpla
   511  02d3 a20900             	ldx #9
   512  02d6 a529               	lda fpmask
   513  02d8 2920               	and #$20
   514  02da d00c               	bne .facchex			;bit 5 set, so fall through and print 10 bytes
   515  02dc a20700             	ldx #7
   516  02df a529               	lda fpmask
   517  02e1 2980               	and #$80
   518  02e3 d003               	bne .facchex			;bit 5 clear, but bit 7 set, print 8 bytes
   519  02e5 a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   520                          .facchex					;print X number of hex bytes in reverse order
   521  02e8 bfe0fc1b           	lda FPACCUMULATOR,x
   522  02ec 203306             	jsr+2 prhex
   523  02ef ca                 	dex
   524  02f0 10f6               	bpl .facchex
   525  02f2 a529               	lda fpmask
   526  02f4 8f41fc1b           	sta IO_FP_TO_ASCII
   527  02f8 a92f               	lda #'/'
   528  02fa 8f12fc1b           	sta IO_CON_CHAROUT
   529  02fe 8f13fc1b           	sta IO_CON_REGISTER
   530  0302 a2c0fc             	ldx #FPASCII_LO16
   531  0305 863d               	stx dpla
   532  0307 a91b               	lda #$1b
   533  0309 853f               	sta dpla_h
   534  030b 2216141c           	jsl l_prcdpla
   535  030f 8f17fc1b           	sta IO_CON_CR
   536                          	
   537  0313 a2ae02             	ldx #fpfargtxt			;print FARG: tag
   538  0316 863d               	stx dpla
   539  0318 a91c               	lda #$1c
   540  031a 853f               	sta dpla_h
   541  031c 2216141c           	jsl l_prcdpla
   542  0320 a20900             	ldx #9
   543  0323 a529               	lda fpmask
   544  0325 2920               	and #$20
   545  0327 d00c               	bne .farghex			;bit 5 set, so fall through and print 10 bytes
   546  0329 a20700             	ldx #7
   547  032c a529               	lda fpmask
   548  032e 2980               	and #$80
   549  0330 d003               	bne .farghex			;bit 5 clear, but bit 7 set, print 8 bytes
   550  0332 a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   551                          .farghex					;print X number of hex bytes in reverse order
   552  0335 bff0fc1b           	lda FPARGUMENT,x
   553  0339 203306             	jsr+2 prhex
   554  033c ca                 	dex
   555  033d 10f6               	bpl .farghex
   556  033f a529               	lda fpmask
   557  0341 0940               	ora #$40				;select FARG this time
   558  0343 8f41fc1b           	sta IO_FP_TO_ASCII
   559  0347 a92f               	lda #'/'
   560  0349 8f12fc1b           	sta IO_CON_CHAROUT
   561  034d 8f13fc1b           	sta IO_CON_REGISTER
   562  0351 a2c0fc             	ldx #FPASCII_LO16
   563  0354 863d               	stx dpla
   564  0356 a91b               	lda #$1b
   565  0358 853f               	sta dpla_h
   566  035a 2216141c           	jsl l_prcdpla
   567  035e 8f17fc1b           	sta IO_CON_CR
   568                          	
   569  0362 a2b502             	ldx #fpcondtxt			;print FPCOND: tag
   570  0365 863d               	stx dpla
   571  0367 a91c               	lda #$1c
   572  0369 853f               	sta dpla_h
   573  036b 2216141c           	jsl l_prcdpla
   574  036f a920               	lda #' '
   575  0371 8f12fc1b           	sta IO_CON_CHAROUT
   576  0375 8f13fc1b           	sta IO_CON_REGISTER
   577  0379 afbffc1b           	lda FPCOND
   578  037d 203306             	jsr+2 prhex
   579  0380 8f17fc1b           	sta IO_CON_CR
   580                          	
   581  0384 a2be02             	ldx #fpinttxt			;print FPINT tab
   582  0387 863d               	stx dpla
   583  0389 a91c               	lda #$1c
   584  038b 853f               	sta dpla_h
   585  038d 2216141c           	jsl l_prcdpla
   586  0391 a920               	lda #' '
   587  0393 8f12fc1b           	sta IO_CON_CHAROUT
   588  0397 8f13fc1b           	sta IO_CON_REGISTER
   589  039b a20700             	ldx #7
   590                          .fpdisp3
   591  039e bfd8fc1b           	lda FPINT,x
   592  03a2 203306             	jsr+2 prhex
   593  03a5 ca                 	dex
   594  03a6 10f6               	bpl .fpdisp3
   595  03a8 8f17fc1b           	sta IO_CON_CR
   596                          	
   597  03ac 4c2604             	jmp moncmd
   598                          	
   599                          bankcmd
   600  03af 203e00             	jsr parse_addr
   601  03b2 9006               	bcc monerror
   602  03b4 98                 	tya
   603  03b5 853c               	sta mondump_h
   604  03b7 4c2604             	jmp moncmd
   605                          monerror
   606  03ba a2ca03             	ldx #monsynerr
   607  03bd 863d               	stx dpla
   608  03bf a91c               	lda #$1c
   609  03c1 853f               	sta dpla_h
   610  03c3 2216141c           	jsl l_prcdpla
   611  03c7 4c2604             	jmp moncmd
   612                          monsynerr
   613  03ca 53796e7461782065...	!tx "Syntax error!"
   614  03d7 0d00               	!byte $0d, $00
   615                          
   616                          colorcmd
   617  03d9 203e00             	jsr parse_addr
   618  03dc 90dc               	bcc monerror
   619  03de 98                 	tya
   620  03df 8f11fc1b           	sta IO_CON_COLOR
   621  03e3 4c2604             	jmp moncmd
   622                          	
   623                          modecmd
   624  03e6 203e00             	jsr parse_addr
   625  03e9 90cf               	bcc monerror
   626  03eb 98                 	tya
   627  03ec c908               	cmp #$08
   628  03ee 90ca               	bcc monerror
   629  03f0 c90a               	cmp #$0a
   630  03f2 b0c6               	bcs monerror
   631  03f4 8f20fc1b           	sta IO_VIDMODE
   632  03f8 a900               	lda #$00
   633  03fa 8f14fc1b           	sta IO_CON_CURSORH
   634  03fe 8f15fc1b           	sta IO_CON_CURSORV
   635  0402 a920               	lda #$20
   636  0404 8f12fc1b           	sta IO_CON_CHAROUT
   637  0408 8f10fc1b           	sta IO_CON_CLS
   638  040c 4c2604             	jmp moncmd
   639                          	
   640                          monstart				;main entry point for system monitor
   641  040f 4b                 	phk
   642  0410 ab                 	plb
   643  0411 c210               	rep #$10
   644                          	!rl
   645  0413 e220               	sep #$20
   646                          	!as
   647  0415 a20000             	ldx #$0000
   648  0418 863a               	stx mondump
   649  041a a91c               	lda #$1c
   650  041c 853c               	sta mondump_h
   651  041e a944               	lda #'D'
   652  0420 8536               	sta monlast
   653  0422 642d               	stz alarge			;disassemble/assemble immediates as 8 bit until REP says otherwise
   654  0424 642e               	stz xlarge
   655                          	
   656                          	!zone moncmd
   657                          moncmd
   658  0426 a92a               	lda #promptchar
   659  0428 8f12fc1b           	sta IO_CON_CHAROUT
   660  042c 8f13fc1b           	sta IO_CON_REGISTER
   661  0430 2294131c           	jsl l_getline
   662  0434 2272131c           	jsl l_ucline
   663  0438 202500             	jsr parse_setup
   664  043b 202f00             	jsr parse_getchar
   665                          .local3
   666  043e c951               	cmp #'Q'
   667  0440 f07a               	beq haltcmd
   668  0442 c944               	cmp #'D'
   669  0444 d003               	bne .local4
   670  0446 4c7805             	jmp+2 dumpcmd
   671                          .local4
   672  0449 c90d               	cmp #$0d
   673  044b d008               	bne .local2
   674  044d a536               	lda monlast			;recall previously executed command
   675  044f c920               	cmp #$20			;make sure it isn't a control character
   676  0451 b0eb               	bcs .local3			;and retry it
   677  0453 80d1               	bra moncmd			;else recycle and try a new command
   678                          .local2
   679  0455 c941               	cmp #'A'
   680  0457 d003               	bne .localb
   681  0459 4ce204             	jmp asciidumpcmd
   682                          .localb
   683  045c c942               	cmp #'B'
   684  045e d003               	bne .local5
   685  0460 4caf03             	jmp+2 bankcmd
   686                          .local5
   687  0463 c943               	cmp #'C'
   688  0465 d003               	bne .local6
   689  0467 4cd903             	jmp+2 colorcmd
   690                          .local6
   691  046a c94d               	cmp #'M'
   692  046c d003               	bne .local7
   693  046e 4ce603             	jmp+2 modecmd
   694                          .local7
   695  0471 c945               	cmp #'E'
   696  0473 d003               	bne .local8
   697  0475 4c5306             	jmp+2 entercmd
   698                          .local8
   699  0478 c94c               	cmp #'L'
   700  047a d003               	bne .local9
   701  047c 4c8106             	jmp+2 listcmd
   702                          .local9
   703  047f c93f               	cmp #'?'
   704  0481 f029               	beq helpcmd
   705  0483 c946               	cmp #'F'
   706  0485 f01f               	beq .localfp
   707  0487 c947               	cmp #'G'
   708  0489 d003               	bne .local10
   709  048b 4c790f             	jmp gocmd
   710                          .local10
   711  048e c921               	cmp #'!'
   712  0490 d003               	bne .local11
   713  0492 4cbd10             	jmp asmcmd
   714                          .local11
   715  0495 c957               	cmp #'W'
   716  0497 d003               	bne .local12
   717  0499 4c5510             	jmp widthcmd
   718                          .local12
   719  049c c95a               	cmp #'Z'
   720  049e d003               	bne .local13
   721  04a0 4c0a10             	jmp basiccmd
   722                          .local13
   723  04a3 4c2604             	jmp moncmd
   724                          .localfp
   725  04a6 201c01             	jsr fpcmd
   726  04a9 4c2604             	jmp moncmd
   727                          	
   728                          helpcmd
   729  04ac a2ca14             	ldx #helpmsg
   730  04af 863d               	stx dpla
   731  04b1 a91c               	lda #$1c
   732  04b3 853f               	sta dpla_h
   733  04b5 2216141c           	jsl l_prcdpla
   734  04b9 4c2604             	jmp moncmd
   735                          	
   736                          haltcmd
   737  04bc a2ca04             	ldx #haltmsg
   738  04bf 863d               	stx dpla
   739  04c1 a91c               	lda #$1c
   740  04c3 853f               	sta dpla_h
   741  04c5 2216141c           	jsl l_prcdpla
   742  04c9 db                 	stp
   743                          haltmsg
   744  04ca 48616c74696e6720...	!tx "Halting 65816 engine.."
   745  04e0 0d00               	!byte $0d,$00
   746                          	
   747                          	!zone asciidumpcmd
   748                          asciidumpcmd
   749  04e2 8536               	sta monlast
   750  04e4 203e00             	jsr parse_addr
   751  04e7 9021               	bcc .local3
   752  04e9 843a               	sty mondump
   753  04eb 8433               	sty rangehigh
   754  04ed 2435               	bit monrange			;user asking for a range?
   755  04ef 1019               	bpl .local3
   756  04f1 203e00             	jsr parse_addr			;get the remaining half of the range
   757  04f4 8433               	sty rangehigh
   758  04f6 a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   759  04f8 8535               	sta monrange
   760  04fa a433               	ldy rangehigh
   761  04fc d003               	bne .local6
   762  04fe 4cba03             	jmp+2 monerror			;top of range can't be zero
   763                          .local6
   764  0501 a43a               	ldy mondump
   765  0503 c433               	cpy rangehigh
   766  0505 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   767  0507 4cba03             	jmp+2 monerror
   768                          .local3
   769  050a 20ce00             	jsr prdumpaddr
   770  050d a00000             	ldy #$0000
   771                          .local2
   772  0510 b73a               	lda [mondump],y
   773  0512 c920               	cmp #$20
   774  0514 b002               	bcs .local4
   775  0516 a92e               	lda #'.'				;substitute control character with a period
   776                          .local4
   777  0518 8f12fc1b           	sta IO_CON_CHAROUT
   778  051c 8f13fc1b           	sta IO_CON_REGISTER
   779  0520 c8                 	iny
   780  0521 af20fc1b           	lda IO_VIDMODE
   781  0525 c909               	cmp #$09
   782  0527 d007               	bne .lores1
   783  0529 c04000             	cpy #$0040
   784  052c d0e2               	bne .local2
   785  052e 8005               	bra .lores2
   786                          .lores1
   787  0530 c01000             	cpy #$0010
   788  0533 d0db               	bne .local2
   789                          .lores2
   790  0535 8f17fc1b           	sta IO_CON_CR
   791  0539 20f700             	jsr adjdumpaddr
   792  053c b035               	bcs .local5				;carry to bank, exit even if we're processing a range
   793  053e 20f700             	jsr adjdumpaddr
   794  0541 b030               	bcs .local5	
   795  0543 af20fc1b           	lda IO_VIDMODE
   796  0547 c909               	cmp #$09
   797  0549 d01e               	bne .lores3
   798  054b 20f700             	jsr adjdumpaddr
   799  054e b023               	bcs .local5	
   800  0550 20f700             	jsr adjdumpaddr
   801  0553 b01e               	bcs .local5	
   802  0555 20f700             	jsr adjdumpaddr
   803  0558 b019               	bcs .local5	
   804  055a 20f700             	jsr adjdumpaddr
   805  055d b014               	bcs .local5	
   806  055f 20f700             	jsr adjdumpaddr
   807  0562 b00f               	bcs .local5	
   808  0564 20f700             	jsr adjdumpaddr
   809  0567 b00a               	bcs .local5	
   810                          .lores3
   811  0569 2435               	bit monrange			;ranges on?
   812  056b 1006               	bpl .local5
   813  056d a433               	ldy rangehigh
   814  056f c43a               	cpy mondump
   815  0571 b097               	bcs .local3
   816                          .local5
   817  0573 6435               	stz monrange
   818  0575 4c2604             	jmp moncmd
   819                          	
   820                          	!zone dumpcmd
   821                          dumpcmd
   822  0578 8536               	sta monlast
   823  057a 203e00             	jsr parse_addr
   824  057d 9021               	bcc .local3
   825  057f 843a               	sty mondump				;if address was specified, store 16 bit y at low 16 bits of mondump address
   826  0581 8433               	sty rangehigh
   827  0583 2435               	bit monrange			;user asking for a range?
   828  0585 1019               	bpl .local3
   829  0587 203e00             	jsr parse_addr			;get the remaining half of the range
   830  058a 8433               	sty rangehigh
   831  058c a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   832  058e 8535               	sta monrange
   833  0590 a433               	ldy rangehigh
   834  0592 d003               	bne .local6
   835  0594 4cba03             	jmp+2 monerror			;top of range can't be zero
   836                          .local6
   837  0597 a43a               	ldy mondump
   838  0599 c433               	cpy rangehigh
   839  059b 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   840  059d 4cba03             	jmp+2 monerror
   841                          .local3
   842  05a0 20ce00             	jsr prdumpaddr
   843  05a3 a00000             	ldy #$0000
   844                          .local2
   845  05a6 b73a               	lda [mondump],y
   846  05a8 203306             	jsr+2 prhex
   847  05ab a920               	lda #' '
   848  05ad 8f12fc1b           	sta IO_CON_CHAROUT
   849  05b1 8f13fc1b           	sta IO_CON_REGISTER
   850  05b5 c8                 	iny
   851  05b6 af20fc1b           	lda IO_VIDMODE
   852  05ba c909               	cmp #$09
   853  05bc d03e               	bne .lores1
   854  05be c01000             	cpy #$0010
   855  05c1 d0e3               	bne .local2
   856  05c3 a920               	lda #' '
   857  05c5 8f12fc1b           	sta IO_CON_CHAROUT
   858  05c9 8f13fc1b           	sta IO_CON_REGISTER
   859  05cd a92d               	lda #'-'
   860  05cf 8f12fc1b           	sta IO_CON_CHAROUT
   861  05d3 8f13fc1b           	sta IO_CON_REGISTER
   862  05d7 a920               	lda #' '
   863  05d9 8f12fc1b           	sta IO_CON_CHAROUT
   864  05dd 8f13fc1b           	sta IO_CON_REGISTER
   865  05e1 a00000             	ldy #$0000				;print 16 bytes as ASCII... bonus when in mode 9!
   866                          .asc2
   867  05e4 b73a               	lda [mondump],y
   868  05e6 c920               	cmp #$20
   869  05e8 b002               	bcs .asc4
   870  05ea a92e               	lda #'.'				;substitute control character with a period
   871                          .asc4
   872  05ec 8f12fc1b           	sta IO_CON_CHAROUT
   873  05f0 8f13fc1b           	sta IO_CON_REGISTER
   874  05f4 c8                 	iny
   875  05f5 c01000             	cpy #$0010
   876  05f8 d0ea               	bne .asc2
   877  05fa 8005               	bra .lores2
   878                          .lores1
   879  05fc c00800             	cpy #$0008
   880  05ff d0a5               	bne .local2
   881                          .lores2
   882  0601 8f17fc1b           	sta IO_CON_CR
   883  0605 20f700             	jsr adjdumpaddr
   884  0608 b01a               	bcs .local5				;carry to bank, exit even if we're processing a range
   885  060a af20fc1b           	lda IO_VIDMODE
   886  060e c909               	cmp #$09
   887  0610 d005               	bne .lores3
   888  0612 20f700             	jsr adjdumpaddr
   889  0615 b00d               	bcs .local5
   890                          .lores3
   891  0617 2435               	bit monrange			;ranges on?
   892  0619 1009               	bpl .local5
   893  061b a433               	ldy rangehigh
   894  061d c43a               	cpy mondump
   895  061f 9003               	bcc .local5
   896  0621 4ca005             	jmp+2 .local3
   897                          .local5
   898  0624 6435               	stz monrange
   899  0626 4c2604             	jmp moncmd
   900                          	
   901                          prhex16
   902  0629 c230               	rep #$30
   903  062b 8a                 	txa
   904  062c e220               	sep #$20
   905  062e eb                 	xba
   906  062f 203306             	jsr+2 prhex
   907  0632 eb                 	xba
   908                          prhex
   909  0633 48                 	pha
   910  0634 4a                 	lsr
   911  0635 4a                 	lsr
   912  0636 4a                 	lsr
   913  0637 4a                 	lsr
   914  0638 203e06             	jsr+2 prhexnib
   915  063b 68                 	pla
   916  063c 290f               	and #$0f
   917                          prhexnib
   918  063e 0930               	ora #$30
   919  0640 c93a               	cmp #$3a
   920  0642 9003               	bcc prhexnofix
   921  0644 18                 	clc
   922  0645 6907               	adc #$07
   923                          prhexnofix
   924  0647 8f12fc1b           	sta IO_CON_CHAROUT
   925  064b 8f13fc1b           	sta IO_CON_REGISTER
   926  064f 60                 	rts
   927                          
   928                          	!zone entercmd
   929                          .local1
   930  0650 4cba03             	jmp monerror
   931                          entercmd
   932  0653 203e00             	jsr parse_addr
   933  0656 90f8               	bcc .local1			;address is mandatory
   934  0658 2435               	bit monrange
   935  065a 30f4               	bmi .local1			;ranges not allowed
   936  065c 8430               	sty enterbytes
   937  065e a53c               	lda mondump_h
   938  0660 8532               	sta enterbytes_h	;retrieve bank from mondump
   939                          .local2
   940  0662 203e00             	jsr parse_addr		;start grabbing bytes
   941  0665 9017               	bcc .enterdone
   942  0667 2435               	bit monrange
   943  0669 30e5               	bmi .local1			;stop that happening here too
   944  066b c230               	rep #$30
   945  066d 98                 	tya
   946  066e e220               	sep #$20			;get low byte of parsed address into A
   947  0670 8730               	sta [enterbytes]
   948  0672 e630               	inc enterbytes
   949  0674 d006               	bne .local3
   950  0676 e631               	inc enterbytes_m
   951  0678 d002               	bne .local3
   952  067a e632               	inc enterbytes_h
   953                          .local3
   954  067c 80e4               	bra .local2
   955                          .enterdone
   956  067e 4c2604             	jmp moncmd
   957                          	
   958                          	!zone listcmd
   959                          listcmd
   960  0681 201c0f             	jsr gethex24
   961  0684 9003               	bcc .listmany				;address is optional (6 digits sets the bank too)
   962  0686 206a0f             	jsr setaddr
   963                          .listmany
   964  0689 af20fc1b           	lda IO_VIDMODE
   965  068d c909               	cmp #$09
   966  068f d005               	bne .listmany1
   967  0691 a22000             	ldx #32
   968  0694 8003               	bra .listmany2
   969                          .listmany1
   970  0696 a20f00             	ldx #15
   971                          .listmany2
   972  0699 da                 	phx
   973  069a 20a406             	jsr+2 .listsingle
   974  069d fa                 	plx
   975  069e ca                 	dex
   976  069f d0f8               	bne .listmany2
   977  06a1 4c2604             	jmp moncmd
   978                          listone					;(the assembler lists through here too)
   979                          .listsingle
   980  06a4 a00000             	ldy #$0000
   981  06a7 20ce00             	jsr prdumpaddr
   982  06aa a73a               	lda [mondump]			;follow REP/SEP so immediates have the right size
   983  06ac c9c2               	cmp #$c2
   984  06ae f017               	beq .trrep
   985  06b0 c9e2               	cmp #$e2
   986  06b2 d02a               	bne .trdone
   987  06b4 a00100             	ldy #$0001
   988  06b7 b73a               	lda [mondump],y
   989  06b9 8920               	bit #$20
   990  06bb f002               	beq .trs1
   991  06bd 642d               	stz alarge
   992                          .trs1
   993  06bf 8910               	bit #$10
   994  06c1 f01b               	beq .trdone
   995  06c3 642e               	stz xlarge
   996  06c5 8017               	bra .trdone
   997                          .trrep
   998  06c7 a00100             	ldy #$0001
   999  06ca b73a               	lda [mondump],y
  1000  06cc aa                 	tax
  1001  06cd 2920               	and #$20
  1002  06cf f004               	beq .trr1
  1003  06d1 a980               	lda #$80
  1004  06d3 852d               	sta alarge
  1005                          .trr1
  1006  06d5 8a                 	txa
  1007  06d6 2910               	and #$10
  1008  06d8 f004               	beq .trdone
  1009  06da a980               	lda #$80
  1010  06dc 852e               	sta xlarge
  1011                          .trdone
  1012  06de a900               	lda #$00
  1013  06e0 eb                 	xba					;clear B
  1014  06e1 a73a               	lda [mondump]				;get opcode
  1015  06e3 48                 	pha					;save opcode
  1016  06e4 aa                 	tax
  1017  06e5 bd8e0b             	lda mnemlenmode,x
  1018  06e8 4a                 	lsr
  1019  06e9 4a                 	lsr
  1020  06ea 4a                 	lsr
  1021  06eb 4a                 	lsr
  1022  06ec 4a                 	lsr					;isolage opcode len
  1023  06ed 852f               	sta scratch1
  1024  06ef a73a               	lda [mondump]
  1025  06f1 202f0b             	jsr+2 is816
  1026  06f4 a52f               	lda scratch1
  1027  06f6 aa                 	tax
  1028  06f7 a00000             	ldy #$0000
  1029                          .nextbyte
  1030  06fa b73a               	lda [mondump],y
  1031  06fc 203306             	jsr prhex			;print hex
  1032  06ff a920               	lda #' '
  1033  0701 8f12fc1b           	sta IO_CON_CHAROUT
  1034  0705 8f13fc1b           	sta IO_CON_REGISTER	;print space
  1035  0709 c8                 	iny
  1036  070a ca                 	dex
  1037  070b d0ed               	bne .nextbyte
  1038  070d a920               	lda #' '
  1039  070f 20e70e             	jsr prch			;(a gap where the cursor can't be moved)
  1040  0712 a916               	lda #$16
  1041  0714 8f14fc1b           	sta IO_CON_CURSORH	;tab over
  1042  0718 68                 	pla					;get opcode back
  1043  0719 aa                 	tax
  1044  071a bd8e0c             	lda mnemlist,x
  1045  071d 8530               	sta enterbytes
  1046  071f 6431               	stz enterbytes_m	;save for 16 bit add
  1047  0721 da                 	phx					;stash our opcode
  1048  0722 c230               	rep #$30
  1049                          	!al
  1050  0724 29ff00             	and #$00ff			;switch to 16 bits, clear top
  1051  0727 0a                 	asl
  1052  0728 18                 	clc
  1053  0729 6530               	adc enterbytes		;multiply by 3
  1054  072b aa                 	tax
  1055  072c e220               	sep #$20
  1056                          	!as
  1057  072e bd8e0d             	lda mnems, x
  1058  0731 8f12fc1b           	sta IO_CON_CHAROUT
  1059  0735 8f13fc1b           	sta IO_CON_REGISTER
  1060  0739 e8                 	inx
  1061  073a bd8e0d             	lda mnems, x
  1062  073d 8f12fc1b           	sta IO_CON_CHAROUT
  1063  0741 8f13fc1b           	sta IO_CON_REGISTER
  1064  0745 e8                 	inx
  1065  0746 bd8e0d             	lda mnems, x
  1066  0749 8f12fc1b           	sta IO_CON_CHAROUT
  1067  074d 8f13fc1b           	sta IO_CON_REGISTER
  1068  0751 a920               	lda #' '
  1069  0753 8f12fc1b           	sta IO_CON_CHAROUT
  1070  0757 8f13fc1b           	sta IO_CON_REGISTER
  1071  075b fa                 	plx					;get our opcode back in index
  1072  075c a900               	lda #$00
  1073  075e eb                 	xba					;clear top byte of A if it's dirty
  1074  075f bd8e0b             	lda mnemlenmode,x
  1075  0762 291f               	and #$1f			;isolate the addressing mode
  1076  0764 0a                 	asl					;multiply by two
  1077  0765 aa                 	tax
  1078  0766 fc600b             	jsr (listamod,x)
  1079  0769 af20fc1b           	lda IO_VIDMODE
  1080  076d c909               	cmp #$09
  1081  076f d02b               	bne .fixup1
  1082  0771 a920               	lda #' '
  1083  0773 20e70e             	jsr prch
  1084  0776 20e70e             	jsr prch			;(a gap where the cursor can't be moved, like tconsole)
  1085  0779 a925               	lda #$25
  1086  077b 8f14fc1b           	sta IO_CON_CURSORH		;tab over and print our bytes as ASCII in 80 column mode
  1087  077f e230               	sep #$30				;8 bit indexes here
  1088                          	!rs
  1089  0781 a000               	ldy #$00				;print disassembly bytes as ASCII... bonus when in mode 9!
  1090                          .asc2
  1091  0783 b73a               	lda [mondump],y
  1092  0785 c920               	cmp #$20
  1093  0787 9004               	bcc .asc3
  1094  0789 c97f               	cmp #$7f
  1095  078b 9002               	bcc .asc4
  1096                          .asc3
  1097  078d a92e               	lda #'.'				;substitute control and high characters with a period
  1098                          .asc4
  1099  078f 8f12fc1b           	sta IO_CON_CHAROUT
  1100  0793 8f13fc1b           	sta IO_CON_REGISTER
  1101  0797 c8                 	iny
  1102  0798 c42f               	cpy scratch1
  1103  079a d0e7               	bne .asc2
  1104                          .fixup1
  1105  079c c210               	rep #$10
  1106                          	!rl
  1107  079e 8f17fc1b           	sta IO_CON_CR
  1108                          .fixup
  1109  07a2 a52f               	lda scratch1		;get our fixup
  1110  07a4 18                 	clc
  1111  07a5 653a               	adc mondump
  1112  07a7 853a               	sta mondump
  1113  07a9 a53b               	lda mondump_m
  1114  07ab 6900               	adc #$00
  1115  07ad 853b               	sta mondump_m
  1116  07af a53c               	lda mondump_h
  1117  07b1 6900               	adc #$00
  1118  07b3 853c               	sta mondump_h
  1119                          .goback
  1120  07b5 60                 	rts
  1121                          
  1122                          amod0
  1123  07b6 a924               	lda #'$'
  1124  07b8 8f12fc1b           	sta IO_CON_CHAROUT
  1125  07bc 8f13fc1b           	sta IO_CON_REGISTER
  1126  07c0 a00100             	ldy #$0001
  1127  07c3 b73a               	lda [mondump],y
  1128  07c5 203306             	jsr prhex
  1129  07c8 60                 	rts
  1130                          amod1
  1131  07c9 a928               	lda #'('
  1132  07cb 8f12fc1b           	sta IO_CON_CHAROUT
  1133  07cf 8f13fc1b           	sta IO_CON_REGISTER
  1134  07d3 a924               	lda #'$'
  1135  07d5 8f12fc1b           	sta IO_CON_CHAROUT
  1136  07d9 8f13fc1b           	sta IO_CON_REGISTER
  1137  07dd a00100             	ldy #$0001
  1138  07e0 b73a               	lda [mondump],y
  1139  07e2 203306             	jsr prhex
  1140  07e5 a92c               	lda #','
  1141  07e7 8f12fc1b           	sta IO_CON_CHAROUT
  1142  07eb 8f13fc1b           	sta IO_CON_REGISTER
  1143  07ef a958               	lda #'X'
  1144  07f1 8f12fc1b           	sta IO_CON_CHAROUT
  1145  07f5 8f13fc1b           	sta IO_CON_REGISTER
  1146  07f9 a929               	lda #')'
  1147  07fb 8f12fc1b           	sta IO_CON_CHAROUT
  1148  07ff 8f13fc1b           	sta IO_CON_REGISTER
  1149  0803 60                 	rts
  1150                          amod2
  1151  0804 a00100             	ldy #$0001
  1152  0807 b73a               	lda [mondump],y
  1153  0809 203306             	jsr prhex
  1154  080c a92c               	lda #','
  1155  080e 8f12fc1b           	sta IO_CON_CHAROUT
  1156  0812 8f13fc1b           	sta IO_CON_REGISTER
  1157  0816 a953               	lda #'S'
  1158  0818 8f12fc1b           	sta IO_CON_CHAROUT
  1159  081c 8f13fc1b           	sta IO_CON_REGISTER
  1160  0820 60                 	rts
  1161                          amod3
  1162  0821 a95b               	lda #'['
  1163  0823 8f12fc1b           	sta IO_CON_CHAROUT
  1164  0827 8f13fc1b           	sta IO_CON_REGISTER
  1165  082b a924               	lda #'$'
  1166  082d 8f12fc1b           	sta IO_CON_CHAROUT
  1167  0831 8f13fc1b           	sta IO_CON_REGISTER
  1168  0835 a00100             	ldy #$0001
  1169  0838 b73a               	lda [mondump],y
  1170  083a 203306             	jsr prhex
  1171  083d a95d               	lda #']'
  1172  083f 8f12fc1b           	sta IO_CON_CHAROUT
  1173  0843 8f13fc1b           	sta IO_CON_REGISTER
  1174                          amod4
  1175  0847 60                 	rts
  1176                          	!zone amod5
  1177                          amod5
  1178  0848 a923               	lda #'#'
  1179  084a 8f12fc1b           	sta IO_CON_CHAROUT
  1180  084e 8f13fc1b           	sta IO_CON_REGISTER
  1181  0852 a924               	lda #'$'
  1182  0854 8f12fc1b           	sta IO_CON_CHAROUT
  1183  0858 8f13fc1b           	sta IO_CON_REGISTER
  1184  085c a52f               	lda scratch1
  1185  085e c902               	cmp #$02
  1186  0860 f008               	beq .amod508
  1187                          .amod516
  1188  0862 a00200             	ldy #$0002
  1189  0865 b73a               	lda [mondump],y
  1190  0867 203306             	jsr prhex
  1191                          .amod508
  1192  086a a00100             	ldy #$0001
  1193  086d b73a               	lda [mondump],y
  1194  086f 203306             	jsr prhex
  1195  0872 60                 	rts
  1196                          amod6
  1197  0873 a924               	lda #'$'
  1198  0875 8f12fc1b           	sta IO_CON_CHAROUT
  1199  0879 8f13fc1b           	sta IO_CON_REGISTER
  1200  087d a00200             	ldy #$0002
  1201  0880 b73a               	lda [mondump],y
  1202  0882 203306             	jsr prhex
  1203  0885 88                 	dey
  1204  0886 b73a               	lda [mondump],y
  1205  0888 4c3306             	jmp prhex
  1206                          amod7
  1207  088b a924               	lda #'$'
  1208  088d 8f12fc1b           	sta IO_CON_CHAROUT
  1209  0891 8f13fc1b           	sta IO_CON_REGISTER
  1210  0895 a00300             	ldy #$0003
  1211  0898 b73a               	lda [mondump],y
  1212  089a 203306             	jsr prhex
  1213  089d 88                 	dey
  1214  089e b73a               	lda [mondump],y
  1215  08a0 203306             	jsr prhex
  1216  08a3 88                 	dey
  1217  08a4 b73a               	lda [mondump],y
  1218  08a6 4c3306             	jmp prhex
  1219                          amod11
  1220  08a9 a00300             	ldy #$0003
  1221  08ac 842a               	sty scratch2			;number of bytes to bump offset
  1222  08ae a00200             	ldy #$0002
  1223  08b1 b73a               	lda [mondump],y
  1224  08b3 eb                 	xba
  1225  08b4 88                 	dey
  1226  08b5 b73a               	lda [mondump],y
  1227  08b7 8014               	bra amod8nosign
  1228                          amod8
  1229  08b9 a00200             	ldy #$0002
  1230  08bc 842a               	sty scratch2
  1231  08be a900               	lda #$00
  1232  08c0 eb                 	xba						;clear high byte of A
  1233                          amod8a
  1234  08c1 a00100             	ldy #$0001
  1235  08c4 b73a               	lda [mondump],y			;get rel byte
  1236  08c6 1005               	bpl amod8nosign
  1237  08c8 48                 	pha
  1238  08c9 a9ff               	lda #$ff
  1239  08cb eb                 	xba						;sign extend if negative
  1240  08cc 68                 	pla
  1241                          amod8nosign
  1242  08cd c230               	rep #$30
  1243                          	!al
  1244  08cf 18                 	clc
  1245  08d0 653a               	adc mondump				;add to our current disassembly address
  1246  08d2 18                 	clc
  1247  08d3 652a               	adc scratch2			;add offset for instruction size
  1248  08d5 aa                 	tax
  1249  08d6 e220               	sep #$20
  1250                          	!as
  1251  08d8 a924               	lda #'$'
  1252  08da 8f12fc1b           	sta IO_CON_CHAROUT
  1253  08de 8f13fc1b           	sta IO_CON_REGISTER
  1254  08e2 202906             	jsr prhex16
  1255  08e5 60                 	rts
  1256                          amod9
  1257  08e6 a928               	lda #'('
  1258  08e8 8f12fc1b           	sta IO_CON_CHAROUT
  1259  08ec 8f13fc1b           	sta IO_CON_REGISTER
  1260  08f0 a924               	lda #'$'
  1261  08f2 8f12fc1b           	sta IO_CON_CHAROUT
  1262  08f6 8f13fc1b           	sta IO_CON_REGISTER
  1263  08fa a00100             	ldy #$0001
  1264  08fd b73a               	lda [mondump],y
  1265  08ff 203306             	jsr prhex
  1266  0902 a929               	lda #')'
  1267  0904 8f12fc1b           	sta IO_CON_CHAROUT
  1268  0908 8f13fc1b           	sta IO_CON_REGISTER
  1269  090c a92c               	lda #','
  1270  090e 8f12fc1b           	sta IO_CON_CHAROUT
  1271  0912 8f13fc1b           	sta IO_CON_REGISTER
  1272  0916 a959               	lda #'Y'
  1273  0918 8f12fc1b           	sta IO_CON_CHAROUT
  1274  091c 8f13fc1b           	sta IO_CON_REGISTER
  1275  0920 60                 	rts
  1276                          amoda
  1277  0921 a928               	lda #'('
  1278  0923 8f12fc1b           	sta IO_CON_CHAROUT
  1279  0927 8f13fc1b           	sta IO_CON_REGISTER
  1280  092b a924               	lda #'$'
  1281  092d 8f12fc1b           	sta IO_CON_CHAROUT
  1282  0931 8f13fc1b           	sta IO_CON_REGISTER
  1283  0935 a00100             	ldy #$0001
  1284  0938 b73a               	lda [mondump],y
  1285  093a 203306             	jsr prhex
  1286  093d a929               	lda #')'
  1287  093f 8f12fc1b           	sta IO_CON_CHAROUT
  1288  0943 8f13fc1b           	sta IO_CON_REGISTER
  1289  0947 60                 	rts
  1290                          amodb
  1291  0948 a928               	lda #'('
  1292  094a 8f12fc1b           	sta IO_CON_CHAROUT
  1293  094e 8f13fc1b           	sta IO_CON_REGISTER
  1294  0952 a924               	lda #'$'
  1295  0954 8f12fc1b           	sta IO_CON_CHAROUT
  1296  0958 8f13fc1b           	sta IO_CON_REGISTER
  1297  095c a00100             	ldy #$0001
  1298  095f b73a               	lda [mondump],y
  1299  0961 203306             	jsr prhex
  1300  0964 a92c               	lda #','
  1301  0966 8f12fc1b           	sta IO_CON_CHAROUT
  1302  096a 8f13fc1b           	sta IO_CON_REGISTER
  1303  096e a953               	lda #'S'
  1304  0970 8f12fc1b           	sta IO_CON_CHAROUT
  1305  0974 8f13fc1b           	sta IO_CON_REGISTER
  1306  0978 a929               	lda #')'
  1307  097a 8f12fc1b           	sta IO_CON_CHAROUT
  1308  097e 8f13fc1b           	sta IO_CON_REGISTER
  1309  0982 a92c               	lda #','
  1310  0984 8f12fc1b           	sta IO_CON_CHAROUT
  1311  0988 8f13fc1b           	sta IO_CON_REGISTER
  1312  098c a959               	lda #'Y'
  1313  098e 8f12fc1b           	sta IO_CON_CHAROUT
  1314  0992 8f13fc1b           	sta IO_CON_REGISTER
  1315  0996 60                 	rts
  1316                          amodc
  1317  0997 a924               	lda #'$'
  1318  0999 8f12fc1b           	sta IO_CON_CHAROUT
  1319  099d 8f13fc1b           	sta IO_CON_REGISTER
  1320  09a1 a00100             	ldy #$0001
  1321  09a4 b73a               	lda [mondump],y
  1322  09a6 203306             	jsr prhex
  1323  09a9 a92c               	lda #','
  1324  09ab 8f12fc1b           	sta IO_CON_CHAROUT
  1325  09af 8f13fc1b           	sta IO_CON_REGISTER
  1326  09b3 a958               	lda #'X'
  1327  09b5 8f12fc1b           	sta IO_CON_CHAROUT
  1328  09b9 8f13fc1b           	sta IO_CON_REGISTER
  1329  09bd 60                 	rts
  1330                          amodd
  1331  09be a95b               	lda #'['
  1332  09c0 8f12fc1b           	sta IO_CON_CHAROUT
  1333  09c4 8f13fc1b           	sta IO_CON_REGISTER
  1334  09c8 a924               	lda #'$'
  1335  09ca 8f12fc1b           	sta IO_CON_CHAROUT
  1336  09ce 8f13fc1b           	sta IO_CON_REGISTER
  1337  09d2 a00100             	ldy #$0001
  1338  09d5 b73a               	lda [mondump],y
  1339  09d7 203306             	jsr prhex
  1340  09da a95d               	lda #']'
  1341  09dc 8f12fc1b           	sta IO_CON_CHAROUT
  1342  09e0 8f13fc1b           	sta IO_CON_REGISTER
  1343  09e4 a92c               	lda #','
  1344  09e6 8f12fc1b           	sta IO_CON_CHAROUT
  1345  09ea 8f13fc1b           	sta IO_CON_REGISTER
  1346  09ee a959               	lda #'Y'
  1347  09f0 8f12fc1b           	sta IO_CON_CHAROUT
  1348  09f4 8f13fc1b           	sta IO_CON_REGISTER
  1349  09f8 60                 	rts
  1350                          amode
  1351  09f9 a924               	lda #'$'
  1352  09fb 8f12fc1b           	sta IO_CON_CHAROUT
  1353  09ff 8f13fc1b           	sta IO_CON_REGISTER
  1354  0a03 a00200             	ldy #$0002
  1355  0a06 b73a               	lda [mondump],y
  1356  0a08 203306             	jsr prhex
  1357  0a0b 88                 	dey
  1358  0a0c b73a               	lda [mondump],y
  1359  0a0e 203306             	jsr prhex
  1360  0a11 a92c               	lda #','
  1361  0a13 8f12fc1b           	sta IO_CON_CHAROUT
  1362  0a17 8f13fc1b           	sta IO_CON_REGISTER
  1363  0a1b a958               	lda #'X'
  1364  0a1d 8f12fc1b           	sta IO_CON_CHAROUT
  1365  0a21 8f13fc1b           	sta IO_CON_REGISTER
  1366  0a25 60                 	rts
  1367                          amodf
  1368  0a26 a924               	lda #'$'
  1369  0a28 8f12fc1b           	sta IO_CON_CHAROUT
  1370  0a2c 8f13fc1b           	sta IO_CON_REGISTER
  1371  0a30 a00200             	ldy #$0002
  1372  0a33 b73a               	lda [mondump],y
  1373  0a35 203306             	jsr prhex
  1374  0a38 88                 	dey
  1375  0a39 b73a               	lda [mondump],y
  1376  0a3b 203306             	jsr prhex
  1377  0a3e a92c               	lda #','
  1378  0a40 8f12fc1b           	sta IO_CON_CHAROUT
  1379  0a44 8f13fc1b           	sta IO_CON_REGISTER
  1380  0a48 a959               	lda #'Y'
  1381  0a4a 8f12fc1b           	sta IO_CON_CHAROUT
  1382  0a4e 8f13fc1b           	sta IO_CON_REGISTER
  1383  0a52 60                 	rts
  1384                          amod10
  1385  0a53 a924               	lda #'$'
  1386  0a55 8f12fc1b           	sta IO_CON_CHAROUT
  1387  0a59 8f13fc1b           	sta IO_CON_REGISTER
  1388  0a5d a00300             	ldy #$0003
  1389  0a60 b73a               	lda [mondump],y
  1390  0a62 203306             	jsr prhex
  1391  0a65 88                 	dey
  1392  0a66 b73a               	lda [mondump],y
  1393  0a68 203306             	jsr prhex
  1394  0a6b 88                 	dey
  1395  0a6c b73a               	lda [mondump],y
  1396  0a6e 203306             	jsr prhex
  1397  0a71 a92c               	lda #','
  1398  0a73 8f12fc1b           	sta IO_CON_CHAROUT
  1399  0a77 8f13fc1b           	sta IO_CON_REGISTER
  1400  0a7b a958               	lda #'X'
  1401  0a7d 8f12fc1b           	sta IO_CON_CHAROUT
  1402  0a81 8f13fc1b           	sta IO_CON_REGISTER
  1403  0a85 60                 	rts
  1404                          amod12
  1405  0a86 a928               	lda #'('
  1406  0a88 8f12fc1b           	sta IO_CON_CHAROUT
  1407  0a8c 8f13fc1b           	sta IO_CON_REGISTER
  1408  0a90 a924               	lda #'$'
  1409  0a92 8f12fc1b           	sta IO_CON_CHAROUT
  1410  0a96 8f13fc1b           	sta IO_CON_REGISTER
  1411  0a9a a00200             	ldy #$0002
  1412  0a9d b73a               	lda [mondump],y
  1413  0a9f 203306             	jsr prhex
  1414  0aa2 88                 	dey
  1415  0aa3 b73a               	lda [mondump],y
  1416  0aa5 203306             	jsr prhex
  1417  0aa8 a929               	lda #')'
  1418  0aaa 8f12fc1b           	sta IO_CON_CHAROUT
  1419  0aae 8f13fc1b           	sta IO_CON_REGISTER
  1420  0ab2 60                 	rts
  1421                          amod13
  1422  0ab3 a928               	lda #'('
  1423  0ab5 8f12fc1b           	sta IO_CON_CHAROUT
  1424  0ab9 8f13fc1b           	sta IO_CON_REGISTER
  1425  0abd a924               	lda #'$'
  1426  0abf 8f12fc1b           	sta IO_CON_CHAROUT
  1427  0ac3 8f13fc1b           	sta IO_CON_REGISTER
  1428  0ac7 a00200             	ldy #$0002
  1429  0aca b73a               	lda [mondump],y
  1430  0acc 203306             	jsr prhex
  1431  0acf 88                 	dey
  1432  0ad0 b73a               	lda [mondump],y
  1433  0ad2 203306             	jsr prhex
  1434  0ad5 a92c               	lda #','
  1435  0ad7 8f12fc1b           	sta IO_CON_CHAROUT
  1436  0adb 8f13fc1b           	sta IO_CON_REGISTER
  1437  0adf a958               	lda #'X'
  1438  0ae1 8f12fc1b           	sta IO_CON_CHAROUT
  1439  0ae5 8f13fc1b           	sta IO_CON_REGISTER
  1440  0ae9 a929               	lda #')'
  1441  0aeb 8f12fc1b           	sta IO_CON_CHAROUT
  1442  0aef 8f13fc1b           	sta IO_CON_REGISTER
  1443  0af3 60                 	rts
  1444                          amod14
  1445  0af4 a924               	lda #'$'
  1446  0af6 8f12fc1b           	sta IO_CON_CHAROUT
  1447  0afa 8f13fc1b           	sta IO_CON_REGISTER
  1448  0afe a00100             	ldy #$0001
  1449  0b01 b73a               	lda [mondump],y
  1450  0b03 203306             	jsr prhex
  1451  0b06 a92c               	lda #','
  1452  0b08 8f12fc1b           	sta IO_CON_CHAROUT
  1453  0b0c 8f13fc1b           	sta IO_CON_REGISTER
  1454  0b10 a959               	lda #'Y'
  1455  0b12 8f12fc1b           	sta IO_CON_CHAROUT
  1456  0b16 8f13fc1b           	sta IO_CON_REGISTER
  1457  0b1a 60                 	rts
  1458                          	
  1459                          						;test branches for disassembly purposes..
  1460  0b1b 70d7               	bvs amod14
  1461  0b1d 7010               	bvs is816
  1462  0b1f 7092               	bvs amod13
  1463  0b21 703d               	bvs listamod
  1464  0b23 6260ff             	per amod12
  1465  0b26 620600             	per is816
  1466  0b29 6227ff             	per amod10
  1467  0b2c 623100             	per listamod
  1468                          	
  1469                          	!zone is816
  1470                          is816
  1471  0b2f 48                 	pha
  1472  0b30 291f               	and #$1f
  1473  0b32 c909               	cmp #$09				;09, 29, 49, etc?
  1474  0b34 d006               	bne .testx
  1475  0b36 242d               	bit alarge				;16 bit?
  1476  0b38 3020               	bmi .is16
  1477  0b3a 1018               	bpl .is8
  1478                          .testx
  1479  0b3c 68                 	pla
  1480  0b3d 48                 	pha
  1481  0b3e c9a0               	cmp #$a0
  1482  0b40 f00e               	beq .isx
  1483  0b42 c9a2               	cmp #$a2
  1484  0b44 f00a               	beq .isx
  1485  0b46 c9c0               	cmp #$c0
  1486  0b48 f006               	beq .isx
  1487  0b4a c9e0               	cmp #$e0
  1488  0b4c f002               	beq .isx
  1489  0b4e 68                 	pla						;made it here, not an accumulator or index instruction
  1490  0b4f 60                 	rts
  1491                          .isx
  1492  0b50 242e               	bit xlarge
  1493  0b52 3006               	bmi .is16				;or else fall thru
  1494                          .is8
  1495  0b54 a902               	lda #$2
  1496  0b56 852f               	sta scratch1
  1497  0b58 68                 	pla
  1498  0b59 60                 	rts
  1499                          .is16
  1500  0b5a a903               	lda #$3
  1501  0b5c 852f               	sta scratch1
  1502  0b5e 68                 	pla
  1503  0b5f 60                 	rts
  1504                          	
  1505                          listamod
  1506  0b60 b607               	!16 amod0			;$xx
  1507  0b62 c907               	!16 amod1			;($xx,X)
  1508  0b64 0408               	!16 amod2			;x,S
  1509  0b66 2108               	!16 amod3			;[$xx]
  1510  0b68 4708               	!16 amod4			;implied
  1511  0b6a 4808               	!16 amod5			;#$xx (or #$yyxx)
  1512  0b6c 7308               	!16 amod6			;$yyxx
  1513  0b6e 8b08               	!16 amod7			;$zzyyxx
  1514  0b70 b908               	!16 amod8			;rel8
  1515  0b72 e608               	!16 amod9			;($xx),Y
  1516  0b74 2109               	!16 amoda			;($xx)
  1517  0b76 4809               	!16 amodb			;(xx,S),Y
  1518  0b78 9709               	!16 amodc			;$xx,X
  1519  0b7a be09               	!16 amodd			;[$xx],Y
  1520  0b7c f909               	!16 amode			;$yyxx,X
  1521  0b7e 260a               	!16 amodf			;$yyxx,Y
  1522  0b80 530a               	!16 amod10			;$zzyyxx,X
  1523  0b82 a908               	!16 amod11			;rel16
  1524  0b84 860a               	!16 amod12			;($yyxx)
  1525  0b86 b30a               	!16 amod13			;($yyxx,X)
  1526  0b88 f40a               	!16 amod14			;$xx,Y
  1527  0b8a a80e               	!16 amod15			;[$yyxx]
  1528  0b8c c50e               	!16 amod16			;$ss,$dd (MVN/MVP: source bank, destination bank)
  1529                          	
  1530                          mnemlenmode
  1531  0b8e 40                 	!byte %01000000		;00 brk 2/$xx
  1532  0b8f 41                 	!byte %01000001		;01 ora 2/($xx,x)
  1533  0b90 40                 	!byte %01000000		;02 cop 2/$xx
  1534  0b91 42                 	!byte %01000010		;03 ora 2/x,s
  1535  0b92 40                 	!byte %01000000		;04 tsb 2/$xx
  1536  0b93 40                 	!byte %01000000		;05 ora 2/$xx
  1537  0b94 40                 	!byte %01000000		;06 asl 2/$xx
  1538  0b95 43                 	!byte %01000011		;07 ora 2/[$xx]
  1539  0b96 24                 	!byte %00100100		;08 php 1
  1540  0b97 45                 	!byte %01000101		;09 ora 2/#imm
  1541  0b98 24                 	!byte %00100100		;0a asl 1
  1542  0b99 24                 	!byte %00100100		;0b phd 1
  1543  0b9a 66                 	!byte %01100110		;0c tsb 3/$yyxx
  1544  0b9b 66                 	!byte %01100110		;0d ora 3/$yyxx
  1545  0b9c 66                 	!byte %01100110		;0e asl 3/$yyxx
  1546  0b9d 87                 	!byte %10000111		;0f ora 4/$zzyyxx
  1547  0b9e 48                 	!byte %01001000		;10 bpl 2/rel8
  1548  0b9f 49                 	!byte %01001001		;11 ora 2/($xx),Y
  1549  0ba0 4a                 	!byte %01001010		;12 ora 2/($xx)
  1550  0ba1 4b                 	!byte %01001011		;13 ora 2/(x,s),Y
  1551  0ba2 40                 	!byte %01000000		;14 trb 2/$xx
  1552  0ba3 4c                 	!byte %01001100		;15 ora 2/$xx,X
  1553  0ba4 4c                 	!byte %01001100		;16 asl 2/$xx,X
  1554  0ba5 4d                 	!byte %01001101		;17 ora 2/[$xx],Y
  1555  0ba6 24                 	!byte %00100100		;18 clc 1
  1556  0ba7 6f                 	!byte %01101111		;19 ora 3/$yyxx,Y
  1557  0ba8 24                 	!byte %00100100		;1a inc 1
  1558  0ba9 24                 	!byte %00100100		;1b tcs 1
  1559  0baa 66                 	!byte %01100110		;1c trb 3/$yyxx
  1560  0bab 6e                 	!byte %01101110		;1d ora 3/$yyxx,X
  1561  0bac 6e                 	!byte %01101110		;1e asl 3/$yyxx,X
  1562  0bad 90                 	!byte %10010000		;1f ora 4/$zzyyxx,X
  1563  0bae 66                 	!byte %01100110		;20 jsr 3/$yyxx
  1564  0baf 41                 	!byte %01000001		;21 and 2/($xx,x)
  1565  0bb0 87                 	!byte %10000111		;22 jsl 4/$zzyyxx
  1566  0bb1 42                 	!byte %01000010		;23 and 2/x,s
  1567  0bb2 40                 	!byte %01000000		;24 bit 2/$xx
  1568  0bb3 40                 	!byte %01000000		;25 and 2/$xx
  1569  0bb4 40                 	!byte %01000000		;26 rol 2/$xx
  1570  0bb5 43                 	!byte %01000011		;27 and 2/[$xx]
  1571  0bb6 24                 	!byte %00100100		;28 plp 1
  1572  0bb7 45                 	!byte %01000101		;29 and 2/#imm
  1573  0bb8 24                 	!byte %00100100		;2a rol 1
  1574  0bb9 24                 	!byte %00100100		;2b pld 1
  1575  0bba 66                 	!byte %01100110		;2c bit 3/$yyxx
  1576  0bbb 66                 	!byte %01100110		;2d and 3/$yyxx
  1577  0bbc 66                 	!byte %01100110		;2e rol 3/$yyxx
  1578  0bbd 87                 	!byte %10000111		;2f and 4/$zzyyxx
  1579  0bbe 48                 	!byte %01001000		;30 bmi 2/rel8
  1580  0bbf 49                 	!byte %01001001		;31 and 2/($xx),Y
  1581  0bc0 4a                 	!byte %01001010		;32 and 2/($xx)
  1582  0bc1 4b                 	!byte %01001011		;33 and 2/(x,s),Y
  1583  0bc2 4c                 	!byte %01001100		;34 bit 2/$xx,X
  1584  0bc3 4c                 	!byte %01001100		;35 and 2/$xx,X
  1585  0bc4 4c                 	!byte %01001100		;36 rol 2/$xx,X
  1586  0bc5 4d                 	!byte %01001101		;37 and 2/[$xx],Y
  1587  0bc6 24                 	!byte %00100100		;38 sec 1
  1588  0bc7 6f                 	!byte %01101111		;39 and 3/$yyxx,Y
  1589  0bc8 24                 	!byte %00100100		;3a dec 1
  1590  0bc9 24                 	!byte %00100100		;3b tsc 1
  1591  0bca 6e                 	!byte %01101110		;3c bit 3/$yyxx,X
  1592  0bcb 6e                 	!byte %01101110		;3d and 3/$yyxx,X
  1593  0bcc 6e                 	!byte %01101110		;3e rol 3/$yyxx,X
  1594  0bcd 90                 	!byte %10010000		;3f and 4/$zzyyxx,X
  1595  0bce 24                 	!byte %00100100		;40 rti 1
  1596  0bcf 41                 	!byte %01000001		;41 eor 2/($xx,x)
  1597  0bd0 40                 	!byte %01000000		;42 wdm 2/$00
  1598  0bd1 42                 	!byte %01000010		;43 eor 2/x,s
  1599  0bd2 76                 	!byte %01110110		;44 mvp 3/$ss,$dd
  1600  0bd3 40                 	!byte %01000000		;45 eor 2/$xx
  1601  0bd4 40                 	!byte %01000000		;46 lsr 2/$xx
  1602  0bd5 43                 	!byte %01000011		;47 eor 2/[$xx]
  1603  0bd6 24                 	!byte %00100100		;48 pha 1
  1604  0bd7 45                 	!byte %01000101		;49 eor 2/#imm
  1605  0bd8 24                 	!byte %00100100		;4a lsr 1
  1606  0bd9 24                 	!byte %00100100		;4b phk 1
  1607  0bda 66                 	!byte %01100110		;4c jmp 3/$yyxx
  1608  0bdb 66                 	!byte %01100110		;4d eor 3/$yyxx
  1609  0bdc 66                 	!byte %01100110		;4e lsr 3/$yyxx
  1610  0bdd 87                 	!byte %10000111		;4f eor 4/$zzyyxx
  1611  0bde 48                 	!byte %01001000		;50 bvc 2/rel8
  1612  0bdf 49                 	!byte %01001001		;51 eor 2/($xx),Y
  1613  0be0 4a                 	!byte %01001010		;52 eor 2/($xx)
  1614  0be1 4b                 	!byte %01001011		;53 eor 2/(x,s),Y
  1615  0be2 76                 	!byte %01110110		;54 mvn 3/$ss,$dd
  1616  0be3 4c                 	!byte %01001100		;55 eor 2/$xx,X
  1617  0be4 4c                 	!byte %01001100		;56 lsr 2/$xx,X
  1618  0be5 4d                 	!byte %01001101		;57 eor 2/[$xx],Y
  1619  0be6 24                 	!byte %00100100		;58 cli 1
  1620  0be7 6f                 	!byte %01101111		;59 eor 3/$yyxx,Y
  1621  0be8 24                 	!byte %00100100		;5a phy 1
  1622  0be9 24                 	!byte %00100100		;5b tcd 1
  1623  0bea 87                 	!byte %10000111		;5c jml 4/$zzyyxx
  1624  0beb 6e                 	!byte %01101110		;5d eor 3/$yyxx,X
  1625  0bec 6e                 	!byte %01101110		;5e lsr 3/$yyxx,X
  1626  0bed 90                 	!byte %10010000		;5f eor 4/$zzyyxx,X
  1627  0bee 24                 	!byte %00100100		;60 rts
  1628  0bef 41                 	!byte %01000001		;61 adc 2/($xx,x)
  1629  0bf0 71                 	!byte %01110001		;62 per 3/rel16
  1630  0bf1 42                 	!byte %01000010		;63 adc 2/x,s
  1631  0bf2 40                 	!byte %01000000		;64 stz 2/$xx
  1632  0bf3 40                 	!byte %01000000		;65 adc 2/$xx
  1633  0bf4 40                 	!byte %01000000		;66 ror 2/$xx
  1634  0bf5 43                 	!byte %01000011		;67 adc 2/[$xx]
  1635  0bf6 24                 	!byte %00100100		;68 pla 1
  1636  0bf7 45                 	!byte %01000101		;69 adc 2/#imm
  1637  0bf8 24                 	!byte %00100100		;6a ror 1
  1638  0bf9 24                 	!byte %00100100		;6b rtl 1
  1639  0bfa 72                 	!byte %01110010		;6c jmp 3/($yyxx)
  1640  0bfb 66                 	!byte %01100110		;6d adc 3/$yyxx
  1641  0bfc 66                 	!byte %01100110		;6e ror 3/$yyxx
  1642  0bfd 87                 	!byte %10000111		;6f adc 4/$zzyyxx
  1643  0bfe 48                 	!byte %01001000		;70 bvs 2/rel8
  1644  0bff 49                 	!byte %01001001		;71 adc 2/($xx),Y
  1645  0c00 4a                 	!byte %01001010		;72 adc 2/($xx)
  1646  0c01 4b                 	!byte %01001011		;73 adc 2/(x,s),Y
  1647  0c02 4c                 	!byte %01001100		;74 stz 2/$xx,X
  1648  0c03 4c                 	!byte %01001100		;75 adc 2/$xx,X
  1649  0c04 4c                 	!byte %01001100		;76 ror 2/$xx,X
  1650  0c05 4d                 	!byte %01001101		;77 adc 2/[$xx],Y
  1651  0c06 24                 	!byte %00100100		;78 sei 1
  1652  0c07 6f                 	!byte %01101111		;79 adc 3/$yyxx,Y
  1653  0c08 24                 	!byte %00100100		;7a ply 1
  1654  0c09 24                 	!byte %00100100		;7b tdc 1
  1655  0c0a 73                 	!byte %01110011		;7c jmp 3/($yyxx,X)
  1656  0c0b 6e                 	!byte %01101110		;7d adc 3/$yyxx,X
  1657  0c0c 6e                 	!byte %01101110		;7e lsr 3/$yyxx,X
  1658  0c0d 90                 	!byte %10010000		;7f adc 4/$zzyyxx,X
  1659  0c0e 48                 	!byte %01001000		;80 bra 2/rel8
  1660  0c0f 41                 	!byte %01000001		;81 sta 2/($xx,x)
  1661  0c10 71                 	!byte %01110001		;82 brl 3/rel16
  1662  0c11 42                 	!byte %01000010		;83 sta 2/x,s
  1663  0c12 40                 	!byte %01000000		;84 sty 2/$xx
  1664  0c13 40                 	!byte %01000000		;85 sta 2/$xx
  1665  0c14 40                 	!byte %01000000		;86 stx 2/$xx
  1666  0c15 43                 	!byte %01000011		;87 sta 2/[$xx]
  1667  0c16 24                 	!byte %00100100		;88 dey 1
  1668  0c17 45                 	!byte %01000101		;89 bit 2/#imm
  1669  0c18 24                 	!byte %00100100		;8a txa 1
  1670  0c19 24                 	!byte %00100100		;8b phb 1
  1671  0c1a 66                 	!byte %01100110		;8c sty 3/$yyxx
  1672  0c1b 66                 	!byte %01100110		;8d sta 3/$yyxx
  1673  0c1c 66                 	!byte %01100110		;8e stx 3/$yyxx
  1674  0c1d 87                 	!byte %10000111		;8f sta 4/$zzyyxx
  1675  0c1e 48                 	!byte %01001000		;90 bcc 2/rel8
  1676  0c1f 49                 	!byte %01001001		;91 sta 2/($xx),Y
  1677  0c20 4a                 	!byte %01001010		;92 sta 2/($xx)
  1678  0c21 4b                 	!byte %01001011		;93 sta 2/(x,s),Y
  1679  0c22 4c                 	!byte %01001100		;94 sty 2/$xx,X
  1680  0c23 4c                 	!byte %01001100		;95 sta 2/$xx,X
  1681  0c24 54                 	!byte %01010100		;96 stx 2/$xx,Y
  1682  0c25 4d                 	!byte %01001101		;97 sta 2/[$xx],Y
  1683  0c26 24                 	!byte %00100100		;98 txa 1
  1684  0c27 6f                 	!byte %01101111		;99 sta 3/$yyxx,Y
  1685  0c28 24                 	!byte %00100100		;9a txs 1
  1686  0c29 24                 	!byte %00100100		;9b txy 1
  1687  0c2a 66                 	!byte %01100110		;9c stz 3/$yyxx
  1688  0c2b 6e                 	!byte %01101110		;9d sta 3/$yyxx,X
  1689  0c2c 6e                 	!byte %01101110		;9e stz 3/$yyxx,X
  1690  0c2d 90                 	!byte %10010000		;9f sta 4/$zzyyxx,X
  1691  0c2e 45                 	!byte %01000101		;a0 ldy 2/#imm
  1692  0c2f 41                 	!byte %01000001		;a1 lda 2/($xx,x)
  1693  0c30 45                 	!byte %01000101		;a2 ldx 2/#imm
  1694  0c31 42                 	!byte %01000010		;a3 lda 2/x,s
  1695  0c32 40                 	!byte %01000000		;a4 ldy 2/$xx
  1696  0c33 40                 	!byte %01000000		;a5 sta 2/$xx
  1697  0c34 40                 	!byte %01000000		;a6 ldx 2/$xx
  1698  0c35 43                 	!byte %01000011		;a7 lda 2/[$xx]
  1699  0c36 24                 	!byte %00100100		;a8 tay 1
  1700  0c37 45                 	!byte %01000101		;a9 lda 2/#imm
  1701  0c38 24                 	!byte %00100100		;aa tax 1
  1702  0c39 24                 	!byte %00100100		;ab plb 1
  1703  0c3a 66                 	!byte %01100110		;ac ldy 3/$yyxx
  1704  0c3b 66                 	!byte %01100110		;ad lda 3/$yyxx
  1705  0c3c 66                 	!byte %01100110		;ae ldx 3/$yyxx
  1706  0c3d 87                 	!byte %10000111		;af lda 4/$zzyyxx
  1707  0c3e 48                 	!byte %01001000		;b0 bcs 2/rel8
  1708  0c3f 49                 	!byte %01001001		;b1 lda 2/($xx),Y
  1709  0c40 4a                 	!byte %01001010		;b2 lda 2/($xx)
  1710  0c41 4b                 	!byte %01001011		;b3 lda 2/(x,s),Y
  1711  0c42 4c                 	!byte %01001100		;b4 ldy 2/$xx,X
  1712  0c43 4c                 	!byte %01001100		;b5 lda 2/$xx,X
  1713  0c44 54                 	!byte %01010100		;b6 ldx 2/$xx,Y
  1714  0c45 4d                 	!byte %01001101		;b7 lda 2/[$xx],Y
  1715  0c46 24                 	!byte %00100100		;b8 clv 1
  1716  0c47 6f                 	!byte %01101111		;b9 lda 3/$yyxx,Y
  1717  0c48 24                 	!byte %00100100		;ba tsx 1
  1718  0c49 24                 	!byte %00100100		;bb tyx 1
  1719  0c4a 6e                 	!byte %01101110		;bc ldy 3/$yyxx,X
  1720  0c4b 6e                 	!byte %01101110		;bd lda 3/$yyxx,X
  1721  0c4c 6f                 	!byte %01101111		;be ldx 3/$yyxx,Y
  1722  0c4d 90                 	!byte %10010000		;bf lda 4/$zzyyxx,X
  1723  0c4e 45                 	!byte %01000101		;c0 cpy 2/#imm
  1724  0c4f 41                 	!byte %01000001		;c1 cmp 2/($xx,x)
  1725  0c50 45                 	!byte %01000101		;c2 rep 2/#imm
  1726  0c51 42                 	!byte %01000010		;c3 cmp 2/x,s
  1727  0c52 40                 	!byte %01000000		;c4 cpx 2/$xx
  1728  0c53 40                 	!byte %01000000		;c5 cmp 2/$xx
  1729  0c54 40                 	!byte %01000000		;c6 dec 2/$xx
  1730  0c55 43                 	!byte %01000011		;c7 cmp 2/[$xx]
  1731  0c56 24                 	!byte %00100100		;c8 iny 1
  1732  0c57 45                 	!byte %01000101		;c9 cmp 2/#imm
  1733  0c58 24                 	!byte %00100100		;ca dex 1
  1734  0c59 24                 	!byte %00100100		;cb wai 1
  1735  0c5a 66                 	!byte %01100110		;cc cpy 3/$yyxx
  1736  0c5b 66                 	!byte %01100110		;cd cmp 3/$yyxx
  1737  0c5c 66                 	!byte %01100110		;ce dec 3/$yyxx
  1738  0c5d 87                 	!byte %10000111		;cf cmp 4/$zzyyxx
  1739  0c5e 48                 	!byte %01001000		;d0 bne 2/rel8
  1740  0c5f 49                 	!byte %01001001		;d1 cmp 2/($xx),Y
  1741  0c60 4a                 	!byte %01001010		;d2 cmp 2/($xx)
  1742  0c61 4b                 	!byte %01001011		;d3 cmp 2/(x,s),Y
  1743  0c62 4a                 	!byte %01001010		;d4 pei 2/($xx)
  1744  0c63 4c                 	!byte %01001100		;d5 cmp 2/$xx,X
  1745  0c64 4c                 	!byte %01001100		;d6 dec 2/$xx,X
  1746  0c65 4d                 	!byte %01001101		;d7 cmp 2/[$xx],Y
  1747  0c66 24                 	!byte %00100100		;d8 cld 1
  1748  0c67 6f                 	!byte %01101111		;d9 cmp 3/$yyxx,Y
  1749  0c68 24                 	!byte %00100100		;da phx 1
  1750  0c69 24                 	!byte %00100100		;db stp 1
  1751  0c6a 75                 	!byte %01110101		;dc jml 3/[$yyxx]
  1752  0c6b 6e                 	!byte %01101110		;dd cmp 3/$yyxx,X
  1753  0c6c 6e                 	!byte %01101110		;de dec 3/$yyxx,X
  1754  0c6d 90                 	!byte %10010000		;df cmp 4/$zzyyxx,X
  1755  0c6e 45                 	!byte %01000101		;e0 cpx 2/#imm
  1756  0c6f 41                 	!byte %01000001		;e1 sbc 2/($xx,x)
  1757  0c70 45                 	!byte %01000101		;e2 sep 2/#imm
  1758  0c71 42                 	!byte %01000010		;e3 sbc 2/x,s
  1759  0c72 40                 	!byte %01000000		;e4 cpx 2/$xx
  1760  0c73 40                 	!byte %01000000		;e5 sbc 2/$xx
  1761  0c74 40                 	!byte %01000000		;e6 inc 2/$xx
  1762  0c75 43                 	!byte %01000011		;e7 sbc 2/[$xx]
  1763  0c76 24                 	!byte %00100100		;e8 inx 1
  1764  0c77 45                 	!byte %01000101		;e9 sbc 2/#imm
  1765  0c78 24                 	!byte %00100100		;ea nop 1
  1766  0c79 24                 	!byte %00100100		;eb xba 1
  1767  0c7a 66                 	!byte %01100110		;ec cpx 3/$yyxx
  1768  0c7b 66                 	!byte %01100110		;ed sbc 3/$yyxx
  1769  0c7c 66                 	!byte %01100110		;ee inc 3/$yyxx
  1770  0c7d 87                 	!byte %10000111		;ef sbc 4/$zzyyxx
  1771  0c7e 48                 	!byte %01001000		;f0 beq 2/rel8
  1772  0c7f 49                 	!byte %01001001		;f1 sbc 2/($xx),Y
  1773  0c80 4a                 	!byte %01001010		;f2 sbc 2/($xx)
  1774  0c81 4b                 	!byte %01001011		;f3 sbc 2/(x,s),Y
  1775  0c82 66                 	!byte %01100110		;f4 pea 3/$yyxx
  1776  0c83 4c                 	!byte %01001100		;f5 sbc 2/$xx,X
  1777  0c84 4c                 	!byte %01001100		;f6 inc 2/$xx,X
  1778  0c85 4d                 	!byte %01001101		;f7 sbc 2/[$xx],Y
  1779  0c86 24                 	!byte %00100100		;f8 sed 1
  1780  0c87 6f                 	!byte %01101111		;f9 sbc 3/$yyxx,Y
  1781  0c88 24                 	!byte %00100100		;fa plx 1
  1782  0c89 24                 	!byte %00100100		;fb xce 1
  1783  0c8a 73                 	!byte %01110011		;fc jsr 3/($yyxx)
  1784  0c8b 6e                 	!byte %01101110		;fd sbc 3/$yyxx,X
  1785  0c8c 6e                 	!byte %01101110		;fe inc 3/$yyxx,X
  1786  0c8d 90                 	!byte %10010000		;ff sbc 4/$zzyyxx,X
  1787                          mnemlist
  1788  0c8e 00                 	!byte $00			;00 brk
  1789  0c8f 02                 	!byte $02			;01 ora
  1790  0c90 01                 	!byte $01			;02 cop
  1791  0c91 02                 	!byte $02			;03 ora
  1792  0c92 03                 	!byte $03			;04 tsb
  1793  0c93 02                 	!byte $02			;05 ora
  1794  0c94 04                 	!byte $04			;06 asl
  1795  0c95 02                 	!byte $02			;07 ora
  1796  0c96 05                 	!byte $05			;08 php
  1797  0c97 02                 	!byte $02			;09 ora
  1798  0c98 04                 	!byte $04			;0a asl
  1799  0c99 06                 	!byte $06			;0b phd
  1800  0c9a 03                 	!byte $03			;0c tsb
  1801  0c9b 02                 	!byte $02			;0d ora
  1802  0c9c 04                 	!byte $04			;0e asl
  1803  0c9d 02                 	!byte $02			;0f ora
  1804  0c9e 07                 	!byte $07			;10 bpl
  1805  0c9f 02                 	!byte $02			;11 ora
  1806  0ca0 02                 	!byte $02			;12 ora
  1807  0ca1 02                 	!byte $02			;13 ora
  1808  0ca2 08                 	!byte $08			;14 trb
  1809  0ca3 02                 	!byte $02			;15 ora
  1810  0ca4 04                 	!byte $04			;16 asl
  1811  0ca5 02                 	!byte $02			;17 ora
  1812  0ca6 09                 	!byte $09			;18 clc
  1813  0ca7 02                 	!byte $02			;19 ora
  1814  0ca8 0a                 	!byte $0a			;1a inc
  1815  0ca9 0b                 	!byte $0b			;1b tcs
  1816  0caa 08                 	!byte $08			;1c trb
  1817  0cab 02                 	!byte $02			;1d ora
  1818  0cac 04                 	!byte $04			;1e asl
  1819  0cad 02                 	!byte $02			;1f ora
  1820  0cae 0d                 	!byte $0d			;20 jsr
  1821  0caf 0c                 	!byte $0c			;21 and
  1822  0cb0 0e                 	!byte $0e			;22 jsl
  1823  0cb1 0c                 	!byte $0c			;23 and
  1824  0cb2 10                 	!byte $10			;24 bit
  1825  0cb3 0c                 	!byte $0c			;25 and
  1826  0cb4 11                 	!byte $11			;26 rol
  1827  0cb5 0c                 	!byte $0c			;27 and
  1828  0cb6 12                 	!byte $12			;28 plp
  1829  0cb7 0c                 	!byte $0c			;29 and
  1830  0cb8 11                 	!byte $11			;2a rol
  1831  0cb9 13                 	!byte $13			;2b pld
  1832  0cba 10                 	!byte $10			;2c bit
  1833  0cbb 0c                 	!byte $0c			;2d and
  1834  0cbc 11                 	!byte $11			;2e rol
  1835  0cbd 0c                 	!byte $0c			;2f and
  1836  0cbe 14                 	!byte $14			;30 bmi
  1837  0cbf 0c                 	!byte $0c			;31 and
  1838  0cc0 0c                 	!byte $0c			;32 and
  1839  0cc1 0c                 	!byte $0c			;33 and
  1840  0cc2 10                 	!byte $10			;34 bit
  1841  0cc3 0c                 	!byte $0c			;35 and
  1842  0cc4 11                 	!byte $11			;36 rol
  1843  0cc5 0c                 	!byte $0c			;37 and
  1844  0cc6 15                 	!byte $15			;38 sec
  1845  0cc7 0c                 	!byte $0c			;39 and
  1846  0cc8 0f                 	!byte $0f			;3a dec
  1847  0cc9 16                 	!byte $16			;3b tsc
  1848  0cca 10                 	!byte $10			;3c bit
  1849  0ccb 0c                 	!byte $0c			;3d and
  1850  0ccc 11                 	!byte $11			;3e rol
  1851  0ccd 0c                 	!byte $0c			;3f and
  1852  0cce 17                 	!byte $17			;40 rti
  1853  0ccf 18                 	!byte $18			;41 eor
  1854  0cd0 19                 	!byte $19			;42 wdm
  1855  0cd1 18                 	!byte $18			;43 eor
  1856  0cd2 5c                 	!byte $5c			;44 mvp
  1857  0cd3 18                 	!byte $18			;45 eor
  1858  0cd4 1a                 	!byte $1a			;46 lsr
  1859  0cd5 18                 	!byte $18			;47 eor
  1860  0cd6 1b                 	!byte $1b			;48 pha
  1861  0cd7 18                 	!byte $18			;49 eor
  1862  0cd8 1a                 	!byte $1a			;4a lsr
  1863  0cd9 1c                 	!byte $1c			;4b phk
  1864  0cda 1d                 	!byte $1d			;4c jmp
  1865  0cdb 18                 	!byte $18			;4d eor
  1866  0cdc 1a                 	!byte $1a			;4e lsr
  1867  0cdd 18                 	!byte $18			;4f eor
  1868  0cde 1e                 	!byte $1e			;50 bvc
  1869  0cdf 18                 	!byte $18			;51 eor
  1870  0ce0 18                 	!byte $18			;52 eor
  1871  0ce1 18                 	!byte $18			;53 eor
  1872  0ce2 5d                 	!byte $5d			;54 mvn
  1873  0ce3 18                 	!byte $18			;55 eor
  1874  0ce4 1a                 	!byte $1a			;56 lsr
  1875  0ce5 18                 	!byte $18			;57 eor
  1876  0ce6 1f                 	!byte $1f			;58 cli
  1877  0ce7 18                 	!byte $18			;59 eor
  1878  0ce8 20                 	!byte $20			;5a phy
  1879  0ce9 21                 	!byte $21			;5b tcd
  1880  0cea 22                 	!byte $22			;5c jml
  1881  0ceb 18                 	!byte $18			;5d eor
  1882  0cec 1a                 	!byte $1a			;5e lsr
  1883  0ced 18                 	!byte $18			;5f eor
  1884  0cee 23                 	!byte $23			;60 rts
  1885  0cef 24                 	!byte $24			;61 adc
  1886  0cf0 25                 	!byte $25			;62 per
  1887  0cf1 24                 	!byte $24			;63 adc
  1888  0cf2 26                 	!byte $26			;64 stz
  1889  0cf3 24                 	!byte $24			;65 adc
  1890  0cf4 27                 	!byte $27			;66 ror
  1891  0cf5 24                 	!byte $24			;67 adc
  1892  0cf6 28                 	!byte $28			;68 pla
  1893  0cf7 24                 	!byte $24			;69 adc
  1894  0cf8 27                 	!byte $27			;6a ror
  1895  0cf9 29                 	!byte $29			;6b rtl
  1896  0cfa 1d                 	!byte $1d			;6c jmp
  1897  0cfb 24                 	!byte $24			;6d adc
  1898  0cfc 27                 	!byte $27			;6e ror
  1899  0cfd 24                 	!byte $24			;6f adc
  1900  0cfe 2a                 	!byte $2a			;70 bvs
  1901  0cff 24                 	!byte $24			;71 adc
  1902  0d00 24                 	!byte $24			;72 adc
  1903  0d01 24                 	!byte $24			;73 adc
  1904  0d02 26                 	!byte $26			;74 stz
  1905  0d03 24                 	!byte $24			;75 adc
  1906  0d04 27                 	!byte $27			;76 ror
  1907  0d05 24                 	!byte $24			;77 adc
  1908  0d06 2b                 	!byte $2b			;78 sei
  1909  0d07 24                 	!byte $24			;79 adc
  1910  0d08 2c                 	!byte $2c			;7a ply
  1911  0d09 2d                 	!byte $2d			;7b tdc
  1912  0d0a 1d                 	!byte $1d			;7c jmp
  1913  0d0b 24                 	!byte $24			;7d adc
  1914  0d0c 27                 	!byte $27			;7e ror
  1915  0d0d 24                 	!byte $24			;7f adc
  1916  0d0e 2e                 	!byte $2e			;80 bra
  1917  0d0f 2f                 	!byte $2f			;81 sta
  1918  0d10 30                 	!byte $30			;82 brl
  1919  0d11 2f                 	!byte $2f			;83 sta
  1920  0d12 31                 	!byte $31			;84 sty
  1921  0d13 2f                 	!byte $2f			;85 sta
  1922  0d14 32                 	!byte $32			;86 stx
  1923  0d15 2f                 	!byte $2f			;87 sta
  1924  0d16 33                 	!byte $33			;88 dey
  1925  0d17 10                 	!byte $10			;89 bit
  1926  0d18 34                 	!byte $34			;8a txa
  1927  0d19 35                 	!byte $35			;8b phb
  1928  0d1a 31                 	!byte $31			;8c sty
  1929  0d1b 2f                 	!byte $2f			;8d sta
  1930  0d1c 32                 	!byte $32			;8e stx
  1931  0d1d 2f                 	!byte $2f			;8f sta
  1932  0d1e 36                 	!byte $36			;90 bcc
  1933  0d1f 2f                 	!byte $2f			;91 sta
  1934  0d20 2f                 	!byte $2f			;92 sta
  1935  0d21 2f                 	!byte $2f			;93 sta
  1936  0d22 31                 	!byte $31			;94 sty
  1937  0d23 2f                 	!byte $2f			;95 sta
  1938  0d24 32                 	!byte $32			;96 stx
  1939  0d25 2f                 	!byte $2f			;97 sta
  1940  0d26 37                 	!byte $37			;98 tya
  1941  0d27 2f                 	!byte $2f			;99 sta
  1942  0d28 38                 	!byte $38			;9a txs
  1943  0d29 39                 	!byte $39			;9b txy
  1944  0d2a 26                 	!byte $26			;9c stz
  1945  0d2b 2f                 	!byte $2f			;9d sta
  1946  0d2c 26                 	!byte $26			;9e stz
  1947  0d2d 2f                 	!byte $2f			;9f sta
  1948  0d2e 3c                 	!byte $3c			;a0 ldy
  1949  0d2f 3a                 	!byte $3a			;a1 lda
  1950  0d30 3b                 	!byte $3b			;a2 ldx
  1951  0d31 3a                 	!byte $3a			;a3 lda
  1952  0d32 3c                 	!byte $3c			;a4 ldy
  1953  0d33 3a                 	!byte $3a			;a5 lda
  1954  0d34 3b                 	!byte $3b			;a6 ldx
  1955  0d35 3a                 	!byte $3a			;a7 lda
  1956  0d36 3d                 	!byte $3d			;a8 tay
  1957  0d37 3a                 	!byte $3a			;a9 lda
  1958  0d38 3e                 	!byte $3e			;aa tax
  1959  0d39 3f                 	!byte $3f			;ab plb
  1960  0d3a 3c                 	!byte $3c			;ac ldy
  1961  0d3b 3a                 	!byte $3a			;ad lda
  1962  0d3c 3b                 	!byte $3b			;ae ldx
  1963  0d3d 3a                 	!byte $3a			;af lda
  1964  0d3e 40                 	!byte $40			;b0 bcs
  1965  0d3f 3a                 	!byte $3a			;b1 lda
  1966  0d40 3a                 	!byte $3a			;b2 lda
  1967  0d41 3a                 	!byte $3a			;b3 lda
  1968  0d42 3c                 	!byte $3c			;b4 ldy
  1969  0d43 3a                 	!byte $3a			;b5 lda
  1970  0d44 3b                 	!byte $3b			;b6 ldx
  1971  0d45 3a                 	!byte $3a			;b7 lda
  1972  0d46 41                 	!byte $41			;b8 clv
  1973  0d47 3a                 	!byte $3a			;b9 lda
  1974  0d48 42                 	!byte $42			;ba tsx
  1975  0d49 43                 	!byte $43			;bb tyx
  1976  0d4a 3c                 	!byte $3c			;bc ldy
  1977  0d4b 3a                 	!byte $3a			;bd lda
  1978  0d4c 3b                 	!byte $3b			;be ldx
  1979  0d4d 3a                 	!byte $3a			;bf lda
  1980  0d4e 46                 	!byte $46			;c0 cpy
  1981  0d4f 44                 	!byte $44			;c1 cmp
  1982  0d50 47                 	!byte $47			;c2 rep
  1983  0d51 44                 	!byte $44			;c3 cmp
  1984  0d52 46                 	!byte $46			;c4 cpy
  1985  0d53 44                 	!byte $44			;c5 cmp
  1986  0d54 48                 	!byte $48			;c6 dec
  1987  0d55 44                 	!byte $44			;c7 cmp
  1988  0d56 49                 	!byte $49			;c8 iny
  1989  0d57 44                 	!byte $44			;c9 cmp
  1990  0d58 4a                 	!byte $4a			;ca dex
  1991  0d59 4b                 	!byte $4b			;cb wai
  1992  0d5a 46                 	!byte $46			;cc cpy
  1993  0d5b 44                 	!byte $44			;cd cmp
  1994  0d5c 48                 	!byte $48			;ce dec
  1995  0d5d 44                 	!byte $44			;cf cmp
  1996  0d5e 4c                 	!byte $4c			;d0 bne
  1997  0d5f 44                 	!byte $44			;d1 cmp
  1998  0d60 44                 	!byte $44			;d2 cmp
  1999  0d61 44                 	!byte $44			;d3 cmp
  2000  0d62 4d                 	!byte $4d			;d4 pei
  2001  0d63 44                 	!byte $44			;d5 cmp
  2002  0d64 48                 	!byte $48			;d6 dec
  2003  0d65 44                 	!byte $44			;d7 cmp
  2004  0d66 4e                 	!byte $4e			;d8 cld
  2005  0d67 44                 	!byte $44			;d9 cmp
  2006  0d68 4f                 	!byte $4f			;da phx
  2007  0d69 50                 	!byte $50			;db stp
  2008  0d6a 22                 	!byte $22			;dc jml
  2009  0d6b 44                 	!byte $44			;dd cmp
  2010  0d6c 48                 	!byte $48			;de dec
  2011  0d6d 44                 	!byte $44			;df cmp
  2012  0d6e 51                 	!byte $51			;e0 cpx
  2013  0d6f 45                 	!byte $45			;e1 sbc
  2014  0d70 52                 	!byte $52			;e2 sep
  2015  0d71 45                 	!byte $45			;e3 sbc
  2016  0d72 51                 	!byte $51			;e4 cpx
  2017  0d73 45                 	!byte $45			;e5 sbc
  2018  0d74 53                 	!byte $53			;e6 inc
  2019  0d75 45                 	!byte $45			;e7 sbc
  2020  0d76 54                 	!byte $54			;e8 inx
  2021  0d77 45                 	!byte $45			;e9 sbc
  2022  0d78 55                 	!byte $55			;ea nop
  2023  0d79 56                 	!byte $56			;eb xba
  2024  0d7a 51                 	!byte $51			;ec cpx
  2025  0d7b 45                 	!byte $45			;ed sbc
  2026  0d7c 53                 	!byte $53			;ee inc
  2027  0d7d 45                 	!byte $45			;ef sbc
  2028  0d7e 57                 	!byte $57			;f0 beq
  2029  0d7f 45                 	!byte $45			;f1 sbc
  2030  0d80 45                 	!byte $45			;f2 sbc
  2031  0d81 45                 	!byte $45			;f3 sbc
  2032  0d82 58                 	!byte $58			;f4 pea
  2033  0d83 45                 	!byte $45			;f5 sbc
  2034  0d84 53                 	!byte $53			;f6 inc
  2035  0d85 45                 	!byte $45			;f7 sbc
  2036  0d86 59                 	!byte $59			;f8 sed
  2037  0d87 45                 	!byte $45			;f9 sbc
  2038  0d88 5a                 	!byte $5a			;fa plx
  2039  0d89 5b                 	!byte $5b			;fb xce
  2040  0d8a 0d                 	!byte $0d			;fc jsr
  2041  0d8b 45                 	!byte $45			;fd sbc
  2042  0d8c 53                 	!byte $53			;fe inc
  2043  0d8d 45                 	!byte $45			;ff sbc
  2044                          mnems
  2045  0d8e 42524b             	!tx "BRK"			;0
  2046  0d91 434f50             	!tx "COP"			;1
  2047  0d94 4f5241             	!tx "ORA"			;2
  2048  0d97 545342             	!tx "TSB"			;3
  2049  0d9a 41534c             	!tx "ASL"			;4
  2050  0d9d 504850             	!tx "PHP"			;5
  2051  0da0 504844             	!tx "PHD"			;6
  2052  0da3 42504c             	!tx "BPL"			;7
  2053  0da6 545242             	!tx "TRB"			;8
  2054  0da9 434c43             	!tx "CLC"			;9
  2055  0dac 494e43             	!tx "INC"			;a
  2056  0daf 544353             	!tx "TCS"			;b
  2057  0db2 414e44             	!tx "AND"			;c
  2058  0db5 4a5352             	!tx "JSR"			;d
  2059  0db8 4a534c             	!tx "JSL"			;e
  2060  0dbb 444543             	!tx "DEC"			;f
  2061  0dbe 424954             	!tx "BIT"			;10
  2062  0dc1 524f4c             	!tx "ROL"			;11
  2063  0dc4 504c50             	!tx "PLP"			;12
  2064  0dc7 504c44             	!tx "PLD"			;13
  2065  0dca 424d49             	!tx "BMI"			;14
  2066  0dcd 534543             	!tx "SEC"			;15
  2067  0dd0 545343             	!tx "TSC"			;16
  2068  0dd3 525449             	!tx "RTI"			;17
  2069  0dd6 454f52             	!tx "EOR"			;18
  2070  0dd9 57444d             	!tx "WDM"			;19
  2071  0ddc 4c5352             	!tx "LSR"			;1a
  2072  0ddf 504841             	!tx "PHA"			;1b
  2073  0de2 50484b             	!tx "PHK"			;1c
  2074  0de5 4a4d50             	!tx "JMP"			;1d
  2075  0de8 425643             	!tx "BVC"			;1e
  2076  0deb 434c49             	!tx "CLI"			;1f
  2077  0dee 504859             	!tx "PHY"			;20
  2078  0df1 544344             	!tx "TCD"			;21
  2079  0df4 4a4d4c             	!tx "JML"			;22
  2080  0df7 525453             	!tx "RTS"			;23
  2081  0dfa 414443             	!tx "ADC"			;24
  2082  0dfd 504552             	!tx "PER"			;25
  2083  0e00 53545a             	!tx "STZ"			;26
  2084  0e03 524f52             	!tx "ROR"			;27
  2085  0e06 504c41             	!tx "PLA"			;28
  2086  0e09 52544c             	!tx "RTL"			;29
  2087  0e0c 425653             	!tx "BVS"			;2a
  2088  0e0f 534549             	!tx "SEI"			;2b
  2089  0e12 504c59             	!tx "PLY"			;2c
  2090  0e15 544443             	!tx "TDC"			;2d
  2091  0e18 425241             	!tx "BRA"			;2e
  2092  0e1b 535441             	!tx "STA"			;2f
  2093  0e1e 42524c             	!tx "BRL"			;30
  2094  0e21 535459             	!tx "STY"			;31
  2095  0e24 535458             	!tx "STX"			;32
  2096  0e27 444559             	!tx "DEY"			;33
  2097  0e2a 545841             	!tx "TXA"			;34
  2098  0e2d 504842             	!tx "PHB"			;35
  2099  0e30 424343             	!tx "BCC"			;36
  2100  0e33 545941             	!tx "TYA"			;37
  2101  0e36 545853             	!tx "TXS"			;38
  2102  0e39 545859             	!tx "TXY"			;39
  2103  0e3c 4c4441             	!tx "LDA"			;3a
  2104  0e3f 4c4458             	!tx "LDX"			;3b
  2105  0e42 4c4459             	!tx "LDY"			;3c
  2106  0e45 544159             	!tx "TAY"			;3d
  2107  0e48 544158             	!tx "TAX"			;3e
  2108  0e4b 504c42             	!tx "PLB"			;3f
  2109  0e4e 424353             	!tx "BCS"			;40
  2110  0e51 434c56             	!tx "CLV"			;41
  2111  0e54 545358             	!tx "TSX"			;42
  2112  0e57 545958             	!tx "TYX"			;43
  2113  0e5a 434d50             	!tx "CMP"			;44
  2114  0e5d 534243             	!tx "SBC"			;45
  2115  0e60 435059             	!tx "CPY"			;46
  2116  0e63 524550             	!tx "REP"			;47
  2117  0e66 444543             	!tx "DEC"			;48
  2118  0e69 494e59             	!tx "INY"			;49
  2119  0e6c 444558             	!tx "DEX"			;4a
  2120  0e6f 574149             	!tx "WAI"			;4b
  2121  0e72 424e45             	!tx "BNE"			;4c
  2122  0e75 504549             	!tx "PEI"			;4d
  2123  0e78 434c44             	!tx "CLD"			;4e
  2124  0e7b 504858             	!tx "PHX"			;4f
  2125  0e7e 535450             	!tx "STP"			;50
  2126  0e81 435058             	!tx "CPX"			;51
  2127  0e84 534550             	!tx "SEP"			;52
  2128  0e87 494e43             	!tx "INC"			;53
  2129  0e8a 494e58             	!tx "INX"			;54
  2130  0e8d 4e4f50             	!tx "NOP"			;55
  2131  0e90 584241             	!tx "XBA"			;56
  2132  0e93 424551             	!tx "BEQ"			;57
  2133  0e96 504541             	!tx "PEA"			;58
  2134  0e99 534544             	!tx "SED"			;59
  2135  0e9c 504c58             	!tx "PLX"			;5a
  2136  0e9f 584345             	!tx "XCE"			;5b
  2137  0ea2 4d5650             	!tx "MVP"			;5c
  2138  0ea5 4d564e             	!tx "MVN"			;5d
  2139                          mnemsend
  2140                          
  2141                          amod15
  2142  0ea8 a95b               	lda #'['
  2143  0eaa 20e70e             	jsr prch
  2144  0ead a924               	lda #'$'
  2145  0eaf 20e70e             	jsr prch
  2146  0eb2 a00200             	ldy #$0002
  2147  0eb5 b73a               	lda [mondump],y
  2148  0eb7 203306             	jsr prhex
  2149  0eba 88                 	dey
  2150  0ebb b73a               	lda [mondump],y
  2151  0ebd 203306             	jsr prhex
  2152  0ec0 a95d               	lda #']'
  2153  0ec2 4ce70e             	jmp prch
  2154                          amod16
  2155  0ec5 a924               	lda #'$'
  2156  0ec7 20e70e             	jsr prch
  2157  0eca a00200             	ldy #$0002			;the source bank is the second operand byte
  2158  0ecd b73a               	lda [mondump],y
  2159  0ecf 203306             	jsr prhex
  2160  0ed2 a92c               	lda #','
  2161  0ed4 20e70e             	jsr prch
  2162  0ed7 a924               	lda #'$'
  2163  0ed9 20e70e             	jsr prch
  2164  0edc 88                 	dey
  2165  0edd b73a               	lda [mondump],y
  2166  0edf 4c3306             	jmp prhex
  2167                          
  2168                          	!zone prch
  2169                          preq					;print the letter in A, then '='
  2170  0ee2 20e70e             	jsr prch
  2171  0ee5 a93d               	lda #'='
  2172                          prch					;print the character in A
  2173  0ee7 8f12fc1b           	sta IO_CON_CHAROUT
  2174  0eeb 8f13fc1b           	sta IO_CON_REGISTER
  2175  0eef 60                 	rts
  2176                          
  2177                          	!zone gethex24
  2178                          skipsp					;step over spaces in the line
  2179  0ef0 a737               	lda [parseptr]
  2180  0ef2 c920               	cmp #' '
  2181  0ef4 d005               	bne .x
  2182  0ef6 202f00             	jsr parse_getchar
  2183  0ef9 80f5               	bra skipsp
  2184                          .x
  2185  0efb 60                 	rts
  2186                          
  2187                          expect					;is the character in A next (after spaces)? carry set and taken if so
  2188  0efc 48                 	pha
  2189  0efd 20f00e             	jsr skipsp
  2190  0f00 68                 	pla
  2191  0f01 c737               	cmp [parseptr]
  2192  0f03 d005               	bne .no
  2193  0f05 202f00             	jsr parse_getchar
  2194  0f08 38                 	sec
  2195  0f09 60                 	rts
  2196                          .no
  2197  0f0a 18                 	clc
  2198  0f0b 60                 	rts
  2199                          
  2200                          need					;like expect, but if it isn't there, asmline fails
  2201  0f0c 20fc0e             	jsr expect
  2202  0f0f 9007               	bcc fail
  2203  0f11 60                 	rts
  2204                          needhex					;like gethex24, but if there's no number, asmline fails
  2205  0f12 201c0f             	jsr gethex24
  2206  0f15 9001               	bcc fail
  2207  0f17 60                 	rts
  2208                          fail					;return from asmline (via the caller's caller) with carry clear
  2209  0f18 68                 	pla
  2210  0f19 68                 	pla
  2211  0f1a 18                 	clc
  2212  0f1b 60                 	rts
  2213                          
  2214                          gethex24				;a hex number, optionally after a '$', up to 6 digits, into asmval
  2215  0f1c 6410               	stz asmval			;with its digit count in asmdig. carry set if there was one
  2216  0f1e 6411               	stz asmval+1
  2217  0f20 6412               	stz asmval+2
  2218  0f22 6413               	stz asmdig
  2219  0f24 20f00e             	jsr skipsp
  2220  0f27 a737               	lda [parseptr]
  2221  0f29 c924               	cmp #'$'
  2222  0f2b d003               	bne .l
  2223  0f2d 202f00             	jsr parse_getchar
  2224                          .l
  2225  0f30 a513               	lda asmdig
  2226  0f32 c906               	cmp #$06
  2227  0f34 f02f               	beq .done
  2228  0f36 a737               	lda [parseptr]
  2229  0f38 c930               	cmp #'0'
  2230  0f3a 9029               	bcc .done
  2231  0f3c c93a               	cmp #'9'+1
  2232  0f3e 900c               	bcc .dig
  2233  0f40 c941               	cmp #'A'
  2234  0f42 9021               	bcc .done
  2235  0f44 c947               	cmp #'F'+1
  2236  0f46 b01d               	bcs .done
  2237  0f48 e936               	sbc #'A'-10-1			;(carry is clear)
  2238  0f4a 8002               	bra .add
  2239                          .dig
  2240  0f4c e92f               	sbc #'0'-1			;(carry is clear)
  2241                          .add
  2242  0f4e a20400             	ldx #$0004
  2243                          .sh
  2244  0f51 0610               	asl asmval
  2245  0f53 2611               	rol asmval+1
  2246  0f55 2612               	rol asmval+2
  2247  0f57 ca                 	dex
  2248  0f58 d0f7               	bne .sh
  2249  0f5a 0510               	ora asmval
  2250  0f5c 8510               	sta asmval
  2251  0f5e e613               	inc asmdig
  2252  0f60 202f00             	jsr parse_getchar
  2253  0f63 80cb               	bra .l
  2254                          .done
  2255  0f65 a513               	lda asmdig
  2256  0f67 c901               	cmp #$01			;carry set if we got a digit
  2257  0f69 60                 	rts
  2258                          
  2259                          setaddr					;mondump = asmval; the bank too if it has more than 4 digits
  2260  0f6a a610               	ldx asmval
  2261  0f6c 863a               	stx mondump
  2262  0f6e a513               	lda asmdig
  2263  0f70 c905               	cmp #$05
  2264  0f72 9004               	bcc .sx
  2265  0f74 a512               	lda asmval+2
  2266  0f76 853c               	sta mondump_h
  2267                          .sx
  2268  0f78 60                 	rts
  2269                          
  2270                          	!zone gocmd
  2271                          gocmd					;G addr: JSL to addr (in the B bank unless it has 6 digits)
  2272  0f79 201c0f             	jsr gethex24
  2273  0f7c b003               	bcs .g1
  2274  0f7e 4cba03             	jmp monerror
  2275                          .g1
  2276  0f81 a513               	lda asmdig
  2277  0f83 c905               	cmp #$05
  2278  0f85 b004               	bcs .g2
  2279  0f87 a53c               	lda mondump_h
  2280  0f89 8512               	sta asmval+2
  2281                          .g2
  2282  0f8b ba                 	tsx					;the program gets a stack in page 1, so it can switch
  2283  0f8c 8606               	stx gosave_s			;to emulation mode (which puts S there) and still return
  2284  0f8e a2ff01             	ldx #$01ff
  2285  0f91 9a                 	txs
  2286  0f92 a512               	lda asmval+2			;the program starts with its own bank as the data bank,
  2287  0f94 48                 	pha					;native mode, 8 bit A, 16 bit X/Y, direct page 0
  2288  0f95 ab                 	plb
  2289  0f96 22f40f1c           	jsl $1c0000 + .tramp
  2290  0f9a 08                 	php					;back from the program (by RTL), in whatever mode it left
  2291  0f9b 18                 	clc
  2292  0f9c fb                 	xce					;native again
  2293  0f9d c230               	rep #$30
  2294                          	!al
  2295                          	!rl
  2296  0f9f 48                 	pha
  2297  0fa0 f40000             	pea $0000
  2298  0fa3 2b                 	pld
  2299  0fa4 68                 	pla
  2300  0fa5 8508               	sta gosave_a
  2301  0fa7 860a               	stx gosave_x
  2302  0fa9 840c               	sty gosave_y
  2303  0fab e220               	sep #$20
  2304                          	!as
  2305  0fad 68                 	pla
  2306  0fae 850e               	sta gosave_p
  2307  0fb0 a606               	ldx gosave_s			;the monitor's stack back
  2308  0fb2 9a                 	txs
  2309  0fb3 d8                 	cld
  2310  0fb4 4b                 	phk
  2311  0fb5 ab                 	plb
  2312  0fb6 a941               	lda #'A'
  2313  0fb8 20e20e             	jsr preq
  2314  0fbb a608               	ldx gosave_a
  2315  0fbd 202906             	jsr prhex16
  2316  0fc0 a920               	lda #' '
  2317  0fc2 20e70e             	jsr prch
  2318  0fc5 a958               	lda #'X'
  2319  0fc7 20e20e             	jsr preq
  2320  0fca a60a               	ldx gosave_x
  2321  0fcc 202906             	jsr prhex16
  2322  0fcf a920               	lda #' '
  2323  0fd1 20e70e             	jsr prch
  2324  0fd4 a959               	lda #'Y'
  2325  0fd6 20e20e             	jsr preq
  2326  0fd9 a60c               	ldx gosave_y
  2327  0fdb 202906             	jsr prhex16
  2328  0fde a920               	lda #' '
  2329  0fe0 20e70e             	jsr prch
  2330  0fe3 a950               	lda #'P'
  2331  0fe5 20e20e             	jsr preq
  2332  0fe8 a50e               	lda gosave_p
  2333  0fea 203306             	jsr prhex
  2334  0fed 8f17fc1b           	sta IO_CON_CR
  2335  0ff1 4c2604             	jmp moncmd
  2336                          .tramp
  2337  0ff4 dc                 	!byte $dc			;jml [asmval]
  2338  0ff5 1000               	!word asmval
  2339                          
  2340                          	!zone basiccmd
  2341                          monreenter				;back from BASIC: native, D = 0, the monitor's stack and banks
  2342  0ff7 18                 	clc
  2343  0ff8 fb                 	xce
  2344  0ff9 c230               	rep #$30
  2345                          	!al
  2346                          	!rl
  2347  0ffb a90000             	lda #$0000
  2348  0ffe 5b                 	tcd
  2349  0fff a2ffdf             	ldx #$dfff
  2350  1002 9a                 	txs
  2351  1003 e220               	sep #$20
  2352                          	!as
  2353  1005 4b                 	phk
  2354  1006 ab                 	plb
  2355  1007 4c2604             	jmp moncmd
  2356                          
  2357                          basiccmd				;Z: BASIC cold start, ZW: warm start (keeps the program)
  2358  100a a20000             	ldx #$0000
  2359                          .sig
  2360  100d bd0819             	lda basicbase+8,x		;is it there? "IMLBASIC" at +8
  2361  1010 dd3c10             	cmp .sigtxt,x
  2362  1013 d017               	bne .none
  2363  1015 e8                 	inx
  2364  1016 e00800             	cpx #$0008
  2365  1019 d0f2               	bne .sig
  2366  101b 20f00e             	jsr skipsp
  2367  101e a737               	lda [parseptr]
  2368  1020 c957               	cmp #'W'
  2369  1022 f004               	beq .warm
  2370  1024 5c00191c           	jml $1c0000 + basicbase
  2371                          .warm
  2372  1028 5c04191c           	jml $1c0000 + basicbase + 4
  2373                          .none
  2374  102c a24410             	ldx #.nobasic
  2375  102f 863d               	stx dpla
  2376  1031 a91c               	lda #$1c
  2377  1033 853f               	sta dpla_h
  2378  1035 2216141c           	jsl l_prcdpla
  2379  1039 4c2604             	jmp moncmd
  2380                          .sigtxt
  2381  103c 494d4c4241534943   	!tx "IMLBASIC"
  2382                          .nobasic
  2383  1044 4e6f204241534943...	!tx "No BASIC loaded"
  2384  1053 0d00               	!byte $0d, $00
  2385                          
  2386                          	!zone widthcmd
  2387                          widthcmd				;W shows the A and X/Y widths the disassembler and assembler use,
  2388  1055 20f00e             	jsr skipsp			;WA 0/1 and WX 0/1 set them (0 = 8 bit, 1 = 16 bit)
  2389  1058 202f00             	jsr parse_getchar
  2390  105b c90d               	cmp #$0d
  2391  105d f02d               	beq .show
  2392  105f a22d00             	ldx #alarge
  2393  1062 c941               	cmp #'A'
  2394  1064 f00a               	beq .val
  2395  1066 a22e00             	ldx #xlarge
  2396  1069 c958               	cmp #'X'
  2397  106b f003               	beq .val
  2398                          .err
  2399  106d 4cba03             	jmp monerror
  2400                          .val
  2401  1070 da                 	phx
  2402  1071 201c0f             	jsr gethex24
  2403  1074 fa                 	plx
  2404  1075 90f6               	bcc .err
  2405  1077 20f00e             	jsr skipsp
  2406  107a a737               	lda [parseptr]
  2407  107c c90d               	cmp #$0d
  2408  107e d0ed               	bne .err
  2409  1080 a510               	lda asmval
  2410  1082 f006               	beq .set			;0: 8 bit
  2411  1084 c901               	cmp #$01
  2412  1086 d0e5               	bne .err
  2413  1088 a980               	lda #$80			;1: 16 bit
  2414                          .set
  2415  108a 9500               	sta $00,x
  2416                          .show
  2417  108c a941               	lda #'A'
  2418  108e 20e20e             	jsr preq
  2419  1091 a52d               	lda alarge
  2420  1093 20ac10             	jsr .bits
  2421  1096 a920               	lda #' '
  2422  1098 20e70e             	jsr prch
  2423  109b a958               	lda #'X'
  2424  109d 20e20e             	jsr preq
  2425  10a0 a52e               	lda xlarge
  2426  10a2 20ac10             	jsr .bits
  2427  10a5 8f17fc1b           	sta IO_CON_CR
  2428  10a9 4c2604             	jmp moncmd
  2429                          .bits					;"8" or "16" for the flag in A
  2430  10ac 3005               	bmi .b16
  2431  10ae a938               	lda #'8'
  2432  10b0 4ce70e             	jmp prch
  2433                          .b16
  2434  10b3 a931               	lda #'1'
  2435  10b5 20e70e             	jsr prch
  2436  10b8 a936               	lda #'6'
  2437  10ba 4ce70e             	jmp prch
  2438                          
  2439                          	!zone asmcmd
  2440                          asmcmd					;! [addr]: assemble a line at a time, an empty line ends
  2441  10bd 201c0f             	jsr gethex24
  2442  10c0 9003               	bcc .line
  2443  10c2 206a0f             	jsr setaddr
  2444                          .line
  2445  10c5 20ce00             	jsr prdumpaddr
  2446  10c8 2294131c           	jsl l_getline
  2447  10cc 2272131c           	jsl l_ucline
  2448  10d0 202500             	jsr parse_setup
  2449  10d3 20f00e             	jsr skipsp
  2450  10d6 a737               	lda [parseptr]
  2451  10d8 c90d               	cmp #$0d
  2452  10da d003               	bne .notempty
  2453  10dc 4c2604             	jmp moncmd
  2454                          .notempty
  2455  10df a637               	ldx parseptr			;"addr:" moves to addr
  2456  10e1 8622               	stx asmsave
  2457  10e3 201c0f             	jsr gethex24
  2458  10e6 9015               	bcc .mnem
  2459  10e8 a93a               	lda #':'
  2460  10ea 20fc0e             	jsr expect
  2461  10ed 900e               	bcc .mnem
  2462  10ef 206a0f             	jsr setaddr
  2463  10f2 20f00e             	jsr skipsp
  2464  10f5 a737               	lda [parseptr]
  2465  10f7 c90d               	cmp #$0d
  2466  10f9 f0ca               	beq .line
  2467  10fb 8004               	bra .asm
  2468                          .mnem
  2469  10fd a622               	ldx asmsave
  2470  10ff 8637               	stx parseptr
  2471                          .asm
  2472  1101 201511             	jsr asmline
  2473  1104 b0bf               	bcs .line
  2474  1106 a2ca03             	ldx #monsynerr
  2475  1109 863d               	stx dpla
  2476  110b a91c               	lda #$1c
  2477  110d 853f               	sta dpla_h
  2478  110f 2216141c           	jsl l_prcdpla
  2479  1113 80b0               	bra .line
  2480                          
  2481                          asmline					;assemble the line at parseptr to mondump, list it, and move on.
  2482  1115 a20000             	ldx #$0000			;carry clear if it can't be done
  2483                          .mc					;the mnemonic
  2484  1118 a737               	lda [parseptr]
  2485  111a c941               	cmp #'A'
  2486  111c 903e               	bcc .bad
  2487  111e c95b               	cmp #'Z'+1
  2488  1120 b03a               	bcs .bad
  2489  1122 951a               	sta asmch,x
  2490  1124 202f00             	jsr parse_getchar
  2491  1127 e8                 	inx
  2492  1128 e00300             	cpx #$0003
  2493  112b d0eb               	bne .mc
  2494  112d a737               	lda [parseptr]
  2495  112f c920               	cmp #' '
  2496  1131 f004               	beq .mok
  2497  1133 c90d               	cmp #$0d
  2498  1135 d025               	bne .bad
  2499                          .mok
  2500  1137 a20000             	ldx #$0000
  2501  113a 6414               	stz asmmnem
  2502                          .ml
  2503  113c bd8e0d             	lda mnems,x
  2504  113f c51a               	cmp asmch
  2505  1141 d00e               	bne .mn
  2506  1143 bd8f0d             	lda mnems+1,x
  2507  1146 c51b               	cmp asmch+1
  2508  1148 d007               	bne .mn
  2509  114a bd900d             	lda mnems+2,x
  2510  114d c51c               	cmp asmch+2
  2511  114f f00d               	beq .operand
  2512                          .mn
  2513  1151 e8                 	inx
  2514  1152 e8                 	inx
  2515  1153 e8                 	inx
  2516  1154 e614               	inc asmmnem
  2517  1156 a514               	lda asmmnem
  2518  1158 c95e               	cmp #(mnemsend - mnems) / 3
  2519  115a d0e0               	bne .ml
  2520                          .bad
  2521  115c 18                 	clc
  2522  115d 60                 	rts
  2523                          .operand				;the operand: work out its shape
  2524  115e 6410               	stz asmval
  2525  1160 6411               	stz asmval+1
  2526  1162 6412               	stz asmval+2
  2527  1164 6413               	stz asmdig
  2528  1166 20f00e             	jsr skipsp
  2529  1169 a737               	lda [parseptr]
  2530  116b c90d               	cmp #$0d
  2531  116d f027               	beq .s0				;none
  2532  116f c941               	cmp #'A'			;"A" on its own is the accumulator
  2533  1171 d014               	bne .o2
  2534  1173 a637               	ldx parseptr
  2535  1175 8622               	stx asmsave
  2536  1177 202f00             	jsr parse_getchar
  2537  117a 20f00e             	jsr skipsp
  2538  117d a737               	lda [parseptr]
  2539  117f c90d               	cmp #$0d
  2540  1181 f013               	beq .s0
  2541  1183 a622               	ldx asmsave
  2542  1185 8637               	stx parseptr
  2543                          .o2
  2544  1187 a923               	lda #'#'
  2545  1189 20fc0e             	jsr expect
  2546  118c 900d               	bcc .o3
  2547  118e 20120f             	jsr needhex
  2548  1191 a902               	lda #2				;#imm
  2549  1193 82b600             	brl .shape
  2550                          .s0
  2551  1196 a900               	lda #0
  2552  1198 82b100             	brl .shape
  2553                          .o3
  2554  119b a928               	lda #'('
  2555  119d 20fc0e             	jsr expect
  2556  11a0 904c               	bcc .o4
  2557  11a2 20120f             	jsr needhex
  2558  11a5 a92c               	lda #','
  2559  11a7 20fc0e             	jsr expect
  2560  11aa 902a               	bcc .o3b
  2561  11ac a958               	lda #'X'
  2562  11ae 20fc0e             	jsr expect
  2563  11b1 900a               	bcc .o3s
  2564  11b3 a929               	lda #')'
  2565  11b5 200c0f             	jsr need
  2566  11b8 a906               	lda #6				;(v,X)
  2567  11ba 828f00             	brl .shape
  2568                          .o3s
  2569  11bd a953               	lda #'S'
  2570  11bf 200c0f             	jsr need
  2571  11c2 a929               	lda #')'
  2572  11c4 200c0f             	jsr need
  2573  11c7 a92c               	lda #','
  2574  11c9 200c0f             	jsr need
  2575  11cc a959               	lda #'Y'
  2576  11ce 200c0f             	jsr need
  2577  11d1 a90b               	lda #11				;(v,S),Y
  2578  11d3 827600             	brl .shape
  2579                          .o3b
  2580  11d6 a929               	lda #')'
  2581  11d8 200c0f             	jsr need
  2582  11db a92c               	lda #','
  2583  11dd 20fc0e             	jsr expect
  2584  11e0 a905               	lda #5				;(v)
  2585  11e2 9068               	bcc .shape
  2586  11e4 a959               	lda #'Y'
  2587  11e6 200c0f             	jsr need
  2588  11e9 a907               	lda #7				;(v),Y
  2589  11eb 825e00             	brl .shape
  2590                          .o4
  2591  11ee a95b               	lda #'['
  2592  11f0 20fc0e             	jsr expect
  2593  11f3 901b               	bcc .o5
  2594  11f5 20120f             	jsr needhex
  2595  11f8 a95d               	lda #']'
  2596  11fa 200c0f             	jsr need
  2597  11fd a92c               	lda #','
  2598  11ff 20fc0e             	jsr expect
  2599  1202 a908               	lda #8				;[v]
  2600  1204 9046               	bcc .shape
  2601  1206 a959               	lda #'Y'
  2602  1208 200c0f             	jsr need
  2603  120b a909               	lda #9				;[v],Y
  2604  120d 823c00             	brl .shape
  2605                          .o5
  2606  1210 20120f             	jsr needhex
  2607  1213 a92c               	lda #','
  2608  1215 20fc0e             	jsr expect
  2609  1218 a901               	lda #1				;v
  2610  121a 9030               	bcc .shape
  2611  121c a958               	lda #'X'
  2612  121e 20fc0e             	jsr expect
  2613  1221 a903               	lda #3				;v,X
  2614  1223 b027               	bcs .shape
  2615  1225 a959               	lda #'Y'
  2616  1227 20fc0e             	jsr expect
  2617  122a a904               	lda #4				;v,Y
  2618  122c b01e               	bcs .shape
  2619  122e a953               	lda #'S'
  2620  1230 20fc0e             	jsr expect
  2621  1233 a90a               	lda #10				;v,S
  2622  1235 b015               	bcs .shape
  2623  1237 a513               	lda asmdig			;v,v (MVN/MVP source bank, destination bank)
  2624  1239 c903               	cmp #$03
  2625  123b b01a               	bcs .bad2
  2626  123d a510               	lda asmval
  2627  123f 851d               	sta asmval2
  2628  1241 20120f             	jsr needhex
  2629  1244 a513               	lda asmdig
  2630  1246 c903               	cmp #$03
  2631  1248 b00d               	bcs .bad2
  2632  124a a90c               	lda #12
  2633                          .shape
  2634  124c 8515               	sta asmshape
  2635  124e 20f00e             	jsr skipsp			;nothing else on the line
  2636  1251 a737               	lda [parseptr]
  2637  1253 c90d               	cmp #$0d
  2638  1255 f002               	beq .shok
  2639                          .bad2
  2640  1257 18                 	clc
  2641  1258 60                 	rts
  2642                          .shok
  2643  1259 c230               	rep #$30			;try the shape's addressing modes, smallest first
  2644                          	!al
  2645  125b a515               	lda asmshape
  2646  125d 29ff00             	and #$00ff
  2647  1260 aa                 	tax
  2648  1261 e220               	sep #$20
  2649                          	!as
  2650  1263 bd4113             	lda shapetab,x
  2651  1266 c220               	rep #$20
  2652                          	!al
  2653  1268 29ff00             	and #$00ff
  2654  126b aa                 	tax
  2655  126c e220               	sep #$20
  2656                          	!as
  2657                          .cand
  2658  126e bd4e13             	lda candlists,x
  2659  1271 c9ff               	cmp #$ff
  2660  1273 d002               	bne .try
  2661  1275 18                 	clc
  2662  1276 60                 	rts
  2663                          .try
  2664  1277 8517               	sta asmmode
  2665  1279 8618               	stx asmcand
  2666  127b 20c212             	jsr findop
  2667  127e 9005               	bcc .next
  2668  1280 20e212             	jsr fits
  2669  1283 b005               	bcs .emit
  2670                          .next
  2671  1285 a618               	ldx asmcand
  2672  1287 e8                 	inx
  2673  1288 80e4               	bra .cand
  2674                          .emit
  2675  128a a516               	lda asmop
  2676  128c 873a               	sta [mondump]
  2677  128e a517               	lda asmmode
  2678  1290 c908               	cmp #$08
  2679  1292 f00e               	beq .rel
  2680  1294 c911               	cmp #$11
  2681  1296 f00a               	beq .rel
  2682  1298 c916               	cmp #$16
  2683  129a d00a               	bne .bytes
  2684  129c a51d               	lda asmval2			;MVN/MVP: destination bank, then source bank
  2685  129e 8511               	sta asmval+1
  2686  12a0 8004               	bra .bytes
  2687                          .rel
  2688  12a2 a620               	ldx asmrel
  2689  12a4 8610               	stx asmval
  2690                          .bytes
  2691  12a6 a51e               	lda asmlen
  2692  12a8 3a                 	dec
  2693  12a9 f012               	beq .listit
  2694  12ab 851f               	sta asmcnt
  2695  12ad a20000             	ldx #$0000
  2696  12b0 a00100             	ldy #$0001
  2697                          .eb
  2698  12b3 b510               	lda asmval,x
  2699  12b5 973a               	sta [mondump],y
  2700  12b7 e8                 	inx
  2701  12b8 c8                 	iny
  2702  12b9 c61f               	dec asmcnt
  2703  12bb d0f6               	bne .eb
  2704                          .listit
  2705  12bd 20a406             	jsr listone			;show it (this moves mondump past it)
  2706  12c0 38                 	sec
  2707  12c1 60                 	rts
  2708                          
  2709                          findop					;the opcode for asmmnem in asmmode: carry set and asmop if there is one
  2710  12c2 a20000             	ldx #$0000
  2711                          .fl
  2712  12c5 bd8e0c             	lda mnemlist,x
  2713  12c8 c514               	cmp asmmnem
  2714  12ca d009               	bne .fn
  2715  12cc bd8e0b             	lda mnemlenmode,x
  2716  12cf 291f               	and #$1f
  2717  12d1 c517               	cmp asmmode
  2718  12d3 f008               	beq .fy
  2719                          .fn
  2720  12d5 e8                 	inx
  2721  12d6 e00001             	cpx #$0100
  2722  12d9 d0ea               	bne .fl
  2723  12db 18                 	clc
  2724  12dc 60                 	rts
  2725                          .fy
  2726  12dd 8a                 	txa
  2727  12de 8516               	sta asmop
  2728  12e0 38                 	sec
  2729  12e1 60                 	rts
  2730                          
  2731                          fits					;does the operand fit asmop? carry set if so, and asmlen (and asmrel)
  2732  12e2 c220               	rep #$20
  2733                          	!al
  2734  12e4 a516               	lda asmop
  2735  12e6 29ff00             	and #$00ff
  2736  12e9 aa                 	tax
  2737  12ea e220               	sep #$20
  2738                          	!as
  2739  12ec bd8e0b             	lda mnemlenmode,x
  2740  12ef 4a                 	lsr
  2741  12f0 4a                 	lsr
  2742  12f1 4a                 	lsr
  2743  12f2 4a                 	lsr
  2744  12f3 4a                 	lsr
  2745  12f4 852f               	sta scratch1
  2746  12f6 a516               	lda asmop
  2747  12f8 202f0b             	jsr is816			;immediates follow the M and X flags
  2748  12fb a52f               	lda scratch1
  2749  12fd 851e               	sta asmlen
  2750  12ff a517               	lda asmmode
  2751  1301 c916               	cmp #$16
  2752  1303 f029               	beq .ok				;(MVN/MVP: checked already)
  2753  1305 c908               	cmp #$08
  2754  1307 f010               	beq .rel8
  2755  1309 c911               	cmp #$11
  2756  130b f025               	beq .rel16
  2757  130d a513               	lda asmdig			;bytes the number needs
  2758  130f 1a                 	inc
  2759  1310 4a                 	lsr
  2760  1311 851f               	sta asmcnt
  2761  1313 a51e               	lda asmlen
  2762  1315 3a                 	dec
  2763  1316 c51f               	cmp asmcnt			;carry set if there's room
  2764  1318 60                 	rts
  2765                          .rel8
  2766  1319 c220               	rep #$20
  2767                          	!al
  2768  131b a510               	lda asmval			;the offset from the next instruction (in this bank)
  2769  131d 18                 	clc
  2770  131e e53a               	sbc mondump			;(minus one more)
  2771  1320 3a                 	dec
  2772  1321 8520               	sta asmrel
  2773  1323 18                 	clc
  2774  1324 698000             	adc #$0080
  2775  1327 c90001             	cmp #$0100			;in -128..127?
  2776  132a e220               	sep #$20
  2777                          	!as
  2778  132c b002               	bcs .no
  2779                          .ok
  2780  132e 38                 	sec
  2781  132f 60                 	rts
  2782                          .no
  2783  1330 18                 	clc
  2784  1331 60                 	rts
  2785                          .rel16
  2786  1332 c220               	rep #$20
  2787                          	!al
  2788  1334 a510               	lda asmval
  2789  1336 18                 	clc
  2790  1337 e53a               	sbc mondump
  2791  1339 3a                 	dec
  2792  133a 3a                 	dec
  2793  133b 8520               	sta asmrel
  2794  133d e220               	sep #$20
  2795                          	!as
  2796  133f 38                 	sec
  2797  1340 60                 	rts
  2798                          
  2799                          shapetab				;where each operand shape's addressing modes start in candlists
  2800  1341 0002080a           	!byte .c0 - candlists, .c1 - candlists, .c2 - candlists, .c3 - candlists
  2801  1345 0e111417           	!byte .c4 - candlists, .c5 - candlists, .c6 - candlists, .c7 - candlists
  2802  1349 191c1e20           	!byte .c8 - candlists, .c9 - candlists, .c10 - candlists, .c11 - candlists
  2803  134d 22                 	!byte .c12 - candlists
  2804                          candlists
  2805  134e 04ff               .c0	!byte $04, $ff			;none: implied
  2806  1350 0811000607ff       .c1	!byte $08, $11, $00, $06, $07, $ff	;v: rel8, rel16, $xx, $yyxx, $zzyyxx
  2807  1356 05ff               .c2	!byte $05, $ff			;#v
  2808  1358 0c0e10ff           .c3	!byte $0c, $0e, $10, $ff	;v,X
  2809  135c 140fff             .c4	!byte $14, $0f, $ff		;v,Y
  2810  135f 0a12ff             .c5	!byte $0a, $12, $ff		;(v)
  2811  1362 0113ff             .c6	!byte $01, $13, $ff		;(v,X)
  2812  1365 09ff               .c7	!byte $09, $ff			;(v),Y
  2813  1367 0315ff             .c8	!byte $03, $15, $ff		;[v]
  2814  136a 0dff               .c9	!byte $0d, $ff			;[v],Y
  2815  136c 02ff               .c10	!byte $02, $ff			;v,S
  2816  136e 0bff               .c11	!byte $0b, $ff			;(v,S),Y
  2817  1370 16ff               .c12	!byte $16, $ff			;v,v
  2818                          	
  2819                          	!zone ucline
  2820                          ucline					;convert inbuff at $170400 to upper case
  2821  1372 08                 	php
  2822  1373 c210               	rep #$10
  2823  1375 e220               	sep #$20
  2824                          	!as
  2825                          	!rl
  2826  1377 a20000             	ldx #$0000
  2827                          .local2
  2828  137a bf000417           	lda inbuff,x
  2829  137e f012               	beq .local4			;hit the zero, so bail
  2830  1380 c961               	cmp #'a'
  2831  1382 900b               	bcc .local3			;less then lowercase a, so ignore
  2832  1384 c97b               	cmp #'z' + 1		;less than next character after lowercase z?
  2833  1386 b007               	bcs .local3			;greater than or equal, so ignore
  2834  1388 38                 	sec
  2835  1389 e920               	sbc #('z' - 'Z')	;make upper case
  2836  138b 9f000417           	sta inbuff,x
  2837                          .local3
  2838  138f e8                 	inx
  2839  1390 80e8               	bra .local2
  2840                          .local4
  2841  1392 28                 	plp
  2842  1393 6b                 	rtl
  2843                          	
  2844                          	!zone getline
  2845                          getline
  2846  1394 08                 	php
  2847  1395 c210               	rep #$10
  2848  1397 e220               	sep #$20
  2849                          	!as
  2850                          	!rl
  2851  1399 a20000             	ldx #$0000
  2852                          .local2
  2853  139c af00fc1b           	lda IO_KEYQ_SIZE
  2854  13a0 f0fa               	beq .local2
  2855  13a2 af01fc1b           	lda IO_KEYQ_WAITING
  2856  13a6 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  2857  13aa c90d               	cmp #$0d			;carriage return yet?
  2858  13ac f01c               	beq .local3
  2859  13ae c908               	cmp #$08			;backspace/back arrow?
  2860  13b0 f029               	beq .local4
  2861  13b2 c920               	cmp #$20 			;generally any control character besides what we're specifically looking for?
  2862  13b4 90e6               	bcc .local2		 		;yes, so ignore it
  2863  13b6 9f000417           	sta inbuff,x 		;any other character, so register it and store it
  2864  13ba 8f12fc1b           	sta IO_CON_CHAROUT
  2865  13be 8f13fc1b           	sta IO_CON_REGISTER
  2866  13c2 e8                 	inx
  2867  13c3 a90d               	lda #$0d			;tee up a CR just in case we have to fall thru below
  2868  13c5 e0fe03             	cpx #$3fe			;overrun end of buffer yet?
  2869  13c8 d0d2               	bne .local2			;no, so get another char.. otherwise fall thru
  2870                          .local3
  2871  13ca 9f000417           	sta inbuff,x		;store CR
  2872  13ce 8f17fc1b           	sta IO_CON_CR
  2873  13d2 e8                 	inx
  2874  13d3 a900               	lda #$00			;store zero to end it all
  2875  13d5 9f000417           	sta inbuff,x
  2876  13d9 28                 	plp
  2877  13da 6b                 	rtl
  2878                          .local4
  2879  13db e00000             	cpx #$0000
  2880  13de f0bc               	beq .local2			;no data in buffer yet, so nothing to backspace over
  2881  13e0 a908               	lda #$08
  2882  13e2 8f12fc1b           	sta IO_CON_CHAROUT
  2883  13e6 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char, which backs up the cursor
  2884  13ea a920               	lda #$20
  2885  13ec 8f12fc1b           	sta IO_CON_CHAROUT
  2886  13f0 8f13fc1b           	sta IO_CON_REGISTER	;blot out the character with a space
  2887  13f4 a908               	lda #$08
  2888  13f6 8f12fc1b           	sta IO_CON_CHAROUT
  2889  13fa 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char again since we advanced the cursor
  2890  13fe ca                 	dex
  2891  13ff 809b               	bra .local2
  2892                          	
  2893                          prinbuff				;feed location of input buffer into dpla and then print
  2894  1401 08                 	php
  2895  1402 c210               	rep #$10
  2896  1404 e220               	sep #$20
  2897                          	!as
  2898                          	!rl
  2899  1406 a917               	lda #$17
  2900  1408 853f               	sta dpla_h
  2901  140a a904               	lda #$04
  2902  140c 853e               	sta dpla_m
  2903  140e 643d               	stz dpla
  2904  1410 2216141c           	jsl l_prcdpla
  2905  1414 28                 	plp
  2906  1415 6b                 	rtl
  2907                          	
  2908                          	!zone prcdpla
  2909                          prcdpla					; print C string pointed to by dp locations $3d-$3f
  2910  1416 08                 	php					; modified for color coding (0x01/color byte to change colors)
  2911  1417 c210               	rep #$10			;  0x02 = return to default color
  2912  1419 e220               	sep #$20
  2913                          	!as
  2914                          	!rl
  2915  141b af11fc1b           	lda IO_CON_COLOR
  2916  141f 852f               	sta scratch1
  2917  1421 a00000             	ldy #$0000
  2918                          .local2
  2919  1424 b73d               	lda [dpla],y
  2920  1426 f013               	beq .local3
  2921  1428 c901               	cmp #$01
  2922  142a f017               	beq .local4
  2923  142c c902               	cmp #$02
  2924  142e f01d               	beq .local5
  2925  1430 8f12fc1b           	sta IO_CON_CHAROUT
  2926  1434 8f13fc1b           	sta IO_CON_REGISTER
  2927  1438 c8                 	iny
  2928  1439 80e9               	bra .local2
  2929                          .local3
  2930  143b a52f               	lda scratch1
  2931  143d 8f11fc1b           	sta IO_CON_COLOR
  2932  1441 28                 	plp
  2933  1442 6b                 	rtl
  2934                          .local4
  2935  1443 c8                 	iny
  2936  1444 b73d               	lda [dpla],y
  2937  1446 8f11fc1b           	sta IO_CON_COLOR
  2938  144a c8                 	iny
  2939  144b 80d7               	bra .local2
  2940                          .local5
  2941  144d a52f               	lda scratch1
  2942  144f 8f11fc1b           	sta IO_CON_COLOR
  2943  1453 c8                 	iny
  2944  1454 80ce               	bra .local2
  2945                          	
  2946                          	!zone prcoldpla
  2947                          prcoldpla				;print colored C string (color byte/character byte pairs) pointed to by dpla
  2948  1456 08                 	php
  2949  1457 c210               	rep #$10
  2950  1459 e220               	sep #$20
  2951                          	!as
  2952                          	!rl
  2953  145b af11fc1b           	lda IO_CON_COLOR
  2954  145f 852f               	sta scratch1
  2955  1461 a00000             	ldy #$0000
  2956                          .local2
  2957  1464 b73d               	lda [dpla],y
  2958  1466 f012               	beq .local3
  2959  1468 8f11fc1b           	sta IO_CON_COLOR
  2960  146c c8                 	iny
  2961  146d b73d               	lda [dpla],y
  2962  146f 8f12fc1b           	sta IO_CON_CHAROUT
  2963  1473 8f13fc1b           	sta IO_CON_REGISTER
  2964  1477 c8                 	iny
  2965  1478 80ea               	bra .local2
  2966                          .local3
  2967  147a a52f               	lda scratch1
  2968  147c 8f11fc1b           	sta IO_CON_COLOR
  2969  1480 28                 	plp
  2970  1481 6b                 	rtl
  2971                          
  2972                          initbanner
  2973  1482 0b49014d094c0120   	!byte 0x0b, 'I', 0x01, 'M', 0x09, 'L', 0x01, ' '
  2974  148a 0336033503380331...	!byte 0x03, '6', 0x03, '5', 0x03, '8', 0x03, '1', 0x03, '6', 0x03, ' '
  2975  1496 0c310c430c20       	!byte 0x0c, '1', 0x0c, 'C', 0x0c, ' '
  2976  149c 064606690672066d...	!byte 0x06, 'F', 0x06, 'i', 0x06, 'r', 0x06, 'm', 0x06, 'w', 0x06, 'a', 0x06, 'r', 0x06, 'e', 0x06, ' '
  2977  14ae 0d760d300d30       	!byte 0x0d, 'v', 0x0d, '0', 0x0d, '0'
  2978  14b4 010d               	!byte 0x01, 0x0d
  2979  14b6 00                 	!byte 0x00
  2980                          
  2981                          initstring
  2982  14b7 0101               	!byte 0x01, 0x01
  2983  14b9 53797374656d204d...	!tx "System Monitor"
  2984  14c7 0d                 	!byte 0x0d
  2985  14c8 0d                 	!byte 0x0d
  2986  14c9 00                 	!byte 0
  2987                          
  2988                          helpmsg
  2989  14ca 010e               	!byte 0x01, 0x0e
  2990  14cc 494d4c2036353831...	!tx "IML 65816 Monitor Commands"
  2991  14e6 02                 	!byte 0x02
  2992  14e7 0d                 	!byte $0d
  2993  14e8 41203c616464723e...	!tx "A <addr>  Dump ASCII"
  2994  14fc 0d                 	!byte $0d
  2995  14fd 42203c62616e6b3e...	!tx "B <bank>  Change bank"
  2996  1512 0d                 	!byte $0d
  2997  1513 43203c636f6c6f72...	!tx "C <color> Change terminal colors"
  2998  1533 0d                 	!byte $0d
  2999  1534 44203c616464723e...	!tx "D <addr>  Dump hex"
  3000  1546 0d                 	!byte $0d
  3001  1547 45203c616464723e...	!tx "E <addr> <byte> <byte>...  Enter bytes"
  3002  156d 0d                 	!byte $0d
  3003  156e 463f202020202020...	!tx "F?        Floating Point Support Help"
  3004  1593 0d                 	!byte $0d
  3005  1594 47203c616464723e...	!tx "G <addr>  Run code (JSL; RTL returns)"
  3006  15b9 0d                 	!byte $0d
  3007  15ba 4c203c616464723e...	!tx "L <addr>  Disassemble 65816 Inst."
  3008  15db 0d                 	!byte $0d
  3009  15dc 4d203c6d6f64653e...	!tx "M <mode>  Change video mode, 8/9"
  3010  15fc 0d                 	!byte $0d
  3011  15fd 5120202020202020...	!tx "Q         Halt the processor"
  3012  1619 0d                 	!byte $0d
  3013  161a 575b417c5820307c...	!tx "W[A|X 0|1] A, X/Y width: 0=8 1=16 bit"
  3014  163f 0d                 	!byte $0d
  3015  1640 5a5b575d20202020...	!tx "Z[W]      BASIC (ZW: warm start)"
  3016  1660 0d                 	!byte $0d
  3017  1661 21203c616464723e...	!tx "! <addr>  Assemble (empty line ends)"
  3018  1685 0d                 	!byte $0d
  3019  1686 3f20202020202020...	!tx "?         This menu"
  3020  1699 0d                 	!byte $0d
  3021  169a 3c656e7465723e20...	!tx "<enter>   Repeat last dump command"
  3022  16bc 0d                 	!byte $0d
  3023  16bd 546f207370656369...	!tx "To specify range, use <addr1.addr2>"
  3024  16e0 0d00               	!byte $0d, 00
  3025                          
  3026                          fphelpmsg
  3027  16e2 010e               	!byte 0x01, 0x0e
  3028  16e4 494d4c20466c6f61...	!tx "IML Floating Point Support"
  3029  16fe 02                 	!byte 0x02
  3030  16ff 0d                 	!byte $0d
  3031  1700 466f726d61743a20...	!tx "Format: F<cmd><sz><reg>"
  3032  1717 0d                 	!byte $0d
  3033  1718 53697a65733a2046...	!tx "Sizes: F=float D=double E=extended"
  3034  173a 0d                 	!byte $0d
  3035  173b 5265676973746572...	!tx "Registers: A=FACC B=FARG"
  3036  1753 0d                 	!byte $0d
  3037  1754 46443c737a3e2020...	!tx "FD<sz>    Display FACC/FARG"
  3038  176f 0d                 	!byte $0d
  3039  1770 46433c737a3e3c72...	!tx "FC<sz><reg> <constID> Load Constant"
  3040  1793 0d                 	!byte $0d
  3041  1794 46493c737a3e3c72...	!tx "FI<sz><reg> Load Integer from FPINT"
  3042  17b7 0d                 	!byte $0d
  3043  17b8 46563c737a3e3c72...	!tx "FV<sz><reg> Save int(reg) to FPINT"
  3044  17da 0d                 	!byte $0d
  3045  17db 463c6f703e3c737a...	!tx "F<op><sz><reg> Bin Op, result in <reg>"
  3046  1801 0d                 	!byte $0d
  3047  1802 42696e617279204f...	!tx "Binary Ops: *, /, +, -"
  3048  1818 0d                 	!tx $0d
  3049  1819 464e3c737a3e3c72...	!tx "FN<sz><reg> Natural Log of <reg>"
  3050  1839 0d                 	!tx $0d
  3051  183a 46453c737a3e3c72...	!tx "FE<sz><reg> Exponential of <reg>"
  3052  185a 0d                 	!tx $0d
  3053  185b 00                 	!byte $00
  3054                          	
  3055                          monend					;BASIC goes at the next $100 boundary (65816.c loads it there)
  3056                          basicbase = (monend + $ff) & $ff00
  3057                          
