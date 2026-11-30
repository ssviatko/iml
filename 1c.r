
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
    48                          gosave_a = $08			;G: the registers when the program returned
    49                          gosave_x = $0a
    50                          gosave_y = $0c
    51                          gosave_p = $0e
    52                          asmval = $10			;assembler: operand value (24 bits)
    53                          asmdig = $13			;its number of hex digits
    54                          asmmnem = $14			;mnemonic number
    55                          asmshape = $15			;operand shape (see shapetab)
    56                          asmop = $16			;opcode found
    57                          asmmode = $17			;addressing mode being tried
    58                          asmcand = $18			;(16 bits) where it is in the candidate list
    59                          asmch = $1a			;the mnemonic's 3 letters
    60                          asmval2 = $1d			;MVN/MVP source bank
    61                          asmlen = $1e			;instruction length
    62                          asmcnt = $1f
    63                          asmrel = $20			;(16 bits) branch offset
    64                          asmsave = $22			;(16 bits) saved parseptr
    65                          fpregspec = $28
    66                          fpmask = $29
    67                          scratch2 = $2a
    68                          scratch2_m = $2b
    69                          scratch2_h = $2c
    70                          alarge = $2d
    71                          xlarge = $2e
    72                          scratch1 = $2f
    73                          enterbytes = $30
    74                          enterbytes_m = $31
    75                          enterbytes_h = $32
    76                          rangehigh = $33
    77                          monrange = $35
    78                          monlast = $36
    79                          parseptr = $37
    80                          parseptr_m = $38
    81                          parseptr_h = $39
    82                          mondump = $3a
    83                          mondump_m = $3b
    84                          mondump_h = $3c
    85                          dpla = $3d
    86                          dpla_m = $3e
    87                          dpla_h = $3f
    88                          
    89                          inbuff = $170400
    90                          
    91                          x1crominit
    92  0000 4b                 	phk
    93  0001 ab                 	plb
    94  0002 c210               	rep #$10
    95                          	!rl
    96  0004 e220               	sep #$20
    97                          	!as
    98  0006 a2f813             	ldx #initbanner
    99  0009 863d               	stx dpla
   100  000b a91c               	lda #$1c
   101  000d 853f               	sta dpla_h
   102  000f 22cc131c           	jsl l_prcoldpla
   103  0013 a22d14             	ldx #initstring
   104  0016 863d               	stx dpla
   105  0018 228c131c           	jsl l_prcdpla
   106  001c 4c0904             	jmp+2 monstart
   107                          
   108                          parse_setup
   109  001f a20004             	ldx #$0400
   110  0022 8637               	stx parseptr
   111  0024 a917               	lda #$17
   112  0026 8539               	sta parseptr_h
   113  0028 60                 	rts
   114                          	
   115                          	!zone parse_getchar
   116                          parse_getchar			;get char from inbuff, assumes 8 bit A, 16 bit X
   117  0029 a737               	lda [parseptr]
   118  002b 48                 	pha
   119  002c e637               	inc parseptr
   120  002e d006               	bne .local2
   121  0030 e638               	inc parseptr_m
   122  0032 d002               	bne .local2
   123  0034 e639               	inc parseptr_h
   124                          .local2
   125  0036 68                 	pla
   126  0037 60                 	rts
   127                          	
   128                          	!zone parse_addr
   129                          parse_addr				;see if user specified an address on line.
   130  0038 a900               	lda #$00
   131  003a 48                 	pha
   132  003b 48                 	pha					;make space for working value on the stack
   133  003c 8535               	sta monrange		;clear range flag
   134                          .throwaway
   135  003e 202900             	jsr+2 parse_getchar
   136  0041 c920               	cmp #' '
   137  0043 f0f9               	beq .throwaway		;throw away leading spaces
   138  0045 20a100             	jsr+2 parse_getnib2	;get first nibble. call 2nd entry point since we already have character
   139  0048 9051               	bcc .no				;didn't even get one hex character, so return false
   140  004a 8301               	sta 1,s				;save it on the stack for now
   141  004c 209e00             	jsr+2 parse_getnib	;get second nibble
   142  004f 9047               	bcc .yes			;if not hex then bail
   143  0051 48                 	pha
   144  0052 a302               	lda 2,s
   145  0054 0a                 	asl
   146  0055 0a                 	asl
   147  0056 0a                 	asl
   148  0057 0a                 	asl
   149  0058 0301               	ora 1,s
   150  005a 8302               	sta 2,s
   151  005c 68                 	pla					;add to stack
   152  005d 209e00             	jsr+2 parse_getnib	;get possible third nibble
   153  0060 9036               	bcc .yes
   154  0062 c230               	rep #$30			;we're dealing with a 16 bit value now
   155                          	!al
   156  0064 290f00             	and #$000f
   157  0067 48                 	pha
   158  0068 a303               	lda 3,s
   159  006a 0a                 	asl
   160  006b 0a                 	asl
   161  006c 0a                 	asl
   162  006d 0a                 	asl
   163  006e 0301               	ora 1,s
   164  0070 8303               	sta 3,s
   165  0072 68                 	pla
   166  0073 e220               	sep #$20
   167                          	!as
   168  0075 209e00             	jsr+2 parse_getnib
   169  0078 901e               	bcc .yes
   170  007a c230               	rep #$30
   171                          	!al
   172  007c 290f00             	and #$000f
   173  007f 48                 	pha
   174  0080 a303               	lda 3,s
   175  0082 0a                 	asl
   176  0083 0a                 	asl
   177  0084 0a                 	asl
   178  0085 0a                 	asl
   179  0086 0301               	ora 1,s
   180  0088 8303               	sta 3,s
   181  008a 68                 	pla
   182  008b e220               	sep #$20			;fall thru to yes on 4th nibble
   183                          	!as
   184  008d 202900             	jsr parse_getchar	;check to see if next char is a . so we can specify ranges
   185  0090 c92e               	cmp #'.'
   186  0092 d004               	bne .yes
   187  0094 a980               	lda #$80
   188  0096 8535               	sta monrange
   189                          .yes
   190  0098 7a                 	ply					;get 16 bit work address off of stack
   191  0099 38                 	sec					;got address, return
   192  009a 60                 	rts
   193                          .no
   194  009b 7a                 	ply					;clear stack
   195  009c 18                 	clc					;no address found, return
   196  009d 60                 	rts
   197                          parse_getnib
   198  009e 202900             	jsr parse_getchar
   199                          parse_getnib2			;enter here after we've thrown away leading spaces
   200  00a1 c920               	cmp #' '
   201  00a3 f021               	beq .outrng			;space = end of value
   202  00a5 c92e               	cmp #'.'
   203  00a7 d006               	bne .notrange
   204  00a9 a980               	lda #$80
   205  00ab 8535               	sta monrange		;this is the start of a range specification
   206  00ad 18                 	clc
   207  00ae 60                 	rts
   208                          .notrange
   209  00af c941               	cmp #$41
   210  00b1 900b               	bcc .outrnga
   211  00b3 c947               	cmp #$47
   212  00b5 b007               	bcs .outrnga
   213  00b7 38                 	sec
   214  00b8 e907               	sbc #$07			;in range of A-F
   215                          .success
   216  00ba 290f               	and #$0f
   217  00bc 38                 	sec
   218  00bd 60                 	rts
   219                          .outrnga				;test if 0-9
   220  00be c930               	cmp #$30
   221  00c0 9004               	bcc .outrng
   222  00c2 c93a               	cmp #$3a
   223  00c4 90f4               	bcc .success		;less than 3a, but >= 30, else fall thru to outrng
   224                          .outrng
   225  00c6 18                 	clc
   226  00c7 60                 	rts
   227                          	
   228                          prdumpaddr
   229  00c8 a53c               	lda mondump_h			;print long address
   230  00ca 202306             	jsr+2 prhex
   231  00cd a92f               	lda #'/'
   232  00cf 8f12fc1b           	sta IO_CON_CHAROUT
   233  00d3 8f13fc1b           	sta IO_CON_REGISTER
   234  00d7 a63a               	ldx mondump
   235  00d9 201906             	jsr+2 prhex16
   236  00dc a92d               	lda #'-'
   237  00de 8f12fc1b           	sta IO_CON_CHAROUT
   238  00e2 8f13fc1b           	sta IO_CON_REGISTER
   239  00e6 a920               	lda #' '
   240  00e8 8f12fc1b           	sta IO_CON_CHAROUT
   241  00ec 8f13fc1b           	sta IO_CON_REGISTER
   242  00f0 60                 	rts
   243                          	
   244                          adjdumpaddr					;add 8 to dump address
   245  00f1 c230               	rep #$30
   246                          	!al
   247  00f3 a53a               	lda mondump
   248  00f5 18                 	clc
   249  00f6 690800             	adc #$0008
   250  00f9 853a               	sta mondump
   251  00fb e220               	sep #$20
   252                          	!as
   253  00fd 08                 	php						;save carry state.. did we carry to the bank?
   254  00fe a53c               	lda mondump_h
   255  0100 6900               	adc #$00
   256  0102 853c               	sta mondump_h
   257  0104 28                 	plp
   258  0105 60                 	rts
   259                          
   260                          	!zone fpcmd
   261                          fphelp
   262  0106 a23716             	ldx #fphelpmsg
   263  0109 863d               	stx dpla
   264  010b a91c               	lda #$1c
   265  010d 853f               	sta dpla_h
   266  010f 228c131c           	jsl l_prcdpla
   267  0113 4c2004             	jmp moncmd
   268                          fpcmd
   269  0116 202900             	jsr parse_getchar
   270  0119 c93f               	cmp #'?'
   271  011b f0e9               	beq fphelp
   272  011d c944               	cmp #'D'
   273  011f d003               	bne .fpcmd1
   274  0121 4c9902             	jmp fpdisp
   275                          .fpcmd1
   276  0124 c943               	cmp #'C'
   277  0126 d003               	bne .fpcmd2
   278  0128 4c7402             	jmp fploadconst
   279                          .fpcmd2
   280  012b c92a               	cmp #'*'
   281  012d d003               	bne .fpcmd6
   282  012f 4c0802             	jmp fpmultiply
   283                          .fpcmd6
   284  0132 c92f               	cmp #'/'
   285  0134 d003               	bne .fpcmd5
   286  0136 4c2302             	jmp fpdivide
   287                          .fpcmd5
   288  0139 c92b               	cmp #'+'
   289  013b d003               	bne .fpcmd4
   290  013d 4c3e02             	jmp fpadd
   291                          .fpcmd4
   292  0140 c92d               	cmp #'-'
   293  0142 d003               	bne .fpcmd3
   294  0144 4c5902             	jmp fpsubtract
   295                          .fpcmd3
   296  0147 c94e               	cmp #'N'
   297  0149 d003               	bne .fpcmdln
   298  014b 4cd201             	jmp fpln
   299                          .fpcmdln
   300  014e c945               	cmp #'E'
   301  0150 d003               	bne .fpcmdexp
   302  0152 4ced01             	jmp fpexp
   303                          .fpcmdexp
   304  0155 c949               	cmp #'I'
   305  0157 f043               	beq fpiload
   306  0159 c956               	cmp #'V'
   307  015b f05a               	beq fpisave
   308  015d 4cb403             	jmp monerror			;unrecognized FP command so fall thru to syntax error
   309                          
   310                          fpgetmask					;construct mask from size specifier, carry set if unregognized
   311  0160 202900             	jsr parse_getchar
   312  0163 c946               	cmp #'F'
   313  0165 d006               	bne .local1
   314  0167 a900               	lda #$00
   315  0169 8529               	sta fpmask				;set bits 5/7 of fp mask to 0
   316  016b 8016               	bra .local4
   317                          .local1
   318  016d c944               	cmp #'D'
   319  016f d006               	bne .local2
   320  0171 a980               	lda #$80				;bit 7=1, bit 5=0
   321  0173 8529               	sta fpmask
   322  0175 800c               	bra .local4
   323                          .local2
   324  0177 c945               	cmp #'E'
   325  0179 d006               	bne .local3
   326  017b a920               	lda #$20				;bit 7=0, bit 5=1
   327  017d 8529               	sta fpmask
   328  017f 8002               	bra .local4
   329                          .local3
   330  0181 38                 	sec						;unknown size
   331  0182 60                 	rts
   332                          .local4
   333  0183 18                 	clc
   334  0184 60                 	rts
   335                          	
   336                          fpgetregspec
   337  0185 202900             	jsr parse_getchar		;set fpregspec to 00 or 40 depending on register specified
   338  0188 c941               	cmp #'A'
   339  018a d004               	bne .localgrs1
   340  018c 6428               	stz fpregspec
   341  018e 8008               	bra .localgrs3
   342                          .localgrs1
   343  0190 c942               	cmp #'B'
   344  0192 d006               	bne .localgrs4
   345  0194 a940               	lda #$40
   346  0196 8528               	sta fpregspec
   347                          .localgrs3
   348  0198 18                 	clc
   349  0199 60                 	rts
   350                          .localgrs4
   351  019a 38                 	sec
   352  019b 60                 	rts
   353                          
   354                          fpiload
   355  019c 206001             	jsr fpgetmask
   356  019f 9003               	bcc .fpil1
   357  01a1 4cb403             	jmp monerror
   358                          .fpil1
   359  01a4 208501             	jsr fpgetregspec
   360  01a7 9003               	bcc .fpil2
   361  01a9 4cb403             	jmp monerror
   362                          .fpil2
   363  01ac a529               	lda fpmask
   364  01ae 0528               	ora fpregspec
   365  01b0 8f47fc1b           	sta IO_FP_ILOAD
   366  01b4 4c2004             	jmp moncmd
   367                          
   368                          fpisave
   369  01b7 206001             	jsr fpgetmask
   370  01ba 9003               	bcc .fpis1
   371  01bc 4cb403             	jmp monerror
   372                          .fpis1
   373  01bf 208501             	jsr fpgetregspec
   374  01c2 9003               	bcc .fpis2
   375  01c4 4cb403             	jmp monerror
   376                          .fpis2
   377  01c7 a529               	lda fpmask
   378  01c9 0528               	ora fpregspec
   379  01cb 8f48fc1b           	sta IO_FP_ISAVE
   380  01cf 4c2004             	jmp moncmd
   381                          
   382                          fpln
   383  01d2 206001             	jsr fpgetmask
   384  01d5 9003               	bcc .fpln1
   385  01d7 4cb403             	jmp monerror
   386                          .fpln1
   387  01da 208501             	jsr fpgetregspec
   388  01dd 9003               	bcc .fpln2
   389  01df 4cb403             	jmp monerror
   390                          .fpln2
   391  01e2 a529               	lda fpmask
   392  01e4 0528               	ora fpregspec
   393  01e6 8f46fc1b           	sta IO_FP_LN
   394  01ea 4c2004             	jmp moncmd
   395                          
   396                          fpexp
   397  01ed 206001             	jsr fpgetmask
   398  01f0 9003               	bcc .fpexp1
   399  01f2 4cb403             	jmp monerror
   400                          .fpexp1
   401  01f5 208501             	jsr fpgetregspec
   402  01f8 9003               	bcc .fpexp2
   403  01fa 4cb403             	jmp monerror
   404                          .fpexp2
   405  01fd a529               	lda fpmask
   406  01ff 0528               	ora fpregspec
   407  0201 8f49fc1b           	sta IO_FP_EXP
   408  0205 4c2004             	jmp moncmd
   409                          
   410                          fpmultiply
   411  0208 206001             	jsr fpgetmask
   412  020b 9003               	bcc .fpmultiply1
   413  020d 4cb403             	jmp monerror
   414                          .fpmultiply1
   415  0210 208501             	jsr fpgetregspec
   416  0213 9003               	bcc .fpmultiply2
   417  0215 4cb403             	jmp monerror
   418                          .fpmultiply2
   419  0218 a529               	lda fpmask
   420  021a 0528               	ora fpregspec
   421  021c 8f42fc1b           	sta IO_FP_MULTIPLY
   422  0220 4c2004             	jmp moncmd
   423                          	
   424                          fpdivide
   425  0223 206001             	jsr fpgetmask
   426  0226 9003               	bcc .fpdivide1
   427  0228 4cb403             	jmp monerror
   428                          .fpdivide1
   429  022b 208501             	jsr fpgetregspec
   430  022e 9003               	bcc .fpdivide2
   431  0230 4cb403             	jmp monerror
   432                          .fpdivide2
   433  0233 a529               	lda fpmask
   434  0235 0528               	ora fpregspec
   435  0237 8f43fc1b           	sta IO_FP_DIVIDE
   436  023b 4c2004             	jmp moncmd
   437                          	
   438                          fpadd
   439  023e 206001             	jsr fpgetmask
   440  0241 9003               	bcc .fpadd1
   441  0243 4cb403             	jmp monerror
   442                          .fpadd1
   443  0246 208501             	jsr fpgetregspec
   444  0249 9003               	bcc .fpadd2
   445  024b 4cb403             	jmp monerror
   446                          .fpadd2
   447  024e a529               	lda fpmask
   448  0250 0528               	ora fpregspec
   449  0252 8f44fc1b           	sta IO_FP_ADD
   450  0256 4c2004             	jmp moncmd
   451                          	
   452                          fpsubtract
   453  0259 206001             	jsr fpgetmask
   454  025c 9003               	bcc .fpsubtract1
   455  025e 4cb403             	jmp monerror
   456                          .fpsubtract1
   457  0261 208501             	jsr fpgetregspec
   458  0264 9003               	bcc .fpsubtract2
   459  0266 4cb403             	jmp monerror
   460                          .fpsubtract2
   461  0269 a529               	lda fpmask
   462  026b 0528               	ora fpregspec
   463  026d 8f45fc1b           	sta IO_FP_SUBTRACT
   464  0271 4c2004             	jmp moncmd
   465                          	
   466                          fploadconst
   467  0274 206001             	jsr fpgetmask
   468  0277 9003               	bcc .fploadconst1
   469  0279 4cb403             	jmp monerror
   470                          .fploadconst1
   471  027c 208501             	jsr fpgetregspec
   472  027f 9003               	bcc .fploadconst2
   473  0281 4cb403             	jmp monerror
   474                          .fploadconst2
   475  0284 203800             	jsr parse_addr			;get const specifier
   476  0287 c230               	rep #$30
   477  0289 98                 	tya
   478  028a e220               	sep #$20
   479  028c 291f               	and #$1f				;we're only interested in values 0-31
   480  028e 0529               	ora fpmask
   481  0290 0528               	ora fpregspec
   482  0292 8f40fc1b           	sta IO_FP_INIT_CONSTANT
   483  0296 4c2004             	jmp moncmd
   484                          
   485                          fpdisp
   486  0299 206001             	jsr fpgetmask
   487  029c 9022               	bcc fpdisp2
   488  029e 4cb403             	jmp monerror
   489                          fpfacctxt
   490  02a1 464143433a20       	!tx "FACC: "
   491  02a7 00                 	!byte $00
   492                          fpfargtxt
   493  02a8 464152473a20       	!tx "FARG: "
   494  02ae 00                 	!byte $00
   495                          fpcondtxt
   496  02af 4650434f4e443a20   	!tx "FPCOND: "
   497  02b7 00                 	!byte $00
   498                          fpinttxt
   499  02b8 4650494e543a20     	!tx "FPINT: "
   500  02bf 00                 	!byte $00
   501                          fpdisp2
   502  02c0 a2a102             	ldx #fpfacctxt			;print FACC: tag
   503  02c3 863d               	stx dpla
   504  02c5 a91c               	lda #$1c
   505  02c7 853f               	sta dpla_h
   506  02c9 228c131c           	jsl l_prcdpla
   507  02cd a20900             	ldx #9
   508  02d0 a529               	lda fpmask
   509  02d2 2920               	and #$20
   510  02d4 d00c               	bne .facchex			;bit 5 set, so fall through and print 10 bytes
   511  02d6 a20700             	ldx #7
   512  02d9 a529               	lda fpmask
   513  02db 2980               	and #$80
   514  02dd d003               	bne .facchex			;bit 5 clear, but bit 7 set, print 8 bytes
   515  02df a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   516                          .facchex					;print X number of hex bytes in reverse order
   517  02e2 bfe0fc1b           	lda FPACCUMULATOR,x
   518  02e6 202306             	jsr+2 prhex
   519  02e9 ca                 	dex
   520  02ea 10f6               	bpl .facchex
   521  02ec a529               	lda fpmask
   522  02ee 8f41fc1b           	sta IO_FP_TO_ASCII
   523  02f2 a92f               	lda #'/'
   524  02f4 8f12fc1b           	sta IO_CON_CHAROUT
   525  02f8 8f13fc1b           	sta IO_CON_REGISTER
   526  02fc a2c0fc             	ldx #FPASCII_LO16
   527  02ff 863d               	stx dpla
   528  0301 a91b               	lda #$1b
   529  0303 853f               	sta dpla_h
   530  0305 228c131c           	jsl l_prcdpla
   531  0309 8f17fc1b           	sta IO_CON_CR
   532                          	
   533  030d a2a802             	ldx #fpfargtxt			;print FARG: tag
   534  0310 863d               	stx dpla
   535  0312 a91c               	lda #$1c
   536  0314 853f               	sta dpla_h
   537  0316 228c131c           	jsl l_prcdpla
   538  031a a20900             	ldx #9
   539  031d a529               	lda fpmask
   540  031f 2920               	and #$20
   541  0321 d00c               	bne .farghex			;bit 5 set, so fall through and print 10 bytes
   542  0323 a20700             	ldx #7
   543  0326 a529               	lda fpmask
   544  0328 2980               	and #$80
   545  032a d003               	bne .farghex			;bit 5 clear, but bit 7 set, print 8 bytes
   546  032c a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   547                          .farghex					;print X number of hex bytes in reverse order
   548  032f bff0fc1b           	lda FPARGUMENT,x
   549  0333 202306             	jsr+2 prhex
   550  0336 ca                 	dex
   551  0337 10f6               	bpl .farghex
   552  0339 a529               	lda fpmask
   553  033b 0940               	ora #$40				;select FARG this time
   554  033d 8f41fc1b           	sta IO_FP_TO_ASCII
   555  0341 a92f               	lda #'/'
   556  0343 8f12fc1b           	sta IO_CON_CHAROUT
   557  0347 8f13fc1b           	sta IO_CON_REGISTER
   558  034b a2c0fc             	ldx #FPASCII_LO16
   559  034e 863d               	stx dpla
   560  0350 a91b               	lda #$1b
   561  0352 853f               	sta dpla_h
   562  0354 228c131c           	jsl l_prcdpla
   563  0358 8f17fc1b           	sta IO_CON_CR
   564                          	
   565  035c a2af02             	ldx #fpcondtxt			;print FPCOND: tag
   566  035f 863d               	stx dpla
   567  0361 a91c               	lda #$1c
   568  0363 853f               	sta dpla_h
   569  0365 228c131c           	jsl l_prcdpla
   570  0369 a920               	lda #' '
   571  036b 8f12fc1b           	sta IO_CON_CHAROUT
   572  036f 8f13fc1b           	sta IO_CON_REGISTER
   573  0373 afbffc1b           	lda FPCOND
   574  0377 202306             	jsr+2 prhex
   575  037a 8f17fc1b           	sta IO_CON_CR
   576                          	
   577  037e a2b802             	ldx #fpinttxt			;print FPINT tab
   578  0381 863d               	stx dpla
   579  0383 a91c               	lda #$1c
   580  0385 853f               	sta dpla_h
   581  0387 228c131c           	jsl l_prcdpla
   582  038b a920               	lda #' '
   583  038d 8f12fc1b           	sta IO_CON_CHAROUT
   584  0391 8f13fc1b           	sta IO_CON_REGISTER
   585  0395 a20700             	ldx #7
   586                          .fpdisp3
   587  0398 bfd8fc1b           	lda FPINT,x
   588  039c 202306             	jsr+2 prhex
   589  039f ca                 	dex
   590  03a0 10f6               	bpl .fpdisp3
   591  03a2 8f17fc1b           	sta IO_CON_CR
   592                          	
   593  03a6 4c2004             	jmp moncmd
   594                          	
   595                          bankcmd
   596  03a9 203800             	jsr parse_addr
   597  03ac 9006               	bcc monerror
   598  03ae 98                 	tya
   599  03af 853c               	sta mondump_h
   600  03b1 4c2004             	jmp moncmd
   601                          monerror
   602  03b4 a2c403             	ldx #monsynerr
   603  03b7 863d               	stx dpla
   604  03b9 a91c               	lda #$1c
   605  03bb 853f               	sta dpla_h
   606  03bd 228c131c           	jsl l_prcdpla
   607  03c1 4c2004             	jmp moncmd
   608                          monsynerr
   609  03c4 53796e7461782065...	!tx "Syntax error!"
   610  03d1 0d00               	!byte $0d, $00
   611                          
   612                          colorcmd
   613  03d3 203800             	jsr parse_addr
   614  03d6 90dc               	bcc monerror
   615  03d8 98                 	tya
   616  03d9 8f11fc1b           	sta IO_CON_COLOR
   617  03dd 4c2004             	jmp moncmd
   618                          	
   619                          modecmd
   620  03e0 203800             	jsr parse_addr
   621  03e3 90cf               	bcc monerror
   622  03e5 98                 	tya
   623  03e6 c908               	cmp #$08
   624  03e8 90ca               	bcc monerror
   625  03ea c90a               	cmp #$0a
   626  03ec b0c6               	bcs monerror
   627  03ee 8f20fc1b           	sta IO_VIDMODE
   628  03f2 a900               	lda #$00
   629  03f4 8f14fc1b           	sta IO_CON_CURSORH
   630  03f8 8f15fc1b           	sta IO_CON_CURSORV
   631  03fc a920               	lda #$20
   632  03fe 8f12fc1b           	sta IO_CON_CHAROUT
   633  0402 8f10fc1b           	sta IO_CON_CLS
   634  0406 4c2004             	jmp moncmd
   635                          	
   636                          monstart				;main entry point for system monitor
   637  0409 4b                 	phk
   638  040a ab                 	plb
   639  040b c210               	rep #$10
   640                          	!rl
   641  040d e220               	sep #$20
   642                          	!as
   643  040f a20000             	ldx #$0000
   644  0412 863a               	stx mondump
   645  0414 a91c               	lda #$1c
   646  0416 853c               	sta mondump_h
   647  0418 a944               	lda #'D'
   648  041a 8536               	sta monlast
   649  041c 642d               	stz alarge			;disassemble/assemble immediates as 8 bit until REP says otherwise
   650  041e 642e               	stz xlarge
   651                          	
   652                          	!zone moncmd
   653                          moncmd
   654  0420 a92a               	lda #promptchar
   655  0422 8f12fc1b           	sta IO_CON_CHAROUT
   656  0426 8f13fc1b           	sta IO_CON_REGISTER
   657  042a 220a131c           	jsl l_getline
   658  042e 22e8121c           	jsl l_ucline
   659  0432 201f00             	jsr parse_setup
   660  0435 202900             	jsr parse_getchar
   661                          .local3
   662  0438 c951               	cmp #'Q'
   663  043a f070               	beq haltcmd
   664  043c c944               	cmp #'D'
   665  043e d003               	bne .local4
   666  0440 4c6805             	jmp+2 dumpcmd
   667                          .local4
   668  0443 c90d               	cmp #$0d
   669  0445 d008               	bne .local2
   670  0447 a536               	lda monlast			;recall previously executed command
   671  0449 c920               	cmp #$20			;make sure it isn't a control character
   672  044b b0eb               	bcs .local3			;and retry it
   673  044d 80d1               	bra moncmd			;else recycle and try a new command
   674                          .local2
   675  044f c941               	cmp #'A'
   676  0451 f07f               	beq asciidumpcmd
   677  0453 c942               	cmp #'B'
   678  0455 d003               	bne .local5
   679  0457 4ca903             	jmp+2 bankcmd
   680                          .local5
   681  045a c943               	cmp #'C'
   682  045c d003               	bne .local6
   683  045e 4cd303             	jmp+2 colorcmd
   684                          .local6
   685  0461 c94d               	cmp #'M'
   686  0463 d003               	bne .local7
   687  0465 4ce003             	jmp+2 modecmd
   688                          .local7
   689  0468 c945               	cmp #'E'
   690  046a d003               	bne .local8
   691  046c 4c4306             	jmp+2 entercmd
   692                          .local8
   693  046f c94c               	cmp #'L'
   694  0471 d003               	bne .local9
   695  0473 4c7106             	jmp+2 listcmd
   696                          .local9
   697  0476 c93f               	cmp #'?'
   698  0478 f022               	beq helpcmd
   699  047a c946               	cmp #'F'
   700  047c f018               	beq .localfp
   701  047e c947               	cmp #'G'
   702  0480 d003               	bne .local10
   703  0482 4c580f             	jmp gocmd
   704                          .local10
   705  0485 c921               	cmp #'!'
   706  0487 d003               	bne .local11
   707  0489 4c3310             	jmp asmcmd
   708                          .local11
   709  048c c957               	cmp #'W'
   710  048e d003               	bne .local12
   711  0490 4ccb0f             	jmp widthcmd
   712                          .local12
   713  0493 4c2004             	jmp moncmd
   714                          .localfp
   715  0496 201601             	jsr fpcmd
   716  0499 4c2004             	jmp moncmd
   717                          	
   718                          helpcmd
   719  049c a24014             	ldx #helpmsg
   720  049f 863d               	stx dpla
   721  04a1 a91c               	lda #$1c
   722  04a3 853f               	sta dpla_h
   723  04a5 228c131c           	jsl l_prcdpla
   724  04a9 4c2004             	jmp moncmd
   725                          	
   726                          haltcmd
   727  04ac a2ba04             	ldx #haltmsg
   728  04af 863d               	stx dpla
   729  04b1 a91c               	lda #$1c
   730  04b3 853f               	sta dpla_h
   731  04b5 228c131c           	jsl l_prcdpla
   732  04b9 db                 	stp
   733                          haltmsg
   734  04ba 48616c74696e6720...	!tx "Halting 65816 engine.."
   735  04d0 0d00               	!byte $0d,$00
   736                          	
   737                          	!zone asciidumpcmd
   738                          asciidumpcmd
   739  04d2 8536               	sta monlast
   740  04d4 203800             	jsr parse_addr
   741  04d7 9021               	bcc .local3
   742  04d9 843a               	sty mondump
   743  04db 8433               	sty rangehigh
   744  04dd 2435               	bit monrange			;user asking for a range?
   745  04df 1019               	bpl .local3
   746  04e1 203800             	jsr parse_addr			;get the remaining half of the range
   747  04e4 8433               	sty rangehigh
   748  04e6 a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   749  04e8 8535               	sta monrange
   750  04ea a433               	ldy rangehigh
   751  04ec d003               	bne .local6
   752  04ee 4cb403             	jmp+2 monerror			;top of range can't be zero
   753                          .local6
   754  04f1 a43a               	ldy mondump
   755  04f3 c433               	cpy rangehigh
   756  04f5 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   757  04f7 4cb403             	jmp+2 monerror
   758                          .local3
   759  04fa 20c800             	jsr prdumpaddr
   760  04fd a00000             	ldy #$0000
   761                          .local2
   762  0500 b73a               	lda [mondump],y
   763  0502 c920               	cmp #$20
   764  0504 b002               	bcs .local4
   765  0506 a92e               	lda #'.'				;substitute control character with a period
   766                          .local4
   767  0508 8f12fc1b           	sta IO_CON_CHAROUT
   768  050c 8f13fc1b           	sta IO_CON_REGISTER
   769  0510 c8                 	iny
   770  0511 af20fc1b           	lda IO_VIDMODE
   771  0515 c909               	cmp #$09
   772  0517 d007               	bne .lores1
   773  0519 c04000             	cpy #$0040
   774  051c d0e2               	bne .local2
   775  051e 8005               	bra .lores2
   776                          .lores1
   777  0520 c01000             	cpy #$0010
   778  0523 d0db               	bne .local2
   779                          .lores2
   780  0525 8f17fc1b           	sta IO_CON_CR
   781  0529 20f100             	jsr adjdumpaddr
   782  052c b035               	bcs .local5				;carry to bank, exit even if we're processing a range
   783  052e 20f100             	jsr adjdumpaddr
   784  0531 b030               	bcs .local5	
   785  0533 af20fc1b           	lda IO_VIDMODE
   786  0537 c909               	cmp #$09
   787  0539 d01e               	bne .lores3
   788  053b 20f100             	jsr adjdumpaddr
   789  053e b023               	bcs .local5	
   790  0540 20f100             	jsr adjdumpaddr
   791  0543 b01e               	bcs .local5	
   792  0545 20f100             	jsr adjdumpaddr
   793  0548 b019               	bcs .local5	
   794  054a 20f100             	jsr adjdumpaddr
   795  054d b014               	bcs .local5	
   796  054f 20f100             	jsr adjdumpaddr
   797  0552 b00f               	bcs .local5	
   798  0554 20f100             	jsr adjdumpaddr
   799  0557 b00a               	bcs .local5	
   800                          .lores3
   801  0559 2435               	bit monrange			;ranges on?
   802  055b 1006               	bpl .local5
   803  055d a433               	ldy rangehigh
   804  055f c43a               	cpy mondump
   805  0561 b097               	bcs .local3
   806                          .local5
   807  0563 6435               	stz monrange
   808  0565 4c2004             	jmp moncmd
   809                          	
   810                          	!zone dumpcmd
   811                          dumpcmd
   812  0568 8536               	sta monlast
   813  056a 203800             	jsr parse_addr
   814  056d 9021               	bcc .local3
   815  056f 843a               	sty mondump				;if address was specified, store 16 bit y at low 16 bits of mondump address
   816  0571 8433               	sty rangehigh
   817  0573 2435               	bit monrange			;user asking for a range?
   818  0575 1019               	bpl .local3
   819  0577 203800             	jsr parse_addr			;get the remaining half of the range
   820  057a 8433               	sty rangehigh
   821  057c a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   822  057e 8535               	sta monrange
   823  0580 a433               	ldy rangehigh
   824  0582 d003               	bne .local6
   825  0584 4cb403             	jmp+2 monerror			;top of range can't be zero
   826                          .local6
   827  0587 a43a               	ldy mondump
   828  0589 c433               	cpy rangehigh
   829  058b 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   830  058d 4cb403             	jmp+2 monerror
   831                          .local3
   832  0590 20c800             	jsr prdumpaddr
   833  0593 a00000             	ldy #$0000
   834                          .local2
   835  0596 b73a               	lda [mondump],y
   836  0598 202306             	jsr+2 prhex
   837  059b a920               	lda #' '
   838  059d 8f12fc1b           	sta IO_CON_CHAROUT
   839  05a1 8f13fc1b           	sta IO_CON_REGISTER
   840  05a5 c8                 	iny
   841  05a6 af20fc1b           	lda IO_VIDMODE
   842  05aa c909               	cmp #$09
   843  05ac d03e               	bne .lores1
   844  05ae c01000             	cpy #$0010
   845  05b1 d0e3               	bne .local2
   846  05b3 a920               	lda #' '
   847  05b5 8f12fc1b           	sta IO_CON_CHAROUT
   848  05b9 8f13fc1b           	sta IO_CON_REGISTER
   849  05bd a92d               	lda #'-'
   850  05bf 8f12fc1b           	sta IO_CON_CHAROUT
   851  05c3 8f13fc1b           	sta IO_CON_REGISTER
   852  05c7 a920               	lda #' '
   853  05c9 8f12fc1b           	sta IO_CON_CHAROUT
   854  05cd 8f13fc1b           	sta IO_CON_REGISTER
   855  05d1 a00000             	ldy #$0000				;print 16 bytes as ASCII... bonus when in mode 9!
   856                          .asc2
   857  05d4 b73a               	lda [mondump],y
   858  05d6 c920               	cmp #$20
   859  05d8 b002               	bcs .asc4
   860  05da a92e               	lda #'.'				;substitute control character with a period
   861                          .asc4
   862  05dc 8f12fc1b           	sta IO_CON_CHAROUT
   863  05e0 8f13fc1b           	sta IO_CON_REGISTER
   864  05e4 c8                 	iny
   865  05e5 c01000             	cpy #$0010
   866  05e8 d0ea               	bne .asc2
   867  05ea 8005               	bra .lores2
   868                          .lores1
   869  05ec c00800             	cpy #$0008
   870  05ef d0a5               	bne .local2
   871                          .lores2
   872  05f1 8f17fc1b           	sta IO_CON_CR
   873  05f5 20f100             	jsr adjdumpaddr
   874  05f8 b01a               	bcs .local5				;carry to bank, exit even if we're processing a range
   875  05fa af20fc1b           	lda IO_VIDMODE
   876  05fe c909               	cmp #$09
   877  0600 d005               	bne .lores3
   878  0602 20f100             	jsr adjdumpaddr
   879  0605 b00d               	bcs .local5
   880                          .lores3
   881  0607 2435               	bit monrange			;ranges on?
   882  0609 1009               	bpl .local5
   883  060b a433               	ldy rangehigh
   884  060d c43a               	cpy mondump
   885  060f 9003               	bcc .local5
   886  0611 4c9005             	jmp+2 .local3
   887                          .local5
   888  0614 6435               	stz monrange
   889  0616 4c2004             	jmp moncmd
   890                          	
   891                          prhex16
   892  0619 c230               	rep #$30
   893  061b 8a                 	txa
   894  061c e220               	sep #$20
   895  061e eb                 	xba
   896  061f 202306             	jsr+2 prhex
   897  0622 eb                 	xba
   898                          prhex
   899  0623 48                 	pha
   900  0624 4a                 	lsr
   901  0625 4a                 	lsr
   902  0626 4a                 	lsr
   903  0627 4a                 	lsr
   904  0628 202e06             	jsr+2 prhexnib
   905  062b 68                 	pla
   906  062c 290f               	and #$0f
   907                          prhexnib
   908  062e 0930               	ora #$30
   909  0630 c93a               	cmp #$3a
   910  0632 9003               	bcc prhexnofix
   911  0634 18                 	clc
   912  0635 6907               	adc #$07
   913                          prhexnofix
   914  0637 8f12fc1b           	sta IO_CON_CHAROUT
   915  063b 8f13fc1b           	sta IO_CON_REGISTER
   916  063f 60                 	rts
   917                          
   918                          	!zone entercmd
   919                          .local1
   920  0640 4cb403             	jmp monerror
   921                          entercmd
   922  0643 203800             	jsr parse_addr
   923  0646 90f8               	bcc .local1			;address is mandatory
   924  0648 2435               	bit monrange
   925  064a 30f4               	bmi .local1			;ranges not allowed
   926  064c 8430               	sty enterbytes
   927  064e a53c               	lda mondump_h
   928  0650 8532               	sta enterbytes_h	;retrieve bank from mondump
   929                          .local2
   930  0652 203800             	jsr parse_addr		;start grabbing bytes
   931  0655 9017               	bcc .enterdone
   932  0657 2435               	bit monrange
   933  0659 30e5               	bmi .local1			;stop that happening here too
   934  065b c230               	rep #$30
   935  065d 98                 	tya
   936  065e e220               	sep #$20			;get low byte of parsed address into A
   937  0660 8730               	sta [enterbytes]
   938  0662 e630               	inc enterbytes
   939  0664 d006               	bne .local3
   940  0666 e631               	inc enterbytes_m
   941  0668 d002               	bne .local3
   942  066a e632               	inc enterbytes_h
   943                          .local3
   944  066c 80e4               	bra .local2
   945                          .enterdone
   946  066e 4c2004             	jmp moncmd
   947                          	
   948                          	!zone listcmd
   949                          listcmd
   950  0671 20fb0e             	jsr gethex24
   951  0674 9003               	bcc .listmany				;address is optional (6 digits sets the bank too)
   952  0676 20490f             	jsr setaddr
   953                          .listmany
   954  0679 af20fc1b           	lda IO_VIDMODE
   955  067d c909               	cmp #$09
   956  067f d005               	bne .listmany1
   957  0681 a22000             	ldx #32
   958  0684 8003               	bra .listmany2
   959                          .listmany1
   960  0686 a20f00             	ldx #15
   961                          .listmany2
   962  0689 da                 	phx
   963  068a 209406             	jsr+2 .listsingle
   964  068d fa                 	plx
   965  068e ca                 	dex
   966  068f d0f8               	bne .listmany2
   967  0691 4c2004             	jmp moncmd
   968                          listone					;(the assembler lists through here too)
   969                          .listsingle
   970  0694 a00000             	ldy #$0000
   971  0697 20c800             	jsr prdumpaddr
   972  069a a73a               	lda [mondump]			;follow REP/SEP so immediates have the right size
   973  069c c9c2               	cmp #$c2
   974  069e f017               	beq .trrep
   975  06a0 c9e2               	cmp #$e2
   976  06a2 d02a               	bne .trdone
   977  06a4 a00100             	ldy #$0001
   978  06a7 b73a               	lda [mondump],y
   979  06a9 8920               	bit #$20
   980  06ab f002               	beq .trs1
   981  06ad 642d               	stz alarge
   982                          .trs1
   983  06af 8910               	bit #$10
   984  06b1 f01b               	beq .trdone
   985  06b3 642e               	stz xlarge
   986  06b5 8017               	bra .trdone
   987                          .trrep
   988  06b7 a00100             	ldy #$0001
   989  06ba b73a               	lda [mondump],y
   990  06bc aa                 	tax
   991  06bd 2920               	and #$20
   992  06bf f004               	beq .trr1
   993  06c1 a980               	lda #$80
   994  06c3 852d               	sta alarge
   995                          .trr1
   996  06c5 8a                 	txa
   997  06c6 2910               	and #$10
   998  06c8 f004               	beq .trdone
   999  06ca a980               	lda #$80
  1000  06cc 852e               	sta xlarge
  1001                          .trdone
  1002  06ce a900               	lda #$00
  1003  06d0 eb                 	xba					;clear B
  1004  06d1 a73a               	lda [mondump]				;get opcode
  1005  06d3 48                 	pha					;save opcode
  1006  06d4 aa                 	tax
  1007  06d5 bd6d0b             	lda mnemlenmode,x
  1008  06d8 4a                 	lsr
  1009  06d9 4a                 	lsr
  1010  06da 4a                 	lsr
  1011  06db 4a                 	lsr
  1012  06dc 4a                 	lsr					;isolage opcode len
  1013  06dd 852f               	sta scratch1
  1014  06df a73a               	lda [mondump]
  1015  06e1 200e0b             	jsr+2 is816
  1016  06e4 a52f               	lda scratch1
  1017  06e6 aa                 	tax
  1018  06e7 a00000             	ldy #$0000
  1019                          .nextbyte
  1020  06ea b73a               	lda [mondump],y
  1021  06ec 202306             	jsr prhex			;print hex
  1022  06ef a920               	lda #' '
  1023  06f1 8f12fc1b           	sta IO_CON_CHAROUT
  1024  06f5 8f13fc1b           	sta IO_CON_REGISTER	;print space
  1025  06f9 c8                 	iny
  1026  06fa ca                 	dex
  1027  06fb d0ed               	bne .nextbyte
  1028  06fd a916               	lda #$16
  1029  06ff 8f14fc1b           	sta IO_CON_CURSORH	;tab over
  1030  0703 68                 	pla					;get opcode back
  1031  0704 aa                 	tax
  1032  0705 bd6d0c             	lda mnemlist,x
  1033  0708 8530               	sta enterbytes
  1034  070a 6431               	stz enterbytes_m	;save for 16 bit add
  1035  070c da                 	phx					;stash our opcode
  1036  070d c230               	rep #$30
  1037                          	!al
  1038  070f 29ff00             	and #$00ff			;switch to 16 bits, clear top
  1039  0712 0a                 	asl
  1040  0713 18                 	clc
  1041  0714 6530               	adc enterbytes		;multiply by 3
  1042  0716 aa                 	tax
  1043  0717 e220               	sep #$20
  1044                          	!as
  1045  0719 bd6d0d             	lda mnems, x
  1046  071c 8f12fc1b           	sta IO_CON_CHAROUT
  1047  0720 8f13fc1b           	sta IO_CON_REGISTER
  1048  0724 e8                 	inx
  1049  0725 bd6d0d             	lda mnems, x
  1050  0728 8f12fc1b           	sta IO_CON_CHAROUT
  1051  072c 8f13fc1b           	sta IO_CON_REGISTER
  1052  0730 e8                 	inx
  1053  0731 bd6d0d             	lda mnems, x
  1054  0734 8f12fc1b           	sta IO_CON_CHAROUT
  1055  0738 8f13fc1b           	sta IO_CON_REGISTER
  1056  073c a920               	lda #' '
  1057  073e 8f12fc1b           	sta IO_CON_CHAROUT
  1058  0742 8f13fc1b           	sta IO_CON_REGISTER
  1059  0746 fa                 	plx					;get our opcode back in index
  1060  0747 a900               	lda #$00
  1061  0749 eb                 	xba					;clear top byte of A if it's dirty
  1062  074a bd6d0b             	lda mnemlenmode,x
  1063  074d 291f               	and #$1f			;isolate the addressing mode
  1064  074f 0a                 	asl					;multiply by two
  1065  0750 aa                 	tax
  1066  0751 fc3f0b             	jsr (listamod,x)
  1067  0754 af20fc1b           	lda IO_VIDMODE
  1068  0758 c909               	cmp #$09
  1069  075a d01f               	bne .fixup1
  1070  075c a925               	lda #$25
  1071  075e 8f14fc1b           	sta IO_CON_CURSORH		;tab over and print our bytes as ASCII in 80 column mode
  1072  0762 e230               	sep #$30				;8 bit indexes here
  1073                          	!rs
  1074  0764 a000               	ldy #$00				;print disassembly bytes as ASCII... bonus when in mode 9!
  1075                          .asc2
  1076  0766 b73a               	lda [mondump],y
  1077  0768 c920               	cmp #$20
  1078  076a b002               	bcs .asc4
  1079  076c a92e               	lda #'.'				;substitute control character with a period
  1080                          .asc4
  1081  076e 8f12fc1b           	sta IO_CON_CHAROUT
  1082  0772 8f13fc1b           	sta IO_CON_REGISTER
  1083  0776 c8                 	iny
  1084  0777 c42f               	cpy scratch1
  1085  0779 d0eb               	bne .asc2
  1086                          .fixup1
  1087  077b c210               	rep #$10
  1088                          	!rl
  1089  077d 8f17fc1b           	sta IO_CON_CR
  1090                          .fixup
  1091  0781 a52f               	lda scratch1		;get our fixup
  1092  0783 18                 	clc
  1093  0784 653a               	adc mondump
  1094  0786 853a               	sta mondump
  1095  0788 a53b               	lda mondump_m
  1096  078a 6900               	adc #$00
  1097  078c 853b               	sta mondump_m
  1098  078e a53c               	lda mondump_h
  1099  0790 6900               	adc #$00
  1100  0792 853c               	sta mondump_h
  1101                          .goback
  1102  0794 60                 	rts
  1103                          
  1104                          amod0
  1105  0795 a924               	lda #'$'
  1106  0797 8f12fc1b           	sta IO_CON_CHAROUT
  1107  079b 8f13fc1b           	sta IO_CON_REGISTER
  1108  079f a00100             	ldy #$0001
  1109  07a2 b73a               	lda [mondump],y
  1110  07a4 202306             	jsr prhex
  1111  07a7 60                 	rts
  1112                          amod1
  1113  07a8 a928               	lda #'('
  1114  07aa 8f12fc1b           	sta IO_CON_CHAROUT
  1115  07ae 8f13fc1b           	sta IO_CON_REGISTER
  1116  07b2 a924               	lda #'$'
  1117  07b4 8f12fc1b           	sta IO_CON_CHAROUT
  1118  07b8 8f13fc1b           	sta IO_CON_REGISTER
  1119  07bc a00100             	ldy #$0001
  1120  07bf b73a               	lda [mondump],y
  1121  07c1 202306             	jsr prhex
  1122  07c4 a92c               	lda #','
  1123  07c6 8f12fc1b           	sta IO_CON_CHAROUT
  1124  07ca 8f13fc1b           	sta IO_CON_REGISTER
  1125  07ce a958               	lda #'X'
  1126  07d0 8f12fc1b           	sta IO_CON_CHAROUT
  1127  07d4 8f13fc1b           	sta IO_CON_REGISTER
  1128  07d8 a929               	lda #')'
  1129  07da 8f12fc1b           	sta IO_CON_CHAROUT
  1130  07de 8f13fc1b           	sta IO_CON_REGISTER
  1131  07e2 60                 	rts
  1132                          amod2
  1133  07e3 a00100             	ldy #$0001
  1134  07e6 b73a               	lda [mondump],y
  1135  07e8 202306             	jsr prhex
  1136  07eb a92c               	lda #','
  1137  07ed 8f12fc1b           	sta IO_CON_CHAROUT
  1138  07f1 8f13fc1b           	sta IO_CON_REGISTER
  1139  07f5 a953               	lda #'S'
  1140  07f7 8f12fc1b           	sta IO_CON_CHAROUT
  1141  07fb 8f13fc1b           	sta IO_CON_REGISTER
  1142  07ff 60                 	rts
  1143                          amod3
  1144  0800 a95b               	lda #'['
  1145  0802 8f12fc1b           	sta IO_CON_CHAROUT
  1146  0806 8f13fc1b           	sta IO_CON_REGISTER
  1147  080a a924               	lda #'$'
  1148  080c 8f12fc1b           	sta IO_CON_CHAROUT
  1149  0810 8f13fc1b           	sta IO_CON_REGISTER
  1150  0814 a00100             	ldy #$0001
  1151  0817 b73a               	lda [mondump],y
  1152  0819 202306             	jsr prhex
  1153  081c a95d               	lda #']'
  1154  081e 8f12fc1b           	sta IO_CON_CHAROUT
  1155  0822 8f13fc1b           	sta IO_CON_REGISTER
  1156                          amod4
  1157  0826 60                 	rts
  1158                          	!zone amod5
  1159                          amod5
  1160  0827 a923               	lda #'#'
  1161  0829 8f12fc1b           	sta IO_CON_CHAROUT
  1162  082d 8f13fc1b           	sta IO_CON_REGISTER
  1163  0831 a924               	lda #'$'
  1164  0833 8f12fc1b           	sta IO_CON_CHAROUT
  1165  0837 8f13fc1b           	sta IO_CON_REGISTER
  1166  083b a52f               	lda scratch1
  1167  083d c902               	cmp #$02
  1168  083f f008               	beq .amod508
  1169                          .amod516
  1170  0841 a00200             	ldy #$0002
  1171  0844 b73a               	lda [mondump],y
  1172  0846 202306             	jsr prhex
  1173                          .amod508
  1174  0849 a00100             	ldy #$0001
  1175  084c b73a               	lda [mondump],y
  1176  084e 202306             	jsr prhex
  1177  0851 60                 	rts
  1178                          amod6
  1179  0852 a924               	lda #'$'
  1180  0854 8f12fc1b           	sta IO_CON_CHAROUT
  1181  0858 8f13fc1b           	sta IO_CON_REGISTER
  1182  085c a00200             	ldy #$0002
  1183  085f b73a               	lda [mondump],y
  1184  0861 202306             	jsr prhex
  1185  0864 88                 	dey
  1186  0865 b73a               	lda [mondump],y
  1187  0867 4c2306             	jmp prhex
  1188                          amod7
  1189  086a a924               	lda #'$'
  1190  086c 8f12fc1b           	sta IO_CON_CHAROUT
  1191  0870 8f13fc1b           	sta IO_CON_REGISTER
  1192  0874 a00300             	ldy #$0003
  1193  0877 b73a               	lda [mondump],y
  1194  0879 202306             	jsr prhex
  1195  087c 88                 	dey
  1196  087d b73a               	lda [mondump],y
  1197  087f 202306             	jsr prhex
  1198  0882 88                 	dey
  1199  0883 b73a               	lda [mondump],y
  1200  0885 4c2306             	jmp prhex
  1201                          amod11
  1202  0888 a00300             	ldy #$0003
  1203  088b 842a               	sty scratch2			;number of bytes to bump offset
  1204  088d a00200             	ldy #$0002
  1205  0890 b73a               	lda [mondump],y
  1206  0892 eb                 	xba
  1207  0893 88                 	dey
  1208  0894 b73a               	lda [mondump],y
  1209  0896 8014               	bra amod8nosign
  1210                          amod8
  1211  0898 a00200             	ldy #$0002
  1212  089b 842a               	sty scratch2
  1213  089d a900               	lda #$00
  1214  089f eb                 	xba						;clear high byte of A
  1215                          amod8a
  1216  08a0 a00100             	ldy #$0001
  1217  08a3 b73a               	lda [mondump],y			;get rel byte
  1218  08a5 1005               	bpl amod8nosign
  1219  08a7 48                 	pha
  1220  08a8 a9ff               	lda #$ff
  1221  08aa eb                 	xba						;sign extend if negative
  1222  08ab 68                 	pla
  1223                          amod8nosign
  1224  08ac c230               	rep #$30
  1225                          	!al
  1226  08ae 18                 	clc
  1227  08af 653a               	adc mondump				;add to our current disassembly address
  1228  08b1 18                 	clc
  1229  08b2 652a               	adc scratch2			;add offset for instruction size
  1230  08b4 aa                 	tax
  1231  08b5 e220               	sep #$20
  1232                          	!as
  1233  08b7 a924               	lda #'$'
  1234  08b9 8f12fc1b           	sta IO_CON_CHAROUT
  1235  08bd 8f13fc1b           	sta IO_CON_REGISTER
  1236  08c1 201906             	jsr prhex16
  1237  08c4 60                 	rts
  1238                          amod9
  1239  08c5 a928               	lda #'('
  1240  08c7 8f12fc1b           	sta IO_CON_CHAROUT
  1241  08cb 8f13fc1b           	sta IO_CON_REGISTER
  1242  08cf a924               	lda #'$'
  1243  08d1 8f12fc1b           	sta IO_CON_CHAROUT
  1244  08d5 8f13fc1b           	sta IO_CON_REGISTER
  1245  08d9 a00100             	ldy #$0001
  1246  08dc b73a               	lda [mondump],y
  1247  08de 202306             	jsr prhex
  1248  08e1 a929               	lda #')'
  1249  08e3 8f12fc1b           	sta IO_CON_CHAROUT
  1250  08e7 8f13fc1b           	sta IO_CON_REGISTER
  1251  08eb a92c               	lda #','
  1252  08ed 8f12fc1b           	sta IO_CON_CHAROUT
  1253  08f1 8f13fc1b           	sta IO_CON_REGISTER
  1254  08f5 a959               	lda #'Y'
  1255  08f7 8f12fc1b           	sta IO_CON_CHAROUT
  1256  08fb 8f13fc1b           	sta IO_CON_REGISTER
  1257  08ff 60                 	rts
  1258                          amoda
  1259  0900 a928               	lda #'('
  1260  0902 8f12fc1b           	sta IO_CON_CHAROUT
  1261  0906 8f13fc1b           	sta IO_CON_REGISTER
  1262  090a a924               	lda #'$'
  1263  090c 8f12fc1b           	sta IO_CON_CHAROUT
  1264  0910 8f13fc1b           	sta IO_CON_REGISTER
  1265  0914 a00100             	ldy #$0001
  1266  0917 b73a               	lda [mondump],y
  1267  0919 202306             	jsr prhex
  1268  091c a929               	lda #')'
  1269  091e 8f12fc1b           	sta IO_CON_CHAROUT
  1270  0922 8f13fc1b           	sta IO_CON_REGISTER
  1271  0926 60                 	rts
  1272                          amodb
  1273  0927 a928               	lda #'('
  1274  0929 8f12fc1b           	sta IO_CON_CHAROUT
  1275  092d 8f13fc1b           	sta IO_CON_REGISTER
  1276  0931 a924               	lda #'$'
  1277  0933 8f12fc1b           	sta IO_CON_CHAROUT
  1278  0937 8f13fc1b           	sta IO_CON_REGISTER
  1279  093b a00100             	ldy #$0001
  1280  093e b73a               	lda [mondump],y
  1281  0940 202306             	jsr prhex
  1282  0943 a92c               	lda #','
  1283  0945 8f12fc1b           	sta IO_CON_CHAROUT
  1284  0949 8f13fc1b           	sta IO_CON_REGISTER
  1285  094d a953               	lda #'S'
  1286  094f 8f12fc1b           	sta IO_CON_CHAROUT
  1287  0953 8f13fc1b           	sta IO_CON_REGISTER
  1288  0957 a929               	lda #')'
  1289  0959 8f12fc1b           	sta IO_CON_CHAROUT
  1290  095d 8f13fc1b           	sta IO_CON_REGISTER
  1291  0961 a92c               	lda #','
  1292  0963 8f12fc1b           	sta IO_CON_CHAROUT
  1293  0967 8f13fc1b           	sta IO_CON_REGISTER
  1294  096b a959               	lda #'Y'
  1295  096d 8f12fc1b           	sta IO_CON_CHAROUT
  1296  0971 8f13fc1b           	sta IO_CON_REGISTER
  1297  0975 60                 	rts
  1298                          amodc
  1299  0976 a924               	lda #'$'
  1300  0978 8f12fc1b           	sta IO_CON_CHAROUT
  1301  097c 8f13fc1b           	sta IO_CON_REGISTER
  1302  0980 a00100             	ldy #$0001
  1303  0983 b73a               	lda [mondump],y
  1304  0985 202306             	jsr prhex
  1305  0988 a92c               	lda #','
  1306  098a 8f12fc1b           	sta IO_CON_CHAROUT
  1307  098e 8f13fc1b           	sta IO_CON_REGISTER
  1308  0992 a958               	lda #'X'
  1309  0994 8f12fc1b           	sta IO_CON_CHAROUT
  1310  0998 8f13fc1b           	sta IO_CON_REGISTER
  1311  099c 60                 	rts
  1312                          amodd
  1313  099d a95b               	lda #'['
  1314  099f 8f12fc1b           	sta IO_CON_CHAROUT
  1315  09a3 8f13fc1b           	sta IO_CON_REGISTER
  1316  09a7 a924               	lda #'$'
  1317  09a9 8f12fc1b           	sta IO_CON_CHAROUT
  1318  09ad 8f13fc1b           	sta IO_CON_REGISTER
  1319  09b1 a00100             	ldy #$0001
  1320  09b4 b73a               	lda [mondump],y
  1321  09b6 202306             	jsr prhex
  1322  09b9 a95d               	lda #']'
  1323  09bb 8f12fc1b           	sta IO_CON_CHAROUT
  1324  09bf 8f13fc1b           	sta IO_CON_REGISTER
  1325  09c3 a92c               	lda #','
  1326  09c5 8f12fc1b           	sta IO_CON_CHAROUT
  1327  09c9 8f13fc1b           	sta IO_CON_REGISTER
  1328  09cd a959               	lda #'Y'
  1329  09cf 8f12fc1b           	sta IO_CON_CHAROUT
  1330  09d3 8f13fc1b           	sta IO_CON_REGISTER
  1331  09d7 60                 	rts
  1332                          amode
  1333  09d8 a924               	lda #'$'
  1334  09da 8f12fc1b           	sta IO_CON_CHAROUT
  1335  09de 8f13fc1b           	sta IO_CON_REGISTER
  1336  09e2 a00200             	ldy #$0002
  1337  09e5 b73a               	lda [mondump],y
  1338  09e7 202306             	jsr prhex
  1339  09ea 88                 	dey
  1340  09eb b73a               	lda [mondump],y
  1341  09ed 202306             	jsr prhex
  1342  09f0 a92c               	lda #','
  1343  09f2 8f12fc1b           	sta IO_CON_CHAROUT
  1344  09f6 8f13fc1b           	sta IO_CON_REGISTER
  1345  09fa a958               	lda #'X'
  1346  09fc 8f12fc1b           	sta IO_CON_CHAROUT
  1347  0a00 8f13fc1b           	sta IO_CON_REGISTER
  1348  0a04 60                 	rts
  1349                          amodf
  1350  0a05 a924               	lda #'$'
  1351  0a07 8f12fc1b           	sta IO_CON_CHAROUT
  1352  0a0b 8f13fc1b           	sta IO_CON_REGISTER
  1353  0a0f a00200             	ldy #$0002
  1354  0a12 b73a               	lda [mondump],y
  1355  0a14 202306             	jsr prhex
  1356  0a17 88                 	dey
  1357  0a18 b73a               	lda [mondump],y
  1358  0a1a 202306             	jsr prhex
  1359  0a1d a92c               	lda #','
  1360  0a1f 8f12fc1b           	sta IO_CON_CHAROUT
  1361  0a23 8f13fc1b           	sta IO_CON_REGISTER
  1362  0a27 a959               	lda #'Y'
  1363  0a29 8f12fc1b           	sta IO_CON_CHAROUT
  1364  0a2d 8f13fc1b           	sta IO_CON_REGISTER
  1365  0a31 60                 	rts
  1366                          amod10
  1367  0a32 a924               	lda #'$'
  1368  0a34 8f12fc1b           	sta IO_CON_CHAROUT
  1369  0a38 8f13fc1b           	sta IO_CON_REGISTER
  1370  0a3c a00300             	ldy #$0003
  1371  0a3f b73a               	lda [mondump],y
  1372  0a41 202306             	jsr prhex
  1373  0a44 88                 	dey
  1374  0a45 b73a               	lda [mondump],y
  1375  0a47 202306             	jsr prhex
  1376  0a4a 88                 	dey
  1377  0a4b b73a               	lda [mondump],y
  1378  0a4d 202306             	jsr prhex
  1379  0a50 a92c               	lda #','
  1380  0a52 8f12fc1b           	sta IO_CON_CHAROUT
  1381  0a56 8f13fc1b           	sta IO_CON_REGISTER
  1382  0a5a a958               	lda #'X'
  1383  0a5c 8f12fc1b           	sta IO_CON_CHAROUT
  1384  0a60 8f13fc1b           	sta IO_CON_REGISTER
  1385  0a64 60                 	rts
  1386                          amod12
  1387  0a65 a928               	lda #'('
  1388  0a67 8f12fc1b           	sta IO_CON_CHAROUT
  1389  0a6b 8f13fc1b           	sta IO_CON_REGISTER
  1390  0a6f a924               	lda #'$'
  1391  0a71 8f12fc1b           	sta IO_CON_CHAROUT
  1392  0a75 8f13fc1b           	sta IO_CON_REGISTER
  1393  0a79 a00200             	ldy #$0002
  1394  0a7c b73a               	lda [mondump],y
  1395  0a7e 202306             	jsr prhex
  1396  0a81 88                 	dey
  1397  0a82 b73a               	lda [mondump],y
  1398  0a84 202306             	jsr prhex
  1399  0a87 a929               	lda #')'
  1400  0a89 8f12fc1b           	sta IO_CON_CHAROUT
  1401  0a8d 8f13fc1b           	sta IO_CON_REGISTER
  1402  0a91 60                 	rts
  1403                          amod13
  1404  0a92 a928               	lda #'('
  1405  0a94 8f12fc1b           	sta IO_CON_CHAROUT
  1406  0a98 8f13fc1b           	sta IO_CON_REGISTER
  1407  0a9c a924               	lda #'$'
  1408  0a9e 8f12fc1b           	sta IO_CON_CHAROUT
  1409  0aa2 8f13fc1b           	sta IO_CON_REGISTER
  1410  0aa6 a00200             	ldy #$0002
  1411  0aa9 b73a               	lda [mondump],y
  1412  0aab 202306             	jsr prhex
  1413  0aae 88                 	dey
  1414  0aaf b73a               	lda [mondump],y
  1415  0ab1 202306             	jsr prhex
  1416  0ab4 a92c               	lda #','
  1417  0ab6 8f12fc1b           	sta IO_CON_CHAROUT
  1418  0aba 8f13fc1b           	sta IO_CON_REGISTER
  1419  0abe a958               	lda #'X'
  1420  0ac0 8f12fc1b           	sta IO_CON_CHAROUT
  1421  0ac4 8f13fc1b           	sta IO_CON_REGISTER
  1422  0ac8 a929               	lda #')'
  1423  0aca 8f12fc1b           	sta IO_CON_CHAROUT
  1424  0ace 8f13fc1b           	sta IO_CON_REGISTER
  1425  0ad2 60                 	rts
  1426                          amod14
  1427  0ad3 a924               	lda #'$'
  1428  0ad5 8f12fc1b           	sta IO_CON_CHAROUT
  1429  0ad9 8f13fc1b           	sta IO_CON_REGISTER
  1430  0add a00100             	ldy #$0001
  1431  0ae0 b73a               	lda [mondump],y
  1432  0ae2 202306             	jsr prhex
  1433  0ae5 a92c               	lda #','
  1434  0ae7 8f12fc1b           	sta IO_CON_CHAROUT
  1435  0aeb 8f13fc1b           	sta IO_CON_REGISTER
  1436  0aef a959               	lda #'Y'
  1437  0af1 8f12fc1b           	sta IO_CON_CHAROUT
  1438  0af5 8f13fc1b           	sta IO_CON_REGISTER
  1439  0af9 60                 	rts
  1440                          	
  1441                          						;test branches for disassembly purposes..
  1442  0afa 70d7               	bvs amod14
  1443  0afc 7010               	bvs is816
  1444  0afe 7092               	bvs amod13
  1445  0b00 703d               	bvs listamod
  1446  0b02 6260ff             	per amod12
  1447  0b05 620600             	per is816
  1448  0b08 6227ff             	per amod10
  1449  0b0b 623100             	per listamod
  1450                          	
  1451                          	!zone is816
  1452                          is816
  1453  0b0e 48                 	pha
  1454  0b0f 291f               	and #$1f
  1455  0b11 c909               	cmp #$09				;09, 29, 49, etc?
  1456  0b13 d006               	bne .testx
  1457  0b15 242d               	bit alarge				;16 bit?
  1458  0b17 3020               	bmi .is16
  1459  0b19 1018               	bpl .is8
  1460                          .testx
  1461  0b1b 68                 	pla
  1462  0b1c 48                 	pha
  1463  0b1d c9a0               	cmp #$a0
  1464  0b1f f00e               	beq .isx
  1465  0b21 c9a2               	cmp #$a2
  1466  0b23 f00a               	beq .isx
  1467  0b25 c9c0               	cmp #$c0
  1468  0b27 f006               	beq .isx
  1469  0b29 c9e0               	cmp #$e0
  1470  0b2b f002               	beq .isx
  1471  0b2d 68                 	pla						;made it here, not an accumulator or index instruction
  1472  0b2e 60                 	rts
  1473                          .isx
  1474  0b2f 242e               	bit xlarge
  1475  0b31 3006               	bmi .is16				;or else fall thru
  1476                          .is8
  1477  0b33 a902               	lda #$2
  1478  0b35 852f               	sta scratch1
  1479  0b37 68                 	pla
  1480  0b38 60                 	rts
  1481                          .is16
  1482  0b39 a903               	lda #$3
  1483  0b3b 852f               	sta scratch1
  1484  0b3d 68                 	pla
  1485  0b3e 60                 	rts
  1486                          	
  1487                          listamod
  1488  0b3f 9507               	!16 amod0			;$xx
  1489  0b41 a807               	!16 amod1			;($xx,X)
  1490  0b43 e307               	!16 amod2			;x,S
  1491  0b45 0008               	!16 amod3			;[$xx]
  1492  0b47 2608               	!16 amod4			;implied
  1493  0b49 2708               	!16 amod5			;#$xx (or #$yyxx)
  1494  0b4b 5208               	!16 amod6			;$yyxx
  1495  0b4d 6a08               	!16 amod7			;$zzyyxx
  1496  0b4f 9808               	!16 amod8			;rel8
  1497  0b51 c508               	!16 amod9			;($xx),Y
  1498  0b53 0009               	!16 amoda			;($xx)
  1499  0b55 2709               	!16 amodb			;(xx,S),Y
  1500  0b57 7609               	!16 amodc			;$xx,X
  1501  0b59 9d09               	!16 amodd			;[$xx],Y
  1502  0b5b d809               	!16 amode			;$yyxx,X
  1503  0b5d 050a               	!16 amodf			;$yyxx,Y
  1504  0b5f 320a               	!16 amod10			;$zzyyxx,X
  1505  0b61 8808               	!16 amod11			;rel16
  1506  0b63 650a               	!16 amod12			;($yyxx)
  1507  0b65 920a               	!16 amod13			;($yyxx,X)
  1508  0b67 d30a               	!16 amod14			;$xx,Y
  1509  0b69 870e               	!16 amod15			;[$yyxx]
  1510  0b6b a40e               	!16 amod16			;$ss,$dd (MVN/MVP: source bank, destination bank)
  1511                          	
  1512                          mnemlenmode
  1513  0b6d 40                 	!byte %01000000		;00 brk 2/$xx
  1514  0b6e 41                 	!byte %01000001		;01 ora 2/($xx,x)
  1515  0b6f 40                 	!byte %01000000		;02 cop 2/$xx
  1516  0b70 42                 	!byte %01000010		;03 ora 2/x,s
  1517  0b71 40                 	!byte %01000000		;04 tsb 2/$xx
  1518  0b72 40                 	!byte %01000000		;05 ora 2/$xx
  1519  0b73 40                 	!byte %01000000		;06 asl 2/$xx
  1520  0b74 43                 	!byte %01000011		;07 ora 2/[$xx]
  1521  0b75 24                 	!byte %00100100		;08 php 1
  1522  0b76 45                 	!byte %01000101		;09 ora 2/#imm
  1523  0b77 24                 	!byte %00100100		;0a asl 1
  1524  0b78 24                 	!byte %00100100		;0b phd 1
  1525  0b79 66                 	!byte %01100110		;0c tsb 3/$yyxx
  1526  0b7a 66                 	!byte %01100110		;0d ora 3/$yyxx
  1527  0b7b 66                 	!byte %01100110		;0e asl 3/$yyxx
  1528  0b7c 87                 	!byte %10000111		;0f ora 4/$zzyyxx
  1529  0b7d 48                 	!byte %01001000		;10 bpl 2/rel8
  1530  0b7e 49                 	!byte %01001001		;11 ora 2/($xx),Y
  1531  0b7f 4a                 	!byte %01001010		;12 ora 2/($xx)
  1532  0b80 4b                 	!byte %01001011		;13 ora 2/(x,s),Y
  1533  0b81 40                 	!byte %01000000		;14 trb 2/$xx
  1534  0b82 4c                 	!byte %01001100		;15 ora 2/$xx,X
  1535  0b83 4c                 	!byte %01001100		;16 asl 2/$xx,X
  1536  0b84 4d                 	!byte %01001101		;17 ora 2/[$xx],Y
  1537  0b85 24                 	!byte %00100100		;18 clc 1
  1538  0b86 6f                 	!byte %01101111		;19 ora 3/$yyxx,Y
  1539  0b87 24                 	!byte %00100100		;1a inc 1
  1540  0b88 24                 	!byte %00100100		;1b tcs 1
  1541  0b89 66                 	!byte %01100110		;1c trb 3/$yyxx
  1542  0b8a 6e                 	!byte %01101110		;1d ora 3/$yyxx,X
  1543  0b8b 6e                 	!byte %01101110		;1e asl 3/$yyxx,X
  1544  0b8c 90                 	!byte %10010000		;1f ora 4/$zzyyxx,X
  1545  0b8d 66                 	!byte %01100110		;20 jsr 3/$yyxx
  1546  0b8e 41                 	!byte %01000001		;21 and 2/($xx,x)
  1547  0b8f 87                 	!byte %10000111		;22 jsl 4/$zzyyxx
  1548  0b90 42                 	!byte %01000010		;23 and 2/x,s
  1549  0b91 40                 	!byte %01000000		;24 bit 2/$xx
  1550  0b92 40                 	!byte %01000000		;25 and 2/$xx
  1551  0b93 40                 	!byte %01000000		;26 rol 2/$xx
  1552  0b94 43                 	!byte %01000011		;27 and 2/[$xx]
  1553  0b95 24                 	!byte %00100100		;28 plp 1
  1554  0b96 45                 	!byte %01000101		;29 and 2/#imm
  1555  0b97 24                 	!byte %00100100		;2a rol 1
  1556  0b98 24                 	!byte %00100100		;2b pld 1
  1557  0b99 66                 	!byte %01100110		;2c bit 3/$yyxx
  1558  0b9a 66                 	!byte %01100110		;2d and 3/$yyxx
  1559  0b9b 66                 	!byte %01100110		;2e rol 3/$yyxx
  1560  0b9c 87                 	!byte %10000111		;2f and 4/$zzyyxx
  1561  0b9d 48                 	!byte %01001000		;30 bmi 2/rel8
  1562  0b9e 49                 	!byte %01001001		;31 and 2/($xx),Y
  1563  0b9f 4a                 	!byte %01001010		;32 and 2/($xx)
  1564  0ba0 4b                 	!byte %01001011		;33 and 2/(x,s),Y
  1565  0ba1 4c                 	!byte %01001100		;34 bit 2/$xx,X
  1566  0ba2 4c                 	!byte %01001100		;35 and 2/$xx,X
  1567  0ba3 4c                 	!byte %01001100		;36 rol 2/$xx,X
  1568  0ba4 4d                 	!byte %01001101		;37 and 2/[$xx],Y
  1569  0ba5 24                 	!byte %00100100		;38 sec 1
  1570  0ba6 6f                 	!byte %01101111		;39 and 3/$yyxx,Y
  1571  0ba7 24                 	!byte %00100100		;3a dec 1
  1572  0ba8 24                 	!byte %00100100		;3b tsc 1
  1573  0ba9 6e                 	!byte %01101110		;3c bit 3/$yyxx,X
  1574  0baa 6e                 	!byte %01101110		;3d and 3/$yyxx,X
  1575  0bab 6e                 	!byte %01101110		;3e rol 3/$yyxx,X
  1576  0bac 90                 	!byte %10010000		;3f and 4/$zzyyxx,X
  1577  0bad 24                 	!byte %00100100		;40 rti 1
  1578  0bae 41                 	!byte %01000001		;41 eor 2/($xx,x)
  1579  0baf 40                 	!byte %01000000		;42 wdm 2/$00
  1580  0bb0 42                 	!byte %01000010		;43 eor 2/x,s
  1581  0bb1 76                 	!byte %01110110		;44 mvp 3/$ss,$dd
  1582  0bb2 40                 	!byte %01000000		;45 eor 2/$xx
  1583  0bb3 40                 	!byte %01000000		;46 lsr 2/$xx
  1584  0bb4 43                 	!byte %01000011		;47 eor 2/[$xx]
  1585  0bb5 24                 	!byte %00100100		;48 pha 1
  1586  0bb6 45                 	!byte %01000101		;49 eor 2/#imm
  1587  0bb7 24                 	!byte %00100100		;4a lsr 1
  1588  0bb8 24                 	!byte %00100100		;4b phk 1
  1589  0bb9 66                 	!byte %01100110		;4c jmp 3/$yyxx
  1590  0bba 66                 	!byte %01100110		;4d eor 3/$yyxx
  1591  0bbb 66                 	!byte %01100110		;4e lsr 3/$yyxx
  1592  0bbc 87                 	!byte %10000111		;4f eor 4/$zzyyxx
  1593  0bbd 48                 	!byte %01001000		;50 bvc 2/rel8
  1594  0bbe 49                 	!byte %01001001		;51 eor 2/($xx),Y
  1595  0bbf 4a                 	!byte %01001010		;52 eor 2/($xx)
  1596  0bc0 4b                 	!byte %01001011		;53 eor 2/(x,s),Y
  1597  0bc1 76                 	!byte %01110110		;54 mvn 3/$ss,$dd
  1598  0bc2 4c                 	!byte %01001100		;55 eor 2/$xx,X
  1599  0bc3 4c                 	!byte %01001100		;56 lsr 2/$xx,X
  1600  0bc4 4d                 	!byte %01001101		;57 eor 2/[$xx],Y
  1601  0bc5 24                 	!byte %00100100		;58 cli 1
  1602  0bc6 6f                 	!byte %01101111		;59 eor 3/$yyxx,Y
  1603  0bc7 24                 	!byte %00100100		;5a phy 1
  1604  0bc8 24                 	!byte %00100100		;5b tcd 1
  1605  0bc9 87                 	!byte %10000111		;5c jml 4/$zzyyxx
  1606  0bca 6e                 	!byte %01101110		;5d eor 3/$yyxx,X
  1607  0bcb 6e                 	!byte %01101110		;5e lsr 3/$yyxx,X
  1608  0bcc 90                 	!byte %10010000		;5f eor 4/$zzyyxx,X
  1609  0bcd 24                 	!byte %00100100		;60 rts
  1610  0bce 41                 	!byte %01000001		;61 adc 2/($xx,x)
  1611  0bcf 71                 	!byte %01110001		;62 per 3/rel16
  1612  0bd0 42                 	!byte %01000010		;63 adc 2/x,s
  1613  0bd1 40                 	!byte %01000000		;64 stz 2/$xx
  1614  0bd2 40                 	!byte %01000000		;65 adc 2/$xx
  1615  0bd3 40                 	!byte %01000000		;66 ror 2/$xx
  1616  0bd4 43                 	!byte %01000011		;67 adc 2/[$xx]
  1617  0bd5 24                 	!byte %00100100		;68 pla 1
  1618  0bd6 45                 	!byte %01000101		;69 adc 2/#imm
  1619  0bd7 24                 	!byte %00100100		;6a ror 1
  1620  0bd8 24                 	!byte %00100100		;6b rtl 1
  1621  0bd9 72                 	!byte %01110010		;6c jmp 3/($yyxx)
  1622  0bda 66                 	!byte %01100110		;6d adc 3/$yyxx
  1623  0bdb 66                 	!byte %01100110		;6e ror 3/$yyxx
  1624  0bdc 87                 	!byte %10000111		;6f adc 4/$zzyyxx
  1625  0bdd 48                 	!byte %01001000		;70 bvs 2/rel8
  1626  0bde 49                 	!byte %01001001		;71 adc 2/($xx),Y
  1627  0bdf 4a                 	!byte %01001010		;72 adc 2/($xx)
  1628  0be0 4b                 	!byte %01001011		;73 adc 2/(x,s),Y
  1629  0be1 4c                 	!byte %01001100		;74 stz 2/$xx,X
  1630  0be2 4c                 	!byte %01001100		;75 adc 2/$xx,X
  1631  0be3 4c                 	!byte %01001100		;76 ror 2/$xx,X
  1632  0be4 4d                 	!byte %01001101		;77 adc 2/[$xx],Y
  1633  0be5 24                 	!byte %00100100		;78 sei 1
  1634  0be6 6f                 	!byte %01101111		;79 adc 3/$yyxx,Y
  1635  0be7 24                 	!byte %00100100		;7a ply 1
  1636  0be8 24                 	!byte %00100100		;7b tdc 1
  1637  0be9 73                 	!byte %01110011		;7c jmp 3/($yyxx,X)
  1638  0bea 6e                 	!byte %01101110		;7d adc 3/$yyxx,X
  1639  0beb 6e                 	!byte %01101110		;7e lsr 3/$yyxx,X
  1640  0bec 90                 	!byte %10010000		;7f adc 4/$zzyyxx,X
  1641  0bed 48                 	!byte %01001000		;80 bra 2/rel8
  1642  0bee 41                 	!byte %01000001		;81 sta 2/($xx,x)
  1643  0bef 71                 	!byte %01110001		;82 brl 3/rel16
  1644  0bf0 42                 	!byte %01000010		;83 sta 2/x,s
  1645  0bf1 40                 	!byte %01000000		;84 sty 2/$xx
  1646  0bf2 40                 	!byte %01000000		;85 sta 2/$xx
  1647  0bf3 40                 	!byte %01000000		;86 stx 2/$xx
  1648  0bf4 43                 	!byte %01000011		;87 sta 2/[$xx]
  1649  0bf5 24                 	!byte %00100100		;88 dey 1
  1650  0bf6 45                 	!byte %01000101		;89 bit 2/#imm
  1651  0bf7 24                 	!byte %00100100		;8a txa 1
  1652  0bf8 24                 	!byte %00100100		;8b phb 1
  1653  0bf9 66                 	!byte %01100110		;8c sty 3/$yyxx
  1654  0bfa 66                 	!byte %01100110		;8d sta 3/$yyxx
  1655  0bfb 66                 	!byte %01100110		;8e stx 3/$yyxx
  1656  0bfc 87                 	!byte %10000111		;8f sta 4/$zzyyxx
  1657  0bfd 48                 	!byte %01001000		;90 bcc 2/rel8
  1658  0bfe 49                 	!byte %01001001		;91 sta 2/($xx),Y
  1659  0bff 4a                 	!byte %01001010		;92 sta 2/($xx)
  1660  0c00 4b                 	!byte %01001011		;93 sta 2/(x,s),Y
  1661  0c01 4c                 	!byte %01001100		;94 sty 2/$xx,X
  1662  0c02 4c                 	!byte %01001100		;95 sta 2/$xx,X
  1663  0c03 54                 	!byte %01010100		;96 stx 2/$xx,Y
  1664  0c04 4d                 	!byte %01001101		;97 sta 2/[$xx],Y
  1665  0c05 24                 	!byte %00100100		;98 txa 1
  1666  0c06 6f                 	!byte %01101111		;99 sta 3/$yyxx,Y
  1667  0c07 24                 	!byte %00100100		;9a txs 1
  1668  0c08 24                 	!byte %00100100		;9b txy 1
  1669  0c09 66                 	!byte %01100110		;9c stz 3/$yyxx
  1670  0c0a 6e                 	!byte %01101110		;9d sta 3/$yyxx,X
  1671  0c0b 6e                 	!byte %01101110		;9e stz 3/$yyxx,X
  1672  0c0c 90                 	!byte %10010000		;9f sta 4/$zzyyxx,X
  1673  0c0d 45                 	!byte %01000101		;a0 ldy 2/#imm
  1674  0c0e 41                 	!byte %01000001		;a1 lda 2/($xx,x)
  1675  0c0f 45                 	!byte %01000101		;a2 ldx 2/#imm
  1676  0c10 42                 	!byte %01000010		;a3 lda 2/x,s
  1677  0c11 40                 	!byte %01000000		;a4 ldy 2/$xx
  1678  0c12 40                 	!byte %01000000		;a5 sta 2/$xx
  1679  0c13 40                 	!byte %01000000		;a6 ldx 2/$xx
  1680  0c14 43                 	!byte %01000011		;a7 lda 2/[$xx]
  1681  0c15 24                 	!byte %00100100		;a8 tay 1
  1682  0c16 45                 	!byte %01000101		;a9 lda 2/#imm
  1683  0c17 24                 	!byte %00100100		;aa tax 1
  1684  0c18 24                 	!byte %00100100		;ab plb 1
  1685  0c19 66                 	!byte %01100110		;ac ldy 3/$yyxx
  1686  0c1a 66                 	!byte %01100110		;ad lda 3/$yyxx
  1687  0c1b 66                 	!byte %01100110		;ae ldx 3/$yyxx
  1688  0c1c 87                 	!byte %10000111		;af lda 4/$zzyyxx
  1689  0c1d 48                 	!byte %01001000		;b0 bcs 2/rel8
  1690  0c1e 49                 	!byte %01001001		;b1 lda 2/($xx),Y
  1691  0c1f 4a                 	!byte %01001010		;b2 lda 2/($xx)
  1692  0c20 4b                 	!byte %01001011		;b3 lda 2/(x,s),Y
  1693  0c21 4c                 	!byte %01001100		;b4 ldy 2/$xx,X
  1694  0c22 4c                 	!byte %01001100		;b5 lda 2/$xx,X
  1695  0c23 54                 	!byte %01010100		;b6 ldx 2/$xx,Y
  1696  0c24 4d                 	!byte %01001101		;b7 lda 2/[$xx],Y
  1697  0c25 24                 	!byte %00100100		;b8 clv 1
  1698  0c26 6f                 	!byte %01101111		;b9 lda 3/$yyxx,Y
  1699  0c27 24                 	!byte %00100100		;ba tsx 1
  1700  0c28 24                 	!byte %00100100		;bb tyx 1
  1701  0c29 6e                 	!byte %01101110		;bc ldy 3/$yyxx,X
  1702  0c2a 6e                 	!byte %01101110		;bd lda 3/$yyxx,X
  1703  0c2b 6f                 	!byte %01101111		;be ldx 3/$yyxx,Y
  1704  0c2c 90                 	!byte %10010000		;bf lda 4/$zzyyxx,X
  1705  0c2d 45                 	!byte %01000101		;c0 cpy 2/#imm
  1706  0c2e 41                 	!byte %01000001		;c1 cmp 2/($xx,x)
  1707  0c2f 45                 	!byte %01000101		;c2 rep 2/#imm
  1708  0c30 42                 	!byte %01000010		;c3 cmp 2/x,s
  1709  0c31 40                 	!byte %01000000		;c4 cpx 2/$xx
  1710  0c32 40                 	!byte %01000000		;c5 cmp 2/$xx
  1711  0c33 40                 	!byte %01000000		;c6 dec 2/$xx
  1712  0c34 43                 	!byte %01000011		;c7 cmp 2/[$xx]
  1713  0c35 24                 	!byte %00100100		;c8 iny 1
  1714  0c36 45                 	!byte %01000101		;c9 cmp 2/#imm
  1715  0c37 24                 	!byte %00100100		;ca dex 1
  1716  0c38 24                 	!byte %00100100		;cb wai 1
  1717  0c39 66                 	!byte %01100110		;cc cpy 3/$yyxx
  1718  0c3a 66                 	!byte %01100110		;cd cmp 3/$yyxx
  1719  0c3b 66                 	!byte %01100110		;ce dec 3/$yyxx
  1720  0c3c 87                 	!byte %10000111		;cf cmp 4/$zzyyxx
  1721  0c3d 48                 	!byte %01001000		;d0 bne 2/rel8
  1722  0c3e 49                 	!byte %01001001		;d1 cmp 2/($xx),Y
  1723  0c3f 4a                 	!byte %01001010		;d2 cmp 2/($xx)
  1724  0c40 4b                 	!byte %01001011		;d3 cmp 2/(x,s),Y
  1725  0c41 4a                 	!byte %01001010		;d4 pei 2/($xx)
  1726  0c42 4c                 	!byte %01001100		;d5 cmp 2/$xx,X
  1727  0c43 4c                 	!byte %01001100		;d6 dec 2/$xx,X
  1728  0c44 4d                 	!byte %01001101		;d7 cmp 2/[$xx],Y
  1729  0c45 24                 	!byte %00100100		;d8 cld 1
  1730  0c46 6f                 	!byte %01101111		;d9 cmp 3/$yyxx,Y
  1731  0c47 24                 	!byte %00100100		;da phx 1
  1732  0c48 24                 	!byte %00100100		;db stp 1
  1733  0c49 75                 	!byte %01110101		;dc jml 3/[$yyxx]
  1734  0c4a 6e                 	!byte %01101110		;dd cmp 3/$yyxx,X
  1735  0c4b 6e                 	!byte %01101110		;de dec 3/$yyxx,X
  1736  0c4c 90                 	!byte %10010000		;df cmp 4/$zzyyxx,X
  1737  0c4d 45                 	!byte %01000101		;e0 cpx 2/#imm
  1738  0c4e 41                 	!byte %01000001		;e1 sbc 2/($xx,x)
  1739  0c4f 45                 	!byte %01000101		;e2 sep 2/#imm
  1740  0c50 42                 	!byte %01000010		;e3 sbc 2/x,s
  1741  0c51 40                 	!byte %01000000		;e4 cpx 2/$xx
  1742  0c52 40                 	!byte %01000000		;e5 sbc 2/$xx
  1743  0c53 40                 	!byte %01000000		;e6 inc 2/$xx
  1744  0c54 43                 	!byte %01000011		;e7 sbc 2/[$xx]
  1745  0c55 24                 	!byte %00100100		;e8 inx 1
  1746  0c56 45                 	!byte %01000101		;e9 sbc 2/#imm
  1747  0c57 24                 	!byte %00100100		;ea nop 1
  1748  0c58 24                 	!byte %00100100		;eb xba 1
  1749  0c59 66                 	!byte %01100110		;ec cpx 3/$yyxx
  1750  0c5a 66                 	!byte %01100110		;ed sbc 3/$yyxx
  1751  0c5b 66                 	!byte %01100110		;ee inc 3/$yyxx
  1752  0c5c 87                 	!byte %10000111		;ef sbc 4/$zzyyxx
  1753  0c5d 48                 	!byte %01001000		;f0 beq 2/rel8
  1754  0c5e 49                 	!byte %01001001		;f1 sbc 2/($xx),Y
  1755  0c5f 4a                 	!byte %01001010		;f2 sbc 2/($xx)
  1756  0c60 4b                 	!byte %01001011		;f3 sbc 2/(x,s),Y
  1757  0c61 66                 	!byte %01100110		;f4 pea 3/$yyxx
  1758  0c62 4c                 	!byte %01001100		;f5 sbc 2/$xx,X
  1759  0c63 4c                 	!byte %01001100		;f6 inc 2/$xx,X
  1760  0c64 4d                 	!byte %01001101		;f7 sbc 2/[$xx],Y
  1761  0c65 24                 	!byte %00100100		;f8 sed 1
  1762  0c66 6f                 	!byte %01101111		;f9 sbc 3/$yyxx,Y
  1763  0c67 24                 	!byte %00100100		;fa plx 1
  1764  0c68 24                 	!byte %00100100		;fb xce 1
  1765  0c69 73                 	!byte %01110011		;fc jsr 3/($yyxx)
  1766  0c6a 6e                 	!byte %01101110		;fd sbc 3/$yyxx,X
  1767  0c6b 6e                 	!byte %01101110		;fe inc 3/$yyxx,X
  1768  0c6c 90                 	!byte %10010000		;ff sbc 4/$zzyyxx,X
  1769                          mnemlist
  1770  0c6d 00                 	!byte $00			;00 brk
  1771  0c6e 02                 	!byte $02			;01 ora
  1772  0c6f 01                 	!byte $01			;02 cop
  1773  0c70 02                 	!byte $02			;03 ora
  1774  0c71 03                 	!byte $03			;04 tsb
  1775  0c72 02                 	!byte $02			;05 ora
  1776  0c73 04                 	!byte $04			;06 asl
  1777  0c74 02                 	!byte $02			;07 ora
  1778  0c75 05                 	!byte $05			;08 php
  1779  0c76 02                 	!byte $02			;09 ora
  1780  0c77 04                 	!byte $04			;0a asl
  1781  0c78 06                 	!byte $06			;0b phd
  1782  0c79 03                 	!byte $03			;0c tsb
  1783  0c7a 02                 	!byte $02			;0d ora
  1784  0c7b 04                 	!byte $04			;0e asl
  1785  0c7c 02                 	!byte $02			;0f ora
  1786  0c7d 07                 	!byte $07			;10 bpl
  1787  0c7e 02                 	!byte $02			;11 ora
  1788  0c7f 02                 	!byte $02			;12 ora
  1789  0c80 02                 	!byte $02			;13 ora
  1790  0c81 08                 	!byte $08			;14 trb
  1791  0c82 02                 	!byte $02			;15 ora
  1792  0c83 04                 	!byte $04			;16 asl
  1793  0c84 02                 	!byte $02			;17 ora
  1794  0c85 09                 	!byte $09			;18 clc
  1795  0c86 02                 	!byte $02			;19 ora
  1796  0c87 0a                 	!byte $0a			;1a inc
  1797  0c88 0b                 	!byte $0b			;1b tcs
  1798  0c89 08                 	!byte $08			;1c trb
  1799  0c8a 02                 	!byte $02			;1d ora
  1800  0c8b 04                 	!byte $04			;1e asl
  1801  0c8c 02                 	!byte $02			;1f ora
  1802  0c8d 0d                 	!byte $0d			;20 jsr
  1803  0c8e 0c                 	!byte $0c			;21 and
  1804  0c8f 0e                 	!byte $0e			;22 jsl
  1805  0c90 0c                 	!byte $0c			;23 and
  1806  0c91 10                 	!byte $10			;24 bit
  1807  0c92 0c                 	!byte $0c			;25 and
  1808  0c93 11                 	!byte $11			;26 rol
  1809  0c94 0c                 	!byte $0c			;27 and
  1810  0c95 12                 	!byte $12			;28 plp
  1811  0c96 0c                 	!byte $0c			;29 and
  1812  0c97 11                 	!byte $11			;2a rol
  1813  0c98 13                 	!byte $13			;2b pld
  1814  0c99 10                 	!byte $10			;2c bit
  1815  0c9a 0c                 	!byte $0c			;2d and
  1816  0c9b 11                 	!byte $11			;2e rol
  1817  0c9c 0c                 	!byte $0c			;2f and
  1818  0c9d 14                 	!byte $14			;30 bmi
  1819  0c9e 0c                 	!byte $0c			;31 and
  1820  0c9f 0c                 	!byte $0c			;32 and
  1821  0ca0 0c                 	!byte $0c			;33 and
  1822  0ca1 10                 	!byte $10			;34 bit
  1823  0ca2 0c                 	!byte $0c			;35 and
  1824  0ca3 11                 	!byte $11			;36 rol
  1825  0ca4 0c                 	!byte $0c			;37 and
  1826  0ca5 15                 	!byte $15			;38 sec
  1827  0ca6 0c                 	!byte $0c			;39 and
  1828  0ca7 0f                 	!byte $0f			;3a dec
  1829  0ca8 16                 	!byte $16			;3b tsc
  1830  0ca9 10                 	!byte $10			;3c bit
  1831  0caa 0c                 	!byte $0c			;3d and
  1832  0cab 11                 	!byte $11			;3e rol
  1833  0cac 0c                 	!byte $0c			;3f and
  1834  0cad 17                 	!byte $17			;40 rti
  1835  0cae 18                 	!byte $18			;41 eor
  1836  0caf 19                 	!byte $19			;42 wdm
  1837  0cb0 18                 	!byte $18			;43 eor
  1838  0cb1 5c                 	!byte $5c			;44 mvp
  1839  0cb2 18                 	!byte $18			;45 eor
  1840  0cb3 1a                 	!byte $1a			;46 lsr
  1841  0cb4 18                 	!byte $18			;47 eor
  1842  0cb5 1b                 	!byte $1b			;48 pha
  1843  0cb6 18                 	!byte $18			;49 eor
  1844  0cb7 1a                 	!byte $1a			;4a lsr
  1845  0cb8 1c                 	!byte $1c			;4b phk
  1846  0cb9 1d                 	!byte $1d			;4c jmp
  1847  0cba 18                 	!byte $18			;4d eor
  1848  0cbb 1a                 	!byte $1a			;4e lsr
  1849  0cbc 18                 	!byte $18			;4f eor
  1850  0cbd 1e                 	!byte $1e			;50 bvc
  1851  0cbe 18                 	!byte $18			;51 eor
  1852  0cbf 18                 	!byte $18			;52 eor
  1853  0cc0 18                 	!byte $18			;53 eor
  1854  0cc1 5d                 	!byte $5d			;54 mvn
  1855  0cc2 18                 	!byte $18			;55 eor
  1856  0cc3 1a                 	!byte $1a			;56 lsr
  1857  0cc4 18                 	!byte $18			;57 eor
  1858  0cc5 1f                 	!byte $1f			;58 cli
  1859  0cc6 18                 	!byte $18			;59 eor
  1860  0cc7 20                 	!byte $20			;5a phy
  1861  0cc8 21                 	!byte $21			;5b tcd
  1862  0cc9 22                 	!byte $22			;5c jml
  1863  0cca 18                 	!byte $18			;5d eor
  1864  0ccb 1a                 	!byte $1a			;5e lsr
  1865  0ccc 18                 	!byte $18			;5f eor
  1866  0ccd 23                 	!byte $23			;60 rts
  1867  0cce 24                 	!byte $24			;61 adc
  1868  0ccf 25                 	!byte $25			;62 per
  1869  0cd0 24                 	!byte $24			;63 adc
  1870  0cd1 26                 	!byte $26			;64 stz
  1871  0cd2 24                 	!byte $24			;65 adc
  1872  0cd3 27                 	!byte $27			;66 ror
  1873  0cd4 24                 	!byte $24			;67 adc
  1874  0cd5 28                 	!byte $28			;68 pla
  1875  0cd6 24                 	!byte $24			;69 adc
  1876  0cd7 27                 	!byte $27			;6a ror
  1877  0cd8 29                 	!byte $29			;6b rtl
  1878  0cd9 1d                 	!byte $1d			;6c jmp
  1879  0cda 24                 	!byte $24			;6d adc
  1880  0cdb 27                 	!byte $27			;6e ror
  1881  0cdc 24                 	!byte $24			;6f adc
  1882  0cdd 2a                 	!byte $2a			;70 bvs
  1883  0cde 24                 	!byte $24			;71 adc
  1884  0cdf 24                 	!byte $24			;72 adc
  1885  0ce0 24                 	!byte $24			;73 adc
  1886  0ce1 26                 	!byte $26			;74 stz
  1887  0ce2 24                 	!byte $24			;75 adc
  1888  0ce3 27                 	!byte $27			;76 ror
  1889  0ce4 24                 	!byte $24			;77 adc
  1890  0ce5 2b                 	!byte $2b			;78 sei
  1891  0ce6 24                 	!byte $24			;79 adc
  1892  0ce7 2c                 	!byte $2c			;7a ply
  1893  0ce8 2d                 	!byte $2d			;7b tdc
  1894  0ce9 1d                 	!byte $1d			;7c jmp
  1895  0cea 24                 	!byte $24			;7d adc
  1896  0ceb 27                 	!byte $27			;7e ror
  1897  0cec 24                 	!byte $24			;7f adc
  1898  0ced 2e                 	!byte $2e			;80 bra
  1899  0cee 2f                 	!byte $2f			;81 sta
  1900  0cef 30                 	!byte $30			;82 brl
  1901  0cf0 2f                 	!byte $2f			;83 sta
  1902  0cf1 31                 	!byte $31			;84 sty
  1903  0cf2 2f                 	!byte $2f			;85 sta
  1904  0cf3 32                 	!byte $32			;86 stx
  1905  0cf4 2f                 	!byte $2f			;87 sta
  1906  0cf5 33                 	!byte $33			;88 dey
  1907  0cf6 10                 	!byte $10			;89 bit
  1908  0cf7 34                 	!byte $34			;8a txa
  1909  0cf8 35                 	!byte $35			;8b phb
  1910  0cf9 31                 	!byte $31			;8c sty
  1911  0cfa 2f                 	!byte $2f			;8d sta
  1912  0cfb 32                 	!byte $32			;8e stx
  1913  0cfc 2f                 	!byte $2f			;8f sta
  1914  0cfd 36                 	!byte $36			;90 bcc
  1915  0cfe 2f                 	!byte $2f			;91 sta
  1916  0cff 2f                 	!byte $2f			;92 sta
  1917  0d00 2f                 	!byte $2f			;93 sta
  1918  0d01 31                 	!byte $31			;94 sty
  1919  0d02 2f                 	!byte $2f			;95 sta
  1920  0d03 32                 	!byte $32			;96 stx
  1921  0d04 2f                 	!byte $2f			;97 sta
  1922  0d05 37                 	!byte $37			;98 tya
  1923  0d06 2f                 	!byte $2f			;99 sta
  1924  0d07 38                 	!byte $38			;9a txs
  1925  0d08 39                 	!byte $39			;9b txy
  1926  0d09 26                 	!byte $26			;9c stz
  1927  0d0a 2f                 	!byte $2f			;9d sta
  1928  0d0b 26                 	!byte $26			;9e stz
  1929  0d0c 2f                 	!byte $2f			;9f sta
  1930  0d0d 3c                 	!byte $3c			;a0 ldy
  1931  0d0e 3a                 	!byte $3a			;a1 lda
  1932  0d0f 3b                 	!byte $3b			;a2 ldx
  1933  0d10 3a                 	!byte $3a			;a3 lda
  1934  0d11 3c                 	!byte $3c			;a4 ldy
  1935  0d12 3a                 	!byte $3a			;a5 lda
  1936  0d13 3b                 	!byte $3b			;a6 ldx
  1937  0d14 3a                 	!byte $3a			;a7 lda
  1938  0d15 3d                 	!byte $3d			;a8 tay
  1939  0d16 3a                 	!byte $3a			;a9 lda
  1940  0d17 3e                 	!byte $3e			;aa tax
  1941  0d18 3f                 	!byte $3f			;ab plb
  1942  0d19 3c                 	!byte $3c			;ac ldy
  1943  0d1a 3a                 	!byte $3a			;ad lda
  1944  0d1b 3b                 	!byte $3b			;ae ldx
  1945  0d1c 3a                 	!byte $3a			;af lda
  1946  0d1d 40                 	!byte $40			;b0 bcs
  1947  0d1e 3a                 	!byte $3a			;b1 lda
  1948  0d1f 3a                 	!byte $3a			;b2 lda
  1949  0d20 3a                 	!byte $3a			;b3 lda
  1950  0d21 3c                 	!byte $3c			;b4 ldy
  1951  0d22 3a                 	!byte $3a			;b5 lda
  1952  0d23 3b                 	!byte $3b			;b6 ldx
  1953  0d24 3a                 	!byte $3a			;b7 lda
  1954  0d25 41                 	!byte $41			;b8 clv
  1955  0d26 3a                 	!byte $3a			;b9 lda
  1956  0d27 42                 	!byte $42			;ba tsx
  1957  0d28 43                 	!byte $43			;bb tyx
  1958  0d29 3c                 	!byte $3c			;bc ldy
  1959  0d2a 3a                 	!byte $3a			;bd lda
  1960  0d2b 3b                 	!byte $3b			;be ldx
  1961  0d2c 3a                 	!byte $3a			;bf lda
  1962  0d2d 46                 	!byte $46			;c0 cpy
  1963  0d2e 44                 	!byte $44			;c1 cmp
  1964  0d2f 47                 	!byte $47			;c2 rep
  1965  0d30 44                 	!byte $44			;c3 cmp
  1966  0d31 46                 	!byte $46			;c4 cpy
  1967  0d32 44                 	!byte $44			;c5 cmp
  1968  0d33 48                 	!byte $48			;c6 dec
  1969  0d34 44                 	!byte $44			;c7 cmp
  1970  0d35 49                 	!byte $49			;c8 iny
  1971  0d36 44                 	!byte $44			;c9 cmp
  1972  0d37 4a                 	!byte $4a			;ca dex
  1973  0d38 4b                 	!byte $4b			;cb wai
  1974  0d39 46                 	!byte $46			;cc cpy
  1975  0d3a 44                 	!byte $44			;cd cmp
  1976  0d3b 48                 	!byte $48			;ce dec
  1977  0d3c 44                 	!byte $44			;cf cmp
  1978  0d3d 4c                 	!byte $4c			;d0 bne
  1979  0d3e 44                 	!byte $44			;d1 cmp
  1980  0d3f 44                 	!byte $44			;d2 cmp
  1981  0d40 44                 	!byte $44			;d3 cmp
  1982  0d41 4d                 	!byte $4d			;d4 pei
  1983  0d42 44                 	!byte $44			;d5 cmp
  1984  0d43 48                 	!byte $48			;d6 dec
  1985  0d44 44                 	!byte $44			;d7 cmp
  1986  0d45 4e                 	!byte $4e			;d8 cld
  1987  0d46 44                 	!byte $44			;d9 cmp
  1988  0d47 4f                 	!byte $4f			;da phx
  1989  0d48 50                 	!byte $50			;db stp
  1990  0d49 22                 	!byte $22			;dc jml
  1991  0d4a 44                 	!byte $44			;dd cmp
  1992  0d4b 48                 	!byte $48			;de dec
  1993  0d4c 44                 	!byte $44			;df cmp
  1994  0d4d 51                 	!byte $51			;e0 cpx
  1995  0d4e 45                 	!byte $45			;e1 sbc
  1996  0d4f 52                 	!byte $52			;e2 sep
  1997  0d50 45                 	!byte $45			;e3 sbc
  1998  0d51 51                 	!byte $51			;e4 cpx
  1999  0d52 45                 	!byte $45			;e5 sbc
  2000  0d53 53                 	!byte $53			;e6 inc
  2001  0d54 45                 	!byte $45			;e7 sbc
  2002  0d55 54                 	!byte $54			;e8 inx
  2003  0d56 45                 	!byte $45			;e9 sbc
  2004  0d57 55                 	!byte $55			;ea nop
  2005  0d58 56                 	!byte $56			;eb xba
  2006  0d59 51                 	!byte $51			;ec cpx
  2007  0d5a 45                 	!byte $45			;ed sbc
  2008  0d5b 53                 	!byte $53			;ee inc
  2009  0d5c 45                 	!byte $45			;ef sbc
  2010  0d5d 57                 	!byte $57			;f0 beq
  2011  0d5e 45                 	!byte $45			;f1 sbc
  2012  0d5f 45                 	!byte $45			;f2 sbc
  2013  0d60 45                 	!byte $45			;f3 sbc
  2014  0d61 58                 	!byte $58			;f4 pea
  2015  0d62 45                 	!byte $45			;f5 sbc
  2016  0d63 53                 	!byte $53			;f6 inc
  2017  0d64 45                 	!byte $45			;f7 sbc
  2018  0d65 59                 	!byte $59			;f8 sed
  2019  0d66 45                 	!byte $45			;f9 sbc
  2020  0d67 5a                 	!byte $5a			;fa plx
  2021  0d68 5b                 	!byte $5b			;fb xce
  2022  0d69 0d                 	!byte $0d			;fc jsr
  2023  0d6a 45                 	!byte $45			;fd sbc
  2024  0d6b 53                 	!byte $53			;fe inc
  2025  0d6c 45                 	!byte $45			;ff sbc
  2026                          mnems
  2027  0d6d 42524b             	!tx "BRK"			;0
  2028  0d70 434f50             	!tx "COP"			;1
  2029  0d73 4f5241             	!tx "ORA"			;2
  2030  0d76 545342             	!tx "TSB"			;3
  2031  0d79 41534c             	!tx "ASL"			;4
  2032  0d7c 504850             	!tx "PHP"			;5
  2033  0d7f 504844             	!tx "PHD"			;6
  2034  0d82 42504c             	!tx "BPL"			;7
  2035  0d85 545242             	!tx "TRB"			;8
  2036  0d88 434c43             	!tx "CLC"			;9
  2037  0d8b 494e43             	!tx "INC"			;a
  2038  0d8e 544353             	!tx "TCS"			;b
  2039  0d91 414e44             	!tx "AND"			;c
  2040  0d94 4a5352             	!tx "JSR"			;d
  2041  0d97 4a534c             	!tx "JSL"			;e
  2042  0d9a 444543             	!tx "DEC"			;f
  2043  0d9d 424954             	!tx "BIT"			;10
  2044  0da0 524f4c             	!tx "ROL"			;11
  2045  0da3 504c50             	!tx "PLP"			;12
  2046  0da6 504c44             	!tx "PLD"			;13
  2047  0da9 424d49             	!tx "BMI"			;14
  2048  0dac 534543             	!tx "SEC"			;15
  2049  0daf 545343             	!tx "TSC"			;16
  2050  0db2 525449             	!tx "RTI"			;17
  2051  0db5 454f52             	!tx "EOR"			;18
  2052  0db8 57444d             	!tx "WDM"			;19
  2053  0dbb 4c5352             	!tx "LSR"			;1a
  2054  0dbe 504841             	!tx "PHA"			;1b
  2055  0dc1 50484b             	!tx "PHK"			;1c
  2056  0dc4 4a4d50             	!tx "JMP"			;1d
  2057  0dc7 425643             	!tx "BVC"			;1e
  2058  0dca 434c49             	!tx "CLI"			;1f
  2059  0dcd 504859             	!tx "PHY"			;20
  2060  0dd0 544344             	!tx "TCD"			;21
  2061  0dd3 4a4d4c             	!tx "JML"			;22
  2062  0dd6 525453             	!tx "RTS"			;23
  2063  0dd9 414443             	!tx "ADC"			;24
  2064  0ddc 504552             	!tx "PER"			;25
  2065  0ddf 53545a             	!tx "STZ"			;26
  2066  0de2 524f52             	!tx "ROR"			;27
  2067  0de5 504c41             	!tx "PLA"			;28
  2068  0de8 52544c             	!tx "RTL"			;29
  2069  0deb 425653             	!tx "BVS"			;2a
  2070  0dee 534549             	!tx "SEI"			;2b
  2071  0df1 504c59             	!tx "PLY"			;2c
  2072  0df4 544443             	!tx "TDC"			;2d
  2073  0df7 425241             	!tx "BRA"			;2e
  2074  0dfa 535441             	!tx "STA"			;2f
  2075  0dfd 42524c             	!tx "BRL"			;30
  2076  0e00 535459             	!tx "STY"			;31
  2077  0e03 535458             	!tx "STX"			;32
  2078  0e06 444559             	!tx "DEY"			;33
  2079  0e09 545841             	!tx "TXA"			;34
  2080  0e0c 504842             	!tx "PHB"			;35
  2081  0e0f 424343             	!tx "BCC"			;36
  2082  0e12 545941             	!tx "TYA"			;37
  2083  0e15 545853             	!tx "TXS"			;38
  2084  0e18 545859             	!tx "TXY"			;39
  2085  0e1b 4c4441             	!tx "LDA"			;3a
  2086  0e1e 4c4458             	!tx "LDX"			;3b
  2087  0e21 4c4459             	!tx "LDY"			;3c
  2088  0e24 544159             	!tx "TAY"			;3d
  2089  0e27 544158             	!tx "TAX"			;3e
  2090  0e2a 504c42             	!tx "PLB"			;3f
  2091  0e2d 424353             	!tx "BCS"			;40
  2092  0e30 434c56             	!tx "CLV"			;41
  2093  0e33 545358             	!tx "TSX"			;42
  2094  0e36 545958             	!tx "TYX"			;43
  2095  0e39 434d50             	!tx "CMP"			;44
  2096  0e3c 534243             	!tx "SBC"			;45
  2097  0e3f 435059             	!tx "CPY"			;46
  2098  0e42 524550             	!tx "REP"			;47
  2099  0e45 444543             	!tx "DEC"			;48
  2100  0e48 494e59             	!tx "INY"			;49
  2101  0e4b 444558             	!tx "DEX"			;4a
  2102  0e4e 574149             	!tx "WAI"			;4b
  2103  0e51 424e45             	!tx "BNE"			;4c
  2104  0e54 504549             	!tx "PEI"			;4d
  2105  0e57 434c44             	!tx "CLD"			;4e
  2106  0e5a 504858             	!tx "PHX"			;4f
  2107  0e5d 535450             	!tx "STP"			;50
  2108  0e60 435058             	!tx "CPX"			;51
  2109  0e63 534550             	!tx "SEP"			;52
  2110  0e66 494e43             	!tx "INC"			;53
  2111  0e69 494e58             	!tx "INX"			;54
  2112  0e6c 4e4f50             	!tx "NOP"			;55
  2113  0e6f 584241             	!tx "XBA"			;56
  2114  0e72 424551             	!tx "BEQ"			;57
  2115  0e75 504541             	!tx "PEA"			;58
  2116  0e78 534544             	!tx "SED"			;59
  2117  0e7b 504c58             	!tx "PLX"			;5a
  2118  0e7e 584345             	!tx "XCE"			;5b
  2119  0e81 4d5650             	!tx "MVP"			;5c
  2120  0e84 4d564e             	!tx "MVN"			;5d
  2121                          mnemsend
  2122                          
  2123                          amod15
  2124  0e87 a95b               	lda #'['
  2125  0e89 20c60e             	jsr prch
  2126  0e8c a924               	lda #'$'
  2127  0e8e 20c60e             	jsr prch
  2128  0e91 a00200             	ldy #$0002
  2129  0e94 b73a               	lda [mondump],y
  2130  0e96 202306             	jsr prhex
  2131  0e99 88                 	dey
  2132  0e9a b73a               	lda [mondump],y
  2133  0e9c 202306             	jsr prhex
  2134  0e9f a95d               	lda #']'
  2135  0ea1 4cc60e             	jmp prch
  2136                          amod16
  2137  0ea4 a924               	lda #'$'
  2138  0ea6 20c60e             	jsr prch
  2139  0ea9 a00200             	ldy #$0002			;the source bank is the second operand byte
  2140  0eac b73a               	lda [mondump],y
  2141  0eae 202306             	jsr prhex
  2142  0eb1 a92c               	lda #','
  2143  0eb3 20c60e             	jsr prch
  2144  0eb6 a924               	lda #'$'
  2145  0eb8 20c60e             	jsr prch
  2146  0ebb 88                 	dey
  2147  0ebc b73a               	lda [mondump],y
  2148  0ebe 4c2306             	jmp prhex
  2149                          
  2150                          	!zone prch
  2151                          preq					;print the letter in A, then '='
  2152  0ec1 20c60e             	jsr prch
  2153  0ec4 a93d               	lda #'='
  2154                          prch					;print the character in A
  2155  0ec6 8f12fc1b           	sta IO_CON_CHAROUT
  2156  0eca 8f13fc1b           	sta IO_CON_REGISTER
  2157  0ece 60                 	rts
  2158                          
  2159                          	!zone gethex24
  2160                          skipsp					;step over spaces in the line
  2161  0ecf a737               	lda [parseptr]
  2162  0ed1 c920               	cmp #' '
  2163  0ed3 d005               	bne .x
  2164  0ed5 202900             	jsr parse_getchar
  2165  0ed8 80f5               	bra skipsp
  2166                          .x
  2167  0eda 60                 	rts
  2168                          
  2169                          expect					;is the character in A next (after spaces)? carry set and taken if so
  2170  0edb 48                 	pha
  2171  0edc 20cf0e             	jsr skipsp
  2172  0edf 68                 	pla
  2173  0ee0 c737               	cmp [parseptr]
  2174  0ee2 d005               	bne .no
  2175  0ee4 202900             	jsr parse_getchar
  2176  0ee7 38                 	sec
  2177  0ee8 60                 	rts
  2178                          .no
  2179  0ee9 18                 	clc
  2180  0eea 60                 	rts
  2181                          
  2182                          need					;like expect, but if it isn't there, asmline fails
  2183  0eeb 20db0e             	jsr expect
  2184  0eee 9007               	bcc fail
  2185  0ef0 60                 	rts
  2186                          needhex					;like gethex24, but if there's no number, asmline fails
  2187  0ef1 20fb0e             	jsr gethex24
  2188  0ef4 9001               	bcc fail
  2189  0ef6 60                 	rts
  2190                          fail					;return from asmline (via the caller's caller) with carry clear
  2191  0ef7 68                 	pla
  2192  0ef8 68                 	pla
  2193  0ef9 18                 	clc
  2194  0efa 60                 	rts
  2195                          
  2196                          gethex24				;a hex number, optionally after a '$', up to 6 digits, into asmval
  2197  0efb 6410               	stz asmval			;with its digit count in asmdig. carry set if there was one
  2198  0efd 6411               	stz asmval+1
  2199  0eff 6412               	stz asmval+2
  2200  0f01 6413               	stz asmdig
  2201  0f03 20cf0e             	jsr skipsp
  2202  0f06 a737               	lda [parseptr]
  2203  0f08 c924               	cmp #'$'
  2204  0f0a d003               	bne .l
  2205  0f0c 202900             	jsr parse_getchar
  2206                          .l
  2207  0f0f a513               	lda asmdig
  2208  0f11 c906               	cmp #$06
  2209  0f13 f02f               	beq .done
  2210  0f15 a737               	lda [parseptr]
  2211  0f17 c930               	cmp #'0'
  2212  0f19 9029               	bcc .done
  2213  0f1b c93a               	cmp #'9'+1
  2214  0f1d 900c               	bcc .dig
  2215  0f1f c941               	cmp #'A'
  2216  0f21 9021               	bcc .done
  2217  0f23 c947               	cmp #'F'+1
  2218  0f25 b01d               	bcs .done
  2219  0f27 e936               	sbc #'A'-10-1			;(carry is clear)
  2220  0f29 8002               	bra .add
  2221                          .dig
  2222  0f2b e92f               	sbc #'0'-1			;(carry is clear)
  2223                          .add
  2224  0f2d a20400             	ldx #$0004
  2225                          .sh
  2226  0f30 0610               	asl asmval
  2227  0f32 2611               	rol asmval+1
  2228  0f34 2612               	rol asmval+2
  2229  0f36 ca                 	dex
  2230  0f37 d0f7               	bne .sh
  2231  0f39 0510               	ora asmval
  2232  0f3b 8510               	sta asmval
  2233  0f3d e613               	inc asmdig
  2234  0f3f 202900             	jsr parse_getchar
  2235  0f42 80cb               	bra .l
  2236                          .done
  2237  0f44 a513               	lda asmdig
  2238  0f46 c901               	cmp #$01			;carry set if we got a digit
  2239  0f48 60                 	rts
  2240                          
  2241                          setaddr					;mondump = asmval; the bank too if it has more than 4 digits
  2242  0f49 a610               	ldx asmval
  2243  0f4b 863a               	stx mondump
  2244  0f4d a513               	lda asmdig
  2245  0f4f c905               	cmp #$05
  2246  0f51 9004               	bcc .sx
  2247  0f53 a512               	lda asmval+2
  2248  0f55 853c               	sta mondump_h
  2249                          .sx
  2250  0f57 60                 	rts
  2251                          
  2252                          	!zone gocmd
  2253                          gocmd					;G addr: JSL to addr (in the B bank unless it has 6 digits)
  2254  0f58 20fb0e             	jsr gethex24
  2255  0f5b b003               	bcs .g1
  2256  0f5d 4cb403             	jmp monerror
  2257                          .g1
  2258  0f60 a513               	lda asmdig
  2259  0f62 c905               	cmp #$05
  2260  0f64 b004               	bcs .g2
  2261  0f66 a53c               	lda mondump_h
  2262  0f68 8512               	sta asmval+2
  2263                          .g2
  2264  0f6a a512               	lda asmval+2			;the program starts with its own bank as the data bank,
  2265  0f6c 48                 	pha					;native mode, 8 bit A, 16 bit X/Y, direct page 0
  2266  0f6d ab                 	plb
  2267  0f6e 22c80f1c           	jsl $1c0000 + .tramp
  2268  0f72 08                 	php					;back from the program (by RTL)
  2269  0f73 18                 	clc
  2270  0f74 fb                 	xce
  2271  0f75 c230               	rep #$30
  2272                          	!al
  2273                          	!rl
  2274  0f77 48                 	pha
  2275  0f78 f40000             	pea $0000
  2276  0f7b 2b                 	pld
  2277  0f7c 68                 	pla
  2278  0f7d 8508               	sta gosave_a
  2279  0f7f 860a               	stx gosave_x
  2280  0f81 840c               	sty gosave_y
  2281  0f83 e220               	sep #$20
  2282                          	!as
  2283  0f85 68                 	pla
  2284  0f86 850e               	sta gosave_p
  2285  0f88 4b                 	phk
  2286  0f89 ab                 	plb
  2287  0f8a a941               	lda #'A'
  2288  0f8c 20c10e             	jsr preq
  2289  0f8f a608               	ldx gosave_a
  2290  0f91 201906             	jsr prhex16
  2291  0f94 a920               	lda #' '
  2292  0f96 20c60e             	jsr prch
  2293  0f99 a958               	lda #'X'
  2294  0f9b 20c10e             	jsr preq
  2295  0f9e a60a               	ldx gosave_x
  2296  0fa0 201906             	jsr prhex16
  2297  0fa3 a920               	lda #' '
  2298  0fa5 20c60e             	jsr prch
  2299  0fa8 a959               	lda #'Y'
  2300  0faa 20c10e             	jsr preq
  2301  0fad a60c               	ldx gosave_y
  2302  0faf 201906             	jsr prhex16
  2303  0fb2 a920               	lda #' '
  2304  0fb4 20c60e             	jsr prch
  2305  0fb7 a950               	lda #'P'
  2306  0fb9 20c10e             	jsr preq
  2307  0fbc a50e               	lda gosave_p
  2308  0fbe 202306             	jsr prhex
  2309  0fc1 8f17fc1b           	sta IO_CON_CR
  2310  0fc5 4c2004             	jmp moncmd
  2311                          .tramp
  2312  0fc8 dc                 	!byte $dc			;jml [asmval]
  2313  0fc9 1000               	!word asmval
  2314                          
  2315                          	!zone widthcmd
  2316                          widthcmd				;W shows the A and X/Y widths the disassembler and assembler use,
  2317  0fcb 20cf0e             	jsr skipsp			;WA 0/1 and WX 0/1 set them (0 = 8 bit, 1 = 16 bit)
  2318  0fce 202900             	jsr parse_getchar
  2319  0fd1 c90d               	cmp #$0d
  2320  0fd3 f02d               	beq .show
  2321  0fd5 a22d00             	ldx #alarge
  2322  0fd8 c941               	cmp #'A'
  2323  0fda f00a               	beq .val
  2324  0fdc a22e00             	ldx #xlarge
  2325  0fdf c958               	cmp #'X'
  2326  0fe1 f003               	beq .val
  2327                          .err
  2328  0fe3 4cb403             	jmp monerror
  2329                          .val
  2330  0fe6 da                 	phx
  2331  0fe7 20fb0e             	jsr gethex24
  2332  0fea fa                 	plx
  2333  0feb 90f6               	bcc .err
  2334  0fed 20cf0e             	jsr skipsp
  2335  0ff0 a737               	lda [parseptr]
  2336  0ff2 c90d               	cmp #$0d
  2337  0ff4 d0ed               	bne .err
  2338  0ff6 a510               	lda asmval
  2339  0ff8 f006               	beq .set			;0: 8 bit
  2340  0ffa c901               	cmp #$01
  2341  0ffc d0e5               	bne .err
  2342  0ffe a980               	lda #$80			;1: 16 bit
  2343                          .set
  2344  1000 9500               	sta $00,x
  2345                          .show
  2346  1002 a941               	lda #'A'
  2347  1004 20c10e             	jsr preq
  2348  1007 a52d               	lda alarge
  2349  1009 202210             	jsr .bits
  2350  100c a920               	lda #' '
  2351  100e 20c60e             	jsr prch
  2352  1011 a958               	lda #'X'
  2353  1013 20c10e             	jsr preq
  2354  1016 a52e               	lda xlarge
  2355  1018 202210             	jsr .bits
  2356  101b 8f17fc1b           	sta IO_CON_CR
  2357  101f 4c2004             	jmp moncmd
  2358                          .bits					;"8" or "16" for the flag in A
  2359  1022 3005               	bmi .b16
  2360  1024 a938               	lda #'8'
  2361  1026 4cc60e             	jmp prch
  2362                          .b16
  2363  1029 a931               	lda #'1'
  2364  102b 20c60e             	jsr prch
  2365  102e a936               	lda #'6'
  2366  1030 4cc60e             	jmp prch
  2367                          
  2368                          	!zone asmcmd
  2369                          asmcmd					;! [addr]: assemble a line at a time, an empty line ends
  2370  1033 20fb0e             	jsr gethex24
  2371  1036 9003               	bcc .line
  2372  1038 20490f             	jsr setaddr
  2373                          .line
  2374  103b 20c800             	jsr prdumpaddr
  2375  103e 220a131c           	jsl l_getline
  2376  1042 22e8121c           	jsl l_ucline
  2377  1046 201f00             	jsr parse_setup
  2378  1049 20cf0e             	jsr skipsp
  2379  104c a737               	lda [parseptr]
  2380  104e c90d               	cmp #$0d
  2381  1050 d003               	bne .notempty
  2382  1052 4c2004             	jmp moncmd
  2383                          .notempty
  2384  1055 a637               	ldx parseptr			;"addr:" moves to addr
  2385  1057 8622               	stx asmsave
  2386  1059 20fb0e             	jsr gethex24
  2387  105c 9015               	bcc .mnem
  2388  105e a93a               	lda #':'
  2389  1060 20db0e             	jsr expect
  2390  1063 900e               	bcc .mnem
  2391  1065 20490f             	jsr setaddr
  2392  1068 20cf0e             	jsr skipsp
  2393  106b a737               	lda [parseptr]
  2394  106d c90d               	cmp #$0d
  2395  106f f0ca               	beq .line
  2396  1071 8004               	bra .asm
  2397                          .mnem
  2398  1073 a622               	ldx asmsave
  2399  1075 8637               	stx parseptr
  2400                          .asm
  2401  1077 208b10             	jsr asmline
  2402  107a b0bf               	bcs .line
  2403  107c a2c403             	ldx #monsynerr
  2404  107f 863d               	stx dpla
  2405  1081 a91c               	lda #$1c
  2406  1083 853f               	sta dpla_h
  2407  1085 228c131c           	jsl l_prcdpla
  2408  1089 80b0               	bra .line
  2409                          
  2410                          asmline					;assemble the line at parseptr to mondump, list it, and move on.
  2411  108b a20000             	ldx #$0000			;carry clear if it can't be done
  2412                          .mc					;the mnemonic
  2413  108e a737               	lda [parseptr]
  2414  1090 c941               	cmp #'A'
  2415  1092 903e               	bcc .bad
  2416  1094 c95b               	cmp #'Z'+1
  2417  1096 b03a               	bcs .bad
  2418  1098 951a               	sta asmch,x
  2419  109a 202900             	jsr parse_getchar
  2420  109d e8                 	inx
  2421  109e e00300             	cpx #$0003
  2422  10a1 d0eb               	bne .mc
  2423  10a3 a737               	lda [parseptr]
  2424  10a5 c920               	cmp #' '
  2425  10a7 f004               	beq .mok
  2426  10a9 c90d               	cmp #$0d
  2427  10ab d025               	bne .bad
  2428                          .mok
  2429  10ad a20000             	ldx #$0000
  2430  10b0 6414               	stz asmmnem
  2431                          .ml
  2432  10b2 bd6d0d             	lda mnems,x
  2433  10b5 c51a               	cmp asmch
  2434  10b7 d00e               	bne .mn
  2435  10b9 bd6e0d             	lda mnems+1,x
  2436  10bc c51b               	cmp asmch+1
  2437  10be d007               	bne .mn
  2438  10c0 bd6f0d             	lda mnems+2,x
  2439  10c3 c51c               	cmp asmch+2
  2440  10c5 f00d               	beq .operand
  2441                          .mn
  2442  10c7 e8                 	inx
  2443  10c8 e8                 	inx
  2444  10c9 e8                 	inx
  2445  10ca e614               	inc asmmnem
  2446  10cc a514               	lda asmmnem
  2447  10ce c95e               	cmp #(mnemsend - mnems) / 3
  2448  10d0 d0e0               	bne .ml
  2449                          .bad
  2450  10d2 18                 	clc
  2451  10d3 60                 	rts
  2452                          .operand				;the operand: work out its shape
  2453  10d4 6410               	stz asmval
  2454  10d6 6411               	stz asmval+1
  2455  10d8 6412               	stz asmval+2
  2456  10da 6413               	stz asmdig
  2457  10dc 20cf0e             	jsr skipsp
  2458  10df a737               	lda [parseptr]
  2459  10e1 c90d               	cmp #$0d
  2460  10e3 f027               	beq .s0				;none
  2461  10e5 c941               	cmp #'A'			;"A" on its own is the accumulator
  2462  10e7 d014               	bne .o2
  2463  10e9 a637               	ldx parseptr
  2464  10eb 8622               	stx asmsave
  2465  10ed 202900             	jsr parse_getchar
  2466  10f0 20cf0e             	jsr skipsp
  2467  10f3 a737               	lda [parseptr]
  2468  10f5 c90d               	cmp #$0d
  2469  10f7 f013               	beq .s0
  2470  10f9 a622               	ldx asmsave
  2471  10fb 8637               	stx parseptr
  2472                          .o2
  2473  10fd a923               	lda #'#'
  2474  10ff 20db0e             	jsr expect
  2475  1102 900d               	bcc .o3
  2476  1104 20f10e             	jsr needhex
  2477  1107 a902               	lda #2				;#imm
  2478  1109 82b600             	brl .shape
  2479                          .s0
  2480  110c a900               	lda #0
  2481  110e 82b100             	brl .shape
  2482                          .o3
  2483  1111 a928               	lda #'('
  2484  1113 20db0e             	jsr expect
  2485  1116 904c               	bcc .o4
  2486  1118 20f10e             	jsr needhex
  2487  111b a92c               	lda #','
  2488  111d 20db0e             	jsr expect
  2489  1120 902a               	bcc .o3b
  2490  1122 a958               	lda #'X'
  2491  1124 20db0e             	jsr expect
  2492  1127 900a               	bcc .o3s
  2493  1129 a929               	lda #')'
  2494  112b 20eb0e             	jsr need
  2495  112e a906               	lda #6				;(v,X)
  2496  1130 828f00             	brl .shape
  2497                          .o3s
  2498  1133 a953               	lda #'S'
  2499  1135 20eb0e             	jsr need
  2500  1138 a929               	lda #')'
  2501  113a 20eb0e             	jsr need
  2502  113d a92c               	lda #','
  2503  113f 20eb0e             	jsr need
  2504  1142 a959               	lda #'Y'
  2505  1144 20eb0e             	jsr need
  2506  1147 a90b               	lda #11				;(v,S),Y
  2507  1149 827600             	brl .shape
  2508                          .o3b
  2509  114c a929               	lda #')'
  2510  114e 20eb0e             	jsr need
  2511  1151 a92c               	lda #','
  2512  1153 20db0e             	jsr expect
  2513  1156 a905               	lda #5				;(v)
  2514  1158 9068               	bcc .shape
  2515  115a a959               	lda #'Y'
  2516  115c 20eb0e             	jsr need
  2517  115f a907               	lda #7				;(v),Y
  2518  1161 825e00             	brl .shape
  2519                          .o4
  2520  1164 a95b               	lda #'['
  2521  1166 20db0e             	jsr expect
  2522  1169 901b               	bcc .o5
  2523  116b 20f10e             	jsr needhex
  2524  116e a95d               	lda #']'
  2525  1170 20eb0e             	jsr need
  2526  1173 a92c               	lda #','
  2527  1175 20db0e             	jsr expect
  2528  1178 a908               	lda #8				;[v]
  2529  117a 9046               	bcc .shape
  2530  117c a959               	lda #'Y'
  2531  117e 20eb0e             	jsr need
  2532  1181 a909               	lda #9				;[v],Y
  2533  1183 823c00             	brl .shape
  2534                          .o5
  2535  1186 20f10e             	jsr needhex
  2536  1189 a92c               	lda #','
  2537  118b 20db0e             	jsr expect
  2538  118e a901               	lda #1				;v
  2539  1190 9030               	bcc .shape
  2540  1192 a958               	lda #'X'
  2541  1194 20db0e             	jsr expect
  2542  1197 a903               	lda #3				;v,X
  2543  1199 b027               	bcs .shape
  2544  119b a959               	lda #'Y'
  2545  119d 20db0e             	jsr expect
  2546  11a0 a904               	lda #4				;v,Y
  2547  11a2 b01e               	bcs .shape
  2548  11a4 a953               	lda #'S'
  2549  11a6 20db0e             	jsr expect
  2550  11a9 a90a               	lda #10				;v,S
  2551  11ab b015               	bcs .shape
  2552  11ad a513               	lda asmdig			;v,v (MVN/MVP source bank, destination bank)
  2553  11af c903               	cmp #$03
  2554  11b1 b01a               	bcs .bad2
  2555  11b3 a510               	lda asmval
  2556  11b5 851d               	sta asmval2
  2557  11b7 20f10e             	jsr needhex
  2558  11ba a513               	lda asmdig
  2559  11bc c903               	cmp #$03
  2560  11be b00d               	bcs .bad2
  2561  11c0 a90c               	lda #12
  2562                          .shape
  2563  11c2 8515               	sta asmshape
  2564  11c4 20cf0e             	jsr skipsp			;nothing else on the line
  2565  11c7 a737               	lda [parseptr]
  2566  11c9 c90d               	cmp #$0d
  2567  11cb f002               	beq .shok
  2568                          .bad2
  2569  11cd 18                 	clc
  2570  11ce 60                 	rts
  2571                          .shok
  2572  11cf c230               	rep #$30			;try the shape's addressing modes, smallest first
  2573                          	!al
  2574  11d1 a515               	lda asmshape
  2575  11d3 29ff00             	and #$00ff
  2576  11d6 aa                 	tax
  2577  11d7 e220               	sep #$20
  2578                          	!as
  2579  11d9 bdb712             	lda shapetab,x
  2580  11dc c220               	rep #$20
  2581                          	!al
  2582  11de 29ff00             	and #$00ff
  2583  11e1 aa                 	tax
  2584  11e2 e220               	sep #$20
  2585                          	!as
  2586                          .cand
  2587  11e4 bdc412             	lda candlists,x
  2588  11e7 c9ff               	cmp #$ff
  2589  11e9 d002               	bne .try
  2590  11eb 18                 	clc
  2591  11ec 60                 	rts
  2592                          .try
  2593  11ed 8517               	sta asmmode
  2594  11ef 8618               	stx asmcand
  2595  11f1 203812             	jsr findop
  2596  11f4 9005               	bcc .next
  2597  11f6 205812             	jsr fits
  2598  11f9 b005               	bcs .emit
  2599                          .next
  2600  11fb a618               	ldx asmcand
  2601  11fd e8                 	inx
  2602  11fe 80e4               	bra .cand
  2603                          .emit
  2604  1200 a516               	lda asmop
  2605  1202 873a               	sta [mondump]
  2606  1204 a517               	lda asmmode
  2607  1206 c908               	cmp #$08
  2608  1208 f00e               	beq .rel
  2609  120a c911               	cmp #$11
  2610  120c f00a               	beq .rel
  2611  120e c916               	cmp #$16
  2612  1210 d00a               	bne .bytes
  2613  1212 a51d               	lda asmval2			;MVN/MVP: destination bank, then source bank
  2614  1214 8511               	sta asmval+1
  2615  1216 8004               	bra .bytes
  2616                          .rel
  2617  1218 a620               	ldx asmrel
  2618  121a 8610               	stx asmval
  2619                          .bytes
  2620  121c a51e               	lda asmlen
  2621  121e 3a                 	dec
  2622  121f f012               	beq .listit
  2623  1221 851f               	sta asmcnt
  2624  1223 a20000             	ldx #$0000
  2625  1226 a00100             	ldy #$0001
  2626                          .eb
  2627  1229 b510               	lda asmval,x
  2628  122b 973a               	sta [mondump],y
  2629  122d e8                 	inx
  2630  122e c8                 	iny
  2631  122f c61f               	dec asmcnt
  2632  1231 d0f6               	bne .eb
  2633                          .listit
  2634  1233 209406             	jsr listone			;show it (this moves mondump past it)
  2635  1236 38                 	sec
  2636  1237 60                 	rts
  2637                          
  2638                          findop					;the opcode for asmmnem in asmmode: carry set and asmop if there is one
  2639  1238 a20000             	ldx #$0000
  2640                          .fl
  2641  123b bd6d0c             	lda mnemlist,x
  2642  123e c514               	cmp asmmnem
  2643  1240 d009               	bne .fn
  2644  1242 bd6d0b             	lda mnemlenmode,x
  2645  1245 291f               	and #$1f
  2646  1247 c517               	cmp asmmode
  2647  1249 f008               	beq .fy
  2648                          .fn
  2649  124b e8                 	inx
  2650  124c e00001             	cpx #$0100
  2651  124f d0ea               	bne .fl
  2652  1251 18                 	clc
  2653  1252 60                 	rts
  2654                          .fy
  2655  1253 8a                 	txa
  2656  1254 8516               	sta asmop
  2657  1256 38                 	sec
  2658  1257 60                 	rts
  2659                          
  2660                          fits					;does the operand fit asmop? carry set if so, and asmlen (and asmrel)
  2661  1258 c220               	rep #$20
  2662                          	!al
  2663  125a a516               	lda asmop
  2664  125c 29ff00             	and #$00ff
  2665  125f aa                 	tax
  2666  1260 e220               	sep #$20
  2667                          	!as
  2668  1262 bd6d0b             	lda mnemlenmode,x
  2669  1265 4a                 	lsr
  2670  1266 4a                 	lsr
  2671  1267 4a                 	lsr
  2672  1268 4a                 	lsr
  2673  1269 4a                 	lsr
  2674  126a 852f               	sta scratch1
  2675  126c a516               	lda asmop
  2676  126e 200e0b             	jsr is816			;immediates follow the M and X flags
  2677  1271 a52f               	lda scratch1
  2678  1273 851e               	sta asmlen
  2679  1275 a517               	lda asmmode
  2680  1277 c916               	cmp #$16
  2681  1279 f029               	beq .ok				;(MVN/MVP: checked already)
  2682  127b c908               	cmp #$08
  2683  127d f010               	beq .rel8
  2684  127f c911               	cmp #$11
  2685  1281 f025               	beq .rel16
  2686  1283 a513               	lda asmdig			;bytes the number needs
  2687  1285 1a                 	inc
  2688  1286 4a                 	lsr
  2689  1287 851f               	sta asmcnt
  2690  1289 a51e               	lda asmlen
  2691  128b 3a                 	dec
  2692  128c c51f               	cmp asmcnt			;carry set if there's room
  2693  128e 60                 	rts
  2694                          .rel8
  2695  128f c220               	rep #$20
  2696                          	!al
  2697  1291 a510               	lda asmval			;the offset from the next instruction (in this bank)
  2698  1293 18                 	clc
  2699  1294 e53a               	sbc mondump			;(minus one more)
  2700  1296 3a                 	dec
  2701  1297 8520               	sta asmrel
  2702  1299 18                 	clc
  2703  129a 698000             	adc #$0080
  2704  129d c90001             	cmp #$0100			;in -128..127?
  2705  12a0 e220               	sep #$20
  2706                          	!as
  2707  12a2 b002               	bcs .no
  2708                          .ok
  2709  12a4 38                 	sec
  2710  12a5 60                 	rts
  2711                          .no
  2712  12a6 18                 	clc
  2713  12a7 60                 	rts
  2714                          .rel16
  2715  12a8 c220               	rep #$20
  2716                          	!al
  2717  12aa a510               	lda asmval
  2718  12ac 18                 	clc
  2719  12ad e53a               	sbc mondump
  2720  12af 3a                 	dec
  2721  12b0 3a                 	dec
  2722  12b1 8520               	sta asmrel
  2723  12b3 e220               	sep #$20
  2724                          	!as
  2725  12b5 38                 	sec
  2726  12b6 60                 	rts
  2727                          
  2728                          shapetab				;where each operand shape's addressing modes start in candlists
  2729  12b7 0002080a           	!byte .c0 - candlists, .c1 - candlists, .c2 - candlists, .c3 - candlists
  2730  12bb 0e111417           	!byte .c4 - candlists, .c5 - candlists, .c6 - candlists, .c7 - candlists
  2731  12bf 191c1e20           	!byte .c8 - candlists, .c9 - candlists, .c10 - candlists, .c11 - candlists
  2732  12c3 22                 	!byte .c12 - candlists
  2733                          candlists
  2734  12c4 04ff               .c0	!byte $04, $ff			;none: implied
  2735  12c6 0811000607ff       .c1	!byte $08, $11, $00, $06, $07, $ff	;v: rel8, rel16, $xx, $yyxx, $zzyyxx
  2736  12cc 05ff               .c2	!byte $05, $ff			;#v
  2737  12ce 0c0e10ff           .c3	!byte $0c, $0e, $10, $ff	;v,X
  2738  12d2 140fff             .c4	!byte $14, $0f, $ff		;v,Y
  2739  12d5 0a12ff             .c5	!byte $0a, $12, $ff		;(v)
  2740  12d8 0113ff             .c6	!byte $01, $13, $ff		;(v,X)
  2741  12db 09ff               .c7	!byte $09, $ff			;(v),Y
  2742  12dd 0315ff             .c8	!byte $03, $15, $ff		;[v]
  2743  12e0 0dff               .c9	!byte $0d, $ff			;[v],Y
  2744  12e2 02ff               .c10	!byte $02, $ff			;v,S
  2745  12e4 0bff               .c11	!byte $0b, $ff			;(v,S),Y
  2746  12e6 16ff               .c12	!byte $16, $ff			;v,v
  2747                          	
  2748                          	!zone ucline
  2749                          ucline					;convert inbuff at $170400 to upper case
  2750  12e8 08                 	php
  2751  12e9 c210               	rep #$10
  2752  12eb e220               	sep #$20
  2753                          	!as
  2754                          	!rl
  2755  12ed a20000             	ldx #$0000
  2756                          .local2
  2757  12f0 bf000417           	lda inbuff,x
  2758  12f4 f012               	beq .local4			;hit the zero, so bail
  2759  12f6 c961               	cmp #'a'
  2760  12f8 900b               	bcc .local3			;less then lowercase a, so ignore
  2761  12fa c97b               	cmp #'z' + 1		;less than next character after lowercase z?
  2762  12fc b007               	bcs .local3			;greater than or equal, so ignore
  2763  12fe 38                 	sec
  2764  12ff e920               	sbc #('z' - 'Z')	;make upper case
  2765  1301 9f000417           	sta inbuff,x
  2766                          .local3
  2767  1305 e8                 	inx
  2768  1306 80e8               	bra .local2
  2769                          .local4
  2770  1308 28                 	plp
  2771  1309 6b                 	rtl
  2772                          	
  2773                          	!zone getline
  2774                          getline
  2775  130a 08                 	php
  2776  130b c210               	rep #$10
  2777  130d e220               	sep #$20
  2778                          	!as
  2779                          	!rl
  2780  130f a20000             	ldx #$0000
  2781                          .local2
  2782  1312 af00fc1b           	lda IO_KEYQ_SIZE
  2783  1316 f0fa               	beq .local2
  2784  1318 af01fc1b           	lda IO_KEYQ_WAITING
  2785  131c 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  2786  1320 c90d               	cmp #$0d			;carriage return yet?
  2787  1322 f01c               	beq .local3
  2788  1324 c908               	cmp #$08			;backspace/back arrow?
  2789  1326 f029               	beq .local4
  2790  1328 c920               	cmp #$20 			;generally any control character besides what we're specifically looking for?
  2791  132a 90e6               	bcc .local2		 		;yes, so ignore it
  2792  132c 9f000417           	sta inbuff,x 		;any other character, so register it and store it
  2793  1330 8f12fc1b           	sta IO_CON_CHAROUT
  2794  1334 8f13fc1b           	sta IO_CON_REGISTER
  2795  1338 e8                 	inx
  2796  1339 a90d               	lda #$0d			;tee up a CR just in case we have to fall thru below
  2797  133b e0fe03             	cpx #$3fe			;overrun end of buffer yet?
  2798  133e d0d2               	bne .local2			;no, so get another char.. otherwise fall thru
  2799                          .local3
  2800  1340 9f000417           	sta inbuff,x		;store CR
  2801  1344 8f17fc1b           	sta IO_CON_CR
  2802  1348 e8                 	inx
  2803  1349 a900               	lda #$00			;store zero to end it all
  2804  134b 9f000417           	sta inbuff,x
  2805  134f 28                 	plp
  2806  1350 6b                 	rtl
  2807                          .local4
  2808  1351 e00000             	cpx #$0000
  2809  1354 f0bc               	beq .local2			;no data in buffer yet, so nothing to backspace over
  2810  1356 a908               	lda #$08
  2811  1358 8f12fc1b           	sta IO_CON_CHAROUT
  2812  135c 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char, which backs up the cursor
  2813  1360 a920               	lda #$20
  2814  1362 8f12fc1b           	sta IO_CON_CHAROUT
  2815  1366 8f13fc1b           	sta IO_CON_REGISTER	;blot out the character with a space
  2816  136a a908               	lda #$08
  2817  136c 8f12fc1b           	sta IO_CON_CHAROUT
  2818  1370 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char again since we advanced the cursor
  2819  1374 ca                 	dex
  2820  1375 809b               	bra .local2
  2821                          	
  2822                          prinbuff				;feed location of input buffer into dpla and then print
  2823  1377 08                 	php
  2824  1378 c210               	rep #$10
  2825  137a e220               	sep #$20
  2826                          	!as
  2827                          	!rl
  2828  137c a917               	lda #$17
  2829  137e 853f               	sta dpla_h
  2830  1380 a904               	lda #$04
  2831  1382 853e               	sta dpla_m
  2832  1384 643d               	stz dpla
  2833  1386 228c131c           	jsl l_prcdpla
  2834  138a 28                 	plp
  2835  138b 6b                 	rtl
  2836                          	
  2837                          	!zone prcdpla
  2838                          prcdpla					; print C string pointed to by dp locations $3d-$3f
  2839  138c 08                 	php					; modified for color coding (0x01/color byte to change colors)
  2840  138d c210               	rep #$10			;  0x02 = return to default color
  2841  138f e220               	sep #$20
  2842                          	!as
  2843                          	!rl
  2844  1391 af11fc1b           	lda IO_CON_COLOR
  2845  1395 852f               	sta scratch1
  2846  1397 a00000             	ldy #$0000
  2847                          .local2
  2848  139a b73d               	lda [dpla],y
  2849  139c f013               	beq .local3
  2850  139e c901               	cmp #$01
  2851  13a0 f017               	beq .local4
  2852  13a2 c902               	cmp #$02
  2853  13a4 f01d               	beq .local5
  2854  13a6 8f12fc1b           	sta IO_CON_CHAROUT
  2855  13aa 8f13fc1b           	sta IO_CON_REGISTER
  2856  13ae c8                 	iny
  2857  13af 80e9               	bra .local2
  2858                          .local3
  2859  13b1 a52f               	lda scratch1
  2860  13b3 8f11fc1b           	sta IO_CON_COLOR
  2861  13b7 28                 	plp
  2862  13b8 6b                 	rtl
  2863                          .local4
  2864  13b9 c8                 	iny
  2865  13ba b73d               	lda [dpla],y
  2866  13bc 8f11fc1b           	sta IO_CON_COLOR
  2867  13c0 c8                 	iny
  2868  13c1 80d7               	bra .local2
  2869                          .local5
  2870  13c3 a52f               	lda scratch1
  2871  13c5 8f11fc1b           	sta IO_CON_COLOR
  2872  13c9 c8                 	iny
  2873  13ca 80ce               	bra .local2
  2874                          	
  2875                          	!zone prcoldpla
  2876                          prcoldpla				;print colored C string (color byte/character byte pairs) pointed to by dpla
  2877  13cc 08                 	php
  2878  13cd c210               	rep #$10
  2879  13cf e220               	sep #$20
  2880                          	!as
  2881                          	!rl
  2882  13d1 af11fc1b           	lda IO_CON_COLOR
  2883  13d5 852f               	sta scratch1
  2884  13d7 a00000             	ldy #$0000
  2885                          .local2
  2886  13da b73d               	lda [dpla],y
  2887  13dc f012               	beq .local3
  2888  13de 8f11fc1b           	sta IO_CON_COLOR
  2889  13e2 c8                 	iny
  2890  13e3 b73d               	lda [dpla],y
  2891  13e5 8f12fc1b           	sta IO_CON_CHAROUT
  2892  13e9 8f13fc1b           	sta IO_CON_REGISTER
  2893  13ed c8                 	iny
  2894  13ee 80ea               	bra .local2
  2895                          .local3
  2896  13f0 a52f               	lda scratch1
  2897  13f2 8f11fc1b           	sta IO_CON_COLOR
  2898  13f6 28                 	plp
  2899  13f7 6b                 	rtl
  2900                          
  2901                          initbanner
  2902  13f8 0b49014d094c0120   	!byte 0x0b, 'I', 0x01, 'M', 0x09, 'L', 0x01, ' '
  2903  1400 0336033503380331...	!byte 0x03, '6', 0x03, '5', 0x03, '8', 0x03, '1', 0x03, '6', 0x03, ' '
  2904  140c 0c310c430c20       	!byte 0x0c, '1', 0x0c, 'C', 0x0c, ' '
  2905  1412 064606690672066d...	!byte 0x06, 'F', 0x06, 'i', 0x06, 'r', 0x06, 'm', 0x06, 'w', 0x06, 'a', 0x06, 'r', 0x06, 'e', 0x06, ' '
  2906  1424 0d760d300d30       	!byte 0x0d, 'v', 0x0d, '0', 0x0d, '0'
  2907  142a 010d               	!byte 0x01, 0x0d
  2908  142c 00                 	!byte 0x00
  2909                          
  2910                          initstring
  2911  142d 0101               	!byte 0x01, 0x01
  2912  142f 53797374656d204d...	!tx "System Monitor"
  2913  143d 0d                 	!byte 0x0d
  2914  143e 0d                 	!byte 0x0d
  2915  143f 00                 	!byte 0
  2916                          
  2917                          helpmsg
  2918  1440 010e               	!byte 0x01, 0x0e
  2919  1442 494d4c2036353831...	!tx "IML 65816 Monitor Commands"
  2920  145c 02                 	!byte 0x02
  2921  145d 0d                 	!byte $0d
  2922  145e 41203c616464723e...	!tx "A <addr>  Dump ASCII"
  2923  1472 0d                 	!byte $0d
  2924  1473 42203c62616e6b3e...	!tx "B <bank>  Change bank"
  2925  1488 0d                 	!byte $0d
  2926  1489 43203c636f6c6f72...	!tx "C <color> Change terminal colors"
  2927  14a9 0d                 	!byte $0d
  2928  14aa 44203c616464723e...	!tx "D <addr>  Dump hex"
  2929  14bc 0d                 	!byte $0d
  2930  14bd 45203c616464723e...	!tx "E <addr> <byte> <byte>...  Enter bytes"
  2931  14e3 0d                 	!byte $0d
  2932  14e4 463f202020202020...	!tx "F?        Floating Point Support Help"
  2933  1509 0d                 	!byte $0d
  2934  150a 47203c616464723e...	!tx "G <addr>  Run code (JSL; RTL returns)"
  2935  152f 0d                 	!byte $0d
  2936  1530 4c203c616464723e...	!tx "L <addr>  Disassemble 65816 Inst."
  2937  1551 0d                 	!byte $0d
  2938  1552 4d203c6d6f64653e...	!tx "M <mode>  Change video mode, 8/9"
  2939  1572 0d                 	!byte $0d
  2940  1573 5120202020202020...	!tx "Q         Halt the processor"
  2941  158f 0d                 	!byte $0d
  2942  1590 575b417c5820307c...	!tx "W[A|X 0|1] A, X/Y width: 0=8 1=16 bit"
  2943  15b5 0d                 	!byte $0d
  2944  15b6 21203c616464723e...	!tx "! <addr>  Assemble (empty line ends)"
  2945  15da 0d                 	!byte $0d
  2946  15db 3f20202020202020...	!tx "?         This menu"
  2947  15ee 0d                 	!byte $0d
  2948  15ef 3c656e7465723e20...	!tx "<enter>   Repeat last dump command"
  2949  1611 0d                 	!byte $0d
  2950  1612 546f207370656369...	!tx "To specify range, use <addr1.addr2>"
  2951  1635 0d00               	!byte $0d, 00
  2952                          
  2953                          fphelpmsg
  2954  1637 010e               	!byte 0x01, 0x0e
  2955  1639 494d4c20466c6f61...	!tx "IML Floating Point Support"
  2956  1653 02                 	!byte 0x02
  2957  1654 0d                 	!byte $0d
  2958  1655 466f726d61743a20...	!tx "Format: F<cmd><sz><reg>"
  2959  166c 0d                 	!byte $0d
  2960  166d 53697a65733a2046...	!tx "Sizes: F=float D=double E=extended"
  2961  168f 0d                 	!byte $0d
  2962  1690 5265676973746572...	!tx "Registers: A=FACC B=FARG"
  2963  16a8 0d                 	!byte $0d
  2964  16a9 46443c737a3e2020...	!tx "FD<sz>    Display FACC/FARG"
  2965  16c4 0d                 	!byte $0d
  2966  16c5 46433c737a3e3c72...	!tx "FC<sz><reg> <constID> Load Constant"
  2967  16e8 0d                 	!byte $0d
  2968  16e9 46493c737a3e3c72...	!tx "FI<sz><reg> Load Integer from FPINT"
  2969  170c 0d                 	!byte $0d
  2970  170d 46563c737a3e3c72...	!tx "FV<sz><reg> Save int(reg) to FPINT"
  2971  172f 0d                 	!byte $0d
  2972  1730 463c6f703e3c737a...	!tx "F<op><sz><reg> Bin Op, result in <reg>"
  2973  1756 0d                 	!byte $0d
  2974  1757 42696e617279204f...	!tx "Binary Ops: *, /, +, -"
  2975  176d 0d                 	!tx $0d
  2976  176e 464e3c737a3e3c72...	!tx "FN<sz><reg> Natural Log of <reg>"
  2977  178e 0d                 	!tx $0d
  2978  178f 46453c737a3e3c72...	!tx "FE<sz><reg> Exponential of <reg>"
  2979  17af 0d                 	!tx $0d
  2980  17b0 00                 	!byte $00
  2981                          	
  2982  17b1 0000000000000000...!align $ffff, $ffff,$00	;fill up to top of memory
  2983                          
