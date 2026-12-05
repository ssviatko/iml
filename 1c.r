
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
    94  0003 4cae10             	jmp+2 monreenter		;$1C0003: back to the monitor (JML here from BASIC, any mode)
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
   106  0016 200f11             	jsr mliinstall
   107  0019 a2a216             	ldx #initbanner
   108  001c 863d               	stx dpla
   109  001e a91c               	lda #$1c
   110  0020 853f               	sta dpla_h
   111  0022 2276161c           	jsl l_prcoldpla
   112  0026 a2d716             	ldx #initstring
   113  0029 863d               	stx dpla
   114  002b 2236161c           	jsl l_prcdpla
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
   239  00dd 20ea06             	jsr+2 prhex
   240  00e0 a92f               	lda #'/'
   241  00e2 8f12fc1b           	sta IO_CON_CHAROUT
   242  00e6 8f13fc1b           	sta IO_CON_REGISTER
   243  00ea a63a               	ldx mondump
   244  00ec 20e006             	jsr+2 prhex16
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
   271  0119 a26d19             	ldx #fphelpmsg
   272  011c 863d               	stx dpla
   273  011e a91c               	lda #$1c
   274  0120 853f               	sta dpla_h
   275  0122 2236161c           	jsl l_prcdpla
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
   515  02dc 2236161c           	jsl l_prcdpla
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
   527  02f9 20ea06             	jsr+2 prhex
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
   539  0318 2236161c           	jsl l_prcdpla
   540  031c 8f17fc1b           	sta IO_CON_CR
   541                          	
   542  0320 a2bb02             	ldx #fpfargtxt			;print FARG: tag
   543  0323 863d               	stx dpla
   544  0325 a91c               	lda #$1c
   545  0327 853f               	sta dpla_h
   546  0329 2236161c           	jsl l_prcdpla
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
   558  0346 20ea06             	jsr+2 prhex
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
   571  0367 2236161c           	jsl l_prcdpla
   572  036b 8f17fc1b           	sta IO_CON_CR
   573                          	
   574  036f a2c202             	ldx #fpcondtxt			;print FPCOND: tag
   575  0372 863d               	stx dpla
   576  0374 a91c               	lda #$1c
   577  0376 853f               	sta dpla_h
   578  0378 2236161c           	jsl l_prcdpla
   579  037c a920               	lda #' '
   580  037e 8f12fc1b           	sta IO_CON_CHAROUT
   581  0382 8f13fc1b           	sta IO_CON_REGISTER
   582  0386 afbffc1b           	lda FPCOND
   583  038a 20ea06             	jsr+2 prhex
   584  038d 8f17fc1b           	sta IO_CON_CR
   585                          	
   586  0391 a2cb02             	ldx #fpinttxt			;print FPINT tab
   587  0394 863d               	stx dpla
   588  0396 a91c               	lda #$1c
   589  0398 853f               	sta dpla_h
   590  039a 2236161c           	jsl l_prcdpla
   591  039e a920               	lda #' '
   592  03a0 8f12fc1b           	sta IO_CON_CHAROUT
   593  03a4 8f13fc1b           	sta IO_CON_REGISTER
   594  03a8 a20700             	ldx #7
   595                          .fpdisp3
   596  03ab bfd8fc1b           	lda FPINT,x
   597  03af 20ea06             	jsr+2 prhex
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
   615  03d0 2236161c           	jsl l_prcdpla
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
   666  043d 22b4151c           	jsl l_getline
   667  0441 2292151c           	jsl l_ucline
   668  0445 203200             	jsr parse_setup
   669  0448 203c00             	jsr parse_getchar
   670                          .local3
   671  044b c951               	cmp #'Q'
   672  044d d003               	bne .localq
   673  044f 4cda04             	jmp haltcmd
   674                          .localq
   675  0452 c944               	cmp #'D'
   676  0454 d003               	bne .local4
   677  0456 4c2f06             	jmp+2 dumpcmd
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
   688  0469 4c9905             	jmp asciidumpcmd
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
   704  0485 4c0a07             	jmp+2 entercmd
   705                          .local8
   706  0488 c94c               	cmp #'L'
   707  048a d003               	bne .local9
   708  048c 4c3807             	jmp+2 listcmd
   709                          .local9
   710  048f c93f               	cmp #'?'
   711  0491 f037               	beq helpcmd
   712  0493 c946               	cmp #'F'
   713  0495 f02d               	beq .localfp
   714  0497 c947               	cmp #'G'
   715  0499 d003               	bne .local10
   716  049b 4c3010             	jmp gocmd
   717                          .local10
   718  049e c921               	cmp #'!'
   719  04a0 d003               	bne .local11
   720  04a2 4cdd12             	jmp asmcmd
   721                          .local11
   722  04a5 c957               	cmp #'W'
   723  04a7 d003               	bne .local12
   724  04a9 4c7512             	jmp widthcmd
   725                          .local12
   726  04ac c95a               	cmp #'Z'
   727  04ae d003               	bne .local13
   728  04b0 4cc410             	jmp basiccmd
   729                          .local13
   730  04b3 c950               	cmp #'P'
   731  04b5 d003               	bne .local15
   732  04b7 4c0005             	jmp filercmd
   733                          .local15
   734  04ba c958               	cmp #'X'
   735  04bc d003               	bne .local14
   736  04be 4c2c05             	jmp editcmd
   737                          .local14
   738  04c1 4c3304             	jmp moncmd
   739                          .localfp
   740  04c4 202901             	jsr fpcmd
   741  04c7 4c3304             	jmp moncmd
   742                          	
   743                          helpcmd
   744  04ca a2ea16             	ldx #helpmsg
   745  04cd 863d               	stx dpla
   746  04cf a91c               	lda #$1c
   747  04d1 853f               	sta dpla_h
   748  04d3 2236161c           	jsl l_prcdpla
   749  04d7 4c3304             	jmp moncmd
   750                          	
   751                          haltcmd
   752  04da a2e804             	ldx #haltmsg
   753  04dd 863d               	stx dpla
   754  04df a91c               	lda #$1c
   755  04e1 853f               	sta dpla_h
   756  04e3 2236161c           	jsl l_prcdpla
   757  04e7 db                 	stp
   758                          haltmsg
   759  04e8 48616c74696e6720...	!tx "Halting 65816 engine.."
   760  04fe 0d00               	!byte $0d,$00
   761                          	
   762                          filercmd
   763  0500 a737               	lda [parseptr]			;PO: power off
   764  0502 c94f               	cmp #'O'
   765  0504 f007               	beq poweroff
   766  0506 22181000           	jsl $001018			;P: the ROM filer (through its vector)
   767  050a 4c3304             	jmp moncmd
   768                          
   769                          poweroff				;power off (IO_POWEROFF: the server stops, the console quits)
   770  050d a22105             	ldx #pomsg
   771  0510 863d               	stx dpla
   772  0512 a91c               	lda #$1c
   773  0514 853f               	sta dpla_h
   774  0516 2236161c           	jsl l_prcdpla
   775  051a a901               	lda #$01
   776  051c 8fbdfc1b           	sta+3 $1bfcbd
   777  0520 db                 	stp
   778                          pomsg
   779  0521 506f776572206f66...	!tx "Power off",$0d,0
   780                          
   781                          	!zone editcmd
   782                          editcmd					;X addr size: the screen editor (docs/editor.md) on the text at
   783  052c 20d30f             	jsr gethex24			;addr (6 digits: any bank), in a buffer of size bytes (the zero
   784  052f 905c               	bcc .bad			;that ends the text included). Then the text's length
   785  0531 a510               	lda asmval
   786  0533 8fe0cb17           	sta+3 EDTBL
   787  0537 a511               	lda asmval+1
   788  0539 8fe1cb17           	sta+3 EDTBL+1
   789  053d a512               	lda asmval+2
   790  053f 8fe2cb17           	sta+3 EDTBL+2
   791  0543 20d30f             	jsr gethex24
   792  0546 9045               	bcc .bad
   793  0548 a510               	lda asmval
   794  054a 8fe3cb17           	sta+3 EDTBL+3
   795  054e a511               	lda asmval+1
   796  0550 8fe4cb17           	sta+3 EDTBL+4
   797  0554 a512               	lda asmval+2
   798  0556 8fe5cb17           	sta+3 EDTBL+5
   799  055a 22281000           	jsl $001028			;(through the EDIT vector)
   800  055e e0cb17             	!24 EDTBL
   801  0561 a29005             	ldx #.lenmsg
   802  0564 863d               	stx dpla
   803  0566 a91c               	lda #$1c
   804  0568 853f               	sta dpla_h
   805  056a 2236161c           	jsl l_prcdpla
   806  056e afe8cb17           	lda+3 EDTBL+8
   807  0572 20ea06             	jsr+2 prhex
   808  0575 afe7cb17           	lda+3 EDTBL+7
   809  0579 20ea06             	jsr+2 prhex
   810  057c afe6cb17           	lda+3 EDTBL+6
   811  0580 20ea06             	jsr+2 prhex
   812  0583 a90d               	lda #$0d
   813  0585 8f12fc1b           	sta IO_CON_CHAROUT
   814  0589 8f13fc1b           	sta IO_CON_REGISTER
   815                          .bad
   816  058d 4c3304             	jmp moncmd
   817                          .lenmsg
   818  0590 4c656e6774682024...	!tx "Length $",0
   819                          
   820                          	!zone asciidumpcmd
   821                          asciidumpcmd
   822  0599 8536               	sta monlast
   823  059b 204b00             	jsr parse_addr
   824  059e 9021               	bcc .local3
   825  05a0 843a               	sty mondump
   826  05a2 8433               	sty rangehigh
   827  05a4 2435               	bit monrange			;user asking for a range?
   828  05a6 1019               	bpl .local3
   829  05a8 204b00             	jsr parse_addr			;get the remaining half of the range
   830  05ab 8433               	sty rangehigh
   831  05ad a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   832  05af 8535               	sta monrange
   833  05b1 a433               	ldy rangehigh
   834  05b3 d003               	bne .local6
   835  05b5 4cc703             	jmp+2 monerror			;top of range can't be zero
   836                          .local6
   837  05b8 a43a               	ldy mondump
   838  05ba c433               	cpy rangehigh
   839  05bc 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   840  05be 4cc703             	jmp+2 monerror
   841                          .local3
   842  05c1 20db00             	jsr prdumpaddr
   843  05c4 a00000             	ldy #$0000
   844                          .local2
   845  05c7 b73a               	lda [mondump],y
   846  05c9 c920               	cmp #$20
   847  05cb b002               	bcs .local4
   848  05cd a92e               	lda #'.'				;substitute control character with a period
   849                          .local4
   850  05cf 8f12fc1b           	sta IO_CON_CHAROUT
   851  05d3 8f13fc1b           	sta IO_CON_REGISTER
   852  05d7 c8                 	iny
   853  05d8 af20fc1b           	lda IO_VIDMODE
   854  05dc c909               	cmp #$09
   855  05de d007               	bne .lores1
   856  05e0 c04000             	cpy #$0040
   857  05e3 d0e2               	bne .local2
   858  05e5 8005               	bra .lores2
   859                          .lores1
   860  05e7 c01000             	cpy #$0010
   861  05ea d0db               	bne .local2
   862                          .lores2
   863  05ec 8f17fc1b           	sta IO_CON_CR
   864  05f0 200401             	jsr adjdumpaddr
   865  05f3 b035               	bcs .local5				;carry to bank, exit even if we're processing a range
   866  05f5 200401             	jsr adjdumpaddr
   867  05f8 b030               	bcs .local5	
   868  05fa af20fc1b           	lda IO_VIDMODE
   869  05fe c909               	cmp #$09
   870  0600 d01e               	bne .lores3
   871  0602 200401             	jsr adjdumpaddr
   872  0605 b023               	bcs .local5	
   873  0607 200401             	jsr adjdumpaddr
   874  060a b01e               	bcs .local5	
   875  060c 200401             	jsr adjdumpaddr
   876  060f b019               	bcs .local5	
   877  0611 200401             	jsr adjdumpaddr
   878  0614 b014               	bcs .local5	
   879  0616 200401             	jsr adjdumpaddr
   880  0619 b00f               	bcs .local5	
   881  061b 200401             	jsr adjdumpaddr
   882  061e b00a               	bcs .local5	
   883                          .lores3
   884  0620 2435               	bit monrange			;ranges on?
   885  0622 1006               	bpl .local5
   886  0624 a433               	ldy rangehigh
   887  0626 c43a               	cpy mondump
   888  0628 b097               	bcs .local3
   889                          .local5
   890  062a 6435               	stz monrange
   891  062c 4c3304             	jmp moncmd
   892                          	
   893                          	!zone dumpcmd
   894                          dumpcmd
   895  062f 8536               	sta monlast
   896  0631 204b00             	jsr parse_addr
   897  0634 9021               	bcc .local3
   898  0636 843a               	sty mondump				;if address was specified, store 16 bit y at low 16 bits of mondump address
   899  0638 8433               	sty rangehigh
   900  063a 2435               	bit monrange			;user asking for a range?
   901  063c 1019               	bpl .local3
   902  063e 204b00             	jsr parse_addr			;get the remaining half of the range
   903  0641 8433               	sty rangehigh
   904  0643 a980               	lda #$80				;replace value in monrange since parse_addr will overwrite it
   905  0645 8535               	sta monrange
   906  0647 a433               	ldy rangehigh
   907  0649 d003               	bne .local6
   908  064b 4cc703             	jmp+2 monerror			;top of range can't be zero
   909                          .local6
   910  064e a43a               	ldy mondump
   911  0650 c433               	cpy rangehigh
   912  0652 9003               	bcc .local3				;mondump must be less than rangehigh or it's a syntax error
   913  0654 4cc703             	jmp+2 monerror
   914                          .local3
   915  0657 20db00             	jsr prdumpaddr
   916  065a a00000             	ldy #$0000
   917                          .local2
   918  065d b73a               	lda [mondump],y
   919  065f 20ea06             	jsr+2 prhex
   920  0662 a920               	lda #' '
   921  0664 8f12fc1b           	sta IO_CON_CHAROUT
   922  0668 8f13fc1b           	sta IO_CON_REGISTER
   923  066c c8                 	iny
   924  066d af20fc1b           	lda IO_VIDMODE
   925  0671 c909               	cmp #$09
   926  0673 d03e               	bne .lores1
   927  0675 c01000             	cpy #$0010
   928  0678 d0e3               	bne .local2
   929  067a a920               	lda #' '
   930  067c 8f12fc1b           	sta IO_CON_CHAROUT
   931  0680 8f13fc1b           	sta IO_CON_REGISTER
   932  0684 a92d               	lda #'-'
   933  0686 8f12fc1b           	sta IO_CON_CHAROUT
   934  068a 8f13fc1b           	sta IO_CON_REGISTER
   935  068e a920               	lda #' '
   936  0690 8f12fc1b           	sta IO_CON_CHAROUT
   937  0694 8f13fc1b           	sta IO_CON_REGISTER
   938  0698 a00000             	ldy #$0000				;print 16 bytes as ASCII... bonus when in mode 9!
   939                          .asc2
   940  069b b73a               	lda [mondump],y
   941  069d c920               	cmp #$20
   942  069f b002               	bcs .asc4
   943  06a1 a92e               	lda #'.'				;substitute control character with a period
   944                          .asc4
   945  06a3 8f12fc1b           	sta IO_CON_CHAROUT
   946  06a7 8f13fc1b           	sta IO_CON_REGISTER
   947  06ab c8                 	iny
   948  06ac c01000             	cpy #$0010
   949  06af d0ea               	bne .asc2
   950  06b1 8005               	bra .lores2
   951                          .lores1
   952  06b3 c00800             	cpy #$0008
   953  06b6 d0a5               	bne .local2
   954                          .lores2
   955  06b8 8f17fc1b           	sta IO_CON_CR
   956  06bc 200401             	jsr adjdumpaddr
   957  06bf b01a               	bcs .local5				;carry to bank, exit even if we're processing a range
   958  06c1 af20fc1b           	lda IO_VIDMODE
   959  06c5 c909               	cmp #$09
   960  06c7 d005               	bne .lores3
   961  06c9 200401             	jsr adjdumpaddr
   962  06cc b00d               	bcs .local5
   963                          .lores3
   964  06ce 2435               	bit monrange			;ranges on?
   965  06d0 1009               	bpl .local5
   966  06d2 a433               	ldy rangehigh
   967  06d4 c43a               	cpy mondump
   968  06d6 9003               	bcc .local5
   969  06d8 4c5706             	jmp+2 .local3
   970                          .local5
   971  06db 6435               	stz monrange
   972  06dd 4c3304             	jmp moncmd
   973                          	
   974                          prhex16
   975  06e0 c230               	rep #$30
   976  06e2 8a                 	txa
   977  06e3 e220               	sep #$20
   978  06e5 eb                 	xba
   979  06e6 20ea06             	jsr+2 prhex
   980  06e9 eb                 	xba
   981                          prhex
   982  06ea 48                 	pha
   983  06eb 4a                 	lsr
   984  06ec 4a                 	lsr
   985  06ed 4a                 	lsr
   986  06ee 4a                 	lsr
   987  06ef 20f506             	jsr+2 prhexnib
   988  06f2 68                 	pla
   989  06f3 290f               	and #$0f
   990                          prhexnib
   991  06f5 0930               	ora #$30
   992  06f7 c93a               	cmp #$3a
   993  06f9 9003               	bcc prhexnofix
   994  06fb 18                 	clc
   995  06fc 6907               	adc #$07
   996                          prhexnofix
   997  06fe 8f12fc1b           	sta IO_CON_CHAROUT
   998  0702 8f13fc1b           	sta IO_CON_REGISTER
   999  0706 60                 	rts
  1000                          
  1001                          	!zone entercmd
  1002                          .local1
  1003  0707 4cc703             	jmp monerror
  1004                          entercmd
  1005  070a 204b00             	jsr parse_addr
  1006  070d 90f8               	bcc .local1			;address is mandatory
  1007  070f 2435               	bit monrange
  1008  0711 30f4               	bmi .local1			;ranges not allowed
  1009  0713 8430               	sty enterbytes
  1010  0715 a53c               	lda mondump_h
  1011  0717 8532               	sta enterbytes_h	;retrieve bank from mondump
  1012                          .local2
  1013  0719 204b00             	jsr parse_addr		;start grabbing bytes
  1014  071c 9017               	bcc .enterdone
  1015  071e 2435               	bit monrange
  1016  0720 30e5               	bmi .local1			;stop that happening here too
  1017  0722 c230               	rep #$30
  1018  0724 98                 	tya
  1019  0725 e220               	sep #$20			;get low byte of parsed address into A
  1020  0727 8730               	sta [enterbytes]
  1021  0729 e630               	inc enterbytes
  1022  072b d006               	bne .local3
  1023  072d e631               	inc enterbytes_m
  1024  072f d002               	bne .local3
  1025  0731 e632               	inc enterbytes_h
  1026                          .local3
  1027  0733 80e4               	bra .local2
  1028                          .enterdone
  1029  0735 4c3304             	jmp moncmd
  1030                          	
  1031                          	!zone listcmd
  1032                          listcmd
  1033  0738 20d30f             	jsr gethex24
  1034  073b 9003               	bcc .listmany				;address is optional (6 digits sets the bank too)
  1035  073d 202110             	jsr setaddr
  1036                          .listmany
  1037  0740 af20fc1b           	lda IO_VIDMODE
  1038  0744 c909               	cmp #$09
  1039  0746 d005               	bne .listmany1
  1040  0748 a22000             	ldx #32
  1041  074b 8003               	bra .listmany2
  1042                          .listmany1
  1043  074d a20f00             	ldx #15
  1044                          .listmany2
  1045  0750 da                 	phx
  1046  0751 205b07             	jsr+2 .listsingle
  1047  0754 fa                 	plx
  1048  0755 ca                 	dex
  1049  0756 d0f8               	bne .listmany2
  1050  0758 4c3304             	jmp moncmd
  1051                          listone					;(the assembler lists through here too)
  1052                          .listsingle
  1053  075b a00000             	ldy #$0000
  1054  075e 20db00             	jsr prdumpaddr
  1055  0761 a73a               	lda [mondump]			;follow REP/SEP so immediates have the right size
  1056  0763 c9c2               	cmp #$c2
  1057  0765 f017               	beq .trrep
  1058  0767 c9e2               	cmp #$e2
  1059  0769 d02a               	bne .trdone
  1060  076b a00100             	ldy #$0001
  1061  076e b73a               	lda [mondump],y
  1062  0770 8920               	bit #$20
  1063  0772 f002               	beq .trs1
  1064  0774 642d               	stz alarge
  1065                          .trs1
  1066  0776 8910               	bit #$10
  1067  0778 f01b               	beq .trdone
  1068  077a 642e               	stz xlarge
  1069  077c 8017               	bra .trdone
  1070                          .trrep
  1071  077e a00100             	ldy #$0001
  1072  0781 b73a               	lda [mondump],y
  1073  0783 aa                 	tax
  1074  0784 2920               	and #$20
  1075  0786 f004               	beq .trr1
  1076  0788 a980               	lda #$80
  1077  078a 852d               	sta alarge
  1078                          .trr1
  1079  078c 8a                 	txa
  1080  078d 2910               	and #$10
  1081  078f f004               	beq .trdone
  1082  0791 a980               	lda #$80
  1083  0793 852e               	sta xlarge
  1084                          .trdone
  1085  0795 a900               	lda #$00
  1086  0797 eb                 	xba					;clear B
  1087  0798 a73a               	lda [mondump]				;get opcode
  1088  079a 48                 	pha					;save opcode
  1089  079b aa                 	tax
  1090  079c bd450c             	lda mnemlenmode,x
  1091  079f 4a                 	lsr
  1092  07a0 4a                 	lsr
  1093  07a1 4a                 	lsr
  1094  07a2 4a                 	lsr
  1095  07a3 4a                 	lsr					;isolage opcode len
  1096  07a4 852f               	sta scratch1
  1097  07a6 a73a               	lda [mondump]
  1098  07a8 20e60b             	jsr+2 is816
  1099  07ab a52f               	lda scratch1
  1100  07ad aa                 	tax
  1101  07ae a00000             	ldy #$0000
  1102                          .nextbyte
  1103  07b1 b73a               	lda [mondump],y
  1104  07b3 20ea06             	jsr prhex			;print hex
  1105  07b6 a920               	lda #' '
  1106  07b8 8f12fc1b           	sta IO_CON_CHAROUT
  1107  07bc 8f13fc1b           	sta IO_CON_REGISTER	;print space
  1108  07c0 c8                 	iny
  1109  07c1 ca                 	dex
  1110  07c2 d0ed               	bne .nextbyte
  1111  07c4 a920               	lda #' '
  1112  07c6 209e0f             	jsr prch			;(a gap where the cursor can't be moved)
  1113  07c9 a916               	lda #$16
  1114  07cb 8f14fc1b           	sta IO_CON_CURSORH	;tab over
  1115  07cf 68                 	pla					;get opcode back
  1116  07d0 aa                 	tax
  1117  07d1 bd450d             	lda mnemlist,x
  1118  07d4 8530               	sta enterbytes
  1119  07d6 6431               	stz enterbytes_m	;save for 16 bit add
  1120  07d8 da                 	phx					;stash our opcode
  1121  07d9 c230               	rep #$30
  1122                          	!al
  1123  07db 29ff00             	and #$00ff			;switch to 16 bits, clear top
  1124  07de 0a                 	asl
  1125  07df 18                 	clc
  1126  07e0 6530               	adc enterbytes		;multiply by 3
  1127  07e2 aa                 	tax
  1128  07e3 e220               	sep #$20
  1129                          	!as
  1130  07e5 bd450e             	lda mnems, x
  1131  07e8 8f12fc1b           	sta IO_CON_CHAROUT
  1132  07ec 8f13fc1b           	sta IO_CON_REGISTER
  1133  07f0 e8                 	inx
  1134  07f1 bd450e             	lda mnems, x
  1135  07f4 8f12fc1b           	sta IO_CON_CHAROUT
  1136  07f8 8f13fc1b           	sta IO_CON_REGISTER
  1137  07fc e8                 	inx
  1138  07fd bd450e             	lda mnems, x
  1139  0800 8f12fc1b           	sta IO_CON_CHAROUT
  1140  0804 8f13fc1b           	sta IO_CON_REGISTER
  1141  0808 a920               	lda #' '
  1142  080a 8f12fc1b           	sta IO_CON_CHAROUT
  1143  080e 8f13fc1b           	sta IO_CON_REGISTER
  1144  0812 fa                 	plx					;get our opcode back in index
  1145  0813 a900               	lda #$00
  1146  0815 eb                 	xba					;clear top byte of A if it's dirty
  1147  0816 bd450c             	lda mnemlenmode,x
  1148  0819 291f               	and #$1f			;isolate the addressing mode
  1149  081b 0a                 	asl					;multiply by two
  1150  081c aa                 	tax
  1151  081d fc170c             	jsr (listamod,x)
  1152  0820 af20fc1b           	lda IO_VIDMODE
  1153  0824 c909               	cmp #$09
  1154  0826 d02b               	bne .fixup1
  1155  0828 a920               	lda #' '
  1156  082a 209e0f             	jsr prch
  1157  082d 209e0f             	jsr prch			;(a gap where the cursor can't be moved, like tconsole)
  1158  0830 a925               	lda #$25
  1159  0832 8f14fc1b           	sta IO_CON_CURSORH		;tab over and print our bytes as ASCII in 80 column mode
  1160  0836 e230               	sep #$30				;8 bit indexes here
  1161                          	!rs
  1162  0838 a000               	ldy #$00				;print disassembly bytes as ASCII... bonus when in mode 9!
  1163                          .asc2
  1164  083a b73a               	lda [mondump],y
  1165  083c c920               	cmp #$20
  1166  083e 9004               	bcc .asc3
  1167  0840 c97f               	cmp #$7f
  1168  0842 9002               	bcc .asc4
  1169                          .asc3
  1170  0844 a92e               	lda #'.'				;substitute control and high characters with a period
  1171                          .asc4
  1172  0846 8f12fc1b           	sta IO_CON_CHAROUT
  1173  084a 8f13fc1b           	sta IO_CON_REGISTER
  1174  084e c8                 	iny
  1175  084f c42f               	cpy scratch1
  1176  0851 d0e7               	bne .asc2
  1177                          .fixup1
  1178  0853 c210               	rep #$10
  1179                          	!rl
  1180  0855 8f17fc1b           	sta IO_CON_CR
  1181                          .fixup
  1182  0859 a52f               	lda scratch1		;get our fixup
  1183  085b 18                 	clc
  1184  085c 653a               	adc mondump
  1185  085e 853a               	sta mondump
  1186  0860 a53b               	lda mondump_m
  1187  0862 6900               	adc #$00
  1188  0864 853b               	sta mondump_m
  1189  0866 a53c               	lda mondump_h
  1190  0868 6900               	adc #$00
  1191  086a 853c               	sta mondump_h
  1192                          .goback
  1193  086c 60                 	rts
  1194                          
  1195                          amod0
  1196  086d a924               	lda #'$'
  1197  086f 8f12fc1b           	sta IO_CON_CHAROUT
  1198  0873 8f13fc1b           	sta IO_CON_REGISTER
  1199  0877 a00100             	ldy #$0001
  1200  087a b73a               	lda [mondump],y
  1201  087c 20ea06             	jsr prhex
  1202  087f 60                 	rts
  1203                          amod1
  1204  0880 a928               	lda #'('
  1205  0882 8f12fc1b           	sta IO_CON_CHAROUT
  1206  0886 8f13fc1b           	sta IO_CON_REGISTER
  1207  088a a924               	lda #'$'
  1208  088c 8f12fc1b           	sta IO_CON_CHAROUT
  1209  0890 8f13fc1b           	sta IO_CON_REGISTER
  1210  0894 a00100             	ldy #$0001
  1211  0897 b73a               	lda [mondump],y
  1212  0899 20ea06             	jsr prhex
  1213  089c a92c               	lda #','
  1214  089e 8f12fc1b           	sta IO_CON_CHAROUT
  1215  08a2 8f13fc1b           	sta IO_CON_REGISTER
  1216  08a6 a958               	lda #'X'
  1217  08a8 8f12fc1b           	sta IO_CON_CHAROUT
  1218  08ac 8f13fc1b           	sta IO_CON_REGISTER
  1219  08b0 a929               	lda #')'
  1220  08b2 8f12fc1b           	sta IO_CON_CHAROUT
  1221  08b6 8f13fc1b           	sta IO_CON_REGISTER
  1222  08ba 60                 	rts
  1223                          amod2
  1224  08bb a00100             	ldy #$0001
  1225  08be b73a               	lda [mondump],y
  1226  08c0 20ea06             	jsr prhex
  1227  08c3 a92c               	lda #','
  1228  08c5 8f12fc1b           	sta IO_CON_CHAROUT
  1229  08c9 8f13fc1b           	sta IO_CON_REGISTER
  1230  08cd a953               	lda #'S'
  1231  08cf 8f12fc1b           	sta IO_CON_CHAROUT
  1232  08d3 8f13fc1b           	sta IO_CON_REGISTER
  1233  08d7 60                 	rts
  1234                          amod3
  1235  08d8 a95b               	lda #'['
  1236  08da 8f12fc1b           	sta IO_CON_CHAROUT
  1237  08de 8f13fc1b           	sta IO_CON_REGISTER
  1238  08e2 a924               	lda #'$'
  1239  08e4 8f12fc1b           	sta IO_CON_CHAROUT
  1240  08e8 8f13fc1b           	sta IO_CON_REGISTER
  1241  08ec a00100             	ldy #$0001
  1242  08ef b73a               	lda [mondump],y
  1243  08f1 20ea06             	jsr prhex
  1244  08f4 a95d               	lda #']'
  1245  08f6 8f12fc1b           	sta IO_CON_CHAROUT
  1246  08fa 8f13fc1b           	sta IO_CON_REGISTER
  1247                          amod4
  1248  08fe 60                 	rts
  1249                          	!zone amod5
  1250                          amod5
  1251  08ff a923               	lda #'#'
  1252  0901 8f12fc1b           	sta IO_CON_CHAROUT
  1253  0905 8f13fc1b           	sta IO_CON_REGISTER
  1254  0909 a924               	lda #'$'
  1255  090b 8f12fc1b           	sta IO_CON_CHAROUT
  1256  090f 8f13fc1b           	sta IO_CON_REGISTER
  1257  0913 a52f               	lda scratch1
  1258  0915 c902               	cmp #$02
  1259  0917 f008               	beq .amod508
  1260                          .amod516
  1261  0919 a00200             	ldy #$0002
  1262  091c b73a               	lda [mondump],y
  1263  091e 20ea06             	jsr prhex
  1264                          .amod508
  1265  0921 a00100             	ldy #$0001
  1266  0924 b73a               	lda [mondump],y
  1267  0926 20ea06             	jsr prhex
  1268  0929 60                 	rts
  1269                          amod6
  1270  092a a924               	lda #'$'
  1271  092c 8f12fc1b           	sta IO_CON_CHAROUT
  1272  0930 8f13fc1b           	sta IO_CON_REGISTER
  1273  0934 a00200             	ldy #$0002
  1274  0937 b73a               	lda [mondump],y
  1275  0939 20ea06             	jsr prhex
  1276  093c 88                 	dey
  1277  093d b73a               	lda [mondump],y
  1278  093f 4cea06             	jmp prhex
  1279                          amod7
  1280  0942 a924               	lda #'$'
  1281  0944 8f12fc1b           	sta IO_CON_CHAROUT
  1282  0948 8f13fc1b           	sta IO_CON_REGISTER
  1283  094c a00300             	ldy #$0003
  1284  094f b73a               	lda [mondump],y
  1285  0951 20ea06             	jsr prhex
  1286  0954 88                 	dey
  1287  0955 b73a               	lda [mondump],y
  1288  0957 20ea06             	jsr prhex
  1289  095a 88                 	dey
  1290  095b b73a               	lda [mondump],y
  1291  095d 4cea06             	jmp prhex
  1292                          amod11
  1293  0960 a00300             	ldy #$0003
  1294  0963 842a               	sty scratch2			;number of bytes to bump offset
  1295  0965 a00200             	ldy #$0002
  1296  0968 b73a               	lda [mondump],y
  1297  096a eb                 	xba
  1298  096b 88                 	dey
  1299  096c b73a               	lda [mondump],y
  1300  096e 8014               	bra amod8nosign
  1301                          amod8
  1302  0970 a00200             	ldy #$0002
  1303  0973 842a               	sty scratch2
  1304  0975 a900               	lda #$00
  1305  0977 eb                 	xba						;clear high byte of A
  1306                          amod8a
  1307  0978 a00100             	ldy #$0001
  1308  097b b73a               	lda [mondump],y			;get rel byte
  1309  097d 1005               	bpl amod8nosign
  1310  097f 48                 	pha
  1311  0980 a9ff               	lda #$ff
  1312  0982 eb                 	xba						;sign extend if negative
  1313  0983 68                 	pla
  1314                          amod8nosign
  1315  0984 c230               	rep #$30
  1316                          	!al
  1317  0986 18                 	clc
  1318  0987 653a               	adc mondump				;add to our current disassembly address
  1319  0989 18                 	clc
  1320  098a 652a               	adc scratch2			;add offset for instruction size
  1321  098c aa                 	tax
  1322  098d e220               	sep #$20
  1323                          	!as
  1324  098f a924               	lda #'$'
  1325  0991 8f12fc1b           	sta IO_CON_CHAROUT
  1326  0995 8f13fc1b           	sta IO_CON_REGISTER
  1327  0999 20e006             	jsr prhex16
  1328  099c 60                 	rts
  1329                          amod9
  1330  099d a928               	lda #'('
  1331  099f 8f12fc1b           	sta IO_CON_CHAROUT
  1332  09a3 8f13fc1b           	sta IO_CON_REGISTER
  1333  09a7 a924               	lda #'$'
  1334  09a9 8f12fc1b           	sta IO_CON_CHAROUT
  1335  09ad 8f13fc1b           	sta IO_CON_REGISTER
  1336  09b1 a00100             	ldy #$0001
  1337  09b4 b73a               	lda [mondump],y
  1338  09b6 20ea06             	jsr prhex
  1339  09b9 a929               	lda #')'
  1340  09bb 8f12fc1b           	sta IO_CON_CHAROUT
  1341  09bf 8f13fc1b           	sta IO_CON_REGISTER
  1342  09c3 a92c               	lda #','
  1343  09c5 8f12fc1b           	sta IO_CON_CHAROUT
  1344  09c9 8f13fc1b           	sta IO_CON_REGISTER
  1345  09cd a959               	lda #'Y'
  1346  09cf 8f12fc1b           	sta IO_CON_CHAROUT
  1347  09d3 8f13fc1b           	sta IO_CON_REGISTER
  1348  09d7 60                 	rts
  1349                          amoda
  1350  09d8 a928               	lda #'('
  1351  09da 8f12fc1b           	sta IO_CON_CHAROUT
  1352  09de 8f13fc1b           	sta IO_CON_REGISTER
  1353  09e2 a924               	lda #'$'
  1354  09e4 8f12fc1b           	sta IO_CON_CHAROUT
  1355  09e8 8f13fc1b           	sta IO_CON_REGISTER
  1356  09ec a00100             	ldy #$0001
  1357  09ef b73a               	lda [mondump],y
  1358  09f1 20ea06             	jsr prhex
  1359  09f4 a929               	lda #')'
  1360  09f6 8f12fc1b           	sta IO_CON_CHAROUT
  1361  09fa 8f13fc1b           	sta IO_CON_REGISTER
  1362  09fe 60                 	rts
  1363                          amodb
  1364  09ff a928               	lda #'('
  1365  0a01 8f12fc1b           	sta IO_CON_CHAROUT
  1366  0a05 8f13fc1b           	sta IO_CON_REGISTER
  1367  0a09 a924               	lda #'$'
  1368  0a0b 8f12fc1b           	sta IO_CON_CHAROUT
  1369  0a0f 8f13fc1b           	sta IO_CON_REGISTER
  1370  0a13 a00100             	ldy #$0001
  1371  0a16 b73a               	lda [mondump],y
  1372  0a18 20ea06             	jsr prhex
  1373  0a1b a92c               	lda #','
  1374  0a1d 8f12fc1b           	sta IO_CON_CHAROUT
  1375  0a21 8f13fc1b           	sta IO_CON_REGISTER
  1376  0a25 a953               	lda #'S'
  1377  0a27 8f12fc1b           	sta IO_CON_CHAROUT
  1378  0a2b 8f13fc1b           	sta IO_CON_REGISTER
  1379  0a2f a929               	lda #')'
  1380  0a31 8f12fc1b           	sta IO_CON_CHAROUT
  1381  0a35 8f13fc1b           	sta IO_CON_REGISTER
  1382  0a39 a92c               	lda #','
  1383  0a3b 8f12fc1b           	sta IO_CON_CHAROUT
  1384  0a3f 8f13fc1b           	sta IO_CON_REGISTER
  1385  0a43 a959               	lda #'Y'
  1386  0a45 8f12fc1b           	sta IO_CON_CHAROUT
  1387  0a49 8f13fc1b           	sta IO_CON_REGISTER
  1388  0a4d 60                 	rts
  1389                          amodc
  1390  0a4e a924               	lda #'$'
  1391  0a50 8f12fc1b           	sta IO_CON_CHAROUT
  1392  0a54 8f13fc1b           	sta IO_CON_REGISTER
  1393  0a58 a00100             	ldy #$0001
  1394  0a5b b73a               	lda [mondump],y
  1395  0a5d 20ea06             	jsr prhex
  1396  0a60 a92c               	lda #','
  1397  0a62 8f12fc1b           	sta IO_CON_CHAROUT
  1398  0a66 8f13fc1b           	sta IO_CON_REGISTER
  1399  0a6a a958               	lda #'X'
  1400  0a6c 8f12fc1b           	sta IO_CON_CHAROUT
  1401  0a70 8f13fc1b           	sta IO_CON_REGISTER
  1402  0a74 60                 	rts
  1403                          amodd
  1404  0a75 a95b               	lda #'['
  1405  0a77 8f12fc1b           	sta IO_CON_CHAROUT
  1406  0a7b 8f13fc1b           	sta IO_CON_REGISTER
  1407  0a7f a924               	lda #'$'
  1408  0a81 8f12fc1b           	sta IO_CON_CHAROUT
  1409  0a85 8f13fc1b           	sta IO_CON_REGISTER
  1410  0a89 a00100             	ldy #$0001
  1411  0a8c b73a               	lda [mondump],y
  1412  0a8e 20ea06             	jsr prhex
  1413  0a91 a95d               	lda #']'
  1414  0a93 8f12fc1b           	sta IO_CON_CHAROUT
  1415  0a97 8f13fc1b           	sta IO_CON_REGISTER
  1416  0a9b a92c               	lda #','
  1417  0a9d 8f12fc1b           	sta IO_CON_CHAROUT
  1418  0aa1 8f13fc1b           	sta IO_CON_REGISTER
  1419  0aa5 a959               	lda #'Y'
  1420  0aa7 8f12fc1b           	sta IO_CON_CHAROUT
  1421  0aab 8f13fc1b           	sta IO_CON_REGISTER
  1422  0aaf 60                 	rts
  1423                          amode
  1424  0ab0 a924               	lda #'$'
  1425  0ab2 8f12fc1b           	sta IO_CON_CHAROUT
  1426  0ab6 8f13fc1b           	sta IO_CON_REGISTER
  1427  0aba a00200             	ldy #$0002
  1428  0abd b73a               	lda [mondump],y
  1429  0abf 20ea06             	jsr prhex
  1430  0ac2 88                 	dey
  1431  0ac3 b73a               	lda [mondump],y
  1432  0ac5 20ea06             	jsr prhex
  1433  0ac8 a92c               	lda #','
  1434  0aca 8f12fc1b           	sta IO_CON_CHAROUT
  1435  0ace 8f13fc1b           	sta IO_CON_REGISTER
  1436  0ad2 a958               	lda #'X'
  1437  0ad4 8f12fc1b           	sta IO_CON_CHAROUT
  1438  0ad8 8f13fc1b           	sta IO_CON_REGISTER
  1439  0adc 60                 	rts
  1440                          amodf
  1441  0add a924               	lda #'$'
  1442  0adf 8f12fc1b           	sta IO_CON_CHAROUT
  1443  0ae3 8f13fc1b           	sta IO_CON_REGISTER
  1444  0ae7 a00200             	ldy #$0002
  1445  0aea b73a               	lda [mondump],y
  1446  0aec 20ea06             	jsr prhex
  1447  0aef 88                 	dey
  1448  0af0 b73a               	lda [mondump],y
  1449  0af2 20ea06             	jsr prhex
  1450  0af5 a92c               	lda #','
  1451  0af7 8f12fc1b           	sta IO_CON_CHAROUT
  1452  0afb 8f13fc1b           	sta IO_CON_REGISTER
  1453  0aff a959               	lda #'Y'
  1454  0b01 8f12fc1b           	sta IO_CON_CHAROUT
  1455  0b05 8f13fc1b           	sta IO_CON_REGISTER
  1456  0b09 60                 	rts
  1457                          amod10
  1458  0b0a a924               	lda #'$'
  1459  0b0c 8f12fc1b           	sta IO_CON_CHAROUT
  1460  0b10 8f13fc1b           	sta IO_CON_REGISTER
  1461  0b14 a00300             	ldy #$0003
  1462  0b17 b73a               	lda [mondump],y
  1463  0b19 20ea06             	jsr prhex
  1464  0b1c 88                 	dey
  1465  0b1d b73a               	lda [mondump],y
  1466  0b1f 20ea06             	jsr prhex
  1467  0b22 88                 	dey
  1468  0b23 b73a               	lda [mondump],y
  1469  0b25 20ea06             	jsr prhex
  1470  0b28 a92c               	lda #','
  1471  0b2a 8f12fc1b           	sta IO_CON_CHAROUT
  1472  0b2e 8f13fc1b           	sta IO_CON_REGISTER
  1473  0b32 a958               	lda #'X'
  1474  0b34 8f12fc1b           	sta IO_CON_CHAROUT
  1475  0b38 8f13fc1b           	sta IO_CON_REGISTER
  1476  0b3c 60                 	rts
  1477                          amod12
  1478  0b3d a928               	lda #'('
  1479  0b3f 8f12fc1b           	sta IO_CON_CHAROUT
  1480  0b43 8f13fc1b           	sta IO_CON_REGISTER
  1481  0b47 a924               	lda #'$'
  1482  0b49 8f12fc1b           	sta IO_CON_CHAROUT
  1483  0b4d 8f13fc1b           	sta IO_CON_REGISTER
  1484  0b51 a00200             	ldy #$0002
  1485  0b54 b73a               	lda [mondump],y
  1486  0b56 20ea06             	jsr prhex
  1487  0b59 88                 	dey
  1488  0b5a b73a               	lda [mondump],y
  1489  0b5c 20ea06             	jsr prhex
  1490  0b5f a929               	lda #')'
  1491  0b61 8f12fc1b           	sta IO_CON_CHAROUT
  1492  0b65 8f13fc1b           	sta IO_CON_REGISTER
  1493  0b69 60                 	rts
  1494                          amod13
  1495  0b6a a928               	lda #'('
  1496  0b6c 8f12fc1b           	sta IO_CON_CHAROUT
  1497  0b70 8f13fc1b           	sta IO_CON_REGISTER
  1498  0b74 a924               	lda #'$'
  1499  0b76 8f12fc1b           	sta IO_CON_CHAROUT
  1500  0b7a 8f13fc1b           	sta IO_CON_REGISTER
  1501  0b7e a00200             	ldy #$0002
  1502  0b81 b73a               	lda [mondump],y
  1503  0b83 20ea06             	jsr prhex
  1504  0b86 88                 	dey
  1505  0b87 b73a               	lda [mondump],y
  1506  0b89 20ea06             	jsr prhex
  1507  0b8c a92c               	lda #','
  1508  0b8e 8f12fc1b           	sta IO_CON_CHAROUT
  1509  0b92 8f13fc1b           	sta IO_CON_REGISTER
  1510  0b96 a958               	lda #'X'
  1511  0b98 8f12fc1b           	sta IO_CON_CHAROUT
  1512  0b9c 8f13fc1b           	sta IO_CON_REGISTER
  1513  0ba0 a929               	lda #')'
  1514  0ba2 8f12fc1b           	sta IO_CON_CHAROUT
  1515  0ba6 8f13fc1b           	sta IO_CON_REGISTER
  1516  0baa 60                 	rts
  1517                          amod14
  1518  0bab a924               	lda #'$'
  1519  0bad 8f12fc1b           	sta IO_CON_CHAROUT
  1520  0bb1 8f13fc1b           	sta IO_CON_REGISTER
  1521  0bb5 a00100             	ldy #$0001
  1522  0bb8 b73a               	lda [mondump],y
  1523  0bba 20ea06             	jsr prhex
  1524  0bbd a92c               	lda #','
  1525  0bbf 8f12fc1b           	sta IO_CON_CHAROUT
  1526  0bc3 8f13fc1b           	sta IO_CON_REGISTER
  1527  0bc7 a959               	lda #'Y'
  1528  0bc9 8f12fc1b           	sta IO_CON_CHAROUT
  1529  0bcd 8f13fc1b           	sta IO_CON_REGISTER
  1530  0bd1 60                 	rts
  1531                          	
  1532                          						;test branches for disassembly purposes..
  1533  0bd2 70d7               	bvs amod14
  1534  0bd4 7010               	bvs is816
  1535  0bd6 7092               	bvs amod13
  1536  0bd8 703d               	bvs listamod
  1537  0bda 6260ff             	per amod12
  1538  0bdd 620600             	per is816
  1539  0be0 6227ff             	per amod10
  1540  0be3 623100             	per listamod
  1541                          	
  1542                          	!zone is816
  1543                          is816
  1544  0be6 48                 	pha
  1545  0be7 291f               	and #$1f
  1546  0be9 c909               	cmp #$09				;09, 29, 49, etc?
  1547  0beb d006               	bne .testx
  1548  0bed 242d               	bit alarge				;16 bit?
  1549  0bef 3020               	bmi .is16
  1550  0bf1 1018               	bpl .is8
  1551                          .testx
  1552  0bf3 68                 	pla
  1553  0bf4 48                 	pha
  1554  0bf5 c9a0               	cmp #$a0
  1555  0bf7 f00e               	beq .isx
  1556  0bf9 c9a2               	cmp #$a2
  1557  0bfb f00a               	beq .isx
  1558  0bfd c9c0               	cmp #$c0
  1559  0bff f006               	beq .isx
  1560  0c01 c9e0               	cmp #$e0
  1561  0c03 f002               	beq .isx
  1562  0c05 68                 	pla						;made it here, not an accumulator or index instruction
  1563  0c06 60                 	rts
  1564                          .isx
  1565  0c07 242e               	bit xlarge
  1566  0c09 3006               	bmi .is16				;or else fall thru
  1567                          .is8
  1568  0c0b a902               	lda #$2
  1569  0c0d 852f               	sta scratch1
  1570  0c0f 68                 	pla
  1571  0c10 60                 	rts
  1572                          .is16
  1573  0c11 a903               	lda #$3
  1574  0c13 852f               	sta scratch1
  1575  0c15 68                 	pla
  1576  0c16 60                 	rts
  1577                          	
  1578                          listamod
  1579  0c17 6d08               	!16 amod0			;$xx
  1580  0c19 8008               	!16 amod1			;($xx,X)
  1581  0c1b bb08               	!16 amod2			;x,S
  1582  0c1d d808               	!16 amod3			;[$xx]
  1583  0c1f fe08               	!16 amod4			;implied
  1584  0c21 ff08               	!16 amod5			;#$xx (or #$yyxx)
  1585  0c23 2a09               	!16 amod6			;$yyxx
  1586  0c25 4209               	!16 amod7			;$zzyyxx
  1587  0c27 7009               	!16 amod8			;rel8
  1588  0c29 9d09               	!16 amod9			;($xx),Y
  1589  0c2b d809               	!16 amoda			;($xx)
  1590  0c2d ff09               	!16 amodb			;(xx,S),Y
  1591  0c2f 4e0a               	!16 amodc			;$xx,X
  1592  0c31 750a               	!16 amodd			;[$xx],Y
  1593  0c33 b00a               	!16 amode			;$yyxx,X
  1594  0c35 dd0a               	!16 amodf			;$yyxx,Y
  1595  0c37 0a0b               	!16 amod10			;$zzyyxx,X
  1596  0c39 6009               	!16 amod11			;rel16
  1597  0c3b 3d0b               	!16 amod12			;($yyxx)
  1598  0c3d 6a0b               	!16 amod13			;($yyxx,X)
  1599  0c3f ab0b               	!16 amod14			;$xx,Y
  1600  0c41 5f0f               	!16 amod15			;[$yyxx]
  1601  0c43 7c0f               	!16 amod16			;$ss,$dd (MVN/MVP: source bank, destination bank)
  1602                          	
  1603                          mnemlenmode
  1604  0c45 40                 	!byte %01000000		;00 brk 2/$xx
  1605  0c46 41                 	!byte %01000001		;01 ora 2/($xx,x)
  1606  0c47 40                 	!byte %01000000		;02 cop 2/$xx
  1607  0c48 42                 	!byte %01000010		;03 ora 2/x,s
  1608  0c49 40                 	!byte %01000000		;04 tsb 2/$xx
  1609  0c4a 40                 	!byte %01000000		;05 ora 2/$xx
  1610  0c4b 40                 	!byte %01000000		;06 asl 2/$xx
  1611  0c4c 43                 	!byte %01000011		;07 ora 2/[$xx]
  1612  0c4d 24                 	!byte %00100100		;08 php 1
  1613  0c4e 45                 	!byte %01000101		;09 ora 2/#imm
  1614  0c4f 24                 	!byte %00100100		;0a asl 1
  1615  0c50 24                 	!byte %00100100		;0b phd 1
  1616  0c51 66                 	!byte %01100110		;0c tsb 3/$yyxx
  1617  0c52 66                 	!byte %01100110		;0d ora 3/$yyxx
  1618  0c53 66                 	!byte %01100110		;0e asl 3/$yyxx
  1619  0c54 87                 	!byte %10000111		;0f ora 4/$zzyyxx
  1620  0c55 48                 	!byte %01001000		;10 bpl 2/rel8
  1621  0c56 49                 	!byte %01001001		;11 ora 2/($xx),Y
  1622  0c57 4a                 	!byte %01001010		;12 ora 2/($xx)
  1623  0c58 4b                 	!byte %01001011		;13 ora 2/(x,s),Y
  1624  0c59 40                 	!byte %01000000		;14 trb 2/$xx
  1625  0c5a 4c                 	!byte %01001100		;15 ora 2/$xx,X
  1626  0c5b 4c                 	!byte %01001100		;16 asl 2/$xx,X
  1627  0c5c 4d                 	!byte %01001101		;17 ora 2/[$xx],Y
  1628  0c5d 24                 	!byte %00100100		;18 clc 1
  1629  0c5e 6f                 	!byte %01101111		;19 ora 3/$yyxx,Y
  1630  0c5f 24                 	!byte %00100100		;1a inc 1
  1631  0c60 24                 	!byte %00100100		;1b tcs 1
  1632  0c61 66                 	!byte %01100110		;1c trb 3/$yyxx
  1633  0c62 6e                 	!byte %01101110		;1d ora 3/$yyxx,X
  1634  0c63 6e                 	!byte %01101110		;1e asl 3/$yyxx,X
  1635  0c64 90                 	!byte %10010000		;1f ora 4/$zzyyxx,X
  1636  0c65 66                 	!byte %01100110		;20 jsr 3/$yyxx
  1637  0c66 41                 	!byte %01000001		;21 and 2/($xx,x)
  1638  0c67 87                 	!byte %10000111		;22 jsl 4/$zzyyxx
  1639  0c68 42                 	!byte %01000010		;23 and 2/x,s
  1640  0c69 40                 	!byte %01000000		;24 bit 2/$xx
  1641  0c6a 40                 	!byte %01000000		;25 and 2/$xx
  1642  0c6b 40                 	!byte %01000000		;26 rol 2/$xx
  1643  0c6c 43                 	!byte %01000011		;27 and 2/[$xx]
  1644  0c6d 24                 	!byte %00100100		;28 plp 1
  1645  0c6e 45                 	!byte %01000101		;29 and 2/#imm
  1646  0c6f 24                 	!byte %00100100		;2a rol 1
  1647  0c70 24                 	!byte %00100100		;2b pld 1
  1648  0c71 66                 	!byte %01100110		;2c bit 3/$yyxx
  1649  0c72 66                 	!byte %01100110		;2d and 3/$yyxx
  1650  0c73 66                 	!byte %01100110		;2e rol 3/$yyxx
  1651  0c74 87                 	!byte %10000111		;2f and 4/$zzyyxx
  1652  0c75 48                 	!byte %01001000		;30 bmi 2/rel8
  1653  0c76 49                 	!byte %01001001		;31 and 2/($xx),Y
  1654  0c77 4a                 	!byte %01001010		;32 and 2/($xx)
  1655  0c78 4b                 	!byte %01001011		;33 and 2/(x,s),Y
  1656  0c79 4c                 	!byte %01001100		;34 bit 2/$xx,X
  1657  0c7a 4c                 	!byte %01001100		;35 and 2/$xx,X
  1658  0c7b 4c                 	!byte %01001100		;36 rol 2/$xx,X
  1659  0c7c 4d                 	!byte %01001101		;37 and 2/[$xx],Y
  1660  0c7d 24                 	!byte %00100100		;38 sec 1
  1661  0c7e 6f                 	!byte %01101111		;39 and 3/$yyxx,Y
  1662  0c7f 24                 	!byte %00100100		;3a dec 1
  1663  0c80 24                 	!byte %00100100		;3b tsc 1
  1664  0c81 6e                 	!byte %01101110		;3c bit 3/$yyxx,X
  1665  0c82 6e                 	!byte %01101110		;3d and 3/$yyxx,X
  1666  0c83 6e                 	!byte %01101110		;3e rol 3/$yyxx,X
  1667  0c84 90                 	!byte %10010000		;3f and 4/$zzyyxx,X
  1668  0c85 24                 	!byte %00100100		;40 rti 1
  1669  0c86 41                 	!byte %01000001		;41 eor 2/($xx,x)
  1670  0c87 40                 	!byte %01000000		;42 wdm 2/$00
  1671  0c88 42                 	!byte %01000010		;43 eor 2/x,s
  1672  0c89 76                 	!byte %01110110		;44 mvp 3/$ss,$dd
  1673  0c8a 40                 	!byte %01000000		;45 eor 2/$xx
  1674  0c8b 40                 	!byte %01000000		;46 lsr 2/$xx
  1675  0c8c 43                 	!byte %01000011		;47 eor 2/[$xx]
  1676  0c8d 24                 	!byte %00100100		;48 pha 1
  1677  0c8e 45                 	!byte %01000101		;49 eor 2/#imm
  1678  0c8f 24                 	!byte %00100100		;4a lsr 1
  1679  0c90 24                 	!byte %00100100		;4b phk 1
  1680  0c91 66                 	!byte %01100110		;4c jmp 3/$yyxx
  1681  0c92 66                 	!byte %01100110		;4d eor 3/$yyxx
  1682  0c93 66                 	!byte %01100110		;4e lsr 3/$yyxx
  1683  0c94 87                 	!byte %10000111		;4f eor 4/$zzyyxx
  1684  0c95 48                 	!byte %01001000		;50 bvc 2/rel8
  1685  0c96 49                 	!byte %01001001		;51 eor 2/($xx),Y
  1686  0c97 4a                 	!byte %01001010		;52 eor 2/($xx)
  1687  0c98 4b                 	!byte %01001011		;53 eor 2/(x,s),Y
  1688  0c99 76                 	!byte %01110110		;54 mvn 3/$ss,$dd
  1689  0c9a 4c                 	!byte %01001100		;55 eor 2/$xx,X
  1690  0c9b 4c                 	!byte %01001100		;56 lsr 2/$xx,X
  1691  0c9c 4d                 	!byte %01001101		;57 eor 2/[$xx],Y
  1692  0c9d 24                 	!byte %00100100		;58 cli 1
  1693  0c9e 6f                 	!byte %01101111		;59 eor 3/$yyxx,Y
  1694  0c9f 24                 	!byte %00100100		;5a phy 1
  1695  0ca0 24                 	!byte %00100100		;5b tcd 1
  1696  0ca1 87                 	!byte %10000111		;5c jml 4/$zzyyxx
  1697  0ca2 6e                 	!byte %01101110		;5d eor 3/$yyxx,X
  1698  0ca3 6e                 	!byte %01101110		;5e lsr 3/$yyxx,X
  1699  0ca4 90                 	!byte %10010000		;5f eor 4/$zzyyxx,X
  1700  0ca5 24                 	!byte %00100100		;60 rts
  1701  0ca6 41                 	!byte %01000001		;61 adc 2/($xx,x)
  1702  0ca7 71                 	!byte %01110001		;62 per 3/rel16
  1703  0ca8 42                 	!byte %01000010		;63 adc 2/x,s
  1704  0ca9 40                 	!byte %01000000		;64 stz 2/$xx
  1705  0caa 40                 	!byte %01000000		;65 adc 2/$xx
  1706  0cab 40                 	!byte %01000000		;66 ror 2/$xx
  1707  0cac 43                 	!byte %01000011		;67 adc 2/[$xx]
  1708  0cad 24                 	!byte %00100100		;68 pla 1
  1709  0cae 45                 	!byte %01000101		;69 adc 2/#imm
  1710  0caf 24                 	!byte %00100100		;6a ror 1
  1711  0cb0 24                 	!byte %00100100		;6b rtl 1
  1712  0cb1 72                 	!byte %01110010		;6c jmp 3/($yyxx)
  1713  0cb2 66                 	!byte %01100110		;6d adc 3/$yyxx
  1714  0cb3 66                 	!byte %01100110		;6e ror 3/$yyxx
  1715  0cb4 87                 	!byte %10000111		;6f adc 4/$zzyyxx
  1716  0cb5 48                 	!byte %01001000		;70 bvs 2/rel8
  1717  0cb6 49                 	!byte %01001001		;71 adc 2/($xx),Y
  1718  0cb7 4a                 	!byte %01001010		;72 adc 2/($xx)
  1719  0cb8 4b                 	!byte %01001011		;73 adc 2/(x,s),Y
  1720  0cb9 4c                 	!byte %01001100		;74 stz 2/$xx,X
  1721  0cba 4c                 	!byte %01001100		;75 adc 2/$xx,X
  1722  0cbb 4c                 	!byte %01001100		;76 ror 2/$xx,X
  1723  0cbc 4d                 	!byte %01001101		;77 adc 2/[$xx],Y
  1724  0cbd 24                 	!byte %00100100		;78 sei 1
  1725  0cbe 6f                 	!byte %01101111		;79 adc 3/$yyxx,Y
  1726  0cbf 24                 	!byte %00100100		;7a ply 1
  1727  0cc0 24                 	!byte %00100100		;7b tdc 1
  1728  0cc1 73                 	!byte %01110011		;7c jmp 3/($yyxx,X)
  1729  0cc2 6e                 	!byte %01101110		;7d adc 3/$yyxx,X
  1730  0cc3 6e                 	!byte %01101110		;7e lsr 3/$yyxx,X
  1731  0cc4 90                 	!byte %10010000		;7f adc 4/$zzyyxx,X
  1732  0cc5 48                 	!byte %01001000		;80 bra 2/rel8
  1733  0cc6 41                 	!byte %01000001		;81 sta 2/($xx,x)
  1734  0cc7 71                 	!byte %01110001		;82 brl 3/rel16
  1735  0cc8 42                 	!byte %01000010		;83 sta 2/x,s
  1736  0cc9 40                 	!byte %01000000		;84 sty 2/$xx
  1737  0cca 40                 	!byte %01000000		;85 sta 2/$xx
  1738  0ccb 40                 	!byte %01000000		;86 stx 2/$xx
  1739  0ccc 43                 	!byte %01000011		;87 sta 2/[$xx]
  1740  0ccd 24                 	!byte %00100100		;88 dey 1
  1741  0cce 45                 	!byte %01000101		;89 bit 2/#imm
  1742  0ccf 24                 	!byte %00100100		;8a txa 1
  1743  0cd0 24                 	!byte %00100100		;8b phb 1
  1744  0cd1 66                 	!byte %01100110		;8c sty 3/$yyxx
  1745  0cd2 66                 	!byte %01100110		;8d sta 3/$yyxx
  1746  0cd3 66                 	!byte %01100110		;8e stx 3/$yyxx
  1747  0cd4 87                 	!byte %10000111		;8f sta 4/$zzyyxx
  1748  0cd5 48                 	!byte %01001000		;90 bcc 2/rel8
  1749  0cd6 49                 	!byte %01001001		;91 sta 2/($xx),Y
  1750  0cd7 4a                 	!byte %01001010		;92 sta 2/($xx)
  1751  0cd8 4b                 	!byte %01001011		;93 sta 2/(x,s),Y
  1752  0cd9 4c                 	!byte %01001100		;94 sty 2/$xx,X
  1753  0cda 4c                 	!byte %01001100		;95 sta 2/$xx,X
  1754  0cdb 54                 	!byte %01010100		;96 stx 2/$xx,Y
  1755  0cdc 4d                 	!byte %01001101		;97 sta 2/[$xx],Y
  1756  0cdd 24                 	!byte %00100100		;98 txa 1
  1757  0cde 6f                 	!byte %01101111		;99 sta 3/$yyxx,Y
  1758  0cdf 24                 	!byte %00100100		;9a txs 1
  1759  0ce0 24                 	!byte %00100100		;9b txy 1
  1760  0ce1 66                 	!byte %01100110		;9c stz 3/$yyxx
  1761  0ce2 6e                 	!byte %01101110		;9d sta 3/$yyxx,X
  1762  0ce3 6e                 	!byte %01101110		;9e stz 3/$yyxx,X
  1763  0ce4 90                 	!byte %10010000		;9f sta 4/$zzyyxx,X
  1764  0ce5 45                 	!byte %01000101		;a0 ldy 2/#imm
  1765  0ce6 41                 	!byte %01000001		;a1 lda 2/($xx,x)
  1766  0ce7 45                 	!byte %01000101		;a2 ldx 2/#imm
  1767  0ce8 42                 	!byte %01000010		;a3 lda 2/x,s
  1768  0ce9 40                 	!byte %01000000		;a4 ldy 2/$xx
  1769  0cea 40                 	!byte %01000000		;a5 sta 2/$xx
  1770  0ceb 40                 	!byte %01000000		;a6 ldx 2/$xx
  1771  0cec 43                 	!byte %01000011		;a7 lda 2/[$xx]
  1772  0ced 24                 	!byte %00100100		;a8 tay 1
  1773  0cee 45                 	!byte %01000101		;a9 lda 2/#imm
  1774  0cef 24                 	!byte %00100100		;aa tax 1
  1775  0cf0 24                 	!byte %00100100		;ab plb 1
  1776  0cf1 66                 	!byte %01100110		;ac ldy 3/$yyxx
  1777  0cf2 66                 	!byte %01100110		;ad lda 3/$yyxx
  1778  0cf3 66                 	!byte %01100110		;ae ldx 3/$yyxx
  1779  0cf4 87                 	!byte %10000111		;af lda 4/$zzyyxx
  1780  0cf5 48                 	!byte %01001000		;b0 bcs 2/rel8
  1781  0cf6 49                 	!byte %01001001		;b1 lda 2/($xx),Y
  1782  0cf7 4a                 	!byte %01001010		;b2 lda 2/($xx)
  1783  0cf8 4b                 	!byte %01001011		;b3 lda 2/(x,s),Y
  1784  0cf9 4c                 	!byte %01001100		;b4 ldy 2/$xx,X
  1785  0cfa 4c                 	!byte %01001100		;b5 lda 2/$xx,X
  1786  0cfb 54                 	!byte %01010100		;b6 ldx 2/$xx,Y
  1787  0cfc 4d                 	!byte %01001101		;b7 lda 2/[$xx],Y
  1788  0cfd 24                 	!byte %00100100		;b8 clv 1
  1789  0cfe 6f                 	!byte %01101111		;b9 lda 3/$yyxx,Y
  1790  0cff 24                 	!byte %00100100		;ba tsx 1
  1791  0d00 24                 	!byte %00100100		;bb tyx 1
  1792  0d01 6e                 	!byte %01101110		;bc ldy 3/$yyxx,X
  1793  0d02 6e                 	!byte %01101110		;bd lda 3/$yyxx,X
  1794  0d03 6f                 	!byte %01101111		;be ldx 3/$yyxx,Y
  1795  0d04 90                 	!byte %10010000		;bf lda 4/$zzyyxx,X
  1796  0d05 45                 	!byte %01000101		;c0 cpy 2/#imm
  1797  0d06 41                 	!byte %01000001		;c1 cmp 2/($xx,x)
  1798  0d07 45                 	!byte %01000101		;c2 rep 2/#imm
  1799  0d08 42                 	!byte %01000010		;c3 cmp 2/x,s
  1800  0d09 40                 	!byte %01000000		;c4 cpx 2/$xx
  1801  0d0a 40                 	!byte %01000000		;c5 cmp 2/$xx
  1802  0d0b 40                 	!byte %01000000		;c6 dec 2/$xx
  1803  0d0c 43                 	!byte %01000011		;c7 cmp 2/[$xx]
  1804  0d0d 24                 	!byte %00100100		;c8 iny 1
  1805  0d0e 45                 	!byte %01000101		;c9 cmp 2/#imm
  1806  0d0f 24                 	!byte %00100100		;ca dex 1
  1807  0d10 24                 	!byte %00100100		;cb wai 1
  1808  0d11 66                 	!byte %01100110		;cc cpy 3/$yyxx
  1809  0d12 66                 	!byte %01100110		;cd cmp 3/$yyxx
  1810  0d13 66                 	!byte %01100110		;ce dec 3/$yyxx
  1811  0d14 87                 	!byte %10000111		;cf cmp 4/$zzyyxx
  1812  0d15 48                 	!byte %01001000		;d0 bne 2/rel8
  1813  0d16 49                 	!byte %01001001		;d1 cmp 2/($xx),Y
  1814  0d17 4a                 	!byte %01001010		;d2 cmp 2/($xx)
  1815  0d18 4b                 	!byte %01001011		;d3 cmp 2/(x,s),Y
  1816  0d19 4a                 	!byte %01001010		;d4 pei 2/($xx)
  1817  0d1a 4c                 	!byte %01001100		;d5 cmp 2/$xx,X
  1818  0d1b 4c                 	!byte %01001100		;d6 dec 2/$xx,X
  1819  0d1c 4d                 	!byte %01001101		;d7 cmp 2/[$xx],Y
  1820  0d1d 24                 	!byte %00100100		;d8 cld 1
  1821  0d1e 6f                 	!byte %01101111		;d9 cmp 3/$yyxx,Y
  1822  0d1f 24                 	!byte %00100100		;da phx 1
  1823  0d20 24                 	!byte %00100100		;db stp 1
  1824  0d21 75                 	!byte %01110101		;dc jml 3/[$yyxx]
  1825  0d22 6e                 	!byte %01101110		;dd cmp 3/$yyxx,X
  1826  0d23 6e                 	!byte %01101110		;de dec 3/$yyxx,X
  1827  0d24 90                 	!byte %10010000		;df cmp 4/$zzyyxx,X
  1828  0d25 45                 	!byte %01000101		;e0 cpx 2/#imm
  1829  0d26 41                 	!byte %01000001		;e1 sbc 2/($xx,x)
  1830  0d27 45                 	!byte %01000101		;e2 sep 2/#imm
  1831  0d28 42                 	!byte %01000010		;e3 sbc 2/x,s
  1832  0d29 40                 	!byte %01000000		;e4 cpx 2/$xx
  1833  0d2a 40                 	!byte %01000000		;e5 sbc 2/$xx
  1834  0d2b 40                 	!byte %01000000		;e6 inc 2/$xx
  1835  0d2c 43                 	!byte %01000011		;e7 sbc 2/[$xx]
  1836  0d2d 24                 	!byte %00100100		;e8 inx 1
  1837  0d2e 45                 	!byte %01000101		;e9 sbc 2/#imm
  1838  0d2f 24                 	!byte %00100100		;ea nop 1
  1839  0d30 24                 	!byte %00100100		;eb xba 1
  1840  0d31 66                 	!byte %01100110		;ec cpx 3/$yyxx
  1841  0d32 66                 	!byte %01100110		;ed sbc 3/$yyxx
  1842  0d33 66                 	!byte %01100110		;ee inc 3/$yyxx
  1843  0d34 87                 	!byte %10000111		;ef sbc 4/$zzyyxx
  1844  0d35 48                 	!byte %01001000		;f0 beq 2/rel8
  1845  0d36 49                 	!byte %01001001		;f1 sbc 2/($xx),Y
  1846  0d37 4a                 	!byte %01001010		;f2 sbc 2/($xx)
  1847  0d38 4b                 	!byte %01001011		;f3 sbc 2/(x,s),Y
  1848  0d39 66                 	!byte %01100110		;f4 pea 3/$yyxx
  1849  0d3a 4c                 	!byte %01001100		;f5 sbc 2/$xx,X
  1850  0d3b 4c                 	!byte %01001100		;f6 inc 2/$xx,X
  1851  0d3c 4d                 	!byte %01001101		;f7 sbc 2/[$xx],Y
  1852  0d3d 24                 	!byte %00100100		;f8 sed 1
  1853  0d3e 6f                 	!byte %01101111		;f9 sbc 3/$yyxx,Y
  1854  0d3f 24                 	!byte %00100100		;fa plx 1
  1855  0d40 24                 	!byte %00100100		;fb xce 1
  1856  0d41 73                 	!byte %01110011		;fc jsr 3/($yyxx)
  1857  0d42 6e                 	!byte %01101110		;fd sbc 3/$yyxx,X
  1858  0d43 6e                 	!byte %01101110		;fe inc 3/$yyxx,X
  1859  0d44 90                 	!byte %10010000		;ff sbc 4/$zzyyxx,X
  1860                          mnemlist
  1861  0d45 00                 	!byte $00			;00 brk
  1862  0d46 02                 	!byte $02			;01 ora
  1863  0d47 01                 	!byte $01			;02 cop
  1864  0d48 02                 	!byte $02			;03 ora
  1865  0d49 03                 	!byte $03			;04 tsb
  1866  0d4a 02                 	!byte $02			;05 ora
  1867  0d4b 04                 	!byte $04			;06 asl
  1868  0d4c 02                 	!byte $02			;07 ora
  1869  0d4d 05                 	!byte $05			;08 php
  1870  0d4e 02                 	!byte $02			;09 ora
  1871  0d4f 04                 	!byte $04			;0a asl
  1872  0d50 06                 	!byte $06			;0b phd
  1873  0d51 03                 	!byte $03			;0c tsb
  1874  0d52 02                 	!byte $02			;0d ora
  1875  0d53 04                 	!byte $04			;0e asl
  1876  0d54 02                 	!byte $02			;0f ora
  1877  0d55 07                 	!byte $07			;10 bpl
  1878  0d56 02                 	!byte $02			;11 ora
  1879  0d57 02                 	!byte $02			;12 ora
  1880  0d58 02                 	!byte $02			;13 ora
  1881  0d59 08                 	!byte $08			;14 trb
  1882  0d5a 02                 	!byte $02			;15 ora
  1883  0d5b 04                 	!byte $04			;16 asl
  1884  0d5c 02                 	!byte $02			;17 ora
  1885  0d5d 09                 	!byte $09			;18 clc
  1886  0d5e 02                 	!byte $02			;19 ora
  1887  0d5f 0a                 	!byte $0a			;1a inc
  1888  0d60 0b                 	!byte $0b			;1b tcs
  1889  0d61 08                 	!byte $08			;1c trb
  1890  0d62 02                 	!byte $02			;1d ora
  1891  0d63 04                 	!byte $04			;1e asl
  1892  0d64 02                 	!byte $02			;1f ora
  1893  0d65 0d                 	!byte $0d			;20 jsr
  1894  0d66 0c                 	!byte $0c			;21 and
  1895  0d67 0e                 	!byte $0e			;22 jsl
  1896  0d68 0c                 	!byte $0c			;23 and
  1897  0d69 10                 	!byte $10			;24 bit
  1898  0d6a 0c                 	!byte $0c			;25 and
  1899  0d6b 11                 	!byte $11			;26 rol
  1900  0d6c 0c                 	!byte $0c			;27 and
  1901  0d6d 12                 	!byte $12			;28 plp
  1902  0d6e 0c                 	!byte $0c			;29 and
  1903  0d6f 11                 	!byte $11			;2a rol
  1904  0d70 13                 	!byte $13			;2b pld
  1905  0d71 10                 	!byte $10			;2c bit
  1906  0d72 0c                 	!byte $0c			;2d and
  1907  0d73 11                 	!byte $11			;2e rol
  1908  0d74 0c                 	!byte $0c			;2f and
  1909  0d75 14                 	!byte $14			;30 bmi
  1910  0d76 0c                 	!byte $0c			;31 and
  1911  0d77 0c                 	!byte $0c			;32 and
  1912  0d78 0c                 	!byte $0c			;33 and
  1913  0d79 10                 	!byte $10			;34 bit
  1914  0d7a 0c                 	!byte $0c			;35 and
  1915  0d7b 11                 	!byte $11			;36 rol
  1916  0d7c 0c                 	!byte $0c			;37 and
  1917  0d7d 15                 	!byte $15			;38 sec
  1918  0d7e 0c                 	!byte $0c			;39 and
  1919  0d7f 0f                 	!byte $0f			;3a dec
  1920  0d80 16                 	!byte $16			;3b tsc
  1921  0d81 10                 	!byte $10			;3c bit
  1922  0d82 0c                 	!byte $0c			;3d and
  1923  0d83 11                 	!byte $11			;3e rol
  1924  0d84 0c                 	!byte $0c			;3f and
  1925  0d85 17                 	!byte $17			;40 rti
  1926  0d86 18                 	!byte $18			;41 eor
  1927  0d87 19                 	!byte $19			;42 wdm
  1928  0d88 18                 	!byte $18			;43 eor
  1929  0d89 5c                 	!byte $5c			;44 mvp
  1930  0d8a 18                 	!byte $18			;45 eor
  1931  0d8b 1a                 	!byte $1a			;46 lsr
  1932  0d8c 18                 	!byte $18			;47 eor
  1933  0d8d 1b                 	!byte $1b			;48 pha
  1934  0d8e 18                 	!byte $18			;49 eor
  1935  0d8f 1a                 	!byte $1a			;4a lsr
  1936  0d90 1c                 	!byte $1c			;4b phk
  1937  0d91 1d                 	!byte $1d			;4c jmp
  1938  0d92 18                 	!byte $18			;4d eor
  1939  0d93 1a                 	!byte $1a			;4e lsr
  1940  0d94 18                 	!byte $18			;4f eor
  1941  0d95 1e                 	!byte $1e			;50 bvc
  1942  0d96 18                 	!byte $18			;51 eor
  1943  0d97 18                 	!byte $18			;52 eor
  1944  0d98 18                 	!byte $18			;53 eor
  1945  0d99 5d                 	!byte $5d			;54 mvn
  1946  0d9a 18                 	!byte $18			;55 eor
  1947  0d9b 1a                 	!byte $1a			;56 lsr
  1948  0d9c 18                 	!byte $18			;57 eor
  1949  0d9d 1f                 	!byte $1f			;58 cli
  1950  0d9e 18                 	!byte $18			;59 eor
  1951  0d9f 20                 	!byte $20			;5a phy
  1952  0da0 21                 	!byte $21			;5b tcd
  1953  0da1 22                 	!byte $22			;5c jml
  1954  0da2 18                 	!byte $18			;5d eor
  1955  0da3 1a                 	!byte $1a			;5e lsr
  1956  0da4 18                 	!byte $18			;5f eor
  1957  0da5 23                 	!byte $23			;60 rts
  1958  0da6 24                 	!byte $24			;61 adc
  1959  0da7 25                 	!byte $25			;62 per
  1960  0da8 24                 	!byte $24			;63 adc
  1961  0da9 26                 	!byte $26			;64 stz
  1962  0daa 24                 	!byte $24			;65 adc
  1963  0dab 27                 	!byte $27			;66 ror
  1964  0dac 24                 	!byte $24			;67 adc
  1965  0dad 28                 	!byte $28			;68 pla
  1966  0dae 24                 	!byte $24			;69 adc
  1967  0daf 27                 	!byte $27			;6a ror
  1968  0db0 29                 	!byte $29			;6b rtl
  1969  0db1 1d                 	!byte $1d			;6c jmp
  1970  0db2 24                 	!byte $24			;6d adc
  1971  0db3 27                 	!byte $27			;6e ror
  1972  0db4 24                 	!byte $24			;6f adc
  1973  0db5 2a                 	!byte $2a			;70 bvs
  1974  0db6 24                 	!byte $24			;71 adc
  1975  0db7 24                 	!byte $24			;72 adc
  1976  0db8 24                 	!byte $24			;73 adc
  1977  0db9 26                 	!byte $26			;74 stz
  1978  0dba 24                 	!byte $24			;75 adc
  1979  0dbb 27                 	!byte $27			;76 ror
  1980  0dbc 24                 	!byte $24			;77 adc
  1981  0dbd 2b                 	!byte $2b			;78 sei
  1982  0dbe 24                 	!byte $24			;79 adc
  1983  0dbf 2c                 	!byte $2c			;7a ply
  1984  0dc0 2d                 	!byte $2d			;7b tdc
  1985  0dc1 1d                 	!byte $1d			;7c jmp
  1986  0dc2 24                 	!byte $24			;7d adc
  1987  0dc3 27                 	!byte $27			;7e ror
  1988  0dc4 24                 	!byte $24			;7f adc
  1989  0dc5 2e                 	!byte $2e			;80 bra
  1990  0dc6 2f                 	!byte $2f			;81 sta
  1991  0dc7 30                 	!byte $30			;82 brl
  1992  0dc8 2f                 	!byte $2f			;83 sta
  1993  0dc9 31                 	!byte $31			;84 sty
  1994  0dca 2f                 	!byte $2f			;85 sta
  1995  0dcb 32                 	!byte $32			;86 stx
  1996  0dcc 2f                 	!byte $2f			;87 sta
  1997  0dcd 33                 	!byte $33			;88 dey
  1998  0dce 10                 	!byte $10			;89 bit
  1999  0dcf 34                 	!byte $34			;8a txa
  2000  0dd0 35                 	!byte $35			;8b phb
  2001  0dd1 31                 	!byte $31			;8c sty
  2002  0dd2 2f                 	!byte $2f			;8d sta
  2003  0dd3 32                 	!byte $32			;8e stx
  2004  0dd4 2f                 	!byte $2f			;8f sta
  2005  0dd5 36                 	!byte $36			;90 bcc
  2006  0dd6 2f                 	!byte $2f			;91 sta
  2007  0dd7 2f                 	!byte $2f			;92 sta
  2008  0dd8 2f                 	!byte $2f			;93 sta
  2009  0dd9 31                 	!byte $31			;94 sty
  2010  0dda 2f                 	!byte $2f			;95 sta
  2011  0ddb 32                 	!byte $32			;96 stx
  2012  0ddc 2f                 	!byte $2f			;97 sta
  2013  0ddd 37                 	!byte $37			;98 tya
  2014  0dde 2f                 	!byte $2f			;99 sta
  2015  0ddf 38                 	!byte $38			;9a txs
  2016  0de0 39                 	!byte $39			;9b txy
  2017  0de1 26                 	!byte $26			;9c stz
  2018  0de2 2f                 	!byte $2f			;9d sta
  2019  0de3 26                 	!byte $26			;9e stz
  2020  0de4 2f                 	!byte $2f			;9f sta
  2021  0de5 3c                 	!byte $3c			;a0 ldy
  2022  0de6 3a                 	!byte $3a			;a1 lda
  2023  0de7 3b                 	!byte $3b			;a2 ldx
  2024  0de8 3a                 	!byte $3a			;a3 lda
  2025  0de9 3c                 	!byte $3c			;a4 ldy
  2026  0dea 3a                 	!byte $3a			;a5 lda
  2027  0deb 3b                 	!byte $3b			;a6 ldx
  2028  0dec 3a                 	!byte $3a			;a7 lda
  2029  0ded 3d                 	!byte $3d			;a8 tay
  2030  0dee 3a                 	!byte $3a			;a9 lda
  2031  0def 3e                 	!byte $3e			;aa tax
  2032  0df0 3f                 	!byte $3f			;ab plb
  2033  0df1 3c                 	!byte $3c			;ac ldy
  2034  0df2 3a                 	!byte $3a			;ad lda
  2035  0df3 3b                 	!byte $3b			;ae ldx
  2036  0df4 3a                 	!byte $3a			;af lda
  2037  0df5 40                 	!byte $40			;b0 bcs
  2038  0df6 3a                 	!byte $3a			;b1 lda
  2039  0df7 3a                 	!byte $3a			;b2 lda
  2040  0df8 3a                 	!byte $3a			;b3 lda
  2041  0df9 3c                 	!byte $3c			;b4 ldy
  2042  0dfa 3a                 	!byte $3a			;b5 lda
  2043  0dfb 3b                 	!byte $3b			;b6 ldx
  2044  0dfc 3a                 	!byte $3a			;b7 lda
  2045  0dfd 41                 	!byte $41			;b8 clv
  2046  0dfe 3a                 	!byte $3a			;b9 lda
  2047  0dff 42                 	!byte $42			;ba tsx
  2048  0e00 43                 	!byte $43			;bb tyx
  2049  0e01 3c                 	!byte $3c			;bc ldy
  2050  0e02 3a                 	!byte $3a			;bd lda
  2051  0e03 3b                 	!byte $3b			;be ldx
  2052  0e04 3a                 	!byte $3a			;bf lda
  2053  0e05 46                 	!byte $46			;c0 cpy
  2054  0e06 44                 	!byte $44			;c1 cmp
  2055  0e07 47                 	!byte $47			;c2 rep
  2056  0e08 44                 	!byte $44			;c3 cmp
  2057  0e09 46                 	!byte $46			;c4 cpy
  2058  0e0a 44                 	!byte $44			;c5 cmp
  2059  0e0b 48                 	!byte $48			;c6 dec
  2060  0e0c 44                 	!byte $44			;c7 cmp
  2061  0e0d 49                 	!byte $49			;c8 iny
  2062  0e0e 44                 	!byte $44			;c9 cmp
  2063  0e0f 4a                 	!byte $4a			;ca dex
  2064  0e10 4b                 	!byte $4b			;cb wai
  2065  0e11 46                 	!byte $46			;cc cpy
  2066  0e12 44                 	!byte $44			;cd cmp
  2067  0e13 48                 	!byte $48			;ce dec
  2068  0e14 44                 	!byte $44			;cf cmp
  2069  0e15 4c                 	!byte $4c			;d0 bne
  2070  0e16 44                 	!byte $44			;d1 cmp
  2071  0e17 44                 	!byte $44			;d2 cmp
  2072  0e18 44                 	!byte $44			;d3 cmp
  2073  0e19 4d                 	!byte $4d			;d4 pei
  2074  0e1a 44                 	!byte $44			;d5 cmp
  2075  0e1b 48                 	!byte $48			;d6 dec
  2076  0e1c 44                 	!byte $44			;d7 cmp
  2077  0e1d 4e                 	!byte $4e			;d8 cld
  2078  0e1e 44                 	!byte $44			;d9 cmp
  2079  0e1f 4f                 	!byte $4f			;da phx
  2080  0e20 50                 	!byte $50			;db stp
  2081  0e21 22                 	!byte $22			;dc jml
  2082  0e22 44                 	!byte $44			;dd cmp
  2083  0e23 48                 	!byte $48			;de dec
  2084  0e24 44                 	!byte $44			;df cmp
  2085  0e25 51                 	!byte $51			;e0 cpx
  2086  0e26 45                 	!byte $45			;e1 sbc
  2087  0e27 52                 	!byte $52			;e2 sep
  2088  0e28 45                 	!byte $45			;e3 sbc
  2089  0e29 51                 	!byte $51			;e4 cpx
  2090  0e2a 45                 	!byte $45			;e5 sbc
  2091  0e2b 53                 	!byte $53			;e6 inc
  2092  0e2c 45                 	!byte $45			;e7 sbc
  2093  0e2d 54                 	!byte $54			;e8 inx
  2094  0e2e 45                 	!byte $45			;e9 sbc
  2095  0e2f 55                 	!byte $55			;ea nop
  2096  0e30 56                 	!byte $56			;eb xba
  2097  0e31 51                 	!byte $51			;ec cpx
  2098  0e32 45                 	!byte $45			;ed sbc
  2099  0e33 53                 	!byte $53			;ee inc
  2100  0e34 45                 	!byte $45			;ef sbc
  2101  0e35 57                 	!byte $57			;f0 beq
  2102  0e36 45                 	!byte $45			;f1 sbc
  2103  0e37 45                 	!byte $45			;f2 sbc
  2104  0e38 45                 	!byte $45			;f3 sbc
  2105  0e39 58                 	!byte $58			;f4 pea
  2106  0e3a 45                 	!byte $45			;f5 sbc
  2107  0e3b 53                 	!byte $53			;f6 inc
  2108  0e3c 45                 	!byte $45			;f7 sbc
  2109  0e3d 59                 	!byte $59			;f8 sed
  2110  0e3e 45                 	!byte $45			;f9 sbc
  2111  0e3f 5a                 	!byte $5a			;fa plx
  2112  0e40 5b                 	!byte $5b			;fb xce
  2113  0e41 0d                 	!byte $0d			;fc jsr
  2114  0e42 45                 	!byte $45			;fd sbc
  2115  0e43 53                 	!byte $53			;fe inc
  2116  0e44 45                 	!byte $45			;ff sbc
  2117                          mnems
  2118  0e45 42524b             	!tx "BRK"			;0
  2119  0e48 434f50             	!tx "COP"			;1
  2120  0e4b 4f5241             	!tx "ORA"			;2
  2121  0e4e 545342             	!tx "TSB"			;3
  2122  0e51 41534c             	!tx "ASL"			;4
  2123  0e54 504850             	!tx "PHP"			;5
  2124  0e57 504844             	!tx "PHD"			;6
  2125  0e5a 42504c             	!tx "BPL"			;7
  2126  0e5d 545242             	!tx "TRB"			;8
  2127  0e60 434c43             	!tx "CLC"			;9
  2128  0e63 494e43             	!tx "INC"			;a
  2129  0e66 544353             	!tx "TCS"			;b
  2130  0e69 414e44             	!tx "AND"			;c
  2131  0e6c 4a5352             	!tx "JSR"			;d
  2132  0e6f 4a534c             	!tx "JSL"			;e
  2133  0e72 444543             	!tx "DEC"			;f
  2134  0e75 424954             	!tx "BIT"			;10
  2135  0e78 524f4c             	!tx "ROL"			;11
  2136  0e7b 504c50             	!tx "PLP"			;12
  2137  0e7e 504c44             	!tx "PLD"			;13
  2138  0e81 424d49             	!tx "BMI"			;14
  2139  0e84 534543             	!tx "SEC"			;15
  2140  0e87 545343             	!tx "TSC"			;16
  2141  0e8a 525449             	!tx "RTI"			;17
  2142  0e8d 454f52             	!tx "EOR"			;18
  2143  0e90 57444d             	!tx "WDM"			;19
  2144  0e93 4c5352             	!tx "LSR"			;1a
  2145  0e96 504841             	!tx "PHA"			;1b
  2146  0e99 50484b             	!tx "PHK"			;1c
  2147  0e9c 4a4d50             	!tx "JMP"			;1d
  2148  0e9f 425643             	!tx "BVC"			;1e
  2149  0ea2 434c49             	!tx "CLI"			;1f
  2150  0ea5 504859             	!tx "PHY"			;20
  2151  0ea8 544344             	!tx "TCD"			;21
  2152  0eab 4a4d4c             	!tx "JML"			;22
  2153  0eae 525453             	!tx "RTS"			;23
  2154  0eb1 414443             	!tx "ADC"			;24
  2155  0eb4 504552             	!tx "PER"			;25
  2156  0eb7 53545a             	!tx "STZ"			;26
  2157  0eba 524f52             	!tx "ROR"			;27
  2158  0ebd 504c41             	!tx "PLA"			;28
  2159  0ec0 52544c             	!tx "RTL"			;29
  2160  0ec3 425653             	!tx "BVS"			;2a
  2161  0ec6 534549             	!tx "SEI"			;2b
  2162  0ec9 504c59             	!tx "PLY"			;2c
  2163  0ecc 544443             	!tx "TDC"			;2d
  2164  0ecf 425241             	!tx "BRA"			;2e
  2165  0ed2 535441             	!tx "STA"			;2f
  2166  0ed5 42524c             	!tx "BRL"			;30
  2167  0ed8 535459             	!tx "STY"			;31
  2168  0edb 535458             	!tx "STX"			;32
  2169  0ede 444559             	!tx "DEY"			;33
  2170  0ee1 545841             	!tx "TXA"			;34
  2171  0ee4 504842             	!tx "PHB"			;35
  2172  0ee7 424343             	!tx "BCC"			;36
  2173  0eea 545941             	!tx "TYA"			;37
  2174  0eed 545853             	!tx "TXS"			;38
  2175  0ef0 545859             	!tx "TXY"			;39
  2176  0ef3 4c4441             	!tx "LDA"			;3a
  2177  0ef6 4c4458             	!tx "LDX"			;3b
  2178  0ef9 4c4459             	!tx "LDY"			;3c
  2179  0efc 544159             	!tx "TAY"			;3d
  2180  0eff 544158             	!tx "TAX"			;3e
  2181  0f02 504c42             	!tx "PLB"			;3f
  2182  0f05 424353             	!tx "BCS"			;40
  2183  0f08 434c56             	!tx "CLV"			;41
  2184  0f0b 545358             	!tx "TSX"			;42
  2185  0f0e 545958             	!tx "TYX"			;43
  2186  0f11 434d50             	!tx "CMP"			;44
  2187  0f14 534243             	!tx "SBC"			;45
  2188  0f17 435059             	!tx "CPY"			;46
  2189  0f1a 524550             	!tx "REP"			;47
  2190  0f1d 444543             	!tx "DEC"			;48
  2191  0f20 494e59             	!tx "INY"			;49
  2192  0f23 444558             	!tx "DEX"			;4a
  2193  0f26 574149             	!tx "WAI"			;4b
  2194  0f29 424e45             	!tx "BNE"			;4c
  2195  0f2c 504549             	!tx "PEI"			;4d
  2196  0f2f 434c44             	!tx "CLD"			;4e
  2197  0f32 504858             	!tx "PHX"			;4f
  2198  0f35 535450             	!tx "STP"			;50
  2199  0f38 435058             	!tx "CPX"			;51
  2200  0f3b 534550             	!tx "SEP"			;52
  2201  0f3e 494e43             	!tx "INC"			;53
  2202  0f41 494e58             	!tx "INX"			;54
  2203  0f44 4e4f50             	!tx "NOP"			;55
  2204  0f47 584241             	!tx "XBA"			;56
  2205  0f4a 424551             	!tx "BEQ"			;57
  2206  0f4d 504541             	!tx "PEA"			;58
  2207  0f50 534544             	!tx "SED"			;59
  2208  0f53 504c58             	!tx "PLX"			;5a
  2209  0f56 584345             	!tx "XCE"			;5b
  2210  0f59 4d5650             	!tx "MVP"			;5c
  2211  0f5c 4d564e             	!tx "MVN"			;5d
  2212                          mnemsend
  2213                          
  2214                          amod15
  2215  0f5f a95b               	lda #'['
  2216  0f61 209e0f             	jsr prch
  2217  0f64 a924               	lda #'$'
  2218  0f66 209e0f             	jsr prch
  2219  0f69 a00200             	ldy #$0002
  2220  0f6c b73a               	lda [mondump],y
  2221  0f6e 20ea06             	jsr prhex
  2222  0f71 88                 	dey
  2223  0f72 b73a               	lda [mondump],y
  2224  0f74 20ea06             	jsr prhex
  2225  0f77 a95d               	lda #']'
  2226  0f79 4c9e0f             	jmp prch
  2227                          amod16
  2228  0f7c a924               	lda #'$'
  2229  0f7e 209e0f             	jsr prch
  2230  0f81 a00200             	ldy #$0002			;the source bank is the second operand byte
  2231  0f84 b73a               	lda [mondump],y
  2232  0f86 20ea06             	jsr prhex
  2233  0f89 a92c               	lda #','
  2234  0f8b 209e0f             	jsr prch
  2235  0f8e a924               	lda #'$'
  2236  0f90 209e0f             	jsr prch
  2237  0f93 88                 	dey
  2238  0f94 b73a               	lda [mondump],y
  2239  0f96 4cea06             	jmp prhex
  2240                          
  2241                          	!zone prch
  2242                          preq					;print the letter in A, then '='
  2243  0f99 209e0f             	jsr prch
  2244  0f9c a93d               	lda #'='
  2245                          prch					;print the character in A
  2246  0f9e 8f12fc1b           	sta IO_CON_CHAROUT
  2247  0fa2 8f13fc1b           	sta IO_CON_REGISTER
  2248  0fa6 60                 	rts
  2249                          
  2250                          	!zone gethex24
  2251                          skipsp					;step over spaces in the line
  2252  0fa7 a737               	lda [parseptr]
  2253  0fa9 c920               	cmp #' '
  2254  0fab d005               	bne .x
  2255  0fad 203c00             	jsr parse_getchar
  2256  0fb0 80f5               	bra skipsp
  2257                          .x
  2258  0fb2 60                 	rts
  2259                          
  2260                          expect					;is the character in A next (after spaces)? carry set and taken if so
  2261  0fb3 48                 	pha
  2262  0fb4 20a70f             	jsr skipsp
  2263  0fb7 68                 	pla
  2264  0fb8 c737               	cmp [parseptr]
  2265  0fba d005               	bne .no
  2266  0fbc 203c00             	jsr parse_getchar
  2267  0fbf 38                 	sec
  2268  0fc0 60                 	rts
  2269                          .no
  2270  0fc1 18                 	clc
  2271  0fc2 60                 	rts
  2272                          
  2273                          need					;like expect, but if it isn't there, asmline fails
  2274  0fc3 20b30f             	jsr expect
  2275  0fc6 9007               	bcc fail
  2276  0fc8 60                 	rts
  2277                          needhex					;like gethex24, but if there's no number, asmline fails
  2278  0fc9 20d30f             	jsr gethex24
  2279  0fcc 9001               	bcc fail
  2280  0fce 60                 	rts
  2281                          fail					;return from asmline (via the caller's caller) with carry clear
  2282  0fcf 68                 	pla
  2283  0fd0 68                 	pla
  2284  0fd1 18                 	clc
  2285  0fd2 60                 	rts
  2286                          
  2287                          gethex24				;a hex number, optionally after a '$', up to 6 digits, into asmval
  2288  0fd3 6410               	stz asmval			;with its digit count in asmdig. carry set if there was one
  2289  0fd5 6411               	stz asmval+1
  2290  0fd7 6412               	stz asmval+2
  2291  0fd9 6413               	stz asmdig
  2292  0fdb 20a70f             	jsr skipsp
  2293  0fde a737               	lda [parseptr]
  2294  0fe0 c924               	cmp #'$'
  2295  0fe2 d003               	bne .l
  2296  0fe4 203c00             	jsr parse_getchar
  2297                          .l
  2298  0fe7 a513               	lda asmdig
  2299  0fe9 c906               	cmp #$06
  2300  0feb f02f               	beq .done
  2301  0fed a737               	lda [parseptr]
  2302  0fef c930               	cmp #'0'
  2303  0ff1 9029               	bcc .done
  2304  0ff3 c93a               	cmp #'9'+1
  2305  0ff5 900c               	bcc .dig
  2306  0ff7 c941               	cmp #'A'
  2307  0ff9 9021               	bcc .done
  2308  0ffb c947               	cmp #'F'+1
  2309  0ffd b01d               	bcs .done
  2310  0fff e936               	sbc #'A'-10-1			;(carry is clear)
  2311  1001 8002               	bra .add
  2312                          .dig
  2313  1003 e92f               	sbc #'0'-1			;(carry is clear)
  2314                          .add
  2315  1005 a20400             	ldx #$0004
  2316                          .sh
  2317  1008 0610               	asl asmval
  2318  100a 2611               	rol asmval+1
  2319  100c 2612               	rol asmval+2
  2320  100e ca                 	dex
  2321  100f d0f7               	bne .sh
  2322  1011 0510               	ora asmval
  2323  1013 8510               	sta asmval
  2324  1015 e613               	inc asmdig
  2325  1017 203c00             	jsr parse_getchar
  2326  101a 80cb               	bra .l
  2327                          .done
  2328  101c a513               	lda asmdig
  2329  101e c901               	cmp #$01			;carry set if we got a digit
  2330  1020 60                 	rts
  2331                          
  2332                          setaddr					;mondump = asmval; the bank too if it has more than 4 digits
  2333  1021 a610               	ldx asmval
  2334  1023 863a               	stx mondump
  2335  1025 a513               	lda asmdig
  2336  1027 c905               	cmp #$05
  2337  1029 9004               	bcc .sx
  2338  102b a512               	lda asmval+2
  2339  102d 853c               	sta mondump_h
  2340                          .sx
  2341  102f 60                 	rts
  2342                          
  2343                          	!zone gocmd
  2344                          gocmd					;G addr: JSL to addr (in the B bank unless it has 6 digits)
  2345  1030 20d30f             	jsr gethex24
  2346  1033 b003               	bcs .g1
  2347  1035 4cc703             	jmp monerror
  2348                          .g1
  2349  1038 a513               	lda asmdig
  2350  103a c905               	cmp #$05
  2351  103c b004               	bcs .g2
  2352  103e a53c               	lda mondump_h
  2353  1040 8512               	sta asmval+2
  2354                          .g2
  2355  1042 ba                 	tsx					;the program gets a stack in page 1, so it can switch
  2356  1043 8606               	stx gosave_s			;to emulation mode (which puts S there) and still return
  2357  1045 a2ff01             	ldx #$01ff
  2358  1048 9a                 	txs
  2359  1049 a512               	lda asmval+2			;the program starts with its own bank as the data bank,
  2360  104b 48                 	pha					;native mode, 8 bit A, 16 bit X/Y, direct page 0
  2361  104c ab                 	plb
  2362  104d 22ab101c           	jsl $1c0000 + .tramp
  2363  1051 08                 	php					;back from the program (by RTL), in whatever mode it left
  2364  1052 18                 	clc
  2365  1053 fb                 	xce					;native again
  2366  1054 c230               	rep #$30
  2367                          	!al
  2368                          	!rl
  2369  1056 48                 	pha
  2370  1057 f40000             	pea $0000
  2371  105a 2b                 	pld
  2372  105b 68                 	pla
  2373  105c 8508               	sta gosave_a
  2374  105e 860a               	stx gosave_x
  2375  1060 840c               	sty gosave_y
  2376  1062 e220               	sep #$20
  2377                          	!as
  2378  1064 68                 	pla
  2379  1065 850e               	sta gosave_p
  2380  1067 a606               	ldx gosave_s			;the monitor's stack back
  2381  1069 9a                 	txs
  2382  106a d8                 	cld
  2383  106b 4b                 	phk
  2384  106c ab                 	plb
  2385  106d a941               	lda #'A'
  2386  106f 20990f             	jsr preq
  2387  1072 a608               	ldx gosave_a
  2388  1074 20e006             	jsr prhex16
  2389  1077 a920               	lda #' '
  2390  1079 209e0f             	jsr prch
  2391  107c a958               	lda #'X'
  2392  107e 20990f             	jsr preq
  2393  1081 a60a               	ldx gosave_x
  2394  1083 20e006             	jsr prhex16
  2395  1086 a920               	lda #' '
  2396  1088 209e0f             	jsr prch
  2397  108b a959               	lda #'Y'
  2398  108d 20990f             	jsr preq
  2399  1090 a60c               	ldx gosave_y
  2400  1092 20e006             	jsr prhex16
  2401  1095 a920               	lda #' '
  2402  1097 209e0f             	jsr prch
  2403  109a a950               	lda #'P'
  2404  109c 20990f             	jsr preq
  2405  109f a50e               	lda gosave_p
  2406  10a1 20ea06             	jsr prhex
  2407  10a4 8f17fc1b           	sta IO_CON_CR
  2408  10a8 4c3304             	jmp moncmd
  2409                          .tramp
  2410  10ab dc                 	!byte $dc			;jml [asmval]
  2411  10ac 1000               	!word asmval
  2412                          
  2413                          	!zone basiccmd
  2414                          monreenter				;back from BASIC: native, D = 0, the monitor's stack and banks
  2415  10ae 18                 	clc
  2416  10af fb                 	xce
  2417  10b0 c230               	rep #$30
  2418                          	!al
  2419                          	!rl
  2420  10b2 a90000             	lda #$0000
  2421  10b5 5b                 	tcd
  2422  10b6 a2ffdf             	ldx #$dfff
  2423  10b9 9a                 	txs
  2424  10ba e220               	sep #$20
  2425                          	!as
  2426  10bc 4b                 	phk
  2427  10bd ab                 	plb
  2428  10be 200f11             	jsr mliinstall
  2429  10c1 4c3304             	jmp moncmd
  2430                          
  2431                          basiccmd				;Z: BASIC cold start, ZW: warm start (keeps the program)
  2432  10c4 a20000             	ldx #$0000
  2433                          .sig
  2434  10c7 bd081b             	lda basicbase+8,x		;is it there? "IMLBASIC" at +8
  2435  10ca ddf610             	cmp .sigtxt,x
  2436  10cd d017               	bne .none
  2437  10cf e8                 	inx
  2438  10d0 e00800             	cpx #$0008
  2439  10d3 d0f2               	bne .sig
  2440  10d5 20a70f             	jsr skipsp
  2441  10d8 a737               	lda [parseptr]
  2442  10da c957               	cmp #'W'
  2443  10dc f004               	beq .warm
  2444  10de 5c001b1c           	jml $1c0000 + basicbase
  2445                          .warm
  2446  10e2 5c041b1c           	jml $1c0000 + basicbase + 4
  2447                          .none
  2448  10e6 a2fe10             	ldx #.nobasic
  2449  10e9 863d               	stx dpla
  2450  10eb a91c               	lda #$1c
  2451  10ed 853f               	sta dpla_h
  2452  10ef 2236161c           	jsl l_prcdpla
  2453  10f3 4c3304             	jmp moncmd
  2454                          .sigtxt
  2455  10f6 494d4c4241534943   	!tx "IMLBASIC"
  2456                          .nobasic
  2457  10fe 4e6f204241534943...	!tx "No BASIC loaded"
  2458  110d 0d00               	!byte $0d, $00
  2459                          
  2460                          	!zone mliinstall
  2461                          mliinstall				;point the MLI, FILER and CATALOG vectors ($001010, $001018, $001020)
  2462  110f 08                 	php
  2463  1110 20a411             	jsr edinstall				;at the MLI: its header has "IMLPRDOS" at +8, on a $100 boundary
  2464  1113 c210               	rep #$10			;between BASIC and the end of bank $1C; they're JML header+0, +4
  2465  1115 e220               	sep #$20			;and +22. No MLI: they go to nomli/nofiler. DB = $1C, D = 0
  2466                          	!as
  2467                          	!rl
  2468  1117 642a               	stz scratch2
  2469  1119 a91b               	lda #>basicbase
  2470  111b 852b               	sta scratch2_m
  2471  111d a91c               	lda #$1c
  2472  111f 852c               	sta scratch2_h
  2473                          .look
  2474  1121 a00800             	ldy #$0008
  2475                          .sig
  2476  1124 b72a               	lda [scratch2],y
  2477  1126 d99411             	cmp .sigtxt-8,y
  2478  1129 d03b               	bne .next
  2479  112b c8                 	iny
  2480  112c c01000             	cpy #$0010
  2481  112f d0f3               	bne .sig
  2482  1131 a95c               	lda #$5c			;found: JML header, header+4, header+22
  2483  1133 8f101000           	sta+3 $001010
  2484  1137 8f181000           	sta+3 $001018
  2485  113b 8f201000           	sta+3 $001020
  2486  113f a91c               	lda #$1c
  2487  1141 8f131000           	sta+3 $001013
  2488  1145 8f1b1000           	sta+3 $00101b
  2489  1149 8f231000           	sta+3 $001023
  2490  114d c220               	rep #$20
  2491                          	!al
  2492  114f a52a               	lda scratch2
  2493  1151 8f111000           	sta+3 $001011
  2494  1155 18                 	clc
  2495  1156 690400             	adc #4
  2496  1159 8f191000           	sta+3 $001019
  2497  115d 691200             	adc #18
  2498  1160 8f211000           	sta+3 $001021
  2499  1164 28                 	plp
  2500  1165 60                 	rts
  2501                          	!as
  2502                          .next
  2503  1166 e62b               	inc scratch2_m
  2504  1168 d0b7               	bne .look
  2505  116a a95c               	lda #$5c			;not there
  2506  116c 8f101000           	sta+3 $001010
  2507  1170 8f181000           	sta+3 $001018
  2508  1174 8f201000           	sta+3 $001020
  2509  1178 a91c               	lda #$1c
  2510  117a 8f131000           	sta+3 $001013
  2511  117e 8f1b1000           	sta+3 $00101b
  2512  1182 8f231000           	sta+3 $001023
  2513  1186 c220               	rep #$20
  2514                          	!al
  2515  1188 a92e12             	lda #nomli
  2516  118b 8f111000           	sta+3 $001011
  2517  118f a94912             	lda #nofiler
  2518  1192 8f191000           	sta+3 $001019
  2519  1196 8f211000           	sta+3 $001021
  2520  119a 28                 	plp
  2521  119b 60                 	rts
  2522                          	!as
  2523                          .sigtxt
  2524  119c 494d4c5052444f53   	!tx "IMLPRDOS"
  2525                          
  2526                          	!zone edinstall
  2527                          edinstall				;the EDIT vector ($001028): JML $1E0000 if the editor is there
  2528  11a4 08                 	php				;("IMLEDITR" at $1E0008), else JML noedit
  2529  11a5 c210               	rep #$10
  2530  11a7 e220               	sep #$20
  2531                          	!as
  2532                          	!rl
  2533  11a9 a20000             	ldx #$0000
  2534                          .c
  2535  11ac bf08001e           	lda+3 $1e0008,x
  2536  11b0 dded11             	cmp .sig,x
  2537  11b3 d01f               	bne .no
  2538  11b5 e8                 	inx
  2539  11b6 e00800             	cpx #$0008
  2540  11b9 d0f1               	bne .c
  2541  11bb a95c               	lda #$5c
  2542  11bd 8f281000           	sta+3 $001028
  2543  11c1 c220               	rep #$20
  2544                          	!al
  2545  11c3 a90000             	lda #$0000
  2546  11c6 8f291000           	sta+3 $001029
  2547  11ca e220               	sep #$20
  2548                          	!as
  2549  11cc a91e               	lda #$1e
  2550  11ce 8f2b1000           	sta+3 $00102b
  2551  11d2 28                 	plp
  2552  11d3 60                 	rts
  2553                          .no
  2554  11d4 a95c               	lda #$5c
  2555  11d6 8f281000           	sta+3 $001028
  2556  11da c220               	rep #$20
  2557                          	!al
  2558  11dc a9f511             	lda #noedit
  2559  11df 8f291000           	sta+3 $001029
  2560  11e3 e220               	sep #$20
  2561                          	!as
  2562  11e5 a91c               	lda #$1c
  2563  11e7 8f2b1000           	sta+3 $00102b
  2564  11eb 28                 	plp
  2565  11ec 60                 	rts
  2566                          .sig
  2567  11ed 494d4c4544495452   	!tx "IMLEDITR"
  2568                          
  2569                          noedit					;the EDIT vector without an editor (native mode, any widths; the
  2570  11f5 08                 	php				;registers are kept): skip the 3 inline bytes, say so
  2571  11f6 c230               	rep #$30
  2572                          	!al
  2573                          	!rl
  2574  11f8 48                 	pha
  2575  11f9 da                 	phx
  2576  11fa 5a                 	phy
  2577  11fb 8b                 	phb
  2578  11fc 0b                 	phd
  2579  11fd a30b               	lda 11,s			;(1 D, 3 B, 4 Y, 6 X, 8 A, 10 P, 11 the return address)
  2580  11ff 18                 	clc
  2581  1200 690300             	adc #3
  2582  1203 830b               	sta 11,s
  2583  1205 f40000             	pea $0000
  2584  1208 2b                 	pld
  2585  1209 4b                 	phk
  2586  120a ab                 	plb
  2587  120b a22312             	ldx #.nemsg
  2588  120e 863d               	stx dpla
  2589  1210 e220               	sep #$20
  2590                          	!as
  2591  1212 a91c               	lda #$1c
  2592  1214 853f               	sta dpla_h
  2593  1216 2236161c           	jsl l_prcdpla
  2594  121a c230               	rep #$30
  2595                          	!al
  2596  121c 2b                 	pld
  2597  121d ab                 	plb
  2598  121e 7a                 	ply
  2599  121f fa                 	plx
  2600  1220 68                 	pla
  2601  1221 28                 	plp
  2602  1222 6b                 	rtl
  2603                          	!as
  2604                          .nemsg
  2605  1223 4e6f20656469746f...	!tx "No editor",$0d,0
  2606                          
  2607                          nomli					;the MLI vector without an MLI (any mode): skip the 4 inline bytes,
  2608  122e 08                 	php				;A = 1 (as wide as A is), carry set
  2609  122f c208               	rep #$08			;(binary arithmetic: PLP gives the caller's D flag back)
  2610  1231 e220               	sep #$20
  2611  1233 a302               	lda 2,s
  2612  1235 18                 	clc
  2613  1236 6904               	adc #4
  2614  1238 8302               	sta 2,s
  2615  123a a303               	lda 3,s
  2616  123c 6900               	adc #0
  2617  123e 8303               	sta 3,s
  2618  1240 28                 	plp
  2619  1241 af47121c           	lda+3 $1c0000 + .one
  2620  1245 38                 	sec
  2621  1246 6b                 	rtl
  2622                          .one
  2623  1247 0100               	!word $0001
  2624                          
  2625                          nofiler					;the FILER/CATALOG vectors without an MLI (native mode): "No MLI",
  2626  1249 08                 	php				;A = 1, carry set
  2627  124a c238               	rep #$38
  2628                          	!al
  2629                          	!rl
  2630  124c da                 	phx
  2631  124d e220               	sep #$20
  2632                          	!as
  2633  124f a20000             	ldx #$0000
  2634                          .pr
  2635  1252 bf6d121c           	lda+3 $1c0000 + .msg,x
  2636  1256 f00b               	beq .done
  2637  1258 8f12fc1b           	sta IO_CON_CHAROUT
  2638  125c 8f13fc1b           	sta IO_CON_REGISTER
  2639  1260 e8                 	inx
  2640  1261 80ef               	bra .pr
  2641                          .done
  2642  1263 c230               	rep #$30
  2643                          	!al
  2644  1265 fa                 	plx
  2645  1266 28                 	plp
  2646  1267 af47121c           	lda+3 $1c0000 + .one
  2647  126b 38                 	sec
  2648  126c 6b                 	rtl
  2649                          	!as
  2650                          	!rl
  2651                          .msg
  2652  126d 4e6f204d4c49       	!tx "No MLI"
  2653  1273 0d00               	!byte $0d, $00
  2654                          
  2655                          	!zone widthcmd
  2656                          widthcmd				;W shows the A and X/Y widths the disassembler and assembler use,
  2657  1275 20a70f             	jsr skipsp			;WA 0/1 and WX 0/1 set them (0 = 8 bit, 1 = 16 bit)
  2658  1278 203c00             	jsr parse_getchar
  2659  127b c90d               	cmp #$0d
  2660  127d f02d               	beq .show
  2661  127f a22d00             	ldx #alarge
  2662  1282 c941               	cmp #'A'
  2663  1284 f00a               	beq .val
  2664  1286 a22e00             	ldx #xlarge
  2665  1289 c958               	cmp #'X'
  2666  128b f003               	beq .val
  2667                          .err
  2668  128d 4cc703             	jmp monerror
  2669                          .val
  2670  1290 da                 	phx
  2671  1291 20d30f             	jsr gethex24
  2672  1294 fa                 	plx
  2673  1295 90f6               	bcc .err
  2674  1297 20a70f             	jsr skipsp
  2675  129a a737               	lda [parseptr]
  2676  129c c90d               	cmp #$0d
  2677  129e d0ed               	bne .err
  2678  12a0 a510               	lda asmval
  2679  12a2 f006               	beq .set			;0: 8 bit
  2680  12a4 c901               	cmp #$01
  2681  12a6 d0e5               	bne .err
  2682  12a8 a980               	lda #$80			;1: 16 bit
  2683                          .set
  2684  12aa 9500               	sta $00,x
  2685                          .show
  2686  12ac a941               	lda #'A'
  2687  12ae 20990f             	jsr preq
  2688  12b1 a52d               	lda alarge
  2689  12b3 20cc12             	jsr .bits
  2690  12b6 a920               	lda #' '
  2691  12b8 209e0f             	jsr prch
  2692  12bb a958               	lda #'X'
  2693  12bd 20990f             	jsr preq
  2694  12c0 a52e               	lda xlarge
  2695  12c2 20cc12             	jsr .bits
  2696  12c5 8f17fc1b           	sta IO_CON_CR
  2697  12c9 4c3304             	jmp moncmd
  2698                          .bits					;"8" or "16" for the flag in A
  2699  12cc 3005               	bmi .b16
  2700  12ce a938               	lda #'8'
  2701  12d0 4c9e0f             	jmp prch
  2702                          .b16
  2703  12d3 a931               	lda #'1'
  2704  12d5 209e0f             	jsr prch
  2705  12d8 a936               	lda #'6'
  2706  12da 4c9e0f             	jmp prch
  2707                          
  2708                          	!zone asmcmd
  2709                          asmcmd					;! [addr]: assemble a line at a time, an empty line ends
  2710  12dd 20d30f             	jsr gethex24
  2711  12e0 9003               	bcc .line
  2712  12e2 202110             	jsr setaddr
  2713                          .line
  2714  12e5 20db00             	jsr prdumpaddr
  2715  12e8 22b4151c           	jsl l_getline
  2716  12ec 2292151c           	jsl l_ucline
  2717  12f0 203200             	jsr parse_setup
  2718  12f3 20a70f             	jsr skipsp
  2719  12f6 a737               	lda [parseptr]
  2720  12f8 c90d               	cmp #$0d
  2721  12fa d003               	bne .notempty
  2722  12fc 4c3304             	jmp moncmd
  2723                          .notempty
  2724  12ff a637               	ldx parseptr			;"addr:" moves to addr
  2725  1301 8622               	stx asmsave
  2726  1303 20d30f             	jsr gethex24
  2727  1306 9015               	bcc .mnem
  2728  1308 a93a               	lda #':'
  2729  130a 20b30f             	jsr expect
  2730  130d 900e               	bcc .mnem
  2731  130f 202110             	jsr setaddr
  2732  1312 20a70f             	jsr skipsp
  2733  1315 a737               	lda [parseptr]
  2734  1317 c90d               	cmp #$0d
  2735  1319 f0ca               	beq .line
  2736  131b 8004               	bra .asm
  2737                          .mnem
  2738  131d a622               	ldx asmsave
  2739  131f 8637               	stx parseptr
  2740                          .asm
  2741  1321 203513             	jsr asmline
  2742  1324 b0bf               	bcs .line
  2743  1326 a2d703             	ldx #monsynerr
  2744  1329 863d               	stx dpla
  2745  132b a91c               	lda #$1c
  2746  132d 853f               	sta dpla_h
  2747  132f 2236161c           	jsl l_prcdpla
  2748  1333 80b0               	bra .line
  2749                          
  2750                          asmline					;assemble the line at parseptr to mondump, list it, and move on.
  2751  1335 a20000             	ldx #$0000			;carry clear if it can't be done
  2752                          .mc					;the mnemonic
  2753  1338 a737               	lda [parseptr]
  2754  133a c941               	cmp #'A'
  2755  133c 903e               	bcc .bad
  2756  133e c95b               	cmp #'Z'+1
  2757  1340 b03a               	bcs .bad
  2758  1342 951a               	sta asmch,x
  2759  1344 203c00             	jsr parse_getchar
  2760  1347 e8                 	inx
  2761  1348 e00300             	cpx #$0003
  2762  134b d0eb               	bne .mc
  2763  134d a737               	lda [parseptr]
  2764  134f c920               	cmp #' '
  2765  1351 f004               	beq .mok
  2766  1353 c90d               	cmp #$0d
  2767  1355 d025               	bne .bad
  2768                          .mok
  2769  1357 a20000             	ldx #$0000
  2770  135a 6414               	stz asmmnem
  2771                          .ml
  2772  135c bd450e             	lda mnems,x
  2773  135f c51a               	cmp asmch
  2774  1361 d00e               	bne .mn
  2775  1363 bd460e             	lda mnems+1,x
  2776  1366 c51b               	cmp asmch+1
  2777  1368 d007               	bne .mn
  2778  136a bd470e             	lda mnems+2,x
  2779  136d c51c               	cmp asmch+2
  2780  136f f00d               	beq .operand
  2781                          .mn
  2782  1371 e8                 	inx
  2783  1372 e8                 	inx
  2784  1373 e8                 	inx
  2785  1374 e614               	inc asmmnem
  2786  1376 a514               	lda asmmnem
  2787  1378 c95e               	cmp #(mnemsend - mnems) / 3
  2788  137a d0e0               	bne .ml
  2789                          .bad
  2790  137c 18                 	clc
  2791  137d 60                 	rts
  2792                          .operand				;the operand: work out its shape
  2793  137e 6410               	stz asmval
  2794  1380 6411               	stz asmval+1
  2795  1382 6412               	stz asmval+2
  2796  1384 6413               	stz asmdig
  2797  1386 20a70f             	jsr skipsp
  2798  1389 a737               	lda [parseptr]
  2799  138b c90d               	cmp #$0d
  2800  138d f027               	beq .s0				;none
  2801  138f c941               	cmp #'A'			;"A" on its own is the accumulator
  2802  1391 d014               	bne .o2
  2803  1393 a637               	ldx parseptr
  2804  1395 8622               	stx asmsave
  2805  1397 203c00             	jsr parse_getchar
  2806  139a 20a70f             	jsr skipsp
  2807  139d a737               	lda [parseptr]
  2808  139f c90d               	cmp #$0d
  2809  13a1 f013               	beq .s0
  2810  13a3 a622               	ldx asmsave
  2811  13a5 8637               	stx parseptr
  2812                          .o2
  2813  13a7 a923               	lda #'#'
  2814  13a9 20b30f             	jsr expect
  2815  13ac 900d               	bcc .o3
  2816  13ae 20c90f             	jsr needhex
  2817  13b1 a902               	lda #2				;#imm
  2818  13b3 82b600             	brl .shape
  2819                          .s0
  2820  13b6 a900               	lda #0
  2821  13b8 82b100             	brl .shape
  2822                          .o3
  2823  13bb a928               	lda #'('
  2824  13bd 20b30f             	jsr expect
  2825  13c0 904c               	bcc .o4
  2826  13c2 20c90f             	jsr needhex
  2827  13c5 a92c               	lda #','
  2828  13c7 20b30f             	jsr expect
  2829  13ca 902a               	bcc .o3b
  2830  13cc a958               	lda #'X'
  2831  13ce 20b30f             	jsr expect
  2832  13d1 900a               	bcc .o3s
  2833  13d3 a929               	lda #')'
  2834  13d5 20c30f             	jsr need
  2835  13d8 a906               	lda #6				;(v,X)
  2836  13da 828f00             	brl .shape
  2837                          .o3s
  2838  13dd a953               	lda #'S'
  2839  13df 20c30f             	jsr need
  2840  13e2 a929               	lda #')'
  2841  13e4 20c30f             	jsr need
  2842  13e7 a92c               	lda #','
  2843  13e9 20c30f             	jsr need
  2844  13ec a959               	lda #'Y'
  2845  13ee 20c30f             	jsr need
  2846  13f1 a90b               	lda #11				;(v,S),Y
  2847  13f3 827600             	brl .shape
  2848                          .o3b
  2849  13f6 a929               	lda #')'
  2850  13f8 20c30f             	jsr need
  2851  13fb a92c               	lda #','
  2852  13fd 20b30f             	jsr expect
  2853  1400 a905               	lda #5				;(v)
  2854  1402 9068               	bcc .shape
  2855  1404 a959               	lda #'Y'
  2856  1406 20c30f             	jsr need
  2857  1409 a907               	lda #7				;(v),Y
  2858  140b 825e00             	brl .shape
  2859                          .o4
  2860  140e a95b               	lda #'['
  2861  1410 20b30f             	jsr expect
  2862  1413 901b               	bcc .o5
  2863  1415 20c90f             	jsr needhex
  2864  1418 a95d               	lda #']'
  2865  141a 20c30f             	jsr need
  2866  141d a92c               	lda #','
  2867  141f 20b30f             	jsr expect
  2868  1422 a908               	lda #8				;[v]
  2869  1424 9046               	bcc .shape
  2870  1426 a959               	lda #'Y'
  2871  1428 20c30f             	jsr need
  2872  142b a909               	lda #9				;[v],Y
  2873  142d 823c00             	brl .shape
  2874                          .o5
  2875  1430 20c90f             	jsr needhex
  2876  1433 a92c               	lda #','
  2877  1435 20b30f             	jsr expect
  2878  1438 a901               	lda #1				;v
  2879  143a 9030               	bcc .shape
  2880  143c a958               	lda #'X'
  2881  143e 20b30f             	jsr expect
  2882  1441 a903               	lda #3				;v,X
  2883  1443 b027               	bcs .shape
  2884  1445 a959               	lda #'Y'
  2885  1447 20b30f             	jsr expect
  2886  144a a904               	lda #4				;v,Y
  2887  144c b01e               	bcs .shape
  2888  144e a953               	lda #'S'
  2889  1450 20b30f             	jsr expect
  2890  1453 a90a               	lda #10				;v,S
  2891  1455 b015               	bcs .shape
  2892  1457 a513               	lda asmdig			;v,v (MVN/MVP source bank, destination bank)
  2893  1459 c903               	cmp #$03
  2894  145b b01a               	bcs .bad2
  2895  145d a510               	lda asmval
  2896  145f 851d               	sta asmval2
  2897  1461 20c90f             	jsr needhex
  2898  1464 a513               	lda asmdig
  2899  1466 c903               	cmp #$03
  2900  1468 b00d               	bcs .bad2
  2901  146a a90c               	lda #12
  2902                          .shape
  2903  146c 8515               	sta asmshape
  2904  146e 20a70f             	jsr skipsp			;nothing else on the line
  2905  1471 a737               	lda [parseptr]
  2906  1473 c90d               	cmp #$0d
  2907  1475 f002               	beq .shok
  2908                          .bad2
  2909  1477 18                 	clc
  2910  1478 60                 	rts
  2911                          .shok
  2912  1479 c230               	rep #$30			;try the shape's addressing modes, smallest first
  2913                          	!al
  2914  147b a515               	lda asmshape
  2915  147d 29ff00             	and #$00ff
  2916  1480 aa                 	tax
  2917  1481 e220               	sep #$20
  2918                          	!as
  2919  1483 bd6115             	lda shapetab,x
  2920  1486 c220               	rep #$20
  2921                          	!al
  2922  1488 29ff00             	and #$00ff
  2923  148b aa                 	tax
  2924  148c e220               	sep #$20
  2925                          	!as
  2926                          .cand
  2927  148e bd6e15             	lda candlists,x
  2928  1491 c9ff               	cmp #$ff
  2929  1493 d002               	bne .try
  2930  1495 18                 	clc
  2931  1496 60                 	rts
  2932                          .try
  2933  1497 8517               	sta asmmode
  2934  1499 8618               	stx asmcand
  2935  149b 20e214             	jsr findop
  2936  149e 9005               	bcc .next
  2937  14a0 200215             	jsr fits
  2938  14a3 b005               	bcs .emit
  2939                          .next
  2940  14a5 a618               	ldx asmcand
  2941  14a7 e8                 	inx
  2942  14a8 80e4               	bra .cand
  2943                          .emit
  2944  14aa a516               	lda asmop
  2945  14ac 873a               	sta [mondump]
  2946  14ae a517               	lda asmmode
  2947  14b0 c908               	cmp #$08
  2948  14b2 f00e               	beq .rel
  2949  14b4 c911               	cmp #$11
  2950  14b6 f00a               	beq .rel
  2951  14b8 c916               	cmp #$16
  2952  14ba d00a               	bne .bytes
  2953  14bc a51d               	lda asmval2			;MVN/MVP: destination bank, then source bank
  2954  14be 8511               	sta asmval+1
  2955  14c0 8004               	bra .bytes
  2956                          .rel
  2957  14c2 a620               	ldx asmrel
  2958  14c4 8610               	stx asmval
  2959                          .bytes
  2960  14c6 a51e               	lda asmlen
  2961  14c8 3a                 	dec
  2962  14c9 f012               	beq .listit
  2963  14cb 851f               	sta asmcnt
  2964  14cd a20000             	ldx #$0000
  2965  14d0 a00100             	ldy #$0001
  2966                          .eb
  2967  14d3 b510               	lda asmval,x
  2968  14d5 973a               	sta [mondump],y
  2969  14d7 e8                 	inx
  2970  14d8 c8                 	iny
  2971  14d9 c61f               	dec asmcnt
  2972  14db d0f6               	bne .eb
  2973                          .listit
  2974  14dd 205b07             	jsr listone			;show it (this moves mondump past it)
  2975  14e0 38                 	sec
  2976  14e1 60                 	rts
  2977                          
  2978                          findop					;the opcode for asmmnem in asmmode: carry set and asmop if there is one
  2979  14e2 a20000             	ldx #$0000
  2980                          .fl
  2981  14e5 bd450d             	lda mnemlist,x
  2982  14e8 c514               	cmp asmmnem
  2983  14ea d009               	bne .fn
  2984  14ec bd450c             	lda mnemlenmode,x
  2985  14ef 291f               	and #$1f
  2986  14f1 c517               	cmp asmmode
  2987  14f3 f008               	beq .fy
  2988                          .fn
  2989  14f5 e8                 	inx
  2990  14f6 e00001             	cpx #$0100
  2991  14f9 d0ea               	bne .fl
  2992  14fb 18                 	clc
  2993  14fc 60                 	rts
  2994                          .fy
  2995  14fd 8a                 	txa
  2996  14fe 8516               	sta asmop
  2997  1500 38                 	sec
  2998  1501 60                 	rts
  2999                          
  3000                          fits					;does the operand fit asmop? carry set if so, and asmlen (and asmrel)
  3001  1502 c220               	rep #$20
  3002                          	!al
  3003  1504 a516               	lda asmop
  3004  1506 29ff00             	and #$00ff
  3005  1509 aa                 	tax
  3006  150a e220               	sep #$20
  3007                          	!as
  3008  150c bd450c             	lda mnemlenmode,x
  3009  150f 4a                 	lsr
  3010  1510 4a                 	lsr
  3011  1511 4a                 	lsr
  3012  1512 4a                 	lsr
  3013  1513 4a                 	lsr
  3014  1514 852f               	sta scratch1
  3015  1516 a516               	lda asmop
  3016  1518 20e60b             	jsr is816			;immediates follow the M and X flags
  3017  151b a52f               	lda scratch1
  3018  151d 851e               	sta asmlen
  3019  151f a517               	lda asmmode
  3020  1521 c916               	cmp #$16
  3021  1523 f029               	beq .ok				;(MVN/MVP: checked already)
  3022  1525 c908               	cmp #$08
  3023  1527 f010               	beq .rel8
  3024  1529 c911               	cmp #$11
  3025  152b f025               	beq .rel16
  3026  152d a513               	lda asmdig			;bytes the number needs
  3027  152f 1a                 	inc
  3028  1530 4a                 	lsr
  3029  1531 851f               	sta asmcnt
  3030  1533 a51e               	lda asmlen
  3031  1535 3a                 	dec
  3032  1536 c51f               	cmp asmcnt			;carry set if there's room
  3033  1538 60                 	rts
  3034                          .rel8
  3035  1539 c220               	rep #$20
  3036                          	!al
  3037  153b a510               	lda asmval			;the offset from the next instruction (in this bank)
  3038  153d 18                 	clc
  3039  153e e53a               	sbc mondump			;(minus one more)
  3040  1540 3a                 	dec
  3041  1541 8520               	sta asmrel
  3042  1543 18                 	clc
  3043  1544 698000             	adc #$0080
  3044  1547 c90001             	cmp #$0100			;in -128..127?
  3045  154a e220               	sep #$20
  3046                          	!as
  3047  154c b002               	bcs .no
  3048                          .ok
  3049  154e 38                 	sec
  3050  154f 60                 	rts
  3051                          .no
  3052  1550 18                 	clc
  3053  1551 60                 	rts
  3054                          .rel16
  3055  1552 c220               	rep #$20
  3056                          	!al
  3057  1554 a510               	lda asmval
  3058  1556 18                 	clc
  3059  1557 e53a               	sbc mondump
  3060  1559 3a                 	dec
  3061  155a 3a                 	dec
  3062  155b 8520               	sta asmrel
  3063  155d e220               	sep #$20
  3064                          	!as
  3065  155f 38                 	sec
  3066  1560 60                 	rts
  3067                          
  3068                          shapetab				;where each operand shape's addressing modes start in candlists
  3069  1561 0002080a           	!byte .c0 - candlists, .c1 - candlists, .c2 - candlists, .c3 - candlists
  3070  1565 0e111417           	!byte .c4 - candlists, .c5 - candlists, .c6 - candlists, .c7 - candlists
  3071  1569 191c1e20           	!byte .c8 - candlists, .c9 - candlists, .c10 - candlists, .c11 - candlists
  3072  156d 22                 	!byte .c12 - candlists
  3073                          candlists
  3074  156e 04ff               .c0	!byte $04, $ff			;none: implied
  3075  1570 0811000607ff       .c1	!byte $08, $11, $00, $06, $07, $ff	;v: rel8, rel16, $xx, $yyxx, $zzyyxx
  3076  1576 05ff               .c2	!byte $05, $ff			;#v
  3077  1578 0c0e10ff           .c3	!byte $0c, $0e, $10, $ff	;v,X
  3078  157c 140fff             .c4	!byte $14, $0f, $ff		;v,Y
  3079  157f 0a12ff             .c5	!byte $0a, $12, $ff		;(v)
  3080  1582 0113ff             .c6	!byte $01, $13, $ff		;(v,X)
  3081  1585 09ff               .c7	!byte $09, $ff			;(v),Y
  3082  1587 0315ff             .c8	!byte $03, $15, $ff		;[v]
  3083  158a 0dff               .c9	!byte $0d, $ff			;[v],Y
  3084  158c 02ff               .c10	!byte $02, $ff			;v,S
  3085  158e 0bff               .c11	!byte $0b, $ff			;(v,S),Y
  3086  1590 16ff               .c12	!byte $16, $ff			;v,v
  3087                          	
  3088                          	!zone ucline
  3089                          ucline					;convert inbuff at $170400 to upper case
  3090  1592 08                 	php
  3091  1593 c210               	rep #$10
  3092  1595 e220               	sep #$20
  3093                          	!as
  3094                          	!rl
  3095  1597 a20000             	ldx #$0000
  3096                          .local2
  3097  159a bf000417           	lda inbuff,x
  3098  159e f012               	beq .local4			;hit the zero, so bail
  3099  15a0 c961               	cmp #'a'
  3100  15a2 900b               	bcc .local3			;less then lowercase a, so ignore
  3101  15a4 c97b               	cmp #'z' + 1		;less than next character after lowercase z?
  3102  15a6 b007               	bcs .local3			;greater than or equal, so ignore
  3103  15a8 38                 	sec
  3104  15a9 e920               	sbc #('z' - 'Z')	;make upper case
  3105  15ab 9f000417           	sta inbuff,x
  3106                          .local3
  3107  15af e8                 	inx
  3108  15b0 80e8               	bra .local2
  3109                          .local4
  3110  15b2 28                 	plp
  3111  15b3 6b                 	rtl
  3112                          	
  3113                          	!zone getline
  3114                          getline
  3115  15b4 08                 	php
  3116  15b5 c210               	rep #$10
  3117  15b7 e220               	sep #$20
  3118                          	!as
  3119                          	!rl
  3120  15b9 a20000             	ldx #$0000
  3121                          .local2
  3122  15bc af00fc1b           	lda IO_KEYQ_SIZE
  3123  15c0 f0fa               	beq .local2
  3124  15c2 af01fc1b           	lda IO_KEYQ_WAITING
  3125  15c6 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  3126  15ca c90d               	cmp #$0d			;carriage return yet?
  3127  15cc f01c               	beq .local3
  3128  15ce c908               	cmp #$08			;backspace/back arrow?
  3129  15d0 f029               	beq .local4
  3130  15d2 c920               	cmp #$20 			;generally any control character besides what we're specifically looking for?
  3131  15d4 90e6               	bcc .local2		 		;yes, so ignore it
  3132  15d6 9f000417           	sta inbuff,x 		;any other character, so register it and store it
  3133  15da 8f12fc1b           	sta IO_CON_CHAROUT
  3134  15de 8f13fc1b           	sta IO_CON_REGISTER
  3135  15e2 e8                 	inx
  3136  15e3 a90d               	lda #$0d			;tee up a CR just in case we have to fall thru below
  3137  15e5 e0fe03             	cpx #$3fe			;overrun end of buffer yet?
  3138  15e8 d0d2               	bne .local2			;no, so get another char.. otherwise fall thru
  3139                          .local3
  3140  15ea 9f000417           	sta inbuff,x		;store CR
  3141  15ee 8f17fc1b           	sta IO_CON_CR
  3142  15f2 e8                 	inx
  3143  15f3 a900               	lda #$00			;store zero to end it all
  3144  15f5 9f000417           	sta inbuff,x
  3145  15f9 28                 	plp
  3146  15fa 6b                 	rtl
  3147                          .local4
  3148  15fb e00000             	cpx #$0000
  3149  15fe f0bc               	beq .local2			;no data in buffer yet, so nothing to backspace over
  3150  1600 a908               	lda #$08
  3151  1602 8f12fc1b           	sta IO_CON_CHAROUT
  3152  1606 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char, which backs up the cursor
  3153  160a a920               	lda #$20
  3154  160c 8f12fc1b           	sta IO_CON_CHAROUT
  3155  1610 8f13fc1b           	sta IO_CON_REGISTER	;blot out the character with a space
  3156  1614 a908               	lda #$08
  3157  1616 8f12fc1b           	sta IO_CON_CHAROUT
  3158  161a 8f13fc1b           	sta IO_CON_REGISTER	;print backspace char again since we advanced the cursor
  3159  161e ca                 	dex
  3160  161f 809b               	bra .local2
  3161                          	
  3162                          prinbuff				;feed location of input buffer into dpla and then print
  3163  1621 08                 	php
  3164  1622 c210               	rep #$10
  3165  1624 e220               	sep #$20
  3166                          	!as
  3167                          	!rl
  3168  1626 a917               	lda #$17
  3169  1628 853f               	sta dpla_h
  3170  162a a904               	lda #$04
  3171  162c 853e               	sta dpla_m
  3172  162e 643d               	stz dpla
  3173  1630 2236161c           	jsl l_prcdpla
  3174  1634 28                 	plp
  3175  1635 6b                 	rtl
  3176                          	
  3177                          	!zone prcdpla
  3178                          prcdpla					; print C string pointed to by dp locations $3d-$3f
  3179  1636 08                 	php					; modified for color coding (0x01/color byte to change colors)
  3180  1637 c210               	rep #$10			;  0x02 = return to default color
  3181  1639 e220               	sep #$20
  3182                          	!as
  3183                          	!rl
  3184  163b af11fc1b           	lda IO_CON_COLOR
  3185  163f 852f               	sta scratch1
  3186  1641 a00000             	ldy #$0000
  3187                          .local2
  3188  1644 b73d               	lda [dpla],y
  3189  1646 f013               	beq .local3
  3190  1648 c901               	cmp #$01
  3191  164a f017               	beq .local4
  3192  164c c902               	cmp #$02
  3193  164e f01d               	beq .local5
  3194  1650 8f12fc1b           	sta IO_CON_CHAROUT
  3195  1654 8f13fc1b           	sta IO_CON_REGISTER
  3196  1658 c8                 	iny
  3197  1659 80e9               	bra .local2
  3198                          .local3
  3199  165b a52f               	lda scratch1
  3200  165d 8f11fc1b           	sta IO_CON_COLOR
  3201  1661 28                 	plp
  3202  1662 6b                 	rtl
  3203                          .local4
  3204  1663 c8                 	iny
  3205  1664 b73d               	lda [dpla],y
  3206  1666 8f11fc1b           	sta IO_CON_COLOR
  3207  166a c8                 	iny
  3208  166b 80d7               	bra .local2
  3209                          .local5
  3210  166d a52f               	lda scratch1
  3211  166f 8f11fc1b           	sta IO_CON_COLOR
  3212  1673 c8                 	iny
  3213  1674 80ce               	bra .local2
  3214                          	
  3215                          	!zone prcoldpla
  3216                          prcoldpla				;print colored C string (color byte/character byte pairs) pointed to by dpla
  3217  1676 08                 	php
  3218  1677 c210               	rep #$10
  3219  1679 e220               	sep #$20
  3220                          	!as
  3221                          	!rl
  3222  167b af11fc1b           	lda IO_CON_COLOR
  3223  167f 852f               	sta scratch1
  3224  1681 a00000             	ldy #$0000
  3225                          .local2
  3226  1684 b73d               	lda [dpla],y
  3227  1686 f012               	beq .local3
  3228  1688 8f11fc1b           	sta IO_CON_COLOR
  3229  168c c8                 	iny
  3230  168d b73d               	lda [dpla],y
  3231  168f 8f12fc1b           	sta IO_CON_CHAROUT
  3232  1693 8f13fc1b           	sta IO_CON_REGISTER
  3233  1697 c8                 	iny
  3234  1698 80ea               	bra .local2
  3235                          .local3
  3236  169a a52f               	lda scratch1
  3237  169c 8f11fc1b           	sta IO_CON_COLOR
  3238  16a0 28                 	plp
  3239  16a1 6b                 	rtl
  3240                          
  3241                          initbanner
  3242  16a2 0b49014d094c0120   	!byte 0x0b, 'I', 0x01, 'M', 0x09, 'L', 0x01, ' '
  3243  16aa 0336033503380331...	!byte 0x03, '6', 0x03, '5', 0x03, '8', 0x03, '1', 0x03, '6', 0x03, ' '
  3244  16b6 0c310c430c20       	!byte 0x0c, '1', 0x0c, 'C', 0x0c, ' '
  3245  16bc 064606690672066d...	!byte 0x06, 'F', 0x06, 'i', 0x06, 'r', 0x06, 'm', 0x06, 'w', 0x06, 'a', 0x06, 'r', 0x06, 'e', 0x06, ' '
  3246  16ce 0d760d300d30       	!byte 0x0d, 'v', 0x0d, '0', 0x0d, '0'
  3247  16d4 010d               	!byte 0x01, 0x0d
  3248  16d6 00                 	!byte 0x00
  3249                          
  3250                          initstring
  3251  16d7 0101               	!byte 0x01, 0x01
  3252  16d9 53797374656d204d...	!tx "System Monitor"
  3253  16e7 0d                 	!byte 0x0d
  3254  16e8 0d                 	!byte 0x0d
  3255  16e9 00                 	!byte 0
  3256                          
  3257                          helpmsg
  3258  16ea 010e               	!byte 0x01, 0x0e
  3259  16ec 494d4c2036353831...	!tx "IML 65816 Monitor Commands"
  3260  1706 02                 	!byte 0x02
  3261  1707 0d                 	!byte $0d
  3262  1708 41203c616464723e...	!tx "A <addr>  Dump ASCII"
  3263  171c 0d                 	!byte $0d
  3264  171d 42203c62616e6b3e...	!tx "B <bank>  Change bank"
  3265  1732 0d                 	!byte $0d
  3266  1733 43203c636f6c6f72...	!tx "C <color> Change terminal colors"
  3267  1753 0d                 	!byte $0d
  3268  1754 44203c616464723e...	!tx "D <addr>  Dump hex"
  3269  1766 0d                 	!byte $0d
  3270  1767 45203c616464723e...	!tx "E <addr> <byte> <byte>...  Enter bytes"
  3271  178d 0d                 	!byte $0d
  3272  178e 463f202020202020...	!tx "F?        Floating Point Support Help"
  3273  17b3 0d                 	!byte $0d
  3274  17b4 47203c616464723e...	!tx "G <addr>  Run code (JSL; RTL returns)"
  3275  17d9 0d                 	!byte $0d
  3276  17da 4c203c616464723e...	!tx "L <addr>  Disassemble 65816 Inst."
  3277  17fb 0d                 	!byte $0d
  3278  17fc 4d203c6d6f64653e...	!tx "M <mode>  Change video mode, 8/9"
  3279  181c 0d                 	!byte $0d
  3280  181d 5020202020202020...	!tx "P         ROM filer (volumes, catalog)"
  3281  1843 0d                 	!byte $0d
  3282  1844 504f202020202020...	!tx "PO        Power off"
  3283  1857 0d                 	!byte $0d
  3284  1858 58203c616464723e...	!tx "X <addr> <size>  Screen editor (docs/editor.md)"
  3285  1887 0d                 	!byte $0d
  3286  1888 5120202020202020...	!tx "Q         Halt the processor"
  3287  18a4 0d                 	!byte $0d
  3288  18a5 575b417c5820307c...	!tx "W[A|X 0|1] A, X/Y width: 0=8 1=16 bit"
  3289  18ca 0d                 	!byte $0d
  3290  18cb 5a5b575d20202020...	!tx "Z[W]      BASIC (ZW: warm start)"
  3291  18eb 0d                 	!byte $0d
  3292  18ec 21203c616464723e...	!tx "! <addr>  Assemble (empty line ends)"
  3293  1910 0d                 	!byte $0d
  3294  1911 3f20202020202020...	!tx "?         This menu"
  3295  1924 0d                 	!byte $0d
  3296  1925 3c656e7465723e20...	!tx "<enter>   Repeat last dump command"
  3297  1947 0d                 	!byte $0d
  3298  1948 546f207370656369...	!tx "To specify range, use <addr1.addr2>"
  3299  196b 0d00               	!byte $0d, 00
  3300                          
  3301                          fphelpmsg
  3302  196d 010e               	!byte 0x01, 0x0e
  3303  196f 494d4c20466c6f61...	!tx "IML Floating Point Support"
  3304  1989 02                 	!byte 0x02
  3305  198a 0d                 	!byte $0d
  3306  198b 466f726d61743a20...	!tx "Format: F<cmd><sz><reg>"
  3307  19a2 0d                 	!byte $0d
  3308  19a3 53697a65733a2046...	!tx "Sizes: F=float D=double E=extended"
  3309  19c5 0d                 	!byte $0d
  3310  19c6 5265676973746572...	!tx "Registers: A=FACC B=FARG"
  3311  19de 0d                 	!byte $0d
  3312  19df 46443c737a3e2020...	!tx "FD<sz>    Display FACC/FARG"
  3313  19fa 0d                 	!byte $0d
  3314  19fb 46433c737a3e3c72...	!tx "FC<sz><reg> <constID> Load Constant"
  3315  1a1e 0d                 	!byte $0d
  3316  1a1f 46493c737a3e3c72...	!tx "FI<sz><reg> Load Integer from FPINT"
  3317  1a42 0d                 	!byte $0d
  3318  1a43 46563c737a3e3c72...	!tx "FV<sz><reg> Save int(reg) to FPINT"
  3319  1a65 0d                 	!byte $0d
  3320  1a66 463c6f703e3c737a...	!tx "F<op><sz><reg> Bin Op, result in <reg>"
  3321  1a8c 0d                 	!byte $0d
  3322  1a8d 42696e617279204f...	!tx "Binary Ops: *, /, +, -"
  3323  1aa3 0d                 	!tx $0d
  3324  1aa4 464e3c737a3e3c72...	!tx "FN<sz><reg> Natural Log of <reg>"
  3325  1ac4 0d                 	!tx $0d
  3326  1ac5 46453c737a3e3c72...	!tx "FE<sz><reg> Exponential of <reg>"
  3327  1ae5 0d                 	!tx $0d
  3328  1ae6 00                 	!byte $00
  3329                          	
  3330                          monend					;BASIC goes at the next $100 boundary (65816.c loads it there)
  3331                          basicbase = (monend + $ff) & $ff00
  3332                          

; ******** done
