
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
    94  0003 4cb110             	jmp+2 monreenter		;$1C0003: back to the monitor (JML here from BASIC, any mode)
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
   106  0016 201211             	jsr mliinstall
   107  0019 20f811             	jsr sysinstall			;the system ROM: interrupts and the mouse (docs/mouse.md)
   108  001c a24d17             	ldx #initbanner
   109  001f 863d               	stx dpla
   110  0021 a91c               	lda #$1c
   111  0023 853f               	sta dpla_h
   112  0025 2221171c           	jsl l_prcoldpla
   113  0029 a28217             	ldx #initstring
   114  002c 863d               	stx dpla
   115  002e 22e1161c           	jsl l_prcdpla
   116  0032 4c1f04             	jmp+2 monstart
   117                          
   118                          parse_setup
   119  0035 a20004             	ldx #$0400
   120  0038 8637               	stx parseptr
   121  003a a917               	lda #$17
   122  003c 8539               	sta parseptr_h
   123  003e 60                 	rts
   124                          	
   125                          	!zone parse_getchar
   126                          parse_getchar			;get char from inbuff, assumes 8 bit A, 16 bit X
   127  003f a737               	lda [parseptr]
   128  0041 48                 	pha
   129  0042 e637               	inc parseptr
   130  0044 d006               	bne .local2
   131  0046 e638               	inc parseptr_m
   132  0048 d002               	bne .local2
   133  004a e639               	inc parseptr_h
   134                          .local2
   135  004c 68                 	pla
   136  004d 60                 	rts
   137                          	
   138                          	!zone parse_addr
   139                          parse_addr				;see if user specified an address on line.
   140  004e a900               	lda #$00
   141  0050 48                 	pha
   142  0051 48                 	pha					;make space for working value on the stack
   143  0052 8535               	sta monrange		;clear range flag
   144                          .throwaway
   145  0054 203f00             	jsr+2 parse_getchar
   146  0057 c920               	cmp #' '
   147  0059 f0f9               	beq .throwaway		;throw away leading spaces
   148  005b 20b700             	jsr+2 parse_getnib2	;get first nibble. call 2nd entry point since we already have character
   149  005e 9051               	bcc .no				;didn't even get one hex character, so return false
   150  0060 8301               	sta 1,s				;save it on the stack for now
   151  0062 20b400             	jsr+2 parse_getnib	;get second nibble
   152  0065 9047               	bcc .yes			;if not hex then bail
   153  0067 48                 	pha
   154  0068 a302               	lda 2,s
   155  006a 0a                 	asl
   156  006b 0a                 	asl
   157  006c 0a                 	asl
   158  006d 0a                 	asl
   159  006e 0301               	ora 1,s
   160  0070 8302               	sta 2,s
   161  0072 68                 	pla					;add to stack
   162  0073 20b400             	jsr+2 parse_getnib	;get possible third nibble
   163  0076 9036               	bcc .yes
   164  0078 c230               	rep #$30			;we're dealing with a 16 bit value now
   165                          	!al
   166  007a 290f00             	and #$000f
   167  007d 48                 	pha
   168  007e a303               	lda 3,s
   169  0080 0a                 	asl
   170  0081 0a                 	asl
   171  0082 0a                 	asl
   172  0083 0a                 	asl
   173  0084 0301               	ora 1,s
   174  0086 8303               	sta 3,s
   175  0088 68                 	pla
   176  0089 e220               	sep #$20
   177                          	!as
   178  008b 20b400             	jsr+2 parse_getnib
   179  008e 901e               	bcc .yes
   180  0090 c230               	rep #$30
   181                          	!al
   182  0092 290f00             	and #$000f
   183  0095 48                 	pha
   184  0096 a303               	lda 3,s
   185  0098 0a                 	asl
   186  0099 0a                 	asl
   187  009a 0a                 	asl
   188  009b 0a                 	asl
   189  009c 0301               	ora 1,s
   190  009e 8303               	sta 3,s
   191  00a0 68                 	pla
   192  00a1 e220               	sep #$20			;fall thru to yes on 4th nibble
   193                          	!as
   194  00a3 203f00             	jsr parse_getchar	;check to see if next char is a . so we can specify ranges
   195  00a6 c92e               	cmp #'.'
   196  00a8 d004               	bne .yes
   197  00aa a980               	lda #$80
   198  00ac 8535               	sta monrange
   199                          .yes
   200  00ae 7a                 	ply					;get 16 bit work address off of stack
   201  00af 38                 	sec					;got address, return
   202  00b0 60                 	rts
   203                          .no
   204  00b1 7a                 	ply					;clear stack
   205  00b2 18                 	clc					;no address found, return
   206  00b3 60                 	rts
   207                          parse_getnib
   208  00b4 203f00             	jsr parse_getchar
   209                          parse_getnib2			;enter here after we've thrown away leading spaces
   210  00b7 c920               	cmp #' '
   211  00b9 f021               	beq .outrng			;space = end of value
   212  00bb c92e               	cmp #'.'
   213  00bd d006               	bne .notrange
   214  00bf a980               	lda #$80
   215  00c1 8535               	sta monrange		;this is the start of a range specification
   216  00c3 18                 	clc
   217  00c4 60                 	rts
   218                          .notrange
   219  00c5 c941               	cmp #$41
   220  00c7 900b               	bcc .outrnga
   221  00c9 c947               	cmp #$47
   222  00cb b007               	bcs .outrnga
   223  00cd 38                 	sec
   224  00ce e907               	sbc #$07			;in range of A-F
   225                          .success
   226  00d0 290f               	and #$0f
   227  00d2 38                 	sec
   228  00d3 60                 	rts
   229                          .outrnga				;test if 0-9
   230  00d4 c930               	cmp #$30
   231  00d6 9004               	bcc .outrng
   232  00d8 c93a               	cmp #$3a
   233  00da 90f4               	bcc .success		;less than 3a, but >= 30, else fall thru to outrng
   234                          .outrng
   235  00dc 18                 	clc
   236  00dd 60                 	rts
   237                          	
   238                          prdumpaddr
   239  00de a53c               	lda mondump_h			;print long address
   240  00e0 20ed06             	jsr+2 prhex
   241  00e3 a92f               	lda #'/'
   242  00e5 8f12fc1b           	sta IO_CON_CHAROUT
   243  00e9 8f13fc1b           	sta IO_CON_REGISTER
   244  00ed a63a               	ldx mondump
   245  00ef 20e306             	jsr+2 prhex16
   246  00f2 a92d               	lda #'-'
   247  00f4 8f12fc1b           	sta IO_CON_CHAROUT
   248  00f8 8f13fc1b           	sta IO_CON_REGISTER
   249  00fc a920               	lda #' '
   250  00fe 8f12fc1b           	sta IO_CON_CHAROUT
   251  0102 8f13fc1b           	sta IO_CON_REGISTER
   252  0106 60                 	rts
   253                          	
   254                          adjdumpaddr					;add 8 to dump address
   255  0107 c230               	rep #$30
   256                          	!al
   257  0109 a53a               	lda mondump
   258  010b 18                 	clc
   259  010c 690800             	adc #$0008
   260  010f 853a               	sta mondump
   261  0111 e220               	sep #$20
   262                          	!as
   263  0113 08                 	php						;save carry state.. did we carry to the bank?
   264  0114 a53c               	lda mondump_h
   265  0116 6900               	adc #$00
   266  0118 853c               	sta mondump_h
   267  011a 28                 	plp
   268  011b 60                 	rts
   269                          
   270                          	!zone fpcmd
   271                          fphelp
   272  011c a2181a             	ldx #fphelpmsg
   273  011f 863d               	stx dpla
   274  0121 a91c               	lda #$1c
   275  0123 853f               	sta dpla_h
   276  0125 22e1161c           	jsl l_prcdpla
   277  0129 4c3604             	jmp moncmd
   278                          fpcmd
   279  012c 203f00             	jsr parse_getchar
   280  012f c93f               	cmp #'?'
   281  0131 f0e9               	beq fphelp
   282  0133 c944               	cmp #'D'
   283  0135 d003               	bne .fpcmd1
   284  0137 4caf02             	jmp fpdisp
   285                          .fpcmd1
   286  013a c943               	cmp #'C'
   287  013c d003               	bne .fpcmd2
   288  013e 4c8a02             	jmp fploadconst
   289                          .fpcmd2
   290  0141 c92a               	cmp #'*'
   291  0143 d003               	bne .fpcmd6
   292  0145 4c1e02             	jmp fpmultiply
   293                          .fpcmd6
   294  0148 c92f               	cmp #'/'
   295  014a d003               	bne .fpcmd5
   296  014c 4c3902             	jmp fpdivide
   297                          .fpcmd5
   298  014f c92b               	cmp #'+'
   299  0151 d003               	bne .fpcmd4
   300  0153 4c5402             	jmp fpadd
   301                          .fpcmd4
   302  0156 c92d               	cmp #'-'
   303  0158 d003               	bne .fpcmd3
   304  015a 4c6f02             	jmp fpsubtract
   305                          .fpcmd3
   306  015d c94e               	cmp #'N'
   307  015f d003               	bne .fpcmdln
   308  0161 4ce801             	jmp fpln
   309                          .fpcmdln
   310  0164 c945               	cmp #'E'
   311  0166 d003               	bne .fpcmdexp
   312  0168 4c0302             	jmp fpexp
   313                          .fpcmdexp
   314  016b c949               	cmp #'I'
   315  016d f043               	beq fpiload
   316  016f c956               	cmp #'V'
   317  0171 f05a               	beq fpisave
   318  0173 4cca03             	jmp monerror			;unrecognized FP command so fall thru to syntax error
   319                          
   320                          fpgetmask					;construct mask from size specifier, carry set if unregognized
   321  0176 203f00             	jsr parse_getchar
   322  0179 c946               	cmp #'F'
   323  017b d006               	bne .local1
   324  017d a900               	lda #$00
   325  017f 8529               	sta fpmask				;set bits 5/7 of fp mask to 0
   326  0181 8016               	bra .local4
   327                          .local1
   328  0183 c944               	cmp #'D'
   329  0185 d006               	bne .local2
   330  0187 a980               	lda #$80				;bit 7=1, bit 5=0
   331  0189 8529               	sta fpmask
   332  018b 800c               	bra .local4
   333                          .local2
   334  018d c945               	cmp #'E'
   335  018f d006               	bne .local3
   336  0191 a920               	lda #$20				;bit 7=0, bit 5=1
   337  0193 8529               	sta fpmask
   338  0195 8002               	bra .local4
   339                          .local3
   340  0197 38                 	sec						;unknown size
   341  0198 60                 	rts
   342                          .local4
   343  0199 18                 	clc
   344  019a 60                 	rts
   345                          	
   346                          fpgetregspec
   347  019b 203f00             	jsr parse_getchar		;set fpregspec to 00 or 40 depending on register specified
   348  019e c941               	cmp #'A'
   349  01a0 d004               	bne .localgrs1
   350  01a2 6428               	stz fpregspec
   351  01a4 8008               	bra .localgrs3
   352                          .localgrs1
   353  01a6 c942               	cmp #'B'
   354  01a8 d006               	bne .localgrs4
   355  01aa a940               	lda #$40
   356  01ac 8528               	sta fpregspec
   357                          .localgrs3
   358  01ae 18                 	clc
   359  01af 60                 	rts
   360                          .localgrs4
   361  01b0 38                 	sec
   362  01b1 60                 	rts
   363                          
   364                          fpiload
   365  01b2 207601             	jsr fpgetmask
   366  01b5 9003               	bcc .fpil1
   367  01b7 4cca03             	jmp monerror
   368                          .fpil1
   369  01ba 209b01             	jsr fpgetregspec
   370  01bd 9003               	bcc .fpil2
   371  01bf 4cca03             	jmp monerror
   372                          .fpil2
   373  01c2 a529               	lda fpmask
   374  01c4 0528               	ora fpregspec
   375  01c6 8f47fc1b           	sta IO_FP_ILOAD
   376  01ca 4c3604             	jmp moncmd
   377                          
   378                          fpisave
   379  01cd 207601             	jsr fpgetmask
   380  01d0 9003               	bcc .fpis1
   381  01d2 4cca03             	jmp monerror
   382                          .fpis1
   383  01d5 209b01             	jsr fpgetregspec
   384  01d8 9003               	bcc .fpis2
   385  01da 4cca03             	jmp monerror
   386                          .fpis2
   387  01dd a529               	lda fpmask
   388  01df 0528               	ora fpregspec
   389  01e1 8f48fc1b           	sta IO_FP_ISAVE
   390  01e5 4c3604             	jmp moncmd
   391                          
   392                          fpln
   393  01e8 207601             	jsr fpgetmask
   394  01eb 9003               	bcc .fpln1
   395  01ed 4cca03             	jmp monerror
   396                          .fpln1
   397  01f0 209b01             	jsr fpgetregspec
   398  01f3 9003               	bcc .fpln2
   399  01f5 4cca03             	jmp monerror
   400                          .fpln2
   401  01f8 a529               	lda fpmask
   402  01fa 0528               	ora fpregspec
   403  01fc 8f46fc1b           	sta IO_FP_LN
   404  0200 4c3604             	jmp moncmd
   405                          
   406                          fpexp
   407  0203 207601             	jsr fpgetmask
   408  0206 9003               	bcc .fpexp1
   409  0208 4cca03             	jmp monerror
   410                          .fpexp1
   411  020b 209b01             	jsr fpgetregspec
   412  020e 9003               	bcc .fpexp2
   413  0210 4cca03             	jmp monerror
   414                          .fpexp2
   415  0213 a529               	lda fpmask
   416  0215 0528               	ora fpregspec
   417  0217 8f49fc1b           	sta IO_FP_EXP
   418  021b 4c3604             	jmp moncmd
   419                          
   420                          fpmultiply
   421  021e 207601             	jsr fpgetmask
   422  0221 9003               	bcc .fpmultiply1
   423  0223 4cca03             	jmp monerror
   424                          .fpmultiply1
   425  0226 209b01             	jsr fpgetregspec
   426  0229 9003               	bcc .fpmultiply2
   427  022b 4cca03             	jmp monerror
   428                          .fpmultiply2
   429  022e a529               	lda fpmask
   430  0230 0528               	ora fpregspec
   431  0232 8f42fc1b           	sta IO_FP_MULTIPLY
   432  0236 4c3604             	jmp moncmd
   433                          	
   434                          fpdivide
   435  0239 207601             	jsr fpgetmask
   436  023c 9003               	bcc .fpdivide1
   437  023e 4cca03             	jmp monerror
   438                          .fpdivide1
   439  0241 209b01             	jsr fpgetregspec
   440  0244 9003               	bcc .fpdivide2
   441  0246 4cca03             	jmp monerror
   442                          .fpdivide2
   443  0249 a529               	lda fpmask
   444  024b 0528               	ora fpregspec
   445  024d 8f43fc1b           	sta IO_FP_DIVIDE
   446  0251 4c3604             	jmp moncmd
   447                          	
   448                          fpadd
   449  0254 207601             	jsr fpgetmask
   450  0257 9003               	bcc .fpadd1
   451  0259 4cca03             	jmp monerror
   452                          .fpadd1
   453  025c 209b01             	jsr fpgetregspec
   454  025f 9003               	bcc .fpadd2
   455  0261 4cca03             	jmp monerror
   456                          .fpadd2
   457  0264 a529               	lda fpmask
   458  0266 0528               	ora fpregspec
   459  0268 8f44fc1b           	sta IO_FP_ADD
   460  026c 4c3604             	jmp moncmd
   461                          	
   462                          fpsubtract
   463  026f 207601             	jsr fpgetmask
   464  0272 9003               	bcc .fpsubtract1
   465  0274 4cca03             	jmp monerror
   466                          .fpsubtract1
   467  0277 209b01             	jsr fpgetregspec
   468  027a 9003               	bcc .fpsubtract2
   469  027c 4cca03             	jmp monerror
   470                          .fpsubtract2
   471  027f a529               	lda fpmask
   472  0281 0528               	ora fpregspec
   473  0283 8f45fc1b           	sta IO_FP_SUBTRACT
   474  0287 4c3604             	jmp moncmd
   475                          	
   476                          fploadconst
   477  028a 207601             	jsr fpgetmask
   478  028d 9003               	bcc .fploadconst1
   479  028f 4cca03             	jmp monerror
   480                          .fploadconst1
   481  0292 209b01             	jsr fpgetregspec
   482  0295 9003               	bcc .fploadconst2
   483  0297 4cca03             	jmp monerror
   484                          .fploadconst2
   485  029a 204e00             	jsr parse_addr			;get const specifier
   486  029d c230               	rep #$30
   487  029f 98                 	tya
   488  02a0 e220               	sep #$20
   489  02a2 291f               	and #$1f				;we're only interested in values 0-31
   490  02a4 0529               	ora fpmask
   491  02a6 0528               	ora fpregspec
   492  02a8 8f40fc1b           	sta IO_FP_INIT_CONSTANT
   493  02ac 4c3604             	jmp moncmd
   494                          
   495                          fpdisp
   496  02af 207601             	jsr fpgetmask
   497  02b2 9022               	bcc fpdisp2
   498  02b4 4cca03             	jmp monerror
   499                          fpfacctxt
   500  02b7 464143433a20       	!tx "FACC: "
   501  02bd 00                 	!byte $00
   502                          fpfargtxt
   503  02be 464152473a20       	!tx "FARG: "
   504  02c4 00                 	!byte $00
   505                          fpcondtxt
   506  02c5 4650434f4e443a20   	!tx "FPCOND: "
   507  02cd 00                 	!byte $00
   508                          fpinttxt
   509  02ce 4650494e543a20     	!tx "FPINT: "
   510  02d5 00                 	!byte $00
   511                          fpdisp2
   512  02d6 a2b702             	ldx #fpfacctxt			;print FACC: tag
   513  02d9 863d               	stx dpla
   514  02db a91c               	lda #$1c
   515  02dd 853f               	sta dpla_h
   516  02df 22e1161c           	jsl l_prcdpla
   517  02e3 a20900             	ldx #9
   518  02e6 a529               	lda fpmask
   519  02e8 2920               	and #$20
   520  02ea d00c               	bne .facchex			;bit 5 set, so fall through and print 10 bytes
   521  02ec a20700             	ldx #7
   522  02ef a529               	lda fpmask
   523  02f1 2980               	and #$80
   524  02f3 d003               	bne .facchex			;bit 5 clear, but bit 7 set, print 8 bytes
   525  02f5 a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   526                          .facchex					;print X number of hex bytes in reverse order
   527  02f8 bfe0fc1b           	lda FPACCUMULATOR,x
   528  02fc 20ed06             	jsr+2 prhex
   529  02ff ca                 	dex
   530  0300 10f6               	bpl .facchex
   531  0302 a529               	lda fpmask
   532  0304 8f41fc1b           	sta IO_FP_TO_ASCII
   533  0308 a92f               	lda #'/'
   534  030a 8f12fc1b           	sta IO_CON_CHAROUT
   535  030e 8f13fc1b           	sta IO_CON_REGISTER
   536  0312 a2c0fc             	ldx #FPASCII_LO16
   537  0315 863d               	stx dpla
   538  0317 a91b               	lda #$1b
   539  0319 853f               	sta dpla_h
   540  031b 22e1161c           	jsl l_prcdpla
   541  031f 8f17fc1b           	sta IO_CON_CR
   542                          	
   543  0323 a2be02             	ldx #fpfargtxt			;print FARG: tag
   544  0326 863d               	stx dpla
   545  0328 a91c               	lda #$1c
   546  032a 853f               	sta dpla_h
   547  032c 22e1161c           	jsl l_prcdpla
   548  0330 a20900             	ldx #9
   549  0333 a529               	lda fpmask
   550  0335 2920               	and #$20
   551  0337 d00c               	bne .farghex			;bit 5 set, so fall through and print 10 bytes
   552  0339 a20700             	ldx #7
   553  033c a529               	lda fpmask
   554  033e 2980               	and #$80
   555  0340 d003               	bne .farghex			;bit 5 clear, but bit 7 set, print 8 bytes
   556  0342 a20300             	ldx #3					;bit 5/7 both clear, float, print 4 bytes, fall thru
   557                          .farghex					;print X number of hex bytes in reverse order
   558  0345 bff0fc1b           	lda FPARGUMENT,x
   559  0349 20ed06             	jsr+2 prhex
   560  034c ca                 	dex
   561  034d 10f6               	bpl .farghex
   562  034f a529               	lda fpmask
   563  0351 0940               	ora #$40				;select FARG this time
   564  0353 8f41fc1b           	sta IO_FP_TO_ASCII
   565  0357 a92f               	lda #'/'
   566  0359 8f12fc1b           	sta IO_CON_CHAROUT
   567  035d 8f13fc1b           	sta IO_CON_REGISTER
   568  0361 a2c0fc             	ldx #FPASCII_LO16
   569  0364 863d               	stx dpla
   570  0366 a91b               	lda #$1b
   571  0368 853f               	sta dpla_h
   572  036a 22e1161c           	jsl l_prcdpla
   573  036e 8f17fc1b           	sta IO_CON_CR
   574                          	
   575  0372 a2c502             	ldx #fpcondtxt			;print FPCOND: tag
   576  0375 863d               	stx dpla
   577  0377 a91c               	lda #$1c
   578  0379 853f               	sta dpla_h
   579  037b 22e1161c           	jsl l_prcdpla
   580  037f a920               	lda #' '
   581  0381 8f12fc1b           	sta IO_CON_CHAROUT
   582  0385 8f13fc1b           	sta IO_CON_REGISTER
   583  0389 afbffc1b           	lda FPCOND
   584  038d 20ed06             	jsr+2 prhex
   585  0390 8f17fc1b           	sta IO_CON_CR
   586                          	
   587  0394 a2ce02             	ldx #fpinttxt			;print FPINT tab
   588  0397 863d               	stx dpla
   589  0399 a91c               	lda #$1c
   590  039b 853f               	sta dpla_h
   591  039d 22e1161c           	jsl l_prcdpla
   592  03a1 a920               	lda #' '
   593  03a3 8f12fc1b           	sta IO_CON_CHAROUT
   594  03a7 8f13fc1b           	sta IO_CON_REGISTER
   595  03ab a20700             	ldx #7
   596                          .fpdisp3
   597  03ae bfd8fc1b           	lda FPINT,x
   598  03b2 20ed06             	jsr+2 prhex
   599  03b5 ca                 	dex
   600  03b6 10f6               	bpl .fpdisp3
   601  03b8 8f17fc1b           	sta IO_CON_CR
   602                          	
   603  03bc 4c3604             	jmp moncmd
   604                          	
   605                          bankcmd
   606  03bf 204e00             	jsr parse_addr
   607  03c2 9006               	bcc monerror
   608  03c4 98                 	tya
   609  03c5 853c               	sta mondump_h
   610  03c7 4c3604             	jmp moncmd
   611                          monerror
   612  03ca a2da03             	ldx #monsynerr
   613  03cd 863d               	stx dpla
   614  03cf a91c               	lda #$1c
   615  03d1 853f               	sta dpla_h
   616  03d3 22e1161c           	jsl l_prcdpla
   617  03d7 4c3604             	jmp moncmd
   618                          monsynerr
   619  03da 53796e7461782065...	!tx "Syntax error!"
   620  03e7 0d00               	!byte $0d, $00
   621                          
   622                          colorcmd
   623  03e9 204e00             	jsr parse_addr
   624  03ec 90dc               	bcc monerror
   625  03ee 98                 	tya
   626  03ef 8f11fc1b           	sta IO_CON_COLOR
   627  03f3 4c3604             	jmp moncmd
   628                          	
   629                          modecmd
   630  03f6 204e00             	jsr parse_addr
   631  03f9 90cf               	bcc monerror
   632  03fb 98                 	tya
   633  03fc c908               	cmp #$08
   634  03fe 90ca               	bcc monerror
   635  0400 c90a               	cmp #$0a
   636  0402 b0c6               	bcs monerror
   637  0404 8f20fc1b           	sta IO_VIDMODE
   638  0408 a900               	lda #$00
   639  040a 8f14fc1b           	sta IO_CON_CURSORH
   640  040e 8f15fc1b           	sta IO_CON_CURSORV
   641  0412 a920               	lda #$20
   642  0414 8f12fc1b           	sta IO_CON_CHAROUT
   643  0418 8f10fc1b           	sta IO_CON_CLS
   644  041c 4c3604             	jmp moncmd
   645                          	
   646                          monstart				;main entry point for system monitor
   647  041f 4b                 	phk
   648  0420 ab                 	plb
   649  0421 c210               	rep #$10
   650                          	!rl
   651  0423 e220               	sep #$20
   652                          	!as
   653  0425 a20000             	ldx #$0000
   654  0428 863a               	stx mondump
   655  042a a91c               	lda #$1c
   656  042c 853c               	sta mondump_h
   657  042e a944               	lda #'D'
   658  0430 8536               	sta monlast
   659  0432 642d               	stz alarge			;disassemble/assemble immediates as 8 bit until REP says otherwise
   660  0434 642e               	stz xlarge
   661                          	
   662                          	!zone moncmd
   663                          moncmd
   664  0436 a92a               	lda #promptchar
   665  0438 8f12fc1b           	sta IO_CON_CHAROUT
   666  043c 8f13fc1b           	sta IO_CON_REGISTER
   667  0440 225f161c           	jsl l_getline
   668  0444 223d161c           	jsl l_ucline
   669  0448 203500             	jsr parse_setup
   670  044b 203f00             	jsr parse_getchar
   671                          .local3
   672  044e c951               	cmp #'Q'
   673  0450 d003               	bne .localq
   674  0452 4cdd04             	jmp haltcmd
   675                          .localq
   676  0455 c944               	cmp #'D'
   677  0457 d003               	bne .local4
   678  0459 4c3206             	jmp+2 dumpcmd
   679                          .local4
   680  045c c90d               	cmp #$0d
   681  045e d008               	bne .local2
   682  0460 a536               	lda monlast			;recall previously executed command
   683  0462 c920               	cmp #$20			;make sure it isn't a control character
   684  0464 b0e8               	bcs .local3			;and retry it
   685  0466 80ce               	bra moncmd			;else recycle and try a new command
   686                          .local2
   687  0468 c941               	cmp #'A'
   688  046a d003               	bne .localb
   689  046c 4c9c05             	jmp asciidumpcmd
   690                          .localb
   691  046f c942               	cmp #'B'
   692  0471 d003               	bne .local5
   693  0473 4cbf03             	jmp+2 bankcmd
   694                          .local5
   695  0476 c943               	cmp #'C'
   696  0478 d003               	bne .local6
   697  047a 4ce903             	jmp+2 colorcmd
   698                          .local6
   699  047d c94d               	cmp #'M'
   700  047f d003               	bne .local7
   701  0481 4cf603             	jmp+2 modecmd
   702                          .local7
   703  0484 c945               	cmp #'E'
   704  0486 d003               	bne .local8
   705  0488 4c0d07             	jmp+2 entercmd
   706                          .local8
   707  048b c94c               	cmp #'L'
   708  048d d003               	bne .local9
   709  048f 4c3b07             	jmp+2 listcmd
   710                          .local9
   711  0492 c93f               	cmp #'?'
   712  0494 f037               	beq helpcmd
   713  0496 c946               	cmp #'F'
   714  0498 f02d               	beq .localfp
   715  049a c947               	cmp #'G'
   716  049c d003               	bne .local10
   717  049e 4c3310             	jmp gocmd
   718                          .local10
   719  04a1 c921               	cmp #'!'
   720  04a3 d003               	bne .local11
   721  04a5 4c8813             	jmp asmcmd
   722                          .local11
   723  04a8 c957               	cmp #'W'
   724  04aa d003               	bne .local12
   725  04ac 4c2013             	jmp widthcmd
   726                          .local12
   727  04af c95a               	cmp #'Z'
   728  04b1 d003               	bne .local13
   729  04b3 4cc710             	jmp basiccmd
   730                          .local13
   731  04b6 c950               	cmp #'P'
   732  04b8 d003               	bne .local15
   733  04ba 4c0305             	jmp filercmd
   734                          .local15
   735  04bd c958               	cmp #'X'
   736  04bf d003               	bne .local14
   737  04c1 4c2f05             	jmp editcmd
   738                          .local14
   739  04c4 4c3604             	jmp moncmd
   740                          .localfp
   741  04c7 202c01             	jsr fpcmd
   742  04ca 4c3604             	jmp moncmd
   743                          	
   744                          helpcmd
   745  04cd a29517             	ldx #helpmsg
   746  04d0 863d               	stx dpla
   747  04d2 a91c               	lda #$1c
   748  04d4 853f               	sta dpla_h
   749  04d6 22e1161c           	jsl l_prcdpla
   750  04da 4c3604             	jmp moncmd
   751                          	
   752                          haltcmd
   753  04dd a2eb04             	ldx #haltmsg
   754  04e0 863d               	stx dpla
   755  04e2 a91c               	lda #$1c
   756  04e4 853f               	sta dpla_h
   757  04e6 22e1161c           	jsl l_prcdpla
   758  04ea db                 	stp
   759                          haltmsg
   760  04eb 48616c74696e6720...	!tx "Halting 65816 engine.."
   761  0501 0d00               	!byte $0d,$00
   762                          	
   763                          filercmd
   764  0503 a737               	lda [parseptr]			;PO: power off
   765  0505 c94f               	cmp #'O'
   766  0507 f007               	beq poweroff
   767  0509 22181000           	jsl $001018			;P: the ROM filer (through its vector)
   768  050d 4c3604             	jmp moncmd
   769                          
   770                          poweroff				;power off (IO_POWEROFF: the server stops, the console quits)
   771  0510 a22405             	ldx #pomsg
   772  0513 863d               	stx dpla
   773  0515 a91c               	lda #$1c
   774  0517 853f               	sta dpla_h
   775  0519 22e1161c           	jsl l_prcdpla
   776  051d a901               	lda #$01
   777  051f 8fbdfc1b           	sta+3 $1bfcbd
   778  0523 db                 	stp
   779                          pomsg
   780  0524 506f776572206f66...	!tx "Power off",$0d,0
   781                          
   782                          	!zone editcmd
   783                          editcmd					;X addr size: the screen editor (docs/editor.md) on the text at
   784  052f 20d60f             	jsr gethex24			;addr (6 digits: any bank), in a buffer of size bytes (the zero
   785  0532 905c               	bcc .bad			;that ends the text included). Then the text's length
   786  0534 a510               	lda asmval
   787  0536 8fe0cb17           	sta+3 EDTBL
   788  053a a511               	lda asmval+1
   789  053c 8fe1cb17           	sta+3 EDTBL+1
   790  0540 a512               	lda asmval+2
   791  0542 8fe2cb17           	sta+3 EDTBL+2
   792  0546 20d60f             	jsr gethex24
   793  0549 9045               	bcc .bad
   794  054b a510               	lda asmval
   795  054d 8fe3cb17           	sta+3 EDTBL+3
   796  0551 a511               	lda asmval+1
   797  0553 8fe4cb17           	sta+3 EDTBL+4
   798  0557 a512               	lda asmval+2
   799  0559 8fe5cb17           	sta+3 EDTBL+5
   800  055d 22281000           	jsl $001028			;(through the EDIT vector)
   801  0561 e0cb17             	!24 EDTBL
   802  0564 a29305             	ldx #.lenmsg
   803  0567 863d               	stx dpla
   804  0569 a91c               	lda #$1c
   805  056b 853f               	sta dpla_h
   806  056d 22e1161c           	jsl l_prcdpla
   807  0571 afe8cb17           	lda+3 EDTBL+8
   808  0575 20ed06             	jsr+2 prhex
   809  0578 afe7cb17           	lda+3 EDTBL+7
   810  057c 20ed06             	jsr+2 prhex
   811  057f afe6cb17           	lda+3 EDTBL+6
   812  0583 20ed06             	jsr+2 prhex
   813  0586 a90d               	lda #$0d
   814  0588 8f12fc1b           	sta IO_CON_CHAROUT
   815  058c 8f13fc1b           	sta IO_CON_REGISTER
   816                          .bad
   817  0590 4c3604             	jmp moncmd
   818                          .lenmsg
   819  0593 4c656e6774682024...	!tx "Length $",0
   820                          
   821                          	!zone asciidumpcmd
   822                          asciidumpcmd
   823  059c 8536               	sta monlast
   824  059e 204e00             	jsr parse_addr
   825  05a1 9021               	bcc .local3
   826  05a3 843a               	sty mondump
   827  05a5 8433               	sty rangehigh
   828  05a7 2435               	bit monrange			;user asking for a range?
   829  05a9 1019               	bpl .local3
   830  05ab 204e00             	jsr parse_addr			;get the remaining half of the range
   831  05ae 8433               	sty rangehigh
   832  05b0 a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   833  05b2 8535               	sta monrange
   834  05b4 a433               	ldy rangehigh
   835  05b6 d003               	bne .local6
   836  05b8 4cca03             	jmp+2 monerror			;top of range can't be zero
   837                          .local6
   838  05bb a43a               	ldy mondump
   839  05bd c433               	cpy rangehigh
   840  05bf 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   841  05c1 4cca03             	jmp+2 monerror
   842                          .local3
   843  05c4 20de00             	jsr prdumpaddr
   844  05c7 a00000             	ldy #$0000
   845                          .local2
   846  05ca b73a               	lda [mondump],y
   847  05cc c920               	cmp #$20
   848  05ce b002               	bcs .local4
   849  05d0 a92e               	lda #'.'				;substitute control character with a period
   850                          .local4
   851  05d2 8f12fc1b           	sta IO_CON_CHAROUT
   852  05d6 8f13fc1b           	sta IO_CON_REGISTER
   853  05da c8                 	iny
   854  05db af20fc1b           	lda IO_VIDMODE
   855  05df c909               	cmp #$09
   856  05e1 d007               	bne .lores1
   857  05e3 c04000             	cpy #$0040
   858  05e6 d0e2               	bne .local2
   859  05e8 8005               	bra .lores2
   860                          .lores1
   861  05ea c01000             	cpy #$0010
   862  05ed d0db               	bne .local2
   863                          .lores2
   864  05ef 8f17fc1b           	sta IO_CON_CR
   865  05f3 200701             	jsr adjdumpaddr
   866  05f6 b035               	bcs .local5				;carry to bank, exit even if we're processing a range
   867  05f8 200701             	jsr adjdumpaddr
   868  05fb b030               	bcs .local5	
   869  05fd af20fc1b           	lda IO_VIDMODE
   870  0601 c909               	cmp #$09
   871  0603 d01e               	bne .lores3
   872  0605 200701             	jsr adjdumpaddr
   873  0608 b023               	bcs .local5	
   874  060a 200701             	jsr adjdumpaddr
   875  060d b01e               	bcs .local5	
   876  060f 200701             	jsr adjdumpaddr
   877  0612 b019               	bcs .local5	
   878  0614 200701             	jsr adjdumpaddr
   879  0617 b014               	bcs .local5	
   880  0619 200701             	jsr adjdumpaddr
   881  061c b00f               	bcs .local5	
   882  061e 200701             	jsr adjdumpaddr
   883  0621 b00a               	bcs .local5	
   884                          .lores3
   885  0623 2435               	bit monrange			;ranges on?
   886  0625 1006               	bpl .local5
   887  0627 a433               	ldy rangehigh
   888  0629 c43a               	cpy mondump
   889  062b b097               	bcs .local3
   890                          .local5
   891  062d 6435               	stz monrange
   892  062f 4c3604             	jmp moncmd
   893                          	
   894                          	!zone dumpcmd
   895                          dumpcmd
   896  0632 8536               	sta monlast
   897  0634 204e00             	jsr parse_addr
   898  0637 9021               	bcc .local3
   899  0639 843a               	sty mondump				;if address was specified, store 16 bit y at low 16 bits of mondump address
   900  063b 8433               	sty rangehigh
   901  063d 2435               	bit monrange			;user asking for a range?
   902  063f 1019               	bpl .local3
   903  0641 204e00             	jsr parse_addr			;get the remaining half of the range
   904  0644 8433               	sty rangehigh
   905  0646 a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   906  0648 8535               	sta monrange
   907  064a a433               	ldy rangehigh
   908  064c d003               	bne .local6
   909  064e 4cca03             	jmp+2 monerror			;top of range can't be zero
   910                          .local6
   911  0651 a43a               	ldy mondump
   912  0653 c433               	cpy rangehigh
   913  0655 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   914  0657 4cca03             	jmp+2 monerror
   915                          .local3
   916  065a 20de00             	jsr prdumpaddr
   917  065d a00000             	ldy #$0000
   918                          .local2
   919  0660 b73a               	lda [mondump],y
   920  0662 20ed06             	jsr+2 prhex
   921  0665 a920               	lda #' '
   922  0667 8f12fc1b           	sta IO_CON_CHAROUT
   923  066b 8f13fc1b           	sta IO_CON_REGISTER
   924  066f c8                 	iny
   925  0670 af20fc1b           	lda IO_VIDMODE
   926  0674 c909               	cmp #$09
   927  0676 d03e               	bne .lores1
   928  0678 c01000             	cpy #$0010
   929  067b d0e3               	bne .local2
   930  067d a920               	lda #' '
   931  067f 8f12fc1b           	sta IO_CON_CHAROUT
   932  0683 8f13fc1b           	sta IO_CON_REGISTER
   933  0687 a92d               	lda #'-'
   934  0689 8f12fc1b           	sta IO_CON_CHAROUT
   935  068d 8f13fc1b           	sta IO_CON_REGISTER
   936  0691 a920               	lda #' '
   937  0693 8f12fc1b           	sta IO_CON_CHAROUT
   938  0697 8f13fc1b           	sta IO_CON_REGISTER
   939  069b a00000             	ldy #$0000				;print 16 bytes as ASCII... bonus when in mode 9!
   940                          .asc2
   941  069e b73a               	lda [mondump],y
   942  06a0 c920               	cmp #$20
   943  06a2 b002               	bcs .asc4
   944  06a4 a92e               	lda #'.'				;substitute control character with a period
   945                          .asc4
   946  06a6 8f12fc1b           	sta IO_CON_CHAROUT
   947  06aa 8f13fc1b           	sta IO_CON_REGISTER
   948  06ae c8                 	iny
   949  06af c01000             	cpy #$0010
   950  06b2 d0ea               	bne .asc2
   951  06b4 8005               	bra .lores2
   952                          .lores1
   953  06b6 c00800             	cpy #$0008
   954  06b9 d0a5               	bne .local2
   955                          .lores2
   956  06bb 8f17fc1b           	sta IO_CON_CR
   957  06bf 200701             	jsr adjdumpaddr
   958  06c2 b01a               	bcs .local5				;carry to bank, exit even if we're processing a range
   959  06c4 af20fc1b           	lda IO_VIDMODE
   960  06c8 c909               	cmp #$09
   961  06ca d005               	bne .lores3
   962  06cc 200701             	jsr adjdumpaddr
   963  06cf b00d               	bcs .local5
   964                          .lores3
   965  06d1 2435               	bit monrange			;ranges on?
   966  06d3 1009               	bpl .local5
   967  06d5 a433               	ldy rangehigh
   968  06d7 c43a               	cpy mondump
   969  06d9 9003               	bcc .local5
   970  06db 4c5a06             	jmp+2 .local3
   971                          .local5
   972  06de 6435               	stz monrange
   973  06e0 4c3604             	jmp moncmd
   974                          	
   975                          prhex16
   976  06e3 c230               	rep #$30
   977  06e5 8a                 	txa
   978  06e6 e220               	sep #$20
   979  06e8 eb                 	xba
   980  06e9 20ed06             	jsr+2 prhex
   981  06ec eb                 	xba
   982                          prhex
   983  06ed 48                 	pha
   984  06ee 4a                 	lsr
   985  06ef 4a                 	lsr
   986  06f0 4a                 	lsr
   987  06f1 4a                 	lsr
   988  06f2 20f806             	jsr+2 prhexnib
   989  06f5 68                 	pla
   990  06f6 290f               	and #$0f
   991                          prhexnib
   992  06f8 0930               	ora #$30
   993  06fa c93a               	cmp #$3a
   994  06fc 9003               	bcc prhexnofix
   995  06fe 18                 	clc
   996  06ff 6907               	adc #$07
   997                          prhexnofix
   998  0701 8f12fc1b           	sta IO_CON_CHAROUT
   999  0705 8f13fc1b           	sta IO_CON_REGISTER
  1000  0709 60                 	rts
  1001                          
  1002                          	!zone entercmd
  1003                          .local1
  1004  070a 4cca03             	jmp monerror
  1005                          entercmd
  1006  070d 204e00             	jsr parse_addr
  1007  0710 90f8               	bcc .local1			;address is mandatory
  1008  0712 2435               	bit monrange
  1009  0714 30f4               	bmi .local1			;ranges not allowed
  1010  0716 8430               	sty enterbytes
  1011  0718 a53c               	lda mondump_h
  1012  071a 8532               	sta enterbytes_h	;retrieve bank from mondump
  1013                          .local2
  1014  071c 204e00             	jsr parse_addr		;start grabbing bytes
  1015  071f 9017               	bcc .enterdone
  1016  0721 2435               	bit monrange
  1017  0723 30e5               	bmi .local1			;stop that happening here too
  1018  0725 c230               	rep #$30
  1019  0727 98                 	tya
  1020  0728 e220               	sep #$20			;get low byte of parsed address into A
  1021  072a 8730               	sta [enterbytes]
  1022  072c e630               	inc enterbytes
  1023  072e d006               	bne .local3
  1024  0730 e631               	inc enterbytes_m
  1025  0732 d002               	bne .local3
  1026  0734 e632               	inc enterbytes_h
  1027                          .local3
  1028  0736 80e4               	bra .local2
  1029                          .enterdone
  1030  0738 4c3604             	jmp moncmd
  1031                          	
  1032                          	!zone listcmd
  1033                          listcmd
  1034  073b 20d60f             	jsr gethex24
  1035  073e 9003               	bcc .listmany				;address is optional (6 digits sets the bank too)
  1036  0740 202410             	jsr setaddr
  1037                          .listmany
  1038  0743 af20fc1b           	lda IO_VIDMODE
  1039  0747 c909               	cmp #$09
  1040  0749 d005               	bne .listmany1
  1041  074b a22000             	ldx #32
  1042  074e 8003               	bra .listmany2
  1043                          .listmany1
  1044  0750 a20f00             	ldx #15
  1045                          .listmany2
  1046  0753 da                 	phx
  1047  0754 205e07             	jsr+2 .listsingle
  1048  0757 fa                 	plx
  1049  0758 ca                 	dex
  1050  0759 d0f8               	bne .listmany2
  1051  075b 4c3604             	jmp moncmd
  1052                          listone					;(the assembler lists through here too)
  1053                          .listsingle
  1054  075e a00000             	ldy #$0000
  1055  0761 20de00             	jsr prdumpaddr
  1056  0764 a73a               	lda [mondump]			;follow REP/SEP so immediates have the right size
  1057  0766 c9c2               	cmp #$c2
  1058  0768 f017               	beq .trrep
  1059  076a c9e2               	cmp #$e2
  1060  076c d02a               	bne .trdone
  1061  076e a00100             	ldy #$0001
  1062  0771 b73a               	lda [mondump],y
  1063  0773 8920               	bit #$20
  1064  0775 f002               	beq .trs1
  1065  0777 642d               	stz alarge
  1066                          .trs1
  1067  0779 8910               	bit #$10
  1068  077b f01b               	beq .trdone
  1069  077d 642e               	stz xlarge
  1070  077f 8017               	bra .trdone
  1071                          .trrep
  1072  0781 a00100             	ldy #$0001
  1073  0784 b73a               	lda [mondump],y
  1074  0786 aa                 	tax
  1075  0787 2920               	and #$20
  1076  0789 f004               	beq .trr1
  1077  078b a980               	lda #$80
  1078  078d 852d               	sta alarge
  1079                          .trr1
  1080  078f 8a                 	txa
  1081  0790 2910               	and #$10
  1082  0792 f004               	beq .trdone
  1083  0794 a980               	lda #$80
  1084  0796 852e               	sta xlarge
  1085                          .trdone
  1086  0798 a900               	lda #$00
  1087  079a eb                 	xba					;clear B
  1088  079b a73a               	lda [mondump]				;get opcode
  1089  079d 48                 	pha					;save opcode
  1090  079e aa                 	tax
  1091  079f bd480c             	lda mnemlenmode,x
  1092  07a2 4a                 	lsr
  1093  07a3 4a                 	lsr
  1094  07a4 4a                 	lsr
  1095  07a5 4a                 	lsr
  1096  07a6 4a                 	lsr					;isolage opcode len
  1097  07a7 852f               	sta scratch1
  1098  07a9 a73a               	lda [mondump]
  1099  07ab 20e90b             	jsr+2 is816
  1100  07ae a52f               	lda scratch1
  1101  07b0 aa                 	tax
  1102  07b1 a00000             	ldy #$0000
  1103                          .nextbyte
  1104  07b4 b73a               	lda [mondump],y
  1105  07b6 20ed06             	jsr prhex			;print hex
  1106  07b9 a920               	lda #' '
  1107  07bb 8f12fc1b           	sta IO_CON_CHAROUT
  1108  07bf 8f13fc1b           	sta IO_CON_REGISTER	;print space
  1109  07c3 c8                 	iny
  1110  07c4 ca                 	dex
  1111  07c5 d0ed               	bne .nextbyte
  1112  07c7 a920               	lda #' '
  1113  07c9 20a10f             	jsr prch			;(a gap where the cursor can't be moved)
  1114  07cc a916               	lda #$16
  1115  07ce 8f14fc1b           	sta IO_CON_CURSORH	;tab over
  1116  07d2 68                 	pla					;get opcode back
  1117  07d3 aa                 	tax
  1118  07d4 bd480d             	lda mnemlist,x
  1119  07d7 8530               	sta enterbytes
  1120  07d9 6431               	stz enterbytes_m	;save for 16 bit add
  1121  07db da                 	phx					;stash our opcode
  1122  07dc c230               	rep #$30
  1123                          	!al
  1124  07de 29ff00             	and #$00ff			;switch to 16 bits, clear top
  1125  07e1 0a                 	asl
  1126  07e2 18                 	clc
  1127  07e3 6530               	adc enterbytes		;multiply by 3
  1128  07e5 aa                 	tax
  1129  07e6 e220               	sep #$20
  1130                          	!as
  1131  07e8 bd480e             	lda mnems, x
  1132  07eb 8f12fc1b           	sta IO_CON_CHAROUT
  1133  07ef 8f13fc1b           	sta IO_CON_REGISTER
  1134  07f3 e8                 	inx
  1135  07f4 bd480e             	lda mnems, x
  1136  07f7 8f12fc1b           	sta IO_CON_CHAROUT
  1137  07fb 8f13fc1b           	sta IO_CON_REGISTER
  1138  07ff e8                 	inx
  1139  0800 bd480e             	lda mnems, x
  1140  0803 8f12fc1b           	sta IO_CON_CHAROUT
  1141  0807 8f13fc1b           	sta IO_CON_REGISTER
  1142  080b a920               	lda #' '
  1143  080d 8f12fc1b           	sta IO_CON_CHAROUT
  1144  0811 8f13fc1b           	sta IO_CON_REGISTER
  1145  0815 fa                 	plx					;get our opcode back in index
  1146  0816 a900               	lda #$00
  1147  0818 eb                 	xba					;clear top byte of A if it's dirty
  1148  0819 bd480c             	lda mnemlenmode,x
  1149  081c 291f               	and #$1f			;isolate the addressing mode
  1150  081e 0a                 	asl					;multiply by two
  1151  081f aa                 	tax
  1152  0820 fc1a0c             	jsr (listamod,x)
  1153  0823 af20fc1b           	lda IO_VIDMODE
  1154  0827 c909               	cmp #$09
  1155  0829 d02b               	bne .fixup1
  1156  082b a920               	lda #' '
  1157  082d 20a10f             	jsr prch
  1158  0830 20a10f             	jsr prch			;(a gap where the cursor can't be moved, like tconsole)
  1159  0833 a925               	lda #$25
  1160  0835 8f14fc1b           	sta IO_CON_CURSORH		;tab over and print our bytes as ASCII in 80 column mode
  1161  0839 e230               	sep #$30				;8 bit indexes here
  1162                          	!rs
  1163  083b a000               	ldy #$00				;print disassembly bytes as ASCII... bonus when in mode 9!
  1164                          .asc2
  1165  083d b73a               	lda [mondump],y
  1166  083f c920               	cmp #$20
  1167  0841 9004               	bcc .asc3
  1168  0843 c97f               	cmp #$7f
  1169  0845 9002               	bcc .asc4
  1170                          .asc3
  1171  0847 a92e               	lda #'.'				;substitute control and high characters with a period
  1172                          .asc4
  1173  0849 8f12fc1b           	sta IO_CON_CHAROUT
  1174  084d 8f13fc1b           	sta IO_CON_REGISTER
  1175  0851 c8                 	iny
  1176  0852 c42f               	cpy scratch1
  1177  0854 d0e7               	bne .asc2
  1178                          .fixup1
  1179  0856 c210               	rep #$10
  1180                          	!rl
  1181  0858 8f17fc1b           	sta IO_CON_CR
  1182                          .fixup
  1183  085c a52f               	lda scratch1		;get our fixup
  1184  085e 18                 	clc
  1185  085f 653a               	adc mondump
  1186  0861 853a               	sta mondump
  1187  0863 a53b               	lda mondump_m
  1188  0865 6900               	adc #$00
  1189  0867 853b               	sta mondump_m
  1190  0869 a53c               	lda mondump_h
  1191  086b 6900               	adc #$00
  1192  086d 853c               	sta mondump_h
  1193                          .goback
  1194  086f 60                 	rts
  1195                          
  1196                          amod0
  1197  0870 a924               	lda #'$'
  1198  0872 8f12fc1b           	sta IO_CON_CHAROUT
  1199  0876 8f13fc1b           	sta IO_CON_REGISTER
  1200  087a a00100             	ldy #$0001
  1201  087d b73a               	lda [mondump],y
  1202  087f 20ed06             	jsr prhex
  1203  0882 60                 	rts
  1204                          amod1
  1205  0883 a928               	lda #'('
  1206  0885 8f12fc1b           	sta IO_CON_CHAROUT
  1207  0889 8f13fc1b           	sta IO_CON_REGISTER
  1208  088d a924               	lda #'$'
  1209  088f 8f12fc1b           	sta IO_CON_CHAROUT
  1210  0893 8f13fc1b           	sta IO_CON_REGISTER
  1211  0897 a00100             	ldy #$0001
  1212  089a b73a               	lda [mondump],y
  1213  089c 20ed06             	jsr prhex
  1214  089f a92c               	lda #','
  1215  08a1 8f12fc1b           	sta IO_CON_CHAROUT
  1216  08a5 8f13fc1b           	sta IO_CON_REGISTER
  1217  08a9 a958               	lda #'X'
  1218  08ab 8f12fc1b           	sta IO_CON_CHAROUT
  1219  08af 8f13fc1b           	sta IO_CON_REGISTER
  1220  08b3 a929               	lda #')'
  1221  08b5 8f12fc1b           	sta IO_CON_CHAROUT
  1222  08b9 8f13fc1b           	sta IO_CON_REGISTER
  1223  08bd 60                 	rts
  1224                          amod2
  1225  08be a00100             	ldy #$0001
  1226  08c1 b73a               	lda [mondump],y
  1227  08c3 20ed06             	jsr prhex
  1228  08c6 a92c               	lda #','
  1229  08c8 8f12fc1b           	sta IO_CON_CHAROUT
  1230  08cc 8f13fc1b           	sta IO_CON_REGISTER
  1231  08d0 a953               	lda #'S'
  1232  08d2 8f12fc1b           	sta IO_CON_CHAROUT
  1233  08d6 8f13fc1b           	sta IO_CON_REGISTER
  1234  08da 60                 	rts
  1235                          amod3
  1236  08db a95b               	lda #'['
  1237  08dd 8f12fc1b           	sta IO_CON_CHAROUT
  1238  08e1 8f13fc1b           	sta IO_CON_REGISTER
  1239  08e5 a924               	lda #'$'
  1240  08e7 8f12fc1b           	sta IO_CON_CHAROUT
  1241  08eb 8f13fc1b           	sta IO_CON_REGISTER
  1242  08ef a00100             	ldy #$0001
  1243  08f2 b73a               	lda [mondump],y
  1244  08f4 20ed06             	jsr prhex
  1245  08f7 a95d               	lda #']'
  1246  08f9 8f12fc1b           	sta IO_CON_CHAROUT
  1247  08fd 8f13fc1b           	sta IO_CON_REGISTER
  1248                          amod4
  1249  0901 60                 	rts
  1250                          	!zone amod5
  1251                          amod5
  1252  0902 a923               	lda #'#'
  1253  0904 8f12fc1b           	sta IO_CON_CHAROUT
  1254  0908 8f13fc1b           	sta IO_CON_REGISTER
  1255  090c a924               	lda #'$'
  1256  090e 8f12fc1b           	sta IO_CON_CHAROUT
  1257  0912 8f13fc1b           	sta IO_CON_REGISTER
  1258  0916 a52f               	lda scratch1
  1259  0918 c902               	cmp #$02
  1260  091a f008               	beq .amod508
  1261                          .amod516
  1262  091c a00200             	ldy #$0002
  1263  091f b73a               	lda [mondump],y
  1264  0921 20ed06             	jsr prhex
  1265                          .amod508
  1266  0924 a00100             	ldy #$0001
  1267  0927 b73a               	lda [mondump],y
  1268  0929 20ed06             	jsr prhex
  1269  092c 60                 	rts
  1270                          amod6
  1271  092d a924               	lda #'$'
  1272  092f 8f12fc1b           	sta IO_CON_CHAROUT
  1273  0933 8f13fc1b           	sta IO_CON_REGISTER
  1274  0937 a00200             	ldy #$0002
  1275  093a b73a               	lda [mondump],y
  1276  093c 20ed06             	jsr prhex
  1277  093f 88                 	dey
  1278  0940 b73a               	lda [mondump],y
  1279  0942 4ced06             	jmp prhex
  1280                          amod7
  1281  0945 a924               	lda #'$'
  1282  0947 8f12fc1b           	sta IO_CON_CHAROUT
  1283  094b 8f13fc1b           	sta IO_CON_REGISTER
  1284  094f a00300             	ldy #$0003
  1285  0952 b73a               	lda [mondump],y
  1286  0954 20ed06             	jsr prhex
  1287  0957 88                 	dey
  1288  0958 b73a               	lda [mondump],y
  1289  095a 20ed06             	jsr prhex
  1290  095d 88                 	dey
  1291  095e b73a               	lda [mondump],y
  1292  0960 4ced06             	jmp prhex
  1293                          amod11
  1294  0963 a00300             	ldy #$0003
  1295  0966 842a               	sty scratch2			;number of bytes to bump offset
  1296  0968 a00200             	ldy #$0002
  1297  096b b73a               	lda [mondump],y
  1298  096d eb                 	xba
  1299  096e 88                 	dey
  1300  096f b73a               	lda [mondump],y
  1301  0971 8014               	bra amod8nosign
  1302                          amod8
  1303  0973 a00200             	ldy #$0002
  1304  0976 842a               	sty scratch2
  1305  0978 a900               	lda #$00
  1306  097a eb                 	xba						;clear high byte of A
  1307                          amod8a
  1308  097b a00100             	ldy #$0001
  1309  097e b73a               	lda [mondump],y			;get rel byte
  1310  0980 1005               	bpl amod8nosign
  1311  0982 48                 	pha
  1312  0983 a9ff               	lda #$ff
  1313  0985 eb                 	xba						;sign extend if negative
  1314  0986 68                 	pla
  1315                          amod8nosign
  1316  0987 c230               	rep #$30
  1317                          	!al
  1318  0989 18                 	clc
  1319  098a 653a               	adc mondump				;add to our current disassembly address
  1320  098c 18                 	clc
  1321  098d 652a               	adc scratch2			;add offset for instruction size
  1322  098f aa                 	tax
  1323  0990 e220               	sep #$20
  1324                          	!as
  1325  0992 a924               	lda #'$'
  1326  0994 8f12fc1b           	sta IO_CON_CHAROUT
  1327  0998 8f13fc1b           	sta IO_CON_REGISTER
  1328  099c 20e306             	jsr prhex16
  1329  099f 60                 	rts
  1330                          amod9
  1331  09a0 a928               	lda #'('
  1332  09a2 8f12fc1b           	sta IO_CON_CHAROUT
  1333  09a6 8f13fc1b           	sta IO_CON_REGISTER
  1334  09aa a924               	lda #'$'
  1335  09ac 8f12fc1b           	sta IO_CON_CHAROUT
  1336  09b0 8f13fc1b           	sta IO_CON_REGISTER
  1337  09b4 a00100             	ldy #$0001
  1338  09b7 b73a               	lda [mondump],y
  1339  09b9 20ed06             	jsr prhex
  1340  09bc a929               	lda #')'
  1341  09be 8f12fc1b           	sta IO_CON_CHAROUT
  1342  09c2 8f13fc1b           	sta IO_CON_REGISTER
  1343  09c6 a92c               	lda #','
  1344  09c8 8f12fc1b           	sta IO_CON_CHAROUT
  1345  09cc 8f13fc1b           	sta IO_CON_REGISTER
  1346  09d0 a959               	lda #'Y'
  1347  09d2 8f12fc1b           	sta IO_CON_CHAROUT
  1348  09d6 8f13fc1b           	sta IO_CON_REGISTER
  1349  09da 60                 	rts
  1350                          amoda
  1351  09db a928               	lda #'('
  1352  09dd 8f12fc1b           	sta IO_CON_CHAROUT
  1353  09e1 8f13fc1b           	sta IO_CON_REGISTER
  1354  09e5 a924               	lda #'$'
  1355  09e7 8f12fc1b           	sta IO_CON_CHAROUT
  1356  09eb 8f13fc1b           	sta IO_CON_REGISTER
  1357  09ef a00100             	ldy #$0001
  1358  09f2 b73a               	lda [mondump],y
  1359  09f4 20ed06             	jsr prhex
  1360  09f7 a929               	lda #')'
  1361  09f9 8f12fc1b           	sta IO_CON_CHAROUT
  1362  09fd 8f13fc1b           	sta IO_CON_REGISTER
  1363  0a01 60                 	rts
  1364                          amodb
  1365  0a02 a928               	lda #'('
  1366  0a04 8f12fc1b           	sta IO_CON_CHAROUT
  1367  0a08 8f13fc1b           	sta IO_CON_REGISTER
  1368  0a0c a924               	lda #'$'
  1369  0a0e 8f12fc1b           	sta IO_CON_CHAROUT
  1370  0a12 8f13fc1b           	sta IO_CON_REGISTER
  1371  0a16 a00100             	ldy #$0001
  1372  0a19 b73a               	lda [mondump],y
  1373  0a1b 20ed06             	jsr prhex
  1374  0a1e a92c               	lda #','
  1375  0a20 8f12fc1b           	sta IO_CON_CHAROUT
  1376  0a24 8f13fc1b           	sta IO_CON_REGISTER
  1377  0a28 a953               	lda #'S'
  1378  0a2a 8f12fc1b           	sta IO_CON_CHAROUT
  1379  0a2e 8f13fc1b           	sta IO_CON_REGISTER
  1380  0a32 a929               	lda #')'
  1381  0a34 8f12fc1b           	sta IO_CON_CHAROUT
  1382  0a38 8f13fc1b           	sta IO_CON_REGISTER
  1383  0a3c a92c               	lda #','
  1384  0a3e 8f12fc1b           	sta IO_CON_CHAROUT
  1385  0a42 8f13fc1b           	sta IO_CON_REGISTER
  1386  0a46 a959               	lda #'Y'
  1387  0a48 8f12fc1b           	sta IO_CON_CHAROUT
  1388  0a4c 8f13fc1b           	sta IO_CON_REGISTER
  1389  0a50 60                 	rts
  1390                          amodc
  1391  0a51 a924               	lda #'$'
  1392  0a53 8f12fc1b           	sta IO_CON_CHAROUT
  1393  0a57 8f13fc1b           	sta IO_CON_REGISTER
  1394  0a5b a00100             	ldy #$0001
  1395  0a5e b73a               	lda [mondump],y
  1396  0a60 20ed06             	jsr prhex
  1397  0a63 a92c               	lda #','
  1398  0a65 8f12fc1b           	sta IO_CON_CHAROUT
  1399  0a69 8f13fc1b           	sta IO_CON_REGISTER
  1400  0a6d a958               	lda #'X'
  1401  0a6f 8f12fc1b           	sta IO_CON_CHAROUT
  1402  0a73 8f13fc1b           	sta IO_CON_REGISTER
  1403  0a77 60                 	rts
  1404                          amodd
  1405  0a78 a95b               	lda #'['
  1406  0a7a 8f12fc1b           	sta IO_CON_CHAROUT
  1407  0a7e 8f13fc1b           	sta IO_CON_REGISTER
  1408  0a82 a924               	lda #'$'
  1409  0a84 8f12fc1b           	sta IO_CON_CHAROUT
  1410  0a88 8f13fc1b           	sta IO_CON_REGISTER
  1411  0a8c a00100             	ldy #$0001
  1412  0a8f b73a               	lda [mondump],y
  1413  0a91 20ed06             	jsr prhex
  1414  0a94 a95d               	lda #']'
  1415  0a96 8f12fc1b           	sta IO_CON_CHAROUT
  1416  0a9a 8f13fc1b           	sta IO_CON_REGISTER
  1417  0a9e a92c               	lda #','
  1418  0aa0 8f12fc1b           	sta IO_CON_CHAROUT
  1419  0aa4 8f13fc1b           	sta IO_CON_REGISTER
  1420  0aa8 a959               	lda #'Y'
  1421  0aaa 8f12fc1b           	sta IO_CON_CHAROUT
  1422  0aae 8f13fc1b           	sta IO_CON_REGISTER
  1423  0ab2 60                 	rts
  1424                          amode
  1425  0ab3 a924               	lda #'$'
  1426  0ab5 8f12fc1b           	sta IO_CON_CHAROUT
  1427  0ab9 8f13fc1b           	sta IO_CON_REGISTER
  1428  0abd a00200             	ldy #$0002
  1429  0ac0 b73a               	lda [mondump],y
  1430  0ac2 20ed06             	jsr prhex
  1431  0ac5 88                 	dey
  1432  0ac6 b73a               	lda [mondump],y
  1433  0ac8 20ed06             	jsr prhex
  1434  0acb a92c               	lda #','
  1435  0acd 8f12fc1b           	sta IO_CON_CHAROUT
  1436  0ad1 8f13fc1b           	sta IO_CON_REGISTER
  1437  0ad5 a958               	lda #'X'
  1438  0ad7 8f12fc1b           	sta IO_CON_CHAROUT
  1439  0adb 8f13fc1b           	sta IO_CON_REGISTER
  1440  0adf 60                 	rts
  1441                          amodf
  1442  0ae0 a924               	lda #'$'
  1443  0ae2 8f12fc1b           	sta IO_CON_CHAROUT
  1444  0ae6 8f13fc1b           	sta IO_CON_REGISTER
  1445  0aea a00200             	ldy #$0002
  1446  0aed b73a               	lda [mondump],y
  1447  0aef 20ed06             	jsr prhex
  1448  0af2 88                 	dey
  1449  0af3 b73a               	lda [mondump],y
  1450  0af5 20ed06             	jsr prhex
  1451  0af8 a92c               	lda #','
  1452  0afa 8f12fc1b           	sta IO_CON_CHAROUT
  1453  0afe 8f13fc1b           	sta IO_CON_REGISTER
  1454  0b02 a959               	lda #'Y'
  1455  0b04 8f12fc1b           	sta IO_CON_CHAROUT
  1456  0b08 8f13fc1b           	sta IO_CON_REGISTER
  1457  0b0c 60                 	rts
  1458                          amod10
  1459  0b0d a924               	lda #'$'
  1460  0b0f 8f12fc1b           	sta IO_CON_CHAROUT
  1461  0b13 8f13fc1b           	sta IO_CON_REGISTER
  1462  0b17 a00300             	ldy #$0003
  1463  0b1a b73a               	lda [mondump],y
  1464  0b1c 20ed06             	jsr prhex
  1465  0b1f 88                 	dey
  1466  0b20 b73a               	lda [mondump],y
  1467  0b22 20ed06             	jsr prhex
  1468  0b25 88                 	dey
  1469  0b26 b73a               	lda [mondump],y
  1470  0b28 20ed06             	jsr prhex
  1471  0b2b a92c               	lda #','
  1472  0b2d 8f12fc1b           	sta IO_CON_CHAROUT
  1473  0b31 8f13fc1b           	sta IO_CON_REGISTER
  1474  0b35 a958               	lda #'X'
  1475  0b37 8f12fc1b           	sta IO_CON_CHAROUT
  1476  0b3b 8f13fc1b           	sta IO_CON_REGISTER
  1477  0b3f 60                 	rts
  1478                          amod12
  1479  0b40 a928               	lda #'('
  1480  0b42 8f12fc1b           	sta IO_CON_CHAROUT
  1481  0b46 8f13fc1b           	sta IO_CON_REGISTER
  1482  0b4a a924               	lda #'$'
  1483  0b4c 8f12fc1b           	sta IO_CON_CHAROUT
  1484  0b50 8f13fc1b           	sta IO_CON_REGISTER
  1485  0b54 a00200             	ldy #$0002
  1486  0b57 b73a               	lda [mondump],y
  1487  0b59 20ed06             	jsr prhex
  1488  0b5c 88                 	dey
  1489  0b5d b73a               	lda [mondump],y
  1490  0b5f 20ed06             	jsr prhex
  1491  0b62 a929               	lda #')'
  1492  0b64 8f12fc1b           	sta IO_CON_CHAROUT
  1493  0b68 8f13fc1b           	sta IO_CON_REGISTER
  1494  0b6c 60                 	rts
  1495                          amod13
  1496  0b6d a928               	lda #'('
  1497  0b6f 8f12fc1b           	sta IO_CON_CHAROUT
  1498  0b73 8f13fc1b           	sta IO_CON_REGISTER
  1499  0b77 a924               	lda #'$'
  1500  0b79 8f12fc1b           	sta IO_CON_CHAROUT
  1501  0b7d 8f13fc1b           	sta IO_CON_REGISTER
  1502  0b81 a00200             	ldy #$0002
  1503  0b84 b73a               	lda [mondump],y
  1504  0b86 20ed06             	jsr prhex
  1505  0b89 88                 	dey
  1506  0b8a b73a               	lda [mondump],y
  1507  0b8c 20ed06             	jsr prhex
  1508  0b8f a92c               	lda #','
  1509  0b91 8f12fc1b           	sta IO_CON_CHAROUT
  1510  0b95 8f13fc1b           	sta IO_CON_REGISTER
  1511  0b99 a958               	lda #'X'
  1512  0b9b 8f12fc1b           	sta IO_CON_CHAROUT
  1513  0b9f 8f13fc1b           	sta IO_CON_REGISTER
  1514  0ba3 a929               	lda #')'
  1515  0ba5 8f12fc1b           	sta IO_CON_CHAROUT
  1516  0ba9 8f13fc1b           	sta IO_CON_REGISTER
  1517  0bad 60                 	rts
  1518                          amod14
  1519  0bae a924               	lda #'$'
  1520  0bb0 8f12fc1b           	sta IO_CON_CHAROUT
  1521  0bb4 8f13fc1b           	sta IO_CON_REGISTER
  1522  0bb8 a00100             	ldy #$0001
  1523  0bbb b73a               	lda [mondump],y
  1524  0bbd 20ed06             	jsr prhex
  1525  0bc0 a92c               	lda #','
  1526  0bc2 8f12fc1b           	sta IO_CON_CHAROUT
  1527  0bc6 8f13fc1b           	sta IO_CON_REGISTER
  1528  0bca a959               	lda #'Y'
  1529  0bcc 8f12fc1b           	sta IO_CON_CHAROUT
  1530  0bd0 8f13fc1b           	sta IO_CON_REGISTER
  1531  0bd4 60                 	rts
  1532                          	
  1533                          						;test branches for disassembly purposes..
  1534  0bd5 70d7               	bvs amod14
  1535  0bd7 7010               	bvs is816
  1536  0bd9 7092               	bvs amod13
  1537  0bdb 703d               	bvs listamod
  1538  0bdd 6260ff             	per amod12
  1539  0be0 620600             	per is816
  1540  0be3 6227ff             	per amod10
  1541  0be6 623100             	per listamod
  1542                          	
  1543                          	!zone is816
  1544                          is816
  1545  0be9 48                 	pha
  1546  0bea 291f               	and #$1f
  1547  0bec c909               	cmp #$09				;09, 29, 49, etc?
  1548  0bee d006               	bne .testx
  1549  0bf0 242d               	bit alarge				;16 bit?
  1550  0bf2 3020               	bmi .is16
  1551  0bf4 1018               	bpl .is8
  1552                          .testx
  1553  0bf6 68                 	pla
  1554  0bf7 48                 	pha
  1555  0bf8 c9a0               	cmp #$a0
  1556  0bfa f00e               	beq .isx
  1557  0bfc c9a2               	cmp #$a2
  1558  0bfe f00a               	beq .isx
  1559  0c00 c9c0               	cmp #$c0
  1560  0c02 f006               	beq .isx
  1561  0c04 c9e0               	cmp #$e0
  1562  0c06 f002               	beq .isx
  1563  0c08 68                 	pla						;made it here, not an accumulator or index instruction
  1564  0c09 60                 	rts
  1565                          .isx
  1566  0c0a 242e               	bit xlarge
  1567  0c0c 3006               	bmi .is16				;or else fall thru
  1568                          .is8
  1569  0c0e a902               	lda #$2
  1570  0c10 852f               	sta scratch1
  1571  0c12 68                 	pla
  1572  0c13 60                 	rts
  1573                          .is16
  1574  0c14 a903               	lda #$3
  1575  0c16 852f               	sta scratch1
  1576  0c18 68                 	pla
  1577  0c19 60                 	rts
  1578                          	
  1579                          listamod
  1580  0c1a 7008               	!16 amod0			;$xx
  1581  0c1c 8308               	!16 amod1			;($xx,X)
  1582  0c1e be08               	!16 amod2			;x,S
  1583  0c20 db08               	!16 amod3			;[$xx]
  1584  0c22 0109               	!16 amod4			;implied
  1585  0c24 0209               	!16 amod5			;#$xx (or #$yyxx)
  1586  0c26 2d09               	!16 amod6			;$yyxx
  1587  0c28 4509               	!16 amod7			;$zzyyxx
  1588  0c2a 7309               	!16 amod8			;rel8
  1589  0c2c a009               	!16 amod9			;($xx),Y
  1590  0c2e db09               	!16 amoda			;($xx)
  1591  0c30 020a               	!16 amodb			;(xx,S),Y
  1592  0c32 510a               	!16 amodc			;$xx,X
  1593  0c34 780a               	!16 amodd			;[$xx],Y
  1594  0c36 b30a               	!16 amode			;$yyxx,X
  1595  0c38 e00a               	!16 amodf			;$yyxx,Y
  1596  0c3a 0d0b               	!16 amod10			;$zzyyxx,X
  1597  0c3c 6309               	!16 amod11			;rel16
  1598  0c3e 400b               	!16 amod12			;($yyxx)
  1599  0c40 6d0b               	!16 amod13			;($yyxx,X)
  1600  0c42 ae0b               	!16 amod14			;$xx,Y
  1601  0c44 620f               	!16 amod15			;[$yyxx]
  1602  0c46 7f0f               	!16 amod16			;$ss,$dd (MVN/MVP: source bank, destination bank)
  1603                          	
  1604                          mnemlenmode
  1605  0c48 40                 	!byte %01000000		;00 brk 2/$xx
  1606  0c49 41                 	!byte %01000001		;01 ora 2/($xx,x)
  1607  0c4a 40                 	!byte %01000000		;02 cop 2/$xx
  1608  0c4b 42                 	!byte %01000010		;03 ora 2/x,s
  1609  0c4c 40                 	!byte %01000000		;04 tsb 2/$xx
  1610  0c4d 40                 	!byte %01000000		;05 ora 2/$xx
  1611  0c4e 40                 	!byte %01000000		;06 asl 2/$xx
  1612  0c4f 43                 	!byte %01000011		;07 ora 2/[$xx]
  1613  0c50 24                 	!byte %00100100		;08 php 1
  1614  0c51 45                 	!byte %01000101		;09 ora 2/#imm
  1615  0c52 24                 	!byte %00100100		;0a asl 1
  1616  0c53 24                 	!byte %00100100		;0b phd 1
  1617  0c54 66                 	!byte %01100110		;0c tsb 3/$yyxx
  1618  0c55 66                 	!byte %01100110		;0d ora 3/$yyxx
  1619  0c56 66                 	!byte %01100110		;0e asl 3/$yyxx
  1620  0c57 87                 	!byte %10000111		;0f ora 4/$zzyyxx
  1621  0c58 48                 	!byte %01001000		;10 bpl 2/rel8
  1622  0c59 49                 	!byte %01001001		;11 ora 2/($xx),Y
  1623  0c5a 4a                 	!byte %01001010		;12 ora 2/($xx)
  1624  0c5b 4b                 	!byte %01001011		;13 ora 2/(x,s),Y
  1625  0c5c 40                 	!byte %01000000		;14 trb 2/$xx
  1626  0c5d 4c                 	!byte %01001100		;15 ora 2/$xx,X
  1627  0c5e 4c                 	!byte %01001100		;16 asl 2/$xx,X
  1628  0c5f 4d                 	!byte %01001101		;17 ora 2/[$xx],Y
  1629  0c60 24                 	!byte %00100100		;18 clc 1
  1630  0c61 6f                 	!byte %01101111		;19 ora 3/$yyxx,Y
  1631  0c62 24                 	!byte %00100100		;1a inc 1
  1632  0c63 24                 	!byte %00100100		;1b tcs 1
  1633  0c64 66                 	!byte %01100110		;1c trb 3/$yyxx
  1634  0c65 6e                 	!byte %01101110		;1d ora 3/$yyxx,X
  1635  0c66 6e                 	!byte %01101110		;1e asl 3/$yyxx,X
  1636  0c67 90                 	!byte %10010000		;1f ora 4/$zzyyxx,X
  1637  0c68 66                 	!byte %01100110		;20 jsr 3/$yyxx
  1638  0c69 41                 	!byte %01000001		;21 and 2/($xx,x)
  1639  0c6a 87                 	!byte %10000111		;22 jsl 4/$zzyyxx
  1640  0c6b 42                 	!byte %01000010		;23 and 2/x,s
  1641  0c6c 40                 	!byte %01000000		;24 bit 2/$xx
  1642  0c6d 40                 	!byte %01000000		;25 and 2/$xx
  1643  0c6e 40                 	!byte %01000000		;26 rol 2/$xx
  1644  0c6f 43                 	!byte %01000011		;27 and 2/[$xx]
  1645  0c70 24                 	!byte %00100100		;28 plp 1
  1646  0c71 45                 	!byte %01000101		;29 and 2/#imm
  1647  0c72 24                 	!byte %00100100		;2a rol 1
  1648  0c73 24                 	!byte %00100100		;2b pld 1
  1649  0c74 66                 	!byte %01100110		;2c bit 3/$yyxx
  1650  0c75 66                 	!byte %01100110		;2d and 3/$yyxx
  1651  0c76 66                 	!byte %01100110		;2e rol 3/$yyxx
  1652  0c77 87                 	!byte %10000111		;2f and 4/$zzyyxx
  1653  0c78 48                 	!byte %01001000		;30 bmi 2/rel8
  1654  0c79 49                 	!byte %01001001		;31 and 2/($xx),Y
  1655  0c7a 4a                 	!byte %01001010		;32 and 2/($xx)
  1656  0c7b 4b                 	!byte %01001011		;33 and 2/(x,s),Y
  1657  0c7c 4c                 	!byte %01001100		;34 bit 2/$xx,X
  1658  0c7d 4c                 	!byte %01001100		;35 and 2/$xx,X
  1659  0c7e 4c                 	!byte %01001100		;36 rol 2/$xx,X
  1660  0c7f 4d                 	!byte %01001101		;37 and 2/[$xx],Y
  1661  0c80 24                 	!byte %00100100		;38 sec 1
  1662  0c81 6f                 	!byte %01101111		;39 and 3/$yyxx,Y
  1663  0c82 24                 	!byte %00100100		;3a dec 1
  1664  0c83 24                 	!byte %00100100		;3b tsc 1
  1665  0c84 6e                 	!byte %01101110		;3c bit 3/$yyxx,X
  1666  0c85 6e                 	!byte %01101110		;3d and 3/$yyxx,X
  1667  0c86 6e                 	!byte %01101110		;3e rol 3/$yyxx,X
  1668  0c87 90                 	!byte %10010000		;3f and 4/$zzyyxx,X
  1669  0c88 24                 	!byte %00100100		;40 rti 1
  1670  0c89 41                 	!byte %01000001		;41 eor 2/($xx,x)
  1671  0c8a 40                 	!byte %01000000		;42 wdm 2/$00
  1672  0c8b 42                 	!byte %01000010		;43 eor 2/x,s
  1673  0c8c 76                 	!byte %01110110		;44 mvp 3/$ss,$dd
  1674  0c8d 40                 	!byte %01000000		;45 eor 2/$xx
  1675  0c8e 40                 	!byte %01000000		;46 lsr 2/$xx
  1676  0c8f 43                 	!byte %01000011		;47 eor 2/[$xx]
  1677  0c90 24                 	!byte %00100100		;48 pha 1
  1678  0c91 45                 	!byte %01000101		;49 eor 2/#imm
  1679  0c92 24                 	!byte %00100100		;4a lsr 1
  1680  0c93 24                 	!byte %00100100		;4b phk 1
  1681  0c94 66                 	!byte %01100110		;4c jmp 3/$yyxx
  1682  0c95 66                 	!byte %01100110		;4d eor 3/$yyxx
  1683  0c96 66                 	!byte %01100110		;4e lsr 3/$yyxx
  1684  0c97 87                 	!byte %10000111		;4f eor 4/$zzyyxx
  1685  0c98 48                 	!byte %01001000		;50 bvc 2/rel8
  1686  0c99 49                 	!byte %01001001		;51 eor 2/($xx),Y
  1687  0c9a 4a                 	!byte %01001010		;52 eor 2/($xx)
  1688  0c9b 4b                 	!byte %01001011		;53 eor 2/(x,s),Y
  1689  0c9c 76                 	!byte %01110110		;54 mvn 3/$ss,$dd
  1690  0c9d 4c                 	!byte %01001100		;55 eor 2/$xx,X
  1691  0c9e 4c                 	!byte %01001100		;56 lsr 2/$xx,X
  1692  0c9f 4d                 	!byte %01001101		;57 eor 2/[$xx],Y
  1693  0ca0 24                 	!byte %00100100		;58 cli 1
  1694  0ca1 6f                 	!byte %01101111		;59 eor 3/$yyxx,Y
  1695  0ca2 24                 	!byte %00100100		;5a phy 1
  1696  0ca3 24                 	!byte %00100100		;5b tcd 1
  1697  0ca4 87                 	!byte %10000111		;5c jml 4/$zzyyxx
  1698  0ca5 6e                 	!byte %01101110		;5d eor 3/$yyxx,X
  1699  0ca6 6e                 	!byte %01101110		;5e lsr 3/$yyxx,X
  1700  0ca7 90                 	!byte %10010000		;5f eor 4/$zzyyxx,X
  1701  0ca8 24                 	!byte %00100100		;60 rts
  1702  0ca9 41                 	!byte %01000001		;61 adc 2/($xx,x)
  1703  0caa 71                 	!byte %01110001		;62 per 3/rel16
  1704  0cab 42                 	!byte %01000010		;63 adc 2/x,s
  1705  0cac 40                 	!byte %01000000		;64 stz 2/$xx
  1706  0cad 40                 	!byte %01000000		;65 adc 2/$xx
  1707  0cae 40                 	!byte %01000000		;66 ror 2/$xx
  1708  0caf 43                 	!byte %01000011		;67 adc 2/[$xx]
  1709  0cb0 24                 	!byte %00100100		;68 pla 1
  1710  0cb1 45                 	!byte %01000101		;69 adc 2/#imm
  1711  0cb2 24                 	!byte %00100100		;6a ror 1
  1712  0cb3 24                 	!byte %00100100		;6b rtl 1
  1713  0cb4 72                 	!byte %01110010		;6c jmp 3/($yyxx)
  1714  0cb5 66                 	!byte %01100110		;6d adc 3/$yyxx
  1715  0cb6 66                 	!byte %01100110		;6e ror 3/$yyxx
  1716  0cb7 87                 	!byte %10000111		;6f adc 4/$zzyyxx
  1717  0cb8 48                 	!byte %01001000		;70 bvs 2/rel8
  1718  0cb9 49                 	!byte %01001001		;71 adc 2/($xx),Y
  1719  0cba 4a                 	!byte %01001010		;72 adc 2/($xx)
  1720  0cbb 4b                 	!byte %01001011		;73 adc 2/(x,s),Y
  1721  0cbc 4c                 	!byte %01001100		;74 stz 2/$xx,X
  1722  0cbd 4c                 	!byte %01001100		;75 adc 2/$xx,X
  1723  0cbe 4c                 	!byte %01001100		;76 ror 2/$xx,X
  1724  0cbf 4d                 	!byte %01001101		;77 adc 2/[$xx],Y
  1725  0cc0 24                 	!byte %00100100		;78 sei 1
  1726  0cc1 6f                 	!byte %01101111		;79 adc 3/$yyxx,Y
  1727  0cc2 24                 	!byte %00100100		;7a ply 1
  1728  0cc3 24                 	!byte %00100100		;7b tdc 1
  1729  0cc4 73                 	!byte %01110011		;7c jmp 3/($yyxx,X)
  1730  0cc5 6e                 	!byte %01101110		;7d adc 3/$yyxx,X
  1731  0cc6 6e                 	!byte %01101110		;7e lsr 3/$yyxx,X
  1732  0cc7 90                 	!byte %10010000		;7f adc 4/$zzyyxx,X
  1733  0cc8 48                 	!byte %01001000		;80 bra 2/rel8
  1734  0cc9 41                 	!byte %01000001		;81 sta 2/($xx,x)
  1735  0cca 71                 	!byte %01110001		;82 brl 3/rel16
  1736  0ccb 42                 	!byte %01000010		;83 sta 2/x,s
  1737  0ccc 40                 	!byte %01000000		;84 sty 2/$xx
  1738  0ccd 40                 	!byte %01000000		;85 sta 2/$xx
  1739  0cce 40                 	!byte %01000000		;86 stx 2/$xx
  1740  0ccf 43                 	!byte %01000011		;87 sta 2/[$xx]
  1741  0cd0 24                 	!byte %00100100		;88 dey 1
  1742  0cd1 45                 	!byte %01000101		;89 bit 2/#imm
  1743  0cd2 24                 	!byte %00100100		;8a txa 1
  1744  0cd3 24                 	!byte %00100100		;8b phb 1
  1745  0cd4 66                 	!byte %01100110		;8c sty 3/$yyxx
  1746  0cd5 66                 	!byte %01100110		;8d sta 3/$yyxx
  1747  0cd6 66                 	!byte %01100110		;8e stx 3/$yyxx
  1748  0cd7 87                 	!byte %10000111		;8f sta 4/$zzyyxx
  1749  0cd8 48                 	!byte %01001000		;90 bcc 2/rel8
  1750  0cd9 49                 	!byte %01001001		;91 sta 2/($xx),Y
  1751  0cda 4a                 	!byte %01001010		;92 sta 2/($xx)
  1752  0cdb 4b                 	!byte %01001011		;93 sta 2/(x,s),Y
  1753  0cdc 4c                 	!byte %01001100		;94 sty 2/$xx,X
  1754  0cdd 4c                 	!byte %01001100		;95 sta 2/$xx,X
  1755  0cde 54                 	!byte %01010100		;96 stx 2/$xx,Y
  1756  0cdf 4d                 	!byte %01001101		;97 sta 2/[$xx],Y
  1757  0ce0 24                 	!byte %00100100		;98 txa 1
  1758  0ce1 6f                 	!byte %01101111		;99 sta 3/$yyxx,Y
  1759  0ce2 24                 	!byte %00100100		;9a txs 1
  1760  0ce3 24                 	!byte %00100100		;9b txy 1
  1761  0ce4 66                 	!byte %01100110		;9c stz 3/$yyxx
  1762  0ce5 6e                 	!byte %01101110		;9d sta 3/$yyxx,X
  1763  0ce6 6e                 	!byte %01101110		;9e stz 3/$yyxx,X
  1764  0ce7 90                 	!byte %10010000		;9f sta 4/$zzyyxx,X
  1765  0ce8 45                 	!byte %01000101		;a0 ldy 2/#imm
  1766  0ce9 41                 	!byte %01000001		;a1 lda 2/($xx,x)
  1767  0cea 45                 	!byte %01000101		;a2 ldx 2/#imm
  1768  0ceb 42                 	!byte %01000010		;a3 lda 2/x,s
  1769  0cec 40                 	!byte %01000000		;a4 ldy 2/$xx
  1770  0ced 40                 	!byte %01000000		;a5 sta 2/$xx
  1771  0cee 40                 	!byte %01000000		;a6 ldx 2/$xx
  1772  0cef 43                 	!byte %01000011		;a7 lda 2/[$xx]
  1773  0cf0 24                 	!byte %00100100		;a8 tay 1
  1774  0cf1 45                 	!byte %01000101		;a9 lda 2/#imm
  1775  0cf2 24                 	!byte %00100100		;aa tax 1
  1776  0cf3 24                 	!byte %00100100		;ab plb 1
  1777  0cf4 66                 	!byte %01100110		;ac ldy 3/$yyxx
  1778  0cf5 66                 	!byte %01100110		;ad lda 3/$yyxx
  1779  0cf6 66                 	!byte %01100110		;ae ldx 3/$yyxx
  1780  0cf7 87                 	!byte %10000111		;af lda 4/$zzyyxx
  1781  0cf8 48                 	!byte %01001000		;b0 bcs 2/rel8
  1782  0cf9 49                 	!byte %01001001		;b1 lda 2/($xx),Y
  1783  0cfa 4a                 	!byte %01001010		;b2 lda 2/($xx)
  1784  0cfb 4b                 	!byte %01001011		;b3 lda 2/(x,s),Y
  1785  0cfc 4c                 	!byte %01001100		;b4 ldy 2/$xx,X
  1786  0cfd 4c                 	!byte %01001100		;b5 lda 2/$xx,X
  1787  0cfe 54                 	!byte %01010100		;b6 ldx 2/$xx,Y
  1788  0cff 4d                 	!byte %01001101		;b7 lda 2/[$xx],Y
  1789  0d00 24                 	!byte %00100100		;b8 clv 1
  1790  0d01 6f                 	!byte %01101111		;b9 lda 3/$yyxx,Y
  1791  0d02 24                 	!byte %00100100		;ba tsx 1
  1792  0d03 24                 	!byte %00100100		;bb tyx 1
  1793  0d04 6e                 	!byte %01101110		;bc ldy 3/$yyxx,X
  1794  0d05 6e                 	!byte %01101110		;bd lda 3/$yyxx,X
  1795  0d06 6f                 	!byte %01101111		;be ldx 3/$yyxx,Y
  1796  0d07 90                 	!byte %10010000		;bf lda 4/$zzyyxx,X
  1797  0d08 45                 	!byte %01000101		;c0 cpy 2/#imm
  1798  0d09 41                 	!byte %01000001		;c1 cmp 2/($xx,x)
  1799  0d0a 45                 	!byte %01000101		;c2 rep 2/#imm
  1800  0d0b 42                 	!byte %01000010		;c3 cmp 2/x,s
  1801  0d0c 40                 	!byte %01000000		;c4 cpx 2/$xx
  1802  0d0d 40                 	!byte %01000000		;c5 cmp 2/$xx
  1803  0d0e 40                 	!byte %01000000		;c6 dec 2/$xx
  1804  0d0f 43                 	!byte %01000011		;c7 cmp 2/[$xx]
  1805  0d10 24                 	!byte %00100100		;c8 iny 1
  1806  0d11 45                 	!byte %01000101		;c9 cmp 2/#imm
  1807  0d12 24                 	!byte %00100100		;ca dex 1
  1808  0d13 24                 	!byte %00100100		;cb wai 1
  1809  0d14 66                 	!byte %01100110		;cc cpy 3/$yyxx
  1810  0d15 66                 	!byte %01100110		;cd cmp 3/$yyxx
  1811  0d16 66                 	!byte %01100110		;ce dec 3/$yyxx
  1812  0d17 87                 	!byte %10000111		;cf cmp 4/$zzyyxx
  1813  0d18 48                 	!byte %01001000		;d0 bne 2/rel8
  1814  0d19 49                 	!byte %01001001		;d1 cmp 2/($xx),Y
  1815  0d1a 4a                 	!byte %01001010		;d2 cmp 2/($xx)
  1816  0d1b 4b                 	!byte %01001011		;d3 cmp 2/(x,s),Y
  1817  0d1c 4a                 	!byte %01001010		;d4 pei 2/($xx)
  1818  0d1d 4c                 	!byte %01001100		;d5 cmp 2/$xx,X
  1819  0d1e 4c                 	!byte %01001100		;d6 dec 2/$xx,X
  1820  0d1f 4d                 	!byte %01001101		;d7 cmp 2/[$xx],Y
  1821  0d20 24                 	!byte %00100100		;d8 cld 1
  1822  0d21 6f                 	!byte %01101111		;d9 cmp 3/$yyxx,Y
  1823  0d22 24                 	!byte %00100100		;da phx 1
  1824  0d23 24                 	!byte %00100100		;db stp 1
  1825  0d24 75                 	!byte %01110101		;dc jml 3/[$yyxx]
  1826  0d25 6e                 	!byte %01101110		;dd cmp 3/$yyxx,X
  1827  0d26 6e                 	!byte %01101110		;de dec 3/$yyxx,X
  1828  0d27 90                 	!byte %10010000		;df cmp 4/$zzyyxx,X
  1829  0d28 45                 	!byte %01000101		;e0 cpx 2/#imm
  1830  0d29 41                 	!byte %01000001		;e1 sbc 2/($xx,x)
  1831  0d2a 45                 	!byte %01000101		;e2 sep 2/#imm
  1832  0d2b 42                 	!byte %01000010		;e3 sbc 2/x,s
  1833  0d2c 40                 	!byte %01000000		;e4 cpx 2/$xx
  1834  0d2d 40                 	!byte %01000000		;e5 sbc 2/$xx
  1835  0d2e 40                 	!byte %01000000		;e6 inc 2/$xx
  1836  0d2f 43                 	!byte %01000011		;e7 sbc 2/[$xx]
  1837  0d30 24                 	!byte %00100100		;e8 inx 1
  1838  0d31 45                 	!byte %01000101		;e9 sbc 2/#imm
  1839  0d32 24                 	!byte %00100100		;ea nop 1
  1840  0d33 24                 	!byte %00100100		;eb xba 1
  1841  0d34 66                 	!byte %01100110		;ec cpx 3/$yyxx
  1842  0d35 66                 	!byte %01100110		;ed sbc 3/$yyxx
  1843  0d36 66                 	!byte %01100110		;ee inc 3/$yyxx
  1844  0d37 87                 	!byte %10000111		;ef sbc 4/$zzyyxx
  1845  0d38 48                 	!byte %01001000		;f0 beq 2/rel8
  1846  0d39 49                 	!byte %01001001		;f1 sbc 2/($xx),Y
  1847  0d3a 4a                 	!byte %01001010		;f2 sbc 2/($xx)
  1848  0d3b 4b                 	!byte %01001011		;f3 sbc 2/(x,s),Y
  1849  0d3c 66                 	!byte %01100110		;f4 pea 3/$yyxx
  1850  0d3d 4c                 	!byte %01001100		;f5 sbc 2/$xx,X
  1851  0d3e 4c                 	!byte %01001100		;f6 inc 2/$xx,X
  1852  0d3f 4d                 	!byte %01001101		;f7 sbc 2/[$xx],Y
  1853  0d40 24                 	!byte %00100100		;f8 sed 1
  1854  0d41 6f                 	!byte %01101111		;f9 sbc 3/$yyxx,Y
  1855  0d42 24                 	!byte %00100100		;fa plx 1
  1856  0d43 24                 	!byte %00100100		;fb xce 1
  1857  0d44 73                 	!byte %01110011		;fc jsr 3/($yyxx)
  1858  0d45 6e                 	!byte %01101110		;fd sbc 3/$yyxx,X
  1859  0d46 6e                 	!byte %01101110		;fe inc 3/$yyxx,X
  1860  0d47 90                 	!byte %10010000		;ff sbc 4/$zzyyxx,X
  1861                          mnemlist
  1862  0d48 00                 	!byte $00			;00 brk
  1863  0d49 02                 	!byte $02			;01 ora
  1864  0d4a 01                 	!byte $01			;02 cop
  1865  0d4b 02                 	!byte $02			;03 ora
  1866  0d4c 03                 	!byte $03			;04 tsb
  1867  0d4d 02                 	!byte $02			;05 ora
  1868  0d4e 04                 	!byte $04			;06 asl
  1869  0d4f 02                 	!byte $02			;07 ora
  1870  0d50 05                 	!byte $05			;08 php
  1871  0d51 02                 	!byte $02			;09 ora
  1872  0d52 04                 	!byte $04			;0a asl
  1873  0d53 06                 	!byte $06			;0b phd
  1874  0d54 03                 	!byte $03			;0c tsb
  1875  0d55 02                 	!byte $02			;0d ora
  1876  0d56 04                 	!byte $04			;0e asl
  1877  0d57 02                 	!byte $02			;0f ora
  1878  0d58 07                 	!byte $07			;10 bpl
  1879  0d59 02                 	!byte $02			;11 ora
  1880  0d5a 02                 	!byte $02			;12 ora
  1881  0d5b 02                 	!byte $02			;13 ora
  1882  0d5c 08                 	!byte $08			;14 trb
  1883  0d5d 02                 	!byte $02			;15 ora
  1884  0d5e 04                 	!byte $04			;16 asl
  1885  0d5f 02                 	!byte $02			;17 ora
  1886  0d60 09                 	!byte $09			;18 clc
  1887  0d61 02                 	!byte $02			;19 ora
  1888  0d62 0a                 	!byte $0a			;1a inc
  1889  0d63 0b                 	!byte $0b			;1b tcs
  1890  0d64 08                 	!byte $08			;1c trb
  1891  0d65 02                 	!byte $02			;1d ora
  1892  0d66 04                 	!byte $04			;1e asl
  1893  0d67 02                 	!byte $02			;1f ora
  1894  0d68 0d                 	!byte $0d			;20 jsr
  1895  0d69 0c                 	!byte $0c			;21 and
  1896  0d6a 0e                 	!byte $0e			;22 jsl
  1897  0d6b 0c                 	!byte $0c			;23 and
  1898  0d6c 10                 	!byte $10			;24 bit
  1899  0d6d 0c                 	!byte $0c			;25 and
  1900  0d6e 11                 	!byte $11			;26 rol
  1901  0d6f 0c                 	!byte $0c			;27 and
  1902  0d70 12                 	!byte $12			;28 plp
  1903  0d71 0c                 	!byte $0c			;29 and
  1904  0d72 11                 	!byte $11			;2a rol
  1905  0d73 13                 	!byte $13			;2b pld
  1906  0d74 10                 	!byte $10			;2c bit
  1907  0d75 0c                 	!byte $0c			;2d and
  1908  0d76 11                 	!byte $11			;2e rol
  1909  0d77 0c                 	!byte $0c			;2f and
  1910  0d78 14                 	!byte $14			;30 bmi
  1911  0d79 0c                 	!byte $0c			;31 and
  1912  0d7a 0c                 	!byte $0c			;32 and
  1913  0d7b 0c                 	!byte $0c			;33 and
  1914  0d7c 10                 	!byte $10			;34 bit
  1915  0d7d 0c                 	!byte $0c			;35 and
  1916  0d7e 11                 	!byte $11			;36 rol
  1917  0d7f 0c                 	!byte $0c			;37 and
  1918  0d80 15                 	!byte $15			;38 sec
  1919  0d81 0c                 	!byte $0c			;39 and
  1920  0d82 0f                 	!byte $0f			;3a dec
  1921  0d83 16                 	!byte $16			;3b tsc
  1922  0d84 10                 	!byte $10			;3c bit
  1923  0d85 0c                 	!byte $0c			;3d and
  1924  0d86 11                 	!byte $11			;3e rol
  1925  0d87 0c                 	!byte $0c			;3f and
  1926  0d88 17                 	!byte $17			;40 rti
  1927  0d89 18                 	!byte $18			;41 eor
  1928  0d8a 19                 	!byte $19			;42 wdm
  1929  0d8b 18                 	!byte $18			;43 eor
  1930  0d8c 5c                 	!byte $5c			;44 mvp
  1931  0d8d 18                 	!byte $18			;45 eor
  1932  0d8e 1a                 	!byte $1a			;46 lsr
  1933  0d8f 18                 	!byte $18			;47 eor
  1934  0d90 1b                 	!byte $1b			;48 pha
  1935  0d91 18                 	!byte $18			;49 eor
  1936  0d92 1a                 	!byte $1a			;4a lsr
  1937  0d93 1c                 	!byte $1c			;4b phk
  1938  0d94 1d                 	!byte $1d			;4c jmp
  1939  0d95 18                 	!byte $18			;4d eor
  1940  0d96 1a                 	!byte $1a			;4e lsr
  1941  0d97 18                 	!byte $18			;4f eor
  1942  0d98 1e                 	!byte $1e			;50 bvc
  1943  0d99 18                 	!byte $18			;51 eor
  1944  0d9a 18                 	!byte $18			;52 eor
  1945  0d9b 18                 	!byte $18			;53 eor
  1946  0d9c 5d                 	!byte $5d			;54 mvn
  1947  0d9d 18                 	!byte $18			;55 eor
  1948  0d9e 1a                 	!byte $1a			;56 lsr
  1949  0d9f 18                 	!byte $18			;57 eor
  1950  0da0 1f                 	!byte $1f			;58 cli
  1951  0da1 18                 	!byte $18			;59 eor
  1952  0da2 20                 	!byte $20			;5a phy
  1953  0da3 21                 	!byte $21			;5b tcd
  1954  0da4 22                 	!byte $22			;5c jml
  1955  0da5 18                 	!byte $18			;5d eor
  1956  0da6 1a                 	!byte $1a			;5e lsr
  1957  0da7 18                 	!byte $18			;5f eor
  1958  0da8 23                 	!byte $23			;60 rts
  1959  0da9 24                 	!byte $24			;61 adc
  1960  0daa 25                 	!byte $25			;62 per
  1961  0dab 24                 	!byte $24			;63 adc
  1962  0dac 26                 	!byte $26			;64 stz
  1963  0dad 24                 	!byte $24			;65 adc
  1964  0dae 27                 	!byte $27			;66 ror
  1965  0daf 24                 	!byte $24			;67 adc
  1966  0db0 28                 	!byte $28			;68 pla
  1967  0db1 24                 	!byte $24			;69 adc
  1968  0db2 27                 	!byte $27			;6a ror
  1969  0db3 29                 	!byte $29			;6b rtl
  1970  0db4 1d                 	!byte $1d			;6c jmp
  1971  0db5 24                 	!byte $24			;6d adc
  1972  0db6 27                 	!byte $27			;6e ror
  1973  0db7 24                 	!byte $24			;6f adc
  1974  0db8 2a                 	!byte $2a			;70 bvs
  1975  0db9 24                 	!byte $24			;71 adc
  1976  0dba 24                 	!byte $24			;72 adc
  1977  0dbb 24                 	!byte $24			;73 adc
  1978  0dbc 26                 	!byte $26			;74 stz
  1979  0dbd 24                 	!byte $24			;75 adc
  1980  0dbe 27                 	!byte $27			;76 ror
  1981  0dbf 24                 	!byte $24			;77 adc
  1982  0dc0 2b                 	!byte $2b			;78 sei
  1983  0dc1 24                 	!byte $24			;79 adc
  1984  0dc2 2c                 	!byte $2c			;7a ply
  1985  0dc3 2d                 	!byte $2d			;7b tdc
  1986  0dc4 1d                 	!byte $1d			;7c jmp
  1987  0dc5 24                 	!byte $24			;7d adc
  1988  0dc6 27                 	!byte $27			;7e ror
  1989  0dc7 24                 	!byte $24			;7f adc
  1990  0dc8 2e                 	!byte $2e			;80 bra
  1991  0dc9 2f                 	!byte $2f			;81 sta
  1992  0dca 30                 	!byte $30			;82 brl
  1993  0dcb 2f                 	!byte $2f			;83 sta
  1994  0dcc 31                 	!byte $31			;84 sty
  1995  0dcd 2f                 	!byte $2f			;85 sta
  1996  0dce 32                 	!byte $32			;86 stx
  1997  0dcf 2f                 	!byte $2f			;87 sta
  1998  0dd0 33                 	!byte $33			;88 dey
  1999  0dd1 10                 	!byte $10			;89 bit
  2000  0dd2 34                 	!byte $34			;8a txa
  2001  0dd3 35                 	!byte $35			;8b phb
  2002  0dd4 31                 	!byte $31			;8c sty
  2003  0dd5 2f                 	!byte $2f			;8d sta
  2004  0dd6 32                 	!byte $32			;8e stx
  2005  0dd7 2f                 	!byte $2f			;8f sta
  2006  0dd8 36                 	!byte $36			;90 bcc
  2007  0dd9 2f                 	!byte $2f			;91 sta
  2008  0dda 2f                 	!byte $2f			;92 sta
  2009  0ddb 2f                 	!byte $2f			;93 sta
  2010  0ddc 31                 	!byte $31			;94 sty
  2011  0ddd 2f                 	!byte $2f			;95 sta
  2012  0dde 32                 	!byte $32			;96 stx
  2013  0ddf 2f                 	!byte $2f			;97 sta
  2014  0de0 37                 	!byte $37			;98 tya
  2015  0de1 2f                 	!byte $2f			;99 sta
  2016  0de2 38                 	!byte $38			;9a txs
  2017  0de3 39                 	!byte $39			;9b txy
  2018  0de4 26                 	!byte $26			;9c stz
  2019  0de5 2f                 	!byte $2f			;9d sta
  2020  0de6 26                 	!byte $26			;9e stz
  2021  0de7 2f                 	!byte $2f			;9f sta
  2022  0de8 3c                 	!byte $3c			;a0 ldy
  2023  0de9 3a                 	!byte $3a			;a1 lda
  2024  0dea 3b                 	!byte $3b			;a2 ldx
  2025  0deb 3a                 	!byte $3a			;a3 lda
  2026  0dec 3c                 	!byte $3c			;a4 ldy
  2027  0ded 3a                 	!byte $3a			;a5 lda
  2028  0dee 3b                 	!byte $3b			;a6 ldx
  2029  0def 3a                 	!byte $3a			;a7 lda
  2030  0df0 3d                 	!byte $3d			;a8 tay
  2031  0df1 3a                 	!byte $3a			;a9 lda
  2032  0df2 3e                 	!byte $3e			;aa tax
  2033  0df3 3f                 	!byte $3f			;ab plb
  2034  0df4 3c                 	!byte $3c			;ac ldy
  2035  0df5 3a                 	!byte $3a			;ad lda
  2036  0df6 3b                 	!byte $3b			;ae ldx
  2037  0df7 3a                 	!byte $3a			;af lda
  2038  0df8 40                 	!byte $40			;b0 bcs
  2039  0df9 3a                 	!byte $3a			;b1 lda
  2040  0dfa 3a                 	!byte $3a			;b2 lda
  2041  0dfb 3a                 	!byte $3a			;b3 lda
  2042  0dfc 3c                 	!byte $3c			;b4 ldy
  2043  0dfd 3a                 	!byte $3a			;b5 lda
  2044  0dfe 3b                 	!byte $3b			;b6 ldx
  2045  0dff 3a                 	!byte $3a			;b7 lda
  2046  0e00 41                 	!byte $41			;b8 clv
  2047  0e01 3a                 	!byte $3a			;b9 lda
  2048  0e02 42                 	!byte $42			;ba tsx
  2049  0e03 43                 	!byte $43			;bb tyx
  2050  0e04 3c                 	!byte $3c			;bc ldy
  2051  0e05 3a                 	!byte $3a			;bd lda
  2052  0e06 3b                 	!byte $3b			;be ldx
  2053  0e07 3a                 	!byte $3a			;bf lda
  2054  0e08 46                 	!byte $46			;c0 cpy
  2055  0e09 44                 	!byte $44			;c1 cmp
  2056  0e0a 47                 	!byte $47			;c2 rep
  2057  0e0b 44                 	!byte $44			;c3 cmp
  2058  0e0c 46                 	!byte $46			;c4 cpy
  2059  0e0d 44                 	!byte $44			;c5 cmp
  2060  0e0e 48                 	!byte $48			;c6 dec
  2061  0e0f 44                 	!byte $44			;c7 cmp
  2062  0e10 49                 	!byte $49			;c8 iny
  2063  0e11 44                 	!byte $44			;c9 cmp
  2064  0e12 4a                 	!byte $4a			;ca dex
  2065  0e13 4b                 	!byte $4b			;cb wai
  2066  0e14 46                 	!byte $46			;cc cpy
  2067  0e15 44                 	!byte $44			;cd cmp
  2068  0e16 48                 	!byte $48			;ce dec
  2069  0e17 44                 	!byte $44			;cf cmp
  2070  0e18 4c                 	!byte $4c			;d0 bne
  2071  0e19 44                 	!byte $44			;d1 cmp
  2072  0e1a 44                 	!byte $44			;d2 cmp
  2073  0e1b 44                 	!byte $44			;d3 cmp
  2074  0e1c 4d                 	!byte $4d			;d4 pei
  2075  0e1d 44                 	!byte $44			;d5 cmp
  2076  0e1e 48                 	!byte $48			;d6 dec
  2077  0e1f 44                 	!byte $44			;d7 cmp
  2078  0e20 4e                 	!byte $4e			;d8 cld
  2079  0e21 44                 	!byte $44			;d9 cmp
  2080  0e22 4f                 	!byte $4f			;da phx
  2081  0e23 50                 	!byte $50			;db stp
  2082  0e24 22                 	!byte $22			;dc jml
  2083  0e25 44                 	!byte $44			;dd cmp
  2084  0e26 48                 	!byte $48			;de dec
  2085  0e27 44                 	!byte $44			;df cmp
  2086  0e28 51                 	!byte $51			;e0 cpx
  2087  0e29 45                 	!byte $45			;e1 sbc
  2088  0e2a 52                 	!byte $52			;e2 sep
  2089  0e2b 45                 	!byte $45			;e3 sbc
  2090  0e2c 51                 	!byte $51			;e4 cpx
  2091  0e2d 45                 	!byte $45			;e5 sbc
  2092  0e2e 53                 	!byte $53			;e6 inc
  2093  0e2f 45                 	!byte $45			;e7 sbc
  2094  0e30 54                 	!byte $54			;e8 inx
  2095  0e31 45                 	!byte $45			;e9 sbc
  2096  0e32 55                 	!byte $55			;ea nop
  2097  0e33 56                 	!byte $56			;eb xba
  2098  0e34 51                 	!byte $51			;ec cpx
  2099  0e35 45                 	!byte $45			;ed sbc
  2100  0e36 53                 	!byte $53			;ee inc
  2101  0e37 45                 	!byte $45			;ef sbc
  2102  0e38 57                 	!byte $57			;f0 beq
  2103  0e39 45                 	!byte $45			;f1 sbc
  2104  0e3a 45                 	!byte $45			;f2 sbc
  2105  0e3b 45                 	!byte $45			;f3 sbc
  2106  0e3c 58                 	!byte $58			;f4 pea
  2107  0e3d 45                 	!byte $45			;f5 sbc
  2108  0e3e 53                 	!byte $53			;f6 inc
  2109  0e3f 45                 	!byte $45			;f7 sbc
  2110  0e40 59                 	!byte $59			;f8 sed
  2111  0e41 45                 	!byte $45			;f9 sbc
  2112  0e42 5a                 	!byte $5a			;fa plx
  2113  0e43 5b                 	!byte $5b			;fb xce
  2114  0e44 0d                 	!byte $0d			;fc jsr
  2115  0e45 45                 	!byte $45			;fd sbc
  2116  0e46 53                 	!byte $53			;fe inc
  2117  0e47 45                 	!byte $45			;ff sbc
  2118                          mnems
  2119  0e48 42524b             	!tx "BRK"			;0
  2120  0e4b 434f50             	!tx "COP"			;1
  2121  0e4e 4f5241             	!tx "ORA"			;2
  2122  0e51 545342             	!tx "TSB"			;3
  2123  0e54 41534c             	!tx "ASL"			;4
  2124  0e57 504850             	!tx "PHP"			;5
  2125  0e5a 504844             	!tx "PHD"			;6
  2126  0e5d 42504c             	!tx "BPL"			;7
  2127  0e60 545242             	!tx "TRB"			;8
  2128  0e63 434c43             	!tx "CLC"			;9
  2129  0e66 494e43             	!tx "INC"			;a
  2130  0e69 544353             	!tx "TCS"			;b
  2131  0e6c 414e44             	!tx "AND"			;c
  2132  0e6f 4a5352             	!tx "JSR"			;d
  2133  0e72 4a534c             	!tx "JSL"			;e
  2134  0e75 444543             	!tx "DEC"			;f
  2135  0e78 424954             	!tx "BIT"			;10
  2136  0e7b 524f4c             	!tx "ROL"			;11
  2137  0e7e 504c50             	!tx "PLP"			;12
  2138  0e81 504c44             	!tx "PLD"			;13
  2139  0e84 424d49             	!tx "BMI"			;14
  2140  0e87 534543             	!tx "SEC"			;15
  2141  0e8a 545343             	!tx "TSC"			;16
  2142  0e8d 525449             	!tx "RTI"			;17
  2143  0e90 454f52             	!tx "EOR"			;18
  2144  0e93 57444d             	!tx "WDM"			;19
  2145  0e96 4c5352             	!tx "LSR"			;1a
  2146  0e99 504841             	!tx "PHA"			;1b
  2147  0e9c 50484b             	!tx "PHK"			;1c
  2148  0e9f 4a4d50             	!tx "JMP"			;1d
  2149  0ea2 425643             	!tx "BVC"			;1e
  2150  0ea5 434c49             	!tx "CLI"			;1f
  2151  0ea8 504859             	!tx "PHY"			;20
  2152  0eab 544344             	!tx "TCD"			;21
  2153  0eae 4a4d4c             	!tx "JML"			;22
  2154  0eb1 525453             	!tx "RTS"			;23
  2155  0eb4 414443             	!tx "ADC"			;24
  2156  0eb7 504552             	!tx "PER"			;25
  2157  0eba 53545a             	!tx "STZ"			;26
  2158  0ebd 524f52             	!tx "ROR"			;27
  2159  0ec0 504c41             	!tx "PLA"			;28
  2160  0ec3 52544c             	!tx "RTL"			;29
  2161  0ec6 425653             	!tx "BVS"			;2a
  2162  0ec9 534549             	!tx "SEI"			;2b
  2163  0ecc 504c59             	!tx "PLY"			;2c
  2164  0ecf 544443             	!tx "TDC"			;2d
  2165  0ed2 425241             	!tx "BRA"			;2e
  2166  0ed5 535441             	!tx "STA"			;2f
  2167  0ed8 42524c             	!tx "BRL"			;30
  2168  0edb 535459             	!tx "STY"			;31
  2169  0ede 535458             	!tx "STX"			;32
  2170  0ee1 444559             	!tx "DEY"			;33
  2171  0ee4 545841             	!tx "TXA"			;34
  2172  0ee7 504842             	!tx "PHB"			;35
  2173  0eea 424343             	!tx "BCC"			;36
  2174  0eed 545941             	!tx "TYA"			;37
  2175  0ef0 545853             	!tx "TXS"			;38
  2176  0ef3 545859             	!tx "TXY"			;39
  2177  0ef6 4c4441             	!tx "LDA"			;3a
  2178  0ef9 4c4458             	!tx "LDX"			;3b
  2179  0efc 4c4459             	!tx "LDY"			;3c
  2180  0eff 544159             	!tx "TAY"			;3d
  2181  0f02 544158             	!tx "TAX"			;3e
  2182  0f05 504c42             	!tx "PLB"			;3f
  2183  0f08 424353             	!tx "BCS"			;40
  2184  0f0b 434c56             	!tx "CLV"			;41
  2185  0f0e 545358             	!tx "TSX"			;42
  2186  0f11 545958             	!tx "TYX"			;43
  2187  0f14 434d50             	!tx "CMP"			;44
  2188  0f17 534243             	!tx "SBC"			;45
  2189  0f1a 435059             	!tx "CPY"			;46
  2190  0f1d 524550             	!tx "REP"			;47
  2191  0f20 444543             	!tx "DEC"			;48
  2192  0f23 494e59             	!tx "INY"			;49
  2193  0f26 444558             	!tx "DEX"			;4a
  2194  0f29 574149             	!tx "WAI"			;4b
  2195  0f2c 424e45             	!tx "BNE"			;4c
  2196  0f2f 504549             	!tx "PEI"			;4d
  2197  0f32 434c44             	!tx "CLD"			;4e
  2198  0f35 504858             	!tx "PHX"			;4f
  2199  0f38 535450             	!tx "STP"			;50
  2200  0f3b 435058             	!tx "CPX"			;51
  2201  0f3e 534550             	!tx "SEP"			;52
  2202  0f41 494e43             	!tx "INC"			;53
  2203  0f44 494e58             	!tx "INX"			;54
  2204  0f47 4e4f50             	!tx "NOP"			;55
  2205  0f4a 584241             	!tx "XBA"			;56
  2206  0f4d 424551             	!tx "BEQ"			;57
  2207  0f50 504541             	!tx "PEA"			;58
  2208  0f53 534544             	!tx "SED"			;59
  2209  0f56 504c58             	!tx "PLX"			;5a
  2210  0f59 584345             	!tx "XCE"			;5b
  2211  0f5c 4d5650             	!tx "MVP"			;5c
  2212  0f5f 4d564e             	!tx "MVN"			;5d
  2213                          mnemsend
  2214                          
  2215                          amod15
  2216  0f62 a95b               	lda #'['
  2217  0f64 20a10f             	jsr prch
  2218  0f67 a924               	lda #'$'
  2219  0f69 20a10f             	jsr prch
  2220  0f6c a00200             	ldy #$0002
  2221  0f6f b73a               	lda [mondump],y
  2222  0f71 20ed06             	jsr prhex
  2223  0f74 88                 	dey
  2224  0f75 b73a               	lda [mondump],y
  2225  0f77 20ed06             	jsr prhex
  2226  0f7a a95d               	lda #']'
  2227  0f7c 4ca10f             	jmp prch
  2228                          amod16
  2229  0f7f a924               	lda #'$'
  2230  0f81 20a10f             	jsr prch
  2231  0f84 a00200             	ldy #$0002			;the source bank is the second operand byte
  2232  0f87 b73a               	lda [mondump],y
  2233  0f89 20ed06             	jsr prhex
  2234  0f8c a92c               	lda #','
  2235  0f8e 20a10f             	jsr prch
  2236  0f91 a924               	lda #'$'
  2237  0f93 20a10f             	jsr prch
  2238  0f96 88                 	dey
  2239  0f97 b73a               	lda [mondump],y
  2240  0f99 4ced06             	jmp prhex
  2241                          
  2242                          	!zone prch
  2243                          preq					;print the letter in A, then '='
  2244  0f9c 20a10f             	jsr prch
  2245  0f9f a93d               	lda #'='
  2246                          prch					;print the character in A
  2247  0fa1 8f12fc1b           	sta IO_CON_CHAROUT
  2248  0fa5 8f13fc1b           	sta IO_CON_REGISTER
  2249  0fa9 60                 	rts
  2250                          
  2251                          	!zone gethex24
  2252                          skipsp					;step over spaces in the line
  2253  0faa a737               	lda [parseptr]
  2254  0fac c920               	cmp #' '
  2255  0fae d005               	bne .x
  2256  0fb0 203f00             	jsr parse_getchar
  2257  0fb3 80f5               	bra skipsp
  2258                          .x
  2259  0fb5 60                 	rts
  2260                          
  2261                          expect					;is the character in A next (after spaces)? carry set and taken if so
  2262  0fb6 48                 	pha
  2263  0fb7 20aa0f             	jsr skipsp
  2264  0fba 68                 	pla
  2265  0fbb c737               	cmp [parseptr]
  2266  0fbd d005               	bne .no
  2267  0fbf 203f00             	jsr parse_getchar
  2268  0fc2 38                 	sec
  2269  0fc3 60                 	rts
  2270                          .no
  2271  0fc4 18                 	clc
  2272  0fc5 60                 	rts
  2273                          
  2274                          need					;like expect, but if it isn't there, asmline fails
  2275  0fc6 20b60f             	jsr expect
  2276  0fc9 9007               	bcc fail
  2277  0fcb 60                 	rts
  2278                          needhex					;like gethex24, but if there's no number, asmline fails
  2279  0fcc 20d60f             	jsr gethex24
  2280  0fcf 9001               	bcc fail
  2281  0fd1 60                 	rts
  2282                          fail					;return from asmline (via the caller's caller) with carry clear
  2283  0fd2 68                 	pla
  2284  0fd3 68                 	pla
  2285  0fd4 18                 	clc
  2286  0fd5 60                 	rts
  2287                          
  2288                          gethex24				;a hex number, optionally after a '$', up to 6 digits, into asmval
  2289  0fd6 6410               	stz asmval			;with its digit count in asmdig. carry set if there was one
  2290  0fd8 6411               	stz asmval+1
  2291  0fda 6412               	stz asmval+2
  2292  0fdc 6413               	stz asmdig
  2293  0fde 20aa0f             	jsr skipsp
  2294  0fe1 a737               	lda [parseptr]
  2295  0fe3 c924               	cmp #'$'
  2296  0fe5 d003               	bne .l
  2297  0fe7 203f00             	jsr parse_getchar
  2298                          .l
  2299  0fea a513               	lda asmdig
  2300  0fec c906               	cmp #$06
  2301  0fee f02f               	beq .done
  2302  0ff0 a737               	lda [parseptr]
  2303  0ff2 c930               	cmp #'0'
  2304  0ff4 9029               	bcc .done
  2305  0ff6 c93a               	cmp #'9'+1
  2306  0ff8 900c               	bcc .dig
  2307  0ffa c941               	cmp #'A'
  2308  0ffc 9021               	bcc .done
  2309  0ffe c947               	cmp #'F'+1
  2310  1000 b01d               	bcs .done
  2311  1002 e936               	sbc #'A'-10-1			;(carry is clear)
  2312  1004 8002               	bra .add
  2313                          .dig
  2314  1006 e92f               	sbc #'0'-1			;(carry is clear)
  2315                          .add
  2316  1008 a20400             	ldx #$0004
  2317                          .sh
  2318  100b 0610               	asl asmval
  2319  100d 2611               	rol asmval+1
  2320  100f 2612               	rol asmval+2
  2321  1011 ca                 	dex
  2322  1012 d0f7               	bne .sh
  2323  1014 0510               	ora asmval
  2324  1016 8510               	sta asmval
  2325  1018 e613               	inc asmdig
  2326  101a 203f00             	jsr parse_getchar
  2327  101d 80cb               	bra .l
  2328                          .done
  2329  101f a513               	lda asmdig
  2330  1021 c901               	cmp #$01			;carry set if we got a digit
  2331  1023 60                 	rts
  2332                          
  2333                          setaddr					;mondump = asmval; the bank too if it has more than 4 digits
  2334  1024 a610               	ldx asmval
  2335  1026 863a               	stx mondump
  2336  1028 a513               	lda asmdig
  2337  102a c905               	cmp #$05
  2338  102c 9004               	bcc .sx
  2339  102e a512               	lda asmval+2
  2340  1030 853c               	sta mondump_h
  2341                          .sx
  2342  1032 60                 	rts
  2343                          
  2344                          	!zone gocmd
  2345                          gocmd					;G addr: JSL to addr (in the B bank unless it has 6 digits)
  2346  1033 20d60f             	jsr gethex24
  2347  1036 b003               	bcs .g1
  2348  1038 4cca03             	jmp monerror
  2349                          .g1
  2350  103b a513               	lda asmdig
  2351  103d c905               	cmp #$05
  2352  103f b004               	bcs .g2
  2353  1041 a53c               	lda mondump_h
  2354  1043 8512               	sta asmval+2
  2355                          .g2
  2356  1045 ba                 	tsx					;the program gets a stack in page 1, so it can switch
  2357  1046 8606               	stx gosave_s			;to emulation mode (which puts S there) and still return
  2358  1048 a2ff01             	ldx #$01ff
  2359  104b 9a                 	txs
  2360  104c a512               	lda asmval+2			;the program starts with its own bank as the data bank,
  2361  104e 48                 	pha					;native mode, 8 bit A, 16 bit X/Y, direct page 0
  2362  104f ab                 	plb
  2363  1050 22ae101c           	jsl $1c0000 + .tramp
  2364  1054 08                 	php					;back from the program (by RTL), in whatever mode it left
  2365  1055 18                 	clc
  2366  1056 fb                 	xce					;native again
  2367  1057 c230               	rep #$30
  2368                          	!al
  2369                          	!rl
  2370  1059 48                 	pha
  2371  105a f40000             	pea $0000
  2372  105d 2b                 	pld
  2373  105e 68                 	pla
  2374  105f 8508               	sta gosave_a
  2375  1061 860a               	stx gosave_x
  2376  1063 840c               	sty gosave_y
  2377  1065 e220               	sep #$20
  2378                          	!as
  2379  1067 68                 	pla
  2380  1068 850e               	sta gosave_p
  2381  106a a606               	ldx gosave_s			;the monitor's stack back
  2382  106c 9a                 	txs
  2383  106d d8                 	cld
  2384  106e 4b                 	phk
  2385  106f ab                 	plb
  2386  1070 a941               	lda #'A'
  2387  1072 209c0f             	jsr preq
  2388  1075 a608               	ldx gosave_a
  2389  1077 20e306             	jsr prhex16
  2390  107a a920               	lda #' '
  2391  107c 20a10f             	jsr prch
  2392  107f a958               	lda #'X'
  2393  1081 209c0f             	jsr preq
  2394  1084 a60a               	ldx gosave_x
  2395  1086 20e306             	jsr prhex16
  2396  1089 a920               	lda #' '
  2397  108b 20a10f             	jsr prch
  2398  108e a959               	lda #'Y'
  2399  1090 209c0f             	jsr preq
  2400  1093 a60c               	ldx gosave_y
  2401  1095 20e306             	jsr prhex16
  2402  1098 a920               	lda #' '
  2403  109a 20a10f             	jsr prch
  2404  109d a950               	lda #'P'
  2405  109f 209c0f             	jsr preq
  2406  10a2 a50e               	lda gosave_p
  2407  10a4 20ed06             	jsr prhex
  2408  10a7 8f17fc1b           	sta IO_CON_CR
  2409  10ab 4c3604             	jmp moncmd
  2410                          .tramp
  2411  10ae dc                 	!byte $dc			;jml [asmval]
  2412  10af 1000               	!word asmval
  2413                          
  2414                          	!zone basiccmd
  2415                          monreenter				;back from BASIC: native, D = 0, the monitor's stack and banks
  2416  10b1 18                 	clc
  2417  10b2 fb                 	xce
  2418  10b3 c230               	rep #$30
  2419                          	!al
  2420                          	!rl
  2421  10b5 a90000             	lda #$0000
  2422  10b8 5b                 	tcd
  2423  10b9 a2ffdf             	ldx #$dfff
  2424  10bc 9a                 	txs
  2425  10bd e220               	sep #$20
  2426                          	!as
  2427  10bf 4b                 	phk
  2428  10c0 ab                 	plb
  2429  10c1 201211             	jsr mliinstall
  2430  10c4 4c3604             	jmp moncmd
  2431                          
  2432                          basiccmd				;Z: BASIC cold start, ZW: warm start (keeps the program)
  2433  10c7 a20000             	ldx #$0000
  2434                          .sig
  2435  10ca bd081c             	lda basicbase+8,x		;is it there? "IMLBASIC" at +8
  2436  10cd ddf910             	cmp .sigtxt,x
  2437  10d0 d017               	bne .none
  2438  10d2 e8                 	inx
  2439  10d3 e00800             	cpx #$0008
  2440  10d6 d0f2               	bne .sig
  2441  10d8 20aa0f             	jsr skipsp
  2442  10db a737               	lda [parseptr]
  2443  10dd c957               	cmp #'W'
  2444  10df f004               	beq .warm
  2445  10e1 5c001c1c           	jml $1c0000 + basicbase
  2446                          .warm
  2447  10e5 5c041c1c           	jml $1c0000 + basicbase + 4
  2448                          .none
  2449  10e9 a20111             	ldx #.nobasic
  2450  10ec 863d               	stx dpla
  2451  10ee a91c               	lda #$1c
  2452  10f0 853f               	sta dpla_h
  2453  10f2 22e1161c           	jsl l_prcdpla
  2454  10f6 4c3604             	jmp moncmd
  2455                          .sigtxt
  2456  10f9 494d4c4241534943   	!tx "IMLBASIC"
  2457                          .nobasic
  2458  1101 4e6f204241534943...	!tx "No BASIC loaded"
  2459  1110 0d00               	!byte $0d, $00
  2460                          
  2461                          	!zone mliinstall
  2462                          mliinstall				;point the MLI, FILER and CATALOG vectors ($001010, $001018, $001020)
  2463  1112 08                 	php
  2464  1113 20a711             	jsr edinstall				;at the MLI: its header has "IMLPRDOS" at +8, on a $100 boundary
  2465  1116 c210               	rep #$10			;between BASIC and the end of bank $1C; they're JML header+0, +4
  2466  1118 e220               	sep #$20			;and +22. No MLI: they go to nomli/nofiler. DB = $1C, D = 0
  2467                          	!as
  2468                          	!rl
  2469  111a 642a               	stz scratch2
  2470  111c a91c               	lda #>basicbase
  2471  111e 852b               	sta scratch2_m
  2472  1120 a91c               	lda #$1c
  2473  1122 852c               	sta scratch2_h
  2474                          .look
  2475  1124 a00800             	ldy #$0008
  2476                          .sig
  2477  1127 b72a               	lda [scratch2],y
  2478  1129 d99711             	cmp .sigtxt-8,y
  2479  112c d03b               	bne .next
  2480  112e c8                 	iny
  2481  112f c01000             	cpy #$0010
  2482  1132 d0f3               	bne .sig
  2483  1134 a95c               	lda #$5c			;found: JML header, header+4, header+22
  2484  1136 8f101000           	sta+3 $001010
  2485  113a 8f181000           	sta+3 $001018
  2486  113e 8f201000           	sta+3 $001020
  2487  1142 a91c               	lda #$1c
  2488  1144 8f131000           	sta+3 $001013
  2489  1148 8f1b1000           	sta+3 $00101b
  2490  114c 8f231000           	sta+3 $001023
  2491  1150 c220               	rep #$20
  2492                          	!al
  2493  1152 a52a               	lda scratch2
  2494  1154 8f111000           	sta+3 $001011
  2495  1158 18                 	clc
  2496  1159 690400             	adc #4
  2497  115c 8f191000           	sta+3 $001019
  2498  1160 691200             	adc #18
  2499  1163 8f211000           	sta+3 $001021
  2500  1167 28                 	plp
  2501  1168 60                 	rts
  2502                          	!as
  2503                          .next
  2504  1169 e62b               	inc scratch2_m
  2505  116b d0b7               	bne .look
  2506  116d a95c               	lda #$5c			;not there
  2507  116f 8f101000           	sta+3 $001010
  2508  1173 8f181000           	sta+3 $001018
  2509  1177 8f201000           	sta+3 $001020
  2510  117b a91c               	lda #$1c
  2511  117d 8f131000           	sta+3 $001013
  2512  1181 8f1b1000           	sta+3 $00101b
  2513  1185 8f231000           	sta+3 $001023
  2514  1189 c220               	rep #$20
  2515                          	!al
  2516  118b a9d912             	lda #nomli
  2517  118e 8f111000           	sta+3 $001011
  2518  1192 a9f412             	lda #nofiler
  2519  1195 8f191000           	sta+3 $001019
  2520  1199 8f211000           	sta+3 $001021
  2521  119d 28                 	plp
  2522  119e 60                 	rts
  2523                          	!as
  2524                          .sigtxt
  2525  119f 494d4c5052444f53   	!tx "IMLPRDOS"
  2526                          
  2527                          	!zone edinstall
  2528                          edinstall				;the EDIT vector ($001028): JML $1E0000 if the editor is there
  2529  11a7 08                 	php				;("IMLEDITR" at $1E0008), else JML noedit
  2530  11a8 c210               	rep #$10
  2531  11aa e220               	sep #$20
  2532                          	!as
  2533                          	!rl
  2534  11ac a20000             	ldx #$0000
  2535                          .c
  2536  11af bf08001e           	lda+3 $1e0008,x
  2537  11b3 ddf011             	cmp .sig,x
  2538  11b6 d01f               	bne .no
  2539  11b8 e8                 	inx
  2540  11b9 e00800             	cpx #$0008
  2541  11bc d0f1               	bne .c
  2542  11be a95c               	lda #$5c
  2543  11c0 8f281000           	sta+3 $001028
  2544  11c4 c220               	rep #$20
  2545                          	!al
  2546  11c6 a90000             	lda #$0000
  2547  11c9 8f291000           	sta+3 $001029
  2548  11cd e220               	sep #$20
  2549                          	!as
  2550  11cf a91e               	lda #$1e
  2551  11d1 8f2b1000           	sta+3 $00102b
  2552  11d5 28                 	plp
  2553  11d6 60                 	rts
  2554                          .no
  2555  11d7 a95c               	lda #$5c
  2556  11d9 8f281000           	sta+3 $001028
  2557  11dd c220               	rep #$20
  2558                          	!al
  2559  11df a9a012             	lda #noedit
  2560  11e2 8f291000           	sta+3 $001029
  2561  11e6 e220               	sep #$20
  2562                          	!as
  2563  11e8 a91c               	lda #$1c
  2564  11ea 8f2b1000           	sta+3 $00102b
  2565  11ee 28                 	plp
  2566  11ef 60                 	rts
  2567                          .sig
  2568  11f0 494d4c4544495452   	!tx "IMLEDITR"
  2569                          
  2570                          	!zone sysinstall
  2571                          sysinstall				;the SYS, IRQ and emulation IRQ vectors ($001030, $001038,
  2572  11f8 08                 	php				;$001040): JML $1F0000, $1F0014, $1F0024 if the system ROM is
  2573  11f9 c210               	rep #$10			;there ("IMLSYSTM" at $1F0008), and JSL $1F001C (its reset);
  2574  11fb e220               	sep #$20			;else JML nosys, noirq
  2575                          	!as
  2576                          	!rl
  2577  11fd a20000             	ldx #$0000
  2578                          .c
  2579  1200 bf08001f           	lda+3 $1f0008,x
  2580  1204 dd7f12             	cmp .sig,x
  2581  1207 d041               	bne .no
  2582  1209 e8                 	inx
  2583  120a e00800             	cpx #$0008
  2584  120d d0f1               	bne .c
  2585  120f a95c               	lda #$5c
  2586  1211 8f301000           	sta+3 $001030
  2587  1215 8f381000           	sta+3 $001038
  2588  1219 8f401000           	sta+3 $001040
  2589  121d a91f               	lda #$1f
  2590  121f 8f331000           	sta+3 $001033
  2591  1223 8f3b1000           	sta+3 $00103b
  2592  1227 8f431000           	sta+3 $001043
  2593  122b c220               	rep #$20
  2594                          	!al
  2595  122d a90000             	lda #$0000
  2596  1230 8f311000           	sta+3 $001031
  2597  1234 a91400             	lda #$0014
  2598  1237 8f391000           	sta+3 $001039
  2599  123b a92400             	lda #$0024
  2600  123e 8f411000           	sta+3 $001041
  2601  1242 e220               	sep #$20
  2602                          	!as
  2603  1244 221c001f           	jsl $1f001c
  2604  1248 28                 	plp
  2605  1249 60                 	rts
  2606                          .no
  2607  124a a95c               	lda #$5c
  2608  124c 8f301000           	sta+3 $001030
  2609  1250 8f381000           	sta+3 $001038
  2610  1254 8f401000           	sta+3 $001040
  2611  1258 a91c               	lda #$1c
  2612  125a 8f331000           	sta+3 $001033
  2613  125e 8f3b1000           	sta+3 $00103b
  2614  1262 8f431000           	sta+3 $001043
  2615  1266 c220               	rep #$20
  2616                          	!al
  2617  1268 a98712             	lda #nosys
  2618  126b 8f311000           	sta+3 $001031
  2619  126f a98c12             	lda #noirq
  2620  1272 8f391000           	sta+3 $001039
  2621  1276 a99712             	lda #noirqemu
  2622  1279 8f411000           	sta+3 $001041
  2623  127d 28                 	plp
  2624  127e 60                 	rts
  2625                          .sig
  2626  127f 494d4c535953544d   	!tx "IMLSYSTM"
  2627                          
  2628                          nosys					;the SYS vector without a system ROM: carry set, A = 1
  2629  1287 a90100             	lda #$0001
  2630  128a 38                 	sec
  2631  128b 6b                 	rtl
  2632                          noirq					;the IRQ vectors without one: mouse interrupts off
  2633  128c e220               	sep #$20
  2634                          	!as
  2635  128e 48                 	pha
  2636  128f a900               	lda #$00
  2637  1291 8f07fc1b           	sta+3 $1bfc07
  2638  1295 68                 	pla
  2639  1296 40                 	rti
  2640                          noirqemu
  2641  1297 48                 	pha
  2642  1298 a900               	lda #$00
  2643  129a 8f07fc1b           	sta+3 $1bfc07
  2644  129e 68                 	pla
  2645  129f 40                 	rti
  2646                          
  2647                          noedit					;the EDIT vector without an editor (native mode, any widths; the
  2648  12a0 08                 	php				;registers are kept): skip the 3 inline bytes, say so
  2649  12a1 c230               	rep #$30
  2650                          	!al
  2651                          	!rl
  2652  12a3 48                 	pha
  2653  12a4 da                 	phx
  2654  12a5 5a                 	phy
  2655  12a6 8b                 	phb
  2656  12a7 0b                 	phd
  2657  12a8 a30b               	lda 11,s			;(1 D, 3 B, 4 Y, 6 X, 8 A, 10 P, 11 the return address)
  2658  12aa 18                 	clc
  2659  12ab 690300             	adc #3
  2660  12ae 830b               	sta 11,s
  2661  12b0 f40000             	pea $0000
  2662  12b3 2b                 	pld
  2663  12b4 4b                 	phk
  2664  12b5 ab                 	plb
  2665  12b6 a2ce12             	ldx #.nemsg
  2666  12b9 863d               	stx dpla
  2667  12bb e220               	sep #$20
  2668                          	!as
  2669  12bd a91c               	lda #$1c
  2670  12bf 853f               	sta dpla_h
  2671  12c1 22e1161c           	jsl l_prcdpla
  2672  12c5 c230               	rep #$30
  2673                          	!al
  2674  12c7 2b                 	pld
  2675  12c8 ab                 	plb
  2676  12c9 7a                 	ply
  2677  12ca fa                 	plx
  2678  12cb 68                 	pla
  2679  12cc 28                 	plp
  2680  12cd 6b                 	rtl
  2681                          	!as
  2682                          .nemsg
  2683  12ce 4e6f20656469746f...	!tx "No editor",$0d,0
  2684                          
  2685                          nomli					;the MLI vector without an MLI (any mode): skip the 4 inline bytes,
  2686  12d9 08                 	php				;A = 1 (as wide as A is), carry set
  2687  12da c208               	rep #$08			;(binary arithmetic: PLP gives the caller's D flag back)
  2688  12dc e220               	sep #$20
  2689  12de a302               	lda 2,s
  2690  12e0 18                 	clc
  2691  12e1 6904               	adc #4
  2692  12e3 8302               	sta 2,s
  2693  12e5 a303               	lda 3,s
  2694  12e7 6900               	adc #0
  2695  12e9 8303               	sta 3,s
  2696  12eb 28                 	plp
  2697  12ec aff2121c           	lda+3 $1c0000 + .one
  2698  12f0 38                 	sec
  2699  12f1 6b                 	rtl
  2700                          .one
  2701  12f2 0100               	!word $0001
  2702                          
  2703                          nofiler					;the FILER/CATALOG vectors without an MLI (native mode): "No MLI",
  2704  12f4 08                 	php				;A = 1, carry set
  2705  12f5 c238               	rep #$38
  2706                          	!al
  2707                          	!rl
  2708  12f7 da                 	phx
  2709  12f8 e220               	sep #$20
  2710                          	!as
  2711  12fa a20000             	ldx #$0000
  2712                          .pr
  2713  12fd bf18131c           	lda+3 $1c0000 + .msg,x
  2714  1301 f00b               	beq .done
  2715  1303 8f12fc1b           	sta IO_CON_CHAROUT
  2716  1307 8f13fc1b           	sta IO_CON_REGISTER
  2717  130b e8                 	inx
  2718  130c 80ef               	bra .pr
  2719                          .done
  2720  130e c230               	rep #$30
  2721                          	!al
  2722  1310 fa                 	plx
  2723  1311 28                 	plp
  2724  1312 aff2121c           	lda+3 $1c0000 + .one
  2725  1316 38                 	sec
  2726  1317 6b                 	rtl
  2727                          	!as
  2728                          	!rl
  2729                          .msg
  2730  1318 4e6f204d4c49       	!tx "No MLI"
  2731  131e 0d00               	!byte $0d, $00
  2732                          
  2733                          	!zone widthcmd
  2734                          widthcmd				;W shows the A and X/Y widths the disassembler and assembler use,
  2735  1320 20aa0f             	jsr skipsp			;WA 0/1 and WX 0/1 set them (0 = 8 bit, 1 = 16 bit)
  2736  1323 203f00             	jsr parse_getchar
  2737  1326 c90d               	cmp #$0d
  2738  1328 f02d               	beq .show
  2739  132a a22d00             	ldx #alarge
  2740  132d c941               	cmp #'A'
  2741  132f f00a               	beq .val
  2742  1331 a22e00             	ldx #xlarge
  2743  1334 c958               	cmp #'X'
  2744  1336 f003               	beq .val
  2745                          .err
  2746  1338 4cca03             	jmp monerror
  2747                          .val
  2748  133b da                 	phx
  2749  133c 20d60f             	jsr gethex24
  2750  133f fa                 	plx
  2751  1340 90f6               	bcc .err
  2752  1342 20aa0f             	jsr skipsp
  2753  1345 a737               	lda [parseptr]
  2754  1347 c90d               	cmp #$0d
  2755  1349 d0ed               	bne .err
  2756  134b a510               	lda asmval
  2757  134d f006               	beq .set			;0: 8 bit
  2758  134f c901               	cmp #$01
  2759  1351 d0e5               	bne .err
  2760  1353 a980               	lda #$80			;1: 16 bit
  2761                          .set
  2762  1355 9500               	sta $00,x
  2763                          .show
  2764  1357 a941               	lda #'A'
  2765  1359 209c0f             	jsr preq
  2766  135c a52d               	lda alarge
  2767  135e 207713             	jsr .bits
  2768  1361 a920               	lda #' '
  2769  1363 20a10f             	jsr prch
  2770  1366 a958               	lda #'X'
  2771  1368 209c0f             	jsr preq
  2772  136b a52e               	lda xlarge
  2773  136d 207713             	jsr .bits
  2774  1370 8f17fc1b           	sta IO_CON_CR
  2775  1374 4c3604             	jmp moncmd
  2776                          .bits					;"8" or "16" for the flag in A
  2777  1377 3005               	bmi .b16
  2778  1379 a938               	lda #'8'
  2779  137b 4ca10f             	jmp prch
  2780                          .b16
  2781  137e a931               	lda #'1'
  2782  1380 20a10f             	jsr prch
  2783  1383 a936               	lda #'6'
  2784  1385 4ca10f             	jmp prch
  2785                          
  2786                          	!zone asmcmd
  2787                          asmcmd					;! [addr]: assemble a line at a time, an empty line ends
  2788  1388 20d60f             	jsr gethex24
  2789  138b 9003               	bcc .line
  2790  138d 202410             	jsr setaddr
  2791                          .line
  2792  1390 20de00             	jsr prdumpaddr
  2793  1393 225f161c           	jsl l_getline
  2794  1397 223d161c           	jsl l_ucline
  2795  139b 203500             	jsr parse_setup
  2796  139e 20aa0f             	jsr skipsp
  2797  13a1 a737               	lda [parseptr]
  2798  13a3 c90d               	cmp #$0d
  2799  13a5 d003               	bne .notempty
  2800  13a7 4c3604             	jmp moncmd
  2801                          .notempty
  2802  13aa a637               	ldx parseptr			;"addr:" moves to addr
  2803  13ac 8622               	stx asmsave
  2804  13ae 20d60f             	jsr gethex24
  2805  13b1 9015               	bcc .mnem
  2806  13b3 a93a               	lda #':'
  2807  13b5 20b60f             	jsr expect
  2808  13b8 900e               	bcc .mnem
  2809  13ba 202410             	jsr setaddr
  2810  13bd 20aa0f             	jsr skipsp
  2811  13c0 a737               	lda [parseptr]
  2812  13c2 c90d               	cmp #$0d
  2813  13c4 f0ca               	beq .line
  2814  13c6 8004               	bra .asm
  2815                          .mnem
  2816  13c8 a622               	ldx asmsave
  2817  13ca 8637               	stx parseptr
  2818                          .asm
  2819  13cc 20e013             	jsr asmline
  2820  13cf b0bf               	bcs .line
  2821  13d1 a2da03             	ldx #monsynerr
  2822  13d4 863d               	stx dpla
  2823  13d6 a91c               	lda #$1c
  2824  13d8 853f               	sta dpla_h
  2825  13da 22e1161c           	jsl l_prcdpla
  2826  13de 80b0               	bra .line
  2827                          
  2828                          asmline					;assemble the line at parseptr to mondump, list it, and move on.
  2829  13e0 a20000             	ldx #$0000			;carry clear if it can't be done
  2830                          .mc					;the mnemonic
  2831  13e3 a737               	lda [parseptr]
  2832  13e5 c941               	cmp #'A'
  2833  13e7 903e               	bcc .bad
  2834  13e9 c95b               	cmp #'Z'+1
  2835  13eb b03a               	bcs .bad
  2836  13ed 951a               	sta asmch,x
  2837  13ef 203f00             	jsr parse_getchar
  2838  13f2 e8                 	inx
  2839  13f3 e00300             	cpx #$0003
  2840  13f6 d0eb               	bne .mc
  2841  13f8 a737               	lda [parseptr]
  2842  13fa c920               	cmp #' '
  2843  13fc f004               	beq .mok
  2844  13fe c90d               	cmp #$0d
  2845  1400 d025               	bne .bad
  2846                          .mok
  2847  1402 a20000             	ldx #$0000
  2848  1405 6414               	stz asmmnem
  2849                          .ml
  2850  1407 bd480e             	lda mnems,x
  2851  140a c51a               	cmp asmch
  2852  140c d00e               	bne .mn
  2853  140e bd490e             	lda mnems+1,x
  2854  1411 c51b               	cmp asmch+1
  2855  1413 d007               	bne .mn
  2856  1415 bd4a0e             	lda mnems+2,x
  2857  1418 c51c               	cmp asmch+2
  2858  141a f00d               	beq .operand
  2859                          .mn
  2860  141c e8                 	inx
  2861  141d e8                 	inx
  2862  141e e8                 	inx
  2863  141f e614               	inc asmmnem
  2864  1421 a514               	lda asmmnem
  2865  1423 c95e               	cmp #(mnemsend - mnems) / 3
  2866  1425 d0e0               	bne .ml
  2867                          .bad
  2868  1427 18                 	clc
  2869  1428 60                 	rts
  2870                          .operand				;the operand: work out its shape
  2871  1429 6410               	stz asmval
  2872  142b 6411               	stz asmval+1
  2873  142d 6412               	stz asmval+2
  2874  142f 6413               	stz asmdig
  2875  1431 20aa0f             	jsr skipsp
  2876  1434 a737               	lda [parseptr]
  2877  1436 c90d               	cmp #$0d
  2878  1438 f027               	beq .s0				;none
  2879  143a c941               	cmp #'A'			;"A" on its own is the accumulator
  2880  143c d014               	bne .o2
  2881  143e a637               	ldx parseptr
  2882  1440 8622               	stx asmsave
  2883  1442 203f00             	jsr parse_getchar
  2884  1445 20aa0f             	jsr skipsp
  2885  1448 a737               	lda [parseptr]
  2886  144a c90d               	cmp #$0d
  2887  144c f013               	beq .s0
  2888  144e a622               	ldx asmsave
  2889  1450 8637               	stx parseptr
  2890                          .o2
  2891  1452 a923               	lda #'#'
  2892  1454 20b60f             	jsr expect
  2893  1457 900d               	bcc .o3
  2894  1459 20cc0f             	jsr needhex
  2895  145c a902               	lda #2				;#imm
  2896  145e 82b600             	brl .shape
  2897                          .s0
  2898  1461 a900               	lda #0
  2899  1463 82b100             	brl .shape
  2900                          .o3
  2901  1466 a928               	lda #'('
  2902  1468 20b60f             	jsr expect
  2903  146b 904c               	bcc .o4
  2904  146d 20cc0f             	jsr needhex
  2905  1470 a92c               	lda #','
  2906  1472 20b60f             	jsr expect
  2907  1475 902a               	bcc .o3b
  2908  1477 a958               	lda #'X'
  2909  1479 20b60f             	jsr expect
  2910  147c 900a               	bcc .o3s
  2911  147e a929               	lda #')'
  2912  1480 20c60f             	jsr need
  2913  1483 a906               	lda #6				;(v,X)
  2914  1485 828f00             	brl .shape
  2915                          .o3s
  2916  1488 a953               	lda #'S'
  2917  148a 20c60f             	jsr need
  2918  148d a929               	lda #')'
  2919  148f 20c60f             	jsr need
  2920  1492 a92c               	lda #','
  2921  1494 20c60f             	jsr need
  2922  1497 a959               	lda #'Y'
  2923  1499 20c60f             	jsr need
  2924  149c a90b               	lda #11				;(v,S),Y
  2925  149e 827600             	brl .shape
  2926                          .o3b
  2927  14a1 a929               	lda #')'
  2928  14a3 20c60f             	jsr need
  2929  14a6 a92c               	lda #','
  2930  14a8 20b60f             	jsr expect
  2931  14ab a905               	lda #5				;(v)
  2932  14ad 9068               	bcc .shape
  2933  14af a959               	lda #'Y'
  2934  14b1 20c60f             	jsr need
  2935  14b4 a907               	lda #7				;(v),Y
  2936  14b6 825e00             	brl .shape
  2937                          .o4
  2938  14b9 a95b               	lda #'['
  2939  14bb 20b60f             	jsr expect
  2940  14be 901b               	bcc .o5
  2941  14c0 20cc0f             	jsr needhex
  2942  14c3 a95d               	lda #']'
  2943  14c5 20c60f             	jsr need
  2944  14c8 a92c               	lda #','
  2945  14ca 20b60f             	jsr expect
  2946  14cd a908               	lda #8				;[v]
  2947  14cf 9046               	bcc .shape
  2948  14d1 a959               	lda #'Y'
  2949  14d3 20c60f             	jsr need
  2950  14d6 a909               	lda #9				;[v],Y
  2951  14d8 823c00             	brl .shape
  2952                          .o5
  2953  14db 20cc0f             	jsr needhex
  2954  14de a92c               	lda #','
  2955  14e0 20b60f             	jsr expect
  2956  14e3 a901               	lda #1				;v
  2957  14e5 9030               	bcc .shape
  2958  14e7 a958               	lda #'X'
  2959  14e9 20b60f             	jsr expect
  2960  14ec a903               	lda #3				;v,X
  2961  14ee b027               	bcs .shape
  2962  14f0 a959               	lda #'Y'
  2963  14f2 20b60f             	jsr expect
  2964  14f5 a904               	lda #4				;v,Y
  2965  14f7 b01e               	bcs .shape
  2966  14f9 a953               	lda #'S'
  2967  14fb 20b60f             	jsr expect
  2968  14fe a90a               	lda #10				;v,S
  2969  1500 b015               	bcs .shape
  2970  1502 a513               	lda asmdig			;v,v (MVN/MVP source bank, destination bank)
  2971  1504 c903               	cmp #$03
  2972  1506 b01a               	bcs .bad2
  2973  1508 a510               	lda asmval
  2974  150a 851d               	sta asmval2
  2975  150c 20cc0f             	jsr needhex
  2976  150f a513               	lda asmdig
  2977  1511 c903               	cmp #$03
  2978  1513 b00d               	bcs .bad2
  2979  1515 a90c               	lda #12
  2980                          .shape
  2981  1517 8515               	sta asmshape
  2982  1519 20aa0f             	jsr skipsp			;nothing else on the line
  2983  151c a737               	lda [parseptr]
  2984  151e c90d               	cmp #$0d
  2985  1520 f002               	beq .shok
  2986                          .bad2
  2987  1522 18                 	clc
  2988  1523 60                 	rts
  2989                          .shok
  2990  1524 c230               	rep #$30			;try the shape's addressing modes, smallest first
  2991                          	!al
  2992  1526 a515               	lda asmshape
  2993  1528 29ff00             	and #$00ff
  2994  152b aa                 	tax
  2995  152c e220               	sep #$20
  2996                          	!as
  2997  152e bd0c16             	lda shapetab,x
  2998  1531 c220               	rep #$20
  2999                          	!al
  3000  1533 29ff00             	and #$00ff
  3001  1536 aa                 	tax
  3002  1537 e220               	sep #$20
  3003                          	!as
  3004                          .cand
  3005  1539 bd1916             	lda candlists,x
  3006  153c c9ff               	cmp #$ff
  3007  153e d002               	bne .try
  3008  1540 18                 	clc
  3009  1541 60                 	rts
  3010                          .try
  3011  1542 8517               	sta asmmode
  3012  1544 8618               	stx asmcand
  3013  1546 208d15             	jsr findop
  3014  1549 9005               	bcc .next
  3015  154b 20ad15             	jsr fits
  3016  154e b005               	bcs .emit
  3017                          .next
  3018  1550 a618               	ldx asmcand
  3019  1552 e8                 	inx
  3020  1553 80e4               	bra .cand
  3021                          .emit
  3022  1555 a516               	lda asmop
  3023  1557 873a               	sta [mondump]
  3024  1559 a517               	lda asmmode
  3025  155b c908               	cmp #$08
  3026  155d f00e               	beq .rel
  3027  155f c911               	cmp #$11
  3028  1561 f00a               	beq .rel
  3029  1563 c916               	cmp #$16
  3030  1565 d00a               	bne .bytes
  3031  1567 a51d               	lda asmval2			;MVN/MVP: destination bank, then source bank
  3032  1569 8511               	sta asmval+1
  3033  156b 8004               	bra .bytes
  3034                          .rel
  3035  156d a620               	ldx asmrel
  3036  156f 8610               	stx asmval
  3037                          .bytes
  3038  1571 a51e               	lda asmlen
  3039  1573 3a                 	dec
  3040  1574 f012               	beq .listit
  3041  1576 851f               	sta asmcnt
  3042  1578 a20000             	ldx #$0000
  3043  157b a00100             	ldy #$0001
  3044                          .eb
  3045  157e b510               	lda asmval,x
  3046  1580 973a               	sta [mondump],y
  3047  1582 e8                 	inx
  3048  1583 c8                 	iny
  3049  1584 c61f               	dec asmcnt
  3050  1586 d0f6               	bne .eb
  3051                          .listit
  3052  1588 205e07             	jsr listone			;show it (this moves mondump past it)
  3053  158b 38                 	sec
  3054  158c 60                 	rts
  3055                          
  3056                          findop					;the opcode for asmmnem in asmmode: carry set and asmop if there is one
  3057  158d a20000             	ldx #$0000
  3058                          .fl
  3059  1590 bd480d             	lda mnemlist,x
  3060  1593 c514               	cmp asmmnem
  3061  1595 d009               	bne .fn
  3062  1597 bd480c             	lda mnemlenmode,x
  3063  159a 291f               	and #$1f
  3064  159c c517               	cmp asmmode
  3065  159e f008               	beq .fy
  3066                          .fn
  3067  15a0 e8                 	inx
  3068  15a1 e00001             	cpx #$0100
  3069  15a4 d0ea               	bne .fl
  3070  15a6 18                 	clc
  3071  15a7 60                 	rts
  3072                          .fy
  3073  15a8 8a                 	txa
  3074  15a9 8516               	sta asmop
  3075  15ab 38                 	sec
  3076  15ac 60                 	rts
  3077                          
  3078                          fits					;does the operand fit asmop? carry set if so, and asmlen (and asmrel)
  3079  15ad c220               	rep #$20
  3080                          	!al
  3081  15af a516               	lda asmop
  3082  15b1 29ff00             	and #$00ff
  3083  15b4 aa                 	tax
  3084  15b5 e220               	sep #$20
  3085                          	!as
  3086  15b7 bd480c             	lda mnemlenmode,x
  3087  15ba 4a                 	lsr
  3088  15bb 4a                 	lsr
  3089  15bc 4a                 	lsr
  3090  15bd 4a                 	lsr
  3091  15be 4a                 	lsr
  3092  15bf 852f               	sta scratch1
  3093  15c1 a516               	lda asmop
  3094  15c3 20e90b             	jsr is816			;immediates follow the M and X flags
  3095  15c6 a52f               	lda scratch1
  3096  15c8 851e               	sta asmlen
  3097  15ca a517               	lda asmmode
  3098  15cc c916               	cmp #$16
  3099  15ce f029               	beq .ok				;(MVN/MVP: checked already)
  3100  15d0 c908               	cmp #$08
  3101  15d2 f010               	beq .rel8
  3102  15d4 c911               	cmp #$11
  3103  15d6 f025               	beq .rel16
  3104  15d8 a513               	lda asmdig			;bytes the number needs
  3105  15da 1a                 	inc
  3106  15db 4a                 	lsr
  3107  15dc 851f               	sta asmcnt
  3108  15de a51e               	lda asmlen
  3109  15e0 3a                 	dec
  3110  15e1 c51f               	cmp asmcnt			;carry set if there's room
  3111  15e3 60                 	rts
  3112                          .rel8
  3113  15e4 c220               	rep #$20
  3114                          	!al
  3115  15e6 a510               	lda asmval			;the offset from the next instruction (in this bank)
  3116  15e8 18                 	clc
  3117  15e9 e53a               	sbc mondump			;(minus one more)
  3118  15eb 3a                 	dec
  3119  15ec 8520               	sta asmrel
  3120  15ee 18                 	clc
  3121  15ef 698000             	adc #$0080
  3122  15f2 c90001             	cmp #$0100			;in -128..127?
  3123  15f5 e220               	sep #$20
  3124                          	!as
  3125  15f7 b002               	bcs .no
  3126                          .ok
  3127  15f9 38                 	sec
  3128  15fa 60                 	rts
  3129                          .no
  3130  15fb 18                 	clc
  3131  15fc 60                 	rts
  3132                          .rel16
  3133  15fd c220               	rep #$20
  3134                          	!al
  3135  15ff a510               	lda asmval
  3136  1601 18                 	clc
  3137  1602 e53a               	sbc mondump
  3138  1604 3a                 	dec
  3139  1605 3a                 	dec
  3140  1606 8520               	sta asmrel
  3141  1608 e220               	sep #$20
  3142                          	!as
  3143  160a 38                 	sec
  3144  160b 60                 	rts
  3145                          
  3146                          shapetab				;where each operand shape's addressing modes start in candlists
  3147  160c 0002080a           	!byte .c0 - candlists, .c1 - candlists, .c2 - candlists, .c3 - candlists
  3148  1610 0e111417           	!byte .c4 - candlists, .c5 - candlists, .c6 - candlists, .c7 - candlists
  3149  1614 191c1e20           	!byte .c8 - candlists, .c9 - candlists, .c10 - candlists, .c11 - candlists
  3150  1618 22                 	!byte .c12 - candlists
  3151                          candlists
  3152  1619 04ff               .c0	!byte $04, $ff			;none: implied
  3153  161b 0811000607ff       .c1	!byte $08, $11, $00, $06, $07, $ff	;v: rel8, rel16, $xx, $yyxx, $zzyyxx
  3154  1621 05ff               .c2	!byte $05, $ff			;#v
  3155  1623 0c0e10ff           .c3	!byte $0c, $0e, $10, $ff	;v,X
  3156  1627 140fff             .c4	!byte $14, $0f, $ff		;v,Y
  3157  162a 0a12ff             .c5	!byte $0a, $12, $ff		;(v)
  3158  162d 0113ff             .c6	!byte $01, $13, $ff		;(v,X)
  3159  1630 09ff               .c7	!byte $09, $ff			;(v),Y
  3160  1632 0315ff             .c8	!byte $03, $15, $ff		;[v]
  3161  1635 0dff               .c9	!byte $0d, $ff			;[v],Y
  3162  1637 02ff               .c10	!byte $02, $ff			;v,S
  3163  1639 0bff               .c11	!byte $0b, $ff			;(v,S),Y
  3164  163b 16ff               .c12	!byte $16, $ff			;v,v
  3165                          	
  3166                          	!zone ucline
  3167                          ucline					;convert inbuff at $170400 to upper case
  3168  163d 08                 	php
  3169  163e c210               	rep #$10
  3170  1640 e220               	sep #$20
  3171                          	!as
  3172                          	!rl
  3173  1642 a20000             	ldx #$0000
  3174                          .local2
  3175  1645 bf000417           	lda inbuff,x
  3176  1649 f012               	beq .local4			;hit the zero, so bail
  3177  164b c961               	cmp #'a'
  3178  164d 900b               	bcc .local3			;less then lowercase a, so ignore
  3179  164f c97b               	cmp #'z' + 1		;less than next character after lowercase z?
  3180  1651 b007               	bcs .local3			;greater than or equal, so ignore
  3181  1653 38                 	sec
  3182  1654 e920               	sbc #('z' - 'Z')	;make upper case
  3183  1656 9f000417           	sta inbuff,x
  3184                          .local3
  3185  165a e8                 	inx
  3186  165b 80e8               	bra .local2
  3187                          .local4
  3188  165d 28                 	plp
  3189  165e 6b                 	rtl
  3190                          	
  3191                          	!zone getline
  3192                          getline
  3193  165f 08                 	php
  3194  1660 c210               	rep #$10
  3195  1662 e220               	sep #$20
  3196                          	!as
  3197                          	!rl
  3198  1664 a20000             	ldx #$0000
  3199                          .local2
  3200  1667 af00fc1b           	lda IO_KEYQ_SIZE
  3201  166b f0fa               	beq .local2
  3202  166d af01fc1b           	lda IO_KEYQ_WAITING
  3203  1671 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  3204  1675 c90d               	cmp #$0d			;carriage return yet?
  3205  1677 f01c               	beq .local3
  3206  1679 c908               	cmp #$08			;backspace/back arrow?
  3207  167b f029               	beq .local4
  3208  167d c920               	cmp #$20 			;generally any control character besides what we're specifically looking for?
  3209  167f 90e6               	bcc .local2		 		;yes, so ignore it
  3210  1681 9f000417           	sta inbuff,x 		;any other character, so register it and store it
  3211  1685 8f12fc1b           	sta IO_CON_CHAROUT
  3212  1689 8f13fc1b           	sta IO_CON_REGISTER
  3213  168d e8                 	inx
  3214  168e a90d               	lda #$0d			;tee up a CR just in case we have to fall thru below
  3215  1690 e0fe03             	cpx #$3fe			;overrun end of buffer yet?
  3216  1693 d0d2               	bne .local2			;no, so get another char.. otherwise fall thru
  3217                          .local3
  3218  1695 9f000417           	sta inbuff,x		;store CR
  3219  1699 8f17fc1b           	sta IO_CON_CR
  3220  169d e8                 	inx
  3221  169e a900               	lda #$00			;store zero to end it all
  3222  16a0 9f000417           	sta inbuff,x
  3223  16a4 28                 	plp
  3224  16a5 6b                 	rtl
  3225                          .local4
  3226  16a6 e00000             	cpx #$0000
  3227  16a9 f0bc               	beq .local2			;no data in buffer yet, so nothing to backspace over
  3228  16ab a908               	lda #$08
  3229  16ad 8f12fc1b           	sta IO_CON_CHAROUT
  3230  16b1 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char, which backs up the cursor
  3231  16b5 a920               	lda #$20
  3232  16b7 8f12fc1b           	sta IO_CON_CHAROUT
  3233  16bb 8f13fc1b           	sta IO_CON_REGISTER	;blot out the character with a space
  3234  16bf a908               	lda #$08
  3235  16c1 8f12fc1b           	sta IO_CON_CHAROUT
  3236  16c5 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char again since we advanced the cursor
  3237  16c9 ca                 	dex
  3238  16ca 809b               	bra .local2
  3239                          	
  3240                          prinbuff				;feed location of input buffer into dpla and then print
  3241  16cc 08                 	php
  3242  16cd c210               	rep #$10
  3243  16cf e220               	sep #$20
  3244                          	!as
  3245                          	!rl
  3246  16d1 a917               	lda #$17
  3247  16d3 853f               	sta dpla_h
  3248  16d5 a904               	lda #$04
  3249  16d7 853e               	sta dpla_m
  3250  16d9 643d               	stz dpla
  3251  16db 22e1161c           	jsl l_prcdpla
  3252  16df 28                 	plp
  3253  16e0 6b                 	rtl
  3254                          	
  3255                          	!zone prcdpla
  3256                          prcdpla					; print C string pointed to by dp locations $3d-$3f
  3257  16e1 08                 	php					; modified for color coding (0x01/color byte to change colors)
  3258  16e2 c210               	rep #$10			;  0x02 = return to default color
  3259  16e4 e220               	sep #$20
  3260                          	!as
  3261                          	!rl
  3262  16e6 af11fc1b           	lda IO_CON_COLOR
  3263  16ea 852f               	sta scratch1
  3264  16ec a00000             	ldy #$0000
  3265                          .local2
  3266  16ef b73d               	lda [dpla],y
  3267  16f1 f013               	beq .local3
  3268  16f3 c901               	cmp #$01
  3269  16f5 f017               	beq .local4
  3270  16f7 c902               	cmp #$02
  3271  16f9 f01d               	beq .local5
  3272  16fb 8f12fc1b           	sta IO_CON_CHAROUT
  3273  16ff 8f13fc1b           	sta IO_CON_REGISTER
  3274  1703 c8                 	iny
  3275  1704 80e9               	bra .local2
  3276                          .local3
  3277  1706 a52f               	lda scratch1
  3278  1708 8f11fc1b           	sta IO_CON_COLOR
  3279  170c 28                 	plp
  3280  170d 6b                 	rtl
  3281                          .local4
  3282  170e c8                 	iny
  3283  170f b73d               	lda [dpla],y
  3284  1711 8f11fc1b           	sta IO_CON_COLOR
  3285  1715 c8                 	iny
  3286  1716 80d7               	bra .local2
  3287                          .local5
  3288  1718 a52f               	lda scratch1
  3289  171a 8f11fc1b           	sta IO_CON_COLOR
  3290  171e c8                 	iny
  3291  171f 80ce               	bra .local2
  3292                          	
  3293                          	!zone prcoldpla
  3294                          prcoldpla				;print colored C string (color byte/character byte pairs) pointed to by dpla
  3295  1721 08                 	php
  3296  1722 c210               	rep #$10
  3297  1724 e220               	sep #$20
  3298                          	!as
  3299                          	!rl
  3300  1726 af11fc1b           	lda IO_CON_COLOR
  3301  172a 852f               	sta scratch1
  3302  172c a00000             	ldy #$0000
  3303                          .local2
  3304  172f b73d               	lda [dpla],y
  3305  1731 f012               	beq .local3
  3306  1733 8f11fc1b           	sta IO_CON_COLOR
  3307  1737 c8                 	iny
  3308  1738 b73d               	lda [dpla],y
  3309  173a 8f12fc1b           	sta IO_CON_CHAROUT
  3310  173e 8f13fc1b           	sta IO_CON_REGISTER
  3311  1742 c8                 	iny
  3312  1743 80ea               	bra .local2
  3313                          .local3
  3314  1745 a52f               	lda scratch1
  3315  1747 8f11fc1b           	sta IO_CON_COLOR
  3316  174b 28                 	plp
  3317  174c 6b                 	rtl
  3318                          
  3319                          initbanner
  3320  174d 0b49014d094c0120   	!byte 0x0b, 'I', 0x01, 'M', 0x09, 'L', 0x01, ' '
  3321  1755 0336033503380331...	!byte 0x03, '6', 0x03, '5', 0x03, '8', 0x03, '1', 0x03, '6', 0x03, ' '
  3322  1761 0c310c430c20       	!byte 0x0c, '1', 0x0c, 'C', 0x0c, ' '
  3323  1767 064606690672066d...	!byte 0x06, 'F', 0x06, 'i', 0x06, 'r', 0x06, 'm', 0x06, 'w', 0x06, 'a', 0x06, 'r', 0x06, 'e', 0x06, ' '
  3324  1779 0d760d300d30       	!byte 0x0d, 'v', 0x0d, '0', 0x0d, '0'
  3325  177f 010d               	!byte 0x01, 0x0d
  3326  1781 00                 	!byte 0x00
  3327                          
  3328                          initstring
  3329  1782 0101               	!byte 0x01, 0x01
  3330  1784 53797374656d204d...	!tx "System Monitor"
  3331  1792 0d                 	!byte 0x0d
  3332  1793 0d                 	!byte 0x0d
  3333  1794 00                 	!byte 0
  3334                          
  3335                          helpmsg
  3336  1795 010e               	!byte 0x01, 0x0e
  3337  1797 494d4c2036353831...	!tx "IML 65816 Monitor Commands"
  3338  17b1 02                 	!byte 0x02
  3339  17b2 0d                 	!byte $0d
  3340  17b3 41203c616464723e...	!tx "A <addr>  Dump ASCII"
  3341  17c7 0d                 	!byte $0d
  3342  17c8 42203c62616e6b3e...	!tx "B <bank>  Change bank"
  3343  17dd 0d                 	!byte $0d
  3344  17de 43203c636f6c6f72...	!tx "C <color> Change terminal colors"
  3345  17fe 0d                 	!byte $0d
  3346  17ff 44203c616464723e...	!tx "D <addr>  Dump hex"
  3347  1811 0d                 	!byte $0d
  3348  1812 45203c616464723e...	!tx "E <addr> <byte> <byte>...  Enter bytes"
  3349  1838 0d                 	!byte $0d
  3350  1839 463f202020202020...	!tx "F?        Floating Point Support Help"
  3351  185e 0d                 	!byte $0d
  3352  185f 47203c616464723e...	!tx "G <addr>  Run code (JSL; RTL returns)"
  3353  1884 0d                 	!byte $0d
  3354  1885 4c203c616464723e...	!tx "L <addr>  Disassemble 65816 Inst."
  3355  18a6 0d                 	!byte $0d
  3356  18a7 4d203c6d6f64653e...	!tx "M <mode>  Change video mode, 8/9"
  3357  18c7 0d                 	!byte $0d
  3358  18c8 5020202020202020...	!tx "P         ROM filer (volumes, catalog)"
  3359  18ee 0d                 	!byte $0d
  3360  18ef 504f202020202020...	!tx "PO        Power off"
  3361  1902 0d                 	!byte $0d
  3362  1903 58203c616464723e...	!tx "X <addr> <size>  Screen editor (docs/editor.md)"
  3363  1932 0d                 	!byte $0d
  3364  1933 5120202020202020...	!tx "Q         Halt the processor"
  3365  194f 0d                 	!byte $0d
  3366  1950 575b417c5820307c...	!tx "W[A|X 0|1] A, X/Y width: 0=8 1=16 bit"
  3367  1975 0d                 	!byte $0d
  3368  1976 5a5b575d20202020...	!tx "Z[W]      BASIC (ZW: warm start)"
  3369  1996 0d                 	!byte $0d
  3370  1997 21203c616464723e...	!tx "! <addr>  Assemble (empty line ends)"
  3371  19bb 0d                 	!byte $0d
  3372  19bc 3f20202020202020...	!tx "?         This menu"
  3373  19cf 0d                 	!byte $0d
  3374  19d0 3c656e7465723e20...	!tx "<enter>   Repeat last dump command"
  3375  19f2 0d                 	!byte $0d
  3376  19f3 546f207370656369...	!tx "To specify range, use <addr1.addr2>"
  3377  1a16 0d00               	!byte $0d, 00
  3378                          
  3379                          fphelpmsg
  3380  1a18 010e               	!byte 0x01, 0x0e
  3381  1a1a 494d4c20466c6f61...	!tx "IML Floating Point Support"
  3382  1a34 02                 	!byte 0x02
  3383  1a35 0d                 	!byte $0d
  3384  1a36 466f726d61743a20...	!tx "Format: F<cmd><sz><reg>"
  3385  1a4d 0d                 	!byte $0d
  3386  1a4e 53697a65733a2046...	!tx "Sizes: F=float D=double E=extended"
  3387  1a70 0d                 	!byte $0d
  3388  1a71 5265676973746572...	!tx "Registers: A=FACC B=FARG"
  3389  1a89 0d                 	!byte $0d
  3390  1a8a 46443c737a3e2020...	!tx "FD<sz>    Display FACC/FARG"
  3391  1aa5 0d                 	!byte $0d
  3392  1aa6 46433c737a3e3c72...	!tx "FC<sz><reg> <constID> Load Constant"
  3393  1ac9 0d                 	!byte $0d
  3394  1aca 46493c737a3e3c72...	!tx "FI<sz><reg> Load Integer from FPINT"
  3395  1aed 0d                 	!byte $0d
  3396  1aee 46563c737a3e3c72...	!tx "FV<sz><reg> Save int(reg) to FPINT"
  3397  1b10 0d                 	!byte $0d
  3398  1b11 463c6f703e3c737a...	!tx "F<op><sz><reg> Bin Op, result in <reg>"
  3399  1b37 0d                 	!byte $0d
  3400  1b38 42696e617279204f...	!tx "Binary Ops: *, /, +, -"
  3401  1b4e 0d                 	!tx $0d
  3402  1b4f 464e3c737a3e3c72...	!tx "FN<sz><reg> Natural Log of <reg>"
  3403  1b6f 0d                 	!tx $0d
  3404  1b70 46453c737a3e3c72...	!tx "FE<sz><reg> Exponential of <reg>"
  3405  1b90 0d                 	!tx $0d
  3406  1b91 00                 	!byte $00
  3407                          	
  3408                          monend					;BASIC goes at the next $100 boundary (65816.c loads it there)
  3409                          basicbase = (monend + $ff) & $ff00
  3410                          

; ******** done
