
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
    98  0006 a20914             	ldx #initbanner
    99  0009 863d               	stx dpla
   100  000b a91c               	lda #$1c
   101  000d 853f               	sta dpla_h
   102  000f 22dd131c           	jsl l_prcoldpla
   103  0013 a23e14             	ldx #initstring
   104  0016 863d               	stx dpla
   105  0018 229d131c           	jsl l_prcdpla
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
   262  0106 a24816             	ldx #fphelpmsg
   263  0109 863d               	stx dpla
   264  010b a91c               	lda #$1c
   265  010d 853f               	sta dpla_h
   266  010f 229d131c           	jsl l_prcdpla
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
   506  02c9 229d131c           	jsl l_prcdpla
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
   530  0305 229d131c           	jsl l_prcdpla
   531  0309 8f17fc1b           	sta IO_CON_CR
   532                          	
   533  030d a2a802             	ldx #fpfargtxt			;print FARG: tag
   534  0310 863d               	stx dpla
   535  0312 a91c               	lda #$1c
   536  0314 853f               	sta dpla_h
   537  0316 229d131c           	jsl l_prcdpla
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
   562  0354 229d131c           	jsl l_prcdpla
   563  0358 8f17fc1b           	sta IO_CON_CR
   564                          	
   565  035c a2af02             	ldx #fpcondtxt			;print FPCOND: tag
   566  035f 863d               	stx dpla
   567  0361 a91c               	lda #$1c
   568  0363 853f               	sta dpla_h
   569  0365 229d131c           	jsl l_prcdpla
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
   581  0387 229d131c           	jsl l_prcdpla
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
   606  03bd 229d131c           	jsl l_prcdpla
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
   657  042a 221b131c           	jsl l_getline
   658  042e 22f9121c           	jsl l_ucline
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
   703  0482 4c690f             	jmp gocmd
   704                          .local10
   705  0485 c921               	cmp #'!'
   706  0487 d003               	bne .local11
   707  0489 4c4410             	jmp asmcmd
   708                          .local11
   709  048c c957               	cmp #'W'
   710  048e d003               	bne .local12
   711  0490 4cdc0f             	jmp widthcmd
   712                          .local12
   713  0493 4c2004             	jmp moncmd
   714                          .localfp
   715  0496 201601             	jsr fpcmd
   716  0499 4c2004             	jmp moncmd
   717                          	
   718                          helpcmd
   719  049c a25114             	ldx #helpmsg
   720  049f 863d               	stx dpla
   721  04a1 a91c               	lda #$1c
   722  04a3 853f               	sta dpla_h
   723  04a5 229d131c           	jsl l_prcdpla
   724  04a9 4c2004             	jmp moncmd
   725                          	
   726                          haltcmd
   727  04ac a2ba04             	ldx #haltmsg
   728  04af 863d               	stx dpla
   729  04b1 a91c               	lda #$1c
   730  04b3 853f               	sta dpla_h
   731  04b5 229d131c           	jsl l_prcdpla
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
   950  0671 200c0f             	jsr gethex24
   951  0674 9003               	bcc .listmany				;address is optional (6 digits sets the bank too)
   952  0676 205a0f             	jsr setaddr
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
  1007  06d5 bd7e0b             	lda mnemlenmode,x
  1008  06d8 4a                 	lsr
  1009  06d9 4a                 	lsr
  1010  06da 4a                 	lsr
  1011  06db 4a                 	lsr
  1012  06dc 4a                 	lsr					;isolage opcode len
  1013  06dd 852f               	sta scratch1
  1014  06df a73a               	lda [mondump]
  1015  06e1 201f0b             	jsr+2 is816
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
  1028  06fd a920               	lda #' '
  1029  06ff 20d70e             	jsr prch			;(a gap where the cursor can't be moved)
  1030  0702 a916               	lda #$16
  1031  0704 8f14fc1b           	sta IO_CON_CURSORH	;tab over
  1032  0708 68                 	pla					;get opcode back
  1033  0709 aa                 	tax
  1034  070a bd7e0c             	lda mnemlist,x
  1035  070d 8530               	sta enterbytes
  1036  070f 6431               	stz enterbytes_m	;save for 16 bit add
  1037  0711 da                 	phx					;stash our opcode
  1038  0712 c230               	rep #$30
  1039                          	!al
  1040  0714 29ff00             	and #$00ff			;switch to 16 bits, clear top
  1041  0717 0a                 	asl
  1042  0718 18                 	clc
  1043  0719 6530               	adc enterbytes		;multiply by 3
  1044  071b aa                 	tax
  1045  071c e220               	sep #$20
  1046                          	!as
  1047  071e bd7e0d             	lda mnems, x
  1048  0721 8f12fc1b           	sta IO_CON_CHAROUT
  1049  0725 8f13fc1b           	sta IO_CON_REGISTER
  1050  0729 e8                 	inx
  1051  072a bd7e0d             	lda mnems, x
  1052  072d 8f12fc1b           	sta IO_CON_CHAROUT
  1053  0731 8f13fc1b           	sta IO_CON_REGISTER
  1054  0735 e8                 	inx
  1055  0736 bd7e0d             	lda mnems, x
  1056  0739 8f12fc1b           	sta IO_CON_CHAROUT
  1057  073d 8f13fc1b           	sta IO_CON_REGISTER
  1058  0741 a920               	lda #' '
  1059  0743 8f12fc1b           	sta IO_CON_CHAROUT
  1060  0747 8f13fc1b           	sta IO_CON_REGISTER
  1061  074b fa                 	plx					;get our opcode back in index
  1062  074c a900               	lda #$00
  1063  074e eb                 	xba					;clear top byte of A if it's dirty
  1064  074f bd7e0b             	lda mnemlenmode,x
  1065  0752 291f               	and #$1f			;isolate the addressing mode
  1066  0754 0a                 	asl					;multiply by two
  1067  0755 aa                 	tax
  1068  0756 fc500b             	jsr (listamod,x)
  1069  0759 af20fc1b           	lda IO_VIDMODE
  1070  075d c909               	cmp #$09
  1071  075f d02b               	bne .fixup1
  1072  0761 a920               	lda #' '
  1073  0763 20d70e             	jsr prch
  1074  0766 20d70e             	jsr prch			;(a gap where the cursor can't be moved, like tconsole)
  1075  0769 a925               	lda #$25
  1076  076b 8f14fc1b           	sta IO_CON_CURSORH		;tab over and print our bytes as ASCII in 80 column mode
  1077  076f e230               	sep #$30				;8 bit indexes here
  1078                          	!rs
  1079  0771 a000               	ldy #$00				;print disassembly bytes as ASCII... bonus when in mode 9!
  1080                          .asc2
  1081  0773 b73a               	lda [mondump],y
  1082  0775 c920               	cmp #$20
  1083  0777 9004               	bcc .asc3
  1084  0779 c97f               	cmp #$7f
  1085  077b 9002               	bcc .asc4
  1086                          .asc3
  1087  077d a92e               	lda #'.'				;substitute control and high characters with a period
  1088                          .asc4
  1089  077f 8f12fc1b           	sta IO_CON_CHAROUT
  1090  0783 8f13fc1b           	sta IO_CON_REGISTER
  1091  0787 c8                 	iny
  1092  0788 c42f               	cpy scratch1
  1093  078a d0e7               	bne .asc2
  1094                          .fixup1
  1095  078c c210               	rep #$10
  1096                          	!rl
  1097  078e 8f17fc1b           	sta IO_CON_CR
  1098                          .fixup
  1099  0792 a52f               	lda scratch1		;get our fixup
  1100  0794 18                 	clc
  1101  0795 653a               	adc mondump
  1102  0797 853a               	sta mondump
  1103  0799 a53b               	lda mondump_m
  1104  079b 6900               	adc #$00
  1105  079d 853b               	sta mondump_m
  1106  079f a53c               	lda mondump_h
  1107  07a1 6900               	adc #$00
  1108  07a3 853c               	sta mondump_h
  1109                          .goback
  1110  07a5 60                 	rts
  1111                          
  1112                          amod0
  1113  07a6 a924               	lda #'$'
  1114  07a8 8f12fc1b           	sta IO_CON_CHAROUT
  1115  07ac 8f13fc1b           	sta IO_CON_REGISTER
  1116  07b0 a00100             	ldy #$0001
  1117  07b3 b73a               	lda [mondump],y
  1118  07b5 202306             	jsr prhex
  1119  07b8 60                 	rts
  1120                          amod1
  1121  07b9 a928               	lda #'('
  1122  07bb 8f12fc1b           	sta IO_CON_CHAROUT
  1123  07bf 8f13fc1b           	sta IO_CON_REGISTER
  1124  07c3 a924               	lda #'$'
  1125  07c5 8f12fc1b           	sta IO_CON_CHAROUT
  1126  07c9 8f13fc1b           	sta IO_CON_REGISTER
  1127  07cd a00100             	ldy #$0001
  1128  07d0 b73a               	lda [mondump],y
  1129  07d2 202306             	jsr prhex
  1130  07d5 a92c               	lda #','
  1131  07d7 8f12fc1b           	sta IO_CON_CHAROUT
  1132  07db 8f13fc1b           	sta IO_CON_REGISTER
  1133  07df a958               	lda #'X'
  1134  07e1 8f12fc1b           	sta IO_CON_CHAROUT
  1135  07e5 8f13fc1b           	sta IO_CON_REGISTER
  1136  07e9 a929               	lda #')'
  1137  07eb 8f12fc1b           	sta IO_CON_CHAROUT
  1138  07ef 8f13fc1b           	sta IO_CON_REGISTER
  1139  07f3 60                 	rts
  1140                          amod2
  1141  07f4 a00100             	ldy #$0001
  1142  07f7 b73a               	lda [mondump],y
  1143  07f9 202306             	jsr prhex
  1144  07fc a92c               	lda #','
  1145  07fe 8f12fc1b           	sta IO_CON_CHAROUT
  1146  0802 8f13fc1b           	sta IO_CON_REGISTER
  1147  0806 a953               	lda #'S'
  1148  0808 8f12fc1b           	sta IO_CON_CHAROUT
  1149  080c 8f13fc1b           	sta IO_CON_REGISTER
  1150  0810 60                 	rts
  1151                          amod3
  1152  0811 a95b               	lda #'['
  1153  0813 8f12fc1b           	sta IO_CON_CHAROUT
  1154  0817 8f13fc1b           	sta IO_CON_REGISTER
  1155  081b a924               	lda #'$'
  1156  081d 8f12fc1b           	sta IO_CON_CHAROUT
  1157  0821 8f13fc1b           	sta IO_CON_REGISTER
  1158  0825 a00100             	ldy #$0001
  1159  0828 b73a               	lda [mondump],y
  1160  082a 202306             	jsr prhex
  1161  082d a95d               	lda #']'
  1162  082f 8f12fc1b           	sta IO_CON_CHAROUT
  1163  0833 8f13fc1b           	sta IO_CON_REGISTER
  1164                          amod4
  1165  0837 60                 	rts
  1166                          	!zone amod5
  1167                          amod5
  1168  0838 a923               	lda #'#'
  1169  083a 8f12fc1b           	sta IO_CON_CHAROUT
  1170  083e 8f13fc1b           	sta IO_CON_REGISTER
  1171  0842 a924               	lda #'$'
  1172  0844 8f12fc1b           	sta IO_CON_CHAROUT
  1173  0848 8f13fc1b           	sta IO_CON_REGISTER
  1174  084c a52f               	lda scratch1
  1175  084e c902               	cmp #$02
  1176  0850 f008               	beq .amod508
  1177                          .amod516
  1178  0852 a00200             	ldy #$0002
  1179  0855 b73a               	lda [mondump],y
  1180  0857 202306             	jsr prhex
  1181                          .amod508
  1182  085a a00100             	ldy #$0001
  1183  085d b73a               	lda [mondump],y
  1184  085f 202306             	jsr prhex
  1185  0862 60                 	rts
  1186                          amod6
  1187  0863 a924               	lda #'$'
  1188  0865 8f12fc1b           	sta IO_CON_CHAROUT
  1189  0869 8f13fc1b           	sta IO_CON_REGISTER
  1190  086d a00200             	ldy #$0002
  1191  0870 b73a               	lda [mondump],y
  1192  0872 202306             	jsr prhex
  1193  0875 88                 	dey
  1194  0876 b73a               	lda [mondump],y
  1195  0878 4c2306             	jmp prhex
  1196                          amod7
  1197  087b a924               	lda #'$'
  1198  087d 8f12fc1b           	sta IO_CON_CHAROUT
  1199  0881 8f13fc1b           	sta IO_CON_REGISTER
  1200  0885 a00300             	ldy #$0003
  1201  0888 b73a               	lda [mondump],y
  1202  088a 202306             	jsr prhex
  1203  088d 88                 	dey
  1204  088e b73a               	lda [mondump],y
  1205  0890 202306             	jsr prhex
  1206  0893 88                 	dey
  1207  0894 b73a               	lda [mondump],y
  1208  0896 4c2306             	jmp prhex
  1209                          amod11
  1210  0899 a00300             	ldy #$0003
  1211  089c 842a               	sty scratch2			;number of bytes to bump offset
  1212  089e a00200             	ldy #$0002
  1213  08a1 b73a               	lda [mondump],y
  1214  08a3 eb                 	xba
  1215  08a4 88                 	dey
  1216  08a5 b73a               	lda [mondump],y
  1217  08a7 8014               	bra amod8nosign
  1218                          amod8
  1219  08a9 a00200             	ldy #$0002
  1220  08ac 842a               	sty scratch2
  1221  08ae a900               	lda #$00
  1222  08b0 eb                 	xba						;clear high byte of A
  1223                          amod8a
  1224  08b1 a00100             	ldy #$0001
  1225  08b4 b73a               	lda [mondump],y			;get rel byte
  1226  08b6 1005               	bpl amod8nosign
  1227  08b8 48                 	pha
  1228  08b9 a9ff               	lda #$ff
  1229  08bb eb                 	xba						;sign extend if negative
  1230  08bc 68                 	pla
  1231                          amod8nosign
  1232  08bd c230               	rep #$30
  1233                          	!al
  1234  08bf 18                 	clc
  1235  08c0 653a               	adc mondump				;add to our current disassembly address
  1236  08c2 18                 	clc
  1237  08c3 652a               	adc scratch2			;add offset for instruction size
  1238  08c5 aa                 	tax
  1239  08c6 e220               	sep #$20
  1240                          	!as
  1241  08c8 a924               	lda #'$'
  1242  08ca 8f12fc1b           	sta IO_CON_CHAROUT
  1243  08ce 8f13fc1b           	sta IO_CON_REGISTER
  1244  08d2 201906             	jsr prhex16
  1245  08d5 60                 	rts
  1246                          amod9
  1247  08d6 a928               	lda #'('
  1248  08d8 8f12fc1b           	sta IO_CON_CHAROUT
  1249  08dc 8f13fc1b           	sta IO_CON_REGISTER
  1250  08e0 a924               	lda #'$'
  1251  08e2 8f12fc1b           	sta IO_CON_CHAROUT
  1252  08e6 8f13fc1b           	sta IO_CON_REGISTER
  1253  08ea a00100             	ldy #$0001
  1254  08ed b73a               	lda [mondump],y
  1255  08ef 202306             	jsr prhex
  1256  08f2 a929               	lda #')'
  1257  08f4 8f12fc1b           	sta IO_CON_CHAROUT
  1258  08f8 8f13fc1b           	sta IO_CON_REGISTER
  1259  08fc a92c               	lda #','
  1260  08fe 8f12fc1b           	sta IO_CON_CHAROUT
  1261  0902 8f13fc1b           	sta IO_CON_REGISTER
  1262  0906 a959               	lda #'Y'
  1263  0908 8f12fc1b           	sta IO_CON_CHAROUT
  1264  090c 8f13fc1b           	sta IO_CON_REGISTER
  1265  0910 60                 	rts
  1266                          amoda
  1267  0911 a928               	lda #'('
  1268  0913 8f12fc1b           	sta IO_CON_CHAROUT
  1269  0917 8f13fc1b           	sta IO_CON_REGISTER
  1270  091b a924               	lda #'$'
  1271  091d 8f12fc1b           	sta IO_CON_CHAROUT
  1272  0921 8f13fc1b           	sta IO_CON_REGISTER
  1273  0925 a00100             	ldy #$0001
  1274  0928 b73a               	lda [mondump],y
  1275  092a 202306             	jsr prhex
  1276  092d a929               	lda #')'
  1277  092f 8f12fc1b           	sta IO_CON_CHAROUT
  1278  0933 8f13fc1b           	sta IO_CON_REGISTER
  1279  0937 60                 	rts
  1280                          amodb
  1281  0938 a928               	lda #'('
  1282  093a 8f12fc1b           	sta IO_CON_CHAROUT
  1283  093e 8f13fc1b           	sta IO_CON_REGISTER
  1284  0942 a924               	lda #'$'
  1285  0944 8f12fc1b           	sta IO_CON_CHAROUT
  1286  0948 8f13fc1b           	sta IO_CON_REGISTER
  1287  094c a00100             	ldy #$0001
  1288  094f b73a               	lda [mondump],y
  1289  0951 202306             	jsr prhex
  1290  0954 a92c               	lda #','
  1291  0956 8f12fc1b           	sta IO_CON_CHAROUT
  1292  095a 8f13fc1b           	sta IO_CON_REGISTER
  1293  095e a953               	lda #'S'
  1294  0960 8f12fc1b           	sta IO_CON_CHAROUT
  1295  0964 8f13fc1b           	sta IO_CON_REGISTER
  1296  0968 a929               	lda #')'
  1297  096a 8f12fc1b           	sta IO_CON_CHAROUT
  1298  096e 8f13fc1b           	sta IO_CON_REGISTER
  1299  0972 a92c               	lda #','
  1300  0974 8f12fc1b           	sta IO_CON_CHAROUT
  1301  0978 8f13fc1b           	sta IO_CON_REGISTER
  1302  097c a959               	lda #'Y'
  1303  097e 8f12fc1b           	sta IO_CON_CHAROUT
  1304  0982 8f13fc1b           	sta IO_CON_REGISTER
  1305  0986 60                 	rts
  1306                          amodc
  1307  0987 a924               	lda #'$'
  1308  0989 8f12fc1b           	sta IO_CON_CHAROUT
  1309  098d 8f13fc1b           	sta IO_CON_REGISTER
  1310  0991 a00100             	ldy #$0001
  1311  0994 b73a               	lda [mondump],y
  1312  0996 202306             	jsr prhex
  1313  0999 a92c               	lda #','
  1314  099b 8f12fc1b           	sta IO_CON_CHAROUT
  1315  099f 8f13fc1b           	sta IO_CON_REGISTER
  1316  09a3 a958               	lda #'X'
  1317  09a5 8f12fc1b           	sta IO_CON_CHAROUT
  1318  09a9 8f13fc1b           	sta IO_CON_REGISTER
  1319  09ad 60                 	rts
  1320                          amodd
  1321  09ae a95b               	lda #'['
  1322  09b0 8f12fc1b           	sta IO_CON_CHAROUT
  1323  09b4 8f13fc1b           	sta IO_CON_REGISTER
  1324  09b8 a924               	lda #'$'
  1325  09ba 8f12fc1b           	sta IO_CON_CHAROUT
  1326  09be 8f13fc1b           	sta IO_CON_REGISTER
  1327  09c2 a00100             	ldy #$0001
  1328  09c5 b73a               	lda [mondump],y
  1329  09c7 202306             	jsr prhex
  1330  09ca a95d               	lda #']'
  1331  09cc 8f12fc1b           	sta IO_CON_CHAROUT
  1332  09d0 8f13fc1b           	sta IO_CON_REGISTER
  1333  09d4 a92c               	lda #','
  1334  09d6 8f12fc1b           	sta IO_CON_CHAROUT
  1335  09da 8f13fc1b           	sta IO_CON_REGISTER
  1336  09de a959               	lda #'Y'
  1337  09e0 8f12fc1b           	sta IO_CON_CHAROUT
  1338  09e4 8f13fc1b           	sta IO_CON_REGISTER
  1339  09e8 60                 	rts
  1340                          amode
  1341  09e9 a924               	lda #'$'
  1342  09eb 8f12fc1b           	sta IO_CON_CHAROUT
  1343  09ef 8f13fc1b           	sta IO_CON_REGISTER
  1344  09f3 a00200             	ldy #$0002
  1345  09f6 b73a               	lda [mondump],y
  1346  09f8 202306             	jsr prhex
  1347  09fb 88                 	dey
  1348  09fc b73a               	lda [mondump],y
  1349  09fe 202306             	jsr prhex
  1350  0a01 a92c               	lda #','
  1351  0a03 8f12fc1b           	sta IO_CON_CHAROUT
  1352  0a07 8f13fc1b           	sta IO_CON_REGISTER
  1353  0a0b a958               	lda #'X'
  1354  0a0d 8f12fc1b           	sta IO_CON_CHAROUT
  1355  0a11 8f13fc1b           	sta IO_CON_REGISTER
  1356  0a15 60                 	rts
  1357                          amodf
  1358  0a16 a924               	lda #'$'
  1359  0a18 8f12fc1b           	sta IO_CON_CHAROUT
  1360  0a1c 8f13fc1b           	sta IO_CON_REGISTER
  1361  0a20 a00200             	ldy #$0002
  1362  0a23 b73a               	lda [mondump],y
  1363  0a25 202306             	jsr prhex
  1364  0a28 88                 	dey
  1365  0a29 b73a               	lda [mondump],y
  1366  0a2b 202306             	jsr prhex
  1367  0a2e a92c               	lda #','
  1368  0a30 8f12fc1b           	sta IO_CON_CHAROUT
  1369  0a34 8f13fc1b           	sta IO_CON_REGISTER
  1370  0a38 a959               	lda #'Y'
  1371  0a3a 8f12fc1b           	sta IO_CON_CHAROUT
  1372  0a3e 8f13fc1b           	sta IO_CON_REGISTER
  1373  0a42 60                 	rts
  1374                          amod10
  1375  0a43 a924               	lda #'$'
  1376  0a45 8f12fc1b           	sta IO_CON_CHAROUT
  1377  0a49 8f13fc1b           	sta IO_CON_REGISTER
  1378  0a4d a00300             	ldy #$0003
  1379  0a50 b73a               	lda [mondump],y
  1380  0a52 202306             	jsr prhex
  1381  0a55 88                 	dey
  1382  0a56 b73a               	lda [mondump],y
  1383  0a58 202306             	jsr prhex
  1384  0a5b 88                 	dey
  1385  0a5c b73a               	lda [mondump],y
  1386  0a5e 202306             	jsr prhex
  1387  0a61 a92c               	lda #','
  1388  0a63 8f12fc1b           	sta IO_CON_CHAROUT
  1389  0a67 8f13fc1b           	sta IO_CON_REGISTER
  1390  0a6b a958               	lda #'X'
  1391  0a6d 8f12fc1b           	sta IO_CON_CHAROUT
  1392  0a71 8f13fc1b           	sta IO_CON_REGISTER
  1393  0a75 60                 	rts
  1394                          amod12
  1395  0a76 a928               	lda #'('
  1396  0a78 8f12fc1b           	sta IO_CON_CHAROUT
  1397  0a7c 8f13fc1b           	sta IO_CON_REGISTER
  1398  0a80 a924               	lda #'$'
  1399  0a82 8f12fc1b           	sta IO_CON_CHAROUT
  1400  0a86 8f13fc1b           	sta IO_CON_REGISTER
  1401  0a8a a00200             	ldy #$0002
  1402  0a8d b73a               	lda [mondump],y
  1403  0a8f 202306             	jsr prhex
  1404  0a92 88                 	dey
  1405  0a93 b73a               	lda [mondump],y
  1406  0a95 202306             	jsr prhex
  1407  0a98 a929               	lda #')'
  1408  0a9a 8f12fc1b           	sta IO_CON_CHAROUT
  1409  0a9e 8f13fc1b           	sta IO_CON_REGISTER
  1410  0aa2 60                 	rts
  1411                          amod13
  1412  0aa3 a928               	lda #'('
  1413  0aa5 8f12fc1b           	sta IO_CON_CHAROUT
  1414  0aa9 8f13fc1b           	sta IO_CON_REGISTER
  1415  0aad a924               	lda #'$'
  1416  0aaf 8f12fc1b           	sta IO_CON_CHAROUT
  1417  0ab3 8f13fc1b           	sta IO_CON_REGISTER
  1418  0ab7 a00200             	ldy #$0002
  1419  0aba b73a               	lda [mondump],y
  1420  0abc 202306             	jsr prhex
  1421  0abf 88                 	dey
  1422  0ac0 b73a               	lda [mondump],y
  1423  0ac2 202306             	jsr prhex
  1424  0ac5 a92c               	lda #','
  1425  0ac7 8f12fc1b           	sta IO_CON_CHAROUT
  1426  0acb 8f13fc1b           	sta IO_CON_REGISTER
  1427  0acf a958               	lda #'X'
  1428  0ad1 8f12fc1b           	sta IO_CON_CHAROUT
  1429  0ad5 8f13fc1b           	sta IO_CON_REGISTER
  1430  0ad9 a929               	lda #')'
  1431  0adb 8f12fc1b           	sta IO_CON_CHAROUT
  1432  0adf 8f13fc1b           	sta IO_CON_REGISTER
  1433  0ae3 60                 	rts
  1434                          amod14
  1435  0ae4 a924               	lda #'$'
  1436  0ae6 8f12fc1b           	sta IO_CON_CHAROUT
  1437  0aea 8f13fc1b           	sta IO_CON_REGISTER
  1438  0aee a00100             	ldy #$0001
  1439  0af1 b73a               	lda [mondump],y
  1440  0af3 202306             	jsr prhex
  1441  0af6 a92c               	lda #','
  1442  0af8 8f12fc1b           	sta IO_CON_CHAROUT
  1443  0afc 8f13fc1b           	sta IO_CON_REGISTER
  1444  0b00 a959               	lda #'Y'
  1445  0b02 8f12fc1b           	sta IO_CON_CHAROUT
  1446  0b06 8f13fc1b           	sta IO_CON_REGISTER
  1447  0b0a 60                 	rts
  1448                          	
  1449                          						;test branches for disassembly purposes..
  1450  0b0b 70d7               	bvs amod14
  1451  0b0d 7010               	bvs is816
  1452  0b0f 7092               	bvs amod13
  1453  0b11 703d               	bvs listamod
  1454  0b13 6260ff             	per amod12
  1455  0b16 620600             	per is816
  1456  0b19 6227ff             	per amod10
  1457  0b1c 623100             	per listamod
  1458                          	
  1459                          	!zone is816
  1460                          is816
  1461  0b1f 48                 	pha
  1462  0b20 291f               	and #$1f
  1463  0b22 c909               	cmp #$09				;09, 29, 49, etc?
  1464  0b24 d006               	bne .testx
  1465  0b26 242d               	bit alarge				;16 bit?
  1466  0b28 3020               	bmi .is16
  1467  0b2a 1018               	bpl .is8
  1468                          .testx
  1469  0b2c 68                 	pla
  1470  0b2d 48                 	pha
  1471  0b2e c9a0               	cmp #$a0
  1472  0b30 f00e               	beq .isx
  1473  0b32 c9a2               	cmp #$a2
  1474  0b34 f00a               	beq .isx
  1475  0b36 c9c0               	cmp #$c0
  1476  0b38 f006               	beq .isx
  1477  0b3a c9e0               	cmp #$e0
  1478  0b3c f002               	beq .isx
  1479  0b3e 68                 	pla						;made it here, not an accumulator or index instruction
  1480  0b3f 60                 	rts
  1481                          .isx
  1482  0b40 242e               	bit xlarge
  1483  0b42 3006               	bmi .is16				;or else fall thru
  1484                          .is8
  1485  0b44 a902               	lda #$2
  1486  0b46 852f               	sta scratch1
  1487  0b48 68                 	pla
  1488  0b49 60                 	rts
  1489                          .is16
  1490  0b4a a903               	lda #$3
  1491  0b4c 852f               	sta scratch1
  1492  0b4e 68                 	pla
  1493  0b4f 60                 	rts
  1494                          	
  1495                          listamod
  1496  0b50 a607               	!16 amod0			;$xx
  1497  0b52 b907               	!16 amod1			;($xx,X)
  1498  0b54 f407               	!16 amod2			;x,S
  1499  0b56 1108               	!16 amod3			;[$xx]
  1500  0b58 3708               	!16 amod4			;implied
  1501  0b5a 3808               	!16 amod5			;#$xx (or #$yyxx)
  1502  0b5c 6308               	!16 amod6			;$yyxx
  1503  0b5e 7b08               	!16 amod7			;$zzyyxx
  1504  0b60 a908               	!16 amod8			;rel8
  1505  0b62 d608               	!16 amod9			;($xx),Y
  1506  0b64 1109               	!16 amoda			;($xx)
  1507  0b66 3809               	!16 amodb			;(xx,S),Y
  1508  0b68 8709               	!16 amodc			;$xx,X
  1509  0b6a ae09               	!16 amodd			;[$xx],Y
  1510  0b6c e909               	!16 amode			;$yyxx,X
  1511  0b6e 160a               	!16 amodf			;$yyxx,Y
  1512  0b70 430a               	!16 amod10			;$zzyyxx,X
  1513  0b72 9908               	!16 amod11			;rel16
  1514  0b74 760a               	!16 amod12			;($yyxx)
  1515  0b76 a30a               	!16 amod13			;($yyxx,X)
  1516  0b78 e40a               	!16 amod14			;$xx,Y
  1517  0b7a 980e               	!16 amod15			;[$yyxx]
  1518  0b7c b50e               	!16 amod16			;$ss,$dd (MVN/MVP: source bank, destination bank)
  1519                          	
  1520                          mnemlenmode
  1521  0b7e 40                 	!byte %01000000		;00 brk 2/$xx
  1522  0b7f 41                 	!byte %01000001		;01 ora 2/($xx,x)
  1523  0b80 40                 	!byte %01000000		;02 cop 2/$xx
  1524  0b81 42                 	!byte %01000010		;03 ora 2/x,s
  1525  0b82 40                 	!byte %01000000		;04 tsb 2/$xx
  1526  0b83 40                 	!byte %01000000		;05 ora 2/$xx
  1527  0b84 40                 	!byte %01000000		;06 asl 2/$xx
  1528  0b85 43                 	!byte %01000011		;07 ora 2/[$xx]
  1529  0b86 24                 	!byte %00100100		;08 php 1
  1530  0b87 45                 	!byte %01000101		;09 ora 2/#imm
  1531  0b88 24                 	!byte %00100100		;0a asl 1
  1532  0b89 24                 	!byte %00100100		;0b phd 1
  1533  0b8a 66                 	!byte %01100110		;0c tsb 3/$yyxx
  1534  0b8b 66                 	!byte %01100110		;0d ora 3/$yyxx
  1535  0b8c 66                 	!byte %01100110		;0e asl 3/$yyxx
  1536  0b8d 87                 	!byte %10000111		;0f ora 4/$zzyyxx
  1537  0b8e 48                 	!byte %01001000		;10 bpl 2/rel8
  1538  0b8f 49                 	!byte %01001001		;11 ora 2/($xx),Y
  1539  0b90 4a                 	!byte %01001010		;12 ora 2/($xx)
  1540  0b91 4b                 	!byte %01001011		;13 ora 2/(x,s),Y
  1541  0b92 40                 	!byte %01000000		;14 trb 2/$xx
  1542  0b93 4c                 	!byte %01001100		;15 ora 2/$xx,X
  1543  0b94 4c                 	!byte %01001100		;16 asl 2/$xx,X
  1544  0b95 4d                 	!byte %01001101		;17 ora 2/[$xx],Y
  1545  0b96 24                 	!byte %00100100		;18 clc 1
  1546  0b97 6f                 	!byte %01101111		;19 ora 3/$yyxx,Y
  1547  0b98 24                 	!byte %00100100		;1a inc 1
  1548  0b99 24                 	!byte %00100100		;1b tcs 1
  1549  0b9a 66                 	!byte %01100110		;1c trb 3/$yyxx
  1550  0b9b 6e                 	!byte %01101110		;1d ora 3/$yyxx,X
  1551  0b9c 6e                 	!byte %01101110		;1e asl 3/$yyxx,X
  1552  0b9d 90                 	!byte %10010000		;1f ora 4/$zzyyxx,X
  1553  0b9e 66                 	!byte %01100110		;20 jsr 3/$yyxx
  1554  0b9f 41                 	!byte %01000001		;21 and 2/($xx,x)
  1555  0ba0 87                 	!byte %10000111		;22 jsl 4/$zzyyxx
  1556  0ba1 42                 	!byte %01000010		;23 and 2/x,s
  1557  0ba2 40                 	!byte %01000000		;24 bit 2/$xx
  1558  0ba3 40                 	!byte %01000000		;25 and 2/$xx
  1559  0ba4 40                 	!byte %01000000		;26 rol 2/$xx
  1560  0ba5 43                 	!byte %01000011		;27 and 2/[$xx]
  1561  0ba6 24                 	!byte %00100100		;28 plp 1
  1562  0ba7 45                 	!byte %01000101		;29 and 2/#imm
  1563  0ba8 24                 	!byte %00100100		;2a rol 1
  1564  0ba9 24                 	!byte %00100100		;2b pld 1
  1565  0baa 66                 	!byte %01100110		;2c bit 3/$yyxx
  1566  0bab 66                 	!byte %01100110		;2d and 3/$yyxx
  1567  0bac 66                 	!byte %01100110		;2e rol 3/$yyxx
  1568  0bad 87                 	!byte %10000111		;2f and 4/$zzyyxx
  1569  0bae 48                 	!byte %01001000		;30 bmi 2/rel8
  1570  0baf 49                 	!byte %01001001		;31 and 2/($xx),Y
  1571  0bb0 4a                 	!byte %01001010		;32 and 2/($xx)
  1572  0bb1 4b                 	!byte %01001011		;33 and 2/(x,s),Y
  1573  0bb2 4c                 	!byte %01001100		;34 bit 2/$xx,X
  1574  0bb3 4c                 	!byte %01001100		;35 and 2/$xx,X
  1575  0bb4 4c                 	!byte %01001100		;36 rol 2/$xx,X
  1576  0bb5 4d                 	!byte %01001101		;37 and 2/[$xx],Y
  1577  0bb6 24                 	!byte %00100100		;38 sec 1
  1578  0bb7 6f                 	!byte %01101111		;39 and 3/$yyxx,Y
  1579  0bb8 24                 	!byte %00100100		;3a dec 1
  1580  0bb9 24                 	!byte %00100100		;3b tsc 1
  1581  0bba 6e                 	!byte %01101110		;3c bit 3/$yyxx,X
  1582  0bbb 6e                 	!byte %01101110		;3d and 3/$yyxx,X
  1583  0bbc 6e                 	!byte %01101110		;3e rol 3/$yyxx,X
  1584  0bbd 90                 	!byte %10010000		;3f and 4/$zzyyxx,X
  1585  0bbe 24                 	!byte %00100100		;40 rti 1
  1586  0bbf 41                 	!byte %01000001		;41 eor 2/($xx,x)
  1587  0bc0 40                 	!byte %01000000		;42 wdm 2/$00
  1588  0bc1 42                 	!byte %01000010		;43 eor 2/x,s
  1589  0bc2 76                 	!byte %01110110		;44 mvp 3/$ss,$dd
  1590  0bc3 40                 	!byte %01000000		;45 eor 2/$xx
  1591  0bc4 40                 	!byte %01000000		;46 lsr 2/$xx
  1592  0bc5 43                 	!byte %01000011		;47 eor 2/[$xx]
  1593  0bc6 24                 	!byte %00100100		;48 pha 1
  1594  0bc7 45                 	!byte %01000101		;49 eor 2/#imm
  1595  0bc8 24                 	!byte %00100100		;4a lsr 1
  1596  0bc9 24                 	!byte %00100100		;4b phk 1
  1597  0bca 66                 	!byte %01100110		;4c jmp 3/$yyxx
  1598  0bcb 66                 	!byte %01100110		;4d eor 3/$yyxx
  1599  0bcc 66                 	!byte %01100110		;4e lsr 3/$yyxx
  1600  0bcd 87                 	!byte %10000111		;4f eor 4/$zzyyxx
  1601  0bce 48                 	!byte %01001000		;50 bvc 2/rel8
  1602  0bcf 49                 	!byte %01001001		;51 eor 2/($xx),Y
  1603  0bd0 4a                 	!byte %01001010		;52 eor 2/($xx)
  1604  0bd1 4b                 	!byte %01001011		;53 eor 2/(x,s),Y
  1605  0bd2 76                 	!byte %01110110		;54 mvn 3/$ss,$dd
  1606  0bd3 4c                 	!byte %01001100		;55 eor 2/$xx,X
  1607  0bd4 4c                 	!byte %01001100		;56 lsr 2/$xx,X
  1608  0bd5 4d                 	!byte %01001101		;57 eor 2/[$xx],Y
  1609  0bd6 24                 	!byte %00100100		;58 cli 1
  1610  0bd7 6f                 	!byte %01101111		;59 eor 3/$yyxx,Y
  1611  0bd8 24                 	!byte %00100100		;5a phy 1
  1612  0bd9 24                 	!byte %00100100		;5b tcd 1
  1613  0bda 87                 	!byte %10000111		;5c jml 4/$zzyyxx
  1614  0bdb 6e                 	!byte %01101110		;5d eor 3/$yyxx,X
  1615  0bdc 6e                 	!byte %01101110		;5e lsr 3/$yyxx,X
  1616  0bdd 90                 	!byte %10010000		;5f eor 4/$zzyyxx,X
  1617  0bde 24                 	!byte %00100100		;60 rts
  1618  0bdf 41                 	!byte %01000001		;61 adc 2/($xx,x)
  1619  0be0 71                 	!byte %01110001		;62 per 3/rel16
  1620  0be1 42                 	!byte %01000010		;63 adc 2/x,s
  1621  0be2 40                 	!byte %01000000		;64 stz 2/$xx
  1622  0be3 40                 	!byte %01000000		;65 adc 2/$xx
  1623  0be4 40                 	!byte %01000000		;66 ror 2/$xx
  1624  0be5 43                 	!byte %01000011		;67 adc 2/[$xx]
  1625  0be6 24                 	!byte %00100100		;68 pla 1
  1626  0be7 45                 	!byte %01000101		;69 adc 2/#imm
  1627  0be8 24                 	!byte %00100100		;6a ror 1
  1628  0be9 24                 	!byte %00100100		;6b rtl 1
  1629  0bea 72                 	!byte %01110010		;6c jmp 3/($yyxx)
  1630  0beb 66                 	!byte %01100110		;6d adc 3/$yyxx
  1631  0bec 66                 	!byte %01100110		;6e ror 3/$yyxx
  1632  0bed 87                 	!byte %10000111		;6f adc 4/$zzyyxx
  1633  0bee 48                 	!byte %01001000		;70 bvs 2/rel8
  1634  0bef 49                 	!byte %01001001		;71 adc 2/($xx),Y
  1635  0bf0 4a                 	!byte %01001010		;72 adc 2/($xx)
  1636  0bf1 4b                 	!byte %01001011		;73 adc 2/(x,s),Y
  1637  0bf2 4c                 	!byte %01001100		;74 stz 2/$xx,X
  1638  0bf3 4c                 	!byte %01001100		;75 adc 2/$xx,X
  1639  0bf4 4c                 	!byte %01001100		;76 ror 2/$xx,X
  1640  0bf5 4d                 	!byte %01001101		;77 adc 2/[$xx],Y
  1641  0bf6 24                 	!byte %00100100		;78 sei 1
  1642  0bf7 6f                 	!byte %01101111		;79 adc 3/$yyxx,Y
  1643  0bf8 24                 	!byte %00100100		;7a ply 1
  1644  0bf9 24                 	!byte %00100100		;7b tdc 1
  1645  0bfa 73                 	!byte %01110011		;7c jmp 3/($yyxx,X)
  1646  0bfb 6e                 	!byte %01101110		;7d adc 3/$yyxx,X
  1647  0bfc 6e                 	!byte %01101110		;7e lsr 3/$yyxx,X
  1648  0bfd 90                 	!byte %10010000		;7f adc 4/$zzyyxx,X
  1649  0bfe 48                 	!byte %01001000		;80 bra 2/rel8
  1650  0bff 41                 	!byte %01000001		;81 sta 2/($xx,x)
  1651  0c00 71                 	!byte %01110001		;82 brl 3/rel16
  1652  0c01 42                 	!byte %01000010		;83 sta 2/x,s
  1653  0c02 40                 	!byte %01000000		;84 sty 2/$xx
  1654  0c03 40                 	!byte %01000000		;85 sta 2/$xx
  1655  0c04 40                 	!byte %01000000		;86 stx 2/$xx
  1656  0c05 43                 	!byte %01000011		;87 sta 2/[$xx]
  1657  0c06 24                 	!byte %00100100		;88 dey 1
  1658  0c07 45                 	!byte %01000101		;89 bit 2/#imm
  1659  0c08 24                 	!byte %00100100		;8a txa 1
  1660  0c09 24                 	!byte %00100100		;8b phb 1
  1661  0c0a 66                 	!byte %01100110		;8c sty 3/$yyxx
  1662  0c0b 66                 	!byte %01100110		;8d sta 3/$yyxx
  1663  0c0c 66                 	!byte %01100110		;8e stx 3/$yyxx
  1664  0c0d 87                 	!byte %10000111		;8f sta 4/$zzyyxx
  1665  0c0e 48                 	!byte %01001000		;90 bcc 2/rel8
  1666  0c0f 49                 	!byte %01001001		;91 sta 2/($xx),Y
  1667  0c10 4a                 	!byte %01001010		;92 sta 2/($xx)
  1668  0c11 4b                 	!byte %01001011		;93 sta 2/(x,s),Y
  1669  0c12 4c                 	!byte %01001100		;94 sty 2/$xx,X
  1670  0c13 4c                 	!byte %01001100		;95 sta 2/$xx,X
  1671  0c14 54                 	!byte %01010100		;96 stx 2/$xx,Y
  1672  0c15 4d                 	!byte %01001101		;97 sta 2/[$xx],Y
  1673  0c16 24                 	!byte %00100100		;98 txa 1
  1674  0c17 6f                 	!byte %01101111		;99 sta 3/$yyxx,Y
  1675  0c18 24                 	!byte %00100100		;9a txs 1
  1676  0c19 24                 	!byte %00100100		;9b txy 1
  1677  0c1a 66                 	!byte %01100110		;9c stz 3/$yyxx
  1678  0c1b 6e                 	!byte %01101110		;9d sta 3/$yyxx,X
  1679  0c1c 6e                 	!byte %01101110		;9e stz 3/$yyxx,X
  1680  0c1d 90                 	!byte %10010000		;9f sta 4/$zzyyxx,X
  1681  0c1e 45                 	!byte %01000101		;a0 ldy 2/#imm
  1682  0c1f 41                 	!byte %01000001		;a1 lda 2/($xx,x)
  1683  0c20 45                 	!byte %01000101		;a2 ldx 2/#imm
  1684  0c21 42                 	!byte %01000010		;a3 lda 2/x,s
  1685  0c22 40                 	!byte %01000000		;a4 ldy 2/$xx
  1686  0c23 40                 	!byte %01000000		;a5 sta 2/$xx
  1687  0c24 40                 	!byte %01000000		;a6 ldx 2/$xx
  1688  0c25 43                 	!byte %01000011		;a7 lda 2/[$xx]
  1689  0c26 24                 	!byte %00100100		;a8 tay 1
  1690  0c27 45                 	!byte %01000101		;a9 lda 2/#imm
  1691  0c28 24                 	!byte %00100100		;aa tax 1
  1692  0c29 24                 	!byte %00100100		;ab plb 1
  1693  0c2a 66                 	!byte %01100110		;ac ldy 3/$yyxx
  1694  0c2b 66                 	!byte %01100110		;ad lda 3/$yyxx
  1695  0c2c 66                 	!byte %01100110		;ae ldx 3/$yyxx
  1696  0c2d 87                 	!byte %10000111		;af lda 4/$zzyyxx
  1697  0c2e 48                 	!byte %01001000		;b0 bcs 2/rel8
  1698  0c2f 49                 	!byte %01001001		;b1 lda 2/($xx),Y
  1699  0c30 4a                 	!byte %01001010		;b2 lda 2/($xx)
  1700  0c31 4b                 	!byte %01001011		;b3 lda 2/(x,s),Y
  1701  0c32 4c                 	!byte %01001100		;b4 ldy 2/$xx,X
  1702  0c33 4c                 	!byte %01001100		;b5 lda 2/$xx,X
  1703  0c34 54                 	!byte %01010100		;b6 ldx 2/$xx,Y
  1704  0c35 4d                 	!byte %01001101		;b7 lda 2/[$xx],Y
  1705  0c36 24                 	!byte %00100100		;b8 clv 1
  1706  0c37 6f                 	!byte %01101111		;b9 lda 3/$yyxx,Y
  1707  0c38 24                 	!byte %00100100		;ba tsx 1
  1708  0c39 24                 	!byte %00100100		;bb tyx 1
  1709  0c3a 6e                 	!byte %01101110		;bc ldy 3/$yyxx,X
  1710  0c3b 6e                 	!byte %01101110		;bd lda 3/$yyxx,X
  1711  0c3c 6f                 	!byte %01101111		;be ldx 3/$yyxx,Y
  1712  0c3d 90                 	!byte %10010000		;bf lda 4/$zzyyxx,X
  1713  0c3e 45                 	!byte %01000101		;c0 cpy 2/#imm
  1714  0c3f 41                 	!byte %01000001		;c1 cmp 2/($xx,x)
  1715  0c40 45                 	!byte %01000101		;c2 rep 2/#imm
  1716  0c41 42                 	!byte %01000010		;c3 cmp 2/x,s
  1717  0c42 40                 	!byte %01000000		;c4 cpx 2/$xx
  1718  0c43 40                 	!byte %01000000		;c5 cmp 2/$xx
  1719  0c44 40                 	!byte %01000000		;c6 dec 2/$xx
  1720  0c45 43                 	!byte %01000011		;c7 cmp 2/[$xx]
  1721  0c46 24                 	!byte %00100100		;c8 iny 1
  1722  0c47 45                 	!byte %01000101		;c9 cmp 2/#imm
  1723  0c48 24                 	!byte %00100100		;ca dex 1
  1724  0c49 24                 	!byte %00100100		;cb wai 1
  1725  0c4a 66                 	!byte %01100110		;cc cpy 3/$yyxx
  1726  0c4b 66                 	!byte %01100110		;cd cmp 3/$yyxx
  1727  0c4c 66                 	!byte %01100110		;ce dec 3/$yyxx
  1728  0c4d 87                 	!byte %10000111		;cf cmp 4/$zzyyxx
  1729  0c4e 48                 	!byte %01001000		;d0 bne 2/rel8
  1730  0c4f 49                 	!byte %01001001		;d1 cmp 2/($xx),Y
  1731  0c50 4a                 	!byte %01001010		;d2 cmp 2/($xx)
  1732  0c51 4b                 	!byte %01001011		;d3 cmp 2/(x,s),Y
  1733  0c52 4a                 	!byte %01001010		;d4 pei 2/($xx)
  1734  0c53 4c                 	!byte %01001100		;d5 cmp 2/$xx,X
  1735  0c54 4c                 	!byte %01001100		;d6 dec 2/$xx,X
  1736  0c55 4d                 	!byte %01001101		;d7 cmp 2/[$xx],Y
  1737  0c56 24                 	!byte %00100100		;d8 cld 1
  1738  0c57 6f                 	!byte %01101111		;d9 cmp 3/$yyxx,Y
  1739  0c58 24                 	!byte %00100100		;da phx 1
  1740  0c59 24                 	!byte %00100100		;db stp 1
  1741  0c5a 75                 	!byte %01110101		;dc jml 3/[$yyxx]
  1742  0c5b 6e                 	!byte %01101110		;dd cmp 3/$yyxx,X
  1743  0c5c 6e                 	!byte %01101110		;de dec 3/$yyxx,X
  1744  0c5d 90                 	!byte %10010000		;df cmp 4/$zzyyxx,X
  1745  0c5e 45                 	!byte %01000101		;e0 cpx 2/#imm
  1746  0c5f 41                 	!byte %01000001		;e1 sbc 2/($xx,x)
  1747  0c60 45                 	!byte %01000101		;e2 sep 2/#imm
  1748  0c61 42                 	!byte %01000010		;e3 sbc 2/x,s
  1749  0c62 40                 	!byte %01000000		;e4 cpx 2/$xx
  1750  0c63 40                 	!byte %01000000		;e5 sbc 2/$xx
  1751  0c64 40                 	!byte %01000000		;e6 inc 2/$xx
  1752  0c65 43                 	!byte %01000011		;e7 sbc 2/[$xx]
  1753  0c66 24                 	!byte %00100100		;e8 inx 1
  1754  0c67 45                 	!byte %01000101		;e9 sbc 2/#imm
  1755  0c68 24                 	!byte %00100100		;ea nop 1
  1756  0c69 24                 	!byte %00100100		;eb xba 1
  1757  0c6a 66                 	!byte %01100110		;ec cpx 3/$yyxx
  1758  0c6b 66                 	!byte %01100110		;ed sbc 3/$yyxx
  1759  0c6c 66                 	!byte %01100110		;ee inc 3/$yyxx
  1760  0c6d 87                 	!byte %10000111		;ef sbc 4/$zzyyxx
  1761  0c6e 48                 	!byte %01001000		;f0 beq 2/rel8
  1762  0c6f 49                 	!byte %01001001		;f1 sbc 2/($xx),Y
  1763  0c70 4a                 	!byte %01001010		;f2 sbc 2/($xx)
  1764  0c71 4b                 	!byte %01001011		;f3 sbc 2/(x,s),Y
  1765  0c72 66                 	!byte %01100110		;f4 pea 3/$yyxx
  1766  0c73 4c                 	!byte %01001100		;f5 sbc 2/$xx,X
  1767  0c74 4c                 	!byte %01001100		;f6 inc 2/$xx,X
  1768  0c75 4d                 	!byte %01001101		;f7 sbc 2/[$xx],Y
  1769  0c76 24                 	!byte %00100100		;f8 sed 1
  1770  0c77 6f                 	!byte %01101111		;f9 sbc 3/$yyxx,Y
  1771  0c78 24                 	!byte %00100100		;fa plx 1
  1772  0c79 24                 	!byte %00100100		;fb xce 1
  1773  0c7a 73                 	!byte %01110011		;fc jsr 3/($yyxx)
  1774  0c7b 6e                 	!byte %01101110		;fd sbc 3/$yyxx,X
  1775  0c7c 6e                 	!byte %01101110		;fe inc 3/$yyxx,X
  1776  0c7d 90                 	!byte %10010000		;ff sbc 4/$zzyyxx,X
  1777                          mnemlist
  1778  0c7e 00                 	!byte $00			;00 brk
  1779  0c7f 02                 	!byte $02			;01 ora
  1780  0c80 01                 	!byte $01			;02 cop
  1781  0c81 02                 	!byte $02			;03 ora
  1782  0c82 03                 	!byte $03			;04 tsb
  1783  0c83 02                 	!byte $02			;05 ora
  1784  0c84 04                 	!byte $04			;06 asl
  1785  0c85 02                 	!byte $02			;07 ora
  1786  0c86 05                 	!byte $05			;08 php
  1787  0c87 02                 	!byte $02			;09 ora
  1788  0c88 04                 	!byte $04			;0a asl
  1789  0c89 06                 	!byte $06			;0b phd
  1790  0c8a 03                 	!byte $03			;0c tsb
  1791  0c8b 02                 	!byte $02			;0d ora
  1792  0c8c 04                 	!byte $04			;0e asl
  1793  0c8d 02                 	!byte $02			;0f ora
  1794  0c8e 07                 	!byte $07			;10 bpl
  1795  0c8f 02                 	!byte $02			;11 ora
  1796  0c90 02                 	!byte $02			;12 ora
  1797  0c91 02                 	!byte $02			;13 ora
  1798  0c92 08                 	!byte $08			;14 trb
  1799  0c93 02                 	!byte $02			;15 ora
  1800  0c94 04                 	!byte $04			;16 asl
  1801  0c95 02                 	!byte $02			;17 ora
  1802  0c96 09                 	!byte $09			;18 clc
  1803  0c97 02                 	!byte $02			;19 ora
  1804  0c98 0a                 	!byte $0a			;1a inc
  1805  0c99 0b                 	!byte $0b			;1b tcs
  1806  0c9a 08                 	!byte $08			;1c trb
  1807  0c9b 02                 	!byte $02			;1d ora
  1808  0c9c 04                 	!byte $04			;1e asl
  1809  0c9d 02                 	!byte $02			;1f ora
  1810  0c9e 0d                 	!byte $0d			;20 jsr
  1811  0c9f 0c                 	!byte $0c			;21 and
  1812  0ca0 0e                 	!byte $0e			;22 jsl
  1813  0ca1 0c                 	!byte $0c			;23 and
  1814  0ca2 10                 	!byte $10			;24 bit
  1815  0ca3 0c                 	!byte $0c			;25 and
  1816  0ca4 11                 	!byte $11			;26 rol
  1817  0ca5 0c                 	!byte $0c			;27 and
  1818  0ca6 12                 	!byte $12			;28 plp
  1819  0ca7 0c                 	!byte $0c			;29 and
  1820  0ca8 11                 	!byte $11			;2a rol
  1821  0ca9 13                 	!byte $13			;2b pld
  1822  0caa 10                 	!byte $10			;2c bit
  1823  0cab 0c                 	!byte $0c			;2d and
  1824  0cac 11                 	!byte $11			;2e rol
  1825  0cad 0c                 	!byte $0c			;2f and
  1826  0cae 14                 	!byte $14			;30 bmi
  1827  0caf 0c                 	!byte $0c			;31 and
  1828  0cb0 0c                 	!byte $0c			;32 and
  1829  0cb1 0c                 	!byte $0c			;33 and
  1830  0cb2 10                 	!byte $10			;34 bit
  1831  0cb3 0c                 	!byte $0c			;35 and
  1832  0cb4 11                 	!byte $11			;36 rol
  1833  0cb5 0c                 	!byte $0c			;37 and
  1834  0cb6 15                 	!byte $15			;38 sec
  1835  0cb7 0c                 	!byte $0c			;39 and
  1836  0cb8 0f                 	!byte $0f			;3a dec
  1837  0cb9 16                 	!byte $16			;3b tsc
  1838  0cba 10                 	!byte $10			;3c bit
  1839  0cbb 0c                 	!byte $0c			;3d and
  1840  0cbc 11                 	!byte $11			;3e rol
  1841  0cbd 0c                 	!byte $0c			;3f and
  1842  0cbe 17                 	!byte $17			;40 rti
  1843  0cbf 18                 	!byte $18			;41 eor
  1844  0cc0 19                 	!byte $19			;42 wdm
  1845  0cc1 18                 	!byte $18			;43 eor
  1846  0cc2 5c                 	!byte $5c			;44 mvp
  1847  0cc3 18                 	!byte $18			;45 eor
  1848  0cc4 1a                 	!byte $1a			;46 lsr
  1849  0cc5 18                 	!byte $18			;47 eor
  1850  0cc6 1b                 	!byte $1b			;48 pha
  1851  0cc7 18                 	!byte $18			;49 eor
  1852  0cc8 1a                 	!byte $1a			;4a lsr
  1853  0cc9 1c                 	!byte $1c			;4b phk
  1854  0cca 1d                 	!byte $1d			;4c jmp
  1855  0ccb 18                 	!byte $18			;4d eor
  1856  0ccc 1a                 	!byte $1a			;4e lsr
  1857  0ccd 18                 	!byte $18			;4f eor
  1858  0cce 1e                 	!byte $1e			;50 bvc
  1859  0ccf 18                 	!byte $18			;51 eor
  1860  0cd0 18                 	!byte $18			;52 eor
  1861  0cd1 18                 	!byte $18			;53 eor
  1862  0cd2 5d                 	!byte $5d			;54 mvn
  1863  0cd3 18                 	!byte $18			;55 eor
  1864  0cd4 1a                 	!byte $1a			;56 lsr
  1865  0cd5 18                 	!byte $18			;57 eor
  1866  0cd6 1f                 	!byte $1f			;58 cli
  1867  0cd7 18                 	!byte $18			;59 eor
  1868  0cd8 20                 	!byte $20			;5a phy
  1869  0cd9 21                 	!byte $21			;5b tcd
  1870  0cda 22                 	!byte $22			;5c jml
  1871  0cdb 18                 	!byte $18			;5d eor
  1872  0cdc 1a                 	!byte $1a			;5e lsr
  1873  0cdd 18                 	!byte $18			;5f eor
  1874  0cde 23                 	!byte $23			;60 rts
  1875  0cdf 24                 	!byte $24			;61 adc
  1876  0ce0 25                 	!byte $25			;62 per
  1877  0ce1 24                 	!byte $24			;63 adc
  1878  0ce2 26                 	!byte $26			;64 stz
  1879  0ce3 24                 	!byte $24			;65 adc
  1880  0ce4 27                 	!byte $27			;66 ror
  1881  0ce5 24                 	!byte $24			;67 adc
  1882  0ce6 28                 	!byte $28			;68 pla
  1883  0ce7 24                 	!byte $24			;69 adc
  1884  0ce8 27                 	!byte $27			;6a ror
  1885  0ce9 29                 	!byte $29			;6b rtl
  1886  0cea 1d                 	!byte $1d			;6c jmp
  1887  0ceb 24                 	!byte $24			;6d adc
  1888  0cec 27                 	!byte $27			;6e ror
  1889  0ced 24                 	!byte $24			;6f adc
  1890  0cee 2a                 	!byte $2a			;70 bvs
  1891  0cef 24                 	!byte $24			;71 adc
  1892  0cf0 24                 	!byte $24			;72 adc
  1893  0cf1 24                 	!byte $24			;73 adc
  1894  0cf2 26                 	!byte $26			;74 stz
  1895  0cf3 24                 	!byte $24			;75 adc
  1896  0cf4 27                 	!byte $27			;76 ror
  1897  0cf5 24                 	!byte $24			;77 adc
  1898  0cf6 2b                 	!byte $2b			;78 sei
  1899  0cf7 24                 	!byte $24			;79 adc
  1900  0cf8 2c                 	!byte $2c			;7a ply
  1901  0cf9 2d                 	!byte $2d			;7b tdc
  1902  0cfa 1d                 	!byte $1d			;7c jmp
  1903  0cfb 24                 	!byte $24			;7d adc
  1904  0cfc 27                 	!byte $27			;7e ror
  1905  0cfd 24                 	!byte $24			;7f adc
  1906  0cfe 2e                 	!byte $2e			;80 bra
  1907  0cff 2f                 	!byte $2f			;81 sta
  1908  0d00 30                 	!byte $30			;82 brl
  1909  0d01 2f                 	!byte $2f			;83 sta
  1910  0d02 31                 	!byte $31			;84 sty
  1911  0d03 2f                 	!byte $2f			;85 sta
  1912  0d04 32                 	!byte $32			;86 stx
  1913  0d05 2f                 	!byte $2f			;87 sta
  1914  0d06 33                 	!byte $33			;88 dey
  1915  0d07 10                 	!byte $10			;89 bit
  1916  0d08 34                 	!byte $34			;8a txa
  1917  0d09 35                 	!byte $35			;8b phb
  1918  0d0a 31                 	!byte $31			;8c sty
  1919  0d0b 2f                 	!byte $2f			;8d sta
  1920  0d0c 32                 	!byte $32			;8e stx
  1921  0d0d 2f                 	!byte $2f			;8f sta
  1922  0d0e 36                 	!byte $36			;90 bcc
  1923  0d0f 2f                 	!byte $2f			;91 sta
  1924  0d10 2f                 	!byte $2f			;92 sta
  1925  0d11 2f                 	!byte $2f			;93 sta
  1926  0d12 31                 	!byte $31			;94 sty
  1927  0d13 2f                 	!byte $2f			;95 sta
  1928  0d14 32                 	!byte $32			;96 stx
  1929  0d15 2f                 	!byte $2f			;97 sta
  1930  0d16 37                 	!byte $37			;98 tya
  1931  0d17 2f                 	!byte $2f			;99 sta
  1932  0d18 38                 	!byte $38			;9a txs
  1933  0d19 39                 	!byte $39			;9b txy
  1934  0d1a 26                 	!byte $26			;9c stz
  1935  0d1b 2f                 	!byte $2f			;9d sta
  1936  0d1c 26                 	!byte $26			;9e stz
  1937  0d1d 2f                 	!byte $2f			;9f sta
  1938  0d1e 3c                 	!byte $3c			;a0 ldy
  1939  0d1f 3a                 	!byte $3a			;a1 lda
  1940  0d20 3b                 	!byte $3b			;a2 ldx
  1941  0d21 3a                 	!byte $3a			;a3 lda
  1942  0d22 3c                 	!byte $3c			;a4 ldy
  1943  0d23 3a                 	!byte $3a			;a5 lda
  1944  0d24 3b                 	!byte $3b			;a6 ldx
  1945  0d25 3a                 	!byte $3a			;a7 lda
  1946  0d26 3d                 	!byte $3d			;a8 tay
  1947  0d27 3a                 	!byte $3a			;a9 lda
  1948  0d28 3e                 	!byte $3e			;aa tax
  1949  0d29 3f                 	!byte $3f			;ab plb
  1950  0d2a 3c                 	!byte $3c			;ac ldy
  1951  0d2b 3a                 	!byte $3a			;ad lda
  1952  0d2c 3b                 	!byte $3b			;ae ldx
  1953  0d2d 3a                 	!byte $3a			;af lda
  1954  0d2e 40                 	!byte $40			;b0 bcs
  1955  0d2f 3a                 	!byte $3a			;b1 lda
  1956  0d30 3a                 	!byte $3a			;b2 lda
  1957  0d31 3a                 	!byte $3a			;b3 lda
  1958  0d32 3c                 	!byte $3c			;b4 ldy
  1959  0d33 3a                 	!byte $3a			;b5 lda
  1960  0d34 3b                 	!byte $3b			;b6 ldx
  1961  0d35 3a                 	!byte $3a			;b7 lda
  1962  0d36 41                 	!byte $41			;b8 clv
  1963  0d37 3a                 	!byte $3a			;b9 lda
  1964  0d38 42                 	!byte $42			;ba tsx
  1965  0d39 43                 	!byte $43			;bb tyx
  1966  0d3a 3c                 	!byte $3c			;bc ldy
  1967  0d3b 3a                 	!byte $3a			;bd lda
  1968  0d3c 3b                 	!byte $3b			;be ldx
  1969  0d3d 3a                 	!byte $3a			;bf lda
  1970  0d3e 46                 	!byte $46			;c0 cpy
  1971  0d3f 44                 	!byte $44			;c1 cmp
  1972  0d40 47                 	!byte $47			;c2 rep
  1973  0d41 44                 	!byte $44			;c3 cmp
  1974  0d42 46                 	!byte $46			;c4 cpy
  1975  0d43 44                 	!byte $44			;c5 cmp
  1976  0d44 48                 	!byte $48			;c6 dec
  1977  0d45 44                 	!byte $44			;c7 cmp
  1978  0d46 49                 	!byte $49			;c8 iny
  1979  0d47 44                 	!byte $44			;c9 cmp
  1980  0d48 4a                 	!byte $4a			;ca dex
  1981  0d49 4b                 	!byte $4b			;cb wai
  1982  0d4a 46                 	!byte $46			;cc cpy
  1983  0d4b 44                 	!byte $44			;cd cmp
  1984  0d4c 48                 	!byte $48			;ce dec
  1985  0d4d 44                 	!byte $44			;cf cmp
  1986  0d4e 4c                 	!byte $4c			;d0 bne
  1987  0d4f 44                 	!byte $44			;d1 cmp
  1988  0d50 44                 	!byte $44			;d2 cmp
  1989  0d51 44                 	!byte $44			;d3 cmp
  1990  0d52 4d                 	!byte $4d			;d4 pei
  1991  0d53 44                 	!byte $44			;d5 cmp
  1992  0d54 48                 	!byte $48			;d6 dec
  1993  0d55 44                 	!byte $44			;d7 cmp
  1994  0d56 4e                 	!byte $4e			;d8 cld
  1995  0d57 44                 	!byte $44			;d9 cmp
  1996  0d58 4f                 	!byte $4f			;da phx
  1997  0d59 50                 	!byte $50			;db stp
  1998  0d5a 22                 	!byte $22			;dc jml
  1999  0d5b 44                 	!byte $44			;dd cmp
  2000  0d5c 48                 	!byte $48			;de dec
  2001  0d5d 44                 	!byte $44			;df cmp
  2002  0d5e 51                 	!byte $51			;e0 cpx
  2003  0d5f 45                 	!byte $45			;e1 sbc
  2004  0d60 52                 	!byte $52			;e2 sep
  2005  0d61 45                 	!byte $45			;e3 sbc
  2006  0d62 51                 	!byte $51			;e4 cpx
  2007  0d63 45                 	!byte $45			;e5 sbc
  2008  0d64 53                 	!byte $53			;e6 inc
  2009  0d65 45                 	!byte $45			;e7 sbc
  2010  0d66 54                 	!byte $54			;e8 inx
  2011  0d67 45                 	!byte $45			;e9 sbc
  2012  0d68 55                 	!byte $55			;ea nop
  2013  0d69 56                 	!byte $56			;eb xba
  2014  0d6a 51                 	!byte $51			;ec cpx
  2015  0d6b 45                 	!byte $45			;ed sbc
  2016  0d6c 53                 	!byte $53			;ee inc
  2017  0d6d 45                 	!byte $45			;ef sbc
  2018  0d6e 57                 	!byte $57			;f0 beq
  2019  0d6f 45                 	!byte $45			;f1 sbc
  2020  0d70 45                 	!byte $45			;f2 sbc
  2021  0d71 45                 	!byte $45			;f3 sbc
  2022  0d72 58                 	!byte $58			;f4 pea
  2023  0d73 45                 	!byte $45			;f5 sbc
  2024  0d74 53                 	!byte $53			;f6 inc
  2025  0d75 45                 	!byte $45			;f7 sbc
  2026  0d76 59                 	!byte $59			;f8 sed
  2027  0d77 45                 	!byte $45			;f9 sbc
  2028  0d78 5a                 	!byte $5a			;fa plx
  2029  0d79 5b                 	!byte $5b			;fb xce
  2030  0d7a 0d                 	!byte $0d			;fc jsr
  2031  0d7b 45                 	!byte $45			;fd sbc
  2032  0d7c 53                 	!byte $53			;fe inc
  2033  0d7d 45                 	!byte $45			;ff sbc
  2034                          mnems
  2035  0d7e 42524b             	!tx "BRK"			;0
  2036  0d81 434f50             	!tx "COP"			;1
  2037  0d84 4f5241             	!tx "ORA"			;2
  2038  0d87 545342             	!tx "TSB"			;3
  2039  0d8a 41534c             	!tx "ASL"			;4
  2040  0d8d 504850             	!tx "PHP"			;5
  2041  0d90 504844             	!tx "PHD"			;6
  2042  0d93 42504c             	!tx "BPL"			;7
  2043  0d96 545242             	!tx "TRB"			;8
  2044  0d99 434c43             	!tx "CLC"			;9
  2045  0d9c 494e43             	!tx "INC"			;a
  2046  0d9f 544353             	!tx "TCS"			;b
  2047  0da2 414e44             	!tx "AND"			;c
  2048  0da5 4a5352             	!tx "JSR"			;d
  2049  0da8 4a534c             	!tx "JSL"			;e
  2050  0dab 444543             	!tx "DEC"			;f
  2051  0dae 424954             	!tx "BIT"			;10
  2052  0db1 524f4c             	!tx "ROL"			;11
  2053  0db4 504c50             	!tx "PLP"			;12
  2054  0db7 504c44             	!tx "PLD"			;13
  2055  0dba 424d49             	!tx "BMI"			;14
  2056  0dbd 534543             	!tx "SEC"			;15
  2057  0dc0 545343             	!tx "TSC"			;16
  2058  0dc3 525449             	!tx "RTI"			;17
  2059  0dc6 454f52             	!tx "EOR"			;18
  2060  0dc9 57444d             	!tx "WDM"			;19
  2061  0dcc 4c5352             	!tx "LSR"			;1a
  2062  0dcf 504841             	!tx "PHA"			;1b
  2063  0dd2 50484b             	!tx "PHK"			;1c
  2064  0dd5 4a4d50             	!tx "JMP"			;1d
  2065  0dd8 425643             	!tx "BVC"			;1e
  2066  0ddb 434c49             	!tx "CLI"			;1f
  2067  0dde 504859             	!tx "PHY"			;20
  2068  0de1 544344             	!tx "TCD"			;21
  2069  0de4 4a4d4c             	!tx "JML"			;22
  2070  0de7 525453             	!tx "RTS"			;23
  2071  0dea 414443             	!tx "ADC"			;24
  2072  0ded 504552             	!tx "PER"			;25
  2073  0df0 53545a             	!tx "STZ"			;26
  2074  0df3 524f52             	!tx "ROR"			;27
  2075  0df6 504c41             	!tx "PLA"			;28
  2076  0df9 52544c             	!tx "RTL"			;29
  2077  0dfc 425653             	!tx "BVS"			;2a
  2078  0dff 534549             	!tx "SEI"			;2b
  2079  0e02 504c59             	!tx "PLY"			;2c
  2080  0e05 544443             	!tx "TDC"			;2d
  2081  0e08 425241             	!tx "BRA"			;2e
  2082  0e0b 535441             	!tx "STA"			;2f
  2083  0e0e 42524c             	!tx "BRL"			;30
  2084  0e11 535459             	!tx "STY"			;31
  2085  0e14 535458             	!tx "STX"			;32
  2086  0e17 444559             	!tx "DEY"			;33
  2087  0e1a 545841             	!tx "TXA"			;34
  2088  0e1d 504842             	!tx "PHB"			;35
  2089  0e20 424343             	!tx "BCC"			;36
  2090  0e23 545941             	!tx "TYA"			;37
  2091  0e26 545853             	!tx "TXS"			;38
  2092  0e29 545859             	!tx "TXY"			;39
  2093  0e2c 4c4441             	!tx "LDA"			;3a
  2094  0e2f 4c4458             	!tx "LDX"			;3b
  2095  0e32 4c4459             	!tx "LDY"			;3c
  2096  0e35 544159             	!tx "TAY"			;3d
  2097  0e38 544158             	!tx "TAX"			;3e
  2098  0e3b 504c42             	!tx "PLB"			;3f
  2099  0e3e 424353             	!tx "BCS"			;40
  2100  0e41 434c56             	!tx "CLV"			;41
  2101  0e44 545358             	!tx "TSX"			;42
  2102  0e47 545958             	!tx "TYX"			;43
  2103  0e4a 434d50             	!tx "CMP"			;44
  2104  0e4d 534243             	!tx "SBC"			;45
  2105  0e50 435059             	!tx "CPY"			;46
  2106  0e53 524550             	!tx "REP"			;47
  2107  0e56 444543             	!tx "DEC"			;48
  2108  0e59 494e59             	!tx "INY"			;49
  2109  0e5c 444558             	!tx "DEX"			;4a
  2110  0e5f 574149             	!tx "WAI"			;4b
  2111  0e62 424e45             	!tx "BNE"			;4c
  2112  0e65 504549             	!tx "PEI"			;4d
  2113  0e68 434c44             	!tx "CLD"			;4e
  2114  0e6b 504858             	!tx "PHX"			;4f
  2115  0e6e 535450             	!tx "STP"			;50
  2116  0e71 435058             	!tx "CPX"			;51
  2117  0e74 534550             	!tx "SEP"			;52
  2118  0e77 494e43             	!tx "INC"			;53
  2119  0e7a 494e58             	!tx "INX"			;54
  2120  0e7d 4e4f50             	!tx "NOP"			;55
  2121  0e80 584241             	!tx "XBA"			;56
  2122  0e83 424551             	!tx "BEQ"			;57
  2123  0e86 504541             	!tx "PEA"			;58
  2124  0e89 534544             	!tx "SED"			;59
  2125  0e8c 504c58             	!tx "PLX"			;5a
  2126  0e8f 584345             	!tx "XCE"			;5b
  2127  0e92 4d5650             	!tx "MVP"			;5c
  2128  0e95 4d564e             	!tx "MVN"			;5d
  2129                          mnemsend
  2130                          
  2131                          amod15
  2132  0e98 a95b               	lda #'['
  2133  0e9a 20d70e             	jsr prch
  2134  0e9d a924               	lda #'$'
  2135  0e9f 20d70e             	jsr prch
  2136  0ea2 a00200             	ldy #$0002
  2137  0ea5 b73a               	lda [mondump],y
  2138  0ea7 202306             	jsr prhex
  2139  0eaa 88                 	dey
  2140  0eab b73a               	lda [mondump],y
  2141  0ead 202306             	jsr prhex
  2142  0eb0 a95d               	lda #']'
  2143  0eb2 4cd70e             	jmp prch
  2144                          amod16
  2145  0eb5 a924               	lda #'$'
  2146  0eb7 20d70e             	jsr prch
  2147  0eba a00200             	ldy #$0002			;the source bank is the second operand byte
  2148  0ebd b73a               	lda [mondump],y
  2149  0ebf 202306             	jsr prhex
  2150  0ec2 a92c               	lda #','
  2151  0ec4 20d70e             	jsr prch
  2152  0ec7 a924               	lda #'$'
  2153  0ec9 20d70e             	jsr prch
  2154  0ecc 88                 	dey
  2155  0ecd b73a               	lda [mondump],y
  2156  0ecf 4c2306             	jmp prhex
  2157                          
  2158                          	!zone prch
  2159                          preq					;print the letter in A, then '='
  2160  0ed2 20d70e             	jsr prch
  2161  0ed5 a93d               	lda #'='
  2162                          prch					;print the character in A
  2163  0ed7 8f12fc1b           	sta IO_CON_CHAROUT
  2164  0edb 8f13fc1b           	sta IO_CON_REGISTER
  2165  0edf 60                 	rts
  2166                          
  2167                          	!zone gethex24
  2168                          skipsp					;step over spaces in the line
  2169  0ee0 a737               	lda [parseptr]
  2170  0ee2 c920               	cmp #' '
  2171  0ee4 d005               	bne .x
  2172  0ee6 202900             	jsr parse_getchar
  2173  0ee9 80f5               	bra skipsp
  2174                          .x
  2175  0eeb 60                 	rts
  2176                          
  2177                          expect					;is the character in A next (after spaces)? carry set and taken if so
  2178  0eec 48                 	pha
  2179  0eed 20e00e             	jsr skipsp
  2180  0ef0 68                 	pla
  2181  0ef1 c737               	cmp [parseptr]
  2182  0ef3 d005               	bne .no
  2183  0ef5 202900             	jsr parse_getchar
  2184  0ef8 38                 	sec
  2185  0ef9 60                 	rts
  2186                          .no
  2187  0efa 18                 	clc
  2188  0efb 60                 	rts
  2189                          
  2190                          need					;like expect, but if it isn't there, asmline fails
  2191  0efc 20ec0e             	jsr expect
  2192  0eff 9007               	bcc fail
  2193  0f01 60                 	rts
  2194                          needhex					;like gethex24, but if there's no number, asmline fails
  2195  0f02 200c0f             	jsr gethex24
  2196  0f05 9001               	bcc fail
  2197  0f07 60                 	rts
  2198                          fail					;return from asmline (via the caller's caller) with carry clear
  2199  0f08 68                 	pla
  2200  0f09 68                 	pla
  2201  0f0a 18                 	clc
  2202  0f0b 60                 	rts
  2203                          
  2204                          gethex24				;a hex number, optionally after a '$', up to 6 digits, into asmval
  2205  0f0c 6410               	stz asmval			;with its digit count in asmdig. carry set if there was one
  2206  0f0e 6411               	stz asmval+1
  2207  0f10 6412               	stz asmval+2
  2208  0f12 6413               	stz asmdig
  2209  0f14 20e00e             	jsr skipsp
  2210  0f17 a737               	lda [parseptr]
  2211  0f19 c924               	cmp #'$'
  2212  0f1b d003               	bne .l
  2213  0f1d 202900             	jsr parse_getchar
  2214                          .l
  2215  0f20 a513               	lda asmdig
  2216  0f22 c906               	cmp #$06
  2217  0f24 f02f               	beq .done
  2218  0f26 a737               	lda [parseptr]
  2219  0f28 c930               	cmp #'0'
  2220  0f2a 9029               	bcc .done
  2221  0f2c c93a               	cmp #'9'+1
  2222  0f2e 900c               	bcc .dig
  2223  0f30 c941               	cmp #'A'
  2224  0f32 9021               	bcc .done
  2225  0f34 c947               	cmp #'F'+1
  2226  0f36 b01d               	bcs .done
  2227  0f38 e936               	sbc #'A'-10-1			;(carry is clear)
  2228  0f3a 8002               	bra .add
  2229                          .dig
  2230  0f3c e92f               	sbc #'0'-1			;(carry is clear)
  2231                          .add
  2232  0f3e a20400             	ldx #$0004
  2233                          .sh
  2234  0f41 0610               	asl asmval
  2235  0f43 2611               	rol asmval+1
  2236  0f45 2612               	rol asmval+2
  2237  0f47 ca                 	dex
  2238  0f48 d0f7               	bne .sh
  2239  0f4a 0510               	ora asmval
  2240  0f4c 8510               	sta asmval
  2241  0f4e e613               	inc asmdig
  2242  0f50 202900             	jsr parse_getchar
  2243  0f53 80cb               	bra .l
  2244                          .done
  2245  0f55 a513               	lda asmdig
  2246  0f57 c901               	cmp #$01			;carry set if we got a digit
  2247  0f59 60                 	rts
  2248                          
  2249                          setaddr					;mondump = asmval; the bank too if it has more than 4 digits
  2250  0f5a a610               	ldx asmval
  2251  0f5c 863a               	stx mondump
  2252  0f5e a513               	lda asmdig
  2253  0f60 c905               	cmp #$05
  2254  0f62 9004               	bcc .sx
  2255  0f64 a512               	lda asmval+2
  2256  0f66 853c               	sta mondump_h
  2257                          .sx
  2258  0f68 60                 	rts
  2259                          
  2260                          	!zone gocmd
  2261                          gocmd					;G addr: JSL to addr (in the B bank unless it has 6 digits)
  2262  0f69 200c0f             	jsr gethex24
  2263  0f6c b003               	bcs .g1
  2264  0f6e 4cb403             	jmp monerror
  2265                          .g1
  2266  0f71 a513               	lda asmdig
  2267  0f73 c905               	cmp #$05
  2268  0f75 b004               	bcs .g2
  2269  0f77 a53c               	lda mondump_h
  2270  0f79 8512               	sta asmval+2
  2271                          .g2
  2272  0f7b a512               	lda asmval+2			;the program starts with its own bank as the data bank,
  2273  0f7d 48                 	pha					;native mode, 8 bit A, 16 bit X/Y, direct page 0
  2274  0f7e ab                 	plb
  2275  0f7f 22d90f1c           	jsl $1c0000 + .tramp
  2276  0f83 08                 	php					;back from the program (by RTL)
  2277  0f84 18                 	clc
  2278  0f85 fb                 	xce
  2279  0f86 c230               	rep #$30
  2280                          	!al
  2281                          	!rl
  2282  0f88 48                 	pha
  2283  0f89 f40000             	pea $0000
  2284  0f8c 2b                 	pld
  2285  0f8d 68                 	pla
  2286  0f8e 8508               	sta gosave_a
  2287  0f90 860a               	stx gosave_x
  2288  0f92 840c               	sty gosave_y
  2289  0f94 e220               	sep #$20
  2290                          	!as
  2291  0f96 68                 	pla
  2292  0f97 850e               	sta gosave_p
  2293  0f99 4b                 	phk
  2294  0f9a ab                 	plb
  2295  0f9b a941               	lda #'A'
  2296  0f9d 20d20e             	jsr preq
  2297  0fa0 a608               	ldx gosave_a
  2298  0fa2 201906             	jsr prhex16
  2299  0fa5 a920               	lda #' '
  2300  0fa7 20d70e             	jsr prch
  2301  0faa a958               	lda #'X'
  2302  0fac 20d20e             	jsr preq
  2303  0faf a60a               	ldx gosave_x
  2304  0fb1 201906             	jsr prhex16
  2305  0fb4 a920               	lda #' '
  2306  0fb6 20d70e             	jsr prch
  2307  0fb9 a959               	lda #'Y'
  2308  0fbb 20d20e             	jsr preq
  2309  0fbe a60c               	ldx gosave_y
  2310  0fc0 201906             	jsr prhex16
  2311  0fc3 a920               	lda #' '
  2312  0fc5 20d70e             	jsr prch
  2313  0fc8 a950               	lda #'P'
  2314  0fca 20d20e             	jsr preq
  2315  0fcd a50e               	lda gosave_p
  2316  0fcf 202306             	jsr prhex
  2317  0fd2 8f17fc1b           	sta IO_CON_CR
  2318  0fd6 4c2004             	jmp moncmd
  2319                          .tramp
  2320  0fd9 dc                 	!byte $dc			;jml [asmval]
  2321  0fda 1000               	!word asmval
  2322                          
  2323                          	!zone widthcmd
  2324                          widthcmd				;W shows the A and X/Y widths the disassembler and assembler use,
  2325  0fdc 20e00e             	jsr skipsp			;WA 0/1 and WX 0/1 set them (0 = 8 bit, 1 = 16 bit)
  2326  0fdf 202900             	jsr parse_getchar
  2327  0fe2 c90d               	cmp #$0d
  2328  0fe4 f02d               	beq .show
  2329  0fe6 a22d00             	ldx #alarge
  2330  0fe9 c941               	cmp #'A'
  2331  0feb f00a               	beq .val
  2332  0fed a22e00             	ldx #xlarge
  2333  0ff0 c958               	cmp #'X'
  2334  0ff2 f003               	beq .val
  2335                          .err
  2336  0ff4 4cb403             	jmp monerror
  2337                          .val
  2338  0ff7 da                 	phx
  2339  0ff8 200c0f             	jsr gethex24
  2340  0ffb fa                 	plx
  2341  0ffc 90f6               	bcc .err
  2342  0ffe 20e00e             	jsr skipsp
  2343  1001 a737               	lda [parseptr]
  2344  1003 c90d               	cmp #$0d
  2345  1005 d0ed               	bne .err
  2346  1007 a510               	lda asmval
  2347  1009 f006               	beq .set			;0: 8 bit
  2348  100b c901               	cmp #$01
  2349  100d d0e5               	bne .err
  2350  100f a980               	lda #$80			;1: 16 bit
  2351                          .set
  2352  1011 9500               	sta $00,x
  2353                          .show
  2354  1013 a941               	lda #'A'
  2355  1015 20d20e             	jsr preq
  2356  1018 a52d               	lda alarge
  2357  101a 203310             	jsr .bits
  2358  101d a920               	lda #' '
  2359  101f 20d70e             	jsr prch
  2360  1022 a958               	lda #'X'
  2361  1024 20d20e             	jsr preq
  2362  1027 a52e               	lda xlarge
  2363  1029 203310             	jsr .bits
  2364  102c 8f17fc1b           	sta IO_CON_CR
  2365  1030 4c2004             	jmp moncmd
  2366                          .bits					;"8" or "16" for the flag in A
  2367  1033 3005               	bmi .b16
  2368  1035 a938               	lda #'8'
  2369  1037 4cd70e             	jmp prch
  2370                          .b16
  2371  103a a931               	lda #'1'
  2372  103c 20d70e             	jsr prch
  2373  103f a936               	lda #'6'
  2374  1041 4cd70e             	jmp prch
  2375                          
  2376                          	!zone asmcmd
  2377                          asmcmd					;! [addr]: assemble a line at a time, an empty line ends
  2378  1044 200c0f             	jsr gethex24
  2379  1047 9003               	bcc .line
  2380  1049 205a0f             	jsr setaddr
  2381                          .line
  2382  104c 20c800             	jsr prdumpaddr
  2383  104f 221b131c           	jsl l_getline
  2384  1053 22f9121c           	jsl l_ucline
  2385  1057 201f00             	jsr parse_setup
  2386  105a 20e00e             	jsr skipsp
  2387  105d a737               	lda [parseptr]
  2388  105f c90d               	cmp #$0d
  2389  1061 d003               	bne .notempty
  2390  1063 4c2004             	jmp moncmd
  2391                          .notempty
  2392  1066 a637               	ldx parseptr			;"addr:" moves to addr
  2393  1068 8622               	stx asmsave
  2394  106a 200c0f             	jsr gethex24
  2395  106d 9015               	bcc .mnem
  2396  106f a93a               	lda #':'
  2397  1071 20ec0e             	jsr expect
  2398  1074 900e               	bcc .mnem
  2399  1076 205a0f             	jsr setaddr
  2400  1079 20e00e             	jsr skipsp
  2401  107c a737               	lda [parseptr]
  2402  107e c90d               	cmp #$0d
  2403  1080 f0ca               	beq .line
  2404  1082 8004               	bra .asm
  2405                          .mnem
  2406  1084 a622               	ldx asmsave
  2407  1086 8637               	stx parseptr
  2408                          .asm
  2409  1088 209c10             	jsr asmline
  2410  108b b0bf               	bcs .line
  2411  108d a2c403             	ldx #monsynerr
  2412  1090 863d               	stx dpla
  2413  1092 a91c               	lda #$1c
  2414  1094 853f               	sta dpla_h
  2415  1096 229d131c           	jsl l_prcdpla
  2416  109a 80b0               	bra .line
  2417                          
  2418                          asmline					;assemble the line at parseptr to mondump, list it, and move on.
  2419  109c a20000             	ldx #$0000			;carry clear if it can't be done
  2420                          .mc					;the mnemonic
  2421  109f a737               	lda [parseptr]
  2422  10a1 c941               	cmp #'A'
  2423  10a3 903e               	bcc .bad
  2424  10a5 c95b               	cmp #'Z'+1
  2425  10a7 b03a               	bcs .bad
  2426  10a9 951a               	sta asmch,x
  2427  10ab 202900             	jsr parse_getchar
  2428  10ae e8                 	inx
  2429  10af e00300             	cpx #$0003
  2430  10b2 d0eb               	bne .mc
  2431  10b4 a737               	lda [parseptr]
  2432  10b6 c920               	cmp #' '
  2433  10b8 f004               	beq .mok
  2434  10ba c90d               	cmp #$0d
  2435  10bc d025               	bne .bad
  2436                          .mok
  2437  10be a20000             	ldx #$0000
  2438  10c1 6414               	stz asmmnem
  2439                          .ml
  2440  10c3 bd7e0d             	lda mnems,x
  2441  10c6 c51a               	cmp asmch
  2442  10c8 d00e               	bne .mn
  2443  10ca bd7f0d             	lda mnems+1,x
  2444  10cd c51b               	cmp asmch+1
  2445  10cf d007               	bne .mn
  2446  10d1 bd800d             	lda mnems+2,x
  2447  10d4 c51c               	cmp asmch+2
  2448  10d6 f00d               	beq .operand
  2449                          .mn
  2450  10d8 e8                 	inx
  2451  10d9 e8                 	inx
  2452  10da e8                 	inx
  2453  10db e614               	inc asmmnem
  2454  10dd a514               	lda asmmnem
  2455  10df c95e               	cmp #(mnemsend - mnems) / 3
  2456  10e1 d0e0               	bne .ml
  2457                          .bad
  2458  10e3 18                 	clc
  2459  10e4 60                 	rts
  2460                          .operand				;the operand: work out its shape
  2461  10e5 6410               	stz asmval
  2462  10e7 6411               	stz asmval+1
  2463  10e9 6412               	stz asmval+2
  2464  10eb 6413               	stz asmdig
  2465  10ed 20e00e             	jsr skipsp
  2466  10f0 a737               	lda [parseptr]
  2467  10f2 c90d               	cmp #$0d
  2468  10f4 f027               	beq .s0				;none
  2469  10f6 c941               	cmp #'A'			;"A" on its own is the accumulator
  2470  10f8 d014               	bne .o2
  2471  10fa a637               	ldx parseptr
  2472  10fc 8622               	stx asmsave
  2473  10fe 202900             	jsr parse_getchar
  2474  1101 20e00e             	jsr skipsp
  2475  1104 a737               	lda [parseptr]
  2476  1106 c90d               	cmp #$0d
  2477  1108 f013               	beq .s0
  2478  110a a622               	ldx asmsave
  2479  110c 8637               	stx parseptr
  2480                          .o2
  2481  110e a923               	lda #'#'
  2482  1110 20ec0e             	jsr expect
  2483  1113 900d               	bcc .o3
  2484  1115 20020f             	jsr needhex
  2485  1118 a902               	lda #2				;#imm
  2486  111a 82b600             	brl .shape
  2487                          .s0
  2488  111d a900               	lda #0
  2489  111f 82b100             	brl .shape
  2490                          .o3
  2491  1122 a928               	lda #'('
  2492  1124 20ec0e             	jsr expect
  2493  1127 904c               	bcc .o4
  2494  1129 20020f             	jsr needhex
  2495  112c a92c               	lda #','
  2496  112e 20ec0e             	jsr expect
  2497  1131 902a               	bcc .o3b
  2498  1133 a958               	lda #'X'
  2499  1135 20ec0e             	jsr expect
  2500  1138 900a               	bcc .o3s
  2501  113a a929               	lda #')'
  2502  113c 20fc0e             	jsr need
  2503  113f a906               	lda #6				;(v,X)
  2504  1141 828f00             	brl .shape
  2505                          .o3s
  2506  1144 a953               	lda #'S'
  2507  1146 20fc0e             	jsr need
  2508  1149 a929               	lda #')'
  2509  114b 20fc0e             	jsr need
  2510  114e a92c               	lda #','
  2511  1150 20fc0e             	jsr need
  2512  1153 a959               	lda #'Y'
  2513  1155 20fc0e             	jsr need
  2514  1158 a90b               	lda #11				;(v,S),Y
  2515  115a 827600             	brl .shape
  2516                          .o3b
  2517  115d a929               	lda #')'
  2518  115f 20fc0e             	jsr need
  2519  1162 a92c               	lda #','
  2520  1164 20ec0e             	jsr expect
  2521  1167 a905               	lda #5				;(v)
  2522  1169 9068               	bcc .shape
  2523  116b a959               	lda #'Y'
  2524  116d 20fc0e             	jsr need
  2525  1170 a907               	lda #7				;(v),Y
  2526  1172 825e00             	brl .shape
  2527                          .o4
  2528  1175 a95b               	lda #'['
  2529  1177 20ec0e             	jsr expect
  2530  117a 901b               	bcc .o5
  2531  117c 20020f             	jsr needhex
  2532  117f a95d               	lda #']'
  2533  1181 20fc0e             	jsr need
  2534  1184 a92c               	lda #','
  2535  1186 20ec0e             	jsr expect
  2536  1189 a908               	lda #8				;[v]
  2537  118b 9046               	bcc .shape
  2538  118d a959               	lda #'Y'
  2539  118f 20fc0e             	jsr need
  2540  1192 a909               	lda #9				;[v],Y
  2541  1194 823c00             	brl .shape
  2542                          .o5
  2543  1197 20020f             	jsr needhex
  2544  119a a92c               	lda #','
  2545  119c 20ec0e             	jsr expect
  2546  119f a901               	lda #1				;v
  2547  11a1 9030               	bcc .shape
  2548  11a3 a958               	lda #'X'
  2549  11a5 20ec0e             	jsr expect
  2550  11a8 a903               	lda #3				;v,X
  2551  11aa b027               	bcs .shape
  2552  11ac a959               	lda #'Y'
  2553  11ae 20ec0e             	jsr expect
  2554  11b1 a904               	lda #4				;v,Y
  2555  11b3 b01e               	bcs .shape
  2556  11b5 a953               	lda #'S'
  2557  11b7 20ec0e             	jsr expect
  2558  11ba a90a               	lda #10				;v,S
  2559  11bc b015               	bcs .shape
  2560  11be a513               	lda asmdig			;v,v (MVN/MVP source bank, destination bank)
  2561  11c0 c903               	cmp #$03
  2562  11c2 b01a               	bcs .bad2
  2563  11c4 a510               	lda asmval
  2564  11c6 851d               	sta asmval2
  2565  11c8 20020f             	jsr needhex
  2566  11cb a513               	lda asmdig
  2567  11cd c903               	cmp #$03
  2568  11cf b00d               	bcs .bad2
  2569  11d1 a90c               	lda #12
  2570                          .shape
  2571  11d3 8515               	sta asmshape
  2572  11d5 20e00e             	jsr skipsp			;nothing else on the line
  2573  11d8 a737               	lda [parseptr]
  2574  11da c90d               	cmp #$0d
  2575  11dc f002               	beq .shok
  2576                          .bad2
  2577  11de 18                 	clc
  2578  11df 60                 	rts
  2579                          .shok
  2580  11e0 c230               	rep #$30			;try the shape's addressing modes, smallest first
  2581                          	!al
  2582  11e2 a515               	lda asmshape
  2583  11e4 29ff00             	and #$00ff
  2584  11e7 aa                 	tax
  2585  11e8 e220               	sep #$20
  2586                          	!as
  2587  11ea bdc812             	lda shapetab,x
  2588  11ed c220               	rep #$20
  2589                          	!al
  2590  11ef 29ff00             	and #$00ff
  2591  11f2 aa                 	tax
  2592  11f3 e220               	sep #$20
  2593                          	!as
  2594                          .cand
  2595  11f5 bdd512             	lda candlists,x
  2596  11f8 c9ff               	cmp #$ff
  2597  11fa d002               	bne .try
  2598  11fc 18                 	clc
  2599  11fd 60                 	rts
  2600                          .try
  2601  11fe 8517               	sta asmmode
  2602  1200 8618               	stx asmcand
  2603  1202 204912             	jsr findop
  2604  1205 9005               	bcc .next
  2605  1207 206912             	jsr fits
  2606  120a b005               	bcs .emit
  2607                          .next
  2608  120c a618               	ldx asmcand
  2609  120e e8                 	inx
  2610  120f 80e4               	bra .cand
  2611                          .emit
  2612  1211 a516               	lda asmop
  2613  1213 873a               	sta [mondump]
  2614  1215 a517               	lda asmmode
  2615  1217 c908               	cmp #$08
  2616  1219 f00e               	beq .rel
  2617  121b c911               	cmp #$11
  2618  121d f00a               	beq .rel
  2619  121f c916               	cmp #$16
  2620  1221 d00a               	bne .bytes
  2621  1223 a51d               	lda asmval2			;MVN/MVP: destination bank, then source bank
  2622  1225 8511               	sta asmval+1
  2623  1227 8004               	bra .bytes
  2624                          .rel
  2625  1229 a620               	ldx asmrel
  2626  122b 8610               	stx asmval
  2627                          .bytes
  2628  122d a51e               	lda asmlen
  2629  122f 3a                 	dec
  2630  1230 f012               	beq .listit
  2631  1232 851f               	sta asmcnt
  2632  1234 a20000             	ldx #$0000
  2633  1237 a00100             	ldy #$0001
  2634                          .eb
  2635  123a b510               	lda asmval,x
  2636  123c 973a               	sta [mondump],y
  2637  123e e8                 	inx
  2638  123f c8                 	iny
  2639  1240 c61f               	dec asmcnt
  2640  1242 d0f6               	bne .eb
  2641                          .listit
  2642  1244 209406             	jsr listone			;show it (this moves mondump past it)
  2643  1247 38                 	sec
  2644  1248 60                 	rts
  2645                          
  2646                          findop					;the opcode for asmmnem in asmmode: carry set and asmop if there is one
  2647  1249 a20000             	ldx #$0000
  2648                          .fl
  2649  124c bd7e0c             	lda mnemlist,x
  2650  124f c514               	cmp asmmnem
  2651  1251 d009               	bne .fn
  2652  1253 bd7e0b             	lda mnemlenmode,x
  2653  1256 291f               	and #$1f
  2654  1258 c517               	cmp asmmode
  2655  125a f008               	beq .fy
  2656                          .fn
  2657  125c e8                 	inx
  2658  125d e00001             	cpx #$0100
  2659  1260 d0ea               	bne .fl
  2660  1262 18                 	clc
  2661  1263 60                 	rts
  2662                          .fy
  2663  1264 8a                 	txa
  2664  1265 8516               	sta asmop
  2665  1267 38                 	sec
  2666  1268 60                 	rts
  2667                          
  2668                          fits					;does the operand fit asmop? carry set if so, and asmlen (and asmrel)
  2669  1269 c220               	rep #$20
  2670                          	!al
  2671  126b a516               	lda asmop
  2672  126d 29ff00             	and #$00ff
  2673  1270 aa                 	tax
  2674  1271 e220               	sep #$20
  2675                          	!as
  2676  1273 bd7e0b             	lda mnemlenmode,x
  2677  1276 4a                 	lsr
  2678  1277 4a                 	lsr
  2679  1278 4a                 	lsr
  2680  1279 4a                 	lsr
  2681  127a 4a                 	lsr
  2682  127b 852f               	sta scratch1
  2683  127d a516               	lda asmop
  2684  127f 201f0b             	jsr is816			;immediates follow the M and X flags
  2685  1282 a52f               	lda scratch1
  2686  1284 851e               	sta asmlen
  2687  1286 a517               	lda asmmode
  2688  1288 c916               	cmp #$16
  2689  128a f029               	beq .ok				;(MVN/MVP: checked already)
  2690  128c c908               	cmp #$08
  2691  128e f010               	beq .rel8
  2692  1290 c911               	cmp #$11
  2693  1292 f025               	beq .rel16
  2694  1294 a513               	lda asmdig			;bytes the number needs
  2695  1296 1a                 	inc
  2696  1297 4a                 	lsr
  2697  1298 851f               	sta asmcnt
  2698  129a a51e               	lda asmlen
  2699  129c 3a                 	dec
  2700  129d c51f               	cmp asmcnt			;carry set if there's room
  2701  129f 60                 	rts
  2702                          .rel8
  2703  12a0 c220               	rep #$20
  2704                          	!al
  2705  12a2 a510               	lda asmval			;the offset from the next instruction (in this bank)
  2706  12a4 18                 	clc
  2707  12a5 e53a               	sbc mondump			;(minus one more)
  2708  12a7 3a                 	dec
  2709  12a8 8520               	sta asmrel
  2710  12aa 18                 	clc
  2711  12ab 698000             	adc #$0080
  2712  12ae c90001             	cmp #$0100			;in -128..127?
  2713  12b1 e220               	sep #$20
  2714                          	!as
  2715  12b3 b002               	bcs .no
  2716                          .ok
  2717  12b5 38                 	sec
  2718  12b6 60                 	rts
  2719                          .no
  2720  12b7 18                 	clc
  2721  12b8 60                 	rts
  2722                          .rel16
  2723  12b9 c220               	rep #$20
  2724                          	!al
  2725  12bb a510               	lda asmval
  2726  12bd 18                 	clc
  2727  12be e53a               	sbc mondump
  2728  12c0 3a                 	dec
  2729  12c1 3a                 	dec
  2730  12c2 8520               	sta asmrel
  2731  12c4 e220               	sep #$20
  2732                          	!as
  2733  12c6 38                 	sec
  2734  12c7 60                 	rts
  2735                          
  2736                          shapetab				;where each operand shape's addressing modes start in candlists
  2737  12c8 0002080a           	!byte .c0 - candlists, .c1 - candlists, .c2 - candlists, .c3 - candlists
  2738  12cc 0e111417           	!byte .c4 - candlists, .c5 - candlists, .c6 - candlists, .c7 - candlists
  2739  12d0 191c1e20           	!byte .c8 - candlists, .c9 - candlists, .c10 - candlists, .c11 - candlists
  2740  12d4 22                 	!byte .c12 - candlists
  2741                          candlists
  2742  12d5 04ff               .c0	!byte $04, $ff			;none: implied
  2743  12d7 0811000607ff       .c1	!byte $08, $11, $00, $06, $07, $ff	;v: rel8, rel16, $xx, $yyxx, $zzyyxx
  2744  12dd 05ff               .c2	!byte $05, $ff			;#v
  2745  12df 0c0e10ff           .c3	!byte $0c, $0e, $10, $ff	;v,X
  2746  12e3 140fff             .c4	!byte $14, $0f, $ff		;v,Y
  2747  12e6 0a12ff             .c5	!byte $0a, $12, $ff		;(v)
  2748  12e9 0113ff             .c6	!byte $01, $13, $ff		;(v,X)
  2749  12ec 09ff               .c7	!byte $09, $ff			;(v),Y
  2750  12ee 0315ff             .c8	!byte $03, $15, $ff		;[v]
  2751  12f1 0dff               .c9	!byte $0d, $ff			;[v],Y
  2752  12f3 02ff               .c10	!byte $02, $ff			;v,S
  2753  12f5 0bff               .c11	!byte $0b, $ff			;(v,S),Y
  2754  12f7 16ff               .c12	!byte $16, $ff			;v,v
  2755                          	
  2756                          	!zone ucline
  2757                          ucline					;convert inbuff at $170400 to upper case
  2758  12f9 08                 	php
  2759  12fa c210               	rep #$10
  2760  12fc e220               	sep #$20
  2761                          	!as
  2762                          	!rl
  2763  12fe a20000             	ldx #$0000
  2764                          .local2
  2765  1301 bf000417           	lda inbuff,x
  2766  1305 f012               	beq .local4			;hit the zero, so bail
  2767  1307 c961               	cmp #'a'
  2768  1309 900b               	bcc .local3			;less then lowercase a, so ignore
  2769  130b c97b               	cmp #'z' + 1		;less than next character after lowercase z?
  2770  130d b007               	bcs .local3			;greater than or equal, so ignore
  2771  130f 38                 	sec
  2772  1310 e920               	sbc #('z' - 'Z')	;make upper case
  2773  1312 9f000417           	sta inbuff,x
  2774                          .local3
  2775  1316 e8                 	inx
  2776  1317 80e8               	bra .local2
  2777                          .local4
  2778  1319 28                 	plp
  2779  131a 6b                 	rtl
  2780                          	
  2781                          	!zone getline
  2782                          getline
  2783  131b 08                 	php
  2784  131c c210               	rep #$10
  2785  131e e220               	sep #$20
  2786                          	!as
  2787                          	!rl
  2788  1320 a20000             	ldx #$0000
  2789                          .local2
  2790  1323 af00fc1b           	lda IO_KEYQ_SIZE
  2791  1327 f0fa               	beq .local2
  2792  1329 af01fc1b           	lda IO_KEYQ_WAITING
  2793  132d 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  2794  1331 c90d               	cmp #$0d			;carriage return yet?
  2795  1333 f01c               	beq .local3
  2796  1335 c908               	cmp #$08			;backspace/back arrow?
  2797  1337 f029               	beq .local4
  2798  1339 c920               	cmp #$20 			;generally any control character besides what we're specifically looking for?
  2799  133b 90e6               	bcc .local2		 		;yes, so ignore it
  2800  133d 9f000417           	sta inbuff,x 		;any other character, so register it and store it
  2801  1341 8f12fc1b           	sta IO_CON_CHAROUT
  2802  1345 8f13fc1b           	sta IO_CON_REGISTER
  2803  1349 e8                 	inx
  2804  134a a90d               	lda #$0d			;tee up a CR just in case we have to fall thru below
  2805  134c e0fe03             	cpx #$3fe			;overrun end of buffer yet?
  2806  134f d0d2               	bne .local2			;no, so get another char.. otherwise fall thru
  2807                          .local3
  2808  1351 9f000417           	sta inbuff,x		;store CR
  2809  1355 8f17fc1b           	sta IO_CON_CR
  2810  1359 e8                 	inx
  2811  135a a900               	lda #$00			;store zero to end it all
  2812  135c 9f000417           	sta inbuff,x
  2813  1360 28                 	plp
  2814  1361 6b                 	rtl
  2815                          .local4
  2816  1362 e00000             	cpx #$0000
  2817  1365 f0bc               	beq .local2			;no data in buffer yet, so nothing to backspace over
  2818  1367 a908               	lda #$08
  2819  1369 8f12fc1b           	sta IO_CON_CHAROUT
  2820  136d 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char, which backs up the cursor
  2821  1371 a920               	lda #$20
  2822  1373 8f12fc1b           	sta IO_CON_CHAROUT
  2823  1377 8f13fc1b           	sta IO_CON_REGISTER	;blot out the character with a space
  2824  137b a908               	lda #$08
  2825  137d 8f12fc1b           	sta IO_CON_CHAROUT
  2826  1381 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char again since we advanced the cursor
  2827  1385 ca                 	dex
  2828  1386 809b               	bra .local2
  2829                          	
  2830                          prinbuff				;feed location of input buffer into dpla and then print
  2831  1388 08                 	php
  2832  1389 c210               	rep #$10
  2833  138b e220               	sep #$20
  2834                          	!as
  2835                          	!rl
  2836  138d a917               	lda #$17
  2837  138f 853f               	sta dpla_h
  2838  1391 a904               	lda #$04
  2839  1393 853e               	sta dpla_m
  2840  1395 643d               	stz dpla
  2841  1397 229d131c           	jsl l_prcdpla
  2842  139b 28                 	plp
  2843  139c 6b                 	rtl
  2844                          	
  2845                          	!zone prcdpla
  2846                          prcdpla					; print C string pointed to by dp locations $3d-$3f
  2847  139d 08                 	php					; modified for color coding (0x01/color byte to change colors)
  2848  139e c210               	rep #$10			;  0x02 = return to default color
  2849  13a0 e220               	sep #$20
  2850                          	!as
  2851                          	!rl
  2852  13a2 af11fc1b           	lda IO_CON_COLOR
  2853  13a6 852f               	sta scratch1
  2854  13a8 a00000             	ldy #$0000
  2855                          .local2
  2856  13ab b73d               	lda [dpla],y
  2857  13ad f013               	beq .local3
  2858  13af c901               	cmp #$01
  2859  13b1 f017               	beq .local4
  2860  13b3 c902               	cmp #$02
  2861  13b5 f01d               	beq .local5
  2862  13b7 8f12fc1b           	sta IO_CON_CHAROUT
  2863  13bb 8f13fc1b           	sta IO_CON_REGISTER
  2864  13bf c8                 	iny
  2865  13c0 80e9               	bra .local2
  2866                          .local3
  2867  13c2 a52f               	lda scratch1
  2868  13c4 8f11fc1b           	sta IO_CON_COLOR
  2869  13c8 28                 	plp
  2870  13c9 6b                 	rtl
  2871                          .local4
  2872  13ca c8                 	iny
  2873  13cb b73d               	lda [dpla],y
  2874  13cd 8f11fc1b           	sta IO_CON_COLOR
  2875  13d1 c8                 	iny
  2876  13d2 80d7               	bra .local2
  2877                          .local5
  2878  13d4 a52f               	lda scratch1
  2879  13d6 8f11fc1b           	sta IO_CON_COLOR
  2880  13da c8                 	iny
  2881  13db 80ce               	bra .local2
  2882                          	
  2883                          	!zone prcoldpla
  2884                          prcoldpla				;print colored C string (color byte/character byte pairs) pointed to by dpla
  2885  13dd 08                 	php
  2886  13de c210               	rep #$10
  2887  13e0 e220               	sep #$20
  2888                          	!as
  2889                          	!rl
  2890  13e2 af11fc1b           	lda IO_CON_COLOR
  2891  13e6 852f               	sta scratch1
  2892  13e8 a00000             	ldy #$0000
  2893                          .local2
  2894  13eb b73d               	lda [dpla],y
  2895  13ed f012               	beq .local3
  2896  13ef 8f11fc1b           	sta IO_CON_COLOR
  2897  13f3 c8                 	iny
  2898  13f4 b73d               	lda [dpla],y
  2899  13f6 8f12fc1b           	sta IO_CON_CHAROUT
  2900  13fa 8f13fc1b           	sta IO_CON_REGISTER
  2901  13fe c8                 	iny
  2902  13ff 80ea               	bra .local2
  2903                          .local3
  2904  1401 a52f               	lda scratch1
  2905  1403 8f11fc1b           	sta IO_CON_COLOR
  2906  1407 28                 	plp
  2907  1408 6b                 	rtl
  2908                          
  2909                          initbanner
  2910  1409 0b49014d094c0120   	!byte 0x0b, 'I', 0x01, 'M', 0x09, 'L', 0x01, ' '
  2911  1411 0336033503380331...	!byte 0x03, '6', 0x03, '5', 0x03, '8', 0x03, '1', 0x03, '6', 0x03, ' '
  2912  141d 0c310c430c20       	!byte 0x0c, '1', 0x0c, 'C', 0x0c, ' '
  2913  1423 064606690672066d...	!byte 0x06, 'F', 0x06, 'i', 0x06, 'r', 0x06, 'm', 0x06, 'w', 0x06, 'a', 0x06, 'r', 0x06, 'e', 0x06, ' '
  2914  1435 0d760d300d30       	!byte 0x0d, 'v', 0x0d, '0', 0x0d, '0'
  2915  143b 010d               	!byte 0x01, 0x0d
  2916  143d 00                 	!byte 0x00
  2917                          
  2918                          initstring
  2919  143e 0101               	!byte 0x01, 0x01
  2920  1440 53797374656d204d...	!tx "System Monitor"
  2921  144e 0d                 	!byte 0x0d
  2922  144f 0d                 	!byte 0x0d
  2923  1450 00                 	!byte 0
  2924                          
  2925                          helpmsg
  2926  1451 010e               	!byte 0x01, 0x0e
  2927  1453 494d4c2036353831...	!tx "IML 65816 Monitor Commands"
  2928  146d 02                 	!byte 0x02
  2929  146e 0d                 	!byte $0d
  2930  146f 41203c616464723e...	!tx "A <addr>  Dump ASCII"
  2931  1483 0d                 	!byte $0d
  2932  1484 42203c62616e6b3e...	!tx "B <bank>  Change bank"
  2933  1499 0d                 	!byte $0d
  2934  149a 43203c636f6c6f72...	!tx "C <color> Change terminal colors"
  2935  14ba 0d                 	!byte $0d
  2936  14bb 44203c616464723e...	!tx "D <addr>  Dump hex"
  2937  14cd 0d                 	!byte $0d
  2938  14ce 45203c616464723e...	!tx "E <addr> <byte> <byte>...  Enter bytes"
  2939  14f4 0d                 	!byte $0d
  2940  14f5 463f202020202020...	!tx "F?        Floating Point Support Help"
  2941  151a 0d                 	!byte $0d
  2942  151b 47203c616464723e...	!tx "G <addr>  Run code (JSL; RTL returns)"
  2943  1540 0d                 	!byte $0d
  2944  1541 4c203c616464723e...	!tx "L <addr>  Disassemble 65816 Inst."
  2945  1562 0d                 	!byte $0d
  2946  1563 4d203c6d6f64653e...	!tx "M <mode>  Change video mode, 8/9"
  2947  1583 0d                 	!byte $0d
  2948  1584 5120202020202020...	!tx "Q         Halt the processor"
  2949  15a0 0d                 	!byte $0d
  2950  15a1 575b417c5820307c...	!tx "W[A|X 0|1] A, X/Y width: 0=8 1=16 bit"
  2951  15c6 0d                 	!byte $0d
  2952  15c7 21203c616464723e...	!tx "! <addr>  Assemble (empty line ends)"
  2953  15eb 0d                 	!byte $0d
  2954  15ec 3f20202020202020...	!tx "?         This menu"
  2955  15ff 0d                 	!byte $0d
  2956  1600 3c656e7465723e20...	!tx "<enter>   Repeat last dump command"
  2957  1622 0d                 	!byte $0d
  2958  1623 546f207370656369...	!tx "To specify range, use <addr1.addr2>"
  2959  1646 0d00               	!byte $0d, 00
  2960                          
  2961                          fphelpmsg
  2962  1648 010e               	!byte 0x01, 0x0e
  2963  164a 494d4c20466c6f61...	!tx "IML Floating Point Support"
  2964  1664 02                 	!byte 0x02
  2965  1665 0d                 	!byte $0d
  2966  1666 466f726d61743a20...	!tx "Format: F<cmd><sz><reg>"
  2967  167d 0d                 	!byte $0d
  2968  167e 53697a65733a2046...	!tx "Sizes: F=float D=double E=extended"
  2969  16a0 0d                 	!byte $0d
  2970  16a1 5265676973746572...	!tx "Registers: A=FACC B=FARG"
  2971  16b9 0d                 	!byte $0d
  2972  16ba 46443c737a3e2020...	!tx "FD<sz>    Display FACC/FARG"
  2973  16d5 0d                 	!byte $0d
  2974  16d6 46433c737a3e3c72...	!tx "FC<sz><reg> <constID> Load Constant"
  2975  16f9 0d                 	!byte $0d
  2976  16fa 46493c737a3e3c72...	!tx "FI<sz><reg> Load Integer from FPINT"
  2977  171d 0d                 	!byte $0d
  2978  171e 46563c737a3e3c72...	!tx "FV<sz><reg> Save int(reg) to FPINT"
  2979  1740 0d                 	!byte $0d
  2980  1741 463c6f703e3c737a...	!tx "F<op><sz><reg> Bin Op, result in <reg>"
  2981  1767 0d                 	!byte $0d
  2982  1768 42696e617279204f...	!tx "Binary Ops: *, /, +, -"
  2983  177e 0d                 	!tx $0d
  2984  177f 464e3c737a3e3c72...	!tx "FN<sz><reg> Natural Log of <reg>"
  2985  179f 0d                 	!tx $0d
  2986  17a0 46453c737a3e3c72...	!tx "FE<sz><reg> Exponential of <reg>"
  2987  17c0 0d                 	!tx $0d
  2988  17c1 00                 	!byte $00
  2989                          	
  2990  17c2 0000000000000000...!align $ffff, $ffff,$00	;fill up to top of memory
  2991                          
