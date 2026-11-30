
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
    92                          x1crominit
    93  0000 4b                 	phk
    94  0001 ab                 	plb
    95  0002 c210               	rep #$10
    96                          	!rl
    97  0004 e220               	sep #$20
    98                          	!as
    99  0006 a21414             	ldx #initbanner
   100  0009 863d               	stx dpla
   101  000b a91c               	lda #$1c
   102  000d 853f               	sta dpla_h
   103  000f 22e8131c           	jsl l_prcoldpla
   104  0013 a24914             	ldx #initstring
   105  0016 863d               	stx dpla
   106  0018 22a8131c           	jsl l_prcdpla
   107  001c 4c0904             	jmp+2 monstart
   108                          
   109                          parse_setup
   110  001f a20004             	ldx #$0400
   111  0022 8637               	stx parseptr
   112  0024 a917               	lda #$17
   113  0026 8539               	sta parseptr_h
   114  0028 60                 	rts
   115                          	
   116                          	!zone parse_getchar
   117                          parse_getchar			;get char from inbuff, assumes 8 bit A, 16 bit X
   118  0029 a737               	lda [parseptr]
   119  002b 48                 	pha
   120  002c e637               	inc parseptr
   121  002e d006               	bne .local2
   122  0030 e638               	inc parseptr_m
   123  0032 d002               	bne .local2
   124  0034 e639               	inc parseptr_h
   125                          .local2
   126  0036 68                 	pla
   127  0037 60                 	rts
   128                          	
   129                          	!zone parse_addr
   130                          parse_addr				;see if user specified an address on line.
   131  0038 a900               	lda #$00
   132  003a 48                 	pha
   133  003b 48                 	pha					;make space for working value on the stack
   134  003c 8535               	sta monrange		;clear range flag
   135                          .throwaway
   136  003e 202900             	jsr+2 parse_getchar
   137  0041 c920               	cmp #' '
   138  0043 f0f9               	beq .throwaway		;throw away leading spaces
   139  0045 20a100             	jsr+2 parse_getnib2	;get first nibble. call 2nd entry point since we already have character
   140  0048 9051               	bcc .no				;didn't even get one hex character, so return false
   141  004a 8301               	sta 1,s				;save it on the stack for now
   142  004c 209e00             	jsr+2 parse_getnib	;get second nibble
   143  004f 9047               	bcc .yes			;if not hex then bail
   144  0051 48                 	pha
   145  0052 a302               	lda 2,s
   146  0054 0a                 	asl
   147  0055 0a                 	asl
   148  0056 0a                 	asl
   149  0057 0a                 	asl
   150  0058 0301               	ora 1,s
   151  005a 8302               	sta 2,s
   152  005c 68                 	pla					;add to stack
   153  005d 209e00             	jsr+2 parse_getnib	;get possible third nibble
   154  0060 9036               	bcc .yes
   155  0062 c230               	rep #$30			;we're dealing with a 16 bit value now
   156                          	!al
   157  0064 290f00             	and #$000f
   158  0067 48                 	pha
   159  0068 a303               	lda 3,s
   160  006a 0a                 	asl
   161  006b 0a                 	asl
   162  006c 0a                 	asl
   163  006d 0a                 	asl
   164  006e 0301               	ora 1,s
   165  0070 8303               	sta 3,s
   166  0072 68                 	pla
   167  0073 e220               	sep #$20
   168                          	!as
   169  0075 209e00             	jsr+2 parse_getnib
   170  0078 901e               	bcc .yes
   171  007a c230               	rep #$30
   172                          	!al
   173  007c 290f00             	and #$000f
   174  007f 48                 	pha
   175  0080 a303               	lda 3,s
   176  0082 0a                 	asl
   177  0083 0a                 	asl
   178  0084 0a                 	asl
   179  0085 0a                 	asl
   180  0086 0301               	ora 1,s
   181  0088 8303               	sta 3,s
   182  008a 68                 	pla
   183  008b e220               	sep #$20			;fall thru to yes on 4th nibble
   184                          	!as
   185  008d 202900             	jsr parse_getchar	;check to see if next char is a . so we can specify ranges
   186  0090 c92e               	cmp #'.'
   187  0092 d004               	bne .yes
   188  0094 a980               	lda #$80
   189  0096 8535               	sta monrange
   190                          .yes
   191  0098 7a                 	ply					;get 16 bit work address off of stack
   192  0099 38                 	sec					;got address, return
   193  009a 60                 	rts
   194                          .no
   195  009b 7a                 	ply					;clear stack
   196  009c 18                 	clc					;no address found, return
   197  009d 60                 	rts
   198                          parse_getnib
   199  009e 202900             	jsr parse_getchar
   200                          parse_getnib2			;enter here after we've thrown away leading spaces
   201  00a1 c920               	cmp #' '
   202  00a3 f021               	beq .outrng			;space = end of value
   203  00a5 c92e               	cmp #'.'
   204  00a7 d006               	bne .notrange
   205  00a9 a980               	lda #$80
   206  00ab 8535               	sta monrange		;this is the start of a range specification
   207  00ad 18                 	clc
   208  00ae 60                 	rts
   209                          .notrange
   210  00af c941               	cmp #$41
   211  00b1 900b               	bcc .outrnga
   212  00b3 c947               	cmp #$47
   213  00b5 b007               	bcs .outrnga
   214  00b7 38                 	sec
   215  00b8 e907               	sbc #$07			;in range of A-F
   216                          .success
   217  00ba 290f               	and #$0f
   218  00bc 38                 	sec
   219  00bd 60                 	rts
   220                          .outrnga				;test if 0-9
   221  00be c930               	cmp #$30
   222  00c0 9004               	bcc .outrng
   223  00c2 c93a               	cmp #$3a
   224  00c4 90f4               	bcc .success		;less than 3a, but >= 30, else fall thru to outrng
   225                          .outrng
   226  00c6 18                 	clc
   227  00c7 60                 	rts
   228                          	
   229                          prdumpaddr
   230  00c8 a53c               	lda mondump_h			;print long address
   231  00ca 202306             	jsr+2 prhex
   232  00cd a92f               	lda #'/'
   233  00cf 8f12fc1b           	sta IO_CON_CHAROUT
   234  00d3 8f13fc1b           	sta IO_CON_REGISTER
   235  00d7 a63a               	ldx mondump
   236  00d9 201906             	jsr+2 prhex16
   237  00dc a92d               	lda #'-'
   238  00de 8f12fc1b           	sta IO_CON_CHAROUT
   239  00e2 8f13fc1b           	sta IO_CON_REGISTER
   240  00e6 a920               	lda #' '
   241  00e8 8f12fc1b           	sta IO_CON_CHAROUT
   242  00ec 8f13fc1b           	sta IO_CON_REGISTER
   243  00f0 60                 	rts
   244                          	
   245                          adjdumpaddr					;add 8 to dump address
   246  00f1 c230               	rep #$30
   247                          	!al
   248  00f3 a53a               	lda mondump
   249  00f5 18                 	clc
   250  00f6 690800             	adc #$0008
   251  00f9 853a               	sta mondump
   252  00fb e220               	sep #$20
   253                          	!as
   254  00fd 08                 	php						;save carry state.. did we carry to the bank?
   255  00fe a53c               	lda mondump_h
   256  0100 6900               	adc #$00
   257  0102 853c               	sta mondump_h
   258  0104 28                 	plp
   259  0105 60                 	rts
   260                          
   261                          	!zone fpcmd
   262                          fphelp
   263  0106 a25316             	ldx #fphelpmsg
   264  0109 863d               	stx dpla
   265  010b a91c               	lda #$1c
   266  010d 853f               	sta dpla_h
   267  010f 22a8131c           	jsl l_prcdpla
   268  0113 4c2004             	jmp moncmd
   269                          fpcmd
   270  0116 202900             	jsr parse_getchar
   271  0119 c93f               	cmp #'?'
   272  011b f0e9               	beq fphelp
   273  011d c944               	cmp #'D'
   274  011f d003               	bne .fpcmd1
   275  0121 4c9902             	jmp fpdisp
   276                          .fpcmd1
   277  0124 c943               	cmp #'C'
   278  0126 d003               	bne .fpcmd2
   279  0128 4c7402             	jmp fploadconst
   280                          .fpcmd2
   281  012b c92a               	cmp #'*'
   282  012d d003               	bne .fpcmd6
   283  012f 4c0802             	jmp fpmultiply
   284                          .fpcmd6
   285  0132 c92f               	cmp #'/'
   286  0134 d003               	bne .fpcmd5
   287  0136 4c2302             	jmp fpdivide
   288                          .fpcmd5
   289  0139 c92b               	cmp #'+'
   290  013b d003               	bne .fpcmd4
   291  013d 4c3e02             	jmp fpadd
   292                          .fpcmd4
   293  0140 c92d               	cmp #'-'
   294  0142 d003               	bne .fpcmd3
   295  0144 4c5902             	jmp fpsubtract
   296                          .fpcmd3
   297  0147 c94e               	cmp #'N'
   298  0149 d003               	bne .fpcmdln
   299  014b 4cd201             	jmp fpln
   300                          .fpcmdln
   301  014e c945               	cmp #'E'
   302  0150 d003               	bne .fpcmdexp
   303  0152 4ced01             	jmp fpexp
   304                          .fpcmdexp
   305  0155 c949               	cmp #'I'
   306  0157 f043               	beq fpiload
   307  0159 c956               	cmp #'V'
   308  015b f05a               	beq fpisave
   309  015d 4cb403             	jmp monerror			;unrecognized FP command so fall thru to syntax error
   310                          
   311                          fpgetmask					;construct mask from size specifier, carry set if unregognized
   312  0160 202900             	jsr parse_getchar
   313  0163 c946               	cmp #'F'
   314  0165 d006               	bne .local1
   315  0167 a900               	lda #$00
   316  0169 8529               	sta fpmask				;set bits 5/7 of fp mask to 0
   317  016b 8016               	bra .local4
   318                          .local1
   319  016d c944               	cmp #'D'
   320  016f d006               	bne .local2
   321  0171 a980               	lda #$80				;bit 7=1, bit 5=0
   322  0173 8529               	sta fpmask
   323  0175 800c               	bra .local4
   324                          .local2
   325  0177 c945               	cmp #'E'
   326  0179 d006               	bne .local3
   327  017b a920               	lda #$20				;bit 7=0, bit 5=1
   328  017d 8529               	sta fpmask
   329  017f 8002               	bra .local4
   330                          .local3
   331  0181 38                 	sec						;unknown size
   332  0182 60                 	rts
   333                          .local4
   334  0183 18                 	clc
   335  0184 60                 	rts
   336                          	
   337                          fpgetregspec
   338  0185 202900             	jsr parse_getchar		;set fpregspec to 00 or 40 depending on register specified
   339  0188 c941               	cmp #'A'
   340  018a d004               	bne .localgrs1
   341  018c 6428               	stz fpregspec
   342  018e 8008               	bra .localgrs3
   343                          .localgrs1
   344  0190 c942               	cmp #'B'
   345  0192 d006               	bne .localgrs4
   346  0194 a940               	lda #$40
   347  0196 8528               	sta fpregspec
   348                          .localgrs3
   349  0198 18                 	clc
   350  0199 60                 	rts
   351                          .localgrs4
   352  019a 38                 	sec
   353  019b 60                 	rts
   354                          
   355                          fpiload
   356  019c 206001             	jsr fpgetmask
   357  019f 9003               	bcc .fpil1
   358  01a1 4cb403             	jmp monerror
   359                          .fpil1
   360  01a4 208501             	jsr fpgetregspec
   361  01a7 9003               	bcc .fpil2
   362  01a9 4cb403             	jmp monerror
   363                          .fpil2
   364  01ac a529               	lda fpmask
   365  01ae 0528               	ora fpregspec
   366  01b0 8f47fc1b           	sta IO_FP_ILOAD
   367  01b4 4c2004             	jmp moncmd
   368                          
   369                          fpisave
   370  01b7 206001             	jsr fpgetmask
   371  01ba 9003               	bcc .fpis1
   372  01bc 4cb403             	jmp monerror
   373                          .fpis1
   374  01bf 208501             	jsr fpgetregspec
   375  01c2 9003               	bcc .fpis2
   376  01c4 4cb403             	jmp monerror
   377                          .fpis2
   378  01c7 a529               	lda fpmask
   379  01c9 0528               	ora fpregspec
   380  01cb 8f48fc1b           	sta IO_FP_ISAVE
   381  01cf 4c2004             	jmp moncmd
   382                          
   383                          fpln
   384  01d2 206001             	jsr fpgetmask
   385  01d5 9003               	bcc .fpln1
   386  01d7 4cb403             	jmp monerror
   387                          .fpln1
   388  01da 208501             	jsr fpgetregspec
   389  01dd 9003               	bcc .fpln2
   390  01df 4cb403             	jmp monerror
   391                          .fpln2
   392  01e2 a529               	lda fpmask
   393  01e4 0528               	ora fpregspec
   394  01e6 8f46fc1b           	sta IO_FP_LN
   395  01ea 4c2004             	jmp moncmd
   396                          
   397                          fpexp
   398  01ed 206001             	jsr fpgetmask
   399  01f0 9003               	bcc .fpexp1
   400  01f2 4cb403             	jmp monerror
   401                          .fpexp1
   402  01f5 208501             	jsr fpgetregspec
   403  01f8 9003               	bcc .fpexp2
   404  01fa 4cb403             	jmp monerror
   405                          .fpexp2
   406  01fd a529               	lda fpmask
   407  01ff 0528               	ora fpregspec
   408  0201 8f49fc1b           	sta IO_FP_EXP
   409  0205 4c2004             	jmp moncmd
   410                          
   411                          fpmultiply
   412  0208 206001             	jsr fpgetmask
   413  020b 9003               	bcc .fpmultiply1
   414  020d 4cb403             	jmp monerror
   415                          .fpmultiply1
   416  0210 208501             	jsr fpgetregspec
   417  0213 9003               	bcc .fpmultiply2
   418  0215 4cb403             	jmp monerror
   419                          .fpmultiply2
   420  0218 a529               	lda fpmask
   421  021a 0528               	ora fpregspec
   422  021c 8f42fc1b           	sta IO_FP_MULTIPLY
   423  0220 4c2004             	jmp moncmd
   424                          	
   425                          fpdivide
   426  0223 206001             	jsr fpgetmask
   427  0226 9003               	bcc .fpdivide1
   428  0228 4cb403             	jmp monerror
   429                          .fpdivide1
   430  022b 208501             	jsr fpgetregspec
   431  022e 9003               	bcc .fpdivide2
   432  0230 4cb403             	jmp monerror
   433                          .fpdivide2
   434  0233 a529               	lda fpmask
   435  0235 0528               	ora fpregspec
   436  0237 8f43fc1b           	sta IO_FP_DIVIDE
   437  023b 4c2004             	jmp moncmd
   438                          	
   439                          fpadd
   440  023e 206001             	jsr fpgetmask
   441  0241 9003               	bcc .fpadd1
   442  0243 4cb403             	jmp monerror
   443                          .fpadd1
   444  0246 208501             	jsr fpgetregspec
   445  0249 9003               	bcc .fpadd2
   446  024b 4cb403             	jmp monerror
   447                          .fpadd2
   448  024e a529               	lda fpmask
   449  0250 0528               	ora fpregspec
   450  0252 8f44fc1b           	sta IO_FP_ADD
   451  0256 4c2004             	jmp moncmd
   452                          	
   453                          fpsubtract
   454  0259 206001             	jsr fpgetmask
   455  025c 9003               	bcc .fpsubtract1
   456  025e 4cb403             	jmp monerror
   457                          .fpsubtract1
   458  0261 208501             	jsr fpgetregspec
   459  0264 9003               	bcc .fpsubtract2
   460  0266 4cb403             	jmp monerror
   461                          .fpsubtract2
   462  0269 a529               	lda fpmask
   463  026b 0528               	ora fpregspec
   464  026d 8f45fc1b           	sta IO_FP_SUBTRACT
   465  0271 4c2004             	jmp moncmd
   466                          	
   467                          fploadconst
   468  0274 206001             	jsr fpgetmask
   469  0277 9003               	bcc .fploadconst1
   470  0279 4cb403             	jmp monerror
   471                          .fploadconst1
   472  027c 208501             	jsr fpgetregspec
   473  027f 9003               	bcc .fploadconst2
   474  0281 4cb403             	jmp monerror
   475                          .fploadconst2
   476  0284 203800             	jsr parse_addr			;get const specifier
   477  0287 c230               	rep #$30
   478  0289 98                 	tya
   479  028a e220               	sep #$20
   480  028c 291f               	and #$1f				;we're only interested in values 0-31
   481  028e 0529               	ora fpmask
   482  0290 0528               	ora fpregspec
   483  0292 8f40fc1b           	sta IO_FP_INIT_CONSTANT
   484  0296 4c2004             	jmp moncmd
   485                          
   486                          fpdisp
   487  0299 206001             	jsr fpgetmask
   488  029c 9022               	bcc fpdisp2
   489  029e 4cb403             	jmp monerror
   490                          fpfacctxt
   491  02a1 464143433a20       	!tx "FACC: "
   492  02a7 00                 	!byte $00
   493                          fpfargtxt
   494  02a8 464152473a20       	!tx "FARG: "
   495  02ae 00                 	!byte $00
   496                          fpcondtxt
   497  02af 4650434f4e443a20   	!tx "FPCOND: "
   498  02b7 00                 	!byte $00
   499                          fpinttxt
   500  02b8 4650494e543a20     	!tx "FPINT: "
   501  02bf 00                 	!byte $00
   502                          fpdisp2
   503  02c0 a2a102             	ldx #fpfacctxt			;print FACC: tag
   504  02c3 863d               	stx dpla
   505  02c5 a91c               	lda #$1c
   506  02c7 853f               	sta dpla_h
   507  02c9 22a8131c           	jsl l_prcdpla
   508  02cd a20900             	ldx #9
   509  02d0 a529               	lda fpmask
   510  02d2 2920               	and #$20
   511  02d4 d00c               	bne .facchex			;bit 5 set, so fall through and print 10 bytes
   512  02d6 a20700             	ldx #7
   513  02d9 a529               	lda fpmask
   514  02db 2980               	and #$80
   515  02dd d003               	bne .facchex			;bit 5 clear, but bit 7 set, print 8 bytes
   516  02df a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   517                          .facchex					;print X number of hex bytes in reverse order
   518  02e2 bfe0fc1b           	lda FPACCUMULATOR,x
   519  02e6 202306             	jsr+2 prhex
   520  02e9 ca                 	dex
   521  02ea 10f6               	bpl .facchex
   522  02ec a529               	lda fpmask
   523  02ee 8f41fc1b           	sta IO_FP_TO_ASCII
   524  02f2 a92f               	lda #'/'
   525  02f4 8f12fc1b           	sta IO_CON_CHAROUT
   526  02f8 8f13fc1b           	sta IO_CON_REGISTER
   527  02fc a2c0fc             	ldx #FPASCII_LO16
   528  02ff 863d               	stx dpla
   529  0301 a91b               	lda #$1b
   530  0303 853f               	sta dpla_h
   531  0305 22a8131c           	jsl l_prcdpla
   532  0309 8f17fc1b           	sta IO_CON_CR
   533                          	
   534  030d a2a802             	ldx #fpfargtxt			;print FARG: tag
   535  0310 863d               	stx dpla
   536  0312 a91c               	lda #$1c
   537  0314 853f               	sta dpla_h
   538  0316 22a8131c           	jsl l_prcdpla
   539  031a a20900             	ldx #9
   540  031d a529               	lda fpmask
   541  031f 2920               	and #$20
   542  0321 d00c               	bne .farghex			;bit 5 set, so fall through and print 10 bytes
   543  0323 a20700             	ldx #7
   544  0326 a529               	lda fpmask
   545  0328 2980               	and #$80
   546  032a d003               	bne .farghex			;bit 5 clear, but bit 7 set, print 8 bytes
   547  032c a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   548                          .farghex					;print X number of hex bytes in reverse order
   549  032f bff0fc1b           	lda FPARGUMENT,x
   550  0333 202306             	jsr+2 prhex
   551  0336 ca                 	dex
   552  0337 10f6               	bpl .farghex
   553  0339 a529               	lda fpmask
   554  033b 0940               	ora #$40				;select FARG this time
   555  033d 8f41fc1b           	sta IO_FP_TO_ASCII
   556  0341 a92f               	lda #'/'
   557  0343 8f12fc1b           	sta IO_CON_CHAROUT
   558  0347 8f13fc1b           	sta IO_CON_REGISTER
   559  034b a2c0fc             	ldx #FPASCII_LO16
   560  034e 863d               	stx dpla
   561  0350 a91b               	lda #$1b
   562  0352 853f               	sta dpla_h
   563  0354 22a8131c           	jsl l_prcdpla
   564  0358 8f17fc1b           	sta IO_CON_CR
   565                          	
   566  035c a2af02             	ldx #fpcondtxt			;print FPCOND: tag
   567  035f 863d               	stx dpla
   568  0361 a91c               	lda #$1c
   569  0363 853f               	sta dpla_h
   570  0365 22a8131c           	jsl l_prcdpla
   571  0369 a920               	lda #' '
   572  036b 8f12fc1b           	sta IO_CON_CHAROUT
   573  036f 8f13fc1b           	sta IO_CON_REGISTER
   574  0373 afbffc1b           	lda FPCOND
   575  0377 202306             	jsr+2 prhex
   576  037a 8f17fc1b           	sta IO_CON_CR
   577                          	
   578  037e a2b802             	ldx #fpinttxt			;print FPINT tab
   579  0381 863d               	stx dpla
   580  0383 a91c               	lda #$1c
   581  0385 853f               	sta dpla_h
   582  0387 22a8131c           	jsl l_prcdpla
   583  038b a920               	lda #' '
   584  038d 8f12fc1b           	sta IO_CON_CHAROUT
   585  0391 8f13fc1b           	sta IO_CON_REGISTER
   586  0395 a20700             	ldx #7
   587                          .fpdisp3
   588  0398 bfd8fc1b           	lda FPINT,x
   589  039c 202306             	jsr+2 prhex
   590  039f ca                 	dex
   591  03a0 10f6               	bpl .fpdisp3
   592  03a2 8f17fc1b           	sta IO_CON_CR
   593                          	
   594  03a6 4c2004             	jmp moncmd
   595                          	
   596                          bankcmd
   597  03a9 203800             	jsr parse_addr
   598  03ac 9006               	bcc monerror
   599  03ae 98                 	tya
   600  03af 853c               	sta mondump_h
   601  03b1 4c2004             	jmp moncmd
   602                          monerror
   603  03b4 a2c403             	ldx #monsynerr
   604  03b7 863d               	stx dpla
   605  03b9 a91c               	lda #$1c
   606  03bb 853f               	sta dpla_h
   607  03bd 22a8131c           	jsl l_prcdpla
   608  03c1 4c2004             	jmp moncmd
   609                          monsynerr
   610  03c4 53796e7461782065...	!tx "Syntax error!"
   611  03d1 0d00               	!byte $0d, $00
   612                          
   613                          colorcmd
   614  03d3 203800             	jsr parse_addr
   615  03d6 90dc               	bcc monerror
   616  03d8 98                 	tya
   617  03d9 8f11fc1b           	sta IO_CON_COLOR
   618  03dd 4c2004             	jmp moncmd
   619                          	
   620                          modecmd
   621  03e0 203800             	jsr parse_addr
   622  03e3 90cf               	bcc monerror
   623  03e5 98                 	tya
   624  03e6 c908               	cmp #$08
   625  03e8 90ca               	bcc monerror
   626  03ea c90a               	cmp #$0a
   627  03ec b0c6               	bcs monerror
   628  03ee 8f20fc1b           	sta IO_VIDMODE
   629  03f2 a900               	lda #$00
   630  03f4 8f14fc1b           	sta IO_CON_CURSORH
   631  03f8 8f15fc1b           	sta IO_CON_CURSORV
   632  03fc a920               	lda #$20
   633  03fe 8f12fc1b           	sta IO_CON_CHAROUT
   634  0402 8f10fc1b           	sta IO_CON_CLS
   635  0406 4c2004             	jmp moncmd
   636                          	
   637                          monstart				;main entry point for system monitor
   638  0409 4b                 	phk
   639  040a ab                 	plb
   640  040b c210               	rep #$10
   641                          	!rl
   642  040d e220               	sep #$20
   643                          	!as
   644  040f a20000             	ldx #$0000
   645  0412 863a               	stx mondump
   646  0414 a91c               	lda #$1c
   647  0416 853c               	sta mondump_h
   648  0418 a944               	lda #'D'
   649  041a 8536               	sta monlast
   650  041c 642d               	stz alarge			;disassemble/assemble immediates as 8 bit until REP says otherwise
   651  041e 642e               	stz xlarge
   652                          	
   653                          	!zone moncmd
   654                          moncmd
   655  0420 a92a               	lda #promptchar
   656  0422 8f12fc1b           	sta IO_CON_CHAROUT
   657  0426 8f13fc1b           	sta IO_CON_REGISTER
   658  042a 2226131c           	jsl l_getline
   659  042e 2204131c           	jsl l_ucline
   660  0432 201f00             	jsr parse_setup
   661  0435 202900             	jsr parse_getchar
   662                          .local3
   663  0438 c951               	cmp #'Q'
   664  043a f070               	beq haltcmd
   665  043c c944               	cmp #'D'
   666  043e d003               	bne .local4
   667  0440 4c6805             	jmp+2 dumpcmd
   668                          .local4
   669  0443 c90d               	cmp #$0d
   670  0445 d008               	bne .local2
   671  0447 a536               	lda monlast			;recall previously executed command
   672  0449 c920               	cmp #$20			;make sure it isn't a control character
   673  044b b0eb               	bcs .local3			;and retry it
   674  044d 80d1               	bra moncmd			;else recycle and try a new command
   675                          .local2
   676  044f c941               	cmp #'A'
   677  0451 f07f               	beq asciidumpcmd
   678  0453 c942               	cmp #'B'
   679  0455 d003               	bne .local5
   680  0457 4ca903             	jmp+2 bankcmd
   681                          .local5
   682  045a c943               	cmp #'C'
   683  045c d003               	bne .local6
   684  045e 4cd303             	jmp+2 colorcmd
   685                          .local6
   686  0461 c94d               	cmp #'M'
   687  0463 d003               	bne .local7
   688  0465 4ce003             	jmp+2 modecmd
   689                          .local7
   690  0468 c945               	cmp #'E'
   691  046a d003               	bne .local8
   692  046c 4c4306             	jmp+2 entercmd
   693                          .local8
   694  046f c94c               	cmp #'L'
   695  0471 d003               	bne .local9
   696  0473 4c7106             	jmp+2 listcmd
   697                          .local9
   698  0476 c93f               	cmp #'?'
   699  0478 f022               	beq helpcmd
   700  047a c946               	cmp #'F'
   701  047c f018               	beq .localfp
   702  047e c947               	cmp #'G'
   703  0480 d003               	bne .local10
   704  0482 4c690f             	jmp gocmd
   705                          .local10
   706  0485 c921               	cmp #'!'
   707  0487 d003               	bne .local11
   708  0489 4c4f10             	jmp asmcmd
   709                          .local11
   710  048c c957               	cmp #'W'
   711  048e d003               	bne .local12
   712  0490 4ce70f             	jmp widthcmd
   713                          .local12
   714  0493 4c2004             	jmp moncmd
   715                          .localfp
   716  0496 201601             	jsr fpcmd
   717  0499 4c2004             	jmp moncmd
   718                          	
   719                          helpcmd
   720  049c a25c14             	ldx #helpmsg
   721  049f 863d               	stx dpla
   722  04a1 a91c               	lda #$1c
   723  04a3 853f               	sta dpla_h
   724  04a5 22a8131c           	jsl l_prcdpla
   725  04a9 4c2004             	jmp moncmd
   726                          	
   727                          haltcmd
   728  04ac a2ba04             	ldx #haltmsg
   729  04af 863d               	stx dpla
   730  04b1 a91c               	lda #$1c
   731  04b3 853f               	sta dpla_h
   732  04b5 22a8131c           	jsl l_prcdpla
   733  04b9 db                 	stp
   734                          haltmsg
   735  04ba 48616c74696e6720...	!tx "Halting 65816 engine.."
   736  04d0 0d00               	!byte $0d,$00
   737                          	
   738                          	!zone asciidumpcmd
   739                          asciidumpcmd
   740  04d2 8536               	sta monlast
   741  04d4 203800             	jsr parse_addr
   742  04d7 9021               	bcc .local3
   743  04d9 843a               	sty mondump
   744  04db 8433               	sty rangehigh
   745  04dd 2435               	bit monrange			;user asking for a range?
   746  04df 1019               	bpl .local3
   747  04e1 203800             	jsr parse_addr			;get the remaining half of the range
   748  04e4 8433               	sty rangehigh
   749  04e6 a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   750  04e8 8535               	sta monrange
   751  04ea a433               	ldy rangehigh
   752  04ec d003               	bne .local6
   753  04ee 4cb403             	jmp+2 monerror			;top of range can't be zero
   754                          .local6
   755  04f1 a43a               	ldy mondump
   756  04f3 c433               	cpy rangehigh
   757  04f5 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   758  04f7 4cb403             	jmp+2 monerror
   759                          .local3
   760  04fa 20c800             	jsr prdumpaddr
   761  04fd a00000             	ldy #$0000
   762                          .local2
   763  0500 b73a               	lda [mondump],y
   764  0502 c920               	cmp #$20
   765  0504 b002               	bcs .local4
   766  0506 a92e               	lda #'.'				;substitute control character with a period
   767                          .local4
   768  0508 8f12fc1b           	sta IO_CON_CHAROUT
   769  050c 8f13fc1b           	sta IO_CON_REGISTER
   770  0510 c8                 	iny
   771  0511 af20fc1b           	lda IO_VIDMODE
   772  0515 c909               	cmp #$09
   773  0517 d007               	bne .lores1
   774  0519 c04000             	cpy #$0040
   775  051c d0e2               	bne .local2
   776  051e 8005               	bra .lores2
   777                          .lores1
   778  0520 c01000             	cpy #$0010
   779  0523 d0db               	bne .local2
   780                          .lores2
   781  0525 8f17fc1b           	sta IO_CON_CR
   782  0529 20f100             	jsr adjdumpaddr
   783  052c b035               	bcs .local5				;carry to bank, exit even if we're processing a range
   784  052e 20f100             	jsr adjdumpaddr
   785  0531 b030               	bcs .local5	
   786  0533 af20fc1b           	lda IO_VIDMODE
   787  0537 c909               	cmp #$09
   788  0539 d01e               	bne .lores3
   789  053b 20f100             	jsr adjdumpaddr
   790  053e b023               	bcs .local5	
   791  0540 20f100             	jsr adjdumpaddr
   792  0543 b01e               	bcs .local5	
   793  0545 20f100             	jsr adjdumpaddr
   794  0548 b019               	bcs .local5	
   795  054a 20f100             	jsr adjdumpaddr
   796  054d b014               	bcs .local5	
   797  054f 20f100             	jsr adjdumpaddr
   798  0552 b00f               	bcs .local5	
   799  0554 20f100             	jsr adjdumpaddr
   800  0557 b00a               	bcs .local5	
   801                          .lores3
   802  0559 2435               	bit monrange			;ranges on?
   803  055b 1006               	bpl .local5
   804  055d a433               	ldy rangehigh
   805  055f c43a               	cpy mondump
   806  0561 b097               	bcs .local3
   807                          .local5
   808  0563 6435               	stz monrange
   809  0565 4c2004             	jmp moncmd
   810                          	
   811                          	!zone dumpcmd
   812                          dumpcmd
   813  0568 8536               	sta monlast
   814  056a 203800             	jsr parse_addr
   815  056d 9021               	bcc .local3
   816  056f 843a               	sty mondump				;if address was specified, store 16 bit y at low 16 bits of mondump address
   817  0571 8433               	sty rangehigh
   818  0573 2435               	bit monrange			;user asking for a range?
   819  0575 1019               	bpl .local3
   820  0577 203800             	jsr parse_addr			;get the remaining half of the range
   821  057a 8433               	sty rangehigh
   822  057c a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   823  057e 8535               	sta monrange
   824  0580 a433               	ldy rangehigh
   825  0582 d003               	bne .local6
   826  0584 4cb403             	jmp+2 monerror			;top of range can't be zero
   827                          .local6
   828  0587 a43a               	ldy mondump
   829  0589 c433               	cpy rangehigh
   830  058b 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   831  058d 4cb403             	jmp+2 monerror
   832                          .local3
   833  0590 20c800             	jsr prdumpaddr
   834  0593 a00000             	ldy #$0000
   835                          .local2
   836  0596 b73a               	lda [mondump],y
   837  0598 202306             	jsr+2 prhex
   838  059b a920               	lda #' '
   839  059d 8f12fc1b           	sta IO_CON_CHAROUT
   840  05a1 8f13fc1b           	sta IO_CON_REGISTER
   841  05a5 c8                 	iny
   842  05a6 af20fc1b           	lda IO_VIDMODE
   843  05aa c909               	cmp #$09
   844  05ac d03e               	bne .lores1
   845  05ae c01000             	cpy #$0010
   846  05b1 d0e3               	bne .local2
   847  05b3 a920               	lda #' '
   848  05b5 8f12fc1b           	sta IO_CON_CHAROUT
   849  05b9 8f13fc1b           	sta IO_CON_REGISTER
   850  05bd a92d               	lda #'-'
   851  05bf 8f12fc1b           	sta IO_CON_CHAROUT
   852  05c3 8f13fc1b           	sta IO_CON_REGISTER
   853  05c7 a920               	lda #' '
   854  05c9 8f12fc1b           	sta IO_CON_CHAROUT
   855  05cd 8f13fc1b           	sta IO_CON_REGISTER
   856  05d1 a00000             	ldy #$0000				;print 16 bytes as ASCII... bonus when in mode 9!
   857                          .asc2
   858  05d4 b73a               	lda [mondump],y
   859  05d6 c920               	cmp #$20
   860  05d8 b002               	bcs .asc4
   861  05da a92e               	lda #'.'				;substitute control character with a period
   862                          .asc4
   863  05dc 8f12fc1b           	sta IO_CON_CHAROUT
   864  05e0 8f13fc1b           	sta IO_CON_REGISTER
   865  05e4 c8                 	iny
   866  05e5 c01000             	cpy #$0010
   867  05e8 d0ea               	bne .asc2
   868  05ea 8005               	bra .lores2
   869                          .lores1
   870  05ec c00800             	cpy #$0008
   871  05ef d0a5               	bne .local2
   872                          .lores2
   873  05f1 8f17fc1b           	sta IO_CON_CR
   874  05f5 20f100             	jsr adjdumpaddr
   875  05f8 b01a               	bcs .local5				;carry to bank, exit even if we're processing a range
   876  05fa af20fc1b           	lda IO_VIDMODE
   877  05fe c909               	cmp #$09
   878  0600 d005               	bne .lores3
   879  0602 20f100             	jsr adjdumpaddr
   880  0605 b00d               	bcs .local5
   881                          .lores3
   882  0607 2435               	bit monrange			;ranges on?
   883  0609 1009               	bpl .local5
   884  060b a433               	ldy rangehigh
   885  060d c43a               	cpy mondump
   886  060f 9003               	bcc .local5
   887  0611 4c9005             	jmp+2 .local3
   888                          .local5
   889  0614 6435               	stz monrange
   890  0616 4c2004             	jmp moncmd
   891                          	
   892                          prhex16
   893  0619 c230               	rep #$30
   894  061b 8a                 	txa
   895  061c e220               	sep #$20
   896  061e eb                 	xba
   897  061f 202306             	jsr+2 prhex
   898  0622 eb                 	xba
   899                          prhex
   900  0623 48                 	pha
   901  0624 4a                 	lsr
   902  0625 4a                 	lsr
   903  0626 4a                 	lsr
   904  0627 4a                 	lsr
   905  0628 202e06             	jsr+2 prhexnib
   906  062b 68                 	pla
   907  062c 290f               	and #$0f
   908                          prhexnib
   909  062e 0930               	ora #$30
   910  0630 c93a               	cmp #$3a
   911  0632 9003               	bcc prhexnofix
   912  0634 18                 	clc
   913  0635 6907               	adc #$07
   914                          prhexnofix
   915  0637 8f12fc1b           	sta IO_CON_CHAROUT
   916  063b 8f13fc1b           	sta IO_CON_REGISTER
   917  063f 60                 	rts
   918                          
   919                          	!zone entercmd
   920                          .local1
   921  0640 4cb403             	jmp monerror
   922                          entercmd
   923  0643 203800             	jsr parse_addr
   924  0646 90f8               	bcc .local1			;address is mandatory
   925  0648 2435               	bit monrange
   926  064a 30f4               	bmi .local1			;ranges not allowed
   927  064c 8430               	sty enterbytes
   928  064e a53c               	lda mondump_h
   929  0650 8532               	sta enterbytes_h	;retrieve bank from mondump
   930                          .local2
   931  0652 203800             	jsr parse_addr		;start grabbing bytes
   932  0655 9017               	bcc .enterdone
   933  0657 2435               	bit monrange
   934  0659 30e5               	bmi .local1			;stop that happening here too
   935  065b c230               	rep #$30
   936  065d 98                 	tya
   937  065e e220               	sep #$20			;get low byte of parsed address into A
   938  0660 8730               	sta [enterbytes]
   939  0662 e630               	inc enterbytes
   940  0664 d006               	bne .local3
   941  0666 e631               	inc enterbytes_m
   942  0668 d002               	bne .local3
   943  066a e632               	inc enterbytes_h
   944                          .local3
   945  066c 80e4               	bra .local2
   946                          .enterdone
   947  066e 4c2004             	jmp moncmd
   948                          	
   949                          	!zone listcmd
   950                          listcmd
   951  0671 200c0f             	jsr gethex24
   952  0674 9003               	bcc .listmany				;address is optional (6 digits sets the bank too)
   953  0676 205a0f             	jsr setaddr
   954                          .listmany
   955  0679 af20fc1b           	lda IO_VIDMODE
   956  067d c909               	cmp #$09
   957  067f d005               	bne .listmany1
   958  0681 a22000             	ldx #32
   959  0684 8003               	bra .listmany2
   960                          .listmany1
   961  0686 a20f00             	ldx #15
   962                          .listmany2
   963  0689 da                 	phx
   964  068a 209406             	jsr+2 .listsingle
   965  068d fa                 	plx
   966  068e ca                 	dex
   967  068f d0f8               	bne .listmany2
   968  0691 4c2004             	jmp moncmd
   969                          listone					;(the assembler lists through here too)
   970                          .listsingle
   971  0694 a00000             	ldy #$0000
   972  0697 20c800             	jsr prdumpaddr
   973  069a a73a               	lda [mondump]			;follow REP/SEP so immediates have the right size
   974  069c c9c2               	cmp #$c2
   975  069e f017               	beq .trrep
   976  06a0 c9e2               	cmp #$e2
   977  06a2 d02a               	bne .trdone
   978  06a4 a00100             	ldy #$0001
   979  06a7 b73a               	lda [mondump],y
   980  06a9 8920               	bit #$20
   981  06ab f002               	beq .trs1
   982  06ad 642d               	stz alarge
   983                          .trs1
   984  06af 8910               	bit #$10
   985  06b1 f01b               	beq .trdone
   986  06b3 642e               	stz xlarge
   987  06b5 8017               	bra .trdone
   988                          .trrep
   989  06b7 a00100             	ldy #$0001
   990  06ba b73a               	lda [mondump],y
   991  06bc aa                 	tax
   992  06bd 2920               	and #$20
   993  06bf f004               	beq .trr1
   994  06c1 a980               	lda #$80
   995  06c3 852d               	sta alarge
   996                          .trr1
   997  06c5 8a                 	txa
   998  06c6 2910               	and #$10
   999  06c8 f004               	beq .trdone
  1000  06ca a980               	lda #$80
  1001  06cc 852e               	sta xlarge
  1002                          .trdone
  1003  06ce a900               	lda #$00
  1004  06d0 eb                 	xba					;clear B
  1005  06d1 a73a               	lda [mondump]				;get opcode
  1006  06d3 48                 	pha					;save opcode
  1007  06d4 aa                 	tax
  1008  06d5 bd7e0b             	lda mnemlenmode,x
  1009  06d8 4a                 	lsr
  1010  06d9 4a                 	lsr
  1011  06da 4a                 	lsr
  1012  06db 4a                 	lsr
  1013  06dc 4a                 	lsr					;isolage opcode len
  1014  06dd 852f               	sta scratch1
  1015  06df a73a               	lda [mondump]
  1016  06e1 201f0b             	jsr+2 is816
  1017  06e4 a52f               	lda scratch1
  1018  06e6 aa                 	tax
  1019  06e7 a00000             	ldy #$0000
  1020                          .nextbyte
  1021  06ea b73a               	lda [mondump],y
  1022  06ec 202306             	jsr prhex			;print hex
  1023  06ef a920               	lda #' '
  1024  06f1 8f12fc1b           	sta IO_CON_CHAROUT
  1025  06f5 8f13fc1b           	sta IO_CON_REGISTER	;print space
  1026  06f9 c8                 	iny
  1027  06fa ca                 	dex
  1028  06fb d0ed               	bne .nextbyte
  1029  06fd a920               	lda #' '
  1030  06ff 20d70e             	jsr prch			;(a gap where the cursor can't be moved)
  1031  0702 a916               	lda #$16
  1032  0704 8f14fc1b           	sta IO_CON_CURSORH	;tab over
  1033  0708 68                 	pla					;get opcode back
  1034  0709 aa                 	tax
  1035  070a bd7e0c             	lda mnemlist,x
  1036  070d 8530               	sta enterbytes
  1037  070f 6431               	stz enterbytes_m	;save for 16 bit add
  1038  0711 da                 	phx					;stash our opcode
  1039  0712 c230               	rep #$30
  1040                          	!al
  1041  0714 29ff00             	and #$00ff			;switch to 16 bits, clear top
  1042  0717 0a                 	asl
  1043  0718 18                 	clc
  1044  0719 6530               	adc enterbytes		;multiply by 3
  1045  071b aa                 	tax
  1046  071c e220               	sep #$20
  1047                          	!as
  1048  071e bd7e0d             	lda mnems, x
  1049  0721 8f12fc1b           	sta IO_CON_CHAROUT
  1050  0725 8f13fc1b           	sta IO_CON_REGISTER
  1051  0729 e8                 	inx
  1052  072a bd7e0d             	lda mnems, x
  1053  072d 8f12fc1b           	sta IO_CON_CHAROUT
  1054  0731 8f13fc1b           	sta IO_CON_REGISTER
  1055  0735 e8                 	inx
  1056  0736 bd7e0d             	lda mnems, x
  1057  0739 8f12fc1b           	sta IO_CON_CHAROUT
  1058  073d 8f13fc1b           	sta IO_CON_REGISTER
  1059  0741 a920               	lda #' '
  1060  0743 8f12fc1b           	sta IO_CON_CHAROUT
  1061  0747 8f13fc1b           	sta IO_CON_REGISTER
  1062  074b fa                 	plx					;get our opcode back in index
  1063  074c a900               	lda #$00
  1064  074e eb                 	xba					;clear top byte of A if it's dirty
  1065  074f bd7e0b             	lda mnemlenmode,x
  1066  0752 291f               	and #$1f			;isolate the addressing mode
  1067  0754 0a                 	asl					;multiply by two
  1068  0755 aa                 	tax
  1069  0756 fc500b             	jsr (listamod,x)
  1070  0759 af20fc1b           	lda IO_VIDMODE
  1071  075d c909               	cmp #$09
  1072  075f d02b               	bne .fixup1
  1073  0761 a920               	lda #' '
  1074  0763 20d70e             	jsr prch
  1075  0766 20d70e             	jsr prch			;(a gap where the cursor can't be moved, like tconsole)
  1076  0769 a925               	lda #$25
  1077  076b 8f14fc1b           	sta IO_CON_CURSORH		;tab over and print our bytes as ASCII in 80 column mode
  1078  076f e230               	sep #$30				;8 bit indexes here
  1079                          	!rs
  1080  0771 a000               	ldy #$00				;print disassembly bytes as ASCII... bonus when in mode 9!
  1081                          .asc2
  1082  0773 b73a               	lda [mondump],y
  1083  0775 c920               	cmp #$20
  1084  0777 9004               	bcc .asc3
  1085  0779 c97f               	cmp #$7f
  1086  077b 9002               	bcc .asc4
  1087                          .asc3
  1088  077d a92e               	lda #'.'				;substitute control and high characters with a period
  1089                          .asc4
  1090  077f 8f12fc1b           	sta IO_CON_CHAROUT
  1091  0783 8f13fc1b           	sta IO_CON_REGISTER
  1092  0787 c8                 	iny
  1093  0788 c42f               	cpy scratch1
  1094  078a d0e7               	bne .asc2
  1095                          .fixup1
  1096  078c c210               	rep #$10
  1097                          	!rl
  1098  078e 8f17fc1b           	sta IO_CON_CR
  1099                          .fixup
  1100  0792 a52f               	lda scratch1		;get our fixup
  1101  0794 18                 	clc
  1102  0795 653a               	adc mondump
  1103  0797 853a               	sta mondump
  1104  0799 a53b               	lda mondump_m
  1105  079b 6900               	adc #$00
  1106  079d 853b               	sta mondump_m
  1107  079f a53c               	lda mondump_h
  1108  07a1 6900               	adc #$00
  1109  07a3 853c               	sta mondump_h
  1110                          .goback
  1111  07a5 60                 	rts
  1112                          
  1113                          amod0
  1114  07a6 a924               	lda #'$'
  1115  07a8 8f12fc1b           	sta IO_CON_CHAROUT
  1116  07ac 8f13fc1b           	sta IO_CON_REGISTER
  1117  07b0 a00100             	ldy #$0001
  1118  07b3 b73a               	lda [mondump],y
  1119  07b5 202306             	jsr prhex
  1120  07b8 60                 	rts
  1121                          amod1
  1122  07b9 a928               	lda #'('
  1123  07bb 8f12fc1b           	sta IO_CON_CHAROUT
  1124  07bf 8f13fc1b           	sta IO_CON_REGISTER
  1125  07c3 a924               	lda #'$'
  1126  07c5 8f12fc1b           	sta IO_CON_CHAROUT
  1127  07c9 8f13fc1b           	sta IO_CON_REGISTER
  1128  07cd a00100             	ldy #$0001
  1129  07d0 b73a               	lda [mondump],y
  1130  07d2 202306             	jsr prhex
  1131  07d5 a92c               	lda #','
  1132  07d7 8f12fc1b           	sta IO_CON_CHAROUT
  1133  07db 8f13fc1b           	sta IO_CON_REGISTER
  1134  07df a958               	lda #'X'
  1135  07e1 8f12fc1b           	sta IO_CON_CHAROUT
  1136  07e5 8f13fc1b           	sta IO_CON_REGISTER
  1137  07e9 a929               	lda #')'
  1138  07eb 8f12fc1b           	sta IO_CON_CHAROUT
  1139  07ef 8f13fc1b           	sta IO_CON_REGISTER
  1140  07f3 60                 	rts
  1141                          amod2
  1142  07f4 a00100             	ldy #$0001
  1143  07f7 b73a               	lda [mondump],y
  1144  07f9 202306             	jsr prhex
  1145  07fc a92c               	lda #','
  1146  07fe 8f12fc1b           	sta IO_CON_CHAROUT
  1147  0802 8f13fc1b           	sta IO_CON_REGISTER
  1148  0806 a953               	lda #'S'
  1149  0808 8f12fc1b           	sta IO_CON_CHAROUT
  1150  080c 8f13fc1b           	sta IO_CON_REGISTER
  1151  0810 60                 	rts
  1152                          amod3
  1153  0811 a95b               	lda #'['
  1154  0813 8f12fc1b           	sta IO_CON_CHAROUT
  1155  0817 8f13fc1b           	sta IO_CON_REGISTER
  1156  081b a924               	lda #'$'
  1157  081d 8f12fc1b           	sta IO_CON_CHAROUT
  1158  0821 8f13fc1b           	sta IO_CON_REGISTER
  1159  0825 a00100             	ldy #$0001
  1160  0828 b73a               	lda [mondump],y
  1161  082a 202306             	jsr prhex
  1162  082d a95d               	lda #']'
  1163  082f 8f12fc1b           	sta IO_CON_CHAROUT
  1164  0833 8f13fc1b           	sta IO_CON_REGISTER
  1165                          amod4
  1166  0837 60                 	rts
  1167                          	!zone amod5
  1168                          amod5
  1169  0838 a923               	lda #'#'
  1170  083a 8f12fc1b           	sta IO_CON_CHAROUT
  1171  083e 8f13fc1b           	sta IO_CON_REGISTER
  1172  0842 a924               	lda #'$'
  1173  0844 8f12fc1b           	sta IO_CON_CHAROUT
  1174  0848 8f13fc1b           	sta IO_CON_REGISTER
  1175  084c a52f               	lda scratch1
  1176  084e c902               	cmp #$02
  1177  0850 f008               	beq .amod508
  1178                          .amod516
  1179  0852 a00200             	ldy #$0002
  1180  0855 b73a               	lda [mondump],y
  1181  0857 202306             	jsr prhex
  1182                          .amod508
  1183  085a a00100             	ldy #$0001
  1184  085d b73a               	lda [mondump],y
  1185  085f 202306             	jsr prhex
  1186  0862 60                 	rts
  1187                          amod6
  1188  0863 a924               	lda #'$'
  1189  0865 8f12fc1b           	sta IO_CON_CHAROUT
  1190  0869 8f13fc1b           	sta IO_CON_REGISTER
  1191  086d a00200             	ldy #$0002
  1192  0870 b73a               	lda [mondump],y
  1193  0872 202306             	jsr prhex
  1194  0875 88                 	dey
  1195  0876 b73a               	lda [mondump],y
  1196  0878 4c2306             	jmp prhex
  1197                          amod7
  1198  087b a924               	lda #'$'
  1199  087d 8f12fc1b           	sta IO_CON_CHAROUT
  1200  0881 8f13fc1b           	sta IO_CON_REGISTER
  1201  0885 a00300             	ldy #$0003
  1202  0888 b73a               	lda [mondump],y
  1203  088a 202306             	jsr prhex
  1204  088d 88                 	dey
  1205  088e b73a               	lda [mondump],y
  1206  0890 202306             	jsr prhex
  1207  0893 88                 	dey
  1208  0894 b73a               	lda [mondump],y
  1209  0896 4c2306             	jmp prhex
  1210                          amod11
  1211  0899 a00300             	ldy #$0003
  1212  089c 842a               	sty scratch2			;number of bytes to bump offset
  1213  089e a00200             	ldy #$0002
  1214  08a1 b73a               	lda [mondump],y
  1215  08a3 eb                 	xba
  1216  08a4 88                 	dey
  1217  08a5 b73a               	lda [mondump],y
  1218  08a7 8014               	bra amod8nosign
  1219                          amod8
  1220  08a9 a00200             	ldy #$0002
  1221  08ac 842a               	sty scratch2
  1222  08ae a900               	lda #$00
  1223  08b0 eb                 	xba						;clear high byte of A
  1224                          amod8a
  1225  08b1 a00100             	ldy #$0001
  1226  08b4 b73a               	lda [mondump],y			;get rel byte
  1227  08b6 1005               	bpl amod8nosign
  1228  08b8 48                 	pha
  1229  08b9 a9ff               	lda #$ff
  1230  08bb eb                 	xba						;sign extend if negative
  1231  08bc 68                 	pla
  1232                          amod8nosign
  1233  08bd c230               	rep #$30
  1234                          	!al
  1235  08bf 18                 	clc
  1236  08c0 653a               	adc mondump				;add to our current disassembly address
  1237  08c2 18                 	clc
  1238  08c3 652a               	adc scratch2			;add offset for instruction size
  1239  08c5 aa                 	tax
  1240  08c6 e220               	sep #$20
  1241                          	!as
  1242  08c8 a924               	lda #'$'
  1243  08ca 8f12fc1b           	sta IO_CON_CHAROUT
  1244  08ce 8f13fc1b           	sta IO_CON_REGISTER
  1245  08d2 201906             	jsr prhex16
  1246  08d5 60                 	rts
  1247                          amod9
  1248  08d6 a928               	lda #'('
  1249  08d8 8f12fc1b           	sta IO_CON_CHAROUT
  1250  08dc 8f13fc1b           	sta IO_CON_REGISTER
  1251  08e0 a924               	lda #'$'
  1252  08e2 8f12fc1b           	sta IO_CON_CHAROUT
  1253  08e6 8f13fc1b           	sta IO_CON_REGISTER
  1254  08ea a00100             	ldy #$0001
  1255  08ed b73a               	lda [mondump],y
  1256  08ef 202306             	jsr prhex
  1257  08f2 a929               	lda #')'
  1258  08f4 8f12fc1b           	sta IO_CON_CHAROUT
  1259  08f8 8f13fc1b           	sta IO_CON_REGISTER
  1260  08fc a92c               	lda #','
  1261  08fe 8f12fc1b           	sta IO_CON_CHAROUT
  1262  0902 8f13fc1b           	sta IO_CON_REGISTER
  1263  0906 a959               	lda #'Y'
  1264  0908 8f12fc1b           	sta IO_CON_CHAROUT
  1265  090c 8f13fc1b           	sta IO_CON_REGISTER
  1266  0910 60                 	rts
  1267                          amoda
  1268  0911 a928               	lda #'('
  1269  0913 8f12fc1b           	sta IO_CON_CHAROUT
  1270  0917 8f13fc1b           	sta IO_CON_REGISTER
  1271  091b a924               	lda #'$'
  1272  091d 8f12fc1b           	sta IO_CON_CHAROUT
  1273  0921 8f13fc1b           	sta IO_CON_REGISTER
  1274  0925 a00100             	ldy #$0001
  1275  0928 b73a               	lda [mondump],y
  1276  092a 202306             	jsr prhex
  1277  092d a929               	lda #')'
  1278  092f 8f12fc1b           	sta IO_CON_CHAROUT
  1279  0933 8f13fc1b           	sta IO_CON_REGISTER
  1280  0937 60                 	rts
  1281                          amodb
  1282  0938 a928               	lda #'('
  1283  093a 8f12fc1b           	sta IO_CON_CHAROUT
  1284  093e 8f13fc1b           	sta IO_CON_REGISTER
  1285  0942 a924               	lda #'$'
  1286  0944 8f12fc1b           	sta IO_CON_CHAROUT
  1287  0948 8f13fc1b           	sta IO_CON_REGISTER
  1288  094c a00100             	ldy #$0001
  1289  094f b73a               	lda [mondump],y
  1290  0951 202306             	jsr prhex
  1291  0954 a92c               	lda #','
  1292  0956 8f12fc1b           	sta IO_CON_CHAROUT
  1293  095a 8f13fc1b           	sta IO_CON_REGISTER
  1294  095e a953               	lda #'S'
  1295  0960 8f12fc1b           	sta IO_CON_CHAROUT
  1296  0964 8f13fc1b           	sta IO_CON_REGISTER
  1297  0968 a929               	lda #')'
  1298  096a 8f12fc1b           	sta IO_CON_CHAROUT
  1299  096e 8f13fc1b           	sta IO_CON_REGISTER
  1300  0972 a92c               	lda #','
  1301  0974 8f12fc1b           	sta IO_CON_CHAROUT
  1302  0978 8f13fc1b           	sta IO_CON_REGISTER
  1303  097c a959               	lda #'Y'
  1304  097e 8f12fc1b           	sta IO_CON_CHAROUT
  1305  0982 8f13fc1b           	sta IO_CON_REGISTER
  1306  0986 60                 	rts
  1307                          amodc
  1308  0987 a924               	lda #'$'
  1309  0989 8f12fc1b           	sta IO_CON_CHAROUT
  1310  098d 8f13fc1b           	sta IO_CON_REGISTER
  1311  0991 a00100             	ldy #$0001
  1312  0994 b73a               	lda [mondump],y
  1313  0996 202306             	jsr prhex
  1314  0999 a92c               	lda #','
  1315  099b 8f12fc1b           	sta IO_CON_CHAROUT
  1316  099f 8f13fc1b           	sta IO_CON_REGISTER
  1317  09a3 a958               	lda #'X'
  1318  09a5 8f12fc1b           	sta IO_CON_CHAROUT
  1319  09a9 8f13fc1b           	sta IO_CON_REGISTER
  1320  09ad 60                 	rts
  1321                          amodd
  1322  09ae a95b               	lda #'['
  1323  09b0 8f12fc1b           	sta IO_CON_CHAROUT
  1324  09b4 8f13fc1b           	sta IO_CON_REGISTER
  1325  09b8 a924               	lda #'$'
  1326  09ba 8f12fc1b           	sta IO_CON_CHAROUT
  1327  09be 8f13fc1b           	sta IO_CON_REGISTER
  1328  09c2 a00100             	ldy #$0001
  1329  09c5 b73a               	lda [mondump],y
  1330  09c7 202306             	jsr prhex
  1331  09ca a95d               	lda #']'
  1332  09cc 8f12fc1b           	sta IO_CON_CHAROUT
  1333  09d0 8f13fc1b           	sta IO_CON_REGISTER
  1334  09d4 a92c               	lda #','
  1335  09d6 8f12fc1b           	sta IO_CON_CHAROUT
  1336  09da 8f13fc1b           	sta IO_CON_REGISTER
  1337  09de a959               	lda #'Y'
  1338  09e0 8f12fc1b           	sta IO_CON_CHAROUT
  1339  09e4 8f13fc1b           	sta IO_CON_REGISTER
  1340  09e8 60                 	rts
  1341                          amode
  1342  09e9 a924               	lda #'$'
  1343  09eb 8f12fc1b           	sta IO_CON_CHAROUT
  1344  09ef 8f13fc1b           	sta IO_CON_REGISTER
  1345  09f3 a00200             	ldy #$0002
  1346  09f6 b73a               	lda [mondump],y
  1347  09f8 202306             	jsr prhex
  1348  09fb 88                 	dey
  1349  09fc b73a               	lda [mondump],y
  1350  09fe 202306             	jsr prhex
  1351  0a01 a92c               	lda #','
  1352  0a03 8f12fc1b           	sta IO_CON_CHAROUT
  1353  0a07 8f13fc1b           	sta IO_CON_REGISTER
  1354  0a0b a958               	lda #'X'
  1355  0a0d 8f12fc1b           	sta IO_CON_CHAROUT
  1356  0a11 8f13fc1b           	sta IO_CON_REGISTER
  1357  0a15 60                 	rts
  1358                          amodf
  1359  0a16 a924               	lda #'$'
  1360  0a18 8f12fc1b           	sta IO_CON_CHAROUT
  1361  0a1c 8f13fc1b           	sta IO_CON_REGISTER
  1362  0a20 a00200             	ldy #$0002
  1363  0a23 b73a               	lda [mondump],y
  1364  0a25 202306             	jsr prhex
  1365  0a28 88                 	dey
  1366  0a29 b73a               	lda [mondump],y
  1367  0a2b 202306             	jsr prhex
  1368  0a2e a92c               	lda #','
  1369  0a30 8f12fc1b           	sta IO_CON_CHAROUT
  1370  0a34 8f13fc1b           	sta IO_CON_REGISTER
  1371  0a38 a959               	lda #'Y'
  1372  0a3a 8f12fc1b           	sta IO_CON_CHAROUT
  1373  0a3e 8f13fc1b           	sta IO_CON_REGISTER
  1374  0a42 60                 	rts
  1375                          amod10
  1376  0a43 a924               	lda #'$'
  1377  0a45 8f12fc1b           	sta IO_CON_CHAROUT
  1378  0a49 8f13fc1b           	sta IO_CON_REGISTER
  1379  0a4d a00300             	ldy #$0003
  1380  0a50 b73a               	lda [mondump],y
  1381  0a52 202306             	jsr prhex
  1382  0a55 88                 	dey
  1383  0a56 b73a               	lda [mondump],y
  1384  0a58 202306             	jsr prhex
  1385  0a5b 88                 	dey
  1386  0a5c b73a               	lda [mondump],y
  1387  0a5e 202306             	jsr prhex
  1388  0a61 a92c               	lda #','
  1389  0a63 8f12fc1b           	sta IO_CON_CHAROUT
  1390  0a67 8f13fc1b           	sta IO_CON_REGISTER
  1391  0a6b a958               	lda #'X'
  1392  0a6d 8f12fc1b           	sta IO_CON_CHAROUT
  1393  0a71 8f13fc1b           	sta IO_CON_REGISTER
  1394  0a75 60                 	rts
  1395                          amod12
  1396  0a76 a928               	lda #'('
  1397  0a78 8f12fc1b           	sta IO_CON_CHAROUT
  1398  0a7c 8f13fc1b           	sta IO_CON_REGISTER
  1399  0a80 a924               	lda #'$'
  1400  0a82 8f12fc1b           	sta IO_CON_CHAROUT
  1401  0a86 8f13fc1b           	sta IO_CON_REGISTER
  1402  0a8a a00200             	ldy #$0002
  1403  0a8d b73a               	lda [mondump],y
  1404  0a8f 202306             	jsr prhex
  1405  0a92 88                 	dey
  1406  0a93 b73a               	lda [mondump],y
  1407  0a95 202306             	jsr prhex
  1408  0a98 a929               	lda #')'
  1409  0a9a 8f12fc1b           	sta IO_CON_CHAROUT
  1410  0a9e 8f13fc1b           	sta IO_CON_REGISTER
  1411  0aa2 60                 	rts
  1412                          amod13
  1413  0aa3 a928               	lda #'('
  1414  0aa5 8f12fc1b           	sta IO_CON_CHAROUT
  1415  0aa9 8f13fc1b           	sta IO_CON_REGISTER
  1416  0aad a924               	lda #'$'
  1417  0aaf 8f12fc1b           	sta IO_CON_CHAROUT
  1418  0ab3 8f13fc1b           	sta IO_CON_REGISTER
  1419  0ab7 a00200             	ldy #$0002
  1420  0aba b73a               	lda [mondump],y
  1421  0abc 202306             	jsr prhex
  1422  0abf 88                 	dey
  1423  0ac0 b73a               	lda [mondump],y
  1424  0ac2 202306             	jsr prhex
  1425  0ac5 a92c               	lda #','
  1426  0ac7 8f12fc1b           	sta IO_CON_CHAROUT
  1427  0acb 8f13fc1b           	sta IO_CON_REGISTER
  1428  0acf a958               	lda #'X'
  1429  0ad1 8f12fc1b           	sta IO_CON_CHAROUT
  1430  0ad5 8f13fc1b           	sta IO_CON_REGISTER
  1431  0ad9 a929               	lda #')'
  1432  0adb 8f12fc1b           	sta IO_CON_CHAROUT
  1433  0adf 8f13fc1b           	sta IO_CON_REGISTER
  1434  0ae3 60                 	rts
  1435                          amod14
  1436  0ae4 a924               	lda #'$'
  1437  0ae6 8f12fc1b           	sta IO_CON_CHAROUT
  1438  0aea 8f13fc1b           	sta IO_CON_REGISTER
  1439  0aee a00100             	ldy #$0001
  1440  0af1 b73a               	lda [mondump],y
  1441  0af3 202306             	jsr prhex
  1442  0af6 a92c               	lda #','
  1443  0af8 8f12fc1b           	sta IO_CON_CHAROUT
  1444  0afc 8f13fc1b           	sta IO_CON_REGISTER
  1445  0b00 a959               	lda #'Y'
  1446  0b02 8f12fc1b           	sta IO_CON_CHAROUT
  1447  0b06 8f13fc1b           	sta IO_CON_REGISTER
  1448  0b0a 60                 	rts
  1449                          	
  1450                          						;test branches for disassembly purposes..
  1451  0b0b 70d7               	bvs amod14
  1452  0b0d 7010               	bvs is816
  1453  0b0f 7092               	bvs amod13
  1454  0b11 703d               	bvs listamod
  1455  0b13 6260ff             	per amod12
  1456  0b16 620600             	per is816
  1457  0b19 6227ff             	per amod10
  1458  0b1c 623100             	per listamod
  1459                          	
  1460                          	!zone is816
  1461                          is816
  1462  0b1f 48                 	pha
  1463  0b20 291f               	and #$1f
  1464  0b22 c909               	cmp #$09				;09, 29, 49, etc?
  1465  0b24 d006               	bne .testx
  1466  0b26 242d               	bit alarge				;16 bit?
  1467  0b28 3020               	bmi .is16
  1468  0b2a 1018               	bpl .is8
  1469                          .testx
  1470  0b2c 68                 	pla
  1471  0b2d 48                 	pha
  1472  0b2e c9a0               	cmp #$a0
  1473  0b30 f00e               	beq .isx
  1474  0b32 c9a2               	cmp #$a2
  1475  0b34 f00a               	beq .isx
  1476  0b36 c9c0               	cmp #$c0
  1477  0b38 f006               	beq .isx
  1478  0b3a c9e0               	cmp #$e0
  1479  0b3c f002               	beq .isx
  1480  0b3e 68                 	pla						;made it here, not an accumulator or index instruction
  1481  0b3f 60                 	rts
  1482                          .isx
  1483  0b40 242e               	bit xlarge
  1484  0b42 3006               	bmi .is16				;or else fall thru
  1485                          .is8
  1486  0b44 a902               	lda #$2
  1487  0b46 852f               	sta scratch1
  1488  0b48 68                 	pla
  1489  0b49 60                 	rts
  1490                          .is16
  1491  0b4a a903               	lda #$3
  1492  0b4c 852f               	sta scratch1
  1493  0b4e 68                 	pla
  1494  0b4f 60                 	rts
  1495                          	
  1496                          listamod
  1497  0b50 a607               	!16 amod0			;$xx
  1498  0b52 b907               	!16 amod1			;($xx,X)
  1499  0b54 f407               	!16 amod2			;x,S
  1500  0b56 1108               	!16 amod3			;[$xx]
  1501  0b58 3708               	!16 amod4			;implied
  1502  0b5a 3808               	!16 amod5			;#$xx (or #$yyxx)
  1503  0b5c 6308               	!16 amod6			;$yyxx
  1504  0b5e 7b08               	!16 amod7			;$zzyyxx
  1505  0b60 a908               	!16 amod8			;rel8
  1506  0b62 d608               	!16 amod9			;($xx),Y
  1507  0b64 1109               	!16 amoda			;($xx)
  1508  0b66 3809               	!16 amodb			;(xx,S),Y
  1509  0b68 8709               	!16 amodc			;$xx,X
  1510  0b6a ae09               	!16 amodd			;[$xx],Y
  1511  0b6c e909               	!16 amode			;$yyxx,X
  1512  0b6e 160a               	!16 amodf			;$yyxx,Y
  1513  0b70 430a               	!16 amod10			;$zzyyxx,X
  1514  0b72 9908               	!16 amod11			;rel16
  1515  0b74 760a               	!16 amod12			;($yyxx)
  1516  0b76 a30a               	!16 amod13			;($yyxx,X)
  1517  0b78 e40a               	!16 amod14			;$xx,Y
  1518  0b7a 980e               	!16 amod15			;[$yyxx]
  1519  0b7c b50e               	!16 amod16			;$ss,$dd (MVN/MVP: source bank, destination bank)
  1520                          	
  1521                          mnemlenmode
  1522  0b7e 40                 	!byte %01000000		;00 brk 2/$xx
  1523  0b7f 41                 	!byte %01000001		;01 ora 2/($xx,x)
  1524  0b80 40                 	!byte %01000000		;02 cop 2/$xx
  1525  0b81 42                 	!byte %01000010		;03 ora 2/x,s
  1526  0b82 40                 	!byte %01000000		;04 tsb 2/$xx
  1527  0b83 40                 	!byte %01000000		;05 ora 2/$xx
  1528  0b84 40                 	!byte %01000000		;06 asl 2/$xx
  1529  0b85 43                 	!byte %01000011		;07 ora 2/[$xx]
  1530  0b86 24                 	!byte %00100100		;08 php 1
  1531  0b87 45                 	!byte %01000101		;09 ora 2/#imm
  1532  0b88 24                 	!byte %00100100		;0a asl 1
  1533  0b89 24                 	!byte %00100100		;0b phd 1
  1534  0b8a 66                 	!byte %01100110		;0c tsb 3/$yyxx
  1535  0b8b 66                 	!byte %01100110		;0d ora 3/$yyxx
  1536  0b8c 66                 	!byte %01100110		;0e asl 3/$yyxx
  1537  0b8d 87                 	!byte %10000111		;0f ora 4/$zzyyxx
  1538  0b8e 48                 	!byte %01001000		;10 bpl 2/rel8
  1539  0b8f 49                 	!byte %01001001		;11 ora 2/($xx),Y
  1540  0b90 4a                 	!byte %01001010		;12 ora 2/($xx)
  1541  0b91 4b                 	!byte %01001011		;13 ora 2/(x,s),Y
  1542  0b92 40                 	!byte %01000000		;14 trb 2/$xx
  1543  0b93 4c                 	!byte %01001100		;15 ora 2/$xx,X
  1544  0b94 4c                 	!byte %01001100		;16 asl 2/$xx,X
  1545  0b95 4d                 	!byte %01001101		;17 ora 2/[$xx],Y
  1546  0b96 24                 	!byte %00100100		;18 clc 1
  1547  0b97 6f                 	!byte %01101111		;19 ora 3/$yyxx,Y
  1548  0b98 24                 	!byte %00100100		;1a inc 1
  1549  0b99 24                 	!byte %00100100		;1b tcs 1
  1550  0b9a 66                 	!byte %01100110		;1c trb 3/$yyxx
  1551  0b9b 6e                 	!byte %01101110		;1d ora 3/$yyxx,X
  1552  0b9c 6e                 	!byte %01101110		;1e asl 3/$yyxx,X
  1553  0b9d 90                 	!byte %10010000		;1f ora 4/$zzyyxx,X
  1554  0b9e 66                 	!byte %01100110		;20 jsr 3/$yyxx
  1555  0b9f 41                 	!byte %01000001		;21 and 2/($xx,x)
  1556  0ba0 87                 	!byte %10000111		;22 jsl 4/$zzyyxx
  1557  0ba1 42                 	!byte %01000010		;23 and 2/x,s
  1558  0ba2 40                 	!byte %01000000		;24 bit 2/$xx
  1559  0ba3 40                 	!byte %01000000		;25 and 2/$xx
  1560  0ba4 40                 	!byte %01000000		;26 rol 2/$xx
  1561  0ba5 43                 	!byte %01000011		;27 and 2/[$xx]
  1562  0ba6 24                 	!byte %00100100		;28 plp 1
  1563  0ba7 45                 	!byte %01000101		;29 and 2/#imm
  1564  0ba8 24                 	!byte %00100100		;2a rol 1
  1565  0ba9 24                 	!byte %00100100		;2b pld 1
  1566  0baa 66                 	!byte %01100110		;2c bit 3/$yyxx
  1567  0bab 66                 	!byte %01100110		;2d and 3/$yyxx
  1568  0bac 66                 	!byte %01100110		;2e rol 3/$yyxx
  1569  0bad 87                 	!byte %10000111		;2f and 4/$zzyyxx
  1570  0bae 48                 	!byte %01001000		;30 bmi 2/rel8
  1571  0baf 49                 	!byte %01001001		;31 and 2/($xx),Y
  1572  0bb0 4a                 	!byte %01001010		;32 and 2/($xx)
  1573  0bb1 4b                 	!byte %01001011		;33 and 2/(x,s),Y
  1574  0bb2 4c                 	!byte %01001100		;34 bit 2/$xx,X
  1575  0bb3 4c                 	!byte %01001100		;35 and 2/$xx,X
  1576  0bb4 4c                 	!byte %01001100		;36 rol 2/$xx,X
  1577  0bb5 4d                 	!byte %01001101		;37 and 2/[$xx],Y
  1578  0bb6 24                 	!byte %00100100		;38 sec 1
  1579  0bb7 6f                 	!byte %01101111		;39 and 3/$yyxx,Y
  1580  0bb8 24                 	!byte %00100100		;3a dec 1
  1581  0bb9 24                 	!byte %00100100		;3b tsc 1
  1582  0bba 6e                 	!byte %01101110		;3c bit 3/$yyxx,X
  1583  0bbb 6e                 	!byte %01101110		;3d and 3/$yyxx,X
  1584  0bbc 6e                 	!byte %01101110		;3e rol 3/$yyxx,X
  1585  0bbd 90                 	!byte %10010000		;3f and 4/$zzyyxx,X
  1586  0bbe 24                 	!byte %00100100		;40 rti 1
  1587  0bbf 41                 	!byte %01000001		;41 eor 2/($xx,x)
  1588  0bc0 40                 	!byte %01000000		;42 wdm 2/$00
  1589  0bc1 42                 	!byte %01000010		;43 eor 2/x,s
  1590  0bc2 76                 	!byte %01110110		;44 mvp 3/$ss,$dd
  1591  0bc3 40                 	!byte %01000000		;45 eor 2/$xx
  1592  0bc4 40                 	!byte %01000000		;46 lsr 2/$xx
  1593  0bc5 43                 	!byte %01000011		;47 eor 2/[$xx]
  1594  0bc6 24                 	!byte %00100100		;48 pha 1
  1595  0bc7 45                 	!byte %01000101		;49 eor 2/#imm
  1596  0bc8 24                 	!byte %00100100		;4a lsr 1
  1597  0bc9 24                 	!byte %00100100		;4b phk 1
  1598  0bca 66                 	!byte %01100110		;4c jmp 3/$yyxx
  1599  0bcb 66                 	!byte %01100110		;4d eor 3/$yyxx
  1600  0bcc 66                 	!byte %01100110		;4e lsr 3/$yyxx
  1601  0bcd 87                 	!byte %10000111		;4f eor 4/$zzyyxx
  1602  0bce 48                 	!byte %01001000		;50 bvc 2/rel8
  1603  0bcf 49                 	!byte %01001001		;51 eor 2/($xx),Y
  1604  0bd0 4a                 	!byte %01001010		;52 eor 2/($xx)
  1605  0bd1 4b                 	!byte %01001011		;53 eor 2/(x,s),Y
  1606  0bd2 76                 	!byte %01110110		;54 mvn 3/$ss,$dd
  1607  0bd3 4c                 	!byte %01001100		;55 eor 2/$xx,X
  1608  0bd4 4c                 	!byte %01001100		;56 lsr 2/$xx,X
  1609  0bd5 4d                 	!byte %01001101		;57 eor 2/[$xx],Y
  1610  0bd6 24                 	!byte %00100100		;58 cli 1
  1611  0bd7 6f                 	!byte %01101111		;59 eor 3/$yyxx,Y
  1612  0bd8 24                 	!byte %00100100		;5a phy 1
  1613  0bd9 24                 	!byte %00100100		;5b tcd 1
  1614  0bda 87                 	!byte %10000111		;5c jml 4/$zzyyxx
  1615  0bdb 6e                 	!byte %01101110		;5d eor 3/$yyxx,X
  1616  0bdc 6e                 	!byte %01101110		;5e lsr 3/$yyxx,X
  1617  0bdd 90                 	!byte %10010000		;5f eor 4/$zzyyxx,X
  1618  0bde 24                 	!byte %00100100		;60 rts
  1619  0bdf 41                 	!byte %01000001		;61 adc 2/($xx,x)
  1620  0be0 71                 	!byte %01110001		;62 per 3/rel16
  1621  0be1 42                 	!byte %01000010		;63 adc 2/x,s
  1622  0be2 40                 	!byte %01000000		;64 stz 2/$xx
  1623  0be3 40                 	!byte %01000000		;65 adc 2/$xx
  1624  0be4 40                 	!byte %01000000		;66 ror 2/$xx
  1625  0be5 43                 	!byte %01000011		;67 adc 2/[$xx]
  1626  0be6 24                 	!byte %00100100		;68 pla 1
  1627  0be7 45                 	!byte %01000101		;69 adc 2/#imm
  1628  0be8 24                 	!byte %00100100		;6a ror 1
  1629  0be9 24                 	!byte %00100100		;6b rtl 1
  1630  0bea 72                 	!byte %01110010		;6c jmp 3/($yyxx)
  1631  0beb 66                 	!byte %01100110		;6d adc 3/$yyxx
  1632  0bec 66                 	!byte %01100110		;6e ror 3/$yyxx
  1633  0bed 87                 	!byte %10000111		;6f adc 4/$zzyyxx
  1634  0bee 48                 	!byte %01001000		;70 bvs 2/rel8
  1635  0bef 49                 	!byte %01001001		;71 adc 2/($xx),Y
  1636  0bf0 4a                 	!byte %01001010		;72 adc 2/($xx)
  1637  0bf1 4b                 	!byte %01001011		;73 adc 2/(x,s),Y
  1638  0bf2 4c                 	!byte %01001100		;74 stz 2/$xx,X
  1639  0bf3 4c                 	!byte %01001100		;75 adc 2/$xx,X
  1640  0bf4 4c                 	!byte %01001100		;76 ror 2/$xx,X
  1641  0bf5 4d                 	!byte %01001101		;77 adc 2/[$xx],Y
  1642  0bf6 24                 	!byte %00100100		;78 sei 1
  1643  0bf7 6f                 	!byte %01101111		;79 adc 3/$yyxx,Y
  1644  0bf8 24                 	!byte %00100100		;7a ply 1
  1645  0bf9 24                 	!byte %00100100		;7b tdc 1
  1646  0bfa 73                 	!byte %01110011		;7c jmp 3/($yyxx,X)
  1647  0bfb 6e                 	!byte %01101110		;7d adc 3/$yyxx,X
  1648  0bfc 6e                 	!byte %01101110		;7e lsr 3/$yyxx,X
  1649  0bfd 90                 	!byte %10010000		;7f adc 4/$zzyyxx,X
  1650  0bfe 48                 	!byte %01001000		;80 bra 2/rel8
  1651  0bff 41                 	!byte %01000001		;81 sta 2/($xx,x)
  1652  0c00 71                 	!byte %01110001		;82 brl 3/rel16
  1653  0c01 42                 	!byte %01000010		;83 sta 2/x,s
  1654  0c02 40                 	!byte %01000000		;84 sty 2/$xx
  1655  0c03 40                 	!byte %01000000		;85 sta 2/$xx
  1656  0c04 40                 	!byte %01000000		;86 stx 2/$xx
  1657  0c05 43                 	!byte %01000011		;87 sta 2/[$xx]
  1658  0c06 24                 	!byte %00100100		;88 dey 1
  1659  0c07 45                 	!byte %01000101		;89 bit 2/#imm
  1660  0c08 24                 	!byte %00100100		;8a txa 1
  1661  0c09 24                 	!byte %00100100		;8b phb 1
  1662  0c0a 66                 	!byte %01100110		;8c sty 3/$yyxx
  1663  0c0b 66                 	!byte %01100110		;8d sta 3/$yyxx
  1664  0c0c 66                 	!byte %01100110		;8e stx 3/$yyxx
  1665  0c0d 87                 	!byte %10000111		;8f sta 4/$zzyyxx
  1666  0c0e 48                 	!byte %01001000		;90 bcc 2/rel8
  1667  0c0f 49                 	!byte %01001001		;91 sta 2/($xx),Y
  1668  0c10 4a                 	!byte %01001010		;92 sta 2/($xx)
  1669  0c11 4b                 	!byte %01001011		;93 sta 2/(x,s),Y
  1670  0c12 4c                 	!byte %01001100		;94 sty 2/$xx,X
  1671  0c13 4c                 	!byte %01001100		;95 sta 2/$xx,X
  1672  0c14 54                 	!byte %01010100		;96 stx 2/$xx,Y
  1673  0c15 4d                 	!byte %01001101		;97 sta 2/[$xx],Y
  1674  0c16 24                 	!byte %00100100		;98 txa 1
  1675  0c17 6f                 	!byte %01101111		;99 sta 3/$yyxx,Y
  1676  0c18 24                 	!byte %00100100		;9a txs 1
  1677  0c19 24                 	!byte %00100100		;9b txy 1
  1678  0c1a 66                 	!byte %01100110		;9c stz 3/$yyxx
  1679  0c1b 6e                 	!byte %01101110		;9d sta 3/$yyxx,X
  1680  0c1c 6e                 	!byte %01101110		;9e stz 3/$yyxx,X
  1681  0c1d 90                 	!byte %10010000		;9f sta 4/$zzyyxx,X
  1682  0c1e 45                 	!byte %01000101		;a0 ldy 2/#imm
  1683  0c1f 41                 	!byte %01000001		;a1 lda 2/($xx,x)
  1684  0c20 45                 	!byte %01000101		;a2 ldx 2/#imm
  1685  0c21 42                 	!byte %01000010		;a3 lda 2/x,s
  1686  0c22 40                 	!byte %01000000		;a4 ldy 2/$xx
  1687  0c23 40                 	!byte %01000000		;a5 sta 2/$xx
  1688  0c24 40                 	!byte %01000000		;a6 ldx 2/$xx
  1689  0c25 43                 	!byte %01000011		;a7 lda 2/[$xx]
  1690  0c26 24                 	!byte %00100100		;a8 tay 1
  1691  0c27 45                 	!byte %01000101		;a9 lda 2/#imm
  1692  0c28 24                 	!byte %00100100		;aa tax 1
  1693  0c29 24                 	!byte %00100100		;ab plb 1
  1694  0c2a 66                 	!byte %01100110		;ac ldy 3/$yyxx
  1695  0c2b 66                 	!byte %01100110		;ad lda 3/$yyxx
  1696  0c2c 66                 	!byte %01100110		;ae ldx 3/$yyxx
  1697  0c2d 87                 	!byte %10000111		;af lda 4/$zzyyxx
  1698  0c2e 48                 	!byte %01001000		;b0 bcs 2/rel8
  1699  0c2f 49                 	!byte %01001001		;b1 lda 2/($xx),Y
  1700  0c30 4a                 	!byte %01001010		;b2 lda 2/($xx)
  1701  0c31 4b                 	!byte %01001011		;b3 lda 2/(x,s),Y
  1702  0c32 4c                 	!byte %01001100		;b4 ldy 2/$xx,X
  1703  0c33 4c                 	!byte %01001100		;b5 lda 2/$xx,X
  1704  0c34 54                 	!byte %01010100		;b6 ldx 2/$xx,Y
  1705  0c35 4d                 	!byte %01001101		;b7 lda 2/[$xx],Y
  1706  0c36 24                 	!byte %00100100		;b8 clv 1
  1707  0c37 6f                 	!byte %01101111		;b9 lda 3/$yyxx,Y
  1708  0c38 24                 	!byte %00100100		;ba tsx 1
  1709  0c39 24                 	!byte %00100100		;bb tyx 1
  1710  0c3a 6e                 	!byte %01101110		;bc ldy 3/$yyxx,X
  1711  0c3b 6e                 	!byte %01101110		;bd lda 3/$yyxx,X
  1712  0c3c 6f                 	!byte %01101111		;be ldx 3/$yyxx,Y
  1713  0c3d 90                 	!byte %10010000		;bf lda 4/$zzyyxx,X
  1714  0c3e 45                 	!byte %01000101		;c0 cpy 2/#imm
  1715  0c3f 41                 	!byte %01000001		;c1 cmp 2/($xx,x)
  1716  0c40 45                 	!byte %01000101		;c2 rep 2/#imm
  1717  0c41 42                 	!byte %01000010		;c3 cmp 2/x,s
  1718  0c42 40                 	!byte %01000000		;c4 cpx 2/$xx
  1719  0c43 40                 	!byte %01000000		;c5 cmp 2/$xx
  1720  0c44 40                 	!byte %01000000		;c6 dec 2/$xx
  1721  0c45 43                 	!byte %01000011		;c7 cmp 2/[$xx]
  1722  0c46 24                 	!byte %00100100		;c8 iny 1
  1723  0c47 45                 	!byte %01000101		;c9 cmp 2/#imm
  1724  0c48 24                 	!byte %00100100		;ca dex 1
  1725  0c49 24                 	!byte %00100100		;cb wai 1
  1726  0c4a 66                 	!byte %01100110		;cc cpy 3/$yyxx
  1727  0c4b 66                 	!byte %01100110		;cd cmp 3/$yyxx
  1728  0c4c 66                 	!byte %01100110		;ce dec 3/$yyxx
  1729  0c4d 87                 	!byte %10000111		;cf cmp 4/$zzyyxx
  1730  0c4e 48                 	!byte %01001000		;d0 bne 2/rel8
  1731  0c4f 49                 	!byte %01001001		;d1 cmp 2/($xx),Y
  1732  0c50 4a                 	!byte %01001010		;d2 cmp 2/($xx)
  1733  0c51 4b                 	!byte %01001011		;d3 cmp 2/(x,s),Y
  1734  0c52 4a                 	!byte %01001010		;d4 pei 2/($xx)
  1735  0c53 4c                 	!byte %01001100		;d5 cmp 2/$xx,X
  1736  0c54 4c                 	!byte %01001100		;d6 dec 2/$xx,X
  1737  0c55 4d                 	!byte %01001101		;d7 cmp 2/[$xx],Y
  1738  0c56 24                 	!byte %00100100		;d8 cld 1
  1739  0c57 6f                 	!byte %01101111		;d9 cmp 3/$yyxx,Y
  1740  0c58 24                 	!byte %00100100		;da phx 1
  1741  0c59 24                 	!byte %00100100		;db stp 1
  1742  0c5a 75                 	!byte %01110101		;dc jml 3/[$yyxx]
  1743  0c5b 6e                 	!byte %01101110		;dd cmp 3/$yyxx,X
  1744  0c5c 6e                 	!byte %01101110		;de dec 3/$yyxx,X
  1745  0c5d 90                 	!byte %10010000		;df cmp 4/$zzyyxx,X
  1746  0c5e 45                 	!byte %01000101		;e0 cpx 2/#imm
  1747  0c5f 41                 	!byte %01000001		;e1 sbc 2/($xx,x)
  1748  0c60 45                 	!byte %01000101		;e2 sep 2/#imm
  1749  0c61 42                 	!byte %01000010		;e3 sbc 2/x,s
  1750  0c62 40                 	!byte %01000000		;e4 cpx 2/$xx
  1751  0c63 40                 	!byte %01000000		;e5 sbc 2/$xx
  1752  0c64 40                 	!byte %01000000		;e6 inc 2/$xx
  1753  0c65 43                 	!byte %01000011		;e7 sbc 2/[$xx]
  1754  0c66 24                 	!byte %00100100		;e8 inx 1
  1755  0c67 45                 	!byte %01000101		;e9 sbc 2/#imm
  1756  0c68 24                 	!byte %00100100		;ea nop 1
  1757  0c69 24                 	!byte %00100100		;eb xba 1
  1758  0c6a 66                 	!byte %01100110		;ec cpx 3/$yyxx
  1759  0c6b 66                 	!byte %01100110		;ed sbc 3/$yyxx
  1760  0c6c 66                 	!byte %01100110		;ee inc 3/$yyxx
  1761  0c6d 87                 	!byte %10000111		;ef sbc 4/$zzyyxx
  1762  0c6e 48                 	!byte %01001000		;f0 beq 2/rel8
  1763  0c6f 49                 	!byte %01001001		;f1 sbc 2/($xx),Y
  1764  0c70 4a                 	!byte %01001010		;f2 sbc 2/($xx)
  1765  0c71 4b                 	!byte %01001011		;f3 sbc 2/(x,s),Y
  1766  0c72 66                 	!byte %01100110		;f4 pea 3/$yyxx
  1767  0c73 4c                 	!byte %01001100		;f5 sbc 2/$xx,X
  1768  0c74 4c                 	!byte %01001100		;f6 inc 2/$xx,X
  1769  0c75 4d                 	!byte %01001101		;f7 sbc 2/[$xx],Y
  1770  0c76 24                 	!byte %00100100		;f8 sed 1
  1771  0c77 6f                 	!byte %01101111		;f9 sbc 3/$yyxx,Y
  1772  0c78 24                 	!byte %00100100		;fa plx 1
  1773  0c79 24                 	!byte %00100100		;fb xce 1
  1774  0c7a 73                 	!byte %01110011		;fc jsr 3/($yyxx)
  1775  0c7b 6e                 	!byte %01101110		;fd sbc 3/$yyxx,X
  1776  0c7c 6e                 	!byte %01101110		;fe inc 3/$yyxx,X
  1777  0c7d 90                 	!byte %10010000		;ff sbc 4/$zzyyxx,X
  1778                          mnemlist
  1779  0c7e 00                 	!byte $00			;00 brk
  1780  0c7f 02                 	!byte $02			;01 ora
  1781  0c80 01                 	!byte $01			;02 cop
  1782  0c81 02                 	!byte $02			;03 ora
  1783  0c82 03                 	!byte $03			;04 tsb
  1784  0c83 02                 	!byte $02			;05 ora
  1785  0c84 04                 	!byte $04			;06 asl
  1786  0c85 02                 	!byte $02			;07 ora
  1787  0c86 05                 	!byte $05			;08 php
  1788  0c87 02                 	!byte $02			;09 ora
  1789  0c88 04                 	!byte $04			;0a asl
  1790  0c89 06                 	!byte $06			;0b phd
  1791  0c8a 03                 	!byte $03			;0c tsb
  1792  0c8b 02                 	!byte $02			;0d ora
  1793  0c8c 04                 	!byte $04			;0e asl
  1794  0c8d 02                 	!byte $02			;0f ora
  1795  0c8e 07                 	!byte $07			;10 bpl
  1796  0c8f 02                 	!byte $02			;11 ora
  1797  0c90 02                 	!byte $02			;12 ora
  1798  0c91 02                 	!byte $02			;13 ora
  1799  0c92 08                 	!byte $08			;14 trb
  1800  0c93 02                 	!byte $02			;15 ora
  1801  0c94 04                 	!byte $04			;16 asl
  1802  0c95 02                 	!byte $02			;17 ora
  1803  0c96 09                 	!byte $09			;18 clc
  1804  0c97 02                 	!byte $02			;19 ora
  1805  0c98 0a                 	!byte $0a			;1a inc
  1806  0c99 0b                 	!byte $0b			;1b tcs
  1807  0c9a 08                 	!byte $08			;1c trb
  1808  0c9b 02                 	!byte $02			;1d ora
  1809  0c9c 04                 	!byte $04			;1e asl
  1810  0c9d 02                 	!byte $02			;1f ora
  1811  0c9e 0d                 	!byte $0d			;20 jsr
  1812  0c9f 0c                 	!byte $0c			;21 and
  1813  0ca0 0e                 	!byte $0e			;22 jsl
  1814  0ca1 0c                 	!byte $0c			;23 and
  1815  0ca2 10                 	!byte $10			;24 bit
  1816  0ca3 0c                 	!byte $0c			;25 and
  1817  0ca4 11                 	!byte $11			;26 rol
  1818  0ca5 0c                 	!byte $0c			;27 and
  1819  0ca6 12                 	!byte $12			;28 plp
  1820  0ca7 0c                 	!byte $0c			;29 and
  1821  0ca8 11                 	!byte $11			;2a rol
  1822  0ca9 13                 	!byte $13			;2b pld
  1823  0caa 10                 	!byte $10			;2c bit
  1824  0cab 0c                 	!byte $0c			;2d and
  1825  0cac 11                 	!byte $11			;2e rol
  1826  0cad 0c                 	!byte $0c			;2f and
  1827  0cae 14                 	!byte $14			;30 bmi
  1828  0caf 0c                 	!byte $0c			;31 and
  1829  0cb0 0c                 	!byte $0c			;32 and
  1830  0cb1 0c                 	!byte $0c			;33 and
  1831  0cb2 10                 	!byte $10			;34 bit
  1832  0cb3 0c                 	!byte $0c			;35 and
  1833  0cb4 11                 	!byte $11			;36 rol
  1834  0cb5 0c                 	!byte $0c			;37 and
  1835  0cb6 15                 	!byte $15			;38 sec
  1836  0cb7 0c                 	!byte $0c			;39 and
  1837  0cb8 0f                 	!byte $0f			;3a dec
  1838  0cb9 16                 	!byte $16			;3b tsc
  1839  0cba 10                 	!byte $10			;3c bit
  1840  0cbb 0c                 	!byte $0c			;3d and
  1841  0cbc 11                 	!byte $11			;3e rol
  1842  0cbd 0c                 	!byte $0c			;3f and
  1843  0cbe 17                 	!byte $17			;40 rti
  1844  0cbf 18                 	!byte $18			;41 eor
  1845  0cc0 19                 	!byte $19			;42 wdm
  1846  0cc1 18                 	!byte $18			;43 eor
  1847  0cc2 5c                 	!byte $5c			;44 mvp
  1848  0cc3 18                 	!byte $18			;45 eor
  1849  0cc4 1a                 	!byte $1a			;46 lsr
  1850  0cc5 18                 	!byte $18			;47 eor
  1851  0cc6 1b                 	!byte $1b			;48 pha
  1852  0cc7 18                 	!byte $18			;49 eor
  1853  0cc8 1a                 	!byte $1a			;4a lsr
  1854  0cc9 1c                 	!byte $1c			;4b phk
  1855  0cca 1d                 	!byte $1d			;4c jmp
  1856  0ccb 18                 	!byte $18			;4d eor
  1857  0ccc 1a                 	!byte $1a			;4e lsr
  1858  0ccd 18                 	!byte $18			;4f eor
  1859  0cce 1e                 	!byte $1e			;50 bvc
  1860  0ccf 18                 	!byte $18			;51 eor
  1861  0cd0 18                 	!byte $18			;52 eor
  1862  0cd1 18                 	!byte $18			;53 eor
  1863  0cd2 5d                 	!byte $5d			;54 mvn
  1864  0cd3 18                 	!byte $18			;55 eor
  1865  0cd4 1a                 	!byte $1a			;56 lsr
  1866  0cd5 18                 	!byte $18			;57 eor
  1867  0cd6 1f                 	!byte $1f			;58 cli
  1868  0cd7 18                 	!byte $18			;59 eor
  1869  0cd8 20                 	!byte $20			;5a phy
  1870  0cd9 21                 	!byte $21			;5b tcd
  1871  0cda 22                 	!byte $22			;5c jml
  1872  0cdb 18                 	!byte $18			;5d eor
  1873  0cdc 1a                 	!byte $1a			;5e lsr
  1874  0cdd 18                 	!byte $18			;5f eor
  1875  0cde 23                 	!byte $23			;60 rts
  1876  0cdf 24                 	!byte $24			;61 adc
  1877  0ce0 25                 	!byte $25			;62 per
  1878  0ce1 24                 	!byte $24			;63 adc
  1879  0ce2 26                 	!byte $26			;64 stz
  1880  0ce3 24                 	!byte $24			;65 adc
  1881  0ce4 27                 	!byte $27			;66 ror
  1882  0ce5 24                 	!byte $24			;67 adc
  1883  0ce6 28                 	!byte $28			;68 pla
  1884  0ce7 24                 	!byte $24			;69 adc
  1885  0ce8 27                 	!byte $27			;6a ror
  1886  0ce9 29                 	!byte $29			;6b rtl
  1887  0cea 1d                 	!byte $1d			;6c jmp
  1888  0ceb 24                 	!byte $24			;6d adc
  1889  0cec 27                 	!byte $27			;6e ror
  1890  0ced 24                 	!byte $24			;6f adc
  1891  0cee 2a                 	!byte $2a			;70 bvs
  1892  0cef 24                 	!byte $24			;71 adc
  1893  0cf0 24                 	!byte $24			;72 adc
  1894  0cf1 24                 	!byte $24			;73 adc
  1895  0cf2 26                 	!byte $26			;74 stz
  1896  0cf3 24                 	!byte $24			;75 adc
  1897  0cf4 27                 	!byte $27			;76 ror
  1898  0cf5 24                 	!byte $24			;77 adc
  1899  0cf6 2b                 	!byte $2b			;78 sei
  1900  0cf7 24                 	!byte $24			;79 adc
  1901  0cf8 2c                 	!byte $2c			;7a ply
  1902  0cf9 2d                 	!byte $2d			;7b tdc
  1903  0cfa 1d                 	!byte $1d			;7c jmp
  1904  0cfb 24                 	!byte $24			;7d adc
  1905  0cfc 27                 	!byte $27			;7e ror
  1906  0cfd 24                 	!byte $24			;7f adc
  1907  0cfe 2e                 	!byte $2e			;80 bra
  1908  0cff 2f                 	!byte $2f			;81 sta
  1909  0d00 30                 	!byte $30			;82 brl
  1910  0d01 2f                 	!byte $2f			;83 sta
  1911  0d02 31                 	!byte $31			;84 sty
  1912  0d03 2f                 	!byte $2f			;85 sta
  1913  0d04 32                 	!byte $32			;86 stx
  1914  0d05 2f                 	!byte $2f			;87 sta
  1915  0d06 33                 	!byte $33			;88 dey
  1916  0d07 10                 	!byte $10			;89 bit
  1917  0d08 34                 	!byte $34			;8a txa
  1918  0d09 35                 	!byte $35			;8b phb
  1919  0d0a 31                 	!byte $31			;8c sty
  1920  0d0b 2f                 	!byte $2f			;8d sta
  1921  0d0c 32                 	!byte $32			;8e stx
  1922  0d0d 2f                 	!byte $2f			;8f sta
  1923  0d0e 36                 	!byte $36			;90 bcc
  1924  0d0f 2f                 	!byte $2f			;91 sta
  1925  0d10 2f                 	!byte $2f			;92 sta
  1926  0d11 2f                 	!byte $2f			;93 sta
  1927  0d12 31                 	!byte $31			;94 sty
  1928  0d13 2f                 	!byte $2f			;95 sta
  1929  0d14 32                 	!byte $32			;96 stx
  1930  0d15 2f                 	!byte $2f			;97 sta
  1931  0d16 37                 	!byte $37			;98 tya
  1932  0d17 2f                 	!byte $2f			;99 sta
  1933  0d18 38                 	!byte $38			;9a txs
  1934  0d19 39                 	!byte $39			;9b txy
  1935  0d1a 26                 	!byte $26			;9c stz
  1936  0d1b 2f                 	!byte $2f			;9d sta
  1937  0d1c 26                 	!byte $26			;9e stz
  1938  0d1d 2f                 	!byte $2f			;9f sta
  1939  0d1e 3c                 	!byte $3c			;a0 ldy
  1940  0d1f 3a                 	!byte $3a			;a1 lda
  1941  0d20 3b                 	!byte $3b			;a2 ldx
  1942  0d21 3a                 	!byte $3a			;a3 lda
  1943  0d22 3c                 	!byte $3c			;a4 ldy
  1944  0d23 3a                 	!byte $3a			;a5 lda
  1945  0d24 3b                 	!byte $3b			;a6 ldx
  1946  0d25 3a                 	!byte $3a			;a7 lda
  1947  0d26 3d                 	!byte $3d			;a8 tay
  1948  0d27 3a                 	!byte $3a			;a9 lda
  1949  0d28 3e                 	!byte $3e			;aa tax
  1950  0d29 3f                 	!byte $3f			;ab plb
  1951  0d2a 3c                 	!byte $3c			;ac ldy
  1952  0d2b 3a                 	!byte $3a			;ad lda
  1953  0d2c 3b                 	!byte $3b			;ae ldx
  1954  0d2d 3a                 	!byte $3a			;af lda
  1955  0d2e 40                 	!byte $40			;b0 bcs
  1956  0d2f 3a                 	!byte $3a			;b1 lda
  1957  0d30 3a                 	!byte $3a			;b2 lda
  1958  0d31 3a                 	!byte $3a			;b3 lda
  1959  0d32 3c                 	!byte $3c			;b4 ldy
  1960  0d33 3a                 	!byte $3a			;b5 lda
  1961  0d34 3b                 	!byte $3b			;b6 ldx
  1962  0d35 3a                 	!byte $3a			;b7 lda
  1963  0d36 41                 	!byte $41			;b8 clv
  1964  0d37 3a                 	!byte $3a			;b9 lda
  1965  0d38 42                 	!byte $42			;ba tsx
  1966  0d39 43                 	!byte $43			;bb tyx
  1967  0d3a 3c                 	!byte $3c			;bc ldy
  1968  0d3b 3a                 	!byte $3a			;bd lda
  1969  0d3c 3b                 	!byte $3b			;be ldx
  1970  0d3d 3a                 	!byte $3a			;bf lda
  1971  0d3e 46                 	!byte $46			;c0 cpy
  1972  0d3f 44                 	!byte $44			;c1 cmp
  1973  0d40 47                 	!byte $47			;c2 rep
  1974  0d41 44                 	!byte $44			;c3 cmp
  1975  0d42 46                 	!byte $46			;c4 cpy
  1976  0d43 44                 	!byte $44			;c5 cmp
  1977  0d44 48                 	!byte $48			;c6 dec
  1978  0d45 44                 	!byte $44			;c7 cmp
  1979  0d46 49                 	!byte $49			;c8 iny
  1980  0d47 44                 	!byte $44			;c9 cmp
  1981  0d48 4a                 	!byte $4a			;ca dex
  1982  0d49 4b                 	!byte $4b			;cb wai
  1983  0d4a 46                 	!byte $46			;cc cpy
  1984  0d4b 44                 	!byte $44			;cd cmp
  1985  0d4c 48                 	!byte $48			;ce dec
  1986  0d4d 44                 	!byte $44			;cf cmp
  1987  0d4e 4c                 	!byte $4c			;d0 bne
  1988  0d4f 44                 	!byte $44			;d1 cmp
  1989  0d50 44                 	!byte $44			;d2 cmp
  1990  0d51 44                 	!byte $44			;d3 cmp
  1991  0d52 4d                 	!byte $4d			;d4 pei
  1992  0d53 44                 	!byte $44			;d5 cmp
  1993  0d54 48                 	!byte $48			;d6 dec
  1994  0d55 44                 	!byte $44			;d7 cmp
  1995  0d56 4e                 	!byte $4e			;d8 cld
  1996  0d57 44                 	!byte $44			;d9 cmp
  1997  0d58 4f                 	!byte $4f			;da phx
  1998  0d59 50                 	!byte $50			;db stp
  1999  0d5a 22                 	!byte $22			;dc jml
  2000  0d5b 44                 	!byte $44			;dd cmp
  2001  0d5c 48                 	!byte $48			;de dec
  2002  0d5d 44                 	!byte $44			;df cmp
  2003  0d5e 51                 	!byte $51			;e0 cpx
  2004  0d5f 45                 	!byte $45			;e1 sbc
  2005  0d60 52                 	!byte $52			;e2 sep
  2006  0d61 45                 	!byte $45			;e3 sbc
  2007  0d62 51                 	!byte $51			;e4 cpx
  2008  0d63 45                 	!byte $45			;e5 sbc
  2009  0d64 53                 	!byte $53			;e6 inc
  2010  0d65 45                 	!byte $45			;e7 sbc
  2011  0d66 54                 	!byte $54			;e8 inx
  2012  0d67 45                 	!byte $45			;e9 sbc
  2013  0d68 55                 	!byte $55			;ea nop
  2014  0d69 56                 	!byte $56			;eb xba
  2015  0d6a 51                 	!byte $51			;ec cpx
  2016  0d6b 45                 	!byte $45			;ed sbc
  2017  0d6c 53                 	!byte $53			;ee inc
  2018  0d6d 45                 	!byte $45			;ef sbc
  2019  0d6e 57                 	!byte $57			;f0 beq
  2020  0d6f 45                 	!byte $45			;f1 sbc
  2021  0d70 45                 	!byte $45			;f2 sbc
  2022  0d71 45                 	!byte $45			;f3 sbc
  2023  0d72 58                 	!byte $58			;f4 pea
  2024  0d73 45                 	!byte $45			;f5 sbc
  2025  0d74 53                 	!byte $53			;f6 inc
  2026  0d75 45                 	!byte $45			;f7 sbc
  2027  0d76 59                 	!byte $59			;f8 sed
  2028  0d77 45                 	!byte $45			;f9 sbc
  2029  0d78 5a                 	!byte $5a			;fa plx
  2030  0d79 5b                 	!byte $5b			;fb xce
  2031  0d7a 0d                 	!byte $0d			;fc jsr
  2032  0d7b 45                 	!byte $45			;fd sbc
  2033  0d7c 53                 	!byte $53			;fe inc
  2034  0d7d 45                 	!byte $45			;ff sbc
  2035                          mnems
  2036  0d7e 42524b             	!tx "BRK"			;0
  2037  0d81 434f50             	!tx "COP"			;1
  2038  0d84 4f5241             	!tx "ORA"			;2
  2039  0d87 545342             	!tx "TSB"			;3
  2040  0d8a 41534c             	!tx "ASL"			;4
  2041  0d8d 504850             	!tx "PHP"			;5
  2042  0d90 504844             	!tx "PHD"			;6
  2043  0d93 42504c             	!tx "BPL"			;7
  2044  0d96 545242             	!tx "TRB"			;8
  2045  0d99 434c43             	!tx "CLC"			;9
  2046  0d9c 494e43             	!tx "INC"			;a
  2047  0d9f 544353             	!tx "TCS"			;b
  2048  0da2 414e44             	!tx "AND"			;c
  2049  0da5 4a5352             	!tx "JSR"			;d
  2050  0da8 4a534c             	!tx "JSL"			;e
  2051  0dab 444543             	!tx "DEC"			;f
  2052  0dae 424954             	!tx "BIT"			;10
  2053  0db1 524f4c             	!tx "ROL"			;11
  2054  0db4 504c50             	!tx "PLP"			;12
  2055  0db7 504c44             	!tx "PLD"			;13
  2056  0dba 424d49             	!tx "BMI"			;14
  2057  0dbd 534543             	!tx "SEC"			;15
  2058  0dc0 545343             	!tx "TSC"			;16
  2059  0dc3 525449             	!tx "RTI"			;17
  2060  0dc6 454f52             	!tx "EOR"			;18
  2061  0dc9 57444d             	!tx "WDM"			;19
  2062  0dcc 4c5352             	!tx "LSR"			;1a
  2063  0dcf 504841             	!tx "PHA"			;1b
  2064  0dd2 50484b             	!tx "PHK"			;1c
  2065  0dd5 4a4d50             	!tx "JMP"			;1d
  2066  0dd8 425643             	!tx "BVC"			;1e
  2067  0ddb 434c49             	!tx "CLI"			;1f
  2068  0dde 504859             	!tx "PHY"			;20
  2069  0de1 544344             	!tx "TCD"			;21
  2070  0de4 4a4d4c             	!tx "JML"			;22
  2071  0de7 525453             	!tx "RTS"			;23
  2072  0dea 414443             	!tx "ADC"			;24
  2073  0ded 504552             	!tx "PER"			;25
  2074  0df0 53545a             	!tx "STZ"			;26
  2075  0df3 524f52             	!tx "ROR"			;27
  2076  0df6 504c41             	!tx "PLA"			;28
  2077  0df9 52544c             	!tx "RTL"			;29
  2078  0dfc 425653             	!tx "BVS"			;2a
  2079  0dff 534549             	!tx "SEI"			;2b
  2080  0e02 504c59             	!tx "PLY"			;2c
  2081  0e05 544443             	!tx "TDC"			;2d
  2082  0e08 425241             	!tx "BRA"			;2e
  2083  0e0b 535441             	!tx "STA"			;2f
  2084  0e0e 42524c             	!tx "BRL"			;30
  2085  0e11 535459             	!tx "STY"			;31
  2086  0e14 535458             	!tx "STX"			;32
  2087  0e17 444559             	!tx "DEY"			;33
  2088  0e1a 545841             	!tx "TXA"			;34
  2089  0e1d 504842             	!tx "PHB"			;35
  2090  0e20 424343             	!tx "BCC"			;36
  2091  0e23 545941             	!tx "TYA"			;37
  2092  0e26 545853             	!tx "TXS"			;38
  2093  0e29 545859             	!tx "TXY"			;39
  2094  0e2c 4c4441             	!tx "LDA"			;3a
  2095  0e2f 4c4458             	!tx "LDX"			;3b
  2096  0e32 4c4459             	!tx "LDY"			;3c
  2097  0e35 544159             	!tx "TAY"			;3d
  2098  0e38 544158             	!tx "TAX"			;3e
  2099  0e3b 504c42             	!tx "PLB"			;3f
  2100  0e3e 424353             	!tx "BCS"			;40
  2101  0e41 434c56             	!tx "CLV"			;41
  2102  0e44 545358             	!tx "TSX"			;42
  2103  0e47 545958             	!tx "TYX"			;43
  2104  0e4a 434d50             	!tx "CMP"			;44
  2105  0e4d 534243             	!tx "SBC"			;45
  2106  0e50 435059             	!tx "CPY"			;46
  2107  0e53 524550             	!tx "REP"			;47
  2108  0e56 444543             	!tx "DEC"			;48
  2109  0e59 494e59             	!tx "INY"			;49
  2110  0e5c 444558             	!tx "DEX"			;4a
  2111  0e5f 574149             	!tx "WAI"			;4b
  2112  0e62 424e45             	!tx "BNE"			;4c
  2113  0e65 504549             	!tx "PEI"			;4d
  2114  0e68 434c44             	!tx "CLD"			;4e
  2115  0e6b 504858             	!tx "PHX"			;4f
  2116  0e6e 535450             	!tx "STP"			;50
  2117  0e71 435058             	!tx "CPX"			;51
  2118  0e74 534550             	!tx "SEP"			;52
  2119  0e77 494e43             	!tx "INC"			;53
  2120  0e7a 494e58             	!tx "INX"			;54
  2121  0e7d 4e4f50             	!tx "NOP"			;55
  2122  0e80 584241             	!tx "XBA"			;56
  2123  0e83 424551             	!tx "BEQ"			;57
  2124  0e86 504541             	!tx "PEA"			;58
  2125  0e89 534544             	!tx "SED"			;59
  2126  0e8c 504c58             	!tx "PLX"			;5a
  2127  0e8f 584345             	!tx "XCE"			;5b
  2128  0e92 4d5650             	!tx "MVP"			;5c
  2129  0e95 4d564e             	!tx "MVN"			;5d
  2130                          mnemsend
  2131                          
  2132                          amod15
  2133  0e98 a95b               	lda #'['
  2134  0e9a 20d70e             	jsr prch
  2135  0e9d a924               	lda #'$'
  2136  0e9f 20d70e             	jsr prch
  2137  0ea2 a00200             	ldy #$0002
  2138  0ea5 b73a               	lda [mondump],y
  2139  0ea7 202306             	jsr prhex
  2140  0eaa 88                 	dey
  2141  0eab b73a               	lda [mondump],y
  2142  0ead 202306             	jsr prhex
  2143  0eb0 a95d               	lda #']'
  2144  0eb2 4cd70e             	jmp prch
  2145                          amod16
  2146  0eb5 a924               	lda #'$'
  2147  0eb7 20d70e             	jsr prch
  2148  0eba a00200             	ldy #$0002			;the source bank is the second operand byte
  2149  0ebd b73a               	lda [mondump],y
  2150  0ebf 202306             	jsr prhex
  2151  0ec2 a92c               	lda #','
  2152  0ec4 20d70e             	jsr prch
  2153  0ec7 a924               	lda #'$'
  2154  0ec9 20d70e             	jsr prch
  2155  0ecc 88                 	dey
  2156  0ecd b73a               	lda [mondump],y
  2157  0ecf 4c2306             	jmp prhex
  2158                          
  2159                          	!zone prch
  2160                          preq					;print the letter in A, then '='
  2161  0ed2 20d70e             	jsr prch
  2162  0ed5 a93d               	lda #'='
  2163                          prch					;print the character in A
  2164  0ed7 8f12fc1b           	sta IO_CON_CHAROUT
  2165  0edb 8f13fc1b           	sta IO_CON_REGISTER
  2166  0edf 60                 	rts
  2167                          
  2168                          	!zone gethex24
  2169                          skipsp					;step over spaces in the line
  2170  0ee0 a737               	lda [parseptr]
  2171  0ee2 c920               	cmp #' '
  2172  0ee4 d005               	bne .x
  2173  0ee6 202900             	jsr parse_getchar
  2174  0ee9 80f5               	bra skipsp
  2175                          .x
  2176  0eeb 60                 	rts
  2177                          
  2178                          expect					;is the character in A next (after spaces)? carry set and taken if so
  2179  0eec 48                 	pha
  2180  0eed 20e00e             	jsr skipsp
  2181  0ef0 68                 	pla
  2182  0ef1 c737               	cmp [parseptr]
  2183  0ef3 d005               	bne .no
  2184  0ef5 202900             	jsr parse_getchar
  2185  0ef8 38                 	sec
  2186  0ef9 60                 	rts
  2187                          .no
  2188  0efa 18                 	clc
  2189  0efb 60                 	rts
  2190                          
  2191                          need					;like expect, but if it isn't there, asmline fails
  2192  0efc 20ec0e             	jsr expect
  2193  0eff 9007               	bcc fail
  2194  0f01 60                 	rts
  2195                          needhex					;like gethex24, but if there's no number, asmline fails
  2196  0f02 200c0f             	jsr gethex24
  2197  0f05 9001               	bcc fail
  2198  0f07 60                 	rts
  2199                          fail					;return from asmline (via the caller's caller) with carry clear
  2200  0f08 68                 	pla
  2201  0f09 68                 	pla
  2202  0f0a 18                 	clc
  2203  0f0b 60                 	rts
  2204                          
  2205                          gethex24				;a hex number, optionally after a '$', up to 6 digits, into asmval
  2206  0f0c 6410               	stz asmval			;with its digit count in asmdig. carry set if there was one
  2207  0f0e 6411               	stz asmval+1
  2208  0f10 6412               	stz asmval+2
  2209  0f12 6413               	stz asmdig
  2210  0f14 20e00e             	jsr skipsp
  2211  0f17 a737               	lda [parseptr]
  2212  0f19 c924               	cmp #'$'
  2213  0f1b d003               	bne .l
  2214  0f1d 202900             	jsr parse_getchar
  2215                          .l
  2216  0f20 a513               	lda asmdig
  2217  0f22 c906               	cmp #$06
  2218  0f24 f02f               	beq .done
  2219  0f26 a737               	lda [parseptr]
  2220  0f28 c930               	cmp #'0'
  2221  0f2a 9029               	bcc .done
  2222  0f2c c93a               	cmp #'9'+1
  2223  0f2e 900c               	bcc .dig
  2224  0f30 c941               	cmp #'A'
  2225  0f32 9021               	bcc .done
  2226  0f34 c947               	cmp #'F'+1
  2227  0f36 b01d               	bcs .done
  2228  0f38 e936               	sbc #'A'-10-1			;(carry is clear)
  2229  0f3a 8002               	bra .add
  2230                          .dig
  2231  0f3c e92f               	sbc #'0'-1			;(carry is clear)
  2232                          .add
  2233  0f3e a20400             	ldx #$0004
  2234                          .sh
  2235  0f41 0610               	asl asmval
  2236  0f43 2611               	rol asmval+1
  2237  0f45 2612               	rol asmval+2
  2238  0f47 ca                 	dex
  2239  0f48 d0f7               	bne .sh
  2240  0f4a 0510               	ora asmval
  2241  0f4c 8510               	sta asmval
  2242  0f4e e613               	inc asmdig
  2243  0f50 202900             	jsr parse_getchar
  2244  0f53 80cb               	bra .l
  2245                          .done
  2246  0f55 a513               	lda asmdig
  2247  0f57 c901               	cmp #$01			;carry set if we got a digit
  2248  0f59 60                 	rts
  2249                          
  2250                          setaddr					;mondump = asmval; the bank too if it has more than 4 digits
  2251  0f5a a610               	ldx asmval
  2252  0f5c 863a               	stx mondump
  2253  0f5e a513               	lda asmdig
  2254  0f60 c905               	cmp #$05
  2255  0f62 9004               	bcc .sx
  2256  0f64 a512               	lda asmval+2
  2257  0f66 853c               	sta mondump_h
  2258                          .sx
  2259  0f68 60                 	rts
  2260                          
  2261                          	!zone gocmd
  2262                          gocmd					;G addr: JSL to addr (in the B bank unless it has 6 digits)
  2263  0f69 200c0f             	jsr gethex24
  2264  0f6c b003               	bcs .g1
  2265  0f6e 4cb403             	jmp monerror
  2266                          .g1
  2267  0f71 a513               	lda asmdig
  2268  0f73 c905               	cmp #$05
  2269  0f75 b004               	bcs .g2
  2270  0f77 a53c               	lda mondump_h
  2271  0f79 8512               	sta asmval+2
  2272                          .g2
  2273  0f7b ba                 	tsx					;the program gets a stack in page 1, so it can switch
  2274  0f7c 8606               	stx gosave_s			;to emulation mode (which puts S there) and still return
  2275  0f7e a2ff01             	ldx #$01ff
  2276  0f81 9a                 	txs
  2277  0f82 a512               	lda asmval+2			;the program starts with its own bank as the data bank,
  2278  0f84 48                 	pha					;native mode, 8 bit A, 16 bit X/Y, direct page 0
  2279  0f85 ab                 	plb
  2280  0f86 22e40f1c           	jsl $1c0000 + .tramp
  2281  0f8a 08                 	php					;back from the program (by RTL), in whatever mode it left
  2282  0f8b 18                 	clc
  2283  0f8c fb                 	xce					;native again
  2284  0f8d c230               	rep #$30
  2285                          	!al
  2286                          	!rl
  2287  0f8f 48                 	pha
  2288  0f90 f40000             	pea $0000
  2289  0f93 2b                 	pld
  2290  0f94 68                 	pla
  2291  0f95 8508               	sta gosave_a
  2292  0f97 860a               	stx gosave_x
  2293  0f99 840c               	sty gosave_y
  2294  0f9b e220               	sep #$20
  2295                          	!as
  2296  0f9d 68                 	pla
  2297  0f9e 850e               	sta gosave_p
  2298  0fa0 a606               	ldx gosave_s			;the monitor's stack back
  2299  0fa2 9a                 	txs
  2300  0fa3 d8                 	cld
  2301  0fa4 4b                 	phk
  2302  0fa5 ab                 	plb
  2303  0fa6 a941               	lda #'A'
  2304  0fa8 20d20e             	jsr preq
  2305  0fab a608               	ldx gosave_a
  2306  0fad 201906             	jsr prhex16
  2307  0fb0 a920               	lda #' '
  2308  0fb2 20d70e             	jsr prch
  2309  0fb5 a958               	lda #'X'
  2310  0fb7 20d20e             	jsr preq
  2311  0fba a60a               	ldx gosave_x
  2312  0fbc 201906             	jsr prhex16
  2313  0fbf a920               	lda #' '
  2314  0fc1 20d70e             	jsr prch
  2315  0fc4 a959               	lda #'Y'
  2316  0fc6 20d20e             	jsr preq
  2317  0fc9 a60c               	ldx gosave_y
  2318  0fcb 201906             	jsr prhex16
  2319  0fce a920               	lda #' '
  2320  0fd0 20d70e             	jsr prch
  2321  0fd3 a950               	lda #'P'
  2322  0fd5 20d20e             	jsr preq
  2323  0fd8 a50e               	lda gosave_p
  2324  0fda 202306             	jsr prhex
  2325  0fdd 8f17fc1b           	sta IO_CON_CR
  2326  0fe1 4c2004             	jmp moncmd
  2327                          .tramp
  2328  0fe4 dc                 	!byte $dc			;jml [asmval]
  2329  0fe5 1000               	!word asmval
  2330                          
  2331                          	!zone widthcmd
  2332                          widthcmd				;W shows the A and X/Y widths the disassembler and assembler use,
  2333  0fe7 20e00e             	jsr skipsp			;WA 0/1 and WX 0/1 set them (0 = 8 bit, 1 = 16 bit)
  2334  0fea 202900             	jsr parse_getchar
  2335  0fed c90d               	cmp #$0d
  2336  0fef f02d               	beq .show
  2337  0ff1 a22d00             	ldx #alarge
  2338  0ff4 c941               	cmp #'A'
  2339  0ff6 f00a               	beq .val
  2340  0ff8 a22e00             	ldx #xlarge
  2341  0ffb c958               	cmp #'X'
  2342  0ffd f003               	beq .val
  2343                          .err
  2344  0fff 4cb403             	jmp monerror
  2345                          .val
  2346  1002 da                 	phx
  2347  1003 200c0f             	jsr gethex24
  2348  1006 fa                 	plx
  2349  1007 90f6               	bcc .err
  2350  1009 20e00e             	jsr skipsp
  2351  100c a737               	lda [parseptr]
  2352  100e c90d               	cmp #$0d
  2353  1010 d0ed               	bne .err
  2354  1012 a510               	lda asmval
  2355  1014 f006               	beq .set			;0: 8 bit
  2356  1016 c901               	cmp #$01
  2357  1018 d0e5               	bne .err
  2358  101a a980               	lda #$80			;1: 16 bit
  2359                          .set
  2360  101c 9500               	sta $00,x
  2361                          .show
  2362  101e a941               	lda #'A'
  2363  1020 20d20e             	jsr preq
  2364  1023 a52d               	lda alarge
  2365  1025 203e10             	jsr .bits
  2366  1028 a920               	lda #' '
  2367  102a 20d70e             	jsr prch
  2368  102d a958               	lda #'X'
  2369  102f 20d20e             	jsr preq
  2370  1032 a52e               	lda xlarge
  2371  1034 203e10             	jsr .bits
  2372  1037 8f17fc1b           	sta IO_CON_CR
  2373  103b 4c2004             	jmp moncmd
  2374                          .bits					;"8" or "16" for the flag in A
  2375  103e 3005               	bmi .b16
  2376  1040 a938               	lda #'8'
  2377  1042 4cd70e             	jmp prch
  2378                          .b16
  2379  1045 a931               	lda #'1'
  2380  1047 20d70e             	jsr prch
  2381  104a a936               	lda #'6'
  2382  104c 4cd70e             	jmp prch
  2383                          
  2384                          	!zone asmcmd
  2385                          asmcmd					;! [addr]: assemble a line at a time, an empty line ends
  2386  104f 200c0f             	jsr gethex24
  2387  1052 9003               	bcc .line
  2388  1054 205a0f             	jsr setaddr
  2389                          .line
  2390  1057 20c800             	jsr prdumpaddr
  2391  105a 2226131c           	jsl l_getline
  2392  105e 2204131c           	jsl l_ucline
  2393  1062 201f00             	jsr parse_setup
  2394  1065 20e00e             	jsr skipsp
  2395  1068 a737               	lda [parseptr]
  2396  106a c90d               	cmp #$0d
  2397  106c d003               	bne .notempty
  2398  106e 4c2004             	jmp moncmd
  2399                          .notempty
  2400  1071 a637               	ldx parseptr			;"addr:" moves to addr
  2401  1073 8622               	stx asmsave
  2402  1075 200c0f             	jsr gethex24
  2403  1078 9015               	bcc .mnem
  2404  107a a93a               	lda #':'
  2405  107c 20ec0e             	jsr expect
  2406  107f 900e               	bcc .mnem
  2407  1081 205a0f             	jsr setaddr
  2408  1084 20e00e             	jsr skipsp
  2409  1087 a737               	lda [parseptr]
  2410  1089 c90d               	cmp #$0d
  2411  108b f0ca               	beq .line
  2412  108d 8004               	bra .asm
  2413                          .mnem
  2414  108f a622               	ldx asmsave
  2415  1091 8637               	stx parseptr
  2416                          .asm
  2417  1093 20a710             	jsr asmline
  2418  1096 b0bf               	bcs .line
  2419  1098 a2c403             	ldx #monsynerr
  2420  109b 863d               	stx dpla
  2421  109d a91c               	lda #$1c
  2422  109f 853f               	sta dpla_h
  2423  10a1 22a8131c           	jsl l_prcdpla
  2424  10a5 80b0               	bra .line
  2425                          
  2426                          asmline					;assemble the line at parseptr to mondump, list it, and move on.
  2427  10a7 a20000             	ldx #$0000			;carry clear if it can't be done
  2428                          .mc					;the mnemonic
  2429  10aa a737               	lda [parseptr]
  2430  10ac c941               	cmp #'A'
  2431  10ae 903e               	bcc .bad
  2432  10b0 c95b               	cmp #'Z'+1
  2433  10b2 b03a               	bcs .bad
  2434  10b4 951a               	sta asmch,x
  2435  10b6 202900             	jsr parse_getchar
  2436  10b9 e8                 	inx
  2437  10ba e00300             	cpx #$0003
  2438  10bd d0eb               	bne .mc
  2439  10bf a737               	lda [parseptr]
  2440  10c1 c920               	cmp #' '
  2441  10c3 f004               	beq .mok
  2442  10c5 c90d               	cmp #$0d
  2443  10c7 d025               	bne .bad
  2444                          .mok
  2445  10c9 a20000             	ldx #$0000
  2446  10cc 6414               	stz asmmnem
  2447                          .ml
  2448  10ce bd7e0d             	lda mnems,x
  2449  10d1 c51a               	cmp asmch
  2450  10d3 d00e               	bne .mn
  2451  10d5 bd7f0d             	lda mnems+1,x
  2452  10d8 c51b               	cmp asmch+1
  2453  10da d007               	bne .mn
  2454  10dc bd800d             	lda mnems+2,x
  2455  10df c51c               	cmp asmch+2
  2456  10e1 f00d               	beq .operand
  2457                          .mn
  2458  10e3 e8                 	inx
  2459  10e4 e8                 	inx
  2460  10e5 e8                 	inx
  2461  10e6 e614               	inc asmmnem
  2462  10e8 a514               	lda asmmnem
  2463  10ea c95e               	cmp #(mnemsend - mnems) / 3
  2464  10ec d0e0               	bne .ml
  2465                          .bad
  2466  10ee 18                 	clc
  2467  10ef 60                 	rts
  2468                          .operand				;the operand: work out its shape
  2469  10f0 6410               	stz asmval
  2470  10f2 6411               	stz asmval+1
  2471  10f4 6412               	stz asmval+2
  2472  10f6 6413               	stz asmdig
  2473  10f8 20e00e             	jsr skipsp
  2474  10fb a737               	lda [parseptr]
  2475  10fd c90d               	cmp #$0d
  2476  10ff f027               	beq .s0				;none
  2477  1101 c941               	cmp #'A'			;"A" on its own is the accumulator
  2478  1103 d014               	bne .o2
  2479  1105 a637               	ldx parseptr
  2480  1107 8622               	stx asmsave
  2481  1109 202900             	jsr parse_getchar
  2482  110c 20e00e             	jsr skipsp
  2483  110f a737               	lda [parseptr]
  2484  1111 c90d               	cmp #$0d
  2485  1113 f013               	beq .s0
  2486  1115 a622               	ldx asmsave
  2487  1117 8637               	stx parseptr
  2488                          .o2
  2489  1119 a923               	lda #'#'
  2490  111b 20ec0e             	jsr expect
  2491  111e 900d               	bcc .o3
  2492  1120 20020f             	jsr needhex
  2493  1123 a902               	lda #2				;#imm
  2494  1125 82b600             	brl .shape
  2495                          .s0
  2496  1128 a900               	lda #0
  2497  112a 82b100             	brl .shape
  2498                          .o3
  2499  112d a928               	lda #'('
  2500  112f 20ec0e             	jsr expect
  2501  1132 904c               	bcc .o4
  2502  1134 20020f             	jsr needhex
  2503  1137 a92c               	lda #','
  2504  1139 20ec0e             	jsr expect
  2505  113c 902a               	bcc .o3b
  2506  113e a958               	lda #'X'
  2507  1140 20ec0e             	jsr expect
  2508  1143 900a               	bcc .o3s
  2509  1145 a929               	lda #')'
  2510  1147 20fc0e             	jsr need
  2511  114a a906               	lda #6				;(v,X)
  2512  114c 828f00             	brl .shape
  2513                          .o3s
  2514  114f a953               	lda #'S'
  2515  1151 20fc0e             	jsr need
  2516  1154 a929               	lda #')'
  2517  1156 20fc0e             	jsr need
  2518  1159 a92c               	lda #','
  2519  115b 20fc0e             	jsr need
  2520  115e a959               	lda #'Y'
  2521  1160 20fc0e             	jsr need
  2522  1163 a90b               	lda #11				;(v,S),Y
  2523  1165 827600             	brl .shape
  2524                          .o3b
  2525  1168 a929               	lda #')'
  2526  116a 20fc0e             	jsr need
  2527  116d a92c               	lda #','
  2528  116f 20ec0e             	jsr expect
  2529  1172 a905               	lda #5				;(v)
  2530  1174 9068               	bcc .shape
  2531  1176 a959               	lda #'Y'
  2532  1178 20fc0e             	jsr need
  2533  117b a907               	lda #7				;(v),Y
  2534  117d 825e00             	brl .shape
  2535                          .o4
  2536  1180 a95b               	lda #'['
  2537  1182 20ec0e             	jsr expect
  2538  1185 901b               	bcc .o5
  2539  1187 20020f             	jsr needhex
  2540  118a a95d               	lda #']'
  2541  118c 20fc0e             	jsr need
  2542  118f a92c               	lda #','
  2543  1191 20ec0e             	jsr expect
  2544  1194 a908               	lda #8				;[v]
  2545  1196 9046               	bcc .shape
  2546  1198 a959               	lda #'Y'
  2547  119a 20fc0e             	jsr need
  2548  119d a909               	lda #9				;[v],Y
  2549  119f 823c00             	brl .shape
  2550                          .o5
  2551  11a2 20020f             	jsr needhex
  2552  11a5 a92c               	lda #','
  2553  11a7 20ec0e             	jsr expect
  2554  11aa a901               	lda #1				;v
  2555  11ac 9030               	bcc .shape
  2556  11ae a958               	lda #'X'
  2557  11b0 20ec0e             	jsr expect
  2558  11b3 a903               	lda #3				;v,X
  2559  11b5 b027               	bcs .shape
  2560  11b7 a959               	lda #'Y'
  2561  11b9 20ec0e             	jsr expect
  2562  11bc a904               	lda #4				;v,Y
  2563  11be b01e               	bcs .shape
  2564  11c0 a953               	lda #'S'
  2565  11c2 20ec0e             	jsr expect
  2566  11c5 a90a               	lda #10				;v,S
  2567  11c7 b015               	bcs .shape
  2568  11c9 a513               	lda asmdig			;v,v (MVN/MVP source bank, destination bank)
  2569  11cb c903               	cmp #$03
  2570  11cd b01a               	bcs .bad2
  2571  11cf a510               	lda asmval
  2572  11d1 851d               	sta asmval2
  2573  11d3 20020f             	jsr needhex
  2574  11d6 a513               	lda asmdig
  2575  11d8 c903               	cmp #$03
  2576  11da b00d               	bcs .bad2
  2577  11dc a90c               	lda #12
  2578                          .shape
  2579  11de 8515               	sta asmshape
  2580  11e0 20e00e             	jsr skipsp			;nothing else on the line
  2581  11e3 a737               	lda [parseptr]
  2582  11e5 c90d               	cmp #$0d
  2583  11e7 f002               	beq .shok
  2584                          .bad2
  2585  11e9 18                 	clc
  2586  11ea 60                 	rts
  2587                          .shok
  2588  11eb c230               	rep #$30			;try the shape's addressing modes, smallest first
  2589                          	!al
  2590  11ed a515               	lda asmshape
  2591  11ef 29ff00             	and #$00ff
  2592  11f2 aa                 	tax
  2593  11f3 e220               	sep #$20
  2594                          	!as
  2595  11f5 bdd312             	lda shapetab,x
  2596  11f8 c220               	rep #$20
  2597                          	!al
  2598  11fa 29ff00             	and #$00ff
  2599  11fd aa                 	tax
  2600  11fe e220               	sep #$20
  2601                          	!as
  2602                          .cand
  2603  1200 bde012             	lda candlists,x
  2604  1203 c9ff               	cmp #$ff
  2605  1205 d002               	bne .try
  2606  1207 18                 	clc
  2607  1208 60                 	rts
  2608                          .try
  2609  1209 8517               	sta asmmode
  2610  120b 8618               	stx asmcand
  2611  120d 205412             	jsr findop
  2612  1210 9005               	bcc .next
  2613  1212 207412             	jsr fits
  2614  1215 b005               	bcs .emit
  2615                          .next
  2616  1217 a618               	ldx asmcand
  2617  1219 e8                 	inx
  2618  121a 80e4               	bra .cand
  2619                          .emit
  2620  121c a516               	lda asmop
  2621  121e 873a               	sta [mondump]
  2622  1220 a517               	lda asmmode
  2623  1222 c908               	cmp #$08
  2624  1224 f00e               	beq .rel
  2625  1226 c911               	cmp #$11
  2626  1228 f00a               	beq .rel
  2627  122a c916               	cmp #$16
  2628  122c d00a               	bne .bytes
  2629  122e a51d               	lda asmval2			;MVN/MVP: destination bank, then source bank
  2630  1230 8511               	sta asmval+1
  2631  1232 8004               	bra .bytes
  2632                          .rel
  2633  1234 a620               	ldx asmrel
  2634  1236 8610               	stx asmval
  2635                          .bytes
  2636  1238 a51e               	lda asmlen
  2637  123a 3a                 	dec
  2638  123b f012               	beq .listit
  2639  123d 851f               	sta asmcnt
  2640  123f a20000             	ldx #$0000
  2641  1242 a00100             	ldy #$0001
  2642                          .eb
  2643  1245 b510               	lda asmval,x
  2644  1247 973a               	sta [mondump],y
  2645  1249 e8                 	inx
  2646  124a c8                 	iny
  2647  124b c61f               	dec asmcnt
  2648  124d d0f6               	bne .eb
  2649                          .listit
  2650  124f 209406             	jsr listone			;show it (this moves mondump past it)
  2651  1252 38                 	sec
  2652  1253 60                 	rts
  2653                          
  2654                          findop					;the opcode for asmmnem in asmmode: carry set and asmop if there is one
  2655  1254 a20000             	ldx #$0000
  2656                          .fl
  2657  1257 bd7e0c             	lda mnemlist,x
  2658  125a c514               	cmp asmmnem
  2659  125c d009               	bne .fn
  2660  125e bd7e0b             	lda mnemlenmode,x
  2661  1261 291f               	and #$1f
  2662  1263 c517               	cmp asmmode
  2663  1265 f008               	beq .fy
  2664                          .fn
  2665  1267 e8                 	inx
  2666  1268 e00001             	cpx #$0100
  2667  126b d0ea               	bne .fl
  2668  126d 18                 	clc
  2669  126e 60                 	rts
  2670                          .fy
  2671  126f 8a                 	txa
  2672  1270 8516               	sta asmop
  2673  1272 38                 	sec
  2674  1273 60                 	rts
  2675                          
  2676                          fits					;does the operand fit asmop? carry set if so, and asmlen (and asmrel)
  2677  1274 c220               	rep #$20
  2678                          	!al
  2679  1276 a516               	lda asmop
  2680  1278 29ff00             	and #$00ff
  2681  127b aa                 	tax
  2682  127c e220               	sep #$20
  2683                          	!as
  2684  127e bd7e0b             	lda mnemlenmode,x
  2685  1281 4a                 	lsr
  2686  1282 4a                 	lsr
  2687  1283 4a                 	lsr
  2688  1284 4a                 	lsr
  2689  1285 4a                 	lsr
  2690  1286 852f               	sta scratch1
  2691  1288 a516               	lda asmop
  2692  128a 201f0b             	jsr is816			;immediates follow the M and X flags
  2693  128d a52f               	lda scratch1
  2694  128f 851e               	sta asmlen
  2695  1291 a517               	lda asmmode
  2696  1293 c916               	cmp #$16
  2697  1295 f029               	beq .ok				;(MVN/MVP: checked already)
  2698  1297 c908               	cmp #$08
  2699  1299 f010               	beq .rel8
  2700  129b c911               	cmp #$11
  2701  129d f025               	beq .rel16
  2702  129f a513               	lda asmdig			;bytes the number needs
  2703  12a1 1a                 	inc
  2704  12a2 4a                 	lsr
  2705  12a3 851f               	sta asmcnt
  2706  12a5 a51e               	lda asmlen
  2707  12a7 3a                 	dec
  2708  12a8 c51f               	cmp asmcnt			;carry set if there's room
  2709  12aa 60                 	rts
  2710                          .rel8
  2711  12ab c220               	rep #$20
  2712                          	!al
  2713  12ad a510               	lda asmval			;the offset from the next instruction (in this bank)
  2714  12af 18                 	clc
  2715  12b0 e53a               	sbc mondump			;(minus one more)
  2716  12b2 3a                 	dec
  2717  12b3 8520               	sta asmrel
  2718  12b5 18                 	clc
  2719  12b6 698000             	adc #$0080
  2720  12b9 c90001             	cmp #$0100			;in -128..127?
  2721  12bc e220               	sep #$20
  2722                          	!as
  2723  12be b002               	bcs .no
  2724                          .ok
  2725  12c0 38                 	sec
  2726  12c1 60                 	rts
  2727                          .no
  2728  12c2 18                 	clc
  2729  12c3 60                 	rts
  2730                          .rel16
  2731  12c4 c220               	rep #$20
  2732                          	!al
  2733  12c6 a510               	lda asmval
  2734  12c8 18                 	clc
  2735  12c9 e53a               	sbc mondump
  2736  12cb 3a                 	dec
  2737  12cc 3a                 	dec
  2738  12cd 8520               	sta asmrel
  2739  12cf e220               	sep #$20
  2740                          	!as
  2741  12d1 38                 	sec
  2742  12d2 60                 	rts
  2743                          
  2744                          shapetab				;where each operand shape's addressing modes start in candlists
  2745  12d3 0002080a           	!byte .c0 - candlists, .c1 - candlists, .c2 - candlists, .c3 - candlists
  2746  12d7 0e111417           	!byte .c4 - candlists, .c5 - candlists, .c6 - candlists, .c7 - candlists
  2747  12db 191c1e20           	!byte .c8 - candlists, .c9 - candlists, .c10 - candlists, .c11 - candlists
  2748  12df 22                 	!byte .c12 - candlists
  2749                          candlists
  2750  12e0 04ff               .c0	!byte $04, $ff			;none: implied
  2751  12e2 0811000607ff       .c1	!byte $08, $11, $00, $06, $07, $ff	;v: rel8, rel16, $xx, $yyxx, $zzyyxx
  2752  12e8 05ff               .c2	!byte $05, $ff			;#v
  2753  12ea 0c0e10ff           .c3	!byte $0c, $0e, $10, $ff	;v,X
  2754  12ee 140fff             .c4	!byte $14, $0f, $ff		;v,Y
  2755  12f1 0a12ff             .c5	!byte $0a, $12, $ff		;(v)
  2756  12f4 0113ff             .c6	!byte $01, $13, $ff		;(v,X)
  2757  12f7 09ff               .c7	!byte $09, $ff			;(v),Y
  2758  12f9 0315ff             .c8	!byte $03, $15, $ff		;[v]
  2759  12fc 0dff               .c9	!byte $0d, $ff			;[v],Y
  2760  12fe 02ff               .c10	!byte $02, $ff			;v,S
  2761  1300 0bff               .c11	!byte $0b, $ff			;(v,S),Y
  2762  1302 16ff               .c12	!byte $16, $ff			;v,v
  2763                          	
  2764                          	!zone ucline
  2765                          ucline					;convert inbuff at $170400 to upper case
  2766  1304 08                 	php
  2767  1305 c210               	rep #$10
  2768  1307 e220               	sep #$20
  2769                          	!as
  2770                          	!rl
  2771  1309 a20000             	ldx #$0000
  2772                          .local2
  2773  130c bf000417           	lda inbuff,x
  2774  1310 f012               	beq .local4			;hit the zero, so bail
  2775  1312 c961               	cmp #'a'
  2776  1314 900b               	bcc .local3			;less then lowercase a, so ignore
  2777  1316 c97b               	cmp #'z' + 1		;less than next character after lowercase z?
  2778  1318 b007               	bcs .local3			;greater than or equal, so ignore
  2779  131a 38                 	sec
  2780  131b e920               	sbc #('z' - 'Z')	;make upper case
  2781  131d 9f000417           	sta inbuff,x
  2782                          .local3
  2783  1321 e8                 	inx
  2784  1322 80e8               	bra .local2
  2785                          .local4
  2786  1324 28                 	plp
  2787  1325 6b                 	rtl
  2788                          	
  2789                          	!zone getline
  2790                          getline
  2791  1326 08                 	php
  2792  1327 c210               	rep #$10
  2793  1329 e220               	sep #$20
  2794                          	!as
  2795                          	!rl
  2796  132b a20000             	ldx #$0000
  2797                          .local2
  2798  132e af00fc1b           	lda IO_KEYQ_SIZE
  2799  1332 f0fa               	beq .local2
  2800  1334 af01fc1b           	lda IO_KEYQ_WAITING
  2801  1338 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  2802  133c c90d               	cmp #$0d			;carriage return yet?
  2803  133e f01c               	beq .local3
  2804  1340 c908               	cmp #$08			;backspace/back arrow?
  2805  1342 f029               	beq .local4
  2806  1344 c920               	cmp #$20 			;generally any control character besides what we're specifically looking for?
  2807  1346 90e6               	bcc .local2		 		;yes, so ignore it
  2808  1348 9f000417           	sta inbuff,x 		;any other character, so register it and store it
  2809  134c 8f12fc1b           	sta IO_CON_CHAROUT
  2810  1350 8f13fc1b           	sta IO_CON_REGISTER
  2811  1354 e8                 	inx
  2812  1355 a90d               	lda #$0d			;tee up a CR just in case we have to fall thru below
  2813  1357 e0fe03             	cpx #$3fe			;overrun end of buffer yet?
  2814  135a d0d2               	bne .local2			;no, so get another char.. otherwise fall thru
  2815                          .local3
  2816  135c 9f000417           	sta inbuff,x		;store CR
  2817  1360 8f17fc1b           	sta IO_CON_CR
  2818  1364 e8                 	inx
  2819  1365 a900               	lda #$00			;store zero to end it all
  2820  1367 9f000417           	sta inbuff,x
  2821  136b 28                 	plp
  2822  136c 6b                 	rtl
  2823                          .local4
  2824  136d e00000             	cpx #$0000
  2825  1370 f0bc               	beq .local2			;no data in buffer yet, so nothing to backspace over
  2826  1372 a908               	lda #$08
  2827  1374 8f12fc1b           	sta IO_CON_CHAROUT
  2828  1378 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char, which backs up the cursor
  2829  137c a920               	lda #$20
  2830  137e 8f12fc1b           	sta IO_CON_CHAROUT
  2831  1382 8f13fc1b           	sta IO_CON_REGISTER	;blot out the character with a space
  2832  1386 a908               	lda #$08
  2833  1388 8f12fc1b           	sta IO_CON_CHAROUT
  2834  138c 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char again since we advanced the cursor
  2835  1390 ca                 	dex
  2836  1391 809b               	bra .local2
  2837                          	
  2838                          prinbuff				;feed location of input buffer into dpla and then print
  2839  1393 08                 	php
  2840  1394 c210               	rep #$10
  2841  1396 e220               	sep #$20
  2842                          	!as
  2843                          	!rl
  2844  1398 a917               	lda #$17
  2845  139a 853f               	sta dpla_h
  2846  139c a904               	lda #$04
  2847  139e 853e               	sta dpla_m
  2848  13a0 643d               	stz dpla
  2849  13a2 22a8131c           	jsl l_prcdpla
  2850  13a6 28                 	plp
  2851  13a7 6b                 	rtl
  2852                          	
  2853                          	!zone prcdpla
  2854                          prcdpla					; print C string pointed to by dp locations $3d-$3f
  2855  13a8 08                 	php					; modified for color coding (0x01/color byte to change colors)
  2856  13a9 c210               	rep #$10			;  0x02 = return to default color
  2857  13ab e220               	sep #$20
  2858                          	!as
  2859                          	!rl
  2860  13ad af11fc1b           	lda IO_CON_COLOR
  2861  13b1 852f               	sta scratch1
  2862  13b3 a00000             	ldy #$0000
  2863                          .local2
  2864  13b6 b73d               	lda [dpla],y
  2865  13b8 f013               	beq .local3
  2866  13ba c901               	cmp #$01
  2867  13bc f017               	beq .local4
  2868  13be c902               	cmp #$02
  2869  13c0 f01d               	beq .local5
  2870  13c2 8f12fc1b           	sta IO_CON_CHAROUT
  2871  13c6 8f13fc1b           	sta IO_CON_REGISTER
  2872  13ca c8                 	iny
  2873  13cb 80e9               	bra .local2
  2874                          .local3
  2875  13cd a52f               	lda scratch1
  2876  13cf 8f11fc1b           	sta IO_CON_COLOR
  2877  13d3 28                 	plp
  2878  13d4 6b                 	rtl
  2879                          .local4
  2880  13d5 c8                 	iny
  2881  13d6 b73d               	lda [dpla],y
  2882  13d8 8f11fc1b           	sta IO_CON_COLOR
  2883  13dc c8                 	iny
  2884  13dd 80d7               	bra .local2
  2885                          .local5
  2886  13df a52f               	lda scratch1
  2887  13e1 8f11fc1b           	sta IO_CON_COLOR
  2888  13e5 c8                 	iny
  2889  13e6 80ce               	bra .local2
  2890                          	
  2891                          	!zone prcoldpla
  2892                          prcoldpla				;print colored C string (color byte/character byte pairs) pointed to by dpla
  2893  13e8 08                 	php
  2894  13e9 c210               	rep #$10
  2895  13eb e220               	sep #$20
  2896                          	!as
  2897                          	!rl
  2898  13ed af11fc1b           	lda IO_CON_COLOR
  2899  13f1 852f               	sta scratch1
  2900  13f3 a00000             	ldy #$0000
  2901                          .local2
  2902  13f6 b73d               	lda [dpla],y
  2903  13f8 f012               	beq .local3
  2904  13fa 8f11fc1b           	sta IO_CON_COLOR
  2905  13fe c8                 	iny
  2906  13ff b73d               	lda [dpla],y
  2907  1401 8f12fc1b           	sta IO_CON_CHAROUT
  2908  1405 8f13fc1b           	sta IO_CON_REGISTER
  2909  1409 c8                 	iny
  2910  140a 80ea               	bra .local2
  2911                          .local3
  2912  140c a52f               	lda scratch1
  2913  140e 8f11fc1b           	sta IO_CON_COLOR
  2914  1412 28                 	plp
  2915  1413 6b                 	rtl
  2916                          
  2917                          initbanner
  2918  1414 0b49014d094c0120   	!byte 0x0b, 'I', 0x01, 'M', 0x09, 'L', 0x01, ' '
  2919  141c 0336033503380331...	!byte 0x03, '6', 0x03, '5', 0x03, '8', 0x03, '1', 0x03, '6', 0x03, ' '
  2920  1428 0c310c430c20       	!byte 0x0c, '1', 0x0c, 'C', 0x0c, ' '
  2921  142e 064606690672066d...	!byte 0x06, 'F', 0x06, 'i', 0x06, 'r', 0x06, 'm', 0x06, 'w', 0x06, 'a', 0x06, 'r', 0x06, 'e', 0x06, ' '
  2922  1440 0d760d300d30       	!byte 0x0d, 'v', 0x0d, '0', 0x0d, '0'
  2923  1446 010d               	!byte 0x01, 0x0d
  2924  1448 00                 	!byte 0x00
  2925                          
  2926                          initstring
  2927  1449 0101               	!byte 0x01, 0x01
  2928  144b 53797374656d204d...	!tx "System Monitor"
  2929  1459 0d                 	!byte 0x0d
  2930  145a 0d                 	!byte 0x0d
  2931  145b 00                 	!byte 0
  2932                          
  2933                          helpmsg
  2934  145c 010e               	!byte 0x01, 0x0e
  2935  145e 494d4c2036353831...	!tx "IML 65816 Monitor Commands"
  2936  1478 02                 	!byte 0x02
  2937  1479 0d                 	!byte $0d
  2938  147a 41203c616464723e...	!tx "A <addr>  Dump ASCII"
  2939  148e 0d                 	!byte $0d
  2940  148f 42203c62616e6b3e...	!tx "B <bank>  Change bank"
  2941  14a4 0d                 	!byte $0d
  2942  14a5 43203c636f6c6f72...	!tx "C <color> Change terminal colors"
  2943  14c5 0d                 	!byte $0d
  2944  14c6 44203c616464723e...	!tx "D <addr>  Dump hex"
  2945  14d8 0d                 	!byte $0d
  2946  14d9 45203c616464723e...	!tx "E <addr> <byte> <byte>...  Enter bytes"
  2947  14ff 0d                 	!byte $0d
  2948  1500 463f202020202020...	!tx "F?        Floating Point Support Help"
  2949  1525 0d                 	!byte $0d
  2950  1526 47203c616464723e...	!tx "G <addr>  Run code (JSL; RTL returns)"
  2951  154b 0d                 	!byte $0d
  2952  154c 4c203c616464723e...	!tx "L <addr>  Disassemble 65816 Inst."
  2953  156d 0d                 	!byte $0d
  2954  156e 4d203c6d6f64653e...	!tx "M <mode>  Change video mode, 8/9"
  2955  158e 0d                 	!byte $0d
  2956  158f 5120202020202020...	!tx "Q         Halt the processor"
  2957  15ab 0d                 	!byte $0d
  2958  15ac 575b417c5820307c...	!tx "W[A|X 0|1] A, X/Y width: 0=8 1=16 bit"
  2959  15d1 0d                 	!byte $0d
  2960  15d2 21203c616464723e...	!tx "! <addr>  Assemble (empty line ends)"
  2961  15f6 0d                 	!byte $0d
  2962  15f7 3f20202020202020...	!tx "?         This menu"
  2963  160a 0d                 	!byte $0d
  2964  160b 3c656e7465723e20...	!tx "<enter>   Repeat last dump command"
  2965  162d 0d                 	!byte $0d
  2966  162e 546f207370656369...	!tx "To specify range, use <addr1.addr2>"
  2967  1651 0d00               	!byte $0d, 00
  2968                          
  2969                          fphelpmsg
  2970  1653 010e               	!byte 0x01, 0x0e
  2971  1655 494d4c20466c6f61...	!tx "IML Floating Point Support"
  2972  166f 02                 	!byte 0x02
  2973  1670 0d                 	!byte $0d
  2974  1671 466f726d61743a20...	!tx "Format: F<cmd><sz><reg>"
  2975  1688 0d                 	!byte $0d
  2976  1689 53697a65733a2046...	!tx "Sizes: F=float D=double E=extended"
  2977  16ab 0d                 	!byte $0d
  2978  16ac 5265676973746572...	!tx "Registers: A=FACC B=FARG"
  2979  16c4 0d                 	!byte $0d
  2980  16c5 46443c737a3e2020...	!tx "FD<sz>    Display FACC/FARG"
  2981  16e0 0d                 	!byte $0d
  2982  16e1 46433c737a3e3c72...	!tx "FC<sz><reg> <constID> Load Constant"
  2983  1704 0d                 	!byte $0d
  2984  1705 46493c737a3e3c72...	!tx "FI<sz><reg> Load Integer from FPINT"
  2985  1728 0d                 	!byte $0d
  2986  1729 46563c737a3e3c72...	!tx "FV<sz><reg> Save int(reg) to FPINT"
  2987  174b 0d                 	!byte $0d
  2988  174c 463c6f703e3c737a...	!tx "F<op><sz><reg> Bin Op, result in <reg>"
  2989  1772 0d                 	!byte $0d
  2990  1773 42696e617279204f...	!tx "Binary Ops: *, /, +, -"
  2991  1789 0d                 	!tx $0d
  2992  178a 464e3c737a3e3c72...	!tx "FN<sz><reg> Natural Log of <reg>"
  2993  17aa 0d                 	!tx $0d
  2994  17ab 46453c737a3e3c72...	!tx "FE<sz><reg> Exponential of <reg>"
  2995  17cb 0d                 	!tx $0d
  2996  17cc 00                 	!byte $00
  2997                          	
  2998  17cd 0000000000000000...!align $ffff, $ffff,$00	;fill up to top of memory
  2999                          
